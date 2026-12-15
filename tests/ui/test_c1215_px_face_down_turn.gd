extends GameTest
## A TAPPED FACE-DOWN CARD IS TURNED (campaign 2026-12-15, X3).
##
## `Duel.hlp`, topic **Tap**: *"Tapping a card means turning it sideways.
## This indicates to you and your opponent that the card effects have been
## temporarily used up."* A face-down permanent hides what it is (CR 708.2),
## not that it is tapped — but `MiniCard.wants_rotation()` refused a
## face-down card, written that way when nothing could set the flag, and a
## tapped masked creature looked exactly like an untapped one.
##
## The owner's pick: the card back TURNS and wears the dark bar and `(T)`
## every other tapped card wears. No switch — it shows a public fact.
##
## It is rare: the engine turns an Illusionary Mask creature face up the
## moment it would BECOME tapped, so the case left is one that ENTERS
## tapped — the opponent's Kismet. The LAN table's half is in
## `test_c1215_px_lan.gd`.

var screen: DuelScreen


func after_each() -> void:
	screen = null
	g = null
	await get_tree().process_frame


func _open() -> void:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 1000.0
	config.rng_seed = 151215
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	g = screen.game


func _mini_for(node: Node, inst: CardInstance) -> MiniCard:
	if node is MiniCard and (node as MiniCard).instance == inst:
		return node
	for child in node.get_children():
		var found := _mini_for(child, inst)
		if found != null:
			return found
	return null


func _back_of(inst: CardInstance, turning: bool) -> MiniCard:
	var card := MiniCard.new(inst)
	card.animate_turn = false
	card.face_down = inst.face_down
	add_child_autofree(MiniCard.turn_holder(card) if turning else card)
	return card


func _faces(pile: CardPile) -> Array[MiniCard]:
	var out: Array[MiniCard] = []
	for holder in pile.get_children():
		for face in holder.get_children():
			if face is MiniCard:
				out.append(face)
				break
	return out


# ------------------------------------------------------------ the small card --

func test_a_tapped_card_back_turns() -> void:
	MiniCard._turn_book.clear()
	var masked := put_battlefield(0, "Serra Angel")
	g.turn_face_down(masked)
	masked.tapped = true
	var card := _back_of(masked, true)
	assert_true(card.face_down, "control: it is a card back")
	assert_true(card.wants_rotation(), "being tapped is public")
	assert_eq(card.rotation_degrees, MiniCard.TAP_TURN_DEGREES, "turned sideways")


func test_it_wears_the_dark_bar_and_the_mark() -> void:
	MiniCard._turn_book.clear()
	var masked := put_battlefield(0, "Serra Angel")
	g.turn_face_down(masked)
	masked.tapped = true
	var card := _back_of(masked, true)
	assert_true(card.shows_tap_mark())
	assert_true(card._tap_wash.visible, "the dark bar")
	assert_true(card._tap_mark.visible, "and the letters")
	assert_eq(card._tap_mark.text, MiniCard.TAPPED_MARK)


func test_it_still_shows_nothing_of_the_card() -> void:
	var masked := put_battlefield(0, "Serra Angel")
	g.turn_face_down(masked)
	masked.tapped = true
	var card := _back_of(masked, true)
	for hidden in [card._name_label, card._art, card._pt_label, card._status_label, card._stripes]:
		assert_false(hidden.visible, "no name, no art, no P/T, no status line, no stripes")
	assert_eq(card.tooltip_text, "")
	assert_false(card.disabled, "and it is still a permanent to click")


func test_an_untapped_card_back_is_upright_and_bare() -> void:
	MiniCard._turn_book.clear()
	var masked := put_battlefield(0, "Serra Angel")
	g.turn_face_down(masked)
	var card := _back_of(masked, false)
	assert_false(card.wants_rotation())
	assert_eq(card.rotation_degrees, 0.0)
	assert_false(card._tap_wash.visible)
	assert_false(card._tap_mark.visible)


func test_the_mark_leaves_as_it_untaps() -> void:
	var masked := put_battlefield(0, "Serra Angel")
	g.turn_face_down(masked)
	masked.tapped = true
	var card := _back_of(masked, false)
	assert_true(card._tap_mark.visible)
	masked.tapped = false
	card.refresh()
	assert_false(card._tap_mark.visible)
	assert_false(card._tap_wash.visible)


func test_a_back_that_is_no_permanent_never_turns() -> void:
	# A hidden hand's card and a card exiled face down are card backs too:
	# the zone answers for them, whatever the instance carries.
	var in_hand := give_hand(1, "Serra Angel")
	in_hand.tapped = true
	var hand_card := MiniCard.new(in_hand)
	hand_card.face_down = true
	add_child_autofree(hand_card)
	assert_false(hand_card.wants_rotation())
	assert_false(hand_card._tap_mark.visible)
	var exiled := g.exile_top_of_library(1, true)
	exiled.tapped = true
	var exile_card := MiniCard.new(exiled)
	exile_card.face_down = true
	add_child_autofree(exile_card)
	assert_false(exile_card.wants_rotation())
	assert_false(exile_card._tap_mark.visible)


func test_a_tapped_face_down_row_of_a_pile_turns_too() -> void:
	MiniCard._turn_book.clear()
	var masked := put_battlefield(0, "Serra Angel")
	g.turn_face_down(masked)
	masked.tapped = true
	var pile := CardPile.new()
	add_child_autofree(pile)
	pile.populate([masked, put_battlefield(0, "Forest")], false, func(_i): pass,
		func(_i): return MiniCard.Highlight.NONE)
	var face := _faces(pile)[0]
	assert_true(face.face_down)
	assert_eq(face.rotation_degrees, 90.0, "turned in its row")
	assert_true(face._tap_mark.visible)
	assert_false(face._name_label.visible)


# ----------------------------------------------------------------- the table --

func test_under_kismet_a_masked_creature_enters_tapped_and_lies_turned() -> void:
	# The case a real duel reaches: "Artifacts, creatures, and lands your
	# opponents control enter tapped" — entering tapped is not BECOMING
	# tapped, so the Mask's creature stays face down.
	await _open()
	put_battlefield(1, "Kismet")
	g.recalculate()
	var angel := give_hand(0, "Serra Angel")
	g.put_from_hand_face_down(angel, 0)
	assert_eq(angel.zone, Mtg.Zone.BATTLEFIELD)
	assert_true(angel.face_down, "control: still face down")
	assert_true(angel.tapped, "control: and tapped")
	assert_true(screen._turned_on_table(angel), "the table gives it a turned slot")
	screen._refresh()
	await get_tree().process_frame
	var card := _mini_for(screen, angel)
	assert_not_null(card, "it is on the table")
	if card == null:
		return
	assert_true(card.face_down)
	assert_true(card.turns_when_tapped(), "in the holder a turned card stands in")
	assert_eq((card.get_parent() as Control).custom_minimum_size, MiniCard.TURN_HOLDER_SIZE)
	assert_eq(card.rotation_degrees, MiniCard.TAP_TURN_DEGREES)
	assert_true(card._tap_mark.visible)
	assert_false(card._name_label.visible, "and nothing of the Angel shows")


func test_it_stands_up_again_when_it_untaps() -> void:
	await _open()
	put_battlefield(1, "Kismet")
	g.recalculate()
	var angel := give_hand(0, "Serra Angel")
	g.put_from_hand_face_down(angel, 0)
	screen._refresh()
	await get_tree().process_frame
	g.untap_permanent(angel)
	assert_true(angel.face_down, "control: untapping turns nothing face up")
	screen._refresh()
	await get_tree().process_frame
	var card := _mini_for(screen, angel)
	assert_not_null(card)
	if card == null:
		return
	assert_false(screen._turned_on_table(angel))
	assert_false(card.turns_when_tapped(), "out of the holder")
	assert_eq(card.rotation_degrees, 0.0)
	assert_false(card._tap_mark.visible)


func test_an_untapped_masked_creature_beside_it_is_upright() -> void:
	await _open()
	var lions := give_hand(0, "Savannah Lions")
	g.put_from_hand_face_down(lions, 0)
	screen._refresh()
	await get_tree().process_frame
	var card := _mini_for(screen, lions)
	assert_not_null(card)
	if card == null:
		return
	assert_false(lions.tapped, "control: no Kismet, it entered untapped")
	assert_eq(card.rotation_degrees, 0.0)
	assert_false(card.turns_when_tapped())
