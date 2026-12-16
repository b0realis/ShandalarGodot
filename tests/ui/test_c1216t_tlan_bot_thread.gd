extends GameTest
## THE LAN HOST'S COMPUTER SEAT THINKS ON A THREAD OF ITS OWN (the owner,
## 2026-12-16, on the smoothness campaign's open item slan-5: "implement
## it"). A computer seat's decision ran inside the host's poll, on the
## drawing thread: the host's window and every table it referees stood
## still for it. Now (SgLocalServer.bot_threads) the poll starts it on a
## thread of its own and goes on; while it runs, the table's seats are
## served the views taken as it started, their commands are held and run
## once it has landed, a disconnected seat expires after it, and stop()
## waits for it. Each decision here takes [constant THINK_MS].

const THINK_MS := 200
const PACE := 350
const QUIET := 117   # 350 ms x 1/3, rounded: the person's turn (slan-4)
const RESUME := "7a17a17a7a17a17a7a17a17a7a17a17a7a17a17a7a17a17a7a17a17a7a17a17a"

## A computer seat whose every decision takes [member think_ms], then
## passes; it notes the thread it decided on.
class SlowBot extends AiPlayer:
	var think_ms := THINK_MS
	var acted := 0
	var threads: Array = []
	var finished := false
	var started_at := 0
	var ended_at := 0
	## Run on the decision's thread before the pass, when set.
	var during := Callable()

	func _init(seat := 1) -> void:
		super(seat, AiProfile.wizard())

	func choose_mulligan(_game: MtgGame, _pid: int) -> bool:
		return false

	func act(game: MtgGame) -> String:
		started_at = Time.get_ticks_msec()
		threads.append(OS.get_thread_caller_id())
		OS.delay_msec(think_ms)
		if during.is_valid():
			during.call()
		acted += 1
		ended_at = Time.get_ticks_msec()
		finished = true
		return game.pass_priority(pid)


## A referee that counts the views built from its game, and those built
## off the main thread.
class CountingMatch extends SgPracticeMatch:
	var built := 0
	var off_main := 0

	func view(pid: int) -> Dictionary:
		built += 1
		if not ThinkGate.on_main():
			off_main += 1
		return super(pid)


var referee: CountingMatch
var server: SgLocalServer
var bot: SlowBot


func before_each() -> void:
	super.before_each()
	referee = CountingMatch.new(42)
	referee.game = g


## A running table at a host with threads: the person's session 1 in seat 0
## at connection 7 (a socket that writes nowhere), holding [constant
## RESUME]; the slow computer's session 2 in seat 1, to act on the person's
## turn.
func _host_table() -> Dictionary:
	server = SgLocalServer.new()
	add_child_autofree(server)
	server.set_process(false)
	server.bot_threads = true
	server.bot_thread_limit = 2
	server._peers[7] = {"socket": WebSocketPeer.new(), "session": 1, "address": "127.0.0.1"}
	server._sessions[1] = {"peer": 7, "room": "r1", "seq": 0, "acks": {}, "nickname": "Fox",
		"disconnected_at": 0, "token_hash": RESUME.sha256_text()}
	server._tokens[RESUME.sha256_text()] = 1
	server._sessions[2] = {"peer": 0, "room": "r1", "seq": 0, "acks": {}, "nickname": "Wizard bot",
		"disconnected_at": 0, "token_hash": "", "bot": SgBotPlayer.defaults()}
	bot = SlowBot.new()
	referee.bots[1] = bot
	referee.bot_options[1] = SgBotPlayer.defaults()
	var room := {"id": "r1", "name": "Computer duel", "seats": [1, 2], "ready": [true, true],
		"revision": 1, "match": referee, "decks": [{}, {}], "fixed": {}, "rules": SgTableRules.normalize({})}
	server._rooms["r1"] = room
	server._watch_record(room)
	advance_to_step(Mtg.Step.MAIN1)
	assert_ok(g.pass_priority(0))
	assert_eq(int(referee.decision_state().actor), 1, "control: the computer is to act")
	return room


## Poll the host at [param now] until [param room_id]'s decision has
## landed; the number of polls it took (0 when none ran).
func _until_landed(now := 10000, room_id := "r1") -> int:
	var polls := 0
	var deadline := Time.get_ticks_msec() + 5000
	while server._thinking.has(room_id) and Time.get_ticks_msec() < deadline:
		OS.delay_msec(2)
		server._poll_bots(now)
		polls += 1
	assert_false(server._thinking.has(room_id), "the decision landed")
	return polls


## The person passes until the computer is to act again.
func _person_passes() -> void:
	var guard := 0
	while int(referee.decision_state().actor) == 0 and guard < 20:
		match String(referee.decision_state().mode):
			"attack": assert_ok(referee.act(0, {"op": "attack", "cards": []}))
			"block": assert_ok(referee.act(0, {"op": "block", "pairs": []}))
			_: assert_ok(referee.act(0, {"op": "pass"}))
		guard += 1
	assert_eq(int(referee.decision_state().actor), 1, "control: the computer is to act again")


func _command(seq: int, revision: int, action: Dictionary) -> Dictionary:
	return {"type": "command", "seq": seq, "room": "r1", "revision": revision, "action": action}


# ------------------------------------------------------------ the poll goes on

func test_a_slow_decision_does_not_hold_the_poll() -> void:
	var room := _host_table()
	var at := Time.get_ticks_usec()
	server._poll_bots(10000)
	var took := Time.get_ticks_usec() - at
	assert_true(server._thinking.has("r1"), "the decision runs on a thread of its own")
	assert_lt(took, 60000, "the poll is back while the computer thinks (%d us)" % took)
	assert_eq(int(room.revision), 1, "nothing has landed yet")
	assert_true(server._pending_publish.is_empty(), "nothing is published yet")
	var slowest := 0
	var polls := 0
	var deadline := Time.get_ticks_msec() + 5000
	while server._thinking.has("r1") and Time.get_ticks_msec() < deadline:
		OS.delay_msec(2)
		at = Time.get_ticks_usec()
		server._poll_bots(10000)
		slowest = maxi(slowest, Time.get_ticks_usec() - at)
		polls += 1
	assert_false(server._thinking.has("r1"), "landed")
	assert_gt(polls, 5, "on a later poll, the host polling meanwhile")
	assert_lt(slowest, 30000, "every poll meanwhile was quick (%d us)" % slowest)
	assert_eq(bot.acted, 1)
	assert_ne(int(bot.threads[0]), OS.get_main_thread_id(), "decided off the drawing thread")
	assert_eq(g.priority_player, 0, "its pass is made")
	assert_eq(int(room.revision), 2, "the revision follows")
	assert_true(server._pending_publish.has(1), "and the seat's state is published")
	assert_eq(int(server._bot_due["r1"]), 10000 + QUIET, "the wait counts from the poll that started it")
	assert_eq(int(server._bot_paced["r1"]), 10000 + QUIET)
	print("TLAN host poll with a %d ms decision on its thread: first %d us, slowest of %d later %d us" % [
		THINK_MS, took, polls, slowest])
	await get_tree().process_frame   # the host's deferred publish


func test_without_threads_the_poll_holds_for_the_decision_as_before() -> void:
	var room := _host_table()
	server.bot_threads = false
	var at := Time.get_ticks_usec()
	server._poll_bots(10000)
	var took := Time.get_ticks_usec() - at
	assert_false(server._thinking.has("r1"), "the Options switch off: here, as before")
	assert_gte(took, (THINK_MS - 20) * 1000, "the poll held for the whole decision (%d us)" % took)
	assert_eq(bot.acted, 1)
	assert_eq(int(bot.threads[0]), OS.get_main_thread_id())
	assert_eq(int(room.revision), 2)
	assert_eq(int(server._bot_due["r1"]), 10000 + QUIET)
	print("TLAN host poll with a %d ms decision on the drawing thread: %d us" % [THINK_MS, took])
	await get_tree().process_frame


# ------------------------------------------------------------ the snapshot

func test_the_seats_are_served_the_views_taken_as_it_started() -> void:
	var room := _host_table()
	var before := server._state(1)
	assert_eq(int(before.room.game.actor), 1, "control: the computer to act")
	var built := referee.built
	server._poll_bots(10000)
	var think: Dictionary = server._thinking["r1"]
	assert_eq(referee.built, built, "the snapshot is the view the last state was built from")
	server._publish()   # every table's views dropped from the cache
	var during := server._state(1)
	assert_true(is_same(during.room.game, think.views[0]), "the seat is served the snapshot")
	server._flush_publish()   # a publish while it thinks, to a socket that writes nowhere
	assert_eq(referee.built, built, "no view is built from the live game meanwhile")
	assert_false(server._view_refused(1))
	assert_false(server.room_finished(room), "not over while it thinks")
	assert_eq(server.table_summary(room), think.table, "the hall's line as it started")
	assert_false(server.hurry_reading(RESUME, 10050), "no reading pause to hurry while it thinks")
	_until_landed()
	assert_eq(referee.off_main, 0, "never a view off the main thread")
	var after := server._state(1)
	assert_eq(referee.built, built + 1, "a fresh view once it has landed")
	assert_eq(int(after.room.game.actor), 0, "the person's answer now")
	assert_eq(int(after.room.revision), 2)
	await get_tree().process_frame


# ------------------------------------------------------------ held commands

func test_a_pass_sent_during_the_think_runs_after_it_and_meets_the_revision_rule() -> void:
	var room := _host_table()
	server._poll_bots(10000)
	var session: Dictionary = server._sessions[1]
	var stale := _command(1, 1, {"op": "pass"})
	server._receive(7, stale)
	assert_eq(int(session.seq), 0, "not answered while the computer thinks")
	assert_true(session.acks.is_empty())
	assert_eq(server._thinking["r1"].held.size(), 1, "held")
	server._receive(7, stale.duplicate(true))   # the client sends it again two seconds on
	assert_eq(server._thinking["r1"].held.size(), 1, "held once")
	_until_landed()
	assert_eq(int(session.seq), 1, "answered once it landed")
	assert_eq(String(session.acks[1].ack.error), "The room changed. Please try again.",
		"the computer moved meanwhile: the revision rule says so")
	assert_false(session.has("held"))
	assert_eq(int(room.revision), 2)
	await get_tree().process_frame


func test_a_mark_and_a_concession_sent_during_the_think_are_taken_after_it() -> void:
	var room := _host_table()
	server._poll_bots(10000)
	var session: Dictionary = server._sessions[1]
	server._receive(7, _command(1, 1, {"op": "mana_mark", "card": "c999", "on": true}))
	assert_eq(int(session.seq), 0)
	_until_landed()
	assert_eq(String(session.acks[1].ack.error), "Card unavailable.",
		"the mark was judged after the computer's step, not refused as stale")
	_person_passes()
	server._poll_bots(10000 + QUIET)
	assert_true(server._thinking.has("r1"), "control: it thinks again")
	server._receive(7, _command(2, 1, {"op": "concede"}))
	assert_eq(int(session.seq), 1, "the concession waits")
	_until_landed(10000 + QUIET)
	assert_true(bool(session.acks[2].ack.ok), "then it is taken")
	assert_true(g.game_over)
	assert_eq(g.winner, 1)
	assert_true(server.room_finished(room))
	await get_tree().process_frame


func test_a_tournament_command_waits_for_every_table() -> void:
	_host_table()
	server._sessions[3] = {"peer": 9, "room": "", "seq": 0, "acks": {}, "nickname": "Owl",
		"disconnected_at": 0, "token_hash": "y"}
	server._peers[9] = {"socket": WebSocketPeer.new(), "session": 3, "address": "127.0.0.1"}
	server._poll_bots(10000)
	server._receive(9, {"type": "command", "seq": 1, "room": "", "revision": 0,
		"action": {"op": "t_pause", "event": "e"}})
	assert_eq(server._after_thinking.size(), 1, "held until no table thinks")
	assert_eq(int(server._sessions[3].seq), 0)
	_until_landed()
	assert_true(server._after_thinking.is_empty())
	assert_eq(String(server._sessions[3].acks[1].ack.error), "No tournament is hosted here.",
		"then run")
	await get_tree().process_frame


# ------------------------------------------------------------ leaving

func test_a_disconnected_seat_expires_after_the_landing() -> void:
	var room := _host_table()
	server._poll_bots(10000)
	server._sessions[1].peer = 0
	server._sessions[1].disconnected_at = Time.get_ticks_msec() - SgLocalServer.RECONNECT_GRACE_MS - 1
	server._expire_disconnected(Time.get_ticks_msec())
	assert_true(server._sessions.has(1), "kept while the computer thinks")
	assert_eq(room.seats, [1, 2])
	_until_landed()
	assert_false(g.game_over, "control: the computer only passed")
	server._expire_disconnected(Time.get_ticks_msec())
	assert_false(server._sessions.has(1), "expired once it landed")
	assert_true(g.game_over, "and its abandon conceded")
	assert_eq(g.winner, 1)
	await get_tree().process_frame


func test_an_abandon_during_the_think_is_taken_after_it() -> void:
	_host_table()
	server._poll_bots(10000)
	server._receive(7, {"type": "abandon"})
	server._receive(7, {"type": "abandon"})
	assert_true(server._sessions.has(1), "kept while the computer thinks")
	assert_eq(server._thinking["r1"].held.size(), 1, "held once")
	_until_landed()
	assert_false(server._sessions.has(1), "gone once it landed")
	assert_true(g.game_over)
	assert_eq(g.winner, 1)
	await get_tree().process_frame


func test_stop_waits_for_the_decision_and_answers_what_it_held() -> void:
	var room := _host_table()
	server._poll_bots(10000)
	server._receive(7, _command(1, 1, {"op": "concede"}))
	var at := Time.get_ticks_msec()
	server.stop()
	assert_true(bot.finished, "stop waited for the decision")
	assert_gte(Time.get_ticks_msec() - at, THINK_MS / 2)
	assert_true(server._thinking.is_empty(), "no thread is left running")
	assert_eq(int(room.revision), 3, "its step landed, and the concession after it")
	assert_true(g.game_over)
	await get_tree().process_frame


# ------------------------------------------------------------ signals

func test_a_record_failure_on_the_decisions_thread_is_told_on_the_main_thread() -> void:
	_host_table()
	var heard: Array = []
	server.record_failed.connect(func(room_id: String, message: String) -> void:
		heard.append([room_id, message, ThinkGate.on_main()]))
	bot.during = func() -> void: referee._record_failed("Past Games: cannot open a recording file.")
	server._poll_bots(10000)
	var deadline := Time.get_ticks_msec() + 5000
	while not bot.finished and Time.get_ticks_msec() < deadline:
		OS.delay_msec(2)
	assert_eq(heard, [], "not told on the decision's thread")
	_until_landed()
	assert_eq(heard, [["r1", "Past Games: cannot open a recording file.", true]], "told here, once")
	await get_tree().process_frame


# ------------------------------------------------------------ many tables

## A table of two slow computers at [param room_id] (a tournament's table:
## it outlives its people), seeded [param seed_value]; its two bots.
func _bot_table(room_id: String, seed_value: int) -> Array:
	var duel := SgPracticeMatch.new(seed_value)
	var seats: Array = []
	var pilots: Array = []
	for seat in 2:
		var sid := 20 + server._sessions.size()
		server._sessions[sid] = {"peer": 0, "room": room_id, "seq": 0, "acks": {}, "nickname": "Slow",
			"disconnected_at": 0, "token_hash": "", "bot": SgBotPlayer.defaults()}
		var pilot := SlowBot.new(seat)
		duel.bots[seat] = pilot
		duel.bot_options[seat] = SgBotPlayer.defaults()
		duel.game.set_agent(seat, pilot)
		seats.append(sid)
		pilots.append(pilot)
	server._rooms[room_id] = {"id": room_id, "name": room_id, "seats": seats, "ready": [true, true],
		"revision": 1, "match": duel, "decks": [{}, {}], "fixed": {}, "rules": SgTableRules.normalize({}),
		"t_pair": 0}
	return pilots


func _two_tables(limit: int) -> Array:
	server = SgLocalServer.new()
	add_child_autofree(server)
	server.set_process(false)
	server.bot_threads = true
	server.bot_thread_limit = limit
	server.bot_pace_override = 0
	return _bot_table("r1", 7) + _bot_table("r2", 8)


func test_two_tables_think_at_once() -> void:
	var pilots := _two_tables(2)
	var both := false
	var slowest := 0
	for i in 400:
		var at := Time.get_ticks_usec()
		server._poll_bots(10000)
		slowest = maxi(slowest, Time.get_ticks_usec() - at)
		both = both or server._thinking.size() == 2
		if both: break
		OS.delay_msec(2)
	assert_true(both, "both tables thought at once")
	server.settle_bots()
	var first: Array = []
	for pilot: SlowBot in pilots:
		if pilot.acted > 0: first.append(pilot)
	assert_gte(first.size(), 2)
	var overlap := false
	for a: SlowBot in first:
		for b: SlowBot in first:
			if a != b and a.started_at < b.ended_at and b.started_at < a.ended_at: overlap = true
	assert_true(overlap, "two decisions ran side by side")
	assert_lt(slowest, 60000, "no poll held for a decision (%d us)" % slowest)
	await get_tree().process_frame


func test_the_limit_keeps_the_other_table_waiting_its_turn() -> void:
	_two_tables(1)
	var most := 0
	var seen := {}
	for i in 600:
		server._poll_bots(10000)
		most = maxi(most, server._thinking.size())
		for room_id: String in server._thinking: seen[room_id] = true
		if seen.size() == 2: break
		OS.delay_msec(2)
	assert_eq(most, 1, "one decision at a time")
	assert_eq(seen.size(), 2, "and the other table had its turn")
	server.settle_bots()
	await get_tree().process_frame
