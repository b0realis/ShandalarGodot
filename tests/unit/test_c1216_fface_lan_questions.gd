extends GameTest
## Campaign 2026-12-16 (fface) — A LAN SEAT'S QUESTION ABOUT A FACE-DOWN
## PERMANENT, as the referee (`SgPracticeMatch`) sends it.
##
## The referee used to replace the name of every other seat's face-down
## permanent in the TEXT of a question's prompt (`SgDuelActions.prompt_for`,
## retired). It renamed an OPEN card of the same name too — `Twiddle Serra
## Angel` about the seat's own open Serra Angel arrived as `Twiddle a
## face-down creature`, which told the seat what the other seat's mask hid —
## and it never read a question's lines (Meddle names its candidates there).
## The engine now words each question for the seat it is put to
## ([method MtgGame.name_for]), and the referee sends it as it is.

const PACKS := ["pack-8"]

var duel: SgPracticeMatch


func before_all() -> void:
	for id in PACKS: CardPacks.set_enabled(id, true)
	CardRegistry.ensure_loaded()


func after_all() -> void:
	for id in PACKS: CardPacks.set_enabled(id, false)


func after_each() -> void:
	duel = null
	g = null


# ---------------------------------------------------------------- fixture --

func _table() -> void:
	duel = SgPracticeMatch.new(42)
	duel.game = g
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	g.interactive_choices = true
	duel.view(0)
	duel.view(1)


func _room(seat: int) -> Dictionary:
	return {"id": "r1", "name": "Masks", "seat": seat, "names": ["Azure Fox", "Amber Owl"],
		"revision": 1, "ready": [true, true], "connected": [true, true],
		"game": duel.view(seat), "deck_names": duel.deck_names.duplicate(), "deck": {}}


func _mask(pid: int, card_name: String) -> CardInstance:
	var card := give_hand(pid, card_name)
	duel.view(0)
	duel.view(1)
	g.put_from_hand_face_down(card, pid)
	assert_true(card.face_down and card.zone == Mtg.Zone.BATTLEFIELD, "control: it lies face down")
	return card


## Seat [param pid] casts [param spell] at [param target] ({U} and
## [param generic] more) and both pass until it asks; returns the seat's
## view of the question.
func _asked(pid: int, spell: String, target: CardInstance, generic := 0) -> Dictionary:
	if g.priority_player != pid:
		assert_ok(g.pass_priority(g.priority_player))
	var card := give_hand(pid, spell)
	add_mana(pid, Mtg.ManaColor.U)
	if generic > 0: add_mana(pid, Mtg.ManaColor.C, generic)
	assert_ok(g.cast_spell(pid, card, [TargetRef.card(target)]))
	for _i in 4:
		if g.awaiting_choice != null or g.stack.is_empty(): break
		g.pass_priority(g.priority_player)
	assert_not_null(g.awaiting_choice, "control: %s asks seat %d" % [spell, pid])
	var view := duel.view(pid)
	assert_true(SgViewProtocol.room(_room(pid)), "the view passes the wire check")
	return view.get("choice", {})


func _line(choice: Dictionary, part: String) -> int:
	var lines: Array = choice.get("options", [])
	for i in lines.size():
		if String(lines[i]).contains(part): return i
	return -1


# ============================================================ the prompt ==

## THE CASE THE TEXT REPLACEMENT GOT WRONG: the seat Twiddles its OWN open
## Serra Angel while the other seat's masked creature is a Serra Angel too.
func test_a_question_about_an_open_namesake_keeps_its_name() -> void:
	_table()
	advance_to_step(Mtg.Step.MAIN1)
	_mask(0, "Serra Angel")
	var open := put_battlefield(1, "Serra Angel")
	var choice := _asked(1, "Twiddle", open)
	assert_eq(choice.get("prompt", ""), "Twiddle Serra Angel: tap or untap?",
		"the seat's own open card is named, and renaming it would say what the mask hides")


func test_the_other_seats_face_down_card_is_not_named() -> void:
	_table()
	advance_to_step(Mtg.Step.MAIN1)
	var masked := _mask(0, "Serra Angel")
	put_battlefield(1, "Serra Angel")
	var choice := _asked(1, "Twiddle", masked)
	assert_eq(choice.get("prompt", ""), "Twiddle a face-down creature: tap or untap?")


func test_the_seats_own_face_down_card_is_named() -> void:
	_table()
	advance_to_step(Mtg.Step.MAIN1)
	var masked := _mask(0, "Serra Angel")
	var choice := _asked(0, "Twiddle", masked)
	assert_eq(choice.get("prompt", ""), "Twiddle Serra Angel: tap or untap?", "CR 708.5")


func test_jolt_over_the_wire() -> void:
	_table()
	advance_to_step(Mtg.Step.MAIN1)
	var masked := _mask(0, "Serra Angel")
	var choice := _asked(1, "Jolt", masked, 2)
	assert_eq(choice.get("prompt", ""), "Jolt: tap or untap a face-down creature?")
	assert_eq(choice.get("options", []), ["Tap it", "Untap it", "Leave it as it is"])
	assert_ok(duel.act(1, {"op": "choice", "picks": [_line(choice, "Untap")]}))


# ============================================================= the lines ==

## A question's LINES are the card's words too (Meddle's new targets): the
## masked creature is listed by no name; the open namesake by its own.
func test_meddles_lines_over_the_wire() -> void:
	_table()
	advance_to_step(Mtg.Step.MAIN1)
	var masked := _mask(1, "Serra Angel")
	put_battlefield(0, "Serra Angel")
	var ogre := put_battlefield(1, "Gray Ogre")
	assert_ok(g.pass_priority(0))
	var growth := give_hand(1, "Giant Growth")
	add_mana(1, Mtg.ManaColor.G)
	assert_ok(g.cast_spell(1, growth, [TargetRef.card(ogre)]))
	var choice := _asked(0, "Meddle", growth, 1)
	assert_true(masked.face_down, "control: still face down")
	var lines: Array = choice.get("options", [])
	assert_ne(lines.find(MtgGame.FACE_DOWN_NAME), -1, str(lines))
	assert_eq(lines.count("Serra Angel"), 1, "only the open one is named: %s" % [lines])


# ======================================================== the permutation ==

## What the asking seat is sent — prompt, lines, everything in its question —
## is the same whatever lies under the other seat's mask, an open Serra
## Angel of its own on the table both times.
func test_the_question_does_not_depend_on_the_masked_card() -> void:
	var seen: Array = []
	for secret in ["Serra Angel", "Grizzly Bears"]:
		before_each()
		_table()
		advance_to_step(Mtg.Step.MAIN1)
		var masked := _mask(0, secret)
		var open := put_battlefield(1, "Serra Angel")
		var first := _asked(1, "Twiddle", masked)
		assert_ok(duel.act(1, {"op": "choice", "picks": [_line(first, "Untap")]}))
		for _i in 6:
			if g.stack.is_empty() or g.awaiting_choice != null: break
			g.pass_priority(g.priority_player)
		var second := _asked(1, "Twiddle", open)
		seen.append([first, second])
	assert_eq(seen[0], seen[1])
	assert_eq(seen[0][1].get("prompt", ""), "Twiddle Serra Angel: tap or untap?")
