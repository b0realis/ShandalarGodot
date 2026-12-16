extends GutTest
## Campaign 2026-12-15b (flan L1) — A REFUSED ATTACK DECLARATION AT THE
## LOCAL AND THE HOTSEAT TABLE.
##
## The engine judges some things only on the WHOLE attack declaration
## ([method MtgGame.declare_attackers]): the attacker cap (Caverns of
## Despair: `no more than 2 creatures can attack each combat`), a cost that
## cannot be paid, a band, a companion. A click checks only the creature.
## Under the 1997 answer of `RulesOptions.attackers_revocable` (manual
## p.86: a named attacker is final) a lineup refused for one attacker too
## many was kept and could never be mended: no attacker came back, Cancel
## was not offered, every Done was refused again.
##
## A REFUSED DECLARATION DECLARED NOTHING, so nothing in it is final: after
## the refusal the lineup stays, the bar says why (and, under the 1997
## answer, that attackers may be taken back), a click takes an attacker
## back and Cancel clears the lineup — under every preset. A lineup that
## was never refused is final as before, and so is the next declaration.

const CAP := "no more than 2 creatures can attack each combat"
## The same refusal on the Situation Bar, where a refusal a person reads
## begins with a capital ([RefusalText]; the follow-up of 2026-12-15).
const CAP_SAID := "No more than 2 creatures can attack each combat"

var screen: DuelScreen


func after_each() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _open(config: DuelConfig = null) -> void:
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	if config != null:
		screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	screen.stops.clear_all()


func _vs_computer() -> DuelConfig:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 1000.0
	config.rng_seed = 121501
	return config


func _hotseat() -> DuelConfig:
	var config := DuelConfig.hotseat_default()
	config.rng_seed = 121502
	return config


func _summon(card_name: String, pid: int) -> CardInstance:
	var g: MtgGame = screen.game
	var inst := CardInstance.new(CardRegistry.get_card(card_name),
		g._next_instance_id, pid)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	g._put_on_battlefield(inst, pid)
	inst.summoning_sick = false
	return inst


## Seat [param pid]'s turn, the engine waiting on its attack declaration.
func _attackers_moment(pid := 0) -> void:
	var g: MtgGame = screen.game
	g.active_player = pid
	g._step_index = Mtg.STEP_ORDER.find(Mtg.Step.DECLARE_ATTACKERS)
	g.awaiting_attackers = true
	screen.mode = DuelScreen.Mode.NORMAL
	screen._refresh()
	assert_eq(screen.mode, DuelScreen.Mode.ATTACKERS, "control: the seat chooses attackers")


func _prompt() -> String:
	return screen._prompt_label.text


## Three creatures of [param pid] under Caverns of Despair, all three
## pencilled, Done pressed: the engine refuses the declaration whole.
func _refused_lineup(pid := 0) -> Array:
	_summon("Caverns of Despair", 1 - pid)
	var three: Array = [_summon("Grizzly Bears", pid), _summon("Hill Giant", pid),
		_summon("Gray Ogre", pid)]
	_attackers_moment(pid)
	for card: CardInstance in three:
		screen._on_card_clicked(card)
	assert_eq(screen._selected_attackers.size(), 3, "control: each click was taken")
	screen._on_done()
	assert_true(screen.game.awaiting_attackers, "control: the engine refused the declaration")
	assert_true(screen.game.combat.attackers.is_empty(), "control: nothing was declared")
	return three


# ============================================ the 1997 answer: final ==

func test_1997_before_any_refusal_a_named_attacker_is_final() -> void:
	await _open(_vs_computer())
	screen.game.rules.attackers_revocable = false
	var bears := _summon("Grizzly Bears", 0)
	_summon("Hill Giant", 0)
	_attackers_moment()
	screen._on_card_clicked(bears)
	screen._on_card_clicked(bears)
	assert_true(screen._selected_attackers.has(bears.id), "control: it is not taken back")
	assert_eq(_prompt(), "Grizzly Bears is already attacking — attackers are final.")
	assert_false(screen._can_cancel(), "control: no Cancel under the 1997 answer")


func test_1997_a_refused_lineup_stays_and_the_bar_says_why_and_how() -> void:
	await _open(_vs_computer())
	screen.game.rules.attackers_revocable = false
	var three := _refused_lineup()
	assert_eq(screen._selected_attackers, [three[0].id, three[1].id, three[2].id],
		"the lineup stays")
	assert_eq(screen.mode, DuelScreen.Mode.ATTACKERS)
	assert_eq(_prompt(), CAP_SAID + ". Attackers may be taken back.")


func test_1997_a_refused_lineup_is_mended_by_taking_an_attacker_back() -> void:
	await _open(_vs_computer())
	screen.game.rules.attackers_revocable = false
	var three := _refused_lineup()
	screen._on_card_clicked(three[2])
	assert_eq(screen._selected_attackers, [three[0].id, three[1].id],
		"a click takes an attacker of the refused lineup back")
	screen._on_done()
	var g: MtgGame = screen.game
	assert_false(g.awaiting_attackers, "the mended lineup is declared")
	assert_true(g.combat.attackers.has(three[0].id))
	assert_true(g.combat.attackers.has(three[1].id))
	assert_false(g.combat.attackers.has(three[2].id))
	assert_eq(screen._selected_attackers, [], "and the pencilled lineup is spent")


func test_1997_cancel_is_offered_after_a_refusal_and_then_attackers_are_final_again() -> void:
	await _open(_vs_computer())
	screen.game.rules.attackers_revocable = false
	var three := _refused_lineup()
	screen._refresh()
	assert_true(screen._can_cancel(), "the refused lineup can be cancelled")
	assert_true(screen._cancel_button.visible, "and the bar offers it")
	screen._on_escape()
	assert_eq(screen._selected_attackers, [], "Esc is just like Cancel: the lineup is cleared")
	assert_eq(screen.mode, DuelScreen.Mode.ATTACKERS, "the declaration is still the seat's to make")
	# A lineup made afresh was never refused: named attackers are final.
	screen._on_card_clicked(three[0])
	screen._on_card_clicked(three[0])
	assert_true(screen._selected_attackers.has(three[0].id))
	assert_eq(_prompt(), "Grizzly Bears is already attacking — attackers are final.")
	assert_false(screen._can_cancel())


func test_1997_the_next_declaration_is_final_again() -> void:
	await _open(_vs_computer())
	screen.game.rules.attackers_revocable = false
	var three := _refused_lineup()
	screen._on_card_clicked(three[2])
	screen._on_done()
	assert_false(screen.game.awaiting_attackers, "control: declared")
	# The same seat declares again (another combat): nothing carries over.
	var g: MtgGame = screen.game
	g.combat.clear()
	for card: CardInstance in three:
		card.tapped = false
	_attackers_moment()
	assert_eq(screen._selected_attackers, [], "control: a fresh lineup")
	screen._on_card_clicked(three[0])
	screen._on_card_clicked(three[0])
	assert_true(screen._selected_attackers.has(three[0].id), "final again")
	assert_false(screen._can_cancel())


func test_1997_the_attack_all_key_needs_no_second_press_over_a_refused_lineup() -> void:
	await _open(_vs_computer())
	screen.game.rules.attackers_revocable = false
	var three := _refused_lineup()
	screen._on_card_clicked(three[2])
	screen._on_card_clicked(three[1])
	assert_eq(screen._selected_attackers, [three[0].id], "control: two taken back")
	screen._attack_with_everything()
	assert_eq(screen._selected_attackers.size(), 3,
		"one press: what it adds can be taken back in this declaration")


func test_1997_an_empty_lineup_refused_is_told_plainly() -> void:
	await _open(_vs_computer())
	screen.game.rules.attackers_revocable = false
	var juggernaut := _summon("Juggernaut", 0)
	_attackers_moment()
	screen._on_done()
	assert_true(screen.game.awaiting_attackers, "control: the Juggernaut must attack")
	assert_eq(_prompt(), "Juggernaut attacks each combat if able",
		"nothing is pencilled, so there is nothing to take back")
	# Mended by adding: the Juggernaut joins — named after the refusal, it
	# is as final as any attacker — and Done declares it.
	screen._on_card_clicked(juggernaut)
	screen._on_card_clicked(juggernaut)
	assert_true(screen._selected_attackers.has(juggernaut.id), "final: it was in no refused lineup")
	assert_false(screen._can_cancel())
	screen._on_done()
	assert_false(screen.game.awaiting_attackers)
	assert_true(screen.game.combat.attackers.has(juggernaut.id))


# ================================================ the modern answer ==

func test_modern_a_refused_lineup_stays_with_the_plain_words() -> void:
	await _open(_vs_computer())
	assert_true(screen.game.rules.attackers_revocable, "control: the modern answer")
	var three := _refused_lineup()
	assert_eq(screen._selected_attackers.size(), 3, "the lineup stays")
	assert_eq(_prompt(), CAP_SAID, "the engine's words, nothing added")
	screen._on_card_clicked(three[0])
	assert_eq(screen._selected_attackers, [three[1].id, three[2].id])
	screen._on_done()
	assert_false(screen.game.awaiting_attackers, "the mended lineup is declared")


# ======================================================= the hotseat ==

func test_hotseat_the_seat_on_move_mends_its_refused_lineup_under_1997() -> void:
	await _open(_hotseat())
	screen.game.rules.attackers_revocable = false
	var three := _refused_lineup(1)
	assert_eq(screen._selected_attackers.size(), 3, "the lineup stays")
	assert_eq(_prompt(), CAP_SAID + ". Attackers may be taken back.")
	assert_true(screen._can_cancel())
	screen._on_card_clicked(three[0])
	assert_eq(screen._selected_attackers, [three[1].id, three[2].id])
	screen._on_done()
	var g: MtgGame = screen.game
	assert_false(g.awaiting_attackers, "the mended lineup is declared")
	assert_true(g.combat.attackers.has(three[1].id))
	assert_true(g.combat.attackers.has(three[2].id))
