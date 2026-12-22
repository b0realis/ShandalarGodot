extends GameTest
## PAST GAMES ON MPN 0.3 AND ON OLDER RECORDS (campaign 2026-12-22, mcore).
## What 0.3 adds must show sensibly on the replay's table: a phased-out
## permanent stands on its controller's side as the duel shows one; a
## player's poison is the duel's poison mark and any other counter is said
## under the life total's name; an Aura on a player stands with its
## controller and is said on the player it enchants; a command-zone object
## is among that seat's public cards; a `life` event has its words. An
## MPN/0.2 record of the same table (the `phased_out` zone, `poison`) shows
## the same.

const HEAD := '[Notation "%s"]\n[Visibility "public"]\n[Coverage "public-observations"]\n[Started "2026-12-22T10:00:00Z"]\n[Match "m1"]\n[Player.P1 "Alice"]\n[Player.P2 "Bob"]\n\n'


static func _row(handle: String, title: String, owner: int, zone := "battlefield", extra := {}) -> Dictionary:
	var row := {"id": handle, "name": title, "zone": zone, "owner": owner, "controller": owner,
		"power": 2, "toughness": 2, "damage": 0, "tapped": false, "face_down": false, "creature": true,
		"counters": {}, "types": ["creature"]}
	row.merge(extra, true)
	return row


## A table as MPN/0.3 says it.
func _doc_0_3() -> Dictionary:
	var seats := [{"life": 20, "hand": 4, "library": 30, "mana": {}, "counters": {"poison": 2, "energy": 3, "experience": 1}},
		{"life": 17, "hand": 5, "library": 31, "mana": {}, "counters": {}}]
	var curse := {"creature": false, "types": ["enchantment"], "subtypes": ["Aura", "Curse"], "attached_to": "P2",
		"rules_text": "Enchant player"}
	var text := HEAD % "MPN/0.3"
	text += MpnCodec.record_text(1, "state", {"turn": 3, "step": "main1", "active": 0, "players": seats,
		"objects": [_row("o1", "Grizzly Bears", 0), _row("o2", "Sandbar Crocodile", 0, "battlefield", {"phased_out": true, "power": 6, "toughness": 5}),
			_row("o3", "Curse of Thirst", 0, "battlefield", curse),
			_row("o4", "Captain Sisay", 1, "command", {"types": ["creature"], "subtypes": ["Human", "Soldier"]}),
			_row("o5", "Lightning Bolt", 1, "graveyard", {"creature": false, "types": ["instant"], "order": 0}),
			_row("o6", "Gray Ogre", 1)],
		"stack": [], "combat": {"attackers": [], "blocks": []}})
	text += MpnCodec.record_text(2, "life", {"player": "P1", "change": 3, "cause": "gain"})
	text += MpnCodec.record_text(3, "life", {"player": "P2", "change": -2, "cause": "loss"})
	text += MpnCodec.record_text(4, "life", {"player": "P2", "change": -1, "cause": "payment"})
	text += MpnCodec.record_text(5, "life", {"player": "P2", "change": -4, "cause": "drain"})
	text += MpnCodec.record_text(6, "life", {"player": "P1", "change": 1})
	var strict := MpnValidator.validate_bytes(text.to_utf8_buffer())
	assert_true(strict.ok, "control: the record is strictly valid: " + MpnValidator.describe(strict, 5))
	var parsed := MpnCodec.parse(text)
	assert_eq(String(parsed.error), "", "control: the record reads")
	return parsed


## The same table as MPN/0.2 said what it could: the phased_out zone, poison.
func _doc_0_2() -> Dictionary:
	var seats := [{"life": 20, "poison": 2, "hand": 4, "library": 30, "mana": {}},
		{"life": 17, "poison": 0, "hand": 5, "library": 31, "mana": {}}]
	var text := HEAD % "MPN/0.2"
	text += MpnCodec.record_text(1, "state", {"turn": 3, "step": "main1", "active": 0, "players": seats,
		"objects": [_row("o1", "Grizzly Bears", 0), _row("o2", "Sandbar Crocodile", 0, "phased_out", {"power": 6, "toughness": 5}),
			_row("o6", "Gray Ogre", 1)],
		"stack": [], "combat": {"attackers": [], "blocks": []}})
	var parsed := MpnCodec.parse(text)
	assert_eq(String(parsed.error), "", "control: the 0.2 record reads")
	return parsed


func _table(doc: Dictionary) -> MpnDuelTable:
	var player := MpnPlayer.new()
	add_child_autofree(player)
	player.open_document(doc, "", 0)
	return player._table


func _card(table: MpnDuelTable, title: String) -> MiniCard:
	for node in table.find_children("*", "MiniCard", true, false):
		var card := node as MiniCard
		if card.instance != null and card.instance.data.card_name == title and card.is_visible_in_tree(): return card
	return null


func test_a_phased_out_permanent_stands_on_its_controllers_side_in_both_versions() -> void:
	for doc: Dictionary in [_doc_0_3(), _doc_0_2()]:
		var table := _table(doc)
		await get_tree().process_frame
		var version := String(doc.version)
		var alice: MtgPlayer = table.projection.players[0]
		assert_eq(alice.phased_out.size(), 1, version + ": one phased-out permanent")
		assert_eq(alice.phased_out[0].data.card_name, "Sandbar Crocodile", version)
		assert_true(alice.phased_out[0].phased_out, version + ": with the duel's own phased-out look")
		assert_eq(alice.phased_out[0].zone, Mtg.Zone.BATTLEFIELD, version + ": on the battlefield")
		assert_eq(alice.battlefield.size(), 2 if version == "MPN/0.3" else 1, version + ": the cards in phase")
		assert_not_null(_card(table, "Sandbar Crocodile"), version + ": it is drawn")
		assert_not_null(_card(table, "Grizzly Bears"), version)


func test_poison_is_the_duels_mark_in_both_versions() -> void:
	for doc: Dictionary in [_doc_0_3(), _doc_0_2()]:
		var table := _table(doc)
		await get_tree().process_frame
		var version := String(doc.version)
		assert_true(table._poison_labels[0].visible, version + ": Alice's poison shows")
		assert_eq(table._poison_labels[0].text, "2", version)
		assert_false(table._poison_labels[1].visible, version + ": Bob has none")
		assert_eq(table.projection.players[0].poison, 2, version)


func test_other_counters_are_said_under_the_players_name() -> void:
	var table := _table(_doc_0_3())
	await get_tree().process_frame
	assert_eq(table._life_buttons[0].tooltip_text, "Alice\nenergy 3, experience 1, poison 2")
	var old := _table(_doc_0_2())
	await get_tree().process_frame
	assert_eq(old._life_buttons[0].tooltip_text, "Alice\npoison 2")
	assert_eq(old._life_buttons[1].tooltip_text, "Bob", "nothing on Bob: his name alone, as before")


func test_an_aura_on_a_player_stands_with_its_controller_and_is_said_on_the_player() -> void:
	var table := _table(_doc_0_3())
	await get_tree().process_frame
	var curse := _card(table, "Curse of Thirst")
	assert_not_null(curse, "the Aura is drawn")
	if curse == null: return
	assert_eq(curse.instance.attached_to, -1, "attached to no card")
	assert_true(table.projection.players[0].battlefield.has(curse.instance), "among its controller's permanents")
	assert_eq(table._life_buttons[1].tooltip_text, "Bob\nAttached: Curse of Thirst", "said on the player it enchants")


func test_a_command_zone_object_is_among_the_seats_public_cards() -> void:
	var table := _table(_doc_0_3())
	await get_tree().process_frame
	assert_eq(table.projection.command[1].size(), 1, "kept in a zone of its own")
	assert_eq(table.projection.command[1][0].data.card_name, "Captain Sisay")
	assert_null(_card(table, "Captain Sisay"), "not drawn as a permanent: it is not on the battlefield")
	for player in table.projection.players:
		for zone: Array in [player.battlefield, player.hand, player.library, player.graveyard, player.exile]:
			for card: CardInstance in zone:
				assert_ne(card.data.card_name, "Captain Sisay", "in no other zone")
	table._show_public_hand(1)
	var found := false
	for node in table.find_children("*", "Button", true, false):
		if (node as Button).text == "Captain Sisay (command zone)": found = true
	assert_true(found, "listed with the seat's public cards")
	table.dismiss_inspection()
	assert_string_contains(table._deck_stacks[1].tooltip_text, "Click to inspect public cards only.")


func test_a_life_event_has_its_words() -> void:
	var doc := _doc_0_3()
	var state := MpnCodec.state_at(doc.records, 0)
	var said: Array = []
	for i in range(1, 6): said.append(PastGamesScreen.event_label(doc.records[i], state, doc.headers))
	assert_eq(said, ["Alice gains 3 life", "Bob loses 2 life", "Bob pays 1 life", "Bob loses 4 life", "Alice gains 1 life"])
	assert_eq(MpnPlayer.bar_words(doc.records[3], state, doc.headers, false, {}), "Bob pays 1 life", "the Situation Bar's words")


func test_the_player_steps_over_life_events_without_an_error() -> void:
	var player := MpnPlayer.new()
	add_child_autofree(player)
	player.open_document(_doc_0_3(), "", 0)
	for index in 6:
		player.seek(index)
		await get_tree().process_frame
	assert_eq(player._table._prompt_label.text, "Alice gains 1 life")
