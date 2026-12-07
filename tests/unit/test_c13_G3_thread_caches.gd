extends GameTest
## THE STATICS THE DECK LAB'S THREADS SHARE (part C stage C3, h5-2). The
## Lab plays its games on a WorkerThreadPool, so a static a card or the AI
## writes is written by several games at once:
##  - [MirageTactics]' fragile cache, filled on the first "becomes the
##    target" creature — eight threads filling it crashed the process
##    (SIGSEGV, "double free or corruption") three runs in three; now under
##    its own lock, [EffectIntent]'s pattern;
##  - Coat of Arms' creature types, filled on the first ask — now built as
##    the script loads and read-only after;
##  - Reflecting Pool's census guard, one count for every thread — a Pool in
##    one game made nothing while another game's Pool took its census; now
##    kept by thread.
##  - (2026-12-06) the combo catalogue ([code]card_combos.gd[/code]
##    `recipes()`), a static Array assigned on the first ask: one thread
##    assigning it while others copied it gave them an Array with no data
##    (Godot's `Parameter "_fp" is null`, `Array::_ref`) and then signal 11
##    at the loop over it — the rare crash of the Deck Lab's live MCP test,
##    four times from 2026-12-02. Now one constant; and the AI's regexes made
##    on a first ask ([code]combat_reads.gd[/code], [code]own_goal.gd[/code])
##    are built as their scripts load. A scan keeps any static of
##    [code]engine/ai/[/code] from being filled outside its lock again.
##  - (2026-12-07) three more of those regexes, filled on a first ask just
##    after the function had let its lock go ([code]combat_reads.gd[/code]
##    `_evasion_rx`, `_weapon_rx`, `_global_rx`): the same crash, a hang or
##    a null read. The scan passed them because the function had taken a
##    lock somewhere above the line; it now asks whether a lock is HELD at
##    the line, sees `+=`, `x[a][b] =` and `x[k].append(` too, and reads
##    every script of [code]engine/[/code] and [code]cards/[/code].

const MT := preload("res://engine/ai/mirage_tactics.gd")
const CA := preload("res://cards/sets/exo/_artifacts.gd")
const LM := preload("res://cards/sets/tmp/_lands_mana.gd")
const COMBOS := preload("res://engine/ai/card_combos.gd")
const COMBAT_READS := preload("res://engine/ai/combat_reads.gd")
const OWN_GOAL := preload("res://engine/ai/own_goal.gd")
## Functions that write a static with no lock of their own, and why that is
## safe: each runs only inside its caller's lock. Keyed "path function".
const UNDER_A_CALLER_S_LOCK := {
	"engine/ai/combat_reads.gd _maker_line": "both callers, made_fleeting (via _read_maker) and made_for_a_turn, hold _makers_lock",
	"engine/ai/spell_timing.gd _regex": "every reader runs inside shape_of, under _lock",
}
const _LOADER := "written by the pool's one builder (_loader_id, set under _mutex) or a reconfiguration on the main thread after _settle(); other threads wait in ensure_loaded"
const _MAIN := "main thread only: the Deck Builder / duel screen / LAN; no Lab duel reaches it"
const _MAKER := "the card maker's (engine/community): main thread and the pool's one builder; no Lab duel runs it"
## Statics the scan finds written with no lock held at the line that are
## safe today, and why (threads hunt, 2026-12-07). Keyed "path static".
## A new entry needs the same proof: who writes it, on which thread.
const SAFE_STATICS := {
	"engine/card_registry.gd _cards": _LOADER,
	"engine/card_registry.gd _report": _LOADER,
	"engine/card_registry.gd _thread": "written under _mutex (an early-return unlock above it hides that from the line count)",
	"engine/card_registry.gd _retired": _LOADER,
	"engine/card_registry.gd _original_set": _LOADER,
	"engine/card_registry.gd _artists": _LOADER,
	"engine/card_registry.gd _rarities": _LOADER,
	"engine/card_registry.gd _pack_rarities": _LOADER,
	"engine/card_registry.gd _optional_sets": _LOADER,
	"engine/card_registry.gd _optional_membership": _LOADER,
	"engine/card_registry.gd _optional_scripts": _LOADER,
	"engine/card_registry.gd _optional_records": _LOADER,
	"engine/card_registry.gd _optional_counts": _LOADER,
	"engine/card_registry.gd _expansion_sets": _LOADER,
	"engine/card_registry.gd _expansion_scripts": _LOADER,
	"engine/card_registry.gd _expansion_records": _LOADER,
	"engine/card_registry.gd _community_specs": _LOADER,
	"engine/card_registry.gd _community_records": _LOADER,
	"engine/card_registry.gd _community_names": _LOADER,
	"engine/card_registry.gd _community_set": _LOADER,
	"engine/card_registry.gd _community_skipped": _LOADER,
	"engine/card_registry.gd _community_waiting": _LOADER,
	"engine/card_registry.gd _lower_names": _MAKER,
	"engine/card_registry.gd _key_names": "names_like: the Deck Builder's Load/Import/Paste (DeckList._forgiven), main thread",
	"engine/subgame.gd watchers": "only MpnRecorder adds or drops one, on the main thread; the Lab makes none, so a Lab thread finds it empty",
	"engine/proxy_card.gd _data_cache": "the Deck Builder's proxies, main thread; the Lab refuses proxies",
	"engine/deck_format.gd _restricted_lookup": "offences_of: DeckModel only, main thread (the Lab's legal() reads the const lists)",
	"engine/deck_format.gd _banned_lookup": "offences_of: DeckModel only, main thread (the Lab's legal() reads the const lists)",
	"engine/records/mpn_recorder.gd _zone_names": _MAIN,
	"engine/records/mpn_recorder.gd _keyword_names": _MAIN,
	"engine/records/mpn_recorder.gd _stack_kind_names": _MAIN,
	"engine/records/mpn_recorder.gd _step_names": _MAIN,
	"engine/records/mpn_recorder.gd _mana_keys": _MAIN,
	"engine/records/mpn_recorder.gd _type_bits": _MAIN,
	"engine/records/mpn_recorder.gd _types_by_bits": _MAIN,
	"engine/community/community_card.gd _patterns": _MAKER,
	"engine/community/card_import.gd _effects_by_word": _MAKER,
	"engine/community/card_import.gd _simple": _MAKER,
	"engine/community/card_import.gd _statics": _MAKER,
	"engine/community/card_import.gd _aura": _MAKER,
	"engine/community/card_import.gd _triggers": _MAKER,
	"engine/community/card_import.gd _counts": _MAKER,
	"engine/community/card_import.gd _timings": _MAKER,
	"engine/community/card_import.gd _quality": _MAKER,
	"engine/community/card_import.gd _rx": _MAKER,
	"engine/community/card_balance.gd _corpus": _MAKER,
	"engine/community/card_balance.gd _patterns": _MAKER,
	"engine/community/card_balance.gd _yours_rx": _MAKER,
	"engine/community/card_balance.gd _pie_reading": _MAKER,
	"engine/community/card_balance.gd _reading": _MAKER,
}
## The folders the scan reads, subfolders and all: a Lab duel reaches every
## script of the engine and the cards.
const SCANNED := ["res://engine", "res://cards"]
## The three lines the race test reads through the regexes of 2026-12-07.
const EVASION_TEXT := "{R}: this creature can't be blocked this turn. sacrifice it at the beginning of the next end step."
const WEAPON_TEXT := "{2}, {T}: target creature gets +1/+1 for as long as tawnos's weaponry remains tapped."
const GLOBAL_TEXT := "{2}, {T}: all creatures get +2/+2 for as long as this artifact remains tapped."
const KEYS := 1500
const MARK := "G3-race #"

var _inside := Semaphore.new()
var _release := Semaphore.new()


func before_each() -> void:
	CardPacks.set_enabled("pack-9", true)
	super()


func after_each() -> void:
	g = null
	CardPacks.set_enabled("pack-9", false)
	for key in MT._fragile_cache.keys():
		if String(key).contains(MARK):
			MT._fragile_cache.erase(key)


# ------------------------------------------------------ the fragile cache --

## One thread's share: every key read (and so written) once, its answers
## checked against the reading; the wrong ones counted.
func _hammer(t: int) -> int:
	var wrong := 0
	for n in KEYS:
		var text := "When this creature becomes the target of a spell or ability, sacrifice it. %s%d" % [MARK, n]
		var on_aura := (n + t) % 2 == 0
		var expected := 0 if on_aura else MT.FRAGILE_DIES
		if MT._fragile_kind(text, on_aura) != expected:
			wrong += 1
	return wrong


func test_eight_threads_fill_the_fragile_cache_at_once() -> void:
	var threads: Array[Thread] = []
	for t in 8:
		var thread := Thread.new()
		thread.start(_hammer.bind(t))
		threads.append(thread)
	var wrong := 0
	for thread in threads:
		wrong += int(thread.wait_to_finish())
	assert_eq(wrong, 0, "every answer the text's own")
	var kept := 0
	for key in MT._fragile_cache:
		if String(key).contains(MARK):
			kept += 1
	assert_eq(kept, KEYS * 2, "every key kept once, a creature's and an Aura's")


# ---------------------------------------------------------- Coat of Arms --

func test_coat_of_arms_types_are_built_as_the_script_loads() -> void:
	assert_true(CA._creature_types.is_read_only(), "never written after the load, by any thread")
	assert_gt(CA._creature_types.size(), 200, "every creature type")
	assert_true(CA.is_creature_type("Goblin") and CA.is_creature_type("sliver"))
	assert_false(CA.is_creature_type("forest"), "a land type is no creature type (CR 205.3m)")
	put_battlefield(0, "Coat of Arms")
	var bears := put_battlefield(0, "Grizzly Bears")
	var others := put_battlefield(1, "Grizzly Bears")
	var raiders := put_battlefield(1, "Mons's Goblin Raiders")
	g.recalculate()
	assert_eq([bears.cur_power, bears.cur_toughness], [3, 3], "+1/+1 for the other Bear")
	assert_eq([others.cur_power, others.cur_toughness], [3, 3])
	assert_eq([raiders.cur_power, raiders.cur_toughness], [1, 1], "no other Goblin")


# -------------------------------------------------------- Reflecting Pool --

## A land's colour choice that holds its census until the test lets go —
## another thread's Pool inside its census for as long as the test needs.
func _held_census(_g: MtgGame, _land: CardInstance) -> Array:
	_inside.post()
	_release.wait()
	return [Mtg.ManaColor.G]


func _census_on_thread(pool: CardInstance) -> Array:
	return LM._pool_types(g, pool)


func test_a_pool_takes_its_census_while_another_thread_takes_one() -> void:
	var mine := put_battlefield(0, "Reflecting Pool")
	put_battlefield(0, "Plains")
	var theirs := put_battlefield(1, "Reflecting Pool")
	var slow := put_battlefield(1, "Forest")
	slow.cur_mana_abilities.append(ManaAbility.new(Mtg.ManaColor.C).with_color_choice(_held_census))
	var thread := Thread.new()
	thread.start(_census_on_thread.bind(theirs))
	var waited := 0
	while not _inside.try_wait() and waited < 5000:
		OS.delay_msec(1)
		waited += 1
	assert_lt(waited, 5000, "the other thread is inside its census")
	var during := _colors(LM._pool_types(g, mine))
	_release.post()
	var other := _colors(thread.wait_to_finish())
	assert_eq(during, [Mtg.ManaColor.W], "this game's Pool reads its own Plains meanwhile")
	assert_eq(other, [Mtg.ManaColor.G], "and the other its Forest")
	assert_eq(_colors(LM._pool_types(g, mine)), [Mtg.ManaColor.W], "and again after")


func test_two_pools_still_feed_neither_on_one_thread() -> void:
	var pool := put_battlefield(0, "Reflecting Pool")
	put_battlefield(0, "Reflecting Pool")
	assert_eq(_colors(LM._pool_types(g, pool)), [], "a Pool asked inside a census answers nothing")
	put_battlefield(0, "Island")
	assert_eq(_colors(LM._pool_types(g, pool)), [Mtg.ManaColor.U])


# ------------------------------------------- the combo catalogue, the regexes --

## One thread's share: the catalogue walked, the regexes read — the three
## of 2026-12-07 straight (no result cache between: every thread searches
## with the one shared RegEx) and through the AI's own asks.
func _read_ai_statics() -> int:
	var slots := 0
	for recipe in COMBOS.recipes():
		slots += (recipe["slots"] as Array).size()
	var regexes := 0
	if COMBAT_READS._evasion_rx.search(EVASION_TEXT) != null:
		regexes += 1
	var weapon: RegExMatch = COMBAT_READS._weapon_rx.search(WEAPON_TEXT)
	if weapon != null:
		regexes += weapon.get_string(2).to_int() * 10
	var global: RegExMatch = COMBAT_READS._global_rx.search(GLOBAL_TEXT)
	if global != null:
		regexes += global.get_string(1).to_int() * 100
	regexes += (1000 if COMBAT_READS.evasion_line(EVASION_TEXT) else 0) \
		+ int(COMBAT_READS.weapon_line(WEAPON_TEXT)[0]) * 10000 \
		+ int(COMBAT_READS.global_weapon_line(GLOBAL_TEXT)[0]) * 100000
	return slots * 1000000 + regexes \
		+ COMBAT_READS._fixed_back("deals 3 damage to you") + COMBAT_READS._lost_life("you lose 2 life")


func test_eight_threads_read_the_combo_catalogue_and_the_ai_regexes_at_once() -> void:
	assert_true(COMBOS.recipes().is_read_only(), "a constant: never written, by any thread")
	assert_eq(COMBOS.recipes().size(), COMBOS.RECIPES.size() + COMBOS.PACK_10_RECIPES.size())
	assert_not_null(OWN_GOAL._arrival_burn, "built as the script loads")
	assert_not_null(OWN_GOAL._upkeep_wrath, "both of them, never one without the other")
	assert_not_null(COMBAT_READS._evasion_rx, "built as the script loads, never on a first ask")
	assert_not_null(COMBAT_READS._weapon_rx, "built as the script loads, never on a first ask")
	assert_not_null(COMBAT_READS._global_rx, "built as the script loads, never on a first ask")
	if COMBAT_READS._evasion_rx == null or COMBAT_READS._weapon_rx == null or COMBAT_READS._global_rx == null:
		return   # a regex left to a first ask: eight threads would only crash the run
	var expected := _read_ai_statics()
	assert_eq(expected % 1000000, 211211 + 3 + 2, "each regex read its line")
	for round in 50:
		var threads: Array[Thread] = []
		for t in 8:
			var thread := Thread.new()
			thread.start(_read_ai_statics)
			threads.append(thread)
		for thread in threads:
			assert_eq(thread.wait_to_finish(), expected)


## THE SCAN: in every script under [constant SCANNED] (a Deck Lab duel runs
## on a worker thread, and it reaches all of them), no static is assigned,
## set by key, added to or grown while no lock is HELD at the line — the
## function's `.lock()` minus its `.unlock()` above it, counted as the code
## reads — save the functions named in [constant UNDER_A_CALLER_S_LOCK] and
## the statics named in [constant SAFE_STATICS]. A static to fill on a
## first ask takes the lock (EffectIntent's CACHE LOCK); one that never
## changes is built as the script loads. A plain int, float or bool is left
## out: it holds no reference, so two threads writing it lose a count
## (card_combos.gd's `last_nodes`, read by tests alone) but never free what
## another reads.
func test_no_static_is_written_outside_a_lock() -> void:
	var paths: Array[String] = []
	for dir: String in SCANNED:
		_scripts_under(dir, paths)
	assert_gt(paths.size(), 1000, "the engine and every card script")
	var open: Array[String] = []
	var allowed := {}
	for path in paths:
		open.append_array(_open_writes(path.trim_prefix("res://"),
			FileAccess.get_file_as_string(path), allowed))
	assert_eq(open, [] as Array[String], "statics written with no lock held:\n" + "\n".join(open))
	var stale: Array[String] = []
	for key: String in SAFE_STATICS.keys() + UNDER_A_CALLER_S_LOCK.keys():
		if not allowed.has(key):
			stale.append(key)
	assert_eq(stale, [] as Array[String], "every pass still names a write the scan finds: " + ", ".join(stale))


## THE SCAN SEES WHAT IT MISSED (2026-12-07): the regex filled just after
## the lock was let go (the shape of `evasion_line` before the fix), `+=`,
## a nested key and a grown entry; it passes a write under a held lock, one
## in a comment and a plain int.
func test_the_scan_flags_a_write_made_after_the_lock_is_let_go() -> void:
	var source := "\n".join([
		"static var _cache: Dictionary = {}",
		"static var _lock := Mutex.new()",
		"static var _rx: RegEx = null",
		"static var _count := 0",
		"static var _names: Array = []",
		"static var _deep: Dictionary = {}",
		"",
		"",
		"static func ask(text: String) -> bool:",
		"	_lock.lock()",
		"	var known: Variant = _cache.get(text)",
		"	_lock.unlock()",
		"	if known != null:",
		"		return known",
		"	if _rx == null:",
		"		_rx = RegEx.create_from_string(\"x\")",
		"	var found := _rx.search(text) != null",
		"	_lock.lock()",
		"	_cache[text] = found",
		"	_lock.unlock()",
		"	return found",
		"",
		"",
		"static func grow(key: String) -> void:",
		"	_names += [key]",
		"	_deep[key][\"n\"] = 1",
		"	_deep[key].append(1)",
		"	_count += 1",
		"	# _names.append(key) in a comment",
		"	_lock.lock()",
		"	_names.append(key)",
		"	_deep[key] = {}",
		"	_lock.unlock()",
		"	if _names == []:",
		"		return",
	])
	var allowed := {}
	var open := _open_writes("engine/ai/probe.gd", source, allowed)
	assert_eq(open, [
		"engine/ai/probe.gd:16 ask _rx: _rx = RegEx.create_from_string(\"x\")",
		"engine/ai/probe.gd:25 grow _names: _names += [key]",
		"engine/ai/probe.gd:26 grow _deep: _deep[key][\"n\"] = 1",
		"engine/ai/probe.gd:27 grow _deep: _deep[key].append(1)",
	] as Array[String])
	assert_eq(allowed, {}, "nothing passed by name")


## Every `.gd` under [param dir], its subfolders too, into [param out].
func _scripts_under(dir: String, out: Array[String]) -> void:
	for file_name in DirAccess.get_files_at(dir):
		if file_name.ends_with(".gd"):
			out.append(dir.path_join(file_name))
	for sub in DirAccess.get_directories_at(dir):
		_scripts_under(dir.path_join(sub), out)


## [param line] up to its comment, if it has one outside a string.
func _code_of(line: String) -> String:
	if not line.contains("#"):
		return line
	var quote := ""
	var i := 0
	while i < line.length():
		var ch := line[i]
		if quote != "":
			if ch == "\\":
				i += 1
			elif ch == quote:
				quote = ""
		elif ch == "\"" or ch == "'":
			quote = ch
		elif ch == "#":
			return line.substr(0, i)
		i += 1
	return line


## The writes to [param path]'s statics ([param source] its text) made with
## no lock held at the line, as "path:line function static: line". A write
## a pass names is left out and its key set in [param allowed].
func _open_writes(path: String, source: String, allowed: Dictionary) -> Array[String]:
	var open: Array[String] = []
	if not source.contains("static var"):
		return open
	var named := RegEx.create_from_string("^\\s*static var (\\w+)")
	var plain := RegEx.create_from_string("^\\s*static var \\w+\\s*(:\\s*(int|float|bool)\\b|:=\\s*(-?[0-9]|true\\b|false\\b))")
	var head := RegEx.create_from_string("^\\s*(static )?func (\\w+)")
	var lines := source.split("\n")
	var statics: Array[String] = []
	for line in lines:
		var found := named.search(line)
		if found != null and not line.contains("Mutex") and not line.contains("Semaphore") \
				and plain.search(line) == null:
			statics.append(found.get_string(1))
	if statics.is_empty():
		return open
	var writes: Array[RegEx] = []
	for name in statics:
		writes.append(RegEx.create_from_string("(?<![\\w.])" + name + "(\\[[^\\]]*\\])*"
			+ "(\\s*([-+*/%|&^]|<<|>>)?=(?!=)|\\.(append|append_array|push_back|push_front|pop_back|pop_front"
			+ "|pop_at|remove_at|insert|erase|clear|merge|assign|resize|fill|sort|sort_custom|reverse|shuffle"
			+ "|get_or_add|set|make_read_only)\\()"))
	var function := ""
	var held := 0
	for i in lines.size():
		var line := lines[i]
		var started := head.search(line)
		if started != null:
			function = started.get_string(2)
			held = 0
			continue
		var bare := line.strip_edges()
		if bare == "" or bare.begins_with("#"):
			continue
		if not line.begins_with("\t") and not line.begins_with(" "):
			function = ""   # a top-level line ends the function above it
			held = 0
			continue
		if function == "" or bare.begins_with("static var"):
			continue
		var code := _code_of(line)
		if held <= 0:
			for n in statics.size():
				if writes[n].search(code) == null:
					continue
				var by_caller := "%s %s" % [path, function]
				var by_name := "%s %s" % [path, statics[n]]
				if UNDER_A_CALLER_S_LOCK.has(by_caller):
					allowed[by_caller] = true
				elif SAFE_STATICS.has(by_name):
					allowed[by_name] = true
				else:
					open.append("%s:%d %s %s: %s" % [path, i + 1, function, statics[n], bare])
		held += code.count(".lock()") - code.count(".unlock()")
	return open


## [param found] as a plain Array of ints, to compare.
func _colors(found: Variant) -> Array:
	var out := []
	for color in found as Array:
		out.append(int(color))
	return out
