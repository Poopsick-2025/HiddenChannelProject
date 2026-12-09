--!nocheck
local cfg = getgenv().HiddenChannel_Config or {}
getgenv()["ttsScrollView"] = getgenv()["ttsScrollView"] or {}

local function load(path)
    local source = game:HttpGet("http://127.0.0.1:8767/" .. path, false)
    if type(source) ~= "string" or #source == 0 then
        error("Failed to load: " .. path)
    end
    local loader = loadstring(source)
    if not loader then
        error("Compile failed: " .. path)
    end
    return loader()
end

local ENV = load("HiddenChannelProject/CORE/ENV.luau")
getgenv().ZIP_MODULE = load("HiddenChannelProject/CORE/zip_codec.luau")
getgenv().CHUNK_MODULE = load("HiddenChannelProject/CORE/chunker.luau")

local channel
if cfg.Mode == "local" then
    local WS = load("HiddenChannelProject/CORE/ws_channel.luau")
    channel = WS.new({ url = getgenv()["HiddenChannel_WS"] or "ws://127.0.0.1:8767" })
else
    local OR = load("HiddenChannelProject/CORE/openrooms_channel.luau")
    local scope = cfg.Scope or "job"
    local namespace = cfg.Namespace
    if not namespace then
        local suffix = tostring(game.JobId):lower():gsub("[^a-z0-9-]", "")
        if scope == "global" then
            namespace = "hiddenchannel-global"
        else
            namespace = "hc-" .. tostring(game.PlaceId) .. "-" .. suffix
        end
    end
    channel = OR.new({
        namespace = namespace,
        relay = cfg.Relay,
        slug = cfg.Slug or game:GetService("Players").LocalPlayer.Name,
        secret = cfg.Secret or getgenv().HiddenChannel_Secret,
        ttl = cfg.TTL or 86400,
    })
end

local oldChat = getgenv().HiddenChatInstance
if oldChat and oldChat.destroy then
    pcall(function() oldChat:destroy() end)
end
if oldChat and oldChat.gui then
    pcall(function() oldChat.gui:Destroy() end)
end
local uiMode = cfg.UI or "custom"
local H
if uiMode == "native" then
    H = load("HiddenChannelProject/HIDDEN-CHAT/hidden_chat.lua")
else
    H = load("HiddenChannelProject/HIDDEN-CHAT/custom_chat.lua")
end
local A = load("HiddenChannelProject/AnimDATA/anim_channel.luau")
local chat = H.new({
    ws = channel,
    anim = A.new({ delay = 0.1 }),
})

channel:start()
getgenv().HiddenChatInstance = chat
getgenv().HiddenChannelWS = channel
return chat
