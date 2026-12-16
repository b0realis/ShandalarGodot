extends GameTest
## THE COMPUTER ANSWERS A PERSON'S OWN TURN AT A THIRD OF ITS PACE AT A LAN
## TABLE TOO (smoothness campaign 2026-12-16, slan-4). A local table waits
## the pace times DuelScreen.DWELL_QUIET for the computer's answer while
## the person's turn is on and the whole pace on the computer's own turn;
## the host waited the whole pace before every pass (3.2 s a quiet turn of
## the person's at the default pace, 1.05 s locally). Timing only.

class PassingBot extends AiPlayer:
	var acted := 0

	func _init(seat := 1) -> void:
		super(seat, AiProfile.wizard())

	func act(game: MtgGame) -> String:
		acted += 1
		return game.pass_priority(pid)


const PACE := 350
const QUIET := 117   # 350 ms x 1/3, rounded

var referee: SgPracticeMatch
var server: SgLocalServer
var pilot: PassingBot


func before_each() -> void:
	super.before_each()
	referee = SgPracticeMatch.new(42)
	referee.game = g


## The person's session 1 in seat 0, the bot's session 2 in seat 1 (with
## [param both_bots], a bot in seat 0 too).
func _host_table(both_bots := false, pace := PACE) -> void:
	server = SgLocalServer.new()
	add_child_autofree(server)
	server.set_process(false)
	var options := SgBotPlayer.defaults()
	options.pace_ms = pace
	server._sessions[1] = {"peer": 7, "room": "r1", "seq": 0, "acks": {}, "nickname": "Fox",
		"disconnected_at": 0, "token_hash": "x"}
	if both_bots:
		server._sessions[1].peer = 0
		server._sessions[1].bot = options.duplicate()
		referee.bots[0] = PassingBot.new(0)
		referee.bot_options[0] = options.duplicate()
	server._sessions[2] = {"peer": 0, "room": "r1", "seq": 0, "acks": {}, "nickname": "Wizard bot",
		"disconnected_at": 0, "token_hash": "", "bot": options.duplicate()}
	pilot = PassingBot.new()
	referee.bots[1] = pilot
	referee.bot_options[1] = options.duplicate()
	var room := {"id": "r1", "name": "Computer duel", "seats": [1, 2], "ready": [true, true],
		"revision": 1, "match": referee, "decks": [{}, {}], "fixed": {}, "rules": SgTableRules.normalize({})}
	if both_bots: room.t_pair = 0
	server._rooms["r1"] = room


## One poll of the host's computer seats, its decision landed. At a host
## whose computer thinks on a thread of its own (SgLocalServer.bot_threads,
## 2026-12-16) a step lands at a later poll; settled here at once, the step,
## its timing (counted from [param now], the poll that started it) and its
## publish are what one synchronous poll made.
func _poll(now: int) -> void:
	server._poll_bots(now)
	server.settle_bots()


## The person passes (or declares nothing) until the bot is to act.
func _person_answers() -> void:
	var guard := 0
	while int(referee.decision_state().actor) == 0 and guard < 20:
		match String(referee.view(0).mode):
			"attack": assert_ok(referee.act(0, {"op": "attack", "cards": []}))
			"block": assert_ok(referee.act(0, {"op": "block", "pairs": []}))
			_: assert_ok(referee.act(0, {"op": "pass"}))
		guard += 1


func test_on_the_persons_turn_the_bot_answers_at_a_third_of_its_pace() -> void:
	var share: Variant = (load("res://game/sgmanalink/local_server.gd") as Script).get_script_constant_map().get("BOT_QUIET_DWELL")
	assert_true(share is float and is_equal_approx(share, DuelScreen.DWELL_QUIET), "the local table's own share")
	advance_to_step(Mtg.Step.MAIN1)
	_host_table()
	assert_ok(g.pass_priority(0))
	assert_eq(g.active_player, 0, "control: the person's turn")
	assert_eq(int(referee.decision_state().actor), 1, "control: the bot is to act")
	_poll(10000)
	assert_eq(pilot.acted, 1)
	assert_eq(int(server._bot_due["r1"]), 10000 + QUIET, "the next answer a third of the pace on")
	assert_eq(int(server._bot_paced["r1"]), 10000 + QUIET, "and the hurried pause's floor with it")
	_person_answers()
	assert_eq(int(referee.decision_state().actor), 1, "control: the bot is to act again")
	_poll(10000 + QUIET - 1)
	assert_eq(pilot.acted, 1, "not before")
	_poll(10000 + QUIET)
	assert_eq(pilot.acted, 2, "then it answers")
	await get_tree().process_frame   # the host's deferred publish


func test_on_the_bots_own_turn_it_keeps_its_whole_pace() -> void:
	advance_to_next_turn()
	_host_table()
	assert_eq(g.active_player, 1, "control: the bot's turn")
	assert_eq(int(referee.decision_state().actor), 1)
	_poll(10000)
	assert_eq(pilot.acted, 1)
	assert_eq(int(server._bot_due["r1"]), 10000 + PACE)
	await get_tree().process_frame


func test_a_table_of_two_bots_keeps_its_whole_pace() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	_host_table(true)
	_poll(10000)
	assert_eq(int(server._bot_due["r1"]), 10000 + PACE, "a computer's turn at a table of two bots")
	await get_tree().process_frame


func test_quick_pace_and_the_tests_zero_pace() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	_host_table(false, 100)
	assert_ok(g.pass_priority(0))
	_poll(10000)
	assert_eq(int(server._bot_due["r1"]), 10033, "Quick: 100 ms x 1/3")
	server.bot_pace_override = 0
	_person_answers()
	_poll(10033)
	assert_eq(int(server._bot_due["r1"]), 10033, "zero stays zero")
	await get_tree().process_frame
