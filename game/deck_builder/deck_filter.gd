class_name DeckFilter
extends RefCounted
## WHICH CARDS THE INVENTORY SHOWS — the 1997 Deck Builder's four Filter
## groups, ported from s30's `collectionFilter`
## (`game/screens/edit_deck_filter.go`) but with the ORIGINAL's polarity,
## which is the opposite of s30's and is stated outright in the manual
## (ch.10, "Filters Galore"):
##
## > *"Every one of these buttons is a toggle switch; when the button is
## > depressed, it is on, and the cards that correspond to that filter are
## > displayed. When the button is up, it's off, and cards represented by
## > that button are eliminated (temporarily, of course) from those shown."*
##
## So a fresh filter has EVERY button ON and shows the whole pool; you
## switch things OFF. s30 inverts this (nothing lit = everything, light
## red = only red). The owner's rule is that the original wins on
## behaviour and s30 on structure, so the toggles, the grouping and
## [method apply] are s30's and the polarity is 1997's.
##
## And the combination rule, also verbatim:
##
## > *"Within each set of buttons, the filters are additive… Between sets,
## > however, the filters are exclusive. That means, for example, that if
## > you have Green and Instants both depressed, you'll see only green
## > instants… if you chose an odd filter combination, like Enchantments
## > and Trample, no cards would show up at all."*
##
## Two 1997 exemptions fall out of the manual and are implemented as
## written: a LAND ignores the Color Filters entirely (*"so long as the
## Land filter is active, all lands are displayed, regardless of which
## Color Filters are on — and no matter what color mana the lands
## produce"*), and so does any colourless card (*"there's no Color Filter
## for colorless cards. In order to see land, artifacts, and any other
## cards which have no color, you must use the next group of filters."*).
##
## THE MINI-MENUS. *"You can also right-click on some of the filter buttons
## to open a mini-menu of options. These represent sub-groups of that
## filter."* The audit pass (2026-08-31) added the three the string table
## spells out and our card data can answer — `@LAND`, `@ARTIFACT` and the
## `@POWER`/`@TOUGHNESS` pair — on top of the `@GOLD` and `@CASTCOST` the
## building pass shipped. The fourth pass (2026-09-06) built the last five
## — `@CREATURE`, `@ENCHANTMENT`, `@ABILITY`, `@RARITY` and `@ARTIST` —
## on the `@LONGLIST` window the first two needed; see [constant SHIPPED].
##
## Pure logic, no Nodes: the screen owns one of these and the tests drive
## it directly (tests/ui/test_deck_filter.gd).
##
## EVERY MUTATION BUMPS [member revision]. The screen filters 800 cards to
## fill the Inventory and must not do that on every card click, so it
## re-runs [method apply] only when this number moves — and the cached
## colour/type bit masks this class matches on are rebuilt from the same
## number, so a mutation that did not bump it would filter by the state
## before the click.
##
## `Select All` / `Clear All` (`@LONGLIST`) are [method select_all] and
## [method clear_all], recovered by the second audit pass: a strip of
## twenty-three toggles needs a way back from them.
##
## THE FILTER WINDOW (2026-09-06). The five sub-filters of [constant
## SHIPPED] are long lists — ninety creature types, fifty painters — and
## the strip had no room for three more medallions, so they live in ONE
## window with a page each, opened by the funnel medallion that closes
## the Other Filters group ([method FilterBar.window_pages]). The state
## is all here; [method lists_active], [method window_snapshot] and
## [method window_restore] are what the window and its Cancel need.

## Sort orders the builder offers. `Sort deck` itself is the DECK's order
## and lives on [DeckModel]; this is the INVENTORY's.
enum Sort { NAME, COST, TYPE, COLOR, SET, RARITY }

## `@GOLD` (`s30/assets/text/Menus.txt:314`) — the Gold button's right-click
## mini-menu, in its own words: "All &gold cards" / "&Matching all selected
## color buttons" / "Matching &any selected color button".
enum Gold { ALL, MATCH_ALL, MATCH_ANY }

## `@CASTCOST` (`s30/assets/text/Menus.txt:347`) — "&Greater than or equal
## to" / "&Less than or equal to" / "&Equal to" / "&X cost". OFF is ours:
## the original's Casting Cost button is itself a toggle, and OFF is that
## button up.
##
## The string table wins over the manual here. The manual's prose calls
## these "Greater than" and "Less than" (*"limits the displayed cards to
## those with a casting cost larger than the number you choose"*), but the
## menu the program actually drew says "or equal to" — so the comparison
## is inclusive and the labels are the table's.
enum Cost { OFF, GE, LE, EQ, HAS_X }

## `@POWER` / `@TOUGHNESS` (`Menus.txt:354`, `:360`) — both are the same
## three: "&Greater than or equal to" / "&Less than or equal to" /
## "&Equal to". OFF is the button up.
enum Rank { OFF, GE, LE, EQ }

## `@LAND` (`Menus.txt:320`) — the Land button's mini-menu: "&Land and
## Mana" / "Land &only" / "&Mana only", *"three mutually exclusive
## options"*. In 1997 the first was the default and the manual says
## exactly what it does: *"this filters in all land and all other cards
## capable of producing mana."*
##
## [QoL] The default here is `Land only`. The 1997 default pulls every
## mana creature under the Land button — Apprentice Wizard, Llanowar
## Elves, Birds of Paradise — which the owner rejected on 2026-09-07:
## *"No apprentice wizard should still be a creature."* The three options
## stay, so `Land and Mana` is one right-click away for anyone who wants
## the manual's reach.
enum Land { LAND_AND_MANA, LAND_ONLY, MANA_ONLY }

## `@ENCHANTMENT` (`Menus.txt:338`) — the Enchantments button's mini-menu:
## "&Enchantments / &World / &Land / &Creature / &Artifact / E&nchant",
## six independent checks, all on to begin with. The first is the plain
## global enchantment (neither an Aura nor a World); the other five are
## what an Aura is cast on, read from [member CardData.aura_target] —
## `check_enchantments`, `deckdll.cpp:7015`.
enum Aura { ENCHANTMENTS, WORLD, LAND, CREATURE, ARTIFACT, ENCHANT }

const AURA_LABELS := {
	Aura.ENCHANTMENTS: "Enchantments", Aura.WORLD: "World", Aura.LAND: "Land",
	Aura.CREATURE: "Creature", Aura.ARTIFACT: "Artifact", Aura.ENCHANT: "Enchant",
}

## `@RARITY` (`Menus.txt:384`) — "&Common / &Uncommon / &Rare / R&estricted /
## &Banned", ORed while the filter is enabled (`check_rarity`,
## `deckdll.cpp:7107`). Restricted and Banned are the two tournament lists
## ([constant DeckFormat.RESTRICTED], [constant DeckFormat.BANNED]).
enum Rarity { COMMON, UNCOMMON, RARE, RESTRICTED, BANNED }

const RARITY_LABELS := {
	Rarity.COMMON: "Common", Rarity.UNCOMMON: "Uncommon", Rarity.RARE: "Rare",
	Rarity.RESTRICTED: "Restricted", Rarity.BANNED: "Banned",
}

## The five 1997 sub-filters the first three passes could not build and
## the fourth (2026-09-06) did, kept as the record the `OWED` list
## used to be:
##
## - `@CREATURE` "&Summon / &Token / &Artifact / Summon from &list..." —
##   [member creature_summon], [member creature_artifact] and the
##   [member creature_types] list. TOKEN IS DROPPED: the pool has no token
##   cards, so the check could never admit anything, and a switch that
##   does nothing is worse than none (the Interrupts precedent,
##   [constant TYPE_ORDER]).
## - `@ENCHANTMENT` — [enum Aura] and [member enchantments].
## - `@ABILITY` — [member ability_on], the Native/Gives pair and
##   [member abilities]; the profile is [DeckAbilities]'.
## - `@RARITY` — [enum Rarity] and [member rarities]; the printed rarity
##   comes from [method DeckStats.rarity_of].
## - `@ARTIST` — [member artist_on] and [member artists] over
##   [member CardData.artist].
const SHIPPED := ["@CREATURE", "@ENCHANTMENT", "@ABILITY", "@RARITY", "@ARTIST"]

## The Color Filter buttons, in the mana pool's own order.
const COLOR_ORDER: Array[int] = [
	Mtg.ManaColor.W, Mtg.ManaColor.U, Mtg.ManaColor.B,
	Mtg.ManaColor.R, Mtg.ManaColor.G,
]

## The Type Filter buttons. The original's row is Land, Artifacts,
## Creatures, Enchantments, Instants, Interrupts, Sorceries; `Interrupts`
## is dropped because our engine has no interrupt tier and every 1997
## interrupt in the pool is registered as an Instant — see
## docs/glossary-1997.md §5, which forbids reintroducing the word.
const TYPE_ORDER: Array[int] = [
	Mtg.CardType.LAND, Mtg.CardType.ARTIFACT, Mtg.CardType.CREATURE,
	Mtg.CardType.ENCHANTMENT, Mtg.CardType.INSTANT, Mtg.CardType.SORCERY,
]

## Type Filter labels — the original's plurals (`@STATSSCREEN` and the
## manual's own callouts), not our enum names.
const TYPE_LABELS := {
	Mtg.CardType.LAND: "Land",
	Mtg.CardType.ARTIFACT: "Artifacts",
	Mtg.CardType.CREATURE: "Creatures",
	Mtg.CardType.ENCHANTMENT: "Enchantments",
	Mtg.CardType.INSTANT: "Instants",
	Mtg.CardType.SORCERY: "Sorceries",
}

## The Set Filter buttons: one per implemented set, named as the 1997 cue
## cards name them (`s30/assets/text/Cuecards.txt` — note the original's
## lowercase "Arabian nights"). The order is CardRegistry.SET_ORDER, i.e.
## the order the sets were printed in.
const SET_LABELS := {
	"fem": "Fallen Empires",
	"ice": "Ice Age",
	"hml": "Homelands",
	"all": "Alliances",
	"por": "Portal",
	"p02": "Portal Second Age",
	"5ed": "Fifth Edition",
	"mir": "Mirage",
	"vis": "Visions",
	"wth": "Weatherlight",
	"tmp": "Tempest",
	"sth": "Stronghold",
	"exo": "Exodus",
	"usg": "Urza's Saga",
	"ulg": "Urza's Legacy",
	"uds": "Urza's Destiny",
	"comm": "Community cards",
	"2ed": "Unlimited",
	"arn": "Arabian nights",
	"atq": "Antiquities",
	"leg": "Legends",
	"drk": "The Dark",
	"4ed": "Fourth Edition",
	"past": "Astral",
	"phpr": "Promotional",
}

## Colour Filter labels, as the manual's figure calls them out.
const COLOR_LABELS := {
	Mtg.ManaColor.W: "White", Mtg.ManaColor.U: "Blue",
	Mtg.ManaColor.B: "Black", Mtg.ManaColor.R: "Red",
	Mtg.ManaColor.G: "Green",
}

## Type order used by [constant Sort.TYPE].
const TYPE_SORT_RANK: Array[int] = [
	Mtg.CardType.CREATURE, Mtg.CardType.ARTIFACT, Mtg.CardType.ENCHANTMENT,
	Mtg.CardType.INSTANT, Mtg.CardType.SORCERY, Mtg.CardType.LAND,
]

## The five colour bits together — [method matches_color] counts a card's
## colours with bit arithmetic and must not count `ManaColor.C`.
const WUBRG_MASK: int = Mtg.ManaColor.W | Mtg.ManaColor.U | Mtg.ManaColor.B \
	| Mtg.ManaColor.R | Mtg.ManaColor.G

## [method _facts_for]'s columns, and which one each [enum Sort] reads.
## These REPLACED a `sort_key(d, mode) -> String` that formatted a fresh
## string per card per comparison; the third audit pass (2026-09-01) left
## the old function behind unused when it moved the sort onto these
## integers, and it was deleted rather than kept as a second answer to the
## same question.
const FACT_NAME := 0
const FACT_COLOR_MASK := 1
const FACT_TEXT := 6
## The name as the type-ahead looks for it ([method _name_key_of]), made at
## the first ask, not with the other facts.
const FACT_KEY := 7
const SORT_COLUMN := {
	Sort.NAME: FACT_NAME, Sort.COST: 2, Sort.TYPE: 3, Sort.COLOR: 4, Sort.SET: 5,
}

# ------------------------------------------------------------- the state --

## Bumped by every change. Read-only to callers; the screen compares it
## against the revision it last drew and skips the whole 800-card pass
## when nothing moved.
var revision := 0

## Mtg.ManaColor -> is its button depressed. All true to begin with.
var colors: Dictionary = {}
## The Gold button and its mini-menu mode (`@GOLD`).
var gold := true:
	set(value):
		if gold != value:
			gold = value
			revision += 1
var gold_mode: int = Gold.ALL:
	set(value):
		if gold_mode != value:
			gold_mode = value
			revision += 1
## Mtg.CardType -> depressed.
var types: Dictionary = {}
## set code -> depressed.
var sets: Dictionary = {}
## Browser-only visibility of the 897 shipped identities / native printings.
## Pack reprints can still admit the same name when this source is hidden.
var original_cards_on := true:
	set(value):
		if original_cards_on != value:
			original_cards_on = value
			revision += 1
## Browser-only Pack 1 visibility: suppress its new names AND reprint
## memberships. Does not alter installed packs, saved decks or duel legality.
var completion_pack_on := true:
	set(value):
		if completion_pack_on != value:
			completion_pack_on = value
			revision += 1
## The Inventory's type-ahead: *"you can type in the first few letters of
## the name of any card you want to see"* (manual ch.10). Matched as a
## PREFIX first, then anywhere in the name, so "light" finds Lightning
## Bolt and "bolt" still finds it too.
var text := "":
	set(value):
		if text != value:
			text = value
			_needle = fold(value.strip_edges())
			_name_needle = CardRegistry.name_key(value)
			revision += 1
## [QoL] Also match the type-ahead against a card's RULES TEXT. Not 1997:
## the original's box searched names only, because in 1997 you had the
## printed cards in front of you. Building from an 800-card pool on a
## screen you cannot leave, "which cards gain life" is a question the
## player currently has to answer somewhere else, and it is the single
## most repeated reason to reach past the filters. Off by default, so the
## box behaves exactly as the manual describes until it is switched on.
var search_rules := false:
	set(value):
		if search_rules != value:
			search_rules = value
			revision += 1
## `text` folded once (stripped, lower-cased, accents off — [method
## fold]) — [method matches_text] runs per card and must not redo that
## work 800 times.
var _needle := ""
## `text` as a card's NAME is looked for (the bug campaign of 2026-12-16):
## [method CardRegistry.name_key] — case, accents, spaces and signs aside,
## as the adventure's name boxes ([method CardTradePane.name_holds]) and
## the duel's search lines read a name, so "maruf" finds Ring of Ma'rûf and
## "el hajjaj" El-Hajjâj ([method fold] kept the apostrophe: only "ma'ruf"
## did). "" when `text` holds no letter or digit: the names are then looked
## for by [member _needle], as before. The rules text is always read by
## [member _needle], the words as typed.
var _name_needle := ""
## The Casting Cost filter (`@CASTCOST`).
var cost_mode: int = Cost.OFF:
	set(value):
		if cost_mode != value:
			cost_mode = value
			revision += 1
var cost_value := 0:
	set(value):
		if cost_value != value:
			cost_value = value
			revision += 1
## The Power filter (`@POWER`).
var power_mode: int = Rank.OFF:
	set(value):
		if power_mode != value:
			power_mode = value
			revision += 1
var power_value := 0:
	set(value):
		if power_value != value:
			power_value = value
			revision += 1
## The Toughness filter (`@TOUGHNESS`).
var toughness_mode: int = Rank.OFF:
	set(value):
		if toughness_mode != value:
			toughness_mode = value
			revision += 1
var toughness_value := 0:
	set(value):
		if toughness_value != value:
			toughness_value = value
			revision += 1
## The Land button's mini-menu (`@LAND`); `Land only` by default, see
## [enum Land].
var land_mode: int = Land.LAND_ONLY:
	set(value):
		if land_mode != value:
			land_mode = value
			revision += 1
## `@ARTIFACT` — "All &Creatures" / "All &Non-Creatures", *"both of which
## are independent toggles… The default setting has both of these options
## turned on — all artifacts are displayed."*
var artifact_creatures := true:
	set(value):
		if artifact_creatures != value:
			artifact_creatures = value
			revision += 1
var artifact_noncreatures := true:
	set(value):
		if artifact_noncreatures != value:
			artifact_noncreatures = value
			revision += 1
## Creature scopes. "Summon" was the old name for a non-artifact creature.
## [QoL] 2026-09-13: the enabled type list NARROWS these scopes instead of
## adding an OR term to "all creatures", which made Elf selection a no-op.
var creature_summon := true:
	set(value):
		if creature_summon != value:
			creature_summon = value
			revision += 1
var creature_artifact := true:
	set(value):
		if creature_artifact != value:
			creature_artifact = value
			revision += 1
## Enable Filter: show only creatures of the selected types and scopes.
var creature_list_on := false:
	set(value):
		if creature_list_on != value:
			creature_list_on = value
			revision += 1
## creature subtype (the registry's own spelling, lower case) -> ticked.
## Absent means ticked, so a fresh list has every type selected.
var creature_types: Dictionary = {}
## `@ENCHANTMENT` — [enum Aura] -> ticked; absent means ticked.
var enchantments: Dictionary = {}
## `@ABILITY` — the filter is a whole ("Enable Filter"); Native and Gives
## are its two scopes and [member abilities] the thirteen it looks for.
## Ticking everything while the filter is off is the 1997 default, and
## unticking any of the thirteen switches this on ([method tick_ability]).
var ability_on := false:
	set(value):
		if ability_on != value:
			ability_on = value
			revision += 1
var ability_native := true:
	set(value):
		if ability_native != value:
			ability_native = value
			revision += 1
var ability_gives := true:
	set(value):
		if ability_gives != value:
			ability_gives = value
			revision += 1
## [enum DeckAbilities.Ability] -> ticked; absent means ticked.
var abilities: Dictionary = {}
## `@RARITY` — enabled, and [enum Rarity] -> ticked (absent means ticked).
var rarity_on := false:
	set(value):
		if rarity_on != value:
			rarity_on = value
			revision += 1
var rarities: Dictionary = {}
## The lists `Restricted` and `Banned` file a card by: "" for the tournament
## lists ([constant DeckFormat.RESTRICTED], [constant DeckFormat.BANNED]),
## else a [ClassicBans] list — the one an adventure under the Classic MTG
## rules was begun with ([member AdventurePlayer.ban_list]), so the Rarity
## filter files a card as that adventure's Extra Cards box judges it (the
## 0.50.65 bug campaign, k6-4: under "1998" Mind Twist, which that list
## bans, was filed Restricted, and Mana Vault, which it frees, Restricted
## too). The screen's own, set as it opens: [method reset] keeps it.
var ban_list := "":
	set(value):
		if ban_list != value:
			ban_list = value
			revision += 1
## `@ARTIST` — enabled, and artist name -> ticked (absent means ticked).
var artist_on := false:
	set(value):
		if artist_on != value:
			artist_on = value
			revision += 1
var artists: Dictionary = {}
## Which order [method apply] returns the survivors in.
var sort_mode: int = Sort.NAME:
	set(value):
		if sort_mode != value:
			sort_mode = value
			revision += 1


func _init() -> void:
	reset()


## Every button depressed, every extra filter off — the screen's opening
## state, in which the whole pool is displayed.
func reset() -> void:
	original_cards_on = true
	completion_pack_on = true
	colors.clear()
	for color in COLOR_ORDER:
		colors[color] = true
	types.clear()
	for type_flag in TYPE_ORDER:
		types[type_flag] = true
	sets.clear()
	for code in CardRegistry.active_set_order():
		sets[code] = true
	gold = true
	gold_mode = Gold.ALL
	text = ""
	cost_mode = Cost.OFF
	cost_value = 0
	power_mode = Rank.OFF
	power_value = 0
	toughness_mode = Rank.OFF
	toughness_value = 0
	land_mode = Land.LAND_ONLY
	artifact_creatures = true
	artifact_noncreatures = true
	search_rules = false
	_reset_lists()
	revision += 1


## The five 1997 sub-filters back to their opening state: the three
## enabled flags up, every check ticked.
func _reset_lists() -> void:
	creature_summon = true
	creature_artifact = true
	creature_list_on = false
	creature_types.clear()
	enchantments.clear()
	ability_on = false
	ability_native = true
	ability_gives = true
	abilities.clear()
	rarity_on = false
	rarities.clear()
	artist_on = false
	artists.clear()


## The type-ahead's text, as a method for callers that want the intent to
## read at the call site. Setting [member text] does the same thing.
func set_text(value: String) -> void:
	text = value


## `Select All` (`@LONGLIST`, `s30/assets/text/Menus.txt:22`) — every
## medallion depressed, which in the ORIGINAL's polarity means the whole
## pool is displayed. The Other Filters and the type-ahead go with it,
## because a player who asks to see everything means everything.
##
## Recovered by the second audit pass (2026-08-31): the strip has
## twenty-three toggles and there was no way back from them. Switching
## eight filters off and wanting the pool again was eight more clicks, and
## the far commoner question — *"show me only white creatures"* — cost
## twenty-one, because it is `Clear All` and then two.
func select_all() -> void:
	original_cards_on = true
	completion_pack_on = true
	for color in COLOR_ORDER:
		colors[color] = true
	for type_flag in TYPE_ORDER:
		types[type_flag] = true
	# Community cards keep their own switch (owner 2026-11-18): only it
	# turns them on, never a bulk command.
	for code in CardRegistry.active_set_order():
		if code != CommunityCard.SET_CODE:
			sets[code] = true
	gold = true
	# The Gold button's mini-menu mode too (2026-10-03): `Matching all
	# selected color buttons` survived, and with all five colours lit no
	# gold card came back — every medallion down, the pool short of them.
	gold_mode = Gold.ALL
	cost_mode = Cost.OFF
	power_mode = Rank.OFF
	toughness_mode = Rank.OFF
	land_mode = Land.LAND_ONLY
	artifact_creatures = true
	artifact_noncreatures = true
	text = ""
	_reset_lists()
	revision += 1


## `Clear All` (`@LONGLIST`, :23) — every COLOUR and TYPE medallion up. On
## its own it shows nothing, which is exactly what the original's own pair
## does; it is the FIRST half of picking a few filters out of twenty-three.
##
## TWO GROUPS ARE LEFT ALONE, and the third audit pass (2026-09-01) added
## the second of them because leaving it in was a bug:
##
## - the OTHER FILTERS, because they are comparisons rather than members of
##   the all-or-nothing run, and turning one "off" is already what up means.
## - the SET FILTERS. A set is a card's PRINTING, not what the card is, and
##   the set group is ANDed against the rest ([method matches]) — so a strip
##   with every set up shows nothing whatever else is pressed. Clearing them
##   made the command's own reason for existing impossible: *"show me only
##   white creatures"* is Clear All, White, Creatures, and it produced an
##   EMPTY Inventory with no cue at all saying which of the twenty-three
##   buttons was to blame. (`Select All` still lights them, so the group is
##   not one-way.)
func clear_all() -> void:
	for color in COLOR_ORDER:
		colors[color] = false
	for type_flag in TYPE_ORDER:
		types[type_flag] = false
	gold = false
	revision += 1


## Is anything hiding cards right now? (Used to letter the screen — the
## filter itself needs no such flag.)
func active() -> bool:
	if not original_cards_on:
		return true
	if CardRegistry.optional_pack_enabled() and not completion_pack_on:
		return true
	for color in colors:
		if not colors[color]:
			return true
	for type_flag in types:
		if not types[type_flag]:
			return true
	# Community cards off is where they start, not a narrowing.
	for code in sets:
		if not sets[code] and code != CommunityCard.SET_CODE:
			return true
	return not gold or gold_mode != Gold.ALL or _needle != "" or cost_mode != Cost.OFF \
		or power_mode != Rank.OFF or toughness_mode != Rank.OFF \
		or land_mode != Land.LAND_ONLY \
		or not artifact_creatures or not artifact_noncreatures \
		or lists_active()


## Whether any of the FILTER WINDOW's five pages ([constant SHIPPED]) is
## narrowing the list — what lights the funnel medallion
## ([constant FilterBar.FUNNEL_CELL]).
func lists_active() -> bool:
	return not creature_summon or not creature_artifact or creature_list_on \
		or enchantments.values().has(false) \
		or ability_on or rarity_on or artist_on


## The window's whole state, for its Cancel button: every tick in the
## window edits this filter live (the Inventory re-lists under it), so
## Cancel has to put back what was there when the window opened.
func window_snapshot() -> Dictionary:
	return {
		"creature_summon": creature_summon,
		"creature_artifact": creature_artifact,
		"creature_list_on": creature_list_on,
		"creature_types": creature_types.duplicate(),
		"enchantments": enchantments.duplicate(),
		"ability_on": ability_on,
		"ability_native": ability_native,
		"ability_gives": ability_gives,
		"abilities": abilities.duplicate(),
		"rarity_on": rarity_on,
		"rarities": rarities.duplicate(),
		"artist_on": artist_on,
		"artists": artists.duplicate(),
	}


func window_restore(kept: Dictionary) -> void:
	for key in kept:
		set(key, kept[key].duplicate() if kept[key] is Dictionary else kept[key])
	revision += 1


# ------------------------------------------------- [QoL] remembered --

## THE FILTER AS THE PLAYER LEFT IT (GitHub issue #32: leaving the Deck
## Builder and coming back meant setting every filter again; the owner,
## 2026-12-28). What each switch is when nothing narrows the list: only
## what differs is written, so an untouched filter writes nothing and a
## switch a later version adds opens as it should.
##
## NOT here: the typed name (a search, not a filter), the sets (the Extras
## window has a memory of its own, [constant DeckBuilderScreen.EXTRAS_SETTING])
## and the ban list, which is the hero's.
const OPENING := {
	"gold": true, "gold_mode": Gold.ALL,
	"cost_mode": Cost.OFF, "cost_value": 0,
	"power_mode": Rank.OFF, "power_value": 0,
	"toughness_mode": Rank.OFF, "toughness_value": 0,
	"land_mode": Land.LAND_ONLY,
	"artifact_creatures": true, "artifact_noncreatures": true,
	"search_rules": false,
	"creature_summon": true, "creature_artifact": true, "creature_list_on": false,
	"ability_on": false, "ability_native": true, "ability_gives": true,
	"rarity_on": false, "artist_on": false,
}
## The largest word each mode has; a number is 0 to 99.
const MODE_MOST := {
	"gold_mode": Gold.MATCH_ANY, "cost_mode": Cost.HAS_X, "power_mode": Rank.EQ,
	"toughness_mode": Rank.EQ, "land_mode": Land.MANA_ONLY,
}
## The lists of ticks, each written as the ones switched off.
const TICKED: Array[String] = ["colors", "types", "creature_types", "enchantments",
	"abilities", "rarities", "artists"]


## What differs from the opening state; empty when nothing does.
func remembered() -> Dictionary:
	var out := {}
	for key: String in OPENING:
		if get(key) != OPENING[key]:
			out[key] = get(key)
	# A number whose comparison is off narrows nothing.
	for kind: String in ["cost", "power", "toughness"]:
		if not out.has(kind + "_mode"):
			out.erase(kind + "_value")
	for key in TICKED:
		var list: Dictionary = get(key)
		var off: Array = list.keys().filter(func(k: Variant) -> bool: return not list[k])
		if not off.is_empty():
			off.sort()
			out[key] = off
	return out


## [method remembered] put back. A file edited by hand is read switch by
## switch ([method Settings.coerce]); a word no switch has is left out.
func take_remembered(saved: Variant) -> void:
	if not (saved is Dictionary):
		return
	for key: String in OPENING:
		if not saved.has(key):
			continue
		var value: Variant = Settings.coerce(saved[key], OPENING[key])
		if value is int:
			value = clampi(value, 0, int(MODE_MOST.get(key, 99)))
		set(key, value)
	for key in TICKED:
		var off: Variant = saved.get(key)
		if not (off is Array):
			continue
		var list: Dictionary = get(key)
		var worded := key == "creature_types" or key == "artists"
		for k: Variant in off:
			if worded and k is String:
				list[k] = false
			elif not worded and k is int and (list.has(k) or _ticks(key, k)):
				list[k] = false
	revision += 1


## Is [param k] a tick of the list [param key]? (Colors and types name all
## of theirs from the start.)
static func _ticks(key: String, k: int) -> bool:
	match key:
		"enchantments": return AURA_LABELS.has(k)
		"rarities": return RARITY_LABELS.has(k)
		"abilities": return k >= 0
	return false


func toggle_color(color: int) -> void:
	colors[color] = not color_on(color)
	revision += 1


func toggle_type(type_flag: int) -> void:
	types[type_flag] = not type_on(type_flag)
	revision += 1


func toggle_set(code: String) -> void:
	sets[code] = not set_on(code)
	revision += 1


func color_on(color: int) -> bool:
	return bool(colors.get(color, true))


func type_on(type_flag: int) -> bool:
	return bool(types.get(type_flag, true))


func set_on(code: String) -> bool:
	return bool(sets.get(code, true))


## The five lists share one shape — absent means ticked — so the windows
## and mini-menus that edit them go through these.
func creature_type_on(subtype: String) -> bool:
	return bool(creature_types.get(subtype, true))


func enchantment_on(kind: int) -> bool:
	return bool(enchantments.get(kind, true))


func ability_ticked(ability: int) -> bool:
	return bool(abilities.get(ability, true))


func rarity_ticked(rarity: int) -> bool:
	return bool(rarities.get(rarity, true))


func artist_ticked(name: String) -> bool:
	return bool(artists.get(name, true))


func tick_creature_type(subtype: String, on: bool) -> void:
	_tick(creature_types, subtype, on)
	if not on:
		creature_list_on = true


func tick_enchantment(kind: int, on: bool) -> void:
	_tick(enchantments, kind, on)


## THE THREE `Enable Filter` PAGES — and A TICK THAT CANNOT CHANGE
## ANYTHING IS NOT A FILTER (2026-09-11).
##
## `@ABILITY`, `@RARITY` and `@ARTIST` each have an `Enable Filter` switch
## (`@LONGLIST`, `Menus.txt:21`) that their list is dead without:
## `check_abilities` (`deckdll.cpp:7126`) opens `if (!(global_filter_
## abilities & 1)) return true;`, and so do the other two. In 1997 that
## switch was A MEDALLION ON THE STRIP — button 27 for Ability
## (`CHECK_BUTTON(27, "ABILITY", global_filter_abilities, FA_ENABLE)`,
## `deckdll.cpp:6653`) — pressed before its mini-menu was ever opened, and
## the menu's own items re-listed the card list only once it was down
## (`TOGGLE_FILTER(…, FA_FIRSTSTRIKE, FA_ENABLE)`, `:7701`: it flips the
## bit, then `if (val & base) refresh_filters = true`).
##
## OUR STRIP HAS NO SUCH MEDALLION. There was no room for three more, so
## the three pages live behind one funnel ([method FilterBar.window_pages])
## and the enable is a LINE INSIDE the page. A player who unticked twelve
## of the thirteen abilities and left First strike therefore changed
## nothing at all, and the Inventory stood at the whole pool — the owner's
## own report (2026-09-11): *"you select only first strike and only
## creatures with first strike are below - now it does not work"*, and
## *"whatever filters you click in the window should reflect in card-pool
## in the bottom."*
##
## So a NARROWING tick — one that switches a check OFF — turns the page's
## filter on with it. A WIDENING tick never does, which is what keeps
## `Select All` meaning "stop narrowing" rather than switching a filter on
## over a list that excludes nothing. The switch stays on the page, so the
## view only it can reach — everything ticked and the filter on, i.e.
## *every card that has any ability at all* — is still one click.
##
## THE OTHER TWO PAGES ARE LEFT ALONE, and deliberately: `@ENCHANTMENT`
## has no enable at all, so its six checks already reach the Inventory,
## and `@CREATURE`'s "Summon from &list..." is not a master switch but an
## OR TERM on top of Summon (`check_creatures`, `deckdll.cpp:6995`), so
## switching it on under a depressed Summon would show the same cards
## again — [constant DeckBuilderScreen.LIST_HINT] is what that page needs,
## and it has it.
func tick_ability(ability: int, on: bool) -> void:
	_tick(abilities, ability, on)
	if not on:
		ability_on = true


func tick_rarity(rarity: int, on: bool) -> void:
	_tick(rarities, rarity, on)
	if not on:
		rarity_on = true


func tick_artist(name: String, on: bool) -> void:
	_tick(artists, name, on)
	if not on:
		artist_on = true


func _tick(list: Dictionary, key: Variant, on: bool) -> void:
	if on == not list.has(key):
		return
	if on:
		list.erase(key)
	else:
		list[key] = false
	revision += 1


## `X cards are in the list` / `X cards are filtered out` — the 1997 cue
## card for a COLOUR, SET or TYPE button (`s30/assets/text/Cuecards.txt`,
## which is the genuine 1997 copy; `shandalar-src/Program/CueCards.txt` is
## Manalink-updated and renames Gold to Multicolored).
static func cue_card(label: String, on: bool) -> String:
	return "%s cards are %s" % [label, "in the list" if on else "filtered out"]


## `Cards are filtered by X` / `Cards are not filtered by X` — the OTHER
## sentence in the same file, and the one the four "Other Filters" use
## (`@CASTCOST`, `@POWER`, `@TOUGHNESS`, `@ABILITY`, `@RARITY`, `@ARTIST`
## at Cuecards.txt:126-151). [param subject] is the table's own lowercase
## noun: "cast cost", "power", "toughness".
static func filtered_by_cue_card(subject: String, on: bool) -> String:
	return "Cards are %sfiltered by %s" % ["" if on else "not ", subject]


# --------------------------------------------------- the per-card facts --
# THE SECOND AUDIT PASS'S OPTIMISATION (2026-08-31). Filtering the pool was
# measured at 4.0 ms of a 6.4 ms Inventory rebuild, and almost none of it
# was decisions: it was the same immutable facts recomputed for 800 cards
# on every pass — `card_name.to_lower()`, `oracle_text.to_lower()`,
# `cost.color_mask()` (which walks the pips) and four sort ranks, two of
# them built as format strings.
#
# A card's name, colour and cost never change, so they are worked out ONCE
# per [CardData] and kept. The table is static and keyed by the card's
# INSTANCE ID rather than the object, so it holds no reference: a static
# that keeps a [CardData] alive past [method CardRegistry.unload] destroys
# it during static-variable teardown, after the card scripts its
# Callables point into are gone, and the process aborts with a corrupted
# heap (the registry's own history, `engine/card_registry.gd`; found
# again here 2026-09-02 by `tests/ui/test_deck_filter.gd` exiting 134).
# An id is never reused within a process, so a stale row is dead weight,
# not a wrong answer.

## CardData instance id -> [folded name, colour mask, cost rank, type
## rank, colour rank, set rank, folded rules text] — folded by [method
## fold], so the name sort reads Juzám Djinn as "juzam djinn" too.
static var _facts: Dictionary = {}

static func _facts_for(d: CardData) -> Array:
	var key := d.get_instance_id()
	var got: Array = _facts.get(key, [])
	if got.is_empty():
		got = [
			fold(d.card_name),
			d.color_mask(),
			mini(d.cost.mana_value(), 99),
			type_rank(d),
			color_rank(d),
			maxi(CardRegistry.active_set_order().find(d.set_code), 0),
			fold(d.oracle_text),
		]
		_facts[key] = got
	return got


## THE TYPE-AHEAD FOLDS ACCENTS (2026-10-03). The 1997 printings carry
## them — Juzám Djinn, Dandân, Ghazbán Ogre, Ring of Ma'rûf, Lim-Dûl —
## and nobody types them, so "juzam" found nothing. Both sides go
## through here: the needle once per edit, each card's facts once per
## process. Latin letters only, which is every accent a card name has.
const _ACCENTS := {
	"à": "a", "á": "a", "â": "a", "ã": "a", "ä": "a", "å": "a",
	"æ": "ae", "ç": "c", "è": "e", "é": "e", "ê": "e", "ë": "e",
	"ì": "i", "í": "i", "î": "i", "ï": "i", "ñ": "n",
	"ò": "o", "ó": "o", "ô": "o", "õ": "o", "ö": "o", "ø": "o", "œ": "oe",
	"ù": "u", "ú": "u", "û": "u", "ü": "u", "ý": "y", "ÿ": "y",
}


## Lower-cased with the accents off. A pure-ASCII string — nearly every
## name and every needle — costs one length comparison.
static func fold(value: String) -> String:
	var out := value.to_lower()
	if out.to_utf8_buffer().size() == out.length():
		return out
	for accented in _ACCENTS:
		out = out.replace(accented, _ACCENTS[accented])
	return out


## Which colours and types are DEPRESSED, as bit masks, so the two group
## checks are integer arithmetic instead of eleven Dictionary look-ups per
## card. Rebuilt whenever [member revision] moves — which is every
## mutation, by this class's own contract.
var _mask_revision := -1
var _color_on_mask := 0
var _type_on_mask := 0


func _sync_masks() -> void:
	if _mask_revision == revision:
		return
	_mask_revision = revision
	_color_on_mask = 0
	for color in COLOR_ORDER:
		if color_on(color):
			_color_on_mask |= color
	_type_on_mask = 0
	for type_flag in TYPE_ORDER:
		if type_on(type_flag):
			_type_on_mask |= type_flag


# ------------------------------------------------------------ the rules --

## Does [param d] survive every group? The four groups are ANDed
## ("between sets… exclusive"); inside each, the buttons are ORed.
func matches(d: CardData) -> bool:
	# Ordered cheapest-first: the set check is a dictionary hit, the text
	# check is usually a no-op, and matches_type is the only one that can
	# walk a sub-menu.
	_sync_masks()
	return matches_set(d) and matches_text(d) and matches_cost(d) \
		and matches_power(d) and matches_toughness(d) \
		and matches_rarity(d) and matches_artist(d) and matches_ability(d) \
		and matches_color(d) and matches_type(d)


## The Color Filters, with the manual's two exemptions: a LAND and a
## COLOURLESS card are not filtered by colour at all.
func matches_color(d: CardData) -> bool:
	if d.is_land():
		return true
	_sync_masks()
	var mask: int = _facts_for(d)[FACT_COLOR_MASK]
	if mask == 0:
		return true
	var lit := mask & WUBRG_MASK
	# More than one bit set — a GOLD card, and the Gold button answers for it.
	if lit & (lit - 1):
		return _matches_gold(mask)
	return (lit & _color_on_mask) != 0


## A GOLD (multicolour) card, per the Gold button's mini-menu.
func _matches_gold(mask: int) -> bool:
	if not gold:
		return false
	match gold_mode:
		Gold.MATCH_ALL:
			# "Matching all selected color buttons": every depressed colour
			# must be on the card.
			for color in COLOR_ORDER:
				if color_on(color) and not (mask & color):
					return false
			return true
		Gold.MATCH_ANY:
			for color in COLOR_ORDER:
				if color_on(color) and (mask & color):
					return true
			return false
	return true    # Gold.ALL — "All gold cards"


## The Type Filters: one check per button, ORed — a card is shown if ANY
## depressed button admits it (`deckdll.cpp:7356-7364`, the seven `&&
## !check_*` in a row). Instants and Sorceries are the button alone; the
## other four ask their mini-menu.
##
## LAND (`@LAND`) is not only a type filter: *"The Land filter adds in all
## mana-producing cards (mana sources)"*, so with `Land and Mana` (the
## 1997 default) or `Mana only` a depressed Land button also admits Birds
## of Paradise and Sol Ring. Those extra sources are NOT exempt from the
## other groups — *"Which lands are displayed is not affected by the Color
## Filters or Other Filters, but the same is not true for other mana
## sources"* — and they are not, because [method matches] ANDs the groups
## and only [method matches_color] exempts an actual land. The default
## here is `Land only` ([enum Land]).
##
## ARTIFACTS (`@ARTIFACT`) splits into two independent toggles, *"All
## Creatures"* and *"All Non-Creatures"*. CREATURES (`@CREATURE`) and
## ENCHANTMENTS (`@ENCHANTMENT`) are [method _admits_creature] and
## [method _admits_enchantment].
##
## [QoL] The Artifacts button UP is a gate on top of the OR: it hides
## every card that carries the Artifact type, artifact creatures and
## artifact lands included, whichever other buttons are down. In 1997 the
## Creature button's own "Artifact" tick still reached Clockwork Beast
## with Artifacts up; the owner asked for the button to mean what it says
## (2026-09-07): *"artifact filter button should filter out all artifacts
## (even if they are artifact creatures or artifact lands etc….). If you
## want artifact creatures you combine other filters ."* So Artifacts +
## Creatures is how an artifact creature is reached, and Artifacts down
## still answers to its own two ticks.
func matches_type(d: CardData) -> bool:
	_sync_masks()
	if creature_list_on and not d.is_creature():
		return false
	if d.is_creature() and not _admits_creature(d):
		return false  # the Artifact button cannot bypass the creature scopes
	if (d.types & Mtg.CardType.ARTIFACT) and not (_type_on_mask & Mtg.CardType.ARTIFACT):
		return false
	var lit := d.types & _type_on_mask
	if lit & (Mtg.CardType.INSTANT | Mtg.CardType.SORCERY):
		return true
	if (lit & Mtg.CardType.LAND) and land_mode != Land.MANA_ONLY:
		return true
	if lit & Mtg.CardType.ARTIFACT:
		if artifact_creatures if d.is_creature() else artifact_noncreatures:
			return true
	if (lit & Mtg.CardType.CREATURE) and _admits_creature(d):
		return true
	if (lit & Mtg.CardType.ENCHANTMENT) and _admits_enchantment(d):
		return true
	# `Land and Mana` / `Mana only`: the Land button reaches past its own
	# type to every other card that taps for mana.
	if (_type_on_mask & Mtg.CardType.LAND) and land_mode != Land.LAND_ONLY \
			and not d.is_land() and not d.mana_abilities.is_empty():
		return true
	return false


## [QoL] Type choices are OR within the list, AND with creature scopes.
## This deliberately replaces the 1997 additive list (playtest 2026-09-13).
func _admits_creature(d: CardData) -> bool:
	var artifact := (d.types & Mtg.CardType.ARTIFACT) != 0
	if not (creature_artifact if artifact else creature_summon):
		return false
	if not creature_list_on:
		return true
	if creature_list_on:
		for subtype in d.subtypes:
			if creature_type_on(subtype):
				return true
	return false


## `check_enchantments` (`deckdll.cpp:7015`): a World is its own kind, an
## Aura is the kind of thing it is cast on, and "Enchantments" is what is
## left — the plain global enchantment.
func _admits_enchantment(d: CardData) -> bool:
	return enchantment_on(aura_kind(d))


## Which [enum Aura] check answers for [param d]. A Wall is a creature to
## the 1997 check (`creature_or_wall`), and so is Animate Dead's creature
## card in a graveyard — it ends up on a creature.
static func aura_kind(d: CardData) -> int:
	if d.supertypes & Mtg.Supertype.WORLD:
		return Aura.WORLD
	var target := d.aura_target
	if target == null:
		return Aura.ENCHANTMENTS
	var what := target.description.to_lower()
	if what.contains("artifact"):
		return Aura.ARTIFACT
	if what.contains("land"):
		return Aura.LAND
	if what.contains("enchantment"):
		return Aura.ENCHANT
	return Aura.CREATURE


func matches_set(d: CardData) -> bool:
	# Pack 1 makes a reprint visible under every set that published the
	# name. CardData remains one rules identity, so it is returned once.
	# Synthetic and proxy CardData are deliberately outside the registry;
	# retain the original set-code fallback for those callers.
	if not CardRegistry.has_card(d.card_name):
		return original_cards_on and set_on(d.set_code)
	for code in _sets_holding(d.card_name, completion_pack_on, original_cards_on):
		if set_on(code):
			return true
	return false


## Which printing should represent this name in the Deck Builder. The deck
## remains name-based: this only follows the live set filter so a Fourth
## Edition-only view can show Fourth Edition art for a reprint. With several
## matching sets visible, retain the implementation's native set when possible
## and otherwise take the earliest visible printing.
func preferred_printing(d: CardData) -> String:
	if not CardRegistry.has_card(d.card_name):
		return d.set_code
	var first := ""
	for code in _sets_holding(d.card_name, completion_pack_on, original_cards_on):
		if not set_on(code):
			continue
		if code == d.set_code:
			return code
		if first == "":
			first = code
	return first if first != "" else d.set_code


# ------------------------------------- the tables kept for one registry load --
# ADVENTURE CAMPAIGN FIX PASS 2026-10-23 (h5-10, round 2). With every card
# pack on, one walk of the library through [method matches] cost 70 ms, 59
# of it in [method matches_set] asking the registry, set by set, whether
# each card is in it ([method CardRegistry.card_in_set] reads an expansion's
# names as a list, so each ask is a search of hundreds of names) — and
# every new builder sorted the library again ([method _pool_in_order]).
# Both answers belong to the REGISTRY, not to the filter: they change only
# when the registry is rebuilt (a pack switched on or off, a rescan), and
# that moves [member CardRegistry.revision]. So both are kept at class
# level, by card NAME and instance id — never a [CardData], the exit-time
# rule [method CardRegistry.unload] states — and let go together when the
# revision moves (the adventure's tables test the same thing with
# [method CardValue.pool_moved]; the deck builder reads the registry itself
# and leans on no adventure code).

## [member CardRegistry.revision] the tables below were read against; −1
## for none read yet.
static var _tables_read_at := -1

## THE SETS EACH NAME IS IN, one table per pair of source switches
## (index `2 * completion + original`, null until first asked): name ->
## the set codes [method CardRegistry.card_in_set] admits it to, in
## [method CardRegistry.active_set_order]. [method matches_set] and
## [method preferred_printing] walk a card's two or three sets instead of
## asking about all twenty.
static var _set_tables: Array = [null, null, null, null]

## THE LIBRARY IN EACH SORT ORDER: [enum Sort] -> the order as indices
## into the library array [member _library_ids] fingerprints, by the
## instance ids of its cards in its own order. A builder's whole-library
## Inventory sorts the same three thousand cards each opening; the next
## builder's array of the same cards reads the order from here.
static var _library_ids := PackedInt64Array()
static var _library_orders: Dictionary = {}


## Drop the tables when the registry has been rebuilt since they were read.
static func _follow_registry() -> void:
	if _tables_read_at != -1 and _tables_read_at != CardRegistry.revision:
		_set_tables = [null, null, null, null]
		_library_ids = PackedInt64Array()
		_library_orders.clear()
		# The facts of the cards before it too (robustness campaign
		# 2026-12-16, rshell-3): each rebuild makes new card objects, so
		# the table grew by the whole pool at every pack switch, the old
		# rows never read again. The next walk makes the rows again.
		_facts.clear()
	_tables_read_at = CardRegistry.revision


## The set codes, in display order, that hold [param card_name] under the
## two source switches — exactly the codes for which [method
## CardRegistry.card_in_set] answers true.
static func _sets_holding(card_name: String, completion: bool, original: bool) -> PackedStringArray:
	_follow_registry()
	var index := (2 if completion else 0) + (1 if original else 0)
	if _set_tables[index] == null:
		_set_tables[index] = _read_set_table(completion, original)
	return (_set_tables[index] as Dictionary).get(card_name, PackedStringArray())


## Whether [param card_name] was first printed in the Extras source
## [param source] ([constant FilterBar.SOURCE_KEYS]'s values: `source` the
## 1997 cards, `pack1` Pack 1's new names, else a set code) — its own
## printing ([member CardData.set_code]), not a reprint: the Forests a hero
## holds are 1997's, though Ice Age, Portal and most packs print them too.
## What the adventure's Extras asks of the hero's cards ([method
## AdventureBuilder._offers_source]).
static func first_printed_in(card_name: String, source: String) -> bool:
	if not CardRegistry.has_card(card_name):
		return false
	var code := CardRegistry.get_card(card_name).set_code
	match source:
		"source":
			return CardRegistry.SET_ORDER.has(code) and not CardRegistry.is_completion_card(card_name)
		"pack1":
			return CardRegistry.optional_pack_enabled() and CardRegistry.is_completion_card(card_name)
	return code == source


## ONE PASS PER SET, NOT ONE ASK PER CARD PER SET. [method
## CardRegistry.card_in_set] can only admit a name to a set it is listed
## in — an expansion's names, Pack 1's completed set lists
## ([method CardRegistry.names_in_set] reads both) — or to the set it was
## printed in ([member CardData.set_code]). So each set asks only about
## those names, and the registry's own answer is what goes in the table:
## the same codes, in the same order, as asking about every set
## (`tests/ui/test_c3_f7_deck_filter_tables.gd` proves it on the whole
## library under every switch).
static func _read_set_table(completion: bool, original: bool) -> Dictionary:
	var printed_in := {}
	for card_name in CardRegistry.all_names():
		var code := CardRegistry.get_card(card_name).set_code
		if not printed_in.has(code):
			printed_in[code] = []
		(printed_in[code] as Array).append(card_name)
	var table := {}
	for code in CardRegistry.active_set_order():
		var asked := {}
		var candidates: Array = []
		candidates.append_array(CardRegistry.names_in_set(code))
		candidates.append_array(printed_in.get(code, []))
		for card_name in candidates:
			if asked.has(card_name):
				continue
			asked[card_name] = true
			if CardRegistry.card_in_set(card_name, code, completion, original):
				var codes: PackedStringArray = table.get(card_name, PackedStringArray())
				codes.append(code)
				table[card_name] = codes
	return table


## Restore the shipped 897-name pool. Colour/type/search filters stay as
## chosen; only source/set visibility changes. Deck contents are untouched.
func original_1997() -> void:
	original_cards_on = true
	completion_pack_on = false
	for code in CardRegistry.active_set_order():
		sets[code] = CardRegistry.SET_ORDER.has(code)
	revision += 1


## The type-ahead. Empty box = everything. With [member search_rules] on
## the same needle is also tried against the card's rules text ([QoL]).
func matches_text(d: CardData) -> bool:
	if _needle == "":
		return true
	var facts := _facts_for(d)
	if _name_needle != "":
		if _name_key_of(d).contains(_name_needle):
			return true
	elif String(facts[FACT_NAME]).contains(_needle):
		return true
	return search_rules and String(facts[FACT_TEXT]).contains(_needle)


## [param d]'s name as the type-ahead looks for it ([member _name_needle]):
## [method CardRegistry.name_key], made at the first ask and kept with the
## card's facts (column [constant FACT_KEY]).
static func _name_key_of(d: CardData) -> String:
	var facts := _facts_for(d)
	if facts.size() <= FACT_KEY:
		facts.append(CardRegistry.name_key(d.card_name))
	return String(facts[FACT_KEY])


## `@CASTCOST` — *"The casting cost filter treats mana cost as a simple
## number"*, i.e. mana value, not the pips.
func matches_cost(d: CardData) -> bool:
	match cost_mode:
		Cost.GE:
			return d.cost.mana_value() >= cost_value
		Cost.LE:
			return d.cost.mana_value() <= cost_value
		Cost.EQ:
			return d.cost.mana_value() == cost_value
		Cost.HAS_X:
			return d.cost.has_x
	return true


## `@POWER` — *"Power gives you a method of ranking creatures according to
## attack strength."* A card with no power is not a creature and cannot
## answer the question, so it is filtered out, exactly as a Power filter
## on a collection of spells shows nothing.
## (The OFF test is here rather than only inside [method _matches_rank]
## because `d.power` was evaluated as an argument on every card in the
## pool even when the filter was off.)
func matches_power(d: CardData) -> bool:
	if power_mode == Rank.OFF:
		return true
	return _matches_rank(power_mode, power_value, d, d.power)


## `@TOUGHNESS` — the same three options *"based solely on their defensive
## damage-absorbing capability"*.
func matches_toughness(d: CardData) -> bool:
	if toughness_mode == Rank.OFF:
		return true
	return _matches_rank(toughness_mode, toughness_value, d, d.toughness)


static func _matches_rank(mode: int, limit: int, d: CardData, value: int) -> bool:
	if mode == Rank.OFF:
		return true
	if not d.is_creature():
		return false
	match mode:
		Rank.GE:
			return value >= limit
		Rank.LE:
			return value <= limit
		Rank.EQ:
			return value == limit
	return true


## `@RARITY` — `check_rarity` (`deckdll.cpp:7107`): off is everything;
## on is an OR over the ticked kinds. A card can be both a rare and
## restricted (Sol Ring is uncommon and restricted), so each tick is
## asked in turn.
func matches_rarity(d: CardData) -> bool:
	if not rarity_on:
		return true
	var kinds := rarity_kinds(d, ban_list)
	for kind in kinds:
		if rarity_ticked(kind):
			return true
	return false


## Every [enum Rarity] that describes [param d]: its printed rarity
## ([method DeckStats.rarity_of]) and the lists it is on — the tournament
## lists, or with [param bans] that [ClassicBans] list ([member ban_list]).
static func rarity_kinds(d: CardData, bans := "") -> Array[int]:
	var kinds: Array[int] = []
	match DeckStats.rarity_of(d.card_name):
		"common":
			kinds.append(Rarity.COMMON)
		"uncommon":
			kinds.append(Rarity.UNCOMMON)
		"rare":
			kinds.append(Rarity.RARE)
	if bans != "":
		if ClassicBans.is_restricted(d.card_name, bans):
			kinds.append(Rarity.RESTRICTED)
		if ClassicBans.is_banned(d.card_name, bans):
			kinds.append(Rarity.BANNED)
		return kinds
	if DeckFormat.RESTRICTED.has(d.card_name):
		kinds.append(Rarity.RESTRICTED)
	if DeckFormat.BANNED.has(d.card_name):
		kinds.append(Rarity.BANNED)
	return kinds


## `@ARTIST` — off is everything; on shows the ticked artists' cards.
func matches_artist(d: CardData) -> bool:
	return not artist_on or artist_ticked(d.artist)


## `@ABILITY` — `check_abilities` (`deckdll.cpp:7126`): off is everything;
## on with neither scope is nothing; otherwise a card is shown if any
## ticked ability is on it natively (Native) or handed out by it (Gives).
func matches_ability(d: CardData) -> bool:
	if not ability_on:
		return true
	if not ability_native and not ability_gives:
		return false
	var wanted := _ability_mask()
	if ability_native and (DeckAbilities.native(d) & wanted):
		return true
	return ability_gives and (DeckAbilities.gives(d) & wanted) != 0


## The ticked abilities as a mask over [enum DeckAbilities.Ability],
## rebuilt with the other masks whenever [member revision] moves.
var _ability_mask_revision := -1
var _ability_on_mask := 0


func _ability_mask() -> int:
	if _ability_mask_revision != revision:
		_ability_mask_revision = revision
		_ability_on_mask = 0
		for ability in DeckAbilities.Ability.values():
			if ability_ticked(ability):
				_ability_on_mask |= 1 << ability
	return _ability_on_mask


## The survivors of [param pool], in [member sort_mode] order. A name
## PREFIX match sorts ahead of a mid-name match, so typing the first few
## letters of a card puts it at the front of the Inventory — which is
## what the manual promises that box does.
##
## The sort keys are computed ONCE per survivor rather than inside the
## comparator: 800 cards is ~7000 comparisons, and building two format
## strings in each of them was most of what this screen spent its time on
## (measured 8.3 ms per call before, 1.6 ms after).
##
## The SECOND audit pass took the remaining allocation out too: the key is
## now an INT read from [method _facts_for]'s per-card table rather than a
## freshly formatted String, so the comparator compares two integers and
## only falls through to the name on a tie.
##
## The THIRD audit pass (2026-09-01) took the SORT out of this call
## altogether. What is sorted is the POOL, which never changes and whose
## order depends only on [member sort_mode] — so it is sorted once per
## order and kept ([method _pool_in_order]), and a filter change becomes a
## walk of that order splitting the survivors into the prefix matches and
## the rest. Concatenating the two lists reproduces the old
## `[prefix, rank, name]` order exactly, because each list is already in
## `[rank, name]` order. Measured on 829 cards: 3.52 ms -> 2.29 ms, and the
## sort itself 1.23 ms -> 0.08 ms.
##
## CAMPAIGN 2026-11-26 (smooth2 #3): WHAT DID NOT MOVE IS NOT ASKED AGAIN.
## With every card pack on the pool is 3,684 cards and one walk of it
## through [method matches] cost 17-30 ms — on every letter typed and
## every medallion clicked, though a letter changes only the type-ahead's
## answer and a medallion only its own group's. So the answers are kept
## per group ([method _keep_groups]): the sets, the colors, the types and
## the Other Filters each as one byte per card, asked again only when that
## group's own state moved; the cards that pass all four are the BASE, and
## the type-ahead walks the base's folded names — or, when the needle only
## grew ("se" to "ser"), the cards the last needle left. The list returned
## is the one the plain walk returned, card for card
## (`tests/unit/test_c1126_deck_filter.gd` compares them).
func apply(pool: Array) -> Array[CardData]:
	var ordered := _pool_in_order(pool)
	_sync_masks()
	_keep_groups(ordered)
	var needle := _needle
	var lead: Array[CardData] = []
	if needle == "":
		_typed = ""
		lead.resize(_base.size())
		for i in _base.size():
			lead[i] = ordered[_base[i]]
		return lead
	# The names by their keys ([member _name_needle]); only signs typed,
	# by their folded names, as before.
	var by_key := _name_needle != ""
	var want := _name_needle if by_key else needle
	var names := _kept_name_keys() if by_key else _kept_names
	var from := _base
	if _typed != "" and _typed_base == _base_serial and _typed_rules == search_rules \
			and needle.contains(_typed) and (_typed_key != "") == by_key \
			and (not by_key or _name_needle.contains(_typed_key)):
		from = _typed_hits
	var hits := PackedInt32Array()
	var rest: Array[CardData] = []
	for i in from:
		var name := names[i]
		if name.contains(want):
			hits.append(i)
			# A name PREFIX match leads, which is what the manual promises
			# the type-ahead does.
			if name.begins_with(want):
				lead.append(ordered[i])
			else:
				rest.append(ordered[i])
		elif search_rules and String(_facts_for(ordered[i])[FACT_TEXT]).contains(needle):
			hits.append(i)
			rest.append(ordered[i])
	_typed = needle
	_typed_key = _name_needle
	_typed_base = _base_serial
	_typed_rules = search_rules
	_typed_hits = hits
	lead.append_array(rest)
	return lead


## The order [method apply] last walked and each card's folded name in it.
var _kept_order: Array[CardData] = []
var _kept_names := PackedStringArray()
## Each name's key in that order ([method _kept_name_keys]), made at the
## first name looked for by its key.
var _kept_keys := PackedStringArray()
var _kept_registry := -1
## Per group (sets, colors, types, Other Filters): the state it was asked
## under, and one byte per card of [member _kept_order] — 1 passes.
var _group_stamps: Array = [null, null, null, null]
var _group_passes: Array[PackedByteArray] = [PackedByteArray(), PackedByteArray(),
	PackedByteArray(), PackedByteArray()]
## The cards that pass all four groups, as indices into [member
## _kept_order], and a number that moves whenever they are worked out anew.
var _base := PackedInt32Array()
var _base_serial := 0
## The last needle walked, the base and rules-text switch it was walked
## under, and the cards it left (indices into [member _kept_order]).
var _typed := ""
var _typed_key := ""
var _typed_base := -1
var _typed_rules := false
var _typed_hits := PackedInt32Array()


## The names of [member _kept_order] as the type-ahead looks for them
## ([method _name_key_of]), made once an order.
func _kept_name_keys() -> PackedStringArray:
	if _kept_keys.size() != _kept_order.size():
		_kept_keys.resize(_kept_order.size())
		for i in _kept_order.size():
			_kept_keys[i] = _name_key_of(_kept_order[i])
	return _kept_keys


## Bring the four groups' answers up to date for [param ordered]. Each
## group's stamp is its STATE ITSELF, hashed — not [member revision],
## which a caller writing `filter.sets[code] = false` does not move.
func _keep_groups(ordered: Array[CardData]) -> void:
	var count := ordered.size()
	if not is_same(_kept_order, ordered) or _kept_registry != CardRegistry.revision \
			or _kept_names.size() != count:
		_kept_order = ordered
		_kept_registry = CardRegistry.revision
		_kept_names.resize(count)
		for i in count:
			_kept_names[i] = _facts_for(ordered[i])[FACT_NAME]
		_kept_keys = PackedStringArray()
		_group_stamps = [null, null, null, null]
	var stamps: Array = [
		[sets, completion_pack_on, original_cards_on].hash(),
		[colors, gold, gold_mode].hash(),
		[types, land_mode, artifact_creatures, artifact_noncreatures, creature_summon,
			creature_artifact, creature_list_on, creature_types, enchantments].hash(),
		[cost_mode, cost_value, power_mode, power_value, toughness_mode, toughness_value,
			rarity_on, rarities, ban_list, artist_on, artists, ability_on, ability_native,
			ability_gives, abilities].hash(),
	]
	var moved := false
	for group in 4:
		if _group_stamps[group] == stamps[group] and _group_passes[group].size() == count:
			continue
		moved = true
		_group_stamps[group] = stamps[group]
		var passes := PackedByteArray()
		passes.resize(count)
		match group:
			0:
				for i in count:
					passes[i] = 1 if matches_set(ordered[i]) else 0
			1:
				for i in count:
					passes[i] = 1 if matches_color(ordered[i]) else 0
			2:
				for i in count:
					passes[i] = 1 if matches_type(ordered[i]) else 0
			3:
				if cost_mode == Cost.OFF and power_mode == Rank.OFF and toughness_mode == Rank.OFF \
						and not rarity_on and not artist_on and not ability_on:
					passes.fill(1)
				else:
					for i in count:
						var d := ordered[i]
						passes[i] = 1 if matches_cost(d) and matches_power(d) and matches_toughness(d) \
							and matches_rarity(d) and matches_artist(d) and matches_ability(d) else 0
		_group_passes[group] = passes
	if not moved:
		return
	var in_sets := _group_passes[0]
	var in_colors := _group_passes[1]
	var in_types := _group_passes[2]
	var in_others := _group_passes[3]
	var base := PackedInt32Array()
	for i in count:
		if in_sets[i] & in_colors[i] & in_types[i] & in_others[i]:
			base.append(i)
	_base = base
	_base_serial += 1


## THE POOL IN [member sort_mode] ORDER, sorted once and kept.
##
## The cache is only used for the SAME ARRAY INSTANCE — `is_same` is
## reference identity for an Array — and only while its length still
## matches, so a caller passing a different list (a test with two cards,
## say) gets a fresh sort and never another list's cards. The order itself
## depends on nothing but the card facts, which never change, and on
## [member sort_mode].
##
## AND ONLY WITHIN ONE REGISTRY LOAD (2026-10-03): the Deck Builder refills
## its pool array IN PLACE when the card packs change, and a reload that
## leaves the count alone (Pack 7, a pure reprint set, with Packs 2-4 on)
## kept serving the pre-reload [CardData] objects for good.
##
## A NEW FILTER over THE LIBRARY reads the order the last one sorted
## ([member _library_orders], kept at class level for one registry load):
## the same cards in the same array order sort to the same order, so the
## next builder's Inventory is not sorted again (h5-10 round 2).
var _order: Array[CardData] = []
var _order_pool: Array = []
var _order_mode := -1
var _order_registry := -1


func _pool_in_order(pool: Array) -> Array[CardData]:
	if _order_mode == sort_mode and _order.size() == pool.size() \
			and is_same(_order_pool, pool) \
			and _order_registry == CardRegistry.revision:
		return _order
	# AND THE WHOLE LIBRARY'S ORDER IS KEPT ACROSS FILTERS (h5-10 round 2):
	# a new builder's array of the same cards reads it from the table.
	var library := _is_the_library(pool)
	var indices: PackedInt32Array = _library_orders.get(sort_mode, PackedInt32Array()) \
		if library else PackedInt32Array()
	if indices.size() != pool.size():
		indices = _sorted_indices(pool)
		if library:
			_library_orders[sort_mode] = indices
	var out: Array[CardData] = []
	out.resize(indices.size())
	for i in indices.size():
		out[i] = pool[indices[i]]
	_order = out
	_order_pool = pool
	_order_mode = sort_mode
	_order_registry = CardRegistry.revision
	return out


## [param pool] in [member sort_mode] order, as indices into it. The keys
## are worked out once per card and compared as integers, the name
## deciding a tie (see [method apply]).
func _sorted_indices(pool: Array) -> PackedInt32Array:
	var column: int = SORT_COLUMN.get(sort_mode, FACT_NAME)
	var keyed: Array = []
	keyed.resize(pool.size())
	for i in pool.size():
		var facts := _facts_for(pool[i])
		# Sort.NAME has no rank of its own; the name below decides it. A
		# rarity is no fact of the card's ([DeckStats]), and asked here alone:
		# the order is kept, so once a pool.
		var rank := 0
		if sort_mode == Sort.RARITY:
			rank = DeckStats.rarity_rank(pool[i])
		elif column != FACT_NAME:
			rank = int(facts[column])
		keyed[i] = [rank, facts[FACT_NAME], i]
	keyed.sort_custom(func(a: Array, b: Array) -> bool:
		if a[0] != b[0]:
			return a[0] < b[0]
		return a[1] < b[1])
	var indices := PackedInt32Array()
	indices.resize(keyed.size())
	for i in keyed.size():
		indices[i] = keyed[i][2]
	return indices


## Is [param pool] THE LIBRARY — every registered card, in the same array
## order as the one the kept orders index? A library-sized array in any
## other order (or of other cards) becomes the library the table indexes
## from now on, its orders sorted afresh. A smaller list — a sealed pool, a
## test's two cards — is never the library and never touches the table.
static func _is_the_library(pool: Array) -> bool:
	_follow_registry()
	if pool.size() != CardRegistry.size():
		return false
	var same := _library_ids.size() == pool.size()
	if same:
		for i in pool.size():
			if (pool[i] as CardData).get_instance_id() != _library_ids[i]:
				same = false
				break
	if not same:
		_library_ids.resize(pool.size())
		for i in pool.size():
			_library_ids[i] = (pool[i] as CardData).get_instance_id()
		_library_orders.clear()
	return true


## Creatures first, lands last — how a decklist is written.
static func type_rank(d: CardData) -> int:
	for i in TYPE_SORT_RANK.size():
		if d.types & TYPE_SORT_RANK[i]:
			return i
	return TYPE_SORT_RANK.size()


## WUBRG, then gold, then colourless — the order the mana pool and the
## mana stripes are already drawn in (Mtg.WUBRG).
static func color_rank(d: CardData) -> int:
	var mask := d.color_mask()
	if mask == 0:
		return 7
	var lit := 0
	var first := 6
	for i in Mtg.WUBRG.size():
		if mask & Mtg.WUBRG[i]:
			lit += 1
			first = mini(first, i)
	return 6 if lit > 1 else first
