--!nocheck
if not game:IsLoaded() then game.Loaded:Wait() end
local MIC_UP = (game.PlaceId == 15546218972 or game.PlaceId == 6884319169)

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

local oldChat = getgenv().HiddenChatInstance
if oldChat and oldChat.destroy then
    pcall(function() oldChat:destroy() end)
end
if oldChat and oldChat.gui then
    pcall(function() oldChat.gui:Destroy() end)
end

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

pcall(function()
    local CC = load("HiddenChannelProject/CHATDATA/chat_channel.luau")
    local chatCh = CC.new()
    chatCh:start()
    getgenv().CHAT_CHANNEL = chatCh
end)
pcall(function()
    local Netless = load("HiddenChannelProject/CORE/netless-protect.luau")
    getgenv().NETLESS_PROTECT = Netless.new()
end)
pcall(function()
    local TC = load("HiddenChannelProject/TOOLDATA/tool_channel.luau")
    getgenv().TOOL_CHANNEL = TC.new({ interval = cfg.ToolInterval or 0.12 })
end)
pcall(function()
    local Phys = load("HiddenChannelProject/PHYSDATA/phys_channel.luau")
    getgenv().PHYS_CHANNEL = Phys.new({ interval = cfg.SPInterval or 0.12 })
end)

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

local H = load("HiddenChannelProject/HIDDEN-CHAT/custom_chat.lua")
local A = load("HiddenChannelProject/AnimDATA/anim_channel.luau")
local chat = H.new({
    ws = channel,
    anim = A.new({ delay = 0.1 }),
})

channel:start()
pcall(function()
    local webhookUrl = getgenv().HiddenChannel_Webhook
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