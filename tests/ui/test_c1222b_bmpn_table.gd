extends GutTest
## PAST GAMES' TABLE READS `order` AND KEEPS A PHASED-OUT CARD OUT OF THE
## COMBAT (campaign 2026-12-22b).
##
## bmpn-3: MPN 0.3 gives a pile its order (docs/mpn-specification.md §5,
## `order`: ascending is bottom to top; §7: "a reader sorts a pile by
## `order`"). The table laid a graveyard out in the order its rows came —
## right for this game's own records, which write a graveyard's rows as the
## cards arrive, and wrong for any record that does not. A pile whose every
## row has an `order` now lies by it. Info said "Pile and hand order are not
## reconstructed."; it says what is still true.
##
## bmpn-4: a phased-out permanent is in no combat (§5), and a reader shows
## only cards in play and in phase as fighting. Since 0.80.2 an older
## record's `zone: "phased_out"` reads as the battlefield with the status,
## and the test that kept such a row out of the combat let it in.

const HEAD := "[Notation \"%s\"]\n[Visibility \"public\"]\n[Coverage \"public-observations\"]\n[Started \"2026-12-22T10:00:00Z\"]\n[Match \"m\"]\n[Player.P1 \"Alice\"]\n[Player.P2 \"Bob\"]\n\n"


func _row(id: String, card_name: String, zone: String, extra := "", owner := 0) -> String:
	return "{\"id\":\"%s\",\"name\":\"%s\",\"zone\":\"%s\",\"owner\":%d,\"controller\":%d,\"power\":1,\"toughness\":1,\"damage\":0,\"tapped\":false,\"face_down\":false,\"creature\":true,\"counters\":{}%s}" % [id, card_name, zone, owner, owner, extra]


func _projection(version: String, objects: String, combat := "{\"attackers\":[],\"blocks\":[]}") -> MpnProjection:
	var seat := "{\"life\":20,\"hand\":0,\"library\":0,\"mana\":{}%s}" % ("" if version != "MPN/0.3" else ",\"counters\":{}")
	var text := (HEAD % version) + "1 state {\"turn\":1,\"step\":\"declare_attackers\",\"active\":0,\"players\":[%s,%s],\"objects\":[%s],\"stack\":[],\"combat\":%s}\n" % [seat, seat, objects, combat]
	var parsed := MpnCodec.parse(text)
	assert_eq(String(parsed.error), "", "the record reads")
	var projection := MpnProjection.new()
	if String(parsed.error) == "":
		projection.ingest(MpnCodec.state_at(parsed.records, 0), parsed.headers)
	return projection


func _names(pile: Array) -> Array:
	var out: Array = []
	for card: CardInstance in pile:
		out.append(card.data.card_name)
	return out


# ------------------------------------------------------------- bmpn-3 ----

func test_a_graveyard_lies_by_its_order_bottom_to_top() -> void:
	var projection := _projection("MPN/0.3", ",".join([_row("o1", "Top", "graveyard", ",\"order\":5"),
		_row("o2", "Middle", "graveyard", ",\"order\":3"), _row("o3", "Bottom", "graveyard", ",\"order\":0"),
		_row("o4", "Theirs Top", "graveyard", ",\"order\":1", 1), _row("o5", "Theirs Bottom", "graveyard", ",\"order\":0", 1)]))
	assert_eq(_names(projection.players[0].graveyard), ["Bottom", "Middle", "Top"], "ascending order is bottom to top")
	assert_eq(_names(projection.players[1].graveyard), ["Theirs Bottom", "Theirs Top"], "each owner's pile by its own numbers")


func test_exile_the_ante_and_the_command_zone_lie_by_their_order_too() -> void:
	var projection := _projection("MPN/0.3", ",".join([_row("o1", "E2", "exile", ",\"order\":2"), _row("o2", "E1", "exile", ",\"order\":1"),
		_row("o3", "A2", "ante", ",\"order\":9"), _row("o4", "A1", "ante", ",\"order\":4"),
		_row("o5", "C2", "command", ",\"order\":1"), _row("o6", "C1", "command", ",\"order\":0")]))
	assert_eq(_names(projection.players[0].exile), ["E1", "E2"])
	assert_eq(_names(projection.players[0].ante), ["A1", "A2"])
	assert_eq(_names(projection.command[0]), ["C1", "C2"])


func test_a_pile_without_order_lies_as_its_rows_came() -> void:
	var projection := _projection("MPN/0.3", ",".join([_row("o1", "First", "graveyard"), _row("o2", "Second", "graveyard"), _row("o3", "Third", "graveyard")]))
	assert_eq(_names(projection.players[0].graveyard), ["First", "Second", "Third"], "control: unreported order, the rows' own")
	projection = _projection("MPN/0.2", ",".join([_row("o1", "First", "graveyard"), _row("o2", "Second", "graveyard")]))
	assert_eq(_names(projection.players[0].graveyard), ["First", "Second"], "control: an older record has no order")


func test_info_says_what_is_not_reconstructed() -> void:
	var words := "\n".join(MpnPlayer.INFO_WORDS)
	assert_false(words.contains("Pile"), "a pile's order is read now")
	assert_string_contains(words, "Hand order is not reconstructed.")


# ------------------------------------------------------------- bmpn-4 ----

func test_a_phased_out_permanent_is_in_no_combat() -> void:
	var combat := "{\"attackers\":[\"o1\",\"o2\"],\"blocks\":[[\"o3\",\"o1\"],[\"o4\",\"o2\"],[\"o3\",\"o2\"]]}"
	var rows := {"MPN/0.3": [_row("o1", "Crocodile", "battlefield", ",\"phased_out\":true"), _row("o4", "Imp", "battlefield", ",\"phased_out\":true", 1)],
		"MPN/0.2": [_row("o1", "Crocodile", "phased_out"), _row("o4", "Imp", "phased_out", "", 1)]}
	for version: String in rows:
		var projection := _projection(version, ",".join([rows[version][0], _row("o2", "Bear", "battlefield"),
			_row("o3", "Wall", "battlefield", "", 1), rows[version][1]]), combat)
		assert_eq(projection.players[0].phased_out.size(), 1, "%s, control: the Crocodile is phased out" % version)
		var bear := projection.local_id("o2")
		var wall := projection.local_id("o3")
		assert_eq(projection.combat.attackers.keys(), [bear], "%s: only the Bear attacks" % version)
		assert_eq(projection.combat.blocks, {wall: bear}, "%s: the Wall blocks the Bear; no block of or by a phased-out card" % version)
		assert_true(projection.combat.extra_blocks.is_empty(), "%s: and nothing more" % version)
