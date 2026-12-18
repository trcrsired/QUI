local QUI = LibStub("AceAddon-3.0"):GetAddon("QUI")

local function SetModifiedBackdrop(widget)
	QUI[1][widget]:SetTexture([[Interface\DialogFrame\UI-DialogBox-Gold-Background]])
end

local function SetOriginalBackdrop(widget)
	QUI[1][widget]:SetTexture([[Interface\DialogFrame\UI-DialogBox-Background-Dark]])
end

local function skininvitedialogbutton(button)
	if button == nil then
		return
	end
	if button.Left then button.Left:SetAlpha(0) end
	if button.Middle then button.Middle:SetVertexColor(0,0,0,1) end
	if button.Right then button.Right:SetAlpha(0) end
	if button.SetHighlightTexture then button:SetHighlightTexture("") end
end

local function skinbutton(button)
	if button == nil then
		return
	end
	local backdrops = QUI[1]
	if backdrops[button] then return end
	if button.SetNormalTexture then button:SetNormalTexture("") end
	if button.SetHighlightTexture then button:SetHighlightTexture("") end
	if button.SetPushedTexture then button:SetPushedTexture("") end
	if button.SetDisabledTexture then button:SetDisabledTexture("") end
	QUI.KillFrameBackgroundBySearch(button,1416467,true)
	local backdrop = button:CreateTexture(nil, "BACKGROUND")
	backdrop:SetAllPoints()
	backdrops[button] = backdrop
	SetOriginalBackdrop(button)
	button:HookScript("OnEnter", SetModifiedBackdrop)
	button:HookScript("OnLeave", SetOriginalBackdrop)
end

local function skin_quest_group_button(button)
	if button == nil then
		return
	end
	button:SetSize(22,22)
	skinbutton(button)
end

QUI:RegisterMessage("LFG_QUEST_BUTTON",function(message,button,questID,block)
	skin_quest_group_button(button)
end)

-- Current Blizzard ObjectiveTracker creates its own QuestObjectiveFindGroupButton
-- through the right-edge frame system and no longer emits LFG_QUEST_BUTTON.
if QuestObjectiveFindGroupButtonMixin and QuestObjectiveFindGroupButtonMixin.SetUp then
	hooksecurefunc(QuestObjectiveFindGroupButtonMixin, "SetUp", function(button)
		skin_quest_group_button(button)
	end)
end

local function skineditbox(w)
	if w == nil then
		return
	end
	if w.Left then w.Left:Hide() end
	if w.Right then w.Right:Hide() end
	if w.Middle and w.Middle.SetTexCoord then
		w.Middle:SetTexCoord(0.0625,0.9375,0.15,0.525)
	end
end
if LFGListFrame then
skineditbox(LFGListFrame.EntryCreation.Name)
if LFGListFrame.EntryCreation.VoiceChat and LFGListFrame.EntryCreation.VoiceChat.EditBox then
	skineditbox(LFGListFrame.EntryCreation.VoiceChat.EditBox)
end
skineditbox(LFGListFrame.SearchPanel.SearchBox)

local Description = LFGListFrame.EntryCreation.Description
if Description then
	for k,v in pairs(Description) do
		if type(k) == "string" and k:find("Tex") and type(v) == "table" and v.Hide then
			v:Hide()
		end
	end
	if Description.MiddleTex then
		Description.MiddleTex:Show()
	end
end

QUI.killframecorneredge(LFGListInviteDialog.Border)


skininvitedialogbutton(LFGListInviteDialog.AcceptButton)
skininvitedialogbutton(LFGListInviteDialog.DeclineButton)
skininvitedialogbutton(LFGListInviteDialog.AcknowledgeButton)

skininvitedialogbutton(LFGListApplicationDialog.SignUpButton)
skininvitedialogbutton(LFGListApplicationDialog.CancelButton)

QUI.killframecorneredge(LFGListApplicationDialog.Border)

for k,v in pairs(LFGListApplicationDialog.Description) do
	if type(k) == "string" and type(v) == "table" and k:find("Tex$") then
		v:SetAlpha(0)
	end
end
end
