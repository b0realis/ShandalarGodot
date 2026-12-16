class_name CardValue
extends RefCounted
## WHAT A CARD IS WORTH IN SHANDALAR (the owner, 2026-10-23: *"study how,
## which cards are available where and how the price of the cards is
## determined? (We will need this card value formula for future packs). If
## no formula is available try to devise a formula based on card stats that
## mimics the prices in the original"*). The 1997 game's own formula,
## `CalculateCardShopPrice` (1.3 004f1cce), written our way:
##
##  - a land 40;
##  - a creature `(ai + power + 3) · (toughness + 3) · 5`, half as much
##    again for each of a landwalk, regeneration, rules beyond plain
##    keywords, and banding, trample or first strike; three times for a
##    power pump and three times for a toughness pump; divided by its mana
##    value + 1 (flying adds nothing);
##  - an enchantment `(mana value + ai + 1) · 25`, twice with an activated
##    ability; a sorcery `(mana value + ai + 1) · 20`; an instant
##    `ai · 20 + (mana value + 1) · 40`, half again for an X; an artifact
##    `250 / (ai + generic mana + 2)`;
##  - then the rarity: uncommon twice (at least 100), rare four times (at
##    least 200), special eight times (at least 200); then the program's
##    staples (`extra_ability` 0x200) twice and its 0x400 cards half again.
##
## THE INPUTS. With the player's 1997 program imported
## (`adventure_cards.json`, `tools/import_original.py`) every number is the
## program's own and the base valuation is the 1997 price. Without it —
## and for every card the 1997 game never had, a pack's — the inputs are read off the
## card: its type, colours, cost, power and toughness, keywords and rules,
## and no card is a staple ([method derive]) — but the marks no reading
## gives, a dungeon's treasure, a card 1997 kept back and its power mark,
## come by name ([constant TREASURE], [constant KEPT_BACK], [constant
## POWER]), the base set by the printings ([method expansion]) and a land
## that makes no mana is of no colour, as the table has them. `ai`, the program's
## hand-tuned value, starts at its type's ([constant AI_BY_TYPE]: creature
## 1, enchantment 0, sorcery 0, instant −1, artifact 1 — tuned on the 1997
## prices under cross-validation, where the type's commonest value had
## priced creatures and sorceries a fifth too dear and artifacts,
## enchantments and instants a fifth too cheap) and is moved by what the card
## DOES (the owner: *"check also if card ruling/abilities can be
## incorporated into pricing … a general formula would be valuable (not a
## lookup table)"*): the engine's own reading of a card's abilities —
## removal, burn by its damage, card drawing, counters, mana, a creature's
## body and keywords ([method AutoDeck.score]) — against the middle of the
## 1997 base cards of its type, half a step for every two spreads
## ([constant STRENGTH_MIDDLE], [method strength_step]).
##
## HOW CLOSE (measured 2026-10-23 on the 339 cards a 1997 shop can sell,
## against the program's own prices): the card's own inputs give a price
## within a quarter of the 1997 one for 60 in 100 and within a half for 82
## (median 20% off; the type defaults tuned on nine tenths and measured on
## the tenth held out, ten times over: 59 and 82). The 1997 staples come
## out at the 53rd percentile of their type and rarity, against the 29th
## with no ability term. The 1997
## hand-tuned values follow no reading of the cards' strength — not their
## stats, nor their abilities (rank correlation -0.15 to 0.21 with the
## engine's rating). Fitted under ten-fold cross-validation on every
## feature the engine reads off a card — type, cost, body, keywords, its
## roles and effects, its rules' words — a ridge formula came within a
## quarter for 40 in 100, the 1997 structure times a fitted correction for
## 51, and even gradient boosting, no formula at all, for 47: the 1997
## structure is itself the best general formula, and the rest of a 1997
## price is hand-tuning no reading of the card predicts. So abilities move
## a price only by that half step, which keeps a strong pack card from
## coming cheap; a larger step, or a multiplier for strong cards, lost
## more of the match than it gained in ranking the staples.
##
## IN A TOWN (`RunTownBuyCardsScreen`): the base times (site type + 2) —
## three in a village, four in a town, five in a city; a card of no colour
## of the town's land costs half again when its colour goes with the town's
## first (or it is colourless), twice otherwise; then down to a multiple of
## 5, between 5 and 1000. SOLD (`SellPrice`, 004f1bcc): the same base and
## site, a card not exactly of the town's colours a third more when its
## colour goes with them, half again otherwise; down to a multiple of 5.
## [QoL, 2026-10-31] Resale cannot exceed that same town's purchase price:
## 1997's equality/overlap mismatch on mixed terrain and its purchase-only
## 1000-gold ceiling otherwise allowed buying a card and selling it back
## for more. Prices between different towns still vary.

## The 1997 card types and colour bits.
const LAND := 1
const CREATURE := 2
const ENCHANTMENT := 4
const SORCERY := 8
const INSTANT := 16
const INTERRUPT := 32
const ARTIFACT := 64
const COLORLESS := 1
const COLOR_BITS := {"black": 2, "blue": 4, "green": 8, "red": 16, "white": 32}
## `ai_base_value` by type where the program's own is not at hand.
const AI_BY_TYPE := {CREATURE: 1, ENCHANTMENT: 0, SORCERY: 0, INSTANT: -1, INTERRUPT: -2, ARTIFACT: 1}
## The middle and the spread (median and median deviation) of the engine's
## rating ([method AutoDeck.score]) over the 1997 base cards of each type.
const STRENGTH_MIDDLE := {CREATURE: [1.8, 0.54], SORCERY: [0.88, 0.274], INSTANT: [0.96, 0.2],
	ARTIFACT: [1.118, 0.387], ENCHANTMENT: [0.946, 0.172]}
## The colours each colour goes with (the 1.3 preference table: black with
## red and blue, blue with black and white, green with white and red, red
## with green and black, white with blue), by 1997 colour bit.
const GOES_WITH := {2: [2, 16, 4], 4: [4, 2, 32], 8: [8, 32, 16], 16: [16, 8, 2], 32: [32, 4, 32]}
## The ability bits the formula reads: `static_ability` landwalks 0x1F,
## banding, trample and first strike 0x1C0, regeneration 0x200;
## `extra_ability` an enchantment's activated ability 0x3, a power pump
## 0x8, a toughness pump 0x10, the staples 0x200 and 0x400.
const LANDWALK := 0x1F
const FIGHTING := 0x1C0
const REGENERATES := 0x200
const ACTIVATED := 0x3
const PUMP_POWER := 0x8
const PUMP_TOUGHNESS := 0x10
const STAPLE := 0x200
const FAVOURED := 0x400
## Two marks of `extra_ability` no reading of a card gives, which a card
## read without the 1997 table carries by name ([method derive]; part C
## stage C3, h6-2, h6-3): 0x100 a dungeon's treasure (all 28 of
## [constant ShandalarWorld.DUNGEON_CARDS] — the bit 1997's world generator
## picks them by, world_generation.c:808 — special in a shop, a rare in a
## lair's pool: only 8 of them carry 0x80 as well, and nothing here reads
## 0x80 alone); 0x800 a card 1997 kept from its trades and its castles'
## picks (visitLocation.c 1839), [constant KEPT_BACK_1997].
const TREASURE := 0x100
const KEPT_BACK := 0x800
## The cards the 1997 table marks 0x800, by the engine's names — its 23
## rows but Blank Slot 13, which is no card (the owner, 2026-10-28: without
## the table, trades and castle picks "follow 1997's own marks"). Being
## restricted marks nothing: 1997 marked none of the restricted cards but
## the treasures (Channel 0x1000, Fastbond 0), so Channel, Fastbond and the
## ante cards are traded with the table or without it.
const KEPT_BACK_1997: Array[String] = ["Bottle of Suleiman", "Call from the Grave",
	"Diamond Valley", "Elephant Graveyard", "Gem Bazaar", "Ifh-Bíff Efreet", "Junún Efreet",
	"Juzám Djinn", "King Suleiman", "Mana Crypt", "Mijae Djinn", "Nalathni Dragon",
	"Necropolis of Azar", "Orcish Catapult", "Pandora's Box", "Power Struggle",
	"Prismatic Dragon", "Rainbow Knights", "Serendib Djinn", "Serendib Efreet",
	"Windseeker Centaur", "Ydwen Efreet"]
## The mark 1997's table gives its power cards (`extra_ability` 0x80; the
## 0.50.65 bug campaign, k6-2), which a card read without the table
## carries by name, [constant POWER_1997]: special in a shop's rarity
## ([method CardShop.shop_rarity]) and never in its stock ([method
## CardShop.stock]).
const POWER := 0x80
## The cards the table marks 0x80, by the engine's names: eight treasures
## (0x100 as well) and four cards more — the one of them of the base set,
## Ironclaw Orcs, no 1997 shop sold.
const POWER_1997: Array[String] = ["Ali from Cairo", "Ancestral Recall", "Black Lotus",
	"Mox Emerald", "Mox Jet", "Mox Pearl", "Mox Ruby", "Mox Sapphire",
	"Copper Tablet", "Gauntlet of Might", "Ironclaw Orcs", "Psionic Blast"]
## THE STRONG PACK CARDS (0.60.14, the owner's pack rulings of 2026-11-03:
## "Strong cards marked special" — never in shops, 4 amulets: Necropotence,
## Force of Will, Lion's Eye Diamond, the Tutors, Mox Diamond, Survival of
## the Fittest, Wasteland, Lotus Petal, Hymn…) [ours]: each carries
## [constant POWER] by name, as 1997's own power cards carry it — special in
## a shop's rarity, so never in a shop's place ([method
## CardShop.shop_rarity]), four amulets in a trade, the special budget in a
## duel's spoils, priced special. A card of a numbered pack only (the base
## keeps 1997's own marks); the one list to edit. The pack cards on the
## adventure's ban lists ([ClassicBans], any of the three) but the two ante
## cards, which are ruled apart ([method AdventurePacks.pools]); then the
## owner's names those lists miss; then the packs' other Tutors; then the
## Urza block's (Pack 10, the owner's pick of 2026-11-06: "the cards banned
## or restricted in their day" — the five the ban lists hold first).
const STRONG_PACK_CARDS: Array[String] = [
	"Brainstorm", "Demonic Consultation", "Flash", "Lion's Eye Diamond", "Lotus Petal",
	"Merchant Scroll", "Mystical Tutor", "Necropotence", "Vampiric Tutor",
	"Ancient Tomb", "City of Traitors", "Force of Will", "Hymn to Tourach", "Mox Diamond",
	"Survival of the Fittest", "Wasteland",
	"Cruel Tutor", "Enlightened Tutor", "Personal Tutor", "Sylvan Tutor", "Worldly Tutor",
	"Memory Jar", "Tinker", "Tolarian Academy", "Windfall", "Yawgmoth's Will",
	"Fluctuator", "Frantic Search", "Gaea's Cradle", "Grim Monolith", "Serra's Sanctum",
	"Time Spiral", "Voltaic Key", "Yawgmoth's Bargain",
]
## THE 1997 BASE SETS (`expansion` & 0xC1, the bits the shops, the riddles
## and the copy limit read): 0x1 Fourth Edition, 0x40 the Astral cards, 0x80
## the cards that came with the game (the HarperPrism promotions, `phpr`:
## Giant Badger, Mana Crypt, Nalathni Dragon, Sewers of Estark, Windseeker
## Centaur; Arena, which the table lacks); 0x2 here for any other card.
## Read off the printings without the table ([method expansion]); it agrees
## with the table on every card of it.
const FOURTH_EDITION := 0x1
const OTHER_SET := 0x2
const ASTRAL := 0x40
const CAME_WITH_THE_GAME := 0x80
const BASE_SETS := FOURTH_EDITION | ASTRAL | CAME_WITH_THE_GAME
const KEYWORD_WORDS: Array[String] = ["flying", "banding", "trample", "first strike",
	"swampwalk", "islandwalk", "forestwalk", "mountainwalk", "plainswalk"]

## The 1997 card lists' own spellings of cards the engine names otherwise
## (beside those that differ only in case, marks and accents: "Circle of
## Protection Black", "Juzam Djinn").
const SPELLED_1997 := {"Argivian Archaeoligist": "Argivian Archaeologist",
	"Ashnod's Alter": "Ashnod's Altar", "Circle of Protection from Artifacts": "Circle of Protection: Artifacts",
	"Cyclopian Mummy": "Cyclopean Mummy", "Disrupting Sceptre": "Disrupting Scepter",
	"Hypnotic Spectre": "Hypnotic Specter", "Ivory Guardiands": "Ivory Guardians",
	"Kobold Drill Sergent": "Kobold Drill Sergeant", "Mons Goblin Raiders": "Mons's Goblin Raiders",
	"Necropolis of Azaar": "Necropolis of Azar", "Ressurection": "Resurrection",
	# Two Astral cards 1997 named otherwise (part C stage C3, h6-1): unread,
	# both fell to derived facts with no 0x800 and were offered in trades.
	"Power Junction": "Power Struggle", "Knights of the Rainbow Vale": "Rainbow Knights",
	"Tablets of Epityr": "Tablet of Epityr", "Tawnos' Coffin": "Tawnos's Coffin",
	"Tawnos' Wand": "Tawnos's Wand", "Tawnos' Weaponry": "Tawnos's Weaponry",
	"Turndra Wolves": "Tundra Wolves", "Veduran Enchantress": "Verduran Enchantress",
	"Vesuvan Doppleganger": "Vesuvan Doppelganger", "Yotian Soldiers": "Yotian Soldier"}
## Accented letters read as their plain ones in a name's key.
const PLAIN_LETTERS := {"á": "a", "à": "a", "â": "a", "ä": "a", "é": "e", "è": "e", "ê": "e",
	"í": "i", "î": "i", "ó": "o", "ô": "o", "ö": "o", "ú": "u", "û": "u", "ü": "u", "ñ": "n"}

static var _imported: Dictionary = {}
static var _imported_read := false
static var _keys: Dictionary = {}
static var _scorer: AutoDeck
## THE FACTS READ ([method facts]), by card name, read-only: the shop's
## stock, the trades, the riddles and the lairs each ask for the same ~900
## base cards, and reading a card the program never had is not cheap
## ([method derive]: the engine's rating, the rules' words). Names only,
## never a [CardData].
static var _facts_read: Dictionary = {}
## The card pool's revision the tables above were read against — the
## imported table's names, the name keys, the facts (−1: none read yet).
## They are read again when the pool changes ([method pool_moved]).
static var _read_at := -1


## WHETHER A TABLE READ FROM THE CARD POOL IS STALE: [param read_at] the
## pool's [member CardRegistry.revision] when the table was read, −1 for
## not read yet. The pool is rebuilt when a pack is turned on or off, and
## its revision moves on; every adventure table built from it — these
## facts, the shops' stock ([CardShop]), the trades' cards ([CardTrade]),
## the riddles' ([CardRiddle]), the seller's hints ([CardHints]) — is read
## again then.
static func pool_moved(read_at: int) -> bool:
	return read_at != -1 and read_at != CardRegistry.revision


## The tables read again if the pool has moved on, and marked as read
## against the pool as it stands.
static func _follow_pool() -> void:
	if pool_moved(_read_at):
		forget()
	_read_at = CardRegistry.revision


## The 1997 program's entry for [param card_name] (`adventure_cards.json`,
## its names the engine's: [method engine_name]), or `{}`.
static func original(card_name: String) -> Dictionary:
	_follow_pool()
	if not _imported_read:
		_imported_read = true
		_imported = {}
		var table: Dictionary = GameSkin.metadata("adventure_cards").get("cards", {})
		for name_1997 in table:
			var ours := engine_name(String(name_1997))
			if ours != "" and not _imported.has(ours):
				_imported[ours] = table[name_1997]
	return _imported.get(card_name, {})


## The engine's name for a card the 1997 card lists name [param name_1997]
## (`Info.csv`), or "" for none (a token, an empty row).
static func engine_name(name_1997: String) -> String:
	_follow_pool()
	if CardRegistry.has_card(name_1997):
		return name_1997
	var spelled := String(SPELLED_1997.get(name_1997, ""))
	if spelled != "" and CardRegistry.has_card(spelled):
		return spelled
	if _keys.is_empty():
		for card_name in CardRegistry.all_names():
			_keys[name_key(String(card_name))] = String(card_name)
	return String(_keys.get(name_key(name_1997), ""))


## A name's key: its letters and digits, lower case, accents plain.
static func name_key(card_name: String) -> String:
	var out := ""
	for letter in card_name.to_lower():
		var plain := String(PLAIN_LETTERS.get(letter, letter))
		if (plain >= "a" and plain <= "z") or (plain >= "0" and plain <= "9"):
			out += plain
	return out


## Forget the imported table and the facts read from it (a skin imported
## again, the card pool changed, a test).
static func forget() -> void:
	_imported = {}
	_imported_read = false
	_keys = {}
	_facts_read = {}
	_read_at = -1


## THE FORMULA'S INPUTS for [param data]: the 1997 program's own when it was
## imported, else read off the card (`derived` true). Read once for a card
## of the registry and kept ([member _facts_read]) while the pool stands —
## the dictionary is read-only, shared by every caller; a card made apart
## from the registry (a test's) is read each time and never kept under its
## name.
static func facts(data: CardData) -> Dictionary:
	_follow_pool()
	var key := data.card_name
	if not (CardRegistry.has_card(key) and CardRegistry.get_card(key) == data):
		return _read_facts(data)
	if not _facts_read.has(key):
		var out := _read_facts(data)
		out.make_read_only()
		_facts_read[key] = out
	return _facts_read[key]


## THE FACTS KEPT ([member _facts_read]) for the card pool as it stands, by
## name — read-only for the caller: what [method facts] gives for the
## registry's card of that name. A walk over many names (the hero's bag,
## [method Quests.cards_for_quest]) reads them at once and asks [method
## facts] only for a name not in it (smoothness campaign of 2026-12-16,
## sadv-4: the registry asked twice and the cache once for each of 3,000
## names, 15 ms a walk).
static func kept_facts() -> Dictionary:
	_follow_pool()
	return _facts_read


static func _read_facts(data: CardData) -> Dictionary:
	return read_aside(data, imported_table())


## THE FACTS READ APART FROM EVERY CACHE (0.60.15, the owner's ruling of
## 2026-11-03: "Prewarm pack prices"), safe on a worker thread ([method
## AdventurePacks.warm]): what [method facts] reads for [param data] — the
## 1997 table's row from [param table] ([method imported_table], taken on
## the main thread), else [method derive] with [param scorer] (a worker's
## own [AutoDeck]: its scores are a cache) — touching no table of this
## class. The card pool and the catalogues it reads must be complete and
## stand still while it runs. [method facts] reads through it, so the two
## agree.
static func read_aside(data: CardData, table: Dictionary, scorer: AutoDeck = null) -> Dictionary:
	var own: Dictionary = table.get(data.card_name, {})
	if not own.is_empty():
		var out := own.duplicate()
		out["derived"] = false
		return out
	return derive(data, scorer)


## The 1997 program's table as [method original] reads it (by the engine's
## names), read now if it was not — main thread. The same dictionary until
## the tables are read again ([method forget]).
static func imported_table() -> Dictionary:
	original("")
	return _imported


## FACTS READ APART ([method read_aside]: a worker's, [method
## AdventurePacks.settle_warm]) kept as [method facts] would have kept them
## — main thread; [param read] (name -> read-only facts) of cards of the pool
## as it stands, read against the 1997 table as [method imported_table]
## gives it now. Facts already kept win: returned are those cards, by name,
## with the facts kept for them.
static func adopt(read: Dictionary) -> Dictionary:
	_follow_pool()
	var kept := {}
	for card_name in read:
		if _facts_read.has(card_name):
			kept[card_name] = _facts_read[card_name]
		else:
			_facts_read[card_name] = read[card_name]
	return kept


## The inputs read off the card itself, for a card the program never had.
## [param scorer]: the [AutoDeck] whose rating it reads — a worker's own
## ([method read_aside]); none, this class's.
static func derive(data: CardData, scorer: AutoDeck = null) -> Dictionary:
	var kind := LAND
	if data.is_creature():
		kind = CREATURE
	elif data.is_type(Mtg.CardType.ARTIFACT):
		kind = ARTIFACT
	elif data.is_type(Mtg.CardType.ENCHANTMENT):
		kind = ENCHANTMENT
	elif data.is_type(Mtg.CardType.SORCERY):
		kind = SORCERY
	elif data.is_type(Mtg.CardType.INSTANT):
		kind = INSTANT
	var color := color_bits(data.color_mask())
	# A land wears the colours of its land types, as the 1997 card table
	# gave them (a Mountain red, Badlands black and red) — and a land that
	# makes no mana none at all, as the table's Oasis, Bazaar of Baghdad,
	# Diamond Valley and Island of Wak-Wak (every land of it without a mana
	# ability, and no other): no town sells it (the 0.50.65 bug campaign,
	# k6-2).
	if kind == LAND:
		color = land_colors(data) if not data.mana_abilities.is_empty() else 0
	var pips := 0
	for hue in data.cost.colored:
		if hue != Mtg.ManaColor.C:
			pips += int(data.cost.colored[hue])
	var text := data.oracle_text.to_lower()
	var static_bits := 0
	if not data.landwalk.is_empty():
		static_bits |= 0x1
	if data.keywords.has(Mtg.Keyword.BANDING) or data.keywords.has(Mtg.Keyword.TRAMPLE) \
			or data.keywords.has(Mtg.Keyword.FIRST_STRIKE):
		static_bits |= 0x40
	if text.contains("regenerate"):
		static_bits |= REGENERATES
	var extra := 0
	if kind == ENCHANTMENT and not data.activated_abilities.is_empty():
		extra |= 0x1
	var pump := RegEx.create_from_string("\\{[^}]+\\}[^:\\n]*: [^\\n]*gets \\+([0-9x])/\\+([0-9x])")
	for found in pump.search_all(text):
		if found.get_string(1) != "0":
			extra |= PUMP_POWER
		if found.get_string(2) != "0":
			extra |= PUMP_TOUGHNESS
	extra |= named_marks(data.card_name)
	return {"type": kind | (ARTIFACT if kind == CREATURE and data.is_type(Mtg.CardType.ARTIFACT) else 0),
		"color": color, "cc0": pips, "cc1": -1 if data.cost.has_x else data.cost.generic,
		"power": maxi(data.power, 0), "tough": maxi(data.toughness, 0),
		"static": static_bits, "extra": extra,
		"ai": clampi(int(AI_BY_TYPE.get(kind, 0)) + strength_step(data, kind, scorer), -2, 3),
		"vanilla": _plain(text), "rarity": rarity(data.card_name), "exp": expansion(data.card_name),
		"derived": true}


## The `extra_ability` marks a card read without the 1997 table carries by
## name ([method derive]): [constant TREASURE], [constant KEPT_BACK],
## [constant POWER] — the table's own on every card of it; a strong pack
## card's power mark ([constant STRONG_PACK_CARDS]). Cheap: the shop reads
## them before any card's facts ([method CardShop.stock]).
static func named_marks(card_name: String) -> int:
	var marks := 0
	if is_treasure(card_name):
		marks |= TREASURE
	if card_name in KEPT_BACK_1997:
		marks |= KEPT_BACK
	if card_name in POWER_1997 or card_name in STRONG_PACK_CARDS:
		marks |= POWER
	return marks


## [param card_name]'s 1997 `expansion` read off its printings (the
## 0.50.65 bug campaign, k6-2: without the table the shops sold Unlimited's
## cards 1997 never stocked and none of the Astral ones): [constant
## FOURTH_EDITION], [constant ASTRAL], [constant CAME_WITH_THE_GAME], else
## [constant OTHER_SET].
static func expansion(card_name: String) -> int:
	if CardRegistry.printed_rarity(card_name, "4ed") != "":
		return FOURTH_EDITION
	if CardRegistry.printed_rarity(card_name, "past") != "":
		return ASTRAL
	if CardRegistry.printed_rarity(card_name, "phpr") != "":
		return CAME_WITH_THE_GAME
	return OTHER_SET


## Whether [param card_name] is one of the dungeons' 28 treasures
## ([constant ShandalarWorld.DUNGEON_CARDS]).
static func is_treasure(card_name: String) -> bool:
	for row in ShandalarWorld.DUNGEON_CARDS:
		if String(row[1]) == card_name:
			return true
	return false


## How many half steps of the hand-tuned value [param data]'s abilities are
## worth over the middle of its type ([constant STRENGTH_MIDDLE]), rated by
## [param scorer] (none: this class's own).
static func strength_step(data: CardData, kind: int, scorer: AutoDeck = null) -> int:
	var middle: Array = STRENGTH_MIDDLE.get(kind, [])
	if middle.is_empty():
		return 0
	if scorer == null:
		if _scorer == null:
			_scorer = AutoDeck.new()
		scorer = _scorer
	return roundi(0.5 * (scorer.score(data) - float(middle[0])) / float(middle[1]))


## A land's 1997 colour bits by its land types (swamp black, island blue,
## forest green, mountain red, plains white), colourless without one.
static func land_colors(data: CardData) -> int:
	var bits := 0
	for pair in [["swamp", 2], ["island", 4], ["forest", 8], ["mountain", 16], ["plains", 32]]:
		if String(pair[0]) in data.subtypes:
			bits |= int(pair[1])
	return bits if bits != 0 else COLORLESS


## The 1997 colour bits of a card of colour mask [param mask]
## ([enum Mtg.ManaColor]): colourless 1.
static func color_bits(mask: int) -> int:
	var bits := 0
	for pair in [[Mtg.ManaColor.B, 2], [Mtg.ManaColor.U, 4], [Mtg.ManaColor.G, 8],
			[Mtg.ManaColor.R, 16], [Mtg.ManaColor.W, 32]]:
		if mask & int(pair[0]) != 0:
			bits |= int(pair[1])
	return bits if bits != 0 else COLORLESS


## A card's rarity for the shop, 1 common to 3 rare, 4 special: its first
## printing's (closest to the 1997 game's own list: it agrees on 84 in 100
## of the cards a shop sells, Fourth Edition's on 76), an Astral card
## special. A numbered pack's card: its original printing's, in the trusted
## catalogue of the pack that introduced it ([method
## AdventurePacks.printed_rarity]; 0.60.14, the owner's pack rulings of
## 2026-11-03: "Rarity is deterministic") — the card pool's first printing
## was whichever pack Options switched on first (Wood Elves Portal's rare
## with Portal on, Exodus's common without it).
static func rarity(card_name: String) -> int:
	if CardRegistry.printed_rarity(card_name, "past") != "":
		return 4
	var word := ""
	if CardRegistry.has_card(card_name) and not CardTrade.in_adventure(card_name):
		word = AdventurePacks.printed_rarity(card_name)
	var rank := rank_of(word if word != "" else CardRegistry.rarity_of(card_name))
	return rank if rank != 0 else 1


## A rarity's word as the shop's rank: 1 common, 2 uncommon, 3 rare
## (mythic too), 4 special; 0 for no word (or one no rank reads).
static func rank_of(word: String) -> int:
	match word.to_lower():
		"common":
			return 1
		"uncommon":
			return 2
		"rare", "mythic":
			return 3
		"special":
			return 4
	return 0


## Whether [param card_name] is of the base sets the 1997 shops sell
## ([constant BASE_SETS], [method expansion]): Fourth Edition, the Astral
## cards and those that came with the game. [The 0.50.65 bug campaign,
## k6-2: Unlimited or Fourth Edition until then — 65 of Unlimited's cards
## the table marks 0x2 counted in, the Astral cards and the promotions out.]
static func is_base(card_name: String) -> bool:
	return expansion(card_name) & BASE_SETS != 0


## Rules text that is nothing but plain keywords (the program's `card_dummy`).
static func _plain(text: String) -> bool:
	var rest := text
	for word in KEYWORD_WORDS:
		rest = rest.replace(word, "")
	for mark in [",", ".", "(", ")", " ", "\n"]:
		rest = rest.replace(mark, "")
	return rest == ""


## THE 1997 PRICE BEFORE THE TOWN (`CalculateCardShopPrice`).
static func base_price(data: CardData) -> int:
	return price_of(facts(data))


## The formula on inputs [param f] (see [method facts]).
static func price_of(f: Dictionary) -> int:
	var kind := int(f.get("type", LAND))
	var ai := int(f.get("ai", 0))
	var cc0 := int(f.get("cc0", 0))
	var generic := absi(int(f.get("cc1", 0)))
	var value := 40
	var static_bits := int(f.get("static", 0))
	var extra := int(f.get("extra", 0))
	if kind & CREATURE != 0:
		# A `*` is kept as 0x4000 over the printed part (1997's card table).
		var power := maxi(int(f.get("power", 0)), 0) & ~0x4000
		var tough := maxi(int(f.get("tough", 0)), 0) & ~0x4000
		value = (ai + power + 3) * (tough + 3) * 5
		if static_bits & LANDWALK != 0:
			value = value * 3 / 2
		if static_bits & REGENERATES != 0:
			value = value * 3 / 2
		if not bool(f.get("vanilla", true)):
			value = value * 3 / 2
		if static_bits & FIGHTING != 0:
			value = value * 3 / 2
		if extra & PUMP_POWER != 0:
			value *= 3
		if extra & PUMP_TOUGHNESS != 0:
			value *= 3
		value = _div(value, cc0 + generic + 1)
	elif kind == ENCHANTMENT:
		value = (generic + cc0 + ai + 1) * 25
		if extra & ACTIVATED != 0:
			value *= 2
	elif kind == SORCERY:
		value = (generic + cc0 + ai + 1) * 20
	elif kind == ARTIFACT:
		value = _div(250, ai + generic + 2)
	elif kind == INSTANT or kind == INTERRUPT:
		value = ai * 20 + (generic + cc0 + 1) * 40
		if int(f.get("cc1", 0)) == -1:
			value = value * 3 / 2
	# Power, the restricted and the Astral cards are special (`GetCardRarity`).
	var rank := int(f.get("rarity", 1))
	if extra & 0x180 != 0 or int(f.get("exp", 1)) == 0x40:
		rank = 4
	match rank:
		2:
			value = clampi(value * 2, 100, 9999)
		3:
			value = clampi(value * 4, 200, 9999)
		4:
			value = clampi(value * 8, 200, 9999)
	if extra & STAPLE != 0:
		value *= 2
	if extra & FAVOURED != 0:
		value = value * 3 / 2
	return value


## C's division, toward zero.
static func _div(a: int, b: int) -> int:
	if b == 0:
		return 0
	var q := absi(a) / absi(b)
	return q if (a >= 0) == (b > 0) else -q


## The first of the five colours (black, blue, green, red, white) in
## [param bits], or 0.
static func first_color(bits: int) -> int:
	for bit in [2, 4, 8, 16, 32]:
		if bits & bit != 0:
			return bit
	return 0


## Whether a card of colour [param card_bits] goes with land of colour
## [param tile_bits] at [param level] (`is_card_color_compatible_with_mask`):
## colourless always; else its first colour among the land's first
## colour's first [param level] companions.
static func goes_with(card_bits: int, tile_bits: int, level: int) -> bool:
	if card_bits == COLORLESS or tile_bits == COLORLESS:
		return true
	var mine := first_color(card_bits)
	var row: Array = GOES_WITH.get(first_color(tile_bits), [])
	for i in mini(level, row.size()):
		if int(row[i]) == mine:
			return true
	return level > 3


## THE PRICE IN A TOWN: [param data] at a site of [param site_type] (1
## village … 3 city) on land of colours [param tile_bits]
## ([method ShandalarWorld.magic_mask]) — on [param given] facts when a
## campaign reads the card otherwise ([method AdventurePacks.facts]: a Fifth
## Edition printing), else its own.
static func buy_price(data: CardData, site_type: int, tile_bits: int, given := {}) -> int:
	var f := given if not given.is_empty() else facts(data)
	var value := price_of(f) * (site_type + 2)
	value = land_markup(value, int(f.get("color", COLORLESS)), tile_bits)
	return clampi(_div(value, 50) * 5, 5, 1000)


## THE LAND'S COLOUR ON A PRICE — a town's (`RunTownBuyCardsScreen`) and
## the Nomad's (`BuyAnyCardFromTown`, visitLocation.c 4054–4065): [param
## value] for a card of colour [param card_bits] on land of colours
## [param tile_bits] — as it is when the card is of a colour of the land;
## else half again when its colour goes with the land's (a colourless card
## always does), twice otherwise (a card of no colour at all too: the
## program's Oasis, Bazaar of Baghdad).
static func land_markup(value: int, card_bits: int, tile_bits: int) -> int:
	if tile_bits & card_bits != 0:
		return value
	if card_bits != 0 and goes_with(tile_bits, card_bits, 3):
		return value * 3 / 2
	return value * 2


## WHAT A TOWN PAYS for [param data] (`SellPrice`), capped at its own asking
## price [QoL]. This also keeps the builder's quotes and worth ranges in step.
## [param given]: as [method buy_price]'s.
static func sell_price(data: CardData, site_type: int, tile_bits: int, given := {}) -> int:
	var f := given if not given.is_empty() else facts(data)
	var value := price_of(f) * (site_type + 2)
	var color := int(f.get("color", COLORLESS))
	if color != tile_bits and color != 0:
		if goes_with(tile_bits, color, 3):
			value = value * 4 / 3
		else:
			value = value * 3 / 2
	return mini(_div(value, 50) * 5, buy_price(data, site_type, tile_bits, f))
