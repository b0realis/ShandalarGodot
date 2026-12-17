extends GameTest
## The MPN campaign of 2026-12-17 (mshow): the replay names its seats as
## recorded (mpn-6), Info writes a whole number whole (mpn-7), Past Games
## names a blocker's attacker (mpn-8) and marks a fighter only while it is
## in play, so a record written before the recorder's fix reads right too
## (mpn-1, the reader's side). Past Games' text tiles, where mpn-8 and
## mpn-1 were first fixed, gave way to the player (the owner's pick, D2):
## the same two are pinned on it.

func _document(name := "finished-game") -> Dictionary:
	return MpnCodec.parse(FileAccess.get_file_as_string("res://docs/mpn-examples/" + name + ".mpn"))

func _row(handle: String, title: String, owner := 0, zone := "battlefield") -> Dictionary:
	return {"id": handle, "name": title, "owner": owner, "controller": owner,
		"zone": zone, "face_down": false, "tapped": false, "creature": true,
		"power": 2, "toughness": 2, "damage": 0, "counters": {}, "types": ["creature"]}

func test_mpn_6_the_replays_seats_carry_the_recorded_names() -> void:
	var player := MpnPlayer.new()
	add_child_autofree(player)
	player.open_document(_document())
	var table := player._table
	assert_eq(table._seat_name_labels[0].text, "Red Wizard")
	assert_eq(table._seat_name_labels[1].text, "Green Wizard")
	assert_eq(table._seat_name_labels[1].tooltip_text, "Green Wizard")
	await get_tree().process_frame

func test_mpn_7_info_writes_a_whole_number_whole() -> void:
	var words := PastGamesScreen.header_words({"headers": {"Game": 1.0, "Odd": 1.5, "Match": "m1"}})
	assert_true(words.contains("Game: 1\n") or words.ends_with("Game: 1"), words)
	assert_false(words.contains("Game: 1.0"), words)
	assert_true(words.contains("Odd: 1.5"), words)
	assert_true(words.contains("Match: \"m1\""), words)

## Past Games is the game-like player now (the owner's pick, D2): a
## blocker's attacker is named by name on the Situation Bar (mpn-8), and a
## creature out of play is never a fighter (mpn-1), in a record written
## before the recorder's fix too.
func _history_at(state: Dictionary, event := {}) -> PastGamesScreen:
	var doc := _document()
	doc.records = [{"kind": "state", "data": state}]
	if not event.is_empty(): doc.records.append(event)
	var history := PastGamesScreen.new()
	add_child_autofree(history)
	history._open_document(doc, "")
	history._embedded.open_document(doc, "", doc.records.size() - 1)
	return history

func _first(objects: Dictionary, combat: Dictionary) -> Dictionary:
	var state := MpnCodec.state_at(_document().records, 0)
	var first := {"turn": 1, "step": "declare_blockers", "active": 0, "players": state.players,
		"objects": objects.values(), "stack": [], "combat": combat}
	return first

func test_mpn_8_a_blocker_is_named_with_its_attacker() -> void:
	var history := _history_at(_first({"o2": _row("o2", "Grizzly Bears", 0), "o9": _row("o9", "Hill Giant", 1)},
		{"attackers": ["o2"], "blocks": [["o9", "o2"]]}), {"kind": "block", "data": {"attacker": "o2", "blocker": "o9", "player": "P2"}})
	assert_eq(history._embedded._table._prompt_label.text, "Hill Giant blocks Grizzly Bears")
	await get_tree().process_frame

func test_mpn_1_a_card_out_of_play_is_never_a_fighter() -> void:
	# As the recorder wrote it before its fix: both dead creatures still in
	# the combat object, as graveyard rows.
	var history := _history_at(_first({"o3": _row("o3", "Grizzly Bears", 0, "graveyard"),
		"o4": _row("o4", "Gray Ogre", 1, "graveyard"), "o5": _row("o5", "Hill Giant", 1),
		"o6": _row("o6", "War Mammoth", 0)},
		{"attackers": ["o3", "o6"], "blocks": [["o4", "o3"], ["o5", "o3"], ["o5", "o6"]]}))
	var game := history._embedded._table.projection
	assert_false(game.combat.attackers.has(game.local_id("o3")))
	assert_true(game.combat.attackers.has(game.local_id("o6")))
	assert_false(game.combat.blocks.has(game.local_id("o4")))
	assert_eq(game.combat.attackers_blocked_by(game.local_id("o5")), [game.local_id("o6")], "only the attacker still in play")
	await get_tree().process_frame
