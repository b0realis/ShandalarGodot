extends RefCounted
## THE REPORT BUNDLE (campaign 2026-12-18, Feature Ledger builder-073) — one
## game of a Deck Lab run, packed so that somebody else can play it again on
## their own machine: `--bundle` writes one beside each game log `--record`
## keeps, `--replay-bundle PATH` plays it again and says whether it went the
## same way. Preloaded by DeckLab/simulate.gd as `LabBundle` (no class_name,
## as [CardCensus]); the run's half — which games, when, the replay itself —
## is there, under THE REPORT BUNDLE.
##
## ONE .zip A GAME, flat, with fixed member names ([constant LIMITS]):
##   bundle.json  everything about the game — the seed, both decks' names,
##                the seat each sat in, both pilots and every knob of their
##                AI profiles, the rules (the preset, the overrides and
##                every fork's value), lives, ante, names, mulligan, match
##                length, the game version, its commit, the Godot version,
##                the packs in force with a content hash each, the stamp
##                of the scripts the run compiled, the outcome and the
##                stall or failure reason, where the game stood when it
##                ended (turn, step, life, hands, the battlefield, the
##                stack, the last lines of the log), the command lines that
##                play it again, and a SHA-256 of every other member
##   deck_a.deck  deck A of the run, as the game writes a deck
##   deck_b.deck  deck B
##   game.log     the run's own game log (the `--record` file, header and all)
##   game.mpn     the game's MPN record (the version the game writes), from a second play of
##                the game, kept only when that play's log is the run's own
##   README.txt   how to play it again, in words
## A ZIP and not a folder: one file to attach to a report or send, and the
## replay reads its members in memory — nothing is unpacked, so no name in
## it can reach a path outside. An unzipped bundle (a folder holding
## bundle.json) is read the same way: those fixed names inside it and no
## other file, and never through a symbolic link ([method _read_folder]).
##
## A BUNDLE IS UNTRUSTED INPUT. The zip's own list of files is walked before
## the reader opens it (the size each member unpacks to, one list, no zip64),
## only the fixed names are read and each within its limit, bundle.json is
## checked field by field, the settings are put through the Lab's own
## command-line parser, the decks through [DeckList]'s strict parse, and
## nothing in a bundle is ever run: no script, no path, no command.

const FORMAT := "shandalar-deck-lab-bundle"
const FORMAT_VERSION := 1
const MANIFEST := "bundle.json"
const README := "README.txt"
const DECK_A := "deck_a.deck"
const DECK_B := "deck_b.deck"
const LOG := "game.log"
const MPN := "game.mpn"
const EXTENSION := ".zip"
const PART := ".part"
const MIB := 1024 * 1024

## The members a bundle may hold, and the most bytes each may unpack to.
## A game log is about a megabyte (DeckLab/README.md); a stalled game's runs
## to the stall guard and is the longest kind, hence the room.
const LIMITS := {
	MANIFEST: 4 * MIB,
	README: 256 * 1024,
	DECK_A: 1 * MIB,
	DECK_B: 1 * MIB,
	LOG: 64 * MIB,
	MPN: 32 * MIB,
}
## The bundle file itself, on disk.
const MAX_FILE := 64 * MIB
## Entries in its list of files, known names or not.
const MAX_ENTRIES := 64
## How many of the log's last lines `stood.last_lines` keeps.
const LAST_LINES := 40
## [method AiPlayer.play_out]'s own guard: a game that has not ended after
## this many rounds of the two seats acting is a stall.
const MAX_STEPS := 20000
## The most errors a bundle quotes (it counts them all).
const ERRORS_QUOTED := 5
## The highest seed a game may carry (simulate.gd's SEED_CEILING: JSON
## numbers are doubles).
const SEED_CEILING := 1 << 53

## The outcomes a bundle can name: the four of a game log, and a game that
## was in play when its process stopped (a crash bundle has no log).
const OUTCOMES := ["a_won", "a_lost", "drawn", "stalled", "in_play"]
## What `stall` says of a game that did not end.
const STALL_IDLE := "idle"
const STALL_STEPS := "steps"


# ------------------------------------------------------------- the deck --

## A deck as this project's `.deck` text — the shape the Deck Builder writes
## (game/deck_builder/deck_model.gd `to_text`: `# requires-pack:` lines,
## `name:`, `N Card` lines, a blank line, `SB: N Card` lines) — in the exact
## order of [param cards]: consecutive copies are one line, so
## [method DeckList.parse] gives back the same array, and a library shuffled
## by the same seed is the same library.
static func deck_text(deck_name: String, cards: Array, sideboard: Array, packs: Array) -> String:
	var lines := PackedStringArray(["# Written by the Deck Lab into a report bundle: the exact list the game played."])
	for pack_id in packs:
		lines.append("%s %s" % [DeckList.REQUIRED_PACK_PREFIX, String(pack_id)])
	lines.append("name: %s" % _one_line(deck_name))
	lines.append_array(_runs(cards, ""))
	if not sideboard.is_empty():
		lines.append("")
		lines.append_array(_runs(sideboard, "SB: "))
	return "\n".join(lines) + "\n"


static func _runs(pile: Array, prefix: String) -> PackedStringArray:
	var out := PackedStringArray()
	var i := 0
	while i < pile.size():
		var card_name := String(pile[i])
		var count := 1
		while i + count < pile.size() and String(pile[i + count]) == card_name \
				and count < DeckList.MAX_COUNT:
			count += 1
		out.append("%s%d %s" % [prefix, count, card_name])
		i += count
	return out


static func _one_line(text: String) -> String:
	return text.replace("\r", " ").replace("\n", " ").strip_edges()


# ------------------------------------------------------------- the play --

## [method AiPlayer.play_out], move for move — the same seats asked in the
## same order, so a seeded game is the same game (the run's fingerprint and
## this replay's agree; tests/tools/test_c1218o_olab_bundle.gd pins it) —
## which also says WHY a game did not end: [constant STALL_IDLE] when
## neither seat had anything to do, [constant STALL_STEPS] when the guard
## ran out. It says it in the result rather than with `push_error`: the
## replay is the report, not a failure of its own.
## [method DecisionExport.play_out] is the same loop for the same reason.
static func play_out(game: MtgGame, ai0: AiPlayer, ai1: AiPlayer, max_steps := MAX_STEPS) -> Dictionary:
	for i in max_steps:
		if game.game_over:
			return {"finished": true, "stall": "", "steps": i}
		if ai0.act(game) == "" and ai1.act(game) == "" and not game.game_over:
			return {"finished": false, "stall": STALL_IDLE, "steps": i + 1}
	return {"finished": game.game_over, "stall": "" if game.game_over else STALL_STEPS,
		"steps": max_steps}


## Every knob of [param profile] — its script variables of a plain type —
## so a bundle names the pilot it was played by, whatever its preset says
## tomorrow.
static func knobs_of(profile: AiProfile) -> Dictionary:
	var out := {}
	if profile == null:
		return out
	for property in profile.get_property_list():
		if not (int(property.get("usage", 0)) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var value: Variant = profile.get(String(property.name))
		if value is bool or value is int or value is float or value is String:
			out[String(property.name)] = value
	return out


## Every rules fork the game played under, by key.
static func forks_of(rules: RulesOptions) -> Dictionary:
	var out := {}
	for fork in RulesOptions.FORKS:
		out[String(fork["key"])] = rules.get_fork(String(fork["key"]))
	return out


## WHERE THE GAME STOOD when it ended or stopped: the turn and step, whose
## turn and who had priority, each seat's life, hand, library and graveyard
## counts and battlefield (tapped and face-down marked), the stack (top
## first) and the log's last lines. A report of a computer-against-computer
## game for the person fixing it, so every card is named.
static func where_it_stood(game: MtgGame) -> Dictionary:
	var seats: Array = []
	for player in game.players:
		var hand: Array = []
		for card in player.hand:
			hand.append(_card_words(card))
		var field: Array = []
		for card in player.battlefield:
			field.append(_card_words(card))
		seats.append({"name": player.player_name, "life": player.life, "hand": hand,
			"library": player.library.size(), "graveyard": player.graveyard.size(),
			"battlefield": field})
	var stack: Array = []
	for i in range(game.stack.size() - 1, -1, -1):
		var item: StackItem = game.stack[i]
		var what := String(item.description)
		if what == "" and item.card != null and item.card.data != null:
			what = item.card.data.card_name
		stack.append({"what": what, "controller": _seat_name(game, item.controller)})
	var lines: PackedStringArray = game.log_lines
	var tail: Array = []
	for i in range(maxi(0, lines.size() - LAST_LINES), lines.size()):
		tail.append(lines[i])
	return {"turn": game.turn_number, "step": Mtg.step_name(game.current_step()),
		"active": _seat_name(game, game.active_player),
		"priority": _seat_name(game, game.priority_player),
		"game_over": game.game_over, "seats": seats, "stack": stack, "last_lines": tail}


static func _card_words(card: CardInstance) -> String:
	var words := card.data.card_name if card.data != null else "a card"
	if card.face_down:
		words += " (face down)"
	if card.tapped:
		words += " (tapped)"
	return words


static func _seat_name(game: MtgGame, pid: int) -> String:
	if pid >= 0 and pid < game.players.size():
		return game.players[pid].player_name
	return ""


## The bundle's one sentence on why it was made — the outcome in words, and
## for a stall, why the game did not end.
static func reason_text(outcome: String, stall: String, stood: Dictionary, deck_a: String,
		max_steps := MAX_STEPS) -> String:
	var at := "%s of turn %d" % [String(stood.get("step", "?")), int(stood.get("turn", 0))]
	match outcome:
		"stalled":
			if stall == STALL_IDLE:
				return "The game did not end: neither computer had anything to do at %s." % at
			if stall == STALL_STEPS:
				return "The game did not end: the stall guard stopped it at %s, after %s rounds of the computers' moves." % [
					at, LabConsole.commas(max_steps)]
			return "The game did not end (it stopped at %s)." % at
		"a_lost":
			return "%s (deck A) lost, on turn %d." % [deck_a, int(stood.get("turn", 0))]
		"a_won":
			return "%s (deck A) won, on turn %d." % [deck_a, int(stood.get("turn", 0))]
		"drawn":
			return "The game was a draw, on turn %d." % int(stood.get("turn", 0))
	return ""


# -------------------------------------------------------- the MPN record --

## The headers of a Lab game's MPN record: the keys MpnArchive.metadata
## (game/records/mpn_archive.gd) writes for a recorded duel, with `Mode`
## `deck-lab` — written here because the Lab reaches no game/ screen code,
## and pinned key for key to that function by the bundle's test. `Match` is
## made from [param match_key], the MATCH's (the bug-fix campaign
## 2026-12-18, hrec-6: it was each duel's file name, so the duels of one
## match never grouped): every duel of one match and every replay of it
## share it. [param match_started], when given, is when this play of the
## match began (its first duel); else this game's start.
static func mpn_headers(game: MtgGame, match_key: String, game_number: int, format: String,
		match_started := "") -> Dictionary:
	var rules := {}
	for key in RulesOptions.IMPLEMENTED:
		rules[key] = game.rules.get_fork(key)
	var started := Time.get_datetime_string_from_system(true) + "Z"
	var out := {"Notation": MpnCodec.VERSION, "Visibility": "public", "Coverage": MpnCodec.COVERAGE,
		"Started": started, "MatchStarted": match_started if match_started != "" else started,
		"Match": match_key.md5_text().substr(0, 24),
		"Game": maxi(1, game_number),
		"Player.P1": game.players[0].player_name, "Player.P2": game.players[1].player_name,
		"RulesProfile": RulesOptions.preset_label(game.rules.preset()), "RulesOptions": rules,
		"CardPool": Array(CardRegistry.active_set_order()), "Mode": "deck-lab",
		"Recorder": "ShandalarGodot/" + String(ProjectSettings.get_setting("application/config/version", "unknown")),
		"Comments": []}
	out["X.ShandalarGodot.Mulligan"] = "1997" if game.mulligan_rule == MtgGame.MULLIGAN_1997 else "paris"
	if game.turn_number == 0:
		out["X.ShandalarGodot.StartingLife"] = [game.players[0].life, game.players[1].life]
	out["X.ShandalarGodot.Ante"] = game.ante_enabled
	if format != "":
		out["Format"] = format
	return out


## One game WATCHED for its bundle: the MPN record as the recorder tells it
## (engine/records/mpn_recorder.gd, Node-free), and the engine's errors while
## it plays. Built only for a game played again alone on the main thread —
## the recorder registers itself in [member Subgame.watchers], a static
## list, which the Lab's worker threads must not share (CONTRIBUTING.md,
## no new static mutable state) — and [method finish]ed before the next.
class Watch extends RefCounted:
	var recorder: MpnRecorder = null
	var lines := PackedStringArray()
	var serial := 0
	var bytes := 0
	var stopped := ""
	var errors: ErrorWatch = null

	func _init(game: MtgGame, headers: Dictionary) -> void:
		var head := MpnCodec.header_text(headers)
		lines.append(head)
		bytes = head.to_utf8_buffer().size()
		errors = ErrorWatch.new()
		OS.add_logger(errors)
		recorder = MpnRecorder.new(game)
		recorder.seat_names = [headers.get("Player.P1", ""), headers.get("Player.P2", "")]
		recorder.recorded.connect(_record)
		recorder.observe()

	func _record(kind: String, data: Dictionary) -> void:
		if stopped != "":
			return
		var body := data
		if kind == "result":
			body = data.duplicate(true)
			body["ended"] = Time.get_datetime_string_from_system(true) + "Z"
		# Two events short of the limit (the bug-fix campaign 2026-12-18,
		# hrec-2): the comment and the `close` [method finish] adds to a
		# record that stopped must fit within it, as 4,096 bytes are kept
		# for them below — at 100,002 events Past Games could not open it.
		if serial >= MpnCodec.MAX_RECORDS - 2:
			stopped = "the record stopped at the format's event limit"
			return
		var line := MpnCodec.record_text(serial + 1, kind, body)
		var size := line.to_utf8_buffer().size()
		if bytes + size > MpnCodec.MAX_BYTES - 4096:
			stopped = "the record stopped at 32 MiB"
			return
		serial += 1
		bytes += size
		lines.append(line)

	## Stop watching. A game that did not end gets a comment saying why and
	## an explicit `close` (spec §6: never an invented result).
	func finish(ended: bool, why: String) -> void:
		if errors != null:
			OS.remove_logger(errors)
		if recorder != null:
			if recorder.recorded.is_connected(_record):
				recorder.recorded.disconnect(_record)
			recorder.detach()
			recorder = null
		var closing := "recording-stopped"
		if stopped != "":
			why = "The record is cut short: %s." % stopped
		if not ended or stopped != "":
			if why != "":
				serial += 1
				lines.append(MpnCodec.record_text(serial, "comment", {"text": why}))
			serial += 1
			lines.append(MpnCodec.record_text(serial, "close", {"reason": closing}))

	func text() -> String:
		return "".join(lines)


## The engine's errors and warnings while a bundled game is played again,
## counted, with the first few quoted. Thread-safe as Godot asks of a
## [Logger], though the replay is the only game playing.
class ErrorWatch extends Logger:
	var _lock := Mutex.new()
	var count := 0
	var warnings := 0
	var first: Array = []

	func _log_error(function: String, file: String, line: int, code: String,
			rationale: String, _editor_notify: bool, error_type: int,
			_script_backtraces: Array[ScriptBacktrace]) -> void:
		_lock.lock()
		if error_type == ERROR_TYPE_WARNING:
			warnings += 1
		else:
			count += 1
			if first.size() < ERRORS_QUOTED:
				first.append("%s (%s:%d in %s)" % [rationale if rationale != "" else code,
					file, line, function])
		_lock.unlock()

	func summary() -> Dictionary:
		_lock.lock()
		var out := {"count": count, "warnings": warnings, "first": first.duplicate()}
		_lock.unlock()
		return out


## The longest a quoted error of a run's game may be ([GameErrors]): it goes
## into a game log's `#` header and results.json, one line each.
const ERROR_TEXT_MAX := 300


## THE ENGINE'S ERRORS DURING A RUN, GAME BY GAME (`--record errors`, campaign
## 2026-12-20; the owner: "yes we should have this!"). A [Logger] hears every
## error of the process, and Godot calls it ON THE THREAD THAT RAISED THE ERROR
## (measured on 4.7.2: a push_error, a SCRIPT ERROR, a failed assert and an
## engine C++ error raised in four WorkerThreadPool threads each arrived with
## that thread's `OS.get_thread_caller_id()`). So the thread that plays a game
## opens a slot for it before the game is set up ([method open]) and closes it
## when the game is over ([method close]): an error is counted to the slot open
## on the thread it was raised on, and to no other game. An error on a thread
## that plays no game (the main thread between games, a loader) is no game's
## and is dropped. Warnings are not errors, as [ErrorWatch] counts them.
##
## ONE MUTEX over all of it, held for a few lines; nothing static. A thread's
## slots are a stack (innermost last), so a game played inside another on the
## same thread (a pool that ran another task while one waited) is its own.
## THE CAP: a slot keeps a count and the first [constant ERRORS_QUOTED]
## errors, each one line of at most [constant ERROR_TEXT_MAX] characters, and
## a thread holds at most [constant OPEN_MAX] slots — a game cut short by a
## script error before it closed its slot is dropped oldest first — so a run
## keeps at most threads × OPEN_MAX × ERRORS_QUOTED lines, whatever it raises.
class GameErrors extends Logger:
	const OPEN_MAX := 4
	var _lock := Mutex.new()
	## Thread caller id -> its open slots' tokens, innermost last.
	var _open := {}
	## Token -> `{count, first}`.
	var _slots := {}
	var _next := 0

	## Open a slot for the game this thread is about to play; its token.
	func open() -> int:
		var thread := OS.get_thread_caller_id()
		_lock.lock()
		_next += 1
		var token := _next
		_slots[token] = {"count": 0, "first": []}
		var stack: Array = _open.get(thread, [])
		stack.append(token)
		while stack.size() > OPEN_MAX:
			_slots.erase(stack.pop_front())
		_open[thread] = stack
		_lock.unlock()
		return token

	## Close [param token]'s slot: what its game raised, `{count, first}`.
	func close(token: int) -> Dictionary:
		var thread := OS.get_thread_caller_id()
		_lock.lock()
		var stack: Array = _open.get(thread, [])
		stack.erase(token)
		if stack.is_empty():
			_open.erase(thread)
		var slot: Dictionary = _slots.get(token, {"count": 0, "first": []})
		_slots.erase(token)
		_lock.unlock()
		return slot

	## How many slots stand open, every thread's (for a test of the cap).
	func open_count() -> int:
		_lock.lock()
		var n := _slots.size()
		_lock.unlock()
		return n

	func _log_error(function: String, file: String, line: int, code: String,
			rationale: String, _editor_notify: bool, error_type: int,
			_script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		var thread := OS.get_thread_caller_id()
		_lock.lock()
		var stack: Array = _open.get(thread, [])
		if not stack.is_empty() and _slots.has(stack.back()):
			var slot: Dictionary = _slots[stack.back()]
			slot["count"] = int(slot["count"]) + 1
			if (slot["first"] as Array).size() < ERRORS_QUOTED:
				(slot["first"] as Array).append(error_line(function, file, line,
					rationale if rationale != "" else code))
		_lock.unlock()

	## One error, quoted on one line within [constant ERROR_TEXT_MAX].
	static func error_line(function: String, file: String, line: int, what: String) -> String:
		var text := "%s (%s:%d in %s)" % [what, file, line, function]
		text = text.replace("\r", " ").replace("\n", " ").replace("\t", " ")
		if text.length() > ERROR_TEXT_MAX:
			text = text.left(ERROR_TEXT_MAX - 3) + "..."
		return text


# ---------------------------------------------------------- the files --

## Write a bundle: [param members] maps the fixed names to their text or
## bytes. Whole or not at all — written beside as `.part`, then renamed —
## so a bundle that is there is one that can be read. Returns "" or why not.
static func write(path: String, members: Dictionary) -> String:
	for member in members:
		if not LIMITS.has(member):
			return "%s is not a member of a bundle" % member
		if _bytes_of(members[member]).size() > int(LIMITS[member]):
			return "%s is larger than a bundle may hold" % member
	var part := path + PART
	var zip := ZIPPacker.new()
	if zip.open(part) != OK:
		return "cannot write %s" % part.get_file()
	var ok := true
	for member in [README, MANIFEST, DECK_A, DECK_B, LOG, MPN]:
		if not members.has(member):
			continue
		ok = ok and zip.start_file(member) == OK
		ok = ok and zip.write_file(_bytes_of(members[member])) == OK
		ok = ok and zip.close_file() == OK
	ok = zip.close() == OK and ok
	if not ok:
		DirAccess.remove_absolute(part)
		return "cannot write %s" % part.get_file()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	if DirAccess.rename_absolute(part, path) != OK:
		DirAccess.remove_absolute(part)
		return "cannot write %s" % path.get_file()
	return ""


static func _bytes_of(value: Variant) -> PackedByteArray:
	if value is PackedByteArray:
		return value
	return String(value).to_utf8_buffer()


static func sha256(bytes: PackedByteArray) -> String:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return hashing.finish().hex_encode()


## READ A BUNDLE — a `.zip`, or a folder that holds `bundle.json` — as
## `{"files": {name: PackedByteArray}}`, or `{"error": why}`. Only the
## names of [constant LIMITS] are read, each within its limit; anything else
## a bundle holds is never opened.
static func read(path: String) -> Dictionary:
	if path.strip_edges() == "":
		return {"error": "no bundle named"}
	if DirAccess.dir_exists_absolute(path):
		return _read_folder(path)
	if not FileAccess.file_exists(path):
		return {"error": "there is no bundle at '%s'" % path}
	var sizes := zip_sizes(path)
	if sizes.has("error"):
		return sizes
	var entries: Dictionary = sizes["entries"]
	if not entries.has(MANIFEST):
		return {"error": "'%s' is not a Deck Lab bundle: it holds no %s" % [path.get_file(), MANIFEST]}
	var reader := ZIPReader.new()
	if reader.open(path) != OK:
		return {"error": "'%s' is not a zip that can be read" % path.get_file()}
	var files := {}
	for member in entries:
		var bytes := reader.read_file(String(member))
		if bytes.size() != int(entries[member]):
			reader.close()
			return {"error": "'%s': %s cannot be read whole" % [path.get_file(), member]}
		files[String(member)] = bytes
	reader.close()
	return {"files": files}


## An unzipped bundle: the fixed names in [param path], each a file of the
## folder's own. A SYMBOLIC LINK IS NEVER FOLLOWED (the bug-fix campaign
## 2026-12-18, hrec-3: a member linked to a file outside the folder was
## read, and a deck's refusal quoted its lines): a member that is a link,
## whatever it points at, is refused by its name before any member is
## read, so nothing of what it names is read or said. A member that is
## not a file (a FIFO, a device) is refused too, without waiting on it:
## [FileAccess] opens regular files only.
static func _read_folder(path: String) -> Dictionary:
	var dir := DirAccess.open(path)
	if dir == null:
		return {"error": "the folder '%s' cannot be opened" % path}
	for member in LIMITS:
		if dir.is_link(String(member)):
			return {"error": "%s in '%s' is a link to another file: a bundle's files are its own, and no link is followed" % [member, path]}
	if not dir.file_exists(MANIFEST):
		return {"error": "the folder '%s' is not a Deck Lab bundle: it holds no %s" % [path, MANIFEST]}
	var files := {}
	for member in LIMITS:
		if not dir.file_exists(String(member)):
			continue
		var file := FileAccess.open(path.path_join(String(member)), FileAccess.READ)
		if file == null:
			return {"error": "cannot read %s in '%s' (it is not a file)" % [member, path]}
		if file.get_length() > int(LIMITS[member]):
			return {"error": "%s in '%s' is larger than a bundle may hold" % [member, path]}
		files[String(member)] = file.get_buffer(file.get_length())
	return {"files": files}


## THE ZIP'S OWN LIST OF FILES, walked before any reader opens it (the rule
## of [method PortalPack.bounded_zip]: [ZIPReader] allocates whatever size
## an entry declares): one end record that reaches the file's end, no
## second list and no zip64 ([method PortalPack.one_list]), at most
## [constant MAX_ENTRIES] entries, every known name once and within its
## limit. `{"entries": {name: size}}` for the known names, or `{"error"}`.
static func zip_sizes(path: String) -> Dictionary:
	var shown := path.get_file()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"error": "'%s' cannot be opened" % shown}
	var length := file.get_length()
	if length > MAX_FILE:
		return {"error": "'%s' is larger than a bundle may be (64 MiB)" % shown}
	if length < 22:
		return {"error": "'%s' is not a whole zip" % shown}
	var tail_size := mini(65557, length)
	file.seek(length - tail_size)
	var tail := file.get_buffer(tail_size)
	var end := tail.size() - 22
	while end >= 0:
		if tail.decode_u32(end) == 0x06054b50 and end + 22 + tail.decode_u16(end + 20) == tail.size():
			break
		end -= 1
	if end < 0 or tail.decode_u16(end + 4) != 0 or tail.decode_u16(end + 6) != 0:
		return {"error": "'%s' is not a whole zip" % shown}
	if not PortalPack.one_list(file, tail, end):
		return {"error": "'%s' holds a second list of files (a zip64 or a damaged zip)" % shown}
	var count := tail.decode_u16(end + 10)
	if count > MAX_ENTRIES or count != tail.decode_u16(end + 8):
		return {"error": "'%s' holds more files than a bundle does" % shown}
	var directory_end := length - tail_size + end
	var offset := tail.decode_u32(end + 16)
	if offset + tail.decode_u32(end + 12) != directory_end:
		return {"error": "'%s' is a damaged zip" % shown}
	file.seek(offset)
	var entries := {}
	for n in count:
		if file.get_position() + 46 > directory_end:
			return {"error": "'%s' is a damaged zip" % shown}
		var header := file.get_buffer(46)
		if header.size() != 46 or header.decode_u32(0) != 0x02014b50 or header.decode_u16(34) != 0:
			return {"error": "'%s' is a damaged zip" % shown}
		var unpacked := header.decode_u32(24)
		var name_length := header.decode_u16(28)
		if file.get_position() + name_length > directory_end:
			return {"error": "'%s' is a damaged zip" % shown}
		var name := file.get_buffer(name_length).get_string_from_utf8()
		var next := file.get_position() + header.decode_u16(30) + header.decode_u16(32)
		if next > directory_end:
			return {"error": "'%s' is a damaged zip" % shown}
		file.seek(next)
		if not LIMITS.has(name):
			continue
		if entries.has(name):
			return {"error": "'%s' holds %s twice" % [shown, name]}
		if unpacked > int(LIMITS[name]):
			return {"error": "'%s': %s is larger than a bundle may hold" % [shown, name]}
		entries[name] = unpacked
	if file.get_position() != directory_end:
		return {"error": "'%s' is a damaged zip" % shown}
	return {"entries": entries}


# ------------------------------------------------------ bundle.json --

## WHAT bundle.json MUST HOLD for a replay, field by field — "" when it does,
## or the first thing wrong. The values are checked again where they are
## used: the settings by the Lab's parser, the decks by [DeckList], the packs
## by `--packs`' own reading.
static func manifest_error(manifest: Variant) -> String:
	if not (manifest is Dictionary):
		return "%s is not a JSON object" % MANIFEST
	var m: Dictionary = manifest
	if String(m.get("format", "")) != FORMAT:
		return "%s is not a Deck Lab bundle's (its format is not %s)" % [MANIFEST, FORMAT]
	if not _whole(m.get("format_version"), 1, 1 << 30):
		return "%s has no format version" % MANIFEST
	if int(m.format_version) > FORMAT_VERSION:
		return "this bundle was made by a newer Deck Lab (bundle format %d; this one reads %d)" \
			% [int(m.format_version), FORMAT_VERSION]
	if not (m.get("game") is Dictionary) or not (m.get("decks") is Dictionary) \
			or not (m.get("pilots") is Dictionary) or not (m.get("settings") is Dictionary) \
			or not (m.get("made_by") is Dictionary):
		return "%s is missing a part (game, decks, pilots, settings or made_by)" % MANIFEST
	var game: Dictionary = m.game
	if not _whole(game.get("seed"), 0, SEED_CEILING):
		return "%s: game.seed is not a seed (a whole number from 0 to 2^53)" % MANIFEST
	if not (game.get("a_on_play") is bool):
		return "%s: game.a_on_play is not true or false" % MANIFEST
	for key in ["pair", "duel", "turns", "log_lines"]:
		if game.has(key) and not _whole(game[key], 0, 1 << 30):
			return "%s: game.%s is not a whole number" % [MANIFEST, key]
	if game.has("arm") and not _whole(game.arm, -1, 1 << 30):
		return "%s: game.arm is not a whole number" % MANIFEST
	if not _whole(game.get("duel", 0), 0, 5):
		return "%s: game.duel is not a duel of a match (0 to 5)" % MANIFEST
	if not OUTCOMES.has(String(m.get("outcome", ""))):
		return "%s: outcome is not one of %s" % [MANIFEST, ", ".join(PackedStringArray(OUTCOMES))]
	for side in ["a", "b"]:
		if not (m.decks.get(side) is Dictionary) or not (m.decks[side].get("name") is String):
			return "%s: decks.%s has no name" % [MANIFEST, side]
		if not (m.pilots.get(side) is Dictionary) or not (m.pilots[side].get("spec") is String) \
				or String(m.pilots[side].spec).length() > 2000:
			return "%s: pilots.%s has no profile" % [MANIFEST, side]
	var settings: Dictionary = m.settings
	if not (settings.get("rules") is String) or not (settings.get("rule_overrides", {}) is Dictionary):
		return "%s: settings.rules is missing" % MANIFEST
	for key in settings.get("rule_overrides", {}):
		if not (settings.rule_overrides[key] is bool) or String(key).length() > 64:
			return "%s: settings.rule_overrides holds something that is not on or off" % MANIFEST
	if settings.has("forks") and not (settings.forks is Dictionary):
		return "%s: settings.forks is not an object" % MANIFEST
	if not (settings.get("lives") is Array) or (settings.lives as Array).size() != 2:
		return "%s: settings.lives is not two lives" % MANIFEST
	for life in settings.lives:
		if not _whole(life, 1, 1 << 30):
			return "%s: settings.lives is not two lives" % MANIFEST
	if not _whole(settings.get("ante", 0), 0, 1000):
		return "%s: settings.ante is not a number of cards" % MANIFEST
	if not (settings.get("names") is Array) or (settings.names as Array).size() != 2:
		return "%s: settings.names is not two names" % MANIFEST
	for seat_name in settings.names:
		if not (seat_name is String) or String(seat_name).length() > 200:
			return "%s: settings.names is not two names" % MANIFEST
	if not (settings.get("mulligan", true) is bool) or not (settings.get("sideboard", false) is bool):
		return "%s: settings.mulligan or settings.sideboard is not true or false" % MANIFEST
	if not _whole(settings.get("best_of", 0), 0, 99):
		return "%s: settings.best_of is not a match length" % MANIFEST
	if not (settings.get("format", "") is String):
		return "%s: settings.format is not a format" % MANIFEST
	if not _whole(settings.get("max_steps", MAX_STEPS), 1, MAX_STEPS * 50):
		return "%s: settings.max_steps is out of range" % MANIFEST
	var made: Dictionary = m.made_by
	if not (made.get("packs", []) is Array):
		return "%s: made_by.packs is not a list" % MANIFEST
	for pack in made.get("packs", []):
		if not (pack is Dictionary) or not (pack.get("id") is String) \
				or not String(pack.id).begins_with("pack-") \
				or not String(pack.id).trim_prefix("pack-").is_valid_int():
			return "%s: made_by.packs names something that is not a pack id" % MANIFEST
	if made.has("sources") and not (made.sources is Dictionary):
		return "%s: made_by.sources is not an object" % MANIFEST
	if m.has("files") and not (m.files is Dictionary):
		return "%s: files is not an object" % MANIFEST
	return ""


## A JSON number that is a whole number in [low, high] (JSON gives doubles).
static func _whole(value: Variant, low: int, high: int) -> bool:
	if not (value is int or value is float):
		return false
	var number := float(value)
	return number == floorf(number) and number >= low and number <= high


## The members whose bytes are not the ones bundle.json was written with
## (`files`): a deck or a log changed after the bundle was made.
static func changed_members(manifest: Dictionary, files: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var sums: Variant = manifest.get("files", {})
	if not (sums is Dictionary):
		return out
	for member in sums:
		if not LIMITS.has(String(member)) or String(member) == MANIFEST:
			continue
		if not files.has(String(member)):
			out.append("%s (missing)" % member)
		elif sha256(files[String(member)]) != String(sums[member]):
			out.append(String(member))
	return out


## A game log's text split into its `#` header (key -> value) and the
## engine's lines after it — the `--record` file's shape.
static func log_parts(text: String) -> Dictionary:
	var header := {}
	var lines := text.split("\n")
	if lines.size() > 0 and lines[lines.size() - 1] == "":
		lines.remove_at(lines.size() - 1)
	var i := 0
	while i < lines.size() and lines[i].begins_with("# "):
		var colon := lines[i].find(": ")
		if colon > 2:
			header[lines[i].substr(2, colon - 2)] = lines[i].substr(colon + 2)
		i += 1
	return {"header": header, "lines": lines.slice(i)}


## Where two logs part: `{}` when they are the same line for line, else
## `{line, bundle, replay}` — the first line number (1-based, of the engine's
## lines) that differs and the two lines ("" past an end).
static func first_difference(was: PackedStringArray, now: PackedStringArray) -> Dictionary:
	var shorter := mini(was.size(), now.size())
	for i in shorter:
		if was[i] != now[i]:
			return {"line": i + 1, "bundle": was[i], "replay": now[i]}
	if was.size() == now.size():
		return {}
	return {"line": shorter + 1, "bundle": was[shorter] if shorter < was.size() else "",
		"replay": now[shorter] if shorter < now.size() else ""}


## The run's own command line, safe to hand to somebody else: a word that
## names a path keeps only its file name, so a bundle carries no folder of
## the machine that made it.
static func shareable_argv(argv: PackedStringArray) -> Array:
	var out: Array = []
	for word in argv:
		var text := String(word)
		if text.contains("/") or text.contains("\\"):
			text = text.replace("\\", "/").get_file()
		out.append(text)
	return out


# ---------------------------------------------------------- README.txt --

## README.txt: what the bundle is, how to play it again, what made it.
static func readme(manifest: Dictionary, file_name: String) -> String:
	var made: Dictionary = manifest.get("made_by", {})
	var replay: Dictionary = manifest.get("replay", {})
	var decks: Dictionary = manifest.get("decks", {})
	var lines := PackedStringArray([
		"Shandalar Deck Lab: one game, to play again",
		"==========================================",
		"",
		String(manifest.get("what", "")),
		"",
		"WHAT IS IN THIS BUNDLE",
		"  bundle.json   everything about the game: seed, decks, seats, pilots and",
		"                their AI settings, the rules (every switch), lives, ante,",
		"                the game and Godot versions, the card packs, where the game",
		"                stood when it ended, and how to play it again",
		"  deck_a.deck   deck A of the run: %s" % String(decks.get("a", {}).get("name", "")),
		"  deck_b.deck   deck B of the run: %s" % String(decks.get("b", {}).get("name", "")),
	])
	if bool(manifest.get("has_log", false)):
		lines.append("  game.log      the engine's own log of the game, turn by turn")
	if bool(manifest.get("has_mpn", false)):
		lines.append("  game.mpn      the game's public record (MPN), which Past Games opens")
	lines.append_array(PackedStringArray([
		"",
		"HOW TO PLAY IT AGAIN",
		"  From the game's folder (the one that holds DeckLab/):",
		"",
		"    DeckLab/deck_lab.sh --replay-bundle PATH/%s" % file_name,
		"",
		"  It plays this one game with the same seed, decks, rules and pilots and",
		"  says whether the result and the log are the same. Exit 0: the same game;",
		"  5: it went another way (it says where); 2: it cannot be played here",
		"  (a card or a pack this game does not have: it says which).",
		"",
		"  The same game as a plain command line: unzip this bundle into a folder",
		"  and put that folder's path for BUNDLE_DIR.",
		"",
		"    " + String(replay.get("plain_text", "")),
	]))
	var note := String(replay.get("note", ""))
	if note != "":
		lines.append("")
		lines.append("  " + note)
	var packs := PackedStringArray()
	for pack in made.get("packs", []):
		packs.append("%s (%s)" % [String(pack.get("id", "")), String(pack.get("name", ""))])
	var commit := String(made.get("git", ""))
	lines.append_array(PackedStringArray([
		"",
		"MADE BY",
		"  Shandalar %s%s, Godot %s" % [String(made.get("version", "")),
			"" if commit == "" else " (commit %s)" % commit.substr(0, 12), String(made.get("godot", ""))],
		"  Card packs: %s" % ("none (the base cards alone)" if packs.is_empty() else ", ".join(packs)),
		"  A bundle from another version or other card packs may play differently;",
		"  the replay says so.",
	]))
	return "\n".join(lines) + "\n"
