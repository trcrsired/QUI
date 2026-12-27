local QUI = LibStub("AceAddon-3.0"):GetAddon("QUI")
local RaidFrame = QUI:NewModule("RaidFrame","AceEvent-3.0","AceConsole-3.0")
QUI.RaidFrame = RaidFrame
local CRaidFrame = RaidFrame

local issecretvalue = issecretvalue or function() return false end
local issecrettable = issecrettable or function() return false end
local function is_secret(value)
	return issecretvalue(value)
end
CRaidFrame.is_secret = is_secret
CRaidFrame.issecrettable = issecrettable

-- Present the QUI profile's raidframe subtable as the old CRaidFrame profile
-- so the raid-frame core can be shared with minimal divergence from CRaidFrame.
-- The metatable keeps the lookup dynamic across QUI profile switches.
CRaidFrame.db = setmetatable({}, {
	__index = function(_, key)
		if key == "profile" then
			local profile = QUI.db and QUI.db.profile
			return profile and profile.raidframe
		end
	end,
})

function CRaidFrame:Print(...)
	if QUI and QUI.Print then
		QUI:Print(...)
	else
		print(...)
	end
end

------------------------------------------------------------------------------
-- PSEUDO API: temporary healer buff list (Blizzard 12.x non-secret exemption)
--
-- GetSpellIds(specID) returns the healer-buff spell-ID set for that spec.
-- With no specID it resolves the current spec. If no spec can be resolved it
-- falls back to the union so callers still have a valid list.
-- Replace GetSpellIds (or its data source) here if Blizzard changes the API.
------------------------------------------------------------------------------

local HEALER_HOT_PRESETS = {
	[1468] = { [355941]=true, [363502]=true, [364343]=true, [366155]=true, [367364]=true, [373267]=true, [376788]=true }, -- Preservation Evoker
	[105] = { [774]=true, [8936]=true, [33763]=true, [48438]=true, [155777]=true }, -- Restoration Druid
	[256] = { [17]=true, [194384]=true, [1253593]=true }, -- Discipline Priest
	[257] = { [139]=true, [41635]=true, [77489]=true }, -- Holy Priest
	[270] = { [115175]=true, [119611]=true, [124682]=true, [450769]=true, [116849]=true }, -- Mistweaver Monk
	[264] = { [974]=true, [383648]=true, [61295]=true }, -- Restoration Shaman
	[65] = { [53563]=true, [156322]=true, [156910]=true, [1244893]=true }, -- Holy Paladin
}

local HEALER_HOT_ALL = {}
for _, preset in pairs(HEALER_HOT_PRESETS) do
	for id in pairs(preset) do
		HEALER_HOT_ALL[id] = true
	end
end

local function get_current_spec_id()
	local info = C_SpecializationInfo
	local index
	if info and info.GetSpecialization then
		local ok, value = pcall(info.GetSpecialization)
		if ok then index = value end
	elseif GetSpecialization then
		local ok, value = pcall(GetSpecialization)
		if ok then index = value end
	end
	if not index then return nil end
	local spec_id
	if info and info.GetSpecializationInfo then
		local ok, value = pcall(info.GetSpecializationInfo, index)
		if ok then spec_id = value end
	elseif GetSpecializationInfo then
		local ok, value = pcall(GetSpecializationInfo, index)
		if ok then spec_id = value end
	end
	return spec_id
end

local function copy_spell_set(source)
	local ids = {}
	if source then
		for id, value in pairs(source) do
			if value then ids[id] = true end
		end
	end
	return ids
end

function CRaidFrame.GetSpellIds(spec_id)
	local preset
	if spec_id then
		preset = HEALER_HOT_PRESETS[spec_id]
		if not preset then return nil end
	else
		local current_spec_id = get_current_spec_id()
		if current_spec_id then
			preset = HEALER_HOT_PRESETS[current_spec_id]
			if not preset then return nil end
		else
			preset = HEALER_HOT_ALL
		end
	end
	return copy_spell_set(preset)
end

function CRaidFrame.GetScreenSize()
	if GetCurrentScaledResolution then
		local w,h = GetCurrentScaledResolution()
		if w and h then return w,h end
	end
	local res = GetCVar and GetCVar("gxFullscreenResolution")
	if res then
		local w,h = res:match("(%d+)x(%d+)")
		if w and h then return tonumber(w),tonumber(h) end
	end
	if GetScreenWidth and GetScreenHeight then
		return GetScreenWidth(), GetScreenHeight()
	end
	return 1920,1080
end

function CRaidFrame:OnInitialize()
	if QUI.db and QUI.db.profile and not QUI.db.profile.raidframe then
		QUI.db.profile.raidframe = {}
	end
	if QUI.db then
		QUI.db.RegisterCallback(self, "OnProfileChanged", "OnProfileChanged")
		QUI.db.RegisterCallback(self, "OnProfileCopied", "OnProfileChanged")
		QUI.db.RegisterCallback(self, "OnProfileReset", "OnProfileChanged")
	end
	if not self._blizzardWatcher then
		local watcher = CreateFrame("Frame")
		watcher:RegisterEvent("ADDON_LOADED")
		watcher:SetScript("OnEvent", function(frame, event, addon)
			if addon ~= "Blizzard_CompactRaidFrames" then
				return
			end
			frame:UnregisterEvent("ADDON_LOADED")
			CRaidFrame:ADDON_LOADED(event, addon)
		end)
		self._blizzardWatcher = watcher
	end
	local profile = self.db.profile
	if profile and not profile.enable_blizzardcompactraidframes then
		self:ADDON_LOADED("ADDON_LOADED","Blizzard_CompactRaidFrames")
	end
end

function CRaidFrame:OnProfileChanged()
	if QUI.FrameConfig then
		QUI.FrameConfig:Apply("raidframe")
	else
		self:RequestUpdate()
	end
end

function CRaidFrame:ADDON_LOADED(_,addonname)
	if addonname ~= "Blizzard_CompactRaidFrames" then
		return
	end
	local profile = self.db.profile
	if profile and profile.enable_blizzardcompactraidframes then
		return
	end
	local CompactRaidFrameManager = CompactRaidFrameManager
	if CompactRaidFrameManager then
		local UIHider = QUI.UIHider
		if UIHider == nil then
			UIHider = CreateFrame("Frame")
			UIHider:Hide()
			QUI.UIHider = UIHider
		end
		CompactRaidFrameManager:SetParent(UIHider)
		CompactRaidFrameManager:UnregisterAllEvents()
		if CompactRaidFrameContainer then
			CompactRaidFrameContainer:SetParent(UIHider)
			CompactRaidFrameContainer:UnregisterAllEvents()
		end
	end
end

local C_UnitAuras_GetAuraDataByIndex = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
local legacy_UnitAura = UnitAura

local function is_nil_value(value)
	if is_secret(value) then return false end
	return value == nil
end

function CRaidFrame.GetAuraDataByIndex(unit,index,filter)
	if C_UnitAuras_GetAuraDataByIndex then
		local ok, aura = pcall(C_UnitAuras_GetAuraDataByIndex, unit, index, filter)
		if not ok then return nil end
		if is_secret(aura) then return nil end
		if not aura then return nil end
		return aura
	elseif legacy_UnitAura then
		local ok, name, icon, count, debuffType, duration, expirationTime, source, isStealable, nameplateShowPersonal, spellId = pcall(legacy_UnitAura, unit, index, filter)
		if not ok then return nil end
		if is_nil_value(name) and is_nil_value(icon) and is_nil_value(spellId) then
			return nil
		end
		return {
			name = name,
			icon = icon,
			applications = count,
			dispelName = debuffType,
			duration = duration,
			expirationTime = expirationTime,
			sourceUnit = source,
			isStealable = isStealable,
			nameplateShowPersonal = nameplateShowPersonal,
			spellId = spellId,
		}
	end
end

function CRaidFrame.UnitAura(unit,index,filter)
	local aura = CRaidFrame.GetAuraDataByIndex(unit,index,filter)
	if not aura then return end
	return aura.name, aura.icon, aura.applications, aura.dispelName,
		aura.duration, aura.expirationTime, aura.sourceUnit, aura.isStealable,
		aura.nameplateShowPersonal, aura.spellId, aura.canApplyAura, aura.isBossAura,
		aura.isFromPlayerOrPlayerPet, aura.nameplateShowAll, aura.timeMod
end

local legacy_GetSpellInfo = GetSpellInfo
local C_Spell_GetSpellInfo = C_Spell and C_Spell.GetSpellInfo
function CRaidFrame.GetSpellInfo(...)
	if C_Spell_GetSpellInfo then
		local spellInfo = C_Spell_GetSpellInfo(...)
		if spellInfo == nil or issecrettable(spellInfo) then
			return
		end
		local name = spellInfo.name
		if is_secret(name) then return end
		-- name, rank, icon, castTime, minRange, maxRange, spellID, originalIcon
		return name, spellInfo.rank, spellInfo.iconID, spellInfo.castTime,
			spellInfo.minRange, spellInfo.maxRange, spellInfo.spellID, spellInfo.originalIconID
	elseif legacy_GetSpellInfo then
		return legacy_GetSpellInfo(...)
	end
end

function CRaidFrame.GetSpellName(id)
	local name = CRaidFrame.GetSpellInfo(id)
	if name == nil or is_secret(name) then
		return nil
	end
	return name
end
