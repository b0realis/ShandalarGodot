extends GameTest
## GITHUB ISSUE #34 (2026-12-29): "I had a fight between my 1/1 rock hydra
## (with 1 marker 1/1) and activated the 'prevent next 1 damage' from the
## hydra with red mana. It was blocking a 1/1 sorceress queen. When the
## damage phase occured, both creatures died. Normally I think that the 1
## damage from the sorceress should have been prevented."
##
## The Hydra shed its last head while the shield it had paid for waited. The
## order is the controller's to choose (CR 616.1), and nobody would choose
## that one: so the order effects are taken in, and the answer a question
## suggests, is now BY WHAT THEY COST THE ONE THE DAMAGE WOULD HIT
## ([method MtgGame._cheapest_first]) — what costs nothing, then the shields
## already paid for, then what makes them pay (counters, their life, a
## creature of theirs), then what makes the damage worse. For creatures and
## players alike.

const PRESETS := ["fifth", "modern", "modern_mana_burn"]


## Records every order question and takes what is suggested.
class Suggested extends DecisionAgent:
	var asked: Array = []
	func answer_option(_game: MtgGame, _pid: int, prompt: String,
			options: Array[String], hint: int) -> int:
		if prompt.begins_with("Which applies first"):
			asked.append(options.duplicate())
		return hint


func _heads(inst: CardInstance) -> int:
	return int(inst.counters.get("+1/+1", 0)) if inst.zone == Mtg.Zone.BATTLEFIELD else -1


## The report's fight: P0's Sorceress Queen attacks, P1's one-headed Rock
## Hydra blocks and, once the blocks are known, buys [param shields].
func _the_fight(shields := 1, heads := 1) -> CardInstance:
	var queen := put_battlefield(0, "Sorceress Queen")
	var hydra := put_battlefield(1, "Rock Hydra")
	g.add_counters(hydra, "+1/+1", heads)
	g.recalculate()
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [queen.id]))
	var guard := 0
	while not g.awaiting_blockers and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_ok(g.declare_blockers(1, {hydra.id: queen.id}))
	for i in shields:
		if g.priority_player != 1:
			assert_ok(g.pass_priority(g.priority_player))
		add_mana(1, Mtg.ManaColor.R)
		assert_ok(g.activate_ability(1, hydra, 0))
		resolve_stack()
	assert_eq(hydra.prevention, shields, "control: the shield is up")
	return hydra


func _pass_on() -> void:
	var guard := 0
	while g.awaiting_choice == null and not g.game_over and guard < 60 \
			and g.current_step() != Mtg.Step.COMBAT_END:
		if g.awaiting_damage_prevention:
			assert_ok(g.end_damage_prevention(g.priority_player))
		else:
			assert_ok(g.pass_priority(g.priority_player))
		guard += 1


# ------------------------------------------------------------ the report --

func test_the_shield_the_hydra_paid_for_is_spent_first(preset = use_parameters(PRESETS)) -> void:
	g.rules.set_preset(preset)
	var hydra := _the_fight()
	_pass_on()
	assert_eq(_heads(hydra), 1, "%s: the Hydra keeps its only head" % preset)
	assert_eq(hydra.damage, 0)
	assert_eq(hydra.prevention, 0, "the shield stopped the point")
	assert_eq(g.players[0].graveyard.size(), 1, "the Queen died alone")


## Without a shield nothing changes: the head pays, a 0/0 dies.
func test_with_no_shield_the_head_still_pays(preset = use_parameters(PRESETS)) -> void:
	g.rules.set_preset(preset)
	var hydra := _the_fight(0)
	_pass_on()
	assert_eq(_heads(hydra), -1, preset)


## Bought at the last moment, in the 1997 damage prevention step itself
## (the step opens for a seat that wants it, [HumanAgent]).
func test_a_shield_bought_in_the_1997_prevention_step_is_spent_first() -> void:
	g.rules.set_preset("fifth")
	g.agents[1] = HumanAgent.new()
	var mountain := put_battlefield(1, "Mountain")
	var hydra := _the_fight(0)
	var guard := 0
	while not g.awaiting_damage_prevention and guard < 10:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_true(g.awaiting_damage_prevention, "control: the step is open")
	if not g.awaiting_damage_prevention: return
	if g.priority_player != 1:
		assert_ok(g.end_damage_prevention(g.priority_player))
	assert_ok(g.tap_for_mana(1, mountain))
	assert_ok(g.activate_ability(1, hydra, 0))
	resolve_stack()
	assert_eq(hydra.prevention, 1, "control: bought in the step")
	_pass_on()
	assert_eq(_heads(hydra), 1)


## Under the modern rules the player is asked. The question says what each
## answer does, and the one it suggests is the one that keeps the Hydra.
func test_the_question_says_what_each_answer_does() -> void:
	g.rules.set_preset("modern_mana_burn")
	var hydra := _the_fight()
	g.agents[1] = HumanAgent.new()
	g.interactive_choices = true
	_pass_on()
	var question: PlayerChoice = g.awaiting_choice
	assert_not_null(question)
	if question == null: return
	assert_eq(question.prompt, "Which applies first to the 1 damage from Sorceress Queen to Rock Hydra?")
	assert_eq(Array(question.options), ["Shield (Rock Hydra): prevent up to 1",
		"Rock Hydra loses 1 +1/+1 counter and dies"])
	assert_eq(int(question.hint), 0)
	assert_ok(g.answer_choice(int(question.hint)))
	assert_eq(_heads(hydra), 1)


## A Hydra that lives through it is not said to die.
func test_a_hydra_with_heads_to_spare_is_not_said_to_die() -> void:
	g.rules.set_preset("modern_mana_burn")
	_the_fight(1, 3)
	var seat := Suggested.new()
	g.agents[1] = seat
	_pass_on()
	assert_eq(seat.asked, [["Shield (Rock Hydra): prevent up to 1", "Rock Hydra loses 1 +1/+1 counter"]])


# --------------------------------------------- the same rule for a player --

## P0's Grizzly Bears attack P1 unblocked, [param ready] having put P1's
## effects up once the attack is declared.
func _bears_hit(preset: String, ready: Callable) -> void:
	g.rules.set_preset(preset)
	var bears := put_battlefield(0, "Grizzly Bears")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [bears.id]))
	var guard := 0
	while not g.awaiting_blockers and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_ok(g.declare_blockers(1, {}))
	ready.call()
	_pass_on()


static func _circle() -> Dictionary:
	return {"desc": "Circle of Protection", "filter": func(_i: CardInstance) -> bool: return true}


## Veteran Bodyguard stands in for its player only when nothing already
## paid for stops the damage.
func test_a_circle_is_spent_before_the_bodyguard(preset = use_parameters(PRESETS)) -> void:
	var guard := put_battlefield(1, "Veteran Bodyguard")
	_bears_hit(preset, func() -> void: g.players[1].prevention_shield_filters.append(_circle()))
	assert_eq(guard.damage, 0, "%s: the Circle stopped it" % preset)
	assert_eq(g.players[1].prevention_shield_filters.size(), 0)
	assert_eq(g.players[1].life, 20)


## A Healing Salve too small for the blow takes its share, the Bodyguard the
## rest, and the player nothing.
func test_a_small_shield_first_and_the_bodyguard_takes_the_rest() -> void:
	var guard := put_battlefield(1, "Veteran Bodyguard")
	_bears_hit("fifth", func() -> void: g.players[1].damage_prevention = 1)
	assert_eq(guard.damage, 1)
	assert_eq(g.players[1].damage_prevention, 0)
	assert_eq(g.players[1].life, 20)


## A protection that is never used up comes before a shield that is
## (Glacial Chasm: "Prevent all damage that would be dealt to you").
func test_a_standing_protection_keeps_the_circle(preset = use_parameters(PRESETS)) -> void:
	_bears_hit(preset, func() -> void:
		g.players[1].prevention_shield_filters.append(_circle())
		g.players[1].static_prevention_shields.append(_circle()))
	assert_eq(g.players[1].prevention_shield_filters.size(), 1, "%s: the Circle is still up" % preset)
	assert_eq(g.players[1].life, 20)


# ------------------------------------------------- who pays decides it --

## Blood of the Martyr: the damage goes to the one who cast it. Their own
## creature's controller spends the shield first; a creature of ours lets
## the opponent take it and keeps its shield.
func test_blood_of_the_martyr_pays_only_for_its_caster(caster = use_parameters([0, 1])) -> void:
	g.rules.set_preset("fifth")
	var wall := put_battlefield(1, "Wall of Stone")
	wall.prevention = 2
	g.players[caster].may_take_creature_damage = true
	var bears := put_battlefield(0, "Grizzly Bears")
	g.deal_damage(bears, TargetRef.card(wall), 2)
	assert_eq(g.players[0].life, 18 if caster == 0 else 20)
	assert_eq(g.players[1].life, 20)
	assert_eq(wall.prevention, 2 if caster == 0 else 0)


## An entry that says it makes its player pay ("pays") waits for the shield;
## the same entry without the word does not.
func test_an_entry_can_say_it_makes_its_player_pay(pays = use_parameters([false, true])) -> void:
	g.rules.set_preset("fifth")
	var ran := [0]
	g.add_damage_effect({"kind": &"replace", "controller": 1, "card": "Test",
		"desc": "Test", "victims": [TargetRef.player(1)], "pays": pays,
		"apply": func(_g: MtgGame, _p: DamagePacket) -> int:
			ran[0] += 1
			return 0})
	g.players[1].damage_prevention = 2
	var bears := put_battlefield(0, "Grizzly Bears")
	g.deal_damage(bears, TargetRef.player(1), 2)
	assert_eq(ran[0], 0 if pays else 1)
	assert_eq(g.players[1].damage_prevention, 0 if pays else 2)


# -------------------------------------------------- settings from before --

const SHIELDS := "rule_shields_before_damage_effects"
var _path := ""
var _kept := PackedByteArray()
var _had := false


## Boot the settings from a file holding [param values], run [param look],
## and put the test profile's own file back.
func _with_settings(values: Dictionary, look: Callable) -> void:
	Settings.flush()
	_path = ProjectSettings.globalize_path(Settings.PATH)
	_had = FileAccess.file_exists(_path)
	if _had: _kept = FileAccess.get_file_as_bytes(_path)
	var file := ConfigFile.new()
	for key in values:
		file.set_value("options", key, values[key])
	assert_eq(file.save(Settings.PATH), OK)
	Settings.reload_file()
	look.call()
	if _had:
		var back := FileAccess.open(_path, FileAccess.WRITE)
		back.store_buffer(_kept)
		back.close()
	else:
		DirAccess.remove_absolute(_path)
	Settings.reload_file()


static func _live() -> RulesOptions:
	var live := RulesOptions.new()
	for fork in RulesOptions.FORKS:
		live.set_fork(fork["key"], Settings.rule(fork["key"]))
	return live


## Choosing a preset wrote the old default for everyone: a file from before
## moves with its preset, and so does the host's remembered LAN table.
func test_a_preset_saved_before_moves_and_keeps_its_name(preset = use_parameters(PRESETS)) -> void:
	var options := RulesOptions.new()
	options.set_preset(preset)
	options.shields_before_damage_effects = false
	var values := {Settings.RULES_REVISION_KEY: 6,
		"sgmanalink_table_rules": SgTableRules.from_options(30, options)}
	for fork in RulesOptions.FORKS:
		values["rule_" + fork["key"]] = options.get_fork(fork["key"])
	_with_settings(values, func() -> void:
		assert_true(Settings.rule("shields_before_damage_effects"), preset)
		assert_eq(_live().preset(), preset, "the Options screen still names it")
		var table: Dictionary = Settings.get_value("sgmanalink_table_rules", {})
		assert_true(table.forks["shields_before_damage_effects"])
		assert_eq(int(table.life), 30)
		assert_eq(SgTableRules.preset_label(table), RulesOptions.preset_label(preset)))


## Switched off on this build, it stays off.
func test_an_answer_given_on_this_build_is_kept() -> void:
	_with_settings({Settings.RULES_REVISION_KEY: Settings.RULES_REVISION, SHIELDS: false},
		func() -> void: assert_false(Settings.rule("shields_before_damage_effects")))
