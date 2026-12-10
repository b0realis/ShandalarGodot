extends GameTest
## A MANA MARK NEVER MAKES THE OTHER SEAT'S MOVE STALE (campaign 2026-12-01,
## lan L1), and TWO BUILDS OF ONE RELEASE SAY SO (lan L2).
##
## L1: protocol 33's `mana_mark` op is taken from either seat at any
## moment and bumped the room's revision, so the seat that was not
## deciding moved the room on under the deciding seat: its Attack or Pass,
## built on the view before, came back "The room changed. Please try
## again." — now and then by an honest race, every time from a modified
## client sending marks that change nothing. A command a mark alone made
## stale is now taken; any other change still refuses it. A taken mark
## still moves the room on (the client stays locked until a view of a
## later revision comes), and the wire is protocol 33 as published.
##
## L2: 0.70.18 was published at protocol 32 and re-published at 33 with
## the same number; the two refused each other with "Both players need the
## same version" though both run it.
##
## No sockets: two sessions planted on a server that never listens.

var server: SgLocalServer
var duel: SgPracticeMatch
var room: Dictionary
var actor := -1
var idle := -1

const STALE := "The room changed. Please try again."


func before_each() -> void:
	super()
	server = SgLocalServer.new()
	add_child_autofree(server)
	for sid in [1, 2]:
		server._sessions[sid] = {"peer": 900 + sid, "room": "", "seq": 0, "acks": {},
			"nickname": "", "disconnected_at": 0, "token_hash": "h%d" % sid,
			"address": "127.0.0.1", "last_command": 0}
	assert_eq(server._command(1, {"op": "host", "name": "Marks", "decks": "own", "deck": {}}, 0), "")
	var room_id := String(server._sessions[1].room)
	assert_eq(server._command(2, {"op": "join", "room": room_id}, 0), "")
	room = server._rooms[room_id]
	assert_eq(server._command(1, {"op": "ready", "value": true}, _rev()), "")
	assert_eq(server._command(2, {"op": "ready", "value": true}, _rev()), "")
	duel = room.match
	assert_not_null(duel)
	for i in 4:
		var deciding := int(duel.decision_state().actor)
		if deciding < 0 or not duel.game.mulligan_open: break
		assert_eq(server._command(deciding + 1, {"op": "keep"}, _rev()), "")
	assert_false(duel.game.mulligan_open)
	g = duel.game
	actor = int(duel.decision_state().actor)
	idle = 1 - actor


func after_each() -> void:
	g = null


func _rev() -> int:
	return int(room.revision)


## The sid of seat [param seat] (host 1 = seat 0, guest 2 = seat 1).
func _sid(seat: int) -> int:
	return int(room.seats[seat])


func _hand_handle(seat: int) -> String:
	return duel._handle(seat, g.players[seat].hand[0])


func test_the_wire_is_still_protocol_33() -> void:
	# Protocol 34 (issue #24) moved the version on; the op is unchanged.
	assert_gte(SgProtocol.VERSION, 34, "34 since the mana chosen by hand at a LAN table")
	var mark := {"op": "mana_mark", "card": "c1", "on": false}
	assert_true(SgProtocol.valid({"v": SgProtocol.VERSION, "type": "command", "seq": 5, "room": "r1",
		"revision": 0, "action": mark}), "the op is the one the published release sends")


func test_a_mark_that_changes_nothing_does_not_refuse_the_deciding_seat() -> void:
	# The hunt's probe: a modified client's "off" on a card of its own hand
	# that wears no mark, again and again, on any revision.
	var hostile := {"op": "mana_mark", "card": _hand_handle(idle), "on": false}
	var refused := 0
	for i in 20:
		var seen := _rev()   # the revision the deciding seat's client last received
		assert_eq(server._command(_sid(idle), hostile, 0), "", "taken, as before, even on a stale revision")
		assert_eq(_rev(), seen + 1, "and still moves the room on: the marking client waits for a later view")
		# The deciding seat's command, built on the view before the mark,
		# refused on its own merits (no such card): any answer but the
		# stale sentence shows the gate let it through to the referee.
		if server._command(_sid(actor), {"op": "play", "card": "zz"}, seen) == STALE:
			refused += 1
	var last := _rev()
	assert_eq(server._command(_sid(idle), hostile, 0), "")
	if server._command(_sid(actor), {"op": "pass"}, last) == STALE:
		refused += 1
	assert_eq(refused, 0, "no move of the deciding seat was stale for the marks")
	assert_ne(int(duel.decision_state().actor), actor, "the pass was taken: the other seat decides now")
	assert_eq(duel.mana_marks, [{}, {}], "nothing was ever marked")


func test_real_marks_by_the_idle_seat_do_not_refuse_the_deciding_seat() -> void:
	var vault := put_battlefield(idle, "Mana Vault")
	server._publish()
	var handle: String = duel._handle(idle, vault)
	var seen := _rev()
	assert_eq(server._command(_sid(idle), {"op": "mana_mark", "card": handle, "on": true}, seen), "")
	assert_eq(server._command(_sid(idle), {"op": "mana_mark", "card": handle, "on": false}, _rev()), "")
	assert_eq(server._command(_sid(idle), {"op": "mana_mark", "card": handle, "on": true}, 0), "")
	assert_eq(_rev(), seen + 3)
	assert_eq(duel.mana_marks[idle].size(), 1, "the idle seat's mark is kept")
	assert_eq(server._command(_sid(actor), {"op": "pass"}, seen), "", "built before three marks, taken")
	assert_eq(duel.mana_marks[idle].size(), 1)


func test_the_deciding_seats_own_mark_does_not_refuse_its_next_move() -> void:
	var vault := put_battlefield(actor, "Mana Vault")
	server._publish()
	var seen := _rev()
	assert_eq(server._command(_sid(actor), {"op": "mana_mark", "card": duel._handle(actor, vault), "on": true}, seen), "")
	assert_eq(server._command(_sid(actor), {"op": "pass"}, seen), "",
		"its pass, sent before its own mark's view came back")


func test_any_other_change_still_makes_a_command_stale() -> void:
	var seen := _rev()
	assert_eq(server._command(_sid(idle), {"op": "mana_mark", "card": _hand_handle(idle), "on": false}, seen), "")
	# The deciding seat moves: a real change.
	assert_eq(server._command(_sid(actor), {"op": "pass"}, seen), "")
	var after_move := _rev()
	assert_gt(after_move, seen + 1)
	# Built before that move, either seat's command is stale again.
	assert_eq(server._command(_sid(idle), {"op": "pass"}, seen), STALE)
	assert_eq(server._command(_sid(idle), {"op": "pass"}, seen + 1), STALE, "a view after the mark but before the move")
	# A mark after the move covers only revisions from the move on.
	assert_eq(server._command(_sid(actor), {"op": "mana_mark", "card": _hand_handle(actor), "on": false}, 0), "")
	assert_eq(server._command(_sid(idle), {"op": "pass"}, seen + 1), STALE)
	var deciding := int(duel.decision_state().actor)
	assert_eq(server._command(_sid(deciding), {"op": "pass"}, after_move), "", "the move's view, then a mark: taken")


func test_a_refused_mark_still_moves_nothing() -> void:
	var seen := _rev()
	assert_ne(server._command(_sid(idle), {"op": "mana_mark", "card": "nope", "on": true}, seen), "")
	assert_eq(_rev(), seen)
	# The bot-free room's other bumps are untouched: a ready table, a pass.
	assert_eq(server._command(_sid(actor), {"op": "pass"}, seen), "")
	assert_eq(_rev(), seen + 1)


# --------------------------------------------------------------- L2 --

func test_two_builds_of_one_release_are_told_to_download_it_again() -> void:
	# The host (33) refusing an early download's guest (32), the host's words.
	assert_eq(SgCompatibility.protocol_difference(32, 33, "0.70.18", "0.70.18"),
		"The host runs a newer build of Shandalar 0.70.18 (SGManalink protocol 33; yours uses protocol 32). Both players need the same build: download Shandalar 0.70.18 again.")
	# The Game Browser of a 33 build, listing an early download's host.
	assert_eq(SgCompatibility.protocol_difference(33, 32, "0.70.18", "0.70.18", "This host"),
		"This host runs an older build of Shandalar 0.70.18 (SGManalink protocol 32; yours uses protocol 33). Both players need the same build: this host should download Shandalar 0.70.18 again.")
	# Two releases still name both versions, as before.
	assert_eq(SgCompatibility.protocol_difference(32, 33, "0.49.0", "0.70.18"),
		"The host runs Shandalar 0.70.18 (SGManalink protocol 33); you run Shandalar 0.49.0 (protocol 32). Both players need the same version.")
	assert_eq(SgCompatibility.protocol_difference(33, 32, "", "0.70.18"),
		"The host runs Shandalar 0.70.18 (SGManalink protocol 32); your game uses protocol 33. Both players need the same version.")


func test_the_hosts_refusal_to_an_early_download_names_the_build() -> void:
	# LocalServer._version_refusal: the guest's hello at protocol 32 with
	# this game's own release number.
	server.access_code = "a".repeat(64)
	var stamp := SgCompatibility.stamp()
	var hello := {"v": SgProtocol.VERSION - 1, "type": "hello", "access": server.access_code, "resume": "",
		"nickname": "", "build": "0".repeat(64), "stamp": stamp}
	var why := server._version_refusal(JSON.stringify(hello).to_utf8_buffer(), SgProtocol.VERSION - 1)
	assert_eq(why, "The host runs a newer build of Shandalar %s (SGManalink protocol %d; yours uses protocol %d). Both players need the same build: download Shandalar %s again." \
		% [SgCompatibility.game_version(), SgProtocol.VERSION, SgProtocol.VERSION - 1, SgCompatibility.game_version()])
