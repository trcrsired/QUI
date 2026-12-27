local QUI = LibStub("AceAddon-3.0"):GetAddon("QUI")

if WOW_PROJECT_ID ~= WOW_PROJECT_MAINLINE and WOW_PROJECT_ID ~= WOW_PROJECT_CAMELOT then

do
local microbar = CreateFrame("Frame",nil,UIParent)
microbar:SetPoint("TOPLEFT",UIParent,"TOPLEFT",0,0)
local MICRO_BUTTONS = MICRO_BUTTONS
local _G = _G
local width,height=_G[MICRO_BUTTONS[1]]:GetSize()
microbar:SetSize(width,height*#MICRO_BUTTONS)
QUI.microbar = microbar
local MICRO_BUTTONS = MICRO_BUTTONS

if GuildMicroButton then
QUI.KillFrame(GuildMicroButton.NotificationOverlay)
end

local function on_enter()
	for i=1,#MICRO_BUTTONS do
		local microbutton = _G[MICRO_BUTTONS[i]]
		local pushed = microbutton:GetPushedTexture()
		local normal = microbutton:GetNormalTexture()
		local disabled = microbutton:GetDisabledTexture()
		pushed:SetAlpha(1)
		normal:SetAlpha(1)
		if disabled then
			disabled:SetAlpha(1)
		end
	end
	MicroButtonPortrait:Show()
	if GuildMicroButtonTabard then
		GuildMicroButtonTabard:Show()
	end
end
MainMenuBarPerformanceBar:SetAlpha(0)
MainMenuBarPerformanceBar:SetScale(0.00001)
local function on_leave()
	for i=1,#MICRO_BUTTONS do
		local microbutton = _G[MICRO_BUTTONS[i]]
		local pushed = microbutton:GetPushedTexture()
		local normal = microbutton:GetNormalTexture()
		local disabled = microbutton:GetDisabledTexture()
		pushed:SetAlpha(0)
		normal:SetAlpha(0)
		if disabled then
			disabled:SetAlpha(0)
		end
	end
	MicroButtonPortrait:Hide()
	if GuildMicroButtonTabard then
		GuildMicroButtonTabard:Hide()
	end
end
if GuildMicroButtonTabard then
GuildMicroButtonTabard.background:SetParent(GuildMicroButtonTabard)
GuildMicroButtonTabard.background:SetTexCoord(0.17, 0.87, 0.5, 0.908)
end
MicroButtonPortrait:SetAllPoints(CharacterMicroButton)
on_leave()

for i=1,#MICRO_BUTTONS do
	local microbutton = _G[MICRO_BUTTONS[i]]
	local pushed = microbutton:GetPushedTexture()
	local normal = microbutton:GetNormalTexture()
	local disabled = microbutton:GetDisabledTexture()
	pushed:SetTexCoord(0.22, 0.81, 0.26, 0.82)
	normal:SetTexCoord(0.22, 0.81, 0.26, 0.82)
	if disabled then
		disabled:SetTexCoord(0.22, 0.81, 0.26, 0.82)
	end
	microbutton:HookScript("OnEnter",on_enter)
	microbutton:HookScript("OnLeave",on_leave)
end

end
if GuildMicroButtonTabard then
function QUI:UpdateMicroButtons()
	local pushed = GuildMicroButton:GetNormalTexture()
	if pushed:GetAlpha() == 0 then
		GuildMicroButtonTabard:Hide()
	else
		GuildMicroButtonTabard:Show()
	end
end
QUI:SecureHook("UpdateMicroButtons")
end
MoveMicroButtons("TOPLEFT", QUI.microbar, "TOPLEFT", 0,0)

function QUI:MoveMicroButtons(point,frame)
	if frame ~= QUI.microbar then
		MoveMicroButtons("TOPLEFT", QUI.microbar, "TOPLEFT", 0,0)
		if GuildMicroButtonTabard then
			GuildMicroButtonTabard:Hide()
		end
	end
end

function QUI:UpdateMicroButtonsParent()
	for i=1,#MICRO_BUTTONS do
		_G[MICRO_BUTTONS[i]]:SetParent(QUI.microbar)
	end
end

QUI:UpdateMicroButtonsParent()
QUI:SecureHook("UpdateMicroButtonsParent")
QUI:SecureHook("MoveMicroButtons")

end

-- WoW 12.2 mainline system bar (micro menu + bags). Skin Blizzard's frames
-- in place so click handlers, tooltips, notifications, Edit Mode and bag
-- update logic keep working; only artwork and backgrounds change.
if (WOW_PROJECT_ID == WOW_PROJECT_MAINLINE or WOW_PROJECT_ID == WOW_PROJECT_CAMELOT) and MicroButtonAndBagsBar then
	local _G = _G

	local WHITE8X8 = [[Interface\Buttons\WHITE8X8]]
	local BG_COLOR = { 0.02, 0.02, 0.03, 0.42 }
	local HOVER_BG_COLOR = { 0.12, 0.12, 0.17, 0.72 }
	local DOWN_BG_COLOR = { 0.20, 0.20, 0.27, 0.85 }
	local BORDER_COLOR = { 0.62, 0.62, 0.70, 0.34 }
	local HOVER_BORDER_COLOR = { 0.85, 0.85, 0.92, 0.70 }
	local DOWN_BORDER_COLOR = { 0.95, 0.95, 1.00, 0.90 }

	local button_states = setmetatable({}, { __mode = "k" })
	local show_borders = false

	local function set_borders_enabled(enabled)
		show_borders = enabled and true or false
		for _, state in pairs(button_states) do
			for _, line in ipairs(state.lines) do
				if show_borders then
					line:Show()
				else
					line:Hide()
				end
			end
		end
	end

	local function create_border(button, panel, inset_x, inset_y, color)
		local function new_line()
			local t = button:CreateTexture(nil, "OVERLAY", nil, 7)
			t:SetColorTexture(color[1], color[2], color[3], color[4])
			return t
		end
		local top = new_line()
		top:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
		top:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
		top:SetHeight(1)

		local bottom = new_line()
		bottom:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 0, 0)
		bottom:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
		bottom:SetHeight(1)

		local left = new_line()
		left:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
		left:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 0, 0)
		left:SetWidth(1)

		local right = new_line()
		right:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
		right:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
		right:SetWidth(1)

		return { top, bottom, left, right }
	end

	local function set_button_state(state, bg_color, border_color)
		state.panel:SetColorTexture(bg_color[1], bg_color[2], bg_color[3], bg_color[4])
		for _, line in ipairs(state.lines) do
			line:SetColorTexture(border_color[1], border_color[2], border_color[3], border_color[4])
		end
	end

	local function style_button_panel(button, inset_x, inset_y)
		if not button or button_states[button] then
			return
		end
		local panel = button:CreateTexture(nil, "BACKGROUND", nil, -8)
		panel:SetColorTexture(BG_COLOR[1], BG_COLOR[2], BG_COLOR[3], BG_COLOR[4])
		panel:SetPoint("TOPLEFT", button, "TOPLEFT", inset_x, -inset_y)
		panel:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -inset_x, inset_y)

		local lines = create_border(button, panel, inset_x, inset_y, BORDER_COLOR)
		for _, line in ipairs(lines) do
			if show_borders then
				line:Show()
			else
				line:Hide()
			end
		end
		local state = { panel = panel, lines = lines }
		button_states[button] = state

		button:HookScript("OnEnter", function()
			set_button_state(state, HOVER_BG_COLOR, HOVER_BORDER_COLOR)
		end)
		button:HookScript("OnLeave", function()
			set_button_state(state, BG_COLOR, BORDER_COLOR)
		end)
		button:HookScript("OnMouseDown", function()
			set_button_state(state, DOWN_BG_COLOR, DOWN_BORDER_COLOR)
		end)
		button:HookScript("OnMouseUp", function()
			if button:IsMouseOver() then
				set_button_state(state, HOVER_BG_COLOR, HOVER_BORDER_COLOR)
			else
				set_button_state(state, BG_COLOR, BORDER_COLOR)
			end
		end)
	end

	local micro_button_names = {
		"CharacterMicroButton",
		"ProfessionMicroButton",
		"PlayerSpellsMicroButton",
		"SpellbookMicroButton",
		"TalentMicroButton",
		"ScribeMicroButton",
		"AchievementMicroButton",
		"QuestLogMicroButton",
		"HousingMicroButton",
		"GuildMicroButton",
		"LFDMicroButton",
		"CollectionsMicroButton",
		"EJMicroButton",
		"LegacyMicroButton",
		"HelpMicroButton",
		"StoreMicroButton",
		"MainMenuMicroButton",
	}

	local styled_micro = setmetatable({}, { __mode = "k" })
	local function style_micro_button(button)
		if not button or styled_micro[button] then
			return
		end
		styled_micro[button] = true

		-- Blizzard's grey stone plaque textures; hide them but leave the
		-- normal/pushed/highlight icon atlases and notifications untouched.
		if button.Background then
			button.Background:SetAlpha(0)
		end
		if button.PushedBackground then
			button.PushedBackground:SetAlpha(0)
		end
		if button.Shadow then
			button.Shadow:SetAlpha(0)
		end
		if button.PushedShadow then
			button.PushedShadow:SetAlpha(0)
		end

		-- Micro menu buttons overlap by 5px in Blizzard's grid; inset the
		-- panel so each button gets its own clean 1px border.
		style_button_panel(button, 3, 2)
	end

	local styled_bags = setmetatable({}, { __mode = "k" })
	local function style_bag_button(button, is_backpack)
		if not button or styled_bags[button] then
			return
		end
		styled_bags[button] = true

		-- Keep Blizzard's normal/pushed/highlight bag art visible for every
		-- bag button: in 12.2 the bag slot artwork lives in those textures
		-- (backpack uses bag-main, sub slots use bag-border/bag-reagent-border),
		-- so hiding them leaves the buttons blank.
		if button.SlotHighlightTexture then
			button.SlotHighlightTexture:SetAlpha(0.35)
		end

		-- The circular mask makes bag icons round; swap it for an opaque
		-- mask so icons become clean squares framed by our panel.
		if button.CircleMask then
			button.CircleMask:SetTexture(WHITE8X8)
		end

		local icon = button.icon
		if icon then
			local inset = is_backpack and 4 or 3
			icon:ClearAllPoints()
			icon:SetPoint("TOPLEFT", button, "TOPLEFT", inset, -inset)
			icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -inset, inset)
		end

		if button.Count then
			button.Count:ClearAllPoints()
			button.Count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", is_backpack and -4 or -2, is_backpack and 4 or 2)
			button.Count:SetJustifyH("RIGHT")
		end
		if button.FreeSlots then
			button.FreeSlots:ClearAllPoints()
			button.FreeSlots:SetPoint("CENTER", button, "CENTER", 0, -9)
		end

		style_button_panel(button, is_backpack and 2 or 1, is_backpack and 2 or 1)
	end

	local function style_system_bar()
		for _, name in ipairs(micro_button_names) do
			local button = _G[name]
			if button then
				style_micro_button(button)
			end
		end

		if MainMenuBarBagManager and MainMenuBarBagManager.EnumerateBagButtons then
			for _, button in MainMenuBarBagManager:EnumerateBagButtons() do
				style_bag_button(button, button == MainMenuBarBackpackButton)
			end
		end
		for _, name in ipairs({ "CharacterBag0Slot", "CharacterBag1Slot", "CharacterBag2Slot", "CharacterBag3Slot", "CharacterReagentBag0Slot" }) do
			local button = _G[name]
			if button then
				style_bag_button(button, false)
			end
		end
		if MainMenuBarBackpackButton then
			style_bag_button(MainMenuBarBackpackButton, true)
		end
	end

	style_system_bar()

	-- WoW Forever/Camelot's default Edit Mode layout centers the micro menu
	-- and anchors the bags beside it. Retail's default layout keeps the
	-- micro menu and the bag/keyring bar together at the bottom-right of the
	-- screen. Move default-positioned systems to the retail layout while
	-- leaving any custom user Edit Mode placement alone.
	local function apply_retail_system_bar_layout()
		if not MicroButtonAndBagsBar then
			return
		end
		local anchors = {}
		if MicroMenuContainer then
			anchors[#anchors + 1] = {
				frame = MicroMenuContainer,
				point = "BOTTOMRIGHT",
				relativeTo = "MicroButtonAndBagsBar",
				relativePoint = "BOTTOMRIGHT",
				offsetX = 0,
				offsetY = 0,
			}
		end
		if BagsBar then
			anchors[#anchors + 1] = {
				frame = BagsBar,
				point = "TOPRIGHT",
				relativeTo = "MicroButtonAndBagsBar",
				relativePoint = "TOPRIGHT",
				offsetX = 0,
				offsetY = 10,
			}
		end
		for _, anchor in ipairs(anchors) do
			local frame = anchor.frame
			local systemInfo = frame.systemInfo
			local current = systemInfo and systemInfo.anchorInfo
			if current and systemInfo.isInDefaultPosition then
				if current.point ~= anchor.point
					or current.relativeTo ~= anchor.relativeTo
					or current.relativePoint ~= anchor.relativePoint
					or current.offsetX ~= anchor.offsetX
					or current.offsetY ~= anchor.offsetY
				then
					current.point = anchor.point
					current.relativeTo = anchor.relativeTo
					current.relativePoint = anchor.relativePoint
					current.offsetX = anchor.offsetX
					current.offsetY = anchor.offsetY
					systemInfo.anchorInfo2 = nil
					local applied = false
					if type(frame.ApplySystemAnchor) == "function" then
						applied = pcall(frame.ApplySystemAnchor, frame)
					end
					if not applied then
						frame:ClearAllPoints()
						frame:SetPoint(anchor.point, anchor.relativeTo, anchor.relativePoint, anchor.offsetX, anchor.offsetY)
					end
				end
			end
		end
	end

	if EditModeSystemMixin and hooksecurefunc then
		hooksecurefunc(EditModeSystemMixin, "UpdateSystem", function(systemFrame)
			if systemFrame == MicroMenuContainer or systemFrame == BagsBar then
				apply_retail_system_bar_layout()
			end
		end)
	end
	apply_retail_system_bar_layout()
	local layoutFrame = CreateFrame("Frame")
	layoutFrame:RegisterEvent("PLAYER_LOGIN")
	layoutFrame:SetScript("OnEvent", function(self)
		self:UnregisterEvent("PLAYER_LOGIN")
		apply_retail_system_bar_layout()
	end)

	if hooksecurefunc then
		if MicroMenu and type(MicroMenu.RefreshButtons) == "function" then
			hooksecurefunc(MicroMenu, "RefreshButtons", function()
				style_system_bar()
			end)
		end
		if MainMenuBarBagManager and type(MainMenuBarBagManager.RegisterBagButton) == "function" then
			hooksecurefunc(MainMenuBarBagManager, "RegisterBagButton", function(_, button)
				style_bag_button(button, button == MainMenuBarBackpackButton)
			end)
		end
	end

	if QUI.FrameConfig and QUI.FrameConfig.Register then
		QUI.FrameConfig:Register({
			id = "microbar",
			label = "System / Micro Menu",
			category = "other",
			order = 10,
			canMove = false,
			defaults = {
				showBorders = false,
			},
			fields = {
				{ key = "showBorders", name = "Show Button Borders", type = "toggle", width = "full" },
			},
			apply = function(cfg)
				set_borders_enabled(cfg.showBorders == true)
			end,
		})
	end
end
