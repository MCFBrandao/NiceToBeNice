local _, ns = ...

-- Built-in phrases. {name} becomes the player's first name; when no name is known,
-- only phrases without {name} are used.
--
-- Guild phrases must never contain "ding": two players running the addon would
-- keep congratulating each other. The options panel enforces this as well.
ns.DEFAULT_PHRASES = {
	guildMorning = {
		"good morning", "morning", "morning :)", "hey, good morning", "hi, good morning",
	},
	guildAfternoon = {
		"good afternoon", "afternoon", "afternoon :)", "hey, good afternoon", "hi, hope the day's going well",
	},
	guildEvening = {
		"good evening", "evening", "evening :)", "hey, good evening", "hi, hope you had a good day",
	},
	guildNight = {
		"hey, late one tonight", "hi, anyone still up?", "hey :)", "hi",
	},
	groupHello = {
		"hi", "hey", "howdy", "hello", "heya", "hey :)", "hi there",
	},
	groupWelcome = {
		"welcome", "hey, welcome", "hi, welcome :)", "welcome :)", "hey :)", "hi there",
	},
	groupDing = {
		"grats {name}", "gz {name}", "nice, grats {name}", "grats :)", "gz",
	},
	wipe = {
		"no worries, we got this", "all good, next one's ours", "close one, let's go again",
		"happens to the best of us", "unlucky, we'll get it", "well, the floor needed cleaning anyway",
		"shake it off, we got this",
	},
	resurrect = {
		"thanks for the rez {name}", "ty for the rez {name}", "back in action, thanks {name}",
		"thanks for the rez!", "ty for the rez :)", "much appreciated, the floor was cold",
	},
	lastBoss = {
		"gg all, thanks for the run", "GG!", "thanks for the group everyone", "gg, nice run",
		"ty all, great group", "good game all, that was fun", "thanks all, well played",
	},
	ding = {
		"grats {name}!", "gz {name}", "congrats {name} :)", "woo, grats {name}",
		"grats!", "gz!", "nice one, grats",
	},
	guildAchievement = {
		"grats {name}!", "nice one {name}", "gz {name} :)", "well done {name}",
		"grats!", "oh nice, gz",
	},
	guildWelcome = {
		"welcome", "welcome :)", "hey, welcome", "hi, welcome", "hi and welcome :)",
	},
}

-- One entry per on/off switch, in the order the options window lists them.
--   text   the sentence next to the switch
--   named  whether its phrases can use {name}
--   pools  its lists of phrases, when it has more than one
--   emotes the game's emotes for it, one picked at random. They come before
--          phrases, whenever the players it is for are near enough to see one.
--          A wipe has none: you're dead, and no emote says "we'll get it".
--   aimed  the emote is aimed at the player it is for, which shows their name
--   silent it only happens next to that player, so it needs no phrases
ns.MOMENTS = {
	{ key = "groupHello", text = "When I join a group, say hi", emotes = { "WAVE" } },
	{ key = "groupWelcome", text = "When someone joins my group, welcome them", named = true, emotes = { "WAVE" } },
	{ key = "groupDing", text = "When someone in my group levels up, congratulate them", named = true,
		emotes = { "CONGRATULATE" }, aimed = true },
	{ key = "wipe", text = "When the group wipes, cheer everyone up" },
	{ key = "resurrect", text = "When someone resurrects me, thank them", named = true,
		emotes = { "THANK" }, aimed = true },
	{ key = "summon", text = "When someone summons me, thank them", silent = true,
		emotes = { "THANK" }, aimed = true },
	{ key = "lastBoss", text = "When the last boss dies, thank the group",
		emotes = { "THANK", "CHEER", "APPLAUD" } },
	{ key = "guildHello", text = "When I log in, greet the guild (every 4 hours at most)", guild = true,
		pools = {
			{ key = "guildMorning", label = "Morning" }, { key = "guildAfternoon", label = "Afternoon" },
			{ key = "guildEvening", label = "Evening" }, { key = "guildNight", label = "Night" },
		} },
	{ key = "ding", text = "When a guildmate says \"ding\", congratulate them", guild = true, named = true,
		emotes = { "CONGRATULATE" }, aimed = true },
	{ key = "guildAchievement", text = "When a guildmate earns an achievement, congratulate them", guild = true, named = true,
		emotes = { "CONGRATULATE" }, aimed = true },
	{ key = "guildWelcome", text = "When someone joins the guild, welcome them", guild = true, named = true,
		emotes = { "WAVE" } },
}

ns.MOMENT_BY_KEY, ns.GUILD_POOLS = {}, {}
for _, moment in ipairs(ns.MOMENTS) do
	moment.pools = moment.pools or (moment.silent and {} or { { key = moment.key } })
	ns.MOMENT_BY_KEY[moment.key] = moment
	for _, pool in ipairs(moment.pools) do
		if moment.guild then ns.GUILD_POOLS[pool.key] = true end
	end
end
