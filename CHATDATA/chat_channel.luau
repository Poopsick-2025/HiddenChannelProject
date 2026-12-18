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