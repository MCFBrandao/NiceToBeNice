local _, ns = ...
local Clean = ns.Clean

local HOME, INSTANCE = LE_PARTY_CATEGORY_HOME or 1, LE_PARTY_CATEGORY_INSTANCE or 2

-- True the first time a key is seen, then false until `seconds` have passed.
local seen = {}
local function firstTime(key, seconds)
	local now = GetTime()
	if seen[key] and now - seen[key] < seconds then return false end
	seen[key] = now
	return true
end

-- Guild hello ---------------------------------------------------------------

local function guildHelloPool()
	local hour = tonumber(date("%H"))
	if hour >= 5 and hour < 12 then return "guildMorning" end
	if hour >= 12 and hour < 18 then return "guildAfternoon" end
	if hour >= 18 and hour < 22 then return "guildEvening" end
	return "guildNight"
end
ns.GuildHelloPool = guildHelloPool

local GUILD_HELLO_COOLDOWN = 4 * 60 * 60

-- The guild's name can take a few seconds to arrive after logging in.
local function tryGuildHello(attemptsLeft)
	if not IsInGuild() and attemptsLeft <= 0 then return end
	local guild = IsInGuild() and Clean((GetGuildInfo("player")))
	if not guild then
		if attemptsLeft > 0 then
			C_Timer.After(5, function() tryGuildHello(attemptsLeft - 1) end)
		end
		return
	end
	-- Version 0.1.0 saved the day as text here, which no longer counts.
	local last = ns.db.greeted[guild]
	if type(last) == "number" and time() - last < GUILD_HELLO_COOLDOWN then return end
	ns.Say("guildHello", {
		where = "GUILD",
		pool = guildHelloPool,
		keepFor = 900,
		onSent = function() ns.db.greeted[guild] = time() end,
	})
end

-- Group: hello and welcome --------------------------------------------------

local wasIn = {}         -- [party category] = true while in such a group
local known = {}         -- names of the current group members
local settleUntil = 0    -- until then, members are learned but not welcomed
local loginUntil = 0     -- until then, a group is one we were already in
local lastWelcome = -60
local scanPending = false
local scanRoster

local function scheduleScan(delay)
	if scanPending then return end
	scanPending = true
	C_Timer.After(delay, function()
		scanPending = false
		scanRoster()
	end)
end

-- Calls visit(unit) for every group member except the player.
local function eachMember(visit)
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			local unit = "raid" .. i
			if not Clean(UnitIsUnit(unit, "player")) then visit(unit) end
		end
	else
		for i = 1, GetNumSubgroupMembers() do visit("party" .. i) end
	end
end

local function readRoster()
	local names, complete = {}, true
	eachMember(function(unit)
		local name, lastName = UnitName(unit)
		name, lastName = Clean(name), Clean(lastName)
		if not name or name == UNKNOWNOBJECT then
			complete = false
		else
			names[ns.NameKey(name, lastName)] = true
		end
	end)
	return names, complete
end

local function welcome(names)
	-- People who join close together share one message, which names nobody.
	local entry = ns.FindQueued("groupWelcome")
	if entry and entry.names then
		for _, name in ipairs(names) do entry.names[#entry.names + 1] = name end
		entry.name = nil
		return
	end
	entry = ns.Say("groupWelcome", {
		where = "GROUP",
		name = #names == 1 and names[1] or nil,
		notBefore = lastWelcome + 30,
		onSent = function() lastWelcome = GetTime() end,
	})
	if entry then entry.names = names end
end

function scanRoster()
	local now = GetTime()
	local startingUp = now < loginUntil
	local joined, changed = false, false
	for _, category in ipairs({ HOME, INSTANCE }) do
		local isIn = IsInGroup(category) and true or false
		if isIn ~= (wasIn[category] or false) then
			wasIn[category] = isIn
			changed = true
			joined = joined or isIn
		end
	end

	if not (wasIn[HOME] or wasIn[INSTANCE]) then
		ns.ClearGroupMessages()
		known = {}
		return
	end
	if changed then
		-- Either a new group, or back to the old one after a dungeon finder run.
		ns.ClearGroupMessages()
		settleUntil = math.max(settleUntil, now + 6)
		if joined and not startingUp then ns.Say("groupHello", { where = "GROUP" }) end
	end

	local names, complete = readRoster()
	local newcomers = {}
	for name in pairs(names) do
		if not known[name] and now >= settleUntil and firstTime("welcome:" .. name, 600) then
			newcomers[#newcomers + 1] = ns.FirstName(name)
		end
	end
	if complete or now < settleUntil then
		known = names
	else -- keep members whose name is briefly unavailable
		for name in pairs(names) do known[name] = true end
	end
	if #newcomers > 0 then welcome(newcomers) end
	if now < settleUntil then
		-- One last look before newcomers count, for names that were still loading.
		if settleUntil - now > 1 then C_Timer.After(settleUntil - now - 0.5, scanRoster) end
	elseif not complete and firstTime("rescan", 5) then
		scheduleScan(2)
	end
end

ns.On("GROUP_ROSTER_UPDATE", function() scheduleScan(0.5) end)

ns.On("PLAYER_ENTERING_WORLD", function(isInitialLogin, isReload)
	local now = GetTime()
	-- Names are unreliable right after a loading screen.
	settleUntil = math.max(settleUntil, now + 6)
	if isInitialLogin or isReload then
		loginUntil = now + 8
		settleUntil = loginUntil
	end
	scheduleScan(1)
	if isInitialLogin then
		C_Timer.After(8, function() tryGuildHello(6) end)
	end
end)

-- Wipes ---------------------------------------------------------------------

-- "all", "some" or "none" of the connected group members are dead, or nil when
-- the game does not say.
local function deadMembers()
	local dead, alive, unreadable = 0, 0, false
	local function count(unit)
		local connected, isDead = UnitIsConnected(unit), UnitIsDeadOrGhost(unit)
		if issecretvalue and (issecretvalue(connected) or issecretvalue(isDead)) then
			unreadable = true
		elseif connected then
			if isDead then dead = dead + 1 else alive = alive + 1 end
		end
	end
	count("player")
	eachMember(count)
	if unreadable then return nil end
	if alive == 0 then return "all" end
	return dead > 0 and "some" or "none"
end

local function onWipe()
	if IsInGroup() and GetNumGroupMembers() > 1 and firstTime("wipe", 90) then
		ns.Say("wipe", { where = "GROUP" })
	end
end

-- Wipes away from a boss: once the player is dead, watch the others for a while.
local watching = false
local function watchForWipe(checksLeft)
	if checksLeft <= 0 or not IsInGroup() or not Clean(UnitIsDeadOrGhost("player")) then
		watching = false
		return
	end
	if deadMembers() == "all" then
		watching = false
		onWipe()
		return
	end
	C_Timer.After(2, function() watchForWipe(checksLeft - 1) end)
end

ns.On("PLAYER_DEAD", function()
	if watching or not IsInGroup() then return end
	watching = true
	watchForWipe(30)
end)

-- Boss fights ---------------------------------------------------------------

ns.On("ENCOUNTER_END", function(encounterID, encounterName, _, _, success)
	encounterID, encounterName, success = Clean(encounterID), Clean(encounterName), Clean(success)
	ns.Debug(("boss fight over: %s (ID %s), success %s"):format(
		tostring(encounterName), tostring(encounterID), tostring(success)))
	if success == 1 or success == true then
		if IsInGroup() and ns.IsFinalBoss(encounterID, encounterName) and firstTime("lastBoss", 120) then
			ns.Say("lastBoss", { where = "GROUP", keepFor = 300 })
		end
	elseif success == 0 or success == false then
		-- A boss that resets because everyone ran away is not a wipe.
		if deadMembers() ~= "none" then onWipe() end
	end
end)

-- Resurrection and summons --------------------------------------------------

-- Accepting either one is noticed from what happens next. Hooking the game's own
-- accept functions is avoided on purpose: other addon authors found that such
-- hooks can break the accept button in Forever.

-- The unit of a group member, by full name or, if that is all the game gave, by
-- first name.
local function findMember(name)
	local found
	eachMember(function(unit)
		local first, last = UnitName(unit)
		first, last = Clean(first), Clean(last)
		if first and (name == first or ns.NameKey(name) == ns.NameKey(first, last)) then
			found = found or unit
		end
	end)
	return found
end

local offer -- { name = who offered the last resurrection, expiresAt }

ns.On("RESURRECT_REQUEST", function(name)
	offer = { name = Clean(name), expiresAt = GetTime() + 90 }
end)

local function onAlive()
	if not offer or Clean(UnitIsDeadOrGhost("player")) then return end
	local name, expired = offer.name, GetTime() > offer.expiresAt
	offer = nil
	if expired then return end
	if IsInGroup() and (not name or findMember(name)) then
		ns.Say("resurrect", { where = "GROUP", name = ns.FirstName(name), keepFor = 300 })
	elseif name then
		-- Strangers can't see group chat, so they get the game's own /thank.
		ns.Say("resurrect", { where = "EMOTE", emote = "THANK", target = name })
	end
end
ns.On("PLAYER_ALIVE", onAlive)
ns.On("PLAYER_UNGHOST", onAlive)
ns.On("PLAYER_DEAD", function() offer = nil end)

-- True when the player is near enough to see this group member.
local function isNear(name)
	local unit = findMember(name)
	return unit ~= nil and Clean(UnitIsVisible(unit)) == true
end

local summoner -- who the player may be on the way to

-- The summon worked once the summoner, who was far away, is close by.
local function watchForArrival(name, checksLeft)
	if summoner ~= name then return end
	if isNear(name) then
		summoner = nil
		ns.Say("summon", { where = "EMOTE", emote = "THANK", target = name })
	elseif checksLeft > 0 then
		C_Timer.After(2, function() watchForArrival(name, checksLeft - 1) end)
	else
		summoner = nil
	end
end

ns.On("CONFIRM_SUMMON", function()
	local name = C_SummonInfo and Clean(C_SummonInfo.GetSummonConfirmSummoner())
	if not name or name == summoner or isNear(name) then return end
	summoner = name
	watchForArrival(name, 65) -- a summon can be accepted for two minutes
end)

-- Level-ups in the group ----------------------------------------------------

local levels = {} -- [name] = the last level seen

local function readLevel(unit)
	local first, last = UnitName(unit)
	first, last = Clean(first), Clean(last)
	local level = Clean(UnitLevel(unit))
	if not first or first == UNKNOWNOBJECT or not level or level <= 0 then return end
	local name = ns.NameKey(first, last)
	local before = levels[name]
	levels[name] = level
	return name, before, level
end

ns.On("GROUP_ROSTER_UPDATE", function()
	if IsInGroup() then eachMember(readLevel) else levels = {} end
end)

-- This also fires when a level merely becomes known, such as for a new member.
ns.On("UNIT_LEVEL", function(unit)
	unit = Clean(unit)
	if not unit or not (unit:match("^party%d+$") or unit:match("^raid%d+$")) then return end
	if Clean(UnitIsUnit(unit, "player")) then return end
	local name, before, level = readLevel(unit)
	if name and before and level > before and firstTime("groupDing:" .. name, 60) then
		ns.Say("groupDing", { where = "GROUP", name = ns.FirstName(name) })
	end
end)

-- Guild chat ----------------------------------------------------------------

local function congratulate(moment, sender)
	if not sender or ns.IsMe(sender) then return end
	if firstTime(moment .. ":" .. sender, 60) then
		ns.Say(moment, { where = "GUILD", name = ns.FirstName(sender), keepFor = 300 })
	end
end

ns.On("CHAT_MSG_GUILD", function(text, sender)
	text, sender = Clean(text), Clean(sender)
	if text and ns.SaysDing(text) then congratulate("ding", sender) end
end)

-- Sources disagree on whether Forever sends this one.
ns.On("CHAT_MSG_GUILD_ACHIEVEMENT", function(_, sender)
	congratulate("guildAchievement", Clean(sender))
end)

-- "%s has joined the guild." turned into a pattern that captures the name.
local joinPattern = ERR_GUILD_JOIN_S and "^" .. ERR_GUILD_JOIN_S
	:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%s", "(.+)") .. "$"

ns.On("CHAT_MSG_SYSTEM", function(text)
	text = Clean(text)
	local name = joinPattern and text and text:match(joinPattern)
	if name and not ns.IsMe(name) and firstTime("guildWelcome:" .. name, 60) then
		ns.Say("guildWelcome", { where = "GUILD", name = ns.FirstName(name), keepFor = 300 })
	end
end)
