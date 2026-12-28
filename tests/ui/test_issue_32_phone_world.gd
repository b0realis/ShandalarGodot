extends GutTest
## ISSUE #32, "QoL and Issues" (28 December 2026, a player on a fold phone):
## the adventure's screens under a finger.
##  - 3: *"When in a town, the panel … becomes unresponsive"*: with Big
##    buttons on a near-square screen Map and Hero lay past the row's end and
##    the arrows that bring them in under the panes' shield; at 1280 × 800
##    the town's pane stood over them. Now the arrows answer, the pane stands
##    beside the panel, and the town has a Save of its own.
##  - 4: the trader's amulets as pictures with their counts, and
##    "Affordable": only the cards they pay for.
##  - 6: *"we can accidentally tap on the overworld and start moving while
##    this screen is still up"*: a click beside the hero's pane closes it.
##  - 11: the dungeon's page as large as the screen allows, up to twice.
## Every click is a real one, pushed through the viewport.

const SAVES := "user://adventure_tests_issue_32"
const WORLD_SETTINGS: Array[String] = [WorldHud.BAR_SETTING, WorldHud.BIG_SETTING,
	"world_pane_HeroPanel", "world_pane_HelpPanel", "world_pane_QuestPane", "world_pane_Minimap"]

var viewport: SubViewport
var screen: WorldScreen


func before_each() -> void:
	for key in WORLD_SETTINGS:
		Settings.clear_value(key)
	AdventurePlayer.saves_folder = SAVES
	CardTradePane.only_affordable = false


func after_each() -> void:
	CardTradePane.only_affordable = false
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


func _world(room: Vector2i, big: bool, at_bottom := false) -> void:
	if viewport != null and is_instance_valid(viewport):
		viewport.queue_free()
		await _frames()
	Settings.set_value(WorldHud.BIG_SETTING, big)
	Settings.set_value(WorldHud.BAR_SETTING, at_bottom)
	var setup := AdventureSetup.new()
	setup.player_name = "Goya"
	setup.color = "red"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	viewport = SubViewport.new()
	viewport.size = room
	viewport.gui_disable_input = false
	add_child_autofree(viewport)
	viewport.notification(Viewport.NOTIFICATION_VP_MOUSE_ENTER)
	screen = WorldScreen.new()
	screen.record = setup.resolve({})
	viewport.add_child(screen)
	await _frames(4)
	screen.player.monsters = [] as Array
	screen.player.sieges = AdventurePlayer.SIEGES_NONE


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


func _middle(control: Control) -> Vector2:
	return control.get_global_rect().get_center()


func _map() -> WorldMap:
	return screen.find_child("Map", true, false) as WorldMap


func _in_town() -> VisitPane:
	for site: Dictionary in screen.world.sites:
		if int(site["type"]) == ShandalarWorld.TOWN:
			var pane := screen.visit(Vector2i(int(site["x"]), int(site["y"])))
			await _frames(4)
			return pane
	return null


# ------------------------------------------------------------- the town --

func test_big_buttons_bring_map_and_hero_in_by_the_arrow_inside_a_town() -> void:
	for room in [Vector2i(1280, 1160), Vector2i(1280, 800)]:
		for at_bottom in [false, true]:
			var why := "%s, the panel %s" % [room, "below" if at_bottom else "above"]
			await _world(room, true, at_bottom)
			var pane := await _in_town()
			var row := screen.hud.row_scroll()
			assert_false(row.get_global_rect().has_point(_middle(screen.hud.buttons["Map"])),
				why + ": Map starts past the row's end")
			await _click(_middle(screen.hud._arrows[1]))
			assert_gt(row.scroll_horizontal, 0, why + ": the arrow scrolls the row")
			for key in ["Map", "Hero"]:
				var at := _middle(screen.hud.buttons[key])
				assert_true(row.get_global_rect().has_point(at), "%s: %s brought in" % [why, key])
				assert_false(pane.get_global_rect().has_point(at), "%s: %s clear of the town's pane" % [why, key])
			await _click(_middle(screen.hud.buttons["Map"]))
			assert_true(_map().visible, why + ": Map opens the map")
			screen.toggle_map()
			await _frames()
			await _click(_middle(screen.hud.buttons["Hero"]))
			assert_eq(screen._town_aside, "hero", why + ": Hero opens the hero's pane")


func test_the_rest_of_the_panel_still_rests_inside_a_town() -> void:
	await _world(Vector2i(1280, 1160), true)
	await _in_town()
	await _click(_middle(screen.hud._arrows[1]))
	for key in ["Deck", "Clues", "Options", "Help"]:
		await _click(_middle(screen.hud.buttons[key]))
		assert_true(screen.town_on_top(), "%s does nothing" % key)
		assert_false(screen.hud.options_shown() or screen.hud.help_shown(), "%s opens nothing" % key)


func test_a_button_scrolled_past_the_row_s_end_is_no_hole_in_the_shield() -> void:
	await _world(Vector2i(1780, 1000), true)
	await _in_town()
	var row := screen.hud.row_scroll()
	row.size.x = 400.0
	var at := _middle(screen.hud.buttons["Map"])
	assert_false(row.get_global_rect().has_point(at), "cut off by the row")
	assert_true(screen._shield._has_point(at), "the shield holds there")


func test_the_town_s_pane_stands_where_it_did_at_the_usual_size() -> void:
	await _world(Vector2i(1280, 800), false)
	var pane := await _in_town()
	assert_eq(pane.clear, 0.0, "nothing kept clear")
	assert_almost_eq(pane.get_global_rect().get_center().y, 400.0, 1.0, "in the middle of the screen")


func test_the_town_s_save_opens_the_slots_and_comes_back() -> void:
	for big in [false, true]:
		await _world(Vector2i(1280, 800), big)
		var pane := await _in_town()
		var save := pane.find_child("TownSave", true, false) as Button
		assert_not_null(save, "a Save in the town's corner")
		assert_true(pane.get_global_rect().encloses(save.get_global_rect()), "inside the pane")
		assert_false(save.get_global_rect().intersects((pane.find_child("Picture", true, false) as Control).get_global_rect()),
			"off the picture")
		await _click(_middle(save))
		assert_true(screen._alive(screen._save_slots), "the slots over the town")
		assert_eq(pane.process_mode, Node.PROCESS_MODE_DISABLED, "the town still under them")
		screen._save_slots.done.emit()
		await _frames(3)
		assert_true(screen.town_on_top(), "the town again")
		assert_eq(pane.process_mode, Node.PROCESS_MODE_INHERIT, "awake")


func test_only_a_town_has_the_save() -> void:
	await _world(Vector2i(1280, 800), false)
	for site: Dictionary in screen.world.sites:
		if int(site["type"]) == ShandalarWorld.CASTLE:
			var pane := screen.visit(Vector2i(int(site["x"]), int(site["y"])))
			await _frames()
			assert_null(pane.find_child("TownSave", true, false), "a castle has none")
			return


# -------------------------------------------------------- the hero's pane --

func test_a_click_beside_the_hero_s_pane_closes_it_and_walks_no_one() -> void:
	await _world(Vector2i(1280, 800), false)
	for open in [screen.toggle_hero, screen.toggle_help]:
		open.call()
		await _frames(3)
		assert_true(screen.hud.hero_shown() or screen.hud.help_shown(), "open")
		await _click(Vector2(200, 640))
		assert_false(screen.hud.hero_shown() or screen.hud.help_shown(), "closed by the click beside it")
		assert_false(screen.walk.is_walking(), "and no one walks")
	await _click(Vector2(200, 640))
	assert_true(screen.walk.is_walking(), "the next click walks")
	screen.walk.stop()


func test_a_drag_beside_the_hero_s_pane_leaves_it_open() -> void:
	await _world(Vector2i(1280, 800), false)
	screen.toggle_hero()
	await _frames(3)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(200, 640)
	screen._gui_input(press)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = Vector2(300, 640)
	drag.relative = Vector2(100, 0)
	screen._gui_input(drag)
	var up := press.duplicate() as InputEventMouseButton
	up.pressed = false
	up.position = Vector2(300, 640)
	screen._gui_input(up)
	assert_true(screen.hud.hero_shown(), "looking around keeps it")


func test_a_click_beside_the_hero_s_pane_over_a_town_brings_the_town_back() -> void:
	await _world(Vector2i(1280, 800), false)
	var pane := await _in_town()
	for spot in ["the town's pane", "the world"]:
		screen.hero_in_town()
		await _frames(3)
		var hero := screen.hud._hero_panel.get_global_rect()
		var at := Vector2(pane.get_global_rect().position.x + 40, 500) if spot == "the town's pane" else Vector2(60, 700)
		assert_false(hero.has_point(at), "beside the hero's pane")
		await _click(hero.get_center())
		assert_true(screen.hud.hero_shown(), "a click on the pane keeps it")
		await _click(at)
		assert_false(screen.hud.hero_shown(), "a click on %s closes it" % spot)
		assert_true(screen.town_on_top(), "the town is back")
		assert_true(is_instance_valid(pane) and not pane.is_queued_for_deletion(), "the same pane, no choice made")
		assert_false(screen.walk.is_walking(), "no one walks")


# ------------------------------------------------------------ the trader --

func test_the_trader_shows_the_amulets_and_dims_those_it_does_not_take() -> void:
	await _world(Vector2i(1280, 800), false)
	screen.player.amulets = {"black": 0, "blue": 1, "green": 2, "red": 3, "white": 12}
	var trade := screen.open_trade(CardTrade.TOWN, 0, {"trade": 2 << 8, "color": "red"})
	await _frames(3)
	assert_eq(trade.purse_text(), "black 0 · blue 1 · green 2 · red 3 · white 12")
	for gem in WorldHud.AMULETS:
		var slot := trade.find_child("Held_" + gem[0], true, false) as Control
		assert_gte(slot.size.y, CardTradePane.AMULET_TALL, "%s: as tall as the panel's icons" % gem[0])
		assert_almost_eq(slot.modulate.a, 1.0 if gem[0] == "red" else CardTradePane.AMULET_FAINT, 0.001,
			"%s dimmed or not" % gem[0])
	trade.done.emit()
	await _frames(3)
	var mine := screen.open_trade(CardTrade.MINE)
	await _frames(3)
	for gem in WorldHud.AMULETS:
		assert_eq((mine.find_child("Held_" + gem[0], true, false) as Control).modulate.a, 1.0, "the mine takes every color")


func test_affordable_lists_only_what_the_amulets_pay_for() -> void:
	await _world(Vector2i(1280, 800), false)
	for way in [CardTrade.TOWN, CardTrade.MINE]:
		screen.player.amulets = {"black": 0, "blue": 0, "green": 0, "red": 2, "white": 1}
		CardTradePane.only_affordable = false
		var trade := screen.open_trade(way, 0 if way == CardTrade.TOWN else -1, {"trade": 2 << 8, "color": "red"})
		await _frames(3)
		var all: Array[String] = trade._shown.duplicate()
		await _click(_middle(trade._afford))
		trade.fill_now()
		var paid := {}
		for card_name in all:
			paid[card_name] = bool(CardTrade.offer(screen.player, card_name, way, "red")["afford"])
		assert_true(false in paid.values(), "%s: some cards cost more" % way)
		assert_eq(trade._shown, all.filter(func(card_name: String) -> bool: return paid[card_name]) as Array[String],
			"%s: exactly the cards the trader would trade now, in their order" % way)
		# A trade made leaves fewer amulets: the list follows.
		trade.choose(trade._shown[0])
		trade.trade_chosen()
		for card_name in trade._shown:
			assert_true(bool(CardTrade.offer(screen.player, card_name, way, "red")["afford"]), "%s after the trade" % card_name)
		screen.player.amulets = {}
		trade.refresh()
		assert_eq(trade.ask_text(), CardTradePane.NONE_AFFORDABLE, "%s: with no amulet it says why nothing is listed" % way)
		trade.done.emit()
		await _frames(3)
		trade = screen.open_trade(way, 0 if way == CardTrade.TOWN else -1, {"trade": 2 << 8, "color": "red"})
		await _frames(3)
		assert_true(trade._afford.button_pressed, "%s: kept for the session" % way)
		trade.done.emit()
		await _frames(3)


func test_a_trader_paid_in_gold_or_nothing_has_no_affordable() -> void:
	await _world(Vector2i(1280, 800), false)
	CardTradePane.only_affordable = true
	screen.player.amulets = {}
	for way in [CardTrade.BAZAAR, CardTrade.REWARD]:
		var trade := screen.open_trade(way)
		await _frames(3)
		assert_null(trade._afford, "%s: no such chip" % way)
		assert_gt(trade._shown.size(), 0, "%s: and nothing is kept back" % way)
		trade.queue_free()
		screen._trade = null
		await _frames(3)


func test_the_trader_stays_on_the_screen() -> void:
	for big in [false, true]:
		await _world(Vector2i(1280, 800), big)
		for way in [CardTrade.TOWN, CardTrade.MINE]:
			var trade := screen.open_trade(way, 0 if way == CardTrade.TOWN else -1, {"trade": 2 << 8, "color": "red"})
			await _frames(4)
			assert_true(Rect2(Vector2.ZERO, screen.size).encloses(trade.get_global_rect()),
				"%s, Big buttons %s: %s" % [way, big, trade.get_global_rect()])
			assert_lte(trade._afford.size.y, trade._search.size.y + 0.5, "no taller than the name box")
			trade.done.emit()
			await _frames(3)


# ----------------------------------------------------------- the dungeon --

func test_the_dungeon_s_page_fills_the_screen_it_is_given() -> void:
	var most := {Vector2i(1280, 800): 1.25, Vector2i(1280, 1160): 1.8, Vector2i(2560, 1440): 2.0}
	for room: Vector2i in most:
		await _world(room, false)
		var index := DungeonDoors.CASTLES + 1
		screen.world.encounters[index]["clues"] = WorldClues.RULES | WorldClues.CREATURES
		screen._enter_board({"kind": "dungeon", "slot": index})
		await _frames(6)
		var pane := screen._board as DungeonPane
		assert_gte(pane.page_factor(), float(most[room]), "%s: as large as there is room" % room)
		assert_lte(pane.page_factor(), 2.0, "%s: twice at most" % room)
		assert_true(Rect2(Vector2.ZERO, Vector2(room)).encloses(pane.get_global_rect()),
			"%s: on the screen, %s" % [room, pane.get_global_rect()])
