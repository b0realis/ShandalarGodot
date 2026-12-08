class_name WorldNames
extends RefCounted
## THE NAMES OF SHANDALAR'S PLACES, as the 1997 game gave them: the
## adventure's string table (`Advstrings.txt`, registered in
## `Provenance.md`) and the 1.3 functions that put them together.
##  - A town or city is named by its site slot (`BuildTownDisplayName`,
##    00550220): `@CITYNAMES_FIRSTHALF` [(slot / 8) mod 16] and
##    `@CITYNAMES_SECONDHALF` [slot mod 16], "%1 %2"; a village is
##    "%1 Village" (`@CITYNAMES_FORMAT`).
##  - A wizard's castle is its colour's (`@CITYNAME_MANACASTLE`).
##  - The fifteen castle and dungeon slots are named by their index
##    (`GetDungeonName`, 005081e0, `@DUNGEON_NAMES`).

const FIRST_HALVES: Array[String] = ["Amanaxis", "Andor's", "Bloodsand", "Celestine",
	"Coldsnap", "Eloren", "Hornwall", "Kraag", "Mardrake", "Nevermoor", "Pyrenian",
	"Sahrmal's", "Shalecliff", "Unicorn's", "Windlass", "Zephyr"]
const SECOND_HALVES: Array[String] = ["Tower", "Keep", "Glade", "Forge", "Tavern",
	"Steading", "Temple", "Mill", "Spire", "Hall", "Bazaar", "Oasis", "Shrine",
	"Haven", "Hold", "Sanctum"]
## The castles and the dungeons, slot by slot: 0–4 the wizards' castles
## (black, blue, green, red, white), 5–14 the dungeons.
const DUNGEONS: Array[String] = ["Castle Necris", "Mysthold", "Wildwood Steading",
	"Dragon Mount", "Citadel of the Sun", "The Paths of Chronus", "Ruins of Su-Chan",
	"Mound of the Warrior Kings", "Azar's Crypt", "Soulchant Monastery",
	"Cave of the Ice Worm", "Dungeons of Graaz Keep", "Tower of Whim",
	"Arjonot's Tomb", "Altar of the Cyclops"]
## The castles' and the wizards' names by colour, black to white
## (`@CITYNAME_MANACASTLE`, `@WIZARDNAMES`).
const CASTLES: Array[String] = ["Black Castle", "Blue Castle", "Green Castle",
	"Red Castle", "White Castle"]
const WIZARDS: Array[String] = ["Black Wizard", "Blue Wizardess", "Green Wizard",
	"Red Wizardess", "White Wizard"]
## `@DIRECTIONS`.
const DIRECTIONS: Array[String] = ["North", "East", "South", "West"]


## The name of the site in [param slot] of [param world]: its town's or
## village's, or its castle's.
static func site_name(world: ShandalarWorld, slot: int) -> String:
	if world == null or slot < 0 or slot >= world.sites.size():
		return ""
	var regional: String = world.expansion.get("town_names", {}).get(str(slot), "")
	if regional != "":
		return regional
	var kind := int(world.sites[slot]["type"])
	if kind >= ShandalarWorld.CASTLE:
		var castle := castle_of_site(world, slot)
		return CASTLES[castle] if castle >= 0 else "Castle"
	var first := FIRST_HALVES[clampi((slot / 8) % 16, 0, 15)]
	if kind == ShandalarWorld.VILLAGE:
		return "%s Village" % first
	return "%s %s" % [first, SECOND_HALVES[clampi(slot % 16, 0, 15)]]


## A town's own kind as its people say it — `village`, `town` or `city` —
## for the words that speak of ONE place: "Leave the town", "menacing our
## city". 1997 wrote "village" (and "city") into those lines whatever the
## place was; the owner, 2026-12-08: *"It should be Leave the town no?"*.
## Any other site, or none, is a `town`, the game's word for them all.
const KIND_WORDS: Array[String] = ["village", "town", "city"]


static func kind_word_of(kind: int) -> String:
	if kind >= ShandalarWorld.VILLAGE and kind <= ShandalarWorld.CITY:
		return KIND_WORDS[kind - ShandalarWorld.VILLAGE]
	return "town"


## [method kind_word_of] for the site in [param slot] of [param world].
static func kind_word(world: ShandalarWorld, slot: int) -> String:
	if world == null or slot < 0 or slot >= world.sites.size():
		return "town"
	return kind_word_of(int(world.sites[slot]["type"]))


## Which wizard's castle (0 black … 4 white) stands on site [param slot],
## or -1: the castle slots keep their tile.
static func castle_of_site(world: ShandalarWorld, slot: int) -> int:
	var site: Dictionary = world.sites[slot]
	for i in mini(5, world.encounters.size()):
		var castle: Dictionary = world.encounters[i]
		if int(castle.get("x", -1)) == int(site["x"]) and int(castle.get("y", -1)) == int(site["y"]):
			return i
	return -1


## The name of castle or dungeon slot [param index].
static func dungeon_name(index: int, world: ShandalarWorld = null) -> String:
	if world != null:
		var regional: String = world.expansion.get("dungeon_names", {}).get(str(index), "")
		if regional != "":
			return regional
	return DUNGEONS[index] if index >= 0 and index < DUNGEONS.size() else ""


## THE WAY FROM ONE TILE TO ANOTHER, 0 North … 3 West (`@DIRECTIONS`;
## 1.3 `GetRelativeWorldQuadrant`): the tiles' difference [param dx],
## [param dy] read on the screen's diagonals — the world's east and south
## both run down the screen — so North is up the screen.
static func quadrant(dx: int, dy: int) -> int:
	if dy > 0:
		return 1 if dx > 0 else 2
	return 0 if dx > 0 else 3


## "North", "East", … from tile [param from] to tile [param to].
static func direction(from: Vector2i, to: Vector2i) -> String:
	return DIRECTIONS[quadrant(to.x - from.x, to.y - from.y)]


## A name in two lines, split at the space nearest its middle (a later
## space wins a tie), as the 1997 map and city list print them: "Amanaxis
## Tower" → ["Amanaxis", "Tower"]. One line when there is no space.
static func two_lines(name: String) -> PackedStringArray:
	var middle := name.length() / 2.0
	var best := -1
	for i in name.length():
		if name[i] == " " and (best < 0 or absf(i - middle) <= absf(best - middle)):
			best = i
	if best < 0:
		return PackedStringArray([name])
	return PackedStringArray([name.left(best), name.substr(best + 1)])
