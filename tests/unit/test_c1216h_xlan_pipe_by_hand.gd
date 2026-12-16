extends GameTest
## A PROGRAM SEAT CHOOSES ITS MANA BY HAND (bug campaign 2026-12-16, hlan-1).
## Issue #24 at a LAN table (protocol 34) gave a seat's `submit` a `hand`
## key and the `spend` op; the referee's pipe (DeckLab/referee.gd) refused
## both, so a program's floating mana always paid first. Here the pipe's own
## lines — parsed as a program sends them, applied as the referee applies
## them, the options read from the seat's view — play the cast of
## test_c1208i_flan_referee.gd through to the stack: the submit by hand sets
## the pool aside, the options say what waits there, `spend` gives two black
## back, an Island is tapped, the second submit by hand casts it.

const REFEREE := "res://DeckLab/referee.gd"
const B := Mtg.ManaColor.B

var _ref


func before_each() -> void:
	super()
	_ref = autofree(load(REFEREE).new())


func after_each() -> void:
	g = null


func _referee() -> SgPracticeMatch:
	var duel := SgPracticeMatch.new(42)
	duel.game = g
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	g.interactive_choices = true
	duel.view(0)
	duel.view(1)
	return duel


## One line through the pipe: parsed, then applied to the table — the
## refusal, or "".
func _line(duel: SgPracticeMatch, text: String) -> String:
	var parsed: Dictionary = _ref._parse_action(text, 0)
	if parsed.has("refusal"):
		return "PIPE: " + String(parsed.refusal)
	return _ref._apply_line(parsed, func(action: Dictionary) -> String: return duel.act(0, action),
		func() -> Dictionary: return duel.view(0))


func test_a_cast_paid_by_hand_through_the_pipe() -> void:
	var duel := _referee()
	advance_to_step(Mtg.Step.MAIN1)
	var specter := give_hand(0, "Hypnotic Specter")
	var island := put_battlefield(0, "Island")
	add_mana(0, B, 3)
	duel.view(0)
	var options: Dictionary = _ref.options_for(duel.view(0), 0)
	assert_false(options.has("spend"), "no announcement, nothing aside")
	assert_eq(_line(duel, JSON.stringify({"op": "prepare", "card": duel._handle(0, specter)})), "")
	options = _ref.options_for(duel.view(0), 0)
	assert_true(options.submit.has("hand"), "the submit says it may choose the mana")
	assert_false(options.has("spend"))
	var first := _line(duel, '{"op": "submit", "targets": [], "hand": true}')
	assert_false(first.begins_with("PIPE:"), "the pipe takes the hand: " + first)
	assert_true(MtgGame.is_unpaid_refusal(first), "nothing given yet: refused unpaid by the table — " + first)
	assert_eq(g.players[0].mana_pool.aside_of(B), 3, "the three black wait aside")
	options = _ref.options_for(duel.view(0), 0)
	assert_eq(options.get("spend", {}).get("aside"), [{"color": B, "mana": "B", "count": 3}], "the options say what waits")
	assert_eq(_line(duel, JSON.stringify({"op": "spend", "color": B, "count": 2})), "")
	assert_eq(g.players[0].mana_pool.aside_of(B), 1)
	assert_eq(_ref.options_for(duel.view(0), 0).get("spend", {}).get("aside"), [{"color": B, "mana": "B", "count": 1}])
	assert_true(MtgGame.is_unpaid_refusal(_line(duel, '{"op": "submit", "targets": [], "hand": true}')))
	assert_eq(_line(duel, JSON.stringify({"op": "mana", "card": duel._handle(0, island), "index": 0})), "")
	assert_eq(_line(duel, '{"op": "submit", "targets": [], "hand": true}'), "")
	assert_eq(specter.zone, Mtg.Zone.STACK, "B, B and the Island")
	assert_eq(g.players[0].mana_pool.amount_of(B), 1, "the third black floats, spendable")
	assert_false(_ref.options_for(duel.view(0), 0).has("spend"))


func test_a_submit_without_the_hand_pays_from_the_pool_as_ever() -> void:
	var duel := _referee()
	advance_to_step(Mtg.Step.MAIN1)
	var specter := give_hand(0, "Hypnotic Specter")
	put_battlefield(0, "Island")
	add_mana(0, B, 3)
	duel.view(0)
	assert_eq(_line(duel, JSON.stringify({"op": "prepare", "card": duel._handle(0, specter)})), "")
	assert_eq(_line(duel, '{"op": "submit", "targets": []}'), "")
	assert_eq(specter.zone, Mtg.Zone.STACK, "the pool paid first")
	assert_eq(g.players[0].mana_pool.amount_of(B), 0)
