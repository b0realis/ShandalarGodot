class_name PlayerProfiles
extends RefCounted
## [QoL] THE PLAYERS OF THIS COMPUTER (the owner, 2026-12-18: "a new player
## input menu just above the set icons at the game's main menu, where
## players can freely enter their names, delete players, add other
## players. So basically, each can have her own profile of the game").
## 1997's shell had one player, its Screen Name page and its record
## (`Uistrings.txt` @SHELLPAGE_SCREENNAME); ours keeps any number.
##
## A PROFILE: `{id, name, emblem, mark, made, purse}` — an id drawn at
## random and never given again (the ids of deleted players are kept in
## `retired`), a name cleaned as a seat's name is ([method
## MtgGame.clean_seat_name]), unique ignoring case and at most [constant
## NAME_MAX] letters, an emblem (one of the five mana colors, [constant
## EMBLEMS]: the emblem's color, which Arcane Ink's starter follows), the
## glyph it wears if any (`mark`, one of [EmblemArt]'s hundred; absent, the
## plain mana symbol), the day it was made (ISO, UTC) and `purse`, a whole
## number kept for later and shown nowhere. The ACTIVE player is one id, or
## none: the guest.
##
## THE GLYPHS AND THE OLDER BUILDS (campaign 2026-12-21, femb): `emblem`
## stays the color and the glyph is a key of its own, so a build before the
## glyphs reads every player whole (it shows the mana symbol of the same
## color; at its next write it drops the mark — probed on it, femb phase 1).
## A mark this build does not know, and any key it does not know on a
## player or on the file, are written back as they were read ([constant
## EXTRA_MOST] of each); the format stays version 1, which every build so
## far reads (a newer version is a damaged file to all of them).
##
## A SEAT IS LINKED BY ITS NAME ([method by_name]): a seat whose name is a
## player's name plays for that player and its duels count for them
## ([DuelRecordBook]); any other name is a guest's, counted nowhere. Picking
## a player beside a name field writes the name; typing another unlinks.
##
## THE FILE, `user://profiles.json` ([member file]): written whole beside
## the old and only then put in its place ([method Settings.write_atomically]),
## the file as it was kept first as `.bak`; read field by field, a profile
## kept only with an id and a name. A file that does not read is read from
## its `.bak`, and set aside as `.bad` (`.bad2` …) at the next write —
## never written over, never lost silently ([method save_doc]).
##
## READ AS UNTRUSTED (the bug campaign of 2026-12-22, bink-1, bink-3,
## bink-5): a `format` that is not text is a file that does not read (its
## `String()` was a script error that broke every read); a file that is
## there and cannot be opened — held by another program, no leave to read
## it — is a file that did not read too, never "no file" to be written over
## ([method held]), and is read again once it opens ([method _doc]); a row
## whose id an earlier row has is left out (the first keeps the record and
## the ink); a row named as a seat stays a player and links no seat
## ([method by_name]).

const FILE := "user://profiles.json"
## Where the players are kept: the tests point it elsewhere.
static var file := FILE
const FORMAT := "shandalar-players"
const FORMAT_VERSION := 1
const BACKUP_TAIL := ".bak"
const ABOUT := "The players of this computer: each one's id (never given again; deleted ones are kept in retired), name, emblem (its color: W, U, B, R or G), mark (the glyph the emblem wears; none: the mana symbol), and the day it was made. active: the id of the player playing now, or empty for a guest. Each player's duels are counted in duel_record.json."
## The most players kept, and the longest name.
const MOST := 40
const NAME_MAX := 24
## THE SEATS' OWN NAMES, which no player may take (the bug-fix campaign of
## 2026-12-18, hprof-4): a seat named so is a guest's, never counted —
## Magic Battle's and the Gauntlet's "Player 1" and "Player 2", the
## computer's (Magic Battle's `AI_NAMES` and the names it once wrote), the
## LAN table's "Guest", "Guest 7" and "Guest host", "You" and "Opponent".
## Compared ignoring case ([method is_seat_name]).
const SEAT_NAMES := ["Player 1", "Player 2", "Guest", "Guest host", "You", "Opponent", "HAL 9000", "HAL 9001",
	"AI Apprentice", "AI Magician", "AI Sorcerer", "AI Wizard"]
## The most a file read here may hold ([method load_doc]).
const READ_MOST := 8 * 1024 * 1024
## The five emblems, a mana color each, in the color wheel's order.
const EMBLEMS := ["W", "U", "B", "R", "G"]
const EMBLEM_WORDS := {"W": "white", "U": "blue", "B": "black", "R": "red", "G": "green"}
## The longest mark (a glyph's name: a to z, 0 to 9 and _, a letter first).
const MARK_MOST := 32
## [method set_emblem]'s mark when the glyph stays as it is.
const KEEP_MARK := "-"
## The keys of a player and of the file this build reads; any other is
## kept as it was read, at most [constant EXTRA_MOST] of each.
const ROW_KEYS := ["id", "name", "emblem", "mark", "made", "purse"]
const FILE_KEYS := ["format", "version", "about", "active", "profiles", "retired"]
const EXTRA_MOST := 32

## The file as last read or written: [method _doc]. The game's own thread
## only; dropped whenever [member file] changes, and when the file itself
## did ([member _kept_stamp]: its time and size, and its `.bak`'s).
static var _kept := {}
static var _kept_path := ""
static var _kept_stamp := ""
## The player playing now in THIS copy of the game, once the file was read
## or written here; null before ([method _doc]).
static var _here: Variant = null


# ------------------------------------------------------------ the switch --

## THE SWITCH (the owner, 2026-12-20: "Enable player profiles on/off …
## Off stays as was previously normal game"): Options' top row, `Player
## profiles`, stored as [constant SETTING] — Off unless switched on (the
## owner, 2026-12-20: "only make off the default!"; absent = Off, so a new
## installation is the game as it was). Off, the game is as it was before
## the players: no Player button on the title, none beside the names in
## Magic Battle, the Gauntlet under the name typed, nothing counted
## ([DuelRecordBook]), no ink, no player filter in Past Games. The files
## stay as they are; On again brings it all back. The rest of the game
## asks here.
const SETTING := "player_profiles"


static func enabled() -> bool:
	return bool(Settings.get_value(SETTING, false))


# --------------------------------------------------------------- reading --

## Every player, in the order they were made.
static func all() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row in _doc()["profiles"]: out.append((row as Dictionary).duplicate())
	return out


static func count() -> int:
	return (_doc()["profiles"] as Array).size()


## The player with [param id], or {}.
static func by_id(id: String) -> Dictionary:
	if id == "": return {}
	for row in _doc()["profiles"]:
		if String(row["id"]) == id: return (row as Dictionary).duplicate()
	return {}


## The player whose name is exactly [param name] — the link of a seat — or
## {}. A seat's own name ([method is_seat_name]) links nobody, whatever a
## file changed by hand says: it is a guest's (bink-5).
static func by_name(name: String) -> Dictionary:
	var wanted := clean(name)
	if wanted == "" or is_seat_name(wanted): return {}
	for row in _doc()["profiles"]:
		if String(row["name"]) == wanted: return (row as Dictionary).duplicate()
	return {}


## The player playing now, or {} for the guest.
static func active() -> Dictionary:
	return by_id(active_id())


static func active_id() -> String:
	var id := String(_doc()["active"])
	return id if not by_id(id).is_empty() else ""


## The name the first seat plays under where no field asks for one (the
## Gauntlet): the player playing now, else [param guest] — unless that is a
## player's name, when the guest is "Player 1" (a guest is never counted).
static func seat_name(guest: String) -> String:
	var player := active()
	if not player.is_empty(): return String(player["name"])
	return "Player 1" if not by_name(guest).is_empty() else guest


## Whether the file was found damaged (and is read from its `.bak`, or
## empty): the Players window says so.
static func damaged() -> bool:
	return bool(_doc()["damaged"])


## [param text] as a player's name: no control letters, no spaces around
## it, at most [constant NAME_MAX] letters.
static func clean(text: String) -> String:
	return MtgGame.clean_seat_name(text).strip_edges().left(NAME_MAX).strip_edges()


## Why [param text] cannot be a player's name, or "" when it can be one —
## [param except] the player being renamed.
static func name_refusal(text: String, except := "") -> String:
	var name := clean(text)
	if name == "": return "Type a name."
	if is_seat_name(name): return "%s is a seat's own name: choose another." % name
	for row in _doc()["profiles"]:
		if String(row["id"]) != except and String(row["name"]).to_lower() == name.to_lower():
			return "%s is already a player." % String(row["name"])
	return ""


## Whether [param name] is one of the seats' own names ([constant
## SEAT_NAMES], and "Guest <n>"), ignoring case.
static func is_seat_name(name: String) -> bool:
	var lower := name.strip_edges().to_lower()
	for seat in SEAT_NAMES:
		if lower == String(seat).to_lower(): return true
	return lower.begins_with("guest ") and lower.substr(6).is_valid_int()


# --------------------------------------------------------------- writing --

## A new player named [param text] wearing [param emblem] (a color) and the
## glyph [param mark] ("" for none): `{profile}` or `{error}` (the
## refusal's words). A mark that is no mark is left out.
static func add(text: String, emblem := "W", mark := "") -> Dictionary:
	var refusal := name_refusal(text)
	if refusal != "": return {"error": refusal}
	var doc := _doc().duplicate(true)
	if (doc["profiles"] as Array).size() >= MOST:
		return {"error": "There are %d players already: delete one first." % MOST}
	var profile := {"id": _new_id(doc), "name": clean(text), "emblem": emblem if emblem in EMBLEMS else "W",
		"made": Time.get_datetime_string_from_system(true) + "Z", "purse": 0}
	if clean_mark(mark) != "": profile["mark"] = clean_mark(mark)
	(doc["profiles"] as Array).append(profile)
	if not _save(doc): return {"error": "The players could not be written."}
	return {"profile": profile.duplicate()}


## Rename the player [param id]; the refusal's words, or "".
static func rename(id: String, text: String) -> String:
	var refusal := name_refusal(text, id)
	if refusal != "": return refusal
	var doc := _doc().duplicate(true)
	for row in doc["profiles"]:
		if String(row["id"]) == id:
			var before := String(row["name"])
			row["name"] = clean(text)
			if not _save(doc): return "The players could not be written."
			_rename_seats(before, String(row["name"]))
			return ""
	return "No such player."


## THE SEATS REMEMBERED UNDER THE OLD NAME (bug campaign 2026-12-22): Magic
## Battle opens with the names it was last played with ([constant
## SetupScreen.REMEMBER_PREFIX]), and a seat is a player's by its name — a
## player renamed sat there as a guest under the old one, their duels
## counted for nobody. The settings' keys by name: the class would compile
## Magic Battle with the title.
const SEAT_KEYS := ["battle_name_0", "battle_name_1"]


static func _rename_seats(before: String, after: String) -> void:
	if before == after: return
	for key in SEAT_KEYS:
		if clean(str(Settings.get_value(key, ""))) == before: Settings.set_value(key, after)


## The player [param id]'s emblem: the color [param emblem] and the glyph
## [param mark] — "" for none (the mana symbol), [constant KEEP_MARK] to
## keep the one they wear. False for a color or a mark that is none.
static func set_emblem(id: String, emblem: String, mark := KEEP_MARK) -> bool:
	if not emblem in EMBLEMS: return false
	if mark != KEEP_MARK and mark != "" and clean_mark(mark) != mark: return false
	var doc := _doc().duplicate(true)
	for row in doc["profiles"]:
		if String(row["id"]) == id:
			row["emblem"] = emblem
			if mark == "": (row as Dictionary).erase("mark")
			elif mark != KEEP_MARK: row["mark"] = mark
			return _save(doc)
	return false


## [param value] as a glyph's name — a String of a to z, 0 to 9 and _, a
## letter first, at most [constant MARK_MOST] — or "". Whether it is one of
## this build's glyphs is [method EmblemArt.has]'s question: a mark of a
## later build is kept.
static func clean_mark(value: Variant) -> String:
	if not value is String: return ""
	var text: String = value
	if text.is_empty() or text.length() > MARK_MOST: return ""
	for i in text.length():
		var c := text.unicode_at(i)
		var letter := c >= 97 and c <= 122
		if not (letter or (i > 0 and (c == 95 or (c >= 48 and c <= 57)))): return ""
	return text


## Make [param id] the player playing now ("" for the guest).
static func set_active(id: String) -> bool:
	if id != "" and by_id(id).is_empty(): return false
	var doc := _doc().duplicate(true)
	doc["active"] = id
	return _save(doc)


## Delete the player [param id] with their counts and their list of games
## ([method DuelRecordBook.forget]); never a recording. Their id is never
## given again.
static func delete(id: String) -> bool:
	var doc := _doc().duplicate(true)
	var kept: Array = []
	for row in doc["profiles"]:
		if String(row["id"]) != id: kept.append(row)
	if kept.size() == (doc["profiles"] as Array).size(): return false
	doc["profiles"] = kept
	(doc["retired"] as Array).append(id)
	if String(doc["active"]) == id: doc["active"] = ""
	if not _save(doc): return false
	DuelRecordBook.forget(id)
	ArcaneInk.forget(id)   # their inks and collection go with them (Arcane Ink, 2026-12-20)
	return true


static func _new_id(doc: Dictionary) -> String:
	var taken := {}
	for row in doc["profiles"]: taken[String(row["id"])] = true
	for id in doc["retired"]: taken[String(id)] = true
	var id := ""
	while id == "" or taken.has(id):
		id = Crypto.new().generate_random_bytes(6).hex_encode()
	return id


# ------------------------------------------------------------- the file --

## THE FILE AS IT IS KEPT, read again when it changed on disk since (bug
## campaign 2026-12-22): with two copies of the game open, one wrote back
## the players it had read at its start, and a player added in the other was
## gone — their name with them, while their record and ink stayed behind.
## Each copy keeps its own player playing now through such a change (the
## other's choice is not this one's); one deleted in the other copy leaves
## a guest here.
static func _doc() -> Dictionary:
	var stamp := stamp_of(file)
	# A file that was there and did not open is asked for again once it
	# opens: the other program let go of it (bink-3).
	if _kept_path != file or _kept.is_empty() or _kept_stamp != stamp:
		if _kept_path != file: _here = null
		_kept = _read_profiles()
		_kept_path = file
		_kept_stamp = stamp
		if _here is String: _kept["active"] = _here if _has_id(_kept, _here) else ""
		_here = String(_kept["active"])
	return _kept


static func _has_id(doc: Dictionary, id: String) -> bool:
	for row in doc["profiles"]:
		if String(row["id"]) == id: return true
	return false


## The time and the size of the file at [param path] and of its `.bak`, as
## one word: another when either was written, went or opens again. [ArcaneInk]
## and [DuelRecordBook] ask their files with it too.
static func stamp_of(path: String) -> String:
	var said := PackedStringArray()
	for each in [path, path + BACKUP_TAIL]:
		var opened := FileAccess.open(each, FileAccess.READ) if FileAccess.file_exists(each) else null
		said.append("-" if opened == null else "%d:%d" % [FileAccess.get_modified_time(each), opened.get_length()])
	return "|".join(said)


## Forget what was read: the next question reads the file again.
static func read_again() -> void:
	_kept = {}
	_here = null


static func _read_profiles() -> Dictionary:
	var read := load_doc(file, FORMAT, FORMAT_VERSION)
	var out := {"active": "", "profiles": [], "retired": [], "damaged": bool(read["damaged"]),
		"good": read.get("good", PackedByteArray()), "held": bool(read.get("held", false))}
	var data: Dictionary = read["data"]
	out["extra"] = _extras(data, FILE_KEYS)
	var names := {}
	# One id, one player (bink-5): the ink files are named by it, so the
	# same letters in another case are the same id too.
	var ids := {}
	var rows: Variant = data.get("profiles", [])
	if rows is Array:
		for value in rows:
			var row := _profile(value)
			if row.is_empty() or names.has(String(row["name"]).to_lower()) \
					or ids.has(String(row["id"]).to_lower()) or (out["profiles"] as Array).size() >= MOST:
				continue
			names[String(row["name"]).to_lower()] = true
			ids[String(row["id"]).to_lower()] = true
			(out["profiles"] as Array).append(row)
	var retired: Variant = data.get("retired", [])
	if retired is Array:
		for id in retired:
			if id is String and (id as String).length() <= 64: (out["retired"] as Array).append(id)
	if data.get("active") is String: out["active"] = String(data["active"])
	return out


## A profile of the file, each field of its kind; {} without an id and a name.
static func _profile(value: Variant) -> Dictionary:
	if not value is Dictionary: return {}
	var row: Dictionary = value
	var id: Variant = row.get("id")
	var name: Variant = row.get("name")
	if not id is String or not name is String: return {}
	if (id as String).is_empty() or (id as String).length() > 64 or not (id as String).is_valid_hex_number():
		return {}
	if clean(name) == "": return {}
	var emblem := String(row.get("emblem", "W")) if row.get("emblem") is String else "W"
	var made := String(row.get("made", "")) if row.get("made") is String else ""
	var purse: Variant = row.get("purse", 0)
	var out := _extras(row, ROW_KEYS)
	out.merge({"id": id, "name": clean(name), "emblem": emblem if emblem in EMBLEMS else "W",
		"made": made.left(32), "purse": int(purse) if (purse is int or purse is float) and float(purse) >= 0 else 0}, true)
	if clean_mark(row.get("mark")) != "": out["mark"] = clean_mark(row.get("mark"))
	return out


## The keys of [param from] that are not [param known] — a later build's —
## as they were read, at most [constant EXTRA_MOST].
static func _extras(from: Dictionary, known: Array) -> Dictionary:
	var out := {}
	for key in from:
		if out.size() >= EXTRA_MOST: break
		if key is String and not key in known and (key as String).length() <= 64: out[key] = from[key]
	return out


static func _save(doc: Dictionary) -> bool:
	var data: Dictionary = (doc.get("extra", {}) as Dictionary).duplicate(true)
	data.merge({"format": FORMAT, "version": FORMAT_VERSION, "about": ABOUT, "active": doc["active"],
		"profiles": doc["profiles"], "retired": doc["retired"]}, true)
	var ok := save_doc(file, data, doc.get("good", PackedByteArray()), bool(doc.get("damaged", false)))
	_kept = {}
	if ok: _here = String(doc["active"])
	return ok


# ------------------------------------- a small JSON file kept whole (shared) --

## The file at [param path] read as [param format] up to [param version]:
## `{data, damaged, good}` — `data` its object ({} when none), `damaged`
## whether the file was there and did not read, `good` its bytes when it
## read whole (the next write's `.bak`). A file gone, empty or unreadable is
## read from its `.bak` when that reads ([member DuelRecordBook] uses it too,
## with a larger [param most]). A FILE THAT IS THERE AND DOES NOT OPEN
## ([method held]) did not read — `damaged`, and `held: true` — where it was
## taken for no file, and the next write went over it (bink-3).
static func load_doc(path: String, format: String, version: int, most := READ_MOST) -> Dictionary:
	var bytes := _bytes_at(path, most)
	var out := _parse(bytes, format, version)
	if bytes.is_empty() and held(path):
		out["damaged"] = true
		out["held"] = true
	if bytes.is_empty() or bool(out["damaged"]):
		var backup := _parse(_bytes_at(path + BACKUP_TAIL, most), format, version)
		if not bool(backup["damaged"]) and not (backup["data"] as Dictionary).is_empty():
			backup["damaged"] = out["damaged"]
			if out.has("held"): backup["held"] = true
			backup.erase("good")
			return backup
	return out


## Whether the file at [param path] is there and cannot be opened to read:
## another program holds it, or this account has no leave to read it.
static func held(path: String) -> bool:
	return FileAccess.file_exists(path) and FileAccess.open(path, FileAccess.READ) == null


static func _parse(bytes: PackedByteArray, format: String, version: int) -> Dictionary:
	if bytes.is_empty(): return {"data": {}, "damaged": false}
	var json := JSON.new()
	var data: Variant = json.data if json.parse(bytes.get_string_from_utf8()) == OK else null
	# The format is asked for as text before it is compared: String() of a
	# number, a list or null is a script error in this engine (bink-1).
	var said: Variant = (data as Dictionary).get("format") if data is Dictionary else null
	if not data is Dictionary or not said is String or String(said) != format \
			or not ((data as Dictionary).get("version") is float or (data as Dictionary).get("version") is int) \
			or int((data as Dictionary)["version"]) < 1 or int((data as Dictionary)["version"]) > version:
		return {"data": {}, "damaged": true}
	return {"data": data, "damaged": false, "good": bytes}


## [param data] written to [param path] whole or not at all, read back; the
## file as it was ([param good], when it read whole) kept first as `.bak`;
## a damaged one ([param damaged]) set aside as `.bad` first, never copied.
static func save_doc(path: String, data: Dictionary, good: PackedByteArray, damaged: bool) -> bool:
	return save_bytes(path, JSON.stringify(data, "\t").to_utf8_buffer(), good, damaged)


## [method save_doc] of the file's own [param bytes], read back up to
## [param most] ([method load_doc]'s).
static func save_bytes(path: String, bytes: PackedByteArray, good: PackedByteArray, damaged: bool,
		most := READ_MOST) -> bool:
	if bytes.size() > most:
		push_warning("PlayerProfiles: %s would not read back whole: not written" % path)
		return false
	var folder := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(folder) and DirAccess.make_dir_recursive_absolute(folder) != OK:
		return false
	if damaged and FileAccess.file_exists(path):
		var aside := path + ".bad"
		var n := 2
		while FileAccess.file_exists(aside):
			aside = "%s.bad%d" % [path, n]
			n += 1
		# One that will not move is left as it is, and nothing is written
		# (bug campaign 2026-12-22: the write went on over it, whatever the
		# move said).
		if DirAccess.rename_absolute(path, aside) != OK:
			push_warning("PlayerProfiles: cannot set %s aside: not written" % path)
			return false
	elif not good.is_empty():
		Settings.write_atomically(path + BACKUP_TAIL, good)
	if Settings.write_atomically(path, bytes) != OK or _bytes_at(path, most) != bytes:
		push_warning("PlayerProfiles: cannot write %s" % path)
		return false
	return true


static func _bytes_at(path: String, most := READ_MOST) -> PackedByteArray:
	if not FileAccess.file_exists(path): return PackedByteArray()
	var opened := FileAccess.open(path, FileAccess.READ)
	if opened == null: return PackedByteArray()
	var bytes := opened.get_buffer(mini(opened.get_length(), most))
	opened.close()
	return bytes
