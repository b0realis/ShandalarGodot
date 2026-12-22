extends GameTest
## THE MPN 0.3 WRITER (campaign 2026-12-22, mcore; the MPN repository's
## issue 1). What a record written now says that an MPN/0.2 record did not:
##
##   a  `was`: a card is followed from the stack to play to its graveyard,
##      each new handle naming the one before — and never through a hand or
##      a library, never for a token, never where it would tell what a
##      masked face-down card is.
##   b  `order`: every card of a graveyard has its place, bottom to top; a
##      card that leaves renumbers nothing.
##   c  phasing is a status of a battlefield row, not a zone.
##   d  poison is one of a player's `counters`.
##   e  a `life` event for life gained, lost and paid — and none for damage
##      or mana burn, which have their own.
##
## Every record written here reads as MPN/0.3 and passes the strict
## validator. Played with real cards through the engine's own actions; the
## phasing cards are Mirage's (Pack 8), the buyback spell Tempest's (Pack 9).

var recorder: MpnRecorder
var trace: Array = []


const PACKS: Array[String] = ["pack-8", "pack-9"]


func before_all() -> void:
	CardPacks.set_enabled_many(PACKS, true)
	CardRegistry.ensure_loaded()


func after_all() -> void:
	CardPacks.set_enabled_many(PACKS, false)


func before_each() -> void:
	super.before_each()
	trace = []
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	if recorder != null: recorder.detach()
	recorder = null


func _watch() -> void:
	recorder = MpnRecorder.new(g)
	recorder.recorded.connect(func(kind: String, data: Dictionary) -> void: trace.append({"kind": kind, "data": data}))
	recorder.observe()


func _text() -> String:
	var text := MpnCodec.header_text(MpnArchive.metadata(g, "test", "public-match", 1))
	for i in trace.size(): text += MpnCodec.record_text(i + 1, trace[i].kind, trace[i].data)
	return text


## The record so far reads as the writer's version and is strictly valid.
func _parses() -> Dictionary:
	var text := _text()
	var parsed := MpnCodec.parse(text)
	assert_eq(String(parsed.error), "", "the record reads")
	assert_eq(String(parsed.get("version", "")), "MPN/0.3", "as MPN/0.3")
	var strict := MpnValidator.validate_bytes(text.to_utf8_buffer())
	assert_true(strict.ok, "and is strictly valid: " + MpnValidator.describe(strict, 5))
	assert_eq(strict.warnings, [], "without a warning")
	return parsed


func _events(kind: String) -> Array:
	return trace.filter(func(row: Dictionary) -> bool: return row.kind == kind)


## The record folded with no engine: the public state now, and every row a
## handle ever had (the last one).
func _folded() -> Dictionary:
	var state := {}
	var history := {}
	for row: Dictionary in trace:
		if row.kind != "state": continue
		MpnCodec.fold_patch(state, row.data)
		for card: Dictionary in row.data.get("objects", []): history[card.id] = card
	return {"state": state, "history": history}


## [param card]'s row in the public state now ({} when it has none).
func _row(card: CardInstance) -> Dictionary:
	recorder.observe()
	return _folded().state.objects.get(recorder._ref(card), {})


## Every `was` any row of the record ever carried: handle -> the handle it was.
func _links() -> Dictionary:
	var out := {}
	for row: Dictionary in trace:
		if row.kind != "state": continue
		for card: Dictionary in row.data.get("objects", []):
			if card.has("was"): out[card.id] = card.was
	return out


# ---------------------------------------------------------------- a: was ----

func test_a_creature_is_followed_from_the_stack_to_play_to_its_graveyard() -> void:
	var bear := give_hand(0, "Grizzly Bears")
	var bolt := give_hand(0, "Lightning Bolt")
	add_mana(0, Mtg.ManaColor.G, 2)
	add_mana(0, Mtg.ManaColor.R)
	_watch()
	assert_ok(g.cast_spell(0, bear))
	var on_stack := recorder._ref(bear)
	assert_ne(on_stack, "", "control: a handle on the stack")
	assert_false(_row(bear).has("was"), "cast from a hand: nothing public before it")
	resolve_stack()
	var in_play := recorder._ref(bear)
	assert_ne(in_play, on_stack, "a new object in play")
	assert_eq(String(_row(bear).get("was", "")), on_stack, "in play: it was the spell")
	assert_ok(g.cast_spell(0, bolt, [TargetRef.card(bear)]))
	var bolt_on_stack := recorder._ref(bolt)
	resolve_stack()
	assert_eq(bear.zone, Mtg.Zone.GRAVEYARD, "control: the Bears died")
	assert_eq(String(_row(bear).get("was", "")), in_play, "in the graveyard: it was the creature in play")
	assert_eq(String(_row(bolt).get("was", "")), bolt_on_stack, "the Bolt is followed through its own resolution")
	# The chain, read from the record alone.
	var read := _folded()
	var zones := PackedStringArray()
	var at := recorder._ref(bear)
	while at != "":
		assert_eq(String(read.history[at].name), "Grizzly Bears")
		zones.append(String(read.history[at].zone))
		at = String(read.history[at].get("was", ""))
	assert_eq(Array(zones), ["graveyard", "battlefield", "stack"], "its public life, newest first")
	for old: String in _links().values():
		assert_false(read.state.objects.has(old), "%s is no longer on the table" % old)
	assert_eq(_links().values().size(), 3, "the Bears twice, the Bolt once")
	_parses()


func test_a_card_is_never_followed_through_a_hand() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	_watch()
	var in_play := recorder._ref(bear)
	g.return_to_hand(bear)
	recorder.observe()
	assert_eq(recorder._ref(bear), "", "control: out of sight in the hand")
	add_mana(0, Mtg.ManaColor.G, 2)
	assert_ok(g.cast_spell(0, bear))
	assert_false(_row(bear).has("was"), "cast again: for all the record says, another Grizzly Bears")
	var on_stack := recorder._ref(bear)
	resolve_stack()
	assert_eq(String(_row(bear).get("was", "")), on_stack, "control: from there on it is followed again")
	assert_false(in_play in _links().values(), "nothing was the Bears that went to the hand")
	_parses()


func test_a_card_is_not_followed_into_or_out_of_a_hand_everyone_sees() -> void:
	put_battlefield(1, "Revelation")   # "Players play with their hands revealed."
	var bear := put_battlefield(0, "Grizzly Bears")
	assert_true(g.players[0].hand_revealed, "control: hands are public")
	_watch()
	var in_play := recorder._ref(bear)
	g.return_to_hand(bear)
	var in_hand := _row(bear)
	assert_eq(String(in_hand.get("zone", "")), "hand", "control: shown in the public hand")
	assert_false(in_hand.has("was"), "into a hand: no link, even a hand everyone sees")
	add_mana(0, Mtg.ManaColor.G, 2)
	assert_ok(g.cast_spell(0, bear))
	assert_eq(String(_row(bear).get("zone", "")), "stack")
	assert_false(_row(bear).has("was"), "out of a hand: no link either")
	assert_false(in_play in _links().values())
	assert_false(String(in_hand.id) in _links().values())
	_parses()


func test_a_card_is_not_followed_through_a_library() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	_watch()
	var in_play := recorder._ref(bear)
	g.return_permanent_to_library_top(bear)
	recorder.observe()
	g.draw_cards(0, 1)
	assert_eq(bear.zone, Mtg.Zone.HAND, "control: drawn again")
	add_mana(0, Mtg.ManaColor.G, 2)
	assert_ok(g.cast_spell(0, bear))
	resolve_stack()
	assert_false(in_play in _links().values(), "nothing was the Bears that went to the library")
	_parses()


func test_a_spell_bought_back_is_not_followed_through_the_hand() -> void:
	var whispers := give_hand(0, "Whispers of the Muse")   # {U}, buyback {5}: draw a card
	add_mana(0, Mtg.ManaColor.U, 7)
	_watch()
	assert_ok(g.cast_spell(0, whispers, [], 0, 1))
	assert_true(g.buyback_paid(whispers), "control: cast with its buyback")
	var first := recorder._ref(whispers)
	resolve_stack()
	assert_eq(whispers.zone, Mtg.Zone.HAND, "control: back in the hand, not in the graveyard")
	recorder.observe()
	assert_eq(recorder._ref(whispers), "", "out of sight")
	assert_ok(g.cast_spell(0, whispers, [], 0, 0))
	assert_false(_row(whispers).has("was"), "cast again from the hand: nothing links it to the first cast")
	var second := recorder._ref(whispers)
	resolve_stack()
	assert_eq(whispers.zone, Mtg.Zone.GRAVEYARD, "control: this time it went to the graveyard")
	assert_eq(String(_row(whispers).get("was", "")), second, "from its second cast it is followed")
	assert_false(first in _links().values(), "nothing was the spell that went back to the hand")
	_parses()


func test_a_token_was_nothing_and_becomes_nothing() -> void:
	var token: CardInstance = g.create_token(0, CardRegistry.get_card("Grizzly Bears"))[0]
	_watch()
	var in_play := recorder._ref(token)
	assert_false(_row(token).has("was"))
	g.sacrifice_permanent(token)
	recorder.observe()
	assert_eq(_links(), {}, "a token has no card to follow")
	assert_eq(recorder._ref(token), "", "control: it ceased")
	assert_ne(in_play, "")
	_parses()


func test_a_masked_face_down_card_is_never_followed() -> void:
	_watch()
	var hidden := g.exile_top_of_library(0)   # face down: Knowledge Vault's way
	var masked := _row(hidden)
	assert_eq(String(masked.get("name", "")), "Face-down card", "control: masked in exile")
	g.return_from_exile_to_play(hidden, 0)
	assert_eq(String(_row(hidden).get("zone", "")), "battlefield", "control: it came into play face up")
	assert_false(_row(hidden).has("was"), "a link would tell what the masked card was")
	assert_eq(_links(), {})
	# The control: a card exiled face up is followed there and back.
	var bear := put_battlefield(0, "Grizzly Bears")
	var in_play := recorder._ref(bear)
	g.exile_permanent(bear)
	var in_exile := _row(bear)
	assert_eq(String(in_exile.get("was", "")), in_play, "exiled face up: followed")
	g.return_from_exile_to_play(bear, 0)
	assert_eq(String(_row(bear).get("was", "")), String(in_exile.id), "and back")
	# Turned face down in exile, it is masked from then on.
	g.exile_permanent(bear)
	var again := recorder._ref(bear)
	bear.face_down = true
	recorder.observe()
	assert_eq(recorder._ref(bear), again, "control: the same object, now masked")
	g.return_from_exile_to_play(bear, 0)
	assert_false(_row(bear).has("was"), "out of the mask: no link")
	_parses()


# -------------------------------------------------------------- b: order ----

## P0's graveyard as the record orders it: names, bottom to top.
func _pile(pid: int) -> Array:
	recorder.observe()
	var rows: Array = []
	for row: Dictionary in _folded().state.objects.values():
		if String(row.zone) == "graveyard" and int(row.owner) == pid:
			assert_true(row.has("order"), "%s has its place" % row.name)
			rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.order) < int(b.order))
	var names: Array = []
	for row: Dictionary in rows: names.append(String(row.name))
	return names


func _engine_pile(pid: int) -> Array:
	var names: Array = []
	for card: CardInstance in g.players[pid].graveyard: names.append(card.data.card_name)
	return names


func test_a_graveyard_is_ordered_bottom_to_top() -> void:
	_watch()
	var cards: Array[CardInstance] = []
	for card_name: String in ["Lightning Bolt", "Dark Ritual", "Lightning Bolt"]:
		var spell := give_hand(0, card_name)
		cards.append(spell)
		var ritual := card_name == "Dark Ritual"
		add_mana(0, Mtg.ManaColor.B if ritual else Mtg.ManaColor.R)
		assert_ok(g.cast_spell(0, spell, [] if ritual else [TargetRef.player(1)]))
		resolve_stack()
	assert_eq(_pile(0), ["Lightning Bolt", "Dark Ritual", "Lightning Bolt"], "oldest at the bottom")
	assert_eq(_pile(0), _engine_pile(0), "as the engine's own pile lies")
	var orders := {}
	for row: Dictionary in _folded().state.objects.values():
		if String(row.zone) == "graveyard":
			assert_false(orders.has(int(row.order)), "no order twice")
			orders[int(row.order)] = true
		else:
			assert_false(row.has("order"), "%s in %s has no order" % [row.name, row.zone])
	# The middle card leaves: nothing else is told again.
	var before := trace.size()
	var top_order := int(_row(cards[2]).order)
	var bottom_order := int(_row(cards[0]).order)
	g.return_from_graveyard_to_hand(cards[1])
	assert_eq(_pile(0), ["Lightning Bolt", "Lightning Bolt"])
	assert_eq(int(_row(cards[2]).order), top_order, "the top keeps its number")
	assert_eq(int(_row(cards[0]).order), bottom_order, "and the bottom its own")
	for i in range(before, trace.size()):
		if trace[i].kind == "state":
			assert_false(trace[i].data.has("objects"), "no row is written again for a card that left")
	# A new card lands on top of what is there.
	var bear := put_battlefield(0, "Grizzly Bears")
	g.destroy(bear)
	assert_eq(_pile(0), ["Lightning Bolt", "Lightning Bolt", "Grizzly Bears"])
	assert_eq(_pile(0), _engine_pile(0))
	assert_gt(int(_row(bear).order), top_order)
	# The other seat's pile is its own.
	var theirs := put_battlefield(1, "Grizzly Bears")
	g.destroy(theirs)
	assert_eq(_pile(1), ["Grizzly Bears"])
	_parses()


# ------------------------------------------------------------ c: phasing ----

func test_phasing_is_a_status_and_the_handle_stays() -> void:
	var croc := put_battlefield(0, "Sandbar Crocodile")
	_watch()
	var handle := recorder._ref(croc)
	assert_false(_row(croc).has("phased_out"), "in phase: no status")
	advance_to_next_turn()
	advance_to_next_turn()   # P0's untap step: out
	assert_true(croc.phased_out, "control: phased out")
	var out := _row(croc)
	assert_eq(String(out.get("id", "")), handle, "the same handle")
	assert_eq(String(out.get("zone", "")), "battlefield", "it has not changed zones")
	assert_eq(out.get("phased_out"), true, "phased out")
	advance_to_next_turn()
	advance_to_next_turn()   # P0's next untap step: back in
	assert_false(croc.phased_out, "control: phased in")
	var back := _row(croc)
	assert_eq(String(back.get("id", "")), handle, "still the same handle")
	assert_eq(String(back.get("zone", "")), "battlefield")
	assert_false(back.has("phased_out"), "back in phase: the status is gone")
	for row: Dictionary in trace:
		if row.kind != "state": continue
		for card: Dictionary in row.data.get("objects", []):
			assert_ne(String(card.zone), "phased_out", "no record names a phased_out zone")
			assert_false(card.has("was"), "phasing is no zone change: nothing to follow")
	_parses()


# ------------------------------------------------------------- d: poison ----

func test_poison_is_one_of_a_players_counters() -> void:
	_watch()
	assert_eq(_folded().state.players[0].get("counters"), {}, "none: an empty object")
	g.add_poison(1, 2)
	recorder.observe()
	var players: Array = _folded().state.players
	assert_eq(players[1].get("counters"), {"poison": 2})
	assert_eq(players[0].get("counters"), {})
	for row: Dictionary in trace:
		if row.kind != "state": continue
		for seat: Dictionary in row.data.get("players", []):
			assert_false(seat.has("poison"), "no poison field in MPN/0.3")
	_parses()


# --------------------------------------------------------------- e: life ----

func test_life_gained_lost_and_paid_is_told_with_its_cause() -> void:
	var stream := give_hand(0, "Stream of Life")
	var greed := put_battlefield(0, "Greed")
	add_mana(0, Mtg.ManaColor.G, 4)
	add_mana(0, Mtg.ManaColor.B, 1)
	_watch()
	assert_ok(g.cast_spell(0, stream, [TargetRef.player(0)], 3))
	resolve_stack()
	assert_eq(g.players[0].life, 23, "control: gained 3")
	assert_ok(g.activate_ability(0, greed, 0))
	resolve_stack()
	assert_eq(g.players[0].life, 21, "control: paid 2")
	g.adjust_life(1, -3)   # an effect's "loses 3 life"
	recorder.observe()
	var told := _events("life")
	assert_eq(told.size(), 3, "one event a change")
	assert_eq(told[0].data, {"player": "P1", "change": 3, "cause": "gain"})
	assert_eq(told[1].data, {"player": "P1", "change": -2, "cause": "payment"})
	assert_eq(told[2].data, {"player": "P2", "change": -3, "cause": "loss"})
	# The state before each event already shows the new total.
	var life := [20, 20]
	for row: Dictionary in trace:
		if row.kind == "state" and row.data.has("players"):
			for pid in 2: life[pid] = int(row.data.players[pid].life)
		elif row.kind == "life" and is_same(row, told[0]):
			assert_eq(life[0], 23, "the total is in the state, the event explains it")
	_parses()


func test_damage_and_mana_burn_have_their_own_events_and_no_life_event() -> void:
	g.rules.set_fork("mana_burn", true)
	var bolt := give_hand(0, "Lightning Bolt")
	add_mana(0, Mtg.ManaColor.R, 3)
	_watch()
	assert_ok(g.cast_spell(0, bolt, [TargetRef.player(1)]))
	resolve_stack()
	assert_eq(g.players[1].life, 17, "control: 3 damage")
	advance_to_step(Mtg.Step.COMBAT_BEGIN)
	advance_to_next_turn()
	assert_lt(g.players[0].life, 20, "control: the unspent mana burned")
	assert_eq(_events("damage").size(), 1)
	assert_gte(_events("mana_burn").size(), 1)
	assert_eq(_events("life").size(), 0, "neither is told twice")
	_parses()


func test_a_gain_that_does_not_happen_is_not_told() -> void:
	g.players[0].cant_gain_life = true
	_watch()
	g.adjust_life(0, 4)
	g.adjust_life(0, 0)
	recorder.observe()
	assert_eq(g.players[0].life, 20, "control: no life gained")
	assert_eq(_events("life").size(), 0)


# ------------------------------------------------- the rows kept in step ----

func test_the_kept_row_follows_its_order_its_status_and_its_was() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	var croc := put_battlefield(0, "Sandbar Crocodile")
	_watch()
	g.destroy(bear)
	recorder.observe()
	assert_eq(recorder._row_of(bear), recorder._card(bear), "in the graveyard: the kept row is the fresh one")
	assert_true(recorder._card(bear).has("order"))
	assert_true(recorder._card(bear).has("was"))
	croc.phased_out = true
	recorder.observe()
	assert_eq(recorder._row_of(croc), recorder._card(croc), "phased out: the kept row is the fresh one")
	assert_eq(recorder._card(croc).get("phased_out"), true)
