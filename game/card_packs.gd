extends Node
## Numbered GAMEPLAY CARD PACKS — discovery, validation and the player's
## enable/disable choice. These are not general `SkinPack` archives: Pack 1
## carries metadata and its 373 set entries' art, while the four implementations
## it unlocks ship dormant inside the trusted game build.

signal changed(id: String, enabled: bool)
signal rescanned
signal locks_changed

const ID := "pack-1"
const FILE_NAME := "Pack-1-DotP-complete.zip"
## Every entry of the exact layout (4 metadata files + 754 art files) —
## the directory guard's bound ([method PortalPack.bounded_zip]).
const MAX_ENTRIES := 758
const PACK_VERSION := "1.0.0"
const MINIMUM_GAME_VERSION := "0.20.0"
const PREFIX := "card_packs/pack_1_dotp_complete/"
const MANIFEST := PREFIX + "manifest.json"
const CATALOG := PREFIX + "catalog.json"
const CARDS := PREFIX + "cards.json"
const README := PREFIX + "README.txt"
const EXPECTED_FILES := [MANIFEST, CATALOG, CARDS, README]
const EXPECTED_COUNTS := {
	"published_printings": 1305,
	"named_set_entries": 1270,
	"distinct_cards": 901,
	"pack_card_entries": 373,
	"reprint_entries": 369,
	"new_rules_identities": 4,
}
const EXPECTED_SET_COUNTS := {
	"2ed": [292, 302], "arn": [78, 78], "atq": [85, 100],
	"leg": [310, 310], "drk": [119, 119], "4ed": [368, 378],
	"past": [12, 12], "phpr": [6, 6],
}
const ADDED_NAMES := ["Chaos Orb", "Word of Command", "Shahrazad", "Falling Star"]

const CARD_SCRIPTS := [
	{"name": "Chaos Orb", "set": "2ed",
		"path": "res://cards/optional/pack_1/chaos_orb.gd"},
	{"name": "Word of Command", "set": "2ed",
		"path": "res://cards/optional/pack_1/word_of_command.gd"},
	{"name": "Shahrazad", "set": "arn",
		"path": "res://cards/optional/pack_1/shahrazad.gd"},
	{"name": "Falling Star", "set": "leg",
		"path": "res://cards/optional/pack_1/falling_star.gd"},
]

## The SceneTree meta a `--script` tool sets as it quits, its work done
## before the autoloads were ready: [method _ready] then neither scans the
## card folder nor builds the card pool, which nobody would read
## (smoothness campaign 2026-12-16, slab-2: 0.3 s at the end of every Deck
## Lab process, 3.4 s with the packs on, 11 s while their seals were new).
const TOOL_DONE_META := &"tool_done"

var _available: Dictionary = {}
var _rejections: Array[Dictionary] = []
var _art_cache: Dictionary = {}
var _printing_cache: Dictionary = {}
## What the last [method discover] said, pack by pack — the Android
## start report copies it ([AndroidCorner]).
var report_lines: Array[String] = []
var _printing_cache_ready := false
var _current_deck_names: Array[String] = []
var _catalogue_users: Dictionary = {}
## id -> that contract's script list ([method _scripts_of]).
var _script_lists: Dictionary = {}


## A listener/client (including reconnecting seats) must retain its catalogue.
## Weak owners avoid retaining dead Nodes; each session releases only itself.
func lock_catalogue(owner: Object) -> void:
	_catalogue_users[owner.get_instance_id()] = weakref(owner)
	locks_changed.emit()


func unlock_catalogue(owner: Object) -> void:
	_catalogue_users.erase(owner.get_instance_id())
	locks_changed.emit()


func change_refusal() -> String:
	for id in _catalogue_users.keys():
		if _catalogue_users[id].get_ref() == null: _catalogue_users.erase(id)
	return "Close SGManalink connections and stop hosting before changing or rescanning card packs." if not _catalogue_users.is_empty() else ""


func _ready() -> void:
	# Only while a Rescan's checks run beside the window ([method
	# rescan_in_background]).
	set_process(false)
	# A `--script` tool whose work is over (the Deck Lab runs its whole run
	# inside `_initialize`, before any autoload's `_ready`) marks the tree
	# as it quits: no scan, no pool, for a process on its way out.
	if get_tree().has_meta(TOOL_DONE_META):
		return
	sweep_incoming()
	discover()
	_configure_registry()
	# The pool compiles on a thread from here (2026-09-30): the title
	# draws while it runs, and the first screen that asks for a card
	# waits for it ([method CardRegistry.load_in_background]). A toggle or
	# a rescan below rebuilds in the foreground, on the spot, as it always
	# did; the packs a campaign switches on as it sets out or resumes are
	# built on a thread again, behind the hourglass (0.60.15,
	# [method set_enabled_many]).
	# A launch that asks only for the game's help ([LaunchHelp], 0.60.16)
	# prints it and quits: no pool, which the quit would wait for.
	if LaunchHelp.asked(OS.get_cmdline_user_args()):
		return
	CardRegistry.load_in_background()


## Search the explicit test/developer path first, then the player's card
## folder, a portable game's folder, and the checkout's sibling build dir.
## The first valid exact-name ZIP wins.
func discover() -> void:
	_discover({})


## [method discover], taking the checks [param checked] that ran on worker
## threads already ([method rescan_in_background]) where they still hold.
func _discover(checked: Dictionary) -> void:
	if not change_refusal().is_empty(): return
	# A Rescan's checks still at work are let go: this reads the folder now.
	_stop_scan()
	# An `Add pack...` whose copy or check is out finishes first (campaign
	# 2026-12-02): its pictures are read on a thread through the same
	# [PackSeal] calls the start makes here ([method _wait_for_add]).
	_wait_for_add()
	_available.clear()
	_rejections.clear()
	_art_cache.clear()
	report_lines.clear()
	_take_packs(_existing_paths(), true, checked)


## The candidate files that exist, in the order they are tried.
func _existing_paths() -> Array:
	var paths: Array = []
	for path in _all_candidate_paths():
		if FileAccess.file_exists(path):
			paths.append(path)
	return paths


## Judge [param paths] in order, the first valid file of each pack taking
## it: [method discover]'s body. [param mount] false judges without
## mounting a pack's pictures — for the tests, whose mounts would outlive
## them; the game always mounts. [param prechecked]: the checks a Rescan ran
## on worker threads ([method _checked_report]); empty, the plan runs them
## itself, side by side where it may ([method _hash_plan]).
func _take_packs(paths: Array, mount := true, prechecked: Dictionary = {}) -> void:
	# The packs whose pictures will be read now, and the screen that says
	# so ([PackCheckScreen]), opened only when one will be read.
	var plan := _hash_plan(paths, prechecked)
	var files: Dictionary = plan["files"]
	var to_hash: int = plan["to_hash"]
	var screen: PackCheckScreen = PackCheckScreen.open(get_viewport()) if to_hash > 0 else null
	var checked := {"packs": 0}
	for path in paths:
		var id := _id_for(path)
		if _available.has(id):
			continue
		var started := Time.get_ticks_msec()
		var file: Dictionary = files[path]
		var seal := String(file["seal"])
		var was_sealed := bool(file["sealed"]) or bool(file["legacy"])
		var report: Dictionary
		var read_pictures := false
		# What a check beside this one took, for the line below.
		var beside_ms := 0
		if String(file["remembered"]) != "":
			# Refused at an earlier start, after its pictures were read; the
			# file has not changed since (PackSeal.refuse).
			report = {"ok": false, "why": String(file["remembered"]), "path": path}
		elif file.has("early"):
			# Refused by the quick look the count took: no picture read.
			report = file["early"]
		else:
			if not was_sealed and screen != null:
				# On the screen from its first picture: a pack refused before
				# one is read never takes a place in the count.
				var shown := String(path).get_file()
				var began := {"yet": false}
				PackSeal.progress = func(done: int, of: int) -> void:
					if not began["yet"]:
						began["yet"] = true
						checked["packs"] += 1
						screen.begin_pack(checked["packs"], to_hash, shown)
					screen.pictures(done, of)
			var before := PackSeal.pictures_hashed
			# A sealed pack's check may have run already, beside the others.
			report = _checked_report(prechecked, path, seal) if was_sealed else {}
			if report.is_empty():
				report = inspect(path, was_sealed)
			else:
				beside_ms = int(prechecked[path].get("msec", 0))
			read_pictures = PackSeal.pictures_hashed > before
			PackSeal.progress = Callable()
		if bool(report.get("ok", false)):
			if mount and bool(report.get("has_art", false)) \
					and not _mount(path, seal):
				var why := "its metadata is valid but its artwork could not be mounted"
				_rejections.append({"id": id, "path": path, "why": why})
				report_lines.append("card pack: %s refused — %s" % [path, why])
				push_warning(report_lines.back())
				continue
			_available[id] = report
			# Its script list, built beside its check ([method _scan_one]).
			var specs: Variant = prechecked.get(path, {}).get("scripts", null)
			if specs is Array and not _script_lists.has(id):
				_script_lists[id] = specs
			if not bool(file["sealed"]):
				# Hashed now, or sealed by an older build as its table alone:
				# sealed as this file from now on, the old seal used up.
				PackSeal.seal(seal, String(file["table"]) if bool(file["legacy"]) else "")
			# stderr, because the Deck Lab's stdout is its report and a
			# tool reading it saw this line first (2026-09-26). Sealed:
			# its pictures passed at an earlier start and were not read
			# again ([PackSeal]); hashed: they were read now — and the
			# milliseconds say what either cost on this machine.
			var line := "card pack: found %s (%s, %d ms)" % [path,
				"sealed" if was_sealed else "hashed", Time.get_ticks_msec() - started + beside_ms]
			report_lines.append(line)
			printerr(line)
			continue
		_rejections.append({"id": id, "path": path, "why": report.get("why", "invalid")})
		report_lines.append("card pack: %s refused — %s" % [path, report.get("why", "invalid")])
		push_warning(report_lines.back())
		if read_pictures:
			# Not read again while the file is unchanged (PackSeal.refuse).
			PackSeal.refuse(seal, String(report.get("why", "invalid")))
	# Gone before the title's first frame.
	if screen != null:
		screen.close()


# --- campaign 2026-10-12 f-packs: per-file seals, refusals remembered, an honest count ---

## What [method _take_packs] will do with each of [param paths], before
## it does it: `{files: {path: {seal, table, sealed, legacy, remembered,
## early?}}, to_hash}`.
##   * `seal` — the file's fingerprint ([method PackSeal.fingerprint]);
##     `sealed` — whether its pictures passed at an earlier start.
##   * `legacy` — an older build's seal (the zip's table alone, [method
##     PackSeal.table_fingerprint]) stands for this file: honoured for the
##     ONE file that has that table, so no player's packs are all read
##     again after the update; where two files share it (a damaged copy
##     beside the good one — the very case the old seal got wrong) it
##     stands for neither, and both are read.
##   * `remembered` — why this unchanged file was refused after its
##     pictures were read at an earlier start ([method PackSeal.refusal]),
##     or "".
##   * `early` — the refusal a quick look found (the inspection with the
##     manifest's word for the pictures, which reads none): a file that
##     fails that fails before a picture is read.
## `to_hash` counts the packs whose pictures will be read — for each pack,
## the first file that is neither sealed nor refused at once — so the
## check screen says "Pack 2 of 2", not "of 4" with two refused in a
## millisecond.
func _hash_plan(paths: Array, checked: Dictionary = {}) -> Dictionary:
	var files := _seal_plan(paths)
	# Each pack's first check, side by side on worker threads (smoothness
	# campaign 2026-12-01, F3): the quick look below and the sealed checks
	# of [method _take_packs] are the same [method inspect] calls, and
	# they share nothing; the reports wait in [param checked].
	if checked.is_empty() and check_side_by_side and _threads_here():
		var first := _first_files(paths, files)
		if first.size() > 1:
			checked.merge(_finish_scan(_start_scan(first, files)))
	var to_hash := 0
	var decided := {}
	for path in paths:
		var id := _id_for(path)
		if decided.has(id):
			continue
		var file: Dictionary = files[path]
		if String(file["remembered"]) != "":
			continue
		if bool(file["sealed"]) or bool(file["legacy"]):
			decided[id] = true
			continue
		var early := _checked_report(checked, path, String(file["seal"]))
		if early.is_empty():
			early = inspect(path, true)
		if not bool(early.get("ok", false)):
			file["early"] = early
			continue
		decided[id] = true
		to_hash += 1
	return {"files": files, "to_hash": to_hash}


## The first half of [method _hash_plan]: each file's seal, an older
## build's seal it may stand on, and a refusal remembered for it.
func _seal_plan(paths: Array) -> Dictionary:
	var files := {}
	var shared := {}
	for path in paths:
		var table := PackSeal.table_fingerprint(path)
		var seal := PackSeal.bind(table, path)
		files[path] = {"seal": seal, "table": table, "sealed": PackSeal.sealed(seal),
			"legacy": false, "remembered": ""}
		if table != "":
			shared[table] = int(shared.get(table, 0)) + 1
	for path in paths:
		var file: Dictionary = files[path]
		if bool(file["sealed"]):
			continue
		var table := String(file["table"])
		file["legacy"] = table != "" and int(shared.get(table, 0)) == 1 and PackSeal.sealed(table)
		if not bool(file["legacy"]):
			file["remembered"] = PackSeal.refusal(String(file["seal"]))
	return files

# --- end campaign 2026-10-12 f-packs ---


# --- smoothness campaign 2026-12-01 (F2, F3): the checks side by side ---

## THE PACKS ARE CHECKED SIDE BY SIDE (smoothness campaign 2026-12-01).
## The start spent 235 ms of the ten real packs' 0.55 s before the title
## in their checks, one after another on the drawing thread; a Rescan the
## same, in one frame. Each check ([method inspect]) reads one zip and its
## own contract's trusted lists and nothing another check touches, so the
## first check of every pack runs on a worker thread of its own, and what
## each found waits for the plan and the start, which use it exactly where
## they would have called [method inspect] themselves — for the same file,
## unchanged since (its seal, [PackSeal]); everything else (the order, the
## picture checks, the mounts, the seals and the reports) stays on this
## thread as it was. Off where no thread may run (the browser, a build
## without threads) and for a test that compares ([member
## check_side_by_side]).
static var check_side_by_side := true
## How many rounds of checks went to worker threads since the start (a test
## reads it, as [member PackSeal.pictures_hashed]).
static var scans_started := 0


## One round of checks on worker threads: the files, each one's seal when
## the round began, and what [method inspect] said of each — `{path:
## {seal, report}}`, written under the mutex, as is [member cancel].
class PackScan extends RefCounted:
	var paths: Array = []
	var seals: Dictionary = {}
	var reports: Dictionary = {}
	var mutex := Mutex.new()
	var cancel := false
	var task := -1


## A Rescan's round, while it is out ([method rescan_in_background]).
var _scan: PackScan = null
## path -> the seal of the file mounted from it: the same file is not
## mounted again at every Rescan (F2: 242 ms for the ten real packs, and
## the engine kept every mount's zip open).
var _mounted: Dictionary = {}


## Where worker threads may run the checks: as the pool's own build
## decides ([method CardRegistry.load_in_background]).
static func _threads_here() -> bool:
	return OS.has_feature("threads") and not OS.has_feature("web")


## The file each pack's check begins with — in [param paths]' order, the
## first of that pack not refused at an earlier start: the one the plan's
## quick look reads, or the sealed one the start checks.
static func _first_files(paths: Array, files: Dictionary) -> Array:
	var out: Array = []
	var seen := {}
	for path in paths:
		var id := _id_for(path)
		if seen.has(id) or String(files[path]["remembered"]) != "":
			continue
		seen[id] = true
		out.append(path)
	return out


## [param paths]' checks put on worker threads at once; [param files] is
## the plan that names their seals ([method _seal_plan]).
func _start_scan(paths: Array, files: Dictionary) -> PackScan:
	scans_started += 1
	var scan := PackScan.new()
	for path in paths:
		scan.paths.append(path)
		scan.seals[path] = String(files[path]["seal"])
	scan.task = WorkerThreadPool.add_group_task(_scan_one.bind(scan), scan.paths.size(),
		-1, true, "card pack checks")
	return scan


## One check of [param scan], on a worker thread: [method inspect] with the
## manifest's word for the pictures, as the plan's quick look and a sealed
## start take it — so no picture is read here.
func _scan_one(index: int, scan: PackScan) -> void:
	scan.mutex.lock()
	var stop := scan.cancel
	scan.mutex.unlock()
	if stop:
		return
	var path := String(scan.paths[index])
	var started := Time.get_ticks_msec()
	var report := inspect(path, true)
	var took := Time.get_ticks_msec() - started
	# The pack's script list too (F3: 18 ms of the start for ten packs):
	# trusted lists of the same contract, read by no other check.
	var specs: Variant = null
	if bool(report.get("ok", false)):
		var contract: Variant = _contract_of(_id_for(path))
		if contract != null:
			specs = contract.scripts()
	scan.mutex.lock()
	scan.reports[path] = {"seal": scan.seals[path], "report": report, "msec": took,
		"scripts": specs}
	scan.mutex.unlock()


## The expansion contract of [param id], null for Pack 1 (this file's own).
static func _contract_of(id: String) -> Variant:
	for contract in expansions():
		if contract.ID == id:
			return contract
	return null


## What [param scan] found, once every check is done (waited for here).
static func _finish_scan(scan: PackScan) -> Dictionary:
	WorkerThreadPool.wait_for_group_task_completion(scan.task)
	return scan.reports


## The report a check beside this one gave for [param path], when the
## file is the one it read ([param seal]); {} to check it here. A refusal
## is checked again here: it is rare, and what it reads stays exactly as
## before.
static func _checked_report(checked: Dictionary, path: String, seal: String) -> Dictionary:
	var one: Variant = checked.get(path, null)
	if seal == "" or not (one is Dictionary) or String(one.get("seal", "")) != seal:
		return {}
	var report: Variant = one.get("report", null)
	if not (report is Dictionary) or not bool(report.get("ok", false)):
		return {}
	return report


## Mount the pictures of the pack at [param path] — once for the same file
## ([param seal]); a file mounted again under the same name and table was
## the very same file, and the mount added nothing.
func _mount(path: String, seal: String) -> bool:
	if seal != "" and String(_mounted.get(path, "")) == seal:
		return true
	if not ProjectSettings.load_resource_pack(path, false):
		return false
	_mounted[path] = seal
	return true


## THE CARD PACKS PAGE'S RESCAN, ITS CHECKS OFF THE DRAWING THREAD (F2):
## the folder is read, each pack's check put on a worker thread, and this
## returns at once; when they are done ([method _process]) the rescan
## finishes as [method rescan] with `background` does, taking their
## reports, and [signal rescanned] is emitted. The caller waits while
## [method is_rescanning], then for the pool. False where no thread may
## run or a session holds the catalogue — the caller calls [method rescan]
## instead, which answers as it always did.
func rescan_in_background() -> bool:
	if _scan != null:
		return true
	if not change_refusal().is_empty() or not check_side_by_side or not _threads_here():
		return false
	var paths := _existing_paths()
	var files := _seal_plan(paths)
	var first := _first_files(paths, files)
	if first.is_empty():
		return false
	# The trusted lists each check reads are filled here, before the
	# threads read them while this thread goes on drawing.
	_warm_contracts()
	_scan = _start_scan(first, files)
	set_process(true)
	return true


## True while a Rescan's checks are out.
func is_rescanning() -> bool:
	return _scan != null


func _process(_delta: float) -> void:
	# An `Add pack...` out ([method add_pack]) is seen to its end once no
	# Rescan's checks are out: the Rescan it asks for then reads its pack.
	if _adding != null and _scan == null:
		_add_step()
	if _scan == null:
		set_process(_adding != null)
		return
	if not WorkerThreadPool.is_group_task_completed(_scan.task):
		return
	var checked := _finish_scan(_scan)
	_scan = null
	set_process(_adding != null)
	_rescan(true, checked)


## The round out, stopped and waited for (each check in hand finishes; the
## rest do not start). Nothing it found is used.
func _stop_scan() -> void:
	if _scan == null:
		return
	_scan.mutex.lock()
	_scan.cancel = true
	_scan.mutex.unlock()
	WorkerThreadPool.wait_for_group_task_completion(_scan.task)
	_scan = null
	set_process(_adding != null)


func _exit_tree() -> void:
	_stop_scan()
	_cancel_add()


## Each contract's trusted lists read here, on the drawing thread, before
## checks run beside it: they are kept on first use, and two threads must
## never be the first together.
static func _warm_contracts() -> void:
	# Each list is asked for only while it is not kept yet: asked for, a
	# kept list is handed out as a copy, milliseconds for nothing here.
	for contract in expansions():
		contract.names()
	if PortalPack._printings.is_empty(): PortalPack.printings()
	if FifthEditionPack._printings.is_empty(): FifthEditionPack.printings()
	if MirageBlockPack._printings.is_empty(): MirageBlockPack.printings()
	if TempestBlockPack._printings.is_empty(): TempestBlockPack.printings()
	if UrzaBlockPack._printings.is_empty(): UrzaBlockPack.printings()
	if FifthEditionPack._shared.is_empty(): FifthEditionPack.shared()
	if MirageBlockPack._shared.is_empty(): MirageBlockPack.shared()
	if TempestBlockPack._shared.is_empty(): TempestBlockPack.shared()
	if UrzaBlockPack._shared.is_empty(): UrzaBlockPack.shared()
	PackRecipes.pack_one_rules_note()

# --- end smoothness campaign 2026-12-01 ---


## Every place a pack may be, pack by pack, in the order they are tried.
func _all_candidate_paths() -> Array:
	return candidate_paths() + candidate_paths(FallenEmpiresPack.ID) + candidate_paths(IceAgePack.ID) \
		+ candidate_paths(HomelandsPack.ID) + candidate_paths(AlliancesPack.ID) + candidate_paths(PortalPack.ID) \
		+ candidate_paths(FifthEditionPack.ID) + candidate_paths(MirageBlockPack.ID) + candidate_paths(TempestBlockPack.ID) \
		+ candidate_paths(UrzaBlockPack.ID)


## Which pack a file is, by its exact name; Pack 1 for any other name.
static func _id_for(path: String) -> String:
	match path.get_file():
		FallenEmpiresPack.FILE_NAME: return FallenEmpiresPack.ID
		IceAgePack.FILE_NAME: return IceAgePack.ID
		HomelandsPack.FILE_NAME: return HomelandsPack.ID
		AlliancesPack.FILE_NAME: return AlliancesPack.ID
		PortalPack.FILE_NAME: return PortalPack.ID
		FifthEditionPack.FILE_NAME: return FifthEditionPack.ID
		MirageBlockPack.FILE_NAME: return MirageBlockPack.ID
		TempestBlockPack.FILE_NAME: return TempestBlockPack.ID
		UrzaBlockPack.FILE_NAME: return UrzaBlockPack.ID
	return ID


## Re-read the configured folder immediately. An enabled id remains in
## Settings when its ZIP is absent or invalid, so repairing the file and
## pressing Rescan brings it back without making the player enable it twice.
##
## With [param background] (campaign 2026-11-26: the Card Packs page's
## Rescan and the end of the pack builder's job froze the window for most
## of a second) the card pool is rebuilt on a thread, as [method
## set_enabled_many] does it, and this returns at once: the caller shows
## that it is working and waits for [method CardRegistry.poll]. Without it,
## or where no thread may run, the pool is rebuilt here as before.
func rescan(background := false) -> void:
	_rescan(background, {})


## [method rescan], with the checks [param checked] that ran beside it.
func _rescan(background: bool, checked: Dictionary) -> void:
	if not change_refusal().is_empty(): return
	_discover(checked)
	_configure_registry()
	if not background or not CardRegistry.load_in_background():
		CardRegistry.ensure_loaded()
	rescanned.emit()


static func candidate_paths(id := ID) -> Array[String]:
	var out: Array[String] = []
	var file_name := file_name_for(id)
	var explicit := OS.get_environment("SHANDALAR_PACK_" + id.trim_prefix("pack-")).strip_edges()
	if explicit != "":
		out.append(explicit)
	var card_folder := GamePaths.cardpacks_folder().path_join(file_name)
	if not out.has(card_folder):
		out.append(card_folder)
	# On Android the executable is the system's; the app's shared-storage
	# corner is what "beside the game" means there (GamePaths).
	var beside := GamePaths.android_files_dir()
	if beside == "":
		beside = GamePaths.executable_dir(OS.get_executable_path(),
			OS.has_feature("macos"))
	for path in [beside.path_join(file_name),
			beside.path_join("cardpacks").path_join(file_name)]:
		if not out.has(path):
			out.append(path)
	if not OS.has_feature("standalone"):
		var checkout := ProjectSettings.globalize_path("res://").trim_suffix("/")
		var development := checkout.get_base_dir().path_join(
			"shandalar-packs").path_join(file_name)
		if not out.has(development):
			out.append(development)
	return out


## Validate the exact Pack 1 contract before trusting any catalog data. A
## metadata-only build is accepted only by the isolated test profile; a pack a
## player can enable carries the exact 754 expected image paths and still no code.
## With [param art_trusted] — a sealed pack, [PackSeal] — the manifest's word
## for the artwork digest stands and no picture is read; everything else runs.
static func inspect(path: String, art_trusted := false) -> Dictionary:
	if path.get_file() == UrzaBlockPack.FILE_NAME:
		return UrzaBlockPack.inspect(path, art_trusted)
	if path.get_file() == TempestBlockPack.FILE_NAME:
		return TempestBlockPack.inspect(path, art_trusted)
	if path.get_file() == MirageBlockPack.FILE_NAME:
		return MirageBlockPack.inspect(path, art_trusted)
	if path.get_file() == FifthEditionPack.FILE_NAME:
		return FifthEditionPack.inspect(path, art_trusted)
	if path.get_file() == PortalPack.FILE_NAME:
		return PortalPack.inspect(path, art_trusted)
	if path.get_file() == HomelandsPack.FILE_NAME:
		return HomelandsPack.inspect(path, art_trusted)
	if path.get_file() == AlliancesPack.FILE_NAME:
		return AlliancesPack.inspect(path, art_trusted)
	if path.get_file() == IceAgePack.FILE_NAME:
		return IceAgePack.inspect(path, art_trusted)
	if path.get_file() == FallenEmpiresPack.FILE_NAME:
		return FallenEmpiresPack.inspect(path, art_trusted)
	if path.get_file() != FILE_NAME:
		return _refusal("must be named exactly " + FILE_NAME)
	# The declared sizes first, as Packs 6 and 7 always did (bug pass
	# 2026-10-03): `read_file` below allocates whatever an entry declares,
	# and the name checks before it do not bound a single byte.
	if not PortalPack.bounded_zip(path, MAX_ENTRIES):
		return _refusal("invalid ZIP directory or Pack 1 size limit exceeded")
	var reader := ZIPReader.new()
	if reader.open(path) != OK:
		return _refusal("not a ZIP file")
	var names := Array(reader.get_files())
	names.sort()
	for required in EXPECTED_FILES:
		if not names.has(required):
			reader.close()
			return _refusal("its file list is not the Pack 1 layout")
	for name in names:
		if (not String(name).begins_with(PREFIX) \
				and not String(name).begins_with("skin/cardart/")) \
				or String(name).contains("..") or String(name).contains("\\"):
			reader.close()
			return _refusal("unsafe ZIP entry: " + String(name))
	var manifest_bytes := reader.read_file(MANIFEST)
	var catalog_bytes := reader.read_file(CATALOG)
	var cards_bytes := reader.read_file(CARDS)
	var readme_bytes := reader.read_file(README)
	var manifest: Variant = JSON.parse_string(manifest_bytes.get_string_from_utf8())
	var catalog: Variant = JSON.parse_string(catalog_bytes.get_string_from_utf8())
	var cards: Variant = JSON.parse_string(cards_bytes.get_string_from_utf8())
	if not (manifest is Dictionary) or not (catalog is Dictionary) or not (cards is Array):
		reader.close()
		return _refusal("one of its JSON files cannot be read")
	var metadata := EXPECTED_FILES.duplicate()
	metadata.sort()
	var complete := EXPECTED_FILES.duplicate()
	complete.append_array(_expected_art_files(cards))
	complete.sort()
	if names != metadata and names != complete:
		reader.close()
		return _refusal("its file list is not the Pack 1 layout")
	if names == metadata and not OS.has_feature("shandalar_test"):
		reader.close()
		return _refusal("its 754 Pack 1 art files are missing")
	var checksums: Variant = manifest.get("checksums", {})
	var metadata_hashes := {
		"catalog.json": _sha256(catalog_bytes),
		"cards.json": _sha256(cards_bytes),
		"README.txt": _sha256(readme_bytes),
	}
	if not (checksums is Dictionary) \
			or checksums.get("algorithm", "") != "sha256" \
			or checksums.get("metadata", {}) != metadata_hashes:
		reader.close()
		return _refusal("its metadata checksum does not match")
	var version := String(manifest.get("version", ""))
	var minimum := String(manifest.get("minimum_game_version", ""))
	var game_version := String(ProjectSettings.get_setting(
		"application/config/version", "0.0.0"))
	if not _valid_version(version) or not _valid_version(minimum):
		reader.close()
		return _refusal("its version fields are invalid")
	if _version_less(game_version, minimum):
		reader.close()
		return _refusal("requires game version %s or newer (this is %s)" % [
			minimum, game_version])
	if manifest.get("pack_format", 0) != 1 or manifest.get("id", "") != ID \
			or manifest.get("file_name", "") != FILE_NAME:
		return _refusal("its manifest does not identify Pack 1")
	if manifest.get("new_rules_identities", []) != ADDED_NAMES:
		return _refusal("its four new rules identities do not match Pack 1")
	if not _counts_match(manifest.get("counts", {})) \
			or not _counts_match(catalog.get("counts", {})) \
			or catalog.get("pack_id", "") != ID:
		return _refusal("its published counts do not match Pack 1")
	var sets: Variant = catalog.get("sets", {})
	if not (sets is Dictionary):
		return _refusal("its set catalog is missing")
	var catalog_pairs := {}
	var distinct := {}
	for code in CardRegistry.SET_ORDER:
		var one: Variant = sets.get(code, {})
		if not (one is Dictionary) or not (one.get("names", null) is Array):
			return _refusal("its %s checklist is missing" % code)
		var names_in_set: Array = one["names"]
		var expected: Array = EXPECTED_SET_COUNTS[code]
		if names_in_set.size() != int(expected[0]) \
				or int(one.get("named_cards", -1)) != int(expected[0]) \
				or int(one.get("published_printings", -1)) != int(expected[1]):
			return _refusal("its %s checklist has the wrong counts" % code)
		var local := {}
		for value: Variant in names_in_set:
			var card_name: String = value if value is String else ""
			if card_name == "" or local.has(card_name):
				return _refusal("its %s checklist has an invalid name" % code)
			local[card_name] = true
			distinct[card_name] = true
			catalog_pairs[code + "|" + card_name] = true
	if catalog_pairs.size() != 1270 or distinct.size() != 901:
		return _refusal("its set checklists do not total Pack 1")
	if cards.size() != 373:
		return _refusal("it does not contain 373 Pack 1 card entries")
	var got_names: Array[String] = []
	var pairs := {}
	for row in cards:
		if not (row is Dictionary):
			return _refusal("one of its Pack 1 card entries is invalid")
		var name_value: Variant = row.get("name", "")
		var set_value: Variant = row.get("set", "")
		var card_name: String = name_value if name_value is String else ""
		var code: String = set_value if set_value is String else ""
		var pair := code + "|" + card_name
		if card_name == "" or not EXPECTED_SET_COUNTS.has(code) \
				or not catalog_pairs.has(pair):
			return _refusal("one of its Pack 1 card entries is outside the catalog")
		got_names.append(card_name)
		pairs[pair] = true
	if pairs.size() != 373:
		return _refusal("its Pack 1 set entries are not unique")
	for wanted in ADDED_NAMES:
		if not got_names.has(wanted):
			return _refusal("its four new rules identities do not match Pack 1")
	# THE PICTURES LAST (robustness campaign of 2026-10-12), as Packs 2–9
	# always had them: a Pack 1 refused for its version, its identity or
	# its checklists is refused before a single picture is read — it was
	# read whole first, and a pack refused that way, never sealed, was
	# read whole again at every start.
	var artwork: Variant = checksums.get("artwork", {})
	var art_names: Array = []
	for name in names:
		if not metadata.has(name):
			art_names.append(name)
	var art_ok := artwork is Dictionary \
			and int(artwork.get("files", -1)) == art_names.size() \
			and String(artwork.get("sha256", "")) == PackSeal.artwork_sha256(reader,
				art_names, PackSeal.claimed_artwork(manifest) if art_trusted else "", path)
	reader.close()
	if not art_ok:
		return _refusal("its artwork checksum does not match")
	# The note shown is this build's (campaign 2026-12-01): the contract
	# never compared the zip's, and one built before 0.70.17 still called
	# Shahrazad and Word of Command digital adaptations.
	manifest["rules_note"] = PackRecipes.pack_one_rules_note()
	return {"ok": true, "why": "", "path": path, "manifest": manifest,
		"catalog": catalog, "cards": cards, "has_art": names == complete}


static func _refusal(why: String) -> Dictionary:
	return {"ok": false, "why": why}


static func _counts_match(value: Variant) -> bool:
	if not (value is Dictionary):
		return false
	for key in EXPECTED_COUNTS:
		if int(value.get(key, -1)) != int(EXPECTED_COUNTS[key]):
			return false
	return true


static func _sha256(payload: PackedByteArray) -> String:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(payload)
	return hashing.finish().hex_encode()


static func _valid_version(value: String) -> bool:
	var parts := value.split(".")
	if parts.size() != 3:
		return false
	for part in parts:
		if part == "" or not part.is_valid_int() or int(part) < 0:
			return false
	return true


static func _version_less(left: String, right: String) -> bool:
	var a := left.split(".")
	var b := right.split(".")
	for i in 3:
		var av := int(a[i]) if i < a.size() and a[i].is_valid_int() else 0
		var bv := int(b[i]) if i < b.size() and b[i].is_valid_int() else 0
		if av != bv:
			return av < bv
	return false


static func _expected_art_files(cards: Array) -> Array:
	var out: Array = []
	for row in cards:
		if not (row is Dictionary):
			continue
		var name := String(row.get("name", ""))
		var code := String(row.get("set", ""))
		var stem := _snake(name)
		for suffix in [".jpg", "_card.jpg"]:
			out.append(PREFIX + "art/%s/%s%s" % [code, stem, suffix])
			if ADDED_NAMES.has(name):
				out.append("skin/cardart/%s%s" % [stem, suffix])
	return out


static func _snake(value: String) -> String:
	var out := ""
	for character in value.to_lower():
		var code := character.unicode_at(0)
		out += character if (code >= 97 and code <= 122) \
			or (code >= 48 and code <= 57) else "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	return out.trim_prefix("_").trim_suffix("_")


## The found packs in PACK-NUMBER order ([method sort_ids]): Pack 10 after
## Pack 9, never between Packs 1 and 2 as a text sort put it.
func available_ids() -> Array[String]:
	var ids: Array[String] = []
	for id in _available:
		ids.append(String(id))
	sort_ids(ids)
	return ids


## THE PACK NUMBER OF [param id] — 10 for `pack-10` — or 0 for anything
## that is not a numbered pack id. Read as a whole number, never a digit at
## a time: Pack 10 is the first two-digit pack (2026-11-06).
static func number_of(id: String) -> int:
	var digits := id.trim_prefix("pack-")
	return int(digits) if id.begins_with("pack-") and digits.is_valid_int() else 0


## Sort [param ids] in place by pack number (`pack-2` before `pack-10`), an
## id that is no numbered pack after them in text order. A plain
## [method Array.sort] compares text and puts `pack-10` second.
static func sort_ids(ids: Array) -> void:
	ids.sort_custom(func(a: Variant, b: Variant) -> bool:
		var left := number_of(String(a))
		var right := number_of(String(b))
		if left != right:
			return left != 0 and (right == 0 or left < right)
		return String(a) < String(b))


func has_pack(id: String) -> bool:
	return _available.has(id)


func is_enabled(id: String) -> bool:
	return has_pack(id) and Settings.enabled_card_packs().has(id)


func info(id: String) -> Dictionary:
	if not _available.has(id):
		return {}
	var report: Dictionary = _available[id]
	var manifest: Dictionary = report["manifest"].duplicate(true)
	manifest["path"] = report["path"]
	manifest["enabled"] = is_enabled(id)
	return manifest


func entry_records(id: String) -> Array:
	if not _available.has(id):
		return []
	return Array(_available[id].get("cards", [])).duplicate(true)


## Status for the Options > Card Packs page, including a useful refusal
## when the exact file exists but validation rejected it.
func status(id: String) -> Dictionary:
	if has_pack(id):
		var accepted := info(id)
		accepted["available"] = true
		accepted["rejection"] = ""
		return accepted
	var rejected := {}
	for one in _rejections:
		if one.get("id", ID) == id:
			rejected = one
			break
	return {
		"id": id,
		"file_name": file_name_for(id),
		"version": PACK_VERSION,
		"minimum_game_version": MINIMUM_GAME_VERSION,
		"available": false,
		"enabled": false,
		"path": rejected.get("path", candidate_paths(id)[0]),
		"rejection": rejected.get("why", "not found"),
	}


func set_enabled(id: String, enabled: bool) -> bool:
	if not change_refusal().is_empty(): return false
	if not has_pack(id):
		return false
	var ids := Settings.enabled_card_packs()
	if enabled and not ids.has(id):
		ids.append(id)
	elif not enabled:
		ids.erase(id)
	Settings.set_enabled_card_packs(ids)
	if not enabled:
		# A pack switched off draws nothing ([method art_path]); what was
		# kept of its pictures, and the others', is let go.
		_art_cache.clear()
	_configure_registry()
	CardRegistry.ensure_loaded()
	changed.emit(id, enabled)
	return true


## SEVERAL PACKS SWITCHED AT ONCE, IN ONE REBUILD (0.60.15, the owner's
## ruling of 2026-11-03: "the packs are switched on in ONE registry
## rebuild"): [param ids] enabled (or disabled) with one settings write and
## one rebuild of the card pool. [method set_enabled] one by one rebuilt the
## pool once a pack — eight times for Packs 2–9, 3.2 s on the desk from all
## off (1.2 s again in the same session). With [param background] the
## rebuild compiles on a thread ([method CardRegistry.load_in_background],
## the start-up's own build) and this returns at once: the caller shows its
## hourglass and waits for [method CardRegistry.poll] — the Embark's and the
## resume's ([method AdventurePacks.activate], [method AdventurePacks.resume]).
## Without it, or where no thread may run (the Web), the rebuild is done
## here, in the foreground. False, and nothing changed, while a session
## holds the catalogue or when one of [param ids] is not installed; true
## with nothing to do when every one is already as asked. [signal changed]
## is emitted for each pack that moved, after the settings are written.
func set_enabled_many(ids: Array[String], enabled: bool, background := false) -> bool:
	if not change_refusal().is_empty(): return false
	for id in ids:
		if not has_pack(id):
			return false
	var now := Settings.enabled_card_packs()
	var moved: Array[String] = []
	for id in ids:
		if enabled and not now.has(id):
			now.append(id)
			moved.append(id)
		elif not enabled and now.has(id):
			now.erase(id)
			moved.append(id)
	if moved.is_empty():
		return true
	Settings.set_enabled_card_packs(now)
	if not enabled:
		_art_cache.clear()
	_configure_registry()
	if not background or not CardRegistry.load_in_background():
		CardRegistry.ensure_loaded()
	for id in moved:
		changed.emit(id, enabled)
	return true


## The exact full path shown by the Card Packs page. Creating the folder is
## harmless and makes Open Folder useful before the first ZIP exists.
func ensure_folder() -> String:
	var full := ProjectSettings.globalize_path(GamePaths.cardpacks_folder())
	DirAccess.make_dir_recursive_absolute(full)
	return full


func open_folder() -> void:
	if not OS.has_feature("web"):
		OS.shell_open(ensure_folder())


# --------------------------------------------------------- Add pack... --

## Options > Card Packs > `Add pack...` answered: `{"ok", "id", "message"}`,
## the line the page shows under its buttons.
signal pack_added(result: Dictionary)

## Where a chosen zip is checked before it may replace anything.
const INCOMING := "user://cardpack_incoming"
## No numbered pack is bigger, nor holds more entries (Packs 8 to 10).
const ADD_MAX_BYTES := 384 * 1024 * 1024
const ADD_MAX_ENTRIES := 2676


## THE SKIN PACK'S SCRIPT, loaded when one of its static helpers is asked
## for (0.60.13 bug campaign, h5-6): `SkinPack` is an autoload's name, and
## a `--script` tool that reaches this file (the AutoDeck CLI) is compiled
## before the autoloads are named — "Identifier not found: SkinPack" on
## every run. A preload would not do: skin_pack.gd names this autoload.
static func _skin_pack() -> Script:
	return load("res://game/skin_pack.gd")


## THE WAY TO ADD A PACK WITHOUT A FOLDER (the owner, 2026-10-21, on the
## mockups: *"Yes A is the leanest"*). A phone's game folder lies under
## Android/data, which its own file manager will not open and Open Folder
## cannot either; until this a numbered pack reached it only over adb
## (`docs/android-experimental.md`). The button is on every platform but
## the browser, which has no pack folder: the platform's own file box
## where the engine has one, as Options › Skin's `Choose...` opens
## ([method SkinPack.pick]), then [method add_pack].
func pick_pack() -> void:
	if OS.has_feature("web"):
		return
	var box := FileDialog.new()
	box.name = "CardPackChooser"
	box.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	# After the mode: setting the mode retitles the box ("Open a File").
	box.title = "Choose a card pack zip"
	box.access = FileDialog.ACCESS_FILESYSTEM
	box.filters = PackedStringArray(["*.zip ; Card packs"])
	box.use_native_dialog = Controls.system_file_box()
	box.size = Vector2i(760, 520)
	box.current_dir = _skin_pack().pick_start_dir()
	box.file_selected.connect(func(path: String) -> void:
		box.queue_free()
		add_pack(path))
	box.canceled.connect(box.queue_free)
	add_child(box)
	box.popup_centered()


## [method install_pack] into the pack folder, then a Rescan so the page
## shows the pack, and [signal pack_added] with the outcome. Not while a
## LAN table has the catalogue locked ([method change_refusal]), nor while
## another pack is still being added.
##
## BESIDE THE WINDOW (campaign 2026-12-02, shell-1): the press held the
## window through two whole copies of the zip, a Rescan that read the
## new pack's pictures and a rebuild of the card pool — 402 ms for a 62 KB
## metadata pack with every pack on, seconds for a real 250 MB one on an
## SD card or the headset, with nothing on screen. Now only the zip's
## table is read here (is it a pack at all?); the copy and its check run
## on a thread of their own ([method _add_work]), the Rescan after it
## reads the folder beside the window ([method rescan_in_background]) and
## the pool is rebuilt on a thread. Returns the outcome when it is known
## at once — a refusal, a zip that is no pack — and [signal pack_added]
## says it; otherwise `{"ok": false, "id", "message": "", "working":
## true}`, [signal add_started] says the work is out, [method is_adding]
## stays true until it is done, and [signal pack_added] says what it came
## to. [param folder]: the card folder unless a test names its own.
func add_pack(source: String, folder := "") -> Dictionary:
	var refusal := change_refusal()
	if refusal == "" and _adding != null:
		refusal = STILL_ADDING
	var result := {"ok": false, "id": "", "message": refusal}
	if refusal == "":
		sweep_incoming()
		var job := _add_job(source, folder if folder != "" else ensure_folder())
		result = job.result
		if not job.done:
			_adding = job
			if _threads_here():
				# The trusted lists the check reads, filled here first, as
				# for a Rescan's checks ([method rescan_in_background]).
				_warm_contracts()
				job.thread = Thread.new()
				if job.thread.start(_add_work.bind(job)) != OK:
					job.thread = null      # done in one go instead ([method _add_step])
			set_process(true)
			add_started.emit(job.shown)
			return {"ok": false, "id": job.id, "message": "", "working": true}
	pack_added.emit(result)
	return result


## WHICH PACK [param source] IS, by what it holds — "" when it is none.
## Not by its name: a browser saves a second download as `… (1).zip`, and
## the pack's own contract then refuses the name ("must be named
## exactly"). Each pack keeps everything under its own `card_packs/<pack>/`
## folder, so the first entry under one says which; the zip's directory is
## bounded first, as every contract bounds it, before one name is read.
static func pack_in(source: String) -> String:
	if not PortalPack.bounded_zip(source, ADD_MAX_ENTRIES, ADD_MAX_BYTES):
		return ""
	var reader := ZIPReader.new()
	if reader.open(source) != OK:
		return ""
	var names := reader.get_files()
	reader.close()
	var prefixes := {PREFIX: ID}
	for contract in expansions():
		prefixes[contract.PREFIX] = contract.ID
	for name in names:
		for prefix in prefixes:
			if name.begins_with(prefix):
				return prefixes[prefix]
	return ""


## Copy [param source] into [param folder] under its pack's exact name, but
## only once the copy has passed that pack's own checks: it is copied whole
## to [const INCOMING] first and judged there ([method inspect]), so a
## wrong version, a half download or a zip of something else never
## replaces a pack that works. The copy goes into the folder whole or not
## at all. In one go: [method add_pack] does the same beside the window.
static func install_pack(source: String, folder: String) -> Dictionary:
	var job := _add_job(source, folder)
	if not job.done:
		_add_work(job)
	return job.result


# --- campaign 2026-12-02 (packs): Add pack... beside the window ---

## [method add_pack]'s work is out: the copy and its check run beside the
## window from now on, and [signal pack_added] says what they came to.
signal add_started(shown: String)

const STILL_ADDING := "Another pack is still being added. Try again in a moment."
## Bytes a block, and how long the copy goes on between two looks at
## whether it was stopped.
const ADD_BLOCK := 1 << 20
const ADD_SLICE_USEC := 50_000


## ONE `Add pack...`: what was chosen, the pack it is, where it is checked
## ([member staged], in [const INCOMING]) and where it goes ([member dest]).
## The thread doing it writes [member result], [member sealable] and
## [member done]; this thread reads them once the thread is joined.
## [member cancel] is shared, under the mutex.
class PackAdd extends RefCounted:
	var source := ""
	var shown := ""
	var id := ""
	var folder := ""
	var staged := ""
	var dest := ""
	## The skin pack's script, whose copy helpers do the copying
	## ([method CardPacks._skin_pack]); taken on this thread.
	var copier: Script = null
	## `{ok, id, message}`, the line the page shows.
	var result: Dictionary = {}
	## The file now in the folder is the very file whose pictures were read
	## (moved there, not copied again): it may be sealed ([PackSeal]).
	var sealable := false
	var done := false
	var thread: Thread = null
	var mutex := Mutex.new()
	var cancel := false

	func stopped() -> bool:
		mutex.lock()
		var out := cancel
		mutex.unlock()
		return out


## The `Add pack...` out, while it is ([method add_pack]).
var _adding: PackAdd = null


## True while an [method add_pack] is copying or checking its zip.
func is_adding() -> bool:
	return _adding != null


## [param source] looked at (is it a numbered pack at all — its table
## only) and its job laid out; done at once, with its refusal, when it is
## no pack.
static func _add_job(source: String, folder: String) -> PackAdd:
	var job := PackAdd.new()
	job.source = source
	job.shown = source.get_file()
	job.folder = folder
	job.copier = _skin_pack()
	job.id = pack_in(source)
	if job.id == "":
		_add_end(job, false, "%s is not a numbered card pack (Pack-1 to Pack-10)." % job.shown)
		return job
	var file_name := file_name_for(job.id)
	job.staged = ProjectSettings.globalize_path(INCOMING).path_join(file_name)
	job.dest = folder.path_join(file_name)
	return job


## THE ADD ITSELF, on its own thread (or in one go where none may run):
## the zip copied whole into [const INCOMING]; judged there with EVERY
## PICTURE READ — the bug campaign of 2026-12-02 (shell-10) found it judged
## on the manifest's word for the pictures, so a copy damaged in one
## picture replaced a pack that worked, and the Rescan after refused it;
## then moved into the folder (copied, where a move cannot be), whole or
## not at all. Stopped ([member PackAdd.cancel]) between blocks of the
## copy and between the steps, it leaves nothing behind and replaces
## nothing.
static func _add_work(job: PackAdd) -> void:
	var shown := job.shown
	DirAccess.make_dir_recursive_absolute(job.staged.get_base_dir())
	if _add_copy(job, job.source, job.staged) != OK:
		_add_end(job, false, "%s could not be copied." % shown)
		return
	var report := inspect(job.staged, false)
	if job.stopped() or not bool(report.get("ok", false)):
		DirAccess.remove_absolute(job.staged)
		_add_end(job, false, "%s was not added: %s" % [shown, String(report.get("why", "refused"))])
		return
	# Moved beside the pack it replaces, then over it: the folder never
	# holds half a pack. A move that cannot be made (another disk, say)
	# is a copy, whose bytes nobody read: that file is not sealed, and
	# the Rescan reads its pictures, as it always did.
	var pending := Settings.pending_path(job.dest)
	var placed := DirAccess.rename_absolute(job.staged, pending)
	var moved := placed == OK
	if moved:
		placed = DirAccess.rename_absolute(pending, job.dest)
		if placed != OK:
			# Windows will not rename over a file that is open (the pack
			# mounted this run): copied over it in place, as ever.
			moved = false
			placed = job.copier._put_in_place(OK, pending, job.dest)
	else:
		placed = _add_copy(job, job.staged, job.dest)
	if FileAccess.file_exists(job.staged):
		DirAccess.remove_absolute(job.staged)
	if placed != OK:
		_add_end(job, false, "%s could not be copied into %s." % [shown, GamePaths.shown(job.folder)])
		return
	job.sealable = moved
	_add_end(job, true, "%s is added as %s. Press its Enable to use it." % [
		label_for(job.id), job.dest.get_file()])


## [param from] copied to [param to] whole or not at all ([method
## SkinPack.copy_whole]'s way: to the pending name, checked, renamed),
## a block at a time with a look at [member PackAdd.cancel] between.
static func _add_copy(job: PackAdd, from: String, to: String) -> Error:
	var pending := Settings.pending_path(to)
	var copy: RefCounted = job.copier.Copy.new()
	var err: Error = copy.call(&"open", from, pending)
	if err != OK:
		copy.call(&"abandon")
		return err
	while copy.call(&"step", ADD_BLOCK, ADD_SLICE_USEC):
		if job.stopped():
			break
	if job.stopped():
		copy.call(&"abandon")
		return ERR_SKIP
	return job.copier._put_in_place(copy.call(&"close"), pending, job.copier._pending_target(pending))


static func _add_end(job: PackAdd, ok: bool, message: String) -> void:
	job.result = {"ok": ok, "id": job.id, "message": message}
	job.done = true


## One frame of the add out: nothing while its thread works; then what it
## came to — the new file sealed when its pictures were read in it, the
## Rescan beside the window, and [signal pack_added].
func _add_step() -> void:
	var job := _adding
	if job.thread != null:
		if job.thread.is_alive():
			return
		job.thread.wait_to_finish()
		job.thread = null
	elif not job.done:
		# No thread may run here: in one go, a frame after the press.
		_add_work(job)
	_adding = null
	if bool(job.result.get("ok", false)):
		if job.sealable:
			PackSeal.seal(PackSeal.fingerprint(job.dest))
		if not rescan_in_background():
			rescan(true)
	pack_added.emit(job.result)


## The add's thread waited for, when one is out: what it does is then done
## ([method _add_step] takes the rest a frame later).
func _wait_for_add() -> void:
	if _adding != null and _adding.thread != null:
		_adding.thread.wait_to_finish()
		_adding.thread = null


## The add out let go — the game closing: the copy stops between two
## blocks and leaves nothing; a check already reading is waited for, and
## nothing is put in the folder after it.
func _cancel_add() -> void:
	if _adding == null:
		return
	var job := _adding
	_adding = null
	job.mutex.lock()
	job.cancel = true
	job.mutex.unlock()
	if job.thread != null:
		job.thread.wait_to_finish()
		job.thread = null
	elif FileAccess.file_exists(job.staged):
		DirAccess.remove_absolute(job.staged)

# --- end campaign 2026-12-02 (packs) ---


## A CHECK COPY A KILLED ADD LEFT IS CLEARED (robustness campaign
## 2026-12-16, rsave-4): a game killed, crashed or cut from power while
## [method _add_work] copied or read a pack left its whole copy (up to
## 250 MB) in [const INCOMING] for good. At each start ([method _ready])
## and each `Add pack...` ([method add_pack]), the folder's plain files
## last written [constant INCOMING_STALE_SECONDS] or more before [param
## now] (the clock's time when negative) are removed — the folder holds
## nothing but the adds' copies; a younger one may be another running
## game's add, and stays. Folders and links in it are never touched.
## How many went.
const INCOMING_STALE_SECONDS := 60 * 60

static func sweep_incoming(now := -1.0) -> int:
	var folder := ProjectSettings.globalize_path(INCOMING)
	var dir := DirAccess.open(folder)
	if dir == null:
		return 0
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	var removed := 0
	for name in dir.get_files():
		if dir.is_link(name):
			continue
		var at := folder.path_join(name)
		var written := FileAccess.get_modified_time(at)
		if written > 0 and now - written >= INCOMING_STALE_SECONDS and DirAccess.remove_absolute(at) == OK:
			removed += 1
	return removed


## Available installed printings. Earlier packs expose their supplied
## printing per name/set; the Portal sets, Fifth Edition and the Mirage,
## Tempest and Urza blocks carry every numbered version.
func printing_choices(card_name: String) -> Array:
	if not _printing_cache_ready:
		for id in available_ids():
			if not is_enabled(id): continue
			for row in _available[id].cards:
				var choice_id: String = row.set + (":" + row.collector_number if _numbered_set(row.set) else "")
				var entries: Array = _printing_cache.get(row.name, [])
				var duplicate := false
				for old in entries:
					if old.id == choice_id: duplicate = true
				if not duplicate:
					entries.append({"id": choice_id, "set": row.set, "number": row.get("collector_number", ""),
						"artist": row.get("artist", ""), "rarity": row.get("rarity", ""), "name": row.name})
				_printing_cache[row.name] = entries
		_printing_cache_ready = true
	var out: Array = _printing_cache.get(card_name, []).duplicate(true)
	if CardRegistry.has_card(card_name):
		var data := CardRegistry.get_card(card_name)
		var represented := false
		for row in out:
			if row.set == data.set_code: represented = true
		if not represented and CardRegistry.SET_ORDER.has(data.set_code):
			out.push_front({"id": data.set_code, "set": data.set_code, "number": "", "name": card_name,
				"artist": CardRegistry.artist_of(card_name, data.set_code),
				"rarity": CardRegistry.rarity_of(card_name, data.set_code)})
	return out


## Pack-aware art remains cosmetic: only a validated catalogue row can
## select a numbered variant. No saved/remote identifier becomes a path.
func art_path(card_name: String, set_code: String, full_card := false, number := "") -> String:
	var id := pack_of_set(set_code)
	if id == "":
		id = ID
	if not is_enabled(id) or set_code == "":
		return ""
	var report: Dictionary = _available[id]
	if not bool(report.get("has_art", false)) \
			or not CardRegistry.card_in_set(card_name, set_code):
		return ""
	var suffix := "_card.jpg" if full_card else ".jpg"
	var prefix := FallenEmpiresPack.PREFIX if id == FallenEmpiresPack.ID else PREFIX
	if id == IceAgePack.ID:
		prefix = IceAgePack.PREFIX
	if id == HomelandsPack.ID:
		prefix = HomelandsPack.PREFIX
	if id == AlliancesPack.ID:
		prefix = AlliancesPack.PREFIX
	if id == PortalPack.ID:
		prefix = PortalPack.PREFIX
	if id == FifthEditionPack.ID:
		prefix = FifthEditionPack.PREFIX
	if id == MirageBlockPack.ID:
		prefix = MirageBlockPack.PREFIX
	if id == TempestBlockPack.ID:
		prefix = TempestBlockPack.PREFIX
	if id == UrzaBlockPack.ID:
		prefix = UrzaBlockPack.PREFIX
	var stem := _snake(card_name)
	if _numbered_set(set_code) and number != "":
		var first := ""
		var found := false
		for row in report.cards:
			if row.name != card_name or row.set != set_code: continue
			if first == "": first = row.collector_number
			if row.collector_number == number: found = true
		if not found: return ""
		if number != first: stem += "__" + number
	var path := "res://%sart/%s/%s%s" % [prefix, set_code, stem, suffix]
	return path if FileAccess.file_exists(path) else ""


func art_texture(card_name: String, set_code: String, full_card := false, number := "") -> Texture2D:
	# A community card's art comes from its own zip ([CommunityCards]).
	if set_code == CommunityCard.SET_CODE:
		return CommunityCards.art_texture(card_name)
	var path := art_path(card_name, set_code, full_card, number)
	if path == "":
		return null
	if _art_cache.has(path):
		# Asked for again: the youngest now, as in GameSkin.card_art.
		var hit: Texture2D = _art_cache[path]
		_art_cache.erase(path)
		_art_cache[path] = hit
		return hit
	var image := decode_art(path, full_card)
	if image == null:
		return null
	return keep_art(path, image)


## The pack picture at [param path] (from [method art_path]) decoded, with
## mipmaps unless it is a [param full_card] scan; null when it does not
## decode. It touches nothing shared, so a worker thread may call it
## ([CardArtWarmer]) and hand the image to [method keep_art].
static func decode_art(path: String, full_card := false) -> Image:
	var bytes := FileAccess.get_file_as_bytes(path)
	var image := Image.new()
	if bytes.is_empty() or image.load_jpg_from_buffer(bytes) != OK:
		return null
	if not full_card:
		image.generate_mipmaps()
	return image


## The picture at [param path] kept from [param image] (decoded by
## [method decode_art]) and returned; a picture already kept wins. Main
## thread only: it makes the texture and bounds the cache.
func keep_art(path: String, image: Image) -> Texture2D:
	if _art_cache.has(path):
		return _art_cache[path]
	var texture := ImageTexture.create_from_image(image)
	_art_cache[path] = texture
	# THE SAME BOUND AS THE SKIN'S CARD ART (robustness campaign of
	# 2026-10-12): this cache kept every picture it ever decoded — crops
	# with their mipmaps and full-card scans alike — until a rescan, and a
	# long Deck Builder browse with packs on took a gigabyte (texture
	# memory 29 -> 530 MB over 60 page cycles). Least recently used goes
	# first, past [constant GameSkin.ART_CACHE_CAP] pictures; one still on
	# a card stays alive on that card.
	while _art_cache.size() > GameSkin.ART_CACHE_CAP:
		for oldest in _art_cache:
			_art_cache.erase(oldest)
			break
	return texture


## True when the picture at [param path] is kept already.
func art_kept(path: String) -> bool:
	return _art_cache.has(path)


func set_current_deck_names(names: Array[String]) -> void:
	_current_deck_names.clear()
	for name in names:
		if not _current_deck_names.has(name):
			_current_deck_names.append(name)


func current_deck_conflicts(id: String) -> Array[String]:
	var found: Array[String] = []
	for name in _names_of(id):
		if _current_deck_names.has(name):
			if _shared_source(name) != "" and not _shared_provider(name, id).is_empty(): continue
			found.append(name)
	return found


## The names pack [param id] brings into play: its new identities and the
## shared reprints it carries.
func _names_of(id: String) -> Array:
	var names: Array = FallenEmpiresPack.names() if id == FallenEmpiresPack.ID else ADDED_NAMES
	if id == IceAgePack.ID:
		names = IceAgePack.new_names()
	if id == HomelandsPack.ID:
		names = HomelandsPack.new_names()
	if id == AlliancesPack.ID:
		names = AlliancesPack.new_names()
	if id == PortalPack.ID:
		names = PortalPack.new_names()
		names.append_array(PortalPack.SHARED.keys())
	if id == FifthEditionPack.ID:
		names = FifthEditionPack.shared().keys()
	if id == MirageBlockPack.ID:
		names = MirageBlockPack.new_names()
		names.append_array(MirageBlockPack.shared().keys())
	if id == TempestBlockPack.ID:
		names = TempestBlockPack.new_names()
		names.append_array(TempestBlockPack.shared().keys())
	if id == UrzaBlockPack.ID:
		names = UrzaBlockPack.new_names()
		names.append_array(UrzaBlockPack.shared().keys())
	return names


## THE DECLARED PACKS A DECK STILL NEEDS, for the gates and for the save
## (bug pass 2026-10-03). A shared reprint — Pyroclasm is Ice Age's, and
## Portal carries it too — is written into a deck as `# requires-pack:`
## naming whichever provider was on at the save ([method
## packs_required_by]), and the declaration was carried for ever: the
## gates read DECLARED ids, so the deck was refused once that provider
## went off although another enabled pack provides the card ([method
## _shared_provider]'s own rule), and every re-save under another provider
## declared one pack more. A declared EXPANSION id is dropped when the
## deck ([param names], both piles) holds cards it provides and every one
## of them is a shared reprint another enabled pack provides too — the
## implied requirement ([method packs_required_by]) then names the pack in
## play. Pack 1's ids (its printings) and a declaration no card in the
## deck explains are kept as written — by the gates; a save drops the
## latter ([method requirements_to_save], campaign 2026-10).
func effective_requirements(declared: Array[String], names: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for id in declared:
		if id == ID or not _provided_elsewhere(id, names):
			out.append(id)
	return out


## Does the deck hold cards [param id] provides, every one of them a shared
## reprint that another enabled pack provides as well?
func _provided_elsewhere(id: String, names: Array[String]) -> bool:
	if not known_ids().has(id):
		return false
	var provides := _names_of(id)
	var any := false
	for name in names:
		if not provides.has(name):
			continue
		if _shared_source(name) == "" or _shared_provider(name, id).is_empty():
			return false
		any = true
	return any


# --- Campaign 2026-10 fix-persist (w7-6): what a SAVE declares ---
## THE PACKS A SAVED DECK DECLARES, of those its file already declared
## (whole-game campaign 2026-10, w7-6). [method effective_requirements]
## keeps a declaration no card in the deck explains, because the gates
## honour a file's `# requires-pack:` line as written (2026-09-17) — and
## the Deck Builder's save carried it the same way, so a deck whose last
## Mirage card was taken out went on saying `# requires-pack: pack-8`, and
## the battle setup screen then refused that all-core deck with Pack 8
## off. A save is the one place the line is AUTHORED, so it is judged
## there: a declared id this build knows stays only while a card in the
## deck ([param names], both piles) is one the pack provides (Pack 1's
## four cards included), on top of [method effective_requirements]'
## shared-reprint rule. An id this build does not know is kept as written —
## a deck from a newer build names a pack whose cards are proxies here, and
## "needs Pack N" is the better refusal.
func requirements_to_save(declared: Array[String], names: Array[String]) -> Array[String]:
	var out: Array[String] = []
	var known := known_ids()
	for id in effective_requirements(declared, names):
		if not known.has(id) or _provides_any(id, names):
			out.append(id)
	return out


## Does the deck hold at least one card pack [param id] provides?
func _provides_any(id: String, names: Array[String]) -> bool:
	var provides := _names_of(id)
	for name in names:
		if provides.has(name):
			return true
	return false
# --- end campaign fix-persist (w7-6) ---


func disable_warning(id: String) -> String:
	var names := current_deck_conflicts(id)
	if names.is_empty():
		return ""
	return ("The current deck requires %s because it contains %s. " \
		+ "Disabling the pack will keep the names in the deck, but they cannot " \
		+ "be played until %s is enabled again.") % [label_for(id), ", ".join(names), label_for(id)]


func packs_required_by(names: Array[String]) -> Array[String]:
	var ids: Array[String] = []
	var second := FallenEmpiresPack.names()
	var third := IceAgePack.new_names()
	var fourth := HomelandsPack.new_names()
	var fifth := AlliancesPack.new_names()
	var sixth := PortalPack.new_names()
	var eighth := MirageBlockPack.new_names()
	var ninth := TempestBlockPack.new_names()
	var tenth := UrzaBlockPack.new_names()
	for name in names:
		if _shared_source(name) != "":
			var provider := _shared_provider(name)
			if not ids.has(provider): ids.append(provider)
			continue
		if sixth.has(name) and not ids.has(PortalPack.ID): ids.append(PortalPack.ID)
		if eighth.has(name) and not ids.has(MirageBlockPack.ID): ids.append(MirageBlockPack.ID)
		if ninth.has(name) and not ids.has(TempestBlockPack.ID): ids.append(TempestBlockPack.ID)
		if tenth.has(name) and not ids.has(UrzaBlockPack.ID): ids.append(UrzaBlockPack.ID)
		if ADDED_NAMES.has(name) and not ids.has(ID):
			ids.append(ID)
		if second.has(name) and not ids.has(FallenEmpiresPack.ID):
			ids.append(FallenEmpiresPack.ID)
		if third.has(name) and not ids.has(IceAgePack.ID):
			ids.append(IceAgePack.ID)
		if fourth.has(name) and not ids.has(HomelandsPack.ID):
			ids.append(HomelandsPack.ID)
		if fifth.has(name) and not ids.has(AlliancesPack.ID):
			ids.append(AlliancesPack.ID)
	sort_ids(ids)
	return ids


## THE PACK A SET'S CARDS COME IN, or "" for a set of the base game
## (2026-09-26). The one table of it: `fem` is Fallen Empires' pack,
## `ice` Ice Age's, `hml` Homelands', `all` Alliances', `por`/`p02`
## Portal's, `5ed` Fifth Edition's, `mir`/`vis`/`wth` the Mirage
## block's, `tmp`/`sth`/`exo` the Tempest block's and `usg`/`ulg`/`uds`
## the Urza block's — so a tool that is
## asked for a set can say which pack must be in play for it, rather than
## "unknown set code" (which is what the AutoDeck CLI said about `ice`
## with no pack enabled).
static func pack_of_set(set_code: String) -> String:
	match set_code:
		"fem": return FallenEmpiresPack.ID
		"ice": return IceAgePack.ID
		"hml": return HomelandsPack.ID
		"all": return AlliancesPack.ID
	if PortalPack.SET_COUNTS.has(set_code):
		return PortalPack.ID
	if FifthEditionPack.SET_COUNTS.has(set_code):
		return FifthEditionPack.ID
	if MirageBlockPack.SET_COUNTS.has(set_code):
		return MirageBlockPack.ID
	if TempestBlockPack.SET_COUNTS.has(set_code):
		return TempestBlockPack.ID
	if UrzaBlockPack.SET_COUNTS.has(set_code):
		return UrzaBlockPack.ID
	return ""


## The expansion packs this build knows, in pack-number order: the
## contracts `_configure_registry` loads. Pack 1 is this file's own. (A
## function and not a constant — a list of classes is no constant
## expression to GDScript.)
static func expansions() -> Array:
	return [FallenEmpiresPack, IceAgePack, HomelandsPack, AlliancesPack, PortalPack, FifthEditionPack, MirageBlockPack,
		TempestBlockPack, UrzaBlockPack]


## Every pack id this build knows, Pack 1 first, found or not — the
## ids a `--packs` list may name (DeckLab/simulate.gd).
static func known_ids() -> Array[String]:
	var ids: Array[String] = [ID]
	for contract in expansions():
		ids.append(contract.ID)
	return ids


static func file_name_for(id: String) -> String:
	if id == UrzaBlockPack.ID:
		return UrzaBlockPack.FILE_NAME
	if id == TempestBlockPack.ID:
		return TempestBlockPack.FILE_NAME
	if id == MirageBlockPack.ID:
		return MirageBlockPack.FILE_NAME
	if id == FifthEditionPack.ID:
		return FifthEditionPack.FILE_NAME
	if id == PortalPack.ID:
		return PortalPack.FILE_NAME
	if id == AlliancesPack.ID:
		return AlliancesPack.FILE_NAME
	if id == HomelandsPack.ID:
		return HomelandsPack.FILE_NAME
	if id == IceAgePack.ID:
		return IceAgePack.FILE_NAME
	return FallenEmpiresPack.FILE_NAME if id == FallenEmpiresPack.ID else FILE_NAME


static func label_for(id: String) -> String:
	return "Pack " + id.trim_prefix("pack-")


func missing_requirements(ids: Array[String]) -> Array[String]:
	var missing: Array[String] = []
	for id in ids:
		if not is_enabled(id):
			missing.append(id)
	return missing


func _configure_registry() -> void:
	# The campaign's pack cards read on a worker as the world opens (0.60.15,
	# [method AdventurePacks.warm]) read this pool: stopped and waited for
	# before it is let go, never cleared under the worker.
	_stop_adventure_warm()
	_printing_cache.clear()
	_printing_cache_ready = false
	if not is_enabled(ID):
		CardRegistry.configure_optional_pack(false, {}, [], [], {})
	else:
		var report: Dictionary = _available[ID]
		var catalog: Dictionary = report["catalog"]
		CardRegistry.configure_optional_pack(true, catalog.get("sets", {}),
			CARD_SCRIPTS, report.get("cards", []), catalog.get("counts", {}))
	var sets := {}
	var scripts: Array = []
	var records: Array = []
	var provided := {}
	# Original expansions first: their scripts win over the reprint packs.
	for contract in expansions():
		if is_enabled(contract.ID):
			var report: Dictionary = _available[contract.ID]
			sets.merge(report.catalog.sets)
			for spec in _scripts_of(contract):
				if provided.has(spec.name): continue
				provided[spec.name] = true
				scripts.append(spec)
			records.append_array(report.cards)
	CardRegistry.configure_expansion_packs(sets, scripts, records)
	# The cards players made, after every pack ([CommunityCards]).
	CommunityCards.configure()


## [method AdventurePacks.stop_warm], by path and only once that script is
## loaded (smoothness campaign 2026-12-16, slab-4): named by class here, it
## made every start compile the adventure's model — every Deck Lab process
## too. A script never loaded has started no warm-up to stop.
static func _stop_adventure_warm() -> void:
	if ResourceLoader.has_cached(ADVENTURE_PACKS):
		(load(ADVENTURE_PACKS) as Script).call(&"stop_warm")


const ADVENTURE_PACKS := "res://game/adventure/adventure_packs.gd"


## [param contract]'s dormant scripts ([method UrzaBlockPack.scripts] and
## its siblings), built once: trusted data that does not change while the
## game runs, plain strings, read and never written by the registry. Built
## afresh at every switch they took 20 ms of the press (smoothness campaign
## 2026-12-01, F2).
func _scripts_of(contract: Variant) -> Array:
	var id := String(contract.ID)
	if not _script_lists.has(id):
		_script_lists[id] = contract.scripts()
	return _script_lists[id]


## Sets whose basic lands ship several numbered illustrations.
static func _numbered_set(set_code: String) -> bool:
	return PortalPack.SET_COUNTS.has(set_code) or FifthEditionPack.SET_COUNTS.has(set_code) \
		or MirageBlockPack.SET_COUNTS.has(set_code) or TempestBlockPack.SET_COUNTS.has(set_code) \
		or UrzaBlockPack.SET_COUNTS.has(set_code)


## The expansion whose script a Portal, Fifth Edition, Mirage block,
## Tempest block or Urza block reprint reuses. The tables agree where they
## overlap (Flare is Ice Age's in Fifth Edition's and in the Mirage block's;
## Dark Banishing Ice Age's and Coercion Second Age's in both blocks';
## Pacifism Mirage's in the Tempest and Urza blocks').
static func _shared_source(name: String) -> String:
	if PortalPack.SHARED.has(name):
		return PortalPack.SHARED[name]
	var fifth := String(FifthEditionPack.shared().get(name, ""))
	if fifth != "":
		return fifth
	var mirage := String(MirageBlockPack.shared().get(name, ""))
	if mirage != "":
		return mirage
	var tempest := String(TempestBlockPack.shared().get(name, ""))
	if tempest != "":
		return tempest
	return String(UrzaBlockPack.shared().get(name, ""))


## A reprint needs any one enabled provider, not every pack that carries it.
## The pack whose rules script it uses first ([method _shared_source]) — not
## the set that printed it first: Archangel appeared in Visions before Portal
## reprinted it, and Portal's script is the one it runs, so Portal is asked
## before Pack 8. A Tempest block reprint of a Mirage card (Pacifism)
## has the Mirage block as its original pack, and Pack 9 after it; an Urza
## block reprint asks the Tempest block before Pack 10.
func _shared_provider(name: String, excluding := "") -> String:
	var original := {"fem": FallenEmpiresPack.ID, "ice": IceAgePack.ID,
		"hml": HomelandsPack.ID, "all": AlliancesPack.ID,
		"por": PortalPack.ID, "p02": PortalPack.ID,
		"mir": MirageBlockPack.ID, "vis": MirageBlockPack.ID, "wth": MirageBlockPack.ID,
		"tmp": TempestBlockPack.ID, "sth": TempestBlockPack.ID, "exo": TempestBlockPack.ID}
	var ids: Array[String] = [original[_shared_source(name)]]
	if PortalPack.SHARED.has(name): ids.append(PortalPack.ID)
	if FifthEditionPack.shared().has(name): ids.append(FifthEditionPack.ID)
	if MirageBlockPack.shared().has(name): ids.append(MirageBlockPack.ID)
	if TempestBlockPack.shared().has(name): ids.append(TempestBlockPack.ID)
	if UrzaBlockPack.shared().has(name): ids.append(UrzaBlockPack.ID)
	for id in ids:
		if id != excluding and is_enabled(id): return id
	return ids[0] if excluding.is_empty() else ""
