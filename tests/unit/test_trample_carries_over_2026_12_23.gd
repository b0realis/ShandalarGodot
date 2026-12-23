extends GameTest
## TRAMPLE CARRIES OVER BY ITSELF (a player's report, 2026-12-23: "Surge of
## strength specifically was not carrying over excess damage"). The attacking
## player was asked to divide a trampler's damage and had to click the
## opponent's life for the excess; clicking the blocker put all of it there.
## [1997] Magic.exe 0x4B26EF / 0x4B376D: one blocker is no question, and
## every trample point above a blocker's toughness goes on to the player.

const PRESETS := ["modern_mana_burn", "fifth"]


## A person's seat: asked wherever the engine asks.
class PromptAgent extends DecisionAgent:
	func wants_to_assign_combat_damage() -> bool:
		return true


func before_each() -> void:
	CardPacks.set_enabled("pack-5", true)
	super.before_each()


func after_each() -> void:
	g = null
	CardPacks.set_enabled("pack-5", false)


func _fresh(preset: String, asked := [0]) -> void:
	super.before_each()
	g.rules.set_preset(preset)
	for pid in asked:
		g.agents[pid] = PromptAgent.new()


func _attack(attackers: Array, blocks: Dictionary, bands: Array = []) -> void:
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, attackers, bands))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, blocks))


func _to_the_damage() -> void:
	var guard := 0
	while not g.awaiting_damage_assignment and g.current_step() < Mtg.Step.COMBAT_END and guard < 60:
		_advance_once()
		guard += 1


## The player's own case: a blocked Hill Giant (3/3) becomes 7/3 with
## trample after blocks. 1 buries the Elves, 6 go through.
func test_surge_of_strength_after_blocks() -> void:
	for asked in [[0], []]:
		for preset in PRESETS:
			_fresh(preset, asked)
			var giant := put_battlefield(0, "Hill Giant")
			var elves := put_battlefield(1, "Llanowar Elves")
			_attack([giant.id], {elves.id: giant.id})
			var surge := give_hand(0, "Surge of Strength")
			give_hand(0, "Grizzly Bears")
			add_mana(0, Mtg.ManaColor.R, 1)
			add_mana(0, Mtg.ManaColor.G, 1)
			assert_ok(g.cast_spell(0, surge, [TargetRef.card(giant)]))
			resolve_stack()
			assert_eq(giant.cur_power, 7, "control: +4 for its mana value")
			assert_true(giant.has_keyword(Mtg.Keyword.TRAMPLE), "control")
			_to_the_damage()
			assert_false(g.awaiting_damage_assignment, "%s: nothing to click" % preset)
			assert_eq(elves.zone, Mtg.Zone.GRAVEYARD, preset)
			assert_eq(g.players[1].life, 14, "%s: 6 of the 7 carry over" % preset)


func test_two_blockers_each_get_lethal_and_the_rest_goes_through() -> void:
	for preset in PRESETS:
		_fresh(preset)
		var mammoth := put_battlefield(0, "War Mammoth")
		var a := put_battlefield(1, "Llanowar Elves")
		var b := put_battlefield(1, "Llanowar Elves")
		_attack([mammoth.id], {a.id: mammoth.id, b.id: mammoth.id})
		_to_the_damage()
		assert_false(g.awaiting_damage_assignment, preset)
		assert_eq([a.zone, b.zone], [Mtg.Zone.GRAVEYARD, Mtg.Zone.GRAVEYARD], preset)
		assert_eq(g.players[1].life, 19, preset)


## A band's ordinary damage counts first, wherever the trampler stands in it:
## the Hero's 1 and 1 of the Mammoth's 3 bury the Bears, 2 go through.
func test_a_bands_ordinary_damage_counts_before_the_trample() -> void:
	for mammoth_first in [true, false]:
		_fresh("modern_mana_burn")
		var mammoth := put_battlefield(0, "War Mammoth")
		var hero := put_battlefield(0, "Benalish Hero")
		var bears := put_battlefield(1, "Grizzly Bears")
		var band := [mammoth.id, hero.id] if mammoth_first else [hero.id, mammoth.id]
		_attack(band, {bears.id: mammoth.id}, [band])
		var requests := g._collect_damage_requests(false)
		assert_eq((requests[0]["source"] as CardInstance), hero, "the trampler comes last")
		assert_eq((requests[1]["source"] as CardInstance), mammoth)
		_to_the_damage()
		if g.awaiting_damage_assignment:   # the Bears' own damage among the band
			assert_eq(g.damage_assignment_request()["source"], bears, "only the Bears' is asked")
			assert_ok(g.assign_combat_damage(0, {hero.id: 2}))
		assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)
		assert_eq(g.players[1].life, 18)


## Nothing else moves: requests with no shared trampler keep their order.
func test_other_attackers_keep_their_order() -> void:
	_fresh("modern_mana_burn")
	var mammoth := put_battlefield(0, "War Mammoth")
	var giant := put_battlefield(0, "Hill Giant")
	var a := put_battlefield(1, "Llanowar Elves")
	var b := put_battlefield(1, "Llanowar Elves")
	_attack([mammoth.id, giant.id], {a.id: mammoth.id, b.id: giant.id})
	var sources := g._collect_damage_requests(false).map(
		func(r: Dictionary) -> String: return r["source"].data.card_name)
	assert_eq(sources.slice(0, 2), ["War Mammoth", "Hill Giant"])


## The DEFENDING player dividing it (a banding block) is still asked, and may
## keep every point on the blocker.
func test_a_banding_block_still_lets_the_defender_hold_it_all() -> void:
	_fresh("modern_mana_burn", [0, 1])
	var mammoth := put_battlefield(0, "War Mammoth")
	var hero := put_battlefield(1, "Benalish Hero")
	_attack([mammoth.id], {hero.id: mammoth.id})
	_to_the_damage()
	assert_true(g.awaiting_damage_assignment, "the defender's own choice")
	assert_eq(int(g.damage_assignment_request()["assigner"]), 1)
	assert_ok(g.assign_combat_damage(1, {hero.id: 3}))
	assert_eq(g.players[1].life, 20)
