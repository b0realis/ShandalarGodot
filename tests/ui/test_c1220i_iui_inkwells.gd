extends GutTest
## ARCANE INK — THE INKWELLS WINDOW (campaign 2026-12-20, iui; the owner's
## pick "A, the shelf"): five wells with their balances and "Reveal a card"
## under each (greyed under 15), the booster's ink mix (an even default the
## player can change; "60 of 60"), the gifts of the time away claimed on
## opening ("While you were away …"), the collection's size as a wall of
## medals; nothing at all with the players switched off; it fits upright and
## the pad's ring stays on it.

const UPRIGHT := [Vector2i(720, 1280), Vector2i(720, 1560)]
const FINGER := 44.0

var _folder := ""
var _alice := ""
var _window_was := Vector2i.ZERO
var _canvas_was := Vector2i.ZERO
var _profiles_was: Variant = null


func before_each() -> void:
	# Player profiles is Off unless switched on (2026-12-20, fdef): On here.
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	_window_was = get_window().size
	_canvas_was = get_window().content_scale_size
	_folder = "user://c1220i_iui_inkwells_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	ArcaneInk.now_unix = 1_800_000_000
	ArcaneInk.rng = RandomNumberGenerator.new()
	ArcaneInk.rng.seed = 1220
	_alice = String(PlayerProfiles.add("Alice", "G")["profile"]["id"])


func after_each() -> void:
	get_window().size = _window_was
	get_window().content_scale_size = _canvas_was
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	ArcaneInk.now_unix = -1
	ArcaneInk.rng = null
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	get_viewport().gui_release_focus()
	_remove(ProjectSettings.globalize_path(_folder))
	await get_tree().process_frame


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame


func _host() -> Control:
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(host)
	var under := Button.new()
	under.name = "Under"
	under.text = "under"
	under.position = Vector2(4, 4)
	under.size = Vector2(80, 30)
	host.add_child(under)
	return host


func _ink(id: String) -> Dictionary:
	return ArcaneInk.of(id)["ink"]


func _canvas(size: Vector2i) -> void:
	get_window().size = size
	UprightMode._turn += 1   # as a claim: a release an earlier file left can no longer land here (2026-12-21)
	get_window().content_scale_size = UprightMode.canvas_for(size) if UprightMode.is_upright_size(size) \
		else UprightMode.LANDSCAPE
	await _frames(2)


func _button(root: Node, button_name: String) -> Button:
	return root.find_child(button_name, true, false) as Button


func _label(root: Node, label_name: String) -> Label:
	return root.find_child(label_name, true, false) as Label


# ---------------------------------------------------------- the mix --

func test_the_even_mix_spreads_sixty_capped_by_each_well() -> void:
	var mix := InkwellsWindow.even_mix({"W": 42, "U": 17, "B": 8, "R": 63, "G": 25})
	assert_eq(mix, {"W": 13, "U": 13, "B": 8, "R": 13, "G": 13}, "black gives what it has, the rest share")
	assert_eq(InkwellsWindow.even_mix({"W": 60, "U": 60, "B": 60, "R": 60, "G": 60}),
		{"W": 12, "U": 12, "B": 12, "R": 12, "G": 12})
	var short := InkwellsWindow.even_mix({"W": 10, "U": 0, "B": 0, "R": 20, "G": 5})
	assert_eq(short, {"W": 10, "U": 0, "B": 0, "R": 20, "G": 5}, "less than 60 in all: everything, and no booster")
	var one := InkwellsWindow.even_mix({"W": 0, "U": 0, "B": 0, "R": 70, "G": 0})
	assert_eq(one, {"W": 0, "U": 0, "B": 0, "R": 60, "G": 0})


# -------------------------------------------------------- the window --

func test_the_wells_their_balances_and_a_greyed_reveal_under_fifteen() -> void:
	ArcaneInk._give_ink(_alice, {"W": 42, "U": 17, "B": 8, "R": 63, "G": 25})
	var window := InkwellsWindow.open(_host(), _alice)
	await _frames(2)
	assert_not_null(window)
	assert_eq(_label(window, "Heading").text, "Alice's Inkwells")
	assert_eq(_label(window, "Count_R").text, "63")
	assert_eq(_label(window, "Count_B").text, "8")
	assert_true(_button(window, "Reveal_B").disabled, "8 black ink cannot reveal a card")
	assert_false(_button(window, "Reveal_R").disabled)
	assert_eq(_label(window, "Total").text, "60 of 60")
	assert_false(_button(window, "OpenBooster").disabled)
	assert_string_contains(_label(window, "CollectionLine").text, "a reward record, like a wall of medals")
	assert_string_contains(_label(window, "CollectionLine").text, "it never limits which decks you can play")
	window.close()


func test_the_mix_changes_by_its_steppers_and_open_needs_sixty() -> void:
	ArcaneInk._give_ink(_alice, {"W": 42, "U": 17, "B": 8, "R": 63, "G": 25})
	var window := InkwellsWindow.open(_host(), _alice)
	await _frames(2)
	assert_true(_button(window, "More_R").disabled, "at 60 of 60 nothing more goes in")
	_button(window, "Less_W").pressed.emit()
	assert_eq(_label(window, "Total").text, "59 of 60")
	assert_true(_button(window, "OpenBooster").disabled, "a booster takes 60 in all")
	_button(window, "More_R").pressed.emit()
	assert_eq(window.mix["R"], 14)
	assert_eq(window.mix["W"], 12)
	assert_false(_button(window, "OpenBooster").disabled)
	assert_true(_button(window, "More_B").disabled, "black has no more ink to give")
	_button(window, "Even").pressed.emit()
	assert_eq(window.mix, {"W": 13, "U": 13, "B": 8, "R": 13, "G": 13})
	window.close()


func test_a_reveal_spends_fifteen_and_opens_the_reveal() -> void:
	ArcaneInk._give_ink(_alice, {"R": 40})
	var host := _host()
	var window := InkwellsWindow.open(host, _alice)
	await _frames(2)
	_button(window, "Reveal_R").pressed.emit()
	await _frames(1)
	assert_eq(int(_ink(_alice)["R"]), 25)
	var stage := window.find_child("InkReveal", true, false) as InkReveal
	assert_not_null(stage, "the reveal plays over the window")
	assert_true(ArcaneInk.of(_alice)["collection"].has(stage.card_name))
	stage.skip()
	stage.close()
	await _frames(1)
	assert_eq(_label(window, "Count_R").text, "25", "the window reads the wells again")


func test_a_booster_spends_the_mix_and_opens_the_booster() -> void:
	ArcaneInk._give_ink(_alice, {"W": 20, "U": 20, "B": 20, "R": 20, "G": 20})
	var window := InkwellsWindow.open(_host(), _alice)
	await _frames(2)
	_button(window, "OpenBooster").pressed.emit()
	await _frames(1)
	assert_eq(_ink(_alice), {"W": 8, "U": 8, "B": 8, "R": 8, "G": 8})
	var stage := window.find_child("InkBooster", true, false) as InkBooster
	assert_not_null(stage)
	assert_eq(stage.cards.size(), 15)
	assert_eq(int(ArcaneInk.of(_alice)["cards"]), 15)
	stage.close()


func test_the_gifts_of_the_time_away_are_said_on_opening() -> void:
	ArcaneInk.welcome_back(_alice)   # the first visit starts the clock
	ArcaneInk.now_unix += 3 * ArcaneInk.DAY + 60
	var window := InkwellsWindow.open(_host(), _alice)
	await _frames(2)
	var gift := _label(window, "Gift")
	assert_not_null(gift)
	assert_true(gift.visible)
	assert_string_contains(gift.text, "While you were away (3 days):")
	assert_string_contains(gift.text, "ink")
	assert_string_contains(gift.text, "and a card:")
	var total := 0
	for color in ArcaneInk.COLORS: total += int(_ink(_alice)[color])
	assert_eq(total, 3 * ArcaneInk.GIFT_PER_DAY)
	window.close()
	var again := InkwellsWindow.open(_host(), _alice)
	await _frames(2)
	assert_false(_label(again, "Gift").visible, "claimed once")
	again.close()


func test_gift_words() -> void:
	assert_eq(InkwellsWindow.gift_words({"days": 0, "ink": {}, "cards": []}), "")
	assert_eq(InkwellsWindow.gift_words({"days": 1, "ink": {"G": 3}, "cards": []}),
		"While you were away (1 day): +3 green ink.")
	assert_eq(InkwellsWindow.gift_words({"days": 5, "ink": {"W": 3, "G": 6}, "cards": ["Llanowar Elves"]}),
		"While you were away (5 days): +3 white ink, +6 green ink, and a card: Llanowar Elves.")


func test_nothing_with_the_players_switched_off() -> void:
	Settings.set_value(PlayerProfiles.SETTING, false)
	assert_null(InkwellsWindow.open(_host(), _alice))
	assert_null(InkwellsWindow.open(_host(), ""), "nor for a guest")


func test_escape_closes_and_the_pad_ring_stays_on_the_window() -> void:
	ArcaneInk._give_ink(_alice, {"W": 20, "U": 20, "B": 20, "R": 40, "G": 40})
	var host := _host()
	var window := InkwellsWindow.open(host, _alice)
	await _frames(4)
	var ring := window.focus_ring()
	assert_gt(ring.size(), 8)
	for control in ring:
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			var path := control.get_focus_neighbor(side)
			assert_ne(path, NodePath(""), "%s has a neighbor on side %d" % [control.name, side])
			var next := control.get_node_or_null(path)
			assert_true(next != null and window.is_ancestor_of(next), "%s leads into the window" % control.name)
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	window._unhandled_input(escape)
	await _frames(1)
	assert_false(is_instance_valid(window) and window.is_inside_tree() and not window.is_queued_for_deletion())


func test_upright_the_window_fits_with_finger_buttons() -> void:
	ArcaneInk._give_ink(_alice, {"W": 42, "U": 17, "B": 8, "R": 63, "G": 25})
	ArcaneInk.welcome_back(_alice)
	for size in UPRIGHT:
		ArcaneInk.now_unix += 4 * ArcaneInk.DAY
		await _canvas(size)
		var host := _host()
		var window := InkwellsWindow.open(host, _alice)
		await _frames(3)
		var area := get_viewport().get_visible_rect().grow(0.5)
		for control in window.find_children("*", "Control", true, false):
			var c := control as Control
			if not c.is_visible_in_tree() or not (c is Button or c is Label): continue
			if c is Label and (c as Label).text == "": continue
			assert_true(area.encloses(c.get_global_rect()), "%s: %s %s inside %s" % [size, c.name, c.get_global_rect(), area])
			if c is Button:
				assert_gte(c.get_global_rect().size.y, FINGER - 0.5, "%s: %s a finger tall" % [size, c.name])
		window.close()
		host.queue_free()
		await _frames(1)


# --------------------------------------------------------- a test aid --

## Shift held, A and D pressed together, through the game's own input; every
## key let go again.
func _key_chord() -> void:
	for step in [[KEY_D, true], [KEY_A, true], [KEY_A, false], [KEY_D, false]]:
		var key := InputEventKey.new()
		key.keycode = step[0]
		key.physical_keycode = step[0]
		key.pressed = step[1]
		key.shift_pressed = true
		Input.parse_input_event(key)
		await _frames(1)


func test_a_key_chord_fills_each_well_by_ten() -> void:
	ArcaneInk._give_ink(_alice, {"W": 5, "R": 12})
	PlayerProfiles.set_active(_alice)
	var window := InkwellsWindow.open(_host(), _alice)
	await _frames(2)
	await _key_chord()
	assert_eq(_ink(_alice), {"W": 15, "U": 10, "B": 10, "R": 22, "G": 10}, "ten more in each well")
	assert_eq(_label(window, "Count_W").text, "15", "the window shows it at once")
	assert_eq(_label(window, "Count_G").text, "10")
	assert_false(_button(window, "Reveal_W").disabled, "15 white ink reveals a card now")
	window.close()
	await _frames(1)
	# On the title: the player playing now; nothing for the guest, nothing
	# with the players switched off.
	var title: Control = load("res://game/main.tscn").instantiate()
	add_child(title)
	await _frames(2)
	await _key_chord()
	assert_eq(int(_ink(_alice)["U"]), 20, "on the title too")
	var over := InkwellsWindow.open(title, _alice)
	await _frames(2)
	await _key_chord()
	assert_eq(int(_ink(_alice)["U"]), 30, "the window over the title takes it, once")
	assert_eq(_label(over, "Count_U").text, "30")
	over.close()
	await _frames(1)
	PlayerProfiles.set_active("")
	await _key_chord()
	assert_eq(int(_ink(_alice)["U"]), 30, "nothing for a guest")
	PlayerProfiles.set_active(_alice)
	Settings.set_value(PlayerProfiles.SETTING, false)
	await _key_chord()
	assert_eq(_ink(_alice), {"W": 35, "U": 30, "B": 30, "R": 42, "G": 30}, "nothing with the players switched off")
	title.free()
	ShellMusic.stop()
	await _frames(1)
