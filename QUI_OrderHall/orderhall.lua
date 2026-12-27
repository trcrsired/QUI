local QUI = LibStub("AceAddon-3.0"):GetAddon("QUI")
if OrderHallCommandBar then
	OrderHallCommandBar:SetParent(QUI.UIHider)
	OrderHallCommandBar:UnregisterAllEvents()
end
