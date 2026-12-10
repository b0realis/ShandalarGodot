extends GameTest
## THE END-OF-PHASE CAPTIONS (rules-engine campaign 2026-12-10, fphase T1;
## docs/duel-todo.md §6.7 and §6.20h).
##
## `@PROMPT_TURNSEQUENCE` (`Program/promptsX2.txt:1`, the genuine 1997
## copy in `s30/assets/text/Promptsx2.txt`) is four captions the original
## passed into the `Fast Effects?...%s` frame: `Pay for blocker` (the tax
## question's, §6.17), `end draw`, `end main` and `end discard` — the
## window at the END of those phases, the one manual p.105 describes:
## *"When the player whose turn it is declares the end of a phase, the
## other player can use fast effects in response to this announcement."*
##
## Our engine has that window in every step (CR 117.4): the other player
## holds priority on an empty chain ONLY after the active player passed,
## so that moment is the end-of-phase announcement, and the bar now names
## it so. The upkeep has no end caption in the table (the original's
## upkeep window is `Upkeep Phase` itself, engine.c:371), and neither has
## combat; a cleanup window comes after the discard, so it keeps
## `Discard Phase`. Never on the Done button (§6.7).
##
## The same line reaches every seat a person can sit in: against the
## computer, at a two-human table, and as a LAN guest (whose SgDuelView is
## this DuelScreen over a projected game).

var screen: DuelScreen


func _vs_computer() -> MtgGame:
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	return screen.game


## The computer (seat 1) is the active player in [param step] and passes
## on an empty chain: the human (seat 0) holds the end-of-phase window.
func _their_announcement(step: int) -> MtgGame:
	var game := await _vs_computer()
	game.active_player = 1
	game._enter_step(Mtg.STEP_ORDER.find(step))
	assert_eq(game.current_step(), step, "control: in %s" % Mtg.step_name(step))
	assert_eq(game.priority_player, 1, "control: the computer takes priority first")
	assert_true(game.stack.is_empty(), "control: nothing on the chain")
	assert_ok(game.pass_priority(1))
	assert_eq(game.priority_player, 0, "control: the human may answer the announcement")
	assert_eq(game.current_step(), step, "control: the phase has not ended")
	return game


func test_the_end_of_their_draw_phase() -> void:
	await _their_announcement(Mtg.Step.DRAW)
	assert_eq(screen._status_message(), "Fast Effects?...end draw")


func test_the_end_of_their_main_phases(step = use_parameters([Mtg.Step.MAIN1, Mtg.Step.MAIN2])) -> void:
	await _their_announcement(step)
	assert_eq(screen._status_message(), "Fast Effects?...end main")


func test_the_end_of_their_discard_phase() -> void:
	# Our END step is the 1997 discard phase's window, before the discard
	# (`Duel.hlp`, Discard Phase: "only before you discard, not after").
	await _their_announcement(Mtg.Step.END)
	assert_eq(screen._status_message(), "Fast Effects?...end discard")


func test_the_upkeep_and_combat_keep_their_names(params = use_parameters([
		[Mtg.Step.UPKEEP, "Fast Effects?...Upkeep Phase"],
		[Mtg.Step.COMBAT_BEGIN, "Fast Effects?...Begin Combat"],
		[Mtg.Step.COMBAT_END, "Fast Effects?...End of Combat"]])) -> void:
	await _their_announcement(params[0])
	assert_eq(screen._status_message(), params[1])


func test_an_answer_on_the_chain_still_names_the_answer() -> void:
	var game := await _their_announcement(Mtg.Step.MAIN2)
	var bear := CardInstance.new(CardRegistry.get_card("Grizzly Bears"), game._next_instance_id, 0)
	game._next_instance_id += 1
	game._instances[bear.id] = bear
	game._put_on_battlefield(bear, 0)
	var growth := CardInstance.new(CardRegistry.get_card("Giant Growth"), game._next_instance_id, 0)
	game._next_instance_id += 1
	game._instances[growth.id] = growth
	growth.zone = Mtg.Zone.HAND
	game.players[0].hand.append(growth)
	game.players[0].mana_pool.add(Mtg.ManaColor.G, 1)
	assert_ok(game.cast_spell(0, growth, [TargetRef.card(bear)]))
	assert_eq(screen._status_message(), "Fast Effects?...Cast Giant Growth",
		"the response is what the bar names while it waits")
	assert_ok(game.pass_priority(0))
	assert_ok(game.pass_priority(1))
	assert_eq(game.current_step(), Mtg.Step.MAIN2, "the response canceled the end of the phase")
	assert_eq(game.priority_player, 1, "the computer is back in its main phase")
	assert_ok(game.pass_priority(1))
	assert_eq(screen._status_message(), "Fast Effects?...end main",
		"and its next announcement is answerable again")


func test_your_own_phases_are_unchanged() -> void:
	var game := await _vs_computer()
	game.active_player = 0
	game._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN2))
	assert_eq(game.priority_player, 0)
	assert_string_starts_with(screen._status_message(), "Main phase (after combat): cast spells")
	game._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.UPKEEP))
	assert_eq(screen._status_message(), "Upkeep Phase", "your own upkeep, as before")


func test_the_captions_are_the_1997_tables() -> void:
	assert_eq(DuelScreen._fe_end_of_phase_name(Mtg.Step.DRAW), "end draw")
	assert_eq(DuelScreen._fe_end_of_phase_name(Mtg.Step.MAIN1), "end main")
	assert_eq(DuelScreen._fe_end_of_phase_name(Mtg.Step.MAIN2), "end main")
	assert_eq(DuelScreen._fe_end_of_phase_name(Mtg.Step.END), "end discard")
	for step in [Mtg.Step.UNTAP, Mtg.Step.UPKEEP, Mtg.Step.COMBAT_BEGIN,
			Mtg.Step.DECLARE_ATTACKERS, Mtg.Step.DECLARE_BLOCKERS,
			Mtg.Step.FIRST_STRIKE_DAMAGE, Mtg.Step.COMBAT_DAMAGE,
			Mtg.Step.COMBAT_END, Mtg.Step.CLEANUP]:
		assert_eq(DuelScreen._fe_end_of_phase_name(step), "",
			"%s has no end caption" % Mtg.step_name(step))


# ------------------------------------------------- the two-human table --

func test_seat_one_answering_seat_zeros_announcement() -> void:
	var position := DuelPosition.new()
	position.add(0, DuelPosition.TABLE, "Forest")
	position.add(1, DuelPosition.TABLE, "Mountain")
	position.active_player = 0
	position.step = Mtg.Step.MAIN2
	var config := DuelConfig.hotseat_default().for_test(position, 31337)
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	assert_false(config.private_hotseat(), "control: an open table")
	var game: MtgGame = screen.game
	assert_eq(game.priority_player, 0, "control: seat 0's main phase")
	assert_ok(game.pass_priority(0))
	assert_eq(screen._viewing_seat(), 1, "control: the screen serves seat 1")
	assert_eq(screen._phase_status_message(), "Fast Effects?...end main")


# ------------------------------------------------------- the LAN guest --

var _referee: SgPracticeMatch


func _room(seat: int) -> Dictionary:
	return {"id": "r1", "name": "Friendly duel", "seat": seat,
		"names": ["Azure Fox", "Amber Owl"], "revision": 1,
		"ready": [true, true], "connected": [true, true], "game": _referee.view(seat),
		"deck_names": _referee.deck_names.duplicate(), "deck": {}}


func test_a_lan_guest_reads_the_same_caption() -> void:
	_referee = SgPracticeMatch.new(42)
	_referee.game = g
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(g.active_player, 0, "control: the host seat's turn")
	assert_ok(g.pass_priority(0))
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 600)
	add_child_autofree(viewport)
	var guest := SgDuelView.new()
	viewport.add_child(guest)
	guest.present(_room(1), true, false)
	for i in 8:
		await get_tree().process_frame
	assert_eq(guest.game.priority_player, 0, "control: the guest (its own seat 0) holds priority")
	assert_ne(guest.game.active_player, 0, "control: on the host's turn")
	assert_eq(guest._phase_status_message(), "Fast Effects?...end main")
