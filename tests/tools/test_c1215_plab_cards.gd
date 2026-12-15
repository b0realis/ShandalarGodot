extends GutTest
## THE CARD CENSUS (`--cards`, 2026-12-15): which cards each seat's games
## saw and played, and the three places a run puts it — the report's
## block, cards.csv, and six cells a game in a sweep's games.csv.
##
## Pinned here: what the listener counts (the kept hand, the later draws,
## the plays and the turn of the first; not another hand's cast of the
## card, not a copy); the tables' arithmetic, order, median and CSV
## quoting; that a run WITHOUT the switch writes what it always wrote and
## a run WITH it plays the same games; a sweep, a match, a gauntlet, a
## tournament and a matrix; that a game's census leaves its record once
## it has been added up; worker processes; and a resume.

const CardCensus := preload("res://DeckLab/card_census.gd")

const DUEL := ["--deck-a", "big_green.deck", "--deck-b", "white_knights.deck"]
const QUIET := ["--procs", "1", "--jobs", "1", "--quiet", "--no-elo", "--no-svg"]
const SWEEP := ["--deck-a", "white_knights.deck", "--deck-b", "mountain_artillery.deck",
	"--sweep", "runs_loops=on",
	"--control-deck-a", "white_knights.deck", "--control-deck-b", "mountain_artillery.deck"]
const GAME_HEADER := "pair,deck_a,deck_b,value,arm,game,seed,a_on_play,a_won,turns,stalled,drawn,fingerprint"

var _made: Array[String] = []


func after_each() -> void:
	for path in _made:
		var absolute := ProjectSettings.globalize_path(path)
		if DirAccess.dir_exists_absolute(absolute):
			_remove_tree(absolute)
	_made.clear()


static func _remove_tree(absolute: String) -> void:
	var dir := DirAccess.open(absolute)
	if dir == null:
		return
	dir.include_hidden = true
	for sub in dir.get_directories():
		_remove_tree(absolute.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(absolute)


func _lab():
	return autofree(load("res://DeckLab/simulate.gd").new())


func _scratch(kind: String) -> String:
	var path := "user://c1215_cards_%s_%d_%d" % [kind, Time.get_ticks_usec(), _made.size()]
	_made.append(path)
	return path


func _text(path: String) -> String:
	assert_true(FileAccess.file_exists(path), "expected " + path)
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


func _json(path: String) -> Dictionary:
	var parsed = JSON.parse_string(_text(path))
	assert_true(parsed is Dictionary, "a JSON object in " + path)
	return parsed if parsed is Dictionary else {}


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file, "cannot write " + path)
	if file != null:
		file.store_string(text)
		file.close()


## Run one Lab line into a scratch folder of its own; the folder.
func _run(kind: String, args: Array, exit := 0) -> String:
	var out := _scratch(kind)
	var lab = _lab()
	var code: int = lab._main(PackedStringArray(args + ["--out", out]))
	assert_eq(code, exit, "%s: %s" % [kind, str(lab.last_error)])
	return out


## results.json without the one key that is a clock.
func _results_of(out: String, file_name := "results.json") -> Dictionary:
	var results := _json(out.path_join(file_name))
	results.erase("elapsed_seconds")
	return results


## One CSV line as its cells, quotes undone.
static func _cells(line: String) -> Array:
	var out: Array = []
	var cell := ""
	var quoted := false
	var i := 0
	while i < line.length():
		var c := line[i]
		if quoted:
			if c == "\"" and i + 1 < line.length() and line[i + 1] == "\"":
				cell += "\""
				i += 1
			elif c == "\"":
				quoted = false
			else:
				cell += c
		elif c == "\"":
			quoted = true
		elif c == ",":
			out.append(cell)
			cell = ""
		else:
			cell += c
		i += 1
	out.append(cell)
	return out


## A CSV file as a list of {header: cell} rows.
func _table(path: String) -> Array:
	var lines := _text(path).split("\n", false)
	var rows: Array = []
	if lines.is_empty():
		return rows
	var header := _cells(lines[0])
	for i in range(1, lines.size()):
		var cells := _cells(lines[i])
		assert_eq(cells.size(), header.size(), "a cell per column in line %d of %s" % [i + 1, path])
		var row := {}
		for k in mini(cells.size(), header.size()):
			row[header[k]] = cells[k]
		rows.append(row)
	return rows


# ------------------------------------------------------------ the listener --

## One whole game between two starter decks, as the Lab plays it, with a
## census and the test's own count of the same events beside it.
func _played_game(game_seed: int, with_census: bool) -> Dictionary:
	var lab = _lab()
	var green := DeckList.load_file("res://decks/big_green.deck")
	var knights := DeckList.load_file("res://decks/white_knights.deck")
	var game := MtgGame.new()
	game.setup(green.cards, knights.cards, "SeatZero", "SeatOne", 20, 20, game_seed)
	var ai0: AiPlayer = lab._pilot(0, "wizard")
	var ai1: AiPlayer = lab._pilot(1, "wizard")
	game.set_agent(0, ai0)
	game.set_agent(1, ai1)
	game.deal_opening_hands(7)
	var kept: Array = [{}, {}]
	for pid in 2:
		for inst in game.players[pid].hand:
			kept[pid][inst.data.card_name] = int(kept[pid].get(inst.data.card_name, 0)) + 1
	var seen := {"draws": [0, 0], "plays": [0, 0]}
	game.event_occurred.connect(func(event: GameEvent) -> void:
		if event.type == Mtg.EventType.CARD_DRAWN:
			seen.draws[int(event.data.player)] += 1
		elif event.type == Mtg.EventType.SPELL_CAST or event.type == Mtg.EventType.LAND_PLAYED:
			seen.plays[int(event.data.controller)] += 1)
	var census = CardCensus.new(game) if with_census else null
	game.start_duel(0)
	AiPlayer.play_out(game, ai0, ai1)
	return {"game": game, "kept": kept, "seen": seen,
		"census": census.finish() if census != null else [],
		"print": "\n".join(game.log_lines).md5_text()}


func test_the_listener_counts_the_kept_hand_the_draws_and_the_plays() -> void:
	var played := _played_game(77, true)
	var census: Array = played.census
	assert_eq(census.size(), 4, "seat 0's names and counts, then seat 1's")
	for pid in 2:
		var names: PackedStringArray = census[pid * 2]
		var counts: PackedInt32Array = census[pid * 2 + 1]
		assert_eq(counts.size(), names.size() * CardCensus.WIDTH, "four numbers a name")
		var opening := 0
		var drawn := 0
		var plays := 0
		for i in names.size():
			var at := i * CardCensus.WIDTH
			assert_eq(counts[at + CardCensus.OPENING], int(played.kept[pid].get(names[i], 0)),
				"%s in seat %d's kept hand" % [names[i], pid])
			opening += counts[at + CardCensus.OPENING]
			drawn += counts[at + CardCensus.DRAWN]
			plays += counts[at + CardCensus.PLAYED]
			if counts[at + CardCensus.PLAYED] > 0:
				assert_gt(counts[at + CardCensus.FIRST], 0, "%s was played on a turn" % names[i])
			else:
				assert_eq(counts[at + CardCensus.FIRST], 0, "%s was never played" % names[i])
		assert_eq(opening, 7, "seat %d kept seven" % pid)
		assert_eq(drawn, int(played.seen.draws[pid]), "every draw after the opening, seat %d" % pid)
		assert_eq(plays, int(played.seen.plays[pid]), "every cast and land, seat %d" % pid)
		assert_gt(plays, 0, "a whole game plays something")


func test_the_listener_only_reads() -> void:
	# The same seed with and without it is the same game, line for line.
	var with := _played_game(78, true)
	var without := _played_game(78, false)
	assert_eq(with.print, without.print, "the engine's log does not know it was listened to")
	assert_eq((with.game as MtgGame).turn_number, (without.game as MtgGame).turn_number)


func test_another_hands_cast_and_a_copy_are_not_the_decks_play() -> void:
	var game := MtgGame.new()
	var deck: Array = []
	for i in 40:
		deck.append("Forest" if i < 20 else "Grizzly Bears")
	game.setup(deck, deck, "A", "B", 20, 20, 5)
	game.deal_opening_hands(7)
	var census = CardCensus.new(game)
	var card: CardInstance = game.players[0].hand[0]
	var card_name := card.data.card_name
	# Seat 1 casts seat 0's card (a stolen spell): not seat 0's play.
	census._on_event(GameEvent.new(Mtg.EventType.SPELL_CAST, {"instance": card, "controller": 1}))
	# A copy on the stack is not a card of the deck.
	card.is_copy = true
	census._on_event(GameEvent.new(Mtg.EventType.SPELL_CAST, {"instance": card, "controller": 0}))
	census._on_event(GameEvent.new(Mtg.EventType.CARD_DRAWN, {"player": 0, "instance": card}))
	card.is_copy = false
	var before: Array = census.finish()
	var names: PackedStringArray = before[0]
	var counts: PackedInt32Array = before[1]
	var at := names.find(card_name) * CardCensus.WIDTH
	assert_eq(counts[at + CardCensus.PLAYED], 0, "nothing was played by its owner")
	assert_eq(counts[at + CardCensus.DRAWN], 0, "a copy is not drawn")
	assert_false(game.event_occurred.is_connected(census._on_event), "finish stops listening")


# -------------------------------------------------------------- the tables --

## Deck A: Angel in the opening hand and played on turn 9, Plains drawn.
## Deck B: Bolt drawn and played twice, first on turn 4.
func _entry(won: int, angel_turn := 9) -> Array:
	return [won,
		PackedStringArray(["Angel", "Plains", "Hero"]), PackedInt32Array([1, 0, 1, angel_turn, 0, 2, 2, 1, 0, 0, 0, 0]),
		PackedStringArray(["Bolt"]), PackedInt32Array([0, 2, 2, 4])]


func test_a_table_counts_decided_duels_and_each_side_its_own_win() -> void:
	var a := CardCensus.new_table()
	var b := CardCensus.new_table()
	for duel in [_entry(1), _entry(1, 11), _entry(0, 13), _entry(-1)]:
		CardCensus.fold(a, duel, 0)
		CardCensus.fold(b, duel, 1)
	assert_eq(int(a.games), 3, "the undecided duel is nobody's")
	assert_eq(int(a.wins), 2)
	assert_eq(int(b.games), 3)
	assert_eq(int(b.wins), 1, "deck B won the duel deck A lost")
	var angel: Array = a.cards["Angel"]
	assert_eq(angel.slice(0, 6), [3, 2, 3, 2, 3, 2], "opening, seen and played: games and wins")
	assert_eq(angel[6], {9: 1, 11: 1, 13: 1}, "the first turns, counted")
	var hero: Array = a.cards["Hero"]
	assert_eq(hero.slice(0, 6), [0, 0, 0, 0, 0, 0], "named, never in hand: a row of noughts")
	var plains: Array = a.cards["Plains"]
	assert_eq(plains.slice(0, 6), [0, 0, 3, 2, 3, 2], "drawn later is seen, not in the opening")
	var bolt: Array = b.cards["Bolt"]
	assert_eq(bolt.slice(0, 6), [0, 0, 3, 1, 3, 1])
	# Not an entry at all: nothing happens.
	CardCensus.fold(a, null, 0)
	CardCensus.fold(a, [1], 0)
	assert_eq(int(a.games), 3)


func test_an_entry_folds_the_same_after_a_trip_through_json() -> void:
	# A checkpoint line and a worker's slice file carry it as JSON: plain
	# arrays and floats come back, and must add up to the same table.
	var direct := CardCensus.new_table()
	var carried := CardCensus.new_table()
	for duel in [_entry(1), _entry(0, 12)]:
		CardCensus.fold(direct, duel, 0)
		var back: Variant = JSON.parse_string(JSON.stringify(duel))
		assert_true(back is Array, "packed arrays are JSON arrays")
		CardCensus.fold(carried, back, 0)
	assert_eq(JSON.stringify(carried), JSON.stringify(direct))
	assert_eq(CardCensus.game_cells(JSON.parse_string(JSON.stringify([_entry(1)]))),
		CardCensus.game_cells([_entry(1)]), "and the same cells")


func test_a_torn_entry_is_passed_over_and_a_read_one_is_packed_again() -> void:
	# A checkpoint is a file: a census that is not whole adds nothing and
	# is never read past its end.
	var table := CardCensus.new_table()
	for torn in [[1, ["Angel"], [1, 0], [], []], [1, "Angel", [1, 0, 0, 0], [], []],
			[1, ["Angel"], null, [], []], [1, ["Angel", "Hero"], [1, 0, 0, 0], [], []]]:
		CardCensus.fold(table, torn, 0)
	assert_eq(int(table.games), 0, "not a seat's census: not a game of the table")
	assert_eq(CardCensus.game_cells([[1, ["Angel"], [1], ["Bolt"], [0, 1, 1, 4]]]),
		",,,,,Bolt*1,Bolt*1@4", "the side that is whole still reads")
	# What a resume reads back is plain arrays of text and floats; packed,
	# a kept game waits small, and adds up to the same table.
	var record: Dictionary = JSON.parse_string(JSON.stringify({"turns": 9, "cards": [_entry(1), _entry(0, 12)]}))
	assert_true(record.cards[0][1] is Array and record.cards[0][2][0] is float, "as JSON gives it back")
	CardCensus.pack(record)
	for duel in record.cards:
		for side in 2:
			assert_true(duel[1 + side * 2] is PackedStringArray)
			assert_true(duel[2 + side * 2] is PackedInt32Array)
	assert_eq(record.cards[0][1], PackedStringArray(["Angel", "Plains", "Hero"]))
	assert_eq(record.cards[1][2], PackedInt32Array([1, 0, 1, 12, 0, 2, 2, 1, 0, 0, 0, 0]))
	var packed := CardCensus.new_table()
	var direct := CardCensus.new_table()
	for i in 2:
		CardCensus.fold(packed, record.cards[i], 0)
		CardCensus.fold(direct, [_entry(1), _entry(0, 12)][i], 0)
	assert_eq(JSON.stringify(packed), JSON.stringify(direct))
	# Nothing to pack, or something that is not a census: left alone.
	var plain := {"turns": 3}
	CardCensus.pack(plain)
	assert_eq(plain, {"turns": 3})
	var odd := {"cards": [[1, ["Angel"], [1], "x", 5], 7]}
	CardCensus.pack(odd)
	assert_eq(odd.cards[0][2], [1], "a census that is not whole is not rewritten")
	CardCensus.pack(null)
	# And the Lab's own reader packs as it reads.
	var lab = _lab()
	var path := _scratch("checkpoint")
	assert_eq(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path)), OK)
	_write(path.path_join("checkpoint.jsonl"), JSON.stringify({"arm": -1, "pair": 0, "seed": 5,
		"record": {"a_won": true, "a_on_play": true, "turns": 9, "stalled": false, "drawn": false,
			"cards": [_entry(1)]}}) + "\n")
	var kept: Dictionary = lab.checkpoint_records(path.path_join("checkpoint.jsonl"))
	assert_true(kept["-1/0/5"].cards[0][2] is PackedInt32Array, "packed on the way in")


func test_rows_keep_the_list_order_then_the_others_by_name() -> void:
	var table := CardCensus.new_table()
	for duel in [_entry(1), _entry(1, 11), _entry(0, 13), _entry(0, 20)]:
		CardCensus.fold(table, duel, 0)
	# "Zebra" came in from a sideboard in one duel; "Apple" in another.
	CardCensus.fold(table, [1, ["Zebra", "Apple"], [1, 0, 0, 0, 0, 1, 1, 6], [], []], 0)
	var rows: Array = CardCensus.rows(table, ["Plains", "Plains", "Angel", "Plains", "Wrath"])
	var names: Array = rows.map(func(row: Dictionary) -> String: return row.card)
	assert_eq(names, ["Plains", "Angel", "Wrath", "Apple", "Hero", "Zebra"],
		"the list's order, then every other card by name")
	assert_eq(int(rows[0].copies), 3)
	assert_eq(int(rows[2].copies), 1)
	assert_eq(int(rows[3].copies), 0, "not in the list")
	var angel: Dictionary = rows[1]
	assert_eq(int(angel.games), 5)
	assert_eq(int(angel.wins), 3)
	assert_eq(angel.seen, [4, 2])
	assert_eq(angel.unseen, [1, 1], "the games and wins the card was not in")
	assert_eq(int(angel.first_games), 4)
	assert_almost_eq(float(angel.first_avg), (9 + 11 + 13 + 20) / 4.0, 0.0001)
	assert_almost_eq(float(angel.first_median), 12.0, 0.0001, "an even count: the mean of the two middle turns")
	var wrath: Dictionary = rows[2]
	assert_eq(wrath.seen, [0, 0])
	assert_eq(wrath.unseen, [5, 3], "a card of the list nobody saw still has its row")
	assert_eq(int(wrath.first_games), 0)
	# An odd count takes the middle one.
	var odd := CardCensus.new_table()
	for turn in [3, 9, 4]:
		CardCensus.fold(odd, _entry(1, turn), 0)
	assert_almost_eq(float(CardCensus.rows(odd, ["Angel"])[0].first_median), 4.0, 0.0001)


func test_merge_adds_one_table_to_another() -> void:
	var one := CardCensus.new_table()
	var two := CardCensus.new_table()
	var both := CardCensus.new_table()
	for duel in [_entry(1), _entry(0, 12)]:
		CardCensus.fold(one, duel, 0)
		CardCensus.fold(both, duel, 0)
	for duel in [_entry(1, 9), _entry(1, 30)]:
		CardCensus.fold(two, duel, 0)
		CardCensus.fold(both, duel, 0)
	var sum := CardCensus.new_table()
	CardCensus.merge(sum, one)
	CardCensus.merge(sum, two)
	assert_eq(CardCensus.rows(sum, ["Angel", "Plains"]), CardCensus.rows(both, ["Angel", "Plains"]))
	assert_eq(int(one.games), 2, "the tables added are left as they were")


func test_csv_lines_quote_a_name_and_leave_empty_what_has_no_games() -> void:
	var table := CardCensus.new_table()
	CardCensus.fold(table, [1, ["Selenia, Dark Angel"], [1, 0, 1, 7], [], []], 0)
	CardCensus.fold(table, [0, ["Selenia, Dark Angel"], [0, 1, 0, 0], [], []], 0)
	var lines: PackedStringArray = CardCensus.csv_lines(
		CardCensus.rows(table, ["Selenia, Dark Angel", "Swamp"]), "test,on,", "My \"Deck\"", "B")
	assert_eq(lines.size(), 2)
	assert_eq(CardCensus.CSV_COLUMNS.split(",").size(), 19)
	var cells := _cells(lines[0])
	assert_eq(cells.size(), 2 + 19, "the lead's two cells, then the nineteen columns")
	assert_eq(cells.slice(0, 5), ["test", "on", "My \"Deck\"", "B", "Selenia, Dark Angel"])
	assert_eq(cells.slice(5, 21), ["1", "2", "0.5000", "1", "1.0000", "2", "0.5000",
		cells[12], cells[13], "0", "", "", "1", "1.0000", "7.00", "7.0"],
		"copies, games, win rate, opening, seen with its interval, unseen (none), played, first turn")
	assert_true(float(cells[12]) < 0.5 and float(cells[13]) > 0.5, "the interval is around the rate")
	var swamp := _cells(lines[1])
	assert_eq(swamp.slice(4, 21), ["Swamp", "1", "2", "0.5000", "0", "", "0", "", "", "", "2", "0.5000",
		"", "0", "", "", ""], "never seen: no rate where there are no games, and no first turn")


func test_a_games_csv_cell_splits_back_whatever_a_card_is_called() -> void:
	assert_eq(CardCensus.cell_name("Plains"), "Plains")
	assert_eq(CardCensus.cell_name("A|B*C@D+E 100%"), "A%7CB%2AC%40D%2BE 100%25")
	var cells: String = CardCensus.game_cells([[1, ["Zed", "Abe, Jr", "Nil"], [1, 2, 0, 0, 2, 0, 3, 5, 0, 0, 0, 0],
		["X|Y"], [0, 1, 1, 8]]])
	assert_eq(cells, ",\"Abe, Jr*2|Zed*1\",Zed*2,\"Abe, Jr*3@5\",,X%7CY*1,X%7CY*1@8",
		"six cells, each after its comma: opening, drawn, played for A and for B, cards by name")
	assert_eq(_cells(GAME_HEADER + CardCensus.GAME_COLUMNS).size(), 19)
	assert_eq(CardCensus.game_cells(null), ",,,,,,", "no census: six empty cells")
	# A match: its duels in order, joined by + as its fingerprint is.
	var two: String = CardCensus.game_cells([[1, ["Plains"], [2, 0, 1, 1], [], []],
		[0, ["Plains"], [1, 1, 0, 0], [], []]])
	assert_eq(two, ",Plains*2+Plains*1,+Plains*1,Plains*1@1+,+,+,+")


func test_the_report_block_reads_as_a_table() -> void:
	var table := CardCensus.new_table()
	for duel in [_entry(1), _entry(1, 11), _entry(0, 13)]:
		CardCensus.fold(table, duel, 0)
	var block: PackedStringArray = CardCensus.reading("Knights", "Raiders",
		CardCensus.rows(table, ["Angel", "Plains"]), "games")
	assert_eq(block[0], "", "a blank line first")
	assert_eq(block[1], "the cards of Knights against Raiders (3 decided games, won 66.7%): the deck's win rate in the games where the card was")
	assert_string_contains(block[2], "in the opening")
	assert_string_contains(block[3], "Angel")
	assert_string_contains(block[3], " 66.7% of 3")
	assert_string_contains(block[3], "turn 11")
	assert_string_contains(block[4], "     -   ", "Plains was never in an opening hand")
	assert_string_contains(block[block.size() - 3], "\"61.3% of 80\": of the 80 games it was true in")
	for line in block:
		for i in line.length():
			assert_true(line.unicode_at(i) < 128, "plain ASCII, as the rest of the report: " + line)
	assert_eq(CardCensus.reading("K", "R", CardCensus.rows(CardCensus.new_table(), ["Angel"]), "games").size(), 0,
		"no decided game, no block")
	assert_string_contains(CardCensus.reading("K", "R", CardCensus.rows(table, ["Angel"]), "duels")[1],
		"3 decided duels")


# ------------------------------------------------------ the switch itself --

func test_the_switch_is_a_toggle_that_is_off_and_documented() -> void:
	var lab = _lab()
	assert_true(lab.TOGGLE_HINTS.has("--cards"))
	assert_string_contains(String(lab.HELP), "--cards")
	assert_string_contains(String(lab.HELP), "cards.csv")
	assert_false(lab._parse_args(PackedStringArray(DUEL)).cards, "off unless asked for")
	assert_true(lab._parse_args(PackedStringArray(DUEL + ["--cards"])).cards)
	assert_false(lab._duel_options(lab._parse_args(PackedStringArray(DUEL + ["--cards"]))).has("cards"),
		"the duel options keep their keys; the run adds its own when asked")


func test_the_plan_names_it_only_when_asked() -> void:
	var lab = _lab()
	assert_eq(lab._main(PackedStringArray(DUEL + QUIET + ["--games", "2", "--dry-run", "--cards"])), 0)
	assert_eq(lab.last_plan.get("cards"), true)
	lab = _lab()
	assert_eq(lab._main(PackedStringArray(DUEL + QUIET + ["--games", "2", "--dry-run"])), 0)
	assert_false(lab.last_plan.has("cards"), "a plan without the switch has the keys it had")
	lab = _lab()
	assert_eq(lab._main(PackedStringArray(SWEEP + QUIET + ["--games", "2", "--dry-run", "--cards"])), 0)
	assert_eq(lab.last_plan.get("cards"), true, "a sweep's plan too")


# ------------------------------------------------------------ a plain run --

func test_off_is_the_run_it_was_and_on_plays_the_same_games() -> void:
	var line := DUEL + QUIET + ["--games", "4", "--seed", "21"]
	var off := _run("off", line)
	var on := _run("on", line + ["--cards"])
	assert_false(FileAccess.file_exists(off.path_join("cards.csv")), "off: no file")
	assert_false(_text(off.path_join("report.txt")).contains("the cards of"), "off: no block")
	assert_false(Array(_json(off.path_join("run.json")).files).has("cards.csv"))
	assert_eq(_text(on.path_join("matchups.csv")), _text(off.path_join("matchups.csv")),
		"the same games: matchups.csv byte for byte")
	assert_eq(_results_of(on), _results_of(off), "results.json has the keys and values it had")
	assert_true(Array(_json(on.path_join("run.json")).files).has("cards.csv"), "run.json names the file")
	var report := _text(on.path_join("report.txt"))
	assert_string_contains(report, "the cards of Big Green against White Knights (")
	assert_string_contains(report, "decided games, won ")
	# cards.csv: both decks, deck A first, a row per card of each list.
	assert_true(_text(on.path_join("cards.csv")).begins_with(CardCensus.CSV_COLUMNS + "\n"))
	var rows := _table(on.path_join("cards.csv"))
	var green := DeckList.load_file("res://decks/big_green.deck")
	var knights := DeckList.load_file("res://decks/white_knights.deck")
	var distinct := {}
	for card in green.cards:
		distinct[card] = true
	var green_rows := rows.filter(func(row: Dictionary) -> bool: return row.deck == "Big Green")
	var knight_rows := rows.filter(func(row: Dictionary) -> bool: return row.deck == "White Knights")
	assert_eq(green_rows.size(), distinct.size(), "a row per card of Big Green's list")
	assert_eq(green_rows.size() + knight_rows.size(), rows.size(), "and nobody else's")
	assert_eq(String(rows[0].deck), "Big Green", "deck A first")
	assert_eq(String(rows[0].card), green.cards[0], "in the list's order")
	assert_eq(String(rows[0].against), "White Knights")
	var matchup: Dictionary = _json(on.path_join("results.json")).matchups[0]
	var decided := int(matchup.a_wins) + int(matchup.b_wins)
	for row in rows:
		assert_eq(int(row.games), decided, "every row counts the decided games")
		assert_eq(int(row.seen_games) + int(row.unseen_games), decided, row.card)
		assert_true(int(row.opening_games) <= int(row.seen_games), row.card)
		assert_true(int(row.played_games) <= decided, row.card)
		assert_eq(int(row.copies), (green if row.deck == "Big Green" else knights).cards.count(row.card))
	if decided > 0:
		assert_almost_eq(float(green_rows[0].winrate), float(matchup.a_wins) / decided, 0.0001)
		assert_almost_eq(float(knight_rows[0].winrate), float(matchup.b_wins) / decided, 0.0001)
	var forests := green_rows.filter(func(row: Dictionary) -> bool: return row.card == "Forest")
	assert_eq(forests.size(), 1)
	assert_gt(int(forests[0].played_games), 0, "a Forest was played in some game")
	assert_true(float(forests[0].first_turn_median) >= 1.0)


func test_the_tables_do_not_depend_on_the_order_games_land_in() -> void:
	var line := DUEL + ["--quiet", "--no-elo", "--no-svg", "--games", "6", "--seed", "33", "--cards", "--procs", "1"]
	var one := _run("jobs1", line + ["--jobs", "1"])
	var three := _run("jobs3", line + ["--jobs", "3"])
	var again := _run("jobs3b", line + ["--jobs", "3"])
	assert_eq(_text(three.path_join("cards.csv")), _text(one.path_join("cards.csv")),
		"three threads land their games in any order; the file is the same")
	assert_eq(_text(again.path_join("cards.csv")), _text(one.path_join("cards.csv")), "and the same again")
	assert_eq(_text(three.path_join("matchups.csv")), _text(one.path_join("matchups.csv")))


func test_a_games_census_leaves_its_record_once_it_is_added_up() -> void:
	var out := _scratch("landed")
	var lab = _lab()
	assert_eq(lab._main(PackedStringArray(DUEL + QUIET + ["--games", "3", "--seed", "21", "--cards", "--out", out])), 0)
	assert_eq(lab._results.size(), 3)
	for record in lab._results:
		assert_false(record.has("cards"), "a plain run keeps tables, not games")
		assert_false(record.has("card_cells"), "and no cells: there is no games.csv")
	assert_eq(lab._cards_book.size(), 2, "one table a deck of the one pair")
	assert_true(lab._cards_book.has("-1/0/0") and lab._cards_book.has("-1/0/1"), str(lab._cards_book.keys()))
	# Off, nothing is counted at all.
	var plain = _lab()
	assert_eq(plain._main(PackedStringArray(DUEL + QUIET + ["--games", "1", "--seed", "21", "--out", _scratch("plain")])), 0)
	assert_eq(plain._cards_book.size(), 0)
	assert_false(plain._duel_opts.has("cards"))


# ---------------------------------------------------------------- a sweep --

func test_a_sweep_gains_six_cells_a_game_and_a_table_an_arm() -> void:
	var line := SWEEP + QUIET + ["--games", "2", "--seed", "21"]
	var off := _run("sweep_off", line)
	var on := _run("sweep_on", line + ["--cards"])
	var off_lines := _text(off.path_join("games.csv")).split("\n", false)
	var on_lines := _text(on.path_join("games.csv")).split("\n", false)
	assert_eq(off_lines[0], GAME_HEADER, "off: the thirteen columns it had")
	assert_eq(on_lines[0], GAME_HEADER + ",a_opening,a_drawn,a_played,b_opening,b_drawn,b_played")
	assert_eq(on_lines.size(), off_lines.size())
	assert_eq(on_lines.size(), 1 + 2 * 2 * 2, "two arms, two pairs, two games")
	for i in range(1, on_lines.size()):
		assert_true(on_lines[i].begins_with(off_lines[i] + ","),
			"the thirteen cells are the ones it had, the six come after: line %d" % (i + 1))
		var cells := _cells(on_lines[i])
		assert_eq(cells.size(), 19)
		var kept := 0
		for part in String(cells[13]).split("|", false):
			kept += int(part.get_slice("*", 1))
		assert_eq(kept, 7, "deck A kept seven cards: " + String(cells[13]))
		assert_string_contains(String(cells[15]), "@", "what it played, with the turn")
	assert_eq(_text(on.path_join("sweep.csv")), _text(off.path_join("sweep.csv")), "the same sweep")
	assert_eq(_results_of(on, "sweep.json"), _results_of(off, "sweep.json"))
	assert_false(FileAccess.file_exists(off.path_join("cards.csv")))
	assert_false(_text(off.path_join("report.txt")).contains("--cards"))
	assert_string_contains(_text(on.path_join("report.txt")),
		"the cards (--cards): cards.csv holds each arm's table for both decks of every pair; games.csv holds each game's six cells.")
	assert_true(_text(on.path_join("cards.csv")).begins_with("pair,value,arm," + CardCensus.CSV_COLUMNS + "\n"))
	var rows := _table(on.path_join("cards.csv"))
	var groups := {}
	for row in rows:
		groups["%s/%s/%s/%s" % [row.pair, row.value, row.arm, row.deck]] = true
	assert_eq(groups.size(), 2 * 2 * 2, "test and control, null and candidate, both decks: " + str(groups.keys()))
	assert_true(groups.has("test/off/null/White Knights"), str(groups.keys()))
	assert_true(groups.has("control/on/candidate/Mountain Artillery"), str(groups.keys()))
	assert_true(Array(_json(on.path_join("run.json")).files).has("cards.csv"))


func test_a_sweeps_records_keep_their_cells_as_bytes() -> void:
	var out := _scratch("sweep_cells")
	var lab = _lab()
	assert_eq(lab._main(PackedStringArray(SWEEP + QUIET + ["--games", "1", "--seed", "21", "--cards", "--out", out])), 0)
	for record in lab._results:
		assert_false(record.has("cards"))
		assert_true(record.get("card_cells") is PackedByteArray, "the six cells, as UTF-8")


# ------------------------------------------------- a match and its duels --

func test_a_match_counts_its_duels() -> void:
	var line := DUEL + QUIET + ["--best-of", "3", "--sideboard", "on", "--games", "2", "--seed", "21"]
	var off := _run("match_off", line)
	var on := _run("match_on", line + ["--cards"])
	assert_eq(_text(on.path_join("matchups.csv")), _text(off.path_join("matchups.csv")), "the same matches")
	assert_eq(_results_of(on), _results_of(off))
	var rows := _table(on.path_join("cards.csv"))
	assert_gt(rows.size(), 0)
	var duels := int(rows[0].games)
	assert_true(duels >= 4 and duels <= 6, "two best-of-three matches are four to six duels, not two: %d" % duels)
	for row in rows:
		assert_eq(int(row.games), duels, "every row counts the duels")
	assert_string_contains(_text(on.path_join("report.txt")), "(%d decided duels, won " % duels)
	assert_string_contains(_text(on.path_join("report.txt")), "of the 80 duels it was true in")


func test_a_match_in_a_sweep_joins_its_duels_cells() -> void:
	var out := _run("match_sweep", SWEEP + QUIET + ["--best-of", "3", "--games", "1", "--seed", "21", "--cards"])
	var lines := _text(out.path_join("games.csv")).split("\n", false)
	for i in range(1, lines.size()):
		var cells := _cells(lines[i])
		assert_eq(cells.size(), 19)
		var duels := String(cells[12]).split("+").size()
		assert_true(duels >= 2, "a match's fingerprint is its duels'")
		for k in range(13, 19):
			assert_eq(String(cells[k]).split("+").size(), duels, "and so is each of its six cells: " + String(cells[k]))


# ------------------------------------ a gauntlet, a tournament, a matrix --

func test_a_gauntlet_adds_the_deck_over_all_its_opponents() -> void:
	var out := _run("gauntlet", ["--deck-a", "big_green.deck", "--gauntlet",
		"white_knights.deck,mountain_artillery.deck", "--games", "2", "--seed", "21", "--cards"] + QUIET)
	var rows := _table(out.path_join("cards.csv"))
	assert_eq(String(rows[0].deck), "Big Green")
	assert_eq(String(rows[0].against), "all 2 opponents", "the deck under test over the whole gauntlet, first")
	var per := {}
	for row in rows:
		per["%s|%s" % [row.deck, row.against]] = int(row.games)
	assert_eq(per.size(), 5, str(per.keys()))
	assert_eq(per["Big Green|all 2 opponents"],
		per["Big Green|White Knights"] + per["Big Green|Mountain Artillery"], "the sum of its matchups")
	assert_true(per.has("White Knights|Big Green") and per.has("Mountain Artillery|Big Green"))
	assert_string_contains(_text(out.path_join("report.txt")), "the cards of Big Green against all 2 opponents (")


func test_a_tournament_writes_one_table_a_deck() -> void:
	var line := ["--field", "big_green.deck,blue_skies.deck", "--gauntlet",
		"white_knights.deck,mountain_artillery.deck", "--games", "2", "--seed", "21"] + QUIET
	var off := _run("tour_off", line)
	var out := _scratch("tour_on")
	var lab = _lab()
	assert_eq(lab._main(PackedStringArray(line + ["--cards", "--out", out])), 0, str(lab.last_error))
	assert_eq(_text(out.path_join("matchups.csv")), _text(off.path_join("matchups.csv")))
	assert_eq(_text(out.path_join("standings.csv")), _text(off.path_join("standings.csv")))
	assert_eq(_results_of(out), _results_of(off))
	assert_eq(lab._cards_book.size(), 4, "a table a DECK, not a pair: " + str(lab._cards_book.keys()))
	var rows := _table(out.path_join("cards.csv"))
	var per := {}
	for row in rows:
		per["%s|%s" % [row.deck, row.against]] = int(row.games)
	assert_eq(per.size(), 4, str(per.keys()))
	for deck in ["Big Green", "Blue Skies"]:
		assert_true(per.has(deck + "|the gauntlet"), str(per.keys()))
	for deck in ["White Knights", "Mountain Artillery"]:
		assert_true(per.has(deck + "|the field"), str(per.keys()))
	var standings := _table(out.path_join("standings.csv"))
	for row in standings:
		assert_eq(per["%s|the gauntlet" % row.deck], int(row.wins) + int(row.losses),
			"%s: its decided games over the whole gauntlet" % row.deck)
	assert_string_contains(_text(out.path_join("report.txt")),
		"the cards of %s against the gauntlet (" % standings[0].deck, "the block is the best deck's")
	assert_true(Array(_json(out.path_join("run.json")).files).has("cards.csv"))


func test_a_matrix_names_the_file_and_the_field_has_no_list() -> void:
	var out := _run("matrix", ["--matrix", "big_green.deck,white_knights.deck,mountain_artillery.deck",
		"--games", "1", "--seed", "21", "--cards"] + QUIET)
	assert_string_contains(_text(out.path_join("report.txt")),
		"the cards (--cards): cards.csv holds the table of every deck.")
	var per := {}
	for row in _table(out.path_join("cards.csv")):
		per["%s|%s" % [row.deck, row.against]] = true
	assert_eq(per.size(), 6, "three pairs, both decks of each: " + str(per.keys()))
	# `random` is a different deck every game: it has no list and no table.
	var field := _run("random", ["--deck-a", "big_green.deck", "--deck-b", "random", "--deck-pool",
		"white_knights.deck,mountain_artillery.deck", "--games", "2", "--seed", "21", "--cards"] + QUIET)
	var decks := {}
	for row in _table(field.path_join("cards.csv")):
		decks[row.deck] = true
	assert_eq(decks.keys(), ["Big Green"], "only the deck that has a list")


# --------------------------------------------------- worker processes --

func test_a_worker_sends_its_census_home_and_the_parent_adds_it_up() -> void:
	# The worker's own path, in this process: its records go home whole.
	var dir := _scratch("slice")
	assert_eq(DirAccess.make_dir_recursive_absolute(dir), OK)
	var absolute := ProjectSettings.globalize_path(dir)
	var parent = _lab()
	var deck := DeckList.load_file("res://decks/mountain_artillery.deck")
	parent._duel_opts = {"best_of": 0, "sideboard": false, "mulligan": true, "cards": true}
	for i in 2:
		parent._tasks.append({"pair": 0, "seed": 4242 + i, "a_on_play": i % 2 == 0,
			"deck_a": deck.cards, "deck_b": deck.cards, "sb_a": deck.sideboard, "sb_b": deck.sideboard,
			"profile_a": "wizard", "profile_b": "wizard"})
	parent._results.resize(2)
	var slice := {"lo": 0, "hi": 2, "in": absolute.path_join("slice_0.json"),
		"out": absolute.path_join("done_0.json"), "landed": false}
	assert_true(parent._write(String(slice["in"]), JSON.stringify(parent._worker_payload(0, 2))))
	var child = _lab()
	assert_eq(child._run_worker(String(slice["in"]), String(slice["out"])), 0)
	assert_eq(child._cards_book.size(), 0, "a worker adds nothing up")
	var sent: Variant = parent.slice_records(String(slice["out"]))
	assert_true(sent is Array and (sent as Array).size() == 2)
	for record in sent:
		assert_true(record.get("cards") is Array, "the census rides the slice file")
		assert_eq((record.cards as Array).size(), 1, "one duel")
		assert_eq((record.cards[0] as Array).size(), 5)
	# The parent, with the switch on: checkpointed whole, then added up.
	parent._cards_on = true
	parent._out_absolute = absolute
	parent._checkpoint_open()
	assert_true(parent._take_slice(slice))
	parent._checkpoint_close()
	for record in parent._results:
		assert_false(record.has("cards"), "landed: the entries are off the record")
	var kept: Dictionary = parent.checkpoint_records(absolute.path_join(parent.CHECKPOINT))
	assert_eq(kept.size(), 2)
	for key in kept:
		assert_true(kept[key].get("cards") is Array, "the checkpoint has the record whole, for a resume")
	var decided := 0
	for record in parent._results:
		if not record.stalled and not record.get("drawn", false):
			decided += 1
	assert_eq(int(parent._cards_table("-1/0/0").games), decided)
	assert_eq(int(parent._cards_table("-1/0/1").games), decided)


func test_two_real_worker_processes_write_the_same_files() -> void:
	# Starts two Godot children for two games each.
	var line := DUEL + ["--quiet", "--no-elo", "--no-svg", "--jobs", "1", "--games", "4", "--seed", "21", "--cards"]
	var alone := _run("procs1", line + ["--procs", "1"])
	var fanned := _run("procs2", line + ["--procs", "2"])
	assert_eq(_text(fanned.path_join("matchups.csv")), _text(alone.path_join("matchups.csv")))
	assert_eq(_text(fanned.path_join("cards.csv")), _text(alone.path_join("cards.csv")),
		"the same tables from two processes as from one")
	var sweep := SWEEP + ["--quiet", "--no-elo", "--no-svg", "--jobs", "1", "--games", "1", "--seed", "21", "--cards"]
	var sweep_alone := _run("sweep_procs1", sweep + ["--procs", "1"])
	var sweep_fanned := _run("sweep_procs2", sweep + ["--procs", "2"])
	assert_eq(_text(sweep_fanned.path_join("games.csv")), _text(sweep_alone.path_join("games.csv")),
		"and the same six cells a game")
	assert_eq(_text(sweep_fanned.path_join("cards.csv")), _text(sweep_alone.path_join("cards.csv")))


# ---------------------------------------------------------------- a resume --

## The record of game [param index] of the DUEL line at seed 21, as the
## run itself makes it (census and all).
func _record_of(index: int) -> Dictionary:
	var lab = _lab()
	var opts: Dictionary = lab._parse_args(PackedStringArray(DUEL + QUIET + ["--games", "4", "--seed", "21", "--cards"]))
	lab._duel_opts = lab._duel_options(opts)
	lab._duel_opts["cards"] = true
	var green := DeckList.load_file("res://decks/big_green.deck")
	var knights := DeckList.load_file("res://decks/white_knights.deck")
	return lab._play_task({"pair": 0, "seed": 21 + index, "a_on_play": index % 2 == 0,
		"deck_a": green.cards, "deck_b": knights.cards, "sb_a": green.sideboard, "sb_b": knights.sideboard,
		"dealt": "", "profile_a": "wizard", "profile_b": "wizard",
		"name_a": green.deck_name, "name_b": knights.deck_name})


## Dress the finished run in [param out] as one killed after its first two
## games, whose records are [param kept].
func _interrupt(out: String, kept: Array) -> void:
	var run := _json(out.path_join("run.json"))
	run["exit"] = null
	run["files"] = []
	run["elapsed_seconds"] = null
	run["next"] = null
	run.erase("resumed")
	_write(out.path_join("run.json"), JSON.stringify(run, "  ") + "\n")
	var lines := ""
	for i in kept.size():
		lines += JSON.stringify({"arm": -1, "pair": 0, "seed": 21 + i, "record": kept[i]}) + "\n"
	_write(out.path_join("checkpoint.jsonl"), lines)
	for file_name in ["results.json", "report.txt", "matchups.csv", "cards.csv"]:
		if FileAccess.file_exists(out.path_join(file_name)):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(out.path_join(file_name)))


func test_a_resume_adds_up_the_games_it_kept() -> void:
	var out := _run("resume", DUEL + QUIET + ["--games", "4", "--seed", "21", "--cards"])
	var whole_cards := _text(out.path_join("cards.csv"))
	var whole_matchups := _text(out.path_join("matchups.csv"))
	var kept: Array = [_record_of(0), _record_of(1)]
	assert_true(kept[0].get("cards") is Array, "a record carries its census until it lands")
	_interrupt(out, kept)
	var again = _lab()
	assert_eq(again._main(PackedStringArray(["--resume", out])), 0, str(again.last_error))
	assert_eq(again._resumed, {"reused": 2, "played": 2})
	assert_eq(_text(out.path_join("matchups.csv")), whole_matchups)
	assert_eq(_text(out.path_join("cards.csv")), whole_cards,
		"two games from the checkpoint, two played: the tables of the unbroken run")
	assert_true(Array(_json(out.path_join("run.json")).argv).has("--cards"), "the line is the run's own")
	# The kept games' census is what is added up — not a replay of them.
	var marked: Array = [_record_of(0), _record_of(1)]
	var entry: Array = marked[0].cards[0]
	entry[1] = Array(entry[1]) + ["Marked Card"]
	entry[2] = Array(entry[2]) + [1, 0, 0, 0]
	_interrupt(out, marked)
	var third = _lab()
	assert_eq(third._main(PackedStringArray(["--resume", out])), 0, str(third.last_error))
	var named := _table(out.path_join("cards.csv")).filter(
		func(row: Dictionary) -> bool: return row.card == "Marked Card")
	assert_eq(named.size(), 1, "the checkpoint's own entry reached the table")
	if named.size() == 1:
		assert_eq(String(named[0].deck), "Big Green")
		assert_eq(int(named[0].copies), 0)
		assert_eq(int(named[0].opening_games), 0 if bool(marked[0].stalled) or bool(marked[0].drawn) else 1)
