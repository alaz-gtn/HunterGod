local _, ns = ...
local L = ns.L

-- The rotation, as the mage's (asked for on 10 Dec 2026): one icon with the shot to fire now, and
-- beside it, half its size, the one after. By priority (the user's raid guide, 13 Dec 2026):
-- 1. Hunter's Mark, before the fight only, when your target hasn't got yours
-- 2. Sniper Shot (Forever's talent), whenever it's ready
-- 3. Aimed Shot, whenever it's ready
-- 4. Arcane Shot, whenever it's ready
-- Serpent Sting apart, its own icon to the left of the big one, when your target hasn't got yours and
-- isn't immune to it: some don't live long enough for it, and it's the user's call then (13 Dec 2026)
-- Auto Shot fills the rest on its own. When none of them is ready the icon shows the one back first.
-- The icon sweeps the global cooldown, the next one its own wait (its cooldown, or the global one).
-- In a fight Forever hides your target's debuffs from addons: the sting is followed from your casts
-- (out of combat it's read from the debuff, once your shot has had time to land). An immune target
-- is learned when the game says so (the "Immune" on the target); that kind of creature is then left
-- without it. Never the combat log: Forever keeps it from addons, and asking
-- for it gets the addon blocked (1.10.0 did). Off until you turn it on
local DEFAULT_POINT = { "CENTER", "CENTER", 0, -270 }
local TICK = 0.1
local NEXT_GAP = 4
local GCD = 1.5
local GCD_SPELL = 61304 -- the global cooldown, as a spell
local STING_SECONDS = 15
local IMMUNE_WINDOW = 1.5 -- an "immune" this soon after your sting is its
-- The sting is a shot that flies: for this long after you fire it, the target not showing it yet
-- doesn't undo your cast (13 Dec 2026: read too soon, it wiped the cast, the fight then hid the
-- debuff, and the icon asked for the sting until you cast it again)
local STING_FLIGHT = 3
local SWIPE_ALPHA = 0.8 -- the sweep's darkness

local MARK_LAND = 2 -- after you cast the Mark, this long before its absence on the target counts
local STEPS = {
	{ key = "mark", ids = { 1130, 14323, 14324, 14325 } }, -- Hunter's Mark, before the fight
	{ key = "sniper", ids = { 1310687, 1310785, 1310786 }, cd = 15 }, -- Sniper Shot (Forever's talent; 15 s, 4 s cast, per Wowhead)
	{ key = "aimed", ids = { 19434, 20900, 20901, 20902, 20903, 20904 }, cd = 6 }, -- Aimed Shot
	{ key = "arcane", ids = { 3044, 14281, 14282, 14283, 14284, 14285, 14286, 14287 }, cd = 6 }, -- Arcane Shot
	{ key = "sting", ids = { 1978, 13549, 13550, 13551, 13552, 13553, 13554, 13555, 25295 }, aside = true }, -- Serpent Sting
}
ns.ROTATION_STEPS = STEPS
local byKey = {}
for i, s in ipairs(STEPS) do
	s.order = i
	byKey[s.key] = s
end

local db
local place, spot, after, main, track, trackButton, sting
local serial = 0 -- the target, when the game won't give its GUID
-- The target's GUID, once read since you picked it: in a fight Forever hides it, and the sting cast
-- before the pull must still be found then (13 Dec 2026: it was asked for with 5 s of it left)
local lastGUID
local stingEnds = {} -- by target: when your sting runs out
local pendingSting -- your last sting: on which target and when, until it's seen on it

local function SpellName(id)
	return C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id) or GetSpellInfo and GetSpellInfo(id)
end

local function SpellIcon(id)
	return C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id) or GetSpellTexture and GetSpellTexture(id)
end

local function Plain(value)
	if ns.IsSecret(value) then return nil end
	return value
end

-- The spell as your spellbook has it: by its name there (14 Dec 2026: Forever's Sniper Shot has a
-- number for the talent and another for the spell you cast, and the talent's cooldown is always
-- ready), else the rank you know by number
-- One of your spellbook's spells (not an effect with its name)
local function Book(id)
	if type(id) ~= "number" or not IsPlayerSpell then return false end
	local yes = IsPlayerSpell(id)
	return yes == true and not ns.IsSecret(yes)
end

local function Resolve(ids)
	local known
	for _, id in ipairs(ids) do
		local yes = IsPlayerSpell and IsPlayerSpell(id)
		if yes and not ns.IsSecret(yes) then known = id end
	end
	local name = SpellName(known or ids[1])
	local info = name and C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(name)
	local book = type(info) == "table" and not ns.IsSecret(info) and Plain(info.spellID) or nil
	if book and Book(book) then return book end
	return known
end

-- Cooling down? nil when the game won't say
local function Cooling(spell)
	local info = C_Spell.GetSpellCooldown(spell)
	if info == nil then return false end
	if type(info) ~= "table" or ns.IsSecret(info) then return nil end
	local active = Plain(info.isActive)
	if active == nil then
		local duration = Plain(info.duration)
		if duration == nil then return nil end
		active = duration > 0
	end
	return active and true or false, info
end

-- Seconds left of the global cooldown, from the game's own timer for it; nil when it won't say.
-- Only this greys the icons: the spells' own cooldowns look like it and greyed what you could cast
local QUEUE = 0.4 -- this close to the end the game already takes the next spell
local function GlobalLeft(now)
	local info = C_Spell.GetSpellCooldown(GCD_SPELL)
	if info == nil then return 0 end
	if type(info) ~= "table" or ns.IsSecret(info) then return nil end
	local start, duration = Plain(info.startTime), Plain(info.duration)
	if start == nil or duration == nil then return nil end
	if duration <= 0 then return 0 end
	return max(start + duration - now, 0)
end

-- The global cooldown running? nil when the game won't say
local function GlobalRunning()
	local cooling = Cooling(GCD_SPELL)
	if cooling ~= nil then return cooling end
	local s = byKey.sting -- no cooldown of its own
	if s.spell then return (Cooling(s.spell)) end
end

-- Enough mana? Only a clear no leaves it out, unless all it lacks is mana: then it stays, in blue
local function Usable(spell)
	if not (C_Spell and C_Spell.IsSpellUsable) then return true, false end
	local usable, noMana = C_Spell.IsSpellUsable(spell)
	usable, noMana = Plain(usable), Plain(noMana)
	if usable == false and noMana == true then return true, true end
	return usable ~= false, false
end

-- The colours of the game's action buttons: blue without the mana, red out of range (nothing when
-- the game keeps the range secret)
local NO_MANA = { 0.5, 0.5, 1 }
local OUT_OF_RANGE = { 0.8, 0.1, 0.1 }

local function OutOfRange(spell)
	if not (C_Spell and C_Spell.IsSpellInRange) or not UnitExists("target") then return false end
	-- By name, as your spellbook has it: the number can miss the reach your talents give it
	local within = Plain(C_Spell.IsSpellInRange(SpellName(spell) or spell, "target"))
	return within == false or within == 0
end

-- Colours an icon for its spell: "mana", "range" or nil
local function Tint(icon, spell)
	local _, noMana = Usable(spell)
	local why = noMana and "mana" or (OutOfRange(spell) and "range") or nil
	local c = why == "mana" and NO_MANA or why == "range" and OUT_OF_RANGE or nil
	if c then icon:SetVertexColor(c[1], c[2], c[3]) else icon:SetVertexColor(1, 1, 1) end
	return why
end

-- How long a shot takes, for what's back by then: the global cooldown at least
local function CastTime(spell)
	local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(spell)
	local ms = type(info) == "table" and not ns.IsSecret(info) and Plain(info.castTime) or nil
	return max((ms or 0) / 1000, GCD)
end

-- A shot with a cooldown: seconds until it's back (0: ready). The game's timer without the global
-- cooldown first; then what it says of the cooldown; then your cast. While the global cooldown runs
-- every spell looks cooling down: then it's ready unless you just fired it
local function Wait(s, now)
	local cd = db.cd[s.key] or s.cd
	local fromCast = s.castAt and cd - (now - s.castAt) or nil
	if C_Spell.GetSpellCooldownDuration then
		local ok, timer = pcall(C_Spell.GetSpellCooldownDuration, s.spell, true)
		if ok and timer then
			local zero = timer.IsZero and Plain(timer:IsZero())
			-- Ready, says the game. Believed once its timer has been seen running for this spell; till
			-- then a cast seen this recently is still cooling (the timer can be of another number of
			-- the same spell, as Sniper Shot's talent). 14 Dec 2026: believing the cast always, with
			-- 6 s for an Arcane Shot your talents bring to 5, put Aimed Shot first a second too soon
			if zero == true then
				if s.timerWorks then s.how = "T0" return 0 end
				if fromCast and fromCast > 0.5 then s.how = "L" return fromCast end
				s.how = "T0?" return 0
			end
			if zero == false then
				s.timerWorks = true
				local left = timer.GetRemainingDuration and Plain(timer:GetRemainingDuration())
				if left then
					-- Its whole cooldown, learned: what's left plus what has gone since your cast
					local since = s.castAt and now - s.castAt
					if since and since < 1 and left > GCD + 0.1 and left + since < 60 then
						db.cd[s.key] = floor((left + since) * 10 + 0.5) / 10
					end
					s.how = "T" return max(left, 0)
				end
				s.how = fromCast and "T+L" or "T+cd"
				return fromCast and max(fromCast, 0.1) or cd
			end
		end
	end
	local cooling, info = Cooling(s.spell)
	if info then
		local duration, start = Plain(info.duration), Plain(info.startTime)
		if duration and duration > GCD + 0.1 then
			db.cd[s.key] = duration -- its own, as the game says it (talents shorten it)
			if start then s.how = "C" return max(start + duration - now, 0) end
		end
	end
	if cooling == false then s.how = "C0" return 0 end
	if fromCast and fromCast > 0 then s.how = "L" return fromCast end
	if cooling == true and GlobalRunning() == false then s.how = "C+cd" return cd end -- its own, of unknown length
	s.how = "?"
	return 0
end

-- The trace (/huntergod rotation trace): each time the big icon changes, what each shot waits and
-- where that comes from, in the chat. To see what the game says in a fight
-- In a fight the same goes, silently, to a log kept with your settings (15 Dec 2026: on a raid boss
-- there's no time to read the chat): the last LOG_MAX lines, written out by the game at /reload or
-- logout, in WTF\Account\<account>\SavedVariables\HunterGod.lua
local LOG_MAX = 800
local trace, traced
local function Log(text)
	if not (db and InCombatLockdown()) then return end
	db.log = db.log or {}
	local log = db.log
	log[#log + 1] = format("%.1f %s", GetTime(), text)
	while #log > LOG_MAX do table.remove(log, 1) end
end

local function Trace(first, waits)
	local key = first and first.key or "-"
	if key == traced then return end
	traced = key
	local fight = InCombatLockdown()
	if not (trace or fight) then return end
	local parts = {}
	for _, s in ipairs(STEPS) do
		if waits[s.key] then
			parts[#parts + 1] = format("%s %.1f %s", s.key, waits[s.key], s.how or "")
		end
	end
	Log(format("now %s | %s", key, table.concat(parts, ", ")))
	if trace then
		ns.Print(format(L.ROTATION_TRACE, first and SpellName(first.spell) or "-",
			fight and L.ROTATION_TRACE_FIGHT or "", table.concat(parts, ", ")))
	end
end

-- Your target: its GUID, or the one picked since the last change when the game won't say it
local function TargetKey()
	local guid = Plain(UnitGUID("target"))
	if guid then
		lastGUID = guid
		return guid
	end
	return lastGUID or ("target" .. serial)
end

-- How long your sting lasts: as the debuff said last, else as its description says, else 15 s
local function StingSeconds()
	if db.stingSeconds then return db.stingSeconds end
	local spell = byKey.sting and byKey.sting.spell
	local text = spell and C_Spell.GetSpellDescription and Plain(C_Spell.GetSpellDescription(spell))
	if type(text) == "string" then
		for _, pattern in ipairs({ "(%d+) sec", "(%d+) seg", "(%d+) s%f[%A]" }) do
			local n = tonumber(text:match(pattern))
			if n and n >= 5 and n <= 60 then return n end
		end
	end
	return STING_SECONDS
end

-- The kind of creature, for immunity: its number in the GUID, else its name
local function KindKey()
	local guid = Plain(UnitGUID("target"))
	local id = guid and guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)")
	id = id or guid and guid:match("^Vehicle%-%d+%-%d+%-%d+%-%d+%-(%d+)")
	if id then return "npc" .. id end
	local name = Plain(UnitName("target"))
	return name and ("name:" .. name) or nil
end

local function Immune()
	local kind = KindKey()
	return kind ~= nil and db.immune[kind] == true
end

local function MarkImmune(kind)
	if not kind or db.immune[kind] then return end
	db.immune[kind] = true
	ns.Print(format(L.ROTATION_IMMUNE, SpellName(byKey.sting.spell or byKey.sting.ids[1]) or "Serpent Sting"))
end

-- A debuff of yours on the target: seconds left (math.huge if it doesn't say), 0 if it hasn't got
-- it, nil in a fight (the game hides it). The second value: how long it lasts
local function DebuffRead(spell, now)
	if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then return end
	if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return end
	local name = spell and SpellName(spell)
	if not name then return end
	for i = 1, 40 do
		local aura = C_UnitAuras.GetAuraDataByIndex("target", i, "HARMFUL|PLAYER")
		if not aura then break end
		if ns.IsSecret(aura) then return end
		if Plain(aura.name) == name then
			local ends, duration = Plain(aura.expirationTime), Plain(aura.duration)
			if ends and ends > 0 then return max(ends - now, 0), duration end
			return math.huge, duration
		end
	end
	return 0
end

-- Your sting on the target, read from its debuffs: seconds left, 0 if it hasn't got it, nil in a fight
local function StingRead(now)
	local left, duration = DebuffRead(byKey.sting.spell, now)
	if duration and duration > 0 then db.stingSeconds = duration end
	if left == math.huge then return StingSeconds() end
	return left
end

-- Hunter's Mark wanted: out of a fight only, on a boss, with your target plainly without yours (not just cast)
-- A boss: the game's skull (level -1) or a world boss. Only on them the Mark (14 Dec 2026: "not
-- unless it's a boss")
local function Boss()
	local kind = UnitClassification and Plain(UnitClassification("target"))
	if kind == "worldboss" then return true end
	local level = UnitLevel and Plain(UnitLevel("target"))
	return level == -1
end

local function MarkWanted(now)
	if InCombatLockdown() or not Boss() then return false end
	local s = byKey.mark
	if s.castAt and now - s.castAt < MARK_LAND then return false end
	return DebuffRead(s.spell, now) == 0
end

-- Seconds until the sting is wanted again (0: now)
local function StingWait(now)
	local key = TargetKey()
	local read = StingRead(now)
	local flying = false
	if pendingSting and pendingSting.target == key then
		local since = now - pendingSting.at
		if read and read > 0 then
			-- It took: whatever was learned of this kind was wrong
			if pendingSting.kind then db.immune[pendingSting.kind] = nil end
			pendingSting = nil
		elseif since >= STING_FLIGHT then
			-- Still not on it out of combat after the flight: it didn't take (missed, or resisted)
			pendingSting = nil
		else
			flying = true
		end
	end
	-- Not showing yet while your shot flies: your cast counts. Immunity is the game's "Immune"
	if read and not (read == 0 and flying) then
		stingEnds[key] = read > 0 and now + read or nil
		return read
	end
	local ends = stingEnds[key]
	return ends and max(ends - now, 0) or 0
end

-- The icon of a step: a square with a thin dark edge and a cooldown sweep
local function Square(parent, numbers)
	local frame = CreateFrame("Frame", nil, parent)
	frame:SetAllPoints(parent)
	frame.edge = frame:CreateTexture(nil, "BACKGROUND")
	frame.edge:SetPoint("TOPLEFT", -1, 1)
	frame.edge:SetPoint("BOTTOMRIGHT", 1, -1)
	frame.edge:SetColorTexture(0, 0, 0, 0.9)
	frame.icon = frame:CreateTexture(nil, "ARTWORK")
	frame.icon:SetAllPoints()
	frame.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local ok, cooldown = pcall(CreateFrame, "Cooldown", nil, frame, "CooldownFrameTemplate")
	if ok and cooldown then
		cooldown:SetAllPoints(frame)
		if cooldown.SetDrawEdge then cooldown:SetDrawEdge(false) end
		if cooldown.SetDrawBling then cooldown:SetDrawBling(false) end
		if cooldown.SetHideCountdownNumbers then cooldown:SetHideCountdownNumbers(not numbers) end
		-- Dark, so the wait shows: the game's is too faint over an icon
		if cooldown.SetSwipeColor then cooldown:SetSwipeColor(0, 0, 0, SWIPE_ALPHA) end
		frame.cooldown = cooldown
	end
	return frame
end

-- The sweep: the game's timer for the spell (it counts the global cooldown too, and the game can
-- read it in a fight), else the wait the addon worked out
local function Sweep(frame, s, wait, total, now)
	local cooldown = frame.cooldown
	if not cooldown then return end
	if s.key ~= "sting" and cooldown.SetCooldownFromDurationObject and C_Spell.GetSpellCooldownDuration then
		local ok = pcall(function()
			cooldown:SetCooldownFromDurationObject(C_Spell.GetSpellCooldownDuration(s.spell, false), true)
		end)
		if ok then return end
	end
	if wait and wait > 0 and total and total > 0 then
		cooldown:SetCooldown(now + wait - total, total)
		return
	end
	-- Ready: the global cooldown, if any
	if cooldown.SetCooldownFromDurationObject and C_Spell.GetSpellCooldownDuration then
		if pcall(function()
			cooldown:SetCooldownFromDurationObject(C_Spell.GetSpellCooldownDuration(GCD_SPELL, false), true)
		end) then return end
	end
	local info = C_Spell.GetSpellCooldown(GCD_SPELL)
	local start, duration = type(info) == "table" and Plain(info.startTime), type(info) == "table" and Plain(info.duration)
	if start and duration and duration > 0 then
		cooldown:SetCooldown(start, duration)
	elseif cooldown.Clear then
		cooldown:Clear()
	end
end

-- Your sting on the target, drawn by the game over the sting's icon (14 Dec 2026: "I had the sting
-- on and the icon still showed"). In a fight the game hides your casts of it and the target's
-- debuffs from addons, but draws them itself: while your target carries your sting, its icon goes
-- on top, greyed, with the time it has left. Two layers, as the game may not match a hidden aura
-- by its number: by number, and any short debuff of yours (the Mark lasts minutes; a sting, 15 s)
local STING_COVER_MAX = 21
local ALERT_WIDTH = 2 -- the blinking red frame round the sting (15 Dec 2026: to see it better)
local function DressCover(button, parent)
	button:SetAllPoints(parent)
	button:EnableMouse(false)
	-- Wide enough to hide the blinking red frame: with the sting on, nothing to ask for
	local edge = button:CreateTexture(nil, "BACKGROUND")
	edge:SetPoint("TOPLEFT", -(ALERT_WIDTH + 1), ALERT_WIDTH + 1)
	edge:SetPoint("BOTTOMRIGHT", ALERT_WIDTH + 1, -(ALERT_WIDTH + 1))
	edge:SetColorTexture(0, 0, 0, 1)
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetAllPoints(button)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	icon:SetDesaturated(true)
	icon:SetVertexColor(0.6, 0.6, 0.6)
	pcall(button.SetIcon, button, icon)
	local ok, cooldown = pcall(CreateFrame, "Cooldown", nil, button, "CooldownFrameTemplate")
	if ok and cooldown then
		cooldown:SetAllPoints(button)
		pcall(cooldown.SetDrawEdge, cooldown, false)
		pcall(cooldown.SetDrawBling, cooldown, false)
		pcall(cooldown.SetHideCountdownNumbers, cooldown, false)
		pcall(cooldown.SetUseAuraDisplayTime, cooldown, true)
		pcall(cooldown.SetSwipeColor, cooldown, 0, 0, 0, SWIPE_ALPHA)
		pcall(button.SetDurationCooldown, button, cooldown)
	end
end

local function StingCovers(parent)
	local covers = {}
	if not (CustomAuraContainerAuraProcessingPolicy and C_UnitAuras) then return covers end
	local ids = {}
	for _, id in ipairs(byKey.sting.ids) do ids[id] = true end
	local layers = {
		{ key = "HunterGodStingCover", filters = { includeSpellIDs = ids } },
		{ key = "HunterGodStingShort", filters = { maxDuration = STING_COVER_MAX } },
	}
	for n, layer in ipairs(layers) do
		local ok, box = pcall(CreateFrame, "AuraContainer", nil, parent, "CustomAuraContainerTemplate")
		if ok and box then
			box:SetAllPoints(parent)
			box:SetFrameLevel(parent:GetFrameLevel() + 5 + n)
			box:SetEnabled(false)
			box:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None)
			if pcall(box.AddAuraSlot, box, layer.key, "HARMFUL|PLAYER", {
				candidateFilters = layer.filters,
				initializeFrame = function(button) DressCover(button, parent) end,
			}) then
				box:SetUnit("target")
				covers[#covers + 1] = box
			end
		end
	end
	return covers
end

-- Shown: with an enemy you can attack targeted, alive
local function Wanted()
	if not (db.enabled and ns.IsHunter()) then return false end
	if not UnitExists("target") then return false end
	local enemy = Plain(UnitCanAttack("player", "target"))
	local dead = Plain(UnitIsDeadOrGhost("target"))
	return enemy == true and not dead
end

-- The first step wanted by time t (seconds from now), by priority; none by then: the one back first
local function Pick(waits, t)
	local soonest
	for _, s in ipairs(STEPS) do
		local wait = waits[s.key]
		if wait then
			if wait <= t + 0.05 then return s end
			if not soonest or wait < waits[soonest.key] then soonest = s end
		end
	end
	return soonest
end

-- Out of combat the tracking's icon is a button too: a click puts it on. A secure button, so the
-- game only lets it come, go or change out of combat: it's hidden as a fight starts, and in the
-- fight the icon alone goes on showing it. Not a child of the rotation (hiding that in a fight
-- would hide it): it hangs from UIParent, on top of the icon
local function SyncButton()
	if not trackButton or InCombatLockdown() then return end
	local name = not ns.unlocked and place:IsShown() and track:IsShown() and track.off or nil
	if name then
		trackButton:SetAttribute("spell1", name)
		trackButton.spell = name
		trackButton:Show()
	else
		trackButton.spell = nil
		trackButton:Hide()
	end
end

-- To its left: the tracking your target asks for. Bright with a red edge while it's off, faint once
-- it's on
local function UpdateTrack()
	local e = db.track and ns.TargetTrack and ns.TargetTrack()
	ns.rotationTrack = e and e.name or nil
	track.off = e and not e.active and e.name or nil
	if not e then
		track:Hide()
		return
	end
	track.square.icon:SetTexture(e.texture or (e.spellID and SpellIcon(e.spellID)))
	if e.active then
		track.square.edge:SetColorTexture(0, 0, 0, 0.9)
		track:SetAlpha(0.45)
	else
		track.square.edge:SetColorTexture(0.9, 0.15, 0.1, 1)
		track:SetAlpha(1)
	end
	track:Show()
end

local function UpdateRotation()
	if not place then return end
	if ns.unlocked then
		spot:Show()
		place:Show()
		after:SetShown(db.next and true or false)
		track:SetShown(db.track and true or false)
		sting:SetShown(db.steps.sting ~= false)
		return
	end
	spot:Hide()
	local show = Wanted()
	if not show then
		place:Hide()
		ns.rotationNow, ns.rotationNext, ns.rotationSting = nil, nil, nil
		return
	end
	local now = GetTime()
	local waits = {}
	local stingWait
	for _, s in ipairs(STEPS) do
		if s.spell and db.steps[s.key] ~= false and Usable(s.spell) then
			if s.key == "sting" then
				local wait = StingWait(now)
				if not Immune() then stingWait = wait end
			elseif s.key == "mark" then
				if MarkWanted(now) then waits.mark = 0 end
			else
				waits[s.key] = Wait(s, now)
			end
		end
	end
	local first = Pick(waits, 0)
	Trace(first, waits)
	ns.rotationNow = first and first.key or nil
	if not first then
		place:Hide()
		ns.rotationNext, ns.rotationSting = nil, nil
		return
	end
	place:Show()
	UpdateTrack()
	local left = GlobalLeft(now)
	-- Apart, to its left: Serpent Sting while your target hasn't got it
	local stingStep = byKey.sting
	local stingUp = stingWait ~= nil and stingWait <= 0.05
	ns.rotationSting = stingUp or nil
	if stingWait ~= nil then
		-- Always in its place (15 Dec 2026: "where's the sting's counter?"): to cast, in colour with the
		-- red frame blinking; on your target, in grey with the seconds it has left
		local cooldown = sting.square.cooldown
		sting.square.icon:SetTexture(SpellIcon(stingStep.spell))
		if stingUp then
			sting.square.icon:SetDesaturated(left ~= nil and left > QUEUE)
			ns.rotationStingTint = Tint(sting.square.icon, stingStep.spell)
			if cooldown and cooldown.SetHideCountdownNumbers then cooldown:SetHideCountdownNumbers(true) end
			Sweep(sting.square, stingStep, 0, StingSeconds(), now)
		else
			sting.square.icon:SetDesaturated(true)
			sting.square.icon:SetVertexColor(1, 1, 1)
			ns.rotationStingTint = nil
			if cooldown and cooldown.SetHideCountdownNumbers then cooldown:SetHideCountdownNumbers(false) end
			local total = max(StingSeconds(), stingWait)
			Sweep(sting.square, stingStep, stingWait, total, now)
		end
		sting.alert:SetShown(stingUp)
		for _, cover in ipairs(sting.covers) do pcall(cover.SetEnabled, cover, true) end
		sting:Show()
	else
		ns.rotationStingTint = nil
		sting:Hide()
	end
	local function Total(s)
		if s.key == "mark" then return 300 end -- once on, not again this pull
		return db.cd[s.key] or s.cd
	end
	main.icon:SetTexture(SpellIcon(first.spell))
	-- In grey while it has to wait: none ready, or the global cooldown running
	main.icon:SetDesaturated(waits[first.key] > QUEUE or (left ~= nil and left > QUEUE))
	ns.rotationTint = Tint(main.icon, first.spell)
	Sweep(main, first, waits[first.key], Total(first), now)
	-- Once it's fired: its cooldown starts, or the sting is on
	local later = {}
	for k, v in pairs(waits) do later[k] = v end
	local soon = max(waits[first.key], 0) + CastTime(first.spell)
	later[first.key] = soon + Total(first)
	local nextStep = Pick(later, soon)
	ns.rotationNext = nextStep and nextStep.key or nil
	if not (db.next and nextStep) then
		after:Hide()
		return
	end
	after.square.icon:SetTexture(SpellIcon(nextStep.spell))
	-- In grey while its own cooldown runs (or the sting is still on)
	after.square.icon:SetDesaturated((waits[nextStep.key] or 0) > QUEUE)
	ns.rotationNextTint = Tint(after.square.icon, nextStep.spell)
	-- Its wait from now: its own, or the shot before it plus the global cooldown
	local wait = later[nextStep.key]
	Sweep(after.square, nextStep, wait, nextStep == first and Total(first) or Total(nextStep), now)
	after:Show()
end

function ns.UpdateRotation()
	UpdateRotation()
	SyncButton()
end

function ns.StyleRotation()
	if not place then return end
	if InCombatLockdown() then return end -- the addon's own frames: sized again after the fight
	place:SetSize(db.size, db.size)
	local half = floor(db.size / 2 + 0.5)
	after:SetSize(half, half)
	sting:SetSize(half, half)
	track:SetSize(half, half)
	ns.PlaceFrame(place)
	for _, s in ipairs(STEPS) do s.spell = Resolve(s.ids) end
	ns.UpdateRotation()
end

-- Your shots: the cooldowns start, the sting goes on your target
local function Cast(spellID)
	local name = Plain(SpellName(spellID))
	local now = GetTime()
	for _, s in ipairs(STEPS) do
		if s.spell and (spellID == s.spell or name and name == SpellName(s.spell)) then
			Log(format("cast %s %s", s.key, tostring(spellID)))
			s.castAt = now
			-- The number you cast, if it's one of your spellbook's: Forever also tells of effects with the
			-- same name (Sniper Shot's buff), which can't be cast, and taking one dropped the step
			if spellID ~= s.spell and Book(spellID) then s.spell = spellID end
			if s.key == "sting" then
				local key = TargetKey()
				stingEnds[key] = now + (StingSeconds())
				pendingSting = { target = key, kind = KindKey(), at = now }
			end
		end
	end
end

-- A cast the game won't name (in a fight it hides some spells' casts): one with a cast bar of about
-- Sniper Shot's length is Sniper Shot, when Aimed Shot's casts aren't hidden, or is nearer its length
local CAST_BASE = { sniper = 4, aimed = 2 } -- seconds, Forever's (Wowhead)
local startedAt -- when the last cast with a cast bar began

local function MayHide(spell)
	if not (C_Secrets and C_Secrets.GetSpellCastSecrecy and Enum and Enum.SecrecyLevel) then return true end
	local ok, secrecy = pcall(C_Secrets.GetSpellCastSecrecy, spell)
	if not ok or ns.IsSecret(secrecy) then return true end
	return secrecy ~= Enum.SecrecyLevel.NeverSecret
end

local function HiddenCast(now)
	local took = startedAt and now - startedAt
	startedAt = nil
	if not took or took < 1 or took > 8 then -- instant, or not this one
		Log(format("hidden cast %s", took and format("%.1fs", took) or "instant"))
		return
	end
	local best, gap
	for key, base in pairs(CAST_BASE) do
		local s = byKey[key]
		if s.spell and MayHide(s.spell) then
			local info = C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(s.spell)
			local ms = type(info) == "table" and not ns.IsSecret(info) and Plain(info.castTime) or nil
			local expected = ms and ms > 0 and ms / 1000 or base
			local d = abs(took - expected)
			if not gap or d < gap then best, gap = s, d end
		end
	end
	Log(format("hidden cast %.1fs -> %s", took, best and best.key or "?"))
	if best then Cast(best.spell) end
end

-- "Immune" over your target, right after your sting
local function UnitCombat(unit, action)
	if unit ~= "target" or Plain(action) ~= "IMMUNE" or not pendingSting then return end
	if pendingSting.target ~= TargetKey() or GetTime() - pendingSting.at > IMMUNE_WINDOW then return end
	MarkImmune(pendingSting.kind)
	stingEnds[pendingSting.target] = nil
	pendingSting = nil
end

-- /huntergod rotation: what each step is, and the immunities learned
local function Report(word)
	if not ns.IsHunter() then return end
	if word == "trace" or word == "traza" then
		trace = not trace
		traced = nil
		ns.Print(trace and L.ROTATION_TRACE_ON or L.ROTATION_TRACE_OFF)
		return
	end
	if word == "forgetimmune" or word == "olvidarinmunes" then
		wipe(db.immune)
		ns.Print(L.ROTATION_FORGOT)
		return
	end
	for _, s in ipairs(STEPS) do
		local name = s.spell and SpellName(s.spell) or SpellName(s.ids[1]) or s.key
		local state
		if db.steps[s.key] == false then
			state = L.ROTATION_OFF
		elseif not s.spell then
			state = L.ROTATION_UNKNOWN
		elseif s.aside then
			state = ns.rotationSting and L.ROTATION_STING_NOW or L.ROTATION_WAITING
		elseif s.key == ns.rotationNow then
			state = L.ROTATION_NOW
		elseif s.key == ns.rotationNext then
			state = L.ROTATION_NEXT
		else
			state = L.ROTATION_WAITING
		end
		ns.Print(format("%d. %s: %s", s.order, name, state))
	end
	local count = 0
	for _ in pairs(db.immune) do count = count + 1 end
	ns.Print(format(L.ROTATION_IMMUNES, count, Immune() and L.ROTATION_TARGET_IMMUNE or ""))
end
ns.commands.rotation = Report
ns.commands.rotacion = Report
ns.commands.trace = Report
ns.commands.traza = Report
ns.commands.forgetimmune = Report
ns.commands.olvidarinmunes = Report
ns.commands.consumables = function() ns.ConsumablesReport() end
ns.commands.consumibles = ns.commands.consumables

-- For the tests
function ns.RotationState()
	return { place = place, after = after, main = main, track = track, button = trackButton, steps = STEPS, stingEnds = stingEnds,
		sting = sting }
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, unit, a2, a3)
	if event == "PLAYER_LOGIN" then
		db = ns.db.rotation
		place = CreateFrame("Frame", "HunterGodRotation", UIParent)
		place:SetFrameStrata("MEDIUM")
		place:SetSize(db.size, db.size)
		place:Hide()
		main = Square(place, false)
		-- While you move it: a sample
		spot = CreateFrame("Frame", nil, place)
		spot:SetAllPoints(place)
		local sample = Square(spot, false)
		sample.icon:SetTexture(SpellIcon(byKey.aimed.ids[1]))
		spot:Hide()
		-- The next one: half its size, to its right
		after = CreateFrame("Frame", "HunterGodRotationNext", place)
		after:SetPoint("LEFT", place, "RIGHT", NEXT_GAP, 0)
		after:SetSize(floor(db.size / 2 + 0.5), floor(db.size / 2 + 0.5))
		after.square = Square(after, true)
		after.square.icon:SetTexture(SpellIcon(byKey.arcane.ids[1]))
		after:Hide()
		-- Serpent Sting apart: half its size, to its left
		sting = CreateFrame("Frame", "HunterGodRotationSting", place)
		sting:SetPoint("RIGHT", place, "LEFT", -NEXT_GAP, 0)
		sting:SetSize(floor(db.size / 2 + 0.5), floor(db.size / 2 + 0.5))
		sting.square = Square(sting, false)
		sting.square.icon:SetTexture(SpellIcon(byKey.sting.ids[1]))
		-- A red frame round it, blinking, while it's asked for; under the game's sting, which hides it
		sting.alert = CreateFrame("Frame", nil, sting)
		sting.alert:SetPoint("TOPLEFT", -(ALERT_WIDTH + 1), ALERT_WIDTH + 1)
		sting.alert:SetPoint("BOTTOMRIGHT", ALERT_WIDTH + 1, -(ALERT_WIDTH + 1))
		sting.alert:SetFrameLevel(sting:GetFrameLevel())
		sting.alert.red = sting.alert:CreateTexture(nil, "BACKGROUND", nil, -8)
		sting.alert.red:SetAllPoints()
		sting.alert.red:SetColorTexture(1, 0.1, 0.1, 1)
		sting.alert.blink = sting.alert:CreateAnimationGroup()
		sting.alert.blink:SetLooping("BOUNCE")
		local fade = sting.alert.blink:CreateAnimation("Alpha")
		fade:SetFromAlpha(1)
		fade:SetToAlpha(0.15)
		fade:SetDuration(0.4)
		sting.alert.blink:Play()
		sting.covers = StingCovers(sting)
		sting:Hide()
		-- The tracking for your target: half its size, further left, past the sting's place (fixed: the
		-- click button over it hangs from it, and that can't move in a fight)
		track = CreateFrame("Frame", "HunterGodRotationTrack", place)
		track:SetPoint("RIGHT", sting, "LEFT", -NEXT_GAP, 0)
		track:SetSize(floor(db.size / 2 + 0.5), floor(db.size / 2 + 0.5))
		track.square = Square(track, false)
		track.square.edge:SetPoint("TOPLEFT", -2, 2)
		track.square.edge:SetPoint("BOTTOMRIGHT", 2, -2)
		track.square.icon:SetTexture(SpellIcon(1494))
		track:Hide()
		trackButton = CreateFrame("Button", "HunterGodRotationTrackButton", UIParent, "SecureActionButtonTemplate")
		trackButton:SetAllPoints(track)
		trackButton:SetFrameStrata("MEDIUM")
		trackButton:SetFrameLevel(track:GetFrameLevel() + 10)
		trackButton:RegisterForClicks("AnyUp", "AnyDown")
		trackButton:SetAttribute("type1", "spell")
		trackButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
		trackButton:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			GameTooltip:AddLine(format(L.TRACK_MATCH, self.spell or ""))
			GameTooltip:Show()
		end)
		trackButton:SetScript("OnLeave", GameTooltip_Hide)
		trackButton:HookScript("PostClick", function() C_Timer.After(0.3, ns.UpdateRotation) end)
		trackButton:Hide()
		ns.Movable(place, "rotation", DEFAULT_POINT, L.ROTATION_NAME)
		table.insert(ns.refreshers, ns.StyleRotation)
		self:RegisterEvent("PLAYER_REGEN_ENABLED")
		self:RegisterEvent("PLAYER_REGEN_DISABLED")
		pcall(self.RegisterEvent, self, "MINIMAP_UPDATE_TRACKING")
		self:RegisterEvent("PLAYER_TARGET_CHANGED")
		self:RegisterEvent("SPELLS_CHANGED")
		self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
		pcall(self.RegisterUnitEvent, self, "UNIT_SPELLCAST_START", "player")
		-- Not every client may have it: one missing would stop the rest
		pcall(self.RegisterUnitEvent, self, "UNIT_COMBAT", "target")
		ns.StyleRotation()
		C_Timer.NewTicker(TICK, ns.UpdateRotation)
		return
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
		if unit ~= "player" then return end
		if a3 and not ns.IsSecret(a3) then
			startedAt = nil
			Cast(a3)
		elseif a3 then
			HiddenCast(GetTime())
		end
	elseif event == "UNIT_SPELLCAST_START" then
		if unit == "player" then startedAt = GetTime() end
		return
	elseif event == "PLAYER_REGEN_DISABLED" then
		trackButton:Hide() -- the last moment the game lets it go
		traced = nil
		C_Timer.After(0, function()
			local who = Plain(UnitName("target"))
			Log(format("== fight %s %s", date and date("%Y-%m-%d %H:%M:%S") or "", type(who) == "string" and who or ""))
		end)
		return
	elseif event == "PLAYER_TARGET_CHANGED" then
		serial = serial + 1
		lastGUID = Plain(UnitGUID("target"))
	elseif event == "PLAYER_REGEN_ENABLED" or event == "SPELLS_CHANGED" then
		ns.StyleRotation()
		return
	elseif event == "UNIT_COMBAT" then
		UnitCombat(unit, a2)
		return
	end
	ns.UpdateRotation()
end)
