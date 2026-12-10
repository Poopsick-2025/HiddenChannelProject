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
