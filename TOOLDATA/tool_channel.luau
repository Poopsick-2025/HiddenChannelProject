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