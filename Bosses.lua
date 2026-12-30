local _, ns = ...

-- The boss that ends each dungeon, dungeon wing or raid.
-- ENCOUNTER_END gives an encounter ID and a name. Names are matched for every
-- instance; IDs are listed where a source gave one, so that non-English clients
-- work there too. A boss missing here can be found with "/ntbn debug".
local FINAL_BOSSES = {
	-- Classic dungeons
	{ "Bazzalan" },                                    -- Ragefire Chasm
	{ "Mutanus the Devourer", 592 },                   -- Wailing Caverns
	{ "Edwin VanCleef" },                              -- Deadmines
	{ "Archmage Arugal" },                             -- Shadowfang Keep
	{ "Aku'mai" },                                     -- Blackfathom Deeps
	{ "Bazil Thredd" },                                -- Stormwind Stockade
	{ "Mekgineer Thermaplugg", 382 },                  -- Gnomeregan
	{ "Charlga Razorflank" },                          -- Razorfen Kraul
	{ "Bloodmage Thalnos" },                           -- Scarlet Monastery: Graveyard
	{ "Arcanist Doan", 447 },                          -- Scarlet Monastery: Library
	{ "Herod", 448 },                                  -- Scarlet Monastery: Armory
	{ "High Inquisitor Whitemane", 450 },              -- Scarlet Monastery: Cathedral
	{ "Amnennar the Coldbringer" },                    -- Razorfen Downs
	{ "Archaedas", 554 },                              -- Uldaman
	{ "Chief Ukorz Sandscalp", 600 },                  -- Zul'Farrak
	{ "Princess Theradras", 429 },                     -- Maraudon
	{ "Shade of Eranikus", 493 },                      -- Sunken Temple
	{ "Emperor Dagran Thaurissan", 245 },              -- Blackrock Depths
	{ "Overlord Wyrmthalak", 275 },                    -- Lower Blackrock Spire
	{ "General Drakkisath" },                          -- Upper Blackrock Spire
	{ "Alzzin the Wildshaper", 346 },                  -- Dire Maul: East
	{ "Prince Tortheldrin", 361 },                     -- Dire Maul: West
	{ "King Gordok", 368 },                            -- Dire Maul: North
	{ "Darkmaster Gandling", 463 },                    -- Scholomance
	{ "Balnazzar", 478 },                              -- Stratholme: Live
	{ "Lord Aurius Rivendare", 484 },                  -- Stratholme: Undead
	{ "Baron Rivendare" },                             -- the same boss, older name

	-- Dungeons new in Forever
	{ "Durgen Dirgehammer" },                          -- The Hall of Thanes
	{ "Rath'mael" },                                   -- Ruins of Lordaeron
	{ "Relic Guardian" },                              -- Excavation Site: Wetlands
	{ "Shade of the Archmage" },                       -- City of Dalaran
	{ "Min'loth the Serpent", 3479 },                  -- The Drowned City
	{ "Overseer Mugg", 3451 },                         -- Krol'dok Stronghold
	{ "Overlord Mugg" },                               -- the same boss, other spelling
	{ "Blazeroar", 3409 },                             -- Alcaz Prison
	{ "Varrox Bleakhoof", 3334 },                      -- Blackmaw Hold
	{ "Nanaya", 3502 },                                -- The Shaper's Terrace

	-- Raids
	{ "The Wild King" },                               -- Hyjal Summit
	{ "Umbrinoth" },                                   -- The Barrow Deeps
	{ "Onyxia" },
	{ "Ragnaros" },                                    -- Molten Core
	{ "Nefarian", 617 },                               -- Blackwing Lair
	{ "Hakkar" },                                      -- Zul'Gurub
	{ "Ossirian the Unscarred" },                      -- Ruins of Ahn'Qiraj
	{ "C'Thun" },                                      -- Temple of Ahn'Qiraj
	{ "Kel'Thuzad" },                                  -- Naxxramas
}

local function normalize(name)
	return (name:lower():gsub("[^%a]", ""))
end

local byName, byID = {}, {}
for _, boss in ipairs(FINAL_BOSSES) do
	byName[normalize(boss[1])] = true
	if boss[2] then byID[boss[2]] = true end
end

function ns.IsFinalBoss(encounterID, encounterName)
	if type(encounterID) == "number" and byID[encounterID] then return true end
	return type(encounterName) == "string" and byName[normalize(encounterName)] == true
end
