extends GutTest
## A DUEL WITH THE CONTROLLER ALONE (campaign 2026-12-30): the pointer goes to
## what a spell, an attack, a block, a payment, a discard or a window asks
## for, the D-pad stops nowhere else, and afterwards the pointer is back on
## the hand ([PadTable], [PadControls]). The rules of the pad layer itself are
## `test_pad_choice_2026_12_30.gd`'s.

const Fixture := preload("res://tests/support/c1218o_oport_fixture.gd")
const MINE := ["Mountain", "Mountain", "Swamp", "Swamp", "Grizzly Bears", "Llanowar Elves"]
const THEIRS := ["Island", "Island", "Scathe Zombies", "Air Elemental", "Hill Giant"]
const LONG := 0.45    # past the double-click

var fx: Fixture
var layer: Node
var g: MtgGame
var _saved := {}


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	fx = Fixture.new(self)
	fx.save()
	layer = get_tree().root.get_node_or_null("PadControls")
	layer._mouse_at = Vector2.INF
	for key in [PadControls.KEY, PadControls.JUMP_KEY]:
		_saved[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
	Settings.clear_value(PadControls.JUMP_KEY)
	Settings.set_value("hand_style", "fan")
	layer.choose(PadControls.ON)


func after_each() -> void:
	layer._last_click_ms = -1000000
	layer.flush()
	for key: String in _saved:
		if _saved[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _saved[key])
	layer.set_active(false)
	layer.apply_settings()
	get_viewport().gui_release_focus()
	await fx.restore()


# ------------------------------------------------------------- helpers --

func open(hand: Array, mine: Array = MINE, theirs: Array = THEIRS, setup := Callable()) -> DuelScreen:
	var p := DuelPosition.new()
	for n in mine: p.add(0, DuelPosition.TABLE, n)
	for n in hand: p.add(0, DuelPosition.HAND, n)
	for n in theirs: p.add(1, DuelPosition.TABLE, n)
	for n in ["Island", "Counterspell"]: p.add(1, DuelPosition.HAND, n)
	p.active_player = 0
	p.step = Mtg.Step.MAIN1
	if setup.is_valid(): setup.call(p)
	await fx.open(p)
	g = fx.screen.game
	g.players[0].lands_played_this_turn = 1
	fx.screen._refresh()
	await wait_process_frames(2)
	return fx.screen


func pad(button: int, pressed: bool) -> void:
	var jb := InputEventJoypadButton.new()
	jb.button_index = button as JoyButton
	jb.pressed = pressed
	Input.parse_input_event(jb)
	Input.flush_buffered_events()
	layer.flush()


func press(button: int) -> void:
	pad(button, true)
	pad(button, false)
	await wait_process_frames(2)


## A on what the pointer is on, and the double-click's time gone by.
func a_and_wait() -> void:
	await press(JOY_BUTTON_A)
	await wait_seconds(LONG)


func on_card(card_name: String, pid := 0, zone := "hand") -> void:
	for inst: CardInstance in g.players[pid].get(zone):
		if inst.data.card_name == card_name:
			assert_true(layer.point_at(fx.widget(inst)), card_name)
			layer.flush()
			await wait_process_frames(1)
			assert_eq(at(), card_name, "control: the pointer is on it")
			return
	fail_test("no " + card_name)


## What the pointer is on: a card's name, `me`, `them`, a pile, or a button's
## words.
func at() -> String:
	var here: Control = layer._listener(layer._hovered())
	var face: MiniCard = PadTable._face(here)
	if face != null:
		return face.instance.data.card_name
	for pid in 2:
		if here == fx.screen._life_buttons[pid]:
			return ["me", "them"][pid]
		if here == fx.screen._grave_icons[pid]:
			return ["my graveyard", "their graveyard"][pid]
	return (here as Button).text if here is Button else str(here)


## Everything the D-pad stops at from here, by every way from every stop, the
## Situation Bar's own buttons aside.
func stops() -> Array:
	var seen := {}
	var places := {}
	var todo: Array = [layer.pointer()]
	while not todo.is_empty() and seen.size() < 60:
		var from: Vector2 = todo.pop_back()
		for button in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
			layer._hover(from)
			pad(button, true)
			pad(button, false)
			var here: Control = layer._listener(layer._hovered())
			if here != null and not seen.has(here):
				seen[here] = true
				places[at()] = true
				todo.append(layer.pointer())
	var out := places.keys().filter(func(word: String) -> bool: return not word in ["Done", "Cancel", "Skip"])
	out.sort()
	return out


# ------------------------------------------------------------- targets --

func test_a_bolt_goes_to_the_opponent_and_the_d_pad_to_creatures_and_players() -> void:
	await open(["Lightning Bolt", "Kird Ape"])
	await on_card("Lightning Bolt")
	await a_and_wait()
	assert_eq(fx.screen.mode, DuelScreen.Mode.TARGETING, "control: it asks")
	assert_eq(at(), "them", "a spell that harms starts at the opponent")
	assert_eq(stops(), ["Air Elemental", "Grizzly Bears", "Hill Giant", "Llanowar Elves",
		"Scathe Zombies", "me", "them"], "every target, and no land, hand or phase")


func test_a_terror_goes_to_creatures_only() -> void:
	await open(["Terror", "Kird Ape"])
	await on_card("Terror")
	await a_and_wait()
	assert_eq(at(), "Air Elemental", "theirs, the first it can take")
	assert_eq(stops(), ["Air Elemental", "Grizzly Bears", "Hill Giant", "Llanowar Elves"])


func test_a_growth_starts_with_your_own() -> void:
	await open(["Giant Growth", "Kird Ape"], ["Forest", "Forest", "Grizzly Bears", "Llanowar Elves"])
	await on_card("Giant Growth")
	await a_and_wait()
	assert_true(at() in ["Grizzly Bears", "Llanowar Elves"], at())


func test_target_opponent_is_the_opponent_only() -> void:
	await open(["Jovial Evil", "Kird Ape"])
	await on_card("Jovial Evil")
	await a_and_wait()
	assert_eq(at(), "them")
	assert_eq(stops(), ["them"])


func test_a_spell_from_the_hand_to_the_stack_and_back_to_the_hand() -> void:
	await open(["Lightning Bolt", "Kird Ape"])
	await on_card("Lightning Bolt")
	await a_and_wait()
	await a_and_wait()
	assert_eq(fx.screen.mode, DuelScreen.Mode.PAYING, "control: it waits for its mana")
	assert_eq(at(), "Mountain", "the land that pays")
	await a_and_wait()
	assert_eq(fx.screen.mode, DuelScreen.Mode.NORMAL)
	assert_true(g.stack.size() == 1 or g.players[1].life == 17, "control: cast")
	assert_true(at() in ["Kird Ape", "Lightning Bolt"], "back on the hand: %s" % at())


func test_a_land_in_a_pile_is_an_answer_too() -> void:
	await open(["Stone Rain", "Kird Ape"], ["Mountain", "Mountain", "Mountain", "Grizzly Bears"])
	await on_card("Stone Rain")
	await a_and_wait()
	assert_eq(at(), "Island", "theirs first")
	assert_eq(stops(), ["Island", "Mountain"])


func test_the_hand_window_is_a_pile_as_well() -> void:
	Settings.set_value("hand_style", "stack")
	await open(["Lightning Bolt", "Kird Ape", "Terror"])
	for row in fx.screen.find_children("*", "Button", true, false):
		var face: MiniCard = PadTable._face(row)
		if face != null and face.instance.data.card_name == "Terror":
			assert_true(layer.point_at(row))
	layer.flush()
	await wait_process_frames(1)
	assert_eq(at(), "Terror", "control")
	await a_and_wait()
	assert_eq(at(), "Air Elemental")
	fx.screen._on_escape()
	await wait_seconds(0.1)
	assert_eq(at(), "Terror")


func test_cancel_gives_the_pointer_back() -> void:
	await open(["Lightning Bolt", "Kird Ape"])
	await on_card("Lightning Bolt")
	await a_and_wait()
	fx.screen._on_escape()
	await wait_seconds(0.1)
	assert_eq(at(), "Lightning Bolt")


func test_raise_dead_goes_to_the_graveyard_and_into_it() -> void:
	await open(["Raise Dead", "Kird Ape"], MINE, THEIRS, func(p: DuelPosition) -> void:
		p.add(0, DuelPosition.GRAVEYARD, "Lightning Bolt")
		p.add(0, DuelPosition.GRAVEYARD, "Craw Wurm"))
	await on_card("Raise Dead")
	await a_and_wait()
	assert_eq(at(), "my graveyard", "the pile that holds it")
	await a_and_wait()
	assert_true(fx.screen.graveyard_is_open())
	assert_eq(at(), "Craw Wurm", "the card it can take, not the Bolt")


func test_a_number_first_its_ok() -> void:
	await open(["Fireball", "Kird Ape"])
	await on_card("Fireball")
	await a_and_wait()
	assert_not_null(fx.screen._x_dialog)
	assert_eq(at(), "OK")
	fx.screen._on_escape()
	await wait_seconds(0.1)
	assert_eq(at(), "Fireball")


# --------------------------------------------------- attack and block --

func test_attackers_one_after_another_and_then_done() -> void:
	await open(["Kird Ape"])
	await on_card("Kird Ape")
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.DECLARE_ATTACKERS))
	g.awaiting_attackers = true
	fx.screen._refresh()
	await wait_seconds(0.1)
	assert_eq(fx.screen.mode, DuelScreen.Mode.ATTACKERS, "control")
	var first := at()
	assert_true(first in ["Grizzly Bears", "Llanowar Elves"], first)
	await a_and_wait()
	assert_eq(fx.screen._selected_attackers.size(), 1)
	assert_ne(at(), first, "on to the one not yet attacking")
	assert_true(at() in ["Grizzly Bears", "Llanowar Elves"], at())
	await a_and_wait()
	assert_eq(fx.screen._selected_attackers.size(), 2)
	assert_true(layer.is_on(fx.screen._pass_button), "all of them: Done is next (%s)" % at())
	assert_true(first in stops(), "and one in the combat can still be taken back")


func test_a_fireball_from_its_number_to_its_last_land() -> void:
	await open(["Fireball", "Kird Ape"], ["Mountain", "Mountain", "Mountain", "Mountain", "Grizzly Bears"])
	await on_card("Fireball")
	await a_and_wait()
	assert_eq(at(), "OK", "its number")
	fx.screen._x_spin.value = 2
	await a_and_wait()
	assert_eq(fx.screen.mode, DuelScreen.Mode.TARGETING, "control")
	assert_eq(at(), "them", "from the number's window straight to the target")
	await a_and_wait()
	if fx.screen.mode == DuelScreen.Mode.TARGETING:
		assert_eq(at(), "them", "it does not run on to another target")
		fx.screen._on_done()
		await wait_seconds(LONG)
	assert_eq(fx.screen.mode, DuelScreen.Mode.PAYING, "control")
	for i in 3:
		assert_eq(at(), "Mountain", "land %d" % i)
		await a_and_wait()
	assert_eq(fx.screen.mode, DuelScreen.Mode.NORMAL)
	assert_eq(at(), "Kird Ape", "and back to the hand")


## GitHub issue #64: the pool's colors are answers like the lands beside them,
## and come first.
func test_the_colors_of_the_pool_are_stops_while_it_asks() -> void:
	await open(["Grizzly Bears", "Kird Ape"])
	g.players[0].mana_pool.add(Mtg.ManaColor.G, 2)
	g.players[0].mana_pool.add(Mtg.ManaColor.R, 1)
	fx.screen._refresh()
	await on_card("Grizzly Bears")
	await a_and_wait()
	assert_eq(fx.screen.mode, DuelScreen.Mode.PAYING, "control: it asks")
	assert_eq(_pool_row(), [0, Mtg.ManaColor.G])
	await press(JOY_BUTTON_DPAD_DOWN)
	assert_eq(_pool_row(), [0, Mtg.ManaColor.R], "one row down")
	await a_and_wait()
	assert_eq(fx.screen.mode, DuelScreen.Mode.NORMAL, "paid with the red")
	assert_eq(g.players[0].mana_pool.amount_of(Mtg.ManaColor.G), 1)
	assert_eq(g.players[0].mana_pool.amount_of(Mtg.ManaColor.R), 0)


func _pool_row() -> Array:
	var here: Control = layer._listener(layer._hovered())
	return here.get_meta(&"pool", []) if here != null else []


## GitHub issue #67: the question put aside with the pad, the table walked, and
## the question back with B.
func test_a_question_put_aside_gives_the_table_to_the_pad() -> void:
	await open(["Kird Ape"])
	await on_card("Kird Ape")
	var asked := PlayerChoice.new(PlayerChoice.Kind.CARD, 0, "Select target creature.")
	asked.candidates.assign(g.players[1].battlefield.filter(func(i: CardInstance) -> bool: return i.is_creature()))
	g.awaiting_choice = asked
	fx.screen._build_choice_overlay(asked)
	await wait_seconds(LONG)
	assert_true(at().begins_with("1. "), "control: on the first line, %s" % at())
	var gadget := fx.screen._choice_overlay.find_child("FoldQuestion", true, false) as Button
	assert_true(layer.point_at(gadget), "the pointer reaches the arrow")
	layer.flush()
	await wait_process_frames(1)
	await a_and_wait()
	assert_true(fx.screen.question_folded())
	await on_card("Kird Ape")
	await a_and_wait()
	assert_true(fx.screen.question_folded(), "A on a card only shows it")
	assert_eq(g.awaiting_choice, asked)
	await press(JOY_BUTTON_B)
	assert_false(fx.screen.question_folded(), "B is back to the question")
	await wait_seconds(LONG)
	assert_true(at().begins_with("1. "), "on a line again: %s" % at())
	g.awaiting_choice = null


func test_damage_among_blockers() -> void:
	await open(["Kird Ape"], ["Mountain", "Hill Giant"], ["Island", "Grizzly Bears", "Scathe Zombies", "Air Elemental"])
	await on_card("Kird Ape")
	var giant: CardInstance = g.players[0].battlefield[1]
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.DECLARE_ATTACKERS))
	g.awaiting_attackers = true
	assert_eq(g.declare_attackers(0, [giant.id]), "")
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.DECLARE_BLOCKERS))
	g.awaiting_blockers = true
	assert_eq(g.declare_blockers(1, {g.players[1].battlefield[1].id: giant.id,
		g.players[1].battlefield[2].id: giant.id}), "")
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.COMBAT_DAMAGE))
	fx.screen._refresh()
	await wait_seconds(0.2)
	assert_eq(fx.screen.mode, DuelScreen.Mode.DAMAGE, "control")
	var first := at()
	assert_true(first in ["Grizzly Bears", "Scathe Zombies"], first)
	assert_eq(stops(), ["Grizzly Bears", "Scathe Zombies"], "its blockers and nobody else")


func test_the_right_stick_beside_the_hand_turns_no_list_of_the_tables() -> void:
	await open(["Kird Ape"])
	assert_true(layer.point_at(fx.screen._life_buttons[0]))
	layer.flush()
	await wait_process_frames(1)
	assert_null(PadScroll.area(layer._hovered(), 1, 1.0))


func test_blocker_then_attacker() -> void:
	await open(["Kird Ape"], MINE, THEIRS, func(p: DuelPosition) -> void: p.active_player = 1)
	await on_card("Kird Ape")
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.DECLARE_ATTACKERS))
	g.awaiting_attackers = true
	var giant := g.players[1].battlefield.filter(func(c: CardInstance) -> bool: return c.data.card_name in ["Hill Giant", "Air Elemental"])
	assert_eq(g.declare_attackers(1, giant.map(func(c: CardInstance) -> int: return c.id)), "")
	for _i in 10:
		if g.awaiting_blockers: break
		g.pass_priority(g.priority_player)
	fx.screen._refresh()
	await wait_seconds(0.1)
	assert_eq(fx.screen.mode, DuelScreen.Mode.BLOCKERS, "control")
	assert_true(at() in ["Grizzly Bears", "Llanowar Elves"], "your blocker: %s" % at())
	var mine := at()
	await a_and_wait()
	assert_eq(at(), "Hill Giant", "the attacker it can block, not the one that flies")
	await a_and_wait()
	assert_eq(fx.screen._block_map.size(), 1)
	assert_true(at() in ["Grizzly Bears", "Llanowar Elves"] and at() != mine, "the next blocker: %s" % at())


func test_a_discard_is_the_hand_only() -> void:
	await open(["Kird Ape", "Lightning Bolt", "Giant Growth", "Terror", "Craw Wurm", "Fireball",
		"Hill Giant", "Swamp", "Mountain"])
	assert_true(layer.point_at(fx.screen._life_buttons[0]))
	layer.flush()
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.CLEANUP))
	assert_true(g.awaiting_discard, "control: nine in hand")
	fx.screen._refresh()
	await wait_seconds(0.1)
	assert_eq(fx.screen.mode, DuelScreen.Mode.DISCARD, "control")
	var hand := g.players[0].hand.map(func(c: CardInstance) -> String: return c.data.card_name)
	assert_true(at() in hand, at())
	for stop in stops():
		assert_true(stop in hand or stop in ["‹", "›"] or stop.contains("Grip"), stop)
	await a_and_wait()
	assert_eq(fx.screen._discard_picks.size(), 1)


# ------------------------------------------------------------- windows --

func test_a_question_window_takes_the_pointer_and_gives_it_back() -> void:
	await open(["Kird Ape"])
	await on_card("Kird Ape")
	var choice := PlayerChoice.new(PlayerChoice.Kind.YES_NO, 0, "Which?")
	g.awaiting_choice = choice
	fx.screen._build_choice_overlay(choice)
	await wait_seconds(0.1)
	var here: Control = layer._listener(layer._hovered())
	assert_true(fx.screen._choice_overlay.is_ancestor_of(here), str(here))
	g.awaiting_choice = null
	fx.screen._close_choice_overlay()
	await wait_seconds(0.1)
	assert_eq(at(), "Kird Ape")


func test_the_pause_window_too() -> void:
	await open(["Kird Ape"])
	await on_card("Kird Ape")
	fx.screen._toggle_pause()
	await wait_seconds(0.1)
	assert_true(fx.screen._pause_menu.is_ancestor_of(layer._hovered()), at())
	fx.screen._toggle_pause()
	await wait_seconds(0.1)
	assert_eq(at(), "Kird Ape")


func test_nothing_moves_for_the_mouse() -> void:
	await open(["Lightning Bolt", "Kird Ape"])
	for inst in g.players[0].hand:
		if inst.data.card_name == "Lightning Bolt":
			await fx.click(Fixture.drawn(fx.widget(inst)).get_center())
	await wait_seconds(LONG)
	assert_eq(fx.screen.mode, DuelScreen.Mode.TARGETING, "control")
	assert_false(layer.is_awake())


func test_a_card_that_lay_under_the_window_is_not_the_answer() -> void:
	await open(["Fireball", "Kird Ape"])
	await on_card("Fireball")
	await a_and_wait()
	# The window's OK over one of your own creatures, as on an upright table.
	var bears := fx.widget(g.players[0].battlefield[4])
	fx.screen._x_dialog.position += Fixture.drawn(bears).get_center() - layer.pointer()
	layer._hover(Fixture.drawn(bears).get_center())
	await press(JOY_BUTTON_A)
	assert_eq(fx.screen.mode, DuelScreen.Mode.TARGETING, "control")
	await wait_seconds(LONG)
	assert_eq(at(), "them", "not your own Bears")
