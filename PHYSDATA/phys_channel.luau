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