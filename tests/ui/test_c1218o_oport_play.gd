extends GutTest
## A DUEL PLAYED THROUGH THE UPRIGHT TABLE (campaign 2026-12-18, oport):
## every move a finger on the table as it stands upright — a land tapped,
## a spell cast from the hand at a creature over the seam, Done, an attack
## whose Combat window opens across the seam, a block, the X window's
## question, the opponent beaten and the End of Duel window — each window
## on the canvas, its buttons a finger tall and reached.

const Fixture := preload("res://tests/support/c1218o_oport_fixture.gd")

var fx: Fixture


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	fx = Fixture.new(self)
	fx.save()
	fx.switch(true)


func after_each() -> void:
	await fx.restore()


func _position() -> DuelPosition:
	var p := DuelPosition.new()
	for n in ["Mountain", "Mountain", "Mountain", "Mountain", "Mountain", "Grizzly Bears", "Hill Giant"]:
		p.add(0, DuelPosition.TABLE, n)
	for n in ["Lightning Bolt", "Fireball", "Giant Growth"]:
		p.add(0, DuelPosition.HAND, n)
	for n in ["Swamp", "Scathe Zombies", "Gray Ogre"]:
		p.add(1, DuelPosition.TABLE, n)
	p.add(1, DuelPosition.HAND, "Swamp")
	p.active_player = 0
	p.step = Mtg.Step.MAIN1
	return p


func _find(pid: int, card_name: String, zone := "battlefield") -> CardInstance:
	for inst in fx.screen.game.players[pid].get(zone):
		if inst.data.card_name == card_name:
			return inst
	return null


func _summon(card_name: String, pid: int) -> CardInstance:
	var g := fx.screen.game
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, pid)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	g._put_on_battlefield(inst, pid)
	inst.summoning_sick = false
	fx.screen._refresh()
	return inst


func _on_canvas(control: Control, what: String) -> void:
	var r := Fixture.drawn(control)
	assert_true(Rect2(Vector2.ZERO, fx.canvas()).grow(0.5).encloses(r),
		"%s %s on the canvas %s" % [what, r, fx.canvas()])


func _finger_buttons(dialog: OriginalDialog, what: String) -> void:
	for b in dialog.foot_buttons():
		var r := Fixture.drawn(b as Control)
		assert_true(r.size.y >= UprightTable.DIALOG_BUTTON_H * dialog.scale.y - 0.5,
			"%s: %s is a finger tall (%s)" % [what, (b as Button).text, r.size])
		assert_true(fx.reachable(b as Control), "%s: %s takes a finger" % [what, (b as Button).text])


func test_cast_attack_block_ask_and_win_through_the_upright_table() -> void:
	Settings.set_value("hand_style", "fan")
	await fx.turn(Vector2i(720, 1280))
	await fx.open(_position())
	var s := fx.screen
	var g := s.game
	assert_true(s.upright_on(), "upright")
	s._ai_pending = true   # the computer waits on the test
	# CAST: a Mountain tapped, Lightning Bolt from the fan at the Scathe
	# Zombies over the seam.
	var zombies := _find(1, "Scathe Zombies")
	await fx.tap(fx.widget(_find(0, "Mountain")))
	assert_eq(g.players[0].mana_pool.total_of(Mtg.ManaColor.R), 1, "the land tapped by a finger")
	await fx.tap(fx.widget(_find(0, "Lightning Bolt", "hand")))
	assert_eq(s.mode, DuelScreen.Mode.TARGETING, "the Bolt asks for its target")
	await fx.tap(fx.widget(zombies))
	assert_false(g.stack.is_empty(), "the Bolt is on the Spell Chain")
	_on_canvas(s._chain_box, "the Spell Chain's column")
	await fx.tap(s._pass_button)
	await fx.drive(func() -> bool: return g.stack.is_empty())
	assert_true(g.players[1].graveyard.has(zombies), "the Bolt resolved: the Zombies are dead")
	# THE X WINDOW: Fireball asks how much.
	await fx.tap(fx.widget(_find(0, "Fireball", "hand")))
	assert_not_null(s._x_dialog, "the X window is up")
	if s._x_dialog != null:
		_on_canvas(s._x_dialog, "the X window")
		_finger_buttons(s._x_dialog, "the X window")
		s._on_escape()
		await wait_process_frames(1)
	s._on_escape()
	await wait_process_frames(2)
	assert_eq(s.mode, DuelScreen.Mode.NORMAL, "the Fireball put back")
	# ATTACK: to the declaration; the Grizzly Bears join by a finger, and the
	# Combat window opens across the seam, clear of the bar.
	g._probing = true
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.DECLARE_ATTACKERS))
	g.awaiting_attackers = true
	g._probing = false
	s._refresh()
	await wait_process_frames(1)
	assert_eq(s.mode, DuelScreen.Mode.ATTACKERS)
	var bears := _find(0, "Grizzly Bears")
	await fx.tap(fx.widget(bears))
	await wait_process_frames(1)
	assert_true(s._combat_window.visible, "the Combat window opened")
	var window := Fixture.drawn(s._combat_window)
	_on_canvas(s._combat_window, "the Combat window")
	var seam: Rect2 = s._upright.seats["seam"]
	assert_true(window.position.y < seam.position.y and window.end.y > seam.position.y,
		"the Combat window lies across the seam (%s, seam %s)" % [window, seam.position.y])
	assert_false(window.intersects(Fixture.drawn(s._situation_bar)), "and clear of the bar")
	await fx.tap(s._pass_button)
	await fx.drive(func() -> bool: return not g.awaiting_attackers)
	assert_true(g.combat.attackers.has(bears.id), "Done sent the attack")
	await fx.drive(func() -> bool: return g.current_step() == Mtg.Step.MAIN2 or g.current_step() == Mtg.Step.END, 120)
	# BLOCK: the opponent's Gray Ogre attacks; a finger on the Hill Giant,
	# then on the Ogre in the Combat window, and Done.
	var ogre := _summon("Gray Ogre", 1)   # whatever the first fight left
	g._probing = true
	g.active_player = 1
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.DECLARE_ATTACKERS))
	g.awaiting_attackers = true
	g._probing = false
	assert_eq(g.declare_attackers(1, [ogre.id]), "", "control: the Ogre attacks")
	for _i in 10:
		if g.awaiting_blockers: break
		g.pass_priority(g.priority_player)
	s._refresh()
	await wait_process_frames(1)
	assert_eq(s.mode, DuelScreen.Mode.BLOCKERS, "asked for blocks")
	var giant := _summon("Hill Giant", 0)
	await fx.tap(fx.widget(giant))
	await fx.tap(fx.widget(ogre))
	var against: Variant = s._block_map.get(giant.id)
	assert_true(str(against) == str(ogre.id) or (against is Array and (against as Array).has(ogre.id)),
		"the Giant blocks the Ogre, by a finger (%s)" % str(s._block_map))
	await fx.tap(s._pass_button)
	assert_true(g.combat.blocks.has(giant.id), "Done declared the block")
	# THE END OF DUEL WINDOW.
	g.players[1].life = 0
	g.check_state_based_actions()
	s._show_result_window("You won!")
	await wait_process_frames(2)
	assert_not_null(s._over_dialog, "the End of Duel window")
	_on_canvas(s._over_dialog, "the End of Duel window")
	_finger_buttons(s._over_dialog, "the End of Duel window")


func test_a_question_window_is_drawn_to_the_canvas_not_cut_to_it() -> void:
	await fx.turn(Vector2i(720, 1560))
	var p := Fixture.board()
	p.add(0, DuelPosition.TABLE, "Swamp")
	p.add(0, DuelPosition.HAND, "Demonic Tutor")
	for n in ["Serra Angel", "Shivan Dragon", "Ancestral Recall"]:
		p.add(0, DuelPosition.LIBRARY_TOP, n)
	await fx.open(p)
	var s := fx.screen
	var g := s.game
	for land in ["Swamp", "Forest"]:
		g.tap_for_mana(0, _find(0, land))
	assert_eq(g.cast_spell(0, _find(0, "Demonic Tutor", "hand"), []), "", "control: the Tutor is cast")
	for _i in 6:
		if g.awaiting_choice != null:
			break
		g.pass_priority(g.priority_player)
	assert_not_null(g.awaiting_choice, "control: the Tutor asks")
	# Headless, the screen leaves a question to the test: built as the
	# screen builds it ([method DuelScreen._open_choice_overlay]).
	s._build_choice_overlay(g.awaiting_choice)
	await wait_process_frames(2)
	assert_not_null(s._choice_overlay, "control: the question is up")
	var dialog: OriginalDialog = null
	for child in s._choice_overlay.get_children():
		if child is OriginalDialog:
			dialog = child
	assert_eq(dialog.size.x, 552.0, "the window keeps its own width: its lines are set for it")
	_on_canvas(dialog, "the question window")
	assert_lt(dialog.scale.x, 1.0, "drawn smaller to the 480-unit canvas")


## GitHub issue #64: the pool asks for a color, its cell framed, and a finger
## on the cell gives the mana.
func test_a_finger_gives_a_color_of_the_pool() -> void:
	await fx.turn(Vector2i(800, 1280))
	var s := await fx.open(_position())
	s.game.players[0].mana_pool.add(Mtg.ManaColor.G, 2)
	s.game.players[0].mana_pool.add(Mtg.ManaColor.R, 2)
	var bears := CardInstance.new(CardRegistry.get_card("Grizzly Bears"), s.game._next_instance_id, 0)
	s.game._next_instance_id += 1
	s.game._instances[bears.id] = bears
	bears.zone = Mtg.Zone.HAND
	s.game.players[0].hand.append(bears)
	s._refresh()
	s._on_card_clicked(bears)
	assert_eq(s.mode, DuelScreen.Mode.PAYING, "control: it asks")
	await wait_process_frames(2)
	var lit := s._pool_frames.filter(func(f: Panel) -> bool: return f.is_visible_in_tree())
	assert_eq(lit.map(func(f: Panel) -> Array: return f.get_meta(&"pool")),
		[[0, Mtg.ManaColor.G], [0, Mtg.ManaColor.R]], "the two cells of the flat pool, once each")
	_on_canvas(lit[1], "the red cell")
	for pressed: bool in [true, false]:
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = pressed
		mb.position = Fixture.drawn(lit[1]).get_center()
		mb.global_position = mb.position
		s.get_viewport().push_input(mb, true)
	await wait_process_frames(2)
	assert_eq(bears.zone, Mtg.Zone.STACK, "the red paid")
	assert_eq(s.game.players[0].mana_pool.amount_of(Mtg.ManaColor.G), 1)
	assert_eq(s.game.players[0].mana_pool.amount_of(Mtg.ManaColor.R), 1)
