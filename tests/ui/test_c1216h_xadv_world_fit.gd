extends GutTest
## THE PANES OVER THE WORLD FIT THE SCREEN WITH BIG BUTTONS (the bug
## campaign of 2026-12-16, hadv-1): without the 1997 skin the world's
## options, twenty entries since "Edge scrolling", stood 851 high on an
## 800-high screen with Big buttons — "Return to main menu" cut, "Exit game"
## wholly below the screen. Now the entries' letters step down until the
## menu fits; a menu that fits keeps its letters as they were. Every pane
## over the world stands whole on a 1280 × 800 screen with Big buttons: the
## options (from the panel's button, the panel at the top and at the
## bottom, and at the pointer by the screen's corner), the keys, the hero's
## pane, the clues, the save slots (also while a name is typed), the Hall of
## Fame over them, the city list, a trader and the quit question. Run with
## and without the skin.

const SAVES := "user://adventure_tests_c1216h_xadv_fit"
const SCREEN := Vector2i(1280, 800)

## The settings these tests write, put back after each.
const WORLD_SETTINGS: Array[String] = [WorldHud.BIG_SETTING, WorldHud.BAR_SETTING, WorldHud.MINIMAP_SETTING,
	"world_pane_HeroPanel", "world_pane_HelpPanel", "world_pane_OptionsMenu"]

var viewport: SubViewport
var screen: WorldScreen


func before_each() -> void:
	for key in WORLD_SETTINGS:
		Settings.clear_value(key)


func after_each() -> void:
	for key in WORLD_SETTINGS:
		Settings.clear_value(key)
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER


func _frames(count := 3) -> void:
	for i in count:
		await get_tree().process_frame


func _make(big: bool) -> void:
	Settings.set_value(WorldHud.BIG_SETTING, big)
	AdventurePlayer.saves_folder = SAVES
	var setup := AdventureSetup.new()
	setup.player_name = "Inniscor"
	setup.color = "green"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	viewport = SubViewport.new()
	viewport.size = SCREEN
	viewport.gui_disable_input = false
	add_child_autofree(viewport)
	screen = WorldScreen.new()
	screen.record = setup.resolve({})
	viewport.add_child(screen)
	await _frames(4)


func _on_screen(rect: Rect2) -> bool:
	return Rect2(Vector2.ZERO, Vector2(SCREEN)).encloses(rect)


## The options' entries not wholly on the screen, by name and place.
func _entries_off(menu: Control) -> Array[String]:
	var off: Array[String] = []
	for entry in menu.find_children("Option_*", "Button", true, false):
		var rect := (entry as Control).get_global_rect()
		if not _on_screen(rect):
			off.append("%s %s" % [entry.name, rect])
	return off


## The options' entries' letter size, one for all.
func _entry_points(menu: Control) -> Array[int]:
	var sizes: Array[int] = []
	for entry in menu.find_children("Option_*", "Button", true, false):
		var points := (entry as Button).get_theme_font_size("font_size")
		if not points in sizes:
			sizes.append(points)
	return sizes


func _check(pane: Control, what: String) -> void:
	await _frames(10)
	assert_not_null(pane, what + ": opened")
	if pane == null or not is_instance_valid(pane):
		return
	var rect := pane.get_global_rect()
	assert_true(_on_screen(rect), "%s whole on the screen: %s" % [what, rect])


func test_the_options_fit_with_big_buttons_the_panel_at_the_top_and_bottom() -> void:
	await _make(true)
	var hud := screen.hud
	assert_true(hud.big, "Big buttons on")
	for bottom in [false, true]:
		if bottom != hud.bar_at_bottom:
			hud.place_bar(bottom, false)
		await _frames()
		hud.toggle_options()
		await _frames(8)
		assert_true(hud.options_shown(), "the options open")
		var menu := hud.get_node("OptionsMenu") as Control
		assert_true(_on_screen(menu.get_global_rect()), "the menu whole on the screen (bottom=%s): %s"
			% [bottom, menu.get_global_rect()])
		assert_eq(_entries_off(menu), [] as Array[String], "every entry on the screen (bottom=%s)" % bottom)
		assert_eq(_entry_points(menu).size(), 1, "one letter size for every entry")
		hud.close_options()
	hud.place_bar(false, false)


func test_the_options_at_the_pointer_by_the_corner_fit_with_big_buttons() -> void:
	await _make(true)
	var hud := screen.hud
	for at in [Vector2(1275, 795), Vector2(4, 4), Vector2(640, 400)]:
		hud.toggle_options_at(at)
		await _frames(2)
		assert_true(hud.options_shown(), "opened at %s" % at)
		var menu := hud.get_node("OptionsMenu") as Control
		assert_true(_on_screen(menu.get_global_rect()), "at %s the menu whole on the screen: %s"
			% [at, menu.get_global_rect()])
		assert_eq(_entries_off(menu), [] as Array[String], "at %s every entry on the screen" % at)
		hud.close_options()


## Where the menu fits at its size it keeps it: the small panel's 16
## points, and with the skin's lettering the Big panel's too.
func test_a_menu_that_fits_keeps_its_letters() -> void:
	await _make(false)
	var hud := screen.hud
	hud.toggle_options()
	await _frames(8)
	var menu := hud.get_node("OptionsMenu") as Control
	assert_eq(_entries_off(menu), [] as Array[String], "small: every entry on the screen")
	assert_eq(_entry_points(menu), [16] as Array[int], "small: the letters as they were")
	hud.close_options()
	if GameSkin.font("font_title") == null:
		return
	Settings.set_value(WorldHud.BIG_SETTING, true)
	screen.rebuild_hud()
	await _frames(4)
	hud = screen.hud
	hud.toggle_options()
	await _frames(8)
	menu = hud.get_node("OptionsMenu") as Control
	assert_eq(_entry_points(menu), [int(16 * WorldHud.BIG)] as Array[int],
		"Big with the skin's lettering: it fits, the letters as they were")


## A switch chosen keeps the menu open and whole (its words change, its
## height does not).
func test_a_switch_chosen_keeps_the_menu_whole() -> void:
	await _make(true)
	var hud := screen.hud
	hud.toggle_options()
	await _frames(8)
	var menu := hud.get_node("OptionsMenu") as Control
	var minimap := hud.minimap_shown()
	(menu.find_child("Option_Minimap", true, false) as Button).pressed.emit()
	await _frames(4)
	assert_true(hud.options_shown(), "a switch leaves the options open")
	assert_eq(_entries_off(menu), [] as Array[String], "every entry still on the screen")
	(menu.find_child("Option_Minimap", true, false) as Button).pressed.emit()
	await _frames(2)
	assert_eq(hud.minimap_shown(), minimap, "the small map as it was")
	hud.close_options()


func test_the_keys_and_the_hero_pane_and_the_clues_fit_with_big_buttons() -> void:
	await _make(true)
	var hud := screen.hud
	hud.toggle_help()
	await _check(hud.get_node("HelpPanel") as Control, "the keys")
	hud.close_panels()
	hud.toggle_hero()
	await _check(hud.get_node("HeroPanel") as Control, "the hero's pane")
	hud.close_panels()
	await _frames()
	var clues := screen.show_clues()
	await _check(clues, "the clues")
	if clues != null:
		clues.close()
	await _frames()


func test_the_save_slots_the_hall_the_city_list_a_trader_and_the_quit_question_fit() -> void:
	await _make(true)
	screen.player.cards.clear()
	for i in 10:
		screen.player.cards.append({"card": "Forest", "decks": [0]})
	var slots := screen.save_now()
	await _check(slots, "the save slots")
	if slots != null:
		slots.edit(3)
		await _check(slots, "the save slots, a name being typed")
		var hall := slots.open_hall()
		await _check(hall, "the Hall of Fame over the slots")
		if hall != null:
			hall.chosen.emit("done")
		await _frames()
		slots.done.emit()
	await _frames()
	var list := screen.show_city_list()
	await _check(list, "the city list")
	if list != null:
		list.done.emit()
	await _frames()
	var trade := screen.open_trade(CardTrade.BAZAAR)
	await _check(trade, "the Bazaar's trade")
	if trade != null:
		trade.done.emit()
	await _frames()
	var quit := screen.ask_quit()
	await _check(quit, "the quit question")
