extends GameTest
## GitHub issue #70 (2027-01-01): "Paying upkeep of Energy Flux didn't let me
## use Mana Vault … I did say yes, and it tapped my two last lands." The
## question offers "Pay, and choose the mana." (issue #32) and a Mana Vault
## that can pay for itself is among the cards then; but nothing said that the
## first line takes the lands. The question says so now ([member
## PlayerChoice.note], [method PlayerCommand.payment_note]).


func after_each() -> void:
	g = null


## Seat 0's upkeep with [param names] on its table, an Energy Flux on the
## other side, held on the first question a person is asked.
func _upkeep(names: Array) -> PlayerChoice:
	for card_name in names:
		put_battlefield(0, card_name)
	put_battlefield(1, "Energy Flux")
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()
	advance_to_step(Mtg.Step.UPKEEP)
	g.set_agent(0, HumanAgent.new())
	g.interactive_choices = true
	_until_held()
	return g.awaiting_choice


func _until_held() -> void:
	var guard := 0
	while g.awaiting_choice == null and not g.stack.is_empty() and not g.game_over and guard < 30:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1


func _on_table(card_name: String) -> CardInstance:
	for card in g.players[0].battlefield:
		if card.data.card_name == card_name:
			return card
	return null


func test_the_question_says_which_lands_a_plain_yes_taps() -> void:
	var asked := _upkeep(["Mana Vault", "Forest", "Taiga"])
	assert_not_null(asked)
	assert_eq(asked.prompt, "Pay {2} to keep Mana Vault?", "its words are the card's")
	assert_eq(asked.note, "Paying taps Forest and Taiga, unless you choose the mana.")
	assert_eq(DuelScreen.choice_question(asked),
		"Pay {2} to keep Mana Vault? Paying taps Forest and Taiga, unless you choose the mana.")
	assert_ok(g.answer_choice(true))
	assert_true(_on_table("Forest").tapped and _on_table("Taiga").tapped, "and it is so")
	assert_false(_on_table("Mana Vault").tapped)


func test_the_vault_pays_for_itself_when_the_mana_is_chosen() -> void:
	var asked := _upkeep(["Mana Vault", "Forest", "Taiga"])
	assert_true(asked.by_hand)
	assert_ok(g.answer_choice(PlayerChoice.YES_BY_HAND))
	_until_held()
	var which: PlayerChoice = g.awaiting_choice
	assert_has(which.candidates, _on_table("Mana Vault"))
	assert_ok(g.answer_choice(_on_table("Mana Vault").id))
	assert_true(_on_table("Mana Vault").tapped)
	assert_false(_on_table("Forest").tapped or _on_table("Taiga").tapped, "the lands are left")


func test_namesakes_are_counted_and_a_lotus_is_used_up() -> void:
	for card_name in ["Forest", "Forest", "Black Lotus", "Mana Vault"]:
		put_battlefield(0, card_name)
	advance_to_step(Mtg.Step.MAIN1)
	assert_eq(PlayerCommand.payment_note(g, 0, ManaCost.parse("{2}")),
		"Paying taps Forest x2, unless you choose the mana.")
	assert_string_contains(PlayerCommand.payment_note(g, 0, ManaCost.parse("{8}")),
		"and uses up Black Lotus, unless you choose the mana.")


func test_no_note_where_nothing_can_be_chosen() -> void:
	var asked := _upkeep(["Feldon's Cane", "Forest", "Forest"])
	assert_not_null(asked)
	assert_false(asked.by_hand)
	assert_eq(asked.note, "")


func test_mana_already_floating_is_not_called_tapped() -> void:
	for card_name in ["Forest", "Taiga", "Island"]:
		put_battlefield(0, card_name)
	advance_to_step(Mtg.Step.MAIN1)
	assert_ok(g.tap_for_mana(0, _on_table("Forest")))
	assert_false(PlayerCommand.payment_note(g, 0, ManaCost.parse("{2}")).contains("Forest"))
