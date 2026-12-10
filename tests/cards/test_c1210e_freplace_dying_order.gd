extends GameTest
## TWO REPLACEMENTS FOR ONE DEATH (CR 616.1; campaign 2026-12-10, freplace
## R2 — the ROADMAP row "Two dying-card replacements are applied in a fixed
## order", lifted). [DyingReplacements].
##
## A creature's own "if this would die, ... instead" (Firestorm Phoenix: its
## owner's hand; Gravebane Zombie: its owner's library top) against an
## exile replacement for the same death (Forbidden Crypt's "exile that card
## instead", Disintegrate's "exile it instead"): the creature's CONTROLLER
## chooses which applies first — "Which replacement applies to Firestorm
## Phoenix first?" — and the computer, like every unasked seat, keeps the
## card (the hint). A person's question is held where the death happens:
## a resolution (the pre-flight), the combat damage step, the state-based
## sweep as a player receives priority, and at a network table for the
## guest seat. Two exile replacements need no question.

const PROMPT := "Which replacement applies to Firestorm Phoenix first?"
const HAND := "Return it to its owner's hand"
const LIBRARY := "Put it on top of its owner's library"
const EXILE := "Exile it"


func before_each() -> void:
	CardPacks.set_enabled("pack-8", true)
	CardRegistry.ensure_loaded()
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled("pack-8", false)


func _human(pid: int) -> void:
	g.agents[pid] = HumanAgent.new()
	g.interactive_choices = true


func _priority_to(pid: int) -> void:
	if g.priority_player != pid:
		assert_ok(g.pass_priority(g.priority_player))


## [param pid] casts [param card_name] at [param targets] with all the mana
## it needs, then both seats pass until a question is held or the stack is
## empty.
func _cast(pid: int, card_name: String, targets: Array, x := 0) -> CardInstance:
	_priority_to(pid)
	var card := give_hand(pid, card_name)
	for color in Mtg.WUBRG:
		add_mana(pid, color, 3)
	add_mana(pid, Mtg.ManaColor.C, x)
	assert_ok(g.cast_spell(pid, card, targets, x))
	_pass_on()
	return card


func _pass_on() -> void:
	var guard := 0
	while g.awaiting_choice == null and not g.stack.is_empty() and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1


func _phoenix_under_crypt(pid := 0) -> CardInstance:
	put_battlefield(pid, "Forbidden Crypt")
	return put_battlefield(pid, "Firestorm Phoenix")


func _in(inst: CardInstance, zone: Array) -> bool:
	return zone.has(inst)


# ------------------------------------------------- the computer's answer --

func test_the_computer_keeps_its_phoenix_under_its_crypt() -> void:
	var phoenix := _phoenix_under_crypt()
	_cast(1, "Terror", [TargetRef.card(phoenix)])
	assert_null(g.awaiting_choice, "a computer seat is never held")
	assert_eq(phoenix.zone, Mtg.Zone.HAND, "its own replacement, the one that keeps the card")
	assert_true(_in(phoenix, g.players[0].hand))


## Disintegrate's exile used to beat Gravebane Zombie's library in the fixed
## order; the Zombie's controller would always choose the library.
func test_the_computer_keeps_gravebane_zombie_from_disintegrate() -> void:
	var zombie := put_battlefield(1, "Gravebane Zombie")
	var library := g.players[1].library.size()
	_cast(0, "Disintegrate", [TargetRef.card(zombie)], 2)
	assert_eq(zombie.zone, Mtg.Zone.LIBRARY, "on top of its owner's library")
	assert_eq(g.players[1].library.size(), library + 1)
	assert_eq(g.players[1].library.back(), zombie)


func test_two_exile_replacements_ask_nobody() -> void:
	_human(1)
	put_battlefield(1, "Forbidden Crypt")
	var bear := put_battlefield(1, "Grizzly Bears")
	_cast(0, "Disintegrate", [TargetRef.card(bear)], 2)
	assert_null(g.awaiting_choice, "both orders exile it: no question")
	assert_eq(bear.zone, Mtg.Zone.EXILE)
	assert_true(g.unanswered_choices.is_empty())


# -------------------------------------------- a person, in a resolution --

func test_a_person_is_asked_in_the_resolution_and_may_exile_it() -> void:
	_human(0)
	var phoenix := _phoenix_under_crypt()
	_cast(1, "Terror", [TargetRef.card(phoenix)])
	var question: PlayerChoice = g.awaiting_choice
	assert_not_null(question, "the pre-flight holds the Terror on the question")
	if question == null: return
	assert_eq(question.pid, 0, "the creature's controller chooses (CR 616.1)")
	assert_eq(question.kind, PlayerChoice.Kind.OPTION)
	assert_eq(question.prompt, PROMPT)
	assert_eq(Array(question.options), [HAND, EXILE])
	assert_eq(int(question.hint), 0, "the hint keeps the card")
	assert_eq(question.source, "Terror")
	assert_eq(phoenix.zone, Mtg.Zone.BATTLEFIELD, "nothing has happened yet")
	assert_ok(g.answer_choice(1))
	assert_null(g.awaiting_choice)
	assert_eq(phoenix.zone, Mtg.Zone.EXILE, "the Crypt's exile first: it never dies")
	assert_false(_in(phoenix, g.players[0].graveyard))
	assert_false(_in(phoenix, g.players[0].hand))
	assert_true(g.unanswered_choices.is_empty())


func test_a_person_may_keep_it() -> void:
	_human(0)
	var phoenix := _phoenix_under_crypt()
	_cast(1, "Terror", [TargetRef.card(phoenix)])
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_ok(g.answer_choice(0))
	assert_eq(phoenix.zone, Mtg.Zone.HAND)
	assert_true(phoenix.revealed_in_hand, "the Phoenix's own rider came with it")


func test_gravebane_zombie_against_disintegrate_asks_its_controller() -> void:
	_human(1)
	var zombie := put_battlefield(1, "Gravebane Zombie")
	_cast(0, "Disintegrate", [TargetRef.card(zombie)], 2)
	var question: PlayerChoice = g.awaiting_choice
	assert_not_null(question)
	if question == null: return
	assert_eq(question.pid, 1)
	assert_eq(question.prompt, "Which replacement applies to Gravebane Zombie first?")
	assert_eq(Array(question.options), [LIBRARY, EXILE])
	assert_ok(g.answer_choice(1))
	assert_eq(zombie.zone, Mtg.Zone.EXILE)


## The Crypt names its OWNER's graveyard, but the dying creature is the
## affected object and it has a controller: the thief chooses.
func test_a_stolen_phoenix_is_the_thiefs_question() -> void:
	_human(0)
	var phoenix := _phoenix_under_crypt(1)
	_cast(0, "Control Magic", [TargetRef.card(phoenix)])
	assert_eq(phoenix.controller_id, 0)
	_cast(1, "Terror", [TargetRef.card(phoenix)])
	var question: PlayerChoice = g.awaiting_choice
	assert_not_null(question)
	if question == null: return
	assert_eq(question.pid, 0, "the controller, not the owner")
	assert_ok(g.answer_choice(1))
	assert_eq(phoenix.zone, Mtg.Zone.EXILE)
	assert_true(_in(phoenix, g.players[1].exile), "its owner's exile")


# ----------------------------------------------- a person, no resolution --

func _brute() -> CardInstance:
	return put_synthetic(1, CardData.new("Test Brute", "{4}", Mtg.CardType.CREATURE).pt(5, 5) \
		.with_keywords([Mtg.Keyword.FLYING]))


func test_the_combat_damage_step_is_held_on_the_question() -> void:
	_human(0)
	var phoenix := _phoenix_under_crypt()
	var brute := _brute()
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [phoenix.id]))
	var guard := 0
	while not g.awaiting_blockers and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_ok(g.declare_blockers(1, {brute.id: phoenix.id}))
	guard = 0
	while g.awaiting_choice == null and guard < 20 and g.current_step() != Mtg.Step.COMBAT_END:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	var question: PlayerChoice = g.awaiting_choice
	assert_not_null(question, "the damage step waits for the answer")
	if question == null: return
	assert_eq(question.prompt, PROMPT)
	assert_eq(question.source, "Firestorm Phoenix", "outside a resolution it wears the creature's name")
	assert_eq(brute.damage, 0, "nothing of the step has happened")
	assert_eq(phoenix.zone, Mtg.Zone.BATTLEFIELD)
	assert_refused(g.pass_priority(g.priority_player), "choice")
	assert_ok(g.answer_choice(1))
	assert_null(g.awaiting_choice)
	assert_eq(brute.damage, 3, "the step's damage, dealt once")
	assert_eq(phoenix.zone, Mtg.Zone.EXILE)
	assert_true(g.unanswered_choices.is_empty())


## Lethal damage no resolution and no combat step dealt is swept as the
## land's player receives priority ([method RegenerationHold.hold_sweep]).
func test_the_sweep_as_a_player_receives_priority_is_held() -> void:
	_human(0)
	var phoenix := _phoenix_under_crypt()
	phoenix.damage = 2   # SETUP: marked lethal damage the next sweep finds
	var land := give_hand(0, "Mountain")
	assert_ok(g.play_land(0, land))
	var question: PlayerChoice = g.awaiting_choice
	assert_not_null(question, "the sweep waits")
	if question == null: return
	assert_eq(question.prompt, PROMPT)
	assert_eq(phoenix.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(land.zone, Mtg.Zone.BATTLEFIELD, "the land was played, once")
	assert_ok(g.answer_choice(0))
	assert_eq(phoenix.zone, Mtg.Zone.HAND)
	assert_eq(g.players[0].battlefield.filter(func(i: CardInstance) -> bool: return i == land).size(), 1)
	assert_true(g.unanswered_choices.is_empty())


func test_a_death_is_undone_with_the_journal() -> void:
	var phoenix := _phoenix_under_crypt()
	var mark := g.make_mark()
	g.destroy(phoenix)
	assert_eq(phoenix.zone, Mtg.Zone.HAND)
	g.unmake_to(mark)
	g.end_search()
	assert_eq(phoenix.zone, Mtg.Zone.BATTLEFIELD)
	assert_true(g.players[0].battlefield.has(phoenix))


# ------------------------------------------------- a network table --------

func _line(view: Dictionary, part: String) -> int:
	var lines: Array = view.get("options", [])
	for i in lines.size():
		if String(lines[i]).contains(part):
			return i
	return -1


func test_a_guest_seat_answers_it_at_a_network_table() -> void:
	var duel := SgPracticeMatch.new(42)
	duel.game = g
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	g.interactive_choices = true
	var phoenix := _phoenix_under_crypt(1)
	duel.view(0)
	duel.view(1)
	var terror := give_hand(0, "Terror")
	add_mana(0, Mtg.ManaColor.B, 2)
	assert_ok(g.cast_spell(0, terror, [TargetRef.card(phoenix)]))
	var guard := 0
	while g.awaiting_choice == null and not g.stack.is_empty() and guard < 10:
		assert_ok(duel.act(g.priority_player, {"op": "pass"}))
		guard += 1
	assert_eq(duel.decision_state(), {"mode": "choice", "actor": 1})
	assert_eq(duel.view(0).choice, {}, "the caster only waits")
	var view: Dictionary = duel.view(1).choice
	if view.is_empty(): return
	assert_eq(String(view.prompt), PROMPT)
	assert_eq((view.options as Array).size(), 2)
	assert_false(bool(view.cancel))
	assert_refused(duel.act(1, {"op": "cancel"}), "must be answered")
	assert_refused(duel.act(0, {"op": "choice", "picks": [0]}))
	assert_ok(duel.act(1, {"op": "choice", "picks": [_line(view, "Exile")]}))
	assert_null(g.awaiting_choice)
	assert_eq(phoenix.zone, Mtg.Zone.EXILE)
