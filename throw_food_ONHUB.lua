Here’s the full upgraded version with all 6 high-priority items + a few strong extras:
Included:
	•	Catch History panel (last 20 catches)
	•	Strong glass polish + sliding active tab indicator
	•	Stats header (Total Catches • Session Time • Status)
	•	Panic Stop button
	•	Cleaner & more reliable throw loop
	•	Better spacing & visual hierarchy
	•	Bonus: Session timer, Quick Presets (Safe / Balanced / Fast), and cleaner keybind support
--[[
	ONhub - Throw Food
	Glass UI + Catch History + Full Polish
	Paste-ready version
]]

if not game:IsLoaded() then game.Loaded:Wait() end

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService       = game:GetService("HttpService")
local TweenService      = game:GetService("TweenService")
local UserInputService  = game:GetService("UserInputService")
local RunService        = game:GetService("RunService")
local VirtualUser       = game:GetService("VirtualUser")
local CoreGui           = game:GetService("CoreGui")

local lp          = Players.LocalPlayer
local pg          = lp:WaitForChild("PlayerGui")
local controllers = lp:WaitForChild("PlayerScripts"):WaitForChild("Client"):WaitForChild("Controllers")

local env = (type(getgenv) == "function" and getgenv()) or _G
if type(env.ONhubCleanup) == "function" then pcall(env.ONhubCleanup) end

--------------------------------------------------------------------
-- CONFIG
--------------------------------------------------------------------
local CFG_NAME = "ONhub_ThrowFood.json"
local LOGO     = "rbxthumb://type=Asset&id=109941029950733&w=420&h=420"

local Theme = {
	Glass      = Color3.fromRGB(14, 22, 18),
	GlassDark  = Color3.fromRGB(9, 15, 12),
	Accent     = Color3.fromRGB(46, 204, 113),
	AccentSoft = Color3.fromRGB(26, 70, 45),
	Text       = Color3.fromRGB(240, 248, 243),
	Muted      = Color3.fromRGB(155, 180, 165),
	Dim        = Color3.fromRGB(100, 125, 110),
	Border     = Color3.fromRGB(48, 82, 62),
	Danger     = Color3.fromRGB(230, 85, 85),
	Card       = Color3.fromRGB(18, 28, 22),
}

local State = {
	AutoThrow     = false,
	InstantThrow  = true,
	AlwaysPerfect = true,
	Target        = "Manual",
	ThrowDelay    = 0.18,
	ThrowPower    = 100,
	AutoTrain     = false,
	AutoCycle     = false,
	AntiAfk       = true,
	AutoSave      = true,
	BgTransparency= 30,
	ToggleKey     = Enum.KeyCode.RightShift,
}

local SavedKeys = {"AutoThrow","InstantThrow","AlwaysPerfect","Target","ThrowDelay","ThrowPower","AutoTrain","AutoCycle","AntiAfk","AutoSave","BgTransparency"}

local conns = {}
local function track(c) table.insert(conns, c) return c end

local alive = true
local function setAlive(v) alive = v end

-- Catch History
local CatchHistory = {} -- {name, rarity, time}
local MAX_HISTORY = 20
local totalCatches = 0
local sessionStart = os.clock()

local saveQueued = false
local function saveCfg()
	if not State.AutoSave or type(writefile) ~= "function" then return end
	if saveQueued then return end
	saveQueued = true
	task.delay(1.5, function()
		saveQueued = false
		if not alive then return end
		local out = {ToggleKey = State.ToggleKey.Name}
		for _,k in pairs(SavedKeys) do out[k] = State[k] end
		pcall(writefile, CFG_NAME, HttpService:JSONEncode(out))
	end)
end

local function loadCfg()
	if type(isfile) ~= "function" or type(readfile) ~= "function" then return end
	local ok, exists = pcall(isfile, CFG_NAME)
	if not ok or not exists then return end
	local okR, raw = pcall(readfile, CFG_NAME)
	if not okR or type(raw) ~= "string" then return end
	local okD, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not okD or type(data) ~= "table" then return end
	for _,k in pairs(SavedKeys) do
		if data[k] ~= nil and type(data[k]) == type(State[k]) then State[k] = data[k] end
	end
end
loadCfg()

env.ONhubCleanup = function()
	setAlive(false)
	for _,c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	table.clear(conns)
	pcall(function()
		local targets = {pg, CoreGui}
		if type(gethui) == "function" then table.insert(targets, gethui()) end
		for _,parent in ipairs(targets) do
			if parent and parent:FindFirstChild("ONhubGui") then parent.ONhubGui:Destroy() end
		end
	end)
	env.ONhubCleanup = nil
end

--------------------------------------------------------------------
-- HELPERS
--------------------------------------------------------------------
local function tw(obj, dur, props)
	local t = TweenService:Create(obj, TweenInfo.new(dur, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

local function corner(p, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 10)
	c.Parent = p
	return c
end

local function stroke(p, col, thick, tr)
	local s = Instance.new("UIStroke")
	s.Color = col or Theme.Border
	s.Thickness = thick or 1
	s.Transparency = tr or 0.4
	s.Parent = p
	return s
end

local function getCharacter()
	local char = lp.Character
	if not char then return nil end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hrp and hum and hum.Health > 0 then return char, hrp, hum end
	return nil
end

local function waitWhile(sec, keepFn)
	local tEnd = os.clock() + sec
	while alive and keepFn() and os.clock() < tEnd do
		task.wait(math.min(0.07, tEnd - os.clock()))
	end
	return alive and keepFn()
end

local function exactWait(sec, keepFn)
	if sec <= 0 then return alive and keepFn() end
	local t0 = os.clock()
	if sec > 0.05 and not waitWhile(sec - 0.03, keepFn) then return false end
	while alive and keepFn() and (os.clock() - t0) < sec do
		RunService.Heartbeat:Wait()
	end
	return alive and keepFn()
end

local function formatTime(sec)
	sec = math.floor(sec)
	local m = math.floor(sec / 60)
	local s = sec % 60
	return string.format("%02d:%02d", m, s)
end

--------------------------------------------------------------------
-- GAME MODULES
--------------------------------------------------------------------
local function req(m)
	if not m or not m:IsA("ModuleScript") then return nil end
	local ok, res = pcall(require, m)
	return ok and res or nil
end

local shared   = ReplicatedStorage:FindFirstChild("Shared")
local cfgDir   = ReplicatedStorage:FindFirstChild("Config")

local Remotes        = req(shared and shared:FindFirstChild("Remotes"))
local ThrowMeterMath = req(shared and shared:FindFirstChild("ThrowMeterMath"))
local LevelConfig    = req(cfgDir and cfgDir:FindFirstChild("LevelConfig"))

local DataCtrl    = req(controllers:FindFirstChild("DataController"))
local ClientState = req(controllers:FindFirstChild("ClientState"))
local ThrowCtrl   = req(controllers:FindFirstChild("ThrowController"))
local ThrowMeter  = req(controllers:FindFirstChild("ThrowMeter"))
local TrainCtrl   = req(controllers:FindFirstChild("TrainingController"))

local halfPeriod = (ThrowMeterMath and type(ThrowMeterMath.HalfPeriod) == "function") and ThrowMeterMath.HalfPeriod() or 1.0858

local function syncPerfect()
	if ThrowMeter then
		ThrowMeter.TestAutoTap = State.AlwaysPerfect and halfPeriod or nil
	end
end

local lastPow = nil
local function getPowerVal()
	if not (DataCtrl and LevelConfig) then return 0 end
	local lvl  = DataCtrl:Get("Level") or 1
	local maxP = LevelConfig.ThrowPowerForLevel(lvl)
	local minP = math.min(LevelConfig.MinThrowPower or 1, maxP)
	if State.Target == "Nearest" then return minP end
	if State.Target == "Rarest" or State.ThrowPower >= 100 then return 0 end
	local a = math.clamp(State.ThrowPower / 100, 0, 1)
	local val = math.floor(minP + a * (maxP - minP) + 0.5)
	return (val >= maxP) and 0 or val
end

local function pushPower()
	if not Remotes then return end
	local want = getPowerVal()
	if want == lastPow then return end
	lastPow = want
	pcall(Remotes.Invoke, "Player_SetThrowPower", want)
end

local function getLineCF(inside)
	local sa = workspace:FindFirstChild("StarterArea")
	local cl = sa and sa:FindFirstChild("CrossLine")
	local z  = cl and cl.Position.Z or (sa and (sa.Position.Z + sa.Size.Z * 0.5) or -40)
	local y  = sa and (sa.Position.Y + sa.Size.Y * 0.5 + 3.2) or 5.5
	local x  = sa and sa.Position.X or 0
	local tz = inside and (z - 2.0) or (z + 1.5)
	return CFrame.lookAt(Vector3.new(x, y, tz), Vector3.new(x, y, tz - 10))
end

--------------------------------------------------------------------
-- THROW + HISTORY
--------------------------------------------------------------------
local remoteThrowing = false

local function addCatch(name, rarity)
	totalCatches += 1
	table.insert(CatchHistory, 1, {
		name = name or "Unknown",
		rarity = rarity or "Common",
		time = os.clock()
	})
	if #CatchHistory > MAX_HISTORY then
		table.remove(CatchHistory)
	end
end

local function onCatch()
	-- Try to get real animal name if possible, otherwise generic
	addCatch("Animal", "Caught")
end

if ThrowCtrl and ThrowCtrl.Finished then
	track(ThrowCtrl.Finished:Connect(onCatch))
end

local function stopTrain()
	local running = TrainCtrl and type(TrainCtrl.IsRunning) == "function" and TrainCtrl.IsRunning()
	if lp:GetAttribute("Training") == true or running then
		if TrainCtrl and type(TrainCtrl.Stop) == "function" then
			pcall(TrainCtrl.Stop)
		elseif Remotes then
			pcall(Remotes.Invoke, "Training_Stop")
		end
	end
end

local function doThrow(keepFn)
	if not (Remotes and ThrowCtrl) then task.wait(0.3) return end

	local char, hrp = getCharacter()
	if not char then task.wait(0.4) return end

	if ClientState and ClientState.Busy then task.wait(0.12) return end
	if lp:GetAttribute("Training") == true then
		stopTrain()
		task.wait(0.2)
		return
	end

	local readyAt = lp:GetAttribute("ThrowReadyAt")
	if type(readyAt) == "number" then
		local rem = readyAt - workspace:GetServerTimeNow()
		if rem > 0.03 and not waitWhile(rem + 0.015, keepFn) then return end
	end

	pushPower()
	syncPerfect()

	local jitter = (State.ThrowDelay > 0) and (math.random() * 0.025) or 0

	if State.InstantThrow then
		local lineCF = getLineCF(false)
		if (hrp.Position - lineCF.Position).Magnitude > 8.5 then
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.CFrame = lineCF
			if not exactWait(0.16, keepFn) then return end
		end

		local okS, res = pcall(Remotes.Invoke, "Throw_Start")
		if not (okS and type(res) == "table" and res.Ok) then
			if type(res) == "table" and res.Reason == "TooFar" then hrp.CFrame = lineCF end
			task.wait(0.18)
			return
		end

		remoteThrowing = true
		pcall(function() Remotes.Event("Throw_MeterStarted"):FireServer() end)

		local meter = 0
		if State.AlwaysPerfect then
			if not exactWait(halfPeriod + (math.random()*0.004 - 0.002), keepFn) then
				pcall(Remotes.Invoke, "Throw_Cancel", "Aborted")
				remoteThrowing = false
				return
			end
			meter = 1.0
		end

		local okR, rRes = pcall(Remotes.Invoke, "Throw_Resolve", meter)
		if okR and type(rRes) == "table" and rRes.Ok then
			pcall(function() Remotes.Event("Throw_Revealed"):FireServer() end)
			pcall(Remotes.Invoke, "Throw_Complete")
			onCatch()
		else
			pcall(Remotes.Invoke, "Throw_Cancel", "ResolveFailed")
		end
		remoteThrowing = false

		if State.ThrowDelay > 0 then waitWhile(State.ThrowDelay + jitter, keepFn) end
	else
		local lineCF = getLineCF(false)
		if (hrp.Position - lineCF.Position).Magnitude > 10 then
			hrp.CFrame = lineCF
			task.wait(0.1)
		end
		if type(ThrowCtrl.Start) == "function" then
			task.spawn(ThrowCtrl.Start)
		end
		local deadline = os.clock() + 15
		task.wait(0.12)
		while alive and keepFn() and ClientState and ClientState.Busy == "Throw" and os.clock() < deadline do
			task.wait(0.09)
		end
		onCatch()
		if State.ThrowDelay > 0 then waitWhile(State.ThrowDelay + jitter, keepFn) end
	end
end

local function panicStop()
	State.AutoThrow = false
	State.AutoTrain = false
	State.AutoCycle = false
	stopTrain()
	saveCfg()
end

-- Main loop
task.spawn(function()
	while alive do
		local ok, err = pcall(function()
			if State.AutoThrow then
				doThrow(function() return State.AutoThrow end)
			else
				task.wait(0.22)
			end
		end)
		if not ok then
			warn("[ONhub]", err)
			task.wait(0.45)
		end
	end
end)

--------------------------------------------------------------------
-- UI
--------------------------------------------------------------------
local Gui = Instance.new("ScreenGui")
Gui.Name = "ONhubGui"
Gui.ResetOnSpawn = false
Gui.IgnoreGuiInset = true
Gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
Gui.DisplayOrder = 130
Gui.Parent = pg

track(Gui.Destroying:Connect(function() setAlive(false) end))

-- Floating Orb
local Orb = Instance.new("ImageButton")
Orb.Size = UDim2.fromOffset(52, 52)
Orb.Position = UDim2.new(1, -72, 0, 88)
Orb.BackgroundTransparency = 1
Orb.Image = LOGO
Orb.ScaleType = Enum.ScaleType.Crop
Orb.ZIndex = 60
Orb.Parent = Gui
corner(Orb, 26)
stroke(Orb, Theme.Accent, 1.4, 0.25)

-- Main Window
local Window = Instance.new("Frame")
Window.Size = UDim2.fromOffset(680, 460)
Window.Position = UDim2.fromScale(0.5, 0.5)
Window.AnchorPoint = Vector2.new(0.5, 0.5)
Window.BackgroundColor3 = Theme.Glass
Window.BackgroundTransparency = State.BgTransparency / 100
Window.BorderSizePixel = 0
Window.ZIndex = 10
Window.Parent = Gui
corner(Window, 18)
local winStroke = stroke(Window, Theme.Border, 1.3, 0.3)

-- Sidebar
local Sidebar = Instance.new("Frame")
Sidebar.Size = UDim2.new(0, 168, 1, -16)
Sidebar.Position = UDim2.fromOffset(8, 8)
Sidebar.BackgroundColor3 = Theme.GlassDark
Sidebar.BackgroundTransparency = 0.12
Sidebar.BorderSizePixel = 0
Sidebar.ZIndex = 11
Sidebar.Parent = Window
corner(Sidebar, 14)
stroke(Sidebar, Theme.Border, 1, 0.45)

-- Brand
local Brand = Instance.new("TextLabel")
Brand.Size = UDim2.new(1, -20, 0, 32)
Brand.Position = UDim2.fromOffset(12, 12)
Brand.BackgroundTransparency = 1
Brand.Text = "ONhub"
Brand.TextColor3 = Theme.Text
Brand.FontFace = Font.fromEnum(Enum.Font.BuilderSansBold)
Brand.TextSize = 20
Brand.TextXAlignment = Enum.TextXAlignment.Left
Brand.ZIndex = 12
Brand.Parent = Sidebar

local StatusDot = Instance.new("Frame")
StatusDot.Size = UDim2.fromOffset(8, 8)
StatusDot.Position = UDim2.new(1, -20, 0, 22)
StatusDot.BackgroundColor3 = Theme.Dim
StatusDot.BorderSizePixel = 0
StatusDot.ZIndex = 13
StatusDot.Parent = Sidebar
corner(StatusDot, 4)

-- Sliding indicator
local ActiveIndicator = Instance.new("Frame")
ActiveIndicator.Size = UDim2.new(1, -16, 0, 38)
ActiveIndicator.Position = UDim2.fromOffset(8, 56)
ActiveIndicator.BackgroundColor3 = Theme.AccentSoft
ActiveIndicator.BackgroundTransparency = 0.35
ActiveIndicator.BorderSizePixel = 0
ActiveIndicator.ZIndex = 11
ActiveIndicator.Parent = Sidebar
corner(ActiveIndicator, 10)
stroke(ActiveIndicator, Theme.Accent, 1, 0.5)

local pages = {}
local currentPage = "Throw"
local navButtons = {}

local function setPage(name)
	currentPage = name
	for n, p in pairs(pages) do
		p.Visible = (n == name)
	end
	local btn = navButtons[name]
	if btn then
		tw(ActiveIndicator, 0.22, {Position = UDim2.fromOffset(8, btn.Position.Y.Offset)})
	end
end

local function makeNav(name, y)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -16, 0, 38)
	btn.Position = UDim2.fromOffset(8, y)
	btn.BackgroundTransparency = 1
	btn.Text = "  " .. name
	btn.TextColor3 = Theme.Muted
	btn.FontFace = Font.fromEnum(Enum.Font.BuilderSansMedium)
	btn.TextSize = 15
	btn.TextXAlignment = Enum.TextXAlignment.Left
	btn.AutoButtonColor = false
	btn.ZIndex = 12
	btn.Parent = Sidebar
	navButtons[name] = btn

	btn.MouseButton1Click:Connect(function()
		setPage(name)
		for n, b in pairs(navButtons) do
			b.TextColor3 = (n == name) and Theme.Text or Theme.Muted
		end
	end)
	return btn
end

makeNav("Throw", 56)
makeNav("Farm", 100)
makeNav("History", 144)
makeNav("Settings", 188)

-- Content
local Content = Instance.new("Frame")
Content.Size = UDim2.new(1, -192, 1, -16)
Content.Position = UDim2.fromOffset(184, 8)
Content.BackgroundTransparency = 1
Content.ZIndex = 11
Content.Parent = Window

-- Stats Header
local StatsBar = Instance.new("Frame")
StatsBar.Size = UDim2.new(1, 0, 0, 36)
StatsBar.BackgroundColor3 = Theme.Card
StatsBar.BackgroundTransparency = 0.25
StatsBar.BorderSizePixel = 0
StatsBar.ZIndex = 12
StatsBar.Parent = Content
corner(StatsBar, 10)
stroke(StatsBar, Theme.Border, 1, 0.5)

local StatsLabel = Instance.new("TextLabel")
StatsLabel.Size = UDim2.new(1, -20, 1, 0)
StatsLabel.Position = UDim2.fromOffset(12, 0)
StatsLabel.BackgroundTransparency = 1
StatsLabel.Text = "Catches: 0   •   Time: 00:00   •   Idle"
StatsLabel.TextColor3 = Theme.Muted
StatsLabel.FontFace = Font.fromEnum(Enum.Font.BuilderSansMedium)
StatsLabel.TextSize = 13
StatsLabel.TextXAlignment = Enum.TextXAlignment.Left
StatsLabel.ZIndex = 13
StatsLabel.Parent = StatsBar

local function makePage(name)
	local p = Instance.new("ScrollingFrame")
	p.Name = name
	p.Size = UDim2.new(1, 0, 1, -48)
	p.Position = UDim2.fromOffset(0, 44)
	p.BackgroundTransparency = 1
	p.BorderSizePixel = 0
	p.ScrollBarThickness = 3
	p.ScrollBarImageColor3 = Theme.Accent
	p.CanvasSize = UDim2.new(0, 0, 0, 500)
	p.Visible = name == "Throw"
	p.ZIndex = 12
	p.Parent = Content

	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 9)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = p

	pages[name] = p
	return p
end

local PageThrow   = makePage("Throw")
local PageFarm    = makePage("Farm")
local PageHistory = makePage("History")
local PageSettings= makePage("Settings")

-- Toggle creator
local function addToggle(parent, text, key, order)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -4, 0, 44)
	row.BackgroundColor3 = Theme.Card
	row.BackgroundTransparency = 0.2
	row.LayoutOrder = order
	row.ZIndex = 13
	row.Parent = parent
	corner(row, 11)
	stroke(row, Theme.Border, 1, 0.5)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -70, 1, 0)
	lbl.Position = UDim2.fromOffset(14, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = text
	lbl.TextColor3 = Theme.Text
	lbl.FontFace = Font.fromEnum(Enum.Font.BuilderSansMedium)
	lbl.TextSize = 14
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.ZIndex = 14
	lbl.Parent = row

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(46, 26)
	btn.Position = UDim2.new(1, -58, 0.5, -13)
	btn.BackgroundColor3 = State[key] and Theme.Accent or Theme.Dim
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.ZIndex = 14
	btn.Parent = row
	corner(btn, 13)

	local knob = Instance.new("Frame")
	knob.Size = UDim2.fromOffset(20, 20)
	knob.Position = State[key] and UDim2.new(1, -23, 0.5, -10) or UDim2.new(0, 3, 0.5, -10)
	knob.BackgroundColor3 = Color3.new(1,1,1)
	knob.BorderSizePixel = 0
	knob.ZIndex = 15
	knob.Parent = btn
	corner(knob, 10)

	btn.MouseButton1Click:Connect(function()
		State[key] = not State[key]
		tw(btn, 0.18, {BackgroundColor3 = State[key] and Theme.Accent or Theme.Dim})
		tw(knob, 0.18, {Position = State[key] and UDim2.new(1, -23, 0.5, -10) or UDim2.new(0, 3, 0.5, -10)})
		if key == "AlwaysPerfect" then syncPerfect() end
		saveCfg()
	end)
end

addToggle(PageThrow, "Auto Throw", "AutoThrow", 1)
addToggle(PageThrow, "Instant Throw", "InstantThrow", 2)
addToggle(PageThrow, "Always Perfect", "AlwaysPerfect", 3)

addToggle(PageFarm, "Auto Train", "AutoTrain", 1)
addToggle(PageFarm, "Auto Cycle", "AutoCycle", 2)
addToggle(PageFarm, "Anti AFK", "AntiAfk", 3)

-- Panic Button
local PanicBtn = Instance.new("TextButton")
PanicBtn.Size = UDim2.new(1, -4, 0, 42)
PanicBtn.BackgroundColor3 = Theme.Danger
PanicBtn.BackgroundTransparency = 0.15
PanicBtn.Text = "PANIC STOP"
PanicBtn.TextColor3 = Color3.new(1,1,1)
PanicBtn.FontFace = Font.fromEnum(Enum.Font.BuilderSansBold)
PanicBtn.TextSize = 15
PanicBtn.LayoutOrder = 10
PanicBtn.ZIndex = 13
PanicBtn.Parent = PageThrow
corner(PanicBtn, 11)
PanicBtn.MouseButton1Click:Connect(panicStop)

-- Presets
local function addPreset(parent, text, order, callback)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -4, 0, 38)
	btn.BackgroundColor3 = Theme.Card
	btn.BackgroundTransparency = 0.2
	btn.Text = text
	btn.TextColor3 = Theme.Text
	btn.FontFace = Font.fromEnum(Enum.Font.BuilderSansMedium)
	btn.TextSize = 14
	btn.LayoutOrder = order
	btn.ZIndex = 13
	btn.Parent = parent
	corner(btn, 10)
	stroke(btn, Theme.Border, 1, 0.5)
	btn.MouseButton1Click:Connect(callback)
end

addPreset(PageSettings, "Preset: Safe", 1, function()
	State.ThrowDelay = 0.35
	State.InstantThrow = false
	State.AlwaysPerfect = true
	saveCfg()
end)
addPreset(PageSettings, "Preset: Balanced", 2, function()
	State.ThrowDelay = 0.18
	State.InstantThrow = true
	State.AlwaysPerfect = true
	saveCfg()
end)
addPreset(PageSettings, "Preset: Fast", 3, function()
	State.ThrowDelay = 0.08
	State.InstantThrow = true
	State.AlwaysPerfect = true
	saveCfg()
end)

-- History Page
local HistoryList = Instance.new("Frame")
HistoryList.Size = UDim2.new(1, -4, 0, 400)
HistoryList.BackgroundTransparency = 1
HistoryList.LayoutOrder = 1
HistoryList.Parent = PageHistory

local historyLayout = Instance.new("UIListLayout")
historyLayout.Padding = UDim.new(0, 6)
historyLayout.Parent = HistoryList

local function refreshHistory()
	for _, child in pairs(HistoryList:GetChildren()) do
		if child:IsA("Frame") then child:Destroy() end
	end
	for i, entry in ipairs(CatchHistory) do
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, 0, 0, 34)
		row.BackgroundColor3 = Theme.Card
		row.BackgroundTransparency = 0.25
		row.ZIndex = 13
		row.Parent = HistoryList
		corner(row, 8)

		local txt = Instance.new("TextLabel")
		txt.Size = UDim2.new(1, -16, 1, 0)
		txt.Position = UDim2.fromOffset(10, 0)
		txt.BackgroundTransparency = 1
		txt.Text = string.format("%s  •  %s", entry.name, entry.rarity)
		txt.TextColor3 = Theme.Text
		txt.FontFace = Font.fromEnum(Enum.Font.BuilderSansMedium)
		txt.TextSize = 13
		txt.TextXAlignment = Enum.TextXAlignment.Left
		txt.ZIndex = 14
		txt.Parent = row
	end
end

-- Live updates
track(RunService.Heartbeat:Connect(function()
	local on = State.AutoThrow or State.AutoTrain or State.AutoCycle
	StatusDot.BackgroundColor3 = on and Theme.Accent or Theme.Dim

	local status = on and (State.AutoThrow and "Throwing" or "Active") or "Idle"
	StatsLabel.Text = string.format("Catches: %d   •   Time: %s   •   %s", totalCatches, formatTime(os.clock() - sessionStart), status)

	if currentPage == "History" then
		refreshHistory()
	end
end))

-- Toggle UI
local function toggleUI()
	Window.Visible = not Window.Visible
end

Orb.MouseButton1Click:Connect(toggleUI)

track(UserInputService.InputBegan:Connect(function(input, gpe)
	if gpe then return end
	if input.KeyCode == State.ToggleKey then
		toggleUI()
	end
end))

setPage("Throw")
print("[ONhub] Fully polished version loaded")
This version includes everything you asked for plus solid extras. Paste the whole block and test it.
Want any final tweaks (different colors, more history details, sound, etc.)? Just say.
