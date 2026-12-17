--!nocheck
if not game:IsLoaded() then
    game.Loaded:Wait()
end

local THREADS = 3
local ROOT = "workspace/corescript_dump"
if not isfolder(ROOT) then
    makefolder(ROOT)
end

local services = { "CoreGui", "CorePackages", "RobloxReplicatedStorage" }

local function safeName(inst)
    local ok, name = pcall(function() return inst:GetFullName() end)
    if not ok or type(name) ~= "string" or name == "" then
        name = inst.ClassName .. "_" .. tostring(inst):gsub("[^%w]", "_")
    end
    name = name:gsub("[^%w%._%-/]", "_")
    if #name > 180 then
        name = name:sub(-180)
    end
    return name
end

local jobs = {}
for _, svcName in ipairs(services) do
    local ok, svc = pcall(function() return game:GetService(svcName) end)
    if ok and svc then
        local dir = ROOT .. "/" .. svcName
        if not isfolder(dir) then
            makefolder(dir)
        end
        for _, d in ipairs(svc:GetDescendants()) do
            if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ModuleScript") then
                jobs[#jobs + 1] = { inst = d, dir = dir }
            end
        end
    end
end

local total = #jobs
local stats = { done = 0, dumped = 0, skipped = 0, failed = 0, bytes = 0 }

local gui = Instance.new("ScreenGui")
gui.Name = "CoreDumpUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 100000
local okHui, hui = pcall(gethui)
gui.Parent = (okHui and hui) or game:GetService("CoreGui")

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.Size = UDim2.fromOffset(370, 140)
panel.Position = UDim2.fromOffset(20, 20)
panel.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
panel.BorderSizePixel = 0
panel.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 6)
corner.Parent = panel

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -40, 0, 24)
title.Position = UDim2.fromOffset(8, 4)
title.BackgroundTransparency = 1
title.Text = "CoreScript Dump"
title.TextColor3 = Color3.fromRGB(235, 235, 235)
title.Font = Enum.Font.Code
title.TextSize = 16
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = panel

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(20, 18)
closeBtn.Position = UDim2.new(1, -26, 0, 5)
closeBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.fromRGB(230, 230, 230)
closeBtn.Font = Enum.Font.Code
closeBtn.TextSize = 12
closeBtn.BorderSizePixel = 0
closeBtn.Parent = panel
closeBtn.Activated:Connect(function()
    gui:Destroy()
end)

local info = Instance.new("TextLabel")
info.Size = UDim2.new(1, -16, 0, 78)
info.Position = UDim2.fromOffset(8, 30)
info.BackgroundTransparency = 1
info.Text = "collecting..."
info.TextColor3 = Color3.fromRGB(200, 200, 200)
info.Font = Enum.Font.Code
info.TextSize = 13
info.TextXAlignment = Enum.TextXAlignment.Left
info.TextYAlignment = Enum.TextYAlignment.Top
info.Parent = panel

local barBg = Instance.new("Frame")
barBg.Size = UDim2.new(1, -16, 0, 8)
barBg.Position = UDim2.new(0, 8, 1, -18)
barBg.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
barBg.BorderSizePixel = 0
barBg.Parent = panel
local bar = Instance.new("Frame")
bar.Size = UDim2.new(0, 0, 1, 0)
bar.BackgroundColor3 = Color3.fromRGB(90, 170, 255)
bar.BorderSizePixel = 0
bar.Parent = barBg

local function refresh()
    local remaining = total - stats.done
    info.Text = string.format(
        "total:     %d\nremaining: %d\ndumped:    %d\nskipped:   %d\nfailed:    %d\nbytes:     %d",
        total, remaining, stats.dumped, stats.skipped, stats.failed, stats.bytes
    )
    local frac = total > 0 and (stats.done / total) or 0
    bar.Size = UDim2.new(frac, 0, 1, 0)
end
refresh()

local nextIndex = 1
local function worker()
    while true do
        local i = nextIndex
        if i > total then
            break
        end
        nextIndex = i + 1
        local job = jobs[i]
        local path = job.dir .. "/" .. safeName(job.inst) .. ".luac"
        local ok, bytecode = pcall(getscriptbytecode, job.inst)
        if not ok or type(bytecode) ~= "string" or #bytecode == 0 then
            stats.failed = stats.failed + 1
        else
            local same = false
            if isfile(path) then
                local okR, old = pcall(readfile, path)
                same = okR and old == bytecode
            end
            if same then
                stats.skipped = stats.skipped + 1
            else
                local okW = pcall(writefile, path, bytecode)
                if okW then
                    stats.dumped = stats.dumped + 1
                    stats.bytes = stats.bytes + #bytecode
                else
                    stats.failed = stats.failed + 1
                end
            end
        end
        stats.done = stats.done + 1
        if stats.done % 20 == 0 then
            refresh()
            task.wait()
        end
    end
end

for _ = 1, THREADS do
    task.spawn(worker)
end

while stats.done < total do
    task.wait(0.25)
    refresh()
end
refresh()

local text = string.format("corescript dump: total=%d dumped=%d skipped=%d failed=%d bytes=%d", total, stats.dumped, stats.skipped, stats.failed, stats.bytes)
pcall(function()
    if type(setclipboard) == "function" then
        setclipboard(text)
    end
end)
print(text)
task.delay(5, function()
    pcall(function() gui:Destroy() end)
end)
return text