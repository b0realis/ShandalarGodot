extends GameTest
## Campaign 2026-12-16 (fface) — A QUESTION ABOUT A FACE-DOWN CREATURE ON THE
## DUEL SCREEN, at a table against the computer and at a hotseat.
##
## The duel screen shows a question's prompt as the card wrote it
## (`DuelScreen.choice_question`) and its lines as the card wrote them
## (`choice_options`). A player who cast Twiddle at the computer's
## Illusionary Mask creature read `Twiddle Serra Angel: tap or untap?`, and
## a hotseat seat asked about the other seat's masked creature read its name
## the same way. The engine now words the question for the seat it is put to
## (`MtgGame.name_for`): the other seat's masked creature is "a face-down
## creature", the seat's own keeps its name (CR 708.5), and an open card of
## the same name keeps its own.

var screen: DuelScreen


func after_each() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _open(config: DuelConfig) -> void:
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	g = screen.game


func _vs_ai(seed := 121601) -> DuelConfig:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 1000.0
	config.rng_seed = seed
	return config


func _hotseat(seed := 121602) -> DuelConfig:
	var config := DuelConfig.hotseat_default()
	config.rng_seed = seed
	return config


func _stand(pid: int) -> void:
	g.active_player = pid
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.priority_player = pid
	screen.mode = DuelScreen.Mode.NORMAL
	screen._refresh()


func _mask(pid: int, card_name: String) -> CardInstance:
	var card := give_hand(pid, card_name)
	g.put_from_hand_face_down(card, pid)
	assert_true(card.face_down and card.zone == Mtg.Zone.BATTLEFIELD, "control: it lies face down")
	return card


## Seat [param pid] casts Twiddle at [param target]; both pass; the question
## is held for it.
func _twiddle(pid: int, target: CardInstance) -> PlayerChoice:
	_stand(pid)
	var twiddle := give_hand(pid, "Twiddle")
	add_mana(pid, Mtg.ManaColor.U)
	assert_ok(g.cast_spell(pid, twiddle, [TargetRef.card(target)]))
	assert_ok(g.pass_priority(pid))
	assert_ok(g.pass_priority(1 - pid))
	assert_not_null(g.awaiting_choice, "control: Twiddle asks its caster")
	if g.awaiting_choice != null:
		assert_eq(g.awaiting_choice.pid, pid)
	return g.awaiting_choice


## What the screen shows the asked seat: the line above the options and the
## options.
func _shown(choice: PlayerChoice) -> String:
	return DuelScreen.choice_question(choice) + "\n" + "\n".join(DuelScreen.choice_options(choice))


func test_against_the_computer_the_question_does_not_name_its_masked_creature() -> void:
	await _open(_vs_ai())
	var masked := _mask(1, "Serra Angel")
	put_battlefield(0, "Serra Angel")
	var asked := _twiddle(0, masked)
	if asked == null:
		return
	assert_eq(DuelScreen.choice_question(asked), "Twiddle a face-down creature: tap or untap?")
	assert_false(_shown(asked).contains("Serra Angel"), _shown(asked))


func test_against_the_computer_an_open_namesake_keeps_its_name() -> void:
	await _open(_vs_ai(121603))
	_mask(1, "Serra Angel")
	var open := put_battlefield(0, "Serra Angel")
	var asked := _twiddle(0, open)
	if asked == null:
		return
	assert_eq(DuelScreen.choice_question(asked), "Twiddle Serra Angel: tap or untap?")


func test_at_a_hotseat_each_seat_reads_only_its_own() -> void:
	await _open(_hotseat())
	var masked := _mask(0, "Serra Angel")
	var asked := _twiddle(1, masked)
	if asked == null:
		return
	assert_eq(DuelScreen.choice_question(asked), "Twiddle a face-down creature: tap or untap?",
		"the other hotseat seat does not read it")
	assert_false(_shown(asked).contains("Serra Angel"), _shown(asked))
	assert_ok(g.answer_choice(1))
	for _i in 6:
		if g.stack.is_empty(): break
		g.pass_priority(g.priority_player)
	assert_true(masked.face_down, "control: untapped, still face down")
	asked = _twiddle(0, masked)
	if asked == null:
		return
	assert_eq(DuelScreen.choice_question(asked), "Twiddle Serra Angel: tap or untap?",
		"its controller's own question names it (CR 708.5)")
