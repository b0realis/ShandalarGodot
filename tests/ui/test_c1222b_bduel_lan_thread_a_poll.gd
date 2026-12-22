extends GameTest
## ONE DECISION'S THREAD IS STARTED PER POLL (campaign 2026-12-22, bduel-3).
##
## Godot's GDScript VM writes an operator's own function into the shared
## bytecode the first time an instruction with operands of unknown type
## runs, and a second thread running the same never-run instruction in
## between calls a null pointer (the Deck Lab's crash of this campaign,
## tests/tools/test_c1222b_bduel_lab_first_game.gd). Threads that start
## together run the same first lines side by side — the leader slowed by
## every first run, the others at its heels. A LAN host started a thread for
## every computer table that was due in the same poll: the tables of a
## tournament's round. It now starts one a poll; the next table's starts at
## the next poll, with the first well on its way. Timing only: the tables
## still think side by side, and the duels are the ones they were.

const BotThread := preload("res://tests/ui/test_c1216t_tlan_bot_thread.gd")

var server: SgLocalServer


## A table of two slow computers at [param room_id]; its two bots.
func _bot_table(room_id: String, seed_value: int) -> Array:
	var duel := SgPracticeMatch.new(seed_value)
	var seats: Array = []
	var pilots: Array = []
	for seat in 2:
		var sid := 20 + server._sessions.size()
		server._sessions[sid] = {"peer": 0, "room": room_id, "seq": 0, "acks": {}, "nickname": "Slow",
			"disconnected_at": 0, "token_hash": "", "bot": SgBotPlayer.defaults()}
		var pilot := BotThread.SlowBot.new(seat)
		duel.bots[seat] = pilot
		duel.bot_options[seat] = SgBotPlayer.defaults()
		duel.game.set_agent(seat, pilot)
		seats.append(sid)
		pilots.append(pilot)
	server._rooms[room_id] = {"id": room_id, "name": room_id, "seats": seats, "ready": [true, true],
		"revision": 1, "match": duel, "decks": [{}, {}], "fixed": {}, "rules": SgTableRules.normalize({}),
		"t_pair": 0}
	return pilots


func test_three_tables_due_together_start_their_threads_a_poll_apart() -> void:
	server = SgLocalServer.new()
	add_child_autofree(server)
	server.set_process(false)
	server.bot_threads = true
	server.bot_thread_limit = 8
	server.bot_pace_override = 0
	var pilots := _bot_table("r1", 7) + _bot_table("r2", 8) + _bot_table("r3", 9)
	var known := {}
	var most_started := 0
	var most_at_once := 0
	var thought := {}
	for i in 600:
		server._poll_bots(10000)
		var started := 0
		for room_id: String in server._thinking:
			var thread: Thread = server._thinking[room_id].thread
			if not known.has(thread.get_instance_id()):
				known[thread.get_instance_id()] = true
				started += 1
				thought[room_id] = true
		most_started = maxi(most_started, started)
		most_at_once = maxi(most_at_once, server._thinking.size())
		if thought.size() == 3 and most_at_once == 3:
			break
		OS.delay_msec(2)
	assert_eq(most_started, 1, "never two decisions' threads started in one poll")
	assert_eq(thought.size(), 3, "every table had its turn")
	assert_eq(most_at_once, 3, "and they still thought side by side")
	server.settle_bots()
	var acted := 0
	for pilot: BotThread.SlowBot in pilots:
		acted += pilot.acted
	assert_gte(acted, 3, "control: each table's computer decided")
	await get_tree().process_frame
