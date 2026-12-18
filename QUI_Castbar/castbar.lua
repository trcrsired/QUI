local QUI = LibStub("AceAddon-3.0"):GetAddon("QUI")

-- Blizzard's default player spell progress bar / cast bar is hidden by
-- default because QUI's unit frames draw their own cast bars. Users can
-- re-enable it in the QUI options (General -> Show Blizzard Cast Bar).
local WATCHED = { "CastingBarFrame", "PlayerCastingBarFrame", "OverlayPlayerCastingBarFrame" }
local hooked = setmetatable({}, { __mode = "k" })

local function hideBlizzardCastbar()
	local profile = QUI.db and QUI.db.profile
	return not (profile and profile.showBlizzardCastbar)
end

local function syncCastbarFrame(frame)
	if not frame then
		return
	end
	if hideBlizzardCastbar() then
		if frame.Hide then
			frame:Hide()
		end
	elseif frame.casting and frame.showCastbar ~= false then
		frame:Show()
	end
end

local function watchCastbarFrame(frame)
	if not frame or hooked[frame] then
		return
	end
	hooked[frame] = true
	if frame.HookScript then
		frame:HookScript("OnShow", function(self)
			if hideBlizzardCastbar() then
				self:Hide()
			end
		end)
	end
	if frame.SetShown then
		hooksecurefunc(frame, "SetShown", function(self, shown)
			if shown and hideBlizzardCastbar() then
				self:Hide()
			end
		end)
	end
	syncCastbarFrame(frame)
end

function QUI.UpdateBlizzardCastbar()
	for _, name in ipairs(WATCHED) do
		local frame = _G[name]
		if frame then
			watchCastbarFrame(frame)
			syncCastbarFrame(frame)
		end
	end
end

QUI.UpdateBlizzardCastbar()

local castbarWatcher = CreateFrame("Frame")
castbarWatcher:RegisterEvent("ADDON_LOADED")
castbarWatcher:SetScript("OnEvent", function(_, event, addon)
	if addon == "Blizzard_UIPanels_Game" then
		QUI.UpdateBlizzardCastbar()
	end
end)
