class_name MpnFiles
extends RefCounted
## [QoL] Shared View/Cancel and Export MPN file dialogs. Imported records
## are data, never scripts; validate before opening or writing them.
## STRICTLY (campaign 2026-12-18, builder-065): a file Open MPN… opens or
## the browser brings in comes from anywhere, so it is held to the
## specification itself ([method MpnValidator.validate_bytes]) before
## anything shows, and refused with its first problems, line and reason
## ([method strict_refusal]) — even one the game's own reader would take.
## The list of the player's own recordings is read as before.
## A WHOLE MATCH (campaign 2026-12-17, mmatch): Open MPN… takes a match
## file too — a `.zip` of a match's records ([MpnMatch]), checked as one
## ([method MpnMatch.read_bundle]) before it is handed on — and
## [method export_match] saves one.
## A LARGE FILE IS CHECKED OFF THE SCREEN'S FRAME (the bug-fix campaign
## 2026-12-18, hrec-5; [method check_later]).

## A file this size or smaller (a match file: what its records unpack to)
## is checked at once, as it always was — the reader and the validator
## take under a tenth of a second on it — and a small file shows no note.
const QUICK_BYTES := 256 * 1024
## What the note over the screen says while a large file is checked.
const CHECKING := "Checking the file…"
## The checks at work ([method check_later]): a test waits on them.
const CHECK_GROUP := &"mpn_file_check"

## Open MPN…: the file chosen, checked ([method examine]), handed to
## [param selected] by its path — with [param with_read], by its path and
## what the check read of it (the record as [method MpnArchive.read] gives
## it, a match file as [method MpnMatch.read_bundle] does), so the screen
## opens that and does not read and parse the file again on its frame (the
## bug-fix campaign 2026-12-18: 2.1 s for a 17.8 MB record).
static func choose(owner: Node, selected: Callable, with_read := false) -> void:
	var hand := _handing(selected, with_read)
	if OS.has_feature("web"):
		_choose_web(owner, hand)
		return
	var picker := FileDialog.new()
	picker.title = "View past-played games"
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.add_filter("*.mpn, *.zip", "Magic Public Notation")
	picker.ok_button_text = "View"
	picker.cancel_button_text = "Cancel"
	picker.current_dir = ProjectSettings.globalize_path(GamePaths.records_folder())
	owner.add_child(picker)
	picker.canceled.connect(picker.queue_free)
	picker.file_selected.connect(func(path: String) -> void:
		picker.queue_free()
		var answer := func(found: Dictionary) -> void:
			if String(found["refused"]) != "": UiChrome.explain_popup(owner, "Cannot view MPN", String(found["refused"]))
			else: hand.call(path, found["read"])
		var work := func() -> Dictionary:
			return examine(path)
		if check_size(path) <= QUICK_BYTES: answer.call(work.call())
		else: check_later(owner, work, answer))
	picker.popup_centered(Vector2i(700, 480))

## How much a check of the file at [param path] reads: a match file's
## records as they unpack (its own list of files, nothing unpacked; 0 for
## one that list refuses, refused at once), any other file its length.
static func check_size(path: String) -> int:
	if MpnMatch.is_bundle(path):
		var listed := PluginPackage.zip_entries(path)
		if String(listed["problem"]) != "": return 0
		var total := 0
		for entry: Dictionary in listed["entries"]: total += int(entry["size"])
		return total
	var file := FileAccess.open(path, FileAccess.READ)
	return file.get_length() if file != null else 0

## THE CHECK OF A LARGE FILE, OFF THE SCREEN'S FRAME (the bug-fix campaign
## 2026-12-18, hrec-5): Open MPN… read the file and checked it strictly on
## the frame the file was chosen — about 6 s on one frame for a 19 MB
## record, and a crafted one far longer — while the screen stood still.
## [param work] (the reading and the check: what it read, why not) runs
## on a worker thread ([WorkerThreadPool], tracked as [SkinWarmer] asks)
## behind a short note over [param owner], "Checking the file…" with
## Cancel; [param then] gets its answer on the main thread once it is in.
## Cancel, or the screen going away, drops the answer ([param dropped] is
## called instead, to clear what the caller made). The work starts a
## frame after the note, so the note is drawn first even where the pool
## has no thread and runs the work in place (the web's single-threaded
## build). Why a thread and not a bounded piece a frame: the reader
## ([method MpnCodec.parse_bytes]) reads a file whole, so only a thread
## frees the frame from both. Returns the note (null for an [param owner]
## out of the tree: the check is made at once there).
static func check_later(owner: Node, work: Callable, then: Callable, dropped := Callable()) -> Control:
	if not owner.is_inside_tree():
		then.call(work.call())
		return null
	var note := UiChrome.action_popup(owner, "Open MPN", CHECKING,
		[{"label": "Cancel", "name": "Cancel", "cancel": true}])
	var check := Check.new()
	check.name = "MpnCheck"
	check.work = work
	check.then = then
	check.dropped = dropped
	check.note = weakref(note)
	check.host = weakref(owner)
	check.add_to_group(CHECK_GROUP)
	# It ends whatever pauses the tree meanwhile.
	check.process_mode = Node.PROCESS_MODE_ALWAYS
	owner.get_tree().root.add_child(check, true)
	return note

## One check at work: a node under the tree's root, so it outlives the
## screen that asked (whose answer it then drops) and the game's close
## waits for it ([method SkinWarmer.release]).
class Check extends Node:
	var work := Callable()
	var then := Callable()
	var dropped := Callable()
	var note: WeakRef = null
	var host: WeakRef = null
	var job: Job = null
	var task := -1
	var _born := -1

	func _ready() -> void:
		_born = Engine.get_process_frames()

	func _process(_delta: float) -> void:
		if job == null:
			# A frame after the note: it is drawn before the work begins.
			if Engine.get_process_frames() <= _born: return
			job = Job.new(work)
			task = SkinWarmer.track(job, WorkerThreadPool.add_task(job.run, false, "MPN check"))
			return
		if not WorkerThreadPool.is_task_completed(task): return
		set_process(false)
		SkinWarmer.release(job, task)
		task = -1
		var veil: Control = note.get_ref() if note != null else null
		var waited := veil != null and not veil.is_queued_for_deletion()
		if veil != null: veil.queue_free()
		var asker: Node = host.get_ref() if host != null else null
		queue_free()
		if waited and asker != null and asker.is_inside_tree():
			if then.is_valid(): then.call(job.answer)
		elif dropped.is_valid(): dropped.call()

	func _exit_tree() -> void:
		# The game closing with the check at work: it is waited for.
		if task != -1:
			SkinWarmer.release(job, task)
			task = -1

## The work itself, on the worker: [method SkinWarmer.release]'s `lock`,
## `stop` and `started`, and the answer.
class Job extends RefCounted:
	var lock := Mutex.new()
	var stop := false
	var started := false
	var work := Callable()
	var answer: Variant = null

	func _init(what: Callable) -> void:
		work = what

	func run() -> void:
		lock.lock()
		var halt := stop
		started = not halt
		lock.unlock()
		if halt: return
		var said: Variant = work.call()
		lock.lock()
		answer = said
		lock.unlock()

## Why the file at [param path] cannot be viewed, or "": a match file (a
## zip, known by its first bytes, or a file named `.zip`) read as one,
## anything else as a record — by the game's reader, then strictly.
static func refusal(path: String) -> String:
	return String(examine(path)["refused"])

## [method refusal] and what it read: `{refused, read}` — `read` the
## record as [method MpnArchive.read] gives it (from the very bytes that
## were checked: the file is read once), or the match file as [method
## MpnMatch.read_bundle] does. A caller that opens the file opens `read`.
static func examine(path: String) -> Dictionary:
	if MpnMatch.is_bundle(path) or path.get_extension().to_lower() == "zip":
		var bundle := MpnMatch.read_bundle(path)
		return {"refused": bundle_refusal(bundle), "read": bundle}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MpnCodec.MAX_BYTES:
		# The archive's own words for a file it cannot open or that is too large.
		var said := MpnArchive.read(path)
		return {"refused": String(said["error"]), "read": said}
	var bytes := file.get_buffer(file.get_length())
	file.close()
	return examine_bytes(bytes)

## [method examine] of a record's [param bytes]: the game's reader, then
## strictly.
static func examine_bytes(bytes: PackedByteArray) -> Dictionary:
	var read := MpnCodec.parse_bytes(bytes)
	var refused := String(read["error"])
	return {"refused": refused if refused != "" else strict_refusal(bytes), "read": read}

## [param selected] as the file windows hand a file on: by its path and
## what was read of it when [param with_read], else by its path alone.
static func _handing(selected: Callable, with_read: bool) -> Callable:
	if with_read:
		return selected
	return func(path: String, _read: Dictionary) -> Variant:
		return selected.call(path)

## Why a record of [param bytes] (one the game's reader takes) is not one
## the specification allows, or "": "This file does not follow the MPN
## specification." and its first problems, a line each.
static func strict_refusal(bytes: PackedByteArray) -> String:
	var result := MpnValidator.validate_bytes(bytes)
	return "" if result.ok else "This file does not follow the MPN specification.\n" + MpnValidator.describe(result)

## A match file as [method MpnMatch.read_bundle] read it ([param read]),
## each game checked strictly as a file of its own and named: why it
## cannot be viewed, or "".
static func bundle_refusal(read: Dictionary) -> String:
	if String(read["error"]) != "":
		return String(read["error"])
	for game: Dictionary in read["games"]:
		var refused := strict_refusal(game["bytes"])
		if refused != "":
			return "%s: %s" % [game["name"], refused]
	return ""

## EXPORT MATCH (campaign 2026-12-17, mmatch): the recordings [param paths]
## of one match ([method MpnMatch.group]'s `paths`) saved as ONE `.zip`
## ([method MpnMatch.bundle]) — a download on the web. What cannot be
## packed is said, and no dialog opens.
static func export_match(owner: Node, paths: Array[String]) -> void:
	var made := MpnMatch.bundle(paths)
	if String(made["error"]) != "":
		UiChrome.explain_popup(owner, "Cannot export the match", String(made["error"]))
		return
	var bytes: PackedByteArray = made["bytes"]
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(bytes, String(made["name"]), "application/zip")
		return
	var picker := FileDialog.new()
	picker.title = "Export match — public game records"
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	picker.add_filter("*.zip", "Match file")
	picker.current_file = String(made["name"])
	owner.add_child(picker)
	picker.canceled.connect(picker.queue_free)
	picker.file_selected.connect(func(path: String) -> void:
		# As Export MPN: the exact path confirmed, never another name.
		if path.get_extension().to_lower() != "zip":
			UiChrome.explain_popup(owner, "Export match", "Please use a filename ending in .zip.")
		else:
			var ok := write_whole(path, bytes)
			UiChrome.explain_popup(owner, "Export match", "Match saved." if ok else "Could not save the match.")
		picker.queue_free())
	picker.popup_centered(Vector2i(700, 480))

## THE MOVE LIST SAVED as text ([MpnMoveList]): a .txt beside the records,
## or a download on the web.
static func export_text(owner: Node, text: String, filename := "game.txt") -> void:
	var bytes := text.to_utf8_buffer()
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(bytes, filename.get_file(), "text/plain")
		return
	var picker := FileDialog.new()
	picker.title = "Save the move list"
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	picker.add_filter("*.txt", "Text")
	picker.current_dir = ProjectSettings.globalize_path(GamePaths.records_folder())
	picker.current_file = filename.get_file()
	owner.add_child(picker)
	picker.canceled.connect(picker.queue_free)
	picker.file_selected.connect(func(path: String) -> void:
		var ok := write_whole(path, bytes)
		UiChrome.explain_popup(owner, "Save the move list", "Move list saved." if ok else "Could not save the move list.")
		picker.queue_free())
	picker.popup_centered(Vector2i(700, 480))


static func export_bytes(owner: Node, bytes: PackedByteArray, filename := "game.mpn") -> void:
	var parsed := MpnCodec.parse_bytes(bytes)
	if parsed.error != "":
		UiChrome.explain_popup(owner, "Cannot export MPN", parsed.error)
		return
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(bytes, filename.get_file(), "text/plain")
		return
	var picker := FileDialog.new()
	picker.title = "Export MPN — public game record"
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	picker.add_filter("*.mpn", "Magic Public Notation")
	picker.current_file = filename.get_file()
	owner.add_child(picker)
	picker.canceled.connect(picker.queue_free)
	picker.file_selected.connect(func(path: String) -> void:
		# FileDialog confirms replacement of the exact selected path. Do not
		# append an extension afterwards and overwrite a different file.
		if path.get_extension().to_lower() != "mpn":
			UiChrome.explain_popup(owner, "Export MPN", "Please use a filename ending in .mpn.")
		else:
			var ok := write_whole(path, bytes)
			UiChrome.explain_popup(owner, "Export MPN", "Public game record saved." if ok else "Could not save the recording.")
		picker.queue_free())
	picker.popup_centered(Vector2i(700, 480))

## WHOLE OR NOT AT ALL (the bug campaign c12, h5-7 / h6-3): Export MPN,
## Save text… and a record brought in on the web wrote straight over the
## chosen file, and a full disk after the player confirmed Replace left the
## earlier file cut short — while the buffered write and its flush still
## reported no error, so the popup said "saved". [method
## Settings.write_atomically] writes beside the file, checks the length
## that reached the disk and only then renames it into place; a file the
## player made read-only is refused, a link stays a link. False = nothing
## changed on disk, and the caller says so.
static func write_whole(path: String, bytes: PackedByteArray) -> bool:
	return Settings.write_atomically(path, bytes) == OK

## THE WEB'S IMPORT READS BYTES (MPN bug pass 2026-12-04): the browser
## read the file as text, which puts U+FFFD for every damaged byte, and the
## text was parsed and stored — a damaged record opened and kept altered,
## where [method MpnCodec.parse_bytes] refuses it. The file comes over as
## base64 now and is checked as bytes ([method import_bytes]).
static func _choose_web(owner: Node, selected: Callable) -> void:
	# No server/upload: the browser reads the chosen file locally. Polling
	# is owned by the screen, so closing it cancels the import as well.
	var key := "sg_mpn_" + MpnArchive.new_id()
	JavaScriptBridge.eval("""
	(() => {
	 const key = '%s', input = document.createElement('input');
	 window[key] = null; input.type = 'file'; input.accept = '.mpn,.zip';
	 input.oncancel = () => { window[key] = {error:'cancel'}; };
	 input.onchange = async () => {
	  const f = input.files[0];
	  if (!f) { window[key] = {error:'cancel'}; return; }
	  if (f.size > %d) { window[key] = {error:'File exceeds 32 MiB.'}; return; }
	  try {
	   const bytes = new Uint8Array(await f.arrayBuffer());
	   let text = '';
	   for (let i = 0; i < bytes.length; i += 32768)
	    text += String.fromCharCode.apply(null, bytes.subarray(i, i + 32768));
	   window[key] = {bytes:btoa(text)};
	  }
	  catch (_) { window[key] = {error:'Could not read this file.'}; }
	 };
	 input.click();
	})();
	""" % [key, MpnCodec.MAX_BYTES], true)
	var timer := Timer.new()
	timer.wait_time = 0.2
	owner.add_child(timer)
	timer.tree_exiting.connect(func() -> void: JavaScriptBridge.eval("delete window['%s']" % key, true))
	timer.timeout.connect(func() -> void:
		var answer: Variant = JavaScriptBridge.eval("window['%s'] ? JSON.stringify(window['%s']) : ''" % [key, key], true)
		if not answer is String or answer.is_empty(): return
		timer.stop()
		var data: Variant = JSON.parse_string(answer)
		if data is Dictionary and data.get("error") is String:
			if data.error != "cancel": UiChrome.explain_popup(owner, "Cannot view MPN", data.error)
		elif data is Dictionary and data.get("bytes") is String:
			_import_later(owner, Marshalls.base64_to_raw(data.bytes), selected, "")
		else: UiChrome.explain_popup(owner, "Cannot view MPN", "Could not read this file.")
		timer.queue_free())
	timer.start()

## A record brought in ([param bytes]): checked as bytes, kept in the
## records folder ([param folder]; "" the game's own) and handed to
## [param selected] by its path there. The same record brought in again
## is not kept twice: the copy already there is opened. The path, or ""
## when refused (said in a popup over [param owner]). A match file (a zip,
## by its first bytes) is kept as `import-<id>.zip` ([method
## _import_bundle]).
## [param with_read]: as [method choose] hands a file on.
static func import_bytes(owner: Node, bytes: PackedByteArray, selected: Callable, folder := "", with_read := false) -> String:
	var hand := _handing(selected, with_read)
	if MpnMatch.is_zip_bytes(bytes):
		return _import_bundle(owner, bytes, hand, folder)
	var found := examine_bytes(bytes)
	if String(found["refused"]) != "":
		UiChrome.explain_popup(owner, "Cannot view MPN", String(found["refused"]))
		return ""
	return _keep_record(owner, bytes, hand, folder, found["read"])

## [method import_bytes] for the browser's Open MPN… (the bug-fix campaign
## 2026-12-18, hrec-5): a large record or match file is checked by
## [method check_later] — the note first, then the check — and kept and
## handed on once it passes; a small one at once, as before.
static func import_later(owner: Node, bytes: PackedByteArray, selected: Callable, folder := "", with_read := false) -> void:
	_import_later(owner, bytes, _handing(selected, with_read), folder)

static func _import_later(owner: Node, bytes: PackedByteArray, hand: Callable, folder: String) -> void:
	if MpnMatch.is_zip_bytes(bytes):
		_import_bundle(owner, bytes, hand, folder, true)
	elif bytes.size() <= QUICK_BYTES:
		import_bytes(owner, bytes, hand, folder, true)
	else:
		var work := func() -> Dictionary:
			return examine_bytes(bytes)
		var answer := func(found: Dictionary) -> void:
			if String(found["refused"]) != "": UiChrome.explain_popup(owner, "Cannot view MPN", String(found["refused"]))
			else: _keep_record(owner, bytes, hand, folder, found["read"])
		check_later(owner, work, answer)

## Why a record of [param bytes] cannot be viewed, or "": the game's
## reader, then strictly.
static func bytes_refusal(bytes: PackedByteArray) -> String:
	return String(examine_bytes(bytes)["refused"])

## A record that passed, kept in [param folder] (once) and handed on with
## what was read of it ([param hand] takes the path and [param read]).
static func _keep_record(owner: Node, bytes: PackedByteArray, hand: Callable, folder: String, read: Dictionary) -> String:
	var into := GamePaths.records_folder() if folder == "" else folder
	var path := kept_copy(into, bytes)
	if path == "":
		DirAccess.make_dir_recursive_absolute(into)
		path = into.path_join("import-" + MpnArchive.new_id() + ".mpn")
		if not write_whole(path, bytes):
			UiChrome.explain_popup(owner, "Cannot view MPN", "Could not store the imported file.")
			return ""
	hand.call(path, read)
	return path

## A match file brought in: written beside its place first, read there as
## the untrusted zip it is ([method MpnMatch.read_bundle]), and only then
## renamed into place; refused, nothing of it stays. [param later]: a
## large one is read by [method check_later] (returns "" then; the path
## goes to [param hand], with what was read, once it passes).
static func _import_bundle(owner: Node, bytes: PackedByteArray, hand: Callable, folder := "", later := false) -> String:
	var into := GamePaths.records_folder() if folder == "" else folder
	var path := kept_copy(into, bytes)
	if path != "":
		hand.call(path, {})
		return path
	DirAccess.make_dir_recursive_absolute(into)
	path = into.path_join("import-" + MpnArchive.new_id() + ".zip")
	var pending := Settings.pending_path(path)
	if not write_whole(pending, bytes):
		UiChrome.explain_popup(owner, "Cannot view MPN", "Could not store the imported file.")
		return ""
	# Said of "This file", never of the scratch name it was read under.
	var check := func() -> Dictionary:
		var bundle := MpnMatch.read_bundle(pending)
		return {"refused": bundle_refusal(bundle).replace(pending.get_file(), "This file"), "read": bundle}
	if later and check_size(pending) > QUICK_BYTES:
		var answer := func(found: Dictionary) -> void:
			_settle_bundle(owner, pending, path, found, hand)
		var dropped := func() -> void:
			DirAccess.remove_absolute(pending)
		check_later(owner, check, answer, dropped)
		return ""
	return _settle_bundle(owner, pending, path, check.call(), hand)

## A match file brought in and read at [param pending] ([param found]:
## `{refused, read}`): put in its place ([param path]) and handed on, or
## removed and why said. What was read of it is in memory: the move
## changes nothing of it.
static func _settle_bundle(owner: Node, pending: String, path: String, found: Dictionary, hand: Callable) -> String:
	var refused := String(found["refused"])
	if refused == "" and DirAccess.rename_absolute(pending, path) != OK:
		refused = "Could not store the imported file."
	if refused != "":
		DirAccess.remove_absolute(pending)
		UiChrome.explain_popup(owner, "Cannot view MPN", refused)
		return ""
	hand.call(path, found["read"])
	return path

## The record in [param folder] holding exactly [param bytes], or "" —
## a match file among [method MpnArchive.bundles] when [param bytes] are
## a zip. Only a file of the same length is read to compare.
static func kept_copy(folder: String, bytes: PackedByteArray) -> String:
	for path in (MpnArchive.bundles(folder) if MpnMatch.is_zip_bytes(bytes) else MpnArchive.files(folder)):
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null: continue
		var length := file.get_length()
		file.close()
		if length == bytes.size() and FileAccess.get_file_as_bytes(path) == bytes: return path
	return ""
