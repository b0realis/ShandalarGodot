class_name MpnArchive
extends RefCounted
## [QoL] Append-only MPN files, separate from the capped diagnostic log.
## No player metadata is used as a filesystem path. A partial file remains
## readable if the process exits; a result is never invented on shutdown.

signal failed(message: String)
var recorder: MpnRecorder
var path := ""
var error := ""
var record_id := new_id()
var _file: FileAccess
var _serial := 0
var _bytes := 0
## The bytes known to be on disk: whole lines only ([method _write]).
var _written := 0

static func allowed() -> bool:
	# Automated suites/soaks must not fill a player's archive. Tests use
	# start() explicitly with a disposable directory instead.
	return not OS.has_feature("shandalar_test")

static func new_id() -> String:
	return Crypto.new().generate_random_bytes(12).hex_encode()

static func utc_now() -> String:
	return Time.get_datetime_string_from_system(true) + "Z"

## The headers of a recording of [param game]. [param names]: the
## players' own names for `Player.P1`/`Player.P2` — a private hotseat's
## game calls its seats "Alice (below)" ([method DuelConfig.seat_name]),
## which is no player's name; the game's own when not given.
##
## THE OPENING RULES (MPN 0.2), in this producer's own headers (spec §3:
## custom keys `X.ProducerName.Field`): `X.ShandalarGodot.Mulligan` the
## mulligan played ("paris", or "1997" for the adventure's
## [constant MtgGame.MULLIGAN_1997]), `X.ShandalarGodot.StartingLife` each
## seat's life as the game began — written only before turn 1, when the
## life is still that — and `X.ShandalarGodot.Ante` whether the duel is
## played for ante ([member MtgGame.ante_enabled]; staked before this).
static func metadata(game: MtgGame, mode: String, match_id := "", game_number := 1, names: Array = []) -> Dictionary:
	var rules := {}
	for key in RulesOptions.IMPLEMENTED: rules[key] = game.rules.get_fork(key)
	var started := utc_now()
	var seats: Array = []
	for pid in 2:
		var given: Variant = names[pid] if pid < names.size() else ""
		seats.append(given if given is String and not String(given).strip_edges().is_empty() else game.players[pid].player_name)
	var out := {"Notation": MpnCodec.VERSION, "Visibility": "public", "Coverage": MpnCodec.COVERAGE,
		"Started": started, "MatchStarted": started, "Match": new_id() if match_id == "" else match_id, "Game": game_number,
		"Player.P1": seats[0], "Player.P2": seats[1],
		"RulesProfile": RulesOptions.preset_label(game.rules.preset()), "RulesOptions": rules,
		"CardPool": Array(CardRegistry.active_set_order()), "Mode": mode,
		"Recorder": "ShandalarGodot/" + String(ProjectSettings.get_setting("application/config/version", "unknown")),
		"Comments": []}
	out[HEADER_MULLIGAN] = "1997" if game.mulligan_rule == MtgGame.MULLIGAN_1997 else "paris"
	if game.turn_number == 0:
		out[HEADER_LIFE] = [game.players[0].life, game.players[1].life]
	out[HEADER_ANTE] = game.ante_enabled
	return out

## This producer's own headers ([method metadata]).
const HEADER_MULLIGAN := "X.ShandalarGodot.Mulligan"
const HEADER_LIFE := "X.ShandalarGodot.StartingLife"
const HEADER_ANTE := "X.ShandalarGodot.Ante"

func start(game: MtgGame, headers: Dictionary, directory := "") -> bool:
	if recorder != null or _file != null: return false
	var folder := GamePaths.records_folder() if directory == "" else directory
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		_fail("Past Games: cannot create the recordings folder.")
		return false
	path = folder.path_join(utc_now().replace(":", "").replace("-", "") + "-" + new_id() + ".mpn")
	if FileAccess.file_exists(path):
		_fail("Past Games: recording name already exists.")
		return false
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		_fail("Past Games: cannot open a recording file.")
		return false
	_write(MpnCodec.header_text(headers))
	if _file == null: return false
	prune(folder, KEEP_RECORDS, KEEP_BYTES, path)
	recorder = MpnRecorder.new(game)
	recorder.seat_names = [headers.get("Player.P1", ""), headers.get("Player.P2", "")]
	recorder.recorded.connect(_record)
	recorder.observe()
	return error == ""

func _record(kind: String, data: Dictionary) -> void:
	if _file == null: return
	if kind == "result":
		data = data.duplicate(true)
		data["ended"] = utc_now()
	if _serial >= MpnCodec.MAX_RECORDS:
		_fail("Past Games: recording stopped at the prototype event limit; the saved prefix remains available.")
		return
	_serial += 1
	_write(MpnCodec.record_text(_serial, kind, data))
	if kind == "result" and _file != null:
		_file.close()
		_file = null

## EVERY LINE IS CHECKED ON DISK (the bug campaign c12, h6-3). On a full
## disk the buffered store and its flush both reported no error, so the
## records after it were dropped while the recording carried on as if
## whole. After each flush the file's size on disk must be what was
## written; when it is not, the file is cut back to the last whole line
## (or removed, when not even the headers landed), so the prefix stays a
## readable record, and [signal failed] says so. The size is the OPEN
## file's (MPN 0.2 bug pass): asking it by path opened and closed the file
## once per event — slow on Windows under a virus scanner, and on the
## Quest — where the handle's own length costs no open.
func _write(text: String) -> void:
	var size := text.to_utf8_buffer().size()
	_bytes += size
	if _bytes > MpnCodec.MAX_BYTES:
		_fail("Past Games: recording stopped at 32 MiB; the saved prefix remains available.")
		return
	if not _file.store_string(text) or _file.get_error() != OK:
		_cut_back("Past Games: the recording could not be written.")
		return
	_file.flush()
	if _file.get_error() != OK or _on_disk() != _written + size:
		_cut_back("Past Games: the recording could not be written to disk.")
		return
	_written += size


## The recording's size on disk, from the open file; -1 when the file is
## gone from its folder (an open file can still be written after that, and
## nobody would ever read it).
func _on_disk() -> int:
	return _file.get_length() if FileAccess.file_exists(path) else -1


## A write that did not land: close the file (its buffer is not trusted),
## put it back to the [member _written] bytes that did, and fail.
func _cut_back(message: String) -> void:
	if _file != null:
		_file.close()
		_file = null
	if _written == 0:
		DirAccess.remove_absolute(path)
	else:
		var cut := FileAccess.open(path, FileAccess.READ_WRITE)
		if cut != null:
			cut.resize(_written)
			cut.close()
		message = message.trim_suffix(".") + "; the saved prefix remains available."
	_fail(message)

func _fail(message: String) -> void:
	error = message
	if recorder != null: recorder.finished = true
	if _file != null:
		_file.close()
		_file = null
	failed.emit(message)

func close() -> void:
	if recorder != null:
		recorder.detach()
		recorder = null
	if _file != null:
		_record("close", {"reason": "recording-stopped"})
		if _file != null: _file.close()
		_file = null

static func read(path_value: String) -> Dictionary:
	var file := FileAccess.open(path_value, FileAccess.READ)
	if file == null: return {"error": "Cannot open this recording."}
	if file.get_length() > MpnCodec.MAX_BYTES:
		file.close()
		return {"error": "Record exceeds the 32 MiB prototype limit."}
	var bytes := file.get_buffer(file.get_length())
	file.close()
	return MpnCodec.parse_bytes(bytes)

## THE GAME'S OWN RECORDINGS FIRST, NEWEST FIRST (bug campaign 2026-12-02):
## the names of [method is_recorded_name] by their time, then every other
## `.mpn` in the folder. Sorted all together by name, an imported file
## (`import-…`) or one the player named sorted above the dated ones, and
## `View past-played games` opened it instead of the duel just played
## ([method PastGamesScreen.open_newest] opens the top row).
static func files(directory := "") -> Array[String]:
	var out: Array[String] = []
	var folder := GamePaths.records_folder() if directory == "" else directory
	var dir := DirAccess.open(folder)
	if dir == null: return out
	var others: Array[String] = []
	for name in dir.get_files():
		if name.get_extension().to_lower() != "mpn": continue
		if is_recorded_name(name): out.append(folder.path_join(name))
		else: others.append(folder.path_join(name))
	out.sort()
	out.reverse()
	others.sort()
	others.reverse()
	out.append_array(others)
	return out


## THE MATCH FILES KEPT IN THE FOLDER (campaign 2026-12-17, mmatch): every
## `.zip` of [param directory] (the game's own folder when ""), by name,
## last first — a bundle of a whole match ([MpnMatch]) brought in on the
## web (`import-<id>.zip`, [method MpnFiles.import_bytes]) or put there by
## the player. Listed by name only: [method MpnMatch.read_bundle] reads one
## as the untrusted file it is when it is opened. [method files] never
## lists them, and [method prune] never removes them.
static func bundles(directory := "") -> Array[String]:
	var out: Array[String] = []
	var folder := GamePaths.records_folder() if directory == "" else directory
	var dir := DirAccess.open(folder)
	if dir == null: return out
	for name in dir.get_files():
		if name.get_extension().to_lower() == "zip": out.append(folder.path_join(name))
	out.sort()
	out.reverse()
	return out


## THE FOLDER HAS A BOUND (campaign of 2026-11-26). Every duel that is not
## a test writes a recording of some 40 to 140 KB, and nothing removed
## one: a season of play was thousands of files that only a file manager
## could clear — and on the web, a handheld or a portable game they ride
## along with everything else. So the newest [constant KEEP_RECORDS]
## recordings are kept, and of those no more than [constant KEEP_BYTES]
## together; a new recording lets the oldest go ([method prune]). Past
## Games says the number and offers Delete and Delete all.
const KEEP_RECORDS := 500
const KEEP_BYTES := 64 * 1024 * 1024


## Whether [param name] is a recording this class named itself:
## `YYYYMMDDTHHMMSSZ-<24 hex digits>.mpn` ([method start]). Only such a
## file is ever pruned — never an imported one (`import-…`), nor a file
## the player put in the folder under a name of their own.
static func is_recorded_name(name: String) -> bool:
	if name.length() != 45 or not name.ends_with(".mpn") or name[8] != "T" or name[15] != "Z" or name[16] != "-":
		return false
	return (name.substr(0, 8) + name.substr(9, 6)).is_valid_int() and name.substr(17, 24).is_valid_hex_number()


## Remove the oldest recordings of [param directory] (the game's own
## folder when "") past [param keep_records] files or [param keep_bytes]
## bytes together; how many went. By name, which starts with the time —
## oldest first — and only names of [method is_recorded_name]; never
## [param spare] (the recording being written).
static func prune(directory := "", keep_records := KEEP_RECORDS, keep_bytes := KEEP_BYTES, spare := "") -> int:
	var folder := GamePaths.records_folder() if directory == "" else directory
	var dir := DirAccess.open(folder)
	if dir == null: return 0
	var names: Array[String] = []
	var cut_copies := {}
	for name in dir.get_files():
		if is_recorded_name(name): names.append(name)
		elif name.ends_with(".mpn" + CUT_TAIL): cut_copies[name] = true
	names.sort()
	names.reverse()      # newest first
	var kept := 0
	var bytes := 0
	var removed := 0
	var full := false    # once the bound is met, everything older goes
	for name in names:
		var at := folder.path_join(name)
		# Measured only while the bound is not met: once it is, every older
		# file goes whatever its size (each measure opens the file).
		if not full:
			full = kept >= keep_records
			if not full:
				# A recording's cut copy ([method repair]) counts with it.
				var size := maxi(0, FileAccess.get_size(at))
				if cut_copies.has(name + CUT_TAIL): size += maxi(0, FileAccess.get_size(cut_copy(at)))
				full = bytes + size > keep_bytes
				bytes += size
		if at == spare or not full:
			kept += 1
		elif not dir.is_link(name) and DirAccess.remove_absolute(at) == OK:
			removed += 1
			if cut_copies.has(name + CUT_TAIL): DirAccess.remove_absolute(cut_copy(at))
	return removed


## Remove the recording at [param path_value] — only an `.mpn` file, or a
## match file `.zip` ([method bundles]), that sits in [param directory]
## itself (the game's own folder when "") — and the cut copy a repair kept
## beside it ([method cut_copy]).
static func delete(path_value: String, directory := "") -> bool:
	var folder := GamePaths.records_folder() if directory == "" else directory
	if path_value.get_extension().to_lower() not in ["mpn", "zip"] or path_value != folder.path_join(path_value.get_file()):
		return false
	if not FileAccess.file_exists(path_value) or DirAccess.remove_absolute(path_value) != OK:
		return false
	if FileAccess.file_exists(cut_copy(path_value)):
		DirAccess.remove_absolute(cut_copy(path_value))
	return true


## A RECORDING CUT OFF, REPAIRED (campaign 2026-12-18, builder-067; the
## owner: "do: … a repair tool for a recording cut off by a crash").
## [method _write] flushes each line whole, but a crash, a kill or a lost
## power in the middle of one leaves it unfinished at the end of the file
## (or a run of NUL bytes): the reader refuses the recording, rightly
## (spec §10: never a silent repair). Past Games says so and offers
## Repair ([method PastGamesScreen.ask_repair]); [method repair] then keeps
## every whole line, drops the cut one and marks the end with a comment
## and `close {"reason":"recording-cut-off"}` — never a result ([method
## MpnValidator.repair], as the game reads its own recordings). The
## repaired record takes the recording's own place and name, so the list,
## its match and the folder's bound ([method prune]) treat it as the
## player's own recording it is; the cut file is kept untouched beside it
## as `<name>.cut` ([method cut_copy]) — never listed, and removed with
## the recording by Delete, Delete all and the bound, its size counted
## with it.
const CUT_TAIL := ".cut"


## Where a repair keeps the cut file of the recording at [param path_value].
static func cut_copy(path_value: String) -> String:
	return path_value + CUT_TAIL


## What [method repair] would do with the recording at [param path_value]:
## [method MpnValidator.repair]'s answer (a cut last line only), `cut`
## true when that is all that is wrong with it.
static func diagnose(path_value: String) -> Dictionary:
	var file := FileAccess.open(path_value, FileAccess.READ)
	if file == null: return {"error": "Cannot open this recording.", "cut": false}
	if file.get_length() > MpnCodec.MAX_BYTES:
		file.close()
		return {"error": "Record exceeds the 32 MiB prototype limit.", "cut": false}
	var bytes := file.get_buffer(file.get_length())
	file.close()
	return MpnValidator.repair(bytes, false, true)


## Repair the recording at [param path_value] — only an `.mpn` of
## [param directory] itself (the game's own folder when ""), cut at its
## last line: the cut file renamed beside it, the repaired record written
## in its place ([method Settings.write_atomically]), the cut file put back
## when that fails. [method diagnose]'s answer, `error` "" when done.
static func repair(path_value: String, directory := "") -> Dictionary:
	var folder := GamePaths.records_folder() if directory == "" else directory
	if path_value.get_extension().to_lower() != "mpn" or path_value != folder.path_join(path_value.get_file()):
		return {"error": "Only a recording in your recordings folder can be repaired here.", "cut": false}
	var fixed := diagnose(path_value)
	if String(fixed.error) != "": return fixed
	var copy := cut_copy(path_value)
	if FileAccess.file_exists(copy):
		fixed.error = "A cut copy of this recording is already kept beside it."
	elif DirAccess.rename_absolute(path_value, copy) != OK:
		fixed.error = "Its file could not be moved aside."
	elif Settings.write_atomically(path_value, fixed.bytes) != OK:
		DirAccess.rename_absolute(copy, path_value)
		fixed.error = "The repaired recording could not be written."
	return fixed


## Remove every recording [method files] lists and every match file
## [method bundles] does (Past Games' Delete all); how many went.
static func delete_all(directory := "") -> int:
	var removed := 0
	for at in files(directory) + bundles(directory):
		if delete(at, directory): removed += 1
	return removed
