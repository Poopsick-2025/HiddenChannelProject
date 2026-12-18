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

pcall(function()
    game:GetService("GuiService").ErrorMessageChanged:Connect(function(str)
        print(os.clock(), '- LocalPlayer:Kick("' .. tostring(str) .. '")')
    end)
end)

log("place", game.PlaceId)
log("job", game.JobId)
log("menuOpen", game:GetService("GuiService").MenuIsOpen)

local channels = tcs:FindFirstChild("TextChannels") or tcs
local global = channels:FindFirstChild("RBXGlobal")
if not global then
    local ok, ch = pcall(function()
        local c = Instance.new("TextChannel")
        c.Name = "RBXGlobal"
        c.Parent = channels
        return c
    end)
    if ok then global = ch end
end
log("RBXGlobal", global ~= nil)

local inputCfg = tcs:FindFirstChild("ChatInputBarConfiguration")
local prevTarget = nil
if inputCfg then
    prevTarget = select(2, pcall(function() return inputCfg.TargetTextChannel end))
    if global then
        pcall(function() inputCfg.TargetTextChannel = global end)
    end
    log("inputTarget", select(2, pcall(function() return inputCfg.TargetTextChannel end)))
end

local win = Instance.new("TextChannelWindow")
log("windowTargetSet", select(1, pcall(sethiddenproperty, win, "Target", global)))

log("ctxBefore", select(2, pcall(function() return tcs:HasAllocatedUniverseChatContext("") end)))

local function hookOnce(signal, name, mapFn)
    local ok = pcall(function()
        signal:Once(function(...)
            local okMap, value = pcall(mapFn, ...)
            events[#events + 1] = name .. " => " .. tostring(okMap and value or "?")
        end)
    end)
    return ok
end

hookOnce(tcs.UniverseChatMessageReceived, "UniverseChatMessageReceived", function(m)
    return tostring(m and m.Text) .. " | channel=" .. tostring(m and m.TextChannel and m.TextChannel.Name) .. " | source=" .. tostring(m and m.TextSource and m.TextSource.Name)
end)
hookOnce(tcs.UniverseChatChannelAllocated, "UniverseChatChannelAllocated", function(ctx)
    return tostring(ctx)
end)
hookOnce(tcs.MessageReceived, "MessageReceived", function(m)
    return tostring(m and m.Text) .. " | channel=" .. tostring(m and m.TextChannel and m.TextChannel.Name) .. " | prefix=" .. tostring(m and m.PrefixText)
end)
hookOnce(tcs.SendingMessage, "SendingMessage", function(m)
    return tostring(m and m.Text) .. " | channel=" .. tostring(m and m.TextChannel and m.TextChannel.Name)
end)

log("sendUniverseOk", pcall(function() return tcs:SendUniverseChatMessageAsync("once-universe-probe", "") end))
task.wait(1)
local general = channels:FindFirstChild("RBXGeneral")
log("sendGeneralOk", general and select(1, pcall(function() return general:SendAsync("once-general-probe") end)) or false)
task.wait(4)

if inputCfg and prevTarget then
    pcall(function() inputCfg.TargetTextChannel = prevTarget end)
end
win:Destroy()

for i, e in ipairs(events) do
    log("event_" .. i, e)
end

local text = table.concat(out, "\n")
log("clipboard", clipboard(text))
print(text)
return text