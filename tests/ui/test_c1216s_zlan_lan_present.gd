extends GameTest
## A LAN SEAT'S OWN ACTION IS DRAWN ONCE (smoothness campaign 2026-12-16,
## slan-1 and slan-2). The lobby presents its client's state on every
## change of the client, its own command going out among them: the
## unchanged table was redrawn whole a second time while "Sending…"
## (9–22 ms a click), and every state the client had checked on arrival
## was checked again by the screen. Now the same state while the table
## stays locked moves only the lock, the Done button, the badge, the
## status line and the banner; the client's state is not checked twice;
## a room handed to the screen any other way is checked as before.

var referee: SgPracticeMatch
var revision := 1


func before_each() -> void:
	super.before_each()
	referee = SgPracticeMatch.new(42)
	referee.game = g
	revision = 1


func _room(seat := 0) -> Dictionary:
	return {"id": "r1", "name": "Present once", "seat": seat,
		"names": ["Azure Fox", "Amber Owl"], "revision": revision, "ready": [true, true],
		"connected": [true, true], "game": referee.view(seat),
		"deck_names": referee.deck_names.duplicate(), "deck": {},
		"decks": "own", "fixed_deck": "", "rules": SgTableRules.standard()}


func _lobby() -> SgLobby:
	var holder := SubViewport.new()
	holder.size = Vector2i(1280, 800)
	add_child_autofree(holder)
	var lobby := SgLobby.new()
	holder.add_child(lobby)
	return lobby


func _frames(count := 2) -> void:
	for i in count: await get_tree().process_frame


func _leave(lobby: SgLobby) -> void:
	lobby.client._pending = {}
	lobby.client.online = false
	lobby.client.forget()


## The lobby's table, at seat 0's main phase, with the client online and
## its first state shown; the seat's commands reach no socket here.
func _table(lobby: SgLobby) -> SgDuelView:
	advance_to_step(Mtg.Step.MAIN1)
	assert_eq(g.priority_player, 0, "control: the seat holds priority")
	await get_tree().process_frame
	lobby.client.online = true
	lobby.client.state = {"type": "state", "rooms": [], "room": _room()}
	lobby._refresh()
	await _frames()
	var duel: SgDuelView = lobby._duel
	assert_true(is_instance_valid(duel) and duel._built, "control: the table is shown")
	duel.action_requested.disconnect(lobby._send)
	duel._intro_seen = true
	return duel


func test_the_command_going_out_does_not_redraw_the_table() -> void:
	var lobby := _lobby()
	var duel: SgDuelView = await _table(lobby)
	var sent: Array = []
	duel.action_requested.connect(func(action: Dictionary) -> void: sent.append(action))
	var before := duel.refresh_count
	duel._on_pass()
	assert_eq(sent.size(), 1, "control: Done sent the pass")
	assert_gt(duel.refresh_count, before, "control: the click draws the locked table itself")
	assert_eq(duel._network_badge.text, "Sending…")
	# The client's command is out: the lobby presents the same state, busy.
	lobby.client._pending = {"seq": 1}
	var drawn := duel.refresh_count
	lobby._refresh()
	assert_eq(duel.refresh_count, drawn, "the unchanged table is not drawn again")
	assert_true(duel.projection.locked)
	assert_true(duel._pass_button.disabled)
	assert_eq(duel._network_badge.text, "Sending…")
	assert_string_contains(duel._network_badge.tooltip_text, "Waiting for the host to confirm your action.")
	# The host's answer: a new state, drawn whole, the table open again.
	lobby.client._pending = {}
	revision += 1
	lobby.client.state = {"type": "state", "rooms": [], "room": _room()}
	lobby._refresh()
	assert_gt(duel.refresh_count, drawn, "the host's new state is drawn")
	assert_false(duel.projection.locked)
	assert_eq(duel._network_badge.text, "Online")
	assert_false(duel._pass_button.disabled)
	_leave(lobby)


func test_the_connection_lost_while_sending_shows_on_the_same_table() -> void:
	var lobby := _lobby()
	var duel: SgDuelView = await _table(lobby)
	duel._on_pass()
	lobby.client._pending = {"seq": 1}
	lobby._refresh()
	var drawn := duel.refresh_count
	# Gone offline with the command out: the same state, still locked.
	lobby.client.online = false
	lobby._refresh()
	assert_eq(duel.refresh_count, drawn, "nothing on the table changed")
	assert_eq(duel._network_badge.text, "Reconnect")
	assert_true(duel._connection_banner.visible, "the banner says so")
	assert_string_contains(duel._banner_text.text, "Reconnecting to the host.")
	assert_true(duel._pass_button.disabled)
	_leave(lobby)


func test_a_table_drawn_open_is_drawn_again_when_it_locks() -> void:
	var lobby := _lobby()
	var duel: SgDuelView = await _table(lobby)
	assert_false(duel.projection.locked, "control: drawn open")
	var drawn := duel.refresh_count
	# The connection drops with no command out: the same state, now locked.
	lobby.client.online = false
	lobby._refresh()
	assert_gt(duel.refresh_count, drawn, "an open table that locks is drawn whole, as before")
	assert_true(duel.projection.locked)
	assert_eq(duel._network_badge.text, "Reconnect")
	_leave(lobby)


func test_the_same_state_open_is_presented_whole_as_before() -> void:
	var lobby := _lobby()
	var duel: SgDuelView = await _table(lobby)
	var drawn := duel.refresh_count
	lobby._refresh()
	assert_gt(duel.refresh_count, drawn, "an open table presented again is drawn as before")
	assert_false(duel.projection.locked)
	_leave(lobby)


func test_the_lobby_does_not_check_its_clients_state_again() -> void:
	# A field the wire check refuses stands for the check here: the client
	# checked this state as it arrived (SgLocalClient.poll), and the screen
	# takes the lobby's word for it.
	advance_to_step(Mtg.Step.MAIN1)
	var lobby := _lobby()
	await get_tree().process_frame
	var room := _room()
	room["unchecked"] = true
	assert_false(SgViewProtocol.room(room), "control: the check refuses it")
	lobby.client.online = true
	lobby.client.state = {"type": "state", "rooms": [], "room": room}
	lobby._refresh()
	assert_true(is_instance_valid(lobby._duel) and lobby._duel._built, "the client's own state is shown unchecked")
	_leave(lobby)


func test_a_room_from_anywhere_else_is_still_checked() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var screen := SgDuelView.new()
	viewport.add_child(screen)
	var room := _room()
	room["unchecked"] = true
	screen.present(room, true, false)
	assert_false(screen._built, "a room that fails the check is refused, as before")
	room.erase("unchecked")
	screen.present(room, true, false)
	assert_true(screen._built)
	# The same dictionary again, handed directly: drawn whole, as before.
	var drawn := screen.refresh_count
	screen.present(room, true, true)
	assert_gt(screen.refresh_count, drawn)
	assert_eq(screen._network_badge.text, "Sending…")
