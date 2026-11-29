extends GameTest
## WORD OF COMMAND AT THE TABLE: the land that pays for the controlled
## player's card is a question of the CASTER's, put by the duel screen like
## the card and its target (engine/player_command.gd, `_tap_lands`).


func before_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	CardRegistry.ensure_loaded()


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _line(choice: PlayerChoice, words: String) -> int:
	var labels := DuelScreen.choice_options(choice)
	for i in labels.size():
		if String(labels[i]).contains(words):
			return i
	return -1


func test_the_caster_names_the_land_the_opponent_taps() -> void:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 0.0
	var screen: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	screen.stops.clear_all()
	var game: MtgGame = screen.game
	game._probing = true
	for p in game.players:
		p.hand.clear()
	game.active_player = 0
	game._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	game.priority_player = 0
	game._probing = false
	g = game
	var bears := give_hand(1, "Grizzly Bears")
	var forest := put_battlefield(1, "Forest")
	var mountain := put_battlefield(1, "Mountain")
	var swamp := put_battlefield(1, "Swamp")
	var word := give_hand(0, "Word of Command")
	add_mana(0, Mtg.ManaColor.B, 2)
	assert_eq(game.cast_spell(0, word, [TargetRef.player(1)]), "")
	game.pass_priority(0)
	game.pass_priority(1)
	var choice: PlayerChoice = game.awaiting_choice
	assert_not_null(choice, "the resolution is held for the player who cast it")
	if choice == null:
		return
	screen._build_choice_overlay(choice)
	screen._on_choice_option(_line(choice, "Grizzly Bears"))
	var land_q: PlayerChoice = game.awaiting_choice
	assert_not_null(land_q, "then the land that pays")
	if land_q == null:
		return
	assert_true(screen._humans.has(land_q.pid), "the local player's question")
	assert_eq(land_q.kind, PlayerChoice.Kind.CARD)
	assert_string_contains(land_q.prompt, "to tap for mana")
	assert_eq(DuelScreen.choice_options(land_q).size(), 3, "three lands, no way out")
	assert_false(swamp.tapped, "nothing is tapped before the answer")
	if screen._choice_overlay == null:
		screen._build_choice_overlay(land_q)
	var line := _line(land_q, "Swamp")
	assert_gt(line, -1)
	screen._on_choice_option(line)
	assert_null(game.awaiting_choice)
	assert_eq(bears.zone, Mtg.Zone.STACK)
	assert_true(swamp.tapped)
	assert_true(forest.tapped)
	assert_false(mountain.tapped)
	assert_eq(game.unanswered_choices.size(), 0)
	await get_tree().process_frame
	await get_tree().process_frame
