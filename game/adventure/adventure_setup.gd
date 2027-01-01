class_name AdventureSetup
extends RefCounted
## A NEW ADVENTURE, DECIDED — every choice the Embark screen
## ([EmbarkScreen]) offers, held where a test, the MCP server or a decision
## model can make them without a screen ("headless first",
## `docs/adventure-implementation-notes.md`).
##
## THE CHOICES (owner design, 2026-10-04, put on one screen 2026-10-22):
## the hero's face, their name, the figure that walks the map, the colour
## of their magic, their playmat, the card packs that join, and the
## difficulty; and the rules: the card rule (2026-10-24), the final
## battle's rule (2026-10-27, part C), the card hold, the Classic rule's
## ban list and the sieges' pace (2026-10-28); the creatures' way, the
## duels' starting life and the ascetic hero (2026-10-29); Negative life is
## survivable (2026-11-13, issue #13); the notice distance (2026-12-20);
## food off (2026-12-24). The 1997 game asked three
## of these on three screens (difficulty, colour, face); version 1.3
## designed the face and typed the name; the rest is ours, and every row
## below says which it is.
##
## [method resolve] turns the choices into the record the world will be
## made from: what was chosen, what the seed decided, and what the hero
## starts with. Nothing here makes a world — the generator is the next
## piece of M5 and takes this record as its input.

## `@DIFFICULTYLEVELS` (`Advstrings.txt`), the same four words as the duel
## AI's levels. The index is the 1997 one, 0 to 3.
const DIFFICULTIES: Array[String] = ["Apprentice", "Magician", "Sorcerer", "Wizard"]
## The hardest difficulty, Wizard: where Ironman is on unless unticked.
const HARDEST := 3


## Whether Ironman is on by default at difficulty [param level] (the
## owner, 2026-12-05: "Only the hardest difficulty at default").
static func ironman_default(level: int) -> bool:
	return level >= HARDEST

## WHAT EACH LEVEL IS, in plain words (the owner, 2026-10-22: *"it is not
## immediately apparent how difficult it is"*) — the four names are titles
## of rank, not of difficulty, so the screen says it beside them.
const DIFFICULTY_WORDS: Array[String] = ["Training game", "Easy game", "Normal game", "Hard game"]


## "a training game", "an easy game" — the level's word with its article.
static func difficulty_phrase(level: int) -> String:
	var word := DIFFICULTY_WORDS[clampi(level, 0, DIFFICULTY_WORDS.size() - 1)].to_lower()
	return ("an " if word.left(1) in ["a", "e", "i", "o", "u"] else "a ") + word

## THE FIVE COLOURS, white first as everywhere else in this game. Each
## row carries what the 1997 sources tie to the colour:
##  - `number`: the game's own colour number (Black 1, Blue 2, Green 3,
##    Red 4, White 5 — `g_color_menu_selection_to_deck_color`, 1.3).
##  - `world_magic`: the one world magic a new hero of this colour owns
##    from the start — the first of the colour's pair, `colour × 2` in the
##    `@WORLDMAGIC_NAMES` order (`InitializeNewGameState`, 1.3 and retail
##    alike).
##  - `flavor`: the colour menu's line (`Advbuttons.txt`
##    `[colorMenuFlavor]`), with its one misspelling mended.
##  - `symbol`: the colour's cell in `stat_buttons` (`Statbutt.spr`): the
##    skull, the drop, the tree, the fire and the sun, 48 px apart.
const COLORS: Array[Dictionary] = [
	{"key": "white", "name": "White", "number": 5, "symbol": 4,
		"world_magic": "Sword of Resistance",
		"flavor": "The focus of white magic is on Healing, Protection and the Chivalrous arts of war."},
	{"key": "blue", "name": "Blue", "number": 2, "symbol": 1,
		"world_magic": "Leap of Fate",
		"flavor": "Blue magic thrives on mental energy, artifice and illusion."},
	{"key": "black", "name": "Black", "number": 1, "symbol": 0,
		"world_magic": "Conjurer's Will",
		"flavor": "Black magic's power comes from death and decay."},
	{"key": "red", "name": "Red", "number": 4, "symbol": 3,
		"world_magic": "Staff of Thunder",
		"flavor": "Red Magicians specialize in the violence of Chaos and Combat."},
	{"key": "green", "name": "Green", "number": 3, "symbol": 2,
		"world_magic": "Quickening",
		"flavor": "Like nature, Green magic can bring both soothing serenity and thunderous destruction."},
]

## THE FOURTEEN HEROES of the 1997 character screen: `16faces.spr` in
## frame order, imported under these ids (`tools/import_original.py`,
## PORTRAIT_NAMES), each with its `@PLAYERNAMES` name as the game spelled
## it and the figure the game walked it as (`gender_map`, 1.3's
## `adventure_main_menu.c`: 1 is the female walker).
const HEROES: Array[Dictionary] = [
	{"id": "melody_whisp", "name": "Melody Whisp", "walker": "female"},
	{"id": "sir_van_popple", "name": "Sir Van Popple", "walker": "male"},
	{"id": "muriallisa", "name": "Muriallisa", "walker": "female"},
	{"id": "goya", "name": "Goya", "walker": "male"},
	{"id": "lady_dragetta", "name": "Lady Dragetta", "walker": "female"},
	{"id": "ali_of_willoshire", "name": "Ali of Willoshire", "walker": "male"},
	{"id": "snow_blight", "name": "Snow Blight", "walker": "female"},
	{"id": "baba_bue", "name": "Baba Bue", "walker": "male"},
	{"id": "dina_bin-barq", "name": "Dina bin-Barq", "walker": "female"},
	{"id": "inniscor", "name": "Inniscor", "walker": "male"},
	{"id": "gauldron", "name": "Gauldron", "walker": "male"},
	{"id": "agnosia", "name": "Agnosia", "walker": "female"},
	{"id": "wu_wei", "name": "Wu Wei", "walker": "male"},
	{"id": "keleena", "name": "Keleena", "walker": "female"},
]

## THE FIGURE ON THE MAP. The original has two walkers, `Ego_M.spr` and
## `Ego_F.spr`; `other` [QoL] is one of the two, drawn by the world's
## seed ([method resolve]), so a hero need not be either.
const WALKERS: Array[String] = ["male", "female", "other"]
const WALKER_LABELS: Array[String] = ["Male", "Female", "Other"]

## THE PACKS AN ADVENTURE NEVER OFFERS (the owner, 2026-10-22: *"Pack
## one is just a couple of problem cards and should always be ignored"*).
## Pack 1 completes the 1997 base set with the few cards the original left
## out; the base cards are always there, so an adventure takes only the
## expansions, Packs 2 onwards, each as a world of its own.
const IGNORED_PACKS: Array[String] = ["pack-1"]


## The installed packs an adventure may take: [param installed] without
## [constant IGNORED_PACKS].
static func offered_packs(installed: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for id in installed:
		if not id in IGNORED_PACKS:
			out.append(id)
	return out


## THE PLAYMAT: any of the fifteen grounds the duel has — a colour and
## one of [constant DuelOptions.TERRITORY_TYPES]. `""` for the colour is
## the hero's own; [constant RANDOM_TYPE] is 1.3's choice, one of the
## colour's three at random (`RunAdventureSession`).
const RANDOM_TYPE := "Random"

## 1.3's name field: 25 characters (`ApplyNameEntryKey`). 1.3 took only
## letters, digits and spaces, which refused one of its own heroes
## (`Dina bin-Barq`); any printable character goes here [QoL].
const NAME_MAX := 25


## NAMES FOR RANDOMIZE (the owner, 2026-10-22: *"a set of wonderful
## (sometimes funny) 100 magical names and 100 magical surname
## combinations"*): ours, made for this game; any first name with any
## surname, ten thousand heroes, each within [constant NAME_MAX].
const FIRST_NAMES: Array[String] = [
	"Aldric", "Belisande", "Corvin", "Dulcibel", "Elowen", "Fizzwick", "Grimwald", "Hesperine",
	"Ignatius", "Jinx", "Kestrel", "Lucan", "Morwenna", "Nim", "Orrin", "Pipwick", "Quillon",
	"Rowena", "Sable", "Thaddeus", "Ulric", "Vesper", "Wendeline", "Xandor", "Ysolde",
	"Zephyrine", "Alaric", "Bramble", "Cassius", "Dorabella", "Eldritch", "Fennimore",
	"Gwendolyn", "Hobb", "Isolde", "Jasper", "Kitterick", "Lumina", "Mungo", "Nettle", "Ozwald",
	"Prudence", "Quincy", "Ravenna", "Silas", "Tamsin", "Umber", "Valerian", "Wilhelmina",
	"Xenia", "Yarrow", "Zebedee", "Ambrose", "Bartholomew", "Cressida", "Drusilla", "Ebenezer",
	"Florian", "Griselda", "Horatio", "Ivy", "Jonquil", "Kasimir", "Lavender", "Merriwether",
	"Nicodemus", "Ophelia", "Percival", "Querida", "Rufus", "Seraphina", "Tobias", "Ursula",
	"Vivienne", "Wolfram", "Xavier", "Yseult", "Zinnia", "Archibald", "Bellamy", "Clementine",
	"Desmond", "Esmeralda", "Fergus", "Gideon", "Hyacinth", "Ingrid", "Jethro", "Kittredge",
	"Lysander", "Mirabel", "Norbert", "Odette", "Phineas", "Rosalind", "Sprocket", "Theodora",
	"Wimble", "Ysmay", "Zoltan",
]
const SURNAMES: Array[String] = [
	"Ashwhisper", "Bramblecloak", "Cinderwhisk", "Dewdrop", "Emberquill", "Frostwhistle",
	"Gloomsbury", "Hornswoggle", "Inkpot", "Jinglebottom", "Kettlewhistle", "Lanternjaw",
	"Moonbottle", "Nightshade", "Owlfeather", "Puddlefoot", "Quicksilver", "Ravensbane",
	"Stormbrew", "Thistledown", "Umbervale", "Vexmoor", "Wormwood", "Yarrowby", "Zephyrwind",
	"Applecrumble", "Bogsworth", "Crumplehorn", "Dragonsbreath", "Everdusk", "Fiddlesticks",
	"Grimthorne", "Hexley", "Ironquill", "Jumbleweed", "Knucklebone", "Lichwood", "Mandrake",
	"Nettlebeard", "Oddsocks", "Pumpernickel", "Quagmire", "Rattlebones", "Spellbinder",
	"Tumbledown", "Underbough", "Vinegarth", "Wandsworth", "Wizzleton", "Yawnsley", "Ziggurat",
	"Ashgrove", "Blackthorn", "Candlewick", "Darkwater", "Elderberry", "Featherstone",
	"Goblinsbane", "Hollowmere", "Icewhisper", "Jackdaw", "Kindlewood", "Larkspur", "Mistwalker",
	"Nimbletoe", "Oakenbarrow", "Pennywhistle", "Quillfeather", "Runecaster", "Silvermane",
	"Toadstool", "Umbrage", "Velvetpaw", "Willowisp", "Wobblewand", "Yellowtooth", "Zanzibar",
	"Brambleworth", "Cauldronby", "Dimwitty", "Earwig", "Fogbottom", "Gobbleshank", "Hearthwick",
	"Inglenook", "Jabberwick", "Kraken", "Leafwhistle", "Mugwort", "Nackerby", "Owlhollow",
	"Picklewand", "Quibble", "Rumbleguts", "Starfall", "Sneezewort", "Trollbridge", "Wizzlewhip",
	"Snapdragon", "Bumblesnout",
]


## A first name and a surname drawn from [constant FIRST_NAMES] and
## [constant SURNAMES].
static func random_name(rng: RandomNumberGenerator) -> String:
	return "%s %s" % [FIRST_NAMES[rng.randi_range(0, FIRST_NAMES.size() - 1)],
		SURNAMES[rng.randi_range(0, SURNAMES.size() - 1)]]

## THE WORLD'S SEED: the dice's state as the world begins
## ([WorldGenerator]). The 1997 game seeded its dice from the clock, once,
## as it started — `srand(GetTickCount())` in 1.3 (`shandalar.c`), the
## milliseconds Windows had been running — and never showed the number;
## here the Embark screen fills it in from the clock, as a time of day
## ([method time_seed_text]), and any number or word may be typed, so a
## world can be made again [QoL]: a number up to [constant SEED_MAX] is the
## seed itself, anything else is turned into one ([method text_seed]).
const SEED_MAX := 0xFFFFFFFF
## The most a typed seed holds.
const SEED_LENGTH := 24

## The record's own version, for the day a world is saved from it.
const RECORD_VERSION := 1

## Where the choices are remembered between visits ([method remember]).
## The seed is not: a seed is one world's identity, the same rule the
## battle-setup screen keeps for a duel's.
const KEY_PREFIX := "adventure_"

var portrait := ""
var player_name := ""
## `""` until the player picks one: then the hero's own figure is used
## ([method walker_shown]), so choosing Melody Whisp walks her as herself.
var walker := ""
var color := "white"
var playmat_color := ""
var playmat_type := RANDOM_TYPE
var packs: Array[String] = []
## THE ADVENTURE PLUGINS TICKED (adventure plugins, 2026-11-10; the Embark's
## plugins window drives it), by id: those installed and valid when the hero
## sets out join the campaign ([method resolve], [member
## AdventurePlayer.adventures]); remembered like the packs.
var adventures: Array[String] = []
var difficulty := 0
## The card rule of the adventure ([member AdventurePlayer.card_rule]): as
## 1997 meant it, as 1997 shipped it, or the classic MTG rules.
var card_rule := AdventurePlayer.RULE_MEANT
## The card rule as the on/off copy limit it began as (on "as intended", off
## "as shipped").
var copy_limit: bool:
	get:
		return card_rule == AdventurePlayer.RULE_MEANT
	set(on):
		card_rule = AdventurePlayer.RULE_MEANT if on else AdventurePlayer.RULE_SHIPPED
## THE FINAL BATTLE'S RULE ([member AdventurePlayer.life_rule]): "Reload
## allowed" (an autosave at Arzakon's door) or "One life" (the loss closes
## the adventure) — the owner's setting of 2026-10-27.
var life_rule := AdventurePlayer.LIFE_RELOAD
## IRONMAN ([member AdventurePlayer.ironman]; the owner, 2026-12-05): one
## save, written as the adventure goes; a duel cannot be left to be fought
## again; the adventure's loss deletes its save. The final battle is then
## "One life" whatever [member life_rule] says. Chosen by the Embark's IM
## button, on by default at the hardest difficulty ([method
## ironman_default]).
var ironman := false
## THE CARD HOLD ([member AdventurePlayer.card_hold]): "1997 card hold
## limit" (the bag's 500) or "Unlimited card hold" — the owner's setting of
## 2026-10-28.
var card_hold := AdventurePlayer.HOLD_1997
## THE BAN LIST the Classic MTG rules read ([member
## AdventurePlayer.ban_list], [ClassicBans]) — the owner's setting of
## 2026-10-28; kept whatever the card rule, read only under the Classic one.
var ban_list := ClassicBans.DEFAULT
## [QoL] Include special cards and dungeon treasures at paid traders.
var all_trader_cards := false
## THE SIEGES' PACE ([member AdventurePlayer.sieges], [Sieges]) — the
## owner's setting of 2026-10-28; "Steady" for a new adventure [ours].
var sieges := AdventurePlayer.SIEGES_STEADY
## THE CREATURES' WAY ([member AdventurePlayer.creatures], [WorldCreatures])
## — the owner's setting of 2026-10-29; "Notice" for a new adventure [ours].
var creatures := AdventurePlayer.CREATURES_NOTICE
## THE NOTICE DISTANCE ([member AdventurePlayer.notice_distance], [method
## WorldCreatures.notice_scale]) — the owner's setting of 2026-12-20, read
## only under Notice; "Modern" for a new adventure [ours].
var notice_distance := AdventurePlayer.NOTICE_MODERN
## THE DUELS' STARTING LIFE ([member AdventurePlayer.life_start]) — the
## owner's setting of 2026-10-29; "Links only", 1997's, for a new adventure.
var life_start := AdventurePlayer.START_LINKS
## THE ASCETIC HERO ([member AdventurePlayer.ascetic]) — the owner's
## setting of 2026-10-29; off, 1997's, for a new adventure.
var ascetic := false
## FOOD OFF ([member AdventurePlayer.food_off]) — the owner's setting of
## 2026-12-24: the hero never eats and never walks hungry; false, 1997's
## food, for a new adventure and under As 1997. The Embark's box says it the
## other way round (ticked: the hero needs food).
var food_off := false
## NEGATIVE LIFE IS SURVIVABLE in the adventure's duels ([member
## AdventurePlayer.life_checked_at_phase_end]) — the owner's setting of
## 2026-11-13; off for a new adventure (the Options decide), on under As 1997.
var life_checked_at_phase_end := false
## MULLIGAN ANY HAND in the adventure's duels ([member
## AdventurePlayer.mulligan_any_hand]) — the owner's setting of 2026-12-02
## (issue #18); off for a new adventure and under As 1997.
var mulligan_any_hand := false
## A BORROWED DECK PLAYED UNSEEN ([member
## AdventurePlayer.borrowed_deck_hidden]) — the owner's setting of 2027-01-01
## (issue #59); false for a new adventure (it may be seen), true under As
## 1997. The Embark's box says it the other way round.
var borrowed_deck_hidden := false
## RANDOM QUEST SPELL ([member AdventurePlayer.random_quest_spell]) — the
## owner's setting of 2026-12-04; off for a new adventure (the picker), on
## under As 1997 (1997 chose the card itself, unasked).
var random_quest_spell := false
## HANDICAPS ([member AdventurePlayer.handicaps], [Handicaps]; the owner,
## 2026-12-06): the rules the player sets on themself, `{key: value}`, none
## for a new adventure; chosen in the Embark's Handicap window.
var handicaps := {}
var seed_text := ""
## The walking figure's colours, `{part: key}` ([HeroColors]); a part not
## named keeps its 1997 colour.
var figure_colors := {}


## The hero row for portrait id [param id], or `{}` for any other face.
static func hero(id: String) -> Dictionary:
	for row in HEROES:
		if row["id"] == id:
			return row
	return {}


## The colour row for [param key], or `{}`.
static func color_row(key: String) -> Dictionary:
	for row in COLORS:
		if row["key"] == key:
			return row
	return {}


## The name the field suggests for portrait [param id]: a hero's own,
## else the face's title, as 1.3 started from the face set's name.
static func suggested_name(id: String) -> String:
	var row := hero(id)
	if not row.is_empty():
		return String(row["name"])
	return clean_name(PortraitLibrary.title_of(id))


## [param text] as a name: no control or direction-override characters,
## runs of spaces made one, trimmed, at most [constant NAME_MAX] long.
static func clean_name(text: String) -> String:
	var kept := ""
	for i in text.length():
		var code := text.unicode_at(i)
		if code < 32 or code == 127 or (code >= 0x80 and code <= 0x9f) \
				or (code >= 0x200b and code <= 0x200f) \
				or (code >= 0x202a and code <= 0x202e) \
				or (code >= 0x2066 and code <= 0x2069):
			kept += " " if code == 9 else ""
			continue
		kept += text[i]
	var words := kept.split(" ", false)
	return " ".join(words).left(NAME_MAX).strip_edges()


## Why the chosen name cannot be used, or `""`.
func name_refusal() -> String:
	if clean_name(player_name) == "":
		return "Your hero needs a name."
	return ""


## The figure the screen shows as chosen: the player's own pick, or the
## hero's, or `other` for a face that is no hero's.
func walker_shown() -> String:
	if walker in WALKERS:
		return walker
	var row := hero(portrait)
	return String(row["walker"]) if not row.is_empty() else "other"


## The colour the playmat wears: its own, or the hero's.
func playmat_color_shown() -> String:
	return playmat_color if not color_row(playmat_color).is_empty() else color


## WHAT A NEW HERO STARTS WITH at [param level], from the sources
## (`docs/adventure-implementation-notes.md`, "New game in the sources"):
## gold `(5 − difficulty) × 50` and 50 food (`RunAdventureSession`,
## `g_food`), one amulet of the hero's colour and `3 − difficulty` of
## random colours, and the starting deck's size and colours as 1997 dealt
## them ([StarterDeck]: 36/40/46/46 cards, the extra creature copy in).
static func starting_resources(level: int) -> Dictionary:
	var d := clampi(level, 0, DIFFICULTIES.size() - 1)
	return {
		"gold": (5 - d) * 50,
		"food": 50,
		"amulets": 4 - d,
		"deck_cards": StarterDeck.DEALT[d],
		"deck_colors": [1, 2, 3, 5][d],
	}


## The seed the field names, or 0 for "roll one" when it is empty. Digits
## alone that make 1 to [constant SEED_MAX] are the seed as they read;
## anything else typed — a word, a name, a longer number — is a seed too
## ([method text_seed]).
static func parse_seed(text: String) -> int:
	var typed := clean_seed(text)
	if typed == "":
		return 0
	var digits_only := typed.length() <= 10
	for i in typed.length():
		if typed.unicode_at(i) < 48 or typed.unicode_at(i) > 57:
			digits_only = false
	if digits_only and int(typed) >= 1 and int(typed) <= SEED_MAX:
		return int(typed)
	return text_seed(typed)


## A typed seed as it is kept and shown: its ends trimmed, no control
## characters, at most [constant SEED_LENGTH].
static func clean_seed(text: String) -> String:
	var kept := ""
	for i in text.length():
		if text.unicode_at(i) >= 32 and text.unicode_at(i) != 127:
			kept += text[i]
	return kept.strip_edges().left(SEED_LENGTH)


## A WORD AS A SEED: the 32-bit FNV-1a hash of its lower-case UTF-8 bytes,
## so `Marko` and `marko` make one world, the same on every machine. Never 0.
static func text_seed(text: String) -> int:
	var value := 2166136261
	for byte in text.to_lower().to_utf8_buffer():
		value = ((value ^ byte) * 16777619) & 0xFFFFFFFF
	return maxi(1, value)


## A SEED FROM THE CLOCK, as the 1997 game seeded its dice from the clock,
## written as the time of day so it reads as one (the owner, 2026-10-22):
## hours, minutes and seconds on the 24-hour clock, 14:35:07 → `143507`.
## Midnight is `240000`, as 0 is no seed.
static func time_seed_text() -> String:
	var now := Time.get_time_dict_from_system()
	var text := "%02d%02d%02d" % [int(now["hour"]), int(now["minute"]), int(now["second"])]
	return "240000" if text == "000000" else text


## THE RECORD A WORLD IS MADE FROM. [param pack_versions] maps each pack
## id to the version installed (the campaign resumes on the same pack or
## a newer one — the owner's ruling of 2026-10-04); a selected pack that
## is missing there is left out. [param rolled] is the seed to use when
## the field is empty; 0 takes one from the clock ([method time_seed_text]).
##
## ONE STREAM, IN ONE ORDER: the world's seed seeds it, and it draws the
## walker for `other` first, then the playmat style for `Random`. The
## world generator will go on drawing from the same seed, so a world and
## everything chosen for it replays from the one number.
func resolve(pack_versions: Dictionary, rolled := 0) -> Dictionary:
	var world_seed := parse_seed(seed_text)
	var shown_seed := clean_seed(seed_text)
	if world_seed == 0:
		shown_seed = str(rolled) if rolled > 0 else time_seed_text()
		world_seed = parse_seed(shown_seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed
	var figure := walker_shown()
	if figure == "other":
		figure = "male" if rng.randi_range(0, 1) == 0 else "female"
	var style := playmat_type
	var labels: Array[String] = []
	for entry in DuelOptions.TERRITORY_TYPES:
		labels.append(String(entry["label"]))
	if not style in labels:
		style = labels[rng.randi_range(0, labels.size() - 1)]
	var chosen_packs: Array[Dictionary] = []
	for id in packs:
		if pack_versions.has(id) and not id in IGNORED_PACKS:
			chosen_packs.append({"id": id, "version": String(pack_versions[id])})
	var lands: Array[String] = []
	for id in adventures:
		# An island plugin's land, or a sites plugin's places (API 2).
		if (AdventureExpansions.known(id) or AdventureSites.known(id)) and not id in lands:
			lands.append(id)
	var row := color_row(color)
	var start := starting_resources(difficulty)
	start["world_magic"] = String(row.get("world_magic", ""))
	start["amulet_color"] = color
	return {
		"version": RECORD_VERSION,
		"game_version": String(ProjectSettings.get_setting("application/config/version", "")),
		"seed": world_seed,
		"seed_text": shown_seed,
		"slot_start": slot_start_for(world_seed),
		"hero": {"portrait": portrait, "name": clean_name(player_name),
			"walker": figure, "walker_choice": walker_shown(),
			"figure_colors": HeroColors.cleaned(figure_colors)},
		"color": color,
		"difficulty": clampi(difficulty, 0, DIFFICULTIES.size() - 1),
		"card_rule": card_rule,
		"copy_limit": card_rule != AdventurePlayer.RULE_SHIPPED,
		"life_rule": AdventurePlayer.LIFE_ONE if ironman else AdventurePlayer.life_rule_of(life_rule),
		"ironman": ironman,
		"card_hold": AdventurePlayer.card_hold_of(card_hold),
		"ban_list": ClassicBans.key_of(ban_list),
		"all_trader_cards": all_trader_cards,
		"sieges": AdventurePlayer.sieges_of(sieges),
		"creatures": AdventurePlayer.creatures_of(creatures),
		"notice_distance": AdventurePlayer.notice_distance_of(notice_distance),
		"life_start": AdventurePlayer.life_start_of(life_start),
		"ascetic": ascetic,
		"food_off": food_off,
		"life_checked_at_phase_end": life_checked_at_phase_end,
		"mulligan_any_hand": mulligan_any_hand,
		"borrowed_deck_hidden": borrowed_deck_hidden,
		"random_quest_spell": random_quest_spell,
		"handicaps": Handicaps.cleaned(handicaps),
		"playmat": {"color": playmat_color_shown(), "type": style},
		"packs": chosen_packs,
		"adventures": AdventurePlayer.ticked_rows(lands),
		"start": start,
	}


## THE SITE PLACEMENT'S FIRST SLOT, 0–127. The original took it from its
## clock (`clock() % 128` in `GenerateWorldTownSlots`), no dice; here it
## follows the world's seed, so the seed alone names the world
## ([WorldGenerator]).
static func slot_start_for(world_seed: int) -> int:
	return posmod(world_seed, 128)


## The hero's colour as the original numbers it: 1 black, 2 blue, 3 green,
## 4 red, 5 white.
static func color_number(key: String) -> int:
	return int(color_row(key).get("number", 5))


## THE WORLD THE RECORD NAMES, made ([WorldGenerator]).
static func make_world(record: Dictionary) -> ShandalarWorld:
	return WorldGenerator.generate(int(record["seed"]), int(record.get("slot_start",
		slot_start_for(int(record["seed"])))), color_number(String(record["color"])),
		int(record["difficulty"]))


## A PLUGIN TICKED (the owner, 2026-11-10: the Embark's plugins window;
## the plugin spec's §0.4): [param id] joins [member adventures], and every
## card pack it needs that the adventure offers ([param installed], as
## [method offered_packs] reads it) joins [member packs]. The packs ticked
## for it, in its manifest's order: the window says so. A plugin that needs
## a pack not installed is not ticked ([method can_tick]).
func tick_adventure(id: String, installed: Array[String]) -> Array[String]:
	var ticked: Array[String] = []
	if not can_tick(id, installed):
		return ticked
	if not id in adventures:
		adventures.append(id)
	for pack in AdventurePlugins.pack_ids(id):
		if not pack in packs:
			packs.append(pack)
			ticked.append(pack)
	return ticked


## Whether plugin [param id] can be ticked: installed, passing every check,
## and every card pack it needs one of [param installed] that an adventure
## may take, as new as the plugin asks ([method
## AdventureExpansions.pack_too_old]: an older one keeps its ships in port).
static func can_tick(id: String, installed: Array[String]) -> bool:
	if not AdventurePlugins.valid(id):
		return false
	var offered := offered_packs(installed)
	for pack in AdventurePlugins.pack_ids(id):
		if not pack in offered:
			return false
	return AdventureExpansions.pack_too_old(id).is_empty()


## Whether every card pack plugin [param id] needs is ticked here.
func packs_ticked_for(id: String) -> bool:
	for pack in AdventurePlugins.pack_ids(id):
		if not pack in packs:
			return false
	return true


## A CARD PACK UNTICKED: [param pack] leaves [member packs], and every
## ticked plugin that needs it leaves [member adventures] with it — a
## plugin goes with its packs. The plugins unticked, by id: the Embark says
## so.
func untick_pack(pack: String) -> Array[String]:
	packs.erase(pack)
	var gone: Array[String] = []
	for id in adventures.duplicate():
		if pack in AdventurePlugins.pack_ids(id):
			adventures.erase(id)
			gone.append(id)
	return gone


## WRITTEN WHEN THE PLAYER EMBARKS, and read back the next time the
## screen opens, so a second visit opens on the hero of the first.
func remember() -> void:
	Settings.set_value(KEY_PREFIX + "portrait", portrait, false)
	Settings.set_value(KEY_PREFIX + "name", clean_name(player_name), false)
	Settings.set_value(KEY_PREFIX + "walker", walker, false)
	Settings.set_value(KEY_PREFIX + "color", color, false)
	Settings.set_value(KEY_PREFIX + "playmat_color", playmat_color, false)
	Settings.set_value(KEY_PREFIX + "playmat_type", playmat_type, false)
	Settings.set_value(KEY_PREFIX + "packs", ",".join(packs), false)
	Settings.set_value(KEY_PREFIX + "plugins", ",".join(adventures), false)
	Settings.set_value(KEY_PREFIX + "figure_colors", HeroColors.to_text(figure_colors), false)
	Settings.set_value(KEY_PREFIX + "card_rule", card_rule, false)
	Settings.set_value(KEY_PREFIX + "life_rule", AdventurePlayer.life_rule_of(life_rule), false)
	Settings.set_value(KEY_PREFIX + "card_hold", AdventurePlayer.card_hold_of(card_hold), false)
	Settings.set_value(KEY_PREFIX + "ban_list", ClassicBans.key_of(ban_list), false)
	Settings.set_value(KEY_PREFIX + "all_trader_cards", all_trader_cards, false)
	Settings.set_value(KEY_PREFIX + "sieges", AdventurePlayer.sieges_of(sieges), false)
	Settings.set_value(KEY_PREFIX + "creatures", AdventurePlayer.creatures_of(creatures), false)
	Settings.set_value(KEY_PREFIX + "notice_distance", AdventurePlayer.notice_distance_of(notice_distance), false)
	Settings.set_value(KEY_PREFIX + "life_start", AdventurePlayer.life_start_of(life_start), false)
	Settings.set_value(KEY_PREFIX + "ascetic", ascetic, false)
	Settings.set_value(KEY_PREFIX + "food_off", food_off, false)
	Settings.set_value(KEY_PREFIX + "life_checked_at_phase_end", life_checked_at_phase_end, false)
	Settings.set_value(KEY_PREFIX + "mulligan_any_hand", mulligan_any_hand, false)
	Settings.set_value(KEY_PREFIX + "borrowed_deck_hidden", borrowed_deck_hidden, false)
	Settings.set_value(KEY_PREFIX + "random_quest_spell", random_quest_spell, false)
	Settings.set_value(KEY_PREFIX + "ironman", ironman, false)
	Settings.set_value(KEY_PREFIX + "handicaps", JSON.stringify(Handicaps.cleaned(handicaps)), false)
	Settings.set_value(KEY_PREFIX + "difficulty", difficulty)


## THE HANDICAPS KEPT AS THE EMBARK IS LEFT without setting out (the
## smoothness campaign of 2026-12-07, F9: a list of thirty barred cards was
## lost to Leave): the key [method remember] writes for them — the player's
## list with them — and, with [param with_ironman], Ironman's; no other
## choice ([method remember] keeps those as the hero sets out).
func remember_handicaps(with_ironman: bool) -> void:
	if with_ironman:
		Settings.set_value(KEY_PREFIX + "ironman", ironman, false)
	Settings.set_value(KEY_PREFIX + "handicaps", JSON.stringify(Handicaps.cleaned(handicaps)))


## The choices remembered by [method remember], each checked: a colour,
## figure, style or difficulty that is not one, or a pack not in
## [param installed], falls back rather than reaching a world.
static func restore(installed: Array[String]) -> AdventureSetup:
	var setup := AdventureSetup.new()
	setup.portrait = String(Settings.get_value(KEY_PREFIX + "portrait", ""))
	setup.player_name = clean_name(String(Settings.get_value(KEY_PREFIX + "name", "")))
	var figure := String(Settings.get_value(KEY_PREFIX + "walker", ""))
	setup.walker = figure if figure in WALKERS else ""
	var key := String(Settings.get_value(KEY_PREFIX + "color", "white"))
	setup.color = key if not color_row(key).is_empty() else "white"
	var mat := String(Settings.get_value(KEY_PREFIX + "playmat_color", ""))
	setup.playmat_color = mat if not color_row(mat).is_empty() else ""
	var style := String(Settings.get_value(KEY_PREFIX + "playmat_type", RANDOM_TYPE))
	setup.playmat_type = style if style == RANDOM_TYPE or _is_style(style) else RANDOM_TYPE
	for id in String(Settings.get_value(KEY_PREFIX + "packs", "")).split(",", false):
		if id in offered_packs(installed) and not id in setup.packs:
			setup.packs.append(id)
	# The plugins remembered, those still installed and valid. (The retired
	# switch's preference, `expanded_adventure`, is never read.)
	for id in String(Settings.get_value(KEY_PREFIX + "plugins", "")).split(",", false):
		if AdventurePlugins.valid(id) and not id in setup.adventures:
			setup.adventures.append(id)
	# A ticked plugin goes with its card packs (the plugins window's rule,
	# [method tick_adventure]): one whose pack is gone since, or older now
	# than it asks, is not ticked.
	for id in setup.adventures.duplicate():
		if not setup.packs_ticked_for(id) or not can_tick(id, installed):
			setup.adventures.erase(id)
	setup.difficulty = clampi(int(Settings.get_value(KEY_PREFIX + "difficulty", 0)),
		0, DIFFICULTIES.size() - 1)
	# The rule remembered, else the on/off copy limit remembered before the
	# third rule.
	setup.card_rule = AdventurePlayer.card_rule_of(Settings.get_value(KEY_PREFIX + "card_rule", null),
		Settings.get_value(KEY_PREFIX + "copy_limit", true))
	setup.figure_colors = HeroColors.from_text(String(Settings.get_value(KEY_PREFIX + "figure_colors", "")))
	setup.life_rule = AdventurePlayer.life_rule_of(Settings.get_value(KEY_PREFIX + "life_rule", null))
	setup.card_hold = AdventurePlayer.card_hold_of(Settings.get_value(KEY_PREFIX + "card_hold", null))
	setup.ban_list = ClassicBans.key_of(Settings.get_value(KEY_PREFIX + "ban_list", null))
	var traders_kept: Variant = Settings.get_value(KEY_PREFIX + "all_trader_cards", false)
	setup.all_trader_cards = traders_kept is bool and bool(traders_kept)
	setup.sieges = AdventurePlayer.sieges_of(Settings.get_value(KEY_PREFIX + "sieges",
		AdventurePlayer.SIEGES_STEADY))
	setup.creatures = AdventurePlayer.creatures_of(Settings.get_value(KEY_PREFIX + "creatures",
		AdventurePlayer.CREATURES_NOTICE))
	setup.notice_distance = AdventurePlayer.notice_distance_of(Settings.get_value(KEY_PREFIX + "notice_distance", null))
	setup.life_start = AdventurePlayer.life_start_of(Settings.get_value(KEY_PREFIX + "life_start", null))
	var ascetic_kept: Variant = Settings.get_value(KEY_PREFIX + "ascetic", false)
	setup.ascetic = ascetic_kept is bool and bool(ascetic_kept)
	var food_kept: Variant = Settings.get_value(KEY_PREFIX + "food_off", false)
	setup.food_off = food_kept is bool and bool(food_kept)
	var life_kept: Variant = Settings.get_value(KEY_PREFIX + "life_checked_at_phase_end", false)
	setup.life_checked_at_phase_end = life_kept is bool and bool(life_kept)
	var mulligan_kept: Variant = Settings.get_value(KEY_PREFIX + "mulligan_any_hand", false)
	setup.mulligan_any_hand = mulligan_kept is bool and bool(mulligan_kept)
	var borrowed_kept: Variant = Settings.get_value(KEY_PREFIX + "borrowed_deck_hidden", false)
	setup.borrowed_deck_hidden = borrowed_kept is bool and bool(borrowed_kept)
	var random_kept: Variant = Settings.get_value(KEY_PREFIX + "random_quest_spell", false)
	setup.random_quest_spell = random_kept is bool and bool(random_kept)
	# Ironman remembered; never chosen, the difficulty's own default.
	var ironman_kept: Variant = Settings.get_value(KEY_PREFIX + "ironman", null)
	setup.ironman = bool(ironman_kept) if ironman_kept is bool else ironman_default(setup.difficulty)
	# The handicaps remembered, read as any outside word is ([method
	# Handicaps.cleaned]).
	var handicaps_kept: Variant = Settings.get_value(KEY_PREFIX + "handicaps", "")
	setup.handicaps = Handicaps.cleaned(JSON.parse_string(String(handicaps_kept))
		if handicaps_kept is String and String(handicaps_kept) != "" else null)
	return setup


## Every remembered choice, by its key's tail ([constant KEY_PREFIX]).
## The old expanded_adventure preference remains only so forget() cleans it.
const REMEMBERED: Array[String] = ["portrait", "name", "walker", "color",
	"playmat_color", "playmat_type", "packs", "plugins", "expanded_adventure", "difficulty", "figure_colors", "card_rule", "copy_limit",
	"life_rule", "card_hold", "ban_list", "all_trader_cards", "sieges", "creatures", "notice_distance", "life_start",
	"ascetic", "food_off", "life_checked_at_phase_end", "mulligan_any_hand", "borrowed_deck_hidden", "random_quest_spell", "ironman", "handicaps"]


## Forget the remembered hero, so the screen opens on the defaults.
static func forget() -> void:
	for key in REMEMBERED:
		Settings.clear_value(KEY_PREFIX + key)


static func _is_style(label: String) -> bool:
	for entry in DuelOptions.TERRITORY_TYPES:
		if String(entry["label"]) == label:
			return true
	return false
