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