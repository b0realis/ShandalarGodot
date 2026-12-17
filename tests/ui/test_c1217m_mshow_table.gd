extends GameTest
## THE REPLAY'S TABLE LIKE THE GAME (campaign 2026-12-17, mshow; the
## owner's picks): the hands are the duel's hand windows with the count the
## record gives, the Situation Bar says the step or the event, the Showcase
## shows the card that acted, combat is the 1997 Combat window read-only,
## what happened is shown on the table, the duel's log window follows a
## line a step — and nothing of it writes a setting of the player's.

## A small recorded game: Alice attacks with Grizzly Bears and Gray Ogre,
## Bob's Giant blocks both and dies, Bob casts Lightning Bolt at Alice from
## a hand the record shows him holding it in.
func _doc() -> Dictionary:
	var records: Array = [
		_r("state", {"turn": 1, "step": "main1", "active": 0, "players": [_seat(7), _seat(6)],
			"objects": [_row("o1", "Grizzly Bears", 0), _row("o2", "Gray Ogre", 0),
				_row("o3", "Two-Headed Giant", 1, "battlefield", {"power": 4, "toughness": 4}),
				_row("o9", "Lightning Bolt", 1, "hand", {"creature": false, "types": ["instant"]})],
			"stack": [], "combat": {"attackers": [], "blocks": []}}),
		_r("state", {"step": "declare_attackers"}),
		_r("state", {"combat": {"attackers": ["o1", "o2"], "blocks": []}}),
		_r("attack", {"player": "P1", "objects": ["o1", "o2"]}),
		_r("state", {"step": "declare_blockers"}),
		_r("state", {"combat": {"attackers": ["o1", "o2"], "blocks": [["o3", "o1"], ["o3", "o2"]]}}),
		_r("block", {"attacker": "o1", "blocker": "o3", "player": "P2"}),
		_r("block", {"attacker": "o2", "blocker": "o3", "player": "P2"}),
		_r("state", {"step": "combat_damage"}),
		_r("state", {"objects": [_row("o3", "Two-Headed Giant", 1, "battlefield", {"power": 4, "toughness": 4, "damage": 4})]}),
		_r("damage", {"amount": 2, "source": "o1", "target": "o3"}),
		_r("state", {"removed": ["o3"], "objects": [_row("o4", "Two-Headed Giant", 1, "graveyard", {"power": 4, "toughness": 4})],
			"combat": {"attackers": ["o1", "o2"], "blocks": []}}),
		_r("leave", {"object": "o3"}),
		_r("die", {"object": "o3", "player": "P2"}),
		_r("state", {"step": "main2", "combat": {"attackers": [], "blocks": []}}),
		_r("state", {"removed": ["o9"], "players": [_seat(7), _seat(5)],
			"objects": [_row("o5", "Lightning Bolt", 1, "stack", {"creature": false, "types": ["instant"]})],
			"stack": [{"id": "s1", "kind": "spell", "controller": 1, "name": "Lightning Bolt", "source": "o5",
				"targets": [{"player": "P1"}], "x": 0}]}),
		_r("cast", {"player": "P2", "object": "o5"}),
		_r("state", {"removed": ["o5"], "players": [_seat(7, 17), _seat(5)], "stack": [],
			"objects": [_row("o6", "Lightning Bolt", 1, "graveyard", {"creature": false, "types": ["instant"]})]}),
		_r("damage", {"amount": 3, "source": "", "target": "P1"}),
		_r("result", {"result": "0-1"}),
	]
	return {"headers": {"Notation": "MPN/0.2", "Player.P1": "Alice", "Player.P2": "Bob",
		"Started": "2026-12-17T10:00:00Z"}, "records": records, "finished": true, "version": "MPN/0.2", "error": ""}

static func _r(kind: String, data: Dictionary) -> Dictionary:
	return {"kind": kind, "data": data}

static func _seat(hand: int, life := 20) -> Dictionary:
	return {"life": life, "poison": 0, "hand": hand, "library": 40, "mana": {}}

static func _row(handle: String, title: String, owner: int, zone := "battlefield", extra := {}) -> Dictionary:
	var row := {"id": handle, "name": title, "zone": zone, "owner": owner, "controller": owner,
		"power": 2, "toughness": 2, "damage": 0, "tapped": false, "face_down": false, "creature": true,
		"counters": {}, "types": ["creature"]}
	row.merge(extra, true)
	return row

func _player(index := 0) -> MpnPlayer:
	var player := MpnPlayer.new()
	add_child_autofree(player)
	player.open_document(_doc(), "", index)
	return player

func _cards_in(node: Node) -> Array[MiniCard]:
	var out: Array[MiniCard] = []
	for card in node.find_children("*", "MiniCard", true, false): out.append(card as MiniCard)
	return out

const KEYS := ["combat_window_pos", "duel_log_pos", "hand_stack_pos", "opp_hand_stack_pos", MpnPlayer.SPEED_SETTING]

func _settings() -> Dictionary:
	var out := {}
	for key in KEYS: out[key] = Settings.get_value(key, null)
	return out

func test_each_hand_is_a_duel_hand_window_with_the_recorded_count() -> void:
	var table := _player(0)._table
	await get_tree().process_frame
	var bob := table._hand_rows[0] as StackHand
	var alice := table._hand_rows[1] as StackHand
	assert_true(bob.is_visible_in_tree() and alice.is_visible_in_tree(), "both windows stand on the table")
	assert_eq(bob._title.text, "Bob (6)")
	assert_eq(alice._title.text, "Alice (7)")
	var shown := _cards_in(bob)
	assert_eq(shown.size(), 1, "the one card the record shows in Bob's hand")
	assert_eq(shown[0].instance.data.card_name, "Lightning Bolt")
	assert_false(shown[0].face_down)
	assert_eq(_cards_in(alice).size(), 0, "no card back stands for a card the record does not show")
	assert_eq(table.projection.players[0].hand.size(), 0, "no hidden card is made")
	assert_true(bob.pinned and alice.pinned, "a replay keeps no window place")
	var board := table._board_area()
	assert_lt(bob.get_global_rect().get_center().y, board.get_center().y, "Bob's in the upper half")
	assert_gt(alice.get_global_rect().get_center().y, board.get_center().y, "Alice's in the lower half")

func test_the_situation_bar_says_the_step_or_the_event_and_offers_no_answer() -> void:
	var player := _player(4)
	var table := player._table
	assert_true(table._situation_bar.visible)
	assert_eq(table._prompt_label.text, "Alice: Assign Blockers")
	for button in [table._pass_button, table._cancel_button, table._skip_button]:
		assert_false(button.visible, "nothing to answer in a replay")
	player.seek(6)
	assert_eq(table._prompt_label.text, "Two-Headed Giant blocks Grizzly Bears")
	player.seek(16)
	assert_eq(table._prompt_label.text, "Bob casts Lightning Bolt")
	player.seek(18)
	assert_eq(table._prompt_label.text, "Alice: 3 damage", "a source the record could not name is left out")
	player.seek(10)
	assert_eq(table._prompt_label.text, "Grizzly Bears → Two-Headed Giant: 2 damage")
	await get_tree().process_frame

func test_the_showcase_shows_the_card_that_acted() -> void:
	var player := _player(16)
	var preview := player._table._card_preview
	assert_not_null(preview._shown)
	assert_eq(preview._shown.data.card_name, "Lightning Bolt")
	player.seek(13)
	assert_not_null(preview._shown, "a card that has left is drawn from the record that showed it")
	assert_eq(preview._shown.data.card_name, "Two-Headed Giant")
	player.seek(0)
	assert_null(preview._shown, "nothing has acted yet")
	await get_tree().process_frame

func test_combat_stands_in_the_1997_window_and_its_minimize_works() -> void:
	var player := _player(7)
	var table := player._table
	await get_tree().process_frame
	assert_true(table._combat_window.visible, "the Combat window, as in the duel")
	if table._combat_bar != null: # the Combat Bar is the skin's (none without it, as in the duel)
		assert_true(table._combat_bar.visible)
	assert_eq(table._combat_window._title.text, "Alice Attack")
	var names := []
	for card in _cards_in(table._combat_window): names.append(card.instance.data.card_name)
	names.sort()
	assert_eq(names, ["Gray Ogre", "Grizzly Bears", "Two-Headed Giant"], "the blocker of two stands once")
	assert_eq(table.projection.combat.attackers_blocked_by(table.projection.local_id("o3")).size(), 2)
	table._combat_window._minimize.pressed.emit()
	assert_false(table._combat_window.visible, "its ▼ folds it")
	if table._combat_bar != null: assert_true(table._combat_bar.visible)
	player.seek(8)
	assert_false(table._combat_window.visible, "folded until the attack is over")
	player.seek(14)
	player.seek(5)
	assert_true(table._combat_window.visible, "the next attack opens it again")

func test_a_creature_out_of_play_never_stands_in_the_window() -> void:
	# A record written before the recorder's fix: the Giant that died still
	# in the combat object, as a graveyard row.
	var doc := _doc()
	doc.records[11].data.combat = {"attackers": ["o1", "o2"], "blocks": [["o4", "o1"], ["o4", "o2"]]}
	var player := MpnPlayer.new()
	add_child_autofree(player)
	player.open_document(doc, "", 11)
	await get_tree().process_frame
	for card in _cards_in(player._table._combat_window):
		assert_ne(card.instance.data.card_name, "Two-Headed Giant", "a graveyard card is no blocker")
	assert_false(player._table.projection.combat.blocks.has(player._table.projection.local_id("o4")))

func test_no_setting_of_the_players_is_written_by_moving_the_windows() -> void:
	var before := _settings()
	var player := _player(7)
	var table := player._table
	await get_tree().process_frame
	player.set_log(true)
	assert_true(table.duel_log_is_open())
	for window: Control in [table._combat_window, table._duel_log]:
		var bars := window.find_children("*", "Control", true, false).filter(func(node: Node) -> bool:
			for connection in node.get_signal_connection_list("gui_input"):
				if connection.callable.get_method() == &"_drag_unsaved": return true
			return false)
		assert_eq(bars.size(), 1, "%s drags by its bar" % window.get_class())
		var start := window.global_position
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = true
		press.global_position = start + Vector2(20, 10)
		bars[0].gui_input.emit(press)
		var move := InputEventMouseMotion.new()
		move.global_position = start + Vector2(60, 50)
		bars[0].gui_input.emit(move)
		var release := press.duplicate()
		release.pressed = false
		bars[0].gui_input.emit(release)
		assert_ne(window.global_position, start, "the window moved")
	assert_eq(_settings(), before, "and nothing was kept")

func test_the_log_opens_by_its_button_or_key_and_follows_a_line_a_step() -> void:
	var player := _player(3)
	var table := player._table
	assert_false(table.duel_log_is_open(), "closed until asked for")
	table._log_button.toggled.emit(true)
	assert_true(table.duel_log_is_open(), "the duel's own Log button")
	var log := table._duel_log
	var lines := log._count
	assert_eq(Array(log.text().strip_edges().split("\n")), ["Alice: Main Phase", "Alice: Assign Attackers",
		"Alice attacks: Grizzly Bears, Gray Ogre"], "each step line names its own step")
	player.seek(4)
	player.seek(5)
	player.seek(6)
	assert_eq(log._count, lines + 2, "a line a step (a bare table update adds none)")
	assert_string_contains(log.text(), "Two-Headed Giant blocks Grizzly Bears")
	var key := (InputMap.action_get_events("duel_log")[0] as InputEvent).duplicate() as InputEventKey
	key.pressed = true
	player._unhandled_key_input(key)
	assert_false(table.duel_log_is_open(), "L closes it")
	player._unhandled_key_input(key)
	assert_true(table.duel_log_is_open(), "and opens it again")
	await get_tree().process_frame

func test_what_happened_is_shown_on_the_table() -> void:
	var player := _player(15)
	var table := player._table
	player.set_speed(0.5, false)
	await get_tree().process_frame
	player.seek(16) # Bob casts Lightning Bolt
	await get_tree().process_frame
	await get_tree().process_frame
	var ghosts := _cards_in(table.cues)
	assert_eq(ghosts.size(), 1, "the cast flies from Bob's hand to the chain")
	assert_eq(ghosts[0].instance.data.card_name, "Lightning Bolt")
	player.seek(17) # Alice 20 -> 17
	await get_tree().process_frame
	await get_tree().process_frame
	var said := []
	for label in table.cues.find_children("*", "Label", true, false): said.append((label as Label).text)
	assert_has(said, "−3", "the life lost floats over Alice's life")
	player.set_speed(8.0, false)
	player.paced = false
	player.seek(15)
	await get_tree().process_frame
	player.seek(16)
	await get_tree().process_frame
	await get_tree().process_frame
	var flying := _cards_in(table.cues).filter(func(card: MiniCard) -> bool: return not card.is_queued_for_deletion())
	assert_eq(flying.size(), 0, "at 8× a step is too short to follow a flight")
	assert_gt(table.cues.find_children("*", "Panel", true, false).size(), 0, "the cast glows on the chain")
