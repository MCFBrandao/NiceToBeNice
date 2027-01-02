# Nice to be Nice

A World of Warcraft: Forever addon that says the friendly things for you.

| When | What it does |
|---|---|
| You log in | Greets your guild by time of day, at most once every 4 hours. A `/reload` doesn't count |
| You join a group | Says a random hi, hey or howdy |
| Someone joins your group | Welcomes them |
| Someone in your group levels up | Congratulates them |
| The group wipes | Says something encouraging |
| Someone resurrects you | Thanks them |
| Someone summons you | Thanks them |
| The last boss dies | Thanks the group |
| A guildmate says "ding" | Congratulates them |
| A guildmate earns an achievement | Congratulates them, if the game announces it |
| Someone joins the guild | Welcomes them |

**Emotes come first.** If the players it is for are in your group and near enough
to see it, the addon uses one of the game's emotes right away, and says nothing:

| Moment | Emote |
|---|---|
| You join a group, or someone joins your group or guild | `/wave` |
| Someone levels up, says "ding" or earns an achievement | `/congratulate` |
| Someone resurrects or summons you | `/thank` |
| The last boss dies | `/thank`, `/cheer` or `/applaud` |

**Otherwise it says something in chat**, 7 to 13 seconds later. That is the case
when nobody is near, for most guild moments, and after a wipe. It never does both.
Phrases are short and picked at random, never the same one twice in a row.

## Options

Type `/ntbn` to switch each message on or off. **Change words** opens the phrases
of one message, and saves your changes as you type.

| Command | What it does |
|---|---|
| `/ntbn on`, `/ntbn off` | Switches the whole addon on or off |
| `/ntbn quiet` | Stops all messages for an hour, or starts them again |
| `/ntbn status` | Lists what is on |
| `/ntbn test <moment>` | Shows you the emote and an example phrase, without sending them |
| `/ntbn say <moment>` | Really does it, as an emote or in chat |
| `/ntbn debug` | Shows what the addon notices and sends |

If you use EllesmereUI, the options window follows its style, accent color and
font. Otherwise it looks like the rest of the game's options.

Moments: `guildHello`, `groupHello`, `groupWelcome`, `groupDing`, `wipe`,
`resurrect`, `summon`, `lastBoss`, `ding`, `guildAchievement`, `guildWelcome`.

## What the game limits

- **Guild messages go out with your next key press.** Forever refuses guild chat
  that an addon sends on its own. The key still does what it always does.
- **Nothing is sent during a boss fight.** The game blocks addon chat then, so
  messages wait until the fight is over.
- **The last boss comes from a list** in `Bosses.lua`. If a dungeon gets no
  thanks, turn on `/ntbn debug`, kill the boss and report the name and ID shown.

## Development

Run the tests with `lua5.1 tests/run.lua`. They use an imitation of the game, so
they check the addon's logic and not what the real game allows.

To release, push a version tag such as `v0.1.0`, or `v0.1.0-beta1` for a beta.
GitHub then publishes it to CurseForge, using the `CF_API_KEY` secret.
