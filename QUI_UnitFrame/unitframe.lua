local QUI = LibStub("AceAddon-3.0"):GetAddon("QUI")
local UnitFrame = QUI:NewModule("UnitFrame","AceEvent-3.0")
QUI.UnitFrame = UnitFrame
local issecret = issecretvalue or function() return false end
local floor = math.floor
local max = math.max
local FrameConfig = QUI.FrameConfig

local abbreviate_data
local function get_abbreviate_data()
	if abbreviate_data or type(AbbreviateNumbers) ~= "function" then
		return abbreviate_data
	end
	local breakpoints = {
		{ breakpoint = 1e12, abbreviation = "t", significandDivisor = 1e11, fractionDivisor = 10, abbreviationIsGlobal = false },
		{ breakpoint = 1e9, abbreviation = "b", significandDivisor = 1e8, fractionDivisor = 10, abbreviationIsGlobal = false },
		{ breakpoint = 1e6, abbreviation = "m", significandDivisor = 1e5, fractionDivisor = 10, abbreviationIsGlobal = false },
		{ breakpoint = 1e3, abbreviation = "k", significandDivisor = 1e2, fractionDivisor = 10, abbreviationIsGlobal = false },
	}
	if type(CreateAbbreviateConfig) == "function" then
		local ok, config = pcall(CreateAbbreviateConfig, breakpoints)
		if ok and config then
			abbreviate_data = { config = config }
			return abbreviate_data
		end
	end
	abbreviate_data = { breakpoints = breakpoints }
	return abbreviate_data
end

-- Completely hide Blizzard's own unit frames on 12.2. Their update code
-- re-shows portraits/artwork/textures continuously, so region-only hiding
-- does not stick. Move each frame under the hidden QUI.UIHider parent and
-- stop its event updates so it can neither redraw nor reappear.
local hiddenUnitFrames = setmetatable({}, { __mode = "k" })
local hideHooked = setmetatable({}, { __mode = "k" })
local function hide_blizzard_unitframe(frame)
	if not frame or hiddenUnitFrames[frame] then
		return
	end
	if InCombatLockdown() then
		-- Retry once combat ends; unit frame hiding is not allowed in combat.
		if not UnitFrame._hideWatcher then
			local f = CreateFrame("Frame")
			f:RegisterEvent("PLAYER_REGEN_ENABLED")
			f:SetScript("OnEvent", function()
				if InCombatLockdown() then
					return
				end
				f:UnregisterEvent("PLAYER_REGEN_ENABLED")
				UnitFrame._hideWatcher = nil
				for target in pairs(hiddenUnitFrames) do
					hide_blizzard_unitframe(target)
				end
			end)
			UnitFrame._hideWatcher = f
		end
		-- Mark pending but allow retry: use a separate weak-key marker value.
		hiddenUnitFrames[frame] = false
		return
	end
	if hiddenUnitFrames[frame] == false then
		hiddenUnitFrames[frame] = nil
	end
	hiddenUnitFrames[frame] = true
	if frame.UnregisterAllEvents then
		frame:UnregisterAllEvents()
	end
	if frame.SetScript then
		frame:SetScript("OnEvent", nil)
		frame:SetScript("OnUpdate", nil)
	end
	if frame.EnableMouse then
		frame:EnableMouse(false)
	end
	frame:SetParent(QUI.UIHider)
	frame:Hide()
	if frame.SetAlpha then
		frame:SetAlpha(0)
	end
	if not hideHooked[frame] then
		hideHooked[frame] = true
		hooksecurefunc(frame, "Show", function(self)
			if not InCombatLockdown() then
				self:Hide()
			end
		end)
		hooksecurefunc(frame, "SetShown", function(self, shown)
			if shown and not InCombatLockdown() then
				self:Hide()
			end
		end)
	end
end

local BLIZZARD_UNITFRAME_NAMES = {
	"PlayerFrame",
	"TargetFrame",
	"FocusFrame",
	"PartyFrame",
	"PetFrame",
	"BossTargetFrameContainer",
	"Boss1TargetFrame",
	"Boss2TargetFrame",
	"Boss3TargetFrame",
	"Boss4TargetFrame",
	"Boss5TargetFrame",
	"PartyMemberFrame1",
	"PartyMemberFrame2",
	"PartyMemberFrame3",
	"PartyMemberFrame4",
	"CompactArenaFrame",
}

local function hide_blizzard_unitframes()
	for _, name in ipairs(BLIZZARD_UNITFRAME_NAMES) do
		hide_blizzard_unitframe(_G[name])
	end
end

local function hook_compact_arena_frame()
	if UnitFrame._arenaFrameHooked then
		return
	end
	local generate = _G.CompactArenaFrame_Generate
	if type(generate) == "function" then
		UnitFrame._arenaFrameHooked = true
		hooksecurefunc("CompactArenaFrame_Generate", function()
			hide_blizzard_unitframe(_G.CompactArenaFrame)
		end)
	end
end

hide_blizzard_unitframes()
hook_compact_arena_frame()

-- If Blizzard_UnitFrame loads/changes after this addon, hide discovered
-- frames on ADDON_LOADED as well.
local unitFrameHiderEvent = CreateFrame("Frame")
unitFrameHiderEvent:RegisterEvent("ADDON_LOADED")
unitFrameHiderEvent:SetScript("OnEvent", function(self, event, addon)
	if addon == "Blizzard_UnitFrame" or addon == "Blizzard_CompactUnitFrameProfiles" then
		hide_blizzard_unitframes()
		hook_compact_arena_frame()
	end
end)

local AURA_ICON_SIZE = 18
local AURA_ICON_SPACING = 2
local AURA_ICON_COLUMNS = 5
local MAX_AURAS_SCANNED = 64

local function read_aura(unit, index, filter)
	if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
		return C_UnitAuras.GetAuraDataByIndex(unit, index, filter)
	end
	if QUI and QUI.UnitAura then
		local name, icon, count = QUI.UnitAura(unit, index, filter)
		if not name then
			return nil
		end
		return { icon = icon, applications = count }
	end
	return nil
end

local function collect_auras(unit, filter)
	local result = {}
	if not read_aura then
		return result, true
	end
	for i = 1, MAX_AURAS_SCANNED do
		local ok, aura = pcall(read_aura, unit, i, filter)
		if not ok then
			return result, false
		end
		if issecret(aura) then
			-- Restricted (combat/instance) aura data is secret in 12.x.
			-- Keep it for secret-safe icon rendering instead of dropping it.
			result[#result + 1] = { secret = true, aura = aura }
		elseif aura == nil then
			break
		else
			local okIcon, icon = pcall(function() return aura.icon end)
			if not okIcon then
				icon = nil
			end
			if issecret(icon) then
				result[#result + 1] = { secret = true, aura = aura }
			elseif icon ~= nil then
				local applications
				local okApp, rawApplications = pcall(function() return aura.applications end)
				if okApp and not issecret(rawApplications) and rawApplications ~= nil then
					if type(rawApplications) == "number" and rawApplications > 1 then
						applications = rawApplications
					end
				end
				local spellId
				local okSpell, rawSpellId = pcall(function() return aura.spellId end)
				if okSpell and not issecret(rawSpellId) and type(rawSpellId) == "number" then
					spellId = rawSpellId
				end
				result[#result + 1] = { icon = icon, applications = applications, spellId = spellId }
			end
		end
	end
	return result, true
end

local function filter_party_important_buffs(buffs)
	local raid = QUI.db and QUI.db.profile and QUI.db.profile.raidframe
	if raid and raid.disable_healer_hot_filter then
		return buffs
	end
	local raidFrame = QUI.RaidFrame
	local getSpellIds = raidFrame and raidFrame.GetSpellIds
	if type(getSpellIds) ~= "function" then
		return buffs
	end
	local ok, spellIds = pcall(getSpellIds)
	if not ok or type(spellIds) ~= "table" then
		return buffs
	end
	local filtered = {}
	for i = 1, #buffs do
		local aura = buffs[i]
		if aura.secret or (aura.spellId ~= nil and spellIds[aura.spellId]) then
			filtered[#filtered + 1] = aura
		end
	end
	return filtered
end

local function create_aura_icon(parent)
	local icon = CreateFrame("Frame", nil, parent)
	icon:SetSize(AURA_ICON_SIZE, AURA_ICON_SIZE)
	local texture = icon:CreateTexture(nil, "ARTWORK")
	texture:SetAllPoints(icon)
	texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local count = icon:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	count:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
	count:SetFont([[FONTS\FRIZQT__.ttf]], 10)
	icon.texture = texture
	icon.count = count
	icon:Hide()
	return icon
end

local function set_aura_icons(container, icons, list, from_bottom)
	local n = #list
	for i = 1, n do
		local icon = icons[i]
		if not icon then
			icon = create_aura_icon(container)
			icons[i] = icon
		end
		local col = (i - 1) % AURA_ICON_COLUMNS
		local row = floor((i - 1) / AURA_ICON_COLUMNS)
		local offset = AURA_ICON_SIZE + AURA_ICON_SPACING
		icon:ClearAllPoints()
		if from_bottom then
			icon:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", col * offset, row * offset)
		else
			icon:SetPoint("TOPLEFT", container, "TOPLEFT", col * offset, -row * offset)
		end
		local entry = list[i]
		if entry.secret then
			local okIcon, textureAsset = pcall(function() return entry.aura.icon end)
			local okSet = false
			if okIcon then
				okSet = pcall(icon.texture.SetTexture, icon.texture, textureAsset)
			end
			icon.count:SetText("")
			icon.count:Hide()
			if okSet then
				icon:Show()
			else
				icon:Hide()
			end
		else
			icon.texture:SetTexture(entry.icon)
			local applications = entry.applications
			if applications then
				icon.count:SetFormattedText("%d", applications)
				icon.count:Show()
			else
				icon.count:SetText("")
				icon.count:Hide()
			end
			icon:Show()
		end
	end
	for i = n + 1, #icons do
		icons[i]:Hide()
	end
end

local function hide_all_icons(icons)
	for i = 1, #icons do
		icons[i]:Hide()
	end
end

local setup_party_aura_overlay, update_party_aura_candidate

local function aura_container_rows(count)
	if count <= 0 then
		return 0
	end
	return floor((count - 1) / AURA_ICON_COLUMNS) + 1
end

local function position_unit_frame_auras(data, buff_count, debuff_count)
	local buffs = data.buff_container
	local debuffs = data.debuff_container
	if not buffs or not debuffs then
		return
	end
	local profile = QUI.db and QUI.db.profile
	local pos = (profile and profile.unitFrameAuraPosition) or "BOTTOM"
	local step = AURA_ICON_SIZE + AURA_ICON_SPACING
	local width = AURA_ICON_COLUMNS * step
	local brow = aura_container_rows(buff_count)
	local drow = aura_container_rows(debuff_count)
	local realframe = data.realframe
	local function place(container, rows, point, relativePoint, x, y, anchorFrame)
		container:ClearAllPoints()
		if rows <= 0 then
			container:SetSize(1, 1)
			container:Hide()
			return
		end
		container:SetSize(width, rows * step)
		container:SetPoint(point, anchorFrame or realframe, relativePoint, x, y)
		container:Show()
	end
	if pos == "TOP" then
		local y = 4
		place(buffs, brow, "BOTTOMLEFT", "TOPLEFT", 0, y)
		if brow > 0 then
			y = y + brow * step + 2
		end
		place(debuffs, drow, "BOTTOMLEFT", "TOPLEFT", 0, y)
	elseif pos == "LEFT" then
		local y = 0
		place(buffs, brow, "TOPRIGHT", "TOPLEFT", -4, y)
		if brow > 0 then
			y = y - brow * step - 2
		end
		place(debuffs, drow, "TOPRIGHT", "TOPLEFT", -4, y)
	elseif pos == "RIGHT" then
		local y = 0
		place(buffs, brow, "TOPLEFT", "TOPRIGHT", 4, y)
		if brow > 0 then
			y = y - brow * step - 2
		end
		place(debuffs, drow, "TOPLEFT", "TOPRIGHT", 4, y)
	else
		-- Anchor below the name text instead of a fixed frame-bottom offset so
		-- castbar/name movement (or old-client extra resource bars) cannot
		-- overlap the aura rows on top of the name.
		local anchorFrame = data.font or realframe
		local y = -6
		place(buffs, brow, "TOP", "BOTTOM", 0, y, anchorFrame)
		if brow > 0 then
			y = y - brow * step - 2
		end
		place(debuffs, drow, "TOP", "BOTTOM", 0, y, anchorFrame)
	end
end

local function update_frame_auras(data)
	local profile = QUI.db and QUI.db.profile
	if profile and profile.showUnitFrameAuras == false then
		hide_all_icons(data.buff_icons)
		hide_all_icons(data.debuff_icons)
		return
	end
	local buffs, buff_ok = collect_auras(data.unit, "HELPFUL")
	local debuffs, debuff_ok = collect_auras(data.unit, "HARMFUL")
	if not buff_ok then
		buffs = {}
	end
	if not debuff_ok then
		debuffs = {}
	end
	if data.def and data.def.partyOnly then
		if setup_party_aura_overlay(data) then
			update_party_aura_candidate(data)
		end
	end
	local profile = QUI.db and QUI.db.profile
	local from_bottom = profile and profile.unitFrameAuraPosition == "TOP"
	set_aura_icons(data.buff_container, data.buff_icons, buffs, from_bottom)
	set_aura_icons(data.debuff_container, data.debuff_icons, debuffs, from_bottom)
	position_unit_frame_auras(data, #buffs, #debuffs)
end

local UNIT_DEFS = {
	{ unit = "player", id = "unitframe_player", label = "Player Frame", order = 1, anchor = "BOTTOM", x = -420, y = 200 },
	{ unit = "target", id = "unitframe_target", label = "Target Frame", order = 2, anchor = "BOTTOM", x = 420, y = 200 },
	{ unit = "targettarget", id = "unitframe_targettarget", label = "Target of Target", order = 3, anchor = "BOTTOM", x = 305, y = 200, width = 90, height = 48 },
	{ unit = "focus", id = "unitframe_focus", label = "Focus Frame", order = 4, anchor = "BOTTOM", x = 420, y = 400 },
	{ unit = "focustarget", id = "unitframe_focustarget", label = "Focus Target", order = 5, anchor = "BOTTOM", x = 305, y = 400, width = 90, height = 48 },
	{ unit = "pet", id = "unitframe_pet", label = "Pet Frame", order = 6, anchor = "BOTTOM", x = -290, y = 140 },
	{ unit = "pettarget", id = "unitframe_pettarget", label = "Pet Target", order = 7, anchor = "BOTTOM", x = -160, y = 140, width = 90, height = 48 },
	{ unit = "player", id = "unitframe_partyplayer", label = "Party Frame (Player)", order = 9, anchor = "BOTTOM", x = -260, y = 200, partyOnly = true },
	{ unit = "party1", id = "unitframe_party1", label = "Party Member 1", order = 10, anchor = "BOTTOM", x = -130, y = 200, partyOnly = true },
	{ unit = "party2", id = "unitframe_party2", label = "Party Member 2", order = 11, anchor = "BOTTOM", x = 0, y = 200, partyOnly = true },
	{ unit = "party3", id = "unitframe_party3", label = "Party Member 3", order = 12, anchor = "BOTTOM", x = 130, y = 200, partyOnly = true },
	{ unit = "party4", id = "unitframe_party4", label = "Party Member 4", order = 13, anchor = "BOTTOM", x = 260, y = 200, partyOnly = true },
	{ unit = "partypet1", id = "unitframe_partypet1", label = "Party Pet 1", order = 20, anchor = "BOTTOM", x = -640, y = 300 },
	{ unit = "partypet2", id = "unitframe_partypet2", label = "Party Pet 2", order = 21, anchor = "BOTTOM", x = -640, y = 210 },
	{ unit = "partypet3", id = "unitframe_partypet3", label = "Party Pet 3", order = 22, anchor = "BOTTOM", x = -640, y = 120 },
	{ unit = "partypet4", id = "unitframe_partypet4", label = "Party Pet 4", order = 23, anchor = "BOTTOM", x = -640, y = 30 },
	{ unit = "arena1", id = "unitframe_arena1", label = "Arena Enemy 1", order = 30, anchor = "TOP", x = -130, y = -140 },
	{ unit = "arena2", id = "unitframe_arena2", label = "Arena Enemy 2", order = 31, anchor = "TOP", x = 0, y = -140 },
	{ unit = "arena3", id = "unitframe_arena3", label = "Arena Enemy 3", order = 32, anchor = "TOP", x = 130, y = -140 },
	{ unit = "boss1", id = "unitframe_boss1", label = "Boss Frame 1", order = 40, anchor = "RIGHT", x = -30, y = 270 },
	{ unit = "boss2", id = "unitframe_boss2", label = "Boss Frame 2", order = 41, anchor = "RIGHT", x = -30, y = 180 },
	{ unit = "boss3", id = "unitframe_boss3", label = "Boss Frame 3", order = 42, anchor = "RIGHT", x = -30, y = 90 },
	{ unit = "boss4", id = "unitframe_boss4", label = "Boss Frame 4", order = 43, anchor = "RIGHT", x = -30, y = 0 },
	{ unit = "boss5", id = "unitframe_boss5", label = "Boss Frame 5", order = 44, anchor = "RIGHT", x = -30, y = -90 },
}

local HEALER_RIGHT_FRAME_SHIFT = 100
local LEGACY_HEALER_RIGHT_FRAME_SHIFT = 60
local HEALER_RIGHT_FRAME_IDS = {
	unitframe_target = true,
	unitframe_targettarget = true,
	unitframe_focus = true,
	unitframe_focustarget = true,
}

local function getPlayerSpecRole()
	local getSpec = (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization) or GetSpecialization
	if type(getSpec) ~= "function" then
		return nil
	end
	local ok, spec = pcall(getSpec)
	if not ok or spec == nil or issecret(spec) then
		return nil
	end
	local getRole = GetSpecializationRole
	if type(getRole) == "function" then
		local okRole, role = pcall(getRole, spec)
		if okRole and role ~= nil and not issecret(role) then
			return role
		end
	end
	local getInfo = (C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo) or GetSpecializationInfo
	if type(getInfo) == "function" then
		local okInfo, specID, name, description, icon, role = pcall(getInfo, spec)
		if okInfo and role ~= nil and not issecret(role) then
			return role
		end
	end
	return nil
end

local function isHealerSpec()
	return getPlayerSpecRole() == "HEALER"
end

local function getUnitFrameDefaultX(def)
	local x = def.x or 0
	if HEALER_RIGHT_FRAME_IDS[def.id] then
		return x + HEALER_RIGHT_FRAME_SHIFT
	end
	return x
end

local OLD_UNIT_FRAME_DEFAULT_POSITIONS = {
	unitframe_player = { { x = -420, y = 140 } },
	unitframe_target = { { x = 420, y = 140 }, { x = 480, y = 140 }, { x = 520, y = 140 } },
	unitframe_targettarget = { { x = 290, y = 140 }, { x = 350, y = 140 }, { x = 390, y = 140 }, { x = 520, y = 148 }, { x = 635, y = 148 } },
	unitframe_focus = { { x = 420, y = 260 }, { x = 480, y = 260 }, { x = 520, y = 260 }, { x = 420, y = 320 }, { x = 480, y = 320 }, { x = 520, y = 320 } },
	unitframe_focustarget = { { x = 290, y = 260 }, { x = 350, y = 260 }, { x = 390, y = 260 }, { x = 290, y = 320 }, { x = 350, y = 320 }, { x = 390, y = 320 }, { x = 290, y = 400 }, { x = 350, y = 400 }, { x = 390, y = 400 } },
}

local function updateHealerRightFrameDefaults()
	local entries = FrameConfig and FrameConfig.entries
	local profile = QUI.db and QUI.db.profile
	local frames = profile and profile.frames
	local changed = {}
	for _, def in ipairs(UNIT_DEFS) do
		local newX = getUnitFrameDefaultX(def)
		local newY = def.y or 0
		local newW = def.width or 120
		local newH = def.height or 64
		local entry = entries and entries[def.id]
		if entry and entry.defaults then
			if HEALER_RIGHT_FRAME_IDS[def.id] then
				entry.defaults.x = newX
			end
			entry.defaults.y = newY
			entry.defaults.width = newW
			entry.defaults.height = newH
		end
		local oldPositions = OLD_UNIT_FRAME_DEFAULT_POSITIONS[def.id]
		local hasCustomSize = (def.width and def.width ~= 120) or (def.height and def.height ~= 64)
		local special = HEALER_RIGHT_FRAME_IDS[def.id] or oldPositions or hasCustomSize
		if special then
			local cfg = frames and frames[def.id]
			if type(cfg) == "table" then
				local anchor = cfg.anchor
				local x = tonumber(cfg.x)
				local y = tonumber(cfg.y)
				local anchorOK = anchor == nil or anchor == def.anchor
				local matched = false
				if oldPositions and anchorOK and x and y then
					local ix = floor(x + 0.5)
					local iy = floor(y + 0.5)
					for j = 1, #oldPositions do
						local old = oldPositions[j]
						if ix == old.x and iy == old.y then
							matched = true
							break
						end
					end
				end
				local sizeResize = hasCustomSize
				local sizeMatched = sizeResize and tonumber(cfg.width) == 120 and tonumber(cfg.height) == 64
				if matched or sizeMatched then
					local newCfgX = matched and newX or x
					local newCfgY = matched and newY or y
					local newCfgW = tonumber(cfg.width)
					local newCfgH = tonumber(cfg.height)
					if sizeResize then
						newCfgW = (newCfgW == 120) and newW or newCfgW
						newCfgH = (newCfgH == 64) and newH or newCfgH
					end
					if newCfgX ~= x or newCfgY ~= y or newCfgW ~= tonumber(cfg.width) or newCfgH ~= tonumber(cfg.height) then
						cfg.anchor = def.anchor
						cfg.x = newCfgX
						cfg.y = newCfgY
						if newCfgW then cfg.width = newCfgW end
						if newCfgH then cfg.height = newCfgH end
						changed[#changed + 1] = def.id
					end
				end
			end
		end
	end
	if FrameConfig and FrameConfig.Apply then
		for i = 1, #changed do
			FrameConfig:Apply(changed[i])
		end
	end
end
local AURA_OVERLAY_SIZE = 18
local aura_container_available
local aura_container_probe

local function party_aura_containers_supported()
	if aura_container_available ~= nil then
		return aura_container_available
	end
	if InCombatLockdown() then
		return nil
	end
	local ok, frame = pcall(CreateFrame, "AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
	if ok and frame and type(frame.AddAuraGroup) == "function" then
		aura_container_available = true
		aura_container_probe = frame
		pcall(frame.SetEnabled, frame, false)
		pcall(frame.Hide, frame)
		return true
	end
	aura_container_available = false
	return false
end

local function style_party_aura_button(button)
	button:SetSize(AURA_OVERLAY_SIZE, AURA_OVERLAY_SIZE)
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetAllPoints(button)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	pcall(button.SetIcon, button, icon)
	local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
	cooldown:SetAllPoints(icon)
	cooldown:SetHideCountdownNumbers(true)
	pcall(cooldown.SetDrawEdge, cooldown, false)
	pcall(cooldown.SetDrawBling, cooldown, false)
	pcall(button.SetDurationCooldown, button, cooldown)
	local count = cooldown:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 1, -1)
	pcall(button.SetApplicationCount, button, count)
	pcall(button.SetHideTooltipInCombat, button, false)
end

local function apply_party_container_flow(container, flow_anchor, vertical, hdir, vdir, max_line)
	if container.SetFlowLayoutAnchorPoint then
		pcall(container.SetFlowLayoutAnchorPoint, container, flow_anchor)
	end
	local anchor_util = _G.AnchorUtil
	if anchor_util then
		local dirs = anchor_util.FlowDirection
		local axes = anchor_util.FlowLayoutAxis
		if container.SetFlowLayoutAxis and axes then
			local axis = vertical and axes.Vertical or axes.Horizontal
			if axis ~= nil then
				pcall(container.SetFlowLayoutAxis, container, axis)
			end
		end
		if container.SetFlowLayoutGrowthDirection and dirs then
			local h = hdir == "LEFT" and dirs.Left or dirs.Right
			local v = vdir == "UP" and dirs.Up or dirs.Down
			if h ~= nil and v ~= nil then
				pcall(container.SetFlowLayoutGrowthDirection, container, h, v)
			end
		end
	end
	if container.SetFlowLayoutPadding then
		pcall(container.SetFlowLayoutPadding, container, 0, 0, 0, 0)
	end
	if container.SetFlowLayoutMaximumLineSize and max_line then
		pcall(container.SetFlowLayoutMaximumLineSize, container, max_line)
	end
end

local function create_party_aura_container(parent, anchor_frame, unit, group, filter, candidate, anchor_point, flow_anchor, vertical, hdir, vdir, max_count, width)
	local layout = {
		elementWidth = AURA_OVERLAY_SIZE,
		elementHeight = AURA_OVERLAY_SIZE,
		elementSpacing = 1,
		lineSpacing = 1,
		groupSpacing = 0,
		groupLineSpacing = 0,
		layoutIndex = 1,
	}
	local options = {
		maxFrameCount = max_count,
		initializeFrame = function(button)
			local ok = pcall(style_party_aura_button, button)
			if not ok then
				pcall(button.SetSize, button, AURA_OVERLAY_SIZE, AURA_OVERLAY_SIZE)
			end
		end,
		layout = layout,
	}
	if candidate then
		options.candidateFilters = candidate
	end
	local ok, container = pcall(function()
		local c = CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate")
		if not c or type(c.AddAuraGroup) ~= "function" then
			error("AuraContainer unsupported")
		end
		c:SetFrameLevel(parent:GetFrameLevel() + 2)
		pcall(c.SetEditModePreviewEnabled, c, false)
		c:SetUnit(unit)
		apply_party_container_flow(c, flow_anchor, vertical, hdir, vdir, width)
		c:AddAuraGroup(group, filter, options)
		c:SetAuraGroupMaxFrameCount(group, max_count)
		c:SetEnabled(true)
		c:ClearAllPoints()
		c:SetPoint(anchor_point, anchor_frame, anchor_point, anchor_point == "TOPLEFT" and 2 or 2, anchor_point == "TOPLEFT" and -2 or 2)
		c:SetSize(width, AURA_OVERLAY_SIZE)
		c:Show()
		return c
	end)
	if not ok or not container then
		if container then
			pcall(container.SetEnabled, container, false)
			pcall(container.Hide, container)
		end
		return nil
	end
	return container
end

local function get_party_buff_candidate()
	local raid = QUI.db and QUI.db.profile and QUI.db.profile.raidframe
	if raid and raid.disable_healer_hot_filter then
		return nil, true
	end
	local raidFrame = QUI.RaidFrame
	local getSpellIds = raidFrame and raidFrame.GetSpellIds
	if type(getSpellIds) ~= "function" then
		return nil, false
	end
	local ok, spellIds = pcall(getSpellIds)
	if ok and type(spellIds) == "table" then
		return { includeSpellIDs = spellIds }, true
	end
	return nil, false
end

setup_party_aura_overlay = function(data)
	if data.party_aura then
		return data.party_aura.ready
	end
	local supported = party_aura_containers_supported()
	if supported ~= true then
		if supported == false then
			data.party_aura = { ready = false }
		end
		return false
	end
	local candidate, hasCandidate = get_party_buff_candidate()
	local width = 114
	local buff = create_party_aura_container(data.frame, data.realframe, data.unit, "buffs", "HELPFUL|PLAYER", candidate,
		"TOPLEFT", "TOPLEFT", false, "RIGHT", "DOWN", 5, width)
	local state = { ready = buff ~= nil, buff = buff, has_candidate = hasCandidate }
	data.party_aura = state
	return state.ready
end

update_party_aura_candidate = function(data)
	local state = data.party_aura
	if not state or not state.ready or state.has_candidate or state.no_candidate then
		return
	end
	local candidate, hasCandidate = get_party_buff_candidate()
	if hasCandidate then
		state.has_candidate = true
		if candidate and state.buff and state.buff.SetAuraGroupCandidateFilters then
			pcall(state.buff.SetAuraGroupCandidateFilters, state.buff, "buffs", candidate)
		end
	end
end

local OLD_PARTY_FRAME_DEFAULT_POSITIONS = {
	unitframe_party1 = { { x = -420, y = 20 }, { x = -195, y = 66 } },
	unitframe_party2 = { { x = -290, y = 20 }, { x = -65, y = 66 } },
	unitframe_party3 = { { x = -160, y = 20 }, { x = 65, y = 66 } },
	unitframe_party4 = { { x = -30, y = 20 }, { x = 195, y = 66 } },
}

local function migratePartyFrameDefaultLayout()
	local profile = QUI.db and QUI.db.profile
	local frames = profile and profile.frames
	if type(frames) ~= "table" then
		return
	end
	local changed = {}
	for _, def in ipairs(UNIT_DEFS) do
		local oldPositions = OLD_PARTY_FRAME_DEFAULT_POSITIONS[def.id]
		if oldPositions then
			local cfg = frames[def.id]
			if type(cfg) == "table" then
				local anchor = cfg.anchor or "BOTTOM"
				local x = tonumber(cfg.x)
				local y = tonumber(cfg.y)
				local matched = false
				if anchor == "BOTTOM" and x and y then
					local ix = floor(x + 0.5)
					local iy = floor(y + 0.5)
					for j = 1, #oldPositions do
						local old = oldPositions[j]
						if ix == old.x and iy == old.y then
							matched = true
							break
						end
					end
				end
				if matched then
					cfg.anchor = "BOTTOM"
					cfg.x = def.x
					cfg.y = def.y
					changed[#changed + 1] = def.id
				end
			end
		end
	end
	if FrameConfig and FrameConfig.Apply then
		for i = 1, #changed do
			FrameConfig:Apply(changed[i])
		end
	end
end

local function cofunc(def)
	local unit = def.unit
	local realframe = CreateFrame("Frame", nil, UIParent)
	local frame = CreateFrame("Frame", nil, realframe)
	frame:Hide()
	local secureunitbutton = CreateFrame("Button", nil, realframe, "SecureUnitButtonTemplate")
	secureunitbutton:SetAttribute("unit", unit)
	secureunitbutton:SetAttribute("type1", "target")
	secureunitbutton:SetAttribute("type2", "togglemenu")
	secureunitbutton:RegisterForClicks("AnyDown")
	secureunitbutton.unit = unit
	if def.partyOnly and unit == "player" and RegisterStateDriver then
		pcall(RegisterStateDriver, secureunitbutton, "visibility", "[group:party] show; hide")
	elseif RegisterUnitWatch then
		pcall(RegisterUnitWatch, secureunitbutton)
	end
	frame:SetAllPoints(realframe)
	secureunitbutton:SetAllPoints(realframe)
	local update_unit
	local function unit_matches(u)
		if u == nil then
			return true
		end
		if issecret(u) then
			return false
		end
		if u == unit then
			return true
		end
		if unit == "target" or unit == "focus" or unit == "targettarget" or unit == "focustarget" or unit == "pettarget" or unit == "pet" then
			local ok, same = pcall(UnitIsUnit, u, unit)
			if ok and not issecret(same) then
				return same == true
			end
		end
		return false
	end
	local function resume(tag, event, u)
		if update_unit and unit_matches(u) then
			update_unit(tag, event)
		end
	end
	local function nounit(tag, ...)
		if update_unit then
			update_unit(tag)
		end
	end
	local default_width = def.width or 120
	local default_height = def.height or 64
	realframe:SetSize(default_width, default_height)
	realframe:SetPoint(def.anchor or "BOTTOM", UIParent, def.anchor or "BOTTOM", getUnitFrameDefaultX(def), def.y or 0)
	local statusbar = CreateFrame("StatusBar", nil, frame)
	statusbar:SetFrameStrata("BACKGROUND")
	statusbar:SetStatusBarTexture([[Interface\BUTTONS\WHITE8X8]])
	statusbar:SetStatusBarColor(0, 1, 0)
	local resourcebar = CreateFrame("StatusBar", nil, frame)
	resourcebar:SetFrameLevel(frame:GetFrameLevel())
	resourcebar:SetStatusBarTexture([[Interface\BUTTONS\WHITE8X8]])
	local castbar = CreateFrame("StatusBar", nil, frame)
	castbar:SetFrameLevel(frame:GetFrameLevel())
	castbar:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, 0)
	castbar:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 0, 0)
	castbar:SetHeight(15)
	castbar:SetStatusBarTexture([[Interface\BUTTONS\WHITE8X8]])
	castbar:SetStatusBarColor(0, 1, 1, 1)
	secureunitbutton:SetScript("OnEnter", UnitFrame_OnEnter)
	secureunitbutton:SetScript("OnLeave", UnitFrame_OnLeave)

	local healthtext = statusbar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	healthtext:SetFont([[FONTS\FRIZQT__.ttf]], 12)
	local healthtext_max = statusbar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	healthtext_max:SetFont([[FONTS\FRIZQT__.ttf]], 12)
	local resourcetext = resourcebar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	resourcetext:SetFont([[FONTS\FRIZQT__.ttf]], 12)
	local resourcetext_max = resourcebar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	resourcetext_max:SetFont([[FONTS\FRIZQT__.ttf]], 12)

	local font = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	font:SetPoint("BOTTOM", castbar, "BOTTOM", 0, -12)
	font:SetFont([[FONTS\FRIZQT__.ttf]], 12)
	local castbar_text = castbar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	castbar_text:SetPoint("CENTER", castbar, "CENTER", 0, 0)
	castbar_text:SetFont([[FONTS\FRIZQT__.ttf]], 12)

	local resource_pool = CreateFramePool("StatusBar", frame)
	local layout = {
		vertical = false,
		width = 120,
		height = 64,
		resource_height = 10,
	}
	local function refresh_unit()
		if update_unit then
			update_unit(0, "QUI_LAYOUT")
		end
	end
	local function apply_layout(width, height)
		if width then
			layout.width = max(30, tonumber(width) or layout.width)
		end
		if height then
			layout.height = max(30, tonumber(height) or layout.height)
		end
		local profile = QUI.db and QUI.db.profile
		local vertical = profile and profile.unitFrameVertical == true
		layout.show_percent = profile and profile.unitFrameShowPercent == true
		layout.show_full_number = profile and profile.unitFrameShowFullNumber == true
		local frame_width, frame_height = layout.width, layout.height
		local resource_height = math.min(10, math.max(4, floor(frame_height * 0.25)))
		layout.vertical = vertical
		layout.resource_height = resource_height

		resource_pool:ReleaseAll()
		statusbar:ClearAllPoints()
		resourcebar:ClearAllPoints()
		castbar:ClearAllPoints()
		castbar:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, 0)
		castbar:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 0, 0)
		if vertical then
			-- Previous QUI layout: vertical health bar with the resource bar
			-- as a vertical strip on the right.
			statusbar:SetOrientation("VERTICAL")
			statusbar:SetRotatesTexture(true)
			statusbar:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
			statusbar:SetSize(max(8, frame_width - 10), frame_height)
			resourcebar:SetOrientation("VERTICAL")
			resourcebar:SetRotatesTexture(true)
			resourcebar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
			resourcebar:SetSize(10, frame_height)
		else
			-- Blizzard/ElvUI default logic: horizontal health bar on top
			-- growing right, resource bar horizontally below it.
			resourcebar:SetOrientation("HORIZONTAL")
			resourcebar:SetRotatesTexture(false)
			resourcebar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
			resourcebar:SetSize(frame_width, resource_height)
			statusbar:SetOrientation("HORIZONTAL")
			statusbar:SetRotatesTexture(false)
			statusbar:SetPoint("BOTTOMLEFT", resourcebar, "TOPLEFT", 0, 0)
			statusbar:SetSize(frame_width, max(1, frame_height - resource_height))
		end
		-- Keep health and resource values on their bars in both layouts.
		local function position_values(bar, current, maxvalue)
			current:ClearAllPoints()
			maxvalue:ClearAllPoints()
			if vertical then
				current:SetPoint("TOP", bar, "TOP", 0, -2)
				current:SetJustifyH("CENTER")
				maxvalue:SetPoint("BOTTOM", bar, "BOTTOM", 0, 2)
				maxvalue:SetJustifyH("CENTER")
			else
				current:SetPoint("LEFT", bar, "LEFT", 2, 0)
				current:SetJustifyH("LEFT")
				maxvalue:SetPoint("RIGHT", bar, "RIGHT", -2, 0)
				maxvalue:SetJustifyH("RIGHT")
			end
		end
		position_values(statusbar, healthtext, healthtext_max)
		position_values(resourcebar, resourcetext, resourcetext_max)
	end

	local percent_curve
	if C_CurveUtil and C_CurveUtil.CreateCurve and (UnitHealthPercent or UnitPowerPercent) then
		percent_curve = CurveConstants and CurveConstants.ScaleTo100
		if not percent_curve then
			percent_curve = C_CurveUtil.CreateCurve()
			percent_curve:SetType(Enum.LuaCurveType.Linear)
			percent_curve:AddPoint(0, 0)
			percent_curve:AddPoint(1, 100)
		end
	end

	local function set_formatted(fontstring, fmt, ...)
		local ok = pcall(fontstring.SetFormattedText, fontstring, fmt, ...)
		if not ok then
			fontstring:SetText("")
		end
	end

	local function compact_component(value)
		local text = string.format("%.1f", value)
		text = string.gsub(text, "%.0$", "")
		return text
	end

	local function abbreviate_number(value)
		local abs_value = math.abs(value)
		if abs_value >= 1e12 then
			return compact_component(value / 1e12) .. "t"
		elseif abs_value >= 1e9 then
			return compact_component(value / 1e9) .. "b"
		elseif abs_value >= 1e6 then
			return compact_component(value / 1e6) .. "m"
		elseif abs_value >= 1e3 then
			return compact_component(value / 1e3) .. "k"
		end
		return string.format("%d", value)
	end

	local function set_numeric_text(fontstring, value, is_secret)
		if layout.show_full_number then
			if not is_secret then
				fontstring:SetText(string.format("%d", value))
			else
				set_formatted(fontstring, "%d", value)
			end
			return
		end
		if not is_secret then
			fontstring:SetText(abbreviate_number(value))
			return
		end
		local data = get_abbreviate_data()
		if data then
			local ok, text = pcall(AbbreviateNumbers, value, data)
			if ok and type(text) == "string" then
				local setok = pcall(fontstring.SetText, fontstring, text)
				if setok then
					return
				end
			end
		end
		set_formatted(fontstring, "%d", value)
	end

	local function set_value_text(current_text, max_text, unit, value, maxvalue, is_secret, is_health)
		current_text:Show()
		if not layout.show_percent then
			set_numeric_text(current_text, value, is_secret)
			set_numeric_text(max_text, maxvalue, is_secret)
			max_text:Show()
			return
		end
		max_text:SetText("")
		if is_health and percent_curve and UnitHealthPercent then
			local percent = UnitHealthPercent(unit, true, percent_curve)
			set_formatted(current_text, "%.0f", percent)
		elseif not is_health and percent_curve and UnitPowerPercent then
			local percent = UnitPowerPercent(unit, nil, true, percent_curve)
			set_formatted(current_text, "%.0f", percent)
		elseif not is_secret and maxvalue > 0 then
			set_formatted(current_text, "%.0f", 100 * value / maxvalue)
		else
			current_text:SetText("")
		end
	end

	local buff_container = CreateFrame("Frame", nil, frame)
	buff_container:SetSize(AURA_ICON_COLUMNS * (AURA_ICON_SIZE + AURA_ICON_SPACING), AURA_ICON_SIZE)
	local debuff_container = CreateFrame("Frame", nil, frame)
	debuff_container:SetSize(AURA_ICON_COLUMNS * (AURA_ICON_SIZE + AURA_ICON_SPACING), AURA_ICON_SIZE)
	buff_container:SetPoint("BOTTOM", realframe, "TOP", 0, 46)
	debuff_container:SetPoint("TOP", font, "BOTTOM", 0, -15)

	local data = {
		unit = unit,
		def = def,
		frame = frame,
		realframe = realframe,
		buff_container = buff_container,
		debuff_container = debuff_container,
		font = font,
		buff_icons = {},
		debuff_icons = {},
		apply_layout = apply_layout,
		refresh = refresh_unit,
	}
	UnitFrame.frames[#UnitFrame.frames + 1] = data
	if def.partyOnly then
		setup_party_aura_overlay(data)
	end
	apply_layout(default_width, default_height)

	if FrameConfig then
		FrameConfig:Register({
			id = def.id,
			label = def.label,
			category = "unitframe",
			order = def.order,
			defaults = {
				anchor = def.anchor or "BOTTOM",
				x = getUnitFrameDefaultX(def),
				y = def.y or 0,
				width = default_width,
				height = default_height,
				scale = 1,
			},
			fields = {
				{ key = "width", name = "Width", type = "range", min = 30, max = 400, step = 1, bigStep = 5 },
				{ key = "height", name = "Height", type = "range", min = 30, max = 600, step = 1, bigStep = 10 },
				{ key = "scale", name = "Scale", type = "range", min = 0.4, max = 2.0, step = 0.05, bigStep = 0.1 },
			},
			getFrame = function() return realframe end,
			apply = function(cfg)
				local width = max(30, tonumber(cfg.width) or default_width)
				local height = max(30, tonumber(cfg.height) or default_height)
				local anchor = cfg.anchor or "BOTTOM"
				local x = tonumber(cfg.x) or 0
				local y = tonumber(cfg.y) or 0
				realframe:ClearAllPoints()
				realframe:SetPoint(anchor, UIParent, anchor, floor(x + 0.5), floor(y + 0.5))
				realframe:SetSize(width, height)
				realframe:SetScale(tonumber(cfg.scale) or 1)
				apply_layout(width, height)
				refresh_unit()
			end,
		})
	end

	do
		local tbls = {
			{"UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_HEAL_PREDICTION", "UNIT_COMBAT", "UNIT_CONNECTION"},
			{"UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_POWER_FREQUENT"},
			{"UNIT_MODEL_CHANGED"},
			{"UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE",
			"UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE"},
		}
		if WOW_PROJECT_ID ~= WOW_PROJECT_MAINLINE and WOW_PROJECT_ID ~= WOW_PROJECT_CAMELOT then
			local tbs4 = tbls[4]
			tbs4[#tbs4] = nil
			tbs4[#tbs4] = nil
		end
		for j = 1, #tbls do
			local tbl = tbls[j]
			for i = 1, #tbl do
				UnitFrame.RegisterEvent(frame, tbl[i], resume, j)
			end
		end
		UnitFrame.RegisterEvent(frame, "UNIT_AURA", resume, 5)
		if unit == "player" then
			UnitFrame.RegisterEvent(frame, "PLAYER_REGEN_DISABLED", nounit, 1)
			UnitFrame.RegisterEvent(frame, "PLAYER_REGEN_ENABLED", nounit, 1)
		end
		local refreshEvents = { "LOADING_SCREEN_DISABLED", "PLAYER_ENTERING_WORLD" }
		if unit == "target" then
			refreshEvents[#refreshEvents + 1] = "PLAYER_TARGET_CHANGED"
		elseif unit == "targettarget" then
			refreshEvents[#refreshEvents + 1] = "PLAYER_TARGET_CHANGED"
			refreshEvents[#refreshEvents + 1] = "UNIT_TARGET"
		elseif unit == "focus" then
			refreshEvents[#refreshEvents + 1] = "PLAYER_FOCUS_CHANGED"
		elseif unit == "focustarget" then
			refreshEvents[#refreshEvents + 1] = "PLAYER_FOCUS_CHANGED"
			refreshEvents[#refreshEvents + 1] = "UNIT_TARGET"
		elseif unit == "pet" or unit == "pettarget" then
			refreshEvents[#refreshEvents + 1] = "UNIT_PET"
			refreshEvents[#refreshEvents + 1] = "GROUP_ROSTER_UPDATE"
			if unit == "pettarget" then
				refreshEvents[#refreshEvents + 1] = "UNIT_TARGET"
			end
		elseif unit:match("^party%d$") then
			refreshEvents[#refreshEvents + 1] = "GROUP_ROSTER_UPDATE"
			refreshEvents[#refreshEvents + 1] = "RAID_ROSTER_UPDATE"
		elseif unit:match("^partypet%d$") then
			refreshEvents[#refreshEvents + 1] = "GROUP_ROSTER_UPDATE"
			refreshEvents[#refreshEvents + 1] = "RAID_ROSTER_UPDATE"
			refreshEvents[#refreshEvents + 1] = "UNIT_PET"
		elseif unit:match("^arena%d$") then
			refreshEvents[#refreshEvents + 1] = "ARENA_OPPONENT_UPDATE"
			refreshEvents[#refreshEvents + 1] = "ARENA_PREP_OPPONENT_SPECIALIZATIONS"
		elseif unit:match("^boss%d$") then
			refreshEvents[#refreshEvents + 1] = "INSTANCE_ENCOUNTER_ENGAGE_UNIT"
		end
		if def.partyOnly then
			refreshEvents[#refreshEvents + 1] = "GROUP_ROSTER_UPDATE"
			refreshEvents[#refreshEvents + 1] = "RAID_ROSTER_UPDATE"
		end
		for i = 1, #refreshEvents do
			UnitFrame.RegisterEvent(frame, refreshEvents[i], nounit, 3)
		end
	end

	local function resume4()
		if update_unit then
			update_unit(4)
		end
	end
	local ticker
	local class_colors = CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
	local lastguid
	-- 12.2 returns UnitHealth/UnitHealthMax/UnitPower/UnitPowerMax as secret
	-- Quantity-tagged values even for the player. Pass them only to
	-- quantity-aware widget APIs (StatusBar values and FontString formatting),
	-- never to Lua arithmetic, comparisons, SetAlpha or statusbar color alpha.
	local UnitPowerMax = UnitPowerMax
	local UnitPower = UnitPower
	local function update_unit_body(tag, event)
		repeat
		local guid
		local okGuid, guidValue = pcall(UnitGUID, unit)
		if okGuid and not issecret(guidValue) then
			guid = guidValue
		end
		if def.partyOnly then
			local in_party = IsInGroup and IsInGroup() and not (IsInRaid and IsInRaid())
			if not in_party then
				frame:Hide()
				lastguid = nil
				if ticker then
					ticker:Cancel()
					ticker = nil
				end
				break
			end
		end
		if guid == nil and not UnitExists(unit) then
			frame:Hide()
			lastguid = nil
			if ticker then
				ticker:Cancel()
				ticker = nil
			end
			break
		end
		frame:Show()
		lastguid = guid
		if tag == 0 or tag == 1 or tag == 3 then
			local name, server = UnitName(unit)
			if issecret(name) or issecret(server) then
				font:SetText("")
			elseif server and server ~= "" then
				font:SetText(name .. "-" .. server)
			else
				font:SetText(name or "")
			end
			local inCombat = UnitAffectingCombat(unit)
			if issecret(inCombat) then
				inCombat = false
			end
			if inCombat then
				font:SetTextColor(1, 0, 0, 1)
			else
				font:SetTextColor(1, 1, 1, 1)
			end
			local healthmax = UnitHealthMax(unit)
			local health = UnitHealth(unit)
			local health_secret = issecret(healthmax) or issecret(health)
			local _, class = UnitClass(unit)
			local cr, cg, cb = 0, 0, 0
			if class ~= nil and not issecret(class) then
				local color = class_colors[class]
				if color then
					cr, cg, cb = color.r, color.g, color.b
				end
			end
			statusbar:SetStatusBarColor(cr, cg, cb, 1)
			if health_secret then
				pcall(statusbar.SetMinMaxValues, statusbar, 0, healthmax)
				pcall(statusbar.SetValue, statusbar, health)
			else
				statusbar:SetMinMaxValues(0, healthmax)
				statusbar:SetValue(health)
			end
			local connected = UnitIsConnected(unit)
			if issecret(connected) then
				connected = nil
			end
			local dead = UnitIsDead(unit)
			if issecret(dead) then
				dead = nil
			end
			local ghost = UnitIsGhost(unit)
			if issecret(ghost) then
				ghost = nil
			end
			if connected == false then
				healthtext:SetText(_G.PLAYER_OFFLINE or "Offline")
				healthtext_max:SetText("")
			elseif dead == true then
				healthtext:SetText(_G.DEAD or "Dead")
				healthtext_max:SetText("")
			elseif ghost == true then
				healthtext:SetText(_G.GHOST or "Ghost")
				healthtext_max:SetText("")
			else
				set_value_text(healthtext, healthtext_max, unit, health, healthmax, health_secret, true)
			end
			healthtext:SetAlpha(1)
			healthtext_max:SetAlpha(1)
			healthtext:Show()
		end
		if tag == 0 or tag == 2 or tag == 3 then
			local powerType = UnitPowerType(unit)
			if issecret(powerType) then
				powerType = nil
			end
			local last = resourcebar
			if powerType ~= nil then
				local powercolor = PowerBarColor[powerType]
				if powercolor then
					resourcebar:SetStatusBarColor(powercolor.r, powercolor.g, powercolor.b, powercolor.a or 1)
				else
					resourcebar:SetStatusBarColor(0, 0, 0, 1)
				end
				local pmx = UnitPowerMax(unit)
				local pw = UnitPower(unit)
				local power_secret = issecret(pmx) or issecret(pw)
				if power_secret then
					pcall(resourcebar.SetMinMaxValues, resourcebar, 0, pmx)
					pcall(resourcebar.SetValue, resourcebar, pw)
					set_value_text(resourcetext, resourcetext_max, unit, pw, pmx, power_secret, false)
				else
					resourcebar:SetMinMaxValues(0, pmx)
					resourcebar:SetValue(pw)
					if pmx > 0 then
						set_value_text(resourcetext, resourcetext_max, unit, pw, pmx, power_secret, false)
					else
						resourcetext:SetText("")
						resourcetext_max:SetText("")
						resourcetext:Hide()
						resourcetext_max:Hide()
					end
				end
				resource_pool:ReleaseAll()
				last = resourcebar
				for i = max(powerType + 1, 4), 18 do
					local resource_max = UnitPowerMax(unit, i)
					if not issecret(resource_max) and resource_max ~= 0 then
						local newsb = resource_pool:Acquire()
						newsb:ClearAllPoints()
						newsb:SetStatusBarTexture([[Interface\BUTTONS\WHITE8X8]])
						local extracolor = PowerBarColor[i]
						if extracolor then
							newsb:SetStatusBarColor(extracolor.r, extracolor.g, extracolor.b, extracolor.a or 1)
						else
							newsb:SetStatusBarColor(1, 0, 1, 1)
						end
						newsb:SetFrameLevel(frame:GetFrameLevel())
						if layout.vertical then
							newsb:SetOrientation("VERTICAL")
							newsb:SetRotatesTexture(true)
							newsb:SetPoint("TOPLEFT", last, "TOPRIGHT", 0, 0)
							newsb:SetSize(10, layout.height)
						else
							newsb:SetOrientation("HORIZONTAL")
							newsb:SetRotatesTexture(false)
							newsb:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, 0)
							newsb:SetSize(layout.width, layout.resource_height)
						end
						newsb:SetMinMaxValues(0, resource_max)
						local resource_power = UnitPower(unit, i)
						if issecret(resource_power) then
							pcall(newsb.SetValue, newsb, resource_power)
						else
							newsb:SetValue(resource_power)
						end
						newsb:Show()
						last = newsb
					end
				end
			end
			if not layout.vertical then
				castbar:ClearAllPoints()
				if last ~= resourcebar then
					castbar:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, 0)
					castbar:SetPoint("TOPRIGHT", last, "BOTTOMRIGHT", 0, 0)
				else
					castbar:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, 0)
					castbar:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 0, 0)
				end
			end
		end
		if tag == 0 or tag == 3 or tag == 4 then
			local spell, displayName, icon, startTime, endTime, isTradeSkill, castID, interrupt = UnitCastingInfo(unit)
			local cast_secret = issecret(spell) or issecret(displayName) or issecret(startTime) or issecret(endTime)
			if not cast_secret and spell == nil then
				spell, displayName, icon, startTime, endTime, isTradeSkill, castID, interrupt = UnitChannelInfo(unit)
				cast_secret = issecret(spell) or issecret(displayName) or issecret(startTime) or issecret(endTime)
			end
			if cast_secret then
				castbar:Hide()
				castbar_text:SetText("")
				if ticker then
					ticker:Cancel()
					ticker = nil
				end
			elseif spell then
				local gtime = GetTime() * 1000
				castbar:SetMinMaxValues(startTime, endTime)
				castbar:SetValue(gtime)
				castbar_text:SetFormattedText("|c0000ff00%s|r %.1f", displayName or spell, (endTime - gtime) / 1000)
				castbar:Show()
				if ticker == nil then
					ticker = C_Timer.NewTicker(0.01, resume4)
				end
			else
				castbar:Hide()
				castbar_text:SetText("")
				if ticker then
					ticker:Cancel()
					ticker = nil
				end
			end
		end
		if tag == 0 or tag == 3 or tag == 5 then
			update_frame_auras(data)
		end
		until true
	end
	update_unit = update_unit_body
	update_unit(0)
end

function UnitFrame:RefreshAllAuras()
	if not self.frames then
		return
	end
	for i = 1, #self.frames do
		local data = self.frames[i]
		if data and data.buff_container then
			update_frame_auras(data)
		end
	end
end

function UnitFrame:RefreshLayout()
	if not self.frames then
		return
	end
	for i = 1, #self.frames do
		local data = self.frames[i]
		if data then
			if data.apply_layout then
				data.apply_layout()
			end
			if data.refresh then
				data.refresh()
			end
		end
	end
end

function UnitFrame:OnInitialize()
	local profile = QUI.db and QUI.db.profile
	if profile and not profile.unitFrameWideDefaults then
		local frames = profile.frames
		if type(frames) == "table" then
			for id, cfg in pairs(frames) do
				if type(id) == "string" and string.find(id, "^unitframe_") and type(cfg) == "table" then
					if tonumber(cfg.width) == 74 and tonumber(cfg.height) == 64 then
						cfg.width = 120
						local x, y = cfg.x, cfg.y
						if id == "unitframe_pet" and x == -330 and y == 140 then
							cfg.x = -290
						elseif id == "unitframe_pettarget" and x == -240 and y == 140 then
							cfg.x = -160
						elseif id == "unitframe_targettarget" and x == 330 and y == 140 then
							cfg.x = 290
						elseif id == "unitframe_focustarget" and x == 330 and y == 260 then
							cfg.x = 290
						elseif id == "unitframe_arena1" and x == -90 and y == -140 then
							cfg.x = -130
						elseif id == "unitframe_arena3" and x == 90 and y == -140 then
							cfg.x = 130
						end
					end
				end
			end
		end
		profile.unitFrameWideDefaults = true
	end
	self.frames = {}
	for _, def in ipairs(UNIT_DEFS) do
		cofunc(def)
	end
	migratePartyFrameDefaultLayout()
	updateHealerRightFrameDefaults()
	if not self._healerLayoutWatcher then
		local watcher = CreateFrame("Frame")
		watcher:RegisterEvent("PLAYER_LOGIN")
		watcher:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
		watcher:SetScript("OnEvent", function()
			updateHealerRightFrameDefaults()
		end)
		self._healerLayoutWatcher = watcher
	end
end
