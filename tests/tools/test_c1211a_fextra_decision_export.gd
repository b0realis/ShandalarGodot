extends GameTest
## THE DECISION RECORDS (the AI campaign of 2026-12-11, X2; ledger
## duel-051): Deck Lab `--export-decisions DIR` writes one JSON line per
## decision a computer seat made — its own view, every legal option, its
## pick, the game's outcome, the seed and the decks — one file a game,
## versioned and documented in its own header ([DecisionExport]).
##
## Pinned here: it changes no game (the engine's log is the same with it
## and without it, seed for seed); the file says what it is; the records
## hold what they promise; the view is the deciding seat's and nothing more
## (the opponent's hand and both libraries can be swapped under it without
## a byte changing, and a public change does change it); and the Lab flag
## is documented, refused when empty, counted in results.json, and leaves
## the run's numbers as they were.

const DECK_A := "res://decks/big_green.deck"
const DECK_B := "res://decks/white_knights.deck"

var _made: Array[String] = []


func after_each() -> void:
	for path in _made:
		_remove_tree(ProjectSettings.globalize_path(path))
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


func _scratch(kind: String) -> String:
	var path := "user://decisions_%s_%d_%d" % [kind, Time.get_ticks_usec(), _made.size()]
	_made.append(path)
	return path


## One seeded Wizard-against-Wizard duel, the Lab's own opening (the
## mulligan offered), with or without the records.
func _duel(seed: int, exporting: bool) -> Dictionary:
	var game := MtgGame.new()
	game.setup(DeckList.load_file(DECK_A).cards, DeckList.load_file(DECK_B).cards,
		"SeatZero", "SeatOne", 20, 20, seed)
	var ai0 := AiPlayer.new(0, AiProfile.wizard())
	var ai1 := AiPlayer.new(1, AiProfile.wizard())
	game.set_agent(0, ai0)
	game.set_agent(1, ai1)
	game.rules.set_preset(RulesOptions.DEFAULT_PRESET)
	var exporter: DecisionExport = null
	if exporting:
		exporter = DecisionExport.new(game, {"seed": seed, "pair": 0, "duel": 0,
			"decks": ["Big Green", "White Knights"], "profiles": ["wizard", "wizard"],
			"rules": RulesOptions.DEFAULT_PRESET})
	game.deal_opening_hands(7)
	for pid in 2:
		while game.may_mulligan(pid):
			var redraw: bool = game.agents[pid].choose_mulligan(game, pid)
			if exporter != null:
				exporter.note_mulligan(pid, redraw)
			if redraw:
				game.take_mulligan(pid)
			else:
				game.decline_mulligan(pid)
	game.start_duel(0)
	var finished := AiPlayer.play_out(game, ai0, ai1) if exporter == null \
		else exporter.play_out(ai0, ai1)
	return {"game": game, "finished": finished, "exporter": exporter,
		"log": "\n".join(game.log_lines).md5_text(),
		"out": {"winner": game.winner, "turns": game.turn_number, "finished": finished,
			"drawn": finished and game.is_draw}}


## The lines of a written record file, parsed.
func _lines(path: String) -> Array:
	var out: Array = []
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		var parsed: Variant = JSON.parse_string(line)
		assert_true(parsed is Dictionary, "every line is one JSON object")
		out.append(parsed)
	return out


# --------------------------------------------------- it changes nothing --

func test_a_game_plays_the_same_with_the_records_as_without() -> void:
	for seed in [7, 4242]:
		var plain := _duel(seed, false)
		var recorded := _duel(seed, true)
		assert_eq(recorded["log"], plain["log"], "seed %d: the engine's log, line for line" % seed)
		assert_eq(JSON.stringify(recorded["out"]), JSON.stringify(plain["out"]), "seed %d: the same end" % seed)
		assert_gt((recorded["exporter"] as DecisionExport).records.size(), 10, "and it recorded")
		(recorded["exporter"] as DecisionExport).detach()


func test_off_it_is_never_built() -> void:
	var source := FileAccess.get_file_as_string("res://DeckLab/simulate.gd")
	# Re-pinned 2026-12-18: the report bundle's capture (`--bundle`) took
	# its own branch before these, and the exporter stays out of it.
	assert_true(source.contains("finished = AiPlayer.play_out(game, ai0, ai1) if exporter == null"),
		"the plain loop is the plain loop")
	assert_true(source.contains("if String(_duel_opts.get(\"export_dir\", \"\")) != \"\" and not context.is_empty() \\\n\t\t\tand not capturing:\n\t\texporter = DecisionExport.new("),
		"an exporter only where a folder was given, never in a bundle's capture")


# ----------------------------------------------------------- the file --

func test_the_file_says_what_it_is_and_every_record_what_it_promised() -> void:
	var duel := _duel(4242, true)
	var exporter: DecisionExport = duel["exporter"]
	var dir := ProjectSettings.globalize_path(_scratch("file"))
	DirAccess.make_dir_recursive_absolute(dir)
	var stem := DecisionExport.file_stem({"pair": 0, "seed": 4242})
	assert_eq(stem, "pair0_seed4242")
	var bytes := exporter.finish(duel["out"], dir, stem)
	assert_gt(bytes, 0)
	var lines := _lines(dir.path_join(stem + ".jsonl"))
	assert_gt(lines.size(), 10)
	var header: Dictionary = lines[0]
	assert_eq(header.get("format"), "shandalar-decisions")
	assert_eq(int(header.get("version", 0)), 1)
	for field in ["header", "game", "v", "i", "seat", "profile", "outcome", "kind", "view", "handles", "options", "pick"]:
		assert_true((header.get("doc", {}) as Dictionary).has(field), "the header documents " + field)
	var game_row: Dictionary = header.get("game", {})
	assert_eq(int(game_row.get("seed", 0)), 4242)
	assert_eq(game_row.get("decks"), ["Big Green", "White Knights"])
	assert_eq(int(game_row.get("records", 0)), lines.size() - 1)
	var winner := int(duel["out"]["winner"])
	var kinds := {}
	var listed := 0
	var priority := 0
	var last := -1
	for k in range(1, lines.size()):
		var record: Dictionary = lines[k]
		for key in ["v", "i", "seat", "kind", "profile", "deck", "opponent_deck", "seed", "outcome", "turns", "view", "options", "pick"]:
			assert_true(record.has(key), "record %d has %s" % [k, key])
		assert_gt(int(record["i"]), last, "in the order the decisions were met")
		last = int(record["i"])
		kinds[record["kind"]] = true
		var seat := int(record["seat"])
		assert_eq(record["outcome"], "won" if seat == winner else "lost", "the end as that seat saw it")
		assert_eq(record["profile"], "wizard", "the teacher")
		assert_eq(record["deck"], ["Big Green", "White Knights"][seat])
		var view: Dictionary = record["view"]
		assert_true(view["opponent"]["hand"] is float, "the opponent's hand is a count")
		for card in view["you"]["hand"]:
			assert_true(String(card["h"]).begins_with("c"), "a record handle, not an engine id")
		assert_false((record["options"] as Array).is_empty())
		if record["kind"] == "priority":
			priority += 1
			assert_gte((record["options"] as Array).size(), 2, "a decision has two ways to go")
			if not (record["pick"] as Dictionary).has("listed"):
				listed += 1
	for kind in ["priority", "attack", "block", "mulligan"]:
		assert_true(kinds.has(kind), "a game holds %s decisions" % kind)
	gut.p("decision records: %d lines, %d bytes; priority picks listed %d of %d" % [
		lines.size() - 1, bytes, listed, priority])
	assert_gte(float(listed), 0.9 * priority, "the options hold what the computer did")


func test_a_question_is_a_record_with_its_options_and_answer() -> void:
	var exporter := DecisionExport.new(g, {"profiles": ["wizard", "magician"], "decks": ["Mine", "Theirs"]})
	var forest := give_hand(0, "Forest")
	var bolt := give_hand(0, "Lightning Bolt")
	var choice := PlayerChoice.new(PlayerChoice.Kind.CARD, 0, "Choose a card")
	choice.candidates.assign([forest, bolt])
	choice.answer = bolt
	g.record_choice(choice)
	var asked := PlayerChoice.new(PlayerChoice.Kind.YES_NO, 1, "Pay {1}?")
	asked.answer = false
	g.record_choice(asked)
	assert_eq(exporter.records.size(), 2)
	var card: Dictionary = exporter.records[0]
	assert_eq(card["kind"], "choice")
	assert_eq(card["choice"]["kind"], "card")
	assert_eq(card["profile"], "wizard")
	var names: Array = []
	for option in card["options"]:
		names.append(option["name"])
	assert_eq(names, ["Forest", "Lightning Bolt"])
	assert_eq(card["pick"]["id"], card["options"][1]["id"])
	var yes_no: Dictionary = exporter.records[1]
	assert_eq(yes_no["seat"], 1)
	assert_eq(yes_no["profile"], "magician")
	assert_eq(yes_no["deck"], "Theirs")
	assert_eq(JSON.stringify(yes_no["pick"]), JSON.stringify({"id": "no"}))
	exporter.detach()


# ---------------------------------------------------------- fair play --

## Seat 0's record of the table as JSON: its view and its options.
func _seen(exporter: DecisionExport) -> String:
	var handles := DecisionExport.Handles.new(g, 0)
	return JSON.stringify([exporter._view(0, handles), exporter._priority_options(0, handles)], "", true)


func _table() -> void:
	put_battlefield(0, "Mountain")
	put_battlefield(0, "Grizzly Bears")
	give_hand(0, "Lightning Bolt")
	give_hand(0, "Giant Growth")
	put_battlefield(1, "Island")
	put_battlefield(1, "Savannah Lions")
	give_hand(1, "Counterspell")
	give_hand(1, "Shivan Dragon")


func test_the_view_is_the_deciding_seats_and_nothing_more() -> void:
	_table()
	var exporter := DecisionExport.new(g, {})
	var before := _seen(exporter)
	# THE HIDDEN STATE SWAPPED: other cards in the opponent's hand (as
	# many), both libraries in another order.
	for card in g.players[1].hand.duplicate():
		g.players[1].hand.erase(card)
	give_hand(1, "Swords to Plowshares")
	give_hand(1, "Wrath of God")
	g.players[0].library.reverse()
	g.players[1].library.reverse()
	g.players[1].library.pop_back()
	g.players[1].library.push_front(_make_instance(1, "Black Lotus"))
	assert_eq(_seen(exporter), before, "nothing hidden reaches the record")
	# THE PUBLIC CHANGES DO: a revealed hand card, a card of its own.
	g.players[1].hand[0].revealed_in_hand = true
	var shown := _seen(exporter)
	assert_ne(shown, before, "a revealed card is in it")
	assert_string_contains(shown, "Swords to Plowshares")
	assert_false(shown.contains("Wrath of God"), "and only the revealed one")
	give_hand(0, "Llanowar Elves")
	assert_ne(_seen(exporter), shown, "its own hand is its own")
	exporter.detach()


func test_a_face_down_card_is_named_only_to_the_seat_that_may_look() -> void:
	var mine := put_battlefield(0, "Grizzly Bears")
	var theirs := put_battlefield(1, "Savannah Lions")
	mine.face_down = true
	theirs.face_down = true
	var exporter := DecisionExport.new(g, {})
	var seen := _seen(exporter)
	assert_string_contains(seen, "Grizzly Bears", "its own face-down card (CR 708.5)")
	assert_false(seen.contains("Savannah Lions"), "never the opponent's")
	exporter.detach()


func test_the_options_are_the_engines_own() -> void:
	_table()
	var exporter := DecisionExport.new(g, {})
	var handles := DecisionExport.Handles.new(g, 0)
	var labels: Array = []
	for option in exporter._priority_options(0, handles):
		labels.append(String(option.get("name", option["id"])))
	assert_has(labels, "pass")
	assert_has(labels, "Lightning Bolt", "a Mountain open and a target")
	assert_does_not_have(labels, "Giant Growth", "no green to pay for it")
	var attack := exporter._attack_options(0, handles)
	assert_eq(attack.size(), 1, "the Bears may attack")
	exporter.detach()


# ---------------------------------------------------------- the Lab flag --

func _lab():
	return autofree(load("res://DeckLab/simulate.gd").new())


const DUEL := ["--deck-a", "big_green.deck", "--deck-b", "white_knights.deck"]
const QUIET := ["--games", "2", "--seed", "11", "--procs", "1", "--jobs", "1", "--quiet", "--no-elo", "--no-svg"]


func test_the_flag_is_documented_and_refused_empty() -> void:
	var lab = _lab()
	assert_true(lab.FLAG_HINTS.has("--export-decisions"))
	assert_true(String(lab.HELP).contains("--export-decisions DIR"))
	var opts: Dictionary = lab._parse_args(PackedStringArray(DUEL + ["--export-decisions", "out/x"]))
	assert_eq(opts.get("export_decisions"), "out/x")
	opts = lab._parse_args(PackedStringArray(DUEL))
	assert_eq(opts.get("export_decisions"), "", "off unless given")
	opts = lab._parse_args(PackedStringArray(DUEL + ["--export-decisions", " "]))
	assert_true(String(opts.get("error", "")).contains("--export-decisions"))


func test_a_lab_run_writes_a_file_a_game_and_plays_the_same_games() -> void:
	var plain_out := _scratch("plain")
	var lab = _lab()
	assert_eq(lab._main(PackedStringArray(DUEL + QUIET + ["--out", plain_out])), 0)
	var out := _scratch("run")
	var dir := _scratch("records")
	var again = _lab()
	assert_eq(again._main(PackedStringArray(DUEL + QUIET + ["--out", out, "--export-decisions",
		ProjectSettings.globalize_path(dir)])), 0)
	assert_eq(FileAccess.get_file_as_string(out.path_join("matchups.csv")),
		FileAccess.get_file_as_string(plain_out.path_join("matchups.csv")), "the same games, byte for byte")
	var files := Array(DirAccess.get_files_at(ProjectSettings.globalize_path(dir))).filter(
		func(name: String) -> bool: return name.ends_with(".jsonl"))
	files.sort()
	assert_eq(files, ["pair0_seed11.jsonl", "pair0_seed12.jsonl"], "one file a game")
	var results: Variant = JSON.parse_string(FileAccess.get_file_as_string(out.path_join("results.json")))
	assert_true(results is Dictionary)
	var counted: Dictionary = (results as Dictionary).get("decisions", {})
	assert_eq(int(counted.get("files", 0)), 2, "results.json counts them")
	assert_gt(int(counted.get("bytes", 0)), 0)
	assert_eq(int(counted.get("version", 0)), DecisionExport.VERSION)
	var plain: Variant = JSON.parse_string(FileAccess.get_file_as_string(plain_out.path_join("results.json")))
	assert_false((plain as Dictionary).has("decisions"), "and a run without the flag has no such key")
	var header: Dictionary = _lines(ProjectSettings.globalize_path(dir).path_join("pair0_seed11.jsonl"))[0]
	assert_eq(header["game"]["decks"].size(), 2)
	assert_eq(header["game"]["rules"], RulesOptions.DEFAULT_PRESET)
