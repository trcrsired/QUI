local QUI = LibStub("AceAddon-3.0"):GetAddon("QUI")
local skinbutton = QUI.skin_button

local _G = _G
local is_mainline = WOW_PROJECT_ID == WOW_PROJECT_MAINLINE
local floor = math.floor

local FONT = STANDARD_TEXT_FONT or [[Fonts\FRIZQT__.TTF]]

local BORDER_COLOR = { 0.62, 0.62, 0.70, 0.38 }
local FOCUS_BORDER_COLOR = { 0.85, 0.85, 0.92, 0.78 }
local EDITBOX_BG_COLOR = { 0.02, 0.02, 0.03, 0.78 }
local PANEL_BG_COLOR = { 0.02, 0.02, 0.03, 0.20 }

local styled_frames = setmetatable({}, { __mode = "k" })
local styled_editboxes = setmetatable({}, { __mode = "k" })

local function clear_texture(texture)
	if not texture then
		return
	end
	if texture.SetTexture then
		pcall(texture.SetTexture, texture, "")
	end
	if texture.SetAlpha then
		texture:SetAlpha(0)
	end
end

local function create_border(frame, anchor, color, thickness)
	thickness = thickness or 1
	local function new_line()
		local t = frame:CreateTexture(nil, "BORDER")
		t:SetColorTexture(color[1], color[2], color[3], color[4])
		return t
	end

	local top = new_line()
	top:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, 0)
	top:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", 0, 0)
	top:SetHeight(thickness)

	local bottom = new_line()
	bottom:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", 0, 0)
	bottom:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 0, 0)
	bottom:SetHeight(thickness)

	local left = new_line()
	left:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, 0)
	left:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", 0, 0)
	left:SetWidth(thickness)

	local right = new_line()
	right:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", 0, 0)
	right:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 0, 0)
	right:SetWidth(thickness)

	return { top, bottom, left, right }
end

local function recolor_borders(borders, color)
	for _, texture in ipairs(borders) do
		texture:SetColorTexture(color[1], color[2], color[3], color[4])
	end
end

local style_editbox

local function style_chat_frame(frame, index)
	if not frame or styled_frames[frame] then
		return
	end
	styled_frames[frame] = true

	local name = frame:GetName()
	if not name then
		return
	end

	-- Remove Blizzard's ornate chat borders; FCF fades these by name, so clear
	-- the textures instead of relying on alpha alone.
	local border_keys = {
		"TopLeftTexture",
		"BottomLeftTexture",
		"TopRightTexture",
		"BottomRightTexture",
		"LeftTexture",
		"RightTexture",
		"BottomTexture",
		"TopTexture",
		"ButtonFrameBackground",
		"ButtonFrameTopLeftTexture",
		"ButtonFrameBottomLeftTexture",
		"ButtonFrameTopRightTexture",
		"ButtonFrameBottomRightTexture",
		"ButtonFrameLeftTexture",
		"ButtonFrameRightTexture",
		"ButtonFrameBottomTexture",
		"ButtonFrameTopTexture",
	}
	for _, key in ipairs(border_keys) do
		clear_texture(_G[name .. key])
	end

	-- Keep the chat window transparent but give it a clean glass-like panel.
	-- The Blizzard Background texture drives edit-mode anchors/fading; keep
	-- its geometry but hide its default painted art and add our own panel.
	local background = frame.Background or _G[name .. "Background"]
	if background then
		if background.SetTexture then
			pcall(background.SetTexture, background, "")
		end
		background:SetAlpha(0)

		local panel = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
		panel:SetColorTexture(PANEL_BG_COLOR[1], PANEL_BG_COLOR[2], PANEL_BG_COLOR[3], PANEL_BG_COLOR[4])
		panel:SetAllPoints(background)
		create_border(frame, background, BORDER_COLOR, 1)
	end

	if frame.ResizeButton then
		frame.ResizeButton:SetAlpha(is_mainline and 0.25 or 0.35)
	end
	if frame.ScrollToBottomButton then
		frame.ScrollToBottomButton:SetAlpha(is_mainline and 0.55 or 0.55)
	end
	if frame.ScrollBar then
		frame.ScrollBar:SetAlpha(is_mainline and 0.65 or 0.65)
	end

	local editBox = frame.editBox or _G[name .. "EditBox"]
	if editBox then
		style_editbox(editBox, index)
	end
end

style_editbox = function(editBox, index)
	if not editBox or styled_editboxes[editBox] then
		return
	end
	styled_editboxes[editBox] = true

	local name = editBox:GetName()
	local keys = { "Left", "Right", "Mid", "FocusLeft", "FocusRight", "FocusMid", "focusLeft", "focusRight", "focusMid" }
	for _, key in ipairs(keys) do
		if name then
			clear_texture(_G[name .. key])
		end
		clear_texture(editBox[key])
	end

	local background = editBox:CreateTexture(nil, "BACKGROUND", nil, -8)
	background:SetColorTexture(EDITBOX_BG_COLOR[1], EDITBOX_BG_COLOR[2], EDITBOX_BG_COLOR[3], EDITBOX_BG_COLOR[4])
	background:SetPoint("TOPLEFT", editBox, "TOPLEFT", 0, -2)
	background:SetPoint("BOTTOMRIGHT", editBox, "BOTTOMRIGHT", 0, 2)

	local borders = create_border(editBox, background, BORDER_COLOR, 1)
	editBox:HookScript("OnEditFocusGained", function()
		recolor_borders(borders, FOCUS_BORDER_COLOR)
	end)
	editBox:HookScript("OnEditFocusLost", function()
		recolor_borders(borders, BORDER_COLOR)
	end)
end

local function style_chat_tab(tab)
	if not tab then
		return
	end
	local tab_textures = {
		"left", "middle", "right",
		"leftActive", "middleActive", "rightActive",
		"leftTexture", "middleTexture", "rightTexture",
		"leftSelectedTexture", "middleSelectedTexture", "rightSelectedTexture",
		"Left", "Middle", "Right",
		"ActiveLeft", "ActiveMiddle", "ActiveRight",
		"HighlightLeft", "HighlightMiddle", "HighlightRight",
	}
	for _, key in ipairs(tab_textures) do
		local texture = tab[key]
		if texture then
			clear_texture(texture)
		end
	end
	local text = tab.Text or tab:GetFontString()
	if text and text.SetFont then
		text:SetFont(FONT, 12, "OUTLINE")
		text:SetShadowColor(0, 0, 0, 1)
		text:SetShadowOffset(1, -1)
	end
end

local function style_chat_window(index)
	local frame = _G["ChatFrame" .. index]
	local tab = _G["ChatFrame" .. index .. "Tab"]
	local editBox = _G["ChatFrame" .. index .. "EditBox"]
	if tab then
		style_chat_tab(tab)
	end
	if frame then
		style_chat_frame(frame, index)
	end
	if editBox then
		style_editbox(editBox, index)
	end
end

for i = 1, 10 do
	style_chat_window(i)
end

if hooksecurefunc and FCF_OpenNewWindow then
	hooksecurefunc("FCF_OpenNewWindow", function()
		for i = 1, 10 do
			style_chat_window(i)
		end
	end)
end

if is_mainline then
	-- Modern Blizzard icon buttons own their icon atlases; do not let
	-- skin_button replace them with the old dialog background.
	local function style_chat_icon_button(button)
		if not button then
			return
		end
		local highlight = button.GetHighlightTexture and button:GetHighlightTexture()
		if highlight then
			highlight:SetAlpha(0.3)
		end
	end
	style_chat_icon_button(ChatFrameMenuButton)
	style_chat_icon_button(ChatFrameChannelButton)
	style_chat_icon_button(ChatFrameToggleVoiceDeafenButton)
	style_chat_icon_button(ChatFrameToggleVoiceMuteButton)
else
	skinbutton(ChatFrameMenuButton)
	skinbutton(ChatFrameChannelButton)
	skinbutton(ChatFrameToggleVoiceDeafenButton)
	skinbutton(ChatFrameToggleVoiceMuteButton)
end

if QuickJoinToastButton then
	QUI.KillFrame(QuickJoinToastButton)
end

if is_mainline and QUI.FrameConfig then
	local FrameConfig = QUI.FrameConfig

	local function apply_chat_frame(cfg)
		local frame = _G.ChatFrame1
		if not frame then
			return
		end
		local width = tonumber(cfg.width) or 430
		local height = tonumber(cfg.height) or 180
		if width < 200 then width = 200 end
		if height < 80 then height = 80 end
		local anchor = cfg.anchor or "BOTTOMLEFT"
		local x = floor((tonumber(cfg.x) or 24) + 0.5)
		local y = floor((tonumber(cfg.y) or 104) + 0.5)
		local scale = tonumber(cfg.scale) or 1
		frame:ClearAllPoints()
		frame:SetPoint(anchor, UIParent, anchor, x, y)
		frame:SetSize(width, height)
		frame:SetScale(scale)
	end

	local function register_chat_frame()
		if FrameConfig.entries and FrameConfig.entries.chatframe then
			return
		end
		if not FrameConfig.Register then
			return
		end
		FrameConfig:Register({
			id = "chatframe",
			label = "Chat Frame",
			category = "other",
			order = 0,
			defaults = {
				anchor = "BOTTOMLEFT",
				x = 24,
				y = 104,
				width = 430,
				height = 180,
				scale = 1,
			},
			fields = {
				{ key = "width", name = "Width", type = "range", min = 200, max = 1000, step = 1, bigStep = 10 },
				{ key = "height", name = "Height", type = "range", min = 80, max = 800, step = 1, bigStep = 10 },
				{ key = "scale", name = "Scale", type = "range", min = 0.4, max = 2.0, step = 0.05, bigStep = 0.1 },
			},
			getFrame = function()
				return _G.ChatFrame1
			end,
			apply = function(cfg)
				apply_chat_frame(cfg)
			end,
		})
	end

	register_chat_frame()

	-- Blizzard may restore its Edit Mode position after addon loading; apply
	-- the QUI profile position again once the player is fully in the world.
	local apply_event = CreateFrame("Frame")
	apply_event:RegisterEvent("PLAYER_ENTERING_WORLD")
	local applied = 0
	apply_event:SetScript("OnEvent", function(self)
		applied = applied + 1
		if applied >= 2 then
			self:UnregisterEvent("PLAYER_ENTERING_WORLD")
		end
		C_Timer.After(0, function()
			if FrameConfig.Apply then
				FrameConfig:Apply("chatframe")
			end
		end)
	end)
end
