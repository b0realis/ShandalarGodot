extends GameTest
## THE 1997 COMBAT WINDOWS FORK (rules-engine campaign 2026-12-10, fphase
## T4; the owner's ruling: "yes make a switch - default is as in now!!!"):
## RulesOptions.no_window_after_combat_damage, Options › Rules "No fast
## effects after combat damage".
##
## `Duel.hlp`, topic Damage Dealing: *"Once damage dealing has begun, no
## player can use fast effects until combat has ended. However, any damage
## dealing step during which damage is dealt is followed by a damage
## prevention step ... Finally, combat ends. Any effects that happen at end
## of combat take place. Neither player can do anything during this
## step."* The modern rules give priority after each combat damage step and
## in the end of combat step (CR 510.3, 511.2).
##
## OFF — the engine default and EVERY preset, the 1997 one included — both
## windows stay exactly as they were. ON — a Custom table — nobody receives
## priority after first-strike or normal combat damage (the 1997 damage
## prevention and regeneration steps stay), nor at the end of combat; what
## triggers in those moments still goes on the stack and resolves, one by
## one, with nobody able to answer it, and the turn goes on. The pools, mana
## burn and the 1997 life check keep their boundaries.

const KEY := "no_window_after_combat_damage"
const PRESETS := ["fifth", "modern", "modern_mana_burn"]


static func _fork() -> Dictionary:
	for fork in RulesOptions.FORKS:
		if fork["key"] == KEY:
			return fork
	return {}


func _rules(preset: String, on: bool) -> void:
	g.rules.set_preset(preset)
	g.rules.set_fork(KEY, on)


## Seat 0 attacks with [param attackers]; seat 1 blocks per [param blocks]
## (blocker -> attacker); the declare-blockers window is passed by both.
## Returns with the duel wherever that last pass left it.
func _attack(attackers: Array, blocks: Dictionary = {}) -> void:
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_eq(g.active_player, 0, "control: seat 0's turn")
	var ids: Array = []
	for inst in attackers:
		ids.append(inst.id)
	assert_ok(g.declare_attackers(0, ids))
	resolve_stack()
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	var map := {}
	for blocker in blocks:
		map[blocker.id] = blocks[blocker].id
	assert_ok(g.declare_blockers(1, map))
	resolve_stack()
	assert_eq(g.current_step(), Mtg.Step.DECLARE_BLOCKERS, "control: blocks are in")
	assert_eq(g.priority_player, 0)
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))


# ------------------------------------------------------------- the fork --

func test_the_fork_is_registered_and_off_under_every_preset() -> void:
	var fork := _fork()
	assert_false(fork.is_empty(), "the fork is in RulesOptions.FORKS")
	if fork.is_empty():
		return
	assert_true(RulesOptions.IMPLEMENTED.has(KEY), "and it is live")
	assert_eq(fork["label"], "No fast effects after combat damage")
	assert_false(RulesOptions.new().get_fork(KEY), "the engine default keeps both windows")
	for preset in ["modern", "modern_mana_burn", "fifth"]:
		var options := RulesOptions.new()
		options.set_preset(preset)
		assert_false(options.get_fork(KEY), "%s keeps both windows" % preset)
		options.set_fork(KEY, true)
		assert_eq(options.preset(), "custom", "only a Custom table loses them")
	# The editions as the tools and tests play them (set_edition): the 1997
	# edition keeps the windows too, as the owner ruled for the preset.
	for edition in ["fifth", "modern"]:
		var options := RulesOptions.new()
		options.set_edition(edition)
		assert_false(options.get_fork(KEY), edition)
	assert_false(bool(fork["fifth_value"]))
	assert_false(RulesOptions.modern_answer(fork))


# ------------------------------------------------- OFF: today's windows --

func test_off_both_windows_are_there(preset = use_parameters(PRESETS)) -> void:
	_rules(preset, false)
	var bears := put_battlefield(0, "Grizzly Bears")
	_attack([bears])
	assert_eq(g.current_step(), Mtg.Step.COMBAT_DAMAGE, "a window after combat damage")
	assert_eq(g.priority_player, 0)
	assert_eq(g.players[1].life, 18)
	assert_ok(g.pass_priority(0))
	assert_eq(g.priority_player, 1, "for both players")
	assert_ok(g.pass_priority(1))
	assert_eq(g.current_step(), Mtg.Step.COMBAT_END, "and one at the end of combat")
	assert_eq(g.priority_player, 0)
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_eq(g.current_step(), Mtg.Step.MAIN2)


func test_off_first_strike_damage_has_its_window(preset = use_parameters(PRESETS)) -> void:
	_rules(preset, false)
	var knight := put_battlefield(0, "White Knight")
	var bears := put_battlefield(0, "Grizzly Bears")
	_attack([knight, bears])
	assert_eq(g.current_step(), Mtg.Step.FIRST_STRIKE_DAMAGE)
	assert_eq(g.priority_player, 0)
	assert_eq(g.players[1].life, 18)


# ------------------------------------------------------ ON: no windows --

func test_on_nobody_gets_priority_after_damage_or_at_the_end_of_combat(
		params = use_parameters(_seats())) -> void:
	var preset: String = params[0]
	if bool(params[1]):
		g.interactive_choices = true
		g.agents[0] = HumanAgent.new()
		g.agents[1] = HumanAgent.new()
	_rules(preset, true)
	var bears := put_battlefield(0, "Grizzly Bears")
	_attack([bears])
	assert_eq(g.current_step(), Mtg.Step.MAIN2,
		"the last pass before damage carries the duel to the second main phase")
	assert_eq(g.priority_player, 0, "where the active player takes priority first")
	assert_eq(g.players[1].life, 18, "the damage was dealt")
	assert_null(g.awaiting_choice)


func test_on_first_strike_damage_has_no_window_either(preset = use_parameters(PRESETS)) -> void:
	_rules(preset, true)
	var knight := put_battlefield(0, "White Knight")
	var bears := put_battlefield(0, "Grizzly Bears")
	_attack([knight, bears])
	assert_eq(g.current_step(), Mtg.Step.MAIN2,
		"no window between the first strike and the rest (Duel.hlp: none until combat has ended)")
	assert_eq(g.players[1].life, 16, "both waves landed")


func test_on_a_damage_trigger_still_resolves(preset = use_parameters(PRESETS)) -> void:
	_rules(preset, true)
	var specter := put_battlefield(0, "Hypnotic Specter")
	give_hand(1, "Forest")
	give_hand(1, "Forest")
	_attack([specter])
	assert_eq(g.current_step(), Mtg.Step.MAIN2)
	assert_eq(g.players[1].hand.size(), 1, "the Specter's discard happened, unanswered")
	assert_true(g.stack.is_empty())


func test_on_end_of_combat_effects_still_happen(preset = use_parameters(PRESETS)) -> void:
	# Cockatrice's "destroy that creature at end of combat": a delayed
	# trigger on the stack under the modern presets, at once under the 1997
	# one (RulesOptions.delayed_effects_at_once) — either way it happens,
	# and nobody can answer it.
	_rules(preset, true)
	var giant := put_battlefield(0, "Hill Giant")
	var cockatrice := put_battlefield(1, "Cockatrice")
	_attack([giant], {cockatrice: giant})
	assert_eq(g.current_step(), Mtg.Step.MAIN2)
	assert_eq(giant.zone, Mtg.Zone.GRAVEYARD, "destroyed at end of combat")
	assert_eq(cockatrice.zone, Mtg.Zone.BATTLEFIELD)
	assert_true(g.stack.is_empty())


func test_the_1997_prevention_step_stays() -> void:
	_rules("fifth", true)
	g.agents[1] = HumanAgent.new()          # a seat that asks for the step
	give_hand(1, "Forest")                   # someone COULD hold an answer
	var bears := put_battlefield(0, "Grizzly Bears")
	_attack([bears])
	assert_true(g.awaiting_damage_prevention, "the damage prevention step opens")
	assert_eq(g.current_step(), Mtg.Step.COMBAT_DAMAGE)
	assert_eq(g.priority_player, 0)
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_false(g.awaiting_damage_prevention)
	assert_eq(g.players[1].life, 18, "the damage landed as the step closed")
	assert_eq(g.current_step(), Mtg.Step.MAIN2, "and no other window followed it")


func test_off_the_prevention_step_is_followed_by_the_modern_window() -> void:
	_rules("fifth", false)
	g.agents[1] = HumanAgent.new()
	give_hand(1, "Forest")
	var bears := put_battlefield(0, "Grizzly Bears")
	_attack([bears])
	assert_true(g.awaiting_damage_prevention)
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_eq(g.current_step(), Mtg.Step.COMBAT_DAMAGE, "today: a window after it")
	assert_eq(g.priority_player, 0)


# --------------------------------------- the boundaries are unchanged --

func test_the_pools_and_the_burn_keep_their_boundaries(on = use_parameters([false, true])) -> void:
	_rules("fifth", on)   # mana burn, the pool empties as combat (one phase) ends
	var bears := put_battlefield(0, "Grizzly Bears")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [bears.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {}))
	add_mana(0, Mtg.ManaColor.R, 2)
	var guard := 0
	while g.current_step() != Mtg.Step.MAIN2 and guard < 20:
		assert_eq(g.players[0].mana_pool.total(), 2, "combat is one phase: the pool keeps")
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_eq(g.current_step(), Mtg.Step.MAIN2)
	assert_eq(g.players[0].mana_pool.total(), 0, "and empties as it ends")
	assert_eq(g.players[0].life, 18, "burning 2, with the switch %s" % ("on" if on else "off"))


func test_the_1997_life_check_keeps_its_boundary(on = use_parameters([false, true])) -> void:
	_rules("fifth", on)   # life is checked as a phase ends
	g.players[1].life = 2
	var giant := put_battlefield(0, "Hill Giant")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [giant.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {}))
	var guard := 0
	while not g.game_over and guard < 20:
		if g.current_step() == Mtg.Step.COMBAT_DAMAGE or g.current_step() == Mtg.Step.COMBAT_END:
			assert_false(g.game_over, "below 0 and alive until the phase ends")
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_true(g.game_over, "lost as combat ended")
	assert_eq(g.winner, 0)


func _seats() -> Array:
	var cases: Array = []
	for preset in PRESETS:
		for people in [false, true]:
			cases.append([preset, people])
	return cases
