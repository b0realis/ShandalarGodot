extends GutTest
## THE DUELS OF ONE LAB MATCH ARE ONE MATCH IN THEIR RECORDS (the bug-fix
## campaign 2026-12-18, hrec-6): each bundled duel's `game.mpn` carried a
## `Match` of its own (made from the duel's file name), so Past Games
## listed games 2 and 3 of a match as lone games. Now `Match` is the
## match's — the task's arm, pair and seed and its two decks — shared by
## every duel of it, kept by a replay of the bundle, and another match's
## differs; `MatchStarted` is when that play of the match began.

const LabBundle := preload("res://DeckLab/lab_bundle.gd")

const DUEL := ["--deck-a", "big_green.deck", "--deck-b", "white_knights.deck"]
const QUIET := ["--procs", "1", "--jobs", "1", "--quiet", "--no-elo", "--no-svg"]

var _out := ""
var _code := -1
var _error := {}


func before_all() -> void:
	_out = "user://c1218o_frec_match_%d" % Time.get_ticks_usec()
	var lab = load("res://DeckLab/simulate.gd").new()
	_code = lab._main(PackedStringArray(DUEL + QUIET + ["--games", "2", "--seed", "8",
		"--best-of", "3", "--record", "all", "--bundle", "--out", _out]))
	_error = lab.last_error
	lab.free()


func after_all() -> void:
	_remove_tree(ProjectSettings.globalize_path(_out))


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


## Every bundle of the run: `{file: {stem parts..., headers}}`.
func _bundles() -> Dictionary:
	var out := {}
	var records := _out.path_join("records")
	var dir := DirAccess.open(records)
	if dir == null:
		return out
	for file_name in dir.get_files():
		if not file_name.ends_with(LabBundle.EXTENSION):
			continue
		var read := LabBundle.read(ProjectSettings.globalize_path(records.path_join(file_name)))
		var files: Dictionary = read.get("files", {})
		if not files.has(LabBundle.MPN):
			continue
		var parsed := MpnCodec.parse_bytes(files[LabBundle.MPN])
		assert_eq(String(parsed.error), "", file_name)
		var parts: Dictionary = load("res://DeckLab/simulate.gd").record_stem_parts(file_name.get_basename())
		parts["headers"] = parsed.headers
		parts["path"] = records.path_join(file_name)
		out[file_name] = parts
	return out


func test_the_duels_of_one_match_share_its_match_and_another_match_differs() -> void:
	assert_eq(_code, 0, str(_error))
	var by_seed := {}
	var bundles := _bundles()
	for file_name in bundles:
		var parts: Dictionary = bundles[file_name]
		var headers: Dictionary = parts.headers
		assert_eq(int(headers.get("Game", 0)), int(parts.duel), "%s is game %d of its match" % [file_name, int(parts.duel)])
		assert_true(String(headers.get("MatchStarted", "")) <= String(headers.get("Started", "")),
			"%s: the match began no later than this game" % file_name)
		var seen: Array = by_seed.get(int(parts.seed), [])
		seen.append(String(headers.get("Match", "")))
		by_seed[int(parts.seed)] = seen
	assert_eq(by_seed.size(), 2, "two matches: " + str(by_seed))
	var ids := {}
	for seed in by_seed:
		var seen: Array = by_seed[seed]
		assert_gte(seen.size(), 2, "every duel of match %d bundled" % seed)
		for id in seen:
			assert_eq(id, seen[0], "the duels of match %d share one Match: %s" % [seed, str(seen)])
		ids[seen[0]] = true
	assert_eq(ids.size(), 2, "the two matches do not share one")


func test_a_replay_of_a_duel_keeps_its_match() -> void:
	var bundles := _bundles()
	var second := ""
	for file_name in bundles:
		if int(bundles[file_name].duel) == 2:
			second = file_name
	assert_ne(second, "", "a match's second duel was bundled")
	if second == "":
		return
	var out := "user://c1218o_frec_match_replay_%d" % Time.get_ticks_usec()
	var lab = autofree(load("res://DeckLab/simulate.gd").new())
	var code: int = lab._main(PackedStringArray(["--replay-bundle", bundles[second].path, "--out", out, "--quiet"]))
	assert_eq(code, 0, str(lab.last_error) + str(lab.last_replay))
	var parsed := MpnCodec.parse(FileAccess.get_file_as_string(out.path_join(LabBundle.MPN)))
	_remove_tree(ProjectSettings.globalize_path(out))
	assert_eq(String(parsed.error), "")
	assert_eq(String(parsed.headers.get("Match", "")), String(bundles[second].headers.Match),
		"played again, still that match's")
	assert_eq(int(parsed.headers.get("Game", 0)), 2)
