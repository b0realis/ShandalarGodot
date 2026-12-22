class_name DuelRecordBook
extends RefCounted
## [QoL] THE PLAYER RECORD — wins, losses and draws over every duel a
## player ([PlayerProfiles]) played on this computer (Feature Ledger row
## builder-070; the owner, 2026-12-18: "each can have her own profile of
## the game … And here we will also display statistics of each player
## profile"). 1997's shell kept one such line and its button on the Screen
## Name page (`Uistrings.txt` @SHELLPAGE_SCREENNAME: "Player record:
## %1!d!/%2!d!/%3!d! (%4!d!%%)" and "&Clear record"); its words are kept.
##
## WHAT COUNTS ([method facts]): a duel counts for each seat a player sits
## in — a person's seat whose name is a player's name ([method
## PlayerProfiles.by_name]); in Shandalar the hero's seat, for the player
## playing now ([method PlayerProfiles.active]) — from that seat's side. A
## guest counts nowhere; a LAN duel (the owner, 2026-12-20: "LAN out of
## profiles"), Test hands, Try out, an AI Demo, a sub-game and a duel held
## by a screen this book does not know never count; nothing counts while
## the players are switched off ([method PlayerProfiles.enabled]). A duel
## left before its verdict is "left unfinished" ([method duel_left]): never
## a loss.
##
## THE HOOK: the duel screen calls [method duel_ended] as it reaches its
## verdict (before [signal DuelScreen.duel_finished]) and [method
## duel_left] as it leaves the tree. Everything else is here.
##
## A BOOK (one a player) is counts only — never a deck list, never a card:
## `{since, seeded, total, streak, by, matches, last, games, older}`:
##  - `total`: `[won, lost, drawn, left]` ([constant WON] …);
##  - `streak`: `{now, best, worst}` — `now` the wins (+) or losses (−) in
##    a row up to the last duel (a draw ends a streak), `best` the most
##    wins in a row, `worst` the most losses in a row (a negative count);
##  - `by`: a table a way of counting ([constant TABLES]), a key (a
##    computer level, a person's name, a creature's, a deck's, a kind of
##    duel, a rules preset) -> `[won, lost, drawn, left]`; at most
##    [constant TABLE_MOST] keys, the least played then merged in one row;
##  - `matches`: `[won, lost, tied]` (best of three and five);
##  - `last`: the newest [constant LAST_KEPT] duels, newest first;
##  - `games`: the player's own list of games, newest first, at most
##    [constant GAMES_KEPT]: `{rec, at, kind, them, level, deck, result}`,
##    `rec` the file name of the duel's recording ("" when it has none). A
##    recording pruned from the folder simply drops from the list shown.
##    Clear record keeps it; deleting the player removes it.
##  - `older`: "" until the older recordings were offered ([method
##    older_duels]), then "asked".
##
## THE FILE, `user://duel_record.json` ([member file]): `{format, version,
## about, books: {player id: book}}`, kept whole as [PlayerProfiles] keeps
## its own ([method PlayerProfiles.save_bytes]). Written compact, never past
## [member write_most] (the oldest games go first; the counts stay whole),
## and read whole up to [constant READ_MOST], so a full file never reads as
## damaged (the bug-fix campaign of 2026-12-18, hwhole-4). Read once and
## kept until the file changes ([method _doc]): a window of forty players
## reads it once, and a duel's count writes what is kept (hprof-9,
## hwhole-3). A file that did not read is said ([method notice], hprof-12).
##
## THE SCREENS IT KNOWS ARE KNOWN BY THEIR FILES ([method is_a]), never by
## their classes: the title compiles this book (the Players window), and a
## class named here would compile the duel, the lobby, the adventure and
## the match screens with it (hwhole-1).

const FILE := "user://duel_record.json"
static var file := FILE
const FORMAT := "shandalar-duel-record"
const FORMAT_VERSION := 1
const ABOUT := "Each player's record, by player id (profiles.json): total [won, lost, drawn, left unfinished], streaks, tables by level, person, foe, deck, kind and rules, matches [won, lost, tied], the last duels, and games: the player's own list of recordings (file names in the records folder), newest first. Counts only: no deck list, no card."

const WON := 0
const LOST := 1
const DRAWN := 2
const LEFT := 3
const RESULTS := ["won", "lost", "drawn", "left"]

## The tables of `by`: the computer's level, the people met, the
## adventure's foes, the decks played, the kind of duel, the rules.
const TABLES := ["level", "person", "foe", "deck", "kind", "rules"]

## The kinds of duel, in the order shown, and their words.
const KINDS := [["battle", "Magic Battle"], ["match", "Matches"], ["gauntlet", "Gauntlet"],
	["shandalar", "Shandalar"], ["lan", "LAN"], ["hotseat", "Hotseat"],
	["recorded", "From recordings"]]

## The computer's levels, in the order shown (Magic Battle's own four),
## then the unfair challenge.
const LEVELS := ["Apprentice", "Magician", "Sorcerer", "Wizard", "Unfair challenge"]

const LAST_KEPT := 50
const GAMES_KEPT := 500
const TABLE_MOST := 200
## The row the least played keys of a full table are merged into.
const OTHERS := "Others"
## Tests: a duel screen held by anything counts as Magic Battle's own.
static var any_holder := false
## A screen whose duel is counted wears this, so it never counts twice.
const COUNTED_META := &"duel_record_counted"
## [method facts]' winner for a duel left before its verdict.
const LEFT_UNFINISHED := -9

## The screens that hold a duel, by their scripts' paths ([method is_a]).
const LAN_VIEW := "res://game/sgmanalink/duel_view.gd"
const LOBBY := "res://game/sgmanalink/lobby.gd"
const WORLD_DUELS := "res://game/adventure/world/world_duels.gd"
const GAUNTLET := "res://game/duel/gauntlet_screen.gd"
const MATCH := "res://game/match_screen.gd"

## The most the file may hold: read whole up to [constant READ_MOST],
## written up to [member write_most] (a test lowers it).
const READ_MOST := 32 * 1024 * 1024
const WRITE_MOST := 24 * 1024 * 1024
static var write_most := WRITE_MOST

## The words the Players window and a player's page show about the file.
const DAMAGED_NOTE := "The record file could not be read. It is set aside, not lost, when the next duel is counted."
const SET_ASIDE_NOTE := "A record file that could not be read was set aside as %s."

## The file as last read or written ([method _doc]): `{books, damaged,
## good, stamp}`. The game's own thread only.
static var _kept := {}
static var _kept_path := ""
## Test seam: how often the file was read and parsed.
static var file_reads := 0


# ------------------------------------------------------------ the model --

static func blank() -> Dictionary:
	var by := {}
	for table in TABLES: by[table] = {}
	return {"since": "", "seeded": 0, "total": [0, 0, 0, 0], "streak": {"now": 0, "best": 0, "worst": 0},
		"by": by, "matches": [0, 0, 0], "last": [], "games": [], "older": ""}


## Count one duel in [param book]: [param duel] `{at, kind, them, level,
## person, foe, deck, rules, result, rec, match, key}` — `result` one of
## [constant RESULTS]; `match` "won", "lost" or "tied" when this duel
## decided a match; `key` a LAN duel's own ([method _lan_key]); the rest ""
## where they say nothing.
static func add(book: Dictionary, duel: Dictionary) -> void:
	var at := RESULTS.find(String(duel.get("result", "")))
	if at < 0: return
	var total: Array = book["total"]
	total[at] += 1
	var tables := {}
	for table in TABLES:
		var key := String(duel.get(table, ""))
		if key == "": continue
		var rows: Dictionary = book["by"][table]
		if not rows.has(key):
			_make_room(rows)
			rows[key] = [0, 0, 0, 0]
		var counts: Array = rows[key]
		counts[at] += 1
		tables[table] = key
	if at != LEFT:
		var streak: Dictionary = book["streak"]
		var now := int(streak["now"])
		if at == WON: now = now + 1 if now > 0 else 1
		elif at == LOST: now = now - 1 if now < 0 else -1
		else: now = 0
		streak["now"] = now
		streak["best"] = maxi(int(streak["best"]), now)
		streak["worst"] = mini(int(streak["worst"]), now)
	var decided := ["won", "lost", "tied"].find(String(duel.get("match", "")))
	if decided >= 0:
		var matches: Array = book["matches"]
		matches[decided] += 1
	var row := {"at": String(duel.get("at", "")), "kind": String(duel.get("kind", "")),
		"them": String(duel.get("them", "")), "level": String(duel.get("level", "")),
		"deck": String(duel.get("deck", "")), "result": RESULTS[at], "rec": String(duel.get("rec", ""))}
	# A LAN duel's row knows its duel and the tables it went in, so a duel
	# left and finished later is counted once ([method count_all]).
	if String(duel.get("key", "")) != "":
		row["key"] = String(duel["key"])
		row["tables"] = tables
	var last: Array = book["last"]
	last.push_front(row)
	if last.size() > LAST_KEPT: last.resize(LAST_KEPT)
	var games: Array = book["games"]
	games.push_front(row.duplicate())
	if games.size() > GAMES_KEPT: games.resize(GAMES_KEPT)


## A full table ([constant TABLE_MOST] keys) merges its least played key
## into [constant OTHERS] before a new one comes in.
static func _make_room(rows: Dictionary) -> void:
	if rows.size() < TABLE_MOST: return
	var least := ""
	for key in rows:
		if key == OTHERS: continue
		if least == "" or _played(rows[key]) < _played(rows[least]): least = key
	if least == "": return
	var into: Array = rows.get(OTHERS, [0, 0, 0, 0])
	for i in 4: into[i] = int(into[i]) + int(rows[least][i])
	rows.erase(least)
	rows[OTHERS] = into


## The row of the last duels with [param key] ([method add]), or {}.
static func _row_keyed(book: Dictionary, key: String) -> Dictionary:
	for row in book["last"]:
		if String((row as Dictionary).get("key", "")) == key: return row
	return {}


## A LAN duel counted "left" taken back, to be counted as it finished:
## its count out of the total and of each table it went in, its rows out
## of the last duels and the games.
static func _take_back(book: Dictionary, row: Dictionary) -> void:
	var total: Array = book["total"]
	total[LEFT] = maxi(0, int(total[LEFT]) - 1)
	var tables: Dictionary = row.get("tables", {})
	for table in tables:
		var rows: Dictionary = book["by"][table]
		var at := String(tables[table]) if rows.has(String(tables[table])) else OTHERS
		if not rows.has(at): continue
		var counts: Array = rows[at]
		counts[LEFT] = maxi(0, int(counts[LEFT]) - 1)
		if _played(counts) == 0: rows.erase(at)
	var key := String(row["key"])
	for list in ["last", "games"]:
		var rows: Array = book[list]
		for i in rows.size():
			if String((rows[i] as Dictionary).get("key", "")) == key:
				rows.remove_at(i)
				break


static func _played(counts: Array) -> int:
	return int(counts[0]) + int(counts[1]) + int(counts[2]) + int(counts[3])


## The duels with a result among [param counts] (`[won, lost, drawn, …]`).
static func finished(counts: Array) -> int:
	return int(counts[WON]) + int(counts[LOST]) + int(counts[DRAWN])


## The share won, a whole percent of the duels with a result (0 for none).
static func percent(counts: Array) -> int:
	var all := finished(counts)
	return 0 if all == 0 else int(round(100.0 * int(counts[WON]) / all))


## "41/23/2 (62%)" — the 1997 line's numbers.
static func record_words(counts: Array) -> String:
	return "%d/%d/%d (%d%%)" % [int(counts[WON]), int(counts[LOST]), int(counts[DRAWN]), percent(counts)]


## "Player record: 41/23/2 (62%)" — the 1997 line itself.
static func headline(book: Dictionary) -> String:
	return "Player record: " + record_words(book["total"])


## The rows of table [param table], the most played first: `[key, counts]`;
## at most [param most], the rest summed in one row "+N more".
static func rows(book: Dictionary, table: String, most := 99) -> Array:
	var out: Array = []
	var source: Dictionary = book["by"].get(table, {})
	for key in source: out.append([String(key), source[key]])
	out.sort_custom(func(a: Array, b: Array) -> bool:
		var played_a := _played(a[1])
		var played_b := _played(b[1])
		return played_a > played_b if played_a != played_b else String(a[0]) < String(b[0]))
	if out.size() > most:
		var rest := [0, 0, 0, 0]
		for row in out.slice(most):
			for i in 4: rest[i] += int(row[1][i])
		var more := out.size() - most
		out.resize(most)
		out.append(["+%d more" % more, rest])
	return out


## "Current streak: 3 wins · Longest: 7 wins · Worst: 4 losses".
static func streak_words(book: Dictionary) -> String:
	var streak: Dictionary = book["streak"]
	var now := int(streak["now"])
	var said := "Current streak: none" if now == 0 else "Current streak: %s" % _run(now)
	if int(streak["best"]) > 0: said += " · Longest: %s" % _run(int(streak["best"]))
	if int(streak["worst"]) < 0: said += " · Worst: %s" % _run(int(streak["worst"]))
	return said


static func _run(count: int) -> String:
	if count > 0: return "%d win%s" % [count, "" if count == 1 else "s"]
	return "%d loss%s" % [-count, "" if count == -1 else "es"]


## The words of kind [param id] ([constant KINDS]).
static func kind_words(id: String) -> String:
	for pair in KINDS:
		if pair[0] == id: return pair[1]
	return id


## "December 18, 2026" of an ISO date ("" for none): of a whole UTC time,
## the day on the player's own clock ([LocalClock]; the owner, 2026-12-22 —
## a book's times are kept in UTC and were dated by the UTC day); of
## anything else, the day as written.
static func date_words(iso: String) -> String:
	return day_words(LocalClock.local(iso))


## "December 18, 2026" of the day [param iso] begins with, as written.
static func day_words(iso: String) -> String:
	var parts := iso.left(10).split("-")
	if parts.size() != 3 or not parts[1].is_valid_int() or int(parts[1]) < 1 or int(parts[1]) > 12:
		return ""
	const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August",
		"September", "October", "November", "December"]
	return "%s %d, %s" % [MONTHS[int(parts[1]) - 1], int(parts[2]), parts[0]]


# ---------------------------------------------------------- the books --

## The book of player [param id] (a blank one for a player never counted).
static func book_of(id: String) -> Dictionary:
	var books: Dictionary = _doc()["books"]
	if books.has(id): return (books[id] as Dictionary).duplicate(true)
	var book := blank()
	book["since"] = String(PlayerProfiles.by_id(id).get("made", ""))
	return book


## The total of player [param id], `[won, lost, drawn, left]` — the
## Players window's line, without a copy of the whole book.
static func total_of(id: String) -> Array:
	var book: Variant = (_doc()["books"] as Dictionary).get(id)
	return (book["total"] as Array).duplicate() if book is Dictionary else [0, 0, 0, 0]


## Count [param counted] (`[{id, duel}]`, [method facts]), one write. A LAN
## duel already counted ([method add]'s `key`) is not counted again; one
## counted "left" and now finished is counted as it finished (hprof-11).
static func count_all(counted: Array) -> bool:
	if counted.is_empty(): return true
	var read := _changing()
	for each in counted:
		var id := String(each["id"])
		if PlayerProfiles.by_id(id).is_empty(): continue
		var book := _mine(read, id)
		var duel: Dictionary = each["duel"]
		var key := String(duel.get("key", ""))
		if key != "":
			var earlier := _row_keyed(book, key)
			if not earlier.is_empty():
				if String(duel.get("result", "")) == "left" or String(earlier["result"]) != "left": continue
				_take_back(book, earlier)
		add(book, duel)
		# Arcane Ink: the duel earns for this player, from their side.
		if duel.get("ink") is Dictionary:
			ArcaneInk.award((duel["ink"] as Dictionary).merged({"id": id, "kind": duel.get("kind", ""),
				"result": duel.get("result", ""), "at": duel.get("at", "")}))
	return _write(read)


## Clear record: the counts of [param id] start again from nothing; their
## list of games stays, and the older recordings are not offered again.
static func clear(id: String) -> bool:
	var read := _changing()
	var books: Dictionary = read["books"]
	var fresh := blank()
	fresh["since"] = Time.get_datetime_string_from_system(true) + "Z"
	fresh["older"] = "asked"
	if books.has(id): fresh["games"] = (books[id].get("games", []) as Array).duplicate(true)
	books[id] = fresh
	return _write(read)


## A deleted player's counts and list of games go ([method
## PlayerProfiles.delete]); never a recording.
static func forget(id: String) -> bool:
	var read := _changing()
	if not (read["books"] as Dictionary).has(id): return true
	(read["books"] as Dictionary).erase(id)
	return _write(read)


## The recordings' file names on [param id]'s list of games.
static func game_names(id: String) -> Dictionary:
	var out := {}
	var book: Variant = (_doc()["books"] as Dictionary).get(id)
	if book is Dictionary:
		for row in book["games"]:
			if String(row["rec"]) != "": out[String(row["rec"])] = true
	return out


## Whether the file did not read (the page says so).
static func damaged() -> bool:
	return bool(_doc()["damaged"])


## What the Players window and a player's page say about the file (one
## line), or "": it did not read, or a copy that did not was set aside
## beside it — said after the next duel too, so the counts never start
## again without a word (hprof-12).
static func notice() -> String:
	if damaged(): return DAMAGED_NOTE
	var aside := set_aside()
	return SET_ASIDE_NOTE % aside if aside != "" else ""


## The name of the newest copy of the file set aside beside it ([method
## PlayerProfiles.save_bytes]: `.bad`, `.bad2` …), or "".
static func set_aside() -> String:
	var found := ""
	var aside := file + ".bad"
	var n := 2
	while FileAccess.file_exists(aside):
		found = aside.get_file()
		aside = "%s.bad%d" % [file, n]
		n += 1
	return found


## Forget what was read: the next question reads the file again.
static func read_again() -> void:
	_kept = {}


## THE FILE AS IT IS KEPT: read when it was never read, when [member file]
## points elsewhere, or when the file or its `.bak` changed on disk since
## (their times and sizes, [method _stamp]). Shared: never changed in place
## ([method _changing]).
static func _doc() -> Dictionary:
	var stamp := _stamp()
	if _kept.is_empty() or _kept_path != file or String(_kept["stamp"]) != stamp:
		_kept = _read()
		_kept["stamp"] = stamp
		_kept_path = file
	return _kept


static func _stamp() -> String:
	var said := PackedStringArray()
	for path in [file, file + PlayerProfiles.BACKUP_TAIL]:
		var opened := FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else null
		said.append("-" if opened == null else "%d:%d" % [FileAccess.get_modified_time(path), opened.get_length()])
	return "|".join(said)


## The kept books to change: a new table of them, each book copied before
## it is changed ([method _mine]).
static func _changing() -> Dictionary:
	var kept := _doc()
	return {"books": (kept["books"] as Dictionary).duplicate(), "damaged": kept["damaged"], "good": kept["good"]}


## Player [param id]'s book in [param read] ([method _changing]), a copy
## of its own to change (a blank one for a player never counted).
static func _mine(read: Dictionary, id: String) -> Dictionary:
	var books: Dictionary = read["books"]
	if books.has(id):
		books[id] = (books[id] as Dictionary).duplicate(true)
	else:
		books[id] = blank()
		books[id]["since"] = String(PlayerProfiles.by_id(id).get("made", ""))
	return books[id]


static func _read() -> Dictionary:
	file_reads += 1
	var read := PlayerProfiles.load_doc(file, FORMAT, FORMAT_VERSION, READ_MOST)
	var books := {}
	var source: Variant = (read["data"] as Dictionary).get("books", {})
	if source is Dictionary:
		for id in source:
			if id is String and (id as String).length() <= 64 and source[id] is Dictionary:
				books[id] = _book(source[id])
	return {"books": books, "damaged": read["damaged"], "good": read.get("good", PackedByteArray())}


## A book of the file, field by field: what is not of its kind is blank.
static func _book(value: Dictionary) -> Dictionary:
	var book := blank()
	if value.get("since") is String: book["since"] = String(value["since"]).left(32)
	book["seeded"] = maxi(0, _number(value.get("seeded")))
	book["total"] = _counts(value.get("total"), 4)
	book["matches"] = _counts(value.get("matches"), 3)
	var streak: Variant = value.get("streak")
	if streak is Dictionary:
		book["streak"] = {"now": _number(streak.get("now")), "best": maxi(0, _number(streak.get("best"))),
			"worst": mini(0, _number(streak.get("worst")))}
	var by: Variant = value.get("by")
	if by is Dictionary:
		for table in TABLES:
			var rows: Variant = by.get(table)
			if not rows is Dictionary: continue
			for key in rows:
				if key is String and (key as String).length() <= 128 and (book["by"][table] as Dictionary).size() < TABLE_MOST + 1:
					book["by"][table][key] = _counts(rows[key], 4)
	for list in ["last", "games"]:
		var source: Variant = value.get(list)
		if not source is Array: continue
		for row in source:
			if (book[list] as Array).size() >= (LAST_KEPT if list == "last" else GAMES_KEPT): break
			if row is Dictionary and RESULTS.has(row.get("result")):
				var kept := {}
				for field in ["at", "kind", "them", "level", "deck", "result", "rec"]:
					kept[field] = String(row.get(field, "")).left(128) if row.get(field, "") is String else ""
				_keyed_fields(row, kept)
				(book[list] as Array).append(kept)
	if value.get("older") is String: book["older"] = String(value["older"]).left(16)
	return book


## A LAN row's `key` and `tables` ([method add]), when it has them.
static func _keyed_fields(row: Dictionary, kept: Dictionary) -> void:
	if not row.get("key") is String or String(row["key"]) == "": return
	kept["key"] = String(row["key"]).left(160)
	var tables := {}
	var source: Variant = row.get("tables")
	if source is Dictionary:
		for table in TABLES:
			if (source as Dictionary).get(table) is String:
				tables[table] = String(source[table]).left(128)
	kept["tables"] = tables


static func _counts(value: Variant, size: int) -> Array:
	var out: Array = []
	for i in size:
		out.append(maxi(0, _number(value[i])) if value is Array and (value as Array).size() > i else 0)
	return out


static func _number(value: Variant) -> int:
	return int(value) if (value is int or value is float) and absf(float(value)) < 1e12 else 0


## [param read] ([method _changing]) written whole, compact and within
## [member write_most]; what is written is what is kept ([method _doc]).
static func _write(read: Dictionary) -> bool:
	var books: Dictionary = read["books"]
	var bytes := _bytes_of(books)
	var copied := {}
	while bytes.size() > write_most and _drop_oldest(books, copied):
		bytes = _bytes_of(books)
	var ok := PlayerProfiles.save_bytes(file, bytes, read.get("good", PackedByteArray()), bool(read["damaged"]),
		READ_MOST)
	_kept = {"books": books, "damaged": false, "good": bytes, "stamp": _stamp()} if ok else {}
	_kept_path = file
	return ok


static func _bytes_of(books: Dictionary) -> PackedByteArray:
	return JSON.stringify({"format": FORMAT, "version": FORMAT_VERSION, "about": ABOUT, "books": books}) \
		.to_utf8_buffer()


## A FILE AT ITS LIMIT (hwhole-4): the book with the longest list loses a
## quarter of it, the oldest first — its list of games, then its last
## duels; the counts stay whole. False when there is nothing left to drop.
## [param copied] the books copied here already (a kept book is shared).
static func _drop_oldest(books: Dictionary, copied: Dictionary) -> bool:
	for list in ["games", "last"]:
		var longest := ""
		for id in books:
			if (books[id][list] as Array).size() > (0 if longest == "" else (books[longest][list] as Array).size()):
				longest = id
		if longest == "": continue
		if not copied.has(longest):
			books[longest] = (books[longest] as Dictionary).duplicate(true)
			copied[longest] = true
		var rows: Array = books[longest][list]
		rows.resize(rows.size() - maxi(1, rows.size() / 4))
		return true
	return false


# ------------------------------------------------- the duel's end (the hook) --

## THE VERDICT: count the duel of [param screen] (a [DuelScreen]) for each
## player in it. Called once, before the screen's `duel_finished`.
static func duel_ended(screen: Node, winner_id: int) -> void:
	if not PlayerProfiles.enabled(): return    # the players switched off: nothing counted (iprof)
	var counted := facts(screen, winner_id)
	if counted.is_empty(): return
	screen.set_meta(COUNTED_META, true)
	count_all(counted)


## THE SCREEN GOES: a duel begun and not over is "left unfinished" for each
## player in it; a duel over whose verdict the screen never reached — the
## adventure's splash Concede ends the game behind the screen's back
## (hprof-1), a verdict reached on the computer's thread is let go with
## it — counts as it ended; anything else is nothing. Safe after the
## computer's thread is joined (`DuelScreen._exit_tree`); while it still
## thinks, a game over may be its search's, and no verdict is read.
static func duel_left(screen: Node) -> void:
	if not PlayerProfiles.enabled(): return    # the players switched off: nothing counted (iprof)
	if not is_instance_valid(screen) or screen.has_meta(COUNTED_META): return
	var game: Variant = screen.get("game")
	if not game is MtgGame: return
	var over := (game as MtgGame).game_over
	if over and screen.get("_thinking") == true: return
	if not over and (game as MtgGame).turn_number < 1: return
	var winner := LEFT_UNFINISHED
	if over: winner = -1 if (game as MtgGame).is_draw else (game as MtgGame).winner
	var counted := facts(screen, winner)
	if counted.is_empty(): return
	screen.set_meta(COUNTED_META, true)
	count_all(counted)


## WHAT [param screen]'S DUEL COUNTS, and for whom: `[{id, duel}]`, a row a
## player in it ([method add]'s `duel`), [] when it counts for nobody.
## [param winner_id] a seat, -1 a draw, [constant LEFT_UNFINISHED] left.
static func facts(screen: Node, winner_id: int) -> Array:
	if not is_instance_valid(screen) or screen.has_meta(COUNTED_META): return []
	var config: Variant = screen.get("config")
	var game: Variant = screen.get("game")
	if not game is MtgGame or (game as MtgGame).players.size() != 2: return []
	if not config is DuelConfig:
		if not is_a(screen, LAN_VIEW): return []
		config = DuelConfig.new()   # a LAN view may hold none: its seats are people
	if (config as DuelConfig).is_test() or screen.get("subgame") != null: return []
	var try_out: Variant = screen.get("_try_out")
	if try_out is Object and bool((try_out as Object).get("used")): return []
	var where := holder_of(screen)
	var kind := String(where["kind"])
	if kind == "": return []
	var out: Array = []
	for pid in 2:
		var id := _player_of(screen, config, kind, pid)
		if id == "": continue
		out.append({"id": id, "duel": _duel_of(screen, config, game, kind, where, pid, winner_id)})
	return out


## Where the duel of [param screen] is played: `{kind, match}` — `kind` one
## of [constant KINDS]' ids, or "" when it counts for nobody (no person's
## seat, or a holder this book does not know); `match` the match screen
## ([constant MATCH]) holding it, or null.
static func holder_of(screen: Node) -> Dictionary:
	var out := {"kind": "", "match": null}
	# LAN OUT OF PROFILES (the owner, 2026-12-20; campaign 2026-12-20, iprof): a
	# LAN duel counts for nobody, and its host's recording is filed on no
	# player's list of games. The "lan" rows of older books stay as counted.
	if is_a(screen, LAN_VIEW):
		return out
	var config: Variant = screen.get("config")
	if not config is DuelConfig: return out
	var world := false
	var gauntlet := false
	var up := screen.get_parent()
	var known := any_holder or (screen.is_inside_tree() and screen == screen.get_tree().current_scene)
	while up != null:
		if is_a(up, WORLD_DUELS):
			world = true
			known = true
		elif is_a(up, GAUNTLET):
			gauntlet = true
		elif is_a(up, MATCH):
			known = true
			if out["match"] == null: out["match"] = up
		up = up.get_parent()
	var people := int(not (config as DuelConfig).is_ai(0)) + int(not (config as DuelConfig).is_ai(1))
	if not known or people == 0: return out
	if world: out["kind"] = "shandalar"
	elif gauntlet: out["kind"] = "gauntlet"
	elif people == 2: out["kind"] = "hotseat"
	elif out["match"] != null and (config as DuelConfig).best_of >= 3: out["kind"] = "match"
	else: out["kind"] = "battle"
	return out


## The player seat [param pid] plays for, or "".
static func _player_of(screen: Node, config: DuelConfig, kind: String, pid: int) -> String:
	if kind == "lan":
		if pid != 0: return ""     # the view's own seat is always 0
		var name := ""
		var lobby := _held_by(screen, LOBBY)
		if lobby != null: name = String(lobby.get("_identity_name"))
		if name == "": name = lan_name(String((screen.get("game") as MtgGame).players[0].player_name))
		return String(PlayerProfiles.by_name(name).get("id", ""))
	if config.is_ai(pid): return ""
	if kind == "shandalar": return PlayerProfiles.active_id() if pid == 0 else ""
	return String(PlayerProfiles.by_name(String(config.player_names[pid])).get("id", ""))


static func _duel_of(screen: Node, config: DuelConfig, game: MtgGame, kind: String, where: Dictionary,
		pid: int, winner_id: int) -> Dictionary:
	var other := 1 - pid
	var them := String(config.player_names[other]) if kind != "lan" \
		else lan_name(String(game.players[other].player_name))
	var duel := {"at": Time.get_datetime_string_from_system(true) + "Z", "kind": kind, "them": them,
		"deck": String(config.deck_names[pid]), "rules": RulesOptions.preset_label(game.rules.preset())}
	if kind == "shandalar":
		duel["foe"] = them
		if duel["deck"] != "": duel["deck"] = "Shandalar · %s" % duel["deck"]
	elif config.is_ai(other):
		var pilot: Variant = config.pilots[other]
		duel["level"] = "Unfair challenge" if config.unfair[other] \
			else (String((pilot as AiProfile).profile_name) if pilot is AiProfile else "")
	else:
		duel["person"] = them
	if winner_id == LEFT_UNFINISHED: duel["result"] = "left"
	elif winner_id < 0: duel["result"] = "drawn"
	else: duel["result"] = "won" if winner_id == pid else "lost"
	# What Arcane Ink earns by ([method ArcaneInk.award]); never kept in the book.
	duel["ink"] = {"cards": config.decks[pid], "against": config.decks[other], "conceded": game.conceded_by >= 0 and not (config as DuelConfig).is_ai(game.conceded_by)}
	# A duel a person conceded earns nobody ink (the owner: "Conceded duels -
	# no ink points"), so a hotseat friend cannot concede wins away; when the
	# computer concedes, the player's win stands.
	var archive: Variant = screen.get("_public_archive")
	duel["rec"] = (archive as MpnArchive).path.get_file() if archive is MpnArchive else ""
	if kind == "lan":
		if duel["rec"] == "": duel["rec"] = _hosted_recording(screen)
		var key := _lan_key(screen)
		if key != "": duel["key"] = key
	var holder: Variant = where["match"]
	if holder is Node and winner_id != LEFT_UNFINISHED:
		var held: Variant = (holder as Node).get("state")
		var state: MatchState = held as MatchState if held is MatchState else null
		if state != null and state.best_of >= 3:
			var after := MatchState.new()
			after.best_of = state.best_of
			after.wins = state.wins.duplicate()
			after.draws = state.draws
			# Before `duel_finished` the match has not recorded this duel.
			if after.duels_played() < config.record_game: after.record(winner_id)
			if after.is_over():
				duel["match"] = "tied" if after.winner() < 0 else ("won" if after.winner() == pid else "lost")
	return duel


## Whether [param node]'s script is the one at [param path], or extends
## it: a screen known by its file, never by its class (hwhole-1).
static func is_a(node: Object, path: String) -> bool:
	if node == null: return false
	var script: Variant = node.get_script()
	while script is Script:
		if (script as Script).resource_path == path: return true
		script = (script as Script).get_base_script()
	return false


## The nearest parent of [param screen] whose script is at [param path]
## ([method is_a]), or null.
static func _held_by(screen: Node, path: String) -> Node:
	var up := screen.get_parent()
	while up != null:
		if is_a(up, path): return up
		up = up.get_parent()
	return null


## A LAN seat's name as its player chose it (hprof-6): the host shows every
## guest as "Bob (Guest 7)", the number its connection's, new at each
## visit — the number goes; a guest with no name ("Guest 4", "Guest host")
## is "Guest". A name at the table holds no brackets
## ([method SgProtocol.nickname]), so nothing else is cut.
static func lan_name(shown: String) -> String:
	if shown == "Guest host" or RegEx.create_from_string("^Guest \\d+$").search(shown) != null:
		return "Guest"
	var tail := RegEx.create_from_string("^(.+) \\(Guest \\d+\\)$").search(shown)
	return tail.get_string(1) if tail != null else shown


## A LAN duel's own key: its table's room and the host's record of this
## very game — the same at a seat taken up again with a recovery code, new
## for the table's next game; "" when the host keeps no record (hprof-11).
static func _lan_key(screen: Node) -> String:
	var room: Variant = screen.get("_room")
	if not room is Dictionary: return ""
	var table := str((room as Dictionary).get("id", ""))
	var record := str((room as Dictionary).get("mpn", ""))
	return "lan:%s:%s" % [table, record] if table != "" and record != "" else ""


## The LAN host's own recording of [param screen]'s table, its file name
## (hprof-7): the lobby that hosts the table keeps its match, whose public
## record it is. "" at a seat of another's table.
static func _hosted_recording(screen: Node) -> String:
	var room: Variant = screen.get("_room")
	var lobby := _held_by(screen, LOBBY)
	if not room is Dictionary or lobby == null: return ""
	var service: Variant = lobby.get("service")
	if not is_instance_valid(service): return ""
	var rooms: Variant = (service as Object).get("_rooms")
	if not rooms is Dictionary: return ""
	var table: Variant = (rooms as Dictionary).get(str((room as Dictionary).get("id", "")))
	if not table is Dictionary or not is_instance_valid((table as Dictionary).get("match")): return ""
	var archive: Variant = ((table as Dictionary)["match"] as Object).get("public_archive")
	if not archive is MpnArchive or (archive as MpnArchive).path == "": return ""
	return (archive as MpnArchive).path.get_file()


# --------------------------------------------------- the older recordings --

## The recordings of the folder (the game's own, [method
## MpnArchive.is_recorded_name]) with a seat named exactly [param name],
## oldest first: `{rec, seat, them, at, result}`, `result` from that seat's
## side ("left" when the recording has none). Read from each file's first
## and last lines ([method MpnMatch.peek]).
static func older_duels(name: String, directory := "") -> Array:
	var out: Array = []
	var wanted := PlayerProfiles.clean(name)
	if wanted == "": return out
	var paths := MpnArchive.files(directory)
	paths.reverse()
	for path in paths:
		if not MpnArchive.is_recorded_name(path.get_file()): continue
		var said := MpnMatch.peek(path)
		var players: Array = said["players"]
		var seat := -1
		for pid in 2:
			if PlayerProfiles.clean(String(players[pid])) == wanted: seat = pid if seat < 0 else 2
		if seat < 0 or seat > 1: continue
		var result := String(said["result"])
		var words := "left"
		if result == "1/2-1/2": words = "drawn"
		elif result == "1-0" or result == "0-1": words = "won" if (result == "1-0") == (seat == 0) else "lost"
		out.append({"rec": path.get_file(), "seat": seat, "them": String(players[1 - seat]),
			"at": String(said["started"]), "result": words})
	return out


## Count [param found] ([method older_duels]) for [param id], "From
## recordings", each once; the offer is not made again. How many counted:
## none when the book could not be written (the bug campaign of 2026-12-22,
## bink-4), and the offer is then still to make.
static func take_older(id: String, found: Array) -> int:
	var read := _changing()
	var book := _mine(read, id)
	var have := {}
	for row in book["games"]: have[String(row["rec"])] = true
	var taken := 0
	for row in found:
		if have.has(String(row["rec"])): continue
		add(book, {"at": row["at"], "kind": "recorded", "them": row["them"], "result": row["result"],
			"rec": row["rec"]})
		taken += 1
	book["seeded"] = int(book["seeded"]) + taken
	book["older"] = "asked"
	return taken if _write(read) else 0


## The older recordings were offered to [param id] (whatever the answer).
static func mark_older_asked(id: String) -> bool:
	var read := _changing()
	_mine(read, id)["older"] = "asked"
	return _write(read)
