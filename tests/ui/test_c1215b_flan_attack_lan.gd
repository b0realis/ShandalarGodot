extends GameTest
## Campaign 2026-12-15b (flan L1) — A REFUSED ATTACK DECLARATION AT AN
## SGMANALINK TABLE, through the referee (`SgPracticeMatch`) and the real
## networked screen (`SgDuelView`), for either seat.
##
## Measured before the fix: the seat's pencilled attackers were thrown away
## the moment the declaration was SENT (`DuelScreen._on_confirm` cleared
## them on the projection's "" — "sent"), so the referee's refusal arrived
## over an empty lineup. The block lineup has stayed since the campaign of
## 2026-12-15 (pblock B1); the attack lineup was left because under the
## 1997 answer of `attackers_revocable` a kept, refused lineup could not be
## mended. Now:
##  * the lineup (and its bands) stays until the referee's next view takes
##    the declaration, or its refusal comes back over it;
##  * the referee's sentence is on the bar;
##  * a refused lineup is mended under every preset — a refused declaration
##    declared nothing — and under the 1997 answer the bar says so;
##  * a declaration that was not sent at all (the connection is down) is
##    not a refused one;
##  * a view that takes a pencilled creature away does not break the seat.

const CAP := "no more than 2 creatures can attack each combat"
## The same refusal on the Situation Bar, where a refusal a person reads
## begins with a capital ([RefusalText]; the follow-up of 2026-12-15).
const CAP_SAID := "No more than 2 creatures can attack each combat"

var referee: SgPracticeMatch
var revision := 1
var commands: Array = []
var refusals: Array = []


func before_each() -> void:
	super.before_each()
	referee = SgPracticeMatch.new(42)
	referee.game = g
	revision = 1
	commands.clear()
	refusals.clear()
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())


func after_each() -> void:
	referee = null
	g = null


# ---------------------------------------------------------------- fixture --

func _room(seat := 0) -> Dictionary:
	return {"id": "r1", "name": "Attacks", "seat": seat,
		"names": ["Azure Fox", "Amber Owl"], "revision": revision,
		"ready": [true, true], "connected": [true, true], "game": referee.view(seat),
		"deck_names": referee.deck_names.duplicate(), "deck": {}}


func _screen(seat := 0) -> SgDuelView:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 600)
	add_child_autofree(viewport)
	var screen := SgDuelView.new()
	screen.stops.from_masks(PackedInt32Array([255, 255, 255, 255]))
	viewport.add_child(screen)
	screen.action_requested.connect(_act.bind(screen, seat))
	screen.present(_room(seat), true, false)
	return screen


func _act(action: Dictionary, screen: SgDuelView, seat: int) -> void:
	commands.append(action.duplicate(true))
	var error := referee.act(seat, action)
	if not error.is_empty():
		refusals.append(error)
		screen.show_notice(error)
	else: revision += 1
	screen.present.call_deferred(_room(seat), true, false)


func _pump() -> void:
	for i in 8: await get_tree().process_frame


func _local(screen: SgDuelView, card: CardInstance) -> CardInstance:
	return screen.game.find_instance(screen.projection.local_id(referee._handle(int(screen._room.seat), card)))


func _prompt(screen: SgDuelView) -> String:
	return screen._prompt_label.text


## Seat [param seat]'s turn; the referee waits for its attackers.
func _attackers_moment(seat: int) -> void:
	g._probing = true
	g.active_player = seat
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.DECLARE_ATTACKERS))
	g.awaiting_attackers = true
	g._probing = false


## Caverns of Despair and three creatures of [param seat]; its screen, in
## the attack declaration.
func _capped_table(seat: int) -> Array:
	put_battlefield(1 - seat, "Caverns of Despair")
	var three: Array = [put_battlefield(seat, "Grizzly Bears"), put_battlefield(seat, "Hill Giant"),
		put_battlefield(seat, "Gray Ogre")]
	_attackers_moment(seat)
	return three


func _click(screen: SgDuelView, card: CardInstance) -> void:
	screen._on_card_clicked(_local(screen, card))


func _local_ids(screen: SgDuelView, cards: Array) -> Array:
	var ids: Array = []
	for card: CardInstance in cards: ids.append(_local(screen, card).id)
	return ids


## The seat pencils all of [param three] and presses Done: sent, refused by
## the referee for the cap, and the seat still holds its lineup.
func _send_and_be_refused(screen: SgDuelView, three: Array) -> void:
	for card: CardInstance in three: _click(screen, card)
	var before: Array = screen._selected_attackers.duplicate()
	assert_eq(before, _local_ids(screen, three), "control: all three are pencilled")
	screen._on_done()
	assert_eq(commands.size(), 1, "the declaration was sent")
	assert_eq(commands[0].op, "attack_bands")
	assert_eq(refusals, [CAP], "the referee's answer")
	await _pump()
	assert_true(g.awaiting_attackers, "the referee still waits")
	assert_true(g.combat.attackers.is_empty(), "nothing was declared")
	assert_eq(Array(screen._selected_attackers), before, "the seat's lineup stays")
	assert_eq(screen.mode, DuelScreen.Mode.ATTACKERS)
	assert_false(screen.projection.locked, "and the seat may go on")


## The lineup is mended from where it stood and declared.
func _mend_and_declare(screen: SgDuelView, three: Array) -> void:
	_click(screen, three[2])
	assert_eq(Array(screen._selected_attackers), _local_ids(screen, [three[0], three[1]]),
		"a click takes an attacker of the refused lineup back")
	screen._on_done()
	assert_eq(commands.size(), 2)
	assert_eq(refusals.size(), 1, "the mended lineup is not refused")
	assert_false(g.awaiting_attackers, "the referee declared it")
	assert_true(g.combat.attackers.has(three[0].id))
	assert_true(g.combat.attackers.has(three[1].id))
	assert_false(g.combat.attackers.has(three[2].id))
	await _pump()
	assert_eq(Array(screen._selected_attackers), [], "the pencilled lineup went with the declaration")
	assert_ne(screen.mode, DuelScreen.Mode.ATTACKERS)


# ==================================================== the modern answer ==

func test_modern_the_hosts_seat_keeps_a_refused_lineup_and_mends_it() -> void:
	var three := _capped_table(0)
	var screen := _screen(0)
	await _pump()
	assert_eq(screen.mode, DuelScreen.Mode.ATTACKERS, "control: the seat chooses attackers")
	await _send_and_be_refused(screen, three)
	assert_eq(_prompt(screen), CAP_SAID, "the referee's words, nothing added")
	await _mend_and_declare(screen, three)


func test_modern_the_guests_seat_keeps_a_refused_lineup_and_mends_it() -> void:
	var three := _capped_table(1)
	var screen := _screen(1)
	await _pump()
	assert_eq(screen.mode, DuelScreen.Mode.ATTACKERS, "control: the seat chooses attackers")
	await _send_and_be_refused(screen, three)
	assert_eq(_prompt(screen), CAP_SAID)
	await _mend_and_declare(screen, three)


# ====================================================== the 1997 answer ==

func test_1997_a_refused_lineup_stays_is_explained_and_is_mended() -> void:
	g.rules.attackers_revocable = false
	var three := _capped_table(1)
	var screen := _screen(1)
	await _pump()
	assert_false(screen.game.rules.attackers_revocable, "control: the seat knows the table's rule")
	# Before any refusal a named attacker is final, as at a local table.
	_click(screen, three[0])
	_click(screen, three[0])
	assert_true(screen._selected_attackers.has(_local(screen, three[0]).id))
	assert_eq(_prompt(screen), "Grizzly Bears is already attacking — attackers are final.")
	assert_false(screen._can_cancel())
	screen._selected_attackers.clear()
	await _send_and_be_refused(screen, three)
	assert_eq(_prompt(screen), CAP_SAID + ". Attackers may be taken back.")
	assert_true(screen._can_cancel(), "Cancel is offered over the refused lineup")
	await _mend_and_declare(screen, three)


func test_1997_cancel_clears_a_refused_lineup_and_sends_nothing() -> void:
	g.rules.attackers_revocable = false
	var three := _capped_table(0)
	var screen := _screen(0)
	await _pump()
	await _send_and_be_refused(screen, three)
	screen._on_cancel()
	assert_eq(Array(screen._selected_attackers), [], "the lineup is cleared")
	assert_eq(commands.size(), 1, "nothing more went to the referee")
	assert_eq(screen.mode, DuelScreen.Mode.ATTACKERS)
	# Made afresh, the lineup is final again.
	_click(screen, three[0])
	_click(screen, three[0])
	assert_true(screen._selected_attackers.has(_local(screen, three[0]).id))
	assert_false(screen._can_cancel())


# ================================================================ bands ==

func test_a_pencilled_band_stays_with_a_refused_lineup() -> void:
	put_battlefield(1, "Caverns of Despair")
	var hero := put_battlefield(0, "Benalish Hero")
	var pegasus := put_battlefield(0, "Mesa Pegasus")
	var bears := put_battlefield(0, "Grizzly Bears")
	_attackers_moment(0)
	var screen := _screen(0)
	await _pump()
	_click(screen, hero)
	_click(screen, pegasus)
	_click(screen, hero)   # "Band with which attacker?" — with the Hero
	assert_eq(screen._selected_bands.size(), 1, "control: one band pencilled")
	_click(screen, bears)
	if screen._band_candidate != -1:
		_click(screen, bears)   # the Bears attack alone
	var band: Array = screen._selected_bands.duplicate(true)
	screen._on_done()
	assert_eq(refusals, [CAP])
	await _pump()
	assert_eq(screen._selected_attackers.size(), 3, "the lineup stays")
	assert_eq(screen._selected_bands, band, "and so does its band")
	# Mended: the Bears stay home, the band attacks.
	_click(screen, bears)
	screen._on_done()
	assert_false(g.awaiting_attackers, "the referee declared it")
	assert_true(g.combat.band_of(hero.id).has(pegasus.id), "as a band")
	await _pump()
	assert_eq(screen._selected_bands, [], "the pencilled band is spent")


# ============================================================ not sent ==

func test_a_declaration_that_was_not_sent_is_not_a_refused_one() -> void:
	g.rules.attackers_revocable = false
	var three := _capped_table(0)
	var screen := _screen(0)
	await _pump()
	for card: CardInstance in three: _click(screen, card)
	var before: Array = screen._selected_attackers.duplicate()
	# The lobby answers on the spot while the connection is down.
	screen._sent_op = "attack_bands"
	screen._awaiting_ack = true
	screen.show_notice(SgLocalClient.NOT_CONNECTED)
	assert_eq(Array(screen._selected_attackers), before, "the lineup stays")
	assert_eq(_prompt(screen), SgLocalClient.NOT_CONNECTED, "the lobby's words, nothing added")
	assert_true(screen.projection.locked, "the table waits for the connection")
	screen.projection.locked = false
	assert_false(screen._can_cancel(), "nothing was refused: named attackers are still final")


# ================================================ a view that takes a card ==

func test_a_view_that_takes_a_pencilled_creature_away_does_not_break_the_seat() -> void:
	var three := _capped_table(0)
	var screen := _screen(0)
	await _pump()
	await _send_and_be_refused(screen, three)
	# The table changes under the kept lineup: one pencilled creature is gone.
	g.exile_permanent(three[2])
	revision += 1
	screen.present(_room(0), true, false)
	await _pump()
	assert_eq(screen.mode, DuelScreen.Mode.ATTACKERS, "the seat still declares")
	assert_eq(Array(screen._selected_attackers), _local_ids(screen, [three[0], three[1]]),
		"the creature that left is out of the lineup")
	screen._on_done()
	assert_eq(refusals.size(), 1, "what is left is declared")
	assert_false(g.awaiting_attackers)
	assert_true(g.combat.attackers.has(three[0].id))
	assert_true(g.combat.attackers.has(three[1].id))
