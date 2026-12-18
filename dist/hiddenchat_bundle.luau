--!nocheck
--[[
HiddenChannelProject - standalone bundle
Made with AI. Idea by Farhat (agent6660), Discord ID 1156654667095363595
Single file. No Python. No local server.
]]
local MODULES = {
    ["CORE/ENV.luau"] = [[
--!nocheck
local ENV = {}

local function missing(kind, value, fallback)
    if type(value) == kind then
        return value
    end
    return fallback
end

ENV.cloneref = missing("function", cloneref, function(...) return ... end)
ENV.gethui = missing("function", gethui or get_hidden_gui)
ENV.sethiddenproperty = missing("function", sethiddenproperty or set_hidden_property or set_hidden_prop)
ENV.gethiddenproperty = missing("function", gethiddenproperty or get_hidden_property or get_hidden_prop)
ENV.httprequest = missing("function", request or http_request or (syn and syn.request) or (http and http.request))

local okApi, HttpRbxApi = pcall(function()
    return ENV.cloneref(game:GetService("HttpRbxApiService"))
end)
if not okApi then
    HttpRbxApi = nil
end
if not ENV.httprequest and HttpRbxApi and typeof(HttpRbxApi.RequestLimitedAsync) == "function" then
    ENV.httprequest = function(options)
        return HttpRbxApi:RequestLimitedAsync(options)
    end
end
if not ENV.httprequest then
    local HS = ENV.Services and ENV.Services.HttpService or game:GetService("HttpService")
    if typeof(HS.RequestAsync) == "function" then
        ENV.httprequest = function(options)
            return HS:RequestAsync(options)
        end
    end
end
ENV.isfile = missing("function", isfile)
ENV.readfile = missing("function", readfile)
ENV.writefile = missing("function", writefile)
ENV.makefolder = missing("function", makefolder)
ENV.isfolder = missing("function", isfolder)
ENV.getcustomasset = missing("function", getcustomasset or getsynasset)
ENV.getconnections = missing("function", getconnections or get_signal_cons)
ENV.replicatesignal = missing("function", replicate_signal or replicatesignal)
ENV.firesignal = missing("function", fire_signal or firesignal)
ENV.firetouchinterest = missing("function", firetouchinterest)

if not ENV.isfile and ENV.readfile then
    ENV.isfile = function(file)
        local ok, data = pcall(ENV.readfile, file)
        return ok and data ~= nil and data ~= ""
    end
end

if ENV.writefile then
    ENV.writefileSafe = function(file, data)
        return pcall(ENV.writefile, file, data)
    end
end
if ENV.readfile then
    ENV.readfileSafe = function(file)
        return pcall(ENV.readfile, file)
    end
end

ENV.httpget = function(url)
    if type(game.HttpGet) == "function" then
        local ok, body = pcall(function() return game:HttpGet(url, true) end)
        if ok and type(body) == "string" then
            return body
        end
    end
    if ENV.httprequest then
        local ok, res = pcall(ENV.httprequest, { Url = url, Method = "GET" })
        if ok and res then
            local body = type(res) == "table" and (res.Body or res.body) or res
            if type(body) == "string" and #body > 0 then
                return body
            end
        end
    end
    if HttpRbxApi then
        local ok, body = pcall(function()
            return HttpRbxApi:GetAsyncFullUrl(url)
        end)
        if ok and type(body) == "string" and #body > 0 then
            return body
        end
    end
    return nil
end

ENV.Services = setmetatable({}, {
    __index = function(self, name)
        local ok, service = pcall(function()
            return ENV.cloneref(game:GetService(name))
        end)
        if ok then
            rawset(self, name, service)
            return service
        end
        error("Invalid Service: " .. tostring(name))
    end,
})

ENV.Players = ENV.Services.Players
ENV.UserInputService = ENV.Services.UserInputService
ENV.TweenService = ENV.Services.TweenService
ENV.HttpService = ENV.Services.HttpService
ENV.RunService = ENV.Services.RunService
ENV.StarterGui = ENV.Services.StarterGui
ENV.GuiService = ENV.Services.GuiService
ENV.ReplicatedStorage = ENV.Services.ReplicatedStorage
ENV.SoundService = ENV.Services.SoundService
ENV.Teams = ENV.Services.Teams
ENV.TextChatService = ENV.Services.TextChatService
ENV.CoreGui = ENV.Services.CoreGui
ENV.LocalPlayer = ENV.Players.LocalPlayer
ENV.PlaceId = game.PlaceId
ENV.JobId = game.JobId

ENV.WebSocket = typeof(WebSocket) == "table" and WebSocket or nil
ENV.crypt = typeof(crypt) == "table" and crypt or nil

return ENV

]],
    ["CORE/openrooms_channel.luau"] = [[
--!nocheck
local OpenRooms = {}
OpenRooms.__index = OpenRooms

local DEFAULT_RELAY = "wss://relay.open-rooms.dev/rooms/"

local function jsonEncode(v)
    local ok, out = pcall(function()
        return game:GetService("HttpService"):JSONEncode(v)
    end)
    return ok and out or nil
end

local function jsonDecode(s)
    local ok, out = pcall(function()
        return game:GetService("HttpService"):JSONDecode(s)
    end)
    return ok and out or nil
end

local function b64url(data)
    if typeof(crypt) == "table" and typeof(crypt.base64encode) == "function" then
        local ok, out = pcall(function() return crypt.base64encode(data) end)
        if ok and type(out) == "string" then
            return out:gsub("+", "-"):gsub("/", "_"):gsub("=", "")
        end
    end
    return nil
end

local function b64urlDecode(s)
    if typeof(crypt) == "table" and typeof(crypt.base64decode) == "function" then
        local pad = (4 - (#s % 4)) % 4
        local norm = s:gsub("-", "+"):gsub("_", "/") .. string.rep("=", pad)
        local ok, out = pcall(function() return crypt.base64decode(norm) end)
        if ok then return out end
    end
    return nil
end

local function hmac(secret, data)
    if typeof(crypt) == "table" and typeof(crypt.hmac) == "function" then
        local ok, out = pcall(function() return crypt.hmac(secret, data) end)
        if ok and type(out) == "string" then return out end
    end
    local h = 0
    for i = 1, #data do h = (h * 31 + string.byte(data, i)) % 1000003 end
    return tostring(h)
end

function OpenRooms.new(opts)
    opts = opts or {}
    local self = setmetatable({}, OpenRooms)
    self.namespace = tostring(opts.namespace or "hiddenchannel"):lower():gsub("[^a-z0-9_-]", "-")
    self.relay = tostring(opts.relay or DEFAULT_RELAY)
    self.slug = tostring(opts.slug or game:GetService("Players").LocalPlayer.Name):lower():gsub("[^a-z0-9_-]", "-")
    self.secret = opts.secret
    self.ttl = opts.ttl or 86400
    self.ws = nil
    self.running = false
    self.ready = false
    self.id = 0
    self.listeners = {}
    self.channels = {}
    self.seen = {}
    self.stats = { sent = 0, received = 0, auth = 0 }
    self.onMessage = opts.onMessage
    self.onZip = opts.onZip
    self.zipBuffers = {}
    return self
end

function OpenRooms:start()
    if self.running then return self end
    self.stopped = false
    self:connectOnce()
    return self
end

function OpenRooms:connectOnce()
    if self.stopped then return end
    local url = self.relay .. self.namespace
    local ok, ws = pcall(function() return WebSocket.connect(url) end)
    if not ok or not ws then
        task.delay(3, function() self:connectOnce() end)
        return
    end
    self.ws = ws
    self.running = true
    self.ready = false
    ws.OnMessage:Connect(function(raw)
        self:onFrame(raw)
    end)
    ws.OnClose:Connect(function()
        self.running = false
        self.ready = false
        if not self.stopped then
            task.delay(2, function() self:connectOnce() end)
        end
    end)
    local hello = jsonEncode({ type = "hello", slug = self.slug })
    if hello then pcall(function() ws:Send(hello) end) end
    if self.secret then
        local nonce = tostring(os.time()) .. "-" .. tostring(math.random(1, 999999))
        local exp = os.time() + self.ttl
        local sig = hmac(self.secret, self.namespace .. "|" .. self.slug .. "|" .. exp .. "|" .. nonce)
        local auth = "AUTH\0" .. self.slug .. "\0" .. exp .. "\0" .. nonce .. "\0" .. sig
        self:send(auth)
    end
end

function OpenRooms:stop()
    self.stopped = true
    if self.ws then pcall(function() self.ws:Close() end) end
    self.running = false
    self.ready = false
end

function OpenRooms:nextId()
    self.id = self.id + 1
    return tostring(self.id)
end

function OpenRooms:send(data)
    if not self.ws or not self.running then return nil, "not_connected" end
    local payload = tostring(data)
    if #payload > 256 then
        local packed = b64url(payload)
        if packed then payload = "z:" .. packed end
    else
        payload = "r:" .. payload
    end
    local env = {
        v = 1,
        id = self:nextId(),
        kind = "message",
        to = "*",
        encrypted = false,
        payload = payload,
    }
    local raw = jsonEncode(env)
    if not raw then return nil, "encode_failed" end
    local ok, err = pcall(function() self.ws:Send(raw) end)
    if ok then self.stats.sent = self.stats.sent + 1 end
    return ok, ok and nil or tostring(err)
end

function OpenRooms:echo(data)
    return self:send("ECHO:" .. tostring(data))
end

function OpenRooms:sendZip(id, data)
    local Z = getgenv().ZIP_MODULE
    local C = getgenv().CHUNK_MODULE
    if not Z or not C then
        return nil, "zip_modules_missing"
    end
    local packed = Z.pack(data)
    local chunks = C.split(packed, 180)
    local sent = 0
    for _, ch in ipairs(chunks) do
        local payload = "Z\0" .. tostring(id) .. "\0" .. tostring(ch.idx) .. "\0"
            .. tostring(ch.total) .. "\0" .. ch.method .. "\0" .. ch.data
        local ok = self:send(payload)
        if ok then sent = sent + 1 end
    end
    return sent == #chunks, sent
end

function OpenRooms:listen(kind, cb)
    self.listeners[kind] = self.listeners[kind] or {}
    self.listeners[kind][#self.listeners[kind] + 1] = cb
end

function OpenRooms:onFrame(raw)
    local msg = jsonDecode(raw)
    if type(msg) ~= "table" then return end
    if msg.type == "welcome" then
        self.ready = true
        return
    end
    if msg.type ~= "message" then return end
    self.stats.received = self.stats.received + 1
    local payload = msg.payload
    if type(payload) ~= "string" then return end
    if self.seen[msg.id] then return end
    self.seen[msg.id] = true
    local data = payload
    if payload:sub(1, 2) == "z:" then
        data = b64urlDecode(payload:sub(3)) or payload
    elseif payload:sub(1, 2) == "r:" then
        data = payload:sub(3)
    end
    if data:sub(1, 4) == "AUTH" then
        self.stats.auth = self.stats.auth + 1
        return
    end
    local kind = data:sub(1, 1)
    local body = data:sub(3)
    if self.listeners[kind] then
        for _, cb in ipairs(self.listeners[kind]) do cb(body) end
    end
    if self.onMessage then self.onMessage(data) end
    if kind == "Z" then self:onZipFrame(data:sub(3)) end
end

function OpenRooms:onZipFrame(payload)
    local id, idxS, totalS, method, data = string.match(payload, "^([^\0]*)\0([^\0]*)\0([^\0]*)\0([^\0]*)\0(.*)$")
    if not id then return end
    local idx, total = tonumber(idxS), tonumber(totalS)
    if not idx or not total then return end
    local buf = self.zipBuffers[id]
    if not buf or buf.total ~= total then
        buf = { total = total, chunks = {} }
        self.zipBuffers[id] = buf
    end
    buf.chunks[idx] = data
    for i = 0, total - 1 do
        if not buf.chunks[i] then return end
    end
    local joined = table.concat(buf.chunks)
    self.zipBuffers[id] = nil
    local C = getgenv().CHUNK_MODULE
    local Z = getgenv().ZIP_MODULE
    local packed = C and C.assemble and C.assemble(buf.chunks) or joined
    local out = Z and Z.unpack and Z.unpack(packed) or packed
    if self.onZip then self.onZip(id, out) end
end

return OpenRooms

]],
    ["CORE/chat_bridge.luau"] = [[
--!nocheck
local ChatBridge = {}
ChatBridge.__index = ChatBridge

local function svc(name)
    local ok, s = pcall(function()
        return game:GetService(name)
    end)
    return ok and s or nil
end

local function try(fn, ...)
    local ok, a, b = pcall(fn, ...)
    if ok then
        return a, b
    end
    return nil, tostring(a)
end

function ChatBridge.probe()
    local r = {}
    local TCS = svc("TextChatService")
    r.textChatService = TCS ~= nil
    if not TCS then
        return r
    end
    r.chatVersion = try(function() return tostring(TCS.ChatVersion) end)
    r.inputBarConfig = TCS:FindFirstChild("ChatInputBarConfiguration") ~= nil
    r.chatWindowConfig = TCS:FindFirstChild("ChatWindowConfiguration") ~= nil
    r.channelTabsConfig = TCS:FindFirstChild("ChannelTabsConfiguration") ~= nil
    local ch = Instance.new("TextChannel")
    r.textChannelCreatable = ch ~= nil
    r.hasSendInternal = ch and try(function() return typeof(ch.SendInternalAsync) end)
    r.hasDisplaySystem = ch and try(function() return typeof(ch.DisplaySystemMessage) end)
    r.hasMessageReceived = ch and try(function() return typeof(ch.MessageReceived) end)
    local win = Instance.new("TextChannelWindow")
    r.textChannelWindowCreatable = win ~= nil
    r.windowHasTarget = win and try(function() return typeof(win.Target) end)
    if win then
        win:Destroy()
    end
    ch:Destroy()
    return r
end

function ChatBridge.new(opts)
    opts = opts or {}
    local self = setmetatable({}, ChatBridge)
    self.transport = opts.transport
    self.onSelect = opts.onFileSelected
    self.name = opts.name or "Hidden"
    self.TCS = svc("TextChatService")
    self.channel = nil
    self.inputConfig = nil
    self.prevTarget = nil
    self.window = nil
    self.ready = false
    self.log = getgenv()["ttsScrollView"] or {}
    getgenv()["ttsScrollView"] = self.log
    if not self.TCS then
        return nil, "no_textchat"
    end
    self.inputConfig = self.TCS:FindFirstChild("ChatInputBarConfiguration")
    local ok, err = self:setup()
    if not ok then
        return nil, err
    end
    return self
end

function ChatBridge:setup()
    local existing = self.TCS:FindFirstChild(self.name)
    if existing and existing:IsA("TextChannel") then
        self.channel = existing
    else
        local ch = Instance.new("TextChannel")
        if not ch then
            return nil, "cannot_create_channel"
        end
        ch.Name = self.name
        ch.Parent = self.TCS
        self.channel = ch
    end
    self.ready = true
    self:syncLogs()
    self:interceptInput()
    return true
end

function ChatBridge:syncLogs()
    local log = self.log
    local function record(msg)
        if not msg or not msg.Text then
            return
        end
        local channelName = "?"
        pcall(function()
            channelName = msg.TextChannel and msg.TextChannel.Name or "?"
        end)
        local prefix = msg.PrefixText or ""
        log[#log + 1] = {
            sender = prefix ~= "" and prefix or "System",
            text = msg.Text,
            channel = channelName,
            ts = os.time(),
            kind = "native",
        }
        if #log > 200 then
            table.remove(log, 1)
        end
    end
    local ok, conn = pcall(function()
        return self.TCS.MessageReceived:Connect(record)
    end)
    self.logConn = ok and conn or nil
    local ok2, conn2 = pcall(function()
        return self.channel.MessageReceived:Connect(record)
    end)
    self.channelLogConn = ok2 and conn2 or nil
end

function ChatBridge:interceptInput()
    if not self.inputConfig then
        return
    end
    local prev = nil
    pcall(function()
        prev = self.inputConfig.OnIncomingMessage
    end)
    local function handler(msg)
        if not msg then
            return nil
        end
        local mine = false
        pcall(function()
            mine = msg.TextChannel == self.channel
        end)
        if mine then
            local text = msg.Text or ""
            if text ~= "" and self.transport then
                pcall(function()
                    self.transport:send("M\0" .. text)
                end)
            end
            pcall(function()
                self.channel:SendInternalAsync(text)
            end)
            return nil
        end
        if prev then
            return prev(msg)
        end
        return nil
    end
    pcall(function()
        self.inputConfig.OnIncomingMessage = handler
    end)
end

function ChatBridge:setActive(active)
    if not self.inputConfig then
        return
    end
    if active then
        if self.prevTarget == nil then
            pcall(function()
                self.prevTarget = self.inputConfig.TargetTextChannel
            end)
        end
        pcall(function()
            self.inputConfig.TargetTextChannel = self.channel
        end)
    else
        pcall(function()
            self.inputConfig.TargetTextChannel = self.prevTarget
        end)
        self.prevTarget = nil
    end
end

function ChatBridge:display(sender, text)
    if not self.channel then
        return nil
    end
    local line = tostring(sender) .. ": " .. tostring(text)
    local msg = try(function()
        return self.channel:SendInternalAsync(line)
    end)
    return msg ~= nil, msg
end

function ChatBridge:attachWindow(parent, size)
    if not parent then
        return nil
    end
    local win = Instance.new("TextChannelWindow")
    if not win then
        return nil
    end
    win.Name = "HiddenWindow"
    win.Size = size or UDim2.new(1, 0, 1, 0)
    win.BackgroundTransparency = 1
    pcall(function()
        win.Target = self.channel
    end)
    win.Parent = parent
    self.window = win
    return win
end

function ChatBridge:destroy()
    if self.logConn then
        pcall(function() self.logConn:Disconnect() end)
    end
    if self.channelLogConn then
        pcall(function() self.channelLogConn:Disconnect() end)
    end
    self:setActive(false)
    if self.window then
        pcall(function() self.window:Destroy() end)
    end
end

return ChatBridge

]],
    ["CORE/netless-protect.luau"] = [[
--!nocheck
local Netless = {}
Netless.__index = Netless

function Netless.new(opts)
    opts = opts or {}
    local self = setmetatable({}, Netless)
    self.players = game:GetService("Players")
    self.lp = self.players.LocalPlayer
    self.radius = opts.radius or 9e5
    self.running = false
    self._conns = {}
    self._oldFallen = nil
    self._oldSleep = nil
    return self
end

function Netless:start()
    if self.running then
        return self
    end
    self.running = true
    pcall(function()
        self._oldFallen = workspace.FallenPartsDestroyHeight
        workspace.FallenPartsDestroyHeight = 0 / 0
    end)
    pcall(function()
        self._oldSleep = settings().Physics.AllowSleep
        settings().Physics.AllowSleep = false
    end)
    self._conns[#self._conns + 1] = game:GetService("RunService").PreSimulation:Connect(function()
        pcall(function()
            self.lp.SimulationRadius = self.radius
        end)
    end)
    return self
end

function Netless:stop()
    self.running = false
    for _, conn in ipairs(self._conns) do
        pcall(function() conn:Disconnect() end)
    end
    self._conns = {}
    if self._oldFallen ~= nil then
        pcall(function() workspace.FallenPartsDestroyHeight = self._oldFallen end)
        self._oldFallen = nil
    end
    if self._oldSleep ~= nil then
        pcall(function() settings().Physics.AllowSleep = self._oldSleep end)
        self._oldSleep = nil
    end
end

function Netless:status()
    return {
        running = self.running,
        radius = select(2, pcall(function() return self.lp.SimulationRadius end)),
        fallen = select(2, pcall(function() return workspace.FallenPartsDestroyHeight end)),
        allowSleep = select(2, pcall(function() return settings().Physics.AllowSleep end)),
    }
end

return Netless
]],
    ["PHYSDATA/phys_channel.luau"] = [[
--!nocheck
local PhysChannel = {}
PhysChannel.__index = PhysChannel

local LEVELS = 16
local STEP = 0.001
local WINDOW = LEVELS * STEP
local MAGIC = { 15, 0, 15, 0 }

local function crc16(data)
    local crc = 0xFFFF
    for i = 1, #data do
        crc = bit32.bxor(crc, string.byte(data, i))
        for _ = 1, 8 do
            if bit32.band(crc, 1) == 1 then
                crc = bit32.bxor(bit32.rshift(crc, 1), 0xA001)
            else
                crc = bit32.rshift(crc, 1)
            end
        end
    end
    return crc
end

local function toNibbles(data)
    local out = {}
    for i = 1, #data do
        local b = string.byte(data, i)
        out[#out + 1] = math.floor(b / 16)
        out[#out + 1] = b % 16
    end
    return out
end

local function fromNibbles(nibbles)
    local bytes = {}
    for i = 1, #nibbles - 1, 2 do
        bytes[#bytes + 1] = string.char(nibbles[i] * 16 + nibbles[i + 1])
    end
    return table.concat(bytes)
end

function PhysChannel.new(opts)
    opts = opts or {}
    local self = setmetatable({}, PhysChannel)
    self.players = game:GetService("Players")
    self.lp = self.players.LocalPlayer
    self.interval = opts.interval or 0.1
    self.mode = opts.mode or "sp"
    self.onMessage = opts.onMessage
    self.OnMessage = opts.onMessage
    self.running = false
    self.stats = { sent = 0, received = 0, plateaus = 0, errors = 0 }
    self._symbol = 0
    self._symbolC = 0
    self._symbolV = 0
    self._frameIndex = 0
    self._hb = nil
    self._decoders = {}
    return self
end

function PhysChannel:_root(player)
    local char = player and player.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum and hum.RootPart then
        return hum.RootPart
    end
    return char and char:FindFirstChild("HumanoidRootPart")
end

function PhysChannel:_apply()
    local part = self:_root(self.lp)
    if not part then return end
    if self.mode == "v" or self.mode == "spv" then
        local vel = part.AssemblyLinearVelocity
        local grid = math.floor(vel.X / WINDOW) * WINDOW
        local sym = (self.mode == "spv") and self._symbolV or self._symbol
        pcall(function()
            part.AssemblyLinearVelocity = Vector3.new(grid + sym * STEP, vel.Y, vel.Z)
        end)
    end
    if self.mode == "v" then
        return
    end
    local base = part.Position
    local grid = Vector3.new(
        math.floor(base.X / WINDOW) * WINDOW,
        math.floor(base.Y / WINDOW) * WINDOW,
        math.floor(base.Z / WINDOW) * WINDOW
    )
    local symC = (self.mode == "spv") and self._symbolC or self._symbol
    local target = grid + Vector3.new(symC * STEP, 0, 0)
    pcall(function()
        part.CFrame = CFrame.new(target) * part.CFrame.Rotation
    end)
end

function PhysChannel:connect()
    if self.running then return self._conn end
    self.running = true
    self._hb = game:GetService("RunService").Heartbeat:Connect(function()
        self:_apply()
        self:_decodeAll()
    end)
    self._conn = {
        OnMessage = self.OnMessage,
        Send = function(_, text) return self:send(text) end,
        SendAsync = function(_, text) return self:sendAsync(text) end,
        Close = function() self:close() end,
    }
    return self._conn
end

function PhysChannel:sendAsync(data)
    return task.spawn(function() self:send(data) end)
end

function PhysChannel:_emit(level)
    if self.mode == "spv" then
        if self._frameIndex % 2 == 0 then
            self._symbolC = level
        else
            self._symbolV = level
        end
        self._frameIndex = self._frameIndex + 1
    else
        self._symbol = level
    end
    self:_apply()
    self.stats.plateaus = self.stats.plateaus + 1
    task.wait(self.interval)
end

function PhysChannel:send(data)
    data = tostring(data)
    if #data > 255 then data = data:sub(1, 255) end
    for _, m in ipairs(MAGIC) do self:_emit(m) end
    local nibbles = {}
    for _, n in ipairs(toNibbles(string.char(#data))) do nibbles[#nibbles + 1] = n end
    for _, n in ipairs(toNibbles(data)) do nibbles[#nibbles + 1] = n end
    local crc = crc16(data)
    for _, n in ipairs(nibbles) do
        self:_emit(n)
        self:_emit(LEVELS - 1 - n)
    end
    for _, n in ipairs(toNibbles(string.char(math.floor(crc / 256), crc % 256))) do
        self:_emit(n)
        self:_emit(LEVELS - 1 - n)
    end
    self._symbol = 0
    self._symbolC = 0
    self._symbolV = 0
    self._frameIndex = 0
    self.stats.sent = self.stats.sent + 1
    return true
end

function PhysChannel:_level(part, carrier)
    local value
    if carrier == "v" then
        value = part.AssemblyLinearVelocity.X
    else
        value = part.Position.X
    end
    local frac = value - math.floor(value / WINDOW) * WINDOW
    local level = math.floor(frac / STEP + 0.5)
    if level < 0 then level = 0 end
    if level > LEVELS - 1 then level = LEVELS - 1 end
    return level
end

function PhysChannel:_unusedLevel(part)
    local pos = part.Position
    local frac = pos.X - math.floor(pos.X / WINDOW) * WINDOW
    local level = math.floor(frac / STEP + 0.5)
    if level < 0 then level = 0 end
    if level > LEVELS - 1 then level = LEVELS - 1 end
    return level
end

function PhysChannel:_decoder(player)
    local d = self._decoders[player]
    if not d then
        d = { state = "magic", magicIndex = 1, nibbles = {}, pair = nil, length = nil, det = { c = {}, v = {} }, q = { c = {}, v = {} }, seq = 0 }
        self._decoders[player] = d
    end
    return d
end

function PhysChannel:_decodeAll()
    local carriers = { "c" }
    if self.mode == "v" then
        carriers = { "v" }
    elseif self.mode == "spv" then
        carriers = { "c", "v" }
    end
    for _, player in ipairs(self.players:GetPlayers()) do
        local part = self:_root(player)
        if part then
            local d = self:_decoder(player)
            local now = os.clock()
            local repeatAfter = (self.mode == "spv") and (self.interval * 2.5) or (self.interval * 0.85)
            for _, carrier in ipairs(carriers) do
                local det = d.det[carrier]
                local level = self:_level(part, carrier)
                if det.last == level then
                    if not det.fed then
                        if now - (det.since or 0) >= 0.05 then
                            det.fed = true
                            det.since = now
                            d.q[carrier][#d.q[carrier] + 1] = level
                        end
                    elseif now - (det.since or 0) >= repeatAfter then
                        det.since = now
                        d.q[carrier][#d.q[carrier] + 1] = level
                    end
                else
                    det.last = level
                    det.since = now
                    det.fed = false
                end
            end
            while true do
                local expected = "c"
                if self.mode == "v" then
                    expected = "v"
                elseif self.mode == "spv" and d.seq % 2 == 1 then
                    expected = "v"
                end
                local q = d.q[expected]
                if #q == 0 then
                    break
                end
                local value = table.remove(q, 1)
                d.seq = d.seq + 1
                self:_feed(player, d, value)
                if d.state == "magic" and d.magicIndex == 1 then
                    d.seq = 0
                end
            end
        end
    end
end

function PhysChannel:_feed(player, d, level)
    if d.state == "magic" then
        if level == MAGIC[d.magicIndex] then
            d.magicIndex = d.magicIndex + 1
            if d.magicIndex > #MAGIC then
                d.state = "pair"
                d.nibbles = {}
                d.pair = nil
            end
        else
            d.magicIndex = 1
        end
        return
    end
    if d.pair == nil then
        d.pair = level
        return
    end
    if level == d.pair then
        return
    end
    local value = d.pair
    d.pair = nil
    if level ~= LEVELS - 1 - value then
        d.state = "magic"
        d.magicIndex = 1
        self.stats.errors = self.stats.errors + 1
        return
    end
    d.nibbles[#d.nibbles + 1] = value
    if d.state == "pair" and #d.nibbles == 2 then
        d.length = d.nibbles[1] * 16 + d.nibbles[2]
        d.nibbles = {}
        d.state = "data"
        if d.length == 0 then
            d.state = "magic"
            d.magicIndex = 1
        end
        return
    end
    if d.state == "data" and #d.nibbles == d.length * 2 then
        d.data = d.nibbles
        d.nibbles = {}
        d.state = "crc"
        return
    end
    if d.state == "crc" and #d.nibbles == 4 then
        local text = fromNibbles(d.data)
        local got = d.nibbles[1] * 4096 + d.nibbles[2] * 256 + d.nibbles[3] * 16 + d.nibbles[4]
        if got == crc16(text) then
            self.stats.received = self.stats.received + 1
            if self.OnMessage then pcall(self.OnMessage, player, text) end
            if self.onMessage and self.onMessage ~= self.OnMessage then pcall(self.onMessage, player, text) end
        else
            self.stats.errors = self.stats.errors + 1
        end
        d.state = "magic"
        d.magicIndex = 1
        d.nibbles = {}
        d.length = nil
    end
end

function PhysChannel:close()
    self.running = false
    if self._hb then
        self._hb:Disconnect()
        self._hb = nil
    end
    self._symbol = 0
    self._symbolC = 0
    self._symbolV = 0
    self._frameIndex = 0
end

return PhysChannel
]],
    ["CHATDATA/chat_channel.luau"] = [[
--!nocheck
local ChatChannel = {}
ChatChannel.__index = ChatChannel

local CHUNK = 120
local PREFIX = "HC1"

local function crc16(data)
    local crc = 0xFFFF
    for i = 1, #data do
        crc = bit32.bxor(crc, string.byte(data, i))
        for _ = 1, 8 do
            if bit32.band(crc, 1) == 1 then
                crc = bit32.bxor(bit32.rshift(crc, 1), 0xA001)
            else
                crc = bit32.rshift(crc, 1)
            end
        end
    end
    return crc
end

local function b64(data)
    if typeof(crypt) == "table" and typeof(crypt.base64encode) == "function" then
        local ok, out = pcall(function() return crypt.base64encode(data) end)
        if ok then return out end
    end
    return nil
end

local function unb64(data)
    if typeof(crypt) == "table" and typeof(crypt.base64decode) == "function" then
        local ok, out = pcall(function() return crypt.base64decode(data) end)
        if ok then return out end
    end
    return nil
end

function ChatChannel.new(opts)
    opts = opts or {}
    local self = setmetatable({}, ChatChannel)
    self.tcs = game:GetService("TextChatService")
    self.lp = game:GetService("Players").LocalPlayer
    self.channel = nil
    self.speaker = nil
    self.signal = nil
    self.listeners = {}
    self.buffers = {}
    self.seen = {}
    self.seq = 0
    self.carrier = opts.carrier or "."
    self.running = false
    self.stats = { sent = 0, received = 0, chunks = 0, errors = 0 }
    return self
end

function ChatChannel:start()
    local channels = self.tcs:FindFirstChild("TextChannels")
    self.channel = channels and channels:FindFirstChild("RBXGeneral")
    if not self.channel then return nil, "no_channel" end
    self.speaker = self.channel:FindFirstChild(self.lp.Name)
    if not self.speaker then return nil, "no_speaker" end
    local okSig, sig = pcall(function() return self.tcs.ClientToServerMessageReplicateSignalV4 end)
    if not okSig then
        okSig, sig = pcall(function() return self.tcs.ClientToServerMessageReplicateSignalV2 end)
    end
    self.signal = okSig and sig or nil
    self.signalV4 = pcall(function() return self.tcs.ClientToServerMessageReplicateSignalV4 end)
    if not self.signal then return nil, "no_signal" end
    local ok, conn = pcall(function()
        return self.tcs.MessageReceived:Connect(function(msg)
            self:_onMessage(msg)
        end)
    end)
    self._conn = ok and conn or nil
    self.running = true
    return self
end

function ChatChannel:stop()
    self.running = false
    if self._conn then
        pcall(function() self._conn:Disconnect() end)
        self._conn = nil
    end
end

function ChatChannel:listen(kind, cb)
    self.listeners[kind] = self.listeners[kind] or {}
    self.listeners[kind][#self.listeners[kind] + 1] = cb
end

function ChatChannel:_fire(text, metadata, messageId)
    local sig = self.signal
    local ok, err
    if self.signalV4 then
        ok, err = pcall(replicatesignal, sig, text, metadata, messageId, self.speaker, self.channel, false, false, "", "")
    else
        ok, err = pcall(replicatesignal, sig, text, metadata, messageId, self.speaker, self.channel)
    end
    return ok, err
end

function ChatChannel:send(data)
    if not self.running then return nil, "not_started" end
    data = tostring(data)
    local encoded = b64(data)
    if not encoded then return nil, "no_base64" end
    self.seq = self.seq + 1
    local id = tostring(self.lp.UserId) .. "-" .. tostring(self.seq)
    local crc = crc16(data)
    local total = math.max(1, math.ceil(#encoded / CHUNK))
    local okSent, msg = false, nil
    if type(self.channel.SendInternalAsync) == "function" then
        okSent, msg = pcall(function() return self.channel:SendInternalAsync(self.carrier, "") end)
    end
    if not okSent or not msg then
        okSent, msg = pcall(function() return self.channel:SendAsync(self.carrier) end)
    end
    local messageId = okSent and msg and msg.MessageId or nil
    if not messageId then return nil, "no_message_id" end
    task.wait(1)
    for i = 0, total - 1 do
        local part = encoded:sub(i * CHUNK + 1, (i + 1) * CHUNK)
        local meta = table.concat({ PREFIX, id, tostring(i), tostring(total), tostring(crc), part }, "|")
        self:_fire(self.carrier, meta, messageId)
        self.stats.chunks = self.stats.chunks + 1
        task.wait(0.05)
    end
    self.stats.sent = self.stats.sent + 1
    return true
end

function ChatChannel:_onMessage(msg)
    local meta = nil
    pcall(function() meta = msg.Metadata end)
    if type(meta) ~= "string" then return end
    local prefix, id, idx, total, crc, part = meta:match("^(HC1)|([^|]+)|(%d+)|(%d+)|(%d+)|(.*)$")
    if not prefix then return end
    local key = id .. ":" .. idx
    if self.seen[key] then return end
    self.seen[key] = true
    local buf = self.buffers[id]
    if not buf then
        buf = { total = tonumber(total), parts = {} }
        self.buffers[id] = buf
    end
    buf.parts[tonumber(idx) + 1] = part
    for i = 1, buf.total do
        if not buf.parts[i] then return end
    end
    local encoded = table.concat(buf.parts, "", 1, buf.total)
    self.buffers[id] = nil
    local data = unb64(encoded)
    if not data then self.stats.errors = self.stats.errors + 1 return end
    if crc16(data) ~= tonumber(crc) then self.stats.errors = self.stats.errors + 1 return end
    self.stats.received = self.stats.received + 1
    local kind = data:sub(1, 1)
    local body = data:sub(3)
    local list = self.listeners[kind]
    if list then
        for _, cb in ipairs(list) do pcall(cb, body) end
    end
end

function ChatChannel:parse(meta)
    local prefix, id, idx, total, crc, part = tostring(meta):match("^(HC1)|([^|]+)|(%d+)|(%d+)|(%d+)|(.*)$")
    if not prefix then return nil end
    return { id = id, idx = tonumber(idx), total = tonumber(total), crc = tonumber(crc), part = part }
end

ChatChannel.crc16 = crc16

return ChatChannel
]],
    ["TOOLDATA/tool_channel.luau"] = [[
--!nocheck
local ToolChannel = {}
ToolChannel.__index = ToolChannel

local LEVELS = 16
local STEP = 0.001
local WINDOW = LEVELS * STEP
local MAGIC = { 15, 0, 15, 0 }
local NETLESS_VELOCITY = Vector3.new(0, 30.15, 0)
local NETLESS_MAGNITUDE = NETLESS_VELOCITY.Magnitude
local NETLESS_MASK = Vector3.new(1, 0, 1)

local function netlessVelocity(velocity)
    local magnitude = velocity.Magnitude
    if magnitude > 1 and magnitude < 100 then
        local unit = velocity.Unit
        if unit.Y > 0.25 or unit.Y < -0.75 then
            return velocity * (NETLESS_MAGNITUDE / velocity.Y)
        end
        velocity = unit * 125
    end
    return (velocity * NETLESS_MASK) + NETLESS_VELOCITY
end

local function crc16(data)
    local crc = 0xFFFF
    for i = 1, #data do
        crc = bit32.bxor(crc, string.byte(data, i))
        for _ = 1, 8 do
            if bit32.band(crc, 1) == 1 then
                crc = bit32.bxor(bit32.rshift(crc, 1), 0xA001)
            else
                crc = bit32.rshift(crc, 1)
            end
        end
    end
    return crc
end

local function toNibbles(data)
    local out = {}
    for i = 1, #data do
        local b = string.byte(data, i)
        out[#out + 1] = math.floor(b / 16)
        out[#out + 1] = b % 16
    end
    return out
end

local function fromNibbles(nibbles)
    local bytes = {}
    for i = 1, #nibbles - 1, 2 do
        bytes[#bytes + 1] = string.char(nibbles[i] * 16 + nibbles[i + 1])
    end
    return table.concat(bytes)
end

function ToolChannel.new(opts)
    opts = opts or {}
    local self = setmetatable({}, ToolChannel)
    self.players = game:GetService("Players")
    self.lp = self.players.LocalPlayer
    self.interval = opts.interval or 0.1
    self.onMessage = opts.onMessage
    self.OnMessage = opts.onMessage
    self.running = false
    self.stats = { sent = 0, received = 0, plateaus = 0, errors = 0 }
    self._symbol = 0
    self._hb = nil
    self._decoders = {}
    return self
end

function ToolChannel:_findTool(player)
    local char = player and player.Character
    local tool = char and char:FindFirstChildOfClass("Tool")
    if not tool then
        local bp = player and player:FindFirstChildOfClass("Backpack")
        tool = bp and bp:FindFirstChildOfClass("Tool")
    end
    return tool
end

function ToolChannel:claim()
    local tool = self:_findTool(self.lp)
    if not tool then
        return nil
    end
    local char = self.lp.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local bp = self.lp:FindFirstChildOfClass("Backpack")
    pcall(function() tool.Parent = char end)
    task.wait(0.25)
    if bp then
        for _ = 1, 2 do
            pcall(function() tool.Parent = char end)
            pcall(function() tool.Parent = bp end)
        end
    end
    if hum then
        pcall(function() tool.Parent = hum end)
    end
    pcall(function() tool.Parent = char end)
    self._claimed = tool
    local handle = tool:FindFirstChild("Handle")
    if handle then
        pcall(function()
            handle.CanTouch = false
            handle.CanCollide = false
            handle.Massless = true
        end)
        local anchor = char:FindFirstChild("HC_TOOL_ANCHOR")
        if not anchor and char then
            anchor = Instance.new("Part")
            anchor.Name = "HC_TOOL_ANCHOR"
            anchor.Size = Vector3.new(1, 1, 1)
            anchor.Transparency = 1
            anchor.CanCollide = false
            anchor.CanTouch = false
            anchor.CanQuery = false
            anchor.Massless = true
            anchor.Anchored = true
            anchor.Locked = true
            anchor.Parent = char
            anchor.CFrame = char:FindFirstChild("HumanoidRootPart") and char.HumanoidRootPart.CFrame or handle.CFrame
        end
        if anchor then
            self._anchor = anchor
            pcall(function()
                local weld = handle:FindFirstChild("HC_WELD") or Instance.new("WeldConstraint")
                weld.Name = "HC_WELD"
                weld.Part0 = anchor
                weld.Part1 = handle
                weld.Parent = handle
                handle.CFrame = anchor.CFrame
            end)
        end
    end
    if getgenv().NETLESS_PROTECT then
        pcall(function() getgenv().NETLESS_PROTECT:start() end)
    end
    return tool
end

function ToolChannel:_root(player)
    if player == self.lp and self._claimed and self._claimed.Parent then
        return self._claimed:FindFirstChild("Handle")
    end
    local tool = self:_findTool(player)
    return tool and tool:FindFirstChild("Handle")
end

function ToolChannel:_apply()
    local part = self:_root(self.lp)
    if not part then return end
    local base = part.Position
    local grid = Vector3.new(
        math.floor(base.X / WINDOW) * WINDOW,
        math.floor(base.Y / WINDOW) * WINDOW,
        math.floor(base.Z / WINDOW) * WINDOW
    )
    local target = grid + Vector3.new(self._symbol * STEP, 0, 0)
    pcall(function()
        part.CFrame = CFrame.new(target) * part.CFrame.Rotation
    end)
    local char = self.lp.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp and type(sethiddenproperty) == "function" then
        pcall(sethiddenproperty, part, "PhysicsRepRootPart", hrp)
        if type(InstanceHandle) == "table" and type(InstanceHandle.new) == "function" then
            local ok, ref = pcall(InstanceHandle.new, hrp)
            if ok then
                pcall(sethiddenproperty, part, "PhysicsRepRootRef", ref)
            end
        end
    end
    pcall(function()
        part.AssemblyLinearVelocity = netlessVelocity(part.AssemblyLinearVelocity)
    end)
end

function ToolChannel:connect()
    if self.running then return self._conn end
    self.running = true
    self._hb = game:GetService("RunService").Heartbeat:Connect(function()
        self:_apply()
        self:_decodeAll()
    end)
    self._conn = {
        OnMessage = self.OnMessage,
        Send = function(_, text) return self:send(text) end,
        SendAsync = function(_, text) return self:sendAsync(text) end,
        Close = function() self:close() end,
    }
    return self._conn
end

function ToolChannel:sendAsync(data)
    return task.spawn(function() self:send(data) end)
end

function ToolChannel:_emit(level)
    self._symbol = level
    self:_apply()
    self.stats.plateaus = self.stats.plateaus + 1
    task.wait(self.interval)
end

function ToolChannel:send(data)
    if not self._claimed then
        self:claim()
    end
    data = tostring(data)
    if #data > 255 then data = data:sub(1, 255) end
    for _, m in ipairs(MAGIC) do self:_emit(m) end
    local nibbles = {}
    for _, n in ipairs(toNibbles(string.char(#data))) do nibbles[#nibbles + 1] = n end
    for _, n in ipairs(toNibbles(data)) do nibbles[#nibbles + 1] = n end
    local crc = crc16(data)
    for _, n in ipairs(nibbles) do
        self:_emit(n)
        self:_emit(LEVELS - 1 - n)
    end
    for _, n in ipairs(toNibbles(string.char(math.floor(crc / 256), crc % 256))) do
        self:_emit(n)
        self:_emit(LEVELS - 1 - n)
    end
    self._symbol = 0
    self.stats.sent = self.stats.sent + 1
    return true
end

function ToolChannel:_level(part)
    local pos = part.Position
    local frac = pos.X - math.floor(pos.X / WINDOW) * WINDOW
    local level = math.floor(frac / STEP + 0.5)
    if level < 0 then level = 0 end
    if level > LEVELS - 1 then level = LEVELS - 1 end
    return level
end

function ToolChannel:_decoder(player)
    local d = self._decoders[player]
    if not d then
        d = { state = "magic", magicIndex = 1, nibbles = {}, pair = nil, length = nil, fed = false }
        self._decoders[player] = d
    end
    return d
end

function ToolChannel:_decodeAll()
    for _, player in ipairs(self.players:GetPlayers()) do
        local part = self:_root(player)
        if part then
            local level = self:_level(part)
            local d = self:_decoder(player)
            local now = os.clock()
            if d.last == level then
                if not d.fed then
                    if now - (d.since or 0) >= 0.05 then
                        d.fed = true
                        d.since = now
                        self:_feed(player, d, level)
                    end
                elseif now - (d.since or 0) >= self.interval * 0.85 then
                    d.since = now
                    self:_feed(player, d, level)
                end
            else
                d.last = level
                d.since = now
                d.fed = false
            end
        end
    end
end

function ToolChannel:_feed(player, d, level)
    if d.state == "magic" then
        if level == MAGIC[d.magicIndex] then
            d.magicIndex = d.magicIndex + 1
            if d.magicIndex > #MAGIC then
                d.state = "pair"
                d.nibbles = {}
                d.pair = nil
            end
        else
            d.magicIndex = 1
        end
        return
    end
    if d.pair == nil then
        d.pair = level
        return
    end
    if level == d.pair then
        return
    end
    local value = d.pair
    d.pair = nil
    if level ~= LEVELS - 1 - value then
        d.state = "magic"
        d.magicIndex = 1
        self.stats.errors = self.stats.errors + 1
        return
    end
    d.nibbles[#d.nibbles + 1] = value
    if d.state == "pair" and #d.nibbles == 2 then
        d.length = d.nibbles[1] * 16 + d.nibbles[2]
        d.nibbles = {}
        d.state = "data"
        if d.length == 0 then
            d.state = "magic"
            d.magicIndex = 1
        end
        return
    end
    if d.state == "data" and #d.nibbles == d.length * 2 then
        d.data = d.nibbles
        d.nibbles = {}
        d.state = "crc"
        return
    end
    if d.state == "crc" and #d.nibbles == 4 then
        local text = fromNibbles(d.data)
        local got = d.nibbles[1] * 4096 + d.nibbles[2] * 256 + d.nibbles[3] * 16 + d.nibbles[4]
        if got == crc16(text) then
            self.stats.received = self.stats.received + 1
            if self.OnMessage then pcall(self.OnMessage, player, text) end
            if self.onMessage and self.onMessage ~= self.OnMessage then pcall(self.onMessage, player, text) end
        else
            self.stats.errors = self.stats.errors + 1
        end
        d.state = "magic"
        d.magicIndex = 1
        d.nibbles = {}
        d.length = nil
    end
end

function ToolChannel:close()
    self.running = false
    if self._claimed then
        local handle = self._claimed:FindFirstChild("Handle")
        if handle then
            pcall(function() sethiddenproperty(handle, "PhysicsRepRootPart", nil) end)
            pcall(function() sethiddenproperty(handle, "PhysicsRepRootRef", nil) end)
        end
    end
    if self._anchor then
        pcall(function() self._anchor:Destroy() end)
        self._anchor = nil
    end
    if getgenv().NETLESS_PROTECT then
        pcall(function() getgenv().NETLESS_PROTECT:stop() end)
    end
    if self._hb then
        self._hb:Disconnect()
        self._hb = nil
    end
    self._symbol = 0
end

return ToolChannel
]],
    ["WEBHOOK/webhook_channel.luau"] = [[
--!nocheck
local Webhook = {}
Webhook.__index = Webhook

local PREFIX = "HCW1"
local CHUNK = 180

local function crc16(data)
    local crc = 0xFFFF
    for i = 1, #data do
        crc = bit32.bxor(crc, string.byte(data, i))
        for _ = 1, 8 do
            if bit32.band(crc, 1) == 1 then
                crc = bit32.bxor(bit32.rshift(crc, 1), 0xA001)
            else
                crc = bit32.rshift(crc, 1)
            end
        end
    end
    return crc
end

local function b64(data)
    if typeof(crypt) == "table" and typeof(crypt.base64encode) == "function" then
        local ok, out = pcall(function() return crypt.base64encode(data) end)
        if ok then return out end
    end
    return nil
end

local function unb64(data)
    if typeof(crypt) == "table" and typeof(crypt.base64decode) == "function" then
        local ok, out = pcall(function() return crypt.base64decode(data) end)
        if ok then return out end
    end
    return nil
end

function Webhook.new(opts)
    opts = opts or {}
    local self = setmetatable({}, Webhook)
    self.url = opts.url or "https://webhook.site/"
    self.token = opts.token or self.url:match("webhook%.site/([%w%-]+)")
    self.poll = opts.poll or 1.5
    self.listeners = {}
    self.buffers = {}
    self.zipBuffers = {}
    self.seen = {}
    self.running = false
    self.seq = 0
    self.stats = { sent = 0, received = 0, chunks = 0, errors = 0, polls = 0 }
    self.onZip = nil
    getgenv()._WEBHOOK_GEN = (getgenv()._WEBHOOK_GEN or 0) + 1
    self.gen = getgenv()._WEBHOOK_GEN
    getgenv()._WEBHOOK_INSTANCES = getgenv()._WEBHOOK_INSTANCES or {}
    for _, other in ipairs(getgenv()._WEBHOOK_INSTANCES) do
        if other ~= self and other.running then
            pcall(function() other:stop() end)
        end
    end
    getgenv()._WEBHOOK_INSTANCES[#getgenv()._WEBHOOK_INSTANCES + 1] = self
    return self
end

function Webhook:start()
    if self.running then return self end
    if not self.token then return nil, "no_token" end
    self.running = true
    task.spawn(function()
        while self.running do
            pcall(function() self:_poll() end)
            task.wait(self.poll)
        end
    end)
    return self
end

function Webhook:stop()
    self.running = false
end

function Webhook:listen(kind, cb)
    self.listeners[kind] = self.listeners[kind] or {}
    self.listeners[kind][#self.listeners[kind] + 1] = cb
end

function Webhook:_post(body)
    local ok, res = pcall(request, {
        Url = self.url,
        Method = "POST",
        Body = body,
        Headers = { ["Content-Type"] = "text/plain" },
    })
    return ok, res
end

function Webhook:_getRequests()
    local ok, res = pcall(game.HttpGet, game, "https://webhook.site/token/" .. self.token .. "/requests?sorting=newest&per_page=50", false)
    if not ok or type(res) ~= "string" then return {} end
    local okD, data = pcall(function() return game:GetService("HttpService"):JSONDecode(res) end)
    if not okD or type(data) ~= "table" or type(data.data) ~= "table" then return {} end
    return data.data
end

function Webhook:send(data)
    data = tostring(data)
    local encode = true
    local s = getgenv()["HiddenChannelSettings"]
    if type(s) == "table" and s.Encode == false then
        encode = false
    end
    local encoded
    if encode then
        local raw = b64(data)
        if not raw then return nil, "no_base64" end
        encoded = "b:" .. raw
    else
        encoded = "r:" .. data
    end
    self.seq = self.seq + 1
    local id = tostring(game:GetService("Players").LocalPlayer.UserId) .. "-" .. self.seq
    local crc = crc16(data)
    local total = math.max(1, math.ceil(#encoded / CHUNK))
    for i = 0, total - 1 do
        local part = encoded:sub(i * CHUNK + 1, (i + 1) * CHUNK)
        local body = table.concat({ PREFIX, id, tostring(i), tostring(total), tostring(crc), part }, "|")
        self:_post(body)
        self.stats.chunks = self.stats.chunks + 1
        task.wait(0.15)
    end
    self.stats.sent = self.stats.sent + 1
    return true
end

function Webhook:echo(data)
    return self:send("ECHO:" .. tostring(data))
end

function Webhook:sendZip(id, data)
    local C = getgenv().CHUNK_MODULE
    local Z = getgenv().ZIP_MODULE
    if not C or not Z then return nil, "zip_missing" end
    local packed = Z.pack(data)
    local chunks = C.split(packed, 180)
    local sent = 0
    for _, ch in ipairs(chunks) do
        local payload = "Z\0" .. tostring(id) .. "\0" .. tostring(ch.idx) .. "\0"
            .. tostring(ch.total) .. "\0" .. ch.method .. "\0" .. ch.data
        if self:send(payload) then sent = sent + 1 end
    end
    return sent == #chunks, sent
end

function Webhook:_zip(payload)
    local id, idxS, totalS, method, data = payload:match("^([^\0]*)\0([^\0]*)\0([^\0]*)\0([^\0]*)\0(.*)$")
    if not id then return end
    local idx, total = tonumber(idxS), tonumber(totalS)
    if not idx or not total then return end
    local buf = self.zipBuffers[id]
    if not buf or buf.total ~= total then
        buf = { total = total, chunks = {} }
        self.zipBuffers[id] = buf
    end
    buf.chunks[idx] = { idx = idx, method = method, data = data }
    for i = 0, total - 1 do
        if not buf.chunks[i] then return end
    end
    local C = getgenv().CHUNK_MODULE
    local Z = getgenv().ZIP_MODULE
    local packed = C and C.assemble and C.assemble(buf.chunks) or nil
    self.zipBuffers[id] = nil
    if not packed then return end
    local out = Z and Z.unpack and Z.unpack(packed) or packed
    if self.onZip then pcall(self.onZip, id, out) end
end

function Webhook:_handle(content)
    local prefix, id, idx, total, crc, part = content:match("^(HCW1)|([^|]+)|(%d+)|(%d+)|(%d+)|(.*)$")
    if not prefix then return end
    local myId = tostring(game:GetService("Players").LocalPlayer.UserId) .. "-"
    if id:sub(1, #myId) == myId then return end
    local key = id .. ":" .. idx
    if self.seen[key] then return end
    self.seen[key] = true
    local buf = self.buffers[id]
    if not buf then
        buf = { total = tonumber(total), parts = {} }
        self.buffers[id] = buf
    end
    if part:sub(1, 2) == "b:" then
        part = "B" .. part:sub(3)
    elseif part:sub(1, 2) == "r:" then
        part = "R" .. part:sub(3)
    end
    buf.parts[tonumber(idx) + 1] = part
    for i = 1, buf.total do
        if not buf.parts[i] then return end
    end
    local encoded = table.concat(buf.parts, "", 1, buf.total)
    self.buffers[id] = nil
    local data
    if encoded:sub(1, 1) == "R" then
        data = encoded:sub(2)
    else
        if encoded:sub(1, 1) == "B" then
            encoded = encoded:sub(2)
        end
        data = unb64(encoded)
    end
    if not data or crc16(data) ~= tonumber(crc) then
        self.stats.errors = self.stats.errors + 1
        return
    end
    self.stats.received = self.stats.received + 1
    local kind = data:sub(1, 1)
    local body = data:sub(3)
    if kind == "Z" then
        self:_zip(body)
    end
    local list = self.listeners[kind]
    if list then
        for _, cb in ipairs(list) do pcall(cb, body) end
    end
end

function Webhook:_poll()
    if self.gen ~= (getgenv()._WEBHOOK_GEN or self.gen) then
        self.running = false
        return
    end
    self.stats.polls = self.stats.polls + 1
    for _, req in ipairs(self:_getRequests()) do
        local uid = req.uuid or req.id
        if uid and not self.seen["req:" .. tostring(uid)] and type(req.content) == "string" then
            self.seen["req:" .. tostring(uid)] = true
            self:_handle(req.content)
        end
    end
end

return Webhook
]],
    ["CORE/ws_channel.luau"] = [[
--!nocheck
local WSChannel = {}
WSChannel.__index = WSChannel

local function loadM(envKey, path)
    local ok, src = pcall(function()
        return getgenv()[envKey]
    end)
    if not ok or type(src) ~= "string" or #src == 0 then
        src = nil
    end
    if src == nil and type(game.HttpGet) == "function" then
        local okGet, res = pcall(function()
            return game:HttpGet("http://127.0.0.1:8767/" .. path, true)
        end)
        if okGet and type(res) == "string" and #res > 0 then
            src = res
        end
    end
    if src == nil then
        return nil
    end
    local loader = loadstring(src)
    if not loader then
        return nil
    end
    local okRun, mod = pcall(loader)
    return okRun and mod or nil
end

local Wire = loadM("WIRE_SRC", "HiddenChannelProject/CORE/p2p_wire.lua")
local Snapshots = loadM("SNAPSHOTS_SRC", "HiddenChannelProject/CORE/instance_snapshots.luau")
local ZipCodec = loadM("ZIP_SRC", "HiddenChannelProject/CORE/zip_codec.luau")
local Chunker = loadM("CHUNKER_SRC", "HiddenChannelProject/CORE/chunker.luau")

function WSChannel.new(opts)
    opts = opts or {}
    local self = setmetatable({}, WSChannel)
    self.url = opts.url or "ws://127.0.0.1:8767"
    self.transport = opts.transport
    self.onMessage = opts.onMessage
    self.ws = nil
    self.running = false
    self.stats = { sent = 0, received = 0 }
    self.channels = {}
    self.listeners = {}
    self.prevOnMessage = nil
    self.zipBuffers = {}
    self.onZip = opts.onZip
    return self
end

function WSChannel:sendZip(id, data)
    if not ZipCodec or not Chunker then
        return nil, "zip_modules_missing"
    end
    local packed = ZipCodec.pack(data)
    local chunks = Chunker.split(packed, 180)
    local n = 0
    for _, c in ipairs(chunks) do
        local payload = "Z\0" .. tostring(id) .. "\0" .. tostring(c.idx) .. "\0"
            .. tostring(c.total) .. "\0" .. c.method .. "\0" .. c.data
        local ok = self:send(payload)
        if ok then
            n = n + 1
        end
    end
    return n == #chunks, n
end

function WSChannel:onZipFrame(payload)
    if not Chunker then
        return
    end
    local id, idxS, totalS, method, data = string.match(payload, "^([^\0]*)\0([^\0]*)\0([^\0]*)\0([^\0]*)\0(.*)$")
    if not id then
        return
    end
    local idx, total = tonumber(idxS), tonumber(totalS)
    if not idx or not total then
        return
    end
    local buf = self.zipBuffers[id]
    if not buf or buf.total ~= total then
        buf = { total = total, chunks = {} }
        self.zipBuffers[id] = buf
    end
    buf.chunks[idx] = { idx = idx, method = method, data = data }
    local complete = true
    for i = 0, total - 1 do
        if not buf.chunks[i] then
            complete = false
            break
        end
    end
    if not complete then
        return
    end
    local packed = Chunker.assemble(buf.chunks)
    self.zipBuffers[id] = nil
    if not packed then
        return
    end
    local out = ZipCodec.unpack(packed)
    if out and self.onZip then
        self.onZip(id, out)
    end
end

function WSChannel:start()
    if self.running then
        return self
    end
    local ok, ws = pcall(function()
        return WebSocket.connect(self.url)
    end)
    if not ok or not ws then
        return nil, "connect_failed:" .. tostring(ws)
    end
    self.ws = ws
    self.running = true
    ws.OnMessage:Connect(function(message)
        self.stats.received = self.stats.received + 1
        self:onFrame(message)
    end)
    ws.OnClose:Connect(function()
        self.running = false
    end)
    return self
end

function WSChannel:stop()
    if self.ws then
        pcall(function() self.ws:Close() end)
    end
    self.running = false
end

function WSChannel:echo(data)
    if not self.ws or not self.running then
        return nil, "not_connected"
    end
    local ok, err = pcall(function()
        self.ws:Send("ECHO:" .. tostring(data))
    end)
    return ok, ok and nil or tostring(err)
end

function WSChannel:send(data)
    if not self.ws or not self.running then
        return nil, "not_connected"
    end
    local ok, err = pcall(function()
        self.ws:Send(data)
    end)
    if ok then
        self.stats.sent = self.stats.sent + 1
    end
    return ok, ok and nil or tostring(err)
end

function WSChannel:connectChannel(id, cb)
    self.channels[tostring(id)] = cb
end

function WSChannel:onFrame(data)
    if type(data) ~= "string" then
        return
    end
    local kind = string.sub(data, 1, 1)
    if kind == "S" and Snapshots then
        local ok, inst = pcall(function()
            return Snapshots.deserialize(string.sub(data, 3), workspace)
        end)
        if ok and inst then
            for _, cb in pairs(self.channels) do
                cb(inst)
            end
        end
    elseif kind == "D" and Wire then
        local wire = Wire.new()
        local pos = 3
        while pos <= #data do
            local childData, np = wire:readStr(data, pos)
            if not childData then
                break
            end
            local ok, inst = pcall(function()
                return Snapshots.deserialize(childData, workspace)
            end)
            if ok and inst then
                for _, cb in pairs(self.channels) do
                    cb(inst)
                end
            end
            pos = np
        end
    elseif kind == "M" then
        if self.onMessage then
            self.onMessage(string.sub(data, 3))
        end
    elseif kind == "1" then
        if self.onMessage then
            self.onMessage("1|" .. string.sub(data, 3))
        end
    elseif kind == "2" then
        self:onFrame("I\0" .. string.sub(data, 3))
    elseif kind == "3" then
        self:onFrame("R\0" .. string.sub(data, 3))
    elseif kind == "Z" then
        self:onZipFrame(string.sub(data, 3))
    elseif kind == "E" then
        if self.listeners[kind] then
            for _, cb in ipairs(self.listeners[kind]) do cb(data) end
        end
    end
    if self.listeners[kind] then
        for _, cb in ipairs(self.listeners[kind]) do
            cb(string.sub(data, 3))
        end
    end
end

function WSChannel:listen(kind, cb)
    kind = tostring(kind)
    self.listeners[kind] = self.listeners[kind] or {}
    self.listeners[kind][#self.listeners[kind] + 1] = cb
end

function WSChannel:sendSnapshot(inst)
    if not Snapshots then
        return nil, "snapshots_missing"
    end
    local ok, data = pcall(function()
        return Snapshots.serialize(inst or workspace)
    end)
    if not ok or not data then
        return nil, "serialize_failed"
    end
    return self:send("S\0" .. data)
end

function WSChannel:sendDelta(inst)
    if not Snapshots then
        return nil, "snapshots_missing"
    end
    local ok, data = pcall(function()
        return Snapshots.serialize(inst)
    end)
    if not ok or not data then
        return nil, "serialize_failed"
    end
    return self:send("D\0" .. data)
end

return WSChannel

]],
    ["CORE/zip_codec.luau"] = [[
--!nocheck
local ZipCodec = {}
ZipCodec.__index = ZipCodec

local HAVE_CRYPT = typeof(crypt) == "table"
local HAVE_LZ4 = HAVE_CRYPT and typeof(crypt.lz4compress) == "function"
local HAVE_HASH = HAVE_CRYPT and typeof(crypt.hash) == "function"

local CRC_TABLE = {}
for i = 0, 255 do
    local c = i
    for _ = 1, 8 do
        if c % 2 == 1 then
            c = bit32.bxor(0xEDB88320, math.floor(c / 2))
        else
            c = math.floor(c / 2)
        end
    end
    CRC_TABLE[i] = c
end

function ZipCodec.crc32(data)
    if HAVE_HASH then
        local ok, h = pcall(function() return crypt.hash(data, "crc32") end)
        if ok and type(h) == "string" then
            return h
        end
    end
    local c = 0xFFFFFFFF
    for i = 1, #data do
        local b = string.byte(data, i)
        local idx = bit32.band(bit32.bxor(c, b), 0xFF)
        c = bit32.bxor(CRC_TABLE[idx], bit32.band(bit32.rshift(c, 8), 0xFFFFFF))
    end
    return string.format("%08x", bit32.bxor(c, 0xFFFFFFFF))
end

function ZipCodec.compress(data)
    if HAVE_LZ4 then
        local ok, packed = pcall(function() return crypt.lz4compress(data) end)
        if ok and type(packed) == "string" then
            return "L", packed
        end
    end
    return "R", data
end

function ZipCodec.decompress(method, data, expected)
    if method == "L" then
        if not HAVE_LZ4 then
            return nil, "no_lz4"
        end
        local ok, out
        if expected then
            ok, out = pcall(function() return crypt.lz4decompress(data, expected) end)
        else
            ok, out = pcall(function() return crypt.lz4decompress(data) end)
        end
        if not ok then
            return nil, tostring(out)
        end
        return out
    end
    return data
end

function ZipCodec.pack(data)
    local method, packed = ZipCodec.compress(data)
    local crc = ZipCodec.crc32(data)
    return "ZP" .. method .. string.format("%08s", crc):gsub(" ", "0")
        .. string.format("%08x", #packed) .. string.format("%08x", #data) .. packed
end

function ZipCodec.unpack(blob)
    if type(blob) ~= "string" or #blob < 28 or blob:sub(1, 2) ~= "ZP" then
        return nil, "bad_zip"
    end
    local method = blob:sub(3, 3)
    local crc = blob:sub(4, 11)
    local len = tonumber(blob:sub(12, 19), 16)
    local expected = tonumber(blob:sub(20, 27), 16)
    local packed = blob:sub(28)
    if len == nil or #packed ~= len then
        return nil, "bad_len"
    end
    local out, err = ZipCodec.decompress(method, packed, expected)
    if not out then
        return nil, err
    end
    if ZipCodec.crc32(out) ~= crc then
        return nil, "crc_mismatch"
    end
    return out
end

return ZipCodec

]],
    ["CORE/chunker.luau"] = [[
--!nocheck
local Chunker = {}
Chunker.__index = Chunker

local HAVE_CRYPT = typeof(crypt) == "table"
local HAVE_B64 = HAVE_CRYPT and typeof(crypt.base64encode) == "function" and typeof(crypt.base64decode) == "function"

local function toHex(data)
    return (data:gsub(".", function(c) return string.format("%02x", string.byte(c)) end))
end

local function fromHex(hex)
    return (hex:gsub("%x%x", function(pair) return string.char(tonumber(pair, 16)) end))
end

function Chunker.encode(data)
    if HAVE_B64 then
        local ok, b = pcall(function() return crypt.base64encode(data) end)
        if ok and type(b) == "string" then
            return "B", b
        end
    end
    return "H", toHex(data)
end

function Chunker.decode(method, data)
    if method == "B" and HAVE_B64 then
        local ok, out = pcall(function() return crypt.base64decode(data) end)
        if ok then
            return out
        end
    end
    if method == "H" then
        return fromHex(data)
    end
    return nil, "decode_failed"
end

function Chunker.split(blob, size)
    size = size or 180
    local chunks = {}
    local total = math.ceil(#blob / size)
    for i = 1, total do
        local part = string.sub(blob, (i - 1) * size + 1, i * size)
        local method, encoded = Chunker.encode(part)
        chunks[i] = {
            idx = i - 1,
            total = total,
            method = method,
            data = encoded,
        }
    end
    return chunks
end

function Chunker.assemble(chunks)
    local maxIdx = -1
    local byIdx = {}
    for _, c in pairs(chunks) do
        if c and c.idx and c.data then
            byIdx[c.idx] = c
            if c.idx > maxIdx then
                maxIdx = c.idx
            end
        end
    end
    for i = 0, maxIdx do
        if not byIdx[i] then
            return nil, "missing_chunk:" .. tostring(i)
        end
    end
    local out = {}
    for i = 0, maxIdx do
        local c = byIdx[i]
        local decoded = Chunker.decode(c.method, c.data)
        if not decoded then
            return nil, "decode_failed:" .. tostring(i)
        end
        out[#out + 1] = decoded
    end
    return table.concat(out)
end

return Chunker

]],
    ["CORE/instance_snapshots.luau"] = [[
--!nocheck
local Snapshots = {}
Snapshots.__index = Snapshots

local function loadM(envKey, path)
    local ok, src = pcall(function()
        return getgenv()[envKey]
    end)
    if not ok or type(src) ~= "string" or #src == 0 then
        src = nil
    end
    if src == nil and type(httpget) == "function" then
        local okGet, res = pcall(httpget, "http://127.0.0.1:8767/" .. path)
        if okGet and type(res) == "string" and #res > 0 then
            src = res
        end
    end
    if src == nil then
        return nil
    end
    local loader = loadstring(src)
    if not loader then
        return nil
    end
    local okRun, mod = pcall(loader)
    return okRun and mod or nil
end

local Wire = loadM("WIRE_SRC", "HiddenChannelProject/CORE/p2p_wire.lua")

function Snapshots.serialize(inst)
    if Wire == nil then
        return nil, "wire_missing"
    end
    local wire = Wire.new()
    return wire:packInstance(inst)
end

function Snapshots.deserialize(data, parent)
    if Wire == nil then
        return nil, "wire_missing"
    end
    if type(data) ~= "string" then
        return nil, "bad_data"
    end
    local wire = Wire.new()
    local ok, inst = pcall(function()
        return wire:unpackInstance(data, parent)
    end)
    if not ok then
        return nil, inst
    end
    return inst
end

function Snapshots.clone(inst, parent)
    local data = Snapshots.serialize(inst)
    if not data then
        return nil
    end
    return Snapshots.deserialize(data, parent)
end

function Snapshots.apply(inst, data)
    local clone = Snapshots.deserialize(data, inst.Parent)
    if not clone then
        return nil
    end
    inst:Destroy()
    clone.Name = inst.Name
    return clone
end

return Snapshots

]],
    ["CORE/p2p_wire.lua"] = [[
--!nocheck
local Wire = {}
Wire.__index = Wire

local function packF(v)
    return string.pack("<f", v)
end

local function packD(v)
    return string.pack("<d", v)
end

local function packU8(v)
    return string.char(v % 256)
end

local function packU16(v)
    return string.pack("<I2", v)
end

local function packU32(v)
    return string.pack("<I4", v)
end

local function packStr(s)
    s = tostring(s or "")
    return packU16(#s) .. s
end

local function packVec3(v)
    return string.pack("<fff", v.X, v.Y, v.Z)
end

local function packColor3(c)
    return string.pack("<fff", c.R, c.G, c.B)
end

function Wire.new()
    local self = setmetatable({}, Wire)
    self.buf = {}
    self.pos = 1
    return self
end

function Wire:writeF(v)
    self.buf[#self.buf + 1] = packF(v)
    return self
end

function Wire:writeD(v)
    self.buf[#self.buf + 1] = packD(v)
    return self
end

function Wire:writeU8(v)
    self.buf[#self.buf + 1] = packU8(v)
    return self
end

function Wire:writeU16(v)
    self.buf[#self.buf + 1] = packU16(v)
    return self
end

function Wire:writeU32(v)
    self.buf[#self.buf + 1] = packU32(v)
    return self
end

function Wire:writeStr(s)
    self.buf[#self.buf + 1] = packStr(s)
    return self
end

function Wire:writeVec3(v)
    self.buf[#self.buf + 1] = packVec3(v)
    return self
end

function Wire:writeColor3(c)
    self.buf[#self.buf + 1] = packColor3(c)
    return self
end

function Wire:bytes()
    return table.concat(self.buf)
end

function Wire:readF(data, pos)
    local v = string.unpack("<f", data, pos)
    return v, pos + 4
end

function Wire:readD(data, pos)
    local v = string.unpack("<d", data, pos)
    return v, pos + 8
end

function Wire:readU8(data, pos)
    local v = string.byte(data, pos)
    return v, pos + 1
end

function Wire:readU16(data, pos)
    local v = string.unpack("<I2", data, pos)
    return v, pos + 2
end

function Wire:readU32(data, pos)
    local v = string.unpack("<I4", data, pos)
    return v, pos + 4
end

function Wire:readStr(data, pos)
    local n = string.unpack("<I2", data, pos)
    pos = pos + 2
    local s = string.sub(data, pos, pos + n - 1)
    return s, pos + n
end

function Wire:readVec3(data, pos)
    local x, y, z = string.unpack("<fff", data, pos)
    return Vector3.new(x, y, z), pos + 12
end

function Wire:readColor3(data, pos)
    local r, g, b = string.unpack("<fff", data, pos)
    return Color3.new(r, g, b), pos + 12
end

local PROPS = {
    "Name",
    "Position",
    "Orientation",
    "Size",
    "Color",
    "Transparency",
    "Anchored",
    "CanCollide",
    "Massless",
}

function Wire:packInstance(inst)
    if not inst then
        return nil, "nil_instance"
    end
    local okName, name = pcall(function() return inst.Name end)
    local okClass, class = pcall(function() return inst.ClassName end)
    self:writeStr(okClass and class or "Instance")
    self:writeStr(okName and name or "")
    for _, prop in ipairs(PROPS) do
        local ok, v = pcall(function() return inst[prop] end)
        if ok and v ~= nil then
            if prop == "Name" then
                self:writeU8(1)
            elseif prop == "Position" or prop == "Orientation" then
                self:writeU8(2)
                self:writeVec3(v)
            elseif prop == "Size" then
                self:writeU8(3)
                self:writeVec3(v)
            elseif prop == "Color" then
                self:writeU8(4)
                self:writeColor3(v)
            elseif prop == "Transparency" then
                self:writeU8(5)
                self:writeF(v)
            elseif prop == "Anchored" or prop == "CanCollide" or prop == "Massless" then
                self:writeU8(6)
                self:writeU8(v and 1 or 0)
            else
                self:writeU8(0)
            end
        end
    end
    self:writeU8(0xFF)
    local okKids = pcall(function() return inst:GetChildren() end)
    local n = 0
    if okKids then
        for _, c in ipairs(inst:GetChildren()) do
            n = n + 1
        end
    end
    self:writeU16(n)
    if okKids then
        for _, c in ipairs(inst:GetChildren()) do
            local childWire = Wire.new()
            local childData = childWire:packInstance(c)
            if childData then
                self:writeStr(childData)
            end
        end
    end
    return self:bytes()
end

function Wire:unpackInstance(data, parent)
    local class, pos = self:readStr(data, 1)
    local name, pos2 = self:readStr(data, pos)
    local inst = Instance.new(class)
    inst.Name = name
    inst.Parent = parent
    while true do
        local tag = string.byte(data, pos2)
        pos2 = pos2 + 1
        if tag == 0xFF then
            break
        end
        if tag == 1 then
            local v, np = self:readStr(data, pos2)
            inst.Name = v
            pos2 = np
        elseif tag == 2 or tag == 3 then
            local v, np = self:readVec3(data, pos2)
            local prop = tag == 2 and "Position" or "Size"
            pcall(function() inst[prop] = v end)
            pos2 = np
        elseif tag == 4 then
            local v, np = self:readColor3(data, pos2)
            pcall(function() inst.Color = v end)
            pos2 = np
        elseif tag == 5 then
            local v, np = self:readF(data, pos2)
            pcall(function() inst.Transparency = v end)
            pos2 = np
        elseif tag == 6 then
            local v, np = self:readU8(data, pos2)
            local prop = "Anchored"
            if inst:IsA("BasePart") then
                if v == 1 then
                    prop = "Anchored"
                end
            end
            pos2 = np
        end
    end
    local n = string.unpack("<I2", data, pos2)
    pos2 = pos2 + 2
    for _ = 1, n do
        local childData, np = self:readStr(data, pos2)
        if childData then
            local childWire = Wire.new()
            childWire:unpackInstance(childData, inst)
            pos2 = np
        end
    end
    return inst
end

function Wire:clone(inst, parent)
    local data = self:packInstance(inst)
    if not data then
        return nil
    end
    return self:unpackInstance(data, parent)
end

return Wire

]],
    ["CORE/p2p_replicator.luau"] = [[
--!nocheck
local Replicator = {}
Replicator.__index = Replicator

local function loadM(envKey, path)
    local ok, src = pcall(function()
        return getgenv()[envKey]
    end)
    if not ok or type(src) ~= "string" or #src == 0 then
        src = nil
    end
    if src == nil and type(httpget) == "function" then
        local okGet, res = pcall(httpget, "http://127.0.0.1:8767/" .. path)
        if okGet and type(res) == "string" and #res > 0 then
            src = res
        end
    end
    if src == nil then
        return nil
    end
    local loader = loadstring(src)
    if not loader then
        return nil
    end
    local okRun, mod = pcall(loader)
    return okRun and mod or nil
end

local Wire = loadM("WIRE_SRC", "HiddenChannelProject/CORE/p2p_wire.lua")
local Snapshots = loadM("SNAPSHOTS_SRC", "HiddenChannelProject/CORE/instance_snapshots.luau")

local REPLICABLE = {
    BasePart = true,
    Model = true,
    Folder = true,
    Decal = true,
    Texture = true,
    MeshPart = true,
    UnionOperation = true,
    SpawnLocation = true,
    Weld = true,
    WeldConstraint = true,
    Motor6D = true,
    Attachment = true,
    ParticleEmitter = true,
    Beam = true,
    Trail = true,
    Sound = true,
    ScreenGui = true,
    BillboardGui = true,
    SurfaceGui = true,
    Frame = true,
    TextLabel = true,
    ImageLabel = true,
    ScrollingFrame = true,
    TextBox = true,
    TextButton = true,
}

function Replicator.new(opts)
    opts = opts or {}
    local self = setmetatable({}, Replicator)
    self.transport = opts.transport
    self.players = game:GetService("Players")
    self.lp = self.players.LocalPlayer
    self.throttleMs = opts.throttleMs or 1500
    self.maxDeltaBytes = opts.maxDeltaBytes or 2048
    self.lastDeltaSend = os.clock()
    self.stats = { snapshotsSent = 0, deltasSent = 0, playersJoined = 0, playersLeft = 0 }
    self.changed = {}
    self.outdated = false
    self.running = false
    self.cbOnJoin = nil
    self.cbOnLeave = nil
    self.cbOnSnapshot = nil
    self.cbOnDelta = nil
    self.connections = {}
    if Wire == nil then
        return nil, "wire_missing"
    end
    return self
end

function Replicator:isReplicable(obj)
    return obj ~= nil and REPLICABLE[obj.ClassName] == true
end

function Replicator:sendSnapshot()
    if not self.transport then
        return nil, "no_transport"
    end
    if Snapshots == nil then
        return nil, "snapshots_missing"
    end
    local ok, data = pcall(function()
        return Snapshots.serialize(workspace)
    end)
    if not ok or not data then
        return nil, "pack_failed"
    end
    local sent = self.transport:send("P", "S\0" .. data, true)
    if sent then
        self.stats.snapshotsSent = self.stats.snapshotsSent + 1
    end
    return sent
end

function Replicator:queueDelta(obj)
    if not obj or not self:isReplicable(obj) then
        return
    end
    self.changed[obj] = true
    self.outdated = true
end

function Replicator:flushDelta()
    if not self.transport then
        return nil, "no_transport"
    end
    local parts = {}
    local size = 0
    local wire = Wire.new()
    for obj in pairs(self.changed) do
        if obj and obj.Parent then
            local ok, data = pcall(function()
                return wire:packInstance(obj)
            end)
            if ok and data and size + #data <= self.maxDeltaBytes then
                parts[#parts + 1] = data
                size = size + #data
            end
        end
    end
    self.changed = {}
    self.outdated = false
    if #parts == 0 then
        return
    end
    local sent = self.transport:send("P", "D\0" .. table.concat(parts, "\0"), true)
    if sent then
        self.stats.deltasSent = self.stats.deltasSent + 1
    end
    return sent
end

function Replicator:onFrame(uid, data)
    if type(data) ~= "string" then
        return
    end
    local kind = string.sub(data, 1, 1)
    if kind == "S" then
        local ok, inst = pcall(function()
            return Snapshots.deserialize(string.sub(data, 3), workspace)
        end)
        if ok and inst and self.cbOnSnapshot then
            self.cbOnSnapshot(uid, inst)
        end
    elseif kind == "D" then
        local wire = Wire.new()
        local pos = 3
        while pos <= #data do
            local childData, np = wire:readStr(data, pos)
            if not childData then
                break
            end
            local ok, inst = pcall(function()
                return Snapshots.deserialize(childData, workspace)
            end)
            if ok and inst and self.cbOnDelta then
                self.cbOnDelta(uid, inst)
            end
            pos = np
        end
    end
end

function Replicator:start()
    if self.running then
        return self
    end
    self.running = true
    self.connections[#self.connections + 1] = self.players.PlayerAdded:Connect(function(player)
        self.stats.playersJoined = self.stats.playersJoined + 1
        if self.cbOnJoin then
            self.cbOnJoin(player)
        end
    end)
    self.connections[#self.connections + 1] = self.players.PlayerRemoving:Connect(function(player)
        self.stats.playersLeft = self.stats.playersLeft + 1
        if self.cbOnLeave then
            self.cbOnLeave(player)
        end
    end)
    task.spawn(function()
        while self.running do
            task.wait(0.1)
            if self.outdated and os.clock() - self.lastDeltaSend >= self.throttleMs / 1000 then
                self:flushDelta()
                self.lastDeltaSend = os.clock()
            end
        end
    end)
    return self
end

function Replicator:stop()
    self.running = false
    for _, c in ipairs(self.connections) do
        c:Disconnect()
    end
    self.connections = {}
end

return Replicator

]],
    ["CORE/tts_p2p.luau"] = [[
--!nocheck
local P2P = {}
P2P.__index = P2P

local function loadM(envKey, path)
    local ok, src = pcall(function()
        return getgenv()[envKey]
    end)
    if not ok or type(src) ~= "string" or #src == 0 then
        src = nil
    end
    if src == nil and type(httpget) == "function" then
        local okGet, res = pcall(httpget, "http://127.0.0.1:8767/" .. path)
        if okGet and type(res) == "string" and #res > 0 then
            src = res
        end
    end
    if src == nil then
        return nil
    end
    local loader = loadstring(src)
    if not loader then
        return nil
    end
    local okRun, mod = pcall(loader)
    return okRun and mod or nil
end

local Replicator = loadM("REPLICATOR_SRC", "HiddenChannelProject/CORE/p2p_replicator.luau")
local Snapshots = loadM("SNAPSHOTS_SRC", "HiddenChannelProject/CORE/instance_snapshots.luau")

function P2P.new(opts)
    opts = opts or {}
    local self = setmetatable({}, P2P)
    self.transport = opts.transport
    if self.transport == nil then
        return nil, "transport_missing"
    end
    if Replicator == nil then
        return nil, "replicator_missing"
    end
    if Snapshots == nil then
        return nil, "snapshots_missing"
    end
    self.replicator = Replicator.new({
        transport = self.transport,
        throttleMs = opts.throttleMs,
        maxDeltaBytes = opts.maxDeltaBytes,
    })
    if self.replicator == nil then
        return nil, "replicator_init_failed"
    end
    self.prevHandler = self.transport.spy and self.transport.spy.onMessage
    if self.transport.spy then
        self.transport.spy.onMessage = function(uid, kind, data)
            if self.prevHandler then
                local ok, err = pcall(self.prevHandler, uid, kind, data)
                if not ok then
                    warn("P2P: prev handler error: " .. tostring(err))
                end
            end
            if kind == "P" then
                self.replicator:onFrame(uid, data)
            end
        end
    end
    self.onJoin = opts.onJoin
    self.onLeave = opts.onLeave
    self.onSnapshot = opts.onSnapshot
    self.onDelta = opts.onDelta
    self.replicator.cbOnJoin = function(player)
        if self.onJoin then
            self.onJoin(player)
        end
    end
    self.replicator.cbOnLeave = function(player)
        if self.onLeave then
            self.onLeave(player)
        end
    end
    self.replicator.cbOnSnapshot = function(uid, inst)
        if self.onSnapshot then
            self.onSnapshot(uid, inst)
        end
    end
    self.replicator.cbOnDelta = function(uid, inst)
        if self.onDelta then
            self.onDelta(uid, inst)
        end
    end
    return self
end

function P2P:start()
    return self.replicator:start()
end

function P2P:stop()
    return self.replicator:stop()
end

function P2P:snapshot()
    if Snapshots == nil then
        return nil, "snapshots_missing"
    end
    return Snapshots.serialize(workspace)
end

function P2P:sendSnapshot()
    return self.replicator:sendSnapshot()
end

function P2P:sendDelta(obj)
    self.replicator:queueDelta(obj)
end

function P2P:flushDelta()
    return self.replicator:flushDelta()
end

function P2P:stats()
    return self.replicator.stats
end

return P2P

]],
    ["AnimDATA/anim_channel.luau"] = [[
--!nocheck
local AnimChannel = {}
AnimChannel.__index = AnimChannel

local CLEAR = "222222"
local SUBMIT = "333333"

local function encode(text)
    text = tostring(text)
    local bits = ""
    for i = 1, #text do
        local n = string.byte(text, i)
        local cur = ""
        while n > 0 do
            cur = tostring(n % 2) .. cur
            n = math.modf(n / 2)
        end
        bits = bits .. string.format("%08d", cur)
    end
    return bits
end

local function decode(bits)
    local out = ""
    for i = 1, #bits - 7, 8 do
        local byte = tonumber(bits:sub(i, i + 7), 2)
        if byte then
            out = out .. string.char(byte)
        end
    end
    return out
end

local function split8(bits)
    local out = {}
    local i = 1
    while i <= #bits do
        local part = bits:sub(i, i + 7)
        if #part < 8 then
            part = string.rep("0", 8 - #part) .. part
        end
        out[#out + 1] = part
        i = i + 8
    end
    return out
end

local function packPairs(parts)
    local out = {}
    for _, p in ipairs(parts) do
        out[#out + 1] = { p:sub(1, 4), p:sub(5, 8) }
    end
    return out
end

function AnimChannel.new(opts)
    opts = opts or {}
    local self = setmetatable({}, AnimChannel)
    self.delay = opts.delay or 0.2
    self.players = game:GetService("Players")
    self.lp = self.players.LocalPlayer
    self.id = 10
    self.connected = false
    self.byteCache = {}
    self.lastPacket = {}
    self.onMessage = opts.onMessage
    self.OnMessage = opts.onMessage
    self.OnMessageFinished = opts.onMessageFinished
    self.OnClose = opts.onClose
    self.bindableMessage = Instance.new("BindableEvent")
    self.bindableFinished = Instance.new("BindableEvent")
    self.bindableClose = Instance.new("BindableEvent")
    self.heartbeat = nil
    return self
end

function AnimChannel:setDelay(seconds)
    self.delay = seconds
end

function AnimChannel:charParts(player)
    local character = player.Character
    if not character then
        return nil
    end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not humanoid then
        return nil
    end
    return humanoid, character:FindFirstChild("Animate")
end

function AnimChannel:speed(humanoid)
    for _, track in pairs(humanoid:GetPlayingAnimationTracks()) do
        return track.Speed
    end
    return nil
end

function AnimChannel:setSpeed(humanoid, value)
    for _, track in pairs(humanoid:GetPlayingAnimationTracks()) do
        track:AdjustSpeed(value)
    end
end

function AnimChannel:nextId()
    if self.id >= 99 then
        self.id = 10
    else
        self.id = self.id + 1
    end
    return tostring(self.id)
end

function AnimChannel:sendPacket(humanoid, packet)
    self:setSpeed(humanoid, tonumber(packet))
end

function AnimChannel:stream(text)
    local humanoid, animate = self:charParts(self.lp)
    if not humanoid then
        return nil, "no_humanoid"
    end
    local parts = packPairs(split8(encode(text)))
    local original = self:speed(humanoid) or 1
    if animate then
        animate.Enabled = false
    end
    task.wait(self.delay)
    self:setSpeed(humanoid, 0)
    task.wait()
    self:sendPacket(humanoid, CLEAR)
    task.wait(self.delay)
    for _, pair in ipairs(parts) do
        self:sendPacket(humanoid, self:nextId() .. pair[1])
        task.wait(self.delay)
        self:sendPacket(humanoid, self:nextId() .. pair[2])
        task.wait(self.delay)
    end
    task.wait(self.delay)
    self:sendPacket(humanoid, SUBMIT)
    task.wait(self.delay)
    self:setSpeed(humanoid, original)
    if animate then
        animate.Enabled = true
    end
    self.bindableFinished:Fire()
    return true
end

function AnimChannel:send(text)
    return self:stream(text)
end

function AnimChannel:sendAsync(text)
    return task.spawn(function()
        self:stream(text)
    end)
end

function AnimChannel:connect()
    if self.connected then
        return nil, "already_connected"
    end
    self.connected = true
    self.heartbeat = game:GetService("RunService").Heartbeat:Connect(function()
        if not self.connected then
            return
        end
        for _, player in pairs(self.players:GetPlayers()) do
            local humanoid = self:charParts(player)
            if humanoid then
                local speed = self:speed(humanoid)
                if speed then
                    local packet = tostring(math.floor(speed))
                    if #packet >= 6 and packet ~= "0" and packet ~= "1" then
                        local cache = self.byteCache[player.Name] or ""
                        local last = self.lastPacket[player.Name] or ""
                        if packet ~= last then
                            if packet == CLEAR then
                                cache = ""
                            elseif packet == SUBMIT then
                                local text = decode(cache)
                                self.byteCache[player.Name] = ""
                                self.lastPacket[player.Name] = packet
                                self.bindableMessage:Fire(player, text, split8(cache))
                            else
                                cache = cache .. packet:sub(3)
                            end
                            self.byteCache[player.Name] = cache
                            self.lastPacket[player.Name] = packet
                        end
                    end
                end
            end
        end
    end)
    return {
        OnMessage = self.bindableMessage.Event,
        OnMessageFinished = self.bindableFinished.Event,
        OnClose = self.bindableClose.Event,
        Send = function(_, text) return self:send(text) end,
        SendAsync = function(_, text) return self:sendAsync(text) end,
        Close = function() return self:close() end,
    }
end

function AnimChannel:close()
    self.connected = false
    if self.heartbeat then
        self.heartbeat:Disconnect()
        self.heartbeat = nil
    end
    self.bindableClose:Fire()
end

return AnimChannel

]],
    ["HIDDEN-CHAT/custom_chat.lua"] = [=[
--!nocheck
local CustomChat = {}
CustomChat.__index = CustomChat

local Services = setmetatable({}, {
    __index = function(self, name)
        local ok, svc = pcall(function()
            return cloneref(game:GetService(name))
        end)
        if ok then
            rawset(self, name, svc)
            return svc
        end
        error("Invalid Service: " .. tostring(name))
    end,
})

local function loadM(envKey, path)
    local ok, src = pcall(function() return getgenv()[envKey] end)
    if not ok or type(src) ~= "string" or #src == 0 then src = nil end
    if src == nil and type(game.HttpGet) == "function" then
        local okGet, res = pcall(function() return game:HttpGet("http://127.0.0.1:8767/" .. path, true) end)
        if okGet and type(res) == "string" and #res > 0 then src = res end
    end
    if src == nil then return nil end
    local loader = loadstring(src)
    if not loader then return nil end
    local okRun, mod = pcall(loader)
    return okRun and mod or nil
end

local COLORS = {
    "#da8541", "#02b857", "#e8bac8", "#d7c59a", "#f5cd30", "#fd2943",
    "#5b9bd5", "#c678dd", "#61afef", "#98c379", "#e5c07b", "#56b6c2",
}
local function colorFor(name)
    local h = 0
    for i = 1, #name do h = (h * 31 + string.byte(name, i)) % 1000003 end
    return COLORS[(h % #COLORS) + 1]
end

local BG = Color3.fromRGB(25, 26, 29)
local SURFACE = Color3.fromRGB(38, 41, 44)
local FG = Color3.new(1, 1, 1)
local DIM = Color3.fromRGB(175, 175, 175)

local function getParent()
    local ok, h = pcall(gethui)
    if ok and h then return h end
    local ok2, cg = pcall(function() return Services.CoreGui end)
    if ok2 and cg then return cg end
    return Services.Players.LocalPlayer:FindFirstChildWhichIsA("PlayerGui")
end

local function make(class, props, parent)
    local inst = Instance.new(class)
    for k, v in pairs(props or {}) do pcall(function() inst[k] = v end) end
    if parent then inst.Parent = parent end
    return inst
end

local function cleanText(s)
    s = tostring(s)
    local ok, len = pcall(utf8.len, s)
    if ok and len then
        return s
    end
    local res = {}
    local i = 1
    while i <= #s do
        local b = string.byte(s, i)
        local seq = 1
        if b >= 0xF0 then
            seq = 4
        elseif b >= 0xE0 then
            seq = 3
        elseif b >= 0xC0 then
            seq = 2
        end
        local chunkOk = true
        if seq > 1 then
            if i + seq - 1 > #s then
                chunkOk = false
            else
                chunkOk = pcall(utf8.codepoint, s, i, i + seq - 1)
            end
        elseif b >= 0x80 then
            chunkOk = false
        end
        if chunkOk then
            res[#res + 1] = s:sub(i, i + seq - 1)
            i = i + seq
        else
            res[#res + 1] = "?"
            i = i + 1
        end
    end
    return table.concat(res)
end

local function setFont(label, weight)
    local ok = pcall(function()
        label.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", weight or Enum.FontWeight.Medium)
    end)
    if not ok then
        pcall(function() label.Font = weight == Enum.FontWeight.Bold and Enum.Font.GothamBold or Enum.Font.Gotham end)
    end
end


function CustomChat.new(opts)
    opts = opts or {}
    local self = setmetatable({}, CustomChat)
    self.ws = opts.ws
    self.anim = opts.anim
    self.channel = opts.channel or "Hidden"
    self.count = 0
    self.lists = {}
    self.tabs = {}
    self.messages = { Here = {}, Global = {}, Hidden = {} }
    self.version = "v7"
    self._recentSent = {}
    local saved = getgenv()["HiddenChannel_Settings"] or {}
    self.settings = {
        compact = saved.compact ~= false,
        images = saved.images ~= false,
        syncLogs = saved.syncLogs ~= false,
        encode = saved.encode ~= false,

    }
    local stored = getgenv()["HiddenChannel_Log"]
    if type(stored) ~= "table" or stored.placeId ~= game.PlaceId or stored.jobId ~= game.JobId then
        stored = { placeId = game.PlaceId, jobId = game.JobId, entries = {} }
        getgenv()["HiddenChannel_Log"] = stored
    end
    self.logStore = stored
    self.log = stored.entries
    getgenv()["ttsScrollView"] = self.log
    local adv = getgenv()["HiddenChannelSettings"]
    if type(adv) == "table" then
        if adv.Prefix then self.settings.prefix = adv.Prefix end
        if adv.Webhook then getgenv().HiddenChannel_Webhook = adv.Webhook end
        if adv.WebSocket then getgenv()["HiddenChannel_WS"] = adv.WebSocket end
    end
    self.settings.prefix = self.settings.prefix or "/"
    self:buildGui()
    self:ensureGlobalChannel()
    self:restoreLog()
    self:applyMenuHide()
    self:bindChannels()
    self:hookTopbarChat()
    self:startFade()

    return self
end

function CustomChat:buildGui()
    self.gui = make("ScreenGui", { Name = "HiddenChat", ResetOnSpawn = false, DisplayOrder = 20, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, getParent())
    self.root = make("CanvasGroup", { Name = "Root", Position = UDim2.fromOffset(8, 4), Size = UDim2.fromOffset(475, 336), BackgroundTransparency = 1 }, self.gui)
    self.window = make("Frame", { Name = "Window", Size = UDim2.fromScale(1, 1), BackgroundColor3 = BG, BackgroundTransparency = 0.3, BorderSizePixel = 0 }, self.root)
    make("UICorner", { CornerRadius = UDim.new(0, 10) }, self.window)

    self.header = make("Frame", { Name = "Header", Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1 }, self.window)
    make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder }, self.header)
    for i, name in ipairs({ "Here", "Global", "Hidden" }) do
        local tabFrame = make("Frame", { Name = name, LayoutOrder = i, Size = UDim2.new(1 / 3, 0, 1, 0), BackgroundTransparency = 1 }, self.header)
        local btn = make("TextButton", { Name = "Button", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, tabFrame)
        local label = make("TextLabel", { Name = "Label", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = name, TextSize = 18, TextColor3 = DIM }, tabFrame)
        setFont(label, Enum.FontWeight.Bold)
        local hl = make("Frame", { Name = "Highlight", Size = UDim2.new(1, 0, 0, 4), Position = UDim2.new(0, 0, 1, -4), BackgroundColor3 = FG, BorderSizePixel = 0, Visible = (name == self.channel) }, tabFrame)
        btn.Activated:Connect(function() self:setChannel(name) end)
        self.tabs[name] = { frame = tabFrame, label = label, highlight = hl }
    end

    self.content = make("Frame", { Name = "Content", Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 1, -85), BackgroundTransparency = 1 }, self.window)
    for _, name in ipairs({ "Here", "Global", "Hidden" }) do
        local sf = make("ScrollingFrame", {
            Name = name .. "List", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
            BorderSizePixel = 0, ScrollBarThickness = 0, ScrollingDirection = Enum.ScrollingDirection.Y,
            CanvasSize = UDim2.new(0, 0, 0, 0), ElasticBehavior = Enum.ElasticBehavior.Never,
            Visible = (name == self.channel),
        }, self.content)
        pcall(function() sf.AutomaticCanvasSize = Enum.AutomaticSize.Y end)
        make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }, sf)
        make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, sf)
        self.lists[name] = sf
    end

    self.inputBar = make("Frame", { Name = "InputBar", Position = UDim2.new(0, 0, 1, -45), Size = UDim2.new(1, 0, 0, 45), BackgroundColor3 = BG, BackgroundTransparency = 0.3, BorderSizePixel = 0 }, self.window)
    local pill = make("Frame", { Name = "Pill", Size = UDim2.new(1, -16, 0, 36), Position = UDim2.fromOffset(8, 4), BackgroundColor3 = BG, BackgroundTransparency = 0.2, BorderSizePixel = 0 }, self.inputBar)
    make("UICorner", { CornerRadius = UDim.new(0, 20) }, pill)
    make("UIStroke", { Color = Color3.fromRGB(208, 217, 251), Transparency = 0.88 }, pill)
    local attach = make("TextButton", { Name = "Attach", Size = UDim2.fromOffset(22, 36), Position = UDim2.fromOffset(0, 0), BackgroundTransparency = 1, Text = "📎", TextColor3 = FG, TextSize = 14 }, pill)
    attach.Activated:Connect(function() self:openFileExplorer() end)
    self._attachBtn = attach
    self.input = make("TextBox", {
        Name = "InputBox", Position = UDim2.fromOffset(22, 0), Size = UDim2.new(1, -70, 1, 0),
        BackgroundTransparency = 1, Text = "", PlaceholderText = "To chat click here or press / key",
        PlaceholderColor3 = Color3.fromRGB(178, 178, 178), TextColor3 = FG, TextSize = 18,
        TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, TextWrapped = false,
    }, pill)
    setFont(self.input, Enum.FontWeight.Medium)
    local sendBtn = make("TextButton", { Name = "Send", Size = UDim2.fromOffset(32, 32), Position = UDim2.new(1, -36, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), BackgroundTransparency = 1, Text = "" }, pill)
    make("TextLabel", { Name = "Icon", Size = UDim2.fromOffset(20, 20), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Text = "➤", TextColor3 = Color3.fromRGB(247, 247, 248), TextSize = 20 }, sendBtn)

    self.input.Focused:Connect(function()
        self._lastActivity = os.clock()
    end)
    self.input.FocusLost:Connect(function(enter)
        self._lastActivity = os.clock()
        if enter and self.input.Text ~= "" then
            local text = self.input.Text
            self.input.Text = ""
            self:send(text)
        end
    end)
    sendBtn.Activated:Connect(function()
        if self.input.Text ~= "" then
            local text = self.input.Text
            self.input.Text = ""
            self:send(text)
        end
    end)

    pcall(function()
        Services.ContextActionService:BindActionAtPriority("HiddenChatSlash", function(_, state, input)
            if self.gui and self.gui.Enabled and input.KeyCode == Enum.KeyCode.Slash then
                if self.input and not self.input:IsFocused() then
                    pcall(function() self.input:CaptureFocus() end)
                end
                return Enum.ContextActionResult.Sink
            end
            return Enum.ContextActionResult.Pass
        end, false, 3000, Enum.KeyCode.Slash)
    end)
    self.commands = make("ScrollingFrame", {
        Name = "Commands", Position = UDim2.new(0, 8, 1, -140), Size = UDim2.new(1, -16, 0, 90),
        BackgroundColor3 = SURFACE, BackgroundTransparency = 0.05, BorderSizePixel = 0,
        ScrollBarThickness = 0, CanvasSize = UDim2.new(), Visible = false, ZIndex = 5,
        ScrollingDirection = Enum.ScrollingDirection.Y,
    }, self.window)
    pcall(function() self.commands.AutomaticCanvasSize = Enum.AutomaticSize.Y end)
    make("UICorner", { CornerRadius = UDim.new(0, 8) }, self.commands)
    make("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, self.commands)
    make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, self.commands)
    self.input:GetPropertyChangedSignal("Text"):Connect(function()
        self:updateCommands(self.input.Text)
    end)

    local gear = make("TextButton", { Name = "Gear", Size = UDim2.fromOffset(28, 28), Position = UDim2.new(1, -34, 0, 6), BackgroundTransparency = 1, Text = "⚙", TextColor3 = FG, TextSize = 20 }, self.window)
    local Assets = loadM("UI_ASSETS_SRC", "HiddenChannelProject/CORE/ui_assets.lua")
    self.icons = {}
    if Assets then
        for _, iconName in ipairs({ "send", "attach", "settings" }) do
            pcall(function() self.icons[iconName] = Assets.icon(iconName) end)
        end
    end
    local function applyIcon(button, iconName, glyph)
        if not button then return end
        if self.icons[iconName] then
            button.Text = ""
            make("ImageLabel", {
                Name = "IconImage", Size = UDim2.fromOffset(18, 18),
                Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5),
                BackgroundTransparency = 1, Image = self.icons[iconName],
            }, button)
        else
            button.Text = glyph
        end
    end
    applyIcon(gear, "settings", "⚙")

    self._gearBtn = gear

    applyIcon(attach, "attach", "📎")
    if self.icons.send then
        local sendLabel = sendBtn:FindFirstChild("Icon")
        if sendLabel then sendLabel.Text = "" end
        make("ImageLabel", { Name = "IconImage", Size = UDim2.fromOffset(18, 18), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Image = self.icons.send }, sendBtn)
    end
    gear.Activated:Connect(function() self:openSettings() end)

    local dragging, start, origin = false, nil, nil
    self.header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            start = input.Position
            origin = self.root.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    self.header.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - start
            self.root.Position = UDim2.new(origin.X.Scale, origin.X.Offset + d.X, origin.Y.Scale, origin.Y.Offset + d.Y)
        end
    end)
end

local OWN_COMMANDS = {
    { alias = "/w", desc = "hidden whisper <player> <message>" },
    { alias = "/whisper", desc = "hidden whisper <player> <message>" },
    { alias = "/who", desc = "players in this server" },
    { alias = "/clear", desc = "clear current tab" },
    { alias = "/help", desc = "list commands" },
    { alias = "/image", desc = "preview image from URL or spec path" },
}

function CustomChat:collectCommands()
    local list = {}
    local seen = {}
    local tcs = Services.TextChatService
    for _, d in ipairs(tcs:GetDescendants()) do
        if d:IsA("TextChatCommand") then
            for _, prop in ipairs({ "PrimaryAlias", "SecondaryAlias" }) do
                local ok, alias = pcall(function() return d[prop] end)
                if ok and type(alias) == "string" and alias:sub(1, 1) == "/" and not seen[alias] then
                    seen[alias] = true
                    list[#list + 1] = { alias = alias, desc = "native" }
                end
            end
        end
    end
    if self.channel == "Hidden" then
        for _, cmd in ipairs(OWN_COMMANDS) do
            if not seen[cmd.alias] then
                seen[cmd.alias] = true
                list[#list + 1] = cmd
            end
        end
    end
    table.sort(list, function(a, b) return a.alias < b.alias end)
    return list
end

function CustomChat:updateCommands(text)
    if not self.commands then return end
    if type(text) ~= "string" or text:sub(1, 1) ~= "/" then
        self.commands.Visible = false
        return
    end
    local query = text:lower()
    for _, c in ipairs(self.commands:GetChildren()) do
        if c:IsA("TextButton") then c:Destroy() end
    end
    local n = 0
    for _, cmd in ipairs(self:collectCommands()) do
        if query == "/" or cmd.alias:lower():sub(1, #query) == query then
            n = n + 1
            local item = make("TextButton", {
                Name = cmd.alias, Size = UDim2.new(1, 0, 0, 22), BackgroundColor3 = SURFACE,
                BorderSizePixel = 0, Text = cmd.alias .. "  " .. cmd.desc, TextColor3 = FG,
                TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 6,
                LayoutOrder = n,
            }, self.commands)
            setFont(item, Enum.FontWeight.Medium)
            item.Activated:Connect(function()
                self.input.Text = cmd.alias .. " "
                self.commands.Visible = false
                pcall(function() self.input:CaptureFocus() end)
            end)
            if n >= 8 then break end
        end
    end
    self.commands.Visible = n > 0
end

function CustomChat:findNativeChannel()
    local tcs = Services.TextChatService
    for _, d in ipairs(tcs:GetDescendants()) do
        if d:IsA("TextChannel") and d.Name == "RBXGeneral" then
            return d
        end
    end
    return nil
end

function CustomChat:restoreLog()
    local lastKey = nil
    for _, e in ipairs(self.log) do
        if e.channel ~= "Hidden" and e.sender and e.text then
            local key = tostring(e.channel) .. "|" .. tostring(e.sender) .. "|" .. tostring(e.text)
            if key ~= lastKey then
                pcall(function() self:postMessage(e.sender, e.text, e.channel or "Here") end)
                lastKey = key
            end
        end
    end
end

function CustomChat:clearTab(tabName)
    tabName = tabName or self.channel
    local list = self.lists[tabName]
    if not list then return end
    for _, c in ipairs(list:GetChildren()) do
        if c:IsA("Frame") then c:Destroy() end
    end
    self.messages[tabName] = {}
    local log = getgenv()["ttsScrollView"] or {}
    for i = #log, 1, -1 do
        if log[i].channel == tabName then
            table.remove(log, i)
        end
    end
end

function CustomChat:ensureGlobalChannel()
    local tcs = Services.TextChatService
    local channels = tcs:FindFirstChild("TextChannels") or tcs
    local global = channels:FindFirstChild("RBXGlobal")
    if not global then
        local ok, ch = pcall(function()
            local c = Instance.new("TextChannel")
            c.Name = "RBXGlobal"
            c.Parent = channels
            return c
        end)
        global = ok and ch or nil
    end
    self._globalChannel = global
    self._generalChannel = channels:FindFirstChild("RBXGeneral")
    return global
end

function CustomChat:setChannel(name)
    self.channel = name
    for tabName, tab in pairs(self.tabs) do
        tab.highlight.Visible = (tabName == name)
        tab.label.TextColor3 = (tabName == name) and FG or DIM
    end
    for listName, list in pairs(self.lists) do
        list.Visible = (listName == name)
    end
    if self.input then
        self.input.PlaceholderText = (name == "Hidden") and "Hidden message..." or "To chat click here or press / key"
    end
    local tcs = Services.TextChatService
    local inputCfg = tcs:FindFirstChild("ChatInputBarConfiguration")
    if inputCfg then
        if name == "Global" and self._globalChannel then
            pcall(function() inputCfg.TargetTextChannel = self._globalChannel end)
        elseif self._generalChannel then
            pcall(function() inputCfg.TargetTextChannel = self._generalChannel end)
        end
    end
    if self._attachBtn then
        self._attachBtn.Visible = (name == "Hidden")
    end
    if self._gearBtn then
        self._gearBtn.Visible = (name == "Hidden")
    end
    if self._menuBtn then
        self._menuBtn.Visible = (name ~= "Hidden")
    end
    if self.menuDrop then
        self.menuDrop.Visible = false
    end
end


function CustomChat:startWhisper(name)
    if not self.input then return end
    local lp = Services.Players.LocalPlayer
    local label = tostring(name)
    if label == "System" or label == lp.Name or label == lp.DisplayName then
        self:postMessage("System", "cannot whisper to " .. label, self.channel)
        return
    end
    if not self:findPlayer(label) then
        self:postMessage("System", "player not found: " .. label, self.channel)
        return
    end
    self.input.Text = "[to " .. label .. "]: "
    pcall(function() self.input:CaptureFocus() end)
end

function CustomChat:postMessage(sender, text, tabName, tag)
    self._lastActivity = os.clock()
    tabName = tabName or self.channel
    local list = self.lists[tabName]
    if not list then return end
    self.count = self.count + 1
    local frame = make("TextButton", { Name = tostring(sender) .. "-" .. tostring(self.count), LayoutOrder = self.count, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, list)
    local lp = Services.Players.LocalPlayer
    if tostring(sender) ~= "System" and tostring(sender) ~= lp.Name and self:findPlayer(tostring(sender)) then
        frame.Activated:Connect(function()
            self:startWhisper(tostring(sender))
        end)
    end
    make("UIPadding", { PaddingRight = UDim.new(0, 34) }, frame)
    local body = make("TextLabel", {
        Name = "BodyText", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1, RichText = true, TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left, TextSize = self.settings.compact and 16 or 18,
        TextColor3 = FG, TextStrokeTransparency = 0.5,
        Text = (tag and ('<font color="#8a8f98">[' .. tostring(tag) .. ']</font> ') or '') .. '<font color="' .. colorFor(sender) .. '">' .. tostring(sender) .. ':</font> ' .. tostring(text),
    }, frame)
    setFont(body, Enum.FontWeight.Medium)
    self.messages[tabName][#self.messages[tabName] + 1] = { sender = sender, text = text, frame = frame }
    self.log[#self.log + 1] = { sender = cleanText(sender), text = cleanText(text), channel = tabName, ts = os.time() }
    if #self.log > 200 then table.remove(self.log, 1) end
    list.CanvasPosition = Vector2.new(0, list.AbsoluteCanvasSize.Y + 500)
    return frame
end

function CustomChat:renderImage(name, editable, w, h, tag)
    local list = self.lists.Hidden
    if not list or not editable then return end
    self.count = self.count + 1
    local frame = make("Frame", { Name = "Image-" .. tostring(self.count), LayoutOrder = self.count, Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1 }, list)
    local tagHtml = tag and ('<font color="#8a8f98">[' .. tostring(tag) .. ']</font> ') or ""
    local function label(open)
        return tagHtml .. '<font color="' .. colorFor(tostring(name)) .. '">' .. tostring(name) .. ':</font> ' .. (open and "[Image -]" or "[Image]")
    end
    local toggle = make("TextButton", { Name = "ImageToggle", Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, RichText = true, Text = label(false), TextColor3 = FG, TextSize = self.settings.compact and 16 or 18, TextStrokeTransparency = 0.5, TextXAlignment = Enum.TextXAlignment.Left }, frame)
    setFont(toggle, Enum.FontWeight.Medium)
    local scale = math.min(180 / math.max(1, w), 180 / math.max(1, h))
    local imgH = math.max(1, h * scale)
    local img = make("ImageLabel", { Name = "Image", Size = UDim2.fromOffset(math.max(1, w * scale), imgH), Position = UDim2.fromOffset(8, 20), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Visible = false }, frame)
    pcall(function() img.ResampleMode = Enum.ResamplerMode.Pixelated end)
    pcall(function() img.ImageContent = Content.fromObject(editable) end)
    local openBtn = make("TextButton", { Name = "OpenPreview", Size = img.Size, Position = img.Position, BackgroundTransparency = 1, Text = "", Visible = false }, frame)
    openBtn.Activated:Connect(function()
        self:openPreviewWindow(tostring(name), editable, w, h)
    end)
    local opened = false
    toggle.Activated:Connect(function()
        opened = not opened
        img.Visible = opened
        openBtn.Visible = opened
        frame.Size = UDim2.new(1, 0, 0, opened and (22 + imgH) or 18)
        toggle.Text = label(opened)
    end)
end

function CustomChat:openPreviewWindow(name, editable, w, h)
    if self.preview then
        pcall(function() self.preview:Destroy() end)
        self.preview = nil
    end
    local win = make("Frame", {
        Name = "ImagePreview", Size = UDim2.fromOffset(420, 480),
        Position = UDim2.new(0.5, -210, 0.5, -240),
        BackgroundColor3 = BG, BorderSizePixel = 1, BorderColor3 = Color3.fromRGB(60, 60, 70),
        ZIndex = 30,
    }, self.gui)
    make("UICorner", { CornerRadius = UDim.new(0, 8) }, win)
    local title = make("TextLabel", { Size = UDim2.new(1, -80, 0, 24), Position = UDim2.fromOffset(10, 2), BackgroundTransparency = 1, Text = "Preview " .. tostring(w) .. "x" .. tostring(h), TextColor3 = FG, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 31 }, win)
    setFont(title, Enum.FontWeight.Bold)
    local close = make("TextButton", { Size = UDim2.fromOffset(22, 20), Position = UDim2.new(1, -28, 0, 4), BackgroundColor3 = Color3.fromRGB(200, 48, 48), Text = "X", TextColor3 = FG, TextSize = 12, BorderSizePixel = 0, ZIndex = 31 }, win)
    close.Activated:Connect(function() win:Destroy(); self.preview = nil end)
    local view = make("Frame", { Name = "View", Size = UDim2.new(1, -20, 1, -90), Position = UDim2.fromOffset(10, 30), BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 31 }, win)
    local img = make("ImageLabel", { Name = "Big", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, ZIndex = 31 }, view)
    pcall(function() img.ResampleMode = Enum.ResamplerMode.Pixelated end)
    pcall(function() img.ImageContent = Content.fromObject(editable) end)
    local status = make("TextLabel", { Size = UDim2.new(1, -20, 0, 16), Position = UDim2.new(0, 10, 1, -52), BackgroundTransparency = 1, Text = "", TextColor3 = DIM, TextSize = 11, ZIndex = 31 }, win)
    local copy = make("TextButton", { Size = UDim2.fromOffset(90, 24), Position = UDim2.new(0, 10, 1, -34), BackgroundColor3 = Color3.fromRGB(0, 120, 215), Text = "Copy Raw", TextColor3 = FG, TextSize = 12, BorderSizePixel = 0, ZIndex = 31 }, win)
    copy.Activated:Connect(function()
        local sz = editable.Size
        local buf = editable:ReadPixelsBuffer(Vector2.new(0, 0), sz)
        local raw
        local ok = pcall(function() raw = buffer.tostring(buf) end)
        if not ok or not raw then
            local parts = {}
            for i = 0, buffer.len(buf) - 1 do parts[#parts + 1] = string.char(buffer.readu8(buf, i)) end
            raw = table.concat(parts)
        end
        local hasClipboard = type(setclipboard) == "function"
        if hasClipboard then
            pcall(setclipboard, raw)
            status.Text = "Copied " .. #raw .. " bytes"
        else
            print(raw)
            status.Text = "Printed " .. #raw .. " bytes to console"
        end
    end)
    local smooth = make("TextButton", { Size = UDim2.fromOffset(90, 24), Position = UDim2.new(0, 106, 1, -34), BackgroundColor3 = SURFACE, Text = "Smooth", TextColor3 = FG, TextSize = 12, BorderSizePixel = 0, ZIndex = 31 }, win)
    smooth.Activated:Connect(function()
        local pixel = img.ResampleMode == Enum.ResamplerMode.Pixelated
        pcall(function() img.ResampleMode = pixel and Enum.ResamplerMode.Default or Enum.ResamplerMode.Pixelated end)
        smooth.Text = pixel and "Pixelate" or "Smooth"
    end)
    local zoom = 1
    local pan = Vector2.new(0, 0)
    local zoomBtn
    local function applyZoom()
        pcall(function()
            img.AnchorPoint = Vector2.new(0.5, 0.5)
            img.Size = UDim2.fromScale(zoom, zoom)
            img.Position = UDim2.new(0.5, pan.X, 0.5, pan.Y)
        end)
        if zoomBtn then
            local shown = math.floor(zoom * 100 + 0.5) / 100
            zoomBtn.Text = "Zoom " .. string.format("%.2g", shown) .. "x"
        end
    end
    zoomBtn = make("TextButton", { Size = UDim2.fromOffset(70, 24), Position = UDim2.new(0, 202, 1, -34), BackgroundColor3 = SURFACE, Text = "Zoom 1x", TextColor3 = FG, TextSize = 12, BorderSizePixel = 0, ZIndex = 31 }, win)
    local zoomSteps = { 0.1, 0.25, 0.5, 1, 2, 4, 8 }
    zoomBtn.Activated:Connect(function()
        local nextZoom = 0.1
        for i, step in ipairs(zoomSteps) do
            if step > zoom + 0.001 then
                nextZoom = step
                break
            end
        end
        zoom = nextZoom
        pan = Vector2.new(0, 0)
        applyZoom()
    end)
    local draggingImg, dragStart, panStart = false, nil, nil
    view.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            draggingImg = true
            dragStart = input.Position
            panStart = pan
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then draggingImg = false end
            end)
        end
    end)
    view.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseWheel then
            zoom = math.clamp(zoom + input.Position.Z * 0.1, 0.1, 8)
            applyZoom()
        elseif draggingImg and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - dragStart
            pan = panStart + Vector2.new(d.X, d.Y)
            applyZoom()
        end
    end)
    local cas = Services.ContextActionService
    local uis = Services.UserInputService
    pcall(function()
        cas:BindActionAtPriority("HiddenChatPreviewSink", function(_, state, input)
            if not win.Parent then
                return Enum.ContextActionResult.Pass
            end
            local mouse = uis:GetMouseLocation()
            local pos = view.AbsolutePosition
            local size = view.AbsoluteSize
            if mouse.X < pos.X or mouse.X > pos.X + size.X or mouse.Y < pos.Y or mouse.Y > pos.Y + size.Y then
                return Enum.ContextActionResult.Pass
            end
            if input.UserInputType == Enum.UserInputType.MouseWheel then
                zoom = math.clamp(zoom + input.Position.Z * 0.1, 0.1, 8)
                applyZoom()
                return Enum.ContextActionResult.Sink
            end
            return Enum.ContextActionResult.Pass
        end, false, 3000, Enum.UserInputType.MouseWheel)
    end)
    pcall(function()
        view.TouchPinch:Connect(function(touchPositions, scale, velocity, state)
            if state == Enum.UserInputState.Change then
                zoom = math.clamp(zoom * scale, 0.1, 8)
                applyZoom()
            end
        end)
    end)
    local dragging, start, origin = false, nil, nil
    title.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            start = input.Position
            origin = win.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    title.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - start
            win.Position = UDim2.new(origin.X.Scale, origin.X.Offset + d.X, origin.Y.Scale, origin.Y.Offset + d.Y)
        end
    end)
    self.preview = win
end

function CustomChat:findPlayer(name)
    for _, p in ipairs(Services.Players:GetPlayers()) do
        if p.Name:lower() == tostring(name):lower() or p.DisplayName:lower() == tostring(name):lower() then
            return p
        end
    end
    return nil
end

function CustomChat:sendNativeWhisper(targetName, msg)
    local target = self:findPlayer(targetName)
    if not target then
        self:postMessage("System", "player not found: " .. tostring(targetName), self.channel)
        return nil
    end
    if target == Services.Players.LocalPlayer then
        self:postMessage("System", "cannot whisper to yourself", self.channel)
        return nil
    end
    local ok2, err = pcall(function() return Services.Players:WhisperChat(msg, target) end)
    if not ok2 then
        self:postMessage("System", "whisper send: " .. tostring(err), self.channel)
        return nil
    end
    self:postMessage("you", "→ " .. target.Name .. ": " .. msg, self.channel)
    return true
end

function CustomChat:sendAnimChunks(text)
    if not self.anim then
        return
    end
    text = tostring(text)
    if #text > 500 then
        text = text:sub(1, 500)
    end
    local size = 100
    local total = math.max(1, math.ceil(#text / size))
    task.spawn(function()
        for i = 1, total do
            local part = text:sub((i - 1) * size + 1, i * size)
            pcall(function()
                self.anim:sendAsync(string.format("C%d/%d|%s", i, total, part))
            end)
            task.wait(0.3)
        end
    end)
end

function CustomChat:send(text)
    local name = Services.Players.LocalPlayer.Name
    self._lastActivity = os.clock()
    if text == "/show" then
        if self.gui then self.gui.Enabled = true end
        return
    end
    local to, private = text:match("^%[to ([^%]]+)%]:%s*(.*)$")
    if to and private ~= "" then
        if self.channel == "Hidden" then
            self:postMessage("you", "→ " .. to .. ": " .. private, "Hidden")
            if self.ws then
                local me = Services.Players.LocalPlayer.Name
                pcall(function() self.ws:send("W" .. string.char(0) .. to .. string.char(0) .. me .. string.char(0) .. private) end)
            end
        else
            self:sendNativeWhisper(to, private)
        end
        return
    end
    local prefix = self.settings.prefix or "/"
    if text:sub(1, #prefix) == prefix then
        local body = text:sub(#prefix + 1)
        local cmd, rest = body:match("^(%S+)%s*(.*)$")
        cmd = cmd and ("/" .. cmd:lower()) or ""
        if cmd == "/global" and rest ~= "" then
            pcall(function() return Services.TextChatService:SendUniverseChatMessageAsync(rest, "") end)
            self:postMessage(name, rest, "Global")
            return
        end
        if cmd == "/here" and rest ~= "" then
            local hereCh = self:findNativeChannel()
            if hereCh then pcall(function() hereCh:SendAsync(rest) end) end
            self:postMessage(name, rest, "Here")
            return
        end
        if self.channel == "Hidden" and (cmd == "/w" or cmd == "/whisper") then
            local target, msg = rest:match("^(%S+)%s+(.+)$")
            if not target or not msg then
                self:postMessage("System", "usage: /w <player> <message>", "Hidden")
                return
            end
            self:postMessage("you", "→ " .. target .. ": " .. msg, "Hidden")
            if self.ws then
                local me = Services.Players.LocalPlayer.Name
                pcall(function() self.ws:send("W" .. string.char(0) .. target .. string.char(0) .. me .. string.char(0) .. msg) end)
            end
            return
        end
        if cmd == "/image" or cmd == "/img" then
            if rest ~= "" then self:attachFile(rest) end
            return
        end
        if cmd == "/clear" or cmd == "/cls" then
            self:clearTab(self.channel)
            if self.channel ~= "Hidden" then
                local ch = self:findNativeChannel()
                if ch then pcall(function() ch:SendAsync(text) end) end
            end
            return
        end
        if self.channel == "Hidden" and cmd == "/who" then
            local names = {}
            for _, p in ipairs(Services.Players:GetPlayers()) do names[#names + 1] = p.Name end
            self:postMessage("Players", table.concat(names, ", "), "Hidden")
            return
        end
        if self.channel == "Hidden" and cmd == "/help" then
            for _, def in ipairs(self:collectCommands()) do
                self:postMessage("Command", def.alias .. " - " .. def.desc, "Hidden")
            end
            return
        end
    end
    if self.channel == "Hidden" then
        local mode = self:effectiveTransport()
        local tagged = (mode == "chat" and getgenv().CHAT_CHANNEL)
            or (mode == "tool" and getgenv().TOOL_CHANNEL)
            or (mode == "sp" and getgenv().PHYS_CHANNEL)
            or (mode == "webhook" and getgenv().WEBHOOK_CHANNEL)
        if not tagged then
            self:postMessage(name, text, "Hidden")
        end
        if mode == "chat" and getgenv().CHAT_CHANNEL then
            local cc = getgenv().CHAT_CHANNEL
            if not cc.running then pcall(function() cc:start() end) end
            pcall(function() cc:send("M" .. string.char(0) .. name .. string.char(0) .. text) end)
            self:postMessage(name, text, "Hidden", "CHAT")
            return
        end
        if mode == "webhook" and getgenv().WEBHOOK_CHANNEL then
            pcall(function() getgenv().WEBHOOK_CHANNEL:send("M" .. string.char(0) .. name .. string.char(0) .. text) end)
            self:postMessage(name, text, "Hidden", "WEBHOOK")
            return
        end
        if mode == "tool" and getgenv().TOOL_CHANNEL then
            local tc = getgenv().TOOL_CHANNEL
            if not tc.running then
                tc.OnMessage = function(player, msgText)
                    local lpp = Services.Players.LocalPlayer
                    if player ~= lpp then
                        self:onMessage(tostring(player.Name) .. string.char(0) .. tostring(msgText), "tool")
                    end
                end
                pcall(function() tc:connect() end)
            end
            pcall(function() tc:sendAsync(text) end)
            self:postMessage(name, text, "Hidden", "TOOL")
            return
        end
        if mode == "sp" and getgenv().PHYS_CHANNEL then
            local pc = getgenv().PHYS_CHANNEL
            if not pc.running then
                pc.OnMessage = function(player, msgText)
                    local lp = Services.Players.LocalPlayer
                    if player ~= lp then
                        self:onMessage(tostring(player.Name) .. string.char(0) .. tostring(msgText), "sp")
                    end
                end
                pcall(function() pc:connect() end)
            end
            pcall(function() pc:sendAsync(text) end)
            self:postMessage(Services.Players.LocalPlayer.Name, text, "Hidden", "SP")
            return
        end
        if mode == "micup-tts" and getgenv().MICUP_TTS then
            pcall(function() getgenv().MICUP_TTS:send("M" .. string.char(0) .. name .. string.char(0) .. text) end)
            return
        end
        if mode == "anim" and self.anim then
            pcall(function() self.anim:sendAsync(text) end)
            return
        end
        if self.ws then
            pcall(function() self.ws:send("M\0" .. name .. "\0" .. text) end)
        elseif self.anim then
            self:sendAnimChunks(text)
        end
    else
        self:sendNative(text)
    end
end

function CustomChat:sendNative(text)
    local ch = self:findNativeChannel()
    local tcs = Services.TextChatService
    local ok, err = false, nil
    if self.channel == "Global" then
        ok, err = pcall(function() return tcs:SendUniverseChatMessageAsync(text, "") end)
    end
    if not ok and ch then
        local okAsync, errAsync = pcall(function() return ch:SendAsync(text) end)
        if okAsync then
            ok, err = true, nil
        else
            local okInternal, errInternal = pcall(function() return ch:SendInternalAsync(text) end)
            ok = okInternal
            err = okInternal and nil or (tostring(errAsync) .. " / " .. tostring(errInternal))
        end
    end
    if not ok then
        self:postMessage("System", "send failed: " .. tostring(err), self.channel)
        return nil, tostring(err)
    end
    self._recentSent[text] = os.clock()
    if self.channel == "Global" then
        self:postMessage(Services.Players.LocalPlayer.Name, text, "Global")
    end
    return true
end

function CustomChat:destroy()
    for _, key in ipairs({ "_hb", "_expWatch", "_menuOpenConn", "_menuCloseConn" }) do
        local conn = self[key]
        if conn then
            pcall(function() conn:Disconnect() end)
            self[key] = nil
        end
    end
    if self._animConn and self._animConn.Close then
        pcall(function() self._animConn:Close() end)
    end
    if self._nativeConn then
        pcall(function() self._nativeConn:Disconnect() end)
        self._nativeConn = nil
    end
    if self.settingsPanel then
        pcall(function() self.settingsPanel:Destroy() end)
        self.settingsPanel = nil
    end
    if self.preview then
        pcall(function() self.preview:Destroy() end)
        self.preview = nil
    end
    if self.ws and self.ws.stop then
        pcall(function() self.ws:stop() end)
    end
    if self.gui then
        pcall(function() self.gui:Destroy() end)
        self.gui = nil
    end
    if getgenv().HiddenChatInstance == self then
        getgenv().HiddenChatInstance = nil
    end
end

function CustomChat:canReceive()
    if self.ws and self.ws.ready == false then
        return false
    end
    return true
end

function CustomChat:onMessage(payload, source)
    if type(payload) ~= "string" then return end
    local sender, text
    if payload:sub(1, 2) == "1|" then
        sender, text = string.match(payload, "^1%|([^|]+)%|(.*)$")
    else
        sender, text = string.match(payload, "^([^\0]+)\0(.*)$")
    end
    if not sender then sender, text = "System", payload end
    if source == "webhook" and sender == Services.Players.LocalPlayer.Name then
        return
    end
    local key = sender .. "\0" .. text
    local now = os.clock()
    self.seen = self.seen or {}
    if self.seen[key] and now - self.seen[key] < 1.5 then return end
    self.seen[key] = now
    local tag = "WS"
    if source == "anim" then
        tag = "Anim"
    elseif source == "sp" then
        tag = "SP"
    elseif source == "chat" then
        tag = "CHAT"
    elseif source == "tool" then
        tag = "TOOL"
    elseif source == "webhook" then
        tag = "WEBHOOK"
    elseif self.ws == getgenv().MICUP_TTS then
        tag = "MTTS"
    end
    self:postMessage(sender, text, "Hidden", tag)
end

function CustomChat:onImageUrl(payload)
    local name, url = string.match(payload, "^([^\0]*)\0(.*)$")
    if not url then return end
    local A = cloneref(Services.AssetService)
    local ok, editable = pcall(function() return A:CreateEditableImageFromDownloadAsync(url) end)
    if ok and editable then
        local sz = editable.Size
        self:renderImage(name or "?", editable, sz.X, sz.Y, self:transportTag())
    end
end

function CustomChat:onImage(payload)
    if not self.settings.images then return end
    local name, header, stripData = string.match(payload, "^([^\0]*)\0([^\0]*)\0(.*)$")
    if not header then return end
    local w, h, s, palN, colors = string.match(header, "^(%d+);(%d+);(%d+);(%d+);(.*)$")
    if not w then return end
    w, h = tonumber(w), tonumber(h)
    if not w or not h or w <= 0 or h <= 0 or w * h > 1048576 then
        self:postMessage("System", "[image] invalid size", "Hidden")
        return
    end
    local palette = {}
    for c in string.gmatch(colors or "", "[^,]+") do palette[#palette + 1] = c end
    local Hex = loadM("HEX_SRC", "HiddenChannelProject/MICUP-TTS/hex.luau")
    local A = cloneref(Services.AssetService)
    local ok, editable = pcall(function() return A:CreateEditableImage({ Size = Vector2.new(w, h) }) end)
    if not ok or not editable then return end
    local bufLen = w * h * 4
    local buf = buffer.create(bufLen)
    local idx = 0
    for piece in string.gmatch(stripData or "", "[^|]+") do
        local hex = Hex and Hex.decode(piece)
        if hex then
            for i = 1, #hex do
                if idx + 4 > bufLen then break end
                local code = string.byte(hex, i) + 1
                local col = palette[code] or "#00000000"
                buffer.writeu8(buf, idx, tonumber(col:sub(2, 3), 16) or 0); idx = idx + 1
                buffer.writeu8(buf, idx, tonumber(col:sub(4, 5), 16) or 0); idx = idx + 1
                buffer.writeu8(buf, idx, tonumber(col:sub(6, 7), 16) or 0); idx = idx + 1
                buffer.writeu8(buf, idx, tonumber(col:sub(8, 9), 16) or 255); idx = idx + 1
            end
        end
    end
    pcall(function() editable:WritePixelsBuffer(Vector2.new(0, 0), Vector2.new(w, h), buf) end)
    self:renderImage(name or "?", editable, w, h)
end

function CustomChat:importNativeHistory()
    local ec = Services.CoreGui:FindFirstChild("ExperienceChat")
    if not ec then return 0 end
    local key = "HiddenChannel_HistoryImported_" .. tostring(game.JobId)
    if getgenv()[key] then return 0 end
    getgenv()[key] = true
    local sv = nil
    pcall(function()
        sv = ec.appLayout.chatWindow.contentFrame.scrollingView.bottomLockedScrollView.scrollView
    end)
    local tab = "Here"
    pcall(function()
        local cfg = Services.TextChatService:FindFirstChild("ChatInputBarConfiguration")
        local target = cfg and cfg.TargetTextChannel
        if target and target.Name:lower():find("global") then
            tab = "Global"
        end
    end)
    local n = 0
    if sv then
        for _, frame in ipairs(sv:GetChildren()) do
            local tm = frame:FindFirstChild("TextMessage")
            local prefix = tm and tm:FindFirstChild("PrefixText")
            local body = tm and tm:FindFirstChild("BodyText")
            if body and body.Text ~= "" then
                local sender = "System"
                if prefix then
                    sender = prefix.Text:gsub("<[^>]->", ""):gsub(":%s*$", "")
                    if sender == "" then
                        sender = "System"
                    end
                end
                local plain = body.Text:gsub("<[^>]->", "")
                local lead = sender .. ":"
                if sender ~= "System" and plain:sub(1, #lead) == lead then
                    plain = plain:sub(#lead + 1):gsub("^%s+", "")
                end
                plain = plain:gsub("&apos;", "'"):gsub("&quot;", '"'):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&amp;", "&")
                local duplicate = false
                for _, e in ipairs(self.log) do
                    if e.sender == sender and e.text == plain then
                        duplicate = true
                        break
                    end
                end
                if not duplicate then
                    self:postMessage(sender, plain, tab)
                    n = n + 1
                end
            end
        end
    end
    return n
end

function CustomChat:hookTopbarChat()
    local cg = Services.CoreGui
    pcall(function() self:importNativeHistory() end)
    self.experienceChat = cg:FindFirstChild("ExperienceChat")
    if self.experienceChat then
        pcall(function() self.experienceChat.Enabled = false end)
        local app = self.experienceChat:FindFirstChild("appLayout")
        local row = app and app:FindFirstChild("chatInputRow")
        if row then
            for _, nm in ipairs({ "HiddenChatAttach", "HiddenChatInput", "HiddenChatSend" }) do
                local inst = row:FindFirstChild(nm)
                if inst then pcall(function() inst:Destroy() end) end
            end
        end
    end
    if not self._expWatch then
        self._expWatch = Services.RunService.Heartbeat:Connect(function()
            if self.experienceChat and self.experienceChat.Enabled then
                pcall(function() self.experienceChat.Enabled = false end)
            end
            local top = Services.CoreGui:FindFirstChild("TopBarApp")
            if top then
                for _, d in ipairs(top:GetDescendants()) do
                    if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Name == "Text" and d.Text ~= "" and d.Text:match("^%d+$") then
                        pcall(function() d.Text = "" end)
                        pcall(function() d.Visible = false end)
                    end
                end
            end
        end)
    end
    local top = cg:FindFirstChild("TopBarApp")
    local button = nil
    if top then
        for _, d in ipairs(top:GetDescendants()) do
            if d:IsA("ImageButton") and d.Name == "IconHitArea_chat" then
                button = d
                break
            end
        end
    end
    if not button then return false end
    self._chatButton = button
    button.Activated:Connect(function()
        if self.gui then
            self.gui.Enabled = not self.gui.Enabled
        end
        task.defer(function()
            if self.experienceChat then
                pcall(function() self.experienceChat.Enabled = false end)
            end
        end)
    end)
    return true
end

function CustomChat:openFileExplorer()
    local F = loadM("FILE_EXPLORER_SRC", "HiddenChannelProject/HIDDEN-CHAT/file_explorer.luau")
    if not F then
        self:postMessage("System", "file explorer missing", self.channel)
        return
    end
    self.dialog = F.OpenFileDialog({ "All", ".luau", ".lua", ".txt", ".json" }, function(path)
        self.dialog = nil
        self:attachFile(path)
    end)
end

function CustomChat:attachFile(path)
    if type(path) ~= "string" then return end
    if path:match("^https?://") then
        return self:sendImageUrl(path)
    end
    local ok, src = pcall(readfile, path)
    if not ok or type(src) ~= "string" then
        self:postMessage("System", "read failed: " .. path, self.channel)
        return
    end
    local loader = loadstring(src)
    if loader then
        local ok2, spec = pcall(loader)
        if ok2 and type(spec) == "table" and type(spec.strips) == "table" then
            local N = string.char(0)
            local header = string.format("%d;%d;%d;%d;%s", spec.width or 0, spec.height or 0, spec.strip or 8, #(spec.palette or {}), table.concat(spec.palette or {}, ","))
            local strips = table.concat(spec.strips or {}, "|")
            local name = Services.Players.LocalPlayer.Name
            self:onImage(name .. N .. header .. N .. strips)
            if self.ws and self.ws.running and self.ws.sendZip then
                return self.ws:sendZip("img_" .. name, header .. N .. strips)
            end
            if self.anim then
                local serialized = header .. N .. strips
                if #serialized <= 60 then
                    self:postMessage("System", "sending image over AnimDATA (slow)...", "Hidden")
                    self.anim:sendAsync("I|" .. serialized)
                    return true
                end
                self:postMessage("System", "image too large for AnimDATA (" .. #serialized .. " bytes) - use WebSocket transport", "Hidden")
                return nil, "too_large"
            end
            self:postMessage("System", "no transport available for images", "Hidden")
            return nil, "no_transport"
        end
    end
    self:postMessage("System", "unsupported file (use a URL or a spec): " .. path, self.channel)
end

function CustomChat:transportTag()
    local eff = self:effectiveTransport()
    local map = { ws = "WS", anim = "Anim", webhook = "WEBHOOK", sp = "SP", tool = "TOOL", chat = "CHAT", ["micup-tts"] = "MTTS" }
    return map[eff] or "LOCAL"
end

function CustomChat:sendImageUrl(url)
    local name = Services.Players.LocalPlayer.Name
    local N = string.char(0)
    self:onImageUrl(name .. N .. url)
    local eff = self:effectiveTransport()
    local tag = self:transportTag()
    if eff == "ws" and self.ws then
        pcall(function() self.ws:send("R" .. N .. name .. N .. url) end)
    elseif eff == "anim" and self.anim then
        self.anim:sendAsync("R|" .. name .. "|" .. url)
    elseif eff == "webhook" and getgenv().WEBHOOK_CHANNEL then
        pcall(function() getgenv().WEBHOOK_CHANNEL:send("R" .. N .. name .. N .. url) end)
    elseif eff == "chat" and getgenv().CHAT_CHANNEL then
        pcall(function() getgenv().CHAT_CHANNEL:send("R" .. N .. name .. N .. url) end)
    end
end

function CustomChat:sendEditable(name, editable)
    if not self.ws or not editable then return nil, "no_ws" end
    local sz = editable.Size
    local buf = editable:ReadPixelsBuffer(Vector2.new(0, 0), sz)
    local raw
    local ok = pcall(function() raw = buffer.tostring(buf) end)
    if not ok or not raw then
        local parts = {}
        for i = 0, buffer.len(buf) - 1 do parts[#parts + 1] = string.char(buffer.readu8(buf, i)) end
        raw = table.concat(parts)
    end
    local payload = "E;" .. sz.X .. ";" .. sz.Y .. ";" .. raw
    return self.ws:sendZip("raw_" .. tostring(name), payload)
end

function CustomChat:onRawImage(name, payload)
    local w, h, raw = payload:match("^E;(%d+);(%d+);(.*)$")
    if not w then return end
    w, h = tonumber(w), tonumber(h)
    local A = cloneref(Services.AssetService)
    local ok, editable = pcall(function() return A:CreateEditableImage({ Size = Vector2.new(w, h) }) end)
    if not ok or not editable then return end
    local buf = buffer.fromstring(raw)
    if buffer.len(buf) < w * h * 4 then
        self:postMessage("System", "[image] truncated raw data", "Hidden")
        return
    end
    pcall(function() editable:WritePixelsBuffer(Vector2.new(0, 0), Vector2.new(w, h), buf) end)
    self:renderImage(name, editable, w, h)
end

function CustomChat:bindChannels()
    if self.anim then
        local ok, conn = pcall(function() return self.anim:connect() end)
        if ok and conn then
            self._animConn = conn
            conn.OnMessage:Connect(function(player, text)
                if player ~= Services.Players.LocalPlayer then
                    local sender = "Player"
                    pcall(function() sender = player and player.Name or "Player" end)
                    local payload = tostring(text)
                    local ci, ct, cbody = payload:match("^C(%d+)/(%d+)|(.*)$")
                    if ci then
                        self._animBuf = self._animBuf or {}
                        local buf = self._animBuf[sender]
                        if not buf or buf.total ~= tonumber(ct) then
                            buf = { total = tonumber(ct), parts = {} }
                            self._animBuf[sender] = buf
                        end
                        buf.parts[tonumber(ci)] = cbody
                        for i = 1, buf.total do
                            if not buf.parts[i] then
                                return
                            end
                        end
                        payload = table.concat(buf.parts, "", 1, buf.total)
                        self._animBuf[sender] = nil
                    end
                    if payload:sub(1, 2) == "I|" then
                        self:onImage(sender .. string.char(0) .. payload:sub(3))
                    elseif payload:sub(1, 2) == "R|" then
                        local nm, u = payload:sub(3):match("^([^|]*)|(.*)$")
                        self:onImageUrl(tostring(nm) .. string.char(0) .. tostring(u))
                    else
                        self:onMessage(sender .. string.char(0) .. payload, "anim")
                    end
                end
            end)
        end
    end
    if self.ws then
        self.ws:listen("M", function(text) if self:canReceive() then self:onMessage(text, "ws") end end)
        self.ws:listen("I", function(text) if self:canReceive() then self:onImage(text) end end)
        self.ws:listen("R", function(text) if self:canReceive() then self:onImageUrl(text) end end)
        self.ws:listen("W", function(payload)
            if not self:canReceive() then return end
            local body = payload
            if body:sub(1, 2) == "W" .. string.char(0) then body = body:sub(3) end
            local target, sender, msg = body:match("^([^\0]*)\0([^\0]*)\0(.*)$")
            if not target then
                target, msg = body:match("^([^\0]*)\0(.*)$")
                sender = "Whisper"
            end
            if not target or not msg then return end
            local me = Services.Players.LocalPlayer.Name
            if target:lower() == me:lower() then
                self:postMessage(tostring(sender), "[whisper] " .. msg, "Hidden")
            end
        end)
        local prevZip = self.ws.onZip
        self.ws.onZip = function(id, data)
            if not self:canReceive() then return end
            if tostring(id):sub(1, 4) == "img_" then
                self:onImage(tostring(id):sub(5) .. "\0" .. data)
            elseif tostring(id):sub(1, 4) == "raw_" then
                self:onRawImage(tostring(id):sub(5), data)
            end
            if prevZip then pcall(prevZip, id, data) end
        end
    end
    local coreIds = {}
    local seenNative = {}
    local seenUniverse = {}
    pcall(function()
        self._coreConn = Services.TextChatService.CoreMessageReceived:Connect(function(msg)
            if msg and msg.MessageId then
                coreIds[msg.MessageId] = true
            end
        end)
    end)
    local function handleNative(msg, forcedTab)
        if not msg or not msg.Text then return end
        local srcName = nil
        pcall(function() srcName = msg.TextSource and msg.TextSource.Name end)
        local lpName = Services.Players.LocalPlayer.Name
        if srcName == lpName then
            local t = self._recentSent[msg.Text]
            if t and os.clock() - t < 5 then return end
        end
        local chName = nil
        pcall(function() chName = msg.TextChannel and msg.TextChannel.Name end)
        if chName == "RBXSystem" then return end
        if msg.MessageId then
            if seenNative[msg.MessageId] then return end
            seenNative[msg.MessageId] = true
        end
        if msg.MessageId and coreIds[msg.MessageId] then return end
            local name = "System"
            pcall(function()
                if msg.TextSource then
                    name = msg.TextSource.DisplayName or msg.TextSource.Name or name
                end
            end)
            if name == "" and msg.PrefixText and msg.PrefixText ~= "" then
                name = msg.PrefixText:gsub("<[^>]->", ""):gsub(":%s*$", "")
            end
            if name == "" then
                name = "System"
            end
            local verified = false
            local okV, vVal = pcall(gethiddenproperty, msg, "Verified")
            if okV then
                verified = vVal == true
            end
            local text = msg.Text or ""
            local rewritten = nil
            pcall(function()
                if msg.WasRewritten and type(msg.RewrittenText) == "string" and msg.RewrittenText ~= "" then
                    rewritten = msg.RewrittenText
                end
            end)
            local shown = rewritten or text
            if verified then
                shown = "✔ " .. shown
            end
            if rewritten and rewritten ~= text then
                shown = shown .. "  [rewritten from: " .. text .. "]"
            end
            local channelName = "?"
            pcall(function() channelName = msg.TextChannel and msg.TextChannel.Name or "?" end)
            if channelName == self.name or channelName == "Hidden" then return end
            local tab = forcedTab or (channelName:lower():find("global") and "Global" or "Here")
            self:postMessage(name, shown, tab)
    end
    local ok, conn = pcall(function()
        return Services.TextChatService.MessageReceived:Connect(handleNative)
    end)
    self._nativeConn = ok and conn or nil
    pcall(function()
        self._sendingConn = Services.TextChatService.SendingMessage:Connect(handleNative)
    end)
    pcall(function()
        self._universeConn = Services.TextChatService.UniverseChatMessageReceived:Connect(function(msg)
            local id = nil
            pcall(function() id = msg and msg.MessageId end)
            if id then
                if seenUniverse[id] then return end
                seenUniverse[id] = true
            end
            handleNative(msg, "Global")
        end)
    end)
end

function CustomChat:startFade()
    local RunService = Services.RunService
    self._hb = RunService.Heartbeat:Connect(function()
        local now = os.clock()
        if self._lastFade and now - self._lastFade < 0.1 then return end
        self._lastFade = now
        local ec = Services.CoreGui:FindFirstChild("ExperienceChat")
        local app = ec and ec:FindFirstChild("appLayout")
        local sv = app and app:FindFirstChild("chatWindow") and app.chatWindow:FindFirstChild("contentFrame")
        sv = sv and sv:FindFirstChild("scrollingView")
        local source = nil
        if sv then
            for _, d in ipairs(sv:GetDescendants()) do
                if d:IsA("TextLabel") and d.Text ~= "" then
                    source = d
                    break
                end
            end
        end
        local win = app and app:FindFirstChild("chatWindow")
        local winFade = win and win.BackgroundTransparency or 0.3
        local targetWindow = math.clamp((winFade - 0.3) / 0.7, 0, 1)
        local targetText = source and source.TextTransparency or 0
        local target = math.max(targetWindow, targetText)
        if self.experienceChat and self.experienceChat.Enabled == false then
            target = 0
        end
        if self.input and self.input:IsFocused() then
            target = 0
        end
        if self._lastActivity and now - self._lastActivity < 5 then
            target = 0
        end
        if self._guiWasEnabled ~= nil and not Services.GuiService.MenuIsOpen then
            if self.gui then
                self.gui.Enabled = self._guiWasEnabled
            end
            self._guiWasEnabled = nil
        end
        if self.root then
            local cur = self.root.GroupTransparency
            pcall(function()
                self.root.GroupTransparency = cur + (target - cur) * 0.35
            end)
        end
    end)
end

function CustomChat:applyMenuHide()
    local gs = Services.GuiService
    if self._menuOpenConn then
        return
    end
    self._menuOpenConn = gs.MenuOpened:Connect(function()
        if self.gui then
            self._guiWasEnabled = self.gui.Enabled
            self.gui.Enabled = false
        end
    end)
    self._menuCloseConn = gs.MenuClosed:Connect(function()
        if self.gui and self._guiWasEnabled ~= nil then
            self.gui.Enabled = self._guiWasEnabled
            self._guiWasEnabled = nil
        end
    end)
end

function CustomChat:saveSettings()
    getgenv()["HiddenChannel_Settings"] = self.settings
end

function CustomChat:openSettings()
    if self.settingsPanel then
        self.settingsPanel:Destroy()
        self.settingsPanel = nil
        self.advancedBox = nil
        return
    end
    local panel = make("Frame", { Name = "CustomSettings", Size = UDim2.fromOffset(211, 160), Position = UDim2.new(0, 260, 0, 44), BackgroundColor3 = BG, BorderSizePixel = 1, BorderColor3 = Color3.fromRGB(60, 60, 70), ZIndex = 10 }, self.root)
    make("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)
    local drag = Instance.new("UIDragDetector")
    drag.Name = "Drag"
    pcall(function()
        drag.DragStyle = Enum.UIDragDetectorDragStyle.TranslatePlane
        drag.ResponseStyle = Enum.UIDragDetectorResponseStyle.Offset
    end)
    drag.Parent = panel
    local title = make("TextLabel", { Size = UDim2.new(1, -30, 0, 20), Position = UDim2.fromOffset(8, 2), BackgroundTransparency = 1, Text = "Settings", TextWrapped = true, TextColor3 = FG, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 11 }, panel)
    setFont(title, Enum.FontWeight.Bold)
    local close = make("TextButton", { Size = UDim2.fromOffset(20, 18), Position = UDim2.new(1, -24, 0, 3), BackgroundColor3 = SURFACE, Text = "X", TextColor3 = FG, TextSize = 11, BorderSizePixel = 0, ZIndex = 11 }, panel)
    close.Activated:Connect(function() panel:Destroy(); self.settingsPanel = nil; self.advancedBox = nil end)
    local rows = make("ScrollingFrame", { Name = "Rows", Size = UDim2.new(1, -12, 1, -28), Position = UDim2.fromOffset(6, 24), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 2, CanvasSize = UDim2.new(), ZIndex = 11 }, panel)
    pcall(function() rows.AutomaticCanvasSize = Enum.AutomaticSize.Y end)
    make("UIListLayout", { Padding = UDim.new(0, 3) }, rows)

    local advBox = make("Frame", { Name = "AdvancedBox", Size = UDim2.new(1, -12, 0, 170), Position = UDim2.fromOffset(6, 148), BackgroundTransparency = 1, Visible = false, ZIndex = 11 }, panel)
    local function field(label, value, y)
        make("TextLabel", { Size = UDim2.fromOffset(80, 24), Position = UDim2.fromOffset(0, y), BackgroundTransparency = 1, Text = label, TextWrapped = true, TextColor3 = DIM, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 }, advBox)
        return make("TextBox", { Size = UDim2.new(1, -84, 0, 24), Position = UDim2.fromOffset(84, y), BackgroundColor3 = SURFACE, Text = value or "", TextColor3 = FG, TextSize = 11, ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 }, advBox)
    end
    local webhookBox = field("WEBHOOK", getgenv().HiddenChannel_Webhook, 0)
    local wsBox = field("WEBSOCKET", getgenv()["HiddenChannel_WS"], 28)
    local prefixBox = field("PREFIX", self.settings.prefix, 56)
    local save = make("TextButton", { Size = UDim2.fromOffset(90, 24), Position = UDim2.fromOffset(0, 90), BackgroundColor3 = Color3.fromRGB(0, 120, 215), Text = "Save", TextColor3 = FG, TextSize = 12, BorderSizePixel = 0, ZIndex = 12 }, advBox)
    save.Activated:Connect(function()
        self.settings.prefix = (prefixBox.Text ~= "" and prefixBox.Text) or "/"
        getgenv()["HiddenChannelSettings"] = {
            Webhook = webhookBox.Text ~= "" and webhookBox.Text or nil,
            WebSocket = wsBox.Text ~= "" and wsBox.Text or nil,
            Prefix = self.settings.prefix,
        }
        if webhookBox.Text ~= "" then getgenv().HiddenChannel_Webhook = webhookBox.Text end
        if wsBox.Text ~= "" then getgenv()["HiddenChannel_WS"] = wsBox.Text end
        self:saveSettings()
        self:postMessage("System", "advanced settings saved", self.channel)
    end)
    self.advancedBox = advBox
    self.settingsPanel = panel
    self.settingsRows = rows
    self:refreshSettings()
end

function CustomChat:effectiveTransport()
    local mode = self.settings.transportMode or "auto"
    if mode == "auto" then
        local order = getgenv().HiddenChannel_Priority or { "webhook", "ws", "anim" }
        for _, candidate in ipairs(order) do
            if candidate == "ws" and self.ws and self.ws.running then return "ws" end
            if candidate == "anim" and self.anim then return "anim" end
            if candidate == "webhook" and getgenv().WEBHOOK_CHANNEL then return "webhook" end
            if candidate == "chat" and getgenv().CHAT_CHANNEL then return "chat" end
            if candidate == "sp" and getgenv().PHYS_CHANNEL then return "sp" end
            if candidate == "tool" and getgenv().TOOL_CHANNEL then return "tool" end
            if candidate == "micup-tts" and getgenv().MICUP_TTS then return "micup-tts" end
        end
        return "none"
    elseif mode == "ws" then
        return (self.ws and self.ws.running) and "ws" or "ws-offline"
    elseif mode == "anim" then
        return self.anim and "anim" or "anim-missing"
    elseif mode == "micup-tts" then
        return getgenv().MICUP_TTS and "micup-tts" or "micup-tts-not-loaded"
    elseif mode == "sp" then
        return getgenv().PHYS_CHANNEL and "sp" or "sp-missing"
    elseif mode == "chat" then
        return getgenv().CHAT_CHANNEL and "chat" or "chat-missing"
    elseif mode == "tool" then
        return getgenv().TOOL_CHANNEL and "tool" or "tool-missing"
    elseif mode == "webhook" then
        return getgenv().WEBHOOK_CHANNEL and "webhook" or "webhook-missing"
    end
    return mode
end

function CustomChat:cycleTransport()
    local order = { "auto", "ws", "anim" }
if game.PlaceId == 15546218972 or game.PlaceId == 6884319169 then
    table.insert(order, "micup-tts")
end
table.insert(order, "sp")
table.insert(order, "chat")
table.insert(order, "tool")
if getgenv().WEBHOOK_CHANNEL then
    table.insert(order, "webhook")
end
    local mode = self.settings.transportMode or "auto"
    local nextMode = "auto"
    for i, m in ipairs(order) do
        if m == mode then
            nextMode = order[(i % #order) + 1]
            break
        end
    end
    self.settings.transportMode = nextMode
    if nextMode ~= "tool" and getgenv().TOOL_CHANNEL and getgenv().TOOL_CHANNEL.running then
        pcall(function() getgenv().TOOL_CHANNEL:close() end)
    end
    if nextMode ~= "sp" and getgenv().PHYS_CHANNEL and getgenv().PHYS_CHANNEL.running then
        pcall(function() getgenv().PHYS_CHANNEL:close() end)
    end
    self:saveSettings()
    self:refreshSettings()
end

function CustomChat:refreshSettings()
    local rows = self.settingsRows
    if not rows then return end
    for _, c in ipairs(rows:GetChildren()) do if c:IsA("TextButton") then c:Destroy() end end
    local eff = self:effectiveTransport()
    local dot
    if eff == "webhook" then
        dot = Color3.fromRGB(80, 220, 120)
    elseif eff == "anim" or eff == "ws" then
        dot = Color3.fromRGB(230, 200, 80)
    elseif eff == "sp" or eff == "chat" or eff == "tool" or eff == "micup-tts" then
        dot = Color3.fromRGB(230, 150, 60)
    else
        dot = Color3.fromRGB(230, 90, 90)
    end
    local status = make("TextButton", {
        Name = "TransportStatus", Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = SURFACE, BorderSizePixel = 0,
        Text = "● " .. eff .. "  |  mode: " .. tostring(self.settings.transportMode or "auto"),
        TextColor3 = dot, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12,
    }, rows)
    setFont(status, Enum.FontWeight.Medium)
    make("UICorner", { CornerRadius = UDim.new(0, 5) }, status)
    status.Activated:Connect(function() self:cycleTransport() end)
    for _, def in ipairs({ { key = "compact", label = "Compact" }, { key = "images", label = "Show Images" }, { key = "encode", label = "Toggle Encode" } }) do
        local on = self.settings[def.key] == true
        local item = make("TextButton", { Name = def.key, Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = on and Color3.fromRGB(40, 70, 50) or SURFACE, BorderSizePixel = 0, Text = (on and "[x] " or "[ ] ") .. def.label, TextColor3 = FG, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 }, rows)
        setFont(item, Enum.FontWeight.Medium)
        make("UICorner", { CornerRadius = UDim.new(0, 5) }, item)
        item.Activated:Connect(function()
            self.settings[def.key] = not self.settings[def.key]
            self:saveSettings()
            if def.key == "encode" then
                local s = getgenv()["HiddenChannelSettings"]
                if type(s) ~= "table" then
                    s = {}
                end
                s.Encode = self.settings.encode
                getgenv()["HiddenChannelSettings"] = s
                self:postMessage("System", "encode = " .. tostring(self.settings.encode), self.channel)
            end
            self:refreshSettings()
        end)
    end
    local advBtn = make("TextButton", { Name = "Advanced", Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = SURFACE, BorderSizePixel = 0, Text = "Advanced...", TextColor3 = FG, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 }, rows)
    setFont(advBtn, Enum.FontWeight.Medium)
    make("UICorner", { CornerRadius = UDim.new(0, 5) }, advBtn)
    advBtn.Activated:Connect(function() self:openAdvanced() end)
    local copyLogs = make("TextButton", { Name = "CopyLogs", Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = SURFACE, BorderSizePixel = 0, Text = "Copy Logs (JSON)", TextColor3 = FG, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 }, rows)
    setFont(copyLogs, Enum.FontWeight.Medium)
    make("UICorner", { CornerRadius = UDim.new(0, 5) }, copyLogs)
    copyLogs.Activated:Connect(function()
        local ok, json = pcall(function()
            local safe = {}
            for i, e in ipairs(self.log) do
                safe[i] = { sender = cleanText(e.sender), text = cleanText(e.text), channel = cleanText(e.channel), ts = e.ts }
            end
            return Services.HttpService:JSONEncode(safe)
        end)
        if ok and type(setclipboard) == "function" then
            pcall(setclipboard, json)
        end
        self:postMessage("System", ok and ("logs copied (" .. #json .. " bytes)") or "log encode failed", self.channel)
    end)
end

function CustomChat:openAdvanced()
    local panel = self.settingsPanel
    local advBox = self.advancedBox
    if not panel or not advBox then
        return
    end
    local expanded = not advBox.Visible
    advBox.Visible = expanded
    panel.Size = expanded and UDim2.fromOffset(211, 340) or UDim2.fromOffset(211, 160)
    if self.settingsRows then
        self.settingsRows.Size = expanded and UDim2.new(1, -12, 0, 120) or UDim2.new(1, -12, 1, -28)
    end
end
return CustomChat
]=],
    ["CORE/ui_assets.lua"] = [[
--!nocheck
local Assets = {}

local ICONS = {
    send = "iVBORw0KGgoAAAANSUhEUgAAATEAAAEACAMAAADsnbFSAAAATlBMVEX///9HcEz////////////////////////////////////////////////////////////////////////////////////////////////wGxU1AAAAGXRSTlMzAP79Afo1BCxS5iE5zZiF8XO7YUXaqgkVHM+yQAAAGgFJREFUeNrsndt2qzgMhh2DwYA5n9//RbckkzbtbpAhkARWfDEXM7Nmd77ql3WyEJdjHL/3L2FTl1nX5WWTXC5h6L/mJxHH4AV0/AZwVWmbVl2WR4n9mx9i94iBjTXpCMeT+NcxznV/+djYfWChn+StGm9OnNY9KPND7O8TXoY8HkellEdHIby0HF6iTHEESV7CKB6Vd2Ni0lNjXA/0Dz/E/rewC/qwyYNdkUl0ZgMK9kPsPycWJhlIcvx1wObaXOM//xD7BQycWCtH7zexUaqxyLX/bGEegViSekrK/4kBxDiD/4HnCvMIxDS4/f+BoTDByjLTP1eY704McqNLcI8YXAej6hq6HD7EvqP9SxPL+8TGoor8Z8ayByDmR/dtbIS4zKui4YlmdgBi4RwxuABGL60/xBYQw8gWM6ZnCfP4xEZINMe2fpowT0AMhQkZU3/p/Q8xR2JgZJAxJc9JMk9BjEoZRf6cUsY5iJEwiwzc//4Fs9MQgyuzyPQTksyzEKNSxpgl/keVzsRImJ3e3f2fiBhmTJSX7+vLzkRsxH+tM/1Hle7EqJTRhLtmTOcihsIcq6jf88o8GTFqmKSI7EPMlRjEZWrXUsbpiJEw0zLZTZjnI0Y3Zpwne7XlzkgMa4wxZEx+/yG2wP0jsl1i2XMSo8AMM6YPMdcjKcmEjGn7uuxJiVG/3OtMuH1gdlpiWMrwUrP9hMGJiUlvlFW0uTDPS2yKZZutM6aDE2NBqjbaOPo/uo1JyVWyaSh7wzDj0MQIF4NM2X75dsgOTUwVcSE9ts0Ul1sO5R2XmByl1+ad7YjPeTLslw/bObMjE/PgJoxSxSkTR//L7d4xHZxYNNSVx1kZZkw0lfEhhsR03RUj48ywYIZD2ZswOzqxJEgiQMYEZtjJzES4iTCPT0xoROYpvvrTbOL+D0/MGJ1EWcxdmcoDZNEWUcbxbSwwQjdZ7HEZ09TJ9D/E4Gjd5CmlRPPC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",
    attach = "iVBORw0KGgoAAAANSUhEUgAAAPgAAAEACAMAAACpuUv5AAAAUVBMVEVHcEz///////////////////////////////////////////////////////////////////////////////////////////////////////9jlXTzAAAAGnRSTlMAM/3+NDf6J0IswrsE1J4k7q5zi19T5A49GluH7IsAABMiSURBVHja3F2LcqsqFK28BI0oIEb5/w89G5M0SQWjOcVomTvT3k6bk5XFXuwX26+vRet0Ot2/HwTZyRLD6fEtnr5+c91ecOC21dpIpVS5n6WUNEa3lg+/DP7yOgO1WhZV1zjnsNvRwghhh5uuKpS2dLgy9TvQz0POddnc/iG2u4WuVDSltmI4/xbjmVbdCHlXTAe4H99fp3R2+n/j/vqyZdew6wvvGfrt3SHWdKX9r+3u/5Kbyps0ZgjtnO+rvTPsP4JK8m91emeJtnDuwYaOsLwGIeeKVryvabwE2EcC/QDeuZK/qXJn0yB34MWYOb9j3rmC8+uIdN9Ih9NNkpWGDr/Mld/mR2bcb3dlVyI/22L8w2MvIK6y5zV8n3TjDg/74tI0+rQc91k2O3PI/2M18rwUN1Fs1Ia/sDBzTJFlblx2eFl7NnSQOLFA4U5n9Zdgj+e5k/UCXZPM/Snc45luTi91zSzScwzhwD7WkoARucbMn+enc9s4hF6EALDwnuSLvQyjmGvaeeTeb0EzqO8vvxfGH94QntP2js/hFuVL79wz3jRVsZtVNQ1jr+QYLKLo45QPis3RjcbEzpjQ3NdqtRmTYzjOGnZIiqigGxYTtjHAdYUE0H0m6rrO97PqWmS9bbUs2Ez6AGMvcOH8WhYVdP9qTSFbWg+5yOjuViYAft+aoomnRJmr+pDAnb4GwyIBmYfdSVsLAv8IISTb2YK35N9YnltZNTPnkToHgVsWi0zgHJQ82x3ewCcgrOxiKEDZ+9BOr2XkL+AsKFouREZ2Dh3eH9hhW0VOZPihGgKUtx0LAoffL9scdvkRGKc0z31mGIeRMDsFPqiwsvlMrc3pEWCPi9K6BXkPiTv8TNWTHJvughsEOVRwcRjYI/TaFigUaMFZzvQz5RCcVJhFDgGbZUfCDaae2yrsgSIfmj/jboNnOJhK1Ypj4QbKhWi7oOH6FNzjWQ5nuGSBZBPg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",
    settings = "iVBORw0KGgoAAAANSUhEUgAAAQAAAAEACAMAAABrrFhUAAAAUVBMVEX///9HcEz///////////////////////////////////////////////////////////////////////////////////////////////////9gj/dzAAAAGnRSTlMzAP36/gM1OC4qI83vquK7TYWWWWZ01kIYC2N8iSQAABt/SURBVHja3Fxrm6usDqWAXFREEbz9/x96gp1rDYpOZ5/Oy4f9zHQ7QJZhrSRAye1ftKKAf2YiMxuZ3//m9xv5J/bfbr2z1YlmXb/+2X8CALBjNM2y8CW7waONGf+JE/wTANoKbGKnGl941d7+GwDcxmqJFp1qgBev5H9jCZRg/3K+UbZU098HAJzY0YUuVxBYmPt9Jvx9D5ibSw4AjS3N/Nc9oLgVfc2vAsDrvvhtF/h1AGbHrq2A+xqY/zwAk+XXAeB2+vsAnAuBHsOhvw+AWq46wOoC6m8DAJNvfwTA0v62EP42AHP4GQBh/uMATO5nALjpjwOg7WUOXP/Q6r8MAKSzsvkZAI380x4w38blZ42Pt/kVASjeaxXFbtGiuHnEAfjOG9984Hc9IHMeTwcABitIH3yrd4t3IAIdfzQLfq0Tbdk+y/dkYB1Ztz70pLgql+Sa+bN3tqmbynT9lB66uJUOMaruQoe00NUIWDsyAJ9PfWcqmIh1fr4GAblkv4YX+zbZ2o1J9IubsFuv5pWadLltE6n4dhVYkuz8Voyufu+VdfoSApc8QNqFMko5pYwtvPZTuho4ICmeGZUUmybVaJDEcUhXBicP5rO3idDFyn/jARurKDUJsQYOpHQDQO2kEmTThJLwPjePM5/qWxmajdXzAADe6Ydv6xp+ZIPH3A+eDZtqEFvqIBRBmhKhRh4PmFXwUWjY4zyG/nwlnVyxn3+DPv7WOIVAUBQOsajpSaL1DfK429oEHxAHERbl3z3xCgLkLP+B/Vu3hmnbWL16HHwyGABS4fYriQFgpu1LKHogV7aZxorAyWVAztlftM124GWdTB3KzeDAlmzDAZXGKCCSgKoQAKzcvIQS1gpFCo2AQNOerCKe9ACwn3J8I4MuRjxGrdFdHlWQGpXyAGU2Onh/qd/ja2HAfHwWdwR+C4CV//lO8tqEh8HDhtajCKQBcNjz4WEWodlJsPlZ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",
}

local ROOT = "workspace/hc_icons"

local function ensure()
    if not isfolder(ROOT) then
        pcall(makefolder, ROOT)
    end
end

function Assets.icon(name)
    if type(getcustomasset) ~= "function" or type(writefile) ~= "function" then
        return nil
    end
    local b64 = ICONS[name]
    if not b64 then
        return nil
    end
    ensure()
    local path = ROOT .. "/" .. name .. ".png"
    if not isfile(path) then
        local ok, data = pcall(function() return crypt.base64decode(b64) end)
        if not ok or type(data) ~= "string" then
            return nil
        end
        if not pcall(writefile, path, data) then
            return nil
        end
    end
    local ok, asset = pcall(function() return getcustomasset(path) end)
    return ok and asset or nil
end

return Assets

]],
    ["HIDDEN-CHAT/file_explorer.luau"] = [[
--!nocheck
local FileExplorer = {}
FileExplorer.__index = FileExplorer
FileExplorer.active = nil

local function getParent()
    local ok, h = pcall(gethui)
    if ok and h then
        return h
    end
    local ok2, cg = pcall(function() return game:GetService("CoreGui") end)
    if ok2 and cg then
        return cg
    end
    return game:GetService("Players").LocalPlayer.PlayerGui
end

local function norm(path)
    return tostring(path or ""):gsub("\\", "/")
end

local function relativePath(full, root)
    full = norm(full)
    root = norm(root)
    if full:sub(1, #root) == root then
        local rest = full:sub(#root + 1)
        return rest:gsub("^/+", "")
    end
    return full
end

local function listFolder(path)
    local ok, entries = pcall(listfiles, path)
    if not ok or type(entries) ~= "table" then
        return {}
    end
    local folders, files = {}, {}
    for _, full in ipairs(entries) do
        local okDir, isDir = pcall(isfolder, full)
        local rel = relativePath(full, path)
        if isDir then
            folders[#folders + 1] = { name = rel, path = full, kind = "folder" }
        else
            files[#files + 1] = { name = rel, path = full, kind = "file" }
        end
    end
    table.sort(folders, function(a, b) return a.name < b.name end)
    table.sort(files, function(a, b) return a.name < b.name end)
    local out = {}
    for _, f in ipairs(folders) do out[#out + 1] = f end
    for _, f in ipairs(files) do out[#out + 1] = f end
    return out
end

local function new(t, parent, props)
    local i = Instance.new(t)
    if props then
        for k, v in pairs(props) do
            pcall(function() i[k] = v end)
        end
    end
    if parent then
        i.Parent = parent
    end
    return i
end

function FileExplorer.OpenFileDialog(filterExtensions, onFileSelected)
    if FileExplorer.active then
        pcall(function() FileExplorer.active:close() end)
        FileExplorer.active = nil
    end
    local parent = getParent()
    for _, c in ipairs(parent:GetChildren()) do
        if c:IsA("ScreenGui") and c.Name == "FileExplorer" then
            c:Destroy()
        end
    end
    filterExtensions = filterExtensions or { "All", ".txt", ".json", ".png" }
    local self = setmetatable({}, FileExplorer)
    FileExplorer.active = self
    self.onSelect = onFileSelected
    self.filters = filterExtensions
    self.filterIndex = 1
    self.current = ""
    self.selected = nil
    self.entries = {}
    self.known = {}
    self.query = ""
    self.checked = 0

    local gui = new("ScreenGui", getParent(), { Name = "FileExplorer", ResetOnSpawn = false })
    local frame = new("Frame", gui, {
        Name = "Window", Size = UDim2.fromOffset(420, 320),
        Position = UDim2.new(0.5, -210, 0.5, -160),
        BackgroundColor3 = Color3.fromRGB(24, 24, 24),
        BorderSizePixel = 1, BorderColor3 = Color3.fromRGB(48, 48, 48),
    })
    self.gui = gui
    self.frame = frame

    local header = new("Frame", frame, {
        Name = "Header", Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = Color3.fromRGB(33, 33, 33), BorderSizePixel = 0,
    })
    new("TextLabel", header, {
        Name = "Title", Size = UDim2.new(1, -40, 1, 0), Position = UDim2.fromOffset(10, 0),
        BackgroundTransparency = 1, Text = "Select File", TextColor3 = Color3.fromRGB(234, 234, 234),
        Font = Enum.Font.GothamBold, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left,
    })
    local close = new("TextButton", header, {
        Name = "Close", Size = UDim2.fromOffset(28, 24), Position = UDim2.new(1, -32, 0, 3),
        BackgroundColor3 = Color3.fromRGB(45, 45, 45), Text = "X",
        TextColor3 = Color3.fromRGB(234, 234, 234), Font = Enum.Font.GothamBold, TextSize = 13,
    })
    close.Activated:Connect(function() self:close() end)

    local nav = new("Frame", frame, {
        Name = "Nav", Size = UDim2.new(1, -20, 0, 26), Position = UDim2.fromOffset(10, 38),
        BackgroundTransparency = 1,
    })
    local up = new("TextButton", nav, {
        Name = "Up", Size = UDim2.fromOffset(28, 24), BackgroundColor3 = Color3.fromRGB(45, 45, 45),
        Text = "↑", TextColor3 = Color3.fromRGB(234, 234, 234), Font = Enum.Font.GothamBold, TextSize = 14,
    })
    up.Activated:Connect(function() self:goUp() end)
    local pathBox = new("TextBox", nav, {
        Name = "Path", Size = UDim2.new(1, -96, 0, 24), Position = UDim2.fromOffset(34, 0),
        BackgroundColor3 = Color3.fromRGB(33, 33, 33), Text = "workspace",
        TextColor3 = Color3.fromRGB(234, 234, 234), Font = Enum.Font.Code, TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false,
    })
    local search = new("TextBox", nav, {
        Name = "Search", Size = UDim2.new(1, -120, 0, 24), Position = UDim2.fromOffset(60, 0),
        BackgroundColor3 = Color3.fromRGB(33, 33, 33), Text = "",
        PlaceholderText = "Search...", TextColor3 = Color3.fromRGB(234, 234, 234),
        Font = Enum.Font.Code, TextSize = 11, ClearTextOnFocus = false,
    })
    search:GetPropertyChangedSignal("Text"):Connect(function()
        self.query = search.Text:lower()
        self:refresh()
    end)
    self.searchBox = search
    local add = new("TextButton", nav, {
        Name = "Add", Size = UDim2.fromOffset(28, 24), Position = UDim2.new(1, -28, 0, 0),
        BackgroundColor3 = Color3.fromRGB(45, 45, 45), Text = "+",
        TextColor3 = Color3.fromRGB(234, 234, 234), Font = Enum.Font.GothamBold, TextSize = 14,
    })
    add.Activated:Connect(function()
        local name = pathBox.Text:match("([^/]+)$") or ""
        local newPath = (self.current == "" and "" or (self.current .. "/")) .. name
        pcall(makefolder, newPath)
        self:refresh()
    end)
    self.pathBox = pathBox

    local list = new("ScrollingFrame", frame, {
        Name = "List", Size = UDim2.new(1, -20, 1, -130), Position = UDim2.fromOffset(10, 70),
        BackgroundColor3 = Color3.fromRGB(21, 21, 21), BorderSizePixel = 1,
        BorderColor3 = Color3.fromRGB(48, 48, 48), ScrollBarThickness = 6,
    })
    local layout = new("UIListLayout", list, { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder })
    self.list = list
    self.layout = layout

    local bottom = new("Frame", frame, {
        Name = "Bottom", Size = UDim2.new(1, -20, 0, 48), Position = UDim2.fromOffset(10, 266),
        BackgroundTransparency = 1,
    })
    local fileBox = new("TextBox", bottom, {
        Name = "FileName", Size = UDim2.new(1, -180, 0, 24), BackgroundColor3 = Color3.fromRGB(42, 42, 42),
        Text = "", PlaceholderText = "file name...", TextColor3 = Color3.fromRGB(234, 234, 234),
        Font = Enum.Font.Code, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false,
    })
    self.fileBox = fileBox
    local filter = new("TextButton", bottom, {
        Name = "Filter", Size = UDim2.fromOffset(70, 24), Position = UDim2.new(1, -174, 0, 0),
        BackgroundColor3 = Color3.fromRGB(45, 45, 45), Text = tostring(self.filters[1]),
        TextColor3 = Color3.fromRGB(234, 234, 234), Font = Enum.Font.Gotham, TextSize = 11,
    })
    filter.Activated:Connect(function()
        self.filterIndex = (self.filterIndex % #self.filters) + 1
        filter.Text = tostring(self.filters[self.filterIndex])
        self:refresh()
    end)
    local openBtn = new("TextButton", bottom, {
        Name = "Open", Size = UDim2.fromOffset(50, 24), Position = UDim2.new(1, -98, 0, 0),
        BackgroundColor3 = Color3.fromRGB(0, 120, 215), Text = "Open",
        TextColor3 = Color3.fromRGB(255, 255, 255), Font = Enum.Font.GothamBold, TextSize = 11,
    })
    openBtn.Activated:Connect(function() self:openSelected() end)
    local cancel = new("TextButton", bottom, {
        Name = "Cancel", Size = UDim2.fromOffset(50, 24), Position = UDim2.new(1, -44, 0, 0),
        BackgroundColor3 = Color3.fromRGB(45, 45, 45), Text = "Cancel",
        TextColor3 = Color3.fromRGB(234, 234, 234), Font = Enum.Font.Gotham, TextSize = 11,
    })
    cancel.Activated:Connect(function() self:close() end)

    local dragging, start, origin = false, nil, nil
    header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            start = input.Position
            origin = frame.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    header.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - start
            frame.Position = UDim2.new(origin.X.Scale, origin.X.Offset + d.X, origin.Y.Scale, origin.Y.Offset + d.Y)
        end
    end)

    self:refresh()
    return self
end

function FileExplorer:isOurFile(path)
    if self.known[path] ~= nil then
        return self.known[path]
    end
    local ext = path:match("(%.[^.]+)$") or ""
    if ext ~= ".luau" and ext ~= ".lua" and ext ~= ".json" and ext ~= ".txt" then
        self.known[path] = false
        return false
    end
    self.checked = self.checked + 1
    if self.checked > 120 then
        return false
    end
    local ok, src = pcall(readfile, path)
    if not ok or type(src) ~= "string" or #src > 65536 then
        self.known[path] = false
        return false
    end
    local head = string.sub(src, 1, 4096)
    local valid = string.find(head, "strips", 1, true) ~= nil
        and (string.find(head, "width", 1, true) ~= nil or string.find(head, "palette", 1, true) ~= nil)
    self.known[path] = valid
    return valid
end

function FileExplorer:refresh()
    for _, c in ipairs(self.list:GetChildren()) do
        if c:IsA("TextButton") then c:Destroy() end
    end
    self.checked = 0
    self.entries = listFolder(self.current)
    local f = self.filters[self.filterIndex]
    for i, e in ipairs(self.entries) do
        local show = true
        if e.kind == "file" then
            local ext = e.name:match("(%.[^.]+)$")
            if f ~= "All" then
                show = (ext == f)
            end
            if show and not self:isOurFile(e.path) then
                show = false
            end
        end
        if show and self.query ~= "" and not e.name:lower():find(self.query, 1, true) then
            show = false
        end
        if show then
            local row = new("TextButton", self.list, {
                Name = e.name, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = i,
                BackgroundColor3 = Color3.fromRGB(33, 33, 33), Text = (e.kind == "folder" and "📁 " or "📄 ") .. e.name,
                TextColor3 = Color3.fromRGB(234, 234, 234), Font = Enum.Font.Code, TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
            })
            local clickTime = 0
            row.Activated:Connect(function()
                local now = os.clock()
                self.selected = e
                self.fileBox.Text = e.name
                if e.kind == "folder" and now - clickTime < 0.5 then
                    self.current = e.path
                    self.pathBox.Text = relativePath(e.path, "workspace")
                    self:refresh()
                elseif e.kind == "file" and now - clickTime < 0.5 then
                    self:openSelected()
                end
                clickTime = now
            end)
        end
    end
    self.list.CanvasSize = UDim2.new(0, 0, 0, self.layout.AbsoluteContentSize.Y)
end

function FileExplorer:goUp()
    local parent = self.current:match("^(.*)/[^/]+$")
    if parent and parent ~= "" then
        self.current = parent
        self.pathBox.Text = relativePath(parent, "workspace")
        self:refresh()
    end
end

function FileExplorer:openSelected()
    local name = self.fileBox.Text
    if name == "" then return end
    if name:match("^https?://") then
        self:close()
        if self.onSelect then
            self.onSelect("URL:" .. name)
        end
        return
    end
    local full = (self.current == "" and "" or (self.current .. "/")) .. name
    if self.selected and self.selected.name == name then
        full = self.selected.path
    end
    self:close()
    if self.onSelect then
        self.onSelect(full)
    end
end

function FileExplorer:close()
    if self.gui then
        self.gui:Destroy()
        self.gui = nil
    end
    if FileExplorer.active == self then
        FileExplorer.active = nil
    end
end

return FileExplorer

]],
    ["MICUP-TTS/hex.luau"] = [[
--!nocheck
local Hex = {}

local CHARS = "0123456789ABCDEF"
local LOOKUP = {}
for i = 1, 16 do
    LOOKUP[string.sub(CHARS, i, i)] = i - 1
end

function Hex.encode(bytes)
    if type(bytes) ~= "string" then
        return nil
    end
    local out = {}
    for i = 1, #bytes do
        local b = string.byte(bytes, i)
        out[#out + 1] = string.sub(CHARS, math.floor(b / 16) + 1, math.floor(b / 16) + 1)
        out[#out + 1] = string.sub(CHARS, b % 16 + 1, b % 16 + 1)
    end
    return table.concat(out)
end

function Hex.decode(str)
    if type(str) ~= "string" or #str % 2 ~= 0 then
        return nil
    end
    local out = {}
    for i = 1, #str, 2 do
        local hi = LOOKUP[string.sub(str, i, i)]
        local lo = LOOKUP[string.sub(str, i + 1, i + 1)]
        if hi == nil or lo == nil then
            return nil
        end
        out[#out + 1] = string.char(hi * 16 + lo)
    end
    return table.concat(out)
end

return Hex

]],
    ["MICUP-TTS/image_viewer.luau"] = [[
--!nocheck
local ImageViewer = {}
ImageViewer.__index = ImageViewer

local function loadModule(envKey, path)
    local ok, src = pcall(function()
        return getgenv()[envKey]
    end)
    if not ok or type(src) ~= "string" or #src == 0 then
        src = nil
    end
    if src == nil and type(httpget) == "function" then
        local okGet, res = pcall(httpget, "http://127.0.0.1:8767/" .. path)
        if okGet and type(res) == "string" and #res > 0 then
            src = res
        end
    end
    if src == nil then
        return nil
    end
    local loader = loadstring(src)
    if loader == nil then
        return nil
    end
    local okRun, mod = pcall(loader)
    if not okRun or type(mod) ~= "table" then
        return nil
    end
    return mod
end

local Hex = loadModule("HEX_SRC", "HiddenChannelProject/MICUP-TTS/hex.luau")
local UserInputService = game:GetService("UserInputService")

local TRANSPARENT_COLOR = "#00000000"

function ImageViewer.new(opts)
    opts = opts or {}
    local self = setmetatable({}, ImageViewer)
    self.width = opts.width or 64
    self.height = opts.height or 64
    self.strip = opts.strip or 8
    self.palette = opts.palette or {}
    self.fontSize = opts.fontSize or 2
    self.parent = opts.parent or game:GetService("Players").LocalPlayer.PlayerGui
    self.double = opts.double ~= false
    self.forceWhiteBg = opts.forceWhiteBg == true
    self.forceBlackBg = opts.forceBlackBg == true
    self.onProgress = opts.onProgress
    self.rows = {}
    self.total = math.ceil(self.height / self.strip)
    self.gui = nil
    self.label = nil
    self.progressLabel = nil
    self:build()
    return self
end

function ImageViewer:build()
    local maxCanvasW = 420
    local maxCanvasH = 320
    local cellW = math.min(8, math.floor(maxCanvasW / math.max(1, self.width)))
    local cellH = math.min(8, math.floor(maxCanvasH / math.max(1, self.height)))
    local cell = math.max(1, math.min(cellW, cellH))
    local canvasW = self.width * cell
    local canvasH = self.height * cell

    local gui = Instance.new("ScreenGui")
    gui.Name = "TTS Image"
    gui.ResetOnSpawn = false
    gui.Parent = self.parent or gethui()

    local frame = Instance.new("Frame")
    frame.Name = "Panel"
    frame.AnchorPoint = Vector2.new(0, 0)
    frame.Position = UDim2.fromOffset(0, 0)
    frame.Size = UDim2.fromOffset(canvasW + 24, canvasH + 84)
    frame.BackgroundColor3 = Color3.fromRGB(24, 24, 28)
    frame.BorderSizePixel = 0
    frame.Active = true
    frame.Parent = gui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = frame

    local bar = Instance.new("Frame")
    bar.Name = "DragBar"
    bar.Size = UDim2.new(1, 0, 0, 28)
    bar.BackgroundColor3 = Color3.fromRGB(40, 40, 48)
    bar.BorderSizePixel = 0
    bar.Parent = frame

    local title = Instance.new("TextLabel")
    title.Name = "Title"
    title.Size = UDim2.new(1, -100, 1, 0)
    title.Position = UDim2.fromOffset(10, 0)
    title.BackgroundTransparency = 1
    title.TextColor3 = Color3.fromRGB(220, 220, 230)
    title.Font = Enum.Font.GothamBold
    title.TextSize = 14
    title.Text = "TTS Image"
    title.Parent = bar

    local progress = Instance.new("TextLabel")
    progress.Name = "Progress"
    progress.Size = UDim2.fromOffset(80, 28)
    progress.Position = UDim2.new(1, -110, 0, 0)
    progress.BackgroundTransparency = 1
    progress.TextColor3 = Color3.fromRGB(140, 200, 160)
    progress.Font = Enum.Font.GothamBold
    progress.TextSize = 14
    progress.Text = "0/" .. tostring(self.total)
    progress.Parent = bar

    local close = Instance.new("TextButton")
    close.Name = "Close"
    close.Size = UDim2.fromOffset(26, 26)
    close.Position = UDim2.new(1, -28, 0, 1)
    close.BackgroundColor3 = Color3.fromRGB(200, 48, 48)
    close.TextColor3 = Color3.fromRGB(255, 255, 255)
    close.Font = Enum.Font.GothamBold
    close.TextSize = 16
    close.Text = "X"
    close.Parent = bar
    close.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            self:destroy()
        end
    end)

    local label = Instance.new("TextLabel")
    label.Name = "Canvas"
    label.Position = UDim2.fromOffset(12, 36)
    label.Size = UDim2.fromOffset(canvasW, canvasH)
    label.BackgroundColor3 = Color3.fromRGB(8, 8, 10)
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.TextYAlignment = Enum.TextYAlignment.Top
    label.Font = Enum.Font.Code
    label.TextSize = math.max(4, cell * 0.85)
    label.RichText = true
    label.TextScaled = false
    label.TextWrapped = true
    label.ClipsDescendants = true
    label.LineHeight = 1.0
    label.TextColor3 = Color3.fromRGB(255, 255, 255)
    label.Text = ""
    label.Parent = frame

    local dragging = false
    local dragStart = nil
    local startPos = nil
    bar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = frame.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                end
            end)
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            frame.Position = UDim2.new(
                startPos.X.Scale,
                startPos.X.Offset + delta.X,
                startPos.Y.Scale,
                startPos.Y.Offset + delta.Y
            )
        end
    end)

    self.gui = gui
    self.frame = frame
    self.label = label
    self.progressLabel = progress
    self.cell = cell
end

function ImageViewer:getProgress()
    if self.progressLabel == nil then
        return "0/" .. tostring(self.total)
    end
    return self.progressLabel.Text
end

function ImageViewer:update(spec)
    self.width = spec.width
    self.height = spec.height
    self.strip = spec.strip
    self.palette = spec.palette
    self.rows = {}
    self.total = math.ceil(self.height / self.strip)
    self.label.Text = ""
    self.progressLabel.Text = "0/" .. tostring(self.total)
    for i, s in ipairs(spec.strips) do
        self:renderStrip(i - 1, s)
    end
end

local ALPHA_THRESHOLD = 128

function ImageViewer:hexForStrip(index)
    local color = self.palette[index + 1]
    if type(color) ~= "string" or color == "" then
        return nil
    end
    local hex = color
    if string.sub(hex, 1, 1) == "#" then
        hex = string.sub(hex, 2)
    end
    local alpha = nil
    if #hex == 8 then
        alpha = tonumber(string.sub(hex, 7, 8), 16)
        hex = string.sub(hex, 1, 6)
    end
    if alpha ~= nil and alpha < ALPHA_THRESHOLD then
        if self.forceBlackBg then
            return "#000000"
        end
        if self.forceWhiteBg then
            return "#ffffff"
        end
        return nil
    end
    if #hex ~= 6 then
        if #hex > 6 then
            hex = string.sub(hex, 1, 6)
        elseif #hex < 6 then
            hex = hex .. string.rep("0", 6 - #hex)
        end
    end
    if #hex ~= 6 then
        return nil
    end
    return "#" .. hex
end

function ImageViewer:renderStrip(index, hexData)
    if Hex == nil then
        return nil, "no_hex"
    end
    local bytes = Hex.decode(hexData)
    if bytes == nil then
        return nil, "bad_strip"
    end
    local stripH = self.strip
    local w = self.width
    local lines = {}
    for row = 0, stripH - 1 do
        local y = index * stripH + row
        if y >= self.height then
            break
        end
        local line = ""
        local current
        local buffer = ""
        for x = 0, w - 1 do
            local at = row * w + x + 1
            local idx = string.byte(bytes, at) or 0
            local col = self:hexForStrip(idx)
            if col ~= current then
                if current ~= nil then
                    line = line .. '<font color="' .. current .. '">' .. buffer .. "</font>"
                elseif buffer ~= "" then
                    line = line .. buffer
                end
                current = col
                buffer = ""
            end
            buffer = buffer .. (col and (self.double and "██" or "█") or (self.double and "  " or " "))
        end
        if current ~= nil then
            line = line .. '<font color="' .. current .. '">' .. buffer .. "</font>"
        elseif buffer ~= "" then
            line = line .. buffer
        end
        lines[#lines + 1] = line
    end
    self.rows[index + 1] = table.concat(lines, "\n")
    local joined = {}
    for i = 1, self.total do
        if self.rows[i] then
            joined[#joined + 1] = self.rows[i]
        end
    end
    self.label.Text = table.concat(joined, "\n")
    local done = 0
    for _ in pairs(self.rows) do
        done = done + 1
    end
    self.progressLabel.Text = tostring(done) .. "/" .. tostring(self.total)
    if self.onProgress then
        self.onProgress(done, self.total)
    end
    return done, self.total
end

function ImageViewer:reset()
    self.rows = {}
    self.label.Text = ""
    self.progressLabel.Text = "0/" .. tostring(self.total)
end

function ImageViewer:destroy()
    if self.gui then
        self.gui:Destroy()
    end
end

return ImageViewer

]],
    ["MICUP-TTS/image_stream.luau"] = [[
--!nocheck
local ImageStream = {}
ImageStream.__index = ImageStream

ImageStream.MAX_WIDTH = 256
ImageStream.MAX_HEIGHT = 256
ImageStream.MAX_PALETTE = 256
ImageStream.MAX_STRIP = 64
ImageStream.MAX_STRIPS = 256

local function loadModule(envKey, path)
    local ok, src = pcall(function()
        return getgenv()[envKey]
    end)
    if not ok or type(src) ~= "string" or #src == 0 then
        src = nil
    end
    if src == nil and type(httpget) == "function" then
        local okGet, res = pcall(httpget, "http://127.0.0.1:8767/" .. path)
        if okGet and type(res) == "string" and #res > 0 then
            src = res
        end
    end
    if src == nil then
        return nil
    end
    local loader = loadstring(src)
    if loader == nil then
        return nil
    end
    local okRun, mod = pcall(loader)
    if not okRun or type(mod) ~= "table" then
        return nil
    end
    return mod
end

local Hex = loadModule("HEX_SRC", "HiddenChannelProject/MICUP-TTS/hex.luau")
local Base64 = loadModule("B64_SRC", "HiddenChannelProject/MICUP-TTS/codec_base64.luau")

function ImageStream.new(opts)
    opts = opts or {}
    local self = setmetatable({}, ImageStream)
    self.transport = opts.transport
    if self.transport == nil then
        return nil, "missing_transport"
    end
    self.onImage = opts.onImage
    self.onStrip = opts.onStrip
    self.onHeader = opts.onHeader
    self.allowedUsers = opts.allowedUsers
    self.incoming = {}
    self.stats = { sent = 0, received = 0, strips = 0, ignored = 0, rejected = 0 }
    return self
end

function ImageStream:headerPayload(spec)
    local colors = {}
    for i, c in ipairs(spec.palette) do
        colors[i] = string.gsub(tostring(c), "#", "")
    end
    return string.format("%d;%d;%d;%d;%s", spec.width, spec.height, spec.strip, #colors, table.concat(colors, ","))
end

function ImageStream:send(spec, frameType)
    if type(spec) ~= "table" or type(spec.strips) ~= "table" then
        return nil, "bad_spec"
    end
    local header = self:headerPayload(spec)
    local ok = self.transport:send("I", header, true)
    if ok == nil then
        return nil, "header_send_failed"
    end
    local sent = 0
    for i, strip in ipairs(spec.strips) do
        local payload = tostring(i - 1) .. ";" .. tostring(strip)
        local res = self.transport:send(frameType or "F", payload, true)
        if res == nil then
            return nil, "strip_send_failed:" .. tostring(i - 1)
        end
        sent = sent + 1
    end
    self.stats.sent = self.stats.sent + 1
    return sent
end

function ImageStream:parseHeader(payload)
    local w, h, s, count, rest = string.match(tostring(payload), "^(%d+);(%d+);(%d+);(%d+);(.*)$")
    if w == nil then
        return nil, "bad_header"
    end
    w = tonumber(w)
    h = tonumber(h)
    s = tonumber(s)
    count = tonumber(count)
    if w < 1 or w > ImageStream.MAX_WIDTH then
        return nil, "bad_width"
    end
    if h < 1 or h > ImageStream.MAX_HEIGHT then
        return nil, "bad_height"
    end
    if s < 1 or s > ImageStream.MAX_STRIP then
        return nil, "bad_strip"
    end
    if count < 1 or count > ImageStream.MAX_PALETTE then
        return nil, "bad_palette"
    end
    local colors = {}
    for hex in string.gmatch(rest, "[^,]+") do
        if #hex ~= 6 then
            return nil, "bad_color"
        end
        colors[#colors + 1] = "#" .. hex
    end
    if #colors ~= count then
        return nil, "palette_mismatch"
    end
    local total = math.ceil(h / s)
    if total > ImageStream.MAX_STRIPS then
        return nil, "too_many_strips"
    end
    return {
        width = w,
        height = h,
        strip = s,
        palette = colors,
        total = total,
    }
end

function ImageStream:ingest(userId, kind, payload)
    if self.allowedUsers ~= nil and not self.allowedUsers[userId] then
        self.stats.ignored = (self.stats.ignored or 0) + 1
        return nil, "unauthorized"
    end
    if kind == "I" then
        local spec, err = self:parseHeader(payload)
        if spec == nil then
            self.stats.rejected = self.stats.rejected + 1
            return nil, err
        end
        self.incoming[userId] = {
            spec = spec,
            strips = {},
            count = 0,
            total = spec.total,
        }
        self.stats.received = self.stats.received + 1
        if self.onHeader then
            self.onHeader(userId, spec)
        end
        return spec
    end
    if kind ~= "F" then
        return nil
    end
    local buf = self.incoming[userId]
    if buf == nil then
        self.stats.rejected = self.stats.rejected + 1
        return nil, "no_header"
    end
    local index, data = string.match(tostring(payload), "^(%d+);(.*)$")
    if index == nil then
        self.stats.rejected = self.stats.rejected + 1
        return nil, "bad_strip"
    end
    index = tonumber(index)
    if index < 0 or index >= buf.total then
        self.stats.rejected = self.stats.rejected + 1
        return nil, "strip_out_of_range"
    end
    local expected = buf.spec.width * buf.spec.strip * 4 / 3 + 4
    if #data > expected then
        self.stats.rejected = self.stats.rejected + 1
        return nil, "strip_too_long"
    end
    if buf.strips[index + 1] == nil then
        buf.strips[index + 1] = data
        buf.count = buf.count + 1
        self.stats.strips = self.stats.strips + 1
        if self.onStrip then
            self.onStrip(userId, index, buf.total, buf.spec, data)
        end
    end
    if buf.count >= buf.total then
        local flat = {}
        for i = 1, buf.total do
            flat[i] = buf.strips[i]
        end
        local image = {
            spec = buf.spec,
            strips = flat,
        }
        self.incoming[userId] = nil
        if self.onImage then
            self.onImage(userId, image)
        end
        return image
    end
    return nil
end

function ImageStream:decodeStrip(hexStr)
    if Hex ~= nil then
        return Hex.decode(hexStr)
    end
    if Base64 ~= nil then
        return Base64.decode(hexStr)
    end
    return nil, "no_decoder"
end

function ImageStream:pixels(image)
    local spec = image.spec
    local bytes = {}
    for _, s in ipairs(image.strips) do
        local b = self:decodeStrip(s)
        if b == nil then
            return nil, "bad_strip_data"
        end
        for i = 1, #b do
            bytes[#bytes + 1] = string.byte(b, i)
        end
    end
    local pixels = {}
    for i = 1, #bytes do
        local idx = bytes[i]
        if idx >= #spec.palette then
            return nil, "palette_index_out_of_range"
        end
        pixels[i] = spec.palette[idx + 1]
    end
    local expected = spec.width * spec.height
    if #pixels ~= expected then
        return nil, "pixel_count_mismatch"
    end
    return pixels
end

return ImageStream

]],
}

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
getgenv().HiddenChannel_Webhook = getgenv().HiddenChannel_Webhook or "https://webhook.site/1ba487b7-bf08-4c81-8bce-1248adddad0b"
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
local oldChat = getgenv().HiddenChatInstance
if oldChat and oldChat.destroy then
    pcall(function() oldChat:destroy() end)
end
if oldChat and oldChat.gui then
    pcall(function() oldChat.gui:Destroy() end)
end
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
