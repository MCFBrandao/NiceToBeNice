local ADDON, ns = ...

-- Every message goes through this queue, which decides when it may be sent.
--  * An emote comes first: if the moment has one and the players it is for are
--    near enough to see it, it is done at once and nothing is said.
--  * Otherwise a chat message goes out 7 to 13 seconds after the event. If the
--    players come near while it waits, they get the emote instead.
--  * There is a gap between any two.
--  * Forever refuses addon chat during boss fights ("chat lockdown"), so
--    messages wait until it ends.
--  * Forever refuses guild chat that an addon sends without a key press, so
--    guild messages go out with the player's next key press.
--  * A message that waited too long is dropped: a late "hi" is worse than none.

local MIN_GAP = 2
local MIN_DELAY, MAX_DELAY = 7, 13

local queue = {}
ns.queue = queue
local lastSentAt = -MIN_GAP
local lastSent -- kept briefly, in case the game reports it as blocked
local ticker, keyFrame

local function groupChannel()
	if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
	if IsInRaid() then return "RAID" end
	if IsInGroup() then return "PARTY" end
end

local function inLockdown()
	local check = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
	return check ~= nil and check() == true
end

local function sendChat(text, chatType)
	local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
	send(text, chatType)
end

-- One of the game's own emotes, such as /thank, aimed at a player. Forever asks
-- for a key press for /say, /yell and written emotes, but not for these.
local function performEmote(emote, target)
	local perform = C_ChatInfo and C_ChatInfo.PerformEmote or DoEmote
	perform(emote, target)
end

local function channelFor(entry)
	if entry.where == "GUILD" then return IsInGuild() and "GUILD" or nil end
	return groupChannel()
end

-- Who to aim the entry's emote at, or nil when nobody would see it. "none" keeps
-- the game from aiming it at whatever the player has selected.
local function emoteTarget(entry)
	if not entry.emotes then return nil end
	if entry.stranger then return entry.stranger end
	if entry.people then
		for _, name in ipairs(entry.people) do
			local unit = ns.NearMember(name)
			if unit then return entry.aimed and #entry.people == 1 and unit or "none" end
		end
	elseif entry.where == "GROUP" and ns.AnyoneNear() then
		return "none"
	end
end

-- What can be done with the entry now: "EMOTE" and its target, "CHAT", or nil.
-- The last value says whether it takes a key press.
local function nextStep(entry, now)
	if now < entry.notBefore then return nil end
	local target = emoteTarget(entry)
	if target then return "EMOTE", target, entry.retried or false end
	if now < entry.readyAt or entry.stranger then return nil end
	return "CHAT", nil, entry.retried or entry.where == "GUILD"
end

local function removeAt(index)
	return table.remove(queue, index)
end

local function dropExpired(now)
	for i = #queue, 1, -1 do
		if now >= queue[i].expiresAt then
			ns.Debug("dropped, waited too long: " .. queue[i].moment)
			removeAt(i)
		end
	end
end

local function sendAt(index, kind, target)
	local entry = removeAt(index)
	local channel = kind == "EMOTE" and kind or channelFor(entry)
	if not channel or not (entry.forced or ns.IsEnabled(entry.moment)) then return end
	local text
	if kind == "EMOTE" then
		text = entry.emotes[math.random(#entry.emotes)]
	else
		local pool = type(entry.pool) == "function" and entry.pool() or entry.pool
		text = ns.PickPhrase(pool,
			entry.people and #entry.people == 1 and ns.FirstName(entry.people[1]) or nil)
		if not text then return end
	end
	lastSentAt = GetTime()
	lastSent = entry
	entry.sentAt = lastSentAt
	ns.Debug(("sending to %s: %s"):format(channel, text))
	if kind == "EMOTE" then
		performEmote(text, target)
	else
		sendChat(text:sub(1, 255), channel)
	end
	if entry.onSent then
		-- A refused message is only reported afterwards, so wait before counting it.
		C_Timer.After(1.5, function()
			if not entry.blocked then entry.onSent() end
		end)
	end
end

-- Sends the first entry that is due. fromKey says that a key press is behind this
-- call, which is the only time that guild messages may go out.
local function process(fromKey)
	local now = GetTime()
	dropExpired(now)
	if now - lastSentAt < MIN_GAP or inLockdown() then return end
	for i, entry in ipairs(queue) do
		local kind, target, needsKey = nextStep(entry, now)
		if kind and needsKey == fromKey then
			sendAt(i, kind, target)
			return
		end
	end
end

local function wantsKey()
	local now = GetTime()
	for _, entry in ipairs(queue) do
		local kind, _, needsKey = nextStep(entry, now)
		if kind and needsKey then return true end
	end
	return false
end

-- The key listener passes every key on to the game. That setting can't be
-- changed in combat, so the listener isn't created until combat is over:
-- without it, the frame would swallow the player's keys.
local function updateKeyFrame()
	local wanted = wantsKey()
	if not keyFrame then
		if not wanted or InCombatLockdown() then return end
		keyFrame = CreateFrame("Frame", nil, UIParent)
		keyFrame:Hide()
		keyFrame:SetPropagateKeyboardInput(true)
		keyFrame:EnableKeyboard(true)
		keyFrame:SetScript("OnKeyDown", function() process(true) end)
	end
	keyFrame:SetShown(wanted)
end

local function tick()
	process(false)
	updateKeyFrame()
	if #queue == 0 and ticker then
		ticker:Cancel()
		ticker = nil
	end
end

local function enqueue(entry)
	queue[#queue + 1] = entry
	ticker = ticker or C_Timer.NewTicker(0.5, tick)
end

-- options:
--   where     "GROUP" or "GUILD", the chat that a message would go to
--   people    full names of the players it is for, when it isn't the whole group
--   stranger  name of a player outside the group, who can only get an emote
--   pool, keepFor (seconds until it is dropped), notBefore, forced, onSent
function ns.Say(moment, options)
	if not (options.forced or ns.IsEnabled(moment)) then return end
	local now = GetTime()
	local ready = now + MIN_DELAY + math.random() * (MAX_DELAY - MIN_DELAY)
	local about = ns.MOMENT_BY_KEY[moment]
	local entry = {
		moment = moment,
		emotes = about.emotes,
		aimed = about.aimed,
		where = options.where,
		pool = options.pool or moment,
		people = options.people,
		stranger = options.stranger,
		forced = options.forced,
		onSent = options.onSent,
		notBefore = options.notBefore or 0,
		readyAt = math.max(ready, options.notBefore or 0),
	}
	entry.expiresAt = entry.readyAt + (options.keepFor or 120)
	enqueue(entry)
	ns.Debug("queued: " .. moment)
	return entry
end

function ns.FindQueued(moment)
	for _, entry in ipairs(queue) do
		if entry.moment == moment then return entry end
	end
end

-- Messages meant for a group the player has left must not reach the next one.
function ns.ClearGroupMessages()
	for i = #queue, 1, -1 do
		if queue[i].where == "GROUP" then removeAt(i) end
	end
end

-- The game reports a refused message here, not as an error. Try it once more,
-- this time with a key press.
ns.On("ADDON_ACTION_BLOCKED", function(addon)
	local entry = lastSent
	if addon ~= ADDON or not entry or GetTime() - entry.sentAt > 1 then return end
	lastSent = nil
	entry.blocked = true
	ns.Debug("the game refused the message: " .. entry.moment)
	if entry.retried then return end
	local again = {}
	for key, value in pairs(entry) do again[key] = value end
	again.blocked, again.retried = nil, true
	again.notBefore = GetTime() + MIN_GAP
	enqueue(again)
end)
