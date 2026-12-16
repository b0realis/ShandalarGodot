extends GameTest
## A FACE-DOWN PERMANENT'S NAME IN THE LOG, AND ITS REVEAL (bug campaign
## 2026-12-16, xface).
##
## KNOWN-1 — the log names each card as the reading seat may see it, BY THE
## OBJECT: a writer names a permanent through [method MtgGame.log_name] and
## [method MtgGame.log_line] words the line for each audience. The masked
## creature's name is its controller's (CR 708.5); an open namesake keeps its
## own (the text redaction renamed it: `A face-down creature gets 1 +1/+1
## counter(s)` about seat 0's open Craw Wurm, private to seat 1). A masked
## creature that has phased out is still face down (CR 702.26), and `X phases
## out` named it to everyone. The delayed triggers' texts (the end-of-combat
## destruction on a Spell Chain, Bounty of the Hunt's cleanup on an effect
## card) name it to nobody.
## KNOWN-2 — CR 708.9: a face-down permanent that leaves the battlefield is
## revealed to every player (`information_revealed` to everyone, a public log
## line, the LAN seat's journal).
## hlan-3 — a LAN seat's journal tells a coin flip and a mana burn.
## hai (suspected) — the computer's refused-cast lines keep a hand card's
## name out of the public line.

const TWIN := "Craw Wurm"

var masked: CardInstance
var twin: CardInstance
var reveals: Array = []


func before_all() -> void:
	CardPacks.set_enabled("pack-5", true)   # Bounty of the Hunt
	CardRegistry.ensure_loaded()


func after_all() -> void:
	CardPacks.set_enabled("pack-5", false)


func before_each() -> void:
	super()
	reveals = []
	g.information_revealed.connect(func(viewer: int, title: String, names: Array) -> void:
		reveals.append({"viewer": viewer, "title": title, "names": names.duplicate()}))
	advance_to_step(Mtg.Step.MAIN1)
	twin = put_battlefield(0, TWIN)
	masked = give_hand(1, TWIN)
	g.put_from_hand_face_down(masked, 1)
	assert_true(masked.face_down and masked.zone == Mtg.Zone.BATTLEFIELD, "control: masked")


## The log as seat [param seat] reads it, from line [param from].
func _read(seat: int, from := 0) -> Array:
	var out: Array = []
	for i in range(from, g.log_lines.size()):
		var meta: Dictionary = g.log_meta[i]
		if meta.has("private_to") and int(meta["private_to"]) != seat:
			out.append(String(meta.get("public", "")))
		else:
			out.append(g.log_lines[i])
	return out


func _has(lines: Array, text: String) -> bool:
	for line in lines:
		if String(line).contains(text): return true
	return false


# ------------------------------------------------------------ KNOWN-1 --

func test_a_line_about_the_open_namesake_keeps_its_name() -> void:
	var at := g.log_lines.size()
	g.add_counters(twin, "+1/+1", 1)
	assert_true(_has(_read(0, at), "Craw Wurm gets 1 +1/+1 counter(s)"), "its own controller reads its name: %s" % [_read(0, at)])
	assert_true(_has(_read(1, at), "Craw Wurm gets 1 +1/+1 counter(s)"), "and so does the other seat")
	assert_false(g.log_meta[at].has("private_to"), "an open card's line is nobody's secret")


func test_a_line_about_the_masked_creature_is_its_controllers() -> void:
	var at := g.log_lines.size()
	g.add_counters(masked, "+1/+1", 1)
	assert_eq(g.log_lines[at], "Craw Wurm gets 1 +1/+1 counter(s) (now 1)", "the audit trail names it")
	assert_eq(int(g.log_meta[at].get("private_to", -1)), 1, "its controller's secret")
	assert_eq(_read(0, at)[0], "A face-down creature gets 1 +1/+1 counter(s) (now 1)")
	assert_eq(_read(1, at)[0], "Craw Wurm gets 1 +1/+1 counter(s) (now 1)")


func test_a_pump_on_each_names_each_as_the_seat_may_see_it() -> void:
	for aim in [twin, masked]:
		var growth := give_hand(0, "Giant Growth")
		add_mana(0, Mtg.ManaColor.G)
		var at := g.log_lines.size()
		assert_ok(g.cast_spell(0, growth, [TargetRef.card(aim)]))
		resolve_stack()
		var seen := _read(0, at)
		if aim == twin:
			assert_true(_has(seen, "Giant Growth gives Craw Wurm +3/+3"), "seat 0's own open card: %s" % [seen])
		else:
			assert_true(_has(seen, "Giant Growth gives a face-down creature +3/+3"), "the mask: %s" % [seen])
			assert_true(_has(_read(1, at), "Giant Growth gives Craw Wurm +3/+3"), "its controller reads it")


func test_combat_names_the_open_attacker_and_hides_the_masked_blocker() -> void:
	advance_to_next_turn()
	advance_to_next_turn()
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_eq(g.active_player, 0)
	var at := g.log_lines.size()
	assert_ok(g.declare_attackers(0, [twin.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {masked.id: twin.id}))
	var mine := _read(0, at)
	assert_true(_has(mine, "P0 attacks with: Craw Wurm"), "its own attacker: %s" % [mine])
	assert_true(_has(mine, "A face-down creature blocks Craw Wurm"), "the mask blocks it: %s" % [mine])
	assert_true(_has(_read(1, at), "Craw Wurm blocks Craw Wurm"), "the mask's controller reads both")


func test_a_line_naming_both_seats_masks_is_nobodys() -> void:
	var mine := give_hand(0, "Shivan Dragon")
	g.put_from_hand_face_down(mine, 0)
	var at := g.log_lines.size()
	g.log_line("%s and %s exchange glances" % [g.call("log_name", mine), g.call("log_name", masked)])
	assert_eq(g.log_lines[at], "Shivan Dragon and Craw Wurm exchange glances")
	assert_eq(int(g.log_meta[at]["private_to"]), MtgGame.FACE_DOWN_NOBODY)
	assert_eq(String(g.log_meta[at]["public"]), "A face-down creature and a face-down creature exchange glances")


func test_a_masked_creature_that_phases_out_stays_nameless() -> void:
	var at := g.log_lines.size()
	assert_true(g.phase_out(masked), "Reality Ripple's shape")
	assert_true(masked.face_down, "phasing reveals nothing (CR 702.26)")
	assert_false(_has(_read(0, at), TWIN), "seat 0 never reads the masked card's name: %s" % [_read(0, at)])
	assert_true(_has(_read(1, at), "Craw Wurm phases out"), "its controller does")
	assert_true(reveals.is_empty(), "no reveal is due")
	# A line written by an unconverted writer while it is phased out.
	at = g.log_lines.size()
	g.log_line("%s waits" % masked.data.card_name)
	assert_eq(_read(0, at)[0], "A face-down creature waits", "the text fallback walks the phased-out too")


## Thicket Basilisk is blocked by the mask, then leaves before damage: the
## mask deals and is dealt none, stays face down, and its end-of-combat
## destruction waits on the chain (hlan "Outside": its line named it).
func test_the_end_of_combat_destruction_does_not_name_the_mask() -> void:
	advance_to_next_turn()
	advance_to_next_turn()
	var basilisk := put_battlefield(0, "Thicket Basilisk")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_eq(g.active_player, 0)
	assert_ok(g.declare_attackers(0, [basilisk.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	var at := g.log_lines.size()
	assert_ok(g.declare_blockers(1, {masked.id: basilisk.id}))
	resolve_stack()
	g.return_to_hand(basilisk)
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_true(masked.face_down, "control: no damage turned it up")
	assert_false(_has(_read(0, at), TWIN), "seat 0's log: %s" % [_read(0, at)])
	assert_true(_has(_read(1, at), "Craw Wurm will be destroyed at end of combat"), "its controller's: %s" % [_read(1, at)])
	var said := ""
	for item in g.stack:
		said += item.description
	assert_true(said.contains("destroy a face-down creature"), "the trigger on the chain: %s" % said)
	assert_false(said.contains(TWIN), "names nobody's hidden card")


func test_bounty_of_the_hunts_cleanup_does_not_name_the_mask() -> void:
	var bounty := give_hand(0, "Bounty of the Hunt")
	add_mana(0, Mtg.ManaColor.G, 5)
	assert_ok(g.cast_spell(0, bounty, [TargetRef.card(masked)]))
	resolve_stack()
	assert_true(masked.face_down, "control: still masked")
	var notes := EffectNotes.loose(g, 0)
	assert_false(notes.is_empty(), "the cleanup triggers wait")
	for note in notes:
		assert_false(String(note["text"]).contains(TWIN), "an effect card names the mask: %s" % note["text"])


# ------------------------------------------------------------ KNOWN-2 --

func _leaves(way: String) -> void:
	match way:
		"destroyed": g.destroy(masked)
		"sacrificed": g.sacrifice_permanent(masked)
		"bounced": g.return_to_hand(masked)
		"top of library": g.return_permanent_to_library_top(masked)
		"exiled": g.exile_permanent(masked)
		"anted":
			g.ante_enabled = true
			assert_true(g.move_to_ante(masked))


func test_every_way_out_reveals_it_to_everyone() -> void:
	for way in ["destroyed", "sacrificed", "bounced", "top of library", "exiled", "anted"]:
		before_each()
		var at := g.log_lines.size()
		_leaves(way)
		assert_ne(masked.zone, Mtg.Zone.BATTLEFIELD, "%s: it left" % way)
		assert_eq(reveals.size(), 1, "%s: one reveal (CR 708.9)" % way)
		if reveals.size() == 1:
			assert_eq(int(reveals[0]["viewer"]), -1, "%s: to every player" % way)
			assert_eq(reveals[0]["names"], [TWIN], way)
		assert_true(_has(_read(0, at), "A face-down creature is revealed: Craw Wurm"),
			"%s: the other seat's log says it: %s" % [way, _read(0, at)])


func test_a_token_or_an_open_card_is_not_revealed() -> void:
	g.destroy(twin)
	assert_true(reveals.is_empty(), "an open card has nothing to reveal")


# ---------------------------------------------------------- the LAN seat --

func _referee() -> SgPracticeMatch:
	var duel := SgPracticeMatch.new(42)
	duel.game = g
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	g.interactive_choices = true
	duel.view(0)
	duel.view(1)
	return duel


func _journal(duel: SgPracticeMatch, seat: int) -> Array:
	var out: Array = []
	for entry in duel.view(seat).journal: out.append(String(entry.text))
	return out


func test_a_lan_seat_reads_the_reveal_in_its_journal() -> void:
	for way in ["bounced", "top of library", "exiled", "destroyed"]:
		before_each()
		var duel := _referee()
		var before := _journal(duel, 0).size()
		_leaves(way)
		var seen := _journal(duel, 0).slice(before)
		assert_true(_has(seen, "A face-down creature is revealed: Craw Wurm"), "%s: %s" % [way, seen])


func test_a_lan_seat_reads_a_coin_flip_and_a_mana_burn() -> void:
	var duel := _referee()
	var before := _journal(duel, 1).size()
	g.flip_coin(0)
	g.rules.mana_burn = true
	add_mana(0, Mtg.ManaColor.R, 3)
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	for seat in 2:
		var seen := _journal(duel, seat).slice(before if seat == 1 else 0)
		assert_true(_has(seen, "P0 flips a coin: "), "seat %d reads the flip: %s" % [seat, seen])
		assert_true(_has(seen, "Mana Burn! P0 loses 3 life."), "seat %d reads the burn: %s" % [seat, seen])
