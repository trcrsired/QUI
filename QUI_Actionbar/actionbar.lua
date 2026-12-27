local QUI = LibStub("AceAddon-3.0"):GetAddon("QUI")

-- WoW 12.2 replaced the old MainMenuBar/action button setup with the new
-- Blizzard_ActionBar frames and ActionBarButtonTemplate. Take those buttons
-- over into QUI transparent bars instead of trying to drive the removed
-- action bar APIs from scratch.
if MainActionBar and MainActionBar.actionButtons and MultiBarBottomLeft and MultiBarBottomLeft.actionButtons then
	local ActionBar = QUI:NewModule("ActionBar", "AceEvent-3.0")

	local CreateFrame = CreateFrame
	local UIParent = UIParent
	local C_ActionBar = C_ActionBar
	local GetBindingKey = GetBindingKey
	local GetBindingText = GetBindingText
	local InCombatLockdown = InCombatLockdown
	local securecallfunction = securecallfunction
	local format = string.format
	local floor = math.floor
	local min = math.min
	local max = math.max
	local FrameConfig = QUI.FrameConfig

	-- Per-frame state keyed weakly off Blizzard-owned frames. Writing custom
	-- fields onto Blizzard frames taints those frames on 12.2, which later
	-- taints their own secure event handlers (cooldowns, spell alerts, etc.).
	local frameState = setmetatable({}, { __mode = "k" })
	local styledButtons = setmetatable({}, { __mode = "k" })
	local function stateOf(frame)
		local state = frameState[frame]
		if not state then
			state = {}
			frameState[frame] = state
		end
		return state
	end

	-- The SecureHandlers helper API (SetFrameRef/Execute) cannot be used during
	-- combat. Queue such work until combat ends.
	local pendingOOC = {}
	local oocRunner = CreateFrame("Frame")
	oocRunner:RegisterEvent("PLAYER_REGEN_ENABLED")
	oocRunner:SetScript("OnEvent", function()
		if InCombatLockdown() then
			return
		end
		local pending = pendingOOC
		pendingOOC = {}
		for _, action in ipairs(pending) do
			local ok, err = pcall(action)
			if not ok then
				geterrorhandler()(err)
			end
		end
	end)

	-- Reparent/position protected Blizzard buttons from the restricted secure
	-- environment so any OnShow/OnHide they fire runs untainted and cannot
	-- poison Blizzard's shared action-button event registries.
	local secureSetup = CreateFrame("Frame", "QUI_ActionBarSecureSetup", UIParent, "SecureHandlerStateTemplate")
	local function securePlace(target, parent, point, relativePoint, x, y, fill)
		if not target or not parent then
			return
		end
		if InCombatLockdown() then
			pendingOOC[#pendingOOC + 1] = function()
				securePlace(target, parent, point, relativePoint, x, y, fill)
			end
			return
		end
		secureSetup:SetFrameRef("quiTarget", target)
		secureSetup:SetFrameRef("quiParent", parent)
		if fill then
			secureSetup:Execute([[
				local target = self:GetFrameRef("quiTarget")
				local parent = self:GetFrameRef("quiParent")
				target:SetParent(parent)
				target:ClearAllPoints()
				target:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
				target:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
			]])
		else
			secureSetup:Execute(format([[
				local target = self:GetFrameRef("quiTarget")
				local parent = self:GetFrameRef("quiParent")
				target:SetParent(parent)
				target:ClearAllPoints()
				target:SetPoint("%s", parent, "%s", %d, %d)
			]], point or "TOPLEFT", relativePoint or "TOPLEFT", floor((x or 0) + 0.5), floor((y or 0) + 0.5)))
		end
	end
	local function secureDisableMouse(frame)
		if not frame then
			return
		end
		if InCombatLockdown() then
			pendingOOC[#pendingOOC + 1] = function()
				secureDisableMouse(frame)
			end
			return
		end
		secureSetup:SetFrameRef("quiMouseFrame", frame)
		secureSetup:Execute([[
			local frame = self:GetFrameRef("quiMouseFrame")
			frame:EnableMouse(false)
		]])
	end

	local FONT = STANDARD_TEXT_FONT or [[Fonts\FRIZQT__.TTF]]
	local WHITE8X8 = [[Interface\Buttons\WHITE8X8]]

	local BUTTON_SIZE = 30
	local BAR_WIDTH = BUTTON_SIZE * 12
	local BAR_HEIGHT = BUTTON_SIZE

	local function callBarIndex(name, fallback)
		if C_ActionBar and C_ActionBar[name] then
			local ok, value = pcall(C_ActionBar[name])
			if ok and value and value ~= 0 then
				return value
			end
		end
		if _G[name] then
			local ok, value = pcall(_G[name])
			if ok and value and value ~= 0 then
				return value
			end
		end
		return fallback
	end

	local function hideRegion(region)
		if region then
			if region.SetAlpha then
				region:SetAlpha(0)
			end
			if region.Hide then
				region:Hide()
			end
		end
	end

	local function disableMouseRecursive(frame, skip)
		if not frame then
			return
		end
		if skip and skip[frame] then
			return
		end
		if frame.EnableMouse then
			frame:EnableMouse(false)
		end
		local children = { frame:GetChildren() }
		for _, child in ipairs(children) do
			disableMouseRecursive(child, skip)
		end
	end

	local function hideRegionTree(frame)
		if not frame then
			return
		end
		local regions = { frame:GetRegions() }
		for _, region in ipairs(regions) do
			if region.SetAlpha then
				region:SetAlpha(0)
			end
			if region.Hide then
				region:Hide()
			end
		end
		if frame.GetStatusBarTexture then
			local texture = frame:GetStatusBarTexture()
			if texture and texture.SetAlpha then
				texture:SetAlpha(0)
			end
		end
		local children = { frame:GetChildren() }
		for _, child in ipairs(children) do
			hideRegionTree(child)
		end
	end

	local function styleOverlay(region, button, r, g, b, a)
		if not region then
			return
		end
		if region.SetTexture then
			region:SetTexture(WHITE8X8)
		end
		if region.SetTexCoord then
			region:SetTexCoord(0, 1, 0, 1)
		end
		if region.SetVertexColor then
			region:SetVertexColor(r, g, b, a)
		end
		region:ClearAllPoints()
		region:SetAllPoints(button)
	end

	local function applyButtonTextLayout(button)
		if not button then
			return
		end
		local width = button:GetWidth()
		if button.Count then
			button.Count:ClearAllPoints()
			button.Count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 3)
			button.Count:SetJustifyH("RIGHT")
		end
		if button.HotKey then
			button.HotKey:ClearAllPoints()
			button.HotKey:SetPoint("TOPRIGHT", button, "TOPRIGHT", -1, -2)
			button.HotKey:SetSize(max(1, width - 2), 10)
			button.HotKey:SetJustifyH("RIGHT")
		end
		if button.Name then
			button.Name:ClearAllPoints()
			button.Name:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 1, 3)
			button.Name:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 3)
			button.Name:SetJustifyH("CENTER")
		end
	end

	local function setActionBarsLocked(locked)
		locked = locked and true or false
		-- QUI-specific secure drag/drop lock for the reparented action
		-- buttons. This does not depend on Blizzard's Settings cache or
		-- CVar write being allowed and blocks both dragging actions out and
		-- dropping new actions onto the bar.
		if not InCombatLockdown() then
			secureSetup:SetAttribute("quiactionbarlocked", locked)
		else
			pendingOOC[#pendingOOC + 1] = function()
				setActionBarsLocked(locked)
			end
		end
		local value = locked and "1" or "0"
		-- Write the public CVar directly first (same as Blizzard/ElvUI); the
		-- Settings.SetValue helper can silently no-op when the settings
		-- definitions are not loaded or the setting is pending/disabled.
		local wrote = false
		if C_CVar and C_CVar.SetCVar then
			local ok, success = pcall(C_CVar.SetCVar, "lockActionBars", value)
			wrote = ok and success ~= false
		end
		if not wrote and SetCVar then
			local ok, success = pcall(SetCVar, "lockActionBars", value)
			wrote = ok and success ~= false
		end
		if Settings then
			if Settings.SetValue then
				pcall(Settings.SetValue, "lockActionBars", locked, true)
			end
			if Settings.NotifyUpdate then
				pcall(Settings.NotifyUpdate, "lockActionBars")
			end
		end
	end

	local showMacroName = false
	local function applyMacroNameVisibility(button)
		if button and button.Name then
			button.Name:SetAlpha(showMacroName and 1 or 0)
		end
	end

	local function setShowMacroName(value)
		showMacroName = value == true
		for button in pairs(styledButtons) do
			applyMacroNameVisibility(button)
		end
	end

	local showCooldownSeconds = true
	local function applyCooldownNumbers(button)
		if not button or not button.cooldown then
			return
		end
		local cooldown = button.cooldown
		if cooldown.SetHideCountdownNumbers then
			cooldown:SetHideCountdownNumbers(not showCooldownSeconds)
		end
		if showCooldownSeconds then
			if cooldown.SetCountdownAbbrevThreshold then
				cooldown:SetCountdownAbbrevThreshold(86400)
			end
			if cooldown.SetCountdownFont then
				cooldown:SetCountdownFont("GameFontHighlightSmallOutline")
			end
		end
	end

	local function setShowCooldownSeconds(value)
		showCooldownSeconds = value ~= false
		for button in pairs(styledButtons) do
			applyCooldownNumbers(button)
		end
	end

	if type(ActionButton_UpdateCooldownNumberHidden) == "function" and hooksecurefunc then
		hooksecurefunc("ActionButton_UpdateCooldownNumberHidden", function(button)
			if button and styledButtons[button] then
				applyCooldownNumbers(button)
			end
		end)
	end

	local function setActionButtonFonts(button, buttonSize, frameScale)
		if not button then
			return
		end
		buttonSize = tonumber(buttonSize) or BUTTON_SIZE
		frameScale = tonumber(frameScale) or 1
		if frameScale <= 0 then
			frameScale = 1
		end
		local sizeFactor = buttonSize / BUTTON_SIZE
		local invScale = 1 / frameScale
		local function setTextFont(fontString, visualSize)
			if not fontString then
				return
			end
			fontString:SetFont(FONT, max(6, floor(visualSize * sizeFactor * invScale + 0.5)), "OUTLINE")
			fontString:SetTextColor(1, 1, 1, 1)
			if fontString.SetShadowOffset then
				fontString:SetShadowOffset(0, 0)
			end
		end
		setTextFont(button.HotKey, 12)
		setTextFont(button.Count, 12)
		setTextFont(button.Name, 10)
	end

	local function wrapActionButtonDragLock(button)
		local buttonState = stateOf(button)
		if buttonState.dragLockWrapped then
			return
		end
		buttonState.dragLockWrapped = true
		local function wrap()
			pcall(function()
				secureSetup:WrapScript(button, "OnDragStart", [[
					if control:GetAttribute("quiactionbarlocked") then
						return false
					end
				]])
				secureSetup:WrapScript(button, "OnReceiveDrag", [[
					if control:GetAttribute("quiactionbarlocked") then
						return false
					end
				]])
			end)
		end
		if InCombatLockdown() then
			pendingOOC[#pendingOOC + 1] = wrap
		else
			wrap()
		end
	end

	local function styleActionButton(button, frameScale, buttonSize)
		if not button then
			return
		end
		local buttonState = stateOf(button)
		if buttonState.styled then
			return
		end
		buttonState.styled = true
		styledButtons[button] = true
		wrapActionButtonDragLock(button)
		frameScale = frameScale or 1

		local icon = button.icon
		if icon then
			icon:ClearAllPoints()
			icon:SetAllPoints(button)
			icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			if icon.SetDrawLayer then
				-- Keep the icon on Blizzard's BACKGROUND layer so the child
				-- cooldown frame and its swipe/edge ring render above it.
				icon:SetDrawLayer("BACKGROUND", 0)
			end
		end

		-- Remove Blizzard's icon frame art.
		hideRegion(button.IconMask)
		hideRegion(button.SlotBackground)
		hideRegion(button.SlotArt)
		hideRegion(button.Border)
		hideRegion(button.style)
		hideRegion(button.NormalTexture)
		hideRegion(button.PushedTexture)
		if button.GetNormalTexture then
			local normal = button:GetNormalTexture()
			if normal and normal ~= button.NormalTexture then
				hideRegion(normal)
			end
		end

		local function hideButtonArt(self)
			if not self then
				return
			end
			hideRegion(self.IconMask)
			hideRegion(self.SlotBackground)
			hideRegion(self.SlotArt)
			hideRegion(self.Border)
			hideRegion(self.NormalTexture)
			hideRegion(self.PushedTexture)
			if self.GetNormalTexture then
				local normal = self:GetNormalTexture()
				if normal and normal ~= self.NormalTexture then
					hideRegion(normal)
				end
			end
		end
		if button.UpdateButtonArt and not buttonState.artHooked then
			buttonState.artHooked = true
			pcall(hooksecurefunc, button, "UpdateButtonArt", hideButtonArt)
		end

		local highlight = button.HighlightTexture or (button.GetHighlightTexture and button:GetHighlightTexture())
		if highlight then
			styleOverlay(highlight, button, 1, 1, 1, 0.22)
		end
		local checked = button.CheckedTexture or (button.GetCheckedTexture and button:GetCheckedTexture())
		if checked then
			styleOverlay(checked, button, 1, 1, 1, 0.30)
		end
		if button.SpellHighlightTexture then
			styleOverlay(button.SpellHighlightTexture, button, 1, 0.82, 0, 0.35)
		end
		if button.NewActionTexture then
			styleOverlay(button.NewActionTexture, button, 0.2, 1, 0.2, 0.35)
		end
		if button.Flash then
			styleOverlay(button.Flash, button, 1, 0.1, 0.1, 0.35)
		end
		if button.InsufficientResourceFlash then
			styleOverlay(button.InsufficientResourceFlash, button, 1, 0.1, 0.1, 0.35)
		end
		if button.QuickKeybindHighlightTexture then
			button.QuickKeybindHighlightTexture:ClearAllPoints()
			button.QuickKeybindHighlightTexture:SetAllPoints(button)
		end

		local cooldownIcon = icon or button
		local function setupCooldown(cooldown)
			if not cooldown then
				return
			end
			cooldown:ClearAllPoints()
			cooldown:SetAllPoints(cooldownIcon)
			if cooldown.SetDrawBling then
				cooldown:SetDrawBling(false)
			end
			if cooldown.SetDrawEdge then
				cooldown:SetDrawEdge(true)
			end
		end
		setupCooldown(button.cooldown)
		setupCooldown(button.lossOfControlCooldown)
		setupCooldown(button.chargeCooldown)
		applyCooldownNumbers(button)

		if button.AutoCastOverlay then
			local size = floor(min(button:GetWidth(), button:GetHeight()) * 0.8)
			button.AutoCastOverlay:ClearAllPoints()
			button.AutoCastOverlay:SetPoint("CENTER", button, "CENTER", 0, 0)
			button.AutoCastOverlay:SetSize(size, size)
		end

		setActionButtonFonts(button, buttonSize, frameScale)
		applyButtonTextLayout(button)
		applyMacroNameVisibility(button)
	end

	local function getBarLayout(count, cfg)
		local size = tonumber(cfg.buttonSize) or BUTTON_SIZE
		if size < 8 then
			size = 8
		end
		local spacing = tonumber(cfg.spacing) or 0
		if spacing < 0 then
			spacing = 0
		end
		local orientation = cfg.orientation == "vertical" and "vertical" or "horizontal"
		local step = size + spacing
		local width, height
		if orientation == "vertical" then
			width = size
			height = count * size + max(0, count - 1) * spacing
		else
			width = count * size + max(0, count - 1) * spacing
			height = size
		end
		return width, height, size, spacing, orientation, step
	end

	local function placeBarButtons(bar, buttons, cfg)
		local count = #buttons
		local width, height, size, spacing, orientation, step = getBarLayout(count, cfg)
		for i, button in ipairs(buttons) do
			if button then
				button:SetSize(size, size)
				local x, y = 0, 0
				if orientation == "vertical" then
					y = -(i - 1) * step
				else
					x = (i - 1) * step
				end
				securePlace(button, bar, "TOPLEFT", "TOPLEFT", x, y)
				setActionButtonFonts(button, size, 1)
				if button.AutoCastOverlay then
					local autoSize = max(8, floor(size * 0.8 + 0.5))
					button.AutoCastOverlay:ClearAllPoints()
					button.AutoCastOverlay:SetPoint("CENTER", button, "CENTER", 0, 0)
					button.AutoCastOverlay:SetSize(autoSize, autoSize)
				end
			end
		end
		return width, height
	end

	FrameConfig:Register({
		id = "actionbar_global",
		label = "Action Bar Options",
		category = "actionbar",
		order = 9,
		canMove = false,
		defaults = {
			-- New keys so existing profiles do not retain the previous
			-- default-true values once defaults change.
			showMacroNames = false,
			lockActionBarSpells = false,
			showCooldownSeconds = true,
		},
		fields = {
			{ key = "showMacroNames", name = "Show Macro Name on Action Bars", type = "toggle", width = "full" },
			{ key = "lockActionBarSpells", name = "Lock Action Bar Spells", desc = "Prevent accidentally dragging spells or actions off the action bars. Uses Blizzard's Lock Action Bars setting.", type = "toggle", width = "full" },
			{ key = "showCooldownSeconds", name = "Show Cooldown Seconds", desc = "Show remaining cooldown numbers on action bar buttons.", type = "toggle", width = "full" },
		},
		apply = function(cfg)
			setShowMacroName(cfg.showMacroNames == true)
			setActionBarsLocked(cfg.lockActionBarSpells == true)
			setShowCooldownSeconds(cfg.showCooldownSeconds ~= false)
		end,
	})

	local barFields = {
		{ key = "enabled", name = "Show Bar", type = "toggle", width = "full" },
		{ key = "buttonSize", name = "Button Size", type = "range", min = 16, max = 64, step = 1, bigStep = 2 },
		{ key = "spacing", name = "Button Spacing", type = "range", min = 0, max = 20, step = 1, bigStep = 1 },
		{ key = "orientation", name = "Direction", type = "select", values = { horizontal = "Horizontal", vertical = "Vertical" } },
		{ key = "scale", name = "Scale", type = "range", min = 0.4, max = 2.0, step = 0.05, bigStep = 0.1 },
	}

	local function registerButtonBar(id, label, category, order, bar, buttons, defaults)
		local lastGeometry
		FrameConfig:Register({
			id = id,
			label = label,
			category = category,
			order = order,
			defaults = defaults,
			fields = barFields,
			getFrame = function() return bar end,
			moverSize = function(cfg)
				local w, h = getBarLayout(#buttons, cfg)
				local scale = tonumber(cfg.scale) or 1
				return w * scale, h * scale
			end,
			apply = function(cfg)
				local key = tostring(cfg.buttonSize) .. ":" .. tostring(cfg.spacing) .. ":" .. tostring(cfg.orientation)
				if key ~= lastGeometry then
					placeBarButtons(bar, buttons, cfg)
					lastGeometry = key
				end
				local width, height = getBarLayout(#buttons, cfg)
				bar:SetSize(width, height)
				bar:SetScale(tonumber(cfg.scale) or 1)
				bar:ClearAllPoints()
				bar:SetPoint(cfg.anchor or "BOTTOM", UIParent, cfg.anchor or "BOTTOM", floor((cfg.x or 0) + 0.5), floor((cfg.y or 0) + 0.5))
				for _, button in ipairs(buttons) do
					applyButtonTextLayout(button)
				end
				bar:SetAttribute("state-enabled", cfg.enabled ~= false)
			end,
		})
	end

	local function createBar(name, x, y, width, visibility, customVisibility)
		local bar = CreateFrame("Frame", name, UIParent, "SecureHandlerStateTemplate")
		bar:SetSize(width, BAR_HEIGHT)
		bar:SetPoint("BOTTOM", UIParent, "BOTTOM", x, y)
		bar:SetFrameStrata("MEDIUM")
		bar:SetFrameLevel(50)
		-- Visibility is combined from:
		--   quibase    = condition state driver (petbattle/vehicle/etc)
		--   quienabled = user Show Bar option
		--   quioverride= main bar suppressed while OverrideActionBar is shown
		bar:SetAttribute("_onstate-quivis", [[
			self:SetAttribute("quibase", newstate == true or newstate == "show" or newstate == "1")
			self:RunAttribute("quiupdatevisibility")
		]])
		bar:SetAttribute("_onstate-overrideactive", [[
			self:SetAttribute("quioverride", newstate and true or false)
			self:RunAttribute("quiupdatevisibility")
		]])
		bar:SetAttribute("_onstate-enabled", [[
			self:SetAttribute("quienabled", newstate and true or false)
			self:RunAttribute("quiupdatevisibility")
		]])
		bar:SetAttribute("quiupdatevisibility", [[
			if self:GetAttribute("quibase") ~= false
				and self:GetAttribute("quienabled") ~= false
				and not self:GetAttribute("quioverride") then
				self:Show()
			else
				self:Hide()
			end
		]])
		bar:SetAttribute("quibase", true)
		bar:SetAttribute("quienabled", true)
		bar:SetAttribute("quioverride", false)
		if visibility then
			RegisterStateDriver(bar, "quivis", visibility)
		end
		return bar
	end

	local function attachActionButton(button, bar, index)
		if not button then
			return
		end
		button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
		button:SetScale(1)
		securePlace(button, bar, "TOPLEFT", "TOPLEFT", (index - 1) * BUTTON_SIZE, 0)
		stateOf(button).bar = bar
		styleActionButton(button, 1, BUTTON_SIZE)
	end

	-- Main action bar pages. This mirrors Blizzard's ActionBarController and
	-- also covers vehicle/dragonriding, override and bonus bars.
	local overrideIndex = callBarIndex("GetOverrideBarIndex", 18)
	local vehicleIndex = callBarIndex("GetVehicleBarIndex", 16)
	local tempShapeIndex = callBarIndex("GetTempShapeshiftBarIndex", 17)
	local _, playerClass = UnitClass("player")
	local classPaging = {
		ROGUE = "[bonusbar:1] 7;",
		DRUID = "[bonusbar:1,nostealth] 7; [bonusbar:1,stealth] 8; [bonusbar:2] 10; [bonusbar:3] 9; [bonusbar:4] 10;",
		PRIEST = "[form:1, spec:3] 7;",
		EVOKER = "[bonusbar:1] 7;",
	}
	-- Any special state triggers the restricted snippet, which resolves the
	-- actual actionpage via C_ActionBar (same approach as ElvUI). This avoids
	-- relying on bonusbar:5 macro parsing for skyriding/bonus bar 11.
	local pageCondition = "[overridebar] 99; [vehicleui] 98; [shapeshift] 97; [bar:2] 2; [bar:3] 3; [bar:4] 4; [bar:5] 5; [bar:6] 6;"
	if classPaging[playerClass] then
		pageCondition = pageCondition .. " " .. classPaging[playerClass]
	end
	pageCondition = pageCondition .. " [bonusbar:5] 11; [bonusbar:11] 11; [bonusbar] 96; [mounted] 95; 1"

	local function getCurrentMainPage()
		if C_ActionBar then
			if C_ActionBar.HasVehicleActionBar and C_ActionBar.HasVehicleActionBar() then
				return vehicleIndex
			end
			if C_ActionBar.HasOverrideActionBar and C_ActionBar.HasOverrideActionBar() then
				return overrideIndex
			end
			if C_ActionBar.HasTempShapeshiftActionBar and C_ActionBar.HasTempShapeshiftActionBar() then
				return tempShapeIndex
			end
			local page = C_ActionBar.GetActionBarPage and C_ActionBar.GetActionBarPage() or 1
			if page == 1 and C_ActionBar.HasBonusActionBar and C_ActionBar.HasBonusActionBar() then
				return callBarIndex("GetBonusBarIndex", 7)
			end
			return page
		end
		return 1
	end

	-- 6 QUI bars in the old QUI 3x2 bottom-centered layout.
	local barDefs = {
		{ key = "main", source = MainActionBar, name = "QUI_ActionBar1", label = "Action Bar 1 (Main)", x = 0, y = 0, main = true, order = 10 },
		{ key = "page6", source = MultiBarBottomLeft, name = "QUI_ActionBar6", label = "Action Bar 2 (Bottom Left)", x = -370, y = 0, page = 6, order = 11 },
		{ key = "page5", source = MultiBarBottomRight, name = "QUI_ActionBar5", label = "Action Bar 3 (Bottom Right)", x = 370, y = 0, page = 5, order = 12 },
		{ key = "page4", source = MultiBarLeft, name = "QUI_ActionBar4", label = "Action Bar 4 (Top Left)", x = -370, y = 32, page = 4, order = 13 },
		{ key = "page3", source = MultiBarRight, name = "QUI_ActionBar3", label = "Action Bar 5 (Top Right)", x = 370, y = 32, page = 3, order = 14 },
		{ key = "page13", source = MultiBar5, name = "QUI_ActionBar13", label = "Action Bar 6 (Top Center)", x = 0, y = 32, page = 13, order = 15 },
	}

	local ourBars = {}
	local mainBar
	for _, def in ipairs(barDefs) do
		local source = def.source
		if source and source.actionButtons then
			local visibility
			if def.main then
				visibility = "[petbattle] hide; show"
			else
				visibility = "[vehicleui][overridebar][petbattle] hide; show"
			end
			local bar = createBar(def.name, def.x, def.y, BAR_WIDTH, visibility)
			if def.main then
				mainBar = bar
				-- Set actionpage on BOTH the holder and every main button from
				-- the restricted environment. Button CalculateAction checks
				-- its own actionpage first; changing it triggers Blizzard's
				-- own OnAttributeChanged -> UpdateAction untainted in combat
				-- (this is what makes skyriding bonusbar 5 / page 11 show).
				bar:SetAttribute("_onstate-page", [[
					local page = tonumber(newstate) or 1
					if page == 99 then
						page = tonumber(GetOverrideBarIndex and GetOverrideBarIndex()) or 1
					elseif page == 98 then
						page = tonumber(GetVehicleBarIndex and GetVehicleBarIndex()) or 1
					elseif page == 97 then
						page = tonumber(GetTempShapeshiftBarIndex and GetTempShapeshiftBarIndex()) or 1
					elseif page == 96 or page == 95 then
						local off = tonumber(GetBonusBarOffset and GetBonusBarOffset()) or 0
						if off > 0 then
							page = tonumber(GetBonusBarIndex and GetBonusBarIndex()) or (6 + off)
						elseif page == 96 then
							-- Bonus bar macro is true; C_ActionBar may not have
							-- flipped yet during the same event. Skyriding is 11.
							page = 11
						else
							page = 1
						end
					end
					if page < 1 then page = 1 end
					self:SetAttribute("actionpage", page)
					for i = 1, 12 do
						local b = self:GetFrameRef("quiBtn" .. i)
						if b then
							b:SetAttribute("actionpage", page)
						end
					end
				]])
			else
				bar:Execute(("self:SetAttribute('actionpage', %d)"):format(def.page))
			end
			local barButtons = {}
			for i = 1, 12 do
				local button = source.actionButtons[i]
				attachActionButton(button, bar, i)
				barButtons[i] = button
			end
			if def.main then
				for i, button in ipairs(barButtons) do
					if button then
						bar:SetFrameRef("quiBtn" .. i, button)
					end
				end
				RegisterStateDriver(bar, "page", pageCondition)
			end
			registerButtonBar("actionbar_" .. def.key, def.label, "actionbar", def.order, bar, barButtons, {
				enabled = true,
				anchor = "BOTTOM",
				x = def.x,
				y = def.y,
				buttonSize = BUTTON_SIZE,
				spacing = 0,
				scale = 1,
				orientation = "horizontal",
			})
			-- Keep the Blizzard source bar alive (its events/grid logic update
			-- the reparented buttons), but make it invisible and click-through.
			source:SetAlpha(0)
			source:EnableMouse(false)
			disableMouseRecursive(source)
			ourBars[#ourBars + 1] = bar
		end
	end

	-- Hide unused Blizzard multi bars so they don't show at 45px.
	for _, name in ipairs({ "MultiBar6", "MultiBar7" }) do
		local bar = _G[name]
		if bar then
			bar:SetAlpha(0)
			bar:EnableMouse(false)
			-- Disable mouse on the hidden bar's protected buttons securely so
			-- they cannot taint their later OnEvent dispatches.
			local skip = {}
			for _, button in ipairs(bar.actionButtons or {}) do
				skip[button] = true
				secureDisableMouse(button)
			end
			disableMouseRecursive(bar, skip)
		end
	end

	local stanceHolder
	local function updateStanceVisibility()
		if not stanceHolder then
			return
		end
		if InCombatLockdown() then
			pendingOOC[#pendingOOC + 1] = updateStanceVisibility
			return
		end
		local forms = 0
		if GetNumShapeshiftForms then
			forms = GetNumShapeshiftForms() or 0
		end
		if issecretvalue and issecretvalue(forms) then
			forms = 1
		end
		local visibility = forms > 0 and "[vehicleui][overridebar][petbattle][possessbar] hide; show" or "hide"
		if stateOf(stanceHolder).quivis ~= visibility then
			stateOf(stanceHolder).quivis = visibility
			RegisterStateDriver(stanceHolder, "quivis", visibility)
		end
	end

	-- Stance bar (Blizzard 12.2 StanceBar / StanceButton1-10).
	local function setupStanceBar()
		if not (StanceBar and StanceBar.actionButtons) or stanceHolder then
			return
		end
		local buttons = {}
		for i, button in ipairs(StanceBar.actionButtons) do
			buttons[i] = button
			styleActionButton(button, 1, BUTTON_SIZE)
		end
		stanceHolder = createBar("QUI_StanceBar", 0, 132, BUTTON_SIZE * #buttons, "[vehicleui][overridebar][petbattle][possessbar] hide; show")
		registerButtonBar("stancebar", "Stance Bar", "actionbar", 21, stanceHolder, buttons, {
			enabled = true,
			anchor = "BOTTOM",
			x = 0,
			y = 132,
			buttonSize = BUTTON_SIZE,
			spacing = 0,
			scale = 1,
			orientation = "horizontal",
		})
		updateStanceVisibility()
		StanceBar:SetAlpha(0)
		StanceBar:EnableMouse(false)
		disableMouseRecursive(StanceBar)
	end
	setupStanceBar()

	-- Pet bar (Blizzard 12.2 PetActionBar / PetActionButton1-10).
	local petHolder
	local function setupPetBar()
		if not (PetActionBar and PetActionBar.actionButtons) or petHolder then
			return
		end
		local buttons = {}
		for i, button in ipairs(PetActionBar.actionButtons) do
			buttons[i] = button
			styleActionButton(button, 1, BUTTON_SIZE)
		end
		petHolder = createBar("QUI_PetActionBar", 0, 100, BUTTON_SIZE * #buttons, "[petbattle] hide; [novehicleui,pet,nooverridebar,nopossessbar] show; hide")
		registerButtonBar("petbar", "Pet Bar", "actionbar", 20, petHolder, buttons, {
			enabled = true,
			anchor = "BOTTOM",
			x = 0,
			y = 100,
			buttonSize = BUTTON_SIZE,
			spacing = 0,
			scale = 1,
			orientation = "horizontal",
		})
		PetActionBar:SetAlpha(0)
		PetActionBar:EnableMouse(false)
		disableMouseRecursive(PetActionBar)
	end
	setupPetBar()

	-- Possess bar.
	if PossessActionBar and PossessActionBar.actionButtons then
		local holder = createBar("QUI_PossessActionBar", 0, 100, 60, "[possessbar] show; hide")
		for i, button in ipairs(PossessActionBar.actionButtons) do
			button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
			button:SetScale(1)
			securePlace(button, holder, "TOPLEFT", "TOPLEFT", (i - 1) * BUTTON_SIZE, 0)
			styleActionButton(button, 1, BUTTON_SIZE)
		end
		PossessActionBar:SetAlpha(0)
		PossessActionBar:EnableMouse(false)
		disableMouseRecursive(PossessActionBar)
	end

	-- Extra action button (boss / dragonriding / quest button).
	local extraHolder = CreateFrame("Frame", "QUI_ExtraActionHolder", UIParent, "SecureHandlerStateTemplate")
	extraHolder:SetSize(BUTTON_SIZE, BUTTON_SIZE)
	extraHolder:SetPoint("BOTTOM", UIParent, "BOTTOM", 630, 0)
	extraHolder:SetFrameStrata("MEDIUM")
	extraHolder:SetFrameLevel(50)

	local extraScale = BUTTON_SIZE / 52
	local function setupExtraActionButton()
		local frame = _G.ExtraActionBarFrame
		if not frame or stateOf(frame).done then
			return
		end
		if InCombatLockdown() then
			pendingOOC[#pendingOOC + 1] = setupExtraActionButton
			return
		end
		stateOf(frame).done = true
		local button = frame.button or _G.ExtraActionButton1
		if button then
			styleActionButton(button, extraScale)
			if button.HotKey then
				local key = GetBindingKey("EXTRAACTIONBUTTON1")
				local text = key and GetBindingText(key, 1) or ""
				if text == "" then
					button.HotKey:SetText("")
					button.HotKey:Hide()
				else
					button.HotKey:SetText(text)
					button.HotKey:Show()
				end
			end
		end
		securePlace(frame, extraHolder, "CENTER", "CENTER", 0, 0)
		frame:SetScale(extraScale)
		frame:SetFrameStrata("MEDIUM")
		frame:SetFrameLevel(51)
		hooksecurefunc(frame, "SetParent", function(self, parent)
			if parent ~= extraHolder then
				securePlace(self, extraHolder, "CENTER", "CENTER", 0, 0)
			end
		end)
		if ExtraAbilityContainer then
			if ExtraAbilityContainer.SetScript then
				ExtraAbilityContainer:SetScript("OnShow", nil)
				ExtraAbilityContainer:SetScript("OnUpdate", nil)
			end
			if not stateOf(ExtraAbilityContainer).hooked then
				stateOf(ExtraAbilityContainer).hooked = true
				hooksecurefunc(ExtraAbilityContainer, "AddFrame", function(_, addedFrame)
					if addedFrame == ExtraActionBarFrame then
						securePlace(ExtraActionBarFrame, extraHolder, "CENTER", "CENTER", 0, 0)
					elseif addedFrame == ZoneAbilityFrame and ZoneAbilityFrame then
						local holder = stateOf(ZoneAbilityFrame).holder
						if holder then
							securePlace(ZoneAbilityFrame, holder, nil, nil, 0, 0, true)
						end
					end
				end)
			end
		end
	end

	-- Zone ability button (new expansion zone ability).
	local zoneHolder = CreateFrame("Frame", "QUI_ZoneAbilityHolder", UIParent, "SecureHandlerStateTemplate")
	zoneHolder:SetSize(52, 52)
	zoneHolder:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 170)
	zoneHolder:SetFrameStrata("MEDIUM")
	zoneHolder:SetFrameLevel(50)

	local function styleZoneButtons()
		local frame = _G.ZoneAbilityFrame
		if not frame or not frame.SpellButtonContainer then
			return
		end
		if frame.SpellButtonContainer.EnumerateActive then
			for button in frame.SpellButtonContainer:EnumerateActive() do
				if button and not stateOf(button).styled then
					stateOf(button).styled = true
					local icon = button.Icon
					if icon then
						icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
					end
					if button.NormalTexture then
						hideRegion(button.NormalTexture)
					end
					local highlight = button:GetHighlightTexture()
					if highlight then
						highlight:SetTexture(WHITE8X8)
						highlight:SetTexCoord(0, 1, 0, 1)
						highlight:SetVertexColor(1, 1, 1, 0.22)
						highlight:ClearAllPoints()
						highlight:SetAllPoints(button)
					end
					if button.Cooldown then
						button.Cooldown:ClearAllPoints()
						button.Cooldown:SetAllPoints(button.Icon or button)
						if button.Cooldown.SetDrawEdge then button.Cooldown:SetDrawEdge(true) end
					end
					if button.ChargeCooldown then
						button.ChargeCooldown:ClearAllPoints()
						button.ChargeCooldown:SetAllPoints(button.Icon or button)
					end
					if button.Count then
						button.Count:SetFont(FONT, 12, "OUTLINE")
						button.Count:SetTextColor(1, 1, 1, 1)
					end
				end
			end
		end
	end

	local function setupZoneAbility()
		local frame = _G.ZoneAbilityFrame
		if not frame or stateOf(frame).done then
			return
		end
		if InCombatLockdown() then
			pendingOOC[#pendingOOC + 1] = setupZoneAbility
			return
		end
		stateOf(frame).done = true
		stateOf(frame).holder = zoneHolder
		if frame.Style then
			frame.Style:SetAlpha(0)
			frame.Style:Hide()
		end
		securePlace(frame, zoneHolder, nil, nil, 0, 0, true)
		frame:SetFrameLevel(51)
		hooksecurefunc(frame, "SetParent", function(self, parent)
			if parent ~= zoneHolder then
				securePlace(self, zoneHolder, nil, nil, 0, 0, true)
			end
		end)
		if frame.UpdateDisplayedZoneAbilities then
			hooksecurefunc(frame, "UpdateDisplayedZoneAbilities", function()
				styleZoneButtons()
				C_Timer.After(0, styleZoneButtons)
			end)
		end
		styleZoneButtons()
	end

	-- Vehicle / dragonriding leave button.
	local leaveHolder = CreateFrame("Frame", "QUI_VehicleLeaveHolder", UIParent, "SecureHandlerStateTemplate")
	leaveHolder:SetSize(BUTTON_SIZE, BUTTON_SIZE)
	leaveHolder:SetPoint("BOTTOM", UIParent, "BOTTOM", -630, 0)
	leaveHolder:SetFrameStrata("MEDIUM")
	leaveHolder:SetFrameLevel(50)

	local function setupVehicleLeave()
		local button = _G.MainMenuBarVehicleLeaveButton or (MainActionBar and MainActionBar.VehicleLeaveButton)
		if not button or stateOf(button).done then
			return
		end
		if InCombatLockdown() then
			pendingOOC[#pendingOOC + 1] = setupVehicleLeave
			return
		end
		stateOf(button).done = true
		local function anchorVehicle(self)
			if self:GetParent() ~= leaveHolder then
				securePlace(self, leaveHolder, "CENTER", "CENTER", 0, 0)
			end
			local _, relativeTo = self:GetPoint(1)
			if relativeTo ~= leaveHolder then
				securePlace(self, leaveHolder, "CENTER", "CENTER", 0, 0)
			end
		end
		securePlace(button, leaveHolder, "CENTER", "CENTER", 0, 0)
		button:EnableMouse(true)
		button:SetScale(BUTTON_SIZE / 32)
		local normal = button:GetNormalTexture()
		if normal then normal:SetTexCoord(0.140625, 0.859375, 0.140625, 0.859375) end
		local pushed = button:GetPushedTexture()
		if pushed then pushed:SetTexCoord(0.140625, 0.859375, 0.140625, 0.859375) end
		local highlight = button:GetHighlightTexture()
		if highlight then
			highlight:SetTexture(WHITE8X8)
			highlight:SetTexCoord(0, 1, 0, 1)
			highlight:SetVertexColor(1, 1, 1, 0.22)
		end
		hooksecurefunc(button, "SetPoint", function(self)
			if self:GetParent() == leaveHolder then
				local _, relativeTo = self:GetPoint(1)
				if relativeTo ~= leaveHolder then
					securePlace(self, leaveHolder, "CENTER", "CENTER", 0, 0)
				end
			end
		end)
		hooksecurefunc(button, "SetParent", function(self)
			anchorVehicle(self)
		end)
	end

	-- Blizzard's skinned override action bar (dragonriding/skyriding and
	-- skinned vehicles) is hidden; re-home its functional buttons (skill
	-- buttons, leave vehicle and pitch controls) into our own transparent bars.
	local pitchHolder = CreateFrame("Frame", "QUI_VehiclePitchHolder", UIParent, "SecureHandlerStateTemplate")
	pitchHolder:SetSize(BUTTON_SIZE * 2, BUTTON_SIZE)
	pitchHolder:SetPoint("BOTTOM", UIParent, "BOTTOM", -630, 36)
	pitchHolder:SetFrameStrata("MEDIUM")
	pitchHolder:SetFrameLevel(50)

	local overrideHolder = createBar("QUI_OverrideActionBar", 0, 0, BUTTON_SIZE * 6, nil)
	-- Override holder is explicitly shown/hidden by the OverrideActionBar
	-- secure hooks through state-quivis; start hidden.
	overrideHolder:SetAttribute("state-quivis", false)

	local function setupOverrideControls()
		local bar = _G.OverrideActionBar
		if not bar or stateOf(bar).controlsDone then
			return
		end
		stateOf(bar).controlsDone = true
		local function isBarShown()
			if bar.IsShownBase then
				return bar:IsShownBase()
			end
			return bar:IsShown()
		end
		local function attach(button, parentFrame, holder, index, scale)
			if not button then
				return
			end
			securePlace(button, holder, "TOPLEFT", "TOPLEFT", index * BUTTON_SIZE, 0)
			button:EnableMouse(true)
			if scale then
				button:SetScale(scale)
			end
			local function sync()
				local shown = isBarShown() and (not parentFrame or parentFrame:IsShown())
				button:SetShown(not not shown)
			end
			if parentFrame then
				parentFrame:HookScript("OnShow", sync)
				parentFrame:HookScript("OnHide", sync)
			end
			bar:HookScript("OnShow", sync)
			bar:HookScript("OnHide", sync)
			sync()
		end
		attach(bar.LeaveButton, bar.leaveFrame, leaveHolder, 0, BUTTON_SIZE / 42)
		attach(bar.PitchUpButton, bar.pitchFrame, pitchHolder, 0, BUTTON_SIZE / 34)
		attach(bar.PitchDownButton, bar.pitchFrame, pitchHolder, 1, BUTTON_SIZE / 34)

		-- Re-home the six override/dragonriding skill buttons.
		local spellButtons = {}
		for i = 1, 6 do
			local button = bar["SpellButton" .. i] or _G["OverrideActionBarButton" .. i]
			if button then
				spellButtons[i] = button
				styleActionButton(button, 1, BUTTON_SIZE)
			end
		end
		if #spellButtons > 0 then
			registerButtonBar("overridebar", "Dragonriding / Override Bar", "actionbar", 19, overrideHolder, spellButtons, {
				enabled = true,
				anchor = "BOTTOM",
				x = 0,
				y = 0,
				buttonSize = BUTTON_SIZE,
				spacing = 2,
				scale = 1,
				orientation = "horizontal",
			})
			if bar.GetAttribute then
				local page = bar:GetAttribute("actionpage")
				if page then
					overrideHolder:SetAttribute("actionpage", page)
				end
			end
		end

		-- Synchronize secure visibility and actionpage between Blizzard's
		-- OverrideActionBar and our holders. Running in the restricted
		-- environment keeps this working in combat without taint.
		if not stateOf(bar).quiWrapped then
			stateOf(bar).quiWrapped = true
			secureSetup:SetFrameRef("quiMainBar", mainBar)
			secureSetup:SetFrameRef("quiOverrideBar", overrideHolder)
			secureSetup:WrapScript(bar, "OnShow", [[
				local main = control:GetFrameRef("quiMainBar")
				local ov = control:GetFrameRef("quiOverrideBar")
				if main then main:SetAttribute("state-overrideactive", true) end
				if ov then ov:SetAttribute("state-quivis", true) end
			]])
			secureSetup:WrapScript(bar, "OnHide", [[
				local main = control:GetFrameRef("quiMainBar")
				local ov = control:GetFrameRef("quiOverrideBar")
				if main then main:SetAttribute("state-overrideactive", false) end
				if ov then ov:SetAttribute("state-quivis", false) end
			]])
			secureSetup:WrapScript(bar, "OnAttributeChanged", [[
				if name == "actionpage" then
					local ov = control:GetFrameRef("quiOverrideBar")
					if ov then ov:SetAttribute("actionpage", value) end
				end
			]])
		end
		local shown = isBarShown()
		if mainBar then
			mainBar:SetAttribute("state-overrideactive", shown)
		end
		overrideHolder:SetAttribute("state-quivis", shown)
	end

	local function hideOverrideBar()
		local bar = _G.OverrideActionBar
		if bar then
			if InCombatLockdown() then
				pendingOOC[#pendingOOC + 1] = hideOverrideBar
				return
			end
			setupOverrideControls()
			bar:SetAlpha(0)
			bar:EnableMouse(false)
			-- The skill buttons have been reparented to our override holder;
			-- only disable mouse on the hidden bar's remaining descendants.
			local skip = {}
			for i = 1, 6 do
				local button = _G["OverrideActionBarButton" .. i]
				if button then
					skip[button] = true
				end
			end
			disableMouseRecursive(bar, skip)
		end
	end
	hideOverrideBar()

	setupExtraActionButton()
	setupZoneAbility()
	setupVehicleLeave()

	local function registerHolderEntry(id, label, holder, defaults, order)
		FrameConfig:Register({
			id = id,
			label = label,
			category = "actionbar",
			order = order,
			defaults = defaults,
			fields = {
				{ key = "enabled", name = "Show Bar", type = "toggle", width = "full" },
				{ key = "scale", name = "Scale", type = "range", min = 0.4, max = 2.0, step = 0.05, bigStep = 0.1 },
			},
			getFrame = function() return holder end,
			apply = function(cfg)
				holder:ClearAllPoints()
				holder:SetPoint(cfg.anchor or "BOTTOM", UIParent, cfg.anchor or "BOTTOM", floor((cfg.x or 0) + 0.5), floor((cfg.y or 0) + 0.5))
				holder:SetScale(tonumber(cfg.scale) or 1)
				if cfg.enabled == false then
					holder:Hide()
				else
					holder:Show()
				end
			end,
		})
	end
	registerHolderEntry("extraAction", "Extra Action Button", extraHolder, { enabled = true, anchor = "BOTTOM", x = 630, y = 0, scale = 1 }, 23)
	registerHolderEntry("zoneAbility", "Zone Ability Button", zoneHolder, { enabled = true, anchor = "BOTTOM", x = 0, y = 170, scale = 1 }, 24)
	registerHolderEntry("vehicleLeave", "Vehicle Leave Button", leaveHolder, { enabled = true, anchor = "BOTTOM", x = -630, y = 0, scale = 1 }, 25)
	registerHolderEntry("vehiclePitch", "Vehicle Pitch Buttons", pitchHolder, { enabled = true, anchor = "BOTTOM", x = -630, y = 36, scale = 1 }, 26)

	local function updateExtraHotkey()
		local button = _G.ExtraActionButton1
		local buttonState = button and stateOf(button)
		if button and button.HotKey and buttonState and not buttonState.hotkeyHooked then
			buttonState.hotkeyHooked = true
			button:HookScript("OnShow", function()
				local key = GetBindingKey("EXTRAACTIONBUTTON1")
				local text = key and GetBindingText(key, 1) or ""
				if text == "" then
					button.HotKey:SetText("")
					button.HotKey:Hide()
				else
					button.HotKey:SetText(text)
					button.HotKey:Show()
				end
			end)
		end
	end

	local function updateStanceHotkeys()
		if not StanceBar or not StanceBar.actionButtons then
			return
		end
		for i, button in ipairs(StanceBar.actionButtons) do
			if button.HotKey then
				local key = GetBindingKey("SHAPESHIFTBUTTON" .. i)
				local text = key and GetBindingText(key, 1) or ""
				if text == "" then
					button.HotKey:SetText("")
					button.HotKey:Hide()
				else
					button.HotKey:SetText(text)
					button.HotKey:Show()
				end
			end
		end
	end

	local events = {
		"ACTIONBAR_PAGE_CHANGED",
		"UPDATE_BONUS_ACTIONBAR",
		"UPDATE_VEHICLE_ACTIONBAR",
		"UPDATE_OVERRIDE_ACTIONBAR",
		"UPDATE_SHAPESHIFT_FORM",
		"UPDATE_SHAPESHIFT_FORMS",
		"UPDATE_SHAPESHIFT_COOLDOWN",
		"UPDATE_POSSESS_BAR",
		"PET_BAR_UPDATE",
		"PET_BAR_UPDATE_USABLE",
		"PET_UI_UPDATE",
		"UNIT_ENTERED_VEHICLE",
		"UNIT_EXITED_VEHICLE",
		"VEHICLE_UPDATE",
		"PLAYER_ENTERING_WORLD",
		"UPDATE_BINDINGS",
	}
	local textOnlyEvents = {
		UPDATE_SHAPESHIFT_COOLDOWN = true,
		PET_BAR_UPDATE = true,
		PET_BAR_UPDATE_USABLE = true,
		PET_UI_UPDATE = true,
	}

	local function refreshActionButtons()
		-- Never call Blizzard's ActionButton mixin UpdateAction/Update from
		-- addon context in 12.2: those methods write mixin state and
		-- SetAttribute/protected cooldown state, which taints later secure
		-- OnEvent/OnShow execution of Blizzard's own action buttons. Only
		-- refresh our own text layout; Blizzard's events update the buttons.
		for button in pairs(styledButtons) do
			applyButtonTextLayout(button)
		end
	end

	local watcher = CreateFrame("Frame")
	for _, event in ipairs(events) do
		watcher:RegisterEvent(event)
	end
	watcher:SetScript("OnEvent", function(_, event, ...)
		if textOnlyEvents[event] then
			if event ~= "UPDATE_SHAPESHIFT_COOLDOWN" then
				C_Timer.After(0, function()
					for button in pairs(styledButtons) do
						applyButtonTextLayout(button)
					end
					updateStanceHotkeys()
				end)
			end
			if event == "UPDATE_SHAPESHIFT_FORMS" or event == "UPDATE_SHAPESHIFT_FORM" or event == "PLAYER_ENTERING_WORLD" then
				updateStanceVisibility()
			end
			return
		end
		if event == "UPDATE_SHAPESHIFT_FORMS" or event == "UPDATE_SHAPESHIFT_FORM" or event == "PLAYER_ENTERING_WORLD" then
			updateStanceVisibility()
		end
		if event == "UPDATE_BINDINGS" then
			updateStanceHotkeys()
			if ExtraActionButton1 and ExtraActionButton1.HotKey then
				local key = GetBindingKey("EXTRAACTIONBUTTON1")
				local text = key and GetBindingText(key, 1) or ""
				if text == "" then
					ExtraActionButton1.HotKey:SetText("")
					ExtraActionButton1.HotKey:Hide()
				else
					ExtraActionButton1.HotKey:SetText(text)
					ExtraActionButton1.HotKey:Show()
				end
			end
			C_Timer.After(0, function()
				for button in pairs(styledButtons) do
					applyButtonTextLayout(button)
				end
				updateStanceHotkeys()
			end)
			return
		end
		if event == "ADDON_LOADED" then
			return
		end
		C_Timer.After(0, function()
			refreshActionButtons()
			updateStanceHotkeys()
			updateExtraHotkey()
		end)
		C_Timer.After(0.25, function()
			refreshActionButtons()
		end)
	end)

	watcher:RegisterEvent("ADDON_LOADED")
	watcher:HookScript("OnEvent", function(_, event, addon)
		if event == "ADDON_LOADED" then
			if addon == "Blizzard_OverrideActionBar" then
				hideOverrideBar()
			elseif addon == "Blizzard_ZoneAbility" then
				setupZoneAbility()
			elseif addon == "Blizzard_ActionBar" then
				setupStanceBar()
				setupPetBar()
			elseif addon == "Blizzard_StatusTrackingBar" then
				hideRegionTree(_G.StatusTrackingBarManager)
				if _G.MainStatusTrackingBarContainer then
					hideRegionTree(_G.MainStatusTrackingBarContainer)
				end
				if _G.SecondaryStatusTrackingBarContainer then
					hideRegionTree(_G.SecondaryStatusTrackingBarContainer)
				end
			end
		end
	end)

	-- Hide the 12.2 XP/reputation/honor tracking bar without tainting its frames.
	hideRegionTree(_G.StatusTrackingBarManager)
	if _G.MainStatusTrackingBarContainer then
		hideRegionTree(_G.MainStatusTrackingBarContainer)
	end
	if _G.SecondaryStatusTrackingBarContainer then
		hideRegionTree(_G.SecondaryStatusTrackingBarContainer)
	end

	-- Run an initial refresh after all Blizzard bars have settled.
	C_Timer.After(0, function()
		refreshActionButtons()
		updateStanceHotkeys()
		updateExtraHotkey()
	end)
	return
end

local ActionBar = QUI:NewModule("ActionBar","AceEvent-3.0")
local skin_transparent_button = QUI.skin_transparent_button
do
	local KillFrame = QUI.KillFrame
	KillFrame(MultiBarBottomLeft)
	KillFrame(MultiBarBottomRight)
	KillFrame(MultiBarLeft)
	KillFrame(MultiBarRight)
	-- Hide MultiBar Buttons, but keep the bars alive

	if WOW_PROJECT_ID ~= WOW_PROJECT_MAINLINE and WOW_PROJECT_ID ~= WOW_PROJECT_CAMELOT then
		for i=1,12 do
			KillFrame(_G["ActionButton" .. i])
			KillFrame(_G["MultiBarBottomLeftButton" .. i])
			KillFrame(_G["MultiBarBottomRightButton" .. i])
			KillFrame(_G["MultiBarLeftButton" .. i])
			KillFrame(_G["MultiBarRightButton" .. i])
			KillFrame(_G["VehicleMenuBarActionButton" .. i])
			KillFrame(_G["OverrideActionBarButton" .. i])
			KillFrame(_G["MultiCastActionButton" .. i])
		end
	end
	if WOW_PROJECT_ID ~= WOW_PROJECT_MAINLINE and WOW_PROJECT_ID ~= WOW_PROJECT_CAMELOT then
		if ActionBarController then
			ActionBarController:UnregisterAllEvents()
		end
		ActionBarController:RegisterEvent('PLAYER_ENTERING_WORLD')
	end
	KillFrame(MainMenuBar)
	if WOW_PROJECT_ID ~= WOW_PROJECT_MAINLINE and WOW_PROJECT_ID ~= WOW_PROJECT_CAMELOT then
		if MicroButtonAndBagsBar then
			MicroButtonAndBagsBar:Show()
		end
		KillFrame(MicroButtonAndBagsBar)
	end
	KillFrame(MainMenuBarArtFrame)
	KillFrame(StatusTrackingBarManager)
	KillFrame(StanceBarFrame)
	KillFrame(OverrideActionBar)
	KillFrame(PossessBarFrame)
	KillFrame(PetActionBarFrame)
	KillFrame(MultiCastActionBarFrame)
end
local sformat = string.format
local GetBindingKey = GetBindingKey

local function getbindingkeyandfiltering(str)
	local text = GetBindingKey(str)
	if text then
		local n = text:len()
		if n > 1 then
			text = gsub(text, 'SHIFT%-', "S")
			text = gsub(text, 'ALT%-', "A")
			text = gsub(text, 'CTRL%-', "C")
			text = gsub(text, 'BUTTON', "MwB")
			text = gsub(text, 'MOUSEWHEELUP', "MwU")
			text = gsub(text, 'MOUSEWHEELDOWN', "MwD")
			text = gsub(text, 'NUMPAD', "Num")
			text = gsub(text, 'PAGEUP', "PgUp")
			text = gsub(text, 'PAGEDOWN', "PgDn")
			text = gsub(text, 'SPACE', "SpB")
			text = gsub(text, 'INSERT', "Ins")
			text = gsub(text, 'HOME', "Hm")
			text = gsub(text, 'DELETE', "Del")
			text = gsub(text, 'NMULTIPLY', "*")
			text = gsub(text, 'NMINUS', "-")
			text = gsub(text, 'NPLUS', "+")
			text = gsub(text, 'NEQUALS', "=")
		end
	end
	return text
end

local nop = nop
local HasVehicleActionBar = HasVehicleActionBar or nop
local HasOverrideActionBar = HasOverrideActionBar or nop
local HasTempShapeshiftActionBar = HasTempShapeshiftActionBar or nop
local HasBonusActionBar = HasBonusActionBar or nop
local GetVehicleBarIndex = GetVehicleBarIndex or nop
local GetBonusBarIndex = GetBonusBarIndex or nop
local GetOverrideBarIndex = GetOverrideBarIndex or nop
local GetTempShapeshiftBarIndex = GetTempShapeshiftBarIndex or nop
local GetActionBarPage = GetActionBarPage
local MainMenuBarArtFrameOrMenuBar = MainMenuBarArtFrame or MainMenuBar
local IsActionInRange = IsActionInRange
local UnitExists = UnitExists
local C_Timer = C_Timer
local NewTicker = C_Timer.NewTicker
local RegisterStateDriver = RegisterStateDriver
local CreateFramePool = CreateFramePool
local wipe = wipe
local GetTime = GetTime

local function get_action_bar_page()
	if HasVehicleActionBar() then
		return GetVehicleBarIndex()
	elseif HasOverrideActionBar() then
		return GetOverrideBarIndex()
	elseif HasTempShapeshiftActionBar() then
		return GetTempShapeshiftBarIndex()
	elseif HasBonusActionBar() then
		return GetBonusBarIndex()
	end
	local page = MainMenuBarArtFrameOrMenuBar:GetAttribute("actionpage")
	if page == nil then
		page = GetActionBarPage()
	end
	return page
end

local GameTooltip_SetDefaultAnchor = GameTooltip_SetDefaultAnchor
local GameTooltip = GameTooltip
local UIParent = UIParent

local function action_button_onenter(actionbutton)
	GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
	local action = actionbutton:GetAttribute("action")
	if action < 13 then
		action = (get_action_bar_page()-1)*12+action
	end
	GameTooltip:SetAction(action)
end

local function action_button_onleave()
	GameTooltip:Hide()
end

local UnitOnTaxi = UnitOnTaxi
local CanExitVehicle = CanExitVehicle or nop
local UnitControllingVehicle = UnitControllingVehicle or nop
local TAXI_CANCEL_DESCRIPTION = TAXI_CANCEL_DESCRIPTION
local BINDING_NAME_VEHICLEEXIT = BINDING_NAME_VEHICLEEXIT
local CreateFrame = CreateFrame
local IsUsableAction = IsUsableAction
local GetActionCount = GetActionCount
local GetActionTexture = GetActionTexture
local GetActionCharges = GetActionCharges
local GetActionCooldown = GetActionCooldown
local GetSpellCooldown = GetSpellCooldown
local C_Spell_GetSpellCooldown
if C_Spell then
	C_Spell_GetSpellCooldown = C_Spell.GetSpellCooldown
end

local FlyoutHasSpell = FlyoutHasSpell
local GetMacroSpell = GetMacroSpell
local GetActionInfo = GetActionInfo

local function leavevehicle_button_onenter(actionbutton)
	local text
	if UnitOnTaxi("player") then
		text = TAXI_CANCEL_DESCRIPTION
	elseif UnitControllingVehicle("player") and CanExitVehicle() then
		text = BINDING_NAME_VEHICLEEXIT
	end
	if text then
		GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
		GameTooltip:SetText(text)
	end
end

local function create(frame,ipstart,location,width,macro,vehicle)
	local templatename = "ActionButtonTemplate, SecureActionButtonTemplate"
	if vehicle then
		templatename = "ActionButtonTemplate, InsecureActionButtonTemplate"
	end
	local actionbutton = CreateFrame("Button",nil,frame,templatename)
	location = location * width
	actionbutton:SetPoint("TOPLEFT",frame,"TOPLEFT",location,0)
	actionbutton:SetPoint("BOTTOMLEFT",frame,"BOTTOMLEFT",location,0)
	actionbutton:SetWidth(width)
	local texture = actionbutton:CreateTexture(nil,"OVERLAY")
	texture:SetTexCoord(0.1,0.9,0.1,0.9)
	texture:SetAllPoints(actionbutton)
	actionbutton:SetMouseClickEnabled(true)
	actionbutton:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
	if vehicle then
		texture:SetTexture([[Interface\Icons\Spell_Shadow_SacrificialShield]])
		actionbutton:SetScript("OnClick",function()
			if UnitOnTaxi("player") and TaxiRequestEarlyLanding then
				TaxiRequestEarlyLanding()
			elseif UnitControllingVehicle and UnitControllingVehicle("player") and CanExitVehicle() then
				VehicleExit()
			elseif PetDismiss then
				PetDismiss()
			end
		end)
	else
		texture:SetTexture(GetActionTexture(ipstart))
		actionbutton:SetAttribute("type", "action")
		actionbutton:SetAttribute("action", ipstart)
	end
	skin_transparent_button(actionbutton)
	actionbutton[2] = texture
	local cd = CreateFrame("Cooldown", nil, actionbutton, "CooldownFrameTemplate")
	cd:SetHideCountdownNumbers(true)
	actionbutton[3] = cd
	local charges = actionbutton:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	charges:SetPoint("BOTTOMRIGHT", actionbutton, "BOTTOMRIGHT",0, 0)
	charges:SetFont([[FONTS\FRIZQT__.ttf]],12)
	actionbutton[4] = charges
	local keybind = actionbutton:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	keybind:SetPoint("TOPRIGHT", actionbutton, "TOPRIGHT",0, 0)
	keybind:SetFont([[FONTS\FRIZQT__.ttf]],12)
	keybind:SetIndentedWordWrap(true)
	actionbutton[5] = keybind
	local cd_text = actionbutton:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	cd_text:SetPoint("CENTER", actionbutton, "CENTER",0, 0)
	cd_text:SetFont([[FONTS\FRIZQT__.ttf]],12)
	actionbutton[6] = cd_text
	local onenter = action_button_onenter
	if vehicle then
		onenter = leavevehicle_button_onenter
	end
	actionbutton:SetScript("OnEnter",onenter)
	actionbutton:SetScript("OnLeave",action_button_onleave)
	return actionbutton
end

local function maincofunc()
--	RegisterStateDriver(OverrideActionBar, "visibility", "[overridebar][vehicleui][possessbar,@vehicle,exists] show; hide")
	local gcd = 1.5
	local function update(index,button,gtime,current_page)
		if index < 13 then
			index = (current_page-1)*12+index
		end
		local texture = button[2]
		texture:SetTexture(GetActionTexture(index))
		local usable,oom = IsUsableAction(index)
		local alpha = usable and 1 or 0.3
		if oom then
			texture:SetVertexColor(0.1,0.1,1,alpha)
		else
			texture:SetVertexColor(1,1,1,alpha)
		end
		local currentCharges, maxCharges, cooldownStart, cooldownDuration, chargeModRate = GetActionCharges(index)
		local gg
		if currentCharges == maxCharges then
			cooldownStart,cooldownDuration,chargeModRate = GetActionCooldown(index)
			if maxCharges == 0 then
				local counts = GetActionCount(index)
				if counts~=0 then
					button[4]:SetText(counts)
				else
					button[4]:SetText(nil)
				end
			else
				button[4]:SetText(currentCharges)
			end
			if cooldownDuration <= gcd then
				if cooldownDuration == 0.001 then
					button[3]:SetCooldown(gtime,2147483647)
				else
					button[3]:SetCooldown(cooldownStart,cooldownDuration,chargeModRate)					
				end
				button[6]:SetText(nil)
				return
			end
		else
			button[4]:SetText(currentCharges)
		end
		if chargeModRate  == 0.001 then
			button[3]:SetCooldown(gtime,2147483647)
		else
			button[3]:SetCooldown(cooldownStart,cooldownDuration,chargeModRate)
		end
		gg = cooldownStart+cooldownDuration-gtime
		local cd = button[6]
		if gg < 0 then
			cd:SetText(nil)
			return
		elseif 30 < gg then
			cd:SetFormattedText("%.0f",gg)
			cd:SetTextColor(0,0,1,1)
		else
			cd:SetFormattedText("%.1f",gg)
			if 3 < gg then
				cd:SetTextColor(1,1,1,1)
			else
				cd:SetTextColor(1,0,0,1)
			end
		end
		return true
	end
	local buttons={}
	local function actionbar(start,...)
		local frame = CreateFrame("Frame",nil, UIParent,"SecureHandlerStateTemplate")
		frame:SetPoint(...)
		frame:SetSize(360,30)
		RegisterStateDriver(frame, "visibility", "[petbattle] hide; show")
		frame:SetAttribute("_onstate-visibility",[[
			if self:IsShown() then
				self:Hide()
			else
				self:Show()
			end
		]])
		start = start * 12
		local macro = start == 0
		for i = 1,12 do
			buttons[#buttons+1] = create(frame,i+start,i-1,30,macro)
		end
		if macro then
			RegisterStateDriver(frame, "page", "[possessbar] 12; [overridebar] 14; [shapeshift] 13; [form,noform] 0; [bar:1] 1; [bar:2] 2; [bar:3] 3; [bar:4] 4; [bar:5] 5; [bar:6] 6")
			
			if MainMenuBarArtFrame then
				frame:SetFrameRef("MainMenuBarArtFrame", MainMenuBarArtFrame)
				frame:SetAttribute("_onstate-page", [[self:GetFrameRef("MainMenuBarArtFrame"):SetAttribute("actionpage", newstate)]])
			else
				frame:SetFrameRef("MainMenuBar", MainMenuBar)
				frame:SetAttribute("_onstate-page", [[self:GetFrameRef("MainMenuBar"):SetAttribute("actionpage", newstate)]])
			end
		end
		return frame
	end
	local frame0 = actionbar(0,"BOTTOM",UIParent,"BOTTOM",0,0)
	actionbar(1,"BOTTOM",UIParent,"BOTTOM",-370,30)
	actionbar(2,"BOTTOM",UIParent,"BOTTOM",-370,0)
	actionbar(3,"BOTTOM",UIParent,"BOTTOM",370,30)
	actionbar(4,"BOTTOM",UIParent,"BOTTOM",0,30)
	actionbar(5,"BOTTOM",UIParent,"BOTTOM",370,0)
	local extrabuttonframe = CreateFrame("Frame",nil, UIParent)
	extrabuttonframe:SetPoint("BOTTOM",UIParent,"BOTTOM",630,0)
	extrabuttonframe:SetSize(30,30)
	local extrabutton = create(extrabuttonframe,169,0,30)
	buttons[169] = extrabutton
	local leavevehiclebuttonframe = CreateFrame("Frame",nil, UIParent)
	leavevehiclebuttonframe:SetPoint("BOTTOM",UIParent,"BOTTOM",-165,60)
	leavevehiclebuttonframe:SetSize(30,30)
	local leavevehiclebutton = create(leavevehiclebuttonframe,0,0,30,nil,true)
	local leavevehiclebuttontexture = leavevehiclebutton[2]
	local current = coroutine.running()
	local function resume(...)
		QUI.resume(current,...)
	end
	do
		local tbls 
		if (WOW_PROJECT_ID == WOW_PROJECT_MAINLINE or WOW_PROJECT_ID == WOW_PROJECT_CAMELOT) then
			tbls = {{"ACTIONBAR_UPDATE_STATE","ACTIONBAR_UPDATE_USABLE","COMPANION_UPDATE","PLAYER_TALENT_UPDATE","ACTIONBAR_UPDATE_USABLE","SPELL_UPDATE_CHARGES","PLAYER_REGEN_ENABLED","PLAYER_REGEN_DISABLED","PLAYER_ENTER_COMBAT","PLAYER_LEAVE_COMBAT"
--[[
			,"ACTION_RANGE_CHECK_UPDATE"
]]
		},
		{"UPDATE_BINDINGS","ACTIVE_TALENT_GROUP_CHANGED","UPDATE_SHAPESHIFT_FORMS","ACTIONBAR_PAGE_CHANGED","UPDATE_SHAPESHIFT_COOLDOWN","UPDATE_BONUS_ACTIONBAR","UPDATE_VEHICLE_ACTIONBAR","UPDATE_OVERRIDE_ACTIONBAR","UPDATE_SHAPESHIFT_FORM","UPDATE_EXTRA_ACTIONBAR","UPDATE_SHAPESHIFT_FORMS","UPDATE_SHAPESHIFT_USABLE","UNIT_ENTERED_VEHICLE",
		"UNIT_ENTERING_VEHICLE","UNIT_EXITED_VEHICLE","VEHICLE_UPDATE","PLAYER_EQUIPMENT_CHANGED",

		"ACTIONBAR_SHOWGRID","ACTIONBAR_HIDEGRID","ACTIONBAR_SLOT_CHANGED","UPDATE_BINDINGS","LEARNED_SPELL_IN_TAB","SPELL_UPDATE_ICON","SPELL_UPDATE_CHARGES",
		"UNIT_SPELLCAST_INTERRUPTED","UNIT_SPELLCAST_SUCCEEDED","UNIT_SPELLCAST_START","UNIT_SPELLCAST_STOP",
		"UNIT_SPELLCAST_CHANNEL_START","UNIT_SPELLCAST_CHANNEL_STOP","UNIT_SPELLCAST_SENT",
		"UPDATE_SHAPESHIFT_FORM","UPDATE_SHAPESHIFT_FORMS","UPDATE_SHAPESHIFT_USABLE","UPDATE_BONUS_ACTIONBAR","UNIT_DISPLAYPOWER","UPDATE_POSSESS_BAR","UNIT_INVENTORY_CHANGED","UNIT_MODEL_CHANGED"
		},
		{"SPELL_ACTIVATION_OVERLAY_GLOW_SHOW","SPELL_ACTIVATION_OVERLAY_GLOW_HIDE"},{"LOADING_SCREEN_DISABLED","UPDATE_MOUSEOVER_UNIT"},{"PLAYER_TARGET_CHANGED","PLAYER_FOCUS_CHANGED"}}
		else
			tbls = {{"ACTIONBAR_UPDATE_STATE","ACTIONBAR_UPDATE_COOLDOWN","ACTIONBAR_UPDATE_USABLE","PLAYER_REGEN_ENABLED","PLAYER_REGEN_DISABLED","PLAYER_ENTER_COMBAT","PLAYER_LEAVE_COMBAT"},{"UPDATE_BINDINGS","UPDATE_BONUS_ACTIONBAR","UPDATE_SHAPESHIFT_FORM","UPDATE_SHAPESHIFT_FORMS","UPDATE_SHAPESHIFT_USABLE"},
		{},{"LOADING_SCREEN_DISABLED","UPDATE_MOUSEOVER_UNIT"}}
		end
		for j = 1, #tbls do
			local tbl = tbls[j]
			for i = 1, #tbl do
				ActionBar:RegisterEvent(tbl[i],resume,j)
			end
		end
	end
	
	local function resume4()
		coroutine.resume(current,4)
	end
	local ticker
	local function updaterange(i,button,current_page)
		if i < 13 then
			i = (current_page-1)*12+i
		end
		local inrange = IsActionInRange(i)
		local r,g,b,a
		if inrange then
			r,g,b,a = 0,1,0,1
		elseif inrange == false then
			r,g,b,a = 1,0,0,1
		else
			r,g,b,a = 1,1,1,1
		end
		button[4]:SetTextColor(r,g,b,a)
		button[5]:SetTextColor(r,g,b,a)
	end

	local cds = {}
	local tag,arg1,arg2,arg3,arg4 = 2, nil, nil, nil, nil
	local spell_activation_pool = CreateFramePool("Frame",UIParent,"ActionBarButtonSpellActivationAlert")
	while true do
		repeat
		local gtime = GetTime()
		local gcds,gcdt
		if C_Spell_GetSpellCooldown then
			local gcd_tb = C_Spell_GetSpellCooldown(61304)
			gcds, gcdt = gcd_tb.startTime, gcd_tb.duration
		else
			gcds,gcdt = GetSpellCooldown(61304)
		end
		if 0~= gcdt then
			gcd = gcdt + 0.01
		end
		if 3 < tag then
			local current_page = get_action_bar_page()
			for i=1,#cds do
				local e = cds[i]
				update(e,buttons[e],gtime,current_page)
			end
			for i=1,#buttons do
				updaterange(i,buttons[i],current_page)
			end
			updaterange(169,extrabutton,current_page)
			break
		elseif tag == 3 then
			local current_page = get_action_bar_page()
			for i=1,#buttons do
				local j = i
				if i < 13 then
					j = (current_page-1)*12+j
				end
				local actionType, id, subType = GetActionInfo(j);
				local isthisspell = false
				if actionType == "spell" and id == arg2 then
					isthisspell = true
				elseif actionType == "macro" then
					local spellId = GetMacroSpell(id)
					if spellId and spellId == arg2 then
						isthisspell = true
					end
				elseif actionType == "flyout" and FlyoutHasSpell(id, arg2) then
					isthisspell = true
				end
				if isthisspell then
					local button = buttons[i]
					if button then
						local overlay = button.overlay
						if arg1 == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" then
							if overlay == nil then
								overlay = spell_activation_pool:Acquire()
								button.cooldown = button[3]
								button.overlay = overlay
								overlay:SetParent(button);
								overlay:ClearAllPoints();
								local frameWidth, frameHeight = button:GetSize();
								overlay:SetSize(frameWidth * 1.4, frameHeight * 1.4);
								overlay:SetPoint("TOPLEFT", button, "TOPLEFT", -frameWidth * 0.2, frameHeight * 0.2);
								overlay:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", frameWidth * 0.2, -frameHeight * 0.2);
							end
							local ProcStartAnim = overlay.ProcStartAnim
							if ProcStartAnim then
								if ProcStartAnim:IsPlaying() then
									ProcStartAnim:Stop();
								end
								ProcStartAnim:Play();
							elseif overlay.animOut then
								if overlay.animOut:IsPlaying() then
									overlay.animOut:Stop();
								end
								overlay.animIn:Play();
							end
							overlay:Show()
						elseif overlay then
							spell_activation_pool:Release(overlay)
							button.cooldown = nil
							button.overlay = nil
						end
					end
				end
			end
			break
		end
		if tag == 2 then
			for i=1,12 do
				buttons[i][5]:SetText(getbindingkeyandfiltering("ACTIONBUTTON"..i))
				buttons[i+24][5]:SetText(getbindingkeyandfiltering("MULTIACTIONBAR3BUTTON"..i))
				buttons[i+36][5]:SetText(getbindingkeyandfiltering("MULTIACTIONBAR4BUTTON"..i))
				buttons[i+48][5]:SetText(getbindingkeyandfiltering("MULTIACTIONBAR2BUTTON"..i))
				buttons[i+60][5]:SetText(getbindingkeyandfiltering("MULTIACTIONBAR1BUTTON"..i))
			end
			if UnitOnTaxi("player") or (UnitControllingVehicle and UnitControllingVehicle("player") and CanExitVehicle()) then
				leavevehiclebuttontexture:Show()
			else
				leavevehiclebuttontexture:Hide()
			end
			tag = 1
		end
		if tag == 1 then
			wipe(cds)
			local current_page = get_action_bar_page()
			for i=1,#buttons do
				if update(i,buttons[i],gtime,current_page) then
					cds[#cds+1] = i
				end
			end
			if update(169,extrabutton,gtime,current_page) then
				cds[#cds+1] = 169
			end
		end
		until true
		if tag == 1 or tag == 5 then
			if #cds~= 0 or UnitExists("target") or UnitExists("focus") then
				if ticker == nil then
					ticker = NewTicker(0.1,resume4)
				end
			else
				if ticker then
					ticker:Cancel()
					ticker=nil
				end
			end
		end
		tag,arg1,arg2,arg3,arg4 = coroutine.yield()
	end
end

coroutine.wrap(maincofunc)()
