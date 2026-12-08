extends GutTest
## ISSUE #26, "Cannot view map from town" (2026-12-08): *"When I'm in town,
## clicking on the world map on the top bar does nothing. Clicking on it
## should result in the world map appearing."* Inside a town M, F2 and the
## controller's map button already opened the map over the town's pane and
## brought the town back as it closed ([method WorldScreen.map_in_town]);
## the panel's Map button lay under the panes' shield and, pressed, asked
## [method WorldScreen.toggle_map], which a pane refuses. Now the button
## takes the same road while a town's own pane is on top ([method
## WorldScreen.town_on_top]) — and the Hero button, as F5 (the owner's yes
## of 2026-12-08); everything else under a pane stays as it was.
##
## Every click and key here is a real one, pushed through the viewport.

const SAVES := "user://adventure_tests_c1208i_fworld"
const WORLD_SETTINGS: Array[String] = [WorldHud.BAR_SETTING, WorldHud.MINIMAP_SETTING,
	WorldHud.QUEST_SETTING, WorldHud.GUIDES_SETTING, WorldHud.PACE_SETTING, WorldHud.BIG_SETTING,
	WorldHud.PLACES_SETTING, WorldHud.READER_SETTING, WorldHud.NAMES_SETTING,
	"world_pane_HeroPanel", "world_pane_HelpPanel", "world_pane_QuestPane", "world_pane_Minimap"]

var viewport: SubViewport
var screen: WorldScreen


func before_each() -> void:
	for key in WORLD_SETTINGS:
		Settings.clear_value(key)
	AdventurePlayer.saves_folder = SAVES
	var setup := AdventureSetup.new()
	setup.player_name = "Goya"
	setup.color = "red"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	viewport.gui_disable_input = false
	add_child_autofree(viewport)
	viewport.notification(Viewport.NOTIFICATION_VP_MOUSE_ENTER)
	screen = WorldScreen.new()
	screen.record = setup.resolve({})
	viewport.add_child(screen)
	await _frames(3)
	screen.player.monsters = [] as Array
	screen.player.sieges = AdventurePlayer.SIEGES_NONE


func after_each() -> void:
	for key in WORLD_SETTINGS:
		Settings.clear_value(key)
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


func _key(code: Key) -> void:
	var press := InputEventKey.new()
	press.keycode = code
	press.physical_keycode = code
	press.pressed = true
	viewport.push_input(press, true)
	var up := press.duplicate() as InputEventKey
	up.pressed = false
	viewport.push_input(up, true)
	await _frames(2)


func _click(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	viewport.push_input(motion, true)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		click.position = at
		click.global_position = at
		viewport.push_input(click, true)
	await _frames(2)


## The panel's button [param key] clicked where it stands.
func _click_button(key: String) -> void:
	await _click((screen.hud.buttons[key] as Control).get_global_rect().get_center())


func _map() -> WorldMap:
	return screen.find_child("Map", true, false) as WorldMap


func _site(kind: int) -> Vector2i:
	for site: Dictionary in screen.world.sites:
		if int(site["type"]) == kind:
			return Vector2i(int(site["x"]), int(site["y"]))
	return Vector2i(-1, -1)


## A town's pane up, its note set by buying food: what "as it was" checks.
func _in_town() -> VisitPane:
	screen.player.gold = 500
	var pane := screen.visit(_site(ShandalarWorld.TOWN))
	await _frames()
	pane.choose("food")
	return pane


## The town's pane is back on top, as it was.
func _town_back(pane: VisitPane, note: String, why: String) -> void:
	assert_true(is_instance_valid(pane) and not pane.is_queued_for_deletion(), why + ": the same pane")
	assert_true(pane.visible, why + ": shown")
	assert_eq(pane.process_mode, Node.PROCESS_MODE_INHERIT, why + ": awake")
	assert_eq(pane.note(), note, why + ": as it was")
	assert_true(screen.town_on_top(), why + ": the town again")
	assert_true(screen._shield.visible, why + ": the shield up under it")
	assert_true(screen.hud.resting, why + ": the panel at rest")


func test_the_panel_s_map_button_opens_the_map_over_a_town() -> void:
	var pane := await _in_town()
	var note := pane.note()
	assert_ne(note, "", "control: the town's note")
	assert_true(screen.town_on_top(), "control: the town's own pane on top")
	assert_true(screen._shield.visible, "control: the shield up")
	await _click_button("Map")
	assert_true(_map().visible, "the Map button: the map")
	assert_eq(_map().mode, WorldMap.Mode.MAIN, "the map itself")
	assert_false(pane.visible, "the town steps aside under the map")
	assert_true(is_instance_valid(pane) and not pane.is_queued_for_deletion(), "not left")
	assert_eq(screen._town_aside, "map")
	var timer := screen.player.monster_timer
	screen._process(1.0)
	assert_eq(screen.player.monster_timer, timer, "the world waits")
	await _key(KEY_ESCAPE)
	assert_false(_map().visible, "Escape closes the map")
	_town_back(pane, note, "after the map")
	# Again, closed with the map's own Done this time.
	await _click_button("Map")
	assert_true(_map().visible, "the Map button again")
	_map().closed.emit()
	await _frames()
	_town_back(pane, note, "the map's Done")


func test_m_f2_and_the_controller_still_open_it() -> void:
	var pane := await _in_town()
	var note := pane.note()
	for open_key in [KEY_M, KEY_F2]:
		await _key(open_key)
		assert_true(_map().visible, "%s: the map" % OS.get_keycode_string(open_key))
		await _key(KEY_ESCAPE)
		_town_back(pane, note, OS.get_keycode_string(open_key))
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_Y
	pad.pressed = true
	assert_eq(Controls.world_action(pad), "world_map", "control: Y is the map's button")
	viewport.push_input(pad, true)
	var up := pad.duplicate() as InputEventJoypadButton
	up.pressed = false
	viewport.push_input(up, true)
	await _frames()
	assert_true(_map().visible, "the controller's map button: the map")
	await _key(KEY_ESCAPE)
	_town_back(pane, note, "the controller")


## THE HERO BUTTON INSIDE A TOWN (the owner, after #26: as the Map button):
## the hero's pane over the town, as F5 opens it there ([method
## WorldScreen.hero_in_town]); the button again, F5, Escape or the pane's D
## close it, and the town is back awake.
func test_the_panel_s_hero_button_opens_the_hero_over_a_town() -> void:
	var pane := await _in_town()
	var note := pane.note()
	var hud := screen.hud
	await _click_button("Hero")
	assert_true(hud.hero_shown(), "the Hero button: the hero's pane")
	assert_eq(hud.hero_stats.tab, WorldHud.HERO_TAB, "on its Hero tab")
	assert_eq(screen._town_aside, "hero")
	assert_true(pane.visible, "the town stays in view under it")
	assert_eq(pane.process_mode, Node.PROCESS_MODE_DISABLED, "the town still and deaf under it")
	assert_false(screen._shield.visible, "the hero's pane takes its clicks")
	var timer := screen.player.monster_timer
	screen._process(1.0)
	assert_eq(screen.player.monster_timer, timer, "the world waits")
	await _click_button("Hero")
	assert_false(hud.hero_shown(), "the Hero button again: closed")
	_town_back(pane, note, "the Hero button again")
	for close_key in [KEY_F5, KEY_ESCAPE, KEY_D]:
		await _click_button("Hero")
		assert_true(hud.hero_shown(), "the Hero button opens it again")
		await _key(close_key)
		await _frames()
		assert_false(hud.hero_shown(), "%s: closed" % OS.get_keycode_string(close_key))
		_town_back(pane, note, OS.get_keycode_string(close_key))


func test_f5_and_the_controller_s_hero_button_still_open_it() -> void:
	var pane := await _in_town()
	var note := pane.note()
	var hud := screen.hud
	await _key(KEY_F5)
	assert_true(hud.hero_shown(), "F5: the hero's pane over the town")
	await _key(KEY_F5)
	_town_back(pane, note, "F5")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_BACK
	pad.pressed = true
	assert_eq(Controls.world_action(pad), "world_hero", "control: Back is the hero's button")
	viewport.push_input(pad, true)
	var up := pad.duplicate() as InputEventJoypadButton
	up.pressed = false
	viewport.push_input(up, true)
	await _frames()
	assert_true(hud.hero_shown(), "the controller's hero button: the hero's pane")
	await _key(KEY_ESCAPE)
	await _frames()
	_town_back(pane, note, "the controller")


## Only the Map and Hero buttons: the panel's other parts still answer
## nothing in a town, and the shield beside the buttons still takes the
## click.
func test_the_rest_of_the_panel_still_rests_in_a_town() -> void:
	var pane := await _in_town()
	var hud := screen.hud
	for key in ["Clues", "Help", "Options", "Deck"]:
		await _click_button(key)
	assert_false(hud.hero_shown() or screen.clues_shown() or hud.help_shown() or hud.options_shown(),
		"the panel's panes stay shut")
	assert_false(screen.building(), "no spellbook over it")
	assert_false(_map().visible)
	for key in ["Map", "Hero"]:
		var beside := (hud.buttons[key] as Control).get_global_rect()
		await _click(Vector2(beside.position.x - 2, beside.get_center().y))
		await _click(Vector2(beside.end.x + 2, beside.get_center().y))
	assert_false(_map().visible or hud.hero_shown(), "a click just beside the buttons is the shield's")
	assert_true(is_instance_valid(pane) and pane.visible and screen.town_on_top(), "the town as it was")
	# The handlers themselves still refuse under a pane, however reached.
	screen.toggle_map()
	assert_false(_map().visible, "toggle_map refuses under a pane")
	screen.toggle_hero()
	assert_false(hud.hero_shown(), "toggle_hero refuses under a pane")


## Nothing else that holds the screen opens the map from the button: a
## pane over the town (its shop, the saved adventures), a place that is no
## town (a castle's door), the saves over the world.
func test_other_panes_still_hold_the_map_button() -> void:
	var pane := await _in_town()
	var slots := screen.save_in_town()
	assert_not_null(slots, "control: the saves over the town")
	await _frames()
	assert_false(screen.town_on_top(), "control: the saves on top")
	await _click_button("Map")
	await _click_button("Hero")
	assert_false(_map().visible or screen.hud.hero_shown(), "not under the saves over the town")
	slots.done.emit()
	await _frames()
	assert_true(screen.town_on_top(), "control: the town again")
	pane.choose("leave")
	await _frames(3)
	var seller := screen.find_child("WorldMagicPane", true, false) as WorldMagicPane
	if seller != null:
		seller.done.emit()
		await _frames()
	assert_false(screen.modal(), "control: left the town")
	screen._shield_until = 0
	var castle := screen.visit(_site(ShandalarWorld.CASTLE))
	await _frames()
	assert_not_null(castle, "control: a castle's door")
	assert_true(screen.modal() and not screen.town_on_top(), "control: no town's own pane")
	await _click_button("Map")
	await _click_button("Hero")
	assert_false(_map().visible or screen.hud.hero_shown(), "not from a castle's door")
	castle.choose("leave")
	await _frames(3)
	screen._shield_until = 0
	var saves := screen.save_now()
	assert_not_null(saves, "control: the saves over the world")
	await _frames()
	await _click_button("Map")
	await _click_button("Hero")
	assert_false(_map().visible or screen.hud.hero_shown(), "not under the saves")
	saves.done.emit()
	await _frames()
	screen._shield_until = 0
	await _frames()
	await _click_button("Map")
	assert_true(_map().visible, "control: on the world the button opens the map, as ever")
