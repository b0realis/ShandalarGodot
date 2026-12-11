extends GameTest
## Rules-engine campaign 2026-12-10 (fleft): the traced card leftovers.
##
## - Glyph of Reincarnation: a TOKEN that dies this way is a creature that
##   died (CR 700.4, 111.7) and earns its controller's graveyard a body; and
##   "destroy all ..." happens before "for each creature that died this way"
##   — the first body is chosen from a graveyard that already holds every
##   victim.
## - Time Vault: "skip that turn instead. If you do, untap this artifact" —
##   the untap is the first thing of the NEXT turn that actually occurs
##   (CR 614.10b), not an event of the turn that is skipped.
## - Sword of the Ages: the total power sums NEGATIVE powers as they are
##   (CR 107.1b); only a total below zero is read as zero.
## - Glyph of Delusion: "At the beginning of your upkeep, remove a glyph
##   counter from this creature" is a granted TRIGGERED ability on the stack
##   (CR 603), not a turn-based tick.


## Answers every card question with the first candidate and remembers the
## NAMES offered each time.
class Recorder extends DecisionAgent:
	var offered: Array = []
	func answer_card(_game: MtgGame, _pid: int, candidates: Array[CardInstance],
			_prompt: String) -> CardInstance:
		var names: Array = []
		for card in candidates:
			names.append(card.data.card_name)
		names.sort()
		offered.append(names)
		return candidates[0] if not candidates.is_empty() else null


## Answers the Time Vault question from a list, the last answer repeating.
class VaultSeat extends DecisionAgent:
	var answers: Array = [1]
	var asked := 0
	var hints: Array = []
	func answer_option(_game: MtgGame, _pid: int, _prompt: String,
			_options: Array[String], hint: int) -> int:
		hints.append(hint)
		var index := int(answers[mini(asked, answers.size() - 1)])
		asked += 1
		return index


func _bury(pid: int, card_name: String) -> CardInstance:
	var card := give_hand(pid, card_name)
	g.players[pid].hand.erase(card)
	card.zone = Mtg.Zone.GRAVEYARD
	g.players[pid].graveyard.append(card)
	return card


func _soldier() -> CardData:
	return CardData.new("Soldier", "", Mtg.CardType.CREATURE).pt(1, 1) \
		.with_colors(Mtg.ManaColor.W).with_subtypes(["soldier"])


## P1 casts Glyph of Reincarnation on [param wall] in P0's postcombat main.
func _cast_glyph_of_reincarnation(wall: CardInstance) -> void:
	var glyph := give_hand(1, "Glyph of Reincarnation")
	advance_to_step(Mtg.Step.MAIN2)
	assert_ok(g.pass_priority(0))
	add_mana(1, Mtg.ManaColor.G)
	assert_ok(g.cast_spell(1, glyph, [TargetRef.card(wall)]))
	resolve_stack()


# ------------------------------------------------- Glyph of Reincarnation --

func test_glyph_of_reincarnation_counts_a_token_that_died() -> void:
	var token: CardInstance = g.create_token(0, _soldier())[0]
	token.summoning_sick = false
	var wall := put_battlefield(1, "Wall of Stone")
	var angel := _bury(0, "Serra Angel")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [token.id]))
	resolve_stack()
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {wall.id: token.id}))
	_cast_glyph_of_reincarnation(wall)
	assert_null(g.find_instance(token.id), "the token died, then ceased to exist (CR 111.7)")
	assert_eq(angel.zone, Mtg.Zone.BATTLEFIELD,
		"it DIED this way, so its controller's graveyard gives a body")
	assert_eq(angel.controller_id, 0, "under its owner's control")


func test_glyph_of_reincarnation_destroys_them_all_before_the_first_body() -> void:
	var giant := put_battlefield(0, "Hill Giant")
	var bears := put_battlefield(0, "Grizzly Bears")
	var wall := put_battlefield(1, "Wall of Stone")
	var seat := Recorder.new()
	g.set_agent(1, seat)
	advance_to_step(Mtg.Step.MAIN2)
	# The Wall blocked both this turn (two combats; the history is what the
	# card reads).
	wall.blocked_ids_this_turn = {giant.id: 0, bears.id: 0}
	_cast_glyph_of_reincarnation(wall)
	assert_eq(seat.offered.size(), 2, "one body per creature that died")
	assert_eq(seat.offered[0], ["Grizzly Bears", "Hill Giant"],
		"both victims are in the graveyard when the first body is chosen")
	assert_eq(giant.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)


func test_glyph_of_reincarnation_gives_nothing_for_a_creature_that_did_not_die() -> void:
	# Firestorm Phoenix returns to its owner's hand instead of dying: no
	# body for it, though a creature card waits in the graveyard.
	var phoenix := put_battlefield(0, "Firestorm Phoenix")
	var wall := put_battlefield(1, "Wall of Air")   # it flies: a Wall that can block it
	var angel := _bury(0, "Serra Angel")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [phoenix.id]))
	resolve_stack()
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {wall.id: phoenix.id}))
	_cast_glyph_of_reincarnation(wall)
	assert_eq(phoenix.zone, Mtg.Zone.HAND, "replaced: it never died")
	assert_eq(angel.zone, Mtg.Zone.GRAVEYARD, "so no body comes back")


# ------------------------------------------------------------- Time Vault --

func test_time_vault_untaps_as_the_first_thing_of_the_next_turn() -> void:
	var vault := put_battlefield(0, "Time Vault")
	assert_true(vault.tapped)
	var theirs := put_battlefield(1, "Forest")
	var seat := VaultSeat.new()
	g.set_agent(0, seat)
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()   # P1's turn 2
	theirs.tapped = true
	var seen: Array = []
	g.event_occurred.connect(func(ev: GameEvent) -> void:
		if ev.type == Mtg.EventType.BECAME_UNTAPPED and ev.data.get("instance") == vault:
			seen.append({"turn": g.turn_number, "active": g.active_player,
				"theirs_tapped": theirs.tapped}))
	advance_to_next_turn()   # P0's turn 3 is skipped: P1's turn 4
	assert_eq(seat.asked, 1)
	assert_false(vault.tapped)
	assert_eq(seen.size(), 1, "one untap")
	assert_eq(int(seen[0]["turn"]), 4, "in the next turn to occur (CR 614.10b), not the skipped one")
	assert_eq(int(seen[0]["active"]), 1)
	assert_true(bool(seen[0]["theirs_tapped"]),
		"its first thing — before that turn's untap step")
	assert_false(theirs.tapped, "then P1's untap step ran")


func test_time_vault_untap_waits_for_a_turn_that_occurs() -> void:
	var vault := put_battlefield(0, "Time Vault")
	var seat := VaultSeat.new()
	seat.answers = [1, 0]   # skip turn 3, play turn 5
	g.set_agent(0, seat)
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()   # P1's turn 2
	g.skip_next_turn(1)      # P1's turn 4 will be skipped too
	var seen: Array = []
	g.event_occurred.connect(func(ev: GameEvent) -> void:
		if ev.type == Mtg.EventType.BECAME_UNTAPPED and ev.data.get("instance") == vault:
			seen.append({"turn": g.turn_number, "active": g.active_player}))
	advance_to_next_turn()   # 3 skipped (Vault), 4 skipped (P1), 5 is P0's
	assert_eq(g.turn_number, 5)
	assert_eq(g.active_player, 0)
	assert_eq(seat.asked, 2,
		"still tapped as turn 5 would begin, so the Vault asks again (it untaps only once a turn occurs)")
	assert_eq(seen.size(), 1)
	assert_eq(int(seen[0]["turn"]), 5, "the first turn that actually occurred")
	assert_false(vault.tapped)


## P0 taps an untapped Vault in P1's turn 2 for an extra turn after it:
## turn 3 is P0's extra turn, turn 4 P0's own.
func _vault_extra_turn_after_theirs(agent: DecisionAgent) -> CardInstance:
	var vault := put_battlefield(0, "Time Vault")
	vault.tapped = false
	g.set_agent(0, agent)
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()   # P1's turn 2
	assert_ok(g.pass_priority(1))
	assert_ok(g.activate_ability(0, vault, 0, []))
	resolve_stack()
	assert_true(vault.tapped)
	return vault


func test_an_owed_vault_still_asks_but_hints_to_play() -> void:
	# The extra turn is skipped to untap the Vault; the next turn to occur
	# is P0's own, and the Vault — still tapped, its untap owed — asks
	# again (CR 614.10b). A second skip would bank nothing: the hint plays.
	var seat := VaultSeat.new()
	seat.answers = [1, 0]
	var vault := _vault_extra_turn_after_theirs(seat)
	advance_to_next_turn()   # turn 3 skipped, turn 4 played
	assert_eq(seat.asked, 2)
	assert_eq(int(seat.hints[1]), 0, "the owed Vault's hint is to play the turn")
	assert_eq(g.turn_number, 4)
	assert_eq(g.active_player, 0)
	assert_false(vault.tapped, "untapped as turn 4's first thing")


func test_the_computer_does_not_skip_a_second_turn_for_one_untap() -> void:
	# A Wizard with nothing to cast and nothing to attack with calls its
	# extra turn dead and skips it; the turn after is its own, and the
	# untap is already owed — it plays it rather than skip again.
	var ai := AiPlayer.new(0, AiProfile.wizard())
	assert_true(ai.profile.takes_the_turn)
	var vault := _vault_extra_turn_after_theirs(ai)
	advance_to_next_turn()
	assert_eq(g.turn_number, 4, "turn 3 skipped, turn 4 played")
	assert_eq(g.active_player, 0)
	assert_false(vault.tapped)
	assert_string_contains("\n".join(g.log_lines), "P0 skips the turn")


func test_time_vault_pending_untap_is_journaled() -> void:
	var vault := put_battlefield(0, "Time Vault")
	var seat := VaultSeat.new()
	g.set_agent(0, seat)
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()   # P1's turn 2, its main phase
	g.undo_log = UndoLog.new()
	var mark := g.make_mark()
	advance_to_next_turn()   # across the skipped turn 3 into turn 4
	assert_false(vault.tapped)
	g.unmake_to(mark)
	g.undo_log = null
	assert_true(vault.tapped, "the untap is undone")
	var pending: Variant = g.get("_untaps_after_skip")
	assert_true(pending is Array and (pending as Array).is_empty(), "and nothing is left pending")
	assert_eq(g.turn_number, 2)


# ------------------------------------------------------ Sword of the Ages --

func test_sword_of_the_ages_sums_a_negative_power_as_it_is() -> void:
	var sword := put_battlefield(0, "Sword of the Ages")
	sword.tapped = false
	put_battlefield(0, "Craw Wurm")                     # 6 power
	var bears := put_battlefield(0, "Grizzly Bears")
	advance_to_step(Mtg.Step.MAIN1)
	g.continuous.add_until_eot_pump(bears.id, -4, 0)
	g.recalculate()
	assert_eq(bears.cur_power, -2)
	assert_ok(g.activate_ability(0, sword, 0, [TargetRef.player(1)]))
	resolve_stack()
	assert_eq(g.players[1].life, 16, "6 + (-2) = 4 (CR 107.1b: the sum uses the negative value)")


func test_sword_of_the_ages_reads_a_negative_total_as_zero() -> void:
	var sword := put_battlefield(0, "Sword of the Ages")
	sword.tapped = false
	var bears := put_battlefield(0, "Grizzly Bears")
	advance_to_step(Mtg.Step.MAIN1)
	g.continuous.add_until_eot_pump(bears.id, -4, 0)
	g.recalculate()
	assert_ok(g.activate_ability(0, sword, 0, [TargetRef.player(1)]))
	resolve_stack()
	assert_eq(g.players[1].life, 20, "a total of -2 deals no damage")
	assert_eq(g.players[0].life, 20)


# ------------------------------------------------------ Glyph of Delusion --

## P0's Bears attack into P1's Wall, which blocks; P1 glyphs them.
func _glyphed_bears() -> CardInstance:
	var bears := put_battlefield(0, "Grizzly Bears")
	var wall := put_battlefield(1, "Wall of Stone")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [bears.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {wall.id: bears.id}))
	resolve_stack()
	assert_ok(g.pass_priority(0))
	var glyph := give_hand(1, "Glyph of Delusion")
	add_mana(1, Mtg.ManaColor.U, 1)
	assert_ok(g.cast_spell(1, glyph, [TargetRef.card(bears), TargetRef.card(wall)]))
	resolve_stack()
	assert_eq(int(bears.counters.get("glyph", 0)), 2, "X = its power")
	return bears


## Advance to [param pid]'s next upkeep with something on the stack.
func _to_upkeep_stack_of(pid: int) -> void:
	var turn := g.turn_number
	var guard := 0
	while not (g.turn_number != turn and g.active_player == pid
			and g.current_step() == Mtg.Step.UPKEEP and not g.stack.is_empty()) \
			and not g.game_over and guard < 300:
		_advance_once()
		guard += 1
	assert_lt(guard, 300, "reached the upkeep with a trigger on the stack")


static func _glyph_items(game: MtgGame) -> int:
	var n := 0
	for item in game.stack:
		if item.kind == Mtg.StackKind.TRIGGER and item.description.contains("glyph counter"):
			n += 1
	return n


func test_the_glyph_counter_is_removed_by_a_trigger_on_the_stack() -> void:
	var bears := _glyphed_bears()
	_to_upkeep_stack_of(0)
	assert_eq(_glyph_items(g), 1, "the granted upkeep ability triggered")
	assert_eq(int(bears.counters.get("glyph", 0)), 2, "nothing removed until it resolves")
	assert_eq(g.priority_player, 0)
	assert_ok(g.pass_priority(0))
	assert_eq(g.priority_player, 1, "the opponent may respond to it")
	assert_eq(int(bears.counters.get("glyph", 0)), 2)
	assert_ok(g.pass_priority(1))
	assert_eq(int(bears.counters.get("glyph", 0)), 1, "resolved: one counter removed")
	assert_true(bears.tapped, "still held by its other ability")


func test_the_glyph_trigger_goes_on_the_stack_with_the_other_upkeep_triggers() -> void:
	var bears := _glyphed_bears()
	put_battlefield(0, "Juzám Djinn")
	_to_upkeep_stack_of(0)
	assert_eq(g.stack.size(), 2, "the Djinn's and the Glyph's, one upkeep batch")
	assert_eq(_glyph_items(g), 1)
	resolve_stack()
	assert_eq(int(bears.counters.get("glyph", 0)), 1)
	assert_eq(g.players[0].life, 19)


func test_a_glyph_trigger_answers_nothing_once_the_creature_has_left() -> void:
	var bears := _glyphed_bears()
	_to_upkeep_stack_of(0)
	assert_eq(_glyph_items(g), 1)
	g.return_to_hand(bears)
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.HAND)
	assert_false(bears.counters.has("glyph"), "a new object in the hand (CR 400.7)")
	assert_eq(_glyph_items(g), 0)


## The owner's ruling of 2026-12-11 ("Stop after last counter - card in
## graveyard, effect stopped!"): the grant ends as its last glyph counter
## goes — no empty upkeep trigger after it, and the creature untaps.
static func _has_glyph_ability(inst: CardInstance) -> bool:
	for ability in inst.cur_triggered_abilities:
		if ability.text.contains("glyph counter"):
			return true
	return false


func test_the_glyph_stops_after_its_last_counter() -> void:
	var bears := _glyphed_bears()
	assert_true(_has_glyph_ability(bears), "granted")
	for left in [1, 0]:
		_to_upkeep_stack_of(0)
		assert_eq(_glyph_items(g), 1)
		resolve_stack()
		assert_eq(int(bears.counters.get("glyph", 0)), left)
	assert_false(_has_glyph_ability(bears), "the last counter gone: the grant is over")
	var turn := g.turn_number
	var guard := 0
	while not (g.turn_number != turn and g.active_player == 0
			and g.current_step() == Mtg.Step.DRAW) and guard < 300:
		assert_eq(_glyph_items(g), 0, "no empty upkeep trigger")
		_advance_once()
		guard += 1
	assert_lt(guard, 300)
	assert_false(bears.tapped, "untapped: no counter holds it")


func test_counters_removed_another_way_end_the_glyph_too() -> void:
	var bears := _glyphed_bears()
	g.remove_counters(bears, "glyph", 1)
	assert_true(_has_glyph_ability(bears), "one counter left: still granted")
	g.remove_counters(bears, "glyph", 1)
	assert_false(_has_glyph_ability(bears), "none left: over")
