-- Runs the addon against a small imitation of the game: lua5.1 tests/run.lua
-- It checks the addon's own logic. It can't show what the real game allows.
local unpack = unpack or table.unpack
local FILES = { "Phrases.lua", "Bosses.lua", "Core.lua", "Queue.lua", "Moments.lua", "Skin.lua", "Options.lua" }
local SECRET = setmetatable({}, { __tostring = function() return "SECRET" end })

local W -- the state of the imitation game, new for each test

local function widget()
	local w = { scripts = {}, shown = true, text = "" }
	W.widgets[#W.widgets + 1] = w
	return setmetatable(w, { __index = function(_, method)
		if method == "ScrollBar" then return {} end
		if method == "SetScript" then return function(self, n, f) self.scripts[n] = f end end
		if method == "RegisterEvent" then
			return function(_, event)
				if W.unknownEvents[event] then error("unknown event") end
				W.registered[event] = true
			end
		end
		if method == "Hide" then return function(self) self.shown = false end end
		if method == "Show" then return function(self) self.shown = true end end
		if method == "SetShown" then return function(self, v) self.shown = v end end
		if method == "SetPropagateKeyboardInput" then
			return function(self, v) assert(not W.combat, "not allowed in combat"); self.propagates = v end
		end
		if method == "EnableKeyboard" then return function(self) W.keyFrame = self end end
		if method == "SetText" then return function(self, t) self.text = t end end
		if method == "SetChecked" then return function(self, v) self.checked = v end end
		if method == "GetChecked" then return function(self) return self.checked end end
		if method == "SetFocus" then return function(self) self.focus = true end end
		if method == "ClearFocus" then
			return function(self)
				if self.focus == true then self.focus = false; self.scripts.OnEditFocusLost(self) end
			end
		end
		if method == "GetText" then return function(self) return self.text end end
		if method == "CreateFontString" or method == "CreateTexture" then return widget end
		return function() end
	end })
end

local function newWorld(saved)
	W = { now = 1000, timers = {}, sent = {}, registered = {}, unknownEvents = {}, hour = "09",
		clock = 1800000000, party = {}, dead = {}, guild = "Friends", fromKey = false,
		blockUnkeyedGuild = true, blocked = 0, levels = {}, near = {}, printed = {}, widgets = {} }
	local env = setmetatable({}, { __index = _G })
	W.env = env
	env._G = env
	env.NiceToBeNiceDB = saved
	env.UIParent, env.SlashCmdList = widget(), {}
	env.LE_PARTY_CATEGORY_HOME, env.LE_PARTY_CATEGORY_INSTANCE = 1, 2
	env.UNKNOWNOBJECT, env.ERR_GUILD_JOIN_S = "Unknown", "%s has joined the guild."
	env.print = function(t) W.printed[#W.printed + 1] = t end
	env.issecretvalue = function(v) return v == SECRET end
	env.GetTime = function() return W.now end
	env.date = function(f) return f == "%H" and W.hour or "12:34" end
	env.time = function() return W.clock end
	env.CreateFrame = function()
		local w = widget()
		W.eventFrame = W.eventFrame or w
		return w
	end
	local function after(delay, f, every)
		local t = { at = W.now + delay, f = f, every = every }
		t.Cancel = function(self) self.cancelled = true end
		W.timers[#W.timers + 1] = t
		return t
	end
	env.C_Timer = { After = function(d, f) after(d, f) end, NewTicker = function(d, f) return after(d, f, d) end }
	env.InCombatLockdown = function() return W.combat or false end
	env.IsInGuild = function() return W.guild ~= nil end
	env.GetGuildInfo = function() return W.guild end
	env.IsInRaid = function() return W.raid or false end
	env.IsInGroup = function(category)
		if #W.party == 0 then return false end
		if category == 2 then return W.instanceGroup or false end
		if category == 1 then return W.homeParty or not W.instanceGroup end
		return true
	end
	env.GetNumSubgroupMembers = function() return #W.party end
	env.GetNumGroupMembers = function() return #W.party > 0 and #W.party + 1 or 0 end
	-- In a raid the player is raid1.
	local function who(unit)
		if unit == "player" or unit == "raid1" then return "Me" end
		if unit:match("^raid") then return W.party[tonumber(unit:match("%d+")) - 1] end
		return W.party[tonumber(unit:match("%d+"))]
	end
	-- Forever returns the last name where other versions return the realm.
	env.UnitName = function(unit)
		local first, last = (who(unit) or ""):match("^(%S+)%s*(%S*)")
		if first == "Me" then last = "Myself" end
		return first, last ~= "" and last or nil
	end
	env.UnitIsUnit = function(a, b) return who(a) == who(b) end
	env.UnitIsConnected = function() return true end
	env.UnitIsDeadOrGhost = function(unit) return W.dead[who(unit)] or false end
	env.UnitLevel = function(unit) return W.levels[who(unit)] or 20 end
	-- Everybody is far away, unless a test says otherwise.
	env.UnitIsVisible = function(unit) return W.near[who(unit)] or false end
	env.UnitInRange = function(unit)
		if W.rangeUnknown then return false, false end
		return W.near[who(unit)] or false, true
	end
	env.C_SummonInfo = { GetSummonConfirmSummoner = function() return W.summoner end }
	env.hooksecurefunc = function() error("no hooks: they can break the accept button in Forever") end
	env.C_ChatInfo = {
		InChatMessagingLockdown = function() return W.lockdown or false end,
		PerformEmote = function(emote, target)
			assert(not W.lockdown, "emote during lockdown")
			if W.blockAll and not W.fromKey then
				W.blocked = W.blocked + 1
				W.fire("ADDON_ACTION_BLOCKED", "NiceToBeNice", "UNKNOWN()")
				return
			end
			assert(target, "an emote without a target goes to whatever is selected")
			target = target:match("^party%d") and who(target) or target
			W.sent[#W.sent + 1] = { text = emote, channel = "EMOTE", target = target, at = W.now }
			return true
		end,
		SendChatMessage = function(text, channel, _, target)
			assert(channel ~= "WHISPER", "the addon never whispers")
			assert(not W.lockdown, "sent during lockdown")
			if (channel == "GUILD" and W.blockUnkeyedGuild or W.blockAll) and not W.fromKey then
				W.blocked = W.blocked + 1
				W.fire("ADDON_ACTION_BLOCKED", "NiceToBeNice", "UNKNOWN()")
				return
			end
			W.sent[#W.sent + 1] = { text = text, channel = channel, target = target, at = W.now }
		end,
	}
	env.Settings = {
		RegisterCanvasLayoutCategory = function(panel)
			W.panel = panel
			return { GetID = function() return 7 end }
		end,
		RegisterAddOnCategory = function() end,
		OpenToCategory = function(id) W.opened = id end,
	}
	W.fire = function(event, ...)
		if W.registered[event] then W.eventFrame.scripts.OnEvent(W.eventFrame, event, ...) end
	end
	W.key = function()
		if W.keyFrame and W.keyFrame.shown then
			assert(W.keyFrame.propagates, "the player's keys would be swallowed")
			W.fromKey = true
			W.keyFrame.scripts.OnKeyDown()
			W.fromKey = false
		end
	end
	W.wait = function(seconds, withKeys)
		local stop, steps = W.now + seconds, 0
		while W.now < stop - 1e-6 do
			W.now = W.now + 0.25
			for _, t in ipairs({ unpack(W.timers) }) do
				if not t.cancelled and W.now >= t.at then
					steps = steps + 1
					assert(steps < 5000, "timers run away")
					if t.every then t.at = W.now + t.every else t.cancelled = true end
					t.f()
				end
			end
			for i = #W.timers, 1, -1 do if W.timers[i].cancelled then table.remove(W.timers, i) end end
			if withKeys then W.key() end
		end
	end
	return env
end

local function load(saved, prepare)
	local env = newWorld(saved)
	if prepare then prepare(env) end
	local ns = {}
	for _, file in ipairs(FILES) do
		local chunk = assert(loadfile(file))
		setfenv(chunk, env)
		chunk("NiceToBeNice", ns)
	end
	W.fire("ADDON_LOADED", "NiceToBeNice")
	return ns, env
end

-- Logs in without the guild hello getting in the way.
local function start(prepare)
	local ns, env = load(nil, prepare)
	W.fire("PLAYER_ENTERING_WORLD", false, true)
	W.wait(10)
	return ns, env
end

local function join(...)
	W.party = { ... }
	W.fire("GROUP_ROSTER_UPDATE")
end

local function groupOf(...)
	join(...)
	W.wait(15)
	W.sent = {}
end

local function eq(actual, expected, what)
	if actual ~= expected then
		error(("%s: expected %s, got %s"):format(what or "value", tostring(expected), tostring(actual)), 2)
	end
end

local function fromPool(ns, pool, text, name)
	for _, phrase in ipairs(ns.GetPhrases(pool)) do
		if phrase:gsub("{name}", name or "") == text then return true end
	end
	error(("'%s' is not a %s phrase"):format(text, pool), 2)
end

local tests = {}
local function test(name, f) tests[#tests + 1] = { name, f } end

test("guild hello: every 4 hours, matches the hour, needs a key press", function()
	local ns, env = load()
	W.fire("PLAYER_ENTERING_WORLD", true, false)
	W.wait(30)
	eq(#W.sent, 0, "without a key press"); eq(W.blocked, 0, "refused")
	W.wait(5, true)
	eq(#W.sent, 1, "messages"); eq(W.sent[1].channel, "GUILD")
	fromPool(ns, "guildMorning", W.sent[1].text)
	W.wait(3)
	local saved = env.NiceToBeNiceDB
	load(saved); W.fire("PLAYER_ENTERING_WORLD", true, false); W.wait(60, true)
	eq(#W.sent, 0, "login right after")
	local later = W.clock + 4 * 3600
	load(saved); W.clock = later - 1; W.fire("PLAYER_ENTERING_WORLD", true, false); W.wait(60, true)
	eq(#W.sent, 0, "just under 4 hours")
	load(saved); W.clock = later; W.fire("PLAYER_ENTERING_WORLD", false, true); W.wait(60, true)
	eq(#W.sent, 0, "reload after 4 hours"); eq(saved.greeted.Friends, later - 4 * 3600, "cooldown after a reload")
	ns = load(saved); W.clock, W.hour = later, "19"
	W.fire("PLAYER_ENTERING_WORLD", true, false); W.wait(60, true)
	eq(#W.sent, 1, "login after 4 hours"); fromPool(ns, "guildEvening", W.sent[1].text)
	load({ greeted = { Friends = "2027-01-01" } })
	W.fire("PLAYER_ENTERING_WORLD", true, false); W.wait(60, true)
	eq(#W.sent, 1, "with settings saved by 0.1.0")
end)

test("no hello after a reload, or without a guild", function()
	load(); W.fire("PLAYER_ENTERING_WORLD", false, true); W.wait(60, true)
	eq(#W.sent, 0)
	load(); W.guild = nil; W.fire("PLAYER_ENTERING_WORLD", true, false); W.wait(60, true)
	eq(#W.sent, 0)
end)

test("joining a group says hi once, to the right channel", function()
	local ns = start()
	join("Ann"); W.wait(1); join("Ann", "Bob"); W.wait(20)
	eq(#W.sent, 1); eq(W.sent[1].channel, "PARTY"); fromPool(ns, "groupHello", W.sent[1].text)
	start(); W.raid = true; join("Ann", "Bob"); W.wait(20)
	eq(#W.sent, 1); eq(W.sent[1].channel, "RAID")
	start(); W.instanceGroup = true; join("Ann", "Bob"); W.wait(20)
	eq(#W.sent, 1); eq(W.sent[1].channel, "INSTANCE_CHAT")
end)

test("already being in a group at login says nothing", function()
	load(); W.guild = nil
	W.fire("PLAYER_ENTERING_WORLD", true, false); W.wait(3)
	join("Ann", "Bob"); W.wait(40)
	eq(#W.sent, 0)
end)

test("newcomers are welcomed together, and only once", function()
	local ns = start(); groupOf("Ann")
	join("Ann", "Bob"); W.wait(1); join("Ann", "Bob", "Cat"); W.wait(40)
	eq(#W.sent, 1); fromPool(ns, "groupWelcome", W.sent[1].text)
	eq(W.sent[1].text:find("Bob"), nil, "names")
	join("Ann", "Cat"); W.wait(5); join("Ann", "Bob", "Cat"); W.wait(40)
	eq(#W.sent, 1, "after Bob came back")
end)

test("returning to the old party from the dungeon finder welcomes nobody", function()
	start(); groupOf("Ann", "Bob")
	W.homeParty = true -- the game keeps the old party in the background
	W.instanceGroup = true; join("Xen", "Yan"); W.wait(20)
	eq(#W.sent, 1, "hello to the dungeon group"); W.sent = {}
	W.instanceGroup = false; join("Ann", "Bob"); W.wait(20)
	for _, m in ipairs(W.sent) do error("unexpected: " .. m.text) end
end)

test("leaving drops messages meant for that group", function()
	start(); join("Ann"); W.wait(1); join(); W.wait(20)
	eq(#W.sent, 0)
end)

test("last boss: thanks once, after the lockdown", function()
	local ns = start(); groupOf("Ann")
	W.lockdown = true
	W.fire("ENCOUNTER_END", 1, "Edwin VanCleef", 1, 5, 1)
	W.fire("ENCOUNTER_END", 1, "Edwin VanCleef", 1, 5, 1)
	W.wait(20); eq(#W.sent, 0, "during lockdown")
	W.lockdown = false; W.wait(20)
	eq(#W.sent, 1); fromPool(ns, "lastBoss", W.sent[1].text)
end)

test("last boss: found by ID; other bosses and hidden names are ignored", function()
	start(); groupOf("Ann")
	W.fire("ENCOUNTER_END", 1, "Rhahk'Zor", 1, 5, 1)
	W.fire("ENCOUNTER_END", SECRET, SECRET, 1, 5, 1)
	W.wait(20); eq(#W.sent, 0)
	W.fire("ENCOUNTER_END", 3451, "Aufseher", 1, 5, 1); W.wait(20)
	eq(#W.sent, 1)
end)

test("wipes: a boss wipe and a trash wipe, one message each", function()
	local ns = start(); groupOf("Ann", "Bob")
	W.dead = { Me = true, Ann = true, Bob = true }
	W.fire("PLAYER_DEAD"); W.fire("ENCOUNTER_END", 1, "Herod", 1, 5, 0); W.wait(30)
	eq(#W.sent, 1); fromPool(ns, "wipe", W.sent[1].text)
	W.dead = {}; W.wait(120); W.sent = {}
	W.dead = { Me = true }; W.fire("PLAYER_DEAD"); W.wait(5); eq(#W.sent, 0, "others alive")
	W.dead = { Me = true, Ann = true, Bob = true }; W.wait(20); eq(#W.sent, 1, "all dead")
end)

test("a boss that resets with nobody dead is not a wipe", function()
	start(); groupOf("Ann"); W.fire("ENCOUNTER_END", 1, "Herod", 1, 5, 0); W.wait(30)
	eq(#W.sent, 0)
end)

test("resurrection: thanks after accepting, /thank for strangers", function()
	local ns = start(); groupOf("Ann")
	W.dead = { Me = true }
	W.fire("RESURRECT_REQUEST", "Ann"); W.wait(3); eq(#W.sent, 0)
	W.dead = {}; W.fire("PLAYER_ALIVE"); W.wait(15)
	eq(#W.sent, 1); eq(W.sent[1].channel, "PARTY"); fromPool(ns, "resurrect", W.sent[1].text, "Ann")
	W.sent = {}
	W.fire("RESURRECT_REQUEST", "Zed-Realm"); W.fire("PLAYER_ALIVE"); W.wait(15)
	eq(#W.sent, 1); eq(W.sent[1].channel, "EMOTE"); eq(W.sent[1].text, "THANK"); eq(W.sent[1].target, "Zed-Realm")
	join(); W.wait(3); W.sent = {}
	W.fire("RESURRECT_REQUEST", "Zed"); W.fire("PLAYER_ALIVE"); W.wait(15)
	eq(#W.sent, 1, "alone"); eq(W.sent[1].channel, "EMOTE")
	W.sent = {}
	W.fire("RESURRECT_REQUEST", "Ann"); W.wait(100); W.fire("PLAYER_UNGHOST"); W.wait(15)
	eq(#W.sent, 0, "ran back long after")
end)

test("ding: congratulates others, not me, not twice, not lookalikes", function()
	local ns = start()
	for _, text in ipairs({ "wedding tomorrow", "finding a group", "looking for |Hitem:1|h[Ding Bell]|h", "hello" }) do
		W.fire("CHAT_MSG_GUILD", text, "Ann-Realm")
	end
	W.fire("CHAT_MSG_GUILD", "ding!", "Me")
	W.fire("CHAT_MSG_GUILD", "ding!", "Me Myself"); W.fire("CHAT_MSG_GUILD", "ding!", "Me Myself-Realm")
	W.fire("CHAT_MSG_GUILD", SECRET, "Ann-Realm")
	W.wait(10, true); eq(#W.sent, 0)
	W.fire("CHAT_MSG_GUILD", "DING 20!!", "Ann-Realm"); W.fire("CHAT_MSG_GUILD", "diiing", "Ann-Realm")
	W.wait(20, true)
	eq(#W.sent, 1); fromPool(ns, "ding", W.sent[1].text, "Ann")
end)

test("first and last names: greets by first name, tells namesakes apart", function()
	local ns = start(); groupOf("Ann Smith")
	for _, pool in ipairs({ "groupWelcome", "guildWelcome" }) do
		for _, phrase in ipairs(ns.DEFAULT_PHRASES[pool]) do assert(not phrase:find("{name}"), phrase) end
		ns.SetPhrases(pool, "hi {name}") -- players can still add it
	end
	join("Ann Smith", "Ann Jones"); W.wait(40)
	eq(#W.sent, 1); fromPool(ns, "groupWelcome", W.sent[1].text, "Ann")
	W.sent = {}
	W.fire("RESURRECT_REQUEST", "Ann Jones"); W.fire("PLAYER_ALIVE"); W.wait(15)
	eq(W.sent[1].channel, "PARTY"); fromPool(ns, "resurrect", W.sent[1].text, "Ann")
	W.sent = {}
	W.fire("RESURRECT_REQUEST", "Ann Brown"); W.fire("PLAYER_ALIVE"); W.wait(15)
	eq(W.sent[1].channel, "EMOTE"); eq(W.sent[1].target, "Ann Brown")
	ns.SetPhrases("ding", "gz {name}"); W.sent = {}
	W.fire("CHAT_MSG_SYSTEM", "Dan Hill has joined the guild."); W.fire("CHAT_MSG_GUILD", "ding", "Me Other"); W.wait(20, true)
	eq(#W.sent, 2)
	table.sort(W.sent, function(a, b) return a.text:find("Me") == nil and b.text:find("Me") ~= nil end)
	fromPool(ns, "guildWelcome", W.sent[1].text, "Dan"); fromPool(ns, "ding", W.sent[2].text, "Me")
end)

test("hellos and welcomes never address everyone", function()
	local ns = start()
	for _, pool in ipairs({ "groupHello", "groupWelcome", "guildWelcome", "guildMorning", "guildAfternoon", "guildEvening", "guildNight" }) do
		for _, phrase in ipairs(ns.DEFAULT_PHRASES[pool]) do
			assert(not (phrase:find("every") or phrase:find("%f[%a]all%f[%A]")), phrase)
		end
	end
end)

test("guild joins and achievements", function()
	local ns = start()
	W.fire("CHAT_MSG_SYSTEM", "Dan has joined the guild."); W.fire("CHAT_MSG_SYSTEM", "Dan has come online.")
	W.wait(15, true); eq(#W.sent, 1); fromPool(ns, "guildWelcome", W.sent[1].text, "Dan")
	W.sent = {}
	W.fire("CHAT_MSG_GUILD_ACHIEVEMENT", "%s has earned...", "Eve"); W.wait(15, true)
	eq(#W.sent, 1); fromPool(ns, "guildAchievement", W.sent[1].text, "Eve")
end)

test("loads on a client without the achievement event", function()
	start(function() W.unknownEvents.CHAT_MSG_GUILD_ACHIEVEMENT = true end)
	eq(W.registered.CHAT_MSG_GUILD_ACHIEVEMENT, nil)
	eq(W.registered.CHAT_MSG_SYSTEM, true)
end)

test("a refused group message is retried once with a key press", function()
	start(); W.blockAll = true; join("Ann"); W.wait(15)
	eq(W.blocked, 1); eq(#W.sent, 0)
	W.wait(5, true); eq(#W.sent, 1)
end)

test("the key listener isn't created during combat", function()
	start(); W.combat = true; W.fire("CHAT_MSG_GUILD", "ding", "Ann"); W.wait(15, true)
	eq(#W.sent, 0); W.combat = false; W.wait(5, true); eq(#W.sent, 1)
	W.wait(2); eq(W.keyFrame.shown, false, "listener after sending")
end)

test("messages keep a gap, and stale ones are dropped", function()
	start()
	for _, n in ipairs({ "A", "B", "C" }) do W.fire("CHAT_MSG_GUILD", "ding", n) end
	W.wait(20, true); eq(#W.sent, 3)
	for i = 2, 3 do assert(W.sent[i].at - W.sent[i - 1].at >= 2, "too close together") end
	W.fire("CHAT_MSG_GUILD", "ding", "D"); W.wait(400); W.wait(5, true); eq(#W.sent, 3, "stale")
end)

test("switches: one moment, and the whole addon", function()
	local ns = start(); ns.db.moments.groupHello = false; join("Ann"); W.wait(20); eq(#W.sent, 0)
	ns = start(); ns.db.enabled = false; W.fire("CHAT_MSG_GUILD", "ding", "Ann"); W.wait(20, true); eq(#W.sent, 0)
end)

test("phrases: no repeats, edits kept, 'ding' refused for the guild", function()
	local ns = start()
	local last
	for _ = 1, 200 do
		local phrase = ns.PickPhrase("groupHello")
		assert(phrase ~= last, "repeated"); last = phrase
	end
	local kept, refused = ns.SetPhrases("ding", "  yay {name}  \n\nnice ding {name}\n")
	eq(kept, 1); eq(refused, 1); eq(ns.PickPhrase("ding", "100%Ann"), "yay 100%Ann"); eq(ns.PickPhrase("ding"), "yay")
	ns.SetPhrases("ding", ""); eq(ns.GetPhrases("ding"), ns.DEFAULT_PHRASES.ding)
end)

test("built-in phrases can't set off another copy of the addon", function()
	local ns = start()
	for pool, phrases in pairs(ns.DEFAULT_PHRASES) do
		for _, phrase in ipairs(phrases) do assert(not ns.SaysDing(phrase), pool .. ": " .. phrase) end
	end
end)

test("options panel and commands run", function()
	local _, env = start()
	local run = env.SlashCmdList.NICETOBENICE
	run(""); eq(W.opened, 7)
	for _, c in ipairs({ "help", "status", "debug", "test lastboss", "test", "say groupHello", "say guildHello", "off", "on" }) do run(c) end
	W.wait(15, true); eq(#W.sent, 1, "say guildHello")
end)

-- The nth button with this text.
local function click(text, n)
	for _, w in ipairs(W.widgets) do
		if w.text == text and w.scripts.OnClick then
			n = (n or 1) - 1
			if n == 0 then return w.scripts.OnClick(w) end
		end
	end
	error("no button: " .. text)
end

test("options: editing words saves to the right message", function()
	local ns = start()
	W.panel.scripts.OnShow()
	local editor
	for _, w in ipairs(W.widgets) do if w.scripts.OnCursorChanged then editor = w end end
	local function type_(text)
		editor:SetFocus(); editor:SetText(text); editor.scripts.OnTextChanged(editor, true)
	end
	click("Change words", 1); type_("yo\n\nsup")
	click("Back"); eq(table.concat(ns.GetPhrases("groupHello"), ","), "yo,sup")
	click("Change words", 7); type_("morning!"); click("Night")
	eq(ns.GetPhrases("guildMorning")[1], "morning!"); eq(ns.db.phrases.guildNight, nil)
	eq(editor.text, table.concat(ns.DEFAULT_PHRASES.guildNight, "\n"), "night words shown")
	click("Morning"); click("Restore original words"); eq(ns.db.phrases.guildMorning, nil)
	click("Back"); click("Change words", 8); type_("nice ding\ngz"); click("Back")
	eq(table.concat(ns.GetPhrases("ding"), ","), "gz")
end)

test("options: the switches change what is said", function()
	local ns = start()
	W.panel.scripts.OnShow()
	local boxes = {}
	for _, w in ipairs(W.widgets) do
		if rawget(w, "checked") ~= nil then boxes[#boxes + 1] = w end
	end
	eq(#boxes, 12, "switches")
	boxes[1].checked = false; boxes[1].scripts.OnClick(boxes[1]); eq(ns.db.enabled, false)
	boxes[2].checked = false; boxes[2].scripts.OnClick(boxes[2]); eq(ns.db.moments.groupHello, false)
	eq(ns.db.moments.groupWelcome, nil)
	eq(ns.Example(ns.MOMENT_BY_KEY.groupHello), "/wave, or in chat if nobody is near: hi")
	eq(ns.Example(ns.MOMENT_BY_KEY.summon), "/thank")
end)

-- Stands in for EllesmereUI, with the signatures from its skinning guide.
local function fakeEllesmere(env, calls)
	local S = { accent = { 0.1, 0.8, 0.6 }, font = "Fonts\\Naowh.ttf" }
	local function count(kind)
		return function(object)
			assert(type(object) == "table", kind .. " needs a frame")
			calls[kind] = (calls[kind] or 0) + 1
		end
	end
	S.Panel, S.Button, S.Checkbox, S.ScrollBar = count("Panel"), count("Button"), count("Checkbox"), count("ScrollBar")
	S.Font = function(text, r) text.fontPath, text.red = S.font, r end
	S.GetAccentColor = function() return unpack(S.accent) end
	S.GetFont = function() return S.font, "OUTLINE" end
	S.OnLooksChanged = function(f) S.changed = f end
	env.CreateFont = function(name)
		local font = { name = name }
		function font:SetFont(path) self.path = path end
		function font:SetTextColor(r) self.red = r end
		calls[name] = font
		return font
	end
	env.EllesmereUI = { RegisterSkin = function(name, f) calls.name, calls.run = name, f end }
	return S
end

test("EllesmereUI: every part is skinned, and follows the font and accent", function()
	local calls, S = {}, nil
	local ns = start(function(env) S = fakeEllesmere(env, calls) end)
	eq(calls.name, "NiceToBeNice")
	calls.run(S); W.panel.scripts.OnShow()
	eq(calls.Checkbox, 12); eq(calls.Button, 17, "buttons"); eq(calls.Panel, 2)
	for _, label in ipairs(ns.optionParts.labels) do eq(label.text.fontPath, S.font, "font") end
	eq(calls.NiceToBeNiceButtonFont.path, S.font); eq(calls.NiceToBeNiceChosenFont.red, 0.1)
	S.accent, S.font = { 0.9, 0, 0 }, "Other.ttf"; S.changed()
	eq(calls.NiceToBeNiceChosenFont.red, 0.9); eq(calls.NiceToBeNiceEditorFont.path, "Other.ttf")
	eq(ns.optionParts.labels[1].text.red, 0.9, "title color")
end)

test("EllesmereUI: turned off for this addon, nothing changes", function()
	local calls = {}
	local ns = start(function(env) fakeEllesmere(env, calls) end)
	W.panel.scripts.OnShow() -- EllesmereUI never ran the skin
	eq(calls.Panel, nil); eq(ns.StyleTab, nil)
end)

test("summons: /thank on arrival, not before, and not when declined", function()
	start(); groupOf("Ann Smith", "Bob Hill")
	W.summoner = "Ann Smith"
	W.fire("CONFIRM_SUMMON"); W.fire("CONFIRM_SUMMON"); W.wait(20); eq(#W.sent, 0, "before accepting")
	W.near["Ann Smith"] = true; W.wait(3)
	eq(#W.sent, 1); eq(W.sent[1].channel, "EMOTE"); eq(W.sent[1].target, "Ann Smith")
	W.sent, W.near = {}, {}
	W.fire("CONFIRM_SUMMON"); W.wait(150); W.near["Ann Smith"] = true; W.wait(20); eq(#W.sent, 0, "declined")
	W.summoner = SECRET; W.fire("CONFIRM_SUMMON"); W.summoner = nil; W.fire("CONFIRM_SUMMON"); W.wait(20)
	eq(#W.sent, 0, "hidden or no summoner")
end)

test("group level-ups: one grats, only for a real level-up", function()
	local ns = start(); W.levels["Ann Smith"] = 20; groupOf("Ann Smith")
	W.fire("UNIT_LEVEL", "party1"); W.fire("UNIT_LEVEL", "player"); W.fire("UNIT_LEVEL", "target"); W.wait(15)
	eq(#W.sent, 0, "level only became known")
	W.levels["Ann Smith"] = 21; W.fire("UNIT_LEVEL", "party1"); W.fire("UNIT_LEVEL", "party1"); W.wait(15)
	eq(#W.sent, 1); eq(W.sent[1].channel, "PARTY"); fromPool(ns, "groupDing", W.sent[1].text, "Ann")
	W.wait(60); W.levels["Ann Smith"] = SECRET; W.fire("UNIT_LEVEL", "party1"); W.wait(15); eq(#W.sent, 1, "hidden level")
	W.levels["Bob"] = 30; join("Ann Smith", "Bob"); W.fire("UNIT_LEVEL", "party2"); W.wait(40)
	for i = 2, #W.sent do fromPool(ns, "groupWelcome", W.sent[i].text) end
end)

test("quiet mode: silent for an hour, across a login, then back", function()
	local ns, env = start(); W.panel.scripts.OnShow()
	W.fire("CHAT_MSG_GUILD", "ding", "Ann"); W.wait(1)
	click("Quiet for an hour"); W.wait(20, true); eq(#W.sent, 0, "already waiting")
	local saved, later = env.NiceToBeNiceDB, W.clock + 3600
	load(saved); W.clock = later - 1; W.fire("PLAYER_ENTERING_WORLD", false, true); W.wait(10)
	join("Ann"); W.wait(20); eq(#W.sent, 0, "after a login")
	load(saved); W.clock = later; W.fire("PLAYER_ENTERING_WORLD", false, true); W.wait(10)
	join("Ann"); W.wait(20); eq(#W.sent, 1, "an hour later")
	ns, env = start()
	env.SlashCmdList.NICETOBENICE("quiet"); eq(ns.IsEnabled("ding"), false)
	W.panel.scripts.OnShow(); click("End quiet"); eq(ns.IsEnabled("ding"), true)
end)

-- What was sent, as "CHANNEL text target", without the phrases.
local function emotes()
	local list = {}
	for _, m in ipairs(W.sent) do
		list[#list + 1] = m.channel == "EMOTE" and (m.text .. " " .. m.target) or m.channel
	end
	return table.concat(list, ",")
end

test("emotes: used at once when somebody is near, and then no message", function()
	start(); W.near = { Ann = true }; join("Ann", "Bob"); W.wait(2)
	eq(emotes(), "WAVE none", "joining"); W.wait(40); eq(#W.sent, 1)
	W.sent, W.near = {}, { Cat = true }; join("Ann", "Bob", "Cat"); W.wait(2)
	eq(emotes(), "WAVE none", "newcomer near"); W.wait(40); W.sent = {}
	W.near = { Ann = true }; join("Ann", "Bob", "Cat", "Dan"); W.wait(50)
	eq(emotes(), "PARTY", "newcomer far, others near"); W.sent = {}
	W.levels.Ann = 21; W.fire("UNIT_LEVEL", "party1"); W.wait(2); eq(emotes(), "CONGRATULATE Ann"); W.wait(20)
	W.fire("CHAT_MSG_GUILD", "ding", "Ann"); W.wait(20, true); eq(#W.sent, 1, "same level-up, guild chat")
	W.sent = {}
	W.fire("RESURRECT_REQUEST", "Ann"); W.fire("PLAYER_ALIVE"); W.wait(2); eq(emotes(), "THANK Ann"); W.wait(20); eq(#W.sent, 1)
	W.sent = {}
	W.lockdown = true; W.fire("ENCOUNTER_END", 3451, "x", 1, 5, 1); W.wait(5); eq(#W.sent, 0)
	W.lockdown = false; W.wait(2); eq(#W.sent, 1); eq(W.sent[1].channel, "EMOTE"); eq(W.sent[1].target, "none")
	W.wait(20); eq(#W.sent, 1)
	W.sent, W.dead = {}, { Me = true, Ann = true, Bob = true, Cat = true, Dan = true }
	W.fire("PLAYER_DEAD"); W.wait(20); eq(emotes(), "PARTY", "wipe")
end)

test("emotes: guild moments, only for group members who are near", function()
	start(); groupOf("Ann", "Bob"); W.near = { Ann = true }
	W.fire("CHAT_MSG_GUILD", "ding", "Ann"); W.fire("CHAT_MSG_GUILD", "ding", "Bob"); W.fire("CHAT_MSG_GUILD", "ding", "Zed")
	W.wait(3); eq(emotes(), "CONGRATULATE Ann", "no key press needed")
	W.wait(20, true); eq(emotes(), "CONGRATULATE Ann,GUILD,GUILD")
end)

test("emotes: somebody who comes near while a message waits", function()
	start(); join("Ann"); W.wait(4); eq(#W.sent, 0); W.near = { Ann = true }; W.wait(1)
	eq(emotes(), "WAVE none"); W.wait(30); eq(#W.sent, 1)
end)

test("emotes: a refused one is retried with a key press, never as a message", function()
	start(); W.blockAll, W.near = true, { Ann = true }; join("Ann"); W.wait(20); eq(W.blocked, 1)
	W.wait(3, true); eq(emotes(), "WAVE none"); W.wait(30, true); eq(#W.sent, 1)
end)

test("emotes: when the game won't tell the range, being visible counts", function()
	start(); W.rangeUnknown, W.near = true, { Ann = true }; join("Ann"); W.wait(2); eq(emotes(), "WAVE none")
end)

test("chat messages wait 7 to 13 seconds after the event", function()
	for _ = 1, 30 do
		start(); groupOf("Ann"); local at = W.now
		W.fire("ENCOUNTER_END", 3451, "x", 1, 5, 1); W.wait(15)
		local delay = W.sent[1].at - at
		assert(delay >= 7 and delay <= 14, "waited " .. delay)
	end
end)

local failed = 0
for _, t in ipairs(tests) do
	local ok, err = pcall(t[2])
	if not ok then failed = failed + 1 end
	print((ok and "ok    " or "FAIL  ") .. t[1] .. (ok and "" or "\n      " .. tostring(err)))
end
print(("%d of %d tests passed"):format(#tests - failed, #tests))
if failed > 0 then error("tests failed", 0) end
