extends GutTest
## THE RESULT PANES SAY WHAT AN EXCHANGE CHANGED (the owner's player report
## of 2026-11-29): a creature met on the world ([EncounterPane]) and a ruled
## town's duel ([RuledTownPane]) held over the world ([WorldDuels]) — the
## duel's owner changes made in its own game, the duel won, and the page
## after it saying each card ("You now own %s." / "%s is lost to the %s."),
## the collection changed for good. The host reads the stakes as dealt
## ([member DuelReport.stakes]): the creature's stake the hero took is
## gained once.

## A world screen that counts its saves.
class Probe extends WorldScreen:
	var saves := 0

	func _write_autosave() -> String:
		saves += 1
		return super()

	func _go_to_title() -> void:
		_leaving = true


const SAVES := "user://adventure_tests_c1127f_spoils"

var viewport: SubViewport
var screen: Probe
var results: Array = []


func before_each() -> void:
	AdventurePlayer.saves_folder = SAVES
	RuledTowns.forget()
	var setup := AdventureSetup.new()
	setup.player_name = "Pane Trader"
	setup.color = "red"
	setup.difficulty = 0
	setup.walker = "male"
	setup.seed_text = "2468"
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	viewport.gui_disable_input = false
	add_child_autofree(viewport)
	screen = Probe.new()
	screen.record = setup.resolve({})
	viewport.add_child(screen)
	await _frames(3)
	screen.player.monsters = [] as Array
	screen.player.monster_timer = 4   # not a special meeting
	screen.player.siege_timer = 0
	screen.player.gold = 1000
	var cards: Array = []
	for i in 10:
		cards.append("Mountain")
	for i in 6:
		cards.append("Lightning Bolt")
	for i in 4:
		cards.append("Hill Giant")
	screen.player.cards = []
	for card_name in cards:
		screen.player.cards.append({"card": String(card_name), "decks": [0]})
	screen.player.current_deck = 0
	for slot in screen.world.encounters:
		(slot as Dictionary)["clues"] = 7
	results = []


func after_each() -> void:
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


func _count(card_name: String) -> int:
	var n := 0
	for entry in screen.player.cards:
		if String((entry as Dictionary)["card"]) == card_name:
			n += 1
	return n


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


func _go(pane: Control) -> void:
	var go := pane.find_child("Choice_go", true, false) as Button
	assert_not_null(go, "Continue")
	if go != null:
		_press(go)
	await _frames()


## In [param game]: the hero's first Hill Giant dealt given to
## the creature, the creature's top card given to the hero, and the
## creature's stake made the hero's (a Darkpact's "You own target card in
## the ante"). The names given and taken.
func _exchange(game: MtgGame) -> Array[String]:
	var giant: CardInstance = null
	for inst in game.players[0].library + game.players[0].hand:
		if (inst as CardInstance).data.card_name == "Hill Giant":
			giant = inst
			break
	assert_not_null(giant, "a Hill Giant dealt")
	var theirs: CardInstance = game.players[1].library.back()
	var stake: CardInstance = game.players[1].ante[0]
	game.change_owner(giant, 1)
	game.change_owner(theirs, 0)
	game.change_owner(stake, 0)
	return [theirs.printed_data.card_name, stake.printed_data.card_name] as Array[String]


# ------------------------------------------------------ a creature met --

func test_a_meetings_pane_says_the_exchange_and_the_stake_comes_once() -> void:
	var at := screen.player.position + Vector2i(6, 0)
	screen.player.monsters.append({"slot": 0, "kind": "creature", "creature": 1, "x": at.x, "y": at.y,
		"color": 1, "heading": 0, "frame": 0})
	var pane := screen.meet_creature(0) as EncounterPane
	assert_not_null(pane, "the meeting's pane")
	pane.finished.connect(func(result: int) -> void: results.append(result))
	await _frames()
	var button := pane.find_child("Choice_duel", true, false) as Button
	_press(button)
	await _frames()
	var host := pane.duel_host()
	assert_not_null(host, "the duel over the world")
	var giants := _count("Hill Giant")
	var owned := screen.player.cards.size()
	var taken := _exchange(host.duel.game)
	host.duel.game.concede(1)
	await _frames(3)
	assert_eq(pane.step, "exchanged", "the exchange said first")
	assert_string_contains(pane.words(), "You now own %s." % taken[0])
	assert_string_contains(pane.words(), "You now own %s." % taken[1])
	assert_string_contains(pane.words(), "Hill Giant is lost to the Witch.")
	var won: Array = pane.spoils["cards"]
	await _go(pane)
	assert_eq(pane.step, "cards", "then the cards won")
	for i in 10:
		if not is_instance_valid(pane) or pane.done():
			break
		await _go(pane)
	await _frames(3)
	assert_eq(results, [EncounterPane.WON])
	assert_eq(_count("Hill Giant"), giants - 1, "the Giant given is the creature's")
	assert_eq(screen.player.cards.size(), owned - 1 + 1 + won.size(),
		"the card taken, and the cards won with the stake among them once")


# ---------------------------------------------------------- a ruled town --

func test_a_ruled_towns_pane_says_the_exchange() -> void:
	var town := -1
	for slot in screen.world.sites.size():
		if int(screen.world.sites[slot]["type"]) == ShandalarWorld.TOWN:
			town = slot
			break
	TownStatus.take(screen.world, town, 4)
	var pane := RuledTowns.open(screen, town) as RuledTownPane
	assert_not_null(pane, "the town's pane")
	pane.finished.connect(func(result: int) -> void: results.append(result))
	await _frames(3)
	var host := pane.duel_host()
	assert_not_null(host, "the duel over the world")
	var giants := _count("Hill Giant")
	var taken := _exchange(host.duel.game)
	host.duel.game.concede(1)
	await _frames(3)
	assert_eq(pane.step, "exchanged", "the exchange said first")
	assert_string_contains(pane.words(), "You now own %s." % taken[0])
	await _go(pane)
	assert_eq(pane.step, "freed", "then the town freed")
	await _go(pane)
	await _frames(3)
	assert_eq(_count("Hill Giant"), giants - 1)
	assert_eq(_count(taken[1]) >= 1, true, "the town's prize the hero's")


## The ante as on paper: a card the duel put into the hero's ante (Contract
## from Below's "ante the top card") is lost with the stake, each on its own
## "Lost this card" page.
func test_a_meetings_pane_shows_each_card_lost_with_the_ante() -> void:
	for i in 10:
		screen.player.cards.append({"card": "Mountain", "decks": [0]})   # 30: no land lent
	var at := screen.player.position + Vector2i(6, 0)
	screen.player.monsters.append({"slot": 0, "kind": "creature", "creature": 1, "x": at.x, "y": at.y,
		"color": 1, "heading": 0, "frame": 0})
	var pane := screen.meet_creature(0) as EncounterPane
	pane.finished.connect(func(result: int) -> void: results.append(result))
	await _frames()
	var staked := String((pane.meeting["hero_ante"] as Array)[0])
	_press(pane.find_child("Choice_duel", true, false) as Button)
	await _frames()
	var host := pane.duel_host()
	var top := host.duel.game.ante_top_of_library(0)
	assert_not_null(top, "a card put into the ante")
	var owned := screen.player.cards.size()
	host.concede()
	await _frames(3)
	assert_eq(pane.step, "lost")
	assert_eq(pane.stage.cards_shown(), [staked] as Array[String])
	await _go(pane)
	assert_eq(pane.step, "lost")
	assert_eq(pane.stage.cards_shown(), [top.printed_data.card_name] as Array[String])
	assert_string_contains(pane.words(), "Lost this card")
	for i in 4:
		if not is_instance_valid(pane) or pane.done():
			break
		await _go(pane)
	await _frames(3)
	assert_eq(results, [EncounterPane.LOST])
	assert_eq(screen.player.cards.size(), owned - 2)
