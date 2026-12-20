local _, ns = ...
local L = ns.L

-- Serpent Sting on your target (15 Dec 2026: the user plays the shots from a Blizzard bar and keeps
-- only this; the rotation that was here, with its priorities, went). One icon: in colour with a
-- blinking red frame while your target hasn't got your sting (and isn't immune to it), in grey with
-- the seconds it has left while it has. Your target's tracking to its left. In a fight Forever hides
-- your target's debuffs from addons: the sting is followed from your casts, and the game itself
-- draws your sting over the icon (out of combat it's read from the debuff, once your shot has had
-- time to land). An immune target is learned when the game says so (the "Immune" on the target);
-- that kind of creature is then left without it. Never the combat log: Forever keeps it from addons,
-- and asking for it gets the addon blocked (1.10.0 did). Off until you turn it on
local DEFAULT_POINT = { "CENTER", "CENTER", 0, -270 }
local TICK = 0.1
local NEXT_GAP = 4
local GCD_SPELL = 61304 -- the global cooldown, as a spell
local STING_SECONDS = 15
local IMMUNE_WINDOW = 1.5 -- an "immune" this soon after your sting is its
-- The sting is a shot that flies: for this long after you fire it, the target not showing it yet
-- doesn't undo your cast (13 Dec 2026: read too soon, it wiped the cast, the fight then hid the
-- debuff, and the icon asked for the sting until you cast it again)
local STING_FLIGHT = 3
local SWIPE_ALPHA = 0.8 -- the sweep's darkness

local STEPS = {
	{ key = "sting", ids = { 1978, 13549, 13550, 13551, 13552, 13553, 13554, 13555, 25295 } }, -- Serpent Sting
}
local byKey = {}
for i, s in ipairs(STEPS) do
	s.order = i
	byKey[s.key] = s
end

local db
local place, spot, track, trackButton, sting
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

-- The sweep: the time the sting has left, or, to cast it, the global cooldown
local function Sweep(frame, s, wait, total, now)
	local cooldown = frame.cooldown
	if not cooldown then return end
	if wait and wait > 0 and total and total > 0 then
		cooldown:SetCooldown(now + wait - total, total)
		return
	end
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
-- by its number: by number, and a short poison of yours (the Mark lasts minutes; a sting, 15 s).
-- A poison, as any short debuff of yours took in your traps, Concussive Shot, Wing Clip or Scatter
-- Shot, and their icon went over the sting's (20 Dec 2026: "a trap shows instead of the sting")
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

local function StingCovers(parent, holder)
	local covers = {}
	if not (CustomAuraContainerAuraProcessingPolicy and C_UnitAuras) then return covers end
	local ids = {}
	for _, id in ipairs(byKey.sting.ids) do ids[id] = true end
	-- Each layer tries its filters in turn: should the game refuse the poison one, the short debuffs
	-- as before, rather than no second layer at all
	local layers = {
		{ key = "HunterGodStingCover", tries = { { includeSpellIDs = ids } } },
		{ key = "HunterGodStingShort", tries = {
			{ maxDuration = STING_COVER_MAX, includeDispelTypes = { Poison = true } },
			{ maxDuration = STING_COVER_MAX },
		} },
	}
	for n, layer in ipairs(layers) do
		for _, filters in ipairs(layer.tries) do
			local ok, box = pcall(CreateFrame, "AuraContainer", nil, holder, "CustomAuraContainerTemplate")
			if not (ok and box) then break end
			box:SetAllPoints(holder)
			box:SetFrameLevel(holder:GetFrameLevel() + n)
			box:SetEnabled(true)
			box:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None)
			if pcall(box.AddAuraSlot, box, layer.key, "HARMFUL|PLAYER", {
				candidateFilters = filters,
				initializeFrame = function(button) DressCover(button, holder) end,
			}) then
				box:SetUnit("target")
				covers[#covers + 1] = box
				break
			end
			-- Refused: this one stays out of the way
			pcall(box.SetEnabled, box, false)
			pcall(box.Hide, box)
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
		sting:Hide()
		track:SetShown(db.track and true or false)
		return
	end
	spot:Hide()
	local stingStep = byKey.sting
	local now = GetTime()
	local stingWait
	if Wanted() and stingStep.spell and Usable(stingStep.spell) and not Immune() then
		stingWait = StingWait(now)
	end
	if stingWait == nil then
		place:Hide()
		ns.rotationSting, ns.rotationStingTint = nil, nil
		return
	end
	place:Show()
	UpdateTrack()
	local left = GlobalLeft(now)
	local stingUp = stingWait <= 0.05
	ns.rotationSting = stingUp or nil
	-- To cast: in colour with the red frame blinking; on your target: in grey with the seconds left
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
		Sweep(sting.square, stingStep, stingWait, max(StingSeconds(), stingWait), now)
	end
	sting.alert:SetShown(stingUp)
	sting:Show()
end

-- The game's covers are protected: the game lets them (and what holds them) come and go only out
-- of combat, and counts every try in a fight against the addon (16 Dec 2026: 45568 "interface
-- actions failed" when they hung from the icon, shown and hidden every tick). They hang from
-- UIParent over the icon, shown while the sting is on, and are left alone in a fight: with no sting
-- of yours on the target they draw nothing
local function SyncCovers()
	if not sting or not sting.holder or InCombatLockdown() then return end
	sting.holder:SetShown(db.enabled and ns.IsHunter() and not ns.unlocked or false)
end

function ns.UpdateRotation()
	UpdateRotation()
	SyncButton()
	SyncCovers()
end

function ns.StyleRotation()
	if not place then return end
	if InCombatLockdown() then return end -- the addon's own frames: sized again after the fight
	place:SetSize(db.size, db.size)
	local half = floor(db.size / 2 + 0.5)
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
			s.castAt = now
			-- The number you cast, if it's one of your spellbook's (Forever also tells of effects with
			-- the same name, which can't be cast)
			if spellID ~= s.spell and Book(spellID) then s.spell = spellID end
			if s.key == "sting" then
				local key = TargetKey()
				stingEnds[key] = now + (StingSeconds())
				pendingSting = { target = key, kind = KindKey(), at = now }
			end
		end
	end
end

-- "Immune" over your target, right after your sting
local function UnitCombat(unit, action)
	if unit ~= "target" or Plain(action) ~= "IMMUNE" or not pendingSting then return end
	if pendingSting.target ~= TargetKey() or GetTime() - pendingSting.at > IMMUNE_WINDOW then return end
	MarkImmune(pendingSting.kind)
	stingEnds[pendingSting.target] = nil
	pendingSting = nil
end

-- /huntergod rotation (or sting): your sting, and the immunities learned
local function Report(word)
	if not ns.IsHunter() then return end
	if word == "forgetimmune" or word == "olvidarinmunes" then
		wipe(db.immune)
		ns.Print(L.ROTATION_FORGOT)
		return
	end
	local s = byKey.sting
	local name = s.spell and SpellName(s.spell) or SpellName(s.ids[1]) or s.key
	local state = not db.enabled and L.ROTATION_OFF or not s.spell and L.ROTATION_UNKNOWN
		or ns.rotationSting and L.ROTATION_STING_NOW or L.ROTATION_WAITING
	ns.Print(format("%s: %s", name, state))
	local count = 0
	for _ in pairs(db.immune) do count = count + 1 end
	ns.Print(format(L.ROTATION_IMMUNES, count, Immune() and L.ROTATION_TARGET_IMMUNE or ""))
end
ns.commands.rotation = Report
ns.commands.rotacion = Report
ns.commands.sting = Report
ns.commands.picadura = Report
ns.commands.forgetimmune = Report
ns.commands.olvidarinmunes = Report
ns.commands.consumables = function() ns.ConsumablesReport() end
ns.commands.consumibles = ns.commands.consumables

-- For the tests
function ns.RotationState()
	return { place = place, track = track, button = trackButton, steps = STEPS, stingEnds = stingEnds, sting = sting }
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, unit, a2, a3)
	if event == "PLAYER_LOGIN" then
		db = ns.db.rotation
		-- Left from the rotation that was here (1.11.18 kept only the sting)
		db.log, db.cd, db.next, db.steps = nil, nil, nil, nil
		place = CreateFrame("Frame", "HunterGodRotation", UIParent)
		place:SetFrameStrata("MEDIUM")
		place:SetSize(db.size, db.size)
		place:Hide()
		-- While you move it: a sample
		spot = CreateFrame("Frame", nil, place)
		spot:SetAllPoints(place)
		local sample = Square(spot, false)
		sample.icon:SetTexture(SpellIcon(byKey.sting.ids[1]))
		spot:Hide()
		-- Serpent Sting: the icon, its whole size
		sting = CreateFrame("Frame", "HunterGodRotationSting", place)
		sting:SetAllPoints(place)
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
		sting.holder = CreateFrame("Frame", "HunterGodRotationStingCovers", UIParent)
		sting.holder:SetAllPoints(place)
		sting.holder:SetFrameStrata("MEDIUM")
		sting.holder:SetFrameLevel(sting:GetFrameLevel() + 5)
		sting.holder:Hide()
		sting.covers = StingCovers(sting, sting.holder)
		sting:Hide()
		-- The tracking for your target: half its size, to its left (fixed: the click button over it
		-- hangs from it, and that can't move in a fight)
		track = CreateFrame("Frame", "HunterGodRotationTrack", place)
		track:SetPoint("RIGHT", place, "LEFT", -NEXT_GAP, 0)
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
		-- Not every client may have it: one missing would stop the rest
		pcall(self.RegisterUnitEvent, self, "UNIT_COMBAT", "target")
		ns.StyleRotation()
		C_Timer.NewTicker(TICK, ns.UpdateRotation)
		return
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
		if unit == "player" and a3 and not ns.IsSecret(a3) then Cast(a3) end
	elseif event == "PLAYER_REGEN_DISABLED" then
		trackButton:Hide() -- the last moment the game lets it go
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
