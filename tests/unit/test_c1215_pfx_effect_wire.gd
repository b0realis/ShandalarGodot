extends GameTest
## THE EFFECT CARDS AT A LAN TABLE (campaign 2026-12-15, pfx — `Show
## invisible effects`). A guest's game runs no rules, so the lasting
## effects reach it as the referee's own notes, carried in the view:
## rows `[title, text, source]` on each card (`effects`) and for each seat
## (`presentation.seat_effects[seat]`). Strings only, bounded, checked as
## any other computer's words are, and never a masked card's.

## THE WIRE FIXTURE: what a Giant Growth on a Grizzly Bears is on the
## wire, and a Rukh Egg's waiting bird. A change of these bytes is a change
## of the protocol.
const CARD_ROWS := '[["PowerUp Effect","Grizzly Bears gains +3/+3 until end of turn.","Giant Growth"]]'
const SEAT_ROWS := '[["Rukh Egg","Put a Rukh token into play at end of turn.","Rukh Egg"]]'

var referee: SgPracticeMatch
var _revision := 1
var bear: CardInstance
var egg: CardInstance


func before_each() -> void:
	super.before_each()
	g.rules.set_preset("modern")
	referee = SgPracticeMatch.new(42)
	referee.game = g
	advance_to_step(Mtg.Step.MAIN1)
	bear = put_battlefield(0, "Grizzly Bears")
	egg = put_battlefield(1, "Rukh Egg")
	for card_name in ["Giant Growth", "Lightning Bolt"]:
		var card := give_hand(0, card_name)
		for color in Mtg.WUBRG:
			add_mana(0, color, 2)
		assert_ok(g.cast_spell(0, card, [TargetRef.card(bear if card_name == "Giant Growth" else egg)]))
		resolve_stack()
	g.players[0].mana_pool.clear()


func after_each() -> void:
	referee = null
	g = null


func _face(view: Dictionary, card: CardInstance, viewer: int) -> Dictionary:
	var handle := referee._handle(viewer, card)
	for p in view.players:
		for face in p["battlefield"]:
			if face.id == handle:
				return face
	return {}


func _room(seat: int) -> Dictionary:
	_revision += 1
	return {"id": "r1", "name": "Effects", "seat": seat,
		"names": ["Azure Fox", "Amber Owl"], "revision": _revision,
		"ready": [true, true], "connected": [true, true], "game": referee.view(seat),
		"deck_names": referee.deck_names.duplicate(), "deck": {}}


func _projection(seat: int) -> SgDuelProjection:
	var projection := SgDuelProjection.new()
	projection.ingest(_room(seat))
	return projection


func _local(projection: SgDuelProjection, card_name: String) -> CardInstance:
	for inst in projection.all_battlefield():
		if inst.data.card_name == card_name:
			return inst
	return null


# ------------------------------------------------------------ the referee --

func test_both_views_carry_the_notes_as_the_fixture_writes_them() -> void:
	for seat in 2:
		var view := referee.view(seat)
		assert_true(SgViewProtocol.game(view), "seat %d's view passes the wire check" % seat)
		assert_eq(JSON.stringify(_face(view, bear, seat).effects), CARD_ROWS,
			"public: the pump is on the card at both seats")
		assert_eq(JSON.stringify(view.presentation.seat_effects[1]), SEAT_ROWS,
			"and the egg's bird waits with its controller's seat")
		assert_eq(view.presentation.seat_effects[0], [])


func test_the_fixture_itself_passes_and_survives_json() -> void:
	for text in [CARD_ROWS, SEAT_ROWS, "[]"]:
		var rows: Variant = JSON.parse_string(text)
		assert_true(SgViewProtocol.effect_rows(rows), text)
		assert_true(SgViewProtocol.effect_rows(JSON.parse_string(JSON.stringify(rows))))
	var view := referee.view(1)
	var back: Variant = JSON.parse_string(JSON.stringify(view))
	assert_true(back is Dictionary)
	assert_eq(JSON.stringify(back.presentation.seat_effects[1]), SEAT_ROWS, "through JSON, unchanged")


func test_a_table_with_no_lasting_effect_sends_empty_rows() -> void:
	advance_to_next_turn()
	var view := referee.view(1)
	assert_true(SgViewProtocol.game(view))
	assert_eq(_face(view, bear, 1).effects, [])
	assert_eq(view.presentation.seat_effects, [[], []])


# ---------------------------------------------------------- the wire check --

func test_the_wire_refuses_rows_that_are_not_three_lines() -> void:
	var good: Array = JSON.parse_string(CARD_ROWS)
	assert_true(SgViewProtocol.effect_rows(good), "control")
	var many: Array = []
	for i in SgViewProtocol.EFFECT_ROWS + 1:
		many.append(good[0])
	var bad: Array = [
		"rows", 7, null, {"0": good[0]},
		[["PowerUp Effect", "text"]],
		[["PowerUp Effect", "text", "Giant Growth", "more"]],
		[{"title": "PowerUp Effect", "text": "t", "source": ""}],
		[["", "text", "Giant Growth"]],
		[["PowerUp Effect", "", "Giant Growth"]],
		[[1, "text", "Giant Growth"]],
		[["PowerUp Effect", 2, "Giant Growth"]],
		[["PowerUp Effect", "text", 3]],
		[["PowerUp Effect", "text", null]],
		[["x".repeat(SgViewProtocol.EFFECT_TITLE + 1), "text", ""]],
		[["PowerUp Effect", "x".repeat(SgViewProtocol.EFFECT_TEXT + 1), ""]],
		[["PowerUp Effect", "text", "x".repeat(129)]],
		[["PowerUp Effect", "text", "../Giant Growth"]],
		[["PowerUp Effect", "text", "a/b"]],
		[["PowerUp Effect", "a\tb", ""]],
		[["Power\u202eUp", "text", ""]],
		[["PowerUp Effect", "text", "Gi\u0007ant"]],
		many,
	]
	for value: Variant in bad:
		assert_false(SgViewProtocol.effect_rows(value), "refused: %s" % str(value).left(80))
	assert_true(SgViewProtocol.effect_rows([["PowerUp Effect", "text", ""]]),
		"a source that may not be named is an empty line")


func test_a_view_with_a_bad_or_missing_effects_key_is_refused_whole() -> void:
	var view := referee.view(1)
	var handle := referee._handle(1, bear)
	for bad: Variant in ["none", 3, [["a", "b"]], [[1, 2, 3]]]:
		var broken: Dictionary = view.duplicate(true)
		for face in broken.players[0].battlefield:
			if face.id == handle:
				face.effects = bad
		assert_false(SgViewProtocol.game(broken), "a card's: %s" % str(bad))
		broken = view.duplicate(true)
		broken.presentation.seat_effects[1] = bad
		assert_false(SgViewProtocol.game(broken), "a seat's: %s" % str(bad))
	var missing: Dictionary = view.duplicate(true)
	for face in missing.players[0].battlefield:
		if face.id == handle:
			face.erase("effects")
	assert_false(SgViewProtocol.game(missing), "a card without the key")
	missing = view.duplicate(true)
	missing.presentation.erase("seat_effects")
	assert_false(SgViewProtocol.game(missing), "a view without the seats' key")
	for shape: Variant in [[], [[]], [[], [], []], {"0": [], "1": []}, "rows"]:
		var odd: Dictionary = view.duplicate(true)
		odd.presentation.seat_effects = shape
		assert_false(SgViewProtocol.game(odd), "two seats, no more and no fewer: %s" % str(shape))


func test_a_masked_card_carries_none_and_may_carry_none() -> void:
	bear.face_down = true
	var view := referee.view(1)
	assert_true(SgViewProtocol.game(view))
	var face := _face(view, bear, 1)
	assert_true(bool(face.masked), "control: the guest sees a card back")
	assert_eq(face.effects, [], "its lines would name it")
	var broken: Dictionary = view.duplicate(true)
	for other in broken.players[0].battlefield:
		if other.id == face.id:
			other.effects = JSON.parse_string(CARD_ROWS)
	assert_false(SgViewProtocol.game(broken), "and a host that sent some is refused")


func test_a_long_line_is_cut_by_the_referee_not_refused_by_the_guest() -> void:
	g.schedule_end_step_action(func() -> void: pass, bear, 0, "word ".repeat(400))
	var notes := g.effect_notes_loose(0)
	assert_gt(String(notes[0]["text"]).length(), SgViewProtocol.EFFECT_TEXT, "control: too long")
	var view := referee.view(1)
	assert_true(SgViewProtocol.game(view), "the view still passes")
	var row: Array = view.presentation.seat_effects[0][0]
	assert_eq(String(row[1]).length(), SgViewProtocol.EFFECT_TEXT)
	var crowd: Array = []
	for i in SgViewProtocol.EFFECT_ROWS + 9:
		crowd.append({"title": "T", "text": "line %d" % i, "source": ""})
	assert_eq(SgViewProtocol.effect_rows_of(crowd).size(), SgViewProtocol.EFFECT_ROWS,
		"and no more rows than the wire takes")
	assert_eq(SgViewProtocol.effect_rows_of([{"title": "", "text": "x", "source": ""},
		{"title": "T", "text": "ok", "source": "a/b"}]), [], "a row the wire would refuse is not sent")


# ------------------------------------------------------------- the guest --

func test_the_guests_game_answers_with_the_referees_notes() -> void:
	var projection := _projection(1)   # the egg's controller
	var their_bear := _local(projection, "Grizzly Bears")
	assert_not_null(their_bear)
	var notes := projection.effect_notes_on(their_bear)
	assert_eq(notes.size(), 1)
	assert_eq(notes[0]["title"], "PowerUp Effect")
	assert_eq(notes[0]["text"], "Grizzly Bears gains +3/+3 until end of turn.")
	assert_eq(notes[0]["source"], "Giant Growth")
	assert_eq(int(notes[0]["host"]), their_bear.id, "its own local card")
	assert_eq(int(notes[0]["player"]), 1, "the other seat's, as this guest sits")
	var waiting := projection.effect_notes_loose(0)
	assert_eq(waiting.size(), 1, "the guest's own seat is seat 0 at its screen")
	assert_eq(waiting[0]["title"], "Rukh Egg")
	assert_eq(waiting[0]["text"], "Put a Rukh token into play at end of turn.")
	assert_eq(int(waiting[0]["host"]), -1)
	assert_eq(projection.effect_notes_loose(1), [])
	assert_eq(projection.effect_notes_loose(7), [], "a seat that is none answers nothing")
	assert_eq(projection.effect_notes_on(null), [])


func test_the_hosts_own_seat_reads_the_same_notes() -> void:
	var projection := _projection(0)
	assert_eq(projection.effect_notes_on(_local(projection, "Grizzly Bears"))[0]["source"], "Giant Growth")
	assert_eq(projection.effect_notes_loose(1)[0]["title"], "Rukh Egg", "the egg's seat is the other one here")
	assert_eq(projection.effect_notes_loose(0), [])


func test_the_notes_leave_the_guests_game_with_the_effect() -> void:
	var projection := _projection(1)
	assert_eq(projection.effect_notes_on(_local(projection, "Grizzly Bears")).size(), 1)
	advance_to_next_turn()
	projection.ingest(_room(1))
	assert_eq(projection.effect_notes_on(_local(projection, "Grizzly Bears")), [],
		"the next view carries none, and the kept card forgets")
	assert_eq(projection.effect_notes_loose(0), [])
