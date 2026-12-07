extends GutTest
## THE WARNING BEFORE THE LAST STAKE ON A REAL WORLD SCREEN (the owner,
## 2026-12-07: "Make the ante warning B !"): the world says it as it opens
## and as it comes back from a pane, the count once per change, "no card to
## stake" every time; Edit deck says it as it opens. [method
## WorldScreen._stake_words], [method DeckRescue.stake_warning].

const SAVES := "user://adventure_tests_c1207_lead_stakes"

var viewport: SubViewport
var screen: WorldScreen


func before_each() -> void:
	AdventurePlayer.saves_folder = SAVES
	var setup := AdventureSetup.new()
	setup.player_name = "Ilse"
	setup.color = "green"
	setup.difficulty = 1
	setup.walker = "female"
	setup.seed_text = "12345"
	setup.handicaps = {Handicaps.EXCLUDED: ["Serra Angel"]}
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	viewport.gui_disable_input = false
	add_child_autofree(viewport)
	screen = WorldScreen.new()
	screen.record = setup.resolve({})
	viewport.add_child(screen)
	await _frames(3)
	screen.set_process(false)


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


func _own(cards: Array) -> void:
	screen.player.cards.clear()
	for card_name in cards:
		screen.player.cards.append({"card": card_name, "decks": [0]})


func _said_now() -> String:
	screen.hud._notice.text = ""
	screen._stakes_due = true
	screen._sync_rest()
	return screen.hud._notice.text


func test_the_world_says_the_count_once_and_the_last_every_time() -> void:
	assert_false(screen.player.handicaps.is_empty(), "the handicaps came with the setup")
	_own(["Grizzly Bears", "Grizzly Bears", "Serra Angel", "Serra Angel", "Forest"])
	assert_eq(_said_now(), DeckRescue.STAKES_LOW % "2 cards", "said as the world comes back")
	assert_eq(_said_now(), "", "the same count is not said again")
	_own(["Grizzly Bears", "Serra Angel", "Forest"])
	assert_eq(_said_now(), DeckRescue.STAKES_LOW % "1 card", "a new count is said")
	_own(["Serra Angel", "Forest"])
	assert_eq(_said_now(), DeckRescue.STAKES_NONE)
	assert_eq(_said_now(), DeckRescue.STAKES_NONE, "no stake left: said every time")
	_own(["Grizzly Bears", "Grizzly Bears", "Llanowar Elves", "Giant Growth", "Serra Angel"])
	assert_eq(_said_now(), "", "enough again: nothing")
	_own(["Grizzly Bears", "Serra Angel"])
	assert_eq(_said_now(), DeckRescue.STAKES_LOW % "1 card", "said again after it was enough")


func test_a_pane_closing_looks_again_and_the_deck_builder_says_it() -> void:
	_own(["Grizzly Bears", "Serra Angel", "Serra Angel", "Forest"])
	screen._stakes_due = false
	var builder := screen.show_deck()
	assert_not_null(builder)
	await _frames(2)
	assert_string_contains(builder._status_label.text, DeckRescue.STAKES_LOW % "1 card", "Edit deck says it")
	screen._stakes_said = ""
	screen.hud._notice.text = ""
	builder.closed.emit()
	await _frames(2)
	screen._sync_rest()
	screen._sync_rest()
	assert_false(screen.building())
	assert_string_contains(screen.hud._notice.text, DeckRescue.STAKES_LOW % "1 card", "the world back, it looks again")


func test_a_hero_with_stakes_enough_hears_nothing() -> void:
	assert_eq(_said_now(), "", "a new hero's first deck holds stakes enough")
