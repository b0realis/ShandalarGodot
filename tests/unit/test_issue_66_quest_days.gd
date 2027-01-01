extends GutTest
## GitHub issue #66 (2027-01-01): "The time is not very clear "1 day", etc. I
## don't know how much time it represents … I missed to do so 3 times although
## I had done the required task". The quest pane says the way in the same days
## as the time left, and the hero is told in time ([WorldStatus.way_to_go],
## [WorldStatus.quest_haste]). On screen: tests/ui/test_issue_66_quest_haste.gd.


## Plain land, the hero on tile (40, 40), a city at [param at] and the
## village that gives the quest at [param home].
func _player(at := Vector2i(40, 60), home := Vector2i(10, 40)) -> AdventurePlayer:
	var world := ShandalarWorld.new()
	world.page.resize(ShandalarWorld.PAGE_WIDTH * ShandalarWorld.PAGE_HEIGHT)
	world.page.fill(6)
	for site in [[at, ShandalarWorld.CITY], [home, ShandalarWorld.VILLAGE]]:
		world.sites.append({"x": site[0].x, "y": site[0].y, "type": site[1], "trade": 0, "status": 0})
	var player := AdventurePlayer.new()
	player.world = world
	player.position = Vector2i(40 * 32 + 16, 40 * 32 + 16)
	return player


func _letter(player: AdventurePlayer, left: int) -> void:
	player.quest = {"type": Quests.LETTER_LINK, "destination": 0, "color": 2, "data": -1,
		"deadline": player.quest_timer + left, "giver": 1}


func test_a_day_is_sixteen_tiles_of_plain_land() -> void:
	# What the words promise, walked: one step of the quest clock a tile.
	var player := _player()
	player.food = 200
	var walk := HeroWalk.new()
	walk.player = player
	walk.walk_to(Vector2i(40, 56))
	var ticks := 0
	while player.tile() != Vector2i(40, 56) and ticks < 2000:
		walk.step()
		player.monster_timer += 1
		ticks += 1
	assert_almost_eq(player.quest_timer, WorldStatus.DAY, 1, "sixteen tiles, a day")
	assert_almost_eq(ticks * HeroWalk.TICK, 30.7, 2.0, "about half a minute")


func test_the_way_is_said_in_days() -> void:
	var player := _player()
	_letter(player, 63)
	assert_eq(WorldStatus.tiles_to_go(player), 20)
	var south := WorldNames.direction(Vector2i(40, 40), Vector2i(40, 60)).to_lower()
	assert_eq(WorldStatus.quest_lines(player)[-1], "4 days left (about 1 day's walk %s)" % south)
	player.world.sites[0]["y"] = 72
	assert_eq(WorldStatus.way_to_go(player), "about 2 days' walk " + south)
	player.world.sites[0]["y"] = 45
	assert_eq(WorldStatus.way_to_go(player), "less than a day's walk " + south)
	player.world.sites[0]["y"] = 40
	player.world.sites[0]["x"] = 40
	assert_eq(WorldStatus.quest_lines(player)[-1], "4 days left", "on the spot")


func test_a_creatures_quest_says_where_to_return_from_the_first() -> void:
	var player := _player()
	player.quest = {"type": -1, "destination": 1, "giver": 1, "color": 1, "deadline": 47}
	var home := WorldNames.site_name(player.world, 1)
	assert_has(WorldStatus.quest_lines(player), "Then return to " + home)
	assert_eq(WorldStatus.quest_target(player), -1, "no arrow to it while the creature is out there, as before")
	assert_eq(WorldStatus.tiles_to_go(player), 30, "the way back counts")
	player.quest["type"] = -101
	assert_eq(WorldStatus.quest_lines(player)[0], "Return to " + home)
	assert_string_contains(WorldStatus.quest_lines(player)[-1], "about 2 days' walk")


func test_it_presses_when_the_way_takes_the_time_left() -> void:
	var player := _player()
	_letter(player, 63)
	assert_eq(WorldStatus.quest_haste(player), 0)
	assert_eq(WorldStatus.haste_words(player), "")
	player.quest["deadline"] = 29
	assert_eq(WorldStatus.quest_haste(player), 1, "twenty tiles and a quarter more, twenty-nine steps left")
	var town := WorldNames.site_name(player.world, 0)
	assert_string_starts_with(WorldStatus.haste_words(player), "Time to go to %s: 2 days left (about 1 day's walk " % town)
	player.quest["deadline"] = 16
	assert_eq(WorldStatus.quest_haste(player), 2)
	assert_string_starts_with(WorldStatus.haste_words(player), "The last day of your quest: go to %s (" % town)
	player.quest = {"type": -1, "destination": 1, "giver": 1, "color": 1, "deadline": 16}
	assert_string_contains(WorldStatus.haste_words(player),
		"defeat %s and return to %s" % [CreatureBook.called(1), WorldNames.site_name(player.world, 1)])
	player.quest = {}
	assert_eq(WorldStatus.quest_haste(player), 0)


func test_the_kept_lines_follow_the_way() -> void:
	var player := _player()
	_letter(player, 63)
	var before := WorldStatus.lines(player)
	player.position.y += 10 * 32
	assert_ne(WorldStatus.lines(player), before, "nearer: said")
	assert_eq(WorldStatus.lines(player), WorldStatus.lines_fresh(player))
