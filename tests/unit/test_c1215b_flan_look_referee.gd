extends GameTest
## Campaign 2026-12-15b (flan L2) — A SEAT'S OWN FACE-DOWN PERMANENT AT AN
## SGMANALINK TABLE: what the referee (`SgPracticeMatch`) sends, and to whom
## (protocol 39).
##
## CR 708.5: "You may look at ... face-down permanents you control at any
## time." The referee sent a face-down permanent to BOTH seats as a nameless
## face, so the seat that controls it could not look at it. Now the row of
## such a permanent carries one more key, `look` — the card's name — in the
## view of the seat that controls it, and that seat's own lists word it as
## the local screen does (`Serra Angel (face down)`).
##
## THE LEAK TEST comes first: the OTHER seat's whole view — every field,
## the journal's lines, the events, its questions, the effect notes, the
## stack's labels — is the same view whatever card lies under the mask, and
## holds none of the card's name, rules text, type words or printing.
##
## THE JOURNAL (the follow-up of the same day). A local player reads their
## own face-down creature by name in the duel log (`Serra Angel blocks Gray
## Ogre`, a line private to its controller; everyone else reads `A
## face-down creature blocks Gray Ogre`). A LAN seat's journal is its own
## ([SgJournal], one per seat, as the hands and draws need), and it said `A
## face-down card blocks Gray Ogre.` to both seats. Now the seat that
## controls the card reads `Serra Angel (face down) blocks Gray Ogre.` in
## its own journal; the other seat's is word for word what it was. And a
## question never names the other seat's face-down card in its prompt
## (Twiddle: `Twiddle Serra Angel: tap or untap?` reached the caster).

const PRINTING := "sec:98765"

var duel: SgPracticeMatch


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


func _room(seat: int, view: Dictionary = {}) -> Dictionary:
	return {"id": "r1", "name": "Masks", "seat": seat, "names": ["Azure Fox", "Amber Owl"],
		"revision": 1, "ready": [true, true], "connected": [true, true],
		"game": duel.view(seat) if view.is_empty() else view,
		"deck_names": duel.deck_names.duplicate(), "deck": {}}


## [param card_name] from [param pid]'s hand onto the battlefield face down,
## as Illusionary Mask puts it — its owner has seen it in its hand first.
func _mask(pid: int, card_name: String) -> CardInstance:
	var card := give_hand(pid, card_name)
	card.set_meta(CardPrintings.META, PRINTING)
	duel.view(0)
	duel.view(1)
	g.put_from_hand_face_down(card, pid)
	assert_true(card.face_down and card.zone == Mtg.Zone.BATTLEFIELD, "control: it lies face down")
	return card


func _row(view: Dictionary, handle: String) -> Dictionary:
	for player: Dictionary in view.players:
		for zone in ["battlefield", "phased_out", "graveyard", "exile", "ante", "revealed", "library_top"]:
			for card: Dictionary in player[zone]:
				if card.id == handle: return card
	for card: Dictionary in view.hand:
		if card.id == handle: return card
	return {}


func _line(choice: Dictionary, part: String) -> int:
	var lines: Array = choice.get("options", [])
	for i in lines.size():
		if String(lines[i]).contains(part):
			return i
	return -1


## Seat [param seat]'s journal lines, as its view carries them.
func _journal(seat: int) -> Array:
	var lines: Array = []
	for entry: Dictionary in duel.view(seat).journal:
		lines.append(String(entry.text))
	return lines


## Both seats pass until the spell on the stack asks its question.
func _until_asked() -> void:
	for _i in 4:
		if g.awaiting_choice != null or g.stack.is_empty(): break
		g.pass_priority(g.priority_player)


## Every string of [param value], keys included, in one lowercase text.
func _words(value: Variant) -> String:
	var out := PackedStringArray()
	_collect(value, out)
	return "\n".join(out).to_lower()


func _collect(value: Variant, out: PackedStringArray) -> void:
	if value is Dictionary:
		for key: Variant in value:
			_collect(key, out)
			_collect(value[key], out)
	elif value is Array:
		for item: Variant in value:
			_collect(item, out)
	elif value is String or value is StringName:
		out.append(String(value))


## What must never be in the other seat's view of a masked [param card_name].
func _secrets(card_name: String) -> Array:
	var data := CardRegistry.get_card(card_name)
	var out: Array = [card_name.to_lower(), PRINTING]
	if data.oracle_text != "": out.append(data.oracle_text.to_lower())
	for sub in data.subtypes: out.append(String(sub).to_lower())
	return out


func _assert_holds_none(view: Dictionary, card_name: String, when: String) -> void:
	var words := _words(view)
	var wire := SgProtocol.encode(view).to_lower()
	for secret: String in _secrets(card_name):
		assert_false(words.contains(secret), "%s: the other seat's view holds '%s'" % [when, secret])
		assert_false(wire.contains(secret), "%s: the other seat's wire text holds '%s'" % [when, secret])


## A duel in which seat 0 masks [param secret] and both seats then act on
## and around it. Returns seat 1's view after every step, with what the
## step was; seat 0's own views are checked on the way.
func _story(secret: String) -> Array:
	before_each()
	_table()
	var seen: Array = []
	var giant := put_battlefield(0, "Hill Giant")
	var ogre := put_battlefield(1, "Gray Ogre")
	advance_to_step(Mtg.Step.MAIN1)
	seen.append(["before", duel.view(1)])
	var card := _mask(0, secret)
	var mine := duel._handle(0, card)
	seen.append(["masked", duel.view(1)])
	assert_eq(_row(duel.view(0), mine).get("look", ""), secret, "its controller's row carries the look")
	assert_true(_journal(0).has("%s (face down) enters the battlefield." % secret),
		"its controller's journal names it: %s" % [_journal(0)])
	assert_true(_journal(1).has("A face-down card enters the battlefield."),
		"the other seat's journal does not: %s" % [_journal(1)])
	# The other seat's spell aims at it.
	assert_ok(g.pass_priority(0))
	var growth := give_hand(1, "Giant Growth")
	add_mana(1, Mtg.ManaColor.G)
	assert_ok(g.cast_spell(1, growth, [TargetRef.card(card)]))
	seen.append(["aimed at", duel.view(1)])
	assert_eq(duel.view(0).stack[0].targets, ["%s (face down) — yours" % secret],
		"its controller reads which of its cards is aimed at")
	resolve_stack()
	seen.append(["pumped", duel.view(1)])
	# Its controller's own question lists it.
	var clone := give_hand(0, "Clone")
	add_mana(0, Mtg.ManaColor.U, 4)
	assert_ok(g.cast_spell(0, clone, []))
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_not_null(g.awaiting_choice, "control: the Clone asks seat 0")
	seen.append(["its controller is asked", duel.view(1)])
	var asked: Dictionary = duel.view(0).choice
	assert_ne(_line(asked, "%s (face down) — yours [%s]" % [secret, mine]), -1,
		"its controller's question names it: %s" % [asked.options])
	assert_ok(duel.act(0, {"op": "choice", "picks": [_line(asked, "Hill Giant")]}))
	seen.append(["answered", duel.view(1)])
	# Phased out and back.
	assert_true(g.phase_out(card), "control: it phases out")
	seen.append(["phased out", duel.view(1)])
	assert_eq(_row(duel.view(0), mine).get("look", ""), secret, "phased out, it is still its controller's to look at")
	assert_true(g.phase_in(card), "control: it phases in")
	seen.append(["phased in", duel.view(1)])
	# The other seat's own question lists it.
	advance_to_next_turn()
	var theirs := give_hand(1, "Clone")
	add_mana(1, Mtg.ManaColor.U, 4)
	assert_ok(g.cast_spell(1, theirs, []))
	assert_ok(g.pass_priority(1))
	assert_ok(g.pass_priority(0))
	assert_not_null(g.awaiting_choice, "control: the Clone asks seat 1")
	var view := duel.view(1)
	seen.append(["the other seat is asked", view])
	assert_ne(_line(view.choice, "Face-down creature — opponent's [%s]" % duel._handle(1, card)), -1,
		"the other seat's question does not name it: %s" % [view.choice.options])
	assert_ok(duel.act(1, {"op": "choice", "picks": [_line(view.choice, "Gray Ogre")]}))
	# The other seat's spell asks about it by name (Twiddle).
	var twiddle := give_hand(1, "Twiddle")
	add_mana(1, Mtg.ManaColor.U)
	assert_ok(g.cast_spell(1, twiddle, [TargetRef.card(card)]))
	_until_asked()
	assert_not_null(g.awaiting_choice, "control: Twiddle asks seat 1")
	view = duel.view(1)
	seen.append(["the other seat's Twiddle asks", view])
	assert_eq(view.choice.prompt, "Twiddle a face-down creature: tap or untap?",
		"the question does not name the other seat's card")
	assert_ok(duel.act(1, {"op": "choice", "picks": [_line(view.choice, "Untap")]}))
	for _i in 6:
		if g.stack.is_empty() or g.awaiting_choice != null: break
		g.pass_priority(g.priority_player)
	assert_true(g.stack.is_empty() and card.face_down, "control: untapped, it stays face down")
	seen.append(["twiddled", duel.view(1)])
	# The other seat attacks; it blocks.
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(1, [ogre.id]))
	for _i in 10:
		if g.awaiting_blockers: break
		g.pass_priority(g.priority_player)
	assert_true(g.awaiting_blockers, "control: seat 0 declares blockers")
	seen.append(["attacking", duel.view(1)])
	assert_ok(duel.act(0, {"op": "block", "pairs": [[mine, duel._handle(0, ogre)]]}))
	assert_true(card.face_down, "control: blocking does not turn it up")
	seen.append(["blocked by it", duel.view(1)])
	assert_true(_journal(0).has("%s (face down) blocks Gray Ogre." % secret),
		"its controller's journal names the blocker: %s" % [_journal(0).slice(-4)])
	assert_true(_journal(1).has("A face-down card blocks Gray Ogre."),
		"the other seat's journal does not: %s" % [_journal(1).slice(-4)])
	assert_not_null(giant)
	for step: Array in seen:
		assert_true(SgViewProtocol.game(step[1]), "%s: the other seat's view passes the wire check" % step[0])
	assert_true(SgViewProtocol.room(_room(0)), "its controller's view passes the wire check")
	return seen


# ========================================================= the leak test ==

func test_the_other_seats_view_never_holds_the_masked_card() -> void:
	for secret: String in ["Serra Angel", "Sengir Vampire"]:
		var seen := _story(secret)
		assert_eq(seen.size(), 13, "control: every step was seen")
		for step: Array in seen:
			_assert_holds_none(step[1], secret, "%s, %s" % [secret, step[0]])


## THE HIDDEN-INFORMATION PERMUTATION: the other seat's views are the same
## views, field for field, whichever card lies under the mask.
func test_the_other_seats_views_do_not_depend_on_the_masked_card() -> void:
	var angel := _story("Serra Angel")
	var bears := _story("Grizzly Bears")
	assert_eq(angel.size(), bears.size())
	for i in angel.size():
		assert_eq(angel[i][1], bears[i][1], "the same view at '%s'" % angel[i][0])


## ...and a masked creature whose printed card restricts or obliges
## (a wall, an extra block, "attacks each turn", an attack cost, an
## artifact) reads to the other seat exactly as a masked Grizzly Bears.
func test_no_printed_trait_of_the_masked_card_reaches_the_other_seat() -> void:
	var views := {}
	for secret: String in ["Grizzly Bears", "Wall of Wood", "Two-Headed Giant of Foriys",
			"Juggernaut", "Leviathan", "Serra Angel", "Clone"]:
		before_each()
		_table()
		put_battlefield(1, "Gray Ogre")
		advance_to_step(Mtg.Step.MAIN1)
		var card := _mask(0, secret)
		views[secret] = duel.view(1)
		assert_true(SgViewProtocol.room(_room(1)), "%s: the other seat's view passes the wire check" % secret)
		assert_true(SgViewProtocol.room(_room(0)), "%s: its controller's view passes the wire check" % secret)
		assert_eq(_row(duel.view(0), duel._handle(0, card)).get("look", ""), secret)
	for secret: String in views:
		assert_eq(views[secret], views["Grizzly Bears"], "a masked %s reads as a masked Grizzly Bears" % secret)


# ============================================ what the controller is sent ==

func test_only_the_controllers_row_carries_the_look() -> void:
	_table()
	advance_to_step(Mtg.Step.MAIN1)
	var card := _mask(0, "Serra Angel")
	var own := _row(duel.view(0), duel._handle(0, card))
	var other := _row(duel.view(1), duel._handle(1, card))
	assert_eq(own.look, "Serra Angel", "the controller's row names the card")
	assert_false(other.has("look"), "the other seat's row has no such key")
	# Everything else on the row is the nameless face both seats had.
	var bare := own.duplicate(true)
	bare.erase("look")
	bare.id = other.id
	bare.playable = other.playable
	bare.exile_playable = other.exile_playable
	assert_eq(bare, other, "but for the look, the two rows are the same face")
	assert_eq(own.name, "Face-down creature")
	assert_true(own.masked)
	assert_eq(own.rules, "")
	assert_eq(own.printing, "", "no printing crosses: the local Showcase shows a face-down card's default one too")
	assert_false(SgProtocol.encode(duel.view(0)).contains(PRINTING))
	assert_true(SgViewProtocol.room(_room(0)))
	assert_true(SgViewProtocol.room(_room(1)))


func test_either_seat_looks_at_its_own() -> void:
	_table()
	advance_to_next_turn()
	var card := _mask(1, "Serra Angel")
	assert_eq(_row(duel.view(1), duel._handle(1, card)).get("look", ""), "Serra Angel")
	assert_false(_row(duel.view(0), duel._handle(0, card)).has("look"))
	_assert_holds_none(duel.view(0), "Serra Angel", "seat 0 looking at seat 1's")
	assert_true(SgViewProtocol.room(_room(1)))
	assert_true(SgViewProtocol.room(_room(0)))


func test_the_look_follows_the_control_of_the_card() -> void:
	_table()
	advance_to_step(Mtg.Step.MAIN1)
	var card := _mask(0, "Serra Angel")
	g.change_control(card, 1)
	assert_eq(card.controller_id, 1, "control: seat 1 took it")
	assert_true(card.face_down, "control: still face down")
	assert_eq(_row(duel.view(1), duel._handle(1, card)).get("look", ""), "Serra Angel",
		"its new controller may look at it (CR 708.5)")
	assert_false(_row(duel.view(0), duel._handle(0, card)).has("look"),
		"the seat that lost it is sent no look")
	assert_true(SgViewProtocol.room(_room(0)))
	assert_true(SgViewProtocol.room(_room(1)))


func test_a_card_turned_face_up_carries_no_look() -> void:
	_table()
	advance_to_step(Mtg.Step.MAIN1)
	var card := _mask(0, "Serra Angel")
	g.turn_face_up(card)
	for seat in 2:
		var row := _row(duel.view(seat), duel._handle(seat, card))
		assert_false(row.has("look"), "seat %d: an open card needs no look" % seat)
		assert_eq(row.name, "Serra Angel")
		assert_true(SgViewProtocol.room(_room(seat)))


func test_a_card_exiled_face_down_carries_no_look() -> void:
	_table()
	var card := give_hand(0, "Shivan Dragon")
	g.put_from_hand_on_top_of_library(card)
	g.exile_top_of_library(0)
	for seat in 2:
		var view := duel.view(seat)
		assert_false(view.players[0].exile[0].has("look"), "the look is a permanent's")
		assert_true(SgViewProtocol.room(_room(seat)))


## The referee never writes a look its own check would refuse — a refused
## view cuts the seat off ([constant SgLocalServer.VIEW_REFUSED]).
func test_a_name_the_wire_would_refuse_is_not_sent_as_a_look() -> void:
	_table()
	advance_to_step(Mtg.Step.MAIN1)
	var odd := give_synthetic(0, CardData.new("Odd/Name", "{1}", Mtg.CardType.CREATURE).pt(1, 1))
	g.put_from_hand_face_down(odd, 0)
	assert_true(odd.face_down and odd.zone == Mtg.Zone.BATTLEFIELD, "control: it lies face down")
	var view := duel.view(0)
	assert_false(_row(view, duel._handle(0, odd)).has("look"))
	assert_true(SgViewProtocol.room(_room(0)), "and the view still passes")


# ============================================================ the journal ==

## The seat on move attacks with [param ogre] and the other seat's
## [param card] blocks it, through the referee's own op.
func _block_the_ogre(ogre: CardInstance, card: CardInstance) -> void:
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(g.active_player, [ogre.id]))
	for _i in 10:
		if g.awaiting_blockers: break
		g.pass_priority(g.priority_player)
	assert_true(g.awaiting_blockers, "control: the blocks are asked")
	var chooser := g.block_chooser()
	assert_ok(duel.act(chooser, {"op": "block",
		"pairs": [[duel._handle(chooser, card), duel._handle(chooser, ogre)]]}))


func test_the_controllers_journal_names_its_own_face_down_card() -> void:
	_table()
	var ogre := put_battlefield(1, "Gray Ogre")
	advance_to_step(Mtg.Step.MAIN1)
	var card := _mask(0, "Serra Angel")
	assert_true(_journal(0).has("Serra Angel (face down) enters the battlefield."), str(_journal(0)))
	assert_true(_journal(1).has("A face-down card enters the battlefield."), str(_journal(1)))
	advance_to_next_turn()
	_block_the_ogre(ogre, card)
	assert_true(card.face_down, "control: still face down")
	assert_true(_journal(0).has("Serra Angel (face down) blocks Gray Ogre."), str(_journal(0).slice(-3)))
	assert_true(_journal(1).has("A face-down card blocks Gray Ogre."), str(_journal(1).slice(-3)))
	assert_false(_words(_journal(1)).contains("serra"), "nothing of it in the other seat's journal")
	_assert_holds_none(duel.view(1), "Serra Angel", "after the block")
	for seat in 2:
		assert_true(SgViewProtocol.journal(duel.view(seat).journal), "seat %d's journal passes the wire check" % seat)
		assert_true(SgViewProtocol.room(_room(seat)))
	# Combat damage turns it face up (the Mask's own text): from here on it
	# is an open card, named plainly to both seats.
	for _i in 12:
		if g.current_step() == Mtg.Step.COMBAT_END: break
		g.pass_priority(g.priority_player)
	assert_false(card.face_down, "control: the damage turned it up")
	for seat in 2:
		assert_true(_journal(seat).has("Serra Angel deals 4 damage to Gray Ogre."),
			"seat %d reads the open card's name: %s" % [seat, _journal(seat).slice(-4)])


func test_either_seats_journal_names_its_own() -> void:
	_table()
	advance_to_next_turn()
	_mask(1, "Serra Angel")
	assert_true(_journal(1).has("Serra Angel (face down) enters the battlefield."), str(_journal(1)))
	assert_true(_journal(0).has("A face-down card enters the battlefield."), str(_journal(0)))
	assert_false(_words(_journal(0)).contains("serra"))
	_assert_holds_none(duel.view(0), "Serra Angel", "seat 0 reading seat 1's")


## A line is written for whoever controls the card THEN: the seat that took
## it reads its name from then on, the seat that lost it reads none.
func test_the_journal_names_it_to_the_seat_that_controls_it_then() -> void:
	_table()
	var giant := put_battlefield(0, "Hill Giant")
	advance_to_step(Mtg.Step.MAIN1)
	var card := _mask(0, "Serra Angel")
	g.change_control(card, 1)
	assert_true(card.face_down and card.controller_id == 1, "control: seat 1 took it, face down")
	_block_the_ogre(giant, card)
	assert_true(_journal(1).has("Serra Angel (face down) blocks Hill Giant."),
		"its new controller reads it: %s" % [_journal(1).slice(-3)])
	assert_true(_journal(0).has("A face-down card blocks Hill Giant."),
		"the seat that lost it does not: %s" % [_journal(0).slice(-3)])
	assert_true(_journal(0).has("Serra Angel (face down) enters the battlefield."),
		"what it read while it controlled the card stays read")
	assert_false(_journal(1).has("Serra Angel (face down) enters the battlefield."),
		"and nothing is written back into the other journal")


# ========================================================== the questions ==

func test_a_question_does_not_name_the_other_seats_face_down_card() -> void:
	_table()
	advance_to_step(Mtg.Step.MAIN1)
	var card := _mask(0, "Serra Angel")
	assert_ok(g.pass_priority(0))
	var twiddle := give_hand(1, "Twiddle")
	add_mana(1, Mtg.ManaColor.U)
	assert_ok(g.cast_spell(1, twiddle, [TargetRef.card(card)]))
	_until_asked()
	assert_not_null(g.awaiting_choice, "control: Twiddle asks its caster")
	var view := duel.view(1)
	assert_eq(view.choice.prompt, "Twiddle a face-down creature: tap or untap?")
	_assert_holds_none(view, "Serra Angel", "the other seat's Twiddle")
	assert_true(SgViewProtocol.room(_room(1)))


func test_a_question_names_the_asked_seats_own_face_down_card() -> void:
	_table()
	advance_to_step(Mtg.Step.MAIN1)
	var card := _mask(0, "Serra Angel")
	var twiddle := give_hand(0, "Twiddle")
	add_mana(0, Mtg.ManaColor.U)
	assert_ok(g.cast_spell(0, twiddle, [TargetRef.card(card)]))
	_until_asked()
	assert_not_null(g.awaiting_choice, "control: Twiddle asks its caster")
	assert_eq(duel.view(0).choice.prompt, "Twiddle Serra Angel: tap or untap?",
		"its controller's own question may name it")
	_assert_holds_none(duel.view(1), "Serra Angel", "the seat that waits")


# ======================================================= the wire's check ==

func test_a_garbled_look_fails_the_wire_check() -> void:
	_table()
	put_battlefield(0, "Hill Giant")
	put_battlefield(1, "Gray Ogre")
	give_hand(0, "Forest")
	advance_to_step(Mtg.Step.MAIN1)
	var card := _mask(0, "Serra Angel")
	var mine := duel._handle(0, card)
	assert_true(SgViewProtocol.room(_room(0)), "control: the referee's own view passes")
	for bad: Variant in ["", 7, true, null, ["Serra Angel"], {"name": "Serra Angel"}, "../Serra Angel",
			"Serra/Angel", "Serra\\Angel", "x".repeat(129), "Serra\tAngel", "Serra\u202eAngel"]:
		var view := duel.view(0)
		_row(view, mine)["look"] = bad
		assert_false(SgViewProtocol.game(view), "refused: %s" % str(bad))
		assert_false(SgViewProtocol.room(_room(0, view)), "refused in a room: %s" % str(bad))
	# On a card that is not face down.
	var open := duel.view(0)
	for row: Dictionary in open.players[0].battlefield:
		if not row.masked: row["look"] = "Hill Giant"
	assert_false(SgViewProtocol.game(open), "refused: a look on an open card")
	# On a card of the hand.
	var held := duel.view(0)
	held.hand[0]["look"] = "Forest"
	assert_false(SgViewProtocol.game(held), "refused: a look on a hand card")
	# On the other seat's card: its row is on the other seat's side of the table.
	var theirs := _mask(1, "Grizzly Bears")
	var other := duel.view(0)
	_row(other, duel._handle(0, theirs))["look"] = "Grizzly Bears"
	assert_false(SgViewProtocol.room(_room(0, other)), "refused: a look at the other seat's card")
	# ...and a view built for the other seat is no view for this one.
	assert_true(SgViewProtocol.room(_room(1)), "control: seat 1's own view passes for seat 1")
	assert_false(SgViewProtocol.room(_room(0, duel.view(1))), "refused: seat 1's look in seat 0's room")


func test_the_version_moved_and_38_is_still_named() -> void:
	assert_eq(SgProtocol.VERSION, 39)
	assert_eq(SgProtocol.SUBPROTOCOL, "sgmanalink-local-v39")
	assert_true(SgProtocol.subprotocols().has("sgmanalink-local-v38"), "a 38 build is told, not hung up on")
