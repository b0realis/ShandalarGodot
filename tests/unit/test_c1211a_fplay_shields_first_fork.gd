extends GameTest
## SHIELDS BEFORE OTHER DAMAGE EFFECTS (AI campaign 2026-12-11, fplay; the
## owner's word on Rock Hydra: "Leave it but lets have a switch in option
## rules for this!"): RulesOptions.shields_before_damage_effects, Options ›
## Rules "Shields before other damage effects".
##
## Under the fixed order for damage effects (the 1997 preset's
## `damage_effects_fixed_order`) a creature's "prevent the next N damage"
## shields — its prevention pool — come after every other effect on the
## damage: Rock Hydra sheds its heads before its own {R} shield is touched,
## and a 0/0 dies with its shield unused. The 1997 game used them first: its
## shields were spent in the damage prevention step, before the damage was
## dealt (`Duel.hlp`, Damage Dealing; `@ROCK_HYDRA`, "Select a damage card on
## Rock Hydra.").
##
## OFF — the engine default and EVERY preset, the 1997 one included — the
## order is exactly as it was. ON (a Custom table), under the fixed order,
## the creature's shields come before the effects that make it or its side
## pay for the damage: its counters (Rock Hydra), and the damage its owner
## or controller takes in its place (Personal Incarnation, Jade Monolith,
## Blood of the Martyr) or another creature takes. Under the modern order
## the creature's controller chooses (CR 616.1) and the switch changes
## nothing.

const KEY := "shields_before_damage_effects"
const LABEL := "Shields before other damage effects"
const PRESETS := ["fifth", "modern", "modern_mana_burn"]


static func _fork() -> Dictionary:
	for fork in RulesOptions.FORKS:
		if fork["key"] == KEY:
			return fork
	return {}


func _rules(preset: String, on: bool) -> void:
	g.rules.set_preset(preset)
	g.rules.set_fork(KEY, on)


## A Rock Hydra of seat 0 with [param heads] heads and [param shields] of
## its own {R} shields bought, then [param amount] damage from a Grizzly
## Bears of seat 1.
func _hydra(heads: int, shields: int, amount: int) -> CardInstance:
	var hydra := put_battlefield(0, "Rock Hydra")
	g.add_counters(hydra, "+1/+1", heads)
	g.recalculate()
	advance_to_step(Mtg.Step.MAIN1)
	for i in shields:
		add_mana(0, Mtg.ManaColor.R)
		assert_ok(g.activate_ability(0, hydra, 0))
		resolve_stack()
	assert_eq(hydra.prevention, shields, "control: the {R} shields are in the pool")
	var bear := put_battlefield(1, "Grizzly Bears")
	g.deal_damage(bear, TargetRef.card(hydra), amount)
	return hydra


func _heads(inst: CardInstance) -> int:
	return int(inst.counters.get("+1/+1", 0)) if inst.zone == Mtg.Zone.BATTLEFIELD else -1


# ------------------------------------------------------------- the fork --

func test_the_fork_is_registered_and_off_under_every_preset() -> void:
	var fork := _fork()
	assert_false(fork.is_empty(), "the fork is in RulesOptions.FORKS")
	if fork.is_empty():
		return
	assert_true(RulesOptions.IMPLEMENTED.has(KEY), "and it is live")
	assert_eq(fork["label"], LABEL)
	assert_false(RulesOptions.new().get_fork(KEY), "the engine default keeps the order")
	for preset in PRESETS:
		var options := RulesOptions.new()
		options.set_preset(preset)
		assert_false(options.get_fork(KEY), "%s keeps the order" % preset)
		options.set_fork(KEY, true)
		assert_eq(options.preset(), "custom", "only a Custom table changes it")
	for edition in ["fifth", "modern"]:
		var options := RulesOptions.new()
		options.set_edition(edition)
		assert_false(options.get_fork(KEY), edition)
	assert_false(bool(fork["fifth_value"]))
	assert_false(RulesOptions.modern_answer(fork))
	for text in [String(fork["fifth"]), String(fork["modern"])]:
		assert_false(text.contains("docs/"))


# ------------------------------------------- OFF: the order as it was --

## Three heads, two shields, two damage: the heads go first, a 1/1 keeps
## its two shields for the cleanup (the fixed order), or whatever the
## controller's default answer is (the modern question takes its hint,
## the same line).
func test_off_the_heads_go_first(preset = use_parameters(PRESETS)) -> void:
	_rules(preset, false)
	var hydra := _hydra(3, 2, 2)
	assert_eq(_heads(hydra), 1)
	assert_eq(hydra.prevention, 2)


func test_off_a_two_headed_hydra_dies_with_its_shield_unused() -> void:
	_rules("fifth", false)
	var hydra := _hydra(2, 1, 2)
	assert_eq(_heads(hydra), -1, "both heads shed, a 0/0")


# ------------------------------------------------ ON: shields first --

func test_on_the_shields_go_before_the_heads() -> void:
	_rules("fifth", true)
	var hydra := _hydra(3, 2, 2)
	assert_eq(_heads(hydra), 3, "both points stopped by the {R} shields")
	assert_eq(hydra.prevention, 0)
	assert_eq(hydra.damage, 0)


func test_on_one_shield_keeps_a_two_headed_hydra_alive() -> void:
	_rules("fifth", true)
	var hydra := _hydra(2, 1, 2)
	assert_eq(_heads(hydra), 1, "the shield stops one, one head pays the other")


func test_on_more_damage_than_shields_the_heads_pay_the_rest() -> void:
	_rules("fifth", true)
	var hydra := _hydra(3, 1, 3)
	assert_eq(_heads(hydra), 1)
	assert_eq(hydra.prevention, 0)


## The modern rules put the order to the creature's controller (CR 616.1):
## the switch changes nothing there — the question and its hint are the
## same as with it off.
func test_on_the_modern_order_is_unchanged(preset = use_parameters(["modern", "modern_mana_burn"])) -> void:
	_rules(preset, true)
	var hydra := _hydra(3, 2, 2)
	assert_eq(_heads(hydra), 1)
	assert_eq(hydra.prevention, 2)


## The fixed order without the 1997 preset's other answers: the switch
## needs only the fixed order.
func test_on_with_the_fixed_order_alone() -> void:
	_rules("modern", true)
	g.rules.damage_effects_fixed_order = true
	var hydra := _hydra(3, 2, 2)
	assert_eq(_heads(hydra), 3)


# ------------------------------------------------- the other effects --

## Personal Incarnation with one point booked for its owner and a Samite
## Healer's shield on it: under the fixed order the point goes to the
## owner first; with the switch the shield stops it and the owner keeps the
## life.
func test_personal_incarnation_spares_its_owner(on = use_parameters([false, true])) -> void:
	_rules("fifth", on)
	var avatar := put_battlefield(0, "Personal Incarnation")
	var healer := put_battlefield(0, "Samite Healer")
	advance_to_step(Mtg.Step.MAIN1)
	assert_ok(g.activate_ability(0, avatar, 0))
	resolve_stack()
	assert_ok(g.activate_ability(0, healer, 0, [TargetRef.card(avatar)]))
	resolve_stack()
	assert_eq(avatar.prevention, 1, "control: the Healer's shield is on it")
	var bear := put_battlefield(1, "Grizzly Bears")
	var life := g.players[0].life
	g.deal_damage(bear, TargetRef.card(avatar), 1)
	if on:
		assert_eq(g.players[0].life, life, "the shield first: the owner pays nothing")
		assert_eq(avatar.prevention, 0)
	else:
		assert_eq(g.players[0].life, life - 1, "the point first: the owner takes it")
		assert_eq(avatar.prevention, 1)
	assert_eq(avatar.damage, 0)


## Nothing that makes the creature pay: protection stops the whole event
## before the shield either way, and the shield is kept.
func test_protection_still_comes_first(on = use_parameters([false, true])) -> void:
	_rules("fifth", on)
	var knight := put_battlefield(0, "White Knight")   # protection from black
	var healer := put_battlefield(0, "Samite Healer")
	advance_to_step(Mtg.Step.MAIN1)
	assert_ok(g.activate_ability(0, healer, 0, [TargetRef.card(knight)]))
	resolve_stack()
	var specter := put_battlefield(1, "Hypnotic Specter")
	g.deal_damage(specter, TargetRef.card(knight), 2)
	assert_eq(knight.damage, 0)
	assert_eq(knight.prevention, 1, "the shield waits")


## A look-ahead over the damage puts everything back, the switch on.
func test_the_journal_puts_it_back() -> void:
	_rules("fifth", true)
	var hydra := put_battlefield(0, "Rock Hydra")
	g.add_counters(hydra, "+1/+1", 3)
	g.recalculate()
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.R)
	assert_ok(g.activate_ability(0, hydra, 0))
	resolve_stack()
	var bear := put_battlefield(1, "Grizzly Bears")
	var mark := g.make_mark()
	g.deal_damage(bear, TargetRef.card(hydra), 2)
	assert_eq(_heads(hydra), 2)
	g.unmake_to(mark)
	g.end_search()
	assert_eq(_heads(hydra), 3)
	assert_eq(hydra.prevention, 1)
