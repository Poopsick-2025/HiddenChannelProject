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