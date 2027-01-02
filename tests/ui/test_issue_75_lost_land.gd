extends GameTest
## GITHUB ISSUE #75 (2027-01-01): *"Since I had only 1 [untapped land], it did
## go to graveyard … is it normal that when you do not have the required
## untapped land, there is no '1. send to graveyard 2. cancel' options in a
## dialogue box?"* A land that asks for something as it enters is asked about
## when that isn't there, before anything moves ([method
## MtgGame._hold_lost_land]): one line plays it into the graveyard, Cancel
## takes the play back. And a question whose declining sacrifices something
## says so ([method PlayerChoice.way_out]), never "Cancel.".

const LOST := "Put %s into its owner's graveyard."

var referee: SgPracticeMatch


func before_each() -> void:
	for id in ["pack-5", "pack-8", "pack-9"]:
		CardPacks.set_enabled(id, true)
	super.before_each()
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	referee = null
	super.after_each()
	for id in ["pack-5", "pack-8", "pack-9"]:
		CardPacks.set_enabled(id, false)


func _asked(card_name: String, wants: String) -> CardInstance:
	var land := give_hand(0, card_name)
	assert_ok(g.play_land(0, land))
	var asked := g.awaiting_choice
	assert_not_null(asked, "%s is asked about" % card_name)
	if asked == null:
		return land
	assert_eq(asked.prompt, "You don't have %s. %s would go to the graveyard." % [wants, card_name])
	assert_eq(DuelScreen.choice_options(asked), [LOST % card_name], "the one line says what it does")
	assert_eq(asked.asker_name(), card_name)
	assert_true(asked.is_cost and not asked.adverse, "the window has its Cancel")
	assert_eq(land.zone, Mtg.Zone.HAND, "nothing has moved")
	assert_eq(g.players[0].lands_played_this_turn, 0)
	return land


func test_the_report_one_untapped_land_for_lotus_vale() -> void:
	var hold := put_battlefield(0, "Mountain")
	put_battlefield(0, "Island").tapped = true
	var vale := _asked("Lotus Vale", "two untapped lands to sacrifice")
	assert_ok(g.cancel_choice())
	assert_null(g.awaiting_choice)
	assert_eq(vale.zone, Mtg.Zone.HAND, "Cancel takes the play back")
	assert_true(g.land_drop_available(0))
	# Asked again the next time, and the line does what it says.
	assert_ok(g.play_land(0, vale))
	assert_not_null(g.awaiting_choice)
	assert_ok(g.answer_choice(""))
	assert_null(g.awaiting_choice, "asked once")
	assert_eq(vale.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(hold.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(g.players[0].lands_played_this_turn, 1)
	assert_false((g.agents[0] as HumanAgent).has_parked())
	assert_true(g.unanswered_choices.is_empty())


func test_each_land_that_asks_for_something_says_what() -> void:
	var wants := {"Scorched Ruins": "two untapped lands to sacrifice",
		"Balduvian Trading Post": "an untapped Mountain to sacrifice",
		"Heart of Yavimaya": "a Forest to sacrifice", "Kjeldoran Outpost": "a Plains to sacrifice",
		"Lake of the Dead": "a Swamp to sacrifice", "Soldevi Excavations": "an untapped Island to sacrifice",
		"Coral Atoll": "an untapped Island to return to your hand",
		"Dormant Volcano": "an untapped Mountain to return to your hand",
		"Everglades": "an untapped Swamp to return to your hand",
		"Jungle Basin": "an untapped Forest to return to your hand",
		"Karoo": "an untapped Plains to return to your hand"}
	for card_name: String in wants:
		_asked(card_name, wants[card_name])
		assert_ok(g.cancel_choice())
	# Every land of the pool that can be lost this way says what it asks for.
	for card_name in CardRegistry.all_names():
		var data := CardRegistry.get_card(card_name)
		if data.is_land() and (data.entry_payment.is_valid() or data.entry_returns != ""):
			assert_true(data.entry_asks != "" or card_name == "Sheltered Valley", card_name)


func test_jungle_basin_without_a_forest_and_with_one() -> void:
	put_battlefield(0, "Forest").tapped = true
	var basin := _asked("Jungle Basin", "an untapped Forest to return to your hand")
	assert_ok(g.answer_choice(""))
	assert_eq(basin.zone, Mtg.Zone.BATTLEFIELD, "it enters; its trigger sacrifices it")
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_eq(basin.zone, Mtg.Zone.GRAVEYARD)


func test_with_what_it_asks_for_it_is_not_asked_about() -> void:
	var forest := put_battlefield(0, "Forest")
	var basin := give_hand(0, "Jungle Basin")
	assert_ok(g.play_land(0, basin))
	assert_null(g.awaiting_choice)
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	var asked := g.awaiting_choice
	assert_not_null(asked, "the Basin's own question")
	assert_eq(asked.way_out(), "Sacrifice Jungle Basin.")
	assert_ok(g.answer_choice(forest.id))
	assert_eq(forest.zone, Mtg.Zone.HAND)
	assert_eq(basin.zone, Mtg.Zone.BATTLEFIELD)


func test_under_blood_moon_nothing_is_lost_and_nothing_asked() -> void:
	put_battlefield(1, "Blood Moon")
	for card_name in ["Lotus Vale", "Jungle Basin"]:
		var land := give_hand(0, card_name)
		assert_ok(g.play_land(0, land))
		assert_null(g.awaiting_choice, card_name)
		assert_eq(land.zone, Mtg.Zone.BATTLEFIELD)
		g.players[0].lands_played_this_turn = 0


func test_the_computer_is_not_asked() -> void:
	g.set_agent(0, AiPlayer.new(0, AiProfile.wizard()))
	var vale := give_hand(0, "Lotus Vale")
	assert_ok(g.play_land(0, vale))
	assert_null(g.awaiting_choice)
	assert_eq(vale.zone, Mtg.Zone.GRAVEYARD)


func test_a_question_says_what_declining_does() -> void:
	for row in [["Return an untapped Forest you control to its owner's hand, or sacrifice Jungle Basin", "Sacrifice Jungle Basin."],
			["Discard a creature card, or sacrifice Hidden Horror", "Sacrifice Hidden Horror."],
			["Sacrifice a land, or Mana Vortex is countered", "Mana Vortex is countered."],
			["Flux: discard a card, or finish", "Finish."],
			["Put an artifact, creature, enchantment, or land card onto the battlefield with Show and Tell?", ""],
			["Search your library for a card", ""]]:
		var asked := PlayerChoice.new(PlayerChoice.Kind.CARD, 0, row[0])
		assert_eq(asked.way_out(), "", "a pick that can't be declined has no way out")
		asked.optional = true
		assert_eq(asked.way_out(), row[1])


func test_at_a_lan_table() -> void:
	referee = SgPracticeMatch.new(75)
	referee.game = g
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	put_battlefield(0, "Forest")
	var vale := give_hand(0, "Lotus Vale")
	var play := {"op": "play", "card": referee._handle(0, vale)}
	assert_ok(referee.act(0, play))
	var question: Dictionary = referee.view(0).choice
	assert_eq(Array(question.options), [LOST % "Lotus Vale"])
	assert_true(bool(question.cancel))
	assert_ok(referee.act(0, {"op": "cancel"}))
	assert_eq(vale.zone, Mtg.Zone.HAND)
	assert_ok(referee.act(0, play))
	assert_ok(referee.act(0, {"op": "choice", "picks": [0]}))
	assert_eq(vale.zone, Mtg.Zone.GRAVEYARD)


# ---------------------------------------------- a spell: Mox Diamond (2027-01-02) --

func test_mox_diamond_with_no_land_card_asks_before_it_is_cast() -> void:
	var bear := give_hand(0, "Grizzly Bears")
	var mox := give_hand(0, "Mox Diamond")
	assert_ok(g.cast_spell(0, mox))
	var asked := g.awaiting_choice
	assert_not_null(asked)
	assert_eq(asked.prompt, "You don't have a land card to discard. Mox Diamond would go to the graveyard.")
	assert_eq(DuelScreen.choice_options(asked), [LOST % "Mox Diamond"])
	assert_true(asked.is_cost and not asked.adverse, "the window has its Cancel")
	assert_eq(mox.zone, Mtg.Zone.HAND)
	assert_ok(g.cancel_choice())
	assert_null(g.awaiting_choice)
	assert_eq(mox.zone, Mtg.Zone.HAND, "Cancel keeps it")
	assert_true(g.stack.is_empty())
	assert_ok(g.cast_spell(0, mox))
	assert_ok(g.answer_choice(""))
	assert_null(g.awaiting_choice, "asked once")
	assert_eq(mox.zone, Mtg.Zone.STACK)
	assert_false((g.agents[0] as HumanAgent).has_parked())
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_eq(mox.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(bear.zone, Mtg.Zone.HAND)
	assert_true(g.unanswered_choices.is_empty())


func test_mox_diamond_with_a_land_card_asks_only_as_it_enters() -> void:
	var forest := give_hand(0, "Forest")
	var mox := give_hand(0, "Mox Diamond")
	assert_ok(g.cast_spell(0, mox))
	assert_null(g.awaiting_choice, "nothing to warn about")
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_not_null(g.awaiting_choice, "the discard, as before")
	assert_ok(g.answer_choice(forest.id))
	assert_eq(mox.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(forest.zone, Mtg.Zone.GRAVEYARD)


func test_a_land_drawn_in_response_still_pays_for_mox_diamond() -> void:
	var mox := give_hand(0, "Mox Diamond")
	assert_ok(g.cast_spell(0, mox))
	assert_ok(g.answer_choice(""))
	var forest := give_hand(0, "Forest")
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_not_null(g.awaiting_choice, "the answer at the cast was not this one")
	assert_ok(g.answer_choice(forest.id))
	assert_eq(mox.zone, Mtg.Zone.BATTLEFIELD)


func test_the_computer_is_not_asked_about_a_spell() -> void:
	g.set_agent(0, AiPlayer.new(0, AiProfile.wizard()))
	var mox := give_hand(0, "Mox Diamond")
	assert_ok(g.cast_spell(0, mox))
	assert_null(g.awaiting_choice)
	assert_eq(mox.zone, Mtg.Zone.STACK)


func test_mox_diamond_at_a_lan_table() -> void:
	referee = SgPracticeMatch.new(75)
	referee.game = g
	g.set_agent(1, HumanAgent.new())
	var mox := give_hand(0, "Mox Diamond")
	var cast := {"op": "play", "card": referee._handle(0, mox)}
	assert_ok(referee.act(0, cast))
	var question: Dictionary = referee.view(0).choice
	assert_eq(Array(question.options), [LOST % "Mox Diamond"])
	assert_true(bool(question.cancel))
	assert_ok(referee.act(0, {"op": "cancel"}))
	assert_eq(mox.zone, Mtg.Zone.HAND)
	assert_ok(referee.act(0, cast))
	assert_ok(referee.act(0, {"op": "choice", "picks": [0]}))
	assert_eq(mox.zone, Mtg.Zone.STACK)


func test_each_spell_that_can_be_lost_as_it_enters_says_what_it_asks_for() -> void:
	for card_name in CardRegistry.all_names():
		var data := CardRegistry.get_card(card_name)
		if not data.is_land() and data.entry_payment.is_valid():
			assert_ne(data.entry_asks, "", card_name)
