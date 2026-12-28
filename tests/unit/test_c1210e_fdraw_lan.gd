extends GameTest
## THE 1997 POTENTIAL DRAW AT AN SGMANALINK TABLE (rules-engine campaign
## 2026-12-10, fdraw). A guest's seat on the referee is a HumanAgent, so
## under `RulesOptions.potential_draws` its draw step's draws wait in its
## hand like a local player's. Both seats' views name how many wait
## (`presentation.players[i].potential_draws` — public), the guest takes
## one with the `draw` command (no fields), and the guest's own game — the
## projection of the referee's view — shows them and sends `draw` for a
## click. A computer seat at the table (a bot) draws at once.

const SANCTUARY_ASKS: String = preload("res://cards/sets/2ed/island_sanctuary.gd").QUESTION

var referee: SgPracticeMatch
var _revision := 1


func before_each() -> void:
	super.before_each()
	referee = SgPracticeMatch.new(42)
	referee.game = g
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	g.rules.potential_draws = true
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	referee = null
	g = null


## Pass until the guest's (seat 1's) draw step of turn 2 holds priority.
func _to_guest_draw_step() -> void:
	var guard := 0
	while not g.game_over and guard < 400 and g.awaiting_choice == null \
			and not (g.turn_number == 2 and g.current_step() == Mtg.Step.DRAW):
		_advance_once()
		guard += 1
	assert_eq(g.current_step(), Mtg.Step.DRAW)
	assert_eq(g.active_player, 1)


func _room(seat := 1) -> Dictionary:
	_revision += 1
	return {"id": "r1", "name": "Draw", "seat": seat,
		"names": ["Azure Fox", "Amber Owl"], "revision": _revision,
		"ready": [true, true], "connected": [true, true], "game": referee.view(seat),
		"deck_names": referee.deck_names.duplicate(), "deck": {}}


func _projection(seat := 1) -> SgDuelProjection:
	assert_true(SgViewProtocol.game(referee.view(seat)), "the view passes the wire check")
	var projection := SgDuelProjection.new()
	projection.ingest(_room(seat))
	return projection


func test_both_views_name_the_waiting_draws() -> void:
	_to_guest_draw_step()
	assert_eq(g.players[1].potential_draws, 1)
	for seat in 2:
		var view := referee.view(seat)
		assert_true(SgViewProtocol.game(view), "seat %d's view is valid" % seat)
		assert_eq(int(view.presentation.players[1].potential_draws), 1, "public, at both seats")
		assert_eq(int(view.presentation.players[0].potential_draws), 0)


func test_the_wire_checks_the_count() -> void:
	_to_guest_draw_step()
	var view := referee.view(1)
	for bad: Variant in [-1, "one", 1.5, SgProtocol.MAX_CARDS + 1]:
		var broken: Dictionary = view.duplicate(true)
		broken.presentation.players[1].potential_draws = bad
		assert_false(SgViewProtocol.game(broken), "refused: %s" % str(bad))
	var missing: Dictionary = view.duplicate(true)
	missing.presentation.players[1].erase("potential_draws")
	assert_false(SgViewProtocol.game(missing), "and its absence")


func test_the_draw_command_is_a_known_op_with_no_fields() -> void:
	var message := {"v": SgProtocol.VERSION, "type": "command", "seq": 1, "room": "r1",
		"revision": 1, "action": {"op": "draw"}}
	assert_true(SgProtocol.valid(message), "a draw command crosses the wire")
	var padded: Dictionary = message.duplicate(true)
	padded.action["card"] = "c1"
	assert_false(SgProtocol.valid(padded), "and carries nothing: the seat is the connection's")
	assert_eq(SgProtocol.FIELDS["draw"], [])


func test_the_guest_takes_its_own_draw() -> void:
	_to_guest_draw_step()
	var hand := g.players[1].hand.size()
	assert_eq(referee.act(0, {"op": "draw"}), "Wait for your decision.", "not the host seat's")
	assert_ok(referee.act(1, {"op": "draw"}))
	assert_eq(g.players[1].hand.size(), hand + 1, "drawn")
	assert_eq(g.players[1].potential_draws, 0)
	assert_eq(g.priority_player, 1, "the guest keeps priority")
	assert_refused(referee.act(1, {"op": "draw"}), "no card to draw")


func test_passing_draws_it_before_the_step_ends() -> void:
	_to_guest_draw_step()
	var hand := g.players[1].hand.size()
	assert_ok(referee.act(1, {"op": "pass"}))
	assert_ok(referee.act(0, {"op": "pass"}))
	assert_eq(g.players[1].hand.size(), hand + 1)
	assert_eq(g.current_step(), Mtg.Step.DRAW)
	assert_eq(g.priority_player, 1)


func test_the_guests_screen_shows_and_sends_it() -> void:
	_to_guest_draw_step()
	var projection := _projection(1)
	assert_eq(projection.players[0].potential_draws, 1, "the guest's own, at its local seat 0")
	assert_eq(projection.players[1].potential_draws, 0)
	assert_eq(projection.potential_draw_refusal(0), "", "the guest may take it")
	var sent: Array = []
	projection.action_requested.connect(func(action: Dictionary) -> void: sent.append(action))
	assert_ok(projection.draw_potential(0))
	assert_eq(sent, [{"op": "draw"}], "a message, not a draw on the copy")
	assert_eq(projection.players[0].potential_draws, 1, "the copy changes only with a new view")
	assert_refused(projection.potential_draw_refusal(0), "Waiting for the host")
	var host_side := _projection(0)
	assert_eq(host_side.players[1].potential_draws, 1, "the other seat sees the count")
	assert_refused(host_side.potential_draw_refusal(1), "not yours")
	var host_sent: Array = []
	host_side.action_requested.connect(func(action: Dictionary) -> void: host_sent.append(action))
	assert_refused(host_side.draw_potential(1), "not yours")
	assert_eq(host_sent, [], "nothing sent for the other seat's draw")


func test_island_sanctuary_asks_the_guest() -> void:
	put_battlefield(1, "Island Sanctuary")
	_to_guest_draw_step()
	assert_ok(referee.act(1, {"op": "draw"}))
	assert_not_null(g.awaiting_choice, "the Sanctuary's question, held")
	if g.awaiting_choice == null: return
	var theirs := referee.view(1)
	assert_true(SgViewProtocol.game(theirs))
	assert_eq(String(theirs.mode), "choice")
	assert_eq(int(theirs.actor), 1)
	assert_string_contains(String(theirs.choice.get("prompt", "")), SANCTUARY_ASKS)
	var mine := referee.view(0)
	assert_true(SgViewProtocol.game(mine))
	assert_eq(mine.choice, {}, "the host seat sees only the wait")
	var options: Array = theirs.choice.get("options", [])
	var yes := options.find("Yes")
	assert_ne(yes, -1, "a Yes line: %s" % str(options))
	assert_ok(referee.act(1, {"op": "choice", "picks": [maxi(0, yes)]}))
	assert_null(g.awaiting_choice)
	assert_eq(g.players[1].potential_draws, 0, "declined: it disappears")


func test_a_computer_seat_at_the_table_draws_at_once() -> void:
	g.set_agent(1, AiPlayer.new(1, AiProfile.wizard()))
	var hand := g.players[1].hand.size()
	_to_guest_draw_step()
	assert_eq(g.players[1].potential_draws, 0, "a bot never waits")
	assert_eq(g.players[1].hand.size(), hand + 1)
