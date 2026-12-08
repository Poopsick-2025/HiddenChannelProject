--!nocheck
local ChatBridge = {}
ChatBridge.__index = ChatBridge

local function svc(name)
    local ok, s = pcall(function()
        return game:GetService(name)
    end)
    return ok and s or nil
end

local function try(fn, ...)
    local ok, a, b = pcall(fn, ...)
    if ok then
        return a, b
    end
    return nil, tostring(a)
end

function ChatBridge.probe()
    local r = {}
    local TCS = svc("TextChatService")
    r.textChatService = TCS ~= nil
    if not TCS then
        return r
    end
    r.chatVersion = try(function() return tostring(TCS.ChatVersion) end)
    r.inputBarConfig = TCS:FindFirstChild("ChatInputBarConfiguration") ~= nil
    r.chatWindowConfig = TCS:FindFirstChild("ChatWindowConfiguration") ~= nil
    r.channelTabsConfig = TCS:FindFirstChild("ChannelTabsConfiguration") ~= nil
    local ch = Instance.new("TextChannel")
    r.textChannelCreatable = ch ~= nil
    r.hasSendInternal = ch and try(function() return typeof(ch.SendInternalAsync) end)
    r.hasDisplaySystem = ch and try(function() return typeof(ch.DisplaySystemMessage) end)
    r.hasMessageReceived = ch and try(function() return typeof(ch.MessageReceived) end)
    local win = Instance.new("TextChannelWindow")
    r.textChannelWindowCreatable = win ~= nil
    r.windowHasTarget = win and try(function() return typeof(win.Target) end)
    if win then
        win:Destroy()
    end
    ch:Destroy()
    return r
end

function ChatBridge.new(opts)
    opts = opts or {}
    local self = setmetatable({}, ChatBridge)
    self.transport = opts.transport
    self.onSelect = opts.onFileSelected
    self.name = opts.name or "Hidden"
    self.TCS = svc("TextChatService")
    self.channel = nil
    self.inputConfig = nil
    self.prevTarget = nil
    self.window = nil
    self.ready = false
    self.log = getgenv()["ttsScrollView"] or {}
    getgenv()["ttsScrollView"] = self.log
    if not self.TCS then
        return nil, "no_textchat"
    end
    self.inputConfig = self.TCS:FindFirstChild("ChatInputBarConfiguration")
    local ok, err = self:setup()
    if not ok then
        return nil, err
    end
    return self
end

function ChatBridge:setup()
    local existing = self.TCS:FindFirstChild(self.name)
    if existing and existing:IsA("TextChannel") then
        self.channel = existing
    else
        local ch = Instance.new("TextChannel")
        if not ch then
            return nil, "cannot_create_channel"
        end
        ch.Name = self.name
        ch.Parent = self.TCS
        self.channel = ch
    end
    self.ready = true
    self:syncLogs()
    self:interceptInput()
    return true
end

function ChatBridge:syncLogs()
    local log = self.log
    local function record(msg)
        if not msg or not msg.Text then
            return
        end
        local channelName = "?"
        pcall(function()
            channelName = msg.TextChannel and msg.TextChannel.Name or "?"
        end)
        local prefix = msg.PrefixText or ""
        log[#log + 1] = {
            sender = prefix ~= "" and prefix or "System",
            text = msg.Text,
            channel = channelName,
            ts = os.time(),
            kind = "native",
        }
        if #log > 200 then
            table.remove(log, 1)
        end
    end
    local ok, conn = pcall(function()
        return self.TCS.MessageReceived:Connect(record)
    end)
    self.logConn = ok and conn or nil
    local ok2, conn2 = pcall(function()
        return self.channel.MessageReceived:Connect(record)
    end)
    self.channelLogConn = ok2 and conn2 or nil
end

function ChatBridge:interceptInput()
    if not self.inputConfig then
        return
    end
    local prev = nil
    pcall(function()
        prev = self.inputConfig.OnIncomingMessage
    end)
    local function handler(msg)
        if not msg then
            return nil
        end
        local mine = false
        pcall(function()
            mine = msg.TextChannel == self.channel
        end)
        if mine then
            local text = msg.Text or ""
            if text ~= "" and self.transport then
                pcall(function()
                    self.transport:send("M\0" .. text)
                end)
            end
            pcall(function()
                self.channel:SendInternalAsync(text)
            end)
            return nil
        end
        if prev then
            return prev(msg)
        end
        return nil
    end
    pcall(function()
        self.inputConfig.OnIncomingMessage = handler
    end)
end

function ChatBridge:setActive(active)
    if not self.inputConfig then
        return
    end
    if active then
        if self.prevTarget == nil then
            pcall(function()
                self.prevTarget = self.inputConfig.TargetTextChannel
            end)
        end
        pcall(function()
            self.inputConfig.TargetTextChannel = self.channel
        end)
    else
        pcall(function()
            self.inputConfig.TargetTextChannel = self.prevTarget
        end)
        self.prevTarget = nil
    end
end

function ChatBridge:display(sender, text)
    if not self.channel then
        return nil
    end
    local line = tostring(sender) .. ": " .. tostring(text)
    local msg = try(function()
        return self.channel:SendInternalAsync(line)
    end)
    return msg ~= nil, msg
end

function ChatBridge:attachWindow(parent, size)
    if not parent then
        return nil
    end
    local win = Instance.new("TextChannelWindow")
    if not win then
        return nil
    end
    win.Name = "HiddenWindow"
    win.Size = size or UDim2.new(1, 0, 1, 0)
    win.BackgroundTransparency = 1
    pcall(function()
        win.Target = self.channel
    end)
    win.Parent = parent
    self.window = win
    return win
end

function ChatBridge:destroy()
    if self.logConn then
        pcall(function() self.logConn:Disconnect() end)
    end
    if self.channelLogConn then
        pcall(function() self.channelLogConn:Disconnect() end)
    end
    self:setActive(false)
    if self.window then
        pcall(function() self.window:Destroy() end)
    end
end

return ChatBridge
