local QUI = LibStub("AceAddon-3.0"):GetAddon("QUI")

local function skin_addonlist()
	if type(AddonList) ~= "table" then
		return
	end
	QUI.skin_scrollframe("AddonList")

	local type = type
	for k,v in pairs(AddonList) do
		if type(k) == "string" and k~="CloseButton" and k:find("Button") and type(v) == "table" then
			if v.GetRegions then
				QUI.KillFrameBackgroundBySearch(v)
			end
			if v.SetNormalTexture then
				v:SetNormalTexture([[Interface\DialogFrame\UI-DialogBox-Background-Dark]])
			end
			if v.SetHighlightTexture then
				v:SetHighlightTexture([[Interface\DialogFrame\UI-DialogBox-Gold-Background]])
			end
		end
	end

	if AddonListForceLoad then
		QUI.skin_button(AddonListForceLoad)
	elseif AddonList.ForceLoad then
		QUI.skin_button(AddonList.ForceLoad)
	end
	if AddonCharacterDropDown then
		QUI.skin_button(AddonCharacterDropDown.Button)
	end
	if AddonList.Dropdown then
		QUI.skin_button(AddonList.Dropdown)
	end

	for i=1,MAX_ADDONS_DISPLAYED or 0 do
		local button = _G["AddonListEntry"..i.."Enabled"]
		if button then
			QUI.skin_button(button)
		end
	end
end

if AddonList then
	skin_addonlist()
else
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("ADDON_LOADED")
	frame:SetScript("OnEvent", function(self, event, addon)
		if addon == "Blizzard_AddOnList" then
			self:UnregisterEvent("ADDON_LOADED")
			skin_addonlist()
		end
	end)
end
