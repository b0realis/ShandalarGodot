extends GutTest
## MPN 0.3, THE STRICT VALIDATOR'S NEW RULES (campaign 2026-12-22, mcore;
## the MPN repository's issue 1). docs/mpn-specification.md §4, §5, §6 and
## §11: an object's `was` (the handle the same card had before), `order`
## (its place in a pile), `phased_out` (a status, not a zone), an attachment
## to a player, the `command` zone, a player's `counters`, the `life` event —
## each with a record that passes and one record for every way it can be
## wrong, on the right line with its reason. And each version by its own
## rules: an MPN/0.3 record with 0.2's `poison` or its `phased_out` zone is
## refused, as an MPN/0.2 record with anything only 0.3 defines.

const SEAT := '{"life":20,"hand":7,"library":53,"mana":{},"counters":{}}'
const OLD_SEAT := '{"life":20,"poison":0,"hand":7,"library":53,"mana":{}}'
const BEAR := '{"id":"o1","name":"Grizzly Bears","zone":"battlefield","owner":0,"controller":0,"power":2,"toughness":2,"damage":0,"tapped":false,"face_down":false,"creature":true,"counters":{},"attached_to":"","token":false}'
const BOLT := '{"id":"o2","name":"Lightning Bolt","zone":"stack","owner":1,"controller":1,"power":0,"toughness":0,"damage":0,"tapped":false,"face_down":false,"creature":false,"counters":{}}'
const DEAD_BEAR := '{"id":"o3","name":"Grizzly Bears","zone":"graveyard","owner":0,"controller":0,"power":2,"toughness":2,"damage":0,"tapped":false,"face_down":false,"creature":true,"counters":{},"order":0,"was":"o1"}'
const DEAD_BOLT := '{"id":"o4","name":"Lightning Bolt","zone":"graveyard","owner":1,"controller":1,"power":0,"toughness":0,"damage":0,"tapped":false,"face_down":false,"creature":false,"counters":{},"order":0,"was":"o2"}'
const STACKED := '"stack":[{"id":"s1","kind":"spell","controller":1,"source":"o2","name":"Lightning Bolt","targets":[{"object":"o1","amount":1}]}]'


## A small whole MPN/0.3 game, one line a record (line numbers in the
## comments): a Bolt from P2 kills P1's Bears, both cards followed to their
## graveyards by `was`; P2 gains 2 life; P2 wins.
static func good(version := "MPN/0.3") -> String:
	return "\n".join([
		'[Notation "%s"]' % version, #1
		'[Visibility "public"]', #2
		'[Coverage "public-observations"]', #3
		'[Started "2026-12-22T10:00:00Z"]', #4
		'[Match "m1"]', #5
		'[Game 1]', #6
		'[Player.P1 "Alice"]', #7
		'[Player.P2 "Bob"]', #8
		'', #9
		'1 state {"turn":1,"step":"main1","active":1,"players":[%s,%s],"objects":[%s],"stack":[],"combat":{"attackers":[],"blocks":[]}}' % [SEAT, SEAT, BEAR], #10
		'2 state {"objects":[%s],%s}' % [BOLT, STACKED], #11
		'3 cast {"player":"P2","object":"o2"}', #12
		'4 damage {"amount":3,"source":"o2","target":"o1"}', #13
		'5 state {"removed":["o1","o2"],"objects":[%s,%s],"stack":[]}' % [DEAD_BEAR, DEAD_BOLT], #14
		'6 die {"player":"P1","object":"o1"}', #15
		'7 life {"player":"P2","change":2,"cause":"gain"}', #16
		'8 result {"result":"0-1","ended":"2026-12-22T10:05:00Z"}', #17
	]) + "\n"


## The same game as MPN/0.2 wrote it: `poison`, no `was`, no `order`, no
## `life` event.
static func good_0_2() -> String:
	return good("MPN/0.2").replace(SEAT, OLD_SEAT).replace(',"order":0,"was":"o1"', "") \
		.replace(',"order":0,"was":"o2"', "").replace('7 life {"player":"P2","change":2,"cause":"gain"}\n8 result', "7 result")


## [param text] with [param old] (found exactly once) made [param new].
func _with(old: String, new: String, text := good()) -> String:
	assert_eq(text.count(old), 1, "the case's anchor is unique: " + old)
	return text.replace(old, new)


func _strict(text: String) -> Dictionary:
	return MpnValidator.validate_bytes(text.to_utf8_buffer())


## The problem on [param line] whose reason holds [param words].
func _has(result: Dictionary, line: int, words: String) -> bool:
	for problem: Dictionary in result.problems:
		if int(problem.line) == line and String(problem.reason).contains(words):
			return true
	return false


func _warned(result: Dictionary, line: int, words: String) -> bool:
	for warning: Dictionary in result.warnings:
		if int(warning.line) == line and String(warning.reason).contains(words):
			return true
	return false


## [param text] is refused for [param words] on [param line], and for
## nothing else.
func _refused(text: String, line: int, words: String, what: String) -> void:
	var result := _strict(text)
	assert_false(result.ok, what + ": refused")
	assert_true(_has(result, line, words), "%s: line %d says \"%s\" — got: %s" % [what, line, words, MpnValidator.describe(result, 5)])
	assert_eq((result.problems as Array).size(), 1, "%s: that one problem only — got: %s" % [what, MpnValidator.describe(result, 5)])


func _passes(text: String, what: String) -> void:
	var result := _strict(text)
	assert_true(result.ok, "%s: %s" % [what, MpnValidator.describe(result, 5)])
	assert_eq(result.warnings, [], what + ": no warning either")


# ------------------------------------------------------------ the versions --

func test_the_small_0_3_game_passes_and_is_read_as_0_3() -> void:
	var mine := _strict(good())
	assert_true(mine.ok, MpnValidator.describe(mine, 5))
	assert_eq(mine.warnings, [], "no warning either")
	assert_eq(int(mine.events), 8)
	assert_true(mine.finished)
	assert_eq(String(mine.version), "MPN/0.3")


func test_the_same_game_as_0_2_wrote_it_still_passes_as_0_2() -> void:
	var old := _strict(good_0_2())
	assert_true(old.ok, MpnValidator.describe(old, 5))
	assert_eq(String(old.version), "MPN/0.2")
	var older := _strict(good_0_2().replace("MPN/0.2", "MPN/0.1"))
	assert_true(older.ok, MpnValidator.describe(older, 5))
	assert_eq(String(older.version), "MPN/0.1")


func test_a_0_3_record_with_what_0_2_wrote_is_refused_naming_the_0_3_spelling() -> void:
	var poisoned := good().replace(SEAT, '{"life":20,"poison":1,"hand":7,"library":53,"mana":{},"counters":{}}')
	var result := _strict(poisoned)
	assert_false(result.ok)
	assert_true(_has(result, 10, "poison"), MpnValidator.describe(result, 5))
	assert_true(_has(result, 10, "counters"), "the reason names where 0.3 writes poison: " + MpnValidator.describe(result, 5))
	var zoned := _with('"zone":"battlefield"', '"zone":"phased_out"')
	result = _strict(zoned)
	assert_false(result.ok)
	assert_true(_has(result, 10, "phased_out"), MpnValidator.describe(result, 5))
	assert_true(_has(result, 10, "\"battlefield\""), "the reason names the 0.3 spelling: " + MpnValidator.describe(result, 5))


func test_a_0_3_player_row_needs_its_counters() -> void:
	var bare := good().replace(SEAT, '{"life":20,"hand":7,"library":53,"mana":{}}')
	var result := _strict(bare)
	assert_false(result.ok)
	assert_true(_has(result, 10, "P1's counters"), MpnValidator.describe(result, 5))
	assert_true(_has(result, 10, "P2's counters"), MpnValidator.describe(result, 5))


func test_a_0_2_record_with_what_only_0_3_defines_is_refused() -> void:
	var base := good_0_2()
	var cases := [
		["a `was`", '"counters":{}}],"stack":[]}', '"counters":{},"was":"o2"}],"stack":[]}', 14, "no field \"was\""],
		["an `order`", '"counters":{}}],"stack":[]}', '"counters":{},"order":0}],"stack":[]}', 14, "no field \"order\""],
		["a `phased_out` status", '"token":false}', '"token":false,"phased_out":true}', 10, "no field \"phased_out\""],
		["an attachment to a player", '"attached_to":""', '"attached_to":"P2"', 10, "attached_to"],
		["the command zone", '"zone":"stack"', '"zone":"command"', 11, "no zone"],
		["a `life` event", '6 die {"player":"P1","object":"o1"}', '6 life {"player":"P1","change":-1}', 15, "Unknown event kind \"life\""],
	]
	for row: Array in cases:
		var text := _with(String(row[1]), String(row[2]), base)
		var result := _strict(text)
		assert_false(result.ok, "%s in an MPN/0.2 record is refused" % row[0])
		assert_true(_has(result, int(row[3]), String(row[4])), "%s: line %d says \"%s\" — got: %s" % [row[0], row[3], row[4], MpnValidator.describe(result, 5)])
	var countered := base.replace(OLD_SEAT, '{"life":20,"poison":0,"hand":7,"library":53,"mana":{},"counters":{}}')
	var result := _strict(countered)
	assert_false(result.ok, "`counters` on a player in an MPN/0.2 record")
	assert_true(_has(result, 10, "no field \"counters\""), MpnValidator.describe(result, 5))
	assert_true(_has(result, 10, "MPN/0.3"), "the reason says which version has it: " + MpnValidator.describe(result, 5))


func test_a_0_2_record_keeps_its_phased_out_zone_and_its_poison() -> void:
	_passes(_with('"zone":"battlefield"', '"zone":"phased_out"', good_0_2()), "the 0.2 zone")
	_passes(good_0_2().replace('"poison":0', '"poison":3'), "0.2's poison")


# ------------------------------------------------------- a player's counters --

func test_a_players_counters_of_any_kind_pass() -> void:
	_passes(good().replace(SEAT, '{"life":20,"hand":7,"library":53,"mana":{},"counters":{"poison":2,"energy":3,"experience":1}}'), "poison, energy and experience")


func test_a_players_counters_are_an_object_of_counts() -> void:
	var cases := [
		["a list", '"counters":[]', "counters must be an object"],
		["a number", '"counters":2', "counters must be an object"],
		["a negative count", '"counters":{"energy":-1}', "counter \"energy\" must be a count from 0"],
		["a fraction", '"counters":{"energy":1.5}', "counter \"energy\" must be a count from 0"],
		["a word", '"counters":{"energy":"three"}', "counter \"energy\" must be a count from 0"],
	]
	for row: Array in cases:
		var text := good().replace('[%s,%s]' % [SEAT, SEAT], '[%s,%s]' % [SEAT.replace('"counters":{}', String(row[1])), SEAT])
		_refused(text, 10, String(row[2]), String(row[0]))


# ----------------------------------------------------------------- phasing --

func test_phasing_is_a_status_of_a_battlefield_row() -> void:
	_passes(_with('"token":false}', '"token":false,"phased_out":true}'), "phased out, still on the battlefield")
	_passes(_with('"token":false}', '"token":false,"phased_out":false}'), "said to be in phase")
	_refused(_with('"token":false}', '"token":false,"phased_out":1}'), 10, "phased_out must be true or false", "a number")
	_refused(_with('"order":0,"was":"o1"}', '"order":0,"was":"o1","phased_out":true}'), 14,
		"phased out, but not on the battlefield", "a phased-out card in a graveyard")


func test_a_phased_out_attacker_is_warned_about() -> void:
	var text := _with('"token":false}', '"token":false,"phased_out":true}')
	text = _with('"combat":{"attackers":[],"blocks":[]}}', '"combat":{"attackers":["o1"],"blocks":[]}}', text)
	var result := _strict(text)
	assert_true(result.ok, "a warning, not a problem: " + MpnValidator.describe(result, 5))
	assert_true(_warned(result, 10, "phased out"), str(result.warnings))


# --------------------------------------------------- attachments and zones --

func test_an_attachment_names_an_object_a_player_or_nothing() -> void:
	_passes(_with('"attached_to":""', '"attached_to":"P2"'), "attached to a player")
	_passes(_with('"attached_to":""', '"attached_to":"P1"'), "attached to the other player")
	_refused(_with('"attached_to":""', '"attached_to":"P3"'), 10, "attached_to is a handle, \"P1\", \"P2\" or \"\"", "a third player")
	_refused(_with('"attached_to":""', '"attached_to":2'), 10, "attached_to is a handle, \"P1\", \"P2\" or \"\"", "a number")


func test_the_command_zone_is_a_zone() -> void:
	var emblem := '{"id":"o5","name":"Emblem","zone":"command","owner":0,"controller":0,"power":0,"toughness":0,"damage":0,"tapped":false,"face_down":false,"creature":false,"counters":{}}'
	_passes(_with('"objects":[%s,%s],"stack":[]}' % [DEAD_BEAR, DEAD_BOLT], '"objects":[%s,%s,%s],"stack":[]}' % [DEAD_BEAR, DEAD_BOLT, emblem]), "an object in the command zone")
	_refused(_with('"zone":"stack"', '"zone":"sideboard"'), 11, "is in no zone", "a zone no version has")


# ------------------------------------------------------------------- order --

const SECOND := '{"id":"o5","name":"Forest","zone":"graveyard","owner":0,"controller":0,"power":0,"toughness":0,"damage":0,"tapped":false,"face_down":false,"creature":false,"counters":{}%s}'


func _two_in_a_graveyard(extra: String) -> String:
	return _with('"objects":[%s,%s],"stack":[]}' % [DEAD_BEAR, DEAD_BOLT],
		'"objects":[%s,%s,%s],"stack":[]}' % [DEAD_BEAR, DEAD_BOLT, SECOND % extra])


func test_a_pile_is_ordered_bottom_to_top_with_gaps() -> void:
	_passes(_two_in_a_graveyard(',"order":7'), "a gap in the order")
	_passes(_two_in_a_graveyard(',"order":1000000'), "the largest order")
	_passes(good().replace(',"order":0', ""), "piles of unreported order")


func test_an_order_is_a_whole_number_from_0() -> void:
	for bad: String in ['-1', '1.5', '"top"', 'true', '1000001']:
		_refused(_two_in_a_graveyard(',"order":%s' % bad), 14, "order must be a whole number from 0 to 1,000,000", "order " + bad)


func test_two_cards_of_one_pile_never_share_an_order() -> void:
	_refused(_two_in_a_graveyard(',"order":0'), 14, "o5 and o3 have the same order 0", "the same order twice in P1's graveyard")
	# The two players' graveyards are two piles: Bears and Bolt both lie at 0.


func test_a_pile_is_ordered_whole_or_not_at_all() -> void:
	_refused(_two_in_a_graveyard(""), 14, "some cards of P1's graveyard have an order and some have none", "one card without its order")


func test_no_order_where_a_pile_has_none() -> void:
	_refused(_with('"token":false}', '"token":false,"order":0}'), 10, "order: a battlefield row has none", "the battlefield")
	_refused(_with('"counters":{}}],"stack":[{', '"counters":{},"order":0}],"stack":[{'), 11, "order: a stack row has none", "the stack")
	for hidden: String in ["hand", "library"]:
		var shown := '{"id":"o5","name":"Forest","zone":"%s","owner":0,"controller":0,"power":0,"toughness":0,"damage":0,"tapped":false,"face_down":false,"creature":false,"counters":{},"order":0}' % hidden
		_refused(_with('"objects":[%s],"stack":[],"combat"' % BEAR, '"objects":[%s,%s],"stack":[],"combat"' % [BEAR, shown]),
			10, "order: a %s row has none" % hidden, "a shown card in a " + hidden)


func test_an_order_freed_by_a_card_that_left_may_be_used_again() -> void:
	# The Bears leave the graveyard (exiled, followed by `was`); a Forest
	# takes order 0 in the same pile.
	var gone := '{"id":"o6","name":"Grizzly Bears","zone":"exile","owner":0,"controller":0,"power":2,"toughness":2,"damage":0,"tapped":false,"face_down":false,"creature":true,"counters":{},"was":"o3"}'
	var text := _with('6 die {"player":"P1","object":"o1"}',
		'6 state {"removed":["o3"],"objects":[%s,%s]}' % [gone, SECOND % ',"order":0'])
	_passes(text, "an order used again once its card has left")


# --------------------------------------------------------------------- was --

func test_a_card_is_followed_through_a_handle_removed_earlier() -> void:
	# The Bolt leaves the stack as it resolves (line 13 here) and lands in
	# the graveyard a record later: its `was` names a handle removed by an
	# earlier patch.
	var text := _with('4 damage {"amount":3,"source":"o2","target":"o1"}', '4 state {"removed":["o2"],"stack":[]}')
	text = _with('"removed":["o1","o2"]', '"removed":["o1"]', text)
	_passes(text, "a spell followed from the stack to its graveyard")


func test_was_names_a_handle() -> void:
	for bad: String in ['"P1"', '"s1"', '""', '7', '"o0"']:
		_refused(_with('"was":"o2"', '"was":%s' % bad), 14, "was is an object handle", "was " + bad)


func test_was_is_never_the_rows_own_handle() -> void:
	_refused(_with('"was":"o2"', '"was":"o4"'), 14, "o4's was names o4 itself", "its own handle")


func test_was_names_a_handle_that_has_been_public() -> void:
	_refused(_with('"was":"o2"', '"was":"o9"'), 14, "o4's was names o9, which has not been public in this record", "a handle never seen")
	# One first seen in this same patch is no earlier object either.
	_refused(_with('"was":"o2"', '"was":"o3"'), 14, "o4's was names o3, which is on the table", "a handle of the same patch")


func test_was_names_a_handle_that_is_no_longer_on_the_table() -> void:
	_refused(_with('"removed":["o1","o2"]', '"removed":["o1"]'), 14, "o4's was names o2, which is on the table", "a handle still live")


func test_no_two_objects_were_the_same_one() -> void:
	_refused(_with('"was":"o2"', '"was":"o1"'), 14, "o4's was names o1, as o3's does", "one handle named twice")


func test_a_row_keeps_its_was() -> void:
	var again := DEAD_BEAR.replace('"damage":0', '"damage":1')
	_passes(_with('6 die {"player":"P1","object":"o1"}', '6 state {"objects":[%s]}' % again), "the row again, with its was")
	_refused(_with('6 die {"player":"P1","object":"o1"}', '6 state {"objects":[%s]}' % again.replace(',"was":"o1"', "")), 15,
		"o3 was o1 on an earlier line: a row keeps its was", "the row again without it")
	# A row that had none cannot gain one later.
	var late := BEAR.replace('"token":false', '"token":false,"was":"o2"')
	var text := _with('"removed":["o1","o2"],"objects":[%s,%s]' % [DEAD_BEAR, DEAD_BOLT], '"removed":["o2"],"objects":[%s]' % late)
	_refused(text, 14, "o1 had no was on an earlier line: a row keeps its was", "a was that comes late")


func test_was_never_crosses_a_hand_or_a_library() -> void:
	for hidden: String in ["hand", "library"]:
		# Into a hidden zone: the Bears go to a shown hand.
		_refused(_with('"zone":"graveyard","owner":0', '"zone":"%s","owner":0' % hidden).replace(',"order":0,"was":"o1"', ',"was":"o1"'), 14,
			"o3 is in a %s: a card is not followed into a hand or a library" % hidden, "into a shown " + hidden)
		# Out of one: the Bolt was shown in a hand before it was cast.
		var shown := BOLT.replace('"id":"o2"', '"id":"o5"').replace('"zone":"stack"', '"zone":"%s"' % hidden)
		var text := _with('"objects":[%s],"stack":[],"combat"' % BEAR, '"objects":[%s,%s],"stack":[],"combat"' % [BEAR, shown])
		text = _with('2 state {"objects":[%s],' % BOLT, '2 state {"removed":["o5"],"objects":[%s],' % BOLT.replace('"counters":{}}', '"counters":{},"was":"o5"}'), text)
		var result := _strict(text)
		assert_false(result.ok, "out of a shown " + hidden)
		assert_true(_has(result, 11, "o2's was names o5, which was in a %s: a card is not followed out of a hand or a library" % hidden), MpnValidator.describe(result, 5))


func test_a_token_was_nothing_and_becomes_nothing() -> void:
	_refused(_with('"order":0,"was":"o1"}', '"order":0,"was":"o1","token":true}'), 14, "o3 is a token: it has no card to follow", "a token with a was")
	_refused(_with('"token":false}', '"token":true}'), 14, "o3's was names o1, a token: it has no card to follow", "a was that names a token")


func test_a_masked_face_down_card_is_never_followed() -> void:
	var masked := '{"id":"o3","name":"Face-down card","zone":"exile","owner":0,"controller":0,"power":0,"toughness":0,"damage":0,"tapped":false,"face_down":true,"creature":false,"counters":{},"was":"o1"}'
	_refused(_with(DEAD_BEAR, masked), 14, "o3 is a masked face-down card: a link would tell what it is", "a masked card with a was")
	# And out of the mask: the face-down exiled card comes back as Bears.
	var text := _with(DEAD_BEAR, masked.replace(',"was":"o1"', ""))
	var back := BEAR.replace('"id":"o1"', '"id":"o6"').replace('"token":false', '"token":false,"was":"o3"')
	text = _with('6 die {"player":"P1","object":"o1"}', '6 state {"removed":["o3"],"objects":[%s]}' % back, text)
	_refused(text, 15, "o6's was names o3, a masked face-down card: a link would tell what it was", "a was that names a masked card")
	# A face-down PERMANENT is no masked card: what it was is shown when it
	# leaves (CR 708.9).
	var morph := BEAR.replace('"name":"Grizzly Bears"', '"name":"Face-down card"').replace('"face_down":false', '"face_down":true')
	_passes(_with(BEAR, morph), "a face-down permanent followed to its graveyard")


# ---------------------------------------------------------------- life ----

func test_a_life_event_says_who_and_how_much() -> void:
	for body: String in ['{"player":"P2","change":2}', '{"player":"P1","change":-3,"cause":"loss"}',
			'{"player":"P1","change":-2,"cause":"payment"}', '{"player":"P1","change":-2,"cause":"drain"}',
			'{"player":"P1","change":4,"cause":"gain","object":"o3"}']:
		_passes(_with('7 life {"player":"P2","change":2,"cause":"gain"}', '7 life ' + body), "life " + body)


func test_a_life_event_that_is_not_whole_is_refused() -> void:
	var cases := [
		['{"change":2}', "A life event needs its player, \"P1\" or \"P2\""],
		['{"player":"P3","change":2}', "A life event's player is \"P1\" or \"P2\""],
		['{"player":"P2"}', "A life event's change must be a whole number other than 0"],
		['{"player":"P2","change":0}', "A life event's change must be a whole number other than 0"],
		['{"player":"P2","change":1.5}', "A life event's change must be a whole number other than 0"],
		['{"player":"P2","change":"2"}', "A life event's change must be a whole number other than 0"],
		['{"player":"P2","change":2,"cause":7}', "A life event's cause is a string"],
		['{"player":"P2","change":2,"total":22}', "A life event has no field \"total\""],
	]
	for row: Array in cases:
		_refused(_with('7 life {"player":"P2","change":2,"cause":"gain"}', '7 life ' + String(row[0])), 16, String(row[1]), "life " + String(row[0]))


func test_a_life_change_past_the_bound_is_a_warning() -> void:
	var result := _strict(_with('"change":2,', '"change":-2000000,'))
	assert_true(result.ok, MpnValidator.describe(result, 5))
	assert_true(_warned(result, 16, "above 1,000,000"), str(result.warnings))


# ------------------------------------------------------------ the examples --

func test_every_shipped_example_passes_and_the_new_broken_ones_do_not() -> void:
	var versions := {}
	for name in DirAccess.get_files_at("res://docs/mpn-examples/"):
		if not name.ends_with(".mpn"):
			continue
		var result := MpnValidator.validate_bytes(FileAccess.get_file_as_bytes("res://docs/mpn-examples/" + name))
		assert_true(result.ok, "%s: %s" % [name, MpnValidator.describe(result)])
		assert_eq(result.warnings, [], name)
		versions[String(result.version)] = int(versions.get(String(result.version), 0)) + 1
	assert_gte(int(versions.get("MPN/0.3", 0)), 5, "the 0.3 examples: a recorded duel and the four written by hand")
	assert_gte(int(versions.get("MPN/0.2", 0)), 1, "the 0.2 game stays")
	assert_gte(int(versions.get("MPN/0.1", 0)), 4, "the 0.1 records stay")
	for name: String in ["poison-in-0.3.mpn", "phased-out-zone-in-0.3.mpn", "was-in-0.2.mpn", "was-still-public.mpn",
			"order-twice-in-a-pile.mpn", "life-without-change.mpn"]:
		var path := "res://docs/mpn-examples/invalid/" + name
		assert_true(FileAccess.file_exists(path), name + " is there")
		var result := MpnValidator.validate_bytes(FileAccess.get_file_as_bytes(path))
		assert_false(result.ok, name + " is refused by the validator")
		assert_eq((result.problems as Array).size(), 1, "%s has the one flaw it is there for: %s" % [name, MpnValidator.describe(result, 5)])
		assert_ne(String(MpnCodec.parse_bytes(FileAccess.get_file_as_bytes(path)).error), "", name + " is refused by the reader")
		assert_true(FileAccess.get_file_as_string(path).begins_with("# INVALID: "), name + " says in its first line what is wrong")
