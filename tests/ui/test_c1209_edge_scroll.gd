extends GutTest
## THE EDGE OF THE SCREEN LOOKS, AND THE VIEW GLIDES BACK TO THE HERO
## (the owner, 2026-12-09: *"if user goes to the very edge of the map with
## the cursor the overworld should scroll in that direction?"*, *"Yes do
## it and as a setting"*, and *"If we are scrolled far and user/player
## start moving the hero either by mouse click or arrow buttons the view
## should smoothly return to hero no?"*). [WorldScreen._look_at_edges],
## [WorldScreen.glide_home], the options' "Edge scrolling" switch.

const SAVES := "user://adventure_tests_c1209_edge"
const TOUCH := preload("res://game/input/touch_controls.gd")
const PAD := preload("res://game/input/pad_controls.gd")

var viewport: SubViewport
var screen: WorldScreen
var _edge_was: Variant


func before_each() -> void:
	AdventurePlayer.saves_folder = SAVES
	_edge_was = Settings.get_value(WorldHud.EDGE_SETTING, true)
	Settings.set_value(WorldHud.EDGE_SETTING, true)
	var setup := AdventureSetup.new()
	setup.player_name = "Inniscor"
	setup.color = "green"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	viewport.gui_disable_input = false
	add_child_autofree(viewport)
	screen = WorldScreen.new()
	screen.record = setup.resolve({})
	viewport.add_child(screen)
	await _frames(3)
	screen.set_process(false)
	screen.player.food = 50
	_quiet_slots()
	screen.back_to_hero()


func after_each() -> void:
	Settings.set_value(WorldHud.EDGE_SETTING, _edge_was)
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## Every roaming slot held by a lair off the hero's way (nothing refills,
## nothing comes).
func _quiet_slots() -> void:
	var player := screen.player
	player.monsters = [] as Array
	for slot in WorldLairs.SLOTS:
		var tile := player.tile() + Vector2i(-4, -3 + slot)
		player.monsters.append({"slot": slot, "kind": "lair", "x": tile.x * 32 + 16, "y": tile.y * 32 + 16,
			"color": 1})
	for i in player.world.lair_respawn.size():
		player.world.lair_respawn[i] = -1000000


## The pointer moved to [param at] by [param device] (0: a mouse).
func _point(at: Vector2, device := 0) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	motion.relative = Vector2(1, 0)
	motion.device = device
	viewport.push_input(motion)


## A land tile a few steps from the hero, with a way there.
func _walkable() -> Vector2i:
	var player := screen.player
	for dx in range(0, 13):
		for dy in range(0, 13):
			var tile := player.tile() + Vector2i(dx, dy)
			if absi(dx) + absi(dy) >= 6 and screen.world.is_land(tile.x, tile.y) \
					and screen.walk.plan(tile).size() > 4:
				return tile
	return Vector2i(-1, -1)


## How far the view stands from the hero, in screen pixels.
func _off() -> float:
	var view := screen.view
	return (view.drawn_at(view.camera) - view.drawn_at(view.hero)).length()


# ---------------------------------------------------------------- the edge --

func test_the_band_reads_each_edge_and_corner() -> void:
	var size := Vector2(1280, 800)
	assert_eq(WorldScreen.edge_way(Vector2(640, 400), size), Vector2.ZERO, "the middle looks nowhere")
	assert_eq(WorldScreen.edge_way(Vector2(0, 400), size), Vector2(-1, 0), "the left edge")
	assert_eq(WorldScreen.edge_way(Vector2(1279, 400), size), Vector2(1, 0), "the right edge")
	assert_eq(WorldScreen.edge_way(Vector2(640, 0), size), Vector2(0, -1), "the top")
	assert_eq(WorldScreen.edge_way(Vector2(640, 799), size), Vector2(0, 1), "the bottom")
	assert_eq(WorldScreen.edge_way(Vector2(2, 797), size), Vector2(-1, 1), "a corner looks both ways")
	assert_eq(WorldScreen.edge_way(Vector2(WorldScreen.EDGE_BAND, 400), size), Vector2.ZERO,
		"just inside the band's end looks nowhere")
	assert_eq(WorldScreen.edge_way(Vector2(-3, 400), size), Vector2.ZERO, "off the screen looks nowhere")
	assert_eq(WorldScreen.edge_way(Vector2.INF, size), Vector2.ZERO, "no pointer yet")


func test_the_pointer_resting_at_the_edge_looks_that_way() -> void:
	var view := screen.view
	var camera := view.camera
	_point(Vector2(1279, 400))
	screen._look_at_edges(WorldScreen.EDGE_REST * 0.5)
	assert_eq(view.camera, camera, "passing through the band looks nowhere")
	screen._look_at_edges(WorldScreen.EDGE_REST * 0.6)
	assert_ne(view.camera, camera, "resting there looks")
	assert_gt(view.drawn_at(view.hero).x, 0.0, "control: the hero was on the screen")
	assert_lt(view.drawn_at(camera).x, view.feet().x, "the land slides left: the view looks right")
	var moved := view.camera
	_point(Vector2(640, 400))
	screen._look_at_edges(0.5)
	assert_eq(view.camera, moved, "back in the middle, it stops")


func test_a_corner_looks_diagonally_at_the_keys_speed() -> void:
	var view := screen.view
	_point(Vector2(1, 1))
	screen._look_at_edges(WorldScreen.EDGE_REST)
	var camera := view.camera
	screen._look_at_edges(0.1)
	var slid := view.drawn_at(camera) - view.feet()
	assert_gt(slid.x, 0.0, "the land slides right: the view looks left")
	assert_gt(slid.y, 0.0, "and down: the view looks up")
	assert_almost_eq(slid.length(), WorldScreen.LOOK_SPEED * 0.1, 0.5, "at the speed W A S D look")


func test_the_switch_turns_it_off_and_the_options_say_so() -> void:
	var hud := screen.hud
	var option := hud.find_child("Option_Edge", true, false) as Button
	assert_not_null(option, "the options hold the switch")
	(hud.buttons["Options"] as BaseButton).pressed.emit()
	assert_eq(option.text, "Edge scrolling: on", "on until switched off")
	option.pressed.emit()
	assert_eq(option.text, "Edge scrolling: off")
	assert_true(hud.options_shown(), "a switch leaves the options open")
	assert_false(WorldHud.edge_scroll_wanted(), "remembered")
	hud.close_options()
	var camera := screen.view.camera
	_point(Vector2(1279, 400))
	screen._look_at_edges(1.0)
	assert_eq(screen.view.camera, camera, "switched off, the edge looks nowhere")


func test_only_a_mouse_looks() -> void:
	var view := screen.view
	var camera := view.camera
	for device in [InputEvent.DEVICE_ID_EMULATION, TOUCH.SYNTH_DEVICE, PAD.SYNTH_DEVICE]:
		_point(Vector2(1279, 400), int(device))
		screen._look_at_edges(1.0)
		assert_eq(view.camera, camera, "a pointer of device %d does not look" % int(device))
	_point(Vector2(1279, 400))
	screen._look_at_edges(1.0)
	assert_ne(view.camera, camera, "control: the mouse does")


func test_not_with_the_pointer_out_of_the_window_or_the_focus_away() -> void:
	var view := screen.view
	var camera := view.camera
	_point(Vector2(1279, 400))
	screen.notification(Node.NOTIFICATION_WM_MOUSE_EXIT)
	screen._look_at_edges(1.0)
	assert_eq(view.camera, camera, "the pointer left the window")
	screen.notification(Node.NOTIFICATION_WM_MOUSE_ENTER)
	screen.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	screen._look_at_edges(1.0)
	assert_eq(view.camera, camera, "another program has the focus")
	screen.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	screen._look_at_edges(1.0)
	assert_ne(view.camera, camera, "control: back, it looks")


func test_not_over_a_pane_at_the_edge_nor_with_the_options_open() -> void:
	var view := screen.view
	var camera := view.camera
	var minimap := screen.hud.minimap
	assert_true(minimap.visible, "control: the small map shows")
	minimap.position = Vector2(1280 - minimap.size.x, 300)
	await _frames(1)
	_point(Vector2(1279, 300 + minimap.size.y * 0.5))
	screen._look_at_edges(1.0)
	assert_eq(view.camera, camera, "over the small map at the edge: no look")
	_point(Vector2(1279, 300 + minimap.size.y + 40))
	screen.hud.toggle_options_at(Vector2(400, 300))
	screen._look_at_edges(1.0)
	assert_eq(view.camera, camera, "the options open: no look")
	screen.hud.close_options()
	screen._look_at_edges(1.0)
	assert_ne(view.camera, camera, "control: the land beside the small map looks")


func test_not_while_the_hero_walks_nor_until_the_mouse_moves_again() -> void:
	var view := screen.view
	_point(Vector2(1279, 400))
	var target := _walkable()
	assert_gt(target.x, -1, "control: somewhere to walk")
	assert_true(screen.walk_to_tile(target), "control: walking")
	screen.advance(HeroWalk.TICK * 2)
	var camera := view.camera
	screen._look_at_edges(1.0)
	assert_eq(view.camera, camera, "the view follows the walk; the edge waits")
	for i in 400:
		if not screen.walk.is_walking():
			break
		screen.advance(0.25)
	assert_false(screen.walk.is_walking(), "control: arrived")
	camera = view.camera
	screen._look_at_edges(1.0)
	assert_eq(view.camera, camera, "the pointer left at the edge by the click does not look")
	_point(Vector2(1278, 400))
	screen._look_at_edges(1.0)
	assert_ne(view.camera, camera, "moved again, it looks")


# ------------------------------------------------------------ the glide --

func test_a_click_glides_the_view_back_from_far_away() -> void:
	var view := screen.view
	# Toward the middle of the map, so its end does not stop the look.
	var way := -1.0 if view.hero.x + view.hero.y > ShandalarWorld.TILES * 32 else 1.0
	screen.look(Vector2(4000 * way, 0))
	assert_gt(_off(), 1280.0 * WorldScreen.HOME_SCREENS, "control: looked more than a screen away")
	var target := _walkable()
	assert_true(screen.walk_to_tile(target), "control: walking")
	assert_true(screen._homing(), "the view glides back")
	assert_almost_eq(_off(), 1280.0 * WorldScreen.HOME_SCREENS, 1.0, "after a leap to a screen away")
	var start := _off()
	screen.advance(HeroWalk.TICK * 2)
	assert_ne(view.camera, Vector2(screen.player.position), "the walk does not snap it to the hero")
	screen._glide_home(WorldScreen.HOME_SECONDS * 0.25)
	var quarter := _off()
	assert_lt(quarter, start, "closer")
	assert_lt(quarter, start * 0.5, "eased out: most of the way in the first quarter")
	screen._glide_home(WorldScreen.HOME_SECONDS * 0.5)
	assert_lt(_off(), quarter, "closer still")
	screen._glide_home(WorldScreen.HOME_SECONDS)
	assert_false(screen._homing(), "there")
	assert_eq(view.camera, view.hero, "the view follows the hero again")
	screen.advance(HeroWalk.TICK * 3)
	assert_eq(view.camera, Vector2(screen.player.position), "and goes with them")


func test_a_short_look_glides_from_where_it_stands() -> void:
	var view := screen.view
	screen.look(Vector2(200, 120))
	var looked := view.camera
	screen._press_walk(KEY_RIGHT)
	assert_true(screen._homing(), "an arrow's walk glides back")
	assert_eq(view.camera, looked, "from where the view stood, no leap")
	screen._glide_home(WorldScreen.HOME_SECONDS)
	assert_eq(view.camera, view.hero, "on the hero")


func test_a_look_during_the_glide_takes_the_view_over() -> void:
	var view := screen.view
	screen.look(Vector2(300, 0))
	assert_true(screen.walk_to_tile(_walkable()), "control: walking")
	screen._glide_home(WorldScreen.HOME_SECONDS * 0.2)
	screen.look(Vector2(0, 80))
	var looked := view.camera
	screen._glide_home(WorldScreen.HOME_SECONDS * 0.2)
	assert_false(screen._homing(), "looking ends the glide")
	assert_eq(view.camera, looked, "and the view stays where it was looked")


func test_on_the_hero_already_nothing_glides() -> void:
	assert_true(screen.walk_to_tile(_walkable()), "control: walking")
	assert_false(screen._homing(), "the view was on the hero: it just follows")
	assert_eq(screen.view.camera, screen.view.hero)


func test_space_glides_back_too() -> void:
	var view := screen.view
	screen.look(Vector2(-250, 90))
	screen.stop_and_back()
	assert_true(screen._homing(), "Space glides back")
	screen._glide_home(WorldScreen.HOME_SECONDS)
	assert_eq(view.camera, view.hero, "on the hero")


func test_a_pane_over_the_world_ends_the_glide_on_the_hero() -> void:
	screen.look(Vector2(400, 0))
	assert_true(screen.walk_to_tile(_walkable()), "control: walking")
	assert_true(screen._homing(), "control: gliding")
	screen._end_glide()
	assert_false(screen._homing(), "ended")
	assert_eq(screen.view.camera, screen.view.hero, "on the hero")
