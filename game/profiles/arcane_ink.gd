class_name ArcaneInk
extends RefCounted
## [QoL] ARCANE INK — the owner's design v0.3 of 2026-12-20: "Play duels →
## Earn ink → Discover cards → Build new decks → Play duels." Five inkwells,
## one a color; a player's duels fill them, and the ink discovers cards for
## the player's collection — a reward record, like a wall of medals, which
## never limits the decks anyone may play (the owner: "Owned cards is just a
## little bonus/like medal wall"). "A game should be happy to see you, not
## disappointed that you have a life."
##
## EARNING ([method award], from [method DuelRecordBook.count_all], once a
## player a counted duel): Magic Battle, its matches, the Gauntlet and
## hotseat (each seat from its own side) earn; LAN, the adventure, the older
## recordings — and every duel the record book never counts (Test hands,
## Try out, an AI Demo, a sub-game) — never. A win [constant WIN_INK], a
## completed loss [constant LOSS_INK], a draw [constant DRAW_INK]; a seat
## that conceded ([member MtgGame.conceded_by]) nothing, and a duel left
## unfinished nothing. The ink is split over the colors of the player's own
## deck by its cards ([method weights_of], [method split]): a gold card
## counts for each of its colors, a land for none; a deck of no color
## splits evenly over the five. THE SAME DECK AGAINST THE SAME DECK (each
## known by a digest of its sorted list, [method deck_identity]) earns in
## full [constant FULL_DUELS] times, then [constant DECLINE] of the duel
## before, never under [constant FLOOR_INK]; each full day the matchup rests
## takes one duel off its count ([method earned_for]). A DUEL THAT EARNS THE
## FLOOR ADDS NOTHING TO THE COUNT (and a count is never read past [method
## floor_step]), so a matchup left alone for a day earns more again however
## often it was played (the bug campaign of 2026-12-22, bink-2: the count
## had no ceiling, and thirty duels of a matchup earned 1 for three more
## weeks).
##
## DISCOVERY: the pool is every real card of the installed sets now
## ([method pool], [CardRegistry]: Astral and promotional cards in, never a
## card the registry does not hold, never one of [method
## CardRegistry.has_community]), each at its FIRST PRINTING's rarity
## ([method rarity_of]: [method AdventurePacks.printed_rarity], the base
## sets' by [method DeckStats.rarity_of]), each drawn as often as any other
## of its rarity — no pack's share. "Reveal a card" ([method reveal_card])
## spends [constant SINGLE_COST] of one color for a card of that color, a
## land, an artifact or a gold card holding it — never a basic land — a
## common, uncommon or rare as a booster holds them ([constant
## REVEAL_WEIGHTS]: 10, 3 and 1). "Open a booster" ([method open_booster])
## spends [constant BOOSTER_COST] in any mix for [SealedPool]'s booster
## ([constant SealedPool.BOOSTER], [method SealedPool._open]) over the same
## sheets. A card joins the collection at once, by name; one whose pack goes
## stays there ([method of]'s `missing`) and comes back with it.
##
## THE STARTER ([method grant_starter], once a player): the adventure's own
## first deck ([method StarterDeck.deal], a Magician's, the player's emblem
## its color), into the collection and saved as "<Name>'s starter" in the
## shared decks folder ([method decks_folder]), never over a deck.
##
## THE GIFTS OF TIME ([method welcome_back]): each full day since the last
## visit gives [constant GIFT_PER_DAY] ink of a color the player plays least
## (the least earned), up to [constant GIFT_DAYS_MOST] days; three days away
## bring a card of that color too. No streaks; nothing is lost; ink never
## expires.
##
## THE FILE, one a player ([method file_of]): `profiles/ink_<id>.json`
## beside profiles.json, kept whole as [PlayerProfiles] keeps its own
## ([method PlayerProfiles.save_bytes]: a `.bak` of the last good copy; a
## file that does not read is read from it and set aside as `.bad` at the
## next write, never lost silently). profiles.json is never written here
## (its `purse` stays as it is). Read once and kept until the file changes.
## The game's own thread only: an award from another thread waits for it.

## The five inkwells, in the color wheel's order.
const COLORS: Array[String] = ["W", "U", "B", "R", "G"]
const COLOR_BITS := {"W": Mtg.ManaColor.W, "U": Mtg.ManaColor.U, "B": Mtg.ManaColor.B,
	"R": Mtg.ManaColor.R, "G": Mtg.ManaColor.G}

## What a discovery costs: one color's ink for a card, any mix for a booster.
const SINGLE_COST := 15
const BOOSTER_COST := 60

## What a duel earns ([method award]).
const WIN_INK := 10
const LOSS_INK := 4
const DRAW_INK := 4
## The duels of one matchup earning in full, the share of the one before
## that each further duel earns, and the least a completed duel earns.
const FULL_DUELS := 3
const DECLINE := 0.7
const FLOOR_INK := 1
## The kinds of duel that earn ([constant DuelRecordBook.KINDS]' ids).
const EARNING_KINDS: Array[String] = ["battle", "match", "gauntlet", "hotseat"]

## A reveal's rarity, as a booster's 10 commons, 3 uncommons and 1 rare.
const REVEAL_WEIGHTS := {"common": 10, "uncommon": 3, "rare": 1}
const TIERS: Array[String] = ["common", "uncommon", "rare"]

## The gifts of time ([method welcome_back]).
const GIFT_PER_DAY := 3
const GIFT_DAYS_MOST := 3
const GIFT_CARD_DAYS := 3
## The starter's difficulty in [method StarterDeck.deal]: a Magician's
## first deck, 40 cards in two colors.
const STARTER_LEVEL := 1
const DAY := 86400
## What the wells pay for ([method affords]).
const AFFORDS_CARD := "card"
const AFFORDS_BOOSTER := "booster"

## The file ([method file_of]).
const FOLDER := "profiles"
const FORMAT := "shandalar-arcane-ink"
const FORMAT_VERSION := 1
const ABOUT := "One player's Arcane Ink (the player's id is in profiles.json). ink: the five balances, W U B R G. earned: the ink their duels earned, by color. collection: card name -> copies owned (a card whose set is not installed is kept by name). matchups: own deck identity:opponent deck identity -> [duels counted toward earning less (a duel that earns the least adds none), unix time of the last] (an identity is a digest of a deck's sorted card list, never the list). last_award: the newest counted duel's award. last_visit: the unix time the gifts of time were last counted. since: the day this file began. starter: the day the starter deck was given, empty before. fresh: the cards found since the Collection was last opened."
const READ_MOST := 8 * 1024 * 1024
## The most matchups kept (the oldest played go first), the longest card
## name and the most copies a file may say.
const MATCHUPS_MOST := 1000
const NAME_MOST := 160
const COUNT_MOST := 99999

## The words a screen may show ([method reveal_card], [method open_booster], [method of]).
const WHY_PLAYER := "Choose a player first."
const WHY_COLOR := "Choose white, blue, black, red or green ink."
const WHY_INK := "Not enough %s ink."
const WHY_MIX := "A booster takes %d ink in all."
const WHY_NO_CARDS := "There are no cards to discover."
const WHY_WRITE := "The ink could not be written."
const DAMAGED_NOTE := "The ink file could not be read. It is set aside, not lost, at the next change."

## The dice of discovery: tests seed their own; null draws a fresh one.
static var rng: RandomNumberGenerator = null
## Tests: the clock in unix seconds; -1 the system's.
static var now_unix := -1
## Test seam: how often a file was read and parsed.
static var file_reads := 0
## The files as last read or written, by path: `{doc, damaged, good,
## stamp}`. Shared: never changed in place ([method _changing]).
static var _kept := {}
## The pool ([method pool]): card names only, read again when the card
## pool changes.
static var _pool := {}
static var _pool_at := -1
static var _pool_size := -1
## The pool's cards by set ([method card_sets]), read again as the pool is.
static var _sets := {}
static var _sets_at := -1
static var _sets_size := -1


# ------------------------------------------------------------ the reads --

## A read-only snapshot of [param profile_id]'s ink: `{ink: {W, U, B, R, G},
## collection: {card name: copies}, cards (copies in all), unique, missing
## (owned names the installed pool does not hold now, sorted), since,
## damaged (the file did not read), notice (the words for it, or "")}`.
static func of(profile_id: String) -> Dictionary:
	var kept := _doc(profile_id)
	var doc: Dictionary = kept["doc"]
	var collection: Dictionary = doc["collection"]
	var cards := 0
	var missing: Array[String] = []
	for card_name in collection:
		cards += int(collection[card_name])
		if not installed(card_name): missing.append(card_name)
	missing.sort()
	return {"ink": (doc["ink"] as Dictionary).duplicate(), "collection": collection.duplicate(), "cards": cards,
		"unique": collection.size(), "missing": missing, "since": String(doc["since"]),
		"damaged": bool(kept["damaged"]), "notice": DAMAGED_NOTE if bool(kept["damaged"]) else ""}


## [param profile_id]'s cards the installed pool holds now, `{card name:
## copies}` — the Deck Builder's collection mode.
static func owned_counts(profile_id: String) -> Dictionary:
	var out := {}
	var collection: Dictionary = _doc(profile_id)["doc"]["collection"]
	for card_name in collection:
		if installed(card_name): out[card_name] = int(collection[card_name])
	return out


## The five wells of [param profile_id], `{color: ink}`, and no more: cheap
## enough for a button held down ([InkwellsWindow]'s steppers) and for the
## title ([ProfileStrip]), before the cards are in.
static func ink_of(profile_id: String) -> Dictionary:
	return (_doc(profile_id)["doc"]["ink"] as Dictionary).duplicate()


## The ink [param profile_id]'s duels earned in all, `{color: ink}`: never
## less, whatever was spent; the gifts of time are not in it.
static func earned_of(profile_id: String) -> Dictionary:
	return (_doc(profile_id)["doc"]["earned"] as Dictionary).duplicate()


## What [param profile_id]'s wells pay for now: [constant AFFORDS_BOOSTER],
## [constant AFFORDS_CARD] or "" (nothing yet, a guest, the players switched
## off).
static func affords(profile_id: String) -> String:
	if not offered(profile_id): return ""
	var ink := ink_of(profile_id)
	var whole := 0
	var deepest := 0
	for color in COLORS:
		whole += int(ink[color])
		deepest = maxi(deepest, int(ink[color]))
	if whole >= BOOSTER_COST: return AFFORDS_BOOSTER
	return AFFORDS_CARD if deepest >= SINGLE_COST else ""


## THE CARDS NEW TO THE COLLECTION since it was last opened, `{name: true}`:
## a first copy revealed, out of a booster or a gift of time; never the
## starter's. [CollectionBuilder] marks them and takes them off ([method
## seen]).
static func fresh_of(profile_id: String) -> Dictionary:
	return (_doc(profile_id)["doc"]["fresh"] as Dictionary).duplicate()


## [param names] were shown to [param profile_id] in the Collection: new no
## more. Nothing is written when none of them was.
static func seen(profile_id: String, names: Array) -> void:
	if file_of(profile_id) == "": return
	var fresh: Dictionary = _doc(profile_id)["doc"]["fresh"]
	if not names.any(func(card_name: Variant) -> bool: return fresh.has(card_name)): return
	var changing := _changing(profile_id)
	for card_name in names: (changing["doc"]["fresh"] as Dictionary).erase(card_name)
	_write(changing)


## THE WALL OF MEDALS BY SET ([CollectionSets]): `{found, whole, sets:
## [{code, found, whole}]}` — the cards of the installed pool that may be
## discovered, each counted once, in the set it was first printed in, and how
## many of them [param profile_id] has; the sets those with a card. A card
## whose pack is not installed is in neither number.
static func progress(profile_id: String) -> Dictionary:
	var table := card_sets()
	var set_of: Dictionary = table["of"]
	var have := {}
	var total := 0
	for card_name in _doc(profile_id)["doc"]["collection"]:
		if not set_of.has(card_name): continue
		total += 1
		have[set_of[card_name]] = int(have.get(set_of[card_name], 0)) + 1
	var sets: Array = []
	for code in table["sizes"]: sets.append({"code": code, "found": int(have.get(code, 0)), "whole": int(table["sizes"][code])})
	return {"found": total, "whole": set_of.size(), "sets": sets}


## The newest counted duel's award for [param profile_id] (the End of Duel
## line): `{ink: {color: n}, declined (below the full award: the matchup was
## played a lot), reason ("", "conceded" or "not counted"), at (the duel's
## time, as the record book has it)}`.
static func last_award(profile_id: String) -> Dictionary:
	var said: Dictionary = _doc(profile_id)["doc"]["last_award"]
	return {"ink": (said.get("ink", {}) as Dictionary).duplicate(), "declined": bool(said.get("declined", false)),
		"reason": String(said.get("reason", "")), "at": String(said.get("at", ""))}


## Whether [param profile_id]'s ink and collection are offered (the
## Players window's Inkwells… and Collection…, the collection's Deck
## Builder): a player of this computer, never the guest (""), and only while
## the players are switched on ([method PlayerProfiles.enabled]). Asked
## without the Deck Builder: the Players window decides its buttons with it
## (hink-2).
static func offered(profile_id: String) -> bool:
	return profile_id != "" and PlayerProfiles.enabled() and not PlayerProfiles.by_id(profile_id).is_empty()


## Whether [param card_name] is a card of the installed pool now.
static func installed(card_name: String) -> bool:
	return CardRegistry.has_card(card_name) and not CardRegistry.has_community(card_name)


# ------------------------------------------------------------- earning --

## A DUEL COUNTED FOR A PLAYER ([method DuelRecordBook.count_all]):
## [param facts] `{id, kind, result, at, cards, against, conceded}` — the
## player's id, the record book's kind and result ("won", "lost", "drawn",
## "left"), the duel's time, the player's own deck list and the opponent's,
## and whether this player conceded. Writes the ink earned and the award
## said ([method last_award]). On the game's own thread only: called from
## another, it waits for the game's.
static func award(facts: Dictionary) -> void:
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		(func() -> void: award(facts)).call_deferred()
		return
	var id := String(facts.get("id", ""))
	if PlayerProfiles.by_id(id).is_empty() or file_of(id) == "": return
	var cards := _names(facts.get("cards"))
	var against := _names(facts.get("against"))
	var result := String(facts.get("result", ""))
	var said := {"ink": {}, "declined": false, "reason": "", "at": String(facts.get("at", "")).left(32)}
	if not String(facts.get("kind", "")) in EARNING_KINDS or not result in ["won", "lost", "drawn"] \
			or cards.is_empty():
		said["reason"] = "not counted"
		# Nothing to say to a player with no ink yet: no file for it.
		if not FileAccess.file_exists(file_of(id)): return
	elif bool(facts.get("conceded", false)):
		said["reason"] = "conceded"
	var changing := _changing(id)
	var doc: Dictionary = changing["doc"]
	if String(said["reason"]) == "":
		var full := WIN_INK if result == "won" else (DRAW_INK if result == "drawn" else LOSS_INK)
		var key := "%s:%s" % [deck_identity(cards), deck_identity(against)]
		var matchups: Dictionary = doc["matchups"]
		var row: Array = matchups.get(key, [0, 0])
		var rested := maxi(0, (_now() - int(row[1])) / DAY) if int(row[1]) > 0 else 0
		# An older file's count is read no higher than the floor's step, and
		# a duel that earns the floor adds nothing to it: the count stops where
		# the awards do, so a day's rest always shows (bink-2).
		var played := maxi(0, mini(int(row[0]), floor_step()) - rested)
		var earned := earned_for(full, played)
		var ink := split(earned, weights_of(cards), doc["ink"])
		_add_ink(doc["ink"], ink)
		_add_ink(doc["earned"], ink)
		matchups.erase(key)
		matchups[key] = [played if earned <= FLOOR_INK else played + 1, _now()]
		while matchups.size() > MATCHUPS_MOST: matchups.erase(_oldest(matchups))
		said["ink"] = ink
		said["declined"] = earned < full
	doc["last_award"] = said
	_write(changing)


## What a completed duel earns of [param full] after [param played] duels
## of its matchup: in full [constant FULL_DUELS] times, then [constant
## DECLINE] of the one before, never under [constant FLOOR_INK].
static func earned_for(full: int, played: int) -> int:
	if played < FULL_DUELS: return full
	return maxi(FLOOR_INK, roundi(full * pow(DECLINE, played - FULL_DUELS + 1)))


## The duels of a matchup after which a win first earns [constant
## FLOOR_INK] (8: the ninth duel) — the most a matchup's count is read at.
## Every award past it is the floor's whatever the count, so the awards of a
## row of wins, or of losses, are the same with it; what it keeps is the way
## back, one step for each full day of rest.
static func floor_step() -> int:
	var played := FULL_DUELS
	while played < 64 and earned_for(WIN_INK, played) > FLOOR_INK: played += 1
	return played


## [param total] ink split over the colors of [param weights] (`{color:
## cards}`, [method weights_of]) by largest remainder — the remainder first
## to the larger share left over, then to the color [param held] (`{color:
## ink}`) holds least, then in the wheel's order. No weight: even over the
## five. Only the colors given ink are named.
static func split(total: int, weights: Dictionary, held: Dictionary) -> Dictionary:
	var shares := {}
	var whole := 0
	for color in COLORS:
		if int(weights.get(color, 0)) > 0:
			shares[color] = int(weights[color])
			whole += int(weights[color])
	if whole == 0:
		for color in COLORS: shares[color] = 1
		whole = COLORS.size()
	var out := {}
	var given := 0
	var rests: Array = []
	for color in shares:
		var exact: int = total * int(shares[color])
		out[color] = exact / whole
		given += exact / whole
		rests.append([exact % whole, int(held.get(color, 0)), COLORS.find(color), color])
	rests.sort_custom(func(a: Array, b: Array) -> bool:
		if a[0] != b[0]: return a[0] > b[0]
		if a[1] != b[1]: return a[1] < b[1]
		return a[2] < b[2])
	for i in total - given: out[rests[i % rests.size()][3]] += 1
	for color in out.keys():
		if int(out[color]) <= 0: out.erase(color)
	return out


## The colors of [param cards] (names), `{color: cards of it}`: a gold card
## counts for each of its colors; a land, an artifact or a name the pool
## does not hold for none.
static func weights_of(cards: Array) -> Dictionary:
	var out := {}
	for value in cards:
		var card_name := String(value)
		if not CardRegistry.has_card(card_name): continue
		var mask := CardRegistry.get_card(card_name).color_mask()
		for color in COLORS:
			if mask & int(COLOR_BITS[color]): out[color] = int(out.get(color, 0)) + 1
	return out


## A deck's identity: a digest of its sorted card list — the same cards in
## any order are the same deck; the list itself is never kept.
static func deck_identity(cards: Array) -> String:
	var names := PackedStringArray()
	for card_name in cards: names.append(String(card_name))
	names.sort()
	return "\n".join(names).sha256_text().left(16)


static func _oldest(matchups: Dictionary) -> String:
	var oldest := ""
	for key in matchups:
		if oldest == "" or int(matchups[key][1]) < int(matchups[oldest][1]): oldest = key
	return oldest


# ------------------------------------------------------------ the pool --

## THE POOL, read once a card pool ([member CardRegistry.revision]):
## `{rarity: {card name: word}, sheets: {rare, uncommon, common, land}
## (a booster's, [constant SealedPool.SLOT_ORDER]), reveal: {color: {common,
## uncommon, rare}}}` — names only, each card once, sorted.
static func pool() -> Dictionary:
	CardRegistry.ensure_loaded()
	if _pool.is_empty() or _pool_at != CardRegistry.revision or _pool_size != CardRegistry.size():
		_pool = _read_pool()
		_pool_at = CardRegistry.revision
		_pool_size = CardRegistry.size()
	return _pool


static func _read_pool() -> Dictionary:
	var community := {}
	for card_name in CardRegistry.community_names(): community[card_name] = true
	var rarity := {}
	var sheets := {"rare": [], "uncommon": [], "common": [], "land": []}
	var reveal := {}
	for color in COLORS: reveal[color] = {"common": [], "uncommon": [], "rare": []}
	for value in CardRegistry.all_names():
		var card_name := String(value)
		if not admits(card_name, community): continue
		var word := rarity_of(card_name)
		rarity[card_name] = word
		if SealedPool.LAND_NAMES.has(card_name): continue
		var tier := word if word in TIERS else "rare"
		(sheets[tier] as Array).append(card_name)
		var data := CardRegistry.get_card(card_name)
		if data.supertypes & Mtg.Supertype.BASIC: continue
		var any := data.is_land() or data.is_type(Mtg.CardType.ARTIFACT)
		var mask := data.color_mask()
		for color in COLORS:
			if any or mask & int(COLOR_BITS[color]): (reveal[color][tier] as Array).append(card_name)
	for land in SealedPool.LAND_NAMES:
		if rarity.has(land): (sheets["land"] as Array).append(land)
	return {"rarity": rarity, "sheets": sheets, "reveal": reveal}


## THE POOL'S CARDS BY SET, `{of: {card name: the set it was first printed
## in}, sizes: {set: its cards}}`, kept as the pool is ([method pool]) but
## read apart from it: the rarities, the pool's long read, are not asked for
## a count, and the Inkwells open with one ([method progress]).
static func card_sets() -> Dictionary:
	CardRegistry.ensure_loaded()
	if _sets.is_empty() or _sets_at != CardRegistry.revision or _sets_size != CardRegistry.size():
		var community := {}
		for card_name in CardRegistry.community_names(): community[card_name] = true
		var of_card := {}
		var sizes := {}
		for value in CardRegistry.all_names():
			var card_name := String(value)
			if not admits(card_name, community): continue
			var code := CardRegistry.get_card(card_name).set_code
			of_card[card_name] = code
			sizes[code] = int(sizes.get(code, 0)) + 1
		_sets = {"of": of_card, "sizes": sizes}
		_sets_at = CardRegistry.revision
		_sets_size = CardRegistry.size()
	return _sets


## Whether [param card_name] may be discovered: a card the registry holds,
## not one of [param community] (names as keys).
static func admits(card_name: String, community: Dictionary) -> bool:
	return CardRegistry.has_card(card_name) and not community.has(card_name)


## [param card_name]'s FIRST PRINTING's rarity: "common", "uncommon",
## "rare", or "special" for any other (it sits with the rares).
static func rarity_of(card_name: String) -> String:
	var word := AdventurePacks.printed_rarity(card_name).to_lower()
	if word == "": word = DeckStats.rarity_of(card_name).to_lower()
	return word if word in TIERS else "special"


## The cards a reveal of [param color] may bring, commons first.
static func reveal_list(color: String) -> Array:
	var out: Array = []
	var lists: Dictionary = pool()["reveal"].get(color, {})
	for tier in TIERS: out.append_array(lists.get(tier, []))
	return out


## Whether a reveal of [param color] may bring [param card_name]: a card of
## that color, a land, an artifact or a gold card holding it — never a
## basic land.
static func eligible(card_name: String, color: String) -> bool:
	if not COLOR_BITS.has(color) or not installed(card_name): return false
	var data := CardRegistry.get_card(card_name)
	if data.supertypes & Mtg.Supertype.BASIC: return false
	return data.is_land() or data.is_type(Mtg.CardType.ARTIFACT) or data.color_mask() & int(COLOR_BITS[color]) != 0


## One card for a reveal of [param color], thrown with [param dice]:
## `{card, rarity}`, {} when there is none. A rarity by [constant
## REVEAL_WEIGHTS] among those that have a card, then any of its cards.
## [param tiers] in place of the pool's (`{common, uncommon, rare}`).
static func draw_card(color: String, dice: RandomNumberGenerator, tiers := {}) -> Dictionary:
	var lists: Dictionary = tiers if not tiers.is_empty() else pool()["reveal"].get(color, {})
	var whole := 0
	for tier in TIERS:
		if not (lists.get(tier, []) as Array).is_empty(): whole += int(REVEAL_WEIGHTS[tier])
	if whole == 0: return {}
	var roll := dice.randi_range(0, whole - 1)
	for tier in TIERS:
		var list: Array = lists.get(tier, [])
		if list.is_empty(): continue
		roll -= int(REVEAL_WEIGHTS[tier])
		if roll < 0:
			var card_name := String(list[dice.randi_range(0, list.size() - 1)])
			return {"card": card_name, "rarity": rarity_of(card_name)}
	return {}


# ----------------------------------------------------------- discovery --

## "Reveal a card": [constant SINGLE_COST] of [param color] for a card
## ([method draw_card]) into [param profile_id]'s collection: `{ok, why,
## card, rarity, new (the first copy)}`; nothing spent when refused.
static func reveal_card(profile_id: String, color: String) -> Dictionary:
	var out := {"ok": false, "why": "", "card": "", "rarity": "", "new": false}
	if PlayerProfiles.by_id(profile_id).is_empty() or file_of(profile_id) == "":
		out["why"] = WHY_PLAYER
		return out
	if not COLOR_BITS.has(color):
		out["why"] = WHY_COLOR
		return out
	var changing := _changing(profile_id)
	var doc: Dictionary = changing["doc"]
	if int(doc["ink"][color]) < SINGLE_COST:
		out["why"] = WHY_INK % String(PlayerProfiles.EMBLEM_WORDS[color])
		return out
	var drawn := draw_card(color, _dice())
	if drawn.is_empty():
		out["why"] = WHY_NO_CARDS
		return out
	doc["ink"][color] = int(doc["ink"][color]) - SINGLE_COST
	out["new"] = _is_new(doc["collection"], String(drawn["card"]))
	_find_card(doc, String(drawn["card"]))
	if not _write(changing):
		out["why"] = WHY_WRITE
		out["new"] = false
		return out
	out["ok"] = true
	out["card"] = drawn["card"]
	out["rarity"] = drawn["rarity"]
	return out


## "Open a booster": [constant BOOSTER_COST] in [param mix] (`{color:
## ink}`, whole numbers summing to it) for a booster into [param
## profile_id]'s collection: `{ok, why, cards: [{card, rarity, new}]}` —
## the ten commons first, then the basic land, the three uncommons and the
## rare last; nothing spent when refused.
static func open_booster(profile_id: String, mix: Dictionary) -> Dictionary:
	var out := {"ok": false, "why": "", "cards": []}
	if PlayerProfiles.by_id(profile_id).is_empty() or file_of(profile_id) == "":
		out["why"] = WHY_PLAYER
		return out
	var spend := {}
	var whole := 0
	for color in mix:
		var amount: Variant = mix[color]
		if not color is String or not COLOR_BITS.has(color):
			out["why"] = WHY_COLOR
			return out
		if not (amount is int or amount is float) or float(amount) != floorf(float(amount)) or float(amount) < 0 \
				or float(amount) > BOOSTER_COST:
			out["why"] = WHY_MIX % BOOSTER_COST
			return out
		spend[color] = int(amount)
		whole += int(amount)
	if whole != BOOSTER_COST:
		out["why"] = WHY_MIX % BOOSTER_COST
		return out
	var changing := _changing(profile_id)
	var doc: Dictionary = changing["doc"]
	for color in COLORS:
		if int(doc["ink"][color]) < int(spend.get(color, 0)):
			out["why"] = WHY_INK % String(PlayerProfiles.EMBLEM_WORDS[color])
			return out
	var cards := booster(_dice())
	if cards.is_empty():
		out["why"] = WHY_NO_CARDS
		return out
	for color in spend: doc["ink"][color] = int(doc["ink"][color]) - int(spend[color])
	var opened: Array = []
	for card_name in cards:
		opened.append({"card": card_name, "rarity": rarity_of(card_name), "new": _is_new(doc["collection"], card_name)})
		_find_card(doc, card_name)
	if not _write(changing):
		out["why"] = WHY_WRITE
		return out
	out["ok"] = true
	out["cards"] = opened
	return out


## A test aid: [param ink] (`{color: n}`) into [param profile_id]'s wells,
## the file written whole as a spend writes it: `{ok, why}`; nothing written
## when refused — no player of this computer, the players switched off
## ([method offered]), a word that is not a color. An amount read as the file
## reads one ([method _count]: a negative or no number adds none); a well
## holds at most [constant COUNT_MOST].
static func grant(profile_id: String, ink: Dictionary) -> Dictionary:
	var out := {"ok": false, "why": ""}
	if not offered(profile_id) or file_of(profile_id) == "":
		out["why"] = WHY_PLAYER
		return out
	for color in ink:
		if not color is String or not COLOR_BITS.has(color):
			out["why"] = WHY_COLOR
			return out
	var changing := _changing(profile_id)
	var wells: Dictionary = changing["doc"]["ink"]
	for color in ink:
		wells[color] = mini(int(wells[color]) + mini(_count(ink[color]), COUNT_MOST), COUNT_MOST)
	if not _write(changing):
		out["why"] = WHY_WRITE
		return out
	out["ok"] = true
	return out


## A booster dealt with [param dice] off the pool's sheets by [SealedPool]
## ([constant SealedPool.BOOSTER]), in the order it is turned: commons,
## the basic land, uncommons, the rare. [] for an empty pool.
static func booster(dice: RandomNumberGenerator) -> Array[String]:
	var found := pool()
	var sheets: Dictionary = found["sheets"]
	var out: Array[String] = []
	if (sheets["common"] as Array).is_empty() and (sheets["uncommon"] as Array).is_empty() \
			and (sheets["rare"] as Array).is_empty():
		return out
	var sealed := SealedPool.new()
	sealed._open("Booster", SealedPool.BOOSTER, sheets, dice)
	var by_slot := {"common": [], "land": [], "uncommon": [], "rare": []}
	for card_name in sealed.packs[0]["cards"]:
		var slot := "land" if SealedPool.LAND_NAMES.has(card_name) else String(found["rarity"].get(card_name, "rare"))
		(by_slot[slot if by_slot.has(slot) else "rare"] as Array).append(String(card_name))
	for slot in ["common", "land", "uncommon", "rare"]:
		for card_name in by_slot[slot]: out.append(String(card_name))
	return out


# ---------------------------------------------------------- the starter --

## THE STARTER, once a player: the adventure's first deck of [param
## profile_id]'s emblem color ([method StarterDeck.deal], [constant
## STARTER_LEVEL]) into their collection, and saved as "<Name>'s starter"
## in the shared decks folder — "<Name>'s starter 2" … when that name is
## taken. `{deck_name, cards}`; empty when given before (deck_name "" when
## the deck alone could not be written).
static func grant_starter(profile_id: String) -> Dictionary:
	var none := {"deck_name": "", "cards": []}
	var player := PlayerProfiles.by_id(profile_id)
	if player.is_empty() or file_of(profile_id) == "": return none
	var changing := _changing(profile_id)
	var doc: Dictionary = changing["doc"]
	if String(doc["starter"]) != "": return none
	var color := String(PlayerProfiles.EMBLEM_WORDS.get(String(player["emblem"]), "white"))
	var dealt := StarterDeck.deal(color, STARTER_LEVEL, MsvcRandom.new(_dice().randi() & 0x7FFFFFFF))
	if dealt.is_empty(): return none
	for card_name in dealt: _add_card(doc["collection"], card_name)
	doc["starter"] = Time.get_datetime_string_from_unix_time(_now()) + "Z"
	if int(doc["last_visit"]) <= 0: doc["last_visit"] = _now()
	if not _write(changing): return none
	return {"deck_name": _save_starter(String(player["name"]), dealt), "cards": dealt}


## The shared decks folder: the player's own decks ([constant
## DeckStore.USER_DIR]); beside a players file kept elsewhere (a test's),
## a `decks` folder beside it.
static func decks_folder() -> String:
	if PlayerProfiles.file == PlayerProfiles.FILE: return DeckStore.USER_DIR
	return PlayerProfiles.file.get_base_dir().path_join("decks")


## [param cards] saved as "[param player_name]'s starter" (or the first
## free "… 2", "… 3"), never over a deck; the name, "" when not written.
static func _save_starter(player_name: String, cards: Array[String]) -> String:
	var folder := decks_folder()
	var title := "%s's starter" % player_name
	for n in range(1, 100):
		var deck_name := title if n == 1 else "%s %d" % [title, n]
		var path := folder.path_join(DeckStore.file_stem(deck_name) + DeckStore.EXTENSION)
		if DeckStore.is_shipped_name(deck_name) or FileAccess.file_exists(path) \
				or (folder == DeckStore.USER_DIR and DeckStore.exists(deck_name)):
			continue
		var deck := DeckModel.new()
		deck.deck_name = deck_name
		for card_name in cards: deck.counts[card_name] = deck.count_of(card_name) + 1
		DirAccess.make_dir_recursive_absolute(folder)
		return deck_name if Settings.write_atomically(path, deck.to_text().to_utf8_buffer()) == OK else ""
	return ""


# --------------------------------------------------- the gifts of time --

## THE GIFTS OF THE TIME AWAY, claimed once: `{days (full days since the
## last visit), ink: {color: n}, cards: [card name]}` — [constant
## GIFT_PER_DAY] a day up to [constant GIFT_DAYS_MOST] days, each day to
## the next color the player plays least, and a card of the least when
## away [constant GIFT_CARD_DAYS] days or more. Part of a day is kept for
## the next visit. The first visit starts the clock. Nothing is said that
## was not written.
static func welcome_back(profile_id: String) -> Dictionary:
	var none := {"days": 0, "ink": {}, "cards": []}
	if PlayerProfiles.by_id(profile_id).is_empty() or file_of(profile_id) == "": return none
	var changing := _changing(profile_id)
	var doc: Dictionary = changing["doc"]
	var now := _now()
	var last := int(doc["last_visit"])
	if last <= 0 or now < last:
		doc["last_visit"] = now
		_write(changing)
		return none
	var days := (now - last) / DAY
	if days < 1: return none
	var order := _least_played(doc)
	var ink := {}
	for day in mini(days, GIFT_DAYS_MOST):
		var color: String = order[day % order.size()]
		ink[color] = int(ink.get(color, 0)) + GIFT_PER_DAY
	_add_ink(doc["ink"], ink)
	var cards: Array = []
	if days >= GIFT_CARD_DAYS:
		var drawn := draw_card(order[0], _dice())
		if not drawn.is_empty():
			cards.append(String(drawn["card"]))
			_find_card(doc, String(drawn["card"]))
	doc["last_visit"] = last + days * DAY if days <= GIFT_DAYS_MOST else now
	# Gifts that could not be written are not announced: they are still
	# owed, the clock has not moved (bink-4).
	if not _write(changing): return none
	return {"days": days, "ink": ink, "cards": cards}


## The colors, the one [param doc]'s duels earned least first (then the
## one held least, then the wheel's order).
static func _least_played(doc: Dictionary) -> Array[String]:
	var order: Array[String] = COLORS.duplicate()
	order.sort_custom(func(a: String, b: String) -> bool:
		if int(doc["earned"][a]) != int(doc["earned"][b]): return int(doc["earned"][a]) < int(doc["earned"][b])
		if int(doc["ink"][a]) != int(doc["ink"][b]): return int(doc["ink"][a]) < int(doc["ink"][b])
		return COLORS.find(a) < COLORS.find(b))
	return order


# ------------------------------------------------------------- the file --

## [param profile_id]'s file, "" for no player's id.
static func file_of(profile_id: String) -> String:
	if profile_id == "" or profile_id.length() > 64 or not profile_id.is_valid_hex_number(): return ""
	return PlayerProfiles.file.get_base_dir().path_join(FOLDER).path_join("ink_%s.json" % profile_id)


## A deleted player's ink goes with them ([method PlayerProfiles.delete]):
## the file, its `.bak` and any copy of it once set aside as damaged
## (`.bad`, `.bad2` … — hink-5).
static func forget(profile_id: String) -> bool:
	var path := file_of(profile_id)
	if path == "": return false
	_kept.erase(path)
	var gone: Array[String] = [path, path + PlayerProfiles.BACKUP_TAIL]
	var folder := path.get_base_dir()
	var aside := path.get_file() + ".bad"
	if DirAccess.dir_exists_absolute(folder):
		for file_name in DirAccess.get_files_at(folder):
			if file_name == aside or (file_name.begins_with(aside) and file_name.substr(aside.length()).is_valid_int()):
				gone.append(folder.path_join(file_name))
	for each in gone:
		if FileAccess.file_exists(each) and DirAccess.remove_absolute(each) != OK: return false
	return true


## Forget what was read: the next question reads the files again.
static func read_again() -> void:
	_kept = {}


static func _now() -> int:
	return now_unix if now_unix >= 0 else int(Time.get_unix_time_from_system())


static func _dice() -> RandomNumberGenerator:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	return rng


static func _blank() -> Dictionary:
	return {"ink": _zeros(), "earned": _zeros(), "collection": {}, "matchups": {}, "last_award": {},
		"last_visit": 0, "since": "", "starter": "", "fresh": {}}


static func _zeros() -> Dictionary:
	var out := {}
	for color in COLORS: out[color] = 0
	return out


## The file as kept ([member _kept]): read when never read, or when it or
## its `.bak` changed on disk since.
static func _doc(profile_id: String) -> Dictionary:
	var path := file_of(profile_id)
	if path == "": return {"doc": _blank(), "damaged": false, "good": PackedByteArray(), "stamp": ""}
	var stamp := PlayerProfiles.stamp_of(path)
	var kept: Variant = _kept.get(path)
	if not kept is Dictionary or String(kept["stamp"]) != stamp:
		kept = _read(path)
		kept["stamp"] = stamp
		_kept[path] = kept
	return kept


## [param profile_id]'s file to change: `{path, doc (a copy of its own),
## damaged, good}`.
static func _changing(profile_id: String) -> Dictionary:
	var kept := _doc(profile_id)
	var doc: Dictionary = (kept["doc"] as Dictionary).duplicate(true)
	if String(doc["since"]) == "": doc["since"] = Time.get_datetime_string_from_unix_time(_now()) + "Z"
	return {"path": file_of(profile_id), "doc": doc, "damaged": kept["damaged"], "good": kept["good"]}


static func _write(changing: Dictionary) -> bool:
	var path := String(changing["path"])
	var doc: Dictionary = changing["doc"]
	var data := {"format": FORMAT, "version": FORMAT_VERSION, "about": ABOUT}
	data.merge(doc)
	data["fresh"] = (doc["fresh"] as Dictionary).keys()
	var bytes := JSON.stringify(data).to_utf8_buffer()
	var ok := PlayerProfiles.save_bytes(path, bytes, changing["good"], bool(changing["damaged"]), READ_MOST)
	if ok: _kept[path] = {"doc": doc, "damaged": false, "good": bytes, "stamp": PlayerProfiles.stamp_of(path)}
	else: _kept.erase(path)
	return ok


## The file at [param path], field by field: what is not of its kind is
## blank ([method PlayerProfiles.load_doc]: from its `.bak` when it did
## not read).
static func _read(path: String) -> Dictionary:
	file_reads += 1
	var read := PlayerProfiles.load_doc(path, FORMAT, FORMAT_VERSION, READ_MOST)
	var data: Dictionary = read["data"]
	var doc := _blank()
	for field in ["ink", "earned"]:
		var source: Variant = data.get(field)
		if source is Dictionary:
			for color in COLORS: doc[field][color] = _count(source.get(color))
	var collection: Variant = data.get("collection")
	if collection is Dictionary:
		for card_name in collection:
			var copies := _count(collection[card_name])
			if card_name is String and card_name != "" and (card_name as String).length() <= NAME_MOST and copies > 0:
				doc["collection"][card_name] = mini(copies, COUNT_MOST)
	var fresh: Variant = data.get("fresh")
	if fresh is Array:
		for card_name in fresh:
			if card_name is String and (doc["collection"] as Dictionary).has(card_name): doc["fresh"][card_name] = true
	var matchups: Variant = data.get("matchups")
	if matchups is Dictionary:
		for key in matchups:
			var row: Variant = matchups[key]
			if key is String and (key as String).length() <= 64 and row is Array and (row as Array).size() == 2 \
					and (doc["matchups"] as Dictionary).size() < MATCHUPS_MOST:
				doc["matchups"][key] = [_count(row[0]), _count(row[1])]
	var said: Variant = data.get("last_award")
	if said is Dictionary:
		var ink := {}
		if said.get("ink") is Dictionary:
			for color in COLORS:
				if _count(said["ink"].get(color)) > 0: ink[color] = _count(said["ink"][color])
		doc["last_award"] = {"ink": ink, "declined": said.get("declined") is bool and bool(said["declined"]),
			"reason": String(said["reason"]).left(16) if said.get("reason") is String else "",
			"at": String(said["at"]).left(32) if said.get("at") is String else ""}
	doc["last_visit"] = _count(data.get("last_visit"))
	for field in ["since", "starter"]:
		if data.get(field) is String: doc[field] = String(data[field]).left(32)
	return {"doc": doc, "damaged": read["damaged"], "good": read.get("good", PackedByteArray())}


## A whole number of the file, 0 when it is not one (or not a sane one).
static func _count(value: Variant) -> int:
	if not (value is int or value is float) or not is_finite(float(value)) or float(value) < 0 \
			or float(value) > 1e12:
		return 0
	return int(value)


static func _names(value: Variant) -> Array:
	var out: Array = []
	if value is Array or value is PackedStringArray:
		for card_name in value: out.append(String(card_name))
	return out


static func _is_new(collection: Dictionary, card_name: String) -> bool:
	return int(collection.get(card_name, 0)) == 0


## A card discovered: into [param doc]'s collection, and new to it when it is
## the first copy ([method fresh_of]).
static func _find_card(doc: Dictionary, card_name: String) -> void:
	if _is_new(doc["collection"], card_name): doc["fresh"][card_name] = true
	_add_card(doc["collection"], card_name)


static func _add_card(collection: Dictionary, card_name: String) -> void:
	collection[card_name] = mini(int(collection.get(card_name, 0)) + 1, COUNT_MOST)


static func _add_ink(into: Dictionary, ink: Dictionary) -> void:
	for color in ink: into[color] = int(into.get(color, 0)) + int(ink[color])


## Tests and the gifts: [param ink] (`{color: n}`) into [param
## profile_id]'s wells.
static func _give_ink(profile_id: String, ink: Dictionary) -> bool:
	if file_of(profile_id) == "": return false
	var changing := _changing(profile_id)
	_add_ink(changing["doc"]["ink"], ink)
	return _write(changing)


## Tests: [param cards] (names) into [param profile_id]'s collection.
static func _give_cards(profile_id: String, cards: Array) -> bool:
	if file_of(profile_id) == "": return false
	var changing := _changing(profile_id)
	for card_name in cards: _add_card(changing["doc"]["collection"], String(card_name))
	return _write(changing)
