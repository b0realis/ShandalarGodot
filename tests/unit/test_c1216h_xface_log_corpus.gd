extends GameTest
## THE LOG READ BY THE OTHER SEAT DOES NOT DEPEND ON WHAT A MASK HIDES
## (bug campaign 2026-12-16, xface; campaign-1216 fface's plan, item 3).
##
## A face-down permanent has no name (CR 708.2); only its controller may look
## at it (CR 708.5). So what seat 0 reads in the log while seat 1's Illusionary
## Mask creature is face down must be the same whatever card lies under the
## mask: a substitution test (docs/fair-play.md's shape, for the log). Each
## run is played twice — the mask hiding a Craw Wurm, the NAMESAKE of seat
## 0's open Craw Wurm beside it, and the mask hiding a Shivan Dragon (the same
## mana value, so no printed-cost reader can tell the two apart either) — and
## seat 0's lines, written while the mask is still on, are compared. A line
## that names the masked card differs (a leak); a line about the open Craw
## Wurm that the redaction renamed differs too (the namesake fault: "Giant
## Growth gives a face-down creature +3/+3" about seat 0's own open card).
##
## The corpus: every targeted spell, Aura and activated ability of the pool
## (packs 2–10 on), aimed at seat 0's OPEN Craw Wurm ([method _aim_twin]
## true) or at seat 1's masked creature (false, the subclass
## test_c1216h_xface_log_corpus_masked.gd), and one combat in which the open
## Craw Wurm attacks and the mask blocks it.

const PACKS := ["pack-2", "pack-3", "pack-4", "pack-5", "pack-6", "pack-7", "pack-8", "pack-9", "pack-10"]
const TWIN := "Craw Wurm"
const OTHER := "Shivan Dragon"

## Cards whose log line was still to be converted in another file (none
## now: Subdue's `X subdues Y` names its creature through MtgGame.log_name
## since the lead merged both fixers). Add an entry only while a line is
## waiting for its conversion.
const CONVERTED_ELSEWHERE := []

var masked: CardInstance
var open_twin: CardInstance
var seen: Array = []


func before_all() -> void:
	for id in PACKS: CardPacks.set_enabled(id, true)
	CardRegistry.ensure_loaded()


func after_all() -> void:
	for id in PACKS: CardPacks.set_enabled(id, false)


## Which permanent the corpus aims at: seat 0's open Craw Wurm.
func _aim_twin() -> bool:
	return true


## What seat 0 reads of the line: the line itself, or its public sentence
## when it is another seat's secret. Only while the mask is on and seat 1
## controls it: a seat that gains control of a face-down permanent may look
## at it (CR 708.5), so Control Magic's `P0 gains control of Craw Wurm` is
## seat 0's to read.
func _on_line(line: String, meta: Dictionary) -> void:
	if masked == null or not masked.face_down or masked.zone != Mtg.Zone.BATTLEFIELD \
			or masked.controller_id == 0:
		return
	var shown := line
	if meta.has("private_to") and int(meta["private_to"]) != 0:
		shown = String(meta.get("public", "(hidden)"))
	seen.append(shown)


func _fresh(hidden: String) -> void:
	before_each()
	seen = []
	advance_to_step(Mtg.Step.MAIN1)
	for land in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
		put_battlefield(0, land)
	put_battlefield(0, "Grizzly Bears")
	open_twin = put_battlefield(0, TWIN)
	put_battlefield(1, "Gray Ogre")
	give_hand(0, "Forest")
	masked = give_hand(1, hidden)
	g.put_from_hand_face_down(masked, 1)
	g.log_appended.connect(_on_line)


func _refs(effects: Array, source: CardInstance, x: int, aim: CardInstance) -> Array:
	var refs: Array = []
	var aimed := false
	for e in effects:
		if e == null or e.target_spec == null or not e.target_spec.is_supplied_by_caster(): continue
		var want := maxi(1, e.target_range_at(g, source, x, refs).x)
		var legal := g.legal_targets_at(e.target_spec, source, x, refs)
		var group: Array = []
		for ref: TargetRef in legal:
			if not aimed and not ref.is_player and ref.instance_id == aim.id:
				group.append(ref)
				aimed = true
		for ref: TargetRef in legal:
			if group.size() >= want: break
			if ref.is_player or ref.instance_id != aim.id: group.append(ref)
		if group.size() < want: return []
		refs.append_array(group)
	return refs if aimed else []


func _mana() -> void:
	for c in [Mtg.ManaColor.W, Mtg.ManaColor.U, Mtg.ManaColor.B, Mtg.ManaColor.R, Mtg.ManaColor.G, Mtg.ManaColor.C]:
		add_mana(0, c, 6)


func _settle() -> void:
	for _i in 40:
		if g.game_over or g.stack.is_empty(): break
		g.pass_priority(g.priority_player)


static func _caster_targets(effects: Array) -> bool:
	for e in effects:
		if e != null and e.target_spec != null and e.target_spec.is_supplied_by_caster():
			return true
	return false


## One run of the spell (mode [param m]) or the ability ([param ability]
## >= 0) of [param card_name], with [param hidden] under the mask: seat 0's
## lines.
func _run(card_name: String, m: int, ability: int, hidden: String) -> Array:
	_fresh(hidden)
	var data := CardRegistry.get_card(card_name)
	var aim := open_twin if _aim_twin() else masked
	if ability < 0:
		var inst := give_hand(0, card_name)
		var refs: Array = []
		if data.is_aura():
			if data.aura_target != null and data.aura_target.is_legal(g, TargetRef.card(aim), inst): refs = [TargetRef.card(aim)]
		else:
			refs = _refs(data.modes[m]["effects"] if data.is_modal() else data.spell_effects, inst, 2, aim)
		if refs.is_empty(): return seen
		_mana()
		if g.cast_spell(0, inst, refs, 2, m) != "": return seen
	else:
		var inst := put_battlefield(0, card_name)
		var refs := _refs(data.activated_abilities[ability].effects, inst, 2, aim)
		if refs.is_empty(): return seen
		_mana()
		if g.activate_ability(0, inst, ability, refs, 2) != "": return seen
	_settle()
	return seen


func _combat(hidden: String) -> Array:
	_fresh(hidden)
	advance_to_next_turn()
	advance_to_next_turn()
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	if g.active_player == 0 and g.awaiting_attackers:
		g.declare_attackers(0, [open_twin.id])
		for _i in 10:
			if g.awaiting_blockers: break
			g.pass_priority(g.priority_player)
		if g.awaiting_blockers: g.declare_blockers(1, {masked.id: open_twin.id})
		_settle()
	return seen


func test_the_other_seat_reads_the_same_log_whatever_the_mask_hides() -> void:
	var differ: Array[String] = []
	var leaks: Array[String] = []
	var runs := 0
	var names: Array = CardRegistry.all_names()
	names.sort()
	var cases: Array = []   # [card, mode, ability]
	for card_name: String in names:
		var data := CardRegistry.get_card(card_name)
		if data == null: continue
		if not data.is_permanent_type() or data.is_aura():
			for m in (data.modes.size() if data.is_modal() else 1):
				if data.is_aura() and data.aura_target == null: continue
				if not data.is_aura() and not _caster_targets(data.modes[m]["effects"] if data.is_modal() else data.spell_effects): continue
				cases.append([card_name, m, -1])
		for i in data.activated_abilities.size():
			if _caster_targets(data.activated_abilities[i].effects):
				cases.append([card_name, 0, i])
	cases.append(["(combat)", 0, -2])
	for case in cases:
		if String(case[0]) in CONVERTED_ELSEWHERE:
			continue
		var what := "%s%s" % [case[0], "" if int(case[2]) == -1 else (" ability %d" % int(case[2]))]
		var twin_view: Array = _combat(TWIN) if int(case[2]) == -2 else _run(case[0], int(case[1]), int(case[2]), TWIN)
		var other_view: Array = _combat(OTHER) if int(case[2]) == -2 else _run(case[0], int(case[1]), int(case[2]), OTHER)
		runs += 1
		for line: String in other_view:
			if line.contains(OTHER): leaks.append("%s: %s" % [what, line])
		if twin_view != other_view:
			for i in maxi(twin_view.size(), other_view.size()):
				var a: String = twin_view[i] if i < twin_view.size() else "(none)"
				var b: String = other_view[i] if i < other_view.size() else "(none)"
				if a != b:
					differ.append("%s: %s  /  %s" % [what, a, b])
	gut.p("runs %d, differ %d, leaks %d" % [runs, differ.size(), leaks.size()])
	for d in differ: gut.p("DIFFER " + d)
	for l in leaks: gut.p("LEAK " + l)
	assert_gt(runs, 300, "the corpus ran")
	assert_eq(differ.size(), 0, "seat 0's log depends on the masked card")
	assert_eq(leaks.size(), 0, "seat 0's log names the masked card")
