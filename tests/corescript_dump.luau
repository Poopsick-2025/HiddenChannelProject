--!nocheck
if not game:IsLoaded() then
    game.Loaded:Wait()
end

local ROOT = "workspace/corescript_dump"
if not isfolder(ROOT) then
    makefolder(ROOT)
end

local services = { "CoreGui", "CorePackages", "RobloxReplicatedStorage" }
local counts = { seen = 0, dumped = 0, failed = 0, bytes = 0 }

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

local function save(inst, dir)
    if not (inst:IsA("Script") or inst:IsA("LocalScript") or inst:IsA("ModuleScript")) then
        return
    end
    counts.seen = counts.seen + 1
    local ok, bytecode = pcall(getscriptbytecode, inst)
    if not ok or type(bytecode) ~= "string" or #bytecode == 0 then
        counts.failed = counts.failed + 1
        return
    end
    local path = dir .. "/" .. safeName(inst) .. ".luac"
    local okW = pcall(writefile, path, bytecode)
    if okW then
        counts.dumped = counts.dumped + 1
        counts.bytes = counts.bytes + #bytecode
    else
        counts.failed = counts.failed + 1
    end
end

for _, svcName in ipairs(services) do
    local ok, svc = pcall(function() return game:GetService(svcName) end)
    if ok and svc then
        local dir = ROOT .. "/" .. svcName
        if not isfolder(dir) then
            makefolder(dir)
        end
        save(svc, dir)
        for _, d in ipairs(svc:GetDescendants()) do
            save(d, dir)
        end
    end
end

local text = string.format("corescript dump: seen=%d dumped=%d failed=%d bytes=%d", counts.seen, counts.dumped, counts.failed, counts.bytes)
pcall(function()
    if type(setclipboard) == "function" then
        setclipboard(text)
    end
end)
print(text)
return text