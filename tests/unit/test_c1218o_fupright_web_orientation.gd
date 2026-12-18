extends GutTest
## THE INSTALLED WEB APP AND THE UPRIGHT SWITCH (the bug campaign of
## 2026-12-18, hupright-4; [UprightMode]). The offline package's manifest
## holds an installed web app sideways, so the switch could never take
## effect there. The page now asks the browser to follow the sensor while
## the switch is on and an upright screen shows, and lets go afterwards
## (back to the manifest's sideways); with the switch off — and until it
## has once been on — it asks nothing at all, so the game is as it was.

var _locked_was := false


func before_each() -> void:
	_locked_was = UprightMode._web_locked


func after_each() -> void:
	UprightMode._web_locked = _locked_was


func test_switch_off_the_page_asks_nothing() -> void:
	assert_eq(UprightMode.web_orientation_script(false, false), "", "never locked: nothing to say")


func test_an_upright_screen_with_the_switch_on_asks_to_follow_the_sensor() -> void:
	var script := UprightMode.web_orientation_script(true, false)
	assert_string_contains(script, "screen.orientation")
	assert_string_contains(script, "lock('any')")
	assert_string_contains(script, ".catch(", "a browser that refuses is answered by nothing")
	assert_string_contains(script, "try {")
	assert_eq(UprightMode.web_orientation_script(true, true), script, "asked again on every claim, harmlessly")


func test_afterwards_it_lets_go() -> void:
	var script := UprightMode.web_orientation_script(false, true)
	assert_string_contains(script, "unlock()", "back to the manifest's sideways")
	assert_false(script.contains("lock('"), "never locks sideways itself")


func test_off_the_web_nothing_is_remembered_as_locked() -> void:
	UprightMode._web_locked = false
	UprightMode._follow_sensor(true)
	assert_true(UprightMode.sensor_follows)
	assert_false(UprightMode._web_locked, "a desktop or phone build asks no browser")
	UprightMode._follow_sensor(false)
	assert_false(UprightMode.sensor_follows)
