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
