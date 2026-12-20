local _, ns = ...

-- WoW Forever turns your trackings off when you die, change zone or log in. This turns back on the
-- ones you had: in Forever several can be on at once (herbs, minerals, treasure, one hunter track),
-- and each one costs a global cooldown, so one at a time. Out of combat, alive, not on a flight and
-- not in a battleground or arena; what a fight or a flight cut short comes after it.
-- What it keeps is what you had on, read a couple of seconds after each change of yours, so one you
-- turn off yourself stays off. A change around a death, a loading screen or coming back to life
-- isn't yours, nor two trackings going off at once (the menu turns them off one by one).
-- And your target's tracking: with a beast targeted and Track Beasts off, its button in the row of
-- reminders, and a click puts it on. It changes nothing by itself. Out of combat (the button can't
-- change in a fight), an enemy you could attack. The idea comes from ForeverTrack, by druidjaidan (MIT)
local SETTLE = 2 -- a change is yours once it has stood this long with nothing around it
local STEP = 1.6 -- between two trackings: each costs a global cooldown
local AFTER_WORLD = 3 -- after a loading screen, the game needs a moment
local AFTER_LIFE = 1
local TRIES = 3 -- per tracking and pass, so a refusal can't loop
local HUNTER_TRACKING = 1 -- the subType of a hunter's tracking in the minimap's list
-- Creature type (its number in the game) and its tracking
local TYPE_TRACK = { [1] = 1494, [2] = 19879, [3] = 19878, [4] = 19880, [5] = 19882, [6] = 19884, [7] = 19883 }
-- The names UnitCreatureType gives, in case the game's own list isn't there
local TYPE_NAMES = {
	[1] = { "Beast", "Bestia" },
	[2] = { "Dragonkin", "Dragon", "Dragón", "Dragonante" },
	[3] = { "Demon", "Demonio" },
	[4] = { "Elemental" },
	[5] = { "Giant", "Gigante" },
	[6] = { "Undead", "No-muerto", "No muerto" },
	[7] = { "Humanoid", "Humanoide" },
}

local char -- this character's: { keep = { [name] = true } }
local seen -- the names on at the last look
local stamp = 0 -- a change waiting to be kept; a new one (or a death, a loading screen) replaces it
local quietUntil = 0 -- until then a change isn't yours
local pass -- turning them back on: { tries = { [name] = n } }
local pending = false
local lastAuto = -100 -- the last time two going off at once were put back -- one cut short by a fight, a flight or a death: after it
local typeTracks

local function IsSecret(value)
	return ns.IsSecret(value)
end

local function SpellName(id)
	if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
	return (GetSpellInfo(id))
end

local function SetTrackingAt(i, on)
	if C_Minimap and C_Minimap.SetTracking then
		C_Minimap.SetTracking(i, on)
	elseif SetTracking then
		SetTracking(i, on)
	end
end

-- The minimap's tracking list: { index, name, active, hunter, spellID }. Nil when it can't tell
local function Read()
	if not (C_Minimap and C_Minimap.GetNumTrackingTypes and C_Minimap.GetTrackingInfo) then return end
	local count = C_Minimap.GetNumTrackingTypes()
	if type(count) ~= "number" or IsSecret(count) then return end
	local list = {}
	for i = 1, count do
		local info = C_Minimap.GetTrackingInfo(i)
		if type(info) == "table" then
			if IsSecret(info.name) or IsSecret(info.active) then return end
			local id = info.spellID
			if IsSecret(id) then id = nil end
			list[#list + 1] = { index = i, name = info.name, active = info.active and true or false, spellID = id,
				texture = info.texture,
				hunter = info.type == "spell" and not IsSecret(info.subType) and info.subType == HUNTER_TRACKING }
		end
	end
	return list
end

local function Enabled()
	local db = ns.db and ns.db.tracking
	return db and db.keep and char and ns.IsHunter()
end

local function Dead()
	local dead = UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")
	return dead and not IsSecret(dead)
end

local function InPvP()
	local inside, kind = IsInInstance()
	if IsSecret(inside) or IsSecret(kind) then return false end
	return inside and (kind == "pvp" or kind == "arena") or false
end

-- Out of combat, alive, not flying, not in a battleground
local function CanAct()
	if InCombatLockdown() or Dead() or (UnitOnTaxi and UnitOnTaxi("player")) then return false end
	return not InPvP()
end

-- The names on now
local function Active(list)
	local on = {}
	for _, e in ipairs(list) do
		if e.active then on[e.name] = true end
	end
	return on
end

-- What you have on now is what to keep
local function Keep()
	local list = Read()
	if not (list and Enabled()) then return end
	char.keep = Active(list)
end

local Step
-- The end of a pass. keepNow: what's on now is what you keep (two that don't go together: the one
-- turned on last wins)
local function Finish(keepNow)
	pass = nil
	if keepNow then Keep() end
	quietUntil = GetTime() + 0.5 -- the game's last word on what was just turned on
	local list = Read()
	if list then seen = Active(list) end
end

-- Turns on the next one you keep that is off; the next, a global cooldown later
function Step()
	if not pass then return end
	if not (Enabled() and CanAct()) then
		pending = Enabled() and true or false
		Finish()
		return
	end
	local list = Read()
	if not list then return Finish() end
	local on = Active(list)
	-- The last one turned on put another one off: they don't go together (Forever may allow only one
	-- at a time, or one hunter track). Turning that one back on would put this one off again, and so on
	if pass.was then
		for name in pairs(pass.was) do
			if not on[name] then return Finish(true) end
		end
	end
	for _, e in ipairs(list) do
		if char.keep[e.name] and not e.active and (pass.tries[e.name] or 0) < TRIES then
			pass.tries[e.name] = (pass.tries[e.name] or 0) + 1
			pass.was = on
			SetTrackingAt(e.index, true)
			C_Timer.After(STEP, Step)
			return
		end
	end
	Finish()
end

-- Back on, after a little while: what you keep that is off
local function Restore(delay)
	if not Enabled() then return end
	pending = false
	stamp = stamp + 1 -- whatever was waiting to be kept, isn't
	local fresh = not pass
	pass = pass or { tries = {} }
	if fresh then C_Timer.After(delay, Step) end
end

-- Something the game didn't start from you: what changes around it isn't yours
local function Quiet(seconds)
	stamp = stamp + 1
	quietUntil = max(quietUntil, GetTime() + seconds)
end

local function Changed()
	local list = Read()
	if not list then return end
	local now, gone = Active(list), 0
	if seen then
		for name in pairs(seen) do
			if not now[name] then gone = gone + 1 end
		end
	end
	seen = now
	if not Enabled() or pass or GetTime() < quietUntil or Dead() then return end
	-- Two at once: the game turned them off, not you. Put back once in a while at most: another
	-- addon turning them off would have the two of them at it all the time
	if gone >= 2 then
		if GetTime() - lastAuto > 30 then
			lastAuto = GetTime()
			if CanAct() then Restore(AFTER_LIFE) else pending = true end
		end
		return
	end
	stamp = stamp + 1
	local mine = stamp
	C_Timer.After(SETTLE, function()
		if mine == stamp and not pass and GetTime() >= quietUntil and not Dead() then Keep() end
	end)
end

-- The tracking for a creature type, by its name as UnitCreatureType gives it
local function TrackFor(kind)
	if not typeTracks then
		typeTracks = {}
		for id, spell in pairs(TYPE_TRACK) do
			for _, name in ipairs(TYPE_NAMES[id]) do typeTracks[name] = spell end
			if C_CreatureInfo and C_CreatureInfo.GetCreatureTypeInfo then
				local info = C_CreatureInfo.GetCreatureTypeInfo(id)
				if type(info) == "table" and type(info.name) == "string" then typeTracks[info.name] = spell end
			end
		end
	end
	return typeTracks[kind]
end

-- Your target's tracking, on or off: its entry in the list ({ name, active, texture, spellID }).
-- Nil when it has none you know, or the game won't say. In a fight too (the rotation shows it)
-- Only with points in Improved Tracking, as the dungeon reminder (the same option; 20 Dec 2026:
-- "I have no tracking talents, I don't want that")
local function TalentOK()
	local db = ns.db and ns.db.tracking
	return not (db and db.onlyTalent) or (ns.HasImprovedTracking and ns.HasImprovedTracking()) or false
end

function ns.TargetTrack()
	if not (UnitExists("target") and ns.IsHunter() and TalentOK()) then return end
	local kind = UnitCreatureType and UnitCreatureType("target")
	if not kind or IsSecret(kind) then return end
	local spell = TrackFor(kind)
	local list = spell and Read()
	if not list then return end
	local name = SpellName(spell)
	for _, e in ipairs(list) do
		if e.hunter and (e.spellID == spell or e.name == name) then return e end
	end
end

-- Your target's tracking, when it's off: its entry in the list. Nil when there's none to show
local function Match()
	local db = ns.db and ns.db.tracking
	if not (db and db.match and ns.IsHunter() and TalentOK()) or InCombatLockdown() or Dead() then return end
	if not UnitExists("target") then return end
	local enemy = UnitCanAttack and UnitCanAttack("player", "target")
	if IsSecret(enemy) or not enemy then return end
	local kind = UnitCreatureType and UnitCreatureType("target")
	if not kind or IsSecret(kind) then return end
	local spell = TrackFor(kind)
	local list = spell and Read()
	if not list then return end
	local name = SpellName(spell)
	for _, e in ipairs(list) do
		if e.hunter and (e.spellID == spell or e.name == name) then
			if not e.active then return e end
			return
		end
	end
end

-- A small button beside the enemy's portrait; a click puts the tracking on. A secure button, so it
-- only comes and goes out of combat (it's hidden as a fight starts)
local MATCH_SIZE = 26
local match = CreateFrame("Button", "HunterGodTrackMatch", UIParent, "SecureActionButtonTemplate")
match:SetSize(MATCH_SIZE, MATCH_SIZE)
match:SetFrameStrata("MEDIUM")
match:RegisterForClicks("AnyUp", "AnyDown")
match:SetAttribute("type1", "spell")
match:Hide()
match.edge = match:CreateTexture(nil, "BACKGROUND")
match.edge:SetAllPoints()
match.edge:SetColorTexture(0, 0, 0, 1)
match.icon = match:CreateTexture(nil, "ARTWORK")
match.icon:SetPoint("TOPLEFT", 1, -1)
match.icon:SetPoint("BOTTOMRIGHT", -1, 1)
match.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
match:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
match:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:AddLine(format(ns.L.TRACK_MATCH, self.spell or ""))
	GameTooltip:Show()
end)
match:SetScript("OnLeave", GameTooltip_Hide)

-- Beside the target's portrait, on its outer side; where there's no target frame, under the middle
local function Place()
	match:ClearAllPoints()
	local portrait = _G.TargetFramePortrait
	if portrait and portrait.IsShown and portrait:IsShown() then
		match:SetPoint("LEFT", portrait, "RIGHT", 4, 0)
	elseif _G.TargetFrame then
		match:SetPoint("LEFT", _G.TargetFrame, "RIGHT", 2, 0)
	else
		match:SetPoint("CENTER", UIParent, "CENTER", 0, -120)
	end
end

function ns.UpdateTrackMatch()
	if InCombatLockdown() then return end -- the game won't let it change; it was hidden as the fight began
	local e = Match()
	if e then
		match.spell = e.name
		match:SetAttribute("spell1", e.name)
		match.icon:SetTexture(e.texture or (e.spellID and C_Spell.GetSpellTexture(e.spellID)))
		Place()
		match:Show()
	else
		match.spell = nil
		match:Hide()
	end
end

-- For the tests
function ns.TrackingKeepState()
	return { keep = char and char.keep, pass = pass, pending = pending }
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 ~= "HunterGod" then return end
		self:UnregisterEvent("ADDON_LOADED")
		HunterGodCharDB = HunterGodCharDB or {}
		HunterGodCharDB.tracking = HunterGodCharDB.tracking or {}
		char = HunterGodCharDB.tracking
		char.keep = char.keep or {}
		-- An event the game doesn't have would stop the rest of the file
		for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
			"PLAYER_REGEN_ENABLED", "PLAYER_CONTROL_GAINED", "MINIMAP_UPDATE_TRACKING", "LOADING_SCREEN_ENABLED" }) do
			pcall(self.RegisterEvent, self, e)
		end
		for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_DISABLED", "SPELLS_CHANGED", "UNIT_FLAGS" }) do
			pcall(self.RegisterEvent, self, e)
		end
		table.insert(ns.refreshers, ns.UpdateTrackMatch)
	elseif event == "MINIMAP_UPDATE_TRACKING" then
		Changed()
		ns.UpdateTrackMatch()
	elseif event == "PLAYER_REGEN_DISABLED" then
		match:Hide() -- the last moment the game lets it go
	elseif event == "PLAYER_TARGET_CHANGED" or event == "SPELLS_CHANGED" then
		ns.UpdateTrackMatch()
	elseif event == "UNIT_FLAGS" then
		if arg1 == "target" then ns.UpdateTrackMatch() end
	elseif event == "PLAYER_ENTERING_WORLD" or event == "LOADING_SCREEN_ENABLED" then
		Quiet(AFTER_WORLD + SETTLE)
		if event == "PLAYER_ENTERING_WORLD" then Restore(AFTER_WORLD) end
	elseif event == "PLAYER_DEAD" then
		Quiet(SETTLE)
		ns.UpdateTrackMatch()
	elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
		Quiet(AFTER_LIFE + SETTLE)
		if not Dead() then Restore(AFTER_LIFE) end -- a release leaves you a ghost: not yet
	elseif event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_CONTROL_GAINED" then
		if pending and CanAct() then Restore(0.5) end
		ns.UpdateTrackMatch()
	end
end)
