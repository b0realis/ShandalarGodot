extends GutTest
## GitHub issue #66 on the world screen: the notice as a quest grows
## pressing, once each, and what a failed quest costs (the sums:
## tests/unit/test_issue_66_quest_days.gd).

const SAVES := "user://adventure_tests_i66"
var screen: WorldScreen


func before_each() -> void:
	AdventurePlayer.saves_folder = SAVES
	var setup := AdventureSetup.new()
	setup.player_name = "Goya"
	setup.color = "red"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	screen = load("res://game/adventure/world/world_screen.tscn").instantiate()
	screen.record = setup.resolve({})
	add_child_autofree(screen)
	await get_tree().process_frame


func after_each() -> void:
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER


## The farthest town from the hero, and a letter to it with [param left]
## steps to go.
func _letter(left: int) -> int:
	var player := screen.player
	var far := -1
	var tiles := 0
	for slot in player.world.sites.size():
		if not Quests.is_site(player.world, slot):
			continue
		var way := Quests.site_tile(player.world, slot) - player.tile()
		if maxi(absi(way.x), absi(way.y)) > tiles:
			tiles = maxi(absi(way.x), absi(way.y))
			far = slot
	player.quest = {"type": Quests.LETTER_LINK, "destination": far, "color": 2, "data": -1,
		"deadline": player.quest_timer + left, "giver": far}
	return tiles


func test_told_once_when_to_turn_back_and_once_on_the_last_day() -> void:
	var tiles := _letter(9999)
	var player := screen.player
	assert_gt(tiles, WorldStatus.DAY, "control: farther than a day")
	screen._check_quest()
	assert_eq(screen.hud.notice(), "", "time enough")
	player.quest_timer = int(player.quest["deadline"]) - tiles - 1
	screen._check_quest()
	assert_string_starts_with(screen.hud.notice(), "Time to go to ")
	screen.hud.say("something else")
	screen._check_quest()
	assert_eq(screen.hud.notice(), "something else", "said once")
	player.quest_timer = int(player.quest["deadline"]) - WorldStatus.DAY
	screen._check_quest()
	assert_string_contains(screen.hud.notice(), "The last day of your quest: go to ")
	screen.hud.say("something else")
	player.quest_timer += 1
	screen._check_quest()
	assert_eq(screen.hud.notice(), "something else", "once too")


func test_another_quest_is_told_afresh_and_a_failed_one_says_its_cost() -> void:
	_letter(WorldStatus.DAY)
	screen._check_quest()
	assert_string_contains(screen.hud.notice(), "The last day")
	screen.hud.say("something else")
	screen.player.quest["deadline"] = int(screen.player.quest["deadline"]) - 1
	screen._check_quest()
	assert_string_contains(screen.hud.notice(), "The last day", "a quest of its own")
	var giver := int(screen.player.quest["giver"])
	screen.player.quest_timer = int(screen.player.quest["deadline"])
	screen._check_quest()
	assert_string_contains(screen.hud.notice(), "are sorry their quest was not completed.\n" + WorldScreen.QUEST_LOST)
	assert_eq(screen.hud.notice().ends_with(WorldScreen.QUEST_LOST_TOWN), Quests.may_forgive(screen.player, giver),
		"and the way back, where there is one")
	assert_true(TownStatus.refuses_quests(screen.player.world, giver))
	var actions: Array = VisitPane._town(screen.player, giver, int(screen.player.world.sites[giver]["type"]))["actions"]
	assert_eq(actions.map(func(a: Array) -> String: return a[0]).slice(0, 2), ["buy", "deck"], "and so it is")


func test_the_pane_keeps_its_place_with_the_longer_lines() -> void:
	screen.size = Vector2(1280, 800)
	await get_tree().process_frame
	_letter(60)
	screen.hud.refresh_quest()
	await get_tree().process_frame
	var pane := screen.hud.quest_pane()
	assert_true(pane.visible)
	assert_true(Rect2(Vector2.ZERO, screen.size).encloses(pane.get_rect()), "on the screen")
	assert_lt(pane.size.x, 560.0, "a pane, not a banner")
