class_name PluginInstall
extends RefCounted
## "ADD PLUGIN..." (GitHub issue #32, point 12, the owner's pick A of
## 2026-12-28): a plugin brought into the plugins folder from a file the
## player chose. A phone's plugins folder lies under Android/data, which its
## own file manager will not open, and its download carries no plugins.
##
## The file may be ONE PLUGIN'S ZIP or A BUNDLE — a zip that holds plugins'
## zips, as the release page offers them in one download ([method unpack]).
## Each plugin is copied into [constant INCOMING] first and held to every
## check the registry makes ([method AdventurePlugins.check]) before anything
## in the plugins folder is touched ([method install]); one that is refused
## replaces nothing. Read as plain bytes only, like every plugin: nothing in
## it is loaded or run ([PluginPackage]).

## Where a chosen file is unpacked and judged; emptied before and after.
const INCOMING := "user://plugin_incoming"
## No bundle holds more plugins.
const MOST := 64
const TOO_BIG := "%s is bigger than 32 MiB."
const NOT_READ := "%s could not be read."
const NO_PLUGIN := "%s holds no adventure plugin."
const NOT_WRITTEN := "%s could not be put into the plugins folder."


## [param source] copied whole and, when it is a bundle, taken apart:
## `{"files": the plugins' zips to [method install], "problem": why there are
## none}`. The copy comes first: what a phone's file box hands over is a door
## to the file, not always a path every reader can open.
static func unpack(source: String) -> Dictionary:
	clear()
	var shown := shown_name(source)
	var out: Array[String] = []
	var file := FileAccess.open(source, FileAccess.READ)
	if file == null:
		return {"files": out, "problem": NOT_READ % shown}
	var length := file.get_length()
	if length > PluginPackage.MAX_TOTAL:
		return {"files": out, "problem": TOO_BIG % shown}
	var bytes := file.get_buffer(length)
	file.close()
	var whole := INCOMING.path_join("chosen.zip")
	if bytes.size() != length or not _write(whole, bytes):
		return {"files": out, "problem": NOT_READ % shown}
	var listed := PluginPackage.zip_entries(whole)
	if String(listed["problem"]) != "":
		return {"files": out, "problem": String(listed["problem"]).replace("chosen.zip", shown)}
	var inner: Array[Dictionary] = []
	for entry: Dictionary in listed["entries"]:
		var name := String(entry["name"])
		if _litter(name):
			continue
		var parts := name.split("/")
		if parts.size() == 2 and parts[1] == PluginPackage.MANIFEST:
			out.append(whole)   # a plugin itself, whatever else it holds
			return {"files": out, "problem": ""}
		if name.get_extension().to_lower() == "zip" and PluginPackage.path_problem(name) == "":
			inner.append(entry)
	if inner.is_empty() or inner.size() > MOST or not PluginPackage.engine_agrees(whole, listed["entries"]):
		return {"files": out, "problem": NO_PLUGIN % shown}
	file = FileAccess.open(whole, FileAccess.READ)
	for i in inner.size():
		var got := PluginPackage.entry_bytes(file, listed, inner[i], PluginPackage.MAX_TOTAL)
		# Numbered: two of one name in two folders stay two.
		var path := INCOMING.path_join("%02d" % i).path_join(String(inner[i]["name"]).get_file())
		if bool(got["ok"]) and _write(path, got["bytes"]):
			out.append(path)
	if out.is_empty():
		return {"files": out, "problem": NOT_READ % shown}
	return {"files": out, "problem": ""}


## What the player knows [param source] by. A phone hands over an address
## (`content://…/document/primary%3ADownload%2Fplugins.zip`), whose last part
## is the whole path in code; one that names no zip is "That file".
static func shown_name(source: String) -> String:
	var plain := source.uri_decode() if source.begins_with("content://") else source
	return plain.get_file() if plain.get_extension().to_lower() == "zip" else "That file"


static func _litter(name: String) -> bool:
	for part in name.split("/", false):
		if PluginPackage.ignored(part):
			return true
	return false


## The plugin zip at [param staged] ([method unpack]'s) judged and, when it is
## whole, put into [param folder] in place of the copy of the same plugin
## there: `{"ok", "id", "name", "message"}`, the message why it was refused.
static func install(staged: String, folder: String) -> Dictionary:
	var row := AdventurePlugins.check(staged)
	var name := String(row["name"])
	var problems: Array = row["problems"]
	var id := String(row["id"])
	if id == "" and problems.is_empty():
		problems = [NO_PLUGIN % staged.get_file()]
	if not problems.is_empty():
		return {"ok": false, "id": id, "name": name,
			"message": String(problems[0]).replace("chosen.zip", "The file")}
	var dest := _place(folder, id, String(row["top"]))
	if not _write(dest, FileAccess.get_file_as_bytes(staged)):
		return {"ok": false, "id": id, "name": name, "message": NOT_WRITTEN % name}
	return {"ok": true, "id": id, "name": name, "message": ""}


## Where plugin [param id] goes in [param folder]: over the zip that holds it
## there already, else under its top folder's name, or its id where another
## plugin has that name.
static func _place(folder: String, id: String, top: String) -> String:
	for path in AdventurePlugins.candidates(folder):
		if path.get_extension().to_lower() == "zip" and AdventurePlugins.id_at(path) == id:
			return path
	var plain := RegEx.create_from_string("^[A-Za-z0-9][A-Za-z0-9 _.-]{0,79}$")
	var named := folder.path_join(top + ".zip")
	if plain.search(top) != null and not FileAccess.file_exists(named):
		return named
	return folder.path_join(id + ".zip")


## [param bytes] at [param path], whole or not at all.
static func _write(path: String, bytes: PackedByteArray) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var pending := Settings.pending_path(path)
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	var err := file.get_error()
	file.close()
	if err == OK and FileAccess.get_file_as_bytes(pending) == bytes:
		if DirAccess.rename_absolute(pending, path) == OK:
			return true
	DirAccess.remove_absolute(pending)
	return false


## [constant INCOMING] emptied: only what [method unpack] put there.
static func clear() -> void:
	var dir := DirAccess.open(INCOMING)
	if dir == null:
		return
	for name in dir.get_directories():
		var inside := DirAccess.open(INCOMING.path_join(name))
		if inside != null:
			for file in inside.get_files():
				inside.remove(file)
		dir.remove(name)
	for file in dir.get_files():
		dir.remove(file)
