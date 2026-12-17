local _, ns = ...
local L = ns.L

-- An icon for each kind of ammo in your bags your weapon shoots (asked 12 Dec 2026, two at first;
-- 16 Dec: all of them, a third kind was left out): a click equips that one, and the one you have on
-- gets a gold frame outside. The inner frame has the ammo's quality colour (16 Dec: to tell green
-- from purple). The icons are the game's secure buttons themselves (using ammo
-- from the bags equips it), so a click works in a fight too; but the game doesn't let addons show,
-- hide or change them then, so which two they are is settled out of combat
local AMMO_SLOT = INVSLOT_AMMO or 0
local PROJECTILE_CLASS = Enum.ItemClass and Enum.ItemClass.Projectile or 6
local SIZE, GAP, MAX = 36, 8, 10
local EQUIPPED = { 1, 0.82, 0 }

local GetItemInfoInstant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
local GetItemIconByID = C_Item and C_Item.GetItemIconByID or GetItemIcon

local db
local buttons = {}
local fighting = false

local group = CreateFrame("Frame", "HunterGodAmmoPick", UIParent)
group:SetSize(SIZE, SIZE)
group:Hide()

-- The colour of its quality (white, green, blue, purple...)
local function QualityColor(id)
	local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
	-- Forever has no global GetItemInfo (17 Dec 2026: "attempt to call a nil value")
	local info = C_Item and C_Item.GetItemInfo or GetItemInfo
	if q == nil and info then q = select(3, info(id)) end
	if type(q) ~= "number" or ns.IsSecret(q) then return 1, 1, 1 end
	local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
	if c then return c.r, c.g, c.b end
	if C_Item and C_Item.GetItemQualityColor then
		local r, g, b = C_Item.GetItemQualityColor(q)
		if r then return r, g, b end
	end
	return 1, 1, 1
end

local function Paint(b, on)
	b.frame:SetColorTexture(QualityColor(b.itemID))
	b.on:SetColorTexture(EQUIPPED[1], EQUIPPED[2], EQUIPPED[3], 1)
	b.on:SetShown(b.itemID == on)
end

local function Count(id)
	local get = C_Item and C_Item.GetItemCount or GetItemCount
	local n = get and get(id) or 0
	return type(n) == "number" and not ns.IsSecret(n) and n or 0
end

-- The kinds of ammo in your bags your weapon shoots (any ammo without a ranged weapon), the one
-- you have on first, then the most
local function Kinds()
	local needs = ns.WeaponAmmo and ns.WeaponAmmo()
	local on = GetInventoryItemID("player", AMMO_SLOT)
	local seen, list = {}, {}
	local function Add(id)
		if not id or ns.IsSecret(id) or seen[id] then return end
		local classID, subclassID = select(6, GetItemInfoInstant(id))
		if classID ~= PROJECTILE_CLASS or (needs and subclassID ~= needs) then return end
		seen[id] = true
		list[#list + 1] = { id = id, count = Count(id) }
	end
	Add(on)
	if C_Container and C_Container.GetContainerNumSlots then
		for bag = 0, NUM_BAG_SLOTS or 4 do
			for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
				local info = C_Container.GetContainerItemInfo(bag, slot)
				Add(type(info) == "table" and info.itemID or nil)
			end
		end
	end
	table.sort(list, function(a, b)
		if (a.id == on) ~= (b.id == on) then return a.id == on end
		if a.count ~= b.count then return a.count > b.count end
		return a.id < b.id
	end)
	return list, on
end

local function Button_OnEnter(self)
	if not self.itemID then return end
	GameTooltip:SetOwner(self, "ANCHOR_TOP")
	GameTooltip:SetItemByID(self.itemID)
	GameTooltip:AddLine(self.itemID == GetInventoryItemID("player", AMMO_SLOT) and L.AMMO_PICK_ON or L.AMMO_PICK_CLICK, 0.4, 0.7, 1)
	GameTooltip:Show()
end

local function Button(i)
	if buttons[i] then return buttons[i] end
	local b = CreateFrame("Button", "HunterGodAmmoPick" .. i, group, "SecureActionButtonTemplate")
	b:SetSize(SIZE, SIZE)
	b:SetPoint("LEFT", (i - 1) * (SIZE + GAP), 0)
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetAttribute("type1", "item")
	b.on = b:CreateTexture(nil, "BACKGROUND", nil, -2)
	b.on:SetPoint("TOPLEFT", -5, 5)
	b.on:SetPoint("BOTTOMRIGHT", 5, -5)
	b.on:Hide()
	b.frame = b:CreateTexture(nil, "BACKGROUND", nil, -1)
	b.frame:SetPoint("TOPLEFT", -2, 2)
	b.frame:SetPoint("BOTTOMRIGHT", 2, -2)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints()
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	b.count:SetPoint("TOP", b, "BOTTOM", 0, -3)
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	b:SetScript("OnEnter", Button_OnEnter)
	b:SetScript("OnLeave", GameTooltip_Hide)
	buttons[i] = b
	return b
end

local function Locked()
	return fighting or InCombatLockdown()
end

function ns.UpdateAmmoPick()
	local on = GetInventoryItemID("player", AMMO_SLOT)
	-- In a fight: only the counts and the gold frame change
	if Locked() then
		for _, b in ipairs(buttons) do
			if b.itemID then
				b.count:SetText(Count(b.itemID))
				Paint(b, on)
			end
		end
		return
	end
	local list = {}
	if db and db.pick and ns.IsHunter() then list = Kinds() end
	local n = min(#list, MAX)
	for i = 1, n do
		local b, kind = Button(i), list[i]
		b.itemID = kind.id
		b:SetAttribute("item1", "item:" .. kind.id)
		b.icon:SetTexture(GetItemIconByID(kind.id) or "Interface\\Icons\\INV_Ammo_Arrow_02")
		b.count:SetText(kind.count)
		Paint(b, on)
		b:Show()
	end
	for i = n + 1, #buttons do
		buttons[i].itemID = nil
		buttons[i]:Hide()
	end
	group:SetSize(max(n * (SIZE + GAP) - GAP, SIZE), SIZE)
	group:SetShown(n > 0 or ns.unlocked and db and db.pick or false)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_LOGIN" then
		db = ns.db.lowAmmo
		ns.Movable(group, "ammoPick", { "CENTER", "CENTER", -160, -120 }, L.AMMO_PICK)
		table.insert(ns.refreshers, ns.UpdateAmmoPick)
		self:RegisterEvent("BAG_UPDATE_DELAYED")
		self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
		self:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
		self:RegisterEvent("PLAYER_REGEN_DISABLED")
		self:RegisterEvent("PLAYER_REGEN_ENABLED")
		self:RegisterEvent("PLAYER_ENTERING_WORLD")
		-- Right after a reload the bags may not be read yet: again a moment later
		C_Timer.After(2, ns.UpdateAmmoPick)
	elseif event == "PLAYER_REGEN_DISABLED" then
		fighting = true
		return
	elseif event == "PLAYER_REGEN_ENABLED" then
		fighting = false
	end
	ns.UpdateAmmoPick()
end)
