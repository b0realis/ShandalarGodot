class_name LabSources
extends RefCounted
## THE SOURCES A RUN PLAYS (campaign 2026-12-16) — the Deck Lab's answer to
## the one crash it ever had "while its sources were being edited"
## (signal 11 in a worker thread, 2026-12-15, `lab_smoke.log` of the
## battery pass; docs/ROADMAP.md, "Left open").
##
## WHAT A RUN COMPILES, AND WHEN. Godot compiles a script the first time
## it is loaded. Most of what a duel runs is reached through `class_name`
## or `preload` from this script and is compiled before `_main` starts —
## but the engine and the cards also reach some scripts by a plain
## `load("res://...")` inside a function (the combat declaration's
## helpers, the multi-block reading, the card sets' shared `_*.gd`
## helpers), and those were compiled DURING the games: on whichever worker
## thread needed them first, from the file as it was on disk at that
## moment. Measured on 387fcfce, a 32-game gauntlet of the shipped decks
## compiled six scripts mid-run (cards/sets/ice/_creatures.gd, _patterns.gd,
## _snow.gd, _spells.gd, cards/sets/fem/_rules.gd, engine/ai/multi_blocks.gd).
## A script compiled late from an EDITED file is compiled against what the
## edited files say, and runs beside the scripts compiled at the start from
## what they said then: reproduced, a late compile that trusts an edited
## return type (`-> Array` over a function still returning an int) took the
## process down with signal 11 (tests/tools/test_lab_sources_2026_12_16.gd
## keeps the scan; the probe itself was a throwaway). And two versions of a
## card helper in one run are not one experiment even when nothing crashes.
##
## [method warm_up] compiles all of them on the main thread before the first
## game, so a run plays the sources as they were when it started, whatever
## is saved while it plays; and [method stamp] / [method changed] say when
## the files a run compiled changed under it, so the run can SAY so (the
## console, report.txt, run.json) — and a fanned-out run never starts a
## worker process on sources its other workers did not play.

## Where the stamp looks for the scripts a run compiled: the engine, the
## cards, the Lab itself and the game folders the deck loader reads
## (DeckList's neighbours, DeckGroups, the setup screen's deck path).
const ROOTS := ["res://engine", "res://cards", "res://DeckLab", "res://game"]

## Where the scripts that can reach another by a late `load()` in a duel
## live: the engine and the cards.
const LATE_ROOTS := ["res://engine", "res://cards"]

## What a late load looks like in a script's text.
const LATE_LOAD := "load(\"res://"

## How many changed files a message names before it says "and N more".
const NAMED := 4


## Compile, here on the calling thread (the main one, before the pool
## starts), every script a duel can reach by a late `load("res://...")`:
## each one named so in a script this process has already compiled under
## [constant LATE_ROOTS], and in turn each one named in those. Returns how
## many were compiled now — 0 when there was nothing left to compile.
##
## READ FROM THE SCRIPTS THEMSELVES rather than from a list, so a late load
## written tomorrow is warmed without anybody remembering this file; and
## only what the loaded scripts name, so a run without Pack 9 does not
## compile Pack 9's helpers (all of `engine/**` and every set's `_*.gd`
## was measured at 2.9 s more startup a run; this is a fraction of that —
## DeckLab/README.md, "Performance"). A script that does not compile is
## left to fail where it is used, as it always did.
static func warm_up() -> int:
	var queue := PackedStringArray()
	for root in LATE_ROOTS:
		var found := PackedStringArray()
		_scripts_under(String(root), found, false)
		for path in found:
			if ResourceLoader.has_cached(path):
				queue.append(path)
	var seen := {}
	var made := 0
	while not queue.is_empty():
		var path := queue[queue.size() - 1]
		queue.remove_at(queue.size() - 1)
		if seen.has(path):
			continue
		seen[path] = true
		for target in late_loads_in(FileAccess.get_file_as_string(path)):
			if seen.has(target) or not FileAccess.file_exists(target):
				continue
			if not ResourceLoader.has_cached(target):
				if load(target) == null:
					continue
				made += 1
			queue.append(target)
	return made


## The scripts [param text] reaches by a late `load("res://....gd")` —
## not `preload`, which is compiled with the script that holds it.
static func late_loads_in(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var at := text.find(LATE_LOAD)
	while at >= 0:
		var start := at + LATE_LOAD.length() - "res://".length()
		var close := text.find("\"", start)
		var before := text.unicode_at(at - 1) if at > 0 else 32
		var word := char(before)
		if close > start and not (word.is_valid_identifier() or word.is_valid_int()):
			var target := text.substr(start, close - start)
			if target.ends_with(".gd") and not out.has(target):
				out.append(target)
		at = text.find(LATE_LOAD, at + 1)
	return out


## THE STAMP of what this process has compiled: every loaded script under
## [constant ROOTS], by path, with [method file_stamp]. About a thousand
## files and some milliseconds, so a run takes one at the start and checks
## it again at the end.
static func stamp() -> Dictionary:
	var all := PackedStringArray()
	for root in ROOTS:
		_scripts_under(String(root), all, false)
	var out := {}
	for path in all:
		if ResourceLoader.has_cached(path):
			out[path] = file_stamp(path)
	return out


## The paths of [param before] whose file is not what it was: changed,
## grown, shrunk or gone, sorted. Paths that are new in the process since
## (a script loaded later) are not a change of the sources.
static func changed(before: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for path in before:
		if file_stamp(String(path)) != String(before[path]):
			out.append(String(path))
	out.sort()
	return out


## One stamp's digest — the value run.json keeps, so that a `--resume`
## can tell whether it is finishing the run on the same sources.
static func digest(stamps: Dictionary) -> String:
	var keys := stamps.keys()
	keys.sort()
	var lines := PackedStringArray()
	for key in keys:
		lines.append("%s %s" % [key, stamps[key]])
	return "\n".join(lines).md5_text()


## "engine/ai/x.gd, cards/sets/ice/_y.gd and 3 more" — the files a message
## names, without the `res://`.
static func named(paths: PackedStringArray) -> String:
	var shown := PackedStringArray()
	for i in mini(NAMED, paths.size()):
		shown.append(paths[i].trim_prefix("res://"))
	var line := ", ".join(shown)
	if paths.size() > NAMED:
		line += " and %d more" % (paths.size() - NAMED)
	return line


## One file's stamp: the MD5 of its bytes, or "gone". Its content and not
## its clock: a file saved again unchanged (a checkout, an editor's
## autosave) is the same source, and an edit inside the second the run
## started is not.
static func file_stamp(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "gone"
	return FileAccess.get_md5(path)


## The `.gd` files under [param dir] (recursively), appended to [param out];
## with [param helpers_only], only the `_*.gd` ones.
static func _scripts_under(dir: String, out: PackedStringArray, helpers_only: bool) -> void:
	var access := DirAccess.open(dir)
	if access == null:
		return
	for sub in access.get_directories():
		_scripts_under(dir.path_join(sub), out, helpers_only)
	for file in access.get_files():
		if file.ends_with(".gd") and (not helpers_only or file.begins_with("_")):
			out.append(dir.path_join(file))
