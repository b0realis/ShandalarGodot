class_name MpnValidator
extends RefCounted
## [QoL] THE STRICT MPN VALIDATOR, AND THE REPAIR OF A CUT RECORDING
## (campaign 2026-12-18; the owner: "do: a strict MPN validator; a repair
## tool for a recording cut off by a crash"). docs/mpn-specification.md
## §12 and §13; §10 for the repair.
##
## [method MpnCodec.parse] is the READER. It is lenient where the draft
## lets a reader be (spaces around a line, a byte-order mark, a removal of
## a handle that is not there) and it opens every record this game has
## written since MPN/0.1, so a player's archive keeps opening. This is the
## VALIDATOR ([method validate_bytes]): it holds a file to the draft's
## grammar, its JSON, its schemas and the lifetimes of its handles, and
## returns EVERY problem it finds, each with its physical line (0 for the
## file as a whole) and a short reason — and, apart, the warnings: what
## the draft says a writer SHOULD NOT do. It builds no document: a caller
## that shows the record reads it with [method MpnCodec.parse_bytes] still.
##
## WHERE IT APPLIES: a file from elsewhere — Open MPN… and the browser's
## import ([MpnFiles]), each game of a match file opened there — and the
## command line (tools/mpn_check.sh). Not the list of the player's own
## recordings: those are the game's own output, of every build since
## MPN/0.1, and are read as they always were.
##
## THE REPAIR ([method repair]): a recording cut off by a crash ends in an
## unfinished line. The repair keeps every whole line up to the last one
## that reads and applies, drops the rest, and marks the end with a
## `comment` and `close {"reason":"recording-cut-off"}` — never a result
## (§10). It returns new bytes; the caller writes them to another file.
##
## EACH VERSION BY ITS OWN RULES (MPN/0.3, 2026-12-22). A record is held
## to the version its `Notation` names: an MPN/0.3 record with 0.2's
## `poison` or its `phased_out` zone is refused, with the 0.3 spelling
## said; an MPN/0.1 or 0.2 record with anything only 0.3 defines (`was`,
## `order`, `phased_out` as a status, `counters` on a player, the
## `command` zone, an attachment to a player, a `life` event) is refused as
## a field or a kind that version does not have. What 0.3 adds has rules
## of its own (§4, §5, §6): [method _fold_links] and [method _place].
##
## Node-free (CONTRIBUTING rule 1). Its patterns are built as the script
## loads and only read after.

## The most problems (and, apart, warnings) kept; past it they are counted.
const MAX_PROBLEMS := 50
## The `reason` of the `close` a repair writes.
const CUT_REASON := "recording-cut-off"
## What the last line is said to be when it ends before its JSON does (no
## line feed after it): a recording cut off as it was written.
const CUT_OFF := "The last line ends before its data does: the recording was cut off here."
const NOT_JSON := "is not valid JSON"
## The comment a repair ends a cut recording with, when what it left out
## is the unfinished last line alone.
const CUT_WORDS := "Repaired: the recording was cut off here; its unfinished last line was left out."
## A state integer's bound, and the bound §10 asks writers to keep event
## counts, amounts, X, modes and game numbers within.
const BOUND := 1000000
const STATE_KEYS := ["turn", "step", "active", "players", "objects", "removed", "stack", "combat"]
const INITIAL_KEYS := ["turn", "step", "active", "players", "objects", "stack", "combat"]
const MANA_KEYS := ["W", "U", "B", "R", "G", "C"]
## The zones whose piles may be ordered (§5): a row there may carry `order`.
const PILE_ZONES := ["graveyard", "exile", "ante", "command"]
## What is remembered of a handle's last row, for a later `was` (§4): it was
## in a hand, in a library, a masked face-down card, a token.
const IN_HAND := 1
const IN_LIBRARY := 2
const MASKED := 4
const TOKEN := 8
## What a face-down row leaves out (§4).
const HIDDEN_KEYS := ["definition_set", "printing", "rules_text", "types", "subtypes", "keywords"]
const STACK_KEYS := ["id", "name", "targets", "kind", "controller", "source", "x", "mode"]
const STACK_KINDS := ["spell", "ability", "trigger"]
const SELECTORS := ["player", "object", "stack", "damage"]
const RESULTS := ["1-0", "0-1", "1/2-1/2"]
## The fields of each event kind beyond the common `player` and `object`
## (§6); `result`, `close` and `comment` take no common field.
const EVENT_FIELDS := {"draw": ["count"], "attack": ["objects"], "block": ["attacker", "blocker"],
	"damage": ["amount", "source", "target"], "reveal": ["cards"], "mana_burn": ["amount"],
	"life": ["change", "cause"]}
const END_FIELDS := {"result": ["result", "ended"], "close": ["reason"], "comment": ["text"]}
const STRING_HEADERS := ["RulesProfile", "Format", "Mode", "Recorder"]
const NAME_HEADERS := ["Match", "Player.P1", "Player.P2"]

## A header key (§2): a letter, then letters, digits, ".", "_" or "-".
static var _key_rx := RegEx.create_from_string("^[A-Za-z][A-Za-z0-9._-]*$")
## A serial (§2): a nonzero digit, then digits.
static var _serial_rx := RegEx.create_from_string("^[1-9][0-9]*$")
## A timestamp (§3): UTC `Z` (fractional seconds allowed) or, as a reader
## SHOULD take, a numeric offset.
static var _time_rx := RegEx.create_from_string(
	"^([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}):([0-9]{2}):([0-9]{2})(\\.[0-9]+)?(Z|[+-]([0-9]{2}):([0-9]{2}))$")
## A JSON string exactly as RFC 8259 writes one: no raw control character,
## only JSON's own escapes.
static var _string_rx := RegEx.create_from_string(
	"\"(?:[^\"\\\\\\x00-\\x1f]|\\\\[\"\\\\/bfnrt]|\\\\u[0-9a-fA-F]{4})*\"")
## What may stand outside the strings (each one cut to `~`): brackets,
## colons, commas, spaces and tabs, numbers and the three words.
static var _stray_rx := RegEx.create_from_string("[^\\[\\]{}:,~ \\t0-9A-Za-z+.\\-]")
## A word outside the strings that is neither a JSON number (no leading
## zero, no "+", digits after a point) nor true, false or null — which the
## engine's own JSON reader takes ("01", "1.", "-").
static var _word_rx := RegEx.create_from_string(
	"(?<![0-9A-Za-z+.\\-])(?!(?:true|false|null|-?(?:0|[1-9][0-9]*)(?:\\.[0-9]+)?(?:[eE][+-]?[0-9]+)?)(?![0-9A-Za-z+.\\-]))[0-9A-Za-z+.\\-]+")
## A comma just before a closing bracket, which the engine's reader takes.
static var _comma_rx := RegEx.create_from_string(",[ \\t]*[\\]}]")
## The tokens [method _duplicate_key] walks: a string, or a bracket, a
## comma or a colon.
static var _token_rx := RegEx.create_from_string("\"(?:[^\"\\\\]|\\\\.)*\"|[{}\\[\\],:]")


## THE FILE'S [param bytes], CHECKED STRICTLY. Returns
## [code]{ok, problems, warnings, more_problems, more_warnings, version,
## events, finished}[/code]: `ok` when there is no problem (warnings do not
## fail a file); each problem and warning `{line, reason}`, at most
## [constant MAX_PROBLEMS] of each and the rest counted; `version` the
## Notation read ("" when none is), `events` the numbered records, and
## `finished` whether a result was recorded.
static func validate_bytes(bytes: PackedByteArray) -> Dictionary:
	var ctx := _context()
	if bytes.size() > MpnCodec.MAX_BYTES:
		_problem(ctx, 0, "The file is larger than 32 MiB, the most a record may be.")
		return _result(ctx)
	var start := 0
	if bytes.size() >= 3 and bytes[0] == 0xEF and bytes[1] == 0xBB and bytes[2] == 0xBF:
		_problem(ctx, 1, "The file begins with a byte-order mark; MPN is UTF-8 without one.")
		start = 3
	var number := 0
	while start <= bytes.size() and not ctx.stopped:
		var end := bytes.find(10, start)
		var last := end < 0
		if last:
			end = bytes.size()
		number += 1
		# An empty piece after the last line feed is no line; a piece with
		# no line feed after it is the last line, unended.
		ctx.unended = last
		if end > start or not last:
			_line(ctx, number, bytes.slice(start, end))
		start = end + 1
	_finish(ctx)
	return _result(ctx)


## [method validate_bytes] of the file at [param path]; a file that cannot
## be opened is one problem.
static func validate_file(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		var ctx := _context()
		_problem(ctx, 0, "The file cannot be opened.")
		return _result(ctx)
	if file.get_length() > MpnCodec.MAX_BYTES:
		file.close()
		var ctx := _context()
		_problem(ctx, 0, "The file is larger than 32 MiB, the most a record may be.")
		return _result(ctx)
	var bytes := file.get_buffer(file.get_length())
	file.close()
	return validate_bytes(bytes)


## [param result]'s problems for a person: "Line 14: …" a line, at most
## [param at_most] of them, then "… and N more problems." A problem of
## the whole file (line 0) is said without a line.
static func describe(result: Dictionary, at_most := 3) -> String:
	var problems: Array = result.get("problems", [])
	var lines := PackedStringArray()
	for problem: Dictionary in problems.slice(0, at_most):
		lines.append(said(problem))
	var rest := problems.size() - mini(at_most, problems.size()) + int(result.get("more_problems", 0))
	if rest > 0:
		lines.append("… and %d more problem%s." % [rest, "" if rest == 1 else "s"])
	return "\n".join(lines)


## One problem or warning as a person reads it.
static func said(problem: Dictionary) -> String:
	var line := int(problem.get("line", 0))
	return ("Line %d: %s" % [line, problem.get("reason", "")]) if line > 0 else String(problem.get("reason", ""))


# ---------------------------------------------------------------- lines --

static func _context() -> Dictionary:
	return {"problems": [], "warnings": [], "more_problems": 0, "more_warnings": 0,
		"stopped": false, "unended": false, "headers": {}, "header_lines": {}, "first_event_line": 0,
		"events": 0, "too_many": false, "version": "", "finished": false, "result_line": 0,
		"closed": false, "close_line": 0, "initial": false, "older": false,
		# Handles: on the table now (-> its `attached_to`), ever public,
		# removed; the highest number given; what is attached to each.
		"live": {}, "seen": {}, "retired": {}, "top_object": "", "attached": {},
		# MPN/0.3: each handle's `was` ("" for none) and who names each
		# handle as theirs; what a handle's last row was (IN_HAND …); who
		# is phased out; each live handle's place in a pile, and the piles.
		"links": {}, "was_of": {}, "kinds": {}, "phased": {}, "places": {}, "piles": {},
		# The handles the state at hand phased out ([method _state]).
		"phased_now": [],
		"stack": [], "stack_seen": {}, "stack_retired": {}, "top_stack": "",
		"combat": {"attackers": [], "blocks": []}, "combat_named": {}}


static func _result(ctx: Dictionary) -> Dictionary:
	return {"ok": (ctx.problems as Array).is_empty() and int(ctx.more_problems) == 0,
		"problems": ctx.problems, "warnings": ctx.warnings,
		"more_problems": ctx.more_problems, "more_warnings": ctx.more_warnings,
		"version": ctx.version, "events": ctx.events, "finished": ctx.finished}


static func _problem(ctx: Dictionary, line: int, reason: String) -> void:
	if (ctx.problems as Array).size() < MAX_PROBLEMS:
		(ctx.problems as Array).append({"line": line, "reason": reason})
	else:
		ctx.more_problems = int(ctx.more_problems) + 1


static func _warning(ctx: Dictionary, line: int, reason: String) -> void:
	if (ctx.warnings as Array).size() < MAX_PROBLEMS:
		(ctx.warnings as Array).append({"line": line, "reason": reason})
	else:
		ctx.more_warnings = int(ctx.more_warnings) + 1


## One physical line, its line feed taken off: the line ending, the byte
## bound BEFORE anything is trimmed or skipped (§10: comments count too),
## strict UTF-8, then a header, an event, a comment or a blank line.
static func _line(ctx: Dictionary, number: int, raw: PackedByteArray) -> void:
	if not raw.is_empty() and raw[raw.size() - 1] == 13:
		raw = raw.slice(0, raw.size() - 1)
	if raw.size() > MpnCodec.MAX_LINE:
		_problem(ctx, number, "The line is longer than 1 MiB.")
		_skipped(ctx, raw)
		return
	if raw.has(0):
		_problem(ctx, number, "The line holds a NUL byte.")
		_skipped(ctx, raw)
		return
	var text := raw.get_string_from_utf8()
	if text.to_utf8_buffer() != raw:
		_problem(ctx, number, "The line is not valid UTF-8 text.")
		_skipped(ctx, raw)
		return
	var body := _trimmed(text)
	if body.is_empty() or body.begins_with("#"):
		return
	if body != text:
		_warning(ctx, number, "Spaces before or after the line's text: readers may accept them, writers should not write them.")
	var head := body.unicode_at(0)
	if head == 91: # "["
		_header(ctx, number, body)
	elif head >= 48 and head <= 57:
		_event_line(ctx, number, body)
	else:
		_problem(ctx, number, "The line is neither a header, an event nor a comment.")


## [param text] without the spaces and tabs around it.
static func _trimmed(text: String) -> String:
	var from := 0
	var to := text.length()
	while from < to and text.unicode_at(from) in [32, 9]:
		from += 1
	while to > from and text.unicode_at(to - 1) in [32, 9]:
		to -= 1
	return text.substr(from, to - from)


## A line that could not be read at all: when it begins as an event does,
## its number still counts, so the events after it are not all said to be
## out of order.
static func _skipped(ctx: Dictionary, raw: PackedByteArray) -> void:
	var digits := ""
	for i in mini(raw.size(), 10):
		if raw[i] < 48 or raw[i] > 57:
			if raw[i] == 32 and digits != "":
				ctx.events = int(digits)
			return
		digits += char(raw[i])


static func _header(ctx: Dictionary, number: int, body: String) -> void:
	if int(ctx.first_event_line) > 0:
		_problem(ctx, number, "A header comes after the first event; every header precedes event 1.")
		return
	var space := body.find(" ")
	if not body.ends_with("]") or space < 0:
		_problem(ctx, number, CUT_OFF if ctx.unended else "A header is a key, one space and a JSON value in brackets: [Key value].")
		return
	var key := body.substr(1, space - 1)
	if _key_rx.search(key) == null:
		_problem(ctx, number, "The header key \"%s\" is not a plain name: a letter, then letters, digits, \".\", \"_\" or \"-\"." % _shown(key))
	# The header map is a JSON object (§10: "also applies to the collected
	# header object"), so its keys are bounded as every key is — the game's
	# reader refuses a longer one as "Invalid metadata." (the bug-fix
	# campaign 2026-12-18, hrec-4: the validator called such a file valid).
	elif key.length() > 128:
		_problem(ctx, number, "The header key \"%s\" is longer than 128 characters." % _shown(key))
	var value_text := body.substr(space + 1, body.length() - space - 2)
	if value_text != _trimmed(value_text):
		_problem(ctx, number, "One space goes between a header's key and its value, and none before the closing bracket.")
	if (ctx.headers as Dictionary).has(key):
		_problem(ctx, number, "The header %s appears twice (first on line %d)." % [_shown(key), int(ctx.header_lines[key])])
		return
	var parsed := _json(_trimmed(value_text), 1)
	if String(parsed.reason) != "":
		_problem(ctx, number, "The value of the header %s %s." % [_shown(key), parsed.reason])
	if parsed.value == null and String(parsed.reason) != "":
		return
	ctx.headers[key] = parsed.value
	ctx.header_lines[key] = number
	_header_value(ctx, number, key, parsed.value)


## The headers §3 defines, each of its type.
static func _header_value(ctx: Dictionary, number: int, key: String, value: Variant) -> void:
	match key:
		"Notation":
			if not value is String:
				_problem(ctx, number, "Notation must be a string, such as \"MPN/0.3\".")
		"Visibility":
			if not (value is String and value == "public"):
				_problem(ctx, number, "Visibility must be \"public\".")
		"Coverage":
			if not (value is String and value == MpnCodec.COVERAGE):
				_problem(ctx, number, "Coverage must be \"public-observations\".")
		"Started", "MatchStarted":
			if not _timestamp(value):
				_problem(ctx, number, "%s is not a timestamp such as \"2026-12-18T10:15:00Z\"." % key)
		"Game":
			if not _integer(value, 1, 1 << 53):
				_problem(ctx, number, "Game must be a positive whole number.")
			elif float(value) > BOUND:
				_warning(ctx, number, "Game is above 1,000,000, past the bound writers should keep.")
		"RulesOptions":
			if not value is Dictionary:
				_problem(ctx, number, "RulesOptions must be an object of true/false switches.")
			else:
				for name in value:
					if not value[name] is bool:
						_problem(ctx, number, "The rules switch \"%s\" must be true or false." % _shown(name))
						break
		"CardPool", "Comments":
			if not _strings(value):
				_problem(ctx, number, "%s must be a list of strings." % key)
		_:
			if key in NAME_HEADERS and not (value is String and not String(value).is_empty()):
				_problem(ctx, number, "%s must be a string that is not empty." % key)
			elif key in STRING_HEADERS and not value is String:
				_problem(ctx, number, "%s must be a string." % key)


## The headers, judged once before the first event (they all precede it)
## or at the end of a file that has none: the version first — a record of
## a version this game does not read is not judged by this one's rules.
static func _headers_done(ctx: Dictionary) -> void:
	var headers: Dictionary = ctx.headers
	var notation: Variant = headers.get("Notation")
	if not notation is String or String(notation).strip_edges().is_empty():
		_problem(ctx, 0, "The Notation header is missing: an MPN record names its version first.")
		ctx.stopped = true
		return
	if notation not in MpnCodec.READABLE:
		_problem(ctx, int(ctx.header_lines.get("Notation", 0)), MpnCodec._version_error(notation))
		ctx.stopped = true
		return
	ctx.version = notation
	ctx.older = notation in MpnCodec.OLDER
	for key in ["Visibility", "Coverage", "Started", "Match", "Player.P1", "Player.P2"]:
		if not headers.has(key):
			_problem(ctx, 0, "The required header %s is missing." % key)
	if headers.size() > 4096:
		_problem(ctx, 0, "The record has more than 4,096 headers.")


static func _finish(ctx: Dictionary) -> void:
	if ctx.stopped:
		return
	if int(ctx.first_event_line) == 0:
		_headers_done(ctx)
		if not ctx.stopped:
			_problem(ctx, 0, "The record has no events: event 1 must be the whole initial public state.")


# --------------------------------------------------------------- events --

## `serial SP kind SP json-object` (§2), numbered one by one from 1.
static func _event_line(ctx: Dictionary, number: int, body: String) -> void:
	if int(ctx.first_event_line) == 0:
		ctx.first_event_line = number
		_headers_done(ctx)
		if ctx.stopped:
			return
	var first := body.find(" ")
	var second := body.find(" ", first + 1) if first > 0 else -1
	if first <= 0 or second < 0:
		_problem(ctx, number, CUT_OFF if ctx.unended else "An event is its number, one space, its kind, one space and a JSON object.")
		_skipped(ctx, body.to_utf8_buffer())
		return
	var serial_text := body.substr(0, first)
	var kind := body.substr(first + 1, second - first - 1)
	var payload_text := body.substr(second + 1)
	var expected := int(ctx.events) + 1
	var initial: bool = not ctx.initial
	ctx.initial = true
	if _serial_rx.search(serial_text) == null or serial_text.length() > 9:
		_problem(ctx, number, "The event number \"%s\" is not plain digits from 1, without a sign or a leading zero." % _shown(serial_text))
		ctx.events = expected
	else:
		var serial := int(serial_text)
		if serial != expected:
			_problem(ctx, number, ("Event %d follows event %d: events are numbered one by one." % [serial, expected - 1])
				if expected > 1 else "The first event is numbered %d: events are numbered from 1." % serial)
		ctx.events = serial
	if int(ctx.events) > MpnCodec.MAX_RECORDS and not ctx.too_many:
		_problem(ctx, number, "The record holds more than 100,000 events.")
		ctx.too_many = true
	if kind.is_empty() or payload_text != _trimmed(payload_text):
		_problem(ctx, number, "One space goes between an event's number, its kind and its data.")
		return
	if kind not in MpnCodec.KINDS:
		_problem(ctx, number, "Unknown event kind \"%s\"." % _shown(kind))
		return
	if ctx.older and kind in MpnCodec.NEW_KINDS:
		_problem(ctx, number, "Unknown event kind \"%s\" in %s: %s has it." % [kind, ctx.version, MpnCodec.VERSION])
		return
	_order(ctx, number, kind)
	if initial and kind != "state":
		_problem(ctx, number, "Event 1 must be the initial public state.")
	if not payload_text.begins_with("{"):
		_problem(ctx, number, CUT_OFF if ctx.unended and payload_text.is_empty() else "The data of a %s event must be one JSON object." % kind)
		return
	var parsed := _json(payload_text, 0)
	if String(parsed.reason) != "" and ctx.unended and String(parsed.reason) == NOT_JSON:
		_problem(ctx, number, CUT_OFF)
		return
	if String(parsed.reason) != "":
		_problem(ctx, number, "The data of this %s event %s." % [kind, parsed.reason])
	if not parsed.value is Dictionary:
		if String(parsed.reason) == "":
			_problem(ctx, number, "The data of a %s event must be one JSON object." % kind)
		return
	# Read on with what the engine's reader made of it (a key given twice:
	# the last one), so one problem is not said again on every line after.
	var data: Dictionary = parsed.value
	if kind == "state":
		_state(ctx, number, data, initial)
	else:
		_event(ctx, number, kind, data)


## The end of a game (§6): at most one result; after it only a comment or
## a close; after a close, nothing.
static func _order(ctx: Dictionary, number: int, kind: String) -> void:
	if ctx.closed:
		_problem(ctx, number, "Nothing may follow the close on line %d." % int(ctx.close_line))
	elif ctx.finished and kind not in ["comment", "close"]:
		_problem(ctx, number, "Only a comment or a close may follow the result on line %d." % int(ctx.result_line))
	if kind == "result" and not ctx.finished:
		ctx.finished = true
		ctx.result_line = number
	elif kind == "close" and not ctx.closed:
		ctx.closed = true
		ctx.close_line = number


## A timeline annotation (§6): its own fields and no other, each of its
## type, and every handle it names one that has been public in this record
## (an annotation may name a card that has since left: §5, "Historical
## records retain their old handles").
static func _event(ctx: Dictionary, number: int, kind: String, data: Dictionary) -> void:
	var allowed: Array = END_FIELDS.get(kind, ["player", "object"] + EVENT_FIELDS.get(kind, []))
	for key in data:
		if key not in allowed:
			_problem(ctx, number, "A %s event has no field \"%s\"." % [kind, _shown(key)])
	match kind:
		"result":
			if data.get("result") not in RESULTS:
				_problem(ctx, number, "A result is \"1-0\", \"0-1\" or \"1/2-1/2\".")
			if data.has("ended") and not _timestamp(data.ended):
				_problem(ctx, number, "The result's ended is not a timestamp such as \"2026-12-18T10:15:00Z\".")
			return
		"close":
			if not data.get("reason") is String:
				_problem(ctx, number, "A close needs its reason, a string.")
			return
		"comment":
			if not data.get("text") is String:
				_problem(ctx, number, "A comment needs its text, a string.")
			return
	if data.has("player") and data.player not in ["P1", "P2"]:
		_problem(ctx, number, "A %s event's player is \"P1\" or \"P2\"." % kind)
	if data.has("object"):
		_known(ctx, number, data.object, "object", false)
	match kind:
		"draw":
			_amount(ctx, number, data.get("count"), "A draw's count", 1)
		"mana_burn":
			_amount(ctx, number, data.get("amount"), "A mana_burn's amount", 0)
		"life":
			# Whose life moved and by how much, other than by damage or mana
			# burn (§6); the totals themselves are in the states.
			if not data.has("player"):
				_problem(ctx, number, "A life event needs its player, \"P1\" or \"P2\".")
			var change: Variant = data.get("change")
			if not _integer(change, -(1 << 53), 1 << 53) or float(change) == 0.0:
				_problem(ctx, number, "A life event's change must be a whole number other than 0.")
			elif absf(float(change)) > BOUND:
				_warning(ctx, number, "A life event's change is above 1,000,000, past the bound writers should keep.")
			if data.has("cause") and not data.cause is String:
				_problem(ctx, number, "A life event's cause is a string.")
		"damage":
			_amount(ctx, number, data.get("amount"), "A damage event's amount", 0)
			if not data.has("source"):
				_problem(ctx, number, "A damage event needs its source (a handle, or \"\").")
			else:
				_known(ctx, number, data.source, "source", true)
			var target: Variant = data.get("target")
			if not data.has("target"):
				_problem(ctx, number, "A damage event needs its target (a handle, \"P1\", \"P2\" or \"\").")
			elif not (target is String and target in ["P1", "P2"]):
				_known(ctx, number, target, "target", true)
		"attack":
			if not data.get("objects") is Array:
				_problem(ctx, number, "An attack needs its objects, a list of handles.")
			else:
				for id in data.objects:
					_known(ctx, number, id, "attacker", false)
		"block":
			for key in ["attacker", "blocker"]:
				if not data.has(key):
					_problem(ctx, number, "A block needs its %s (a handle, or \"\")." % key)
				else:
					_known(ctx, number, data[key], key, true)
		"reveal":
			if not _strings(data.get("cards")):
				_problem(ctx, number, "A reveal needs its cards, a list of names.")


## [param value]: an object handle that has been public in this record
## (or "" when [param empty_ok]). A handle never seen was made up (§5:
## "Writers MUST NOT manufacture a never-public ID").
static func _known(ctx: Dictionary, number: int, value: Variant, what: String, empty_ok: bool) -> void:
	if empty_ok and value is String and value == "":
		return
	if not MpnCodec._id(value, "o"):
		_problem(ctx, number, "The %s \"%s\" is not an object handle (o1, o2, …)." % [what, _shown(value)])
	elif not (ctx.seen as Dictionary).has(value):
		_problem(ctx, number, "The %s %s has not been public in this record." % [what, value])


## A count or an amount: a whole number from [param low]; past the bound
## writers keep (§10), a warning.
static func _amount(ctx: Dictionary, number: int, value: Variant, what: String, low: int) -> void:
	if not _integer(value, low, 1 << 53):
		_problem(ctx, number, "%s must be a whole number%s." % [what, " from 1" if low == 1 else " from 0"])
	elif float(value) > BOUND:
		_warning(ctx, number, "%s is above 1,000,000, past the bound writers should keep." % what)


# ---------------------------------------------------------------- state --

## A `state` patch (§5): its sections, each row whole and of its schema,
## then folded in — removals, upserts, the stack — with the lifetimes of
## the handles checked as it goes.
static func _state(ctx: Dictionary, number: int, data: Dictionary, initial: bool) -> void:
	for key in data:
		if key not in STATE_KEYS:
			_problem(ctx, number, "A state has no section \"%s\"." % _shown(key))
	if initial:
		for key in INITIAL_KEYS:
			if not data.has(key):
				_problem(ctx, number, "The initial state lacks its %s section." % key)
		if data.get("removed", []) is Array and not (data.get("removed", []) as Array).is_empty():
			_problem(ctx, number, "The initial state removes nothing: its removed list is empty or absent.")
	if data.has("turn") and not _integer(data.turn, 0, BOUND):
		_problem(ctx, number, "The turn is a whole number from 0 to 1,000,000.")
	if data.has("active") and not _integer(data.active, 0, 1):
		_problem(ctx, number, "The active seat is 0 or 1.")
	if data.has("step") and not data.step is String:
		_problem(ctx, number, "The step is a string.")
	if data.has("players"):
		_players(ctx, number, data.players)
	var rows := _objects(ctx, number, data.get("objects", []) if data.has("objects") else [])
	var removed := _removed(ctx, number, data.get("removed", []) if data.has("removed") else [], rows)
	ctx.phased_now = []
	_fold_objects(ctx, number, rows, removed)
	if data.has("stack"):
		_stack(ctx, number, data.stack)
	if data.has("combat"):
		_combat(ctx, number, data.combat)
		_combat_now(ctx, number)
	else:
		# The combat stands as it was: what this state took off the table
		# or phased out is asked of it. A permanent phasing out after its
		# combat was written went unwarned (campaign 2026-12-22b, bmpn-6:
		# only a state with a combat or a removal looked).
		var gone: Array = removed + (ctx.phased_now as Array)
		if not gone.is_empty():
			_combat_now(ctx, number, gone)


static func _players(ctx: Dictionary, number: int, players: Variant) -> void:
	if not players is Array or (players as Array).size() != 2:
		_problem(ctx, number, "The players section is a list of exactly two rows, P1 then P2.")
		return
	for seat in 2:
		var row: Variant = players[seat]
		var who := "P%d" % (seat + 1)
		if not row is Dictionary:
			_problem(ctx, number, "%s's row is not an object." % who)
			continue
		for key in row:
			if key in (MpnCodec.OLD_PLAYER_KEYS if ctx.older else MpnCodec.PLAYER_KEYS):
				continue
			if key == "poison":
				_problem(ctx, number, "%s's row has no field \"poison\" in %s: poison is written in counters, {\"poison\": %s}." % [who, ctx.version, _shown(row[key])])
			elif key == "counters":
				_problem(ctx, number, "%s's row has no field \"counters\" in %s: %s has it." % [who, ctx.version, MpnCodec.VERSION])
			else:
				_problem(ctx, number, "%s's row has no field \"%s\"." % [who, _shown(key)])
		if not _integer(row.get("life"), -BOUND, BOUND):
			_problem(ctx, number, "%s's life must be a whole number." % who)
		for key in ["hand", "library"]:
			if not _integer(row.get(key), 0, BOUND):
				_problem(ctx, number, "%s's %s must be a count from 0." % [who, key])
		if ctx.older and row.has("poison") and not _integer(row.poison, 0, BOUND):
			_problem(ctx, number, "%s's poison must be a count from 0." % who)
		if not ctx.older:
			if not row.get("counters") is Dictionary:
				_problem(ctx, number, "%s's counters must be an object ({} for none)." % who)
			else:
				for label in row.counters:
					if not _integer(row.counters[label], 0, BOUND):
						_problem(ctx, number, "%s's counter \"%s\" must be a count from 0." % [who, _shown(label)])
		if not row.get("mana") is Dictionary:
			_problem(ctx, number, "%s's mana must be an object such as {\"R\":1}." % who)
		else:
			for key in row.mana:
				if key not in MANA_KEYS:
					_problem(ctx, number, "%s's mana has no color \"%s\" (W, U, B, R, G, C)." % [who, _shown(key)])
				elif not _integer(row.mana[key], 0, BOUND):
					_problem(ctx, number, "%s's %s mana must be a count from 0." % [who, key])


## The patch's object rows, each checked whole (§5's table); the rows whose
## handle is good, to fold in.
static func _objects(ctx: Dictionary, number: int, objects: Variant) -> Array:
	var out: Array = []
	if not objects is Array:
		_problem(ctx, number, "The objects section is a list of object rows.")
		return out
	var ids := {}
	for row: Variant in objects:
		if not row is Dictionary:
			_problem(ctx, number, "An object row is not an object.")
			continue
		var id: Variant = row.get("id")
		if not MpnCodec._id(id, "o"):
			_problem(ctx, number, "An object's id \"%s\" is not an object handle (o1, o2, …)." % _shown(id))
			continue
		if ids.has(id):
			_problem(ctx, number, "The object %s is listed twice in one state." % id)
			continue
		ids[id] = true
		_object_row(ctx, number, id, row)
		out.append(row)
	return out


static func _object_row(ctx: Dictionary, number: int, id: String, row: Dictionary) -> void:
	var older: bool = ctx.older
	for key in row:
		if key in MpnCodec.OLD_OBJECT_KEYS or (not older and key in MpnCodec.NEW_OBJECT_KEYS):
			continue
		if key in MpnCodec.NEW_OBJECT_KEYS:
			_problem(ctx, number, "The object %s has no field \"%s\" in %s: %s has it." % [id, key, ctx.version, MpnCodec.VERSION])
		else:
			_problem(ctx, number, "The object %s has no field \"%s\"." % [id, _shown(key)])
	if not row.get("name") is String:
		_problem(ctx, number, "The object %s needs its name, a string." % id)
	var zone: Variant = row.get("zone")
	if zone not in (MpnCodec.OLD_ZONES if older else MpnCodec.ZONES):
		if not older and zone is String and zone == "phased_out":
			_problem(ctx, number, "The object %s is in zone \"phased_out\": in %s phasing is a status, zone \"battlefield\" with phased_out true." % [id, ctx.version])
		else:
			_problem(ctx, number, "The object %s is in no zone %s has (\"%s\")." % [id, ctx.version, _shown(zone)])
	for key in ["owner", "controller"]:
		if not _integer(row.get(key), 0, 1):
			_problem(ctx, number, "The object %s's %s is seat 0 or 1." % [id, key])
	for key in ["power", "toughness"]:
		if not _integer(row.get(key), -BOUND, BOUND):
			_problem(ctx, number, "The object %s's %s must be a whole number." % [id, key])
	if not _integer(row.get("damage"), -BOUND, BOUND):
		_problem(ctx, number, "The object %s's damage must be a whole number." % id)
	elif float(row.damage) < 0:
		_problem(ctx, number, "The object %s has negative marked damage." % id)
	for key in ["tapped", "face_down", "creature"]:
		if not row.get(key) is bool:
			_problem(ctx, number, "The object %s's %s must be true or false." % [id, key])
	if not row.get("counters") is Dictionary:
		_problem(ctx, number, "The object %s's counters must be an object ({} for none)." % id)
	else:
		for label in row.counters:
			if not _integer(row.counters[label], 0, BOUND):
				_problem(ctx, number, "The object %s's counter \"%s\" must be a count from 0." % [id, _shown(label)])
	if row.has("attached_to") and not (row.attached_to is String and (row.attached_to == "" or MpnCodec._id(row.attached_to, "o")
			or (not older and row.attached_to in ["P1", "P2"]))):
		_problem(ctx, number, ("The object %s's attached_to is a handle or \"\"." if older
			else "The object %s's attached_to is a handle, \"P1\", \"P2\" or \"\".") % id)
	if not older:
		# MPN/0.3 (§5, §4): phasing as a status of a battlefield row; a place
		# in a pile; the handle the card had before.
		if row.has("phased_out"):
			if not row.phased_out is bool:
				_problem(ctx, number, "The object %s's phased_out must be true or false." % id)
			elif row.phased_out and not (zone is String and zone == "battlefield"):
				_problem(ctx, number, "The object %s is phased out, but not on the battlefield: phasing is a status of a permanent." % id)
		if row.has("order"):
			if not _integer(row.order, 0, BOUND):
				_problem(ctx, number, "The object %s's order must be a whole number from 0 to 1,000,000." % id)
			if zone is String and zone in MpnCodec.ZONES and zone not in PILE_ZONES:
				_problem(ctx, number, "The object %s has an order: a %s row has none." % [id, zone])
		if row.has("was") and not MpnCodec._id(row.was, "o"):
			_problem(ctx, number, "The object %s's was is an object handle (o1, o2, …)." % id)
	if row.has("token") and not row.token is bool:
		_problem(ctx, number, "The object %s's token must be true or false." % id)
	for key in ["definition_set", "printing", "rules_text"]:
		if row.has(key) and not row[key] is String:
			_problem(ctx, number, "The object %s's %s must be a string." % [id, key])
	for key in ["types", "subtypes", "keywords"]:
		if row.has(key) and not _strings(row[key]):
			_problem(ctx, number, "The object %s's %s must be a list of strings." % [id, key])
	if row.get("face_down") is bool and row.face_down:
		if row.get("name") != "Face-down card":
			_problem(ctx, number, "The face-down object %s must be named \"Face-down card\"." % id)
		for key in HIDDEN_KEYS:
			if row.has(key):
				_problem(ctx, number, "The face-down object %s shows its %s." % [id, key])


## The patch's `removed` list: handles, each once, none of them also
## upserted by the same patch (§5). The good ones, to fold in.
static func _removed(ctx: Dictionary, number: int, removed: Variant, rows: Array) -> Array:
	var out: Array = []
	if not removed is Array:
		_problem(ctx, number, "The removed section is a list of object handles.")
		return out
	var upserted := {}
	for row: Dictionary in rows:
		upserted[row.id] = true
	var listed := {}
	for id: Variant in removed:
		if not MpnCodec._id(id, "o"):
			_problem(ctx, number, "The removed handle \"%s\" is not an object handle (o1, o2, …)." % _shown(id))
		elif listed.has(id):
			_problem(ctx, number, "The handle %s is removed twice in one state." % id)
		elif upserted.has(id):
			_problem(ctx, number, "The handle %s is both removed and listed in one state." % id)
			listed[id] = true
		else:
			listed[id] = true
			out.append(id)
	return out


## Removals, then upserts, into the table kept here: a removed handle is
## retired for good (§4, "Never reuse retired IDs"), a new one is numbered
## above every earlier one (§4, "increasing positive counters": SHOULD — a
## warning), at most 8,192 are on the table (§10; MPN/0.2), and what a row
## is attached to is on the table (§5: SHOULD — a warning).
static func _fold_objects(ctx: Dictionary, number: int, rows: Array, removed: Array) -> void:
	var live: Dictionary = ctx.live
	var attached: Dictionary = ctx.attached
	var top := String(ctx.top_object)
	for id: String in removed:
		if not live.has(id):
			_warning(ctx, number, "%s is removed, but it is not on the table." % id)
			continue
		_attach(attached, String(live[id]), -1)
		live.erase(id)
		ctx.retired[id] = true
		_unplace(ctx, id)
		(ctx.phased as Dictionary).erase(id)
	var fresh := {}
	for row: Dictionary in rows:
		var id: String = row.id
		if (ctx.retired as Dictionary).has(id):
			_problem(ctx, number, "%s was removed on an earlier line: a handle is never used again." % id)
		elif not (ctx.seen as Dictionary).has(id):
			var digits := id.substr(1)
			if not _above(digits, top):
				_warning(ctx, number, "The new handle %s is not numbered above every earlier one." % id)
			if _above(digits, String(ctx.top_object)):
				ctx.top_object = digits
			ctx.seen[id] = true
			fresh[id] = true
		# An attachment to a player (MPN/0.3) holds no object in play.
		var host: String = row.attached_to if row.get("attached_to") is String and row.attached_to not in ["P1", "P2"] else ""
		if live.has(id):
			_attach(attached, String(live[id]), -1)
		live[id] = host
		_attach(attached, host, 1)
	# MPN/0.1 had no bound of its own beyond the collections' (§11); the
	# game's reader keeps 0.2's for it all the same, as the budget §10 lets
	# a reader keep, and this validator says what that reader will refuse
	# (the bug-fix campaign 2026-12-18, hrec-4: "valid" here is a record
	# the game opens).
	if live.size() > MpnCodec.MAX_LIVE_OBJECTS:
		_problem(ctx, number, "More than 8,192 public objects are on the table at once." if ctx.version != "MPN/0.1"
			else "More than 8,192 public objects are on the table at once: more than this game reads (MPN/0.1 set no such bound).")
	if not ctx.older:
		_place(ctx, number, rows)
		_fold_links(ctx, number, rows, fresh)
	for row: Dictionary in rows:
		var host: Variant = row.get("attached_to", "")
		if host is String and host != "" and MpnCodec._id(host, "o") and not live.has(host):
			if (ctx.seen as Dictionary).has(host):
				_warning(ctx, number, "%s is attached to %s, which is not on the table now." % [row.id, host])
			else:
				_problem(ctx, number, "%s is attached to %s, which has not been public in this record." % [row.id, host])
	for id: String in removed:
		if int(attached.get(id, 0)) > 0:
			_warning(ctx, number, "%s leaves the table while something is still attached to it." % id)


## THE PILES (MPN/0.3 §5, "Ordered zones"). A row in a graveyard, exile,
## ante or the command zone may carry `order`: within one owner's pile,
## ascending `order` is bottom to top. No two live cards of a pile share
## one (gaps are fine: a card that leaves renumbers nothing), and a pile is
## ordered whole or not at all. Kept as the rows come and go: each live
## handle's place ([pile, order]; -1 an order that is no number, -2 none),
## each pile's cards, how many of them are ordered, and who holds each
## order. A row is taken out of its old place before any is put in its new
## one, so two cards may swap orders in one state.
static func _place(ctx: Dictionary, number: int, rows: Array) -> void:
	var piles: Dictionary = ctx.piles
	for row: Dictionary in rows:
		_unplace(ctx, row.id)
	var touched := {}
	for row: Dictionary in rows:
		var zone: Variant = row.get("zone")
		if not (zone is String and zone in PILE_ZONES) or not _integer(row.get("owner"), 0, 1):
			continue
		var key := "%s/%d" % [zone, int(row.owner)]
		if not piles.has(key):
			piles[key] = {"cards": 0, "ordered": 0, "orders": {}, "told": false}
		var pile: Dictionary = piles[key]
		var at := -2
		if row.has("order"):
			at = -1
			pile.ordered = int(pile.ordered) + 1
			if _integer(row.order, 0, BOUND):
				var order := int(row.order)
				if (pile.orders as Dictionary).has(order):
					_problem(ctx, number, "%s and %s have the same order %d in %s." % [row.id, pile.orders[order], order, _pile_words(key)])
				else:
					pile.orders[order] = row.id
					at = order
		pile.cards = int(pile.cards) + 1
		ctx.places[row.id] = [key, at]
		touched[key] = true
	for key: String in touched:
		var pile: Dictionary = piles[key]
		var mixed := int(pile.ordered) > 0 and int(pile.ordered) < int(pile.cards)
		if mixed and not pile.told:
			_problem(ctx, number, "A pile is ordered whole or not at all: some cards of %s have an order and some have none." % _pile_words(key))
		pile.told = mixed


## [param id] leaves its place in its pile, when it has one.
static func _unplace(ctx: Dictionary, id: String) -> void:
	var place: Variant = (ctx.places as Dictionary).get(id)
	if place == null:
		return
	var pile: Dictionary = ctx.piles[place[0]]
	pile.cards = int(pile.cards) - 1
	if int(place[1]) != -2:
		pile.ordered = int(pile.ordered) - 1
	if int(place[1]) >= 0 and (pile.orders as Dictionary).get(int(place[1])) == id:
		(pile.orders as Dictionary).erase(int(place[1]))
	(ctx.places as Dictionary).erase(id)


## "P1's graveyard", from a pile's key ("graveyard/0").
static func _pile_words(key: String) -> String:
	var zone := key.get_slice("/", 0)
	return "P%d's %s" % [int(key.get_slice("/", 1)) + 1, "command zone" if zone == "command" else zone]


## THE LINKS (MPN/0.3 §4, "Following a card"). A row's `was` is the handle
## the same card had as its previous public object. It names a handle that
## has been public and is no longer on the table once the state is folded
## in — removed by this state or by an earlier one (a spell that left the
## stack to resolve) — never the row's own; no two objects were the same
## one; a row keeps its `was` (or its lack of one) on every later upsert,
## as a row is replaced whole. And it never crosses what is hidden: not
## into or out of a hand or a library (even one a rule shows), not for a
## token (no card behind it), not into or out of a masked face-down card
## (the link would tell what it is). [param fresh]: the handles this state
## made public for the first time.
static func _fold_links(ctx: Dictionary, number: int, rows: Array, fresh: Dictionary) -> void:
	var links: Dictionary = ctx.links
	var kinds: Dictionary = ctx.kinds
	for row: Dictionary in rows:
		var id: String = row.id
		var zone: Variant = row.get("zone")
		var kind := 0
		if zone is String and zone == "hand":
			kind |= IN_HAND
		if zone is String and zone == "library":
			kind |= IN_LIBRARY
		if row.get("face_down") is bool and row.face_down and not (zone is String and zone in ["battlefield", "stack"]):
			kind |= MASKED
		if row.get("token") is bool and row.token:
			kind |= TOKEN
		if row.get("phased_out") is bool and row.phased_out:
			if not (ctx.phased as Dictionary).has(id):
				(ctx.phased_now as Array).append(id)
			ctx.phased[id] = true
		else:
			(ctx.phased as Dictionary).erase(id)
		var was: String = row.was if row.get("was") is String else ""
		if not fresh.has(id):
			# The row again: as it was said first.
			var had := String(links.get(id, ""))
			if had != was and (was == "" or MpnCodec._id(was, "o")):
				_problem(ctx, number, ("%s was %s on an earlier line: a row keeps its was." % [id, had]) if had != ""
					else "%s had no was on an earlier line: a row keeps its was." % id)
			_remember(kinds, id, kind)
			continue
		links[id] = was
		_remember(kinds, id, kind)
		if was == "" or not MpnCodec._id(was, "o"):
			continue
		if was == id:
			_problem(ctx, number, "%s's was names %s itself." % [id, id])
		elif kind & TOKEN:
			_problem(ctx, number, "%s is a token: it has no card to follow." % id)
		elif kind & (IN_HAND | IN_LIBRARY):
			_problem(ctx, number, "%s is in a %s: a card is not followed into a hand or a library." % [id, zone])
		elif kind & MASKED:
			_problem(ctx, number, "%s is a masked face-down card: a link would tell what it is." % id)
		elif not (ctx.seen as Dictionary).has(was):
			_problem(ctx, number, "%s's was names %s, which has not been public in this record." % [id, was])
		elif (ctx.live as Dictionary).has(was):
			_problem(ctx, number, "%s's was names %s, which is on the table: was names the object a card was before." % [id, was])
		elif (ctx.was_of as Dictionary).has(was):
			_problem(ctx, number, "%s's was names %s, as %s's does: no two objects were the same one." % [id, was, ctx.was_of[was]])
		else:
			var past := int(kinds.get(was, 0))
			if past & TOKEN:
				_problem(ctx, number, "%s's was names %s, a token: it has no card to follow." % [id, was])
			elif past & (IN_HAND | IN_LIBRARY):
				_problem(ctx, number, "%s's was names %s, which was in a %s: a card is not followed out of a hand or a library." % [id, was, "hand" if past & IN_HAND else "library"])
			elif past & MASKED:
				_problem(ctx, number, "%s's was names %s, a masked face-down card: a link would tell what it was." % [id, was])
			else:
				ctx.was_of[was] = id


## What [param id]'s last row was, kept only when it is something.
static func _remember(kinds: Dictionary, id: String, kind: int) -> void:
	if kind != 0:
		kinds[id] = kind
	else:
		kinds.erase(id)


static func _attach(attached: Dictionary, host: String, by: int) -> void:
	if host == "":
		return
	var count := int(attached.get(host, 0)) + by
	if count > 0:
		attached[host] = count
	else:
		attached.erase(host)


## The stack, replaced whole (§5): rows of their schema, each handle once;
## a stack handle names one stack entry, so one that left never comes back.
static func _stack(ctx: Dictionary, number: int, stack: Variant) -> void:
	if not stack is Array:
		_problem(ctx, number, "The stack section is a list of stack rows.")
		return
	# The handles in order (the stack's), and the same as keys: looked up
	# once a row and once an item of the previous stack, a list made each
	# line of a 4,096-item stack cost 4,096 × 4,096 steps (the bug-fix
	# campaign 2026-12-18, hrec-5: 109 ms a line, about 24 s for a crafted
	# 32 MiB file).
	var ids: Array = []
	var listed := {}
	var top := String(ctx.top_stack)
	for row: Variant in stack:
		if not row is Dictionary:
			_problem(ctx, number, "A stack row is not an object.")
			continue
		var id: Variant = row.get("id")
		if not MpnCodec._id(id, "s"):
			_problem(ctx, number, "A stack item's id \"%s\" is not a stack handle (s1, s2, …)." % _shown(id))
			continue
		if listed.has(id):
			_problem(ctx, number, "The stack handle %s is on the stack twice." % id)
			continue
		listed[id] = true
		ids.append(id)
		if (ctx.stack_retired as Dictionary).has(id):
			_problem(ctx, number, "%s left the stack on an earlier line: a stack handle names one stack entry." % id)
		elif not (ctx.stack_seen as Dictionary).has(id):
			if not _above(String(id).substr(1), top):
				_warning(ctx, number, "The new stack handle %s is not numbered above every earlier one." % id)
			if _above(String(id).substr(1), String(ctx.top_stack)):
				ctx.top_stack = String(id).substr(1)
			ctx.stack_seen[id] = true
	for row: Variant in stack:
		if row is Dictionary and MpnCodec._id(row.get("id"), "s"):
			_stack_row(ctx, number, row)
	for id: Variant in ctx.stack:
		if not listed.has(id):
			ctx.stack_retired[id] = true
	ctx.stack = ids


static func _stack_row(ctx: Dictionary, number: int, row: Dictionary) -> void:
	var id: String = row.id
	for key in row:
		if key not in STACK_KEYS:
			_problem(ctx, number, "The stack item %s has no field \"%s\"." % [id, _shown(key)])
	if not row.get("name") is String:
		_problem(ctx, number, "The stack item %s needs its name, a string." % id)
	if row.has("kind") and row.kind not in STACK_KINDS:
		_problem(ctx, number, "The stack item %s's kind is spell, ability or trigger." % id)
	if row.has("controller") and not _integer(row.controller, 0, 1):
		_problem(ctx, number, "The stack item %s's controller is seat 0 or 1." % id)
	if row.has("source"):
		_known(ctx, number, row.source, "source of " + id, true)
	if row.has("x") and not _integer(row.x, 0, 1 << 53):
		_problem(ctx, number, "The stack item %s's x must be a whole number from 0." % id)
	if row.has("mode") and not _integer(row.mode, -(1 << 53), 1 << 53):
		_problem(ctx, number, "The stack item %s's mode must be a whole number." % id)
	if not row.get("targets") is Array:
		_problem(ctx, number, "The stack item %s needs its targets, a list." % id)
		return
	for target: Variant in row.targets:
		_target(ctx, number, id, target)


## One target (§5): exactly one selector, and an optional amount.
static func _target(ctx: Dictionary, number: int, id: String, target: Variant) -> void:
	if not target is Dictionary:
		_problem(ctx, number, "A target of %s is not an object." % id)
		return
	var selectors := 0
	for key in target:
		if key in SELECTORS:
			selectors += 1
		elif key != "amount":
			_problem(ctx, number, "A target of %s has no field \"%s\"." % [id, _shown(key)])
	if selectors != 1:
		_problem(ctx, number, "A target of %s has exactly one of player, object, stack or damage." % id)
		return
	if target.has("amount") and not _integer(target.amount, 0, 1 << 53):
		_problem(ctx, number, "A target's amount of %s must be a whole number from 0." % id)
	if target.has("player") and target.player not in ["P1", "P2"]:
		_problem(ctx, number, "A player target of %s is \"P1\" or \"P2\"." % id)
	elif target.has("object"):
		_known(ctx, number, target.object, "target of " + id, true)
	elif target.has("stack"):
		var item: Variant = target.stack
		if not (item is String and item == ""):
			if not MpnCodec._id(item, "s"):
				_problem(ctx, number, "A stack target of %s is not a stack handle (s1, s2, …)." % id)
			elif not (ctx.stack_seen as Dictionary).has(item):
				_problem(ctx, number, "The stack target %s of %s has not been on the stack in this record." % [item, id])
	elif target.has("damage") and not (target.damage is String and target.damage == "pending"):
		_problem(ctx, number, "A damage target of %s is \"pending\"." % id)


## The combat, replaced whole (§5): attackers and blocking pairs of object
## handles, and nothing else.
static func _combat(ctx: Dictionary, number: int, combat: Variant) -> void:
	if not combat is Dictionary:
		_problem(ctx, number, "The combat section is an object.")
		return
	for key in combat:
		if key not in ["attackers", "blocks"]:
			_problem(ctx, number, "The combat has no field \"%s\"." % _shown(key))
	var attackers: Array = []
	var blocks: Array = []
	if not combat.get("attackers") is Array:
		_problem(ctx, number, "The combat's attackers are a list of handles.")
	else:
		for id: Variant in combat.attackers:
			if MpnCodec._id(id, "o"):
				attackers.append(id)
			else:
				_problem(ctx, number, "An attacker \"%s\" is not an object handle (o1, o2, …)." % _shown(id))
	if not combat.get("blocks") is Array:
		_problem(ctx, number, "The combat's blocks are a list of [blocker, attacker] pairs.")
	else:
		for pair: Variant in combat.blocks:
			if not pair is Array or (pair as Array).size() != 2 or not MpnCodec._id(pair[0], "o") or not MpnCodec._id(pair[1], "o"):
				_problem(ctx, number, "A block is a pair of handles, [blocker, attacker].")
			else:
				blocks.append(pair)
	ctx.combat = {"attackers": attackers, "blocks": blocks}
	var named := {}
	for id: String in attackers:
		named[id] = true
	for pair: Array in blocks:
		named[pair[0]] = true
		named[pair[1]] = true
	ctx.combat_named = named


## The combat names creatures on the table now (§5: SHOULD — a warning)
## and never a handle that was not public (a problem): every handle it
## names when it is replaced; on a state that only takes handles off the
## table, [param removed], only those of them it names — the rest stand as
## they were judged (the bug-fix campaign 2026-12-18, hrec-5: a combat of
## 4,096 attackers was looked through again on every later state that
## removed anything, so a crafted file cost its lines times its combat).
static func _combat_now(ctx: Dictionary, number: int, removed: Variant = null) -> void:
	var named: Dictionary = ctx.combat_named
	var asked: Array = named.keys() if removed == null else removed
	for id: String in asked:
		if not named.has(id):
			continue
		if not (ctx.seen as Dictionary).has(id):
			_problem(ctx, number, "The combat names %s, which has not been public in this record." % id)
		elif not (ctx.live as Dictionary).has(id):
			_warning(ctx, number, "The combat names %s, which is not on the table now." % id)
		elif (ctx.phased as Dictionary).has(id):
			_warning(ctx, number, "The combat names %s, which is phased out." % id)


# ----------------------------------------------------------------- JSON --

## [param text] read as ONE JSON value, strictly (RFC 8259, §2, §10):
## `{reason, value}`, `reason` "" when it is one, else what is wrong,
## worded to follow "The data of this … event" or "The value of the header
## …"; `value` what the engine's reader made of it, null when it read
## nothing or the value is past §10's bounds. The engine's JSON reader does
## the reading; what it lets through is
## then looked for in the text with its strings cut out: a raw control
## character or a foreign escape in a string, a stray character, a number
## such as 01 or 1., a comma before a closing bracket, and a key twice in
## one object (fewer members read than colons written). [param depth] is
## how deep the value starts (a header's value sits one under the header
## map's root).
static func _json(text: String, depth: int) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK:
		return {"reason": NOT_JSON, "value": null}
	var bound := _bounds(json.data, depth)
	if bound != "":
		return {"reason": bound, "value": null}
	var skeleton := _string_rx.sub(text, "~", true)
	var stray := _stray_rx.search(skeleton)
	if stray != null:
		var odd := stray.get_string()
		if odd == "\"" or odd == "\\" or odd.unicode_at(0) < 32:
			return {"reason": "holds a string with a raw control character or an escape JSON does not have", "value": json.data}
		return {"reason": "holds a character JSON does not allow there", "value": json.data}
	var word := _word_rx.search(skeleton)
	if word != null:
		return {"reason": "holds \"%s\", which JSON does not write (no leading zero, no \"+\", digits after a point)" % _shown(word.get_string()), "value": json.data}
	if _comma_rx.search(skeleton) != null:
		return {"reason": "has a comma before a closing bracket", "value": json.data}
	if skeleton.count(":") != _members(json.data):
		return {"reason": "has the key \"%s\" twice in one object" % _shown(_duplicate_key(text)), "value": json.data}
	return {"reason": "", "value": json.data}


## §10's bounds on a value: strings, keys, collections, depth, finite numbers.
static func _bounds(value: Variant, depth: int) -> String:
	if depth > 12:
		return "is nested more than 12 levels deep"
	if value is String:
		return "holds a string longer than 8,192 characters" if (value as String).length() > 8192 else ""
	if value is Dictionary or value is Array:
		if value.size() > 4096:
			return "holds a list or an object of more than 4,096 entries"
		for key: Variant in value:
			var inner: Variant = key
			if value is Dictionary:
				if String(key).length() > 128:
					return "has a key longer than 128 characters"
				inner = value[key]
			var said_bound := _bounds(inner, depth + 1)
			if said_bound != "":
				return said_bound
		return ""
	if value is float and not is_finite(value):
		return "holds a number too large to be finite"
	return ""


## Every member of every object in [param value].
static func _members(value: Variant) -> int:
	var count := 0
	if value is Dictionary:
		count = (value as Dictionary).size()
		for inner: Variant in (value as Dictionary).values():
			count += _members(inner)
	elif value is Array:
		for inner: Variant in value:
			count += _members(inner)
	return count


## The first key [param text] gives twice in one object (read only when
## the count says there is one).
static func _duplicate_key(text: String) -> String:
	var frames: Array = [] # [is an object, keys seen, a key comes next]
	for token: RegExMatch in _token_rx.search_all(text):
		var t := token.get_string()
		match t:
			"{":
				frames.append([true, {}, true])
			"[":
				frames.append([false, {}, false])
			"}", "]":
				if not frames.is_empty():
					frames.pop_back()
			",":
				if not frames.is_empty() and frames[-1][0]:
					frames[-1][2] = true
			":":
				pass
			_:
				if not frames.is_empty() and frames[-1][0] and frames[-1][2]:
					var key: Variant = JSON.parse_string(t)
					if frames[-1][1].has(key):
						return String(key)
					frames[-1][1][key] = true
					frames[-1][2] = false
	return ""


# --------------------------------------------------------------- values --

static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(value) and float(value) == floorf(float(value)) \
		and float(value) >= low and float(value) <= high


static func _strings(value: Variant) -> bool:
	if not value is Array:
		return false
	for item: Variant in value:
		if not item is String:
			return false
	return true


## `YYYY-MM-DDTHH:MM:SS[.fff](Z|±HH:MM)`, a real date and time.
static func _timestamp(value: Variant) -> bool:
	if not value is String:
		return false
	var found := _time_rx.search(value)
	if found == null:
		return false
	var year := int(found.get_string(1))
	var month := int(found.get_string(2))
	var day := int(found.get_string(3))
	if month < 1 or month > 12 or day < 1 or int(found.get_string(4)) > 23 \
			or int(found.get_string(5)) > 59 or int(found.get_string(6)) > 60:
		return false
	var leap := (year % 4 == 0 and year % 100 != 0) or year % 400 == 0
	var days := [31, 29 if leap else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	if day > int(days[month - 1]):
		return false
	if found.get_string(8) != "Z" and (int(found.get_string(9)) > 23 or int(found.get_string(10)) > 59):
		return false
	return true


## A handle's number above [param top] (both plain digits, no leading
## zero; "" is below everything). Compared as text: 19 digits overflow int().
static func _above(digits: String, top: String) -> bool:
	return digits.length() > top.length() or (digits.length() == top.length() and digits > top)


## A value from the file, said on one line and short.
static func _shown(value: Variant) -> String:
	var text: String = value if value is String else JSON.stringify(value)
	var out := ""
	for i in mini(text.length(), 40):
		out += " " if text.unicode_at(i) < 32 else text[i]
	return out + ("…" if text.length() > 40 else "")


# --------------------------------------------------------------- repair --

## THE REPAIR OF A RECORDING CUT OFF (§10, builder-067). A recording is
## written a line at a time and each line flushed whole ([MpnArchive]); a
## crash, a kill or a lost power in the middle of a line leaves that line
## unfinished at the end of the file (or a run of NUL bytes, where the
## file system had given the file room it never filled). This keeps every
## whole line up to the last one that reads and applies ([param strict]:
## by [method validate_bytes]; else by the game's reader, [method
## MpnCodec.parse_bytes], as the player's own recordings are read), drops
## the rest and marks the end: a `comment` that says what was left out and
## `close {"reason":"recording-cut-off"}` — never a result. A prefix that
## already ends in a close (nothing numbered may follow it) gets a `#`
## line instead. [param cut_only]: repair only when every whole line reads
## and what is left out is the unfinished last line alone. The bytes given
## are not changed.
##
## Returns [code]{error, bytes, events, kept_events, kept_lines,
## dropped_lines, dropped_bytes, first_dropped, cut, why}[/code]: `error`
## "" when repaired, else why not (a whole record has nothing to repair);
## `bytes` the repaired record; `events` its numbered records and
## `kept_events` those of them kept from the cut file; `kept_lines` the
## physical lines kept; `dropped_lines` and `dropped_bytes` what was left
## out, from line `first_dropped`; `cut` when what was left out is only
## an unfinished last line (no line feed after it) — the case Past Games
## offers to repair; `why` the first problem of what was left out.
static func repair(bytes: PackedByteArray, strict := true, cut_only := false) -> Dictionary:
	var out := {"error": "", "bytes": PackedByteArray(), "events": 0, "kept_events": 0, "kept_lines": 0,
		"dropped_lines": 0, "dropped_bytes": 0, "first_dropped": 0, "cut": false, "why": ""}
	var whole := _check(bytes, strict)
	if String(whole.error) == "":
		out.error = "The record is whole: there is nothing to repair."
		return out
	var ends: Array[int] = []
	var at := bytes.find(10)
	while at >= 0:
		ends.append(at + 1)
		at = bytes.find(10, at + 1)
	var tail := ends.is_empty() or ends[-1] < bytes.size()
	var keep := ends.size()
	var first := _first_event_line(bytes, ends)
	if first == 0:
		keep = 0
	elif String(_check(bytes.slice(0, ends[keep - 1]), strict).error) != "":
		if cut_only:
			out.error = "The record is damaged before its last line: only a cut last line can be repaired here."
			return out
		keep = _longest_valid(bytes, ends, strict, int(whole.line), first)
	if keep <= 0:
		out.error = "Nothing before the cut can be kept: the record's headers or its first event are not whole."
		return out
	var prefix := bytes.slice(0, ends[keep - 1])
	out.kept_lines = keep
	out.first_dropped = keep + 1
	out.dropped_lines = ends.size() - keep + (1 if tail else 0)
	out.dropped_bytes = bytes.size() - prefix.size()
	out.cut = keep == ends.size() and tail
	out.why = String(whole.error) if out.cut \
		else String(_check(bytes.slice(0, ends[keep] if keep < ends.size() else bytes.size()), strict).error)
	var records: Array = MpnCodec.parse_bytes(prefix).get("records", [])
	out.kept_events = records.size()
	var words := CUT_WORDS if out.cut \
		else "Repaired: the recording was cut off here; %d lines from line %d on were left out." % [out.dropped_lines, out.first_dropped]
	var marks := ""
	if (not records.is_empty() and records[-1].kind == "close") or records.size() + 2 > MpnCodec.MAX_RECORDS:
		marks = "# " + words + "\n"
	else:
		marks = MpnCodec.record_text(records.size() + 1, "comment", {"text": words}) \
			+ MpnCodec.record_text(records.size() + 2, "close", {"reason": CUT_REASON})
	var fixed := prefix.duplicate()
	fixed.append_array(marks.to_utf8_buffer())
	var again := _check(fixed, strict)
	if String(again.error) != "":
		out.error = "The repaired record would not be valid: " + String(again.error)
		return out
	out.bytes = fixed
	out.events = int(again.events)
	return out


## [param bytes] read strictly or as the game reads its own recordings:
## `{error, events, line}`, `error` "" when it reads, `line` the first
## problem's (strict only; 0 when unknown).
static func _check(bytes: PackedByteArray, strict: bool) -> Dictionary:
	if strict:
		var result := validate_bytes(bytes)
		var problems: Array = result.problems
		return {"error": "" if result.ok else describe(result, 1), "events": result.events,
			"line": int(problems[0].line) if not problems.is_empty() else 0}
	var parsed := MpnCodec.parse_bytes(bytes)
	return {"error": String(parsed.error), "events": (parsed.get("records", []) as Array).size(), "line": 0}


## The first whole line of [param bytes] that begins as an event does
## (counted from 1; 0 when none does): a record cannot be kept short of it.
static func _first_event_line(bytes: PackedByteArray, ends: Array[int]) -> int:
	var begin := 0
	for i in ends.size():
		var j := begin
		while j < ends[i] and (bytes[j] == 32 or bytes[j] == 9):
			j += 1
		if j < ends[i] and bytes[j] >= 48 and bytes[j] <= 57:
			return i + 1
		begin = ends[i]
	return 0


## The most whole lines of [param bytes] that read (0 when none do). The
## lines before the first problem's [param line] when they read — the
## usual answer — else a halving search between the line of event 1
## ([param first]) and the end: a record cut after a whole line reads, once
## it holds event 1.
static func _longest_valid(bytes: PackedByteArray, ends: Array[int], strict: bool, line: int, first: int) -> int:
	if line > 1 and line - 1 <= ends.size() and String(_check(bytes.slice(0, ends[line - 2]), strict).error) == "":
		return line - 1
	if String(_check(bytes.slice(0, ends[first - 1]), strict).error) != "":
		return 0
	var low := first # reads
	var high := ends.size() # does not
	while high - low > 1:
		var mid := (low + high) / 2
		if String(_check(bytes.slice(0, ends[mid - 1]), strict).error) == "":
			low = mid
		else:
			high = mid
	return low
