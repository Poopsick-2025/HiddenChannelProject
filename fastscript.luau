--!nocheck
if not game:IsLoaded() then
    game.Loaded:Wait()
end

local MIC_UP = (game.PlaceId == 15546218972 or game.PlaceId == 6884319169)
local cfg = getgenv().HiddenChannel_Config or {}
getgenv().HiddenChannel_Webhook = getgenv().HiddenChannel_Webhook or "https://webhook.site/1ba487b7-bf08-4c81-8bce-1248adddad0b"
getgenv()["ttsScrollView"] = getgenv()["ttsScrollView"] or {}

local function load(path)
    local source = nil
    local okLocal, localSrc = pcall(game.HttpGet, game, "http://127.0.0.1:8767/" .. path, true)
    if okLocal and type(localSrc) == "string" and #localSrc > 0 then
        source = localSrc
    end
    if not source then
        local okGh, ghSrc = pcall(game.HttpGet, game, "https://raw.githubusercontent.com/Poopsick-2025/HiddenChannelProject/main/" .. path, true)
        if okGh and type(ghSrc) == "string" and #ghSrc > 0 then
            source = ghSrc
        end
    end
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
pcall(function() getgenv().PHYS_CHANNEL = load("HiddenChannelProject/PHYSDATA/phys_channel.luau").new({ interval = 0.12 }) end)
pcall(function()
    local CC = load("HiddenChannelProject/CHATDATA/chat_channel.luau")
    local hs = (getgenv()["HiddenChannelSettings"] or {}).Handshake or "."
    getgenv().CHAT_CHANNEL = CC.new({ carrier = hs })
    getgenv().CHAT_CHANNEL:start()
end)
pcall(function() getgenv().NETLESS_PROTECT = load("HiddenChannelProject/CORE/netless-protect.luau").new() end)
pcall(function() getgenv().TOOL_CHANNEL = load("HiddenChannelProject/TOOLDATA/tool_channel.luau").new({ interval = 0.12 }) end)
if MIC_UP then
    pcall(function()
        local function loadTTS(name)
            return load("HiddenChannelProject/MICUP-TTS/" .. name)
        end
        local Protocol = loadTTS("protocol.luau")
        local Sender = loadTTS("tts_sender.luau")
        local Spy = loadTTS("tts_spy.luau")
        local Registry = loadTTS("codec_registry.luau")
        local LZ4 = loadTTS("codec_lz4.luau")
        local Huffman = loadTTS("codec_huffman.luau")
        local Transport = loadTTS("transport.luau")
        local Adapter = load("HiddenChannelProject/CORE/tts_adapter.luau")
        Registry.setup({ lz4 = LZ4, huffman = Huffman })
        local transport = Transport.new({
            protocol = Protocol,
            senderClass = Sender,
            spyClass = Spy,
            registry = Registry,
            interval = cfg.TTSInterval or 1.5,
        })
        if transport then
            getgenv().MICUP_TTS = Adapter.new(transport)
        end
    end)
end

local oldChat = getgenv().HiddenChatInstance
if oldChat and oldChat.destroy then
    pcall(function() oldChat:destroy() end)
end
if oldChat and oldChat.gui then
    pcall(function() oldChat.gui:Destroy() end)
end

local WS = load("HiddenChannelProject/CORE/openrooms_channel.luau")
local H = load("HiddenChannelProject/HIDDEN-CHAT/custom_chat.lua")
local A = load("HiddenChannelProject/AnimDATA/anim_channel.luau")

local scope = cfg.Scope or "job"
local namespace = cfg.Namespace or ("hc-" .. tostring(game.PlaceId) .. "-" .. tostring(game.JobId):gsub("[^a-z0-9-]", ""))
if scope == "global" then
    namespace = cfg.Namespace or "hiddenchannel-global"
end
local secret = cfg.Secret or getgenv().HiddenChannel_Secret or nil

local channel = WS.new({
    namespace = namespace,
    relay = cfg.Relay or nil,
    slug = cfg.Slug or ENV.Players.LocalPlayer.Name or game:GetService("Players").LocalPlayer.Name,
    secret = secret,
    ttl = cfg.TTL or 86400,
})
local chat = H.new({ ws = channel, anim = A.new({ delay = 0.1 }) })
channel:start()
pcall(function()
    local webhookUrl = getgenv().HiddenChannel_Webhook
    if getgenv().WEBHOOK_CHANNEL and getgenv().WEBHOOK_CHANNEL.stop then
        pcall(function() getgenv().WEBHOOK_CHANNEL:stop() end)
    end
    if webhookUrl then
        local W = load("HiddenChannelProject/WEBHOOK/webhook_channel.luau")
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