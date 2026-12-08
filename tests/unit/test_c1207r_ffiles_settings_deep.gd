extends GutTest
## A SETTINGS FILE NESTED DEEPER THAN ANY IS (robustness campaign of
## 2026-12-07, R2). The engine's reader of a ConfigFile goes one call deeper
## for each `[` or `{` of a value and has no limit: a settings.cfg with a
## value nested ~30,000 deep (60 KB — a file taken from someone else, a
## whole profile or portable folder, to reproduce a report) overflowed the
## stack, and the game died at every start until the file was found and
## deleted by hand. [method Settings.safe_text] now cuts the text where a
## value nests past [constant DEEPEST] levels, so the file takes the
## road of any file that will not parse: the keys above are read, the file
## is kept aside, the title says so.
##
## The tests keep to a few hundred levels — past the limit, far inside what
## the engine reads safely — and parse in memory; the one test that writes
## settings.cfg writes the runner's own test profile and restores it.

const SETTINGS := "user://settings.cfg"
const DEEP := 300
## The deepest a value of a settings file may nest (the lead, 2026-12-07:
## "past 64 levels" is the road of a broken file).
const DEEPEST := 64

var _had := false
var _old := PackedByteArray()


func before_all() -> void:
	Settings.flush()
	_had = FileAccess.file_exists(SETTINGS)
	if _had:
		_old = FileAccess.get_file_as_bytes(SETTINGS)


func after_each() -> void:
	Engine.print_error_messages = true


func after_all() -> void:
	_restore_settings()


func _restore_settings() -> void:
	if _had:
		Settings.write_atomically(SETTINGS, _old)
	elif FileAccess.file_exists(SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	for name in DirAccess.get_files_at("user://"):
		if name.begins_with("settings.cfg.bad"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + name))
	Settings.reload_file()


static func _nest(depth: int) -> String:
	return "[".repeat(depth) + "]".repeat(depth)


## How deep [param value] nests: 0 for a value that holds nothing, one more
## for each Array or Dictionary around it (keys counted too).
static func _depth(value: Variant) -> int:
	var most := 0
	if value is Array:
		for item: Variant in value:
			most = maxi(most, _depth(item))
		return most + 1
	if value is Dictionary:
		for key: Variant in value:
			most = maxi(most, maxi(_depth(key), _depth(value[key])))
		return most + 1
	return 0


## The deepest value [param config] read.
static func _deepest(config: ConfigFile) -> int:
	var most := 0
	for section in config.get_sections():
		for key in config.get_section_keys(section):
			most = maxi(most, _depth(config.get_value(section, key)))
	return most


## [param text] parsed: `[error, the deepest value read, the ConfigFile]`.
static func _parsed(text: String) -> Array:
	var config := ConfigFile.new()
	var err := config.parse(text)
	return [err, _deepest(config), config]


# ------------------------------------------------------------- the limit --

func test_a_value_nested_past_the_limit_takes_the_road_of_a_broken_file() -> void:
	var text := "[options]\nmusic_volume=0.25\nhand_style=\"stack\"\nx=" + _nest(DEEP) + "\nai_pace=0.5\n"
	Engine.print_error_messages = false
	var raw := _parsed(text)
	assert_eq([raw[0], raw[1]], [OK, DEEP], "control: the engine reads it as deep as it goes")
	var safe := Settings.safe_text(text)
	var read := _parsed(safe)
	Engine.print_error_messages = true
	assert_ne(safe, text, "the text is cut")
	assert_ne(read[0], OK, "and does not parse")
	assert_lte(int(read[1]), DEEPEST, "nothing read nests past the limit")
	var config: ConfigFile = read[2]
	assert_eq(config.get_value("options", "music_volume"), 0.25, "the keys above are read")
	assert_eq(config.get_value("options", "hand_style"), "stack")
	assert_false(config.has_section_key("options", "x"), "the deep value is not")
	assert_true(safe.length() < text.length() / 2, "and the rest is never parsed: %d of %d" % [safe.length(), text.length()])


func test_a_value_as_deep_as_the_limit_is_read_as_it_is() -> void:
	var text := "[options]\nx=" + _nest(DEEPEST) + "\n"
	assert_eq(Settings.safe_text(text), text, "64 levels: unchanged")
	assert_eq(_parsed(text)[1], DEEPEST)
	var more := "[options]\nx=" + _nest(DEEPEST + 1) + "\n"
	assert_ne(Settings.safe_text(more), more, "65: cut")


func test_honest_files_are_not_changed() -> void:
	# Many lists (more opening brackets than the limit), parentheses, and
	# brackets in strings, keys and comments — all of a settings file's kinds.
	var lines := PackedStringArray(["; a comment [[[[ ]]]] \"", "[options]", "",
		"deck=\"Lost Things(s) [[[[[[ and ]]]] {{{ \\\" ]]]\"",
		"folder=\"C:\\\\Decks(1)\\\\x\"",
		"\"a key with spaces [[\"=1",
		"window=Vector2i(1280, 800)",
		"tint=Color(1, 0.5, 0.25, 1)",
		"names=PackedStringArray(\"[[\", \"))\", \"]]\")",
		"typed=Array[int]([1, 2, 3])",
		"map={\"a [\": [1, {\"b\": [2, 3]}], \"c\": [] }"])
	var list := PackedStringArray()
	for i in 100:
		list.append("[%d, \"]\", Vector2(%d, 1)]" % [i, i])
	lines.append("recent=[" + ", ".join(list) + "]")
	lines.append("deep=" + _nest(40))
	lines.append("[other]")
	lines.append("x=1.5e+3")
	var text := "\n".join(lines) + "\n"
	assert_gt(text.count("[") + text.count("{") + text.count("("), DEEPEST, "control: the long way is taken")
	assert_eq(_parsed(text)[0], OK, "control: the file parses")
	assert_eq(Settings.safe_text(text), text, "nothing changed")
	assert_eq(Settings.safe_text("[options]\nvolume=0.5\n"), "[options]\nvolume=0.5\n")


# ------------------------------------------------- no trick gets past it --

## Texts that nest [constant DEEP] levels by the engine's reading while a
## counter that took the brackets in strings, comments, keys or a
## section's name for real ones would see far fewer.
func _tricks() -> Dictionary:
	var d := DEEP
	return {
		"closers in strings": "[o]\nx=" + "[\"]]]]}}}))))\", ".repeat(d) + "1" + "]".repeat(d) + "\n",
		"closers in comments": "[o]\nx=" + "[ ; ]]]]}}})))\n".repeat(d) + "1" + "]".repeat(d) + "\n",
		"escaped quotes": "[o]\nx=" + "[\"\\\"]]]]\\\"\", ".repeat(d) + "1" + "]".repeat(d) + "\n",
		"string names": "[o]\nx=" + "[&\"]]]]\", @\"}}}}\", ".repeat(d) + "1" + "]".repeat(d) + "\n",
		"dictionaries": "[o]\nx=" + "{\"]]]}}}\": ".repeat(d) + "1" + "}".repeat(d) + "\n",
		"a quoted key of closers": "[o]\n\"" + "]".repeat(d) + "\"=" + _nest(d) + "\n",
		"a key of closers": "[o]\na" + "]".repeat(d) + "=" + _nest(d) + "\n",
		"a quote in a section's name": "[a\"]\nx=" + _nest(d) + "\ny=\"z\"\n",
		"an escaped bracket in a section's name": "[a\\]\"]\nx=" + _nest(d) + "\ny=\"z\"\n",
		"a section after a number": "[o]\na=1.5e+3[x\"]\ny=" + _nest(d) + "\nz=\"q\"\n",
		"a section after a word": "[o]\na=true[x\"]\ny=" + _nest(d) + "\nz=\"q\"\n",
		"a section after a key emptied": "[o]\nabc\"\"[x\"]\ny=" + _nest(d) + "\nz=\"q\"\n",
		"a quote in a comment of the keys": "[o]\n; \"\nx=" + _nest(d) + "\ny=\"z\"\n",
		"a typed list over lines": "[o]\nx=Array ; ]]]]]]\n [ Array ] ( " + _nest(d) + " )\n",
		"string lists": "[o]\nx=" + "[PackedStringArray(\"]]]\", \")))\"), ".repeat(d) + "1" + "]".repeat(d) + "\n",
	}


func test_no_trick_of_strings_comments_keys_or_names_gets_past() -> void:
	Engine.print_error_messages = false
	var tricks := _tricks()
	for name: String in tricks:
		var text: String = tricks[name]
		var raw := _parsed(text)
		assert_eq(raw[0], OK, "control, %s: the engine reads it" % name)
		assert_gt(int(raw[1]), DEEPEST, "control, %s: as deep as it goes (%d)" % [name, raw[1]])
		var safe := Settings.safe_text(text)
		var read := _parsed(safe)
		assert_ne(safe, text, "cut: " + name)
		assert_ne(read[0], OK, "does not parse: " + name)
		assert_lte(int(read[1]), DEEPEST, "nothing past the limit read: " + name)
	Engine.print_error_messages = true


func test_a_key_that_may_read_as_none_is_refused() -> void:
	# A quoted key of nothing but NUL escapes: whether the engine keeps it as
	# a key or as none decides whether a `[` after it opens a section — so the
	# file is refused rather than guessed at.
	var text := "[o]\nkept=1\n\"\\u0000\"[x\"]\ny=" + _nest(DEEP) + "\nz=\"q\"\n"
	Engine.print_error_messages = false
	var safe := Settings.safe_text(text)
	var read := _parsed(safe)
	Engine.print_error_messages = true
	assert_ne(safe, text)
	assert_ne(read[0], OK)
	assert_lte(int(read[1]), DEEPEST)
	assert_eq((read[2] as ConfigFile).get_value("o", "kept"), 1, "the keys above are read")


## Texts made at random of every piece the engine reads differently —
## sections, keys quoted and not, comments, strings with brackets and
## escapes, numbers, words, constructors, typed lists, lists and maps nested
## up to 100 deep — and held to three rules: a text the engine reads past
## the limit is always cut; a cut text never parses; a text that parses and
## nests no deeper than the limit (its parentheses counted) is never changed.
func test_texts_made_at_random_keep_the_three_rules() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 120712
	var past := 0
	var cut := 0
	var honest := 0
	var wrong := PackedStringArray()
	Engine.print_error_messages = false
	for i in 1500:
		var made := _random_text(rng)
		var text: String = made[0]
		var nest: int = made[1]
		var raw := _parsed(text)
		var safe := Settings.safe_text(text)
		if raw[0] == OK and int(raw[1]) > DEEPEST:
			past += 1
			if safe == text:
				wrong.append("read %d deep and not cut:\n%s" % [raw[1], text.left(600)])
		if safe != text:
			cut += 1
			var read := _parsed(safe)
			if read[0] == OK or int(read[1]) > DEEPEST:
				wrong.append("cut and still read (%s, %d deep):\n%s" % [error_string(read[0]), read[1], text.left(600)])
		if raw[0] == OK and nest <= DEEPEST:
			honest += 1
			if safe != text:
				wrong.append("honest (%d deep) and cut:\n%s" % [nest, text.left(600)])
	Engine.print_error_messages = true
	gut.p("random texts: %d read past the limit, %d cut, %d honest" % [past, cut, honest])
	assert_eq(wrong.size(), 0, "\n---\n".join(wrong.slice(0, 5)))
	assert_gt(past, 100, "control: many go past the limit")
	assert_gt(honest, 300, "control: many honest ones")


const _NAMES := ["options", "a\"", "x;y", "a\\]b\"", "q[[", "n \"]] ;"]
const _KEYS := ["k", "\"q k\"", "\"\"", "a]]", "a[[", "\"]]}}\"", "abc\"\"", "; c\"\nk", "\"\\\"]]\"", "a;\"\nb"]
const _SCALARS := ["1", "-2.5e+3", "7.", "0", "true", "null", "nan", "inf", "-inf", "#ff8800",
	"\"a\"", "\"]]]\"", "\"\\\"]\\\\\"", "&\"}}\"", "@\"((\"", "\"; ]\"", "\"\\u005b\""]
const _SEPS := [", ", " ,\n", " ; c]]\"\n, ", ",\t"]


## A text and the most it nests as the cut counts it (parentheses too).
func _random_text(rng: RandomNumberGenerator) -> Array:
	var parts := PackedStringArray()
	var most := 0
	for line in rng.randi_range(1, 4):
		if rng.randf() < 0.25:
			parts.append("[" + String(_NAMES[rng.randi() % _NAMES.size()]) + "]")
			continue
		var value := _random_value(rng, rng.randi_range(0, 4))
		var lead: Array = value
		if rng.randf() < 0.35:
			lead = _chain(rng, lead, rng.randi_range(40, 100))
		most = maxi(most, int(lead[1]))
		var after: String = ["\n", "\n", " ; ]]\n", ""][rng.randi() % 4]
		parts.append(String(_KEYS[rng.randi() % _KEYS.size()]) + "=" + String(lead[0]) + after)
	return ["\n".join(parts) + "\n", most]


## A value `[text, nest]` of at most [param budget] levels of its own.
func _random_value(rng: RandomNumberGenerator, budget: int) -> Array:
	var roll := rng.randi() % (7 if budget > 0 else 2)
	match roll:
		0, 1:
			return [String(_SCALARS[rng.randi() % _SCALARS.size()]), 0]
		2:
			var items := PackedStringArray()
			var most := 0
			for i in rng.randi_range(0, 3):
				var item := _random_value(rng, budget - 1)
				items.append(item[0])
				most = maxi(most, int(item[1]))
			return ["[" + String(_SEPS[rng.randi() % _SEPS.size()]).join(items) + "]", most + 1]
		3:
			var pairs := PackedStringArray()
			var most := 0
			for i in rng.randi_range(0, 3):
				var key := _random_value(rng, 0)
				var item := _random_value(rng, budget - 1)
				pairs.append("%s: %s" % [key[0], item[0]])
				most = maxi(most, int(item[1]))
			return ["{" + ", ".join(pairs) + "}", most + 1]
		4:
			return [["Vector2(1, 2)", "PackedStringArray(\"]]\", \")\")", "Color(1, 0, 0, 1)", "Vector2 ; ]]\n(3, 4)"]
				[rng.randi() % 4], 1]
		5:
			var inner := _random_value(rng, budget - 1)
			# Array[...] ( [ ... ] ): the paren and the list each a level.
			return ["Array ; ]]\" \n[ Variant ] ( [" + String(inner[0]) + "] )", int(inner[1]) + 2]
		_:
			var item := _random_value(rng, budget - 1)
			return ["[ ; \"]]\n" + String(item[0]) + "]", int(item[1]) + 1]


## [param value] wrapped [param levels] deep in lists and maps whose
## strings and comments are full of brackets.
func _chain(rng: RandomNumberGenerator, value: Array, levels: int) -> Array:
	var open := ""
	var close := ""
	for i in levels:
		match rng.randi() % 4:
			0:
				open += "[\"]]]\", "
				close = "]" + close
			1:
				open += "{\"}}\": "
				close = "}" + close
			2:
				open += "[ ; ]]]\"\n"
				close = "]" + close
			_:
				open += "[&\"]]\", "
				close = "]" + close
	return [open + String(value[0]) + close, int(value[1]) + levels]


# -------------------------------------------------- the game's own reads --

func test_a_deep_settings_file_at_start_is_kept_aside_and_its_keys_above_read() -> void:
	var text := "[options]\nhand_style=\"stack\"\nx=" + _nest(DEEP) + "\nai_pace=0.25\n"
	Settings.write_atomically(SETTINGS, text.to_utf8_buffer())
	Engine.print_error_messages = false
	Settings.reload_file()
	var style: Variant = Settings.get_value("hand_style", "fan")
	var deep: Variant = Settings.get_value("x", null)
	Engine.print_error_messages = true
	assert_eq(style, "stack", "the keys above the line are read")
	assert_eq(deep, null, "the deep value is not")
	assert_eq(FileAccess.get_file_as_string(SETTINGS + ".bad"), text, "the file is kept aside as any that will not parse")
	assert_string_contains(Settings.problem(), "settings.cfg.bad")
	_restore_settings()


func test_a_deep_settings_file_changed_under_the_game_is_kept_aside_too() -> void:
	Settings.write_atomically(SETTINGS, "[options]\nhand_style=\"fan\"\n".to_utf8_buffer())
	Settings.reload_file()
	var text := "[options]\nhand_style=\"stack\"\nx=" + _nest(DEEP) + "\n"
	Settings.write_atomically(SETTINGS, text.to_utf8_buffer())
	Engine.print_error_messages = false
	Settings.set_value("ai_pace", 0.5)
	Engine.print_error_messages = true
	assert_eq(FileAccess.get_file_as_string(SETTINGS + ".bad"), text, "kept aside at the save's re-read")
	assert_eq(Settings.get_value("ai_pace", 0.0), 0.5, "the game's own change is written")
	assert_false(FileAccess.get_file_as_string(SETTINGS).contains("[[[["), "the deep value is not")
	_restore_settings()
