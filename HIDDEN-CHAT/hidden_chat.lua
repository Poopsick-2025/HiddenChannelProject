--!nocheck
local HiddenChat = {}
HiddenChat.__index = HiddenChat

local function loadM(envKey, path)
    local ok, src = pcall(function()
        return getgenv()[envKey]
    end)
    if not ok or type(src) ~= "string" or #src == 0 then
        src = nil
    end
    if src == nil and type(game.HttpGet) == "function" then
        local okGet, res = pcall(function()
            return game:HttpGet("http://127.0.0.1:8767/" .. path, false)
        end)
        if okGet and type(res) == "string" and #res > 0 then
            src = res
        end
    end
    if src == nil then
        return nil
    end
    local loader = loadstring(src)
    if not loader then
        return nil
    end
    local okRun, mod = pcall(loader)
    return okRun and mod or nil
end

local COLORS = {
    "#da8541", "#02b857", "#e8bac8", "#d7c59a", "#f5cd30", "#fd2943",
    "#5b9bd5", "#c678dd", "#61afef", "#98c379", "#e5c07b", "#56b6c2",
}

local function colorFor(name)
    local h = 0
    for i = 1, #name do
        h = (h * 31 + string.byte(name, i)) % 1000003
    end
    return COLORS[(h % #COLORS) + 1]
end

function HiddenChat.new(opts)
    opts = opts or {}
    local self = setmetatable({}, HiddenChat)
    self.ws = opts.ws
    self.cbOnClick = opts.onPlayerClick
    self.channel = opts.channel or "TTS"
    self.templates = {}
    self.count = 0
    self.root = nil
    self.scrollView = nil
    self.nativeScroll = nil
    self.tab = nil
    self.anim = opts.anim
    self.animConn = nil
    self.lastSource = {}
    self.seen = {}
    self.lastText = {}
    getgenv()["ttsScrollView"] = getgenv()["ttsScrollView"] or {}
    self.log = getgenv()["ttsScrollView"]
    local saved = getgenv()["HiddenChannel_Settings"] or {}
    self.settings = {
        compact = saved.compact ~= false,
        images = saved.images ~= false,
        syncLogs = saved.syncLogs ~= false,
        safeMode = saved.safeMode == true,
    }
    if self.anim then
        local ok, conn = pcall(function() return self.anim:connect() end)
        if ok and conn then
            self.animConn = conn
            conn.OnMessage:Connect(function(player, text)
                if player ~= self.lp then
                    self:onMessage(text, "anim", player)
                end
            end)
        end
    end
    self:findUI()
    self:setupChannel()
    self:attachButton()
    if #self.log > 0 then
        task.defer(function()
            local from = math.max(1, #self.log - 49)
            for i = from, #self.log do
                local e = self.log[i]
                pcall(function() self:postMessage(e.sender, e.text) end)
            end
        end)
    end
    self._watchdog = game:GetService("RunService").Heartbeat:Connect(function()
        local now = os.clock()
        if not self._lastCheck or now - self._lastCheck > 0.2 then
            self._lastCheck = now
            local ok, cc = pcall(function()
                local ec = game:GetService("CoreGui"):FindFirstChild("ExperienceChat")
                if not ec then return nil end
                return ec:FindFirstChild("appLayout")
                    and ec.appLayout:FindFirstChild("channelBar")
                    and ec.appLayout.channelBar:FindFirstChild("HorizontalBar")
                    and ec.appLayout.channelBar.HorizontalBar:FindFirstChild("ContentContainer")
            end)
            if not ok or not cc then return end
            if not self.tab or not self.tab.Parent then
                pcall(function()
                    self:findUI()
                    self:setupChannel()
                end)
            end
            if not self.hiddenSend or not self.hiddenSend.Parent
                or not self.hiddenInput or not self.hiddenInput.Parent then
                self.hiddenSend = nil
                self.hiddenInput = nil
                self._attachBound = false
                pcall(function() self:attachButton() end)
            end
            local active = nil
            local ourHl = self.tab and self.tab:FindFirstChild("ChannelTab")
            ourHl = ourHl and ourHl:FindFirstChild("Highlight")
            for _, child in ipairs(cc:GetChildren()) do
                if child:IsA("Frame") then
                    local tab = child:FindFirstChild("ChannelTab")
                    local hl = tab and tab:FindFirstChild("Highlight")
                    if child == self.tab then
                        if ourHl and ourHl.Visible then
                            active = child
                            break
                        end
                    elseif hl and hl.Visible then
                        active = child
                        break
                    end
                end
            end
            if not active then
                local labels = {}
                for _, child in ipairs(cc:GetChildren()) do
                    if child:IsA("Frame") then
                        local tab = child:FindFirstChild("ChannelTab")
                        local label = tab and tab:FindFirstChild("TextLabel")
                        if label then labels[#labels + 1] = { child = child, label = label } end
                    end
                end
                table.sort(labels, function(a, b) return a.label.AbsolutePosition.X < b.label.AbsolutePosition.X end)
                if #labels > 0 then
                    active = labels[1].child
                end
            end
            if active and active == self.tab then
                if self.channel ~= "Hidden" then self:setChannel("Hidden") end
            elseif active then
                if self.channel ~= "Here" then self:setChannel("Here") end
            end
        end
    end)
    if self.ws then
        self.ws:listen("M", function(text)
            self:onMessage(text, "ws")
        end)
        self.ws:listen("I", function(text)
            self:onImage(text)
        end)
        self.ws:listen("R", function(text)
            self:onImageUrl(text)
        end)
        self.ws.onZip = function(id, data)
            if tostring(id):sub(1, 4) == "img_" then
                self:onImage(tostring(id):sub(5) .. "\0" .. data)
            end
        end
    end
    return self
end

function HiddenChat:attachButton()
    if self._attachBound then
        return
    end
    self._attachBound = true
    local ok, row = pcall(function()
        return self.root:FindFirstChild("appLayout"):FindFirstChild("chatInputRow")
    end)
    if not ok or not row then
        return
    end
    pcall(function() row.ClipsDescendants = false end)
    if group then
        for _, c in ipairs(group:GetDescendants()) do
            if c:IsA("ImageButton") and (c.Name:lower():find("mic") or c.Name:lower():find("voice")) then
                pcall(function() c.Visible = false end)
            end
        end
    end
    local group = row:FindFirstChild("fillArea")
    group = group and group:FindFirstChild("chatInputBar")
    group = group and group:FindFirstChild("ChatInputBarV2")
    group = group and group:FindFirstChild("Container")
    group = group and group:FindFirstChild("InputGroup")

    for _, name in ipairs({ "HiddenChatAttach", "HiddenChatInput", "HiddenChatSend" }) do
        local found = {}
        for _, c in ipairs(row:GetChildren()) do
            if c.Name == name then found[#found + 1] = c end
        end
        for i = 2, #found do
            found[i]:Destroy()
        end
    end
    local btn = row:FindFirstChild("HiddenChatAttach")
    if not btn then
        btn = Instance.new("TextButton")
        btn.Name = "HiddenChatAttach"
        btn.Size = UDim2.fromOffset(26, 24)
        btn.Position = UDim2.new(1, -30, 0, 6)
        btn.Text = "📎"
        btn.TextColor3 = Color3.fromRGB(234, 234, 240)
        btn.Font = Enum.Font.GothamBold
        btn.TextSize = 13
        btn.BorderSizePixel = 0
        btn.Parent = row
    end
    if group then
        local function follow()
            btn.BackgroundTransparency = math.min(group.BackgroundTransparency, 0.6)
            btn.BackgroundColor3 = group.BackgroundColor3
            btn.Position = UDim2.new(1, -68, 0, 6)
        end
        pcall(follow)
        group:GetPropertyChangedSignal("BackgroundTransparency"):Connect(follow)
        group:GetPropertyChangedSignal("BackgroundColor3"):Connect(follow)
        row:GetPropertyChangedSignal("AbsoluteSize"):Connect(follow)
    else
        btn.BackgroundTransparency = 0.5
        btn.BackgroundColor3 = Color3.fromRGB(45, 45, 52)
    end
    btn.Visible = false

    local box = row:FindFirstChild("HiddenChatInput")
    if not box then
        box = Instance.new("TextBox")
        box.Name = "HiddenChatInput"
        box.Size = UDim2.new(1, -100, 0, 32)
        box.Position = UDim2.fromOffset(8, 4)
        box.BackgroundColor3 = Color3.fromRGB(40, 40, 44)
        box.BackgroundTransparency = 0.2
        box.BorderSizePixel = 0
        box.Text = ""
        box.PlaceholderText = "Hidden message..."
        box.Font = Enum.Font.Gotham
        box.TextSize = 13
        box.TextColor3 = Color3.fromRGB(235, 235, 240)
        box.TextXAlignment = Enum.TextXAlignment.Left
        box.ClearTextOnFocus = false
        box.TextWrapped = true
        box.ClipsDescendants = true
        box.Visible = false
        box.Parent = row
        box.Focused:Connect(function()
            pcall(function()
                box.TextTransparency = 0
                btn.TextTransparency = 0
                sendBtn.TextTransparency = 0
            end)
        end)
        box.FocusLost:Connect(function(enter)
            pcall(function()
                local native = nil
                if group then
                    for _, c in ipairs(group:GetDescendants()) do
                        if c:IsA("TextLabel") then native = c break end
                    end
                end
                if native then
                    box.TextTransparency = native.TextTransparency
                    btn.TextTransparency = native.TextTransparency
                    sendBtn.TextTransparency = native.TextTransparency
                end
            end)
            local text = box.Text
            if enter and text ~= "" then
                box.Text = ""
                self:send(text)
            end
        end)
    end
    local function followText(label, nativeLabel)
        if not label or not nativeLabel then return end
        local function apply()
            pcall(function()
                label.TextTransparency = (nativeLabel.TextTransparency >= 0.99 and 0 or nativeLabel.TextTransparency)
                label.TextStrokeTransparency = (nativeLabel.TextStrokeTransparency >= 0.99 and 0.7 or nativeLabel.TextStrokeTransparency)
            end)
        end
        apply()
        nativeLabel:GetPropertyChangedSignal("TextTransparency"):Connect(apply)
        nativeLabel:GetPropertyChangedSignal("TextStrokeTransparency"):Connect(apply)
    end    local nativeText = nil
    if group then
        for _, c in ipairs(group:GetDescendants()) do
            if c:IsA("TextLabel") and nativeText == nil then nativeText = c end
        end
    end
    followText(btn, nativeText)
    followText(box, nativeText)
    followText(sendBtn, nativeText)
    local function syncFade()
        local app = self.root and self.root:FindFirstChild("appLayout")
        local win = app and app:FindFirstChild("chatWindow")
        local fade = win and win.BackgroundTransparency or 0.3
        local asleep = fade >= 0.95
        for _, e in ipairs({ btn, box, sendBtn }) do
            if e then
                pcall(function()
                    e.TextTransparency = asleep and 1 or 0
                    e.TextStrokeTransparency = asleep and 1 or 0.7
                end)
            end
        end
        if self.ownHighlight then
            pcall(function() self.ownHighlight.BackgroundTransparency = asleep and 1 or 0 end)
        end
        local tl = self.tab and self.tab:FindFirstChild("ChannelTab")
        tl = tl and tl:FindFirstChild("TextLabel")
        if tl then
            pcall(function() tl.TextTransparency = asleep and 1 or 0 end)
        end
        if self.scrollView then
            pcall(function() self.scrollView.BackgroundTransparency = math.max(0.1, math.min(1, fade + 0.1)) end)
        end
    end
    syncFade()
    local win = self.root and self.root:FindFirstChild("appLayout") and self.root.appLayout:FindFirstChild("chatWindow")
    if win and win ~= self._fadeWin then
        self._fadeWin = win
        self._fadeConn = win:GetPropertyChangedSignal("BackgroundTransparency"):Connect(syncFade)
    end
    self._syncFade = syncFade
    if group then
        local native = nil
        for _, c in ipairs(group:GetDescendants()) do
            if c:IsA("TextBox") then native = c break end
        end
        local function followBox()
            box.BackgroundTransparency = group.BackgroundTransparency
            box.BackgroundColor3 = group.BackgroundColor3
            if native then
                pcall(function()
                    box.Font = native.Font
                    box.FontFace = native.FontFace
                    box.TextSize = native.TextSize
                    box.TextColor3 = native.TextColor3
                    box.PlaceholderColor3 = native.TextColor3
                    box.TextXAlignment = native.TextXAlignment
                    box.TextYAlignment = native.TextYAlignment
                end)
            end
        end
        pcall(followBox)
        group:GetPropertyChangedSignal("BackgroundTransparency"):Connect(followBox)
        group:GetPropertyChangedSignal("BackgroundColor3"):Connect(followBox)
    end
    box:GetPropertyChangedSignal("Text"):Connect(function()
        if #box.Text > 120 then
            box.Text = box.Text:sub(1, 120)
        end
    end)
    box.TextWrapped = true
    box.ClipsDescendants = true
    self.hiddenInput = box

    local sendBtn = row:FindFirstChild("HiddenChatSend")
    if not sendBtn then
        sendBtn = Instance.new("TextButton")
        sendBtn.Name = "HiddenChatSend"
        sendBtn.Size = UDim2.fromOffset(40, 24)
        sendBtn.BackgroundColor3 = Color3.fromRGB(0, 120, 215)
        sendBtn.Text = "Send"
        sendBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
        sendBtn.Font = Enum.Font.GothamBold
        sendBtn.TextSize = 11
        sendBtn.BorderSizePixel = 0
        sendBtn.Visible = false
        sendBtn.Parent = row
    end
    sendBtn.AnchorPoint = Vector2.new(1, 0)
    sendBtn.Size = UDim2.fromOffset(40, 24)
    sendBtn.Position = UDim2.new(1, -90, 0, 6)
    row:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        sendBtn.Position = UDim2.new(1, -90, 0, 6)
    end)
    sendBtn.Activated:Connect(function()
        local text = box.Text
        if text ~= "" then
            box.Text = ""
            self:send(text)
        end
    end)
    if group then
        local function followSend()
            sendBtn.BackgroundTransparency = math.min(group.BackgroundTransparency, 0.4)
            sendBtn.BackgroundColor3 = Color3.fromRGB(0, 120, 215)
        end
        pcall(followSend)
        group:GetPropertyChangedSignal("BackgroundTransparency"):Connect(followSend)
        group:GetPropertyChangedSignal("BackgroundColor3"):Connect(followSend)
    end

    self.hiddenSend = sendBtn

    btn.Activated:Connect(function()
        if self.dialog then
            local alive = self.dialog.gui ~= nil
            self.dialog:close()
            self.dialog = nil
            if alive then
                return
            end
        end
        self:openFileDialog()
    end)
end

function HiddenChat:openFileDialog()
    local F = loadM("FILE_EXPLORER_SRC", "HiddenChannelProject/HIDDEN-CHAT/file_explorer.luau")
    if not F then
        return nil, "explorer_missing"
    end
    if F.active and F.active.gui then
        self.dialog = F.active
        return self.dialog
    end
    if self.dialog and self.dialog.gui then
        self.dialog:close()
    end
    self.dialog = F.OpenFileDialog({ "All", ".luau", ".txt", ".json", ".png" }, function(path)
        self.dialog = nil
        self:attachFile(path)
    end)
    return self.dialog
end

function HiddenChat:attachFile(path)
    if type(path) == "string" and path:sub(1, 4) == "URL:" then
        return self:attachUrl(path:sub(5))
    end
    local ok, src = pcall(readfile, path)
    if not ok or type(src) ~= "string" then
        self:postMessage("System", "read failed: " .. tostring(path))
        return nil, "read_failed"
    end
    local loader = loadstring(src)
    if not loader then
        self:postMessage("System", "compile failed: " .. tostring(path))
        return nil, "compile_failed"
    end
    local ok2, spec = pcall(loader)
    if not ok2 or type(spec) ~= "table" or type(spec.strips) ~= "table" then
        self:postMessage("System", "bad spec: " .. tostring(path))
        return nil, "bad_spec"
    end
    if not self.ws then
        return nil, "no_ws"
    end
    local header = string.format("%d;%d;%d;%d;%s",
        spec.width or 0, spec.height or 0, spec.strip or 8,
        #(spec.palette or {}), table.concat(spec.palette or {}, ","))
    local strips = table.concat(spec.strips or {}, "|")
    local name = game:GetService("Players").LocalPlayer.Name
    local serialized = header .. "\0" .. strips
    pcall(function() self:onImage(name .. "\0" .. serialized) end)
    return self.ws:sendZip("img_" .. name, serialized)
end

function HiddenChat:attachUrl(url)
    if type(url) ~= "string" or not url:match("^https?://") then
        return nil, "bad_url"
    end
    if not self.ws then
        return nil, "no_ws"
    end
    local name = game:GetService("Players").LocalPlayer.Name
    self:postMessage(name, "[image url] " .. url)
    local frame = self:renderImageUrl(name, url)
    return self.ws:send("R\0" .. name .. "\0" .. url), frame
end

function HiddenChat:onImageUrl(payload)
    local name, url = string.match(payload, "^([^\0]*)\0(.*)$")
    if url then
        self:renderImageUrl(name, url)
    end
end

function HiddenChat:renderImageUrl(name, url)
    local A = cloneref(game:GetService("AssetService"))
    local ok, editable = pcall(function()
        return A:CreateEditableImageFromDownloadAsync(url)
    end)
    if not ok or not editable then
        self:postMessage(name or "System", "[image] download failed")
        return nil
    end
    local frame = Instance.new("Frame")
    frame.Name = "HiddenChatImageUrl"
    frame.Size = UDim2.new(1, 0, 0, 206)
    frame.BackgroundTransparency = 1
    frame.Parent = self.scrollView
    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, 0, 0, 18)
    title.BackgroundTransparency = 1
    title.Text = "[image] " .. tostring(name or "?")
    title.TextColor3 = Color3.fromRGB(160, 160, 180)
    title.Font = Enum.Font.GothamBold
    title.TextSize = 12
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = frame
    local img = Instance.new("ImageLabel")
    img.Name = "Image"
    local sz = editable.Size
    local scale = math.min(180 / math.max(1, sz.X), 180 / math.max(1, sz.Y))
    img.Size = UDim2.fromOffset(math.max(1, sz.X * scale), math.max(1, sz.Y * scale))
    img.Position = UDim2.fromOffset(8, 20)
    img.BackgroundTransparency = 1
    img.ScaleType = Enum.ScaleType.Fit
    pcall(function() img.ResampleMode = Enum.ResamplerMode.Pixelated end)
    pcall(function() img.ImageContent = Content.fromObject(editable) end)
    img.Parent = frame
    local preview = Instance.new("TextButton")
    preview.Name = "Preview"
    preview.Size = UDim2.fromOffset(56, 18)
    preview.Position = UDim2.fromOffset(8 + img.Size.X.Offset + 6, 20 + math.max(0, (img.Size.Y.Offset - 18) / 2))
    preview.BackgroundColor3 = Color3.fromRGB(0, 120, 215)
    preview.BorderSizePixel = 0
    preview.Text = "Preview"
    preview.TextColor3 = Color3.new(1, 1, 1)
    preview.Font = Enum.Font.GothamBold
    preview.TextSize = 11
    preview.Parent = frame
    preview.Activated:Connect(function()
        self:openImagePreview(editable, w, h)
    end)
    frame.Size = UDim2.new(1, 0, 0, 26 + img.Size.Y.Offset)
    self.scrollView.CanvasPosition = Vector2.new(0, self.scrollView.AbsoluteCanvasSize.Y + 500)
    return frame
end
local Hex = loadM("HEX_SRC", "HiddenChannelProject/MICUP-TTS/hex.luau")
function HiddenChat:onImage(payload)
    if self.settings and self.settings.images == false then
        return
    end
    if type(payload) ~= "string" then
        return
    end
    local name, header, stripData = string.match(payload, "^([^\0]*)\0([^\0]*)\0(.*)$")
    if not header then
        return
    end
    local w, h, s, palN, colors = string.match(header, "^(%d+);(%d+);(%d+);(%d+);(.*)$")
    if not w then
        return
    end
    w, h = tonumber(w), tonumber(h)
    local palette = {}
    for c in string.gmatch(colors or "", "[^,]+") do
        palette[#palette + 1] = c
    end
    local A = cloneref(game:GetService("AssetService"))
    local ok, editable = pcall(function()
        return A:CreateEditableImage({ Size = Vector2.new(w, h) })
    end)
    if not ok or not editable then
        self:postMessage(name or "System", "[image] editable failed")
        return
    end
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
                local r = tonumber(col:sub(2, 3), 16) or 0
                local g = tonumber(col:sub(4, 5), 16) or 0
                local b = tonumber(col:sub(6, 7), 16) or 0
                local a = tonumber(col:sub(8, 9), 16) or 255
                buffer.writeu8(buf, idx, r); idx = idx + 1
                buffer.writeu8(buf, idx, g); idx = idx + 1
                buffer.writeu8(buf, idx, b); idx = idx + 1
                buffer.writeu8(buf, idx, a); idx = idx + 1
            end
        end
    end
    pcall(function()
        editable:WritePixelsBuffer(Vector2.new(0, 0), Vector2.new(w, h), buf)
    end)
    local frame = Instance.new("Frame")
    frame.Name = "HiddenChatImage"
    frame.Size = UDim2.new(1, 0, 0, 18)
    frame.BackgroundTransparency = 1
    frame.Parent = self.scrollView
    local toggle = Instance.new("TextButton")
    toggle.Name = "ImageToggle"
    toggle.Size = UDim2.new(1, 0, 0, 18)
    toggle.BackgroundTransparency = 1
    toggle.Text = tostring(name or "?") .. ": [Image]"
    toggle.TextColor3 = Color3.fromRGB(225, 225, 235)
    toggle.Font = Enum.Font.Gotham
    toggle.TextSize = 14
    toggle.TextXAlignment = Enum.TextXAlignment.Left
    toggle.Parent = frame
    local img = Instance.new("ImageLabel")
    img.Name = "Image"
    local scale = math.min(180 / math.max(1, w), 180 / math.max(1, h))
    local imgW = math.max(1, w * scale)
    local imgH = math.max(1, h * scale)
    img.Size = UDim2.fromOffset(imgW, imgH)
    img.Position = UDim2.fromOffset(8, 20)
    img.BackgroundTransparency = 1
    img.ScaleType = Enum.ScaleType.Fit
    img.Visible = false
    pcall(function() img.ResampleMode = Enum.ResamplerMode.Pixelated end)
    pcall(function() img.ImageContent = Content.fromObject(editable) end)
    img.Parent = frame
    local opened = false
    toggle.Activated:Connect(function()
        opened = not opened
        img.Visible = opened
        frame.Size = UDim2.new(1, 0, 0, opened and (22 + imgH) or 18)
        toggle.Text = tostring(name or "?") .. (opened and ": [Image -]" or ": [Image]")
    end)
    self.scrollView.CanvasPosition = Vector2.new(0, self.scrollView.AbsoluteCanvasSize.Y + 500)
end
function HiddenChat:openImagePreview(editable, w, h)
    local app = self:ensureOverlay() or game:GetService("CoreGui")
    local old = app:FindFirstChild("HiddenImagePreview")
    if old then
        old:Destroy()
    end
    local win = Instance.new("Frame")
    win.Name = "HiddenImagePreview"
    win.Size = UDim2.fromOffset(420, 470)
    win.Position = UDim2.new(0.5, -210, 0.5, -235)
    win.BackgroundColor3 = Color3.fromRGB(24, 24, 28)
    win.BorderSizePixel = 1
    win.BorderColor3 = Color3.fromRGB(60, 60, 70)
    win.ZIndex = 52
    win.Parent = app
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = win
    local bar = Instance.new("Frame")
    bar.Name = "Bar"
    bar.Size = UDim2.new(1, 0, 0, 26)
    bar.BackgroundColor3 = Color3.fromRGB(40, 40, 48)
    bar.BorderSizePixel = 0
    bar.Parent = win
    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -40, 1, 0)
    title.Position = UDim2.fromOffset(10, 0)
    title.BackgroundTransparency = 1
    title.Text = "Image Preview " .. tostring(w) .. "x" .. tostring(h)
    title.TextColor3 = Color3.fromRGB(220, 220, 230)
    title.Font = Enum.Font.GothamBold
    title.TextSize = 13
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = bar
    local close = Instance.new("TextButton")
    close.Size = UDim2.fromOffset(22, 20)
    close.Position = UDim2.new(1, -26, 0, 3)
    close.BackgroundColor3 = Color3.fromRGB(200, 48, 48)
    close.Text = "X"
    close.TextColor3 = Color3.new(1, 1, 1)
    close.Font = Enum.Font.GothamBold
    close.TextSize = 12
    close.BorderSizePixel = 0
    close.Parent = bar
    close.Activated:Connect(function()
        win:Destroy()
    end)
    local img = Instance.new("ImageLabel")
    img.Name = "BigImage"
    img.Size = UDim2.new(1, -20, 1, -46)
    img.Position = UDim2.fromOffset(10, 32)
    img.BackgroundTransparency = 1
    img.ScaleType = Enum.ScaleType.Fit
    pcall(function() img.ResampleMode = Enum.ResamplerMode.Pixelated end)
    pcall(function() img.ImageContent = Content.fromObject(editable) end)
    img.Parent = win
    local dragging, start, origin = false, nil, nil
    bar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            start = input.Position
            origin = win.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                end
            end)
        end
    end)
    bar.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - start
            win.Position = UDim2.new(origin.X.Scale, origin.X.Offset + delta.X, origin.Y.Scale, origin.Y.Offset + delta.Y)
        end
    end)
    return win
end
function HiddenChat:findUI()
    local ok, ec = pcall(function()
        return game:GetService("CoreGui"):WaitForChild("ExperienceChat", 5)
    end)
    if not ok or not ec then
        return nil, "experience_chat_missing"
    end
    local ok2, native = pcall(function()
        return ec:WaitForChild("appLayout", 5)
            :WaitForChild("chatWindow", 5)
            :WaitForChild("contentFrame", 5)
            :WaitForChild("scrollingView", 5)
            :WaitForChild("bottomLockedScrollView", 5)
            :WaitForChild("scrollView", 5)
    end)
    if not ok2 or not native then
        return nil, "scroll_view_missing"
    end
    self.root = ec
    self.nativeScroll = native

    for _, c in ipairs(native.Parent:GetChildren()) do
        if c.Name == "ttsScrollView" then
            pcall(function() c:Destroy() end)
        end
    end
    local ok3, tts = pcall(function()
        local clone = native:Clone()
        clone.Name = "ttsScrollView"
        clone:ClearAllChildren()
        clone.Visible = false
        clone.Parent = native.Parent
        return clone
    end)
    if not ok3 or not tts then
        return nil, "tts_scroll_failed"
    end
    local list = Instance.new("UIListLayout")
    list.Name = "MessageLayout"
    list.Padding = UDim.new(0, 2)
    list.SortOrder = Enum.SortOrder.LayoutOrder
    list.Parent = tts
    self.listLayout = list
    pcall(function()
        tts.ScrollBarThickness = 6
        tts.ScrollBarImageColor3 = Color3.fromRGB(80, 80, 88)
        tts.ScrollBarImageTransparency = 0.1
        tts.BackgroundColor3 = Color3.fromRGB(30, 30, 33)
        tts.BackgroundTransparency = 0.1
        tts.BorderSizePixel = 0
    end)
    self.scrollView = tts

    for _, child in ipairs(native:GetChildren()) do
        if child:FindFirstChild("TextMessage") then
            self.templates[#self.templates + 1] = child
        end
    end
    if #self.templates == 0 then
        for _, child in ipairs(native:GetChildren()) do
            if child.ClassName == "Frame" then
                self.templates[#self.templates + 1] = child
            end
        end
    end
    return self
end

function HiddenChat:setupChannel()
    local ok, cc = pcall(function()
        return self.root:FindFirstChild("appLayout")
            :FindFirstChild("channelBar")
            :FindFirstChild("HorizontalBar")
            :FindFirstChild("ContentContainer")
    end)
    if not ok or not cc then
        return
    end
    local base = nil
    for _, child in ipairs(cc:GetChildren()) do
        local tab = child:FindFirstChild("ChannelTab")
        local label = tab and tab:FindFirstChild("TextLabel")
        if label and label.Text == "Global" then
            base = child
            break
        end
    end
    local existing = cc:FindFirstChild("Hidden") or cc:FindFirstChild("TTS")
    if not existing and base then
        local ok2, tab = pcall(function()
            local c = base:Clone()
            c.Name = "Hidden"
            local t = c:FindFirstChild("ChannelTab")
            local label = t and t:FindFirstChild("TextLabel")
            if label then
                label.Text = "Hidden"
                label.RichText = false
            end
            local hl = t and t:FindFirstChild("Highlight")
            if not hl and t then
                hl = Instance.new("Frame")
                hl.Name = "Highlight"
                hl.Size = UDim2.new(1, 0, 0, 2)
                hl.Position = UDim2.new(0, 0, 1, -2)
                hl.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
                hl.BorderSizePixel = 0
                hl.Visible = false
                hl.Parent = t
            end
            c.Parent = cc
            return c
        end)
        if ok2 and tab then
            existing = tab
        end
    end
    if not existing then
        return
    end
    self.tab = existing
    local own = existing:FindFirstChild("HiddenHighlight")
    if not own then
        own = Instance.new("Frame")
        own.Name = "HiddenHighlight"
        own.Size = UDim2.new(1.02547765, 0, 0, 4)
        own.Position = UDim2.new(0, 0, 1, -4)
        own.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        own.BackgroundTransparency = 0
        own.BorderSizePixel = 0
        own.Visible = false
        own.Parent = existing
    end
    pcall(function()
        own.Size = UDim2.new(1.02547765, 0, 0, 4)
        own.Position = UDim2.new(0, 0, 1, -4)
        own.BackgroundTransparency = 0
    end)
    self.ownHighlight = own
    pcall(function() existing.Name = "Hidden" end)
    local t0 = existing:FindFirstChild("ChannelTab")
    local l0 = t0 and t0:FindFirstChild("TextLabel")
    if l0 and l0.Text ~= "Hidden" then
        l0.Text = "Hidden"
        l0.RichText = false
    end
    local refTab = cc:FindFirstChild("1") or cc:FindFirstChild("2")
    local refTabBtn = refTab and refTab:FindFirstChild("ChannelTab")
    local refLabel = refTabBtn and refTabBtn:FindFirstChild("TextLabel")
    if l0 and refLabel then
        local function syncTab()
            pcall(function()
                l0.TextTransparency = (refLabel.TextTransparency >= 0.99 and 0 or refLabel.TextTransparency)
                l0.TextStrokeTransparency = (refLabel.TextStrokeTransparency >= 0.99 and 0.7 or refLabel.TextStrokeTransparency)
            end)
        end
        syncTab()
        refLabel:GetPropertyChangedSignal("TextTransparency"):Connect(syncTab)
        refLabel:GetPropertyChangedSignal("TextStrokeTransparency"):Connect(syncTab)
    end
    local srcDot = cc:FindFirstChild("2")
    srcDot = srcDot and srcDot:FindFirstChild("ChannelTab")
    srcDot = srcDot and srcDot:FindFirstChild("TextLabel")
    srcDot = srcDot and srcDot:FindFirstChild("UnreadDot")
    local srcCorner = srcDot and srcDot:FindFirstChild("UICorner")
    if l0 and not l0:FindFirstChild("UnreadDot") then
        local dot = Instance.new("Frame")
        dot.Name = "UnreadDot"
        dot.Size = UDim2.fromOffset(6, 6)
        dot.Position = UDim2.new(1, -2, 0, 2)
        dot.BackgroundColor3 = Color3.fromRGB(0, 170, 255)
        dot.Visible = false
        dot.Parent = l0
        if srcCorner then
            local corner = srcCorner:Clone()
            corner.Parent = dot
        else
            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(1, 0)
            corner.Parent = dot
        end
        self.ownUnread = dot
    end
    local layout = cc:FindFirstChild("UIListLayout") or cc:FindFirstChild("$layout")
    if layout then
        pcall(function() layout.Enabled = false end)
    end
    local function arrange()
        local tabs = {}
        for _, child in ipairs(cc:GetChildren()) do
            if child:IsA("Frame") and child:FindFirstChild("ChannelTab") then
                tabs[#tabs + 1] = child
            end
        end
        local w = cc.AbsoluteSize.X / math.max(1, #tabs)
        for i, tab in ipairs(tabs) do
            pcall(function()
                tab.Position = UDim2.fromOffset((i - 1) * w, 0)
                tab.Size = UDim2.new(0, w - 1, 1, 0)
            end)
        end
    end
    pcall(arrange)
    cc:GetPropertyChangedSignal("AbsoluteSize"):Connect(arrange)
    if not self._ccWatcher then
        self._ccWatcher = cc.ChildAdded:Connect(function(child)
            task.defer(function()
                if not self.tab or not self.tab.Parent then
                    self:setupChannel()
                    self:setChannel(self.channel)
                end
            end)
        end)
    end
    local button = existing:FindFirstChild("ChannelTab")
    local hl = button and button:FindFirstChild("Highlight")
    if button and not hl then
        hl = Instance.new("Frame")
        hl.Name = "Highlight"
        hl.Size = UDim2.new(1, 0, 0, 2)
        hl.Position = UDim2.new(0, 0, 1, -2)
        hl.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        hl.BorderSizePixel = 0
        hl.Visible = false
        hl.Parent = button
    end
    if button then
        button.Activated:Connect(function()
            self:setChannel("TTS")
        end)
    end
    for _, child in ipairs(cc:GetChildren()) do
        if child ~= existing then
            local b = child:FindFirstChild("ChannelTab")
            if b then
                b.Activated:Connect(function()
                    self:setChannel("Here")
                end)
            end
        end
    end
end

function HiddenChat:ensureMenu(top, dots)
    if not top then
        return
    end
    local btn = top:FindFirstChild("HiddenChatMenu")
    if not btn then
        btn = Instance.new("TextButton")
        btn.Name = "HiddenChatMenu"
        btn.Size = UDim2.fromOffset(28, 24)
        btn.Position = UDim2.new(1, -32, 0, 2)
        btn.BackgroundColor3 = Color3.fromRGB(45, 45, 52)
        btn.BackgroundTransparency = 0.3
        btn.BorderSizePixel = 0
        btn.Text = "..."
        btn.TextColor3 = Color3.fromRGB(234, 234, 240)
        btn.Font = Enum.Font.GothamBold
        btn.TextSize = 14
        btn.Parent = top
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 6)
        corner.Parent = btn
    end
    self.menuBtn = btn
    btn.Visible = (self.channel == "Hidden") or (self.channel == "TTS")

    local drop = top:FindFirstChild("HiddenChatMenuDrop")
    if not drop then
        drop = Instance.new("Frame")
        drop.Name = "HiddenChatMenuDrop"
        drop.Size = UDim2.fromOffset(130, 64)
        drop.Position = UDim2.new(1, -134, 0, 30)
        drop.BackgroundColor3 = Color3.fromRGB(28, 28, 32)
        drop.BorderSizePixel = 1
        drop.BorderColor3 = Color3.fromRGB(60, 60, 70)
        drop.Visible = false
        drop.Parent = top
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 8)
        corner.Parent = drop
        local layout = Instance.new("UIListLayout")
        layout.Padding = UDim.new(0, 2)
        layout.Parent = drop
        local pad = Instance.new("UIPadding")
        pad.PaddingTop = UDim.new(0, 4)
        pad.PaddingBottom = UDim.new(0, 4)
        pad.PaddingLeft = UDim.new(0, 4)
        pad.PaddingRight = UDim.new(0, 4)
        pad.Parent = drop
    end
    self.menuDrop = drop

    if not self._menuBound then
        self._menuBound = true
        btn.Activated:Connect(function()
            if self.menuDrop then
                self.menuDrop.Visible = not self.menuDrop.Visible
            end
        end)
        local oldReport = drop:FindFirstChild("Report")
        if oldReport then
            oldReport:Destroy()
        end
        pcall(function() drop.Size = UDim2.fromOffset(130, 34) end)
        for _, name in ipairs({ "Settings" }) do
            local item = drop:FindFirstChild(name)
            if not item then
                item = Instance.new("TextButton")
                item.Name = name
                item.Size = UDim2.new(1, 0, 0, 26)
                item.BackgroundColor3 = Color3.fromRGB(40, 40, 46)
                item.BorderSizePixel = 0
                item.Text = name
                item.TextColor3 = Color3.fromRGB(234, 234, 240)
                item.Font = Enum.Font.Gotham
                item.TextSize = 12
                item.Parent = drop
                local corner = Instance.new("UICorner")
                corner.CornerRadius = UDim.new(0, 5)
                corner.Parent = item
            end
            item.Activated:Connect(function()
                self:openSettings()
                if self.menuDrop then
                    self.menuDrop.Visible = false
                end
            end)
        end
    end
end

function HiddenChat:saveSettings()
    getgenv()["HiddenChannel_Settings"] = self.settings
end

function HiddenChat:toggleSetting(key)
    if not self.settings then
        return
    end
    self.settings[key] = not self.settings[key]
    self:saveSettings()
    if self.settingsPanel then
        self:refreshSettings()
    end
    if key == "compact" then
        for _, msg in ipairs(self.scrollView:GetChildren()) do
            local tm = msg:FindFirstChild("TextMessage")
            local body = tm and tm:FindFirstChild("BodyText")
            if body then
                body.TextSize = self.settings.compact and 13 or 14
            end
        end
    end
end

local SETTING_DEFS = {
    { key = "compact", label = "Compact" },
    { key = "images", label = "Show Images" },
    { key = "safeMode", label = "Safe Mode" },
}

function HiddenChat:destroy()
    for _, key in ipairs({ "_watchdog", "_ccWatcher", "_fadeConn" }) do
        local conn = self[key]
        if conn then
            pcall(function() conn:Disconnect() end)
            self[key] = nil
        end
    end
    local app = self.root and self.root:FindFirstChild("appLayout")
    local row = app and app:FindFirstChild("chatInputRow")
    if row then
        for _, name in ipairs({ "HiddenChatAttach", "HiddenChatInput", "HiddenChatSend" }) do
            local inst = row:FindFirstChild(name)
            if inst then
                pcall(function() inst:Destroy() end)
            end
        end
    end
    if self.settingsPanel then
        pcall(function() self.settingsPanel:Destroy() end)
        self.settingsPanel = nil
    end
    local ov = self.root and self.root:FindFirstChild("HiddenOverlay")
    if ov then
        pcall(function() ov:Destroy() end)
    end
    if self.scrollView then
        pcall(function() self.scrollView:Destroy() end)
        self.scrollView = nil
    end
    if self.ws and self.ws.stop then
        pcall(function() self.ws:stop() end)
    end
    if getgenv().HiddenChatInstance == self then
        getgenv().HiddenChatInstance = nil
    end
end
function HiddenChat:ensureOverlay()
    if not self.root then
        return nil
    end
    local app = self.root:FindFirstChild("appLayout")
    if app then
        for _, name in ipairs({ "HiddenSettings", "HiddenImagePreview" }) do
            local stale = app:FindFirstChild(name)
            if stale then
                stale:Destroy()
            end
        end
    end
    local ov = self.root:FindFirstChild("HiddenOverlay")
    if not ov then
        ov = Instance.new("Frame")
        ov.Name = "HiddenOverlay"
        ov.Size = UDim2.fromScale(1, 1)
        ov.BackgroundTransparency = 1
        ov.BorderSizePixel = 0
        ov.ZIndex = 50
        ov.Parent = self.root
    end
    self.overlay = ov
    return ov
end

function HiddenChat:openSettings()
    local overlay = self:ensureOverlay()
    if not overlay then
        return
    end
    local old = overlay:FindFirstChild("HiddenSettings")
    if old then
        old:Destroy()
    end
    local app = self.root:FindFirstChild("appLayout")
    local cw = app and app:FindFirstChild("chatWindow")
    local px = cw and cw.AbsolutePosition.X or 8
    local py = cw and cw.AbsolutePosition.Y or 8
    local panel = Instance.new("Frame")
    panel.Name = "HiddenSettings"
    panel.Size = UDim2.fromOffset(210, 130)
    panel.Position = UDim2.fromOffset(px + 8, py + 30)
    panel.ZIndex = 51
    panel.BackgroundColor3 = Color3.fromRGB(28, 28, 32)
    panel.BorderSizePixel = 1
    panel.BorderColor3 = Color3.fromRGB(60, 60, 70)
    panel.Parent = overlay
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = panel
    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -30, 0, 20)
    title.Position = UDim2.fromOffset(8, 2)
    title.BackgroundTransparency = 1
    title.Text = "Settings"
    title.TextColor3 = Color3.fromRGB(234, 234, 240)
    title.Font = Enum.Font.GothamBold
    title.TextSize = 12
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = panel
    local close = Instance.new("TextButton")
    close.Size = UDim2.fromOffset(20, 18)
    close.Position = UDim2.new(1, -24, 0, 3)
    close.BackgroundColor3 = Color3.fromRGB(45, 45, 52)
    close.Text = "X"
    close.TextColor3 = Color3.fromRGB(234, 234, 240)
    close.Font = Enum.Font.GothamBold
    close.TextSize = 11
    close.BorderSizePixel = 0
    close.Parent = panel
    close.Activated:Connect(function()
        self.settingsPanel = nil
        panel:Destroy()
    end)
    local rows = Instance.new("Frame")
    rows.Name = "Rows"
    rows.Size = UDim2.new(1, -12, 1, -28)
    rows.Position = UDim2.fromOffset(6, 24)
    rows.BackgroundTransparency = 1
    rows.Parent = panel
    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 3)
    layout.Parent = rows
    self.settingsPanel = panel
    self:refreshSettings()
end

function HiddenChat:refreshSettings()
    local panel = self.settingsPanel
    if not panel then
        return
    end
    local rows = panel:FindFirstChild("Rows")
    if not rows then
        return
    end
    for _, child in ipairs(rows:GetChildren()) do
        if child:IsA("TextButton") then
            child:Destroy()
        end
    end
    for _, def in ipairs(SETTING_DEFS) do
        local on = self.settings[def.key] == true
        local item = Instance.new("TextButton")
        item.Name = def.key
        item.Size = UDim2.new(1, 0, 0, 26)
        item.BackgroundColor3 = on and Color3.fromRGB(40, 70, 50) or Color3.fromRGB(40, 40, 46)
        item.BorderSizePixel = 0
        item.Text = (on and "[x] " or "[ ] ") .. def.label
        item.TextColor3 = Color3.fromRGB(234, 234, 240)
        item.Font = Enum.Font.Gotham
        item.TextSize = 12
        item.TextXAlignment = Enum.TextXAlignment.Left
        item.Parent = rows
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 5)
        corner.Parent = item
        item.Activated:Connect(function()
            self:toggleSetting(def.key)
        end)
    end
end

local FILTER_WORDS = {
    "fuck", "shit", "bitch", "asshole", "cunt", "dick", "pussy",
    "бля", "хуй", "пизд", "ебан", "ебат", "сука", "пидор",
}

local function ireplace(text, word, repl)
    local lower = text:lower()
    local target = word:lower()
    local pos = 1
    local parts = {}
    while true do
        local s, e = lower:find(target, pos, true)
        if not s then
            break
        end
        parts[#parts + 1] = text:sub(pos, s - 1) .. repl
        pos = e + 1
    end
    parts[#parts + 1] = text:sub(pos)
    return table.concat(parts)
end

function HiddenChat:filterText(text)
    if not self.settings or not self.settings.safeMode then
        return text
    end
    local out = tostring(text)
    for _, word in ipairs(FILTER_WORDS) do
        out = ireplace(out, word, string.rep("*", #word))
    end
    return out
end

function HiddenChat:setChannel(name)
    if not self.tab or not self.tab.Parent then
        self:setupChannel()
    end
    self.channel = name
    local isTTS = (name == "Hidden") or (name == "TTS")
    if self.scrollView then
        self.scrollView.Visible = isTTS
    end
    if self.nativeScroll then
        self.nativeScroll.Visible = not isTTS
    end
    local cc = self.root and self.root:FindFirstChild("appLayout")
        and self.root.appLayout:FindFirstChild("channelBar")
        and self.root.appLayout.channelBar:FindFirstChild("HorizontalBar")
        and self.root.appLayout.channelBar.HorizontalBar:FindFirstChild("ContentContainer")
    if cc then
        for _, child in ipairs(cc:GetChildren()) do
            local t = child:FindFirstChild("ChannelTab")
            local hl = t and t:FindFirstChild("Highlight")
            if hl then
                hl.Visible = isTTS and (child == self.tab)
            end
        end
    end
    local app = self.root and self.root:FindFirstChild("appLayout")
    local row = app and app:FindFirstChild("chatInputRow")
    local fill = row and row:FindFirstChild("fillArea")
    local bar = fill and fill:FindFirstChild("chatInputBar")
    if bar then
        bar.Visible = not isTTS
    end
    local top = app and app:FindFirstChild("chatWindow")
    top = top and top:FindFirstChild("contentFrame")
    top = top and top:FindFirstChild("TopBanner")
    local dots = top and top:FindFirstChild("DotMenu")
    if dots then
        dots.Visible = not isTTS
    end
    pcall(function() self:ensureMenu(top, dots) end)
    if row then
        local fly = row:FindFirstChild("presetFlyOutWrapper")
        if fly then
            pcall(function() fly.Visible = not isTTS end)
        end
    end
    for _, c in ipairs(game:GetService("CoreGui"):GetChildren()) do
        local n = c.Name:lower()
        if n:find("quickword") or n:find("quick_word") or n:find("presetflyout") then
            pcall(function() c.Visible = not isTTS end)
        end
    end
    local function fade(target)
        local elements = { self.hiddenInput, self.hiddenSend }
        local attach = row and row:FindFirstChild("HiddenChatAttach")
        if attach then elements[#elements + 1] = attach end
        for _, e in ipairs(elements) do
            if e then
                local tween = game:GetService("TweenService")
                pcall(function()
                    tween:Create(e, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                        TextTransparency = target,
                    }):Play()
                end)
            end
        end
    end
    if isTTS then
        fade(0)
    else
        fade(1)
    end
    if self.hiddenInput then
        self.hiddenInput.Visible = isTTS
        if isTTS then
            task.defer(function() self.hiddenInput:CaptureFocus() end)
        end
    end
    if self.hiddenSend then
        self.hiddenSend.Visible = isTTS
    end
    local attach = row and row:FindFirstChild("HiddenChatAttach")
    if attach then
        attach.Visible = isTTS
    end
    if self.hiddenSend then
        self.hiddenSend.Visible = isTTS
    end
    if self.hiddenInput then
        self.hiddenInput.Visible = isTTS
    end
    if not isTTS then
        if self.settingsPanel then
            pcall(function() self.settingsPanel:Destroy() end)
            self.settingsPanel = nil
        end
        local ov = self.root and self.root:FindFirstChild("HiddenOverlay")
        local win = ov and ov:FindFirstChild("HiddenImagePreview")
        if win then
            pcall(function() win:Destroy() end)
        end
        if self.menuDrop then
            self.menuDrop.Visible = false
        end
    end
    if self.ownHighlight then
        self.ownHighlight.Visible = isTTS
        pcall(function()
            self.ownHighlight.Size = UDim2.new(1.02547765, 0, 0, 4)
            self.ownHighlight.Position = UDim2.new(0, 0, 1, -4)
            self.ownHighlight.BackgroundTransparency = 0
        end)
    end
    task.defer(function()
        if attach and attach.Parent then
            local current = self.root and self.root:FindFirstChild("appLayout")
            current = current and current:FindFirstChild("chatInputRow")
            if current and current ~= row then
                attach.Parent = current
                if self.hiddenSend then self.hiddenSend.Parent = current end
                if self.hiddenInput then self.hiddenInput.Parent = current end
            end
        end
    end)
end

function HiddenChat:postMessage(sender, text, color)
    if not self.scrollView or #self.templates == 0 then
        return nil, "no_template"
    end
    local tmpl = self.templates[(self.count % #self.templates) + 1]
    local ok, clone = pcall(function()
        return tmpl:Clone()
    end)
    if not ok or not clone then
        return nil, "clone_failed"
    end
    self.count = self.count + 1
    clone.Name = tostring(sender) .. "-" .. tostring(self.count)
    clone.LayoutOrder = self.count

    local tm = clone:FindFirstChild("TextMessage")
    local prefix = tm and tm:FindFirstChild("PrefixText")
    local body = tm and tm:FindFirstChild("BodyText")
    local button = tm and tm:FindFirstChild("TextMessageButton")

    local line = '<font color="' .. (color or colorFor(sender)) .. '">' .. tostring(sender) .. ':</font> ' .. tostring(text)
    if body then
        body.RichText = true
        body.Font = Enum.Font.Gotham
        body.TextSize = (self.settings and self.settings.compact == false) and 14 or 13
        body.TextWrapped = true
        body.TextXAlignment = Enum.TextXAlignment.Left
        body.TextYAlignment = Enum.TextYAlignment.Top
        body.TextColor3 = Color3.fromRGB(235, 235, 240)
        body.BackgroundTransparency = 1
        body.LineHeight = 1.0
        body.TextStrokeTransparency = 0.7
        body.Text = self:filterText(line)
        body.Position = UDim2.new(0, 6, 0, 0)
    end
    if prefix then
        prefix.Visible = false
    end
    if button and self.cbOnClick then
        button.Activated:Connect(function()
            self.cbOnClick(sender)
        end)
    end
    local full = tostring(sender) .. ": " .. tostring(text)
    local wrapped = math.max(1, math.ceil((#full * 7) / math.max(1, (self.scrollView and self.scrollView.AbsoluteSize.X or 260) - 14)))
    local height = 16 * wrapped + 2
    clone.Size = UDim2.new(1, 0, 0, height)
    clone.Parent = self.scrollView
    if body then
        body.Size = UDim2.new(1, -12, 0, 16 * wrapped)
    end
    self.scrollView.CanvasPosition = Vector2.new(0, self.scrollView.AbsoluteCanvasSize.Y + 500)
    if #self.log >= 200 then table.remove(self.log, 1) end
    self.log[#self.log + 1] = { sender = tostring(sender), text = tostring(text), ts = os.time() }
    local q = getgenv().queueonteleport or queue_on_teleport or (syn and syn.queue_on_teleport)
    if q and not self._teleportQueued then
        self._teleportQueued = true
        pcall(q, 'getgenv()["ttsScrollView"] = ' .. (function()
            local parts = {}
            for i = math.max(1, #self.log - 49), #self.log do
                local e = self.log[i]
                parts[#parts+1] = '{sender=' .. string.format('%q', e.sender) .. ',text=' .. string.format('%q', e.text) .. ',ts=' .. tostring(e.ts) .. '}'
            end
            return '{' .. table.concat(parts, ',') .. '}'
        end)())
    end
    return true, clone
end
function HiddenChat:onMessage(payload, source, player)
    if type(payload) ~= "string" then
        return
    end
    local sender, text
    if payload:sub(1, 2) == "1|" then
        sender, text = string.match(payload, "^1%|([^|]+)%|(.*)$")
    else
        sender, text = string.match(payload, "^([^\0]+)\0(.*)$")
    end
    if not sender then
        sender, text = "System", payload
    end
    source = source or "ws"
    local key = sender .. "\0" .. text
    local now = os.clock()
    if self.seen[key] and now - self.seen[key] < 1.5 then
        return
    end
    self.seen[key] = now
    if player and player.Name then
        sender = player.Name
    end
    self.lastSource[sender] = source
    self:postMessage(sender, text)
end

function HiddenChat:reply(text)
    local name = game:GetService("Players").LocalPlayer.Name
    local source = self.lastSource[name] or (self.ws and "ws") or (self.anim and "anim") or "ws"
    return self:send(text, source)
end

function HiddenChat:send(text, preferred)
    local name = game:GetService("Players").LocalPlayer.Name
    self:postMessage(name, tostring(text))
    local order = {}
    if preferred == "anim" then
        order = { "anim", "ws" }
    else
        order = { "ws", "anim" }
    end
    for _, channel in ipairs(order) do
        if channel == "ws" and self.ws then
            local ok = self.ws:send("M\0" .. name .. "\0" .. tostring(text))
            if ok then
                return ok
            end
        elseif channel == "anim" and self.anim then
            return self.anim:sendAsync(tostring(text))
        end
    end
    return nil, "no_channel"
end

function HiddenChat:clear()
    if not self.scrollView then
        return
    end
    for _, child in ipairs(self.scrollView:GetChildren()) do
        if child:FindFirstChild("TextMessage") then
            child:Destroy()
        end
    end
end

return HiddenChat
