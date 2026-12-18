extends GutTest
## THE READER'S LIMITS, BOTH WAYS (the bug-fix campaign 2026-12-18, hrec-4):
## every limit the game's own reader enforces ([method MpnCodec.parse_bytes],
## what Open MPN… and Past Games read with) is one the strict validator
## ([method MpnValidator.validate_bytes], what tools/mpn_check.sh says)
## enforces too — so "valid" there is a record the game opens. Each limit
## is tried at its bound (both take it) and one past it (both refuse it).
## A header key over 128 characters was the gap: the validator called it
## valid, the reader said "Invalid metadata."; and an MPN/0.1 record with
## more than 8,192 public objects at once, which the reader refuses as its
## own budget (§10 lets a reader keep one) and the validator passed.
## A payload cannot nest deeper than its schema, so the depth bound is
## tried in a custom header, the one place §3 lets a record carry
## arbitrary JSON.

const PLAYER := '{"life":20,"poison":0,"hand":7,"library":53,"mana":{"G":1}}'
const BEAR := '{"id":"o1","name":"Grizzly Bears","zone":"battlefield","owner":0,"controller":0,"power":2,"toughness":2,"damage":0,"tapped":false,"face_down":false,"creature":true,"counters":{"+1/+1":1}}'


## A small record: the headers, [param extra] headers after them, the
## initial state (with [param initial] for its default), then [param events]
## numbered from 2.
static func record(extra: Array = [], events: Array = [], initial := "") -> String:
	var lines := PackedStringArray([
		'[Notation "MPN/0.2"]', '[Visibility "public"]', '[Coverage "public-observations"]',
		'[Started "2026-12-18T10:00:00Z"]', '[Match "m1"]', '[Game 1]',
		'[Player.P1 "Alice"]', '[Player.P2 "Bob"]'])
	lines.append_array(PackedStringArray(extra))
	lines.append("")
	lines.append("1 state " + (initial if initial != "" else
		'{"turn":1,"step":"main1","active":0,"players":[%s,%s],"objects":[%s],"stack":[],"combat":{"attackers":[],"blocks":[]}}' % [PLAYER, PLAYER, BEAR]))
	var serial := 2
	for event in events:
		lines.append("%d %s" % [serial, event])
		serial += 1
	return "\n".join(lines) + "\n"


## Both readers on [param bytes]: `[reader's error, validator's result]`.
static func both(bytes: PackedByteArray) -> Array:
	return [String(MpnCodec.parse_bytes(bytes).error), MpnValidator.validate_bytes(bytes)]


## [param at] taken by both, [param past] refused by both (the validator
## saying [param words] when given).
func _both_ways(what: String, at: PackedByteArray, past: PackedByteArray, words := "") -> void:
	var inside := both(at)
	assert_eq(inside[0], "", "%s at its bound: the game's reader takes it" % what)
	assert_true(bool(inside[1].ok), "%s at its bound: the validator takes it too; got: %s" % [what, MpnValidator.describe(inside[1], 2)])
	var outside := both(past)
	assert_ne(outside[0], "", "%s past its bound: the game's reader refuses it" % what)
	assert_false(bool(outside[1].ok), "%s past its bound: the validator refuses it too (the reader said: %s)" % [what, outside[0]])
	if words != "" and not bool(outside[1].ok):
		assert_string_contains(MpnValidator.describe(outside[1], 5), words, what)


func _text_ways(what: String, at: String, past: String, words := "") -> void:
	_both_ways(what, at.to_utf8_buffer(), past.to_utf8_buffer(), words)


func test_the_base_record_is_valid_to_both() -> void:
	var said := both(record().to_utf8_buffer())
	assert_eq(said[0], "")
	assert_true(bool(said[1].ok), MpnValidator.describe(said[1]))
	assert_eq(said[1].warnings, [])


# ------------------------------------------------------------ headers --

func test_a_header_key_of_128_characters_and_one_more() -> void:
	# The hrec-4 gap: "valid MPN/0.2 record" from the validator, "Invalid
	# metadata." from Open MPN….
	var key := "X" + "k".repeat(127)
	_text_ways("a header key", record(["[%s 1]" % key]), record(["[%sk 1]" % key]),
		"is longer than 128 characters")


func test_a_header_value_s_string_entries_keys_depth_and_numbers() -> void:
	# Strings by code points, not bytes: "é" is two bytes.
	_text_ways("a header string", record(['[X.Text "%s"]' % "é".repeat(8192)]),
		record(['[X.Text "%s"]' % "é".repeat(8193)]), "longer than 8,192 characters")
	_text_ways("a header list", record(["[X.List [%s]]" % ",".join(PackedStringArray(_zeros(4096)))]),
		record(["[X.List [%s]]" % ",".join(PackedStringArray(_zeros(4097)))]), "more than 4,096 entries")
	_text_ways("a header object's key", record(['[X.Map {"%s":1}]' % "k".repeat(128)]),
		record(['[X.Map {"%s":1}]' % "k".repeat(129)]), "key longer than 128 characters")
	# The header map is the root: a value's scalar 12 edges below it is the
	# deepest a value may reach — eleven lists around it.
	_text_ways("a header's depth", record(["[X.Deep %s1%s]" % ["[".repeat(11), "]".repeat(11)]]),
		record(["[X.Deep %s1%s]" % ["[".repeat(12), "]".repeat(12)]]), "nested more than 12 levels deep")


func test_a_number_past_a_double_is_refused_by_both() -> void:
	_text_ways("a header number", record(["[X.Big 1e308]"]), record(["[X.Big 1e309]"]),
		"too large to be finite")


func test_4096_headers_and_one_more() -> void:
	var at: Array = []
	for n in 4096 - 8:
		at.append("[X.H%d %d]" % [n, n])
	var past := at.duplicate()
	past.append("[X.Last 1]")
	_text_ways("the header count", record(at), record(past), "more than 4,096 headers")


# ------------------------------------------------------------- events --

func test_an_event_s_string_list_and_key() -> void:
	_text_ways("a comment's text", record([], ['comment {"text":"%s"}' % "é".repeat(8192)]),
		record([], ['comment {"text":"%s"}' % "é".repeat(8193)]), "longer than 8,192 characters")
	var names := PackedStringArray()
	for n in 4097:
		names.append('"Forest"')
	_text_ways("a reveal's list", record([], ['reveal {"player":"P1","cards":[%s]}' % ",".join(names.slice(0, 4096))]),
		record([], ['reveal {"player":"P1","cards":[%s]}' % ",".join(names)]), "more than 4,096 entries")
	_text_ways("a counter's name", record([], [], _initial_with('"+1/+1"', '"%s"' % "c".repeat(128))),
		record([], [], _initial_with('"+1/+1"', '"%s"' % "c".repeat(129))), "key longer than 128 characters")


func test_the_state_integers_bounds() -> void:
	for case: Array in [
		["the turn", '"turn":1,', '"turn":1000000,', '"turn":1000001,'],
		["the active seat", '"active":0,', '"active":1,', '"active":2,'],
		["a life", '"life":20,', '"life":-1000000,', '"life":-1000001,'],
		["a hand", '"hand":7,', '"hand":1000000,', '"hand":1000001,'],
		["a library", '"library":53,', '"library":1000000,', '"library":1000001,'],
		["a poison count", '"poison":0,', '"poison":1000000,', '"poison":1000001,'],
		["a mana count", '"G":1', '"G":1000000', '"G":1000001'],
		["a power", '"power":2,', '"power":-1000000,', '"power":-1000001,'],
		["a toughness", '"toughness":2,', '"toughness":1000000,', '"toughness":1000001,'],
		["marked damage", '"damage":0,', '"damage":1000000,', '"damage":1000001,'],
		["an owner", '"owner":0,', '"owner":1,', '"owner":2,'],
	]:
		_text_ways(case[0], record([], [], _initial_with(case[1], case[2])),
			record([], [], _initial_with(case[1], case[3])))


func test_8192_public_objects_and_one_more_in_both_versions() -> void:
	# MPN/0.2's bound (§10) — and in an MPN/0.1 record the game's reader
	# keeps it as its own budget, so the validator does too and says so.
	var rows := PackedStringArray()
	for n in range(2, 8195):
		rows.append(BEAR.replace('"o1"', '"o%d"' % n))
	var at := record([], ['state {"objects":[%s]}' % ",".join(rows.slice(0, 4096)),
		'state {"objects":[%s]}' % ",".join(rows.slice(4096, 8191))])
	var past := record([], ['state {"objects":[%s]}' % ",".join(rows.slice(0, 4096)),
		'state {"objects":[%s]}' % ",".join(rows.slice(4096, 8192))])
	_text_ways("MPN/0.2's live objects", at, past, "More than 8,192 public objects")
	_text_ways("MPN/0.1's live objects", at.replace('"MPN/0.2"', '"MPN/0.1"'),
		past.replace('"MPN/0.2"', '"MPN/0.1"'), "more than this game reads")


# ---------------------------------------------------- lines and files --

func test_an_event_line_of_1_mib_and_one_byte_more() -> void:
	var at := _reveal_line(MpnCodec.MAX_LINE)
	assert_eq(at.to_utf8_buffer().size(), MpnCodec.MAX_LINE, "the line is exactly 1 MiB")
	_text_ways("an event line", record([], [at.substr(2)]), record([], [_reveal_line(MpnCodec.MAX_LINE + 1).substr(2)]),
		"longer than 1 MiB")


func test_100000_events_and_one_more() -> void:
	var events := PackedStringArray()
	for n in MpnCodec.MAX_RECORDS - 1:
		events.append('comment {"text":"x"}')
	var at := record([], Array(events))
	_text_ways("the event count", at, at + '%d comment {"text":"x"}\n' % (MpnCodec.MAX_RECORDS + 1),
		"more than 100,000 events")


func test_a_file_of_32_mib_and_one_byte_more() -> void:
	var bytes := record().to_utf8_buffer()
	var filler := ("# " + "x".repeat(MpnCodec.MAX_LINE - 3) + "\n").to_utf8_buffer()
	while bytes.size() + filler.size() <= MpnCodec.MAX_BYTES:
		bytes.append_array(filler)
	bytes.append_array(("#" + "y".repeat(MpnCodec.MAX_BYTES - bytes.size() - 2) + "\n").to_utf8_buffer())
	assert_eq(bytes.size(), MpnCodec.MAX_BYTES)
	var past := bytes.duplicate()
	past.append(10)
	_both_ways("the whole file", bytes, past, "larger than 32 MiB")


# ------------------------------------------------------------ helpers --

static func _zeros(count: int) -> Array:
	var out: Array = []
	out.resize(count)
	out.fill("0")
	return out


## The initial state with [param old] (once in it) made [param new].
static func _initial_with(old: String, new: String) -> String:
	var initial := '{"turn":1,"step":"main1","active":0,"players":[%s,%s],"objects":[%s],"stack":[],"combat":{"attackers":[],"blocks":[]}}' % [PLAYER, PLAYER, BEAR]
	var at := initial.find(old)
	return initial.substr(0, at) + new + initial.substr(at + old.length())


## `2 reveal {...}` exactly [param size] bytes long: names of 8,000
## characters, the last one padded.
static func _reveal_line(size: int) -> String:
	var head := '2 reveal {"player":"P1","cards":['
	var tail := "]}"
	var names := PackedStringArray()
	# Each full name is its 8,000 characters, two quotes and a comma.
	var used := head.length() + tail.length()
	while size - used - 2 > 8192:
		names.append('"%s"' % "n".repeat(8000))
		used += 8003
	names.append('"%s"' % "m".repeat(size - used - 2))
	return head + ",".join(names) + tail
