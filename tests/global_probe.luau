--!nocheck
if not game:IsLoaded() then
    game.Loaded:Wait()
end

local tcs = game:GetService("TextChatService")
local players = game:GetService("Players")
local lp = players.LocalPlayer
local out = {}
local events = {}

local function log(key, value)
    out[#out + 1] = tostring(key) .. " = " .. tostring(value)
end

local function clipboard(text)
    local ok = false
    pcall(function()
        if type(setclipboard) == "function" then
            setclipboard(text)
            ok = true
        end
    end)
    return ok
end

local function read(obj, prop)
    local okS, scriptable = pcall(isscriptable, obj, prop)
    if not okS then return "isscriptable_err" end
    if not scriptable then pcall(setscriptable, obj, prop, true) end
    local ok, value = pcall(gethiddenproperty, obj, prop)
    if not scriptable then pcall(setscriptable, obj, prop, false) end
    if not ok then return "err:" .. tostring(value) end
    return tostring(value)
end

log("place", game.PlaceId)
log("job", game.JobId)
log("guiService_menuOpen", game:GetService("GuiService").MenuIsOpen)

pcall(function()
    tcs.UniverseChatChannelAllocated:Connect(function(ctx)
        events[#events + 1] = "universe_allocated:" .. tostring(ctx)
    end)
end)
pcall(function()
    tcs.UniverseChatMessageReceived:Connect(function(msg)
        events[#events + 1] = "universe_message:" .. tostring(msg and msg.Text)
    end)
end)

log("context_before", select(2, pcall(function() return tcs:HasAllocatedUniverseChatContext("") end)))
log("send_universe_ok", pcall(function() return tcs:SendUniverseChatMessageAsync("hc-universe-probe", "") end))
task.wait(2)
log("context_after", select(2, pcall(function() return tcs:HasAllocatedUniverseChatContext("") end)))

local general
local channels = {}
for _, d in ipairs(tcs:GetDescendants()) do
    if d:IsA("TextChannel") then
        channels[#channels + 1] = d:GetFullName()
        if d.Name == "RBXGeneral" then general = d end
    end
end
log("channels", table.concat(channels, " ; "))
log("input_target", select(2, pcall(function() return tcs.ChatInputBarConfiguration.TargetTextChannel end)))

local win = Instance.new("TextChannelWindow")
log("window_created", win ~= nil)
log("window_target_set", select(1, pcall(sethiddenproperty, win, "Target", general)))
log("window_target_read", read(win, "Target"))
win:Destroy()

local char = lp.Character
local hrp = char and char:FindFirstChild("HumanoidRootPart")
local tool = Instance.new("Tool")
local handle = Instance.new("Part")
handle.Name = "Handle"
handle.Size = Vector3.new(1, 1, 1)
handle.Anchored = true
handle.CanCollide = false
handle.Parent = tool
tool.Parent = char
task.wait(0.2)

log("handle_RepRoot_before", read(handle, "PhysicsRepRootPart"))
log("handle_RepRoot_set", select(1, pcall(sethiddenproperty, handle, "PhysicsRepRootPart", hrp)))
log("handle_RepRoot_after", read(handle, "PhysicsRepRootPart"))
log("handle_RepRef_before", read(handle, "PhysicsRepRootRef"))
local okRef, ref = pcall(InstanceHandle.new, hrp)
log("handle_RepRef_make", okRef)
if okRef then
    log("handle_RepRef_set", select(1, pcall(sethiddenproperty, handle, "PhysicsRepRootRef", ref)))
    log("handle_RepRef_after", read(handle, "PhysicsRepRootRef"))
end
log("handle_PhysProps", read(handle, "CustomPhysicalProperties"))
log("handle_RootPriority", read(handle, "RootPriority"))
log("handle_GetPhysicsCost", select(2, pcall(handle.GetPhysicsCost, handle)))
tool:Destroy()

task.wait(1)
for i, e in ipairs(events) do
    log("event_" .. i, e)
end

local text = table.concat(out, "\n")
log("clipboard", clipboard(text))
print(text)
return text