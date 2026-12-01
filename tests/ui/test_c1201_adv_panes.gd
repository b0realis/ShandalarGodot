extends GutTest
## THE ANTE AS ON PAPER, SAID ON SCREEN (the campaign of 2026-12-01, hunter
## "adventure" 1–3; the owner's ruling of 2026-11-29):
##  - 1: a lair's Concede question said "you stake nothing" after the duel
##    had put one of the hero's cards in the ante — a card a concession
##    loses; the question now follows the hero's pile ([WorldDuels]);
##  - 2: a henchman's pile won joined the collection without a word; the
##    meeting's pane now fans it, "Won these cards from the ante.";
##  - 3: the dungeon clue's question fanned the stake as if it could be
##    given up: it fans the cards drawn alone and names the ante's as the
##    hero's either way; with nothing drawn, no question — the ante's cards,
##    then the clue.

const SUMMONER := 27
const WITCH := 1

var viewport: SubViewport
var player: AdventurePlayer
var base: Dictionary


func before_all() -> void:
	var setup := AdventureSetup.new()
	setup.player_name = "Ante Teller"
	setup.color = "green"
	setup.difficulty = 0
	setup.walker = "male"
	setup.seed_text = "1201"
	var record := setup.resolve({})
	var hero := AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	base = JSON.parse_string(JSON.stringify(hero.to_dict()))


func before_each() -> void:
	player = AdventurePlayer.from_dict(JSON.parse_string(JSON.stringify(base)))
	player.monsters = []
	player.monster_timer = 4   # never a special meeting
	player.cards = []
	for card_name in ["Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest",
			"Forest", "Forest", "Llanowar Elves", "Llanowar Elves", "Llanowar Elves", "Grizzly Bears",
			"Grizzly Bears", "Grizzly Bears", "Giant Growth", "Giant Growth"]:
		player.cards.append({"card": card_name, "decks": [0]})
	player.current_deck = 0
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


func _hints(clues: int) -> void:
	for slot in player.world.encounters:
		(slot as Dictionary)["clues"] = clues


func _full_bag() -> void:
	while player.cards.size() < AdventurePlayer.BAG_MOST:
		player.cards.append({"card": "Plains", "decks": []})


## A won duel's report with both piles at the end (`[[id, name], …]`); the
## stakes as dealt the hero's 800 and, when [param staked], the creature's 900.
func _won(hero: Array, creature: Array, staked := true) -> DuelReport:
	var report := DuelReport.new()
	report.finished = true
	report.result = DuelSpoils.WON
	report.winner = 0
	report.lives_start = [5, 6] as Array[int]
	report.lives_end = [5, 0] as Array[int]
	report.hero_life = 5
	report.stakes = [[800], [900] if staked else []]
	report.dealt = [Array(player.deck_cards()), []]
	report.ante = [[], []]
	report.ante_ids = [[], []]
	for pid in 2:
		for card in [hero, creature][pid]:
			(report.ante[pid] as Array).append(String((card as Array)[1]))
			(report.ante_ids[pid] as Array).append(int((card as Array)[0]))
	return report


## The meeting of [param row] on a pane, its duel over with [param report]
## (the creature's strength [param strength] when given).
func _settled(row: int, report_of: Callable, strength := -1) -> EncounterPane:
	var pane := EncounterPane.new()
	pane.player = player
	pane.meeting = CreatureMeeting.meet(player, row, 1)
	if strength >= 0:
		pane.meeting["strength"] = strength
	viewport.add_child(pane)
	await _frames()
	pane._after_duel(report_of.call(pane.meeting))
	await _frames()
	return pane


func _go(pane: EncounterPane, action := "go") -> void:
	assert_true(action in pane.choice_ids(), "%s offered: %s" % [action, pane.choice_ids()])
	pane.choose(action)
	await _frames()


## Whether the meeting is over (the pane frees itself as it ends; untyped,
## so a freed pane is asked nothing).
func _over(pane: Variant) -> bool:
	return not is_instance_valid(pane) or (pane as EncounterPane).done()


func _stake(meeting: Dictionary) -> String:
	return String((meeting["creature_ante"] as Array)[0])


func _mine(meeting: Dictionary) -> String:
	return String((meeting["hero_ante"] as Array)[0])


# ------------------------------------------------- 1: a lair's question --

func test_a_lairs_concede_question_follows_the_heros_ante() -> void:
	var setup := {"rares": ["Shivan Dragon"], "row": WITCH, "color": 1}
	var host := Node.new()
	viewport.add_child(host)
	var duel := WorldDuels.host(host, LairDuels.duel_config(player, setup), LairDuels.foe(setup), WorldDuels.MENU_LAIR)
	await _frames()
	var screen := duel.duel
	var foe := LairDuels.foe(setup)
	assert_eq(screen.leave_question, WorldDuels.LEAVE_UNSTAKED % foe, "nothing of the hero's in the ante")
	var game := screen.game
	var card: CardInstance = game.players[0].library.back()
	assert_true(game.move_to_ante(card), "a card of the hero's put into the ante (a Contract from Below)")
	assert_eq(screen.leave_question, WorldDuels.LEAVE % foe, "a concession now loses it, and says so")
	assert_string_contains(screen.leave_question, "ante is lost")
	# A card that leaves the ante again (a Jeweled Bird's other cards):
	# nothing staked once more.
	game.remove_from_ante(card, Mtg.Zone.GRAVEYARD)
	assert_true(game.players[0].ante.is_empty())
	assert_eq(screen.leave_question, WorldDuels.LEAVE_UNSTAKED % foe)
	# A holder's own words are never written over.
	screen.leave_question = "Held words."
	assert_true(game.move_to_ante(game.players[0].library.back()))
	assert_eq(screen.leave_question, "Held words.")
	duel.concede()
	await _frames(3)
	assert_false(is_instance_valid(duel), "the duel gone")


func test_the_duel_over_keeps_its_words() -> void:
	var setup := {"rares": ["Shivan Dragon"], "row": WITCH, "color": 1}
	var host := Node.new()
	viewport.add_child(host)
	var duel := WorldDuels.host(host, LairDuels.duel_config(player, setup), LairDuels.foe(setup), WorldDuels.MENU_LAIR)
	await _frames()
	duel._questions_over(0)
	assert_true(duel.duel.game.move_to_ante(duel.duel.game.players[0].library.back()))
	assert_eq(duel.duel.leave_question, WorldDuels.LEAVE_OVER, "the over words stand")
	duel.concede()
	await _frames(3)


func test_a_meetings_question_is_as_before() -> void:
	var meeting := CreatureMeeting.meet(player, WITCH, 1)
	var host := Node.new()
	viewport.add_child(host)
	var duel := WorldDuels.host(host, CreatureMeeting.duel_config(player, meeting), "Witch")
	await _frames()
	assert_eq(duel.duel.leave_question, WorldDuels.LEAVE % "Witch")
	assert_true(duel.duel.game.move_to_ante(duel.duel.game.players[0].library.back()))
	assert_eq(duel.duel.leave_question, WorldDuels.LEAVE % "Witch")
	duel.concede()
	await _frames(3)


# ---------------------------------------------- 2: a henchman's ante won --

func test_a_henchmans_ante_is_shown() -> void:
	var pane: EncounterPane = await _settled(SUMMONER, func(meeting: Dictionary) -> DuelReport:
		return _won([[800, _mine(meeting)]], [[910, "Drain Life"]], false))
	assert_eq(pane.step, "cards", "the cards won, not the bare line")
	assert_eq(pane.stage.cards_shown(), ["Drain Life"] as Array[String])
	assert_eq(pane.words(), "Defeated a Summoner.\n" + DuelSpoils.WON_ANTE)
	assert_eq(pane.note(), "")
	await _go(pane)
	assert_true(_over(pane), "nothing more for a henchman")


func test_a_henchmans_ante_the_full_bag_loses_is_named() -> void:
	var pane: EncounterPane = await _settled(SUMMONER, func(meeting: Dictionary) -> DuelReport:
		_full_bag()
		return _won([[800, _mine(meeting)]], [[910, "Drain Life"]], false))
	assert_eq(pane.step, "cards")
	assert_string_contains(pane.note(), AdventurePlayer.BAG_FULL)
	assert_string_contains(pane.note(), "Drain Life")


# ------------------------------------------------------ 3: the clue --

func test_the_question_fans_only_the_cards_it_forfeits() -> void:
	_hints(0)
	var pane: EncounterPane = await _settled(WITCH, func(meeting: Dictionary) -> DuelReport:
		return _won([[800, _mine(meeting)]], [[900, _stake(meeting)], [910, "Drain Life"]]), 12)
	assert_eq(pane.step, "cards")
	assert_eq(pane.choice_ids(), ["cards", "clue"] as Array[String])
	var stake := _stake(pane.meeting)
	var won: Array = pane.spoils["cards"]
	assert_eq(won.front(), stake, "the stake first, the hero's already")
	assert_eq(won.back(), "Drain Life", "the card the duel put in the pile last")
	var drawn: Array[String] = []
	drawn.assign(won.slice(1, won.size() - 1))
	assert_false(drawn.is_empty(), "cards drawn beside the stake")
	assert_eq(pane.stage.cards_shown(), drawn, "the cards drawn alone under the question")
	assert_eq(pane.note(), DuelSpoils.ANTE_EITHER % ("%s, Drain Life" % stake), "the ante's named, the hero's either way")
	assert_not_null(pane.stage.part("EndPlaque"))
	await _go(pane, "clue")
	assert_eq(pane.step, "clue")
	assert_eq(pane.note(), "")


func test_with_nothing_to_forfeit_the_clue_is_taken_unasked() -> void:
	_hints(0)
	var pane: EncounterPane = await _settled(WITCH, func(meeting: Dictionary) -> DuelReport:
		return _won([[800, _mine(meeting)]], [[900, _stake(meeting)]]), 1)
	var stake := _stake(pane.meeting)
	assert_eq(pane.step, "cards", "the ante's cards first")
	assert_eq(pane.choice_ids(), ["go"] as Array[String], "no question")
	assert_eq(pane.stage.cards_shown(), [stake] as Array[String])
	assert_eq(pane.words(), DuelSpoils.WON_ANTE)
	assert_false(pane.choice_waits())
	await _go(pane)
	assert_eq(pane.step, "clue", "then the clue")
	assert_not_null(pane.stage.part("EndPlaque"))
	assert_eq(pane.words(), "\n".join(PackedStringArray(pane.spoils["clue"])))
	# On to the end (an amulet may come, one time in forty).
	for i in 4:
		if _over(pane):
			break
		await _go(pane)
	assert_true(_over(pane))


func test_escape_with_nothing_to_forfeit_still_tells_the_clue() -> void:
	_hints(0)
	var pane: EncounterPane = await _settled(WITCH, func(meeting: Dictionary) -> DuelReport:
		return _won([[800, _mine(meeting)]], [[900, _stake(meeting)]]), 1)
	pane.escape()
	await _frames()
	assert_eq(pane.step, "clue")


func test_the_ante_a_full_bag_lost_is_named_whichever_is_taken() -> void:
	# Nothing drawn: on the ante's own page.
	_hints(0)
	var pane: EncounterPane = await _settled(WITCH, func(meeting: Dictionary) -> DuelReport:
		_full_bag()
		return _won([[800, _mine(meeting)]], [[900, _stake(meeting)]]), 1)
	var stake := _stake(pane.meeting)
	assert_eq(pane.choice_ids(), ["go"] as Array[String])
	assert_string_contains(pane.note(), AdventurePlayer.BAG_FULL)
	assert_string_contains(pane.note(), stake)
	await _go(pane)
	assert_eq(pane.step, "clue")
	assert_eq(pane.note(), "", "said once")
	pane.queue_free()
	# Cards drawn, the clue taken: after the answer, not before it.
	before_each()
	_hints(0)
	pane = await _settled(WITCH, func(meeting: Dictionary) -> DuelReport:
		_full_bag()
		return _won([[800, _mine(meeting)]], [[900, _stake(meeting)]]), 12)
	stake = _stake(pane.meeting)
	assert_eq(pane.choice_ids(), ["cards", "clue"] as Array[String])
	assert_eq(pane.note(), "", "nothing yours to name before the choice")
	await _go(pane, "clue")
	assert_eq(pane.step, "clue")
	assert_string_contains(pane.note(), AdventurePlayer.BAG_FULL)
	assert_string_contains(pane.note(), stake)
