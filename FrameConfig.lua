local QUI = LibStub("AceAddon-3.0"):GetAddon("QUI")

-- Shared runtime layout settings and ElvUI-style mover overlay for QUI frames.
-- The actual option widgets live in the load-on-demand QUI_Options addon; this
-- file keeps positioning/resizing available even when QUI_Options is not loaded.
local FrameConfig = {}
QUI.FrameConfig = FrameConfig

local UIParent = UIParent
local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local floor = math.floor
local max = math.max

local WHITE8X8 = [[Interface\Buttons\WHITE8X8]]
local FONT = STANDARD_TEXT_FONT or [[Fonts\FRIZQT__.TTF]]

FrameConfig.entries = {}
FrameConfig.entryList = {}
FrameConfig.moving = false
FrameConfig.pending = nil

local function profileFrames(create)
	local profile = QUI.db and QUI.db.profile
	if not profile then
		return nil
	end
	local frames = profile.frames
	if not frames and create then
		frames = {}
		profile.frames = frames
	end
	return frames
end

local function notifyOptions()
	local AceConfigRegistry = LibStub and LibStub("AceConfigRegistry-3.0", true)
	if AceConfigRegistry then
		AceConfigRegistry:NotifyChange("QUI")
	end
end

local function applyNow(self, id)
	local entry = self.entries[id]
	if not entry then
		return
	end
	local cfg = self:Get(id)
	if not cfg then
		return
	end
	if entry.apply then
		local ok, err = pcall(entry.apply, cfg, entry)
		if not ok then
			geterrorhandler()(err)
		end
	end
	self:RefreshMover(id)
end

function FrameConfig:Get(id)
	local entry = self.entries[id]
	if not entry then
		return nil
	end
	local frames = profileFrames(true)
	local cfg
	if frames then
		cfg = frames[id]
		if not cfg then
			cfg = {}
			frames[id] = cfg
		end
	else
		cfg = entry._fallback
		if not cfg then
			cfg = {}
			entry._fallback = cfg
		end
	end
	local defaults = entry.defaults
	if defaults then
		for k, v in pairs(defaults) do
			if cfg[k] == nil then
				cfg[k] = v
			end
		end
	end
	return cfg
end

function FrameConfig:Register(entry)
	if not entry or not entry.id then
		return
	end
	if self.entries[entry.id] then
		return self.entries[entry.id]
	end
	self.entries[entry.id] = entry
	self.entryList[#self.entryList + 1] = entry
	table.sort(self.entryList, function(a, b)
		local ao = a.order or 100
		local bo = b.order or 100
		if ao == bo then
			return tostring(a.id) < tostring(b.id)
		end
		return ao < bo
	end)
	if entry.mover == nil and entry.moverSize == nil then
		-- Fallback for simple entries; explicit moverSize overrides are used by bars.
		entry.moverSize = entry.moverSize or function(cfg)
			local frame = entry.getFrame and entry.getFrame()
			if not frame then
				return 100, 30
			end
			local w, h = frame:GetWidth(), frame:GetHeight()
			if not w or w <= 0 then w = 100 end
			if not h or h <= 0 then h = 30 end
			local scale = cfg.scale or 1
			return w * scale, h * scale
		end
	end
	applyNow(self, entry.id)
	return entry
end

function FrameConfig:Set(id, key, value)
	local entry = self.entries[id]
	if not entry then
		return
	end
	local cfg = self:Get(id)
	if cfg[key] == value then
		return
	end
	cfg[key] = value
	self:Apply(id)
end

function FrameConfig:QueueApply(id)
	local pending = self.pending
	if not pending then
		pending = {}
		self.pending = pending
		if not self.pendingFrame then
			local f = CreateFrame("Frame")
			f:RegisterEvent("PLAYER_REGEN_ENABLED")
			f:SetScript("OnEvent", function()
				FrameConfig:FlushPending()
			end)
			self.pendingFrame = f
		end
	end
	pending[id] = true
end

function FrameConfig:FlushPending()
	if InCombatLockdown() then
		return
	end
	local pending = self.pending
	self.pending = nil
	if not pending then
		return
	end
	for id in pairs(pending) do
		applyNow(self, id)
	end
	notifyOptions()
end

function FrameConfig:Apply(id)
	if InCombatLockdown() then
		self:QueueApply(id)
		return
	end
	applyNow(self, id)
end

function FrameConfig:ApplyAll()
	for _, entry in ipairs(self.entryList) do
		self:Apply(entry.id)
	end
end

function FrameConfig:Reset(id)
	local frames = profileFrames(true)
	if id then
		if frames then
			frames[id] = nil
		end
		local entry = self.entries[id]
		if entry then
			entry._fallback = nil
		end
		self:Apply(id)
		if self.entries[id] and self.entries[id].mover then
			self:RefreshMover(id)
		end
	else
		if frames then
			for entryId in pairs(self.entries) do
				frames[entryId] = nil
			end
		end
		for _, entry in ipairs(self.entryList) do
			entry._fallback = nil
		end
		self:ApplyAll()
		for _, entry in ipairs(self.entryList) do
			if entry.mover then
				self:RefreshMover(entry.id)
			end
		end
	end
	notifyOptions()
end

function FrameConfig:ResetAll()
	self:Reset(nil)
end

local function entrySize(entry, cfg)
	if entry.moverSize then
		return entry.moverSize(cfg, entry)
	end
	return 100, 30
end

function FrameConfig:EnsureMover(entry)
	if entry.canMove == false then
		return nil
	end
	if entry.mover then
		return entry.mover
	end
	local mover = CreateFrame("Button", "QUI_MoveFrame_" .. entry.id, UIParent, "BackdropTemplate")
	mover:SetFrameStrata("FULLSCREEN_DIALOG")
	mover:SetToplevel(true)
	mover:SetClampedToScreen(true)
	mover:SetMovable(true)
	mover:EnableMouse(true)
	mover:RegisterForDrag("LeftButton")
	mover:SetBackdrop({
		bgFile = WHITE8X8,
		edgeFile = WHITE8X8,
		edgeSize = 1,
	})
	mover:SetBackdropColor(0.06, 0.06, 0.06, 0.55)
	mover:SetBackdropBorderColor(0.85, 0.85, 0.85, 0.95)
	local label = mover:CreateFontString(nil, "OVERLAY")
	label:SetFont(FONT, 12, "OUTLINE")
	label:SetPoint("CENTER", mover, "CENTER", 0, 0)
	label:SetJustifyH("CENTER")
	label:SetText(entry.label or entry.id)
	label:SetTextColor(1, 1, 1, 1)
	mover.labelText = label
	mover.entry = entry
	mover:SetScript("OnDragStart", function(self)
		if InCombatLockdown() then
			return
		end
		self:StartMoving()
	end)
	mover:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		FrameConfig:FinishMoverDrag(self)
	end)
	mover:SetScript("OnEnter", function(self)
		self:SetBackdropBorderColor(1, 0.82, 0.2, 1)
	end)
	mover:SetScript("OnLeave", function(self)
		self:SetBackdropBorderColor(0.85, 0.85, 0.85, 0.95)
	end)
	mover:SetScript("OnMouseUp", function(self, button)
		if button == "RightButton" and IsControlKeyDown and IsControlKeyDown() then
			FrameConfig:Reset(entry.id)
		end
	end)
	mover:Hide()
	entry.mover = mover
	self:RefreshMover(entry.id)
	return mover
end

function FrameConfig:RefreshMover(id)
	local entry = self.entries[id]
	if not entry or not entry.mover then
		return
	end
	local cfg = self:Get(id)
	if not cfg then
		return
	end
	local w, h = entrySize(entry, cfg)
	local mover = entry.mover
	mover:SetSize(max(24, floor(w + 0.5)), max(16, floor(h + 0.5)))
	mover:ClearAllPoints()
	local anchor = cfg.anchor or "BOTTOM"
	mover:SetPoint(anchor, UIParent, anchor, floor((cfg.x or 0) + 0.5), floor((cfg.y or 0) + 0.5))
end

function FrameConfig:FinishMoverDrag(mover)
	local entry = mover.entry
	if not entry then
		return
	end
	local cfg = self:Get(entry.id)
	if not cfg then
		return
	end
	local uiW, uiH = UIParent:GetWidth(), UIParent:GetHeight()
	local uiLeft = UIParent:GetLeft() or 0
	local uiBottom = UIParent:GetBottom() or 0
	local uiRight = uiLeft + uiW
	local uiTop = uiBottom + uiH
	local left, right = mover:GetLeft(), mover:GetRight()
	local bottom, top = mover:GetBottom(), mover:GetTop()
	if not (left and right and bottom and top) then
		return
	end
	local centerX = (left + right) / 2
	local centerY = (bottom + top) / 2
	local horizontal, x
	if centerX >= uiLeft + uiW * 2 / 3 then
		horizontal = "RIGHT"
		x = right - uiRight
	elseif centerX <= uiLeft + uiW / 3 then
		horizontal = "LEFT"
		x = left - uiLeft
	else
		horizontal = ""
		x = centerX - (uiLeft + uiW / 2)
	end
	local vertical, y
	if centerY >= uiBottom + uiH / 2 then
		vertical = "TOP"
		y = top - uiTop
	else
		vertical = "BOTTOM"
		y = bottom - uiBottom
	end
	cfg.anchor = vertical .. horizontal
	cfg.x = floor(x + 0.5)
	cfg.y = floor(y + 0.5)
	self:Apply(entry.id)
	notifyOptions()
end

local moveBar
local function createMoveBar()
	local bar = CreateFrame("Frame", "QUI_MoveModeBar", UIParent, "BackdropTemplate")
	bar:SetSize(390, 46)
	bar:SetPoint("TOP", UIParent, "TOP", 0, -40)
	bar:SetFrameStrata("FULLSCREEN_DIALOG")
	bar:SetFrameLevel(200)
	bar:SetBackdrop({
		bgFile = WHITE8X8,
		edgeFile = WHITE8X8,
		edgeSize = 1,
	})
	bar:SetBackdropColor(0.05, 0.05, 0.05, 0.82)
	bar:SetBackdropBorderColor(0.85, 0.85, 0.85, 0.95)
	bar:EnableMouse(true)
	bar:SetMovable(true)
	bar:RegisterForDrag("LeftButton")
	bar:SetScript("OnDragStart", function(self)
		if not InCombatLockdown() then
			self:StartMoving()
		end
	end)
	bar:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
	end)
	local title = bar:CreateFontString(nil, "OVERLAY")
	title:SetFont(FONT, 13, "OUTLINE")
	title:SetPoint("LEFT", bar, "LEFT", 12, 0)
	title:SetText("QUI Move Mode - drag frames, Ctrl+RightClick resets one")
	title:SetTextColor(1, 1, 1, 1)
	local lock = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
	lock:SetSize(70, 24)
	lock:SetPoint("RIGHT", bar, "RIGHT", -10, 0)
	lock:SetText("Lock UI")
	lock:SetScript("OnClick", function()
		FrameConfig:SetMoveMode(false)
	end)
	local reset = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
	reset:SetSize(70, 24)
	reset:SetPoint("RIGHT", lock, "LEFT", -6, 0)
	reset:SetText("Reset")
	reset:SetScript("OnClick", function()
		FrameConfig:ResetAll()
	end)
	bar:HookScript("OnHide", function()
		if FrameConfig.moving then
			FrameConfig:SetMoveMode(false)
		end
	end)
	if UISpecialFrames then
		tinsert(UISpecialFrames, "QUI_MoveModeBar")
	end
	return bar
end

function FrameConfig:UpdateMoveBar()
	if self.moving then
		if not moveBar then
			moveBar = createMoveBar()
		end
		moveBar:Show()
	elseif moveBar then
		moveBar:Hide()
	end
end

function FrameConfig:IsMoveMode()
	return self.moving
end

function FrameConfig:SetMoveMode(show)
	show = not not show
	if show and InCombatLockdown() then
		if QUI.Print then
			QUI:Print("Cannot unlock UI frames in combat.")
		end
		show = false
	end
	if self.moving == show then
		self:UpdateMoveBar()
		notifyOptions()
		return
	end
	self.moving = show
	for _, entry in ipairs(self.entryList) do
		if entry.canMove ~= false then
			if show then
				local mover = self:EnsureMover(entry)
				if mover then
					self:RefreshMover(entry.id)
					mover:Show()
				end
			elseif entry.mover then
				entry.mover:Hide()
			end
		end
	end
	self:UpdateMoveBar()
	notifyOptions()
end

function FrameConfig:OnDBReady()
	if self.dbHooked or not QUI.db then
		return
	end
	self.dbHooked = true
	QUI.db.RegisterCallback(self, "OnProfileChanged", "OnProfileChanged")
	QUI.db.RegisterCallback(self, "OnProfileCopied", "OnProfileChanged")
	QUI.db.RegisterCallback(self, "OnProfileReset", "OnProfileChanged")
	if not self.combatWatcher then
		local f = CreateFrame("Frame")
		f:RegisterEvent("PLAYER_REGEN_DISABLED")
		f:SetScript("OnEvent", function()
			if FrameConfig.moving then
				FrameConfig:SetMoveMode(false)
			end
		end)
		self.combatWatcher = f
	end
end

function FrameConfig:OnProfileChanged()
	self:ApplyAll()
end

-- API used by QUI_Options to request a redraw after building its table.
function FrameConfig:NotifyOptions()
	notifyOptions()
end
