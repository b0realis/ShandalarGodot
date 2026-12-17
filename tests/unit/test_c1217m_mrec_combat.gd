extends GameTest
## WHO FIGHTS WHOM, AS THE RECORD SAYS IT (campaign 1217m, mrec; the MPN
## findings mpn-1..4 of 2026-12-16). The numbers a record gave were right;
## its `combat` said the wrong creatures were attacking and blocking:
##
##   mpn-1  a creature that died stayed in `combat` as a graveyard object
##          (an attacker, or at either end of a pair) until the combat ended.
##   mpn-2  a creature blocking two attackers (Two-Headed Giant of Foriys)
##          was written blocking only the first.
##   mpn-3  a band blocked through one member was written blocked only
##          there, and nothing said the creatures attacked as a band.
##   mpn-4  a `block` named no player, so the move list could not tag a
##          defender's block.
##
## Each test also reads the whole record back: every state it folds to
## names only creatures in play in its combat (spec §5).

var recorder: MpnRecorder
var trace: Array = []


func before_each() -> void:
	super.before_each()
	trace = []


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


func _events(kind: String) -> Array:
	return trace.filter(func(row: Dictionary) -> bool: return row.kind == kind)


## The record parses, and at every record the folded state's combat names
## only objects that are on the battlefield in that same state.
func _read_back() -> Array:
	var parsed := MpnCodec.parse(_text())
	assert_eq(String(parsed.error), "", "the record reads")
	var state := {}
	var stale: Array = []
	for record: Dictionary in parsed.get("records", []):
		if record.kind != "state": continue
		MpnCodec.fold_patch(state, record.data)
		var combat: Dictionary = state.get("combat", {})
		var named: Array = []
		named.append_array(combat.get("attackers", []))
		for pair in combat.get("blocks", []): named.append_array(pair)
		for handle in named:
			var row: Dictionary = state.objects.get(handle, {})
			if String(row.get("zone", "")) != "battlefield":
				stale.append("%s (%s, %s)" % [handle, row.get("name", "?"), row.get("zone", "gone")])
	assert_eq(stale, [], "combat names only creatures in play")
	return parsed.get("records", [])


func _blocks_now() -> Array:
	return recorder.snapshot().combat.blocks


# ------------------------------------------------- mpn-1: the dead leave ----

func test_a_trade_leaves_no_dead_creature_in_the_combat() -> void:
	# Probe s01: Grizzly Bears blocked by Gray Ogre, both die.
	var bears := put_battlefield(0, "Grizzly Bears")
	var ogre := put_battlefield(1, "Gray Ogre")
	_watch()
	run_combat([bears.id], {ogre.id: bears.id})
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD, "control: the Bears died")
	assert_eq(ogre.zone, Mtg.Zone.GRAVEYARD, "control: the Ogre died")
	assert_true(g.combat.attackers.has(bears.id), "control: the engine still counts the Bears until the phase ends")
	assert_eq(recorder.snapshot().combat, {"attackers": [], "blocks": []})
	_read_back()


func test_a_surviving_attacker_stays_and_its_dead_blocker_goes() -> void:
	var wurm := put_battlefield(0, "Craw Wurm")       # 6/4
	var bears := put_battlefield(1, "Grizzly Bears")  # 2/2
	_watch()
	run_combat([wurm.id], {bears.id: wurm.id})
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD, "control: the Bears died")
	assert_eq(recorder.snapshot().combat, {"attackers": [recorder._ref(wurm)], "blocks": []})
	_read_back()


func test_a_surviving_blocker_stays_and_no_pair_names_its_dead_attacker() -> void:
	var bears := put_battlefield(0, "Grizzly Bears")
	var wurm := put_battlefield(1, "Craw Wurm")
	_watch()
	run_combat([bears.id], {wurm.id: bears.id})
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD, "control: the Bears died")
	assert_true(g.combat.blocks.has(wurm.id), "control: the engine still counts the Wurm as blocking")
	assert_eq(recorder.snapshot().combat, {"attackers": [], "blocks": []})
	_read_back()


# ------------------------------------- mpn-2: one blocker, two attackers ----

func test_a_giant_blocking_two_attackers_is_one_pair_for_each() -> void:
	# Probe s04: the engine keeps the second in `extra_blocks`.
	var ogre := put_battlefield(0, "Gray Ogre")
	var bears := put_battlefield(0, "Grizzly Bears")
	var giant := put_battlefield(1, "Two-Headed Giant of Foriys")   # 4/4
	_watch()
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [ogre.id, bears.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {giant.id: [ogre.id, bears.id]}))
	var o_giant := recorder._ref(giant)
	var pairs := [[o_giant, recorder._ref(ogre)], [o_giant, recorder._ref(bears)]]
	assert_eq(_blocks_now(), pairs)
	# The same pairs the `block` events give, in their order.
	var told: Array = []
	for row in _events("block"): told.append([row.data.blocker, row.data.attacker])
	assert_eq(told, pairs)
	# The graphical player then has the Giant blocking both.
	var records := _read_back()
	var shown := MpnProjection.new()
	shown.ingest(MpnCodec.state_at(records, records.size() - 1), MpnArchive.metadata(g, "test", "public-match", 1))
	var local_giant := shown.local_id(o_giant)
	assert_eq(shown.combat.attackers_blocked_by(local_giant),
		[shown.local_id(pairs[0][1]), shown.local_id(pairs[1][1])] as Array[int])
	# Whoever dies in the damage step leaves the combat with it.
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_eq(giant.zone, Mtg.Zone.GRAVEYARD, "control: the attackers' 4 killed the Giant")
	_read_back()


# ---------------------------------- mpn-3: a band blocked through one ----

func test_a_band_blocked_through_one_member_is_a_pair_for_every_member() -> void:
	# Probe s05: Hill Giant blocks the Bears, and so the whole band
	# (CR 702.22h) — the engine's BLOCKED events name both.
	var hero := put_battlefield(0, "Benalish Hero")
	var bears := put_battlefield(0, "Grizzly Bears")
	var giant := put_battlefield(1, "Hill Giant")
	_watch()
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [hero.id, bears.id], [[hero.id, bears.id]]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {giant.id: bears.id}))
	var o_giant := recorder._ref(giant)
	var pairs := [[o_giant, recorder._ref(hero)], [o_giant, recorder._ref(bears)]]
	assert_eq(_blocks_now(), pairs)
	var told: Array = []
	for row in _events("block"): told.append([row.data.blocker, row.data.attacker])
	assert_eq(told, pairs, "the state says what the block events say")
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_eq(hero.zone, Mtg.Zone.GRAVEYARD, "control: the Giant's 3 went to the Hero")
	assert_eq(giant.zone, Mtg.Zone.GRAVEYARD, "control: the band's 3 killed the Giant")
	assert_eq(recorder.snapshot().combat, {"attackers": [recorder._ref(bears)], "blocks": []})
	_read_back()


func test_a_band_is_told_in_a_comment_right_after_its_attack() -> void:
	var hero := put_battlefield(0, "Benalish Hero")
	var bears := put_battlefield(0, "Grizzly Bears")
	_watch()
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [hero.id, bears.id], [[hero.id, bears.id]]))
	var kinds: Array = trace.map(func(row: Dictionary) -> String: return row.kind)
	var at := kinds.find("attack")
	assert_gt(at, -1, "the attack is told")
	assert_eq(kinds.slice(at, at + 2), ["attack", "comment"])
	if at > -1 and at + 1 < trace.size():
		assert_eq(trace[at + 1].data, {"text": "Benalish Hero and Grizzly Bears attack as a band."})
	assert_eq(_events("comment").size(), 1, "one comment for one band")
	_read_back()


func test_a_band_of_three_is_named_in_one_sentence() -> void:
	var first := put_battlefield(0, "Benalish Hero")
	var second := put_battlefield(0, "Benalish Hero")
	var bears := put_battlefield(0, "Grizzly Bears")
	var ogre := put_battlefield(0, "Gray Ogre")   # attacks on its own
	_watch()
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [first.id, second.id, bears.id, ogre.id], [[first.id, second.id, bears.id]]))
	var comments := _events("comment")
	assert_eq(comments.size(), 1)
	if comments.size() == 1:
		assert_eq(comments[0].data.text, "Benalish Hero, Benalish Hero and Grizzly Bears attack as a band.")
	_read_back()


func test_an_attack_without_a_band_writes_no_comment() -> void:
	var hero := put_battlefield(0, "Benalish Hero")
	var bears := put_battlefield(0, "Grizzly Bears")
	_watch()
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [hero.id, bears.id]))
	assert_eq(_events("attack").size(), 1)
	assert_eq(_events("comment"), [])


# --------------------------------------------- mpn-4: the blocker's seat ----

func test_a_block_names_the_player_who_blocks() -> void:
	var bears := put_battlefield(0, "Grizzly Bears")
	var ogre := put_battlefield(1, "Gray Ogre")
	_watch()
	run_combat([bears.id], {ogre.id: bears.id})
	var blocks := _events("block")
	assert_eq(blocks.size(), 1)
	if blocks.size() == 1:
		assert_eq(blocks[0].data.get("player", ""), "P2", "the defender, seat 2, blocks")
		assert_eq(blocks[0].data.blocker, recorder._left_handle(ogre), "control: the Ogre's handle in play")
	# The other way round on the second seat's turn.
	var wurm := put_battlefield(1, "Craw Wurm")
	var wall := put_battlefield(0, "Wall of Stone")
	advance_to_next_turn()
	run_combat([wurm.id], {wall.id: wurm.id})
	blocks = _events("block")
	assert_eq(blocks.size(), 2)
	if blocks.size() == 2:
		assert_eq(blocks[1].data.get("player", ""), "P1", "seat 1 blocks on seat 2's turn")
	_read_back()
	# The players here are "P0" and "P1": the move list tags them P1 and P2.
	var said := MpnMoveList.text(MpnCodec.parse(_text()))
	assert_string_contains(said, "[P2] Gray Ogre blocks Grizzly Bears")
	assert_string_contains(said, "[P1] Wall of Stone blocks Craw Wurm")
