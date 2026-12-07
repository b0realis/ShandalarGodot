extends GutTest
## THE BUILDER'S PICTURES WARMED WITHOUT A LONG FRAME (the smoothness
## campaign of 2026-12-07, smoothadv 3): a second after the world opened
## with a big bag, one frame took 50-90 ms — the list of the hero's cards
## built with an Array's walk for each name ([method
## WorldScreen._cards_to_warm]), then every picture's file looked for at
## once on the drawing thread ([CardArtWarmer]), 180 ms with 3,000 names and
## no card art on the machine. The list is the same, in the same order; the
## files are looked for a little each frame ([member CardArtWarmer.find_usec])
## and decoded as before.

const SAVES := "user://adventure_tests_c1207s_world_warm"

var screen: WorldScreen
var holder: Node
var budget := 0


func before_each() -> void:
	budget = CardArtWarmer.find_usec
	AdventurePlayer.saves_folder = SAVES
	var setup := AdventureSetup.new()
	setup.player_name = "Goya"
	setup.color = "red"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	screen = WorldScreen.new()
	screen.record = setup.resolve({})
	add_child_autofree(screen)
	holder = Node.new()
	add_child_autofree(holder)
	await get_tree().process_frame
	screen.set_process(false)


func after_each() -> void:
	CardArtWarmer.find_usec = budget
	for child in get_tree().root.get_children():
		if child is CardArtWarmer:
			child.free()
	AdventurePlayer.finish_saves()
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER


## The list as it was made before (an Array's walk for each name).
func _as_before(player: AdventurePlayer) -> Array[String]:
	var in_use: Array[String] = []
	var others: Array[String] = []
	for entry in player.cards:
		var card_name := String(entry.get("card", ""))
		if (entry.get("decks", []) as Array).has(player.current_deck):
			in_use.append(card_name)
		elif not others.has(card_name):
			others.append(card_name)
	others.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	in_use.append_array(others)
	return in_use


func _many_names(count: int) -> Array[String]:
	CardRegistry.ensure_loaded()
	var out: Array[String] = []
	for card_name in CardRegistry.all_names():
		out.append(String(card_name))
		if out.size() >= count:
			break
	return out


func test_the_list_is_the_same_in_the_same_order() -> void:
	var player := screen.player
	var names := _many_names(300)
	player.cards = []
	for i in 900:
		var decks := []
		if i % 11 == 0:
			decks = [player.current_deck]
		elif i % 7 == 0:
			decks = [2]
		player.cards.append({"card": names[(i * 37) % names.size()], "decks": decks})
	player.cards.append({"card": "Forest", "decks": [player.current_deck]})
	player.cards.append({"card": "Forest", "decks": []})
	player.cards.append({"card": "Air Elemental", "decks": [2]})
	player.cards.append({"card": "air Elemental", "decks": []})
	var now := screen._cards_to_warm()
	assert_eq(now, _as_before(player), "the same names, the same order, the same repeats")


func test_the_files_are_looked_for_a_little_each_frame() -> void:
	if not CardArtWarmer.runs_here():
		pass_test("no worker here: nothing is warmed")
		return
	var names := _many_names(400)
	CardArtWarmer.find_usec = 0
	var warmer := CardArtWarmer.warm(holder, names)
	assert_not_null(warmer, "a warmer, still finding")
	assert_eq(warmer._finder.at, 1, "one name looked at on the asking frame")
	assert_false(warmer.finished())
	var frames := 0
	while is_instance_valid(warmer) and warmer._finder != null and frames < 1000:
		await get_tree().process_frame
		frames += 1
	assert_gt(frames, 1, "the rest over the frames after")
	var whole := CardArtWarmer._job_for(names)
	if is_instance_valid(warmer) and warmer._job != null:
		assert_eq(warmer._job.paths, whole.paths, "the files found are the ones found at once, in order")
	else:
		assert_eq(whole.paths, [] as Array[String], "nothing found: nothing to decode")
	while is_instance_valid(warmer) and not warmer.finished():
		await get_tree().process_frame


func test_the_same_job_as_at_once() -> void:
	var names := _many_names(500)
	names.append(names[0])
	names.append("No Such Card Anywhere")
	var finder := CardArtWarmer.Finder.new(names, false)
	var steps := 1
	while not finder.step(0):
		steps += 1
	assert_gt(steps, 1, "found over several steps")
	var whole := CardArtWarmer._job_for(names)
	assert_eq(finder.job.paths, whole.paths)
	assert_eq(finder.job.skin_names, whole.skin_names)
	assert_eq(finder.job.images.size(), finder.job.paths.size())
	assert_true(finder.job.paths.size() <= CardArtWarmer.MOST)


func test_a_registry_rebuilt_while_finding_drops_the_warm() -> void:
	if not CardArtWarmer.runs_here():
		pass_test("no worker here")
		return
	CardArtWarmer.find_usec = 0
	var warmer := CardArtWarmer.warm(holder, _many_names(200))
	assert_not_null(warmer)
	CardRegistry.revision += 1
	for i in 5:
		await get_tree().process_frame
	CardRegistry.revision -= 1
	assert_false(is_instance_valid(warmer), "dropped, and gone")


func test_a_short_list_is_found_on_the_asking_frame() -> void:
	if not CardArtWarmer.runs_here():
		pass_test("no worker here")
		return
	var names: Array[String] = ["No Such Card Anywhere", "Nor This One"]
	assert_null(CardArtWarmer.warm(holder, names), "nothing to decode: no warmer, as before")
