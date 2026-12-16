extends GameTest
## Bug campaign 2026-12-16 (xrules, hrules-2) — THE COMPUTER'S PICKS DO NOT
## READ WHAT A MASK HIDES (CONTRIBUTING.md rule 8, CR 708.2).
##
## The cards' own target orders and hints — a trigger's first target is the
## computer's pick — added the printed mana value of the other seat's
## creatures, a face-down one's too: Dark Hatchling destroyed the mask when
## a Craw Wurm hid under it and the open Grizzly Bears when a Llanowar Elves
## did. They read [method MtgGame.mana_value_of] now (0 face down), as does
## the computer's own Catastrophe price and its Arcum's Whistle ransom.
##
## Substitution tests in the shape of tests/ai/test_ai_fair_planning.gd: one
## public board, two hidden cards under the mask, the same pick.

const BIG := "Craw Wurm"
const SMALL := "Llanowar Elves"
## Ice Age (Arcum's Whistle), the Tempest block (Equilibrium), Urza's.
const PACKS := ["pack-3", "pack-9", "pack-10"]
const URZA_SPELLS := preload("res://engine/ai/urza_spells.gd")


func before_all() -> void:
	for id in PACKS:
		CardPacks.set_enabled(id, true)
	CardRegistry.ensure_loaded()


func after_all() -> void:
	g = null
	for id in PACKS:
		CardPacks.set_enabled(id, false)


func _mask(pid: int, secret: String) -> CardInstance:
	var c := give_hand(pid, secret)
	g.put_from_hand_face_down(c, pid)
	assert_true(c.face_down, "precondition: masked")
	c.summoning_sick = false
	return c


## Seat 0: an open Grizzly Bears and a masked [param secret], two public
## 2/2s; then on to seat 1's first main phase. Returns [bears, mask].
func _two_bodies(secret: String) -> Array:
	before_each()
	advance_to_step(Mtg.Step.MAIN1)
	var bears := put_battlefield(0, "Grizzly Bears")
	var m := _mask(0, secret)
	advance_to_next_turn()
	assert_eq(g.active_player, 1)
	return [bears, m]


func _which(bodies: Array) -> String:
	var bears: CardInstance = bodies[0]
	var m: CardInstance = bodies[1]
	var gone: Array[String] = []
	if bears.zone != Mtg.Zone.BATTLEFIELD: gone.append("Grizzly Bears")
	if m.zone != Mtg.Zone.BATTLEFIELD: gone.append("the mask")
	return ", ".join(gone) if not gone.is_empty() else "nothing"


# ------------------------------------------------- the triggers' orders --

func _cast_by_seat_1(card_name: String, secret: String) -> String:
	var bodies := _two_bodies(secret)
	var s := give_hand(1, card_name)
	add_mana(1, Mtg.ManaColor.B, 8)
	assert_ok(g.cast_spell(1, s))
	resolve_stack()
	return _which(bodies)


func test_dark_hatchling_picks_the_same_whatever_the_mask_hides() -> void:   # usg/_triggers.gd
	var a := _cast_by_seat_1("Dark Hatchling", BIG)
	var b := _cast_by_seat_1("Dark Hatchling", SMALL)
	assert_eq(a, b, "the pick reads the hidden card")
	assert_eq(a, "Grizzly Bears", "a 2/2 for two over a 2/2 for nothing")


func test_bone_shredder_picks_the_same_whatever_the_mask_hides() -> void:   # usg/_echo.gd
	var a := _cast_by_seat_1("Bone Shredder", BIG)
	var b := _cast_by_seat_1("Bone Shredder", SMALL)
	assert_eq(a, b, "the pick reads the hidden card")
	assert_eq(a, "Grizzly Bears")


func _carriers(secret: String) -> String:
	var bodies := _two_bodies(secret)
	var carriers := put_battlefield(1, "Disease Carriers")
	g.destroy(carriers)
	resolve_stack()
	return _which(bodies)


func test_disease_carriers_picks_the_same_whatever_the_mask_hides() -> void:   # uds, U.theirs_first
	var a := _carriers(BIG)
	var b := _carriers(SMALL)
	assert_eq(a, b, "the pick reads the hidden card")
	assert_eq(a, "Grizzly Bears")


## Seat 1's Equilibrium on its creature spell: which of seat 0's two
## bodies it returns, and every question seat 1 was asked.
func _equilibrium(secret: String, only_the_mask := false) -> Dictionary:
	before_each()
	advance_to_step(Mtg.Step.MAIN1)
	var bears: CardInstance = null if only_the_mask else put_battlefield(0, "Grizzly Bears")
	var m := _mask(0, secret)
	put_battlefield(1, "Equilibrium")
	advance_to_next_turn()
	var asked: Array[String] = []
	g.choice_requested.connect(func(c: PlayerChoice) -> void:
		if c.pid == 1: asked.append(c.prompt))
	var spell := give_hand(1, "Grizzly Bears")
	add_mana(1, Mtg.ManaColor.G, 3)
	assert_ok(g.cast_spell(1, spell))
	resolve_stack()
	var gone := "the mask" if m.zone != Mtg.Zone.BATTLEFIELD else (
		"Grizzly Bears" if bears != null and bears.zone != Mtg.Zone.BATTLEFIELD else "nothing")
	return {"gone": gone, "asked": asked}


func test_equilibrium_picks_the_same_whatever_the_mask_hides() -> void:   # exo/_triggers.gd
	var a: Dictionary = _equilibrium(BIG)
	var b: Dictionary = _equilibrium(SMALL)
	assert_eq(a.gone, b.gone, "the pick reads the hidden card")
	assert_eq(a.gone, "Grizzly Bears")


func test_equilibriums_question_does_not_name_the_mask() -> void:
	var a: Dictionary = _equilibrium(BIG, true)
	assert_eq(a.gone, "the mask", "control: the only target")
	var pay: Array = a.asked.filter(func(q: String) -> bool: return q.contains("pay {1}"))
	assert_eq(pay, ["Equilibrium: pay {1} to return a face-down creature to its owner's hand?"])
	for q: String in a.asked:
		assert_false(q.contains(BIG), "seat 1 was asked: %s" % q)


# ------------------------------------------------------------- Catastrophe --

## Seat 0: three Forests and a masked [param secret]; seat 1 has nothing.
func _sweep_board(secret: String) -> Array:
	before_each()
	advance_to_step(Mtg.Step.MAIN1)
	var forests: Array[CardInstance] = []
	for _i in 3:
		forests.append(put_battlefield(0, "Forest"))
	var m := _mask(0, secret)
	advance_to_next_turn()
	return [forests, m]


func _catastrophe(secret: String) -> String:
	var board := _sweep_board(secret)
	var s := give_hand(1, "Catastrophe")
	add_mana(1, Mtg.ManaColor.W, 6)
	assert_ok(g.cast_spell(1, s))
	resolve_stack()
	var m: CardInstance = board[1]
	var lands := 0
	for f: CardInstance in board[0]:
		if f.zone == Mtg.Zone.BATTLEFIELD: lands += 1
	return "mask %s, %d Forests" % ["stands" if m.zone == Mtg.Zone.BATTLEFIELD else "destroyed", lands]


func test_catastrophes_choice_is_the_same_whatever_the_mask_hides() -> void:   # usg/_choices.gd
	var a := _catastrophe(BIG)
	var b := _catastrophe(SMALL)
	assert_eq(a, b, "the choice reads the hidden card")
	assert_eq(a, "mask stands, 0 Forests", "three lands weigh more than one 2/2 for nothing")


func _lands_or_creatures(secret: String) -> String:
	_sweep_board(secret)
	var pilot := AiPlayer.new(1, AiProfile.wizard())
	g.set_agent(1, pilot)
	return str(URZA_SPELLS.lands_or_creatures(g, pilot))


func test_the_computers_catastrophe_price_is_the_same_whatever_the_mask_hides() -> void:   # urza_spells.gd
	assert_eq(_lands_or_creatures(BIG), _lands_or_creatures(SMALL), "the price reads the hidden card")


# ---------------------------------------------------------- Arcum's Whistle --

## The computer (seat 0) with Arcum's Whistle at seat 1's beginning of
## combat: seat 1's masked [param secret] is tapped (so it cannot attack and
## dies unless its ransom is paid) and seat 1 has two open Forests. What the
## computer's scorer does.
func _whistle(secret: String) -> String:
	before_each()
	var ai := AiPlayer.new(0, AiProfile.wizard())
	g.set_agent(0, ai)
	var whistle := put_battlefield(0, "Arcum's Whistle")
	for _i in 3:
		put_battlefield(0, "Swamp")
	var m := _mask(1, secret)
	for _i in 2:
		put_battlefield(1, "Forest")
	var guard := 0
	while not (g.active_player == 1 and g.current_step() == Mtg.Step.COMBAT_BEGIN
			and g.priority_player == 0) and not g.game_over and guard < 400:
		if g.awaiting_attackers:
			assert_ok(g.declare_attackers(g.active_player, []))
		elif g.awaiting_blockers:
			assert_ok(g.declare_blockers(g.opponent_of(g.active_player), {}))
		else:
			assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_lt(guard, 400, "never reached their beginning of combat")
	m.tapped = true   # setup: tapped in their main phase, still face down
	assert_true(ai._ability_available(g, whistle, 0), "control: the engine allows it")
	return ai._try_activate(g, AiPlayer.Moment.PRE_ATTACK)


func test_the_whistles_ransom_of_a_mask_is_nothing() -> void:   # ai_player.gd _conscription_option
	var a := _whistle(BIG)
	var b := _whistle(SMALL)
	assert_eq(a, b, "the ransom reads the hidden card")
	assert_eq(a, "", "X is 0: they pay nothing and ignore it")
