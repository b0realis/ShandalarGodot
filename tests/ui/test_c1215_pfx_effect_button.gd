extends GameTest
## THE EFFECT CARDS' BUTTON UNDER THE LARGE CARD (the owner, 2026-12-15:
## *"For the effect cards lets also have a button for them in the layout
## under the big card."*). The reserve strip's sixth button
## ([method EffectCards.button], [member DuelScreen._effect_cards_button]):
## it turns the effect cards on and off, is one state with Ctrl+I and the
## menus' `Show invisible effects`, and shows pressed while they are on.
##
## AND THE STRIP STILL FITS. Six 38px faces stand in a strip with nothing
## at its left end as they are. Beside a test duel's `Restart test` or a
## LAN table's connection badge the six close up into the width the five
## had (33px faces, 2px apart), every glyph still whole — with the 1997
## skin and without it, at 100% and at 150%.

const SCREEN := Vector2(1280, 800)

var screen: DuelScreen
var layer: Node
var _saved := {}


func before_each() -> void:
	super.before_each()
	_saved = {}
	for key in [EffectCards.TOGGLE, DuelScreenOptions.UI_SCALE_KEY, PadControls.KEY,
			Controls.SETTINGS_KEY]:
		_saved[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
	Settings.set_value(EffectCards.TOGGLE, false)
	Controls.reset()
	layer = get_tree().root.get_node_or_null("PadControls")
	get_viewport().gui_release_focus()


func after_each() -> void:
	if layer != null:
		layer.flush()
	get_viewport().gui_release_focus()
	Controls.reset()
	for key in _saved:
		if _saved[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _saved[key])
	Controls.apply()
	if layer != null:
		layer.apply_settings()
	super.after_each()
	await get_tree().process_frame


func _open(config: DuelConfig = null) -> void:
	var stage := CanvasLayer.new()
	stage.layer = 200
	add_child_autofree(stage)
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	if config != null:
		screen.config = config
	stage.add_child(screen)
	screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	screen.size = SCREEN
	await get_tree().process_frame
	await get_tree().process_frame


func _test_config() -> DuelConfig:
	var position := DuelPosition.new()
	position.add(0, DuelPosition.TABLE, "Forest")
	position.active_player = 0
	position.step = Mtg.Step.MAIN1
	return DuelConfig.hotseat_default().for_test(position, 61215)


func _six(of: DuelScreen) -> Array:
	return [of._effect_cards_button, of._no_auto_tap_button, of._screen_options_button,
		of._log_button, of._expand_button, of._arrange_button]


func _ctrl_i() -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = KEY_I
	key.ctrl_pressed = true
	key.pressed = true
	return key


## No two of [param controls] touch, all stand in one row inside the
## strip, and each holds what its face needs.
func _assert_fit(controls: Array, of: DuelScreen, what: String) -> void:
	for i in controls.size():
		var a: Rect2 = (controls[i] as Control).get_global_rect()
		for j in range(i + 1, controls.size()):
			var b: Rect2 = (controls[j] as Control).get_global_rect()
			assert_false(a.intersects(b), "%s: %s clear of %s (%s vs %s)"
				% [what, (controls[i] as Node).name, (controls[j] as Node).name, a, b])
			assert_almost_eq(a.position.y, b.position.y, 8.0, "%s: one row" % what)
	var strip := (of._qol_reserve as Control).get_global_rect()
	for c: Control in controls:
		assert_true(strip.encloses(c.get_global_rect()),
			"%s: %s inside the strip (%s in %s)" % [what, c.name, c.get_global_rect(), strip])
		var needs := c.get_combined_minimum_size()
		assert_lte(needs.x, c.size.x + 0.01, "%s: %s is as wide as its face needs" % [what, c.name])
		assert_lte(needs.y, c.size.y + 0.01, "%s: %s is as tall as its face needs" % [what, c.name])


# ------------------------------------------------------------ the button --

func test_the_button_stands_under_the_large_card_at_the_rows_left() -> void:
	await _open()
	var btn := screen._effect_cards_button
	assert_not_null(btn)
	assert_eq(btn.name, "EffectCardsButton")
	assert_eq(btn.get_parent(), screen._qol_reserve)
	assert_true(btn.toggle_mode, "on, then off")
	assert_false(btn.button_pressed, "off at first")
	assert_eq(btn.tooltip_text, "Show invisible effects (Ctrl+I)")
	assert_not_null(btn.icon, "its own picture: a small yellow card")
	assert_eq(Vector2i(btn.icon.get_size()), EffectCards.GLYPH)
	var card: Rect2 = screen._card_preview.get_global_rect()
	var rect := btn.get_global_rect()
	assert_gte(rect.position.y, card.end.y - 0.5, "under the card")
	assert_true(rect.position.x >= card.position.x - 0.5 and rect.end.x <= card.end.x + 0.5,
		"within the card's column: %s under %s" % [rect, card])
	for other: Control in _six(screen).slice(1):
		assert_lt(rect.end.x, other.get_global_rect().position.x + 0.01, "left of %s" % other.name)
		assert_eq(btn.focus_mode, other.focus_mode, "the keys treat it as they treat %s" % other.name)


func test_the_picture_is_a_small_yellow_card() -> void:
	var image := EffectCards.glyph().get_image()
	var yellow := 0
	var ink := 0
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			if c.a > 0.5 and c.r > 0.8 and c.g > 0.5 and c.b < 0.6:
				yellow += 1
			if c.a > 0.5 and c.r < 0.2 and c.g < 0.2:
				ink += 1
	assert_gt(yellow, 100, "mostly the effect cards' yellow")
	assert_gt(ink, 40, "inside an ink outline, as the strip's other glyphs are drawn")
	assert_eq(image.get_pixel(0, 0).a, 0.0, "on a clear ground")


func test_the_tip_names_the_key_bound_now() -> void:
	assert_eq(EffectCards.button_tip(), "Show invisible effects (Ctrl+I)")
	var f7 := InputEventKey.new()
	f7.keycode = KEY_F7
	f7.pressed = true
	assert_true(Controls.bind(EffectCards.ACTION, f7), "control: the rebinding took")
	assert_eq(EffectCards.button_tip(), "Show invisible effects (F7)")


func test_pressing_it_turns_the_effect_cards_on_and_off() -> void:
	await _open()
	var inst := CardInstance.new(CardRegistry.get_card("Grizzly Bears"), 96900, 0)
	screen.game._instances[inst.id] = inst
	screen.game._put_on_battlefield(inst, 0)
	screen.game.continuous.add_until_eot_pump(inst.id, 3, 3)
	screen._refresh()
	await get_tree().process_frame
	assert_eq(screen._fan_steps(inst), 0, "control: off")
	screen._effect_cards_button.button_pressed = true
	await get_tree().process_frame
	assert_true(DuelOptions.toggle(EffectCards.TOGGLE), "the button writes the switch")
	assert_eq(screen._fan_steps(inst), 1, "and the table shows the card")
	assert_not_null(screen.find_child("EffectCard0", true, false))
	screen._effect_cards_button.button_pressed = false
	await get_tree().process_frame
	assert_false(DuelOptions.toggle(EffectCards.TOGGLE))
	assert_eq(screen._fan_steps(inst), 0)


func test_it_stays_in_step_with_ctrl_i() -> void:
	await _open()
	var btn := screen._effect_cards_button
	screen._unhandled_key_input(_ctrl_i())
	assert_true(DuelOptions.toggle(EffectCards.TOGGLE), "control: the key")
	assert_true(btn.button_pressed, "the key presses the button")
	screen._unhandled_key_input(_ctrl_i())
	assert_false(btn.button_pressed, "and lets it up")
	btn.button_pressed = true
	screen._unhandled_key_input(_ctrl_i())
	assert_false(DuelOptions.toggle(EffectCards.TOGGLE), "the key turns off what the button turned on")
	assert_false(btn.button_pressed)


func test_it_stays_in_step_with_the_menus() -> void:
	await _open()
	var btn := screen._effect_cards_button
	var entry := -1
	for i in TerritoryMenu.REST.size():
		if String(TerritoryMenu.REST[i].get("toggle", "")) == EffectCards.TOGGLE:
			entry = i
	assert_gt(entry, -1, "control: the Territory menu's entry")
	btn.button_pressed = true
	screen._open_territory_menu(0, Vector2.ZERO)
	var menu := screen._territory_menu
	var at := menu.get_item_index(DuelScreen.REST_BASE + entry)
	assert_eq(menu.get_item_text(at), "Show invisible effects")
	assert_true(menu.is_item_checked(at), "the menu's tick is the button's state")
	menu.hide()
	screen._on_territory_menu_chosen(DuelScreen.REST_BASE + entry)
	assert_false(DuelOptions.toggle(EffectCards.TOGGLE), "the menu turns it off")
	assert_false(btn.button_pressed, "and the button comes up")
	screen._on_territory_menu_chosen(DuelScreen.REST_BASE + entry)
	assert_true(btn.button_pressed, "and down again")
	screen._open_territory_menu(0, Vector2.ZERO)
	assert_true(menu.is_item_checked(menu.get_item_index(DuelScreen.REST_BASE + entry)))
	menu.hide()


func test_the_choice_is_kept_between_duels() -> void:
	await _open()
	screen._effect_cards_button.button_pressed = true
	var second: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(second)
	await get_tree().process_frame
	assert_true(second._effect_cards_button.button_pressed, "the next duel opens with them shown")


func test_the_pads_d_pad_reaches_it_like_its_neighbors() -> void:
	Settings.set_value(PadControls.KEY, PadControls.ON)
	layer.apply_settings()
	await _open()
	await get_tree().process_frame
	assert_true(PadControls._listens(screen._effect_cards_button))
	layer.point_at(screen._no_auto_tap_button)
	layer.flush()
	await get_tree().process_frame
	await get_tree().process_frame
	for pressed in [true, false]:
		var jb := InputEventJoypadButton.new()
		jb.device = 0
		jb.button_index = JOY_BUTTON_DPAD_LEFT
		jb.pressed = pressed
		Input.parse_input_event(jb)
		Input.flush_buffered_events()
		layer.flush()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(get_tree().root.gui_get_hovered_control(), screen._effect_cards_button,
		"Left from the marks button lands on it")
	layer.flush()


func test_the_replay_table_hides_it_with_the_other_strip_buttons() -> void:
	# A record carries no lasting effects to show (the replay guesses none),
	# and a replay's strip buttons are stripped of their actions.
	var table: MpnDuelTable = MpnDuelTable.new()
	add_child_autofree(table)
	await get_tree().process_frame
	assert_not_null(table._effect_cards_button)
	assert_false(table._effect_cards_button.visible, "hidden like the log and Arrange")


# ---------------------------------------------------------------- the fit --

func test_six_buttons_stand_at_their_own_size_in_an_ordinary_duel() -> void:
	for scale in [1.0, 1.5]:
		DuelScreenOptions.set_ui_scale(scale)
		await _open()
		screen._apply_ui_scale()
		await get_tree().process_frame
		var what := "an ordinary duel at %d%%" % roundi(scale * 100)
		assert_false(screen._strip_is_shared(), "control: nothing at the strip's left")
		_assert_fit(_six(screen), screen, what)
		for c: Control in _six(screen):
			assert_almost_eq(c.size.x, ArrangeButton.FACE.x, 0.01, "%s: %s keeps its 38px face" % [what, c.name])
		assert_almost_eq(screen._arrange_button.get_global_rect().end.x,
			screen._qol_reserve.get_global_rect().end.x - DuelScreen.STRIP_GAP, 0.01,
			"%s: the row still ends where it did" % what)
		screen.get_parent().queue_free()
		await get_tree().process_frame


func test_six_buttons_and_a_test_duels_strip_share_one_row() -> void:
	for scale in [1.0, 1.5]:
		DuelScreenOptions.set_ui_scale(scale)
		await _open(_test_config())
		screen._apply_ui_scale()
		await get_tree().process_frame
		var what := "a test duel at %d%%" % roundi(scale * 100)
		assert_true(screen._strip_is_shared(), "control: `Restart test` stands at the left")
		var controls := _six(screen)
		var strip: Node = screen._qol_reserve.find_child("TestStrip", true, false)
		assert_not_null(strip)
		for child in strip.get_children():
			controls.append(child)
		_assert_fit(controls, screen, what)
		for c: Control in _six(screen):
			assert_almost_eq(c.size.x, DuelScreen.STRIP_TIGHT_FACE, 0.01, "%s: %s closes up" % [what, c.name])
		var sixth_left := screen._effect_cards_button.get_global_rect().position.x \
			- screen._qol_reserve.get_global_rect().position.x
		assert_almost_eq(sixth_left, CardPreview.SIZE.x - (ArrangeButton.FACE.x + DuelScreen.STRIP_GAP) * 5,
			0.01, "%s: the six take exactly the width the five had" % what)
		screen.get_parent().queue_free()
		await get_tree().process_frame


func test_a_lan_tables_badge_and_six_buttons_share_one_row() -> void:
	var referee := SgPracticeMatch.new(42)
	referee.game = g
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	advance_to_step(Mtg.Step.MAIN1)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var view := SgDuelView.new()
	view.stops.from_masks(PackedInt32Array([255, 255, 255, 255]))
	viewport.add_child(view)
	view.present({"id": "r1", "name": "Friendly duel", "seat": 1,
		"names": ["Azure Fox", "Amber Owl"], "revision": 1,
		"ready": [true, true], "connected": [true, true], "game": referee.view(1),
		"deck_names": referee.deck_names.duplicate(), "deck": {}}, true, false)
	for i in 8:
		await get_tree().process_frame
	assert_true(view._strip_is_shared(), "control: the badge stands at the left")
	assert_not_null(view._network_badge)
	# Its longest word, at the strip's label size.
	for word in ["Online", "Tournament", "Suspended", "Reconnect", "Sending…", "Offline"]:
		view._network_badge.text = word
		await get_tree().process_frame
		var controls := _six(view)
		controls.append(view._network_badge)
		_assert_fit(controls, view, "a LAN table saying %s" % word)
	view._effect_cards_button.button_pressed = true
	await get_tree().process_frame
	assert_true(DuelOptions.toggle(EffectCards.TOGGLE), "a guest's button is the guest's own switch")
	referee = null
