# 1.12.7

- **Serpent Sting's icon no longer turns into a trap**: in a fight the game draws your sting over the icon, and its fallback took in any short debuff of yours on the target (a trap, Concussive Shot, Wing Clip, Scatter Shot), so their icon showed in the sting's place. It now only takes in your poisons, which a sting is.
- **No missing buffs or raid consumables in battlegrounds**: the row of buffs your group can give you and the raid consumables bars no longer show in battlegrounds or arenas, where the group is a raid too, even with their "also outside" options on.

# 1.12.6

- **Your target's tracking only with Improved Tracking**: the tracking icon beside Serpent Sting and the tracking button by the target's portrait now follow the same option as the dungeon reminder: only with points in Improved Tracking (on by default, in the Tracking section).

# 1.12.5

- **Range past 40 yards with Sniper Shot**: if you know Forever's Sniper Shot, its 45 yards are one more range step (40-45, then 45-100).
- **Pet food only when your pet needs it**: the food bar now shows only while your pet isn't happy. A new option in the Pet tab (`/huntergod`) shows it all the time as before, and the bar can still be turned off there.

# 1.12.4

- Fixed a Lua error in the ammo icons (AmmoPick.lua:29): Forever has no global GetItemInfo.

# 1.12.3

- Ammo icons framed in the ammo's quality colour (green, blue, purple...), so each kind is told apart; the one equipped keeps a gold frame around it.

# 1.12.2

- Ammo icons: one for each kind of ammo in your bags that your weapon shoots (up to ten), not just two.

# 1.12.1

- Fixed "Interface actions failed because of this AddOn": the Serpent Sting icon touched the game's protected aura covers every moment of a fight. They now hang apart, over the icon, and are only shown or hidden out of combat.

# 1.12.0

- The shot rotation is gone (Hunter's Mark, Sniper Shot, Aimed Shot, Arcane Shot): play them from your action bar. What's left is Serpent Sting on your target, now in the icon's own place and size: in colour with a blinking red frame when it's time to cast it, in grey with the seconds left while it's on. Your target's tracking stays to its left. Same switch in the Combat tab; `/huntergod sting` says how it stands.

# 1.11.17

- Serpent Sting's icon now stays in its place: in colour with the blinking red frame when it's time to cast it, in grey with the seconds it has left while it's on your target (it used to vanish when the addon knew the sting was on).

# 1.11.16

- In a fight the rotation now keeps a silent log of its choices (what each shot waits and where that comes from, your casts, the casts the game hides), the last 800 lines, saved with your settings at /reload or logout. Nothing shows on screen; it's there to find out what the game tells the addon during a boss.

# 1.11.15

- Serpent Sting: a blinking red frame round its icon while it's asked for. Once the sting is on your target the game's own icon covers it, frame included.

# 1.11.14

- Missing buffs row: in a raid a blessing is only asked for while you carry none (with more paladins than blessings it asked all the time), and if the blessing you picked is already on you it offers one you lack.

# 1.11.13

- `/huntergod trace` (`/huntergod traza`): each time the rotation's big icon changes, the chat shows each shot's seconds left and where they come from (the game's timer, its cooldown, your cast, or nothing known). Off until you type it; the same again turns it off.

# 1.11.12

- Aimed Shot could be put first while Arcane Shot was already back: the addon counted 6 s for every shot after your cast, and your talents can make them shorter. Each shot's real cooldown is now learned from the game's timer, and the game's "ready" is believed once its timer has been seen working for that spell.
- Aimed Shot's cast in Forever is 2 s (for telling hidden casts apart).

# 1.11.11

- Fixed: the rotation could vanish in a fight. 1.11.10 took the number of any cast with a shot's name, and Forever also reports effects with the same name that can't be cast; now only spells in your spellbook are taken.

# 1.11.10

- Sniper Shot was still suggested while cooling down: Forever has a number for the talent and another for the spell you cast, and the addon read the talent's cooldown, always ready. It now follows the spell in your spellbook, learns the number you cast, and a cast it saw counts over a timer that says ready.

# 1.11.9

- Hunter's Mark is only suggested before the fight on a boss (skull level or world boss), not on every target.

# 1.11.8

- Serpent Sting: while your target carries your sting, the game now draws it over the sting icon, greyed, with the time it has left (in a fight the game hides the debuff and your casts of it from addons, so the icon kept asking for it).
- Sniper Shot: in a fight the game can hide which spell you cast; a cast of about Sniper Shot's length now counts as Sniper Shot, so its cooldown is followed.

# 1.11.7

- Sniper Shot is no longer suggested while it is still cooling down: its cooldown in Forever is 15 seconds, not 10. In a fight, when the game hides the cooldown, the rotation counts it from your cast.

# 1.11.6

- **Rotation, after the raid guide**: Hunter's Mark before the fight (only out of combat, when your target hasn't got yours), then Sniper Shot (Forever's talent, when you have it), Aimed Shot and Arcane Shot.
- **Serpent Sting apart**: its own icon to the left of the big one while your target hasn't got it (and isn't immune), so you decide whether the mob lives long enough; the rotation shows the rest. The tracking icon moves one place further left.

# 1.11.5

- **Rotation: Serpent Sting asked for while it was still on.** In a fight Forever hides your target's identity, so a sting cast before the pull was looked for under another name and not found. Now the target keeps the name it had when you picked it. The sting's length is also read from its description until the debuff says it.

# 1.11.4

- **Rotation order**: Arcane Shot first, Aimed Shot as soon as it's back, and Serpent Sting after them, when your target hasn't got it.

# 1.11.3

- The raid consumables take MageGod's look: dark bars as long as the longest, a green stripe on the left, the icon in a thin green frame and narrow letters. The time left in green (amber under 5 minutes), "missing · 40" in red, none in grey.

# 1.11.2

- **Rotation: Serpent Sting stayed asked for after you cast it.** The sting is a shot that flies: read right after the cast, out of combat, the target didn't have it yet, that wiped your cast, and once the fight hid the debuff the icon kept asking for it until you cast it again. Now your cast counts while the shot is in the air.
- For the same reason a creature could be taken for immune to the sting. Immunity is now learned only from the game's "Immune", and what was learned before is forgotten once.

# 1.11.1

- The ammo icons didn't show after a reload or a login until something changed in your bags: now they do.

# 1.11.0

- **Raid consumables** (off by default; Ammo tab): one bar each for Flask of Natural Aggression, Elixir of Ferocity, Elixir of the Mongoose, Greater Mageblood Elixir, Lesser Mana Oil (on the main hand) and Swiftstrike Steak (Well Fed). Green with the time left, amber under 5 minutes, red when missing with how many you carry, grey when you have none. A click uses the missing one (the oil goes on the main hand), out of combat. In raids, or anywhere if you want; each one can be turned off. `/huntergod consumables` says it in the chat.
- **Two ammo icons** (off by default; Ammo tab): the ammo in your bags your weapon shoots, with how many; a click equips it, even in a fight, and the one on has a gold frame.

# 1.10.7

- **Fixed**: the rotation icons greyed spells you could cast. Grey now comes only from the game's own global cooldown timer, and not in its last 0.4 s (the game already takes the next spell then).
- **Fixed**: spells marked out of range that were in range: the range is now asked by the spell's name, as your spellbook has it (with the reach your talents give it).

# 1.10.6

- **Rotation icons in the game's colours**: blue when you lack the mana for that spell (it now keeps its place instead of being skipped), red when your target is out of its range. Both the main icon and the next one. When the game keeps the range secret in a fight, no red.

# 1.10.5

- **Fixed**: a Lua error at a repair bot ("attempt to perform string conversion on a secret string value", Map.lua). Forever hides the bot's ID; the addon now leaves it alone instead of trying to read it to record an ammo vendor.

# 1.10.4

- **A click puts your target's tracking on**: out of combat, the tracking icon to the left of the rotation is a button while that tracking is off. The game doesn't let addons change such a button in a fight, so it goes as the fight starts and comes back after it; in the fight the icon alone keeps showing it.

# 1.10.3

- **Your target's tracking beside the rotation**: to the left of the rotation icon, the same size as the next one, the tracking your target asks for (Track Beasts on a beast, Track Undead on an undead...). Bright with a red edge while it's off, faint once it's on. It's only an icon: the click that puts it on is the button by the target's portrait, out of combat. It can be turned off in the Combat tab.

# 1.10.2

- **A clearer wait on the rotation**: the cooldown sweep is darker, and the icons turn grey while they wait (the global cooldown, or a cooldown of their own), back in colour when they're ready.

# 1.10.1

- **Fixed**: 1.10.0 made the game say "HunterGod has been blocked from an action only available to the Blizzard UI". It asked for the combat log, which Forever keeps from addons; it no longer does. Immune targets are still learned from the "Immune" over your target.
- **The rotation comes turned off**: turn it on in the Combat tab, Rotation section. If 1.10.0 had it on, it's turned off once.

# 1.10.0

- **Rotation**: one icon with the shot to fire now, by priority: Serpent Sting when your target hasn't got yours and isn't immune to it, Aimed Shot whenever it's ready, Arcane Shot whenever it's ready. Beside it, half its size and to its right, the next one: what comes once you've fired this one. The big icon sweeps the global cooldown, the small one its own wait. When none is ready it shows the one back first. It shows with an enemy targeted; set it up in the Combat tab (size, the next one, each step) and move it with /huntergod unlock.
- In a fight Forever hides your target's debuffs: Serpent Sting is followed from your casts. Targets immune to it are learned (the game's "Immune", or the sting not staying on out of combat) and that kind of creature is left without it; /huntergod forgetimmune forgets them. /huntergod rotation says how each step stands.

# 1.9.3

- **One gathering reminder, not two**: with FarmGod installed and its tracking reminder on, this addon leaves that reminder to FarmGod, so Find Herbs or Find Minerals is never asked for twice. Without FarmGod, or with its reminder off, it shows here as before.

# 1.9.2

- **Your target's tracking button is small and beside the enemy's portrait**, not big in the middle of the screen with the other reminders.
- **No Find Minerals or Find Herbs reminder while you track a creature type**: the game may not keep it on together with herbs or ore, and tracking Undead is your choice.

# 1.9.1

- **Your target's tracking is now a button, not a switch**: with an enemy targeted whose tracking you have but isn't on (an undead and Track Undead, a beast and Track Beasts...), its button shows in the row of reminders, and a click puts it on. Nothing changes by itself any more: Hunter's Mark no longer switches your tracking. Out of combat. An option in the Tracking section.
- **No more flipping between two trackings**: where the game won't keep two on together (Track Undead and Find Minerals, say), turning both back on put one off and then the other, over and over. Now each is tried once, the last one stays and becomes the one kept.

# 1.9.0

- **Your trackings come back on by themselves**: WoW Forever turns them off when you die, change zone or log in. Now HunterGod turns back on the ones you had (several can be on at once in Forever: herbs, minerals, treasure and one hunter track), one at a time, as each costs a global cooldown. Out of combat, alive, not on a flight and not in a battleground. One you turn off yourself stays off. An option in the Tracking section.
- **Hunter's Mark picks your track**: marking a beast puts Track Beasts on, a humanoid Track Humanoids, and so on, once the Mark's global cooldown is over. Nothing happens if you already track that type. Out of combat only: in a fight the game hides which spell you cast. An option too.
- The idea comes from ForeverTrack by druidjaidan (MIT); the code is HunterGod's own.

# 1.8.1

- **No more Lua errors in a group** ("Auras cannot be accessed when secret") from the missing buffs row: now it checks first whether the game hides your buffs.

# 1.8.0

- **Missing buffs row** in dungeons and raids: a small row with the buffs your group can give you and you don't have (Arcane Intellect with a mage in the group, Fortitude with a priest, Mark of the Wild with a druid, a blessing per paladin). Click one to ask for it in the group chat ("Missing Arcane Intellect"); the paladin's lets you pick the blessing to ask for, and remembers it. Your own class's buffs are left out, and nothing in combat. Drag it with Move displays; an option turns it off, another shows it outside dungeons too.

# 1.7.0

- **Repair at a merchant** (an option, off by default): talking to a merchant who repairs fixes everything you wear and carry with your money, and says in the chat what it cost; without enough money it says so. Only this class's addon does it, so with every ...God addon on you pay once.

# 1.6.1

- **With every ...God addon on**: on a character of another class this one stays out of the way. It says nothing in the chat (a vendor no longer hears the same line from each addon) and won't enter move mode; it tells you why if you try.

# 1.6.0

- **Herbs and minerals tracking reminder**: if you're a herbalist or a miner and have neither Find Herbs nor Find Minerals on out in the world, its icon joins the row of reminders (the one you had on last), and a click out of combat puts it on. Not in dungeons, raids or battlegrounds, on a flight or in a fight. If you asked for the creature tracking reminder out in the world too, that one wins: a hunter tracks one thing at a time. An option in the Tracking section turns it off.

# 1.5.1

- **Proc animations smaller and more see-through**: they now show at 40% size (was 60%), 60% strength as they proc (was 85%) and 20% while they last (was 35%), so they stay around your character without covering the fight. If you hadn't changed these in the Procs tab, you get the new look on its own; anything you set yourself stays as it was.
- The Procs tab now goes down to 20% size and 10% strength.

# 1.5.0

- **Proc animations**: wind rushing up both sides of you while **Quick Shots** or **Quick Strikes** is up (Deadly Aspects: 30% faster shots or swings for 12 seconds), and a target turning on the ground at your feet with **Rapid Killing** (your next Shot deals 20% more). A burst as each procs, then a calmer version while it lasts, with the seconds it has left. The game itself draws them, so they work in combat too. Colour, size, place and strength in the new Procs tab; `/huntergod procs` shows them.
- **Tracking reminder** in dungeons and raids: when you're tracking herbs, minerals or nothing instead of a creature type. Click it for your creature trackings as bars and pick one; right-click leaves that dungeon alone. Only with points in Improved Tracking (an option), and out in the world too if you want. `/huntergod tracking` shows it anywhere.
- **The reminders in one row**: aspect, Trueshot Aura and tracking side by side above your character, always centred whether one, two or three show, the same size with a thin black edge, and still (no blinking). They move together: if you had moved them, place the row again with Move displays.
- **Click them out of combat**: Trueshot Aura casts it, and the aspect reminder puts on the right aspect for how you fight (Hawk, or Beast in Survival).
- A missing aspect now shows out of combat too (not while travelling in Cheetah or the Pack, on a flight, mounted or dead), and before a pull when you target an enemy, so you can click it.
- **Range**: only "Melee", "Dead zone" or the number. Its colour says the rest, so "In range" and the other states under it are gone, and yd or m after the number is off by default (an option). The switch and where the range goes are now at the top of the Range tab.

# 1.4.0

- **Talent reset price at your trainer**: a note under your hunter trainer's window says when you last reset your talents, what it costs now, and when the price drops and to what. It shows under the trainer's price too, so you can see whether waiting pays. The game doesn't tell addons when you last reset or when the price drops, so HunterGod writes down each reset you pay for from now on and counts from there: a step up with each reset (1, 5, 10, then 5 g more up to 50 g) and a step down for each week since the last one, as players report it. The price the trainer asks always wins. Legacy talents get their own lines. `/huntergod respec` says it anywhere.
- The Trueshot Aura countdown under its icon is finer: the game's narrow font with a thin edge.

# 1.3.0

- **Swing timers**: a bar for each weapon (Auto Shot, main hand and off hand), stacked, with your weapon's icon on its left and the seconds to the next swing. Each bar starts dim, lights up as the swing comes and flashes when it goes. Forever tells the game every swing, so they work in combat too.
- Only the bars for where you stand: the melee ones in melee range, Auto Shot's further away. A bar shows while you attack with that weapon and goes a moment after you stop, and turns grey when your target is out of its reach.
- Auto Shot's last half second is marked: moving then holds the shot back.
- They replace Blizzard's swing timers, which HunterGod turns off while its bars are on (and back on if you untick that option).
- Width, height, colours, which bars, the seconds and the icon in the new Swing timers tab; drag them with Move displays. `/huntergod swing` shows them swinging.

# 1.2.2

- Map pins no longer float in the middle of the screen over your character: a vendor's pin the world map had let go of could show up there (a bullet vendor in Dustwallow Marsh, for one). A pin now only shows on the open world map or on the minimap.
- The low ammo warning no longer pops up by mistake with plenty of arrows: right after a loading screen the game can count your ammo short for a moment, so a low count now has to still be low two seconds later.
- "Dead zone" under the range number while you're in the dead zone, even with the state off. Its own switch in Range, on by default.
- The addon's fonts are applied the way that fixed texts Forever didn't draw.

# 1.2.1

- Forever's newer zones on the map, Mount Hyjal among them: 5 more stable masters (Aili Greenwillow in Mount Hyjal, for one), 6 hunter trainers, 15 ammo vendors and 55 pet food vendors. The data now comes from the QuestieDB addon itself, which is more up to date.

# 1.2.0

- Survival: HunterGod knows from your talents (Strider Kick, Predator's Edge or Expose Prey) that you fight in melee, or you choose it in Combat, How you fight. In melee the range is green up close and yellow "Get closer" further out, with no max range glow and no blinking warnings, and the aspect warning asks for your melee aspect (Beast, or Monkey until you learn it; your choice in the options). `/huntergod style` says which mode you're in and why.
- Stable masters on the map: 46 of them on the zone map, the continent map and the minimap, with their own box in the map's corner and in the options (`/ammo stables`). Click one for a waypoint.
- HEAL YOUR PET! never showed: Forever hides the pet's health from addons. The game itself now turns it into the warning and its number, so it shows again below your line.

# 1.1.0

- Trueshot Aura reminder: its icon with a countdown in its last 2 minutes, grey once it's gone until you cast it again. It keeps counting in combat, when the game hides your buffs. Switch in Combat, Aspects; move it like the other warnings.

# 1.0.9

- The range on the target's nameplate can go above, below, left or right of it, as close or as far as you like (Range, Look: Side of the nameplate and Distance from the nameplate). Below the nameplate, the AGGRO warning moves under it.

# 1.0.8

- The aspect warning is just its icon now: in colour for Cheetah or Pack in combat, grey for the aspect you're missing. A switch in Combat, Aspects brings the words back.

# 1.0.7

- The range turns light blue with a soft glow in the last 5 yards of your reach: 30-35 yards, further with Hawk Eye. It has its own switch and colour in the options. Restart the game after updating: the glow is a new file.
- /huntergod dr logs what the game says about diminishing returns, to see what an addon can use for a Freezing Trap tracker.

# 1.0.6

- The range and the AGGRO warning can be moved again: what you drag is now a spot of their own that never hangs from a nameplate, and they follow it when they aren't on the target's nameplate.

# 1.0.5

- At 8-10 yards Auto Shot can still be too close, past the game's 8 yard check: the range showed out of range at 40 yd there, and now shows the dead zone.
- When Auto Shot can't fire for another reason (a hill in between), the range shows the real distance in grey instead of 40 yd.

# 1.0.4

- Too close for Auto Shot in combat (easy with a big mob) showed out of range at about 40 yd: it now shows the dead zone.

# 1.0.3

- The AGGRO warning can be dragged while the displays are unlocked (it went back to its place), and it starts clear of the range display.

# 1.0.2

- The AGGRO warning shows the same threat as the game's tooltip and target frame (your threat next to your pet's), so it now warns at range too: before, it read the threat that pulls aggro, which at range is 130% of your pet's.

# 1.0.1

- A new options window: a menu with icons, on/off switches, sections and a live preview of the range number.
- AGGRO warning under the target's nameplate before you pull it off your pet, and YOU HAVE AGGRO! when you do.
- Bestial Wrath on your pet's portrait with the seconds it has left.
- Freezing Trap time left beside the frozen mob's nameplate.
- Growl Miss shows sooner, while the mob is still on its way to you, and goes away if the mob turns to your pet after all.
- Map pins without a black square behind them; the map checkboxes always stay on screen.
- A warning if the old Ammo Vendor Map is still installed.
- Pet food: food up to 30 levels below your pet counts, and drinks no longer show up as food.

# 1.0

- First release.
- Range to your target as one number in yards or metres, in a round font with a thick outline, coloured by in range, melee, dead zone or out of range, above the nameplate or anywhere you put it.
- A blinking red MELEE RANGE warning when you're in melee.
- Aspect warnings in combat: Cheetah or Pack on, or your combat aspect missing.
- TRAPS READY when your traps are back after using one in a fight.
- Low ammo warning (1000 by default) and a reminder at vendors that sell your ammo.
- Pet food bar: the food in your bags your pet eats, click to feed; warnings when you run low.
- Growl reminder in dungeons and raids.
- A toast when your pet levels up or earns training points.
- Growl Miss, NOT HAPPY over the pet portrait and a heal-your-pet warning.
- 117 arrow and bullet vendors, 29 hunter trainers and the vendors with food for your pet on the world map, continent map and minimap, with checkboxes on the map.
- Minimap button and options window; every display can be moved.
- English and Spanish.
