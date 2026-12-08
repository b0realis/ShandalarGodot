extends GutTest
## THE ROBUSTNESS CAMPAIGN OF 2026-12-07 (fironman), R1 at the plugins'
## places, on a real Ironman world screen whose save file refuses writes: a
## place's duel (a sites plugin, API 3) and an island's battle (the Last
## Refuge) whose mark could not be written are not dealt — the place's
## stake given back, the mark cleared, the pane the duel was pressed on
## again with "The adventure could not be saved." under its choices.
## Written again, the duel is dealt as ever.

const INN := preload("res://tests/support/c1122_places_fixture.gd")
const ROOT := "user://c1207r_fironman_places"
const SAVES := "user://c1207r_fironman_places_saves"
## The Hall of Fame in a folder of its own, cleared whole: its `.bak` too.
const HALL := "user://c1207r_fironman_places_hall"
const READ_ONLY := 292   # 0444
const WRITABLE := 420    # 0644

var screen: WorldScreen
var viewport: SubViewport


func after_each() -> void:
	_lock(false)
	await _frames()
	AdventurePlayer.finish_saves()
	TileReveal.forced = -1
	INN.remove(SAVES)
	INN.remove(ROOT)
	INN.remove(HALL)
	if not AdventurePlugins.folders_override.is_empty():
		AdventurePlugins.folders_override = [] as Array[String]
		AdventurePlugins.scan()
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER
	HallOfFame.file = HallOfFame.FILE
	CardPacks.set_enabled(FallenEmpiresPack.ID, false)
	Ironman.duel_held = false


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


func _open(setup: AdventureSetup, packs := {}) -> void:
	AdventurePlayer.saves_folder = SAVES
	INN.remove(HALL)
	HallOfFame.file = HALL + "/hall_of_fame.json"
	TileReveal.forced = 0
	setup.seed_text = "12345"
	setup.player_name = "Iron Wayfarer"
	setup.color = "green"
	setup.difficulty = 3
	setup.walker = "male"
	setup.ironman = true
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	viewport.gui_disable_input = false
	add_child_autofree(viewport)
	screen = WorldScreen.new()
	screen.record = setup.resolve(packs)
	viewport.add_child(screen)
	await _frames(3)
	screen.set_process(false)
	screen.player.monsters = [] as Array
	assert_ne(screen.autosave(), "", "control: the adventure saved")
	AdventurePlayer.finish_saves()


func _lock(locked := true) -> void:
	if screen == null or not is_instance_valid(screen) or screen.player == null:
		return
	var path := screen.player.save_path(AdventurePlayer.AUTOSAVE)
	if locked:
		assert_true(FileAccess.file_exists(path), "control: the save there to lock")
	if FileAccess.file_exists(path):
		FileAccess.set_unix_permissions(ProjectSettings.globalize_path(path), READ_ONLY if locked else WRITABLE)


func _mark_on_disk() -> Dictionary:
	AdventurePlayer.forget_saves()
	var read := AdventurePlayer.load_from(screen.player.save_path(AdventurePlayer.AUTOSAVE))
	return read.duel_under_way if read != null else {}


func _host() -> WorldDuels:
	for node in screen.get_children():
		if node is WorldDuels and not node.is_queued_for_deletion():
			return node
	return null


## The open pane's button whose id ends with [param tail], pressed.
func _press(tail: String) -> void:
	var pane: VisitPane = screen._visit
	assert_not_null(pane, "a pane is open for " + tail)
	if pane == null:
		return
	for action: Array in pane.place.get("actions", []):
		if String(action[0]).ends_with(tail):
			pane.choose(String(action[0]))
			await _frames(2)
			return
	fail_test("the pane has no button %s: %s" % [tail, str(pane.place.get("actions", []))])


func _win() -> DuelReport:
	var report := DuelReport.new()
	report.finished = true
	report.result = DuelReport.WIN
	report.winner = 0
	var start: Array[int] = [12, 12]
	var end: Array[int] = [9, 0]
	report.lives_start = start
	report.lives_end = end
	return report


func test_r1_a_place_s_duel_not_saved_is_not_dealt_and_its_stake_given_back() -> void:
	INN.install(ROOT, INN.sites())
	AdventurePlugins.folders_override = [ROOT] as Array[String]
	AdventurePlugins.scan()
	var setup := AdventureSetup.new()
	setup.adventures = ["inn"] as Array[String]
	await _open(setup)
	var inn := AdventureSites.provider("inn")
	assert_not_null(inn, "control: the place's plugin")
	if inn == null:
		return
	screen.player.gold = 500
	screen.open_place(inn.describe(screen.player, "inn", "games"))
	await _frames(2)
	var gold := screen.player.gold
	var sites := JSON.stringify(screen.player.sites)
	var cards := screen.player.cards.size()
	_lock()
	await _press(":inn:duel")
	await _frames(2)
	assert_null(_host(), "no duel dealt")
	assert_eq(screen.player.duel_under_way, {}, "the mark cleared")
	assert_false(Ironman.duel_held)
	assert_eq(_mark_on_disk(), {})
	assert_eq(screen.player.gold, gold, "the stake given back")
	assert_eq(JSON.stringify(screen.player.sites), sites, "the press not counted")
	assert_eq(screen.player.cards.size(), cards)
	var pane: VisitPane = screen._visit
	assert_not_null(pane, "the pane it was pressed on, again")
	if pane == null:
		return
	assert_eq(String(pane.place.get("pane", "")), "games")
	assert_true(pane.place.get("actions", []).any(func(action: Array) -> bool: return String(action[0]).ends_with(":inn:duel")),
		"its duel again")
	assert_eq(pane.note(), WorldScreen.UNSAVED)
	# Written: dealt as ever, the stake paid in the mark's save.
	_lock(false)
	await _press(":inn:duel")
	await _frames(2)
	var host := _host()
	assert_not_null(host, "written, the place's duel is dealt")
	assert_eq(screen.player.gold, gold - 100)
	assert_eq(String(_mark_on_disk().get("kind", "")), IronmanDuels.SITE)
	if host != null:
		host._finish(_win())
		await _frames(3)


func test_r1_an_island_s_battle_not_saved_is_not_dealt() -> void:
	CardPacks.set_enabled(FallenEmpiresPack.ID, true)
	var setup := AdventureSetup.new()
	setup.adventures = ["refuge"] as Array[String]
	setup.packs = ["pack-2"] as Array[String]
	await _open(setup, {"pack-2": "1"})
	var refuge := AdventureExpansions.provider("refuge") as DataRegion
	assert_not_null(refuge, "control: the island's plugin")
	if refuge == null:
		return
	assert_true(refuge.travel(screen.player))
	var town: Dictionary = screen.player.world.sites[3]
	screen.player.position = Vector2i(town["x"], town["y"]) * 32 + Vector2i(16, 16)
	screen.show_player(screen.player)
	screen.visit(screen.player.tile())
	await _frames(2)
	screen._visit.choose("refuge_quest")
	await _frames(2)
	var name := String(screen._visit.place.get("name", ""))
	assert_ne(AdventurePlayer.load_from(screen.player.save_path(AdventurePlayer.AUTOSAVE)), null)
	_lock()
	screen._visit.choose("refuge_fight")
	await _frames(2)
	assert_null(_host(), "no battle dealt")
	assert_eq(screen.player.duel_under_way, {}, "the mark cleared")
	assert_false(Ironman.duel_held)
	assert_false(screen._duel_held, "the world not held")
	var pane: VisitPane = screen._visit
	assert_not_null(pane, "the pane it was pressed on, again")
	if pane == null:
		return
	assert_eq(String(pane.place.get("name", "")), name)
	assert_true(pane.place.get("actions", []).any(func(action: Array) -> bool: return action[0] == "refuge_fight"),
		"its battle again")
	assert_eq(pane.note(), WorldScreen.UNSAVED)
	_lock(false)
	pane.choose("refuge_fight")
	await _frames(2)
	var host := _host()
	assert_not_null(host, "written, the battle is dealt")
	assert_eq(String(_mark_on_disk().get("kind", "")), IronmanDuels.REGION)
	if host != null:
		host._finish(_win())
		await _frames(3)
