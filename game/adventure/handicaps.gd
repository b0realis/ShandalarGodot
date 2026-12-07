class_name Handicaps
extends RefCounted
## HANDICAPS — rules a player sets on themself (the owner, 2026-12-06: "One
## big ask of players is self-imposed rules to extend the appeal of the
## game … another button below campaign setting called "Handicap" - player
## side only!"). [ours] Chosen at the Embark ([HandicapWindow]), kept for
## the whole adventure.
##
## PLAYER SIDE ONLY. A handicap binds the hero alone: the deck the hero
## duels with, and the hero's own trade at a Nomad's Bazaar. The world is
## untouched — the wizards and the creatures keep the decks they were built
## with, and the shops, traders, lairs and rewards offer what they always
## did. Every card may still be found, bought, won, traded and sold: a card
## a handicap bars from the deck waits in the hero's bag ([method settle]).
##
## The handicaps, the owner's list:
##  - [constant BAZAAR_ONE]: one card (one trade) at a Nomad's Bazaar;
##  - [constant NO_POWER_NINE], [constant NO_HYPNOTIC_SPECTER], [constant
##    NO_DARK_RITUAL]: those cards barred ([constant BARRED_BY]);
##  - [constant EXCLUDED]: cards of the player's own choosing barred (from
##    the base cards and the installed packs; lands are not offered);
##  - [constant COLORS]: the deck of one color — its cards of that color,
##    with more colors among them, artifacts and colorless cards; lands
##    that make that color or no colored mana — or of no color at all —
##    colorless cards and artifacts, any land ([method color_refusal]);
##  - [constant MOST_60]: at most 60 cards;
##  - [constant ONE_COPY]: one copy of each card, basic lands aside;
##  - [constant PAUPER]: commons only — a card printed as a common in any
##    set the game knows ([method is_common]); basic lands always;
##
## and the second list (the owner, 2026-12-06, from the suggestions):
##  - [constant PEASANT]: commons and uncommons only ([method
##    is_uncommon]); Pauper, the stricter, wins when both are given;
##  - [constant NO_ANTE_CARDS]: the cards that play for ante (Contract from
##    Below, Darkpact, Jeweled Bird …, [method MtgGame.is_ante_card])
##    barred, as paper Magic bars them;
##  - [constant NO_MULLIGANS]: the hero keeps the hand dealt in every duel
##    ([method CreatureMeeting.campaign_rules]) — the one rule of the duel
##    itself, not of the deck.
##
## ONE DICTIONARY, `{key: value}` with only what is chosen (empty: none), in
## [member AdventureSetup.handicaps], the record, [member
## AdventurePlayer.handicaps] and the save's hero (absent: none; the save's
## format unchanged), cleaned on every read ([method cleaned]). A new
## handicap is a key here, its check in [method refusal] or [method
## add_refusal], its row in [HandicapWindow], and its bit at the end of
## [constant ChallengeCode.FLAG_BITS].
##
## THE HALL OF FAME acknowledges them ([method count], [method words]): a
## won line names its handicaps and how many.
##
## Where they are kept: the first deck is dealt within them ([method
## StarterDeck.deal]); the adventure's deck builder refuses a card they bar
## and asks before it is left with one ([AdventureBuilder]); a card won
## into the deck in use that they bar stays in the bag ([method
## may_join]); before every duel the deck in use is settled ([method
## settle], from [method DeckRescue.rescue]); a short deck is filled with
## basic lands they allow ([method basics]); the trader dims a card they
## bar; the Nomad's Bazaar trades once ([method bazaar_once]).

const BAZAAR_ONE := "bazaar_one"
const NO_POWER_NINE := "no_power_nine"
const NO_HYPNOTIC_SPECTER := "no_hypnotic_specter"
const NO_DARK_RITUAL := "no_dark_ritual"
const EXCLUDED := "excluded"
const COLORS := "colors"
const MOST_60 := "most_60"
const ONE_COPY := "one_copy"
const PAUPER := "pauper"
const PEASANT := "peasant"
const NO_ANTE_CARDS := "no_ante_cards"
const NO_MULLIGANS := "no_mulligans"
## [constant COLORS]' value for a deck of no color.
const COLORLESS := "colorless"
## The handicaps that are on or off.
const FLAGS: Array[String] = [BAZAAR_ONE, NO_POWER_NINE, NO_HYPNOTIC_SPECTER, NO_DARK_RITUAL,
	MOST_60, ONE_COPY, PAUPER, PEASANT, NO_ANTE_CARDS, NO_MULLIGANS]
## The order the Embark's line, the tooltips and the Hall name them in.
const SAID_ORDER: Array[String] = [MOST_60, ONE_COPY, PAUPER, PEASANT, NO_MULLIGANS, NO_POWER_NINE,
	NO_ANTE_CARDS, NO_HYPNOTIC_SPECTER, NO_DARK_RITUAL, BAZAAR_ONE]
## The cards a flag bars, by their names in the card data.
const BARRED_BY := {
	NO_POWER_NINE: ["Ancestral Recall", "Black Lotus", "Mox Emerald", "Mox Jet", "Mox Pearl",
		"Mox Ruby", "Mox Sapphire", "Time Walk", "Timetwister"],
	NO_HYPNOTIC_SPECTER: ["Hypnotic Specter"],
	NO_DARK_RITUAL: ["Dark Ritual"],
}
const DECK_MOST := 60
## The most cards a player's own list holds, and the longest name kept.
const EXCLUDED_MOST := 1000
const NAME_MOST := 141

## The five colors' bits of [enum Mtg.ManaColor] (colorless left out).
const COLOR_BITS := 31

## The handicaps by name, for the window, the Embark's line and the Help.
const NAMES := {
	BAZAAR_ONE: "One card at a Nomad's Bazaar",
	NO_POWER_NINE: "No Power Nine",
	NO_HYPNOTIC_SPECTER: "No Hypnotic Specter",
	NO_DARK_RITUAL: "No Dark Ritual",
	MOST_60: "At most 60 cards",
	ONE_COPY: "One copy of each card",
	PAUPER: "Pauper: commons only",
	PEASANT: "Peasant: commons and uncommons only",
	NO_ANTE_CARDS: "No ante cards",
	NO_MULLIGANS: "No mulligans",
}
const SHORT := {
	BAZAAR_ONE: "One Bazaar card",
	NO_POWER_NINE: "No Power Nine",
	NO_HYPNOTIC_SPECTER: "No Specter",
	NO_DARK_RITUAL: "No Dark Ritual",
	MOST_60: "At most 60",
	ONE_COPY: "One of each",
	PAUPER: "Pauper",
	PEASANT: "Peasant",
	NO_ANTE_CARDS: "No ante cards",
	NO_MULLIGANS: "No mulligans",
}
const NONE_WORDS := "No handicaps"
const PLAYER_SIDE := "Handicaps bind only you: the deck you duel with, your own opening hand, and your own trade at a Nomad's Bazaar. The wizards and the creatures of Shandalar keep their decks as they were built, and the shops, traders, lairs and rewards offer what they always do. You may still find, buy, win, trade and sell any card; a card your handicaps bar from your deck waits in your bag."

## Why a card stays out of the deck ([method refusal], [method
## add_refusal]).
const BARRED := "%s: %s is barred from your deck."
const NOT_OF_COLOR := "One color (%s): %s is not %s."
const NOT_COLORLESS := "Colorless only: %s has a color."
const LAND_NOT_OF_COLOR := "One color (%s): %s makes no %s mana."
const NOT_COMMON := "Pauper: %s was never printed as a common."
const NOT_UNCOMMON := "Peasant: %s was never printed as a common or an uncommon."
const PLAYS_FOR_ANTE := "No ante cards: %s plays for ante."
const HELD_ONCE := "One copy of each card: your deck holds %s already."
const FULL := "At most 60 cards: your deck holds 60."
## Said as a card won into the deck in use waits in the bag instead.
const KEPT_OUT := "Your handicaps keep %s out of your deck: it waits in your bag."
const BAZAAR_DONE := "Your handicap: the nomads trade you one card only."
## Said in the opening hand's window under [constant NO_MULLIGANS].
const NO_MULLIGAN_LINE := "Your handicap: no mulligans. You keep the hand you were dealt."

## [method rarest]'s answers, by name, for the registry's revision.
static var _rarest := {}
static var _rarest_at := -1
## [method refusal]'s answers, by name, for ONE value of handicaps (the very
## dictionary: a value is replaced, never changed in place — [method
## cleaned]) and the registry's revision (the optimization pass of
## 2026-12-06: a trader's long list asked again on every row and slice).
## The answers themselves are kept by what a verdict reads ([method
## _verdict_key], [member _tables]): a dictionary that differs only in At
## most 60 cards, One copy, No mulligans or the Bazaar's one card — or comes
## back to handicaps judged before — finds them judged (the smoothness
## campaign of 2026-12-07, F4: every tick in the Handicap window made a new
## dictionary and judged all 3,537 cards again, 15-25 ms). These statics are
## the main thread's: the adventure's screens and panes ask them; no Deck Lab
## duel reaches a handicap.
static var _verdicts := {}
static var _verdicts_of: Variant = null
static var _verdicts_at := -1
## The verdict tables by [method _verdict_key], for the registry's revision
## [member _tables_at]; the oldest let go past [constant TABLES_MOST].
static var _tables := {}
static var _tables_at := -1
const TABLES_MOST := 6
## [method allowed_count]'s answers by its key (the verdicts' key, the packs,
## the registry's revision).
static var _counts := {}
const COUNTS_MOST := 16
## [method pickable]'s rows, for the packs and the registry they were made
## for.
static var _pickable: Array[Dictionary] = []
static var _pickable_key := ""


# ------------------------------------------------------------ the value --

## [param value] as handicaps: only the keys known, a flag only when true,
## the color only one of [constant AdventurePlayer.COLORS] or [constant
## COLORLESS], the player's own list names (no longer than [constant
## NAME_MOST]) once each, sorted, at most [constant EXCLUDED_MOST]. A save,
## a record or the remembered choice is read through it: anything else is
## no handicap.
static func cleaned(value: Variant) -> Dictionary:
	var out := {}
	if not value is Dictionary:
		return out
	var given := value as Dictionary
	for key in FLAGS:
		if given.get(key) is bool and bool(given[key]):
			out[key] = true
	# Pauper is the stricter of the two rarities: it wins.
	if out.has(PAUPER):
		out.erase(PEASANT)
	var hue: Variant = given.get(COLORS)
	if hue is String and (String(hue) in AdventurePlayer.COLORS or String(hue) == COLORLESS):
		out[COLORS] = String(hue)
	var names: Variant = given.get(EXCLUDED)
	if names is Array:
		var kept := {}
		for name in names:
			if name is String:
				var text := String(name).strip_edges()
				# A basic land is never barred (a code's list could name one):
				# a short deck is filled with them ([method basics]).
				if text != "" and text.length() <= NAME_MOST and not CardShop.is_basic_land(text):
					kept[text] = true
		var list: Array[String] = []
		for text in kept:
			list.append(String(text))
		list.sort()
		if list.size() > EXCLUDED_MOST:
			list.resize(EXCLUDED_MOST)
		if not list.is_empty():
			out[EXCLUDED] = list
	return out


## Whether [param handicaps] hold [param key] (a flag of [constant FLAGS]).
static func on(handicaps: Dictionary, key: String) -> bool:
	return bool(handicaps.get(key, false))


## The deck's color rule: "" none, a color of [constant
## AdventurePlayer.COLORS], or [constant COLORLESS].
static func deck_color(handicaps: Dictionary) -> String:
	return String(handicaps.get(COLORS, ""))


## The player's own list ([constant EXCLUDED]).
static func excluded(handicaps: Dictionary) -> Array[String]:
	var out: Array[String] = []
	out.assign(handicaps.get(EXCLUDED, []))
	return out


## Every card barred by name — the flags' cards and the player's own list —
## `{name: why}`, why the flag's name or "Your list".
static func barred_names(handicaps: Dictionary) -> Dictionary:
	var out := {}
	for key in BARRED_BY:
		if on(handicaps, key):
			for card_name in BARRED_BY[key]:
				out[String(card_name)] = String(NAMES[key])
	for card_name in excluded(handicaps):
		if not out.has(card_name):
			out[card_name] = "Your list"
	return out


## Why [param card_name] is barred by name — the flag's name, or "Your
## list" — or "" when it is not.
static func barred_why(handicaps: Dictionary, card_name: String) -> String:
	for key in BARRED_BY:
		if on(handicaps, key) and (BARRED_BY[key] as Array).has(card_name):
			return String(NAMES[key])
	if (handicaps.get(EXCLUDED, []) as Array).has(card_name):
		return "Your list"
	return ""


## Whether the hero [param player] has the Nomad's Bazaar trade once.
static func bazaar_once(player: AdventurePlayer) -> bool:
	return player != null and on(player.handicaps, BAZAAR_ONE)


## Whether the hero [param player] may take no mulligan ([constant
## NO_MULLIGANS]).
static func no_mulligans(player: AdventurePlayer) -> bool:
	return player != null and on(player.handicaps, NO_MULLIGANS)


## The rarity rule: [constant PAUPER], [constant PEASANT] or "".
static func rarity(handicaps: Dictionary) -> String:
	if on(handicaps, PAUPER):
		return PAUPER
	return PEASANT if on(handicaps, PEASANT) else ""


## HOW MANY HANDICAPS [param handicaps] hold — each flag, the deck's colors,
## the player's own list each one — for the Hall of Fame. A handicap that
## bars cards counts only when it bars one the others allow (the bug
## campaign of 2026-12-06: No Power Nine under Pauper, No Dark Ritual under
## One color: red, a list of cards the game does not know — free ticks
## that would stand a hero higher in the Hall) — and, for a hero under the
## Classic MTG card rule ([param classic], [method classic_of]), one its ban
## list does not ban already (the bug campaign of 2026-12-07: No ante cards
## under any Classic list).
static func count(handicaps: Dictionary, classic := "") -> int:
	var held := counted(handicaps, classic)
	var n := 0
	for key in FLAGS:
		if on(held, key):
			n += 1
	if deck_color(held) != "":
		n += 1
	if not excluded(held).is_empty():
		n += 1
	return n


## [param handicaps] with only the handicaps [method count] counts — the
## Hall's words and the win's line name these, so the number and the names
## agree (the second bug campaign of 2026-12-06). Each is judged against
## the handicaps still kept, the player's own list first, then the flags
## (the bug campaign of 2026-12-07: No Hypnotic Specter with Hypnotic
## Specter on the list too — each covered by the other, both went; one rule
## twice now counts once, the flag's name kept).
static func counted(handicaps: Dictionary, classic := "") -> Dictionary:
	var out := handicaps.duplicate(true)
	var own := excluded(handicaps)
	if not own.is_empty() and not _bites(out, EXCLUDED, own, classic):
		out.erase(EXCLUDED)
	for key in FLAGS:
		if on(out, key) and not _bites(out, key, _barred_by(key), classic):
			out.erase(key)
	return out


## The ban list of [param player]'s Classic MTG card rule ([constant
## AdventurePlayer.RULE_CLASSIC]; [ClassicBans]) for [method count] — ""
## under another card rule, which bans nothing.
static func classic_of(player: AdventurePlayer) -> String:
	if player == null or player.card_rule != AdventurePlayer.RULE_CLASSIC:
		return ""
	return ClassicBans.key_of(player.ban_list)


## The cards handicap [param key] bars by name or text ([] for a rule of
## another kind).
static func _barred_by(key: String) -> Array:
	if BARRED_BY.has(key):
		return BARRED_BY[key]
	if key == NO_ANTE_CARDS:
		var ante: Array = []
		for card_name in CardRegistry.all_names():
			if MtgGame.is_ante_card(CardRegistry.get_card(String(card_name))):
				ante.append(String(card_name))
		return ante
	return []


## Whether handicap [param key] keeps out a card of [param names] that the
## other handicaps would let in (a rule that bars no card by name: always)
## — and that the Classic MTG rules' ban list [param classic] ("" none)
## would let in too.
static func _bites(handicaps: Dictionary, key: String, names: Array, classic := "") -> bool:
	if not BARRED_BY.has(key) and key != NO_ANTE_CARDS and key != EXCLUDED:
		return true
	var rest := handicaps.duplicate()
	rest.erase(key)
	for card_name in names:
		if CardRegistry.has_card(String(card_name)) and _judged(rest, String(card_name)) == "" \
				and (classic == "" or DeckModel.classic_allowance(String(card_name), false, classic) != 0):
			return true
	return false


# -------------------------------------------------------------- a card --

## WHY [param card_name] MAY NOT GO IN THE HERO'S DECK AT ALL under
## [param handicaps] — barred by name, of a color the deck may not hold, not
## common under Pauper — or "" when it may. A card the game does not know
## now (its pack switched off) is judged by its name alone.
static func refusal(handicaps: Dictionary, card_name: String) -> String:
	if handicaps.is_empty():
		return ""
	if not is_same(handicaps, _verdicts_of) or _verdicts_at != CardRegistry.revision:
		_verdicts = _table(_verdict_key(handicaps))
		_verdicts_of = handicaps
		_verdicts_at = CardRegistry.revision
	if _verdicts.has(card_name):
		return String(_verdicts[card_name])
	var said := _judged(handicaps, card_name)
	_verdicts[card_name] = said
	return said


## WHAT A VERDICT READS of [param handicaps] ([method _judged]): the flags that
## bar cards by name or text, the rarity, the deck's color and the player's
## own list — never At most 60 cards, One copy, No mulligans nor the Bazaar's
## one card, which bar no card by itself. A new handicap that bars cards adds
## its part here.
static func _verdict_key(handicaps: Dictionary) -> Array:
	# The list copied: a key must not change under the table it finds.
	var own: Variant = handicaps.get(EXCLUDED, [])
	return [on(handicaps, NO_POWER_NINE), on(handicaps, NO_HYPNOTIC_SPECTER), on(handicaps, NO_DARK_RITUAL),
		on(handicaps, NO_ANTE_CARDS), rarity(handicaps), deck_color(handicaps),
		(own as Array).duplicate() if own is Array else []]


## The verdict table for [param key] ([method _verdict_key]), made empty the
## first time; every table let go when the registry changed.
static func _table(key: Array) -> Dictionary:
	if _tables_at != CardRegistry.revision:
		_tables = {}
		_tables_at = CardRegistry.revision
	if not _tables.has(key):
		if _tables.size() >= TABLES_MOST:
			_tables.erase(_tables.keys()[0])
		_tables[key] = {}
	return _tables[key]


## [method refusal] worked out.
static func _judged(handicaps: Dictionary, card_name: String) -> String:
	var why := barred_why(handicaps, card_name)
	if why != "":
		return BARRED % [why, card_name]
	if not CardRegistry.has_card(card_name):
		return ""
	var said := color_refusal(handicaps, card_name)
	if said != "":
		return said
	if on(handicaps, NO_ANTE_CARDS) and MtgGame.is_ante_card(CardRegistry.get_card(card_name)):
		return PLAYS_FOR_ANTE % card_name
	match rarity(handicaps):
		PAUPER:
			if not is_common(card_name):
				return NOT_COMMON % card_name
		PEASANT:
			if not is_uncommon(card_name):
				return NOT_UNCOMMON % card_name
	return ""


## The deck color's word on [param card_name] ("" it may go in):
##  - one color: a land that makes that color, or no colored mana at all
##    (City of Brass makes every color; Strip Mine none); any other card of
##    that color — with more colors too — or of none (an artifact);
##  - colorless only: any land; any other card of no color.
static func color_refusal(handicaps: Dictionary, card_name: String) -> String:
	var hue := deck_color(handicaps)
	if hue == "" or not CardRegistry.has_card(card_name):
		return ""
	var data := CardRegistry.get_card(card_name)
	if hue == COLORLESS:
		if data.is_land() or data.color_mask() & COLOR_BITS == 0:
			return ""
		return NOT_COLORLESS % card_name
	var mask := int(StarterDeck.MASKS.get(hue, 0))
	if data.is_land():
		var makes := land_colors(data)
		return "" if makes == 0 or makes & mask != 0 else LAND_NOT_OF_COLOR % [hue, card_name, hue]
	var colors := data.color_mask() & COLOR_BITS
	return "" if colors == 0 or colors & mask != 0 else NOT_OF_COLOR % [hue, card_name, hue]


## The colors of mana land [param data] makes ([enum Mtg.ManaColor] bits,
## colorless left out): its mana abilities' and its basic land types'.
static func land_colors(data: CardData) -> int:
	var mask := AutoDeck.produces(data)
	# A land whose color is chosen as it taps (Gem Bazaar, Reflecting Pool):
	# any color (the bug pass of 2026-12-06).
	for ability in data.mana_abilities:
		if ability.dynamic_color.is_valid() or ability.color_options.is_valid():
			mask |= COLOR_BITS
	for kind in data.subtypes:
		mask |= int(Mtg.BASIC_LAND_COLORS.get(String(kind), 0))
	return mask & COLOR_BITS


## WHETHER [param card_name] IS A COMMON for Pauper: a basic land, or a card
## printed as a common in any set the game knows — the base sets and the
## packs' own catalogues (Hurr Jackal, common in Arabian Nights, is; a rare
## reprinted at common later is too, as in the paper format).
static func is_common(card_name: String) -> bool:
	return CardShop.is_basic_land(card_name) or rarest(card_name) <= COMMON


## Whether [param card_name] is a common or an uncommon for Peasant: as
## [method is_common], uncommon printings counted too.
static func is_uncommon(card_name: String) -> bool:
	return CardShop.is_basic_land(card_name) or rarest(card_name) <= UNCOMMON


## The Astral set, whose cards the data calls common and the game special.
const ASTRAL := "past"
## [method rarest]'s ranks.
const COMMON := 0
const UNCOMMON := 1
const RARER := 2


## THE LOWEST RARITY [param card_name] was ever printed at, among the sets
## the game knows — the packs' catalogues ([method
## AdventurePacks.printed_rarity]) and the active sets: [constant COMMON],
## [constant UNCOMMON], else [constant RARER] (rare, special, none known).
static func rarest(card_name: String) -> int:
	if _rarest_at != CardRegistry.revision:
		_rarest = {}
		_rarest_at = CardRegistry.revision
	if _rarest.has(card_name):
		return int(_rarest[card_name])
	# Every pack's catalogue, its reprints too, whatever the Options switch on
	# (the bug campaign of 2026-12-06: Counterspell common only while Ice
	# Age was on); then the sets the registry reads.
	var low := mini(_rank(AdventurePacks.printed_rarity(card_name)), _rank(AdventurePacks.lowest_rarity(card_name)))
	if low > COMMON:
		for code in CardRegistry.active_set_order():
			# A community card of the same name says nothing of the real one;
			# nor do the Astral cards' "common" (special cards, never sold as
			# commons — [method CardValue.rarity]; the bug campaign).
			if code == CommunityCard.SET_CODE or code == ASTRAL:
				continue
			low = mini(low, _rank(CardRegistry.printed_rarity(card_name, code)))
			if low == COMMON:
				break
	_rarest[card_name] = low
	return low


static func _rank(printed: String) -> int:
	match printed.to_lower():
		"common":
			return COMMON
		"uncommon":
			return UNCOMMON
	return RARER


# -------------------------------------------------------------- a deck --

## WHY [param card_name] MAY NOT JOIN a deck of [param counts] (`{name:
## copies}`) — [method refusal], then one copy of each card (basic lands
## aside), then the 60 — or "" when it may.
static func add_refusal(handicaps: Dictionary, card_name: String, counts: Dictionary) -> String:
	if handicaps.is_empty():
		return ""
	var said := refusal(handicaps, card_name)
	if said != "":
		return said
	if on(handicaps, ONE_COPY) and not CardShop.is_basic_land(card_name) \
			and int(counts.get(card_name, 0)) >= 1:
		return HELD_ONCE % card_name
	if on(handicaps, MOST_60) and _total(counts) >= DECK_MOST:
		return FULL
	return ""


## WHAT [param handicaps] KEEP OUT of a deck of [param names] (one entry a
## copy, in order): `{kept, out}`, each a list of names, the copies kept in
## their order and those out — a barred card, a copy past the first under
## One copy, a card past the 60th.
static func trimmed(handicaps: Dictionary, names: Array) -> Dictionary:
	var kept: Array[String] = []
	var out: Array[String] = []
	var counts := {}
	for name in names:
		var card_name := String(name)
		if add_refusal(handicaps, card_name, counts) != "":
			out.append(card_name)
			continue
		kept.append(card_name)
		counts[card_name] = int(counts.get(card_name, 0)) + 1
	return {"kept": kept, "out": out}


## What [param handicaps] find wrong with a deck of [param counts] (`{name:
## copies}`), a line each — "Serra Angel — One color (red): Serra Angel is
## not red." — none when it may be played as it is.
static func deck_problems(handicaps: Dictionary, counts: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	if handicaps.is_empty():
		return lines
	var names: Array = counts.keys()
	names.sort()
	var held := 0
	for name in names:
		var card_name := String(name)
		var copies := int(counts[name])
		held += copies
		var said := refusal(handicaps, card_name)
		if said != "":
			lines.append(said)
		elif on(handicaps, ONE_COPY) and copies > 1 and not CardShop.is_basic_land(card_name):
			lines.append("One copy of each card: your deck holds %d %s." % [copies, card_name])
	if on(handicaps, MOST_60) and held > DECK_MOST:
		lines.append("At most 60 cards: your deck holds %d." % held)
	return lines


## THE DECK IN USE SETTLED: each copy of the hero's [param player] deck in
## use its handicaps keep out ([method trimmed], in the order the hero's
## cards are held) leaves the deck for the bag. The names that left, none
## when the deck was within them.
static func settle(player: AdventurePlayer) -> Array[String]:
	var gone: Array[String] = []
	if player == null or player.handicaps.is_empty():
		return gone
	var slot := player.current_deck
	var counts := {}
	for entry in player.cards:
		if not entry is Dictionary:
			continue
		var decks: Array = (entry as Dictionary).get("decks", []) as Array
		if not decks.has(slot):
			continue
		var card_name := String((entry as Dictionary).get("card", ""))
		# A card the game does not know now (its pack switched off) is not in
		# the deck that duels: neither counted nor moved.
		if not CardRegistry.has_card(card_name):
			continue
		if add_refusal(player.handicaps, card_name, counts) != "":
			var left := decks.duplicate()
			left.erase(slot)
			(entry as Dictionary)["decks"] = left
			gone.append(card_name)
			continue
		counts[card_name] = int(counts.get(card_name, 0)) + 1
	return gone


## Whether [param card_name], won into the deck in use, may join it there
## (a ruled town's prize: [method RuledTowns._into_deck]) — else it waits in
## the bag.
static func may_join(player: AdventurePlayer, card_name: String) -> bool:
	if player == null or player.handicaps.is_empty():
		return true
	var counts := {}
	for name in player.deck_cards():
		counts[name] = int(counts.get(name, 0)) + 1
	return add_refusal(player.handicaps, card_name, counts) == ""


## The basic lands a short deck may be filled with ([method
## CreatureMeeting.padded_deck]): [constant CreatureDeck.BASICS], those of
## other colors left out under one color.
static func basics(handicaps: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for basic in CreatureDeck.BASICS:
		if refusal(handicaps, basic) == "":
			out.append(basic)
	if out.is_empty():
		out.assign(CreatureDeck.BASICS)
	return out


static func _total(counts: Dictionary) -> int:
	var sum := 0
	for name in counts:
		sum += int(counts[name])
	return sum


# ---------------------------------------------------- the cards to bar --

## THE CARDS A PLAYER MAY BAR ([constant EXCLUDED], the owner: "player then
## selects cards from the installed packs and base cards, lands
## excluded"): `[{name, where}]` by name, each once — the adventure's base
## cards ([method CardTrade.catalogue]: the dungeons' treasures too), then
## every card of the packs [param packs] (their catalogues, installed or
## not yet switched on, [method AdventureExpansions.packs]) the base cards
## do not have; no land. [code]where[/code] is "Base cards" or the pack's
## title.
static func pickable(packs: Array) -> Array[Dictionary]:
	var sorted_packs := packs.duplicate()
	sorted_packs.sort()
	var key := "%d|%s" % [CardRegistry.revision, ",".join(PackedStringArray(sorted_packs))]
	if key == _pickable_key and not _pickable.is_empty():
		return _pickable.duplicate()
	var seen := {}
	var rows: Array[Dictionary] = []
	for row in CardTrade.catalogue(true):
		var card_name := String(row["name"])
		if seen.has(card_name) or int((row["facts"] as Dictionary).get("type", 0)) & CardValue.LAND != 0:
			continue
		seen[card_name] = true
		rows.append({"name": card_name, "where": "Base cards"})
	var service := AdventureExpansions.packs()
	if service != null:
		for contract in service.expansions():
			var id := String(contract.ID)
			if not id in packs:
				continue
			var title := AdventurePacks.title(id)
			for record in contract.records():
				var card_name := String((record as Dictionary).get("name", ""))
				if card_name == "" or seen.has(card_name) \
						or String((record as Dictionary).get("type_line", "")).contains("Land"):
					continue
				seen[card_name] = true
				rows.append({"name": card_name, "where": title})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a["name"]).naturalnocasecmp_to(String(b["name"])) < 0)
	_pickable = rows
	_pickable_key = key
	return rows.duplicate()


## HOW MANY OF THE CARDS A PLAYER MAY BAR ([method pickable], lands left
## out) [param handicaps] still allow in the deck: `Vector2i(allowed,
## all)` — the window's word on handicaps chosen together (Colorless only,
## Pauper and One copy leave few). Only the cards the game knows now are
## counted: a pack's card not yet read has no color or rarity to judge.
## Kept by what the verdicts read ([method _verdict_key]), the packs and the
## registry's revision: a tick that changes no verdict counts nothing again
## (the smoothness campaign of 2026-12-07, F4).
static func allowed_count(handicaps: Dictionary, packs: Array) -> Vector2i:
	var sorted_packs := packs.duplicate()
	sorted_packs.sort()
	var key := [_verdict_key(handicaps), sorted_packs, CardRegistry.revision]
	if _counts.has(key):
		return _counts[key]
	var all := 0
	var allowed := 0
	for row in pickable(packs):
		var card_name := String(row["name"])
		if not CardRegistry.has_card(card_name):
			continue
		all += 1
		if refusal(handicaps, card_name) == "":
			allowed += 1
	if _counts.size() >= COUNTS_MOST:
		_counts.clear()
	_counts[key] = Vector2i(allowed, all)
	return Vector2i(allowed, all)


# ------------------------------------------------------------ the words --

## The deck color in words: "One color: red", "Colorless only", "".
static func color_words(handicaps: Dictionary) -> String:
	var hue := deck_color(handicaps)
	if hue == COLORLESS:
		return "Colorless only"
	return "One color: %s" % hue if hue != "" else ""


## THE ONE LINE under the Embark's Handicap button: "One color: red · 60
## cards · Pauper · 3 cards barred" — [constant NONE_WORDS] with none.
static func summary(handicaps: Dictionary) -> String:
	var parts: Array[String] = []
	var hue := color_words(handicaps)
	if hue != "":
		parts.append(hue)
	for key in SAID_ORDER:
		if on(handicaps, key):
			parts.append(String(SHORT[key]))
	var own := excluded(handicaps).size()
	if own > 0:
		parts.append("%d card%s barred" % [own, "" if own == 1 else "s"])
	return " · ".join(parts) if not parts.is_empty() else NONE_WORDS


## Every handicap chosen in full words, a line each (the tooltips, the Hall
## of Fame): none, [constant NONE_WORDS].
static func words(handicaps: Dictionary) -> String:
	var lines: Array[String] = []
	var hue := color_words(handicaps)
	if hue != "":
		lines.append("Deck colors: %s" % hue)
	for key in SAID_ORDER:
		if on(handicaps, key):
			lines.append(String(NAMES[key]))
	var own := excluded(handicaps)
	if not own.is_empty():
		var shown := own.slice(0, 12)
		lines.append("Barred by you: %s%s" % [", ".join(shown), "" if own.size() <= 12 else ", and %d more" % (own.size() - 12)])
	return "\n".join(lines) if not lines.is_empty() else NONE_WORDS
