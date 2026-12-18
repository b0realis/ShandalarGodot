extends GutTest
## DUEL SCREEN OPTIONS AT EVERY UI SCALE (the bug campaign of 2026-12-18,
## hupright-10): with the `Upright table:` row in it, the window still
## holds every row without a scroll on a desk's 800 rows — at 150% too,
## where the row had tipped it into a scrolling window and left the
## "Shown on the table" rows below the fold. The switch off, the window is
## the height it was before the row came.

const Fixture := preload("res://tests/support/c1218o_oport_fixture.gd")

## The window's height before the `Upright table:` row (campaign 2026-12-15).
const HEIGHT_BEFORE := 500.0

var fx: Fixture


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	fx = Fixture.new(self)
	fx.save()
	fx.switch(false)


func after_each() -> void:
	await fx.restore()


func test_every_scale_holds_every_row_without_a_scroll() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	await fx.open()
	for scale in DuelScreenOptions.UI_SCALES:
		Settings.set_value(DuelScreenOptions.UI_SCALE_KEY, scale)
		fx.screen._open_screen_options()
		await wait_process_frames(2)
		var dialog := fx.screen._screen_options_dialog as OriginalDialog
		var label := DuelScreenOptions.scale_words(scale)
		assert_not_null(dialog, label + ": control: the window")
		assert_null(dialog.find_child("BodyScroll", true, false), label + ": nothing scrolls")
		assert_almost_eq(dialog.size.y, HEIGHT_BEFORE, 0.5, label + ": as tall as before the row came")
		var column := dialog._column as Control
		assert_true(column.get_combined_minimum_size().y + 2.0 * OriginalDialog.MARGIN <= dialog.size.y + 1.0,
			"%s: the rows %s fit the window %s" % [label, column.get_combined_minimum_size(), dialog.size])
		var canvas := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
		var drawn := Fixture.drawn(dialog)
		assert_true(canvas.grow(0.5).encloses(drawn), "%s: the window %s on the canvas" % [label, drawn])
		for node_name in ["Colorblind", "UiScale", "HoverPause", "UprightTable", "AttackAll", "TryOutMenu",
				"ManaBurnWindow", "CardCoinFlips"]:
			var row := dialog.find_child(node_name, true, false) as Control
			assert_not_null(row, "%s: %s is there" % [label, node_name])
			if row != null:
				assert_true(drawn.grow(0.5).encloses(Fixture.drawn(row)), "%s: %s inside the window" % [label, node_name])
		for b in dialog.foot_buttons():
			assert_true(drawn.encloses(Fixture.drawn(b as Control)), "%s: %s on the stone" % [label, (b as Button).text])
		dialog.dismiss()
		await wait_process_frames(2)
