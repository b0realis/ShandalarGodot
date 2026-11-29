extends GameTest
## Game of Chaos without the 30-flip cap (campaign 2026-11-27, ledger2).
## "Flip a coin. If you win the flip, you gain 1 life and target opponent
## loses 1 life, and you decide whether to flip again. If you lose the
## flip, you lose 1 life and that opponent gains 1 life, and that player
## decides whether to flip again. Double the life stakes with each flip."
##
## The stakes are counted exactly however far they double
## (cards/sets/ice/_big_stake.gd); a life total is held within
## +-[constant Chaos.LIFE_BOUND] and what it could not take is kept by the
## resolving spell, so a player 2^70 down who wins the next flip is one
## life UP, as the arithmetic says. The winner still decides, through the
## DecisionAgent, every time.

const Chaos := preload("res://cards/sets/ice/_game_of_chaos.gd")
const Big := preload("res://cards/sets/ice/_big_stake.gd")

## Says yes [member left] times, then no — both seats share one count.
class Counted extends DecisionAgent:
	var box: Array
	var prompts: Array
	func _init(shared: Array, seen: Array) -> void:
		box = shared
		prompts = seen
	func answer_yes_no(_g: MtgGame, _pid: int, prompt: String, _hint: bool) -> bool:
		prompts.append(prompt)
		if int(box[0]) <= 0:
			return false
		box[0] = int(box[0]) - 1
		return true

class Always extends DecisionAgent:
	func answer_yes_no(_g: MtgGame, _pid: int, _prompt: String, _hint: bool) -> bool: return true


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_all() -> void:
	g = null
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


## The flips the game's own stream is about to produce (read off a copy).
func _coming_flips(count: int) -> Array[bool]:
	var probe := RandomNumberGenerator.new()
	probe.seed = g.rng.seed
	probe.state = g.rng.state
	var out: Array[bool] = []
	for _i in count:
		out.append((probe.randi() % 2) == 0)
	return out


func _cast() -> CardInstance:
	var spell := give_hand(0, "Game of Chaos")
	add_mana(0, Mtg.ManaColor.R, 3)
	assert_ok(g.cast_spell(0, spell, [TargetRef.player(1)]))
	return spell


func _continue_for(flips: int) -> Array:
	var prompts: Array = []
	var box := [flips - 1]
	g.agents[0] = Counted.new(box, prompts)
	g.agents[1] = Counted.new(box, prompts)
	return prompts


func test_big_stake_counts_exactly() -> void:
	var n := Big.of(1)
	for _i in 100:
		n = n.doubled()
	assert_eq(n.text(), "1267650600228229401496703205376", "2^100")
	assert_eq(n.plus(Big.of(-1)).text(), "1267650600228229401496703205375")
	assert_eq(n.negated().plus(n).text(), "0")
	assert_true(n.negated().plus(n).is_zero())
	assert_eq(n.negated().plus(Big.of(5)).text(), "-1267650600228229401496703205371")
	assert_eq(Big.of(-123456789012).plus(Big.of(123456789000)).to_int_clamped(1 << 62), -12)
	assert_eq(n.to_int_clamped(1 << 62), 1 << 62)
	assert_eq(n.negated().to_int_clamped(1 << 62), -(1 << 62))
	assert_eq(Big.of(999999999).plus(Big.of(1)).text(), "1000000000")
	assert_eq(Big.of((1 << 62) - 1).to_int_clamped(1 << 62), (1 << 62) - 1)


func test_forty_flips_are_exact_and_no_limit_is_reached() -> void:
	var flips := _coming_flips(40)
	var prompts := _continue_for(40)
	var spell := _cast()
	resolve_stack()
	var net := 0
	for i in 40:
		net += (1 << i) if flips[i] else -(1 << i)
	assert_eq(g.players[0].life, 20 + net)
	assert_eq(g.players[1].life, 20 - net)
	assert_eq(prompts.size(), 40, "asked after every flip, the fortieth included")
	assert_eq(String(prompts[30]), "Game of Chaos: flip again for %d life?" % (1 << 31))
	assert_eq(spell.zone, Mtg.Zone.GRAVEYARD)
	for line in g.log_lines:
		assert_false(String(line).contains("safety limit"), String(line))


func test_the_winner_of_the_flip_is_the_one_asked() -> void:
	var flips := _coming_flips(1)
	var asked: Array = []
	g.agents[0] = Counted.new([0], asked)
	var other: Array = []
	g.agents[1] = Counted.new([0], other)
	_cast()
	resolve_stack()
	assert_eq(asked.size(), 1 if flips[0] else 0)
	assert_eq(other.size(), 0 if flips[0] else 1)


func test_a_player_far_below_the_bound_who_wins_the_last_flip_is_one_life_up() -> void:
	# Seventy lost flips are 2^70 - 1 life; the seventy-first is worth 2^70.
	var script: Array[bool] = []
	for _i in 70:
		script.append(false)
	script.append(true)
	var prompts := _continue_for(71)
	Chaos.run(g, 0, 1, func() -> bool: return script.pop_front())
	assert_eq(g.players[0].life, 21, "20 - (2^70 - 1) + 2^70")
	assert_eq(g.players[1].life, 19)
	assert_string_contains(String(prompts[69]), "1180591620717411303424", "2^70, written out")


func test_stakes_beyond_the_bound_leave_the_totals_at_the_bound() -> void:
	var script: Array[bool] = []
	for _i in 80:
		script.append(true)
	_continue_for(80)
	Chaos.run(g, 0, 1, func() -> bool: return script.pop_front())
	assert_eq(g.players[0].life, Chaos.LIFE_BOUND)
	assert_eq(g.players[1].life, -Chaos.LIFE_BOUND)


func test_two_seats_that_never_stop_end_at_the_safety_bound() -> void:
	g.agents[0] = Always.new()
	g.agents[1] = Always.new()
	var spell := _cast()
	var began := Time.get_ticks_msec()
	resolve_stack()
	assert_eq(spell.zone, Mtg.Zone.GRAVEYARD, "the resolution ended")
	assert_lt(Time.get_ticks_msec() - began, 20000)
	var said := false
	for line in g.log_lines:
		if String(line).contains("Game of Chaos ends after %d flips" % Chaos.FLIP_BOUND):
			said = true
	assert_true(said)
	assert_eq(absi(g.players[0].life), Chaos.LIFE_BOUND)
	assert_eq(g.players[0].life, -g.players[1].life)
	assert_true(g.game_over, "one of them is far below zero")


func test_a_human_winner_is_asked_each_time_and_may_stop() -> void:
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	g.interactive_choices = true
	var flips := _coming_flips(3)
	_cast()
	assert_ok(g.pass_priority(g.priority_player))
	if g.awaiting_choice == null:
		assert_ok(g.pass_priority(g.priority_player))
	var stake := 1
	var net := 0
	for i in 3:
		net += stake if flips[i] else -stake
		stake *= 2
		assert_not_null(g.awaiting_choice, "flip %d asks" % (i + 1))
		if g.awaiting_choice == null:
			return
		assert_eq(g.awaiting_choice.kind, PlayerChoice.Kind.YES_NO)
		assert_eq(g.awaiting_choice.pid, 0 if flips[i] else 1, "the winner of the flip decides")
		assert_string_contains(g.awaiting_choice.prompt, "flip again for %d life?" % stake)
		assert_ok(g.answer_choice(i < 2))
	assert_null(g.awaiting_choice)
	assert_eq(g.players[0].life, 20 + net)
	assert_eq(g.players[1].life, 20 - net)


func test_the_rules_text_is_the_printed_one() -> void:
	var data := CardRegistry.get_card("Game of Chaos")
	assert_false(data.oracle_text.contains("Digital"))
	assert_false(data.oracle_text.contains("30"))
