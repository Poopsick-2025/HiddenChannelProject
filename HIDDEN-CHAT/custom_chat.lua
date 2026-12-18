--!nocheck
local CustomChat = {}
CustomChat.__index = CustomChat

local Services = setmetatable({}, {
    __index = function(self, name)
        local ok, svc = pcall(function()
            return cloneref(game:GetService(name))
        end)
        if ok then
            rawset(self, name, svc)
            return svc
        end
        error("Invalid Service: " .. tostring(name))
    end,
})

local function loadM(envKey, path)
    local ok, src = pcall(function() return getgenv()[envKey] end)
    if not ok or type(src) ~= "string" or #src == 0 then src = nil end
    if src == nil and type(game.HttpGet) == "function" then
        local okGet, res = pcall(function() return game:HttpGet("http://127.0.0.1:8767/" .. path, true) end)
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
    local ok2, cg = pcall(function() return Services.CoreGui end)
    if ok2 and cg then return cg end
    return Services.Players.LocalPlayer:FindFirstChildWhichIsA("PlayerGui")
end

local function make(class, props, parent)
    local inst = Instance.new(class)
    for k, v in pairs(props or {}) do pcall(function() inst[k] = v end) end
    if parent then inst.Parent = parent end
    return inst
end

local function cleanText(s)
    s = tostring(s)
    local ok, len = pcall(utf8.len, s)
    if ok and len then
        return s
    end
    local res = {}
    local i = 1
    while i <= #s do
        local b = string.byte(s, i)
        local seq = 1
        if b >= 0xF0 then
            seq = 4
        elseif b >= 0xE0 then
            seq = 3
        elseif b >= 0xC0 then
            seq = 2
        end
        local chunkOk = true
        if seq > 1 then
            if i + seq - 1 > #s then
                chunkOk = false
            else
                chunkOk = pcall(utf8.codepoint, s, i, i + seq - 1)
            end
        elseif b >= 0x80 then
            chunkOk = false
        end
        if chunkOk then
            res[#res + 1] = s:sub(i, i + seq - 1)
            i = i + seq
        else
            res[#res + 1] = "?"
            i = i + 1
        end
    end
    return table.concat(res)
end

local function setFont(label, weight)
    local ok = pcall(function()
        label.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", weight or Enum.FontWeight.Medium)
    end)
    if not ok then
        pcall(function() label.Font = weight == Enum.FontWeight.Bold and Enum.Font.GothamBold or Enum.Font.Gotham end)
    end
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
    self.version = "v7"
    self._recentSent = {}
    local saved = getgenv()["HiddenChannel_Settings"] or {}
    self.settings = {
        compact = saved.compact ~= false,
        images = saved.images ~= false,
        syncLogs = saved.syncLogs ~= false,
        encode = saved.encode ~= false,

    }
    local stored = getgenv()["HiddenChannel_Log"]
    if type(stored) ~= "table" or stored.placeId ~= game.PlaceId or stored.jobId ~= game.JobId then
        stored = { placeId = game.PlaceId, jobId = game.JobId, entries = {} }
        getgenv()["HiddenChannel_Log"] = stored
    end
    self.logStore = stored
    self.log = stored.entries
    getgenv()["ttsScrollView"] = self.log
    local adv = getgenv()["HiddenChannelSettings"]
    if type(adv) == "table" then
        if adv.Prefix then self.settings.prefix = adv.Prefix end
        if adv.Webhook then getgenv().HiddenChannel_Webhook = adv.Webhook end
        if adv.WebSocket then getgenv()["HiddenChannel_WS"] = adv.WebSocket end
    end
    self.settings.prefix = self.settings.prefix or "/"
    self:buildGui()
    self:ensureGlobalChannel()
    self:restoreLog()
    self:applyMenuHide()
    self:bindChannels()
    self:hookTopbarChat()
    self:startFade()

    return self
end

function CustomChat:buildGui()
    self.gui = make("ScreenGui", { Name = "HiddenChat", ResetOnSpawn = false, DisplayOrder = 20, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, getParent())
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
    local attach = make("TextButton", { Name = "Attach", Size = UDim2.fromOffset(22, 36), Position = UDim2.fromOffset(0, 0), BackgroundTransparency = 1, Text = "📎", TextColor3 = FG, TextSize = 14 }, pill)
    attach.Activated:Connect(function() self:openFileExplorer() end)
    self._attachBtn = attach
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

    pcall(function()
        Services.ContextActionService:BindActionAtPriority("HiddenChatSlash", function(_, state, input)
            if self.gui and self.gui.Enabled and input.KeyCode == Enum.KeyCode.Slash then
                if self.input and not self.input:IsFocused() then
                    pcall(function() self.input:CaptureFocus() end)
                end
                return Enum.ContextActionResult.Sink
            end
            return Enum.ContextActionResult.Pass
        end, false, 3000, Enum.KeyCode.Slash)
    end)
    self.commands = make("ScrollingFrame", {
        Name = "Commands", Position = UDim2.new(0, 8, 1, -140), Size = UDim2.new(1, -16, 0, 90),
        BackgroundColor3 = SURFACE, BackgroundTransparency = 0.05, BorderSizePixel = 0,
        ScrollBarThickness = 0, CanvasSize = UDim2.new(), Visible = false, ZIndex = 5,
        ScrollingDirection = Enum.ScrollingDirection.Y,
    }, self.window)
    pcall(function() self.commands.AutomaticCanvasSize = Enum.AutomaticSize.Y end)
    make("UICorner", { CornerRadius = UDim.new(0, 8) }, self.commands)
    make("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, self.commands)
    make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, self.commands)
    self.input:GetPropertyChangedSignal("Text"):Connect(function()
        self:updateCommands(self.input.Text)
    end)

    local gear = make("TextButton", { Name = "Gear", Size = UDim2.fromOffset(28, 28), Position = UDim2.new(1, -34, 0, 6), BackgroundTransparency = 1, Text = "⚙", TextColor3 = FG, TextSize = 20 }, self.window)
    local Assets = loadM("UI_ASSETS_SRC", "HiddenChannelProject/CORE/ui_assets.lua")
    self.icons = {}
    if Assets then
        for _, iconName in ipairs({ "send", "attach", "settings" }) do
            pcall(function() self.icons[iconName] = Assets.icon(iconName) end)
        end
    end
    local function applyIcon(button, iconName, glyph)
        if not button then return end
        if self.icons[iconName] then
            button.Text = ""
            make("ImageLabel", {
                Name = "IconImage", Size = UDim2.fromOffset(18, 18),
                Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5),
                BackgroundTransparency = 1, Image = self.icons[iconName],
            }, button)
        else
            button.Text = glyph
        end
    end
    applyIcon(gear, "settings", "⚙")

    self._gearBtn = gear

    applyIcon(attach, "attach", "📎")
    if self.icons.send then
        local sendLabel = sendBtn:FindFirstChild("Icon")
        if sendLabel then sendLabel.Text = "" end
        make("ImageLabel", { Name = "IconImage", Size = UDim2.fromOffset(18, 18), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Image = self.icons.send }, sendBtn)
    end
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

local OWN_COMMANDS = {
    { alias = "/w", desc = "hidden whisper <player> <message>" },
    { alias = "/whisper", desc = "hidden whisper <player> <message>" },
    { alias = "/who", desc = "players in this server" },
    { alias = "/clear", desc = "clear current tab" },
    { alias = "/help", desc = "list commands" },
    { alias = "/image", desc = "preview image from URL or spec path" },
}

function CustomChat:collectCommands()
    local list = {}
    local seen = {}
    local tcs = Services.TextChatService
    for _, d in ipairs(tcs:GetDescendants()) do
        if d:IsA("TextChatCommand") then
            for _, prop in ipairs({ "PrimaryAlias", "SecondaryAlias" }) do
                local ok, alias = pcall(function() return d[prop] end)
                if ok and type(alias) == "string" and alias:sub(1, 1) == "/" and not seen[alias] then
                    seen[alias] = true
                    list[#list + 1] = { alias = alias, desc = "native" }
                end
            end
        end
    end
    if self.channel == "Hidden" then
        for _, cmd in ipairs(OWN_COMMANDS) do
            if not seen[cmd.alias] then
                seen[cmd.alias] = true
                list[#list + 1] = cmd
            end
        end
    end
    table.sort(list, function(a, b) return a.alias < b.alias end)
    return list
end

function CustomChat:updateCommands(text)
    if not self.commands then return end
    if type(text) ~= "string" or text:sub(1, 1) ~= "/" then
        self.commands.Visible = false
        return
    end
    local query = text:lower()
    for _, c in ipairs(self.commands:GetChildren()) do
        if c:IsA("TextButton") then c:Destroy() end
    end
    local n = 0
    for _, cmd in ipairs(self:collectCommands()) do
        if query == "/" or cmd.alias:lower():sub(1, #query) == query then
            n = n + 1
            local item = make("TextButton", {
                Name = cmd.alias, Size = UDim2.new(1, 0, 0, 22), BackgroundColor3 = SURFACE,
                BorderSizePixel = 0, Text = cmd.alias .. "  " .. cmd.desc, TextColor3 = FG,
                TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 6,
                LayoutOrder = n,
            }, self.commands)
            setFont(item, Enum.FontWeight.Medium)
            item.Activated:Connect(function()
                self.input.Text = cmd.alias .. " "
                self.commands.Visible = false
                pcall(function() self.input:CaptureFocus() end)
            end)
            if n >= 8 then break end
        end
    end
    self.commands.Visible = n > 0
end

function CustomChat:findNativeChannel()
    local tcs = Services.TextChatService
    for _, d in ipairs(tcs:GetDescendants()) do
        if d:IsA("TextChannel") and d.Name == "RBXGeneral" then
            return d
        end
    end
    return nil
end

function CustomChat:restoreLog()
    local lastKey = nil
    for _, e in ipairs(self.log) do
        if e.channel ~= "Hidden" and e.sender and e.text then
            local key = tostring(e.channel) .. "|" .. tostring(e.sender) .. "|" .. tostring(e.text)
            if key ~= lastKey then
                pcall(function() self:postMessage(e.sender, e.text, e.channel or "Here") end)
                lastKey = key
            end
        end
    end
end

function CustomChat:clearTab(tabName)
    tabName = tabName or self.channel
    local list = self.lists[tabName]
    if not list then return end
    for _, c in ipairs(list:GetChildren()) do
        if c:IsA("Frame") then c:Destroy() end
    end
    self.messages[tabName] = {}
    local log = getgenv()["ttsScrollView"] or {}
    for i = #log, 1, -1 do
        if log[i].channel == tabName then
            table.remove(log, i)
        end
    end
end

function CustomChat:ensureGlobalChannel()
    local tcs = Services.TextChatService
    local channels = tcs:FindFirstChild("TextChannels") or tcs
    local global = channels:FindFirstChild("RBXGlobal")
    if not global then
        local ok, ch = pcall(function()
            local c = Instance.new("TextChannel")
            c.Name = "RBXGlobal"
            c.Parent = channels
            return c
        end)
        global = ok and ch or nil
    end
    self._globalChannel = global
    self._generalChannel = channels:FindFirstChild("RBXGeneral")
    return global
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
    local tcs = Services.TextChatService
    local inputCfg = tcs:FindFirstChild("ChatInputBarConfiguration")
    if inputCfg then
        if name == "Global" and self._globalChannel then
            pcall(function() inputCfg.TargetTextChannel = self._globalChannel end)
        elseif self._generalChannel then
            pcall(function() inputCfg.TargetTextChannel = self._generalChannel end)
        end
    end
    if self._attachBtn then
        self._attachBtn.Visible = (name == "Hidden")
    end
    if self._gearBtn then
        self._gearBtn.Visible = (name == "Hidden")
    end
    if self._menuBtn then
        self._menuBtn.Visible = (name ~= "Hidden")
    end
    if self.menuDrop then
        self.menuDrop.Visible = false
    end
end


function CustomChat:startWhisper(name)
    if not self.input then return end
    local lp = Services.Players.LocalPlayer
    local label = tostring(name)
    if label == "System" or label == lp.Name or label == lp.DisplayName then
        self:postMessage("System", "cannot whisper to " .. label, self.channel)
        return
    end
    if not self:findPlayer(label) then
        self:postMessage("System", "player not found: " .. label, self.channel)
        return
    end
    self.input.Text = "[to " .. label .. "]: "
    pcall(function() self.input:CaptureFocus() end)
end

function CustomChat:postMessage(sender, text, tabName, tag)
    self._lastActivity = os.clock()
    tabName = tabName or self.channel
    local list = self.lists[tabName]
    if not list then return end
    self.count = self.count + 1
    local frame = make("TextButton", { Name = tostring(sender) .. "-" .. tostring(self.count), LayoutOrder = self.count, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, list)
    local lp = Services.Players.LocalPlayer
    if tostring(sender) ~= "System" and tostring(sender) ~= lp.Name and self:findPlayer(tostring(sender)) then
        frame.Activated:Connect(function()
            self:startWhisper(tostring(sender))
        end)
    end
    make("UIPadding", { PaddingRight = UDim.new(0, 34) }, frame)
    local body = make("TextLabel", {
        Name = "BodyText", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1, RichText = true, TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left, TextSize = self.settings.compact and 16 or 18,
        TextColor3 = FG, TextStrokeTransparency = 0.5,
        Text = (tag and ('<font color="#8a8f98">[' .. tostring(tag) .. ']</font> ') or '') .. '<font color="' .. colorFor(sender) .. '">' .. tostring(sender) .. ':</font> ' .. tostring(text),
    }, frame)
    setFont(body, Enum.FontWeight.Medium)
    self.messages[tabName][#self.messages[tabName] + 1] = { sender = sender, text = text, frame = frame }
    self.log[#self.log + 1] = { sender = cleanText(sender), text = cleanText(text), channel = tabName, ts = os.time() }
    if #self.log > 200 then table.remove(self.log, 1) end
    list.CanvasPosition = Vector2.new(0, list.AbsoluteCanvasSize.Y + 500)
    return frame
end

function CustomChat:renderImage(name, editable, w, h, tag)
    local list = self.lists.Hidden
    if not list or not editable then return end
    self.count = self.count + 1
    local frame = make("Frame", { Name = "Image-" .. tostring(self.count), LayoutOrder = self.count, Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1 }, list)
    local tagHtml = tag and ('<font color="#8a8f98">[' .. tostring(tag) .. ']</font> ') or ""
    local function label(open)
        return tagHtml .. '<font color="' .. colorFor(tostring(name)) .. '">' .. tostring(name) .. ':</font> ' .. (open and "[Image -]" or "[Image]")
    end
    local toggle = make("TextButton", { Name = "ImageToggle", Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, RichText = true, Text = label(false), TextColor3 = FG, TextSize = self.settings.compact and 16 or 18, TextStrokeTransparency = 0.5, TextXAlignment = Enum.TextXAlignment.Left }, frame)
    setFont(toggle, Enum.FontWeight.Medium)
    local scale = math.min(180 / math.max(1, w), 180 / math.max(1, h))
    local imgH = math.max(1, h * scale)
    local img = make("ImageLabel", { Name = "Image", Size = UDim2.fromOffset(math.max(1, w * scale), imgH), Position = UDim2.fromOffset(8, 20), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Visible = false }, frame)
    pcall(function() img.ResampleMode = Enum.ResamplerMode.Pixelated end)
    pcall(function() img.ImageContent = Content.fromObject(editable) end)
    local openBtn = make("TextButton", { Name = "OpenPreview", Size = img.Size, Position = img.Position, BackgroundTransparency = 1, Text = "", Visible = false }, frame)
    openBtn.Activated:Connect(function()
        self:openPreviewWindow(tostring(name), editable, w, h)
    end)
    local opened = false
    toggle.Activated:Connect(function()
        opened = not opened
        img.Visible = opened
        openBtn.Visible = opened
        frame.Size = UDim2.new(1, 0, 0, opened and (22 + imgH) or 18)
        toggle.Text = label(opened)
    end)
end

function CustomChat:openPreviewWindow(name, editable, w, h)
    if self.preview then
        pcall(function() self.preview:Destroy() end)
        self.preview = nil
    end
    local win = make("Frame", {
        Name = "ImagePreview", Size = UDim2.fromOffset(420, 480),
        Position = UDim2.new(0.5, -210, 0.5, -240),
        BackgroundColor3 = BG, BorderSizePixel = 1, BorderColor3 = Color3.fromRGB(60, 60, 70),
        ZIndex = 30,
    }, self.gui)
    make("UICorner", { CornerRadius = UDim.new(0, 8) }, win)
    local title = make("TextLabel", { Size = UDim2.new(1, -80, 0, 24), Position = UDim2.fromOffset(10, 2), BackgroundTransparency = 1, Text = "Preview " .. tostring(w) .. "x" .. tostring(h), TextColor3 = FG, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 31 }, win)
    setFont(title, Enum.FontWeight.Bold)
    local close = make("TextButton", { Size = UDim2.fromOffset(22, 20), Position = UDim2.new(1, -28, 0, 4), BackgroundColor3 = Color3.fromRGB(200, 48, 48), Text = "X", TextColor3 = FG, TextSize = 12, BorderSizePixel = 0, ZIndex = 31 }, win)
    close.Activated:Connect(function() win:Destroy(); self.preview = nil end)
    local view = make("Frame", { Name = "View", Size = UDim2.new(1, -20, 1, -90), Position = UDim2.fromOffset(10, 30), BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 31 }, win)
    local img = make("ImageLabel", { Name = "Big", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, ZIndex = 31 }, view)
    pcall(function() img.ResampleMode = Enum.ResamplerMode.Pixelated end)
    pcall(function() img.ImageContent = Content.fromObject(editable) end)
    local status = make("TextLabel", { Size = UDim2.new(1, -20, 0, 16), Position = UDim2.new(0, 10, 1, -52), BackgroundTransparency = 1, Text = "", TextColor3 = DIM, TextSize = 11, ZIndex = 31 }, win)
    local copy = make("TextButton", { Size = UDim2.fromOffset(90, 24), Position = UDim2.new(0, 10, 1, -34), BackgroundColor3 = Color3.fromRGB(0, 120, 215), Text = "Copy Raw", TextColor3 = FG, TextSize = 12, BorderSizePixel = 0, ZIndex = 31 }, win)
    copy.Activated:Connect(function()
        local sz = editable.Size
        local buf = editable:ReadPixelsBuffer(Vector2.new(0, 0), sz)
        local raw
        local ok = pcall(function() raw = buffer.tostring(buf) end)
        if not ok or not raw then
            local parts = {}
            for i = 0, buffer.len(buf) - 1 do parts[#parts + 1] = string.char(buffer.readu8(buf, i)) end
            raw = table.concat(parts)
        end
        local hasClipboard = type(setclipboard) == "function"
        if hasClipboard then
            pcall(setclipboard, raw)
            status.Text = "Copied " .. #raw .. " bytes"
        else
            print(raw)
            status.Text = "Printed " .. #raw .. " bytes to console"
        end
    end)
    local smooth = make("TextButton", { Size = UDim2.fromOffset(90, 24), Position = UDim2.new(0, 106, 1, -34), BackgroundColor3 = SURFACE, Text = "Smooth", TextColor3 = FG, TextSize = 12, BorderSizePixel = 0, ZIndex = 31 }, win)
    smooth.Activated:Connect(function()
        local pixel = img.ResampleMode == Enum.ResamplerMode.Pixelated
        pcall(function() img.ResampleMode = pixel and Enum.ResamplerMode.Default or Enum.ResamplerMode.Pixelated end)
        smooth.Text = pixel and "Pixelate" or "Smooth"
    end)
    local zoom = 1
    local pan = Vector2.new(0, 0)
    local zoomBtn
    local function applyZoom()
        pcall(function()
            img.AnchorPoint = Vector2.new(0.5, 0.5)
            img.Size = UDim2.fromScale(zoom, zoom)
            img.Position = UDim2.new(0.5, pan.X, 0.5, pan.Y)
        end)
        if zoomBtn then
            local shown = math.floor(zoom * 100 + 0.5) / 100
            zoomBtn.Text = "Zoom " .. string.format("%.2g", shown) .. "x"
        end
    end
    zoomBtn = make("TextButton", { Size = UDim2.fromOffset(70, 24), Position = UDim2.new(0, 202, 1, -34), BackgroundColor3 = SURFACE, Text = "Zoom 1x", TextColor3 = FG, TextSize = 12, BorderSizePixel = 0, ZIndex = 31 }, win)
    local zoomSteps = { 0.1, 0.25, 0.5, 1, 2, 4, 8 }
    zoomBtn.Activated:Connect(function()
        local nextZoom = 0.1
        for i, step in ipairs(zoomSteps) do
            if step > zoom + 0.001 then
                nextZoom = step
                break
            end
        end
        zoom = nextZoom
        pan = Vector2.new(0, 0)
        applyZoom()
    end)
    local draggingImg, dragStart, panStart = false, nil, nil
    view.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            draggingImg = true
            dragStart = input.Position
            panStart = pan
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then draggingImg = false end
            end)
        end
    end)
    view.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseWheel then
            zoom = math.clamp(zoom + input.Position.Z * 0.1, 0.1, 8)
            applyZoom()
        elseif draggingImg and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - dragStart
            pan = panStart + Vector2.new(d.X, d.Y)
            applyZoom()
        end
    end)
    local cas = Services.ContextActionService
    local uis = Services.UserInputService
    pcall(function()
        cas:BindActionAtPriority("HiddenChatPreviewSink", function(_, state, input)
            if not win.Parent then
                return Enum.ContextActionResult.Pass
            end
            local mouse = uis:GetMouseLocation()
            local pos = view.AbsolutePosition
            local size = view.AbsoluteSize
            if mouse.X < pos.X or mouse.X > pos.X + size.X or mouse.Y < pos.Y or mouse.Y > pos.Y + size.Y then
                return Enum.ContextActionResult.Pass
            end
            if input.UserInputType == Enum.UserInputType.MouseWheel then
                zoom = math.clamp(zoom + input.Position.Z * 0.1, 0.1, 8)
                applyZoom()
                return Enum.ContextActionResult.Sink
            end
            return Enum.ContextActionResult.Pass
        end, false, 3000, Enum.UserInputType.MouseWheel)
    end)
    pcall(function()
        view.TouchPinch:Connect(function(touchPositions, scale, velocity, state)
            if state == Enum.UserInputState.Change then
                zoom = math.clamp(zoom * scale, 0.1, 8)
                applyZoom()
            end
        end)
    end)
    local dragging, start, origin = false, nil, nil
    title.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            start = input.Position
            origin = win.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    title.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - start
            win.Position = UDim2.new(origin.X.Scale, origin.X.Offset + d.X, origin.Y.Scale, origin.Y.Offset + d.Y)
        end
    end)
    self.preview = win
end

function CustomChat:findPlayer(name)
    for _, p in ipairs(Services.Players:GetPlayers()) do
        if p.Name:lower() == tostring(name):lower() or p.DisplayName:lower() == tostring(name):lower() then
            return p
        end
    end
    return nil
end

function CustomChat:sendNativeWhisper(targetName, msg)
    local target = self:findPlayer(targetName)
    if not target then
        self:postMessage("System", "player not found: " .. tostring(targetName), self.channel)
        return nil
    end
    if target == Services.Players.LocalPlayer then
        self:postMessage("System", "cannot whisper to yourself", self.channel)
        return nil
    end
    local ok2, err = pcall(function() return Services.Players:WhisperChat(msg, target) end)
    if not ok2 then
        self:postMessage("System", "whisper send: " .. tostring(err), self.channel)
        return nil
    end
    self:postMessage("you", "→ " .. target.Name .. ": " .. msg, self.channel)
    return true
end

function CustomChat:sendAnimChunks(text)
    if not self.anim then
        return
    end
    text = tostring(text)
    if #text > 500 then
        text = text:sub(1, 500)
    end
    local size = 100
    local total = math.max(1, math.ceil(#text / size))
    task.spawn(function()
        for i = 1, total do
            local part = text:sub((i - 1) * size + 1, i * size)
            pcall(function()
                self.anim:sendAsync(string.format("C%d/%d|%s", i, total, part))
            end)
            task.wait(0.3)
        end
    end)
end

function CustomChat:send(text)
    local name = Services.Players.LocalPlayer.Name
    self._lastActivity = os.clock()
    if text == "/show" then
        if self.gui then self.gui.Enabled = true end
        return
    end
    local to, private = text:match("^%[to ([^%]]+)%]:%s*(.*)$")
    if to and private ~= "" then
        if self.channel == "Hidden" then
            self:postMessage("you", "→ " .. to .. ": " .. private, "Hidden")
            if self.ws then
                local me = Services.Players.LocalPlayer.Name
                pcall(function() self.ws:send("W" .. string.char(0) .. to .. string.char(0) .. me .. string.char(0) .. private) end)
            end
        else
            self:sendNativeWhisper(to, private)
        end
        return
    end
    local prefix = self.settings.prefix or "/"
    if text:sub(1, #prefix) == prefix then
        local body = text:sub(#prefix + 1)
        local cmd, rest = body:match("^(%S+)%s*(.*)$")
        cmd = cmd and ("/" .. cmd:lower()) or ""
        if cmd == "/global" and rest ~= "" then
            pcall(function() return Services.TextChatService:SendUniverseChatMessageAsync(rest, "") end)
            self:postMessage(name, rest, "Global")
            return
        end
        if cmd == "/here" and rest ~= "" then
            local hereCh = self:findNativeChannel()
            if hereCh then pcall(function() hereCh:SendAsync(rest) end) end
            self:postMessage(name, rest, "Here")
            return
        end
        if self.channel == "Hidden" and (cmd == "/w" or cmd == "/whisper") then
            local target, msg = rest:match("^(%S+)%s+(.+)$")
            if not target or not msg then
                self:postMessage("System", "usage: /w <player> <message>", "Hidden")
                return
            end
            self:postMessage("you", "→ " .. target .. ": " .. msg, "Hidden")
            if self.ws then
                local me = Services.Players.LocalPlayer.Name
                pcall(function() self.ws:send("W" .. string.char(0) .. target .. string.char(0) .. me .. string.char(0) .. msg) end)
            end
            return
        end
        if cmd == "/image" or cmd == "/img" then
            if rest ~= "" then self:attachFile(rest) end
            return
        end
        if cmd == "/clear" or cmd == "/cls" then
            self:clearTab(self.channel)
            if self.channel ~= "Hidden" then
                local ch = self:findNativeChannel()
                if ch then pcall(function() ch:SendAsync(text) end) end
            end
            return
        end
        if self.channel == "Hidden" and cmd == "/who" then
            local names = {}
            for _, p in ipairs(Services.Players:GetPlayers()) do names[#names + 1] = p.Name end
            self:postMessage("Players", table.concat(names, ", "), "Hidden")
            return
        end
        if self.channel == "Hidden" and cmd == "/help" then
            for _, def in ipairs(self:collectCommands()) do
                self:postMessage("Command", def.alias .. " - " .. def.desc, "Hidden")
            end
            return
        end
    end
    if self.channel == "Hidden" then
        local mode = self:effectiveTransport()
        local tagged = (mode == "chat" and getgenv().CHAT_CHANNEL)
            or (mode == "tool" and getgenv().TOOL_CHANNEL)
            or (mode == "sp" and getgenv().PHYS_CHANNEL)
            or (mode == "webhook" and getgenv().WEBHOOK_CHANNEL)
        if not tagged then
            self:postMessage(name, text, "Hidden")
        end
        if mode == "chat" and getgenv().CHAT_CHANNEL then
            local cc = getgenv().CHAT_CHANNEL
            if not cc.running then pcall(function() cc:start() end) end
            pcall(function() cc:send("M" .. string.char(0) .. name .. string.char(0) .. text) end)
            self:postMessage(name, text, "Hidden", "CHAT")
            return
        end
        if mode == "webhook" and getgenv().WEBHOOK_CHANNEL then
            pcall(function() getgenv().WEBHOOK_CHANNEL:send("M" .. string.char(0) .. name .. string.char(0) .. text) end)
            self:postMessage(name, text, "Hidden", "WEBHOOK")
            return
        end
        if mode == "tool" and getgenv().TOOL_CHANNEL then
            local tc = getgenv().TOOL_CHANNEL
            if not tc.running then
                tc.OnMessage = function(player, msgText)
                    local lpp = Services.Players.LocalPlayer
                    if player ~= lpp then
                        self:onMessage(tostring(player.Name) .. string.char(0) .. tostring(msgText), "tool")
                    end
                end
                pcall(function() tc:connect() end)
            end
            pcall(function() tc:sendAsync(text) end)
            self:postMessage(name, text, "Hidden", "TOOL")
            return
        end
        if mode == "sp" and getgenv().PHYS_CHANNEL then
            local pc = getgenv().PHYS_CHANNEL
            if not pc.running then
                pc.OnMessage = function(player, msgText)
                    local lp = Services.Players.LocalPlayer
                    if player ~= lp then
                        self:onMessage(tostring(player.Name) .. string.char(0) .. tostring(msgText), "sp")
                    end
                end
                pcall(function() pc:connect() end)
            end
            pcall(function() pc:sendAsync(text) end)
            self:postMessage(Services.Players.LocalPlayer.Name, text, "Hidden", "SP")
            return
        end
        if mode == "micup-tts" and getgenv().MICUP_TTS then
            pcall(function() getgenv().MICUP_TTS:send("M" .. string.char(0) .. name .. string.char(0) .. text) end)
            return
        end
        if mode == "anim" and self.anim then
            pcall(function() self.anim:sendAsync(text) end)
            return
        end
        if self.ws then
            pcall(function() self.ws:send("M\0" .. name .. "\0" .. text) end)
        elseif self.anim then
            self:sendAnimChunks(text)
        end
    else
        self:sendNative(text)
    end
end

function CustomChat:sendNative(text)
    local ch = self:findNativeChannel()
    local tcs = Services.TextChatService
    local ok, err = false, nil
    if self.channel == "Global" then
        ok, err = pcall(function() return tcs:SendUniverseChatMessageAsync(text, "") end)
    end
    if not ok and ch then
        local okAsync, errAsync = pcall(function() return ch:SendAsync(text) end)
        if okAsync then
            ok, err = true, nil
        else
            local okInternal, errInternal = pcall(function() return ch:SendInternalAsync(text) end)
            ok = okInternal
            err = okInternal and nil or (tostring(errAsync) .. " / " .. tostring(errInternal))
        end
    end
    if not ok then
        self:postMessage("System", "send failed: " .. tostring(err), self.channel)
        return nil, tostring(err)
    end
    self._recentSent[text] = os.clock()
    if self.channel == "Global" then
        self:postMessage(Services.Players.LocalPlayer.Name, text, "Global")
    end
    return true
end

function CustomChat:destroy()
    for _, key in ipairs({ "_hb", "_expWatch", "_menuOpenConn", "_menuCloseConn" }) do
        local conn = self[key]
        if conn then
            pcall(function() conn:Disconnect() end)
            self[key] = nil
        end
    end
    if self._animConn and self._animConn.Close then
        pcall(function() self._animConn:Close() end)
    end
    if self._nativeConn then
        pcall(function() self._nativeConn:Disconnect() end)
        self._nativeConn = nil
    end
    if self.settingsPanel then
        pcall(function() self.settingsPanel:Destroy() end)
        self.settingsPanel = nil
    end
    if self.preview then
        pcall(function() self.preview:Destroy() end)
        self.preview = nil
    end
    if self.ws and self.ws.stop then
        pcall(function() self.ws:stop() end)
    end
    if self.gui then
        pcall(function() self.gui:Destroy() end)
        self.gui = nil
    end
    if getgenv().HiddenChatInstance == self then
        getgenv().HiddenChatInstance = nil
    end
end

function CustomChat:canReceive()
    if self.ws and self.ws.ready == false then
        return false
    end
    return true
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
    if source == "webhook" and sender == Services.Players.LocalPlayer.Name then
        return
    end
    local key = sender .. "\0" .. text
    local now = os.clock()
    self.seen = self.seen or {}
    if self.seen[key] and now - self.seen[key] < 1.5 then return end
    self.seen[key] = now
    local tag = "WS"
    if source == "anim" then
        tag = "Anim"
    elseif source == "sp" then
        tag = "SP"
    elseif source == "chat" then
        tag = "CHAT"
    elseif source == "tool" then
        tag = "TOOL"
    elseif source == "webhook" then
        tag = "WEBHOOK"
    elseif self.ws == getgenv().MICUP_TTS then
        tag = "MTTS"
    end
    self:postMessage(sender, text, "Hidden", tag)
end

function CustomChat:onImageUrl(payload)
    local name, url = string.match(payload, "^([^\0]*)\0(.*)$")
    if not url then return end
    local A = cloneref(Services.AssetService)
    local ok, editable = pcall(function() return A:CreateEditableImageFromDownloadAsync(url) end)
    if ok and editable then
        local sz = editable.Size
        self:renderImage(name or "?", editable, sz.X, sz.Y, self:transportTag())
    end
end

function CustomChat:onImage(payload)
    if not self.settings.images then return end
    local name, header, stripData = string.match(payload, "^([^\0]*)\0([^\0]*)\0(.*)$")
    if not header then return end
    local w, h, s, palN, colors = string.match(header, "^(%d+);(%d+);(%d+);(%d+);(.*)$")
    if not w then return end
    w, h = tonumber(w), tonumber(h)
    if not w or not h or w <= 0 or h <= 0 or w * h > 1048576 then
        self:postMessage("System", "[image] invalid size", "Hidden")
        return
    end
    local palette = {}
    for c in string.gmatch(colors or "", "[^,]+") do palette[#palette + 1] = c end
    local Hex = loadM("HEX_SRC", "HiddenChannelProject/MICUP-TTS/hex.luau")
    local A = cloneref(Services.AssetService)
    local ok, editable = pcall(function() return A:CreateEditableImage({ Size = Vector2.new(w, h) }) end)
    if not ok or not editable then return end
    local bufLen = w * h * 4
    local buf = buffer.create(bufLen)
    local idx = 0
    for piece in string.gmatch(stripData or "", "[^|]+") do
        local hex = Hex and Hex.decode(piece)
        if hex then
            for i = 1, #hex do
                if idx + 4 > bufLen then break end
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

function CustomChat:importNativeHistory()
    local ec = Services.CoreGui:FindFirstChild("ExperienceChat")
    if not ec then return 0 end
    local key = "HiddenChannel_HistoryImported_" .. tostring(game.JobId)
    if getgenv()[key] then return 0 end
    getgenv()[key] = true
    local sv = nil
    pcall(function()
        sv = ec.appLayout.chatWindow.contentFrame.scrollingView.bottomLockedScrollView.scrollView
    end)
    local tab = "Here"
    pcall(function()
        local cfg = Services.TextChatService:FindFirstChild("ChatInputBarConfiguration")
        local target = cfg and cfg.TargetTextChannel
        if target and target.Name:lower():find("global") then
            tab = "Global"
        end
    end)
    local n = 0
    if sv then
        for _, frame in ipairs(sv:GetChildren()) do
            local tm = frame:FindFirstChild("TextMessage")
            local prefix = tm and tm:FindFirstChild("PrefixText")
            local body = tm and tm:FindFirstChild("BodyText")
            if body and body.Text ~= "" then
                local sender = "System"
                if prefix then
                    sender = prefix.Text:gsub("<[^>]->", ""):gsub(":%s*$", "")
                    if sender == "" then
                        sender = "System"
                    end
                end
                local plain = body.Text:gsub("<[^>]->", "")
                local lead = sender .. ":"
                if sender ~= "System" and plain:sub(1, #lead) == lead then
                    plain = plain:sub(#lead + 1):gsub("^%s+", "")
                end
                plain = plain:gsub("&apos;", "'"):gsub("&quot;", '"'):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&amp;", "&")
                local duplicate = false
                for _, e in ipairs(self.log) do
                    if e.sender == sender and e.text == plain then
                        duplicate = true
                        break
                    end
                end
                if not duplicate then
                    self:postMessage(sender, plain, tab)
                    n = n + 1
                end
            end
        end
    end
    return n
end

function CustomChat:hookTopbarChat()
    local cg = Services.CoreGui
    pcall(function() self:importNativeHistory() end)
    self.experienceChat = cg:FindFirstChild("ExperienceChat")
    if self.experienceChat then
        pcall(function() self.experienceChat.Enabled = false end)
        local app = self.experienceChat:FindFirstChild("appLayout")
        local row = app and app:FindFirstChild("chatInputRow")
        if row then
            for _, nm in ipairs({ "HiddenChatAttach", "HiddenChatInput", "HiddenChatSend" }) do
                local inst = row:FindFirstChild(nm)
                if inst then pcall(function() inst:Destroy() end) end
            end
        end
    end
    if not self._expWatch then
        self._expWatch = Services.RunService.Heartbeat:Connect(function()
            if self.experienceChat and self.experienceChat.Enabled then
                pcall(function() self.experienceChat.Enabled = false end)
            end
            local top = Services.CoreGui:FindFirstChild("TopBarApp")
            if top then
                for _, d in ipairs(top:GetDescendants()) do
                    if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Name == "Text" and d.Text ~= "" and d.Text:match("^%d+$") then
                        pcall(function() d.Text = "" end)
                        pcall(function() d.Visible = false end)
                    end
                end
            end
        end)
    end
    local top = cg:FindFirstChild("TopBarApp")
    local button = nil
    if top then
        for _, d in ipairs(top:GetDescendants()) do
            if d:IsA("ImageButton") and d.Name == "IconHitArea_chat" then
                button = d
                break
            end
        end
    end
    if not button then return false end
    self._chatButton = button
    button.Activated:Connect(function()
        if self.gui then
            self.gui.Enabled = not self.gui.Enabled
        end
        task.defer(function()
            if self.experienceChat then
                pcall(function() self.experienceChat.Enabled = false end)
            end
        end)
    end)
    return true
end

function CustomChat:openFileExplorer()
    local F = loadM("FILE_EXPLORER_SRC", "HiddenChannelProject/HIDDEN-CHAT/file_explorer.luau")
    if not F then
        self:postMessage("System", "file explorer missing", self.channel)
        return
    end
    self.dialog = F.OpenFileDialog({ "All", ".luau", ".lua", ".txt", ".json" }, function(path)
        self.dialog = nil
        self:attachFile(path)
    end)
end

function CustomChat:attachFile(path)
    if type(path) ~= "string" then return end
    if path:match("^https?://") then
        return self:sendImageUrl(path)
    end
    local ok, src = pcall(readfile, path)
    if not ok or type(src) ~= "string" then
        self:postMessage("System", "read failed: " .. path, self.channel)
        return
    end
    local loader = loadstring(src)
    if loader then
        local ok2, spec = pcall(loader)
        if ok2 and type(spec) == "table" and type(spec.strips) == "table" then
            local N = string.char(0)
            local header = string.format("%d;%d;%d;%d;%s", spec.width or 0, spec.height or 0, spec.strip or 8, #(spec.palette or {}), table.concat(spec.palette or {}, ","))
            local strips = table.concat(spec.strips or {}, "|")
            local name = Services.Players.LocalPlayer.Name
            self:onImage(name .. N .. header .. N .. strips)
            if self.ws and self.ws.running and self.ws.sendZip then
                return self.ws:sendZip("img_" .. name, header .. N .. strips)
            end
            if self.anim then
                local serialized = header .. N .. strips
                if #serialized <= 60 then
                    self:postMessage("System", "sending image over AnimDATA (slow)...", "Hidden")
                    self.anim:sendAsync("I|" .. serialized)
                    return true
                end
                self:postMessage("System", "image too large for AnimDATA (" .. #serialized .. " bytes) - use WebSocket transport", "Hidden")
                return nil, "too_large"
            end
            self:postMessage("System", "no transport available for images", "Hidden")
            return nil, "no_transport"
        end
    end
    self:postMessage("System", "unsupported file (use a URL or a spec): " .. path, self.channel)
end

function CustomChat:transportTag()
    local eff = self:effectiveTransport()
    local map = { ws = "WS", anim = "Anim", webhook = "WEBHOOK", sp = "SP", tool = "TOOL", chat = "CHAT", ["micup-tts"] = "MTTS" }
    return map[eff] or "LOCAL"
end

function CustomChat:sendImageUrl(url)
    local name = Services.Players.LocalPlayer.Name
    local N = string.char(0)
    self:onImageUrl(name .. N .. url)
    local eff = self:effectiveTransport()
    local tag = self:transportTag()
    if eff == "ws" and self.ws then
        pcall(function() self.ws:send("R" .. N .. name .. N .. url) end)
    elseif eff == "anim" and self.anim then
        self.anim:sendAsync("R|" .. name .. "|" .. url)
    elseif eff == "webhook" and getgenv().WEBHOOK_CHANNEL then
        pcall(function() getgenv().WEBHOOK_CHANNEL:send("R" .. N .. name .. N .. url) end)
    elseif eff == "chat" and getgenv().CHAT_CHANNEL then
        pcall(function() getgenv().CHAT_CHANNEL:send("R" .. N .. name .. N .. url) end)
    end
end

function CustomChat:sendEditable(name, editable)
    if not self.ws or not editable then return nil, "no_ws" end
    local sz = editable.Size
    local buf = editable:ReadPixelsBuffer(Vector2.new(0, 0), sz)
    local raw
    local ok = pcall(function() raw = buffer.tostring(buf) end)
    if not ok or not raw then
        local parts = {}
        for i = 0, buffer.len(buf) - 1 do parts[#parts + 1] = string.char(buffer.readu8(buf, i)) end
        raw = table.concat(parts)
    end
    local payload = "E;" .. sz.X .. ";" .. sz.Y .. ";" .. raw
    return self.ws:sendZip("raw_" .. tostring(name), payload)
end

function CustomChat:onRawImage(name, payload)
    local w, h, raw = payload:match("^E;(%d+);(%d+);(.*)$")
    if not w then return end
    w, h = tonumber(w), tonumber(h)
    local A = cloneref(Services.AssetService)
    local ok, editable = pcall(function() return A:CreateEditableImage({ Size = Vector2.new(w, h) }) end)
    if not ok or not editable then return end
    local buf = buffer.fromstring(raw)
    if buffer.len(buf) < w * h * 4 then
        self:postMessage("System", "[image] truncated raw data", "Hidden")
        return
    end
    pcall(function() editable:WritePixelsBuffer(Vector2.new(0, 0), Vector2.new(w, h), buf) end)
    self:renderImage(name, editable, w, h)
end

function CustomChat:bindChannels()
    if self.anim then
        local ok, conn = pcall(function() return self.anim:connect() end)
        if ok and conn then
            self._animConn = conn
            conn.OnMessage:Connect(function(player, text)
                if player ~= Services.Players.LocalPlayer then
                    local sender = "Player"
                    pcall(function() sender = player and player.Name or "Player" end)
                    local payload = tostring(text)
                    local ci, ct, cbody = payload:match("^C(%d+)/(%d+)|(.*)$")
                    if ci then
                        self._animBuf = self._animBuf or {}
                        local buf = self._animBuf[sender]
                        if not buf or buf.total ~= tonumber(ct) then
                            buf = { total = tonumber(ct), parts = {} }
                            self._animBuf[sender] = buf
                        end
                        buf.parts[tonumber(ci)] = cbody
                        for i = 1, buf.total do
                            if not buf.parts[i] then
                                return
                            end
                        end
                        payload = table.concat(buf.parts, "", 1, buf.total)
                        self._animBuf[sender] = nil
                    end
                    if payload:sub(1, 2) == "I|" then
                        self:onImage(sender .. string.char(0) .. payload:sub(3))
                    elseif payload:sub(1, 2) == "R|" then
                        local nm, u = payload:sub(3):match("^([^|]*)|(.*)$")
                        self:onImageUrl(tostring(nm) .. string.char(0) .. tostring(u))
                    else
                        self:onMessage(sender .. string.char(0) .. payload, "anim")
                    end
                end
            end)
        end
    end
    if self.ws then
        self.ws:listen("M", function(text) if self:canReceive() then self:onMessage(text, "ws") end end)
        self.ws:listen("I", function(text) if self:canReceive() then self:onImage(text) end end)
        self.ws:listen("R", function(text) if self:canReceive() then self:onImageUrl(text) end end)
        self.ws:listen("W", function(payload)
            if not self:canReceive() then return end
            local body = payload
            if body:sub(1, 2) == "W" .. string.char(0) then body = body:sub(3) end
            local target, sender, msg = body:match("^([^\0]*)\0([^\0]*)\0(.*)$")
            if not target then
                target, msg = body:match("^([^\0]*)\0(.*)$")
                sender = "Whisper"
            end
            if not target or not msg then return end
            local me = Services.Players.LocalPlayer.Name
            if target:lower() == me:lower() then
                self:postMessage(tostring(sender), "[whisper] " .. msg, "Hidden")
            end
        end)
        local prevZip = self.ws.onZip
        self.ws.onZip = function(id, data)
            if not self:canReceive() then return end
            if tostring(id):sub(1, 4) == "img_" then
                self:onImage(tostring(id):sub(5) .. "\0" .. data)
            elseif tostring(id):sub(1, 4) == "raw_" then
                self:onRawImage(tostring(id):sub(5), data)
            end
            if prevZip then pcall(prevZip, id, data) end
        end
    end
    local coreIds = {}
    local seenNative = {}
    local seenUniverse = {}
    pcall(function()
        self._coreConn = Services.TextChatService.CoreMessageReceived:Connect(function(msg)
            if msg and msg.MessageId then
                coreIds[msg.MessageId] = true
            end
        end)
    end)
    local function handleNative(msg, forcedTab)
        if not msg or not msg.Text then return end
        local srcName = nil
        pcall(function() srcName = msg.TextSource and msg.TextSource.Name end)
        local lpName = Services.Players.LocalPlayer.Name
        if srcName == lpName then
            local t = self._recentSent[msg.Text]
            if t and os.clock() - t < 5 then return end
        end
        local chName = nil
        pcall(function() chName = msg.TextChannel and msg.TextChannel.Name end)
        if chName == "RBXSystem" then return end
        if msg.MessageId then
            if seenNative[msg.MessageId] then return end
            seenNative[msg.MessageId] = true
        end
        if msg.MessageId and coreIds[msg.MessageId] then return end
            local name = "System"
            pcall(function()
                if msg.TextSource then
                    name = msg.TextSource.DisplayName or msg.TextSource.Name or name
                end
            end)
            if name == "" and msg.PrefixText and msg.PrefixText ~= "" then
                name = msg.PrefixText:gsub("<[^>]->", ""):gsub(":%s*$", "")
            end
            if name == "" then
                name = "System"
            end
            local verified = false
            local okV, vVal = pcall(gethiddenproperty, msg, "Verified")
            if okV then
                verified = vVal == true
            end
            local text = msg.Text or ""
            local rewritten = nil
            pcall(function()
                if msg.WasRewritten and type(msg.RewrittenText) == "string" and msg.RewrittenText ~= "" then
                    rewritten = msg.RewrittenText
                end
            end)
            local shown = rewritten or text
            if verified then
                shown = "✔ " .. shown
            end
            if rewritten and rewritten ~= text then
                shown = shown .. "  [rewritten from: " .. text .. "]"
            end
            local channelName = "?"
            pcall(function() channelName = msg.TextChannel and msg.TextChannel.Name or "?" end)
            if channelName == self.name or channelName == "Hidden" then return end
            local tab = forcedTab or (channelName:lower():find("global") and "Global" or "Here")
            self:postMessage(name, shown, tab)
    end
    local ok, conn = pcall(function()
        return Services.TextChatService.MessageReceived:Connect(handleNative)
    end)
    self._nativeConn = ok and conn or nil
    pcall(function()
        self._sendingConn = Services.TextChatService.SendingMessage:Connect(handleNative)
    end)
    pcall(function()
        self._universeConn = Services.TextChatService.UniverseChatMessageReceived:Connect(function(msg)
            local id = nil
            pcall(function() id = msg and msg.MessageId end)
            if id then
                if seenUniverse[id] then return end
                seenUniverse[id] = true
            end
            handleNative(msg, "Global")
        end)
    end)
end

function CustomChat:startFade()
    local RunService = Services.RunService
    self._hb = RunService.Heartbeat:Connect(function()
        local now = os.clock()
        if self._lastFade and now - self._lastFade < 0.1 then return end
        self._lastFade = now
        local ec = Services.CoreGui:FindFirstChild("ExperienceChat")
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
        if self.experienceChat and self.experienceChat.Enabled == false then
            target = 0
        end
        if self.input and self.input:IsFocused() then
            target = 0
        end
        if self._lastActivity and now - self._lastActivity < 5 then
            target = 0
        end
        if self._guiWasEnabled ~= nil and not Services.GuiService.MenuIsOpen then
            if self.gui then
                self.gui.Enabled = self._guiWasEnabled
            end
            self._guiWasEnabled = nil
        end
        if self.root then
            local cur = self.root.GroupTransparency
            pcall(function()
                self.root.GroupTransparency = cur + (target - cur) * 0.35
            end)
        end
    end)
end

function CustomChat:applyMenuHide()
    local gs = Services.GuiService
    if self._menuOpenConn then
        return
    end
    self._menuOpenConn = gs.MenuOpened:Connect(function()
        if self.gui then
            self._guiWasEnabled = self.gui.Enabled
            self.gui.Enabled = false
        end
    end)
    self._menuCloseConn = gs.MenuClosed:Connect(function()
        if self.gui and self._guiWasEnabled ~= nil then
            self.gui.Enabled = self._guiWasEnabled
            self._guiWasEnabled = nil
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
        self.advancedBox = nil
        return
    end
    local panel = make("Frame", { Name = "CustomSettings", Size = UDim2.fromOffset(211, 160), Position = UDim2.new(0, 260, 0, 44), BackgroundColor3 = BG, BorderSizePixel = 1, BorderColor3 = Color3.fromRGB(60, 60, 70), ZIndex = 10 }, self.root)
    make("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)
    local drag = Instance.new("UIDragDetector")
    drag.Name = "Drag"
    pcall(function()
        drag.DragStyle = Enum.UIDragDetectorDragStyle.TranslatePlane
        drag.ResponseStyle = Enum.UIDragDetectorResponseStyle.Offset
    end)
    drag.Parent = panel
    local title = make("TextLabel", { Size = UDim2.new(1, -30, 0, 20), Position = UDim2.fromOffset(8, 2), BackgroundTransparency = 1, Text = "Settings", TextWrapped = true, TextColor3 = FG, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 11 }, panel)
    setFont(title, Enum.FontWeight.Bold)
    local close = make("TextButton", { Size = UDim2.fromOffset(20, 18), Position = UDim2.new(1, -24, 0, 3), BackgroundColor3 = SURFACE, Text = "X", TextColor3 = FG, TextSize = 11, BorderSizePixel = 0, ZIndex = 11 }, panel)
    close.Activated:Connect(function() panel:Destroy(); self.settingsPanel = nil; self.advancedBox = nil end)
    local rows = make("ScrollingFrame", { Name = "Rows", Size = UDim2.new(1, -12, 1, -28), Position = UDim2.fromOffset(6, 24), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 2, CanvasSize = UDim2.new(), ZIndex = 11 }, panel)
    pcall(function() rows.AutomaticCanvasSize = Enum.AutomaticSize.Y end)
    make("UIListLayout", { Padding = UDim.new(0, 3) }, rows)

    local advBox = make("Frame", { Name = "AdvancedBox", Size = UDim2.new(1, -12, 0, 170), Position = UDim2.fromOffset(6, 148), BackgroundTransparency = 1, Visible = false, ZIndex = 11 }, panel)
    local function field(label, value, y)
        make("TextLabel", { Size = UDim2.fromOffset(80, 24), Position = UDim2.fromOffset(0, y), BackgroundTransparency = 1, Text = label, TextWrapped = true, TextColor3 = DIM, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 }, advBox)
        return make("TextBox", { Size = UDim2.new(1, -84, 0, 24), Position = UDim2.fromOffset(84, y), BackgroundColor3 = SURFACE, Text = value or "", TextColor3 = FG, TextSize = 11, ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 }, advBox)
    end
    local webhookBox = field("WEBHOOK", getgenv().HiddenChannel_Webhook, 0)
    local wsBox = field("WEBSOCKET", getgenv()["HiddenChannel_WS"], 28)
    local prefixBox = field("PREFIX", self.settings.prefix, 56)
    local save = make("TextButton", { Size = UDim2.fromOffset(90, 24), Position = UDim2.fromOffset(0, 90), BackgroundColor3 = Color3.fromRGB(0, 120, 215), Text = "Save", TextColor3 = FG, TextSize = 12, BorderSizePixel = 0, ZIndex = 12 }, advBox)
    save.Activated:Connect(function()
        self.settings.prefix = (prefixBox.Text ~= "" and prefixBox.Text) or "/"
        getgenv()["HiddenChannelSettings"] = {
            Webhook = webhookBox.Text ~= "" and webhookBox.Text or nil,
            WebSocket = wsBox.Text ~= "" and wsBox.Text or nil,
            Prefix = self.settings.prefix,
        }
        if webhookBox.Text ~= "" then getgenv().HiddenChannel_Webhook = webhookBox.Text end
        if wsBox.Text ~= "" then getgenv()["HiddenChannel_WS"] = wsBox.Text end
        self:saveSettings()
        self:postMessage("System", "advanced settings saved", self.channel)
    end)
    self.advancedBox = advBox
    self.settingsPanel = panel
    self.settingsRows = rows
    self:refreshSettings()
end

function CustomChat:effectiveTransport()
    local mode = self.settings.transportMode or "auto"
    if mode == "auto" then
        local order = getgenv().HiddenChannel_Priority or { "webhook", "ws", "anim" }
        for _, candidate in ipairs(order) do
            if candidate == "ws" and self.ws and self.ws.running then return "ws" end
            if candidate == "anim" and self.anim then return "anim" end
            if candidate == "webhook" and getgenv().WEBHOOK_CHANNEL then return "webhook" end
            if candidate == "chat" and getgenv().CHAT_CHANNEL then return "chat" end
            if candidate == "sp" and getgenv().PHYS_CHANNEL then return "sp" end
            if candidate == "tool" and getgenv().TOOL_CHANNEL then return "tool" end
            if candidate == "micup-tts" and getgenv().MICUP_TTS then return "micup-tts" end
        end
        return "none"
    elseif mode == "ws" then
        return (self.ws and self.ws.running) and "ws" or "ws-offline"
    elseif mode == "anim" then
        return self.anim and "anim" or "anim-missing"
    elseif mode == "micup-tts" then
        return getgenv().MICUP_TTS and "micup-tts" or "micup-tts-not-loaded"
    elseif mode == "sp" then
        return getgenv().PHYS_CHANNEL and "sp" or "sp-missing"
    elseif mode == "chat" then
        return getgenv().CHAT_CHANNEL and "chat" or "chat-missing"
    elseif mode == "tool" then
        return getgenv().TOOL_CHANNEL and "tool" or "tool-missing"
    elseif mode == "webhook" then
        return getgenv().WEBHOOK_CHANNEL and "webhook" or "webhook-missing"
    end
    return mode
end

function CustomChat:cycleTransport()
    local order = { "auto", "ws", "anim" }
if game.PlaceId == 15546218972 or game.PlaceId == 6884319169 then
    table.insert(order, "micup-tts")
end
table.insert(order, "sp")
table.insert(order, "chat")
table.insert(order, "tool")
if getgenv().WEBHOOK_CHANNEL then
    table.insert(order, "webhook")
end
    local mode = self.settings.transportMode or "auto"
    local nextMode = "auto"
    for i, m in ipairs(order) do
        if m == mode then
            nextMode = order[(i % #order) + 1]
            break
        end
    end
    self.settings.transportMode = nextMode
    if nextMode ~= "tool" and getgenv().TOOL_CHANNEL and getgenv().TOOL_CHANNEL.running then
        pcall(function() getgenv().TOOL_CHANNEL:close() end)
    end
    if nextMode ~= "sp" and getgenv().PHYS_CHANNEL and getgenv().PHYS_CHANNEL.running then
        pcall(function() getgenv().PHYS_CHANNEL:close() end)
    end
    self:saveSettings()
    self:refreshSettings()
end

function CustomChat:refreshSettings()
    local rows = self.settingsRows
    if not rows then return end
    for _, c in ipairs(rows:GetChildren()) do if c:IsA("TextButton") then c:Destroy() end end
    local eff = self:effectiveTransport()
    local dot
    if eff == "webhook" then
        dot = Color3.fromRGB(80, 220, 120)
    elseif eff == "anim" or eff == "ws" then
        dot = Color3.fromRGB(230, 200, 80)
    elseif eff == "sp" or eff == "chat" or eff == "tool" or eff == "micup-tts" then
        dot = Color3.fromRGB(230, 150, 60)
    else
        dot = Color3.fromRGB(230, 90, 90)
    end
    local status = make("TextButton", {
        Name = "TransportStatus", Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = SURFACE, BorderSizePixel = 0,
        Text = "● " .. eff .. "  |  mode: " .. tostring(self.settings.transportMode or "auto"),
        TextColor3 = dot, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12,
    }, rows)
    setFont(status, Enum.FontWeight.Medium)
    make("UICorner", { CornerRadius = UDim.new(0, 5) }, status)
    status.Activated:Connect(function() self:cycleTransport() end)
    for _, def in ipairs({ { key = "compact", label = "Compact" }, { key = "images", label = "Show Images" }, { key = "encode", label = "Toggle Encode" } }) do
        local on = self.settings[def.key] == true
        local item = make("TextButton", { Name = def.key, Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = on and Color3.fromRGB(40, 70, 50) or SURFACE, BorderSizePixel = 0, Text = (on and "[x] " or "[ ] ") .. def.label, TextColor3 = FG, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 }, rows)
        setFont(item, Enum.FontWeight.Medium)
        make("UICorner", { CornerRadius = UDim.new(0, 5) }, item)
        item.Activated:Connect(function()
            self.settings[def.key] = not self.settings[def.key]
            self:saveSettings()
            if def.key == "encode" then
                local s = getgenv()["HiddenChannelSettings"]
                if type(s) ~= "table" then
                    s = {}
                end
                s.Encode = self.settings.encode
                getgenv()["HiddenChannelSettings"] = s
                self:postMessage("System", "encode = " .. tostring(self.settings.encode), self.channel)
            end
            self:refreshSettings()
        end)
    end
    local advBtn = make("TextButton", { Name = "Advanced", Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = SURFACE, BorderSizePixel = 0, Text = "Advanced...", TextColor3 = FG, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 }, rows)
    setFont(advBtn, Enum.FontWeight.Medium)
    make("UICorner", { CornerRadius = UDim.new(0, 5) }, advBtn)
    advBtn.Activated:Connect(function() self:openAdvanced() end)
    local copyLogs = make("TextButton", { Name = "CopyLogs", Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = SURFACE, BorderSizePixel = 0, Text = "Copy Logs (JSON)", TextColor3 = FG, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 }, rows)
    setFont(copyLogs, Enum.FontWeight.Medium)
    make("UICorner", { CornerRadius = UDim.new(0, 5) }, copyLogs)
    copyLogs.Activated:Connect(function()
        local ok, json = pcall(function()
            local safe = {}
            for i, e in ipairs(self.log) do
                safe[i] = { sender = cleanText(e.sender), text = cleanText(e.text), channel = cleanText(e.channel), ts = e.ts }
            end
            return Services.HttpService:JSONEncode(safe)
        end)
        if ok and type(setclipboard) == "function" then
            pcall(setclipboard, json)
        end
        self:postMessage("System", ok and ("logs copied (" .. #json .. " bytes)") or "log encode failed", self.channel)
    end)
end

function CustomChat:openAdvanced()
    local panel = self.settingsPanel
    local advBox = self.advancedBox
    if not panel or not advBox then
        return
    end
    local expanded = not advBox.Visible
    advBox.Visible = expanded
    panel.Size = expanded and UDim2.fromOffset(211, 340) or UDim2.fromOffset(211, 160)
    if self.settingsRows then
        self.settingsRows.Size = expanded and UDim2.new(1, -12, 0, 120) or UDim2.new(1, -12, 1, -28)
    end
end
return CustomChat