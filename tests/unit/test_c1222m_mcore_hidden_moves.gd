extends GutTest
## EVERY MOVE INTO A HAND OR A LIBRARY TELLS THE TABLE (campaign 2026-12-22,
## mcore). The public record follows a card from one public object to the
## next with `was` (MPN 0.3, docs/mpn-specification.md §4) only when it never
## left sight. The recorder knows that from its observations: a card that
## goes to a hand or a library is seen hidden there — and its handle retired
## — because the engine's own move tells the table as it ends
## ([method MtgGame._emit_state] or a dispatched event), before the card can
## come out again.
##
## This reads the engine's source and holds it to that: every function of
## engine/mtg_game.gd that sets a card's zone to a hand or a library tells
## the table after it, or is listed here with the reason it need not. A new
## mover that does neither would let a card pass through a hand unseen
## between two observations.

## The functions that need not tell, and why.
const EXEMPT := {
	"begin_from_position": "lays a position out before play begins",
	"_place_from_position": "lays a position out before play begins",
	"_discard_to_library_instead": "from a hand to a library, hidden to hidden; its callers announce the discard",
	"_p9e2_return_to_hand": "a resolved buyback spell: the action that resolved it tells the table as it ends, before any spell can be cast",
}


func test_every_engine_move_into_a_hand_or_a_library_tells_the_table() -> void:
	var lines := FileAccess.get_file_as_string("res://engine/mtg_game.gd").split("\n")
	var hides := RegEx.create_from_string("\\.zone = (Mtg\\.Zone\\.(HAND|LIBRARY)|destination|to_zone)\\b")
	var name_of := RegEx.create_from_string("^(?:static )?func ([A-Za-z0-9_]+)\\(")
	var current := ""
	var movers := {}   # function -> the line of its last move into a hidden zone
	var tells := {}    # function -> the last line that tells the table
	for i in lines.size():
		var line := lines[i]
		var named := name_of.search(line)
		if named != null:
			current = named.get_string(1)
			continue
		if line.strip_edges().begins_with("#"):
			continue
		if hides.search(line) != null:
			movers[current] = i
		if line.contains("_emit_state()") or line.contains("dispatch_event("):
			tells[current] = i
	assert_gt(movers.size(), 15, "control: the movers were found (%d)" % movers.size())
	for mover: String in movers:
		if EXEMPT.has(mover):
			continue
		assert_true(tells.has(mover) and int(tells[mover]) > int(movers[mover]),
			"%s moves a card into a hand or a library and tells the table after it (or is listed in EXEMPT with its reason)" % mover)
	for mover: String in EXEMPT:
		assert_true(movers.has(mover), "%s is still a mover: an exemption that no longer applies is removed" % mover)
		assert_false(tells.has(mover) and int(tells[mover]) > int(movers[mover]), "%s tells the table now: it needs no exemption" % mover)


## The buyback's exemption, played: the spell that went back to the hand is
## hidden at the very next observation, with no action in between.
func test_the_action_that_resolves_a_spell_tells_the_table_as_it_ends() -> void:
	var source := FileAccess.get_file_as_string("res://engine/mtg_game.gd")
	var at := source.find("\nfunc pass_priority(")
	assert_gt(at, 0)
	var body := source.substr(at + 1, source.find("\nfunc ", at + 1) - at)
	assert_true(body.contains("_emit_state()"), "pass_priority tells the table")
