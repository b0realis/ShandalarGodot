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

const MT := preload("res://engine/ai/mirage_tactics.gd")
const CA := preload("res://cards/sets/exo/_artifacts.gd")
const LM := preload("res://cards/sets/tmp/_lands_mana.gd")
const COMBOS := preload("res://engine/ai/card_combos.gd")
const COMBAT_READS := preload("res://engine/ai/combat_reads.gd")
const OWN_GOAL := preload("res://engine/ai/own_goal.gd")
## The AI's statics that are written outside their own function's lock, and
## why that is safe: each named function runs only inside its caller's lock.
const UNDER_A_CALLER_S_LOCK := {
	"combat_reads.gd _maker_line": "its one caller, _read_maker, runs under _makers_lock",
	"spell_timing.gd _regex": "every reader runs inside shape_of, under _lock",
}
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

## One thread's share: the catalogue walked, the regexes read.
func _read_ai_statics() -> int:
	var slots := 0
	for recipe in COMBOS.recipes():
		slots += (recipe["slots"] as Array).size()
	return slots + COMBAT_READS._fixed_back("deals 3 damage to you") + COMBAT_READS._lost_life("you lose 2 life")


func test_eight_threads_read_the_combo_catalogue_and_the_ai_regexes_at_once() -> void:
	assert_true(COMBOS.recipes().is_read_only(), "a constant: never written, by any thread")
	assert_eq(COMBOS.recipes().size(), COMBOS.RECIPES.size() + COMBOS.PACK_10_RECIPES.size())
	assert_not_null(OWN_GOAL._arrival_burn, "built as the script loads")
	assert_not_null(OWN_GOAL._upkeep_wrath, "both of them, never one without the other")
	var expected := _read_ai_statics()
	for round in 50:
		var threads: Array[Thread] = []
		for t in 8:
			var thread := Thread.new()
			thread.start(_read_ai_statics)
			threads.append(thread)
		for thread in threads:
			assert_eq(thread.wait_to_finish(), expected)


## THE SCAN: in every script of `engine/ai/` (all of it may run on a Deck Lab
## worker thread), no static is assigned, set by key or grown outside a
## function that takes a lock — save the functions named in
## [constant UNDER_A_CALLER_S_LOCK]. A static to fill on a first ask takes
## the lock (EffectIntent's CACHE LOCK); one that never changes is built as
## the script loads. A plain int, float or bool is left out: it holds no
## reference, so two threads writing it lose a count (card_combos.gd's
## `last_nodes`, read by tests alone) but never free what another reads.
func test_no_ai_static_is_filled_outside_a_lock() -> void:
	var dir := "res://engine/ai"
	var open: Array[String] = []
	var named := RegEx.create_from_string("^static var (\\w+)")
	var plain := RegEx.create_from_string("^static var \\w+\\s*(:\\s*(int|float|bool)\\b|:=\\s*(-?[0-9]|true\\b|false\\b))")
	var head := RegEx.create_from_string("^(static )?func (\\w+)")
	for file_name in DirAccess.get_files_at(dir):
		if not file_name.ends_with(".gd"):
			continue
		var lines := FileAccess.get_file_as_string(dir.path_join(file_name)).split("\n")
		var statics: Array[String] = []
		for line in lines:
			var found := named.search(line)
			if found != null and not line.contains("Mutex") and plain.search(line) == null:
				statics.append(found.get_string(1))
		if statics.is_empty():
			continue
		var writes: Array[RegEx] = []
		for name in statics:
			writes.append(RegEx.create_from_string("(?<![\\w.])" + name
				+ "(\\s*=[^=]|\\[[^\\]]*\\]\\s*=[^=]|\\.(append|push_back|merge|erase|clear|assign|resize|insert|append_array|sort)\\()"))
		var function := ""
		var body := ""
		for i in lines.size():
			var line := lines[i]
			var started := head.search(line)
			if started != null:
				function = started.get_string(2)
				body = ""
			body += line + "\n"
			var bare := line.strip_edges()
			if function == "" or bare.begins_with("#") or line.begins_with("static var"):
				continue
			for rx in writes:
				if rx.search(line) == null:
					continue
				if body.contains(".lock()") or UNDER_A_CALLER_S_LOCK.has("%s %s" % [file_name, function]):
					continue
				open.append("%s:%d %s: %s" % [file_name, i + 1, function, bare])
	assert_eq(open, [] as Array[String], "statics written with no lock taken")


## [param found] as a plain Array of ints, to compare.
func _colors(found: Variant) -> Array:
	var out := []
	for color in found as Array:
		out.append(int(color))
	return out
