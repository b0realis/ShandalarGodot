extends GutTest
## ONLY A DAMAGE EFFECT THAT CAN REACH COMBAT DAMAGE SHAPES IT (smoothness
## campaign 2026-12-01, smooth-smoothai 1): one Urza's Armor, Energy Field,
## Benevolent Unicorn or Sulfuric Vapors on the table made every pair of every
## attack and block declaration a full engine forecast — up to a second a
## declaration on a big board — though none of them can touch combat damage to
## a creature. Such an entry now reads as on the same table without it; one
## that does shape combat (Blind Fury's double, Furnace of Rath) is forecast as
## before, each pair once per declaration.

const MIRAGE := preload("res://engine/ai/mirage_tactics.gd")
const BODIES := ["Grizzly Bears", "Hill Giant", "Gray Ogre", "Hurloon Minotaur", "Craw Wurm",
	"Pearled Unicorn", "Earth Elemental", "Fire Elemental", "Air Elemental", "Scathe Zombies",
	"Savannah Lions", "Serra Angel", "Sengir Vampire", "Giant Spider", "Ironroot Treefolk",
	"Mesa Pegasus", "Elvish Archers", "War Mammoth", "Bog Imp"]


## A table that counts the engine's damage forecasts.
class CountingGame extends MtgGame:
	var predicts := 0

	func predict_damage(source: CardInstance, target: TargetRef, amount: int,
			is_combat := false, as_spell := -1, viewer := -1) -> Dictionary:
		predicts += 1
		return super(source, target, amount, is_combat, as_spell, viewer)


var _game: CountingGame = null


func after_each() -> void:
	_game = null


func _put(game: MtgGame, pid: int, card_name: String) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), game._next_instance_id, pid)
	game._next_instance_id += 1
	game._instances[inst.id] = inst
	game._put_on_battlefield(inst, pid)
	inst.summoning_sick = false
	return inst


## [param k] creatures a side, seat 0 about to declare its attack.
func _board(k: int, profile: AiProfile) -> AiPlayer:
	var lands: Array = []
	for i in 40:
		lands.append("Mountain")
	_game = CountingGame.new()
	_game.setup(lands, lands.duplicate(), "A", "B", 20, 20, 77 + k)
	profile.mistake_chance = 0.0
	var ai := AiPlayer.new(0, profile)
	_game.set_agent(0, ai)
	var other := AiProfile.wizard()
	other.mistake_chance = 0.0
	_game.set_agent(1, AiPlayer.new(1, other))
	_game.start(0)
	for pid in 2:
		for i in 6:
			_put(_game, pid, "Mountain")
		for i in k:
			_put(_game, pid, BODIES[(i * 7 + pid * 3) % BODIES.size()])
	return ai


func _rung(name: String) -> AiProfile:
	return AiProfile.apprentice() if name == "Apprentice" else AiProfile.wizard()


func _to_attack() -> void:
	_game.recalculate()
	for _i in 60:
		if _game.awaiting_attackers and _game.active_player == 0:
			return
		_game.pass_priority(_game.priority_player)


## The attack seat 0 declares (ids, sorted) and the forecasts it took.
func _declare(ai: AiPlayer) -> Array:
	_to_attack()
	assert_true(_game.awaiting_attackers, "the attack step")
	_game.predicts = 0
	ai.act(_game)
	var ids: Array = _game.combat.attackers.keys()
	ids.sort()
	return [ids, _game.predicts]


const PLAYERS_ONLY := {"kind": &"prevent", "points": 1, "victims": [{"player": 1}],
	"lasts": &"indefinite", "desc": "Armor", "card": "Armor"}
const SPELLS_ONLY := {"kind": &"modify", "delta": -1, "spell_only": true,
	"lasts": &"indefinite", "desc": "Unicorn", "card": "Unicorn"}
const DOUBLED := {"kind": &"modify", "factor": 2, "combat_only": true,
	"lasts": &"indefinite", "desc": "Fury", "card": "Fury"}


func test_what_can_reach_a_creatures_combat_damage() -> void:
	_board(2, AiProfile.wizard())
	var bear: CardInstance = _game.players[1].battlefield.filter(
		func(c: CardInstance) -> bool: return c.is_creature())[0]
	var ours: CardInstance = _game.players[0].battlefield.filter(
		func(c: CardInstance) -> bool: return c.is_creature())[0]
	assert_false(MIRAGE.combat_damage_is_shaped(_game, bear), "a bare table")
	_game.add_damage_effect(PLAYERS_ONLY)
	assert_false(MIRAGE.combat_damage_is_shaped(_game, bear), "a player's damage only")
	_game.add_damage_effect(SPELLS_ONLY)
	assert_false(MIRAGE.combat_damage_is_shaped(_game, bear), "a spell's damage only")
	_game.add_damage_effect({"kind": &"prevent", "victims": [ours], "one_shot": true,
		"desc": "Shield", "card": "Shield"})
	assert_false(MIRAGE.combat_damage_is_shaped(_game, bear), "another creature's damage")
	assert_true(MIRAGE.combat_damage_is_shaped(_game, ours), "its own")
	_game.add_damage_effect({"kind": &"prevent", "source": ours, "one_shot": true,
		"desc": "Source", "card": "Source"})
	assert_false(MIRAGE.combat_damage_is_shaped(_game, bear, bear), "another source's damage")
	assert_true(MIRAGE.combat_damage_is_shaped(_game, bear, ours), "this source's")
	assert_true(MIRAGE.combat_damage_is_shaped(_game, bear), "an unknown source: it could")
	_game.add_damage_effect(DOUBLED)
	assert_true(MIRAGE.combat_damage_is_shaped(_game, bear, bear), "combat damage doubled")


func test_a_players_shield_leaves_the_attack_as_it_was_and_unforecast() -> void:
	for rung in ["Apprentice", "Wizard"]:
		var plain := _declare(_board(8, _rung(rung)))
		var ai := _board(8, _rung(rung))
		_game.add_damage_effect(PLAYERS_ONLY)
		_game.add_damage_effect(SPELLS_ONLY)
		var shielded := _declare(ai)
		assert_eq(shielded[0], plain[0], "%s: the same attack" % rung)
		assert_eq(shielded[1], 0, "%s: no forecast" % rung)


func test_one_declaration_forecasts_each_pair_once() -> void:
	var ai := _board(13, AiProfile.sorcerer())
	_game.add_damage_effect(DOUBLED)
	var told := _declare(ai)
	gut.p("13 a side, doubled combat damage: %d forecasts" % told[1])
	assert_gt(told[1], 0, "combat damage doubled is forecast")
	assert_true(told[1] <= 2 * 13 * 13, "the cohort and the crack-back share one table")
