extends GutTest
## THE POOL'S FIRST GAME IS PLAYED ALONE (campaign 2026-12-22, bduel-1).
##
## One Deck Lab run in five at the owner's desk died at its start with
## signal 11, a C++ backtrace of one libc frame and a GDScript line that does
## nothing (`engine/ai/tempest_tactics.gd` `respond`, `if not
## pilot.profile.forecasts_tactics:`). No static of ours. Measured: a
## freshly compiled script of 3,000 operators whose operand types the
## compiler does not know, run by twelve threads released together, kills
## the engine in the first round, three runs of three; the same script run
## once by one thread first, and the same with typed operands, 400 rounds
## clean. The reading (Godot's gdscript_vm.cpp, OPCODE_OPERATOR): the VM
## writes such an operator's own function into the shared bytecode the FIRST
## time the instruction runs — the signature, then the pointer, readers
## without the lock — and a second thread running the same never-run
## instruction in between calls a null pointer. The pool's threads start
## their first games in lockstep on bytecode nobody has run.
##
## So a run on threads plays its first game alone, on the thread that called
## it, and the pool starts the rest once that game is over: the hot path has
## run once on one thread, and what is still cold is met by one thread at a
## time. Same tasks, same seeds, same records. And a census: every place of
## the engine, the Lab and the LAN host that starts a thread on game code is
## named here with how its first run is kept from another thread's.

const DUEL := ["--deck-a", "big_green.deck", "--deck-b", "white_knights.deck"]
const QUIET := ["--procs", "1", "--quiet", "--no-elo", "--no-svg"]

## Where a thread is started on game code, and why two threads do not make
## the first run of the same GDScript together there. Keyed "path: the line
## as written". A new place needs the same answer.
const THREAD_STARTS := {
	"DeckLab/simulate.gd: var group := WorkerThreadPool.add_group_task(":
		"the run's first game is played alone on the calling thread first (_play_pending)",
	"DeckLab/referee.gd: _pump = Thread.new()":
		"one thread that only reads lines from a pipe; it runs no game code",
	"engine/card_registry.gd: var thread := Thread.new()":
		"the pool's one builder; other threads wait in ensure_loaded",
	"game/sgmanalink/local_server.gd: var thread := Thread.new()":
		"one decision's thread is started per poll (_poll_bots), never two together",
}
## The folders the census reads, subfolders and all.
const CENSUS := ["res://DeckLab", "res://engine", "res://cards", "res://game/sgmanalink"]

var _made: Array[String] = []


func after_each() -> void:
	for path in _made:
		_remove_tree(ProjectSettings.globalize_path(path))
	_made.clear()


static func _remove_tree(absolute: String) -> void:
	var dir := DirAccess.open(absolute)
	if dir == null:
		return
	dir.include_hidden = true
	for sub in dir.get_directories():
		_remove_tree(absolute.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(absolute)


func _lab():
	return autofree(load("res://DeckLab/simulate.gd").new())


func _scratch(kind: String) -> String:
	var path := "user://c1222b_bduel_lab_%s_%d_%d" % [kind, Time.get_ticks_usec(), _made.size()]
	_made.append(path)
	return path


## A hook for [param lab]: per game's seed, the thread that plays it and how
## many of the run's games were over as it was dealt.
static func _hook(lab: Object, seen: Dictionary, lock: Mutex) -> Callable:
	return func(_game: MtgGame, context: Dictionary) -> void:
		var done: int = lab.call("_done_so_far")
		lock.lock()
		seen[int(context.get("seed", 0))] = {"thread": OS.get_thread_caller_id(), "done": done}
		lock.unlock()


func test_a_run_on_threads_plays_its_first_game_alone_on_the_calling_thread() -> void:
	var lab = _lab()
	var seen := {}
	lab.game_hook = _hook(lab, seen, Mutex.new())
	var code: int = lab._main(PackedStringArray(DUEL + QUIET + ["--jobs", "4", "--games", "6", "--seed", "100",
		"--out", _scratch("threads")]))
	assert_eq(code, 0, str(lab.last_error))
	assert_eq(seen.size(), 6, "the hook saw every game: " + str(seen))
	if seen.size() != 6:
		return
	var here := OS.get_thread_caller_id()
	assert_eq(int(seen[100].thread), here, "the first game on the thread that called the run")
	assert_eq(int(seen[100].done), 0, "before any other")
	for seed in [101, 102, 103, 104, 105]:
		assert_ne(int(seen[seed].thread), here, "game %d on a thread of the pool" % seed)
		assert_gte(int(seen[seed].done), 1, "game %d dealt once the first game was over" % seed)


func test_a_run_of_one_game_needs_no_pool() -> void:
	var lab = _lab()
	var seen := {}
	lab.game_hook = _hook(lab, seen, Mutex.new())
	var code: int = lab._main(PackedStringArray(DUEL + QUIET + ["--jobs", "4", "--games", "1", "--seed", "7",
		"--out", _scratch("one")]))
	assert_eq(code, 0, str(lab.last_error))
	assert_eq(seen.size(), 1, "its one game")
	if seen.size() == 1:
		assert_eq(int(seen[7].thread), OS.get_thread_caller_id(), "on the calling thread")


func test_the_games_are_the_same_on_one_thread_and_on_four() -> void:
	var rows: Array[String] = []
	for jobs in ["1", "4"]:
		var lab = _lab()
		var out := _scratch("same" + jobs)
		var seen := {}
		lab.game_hook = _hook(lab, seen, Mutex.new())
		var code: int = lab._main(PackedStringArray(DUEL + QUIET + ["--jobs", jobs, "--games", "4", "--seed", "300",
			"--record", "all", "--record-max", "0", "--out", out]))
		assert_eq(code, 0, str(lab.last_error))
		assert_eq(seen.size(), 4, "four games with --jobs " + jobs)
		if jobs == "1" and seen.has(300):
			assert_ne(int(seen[300].thread), OS.get_thread_caller_id(),
				"one thread has nobody to race: its pool plays every game, as it did")
		# Every game's log, by name: the engine's own lines, move for move.
		var logs: Array = []
		var dir := DirAccess.open(out.path_join("records"))
		if dir != null:
			var names := Array(dir.get_files())
			names.sort()
			for file_name: String in names:
				logs.append([file_name, FileAccess.get_file_as_string(
					out.path_join("records").path_join(file_name)).md5_text()])
		assert_eq(logs.size(), 4, "control: four game logs with --jobs " + jobs)
		rows.append(str(logs))
	assert_eq(rows[0], rows[1], "the same four games, move for move")


# --------------------------------------------- what the fix stands on --

const WARM_LINES := 1500
const WARM_THREADS := 8
const WARM_ROUNDS := 40

var _go: Array = [false]


## A script nobody has run: [constant WARM_LINES] lines of operators whose
## operand types the compiler does not know.
func _fresh(tag: int) -> GDScript:
	var src := PackedStringArray(["extends RefCounted", "", "static func run(x, y, z) -> int:", "\tvar c := 0"])
	for i in WARM_LINES:
		src.append("\tif not (x + y) < z:")
		src.append("\t\tc += %d" % (tag % 7 + 1))
	src.append("\treturn c")
	var script := GDScript.new()
	script.source_code = "\n".join(src) + "\n"
	script.reload()
	return script


func _spin(script: GDScript) -> int:
	while not _go[0]:
		pass
	return script.run(1, 2, 0)


## THE RULE THE FIRST GAME ALONE STANDS ON: code one thread has run once is
## safe for many at once — the VM's first-run write is done. (The same
## script NOT run first kills the engine in the first round, which is why
## that half is no test: it was measured, three runs of three, see this
## file's head.) Should an engine one day fail this, the pool needs more
## than a first game.
func test_operators_one_thread_has_run_once_are_safe_on_many_threads() -> void:
	var wrong := 0
	for round in WARM_ROUNDS:
		var script := _fresh(round)
		var expected := WARM_LINES * (round % 7 + 1)
		assert_eq(script.run(1, 2, 0), expected, "control: the script counts its lines")
		_go[0] = false
		var threads: Array[Thread] = []
		for t in WARM_THREADS:
			var thread := Thread.new()
			thread.start(_spin.bind(script))
			threads.append(thread)
		OS.delay_msec(1)
		_go[0] = true
		for thread in threads:
			if int(thread.wait_to_finish()) != expected:
				wrong += 1
	assert_eq(wrong, 0, "every thread counted every line")


## Every `.gd` under [param dir], its subfolders too, into [param out].
func _scripts_under(dir: String, out: Array[String]) -> void:
	for file_name in DirAccess.get_files_at(dir):
		if file_name.ends_with(".gd"):
			out.append(dir.path_join(file_name))
	for sub in DirAccess.get_directories_at(dir):
		_scripts_under(dir.path_join(sub), out)


func test_every_thread_started_on_game_code_is_named_with_its_first_run() -> void:
	var paths: Array[String] = []
	for dir: String in CENSUS:
		_scripts_under(dir, paths)
	assert_gt(paths.size(), 1000, "the Lab, the engine, the cards and the LAN host")
	var found := {}
	var unnamed: Array[String] = []
	for path in paths:
		var source := FileAccess.get_file_as_string(path)
		if not source.contains("Thread.new()") and not source.contains("WorkerThreadPool.add"):
			continue
		for line in source.split("\n"):
			var bare := line.strip_edges()
			if bare.begins_with("#"):
				continue
			if not bare.contains("Thread.new()") and not bare.contains("WorkerThreadPool.add_task(") \
					and not bare.contains("WorkerThreadPool.add_group_task("):
				continue
			var key := "%s: %s" % [path.trim_prefix("res://"), bare]
			found[key] = true
			if not THREAD_STARTS.has(key):
				unnamed.append(key)
	assert_eq(unnamed, [] as Array[String],
		"a thread started on game code with no word on its first run (see this file's head):\n" + "\n".join(unnamed))
	var stale: Array[String] = []
	for key: String in THREAD_STARTS:
		if not found.has(key):
			stale.append(key)
	assert_eq(stale, [] as Array[String], "every name still names a line: " + ", ".join(stale))
