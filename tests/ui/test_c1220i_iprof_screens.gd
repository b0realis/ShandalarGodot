extends GutTest
## THE "PLAYER PROFILES" SWITCH ON SCREEN (campaign 2026-12-20, iprof; the
## owner: "a setting at the top of our settings: Enable player profiles
## on/off with explanation. Off stays as was previously normal game").
## Options' top row and its words, Off unless switched on (the owner,
## 2026-12-20: "only make off the default!"; fdef); Off, the title's corner and Magic
## Battle's seats stand where they stood before the players (0.70.33, where
## the players were the only change: the same screen with the strip, the
## player buttons and their notes taken out), no player filter in Past
## Games; the LAN lobby never has a player button ("LAN out of profiles");
## held upright, Options (sideways by the upright ruling) still holds the
## row. Runs with and without the skin.

const PHONE := Vector2i(720, 1280)
const EXPLANATION := "Each player keeps a record of their own and Arcane Ink: duels earn ink, and ink discovers cards for a collection, all without the Shandalar adventure.\nOff: no players, no records and no ink; everyone plays as a guest. Nothing is deleted: On brings it all back."

var _folder := ""
var _records := ""
var _alice := ""
var _bob := ""
var _switch_was: Variant = null
var _upright_was: Variant = null
var _window_was: Vector2i
var _canvas_was: Vector2i


func before_each() -> void:
	_switch_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	_upright_was = Settings.get_value(UprightMode.KEY, null) if Settings.has_value(UprightMode.KEY) else null
	_window_was = get_window().size
	_canvas_was = get_window().content_scale_size
	# Off unless switched on (fdef): each control below is On, switched on.
	Settings.set_value(PlayerProfiles.SETTING, true)
	_folder = "user://c1220i_iprof_screens_" + Crypto.new().generate_random_bytes(6).hex_encode()
	_records = ProjectSettings.globalize_path(_folder.path_join("records"))
	DirAccess.make_dir_recursive_absolute(_records)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	SetupScreen.forget_choices()
	_alice = String(PlayerProfiles.add("Alice", "U")["profile"]["id"])
	_bob = String(PlayerProfiles.add("Bob", "R")["profile"]["id"])


func after_each() -> void:
	for popup in get_tree().get_nodes_in_group(UiChrome.POPUP_GROUP): popup.queue_free()
	_put_back(PlayerProfiles.SETTING, _switch_was)
	_put_back(UprightMode.KEY, _upright_was)
	get_window().size = _window_was
	get_window().content_scale_size = _canvas_was
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	SetupScreen.forget_choices()
	_remove(ProjectSettings.globalize_path(_folder))
	await get_tree().process_frame


func _put_back(key: String, value: Variant) -> void:
	if value == null: Settings.clear_value(key)
	else: Settings.set_value(key, value)


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _frames(count: int) -> void:
	for i in count: await get_tree().process_frame


## [param screen] (an upright-capable one) freed, and its release of the
## window let run out here ([constant UprightMode.RELEASE_WAIT]), so no
## wait of ours ends inside a later test.
func _let_go(screen: Node) -> void:
	screen.queue_free()
	await get_tree().create_timer(UprightMode.RELEASE_WAIT + 0.1).timeout


## Every child of [param box]: `[its class and name, its rect on screen]`.
static func _places(box: Node) -> Array:
	var out: Array = []
	for child in box.get_children():
		if child is Control and (child as Control).visible:
			out.append(["%s %s" % [child.get_class(), String(child.name).left(20) if not String(child.name).begins_with("@") else ""],
				(child as Control).get_global_rect()])
	return out


func _assert_same_places(now: Array, before: Array, what: String) -> void:
	assert_eq(now.size(), before.size(), "%s: as many rows" % what)
	for i in mini(now.size(), before.size()):
		assert_eq(now[i][0], before[i][0], "%s: row %d is the same" % [what, i])
		var a: Rect2 = now[i][1]
		var b: Rect2 = before[i][1]
		assert_true(a.position.is_equal_approx(b.position) and a.size.is_equal_approx(b.size),
			"%s: %s stands where it stood (%s, was %s)" % [what, now[i][0], a, b])


# ------------------------------------------------------- the Options row --

func test_the_options_top_row_is_player_profiles_off_unless_switched_on() -> void:
	Settings.clear_value(PlayerProfiles.SETTING)
	var options: Control = load("res://game/options_screen.tscn").instantiate()
	add_child_autofree(options)
	await _frames(1)
	var switch := options.find_child("PlayerProfilesSwitch", true, false) as CheckButton
	assert_not_null(switch, "a switch on the Options screen")
	if switch == null:
		return
	assert_eq(switch.text, "Player profiles")
	assert_false(switch.button_pressed, "Off, the default")
	assert_false(Settings.has_value(PlayerProfiles.SETTING), "showing it writes nothing")
	var rows := switch.get_parent().get_children()
	var first_control := -1
	for i in rows.size():
		if rows[i] is BaseButton or rows[i] is HBoxContainer or rows[i] is Range:
			first_control = i
			break
	assert_eq(first_control, rows.find(switch), "the top row: the first control under the title")
	var display := -1
	for i in rows.size():
		if rows[i] is Label and (rows[i] as Label).text == "Display:": display = i
	assert_true(display > rows.find(switch), "above Display:")
	assert_string_contains(switch.tooltip_text, "Player button")
	var explanation := rows[rows.find(switch) + 1] as Label
	assert_not_null(explanation, "its explanation right under it")
	if explanation != null:
		assert_eq(explanation.text, EXPLANATION)
		assert_eq(explanation.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART)
	assert_true(switch.has_focus(), "the keys and a pad start on the top row")
	switch.button_pressed = true
	assert_true(PlayerProfiles.enabled(), "On, at once")
	Settings.reload_file()
	assert_true(PlayerProfiles.enabled(), "and read back from the file")
	switch.button_pressed = false
	assert_false(PlayerProfiles.enabled(), "Off again")
	Settings.reload_file()
	assert_false(PlayerProfiles.enabled(), "and read back from the file")


# ------------------------------------------------------------ the title --

func test_off_the_titles_corner_is_as_before_the_players() -> void:
	var title: Control = load("res://game/main.tscn").instantiate()
	add_child_autofree(title)
	await _frames(2)
	var corner := title.get_node("CatalogueCorner")
	var strip := get_tree().get_first_node_in_group(ProfileStrip.GROUP) as Control
	assert_not_null(strip, "control: On, the strip is there")
	# 0.70.33: the same corner without the strip.
	if strip != null:
		strip.get_parent().remove_child(strip)
		strip.free()
	await _frames(2)
	var before := _places(corner)
	var corner_was := (corner as Control).get_global_rect()
	await _let_go(title)
	Settings.set_value(PlayerProfiles.SETTING, false)
	var off: Control = load("res://game/main.tscn").instantiate()
	add_child_autofree(off)
	await _frames(2)
	assert_null(get_tree().get_first_node_in_group(ProfileStrip.GROUP), "Off: no Player button on the title")
	assert_eq(off.find_children("*", "ProfileStrip", true, false).size(), 0)
	var now_corner := off.get_node("CatalogueCorner") as Control
	_assert_same_places(_places(now_corner), before, "the title's corner")
	assert_true(now_corner.get_global_rect().position.is_equal_approx(corner_was.position)
		and now_corner.get_global_rect().size.is_equal_approx(corner_was.size),
		"the corner itself (%s, was %s)" % [now_corner.get_global_rect(), corner_was])
	await _let_go(off)


# ----------------------------------------------------------- Magic Battle --

## Every row of Magic Battle's panel and seats, in order.
static func _battle_places(screen: SetupScreen) -> Array:
	var out := _places(screen._panel_content)
	for box in screen._seat_boxes: out.append_array(_places(box))
	return out


func test_off_magic_battle_is_as_before_the_players() -> void:
	PlayerProfiles.set_active(_alice)
	var screen: SetupScreen = load("res://game/setup_screen.tscn").instantiate()
	add_child_autofree(screen)
	await _frames(2)
	assert_eq(screen._name_edits[0].text, "Alice", "control: On, the player playing now sits in Seat 1")
	assert_eq(screen._profile_buttons.size(), 2, "control: On, a player button by each name")
	# 0.70.33: each name field alone in its seat, where its row was.
	for pid in 2:
		var field: LineEdit = screen._name_edits[pid]
		var row := field.get_parent().get_parent()
		var box: Node = screen._seat_boxes[pid]
		assert_eq(row.get_parent(), box, "control: the row is the seat's")
		var at := row.get_index()
		field.get_parent().remove_child(field)
		box.add_child(field)
		box.move_child(field, at)
		box.remove_child(row)
		row.free()
	await _frames(2)
	var before := _battle_places(screen)
	await _let_go(screen)
	SetupScreen.forget_choices()
	Settings.set_value(PlayerProfiles.SETTING, false)
	var off: SetupScreen = load("res://game/setup_screen.tscn").instantiate()
	add_child_autofree(off)
	await _frames(2)
	for name in ["NameRow", "PlayerButton", "PlayerNote"]:
		assert_null(off.find_child(name, true, false), "Off: no %s" % name)
	assert_eq(off._profile_buttons.size(), 0)
	assert_eq(off._name_edits[0].text, "Player 1", "Off: the player chosen on the title does not sit down")
	for pid in 2:
		var field: LineEdit = off._name_edits[pid]
		assert_eq(field.get_parent(), off._seat_boxes[pid], "the field in its seat, as before")
		var label := field.get_parent().get_child(field.get_index() - 1) as Label
		assert_true(label != null and label.text == "Name:", "under its Name: label")
	_assert_same_places(_battle_places(off), before, "Magic Battle")
	off._apply_mode(SetupScreen.BattleMode.HOTSEAT)
	off._name_edits[0].text = "Alice"
	off._name_edits[1].text = "Alice"
	off._seed_edit.text = "7"
	assert_not_null(off._build_config(), "Off: two seats named alike play, as before")
	await _let_go(off)


# ------------------------------------------------------------ Past Games --

func test_off_past_games_has_no_player_filter() -> void:
	var past := PastGamesScreen.new()
	past.archive_directory = _records
	add_child_autofree(past)
	await _frames(1)
	assert_true(past._player_filter.visible, "control: On, with players, the filter shows")
	Settings.set_value(PlayerProfiles.SETTING, false)
	past.show_player(_alice)
	assert_eq(past.player_filter, "", "Off: everyone's games")
	assert_false(past._player_filter.visible, "Off: no filter")
	past.refresh()
	assert_false(past._player_filter.visible, "still none after a refresh")


# ------------------------------------------------------------ the LAN lobby --

func test_the_lan_lobby_has_no_player_button() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 600)
	add_child_autofree(viewport)
	var lobby := SgLobby.new()
	viewport.add_child(lobby)
	await _frames(1)
	lobby._show_page("identity")
	assert_eq(lobby.find_children("*", "ProfileSeatButton", true, false).size(), 0, "no player button")
	assert_null(lobby.find_child("PlayerButton", true, false))
	assert_null(lobby.find_child("PlayerNote", true, false), "nor its note")
	var row := lobby._nickname.get_parent()
	var parts: Array = []
	for child in row.get_children(): parts.append(child.get_class())
	assert_eq(parts, ["LineEdit", "Button"], "the name and Generate name, as before the players")
	lobby._nickname.text = "Alice"
	await _frames(1)
	assert_eq(lobby.find_children("*", "Label", true, false).filter(func(label: Label) -> bool:
		return label.text.begins_with("Counted for")).size(), 0, "a player's name is counted for nobody")


# ----------------------------------------------------------------- upright --

func test_upright_options_holds_the_row() -> void:
	UprightMode.set_mode(UprightMode.WHEN_UPRIGHT)
	get_window().size = PHONE
	get_window().content_scale_size = UprightMode.LANDSCAPE
	await _frames(1)
	var options: Control = load("res://game/options_screen.tscn").instantiate()
	add_child_autofree(options)
	await _frames(2)
	assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE, "Options stays sideways")
	var switch := options.find_child("PlayerProfilesSwitch", true, false) as Control
	assert_not_null(switch)
	if switch == null:
		return
	var explanation := switch.get_parent().get_child(switch.get_index() + 1) as Control
	var scroll := switch.get_parent().get_parent() as Control
	var room := scroll.get_global_rect().grow(0.5)
	assert_true(room.encloses(switch.get_global_rect()), "the switch on the panel")
	assert_true(room.position.x <= explanation.get_global_rect().position.x
		and explanation.get_global_rect().end.x <= room.end.x, "its explanation wraps inside the panel")
	assert_true((switch.get_parent() as Control).get_combined_minimum_size().x <= scroll.size.x + 0.5,
		"nothing widens the list")
