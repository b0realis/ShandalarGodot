extends GutTest
## THE UPRIGHT TABLE'S SWITCH (campaign 2026-12-18, oport): a Duel Screen
## Options row, `Upright table:` with `Off` and `When the screen is
## upright`, off by default; what it chooses is written at once and the
## table follows it when the window closes. The arithmetic of the shared
## contract ([UprightMode]): which windows are upright, and the canvas each
## gets (125% on a 16:9 phone, 150% on a taller one).

const Fixture := preload("res://tests/support/c1218o_oport_fixture.gd")

var fx: Fixture


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	fx = Fixture.new(self)
	fx.save()


func after_each() -> void:
	await fx.restore()


func _row(dialog: Control) -> OptionButton:
	return dialog.find_child("UprightTable", true, false) as OptionButton


func test_the_row_is_in_duel_screen_options_and_off_by_default() -> void:
	var dialog := DuelScreenOptions.window()
	add_child_autofree(dialog)
	await wait_process_frames(1)
	var list := _row(dialog)
	assert_not_null(list, "Duel Screen Options has the Upright table row")
	assert_eq(list.item_count, 2)
	assert_eq(list.get_item_text(0), "Off")
	assert_eq(list.get_item_text(1), "When the screen is upright")
	assert_eq(list.selected, 0, "off by default")
	assert_eq(list.tooltip_text, UprightMode.TIP)
	var words := PackedStringArray()
	for label in dialog.find_children("*", "Label", true, false):
		words.append((label as Label).text)
	assert_true(words.has("Upright table:"), "the row's label: %s" % ", ".join(words))
	assert_eq(UprightMode.mode(), UprightMode.OFF, "nothing written by opening it")


func test_choosing_writes_the_setting_at_once() -> void:
	var dialog := DuelScreenOptions.window()
	add_child_autofree(dialog)
	await wait_process_frames(1)
	var list := _row(dialog)
	list.select(1)
	list.item_selected.emit(1)
	assert_eq(UprightMode.mode(), UprightMode.WHEN_UPRIGHT)
	assert_eq(int(Settings.get_value(UprightMode.KEY, -1)), 1)
	list.select(0)
	list.item_selected.emit(0)
	assert_eq(UprightMode.mode(), UprightMode.OFF)


func test_the_window_fits_the_rows_it_holds() -> void:
	var dialog := DuelScreenOptions.window()
	add_child_autofree(dialog)
	await wait_process_frames(2)
	var column := dialog._column as Control
	assert_true(column.get_combined_minimum_size().y + 2.0 * OriginalDialog.MARGIN <= dialog.size.y + 1.0,
		"the rows %s fit the window %s" % [column.get_combined_minimum_size(), dialog.size])


func test_turned_on_in_the_window_the_table_stands_up_as_it_closes() -> void:
	fx.switch(false)
	await fx.turn(Vector2i(720, 1280))
	await fx.open()
	assert_false(fx.screen.upright_on(), "off: sideways in an upright window")
	fx.screen._open_screen_options()
	await wait_process_frames(1)
	var list := _row(fx.screen._screen_options_dialog)
	list.select(1)
	list.item_selected.emit(1)
	fx.screen._screen_options_dialog.dismiss()
	await wait_process_frames(3)
	assert_true(fx.screen.upright_on(), "on: the table upright as the window closes")
	assert_eq(get_window().content_scale_size, UprightMode.canvas_for(Vector2i(720, 1280)))
	fx.screen._open_screen_options()
	await wait_process_frames(1)
	list = _row(fx.screen._screen_options_dialog)
	list.select(0)
	list.item_selected.emit(0)
	fx.screen._screen_options_dialog.dismiss()
	await wait_process_frames(3)
	assert_false(fx.screen.upright_on(), "off again: sideways")
	assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE)


func test_which_windows_are_upright_and_their_canvas() -> void:
	assert_false(UprightMode.is_upright_size(Vector2i(1280, 800)))
	assert_false(UprightMode.is_upright_size(Vector2i(800, 1000)), "barely taller: not upright")
	assert_true(UprightMode.is_upright_size(Vector2i(720, 1280)))
	assert_true(UprightMode.is_upright_size(Vector2i(1200, 1920)), "an upright tablet")
	assert_eq(UprightMode.canvas_for(Vector2i(720, 1280)), Vector2i(576, 1024), "16:9 at 125%")
	assert_eq(UprightMode.canvas_for(Vector2i(720, 1560)), Vector2i(480, 1040), "19.5:9 at 150%")
	assert_eq(UprightMode.canvas_for(Vector2i(1080, 1920)), Vector2i(576, 1024))
	assert_eq(UprightMode.canvas_for(Vector2i(1200, 1920)), Vector2i(576, 922))
	fx.switch(false)
	assert_false(UprightMode.wanted(Vector2i(720, 1280)), "off: never")
	fx.switch(true)
	assert_true(UprightMode.wanted(Vector2i(720, 1280)))
	assert_false(UprightMode.wanted(Vector2i(1280, 720)), "on, held sideways: sideways")


func test_a_release_waits_for_the_next_claim_or_goes_at_once() -> void:
	fx.switch(true)
	await fx.turn(Vector2i(720, 1280))
	var window := get_window()
	assert_true(UprightMode.claim(window), "control: claimed upright")
	UprightMode.release(window)
	assert_eq(window.content_scale_size, UprightMode.canvas_for(Vector2i(720, 1280)),
		"released: still upright for a moment, for the next screen's claim")
	assert_true(UprightMode.claim(window), "the next upright screen claims it")
	await get_tree().create_timer(UprightMode.RELEASE_WAIT + 0.1).timeout
	assert_eq(window.content_scale_size, UprightMode.canvas_for(Vector2i(720, 1280)),
		"a release a newer claim overtook does nothing")
	UprightMode.release(window)
	await get_tree().create_timer(UprightMode.RELEASE_WAIT + 0.1).timeout
	assert_eq(window.content_scale_size, UprightMode.LANDSCAPE, "unclaimed: sideways after the wait")
	assert_true(UprightMode.claim(window))
	UprightMode.release(window, true)
	assert_eq(window.content_scale_size, UprightMode.LANDSCAPE, "at once: sideways at once")
