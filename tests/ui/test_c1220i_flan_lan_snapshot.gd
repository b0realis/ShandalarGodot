extends GameTest
## THE STATE A LAN HOST SERVES WHILE ITS COMPUTER THINKS SHARES NOTHING WITH
## THE GAME (campaign 2026-12-20, flan). CI run 50593596936 (71b1540c, GUT
## shard 7) crashed with signal 11 in `JSON.stringify`
## (SgProtocol.encode <- SgLocalServer._send <- _flush_publish <- poll):
## since 1891e840 a LAN host's computer seat decides on a thread of its own
## while the seats are served the view taken as it started
## (SgLocalServer._think). A seat's view named live containers of the game —
## each card row's `keywords`, `subtypes` and `landwalk` were the card's own
## `cur_keywords`, `cur_subtypes` and `cur_landwalk` (`Array(x)` of an Array
## is the same array, not a copy) — and every continuous-effects pass the
## decision's search runs rewrites those in place (`assign`, `clear`,
## `append`). The main thread walked them in `JSON.stringify` as they
## changed. Now a view copies them, and the snapshot is a deep copy of the
## view.

const RESUME := "f1a2f1a2f1a2f1a2f1a2f1a2f1a2f1a2f1a2f1a2f1a2f1a2f1a2f1a2f1a2f1a2"
const SENTINEL := "flan-sentinel"

## A computer seat whose decision runs [member churn] on its thread first —
## what a search does to the game while it decides — then passes.
class ChurnBot extends AiPlayer:
	var churn := Callable()
	var finished := false

	func _init(seat := 1) -> void:
		super(seat, AiProfile.wizard())

	func choose_mulligan(_game: MtgGame, _pid: int) -> bool:
		return false

	func act(game: MtgGame) -> String:
		if churn.is_valid():
			churn.call()
		finished = true
		return game.pass_priority(pid)


var referee: SgPracticeMatch
var server: SgLocalServer


func before_each() -> void:
	super.before_each()
	referee = SgPracticeMatch.new(42)
	referee.game = g


## Both seats' boards crowded with what the continuous-effects pass rewrites
## in place: lords granting landwalk, printed keywords and subtypes, an
## anthem, counters, a card's memory; spells in both hands.
func _crowd() -> Dictionary:
	var lord := put_battlefield(0, "Lord of Atlantis")
	var merfolk := put_battlefield(0, "Merfolk of the Pearl Trident")
	put_battlefield(0, "Merfolk of the Pearl Trident")
	var knight := put_battlefield(0, "White Knight")
	put_battlefield(0, "Serra Angel")
	put_battlefield(0, "Benalish Hero")
	put_battlefield(0, "Crusade")
	for land in ["Plains", "Plains", "Island", "Island", "Mountain"]: put_battlefield(0, land)
	put_battlefield(1, "Goblin King")
	put_battlefield(1, "Black Knight")
	put_battlefield(1, "Giant Spider")
	put_battlefield(1, "Craw Wurm")
	put_battlefield(1, "Serra Angel")
	for land in ["Mountain", "Mountain", "Swamp", "Forest", "Forest"]: put_battlefield(1, land)
	knight.counters["+1/+1"] = 1
	knight.memory["flan"] = ["kept"]
	give_hand(0, "Giant Growth")
	give_hand(0, "Lightning Bolt")
	give_hand(1, "Lightning Bolt")
	give_hand(1, "Jump")
	g.recalculate()
	assert_true(merfolk.cur_landwalk.has("island"), "control: the lord's grant is on")
	assert_true(knight.cur_keywords.has(Mtg.Keyword.FIRST_STRIKE), "control: printed keywords")
	return {"lord": lord, "merfolk": merfolk, "knight": knight}


# ------------------------------------------------------------ the view

## Every Array and Dictionary the referee and its game hold — every card's,
## player's, stack object's and the referee's own, nested ones too — is
## changed in place; no seat's view built before may change with them.
func test_no_container_of_a_seats_view_is_the_games() -> void:
	var cards := _crowd()
	var views := [referee.view(0), referee.view(1)]
	var frozen := [views[0].duplicate(true), views[1].duplicate(true)]
	var knight_row := _row(views[0], cards.knight, 0)
	assert_false(knight_row.is_empty(), "control: the knight has a row")
	assert_false(is_same(knight_row.keywords, (cards.knight as CardInstance).cur_keywords),
		"a row's keywords are not the card's own array")
	var poisoned := _poison()
	assert_gt(poisoned.size(), 500, "control: the game's containers were all reached")
	var differences: Array = []
	for seat in 2:
		_differences(views[seat], frozen[seat], "seat %d" % seat, differences)
	_unpoison(poisoned)
	for difference: String in differences: print("FLAN shared: ", difference)
	assert_eq(differences, [], "a seat's view changed when the game's containers did")
	assert_true(views[0] == referee.view(0), "control: the game is as it was")


func _row(view: Dictionary, card: CardInstance, seat: int) -> Dictionary:
	var handle := referee._handle(seat, card)
	for row: Dictionary in view.players[card.controller_id].battlefield:
		if row.id == handle: return row
	return {}


## Change every container reachable from the referee in place (one
## sentinel each); the list to put back, in order.
func _poison() -> Array:
	var roots: Array = [referee, referee.actions, referee.journal, g, g.combat]
	for player in g.players:
		roots.append(player)
		roots.append(player.mana_pool)
	roots.append_array(g._instances.values())
	roots.append_array(g.stack)
	var found: Array = []
	for root: Object in roots:
		if root == null: continue
		for property: Dictionary in root.get_property_list():
			if not (int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE): continue
			if int(property.type) not in [TYPE_ARRAY, TYPE_DICTIONARY]: continue
			_collect(root.get(property.name), found, 0)
	var poisoned: Array = []
	for container: Variant in found:
		var done: Array = _poison_one(container)
		if not done.is_empty(): poisoned.append(done)
	return poisoned


func _collect(value: Variant, found: Array, depth: int) -> void:
	if depth > 6: return
	if value is Array:
		found.append(value)
		for item: Variant in value: _collect(item, found, depth + 1)
	elif value is Dictionary:
		found.append(value)
		for item: Variant in value.values(): _collect(item, found, depth + 1)


## One sentinel into [param container]: `[container, key]` to put back
## (`key` null for an Array), or `[]` when it takes none.
func _poison_one(container: Variant) -> Array:
	if container.is_read_only(): return []
	if container is Array:
		var array: Array = container
		var item: Array = _sentinel(array.get_typed_builtin() if array.is_typed() else TYPE_NIL)
		if item.is_empty(): return []
		array.append(item[0])
		return [array, null]
	var dictionary: Dictionary = container
	var key: Array = _sentinel(dictionary.get_typed_key_builtin() if dictionary.is_typed_key() else TYPE_NIL)
	var value: Array = _sentinel(dictionary.get_typed_value_builtin() if dictionary.is_typed_value() else TYPE_NIL)
	if key.is_empty() or value.is_empty() or key[0] == null or dictionary.has(key[0]): return []
	dictionary[key[0]] = value[0]
	return [dictionary, key[0]]


func _unpoison(poisoned: Array) -> void:
	for index in range(poisoned.size() - 1, -1, -1):
		var entry: Array = poisoned[index]
		if entry[0] is Array: (entry[0] as Array).pop_back()
		else: (entry[0] as Dictionary).erase(entry[1])


## A value of [param type] to append — `[value]`, or `[]` for a type with
## no sentinel here.
static func _sentinel(type: int) -> Array:
	match type:
		TYPE_NIL, TYPE_STRING: return [SENTINEL]
		TYPE_STRING_NAME: return [StringName(SENTINEL)]
		TYPE_INT: return [-77777]
		TYPE_FLOAT: return [-7.5]
		TYPE_BOOL: return [true]
		TYPE_DICTIONARY: return [{SENTINEL: 1}]
		TYPE_ARRAY: return [[SENTINEL]]
		TYPE_OBJECT: return [null]
		TYPE_CALLABLE: return [Callable()]
	return []


## Every path where [param a] and [param b] differ, onto [param out]
## (a container's own size first; at most 60).
static func _differences(a: Variant, b: Variant, path: String, out: Array) -> void:
	if out.size() >= 60: return
	if typeof(a) != typeof(b):
		out.append("%s: %s vs %s" % [path, type_string(typeof(a)), type_string(typeof(b))])
	elif a is Dictionary:
		if a.size() != b.size(): out.append("%s: %d keys vs %d" % [path, a.size(), b.size()])
		for key: Variant in a:
			if b.has(key): _differences(a[key], b[key], "%s.%s" % [path, str(key)], out)
	elif a is Array:
		if a.size() != b.size(): out.append("%s: %d items vs %d (%s)" % [path, a.size(), b.size(), str(a).left(120)])
		for index in mini(a.size(), b.size()):
			_differences(a[index], b[index], "%s[%d]" % [path, index], out)
	elif a != b:
		out.append("%s: %s vs %s" % [path, str(a).left(80), str(b).left(80)])


## The path of the first difference between [param a] and [param b], or "".
static func _first_difference(a: Variant, b: Variant, path: String) -> String:
	if typeof(a) != typeof(b): return "%s: %s vs %s" % [path, type_string(typeof(a)), type_string(typeof(b))]
	if a is Dictionary:
		if a.size() != b.size(): return "%s: %d keys vs %d" % [path, a.size(), b.size()]
		for key: Variant in a:
			if not b.has(key): return "%s: key %s" % [path, str(key)]
			var inner := _first_difference(a[key], b[key], "%s.%s" % [path, str(key)])
			if inner != "": return inner
		return ""
	if a is Array:
		if a.size() != b.size(): return "%s: %d items vs %d (%s)" % [path, a.size(), b.size(), str(a).left(120)]
		for index in a.size():
			var inner := _first_difference(a[index], b[index], "%s[%d]" % [path, index])
			if inner != "": return inner
		return ""
	return "" if a == b else "%s: %s vs %s" % [path, str(a).left(80), str(b).left(80)]


# ------------------------------------------------------------ the host

## A running table at a host whose computer thinks on threads: the person's
## session 1 in seat 0 at connection 7 (a socket that writes nowhere), the
## computer's session 2 in seat 1 with [param pilot]; the person has passed
## in its first main phase, so the computer is to act.
func _host_table(pilot: AiPlayer) -> Dictionary:
	server = SgLocalServer.new()
	add_child_autofree(server)
	server.set_process(false)
	server.bot_threads = true
	server.bot_thread_limit = 2
	server.bot_pace_override = 0
	server._peers[7] = {"socket": WebSocketPeer.new(), "session": 1, "address": "127.0.0.1"}
	server._sessions[1] = {"peer": 7, "room": "r1", "seq": 0, "acks": {}, "nickname": "Fox",
		"disconnected_at": 0, "token_hash": RESUME.sha256_text()}
	server._tokens[RESUME.sha256_text()] = 1
	server._sessions[2] = {"peer": 0, "room": "r1", "seq": 0, "acks": {}, "nickname": "Wizard bot",
		"disconnected_at": 0, "token_hash": "", "bot": SgBotPlayer.defaults()}
	referee.bots[1] = pilot
	referee.bot_options[1] = SgBotPlayer.defaults()
	g.set_agent(1, pilot)
	var room := {"id": "r1", "name": "Computer duel", "seats": [1, 2], "ready": [true, true],
		"revision": 1, "match": referee, "decks": [{}, {}], "fixed": {}, "rules": SgTableRules.normalize({})}
	server._rooms["r1"] = room
	advance_to_step(Mtg.Step.MAIN1)
	assert_ok(g.pass_priority(0))
	assert_eq(int(referee.decision_state().actor), 1, "control: the computer is to act")
	return room


## The snapshot is taken from the view the seat's last state was built
## from, and is a copy: a decision that rewrites every card's live
## characteristics hundreds of times on its thread (as a search does)
## never changes what the seat is served, nor what is encoded for it,
## meanwhile.
func test_the_state_served_while_it_thinks_stays_as_it_was_taken() -> void:
	var cards := _crowd()
	var bot := ChurnBot.new()
	var merfolk: CardInstance = cards.merfolk
	var churned := [0]
	bot.churn = func() -> void:
		var started := Time.get_ticks_msec()
		while Time.get_ticks_msec() - started < 400:
			# Each pass assigns every card's keywords, subtypes and
			# landwalk afresh in place, and the lord appends the merfolk's
			# islandwalk again.
			g.recalculate()
			churned[0] += 1
	var room := _host_table(bot)
	var before := server._state(1)
	var text := SgProtocol.encode(before)
	var at := Time.get_ticks_usec()
	server._poll_bots(10000)
	var took := Time.get_ticks_usec() - at
	assert_true(server._thinking.has("r1"), "control: it thinks on its own thread")
	var served: Dictionary = server._thinking.r1.views[0]
	at = Time.get_ticks_usec()
	served.duplicate(true)
	var copy_us := Time.get_ticks_usec() - at
	assert_true(served == before.room.game, "the snapshot is the state the seat was served")
	assert_false(is_same(served, before.room.game), "and a copy of it, not the cached view itself")
	var encodes := 0
	var changed := 0
	var first := ""
	while not bot.finished:
		var during := SgProtocol.encode(server._state(1))
		encodes += 1
		if during != text:
			changed += 1
			if first == "": first = _first_difference(JSON.parse_string(during), JSON.parse_string(text), "state")
	_until_landed()
	print("FLAN snapshot: the poll that started it %d us (a copy of the view %d us, %d bytes); %d encodes while the decision rewrote the board %d times; %d differed%s" % [
		took, copy_us, text.length(), encodes, churned[0], changed, "" if first == "" else " (first: %s)" % first])
	assert_gt(churned[0], 10, "control: the decision churned the board")
	assert_gt(encodes, 0, "control: the state was encoded while it thought")
	assert_eq(changed, 0, "the state served meanwhile never changed (%s)" % first)
	assert_true(merfolk.cur_landwalk.has("island"), "control: the board is back")
	assert_eq(int(room.revision), 2, "control: its pass landed")
	await get_tree().process_frame


## A REAL WIZARD on a crowded board: each of its decisions runs on its own
## thread while the main thread encodes the seat's state again and again,
## as a publish during the decision does (the CI crash's path). Every
## encoding during a decision is the one taken as it started.
func test_a_real_wizard_thinking_never_changes_the_state_encoded_meanwhile() -> void:
	_crowd()
	var pilot := SgBotPlayer.create(1, SgBotPlayer.defaults())
	var room := _host_table(pilot)
	var decisions := 0
	var encodes := 0
	var changed := 0
	var first := ""
	var deadline := Time.get_ticks_msec() + 4000
	while decisions < 8 and Time.get_ticks_msec() < deadline and not g.game_over:
		var actor := int(referee.decision_state().actor)
		if actor == 0:
			match String(referee.decision_state().mode):
				"attack": assert_ok(referee.act(0, {"op": "attack", "cards": []}))
				"block": assert_ok(referee.act(0, {"op": "block", "pairs": []}))
				"choice", "discard", "damage": break
				_: assert_ok(referee.act(0, {"op": "pass"}))
			room.revision += 1
			continue
		var text := SgProtocol.encode(server._state(1))
		server._poll_bots(10000)
		if not server._thinking.has("r1"):
			# A step that is no decision (a question answered at once) ran here.
			continue
		decisions += 1
		var thread: Thread = server._thinking.r1.thread
		while thread.is_alive():
			var during := SgProtocol.encode(server._state(1))
			encodes += 1
			if during != text:
				changed += 1
				if first == "": first = _first_difference(JSON.parse_string(during), JSON.parse_string(text), "state")
		_until_landed()
	print("FLAN wizard: %d decisions, %d encodes meanwhile, %d differed%s" % [
		decisions, encodes, changed, "" if first == "" else " (first: %s)" % first])
	assert_gt(decisions, 0, "control: the Wizard decided on its thread")
	assert_eq(changed, 0, "the state encoded during a decision never changed (%s)" % first)
	await get_tree().process_frame


func _until_landed() -> void:
	var deadline := Time.get_ticks_msec() + 10000
	while server._thinking.has("r1") and Time.get_ticks_msec() < deadline:
		OS.delay_msec(1)
		server._poll_bots(10000)
	assert_false(server._thinking.has("r1"), "the decision landed")
