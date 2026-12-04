class_name MpnFiles
extends RefCounted
## [QoL] Shared View/Cancel and Export MPN file dialogs. Imported records
## are data, never scripts; validate before opening or writing them.

static func choose(owner: Node, selected: Callable) -> void:
	if OS.has_feature("web"):
		_choose_web(owner, selected)
		return
	var picker := FileDialog.new()
	picker.title = "View past-played games"
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.add_filter("*.mpn", "Magic Public Notation")
	picker.ok_button_text = "View"
	picker.cancel_button_text = "Cancel"
	picker.current_dir = ProjectSettings.globalize_path(GamePaths.records_folder())
	owner.add_child(picker)
	picker.canceled.connect(picker.queue_free)
	picker.file_selected.connect(func(path: String) -> void:
		var parsed := MpnArchive.read(path)
		if parsed.error != "": UiChrome.explain_popup(owner, "Cannot view MPN", parsed.error)
		else: selected.call(path)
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
	 window[key] = null; input.type = 'file'; input.accept = '.mpn';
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
			import_bytes(owner, Marshalls.base64_to_raw(data.bytes), selected)
		else: UiChrome.explain_popup(owner, "Cannot view MPN", "Could not read this file.")
		timer.queue_free())
	timer.start()

## A record brought in ([param bytes]): checked as bytes, kept in the
## records folder ([param folder]; "" the game's own) and handed to
## [param selected] by its path there. The same record brought in again
## is not kept twice: the copy already there is opened. The path, or ""
## when refused (said in a popup over [param owner]).
static func import_bytes(owner: Node, bytes: PackedByteArray, selected: Callable, folder := "") -> String:
	var parsed := MpnCodec.parse_bytes(bytes)
	if parsed.error != "":
		UiChrome.explain_popup(owner, "Cannot view MPN", parsed.error)
		return ""
	var into := GamePaths.records_folder() if folder == "" else folder
	var path := kept_copy(into, bytes)
	if path == "":
		DirAccess.make_dir_recursive_absolute(into)
		path = into.path_join("import-" + MpnArchive.new_id() + ".mpn")
		if not write_whole(path, bytes):
			UiChrome.explain_popup(owner, "Cannot view MPN", "Could not store the imported file.")
			return ""
	selected.call(path)
	return path

## The record in [param folder] holding exactly [param bytes], or "".
## Only a file of the same length is read to compare.
static func kept_copy(folder: String, bytes: PackedByteArray) -> String:
	for path in MpnArchive.files(folder):
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null: continue
		var length := file.get_length()
		file.close()
		if length == bytes.size() and FileAccess.get_file_as_bytes(path) == bytes: return path
	return ""
