extends GutTest
## A STEP OF THE LONG HAND'S SCROLL KEEPS THE ROWS IT STILL LISTS (the
## smoothness campaign of 2026-12-16, sduel-2). Each step — a wheel notch, a
## click on ▲/▼, the thumb — listed the hand again from scratch: every listed
## row freed and built again, and every listed card's castable mark asked of
## the game again, 13 ms a notch with fifteen listed; a flick of three
## notches was three of them in one frame. Pinned: after a step the window
## lists the same cards, in the same order, in rows laid out, z-ordered and
## marked exactly as rows built afresh are; the rows of the cards still
## listed are the same rows (a press on one is the press on its card); only
## the card new to the list is built and only its mark is asked; the notches
## of one frame list once; a redraw asks every mark afresh, as before.

const NAMES := ["Lightning Bolt", "Giant Growth", "Grizzly Bears", "Serra Angel", "Fireball",
	"Counterspell", "Dark Ritual", "Shatter", "Terror", "Healing Salve"]

var screen: DuelScreen
var g: MtgGame
var _saved: Variant = null


func before_each() -> void:
	_saved = Settings.get_value("hand_stack_pos", null)
	Settings.clear_value("hand_stack_pos")


func after_each() -> void:
	if _saved == null:
		Settings.clear_value("hand_stack_pos")
	else:
		Settings.set_value("hand_stack_pos", _saved)
	ThinkGate.join()
	ThinkGate.drop()


func _open(count: int) -> StackHand:
	var position := DuelPosition.new()
	for n in ["Mountain", "Mountain", "Mountain", "Plains", "Island", "Forest", "Swamp"]:
		position.add(0, DuelPosition.TABLE, n)
	for i in count:
		position.add(0, DuelPosition.HAND, NAMES[i % NAMES.size()])
	position.add(1, DuelPosition.TABLE, "Grizzly Bears")
	position.active_player = 0
	position.step = Mtg.Step.MAIN1
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = DuelConfig.vs_ai_default(AiProfile.wizard()).for_test(position, 6061)
	screen.config.pace = 1000.0
	var stage := CanvasLayer.new()
	add_child_autofree(stage)
	var table := Control.new()
	table.size = Vector2(1280, 800)
	table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(table)
	table.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await wait_process_frames(2)
	g = screen.game
	screen._refresh()
	await get_tree().process_frame
	return screen._hand_rows[1] as StackHand


## The pile's rows in tree order, and what each shows.
func _rows(pile: CardPile) -> Array:
	var out: Array = []
	for child in pile.get_children():
		if child is Button and not child.is_queued_for_deletion():
			out.append(child)
	return out


func _face(row: Button) -> MiniCard:
	for child in row.get_children():
		if child is MiniCard:
			return child
	return null


## Everything a row shows and where: compared with rows built afresh.
func _look(pile: CardPile) -> Array:
	var out: Array = []
	for row: Button in _rows(pile):
		var face := _face(row)
		out.append([face.instance, row.position, row.size, row.z_index, row.clip_contents,
			face.castable, face.face_down, face.size, face.position, row.get_child_count()])
	return out


func test_a_step_keeps_the_rows_still_listed_and_looks_as_a_fresh_build() -> void:
	var hand := await _open(22)
	assert_true(hand.is_scrolling(), "control: the hand does not fit")
	var pile := hand._pile
	var asked: Array = []
	var counting := func(card: CardInstance) -> int:
		asked.append(card)
		return screen._highlight_for(card)
	# The window as a redraw lists it, with a mark callback that counts.
	hand.populate(g.players[0].hand, false, screen._on_card_clicked, counting)
	assert_eq(asked.size(), pile.shown_cards().size(), "control: a redraw asks every listed mark")
	var before := _rows(pile)
	asked.clear()
	var made := pile.rows_made
	hand.scroll(-1)
	var listed: Array = pile.shown_cards()
	var hand_cards: Array = g.players[0].hand
	var above := hand.hidden_above()
	assert_eq(listed, hand_cards.slice(above, above + listed.size()), "a run of the hand, one card up")
	assert_eq(asked.size(), 1, "only the card new to the list is asked its mark")
	assert_eq(pile.rows_made - made, 1, "only its row is built")
	var after := _rows(pile)
	for i in range(1, after.size()):
		assert_same(after[i], before[i - 1], "row %d is the row its card had" % i)
	# The same list built afresh, by a pile that keeps nothing.
	var fresh := CardPile.new()
	fresh.game = pile.game
	add_child_autofree(fresh)
	fresh.populate(listed, false, screen._on_card_clicked, screen._highlight_for)
	assert_eq(_look(pile), _look(fresh), "every row as a fresh build lays it out and marks it")
	# A redraw asks afresh.
	asked.clear()
	hand.populate(g.players[0].hand, false, screen._on_card_clicked, counting)
	assert_eq(asked.size(), listed.size(), "a redraw asks every listed mark again")


func test_a_click_on_a_kept_row_is_still_its_cards() -> void:
	var hand := await _open(22)
	var pile := hand._pile
	hand.scroll(-2)
	var rows := _rows(pile)
	var listed: Array = pile.shown_cards()
	for i in rows.size():
		var face := _face(rows[i])
		assert_eq(face.instance, listed[i], "row %d shows its card" % i)
	var clicked: Array = []
	for connection in (rows[3] as Button).pressed.get_connections():
		var callable: Callable = connection["callable"]
		if callable.get_bound_arguments_count() == 1:
			clicked.append(callable.get_bound_arguments()[0])
	assert_eq(clicked, [listed[3]], "a kept row's press is bound to its own card, once")
	# A row a click focused lets the keys go at the next step, as a row
	# freed did: Space is the bar's Done, never a press on a hand card.
	(rows[3] as Button).grab_focus()
	hand.scroll(1)
	assert_null(get_viewport().gui_get_focus_owner(), "the keys are let go")


func test_the_notches_of_one_frame_list_once() -> void:
	var hand := await _open(30)
	var pile := hand._pile
	var listings := pile.kept_count + pile.built_count
	var center := hand.get_global_rect().get_center()
	for k in 3:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_WHEEL_UP
		ev.pressed = true
		ev.position = center
		ev.global_position = center
		hand._input(ev)
	assert_eq(hand.hidden_below(), 3, "the three steps are taken at once")
	assert_eq(pile.kept_count + pile.built_count, listings, "the listing waits for the frame's end")
	await get_tree().process_frame
	assert_eq(pile.kept_count + pile.built_count, listings + 1, "and lists once")
	var above := hand.hidden_above()
	var listed: Array = pile.shown_cards()
	assert_eq(listed, (g.players[0].hand as Array).slice(above, above + listed.size()))
