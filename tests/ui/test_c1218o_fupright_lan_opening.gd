extends GutTest
## A LAN SEAT'S OPENING WINDOWS UPRIGHT (the bug campaign of 2026-12-18,
## hupright-7): the introduction ("Your online match") and the opening
## hand's window at a LAN seat put the match panel — the players and the
## rules — where the antes stand. Upright, on the narrow canvas of a tall
## phone, the panel stays inside the window (the rules in one column);
## turned sideways it is the desk's two columns again.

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


func _intro() -> SgDuelOpening:
	fx.stage = CanvasLayer.new()
	fx.stage.layer = 200
	add_child(fx.stage)
	var table := Control.new()
	table.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.stage.add_child(table)
	var window := SgDuelOpening.new()
	window.z_index = 260
	table.add_child(window)
	var rules := RulesOptions.new()
	rules.set_preset("fifth")
	window.build_match(DuelConfig.hotseat_default(), rules)
	window.show_introduction()
	await wait_process_frames(4)
	return window


func _grid(window: SgDuelOpening) -> GridContainer:
	return window._replaced.find_children("*", "GridContainer", true, false)[0] as GridContainer


func test_upright_the_match_panel_stays_inside_the_window() -> void:
	for size in [Vector2i(720, 1560), Vector2i(720, 1280)]:
		await fx.turn(size)
		assert_true(UprightMode.claim(get_window()), "control: the canvas is upright")
		var window := await _intro()
		var label := "%dx%d" % [size.x, size.y]
		assert_true(window.is_upright(), label + ": laid out upright")
		var canvas := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
		var dialog := Fixture.drawn(window._dialog)
		var panel := Fixture.drawn(window._replaced)
		assert_true(canvas.encloses(dialog), "%s: the window %s on the canvas %s" % [label, dialog, canvas.size])
		assert_true(dialog.grow(0.5).encloses(panel), "%s: the match panel %s inside the window %s" % [label, panel, dialog])
		var grid := _grid(window)
		assert_true(dialog.grow(0.5).encloses(Fixture.drawn(grid)), "%s: the rules inside the window" % label)
		for b in window._buttons:
			assert_true(dialog.encloses(Fixture.drawn(b)), "%s: %s in the window" % [label, b.text])
		window.queue_free()
		fx.stage.queue_free()
		fx.stage = null
		await wait_process_frames(2)


func test_turned_sideways_the_rules_stand_in_two_columns_again() -> void:
	await fx.turn(Vector2i(720, 1560))
	UprightMode.claim(get_window())
	var window := await _intro()
	assert_true(window.is_upright(), "control: upright")
	await fx.turn(Fixture.SIDEWAYS)
	UprightMode.claim(get_window())
	await wait_process_frames(2)
	assert_false(window.is_upright(), "sideways")
	assert_eq(_grid(window).columns, 2, "the desk's two columns")
	assert_eq(window.panel_rect().size, OpeningWindow.SIZE, "the desk's window")


func test_sideways_the_panel_is_as_it_was() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	UprightMode.claim(get_window())
	var window := await _intro()
	assert_false(window.is_upright(), "control: sideways")
	assert_eq(_grid(window).columns, 2, "two columns")
	assert_eq(window.panel_rect().size, OpeningWindow.SIZE)
