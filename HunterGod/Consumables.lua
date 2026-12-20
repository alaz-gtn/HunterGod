local _, ns = ...
local L = ns.L

-- Raid consumables (asked 12 Dec 2026: "to know what I still have to drink"): one bar each, with
-- the time left on the ones you have on and red on the ones missing. A click on a missing one uses
-- it from your bags, out of combat (the game locks addon buttons in a fight); the oil goes on the
-- main hand. In a raid, or anywhere if you want. The game hides auras in combat in Forever: then
-- the times run on from the last look.
-- The user's list: what each item puts on you is read from the item itself (its Use: spell), with
-- the buff's number where we know it. Forever's own items (ids from its alchemy and cooking data)
local SLOTS = {
	{ key = "flask", items = { 274274 }, last = 7200 }, -- Flask of Natural Aggression
	{ key = "ferocity", items = { 250350 }, last = 3600 }, -- Elixir of Ferocity
	{ key = "mongoose", items = { 13452 }, buffs = { 17538 }, last = 1800 }, -- Elixir of the Mongoose
	{ key = "mageblood", items = { 250341 }, last = 3600 }, -- Greater Mageblood Elixir
	{ key = "oil", items = { 20747 }, weapon = true, last = 1800 }, -- Lesser Mana Oil, on the main hand
	{ key = "food", items = { 250072 }, fed = true, last = 900 }, -- Swiftstrike Steak: Well Fed
}
ns.CONSUMABLE_SLOTS = SLOTS
local WELL_FED = 19705 -- every Well Fed is called this
local MAIN_HAND = INVSLOT_MAINHAND or 16
-- MageGod's look (asked so on 13 Dec 2026): a stack of dark bars, all as long as the longest, each
-- with a stripe on its left, the icon in a thin frame and the text in narrow letters; the hunter's
-- green where the mage has blue. What's on in light green with its time, running out in amber,
-- missing in red with how many you carry, none in grey
local WIDTH, HEIGHT, GAP = 150, 22, 2
local SOON = 300 -- under this many seconds left: amber
local HUNTER = { 0.67, 0.83, 0.45 }
local NAME = { 0.88, 0.95, 0.8 }
local HAVE, SHORT, MISSING, NONE = { 0.67, 0.83, 0.45 }, { 1, 0.72, 0.2 }, { 1, 0.35, 0.3 }, { 0.5, 0.5, 0.5 }

local db
local byName = {} -- buff name -> slot key
local byID = {} -- buff id -> slot key
local fedWords = { "well fed" }
local state = {} -- by key: { ends = GetTime() when it runs out, or false; lasts = seconds }
local rows = {}
local fighting = false

local panel = CreateFrame("Frame", "HunterGodConsumables", UIParent)
panel:SetSize(WIDTH, HEIGHT)
panel:Hide()

local function Clean(value)
	if value == nil or ns.IsSecret(value) then return nil end
	return value
end

-- What each item puts on you: its Use: spell, by name and number. Items the game hasn't loaded yet
-- are asked for, and read again when they come
local function Learn()
	wipe(byName)
	wipe(byID)
	for _, s in ipairs(SLOTS) do
		for _, id in ipairs(s.buffs or {}) do
			byID[id] = s.key
			local name = Clean(C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id))
			if type(name) == "string" then byName[name] = s.key end
		end
		if not s.fed and not s.weapon then
			for _, item in ipairs(s.items) do
				local getSpell = C_Item and C_Item.GetItemSpell or GetItemSpell
				local name, spellID = nil, nil
				if getSpell then name, spellID = getSpell(item) end
				name, spellID = Clean(name), Clean(spellID)
				if type(name) == "string" then byName[name] = s.key end
				if type(spellID) == "number" then byID[spellID] = s.key end
				if not name and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(item) end
			end
		end
	end
	fedWords = { "well fed", strlower(L.WELL_FED or "well fed") }
	local fed = Clean(C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(WELL_FED))
	if type(fed) == "string" then fedWords[#fedWords + 1] = strlower(fed) end
end

local function IsFed(name)
	local low = strlower(name)
	for _, word in ipairs(fedWords) do
		if low == word then return true end
	end
	return false
end

local function AurasHidden()
	return C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret()
end

-- The oil: whatever temporary enchant the main hand has (a hunter only puts oil there).
-- False when the game hides it
local function ScanWeapon(found)
	if not GetWeaponEnchantInfo then return false end
	local has, expires = GetWeaponEnchantInfo()
	if ns.IsSecret(has) or ns.IsSecret(expires) then return false end
	if has and type(expires) == "number" then
		found.oil = { ends = GetTime() + expires / 1000 }
	end
	return true
end

-- Your buffs, when the game lets us read them; otherwise what we saw last keeps counting down
local function Scan()
	local found = {}
	local weaponRead = ScanWeapon(found)
	local aurasRead = not AurasHidden() and C_UnitAuras and C_UnitAuras.GetAuraDataByIndex and true or false
	if aurasRead then
		for i = 1, 40 do
			local aura = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
			if not aura then break end
			if ns.IsSecret(aura) or ns.IsSecret(aura.name) or ns.IsSecret(aura.expirationTime) then
				aurasRead = false
				break
			end
			local id = Clean(aura.spellId)
			local key = (id and byID[id]) or byName[aura.name]
				or (type(aura.name) == "string" and IsFed(aura.name) and "food")
			if key and not found[key] then
				local expires, duration = aura.expirationTime, Clean(aura.duration)
				found[key] = {
					ends = type(expires) == "number" and expires > 0 and expires or math.huge,
					lasts = type(duration) == "number" and duration > 0 and duration or nil,
				}
			end
		end
	end
	for _, s in ipairs(SLOTS) do
		if (s.weapon and weaponRead) or (not s.weapon and aurasRead) then
			local f = found[s.key]
			state[s.key] = { ends = f and f.ends or false, lasts = f and f.lasts or s.last }
		end
	end
end

local function Count(id)
	local get = C_Item and C_Item.GetItemCount or GetItemCount
	local n = get and get(id) or 0
	return type(n) == "number" and not ns.IsSecret(n) and n or 0
end

-- The one a click would use: the first of the slot's items in your bags, and how many of it
local function InBags(s)
	for _, id in ipairs(s.items) do
		local n = Count(id)
		if n > 0 then return id, n end
	end
end

local function ItemIcon(id)
	local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
	if not icon and GetItemIcon then icon = GetItemIcon(id) end
	return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

function ns.ConsumableIcon(s)
	return ItemIcon(s.items[1])
end

-- The item's own name once the game has it; ours until then
local function SlotName(s)
	local name = Clean(C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(s.items[1]))
	if type(name) == "string" and name ~= "" then return name end
	return L["CONSUMABLE_" .. strupper(s.key)] or s.key
end
ns.ConsumableName = SlotName

local function Clock(seconds)
	if seconds >= 3600 then return format("%dh %02dm", floor(seconds / 3600), floor(seconds % 3600 / 60)) end
	if seconds >= 60 then return format("%dm", math.ceil(seconds / 60)) end
	return format("%ds", floor(seconds))
end

local function Click_OnEnter(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if self.itemID then
		GameTooltip:SetItemByID(self.itemID)
		GameTooltip:AddLine(self.weapon and L.CONSUMABLE_CLICK_WEAPON or L.CONSUMABLE_CLICK, 0.4, 0.7, 1)
	else
		GameTooltip:AddLine(self.name or "")
	end
	GameTooltip:Show()
end

local function Row(i)
	if rows[i] then return rows[i] end
	local r = CreateFrame("Frame", nil, panel)
	r:SetSize(WIDTH, HEIGHT)
	r:SetPoint("TOPLEFT", 0, -(i - 1) * (HEIGHT + GAP))
	local back = r:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	back:SetColorTexture(0.02, 0.05, 0.03, 0.8)
	r.stripe = r:CreateTexture(nil, "BORDER")
	r.stripe:SetPoint("TOPLEFT")
	r.stripe:SetPoint("BOTTOMLEFT")
	r.stripe:SetWidth(2)
	r.stripe:SetColorTexture(HUNTER[1], HUNTER[2], HUNTER[3], 1)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(HEIGHT - 6, HEIGHT - 6)
	r.icon:SetPoint("LEFT", 6, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.edge = r:CreateTexture(nil, "BORDER")
	r.edge:SetPoint("TOPLEFT", r.icon, -1, 1)
	r.edge:SetPoint("BOTTOMRIGHT", r.icon, 1, -1)
	r.edge:SetColorTexture(HUNTER[1], HUNTER[2], HUNTER[3], 0.9)
	r.name = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	r.name:SetPoint("LEFT", r.icon, "RIGHT", 7, 0)
	r.time = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	r.time:SetPoint("RIGHT", -7, 0)
	for _, text in ipairs({ r.name, r.time }) do
		text:SetFont(GameFontNormal:GetFont(), 13, "")
		text:SetFont(ns.THIN_FONT, 13, "")
		text:SetShadowOffset(1, -1)
		text:SetShadowColor(0, 0, 0, 1)
	end
	r.name:SetTextColor(NAME[1], NAME[2], NAME[3])
	-- The click: a secure button laid on the row, out of combat only
	local click = CreateFrame("Button", "HunterGodConsumableClick" .. i, UIParent, "SecureActionButtonTemplate")
	click:SetAllPoints(r)
	click:SetFrameStrata(panel:GetFrameStrata() or "MEDIUM")
	click:SetFrameLevel(r:GetFrameLevel() + 5)
	click:RegisterForClicks("AnyUp", "AnyDown")
	click:SetAttribute("type1", "item")
	click:SetHighlightTexture("Interface\\Buttons\\WHITE8X8", "ADD")
	local light = click:GetHighlightTexture()
	if light then light:SetVertexColor(HUNTER[1], HUNTER[2], HUNTER[3], 0.12) end
	click:SetScript("OnEnter", Click_OnEnter)
	click:SetScript("OnLeave", GameTooltip_Hide)
	click:Hide()
	r.click = click
	rows[i] = r
	return r
end

local function Wanted()
	if not (db and db.enabled and ns.IsHunter()) then return false end
	local inside, kind = IsInInstance()
	-- Never in a battleground or arena: the group there is a raid too (20 Dec 2026)
	if inside and (kind == "pvp" or kind == "arena") then return false end
	if db.anywhere then return true end
	if IsInRaid and IsInRaid() then return true end
	return inside == true and kind == "raid"
end

local function Locked()
	return fighting or InCombatLockdown()
end

local function Paint()
	if not Wanted() then
		panel:Hide()
		if not Locked() then
			for _, r in ipairs(rows) do r.click:Hide() end
		end
		return
	end
	local now = GetTime()
	local n, width = 0, WIDTH
	for _, s in ipairs(SLOTS) do
		if db.slots[s.key] ~= false then
			n = n + 1
			local r = Row(n)
			r:Show()
			local st = state[s.key] or {}
			local left = st.ends and st.ends - now
			local itemID, count = InBags(s)
			local name = SlotName(s)
			r.icon:SetTexture(ItemIcon(itemID or s.items[1]))
			r.name:SetText(name)
			local color
			if left and left > 0 then
				r.time:SetText(st.ends == math.huge and L.CONSUMABLE_ON or Clock(left))
				color = left < SOON and SHORT or HAVE
				r.icon:SetDesaturated(false)
				-- Running out: a click puts on a fresh one; otherwise nothing to use
				if left >= SOON then itemID = nil end
			else
				r.time:SetText(count and format(L.CONSUMABLE_MISSING_COUNT, count) or L.CONSUMABLE_NONE)
				color = count and MISSING or NONE
				r.icon:SetDesaturated(not count)
			end
			r.time:SetTextColor(color[1], color[2], color[3])
			width = max(width, (r.name:GetStringWidth() or 0) + (r.time:GetStringWidth() or 0) + HEIGHT + 30)
			local click = r.click
			click.key, click.itemID, click.weapon, click.name = s.key, itemID, s.weapon, name
			if not Locked() then
				click:SetAttribute("item1", itemID and ("item:" .. itemID) or nil)
				click:SetAttribute("target-slot1", itemID and s.weapon and MAIN_HAND or nil)
				click:Show()
			end
		end
	end
	for i = n + 1, #rows do
		rows[i]:Hide()
		if not Locked() then rows[i].click:Hide() end
	end
	-- All as long as the longest, so they stack as one block
	for i = 1, n do rows[i]:SetWidth(width) end
	panel:SetSize(width, max(n * (HEIGHT + GAP) - GAP, HEIGHT))
	panel:SetShown(n > 0)
end

function ns.UpdateConsumables()
	Scan()
	Paint()
end

-- What's on and what's missing, for /huntergod consumables
function ns.ConsumablesReport()
	Scan()
	local now = GetTime()
	for _, s in ipairs(SLOTS) do
		local st = state[s.key] or {}
		local left = st.ends and st.ends - now
		local name = SlotName(s)
		if left and left > 0 then
			ns.Print(format("%s: %s", name, st.ends == math.huge and L.CONSUMABLE_ON or Clock(left)))
		else
			local _, count = InBags(s)
			ns.Print(format("%s: |cffff4040%s|r (%s)", name, L.CONSUMABLE_MISSING,
				count and format(L.CONSUMABLE_IN_BAGS, count) or L.CONSUMABLE_NONE))
		end
	end
end

local elapsed = 0
panel:SetScript("OnUpdate", function(_, dt)
	elapsed = elapsed + dt
	if elapsed < 1 then return end
	elapsed = 0
	Paint()
end)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_LOGIN" then
		db = ns.db.consumables
		Learn()
		ns.Movable(panel, "consumables", { "CENTER", "CENTER", -320, 120 }, L.CONSUMABLES)
		self:RegisterUnitEvent("UNIT_AURA", "player")
		self:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
		for _, e in ipairs({ "BAG_UPDATE_DELAYED", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD",
			"ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "SPELLS_CHANGED",
			"GET_ITEM_INFO_RECEIVED" }) do
			pcall(self.RegisterEvent, self, e)
		end
	elseif event == "PLAYER_REGEN_DISABLED" then
		-- The last moment the game lets them go: no click left in the fight
		fighting = true
		for _, r in ipairs(rows) do r.click:Hide() end
		return
	elseif event == "PLAYER_REGEN_ENABLED" then
		fighting = false
	elseif event == "SPELLS_CHANGED" or event == "GET_ITEM_INFO_RECEIVED" then
		Learn()
	end
	ns.UpdateConsumables()
end)
