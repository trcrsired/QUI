local LibStub = LibStub
local AceAddon = LibStub("AceAddon-3.0")
local QUI = AceAddon:GetAddon("QUI")
local QUI_Options = AceAddon:NewAddon("QUI_Options","AceEvent-3.0")
local AceConfig = LibStub("AceConfig-3.0")
local AceConfigDialog = LibStub("AceConfigDialog-3.0")
local AceDBOptions = LibStub("AceDBOptions-3.0")

local ANCHOR_VALUES = {
	BOTTOM = "Bottom",
	BOTTOMLEFT = "Bottom Left",
	BOTTOMRIGHT = "Bottom Right",
	TOP = "Top",
	TOPLEFT = "Top Left",
	TOPRIGHT = "Top Right",
	LEFT = "Left",
	RIGHT = "Right",
	CENTER = "Center",
}

local CATEGORIES = {
	actionbar = { name = "Action Bars", order = 10 },
	unitframe = { name = "Unit Frames", order = 20 },
	raidframe = { name = "Raid Frames", order = 25 },
	other = { name = "Other Frames", order = 30 },
}

local function getConfigEntry(id, key)
	local FC = QUI.FrameConfig
	local cfg = FC and FC:Get(id)
	return cfg and cfg[key] or nil
end

local function setConfigEntry(id, key, isNumber)
	return function(_, value)
		if isNumber and type(value) == "string" then
			value = tonumber(value) or value
		end
		if value == nil then
			return
		end
		local FC = QUI.FrameConfig
		if FC then
			FC:Set(id, key, value)
		end
	end
end

local function buildFrameGroup(entry, order)
	local args = {}
	if entry.canMove ~= false then
		args.anchor = {
			type = "select",
			name = "Anchor",
			desc = "Anchor point on the screen for this frame.",
			order = 1,
			width = "normal",
			values = ANCHOR_VALUES,
			get = function() return getConfigEntry(entry.id, "anchor") or "CENTER" end,
			set = setConfigEntry(entry.id, "anchor", false),
		}
		args.x = {
			type = "range",
			name = "X Offset",
			order = 2,
			min = -3000,
			max = 3000,
			step = 1,
			bigStep = 10,
			width = "full",
			get = function() return getConfigEntry(entry.id, "x") or 0 end,
			set = setConfigEntry(entry.id, "x", true),
		}
		args.y = {
			type = "range",
			name = "Y Offset",
			order = 3,
			min = -3000,
			max = 3000,
			step = 1,
			bigStep = 10,
			width = "full",
			get = function() return getConfigEntry(entry.id, "y") or 0 end,
			set = setConfigEntry(entry.id, "y", true),
		}
	end

	local fieldOrder = (entry.canMove == false) and 1 or 4
	for _, field in ipairs(entry.fields or {}) do
		local option = {
			type = field.type,
			name = field.name or field.key,
			desc = field.desc,
			order = fieldOrder,
			width = field.width or "normal",
			get = function() return getConfigEntry(entry.id, field.key) end,
			set = setConfigEntry(entry.id, field.key, field.type == "range"),
		}
		if field.type == "range" then
			option.min = field.min
			option.max = field.max
			option.step = field.step or 1
			option.bigStep = field.bigStep or option.step
		elseif field.type == "select" then
			option.values = field.values
		end
		args[field.key] = option
		fieldOrder = fieldOrder + 1
	end

	args.reset = {
		type = "execute",
		name = "Reset This Frame",
		order = 90,
		confirm = true,
		func = function()
			if QUI.FrameConfig then
				QUI.FrameConfig:Reset(entry.id)
			end
		end,
	}

	return {
		type = "group",
		name = entry.label or entry.id,
		order = order,
		args = args,
	}
end

local function getRaidProfile()
	-- QUI_RaidFrame is a separate addon. Hide its options entirely when the
	-- user disabled it in favor of another raid/party frame addon.
	if not QUI.RaidFrame then
		return nil
	end
	local profile = QUI.db and QUI.db.profile
	return profile and profile.raidframe
end

local function updateRaidFrame()
	if QUI.RaidFrame then
		QUI.RaidFrame:RequestUpdate()
	end
end

local function lsmValues(kind, fallback)
	local values = {}
	local LSM = LibStub("LibSharedMedia-3.0", true)
	if LSM and LSM.List then
		local ok, list = pcall(LSM.List, LSM, kind)
		if ok and list then
			for _, name in ipairs(list) do
				if name then
					values[name] = name
				end
			end
		end
	end
	if fallback and not next(values) then
		values[fallback] = fallback
	end
	return values
end

local function buildRaidFrameSettings()
	local args = {}
	local order = 0.1
	local function add(key, option)
		option.order = order
		order = order + 1
		args[key] = option
	end
	local profile = QUI.db and QUI.db.profile
	add("enableRaidFrame", {
		type = "toggle",
		name = "Load Raid Frames at Launch",
		desc = "Disabled by default: QUI Raid Frames stay unloaded until you join a raid (on demand). Normal parties use QUI's horizontal Party Frames under Player Frame. Enabled: load raid frames as soon as the UI starts. Reload the UI after changing this option.",
		width = "full",
		get = function()
			return profile and (profile.loadRaidFrameAtLaunch == true or profile.enableRaidFrame == true)
		end,
		set = function(_, value)
			if profile then
				profile.loadRaidFrameAtLaunch = value and true or nil
				profile.enableRaidFrame = nil
			end
		end,
	})
	add("skipRaidFrameIfOtherLoaded", {
		type = "toggle",
		name = "Do Not Load If Another Raid Frame Addon Is Loaded",
		desc = "Enabled by default. Keep QUI Raid Frames unloaded when another known raid-frame addon is loaded (CRaidFrame, Grid/Grid2, VuhDo, HealBot, Cell, Plexus, Aptechka, etc.). Only loaded addons count; disabled addons do not. Reload the UI after changing this option.",
		width = "full",
		get = function()
			return not profile or profile.skipRaidFrameIfOtherLoaded ~= false
		end,
		set = function(_, value)
			if profile then
				profile.skipRaidFrameIfOtherLoaded = value and true or false
			end
		end,
	})
	if not getRaidProfile() then
		return {
			type = "group",
			name = "Raid Frame Settings",
			order = 2,
			args = args,
		}
	end
	local function get(key)
		local raid = getRaidProfile()
		return raid and raid[key]
	end
	local function set(key, value)
		local raid = getRaidProfile()
		if raid then
			raid[key] = value
		end
		updateRaidFrame()
	end
	local function toggleFlag(key, invert)
		return function(_, value)
			local raid = getRaidProfile()
			if not raid then
				return
			end
			if invert then
				if value then
					raid[key] = nil
				else
					raid[key] = true
				end
			else
				if value then
					raid[key] = true
				else
					raid[key] = nil
				end
			end
			updateRaidFrame()
		end,
		function()
			local value = get(key)
			if invert then
				return not value
			end
			return value
		end
	end
	local function toggleOption(name, key, invert, desc)
		local setter, getter = toggleFlag(key, invert)
		return {
			type = "toggle",
			name = name,
			desc = desc,
			width = "full",
			get = getter,
			set = setter,
		}
	end

	add("layoutHeader", {
		type = "description",
		name = "Layout, size and position are configured in the Raid Frames layout group above. Use /qui move to reposition the frame block.",
		width = "full",
	})
	add("vertical", toggleOption("Vertical Health Bars", "vertical", false, "Display health bars vertically instead of horizontally."))
	add("resourcebar", {
		type = "toggle",
		tristate = true,
		name = "Resource Bar",
		desc = "Auto (default): resource bar only where CRaidFrame's auto mode enables it. On: always show. Off: hide.",
		width = "full",
		get = function()
			return get("resourcebar")
		end,
		set = function(_, value)
			set("resourcebar", value)
		end,
	})
	add("resourcebar_length", {
		type = "range",
		name = "Resource Bar Length",
		min = 0,
		max = 120,
		step = 1,
		get = function()
			return get("resourcebar_length") or 10
		end,
		set = function(_, value)
			set("resourcebar_length", value)
		end,
	})
	add("solo", {
		type = "toggle",
		name = "Show Solo",
		desc = "Show your own frame when not in a party or raid. Disabled by default for QUI; QUI Raid Frames normally stay hidden while solo.",
		width = "full",
		get = function()
			local raid = getRaidProfile()
			return raid ~= nil and raid.show_solo == false
		end,
		set = function(_, value)
			local raid = getRaidProfile()
			if not raid then
				return
			end
			raid.show_solo = not value
			updateRaidFrame()
		end,
	})
	add("enable_blizzard", {
		type = "toggle",
		name = "Show Blizzard Compact Raid Frames",
		desc = "Reload the UI after changing this option so Blizzard's compact raid frames can be restored.",
		width = "full",
		get = function()
			return get("enable_blizzardcompactraidframes")
		end,
		set = function(_, value)
			local raid = getRaidProfile()
			if raid then
				raid.enable_blizzardcompactraidframes = value and true or nil
			end
			if not value and QUI.RaidFrame then
				QUI.RaidFrame:ADDON_LOADED("ADDON_LOADED", "Blizzard_CompactRaidFrames")
			end
		end,
	})
	add("font", {
		type = "select",
		name = "Font",
		width = "full",
		values = lsmValues("font", "Friz Quadrata TT"),
		get = function()
			return get("font")
		end,
		set = function(_, value)
			set("font", value)
		end,
	})
	add("font_size", {
		type = "range",
		name = "Font Size",
		min = 6,
		max = 40,
		step = 1,
		get = function()
			return get("font_size") or 12
		end,
		set = function(_, value)
			set("font_size", value)
		end,
	})
	add("font_scale", {
		type = "range",
		name = "Font Shrink Scale",
		desc = "Font scale used when the name does not fit the unit button width.",
		min = 0.1,
		max = 1,
		step = 0.01,
		get = function()
			return get("font_scale") or 0.8
		end,
		set = function(_, value)
			set("font_scale", value)
		end,
	})
	add("max_font_width_diff", {
		type = "range",
		name = "Max Font Width Difference",
		min = -100,
		max = 100,
		step = 1,
		get = function()
			return get("max_font_width_diff") or 0
		end,
		set = function(_, value)
			set("max_font_width_diff", value)
		end,
	})
	add("statusbar", {
		type = "select",
		name = "Health Bar Texture",
		width = "full",
		values = lsmValues("statusbar", "Solid"),
		get = function()
			return get("statusbar") or "Solid"
		end,
		set = function(_, value)
			set("statusbar", value)
		end,
	})
	add("background", {
		type = "select",
		name = "Background",
		width = "full",
		values = lsmValues("background", "Blizzard"),
		get = function()
			return get("background")
		end,
		set = function(_, value)
			set("background", value)
		end,
	})
	add("border", {
		type = "select",
		name = "Border",
		width = "full",
		values = lsmValues("border", "None"),
		get = function()
			return get("border")
		end,
		set = function(_, value)
			set("border", value)
		end,
	})
	add("border_size", {
		type = "range",
		name = "Border Size",
		min = 0,
		max = 20,
		step = 1,
		get = function()
			return get("border_size") or 0
		end,
		set = function(_, value)
			set("border_size", value)
		end,
	})
	add("buffs", {
		type = "range",
		name = "Buffs Shown",
		min = 1,
		max = 10,
		step = 1,
		get = function()
			return get("buffs") or 5
		end,
		set = function(_, value)
			set("buffs", value)
		end,
	})
	add("debuffs", {
		type = "range",
		name = "Debuffs Shown",
		min = 1,
		max = 10,
		step = 1,
		get = function()
			return get("debuffs") or 5
		end,
		set = function(_, value)
			set("debuffs", value)
		end,
	})
	add("castablebuffsonly", toggleOption("Only Castable Buffs", "castablebuffsonly", false))
	add("notplayerbuffsonly", toggleOption("Only Buffs Cast By You", "notplayerbuffsonly", true))
	add("dispellabledebuffsonly", toggleOption("Only Dispellable Debuffs", "dispellabledebuffsonly", false))
	add("healer_hot_filter", toggleOption("Automatic Healer HoT Filter", "disable_healer_hot_filter", true, "Show only important healer buffs/HoTs for your current specialization. Turn this off to show all player buffs. Custom buff filters override this."))
	add("buff_tooltip", toggleOption("Aura Tooltips", "tooltip", true))
	add("player_tooltip", toggleOption("Unit Tooltips", "player_tooltip", true))
	add("timer", toggleOption("Periodic Refresh", "timer", false))
	add("refresh_rate", {
		type = "range",
		name = "Refresh Rate",
		min = 0.01,
		max = 2,
		step = 0.01,
		get = function()
			return get("refresh_rate") or 0.05
		end,
		set = function(_, value)
			set("refresh_rate", value)
		end,
	})
	add("event", toggleOption("Unit Events", "event", true))
	add("unit_aura", toggleOption("UNIT_AURA Refresh", "disable_unit_aura", true))
	add("reset_filters", {
		type = "execute",
		name = "Reset Raid Buff/Debuff Filters",
		confirm = true,
		func = function()
			local raid = getRaidProfile()
			if not raid then
				return
			end
			raid.self_buff = {}
			raid.buffs = 5
			raid.debuffs = 5
			raid[1] = {}
			raid[2] = {}
			raid.b = nil
			raid.d = nil
			raid.disable_healer_hot_filter = nil
			updateRaidFrame()
		end,
	})
	return {
		type = "group",
		name = "Raid Frame Settings",
		order = 2,
		args = args,
	}
end

local function buildUnitFrameSettings()
	return {
		type = "group",
		name = "Unit Frame Settings",
		order = 0,
		args = {
			showUnitFrameAuras = {
				type = "toggle",
				name = "Show Buffs and Debuffs",
				desc = "Display all buffs and debuffs on QUI unit frames. Enabled by default.",
				width = "full",
				order = 0.1,
				get = function()
					local profile = QUI.db and QUI.db.profile
					return not profile or profile.showUnitFrameAuras ~= false
				end,
				set = function(_, value)
					if QUI.db and QUI.db.profile then
						QUI.db.profile.showUnitFrameAuras = value and true or false
					end
					if QUI.UnitFrame and QUI.UnitFrame.RefreshAllAuras then
						QUI.UnitFrame:RefreshAllAuras()
					end
				end,
			},
			unitFrameVertical = {
				type = "toggle",
				name = "Vertical Health Bars",
				desc = "Display unit frame health bars vertically (square health bar with the resource bar on the right) instead of horizontally (health bar grows right with the resource bar below).",
				width = "full",
				order = 0.2,
				get = function()
					local profile = QUI.db and QUI.db.profile
					return profile and profile.unitFrameVertical == true
				end,
				set = function(_, value)
					if QUI.db and QUI.db.profile then
						QUI.db.profile.unitFrameVertical = value and true or nil
					end
					if QUI.UnitFrame and QUI.UnitFrame.RefreshLayout then
						QUI.UnitFrame:RefreshLayout()
					end
				end,
			},
			unitFrameShowPercent = {
				type = "toggle",
				name = "Show Percentage Instead of Value",
				desc = "Display unit frame health and resource text as percentages instead of absolute current/maximum values.",
				width = "full",
				order = 0.3,
				get = function()
					local profile = QUI.db and QUI.db.profile
					return profile and profile.unitFrameShowPercent == true
				end,
				set = function(_, value)
					if QUI.db and QUI.db.profile then
						QUI.db.profile.unitFrameShowPercent = value and true or nil
					end
					if QUI.UnitFrame and QUI.UnitFrame.RefreshLayout then
						QUI.UnitFrame:RefreshLayout()
					end
				end,
			},
			unitFrameShowFullNumber = {
				type = "toggle",
				name = "Show Full Number",
				desc = "Display complete health and resource numbers instead of abbreviating them with k/m/b/t.",
				width = "full",
				order = 0.4,
				get = function()
					local profile = QUI.db and QUI.db.profile
					return profile and profile.unitFrameShowFullNumber == true
				end,
				set = function(_, value)
					if QUI.db and QUI.db.profile then
						QUI.db.profile.unitFrameShowFullNumber = value and true or nil
					end
					if QUI.UnitFrame and QUI.UnitFrame.RefreshLayout then
						QUI.UnitFrame:RefreshLayout()
					end
				end,
			},
			unitFrameAuraPosition = {
				type = "select",
				name = "Aura Position",
				desc = "Where unit frame buffs and debuffs are displayed relative to the frame. Default is below the frame (same side as Blizzard's default target frame auras).",
				width = "full",
				order = 0.45,
				values = {
					BOTTOM = "Below Frame (Default)",
					TOP = "Above Frame",
					LEFT = "Left of Frame",
					RIGHT = "Right of Frame",
				},
				get = function()
					local profile = QUI.db and QUI.db.profile
					return (profile and profile.unitFrameAuraPosition) or "BOTTOM"
				end,
				set = function(_, value)
					if QUI.db and QUI.db.profile then
						QUI.db.profile.unitFrameAuraPosition = value ~= "BOTTOM" and value or nil
					end
					if QUI.UnitFrame and QUI.UnitFrame.RefreshAllAuras then
						QUI.UnitFrame:RefreshAllAuras()
					end
				end,
			},
		},
	}
end

local function buildOptionsTable()
	local FC = QUI.FrameConfig
	local options = {
		type = "group",
		name = "QUI",
		args = {},
	}

	options.args.general = {
		type = "group",
		name = "General",
		order = 1,
		args = {
			moveMode = {
				type = "toggle",
				name = "Move / Unlock UI Frames",
				desc = "ElvUI-style move mode. Drag the QUI frame overlays to change their location; Ctrl+RightClick resets a single frame, or use Lock UI / Reset on the move bar.",
				order = 1,
				width = "full",
				get = function()
					return FC and FC:IsMoveMode() or false
				end,
				set = function(_, value)
					if FC then
						FC:SetMoveMode(value)
					end
				end,
			},
			resetAll = {
				type = "execute",
				name = "Reset All QUI Layout",
				desc = "Reset every QUI frame position and size to the default layout.",
				order = 2,
				confirm = true,
				func = function()
					if FC then
						FC:ResetAll()
					end
				end,
			},
			slashHelp = {
				type = "description",
				name = "Commands: /qui opens these options, /qui move toggles the frame mover, /qui lock closes the mover.",
				order = 3,
			},
			showBlizzardCastbar = {
				type = "toggle",
				name = "Show Blizzard Cast Bar",
				desc = "Show Blizzard's default player spell progress bar. Hidden by default because QUI unit frames already display their own cast bars.",
				order = 4,
				width = "full",
				get = function()
					return QUI.db and QUI.db.profile and QUI.db.profile.showBlizzardCastbar == true
				end,
				set = function(_, value)
					if QUI.db and QUI.db.profile then
						QUI.db.profile.showBlizzardCastbar = value and true or false
					end
					if QUI.UpdateBlizzardCastbar then
						QUI.UpdateBlizzardCastbar()
					end
				end,
			},
		},
	}

	local categoryGroups = {}
	local categoryOrders = {}
	for key, meta in pairs(CATEGORIES) do
		categoryOrders[key] = meta.order
		categoryGroups[key] = {
			type = "group",
			name = meta.name,
			order = meta.order,
			args = {},
		}
	end

	if FC and FC.entryList then
		for index, entry in ipairs(FC.entryList) do
			local category = entry.category
			if not CATEGORIES[category] then
				category = "other"
			end
			local group = categoryGroups[category]
			group.args[entry.id] = buildFrameGroup(entry, entry.order or index)
		end
	end

	local unitSettings = buildUnitFrameSettings()
	if unitSettings and unitSettings.args then
		for key, option in pairs(unitSettings.args) do
			categoryGroups.unitframe.args[key] = option
		end
	end
	local raidSettings = buildRaidFrameSettings()
	if raidSettings and raidSettings.args then
		for key, option in pairs(raidSettings.args) do
			categoryGroups.raidframe.args[key] = option
		end
	end

	for key, group in pairs(categoryGroups) do
		if next(group.args) then
			options.args[key] = group
		end
	end

	options.args.profile = AceDBOptions:GetOptionsTable(QUI.db)
	options.args.profile.order = 100
	options.args.profile.name = "Profiles"

	return options
end

function QUI_Options:OnInitialize()
	self.options = buildOptionsTable()
	AceConfig:RegisterOptionsTable("QUI", self.options, nil)
	self._initialized = true
	QUI.db.RegisterCallback(self, "OnProfileChanged")
	QUI.db.RegisterCallback(self, "OnProfileCopied", "OnProfileChanged")
	QUI.db.RegisterCallback(self, "OnProfileReset", "OnProfileChanged")
end

function QUI_Options:RebuildOptions()
	self.options = buildOptionsTable()
	AceConfig:RegisterOptionsTable("QUI", self.options, nil)
	local registry = LibStub("AceConfigRegistry-3.0", true)
	if registry and registry.NotifyChange then
		registry:NotifyChange("QUI")
	end
end

function QUI_Options:OpenOptions()
	AceConfigDialog:Open("QUI")
end

function QUI_Options:QUI_ChatCommand(message, input)
	input = input or ""
	input = input:gsub("^%s+", ""):gsub("%s+$", "")
	if input == "" then
		self:OpenOptions()
		return
	end
	local lower = input:lower()
	if lower == "move" or lower == "unlock" or lower == "mover" then
		if QUI.FrameConfig then
			QUI.FrameConfig:SetMoveMode(not QUI.FrameConfig:IsMoveMode())
		end
		return
	end
	if lower == "lock" then
		if QUI.FrameConfig then
			QUI.FrameConfig:SetMoveMode(false)
		end
		return
	end
	local cmd = LibStub("AceConfigCmd-3.0", true)
	if cmd then
		cmd:HandleCommand("QUI", "QUI", input)
	end
end

function QUI_Options:OnProfileChanged()
	if QUI.FrameConfig then
		QUI.FrameConfig:ApplyAll()
	end
	if QUI.UpdateBlizzardCastbar then
		QUI.UpdateBlizzardCastbar()
	end
	self:SendMessage("QUI_OnProfileChanged")
end

-- Legacy helper API retained for compatibility with older QUI modules.
function QUI_Options.set_func(info, val)
	local id = tonumber(info[2])
	local p = QUI.db.profile[id][info[1]]
	local meta = getmetatable(p)
	local name = info[3]
	if meta[name] == val then
		val = nil
	end
	rawset(p, name, val)
	coroutine.resume(QUI[info[1]][id], 0)
end

function QUI_Options.get_func(info)
	return QUI.db.profile[tonumber(info[2])][info[1]][info[3]]
end

function QUI_Options.set_func_color(info, r, g, b, a)
	local id = tonumber(info[2])
	local p = QUI.db.profile[id][info[1]]
	local n = info[3]
	local meta = getmetatable(p)
	local function mrawset(c, val)
		local nm = n .. c
		if meta[nm] == val then
			val = nil
		end
		rawset(p, nm, val)
	end
	mrawset("R", r)
	mrawset("G", g)
	mrawset("B", b)
	mrawset("A", a)
	coroutine.resume(QUI[info[1]][id], 0)
end

function QUI_Options.get_func_color(info)
	local id = tonumber(info[2])
	local p = QUI.db.profile[id][info[1]]
	local n = info[3]
	return p[n .. "R"], p[n .. "G"], p[n .. "B"], p[n .. "A"]
end

function QUI_Options.GenerateB(key, name, b)
	local gm = {}
	for k, v in pairs(QUI[key]) do
		gm[tostring(k)] = {
			name = GetSpellInfo(k),
			type = "group",
			args = b,
		}
	end
	QUI_Options.options.args[key] = {
		type = "group",
		name = name,
		args = gm,
	}
end
