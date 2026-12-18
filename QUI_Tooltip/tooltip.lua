local QUI = LibStub("AceAddon-3.0"):GetAddon("QUI")

function QUI:SharedTooltip_SetBackdropStyle(obj,...)
	if not obj:IsForbidden() then
		local NineSlice = obj.NineSlice
		if NineSlice then
			NineSlice.TopLeftCorner:SetAlpha(0)
			NineSlice.TopRightCorner:SetAlpha(0)
			NineSlice.BottomLeftCorner:SetAlpha(0)
			NineSlice.BottomRightCorner:SetAlpha(0)
			NineSlice.TopEdge:SetAlpha(0)
			NineSlice.BottomEdge:SetAlpha(0)
			NineSlice.LeftEdge:SetAlpha(0)
			NineSlice.RightEdge:SetAlpha(0)
			NineSlice:SetCenterColor(0,0,0,1)
		else
			obj:SetBackdropBorderColor(0,0,0,0)
		end
	end
end

local type = type
local issecret = issecretvalue or function() return false end
--[[
for k,v in pairs(QueueStatusFrame) do
	if type(k)=="string" and k:find("Border") and type(v)=="table" then
		v:Hide()
	end
end
]]
if QuestScrollFrame then
for k,v in pairs(QuestScrollFrame) do
	if type(k) == "string" and k:find("Tooltip") and type(v)=="table" then
		QUI:SharedTooltip_SetBackdropStyle(v)
	end
end
end

function QUI:SetUnitAura(obj, ...)
	if obj:IsForbidden() then return end
	local name, icon, count, dispelType, duration, expires, caster, isStealable, nameplateShowPersonal, spellID = self.UnitAura(...)
	if issecret(spellID) or issecret(caster) then return end
	local caster_name
	if caster then
		caster_name = UnitName(caster)
		if issecret(caster_name) then
			caster_name = nil
		end
	end
	if caster_name then
		local localized_class,class = UnitClass(caster)
		if issecret(class) then
			class = nil
		end
		if class then
			local classcolor = CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[class] or RAID_CLASS_COLORS[class]
			if classcolor then
				obj:AddDoubleLine(spellID,caster_name,0.5, 0.5, 0.8,classcolor.r,classcolor.g,classcolor.b)
			else
				obj:AddDoubleLine(spellID,caster_name,0.5, 0.5, 0.8)
			end
		else
			obj:AddDoubleLine(spellID,caster_name,0.5, 0.5, 0.8)
		end
	else
		obj:AddLine(spellID,0.5, 0.5, 0.8)
	end
	obj:Show()
end

QUI:SecureHook(GameTooltip,"SetUnitAura")

local function GameTooltip_OnTooltipSetSpell_Hookfunction(obj)
	if obj:IsForbidden() then return end
	local spellName,spellID = obj:GetSpell()
	if not spellID or issecret(spellID) then return end
	spellID = tostring(spellID)
	local _G = _G
	for i=GameTooltip:NumLines(),1,-1 do
		local fs = _G["GameTooltipTextLeft"..i]
		local text = fs and fs:GetText()
		if text then
			if issecret(text) then
				-- Line text may be secret during restricted/combat tooltip
				-- updates; comparing it is forbidden in addon context.
				return
			end
			if text == spellID then return end
		end
	end
	obj:AddLine(spellID,0.5, 0.5, 0.8)
end

if TooltipDataProcessor then
TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Spell,GameTooltip_OnTooltipSetSpell_Hookfunction)
else
QUI:SecureHook("GameTooltip_OnTooltipSetSpell",GameTooltip_OnTooltipSetSpell_Hookfunction)
end

local tooltips_frames = 
{
ItemRefTooltip,
ItemRefShoppingTooltip1,
ItemRefShoppingTooltip2,
AutoCompleteBox,
FriendsTooltip,
ShoppingTooltip1,
ShoppingTooltip2,
EmbeddedItemTooltip,
QueueStatusFrame
}

for i=1,#tooltips_frames do
	QUI:SharedTooltip_SetBackdropStyle(tooltips_frames[i])
end


QUI:SecureHook("UIDropDownMenu_CreateFrames",function(level, index)
	QUI:SharedTooltip_SetBackdropStyle(_G["DropDownList"..level.."MenuBackdrop"])
end)

local ChatMenus =
{
ChatMenu,
EmoteMenu,
LanguageMenu,
VoiceMacroMenu
}

for i = 1, #ChatMenus do
	QUI:SecureHookScript(ChatMenus[i],"OnShow", "SharedTooltip_SetBackdropStyle")
end
QUI:SecureHook("SharedTooltip_SetBackdropStyle")
