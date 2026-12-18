extends GameTest
## LAYER 4's FLOATING STATICS SAY WHAT THEY WRITE (bug-fix campaign
## 2026-12-18, fduel; hduel-2).
##
## Melting now declares that it reads `type:land` (CR 613.8a), and a layer-4
## writer that declares nothing "writes every type" — so Melting waited for
## Arcum's Weathervane's floating "becomes snow" and applied last whatever
## the timestamps: a land the Weathervane made snow after Melting arrived
## stayed non-snow. Making a land snow changes neither what Melting applies
## to nor what it does, so there is no dependency and timestamps decide (CR
## 613.7): the newer effect wins. The Weathervane's floater now declares
## that it writes the snow supertype alone.
##
## The census of tests/unit/test_c1218o_olayer_layer_four.gd reads the
## printed statics only; a floating one is built as a spell or an ability
## resolves, so it is found here in the source instead: every static handed
## to [method ContinuousEffects.add_floating_static] or [method
## MtgGame.queue_next_turn_static] that changes types (layer 4, not a land
## retyper) declares what it writes, and every static handed over by name
## rather than built in the call is classified below.

const SNOW := Mtg.Supertype.SNOW


## Ice Age (Melting, Arcum's Weathervane) for the file, once.
var _pack_was_on := false


func before_all() -> void:
	CardRegistry.ensure_loaded()
	_pack_was_on = CardPacks.is_enabled("pack-3")
	if not _pack_was_on:
		CardPacks.set_enabled("pack-3", true)


func after_all() -> void:
	if not _pack_was_on:
		CardPacks.set_enabled("pack-3", false)


func before_each() -> void:
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func _snow(inst: CardInstance) -> bool:
	return (inst.cur_supertypes & SNOW) != 0


## The Weathervane's "{2}, {T}: Target nonsnow basic land becomes snow."
func _make_snow(vane: CardInstance, land: CardInstance) -> void:
	add_mana(0, Mtg.ManaColor.C, 2)
	assert_ok(g.activate_ability(0, vane, 1, [TargetRef.card(land)]))
	resolve_stack()


# ------------------------------------------- Melting and the Weathervane --

func test_a_weathervane_newer_than_melting_makes_the_land_snow() -> void:
	put_battlefield(0, "Melting")
	var vane := put_battlefield(0, "Arcum's Weathervane")
	var mountain := put_battlefield(1, "Mountain")
	assert_false(_snow(mountain), "precondition")
	_make_snow(vane, mountain)
	assert_true(_snow(mountain),
		"the newer effect wins: making a land snow does not change what Melting applies to")
	var other := put_battlefield(1, "Snow-Covered Mountain")
	assert_false(_snow(other), "Melting still melts every other land")


func test_melting_newer_than_a_weathervane_melts_the_land() -> void:
	var vane := put_battlefield(0, "Arcum's Weathervane")
	var mountain := put_battlefield(1, "Mountain")
	_make_snow(vane, mountain)
	assert_true(_snow(mountain), "precondition: the Weathervane made it snow")
	put_battlefield(0, "Melting")
	assert_false(_snow(mountain), "the newer Melting wins")


func test_the_weathervanes_floater_writes_only_the_snow_supertype() -> void:
	var vane := put_battlefield(0, "Arcum's Weathervane")
	var mountain := put_battlefield(1, "Mountain")
	_make_snow(vane, mountain)
	var floater: StaticAbility = null
	for entry in g.continuous._floating_statics:
		if (entry["ability"] as StaticAbility).changes_types:
			floater = entry["ability"]
	assert_not_null(floater, "the Weathervane's floating static")
	if floater == null:
		return
	assert_eq(Array(floater.dependency_writes), [&"supertype:snow"])
	assert_eq(Array(floater.dependency_reads), [], "it reads nothing")


# ------------------------------------------------------- the census --

## Floaters handed over by name: where each is built and why it is not a
## layer-4 writer that must declare (or where its declaration lives). A new
## one fails until it is classified here.
const BY_NAME := {
	"cards/sets/2ed/cyclopean_tomb.gd: swamp_static.call()":
		"a land retyper (changing_land_types): its layer tries the other effect on the board",
	"cards/sets/por/_spells.gd: ability": "forestwalk (layer 6) or a blocking rule",
	"cards/sets/4ed/titania_s_song.gd: ability":
		"the Song's printed statics continued: the printed census holds their declarations",
	"cards/sets/vis/_misc.gd: peace": "Peace Talks: a rule, no type",
	"engine/mtg_game.gd: ability": "\"can't phase out\": no type",
	"engine/mtg_game.gd: entry.ability":
		"the next-turn statics: each is classified at its queue_next_turn_static",
}

## Built in the call, changes types and declares nothing: none should, but
## a file this campaign does not own keeps its own until it is tidied.
## Thran Forge's "is an artifact in addition to its other types until end
## of turn" writes `type:artifact` alone; no layer-4 reader writes that
## type, so its waiting reader (the Song, Animate Artifact) reaches the
## same board either way.
const UNDECLARED := {
}


func test_every_floating_layer_four_static_says_what_it_writes() -> void:
	var paths: Array[String] = []
	_scripts_under("res://cards", paths)
	_scripts_under("res://engine", paths)
	var missing: Array[String] = []
	var unclassified: Array[String] = []
	var named_seen := {}
	var undeclared_seen := {}
	var inline_types := 0
	for path in paths:
		var text := FileAccess.get_file_as_string(path)
		var short := path.trim_prefix("res://")
		for call in [["add_floating_static(", 1], ["queue_next_turn_static(", 2]]:
			var from := 0
			while true:
				var at := text.find(String(call[0]), from)
				if at < 0:
					break
				from = at + 1
				var line_start := text.rfind("\n", at) + 1
				var head := text.substr(line_start, at - line_start)
				if head.strip_edges().begins_with("#") or head.contains("func "):
					continue
				var args := _call_args(text, at + String(call[0]).length() - 1)
				if args.size() <= int(call[1]):
					unclassified.append("%s: %s (no ability argument)" % [short, call[0]])
					continue
				var ability := _squeeze(String(args[int(call[1])]))
				if not ability.contains("StaticAbility."):
					var key := "%s: %s" % [short, ability]
					named_seen[key] = true
					if not BY_NAME.has(key):
						unclassified.append(key)
					continue
				var layer_four := (ability.contains(".changing_types()")
					or ability.contains(".reading_card_types()")) \
					and not ability.contains(".changing_land_types()")
				if not layer_four:
					continue
				inline_types += 1
				if ability.contains(".declaring_dependency("):
					continue
				if UNDECLARED.has(short):
					undeclared_seen[short] = true
				else:
					missing.append("%s: %s" % [short, ability.left(80)])
	assert_gt(paths.size(), 100, "the scan read the card and engine scripts")
	assert_gt(inline_types, 1, "the scan found the floating layer-4 statics")
	assert_eq(missing, [] as Array[String],
		"declare what these write (StaticAbility.declaring_dependency)")
	assert_eq(unclassified, [] as Array[String],
		"classify these floaters (BY_NAME): built elsewhere, handed over by name")
	for key in BY_NAME:
		assert_true(named_seen.has(key), "BY_NAME entry still in the source: " + key)
	for key in UNDECLARED:
		assert_true(undeclared_seen.has(key),
			"%s now declares what it writes: drop it from UNDECLARED" % key)


## The scan's own reading, on a made-up source: an undeclared layer-4
## floater is found, a declared one and a land retyper are not.
func test_the_scan_reads_a_call_across_lines_and_strings() -> void:
	var source := "\tg.continuous.add_floating_static(s, StaticAbility.new(_x.bind(1),\n" \
		+ "\t\t\"Becomes a (snow) land, \\\"really\\\".\").changing_types(),\n" \
		+ "\t\tContinuousEffects.Duration.INDEFINITE, -1, false, i.id)\n"
	var args := _call_args(source, source.find("("))
	assert_eq(args.size(), 6)
	var ability := _squeeze(String(args[1]))
	assert_true(ability.contains(".changing_types()"))
	assert_false(ability.contains(".declaring_dependency("))
	assert_eq(_squeeze(String(args[5])), "i.id")


# ------------------------------------------------------------ helpers --

func _scripts_under(dir: String, out: Array[String]) -> void:
	for file_name in DirAccess.get_files_at(dir):
		if file_name.ends_with(".gd"):
			out.append(dir.path_join(file_name))
	for sub in DirAccess.get_directories_at(dir):
		_scripts_under(dir.path_join(sub), out)


## The top-level arguments of the call whose "(" is at [param open], as
## written (strings and nested calls kept whole).
func _call_args(text: String, open: int) -> Array:
	var out: Array = []
	var depth := 0
	var quote := ""
	var escaped := false
	var current := ""
	var i := open
	while i < text.length():
		var c := text[i]
		i += 1
		if quote != "":
			current += c
			if escaped:
				escaped = false
			elif c == "\\":
				escaped = true
			elif c == quote:
				quote = ""
		elif c == "\"" or c == "'":
			quote = c
			current += c
		elif c == "#":
			# A comment inside the call runs to the end of its line.
			var end := text.find("\n", i)
			i = text.length() if end < 0 else end
		elif c == "(":
			depth += 1
			if depth > 1:
				current += c
		elif c == ")":
			depth -= 1
			if depth == 0:
				out.append(current)
				return out
			current += c
		elif c == "," and depth == 1:
			out.append(current)
			current = ""
		else:
			current += c
	return out


## [param code] without whitespace or line continuations.
func _squeeze(code: String) -> String:
	var out := ""
	for c in code:
		if c != " " and c != "\t" and c != "\n" and c != "\r" and c != "\\":
			out += c
	return out
