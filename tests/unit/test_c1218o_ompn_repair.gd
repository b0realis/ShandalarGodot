extends GameTest
## A RECORDING CUT OFF BY A CRASH, REPAIRED (campaign 2026-12-18,
## builder-067; the owner: "do: … a repair tool for a recording cut off by
## a crash"). [MpnArchive] writes a recording a line at a time and flushes
## each one whole; a crash in the middle of a line leaves it unfinished at
## the end of the file (or, after a lost power, a run of NUL bytes where
## the file system had given the file room). [method MpnValidator.repair]
## keeps every whole line before the cut, drops the rest and marks the end
## with a comment and `close {"reason":"recording-cut-off"}` — never a
## result. Here a real recording — the game's own recorder, a real duel —
## is cut at EVERY byte of its last two lines, and every cut is repaired
## to a record the reader and the validator both accept, holding exactly
## the whole events before the cut.

const FOLDER := "user://c1218o_ompn_repair"
const Rules := preload("res://tests/unit/test_c1218o_ompn_validator.gd")


func before_each() -> void:
	super.before_each()
	_clear()
	DirAccess.make_dir_recursive_absolute(FOLDER)


func after_each() -> void:
	_clear()


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	for name in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(name))
	DirAccess.remove_absolute(FOLDER)


## A real recording of a short duel, written by [MpnArchive] as a player's
## is, still open (no result: the game goes on) — its bytes on disk.
func _recording() -> PackedByteArray:
	var archive := MpnArchive.new()
	var headers := MpnArchive.metadata(g, "local", "", 1, ["Zoë", "Ríkharðr → Bob"])
	assert_true(archive.start(g, headers, FOLDER))
	advance_to_step(Mtg.Step.MAIN1)
	var bear := put_battlefield(1, "Grizzly Bears")
	var bolt := give_hand(0, "Lightning Bolt")
	add_mana(0, Mtg.ManaColor.R)
	archive.recorder.observe()
	assert_ok(g.cast_spell(0, bolt, [TargetRef.card(bear)]))
	resolve_stack()
	archive.recorder.observe()
	# A comment of the writer's own, in letters of more than one byte, last.
	archive._record("comment", {"text": "Zoë → Ríkharðr: “Lightning Bolt”"})
	var bytes := FileAccess.get_file_as_bytes(archive.path)
	archive.close()
	return bytes


## Byte offsets just past each line feed of [param bytes].
func _ends(bytes: PackedByteArray) -> Array[int]:
	var out: Array[int] = []
	var at := bytes.find(10)
	while at >= 0:
		out.append(at + 1)
		at = bytes.find(10, at + 1)
	return out


## Cut [param bytes] at every byte of their last [param lines] lines and
## repair each cut (by the validator when [param strict], else by the
## game's reader): every cut inside a line is repaired to the whole lines
## before it and the two marks; a cut right after a line feed, or right
## before one (a last line whole but for its line feed, which a reader
## takes: spec §2), is a whole record, with nothing to repair. [param step] > 1 cuts at every
## step-th byte only.
func _cut_everywhere(bytes: PackedByteArray, lines: int, strict: bool, step := 1) -> int:
	var ends := _ends(bytes)
	assert_eq(ends[-1], bytes.size(), "a recording ends with a line feed")
	var first := ends[ends.size() - lines - 1]
	var repaired := 0
	var events_before := {}
	var at := first
	while at < bytes.size():
		var cut := bytes.slice(0, at)
		var kept := cut.duplicate()
		var fixed := MpnValidator.repair(cut, strict, true)
		assert_eq(cut, kept, "the cut bytes are not changed")
		var whole := 0
		for end in ends:
			if end <= at:
				whole = end
		if whole == at or ends.has(at + 1):
			assert_string_contains(String(fixed.error), "nothing to repair", "a cut at a line's end is a whole record")
		else:
			repaired += 1
			if String(fixed.error) != "" or not bool(fixed.cut):
				assert_eq(String(fixed.error), "", "cut at byte %d of %d" % [at, bytes.size()])
				return repaired
			var out: PackedByteArray = fixed.bytes
			assert_eq(out.slice(0, whole), bytes.slice(0, whole), "the whole lines kept byte for byte")
			var tail := out.slice(whole).get_string_from_utf8()
			if not events_before.has(whole):
				events_before[whole] = (MpnCodec.parse_bytes(bytes.slice(0, whole)).records as Array).size()
			var events: int = events_before[whole]
			assert_eq(tail, MpnCodec.record_text(events + 1, "comment", {"text": MpnValidator.CUT_WORDS})
				+ MpnCodec.record_text(events + 2, "close", {"reason": "recording-cut-off"}), "the two marks at byte %d" % at)
			assert_eq(int(fixed.dropped_bytes), at - whole)
			assert_eq(int(fixed.dropped_lines), 1)
			var read := MpnCodec.parse_bytes(out)
			assert_eq(String(read.error), "", "the game reads the repaired record")
			assert_false(read.finished, "no result is made up")
			var strictly := MpnValidator.validate_bytes(out)
			assert_true(strictly.ok, MpnValidator.describe(strictly))
		at += step
	return repaired


## How many lines [param bytes] end with, from its last `state` line on.
func _lines_from_last_state(bytes: PackedByteArray) -> int:
	var lines := bytes.get_string_from_utf8().split("\n", false)
	var count := 0
	for i in range(lines.size() - 1, -1, -1):
		count += 1
		if lines[i].contains(" state "):
			return count
	return count


func test_a_real_recording_cut_at_every_byte_of_its_last_lines() -> void:
	var bytes := _recording()
	assert_true(MpnValidator.validate_bytes(bytes).ok, "the recording as written is valid")
	var text := bytes.get_string_from_utf8()
	assert_true(text.contains("Zoë") and text.contains("→"), "letters of more than one byte, in its last line too")
	# Every byte from the last state line on: the table, the events after
	# it, the comment.
	var lines := _lines_from_last_state(bytes)
	assert_gte(lines, 3)
	var game_reader := _cut_everywhere(bytes, lines, false)
	assert_gt(game_reader, 300, "every byte of %d lines" % lines)
	# The validator's repair (the command line's) at every third byte.
	assert_gt(_cut_everywhere(bytes, lines, true, 3), game_reader / 3 - lines)


func test_a_whole_duel_recorded_by_the_game_is_valid_and_repairs_at_its_end() -> void:
	var mine := DeckList.load_file("res://decks/big_green.deck")
	var theirs := DeckList.load_file("res://decks/white_knights.deck")
	var game := MtgGame.new()
	game.setup(mine.cards, theirs.cards, "Green", "Knights", 12, 12, 1218)
	var ai0 := AiPlayer.new(0, AiProfile.apprentice())
	var ai1 := AiPlayer.new(1, AiProfile.apprentice())
	game.set_agent(0, ai0)
	game.set_agent(1, ai1)
	var archive := MpnArchive.new()
	game.deal_opening_hands(7)
	assert_true(archive.start(game, MpnArchive.metadata(game, "local"), FOLDER))
	game.start_duel(0)
	assert_true(AiPlayer.play_out(game, ai0, ai1), "the duel ended")
	archive.close()
	var bytes := FileAccess.get_file_as_bytes(archive.path)
	var result := MpnValidator.validate_bytes(bytes)
	assert_true(result.ok, MpnValidator.describe(result))
	assert_eq(result.warnings, [], "not even a warning")
	assert_true(result.finished)
	assert_gt(int(result.events), 100, "a whole duel")
	# Its result line cut at every seventh byte, its last state line at
	# every thirty-first: repaired by the game's reader, as Past Games does
	# (a recording this long, every byte, is the test above's work times
	# thirty).
	var ends := _ends(bytes)
	var last_state := ends.size() - 1
	while not bytes.slice(ends[last_state - 1], ends[last_state]).get_string_from_utf8().contains(" state "):
		last_state -= 1
	var head := bytes.slice(0, ends[last_state])
	assert_gt(_cut_everywhere(head, 1, false, 31), 1)
	assert_gt(_cut_everywhere(bytes, 1, false, 7), 6)


func test_a_tail_of_nul_bytes_is_cut_off_too() -> void:
	var bytes := _recording()
	var zeros := PackedByteArray()
	zeros.resize(4096)
	for tail: PackedByteArray in [zeros, "7 state {\"turn\":".to_utf8_buffer() + zeros]:
		var damaged := bytes + tail
		assert_ne(String(MpnCodec.parse_bytes(damaged).error), "", "the reader refuses it")
		var fixed := MpnValidator.repair(damaged, false, true)
		assert_eq(String(fixed.error), "")
		assert_true(fixed.cut)
		assert_eq(int(fixed.dropped_bytes), tail.size())
		assert_eq(PackedByteArray(fixed.bytes).slice(0, bytes.size()), bytes)
		assert_true(MpnValidator.validate_bytes(fixed.bytes).ok)


func test_a_cut_in_the_headers_cannot_be_repaired() -> void:
	var bytes := _recording()
	var first_event := bytes.get_string_from_utf8().find("\n1 state ") + 1
	for at in [1, 40, first_event - 1, first_event + 5]:
		var fixed := MpnValidator.repair(bytes.slice(0, at), false, true)
		assert_eq(String(fixed.error), "Nothing before the cut can be kept: the record's headers or its first event are not whole.", "cut at %d" % at)
		assert_eq(PackedByteArray(fixed.bytes).size(), 0)


func test_after_a_result_or_a_close_the_marks_stay_legal() -> void:
	var good: String = Rules.good()
	# A comment cut after the result: the result is kept, the comment and
	# the close may follow it.
	var after_result := MpnValidator.repair((good + "8 comment {\"text\":\"G").to_utf8_buffer(), true)
	assert_eq(String(after_result.error), "")
	var read := MpnCodec.parse_bytes(after_result.bytes)
	assert_eq(String(read.error), "")
	assert_true(read.finished, "the recorded result stays")
	assert_eq(read.records[-1].kind, "close")
	assert_eq(read.records[-2].data.text, MpnValidator.CUT_WORDS)
	# After a close nothing numbered may follow: the mark is a # line.
	var closed := good.replace("7 result {\"result\":\"0-1\",\"ended\":\"2026-12-18T10:05:00Z\"}", "7 close {\"reason\":\"recording-stopped\"}")
	var after_close := MpnValidator.repair((closed + "8 comm").to_utf8_buffer(), true)
	assert_eq(String(after_close.error), "")
	assert_true(PackedByteArray(after_close.bytes).get_string_from_utf8().ends_with("\n# " + MpnValidator.CUT_WORDS + "\n"))
	assert_true(MpnValidator.validate_bytes(after_close.bytes).ok)
	assert_eq(int(after_close.events), 7)


func test_a_damaged_line_inside_is_left_out_with_all_after_it_and_said() -> void:
	var good: String = Rules.good()
	var damaged := good.replace("4 damage {\"amount\":3,", "4 damage {\"amount\":3,,").to_utf8_buffer()
	var only_cut := MpnValidator.repair(damaged, true, true)
	assert_string_contains(String(only_cut.error), "damaged before its last line", "Past Games repairs a cut last line only")
	var fixed := MpnValidator.repair(damaged, true)
	assert_eq(String(fixed.error), "")
	assert_false(fixed.cut)
	assert_eq(int(fixed.kept_lines), 12, "the lines before the damaged one")
	assert_eq(int(fixed.first_dropped), 13)
	assert_eq(int(fixed.dropped_lines), 4)
	assert_string_contains(String(fixed.why), "Line 13:")
	var read := MpnCodec.parse_bytes(fixed.bytes)
	assert_eq(read.records.size(), 5, "three events, the comment and the close")
	assert_eq(read.records[3].data.text, "Repaired: the recording was cut off here; 4 lines from line 13 on were left out.")
	assert_true(MpnValidator.validate_bytes(fixed.bytes).ok)
	# A whole record has nothing to repair.
	assert_eq(String(MpnValidator.repair(good.to_utf8_buffer()).error), "The record is whole: there is nothing to repair.")
