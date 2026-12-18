extends GutTest
## THE STRICT MPN VALIDATOR (campaign 2026-12-18, builder-065; the owner:
## "do: a strict MPN validator"). Every gap docs/mpn-specification.md §13
## listed under "Known differences from a full strict validator" has a
## minimal bad record here: the game's own reader ([method MpnCodec.parse])
## still reads it — it is lenient on purpose, so a player's older records
## keep opening — and [method MpnValidator.validate_bytes] refuses it, on
## the right line, with its reason. The shipped examples pass; the broken
## ones in mpn-examples/invalid/ are refused by both.

const EXAMPLES := "res://docs/mpn-examples/"
const PLAYER := '{"life":20,"poison":0,"hand":7,"library":53,"mana":{}}'
const BEAR := '{"id":"o1","name":"Grizzly Bears","zone":"battlefield","owner":0,"controller":0,"power":2,"toughness":2,"damage":1,"tapped":false,"face_down":false,"creature":true,"counters":{"+1/+1":1},"attached_to":"","token":false,"types":["Creature"],"subtypes":["Bear"],"keywords":[]}'
const BOLT := '{"id":"o2","name":"Lightning Bolt","zone":"stack","owner":1,"controller":1,"power":0,"toughness":0,"damage":0,"tapped":false,"face_down":false,"creature":false,"counters":{},"rules_text":"Lightning Bolt deals 3 damage to any target."}'
const DEAD_BEAR := '{"id":"o3","name":"Grizzly Bears","zone":"graveyard","owner":0,"controller":0,"power":2,"toughness":2,"damage":0,"tapped":false,"face_down":false,"creature":true,"counters":{}}'
const DEAD_BOLT := '{"id":"o4","name":"Lightning Bolt","zone":"graveyard","owner":1,"controller":1,"power":0,"toughness":0,"damage":0,"tapped":false,"face_down":false,"creature":false,"counters":{}}'


## A small whole game, one line a record (line numbers in the comments):
## a Bolt from P2 kills P1's Bears, P2 wins.
static func good() -> String:
	return "\n".join([
		'[Notation "MPN/0.2"]', #1
		'[Visibility "public"]', #2
		'[Coverage "public-observations"]', #3
		'[Started "2026-12-18T10:00:00Z"]', #4
		'[Match "m1"]', #5
		'[Game 1]', #6
		'[Player.P1 "Alice"]', #7
		'[Player.P2 "Bob"]', #8
		'', #9
		'1 state {"turn":1,"step":"main1","active":1,"players":[%s,%s],"objects":[%s],"stack":[],"combat":{"attackers":[],"blocks":[]}}' % [PLAYER, PLAYER, BEAR], #10
		'2 state {"objects":[%s],"stack":[{"id":"s1","kind":"spell","controller":1,"source":"o2","name":"Lightning Bolt","targets":[{"object":"o1","amount":1}]}]}' % BOLT, #11
		'3 cast {"player":"P2","object":"o2"}', #12
		'4 damage {"amount":3,"source":"o2","target":"o1"}', #13
		'5 state {"removed":["o1","o2"],"objects":[%s,%s],"stack":[]}' % [DEAD_BEAR, DEAD_BOLT], #14
		'6 die {"player":"P1","object":"o1"}', #15
		'7 result {"result":"0-1","ended":"2026-12-18T10:05:00Z"}', #16
	]) + "\n"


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


func test_the_small_game_and_every_shipped_example_pass() -> void:
	var mine := _strict(good())
	assert_true(mine.ok, MpnValidator.describe(mine))
	assert_eq(mine.warnings, [], "no warning either")
	assert_eq(int(mine.events), 7)
	assert_true(mine.finished)
	assert_eq(String(mine.version), "MPN/0.2")
	var versions := {}
	for name in DirAccess.get_files_at(EXAMPLES):
		if not name.ends_with(".mpn"):
			continue
		var result := MpnValidator.validate_bytes(FileAccess.get_file_as_bytes(EXAMPLES + name))
		assert_true(result.ok, "%s: %s" % [name, MpnValidator.describe(result)])
		assert_eq(result.warnings, [], name)
		versions[String(result.version)] = true
	assert_true(versions.has("MPN/0.1") and versions.has("MPN/0.2"), "both versions, each by its own meanings")


func test_every_invalid_example_is_refused_strictly_too() -> void:
	var refused := 0
	for name in DirAccess.get_files_at(EXAMPLES + "invalid/"):
		if not name.ends_with(".mpn"):
			continue
		var result := MpnValidator.validate_bytes(FileAccess.get_file_as_bytes(EXAMPLES + "invalid/" + name))
		assert_false(result.ok, name)
		refused += 1
	assert_gte(refused, 7)
	var newer := MpnValidator.validate_bytes(FileAccess.get_file_as_bytes(EXAMPLES + "invalid/unknown-version.mpn"))
	assert_string_contains(MpnValidator.describe(newer), "MPN/9.9", "an unknown version is named")
	# The example's cut line has a line feed after it: a broken event.
	var example := FileAccess.get_file_as_bytes(EXAMPLES + "invalid/cut-mid-line.mpn")
	assert_eq(MpnValidator.describe(MpnValidator.validate_bytes(example)),
		"Line 19: The data of this close event is not valid JSON.")
	# Without it, as a crash leaves a recording: said as a cut.
	var cut := MpnValidator.validate_bytes(example.slice(0, example.size() - 1))
	assert_eq(MpnValidator.describe(cut), "Line 19: " + MpnValidator.CUT_OFF, "a cut last line is said as one")


## [name, old, new, line, words]: the §13 gaps, each a minimal bad record
## the game's reader reads and the validator refuses.
const GAPS := [
	["a duplicate JSON key", '{"turn":1,', '{"turn":1,"turn":1,', 10, "has the key \"turn\" twice in one object"],
	["a leading zero in a serial", "\n2 state", "\n02 state", 11, "plain digits"],
	["a sign on a serial", "\n2 state", "\n+2 state", 11, "neither a header, an event nor a comment"],
	["two spaces after a serial", "3 cast", "3  cast", 12, "One space goes between"],
	["two spaces after a header key", "[Game 1]", "[Game  1]", 6, "One space goes between a header's key"],
	["a header key that is no plain name", "[Game 1]", "[Ga/me 1]", 6, "not a plain name"],
	["a Started that is no timestamp", '[Started "2026-12-18T10:00:00Z"]', '[Started "18 December 2026"]', 4, "not a timestamp"],
	["a Started on no real day", '[Started "2026-12-18T10:00:00Z"]', '[Started "2026-02-30T10:00:00Z"]', 4, "not a timestamp"],
	["a result's ended that is no timestamp", '"ended":"2026-12-18T10:05:00Z"', '"ended":"later"', 16, "ended is not a timestamp"],
	["an annotation with a field of no kind", '3 cast {"player":"P2","object":"o2"}', '3 cast {"player":"P2","object":"o2","card":"Bolt"}', 12, "A cast event has no field \"card\""],
	["an annotation's player that is no seat", '3 cast {"player":"P2",', '3 cast {"player":"P3",', 12, "player is \"P1\" or \"P2\""],
	["a draw of no cards", '6 die {"player":"P1","object":"o1"}', '6 draw {"player":"P1","count":0}', 15, "A draw's count must be a whole number from 1"],
	["a damage event with no target", '4 damage {"amount":3,"source":"o2","target":"o1"}', '4 damage {"amount":3,"source":"o2"}', 13, "needs its target"],
	["a negative damage amount", '4 damage {"amount":3,', '4 damage {"amount":-3,', 13, "amount must be a whole number from 0"],
	["a result with an actor", '7 result {"result"', '7 result {"player":"P2","result"', 16, "A result event has no field \"player\""],
	["a close with no reason", '7 result {"result":"0-1","ended":"2026-12-18T10:05:00Z"}', '7 close {"why":"stopped"}', 16, "A close needs its reason"],
	["a reveal of no names", '6 die {"player":"P1","object":"o1"}', '6 reveal {"cards":[1]}', 15, "A reveal needs its cards"],
	["an attack with no list", '6 die {"player":"P1","object":"o1"}', '6 attack {"objects":"o1"}', 15, "An attack needs its objects"],
	["an object's token that is no boolean", '"token":false', '"token":"no"', 10, "token must be true or false"],
	["an object's types that are no list", '"types":["Creature"]', '"types":"Creature"', 10, "types must be a list of strings"],
	["an object's attached_to that is no handle", '"attached_to":""', '"attached_to":"Grizzly"', 10, "attached_to is a handle"],
	["an object's rules_text that is no string", '"rules_text":"Lightning Bolt deals 3 damage to any target."', '"rules_text":5', 11, "rules_text must be a string"],
	["a stack item of no kind", '"kind":"spell"', '"kind":"sorcery"', 11, "kind is spell, ability or trigger"],
	["a stack item's controller that is no seat", '"kind":"spell","controller":1', '"kind":"spell","controller":2', 11, "controller is seat 0 or 1"],
	["a negative X", '"name":"Lightning Bolt","targets"', '"name":"Lightning Bolt","x":-1,"targets"', 11, "x must be a whole number from 0"],
	["a stack item with a field of no kind", '"name":"Lightning Bolt","targets"', '"name":"Lightning Bolt","cost":"R","targets"', 11, "has no field \"cost\""],
	["a target with two selectors", '{"object":"o1","amount":1}', '{"object":"o1","player":"P1","amount":1}', 11, "exactly one of player, object, stack or damage"],
	["a damage target that is not pending", '{"object":"o1","amount":1}', '{"damage":"now","amount":1}', 11, "is \"pending\""],
	["a combat with a field of no kind", '"combat":{"attackers":[],"blocks":[]}}', '"combat":{"attackers":[],"blocks":[],"band":[]}}', 10, "The combat has no field \"band\""],
	["a negative counter", '"counters":{"+1/+1":1}', '"counters":{"+1/+1":-1}', 10, "counter \"+1/+1\" must be a count from 0"],
	["a counter that is no whole number", '"counters":{"+1/+1":1}', '"counters":{"+1/+1":1.5}', 10, "counter \"+1/+1\" must be a count from 0"],
	["negative marked damage", '"damage":1', '"damage":-1', 10, "has negative marked damage"],
	["an event naming a handle never public", '3 cast {"player":"P2","object":"o2"}', '3 cast {"player":"P2","object":"o9"}', 12, "o9 has not been public"],
	["a target naming a handle never public", '{"object":"o1","amount":1}', '{"object":"o8","amount":1}', 11, "o8 has not been public"],
	["a stack source never public", '"controller":1,"source":"o2"', '"controller":1,"source":"o7"', 11, "o7 has not been public"],
	["a combat naming a handle never public", '"combat":{"attackers":[],"blocks":[]}}', '"combat":{"attackers":["o5"],"blocks":[]}}', 10, "o5, which has not been public"],
	["an attachment to a handle never public", '"attached_to":""', '"attached_to":"o6"', 10, "o6, which has not been public"],
	["a handle removed and upserted in one patch", '"removed":["o1","o2"]', '"removed":["o1","o2","o3"]', 14, "o3 is both removed and listed"],
	["a handle removed twice in one patch", '"removed":["o1","o2"]', '"removed":["o1","o2","o1"]', 14, "o1 is removed twice"],
	["a stack handle twice on one stack", '"targets":[{"object":"o1","amount":1}]}]', '"targets":[{"object":"o1","amount":1}]},{"id":"s1","name":"Ability","targets":[]}]', 11, "s1 is on the stack twice"],
	["an initial state that removes", '1 state {"turn":1,', '1 state {"removed":["o7"],"turn":1,', 10, "The initial state removes nothing"],
	["a comma before a closing bracket", '"blocks":[]}}', '"blocks":[],}}', 10, "comma before a closing bracket"],
	["a number with a leading zero", '{"turn":1,', '{"turn":01,', 10, "holds \"01\""],
	["a raw tab in a string", '[Player.P1 "Alice"]', '[Player.P1 "Al\tice"]', 7, "raw control character"],
	["a Game of no positive number", "[Game 1]", "[Game 0]", 6, "Game must be a positive whole number"],
	["RulesOptions of no switches", "[Game 1]", '[Game 1]\n[RulesOptions {"mana_burn":1}]', 7, "must be true or false"],
	["a CardPool of no names", "[Game 1]", "[Game 1]\n[CardPool [1]]", 7, "CardPool must be a list of strings"],
]


func test_each_gap_is_read_by_the_reader_and_refused_by_the_validator() -> void:
	for case: Array in GAPS:
		var text := _with(case[1], case[2])
		assert_eq(String(MpnCodec.parse(text).error), "", "the game's reader takes %s" % case[0])
		var result := _strict(text)
		assert_false(result.ok, "the validator refuses %s" % case[0])
		assert_true(_has(result, case[3], case[4]),
			"%s: line %d says \"%s\"; got: %s" % [case[0], case[3], case[4], MpnValidator.describe(result, 5)])


func test_a_handle_used_again_after_its_removal_is_refused() -> void:
	var text := _with('6 die {"player":"P1","object":"o1"}', "6 state {\"objects\":[%s]}" % BEAR)
	assert_eq(String(MpnCodec.parse(text).error), "")
	assert_true(_has(_strict(text), 15, "o1 was removed on an earlier line: a handle is never used again"))


func test_a_stack_handle_that_comes_back_is_refused() -> void:
	var text := _with('6 die {"player":"P1","object":"o1"}', '6 state {"stack":[{"id":"s1","name":"Lightning Bolt","targets":[]}]}')
	assert_eq(String(MpnCodec.parse(text).error), "")
	assert_true(_has(_strict(text), 15, "s1 left the stack on an earlier line"))


func test_a_leading_byte_order_mark_is_refused() -> void:
	var bytes := PackedByteArray([0xEF, 0xBB, 0xBF])
	bytes.append_array(good().to_utf8_buffer())
	assert_eq(String(MpnCodec.parse_bytes(bytes).error), "", "the reader passes over it")
	var result := MpnValidator.validate_bytes(bytes)
	assert_false(result.ok)
	assert_true(_has(result, 1, "byte-order mark"))
	assert_eq((result.problems as Array).size(), 1, "and nothing else is wrong")


func test_the_line_bound_counts_every_line_before_anything_is_skipped() -> void:
	# A comment line one byte past 1 MiB: the reader skips comments before
	# it measures, the validator measures first (spec §10).
	var long := "# " + "x".repeat(MpnCodec.MAX_LINE - 1)
	var text := _with("[Game 1]\n", "[Game 1]\n" + long + "\n")
	assert_eq(String(MpnCodec.parse(text).error), "")
	assert_true(_has(_strict(text), 7, "longer than 1 MiB"))
	# Spaces after a line count too: the reader trims before it measures.
	var record := _with("[Game 1]\n", "[Game 1]\n# " + "y".repeat(MpnCodec.MAX_LINE - 10) + "\n")
	var padded := record.replace("y\n", "y" + " ".repeat(20) + "\n")
	assert_true(_has(_strict(padded), 7, "longer than 1 MiB"), "measured with its spaces")
	assert_true(_strict(record).ok, "just under the bound is fine")


func test_warnings_do_not_fail_a_record() -> void:
	# Spaces around a line: readers may accept them, writers should not.
	var spaced := _strict(_with('3 cast {"player":"P2","object":"o2"}', '  3 cast {"player":"P2","object":"o2"}  '))
	assert_true(spaced.ok, MpnValidator.describe(spaced))
	assert_true(_warned(spaced, 12, "Spaces before or after"))
	# Removing a handle that is not there (spec §7: validators SHOULD warn).
	var absent := _strict(_with('"removed":["o1","o2"]', '"removed":["o1","o2","o9"]'))
	assert_true(absent.ok)
	assert_true(_warned(absent, 14, "o9 is removed, but it is not on the table"))
	# A combat that still names a creature after it left the table (spec
	# §5: SHOULD identify current public objects).
	var stale := _strict(_with('"stack":[{"id":"s1"', '"combat":{"attackers":["o1"],"blocks":[]},"stack":[{"id":"s1"'))
	assert_true(stale.ok)
	assert_true(_warned(stale, 14, "The combat names o1, which is not on the table now"))
	# A new handle numbered below an earlier one (spec §4: increasing counters).
	var lower_text := _with('"id":"o3"', '"id":"o5"')
	lower_text = _with('6 die {"player":"P1","object":"o1"}', "6 state {\"objects\":[%s]}" % DEAD_BEAR, lower_text)
	var lower := _strict(lower_text)
	assert_true(lower.ok, MpnValidator.describe(lower))
	assert_true(_warned(lower, 15, "The new handle o3 is not numbered above every earlier one"))
	# A numeric offset, as a reader SHOULD take it, and fractional seconds.
	var offset := _strict(_with('[Started "2026-12-18T10:00:00Z"]', '[Started "2026-12-18T11:00:00.250+01:00"]'))
	assert_true(offset.ok, MpnValidator.describe(offset))
	assert_eq(offset.warnings, [])


func test_a_nul_byte_and_damaged_utf8_are_said_on_their_line() -> void:
	var bytes := good().to_utf8_buffer()
	var at := good().find("Alice")
	var nul := bytes.duplicate()
	nul[at + 2] = 0
	assert_true(_has(MpnValidator.validate_bytes(nul), 7, "NUL byte"))
	var broken := bytes.duplicate()
	broken[at + 2] = 0xC3
	assert_true(_has(MpnValidator.validate_bytes(broken), 7, "not valid UTF-8"))


func test_every_problem_is_returned_with_its_line_and_said_plainly() -> void:
	var text := _with('"damage":1', '"damage":-1')
	text = _with('3 cast {"player":"P2",', '3 cast {"player":"P3",', text)
	text = _with('"removed":["o1","o2"]', '"removed":["o1","o2","o1"]', text)
	text = _with("\n6 die", "\n06 die", text)
	var result := _strict(text)
	assert_eq((result.problems as Array).size(), 4, MpnValidator.describe(result, 9))
	var lines: Array = []
	for problem: Dictionary in result.problems:
		lines.append(int(problem.line))
	assert_eq(lines, [10, 12, 14, 15], "each where it is, in order")
	assert_eq(MpnValidator.describe(result, 2), "Line 10: The object o1 has negative marked damage.\n"
		+ "Line 12: A cast event's player is \"P1\" or \"P2\".\n… and 2 more problems.")
	var missing := _strict(_with('[Match "m1"]\n', ""))
	assert_eq(MpnValidator.describe(missing), "The required header Match is missing.", "a file's own problem has no line")


func test_the_end_of_the_game_is_kept_in_order() -> void:
	var after_close := _strict(_with('7 result {"result":"0-1","ended":"2026-12-18T10:05:00Z"}',
		'7 close {"reason":"recording-stopped"}\n8 comment {"text":"late"}'))
	assert_true(_has(after_close, 17, "Nothing may follow the close on line 16"))
	var two := _strict(_with('7 result {"result":"0-1","ended":"2026-12-18T10:05:00Z"}',
		'7 result {"result":"0-1"}\n8 result {"result":"1-0"}'))
	assert_true(_has(two, 17, "Only a comment or a close may follow the result on line 16"))


func test_the_live_object_bound_is_0_2s_and_every_problem_is_counted() -> void:
	# 8,193 public objects at once (spec §10): over MPN/0.2's bound. MPN/0.1
	# had none beyond the collections' (§11), but the game's reader keeps
	# 0.2's for it as its own budget, so the validator refuses it too and
	# says why (the bug-fix campaign 2026-12-18, hrec-4).
	var rows := PackedStringArray()
	for n in range(1, 8194):
		rows.append('{"id":"o%d","name":"Forest","zone":"battlefield","owner":0,"controller":0,"power":0,"toughness":0,"damage":0,"tapped":false,"face_down":false,"creature":false,"counters":{}}' % n)
	var text := good().split("\n1 state ")[0] + "\n"
	text += '1 state {"turn":1,"step":"main1","active":0,"players":[%s,%s],"objects":[%s],"stack":[],"combat":{"attackers":[],"blocks":[]}}\n' \
		% [PLAYER, PLAYER, ",".join(rows.slice(0, 4096))]
	text += '2 state {"objects":[%s]}\n' % ",".join(rows.slice(4096, 8192))
	text += '3 state {"objects":[%s]}\n' % rows[8192]
	assert_true(_has(_strict(text), 12, "More than 8,192 public objects"))
	assert_true(_has(_strict(text.replace('"MPN/0.2"', '"MPN/0.1"')), 12, "more than this game reads"),
		"MPN/0.1 had no such bound, but the game's reader keeps one")
	# Every problem is counted past the ones listed.
	var garbage := good() + "x\n".repeat(60)
	var many := _strict(garbage)
	assert_eq((many.problems as Array).size(), MpnValidator.MAX_PROBLEMS)
	assert_eq(int(many.more_problems), 60 - MpnValidator.MAX_PROBLEMS)
	assert_eq(MpnValidator.describe(many, 1), "Line 17: The line is neither a header, an event nor a comment.\n… and 59 more problems.")
