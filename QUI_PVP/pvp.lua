local QUI = LibStub("AceAddon-3.0"):GetAddon("QUI")

local skin_checkbox = QUI.skin_checkbox

local function hideframe(frame)
	if frame and frame.Hide then
		frame:Hide()
	end
end

local function setalpha(frame, alpha)
	if frame and frame.SetAlpha then
		frame:SetAlpha(alpha)
	end
end

local function skin_magic_button(button)
	if not button then
		return
	end
	setalpha(button.Left, 0)
	if button.Middle then
		button.Middle:SetVertexColor(0, 0, 0, 1)
	end
	setalpha(button.Right, 0)
	if button.SetHighlightTexture then
		button:SetHighlightTexture("")
	end
end

local function skin_role_button(icon)
	if not icon then
		return
	end
	if icon.checkButton then
		skin_checkbox(icon.checkButton)
	end
end

local function skin_role_list(frame)
	if not frame then
		return
	end
	local roleList = frame.RoleList
	if roleList then
		skin_role_button(roleList.TankIcon)
		skin_role_button(roleList.HealerIcon)
		skin_role_button(roleList.DPSIcon)
	end
	-- Legacy layout exposed the role buttons directly on the frame.
	if frame.TankIcon and frame.TankIcon ~= (roleList and roleList.TankIcon) then
		if frame.Inset then
			frame.TankIcon:ClearAllPoints()
			frame.TankIcon:SetPoint("BOTTOMLEFT", frame.Inset, "TOPLEFT", 9, 7)
		end
		skin_role_button(frame.TankIcon)
	end
	if frame.HealerIcon and frame.HealerIcon ~= (roleList and roleList.HealerIcon) then
		skin_role_button(frame.HealerIcon)
	end
	if frame.DPSIcon and frame.DPSIcon ~= (roleList and roleList.DPSIcon) then
		skin_role_button(frame.DPSIcon)
	end
end

if HonorFrame then
	if HonorFrame.ConquestBar then
		hideframe(HonorFrame.ConquestBar.Border)
		if HonorFrame.ConquestBar.Background then
			HonorFrame.ConquestBar.Background:SetTexture([[Interface\DialogFrame\UI-DialogBox-Background-Dark]])
		end
	end
	skin_magic_button(HonorFrame.QueueButton)
	hideframe(HonorFrame.BonusFrame and HonorFrame.BonusFrame.WorldBattlesTexture)
	hideframe(HonorFrame.Inset)
	skin_role_list(HonorFrame)
end

if ConquestFrame then
	if ConquestFrame.ConquestBar then
		hideframe(ConquestFrame.ConquestBar.Border)
		if ConquestFrame.ConquestBar.Background then
			ConquestFrame.ConquestBar.Background:SetTexture([[Interface\DialogFrame\UI-DialogBox-Background-Dark]])
		end
	end
	skin_magic_button(ConquestFrame.JoinButton)
	hideframe(ConquestFrame.RatedBGTexture)
	hideframe(ConquestFrame.Inset)
	skin_role_list(ConquestFrame)
end

if TrainingGroundsFrame then
	skin_role_list(TrainingGroundsFrame)
end

if HonorFrameTypeDropDownLeft then
	HonorFrameTypeDropDownLeft:SetAlpha(0)
	HonorFrameTypeDropDownMiddle:SetTexture("Interface\\Common\\Common-Input-Border")
	HonorFrameTypeDropDownMiddle:SetHeight(20)
	HonorFrameTypeDropDownMiddle:SetTexCoord(0.0625, 0.9375, 0.1, 0.525)
	HonorFrameTypeDropDownRight:SetAlpha(0)

	local button = HonorFrameTypeDropDown.Button
	if button then
		local normal = button:GetNormalTexture()
		if normal then normal:SetTexCoord(0.25, 0.75, 0.28, 0.75) end
		local disabled = button.GetDisabledTexture and button:GetDisabledTexture()
		if disabled then disabled:SetTexCoord(0.25, 0.75, 0.28, 0.75) end
		local pushed = button.GetPushedTexture and button:GetPushedTexture()
		if pushed then pushed:SetTexCoord(0.25, 0.75, 0.28, 0.75) end
		local highlight = button.GetHighlightTexture and button:GetHighlightTexture()
		if highlight then highlight:SetTexCoord(0.25, 0.75, 0.28, 0.75) end
	end
end

if ConquestTooltip then
	if ConquestTooltip.SetBackdropColor then
		ConquestTooltip:SetBackdropColor(0, 0, 0, 1)
	end
	if ConquestTooltip.SetBackdropBorderColor then
		ConquestTooltip:SetBackdropBorderColor(0, 0, 0, 0)
	end
end

if PVPQueueFrame and PVPQueueFrame.HonorInset then
	local HonorInset = PVPQueueFrame.HonorInset
	setalpha(HonorInset.NineSlice, 0)
	hideframe(HonorInset.Background)

	local regions = {HonorInset:GetRegions()}
	if regions[1] and regions[1].SetTexture then
		regions[1]:SetTexture([[Interface\DialogFrame\UI-DialogBox-Background]])
		regions[1]:Show()
	end
	if regions[2] then
		regions[2]:SetAlpha(0)
	end
end
