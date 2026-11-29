extends GameTest
## WORD OF COMMAND AT THE TABLE (engine/player_command.gd): the questions of
## the controlled player's play are the CASTER's — `PlayerChoice.pid` names
## the seat that answers, so the duel screen and a network table's referee
## ask the caster and never the player being controlled.


func before_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	CardRegistry.ensure_loaded()


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _screen() -> DuelScreen:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 0.0
	var screen: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	return screen


## The screen's own duel, emptied to a bare first main phase of seat 0.
func _bare(screen: DuelScreen) -> MtgGame:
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
	return game


func _line(choice: PlayerChoice, words: String) -> int:
	var labels := DuelScreen.choice_options(choice)
	for i in labels.size():
		if String(labels[i]).contains(words):
			return i
	return -1


# -------------------------------------------------------- the duel screen --

func test_the_caster_is_shown_the_hand_and_names_the_card_and_its_target() -> void:
	var screen := _screen()
	await get_tree().process_frame
	var game := _bare(screen)
	var bolt := give_hand(1, "Lightning Bolt")
	give_hand(1, "Grizzly Bears")
	var mountain := put_battlefield(1, "Mountain")
	var word := give_hand(0, "Word of Command")
	add_mana(0, Mtg.ManaColor.B, 2)
	assert_eq(game.cast_spell(0, word, [TargetRef.player(1)]), "")
	game.pass_priority(0)
	game.pass_priority(1)
	var choice: PlayerChoice = game.awaiting_choice
	assert_not_null(choice, "the resolution is held for the player who cast it")
	if choice == null:
		return
	assert_true(screen._humans.has(choice.pid), "the question is the local player's")
	assert_eq(choice.pid, 0)
	screen._build_choice_overlay(choice)
	assert_not_null(screen._choice_overlay)
	var bolt_line := _line(choice, "Lightning Bolt")
	assert_gt(bolt_line, -1, "the opponent's hand is on offer")
	assert_gt(_line(choice, "Grizzly Bears"), -1)
	var seen := false
	for info in choice.information:
		seen = seen or (int(info.viewer) == 0 and (info.cards as Array).has("Lightning Bolt"))
	assert_true(seen, "and shown as what was looked at")
	screen._on_choice_option(bolt_line)
	var target: PlayerChoice = game.awaiting_choice
	assert_not_null(target, "then the target of the opponent's spell")
	if target == null:
		return
	assert_eq(target.pid, 0)
	assert_eq(target.kind, PlayerChoice.Kind.OPTION)
	assert_eq(bolt.zone, Mtg.Zone.HAND, "nothing is played before the last answer")
	if screen._choice_overlay == null:
		screen._build_choice_overlay(target)
	var face := _line(target, game.players[1].player_name)
	assert_gt(face, -1)
	screen._on_choice_option(face)
	assert_null(game.awaiting_choice)
	assert_eq(bolt.zone, Mtg.Zone.STACK)
	assert_eq(game.find_stack_item(bolt).controller, 1)
	assert_true(mountain.tapped)
	assert_eq(game.unanswered_choices.size(), 0)
	await get_tree().process_frame
	await get_tree().process_frame


func test_a_controlled_local_player_is_asked_nothing_and_reads_what_happened() -> void:
	var screen := _screen()
	await get_tree().process_frame
	var game := _bare(screen)
	var bolt := give_hand(0, "Lightning Bolt")
	put_battlefield(0, "Mountain")
	var word := give_hand(1, "Word of Command")
	add_mana(1, Mtg.ManaColor.B, 2)
	game.pass_priority(0)
	if game.priority_player != 1:
		pending("the screen's pilot moved first")
		return
	assert_eq(game.cast_spell(1, word, [TargetRef.player(0)]), "")
	var guard := 0
	while word.zone == Mtg.Zone.STACK and guard < 10:
		assert_null(game.awaiting_choice, "the controlled player is not asked")
		game.pass_priority(game.priority_player)
		guard += 1
	assert_null(game.awaiting_choice)
	assert_ne(bolt.zone, Mtg.Zone.HAND, "their Bolt was cast for them")
	var told := false
	for line in game.log_lines:
		told = told or String(line).contains("chooses Lightning Bolt")
	assert_true(told, "the log says what was done")
	await get_tree().process_frame
	await get_tree().process_frame


# ------------------------------------------------------ the network table --

func test_a_network_table_asks_the_controlling_seat_only() -> void:
	super.before_each()
	var referee := SgPracticeMatch.new(42)
	referee.game = g
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	advance_to_step(Mtg.Step.MAIN1)
	var bolt := give_hand(1, "Lightning Bolt")
	put_battlefield(1, "Mountain")
	var word := give_hand(0, "Word of Command")
	add_mana(0, Mtg.ManaColor.B, 2)
	assert_ok(g.cast_spell(0, word, [TargetRef.player(1)]))
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_eq(referee.decision_state(), {"mode": "choice", "actor": 0})
	var mine: Dictionary = referee.view(0)
	var theirs: Dictionary = referee.view(1)
	var options: Array = mine.get("choice", {}).get("options", [])
	assert_eq(options, ["Lightning Bolt"], "the controller reads the hand it looks at")
	assert_true((theirs.get("choice", {}) as Dictionary).is_empty(),
		"the controlled seat gets no question")
	assert_refused(referee.act(1, {"op": "choice", "picks": [0]}))
	assert_eq(bolt.zone, Mtg.Zone.HAND)
	assert_ok(referee.act(0, {"op": "choice", "picks": [0]}))
	assert_eq(referee.decision_state(), {"mode": "choice", "actor": 0})
	options = referee.view(0).get("choice", {}).get("options", [])
	var face := -1
	for i in options.size():
		if String(options[i]).begins_with("P1"):
			face = i
	assert_gt(face, -1, "the target list: %s" % str(options))
	assert_refused(referee.act(1, {"op": "choice", "picks": [face]}))
	assert_ok(referee.act(0, {"op": "choice", "picks": [face]}))
	assert_null(g.awaiting_choice)
	assert_eq(bolt.zone, Mtg.Zone.STACK)
	assert_eq(g.find_stack_item(bolt).controller, 1)
	resolve_stack()
	assert_eq(g.players[1].life, 17)
