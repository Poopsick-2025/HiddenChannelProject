--!nocheck
local Adapter = {}
Adapter.__index = Adapter

function Adapter.new(transport)
    local self = setmetatable({}, Adapter)
    self.transport = transport
    self.listeners = {}
    self.running = false
    self.ready = false
    self.stats = { sent = 0, received = 0 }
    return self
end

function Adapter:start()
    local ok = self.transport:start()
    self.running = ok ~= false
    self.ready = self.running
    local prev = self.transport.spy.onMessage
    self.transport.spy.onMessage = function(uid, kind, data)
        if prev then
            pcall(prev, uid, kind, data)
        end
        self.stats.received = self.stats.received + 1
        local list = self.listeners[kind]
        if list then
            for _, cb in ipairs(list) do
                pcall(cb, data)
            end
        end
    end
    return ok
end

function Adapter:stop()
    pcall(function() self.transport:stop() end)
    self.running = false
    self.ready = false
end

function Adapter:listen(kind, cb)
    self.listeners[kind] = self.listeners[kind] or {}
    self.listeners[kind][#self.listeners[kind] + 1] = cb
end

function Adapter:send(data)
    data = tostring(data)
    local kind = data:sub(1, 1)
    local payload = data:sub(3)
    local ok = self.transport:send(kind, payload, true)
    if ok then
        self.stats.sent = self.stats.sent + 1
    end
    return ok
end

function Adapter:sendZip()
    return nil, "tts_no_zip"
end

function Adapter:echo(data)
    return self:send("M" .. string.char(0) .. tostring(data))
end

return Adapter