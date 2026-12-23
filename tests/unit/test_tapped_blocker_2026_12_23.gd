extends GameTest
## A BLOCKER THAT IS TAPPED BEFORE THE DAMAGE (the owner, 2026-12-23: "you
## can block with a creature, say a Samite Healer, and then tap it to do its
## special and it still does combat damage"). Two rulesets, two answers:
##  * 1997, FIFTH EDITION: it deals none and still takes it (Duel.hlp, topics
##    Dealing Damage, Fast Effects and Damage Dealing; Shandalar.exe
##    0x42277E). Tapped in the damage prevention step, AFTER the damage, its
##    own damage has been dealt.
##  * MODERN: it deals its damage (CR 506.4b).
## Derived from the "Damage prevention step" switch, no switch of its own
## ([method RulesOptions.tapped_blockers_deal_nothing]).

const MODERN := ["modern", "modern_mana_burn"]
const PRESETS := ["modern", "modern_mana_burn", "fifth"]


## A person's seat: the 1997 damage windows open for it.
class Duelist extends DecisionAgent:
	func wants_damage_prevention_window() -> bool:
		return true


func after_each() -> void:
	g = null


func _fresh(preset: String, windows := false) -> void:
	super.before_each()
	g.rules.set_preset(preset)
	if windows:
		g.agents[0] = Duelist.new()
		g.agents[1] = Duelist.new()


func _attack(attackers: Array, blocks: Dictionary) -> void:
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, attackers.map(func(a: CardInstance) -> int: return a.id)))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	var map := {}
	for blocker: CardInstance in blocks:
		map[blocker.id] = (blocks[blocker] as CardInstance).id
	assert_ok(g.declare_blockers(1, map))


## [param inst]'s first ability, by its controller, resolved.
func _use(inst: CardInstance, targets: Array) -> void:
	if g.priority_player != inst.controller_id:
		g.pass_priority(g.priority_player)
	assert_ok(g.activate_ability(inst.controller_id, inst, 0, targets))
	resolve_stack()
	assert_true(inst.tapped, "control: its ability tapped it")


func _through_the_damage() -> void:
	var guard := 0
	while g.current_step() < Mtg.Step.COMBAT_END and guard < 60:
		if g.awaiting_damage_prevention or g.awaiting_regeneration:
			g.end_damage_prevention(g.priority_player)
		else:
			_advance_once()
		guard += 1


func _log_has(line: String) -> bool:
	return "\n".join(g.log_lines).contains(line)


# ------------------------------------------------------------- the switch --

func test_it_follows_the_damage_prevention_step_and_is_no_switch_of_its_own() -> void:
	var rules := RulesOptions.new()
	for preset in PRESETS:
		rules.set_preset(preset)
		assert_eq(rules.tapped_blockers_deal_nothing(), preset == "fifth", preset)
	rules.set_preset("modern")
	rules.damage_prevention_window = true
	assert_true(rules.tapped_blockers_deal_nothing(), "a mix of one's own follows the switch")
	for fork in RulesOptions.FORKS:
		assert_false(String(fork.key).contains("tapped_block"), "no row of its own")
	var row: Dictionary = RulesOptions.FORKS.filter(
		func(f: Dictionary) -> bool: return f.key == "damage_prevention_window")[0]
	assert_string_contains(String(row.fifth), "tapped before combat damage deals none")
	assert_string_contains(String(row.modern), "tapped blocker still deals")


# --------------------------------------------------- the owner's two cards --

## Samite Healer blocks a Hill Giant and heals BEFORE the damage.
func test_a_healer_tapped_before_the_damage() -> void:
	for preset in PRESETS:
		_fresh(preset)
		var giant := put_battlefield(0, "Hill Giant")
		var healer := put_battlefield(1, "Samite Healer")
		_attack([giant], {healer: giant})
		_use(healer, [TargetRef.player(1)])
		_through_the_damage()
		assert_eq(giant.damage, 0 if preset == "fifth" else 1, preset)
		assert_eq(healer.zone, Mtg.Zone.GRAVEYARD, "%s: it takes the Giant's 3" % preset)
		assert_eq(g.players[1].life, 20, "%s: the Giant stays blocked" % preset)
		assert_eq(_log_has("is tapped and deals no combat damage (1997 rules)"),
			preset == "fifth", "%s: the log says why" % preset)


## The same Healer, used where 1997 used it: in the prevention step, after
## the damage. Its own point has been dealt.
func test_a_healer_tapped_in_the_prevention_step_has_dealt_its_damage() -> void:
	_fresh("fifth", true)
	var giant := put_battlefield(0, "Hill Giant")
	var healer := put_battlefield(1, "Samite Healer")
	_attack([giant], {healer: giant})
	var guard := 0
	while not g.awaiting_damage_prevention and guard < 20:
		_advance_once()
		guard += 1
	assert_true(g.awaiting_damage_prevention, "control: the step is open")
	assert_false(healer.tapped)
	if g.priority_player == 0:
		g.end_damage_prevention(0)
	assert_ok(g.activate_ability(1, healer, 0, [TargetRef.card(healer)]))
	_through_the_damage()
	assert_true(healer.tapped or healer.zone == Mtg.Zone.GRAVEYARD)
	assert_eq(giant.damage, 1, "dealt before the Healer was tapped")


## Prodigal Sorcerer blocks a Grizzly Bears (2/2) and pings it: 1 + 1 kills
## it under the modern rules, 1 + 0 does not under the 1997 ones.
func test_a_sorcerer_pings_or_fights_in_1997_and_does_both_today() -> void:
	for preset in PRESETS:
		_fresh(preset)
		var bears := put_battlefield(0, "Grizzly Bears")
		var sorcerer := put_battlefield(1, "Prodigal Sorcerer")
		_attack([bears], {sorcerer: bears})
		_use(sorcerer, [TargetRef.card(bears)])
		_through_the_damage()
		assert_eq(sorcerer.zone, Mtg.Zone.GRAVEYARD, preset)
		if preset == "fifth":
			assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD, "the ping alone")
			assert_eq(bears.damage, 1)
		else:
			assert_eq(bears.zone, Mtg.Zone.GRAVEYARD, "%s: ping and blow" % preset)


## A 1/1 attacker shot before the damage strikes nobody, under any rules.
func test_a_ping_that_kills_first_saves_the_sorcerer_everywhere() -> void:
	for preset in PRESETS:
		_fresh(preset)
		var raiders := put_battlefield(0, "Mons's Goblin Raiders")
		var sorcerer := put_battlefield(1, "Prodigal Sorcerer")
		_attack([raiders], {sorcerer: raiders})
		_use(sorcerer, [TargetRef.card(raiders)])
		_through_the_damage()
		assert_eq(raiders.zone, Mtg.Zone.GRAVEYARD, preset)
		assert_eq(sorcerer.zone, Mtg.Zone.BATTLEFIELD, preset)


# ------------------------------------------------------- who and when else --

## Tapped by the OTHER player, the blocker deals none either, and the
## attacker is still blocked.
func test_an_icy_manipulator_on_the_blocker() -> void:
	for preset in PRESETS:
		_fresh(preset)
		var bears := put_battlefield(0, "Grizzly Bears")
		var icy := put_battlefield(0, "Icy Manipulator")
		var giant := put_battlefield(1, "Hill Giant")
		_attack([bears], {giant: bears})
		add_mana(0, Mtg.ManaColor.G, 1)
		if g.priority_player != 0:
			g.pass_priority(1)
		assert_ok(g.activate_ability(0, icy, 0, [TargetRef.card(giant)]))
		resolve_stack()
		assert_true(giant.tapped, "control")
		_through_the_damage()
		assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD if preset == "fifth" else Mtg.Zone.GRAVEYARD, preset)
		assert_eq(giant.damage, 2, "%s: it takes the damage" % preset)
		assert_eq(g.players[1].life, 20, "%s: still blocked" % preset)


## Attacking taps a creature: a tapped ATTACKER deals its damage everywhere.
func test_attackers_deal_their_damage_tapped() -> void:
	for preset in PRESETS:
		_fresh(preset)
		var bears := put_battlefield(0, "Grizzly Bears")
		var free := put_battlefield(0, "Hill Giant")
		var elves := put_battlefield(1, "Llanowar Elves")
		_attack([bears, free], {elves: bears})
		assert_true(bears.tapped and free.tapped, "control")
		_through_the_damage()
		assert_eq(elves.zone, Mtg.Zone.GRAVEYARD, preset)
		assert_eq(g.players[1].life, 17, preset)


## Untapped again before the damage, it strikes.
func test_a_blocker_untapped_before_the_damage_strikes() -> void:
	_fresh("fifth")
	var giant := put_battlefield(0, "Hill Giant")
	var healer := put_battlefield(1, "Samite Healer")
	_attack([giant], {healer: giant})
	_use(healer, [TargetRef.player(1)])
	assert_true(g.blocker_sits_out(healer))
	g.untap_permanent(healer)
	assert_false(g.blocker_sits_out(healer))
	_through_the_damage()
	assert_eq(giant.damage, 1)


## Asked as EACH damage step begins, as the 1997 program asks it: a first
## striker tapped between the two steps has struck; the others have not.
func test_each_damage_step_looks_again() -> void:
	for tapped_early in [false, true]:
		_fresh("fifth")
		var wurm := put_battlefield(0, "Craw Wurm")
		var knight := put_battlefield(1, "White Knight")
		var elves := put_battlefield(1, "Llanowar Elves")
		_attack([wurm], {knight: wurm, elves: wurm})
		if tapped_early:
			g.tap_permanent(knight)
		advance_to_step(Mtg.Step.FIRST_STRIKE_DAMAGE)
		assert_eq(wurm.damage, 0 if tapped_early else 2)
		assert_false(g.tap_forfeits_damage(knight), "its step is over")
		assert_true(g.tap_forfeits_damage(elves), "the Elves have still to strike")
		g.tap_permanent(knight)
		g.tap_permanent(elves)
		_through_the_damage()
		assert_eq(wurm.damage, 0 if tapped_early else 2, "nothing more in the second step")


## What `tap_forfeits_damage` calls a loss: a blocker's, before its damage,
## under this rule only.
func test_when_a_tap_costs_damage() -> void:
	for preset in PRESETS:
		_fresh(preset)
		var giant := put_battlefield(0, "Hill Giant")
		var elves := put_battlefield(1, "Llanowar Elves")
		var idle := put_battlefield(1, "Llanowar Elves")
		assert_false(g.tap_forfeits_damage(elves), "no combat")
		_attack([giant], {elves: giant})
		assert_eq(g.tap_forfeits_damage(elves), preset == "fifth", preset)
		assert_false(g.tap_forfeits_damage(idle), "it blocks nothing")
		assert_false(g.tap_forfeits_damage(giant), "an attacker")
		_through_the_damage()
		assert_false(g.tap_forfeits_damage(elves), "the damage is done")


## MANA FROM A BLOCKER is the last mana the payer takes: the Forest pays for
## the Growth, the Elves that blocked keep their blow.
func test_the_payment_leaves_the_blocker_untapped() -> void:
	_fresh("fifth")
	var giant := put_battlefield(0, "Hill Giant")
	var elves := put_battlefield(1, "Llanowar Elves")
	var forest := put_battlefield(1, "Forest")
	_attack([giant], {elves: giant})
	if g.priority_player == 0:
		g.pass_priority(0)
	assert_true(ManaPlanner.plan_and_pay(g, 1, ManaCost.parse("{G}")))
	assert_true(forest.tapped)
	assert_false(elves.tapped)


# --------------------------------------------------------- the computer --

func _pilot(pid: int) -> AiPlayer:
	var profile := AiProfile.wizard()
	profile.mistake_chance = 0.0
	var ai := AiPlayer.new(pid, profile)
	g.set_agent(pid, ai)
	return ai


## The pilot answers its priorities until the combat is over; what it did.
func _let_it_play(ai: AiPlayer) -> Array:
	var lines: Array = []
	var guard := 0
	while not g.game_over and g.current_step() < Mtg.Step.COMBAT_END and guard < 60:
		guard += 1
		if g.priority_player == ai.pid:
			var line := ai.act(g)
			if line != "pass" and line != "":
				lines.append(line)
		else:
			g.pass_priority(g.priority_player)
	return lines


## Its Sorcerer blocks a 1/1: the shot first, and the Sorcerer lives.
func test_the_computer_shoots_the_attacker_its_ping_kills() -> void:
	_fresh("fifth")
	var raiders := put_battlefield(0, "Mons's Goblin Raiders")
	var sorcerer := put_battlefield(1, "Prodigal Sorcerer")
	_attack([raiders], {sorcerer: raiders})
	var ai := _pilot(1)
	_let_it_play(ai)
	assert_eq(raiders.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(sorcerer.zone, Mtg.Zone.BATTLEFIELD)


## Its Sorcerer and a Bears block a 3/3: with both blows it dies, a ping at
## the attacker keeps that count, a ping at the player loses it.
func test_the_computer_does_not_ping_a_won_fight_away() -> void:
	_fresh("fifth")
	var giant := put_battlefield(0, "Hill Giant")
	var sorcerer := put_battlefield(1, "Prodigal Sorcerer")
	var bears := put_battlefield(1, "Grizzly Bears")
	_attack([giant], {sorcerer: giant, bears: giant})
	var ai := _pilot(1)
	if g.priority_player == 0:
		g.pass_priority(0)
	assert_gt(AiPlayer.TAPPED_BLOCKS.price(g, ai, sorcerer, 0, [TargetRef.player(0)]), 0.0,
		"the ping at the player costs the Giant")
	assert_eq(AiPlayer.TAPPED_BLOCKS.price(g, ai, sorcerer, 0, [TargetRef.card(giant)]), 0.0,
		"the ping at the Giant does the blow's work")
	_let_it_play(ai)
	assert_eq(giant.zone, Mtg.Zone.GRAVEYARD)


## A Sorcerer that dies anyway spends its last point on the player.
func test_the_computers_doomed_sorcerer_pings_the_player() -> void:
	_fresh("fifth")
	var wurm := put_battlefield(0, "Craw Wurm")
	var sorcerer := put_battlefield(1, "Prodigal Sorcerer")
	_attack([wurm], {sorcerer: wurm})
	var ai := _pilot(1)
	_let_it_play(ai)
	assert_eq(g.players[0].life, 19)
	assert_eq(sorcerer.zone, Mtg.Zone.GRAVEYARD)


## Its Bears is blocked by a Giant: the Icy on the Giant saves the Bears.
func test_the_computer_taps_the_blocker_that_would_kill() -> void:
	_fresh("fifth")
	var bears := put_battlefield(0, "Grizzly Bears")
	put_battlefield(0, "Icy Manipulator")
	put_battlefield(0, "Forest")
	var giant := put_battlefield(1, "Hill Giant")
	_attack([bears], {giant: bears})
	var ai := _pilot(0)
	var lines := _let_it_play(ai)
	assert_true(giant.tapped, str(lines))
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)


## ...and so does a Twiddle, for a creature worth the card.
func test_the_computer_twiddles_the_blocker_that_would_kill() -> void:
	_fresh("fifth")
	var mammoth := put_battlefield(0, "War Mammoth")
	put_battlefield(0, "Island")
	var twiddle := give_hand(0, "Twiddle")
	var wurm := put_battlefield(1, "Craw Wurm")
	_attack([mammoth], {wurm: mammoth})
	var ai := _pilot(0)
	var lines := _let_it_play(ai)
	assert_true(wurm.tapped, str(lines))
	assert_eq(twiddle.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(mammoth.zone, Mtg.Zone.BATTLEFIELD)


## Under the modern rules all of it is silent: nothing is priced, nothing
## is tapped for it.
func test_the_computer_is_unchanged_under_the_modern_rules() -> void:
	for preset in MODERN:
		_fresh(preset)
		var bears := put_battlefield(0, "Grizzly Bears")
		put_battlefield(0, "Icy Manipulator")
		put_battlefield(0, "Forest")
		var giant := put_battlefield(1, "Hill Giant")
		_attack([bears], {giant: bears})
		var ai := _pilot(0)
		assert_eq(AiPlayer.TAPPED_BLOCKS.respond(g, ai), "")
		_let_it_play(ai)
		assert_false(giant.tapped, preset)
