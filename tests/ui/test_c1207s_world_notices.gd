extends GutTest
## THE STAKE WARNING AND A NOTICE SAID IN THE SAME MOMENT (the smoothness
## campaign of 2026-12-07, smoothadv 2): the handicaps' warning ([method
## WorldScreen._stake_words]) used to replace whatever the world had just
## said — Ironman's "the duel you left was lost. Lost: …" on load, "Deck 1:
## 40 cards" after the spellbook — so the player never read it. Both are
## shown now, the earlier words first ([method WorldHud.say_after]); the
## owner's pick B is otherwise as it was (the same moments, the same words).

const SAVES := "user://adventure_tests_c1207s_world_notices"
const HALL := "user://adventure_tests_c1207s_world_notices_hall.json"

var viewport: SubViewport
var screen: WorldScreen
var other: SubViewport


func before_each() -> void:
	AdventurePlayer.saves_folder = SAVES
	HallOfFame.file = HALL
	screen = await _world(false)


func after_each() -> void:
	AdventurePlayer.finish_saves()
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	DirAccess.remove_absolute(HALL)
	DirAccess.remove_absolute(HALL + ".bak")
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER
	HallOfFame.file = HallOfFame.FILE
	Ironman.duel_held = false


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


func _world(ironman: bool) -> WorldScreen:
	var setup := AdventureSetup.new()
	setup.player_name = "Ilse"
	setup.color = "white"
	setup.difficulty = 1
	setup.walker = "female"
	setup.seed_text = "12345"
	setup.ironman = ironman
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	viewport.gui_disable_input = false
	add_child_autofree(viewport)
	var world := WorldScreen.new()
	world.record = setup.resolve({})
	viewport.add_child(world)
	await _frames(3)
	world.set_process(false)
	return world


## Handicaps (one color, white) that leave [param whites] white stakes.
func _few_stakes(player: AdventurePlayer, whites: Array) -> void:
	player.cards = []
	for i in 17:
		player.cards.append({"card": "Plains", "decks": [0]})
	for card_name in whites:
		player.cards.append({"card": card_name, "decks": [0]})
	for i in 30:
		player.cards.append({"card": "Grizzly Bears", "decks": []})
	player.handicaps = Handicaps.cleaned({Handicaps.COLORS: "white"})


func test_a_notice_said_in_the_same_moment_stays_before_the_warning() -> void:
	_few_stakes(screen.player, ["Savannah Lions", "White Knight"])
	var warning := DeckRescue.stake_warning(screen.player)
	assert_eq(warning, DeckRescue.STAKES_LOW % "2 cards", "control: the handicaps leave two stakes")
	screen.hud.say("Deck 1: 40 cards")
	screen._stakes_due = true
	screen._sync_rest()
	var said := screen.hud.notice()
	assert_string_contains(said, "Deck 1: 40 cards", "the earlier words still shown")
	assert_string_contains(said, warning, "and the warning")
	assert_lt(said.find("Deck 1"), said.find(warning), "the earlier words first")


func test_the_warning_alone_when_nothing_was_said_or_long_ago() -> void:
	_few_stakes(screen.player, ["Savannah Lions", "White Knight"])
	screen.hud._notice.visible = false
	screen._stakes_due = true
	screen._sync_rest()
	assert_eq(screen.hud.notice(), DeckRescue.STAKES_LOW % "2 cards", "nothing showing: the warning alone")
	# Words said long enough ago to be fading are not said again.
	screen._stakes_said = ""
	screen.hud.say("Saved.")
	screen.hud._notice_at -= int(WorldHud.NOTICE_SECONDS * 1000.0) + 1
	screen._stakes_due = true
	screen._sync_rest()
	assert_eq(screen.hud.notice(), DeckRescue.STAKES_LOW % "2 cards", "an old notice: the warning alone, as before")


func test_no_stake_said_every_time_is_never_doubled() -> void:
	_few_stakes(screen.player, [])
	screen._stakes_due = true
	screen._sync_rest()
	assert_eq(screen.hud.notice(), DeckRescue.STAKES_NONE)
	screen._stakes_due = true
	screen._sync_rest()
	assert_eq(screen.hud.notice(), DeckRescue.STAKES_NONE, "said again, not twice over")
	screen.hud.say("Deck 1: 40 cards")
	screen._stakes_due = true
	screen._sync_rest()
	screen._stakes_due = true
	screen._sync_rest()
	assert_eq(screen.hud.notice(), "Deck 1: 40 cards\n" + DeckRescue.STAKES_NONE, "each said once")


func test_the_spellbook_s_count_and_the_warning_both_show() -> void:
	_few_stakes(screen.player, [])
	screen._stakes_due = false
	screen.open_spellbook()
	await _frames(3)
	assert_true(screen.building())
	screen._deck_closed()
	var at_once := screen.hud.notice()
	await _frames(3)
	screen._sync_rest()
	var said := screen.hud.notice()
	assert_true(at_once.begins_with("Deck 1:"), "control: the deck's count said as the builder closes: %s" % at_once)
	assert_true(said.begins_with(at_once), "the count still shown: %s" % said)
	assert_true(said.ends_with(DeckRescue.STAKES_NONE), "the warning after it: %s" % said)


## The real case of the finding: an Ironman adventure under handicaps,
## closed in a duel that staked a card; on load the loss line and the
## warning are both read.
func test_ironman_s_loss_line_on_load_is_not_replaced() -> void:
	viewport.queue_free()
	await _frames(2)
	screen = await _world(true)
	var player := screen.player
	_few_stakes(player, ["Savannah Lions", "White Knight", "Pearled Unicorn"])
	var row := 0
	var dice := MsvcRandom.new(11)
	for i in 50:
		row = CreatureBook.pick(dice, 2, 8)
		if CreatureBook.gives_spoils(row):
			break
	var meeting := {"slot": 3, "row": row, "color": 2, "hero_ante": ["White Knight"] as Array[String],
		"hero_ante_at": [18] as Array[int], "special": false, "strength": CreatureBook.strength(row)}
	Ironman.begin_duel(player, IronmanDuels.meeting_record(meeting), IronmanDuels.save_of(screen))
	AdventurePlayer.finish_saves()
	var path := player.save_path(AdventurePlayer.AUTOSAVE)
	Ironman.duel_held = false
	viewport.queue_free()
	await _frames(3)
	AdventurePlayer.forget_saves()
	var refusal: Array[String] = []
	var world := LoadAdventureScreen.open_save(path, refusal)
	assert_not_null(world, "the save opens: %s" % [refusal])
	if world == null:
		return
	other = SubViewport.new()
	other.size = Vector2i(1280, 800)
	add_child_autofree(other)
	other.add_child(world)
	await _frames(3)
	var said := world.hud.notice()
	var lost := Ironman.DUEL_LOST + " Lost: White Knight."
	assert_string_contains(said, lost, "the loss line and the card lost are read")
	assert_string_contains(said, DeckRescue.STAKES_LOW % "2 cards", "the warning too")
	assert_lt(said.find(lost), said.find("Your handicaps"), "the loss first")
	world.set_process(false)
