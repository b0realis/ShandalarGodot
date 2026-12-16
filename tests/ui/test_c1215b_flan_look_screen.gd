extends GameTest
## Campaign 2026-12-15b (flan L2) — A LAN SEAT LOOKS AT ITS OWN FACE-DOWN
## CREATURE, on the real networked screen (`SgDuelView`) fed the referee's
## own view (`SgPracticeMatch.view`), for either seat.
##
## CR 708.5: "You may look at ... face-down permanents you control at any
## time." A local player does, in the Showcase and in its own questions
## (tests/ui/test_gap_fix_g3_face_down.gd). A LAN seat could not: the
## referee sent its controller no identity. With protocol 39 the
## controller's own view names the card (`look`), and its screen then
## treats it as a local table does:
##  * a card back on the table, as before;
##  * its face in the Showcase — on hover, with `Show full card`, on a click
##    while it is phased out;
##  * its name in the seat's own questions (`Serra Angel (face down)`);
##  * never the other seat's: that one stays a nameless back.

var referee: SgPracticeMatch
var revision := 1
var refusals: Array = []


func before_each() -> void:
	super()
	referee = SgPracticeMatch.new(42)
	referee.game = g
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	revision = 1
	refusals.clear()


func after_each() -> void:
	referee = null
	g = null


# ---------------------------------------------------------------- fixture --

func _room(seat := 0) -> Dictionary:
	return {"id": "r1", "name": "Masks", "seat": seat, "names": ["One", "Two"],
		"revision": revision, "ready": [true, true], "connected": [true, true],
		"game": referee.view(seat), "deck_names": referee.deck_names.duplicate(), "deck": {}}


func _screen(seat := 0) -> SgDuelView:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 600)
	add_child_autofree(viewport)
	var screen := SgDuelView.new()
	screen.stops.from_masks(PackedInt32Array([255, 255, 255, 255]))
	viewport.add_child(screen)
	screen.action_requested.connect(func(action: Dictionary) -> void:
		var error := referee.act(seat, action)
		if not error.is_empty():
			refusals.append(error)
			screen.show_notice(error)
		else: revision += 1
		screen.present.call_deferred(_room(seat), true, false))
	screen.present(_room(seat), true, false)
	return screen


func _again(screen: SgDuelView, seat := 0) -> void:
	revision += 1
	screen.present(_room(seat), true, false)
	await _pump()


func _local(screen: SgDuelView, card: CardInstance, seat := 0) -> CardInstance:
	return screen.game.find_instance(screen.projection.local_id(referee._handle(seat, card)))


func _pump() -> void:
	for i in 8: await get_tree().process_frame


## [param card_name] from [param pid]'s hand onto the battlefield face down,
## as Illusionary Mask puts it.
func _mask(pid: int, card_name: String) -> CardInstance:
	var card := give_hand(pid, card_name)
	referee.view(0)
	referee.view(1)
	g.put_from_hand_face_down(card, pid)
	assert_true(card.face_down and card.zone == Mtg.Zone.BATTLEFIELD, "control: it lies face down")
	return card


func _mini_for(node: Node, inst: CardInstance) -> MiniCard:
	if node is MiniCard and (node as MiniCard).instance == inst:
		return node
	for child in node.get_children():
		var found := _mini_for(child, inst)
		if found != null:
			return found
	return null


## Hover [param inst]'s table widget, as the pointer does.
func _hover(screen: SgDuelView, inst: CardInstance) -> void:
	var widget := screen._make_widget(inst)
	add_child_autofree(widget)
	screen._card_preview.show_back()
	var card := _mini_for(widget, inst)
	assert_not_null(card, "control: the widget draws the card")
	if card != null:
		assert_true(card.face_down, "the table draws its back")
		card.mouse_entered.emit()


func _shows_face(screen: SgDuelView, inst: CardInstance) -> bool:
	return not screen._card_preview._back.visible and screen._card_preview._shown == inst


func _shows_back(screen: SgDuelView) -> bool:
	return screen._card_preview._back.visible


# ====================================================== the seat's own ==

func test_the_seat_sees_its_own_face_down_creature_in_the_showcase() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var mine := _mask(0, "Serra Angel")
	var theirs := _mask(1, "Sengir Vampire")
	var screen := _screen(0)
	await _pump()
	var own := _local(screen, mine)
	var other := _local(screen, theirs)
	assert_true(own.face_down, "it is still face down at the seat")
	assert_eq(own.data.card_name, "Serra Angel", "and the seat knows which card it is")
	assert_eq(own.cur_power, 2, "a 2/2 on the table, as the rules have it")
	assert_true(screen._may_show_face(own), "its controller may look at it")
	assert_false(screen._may_show_face(other), "never at the other seat's")
	assert_eq(other.data.card_name, "Face-down creature", "the other seat's has no name here")
	_hover(screen, own)
	assert_true(_shows_face(screen, own), "the hover shows its controller the card")
	assert_eq(screen._card_preview._name_label.text, "Serra Angel")
	_hover(screen, other)
	assert_true(_shows_back(screen), "and the other seat's stays a back")
	# The card menu's `Show full card` reads the same rule.
	screen._card_preview.show_back()
	screen._card_menu_inst = own
	screen._on_card_menu_chosen(0)
	assert_true(_shows_face(screen, own), "Show full card shows its own")
	screen._card_menu_inst = other
	screen._on_card_menu_chosen(0)
	assert_true(_shows_back(screen), "and not the other seat's")


func test_the_guests_seat_looks_at_its_own_and_the_host_does_not() -> void:
	advance_to_next_turn()
	var card := _mask(1, "Serra Angel")
	var guest := _screen(1)
	var host := _screen(0)
	await _pump()
	var at_guest := _local(guest, card, 1)
	var at_host := _local(host, card, 0)
	assert_eq(at_guest.data.card_name, "Serra Angel")
	assert_true(guest._may_show_face(at_guest))
	_hover(guest, at_guest)
	assert_true(_shows_face(guest, at_guest), "the guest reads its own card")
	assert_eq(at_host.data.card_name, "Face-down creature")
	assert_false(host._may_show_face(at_host))
	_hover(host, at_host)
	assert_true(_shows_back(host), "the host's screen shows a back")


func test_a_click_on_its_own_phased_out_card_names_it_to_its_controller() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var mine := _mask(0, "Serra Angel")
	var theirs := _mask(1, "Sengir Vampire")
	assert_true(g.phase_out(mine), "control: it phases out")
	assert_true(g.phase_out(theirs), "control: so does the other")
	var screen := _screen(0)
	await _pump()
	var own := _local(screen, mine)
	var other := _local(screen, theirs)
	assert_true(own.phased_out and own.face_down, "control: phased out, face down")
	assert_eq(own.data.card_name, "Serra Angel", "still its controller's to look at")
	screen._card_preview.show_back()
	screen._on_card_clicked(own)
	assert_true(_shows_face(screen, own), "the click shows it")
	assert_string_starts_with(screen._prompt_label.text, "Serra Angel is phased out.")
	screen._on_card_clicked(other)
	assert_true(_shows_back(screen), "the other seat's stays a back")
	assert_string_starts_with(screen._prompt_label.text, "A face-down creature is phased out.")


func test_the_seats_own_question_names_its_face_down_creature() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var mine := _mask(0, "Serra Angel")
	var theirs := _mask(1, "Sengir Vampire")
	var clone := give_hand(0, "Clone")
	add_mana(0, Mtg.ManaColor.U, 4)
	assert_ok(g.cast_spell(0, clone, []))
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_not_null(g.awaiting_choice, "control: the Clone asks seat 0")
	var screen := _screen(0)
	await _pump()
	var lines: Array = Array(screen.game.awaiting_choice.options)
	assert_true(lines.has("Serra Angel (face down) — yours #%d" % _local(screen, mine).id),
		"its controller reads its name, that it is face down, and its ID tag: %s" % [lines])
	assert_true(lines.has("Face-down creature — opponent's #%d" % _local(screen, theirs).id),
		"the other seat's is listed without a name: %s" % [lines])


## The duel log of a LAN seat is its own journal: the seat that controls
## the card reads it by name, the other seat reads `A face-down card`.
func test_the_seats_duel_log_names_its_own_face_down_creature() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	_mask(0, "Serra Angel")
	var host := _screen(0)
	var guest := _screen(1)
	await _pump()
	assert_true(Array(host.game.log_lines).has("Serra Angel (face down) enters the battlefield."),
		"its controller's log names it: %s" % [host.game.log_lines])
	assert_true(Array(guest.game.log_lines).has("A face-down card enters the battlefield."),
		"the other seat's log does not: %s" % [guest.game.log_lines])
	for line: String in guest.game.log_lines:
		assert_false(line.contains("Serra Angel"), "the other seat's log: %s" % line)


# ================================================ what changes the look ==

func test_the_look_goes_with_the_control_of_the_card() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var card := _mask(0, "Serra Angel")
	var host := _screen(0)
	var guest := _screen(1)
	await _pump()
	assert_true(host._may_show_face(_local(host, card, 0)), "control: seat 0 looks at its own")
	g.change_control(card, 1)
	await _again(host, 0)
	await _again(guest, 1)
	var lost := _local(host, card, 0)
	var won := _local(guest, card, 1)
	assert_eq(lost.data.card_name, "Face-down creature", "the seat that lost it holds a nameless card again")
	assert_false(host._may_show_face(lost))
	_hover(host, lost)
	assert_true(_shows_back(host))
	assert_eq(won.data.card_name, "Serra Angel", "its new controller may look at it")
	assert_true(guest._may_show_face(won))
	_hover(guest, won)
	assert_true(_shows_face(guest, won))


func test_turned_face_up_it_is_an_open_card_at_both_seats() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var card := _mask(0, "Serra Angel")
	var host := _screen(0)
	var guest := _screen(1)
	await _pump()
	g.turn_face_up(card)
	await _again(host, 0)
	await _again(guest, 1)
	for pair: Array in [[host, 0], [guest, 1]]:
		var shown := _local(pair[0], card, pair[1])
		assert_false(shown.face_down)
		assert_eq(shown.data.card_name, "Serra Angel")
		assert_eq(shown.cur_power, 4)
		assert_false(shown.has_meta(&"sg_look"), "an open card carries no look")


# ================================================= another computer's view ==

## A look whose card this end's catalogue does not hold shows nothing: the
## card stays a nameless back, and the screen goes on.
func test_a_look_naming_a_card_this_end_does_not_know_stays_a_back() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var mine := _mask(0, "Serra Angel")
	var screen := _screen(0)
	await _pump()
	var room := _room(0)
	for row: Dictionary in room.game.players[0].battlefield:
		if row.has("look"): row["look"] = "No Such Card Of Any Set"
	assert_true(SgViewProtocol.room(room), "control: a well-formed name passes the wire check")
	revision += 1
	room.revision = revision
	screen.present(room, true, false)
	await _pump()
	var own := _local(screen, mine)
	assert_true(own.face_down)
	assert_eq(own.data.card_name, "Face-down creature")
	assert_false(screen._may_show_face(own), "there is no face to show")
	_hover(screen, own)
	assert_true(_shows_back(screen))
