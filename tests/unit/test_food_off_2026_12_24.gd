extends GutTest
## FOOD OFF (the owner, 2026-12-24: *"an option besides ascetic hero, food
## mechanic on/off … on default; if off the hero has starting food and it
## does not deplete whatsoever. You can buy still food but it has no
## mechanic"*; [member AdventurePlayer.food_off], the Embark's "Your hero
## needs food" unticked):
##  - the food never goes down on the march, for a plain and for an ascetic
##    hero, and the quest's and the sieges' clocks go on as before;
##  - with no food at all the pace is a fed hero's, and the path arrows
##    foresee no hungry step;
##  - what sells or gives food does as before (a town's Buy 10 food, Fruit
##    of Sustenance);
##  - the setting is saved with the adventure; a save from before it, or an
##    odd value, eats as 1997 did;
##  - the food's tip and Fruit of Sustenance's say that none is needed.
## The Embark's box is tests/ui/test_c19_A1_campaign_settings.gd's.

const PLAIN := 6
const FOREST := 2


## A walker on land of [param code] everywhere, [param food] in the pack.
func _walker(food: int, code := PLAIN) -> HeroWalk:
	var world := ShandalarWorld.new()
	world.page.resize(ShandalarWorld.PAGE_WIDTH * ShandalarWorld.PAGE_HEIGHT)
	for y in ShandalarWorld.TILES:
		for x in ShandalarWorld.TILES:
			world.page[y * ShandalarWorld.PAGE_WIDTH + x] = code
	var hero := AdventurePlayer.new()
	hero.world = world
	hero.food = food
	hero.sieges = AdventurePlayer.SIEGES_NONE
	hero.position = Vector2i(2, 30) * 32 + Vector2i(16, 16)
	return HeroWalk.new(hero)


## Walked east and back until [param steps] of the walking clock are done.
func _march(walk: HeroWalk, steps: int) -> void:
	for n in 100000:
		if walk.player.quest_timer >= steps:
			return
		if not walk.is_walking():
			walk.walk_to(Vector2i(2 if walk.player.tile().x > 30 else 60, 30))
		walk.tick()


## The ticks a walk of twenty tiles takes with [param food] in the pack.
func _ticks(food: int, food_off: bool, code := PLAIN) -> int:
	var walk := _walker(food, code)
	walk.player.food_off = food_off
	walk.walk_to(Vector2i(22, 30))
	for n in 100000:
		if not walk.is_walking():
			return n
		walk.tick()
	return -1


func _adventure() -> AdventurePlayer:
	var setup := AdventureSetup.new()
	setup.player_name = "Goya"
	setup.color = "red"
	setup.walker = "male"
	setup.seed_text = "12345"
	setup.food_off = true
	var record := setup.resolve({})
	return AdventurePlayer.begin(record, AdventureSetup.make_world(record))


func test_the_food_never_goes_down_and_the_clocks_go_on() -> void:
	var eater := _walker(50)
	_march(eater, 120)
	assert_eq(eater.player.food, 0, "control: 1997's hero ate all 50")
	for ascetic in [false, true]:
		var walk := _walker(50)
		walk.player.food_off = true
		walk.player.ascetic = ascetic
		_march(walk, 120)
		assert_eq(walk.player.food, 50, "ascetic %s: 120 steps, 50 food still" % ascetic)
		assert_eq(walk.player.quest_timer, 120, "the quest's clock went on")
		assert_eq(walk.player.meal_half, 0, "no half meal begun")


func test_with_no_food_the_pace_is_a_fed_heros() -> void:
	for code in [PLAIN, FOREST]:
		var fed := _ticks(1000, false, code)
		assert_gt(_ticks(0, false, code), fed, "control: hungry, the walk takes longer (land %d)" % code)
		assert_eq(_ticks(0, true, code), fed, "food off: as fast as a fed hero (land %d)" % code)


func test_the_path_arrows_foresee_no_hungry_step() -> void:
	var walk := _walker(0)
	var tiles := walk.plan(Vector2i(22, 30))
	assert_eq(walk.forecast(tiles).count(0), tiles.size(), "control: with 1997's food every step hungry")
	walk.player.food_off = true
	var fed := walk.forecast(tiles)
	assert_eq(fed.size(), tiles.size())
	assert_eq(fed.count(1), tiles.size(), "food off: none")


func test_fruit_of_sustenance_still_gives_its_two() -> void:
	var walk := _walker(10, FOREST)
	walk.player.food_off = true
	walk.player.world_magics.append("Fruit of Sustenance")
	_march(walk, 4)
	assert_eq(walk.player.food, 10 + 4 * 2, "nothing eaten, four gifts of two")


func test_a_town_still_sells_food() -> void:
	var hero := _adventure()
	var kinds := hero.world.sites.map(func(site: Dictionary) -> int: return int(site["type"]))
	var site: Dictionary = hero.world.sites[kinds.find(ShandalarWorld.TOWN)]
	hero.gold = 100
	var pane := VisitPane.new()
	pane.player = hero
	pane.place = VisitPane.describe(hero, Vector2i(int(site["x"]), int(site["y"])))
	add_child_autofree(pane)
	await get_tree().process_frame
	(pane.find_child("Choice_food", true, false) as Button).pressed.emit()
	assert_eq([hero.gold, hero.food], [80, 60], "10 food for 20 gold, as ever")


func test_it_is_saved_and_an_older_save_eats() -> void:
	var hero := _adventure()
	assert_true(hero.food_off, "the Embark's record begins the adventure with it")
	assert_eq(hero.food, 50, "and with the food every hero starts with")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(hero.to_dict()))
	assert_true(AdventurePlayer.from_dict(saved).food_off, "and a load")
	(saved["hero"] as Dictionary)["food_off"] = "yes"
	assert_false(AdventurePlayer.from_dict(saved).food_off, "an odd value: the hero eats")
	(saved["hero"] as Dictionary).erase("food_off")
	var older := AdventurePlayer.from_dict(saved)
	assert_false(older.food_off, "a save from before it: the hero eats")
	assert_true(older.eats_this_step())
	assert_false(AdventurePlayer.new().food_off, "1997's food by default")


func test_the_tips_say_no_food_is_needed() -> void:
	var hud := WorldHud.new()
	autofree(hud)
	hud.player = _adventure()
	assert_eq(hud.tip_for("strip:food"), ["Food", WorldHud.FOOD_OFF_TIP] as Array[String])
	assert_eq(WorldHud.magic_tip("Fruit of Sustenance", hud.player),
		"In the forests, you gain more food than you can eat. (no food needed in this campaign)")
	assert_false(WorldHud.NO_FOOD in WorldHud.magic_tip("Quickening", hud.player), "the others unmarked")
	hud.player.food_off = false
	assert_eq(hud.tip_for("strip:food")[1], WorldHud.STRIP_TIPS["food"], "control: 1997's food")
	assert_eq(WorldHud.magic_tip("Fruit of Sustenance", hud.player), WorldHud.MAGIC_TIPS["Fruit of Sustenance"])
