local QUI = LibStub("AceAddon-3.0"):GetAddon("QUI")
local UnitFrame = QUI:NewModule("UnitFrame","AceEvent-3.0")
local issecret = issecretvalue or function() return false end
local floor = math.floor
local max = math.max
local FrameConfig = QUI.FrameConfig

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

for _, name in ipairs({ "PlayerFrame", "TargetFrame", "PartyFrame" }) do
	hide_blizzard_unitframe(_G[name])
end

-- If Blizzard_UnitFrame loads/changes after this addon, hide discovered
-- frames on ADDON_LOADED as well.
local unitFrameHiderEvent = CreateFrame("Frame")
unitFrameHiderEvent:RegisterEvent("ADDON_LOADED")
unitFrameHiderEvent:SetScript("OnEvent", function(self, event, addon)
	if addon == "Blizzard_UnitFrame" or addon == "Blizzard_CompactUnitFrameProfiles" then
		for _, name in ipairs({ "PlayerFrame", "TargetFrame", "PartyFrame" }) do
			hide_blizzard_unitframe(_G[name])
		end
	end
end)

local function cofunc(unit,left,...)
	local realframe = CreateFrame("Frame",nil,UIParent)
	local frame = CreateFrame("Frame",nil,realframe)
	frame:Hide()
	local secureunitbutton = CreateFrame("Button", nil, realframe, "SecureUnitButtonTemplate")
	secureunitbutton:SetAttribute("unit", unit)
	secureunitbutton:SetAttribute("type1","target")
	secureunitbutton:SetAttribute("type2","togglemenu")
	secureunitbutton:RegisterForClicks("AnyDown")
	secureunitbutton.unit = unit
	frame:SetAllPoints(realframe)
	secureunitbutton:SetAllPoints(realframe)
	local current = coroutine.running()
	local function resume(tag,event,u,...)
		if UnitIsUnit(u,unit) then
			coroutine.resume(current,tag,event,u,...)
		end
	end
	realframe:SetSize(90,200)
	if left then
		realframe:SetPoint("BOTTOMLEFT",UIParent,"BOTTOM",-420,140)
	else
		realframe:SetPoint("BOTTOMLEFT",UIParent,"BOTTOM",420,140)
	end
--	frame:SetPoint(400,400)
	local statusbar = CreateFrame("StatusBar",nil,frame)
	statusbar:SetFrameStrata("BACKGROUND")
	statusbar:SetWidth(80)
	statusbar:SetPoint("BOTTOMLEFT",frame,"BOTTOMLEFT",0,0)
	statusbar:SetPoint("TOPLEFT",frame,"TOPLEFT",0,0)
	statusbar:SetOrientation("VERTICAL")
	statusbar:SetStatusBarTexture([[Interface\BUTTONS\WHITE8X8]])
	statusbar:SetStatusBarColor(0,1,0)
	local playermodel = CreateFrame("PlayerModel",nil,statusbar)
	playermodel:SetAllPoints(statusbar)
	playermodel:SetFacing(0.5)
	playermodel:SetCamDistanceScale(0.6)
	playermodel:SetPosition(0,0,-.19)
	playermodel:SetFrameStrata("LOW")
	local resourcebar = CreateFrame("StatusBar",nil,frame)
	resourcebar:SetFrameLevel(frame:GetFrameLevel())
	resourcebar:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",0,0)
	resourcebar:SetPoint("TOPRIGHT",frame,"TOPRIGHT",0,0)
	resourcebar:SetPoint("BOTTOMLEFT",statusbar,"BOTTOMRIGHT",0,0)
	resourcebar:SetPoint("TOPLEFT",statusbar,"TOPRIGHT",0,0)
	resourcebar:SetOrientation("VERTICAL")
	resourcebar:SetStatusBarTexture([[Interface\BUTTONS\WHITE8X8]])
	local castbar = CreateFrame("StatusBar",nil,frame)
	castbar:SetFrameLevel(frame:GetFrameLevel())
	castbar:SetPoint("TOPLEFT",frame,"BOTTOMLEFT",0,0)
	castbar:SetPoint("TOPRIGHT",frame,"BOTTOMRIGHT",0,0)
	castbar:SetHeight(15)
	castbar:SetStatusBarTexture([[Interface\BUTTONS\WHITE8X8]])
	castbar:SetStatusBarColor(0,1,1,1)
--	castbar:SetMinMaxValues(0,100)
--	castbar:SetValue(100)	
	secureunitbutton:SetScript("OnEnter",UnitFrame_OnEnter)
	secureunitbutton:SetScript("OnLeave",UnitFrame_OnLeave)
	
	local healthtext = statusbar:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
	healthtext:SetPoint("BOTTOM",statusbar,"TOP",0,0)
	healthtext:SetFont([[FONTS\FRIZQT__.ttf]],12)
	local healthtext_damaged = statusbar:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
	healthtext_damaged:SetPoint("BOTTOM",statusbar,"TOP",0,0)
	healthtext_damaged:SetFont([[FONTS\FRIZQT__.ttf]],12)
	
	local resourcetext = resourcebar:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
	resourcetext:SetPoint("CENTER",resourcebar,"CENTER",0,0)
	resourcetext:SetFont([[FONTS\FRIZQT__.ttf]],12)

	local font = frame:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
	font:SetPoint("BOTTOM",statusbar,"BOTTOM",0,-27)
	font:SetFont([[FONTS\FRIZQT__.ttf]],12)
	local castbar_text = castbar:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
	castbar_text:SetPoint("CENTER",castbar,"CENTER",0,0)
	castbar_text:SetFont([[FONTS\FRIZQT__.ttf]],12)
	if FrameConfig then
		FrameConfig:Register({
			id = left and "unitframe_player" or "unitframe_target",
			label = left and "Player Frame" or "Target Frame",
			category = "unitframe",
			order = left and 1 or 2,
			defaults = {
				anchor = "BOTTOM",
				x = left and -420 or 420,
				y = 140,
				width = 90,
				height = 200,
				scale = 1,
			},
			fields = {
				{ key = "width", name = "Width", type = "range", min = 30, max = 400, step = 1, bigStep = 5 },
				{ key = "height", name = "Height", type = "range", min = 40, max = 600, step = 1, bigStep = 10 },
				{ key = "scale", name = "Scale", type = "range", min = 0.4, max = 2.0, step = 0.05, bigStep = 0.1 },
			},
			getFrame = function() return realframe end,
			apply = function(cfg)
				local width = max(30, tonumber(cfg.width) or 90)
				local height = max(40, tonumber(cfg.height) or 200)
				realframe:ClearAllPoints()
				realframe:SetPoint(cfg.anchor or "BOTTOM", UIParent, cfg.anchor or "BOTTOM", floor((cfg.x or 0) + 0.5), floor((cfg.y or 0) + 0.5))
				realframe:SetSize(width, height)
				realframe:SetScale(tonumber(cfg.scale) or 1)
				statusbar:SetWidth(max(8, width * 80 / 90))
			end,
		})
	end
	do
		local tbls = {{"UNIT_HEALTH","UNIT_MAXHEALTH","UNIT_HEAL_PREDICTION","UNIT_COMBAT"},
		{"UNIT_POWER_UPDATE","UNIT_MAXPOWER","UNIT_POWER_FREQUENT"},
		{"UNIT_MODEL_CHANGED"},
		{"UNIT_SPELLCAST_INTERRUPTED","UNIT_SPELLCAST_DELAYED","UNIT_SPELLCAST_CHANNEL_START","UNIT_SPELLCAST_CHANNEL_UPDATE",
		"UNIT_SPELLCAST_CHANNEL_STOP","UNIT_SPELLCAST_START","UNIT_SPELLCAST_STOP","UNIT_SPELLCAST_FAILED","UNIT_SPELLCAST_INTERRUPTIBLE","UNIT_SPELLCAST_NOT_INTERRUPTIBLE"}}
		if WOW_PROJECT_ID ~= WOW_PROJECT_MAINLINE then
			local tbs4 = tbls[4]
			tbs4[#tbs4] = nil
			tbs4[#tbs4] = nil
		end
		for j = 1, #tbls do
			local tbl = tbls[j]
			for i = 1, #tbl do
				UnitFrame.RegisterEvent(frame,tbl[i],resume,j)
			end
		end
		local function nounit(...)
			coroutine.resume(current,...)
		end
		if left then
			UnitFrame.RegisterEvent(frame,"PLAYER_REGEN_DISABLED",nounit,1)
			UnitFrame.RegisterEvent(frame,"PLAYER_REGEN_ENABLED",nounit,1)
		else
			UnitFrame.RegisterEvent(frame,"PLAYER_TARGET_CHANGED",nounit,3)
		end
		UnitFrame.RegisterEvent(frame,"LOADING_SCREEN_DISABLED",nounit,3)
	end
	local function resume4()
		coroutine.resume(current,4)
	end
	local ticker
	local class_colors = CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
	local tag,event,arg1,arg2,arg3,arg4,arg5 = 0,nil,unit
	local lastguid
	-- 12.2 returns UnitHealth/UnitHealthPercent as secret Quantity values even
	-- for the player. Use Lua curves so widget setters can consume the secret
	-- values without tainted comparisons/arithmetic.
	local full_health_curve, damaged_health_curve, health_percent_curve
	if C_CurveUtil and C_CurveUtil.CreateCurve and UnitHealthPercent then
		full_health_curve = C_CurveUtil.CreateCurve()
		full_health_curve:SetType(Enum.LuaCurveType.Step)
		full_health_curve:AddPoint(0, 0)
		full_health_curve:AddPoint(1, 1)

		damaged_health_curve = C_CurveUtil.CreateCurve()
		damaged_health_curve:SetType(Enum.LuaCurveType.Step)
		damaged_health_curve:AddPoint(0, 1)
		damaged_health_curve:AddPoint(1, 0)

		health_percent_curve = CurveConstants and CurveConstants.ScaleTo100
		if not health_percent_curve then
			health_percent_curve = C_CurveUtil.CreateCurve()
			health_percent_curve:SetType(Enum.LuaCurveType.Linear)
			health_percent_curve:AddPoint(0, 0)
			health_percent_curve:AddPoint(1, 100)
		end
	end
	local resource_pool = CreateFramePool("StatusBar",frame)
	local UnitPowerMax = UnitPowerMax
	local UnitPower = UnitPower
	while true do
		repeat
		local guid = UnitGUID(unit)
		if issecret(guid) then
			guid = nil
		end
		if guid == nil and not UnitExists(unit) then
			frame:Hide()
			lastguid = nil
			break
		end
		frame:Show()
		if (tag < 2 or tag == 3) or guid~=lastguid then
			playermodel:SetUnit(unit)
			playermodel:SetAnimation(0)
		end
		lastguid = guid
		if tag < 2 or tag == 3 then
			local name,server = UnitName(unit)
			if issecret(name) or issecret(server) then
				font:SetText("")
			elseif server then
				font:SetText(name.."-"..server)
			else
				font:SetText(name or "")
			end
			if UnitAffectingCombat(unit) then
				font:SetTextColor(1,0,0,1)
			else
				font:SetTextColor(1,1,1,1)
			end
			local healthmax = UnitHealthMax(unit)
			local health = UnitHealth(unit)
			if full_health_curve and UnitHealthPercent then
				local full_alpha = UnitHealthPercent(unit, true, full_health_curve) or 1
				local damaged_alpha = UnitHealthPercent(unit, true, damaged_health_curve) or 1
				local health_percent = UnitHealthPercent(unit, true, health_percent_curve) or 0

				playermodel:Show()
				playermodel:SetAlpha(full_alpha)
				healthtext:SetAlpha(full_alpha)
				healthtext_damaged:SetAlpha(damaged_alpha)

				local _,class = UnitClass(unit)
				local cr, cg, cb = 0, 0, 0
				if class and not issecret(class) then
					local color = class_colors[class]
					if color then
						cr, cg, cb = color.r, color.g, color.b
					end
				end
				statusbar:SetStatusBarColor(cr, cg, cb, damaged_alpha)
				statusbar:SetMinMaxValues(0, healthmax)
				statusbar:SetValue(health)
				healthtext:SetFormattedText("%d", healthmax)
				healthtext_damaged:SetFormattedText("%d\n%d\n|cff8080cc%.0f|r", health, healthmax, health_percent)
			else
				local health_secret = issecret(healthmax) or issecret(health)
				if not health_secret and healthmax==health then
					playermodel:Show()
					statusbar:SetStatusBarColor(0,0,0,0)
					healthtext:SetText(healthmax)
				else
					playermodel:Hide()
					if health_secret then
						healthtext:SetText("")
					else
						healthtext:SetFormattedText("%d\n%d\n|cff8080cc%.0f|r",health,healthmax,100*health/healthmax)
					end
					local _,class = UnitClass(unit)
					if class and not issecret(class) then
						local color = class_colors[class]
						if color then
							statusbar:SetStatusBarColor(color.r,color.g,color.b,1)
						else
							statusbar:SetStatusBarColor(0,0,0,1)
						end
					else
						statusbar:SetStatusBarColor(0,0,0,1)
					end
				end
				if health_secret then
					pcall(statusbar.SetMinMaxValues, statusbar, 0, healthmax)
					pcall(statusbar.SetValue, statusbar, health)
				else
					statusbar:SetMinMaxValues(0,healthmax)
					statusbar:SetValue(health)
				end
			end
		end
		if tag ~= 1 and tag ~= 4 then
			local powerType = UnitPowerType(unit)
			if powerType == nil then
				break
			end
			local powercolor = PowerBarColor[powerType]
			resourcebar:SetStatusBarColor(powercolor.r,powercolor.g,powercolor.b,powercolor.a)
			local pmx = UnitPowerMax(unit)
			local pw = UnitPower(unit)
			local power_secret = issecret(pmx) or issecret(pw)
			if power_secret then
				pcall(resourcebar.SetMinMaxValues, resourcebar, 0, pmx)
				pcall(resourcebar.SetValue, resourcebar, pw)
				resourcetext:SetText("")
			else
				resourcebar:SetMinMaxValues(0,pmx)
				resourcebar:SetValue(pw)
				if pmx == pw then
					resourcetext:Hide()
				else
					resourcetext:SetFormattedText("%.1f",100*pw/pmx)
					resourcetext:Show()
				end
			end
			resource_pool:ReleaseAll()
			local last = resourcebar
			for i=max(powerType+1,4),18 do
				local resource_max = UnitPowerMax(unit,i)
				if not issecret(resource_max) and resource_max~=0 then
					local newsb = resource_pool:Acquire()
					newsb:SetPoint("TOPLEFT",last,"TOPRIGHT",0,0)
					newsb:SetPoint("BOTTOMLEFT",last,"BOTTOMRIGHT",0,0)
					newsb:SetStatusBarTexture([[Interface\BUTTONS\WHITE8X8]])
					local powercolor = PowerBarColor[i]
					if powercolor then
						newsb:SetStatusBarColor(powercolor.r,powercolor.g,powercolor.b,powercolor.a)
					else
						newsb:SetStatusBarColor(1,0,1,1)
					end
					newsb:SetFrameLevel(frame:GetFrameLevel())
					newsb:SetOrientation("VERTICAL")
					newsb:SetMinMaxValues(0,resource_max)
					local resource_power = UnitPower(unit,i)
					if issecret(resource_power) then
						pcall(newsb.SetValue, newsb, resource_power)
					else
						newsb:SetValue(resource_power)
					end
					newsb:SetWidth(10)
					newsb:Show()
					last = newsb
				end
			end
		end
		if tag ~= 1 and tag ~= 2 then
			local spell, displayName, icon, startTime, endTime, isTradeSkill, castID, interrupt = UnitCastingInfo(unit)
			if spell == nil then
				spell, displayName, icon, startTime, endTime, isTradeSkill, castID, interrupt = UnitChannelInfo(unit)
			end
			local cast_secret = issecret(startTime) or issecret(endTime) or issecret(spell) or issecret(displayName)
			if cast_secret then
				castbar:Hide()
				if ticker then
					ticker:Cancel()
					ticker=nil
				end
			elseif startTime then
				castbar:SetMinMaxValues(startTime,endTime)
				local gtime = GetTime()*1000
				castbar:SetValue(gtime)
				castbar_text:SetFormattedText("|c0000ff00%s|r %.1f",spell,(endTime-gtime)/1000)
				castbar:Show()
				if ticker == nil then
					ticker = C_Timer.NewTicker(0.01,resume4)
				end
			else
				castbar:Hide()
				if ticker then
					ticker:Cancel()
					ticker=nil
				end
			end
		end
		until true
		tag,event,arg1,arg2,arg3,arg4,arg5 = coroutine.yield()
	end
end

function UnitFrame:OnInitialize()
	coroutine.wrap(cofunc)("player",true)
	coroutine.wrap(cofunc)("target",false)
end
