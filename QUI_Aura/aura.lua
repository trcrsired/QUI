local QUI = LibStub("AceAddon-3.0"):GetAddon("QUI")

local function skin_auras()
	if BuffFrame == nil then
		return
	end
	if BuffFrame.auraFrames then
		QUI.skinauraiconframes(BuffFrame)
		if DebuffFrame then
			QUI.skinauraiconframes(DebuffFrame)
		end
	elseif BUFF_ACTUAL_DISPLAY and DEBUFF_ACTUAL_DISPLAY then
		local last_buff,last_debuff = 0,0
		QUI:RegisterEvent("UNIT_AURA",function(event,unit)
			if unit == PlayerFrame.unit then
				local _G = _G
				for i = last_buff+1, BUFF_ACTUAL_DISPLAY do
					local icon = _G["BuffButton"..i.."Icon"]
					if icon then icon:SetTexCoord(0.1,0.9,0.1,0.9) end
				end
				last_buff=BUFF_ACTUAL_DISPLAY
				for i = last_debuff+1, DEBUFF_ACTUAL_DISPLAY do
					local icon = _G["DebuffButton"..i.."Icon"]
					if icon then icon:SetTexCoord(0.1,0.9,0.1,0.9) end
				end
				last_debuff=DEBUFF_ACTUAL_DISPLAY
			end
		end)
	end
end

if BuffFrame then
	skin_auras()
else
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("ADDON_LOADED")
	frame:SetScript("OnEvent", function(self, event, addon)
		if addon == "Blizzard_BuffFrame" then
			self:UnregisterEvent("ADDON_LOADED")
			skin_auras()
		end
	end)
end
