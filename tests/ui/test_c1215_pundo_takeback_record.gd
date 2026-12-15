extends GameTest
## A TAP TAKEN BACK IN THE GAME'S RECORD (campaign 1215, U1). The MPN
## recorder writes a tap (`tap`, `mana`, the table's state); a take-back is
## written too — the state with the land untapped and the pool as it was,
## and an `untap` line, the notation's own word — and a recorded duel with
## one in it reads back and plays in Past Games.

var archive: MpnArchive
var folder := ""
var takeback: ManaTakeback


func before_each() -> void:
	super.before_each()
	folder = "user://mpn-c1215-" + MpnArchive.new_id()
	archive = MpnArchive.new()
	takeback = ManaTakeback.new()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	archive.close()
	for path in MpnArchive.files(folder):
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(folder)


func _kinds(records: Array) -> Array:
	var out: Array = []
	for record in records:
		out.append(String(record.kind))
	return out


func _mana_of(state: Dictionary) -> int:
	var sum := 0
	var mana: Dictionary = state.players[0].mana
	for color in mana:
		sum += int(mana[color])
	return sum


func _forest_row(state: Dictionary) -> Dictionary:
	for id in state.objects:
		if String(state.objects[id].name) == "Forest":
			return state.objects[id]
	return {}


func test_a_recorded_duel_with_a_take_back_reads_back_and_plays() -> void:
	var forest := put_battlefield(0, "Forest")
	g.recalculate()
	assert_true(archive.start(g, MpnArchive.metadata(g, "test"), folder))
	assert_ok(takeback.tap(g, 0, forest, 0, g.tap_for_mana.bind(0, forest, 0)))
	assert_eq(takeback.take_back(g, 0, forest), "")
	g.concede(1)
	var parsed := MpnArchive.read(archive.path)
	assert_eq(parsed.error, "", "the record reads back: no notation outside MPN's own")
	assert_true(parsed.finished)
	var kinds := _kinds(parsed.records)
	var tap_at := kinds.find("tap")
	var mana_at := kinds.find("mana")
	var untap_at := kinds.find("untap")
	assert_gt(tap_at, -1, "control: the tap is written")
	assert_gt(mana_at, -1, "control: and its mana")
	assert_gt(untap_at, maxi(tap_at, mana_at), "the take-back is written after them, as an untap")
	assert_eq(kinds.count("untap"), 1)
	assert_false(parsed.records[untap_at].data.has("taken_back"), "in the notation's own keys")
	# Past Games folds the record: the land tapped with one mana, then
	# untapped with none.
	var viewer := PastGamesScreen.new()
	viewer.archive_directory = folder
	add_child_autofree(viewer)
	assert_true(viewer.open_record(archive.path), "Past Games opens it")
	viewer.seek(maxi(tap_at, mana_at))
	assert_true(bool(_forest_row(viewer._state).tapped), "at the tap: tapped")
	assert_eq(_mana_of(viewer._state), 1, "at the tap: one mana in the pool")
	viewer.seek(untap_at)
	assert_false(bool(_forest_row(viewer._state).tapped), "at the take-back: untapped")
	assert_eq(_mana_of(viewer._state), 0, "and the pool as it was")
	var said := PastGamesScreen.event_label(parsed.records[untap_at], viewer._state, parsed.headers)
	assert_true(said.begins_with("Forest") and said.ends_with(" untaps"),
		"Past Games says it in its own words: %s" % said)
	viewer.seek(viewer._record_count() - 1)
	assert_false(bool(_forest_row(viewer._state).tapped), "to the end of the record")
	await get_tree().process_frame
