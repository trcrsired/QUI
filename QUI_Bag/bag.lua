local QUI = LibStub("AceAddon-3.0"):GetAddon("QUI")

-- Modern system bar (12.2 mainline and WoW Forever/Camelot): the bag and
-- keyring buttons live inside Blizzard's BagsBar and are laid out/anchored by
-- MainMenuBarBagManager and BagsBar:Layout. QUI_Microbar skins them in place;
-- reparenting or hiding their icons here breaks their BagsBar positioning.
local modern_bags = (BagsBar and MainMenuBarBagManager) and true or false

if not modern_bags then
	local function on_enter()
		MainMenuBarBackpackButton.icon:SetAlpha(1)
		MainMenuBarBackpackButton.Count:SetAlpha(1)
		for i=0,3 do
			local slot = _G["CharacterBag"..i.."Slot"]
			slot.icon:SetAlpha(1)
			slot.IconBorder:SetAlpha(1)
		end
	end

	local function on_leave()
		MainMenuBarBackpackButton.icon:SetAlpha(0)
		MainMenuBarBackpackButton.Count:SetAlpha(0)
		for i=0,3 do
			local slot = _G["CharacterBag"..i.."Slot"]
			slot.icon:SetAlpha(0)
			slot.IconBorder:SetAlpha(0)
		end
	end

	local function skinbutton(button)
		QUI.TextureIcons(button)
		button:SetParent(UIParent)
		button:HookScript("OnEnter",on_enter)
		button:HookScript("OnLeave",on_leave)
	end

	if WOW_PROJECT_ID ~= WOW_PROJECT_MAINLINE and WOW_PROJECT_ID ~= WOW_PROJECT_CAMELOT then
		MainMenuBarBackpackButton:ClearAllPoints()
		MainMenuBarBackpackButton:SetPoint("BOTTOMRIGHT",UIParent,"BOTTOMRIGHT",0,0)
	end

	skinbutton(MainMenuBarBackpackButton)

	for i=0,3 do
		skinbutton(_G["CharacterBag"..i.."Slot"])
	end

	on_leave()
end

local function set_bag_background(texture)
	if texture == nil then
		return
	end
	texture:SetVertexColor(0,0,0,0.4)
end

local function skinbag(name)
	local bagframe = _G[name]
	if bagframe == nil then
		return
	end
	if bagframe.NineSlice then
		bagframe.NineSlice:SetAlpha(0)
	end
	set_bag_background(_G[name.."BackgroundTop"])
	set_bag_background(_G[name.."BackgroundMiddle1"])
	set_bag_background(_G[name.."BackgroundMiddle2"])
	set_bag_background(_G[name.."BackgroundBottom"])
end

for i=1,13 do
	skinbag("ContainerFrame"..i)
	for j=1,100 do
		QUI.TextureIcons(_G["ContainerFrame"..i.."Item"..j])
	end
end

local function skin_auto_sort_button(button)
	if button == nil then
		return
	end
	button:GetNormalTexture():SetTexCoord(0.2,0.8,0.2,0.8)
	button:GetHighlightTexture():SetTexCoord(0.2,0.8,0.2,0.8)
	button:GetPushedTexture():SetTexCoord(0.2,0.8,0.2,0.8)
end

skin_auto_sort_button(BagItemAutoSortButton)
skin_auto_sort_button(BankItemAutoSortButton)


local selljunkbutton=CreateFrame("Button",nil,ContainerFrame1)
QUI.selljunkbutton = selljunkbutton
selljunkbutton:SetSize(20,20)
selljunkbutton:SetNormalAtlas("bags-junkcoin")
local BagItemSearchBox = BagItemSearchBox
if BagItemSearchBox == nil then
	selljunkbutton:SetPoint("TOPLEFT",ContainerFrame1,"TOP",0,-25)
else
	selljunkbutton:SetPoint("RIGHT",BagItemSearchBox,"LEFT",-4,-5)
end

selljunkbutton:SetScript("OnClick",function()
	if MerchantFrame and MerchantFrame.IsShown and not MerchantFrame:IsShown() then
		return
	end
	if C_MerchantFrame and type(C_MerchantFrame.SellAllJunkItems) == "function" then
		C_MerchantFrame.SellAllJunkItems()
		return
	end
	local merchant_open = false
	if type(GetMerchantItemInfo) == "function" then
		local ok, info = pcall(GetMerchantItemInfo, 1)
		merchant_open = ok and info ~= nil
	elseif C_MerchantFrame and type(C_MerchantFrame.GetItemInfo) == "function" then
		local ok, info = pcall(C_MerchantFrame.GetItemInfo, 1)
		merchant_open = ok and info ~= nil
	else
		merchant_open = MerchantFrame and MerchantFrame.IsShown and MerchantFrame:IsShown()
	end
	if not merchant_open then
		return
	end
	local bag_slots = NUM_BAG_SLOTS
	if bag_slots == nil then
		bag_slots = Enum.BagIndex.ReagentBag or 4
	end
	local le_item_quality_poor = Enum.ItemQuality.Poor
	local modern_get_info = C_Container and C_Container.GetContainerItemInfo
	local modern_num_slots = C_Container and C_Container.GetContainerNumSlots
	local modern_use_item = C_Container and C_Container.UseContainerItem
	if modern_get_info and modern_num_slots and modern_use_item then
		for i = 0, bag_slots do
			for j = 1, modern_num_slots(i) do
				local info = modern_get_info(i, j)
				if info and info.quality == le_item_quality_poor and not info.hasNoValue then
					modern_use_item(i, j)
				end
			end
		end
	else
		local old_get_info = GetContainerItemInfo
		local old_num_slots = GetContainerNumSlots
		local old_use_item = UseContainerItem
		if old_get_info and old_num_slots and old_use_item then
			for i = 0, bag_slots do
				for j = 1, old_num_slots(i) do
					local _, _, _, quality, _, _, _, _, noValue = old_get_info(i, j)
					if quality == le_item_quality_poor and not noValue then
						old_use_item(i, j)
					end
				end
			end
		end
	end
end)
selljunkbutton:SetScript("OnEnter",function(self)
	GameTooltip:SetOwner(self,"ANCHOR_TOPRIGHT")
	GameTooltip:AddLine(BAG_FILTER_JUNK)
	GameTooltip:Show()
end)
selljunkbutton:SetScript("OnLeave",function()
	GameTooltip:Hide()
end)
selljunkbutton:Show()

local function skin_item_search_box(box)
	if box == nil then
		return
	end
	box.Left:Hide()
	box.Middle:Hide()
	box.Right:Hide()
end

QUI.KillFrameNineSlice(BankFrame)

skin_item_search_box(BagItemSearchBox)
skin_item_search_box(BankItemSearchBox)
QUI.KillFrameBackgroundBySearch(BankSlotsFrame)
QUI.KillFrameBackgroundBySearch(BankFrame,"Interface\\BankFrame\\Bank-Background")

QUI.KillFrameLMRBorder(BankFrameTab1)
QUI.KillFrameLMRBorder(BankFrameTab2)

QUI.KillFrameBorderInset(BankFrameMoneyFrame)


local BankSlotsFrame = BankSlotsFrame
if BankSlotsFrame then
	for i=1,7 do
		QUI.TextureIcons(BankSlotsFrame["Bag"..i])
	end
	if NUM_BANKGENERIC_SLOTS then
		for i=1,NUM_BANKGENERIC_SLOTS do
			QUI.TextureIcons(BankSlotsFrame["Item"..i])
		end
	end
end

if ReagentBankFrame then
QUI:SecureHookScript(ReagentBankFrame,"OnShow",function()
	for i=1,98 do
		QUI.TextureIcons(ReagentBankFrame["Item"..i])
	end
	QUI:Unhook(ReagentBankFrame,"OnShow")
end)

local DespositButton = ReagentBankFrame.DespositButton

if DespositButton then
ReagentBankFrame.DespositButton.Left:SetAlpha(0)
ReagentBankFrame.DespositButton.Right:SetAlpha(0)
ReagentBankFrame.DespositButton.Middle:SetVertexColor(0,0,0,1)
ReagentBankFrame.DespositButton:SetHighlightTexture("")
end
end
