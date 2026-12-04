extends GutTest
## RANDOM QUEST SPELL ON SCREEN (the owner, 2026-12-04: *"With on - the pick
## button is replaced by random spell selection button and then with some
## nice small random art the random Card is selected :)"*) — at the card
## quest's town ([method WorldScreen.visit]):
##   1. off: the picker as before — it opens on arriving, the town's choice
##      "Give a card for the quest";
##   2. on: nothing opens and nothing is taken on arriving; the keeper asks,
##      the choice reads "Give a random spell";
##   3. on, headless (no transitions): the choice gives the card the dice
##      draw at once — the picker's reward, words, journal and link;
##   4. on, with the transitions: the card is given first, then the reel
##      shows it, slowing to the card drawn; a click anywhere skips it (and
##      reaches nothing under it), a key too (Escape leaves no town), left
##      alone it runs out in about 1.5 s; the card never changes;
##   5. the reel's flicks end on the card drawn, never the same card twice
##      running; one card alone flicks between its back and its face.

const SAVES := "user://adventure_tests_c1204_random_quest_ui"

var screen: WorldScreen
var destination := -1
var fits: Array[String] = []
var other := ""


func before_each() -> void:
	AdventurePlayer.saves_folder = SAVES
	TileReveal.forced = 0
	get_viewport().gui_release_focus()
	var setup := AdventureSetup.new()
	setup.player_name = "Goya"
	setup.color = "red"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	setup.random_quest_spell = true
	screen = load("res://game/adventure/world/world_screen.tscn").instantiate()
	screen.record = setup.resolve({})
	add_child_autofree(screen)
	await wait_process_frames(3)
	# The world's clock stands: no tick spends the quest's days or the dice.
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
	var priced: Array = []
	fits.clear()
	other = ""
	for card_name in CardRegistry.all_names():
		if not CardTrade.in_adventure(String(card_name)):
			continue
		var f := CardValue.facts(CardRegistry.get_card(card_name))
		if int(f.get("color", 0)) & 16 != 0 and int(f.get("type", 0)) & wanted != 0:
			priced.append([CardValue.price_of(f), String(card_name)])
		elif other == "" and int(f.get("color", 0)) & 16 == 0 and int(f.get("type", 0)) & CardValue.LAND == 0:
			other = String(card_name)
	priced.sort()
	for entry: Array in priced:
		fits.append(String(entry[1]))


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


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = pressed
		Input.parse_input_event(key)
		Input.flush_buffered_events()


func _click(at: Vector2) -> void:
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		click.position = at
		click.global_position = at
		click.pressed = pressed
		Input.parse_input_event(click)
		Input.flush_buffered_events()


## The hero holds a cheap spare card of the kind, a dear one in deck 1, a
## spare one and one that does not fit; they walk into the quest's town.
func _arrive() -> VisitPane:
	screen.player.cards = [{"card": fits[fits.size() - 1], "decks": [0]}, {"card": other, "decks": [0]},
		{"card": fits[0], "decks": []}, {"card": fits[1], "decks": []}]
	var town := screen.visit(_tile(destination)) as VisitPane
	await wait_process_frames(2)
	return town


func _choice(town: VisitPane) -> Button:
	return town.find_child("Choice_" + WorldScreen.QUEST_CARD_ACTION, true, false) as Button


## What the dice now draw, read off a copy of the hero — the hero's own
## dice untouched.
func _will_draw() -> String:
	var copy := AdventurePlayer.from_dict(JSON.parse_string(JSON.stringify(screen.player.to_dict())))
	return Quests.draw_card_for_quest(copy)


func _held(card_name: String) -> int:
	var count := 0
	for entry: Dictionary in screen.player.cards:
		if String(entry["card"]) == card_name:
			count += 1
	return count


func test_off_the_picker_as_before() -> void:
	screen.player.random_quest_spell = false
	var town := await _arrive()
	assert_true(WorldScreen._alive(screen._quest_card), "the picker opens on arriving")
	assert_eq(_choice(town).text, WorldScreen.QUEST_CARD_CHOICE)
	assert_eq(screen.player.cards.size(), 4, "nothing taken")
	assert_null(screen._quest_reel)


func test_on_the_town_asks_and_offers_the_random_choice() -> void:
	var town := await _arrive()
	assert_false(WorldScreen._alive(screen._quest_card), "no picker")
	assert_true(town.visible, "the town's own pane")
	assert_eq(town.words(), Quests.ASK_WORDS % Quests.spell_name(4, destination))
	var choice := _choice(town)
	assert_not_null(choice)
	assert_eq(choice.text, WorldScreen.QUEST_RANDOM_CHOICE)
	assert_eq(screen.player.cards.size(), 4, "nothing taken on arriving")
	assert_true(Quests.has_quest(screen.player))


func test_on_headless_the_choice_gives_the_dice_s_card_at_once() -> void:
	var player := screen.player
	var town := await _arrive()
	player.dice = 4242
	var expected := _will_draw()
	assert_ne(expected, "")
	assert_ne(expected, other)
	var red := int(player.amulets["red"])
	var before := _held(expected)
	_choice(town).pressed.emit()
	assert_null(screen._quest_reel, "no reel headless")
	await wait_process_frames(3)
	assert_eq(_held(expected), before - 1, "the card the dice drew went")
	assert_eq(player.cards.size(), 3)
	assert_false(Quests.has_quest(player), "the quest is done")
	assert_eq(int(player.amulets["red"]), red + 1, "the picker's amulet")
	assert_true(TownStatus.linked(screen.world, destination), "and its link")
	var again := screen._visit as VisitPane
	assert_true(again != null and again.visible, "the town again")
	assert_string_contains(again.words(), "The people are pleased to receive the %s spell." % expected)
	assert_null(_choice(again), "no card asked any more")
	assert_eq(String(player.journal[player.journal.size() - 1].get("text", "")),
		"Completed quest at %s" % WorldNames.site_name(screen.world, destination))


func test_on_the_reel_shows_the_card_given_and_a_click_skips_it() -> void:
	TileReveal.forced = 1
	var player := screen.player
	var town := await _arrive()
	player.dice = 99991
	var expected := _will_draw()
	var before := _held(expected)
	_choice(town).pressed.emit()
	var reel := screen._quest_reel
	assert_true(WorldScreen._alive(reel), "the reel is up")
	assert_eq(reel.drawn, expected, "it shows the dice's card")
	assert_eq(reel.shown[reel.shown.size() - 1], expected, "and stops on it")
	assert_false(Quests.has_quest(player), "the card was given before the reel")
	assert_eq(player.cards.size(), 3)
	assert_true(screen.modal(), "the reel holds the screen")
	await wait_process_frames(2)
	assert_false(reel.stopped(), "still turning")
	# A click on the town's Leave under it: the reel's, not the town's.
	var leave := town.find_child("Choice_leave", true, false) as Control
	var at := leave.get_global_rect().get_center() if leave != null else Vector2(20, 20)
	_click(at)
	assert_true(reel.stopped(), "a click skips it")
	assert_eq(reel.showing(), expected, "on the card drawn")
	await wait_process_frames(3)
	assert_false(WorldScreen._alive(reel), "gone")
	var again := screen._visit as VisitPane
	assert_true(again != null and again.visible, "the town again, not left")
	assert_string_contains(again.words(), "The people are pleased to receive the %s spell." % expected)
	assert_eq(_held(expected), before - 1, "the card shown is the card that went")


func test_on_a_key_skips_it_and_escape_leaves_no_town() -> void:
	TileReveal.forced = 1
	var town := await _arrive()
	_choice(town).pressed.emit()
	var reel := screen._quest_reel
	assert_true(WorldScreen._alive(reel))
	var drawn := reel.drawn
	_key(KEY_ESCAPE)
	assert_true(reel.stopped(), "a key skips it")
	await wait_process_frames(3)
	assert_false(WorldScreen._alive(reel))
	var again := screen._visit as VisitPane
	assert_true(again != null and again.visible, "Escape was the reel's: the town is still there")
	assert_string_contains(again.words(), "The people are pleased to receive the %s spell." % drawn)


func test_on_the_reel_runs_out_by_itself() -> void:
	TileReveal.forced = 1
	var town := await _arrive()
	_choice(town).pressed.emit()
	var reel := screen._quest_reel
	var drawn := reel.drawn
	var began := Time.get_ticks_msec()
	while WorldScreen._alive(reel) and Time.get_ticks_msec() - began < 4000:
		await wait_process_frames(1)
	var took := (Time.get_ticks_msec() - began) / 1000.0
	gut.p("the reel ran %.2f s" % took)
	assert_false(WorldScreen._alive(reel), "it ran out")
	assert_gt(took, QuestCardReel.length() - 0.1, "about its length")
	assert_string_contains((screen._visit as VisitPane).words(),
		"The people are pleased to receive the %s spell." % drawn)


func test_the_reel_plays_only_with_the_transitions() -> void:
	TileReveal.forced = -1
	assert_false(QuestCardReel.wanted(), "never headless")
	TileReveal.forced = 0
	assert_false(QuestCardReel.wanted())
	TileReveal.forced = 1
	assert_true(QuestCardReel.wanted())


func test_the_flicks_end_on_the_card_drawn() -> void:
	var rng := RandomNumberGenerator.new()
	var three: Array[String] = [fits[0], fits[1], fits[2]]
	for i in 20:
		rng.seed = i
		var drawn := three[i % 3]
		var out := QuestCardReel.flicks(three, drawn, rng)
		assert_eq(out.size(), QuestCardReel.FLICKS)
		assert_eq(out[out.size() - 1], drawn, "the last is the card drawn")
		for j in out.size() - 1:
			assert_ne(out[j], out[j + 1], "never the same twice running")
			assert_true(three.has(out[j]), "only the cards that fit")
	var one: Array[String] = [fits[0]]
	var alone := QuestCardReel.flicks(one, fits[0], rng)
	assert_eq(alone[alone.size() - 1], fits[0])
	assert_eq(alone[alone.size() - 2], "", "its back before its face")
	var times := QuestCardReel.timeline(QuestCardReel.FLICKS)
	for j in QuestCardReel.FLICKS - 1:
		assert_lt(times[j + 1] - times[j] - 0.0001, QuestCardReel.SLOWEST, "no flick slower than the slowest")
	assert_gt(times[2] - times[1], times[1] - times[0] - 0.0001, "slower and slower")
	assert_almost_eq(QuestCardReel.length(), 1.5, 0.2, "about 1.5 s")
