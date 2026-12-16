extends GutTest
## ARRIVING AT A CARD QUEST'S TOWN IN TWO FRAMES (smoothness campaign of
## 2026-12-16, sadv-4): the town's arrival (its first-visit draws), its pane
## and the quest's card pane — which walks the whole bag — were all built
## in one frame (36 ms, about 60 on a first visit, with a 3,000-card bag).
## Now the quest's pane comes on the frame after the town's, the town's pane
## never shown in between; and the bag's walk reads each card's kept facts
## at once ([method CardValue.kept_facts]) — the same rows, in the same order.

const SAVES := "user://adventure_tests_c1216s_zadv_quest_town"

var screen: WorldScreen
var destination := -1
var fits: Array[String] = []
var other := ""


func before_each() -> void:
	AdventurePlayer.saves_folder = SAVES
	TileReveal.forced = 0
	var setup := AdventureSetup.new()
	setup.player_name = "Goya"
	setup.color = "red"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	screen = load("res://game/adventure/world/world_screen.tscn").instantiate()
	screen.record = setup.resolve({})
	add_child_autofree(screen)
	await wait_process_frames(3)
	screen.set_process(false)
	screen._shield_until = 0
	var player := screen.player
	for slot in screen.world.sites.size():
		if int(screen.world.sites[slot]["type"]) == ShandalarWorld.TOWN and not TownStatus.linked(screen.world, slot) \
				and not TownStatus.ruled(screen.world, slot):
			destination = slot
			break
	player.quest = {"type": Quests.CARD, "destination": destination, "giver": 0, "color": 4, "data": -1,
		"deadline": player.quest_timer + 79}
	var wanted := Quests.card_class(destination)
	fits.clear()
	other = ""
	for card_name in CardRegistry.all_names():
		if not CardTrade.in_adventure(String(card_name)):
			continue
		var f := CardValue.facts(CardRegistry.get_card(card_name))
		if int(f.get("color", 0)) & 16 != 0 and int(f.get("type", 0)) & wanted != 0:
			fits.append(String(card_name))
		elif other == "" and int(f.get("color", 0)) & 16 == 0:
			other = String(card_name)


func after_each() -> void:
	TileReveal.forced = -1
	await wait_process_frames(2)
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER


func _tile(slot: int) -> Vector2i:
	return Vector2i(int(screen.world.sites[slot]["x"]), int(screen.world.sites[slot]["y"]))


## The rows as the bag's walk made them before: each name's facts asked of
## the registry and [CardValue] by its card.
func _as_before(player: AdventurePlayer) -> Array:
	var color_bit := 1 << clampi(int(player.quest.get("color", 1)), 1, 5)
	var class_bit := Quests.card_class(int(player.quest["destination"]))
	var seen := {}
	var out: Array = []
	for entry: Dictionary in player.cards:
		var card_name := String(entry.get("card", ""))
		if seen.has(card_name) or not CardRegistry.has_card(card_name):
			continue
		seen[card_name] = true
		var f := CardValue.facts(CardRegistry.get_card(card_name))
		if int(f.get("color", 0)) & color_bit != 0 and int(f.get("type", 0)) & class_bit != 0:
			out.append(card_name)
	return out


func test_the_bag_s_walk_gives_the_rows_it_gave() -> void:
	var player := screen.player
	player.cards = []
	for i in fits.size():
		player.cards.append({"card": fits[i], "decks": [0] if i % 3 == 0 else []})
		player.cards.append({"card": other, "decks": []})
		player.cards.append({"card": "No Such Card %d" % i, "decks": []})
	var rows := Quests.cards_for_quest(player)
	var names: Array = rows.map(func(row: Dictionary) -> String: return String(row["name"]))
	var wanted := _as_before(player)
	names.sort()
	wanted.sort()
	assert_eq(names, wanted, "every fitting card, once")
	for row in rows:
		var f := CardValue.facts(CardRegistry.get_card(String(row["name"])))
		assert_eq(int(row["price"]), CardValue.price_of(f))
	assert_eq(Quests.card_for_quest(player), 3, "the first copy no deck holds")


func test_the_quest_s_pane_comes_the_frame_after_the_town_s() -> void:
	var player := screen.player
	player.cards = [{"card": fits[0], "decks": []}, {"card": other, "decks": [0]}]
	var town := screen.visit(_tile(destination))
	assert_not_null(town)
	assert_false(WorldScreen._alive(screen._quest_card), "not in the town's own frame")
	assert_false(town.visible, "the town's pane waits unseen: it never shows before the quest's")
	assert_true(screen.modal(), "the world held meanwhile")
	await get_tree().process_frame
	assert_true(WorldScreen._alive(screen._quest_card), "the next frame: which card will you give?")
	assert_false(town.visible, "the town waits under it")
	assert_eq(screen._quest_card.names(), [fits[0]] as Array[String])


func test_a_town_left_in_between_asks_nothing() -> void:
	var player := screen.player
	player.cards = [{"card": fits[0], "decks": []}]
	screen.visit(_tile(destination))
	screen._left_place("")
	await wait_process_frames(2)
	assert_false(WorldScreen._alive(screen._quest_card), "no pane over a town gone")
	assert_eq(player.cards.size(), 1, "nothing taken")
