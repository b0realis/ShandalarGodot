class_name MpnMatch
extends RefCounted
## [QoL] A WHOLE MATCH IN ONE FILE (the owner, 2026-12-17: "We can save a
## match as mpn?" … "Do it all."). Every duel is its own `.mpn` record (MPN
## §1); the games of one match share a `Match` header and carry a `Game`
## number (`MatchScreen._config_for_this_duel`; a Gauntlet round is a
## match). This class gathers them:
##  - [method group]: the archive's recordings gathered into matches, for
##    Past Games' list, from each file's HEADER LINES and its last lines
##    alone ([method peek]) — no record is parsed whole to list it.
##  - A MATCH BUNDLE ([method bundle_bytes], [method read_bundle]): one
##    ordinary zip holding the match's records unchanged, byte for byte,
##    as `game-1.mpn` … `game-N.mpn` in the order they were played, and
##    `match.txt`, the move list of every game ([method MpnMoveList.text])
##    under a "Game N" heading, the players and the score at the top. Any
##    tool can unzip it; no MPN reader is asked to read anything new
##    (`docs/mpn-specification.md` §3, "Match bundles").
## A bundle is UNTRUSTED whoever made it: read by its own central
## directory before anything is unpacked ([method PluginPackage.zip_entries],
## [method PluginPackage.entry_bytes]: classic zip, one list, sizes held to
## it), bounded, and nothing of it is ever written to disk.

## The most files a bundle may hold, the most its files may unpack to
## together, and the most one of them may (the codec's own limit).
const MAX_ENTRIES := 16
const MAX_TOTAL := 64 * 1024 * 1024
const MAX_ENTRY := MpnCodec.MAX_BYTES
## The longest `match.txt` written: a game whose move list would pass it
## is named and left out. A real match's is a few dozen KB.
const MAX_MOVE_LIST := 16 * 1024 * 1024
const MOVE_LIST := "match.txt"
const RESULTS := ["1-0", "0-1", "1/2-1/2"]
## The headers [method peek] reads; it stops once it has them all.
const WANTED := ["Match", "Game", "Player.P1", "Player.P2", "Started", "MatchStarted"]
## The first bytes read for the headers and the last for the result; each
## window grows fourfold, up to its limit, while what it holds is not
## enough (a foreign producer's long header block, long comments after
## the result).
const HEAD_WINDOW := 4096
const HEAD_LIMIT := 1024 * 1024
const TAIL_WINDOW := 4096
const TAIL_LIMIT := 65536
## The scratch zip [method bundle_bytes] packs into (beside it, as every
## pending file: swept a day later if a crash leaves it).
const SCRATCH := "user://mpn-match-bundle.zip"
## A game number past any real match's: unknown numbers sort last.
const UNKNOWN_GAME := 1 << 40


# ------------------------------------------------------------- grouping --

## THE RECORDINGS [param paths] GATHERED INTO MATCHES, in the order given
## ([method MpnArchive.files]: newest first) — an entry stands where its
## first recording does. Each entry:
## `{match, paths, games, players, score, started, finished, results}`:
##  - `match`: the `Match` header the entry's recordings share; "" for an
##    entry of ONE recording (a lone duel, or a match of which only one
##    recording is here: it lists like a lone game);
##  - `paths` (Array[String]) in the order the games were played: by
##    `Game`, an unknown number after the known ones, then by `Started`;
##    `games` (Array[int]) their `Game` numbers, 0 where unknown;
##    `results` their results ("1-0", "0-1", "1/2-1/2", or "" for none);
##  - `players`: `[P1, P2]` of the first game, from the headers only;
##  - `score`: `[P1's wins, P2's wins, draws]` of the games with a result,
##    each game's winner found by name (a game whose seats were swapped
##    still counts for the right player), by seat when the names say
##    nothing;
##  - `started`: `MatchStarted`, else the first game's `Started`;
##  - `finished`: every game has a result.
## A file whose headers cannot be read (another file named `.mpn`, a
## damaged one) is an entry of its own with empty names. Never trusted for
## anything but listing: opening a recording parses it whole.
static func group(paths: Array[String]) -> Array[Dictionary]:
	var groups: Array = []
	var by_match := {}
	for i in paths.size():
		var row := peek(paths[i])
		row["path"] = paths[i]
		row["index"] = i
		var key := String(row["match"])
		if key != "" and by_match.has(key):
			(groups[int(by_match[key])] as Array).append(row)
		else:
			if key != "":
				by_match[key] = groups.size()
			groups.append([row])
	var out: Array[Dictionary] = []
	for rows: Array in groups:
		rows.sort_custom(_played_before)
		out.append(_entry(rows))
	return out


static func _entry(rows: Array) -> Dictionary:
	var first: Dictionary = rows[0]
	var players: Array = (first["players"] as Array).duplicate()
	var paths: Array[String] = []
	var games: Array[int] = []
	var results: Array[String] = []
	var score := [0, 0, 0]
	var started := ""
	var finished := true
	for row: Dictionary in rows:
		paths.append(String(row["path"]))
		games.append(int(row["game"]))
		var result := String(row["result"])
		results.append(result)
		if started == "" and String(row["match_started"]) != "":
			started = String(row["match_started"])
		if result == "":
			finished = false
			continue
		if result == "1/2-1/2":
			score[2] += 1
			continue
		var seat := 0 if result == "1-0" else 1
		var named: Array = row["players"]
		if players[0] != players[1] and named[0] == players[1] and named[1] == players[0]:
			seat = 1 - seat
		score[seat] += 1
	if started == "":
		started = String(first["started"])
	return {"match": String(first["match"]) if rows.size() > 1 else "", "paths": paths, "games": games,
		"players": players, "score": score, "started": started, "finished": finished, "results": results}


## Played before: by `Game` (an unknown one last), then `Started`, then the
## older file (the later in [method MpnArchive.files]' newest-first order).
static func _played_before(a: Dictionary, b: Dictionary) -> bool:
	var game_a := int(a["game"]) if int(a["game"]) > 0 else UNKNOWN_GAME
	var game_b := int(b["game"]) if int(b["game"]) > 0 else UNKNOWN_GAME
	if game_a != game_b:
		return game_a < game_b
	if String(a["started"]) != String(b["started"]):
		return String(a["started"]) < String(b["started"])
	return int(a["index"]) > int(b["index"])


## WHAT A RECORDING SAYS OF ITSELF, read from its first and last lines
## only: `{match, game, players, started, match_started, result}` — the
## `Match` header ("" when missing), `Game` (0 when missing or not a
## positive whole number), `[Player.P1, Player.P2]`, `Started`,
## `MatchStarted`, and the result its last event gives ("" when the game
## has none, or the file is not a record). Names and times are cleaned to
## one line and clipped ([method MpnMoveList.name_of]). Nothing is
## validated beyond that: [method MpnArchive.read] does when it is opened.
static func peek(path: String) -> Dictionary:
	var out := {"match": "", "game": 0, "players": ["", ""], "started": "", "match_started": "", "result": ""}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return out
	var length := file.get_length()
	var said := _headers(file, length)
	if said.get("Match") is String:
		out["match"] = String(said["Match"]).left(256)
	if MpnCodec._integer(said.get("Game"), 1, 1000000):
		out["game"] = int(said["Game"])
	out["players"] = [MpnMoveList.name_of(said.get("Player.P1")), MpnMoveList.name_of(said.get("Player.P2"))]
	out["started"] = MpnMoveList.name_of(said.get("Started"))
	out["match_started"] = MpnMoveList.name_of(said.get("MatchStarted"))
	if out["match"] != "":
		out["result"] = _last_result(file, length)
	file.close()
	return out


## The [constant WANTED] headers of the open [param file], as their JSON
## values; a value that is not UTF-8 or not JSON is left out.
static func _headers(file: FileAccess, length: int) -> Dictionary:
	var found := {}
	var window := HEAD_WINDOW
	var more := true
	while more:
		found = {}
		more = false
		var size := mini(window, length)
		file.seek(0)
		var bytes := file.get_buffer(size)
		var whole := bytes.size() == length
		var at := 3 if bytes.size() >= 3 and bytes[0] == 0xEF and bytes[1] == 0xBB and bytes[2] == 0xBF else 0
		while at < bytes.size():
			var stop := bytes.find(10, at)
			if stop < 0:
				# A cut line: a wider window reads it whole.
				more = not whole and window < HEAD_LIMIT
				if not whole:
					break
				stop = bytes.size()
			var line := _trimmed(bytes, at, stop)
			at = stop + 1
			if line.is_empty() or line[0] == 0x23:   # "#": a comment line
				continue
			if line[0] != 0x5B or line[line.size() - 1] != 0x5D:   # not "[…]": the records begin
				break
			var space := line.find(0x20)
			if space < 2:
				continue
			var key := line.slice(1, space).get_string_from_ascii()
			if key in WANTED and not found.has(key):
				var value: Variant = _json(line.slice(space + 1, line.size() - 1))
				if value != null:
					found[key] = value
				if found.size() == WANTED.size():
					return found
		window *= 4
	return found


## The result of the open [param file]'s last `result` event, when only
## `close` and `comment` events follow it (MPN §6); "" otherwise.
static func _last_result(file: FileAccess, length: int) -> String:
	var window := TAIL_WINDOW
	var more := true
	while more:
		more = false
		var size := mini(window, length)
		file.seek(length - size)
		var bytes := file.get_buffer(size)
		var whole := bytes.size() == length
		var end := bytes.size()
		while true:
			if end <= 0:
				# Every line of the window read; one cut at its start (or
				# a line break at its very first byte) needs a wider one.
				more = end == 0 and not whole and window < TAIL_LIMIT
				break
			var start := bytes.rfind(10, end - 1) + 1
			if start == 0 and not whole:
				more = window < TAIL_LIMIT
				break
			var line := _trimmed(bytes, start, end)
			end = start - 1
			if line.is_empty():
				continue
			var first := line.find(0x20)
			var second := line.find(0x20, first + 1) if first > 0 else -1
			if first <= 0 or second < 0:
				return ""
			var kind := line.slice(first + 1, second).get_string_from_ascii()
			if kind == "close" or kind == "comment":
				continue
			if kind != "result" or line.size() > 4096:
				return ""
			var payload: Variant = _json(line.slice(second + 1))
			var result: Variant = payload.get("result") if payload is Dictionary else null
			return String(result) if result is String and result in RESULTS else ""
		window *= 4
	return ""


## The bytes of [param bytes] from [param from] to [param to], without
## the spaces, tabs and carriage returns at either end.
static func _trimmed(bytes: PackedByteArray, from: int, to: int) -> PackedByteArray:
	while from < to and bytes[from] <= 0x20:
		from += 1
	while to > from and bytes[to - 1] <= 0x20:
		to -= 1
	return bytes.slice(from, to)


## [param bytes] as a JSON value: null when they are not UTF-8 or not JSON.
## Checked before decoding ([method PluginPackage.is_utf8]) and parsed by
## an instance, so a damaged file in the list makes the engine print
## nothing (its decoder complains of every bad byte).
static func _json(bytes: PackedByteArray) -> Variant:
	if not PluginPackage.is_utf8(bytes):
		return null
	var json := JSON.new()
	return json.data if json.parse(bytes.get_string_from_utf8()) == OK else null


# -------------------------------------------------------------- bundles --

## THE BUNDLE of the recordings [param paths] (one match's: [method
## group]'s `paths`), as the bytes of a zip; empty on any failure
## ([method bundle] says why).
static func bundle_bytes(paths: Array[String]) -> PackedByteArray:
	return bundle(paths)["bytes"]


## [method bundle_bytes] with the reason it failed:
## `{bytes, error, name}`. Each recording is read and parsed whole first
## ([method MpnArchive.read]); a damaged one, recordings of two matches,
## more than [constant MAX_ENTRIES] games or more than [constant MAX_TOTAL]
## bytes refuse the bundle. The zip is packed into a scratch file, read
## back as an import reads it ([method read_bundle]) and its records held
## to the originals byte for byte, then removed.
static func bundle(paths: Array[String]) -> Dictionary:
	var out := {"bytes": PackedByteArray(), "error": "", "name": ""}
	if paths.is_empty():
		out["error"] = "There is no recording to export."
		return out
	if paths.size() > MAX_ENTRIES - 1:
		out["error"] = "A match file holds at most %d games." % (MAX_ENTRIES - 1)
		return out
	var rows: Array = []
	var total := 0
	for i in paths.size():
		var path := paths[i]
		var parsed := MpnArchive.read(path)
		if String(parsed.get("error", "")) != "":
			out["error"] = "%s: %s" % [MpnMoveList.name_of(path.get_file()), parsed["error"]]
			return out
		var bytes := FileAccess.get_file_as_bytes(path)
		total += bytes.size()
		if total > MAX_TOTAL:
			out["error"] = "This match is bigger than 64 MiB."
			return out
		var headers: Dictionary = parsed["headers"]
		if not rows.is_empty() and headers["Match"] != (rows[0]["parsed"] as Dictionary)["headers"]["Match"]:
			out["error"] = "These recordings belong to different matches."
			return out
		var game := int(headers["Game"]) if MpnCodec._integer(headers.get("Game"), 1, 1000000) else 0
		rows.append({"parsed": parsed, "bytes": bytes, "game": game, "index": i})
	rows.sort_custom(_bundled_before)
	var text := _match_text(rows)
	if total + text.to_utf8_buffer().size() > MAX_TOTAL:
		out["error"] = "This match is bigger than 64 MiB."
		return out
	out["name"] = bundle_name(paths)
	var scratch := Settings.pending_path(SCRATCH)
	var packed := _zip(scratch, rows, text)
	var check := read_bundle(scratch) if packed else {}
	var same := packed and String(check.get("error", "?")) == "" and (check["games"] as Array).size() == rows.size()
	if same:
		for i in rows.size():
			same = same and (check["games"][i] as Dictionary)["bytes"] == (rows[i] as Dictionary)["bytes"]
	if same:
		out["bytes"] = FileAccess.get_file_as_bytes(scratch)
	DirAccess.remove_absolute(scratch)
	if not same or (out["bytes"] as PackedByteArray).is_empty():
		out["bytes"] = PackedByteArray()
		out["error"] = "The match could not be packed."
	return out


## In a bundle: by `Game`, an unknown number after the known ones; else
## in the order given.
static func _bundled_before(a: Dictionary, b: Dictionary) -> bool:
	var game_a := int(a["game"]) if int(a["game"]) > 0 else UNKNOWN_GAME
	var game_b := int(b["game"]) if int(b["game"]) > 0 else UNKNOWN_GAME
	return game_a < game_b if game_a != game_b else int(a["index"]) < int(b["index"])


static func _zip(path: String, rows: Array, text: String) -> bool:
	var packer := ZIPPacker.new()
	if packer.open(path) != OK:
		return false
	var ok := true
	for i in rows.size():
		ok = ok and packer.start_file("game-%d.mpn" % (i + 1)) == OK \
			and packer.write_file((rows[i] as Dictionary)["bytes"]) == OK and packer.close_file() == OK
	ok = ok and packer.start_file(MOVE_LIST) == OK and packer.write_file(text.to_utf8_buffer()) == OK \
		and packer.close_file() == OK
	return packer.close() == OK and ok


## `match.txt`: the players, the score and the start, then each game's
## move list under "Game N".
static func _match_text(rows: Array) -> String:
	var headers: Dictionary = (rows[0] as Dictionary)["parsed"]["headers"]
	var players := [_name(headers.get("Player.P1"), "Player 1"), _name(headers.get("Player.P2"), "Player 2")]
	var score := [0, 0, 0]
	var started := ""
	for row: Dictionary in rows:
		var seen: Dictionary = row["parsed"]["headers"]
		if started == "":
			started = MpnMoveList.name_of(seen.get("MatchStarted"))
		var result := _result_of(row["parsed"])
		if result == "1/2-1/2":
			score[2] += 1
		elif result != "":
			var seat := 0 if result == "1-0" else 1
			if players[0] != players[1] and _name(seen.get("Player.P1"), "Player 1") == players[1] \
					and _name(seen.get("Player.P2"), "Player 2") == players[0]:
				seat = 1 - seat
			score[seat] += 1
	if started == "":
		started = MpnMoveList.name_of(headers.get("Started"))
	var out: PackedStringArray = ["%s vs %s" % players]
	var line := "Score: %s %d, %s %d" % [players[0], score[0], players[1], score[1]]
	if score[2] > 0:
		line += ", drawn %d" % score[2]
	out.append(line)
	if started != "":
		out.append("Started: " + started)
	out.append("Games: %d" % rows.size())
	var size := 0
	for i in rows.size():
		out.append("")
		out.append("Game %d" % (i + 1))
		var moves := MpnMoveList.text((rows[i] as Dictionary)["parsed"])
		size += moves.length() * 4
		if size > MAX_MOVE_LIST:
			out.append("Its move list is left out: it is too long. Read game-%d.mpn." % (i + 1))
		else:
			out.append(moves.trim_suffix("\n"))
	return "\n".join(out) + "\n"


static func _result_of(parsed: Dictionary) -> String:
	for record: Dictionary in parsed.get("records", []):
		if record["kind"] == "result":
			return String((record["data"] as Dictionary).get("result", ""))
	return ""


static func _name(value: Variant, otherwise: String) -> String:
	var said := MpnMoveList.name_of(value)
	return said if said != "" else otherwise


## A FILE NAME FOR THE BUNDLE of [param paths]: `<date>-<P1> vs <P2>.zip`,
## the date the match started (`MatchStarted`, else the first game's
## `Started`), the names of its first game; any character but a letter,
## a digit, a space and `-_.'()` becomes `-` (no folder, no drive, no
## direction control), each name at most 32 characters; a name with no
## letter or digit left is "Player 1" / "Player 2".
static func bundle_name(paths: Array[String]) -> String:
	var rows: Array = []
	for i in paths.size():
		var row := peek(paths[i])
		row["index"] = i
		rows.append(row)
	if rows.is_empty():
		return "match.zip"
	rows.sort_custom(_bundled_before)
	var first: Dictionary = rows[0]
	var started := ""
	for row: Dictionary in rows:
		if started == "":
			started = String(row["match_started"])
	if started == "":
		started = String(first["started"])
	return _name_from(started, first["players"])


static func _name_from(started: String, players: Array) -> String:
	var date := started.left(10)
	var numbers := date.replace("-", "")
	var dated := date.length() == 10 and date[4] == "-" and date[7] == "-" and numbers.length() == 8 \
		and numbers.is_valid_int() and not numbers.contains("+")
	var named := "%s vs %s" % [_safe(String(players[0]), "Player 1"), _safe(String(players[1]), "Player 2")]
	return ("%s-%s.zip" % [date, named]) if dated else "%s.zip" % named


static func _safe(text: String, otherwise: String) -> String:
	var out := ""
	var named := false   # a letter or a digit kept: "../.." names nobody
	for i in mini(text.length(), 32):
		var c := text[i]
		var code := text.unicode_at(i)
		var word := (code >= 48 and code <= 57) or (c != "_" and c.is_valid_unicode_identifier())
		named = named or word
		out += c if word or c in [" ", "-", "_", ".", "'", "(", ")"] else "-"
	out = out.strip_edges()
	while out.begins_with(".") or out.ends_with("."):
		out = out.trim_prefix(".").trim_suffix(".").strip_edges()
	return out if named and out != "" else otherwise


## Whether [param path] is a zip by its first bytes (`PK` 3 4, or `PK` 5 6
## for an empty one), whatever its name.
static func is_bundle(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var head := file.get_buffer(4)
	file.close()
	return is_zip_bytes(head)


## Whether [param bytes] begin as a zip does.
static func is_zip_bytes(bytes: PackedByteArray) -> bool:
	return bytes.size() >= 4 and bytes[0] == 0x50 and bytes[1] == 0x4B \
		and ((bytes[2] == 3 and bytes[3] == 4) or (bytes[2] == 5 and bytes[3] == 6))


## THE BUNDLE AT [param path], READ: `{error, games, match, move_list}` —
## `games` `[{name, parsed, bytes}]` in the order of their numbers, each
## `parsed` exactly what [method MpnArchive.read] gives for that file and
## `bytes` the record as it is in the zip; `match` their shared `Match`;
## `move_list` the bundle's `match.txt` ("" when it has none, or it is
## not UTF-8) — untrusted text: a screen tells a game's moves from its
## `parsed` ([method MpnMoveList.text]) rather than show it.
## REFUSED (`error` says why, `games` empty), nothing unpacked past the
## first problem and nothing written anywhere: not a zip; a zip not read
## whole by one list ([method PluginPackage.zip_entries]); more than
## [constant MAX_ENTRIES] files; a file over [constant MAX_ENTRY] bytes, or
## all of them over [constant MAX_TOTAL]; a name twice; no game; a game
## that cannot be unpacked or parsed, named; games of different matches.
## Files of any other name than `game-<n>.mpn` and `match.txt` are passed
## over unread.
static func read_bundle(path: String) -> Dictionary:
	var out := {"error": "", "games": [], "match": "", "move_list": ""}
	if not is_bundle(path):
		out["error"] = "This file is not a match file (a zip of MPN records)."
		return out
	var listed := PluginPackage.zip_entries(path)
	if String(listed["problem"]) != "":
		out["error"] = String(listed["problem"])
		return out
	var entries: Array = listed["entries"]
	if entries.size() > MAX_ENTRIES:
		out["error"] = "This match file holds more than %d files." % MAX_ENTRIES
		return out
	var total := 0
	var games := {}
	var move_list: Dictionary = {}
	for entry: Dictionary in entries:
		var name := String(entry["name"])
		var size := int(entry["size"])
		if size > MAX_ENTRY:
			out["error"] = "%s in this match file is bigger than 32 MiB." % _shown(name)
			return out
		total += size
		if total > MAX_TOTAL:
			out["error"] = "This match file unpacks to more than 64 MiB."
			return out
		var number := game_number(name)
		if number > 0:
			if games.has(number):
				out["error"] = "This match file holds %s twice." % name
				return out
			games[number] = entry
		elif name == MOVE_LIST:
			if not move_list.is_empty():
				out["error"] = "This match file holds %s twice." % name
				return out
			move_list = entry
	if games.is_empty():
		out["error"] = "This match file holds no game records (game-1.mpn, game-2.mpn, …)."
		return out
	var numbers := games.keys()
	numbers.sort()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		out["error"] = "This match file could not be opened."
		return out
	var read: Array = []
	for number: int in numbers:
		var name := "game-%d.mpn" % number
		var got := PluginPackage.entry_bytes(file, listed, games[number], MAX_ENTRY)
		if not bool(got["ok"]):
			file.close()
			out["error"] = "%s could not be read from this match file." % name
			return out
		var parsed := MpnCodec.parse_bytes(got["bytes"])
		if String(parsed["error"]) != "":
			file.close()
			out["error"] = "%s: %s" % [name, parsed["error"]]
			return out
		if not read.is_empty() and parsed["headers"]["Match"] != (read[0] as Dictionary)["parsed"]["headers"]["Match"]:
			file.close()
			out["error"] = "%s belongs to another match than %s." % [name, (read[0] as Dictionary)["name"]]
			return out
		read.append({"name": name, "parsed": parsed, "bytes": got["bytes"]})
	if not move_list.is_empty():
		var got := PluginPackage.entry_bytes(file, listed, move_list, MAX_ENTRY)
		var bytes: PackedByteArray = got["bytes"]
		if bool(got["ok"]) and PluginPackage.is_utf8(bytes):
			out["move_list"] = bytes.get_string_from_utf8()
	file.close()
	out["games"] = read
	out["match"] = String((read[0] as Dictionary)["parsed"]["headers"]["Match"])
	return out


## The number of a bundle's game file `game-<n>.mpn` ([param name] exactly:
## lower case, no folder, `n` from 1 without a leading zero, at most six
## digits); 0 for any other name.
static func game_number(name: String) -> int:
	if not name.begins_with("game-") or not name.ends_with(".mpn"):
		return 0
	var digits := name.substr(5, name.length() - 9)
	if digits.is_empty() or digits.length() > 6 or digits[0] == "0":
		return 0
	for i in digits.length():
		var code := digits.unicode_at(i)
		if code < 48 or code > 57:
			return 0
	return int(digits)


## An entry's name as a refusal names it: one line, clipped.
static func _shown(name: String) -> String:
	var said := MpnMoveList.name_of(name)
	return said if said != "" else "A file"
