extends GutTest
## READING AND STEERING THE UPRIGHT TABLE (campaign 2026-12-18, oport): the
## folded Showcase rises over the half of the screen the finger is not on
## and a touch on the bare table puts it away; asked for a target, a look
## lasts while the finger rests; the phase being played stands at the bar's
## left end and a tap lays the whole Phase Bar flat over the bar, its icons
## a finger large, a run to one of them putting it away; the mini-menus'
## rows grow for a finger upright and go back sideways; past eight cards at
## 125% and past six at 150% the fan is one sliding row (campaign
## 2026-12-18, hfan: it took a second row before), and the table holds it.

const Fixture := preload("res://tests/support/c1218o_oport_fixture.gd")

var fx: Fixture


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	fx = Fixture.new(self)
	fx.save()
	fx.switch(true)
	Settings.set_value("hand_style", "fan")


func after_each() -> void:
	await fx.restore()


func _in_hand(card_name: String) -> CardInstance:
	for inst in fx.screen.game.players[0].hand:
		if inst.data.card_name == card_name:
			return inst
	return null


func _on_table(pid: int, card_name: String) -> CardInstance:
	for inst in fx.screen.game.players[pid].battlefield:
		if inst.data.card_name == card_name:
			return inst
	return null


func test_the_showcase_rises_over_the_far_half_and_folds_on_the_bare_table() -> void:
	await fx.turn(Vector2i(720, 1280))
	await fx.open()
	var s := fx.screen
	var up := s._upright
	assert_false(s._preview_dock.visible, "folded at the start")
	# A finger comes onto Shivan Dragon in the hand (the lower half).
	var dragon := fx.widget(_in_hand("Shivan Dragon"))
	fx.point(Fixture.drawn(dragon).get_center())
	await wait_process_frames(1)
	assert_true(up.showcase_up(), "a card touched raises the Showcase")
	var seam: Rect2 = up.seats["seam"]
	var showcase := Fixture.drawn(s._preview_dock)
	assert_true(showcase.end.y <= seam.position.y + 0.5, "over the far half: the top (%s)" % showcase)
	assert_true(Rect2(Vector2.ZERO, fx.canvas()).encloses(showcase), "on the canvas")
	assert_eq(s._card_preview._shown, _in_hand("Shivan Dragon"), "showing the card")
	# Put away by a touch on the bare table, then a finger on an opponent's
	# creature (the upper half): over the bottom.
	var bare := Fixture.drawn(s._half_rows[0].get_parent())
	await fx.click(Vector2(bare.position.x + 200.0, bare.position.y + 30.0))
	await wait_process_frames(2)
	assert_false(up.showcase_up(), "the bare table folds it")
	var vampire := fx.widget(_on_table(1, "Sengir Vampire"))
	fx.point(Fixture.drawn(vampire).get_center())
	await wait_process_frames(1)
	assert_true(up.showcase_up(), "raised again by the Vampire")
	showcase = Fixture.drawn(s._preview_dock)
	assert_true(showcase.position.y >= seam.position.y - 0.5, "over the far half: the bottom (%s)" % showcase)
	# A card drawn or shown by the duel itself does not raise a folded one.
	up.fold_showcase()
	fx.point(Vector2(fx.canvas().x * 0.6, fx.canvas().y - 4.0))
	await wait_process_frames(1)
	s._card_preview.show_card(_in_hand("Kird Ape"))
	assert_false(up.showcase_up(), "a card the duel shows leaves it folded")
	# Raised again, then a touch on the bare table: folded.
	fx.point(Fixture.drawn(dragon).get_center())
	await wait_process_frames(1)
	assert_true(up.showcase_up())
	var half := Fixture.drawn(s._half_rows[0].get_parent())
	await fx.click(Vector2(half.position.x + 200.0, half.position.y + 30.0))
	await wait_process_frames(2)
	assert_false(up.showcase_up(), "a touch on the bare table folds it")
	assert_false(s._preview_dock.visible)


func test_asked_for_a_target_a_look_lasts_while_the_finger_rests() -> void:
	await fx.turn(Vector2i(720, 1280))
	await fx.open()
	var s := fx.screen
	var g := s.game
	g.tap_for_mana(0, _on_table(0, "Mountain"))
	await fx.tap(fx.widget(_in_hand("Lightning Bolt")))
	assert_eq(s.mode, DuelScreen.Mode.TARGETING, "control: asked for a target")
	s._upright.fold_showcase()
	var vampire := _on_table(1, "Sengir Vampire")
	await fx.tap(fx.widget(vampire))
	await wait_process_frames(2)
	assert_false(s._upright.showcase_up(), "the release is the choice: nothing stands over the table")
	assert_false(g.stack.is_empty(), "the Bolt went at the Vampire")


func test_the_phase_being_played_and_the_bar_laid_flat() -> void:
	await fx.turn(Vector2i(720, 1560))
	await fx.open()
	var s := fx.screen
	if s._bar_holder == null:
		pass_test("no 1997 skin: no Phase Bar at all, sideways or upright")
		return
	var now := s._upright._phase_now
	assert_true(now.visible and now.texture != null, "the phase being played at the bar's left end")
	assert_true(Fixture.drawn(now).position.x < Fixture.drawn(s._prompt_label).position.x, "left of the sentence")
	assert_false(s._bar_holder.visible, "the rest behind a tap")
	await fx.tap(now)
	assert_true(s._bar_holder.visible, "a tap lays the Phase Bar flat")
	var strip := Fixture.drawn(s._bar_holder)
	assert_true(Rect2(Vector2.ZERO, fx.canvas()).encloses(strip), "on the canvas %s" % strip)
	assert_true(strip.end.y <= Fixture.drawn(s._situation_bar).position.y + 0.5, "over the bar")
	assert_true(s._phase_bar.flat, "laid flat")
	var px := fx.pixels_per_unit()
	var icon := Fixture.drawn(s._phase_bar._zones[PhaseBar.SLOTS + 6])
	assert_true(icon.size.x * px >= 52.0 and icon.size.y * px >= 52.0, "an icon a finger large: %s px" % (icon.size * px))
	assert_true(fx.reachable(s._phase_bar._zones[PhaseBar.SLOTS + 6]), "your Discard phase takes a finger")
	# A run to a phase puts the strip away.
	s._phase_bar.slot_pressed.emit(PhaseStops.Half.YOURS, 6)
	await wait_process_frames(1)
	assert_false(s._bar_holder.visible, "a run to it puts the strip away")
	# Turned sideways: the upright strip it always was.
	await fx.turn(Fixture.SIDEWAYS)
	assert_false(s._phase_bar.flat, "sideways: upright again")
	assert_true(s._bar_holder.visible)
	assert_eq(s._bar_holder.get_parent(), s._upright.landscape_root(), "back in its column")


func test_the_mini_menus_rows_grow_for_a_finger_upright_only() -> void:
	await fx.turn(Vector2i(720, 1280))
	await fx.open()
	var s := fx.screen
	assert_eq(s._card_menu.get_theme_constant("v_separation"), UprightTable.MENU_ROW_GAP, "upright: taller rows")
	await fx.turn(Fixture.SIDEWAYS)
	assert_false(s._card_menu.has_theme_constant_override("v_separation"), "sideways: the menu as it was")


func test_the_fan_slides_in_one_row_past_eight_at_125_and_past_six_at_150() -> void:
	for case in [[Vector2i(720, 1280), 8], [Vector2i(720, 1560), 6]]:
		var size: Vector2i = case[0]
		var one_row: int = case[1]
		await fx.turn(size)
		var p := Fixture.board()
		for i in one_row + 1 - Fixture.HAND.size():
			p.add(0, DuelPosition.HAND, "Grizzly Bears")
		await fx.open(p)
		var fan := fx.screen._hand_rows[1] as FanHand
		assert_eq(FanHand.row_capacity(fan.size.x), one_row, "%s: one row holds %d" % [size, one_row])
		assert_true(fan.sliding(), "%s: %d cards slide in one row (hfan)" % [size, one_row + 1])
		assert_eq(fan.custom_minimum_size.y, FanHand.ONE_ROW_HEIGHT,
			"%s: %d cards keep one row's height" % [size, one_row + 1])
		await wait_process_frames(2)
		assert_eq(fx.faults().size(), 0, "%s: %s" % [size, "; ".join(fx.faults())])
		assert_true(Fixture.drawn(fan).end.y <= Fixture.drawn(fx.screen._situation_bar).position.y + 0.5,
			"%s: the row above the bar" % size)
		fx.screen.queue_free()
		fx.stage.queue_free()
		await wait_process_frames(2)
