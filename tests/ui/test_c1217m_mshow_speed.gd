extends GameTest
## THE REPLAY'S SPEED (campaign 2026-12-17, mshow; the owner: "Play speed
## should also be able to be controlled!"): six speeds in one box, − and +
## step it, the last one is remembered under the replay's own key, and "By
## event" (on) lets a cast or combat damage stand longer than a tap. At 8×
## every step of a long record keeps up.

func before_each() -> void:
	super.before_each()
	Settings.clear_value(MpnPlayer.SPEED_SETTING)

func after_each() -> void:
	Settings.clear_value(MpnPlayer.SPEED_SETTING)
	super.after_each()

func _document(name := "finished-game") -> Dictionary:
	return MpnCodec.parse(FileAccess.get_file_as_string("res://docs/mpn-examples/" + name + ".mpn"))

func _player(name := "finished-game") -> MpnPlayer:
	var player := MpnPlayer.new()
	add_child_autofree(player)
	player.open_document(_document(name))
	return player

func _key(code: Key) -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = true
	return key

func test_six_speeds_one_box_and_by_event_on() -> void:
	var player := _player()
	var box := player._speed_box
	var offered := []
	for i in box.item_count: offered.append(box.get_item_text(i))
	assert_eq(offered, [".25×", ".5×", "1×", "2×", "4×", "8×"])
	assert_eq(box.get_item_text(box.selected), "1×", "1× until another is chosen")
	assert_true(player.paced, "By event is on")
	assert_true(player._pace_button.button_pressed)
	await get_tree().process_frame

func test_minus_and_plus_step_the_speed_and_it_is_remembered() -> void:
	var player := _player()
	player._unhandled_key_input(_key(KEY_EQUAL))
	player._unhandled_key_input(_key(KEY_EQUAL))
	assert_eq(player.speed, 4.0)
	player._unhandled_key_input(_key(KEY_MINUS))
	assert_eq(player.speed, 2.0)
	for i in 9: player._unhandled_key_input(_key(KEY_KP_ADD))
	assert_eq(player.speed, 8.0, "no faster than 8×")
	player._speed_box.select(1)
	player._speed_box.item_selected.emit(1)
	assert_eq(player.speed, 0.5)
	assert_eq(float(Settings.get_value(MpnPlayer.SPEED_SETTING, 0.0)), 0.5, "the replay's own key")
	var next := _player()
	assert_eq(next.speed, 0.5, "the next player opens at the last speed")
	assert_eq(next._speed_box.get_item_text(next._speed_box.selected), ".5×")
	await get_tree().process_frame

func test_by_event_a_cast_stands_longer_than_a_tap() -> void:
	var player := _player()
	var cast := -1
	var tap := -1
	for i in player._count():
		if player.document.records[i].kind == "cast": cast = i
		if player.document.records[i].kind == "tap": tap = i
	assert_gt(player.step_seconds(cast), player.step_seconds(tap) * 3.0)
	player._pace_button.toggled.emit(false)
	assert_eq(player.step_seconds(cast), player.step_seconds(tap), "off: one beat each")
	assert_eq(player.step_seconds(cast), MpnPlayer.BEAT)
	player.set_speed(8.0, false)
	assert_almost_eq(player.step_seconds(cast), MpnPlayer.BEAT / 8.0, 0.0001)
	await get_tree().process_frame

func test_play_runs_on_at_the_chosen_pace() -> void:
	var player := _player()
	player.set_speed(8.0, false)
	player.toggle_play()
	assert_almost_eq(player._timer.wait_time, player.step_seconds(0), 0.0001)
	player._tick()
	assert_eq(player.cursor, 1)
	assert_almost_eq(player._timer.wait_time, player.step_seconds(1), 0.0001, "each step its own time")
	player.stop()
	await get_tree().process_frame

## At 8× a step stands 87.5 ms: the redraw of a step must keep well inside
## it on a long record (the shipped 714-record game), the table as the
## owner chose it, the log window open.
func test_every_step_of_a_long_record_keeps_up_at_8x() -> void:
	var player := _player("mandurang-and-hydra")
	player.set_speed(8.0, false)
	player.set_log(true)
	var times: Array[float] = []
	for i in range(1, player._count()):
		var began := Time.get_ticks_usec()
		player.seek(i)
		times.append((Time.get_ticks_usec() - began) / 1000.0)
	times.sort()
	var total := 0.0
	for t in times: total += t
	var mean := total / times.size()
	var p95 := times[int(times.size() * 0.95)]
	print("8x step redraw over %d steps: mean %.1f ms, median %.1f, p95 %.1f, max %.1f" % [times.size(), mean, times[times.size() / 2], p95, times[-1]])
	assert_lt(p95, MpnPlayer.BEAT / 8.0 * 1000.0, "the 95th step in a hundred keeps up")
	await get_tree().process_frame
