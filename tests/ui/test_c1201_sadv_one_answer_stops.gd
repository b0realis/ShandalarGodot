extends GutTest
## STOPS WITH ONE ANSWER CUT (smoothness campaign of 2026-12-01, sa-4):
## the quest taken, the town is back at once with its deadline under the
## town's words — no page of its own with only "Leave"; from 450 cards in
## the bag a won duel says the bag's count under a page it shows anyway —
## the cards won, the clue — not on a page of its own; the bag's page is
## left only where it names the cards a full bag lost after the clue's
## question. (The World Magic seller on leaving a town waits for the
## owner's ruling: untouched.)

class Probe extends WorldScreen:
	func _go_to_title() -> void:
		_leaving = true


const SAVES := "user://adventure_tests_c1201_sadv_stops"

var viewport: SubViewport
var screen: Probe


func before_each() -> void:
	AdventurePlayer.saves_folder = SAVES
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	viewport.gui_disable_input = false
	add_child_autofree(viewport)
	var setup := AdventureSetup.new()
	setup.player_name = "Stop Cutter"
	setup.color = "red"
	setup.difficulty = 0
	setup.walker = "male"
	setup.seed_text = "2468"
	screen = Probe.new()
	screen.record = setup.resolve({})
	viewport.add_child(screen)
	await _frames(3)
	screen.player.monsters = [] as Array
	screen.player.monster_timer = 4   # not a special meeting
	screen.player.gold = 1000
	screen.player.cards = []
	for i in 10:
		screen.player.cards.append({"card": "Mountain", "decks": [0]})
	for i in 10:
		screen.player.cards.append({"card": "Hill Giant", "decks": [0]})
	screen.player.current_deck = 0


func after_each() -> void:
	AdventurePlayer.finish_saves()
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


func _press(node: Control) -> void:
	var at := node.get_global_rect().get_center()
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		click.position = at
		click.global_position = at
		viewport.push_input(click, true)


func _choose(pane: Control, id: String) -> void:
	var button := pane.find_child("Choice_" + id, true, false) as Button
	assert_not_null(button, "a choice %s" % id)
	if button != null:
		_press(button)
	await _frames(3)


# ------------------------------------------------------------ the quest --

func test_the_quest_taken_the_town_is_back_with_its_deadline() -> void:
	var town := -1
	for slot in screen.world.sites.size():
		if TownStatus.is_town(screen.world, slot) and not TownStatus.ruled(screen.world, slot):
			town = slot
			break
	var destination := -1
	for slot in screen.world.sites.size():
		if slot != town and TownStatus.is_town(screen.world, slot):
			destination = slot
			break
	var tile := Vector2i(int(screen.world.sites[town]["x"]), int(screen.world.sites[town]["y"]))
	screen.player.position = tile * 32 + Vector2i(16, 16)
	screen.player.quest = {}
	var visit := screen.visit(tile)
	await _frames()
	var said := visit.words()
	screen.player.quest_offer = {"type": Quests.LETTER_AMULET, "destination": destination, "color": 2, "at": town}
	visit.left.emit("quest")
	await _frames()
	var wise := screen.find_child("WiseManPane", true, false) as WiseManPane
	assert_not_null(wise, "the wise man's offer")
	await _choose(wise, "accept")
	assert_true(Quests.has_quest(screen.player), "the quest taken")
	assert_false(is_instance_valid(wise) and wise.is_inside_tree(), "no page of its own after it")
	var back := screen.find_children("VisitPane", "VisitPane", false, false)
	assert_eq(back.size(), 1, "the town's pane again, at once")
	if back.size() == 1:
		var words := (back[0] as VisitPane).words()
		assert_true(words.begins_with(said), "the town's own words first")
		assert_string_ends_with(words, "You have %d days to complete the quest." % (Quests.UNITS[Quests.LETTER_AMULET] / 8),
			"and the deadline under them")
	assert_eq(screen.player.last_town, town, "the wise man heard in this town")


# -------------------------------------------------------- the bag's note --

## A creature by the hero, met; [param clues] the place's clues (0: the
## cards or the clue are asked for).
func _meet(clues: int) -> EncounterPane:
	for slot in screen.world.encounters:
		(slot as Dictionary)["clues"] = clues
	var at := screen.player.position + Vector2i(6, 0)
	screen.player.monsters.append({"slot": 0, "kind": "creature", "creature": 1, "x": at.x, "y": at.y,
		"color": 1, "heading": 0, "frame": 0})
	var pane := screen.meet_creature(0) as EncounterPane
	assert_not_null(pane, "the meeting's pane")
	await _frames(3)
	await _choose(pane, "duel")
	if pane.step == "special":
		await _choose(pane, "fight")
	var host := pane.duel_host()
	assert_not_null(host, "the duel over the world")
	if host != null:
		host.duel.game.concede(1)
	await _frames(3)
	return pane


func _fill_bag(count: int) -> void:
	while screen.player.cards.size() < count:
		screen.player.cards.append({"card": "Plains", "decks": []})


## The pages a win shows from here, by step, Go on taken on each.
func _pages(pane: EncounterPane) -> Array[String]:
	var steps: Array[String] = []
	for i in 10:
		if not is_instance_valid(pane) or pane.done():
			break
		steps.append(pane.step)
		var go := pane.find_child("Choice_go", true, false) as Button
		if go == null:
			break
		_press(go)
		await _frames(3)
	return steps


func test_the_bags_count_is_said_under_the_cards_won() -> void:
	_fill_bag(460)
	var pane := await _meet(7)
	assert_eq(pane.step, "cards")
	assert_string_contains(pane.note(), "you currently have %d" % int(pane.spoils["bag"]),
		"the bag's count under the cards won")
	assert_string_contains(pane.note(), "Your magic bag only holds 500 spells")
	var steps := await _pages(pane)
	assert_false("bag" in steps, "no page of its own: %s" % [steps])


func test_the_bags_count_is_said_under_the_clue() -> void:
	_fill_bag(460)
	var pane := await _meet(0)
	assert_eq(pane.choice_ids(), ["cards", "clue"] as Array[String])
	await _choose(pane, "clue")
	assert_eq(pane.step, "clue")
	assert_string_contains(pane.note(), "you currently have %d" % int(pane.spoils["bag"]))
	var steps := await _pages(pane)
	assert_false("bag" in steps, "no page of its own: %s" % [steps])


func test_the_cards_taken_over_the_clue_need_no_bag_page_when_none_is_lost() -> void:
	_fill_bag(460)
	var pane := await _meet(0)
	await _choose(pane, "cards")
	var open := is_instance_valid(pane) and not pane.done()
	assert_true(not open or pane.step != "bag", "nothing lost: no page for the count alone")
	if open:
		assert_string_contains(pane.note(), "you currently have", "said under the next page")
	else:
		assert_string_contains(screen.hud._notice.text, "you currently have", "or on the panel")


func test_a_bag_under_450_says_nothing() -> void:
	var pane := await _meet(7)
	assert_eq(pane.step, "cards")
	assert_false(pane.note().contains("currently have"), "control: no note below 450")
