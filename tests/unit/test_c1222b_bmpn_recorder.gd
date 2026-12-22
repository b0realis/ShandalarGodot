extends GameTest
## A SPELL'S DAMAGE NAMES THE SPELL (campaign 2026-12-22b, bmpn-2). A spell
## that deals damage as it resolves has left the stack and has not landed:
## no public list holds it, the state before the `damage` event has removed
## its handle, and the event said `source: ""`. The move list puts damage
## with no source on the latest line (docs/mpn-move-list.md §7), so whenever
## anything came between a spell's cast and its resolution — City of Brass
## tapped to pay for it, a spell cast in answer — the spell's damage was
## told on that other line: "City of Brass deals 1 → B 17, A 7".
##
## The recorder keeps the handle a resolving spell had on the stack (for the
## `was` of the object it lands as): the `damage` names it. It was public,
## and an annotation may name a handle that has left (spec §5). The move
## list then tells the life on the spell's own line, by the rule it had.

var recorder: MpnRecorder
var trace: Array = []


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


## The record so far, read back: strictly valid, without a warning.
func _parsed() -> Dictionary:
	var text := MpnCodec.header_text({"Notation": MpnCodec.VERSION, "Visibility": "public", "Coverage": MpnCodec.COVERAGE,
		"Started": "2026-12-22T10:00:00Z", "Match": "m", "Player.P1": "Alice", "Player.P2": "Bob"})
	for i in trace.size(): text += MpnCodec.record_text(i + 1, trace[i].kind, trace[i].data)
	var parsed := MpnCodec.parse(text)
	assert_eq(String(parsed.error), "", "the record reads")
	var strict := MpnValidator.validate_bytes(text.to_utf8_buffer())
	assert_true(strict.ok, "and is strictly valid: " + MpnValidator.describe(strict, 5))
	assert_eq(strict.warnings, [], "without a warning")
	return parsed


## The words of the move list's last turn, line by line.
func _lines() -> Array:
	var turns: Array = MpnMoveList.read_game(_parsed())["turns"]
	var out: Array = []
	for line: Array in turns[-1]["lines"]: out.append(String(line[1]))
	return out


func _events(kind: String) -> Array:
	return trace.filter(func(row: Dictionary) -> bool: return row.kind == kind)


func test_a_resolving_spell_s_damage_names_the_handle_it_had_on_the_stack() -> void:
	var bolt := give_hand(0, "Lightning Bolt")
	var second := give_hand(0, "Lightning Bolt")
	var bears := put_battlefield(1, "Grizzly Bears")
	add_mana(0, Mtg.ManaColor.R, 2)
	_watch()
	assert_ok(g.cast_spell(0, bolt, [TargetRef.player(1)]))
	var on_stack := recorder._ref(bolt)
	assert_ne(on_stack, "", "control: the spell has a handle on the stack")
	resolve_stack()
	assert_eq(g.players[1].life, 17, "control: 3 damage")
	assert_ok(g.cast_spell(0, second, [TargetRef.card(bears)]))
	var second_on_stack := recorder._ref(second)
	var bears_in_play := recorder._ref(bears)
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD, "control: the Bears died")
	var told := _events("damage")
	assert_eq(told.size(), 2)
	assert_eq(told[0].data, {"amount": 3, "source": on_stack, "target": "P2"}, "the Bolt at a player: the spell is its source")
	assert_eq(told[1].data, {"amount": 3, "source": second_on_stack, "target": bears_in_play}, "the Bolt at a creature too")
	# The handle named is the one the state before had removed, and the
	# graveyard object says it was that spell.
	var state := {}
	for row: Dictionary in trace:
		if row.kind == "state": MpnCodec.fold_patch(state, row.data)
	assert_false(state.objects.has(on_stack), "the spell's handle left the table as it resolved")
	assert_eq(String(state.objects[recorder._ref(bolt)].get("was", "")), on_stack, "and its graveyard object was it")
	_parsed()


func test_a_spell_answered_by_a_spell_keeps_its_own_damage() -> void:
	var mine := give_hand(0, "Lightning Bolt")
	var theirs := give_hand(1, "Lightning Bolt")
	add_mana(0, Mtg.ManaColor.R)
	add_mana(1, Mtg.ManaColor.R)
	_watch()
	assert_ok(g.cast_spell(0, mine, [TargetRef.player(1)]))
	assert_ok(g.pass_priority(0))
	assert_ok(g.cast_spell(1, theirs, [TargetRef.player(0)]))
	resolve_stack()
	assert_eq([g.players[0].life, g.players[1].life], [17, 17], "control: both Bolts landed")
	assert_eq(_lines(), ["Lightning Bolt → B 17", "[B] Lightning Bolt → A 17"],
		"each Bolt's line tells the life it left: it read 'Lightning Bolt → B' and '[B] Lightning Bolt → A 17, B 17'")


func test_city_of_brass_between_a_spell_and_its_damage_tells_only_its_own() -> void:
	var city := put_battlefield(0, "City of Brass")
	var bolt := give_hand(0, "Lightning Bolt")
	add_mana(0, Mtg.ManaColor.R)
	_watch()
	assert_ok(g.cast_spell(0, bolt, [TargetRef.player(1)]))
	assert_ok(g.tap_for_mana(0, city, 3))   # tapped with the Bolt on the stack: its trigger resolves first
	resolve_stack()
	assert_eq([g.players[0].life, g.players[1].life], [19, 17], "control: the City hurt its player, the Bolt the other")
	assert_eq(_lines(), ["Lightning Bolt → B 17", "City of Brass deals 1 → A 19"],
		"each line tells its own damage: it read 'Lightning Bolt → B' and 'City of Brass deals 1 → A 19, B 17'")


func test_a_permanent_s_damage_names_it_as_before() -> void:
	var tim := put_battlefield(0, "Prodigal Sorcerer")
	_watch()
	var in_play := recorder._ref(tim)
	assert_ok(g.activate_ability(0, tim, 0, [TargetRef.player(1)]))
	resolve_stack()
	assert_eq(_events("damage")[0].data, {"amount": 1, "source": in_play, "target": "P2"}, "control: a permanent is named by its handle in play")
	assert_eq(_lines(), ["uses Prodigal Sorcerer → B 19"])


## A spell that went back to its owner's hand names nothing it deals later:
## the handle it had on the stack is forgotten with the sight of it.
func test_a_handle_kept_for_a_resolving_spell_is_gone_once_the_spell_is_hidden() -> void:
	var bolt := give_hand(0, "Lightning Bolt")
	add_mana(0, Mtg.ManaColor.R)
	_watch()
	assert_ok(g.cast_spell(0, bolt, [TargetRef.player(1)]))
	resolve_stack()
	assert_eq(bolt.zone, Mtg.Zone.GRAVEYARD)
	g.return_from_graveyard_to_hand(bolt)
	recorder.observe()
	assert_eq(recorder._source_ref(bolt), "", "in a hand: no handle, none kept")
	assert_eq(recorder._source_ref(null), "", "no card, no source")


# ---- bmpn-2 (b): a kill is marked on the line of the entry resolving ----


func test_a_fireball_s_kill_stays_on_its_line_with_city_of_brass_between() -> void:
	var city := put_battlefield(0, "City of Brass")
	var lions := put_battlefield(1, "Savannah Lions")
	var link := give_hand(0, "Spirit Link")
	add_mana(0, Mtg.ManaColor.W)
	assert_ok(g.cast_spell(0, link, [TargetRef.card(lions)]))
	resolve_stack()
	var fireball := give_hand(0, "Fireball")
	add_mana(0, Mtg.ManaColor.R, 2)
	_watch()
	assert_ok(g.cast_spell(0, fireball, [TargetRef.card(lions)], 1))
	assert_ok(g.tap_for_mana(0, city, 3))
	resolve_stack()
	assert_eq([lions.zone, link.zone], [Mtg.Zone.GRAVEYARD, Mtg.Zone.GRAVEYARD], "control: the Lions died and their Aura fell")
	assert_eq(_lines(), ["Fireball X=1 → Savannah Lions †; † Spirit Link", "City of Brass deals 1 → A 19"],
		"it read 'Fireball X=1 → Savannah Lions' and 'City of Brass deals 1; † Savannah Lions, Spirit Link → A 19'")


func test_two_bolts_in_a_row_mark_a_line_each() -> void:
	var ogre := put_battlefield(1, "Gray Ogre")
	var bears := put_battlefield(0, "Grizzly Bears")
	var mine := give_hand(0, "Lightning Bolt")
	var theirs := give_hand(1, "Lightning Bolt")
	add_mana(0, Mtg.ManaColor.R)
	add_mana(1, Mtg.ManaColor.R)
	_watch()
	assert_ok(g.cast_spell(0, mine, [TargetRef.card(ogre)]))
	assert_ok(g.pass_priority(0))
	assert_ok(g.cast_spell(1, theirs, [TargetRef.card(bears)]))
	resolve_stack()
	assert_eq([ogre.zone, bears.zone], [Mtg.Zone.GRAVEYARD, Mtg.Zone.GRAVEYARD], "control: both died")
	assert_eq(_lines(), ["Lightning Bolt → Gray Ogre †", "[B] Lightning Bolt → Grizzly Bears †"],
		"it read 'Lightning Bolt → Gray Ogre' and '[B] Lightning Bolt → Grizzly Bears †; † Gray Ogre'")
