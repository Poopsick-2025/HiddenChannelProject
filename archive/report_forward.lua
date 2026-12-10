-- archived: ... menu Report forward (removed from UI)
function CustomChat:forwardReport()
    local gs = game:GetService("GuiService")
    local ok = pcall(function() gs:SetMenuIsOpen(true) end)
    if not ok then
        self:postMessage("System", "cannot open menu", self.channel)
        return
    end
    task.delay(0.5, function()
        local rg = game:GetService("CoreGui"):FindFirstChild("RobloxGui")
        local tab = nil
        if rg then
            for _, d in ipairs(rg:GetDescendants()) do
                if d.Name == "ReportAbuseTab" then
                    tab = d
                    break
                end
            end
        end
        if not tab then
            return
        end
        local target = tab
        if tab:IsA("TextLabel") then
            target = tab.Parent
        end
        pcall(function() firesignal(target.Activated) end)
    end)
end

