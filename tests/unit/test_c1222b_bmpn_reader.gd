extends GutTest
## THE READER AND THE STRICT VALIDATOR, TWO GAPS (campaign 2026-12-22b).
##
## bmpn-5: an MPN/0.1 or MPN/0.2 record has no attachment to a player
## (docs/mpn-specification.md §11: "a seat in `attached_to` … in an
## `MPN/0.2` or `MPN/0.1` record" is an error; §12: reject). The strict
## validator refused one; the game's reader took it, and Past Games said
## "Attached: …" under a player for a version that never had it.
##
## bmpn-6: the validator warns when a combat names a phased-out object (§5,
## §13) — but only looked when a state wrote the combat or removed a handle.
## A permanent that phases out in a later state, the combat left as it
## stood, was never warned about.

const HEAD := "[Notation \"%s\"]\n[Visibility \"public\"]\n[Coverage \"public-observations\"]\n[Started \"2026-12-22T10:00:00Z\"]\n[Match \"m\"]\n[Player.P1 \"Alice\"]\n[Player.P2 \"Bob\"]\n\n"


func _row(id: String, card_name: String, extra := "", zone := "battlefield") -> String:
	return "{\"id\":\"%s\",\"name\":\"%s\",\"zone\":\"%s\",\"owner\":0,\"controller\":0,\"power\":1,\"toughness\":1,\"damage\":0,\"tapped\":false,\"face_down\":false,\"creature\":true,\"counters\":{}%s}" % [id, card_name, zone, extra]


func _first(version: String, objects: String, combat := "{\"attackers\":[],\"blocks\":[]}") -> String:
	var seat := "{\"life\":20,\"hand\":0,\"library\":0,\"mana\":{}%s}" % ("" if version != "MPN/0.3" else ",\"counters\":{}")
	return (HEAD % version) + "1 state {\"turn\":1,\"step\":\"declare_attackers\",\"active\":0,\"players\":[%s,%s],\"objects\":[%s],\"stack\":[],\"combat\":%s}\n" % [seat, seat, objects, combat]


# ------------------------------------------------------------- bmpn-5 ----

func test_an_older_record_with_a_seat_in_attached_to_is_refused_by_the_reader() -> void:
	for version: String in ["MPN/0.1", "MPN/0.2"]:
		for seat: String in ["P1", "P2"]:
			var text := _first(version, _row("o1", "Curse", ",\"attached_to\":\"%s\"" % seat))
			assert_false(MpnValidator.validate_bytes(text.to_utf8_buffer()).ok, "control: the strict validator refuses it (%s)" % version)
			assert_eq(String(MpnCodec.parse(text).error), "Invalid public state at line 9.", "%s, attached to %s: the reader too" % [version, seat])


func test_an_older_record_s_other_attachments_still_read() -> void:
	for version: String in ["MPN/0.1", "MPN/0.2"]:
		for host: String in ["\"o2\"", "\"\"", "\"o99\""]:
			var text := _first(version, _row("o1", "Aura", ",\"attached_to\":%s" % host) + "," + _row("o2", "Bear"))
			assert_eq(String(MpnCodec.parse(text).error), "", "%s, attached to %s" % [version, host])


func test_a_0_3_record_keeps_its_attachment_to_a_player() -> void:
	var text := _first("MPN/0.3", _row("o1", "Curse", ",\"attached_to\":\"P2\""))
	assert_eq(String(MpnCodec.parse(text).error), "")
	assert_true(MpnValidator.validate_bytes(text.to_utf8_buffer()).ok)


# ------------------------------------------------------------- bmpn-6 ----

func _warnings(text: String) -> Array:
	var result := MpnValidator.validate_bytes(text.to_utf8_buffer())
	assert_true(result.ok, "the record is valid: " + MpnValidator.describe(result, 3))
	var out: Array = []
	for warning: Dictionary in result.warnings:
		out.append(MpnValidator.said(warning))
	return out


func test_a_fighter_that_phases_out_later_is_warned_about() -> void:
	var text := _first("MPN/0.3", _row("o1", "Crocodile") + "," + _row("o2", "Bear"), "{\"attackers\":[\"o1\",\"o2\"],\"blocks\":[]}") \
		+ "2 state {\"objects\":[%s]}\n" % _row("o1", "Crocodile", ",\"phased_out\":true")
	assert_eq(_warnings(text), ["Line 10: The combat names o1, which is phased out."],
		"the state that phases it out leaves the combat alone: warned there")


func test_the_warning_is_given_once_and_not_for_a_card_out_of_the_combat() -> void:
	var out := _row("o1", "Crocodile", ",\"phased_out\":true")
	var text := _first("MPN/0.3", _row("o1", "Crocodile") + "," + _row("o2", "Bear") + "," + _row("o3", "Imp"), "{\"attackers\":[\"o1\"],\"blocks\":[]}") \
		+ "2 state {\"objects\":[%s,%s]}\n" % [out, _row("o3", "Imp", ",\"phased_out\":true")] \
		+ "3 state {\"objects\":[%s]}\n" % out.replace("\"tapped\":false", "\"tapped\":true") \
		+ "4 state {\"objects\":[%s],\"combat\":{\"attackers\":[],\"blocks\":[]}}\n" % _row("o1", "Crocodile")
	assert_eq(_warnings(text), ["Line 10: The combat names o1, which is phased out."],
		"once, as it phases out; the Imp fights nobody; written again still phased out, nothing more")


func test_a_combat_written_with_a_phased_out_fighter_is_warned_about_as_before() -> void:
	var text := _first("MPN/0.3", _row("o1", "Crocodile", ",\"phased_out\":true") + "," + _row("o2", "Bear"), "{\"attackers\":[\"o1\",\"o2\"],\"blocks\":[]}")
	assert_eq(_warnings(text), ["Line 9: The combat names o1, which is phased out."], "control")
