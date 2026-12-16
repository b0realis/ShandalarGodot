extends GutTest
## THE PROGRAM SEAT AT A LAN TABLE THAT ENDS OR GIVES UP (robustness
## campaign 2026-12-16, ylan; DeckLab/referee.gd).
##
## rlan-2: the person concedes, quits or closes the game while the program
## thinks. The program's answer met a finished duel and was refused ("Wait
## for your decision."); the referee asked the same decision again, twenty
## times, and the result read `refusals` although the program had won. An
## answer refused at a finished table now ends the duel `concluded`, with
## its winner, uncounted.
##
## rlan-3: a host's last word (another build at the hello, the host closing
## its tables while an answer is on the wire) was heard only after the whole
## `--wait` (300 s). A client that has stopped for good ends the wait at
## once, with the host's words. And `--table NAME` names a host of another
## version it saw, instead of a bare "no open table".
##
## The tables are held in this process with the lobby client's face (as
## tests/tools/test_campaign_fix_net_referee.gd's FlakyTable).

const Pilot := preload("res://tests/support/sg_network_pilot.gd")
const REFEREE := "res://DeckLab/referee.gd"

var _lines: Array = []
var _pilots: Dictionary = {}
## The decision number from which the program thinks [member think_ms]
## before it answers (an agent: the table goes on meanwhile).
var think_from := 1000000
var think_ms := 0
## Answer a concession instead of the pilot's move once the duel has ended
## under the program.
var concede_late := false


func before_each() -> void:
	_lines.clear()
	_pilots.clear()
	think_from = 1000000
	think_ms = 0
	concede_late = false


func _referee():
	var ref = autofree(load(REFEREE).new())
	ref.writer = func(line: String) -> void: _lines.append(JSON.parse_string(line))
	ref.reader = func() -> Variant: return _answer(ref)
	return ref


## Called on the referee's pump thread.
func _answer(ref) -> Variant:
	if ref.last_decision.is_empty():
		return null
	var n := int(ref.last_decision.n)
	if n >= think_from and think_ms > 0:
		OS.delay_msec(think_ms)
	var seat := int(ref.last_decision.seat)
	if not _pilots.has(seat):
		_pilots[seat] = Pilot.new()
	if concede_late and n >= think_from:
		return JSON.stringify({"op": "concede"})
	return JSON.stringify(_pilots[seat].choose(ref.last_decision.view, seat))


func _of(type: String) -> Array:
	var found: Array = []
	for line in _lines:
		if line is Dictionary and line.get("type", "") == type:
			found.append(line)
	return found


## Seat 0 a wizard, the referee joins as seat 1. With [member end_at], the
## wizard's seat concedes while the referee awaits the program's answer to
## that decision (the person conceding, or their game's parting `abandon`).
## With [member close_at], the host closes on that game command: its last
## word, the connection gone for good, the command never answered.
class Table:
	extends RefCounted
	signal refused(reason: String)
	var online := false
	var status := "Connecting"
	var command_error := ""
	var state := {"rooms": [], "room": {}}
	var host_deck: Dictionary
	var referee: Object
	var end_at := -1
	var ended := false
	var close_at := -1
	var game_commands := 0
	var m: SgPracticeMatch
	var _busy := 0
	var _polls := 0
	var _own: Dictionary
	var _stopped := false

	func connecting() -> bool:
		return not online and not _stopped

	func poll() -> void:
		_polls += 1
		if _polls >= 2 and status == "Connecting":
			online = true
			status = "Online"
			state.rooms = [{"id": "t1", "name": "Wizard's table", "host": "Host", "open": true,
				"decks": "own", "deck": ""}]
		if _stopped:
			return
		if end_at > 0 and m != null and not m.game.game_over and int(referee.decisions) >= end_at \
				and bool(referee._awaiting):
			m.act(0, {"op": "concede"})
			ended = true
			_refresh()
		if _busy > 0:
			_busy -= 1
		_advance()

	func busy() -> bool:
		return _busy > 0

	func command(action: Dictionary) -> bool:
		if not online:
			command_error = SgLocalClient.NOT_CONNECTED
			return false
		command_error = ""
		match String(action.op):
			"join":
				_busy = 1
				state.room = {"id": "t1", "name": "Wizard's table", "seat": 1, "names": ["Host", "Pilot"],
					"revision": 1, "ready": [false, false], "connected": [true, true], "game": {},
					"deck_names": ["Host deck", ""], "deck": "", "decks": "own", "fixed_deck": ""}
				return true
			"deck":
				_busy = 1
				_own = {"name": action.name, "cards": action.cards, "sideboard": action.sideboard}
				state.room.deck_names[1] = action.name
				return true
			"ready":
				_busy = 1
				m = SgPracticeMatch.new(5, [host_deck, _own], ["Host", "Pilot"])
				assert(m.set_bot(0, {"level": 3, "unfair": false, "pace_ms": 50}))
				_refresh()
				return true
			"leave":
				_busy = 1
				state.room = {}
				return true
		game_commands += 1
		_busy = 1
		if game_commands == close_at:
			online = false
			_stopped = true
			status = SgLocalServer.HOST_CLOSED
			return true
		var refusal := m.act(1, action)
		if refusal != "":
			refused.emit(refusal)
		else:
			_refresh()
		return true

	func _refresh() -> void:
		if state.room.is_empty() or m == null:
			return
		state.room.revision = int(state.room.revision) + 1
		state.room.game = m.view(1)

	func _advance() -> void:
		if m == null or state.room.is_empty():
			return
		var steps := 0
		while steps < 400:
			var decision := m.decision_state()
			if decision.mode == "finished" or int(decision.actor) != 0:
				return
			SgBotPlayer.step(m, m.bots[0])
			_refresh()
			steps += 1


func _table(ref) -> Table:
	var table := Table.new()
	table.host_deck = ref._load_deck("white_knights.deck", "--deck-a").deck
	table.referee = ref
	return table


func _play(ref, table: Object, wait := 60) -> Dictionary:
	var deck: Dictionary = ref._load_deck("big_green.deck", "--deck").deck
	return ref._referee_table(table, deck, {"wait": wait, "turns": 200}, null)


# ------------------------------------------- rlan-2: the duel ends --

func test_a_duel_that_ends_while_the_program_decides_concludes_with_its_winner() -> void:
	var ref = _referee()
	var table := _table(ref)
	table.end_at = 4
	think_from = 4
	think_ms = 250
	var outcome := _play(ref, table)
	assert_true(table.ended, "control: the other seat conceded while the program decided")
	assert_false(outcome.has("error"), str(outcome))
	assert_eq(String(outcome.get("reason", "")), "concluded", "the referee sees the end")
	assert_eq(int(outcome.get("winner", -1)), 1, "the program's seat won")
	assert_eq(ref.refusals, 0, "an answer that met a finished duel is not the program's refusal")
	assert_eq(_of("refused").size(), 0, "nor is it reported as one")
	assert_eq(ref.decisions, 4, "the decision is not asked again over a finished duel")


func test_a_late_concession_at_a_finished_duel_is_not_the_program_s() -> void:
	var ref = _referee()
	var table := _table(ref)
	table.end_at = 3
	think_from = 3
	think_ms = 250
	concede_late = true
	var outcome := _play(ref, table)
	assert_true(table.ended, "control: the other seat conceded first")
	assert_eq(String(outcome.get("reason", "")), "concluded", "not `conceded`: the duel was over")
	assert_eq(int(outcome.get("winner", -1)), 1)
	assert_eq(ref.refusals, 0)


# --------------------------------------- rlan-3: a host's last word --

func test_a_mismatched_build_is_told_when_the_host_says_so() -> void:
	var server := SgLocalServer.new()
	add_child_autofree(server)
	assert_eq(server.start_local(0), OK)
	var client := SgLocalClient.new()
	add_child_autofree(client)
	client.set_process(false)
	server.set_process(false)
	assert_eq(client.connect_local(server.port, server.access_code, "Agent"), OK)
	# Another build (connect_local stamps this one: set after it, before the hello).
	client.build_fingerprint = "0".repeat(64)
	client.build_stamp = {"game": "0.70.20", "rules": SgCompatibility.RULES_REVISION, "packs": SgCompatibility.enabled_packs()}
	var ref = _referee()
	var deck: Dictionary = ref._load_deck("big_green.deck", "--deck").deck
	var started := Time.get_ticks_msec()
	var outcome: Dictionary = ref._referee_table(client, deck, {"wait": 5, "turns": 200}, null, {},
		func() -> void: server.poll())
	var took := Time.get_ticks_msec() - started
	client.forget()
	server.stop()
	assert_true(took < 2500, "told when the host refused, not after the whole --wait (%d ms)" % took)
	var error := String(outcome.get("error", ""))
	assert_true(error.begins_with("the table could not be reached — "), error)
	assert_string_contains(error, "0.70.20")
	assert_string_contains(error, "Both players need the same version.")
	assert_false(error.contains("waited"), "nothing was waited out: " + error)


func test_the_host_closing_with_an_answer_in_flight_ends_the_duel_at_once() -> void:
	var ref = _referee()
	var table := _table(ref)
	table.close_at = 3
	var started := Time.get_ticks_msec()
	var outcome := _play(ref, table, 5)
	var took := Time.get_ticks_msec() - started
	assert_eq(table.game_commands, 3, "control: the host closed under the third answer")
	assert_false(outcome.has("error"), str(outcome))
	assert_eq(String(outcome.get("reason", "")), "offline")
	assert_eq(ref.refusals, 0, "the host's going is not the program's refusal")
	assert_true(took < 2500, "the host's last word ends the duel at once, not after the whole --wait (%d ms)" % took)


func test_a_client_that_still_retries_is_waited_for() -> void:
	# The control: a stand-in that never comes online but keeps trying is
	# waited the whole --wait, as before.
	var ref = _referee()
	var table := Table.new()
	table.status = "Never"
	var started := Time.get_ticks_msec()
	var outcome := _play(ref, table, 1)
	assert_true(Time.get_ticks_msec() - started >= 1000, "the whole second was waited")
	assert_eq(String(outcome.get("error", "")), "the table could not be reached — waited 1 s (Never)")


## SgLanDiscovery's face without the LAN: this version's adverts in
## `hosts`, another version's listings in `others` (cleared by `stop()`, as
## the real discovery clears them).
class Discovery:
	extends RefCounted
	var hosts: Dictionary = {}
	var others: Dictionary = {}
	var adverts: Dictionary = {}
	var listings: Dictionary = {}
	var pumps := 0

	func scan() -> Error:
		return OK

	func pump() -> void:
		pumps += 1
		if pumps >= 1:
			for key in adverts:
				hosts[key] = {"host": adverts[key], "seen": Time.get_ticks_msec()}
			for key in listings:
				others[key] = {"host": listings[key], "seen": Time.get_ticks_msec()}

	func stop() -> void:
		hosts.clear()
		others.clear()


func test_a_table_by_name_names_a_host_of_another_version() -> void:
	var ref = _referee()
	var lan := Discovery.new()
	lan.adverts = {"192.168.1.9:17897": {"address": "192.168.1.9", "port": 17897, "name": "Wizard",
		"access": "open", "invitation": "sglan1:Wizard",
		"tables": [{"name": "Garage", "decks": "own", "deck": "", "open": true}]}}
	lan.listings = {"192.168.1.7:17897": {"address": "192.168.1.7", "port": 17897, "name": "Rowan",
		"protocol": SgProtocol.VERSION - 2, "game": "0.70.20"}}
	var found: Dictionary = ref._find_table("Kitchen", 0, lan)
	var error := String(found.get("error", ""))
	assert_true(error.begins_with("no open table called 'Kitchen' on the LAN — waited 0 s, saw: Garage"), error)
	assert_string_contains(error, "Rowan (Shandalar 0.70.20, SGManalink protocol %d)" % (SgProtocol.VERSION - 2))
	assert_string_contains(error, "another version")
	assert_eq(Array(found.get("others", [])).size(), 1, "the detail lists it too")
	# No other version seen: the words stay as they were.
	var alone := Discovery.new()
	var nothing: Dictionary = ref._find_table("Kitchen", 0, alone)
	assert_eq(String(nothing.error), "no open table called 'Kitchen' on the LAN — waited 0 s")
	assert_false(nothing.has("others"))
