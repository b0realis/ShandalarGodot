extends GutTest
## THE BASE CARD TABLES OFF THE WORLD'S OPENING FRAME (smoothness campaign
## of 2026-12-16, sadv-3): as the world opened, its first frame read the
## facts of every base card of the adventure for the traders' and the
## lairs' tables (42 ms cold on the desk; 25–30 ms of the opening's 70–80
## ms frame with a big hero) and the next one the shops' stock. Where the pack cards'
## worker runs ([method AdventurePacks.warm]) it now reads the base cards'
## facts too, beside the packs' — the same reading, so the same facts —
## and the three tables are built once they are in, a frame each. Where no
## worker runs (the Web, headless) the opening builds them as before.

const SAVES := "user://adventure_tests_c1216s_zadv_base_tables"


func before_each() -> void:
	AdventurePlayer.saves_folder = SAVES
	_forget_tables()


func after_each() -> void:
	AdventurePacks.stop_warm()
	AdventurePacks.warm_forced = -1
	_forget_tables()
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER


func _forget_tables() -> void:
	CardValue.forget()
	CardShop.forget()
	CardTrade.forget()
	LairEvent.forget()
	AdventurePacks.forget()


func _setup() -> AdventureSetup:
	var setup := AdventureSetup.new()
	setup.player_name = "Probe"
	setup.color = "green"
	setup.difficulty = 1
	setup.seed_text = "48271"
	return setup


func _wait_for_warm() -> void:
	var waited := 0
	while not AdventurePacks.warm_done() and waited < 30000:
		OS.delay_msec(5)
		waited += 5


## The base cards of the adventure, by name: their facts as the main
## thread reads them.
func _base_facts() -> Dictionary:
	var out := {}
	for card_name in CardRegistry.all_names():
		if CardTrade.in_adventure(String(card_name)):
			out[String(card_name)] = CardValue.facts(CardRegistry.get_card(card_name)).duplicate()
	return out


func test_the_worker_reads_the_base_cards_as_the_main_thread_does() -> void:
	var record := _setup().resolve({})
	var player := AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	var main := _base_facts()
	var rows := CardTrade.catalogue().duplicate(true)
	_forget_tables()
	CardValue.imported_table()
	var kept_before := CardValue._facts_read.size()
	AdventurePacks.warm_forced = 1
	assert_false(AdventurePacks.warm(player), "control: a campaign of base cards has no pack to read")
	assert_true(AdventurePacks.warm(player, true), "the base cards: a worker")
	_wait_for_warm()
	assert_true(AdventurePacks.warm_done())
	assert_eq(CardValue._facts_read.size(), kept_before, "the worker kept nothing in CardValue's cache")
	AdventurePacks.settle_warm()
	assert_eq(CardValue._facts_read.size(), kept_before + main.size(), "every base card's facts taken in")
	var wrong: Array[String] = []
	for card_name: String in main:
		if CardValue._facts_read.get(card_name) != main[card_name]:
			wrong.append(card_name)
	assert_eq(wrong, [] as Array[String], "every card's facts as the main thread reads them")
	var kept := CardValue._facts_read.size()
	assert_eq(CardTrade.catalogue(), rows, "the traders' table as before")
	assert_eq(CardValue._facts_read.size(), kept, "and built without reading a card")


func test_the_opening_frame_builds_no_table_while_the_worker_reads() -> void:
	AdventurePacks.warm_forced = 1
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var screen: WorldScreen = load("res://game/adventure/world/world_screen.tscn").instantiate()
	screen.record = _setup().resolve({})
	viewport.add_child(screen)
	await get_tree().process_frame
	assert_true(AdventurePacks.warming(), "the worker reads the base cards")
	assert_false(CardTrade.catalogue_ready(), "the opening frame built no trade table")
	assert_true(LairEvent._treasures.is_empty(), "nor the lairs'")
	assert_true(CardShop._stock.is_empty(), "nor the shops'")
	# The world's clock stands; its ticks are given here, as it would give them.
	screen.set_process(false)
	var frames := 0
	while (AdventurePacks.warming() or CardShop._stock.is_empty()) and frames < 600:
		screen.soundscape.tick(null)
		await get_tree().process_frame
		frames += 1
	assert_false(AdventurePacks.warming(), "the worker's facts taken in")
	assert_true(CardTrade.catalogue_ready(), "then the traders' table")
	assert_false(LairEvent._treasures.is_empty(), "the lairs'")
	assert_false(CardShop._stock.is_empty(), "and the shops', a frame each")


func test_without_a_worker_the_opening_builds_them_as_before() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var screen: WorldScreen = load("res://game/adventure/world/world_screen.tscn").instantiate()
	screen.record = _setup().resolve({})
	viewport.add_child(screen)
	await get_tree().process_frame
	assert_false(AdventurePacks.warming(), "headless: no worker")
	assert_true(CardTrade.catalogue_ready(), "the opening frame built the traders' table")
	assert_false(LairEvent._treasures.is_empty(), "and the lairs'")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(CardShop._stock.is_empty(), "the shops' the frame after")
