-- Unit tests for the client-free part of Gear Stats.
--   luajit tests/run.lua
--   lua5.1 tests/run.lua

local root = (arg and arg[0] or "tests/run.lua"):match("^(.*)[/\\]tests[/\\]") or "."

local ns = {}
local function load(file)
	local chunk, err = loadfile(root .. "/" .. file)
	assert(chunk, err)
	chunk("GearStats", ns)
end

load("Patterns.lua")
load("Convert.lua")
load("Database.lua")
load("Profile.lua")
load("Tooltip.lua")

local passed, failed = 0, 0

local function eq(actual, expected, label)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label or "value", tostring(expected), tostring(actual)), 2)
	end
end

local function near(actual, expected, label)
	if type(actual) ~= "number" or math.abs(actual - expected) > 0.001 then
		error(string.format("%s: expected %s, got %s", label or "value", tostring(expected), tostring(actual)), 2)
	end
end

local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passed = passed + 1
	else
		failed = failed + 1
		print("FAIL " .. name .. ": " .. tostring(err))
	end
end

local function shortened(text)
	local match = ns.MatchStatLine(text)
	if not match then
		return nil
	end
	return ns.FormatShort(match)
end

local LABELS = {
	ap = "Attack Power",
	rap = "Ranged Attack Power",
	armor = "Armor",
	spirit = "Spirit",
	strength = "Strength",
	agility = "Agility",
}

local function warrior()
	return { class = "WARRIOR", level = 60, hasMana = false, labels = LABELS }
end

local function priest(extra)
	local snapshot = {
		class = "PRIEST",
		level = 60,
		hasMana = true,
		labels = LABELS,
		atRest = 100.4,
		casting = 33.4,
		spirit = 100,
		retention = 0.33,
		approximate = false,
	}
	if extra then
		for key, value in pairs(extra) do
			snapshot[key] = value
		end
	end
	return snapshot
end

test("LoadDB fills defaults", function()
	local db = ns.LoadDB(nil)
	eq(db.enabled, true, "enabled")
	eq(db.showMinimapButton, true, "showMinimapButton")
	eq(db.shorten, true, "shorten")
	eq(db.showValues, true, "showValues")
	eq(db.version, ns.DB_VERSION, "version")
	eq(db.minimapIcon.minimapPos, 220, "minimapPos")
end)

test("LoadDB keeps an explicit disabled state", function()
	local db = ns.LoadDB({ enabled = false, shorten = false, showValues = false })
	eq(db.enabled, false, "enabled")
	eq(db.shorten, false, "shorten")
	eq(db.showValues, false, "showValues")
end)

test("LoadDB replaces a value of the wrong type", function()
	eq(ns.LoadDB({ shorten = "yes" }).shorten, true)
end)

test("LoadDB clamps the minimap position", function()
	eq(ns.LoadDB({ minimapIcon = { minimapPos = 400 } }).minimapIcon.minimapPos, 360)
end)

test("long hit line shortens", function()
	eq(shortened("Equip: Improves your chance to hit by 1%."), "+1% Hit")
end)

test("long spell hit stays distinct from hit", function()
	eq(shortened("Equip: Improves your chance to hit with spells by 1%."), "+1% Spell Hit")
end)

test("long crit and spell crit shorten", function()
	eq(shortened("Equip: Improves your chance to get a critical strike by 1%."), "+1% Crit")
	eq(shortened("Equip: Improves your chance to get a critical strike with spells by 2%."), "+2% Spell Crit")
	eq(shortened("Equip: Improves your chance to get a critical strike with Nature spells by 1%."), "+1% Nature Spell Crit")
	eq(shortened("Equip: Increases the critical effect chance of your Holy spells by 1%."), "+1% Holy Spell Crit")
end)

test("long mana per 5 shortens", function()
	eq(shortened("Equip: Restores 5 mana per 5 sec."), "+5 mp5")
	eq(shortened("Equip: Restores 5 Mana per 5 sec."), "+5 mp5")
end)

test("set prefix is kept", function()
	eq(shortened("Set: Restores 4 mana per 5 sec."), "Set: +4 mp5")
end)

test("healing and spell damage stay separate", function()
	eq(shortened("Equip: Increases damage and healing done by magical spells and effects by up to 12."), "+12 Healing Power\n+12 Spell Damage")
	eq(shortened("Equip: Increases healing done by up to 48 and damage done by up to 16 for all magical spells and effects."), "+48 Healing Power\n+16 Spell Damage")
	eq(shortened("Equip: Increases damage done by magical spells and effects by up to 16."), "+16 Spell Damage")
	eq(shortened("Equip: Increases healing done by spells and effects by up to 48."), "+48 Healing Power")
	eq(shortened("Equip: +48 Healing."), "+48 Healing Power")
	eq(shortened("+48 Healing Power"), "+48 Healing Power")
	eq(shortened("Equip: Increases damage done by Fire spells and effects by up to 20."), "+20 Fire Spell Damage")
end)

test("healing power stays above spell damage", function()
	local damage = { text = "+16 Spell Damage", r = 1 }
	local healing = { text = "+48 Healing Power", r = 2 }
	local rows = { damage, healing }
	eq(ns.PlaceHealingAboveDamage(rows, 2), true)
	eq(rows[1], healing)
	eq(rows[2], damage)

	local alreadyHealing = { text = "+48 Healing Power" }
	local alreadyDamage = { text = "+16 Spell Damage" }
	rows = { alreadyHealing, alreadyDamage }
	eq(ns.PlaceHealingAboveDamage(rows, 2), false)
	eq(rows[1], alreadyHealing)
	eq(rows[2], alreadyDamage)

	local betweenDamage = { text = "+16 Spell Damage" }
	local intellect = { text = "+10 Intellect" }
	local betweenHealing = { text = "+48 Healing Power" }
	rows = { betweenDamage, intellect, betweenHealing }
	eq(ns.PlaceHealingAboveDamage(rows, 3), true)
	eq(rows[1], betweenHealing)
	eq(rows[2], intellect)
	eq(rows[3], betweenDamage)

	local fire = { text = "+20 Fire Spell Damage" }
	local schoolHealing = { text = "+48 Healing Power" }
	rows = { fire, schoolHealing }
	eq(ns.PlaceHealingAboveDamage(rows, 2), true)
	eq(rows[1], schoolHealing)
	eq(rows[2], fire)

	local onlyHealing = { text = "+48 Healing Power" }
	rows = { onlyHealing }
	eq(ns.PlaceHealingAboveDamage(rows, 1), false)
	eq(rows[1], onlyHealing)
	local onlyDamage = { text = "+16 Spell Damage" }
	rows = { onlyDamage }
	eq(ns.PlaceHealingAboveDamage(rows, 1), false)
	eq(rows[1], onlyDamage)
end)

test("defense, dodge, weapon skill, and attack power shorten", function()
	eq(shortened("Equip: Increased Defense +3."), "+3 Defense")
	eq(shortened("Equip: Increases defense by 7."), "+7 Defense")
	eq(shortened("Equip: Increases your chance to dodge an attack by 1%."), "+1% Dodge")
	eq(shortened("Equip: Increased Two-handed Swords +5."), "+5 Two-handed Swords Skill")
	eq(shortened("Equip: +28 Attack Power."), "+28 Attack Power")
	eq(shortened("Equip: +5 Power."), "+5 Attack Power")
end)

test("haste, ranged attack power, health regen, and spell penetration shorten", function()
	eq(shortened("Equip: Increases attack and casting speed by 1%."), "+1% Haste")
	eq(shortened("Equip: Increases attack and casting speed by 1.5%."), "+1.5% Haste")
	eq(shortened("Equip: Increases attack and casting speed by 1.00%."), "+1% Haste")
	eq(shortened("Equip: Improves your haste by 1%."), "+1% Haste")
	eq(shortened("Equip: Increases your haste by 1%."), "+1% Haste")
	eq(shortened("Equip: Increases your maximum Energy by 10."), "+10 Maximum Energy")
	eq(shortened("Equip: Increases ranged attack power by 24."), "+24 Ranged Attack Power")
	local ranged = ns.MatchStatLine("+24 Ranged Attack Power")
	eq(ranged.stat, "rangedAttackPower")
	eq(ranged.long, false)
	eq(ns.PresentLine("+24 Ranged Attack Power", true, true, warrior()), nil)
	eq(ns.PresentLine("Equip: +24 Ranged Attack Power.", true, true, warrior()), nil)
	eq(shortened("Equip: Restores 3 health every 5 sec."), "+3 Health per 5 sec")
	eq(shortened("Equip: Restores 3 health every 5 seconds."), "+3 Health per 5 sec")
	eq(shortened("Equip: Your spells pierce 4 magical resistance."), "+4 Spell Penetration")
	eq(shortened("Equip: Your spells pierce 4 magical resistances."), "+4 Spell Penetration")
	eq(shortened("Equip: Increases healing done by up to 22."), "+22 Healing Power")
	eq(shortened("Equip: Increases healing done by magical spells and effects by up to 22."), "+22 Healing Power")
end)

test("creature bonuses shorten and keep the creature name", function()
	eq(shortened("Equip: Increases damage done to Undead by magical spells and effects by up to 12."), "+12 Spell Damage vs Undead")
	eq(shortened("Equip: +9 Attack Power against Humanoids."), "+9 Attack Power vs Humanoids")
	eq(shortened("+9 Attack Power when fighting Humanoids"), "+9 Attack Power vs Humanoids")
end)

test("enchant lines put the number first, and a named enchant stays", function()
	eq(ns.FormatEnchant("Enchanted: Stamina +1 and Armor +8"), "+1 Stamina and +8 Armor")
	eq(ns.FormatEnchant("Enchanted: Stamina +1/Armor +8"), "+1 Stamina/+8 Armor")
	eq(ns.FormatEnchant("Enchanted: Spell Hit +1%"), "+1% Spell Hit")
	eq(ns.FormatEnchant("Enchanted: Crusader"), nil)
	eq(ns.FormatEnchant("Enchanted: Stamina +1 and Crusader"), nil)
	eq(ns.FormatEnchant("Enchanted: +15 Agility"), nil)
end)

test("the replace summary uses the short regen names", function()
	eq(ns.FormatCompare("+2 Mana Regeneration per 5 sec"), "+2 mp5")
	eq(ns.FormatCompare("-3 Health Regeneration per 5 sec."), "-3 Health per 5 sec")
	eq(ns.FormatCompare("+5 Stamina"), nil)
	eq(ns.FormatCompare("+6 Spirit"), nil)
end)

test("use and chance on hit stay as written", function()
	eq(ns.MatchStatLine("Use: Restores 5 mana per 5 sec."), nil)
	eq(ns.MatchStatLine("Chance on hit: Restores 5 mana per 5 sec."), nil)
end)

test("a short strength line is recognized and not rewritten", function()
	local match = ns.MatchStatLine("+6 Strength")
	eq(match.stat, "strength")
	eq(match.amount, 6)
	eq(match.long, false)
	eq(ns.FormatShort(match), "+6 Strength")
end)

test("warrior strength is attack power", function()
	eq(ns.AttributeNote("strength", 6, "WARRIOR", LABELS, 60), "(12 Attack Power)")
	eq(ns.AttributeNote("strength", -6, "WARRIOR", LABELS, 60), "(-12 Attack Power)")
end)

test("priest strength is one attack power per point", function()
	eq(ns.AttributeNote("strength", 6, "PRIEST", LABELS, 60), "(6 Attack Power)")
end)

test("hunter agility is melee and ranged attack power and armor", function()
	eq(
		ns.AttributeNote("agility", 10, "HUNTER", LABELS, 10),
		"(10 Attack Power, 20 Ranged Attack Power, 20 Armor)"
	)
end)

test("warrior agility is ranged attack power and armor", function()
	eq(ns.AttributeNote("agility", 10, "WARRIOR", LABELS, 60), "(20 Ranged Attack Power, 20 Armor)")
end)

test("paladin agility is armor", function()
	eq(ns.AttributeNote("agility", 10, "PALADIN", LABELS, 30), "(20 Armor)")
end)

test("attack power is strength, and agility when the class gets melee attack power from it", function()
	eq(ns.AttackPowerNote(28, "WARRIOR", LABELS), "(14 Strength)")
	eq(ns.AttackPowerNote(15, "WARRIOR", LABELS), "(7.5 Strength)")
	eq(ns.AttackPowerNote(28, "ROGUE", LABELS), "(28 Strength or 28 Agility)")
	eq(ns.AttackPowerNote(28, "HUNTER", LABELS), "(28 Strength or 28 Agility)")
	eq(ns.AttackPowerNote(6, "PRIEST", LABELS), "(6 Strength)")
	local text, green = ns.PresentLine("Equip: +28 Attack Power.", true, true, warrior())
	eq(text, "+28 Attack Power |cff808080(14 Strength)|r")
	eq(green, true)
	eq(ns.PresentLine(text, true, true, warrior()), nil)
end)

test("paladin crit checkpoints are not guessed", function()
	-- Forever's +10 Agility checks: 2.15, 1.72, 1.229, 0.935, 0.506.
	-- Nil means the number is left off. A filled-in table has to hit these.
	local checks = {
		{ level = 1, expected = 2.15 },
		{ level = 10, expected = 1.72 },
		{ level = 20, expected = 1.229 },
		{ level = 30, expected = 0.935 },
		{ level = 60, expected = 0.506 },
	}
	for i = 1, #checks do
		local got = ns.CritPercent("PALADIN", checks[i].level, 10)
		if got ~= nil then
			near(got, checks[i].expected, "level " .. checks[i].level)
		end
	end
	eq(ns.AttributeNote("agility", 10, "PALADIN", LABELS, 10):find("Crit", 1, true), nil)
end)

test("mana per 5 at 33 percent retention", function()
	local atRest, whileCasting, none = ns.SpiritForMP5(5, 100.4, 33.4, 100, 0.33)
	near(atRest, 1, "at rest")
	near(whileCasting, 1 / 0.33, "while casting")
	eq(none, false, "none")
	eq(ns.SpiritNote(5, priest()), "(1 Spirit at rest, 3 Spirit while casting)")
end)

test("mana per 5 with no retention while casting", function()
	local atRest, whileCasting, none = ns.SpiritForMP5(5, 100.4, 0.4, 100, 0)
	near(atRest, 1, "at rest")
	eq(whileCasting, nil, "while casting")
	eq(none, true, "none")
	eq(
		ns.SpiritNote(5, priest({ casting = 0.4, retention = 0 })),
		"(1 Spirit at rest, Spirit adds nothing while casting)"
	)
end)

test("full retention or a missing rate omits the spirit note", function()
	eq(ns.SpiritForMP5(5, 100, 100, 100, 1), nil)
	eq(ns.SpiritForMP5(5, nil, 1, 100, 0), nil)
	eq(ns.SpiritForMP5(5, 10, 1, 0, 0), nil)
	local missing = priest()
	missing.atRest = nil
	eq(ns.SpiritNote(5, missing), nil)
	eq(ns.SpiritNote(5, warrior()), nil)
end)

test("spirit shows mana per 5 at 33 percent retention", function()
	local atRest, whileCasting, none = ns.MP5ForSpirit(6, 100.4, 33.4, 100, 0.33)
	near(atRest, 30, "at rest")
	near(whileCasting, 9.9, "while casting")
	eq(none, false, "none")
	eq(ns.ManaNote(6, priest()), "(30 / 9.9 mp5)")
	local text, green = ns.PresentLine("+6 Spirit", true, true, priest())
	eq(text, "+6 Spirit |cff599eff(30 / 9.9 mp5)|r")
	eq(green, false)
	eq(ns.PresentLine(text, true, true, priest()), nil)
end)

test("spirit with no retention while casting", function()
	eq(
		ns.ManaNote(6, priest({ casting = 0.4, retention = 0 })),
		"(30 / 0 mp5)"
	)
end)

test("a missing regen reading omits the mana note", function()
	eq(ns.MP5ForSpirit(6, 100, 100, 100, 1), nil)
	eq(ns.MP5ForSpirit(6, 10, 1, 0, 0), nil)
	local missing = priest()
	missing.atRest = nil
	eq(ns.ManaNote(6, missing), nil)
	eq(ns.ManaNote(6, warrior()), nil)
	eq(
		ns.ManaNote(6, priest({ approximate = true })),
		"~(30 / 9.9 mp5)"
	)
end)

test("a stale regen reading is marked", function()
	eq(
		ns.SpiritNote(5, priest({ approximate = true })),
		"~(1 Spirit at rest, 3 Spirit while casting)"
	)
end)

test("present line shortens, notes, and is idempotent", function()
	local snapshot = warrior()
	local text, green = ns.PresentLine("+6 Strength", true, true, snapshot)
	eq(text, "+6 Strength |cff808080(12 Attack Power)|r")
	eq(green, false)
	eq(ns.PresentLine(text, true, true, snapshot), nil)

	local short, shortGreen = ns.PresentLine("Equip: Restores 5 mana per 5 sec.", true, true, priest())
	eq(short, "+5 mp5 |cff808080(1 Spirit at rest, 3 Spirit while casting)|r")
	eq(shortGreen, true)
	eq(ns.PresentLine(short, true, true, priest()), nil)
end)

test("numbers drop a trailing zero", function()
	eq(ns.FormatNumber(3), "3")
	eq(ns.FormatNumber(3.04), "3")
	eq(ns.FormatNumber(3.06), "3.1")
	eq(ns.FormatNumber(-12), "-12")
end)

test("profile export roundtrips settings", function()
	ns.db = ns.LoadDB({ shorten = false, showValues = false, minimapIcon = { minimapPos = 33 } })
	local str = ns.ExportProfile()
	eq(str:sub(1, 14), "!JPV:GearStats", "prefix")
	ns.db = ns.LoadDB(nil)
	eq(ns.db.shorten, true, "reset")
	eq(ns.ImportProfile(str), true, "import")
	eq(ns.db.shorten, false, "shorten")
	eq(ns.db.showValues, false, "showValues")
	eq(ns.db.minimapIcon.minimapPos, 33, "minimapPos")
end)

test("profile import rejects another addon", function()
	ns.db = ns.LoadDB(nil)
	eq(ns.ImportProfile("!JPV:IncomingText!{shorten=false}"), nil, "other")
end)

test("profile import reads data and never runs code", function()
	ns.db = ns.LoadDB(nil)
	local head = "!JPV:GearStats!"
	for _, payload in ipairs({
		"{[\"x\"]=(function() return 1 end)()}",
		"{[\"x\"]=(\"y\"):rep(9)}",
		"{[\"x\"]=1}, 2",
		"{[\"x\"]=1",
		"{[\"x\"]=\"open}",
		"{[\"x\"]=nan}",
		"",
	}) do
		eq(ns.ImportProfile(head .. payload), nil, payload)
	end

	local text = "quote \" slash \\ line\nreturn\r zero\0" .. "1 {[]=,}"
	local before, seen = ns.LoadDB, nil
	ns.LoadDB = function(data)
		seen = data
		return data
	end
	ns.db = { text = text, small = -0.00001, [3] = { on = true, off = false, empty = {} } }
	local ok = ns.ImportProfile(ns.ExportProfile())
	ns.LoadDB = before
	eq(ok, true, "import")
	eq(seen.text, text, "text")
	eq(seen.small, -0.00001, "small")
	eq(seen[3].on, true, "on")
	eq(seen[3].off, false, "off")
	eq(next(seen[3].empty), nil, "empty")
end)

test("a burst of aura events shares one read per gap", function()
	local now, reads = 10, 0
	local timers, frame = {}, nil
	_G.GetTime = function() return now end
	_G.C_Timer = { After = function(delay, fn)
		timers[#timers + 1] = { delay = delay, fn = fn }
	end }
	_G.CreateFrame = function()
		frame = { SetScript = function(self, _, fn) self.fire = fn end, RegisterEvent = function() end }
		return frame
	end
	_G.TooltipDataProcessor = { AddTooltipPostCall = function() end }
	_G.Enum = { TooltipDataType = { Item = 0 } }
	local events = setmetatable({
		db = { enabled = true },
		RefreshSnapshot = function() reads = reads + 1 end,
	}, { __index = ns })
	local chunk = assert(loadfile(root .. "/Events.lua"))
	chunk("GearStats", events)

	frame.fire(frame, "UNIT_AURA", "player")
	eq(#timers, 1, "queued")
	eq(timers[1].delay, 0, "a lone event is read next frame")
	timers[1].fn()
	eq(reads, 1, "first read")

	now = 10.1
	for _ = 1, 5 do
		frame.fire(frame, "UNIT_AURA", "player")
	end
	eq(#timers, 2, "the burst arms one timer")
	near(timers[2].delay, 0.15, "at the end of the gap")
	now = 10.25
	timers[2].fn()
	eq(reads, 2, "the last change is read")

	now = 20
	frame.fire(frame, "UNIT_STATS", "player")
	eq(timers[3].delay, 0, "no wait once the gap has passed")
end)

if failed > 0 then
	print(string.format("%d failed, %d passed", failed, passed))
	os.exit(1)
end
print(string.format("%d passed", passed))
