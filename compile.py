import os
import base64

ROOT = os.path.dirname(os.path.abspath(__file__))

MODULES = [
    "CORE/ENV.luau",
    "CORE/openrooms_channel.luau",
    "CORE/chat_bridge.luau",
    "CORE/netless-protect.luau",
    "PHYSDATA/phys_channel.luau",
    "CHATDATA/chat_channel.luau",
    "TOOLDATA/tool_channel.luau",
    "WEBHOOK/webhook_channel.luau",
    "CORE/ws_channel.luau",
    "CORE/zip_codec.luau",
    "CORE/chunker.luau",
    "CORE/instance_snapshots.luau",
    "CORE/p2p_wire.lua",
    "CORE/p2p_replicator.luau",
    "CORE/tts_p2p.luau",
    "AnimDATA/anim_channel.luau",
    "HIDDEN-CHAT/custom_chat.lua",
    "CORE/ui_assets.lua",
    "HIDDEN-CHAT/file_explorer.luau",
    "MICUP-TTS/hex.luau",
    "MICUP-TTS/image_viewer.luau",
    "MICUP-TTS/image_stream.luau",
]


def read(path):
    with open(os.path.join(ROOT, path), "r", encoding="utf-8") as f:
        return f.read()


def build():
    sources = {}
    for path in MODULES:
        sources[path] = read(path)

    entries = []
    for path, src in sources.items():
        entries.append("    [" + repr(path).replace("'", '"') + "] = [==[\n" + src + "\n]==],")

    blob = "return {\n" + "\n".join(entries) + "\n}\n"
    encoded = base64.b64encode(blob.encode("utf-8")).decode("ascii")

    header = """--!nocheck
--[[
HiddenChannelProject — standalone bundle
Made with AI. Idea by Farhat (agent6660), Discord ID 1156654667095363595
Single file. No Python. No local server. Uses Open Rooms WSS relay.
]]
local B64 = [==[
"""
    footer = """]==]

local function decodeB64(s)
    if typeof(crypt) == "table" and typeof(crypt.base64decode) == "function" then
        local ok, out = pcall(function() return crypt.base64decode(s) end)
        if ok and type(out) == "string" then return out end
    end
    s = s:gsub("%s+", "")
    local chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local lookup = {}
    for i = 1, #chars do lookup[chars:sub(i, i)] = i - 1 end
    local out = {}
    local acc, bits = 0, 0
    for i = 1, #s do
        local c = s:sub(i, i)
        if c == "=" then break end
        local v = lookup[c]
        if v then
            acc = acc * 64 + v
            bits = bits + 6
            if bits >= 8 then
                bits = bits - 8
                local byte = math.floor(acc / 2 ^ bits) % 256
                out[#out + 1] = string.char(byte)
                acc = acc % (2 ^ bits)
            end
        end
    end
    return table.concat(out)
end

local MODULES = loadstring(decodeB64(B64))()

local ALIASES = {
    WIRE_SRC = "CORE/p2p_wire.lua",
    SNAPSHOTS_SRC = "CORE/instance_snapshots.luau",
    ZIP_SRC = "CORE/zip_codec.luau",
    CHUNKER_SRC = "CORE/chunker.luau",
    REPLICATOR_SRC = "CORE/p2p_replicator.luau",
    UI_ASSETS_SRC = "CORE/ui_assets.lua",
    FILE_EXPLORER_SRC = "HIDDEN-CHAT/file_explorer.luau",
    HEX_SRC = "MICUP-TTS/hex.luau",
    VIEWER_SRC = "MICUP-TTS/image_viewer.luau",
}
for key, path in pairs(ALIASES) do
    if MODULES[path] and not getgenv()[key] then
        getgenv()[key] = MODULES[path]
    end
end

local cache = {}

local function load(path)
    if cache[path] then return cache[path] end
    local src = MODULES[path]
    if not src then error("Missing module: " .. path) end
    local loader = loadstring(src)
    if not loader then error("Compile failed: " .. path) end
    local mod = loader()
    cache[path] = mod
    return mod
end

if not game:IsLoaded() then game.Loaded:Wait() end

local ENV = load("CORE/ENV.luau")
getgenv().ZIP_MODULE = load("CORE/zip_codec.luau")
getgenv().CHUNK_MODULE = load("CORE/chunker.luau")
pcall(function() getgenv().PHYS_CHANNEL = load("PHYSDATA/phys_channel.luau").new({ interval = 0.12 }) end)
pcall(function() local CC = load("CHATDATA/chat_channel.luau"); getgenv().CHAT_CHANNEL = CC.new(); getgenv().CHAT_CHANNEL:start() end)
pcall(function() getgenv().NETLESS_PROTECT = load("CORE/netless-protect.luau").new() end)
pcall(function() getgenv().TOOL_CHANNEL = load("TOOLDATA/tool_channel.luau").new({ interval = 0.12 }) end)
local WS = load("CORE/openrooms_channel.luau")
local H = load("HIDDEN-CHAT/custom_chat.lua")
local A = load("AnimDATA/anim_channel.luau")

local cfg = getgenv().HiddenChannel_Config or {}
local scope = cfg.Scope or "job"
local namespace = cfg.Namespace or ("hc-" .. tostring(game.PlaceId) .. "-" .. tostring(game.JobId):gsub("[^a-z0-9-]", ""))
if scope == "global" then
    namespace = cfg.Namespace or "hiddenchannel-global"
end
local secret = cfg.Secret or getgenv().HiddenChannel_Secret or nil

local channel = WS.new({
    namespace = namespace,
    relay = cfg.Relay or nil,
    slug = cfg.Slug or game:GetService("Players").LocalPlayer.Name,
    secret = secret,
    ttl = cfg.TTL or 86400,
})
local chat = H.new({ ws = channel, anim = A.new({ delay = 0.1 }) })
channel:start()
pcall(function()
    local webhookUrl = getgenv().HiddenChannel_Webhook
    if webhookUrl then
        local W = load("WEBHOOK/webhook_channel.luau")
        local wh = W.new({ url = webhookUrl })
        wh:listen("M", function(text) chat:onMessage(text, "webhook") end)
        wh:listen("I", function(text) chat:onImage(text) end)
        wh:listen("R", function(text) chat:onImageUrl(text) end)
        wh.onZip = function(id, data)
            if tostring(id):sub(1, 4) == "img_" then
                chat:onImage(tostring(id):sub(5) .. string.char(0) .. data)
            end
        end
        wh:start()
        getgenv().WEBHOOK_CHANNEL = wh
    end
end)
getgenv().HiddenChatInstance = chat
getgenv().HiddenChannelWS = channel
return chat
"""
    out = header + encoded + footer
    path = os.path.join(ROOT, "dist", "hiddenchat_bundle.luau")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(out)
    print("WROTE", path, len(out), "bytes")


if __name__ == "__main__":
    build()
