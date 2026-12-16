extends GutTest
## THE GAUNTLET'S DOOR READS EACH DECK ONCE (smoothness campaign
## 2026-12-16, sshell-4): its roster and its options window read every
## deck file three times at each opening (70 ms); now once an opening,
## parsed again only when a file changed — and the roster, the groups and
## the names in the window are what they were.

const PROBE_DECK := "user://decks/c1216s_zshell_door.deck"


func after_each() -> void:
	if FileAccess.file_exists(PROBE_DECK):
		DirAccess.remove_absolute(PROBE_DECK)


## The roster as the door made it before: a strict load of every file.
static func _roster_as_before() -> Array[String]:
	var out: Array[String] = []
	for path in DeckStore.all_deck_paths():
		if GauntletState.opponent_deck_problem(path, DeckList.load_file(path, true)) == "":
			out.append(path)
	return out


## The deck picker's rows as the window made them before: the headings
## from each file, the names from a lenient load.
static func _rows_as_before(decks: Array[String]) -> Array[String]:
	var rows: Array[String] = [GauntletOptions.RANDOM_DECK]
	var by_group := DeckGroups.grouped(decks)
	for group in by_group:
		rows.append("-- " + String(group))
		for path in by_group[group]:
			rows.append("%s @ %s" % [GauntletOptions.deck_title(path), path])
	return rows


func _rows_of(decks: Array[String]) -> Array[String]:
	var dialog := GauntletOptions.new().window(decks, func() -> void: pass,
		func() -> void: pass, func() -> void: pass)
	add_child_autofree(dialog)
	var picker: OptionButton = null
	for child in dialog.body().get_children():
		if child is OptionButton:
			picker = child
	var rows: Array[String] = []
	for i in picker.item_count:
		if picker.is_item_separator(i):
			rows.append("-- " + picker.get_item_text(i))
		elif i == 0:
			rows.append(picker.get_item_text(i))
		else:
			rows.append("%s @ %s" % [picker.get_item_text(i), String(picker.get_item_metadata(i))])
	return rows


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_the_roster_and_the_window_read_as_before() -> void:
	var roster := GauntletScreen.default_roster()
	assert_gt(roster.size(), 100, "the shipped decks a gauntlet deals")
	assert_eq(roster, _roster_as_before(), "the same decks, in the same order")
	assert_eq(_rows_of(roster), _rows_as_before(roster), "the same headings and names")
	await get_tree().process_frame
	assert_eq(GauntletScreen.default_roster(), roster, "the next opening too")
	assert_eq(_rows_of(roster), _rows_as_before(roster))


func test_a_second_opening_parses_nothing_again() -> void:
	var roster := GauntletScreen.default_roster()
	var kept: Array = GauntletOptions.deck_facts(roster[0])
	await get_tree().process_frame
	var started := Time.get_ticks_usec()
	GauntletScreen.default_roster()
	_rows_of(roster)
	var now := (Time.get_ticks_usec() - started) / 1000.0
	assert_true(is_same(GauntletOptions.deck_facts(roster[0]), kept), "kept, not made again")
	started = Time.get_ticks_usec()
	_roster_as_before()
	_rows_as_before(roster)
	var before := (Time.get_ticks_usec() - started) / 1000.0
	gut.p("the door: %.1f ms now, %.1f ms as before" % [now, before])
	assert_lt(now * 2.0, before, "a second opening costs a fraction (%.1f against %.1f ms)" % [now, before])


func test_a_deck_changed_between_openings_is_read_again() -> void:
	var lines := PackedStringArray(["name: Door Probe"])
	for card in ["Grizzly Bears", "Forest"]:
		lines.append("20 " + card)
	_write(PROBE_DECK, "\n".join(lines) + "\n")
	await get_tree().process_frame
	var roster := GauntletScreen.default_roster()
	assert_true(roster.has(PROBE_DECK), "forty cards: dealt")
	assert_true(_rows_of(roster).has("Door Probe @ " + PROBE_DECK), "listed by its name")
	_write(PROBE_DECK, "name: Door Probe Two\n10 Forest\n")
	await get_tree().process_frame
	roster = GauntletScreen.default_roster()
	assert_false(roster.has(PROBE_DECK), "ten cards: refused, read again")
	assert_eq(String(GauntletOptions.deck_facts(PROBE_DECK)[2]), "Door Probe Two")
	assert_eq(roster, _roster_as_before())
