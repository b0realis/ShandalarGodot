extends GutTest
## "COMPUTER THINKS IN THE BACKGROUND" WHERE IT CANNOT ACT (robustness
## campaign 2026-12-16, rshell-2). In a build without threads (the browser
## game) or on a one-core machine the computer always thinks on the drawing
## thread ([method ThinkGate.available]), yet Options showed the switch
## live, and ticking it changed nothing. Now it is greyed there, its stored
## value shown and kept, and its tooltip says why — as Options' rule rows
## that cannot be chosen yet are.

var _setting_was: Variant


func before_all() -> void:
	_setting_was = Settings.get_value(ThinkGate.SETTING, true)


func after_all() -> void:
	Settings.set_value(ThinkGate.SETTING, _setting_was)


## Options, with the machine's answer [param machine] standing in for this
## machine's when it is not null.
func _options(machine: Variant = null) -> Control:
	var options: Control = load("res://game/options_screen.tscn").instantiate()
	if machine != null:
		options.set("machine_threads", machine)
	add_child_autofree(options)
	await get_tree().process_frame
	return options


func _switch(options: Control) -> CheckButton:
	return options.find_child("ComputerThread", true, false) as CheckButton


func test_where_it_cannot_act_the_switch_is_grey_and_says_why() -> void:
	for stored: bool in [true, false]:
		Settings.set_value(ThinkGate.SETTING, stored)
		var options := await _options(false)
		var check := _switch(options)
		assert_not_null(check)
		if check == null:
			return
		assert_true(check.disabled, "stored %s: greyed, as nothing it says can happen here" % stored)
		assert_eq(check.button_pressed, stored, "the stored word shown as it is")
		assert_string_contains(check.tooltip_text,
			"This option is not available here: the computer always thinks on the drawing thread.")
		assert_eq(bool(Settings.get_value(ThinkGate.SETTING, true)), stored, "and nothing written")
		options.queue_free()
		await get_tree().process_frame


func test_where_it_can_act_the_switch_is_live_as_before() -> void:
	Settings.set_value(ThinkGate.SETTING, true)
	var options := await _options(true)
	var check := _switch(options)
	assert_false(check.disabled)
	assert_false(check.tooltip_text.contains("not available here"), "no word of it")
	check.button_pressed = false
	assert_false(bool(Settings.get_value(ThinkGate.SETTING, true)), "off remembered")
	Settings.set_value(ThinkGate.SETTING, true)


func test_the_screen_asks_the_machine_as_the_duel_does() -> void:
	Settings.set_value(ThinkGate.SETTING, true)
	var options := await _options()
	var check := _switch(options)
	assert_eq(not check.disabled, ThinkGate.available(),
		"live exactly where the computer may think on a thread of its own, the switch on")
	assert_eq(bool(options.call("machine_thinks_aside")), ThinkGate.available())
