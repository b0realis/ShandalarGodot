extends GameTest
## THE STACK'S OWN LOG LINES NAME THEIR CARD BY THE OBJECT (robustness
## campaign 2026-12-16, rengine-2).
##
## The bug campaign (xface) made the log name a card through
## [method MtgGame.log_name], so an OPEN card that shares its name with the
## other seat's Illusionary Mask creature keeps it. The stack objects' own
## lines — "casts", "activates", "Trigger:", "Resolving:", "Resolving
## trigger:", "is countered", "Resolving: X enters the battlefield" — still
## named their card by the text of [member StackItem.description], so the
## text redaction renamed the open card: its own controller read `P0
## activates a face-down creature: {T}: a face-down creature deals 1 damage
## to any target.` and the line was made private to the mask's controller.
## Each scene is played twice, the mask hiding the namesake and hiding a
## Shivan Dragon, and seat 0 must read the same log both times.

const OTHER := "Shivan Dragon"

var lines: Array = []


func _on_line(msg: String, meta: Dictionary) -> void:
	lines.append([msg, meta.duplicate()])


## The lines as seat [param seat] reads them.
func _seen_by(seat: int) -> Array:
	var out: Array = []
	for row in lines:
		var meta: Dictionary = row[1]
		if meta.has("private_to") and int(meta["private_to"]) != seat:
			out.append(String(meta.get("public", "")))
		else:
			out.append(String(row[0]))
	return out


func _private_lines() -> Array:
	var out: Array = []
	for row in lines:
		if (row[1] as Dictionary).has("private_to"): out.append(row[0])
	return out


func _has(seen: Array, text: String) -> bool:
	for line in seen:
		if String(line).contains(text): return true
	return false


func _fresh(hidden: String) -> void:
	before_each()
	g.rules.set_preset("modern")
	lines = []
	g.log_appended.connect(_on_line)
	advance_to_step(Mtg.Step.MAIN1)
	var inst := give_hand(1, hidden)
	g.put_from_hand_face_down(inst, 1)
	inst.summoning_sick = false
	lines.clear()


## The open Prodigal Sorcerer is activated twice (once its target leaves
## first), a second one is cast and resolves, a third is cast and countered.
func _sorcerer_scene(hidden: String) -> Array:
	_fresh(hidden)
	var mine := put_battlefield(0, "Prodigal Sorcerer")
	var ogre := put_battlefield(1, "Gray Ogre")
	assert_ok(g.activate_ability(0, mine, 0, [TargetRef.card(ogre)]))
	resolve_stack()
	var other := put_battlefield(0, "Prodigal Sorcerer")
	var bears := put_battlefield(1, "Grizzly Bears")
	assert_ok(g.activate_ability(0, other, 0, [TargetRef.card(bears)]))
	g.destroy(bears)   # SETUP: its only target leaves before it resolves
	resolve_stack()
	var second := give_hand(0, "Prodigal Sorcerer")
	add_mana(0, Mtg.ManaColor.U, 1)
	add_mana(0, Mtg.ManaColor.C, 2)
	assert_ok(g.cast_spell(0, second, []))
	resolve_stack()
	var third := give_hand(0, "Prodigal Sorcerer")
	add_mana(0, Mtg.ManaColor.U, 1)
	add_mana(0, Mtg.ManaColor.C, 2)
	assert_ok(g.cast_spell(0, third, []))
	var counter := give_hand(1, "Counterspell")
	add_mana(1, Mtg.ManaColor.U, 2)
	assert_ok(g.pass_priority(0))
	assert_ok(g.cast_spell(1, counter, [TargetRef.card(third)]))
	resolve_stack()
	assert_eq(third.zone, Mtg.Zone.GRAVEYARD, "control: countered")
	return _seen_by(0)


## The open Sengir Vampire's own trigger.
func _vampire_scene(hidden: String) -> Array:
	_fresh(hidden)
	var vamp := put_battlefield(0, "Sengir Vampire")
	var pegasus := put_battlefield(1, "Mesa Pegasus")
	lines.clear()
	run_combat([vamp.id], {pegasus.id: vamp.id})
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(int(vamp.counters.get("+1/+1", 0)), 1, "control: the trigger resolved")
	return _seen_by(0)


func test_the_open_sorcerers_lines_keep_its_name() -> void:
	var seen := _sorcerer_scene("Prodigal Sorcerer")
	for line in seen: gut.p("seat 0 reads: %s" % line)
	assert_false(_has(seen, "face-down"), "no line about the open cards hides them")
	assert_eq(_private_lines(), [], "and none is the mask's secret")
	assert_true(_has(seen, "P0 activates Prodigal Sorcerer: {T}: Prodigal Sorcerer deals 1 damage"), "activates")
	assert_true(_has(seen, "Resolving: P0 activates Prodigal Sorcerer"), "resolving")
	assert_true(_has(seen, "P0 activates Prodigal Sorcerer: {T}: Prodigal Sorcerer deals 1 damage to any target. is countered (no legal targets)"),
		"countered for no legal target")
	assert_true(_has(seen, "P0 casts Prodigal Sorcerer"), "casts")
	assert_true(_has(seen, "Resolving: Prodigal Sorcerer enters the battlefield"), "enters")
	assert_true(_has(seen, "Prodigal Sorcerer is countered"), "countered")


func test_the_open_vampires_trigger_keeps_its_name() -> void:
	var seen := _vampire_scene("Sengir Vampire")
	for line in seen: gut.p("seat 0 reads: %s" % line)
	assert_false(_has(seen, "face-down"), "no line about the open Vampire hides it")
	assert_eq(_private_lines(), [], "and none is the mask's secret")
	assert_true(_has(seen, "Trigger: Sengir Vampire — Whenever a creature dealt damage by Sengir Vampire"), "the trigger")
	assert_true(_has(seen, "Resolving trigger: Sengir Vampire"), "its resolution")


func test_seat_0_reads_the_same_log_whatever_the_mask_hides() -> void:
	var a := _sorcerer_scene("Prodigal Sorcerer")
	var b := _sorcerer_scene(OTHER)
	assert_eq(a, b, "the Sorcerer scene")
	var c := _vampire_scene("Sengir Vampire")
	var d := _vampire_scene(OTHER)
	assert_eq(c, d, "the Vampire scene")
	for seen in [b, d]:
		assert_false(_has(seen, OTHER), "the mask's card is never named")


## A seat named after the card, the other seat masking one: the open card is
## marked, the seat's name is left whole.
func test_a_namesake_seat_name_is_left_whole() -> void:
	g = MtgGame.new()
	var filler: Array = []
	for i in 30: filler.append("Forest")
	g.setup(filler, filler, "Prodigal Sorcerer Fan", "P1", 20, 20, 424242)
	g.start(0)
	g.rules.set_preset("modern")
	lines = []
	g.log_appended.connect(_on_line)
	advance_to_step(Mtg.Step.MAIN1)
	var masked := give_hand(1, "Prodigal Sorcerer")
	g.put_from_hand_face_down(masked, 1)
	lines.clear()
	var second := give_hand(0, "Prodigal Sorcerer")
	add_mana(0, Mtg.ManaColor.U, 1)
	add_mana(0, Mtg.ManaColor.C, 2)
	assert_ok(g.cast_spell(0, second, []))
	resolve_stack()
	var seen := _seen_by(0)
	assert_true(_has(seen, "Prodigal Sorcerer Fan casts Prodigal Sorcerer"), "%s" % [seen])
	assert_true(_has(seen, "Resolving: Prodigal Sorcerer enters the battlefield"), "%s" % [seen])
	assert_false(_has(seen, "face-down"), "%s" % [seen])
