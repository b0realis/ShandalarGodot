extends GutTest
## THE UPRIGHT TABLE (campaign 2026-12-18, oport; the owner's layout B,
## "the thumb table"): with `Upright table:` on and the window upright the
## duel lays itself out upright — the opponent's strip, the two
## territories, your hand, the Situation Bar with a large Done where the
## thumb rests, your registers at the foot — at 720x1280, 720x1560,
## 1080x1920 and an upright tablet's 1200x1920, nothing over anything else
## and nothing off the canvas; turned sideways mid-duel every piece goes
## back where it was; and with the switch off, or the window sideways, the
## table is the one there always was.

const Fixture := preload("res://tests/support/c1218o_oport_fixture.gd")

var fx: Fixture


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	fx = Fixture.new(self)
	fx.save()


func after_each() -> void:
	await fx.restore()


## What the sideways table looks like: each piece's drawn rect and parent.
func _snapshot() -> Dictionary:
	var out := {}
	var all := fx.pieces()
	for name in all:
		out[name] = all[name]
	var s := fx.screen
	out["bar parent"] = s._situation_bar.get_parent()
	out["their territory parent"] = s._half_rows[1].get_parent().get_parent()
	out["your life parent"] = s._life_buttons[0].get_parent()
	out["fan parent"] = s._hand_rows[1].get_parent()
	out["showcase"] = Fixture.drawn(s._preview_dock)
	out["chain"] = Fixture.drawn(s._chain_box)
	out["prompt index"] = s._prompt_label.get_index()
	out["done size"] = s._pass_button.custom_minimum_size
	out["bar scale"] = s._situation_bar.scale
	return out


func test_switch_off_an_upright_window_keeps_the_sideways_table() -> void:
	fx.switch(false)
	await fx.turn(Vector2i(720, 1280))
	await fx.open()
	assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE,
		"off: the window keeps the 1280x800 design")
	assert_false(fx.screen.upright_on(), "off: no upright table")
	assert_null(fx.screen._upright, "off: the upright seat is never made")
	assert_eq(fx.screen._situation_bar.get_parent(), fx.screen, "the bar where it always was")


func test_switch_on_sideways_and_off_lay_out_the_same_table() -> void:
	fx.switch(false)
	await fx.turn(Fixture.SIDEWAYS)
	await fx.open()
	var off := _snapshot()
	fx.screen.queue_free()
	fx.stage.queue_free()
	await wait_process_frames(2)
	fx.switch(true)
	await fx.open()
	assert_false(fx.screen.upright_on(), "sideways the switch changes nothing")
	var on := _snapshot()
	for key in off:
		if typeof(off[key]) == TYPE_OBJECT:
			continue   # a new screen's own nodes
		assert_eq(on[key], off[key], "%s is where it was with the switch off" % key)


func test_upright_at_each_size_nothing_overlaps_or_leaves_the_canvas() -> void:
	fx.switch(true)
	for size in Fixture.SIZES:
		await fx.turn(size)
		await fx.open()
		assert_true(fx.screen.upright_on(), "%s: upright" % size)
		assert_eq(get_window().content_scale_size, UprightMode.canvas_for(size),
			"%s: the canvas %s" % [size, UprightMode.canvas_for(size)])
		var faults := fx.faults()
		assert_eq(faults.size(), 0, "%s: %s" % [size, "; ".join(faults)])
		var c := fx.canvas()
		var bar := Fixture.drawn(fx.screen._situation_bar)
		assert_almost_eq(bar.size.x, c.x, 1.0, "%s: the bar spans the canvas" % size)
		assert_gt(bar.position.y, c.y * 0.75, "%s: the bar at the foot, under the hand" % size)
		var hand := Fixture.drawn(fx.screen._hand_rows[1])
		assert_true(hand.end.y <= bar.position.y + 1.0, "%s: the fan above the bar" % size)
		# Done where the thumb rests, a finger large: at least 100 x 60 pixels
		# on every one of these screens (about 11 x 6.8 mm on a 6-inch phone).
		var px := fx.pixels_per_unit()
		var done := Fixture.drawn(fx.screen._pass_button)
		assert_true(done.size.x * px >= 100.0 and done.size.y * px >= 60.0,
			"%s: Done %s px" % [size, done.size * px])
		assert_true(done.position.x > c.x * 0.6, "%s: Done at the bar's right end" % size)
		assert_true(fx.reachable(fx.screen._pass_button), "%s: Done takes a finger" % size)
		for b in [fx.screen._arrange_button, fx.screen._log_button, fx.screen._screen_options_button,
				fx.screen._effect_cards_button]:
			var r := Fixture.drawn(b)
			assert_true(r.size.x * px >= 52.0 and r.size.y * px >= 42.0,
				"%s: %s %s px" % [size, b.name, r.size * px])
			assert_true(fx.reachable(b), "%s: %s takes a finger" % [size, b.name])
		fx.screen.queue_free()
		fx.stage.queue_free()
		await wait_process_frames(2)


func test_turning_mid_duel_reseats_the_table_both_ways() -> void:
	fx.switch(true)
	await fx.turn(Fixture.SIDEWAYS)
	await fx.open()
	var before := _snapshot()
	await fx.turn(Vector2i(720, 1560))
	assert_true(fx.screen.upright_on(), "turned upright mid-duel: the upright table")
	assert_eq(fx.faults().size(), 0, "; ".join(fx.faults()))
	assert_gt(Fixture.drawn(fx.screen._situation_bar).position.y, fx.canvas().y * 0.75,
		"the bar is seated upright, at the foot")
	await fx.turn(Fixture.SIDEWAYS)
	await wait_process_frames(2)
	assert_false(fx.screen.upright_on(), "turned back: sideways")
	assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE, "the 1280x800 design again")
	var after := _snapshot()
	for key in before:
		assert_eq(after[key], before[key], "%s is back where it was" % key)
	# And again, both ways: nothing is lost on the second turn.
	await fx.turn(Vector2i(720, 1280))
	assert_true(fx.screen.upright_on(), "upright again")
	assert_eq(fx.faults().size(), 0, "; ".join(fx.faults()))
	await fx.turn(Fixture.SIDEWAYS)
	await wait_process_frames(2)
	var again := _snapshot()
	for key in before:
		assert_eq(again[key], before[key], "%s is back where it was, the second time" % key)
