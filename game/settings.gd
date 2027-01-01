class_name Settings
extends RefCounted
## Persistent player options — a plain ConfigFile at user://settings.cfg.
## The Options screen writes these; the duel screen reads them at start.
## Static access, loaded lazily, saved on every set (options are rare
## writes; immediate persistence beats a lost setting).
##
## THE ONE EXCEPTION IS A SLIDER: `value_changed` fires on every pixel of
## a drag, and rewriting the file sixty times a second for a volume knob
## is a stall on a slow disk for nothing. So [method set_value] takes a
## `persist` flag — false applies the value in memory and marks the file
## dirty — and [method flush] writes it once, when the drag ends or the
## screen leaves. A caller that never flushes loses nothing but the
## write: the next persisting set saves the whole file, dirty keys and
## all.

const PATH := "user://settings.cfg"

static var _config: ConfigFile = null
## A value was set without being saved. See the class doc.
static var _dirty := false
## How many times the file has been written this session — for tests that
## pin "once per gesture" (a slider drag, the rules preset).
static var write_count := 0


## Set when the file on disk could not be read AND could not be copied
## aside (see [method _load]): nothing is written over it this session.
static var _unwritable_reason := ""
## Where a file that would not parse was copied aside this session
## ([method _keep_aside]), for [method problem]; "" when none was.
static var _kept_aside_as := ""
## Why the last save failed, while its changes are still pending; OK
## once a save goes through. For [method problem].
static var _save_error: Error = OK
## The file's bytes as this instance last read or wrote them, and the
## keys it has changed since — `key -> [value]`, or `key -> []` for a key
## it cleared. See [method _merge_from_disk].
static var _seen := PackedByteArray()
static var _changed: Dictionary = {}
## The [method problem] the title screen has already shown.
static var _told := ""
## The copy aside was of a file changed under a running game
## ([method _merge_from_disk]), not of the one read at start.
static var _kept_while_running := false
## The start's sweep of old pending files has run ([method _load]).
static var _swept := false


static func _ensure() -> void:
	if _config == null:
		_load()


## Read the file into a fresh [ConfigFile]. A missing file is fine —
## defaults apply.
##
## A FILE THAT WILL NOT PARSE IS KEPT BEFORE ANYTHING IS WRITTEN (bug
## pass of 2026-10-03). `setup.txt` and the Options notes invite editing
## the folder keys by hand, and one bad line — an unquoted path, a
## Windows path whose `\U` Godot reads as an escape — stops
## [method ConfigFile.load] there: the keys above it are read, the ones
## below are not, and the next [method set_value] used to rewrite the
## file from that, every key below the bad line gone. So the file is
## copied aside first ([method _keep_aside]) and the player told where;
## the game goes on with what it could read. A file that cannot even be
## READ (its permissions) cannot be copied, and then it is never written
## at all this session — writing would replace it with the defaults.
static func _load() -> void:
	_config = ConfigFile.new()
	_unwritable_reason = ""
	_kept_aside_as = ""
	_kept_while_running = false
	_save_error = OK
	_changed = {}
	_told = ""
	_seen = _read_quietly(PATH)
	# Parsed from the text made safe ([method safe_text]), never by
	# [method ConfigFile.load], which reads the file as it is.
	var err := ERR_FILE_NOT_FOUND
	if FileAccess.file_exists(PATH):
		if _seen.is_empty() and FileAccess.open(PATH, FileAccess.READ) == null:
			err = ERR_FILE_CANT_OPEN      # there, and not to be read
		else:
			err = _config.parse(safe_text(_seen.get_string_from_utf8()))
	if err != OK and FileAccess.file_exists(PATH):
		_keep_aside(err)
	_migrate_rules()
	# Once a run, now that the folders' keys can be read: the pending files
	# an interrupted write left behind ([method sweep_pending]).
	if not _swept:
		_swept = true
		GamePaths.sweep_pending()


## A SETTINGS FILE NEVER MAKES AN OBJECT (campaign of 2026-11-26). The
## engine reads a ConfigFile's values with its Variant parser, and that
## parser LOADS the file a value written as `Resource("path")` names, and
## makes the object `Object(...)` names, while it reads — a resource file
## may carry a script, which then runs. A settings.cfg taken from someone
## else (a whole profile or portable folder, to reproduce a report) could
## so run code at the title screen. No setting is of those kinds.
##
## So the text is changed before it is parsed: wherever the word
## `Resource` (which `SubResource` and `ExtResource` end in) or `Object`
## is followed by an opening parenthesis — spaces, line ends and `;`
## comments between them skipped as the parser skips them — its first
## letter is written as its `\u` escape. Inside a quoted string that
## reads back as the very same letter, so a folder or a deck called
## "Lost Object(s)" is untouched; outside one it is no word the parser
## knows, the file does not parse, and it takes the road of any broken
## file ([method _keep_aside], the title notice). Nothing here needs to
## know where a string starts or ends, so no trick of quoting gets by.
##
## AND A SETTINGS FILE NEVER NESTS PAST [constant DEEPEST] LEVELS
## (robustness campaign of 2026-12-07, R2): see [method _shallow].
static func safe_text(text: String) -> String:
	return _shallow(_no_objects(text))


## [method safe_text]'s first part: `Resource(` and `Object(` broken.
static func _no_objects(text: String) -> String:
	if not (text.contains("Resource") or text.contains("Object")):
		return text
	var out := ""
	var at := 0
	while at < text.length():
		var found := -1
		var word := ""
		for needle: String in ["Resource", "Object"]:
			var here := text.find(needle, at)
			if here >= 0 and (found < 0 or here < found):
				found = here
				word = needle
		if found < 0:
			break
		var next := found + word.length()
		var look := next
		while look < text.length():
			var code := text.unicode_at(look)
			if code <= 32:
				look += 1
			elif code == 59:    # ';' — a comment, to the line's end
				var line_end := text.find("\n", look)
				look = text.length() if line_end < 0 else line_end + 1
			else:
				break
		out += text.substr(at, found - at)
		if look < text.length() and text.unicode_at(look) == 40:    # '('
			out += "\\u%04x" % text.unicode_at(found) + word.substr(1)
		else:
			out += word
		at = next
	return out + text.substr(at)


## The deepest a value of a settings file may nest: lists, maps and
## parentheses counted ([method _shallow]). No setting nests more than a
## few levels.
const DEEPEST := 64
## What a cut text ends with ([method _shallow]): whatever the reader is in
## — a key, a value, a string, a comment, a section's name — it stops there
## with an error.
const _CUT_TAIL := "\n=\\"


## A SETTINGS FILE NESTED PAST [constant DEEPEST] LEVELS IS A BROKEN FILE
## (robustness campaign of 2026-12-07, R2). The engine's reader goes one
## call deeper for each `[` or `{` of a value, without a limit: a value
## nested ~30,000 deep (60 KB) overflowed its stack, and the game died at
## every start until the file was deleted by hand. So the text is cut
## where a value would go past the limit, and ends in [constant _CUT_TAIL]:
## the keys above are read, the file does not parse, and it takes the road
## of any broken file ([method _keep_aside], the title notice).
##
## Where the cut falls is found by reading the text as the engine's reader
## does ([method _too_deep_at]) — a bracket in a string, a comment, a key
## or a section's name is no level — so no trick of quoting gets by. A text
## with no more opening brackets than the limit cannot go past it and is
## not read at all.
static func _shallow(text: String) -> String:
	if text.count("[") + text.count("{") + text.count("(") <= DEEPEST:
		return text
	var cut := _too_deep_at(text)
	return text if cut < 0 else text.substr(0, cut) + _CUT_TAIL


## Where [param text] goes past [constant DEEPEST], read as the engine
## reads a ConfigFile (`VariantParser::parse_tag_assign_eof`, `get_token`,
## `parse_value`): -1 when it never does. Outside a value: `;` a comment to
## the line's end, `[` before any letter of a key a section's name to the
## first `]` not after a `\`, `"` a quoted key (which REPLACES the key read
## so far: `""` leaves none), `=` a value. In a value: strings (`"`, `&"`,
## `@"`, a `\` taking the next letter), comments, numbers, colors and words
## as the reader takes them, a level for each `[`, `{` and `(`. The value
## ends after a lone number, string, color or constant word, at the bracket
## that closes the list or map it began with, or at the `)` of the
## constructor it began with — and the next letter is a key's again.
## A quoted key of nothing but NUL escapes (`"\u0000"`) may read as no key
## at all: the text is cut there rather than guessed at.
static func _too_deep_at(text: String) -> int:
	var n := text.length()
	var i := 0
	var depth := 0
	var in_value := false
	# The value's first token: 91 `[`, 123 `{`, 40 `(`, 0 a word that
	# constructs (`Vector2`, `Array`), -1 none yet.
	var first := -1
	var key_empty := true
	while i < n:
		var c := text.unicode_at(i)
		if not in_value:
			if c == 59:    # ';'
				i = _after_line(text, i)
			elif c == 91 and key_empty:    # '[' a section's name
				i += 1
				while i < n and not (text.unicode_at(i) == 93 and text.unicode_at(i - 1) != 92):
					i += 1
				i += 1
			elif c == 34:    # '"' a quoted key
				var end := _string_end(text, i + 1)
				if end < 0:
					return -1
				var inner := text.substr(i + 1, end - i - 1)
				if inner.contains("\\u0000") or inner.contains("\\U000000"):
					return i
				key_empty = inner.is_empty()
				i = end + 1
			elif c == 61:    # '='
				in_value = true
				first = -1
				depth = 0
				i += 1
			else:
				if c > 32:
					key_empty = false
				i += 1
			continue
		var done := false
		if c <= 32:
			i += 1
		elif c == 59:
			i = _after_line(text, i)
		elif c == 34 or ((c == 38 or c == 64) and i + 1 < n and text.unicode_at(i + 1) == 34):
			var end := _string_end(text, i + (1 if c == 34 else 2))
			if end < 0:
				return -1
			i = end + 1
			done = first == -1 and depth == 0
		elif c == 91 or c == 123 or c == 40:
			if first == -1:
				first = c
			depth += 1
			if depth > DEEPEST:
				return i
			i += 1
		elif c == 93 or c == 125 or c == 41:
			depth = maxi(depth - 1, 0)
			i += 1
			done = depth == 0 and (c == 41 or first == 91 or first == 123)
		elif c == 35:    # '#' a color: its hex digits
			i += 1
			while i < n and _is_hex(text.unicode_at(i)):
				i += 1
			done = first == -1 and depth == 0
		else:
			var j := i + 1 if c == 45 else i    # '-'
			var d := text.unicode_at(j) if j < n else 0
			if d >= 48 and d <= 57:
				i = _number_end(text, j)
				done = first == -1 and depth == 0
			elif _is_letter(d):
				j += 1
				while j < n and (_is_letter(text.unicode_at(j)) or (text.unicode_at(j) >= 48 and text.unicode_at(j) <= 57)):
					j += 1
				var word := text.substr(i, j - i)
				i = j
				if word in ["true", "false", "null", "nil", "inf", "-inf", "inf_neg", "nan"]:
					done = first == -1 and depth == 0
				elif first == -1:
					first = 0
			else:
				# The reader stops here (a letter no token begins with); read
				# on all the same — a text that will not parse is cut or not
				# to the same end.
				i += 1
		if done:
			in_value = false
			key_empty = true
	return -1


## The index after the line [param at] is on ends (a comment's end).
static func _after_line(text: String, at: int) -> int:
	var end := text.find("\n", at)
	return text.length() if end < 0 else end + 1


## The index of the `"` that closes a string whose letters begin at
## [param at] (a `\` takes the letter after it), -1 when none does.
static func _string_end(text: String, at: int) -> int:
	var i := at
	var n := text.length()
	while i < n:
		var c := text.unicode_at(i)
		if c == 92:    # '\'
			i += 2
		elif c == 34:
			return i
		else:
			i += 1
	return -1


## The index after the number whose first digit is at [param at], as the
## reader takes it: digits, a `.` then digits, an `e` or `E` then one sign
## before any digit, then digits.
static func _number_end(text: String, at: int) -> int:
	var n := text.length()
	var i := at
	var reading := 0    # 0 the whole part, 1 the decimals, 2 the exponent
	var sign_seen := false
	var digit_seen := false
	while i < n:
		var c := text.unicode_at(i)
		var digit := c >= 48 and c <= 57
		if reading == 0:
			if c == 46:    # '.'
				reading = 1
			elif c == 69 or c == 101:
				reading = 2
			elif not digit:
				break
		elif reading == 1:
			if c == 69 or c == 101:
				reading = 2
			elif not digit:
				break
		else:
			if digit:
				digit_seen = true
			elif (c == 45 or c == 43) and not sign_seen and not digit_seen:
				sign_seen = true
			else:
				break
		i += 1
	return i


static func _is_hex(c: int) -> bool:
	return (c >= 48 and c <= 57) or (c >= 65 and c <= 70) or (c >= 97 and c <= 102)


## A letter a word begins with (ASCII letters and `_`).
static func _is_letter(c: int) -> bool:
	return (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95


## The bytes of [param path], or none for a file that is missing or will
## not open — without the engine error [method FileAccess.get_file_as_bytes]
## prints for a file it cannot open.
static func _read_quietly(path: String) -> PackedByteArray:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return PackedByteArray()
	var bytes := file.get_buffer(file.get_length())
	file.close()
	return bytes


## See [method _load]. Reads the file itself rather than through
## [method DirAccess.copy_absolute], which prints an engine error for a
## file it cannot open; the same broken file is not copied twice (a
## start that saves nothing leaves it as it was), and an older copy is
## never overwritten — the next free name is taken.
static func _keep_aside(err: Error) -> void:
	var source := FileAccess.open(PATH, FileAccess.READ)
	var bytes := PackedByteArray()
	if source != null:
		bytes = source.get_buffer(source.get_length())
		source.close()
	var kept := ""
	if source != null:
		var candidate := PATH + ".bad"
		var n := 2
		while FileAccess.file_exists(candidate):
			if FileAccess.get_file_as_bytes(candidate) == bytes:
				kept = candidate
				break
			candidate = "%s.bad%d" % [PATH, n]
			n += 1
		if kept == "" and write_atomically(candidate, bytes) == OK:
			kept = candidate
	if kept != "":
		_kept_aside_as = kept
		printerr(("settings: %s could not be read (%s) — a copy of it is kept "
			+ "as %s. The game goes on with what it could read and the "
			+ "defaults; fix the line or copy your keys back from the copy.")
			% [ProjectSettings.globalize_path(PATH), error_string(err),
				ProjectSettings.globalize_path(kept)])
		return
	_unwritable_reason = error_string(err)
	printerr(("settings: %s could not be read (%s) and could not be copied "
		+ "aside, so it will not be written this session and nothing in it "
		+ "is lost. Fix or remove it and restart.")
		% [ProjectSettings.globalize_path(PATH), _unwritable_reason])


## The marker a file carries once [method _migrate_rules] has looked at it.
const RULES_REVISION_KEY := "rules_revision"
const RULES_REVISION := 7

## REVISION 2 — ONE fork changed its modern answer (2026-09-18): free combat damage
## division is now what modern Magic does too (Foundations, 2024), so a
## stored `rule_free_damage_assignment = false` written by an older
## build's "Modern rules" preset would keep the 2009-2024 order in force
## and show the preset as "Custom". If the other stored forks all read
## modern, that false was the preset's, not the player's, and it moves
## with the preset; a mixed file is a custom choice and is left alone.
## The marker means each file is looked at once.
##
## The stored forks are read as [method get_value] reads them (robustness
## campaign of 2026-10-12): a fork hand-typed as `"false"` used to stop
## this function with a script error before it could write its marker, so
## it ran — and failed — on every start. A word that is no yes or no is
## not a choice either way and leaves the decision to the others.
##
## REVISION 3 — A FORK ARRIVED (2026-10-12): `damage_effects_fixed_order`,
## after a player may have saved "1997 — Fifth Edition". Unstored, it
## reads the player default (the modern answer: the damaged player is
## asked), and the Options screen would call that player's rules "Custom".
## So a file whose other forks — stored, or their defaults — are exactly
## one preset's answers takes that preset's answer for the new fork too
## ([method RulesOptions.preset_matching]); only the 1997 preset's differs
## from the default, so only such a file is written.
##
## REVISION 4 — A PRESET CHANGED ITS ANSWER (2026-12-04, issue #22):
## "Modern rules, mana burn on" now empties the pools at the end of each
## phase (`pool_empties_on_attack` on, [constant RulesOptions.PRESETS]).
## A file on the old burn mix — its forks stored, or left at the player
## default — moves with the preset; any other mix keeps the step timing
## it was played under, written out if it had only been the default. The
## host's remembered SGManalink table on the old mix moves too
## ([method _migrate_burn_table]).
##
## REVISION 5 — TWO FORKS ARRIVED (2026-12-09, the rules campaign):
## `delayed_effects_at_once` (1997: at once; modern: on the stack) and
## `earthbind_always_grounds` (the 1997 preset grounds, both modern ones
## follow the Oracle text), which the presets answer differently — as
## revision 3 did for `damage_effects_fixed_order`, a file whose other forks
## are exactly one preset's answers takes that preset's answer for them
## ([method _migrate_new_forks], every fork the file lacked filled at once);
## only the 1997 preset's differ from the default, so only such a file is
## written. The host's remembered table follows its preset the same way
## ([SgTableRules.upgraded]).
##
## REVISION 6 — A FORK ARRIVED (2026-12-10, the rules-engine campaign):
## `potential_draws` (the 1997 preset's draws wait in the hand, both modern
## ones draw as the step begins), judged as revision 5 judged its own
## ([constant FORKS_SINCE_REVISION_5]). The same campaign's
## `no_window_after_combat_damage` needs none: every preset answers it OFF,
## as the ninth fork below.
##
## THE NINTH FORK NEEDS NO REVISION (2026-10-13): every preset answers
## `sacrifice_clauses_wait` OFF, and so does the player default, so a file
## from any older build reads the same rules without it, its preset keeps
## its name, and there is nothing to write. A new fork needs a revision only
## when the presets disagree about it, as they do about
## `damage_effects_fixed_order`. Nor does the tenth (2026-11-30,
## `modern_legend_rule`): every preset answers it OFF too. Nor does
## `no_window_after_combat_damage` (2026-12-10): every preset, the 1997 one
## included, answers it OFF, so it joins no migration list. Nor did
## `shields_before_damage_effects` (2026-12-11), for the same reason.
##
## REVISION 7 — THAT ONE TURNED ON EVERYWHERE (GitHub issue #34, 2026-12-29).
## Every preset had answered it OFF, and choosing a preset writes every fork,
## so a stored OFF is the old default and nobody's choice: it moves to ON, in
## the file and in the host's remembered LAN table. First of all, because the
## other moves match the file against the presets of today.
##
## A file with no fork stored at all is not looked at: the built-in
## defaults apply and nothing is written now. But the marker goes into
## memory (repository check 2026-10-13), so the first save carries it.
## Without it, the first rule a player set on this build was read at the
## next start as an older build's file, and the migrations above changed
## it: "Free damage assignment" turned off came back on, and a row left at
## the player default in an otherwise 1997 mix took the 1997 answer.
static func _migrate_rules() -> void:
	var revision := int(coerce(_config.get_value("options", RULES_REVISION_KEY, 1), 1))
	if revision >= RULES_REVISION:
		return
	var table_moved := revision < 7 and _migrate_shield_order()
	table_moved = (revision < 4 and _migrate_burn_table()) or table_moved
	var stored_any := false
	for fork in RulesOptions.FORKS:
		if _config.has_section_key("options", "rule_" + String(fork["key"])):
			stored_any = true
			break
	if not stored_any:
		# Nothing stored: the built-in defaults apply. The marker waits in
		# memory for the next save, so a rule set on this build is never
		# taken for an older build's.
		_put(RULES_REVISION_KEY, RULES_REVISION)
		if table_moved:
			_save()
		return
	if revision < 2:
		_migrate_free_division()
	# Every fork the file's build did not know is filled at once: judged
	# one at a time, a fork that arrived LATER read as the player default
	# and kept an older 1997 file from matching its preset.
	var added: Array = []
	if revision < 3:
		added.append("damage_effects_fixed_order")
	if revision < 5:
		added.append_array(FORKS_SINCE_REVISION_3)
	if revision < 6:
		added.append_array(FORKS_SINCE_REVISION_5)
	if not added.is_empty():
		_migrate_new_forks(added)
	if revision < 4:
		_migrate_burn_pool_timing()
	_put(RULES_REVISION_KEY, RULES_REVISION)
	_save()


## The forks whose presets disagree that arrived AFTER revision 3: an
## older file stored none of them, so revision 3's matching must not read
## their player default as the file's answer — a saved 1997 file would
## read as a custom mix ([method _migrate_new_forks]). A remembered LAN
## table that lacks one is still judged on the rest by revision 4's move
## ([method _migrate_burn_table]).
const FORKS_SINCE_REVISION_3 := ["delayed_effects_at_once", "earthbind_always_grounds"]


## The forks whose presets disagree that arrived after revision 5 (the
## rules-engine campaign of 2026-12-10): `potential_draws` — the 1997
## preset's draws wait in the hand, both modern ones draw as the step
## begins. Judged as revision 5 judged its own: a file whose other forks
## are exactly one preset's answers takes that preset's answer for it. A
## file of revision 4 or older is read so already; a revision-5 file once
## [constant RULES_REVISION] is 6.
const FORKS_SINCE_REVISION_5 := ["potential_draws"]


## Revision 7 (see [method _migrate_rules]): the shields' switch, on for the
## settings and for the host's remembered LAN table. True when either was
## stored off and has moved.
const _SHIELDS_FORK := "shields_before_damage_effects"
static func _migrate_shield_order() -> bool:
	var moved := false
	var stored: Variant = _yes_or_no(_config.get_value("options", "rule_" + _SHIELDS_FORK, true))
	if stored is bool and not stored:   # unstored: the default, which is on
		_put("rule_" + _SHIELDS_FORK, true)
		moved = true
	var table: Variant = _config.get_value("options", _HOST_TABLE_KEY, {})
	if table is Dictionary and (table as Dictionary).get("forks") is Dictionary \
			and table.forks.get(_SHIELDS_FORK) is bool and not table.forks[_SHIELDS_FORK]:
		var newer: Dictionary = (table as Dictionary).duplicate(true)
		newer.forks[_SHIELDS_FORK] = true
		_put(_HOST_TABLE_KEY, newer)
		moved = true
	return moved


## The fork revision 4 moved ([method _migrate_rules]).
const BURN_TIMING_FORK := "pool_empties_on_attack"


## "Modern rules, mana burn on" as it was before revision 4: the pools
## emptied at every step.
static func _old_burn_mix() -> RulesOptions:
	var old := RulesOptions.new()
	old.set_preset("modern_mana_burn")
	old.set_fork(BURN_TIMING_FORK, false)
	return old


## Revision 4 (see [method _migrate_rules]): the player's forks, each
## stored answer as [method get_value] reads it and every other one the
## old player default, which was the old burn mix. On that mix the stored
## step timing gives way to the preset's; on any other an unstored step
## timing is written, so the mix plays as it did.
static func _migrate_burn_pool_timing() -> void:
	var old := _old_burn_mix()
	var on_old_mix := true
	for fork in RulesOptions.FORKS:
		var key: String = fork["key"]
		var answer: bool = old.get_fork(key)
		if _config.has_section_key("options", "rule_" + key):
			var stored: Variant = _yes_or_no(_config.get_value("options", "rule_" + key))
			if stored is bool:
				answer = stored
		if answer != old.get_fork(key):
			on_old_mix = false
			break
	var stored_timing := _config.has_section_key("options", "rule_" + BURN_TIMING_FORK)
	if on_old_mix:
		if stored_timing:
			_put("rule_" + BURN_TIMING_FORK, true)
	elif not stored_timing:
		_put("rule_" + BURN_TIMING_FORK, false)


## Revision 4 for the host's remembered SGManalink table
## ([constant SgTableRulesSetup.KEY], named here so the settings do not
## load the LAN scripts; the standard table is never stored): a table
## whose forks are exactly the old burn mix's takes the new timing. True
## when it was rewritten.
##
## A fork the table lacks arrived after the build that saved it, and the
## remembered table's reader fills it ([method SgTableRules.upgraded]), so
## the table is judged on the forks it holds; it must hold the step timing
## it is to move. Judged on every fork implemented today, no older table
## moved once `potential_draws`, `no_window_after_combat_damage` and
## `shields_before_damage_effects` had arrived: a 0.70.18 table holds ten
## forks (bug campaign 2026-12-16, hshell-6).
const _HOST_TABLE_KEY := "sgmanalink_table_rules"
static func _migrate_burn_table() -> bool:
	var key := _HOST_TABLE_KEY
	if not _config.has_section_key("options", key):
		return false
	var table: Variant = _config.get_value("options", key)
	if not table is Dictionary or not (table as Dictionary).get("forks") is Dictionary:
		return false
	var forks: Dictionary = table.forks
	if not forks.has(BURN_TIMING_FORK):
		return false
	var old := _old_burn_mix()
	for fork_key: String in RulesOptions.IMPLEMENTED:
		if not forks.has(fork_key):
			continue   # newer than the table: the remembered table's reader fills it
		if not forks[fork_key] is bool or bool(forks[fork_key]) != old.get_fork(fork_key):
			return false
	var moved: Dictionary = (table as Dictionary).duplicate(true)
	moved.forks[BURN_TIMING_FORK] = true
	_put(key, moved)
	return true


## Revision 3 (see [method _migrate_rules]): give each of [param added] —
## forks an older build never stored — the answer of the preset the
## file's other forks match, when they match one.
static func _migrate_new_forks(added: Array) -> void:
	var known := {}
	for fork in RulesOptions.FORKS:
		var key: String = fork["key"]
		if not added.has(key):
			known[key] = rule(key)
	var preset := RulesOptions.preset_matching(known)
	if preset == "":
		return       # a custom mix: the new forks keep the player default
	var answers := RulesOptions.new()
	answers.set_preset(preset)
	for key: String in added:
		if not _config.has_section_key("options", "rule_" + key) \
				and answers.get_fork(key) != rule(key):
			_put("rule_" + key, answers.get_fork(key))


## Revision 2 (see [method _migrate_rules]): the division order.
static func _migrate_free_division() -> void:
	if not _config.has_section_key("options", "rule_free_damage_assignment"):
		return       # nothing stored: the built-in default applies
	var free_division: Variant = _yes_or_no(_config.get_value("options", "rule_free_damage_assignment"))
	var all_modern: bool = free_division is bool and not free_division
	for fork in RulesOptions.FORKS:
		var key: String = fork["key"]
		if key == "free_damage_assignment":
			continue
		# An unstored fork already reads modern; a stored one has to —
		# and "modern" here is the OLD answer, `not fifth_value` for every
		# fork, because that is what a revision-1 file was written under.
		if not _config.has_section_key("options", "rule_" + key):
			continue
		var stored: Variant = _yes_or_no(_config.get_value("options", "rule_" + key))
		if stored is bool and stored == bool(fork["fifth_value"]):
			all_modern = false
	if all_modern:
		_put("rule_free_damage_assignment", true)


## The stored value of [param key], or [param default_value] when there is
## none — IN THE DEFAULT'S TYPE (robustness campaign of 2026-10-12).
##
## settings.cfg is a text file the docs invite a player to edit, and an
## older build may have written a key in another type. A `"yes"` where a
## switch is read, a `"fast"` where a number is, a list where the table of
## bindings is, raised a script error on every start — in the typed
## accessors below, in every `bool(Settings.get_value(...))` of the shell,
## in [method Controls.apply] — and left the reader with nothing. So the
## default says the type: a near value is read as meant and anything else
## is the default ([method coerce]). A null default asks for the value
## exactly as stored — for a reader that maps foreign types itself — and
## is null for a key that is not there.
static func get_value(key: String, default_value):
	_ensure()
	if default_value == null and not _config.has_section_key("options", key):
		return null      # ConfigFile prints an error for a missing key with no default
	return coerce(_config.get_value("options", key, default_value), default_value)


## [param value] in the type of [param default_value]:
## - the same type is itself (a float that is not a number — `nan`,
##   `inf` — is not a number a reader can use, and is the default);
## - a switch reads `true`/`yes`/`on`/`1` and `false`/`no`/`off`/`0`, in
##   any case and spacing, and a number as on unless it is 0;
## - a whole number reads a float (cut to its whole part), a switch, or
##   text that is a whole number; a number reads a whole number or text
##   that is a number;
## - text reads a StringName or a NodePath, and the other way round;
## - a position reads its whole-number or fractional twin;
## - a list reads a packed list, and a packed list any list, whose
##   entries its reader checks (the phase stops do);
## - a null default asks for the value as it is.
## Anything else is [param default_value].
static func coerce(value: Variant, default_value: Variant) -> Variant:
	var want := typeof(default_value)
	var have := typeof(value)
	if want == TYPE_NIL:
		return value
	var text := have == TYPE_STRING or have == TYPE_STRING_NAME
	var finite := have != TYPE_FLOAT or is_finite(value)
	if have == want:
		return value if finite else default_value
	match want:
		TYPE_BOOL:
			if (have == TYPE_INT or have == TYPE_FLOAT) and finite:
				return value != 0
			if text and _yes_or_no(value) != null:
				return _yes_or_no(value)
		TYPE_INT:
			if have == TYPE_BOOL or (have == TYPE_FLOAT and finite):
				return int(value)
			if text and String(value).strip_edges().is_valid_int() and _fits_int(String(value).strip_edges()):
				return String(value).strip_edges().to_int()
		TYPE_FLOAT:
			if have == TYPE_INT:
				return float(value)
			if text and String(value).strip_edges().is_valid_float():
				var number := String(value).strip_edges().to_float()
				if is_finite(number):
					return number
		TYPE_STRING:
			if have == TYPE_STRING_NAME or have == TYPE_NODE_PATH:
				return String(value)
		TYPE_STRING_NAME:
			if have == TYPE_STRING or have == TYPE_NODE_PATH:
				return StringName(String(value))
		TYPE_NODE_PATH:
			if text:
				return NodePath(String(value))
		TYPE_VECTOR2:
			if have == TYPE_VECTOR2I:
				return Vector2(value)
		TYPE_VECTOR2I:
			if have == TYPE_VECTOR2 and is_finite(value.x) and is_finite(value.y):
				return Vector2i(value)
		TYPE_ARRAY:
			if _is_packed(have):
				return Array(value)
		_:
			if _is_packed(want) and (have == TYPE_ARRAY or _is_packed(have)):
				return value
	return default_value


## Whether the whole number [param digits] (`is_valid_int`) has at most 18
## digits, so [method String.to_int] reads it without an engine ERROR
## (robustness campaign 2026-12-16, rshell's note: "999999999999999999999"
## in a hand-edited file printed one and read as the largest number).
static func _fits_int(digits: String) -> bool:
	return digits.trim_prefix("+").trim_prefix("-").length() <= 18


static func _is_packed(type: int) -> bool:
	return type >= TYPE_PACKED_BYTE_ARRAY and type <= TYPE_PACKED_VECTOR4_ARRAY


## true or false for a stored switch, or null for a value that is neither
## (see [method coerce]).
static func _yes_or_no(value: Variant) -> Variant:
	match typeof(value):
		TYPE_BOOL:
			return value
		TYPE_INT:
			return value != 0
		TYPE_FLOAT:
			return value != 0.0 if is_finite(value) else null
		TYPE_STRING, TYPE_STRING_NAME:
			var word := String(value).strip_edges().to_lower()
			if word in ["true", "yes", "on", "1"]:
				return true
			if word in ["false", "no", "off", "0"]:
				return false
	return null


static func set_value(key: String, value, persist := true) -> void:
	_ensure()
	_put(key, value)
	if persist:
		_save()
	else:
		_dirty = true


## Set [param key] in memory and remember that this instance set it
## ([method _merge_from_disk]).
static func _put(key: String, value: Variant) -> void:
	_config.set_value("options", key, value)
	_changed[key] = [value]


static func _save() -> void:
	# [QoL] A failed write is still pending. Before this guard a blocked
	# settings.cfg reported `dirty=false counted_writes=1` (2026-09-13),
	# so leaving the options screen could never retry the player's change.
	# A file that could not be read and could not be kept ([method _load])
	# is never written over: the changes stay in memory, pending.
	if _unwritable_reason != "":
		_dirty = true
		printerr("settings: not saving over %s, which could not be read (%s); changes remain pending" % [
			PATH, _unwritable_reason])
		return
	_merge_from_disk()
	if _unwritable_reason != "":
		_dirty = true        # a changed file that could not even be kept aside
		return
	# WHOLE OR NOT AT ALL (bug pass of 2026-10-03): [method ConfigFile.save]
	# truncates the file in place and never says whether the bytes went
	# down, so a full disk left an empty settings.cfg and reported OK.
	var bytes := _config.encode_to_text().to_utf8_buffer()
	var err := write_atomically(PATH, bytes)
	_dirty = err != OK
	_save_error = err
	if err == OK:
		write_count += 1
		_seen = bytes
		_changed = {}
	else:
		printerr("settings: cannot save %s (%s); changes remain pending" % [
			PATH, error_string(err)])


## TWO INSTANCES, ONE FILE (robustness campaign of 2026-10-12). A LAN host
## and its client on one desk share the profile, and each wrote its whole
## cached file — so a pack switched on in one was switched off again by
## the other's next unrelated save. Before a save, a file that is not what
## this instance last read or wrote is read again, and only the keys this
## instance changed since are laid over it: the other's changes stand
## unless this one changed the same key since. A changed file that will
## not parse (a hand edit made while the game ran) is kept aside first,
## exactly as one found at start is ([method _keep_aside]), and this
## instance's own file is what is written.
static func _merge_from_disk() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var bytes := _read_quietly(PATH)
	if bytes == _seen:
		return
	var fresh := ConfigFile.new()
	var err := fresh.parse(safe_text(bytes.get_string_from_utf8()))
	if err != OK:
		_keep_aside(err)
		_kept_while_running = _kept_aside_as != ""
		_seen = bytes
		return
	for key in _changed:
		var change: Array = _changed[key]
		if change.is_empty():
			if fresh.has_section_key("options", key):
				fresh.erase_section_key("options", key)
		else:
			fresh.set_value("options", key, change[0])
	_config = fresh
	_seen = bytes


## The tail of the file [method write_atomically] writes before it is
## renamed into place; [method pending_path] adds whose write it is.
const PENDING_TAIL := ".tmp"


## WRITE [param bytes] TO [param path] WHOLE OR NOT AT ALL (bug pass of
## 2026-10-03) — the player's files ([Settings], [method DeckStore.save]
## and its export, [method PackSeal.seal], the Deck Lab's [EloLedger])
## used to be truncated in place with the write never checked, so a full
## disk or a quota cut a deck short and the game said it had been saved.
## The bytes go to a pending file ([method pending_path]), are checked
## (the write's own error and the length that reached the disk) and only
## then renamed over the old file — the pattern `DraftStore._write` and
## the tournament store already use. Anything but OK leaves the old file
## exactly as it was and no pending file behind.
##
## AND WHERE AND AS THE FILE IS (robustness campaign of 2026-10-12): a
## rename replaces whatever sits at the path, so
## - a LINK (a deck kept in a synced folder, a settings.cfg in a dotfiles
##   repository) is followed to the file it names, and the pending file
##   is written beside THAT file — the link stays a link and the file it
##   names is the one that changes;
## - a file the player made READ-ONLY to keep it as it is is refused
##   ([constant ERR_FILE_NO_PERMISSION]) rather than replaced;
## - a rewritten file keeps its mode (an `rw-------` settings.cfg stays
##   private);
## - two writers of one file at once (two game instances on one profile)
##   never share a pending file: each process and thread has its own, so
##   the file that lands is always one whole version.
static func write_atomically(path: String, bytes: PackedByteArray) -> Error:
	var target := _followed(path)
	var mode := 0
	if FileAccess.file_exists(target):
		if _read_only(target):
			return ERR_FILE_NO_PERMISSION
		mode = _mode_of(target)
	var pending := _pending_beside(target)
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		var why := FileAccess.get_open_error()
		return why if why != OK else ERR_FILE_CANT_WRITE
	var stored := file.store_buffer(bytes)
	file.flush()
	var err := file.get_error()
	file.close()
	if err == OK and not stored:
		err = ERR_FILE_CANT_WRITE
	if err == OK:
		var check := FileAccess.open(pending, FileAccess.READ)
		if check == null or check.get_length() != bytes.size():
			err = ERR_FILE_CANT_WRITE
		if check != null:
			check.close()   # closed before the rename: Windows will not move an open file
	# Only where it differs: a card formatted FAT (a handheld's) gives
	# every file the one mode its mount says and refuses to change it.
	if err == OK and mode != 0 and _mode_of(pending) != mode:
		FileAccess.set_unix_permissions(pending, mode)
	if err == OK:
		err = DirAccess.rename_absolute(pending, target)
	if err != OK and FileAccess.file_exists(pending):
		DirAccess.remove_absolute(pending)
	return err


## The pending file [method write_atomically] writes for [param path]
## from the calling thread: beside the file a link names, tagged with
## this process and thread. Tests take this name with a folder to make a
## write fail on purpose.
static func pending_path(path: String) -> String:
	return _pending_beside(_followed(path))


static func _pending_beside(target: String) -> String:
	return "%s%s.%d.%d" % [target, PENDING_TAIL, OS.get_process_id(), OS.get_thread_caller_id()]


## HALF-WRITTEN FILES ARE CLEARED AWAY, A DAY LATER (campaign of
## 2026-11-26). A game killed, crashed or cut from power in the moment
## [method write_atomically] writes leaves its pending file beside the
## real one — `x.json.tmp.12345.67` — and nothing ever removed it: its
## name holds the process and thread that wrote it, and no later run has
## those. A cut copy of a skin zip so left the zip's whole size behind.
##
## Removed here, and how many: the plain files of [param folder] itself
## (no folder under it, no link) whose name ends as [method pending_path]
## ends one — [constant PENDING_TAIL], a number, a number — and that were
## last written more than [param older_than] seconds before [param now]
## (the clock's time when negative). A day by default: no write lasts
## that long, so a file another instance is writing this minute is never
## touched, and no file of any other name ever is.
const PENDING_STALE_SECONDS := 24 * 60 * 60

static func sweep_pending(folder: String, now := -1.0, older_than := PENDING_STALE_SECONDS) -> int:
	var dir := DirAccess.open(folder)
	if dir == null:
		return 0
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	var removed := 0
	for name in dir.get_files():
		if not is_pending_name(name) or dir.is_link(name):
			continue
		var at := folder.path_join(name)
		var written := FileAccess.get_modified_time(at)
		if written > 0 and now - written > older_than and DirAccess.remove_absolute(at) == OK:
			removed += 1
	return removed


## Whether [param name] is a pending file's: `<file>.tmp.<digits>.<digits>`.
static func is_pending_name(name: String) -> bool:
	var at := name.rfind(PENDING_TAIL + ".")
	if at <= 0:
		return false
	var numbers := name.substr(at + PENDING_TAIL.length() + 1).split(".")
	if numbers.size() != 2:
		return false
	for number in numbers:
		if number == "" or number.length() > 20:
			return false
		for i in number.length():
			var code := number.unicode_at(i)
			if code < 48 or code > 57:
				return false
	return true


## [param path], or the file it names when it is a link — through a chain
## of links, a relative one read from the link's own folder. Sixteen deep
## at most, as a loop of links must end somewhere.
static func _followed(path: String) -> String:
	var at := path
	for _hop in 16:
		var dir := DirAccess.open(at.get_base_dir())
		if dir == null or not dir.is_link(at.get_file()):
			return at
		var named := dir.read_link(at.get_file())
		if named == "":
			return at
		if named.is_relative_path():
			named = ProjectSettings.globalize_path(at.get_base_dir()).path_join(named).simplify_path()
		at = named
	return at


## The file's owner may not write it: the read-only attribute on Windows,
## the owner's write bit elsewhere. A platform that reports no mode at
## all (0) is not read as read-only.
static func _read_only(target: String) -> bool:
	if OS.get_name() == "Windows":
		return FileAccess.get_read_only_attribute(target)
	var mode := _mode_of(target)
	return mode != 0 and (mode & 128) == 0      # 128 = 0o200, the owner's write bit


## The file's permission bits (0o7777), or 0 where the platform has none.
static func _mode_of(target: String) -> int:
	if OS.get_name() == "Windows":
		return 0
	return FileAccess.get_unix_permissions(target) & 4095


## Write out whatever [method set_value] was asked not to. A no-op when
## nothing is waiting, so it is safe to call from every place a drag
## might end.
static func flush() -> void:
	if not _dirty:
		return
	_ensure()
	_save()


## For tests: is a value waiting to be written?
static func is_dirty() -> bool:
	return _dirty


## Read the file again and forget what is in memory.
##
## For a tool that PUT THE FILE BACK behind this class's back — the duel
## soak restores `user://settings.cfg` byte for byte after fuzzing the
## live options panel — the cached [ConfigFile] would otherwise go on
## answering with what the fuzzer wrote.
##
## NOT `reload` (renamed 2026-10-03): called on the class, `Settings.reload()`
## resolved to Godot's own Script.reload — it RECOMPILED this script, which
## forgot the cache by accident and never ran this body.
static func reload_file() -> void:
	_dirty = false
	_load()


## Remove a key so the built-in default applies again. Tests use this to
## leave no trace (writing the old value back would MATERIALIZE a default
## into the player's file — that bug shipped a "fan" hand once).
static func clear_value(key: String) -> void:
	_ensure()
	if _config.has_section_key("options", key):
		_config.erase_section_key("options", key)
		_changed[key] = []
		_save()


static func has_value(key: String) -> bool:
	_ensure()
	return _config.has_section_key("options", key)


## WHAT WENT WRONG WITH THE FILE, IN THE PLAYER'S WORDS (robustness
## campaign of 2026-10-12), or "" when nothing did. A settings.cfg that
## would not parse, one that could not be read, and a save that failed
## were said on stderr only — which a Steam Deck, an ArkOS handheld or
## the Quest never shows: the options below a bad line quietly started
## from their defaults, and a switch moved on a full or read-only card
## looked saved and was gone at the next start. The title screen shows
## this once ([method untold_problem]); the Options screen carries it as
## a line for as long as it holds.
static func problem() -> String:
	_ensure()
	var lines: Array[String] = []
	if _unwritable_reason != "":
		lines.append(("settings.cfg could not be read (%s), so the game leaves it "
			+ "as it is: options set now are not saved. Fix or remove it "
			+ "(%s) and start the game again.")
			% [_unwritable_reason, ProjectSettings.globalize_path(PATH)])
	elif _dirty and _save_error != OK:
		lines.append("Options could not be saved (%s). Changes made now last until the game closes."
			% _why_not_saved(_save_error))
	if _kept_aside_as != "" and _kept_while_running:
		lines.append(("settings.cfg was changed while the game ran into a file "
			+ "the game could not read, so the game saved its own options over "
			+ "it. The changed file is kept as %s.") % ProjectSettings.globalize_path(_kept_aside_as))
	elif _kept_aside_as != "":
		lines.append(("settings.cfg had a line the game could not read, so the "
			+ "options from that line on started from their defaults. Your file "
			+ "is kept as %s — fix the line there and copy it back, or set "
			+ "those options again.") % ProjectSettings.globalize_path(_kept_aside_as))
	return "\n".join(lines)


## [method problem] the first time it is asked for each problem, and ""
## after — the title screen's notice, once per problem and start.
static func untold_problem() -> String:
	var now := problem()
	if now == "" or now == _told:
		return ""
	_told = now
	return now


static func _why_not_saved(err: Error) -> String:
	match err:
		ERR_FILE_NO_PERMISSION:
			return "settings.cfg or its folder is read-only"
		ERR_FILE_CANT_OPEN, ERR_CANT_CREATE:
			return "its folder cannot be written"
		ERR_FILE_CANT_WRITE:
			return "the disk did not take the file; it may be full"
	return error_string(err)


# Typed accessors for the options the game actually has.

## Numbered gameplay card packs the player has switched on. Availability
## is deliberately NOT part of this value: keeping an id here means a pack
## the player enabled comes back on automatically when its ZIP returns.
static func enabled_card_packs() -> Array[String]:
	var raw: Variant = get_value("enabled_card_packs", [])
	var out: Array[String] = []
	if raw is Array or raw is PackedStringArray:
		for value in raw:
			# AN ENTRY IS TEXT OR NOTHING (review 2026-10-21, ui-2). A pack
			# id is `pack-N`; `String(8)` is a script error in this engine,
			# and a hand-typed `8` aborted this reader at every start and
			# turned the VALID ids beside it off as well. [method coerce]
			# reads text as text and anything else as "", which is skipped.
			var id := String(coerce(value, "")).strip_edges()
			if id != "" and not out.has(id):
				out.append(id)
	return out


## Persist the enabled-pack ids without materialising an empty default.
static func set_enabled_card_packs(ids: Array[String]) -> void:
	var clean: Array[String] = []
	for value in ids:
		var id := String(value).strip_edges()
		if id != "" and not clean.has(id):
			clean.append(id)
	if clean.is_empty():
		clear_value("enabled_card_packs")
	else:
		set_value("enabled_card_packs", clean)

## `Sound &Effects` — entry 9 of `@DECKSURFACE_STANDALONE`
## (`s30/assets/text/Menus.txt:169-179`) and of `@MAINMENU_STANDALONE`
## (`:218-228`). The 1997 game had no options SCREEN; this switch and the
## one below it lived on the deck builder's own menu, and the deck builder
## still writes them there ([DeckBuilderScreen]). The `[QoL]` Options
## screen is a second VIEW of these two keys, never a second copy.
static func sound_enabled() -> bool:
	return get_value("sound_enabled", true)

## `&Music` — entry 8 of the same two tags, and persisted by the original
## under that literal name: `cfg_write_int(global_cfg_music ? 1 : 0,
## "Music")` (`shandalar-src/src/deck/deckdll.cpp:1296`). Separate from
## [method sound_enabled] because the original separated them — a player
## who wants the table to keep clicking with the tune off could always
## have that.
static func music_enabled() -> bool:
	return get_value("music_enabled", true)

## [QoL] The 1997 game had no volume control of its own — `&Music` and
## `Sound &Effects` are on/off and nothing else. These two ride the
## [GameAudio] buses, so moving one is audible in a duel already running.
static func music_volume_db() -> float:
	return get_value("music_volume_db", -14.0)

## [QoL] See [method music_volume_db].
static func sfx_volume_db() -> float:
	return get_value("sfx_volume_db", -6.0)

## [QoL] `Transitions` on the Options screen (the owner, 2026-10-27, H7):
## the adventure's 1997 picture effects — a town's picture zooming in, a
## castle's and a lair's coming in tile by tile, a creature's face —
## played ([TileReveal]), short and skipped by any click or key. On by
## default; off, every picture is simply there.
static func transitions() -> bool:
	return get_value("transitions", true)

## [QoL] `Cursor color` on the Options screen (the owner, 2026-11-10:
## *"One normal cursor for all. Only setting that would be useful is all
## ingame cursor colours (now it is golden but lets also have some colors
## available)"*): the colour the adventure's own pointers wear
## ([WorldCursors]) — the arrow, the hand, the four arrows, the walker, the
## sword's hilt and the gold on the places. The duel's targeting crosshair
## keeps 1997's colours (*"Colourchange should ignore duel crosshair"*), and
## menus and the duel keep the system arrow. Gold, the pointers' own, by
## default. Every pointer is worn at its one, normal size: the `Hi-res
## cursors` switch of 0.60.18 is gone (*"remove high res switch, use normal
## size"*), and a settings file that still names it is simply not read.
const CURSOR_COLOR := "cursor_color"
## The colours offered, in the Options list's order (a name is what is
## stored).
const CURSOR_COLORS := {
	"Gold": Color8(236, 196, 116),
	"Electric blue": Color8(56, 170, 255),
	"Green": Color8(96, 204, 92),
	"Red": Color8(226, 66, 54),
	"Orange": Color8(246, 150, 42),
	"Purple": Color8(170, 98, 234),
	"White": Color8(246, 246, 246),
	"Black": Color8(30, 30, 30),
}

## The chosen cursor colour's name (one of [constant CURSOR_COLORS]; Gold
## when nothing, or nothing known, is stored).
static func cursor_color_name() -> String:
	var stored: Variant = get_value(CURSOR_COLOR, "Gold")
	return String(stored) if stored is String and CURSOR_COLORS.has(stored) else "Gold"

## The chosen cursor colour ([method cursor_color_name]).
static func cursor_color() -> Color:
	return CURSOR_COLORS[cursor_color_name()]

## [1997] `Choose mana by hand` on the Options screen (GitHub issue #24,
## 2026-12-08): a single click on a spell or ability waits for the player to
## choose the mana that pays it, as the 1997 click did (the duel screen's
## PAYING mode); a double-click pays automatically. Off by default: off,
## floating mana pays first, as it always has here, and the click waits only
## where the pool leaves a choice of color (GitHub issue #64, [method
## ManaPool.choice_left]). Shift+click chooses the mana once whatever this says.
const CHOOSE_MANA := "choose_mana_by_hand"

## Whether a single click chooses the mana ([constant CHOOSE_MANA]).
static func choose_mana_by_hand() -> bool:
	return bool(get_value(CHOOSE_MANA, false))

## `[QoL]` `Take back mana`, the last row of the Options screen (the owner,
## 2026-12-15: "put on/off switch in options at the bottom"): a click on a
## land just tapped untaps it and takes its mana back, and Cancel gives back
## the lands tapped for the spell it cancels — only for a tap that did
## nothing but add mana, while that mana is still in the pool and nothing
## else has happened ([ManaTakeback]). Off by default: 1997 had no undo. A
## local table's only (the computer, a hotseat); an SGManalink table plays
## as with it off.
const TAKE_BACK_MANA := "take_back_mana"

## Whether a mana tap may be taken back ([constant TAKE_BACK_MANA]).
static func take_back_mana() -> bool:
	return bool(get_value(TAKE_BACK_MANA, false))

## Seconds between AI actions in vs-AI play (demo mode has its own knob
## on the battle-setup screen). Held to the Options slider's range
## ([constant AI_PACE_LEAST] to [constant AI_PACE_MOST]; robustness campaign
## 2026-12-16, rshell-5): a hand-edited 100 showed the slider at its end and
## made the computer wait minutes before each act, 1e300 for good.
static func ai_pace() -> float:
	return clampf(get_value("ai_pace", 0.35), AI_PACE_LEAST, AI_PACE_MOST)

## The Options slider's ends ([method ai_pace]).
const AI_PACE_LEAST := 0.1
const AI_PACE_MOST := 1.5


# ------------------------------------------------- handheld defaults --

## THE HANDHELD'S OWN DEFAULTS (2026-09-27, the Steam Deck release). A
## launcher that knows the device it runs on — `packaging/handhelds/
## steam-deck.sh`, `arkos.sh` — exports [constant HANDHELD_ENV] with the
## device's name, and a setting the player has NEVER WRITTEN then reads
## the handheld's default instead of the desk's: full screen on (a
## handheld has no desktop to keep a window on), the click-to-enlarge
## card reader on (a 7-inch screen is what that row was made for), and
## the power saver on (a battery). Three keys and nothing else — and
## since 0.50.26 the reader is the desk's default too, so the handheld
## now differs from the desk in two of them: full screen and the power
## saver, the two things a Deck owner would otherwise set by hand on
## first run. The reader stays in the table so the handheld's word on it
## does not hang on the desk's. The file always wins: once the player has
## written a key, the launcher's word on it is never read again — so an
## Options choice made on the Deck is as durable as one made on the desk.
## The desk, with the variable unset, is exactly what it was. An Android
## build (the Meta Quest panel, 2026-09-29) has no launcher to name it and
## IS the handheld: the word there is `android` unless the variable says
## otherwise.
const HANDHELD_ENV := "SHANDALAR_HANDHELD"
const ANDROID_HANDHELD := "android"
const HANDHELD_DEFAULTS := {
	"fullscreen": true,
	"fullscreen_cards": true,
	"power_saver": true,
}


## The handheld the launcher named, `android` on an Android build the
## variable does not name, or "" on a desk.
static func handheld() -> String:
	var named := OS.get_environment(HANDHELD_ENV).strip_edges()
	if named == "" and OS.has_feature("android"):
		return ANDROID_HANDHELD
	return named


## The built-in default for [param key]: the handheld's where the
## launcher named one and [constant HANDHELD_DEFAULTS] has a word,
## [param desktop] everywhere else. A stored value is not consulted
## here — [method get_value] reads the file over whatever this says.
static func default_for(key: String, desktop: Variant) -> Variant:
	if handheld() != "" and HANDHELD_DEFAULTS.has(key):
		return HANDHELD_DEFAULTS[key]
	return desktop


## [QoL] `Full screen` on the Options screen — see [GameDisplay] for what
## 1997 had instead (nothing but `M&inimize` and a frameless-window
## config key). Off by default: the game has always opened into a window,
## and a default that changed under the owner would be a surprise, not a
## setting. On by default under a handheld launcher
## ([method default_for]).
static func fullscreen() -> bool:
	return get_value("fullscreen", default_for("fullscreen", false))


## [QoL] Optional click-to-enlarge for the duel and Deck Builder showcases.
## Reading the default never writes it to the player's settings file.
## On by default everywhere since 0.50.26 (the owner, 2026-10-15: *"Full
## screen card on click should be default on"*); before that only under a
## handheld launcher ([method default_for]), which still says on. A player
## who switched it off has `false` written and keeps it.
static func fullscreen_cards() -> bool:
	return get_value("fullscreen_cards", default_for("fullscreen_cards", true))


## [QoL] `Power saver` on the Options screen — [member OS.low_processor_usage_mode]:
## redraw only when something on the screen changed and rest between
## frames. Off by default on a desk, where a card game already costs
## the GPU nothing worth saving; on by default under a handheld
## launcher, where every idle frame is battery ([method default_for]).
## Applied by [GameDisplay].
static func power_saver() -> bool:
	return get_value("power_saver", default_for("power_saver", false))


## [QoL] `Pad pointer` on the Options screen — `auto`, `on` or `off`;
## see the `PadControls` autoload for what each means. `auto` by
## default: a desk with no controller never sees the layer, a Steam
## Deck in its gamepad layout always does, and neither has to be told.
static func pad_pointer() -> String:
	var value: Variant = get_value("pad_pointer", "auto")
	return value if value is String and value in ["auto", "on", "off"] else "auto"


## [QoL] `Pad pointer goes to the choice` on the Options screen (campaign
## 2026-12-30, two players' reports): the pad's pointer goes to what a spell,
## an attack or a window asks for, and the D-pad stops at the answers (the
## `PadControls` autoload). On; off is the free pointer as it was.
static func pad_jumps() -> bool:
	return get_value("pad_jumps", true) == true


## [QoL] `On-screen keyboard` on the Options screen — `auto`, `on` or
## `off`; see the `ScreenKeyboard` autoload for what each means. `auto`
## by default: a handheld without a keyboard of its own sees the board
## (2026-10-02, the ArkOS tester with no USB keyboard), a desk never.
static func screen_keyboard() -> String:
	var value: Variant = get_value("screen_keyboard", "auto")
	return value if value is String and value in ["auto", "on", "off"] else "auto"


## [QoL] `Touch controls` on the Options screen — `auto`, `on` or `off`;
## see the `TouchControls` autoload for what each means. `auto` by
## default: a desk with a mouse never sees the layer, a tablet always
## does, and neither has to be told.
static func touch_controls() -> String:
	var value: Variant = get_value("touch_controls", "auto")
	return value if value is String and value in ["auto", "on", "off"] else "auto"


## How the player's own hand renders on the duel screen:
## "stack" — the ORIGINAL's draggable list window, one name+cost strip per
##           card, enlarged card in the sidebar dock on hover (DEFAULT —
##           the faithful mode), or
## "fan"   — the arc of overlapping cards.
static func hand_style() -> String:
	return get_value("hand_style", "stack")


## One RULES FORK, by its RulesOptions key ("mana_burn",
## "attackers_revocable", ...). Where the 1997 ruleset and modern Magic
## disagree, the player chooses. The player default is
## RulesOptions.DEFAULT_PRESET — modern with mana burn on (2026-09-13
## playtest); the engine's own fresh state and its explicit Modern preset
## stay modern. An explicit saved false always wins, and reading never
## writes a default.
static func rule(key: String) -> bool:
	var defaults := RulesOptions.new()
	defaults.set_preset(RulesOptions.DEFAULT_PRESET)
	return get_value("rule_" + key, defaults.get_fork(key))


## Set one rules fork (see [method rule]). `persist` is [method set_value]'s:
## the Options screen's preset sets every fork in one gesture and writes
## the file once, through [method flush].
static func set_rule(key: String, value: bool, persist := true) -> void:
	set_value("rule_" + key, value, persist)


## Last dragged position of the stacked-hand window (see StackHand); it is
## written only when a drag ends. Unset, the window stands at its HOME:
## against the right edge of the screen, its title bar just BELOW the seam
## (the board's midpoint), growing downward — and the land and artifact
## rows end beside it (the owner's pick of 2026-12-15;
## [method DuelScreen.hand_home], which reads the screen's real size; the
## value here is that home on 1280 x 800). Until then it was (1062, 412),
## which lay over the land column.
static func hand_stack_pos() -> Vector2:
	return get_value("hand_stack_pos", Vector2(1120, 412))


## Last dragged position of the OPPONENT's hand window (the same
## StackHand, bar only while their hand is hidden). Default: where the
## board's own row used to hang the plate — bottom-right of the
## opponent's half, level with their creature row, clear of the player's
## window on the right — so nothing moves until it is dragged.
static func opp_hand_stack_pos() -> Vector2:
	return get_value("opp_hand_stack_pos", Vector2(918, 351))
