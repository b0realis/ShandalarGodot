extends GutTest
## THE PROGRAM SEAT TAKES EVERY OP A LAN GUEST CAN (bug campaign 2026-12-16,
## hlan-1). The referee's pipe (DeckLab/referee.gd) kept its own hand list
## of the wire's duel ops, and the three that joined the wire after it never
## joined the list: `mana_mark` (protocol 33), `spend` (34) and `draw` (36);
## nor did the optional keys `submit.hand` (34) and `mana.color`. A program
## at a 1997 table could never take a potential draw waiting in its hand —
## `{"op":"draw"}` came back "unknown op" and counted toward the twenty
## refusals that concede the seat — nor choose a cast's mana by hand.
##
## Pinned: the pipe's list is the wire's duel ops exactly (a new one cannot
## be forgotten again); the three ops and the two optional keys parse, and
## the wire's own value rules still refuse a bad one; a submit's `hand`
## reaches the table; the priority options offer `draw` exactly when the
## seat may take one and `spend` while its cast holds mana aside; and a real
## duel under the 1997 preset where the program takes its draw at once.

const Pilot := preload("res://tests/support/sg_network_pilot.gd")
const REFEREE := "res://DeckLab/referee.gd"
## The wire's ops that belong to no duel: the lobby's (the tournament's all
## begin with `t_`).
const LOBBY_OPS := ["host", "join", "ready", "leave", "deck", "remove_guest", "add_bot", "remove_bot"]

var _lines: Array = []
var _pilots := {}
var _offered := 0
var _offered_with_none := 0
var _withheld := 0
var _before := {}
var _after := {}
var _mark_n := -1


func before_each() -> void:
	_lines.clear()
	_pilots.clear()
	_offered = 0
	_offered_with_none = 0
	_withheld = 0
	_before = {}
	_after = {}
	_mark_n = -1


func _referee():
	var ref = autofree(load(REFEREE).new())
	ref.writer = func(line: String) -> void: _lines.append(JSON.parse_string(line))
	ref.reader = func() -> Variant: return _answer(ref)
	return ref


## The pilot plays both the program's seat and nothing else, but: the first
## decision that offers a potential draw takes it, and the first open
## priority decision with a land on the seat's battlefield marks that land.
func _answer(ref) -> Variant:
	if ref.last_decision.is_empty():
		return null
	var decision: Dictionary = ref.last_decision
	var seat := int(decision.seat)
	var view: Dictionary = decision.view
	var options: Dictionary = decision.options
	var waiting := int(view.presentation.players[seat].potential_draws)
	var open := String(view.mode) == "priority" and Dictionary(view.announcement).is_empty()
	if options.has("draw"):
		_offered += 1
		if waiting <= 0:
			_offered_with_none += 1
	elif waiting > 0 and open and String(view.step) == "DRAW" and int(view.active) == seat \
			and not bool(view.presentation.prevention) and not bool(view.presentation.regeneration):
		_withheld += 1
	if not _before.is_empty() and _after.is_empty() and int(decision.n) > int(_before.n):
		_after = {"hand": view.hand.size(), "waiting": waiting, "step": String(view.step), "seat": seat,
			"mode": String(view.mode)}
	if _before.is_empty() and options.has("draw"):
		_before = {"n": int(decision.n), "hand": view.hand.size(), "waiting": waiting}
		return JSON.stringify({"op": "draw"})
	if _mark_n < 0 and open:
		for card in view.players[seat].battlefield:
			if bool(card.get("land", false)):
				_mark_n = int(decision.n)
				return JSON.stringify({"op": "mana_mark", "card": card.id, "on": true})
	if not _pilots.has(seat):
		_pilots[seat] = Pilot.new()
	return JSON.stringify(_pilots[seat].choose(view, seat))


func _of(type: String) -> Array:
	var found: Array = []
	for line in _lines:
		if line is Dictionary and line.get("type", "") == type:
			found.append(line)
	return found


## A seat's open priority decision in its own draw step, read by
## `options_for` alone.
static func _draw_step(waiting: int, more: Dictionary = {}) -> Dictionary:
	var view := {"mode": "priority", "actor": 0, "active": 0, "step": "DRAW", "hand": [],
		"players": [{"battlefield": []}, {"battlefield": []}], "announcement": {}, "specials": [],
		"presentation": {"players": [{"potential_draws": waiting}, {"potential_draws": 0}], "cards": [],
			"prevention": false, "regeneration": false}}
	view.merge(more, true)
	return view


# ------------------------------------------------------- the list --

func test_the_pipe_takes_every_duel_op_of_the_wire() -> void:
	var ref = autofree(load(REFEREE).new())
	var wanted: Array = []
	for op in SgProtocol.FIELDS:
		if not LOBBY_OPS.has(op) and not String(op).begins_with("t_"):
			wanted.append(op)
	for op in wanted:
		assert_true(ref.DUEL_OPS.has(op), "the pipe takes the wire's duel op %s" % op)
	for op in ref.DUEL_OPS:
		assert_true(wanted.has(op), "%s is a duel op of the wire" % op)
	for op in ["draw", "spend", "mana_mark"]:
		assert_true(ref.DUEL_OPS.has(op), "%s is in hello.ops" % op)


func test_the_newer_ops_and_their_optional_keys_parse() -> void:
	var ref = autofree(load(REFEREE).new())
	var parse := func(text: String) -> Dictionary: return ref._parse_action(text, 0)
	assert_eq(parse.call('{"op": "draw"}'), {"action": {"op": "draw"}})
	assert_eq(parse.call('{"seat": 0, "op": "draw"}'), {"action": {"op": "draw"}})
	for text in ['{"op": "spend", "color": 4, "count": 2}', '{"op": "mana_mark", "card": "c3", "on": true}',
			'{"op": "mana_mark", "card": "c3", "on": false}', '{"op": "submit", "targets": [], "hand": true}',
			'{"op": "submit", "targets": [["t0", 0]], "hand": false}', '{"op": "submit", "targets": ["c7"], "hand": true}',
			'{"op": "mana", "card": "c3", "index": 0, "color": 16}', '{"op": "mana", "card": "c3", "index": 0}']:
		var parsed: Dictionary = parse.call(text)
		assert_false(parsed.has("refusal"), "%s parses: %s" % [text, str(parsed.get("refusal", ""))])
	var by_hand: Dictionary = parse.call('{"op": "submit", "targets": ["c7"], "hand": true}')
	assert_eq(by_hand.action, {"op": "submit", "targets": [["c7", 0]], "hand": true})
	# The wire's own value rules still hold.
	for text in ['{"op": "spend", "color": 3, "count": 1}', '{"op": "spend", "color": 4, "count": 0}',
			'{"op": "mana_mark", "card": "c3", "on": 1}', '{"op": "submit", "targets": [], "hand": "yes"}',
			'{"op": "mana", "card": "c3", "index": 0, "color": 64}']:
		assert_true(String(parse.call(text).get("refusal", "")).contains("wire would not carry"),
			"%s is refused: %s" % [text, str(parse.call(text))])
	# An optional key belongs to its own op only, and a draw takes no key.
	assert_true(String(parse.call('{"op": "draw", "count": 1}').get("refusal", "")).contains("takes exactly the keys op"))
	assert_true(String(parse.call('{"op": "pass", "hand": true}').get("refusal", "")).contains("takes exactly the keys op"))
	assert_true(String(parse.call('{"op": "spend", "color": 4}').get("refusal", "")).contains("takes exactly the keys op, color, count"))
	var refused: String = String(parse.call('{"op": "submit", "targets": [], "extra": 1}').refusal)
	assert_true(refused.contains("op, targets") and refused.contains("hand"), "the refusal names the optional key: " + refused)


func test_a_submit_by_hand_reaches_the_table_with_its_hand() -> void:
	var ref = autofree(load(REFEREE).new())
	var sent: Array = []
	var apply := func(action: Dictionary) -> String:
		sent.append(action)
		return ""
	var fresh := func() -> Dictionary:
		return {"announcement": {"slots": [{"min": 1, "max": 1, "targets": [{"id": "t0", "label": "Grizzly Bears"}]}]},
			"presentation": {"targets": [{"token": "t0", "ref": {"kind": "card", "id": "c7"}}]}}
	for line in ['{"op": "submit", "targets": ["c7"], "hand": true}', '{"op": "submit", "targets": [["t0", 0]], "hand": false}',
			'{"op": "submit", "targets": ["c7"]}']:
		var parsed: Dictionary = ref._parse_action(line, 0)
		assert_false(parsed.has("refusal"), str(parsed))
		assert_eq(ref._apply_line(parsed, apply, fresh), "")
	assert_eq(sent, [{"op": "submit", "targets": [["t0", 0]], "hand": true},
		{"op": "submit", "targets": [["t0", 0]], "hand": false},
		{"op": "submit", "targets": [["t0", 0]]}], "the hand reaches the table as it was sent, never invented")


# ---------------------------------------------------- the options --

func test_the_options_offer_the_draw_exactly_when_the_seat_may_take_one() -> void:
	var ref = autofree(load(REFEREE).new())
	var options: Dictionary = ref.options_for(_draw_step(2), 0)
	assert_eq(options.get("draw"), {"op": "draw", "waiting": 2})
	assert_true(options.has("pass"), "passing still draws one a round")
	assert_false(ref.options_for(_draw_step(0), 0).has("draw"), "none waiting")
	assert_false(ref.options_for(_draw_step(1, {"step": "UPKEEP"}), 0).has("draw"), "not the draw step")
	assert_false(ref.options_for(_draw_step(1, {"active": 1}), 0).has("draw"), "the opponent's draw step")
	var window := _draw_step(1)
	window.presentation.prevention = true
	assert_false(ref.options_for(window, 0).has("draw"), "the 1997 damage-prevention window")
	window = _draw_step(1)
	window.presentation.regeneration = true
	assert_false(ref.options_for(window, 0).has("draw"), "the 1997 regeneration window")
	var announcing := _draw_step(1, {"announcement": {"name": "Giant Growth", "slots": []}})
	assert_false(ref.options_for(announcing, 0).has("draw"), "not while a cast is announced")
	assert_false(ref.options_for(_draw_step(1, {"actor": 1}), 0).has("draw"), "not this seat's decision")
	# A view that says nothing of the draws offers none (an older table).
	var bare := _draw_step(1)
	bare.presentation.erase("players")
	assert_false(ref.options_for(bare, 0).has("draw"))


func test_a_cast_paid_by_hand_offers_its_mana_set_aside() -> void:
	var ref = autofree(load(REFEREE).new())
	var announcing := _draw_step(0, {"step": "MAIN1", "announcement": {"name": "Hill Giant", "slots": []}})
	var plain: Dictionary = ref.options_for(announcing, 0)
	assert_false(plain.has("spend"), "nothing is held aside")
	assert_true(String(plain.submit.get("hand", "")).contains("spend"), "the submit says how to choose the mana: %s" % plain.submit)
	announcing.presentation["draft"] = {"card": "c4", "kind": "spell", "reachable": true, "aside": [0, 0, 1, 0, 0, 2]}
	var held: Dictionary = ref.options_for(announcing, 0)
	assert_eq(held.get("spend", {}).get("aside"), [{"color": 4, "mana": "B", "count": 1}, {"color": 32, "mana": "C", "count": 2}])
	assert_eq(held.get("spend", {}).get("op"), "spend")
	announcing.presentation.draft.aside = [0, 0, 0, 0, 0, 0]
	assert_false(ref.options_for(announcing, 0).has("spend"), "nothing left aside")


# ------------------------------------------------------- the duel --

func test_a_program_seat_at_a_1997_table_takes_its_potential_draw() -> void:
	var ref = _referee()
	var code: int = ref._main(PackedStringArray(["--deck-a", "big_green.deck", "--deck-b", "white_knights.deck",
		"--seat-b", "apprentice", "--rules", "fifth", "--seed", "7", "--turns", "6"]))
	assert_eq(code, 0)
	assert_eq(_of("result").size(), 1)
	assert_true(Array(_of("hello")[0].ops).has("draw"), "hello.ops names the draw")
	assert_gt(_offered, 0, "the program seat's draws are offered under the 1997 preset")
	assert_eq(_offered_with_none, 0, "never offered with none waiting")
	assert_eq(_withheld, 0, "never withheld from an open decision in the seat's own draw step")
	assert_false(_before.is_empty() or _after.is_empty(), "the draw was taken and the duel went on: %s %s" % [_before, _after])
	assert_eq(int(_after.get("hand", -1)), int(_before.get("hand", -9)) + 1, "the card is in the hand at once")
	assert_eq(int(_after.get("waiting", -1)), int(_before.get("waiting", -9)) - 1, "one potential draw fewer")
	assert_eq([_after.get("seat"), _after.get("mode"), _after.get("step")], [0, "priority", "DRAW"],
		"the seat keeps priority in its draw step (CR 117.3c)")
	# The mark reached the table: judged there, in its own words.
	var refused := _of("refused")
	assert_eq(refused.size(), 1, "only the mark was refused: %s" % str(refused))
	if refused.size() == 1:
		assert_eq(int(refused[0].n), _mark_n)
		assert_eq(String(refused[0].reason), SgPracticeMatch.MANA_MARK_NO_PAYMENT)
