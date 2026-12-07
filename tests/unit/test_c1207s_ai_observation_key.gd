extends GameTest
## THE CAST PLAN'S KEY, LISTED ONCE PER SCRIPT (smoothness campaign
## 2026-12-07, smoothai 1). A Sorcerer's or Wizard's cast plan keys its
## cached line with [method AiObservation.key]; the key asked every visible
## card for its property list (0.18 ms a card), 15–41 ms a key on ordinary
## boards, more than the planner it saves. The names are now listed once
## per script ([method AiObservation._script_variables]). What holds:
##  - the key's text is the one the property lists gave, on built boards
##    (both seats, the ignored cards, the resources left out) and on every
##    board seeded Sorcerer and Wizard duels key a plan on, or pass through;
##  - the names are listed once, under a lock, and the key costs less;
##  - eight threads keying at once, the first fill raced, key as one does.

const BODIES := ["Grizzly Bears", "Hill Giant", "Gray Ogre", "Hurloon Minotaur", "Craw Wurm",
	"Pearled Unicorn", "Earth Elemental", "Fire Elemental", "Air Elemental", "Scathe Zombies"]
## Seeded duels the cast planner keys a line in (blue_skies vs big_green
## keyed 2–6 plans a duel in the hunt's runs; any seed proves the text).
const DUELS := [["res://decks/blue_skies.deck", "res://decks/big_green.deck", 7003],
	["res://decks/big_green.deck", "res://decks/white_knights.deck", 7000],
	["res://decks/blue_skies.deck", "res://decks/big_green.deck", 7008],
	["res://decks/big_green.deck", "res://decks/blue_skies.deck", 7013]]
const EVERY := 9


## A pilot that, each time the planner keys its line, keys it the old way
## too ([method _old_key]) and counts the two that differ.
class KeyedAi:
	extends AiPlayer
	var planned := 0
	var differing := 0

	func _planning_key(game: MtgGame, ignored: Array = [], resources := false) -> String:
		var key := super._planning_key(game, ignored, resources)
		planned += 1
		if key != OldKey.key(game, pid, ignored, resources):
			differing += 1
		return key


## [AiObservation] as it was before 2026-12-07: a property list per card.
## The reference the new key's text is held to.
class OldKey:
	static func key(game: MtgGame, seat: int, ignore_own: Array = [],
			ignore_own_resources := false) -> String:
		var out := {"seat": seat, "turn": game.turn_number, "step": game.current_step(),
			"active": game.active_player, "priority": game.priority_player,
			"attackers": game.awaiting_attackers, "blockers": game.awaiting_blockers,
			"damage_window": game.awaiting_damage_prevention,
			"regeneration_window": game.awaiting_regeneration,
			"over": game.game_over, "players": [], "stack": []}
		for player in game.players:
			var own: bool = player.id == seat
			var record := {"life": player.life, "hand_count": player.hand.size(),
				"library_count": player.library.size(), "battlefield": [],
				"graveyard": [], "exile": [], "ante": [], "known_hand": []}
			for card in player.hand:
				if own and ignore_own.has(card.id):
					record["hand_count"] -= 1
					continue
				if own or player.hand_revealed or card.revealed_in_hand:
					record["known_hand"].append(_card(card, true))
			for zone in ["battlefield", "graveyard", "exile", "ante"]:
				for card in player.get(zone):
					if own and zone == "battlefield" and ignore_own.has(card.id): continue
					var entry := _card(card, (own and zone != "exile") or not card.face_down or (zone == "exile" and card.exile_visible_to == seat))
					if own and ignore_own_resources and zone == "battlefield" \
							and not card.cur_mana_abilities.is_empty():
						entry.erase("tapped")
					record[zone].append(entry)
			if not (own and ignore_own_resources):
				record["mana"] = _values(player.mana_pool)
			if player.top_card_revealed and not player.library.is_empty():
				record["revealed_top"] = _card(player.library.back(), true)
			out["players"].append(record)
		for item in game.stack:
			var targets: Array = []
			for target in item.targets:
				targets.append([target.is_player, target.player_id, target.instance_id,
					target.is_damage, target.packet_id, target.amount])
			out["stack"].append({"id": item.id, "controller": item.controller,
				"card": item.card.id if item.card != null else -1,
				"x": item.x_value, "mode": item.mode, "targets": targets})
		return JSON.stringify(out)

	static func _card(card: CardInstance, known: bool) -> Dictionary:
		if not known:
			return {"id": card.id, "face_down": true, "controller": card.controller_id,
				"tapped": card.tapped, "damage": card.damage, "power": card.cur_power,
				"toughness": card.cur_toughness}
		var record := _values(card)
		record["name"] = card.data.card_name
		return record

	static func _values(object: Object) -> Dictionary:
		var out: Dictionary = {}
		for property in object.get_property_list():
			if not (int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE): continue
			var value: Variant = object.get(property["name"])
			if AiObservation._is_value(value):
				out[String(property["name"])] = value.duplicate(true) \
					if value is Array or value is Dictionary else value
		return out


# ----------------------------------------------------------------- boards --

## [param k] creatures and 15 lands a side, [param graveyard] creatures in
## each graveyard, five creatures in seat 0's hand; a mana pool, a tapped
## land, a damaged creature and a face-down exiled card to read too.
func _board(k: int, graveyard: int) -> Array:
	var ids: Array = []
	for pid in 2:
		for i in 15:
			put_battlefield(pid, ["Plains", "Island", "Forest"][i % 3])
		for i in k:
			ids.append(put_battlefield(pid, BODIES[(i + pid) % BODIES.size()]).id)
		for i in graveyard:
			var dead := _make_instance(pid, BODIES[(i + 3) % BODIES.size()])
			dead.zone = Mtg.Zone.GRAVEYARD
			g.players[pid].graveyard.append(dead)
	for i in 5:
		ids.append(give_hand(0, BODIES[i]).id)
	g.players[0].battlefield[0].tapped = true
	g.players[1].battlefield.back().damage = 1
	var hidden := _make_instance(1, "Grizzly Bears")
	hidden.zone = Mtg.Zone.EXILE
	hidden.face_down = true
	g.players[1].exile.append(hidden)
	add_mana(0, Mtg.ManaColor.G, 2)
	add_mana(1, Mtg.ManaColor.U)
	g.recalculate()
	return ids


func test_the_key_is_the_text_the_property_lists_gave() -> void:
	for shape in [[0, 0], [4, 0], [4, 20], [12, 5]]:
		before_each()
		var ids := _board(int(shape[0]), int(shape[1]))
		var ignored := [ids[0], ids[ids.size() - 1]] if not ids.is_empty() else []
		for seat in 2:
			for resources in [false, true]:
				for ignore in [[], ignored]:
					assert_eq(AiObservation.key(g, seat, ignore, resources),
						OldKey.key(g, seat, ignore, resources),
						"board %s, seat %d, resources %s, ignoring %s" % [shape, seat, resources, ignore])
		g.players[1].hand_revealed = true
		g.players[0].top_card_revealed = true
		assert_eq(AiObservation.key(g, 0), OldKey.key(g, 0), "a revealed hand and top card")
		assert_eq(AiObservation.key(g, 1), OldKey.key(g, 1), "and the other seat's view of them")


# ---------------------------------------------------------- seeded duels --

func _cards(path: String) -> Array:
	return Array(DeckList.load_file(path, false, true).cards)


## Seeded duels, a Sorcerer against a Wizard: every key the cast planner
## makes, and both seats' keys every [constant EVERY] steps, are the old
## text. The duel itself is unchanged by the checks (a key reads only).
func test_seeded_duels_key_every_plan_as_the_property_lists_did() -> void:
	var planned := 0
	var differing := 0
	var stepped := 0
	for spec in DUELS:
		var game := MtgGame.new()
		game.setup(_cards(spec[0]), _cards(spec[1]), "A", "B", 20, 20, int(spec[2]))
		var ai0 := KeyedAi.new(0, AiProfile.sorcerer())
		var ai1 := KeyedAi.new(1, AiProfile.wizard())
		game.set_agent(0, ai0)
		game.set_agent(1, ai1)
		game.deal_opening_hands(7)
		game.start_duel(0)
		var steps := 0
		for _s in 20000:
			if game.game_over:
				break
			var acted := ai0.act(game) != ""
			acted = ai1.act(game) != "" or acted
			steps += 1
			if steps % EVERY == 0 and not game.game_over:
				for seat in 2:
					stepped += 1
					if AiObservation.key(game, seat) != OldKey.key(game, seat):
						differing += 1
			if not acted and not game.game_over:
				break
		assert_true(game.game_over, "duel %s ends" % [spec])
		planned += ai0.planned + ai1.planned
		differing += ai0.differing + ai1.differing
	assert_gt(planned, 0, "the cast planner keyed a line")
	assert_gt(stepped, 50, "the boards between the plans")
	assert_eq(differing, 0, "every key the old text (%d planned, %d stepped)" % [planned, stepped])


# ------------------------------------------------- listed once, and faster --

func test_the_names_are_listed_once_per_script_and_the_key_costs_less() -> void:
	_board(4, 20)
	var card := g.players[0].battlefield[16]
	AiObservation.key(g, 0, [], true)
	var listed: Array = []
	for property in card.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			listed.append(property["name"])
	var kept: Variant = AiObservation._names_by_script.get(card.get_script().get_instance_id())
	assert_eq(kept, listed, "a card's names, listed once, in the property list's order")
	assert_true(AiObservation._names_by_script.has(g.players[0].mana_pool.get_script().get_instance_id()),
		"and the mana pool's")
	var best_new := 1e9
	var best_old := 1e9
	for rep in 5:
		var t := Time.get_ticks_usec()
		AiObservation.key(g, 0, [], true)
		best_new = minf(best_new, Time.get_ticks_usec() - t)
		t = Time.get_ticks_usec()
		OldKey.key(g, 0, [], true)
		best_old = minf(best_old, Time.get_ticks_usec() - t)
	gut.p("key, 4 creatures and 20 dead a side: %.1f ms (a property list a card: %.1f ms)"
		% [best_new / 1000.0, best_old / 1000.0])
	assert_lt(best_new, best_old * 0.7, "the key without a property list a card")


# --------------------------------------------------------------- threads --

func _key_on_thread(game: MtgGame) -> String:
	return AiObservation.key(game, 0, [], true)


## The Deck Lab keys on eight threads: the names' first fill is raced
## (the table emptied first), and every thread's key is the one this
## thread makes after.
func test_eight_threads_key_at_once() -> void:
	var games: Array[MtgGame] = []
	for t in 8:
		before_each()
		_board(2 + t % 3, t % 4)
		games.append(g)
	AiObservation._names_lock.lock()
	AiObservation._names_by_script.clear()
	AiObservation._names_lock.unlock()
	var threads: Array[Thread] = []
	for t in 8:
		var thread := Thread.new()
		thread.start(_key_on_thread.bind(games[t]))
		threads.append(thread)
	for t in 8:
		var on_thread: String = threads[t].wait_to_finish()
		assert_eq(on_thread, OldKey.key(games[t], 0, [], true), "thread %d" % t)
