--!nocheck
local CustomChat = {}
CustomChat.__index = CustomChat

local function loadM(envKey, path)
    local ok, src = pcall(function() return getgenv()[envKey] end)
    if not ok or type(src) ~= "string" or #src == 0 then src = nil end
    if src == nil and type(game.HttpGet) == "function" then
        local okGet, res = pcall(function() return game:HttpGet("http://127.0.0.1:8767/" .. path, false) end)
        if okGet and type(res) == "string" and #res > 0 then src = res end
    end
    if src == nil then return nil end
    local loader = loadstring(src)
    if not loader then return nil end
    local okRun, mod = pcall(loader)
    return okRun and mod or nil
end

local COLORS = {
    "#da8541", "#02b857", "#e8bac8", "#d7c59a", "#f5cd30", "#fd2943",
    "#5b9bd5", "#c678dd", "#61afef", "#98c379", "#e5c07b", "#56b6c2",
}
local function colorFor(name)
    local h = 0
    for i = 1, #name do h = (h * 31 + string.byte(name, i)) % 1000003 end
    return COLORS[(h % #COLORS) + 1]
end

local BG = Color3.fromRGB(25, 26, 29)
local SURFACE = Color3.fromRGB(38, 41, 44)
local FG = Color3.new(1, 1, 1)
local DIM = Color3.fromRGB(175, 175, 175)

local function getParent()
    local ok, h = pcall(gethui)
    if ok and h then return h end
    local ok2, cg = pcall(function() return game:GetService("CoreGui") end)
    if ok2 and cg then return cg end
    return game:GetService("Players").LocalPlayer:FindFirstChildWhichIsA("PlayerGui")
end

local function make(class, props, parent)
    local inst = Instance.new(class)
    for k, v in pairs(props or {}) do pcall(function() inst[k] = v end) end
    if parent then inst.Parent = parent end
    return inst
end

local function setFont(label, weight)
    local ok = pcall(function()
        label.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", weight or Enum.FontWeight.Medium)
    end)
    if not ok then
        pcall(function() label.Font = weight == Enum.FontWeight.Bold and Enum.Font.GothamBold or Enum.Font.Gotham end)
    end
end

local FILTER_WORDS = { "fuck", "shit", "bitch", "asshole", "cunt", "dick", "pussy", "nigga", "nigger", "бля", "хуй", "пизд", "ебат", "сука", "пидор" }
local function ireplace(text, word, repl)
    local lower = text:lower()
    local target = word:lower()
    local pos, parts = 1, {}
    while true do
        local s, e = lower:find(target, pos, true)
        if not s then break end
        parts[#parts + 1] = text:sub(pos, s - 1) .. repl
        pos = e + 1
    end
    parts[#parts + 1] = text:sub(pos)
    return table.concat(parts)
end

function CustomChat.new(opts)
    opts = opts or {}
    local self = setmetatable({}, CustomChat)
    self.ws = opts.ws
    self.anim = opts.anim
    self.channel = opts.channel or "Hidden"
    self.count = 0
    self.lists = {}
    self.tabs = {}
    self.messages = { Here = {}, Global = {}, Hidden = {} }
    local saved = getgenv()["HiddenChannel_Settings"] or {}
    self.settings = {
        compact = saved.compact ~= false,
        images = saved.images ~= false,
        syncLogs = saved.syncLogs ~= false,
        safeMode = saved.safeMode == true,
    }
    getgenv()["ttsScrollView"] = getgenv()["ttsScrollView"] or {}
    self.log = getgenv()["ttsScrollView"]
    self:buildGui()
    self:bindChannels()
    self:startFade()
    if #self.log > 0 then
        task.defer(function()
            local from = math.max(1, #self.log - 49)
            for i = from, #self.log do
                local e = self.log[i]
                if e and e.sender and e.text then
                    pcall(function() self:postMessage(e.sender, e.text, e.channel or "Here") end)
                end
            end
        end)
    end
    return self
end

function CustomChat:buildGui()
    self.gui = make("ScreenGui", { Name = "CustomChat", ResetOnSpawn = false, DisplayOrder = 20, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, getParent())
    self.root = make("CanvasGroup", { Name = "Root", Position = UDim2.fromOffset(8, 4), Size = UDim2.fromOffset(475, 336), BackgroundTransparency = 1 }, self.gui)
    self.window = make("Frame", { Name = "Window", Size = UDim2.fromScale(1, 1), BackgroundColor3 = BG, BackgroundTransparency = 0.3, BorderSizePixel = 0 }, self.root)
    make("UICorner", { CornerRadius = UDim.new(0, 10) }, self.window)

    self.header = make("Frame", { Name = "Header", Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1 }, self.window)
    make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder }, self.header)
    for i, name in ipairs({ "Here", "Global", "Hidden" }) do
        local tabFrame = make("Frame", { Name = name, LayoutOrder = i, Size = UDim2.new(1 / 3, 0, 1, 0), BackgroundTransparency = 1 }, self.header)
        local btn = make("TextButton", { Name = "Button", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, tabFrame)
        local label = make("TextLabel", { Name = "Label", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = name, TextSize = 18, TextColor3 = DIM }, tabFrame)
        setFont(label, Enum.FontWeight.Bold)
        local hl = make("Frame", { Name = "Highlight", Size = UDim2.new(1, 0, 0, 4), Position = UDim2.new(0, 0, 1, -4), BackgroundColor3 = FG, BorderSizePixel = 0, Visible = (name == self.channel) }, tabFrame)
        btn.Activated:Connect(function() self:setChannel(name) end)
        self.tabs[name] = { frame = tabFrame, label = label, highlight = hl }
    end

    self.content = make("Frame", { Name = "Content", Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 1, -85), BackgroundTransparency = 1 }, self.window)
    for _, name in ipairs({ "Here", "Global", "Hidden" }) do
        local sf = make("ScrollingFrame", {
            Name = name .. "List", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
            BorderSizePixel = 0, ScrollBarThickness = 0, ScrollingDirection = Enum.ScrollingDirection.Y,
            CanvasSize = UDim2.new(0, 0, 0, 0), ElasticBehavior = Enum.ElasticBehavior.Never,
            Visible = (name == self.channel),
        }, self.content)
        pcall(function() sf.AutomaticCanvasSize = Enum.AutomaticSize.Y end)
        make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }, sf)
        make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, sf)
        self.lists[name] = sf
    end

    self.inputBar = make("Frame", { Name = "InputBar", Position = UDim2.new(0, 0, 1, -45), Size = UDim2.new(1, 0, 0, 45), BackgroundColor3 = BG, BackgroundTransparency = 0.3, BorderSizePixel = 0 }, self.window)
    local pill = make("Frame", { Name = "Pill", Size = UDim2.new(1, -16, 0, 36), Position = UDim2.fromOffset(8, 4), BackgroundColor3 = BG, BackgroundTransparency = 0.2, BorderSizePixel = 0 }, self.inputBar)
    make("UICorner", { CornerRadius = UDim.new(0, 20) }, pill)
    make("UIStroke", { Color = Color3.fromRGB(208, 217, 251), Transparency = 0.88 }, pill)
    self.input = make("TextBox", {
        Name = "InputBox", Position = UDim2.fromOffset(22, 0), Size = UDim2.new(1, -70, 1, 0),
        BackgroundTransparency = 1, Text = "", PlaceholderText = "To chat click here or press / key",
        PlaceholderColor3 = Color3.fromRGB(178, 178, 178), TextColor3 = FG, TextSize = 18,
        TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, TextWrapped = false,
    }, pill)
    setFont(self.input, Enum.FontWeight.Medium)
    local sendBtn = make("TextButton", { Name = "Send", Size = UDim2.fromOffset(32, 32), Position = UDim2.new(1, -36, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), BackgroundTransparency = 1, Text = "" }, pill)
    make("TextLabel", { Name = "Icon", Size = UDim2.fromOffset(20, 20), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Text = "➤", TextColor3 = Color3.fromRGB(247, 247, 248), TextSize = 20 }, sendBtn)

    self.input.Focused:Connect(function()
        self._lastActivity = os.clock()
    end)
    self.input.FocusLost:Connect(function(enter)
        self._lastActivity = os.clock()
        if enter and self.input.Text ~= "" then
            local text = self.input.Text
            self.input.Text = ""
            self:send(text)
        end
    end)
    sendBtn.Activated:Connect(function()
        if self.input.Text ~= "" then
            local text = self.input.Text
            self.input.Text = ""
            self:send(text)
        end
    end)

    local gear = make("TextButton", { Name = "Gear", Size = UDim2.fromOffset(28, 28), Position = UDim2.new(1, -34, 0, 6), BackgroundTransparency = 1, Text = "⚙", TextColor3 = FG, TextSize = 20 }, self.window)
    gear.Activated:Connect(function() self:openSettings() end)

    local dragging, start, origin = false, nil, nil
    self.header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            start = input.Position
            origin = self.root.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    self.header.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - start
            self.root.Position = UDim2.new(origin.X.Scale, origin.X.Offset + d.X, origin.Y.Scale, origin.Y.Offset + d.Y)
        end
    end)
end

function CustomChat:setChannel(name)
    self.channel = name
    for tabName, tab in pairs(self.tabs) do
        tab.highlight.Visible = (tabName == name)
        tab.label.TextColor3 = (tabName == name) and FG or DIM
    end
    for listName, list in pairs(self.lists) do
        list.Visible = (listName == name)
    end
    if self.input then
        self.input.PlaceholderText = (name == "Hidden") and "Hidden message..." or "To chat click here or press / key"
    end
end

function CustomChat:filterText(text)
    if not self.settings.safeMode then return text end
    local out = tostring(text)
    for _, w in ipairs(FILTER_WORDS) do out = ireplace(out, w, string.rep("*", #w)) end
    return out
end

function CustomChat:postMessage(sender, text, tabName)
    tabName = tabName or self.channel
    local list = self.lists[tabName]
    if not list then return end
    self.count = self.count + 1
    local frame = make("Frame", { Name = tostring(sender) .. "-" .. tostring(self.count), LayoutOrder = self.count, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, list)
    make("UIPadding", { PaddingRight = UDim.new(0, 34) }, frame)
    local body = make("TextLabel", {
        Name = "BodyText", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1, RichText = true, TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left, TextSize = self.settings.compact and 16 or 18,
        TextColor3 = FG, TextStrokeTransparency = 0.5,
        Text = '<font color="' .. colorFor(sender) .. '">' .. tostring(sender) .. ':</font> ' .. self:filterText(text),
    }, frame)
    setFont(body, Enum.FontWeight.Medium)
    self.messages[tabName][#self.messages[tabName] + 1] = { sender = sender, text = text, frame = frame }
    self.log[#self.log + 1] = { sender = tostring(sender), text = tostring(text), channel = tabName, ts = os.time() }
    if #self.log > 200 then table.remove(self.log, 1) end
    list.CanvasPosition = Vector2.new(0, list.AbsoluteCanvasSize.Y + 500)
    return frame
end

function CustomChat:renderImage(name, editable, w, h)
    local list = self.lists.Hidden
    if not list or not editable then return end
    self.count = self.count + 1
    local frame = make("Frame", { Name = "Image-" .. tostring(self.count), LayoutOrder = self.count, Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1 }, list)
    local toggle = make("TextButton", { Name = "ImageToggle", Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, Text = tostring(name) .. ": [Image]", TextColor3 = Color3.fromRGB(225, 225, 235), TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left }, frame)
    setFont(toggle, Enum.FontWeight.Medium)
    local scale = math.min(180 / math.max(1, w), 180 / math.max(1, h))
    local imgH = math.max(1, h * scale)
    local img = make("ImageLabel", { Name = "Image", Size = UDim2.fromOffset(math.max(1, w * scale), imgH), Position = UDim2.fromOffset(8, 20), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Visible = false }, frame)
    pcall(function() img.ResampleMode = Enum.ResamplerMode.Pixelated end)
    pcall(function() img.ImageContent = Content.fromObject(editable) end)
    local opened = false
    toggle.Activated:Connect(function()
        opened = not opened
        img.Visible = opened
        frame.Size = UDim2.new(1, 0, 0, opened and (22 + imgH) or 18)
        toggle.Text = tostring(name) .. (opened and ": [Image -]" or ": [Image]")
    end)
end

function CustomChat:send(text)
    local name = game:GetService("Players").LocalPlayer.Name
    if self.channel == "Hidden" then
        self:postMessage(name, text, "Hidden")
        if self.ws then
            pcall(function() self.ws:send("M\0" .. name .. "\0" .. text) end)
        elseif self.anim then
            pcall(function() self.anim:sendAsync(text) end)
        end
    else
        local tcs = game:GetService("TextChatService")
        local ch = tcs and tcs:FindFirstChild("RBXGeneral")
        if ch then
            pcall(function() ch:SendAsync(text) end)
        else
            self:postMessage("System", "native channel not found", self.channel)
        end
    end
end

function CustomChat:onMessage(payload, source)
    if type(payload) ~= "string" then return end
    local sender, text
    if payload:sub(1, 2) == "1|" then
        sender, text = string.match(payload, "^1%|([^|]+)%|(.*)$")
    else
        sender, text = string.match(payload, "^([^\0]+)\0(.*)$")
    end
    if not sender then sender, text = "System", payload end
    local key = sender .. "\0" .. text
    local now = os.clock()
    self.seen = self.seen or {}
    if self.seen[key] and now - self.seen[key] < 1.5 then return end
    self.seen[key] = now
    self:postMessage(sender, text, "Hidden")
end

function CustomChat:onImageUrl(payload)
    local name, url = string.match(payload, "^([^\0]*)\0(.*)$")
    if not url then return end
    local A = cloneref(game:GetService("AssetService"))
    local ok, editable = pcall(function() return A:CreateEditableImageFromDownloadAsync(url) end)
    if ok and editable then
        local sz = editable.Size
        self:renderImage(name or "?", editable, sz.X, sz.Y)
    end
end

function CustomChat:onImage(payload)
    if not self.settings.images then return end
    local name, header, stripData = string.match(payload, "^([^\0]*)\0([^\0]*)\0(.*)$")
    if not header then return end
    local w, h, s, palN, colors = string.match(header, "^(%d+);(%d+);(%d+);(%d+);(.*)$")
    if not w then return end
    w, h = tonumber(w), tonumber(h)
    local palette = {}
    for c in string.gmatch(colors or "", "[^,]+") do palette[#palette + 1] = c end
    local Hex = loadM("HEX_SRC", "HiddenChannelProject/MICUP-TTS/hex.luau")
    local A = cloneref(game:GetService("AssetService"))
    local ok, editable = pcall(function() return A:CreateEditableImage({ Size = Vector2.new(w, h) }) end)
    if not ok or not editable then return end
    local buf = buffer.create(w * h * 4)
    local idx = 1
    for piece in string.gmatch(stripData or "", "[^|]+") do
        local hex = Hex and Hex.decode(piece)
        if hex then
            for i = 1, #hex do
                local code = string.byte(hex, i) + 1
                local col = palette[code] or "#00000000"
                buffer.writeu8(buf, idx, tonumber(col:sub(2, 3), 16) or 0); idx = idx + 1
                buffer.writeu8(buf, idx, tonumber(col:sub(4, 5), 16) or 0); idx = idx + 1
                buffer.writeu8(buf, idx, tonumber(col:sub(6, 7), 16) or 0); idx = idx + 1
                buffer.writeu8(buf, idx, tonumber(col:sub(8, 9), 16) or 255); idx = idx + 1
            end
        end
    end
    pcall(function() editable:WritePixelsBuffer(Vector2.new(0, 0), Vector2.new(w, h), buf) end)
    self:renderImage(name or "?", editable, w, h)
end

function CustomChat:bindChannels()
    if self.ws then
        self.ws:listen("M", function(text) self:onMessage(text, "ws") end)
        self.ws:listen("I", function(text) self:onImage(text) end)
        self.ws:listen("R", function(text) self:onImageUrl(text) end)
        local prevZip = self.ws.onZip
        self.ws.onZip = function(id, data)
            if tostring(id):sub(1, 4) == "img_" then
                self:onImage(tostring(id):sub(5) .. "\0" .. data)
            end
            if prevZip then pcall(prevZip, id, data) end
        end
    end
    local ok, conn = pcall(function()
        return game:GetService("TextChatService").MessageReceived:Connect(function(msg)
            if not msg or not msg.Text then return end
            local name = "System"
            pcall(function()
                if msg.TextSource then name = msg.TextSource.DisplayName or msg.TextSource.Name or name end
            end)
            local channelName = "?"
            pcall(function() channelName = msg.TextChannel and msg.TextChannel.Name or "?" end)
            if channelName == self.name or channelName == "Hidden" then return end
            local tab = channelName:lower():find("global") and "Global" or "Here"
            self:postMessage(name, msg.Text, tab)
        end)
    end)
    self._nativeConn = ok and conn or nil
end

function CustomChat:startFade()
    local RunService = game:GetService("RunService")
    self._hb = RunService.Heartbeat:Connect(function()
        local now = os.clock()
        if self._lastFade and now - self._lastFade < 0.1 then return end
        self._lastFade = now
        local ec = game:GetService("CoreGui"):FindFirstChild("ExperienceChat")
        local app = ec and ec:FindFirstChild("appLayout")
        local sv = app and app:FindFirstChild("chatWindow") and app.chatWindow:FindFirstChild("contentFrame")
        sv = sv and sv:FindFirstChild("scrollingView")
        local source = nil
        if sv then
            for _, d in ipairs(sv:GetDescendants()) do
                if d:IsA("TextLabel") and d.Text ~= "" then
                    source = d
                    break
                end
            end
        end
        local win = app and app:FindFirstChild("chatWindow")
        local winFade = win and win.BackgroundTransparency or 0.3
        local targetWindow = math.clamp((winFade - 0.3) / 0.7, 0, 1)
        local targetText = source and source.TextTransparency or 0
        local target = math.max(targetWindow, targetText)
        if self.input and self.input:IsFocused() then
            target = 0
        end
        if self._lastActivity and now - self._lastActivity < 5 then
            target = 0
        end
        if self.root then
            local cur = self.root.GroupTransparency
            pcall(function()
                self.root.GroupTransparency = cur + (target - cur) * 0.35
            end)
        end
    end)
end

function CustomChat:saveSettings()
    getgenv()["HiddenChannel_Settings"] = self.settings
end

function CustomChat:openSettings()
    if self.settingsPanel then
        self.settingsPanel:Destroy()
        self.settingsPanel = nil
        return
    end
    local panel = make("Frame", { Name = "CustomSettings", Size = UDim2.fromOffset(210, 130), Position = UDim2.new(0, 260, 0, 44), BackgroundColor3 = BG, BorderSizePixel = 1, BorderColor3 = Color3.fromRGB(60, 60, 70), ZIndex = 10 }, self.root)
    make("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)
    local title = make("TextLabel", { Size = UDim2.new(1, -30, 0, 20), Position = UDim2.fromOffset(8, 2), BackgroundTransparency = 1, Text = "Settings", TextColor3 = FG, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 11 }, panel)
    setFont(title, Enum.FontWeight.Bold)
    local close = make("TextButton", { Size = UDim2.fromOffset(20, 18), Position = UDim2.new(1, -24, 0, 3), BackgroundColor3 = SURFACE, Text = "X", TextColor3 = FG, TextSize = 11, BorderSizePixel = 0, ZIndex = 11 }, panel)
    close.Activated:Connect(function() panel:Destroy(); self.settingsPanel = nil end)
    local rows = make("Frame", { Name = "Rows", Size = UDim2.new(1, -12, 1, -28), Position = UDim2.fromOffset(6, 24), BackgroundTransparency = 1, ZIndex = 11 }, panel)
    make("UIListLayout", { Padding = UDim.new(0, 3) }, rows)
    self.settingsPanel = panel
    self.settingsRows = rows
    self:refreshSettings()
end

function CustomChat:refreshSettings()
    local rows = self.settingsRows
    if not rows then return end
    for _, c in ipairs(rows:GetChildren()) do if c:IsA("TextButton") then c:Destroy() end end
    for _, def in ipairs({ { key = "compact", label = "Compact" }, { key = "images", label = "Show Images" }, { key = "safeMode", label = "Safe Mode" } }) do
        local on = self.settings[def.key] == true
        local item = make("TextButton", { Name = def.key, Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = on and Color3.fromRGB(40, 70, 50) or SURFACE, BorderSizePixel = 0, Text = (on and "[x] " or "[ ] ") .. def.label, TextColor3 = FG, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 }, rows)
        setFont(item, Enum.FontWeight.Medium)
        make("UICorner", { CornerRadius = UDim.new(0, 5) }, item)
        item.Activated:Connect(function()
            self.settings[def.key] = not self.settings[def.key]
            self:saveSettings()
            self:refreshSettings()
        end)
    end
end

return CustomChat