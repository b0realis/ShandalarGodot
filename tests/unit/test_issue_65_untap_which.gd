extends GameTest
## GITHUB ISSUE #65 (2027-01-01): *"if you have twice that land, how can you
## [know] if this window speaks about the one with 1 marker or the one with 100
## markers?"* "Untap Hollow Trees?" says which one it is: the counters on it
## and what it acts on while tapped ([method MtgGame._untap_question]).


func before_each() -> void:
	CardPacks.set_enabled(FallenEmpiresPack.ID, true)
	super.before_each()


func after_each() -> void:
	super.after_each()
	CardPacks.set_enabled(FallenEmpiresPack.ID, false)


func _asked(card_name: String, counters := {}, sustained: CardInstance = null) -> String:
	var inst := put_battlefield(0, card_name)
	for kind in counters:
		inst.counters[kind] = counters[kind]
	return g._untap_question(inst, sustained)


func test_the_words() -> void:
	assert_eq(_asked("Hollow Trees"), "Untap Hollow Trees? It has no storage counters.")
	assert_eq(_asked("Hollow Trees", {"storage": 1}), "Untap Hollow Trees? It has 1 storage counter.")
	assert_eq(_asked("Sand Silos", {"storage": 100}), "Untap Sand Silos? It has 100 storage counters.")
	assert_eq(_asked("Old Man of the Sea"), "Untap Old Man of the Sea?", "nothing to tell")
	assert_eq(_asked("Old Man of the Sea", {"+1/+1": 2, "storage": 1}, put_battlefield(1, "Grizzly Bears")),
		"Untap Old Man of the Sea? It has 2 +1/+1 counters and 1 storage counter."
		+ " While tapped, it affects Grizzly Bears.")


func test_a_face_down_creature_keeps_its_secret() -> void:
	var masked := put_battlefield(1, "Serra Angel")
	masked.face_down = true
	assert_does_not_match_secret(_asked("Old Man of the Sea", {}, masked))


func assert_does_not_match_secret(words: String) -> void:
	assert_false(words.contains("Serra"), words)
	assert_true(words.ends_with("affects %s." % MtgGame.FACE_DOWN_NAME), words)


func test_two_of_a_name_are_told_apart_and_the_answers_land_right() -> void:
	var human := HumanAgent.new()
	g.agents[0] = human
	g.interactive_choices = true
	var few := put_battlefield(0, "Hollow Trees")
	var many := put_battlefield(0, "Hollow Trees")
	few.tapped = true
	many.tapped = true
	many.counters["storage"] = 5
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()
	var guard := 0
	while g.awaiting_choice == null and not g.game_over and guard < 400:
		_advance_once()
		guard += 1
	assert_eq(g.awaiting_choice.prompt, "Untap Hollow Trees? It has no storage counters.")
	assert_eq(g.awaiting_choice.hint, 1, "the hint as before: bank")
	assert_ok(g.answer_choice(1))
	assert_eq(g.awaiting_choice.prompt, "Untap Hollow Trees? It has 5 storage counters.")
	assert_eq(g.awaiting_choice.hint, 0)
	assert_ok(g.answer_choice(0))
	assert_true(few.tapped)
	assert_false(many.tapped)
	advance_to_step(Mtg.Step.MAIN1)
	assert_eq(few.counters.get("storage", 0), 1, "the one left tapped stored its counter")


func test_what_it_holds_is_found() -> void:
	var old_man := put_battlefield(0, "Old Man of the Sea")
	var bears := put_battlefield(1, "Grizzly Bears")
	assert_null(g._sustained(old_man))
	old_man.tapped = true
	g.gain_control_leashed(bears, old_man, true)
	assert_eq(g._sustained(old_man), bears)
	assert_true(g._is_sustaining(old_man))


func test_the_computer_still_reads_it() -> void:
	var pilot := AiPlayer.new(0, AiProfile.wizard())
	g.agents[0] = pilot
	var trees := put_battlefield(0, "Hollow Trees")
	trees.tapped = true
	trees.counters["storage"] = 1
	var labels: Array[String] = ["Untap Hollow Trees.", "Don't untap."]
	assert_eq(pilot.answer_option(g, 0, g._untap_question(trees, null), labels, 1),
		pilot.answer_option(g, 0, "Untap Hollow Trees?", labels, 1))
