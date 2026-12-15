--!nocheck
if not game:IsLoaded() then
    game.Loaded:Wait()
end

local tcs = game:GetService("TextChatService")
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

local function hidden(obj, prop)
    if type(gethiddenproperty) ~= "function" then
        return nil, "no_gethiddenproperty"
    end
    local ok, value = pcall(gethiddenproperty, obj, prop)
    return ok and value or nil, ok and nil or tostring(value)
end

local function sethidden(obj, prop, value)
    if type(sethiddenproperty) ~= "function" then
        return false, "no_sethiddenproperty"
    end
    local ok, err = pcall(sethiddenproperty, obj, prop, value)
    return ok, tostring(err)
end

log("place", game.PlaceId)
log("job", game.JobId)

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
pcall(function()
    tcs.TextChannelWindowAdded:Connect(function(win)
        events[#events + 1] = "window_added:" .. tostring(win and win.Name)
    end)
end)

local okCtx, ctxBefore = pcall(function()
    return tcs:HasAllocatedUniverseChatContext("")
end)
log("context_before", okCtx and tostring(ctxBefore) or tostring(ctxBefore))

local okSend, sendErr = pcall(function()
    return tcs:SendUniverseChatMessageAsync("hc-universe-probe", "")
end)
log("send_universe_ok", okSend)
log("send_universe_err", tostring(sendErr))

task.wait(3)

local okCtx2, ctxAfter = pcall(function()
    return tcs:HasAllocatedUniverseChatContext("")
end)
log("context_after", okCtx2 and tostring(ctxAfter) or tostring(ctxAfter))

local channels = {}
for _, d in ipairs(tcs:GetDescendants()) do
    if d:IsA("TextChannel") then
        channels[#channels + 1] = d:GetFullName()
    elseif d:IsA("TextChannelWindow") then
        local target = hidden(d, "Target")
        log("existing_window", d:GetFullName() .. " target=" .. tostring(target))
    end
end
log("channels", table.concat(channels, " ; "))

local inputConfig = tcs:FindFirstChild("ChatInputBarConfiguration")
if inputConfig then
    local okT, target = pcall(function()
        return inputConfig.TargetTextChannel
    end)
    log("input_target", okT and tostring(target) or tostring(target))
end

local general = nil
for _, d in ipairs(tcs:GetDescendants()) do
    if d:IsA("TextChannel") and d.Name == "RBXGeneral" then
        general = d
        break
    end
end

local win = Instance.new("TextChannelWindow")
log("window_created", win ~= nil)
local okSet, setErr = sethidden(win, "Target", general)
log("window_target_set", okSet)
log("window_target_err", setErr)
local targetRead = hidden(win, "Target")
log("window_target_read", tostring(targetRead))
win:Destroy()

task.wait(2)

for i, e in ipairs(events) do
    log("event_" .. i, e)
end

local text = table.concat(out, "\n")
log("clipboard", clipboard(text))
print(text)
return text