class_name CardRegistry
extends RefCounted
## The card database: every registered CardData, keyed by exact card name.
##
## Default cards register themselves by existing as files: [method
## ensure_loaded] scans the fixed eight [constant SET_ORDER] folders,
## instantiates each .gd card file (they all extend CardScript), calls build(),
## and stores the result. Validated numbered packs may explicitly add trusted,
## dormant scripts without allowing executable code from an archive.
## The folder name becomes CardData.set_code, so "what set is this card in"
## is answered by the filesystem — one obvious place per card, no manifest
## to keep in sync.
##
## Loading is idempotent and lazy: MtgGame.setup calls
## [method ensure_loaded] so tests and tools never need explicit init.
## Everything here is static — the registry is process-global, like
## mage-go's card registry.
##
## AND, SINCE 2026-09-30, THE GAME BUILDS IT OFF THE MAIN THREAD. The
## Meta Quest start report (0.40.52) put 4.6 of its 9.1 seconds in one
## silence: `main.gd` compiling the whole pool — 1,945 card scripts with
## the seven packs — before it drew the title. Nothing on the title reads
## a card, so the `CardPacks` autoload now starts the build on a
## [Thread] ([method load_in_background]) as soon as the packs are
## configured, the title appears while it runs, and the first screen
## that asks for a card ([method ensure_loaded], through every public
## reader) simply WAITS for the thread — joins it — instead of building.
## Every caller sees exactly what it saw before: a complete pool. What
## changed is where the seconds go: the loader's `card pool: N cards in
## M ms (background)` line lands in the log (and the Android start
## report) while the title is already up.

## name -> CardData
static var _cards: Dictionary = {}
static var _loaded: bool = false
## Cache invalidation only; never part of a portable gameplay fingerprint.
static var revision := 0

## Pack 1 is DATA-GATED, while its four trusted implementations ship
## dormant in the game. These values contain strings and JSON-like data
## only — never CardData or its Callables (see [method unload]).
static var _optional_enabled := false
static var _optional_sets: Dictionary = {}
static var _optional_membership: Dictionary = {}
static var _optional_scripts: Array = []
static var _optional_records: Array = []
static var _optional_counts: Dictionary = {}
static var _expansion_sets: Dictionary = {}
static var _expansion_scripts: Array = []
static var _expansion_records: Array = []
static var _pack_rarities: Dictionary = {}
## THE COMMUNITY CARDS ([CommunityCard]): their specs and records as plain
## data, built again on every load ([method configure_community]); the
## names that were taken (a name the pool already has is skipped).
static var _community_specs: Array = []
static var _community_records: Array = []
static var _community_names: Array[String] = []
## The same names as a set (asked once per card by sheets and filters).
static var _community_set: Dictionary = {}
static var _community_skipped: Array[String] = []
static var _community_waiting: Array[String] = []

## Root folder scanned for set subfolders.
const SETS_ROOT := "res://cards/sets"

## THE BACKGROUND BUILD ([method load_in_background]). `_thread` is the
## worker until someone joins it (a join is the first ask for a card, or
## [method unload], or [method poll]); `_loader_id` is the id of
## whichever thread is building right now — background or the caller of
## a foreground [method ensure_loaded] — and -1 when none is. Both are
## written under `_mutex`; `_loaded` is read bare on the fast path and
## flips true LAST, after the pool is complete, so a bare true always
## means a pool that is safe to read. The rule the printing index
## learnt the hard way (see [method _ensure_printings]) applied again.
static var _thread: Thread = null
static var _mutex := Mutex.new()
static var _loader_id: int = -1
## What the last build said, once it is done — `card pool: 897 cards in
## 906 ms (background)` — for the version corner and the start report.
static var _report := ""


## Load every set once per process. Safe to call repeatedly.
##
## It also builds the PRINTING INDEX up front ([method _ensure_printings]).
## That is not an optimisation: the index used to be built lazily on the
## first ask, and the first ask can come from a WORKER THREAD — City in a
## Bottle and Golgothian Sylex consult it mid-game and the Deck Lab runs
## games on a [WorkerThreadPool]. See _ensure_printings for what that cost.
static func ensure_loaded() -> void:
	if _loaded:
		return
	var me := OS.get_thread_caller_id()
	# A card that reads another card while BUILDING (the loader itself
	# asking) gets the pool so far, as it always did — never a wait on
	# its own thread.
	if _loader_id == me:
		return
	while true:
		_settle()
		_mutex.lock()
		if _loaded:
			_mutex.unlock()
			return
		if _thread == null and _loader_id == -1:
			_loader_id = me
			_mutex.unlock()
			_load_all()
			return
		# A build started on another thread between the settle and the
		# lock: settle again.
		_mutex.unlock()


## Build the pool on a [Thread] so the caller can go on — the game's
## start, from `CardPacks._ready`, and (0.60.15) the packs a campaign
## switches on as it sets out or resumes, behind its hourglass
## (`CardPacks.set_enabled_many`). Idempotent: a pool already built or
## building is left alone (false). The first [method ensure_loaded] on
## any thread waits for the build; [method poll] says when it is done
## without waiting. A pack toggle or a rescan rebuilds in the foreground
## as before, on the next ask.
static func load_in_background(allow_threads := true) -> bool:
	# The single-threaded Web template cannot start a real Thread (its
	# stub may still return OK). Never record that stub as a pending build:
	# it cannot finish, and the first card screen would wait forever.
	# A foreground build has the same complete-pool contract; false means
	# no background worker was started, not that the pool is unavailable.
	# Also keep Web's packed-file reads on its main thread: browser smoke
	# tests of the threaded 4.7.2 template with a saved skin intermittently
	# failed to open card JSON from index.pck on the background worker.
	# Native background loading and the threaded Web engine stay enabled.
	if not allow_threads or not OS.has_feature("threads") or OS.has_feature("web"):
		ensure_loaded()
		return false
	_mutex.lock()
	if _loaded or _thread != null or _loader_id != -1:
		_mutex.unlock()
		return false
	var thread := Thread.new()
	if thread.start(_load_in_thread) != OK:
		_mutex.unlock()
		return false
	_thread = thread
	# The worker's own first act is to write the same id (under the same
	# lock, so it lands after this one): a card building on the worker
	# before this line ran would otherwise read -1 and wait on itself.
	_loader_id = int(thread.get_id())
	_mutex.unlock()
	return true


## True while a build is in flight and not yet complete.
static func is_loading() -> bool:
	return not _loaded and (_thread != null or _loader_id != -1)


## True once the pool is complete — joining a finished background thread
## on the way, which costs no wait. False while it is still building; a
## poller (the title's version corner, the Android tracer) asks each
## frame and never blocks.
static func poll() -> bool:
	if not _loaded:
		return false
	_settle()
	return true


## The loader's word once it is done, "" until then.
static func pool_report() -> String:
	return _report if _loaded else ""


static func _load_in_thread() -> void:
	_mutex.lock()
	_loader_id = OS.get_thread_caller_id()
	_mutex.unlock()
	_load_all(" (background)")
	printerr(_report)


## Wait for a build in flight on another thread: join the background
## thread if there is one, and wait out a foreground build another
## thread is running. Returns at once when nothing is building.
static func _settle() -> void:
	_mutex.lock()
	var pending := _thread
	_thread = null
	_mutex.unlock()
	if pending != null:
		pending.wait_to_finish()
	var me := OS.get_thread_caller_id()
	while _loader_id != -1 and _loader_id != me:
		OS.delay_msec(1)


## The build itself, on whichever thread owns `_loader_id`. `_loaded`
## flips true LAST and `_loader_id` clears after it: a waiter spinning on
## either sees a complete pool, and a report that is already written.
static func _load_all(how := "") -> void:
	var started := Time.get_ticks_msec()
	# The pool a reconfiguration set aside goes first, here, on the
	# build's own thread ([method _drop_pool]).
	_free_retired()
	_ensure_printings()
	# The eight known folders, not every directory someone happens to add
	# under cards/sets. Numbered packs are configured explicitly below.
	for code in SET_ORDER:
		_load_set_at(SETS_ROOT, code)
	if _optional_enabled:
		for spec in _optional_scripts:
			_load_optional_script(spec)
	for spec in _expansion_scripts:
		_load_optional_script(spec)
	_load_community()
	_report = "card pool: %d cards in %d ms%s" % [
		_cards.size(), Time.get_ticks_msec() - started, how]
	_loaded = true
	_loader_id = -1


## DROP EVERY CARD BEFORE THE PROCESS ENDS — and the reason is a crash.
##
## Every headless run of this project used to end in SIGABRT (exit 134,
## `double free or corruption` / `corrupted size vs. prev_size`), and the
## windowed game aborted the same way on Exit. It was written off for
## weeks as the Compatibility renderer's GL teardown. It was not: a
## headless process has no GL, and a bisect (2026-09-02) showed an empty
## script exits 0, `MtgGame.new()` exits 0, and the first `get_card()`
## turns the exit into an abort. What corrupts the heap is THIS
## dictionary being destroyed during static-variable teardown, after the
## card scripts whose lambdas its [CardData]s hold Callables into have
## already been unloaded. Clearing it while the scripts are still alive
## is the whole fix.
##
## Called once, at the end of the process, by the `Lifecycle` autoload
## (`game/lifecycle.gd`) as the tree finalises — which covers the game,
## the test runner and every `extends SceneTree` tool without any of
## them having to remember. Safe to call twice, and [method ensure_loaded]
## rebuilds after it, so a test may call it too.
##
## THE RULE THIS IMPLIES FOR EVERY OTHER `static var`: none may hold a
## [CardData] (or a [CardInstance], or anything else carrying a card's
## Callables), because it would outlive this clear and abort the same
## way. The second review of 2026-09-02 found exactly one that did —
## `DeckFilter`'s facts table, keyed by the card objects — and every
## run that had opened the Deck Builder was still exiting 134 for it.
## Key such a cache by name or instance id, or clear it from `Lifecycle`.
static func unload() -> void:
	_drop_pool()
	_free_retired()


## THE OLD POOL IS LET GO BY THE NEXT BUILD (smoothness campaign
## 2026-12-01, F2): freeing 3,684 cards took 42 to 51 ms of every pack
## switch on the drawing thread, before the hourglass could show. A
## reconfiguration ([method configure_optional_pack] and its siblings) now
## only sets the old tables aside here, and the build that follows —
## on its thread, [method load_in_background] — frees them first
## ([method _load_all]); [method unload] (the process end, a test) frees
## them at once, as it always freed the pool. Plain Dictionaries whose
## [CardData] are owned by nothing else; never read again.
static var _retired: Array = []


## Everything [method unload] did, except that the tables are set aside
## in [member _retired] rather than cleared in place.
static func _drop_pool() -> void:
	# A build in flight finishes first: it must not write into a pool
	# that is being cleared, and a [Thread] must be joined before it goes.
	_settle()
	revision += 1
	_report = ""
	_retired.append_array([_cards, _original_set, _artists, _rarities, _pack_rarities])
	_cards = {}
	_original_set = {}
	_artists = {}
	_rarities = {}
	_pack_rarities = {}
	_loaded = false
	_printings_loaded = false
	ProxyCard.unload()


## Free what [method _drop_pool] set aside, on the thread that calls it.
static func _free_retired() -> void:
	for table: Dictionary in _retired:
		table.clear()
	_retired.clear()


## The card-script names a raw directory listing stands for — deduped,
## in listing order, each one the path [method load] wants.
##
## A CHECKOUT and an EXPORTED BUILD do not list the same names for the
## same card. A checkout has `terror.gd` (and a `terror.gd.uid` sidecar);
## a `.pck` has `terror.gdc` AND `terror.gd.remap` and **no `terror.gd`
## at all** — Godot compiles every script into the pack and leaves the
## remap behind to redirect `load("res://cards/sets/2ed/terror.gd")`.
## Loading is therefore unaffected; only the LISTING changes, and a
## filter of `ends_with(".gd")` matches neither exported name.
##
## That is not a hypothetical: the first exported build (2026-09-03) ran
## with an EMPTY POOL. Every deck read as all-proxy and refused to start
## a duel, and the Deck Builder showed no cards — the registry had
## scanned all eight set folders and registered nothing.
static func card_files_in(entries: PackedStringArray) -> PackedStringArray:
	var seen := {}
	var out := PackedStringArray()
	for entry in entries:
		var name := entry
		if name.ends_with(".remap"):
			name = name.trim_suffix(".remap")
		elif name.ends_with(".gdc"):
			name = name.trim_suffix(".gdc") + ".gd"
		# `_shared.gd` is a helper, `terror.gd.uid` is a sidecar.
		if not name.ends_with(".gd") or name.begins_with("_"):
			continue
		if seen.has(name):
			continue
		seen[name] = true
		out.append(name)
	return out


## Load one set folder (e.g. "limited"): every card script inside is one
## card — see [method card_files_in] for what "card script" means in an
## exported build.
static func _load_set(set_code: String) -> void:
	_load_set_at(SETS_ROOT, set_code)


static func _load_set_at(root_path: String, set_code: String) -> void:
	var dir_path := "%s/%s" % [root_path, set_code]
	var dir := DirAccess.open(dir_path)
	if dir == null:
		push_error("CardRegistry: cannot open set folder %s" % dir_path)
		return
	dir.list_dir_begin()
	var entries := PackedStringArray()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir():
			entries.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	var files := card_files_in(entries)
	# A set folder with no cards in it is never a real state: it means the
	# listing shape changed under us again. Say so instead of shipping an
	# empty pool - `run_tests.sh` and `build_release.sh` both fail on an
	# ERROR line, so this cannot pass silently a second time.
	if files.is_empty():
		push_error("CardRegistry: no card scripts in %s (%d entries listed)"
			% [dir_path, entries.size()])
		return
	for file in files:
		var script: GDScript = load("%s/%s" % [dir_path, file])
		var card_script: CardScript = script.new()
		var data: CardData = card_script.build()
		if data == null:
			push_error("CardRegistry: %s/%s built null" % [set_code, file])
			continue
		data.set_code = set_code
		data.script_set = set_code
		data.artist = artist_of(data.card_name, set_code)
		register(data)
		if data.oracle_text == "" and not data.is_land() \
				and data.spell_effects.is_empty() \
				and data.activated_abilities.is_empty() \
				and data.triggered_abilities.is_empty() \
				and data.static_abilities.is_empty() \
				and not data.is_creature():
			push_warning("CardRegistry: '%s' has no oracle text and no behavior" % data.card_name)


## One dormant card implementation unlocked by a validated metadata pack.
static func _load_optional_script(spec: Dictionary) -> void:
	var path := String(spec.get("path", ""))
	var set_code := String(spec.get("set", ""))
	var expected := String(spec.get("name", ""))
	var loaded: Variant = load(path)
	if not (loaded is GDScript):
		push_error("CardRegistry: optional card script cannot load: %s" % path)
		return
	var card_script: CardScript = loaded.new()
	var data: CardData = card_script.build()
	if data == null:
		push_error("CardRegistry: optional card built null: %s" % path)
		return
	if data.card_name != expected:
		push_error("CardRegistry: optional card expected '%s', script built '%s'" % [
			expected, data.card_name])
		return
	data.set_code = set_code
	data.script_set = script_set_of(path, set_code)
	data.artist = artist_of(data.card_name, set_code)
	register(data)


## THE SCRIPT'S OWN SET (campaign 2026-10-07, w3-3): the set folder under
## [constant SETS_ROOT] that [param path] lives in — "ice" for Fifth
## Edition's Necropotence, which Pack 7 loads from cards/sets/ice/ as
## "5ed" — or [param fallback] (the displayed code) for a script kept
## elsewhere (Pack 1's dormant cards). See [member CardData.script_set].
static func script_set_of(path: String, fallback: String) -> String:
	var root := SETS_ROOT + "/"
	if path.begins_with(root):
		var folder := path.trim_prefix(root).get_slice("/", 0)
		if folder != "":
			return folder
	return fallback


## Register one card. Registering the same name twice is an authoring error
## (two files claim one card) and fails loudly.
static func register(data: CardData) -> void:
	if _cards.has(data.card_name):
		push_error("CardRegistry: duplicate registration of '%s'" % data.card_name)
		return
	_cards[data.card_name] = data


## Fetch a card definition by exact name; errors (and returns null) on
## unknown names so deck typos surface immediately.
static func get_card(card_name: String) -> CardData:
	ensure_loaded()
	if not _cards.has(card_name):
		push_error("CardRegistry: unknown card '%s'" % card_name)
		return null
	return _cards[card_name]


## Quiet existence check (get_card errors loudly on unknown names —
## deck loaders that collect their own error reports use this instead).
static func has_card(card_name: String) -> bool:
	ensure_loaded()
	return _cards.has(card_name)


## All registered names, sorted — for deck validators, tools, and tests.
static func all_names() -> Array:
	ensure_loaded()
	var names := _cards.keys()
	names.sort()
	return names


## THE 1997 GAME'S OWN CARD LIST, sorted: every card of the base sets
## ([constant SET_ORDER]), the cards present whatever packs are on. Never
## a card pack's card, Pack 1's new ones or a community card. What Ring of
## Ma'rûf may fetch (the owner, 2026-12-09: "1997 base cards only").
## Built afresh on every call and never cached: a Deck Lab game asks from
## a worker thread, and a lazy static was the lab SIGSEGV of 2026-12-06.
static func original_names() -> Array[String]:
	ensure_loaded()
	var completion := {}
	for spec in _optional_scripts:
		completion[String(spec.get("name", ""))] = true
	var out: Array[String] = []
	for card_name in _cards:
		var data: CardData = _cards[card_name]
		if SET_ORDER.has(data.set_code) and not _community_set.has(card_name) \
				and not completion.has(String(card_name)):
			out.append(String(card_name))
	out.sort()
	return out


## Number of registered cards.
static func size() -> int:
	ensure_loaded()
	return _cards.size()


## Configure the optional pool before the next load. JSON-like values only;
## the registry continues to own and clear every constructed CardData.
static func configure_optional_pack(enabled: bool, sets: Dictionary,
		scripts: Array, records: Array, counts: Dictionary) -> void:
	if _loaded or is_loading():
		_drop_pool()
	_optional_enabled = enabled
	# The lists are the registry's own; the rows in them are the caller's
	# JSON, read and never written here (smoothness campaign 2026-12-01:
	# deep copies of every row took 30 ms of each pack switch).
	_optional_sets = sets.duplicate() if enabled else {}
	_optional_scripts = scripts.duplicate() if enabled else []
	_optional_records = records.duplicate() if enabled else []
	_optional_counts = counts.duplicate(true) if enabled else {}
	_optional_membership.clear()
	if not enabled:
		return
	for code in _optional_sets:
		var one: Variant = _optional_sets[code]
		if not (one is Dictionary):
			continue
		for value in one.get("names", []):
			var name := String(value)
			if not _optional_membership.has(name):
				_optional_membership[name] = {}
			_optional_membership[name][String(code)] = true


static func optional_pack_enabled() -> bool:
	return _optional_enabled


## New expansions are independent of Pack 1's completion of the base sets.
## THE COMMUNITY CARDS before the next load: [param specs] are card specs
## a player made ([CommunityCard.problems] found them whole), [param
## records] their `{name, set, rarity, artist}` rows. Plain data only; the
## cards are built from it on every load, after every other set, and a name
## the pool already has is skipped ([method community_skipped]).
static func configure_community(specs: Array, records: Array) -> void:
	if _loaded or is_loading():
		_drop_pool()
	_community_specs = specs.duplicate(true)
	_community_records = records.duplicate(true)


static func _load_community() -> void:
	_community_names.clear()
	_community_set.clear()
	_community_skipped.clear()
	_community_waiting.clear()
	# A name the pool has in any case ("lightning bolt") stays the game's.
	# A GAME CARD'S NAME STAYS THE GAME'S, however it is spelled ([method
	# name_key]: "serra-angel", "Dandan"); two community cards are told
	# apart as before, in any case.
	var game := {}
	var taken := {}
	for name in _cards:
		game[name_key(String(name))] = true
		taken[String(name).to_lower()] = true
	for spec in _community_specs:
		if not spec is Dictionary or not CommunityCard.problems(spec).is_empty():
			continue
		var name := String(spec["name"]).strip_edges()
		# A card that keeps the rules of a card not in the pool now (its
		# pack is off) waits, and is said with the ones left out.
		if not CommunityCard.pool_problems(spec).is_empty():
			_community_waiting.append(name)
			continue
		if taken.has(name.to_lower()) or game.has(name_key(name)):
			_community_skipped.append(name)
			continue
		var data := CommunityCard.build(spec)
		if data == null:
			continue
		taken[name.to_lower()] = true
		data.set_code = CommunityCard.SET_CODE
		data.script_set = CommunityCard.SET_CODE
		data.artist = String(spec.get("artist", ""))
		register(data)
		_community_names.append(name)
		_community_set[name] = true


## The game's own card named exactly [param card_name], null for none
## and for a community card: what a community card may keep the rules of.
static func game_card(card_name: String) -> CardData:
	ensure_loaded()
	if not _cards.has(card_name) or _community_set.has(card_name):
		return null
	return _cards[card_name]


## The community cards in the pool, by name.
static func community_names() -> Array[String]:
	ensure_loaded()
	return _community_names.duplicate()


## lowercase name → name, for [method game_name_like] (rebuilt per pool).
static var _lower_names: Dictionary = {}
static var _lower_revision := -1
static var _lower_count := -1


## Whether [param card_name] is a community card the pool took.
static func has_community(card_name: String) -> bool:
	ensure_loaded()
	return _community_set.has(card_name)


## A NAME AS IT IS COMPARED, so that no card can pass for one of the
## game's: lower case, accents written plain, and nothing but letters and
## digits — "Serra  Angel", "serra-angel", "Dandan" and "Will o the Wisp"
## are the game's Serra Angel, Dandân and Will-o'-the-Wisp.
const _PLAIN := {"á": "a", "à": "a", "â": "a", "ä": "a", "ã": "a", "å": "a", "é": "e", "è": "e", "ê": "e",
	"ë": "e", "í": "i", "ì": "i", "î": "i", "ï": "i", "ó": "o", "ò": "o", "ô": "o", "ö": "o", "õ": "o",
	"ú": "u", "ù": "u", "û": "u", "ü": "u", "ç": "c", "ñ": "n", "æ": "ae", "œ": "oe", "ß": "ss"}
static func name_key(card_name: String) -> String:
	var out := ""
	for ch in card_name.to_lower():
		var c := String(_PLAIN.get(ch, ch))
		for one in c:
			var code := one.unicode_at(0)
			if (code >= 97 and code <= 122) or (code >= 48 and code <= 57):
				out += one
	return out


## The game's own card [param card_name] would pass for ("" for none): the
## same name in any case, with or without its accents, spaces and signs
## ([method name_key]). A community card may not take a game card's name,
## however it is spelled — the game's cards are never replaced.
static func game_name_like(card_name: String) -> String:
	ensure_loaded()
	if _lower_revision != revision or _lower_count != _cards.size():
		_lower_names.clear()
		for name in _cards:
			if not _community_set.has(name):
				_lower_names[name_key(String(name))] = String(name)
		_lower_revision = revision
		_lower_count = _cards.size()
	return String(_lower_names.get(name_key(card_name), ""))


## [method name_key] → every name in the pool with that key (game and
## community cards alike), for [method names_like]; rebuilt per pool.
static var _key_names: Dictionary = {}
static var _key_revision := -1
static var _key_count := -1


## EVERY CARD IN THE POOL [param card_name] COULD BE MEANT FOR, by
## [method name_key]: the same letters and digits in any case, with or
## without accents, apostrophes, spaces and signs. One name is a sure
## match, several are a doubt the caller must not settle by itself, none
## is no card (a name without a Latin letter or digit has no key).
static func names_like(card_name: String) -> PackedStringArray:
	ensure_loaded()
	if _key_revision != revision or _key_count != _cards.size():
		_key_names.clear()
		for name in _cards:
			var key := name_key(String(name))
			if key == "":
				continue
			var held: PackedStringArray = _key_names.get(key, PackedStringArray())
			held.append(String(name))
			_key_names[key] = held
		_key_revision = revision
		_key_count = _cards.size()
	var wanted := name_key(card_name)
	if wanted == "":
		return PackedStringArray()
	return _key_names.get(wanted, PackedStringArray())


## THE POOL'S OWN SPELLING OF [param card_name], for a list another
## program or a person wrote ("lightning bolt", "Aladdin’s Lamp",
## "Dandan"): the name itself when the pool has it exactly — an exact
## match always wins — else the one card [method names_like] finds, else
## "" (no such card, or more than one it could be).
static func resolve_name(card_name: String) -> String:
	ensure_loaded()
	if _cards.has(card_name):
		return card_name
	var like := names_like(card_name)
	return like[0] if like.size() == 1 else ""


## The community cards left out because the game card whose rules they
## keep is not in the pool now.
static func community_waiting() -> Array[String]:
	ensure_loaded()
	return _community_waiting.duplicate()


## The community cards left out because the pool already had their name.
static func community_skipped() -> Array[String]:
	ensure_loaded()
	return _community_skipped.duplicate()


## All paths come from trusted game code, never from a user-supplied ZIP.
static func configure_expansion_packs(sets: Dictionary, scripts: Array,
		records: Array) -> void:
	if _loaded or is_loading():
		_drop_pool()
	# Own lists, the caller's rows ([method configure_optional_pack]).
	_expansion_sets = sets.duplicate()
	_expansion_scripts = scripts.duplicate()
	_expansion_records = records.duplicate()


static func extra_set_order() -> Array[String]:
	var codes: Array[String] = []
	for code in _expansion_sets:
		codes.append(String(code))
	# The set shows once the pool took a community card (not for zips that
	# were all left out); before the pool is built, the specs say.
	if not _community_specs.is_empty() and (not _loaded or not _community_names.is_empty()):
		codes.append(CommunityCard.SET_CODE)
	return codes


static func active_set_order() -> Array[String]:
	var codes := SET_ORDER.duplicate()
	codes.append_array(extra_set_order())
	return codes


## Whether a named rules identity belongs to this displayed set. With no
## pack, the historical one-script/one-set assignment remains unchanged;
## Pack 1 expands it to every published set that printed the name.
static func card_in_set(card_name: String, set_code: String, include_completion := true,
		include_original := true) -> bool:
	ensure_loaded()
	if set_code == CommunityCard.SET_CODE:
		return _community_set.has(card_name)
	if _expansion_sets.has(set_code):
		return _cards.has(card_name) and _expansion_sets[set_code].get("names", []).has(card_name)
	var data: CardData = _cards.get(card_name)
	if _optional_enabled and include_completion:
		if not bool(_optional_membership.get(card_name, {}).get(set_code, false)):
			return false
		# Pack 1 adds the set/name pairs missing from the shipped assignment.
		# In a pack-only browser, retain those reprints as well as its four
		# new identities, but do not attribute the original printing to it.
		return include_original or is_completion_card(card_name) \
			or (data != null and data.set_code != set_code)
	if not include_original:
		return false
	if not include_completion and is_completion_card(card_name):
		return false
	return data != null and data.set_code == set_code


## Newly playable names from Pack 1, not its reprints of existing cards.
## Browser visibility can exclude these without unloading the game registry.
static func is_completion_card(card_name: String) -> bool:
	for spec in _optional_scripts:
		if spec.get("name", "") == card_name:
			return true
	return false


static func names_in_set(set_code: String) -> Array[String]:
	ensure_loaded()
	var out: Array[String] = []
	if set_code == CommunityCard.SET_CODE:
		out.assign(_community_names)
		out.sort()
		return out
	if _expansion_sets.has(set_code):
		for name in _expansion_sets[set_code].get("names", []):
			if _cards.has(name):
				out.append(String(name))
		return out
	if _optional_enabled:
		var one: Variant = _optional_sets.get(set_code, {})
		if one is Dictionary:
			for value in one.get("names", []):
				var name := String(value)
				if _cards.has(name):
					out.append(name)
		return out
	for name in _cards:
		var data: CardData = _cards[name]
		if data.set_code == set_code:
			out.append(String(name))
	out.sort()
	return out


## Named set entries count a reprint once in each set, while [method size]
## counts one playable rules identity per name.
static func named_set_entry_count() -> int:
	ensure_loaded()
	var total := int(_optional_counts.get("named_set_entries", _base_identity_count()))
	for code in _expansion_sets:
		total += names_in_set(code).size()
	return total


static func published_printing_count() -> int:
	ensure_loaded()
	var total := int(_optional_counts.get("published_printings", _base_identity_count()))
	for one in _expansion_sets.values():
		total += int(one.get("published_printings", 0))
	return total


# ------------------------------------------------- original printings (CR 201) --
static func _base_identity_count() -> int:
	var total := 0
	for data: CardData in _cards.values():
		if not _expansion_sets.has(data.set_code):
			total += 1
	return total

# "A name originally printed in the Antiquities expansion" (Golgothian
# Sylex) / "in the Arabian Nights expansion" (City in a Bottle) is a
# statement about the CARD NAME's first printing, not about which folder our
# implementation happens to live in — Millstone is an Antiquities card that
# ships in cards/sets/4ed/, and Mountain appears in the Arabian Nights data
# but was printed in Alpha. The answer therefore comes from the Scryfall
# snapshot in cards/data/, read once and cached.

## The pool's expansions in PRINTING order (1993 → 1998). A name belongs to
## the first set in this list that contains it, which is why Mountain — in
## the Arabian Nights data as a basic land — resolves to 2ed and is not
## bottled by City in a Bottle. 4ed is an all-reprint set, so it only ever
## claims a name no earlier set has.
const SET_ORDER: Array[String] = ["2ed", "arn", "atq", "leg", "drk", "4ed", "past", "phpr"]

## card name -> set code of its first printing. Filled by
## [method _ensure_printings], which [method ensure_loaded] runs.
static var _original_set: Dictionary = {}


## Was [param card_name] originally printed in [param set_code]?
static func originally_printed_in(card_name: String, set_code: String) -> bool:
	_ensure_printings()
	return _original_set.get(card_name, "") == set_code


## THE ILLUSTRATOR CREDIT for [param card_name] — `Illus. <name>` on the
## enlarged card, part 6 of `Duel.hlp`'s "Parts of the Card".
##
## It comes from the same `cards/data/` Scryfall snapshot the printing
## order does, and for the same reason: it is a fact about a PRINTING, not
## behaviour, so it does not belong in a card's `build()`. Asking here
## keeps all 897 card files (and the generator that writes most of them)
## out of it entirely.
##
## [param set_code] is the folder the implementation ships in, and it wins
## when the snapshot has it: Fourth Edition reprints were often redrawn, so
## a card in `cards/sets/4ed/` must credit 4ed's artist and not Alpha's.
## A name the folder's own set does not list falls back to the first
## printing that does, in [constant SET_ORDER]. **A name nothing lists
## returns `""`**, which every caller must render as no credit at all.
static func artist_of(card_name: String, set_code := "") -> String:
	_ensure_printings()
	if set_code != "":
		var exact: String = _artists.get("%s|%s" % [set_code, card_name], "")
		if exact != "":
			return exact
	return _artists.get(card_name, "")


## card name -> artist, and "<set>|<name>" -> that printing's artist.
static var _artists: Dictionary = {}
## Printing metadata only: first printing by name, exact printing by set|name.
static var _rarities: Dictionary = {}


## The rarity [param card_name] was printed at in [param set_code], "" when
## that set did not print it (the adventure's base set, [StarterDeck]).
static func printed_rarity(card_name: String, set_code: String) -> String:
	_ensure_printings()
	return String(_rarities.get("%s|%s" % [set_code, card_name], ""))


## Rarity of the displayed printing, falling back to the first known printing.
## Built eagerly with artist credits; cleared whenever enabled packs change.
static func rarity_of(card_name: String, set_code := "") -> String:
	_ensure_printings()
	return String(_rarities.get("%s|%s" % [set_code, card_name],
		_rarities.get(card_name, "")))


## THE ONE PASS over `cards/data/` that fills the printing indexes, run from
## [method ensure_loaded] so it is complete before anything else can ask.
##
## THREAD SAFETY, and the bug that put this comment here. This was two
## lazy builders, each of which set its "loaded" flag BEFORE filling its
## dictionary. Two worker threads reaching one at the same time is a real
## Deck Lab shape (`DeckLab/simulate.gd` fans games out over a
## WorkerThreadPool, and City in a Bottle / Golgothian Sylex ask
## `originally_printed_in` mid-game), and the second thread sailed past
## the flag and read an EMPTY index. Measured 2026-09-01 with an 8-thread
## probe on a cold index: **7 of 8 threads answered `false` for a card
## that is an Arabian Nights original**, and the process **segfaulted**
## within ten cold starts — two threads writing one Dictionary.
##
## Two things fix it, and both are here on purpose: `ensure_loaded()`
## builds the index on whatever thread loads the registry, so no worker
## ever finds it cold; and the build fills LOCALS and publishes them
## before flipping the flag, so a flag that reads true always means data
## that is complete.
static var _printings_loaded: bool = false


static func _ensure_printings() -> void:
	if _printings_loaded:
		return
	# The pool building on another thread builds this index first: wait
	# for it rather than write the same tables from two threads.
	if _loader_id != OS.get_thread_caller_id() and is_loading():
		ensure_loaded()
		if _printings_loaded:
			return
	var artists := {}
	var original := {}
	var pack_rarities := {}
	var rarities := {}
	for code in SET_ORDER:
		var path := "res://cards/data/%s.json" % code
		if not FileAccess.file_exists(path):
			continue
		var parsed: Variant = JSON.parse_string(
			FileAccess.get_file_as_string(path))
		if not (parsed is Array):
			push_error("CardRegistry: cannot read %s" % path)
			continue          # a snapshot we cannot read simply has no credits
		for entry in parsed:
			var name: String = String(entry.get("name", ""))
			if name == "":
				continue
			if not original.has(name):
				original[name] = code   # first set in printing order wins
			var rarity := String(entry.get("rarity", ""))
			rarities["%s|%s" % [code, name]] = rarity
			if not rarities.has(name):
				rarities[name] = rarity
			var who: String = String(entry.get("artist", ""))
			if who == "":
				continue
			artists["%s|%s" % [code, name]] = who
			if not artists.has(name):
				artists[name] = who   # first printing wins, as SET_ORDER runs
	# The base snapshots intentionally omit the four physical/manual cards.
	# A validated enabled pack provides their printing metadata here, before
	# its dormant implementations ask [method artist_of] during loading.
	if _optional_enabled or not _expansion_records.is_empty() or not _community_records.is_empty():
		for entry in _optional_records + _expansion_records + _community_records:
			if not (entry is Dictionary):
				continue
			var name := String(entry.get("name", ""))
			var code := String(entry.get("set", ""))
			if name == "" or code == "":
				continue
			if not pack_rarities.has(name):
				pack_rarities[name] = String(entry.get("rarity", ""))
			var rarity := String(entry.get("rarity", ""))
			rarities["%s|%s" % [code, name]] = rarity
			if not rarities.has(name):
				rarities[name] = rarity
			if not original.has(name):
				original[name] = code
			var who := String(entry.get("artist", ""))
			if who != "":
				artists["%s|%s" % [code, name]] = who
				if not artists.has(name):
					artists[name] = who
	_artists = artists
	_rarities = rarities
	_original_set = original
	_pack_rarities = pack_rarities
	_printings_loaded = true


## Validated enabled-pack metadata supplements, never replaces, the base
## deck rarity table. Publish with the eager printing index for worker safety.
static func pack_rarity_of(card_name: String) -> String:
	_ensure_printings()
	return String(_pack_rarities.get(card_name, ""))
