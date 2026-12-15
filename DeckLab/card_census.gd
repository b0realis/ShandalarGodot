extends RefCounted
## WHICH CARDS A GAME SAW AND PLAYED (`--cards`, 2026-12-15), and the
## tables a run reads from it: `cards.csv`, the report's block and the six
## per-game cells of a sweep's `games.csv`.
##
## THE LISTENER. One of these listens to one duel from the kept opening
## hands on ([signal MtgGame.event_occurred], which a search never emits):
## the hand each seat kept, every card it drew after that, and every spell
## it cast or land it played with the game turn of the first. It only
## reads, so a seeded game is the same game with or without it. A card is
## counted for the deck it came from (its owner), a spell cast by another
## hand than its owner's is not that deck's play, and tokens and copies
## are not cards.
##
## ONE DUEL'S ENTRY in a game record's `cards` list is `[won, a_names,
## a_counts, b_names, b_counts]` ([method entry]): `won` is 1 when deck A
## won the duel, 0 when deck B did and -1 when nobody did (drawn or
## stalled); the names are a seat's cards in the order it first saw them
## and the counts four numbers a name ([constant OPENING] ...). A game
## has one entry, a match (`--best-of`) one per duel. The lists are
## packed arrays where they are made and plain arrays once they have been
## through a checkpoint or a worker's slice file; everything here reads
## both.
##
## A TABLE is what the entries of many duels add up to for one deck:
## `{games, wins, cards: {name: [opening games, opening wins, seen games,
## seen wins, played games, played wins, {first turn: games}]}}`. The run
## folds each game into its tables as the game lands and drops the entry,
## so a run of any length holds tables, not games ([method fold]). Only
## decided duels are counted, as only decided games reach the Lab's win
## rates.
##
## NOT SEEN: a card that reached a hand without a draw (a tutor, a
## Regrowth) is counted only when it is played.

## Copies in the opening hand the seat kept.
const OPENING := 0
## Copies drawn after it.
const DRAWN := 1
## Times cast, or played as a land.
const PLAYED := 2
## The game turn of the first of those; 0 while it never was.
const FIRST := 3
## How many numbers a name has in a seat's counts.
const WIDTH := 4

## The file a run writes its tables to.
const CSV_FILE := "cards.csv"
## The columns `--cards` adds to a sweep's games.csv, with their comma.
const GAME_COLUMNS := ",a_opening,a_drawn,a_played,b_opening,b_drawn,b_played"
## cards.csv's header after whatever columns the caller puts first.
const CSV_COLUMNS := "deck,against,card,copies,games,winrate,opening_games,opening_winrate,seen_games,seen_winrate,seen_ci_low,seen_ci_high,unseen_games,unseen_winrate,seen_minus_unseen,played_games,played_winrate,first_turn_avg,first_turn_median"

var _game: MtgGame
var _names: Array = [[], []]
var _counts: Array = [[], []]
var _slots: Array = [{}, {}]


func _init(game: MtgGame) -> void:
	_game = game
	for pid in 2:
		for inst in game.players[pid].hand:
			_bump(inst, OPENING)
	game.event_occurred.connect(_on_event)


## The index of [param inst]'s first number in its owner's counts.
func _slot(inst: CardInstance) -> int:
	var seat := inst.owner_id
	var card_name := inst.data.card_name
	var slots: Dictionary = _slots[seat]
	if not slots.has(card_name):
		slots[card_name] = (_names[seat] as Array).size() * WIDTH
		(_names[seat] as Array).append(card_name)
		for i in WIDTH:
			(_counts[seat] as Array).append(0)
	return int(slots[card_name])


func _bump(inst: CardInstance, column: int) -> void:
	var at := _slot(inst)
	var counts: Array = _counts[inst.owner_id]
	counts[at + column] = int(counts[at + column]) + 1
	if column == PLAYED and int(counts[at + FIRST]) == 0:
		counts[at + FIRST] = _game.turn_number


func _on_event(event: GameEvent) -> void:
	match event.type:
		Mtg.EventType.CARD_DRAWN:
			var drawn: CardInstance = event.data.get("instance")
			if drawn != null and not drawn.is_token and not drawn.is_copy:
				_bump(drawn, DRAWN)
		Mtg.EventType.SPELL_CAST, Mtg.EventType.LAND_PLAYED:
			var played: CardInstance = event.data.get("instance")
			if played == null or played.is_token or played.is_copy:
				return
			if int(event.data.get("controller", -1)) != played.owner_id:
				return
			_bump(played, PLAYED)


## Stop listening. The duel's census by SEAT: `[seat 0's names, its
## counts, seat 1's names, its counts]`.
func finish() -> Array:
	if _game != null and _game.event_occurred.is_connected(_on_event):
		_game.event_occurred.disconnect(_on_event)
	_game = null
	return [PackedStringArray(_names[0]), PackedInt32Array(_counts[0]),
		PackedStringArray(_names[1]), PackedInt32Array(_counts[1])]


# ------------------------------------------------------------ the tables --

## One duel's entry for a game record: [param seats] is [method finish]'s
## answer, [param a_seat] the seat deck A sat in, [param won] 1, 0 or -1.
static func entry(won: int, seats: Array, a_seat: int) -> Array:
	var b_seat := 1 - a_seat
	return [won, seats[a_seat * 2], seats[a_seat * 2 + 1], seats[b_seat * 2], seats[b_seat * 2 + 1]]


## An empty table.
static func new_table() -> Dictionary:
	return {"games": 0, "wins": 0, "cards": {}}


static func _card_row() -> Array:
	return [0, 0, 0, 0, 0, 0, {}]


## Add one side of one duel entry to [param table]: [param side] 0 for
## deck A, 1 for deck B. An undecided duel adds nothing.
static func fold(table: Dictionary, duel: Variant, side: int) -> void:
	if not (duel is Array) or (duel as Array).size() < 5:
		return
	var won_code := int(duel[0])
	if won_code < 0:
		return
	var names: Variant = duel[1 + side * 2]
	var counts: Variant = duel[2 + side * 2]
	if not _whole(names, counts):
		return
	var won := 1 if (won_code == 1) == (side == 0) else 0
	table["games"] = int(table["games"]) + 1
	table["wins"] = int(table["wins"]) + won
	var cards: Dictionary = table["cards"]
	for i in names.size():
		var card_name := String(names[i])
		if not cards.has(card_name):
			cards[card_name] = _card_row()
		var row: Array = cards[card_name]
		var at: int = int(i) * WIDTH
		if int(counts[at + OPENING]) > 0:
			row[0] += 1
			row[1] += won
		if int(counts[at + OPENING]) + int(counts[at + DRAWN]) > 0:
			row[2] += 1
			row[3] += won
		if int(counts[at + PLAYED]) > 0:
			row[4] += 1
			row[5] += won
			var first: Dictionary = row[6]
			var turn := int(counts[at + FIRST])
			first[turn] = int(first.get(turn, 0)) + 1


## Whether [param names] and [param counts] are one seat's census: two
## lists, four numbers a name. An entry read back from a checkpoint is a
## file's word, and a torn or hand-edited one is passed over, not read
## past its end.
static func _whole(names: Variant, counts: Variant) -> bool:
	if not (names is Array or names is PackedStringArray):
		return false
	if not (counts is Array or counts is PackedInt32Array):
		return false
	return counts.size() >= names.size() * WIDTH


## A record's census made small again after a trip through JSON (a
## checkpoint line read back by a resume): the plain arrays of text and
## floats become the packed arrays they were, in place. A record without
## one, or with one that is not whole, is left as it is.
static func pack(record: Variant) -> void:
	if not (record is Dictionary) or not ((record as Dictionary).get("cards") is Array):
		return
	for duel in record["cards"]:
		if not (duel is Array) or (duel as Array).size() < 5:
			continue
		for side in 2:
			var names: Variant = duel[1 + side * 2]
			var counts: Variant = duel[2 + side * 2]
			if not _whole(names, counts):
				continue
			var packed_names := PackedStringArray()
			for card_name in names:
				packed_names.append(String(card_name))
			var packed_counts := PackedInt32Array()
			for number in counts:
				packed_counts.append(int(number))
			duel[1 + side * 2] = packed_names
			duel[2 + side * 2] = packed_counts


## Add every game of [param other] to [param into] (one deck's tables
## against several opponents, as one).
static func merge(into: Dictionary, other: Dictionary) -> void:
	into["games"] = int(into["games"]) + int(other["games"])
	into["wins"] = int(into["wins"]) + int(other["wins"])
	var cards: Dictionary = into["cards"]
	for card_name in other["cards"]:
		if not cards.has(card_name):
			cards[card_name] = _card_row()
		var row: Array = cards[card_name]
		var more: Array = other["cards"][card_name]
		for i in 6:
			row[i] += int(more[i])
		var first: Dictionary = row[6]
		for turn in more[6]:
			first[turn] = int(first.get(turn, 0)) + int(more[6][turn])


## [param table] as rows to print: the cards of [param deck_cards] in
## list order, then any other card the table names (a card that came in
## from the sideboard), by name. Each row: `card, copies, games, wins,
## opening, seen, unseen, played` (each `[games, wins]`), `first_games`,
## `first_avg` and `first_median`.
static func rows(table: Dictionary, deck_cards: Array) -> Array:
	var order: Array = []
	var copies := {}
	for card in deck_cards:
		if not copies.has(card):
			order.append(card)
		copies[card] = int(copies.get(card, 0)) + 1
	var cards: Dictionary = table["cards"]
	var extras: Array = []
	for card_name in cards:
		if not copies.has(card_name):
			extras.append(card_name)
	extras.sort()
	order.append_array(extras)
	var games := int(table["games"])
	var wins := int(table["wins"])
	var out: Array = []
	for card in order:
		var row: Array = cards.get(card, _card_row())
		var first: Dictionary = row[6]
		var turns: Array = first.keys()
		turns.sort()
		var first_games := 0
		var total := 0
		for turn in turns:
			first_games += int(first[turn])
			total += int(turn) * int(first[turn])
		out.append({"card": card, "copies": int(copies.get(card, 0)),
			"games": games, "wins": wins,
			"opening": [int(row[0]), int(row[1])], "seen": [int(row[2]), int(row[3])],
			"unseen": [games - int(row[2]), wins - int(row[3])],
			"played": [int(row[4]), int(row[5])],
			"first_games": first_games,
			"first_avg": 0.0 if first_games == 0 else float(total) / first_games,
			"first_median": _median(first, turns, first_games)})
	return out


## The median of a `{turn: games}` histogram whose keys are [param turns],
## sorted: the middle turn, or the mean of the two middle ones.
static func _median(first: Dictionary, turns: Array, count: int) -> float:
	if count == 0:
		return 0.0
	var low_at := (count - 1) / 2
	var high_at := count / 2
	var low := 0.0
	var passed := 0
	var have_low := false
	for turn in turns:
		passed += int(first[turn])
		if not have_low and passed > low_at:
			low = float(turn)
			have_low = true
		if passed > high_at:
			return (low + float(turn)) / 2.0
	return low


static func _rate(pair: Array) -> String:
	return "" if int(pair[0]) == 0 else "%.4f" % (float(pair[1]) / float(pair[0]))


## cards.csv's lines for [param table_rows] ([method rows]); [param lead]
## is the caller's own cells, already joined and ending in a comma, or "".
static func csv_lines(table_rows: Array, lead: String, deck: String, against: String) -> PackedStringArray:
	var out := PackedStringArray()
	for row in table_rows:
		var seen: Array = row.seen
		var unseen: Array = row.unseen
		var interval := SimStats.wilson_interval(int(seen[1]), int(seen[0]))
		var lift := ""
		if int(seen[0]) > 0 and int(unseen[0]) > 0:
			lift = "%+.4f" % (float(seen[1]) / float(seen[0]) - float(unseen[1]) / float(unseen[0]))
		var played_at_all := int(row.first_games) > 0
		out.append("%s%s,%s,%s,%d,%d,%s,%d,%s,%d,%s,%s,%s,%d,%s,%s,%d,%s,%s,%s" % [
			lead, csv_cell(deck), csv_cell(against), csv_cell(String(row.card)),
			int(row.copies), int(row.games), _rate([row.games, row.wins]),
			int(row.opening[0]), _rate(row.opening),
			int(seen[0]), _rate(seen),
			"" if int(seen[0]) == 0 else "%.4f" % float(interval.low),
			"" if int(seen[0]) == 0 else "%.4f" % float(interval.high),
			int(unseen[0]), _rate(unseen), lift,
			int(row.played[0]), _rate(row.played),
			"%.2f" % float(row.first_avg) if played_at_all else "",
			"%.1f" % float(row.first_median) if played_at_all else ""])
	return out


## A value as a CSV cell: quoted when it holds a comma, a quote or a line
## break.
static func csv_cell(value: String) -> String:
	if value.contains(",") or value.contains("\"") or value.contains("\n") or value.contains("\r"):
		return "\"" + value.replace("\"", "\"\"") + "\""
	return value


static func _cell(pair: Array) -> String:
	if int(pair[0]) == 0:
		return "     -        "
	return "%5.1f%% of %-4d" % [100.0 * float(pair[1]) / float(pair[0]), int(pair[0])]


## The report's block for one deck: [param unit] is what a row counts,
## `games` or `duels`.
static func reading(deck: String, against: String, table_rows: Array, unit: String) -> PackedStringArray:
	var out := PackedStringArray()
	if table_rows.is_empty() or int(table_rows[0].games) == 0:
		return out
	var games := int(table_rows[0].games)
	var wins := int(table_rows[0].wins)
	out.append("")
	out.append("the cards of %s against %s (%d decided %s, won %.1f%%): the deck's win rate in the %s where the card was"
		% [deck, against, games, unit, 100.0 * wins / float(games), unit])
	out.append("  %-26s %2s  %-14s  %-14s  %-14s  %-14s  %s" % [
		"card", "x", "in the opening", "seen at all", "never seen", "played", "first played"])
	for row in table_rows:
		out.append("  %-26s %2d  %s  %s  %s  %s  %s" % [
			String(row.card).left(26), int(row.copies),
			_cell(row.opening), _cell(row.seen), _cell(row.unseen), _cell(row.played),
			"" if int(row.first_games) == 0
				else "turn %s" % String.num(float(row.first_median), 1).trim_suffix(".0")])
	out.append("  (\"61.3%% of 80\": of the 80 %s it was true in, the deck won 61.3%%. \"in the opening\" is the hand that was kept;" % unit)
	out.append("   \"seen at all\" adds every later draw, and long %s see more cards, so read it against \"never seen\" with that in mind;" % unit)
	out.append("   \"first played\" is the median game turn. Both decks, and the interval of \"seen at all\", are in %s.)" % CSV_FILE)
	return out


# ------------------------------------------------- a sweep's games.csv --

## A card name inside a games.csv cell: the four characters the cell is
## built from (and `%` itself) as `%XX`, so a cell splits back whatever
## a card is called.
static func cell_name(card_name: String) -> String:
	return card_name.replace("%", "%25").replace("|", "%7C").replace("*", "%2A") \
		.replace("@", "%40").replace("+", "%2B")


static func _side_cell(names: Variant, counts: Variant, column: int) -> String:
	if not _whole(names, counts):
		return ""
	var order: Array = []
	for i in names.size():
		order.append([String(names[i]), i])
	order.sort_custom(func(x: Array, y: Array) -> bool: return String(x[0]) < String(y[0]))
	var parts := PackedStringArray()
	for item in order:
		var at := int(item[1]) * WIDTH
		if int(counts[at + column]) <= 0:
			continue
		if column == PLAYED:
			parts.append("%s*%d@%d" % [cell_name(item[0]), int(counts[at + PLAYED]), int(counts[at + FIRST])])
		else:
			parts.append("%s*%d" % [cell_name(item[0]), int(counts[at + column])])
	return "|".join(parts)


## The six cells of one game record's `cards` list, each with its comma
## in front ([constant GAME_COLUMNS]): `Name*copies` for a hand and the
## draws, `Name*times@first turn` for the plays, cards in name order
## joined by `|`. A match's duels are joined by `+`, in order, as its
## fingerprint's are.
static func game_cells(cards: Variant) -> String:
	var out := ""
	for side in 2:
		for column in [OPENING, DRAWN, PLAYED]:
			var duels := PackedStringArray()
			if cards is Array:
				for duel in cards:
					if duel is Array and (duel as Array).size() >= 5:
						duels.append(_side_cell(duel[1 + side * 2], duel[2 + side * 2], column))
			out += "," + csv_cell("+".join(duels))
	return out
