extends GameTest
## GITHUB ISSUE #76 (2027-01-01): *"I had an untapped 'forest' (which was an
## island in fact, enchanted by ai) … In the list of 'which forest to cast' it
## was written 'island'… which was very confusing."* A list a player picks a
## card from calls it what the table calls it ([method CardInstance.table_name],
## the small card's title), and says which card it is.

var referee: SgPracticeMatch


func before_each() -> void:
	CardPacks.set_enabled("pack-8", true)
	super.before_each()
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	referee = null
	super.after_each()
	CardPacks.set_enabled("pack-8", false)


## [param land] under a Phantasmal Terrain of seat 1's that says [param type].
func _terrain(land: CardInstance, type: int) -> void:
	var aura := put_battlefield(1, "Phantasmal Terrain")
	aura.attached_to = land.id
	aura.memory["type"] = type
	land.attachments.append(aura.id)
	g.recalculate()


func _basin_asks() -> PlayerChoice:
	assert_ok(g.play_land(0, give_hand(0, "Jungle Basin")))
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_not_null(g.awaiting_choice)
	return g.awaiting_choice


func test_the_report() -> void:
	var island := put_battlefield(0, "Island")
	_terrain(island, 4)
	assert_eq(MiniCard.table_title(island), "Forest", "control: the card on the table")
	assert_eq(island.data.card_name, "Island", "its name is unchanged (CR 201.2)")
	assert_eq(DuelScreen.choice_options(_basin_asks(), "Sacrifice Jungle Basin."),
		["Forest (was Island)", "Sacrifice Jungle Basin."])


func test_beside_a_real_forest_both_wear_their_tags() -> void:
	var island := put_battlefield(0, "Island")
	_terrain(island, 4)
	var forest := put_battlefield(0, "Forest")
	var asked := _basin_asks()
	var lines := DuelScreen.choice_options(asked)
	assert_has(lines, "Forest #%d (was Island)" % island.id)
	assert_has(lines, "Forest #%d" % forest.id)
	# A land as printed says nothing more, and the line read is the card taken.
	var at := lines.find("Forest #%d (was Island)" % island.id)
	assert_ok(g.answer_choice(DuelScreen.choice_card_lines(asked)[at]["answer"]))
	assert_eq(island.zone, Mtg.Zone.HAND)
	assert_eq(island.table_name(), "Island", "itself again off the table")


func test_what_the_table_calls_a_land() -> void:
	var tundra := put_battlefield(0, "Tundra")
	assert_eq(tundra.table_name(), "Tundra")
	assert_eq(tundra.changed_land_types(), [] as Array[String])
	g.change_text(tundra, "land_type", "island", "swamp")
	assert_eq(tundra.table_name(), "Plains/Swamp")
	assert_eq(DuelScreen.permanent_note(tundra), " (was Tundra)")
	assert_eq(DuelScreen.permanent_note(tundra, "theirs", true), " (was Tundra, theirs, tapped)")
	assert_eq(put_battlefield(0, "Grizzly Bears").table_name(), "Grizzly Bears")


func test_a_payment_question_names_the_land_the_table_shows() -> void:
	_terrain(put_battlefield(0, "Island"), 4)
	put_battlefield(0, "Mountain")
	assert_eq(PlayerCommand.payment_note(g, 0, ManaCost.parse("{2}")),
		"Paying taps Forest and Mountain, unless you choose the mana.")


func test_at_a_lan_table() -> void:
	referee = SgPracticeMatch.new(76)
	referee.game = g
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	var island := put_battlefield(0, "Island")
	_terrain(island, 4)
	var forest := put_battlefield(0, "Forest")
	_basin_asks()
	var question: Dictionary = referee.view(0).choice
	assert_eq(String(question.options.back()), "Sacrifice Jungle Basin.", "a guest reads what declining does")
	for line: String in Array(question.options).slice(0, 2):
		assert_string_starts_with(line, "Forest — yours")
	var projection := SgDuelProjection.new()
	projection.ingest({"id": "r1", "name": "Table", "seat": 0, "names": ["Azure Fox", "Amber Owl"],
		"revision": 1, "ready": [true, true], "connected": [true, true], "game": referee.view(0),
		"deck_names": referee.deck_names.duplicate(), "deck": {}})
	var lines := projection.choice_lines(question)
	var changed := lines.filter(func(line: String) -> bool: return line.contains("(was Island)"))
	assert_eq(changed.size(), 1, str(lines))
	assert_eq(lines.filter(func(line: String) -> bool: return line.contains("was Forest")).size(), 0)
	assert_eq(forest.zone, Mtg.Zone.BATTLEFIELD)
