extends GutTest
## THE PLACE'S OWN WORD (the owner, 2026-12-08: *"When player visits town
## the button to leave is still 'Leave the village'. It should be Leave the
## town no? Fix and Check for similar problems like this."*). 1997 wrote
## "village" (or "city") into the lines that speak for ONE place whatever
## that place was; each now says its own kind:
##  - Leave the village / town / city;
##  - a creature quest's "menacing our village / town / city";
##  - a ruled place's "To free the town / city";
##  - the wise man's refusal "for this village / town / city";
## and the lines that speak of places in general name all of them: Haggler's
## Coin's extra card in every village, town and city, the Sword of
## Resistance's "a town under siege" (sieges fall on towns and cities), the
## clues' "wise men in the towns".

var player: AdventurePlayer
const SAVES := "user://adventure_tests_c1208i_town_words"
const WITCH := 1


func before_each() -> void:
	AdventurePlayer.saves_folder = SAVES
	var setup := AdventureSetup.new()
	setup.player_name = "Goya"
	setup.color = "red"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	var record := setup.resolve({})
	player = AdventurePlayer.begin(record, AdventureSetup.make_world(record))


func after_each() -> void:
	WiseMan.forget()
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER


func _first(kind: int) -> int:
	for slot in player.world.sites.size():
		if int(player.world.sites[slot]["type"]) == kind:
			return slot
	return -1


func _tile(slot: int) -> Vector2i:
	var site: Dictionary = player.world.sites[slot]
	return Vector2i(int(site["x"]), int(site["y"]))


const KINDS := {ShandalarWorld.VILLAGE: "village", ShandalarWorld.TOWN: "town",
	ShandalarWorld.CITY: "city"}


func test_the_kind_word_is_the_places_own() -> void:
	for kind in KINDS:
		assert_eq(WorldNames.kind_word_of(kind), KINDS[kind])
		assert_eq(WorldNames.kind_word(player.world, _first(kind)), KINDS[kind])
	assert_eq(WorldNames.kind_word_of(ShandalarWorld.CASTLE), "town", "anything else: the game's word")
	assert_eq(WorldNames.kind_word(player.world, -1), "town")
	assert_eq(WorldNames.kind_word(null, 3), "town")


func test_leaving_names_the_village_the_town_or_the_city() -> void:
	for kind in KINDS:
		var place := VisitPane.describe(player, _tile(_first(kind)))
		var leave: Array = place["actions"].back()
		assert_eq(leave[0], "leave")
		assert_eq(leave[1], "Leave the %s" % KINDS[kind])


func test_a_creature_quest_is_asked_by_the_givers_own_kind() -> void:
	var destination := _first(ShandalarWorld.VILLAGE)
	for kind in KINDS:
		var giver := _first(kind)
		player.quest_offer = {"type": -WITCH, "destination": destination, "color": 1, "at": giver}
		assert_eq(Quests.offer_words(player)[0],
			"Defeat the Witch which has been menacing our %s." % KINDS[kind])


func test_a_ruled_town_or_city_is_freed_by_its_own_word() -> void:
	for kind in [ShandalarWorld.TOWN, ShandalarWorld.CITY]:
		var slot := _first(kind)
		player.world.sites[slot]["status"] = int(player.world.sites[slot]["status"]) | (4 << 8)
		var entry := RuledTowns.enter(player, slot)
		var words := RuledTowns.words(player, entry)
		assert_eq(words.size(), 2)
		assert_string_starts_with(words[1], "To free the %s you must duel this " % KINDS[kind])


func test_the_wise_man_turns_the_hero_away_in_the_places_word() -> void:
	for kind in KINDS:
		var slot := _first(kind)
		TownStatus.put(player.world, slot, TownStatus.NO_QUESTS)
		var said := String(WiseMan.speak(player, slot)["pages"][0])
		assert_eq(said, WiseMan.refusal(player, slot))
		assert_string_starts_with(said,
			"You failed to complete your last quest for this %s." % KINDS[kind])


func test_the_lines_about_places_in_general_name_them_all() -> void:
	assert_eq(WorldHud.MAGIC_TIPS["Haggler's Coin"],
		"Each village, town and city offers more cards for sale.")
	assert_eq(WorldHud.MAGIC_TIPS["Sword of Resistance"],
		"Risk one white amulet to reach a town under siege.")
	assert_string_contains(WorldClues.NONE_YET, "The wise men in the towns,")
	for slot in Sieges.candidates(player.world):
		assert_ne(int(player.world.sites[slot]["type"]), ShandalarWorld.VILLAGE,
			"no village is besieged: a town under siege is a town or a city")
	var help := HelpPages.all_text()
	assert_false(help.contains("a city under siege"), "the Help says it the same way")
	assert_true(help.contains("Leave the village (the town, the city)"))
