extends GameTest
## THE QUESTION'S WINDOW HOLDS ITS BUTTONS (the owner, 2027-01-02, on a phone:
## "This button here is off?"). Lotus Vale's question runs over three lines, the
## list under it had a height of its own, and Cancel stood out over the window's
## lower edge. The list gives way now ([method OriginalDialog.side_column]), and
## so it does in the mode window with more rows than it has room for.

const PACKS := ["pack-8", "pack-9"]
var screen: DuelScreen


func before_all() -> void:
	CardRegistry.ensure_loaded()
	for id in PACKS:
		CardPacks.set_enabled(id, true)


func after_all() -> void:
	for id in PACKS:
		CardPacks.set_enabled(id, false)


func after_each() -> void:
	g = null


func _open() -> void:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 0.0
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	g = screen.game


func _window() -> OriginalDialog:
	if screen._mode_overlay != null:
		return screen._mode_overlay
	return screen._choice_overlay.find_children("*", "OriginalDialog", true, false)[0]


## Every word and button of the window lies on it, but for what its list scrolls.
func _all_inside(why: String) -> void:
	await wait_process_frames(3)
	var ground := _window().get_global_rect()
	var todo: Array = _window().get_children()
	while not todo.is_empty():
		var node: Node = todo.pop_back()
		if node is Control and (node as Control).is_visible_in_tree():
			if node is BaseButton or node is Label or node is ScrollContainer:
				assert_true(ground.encloses((node as Control).get_global_rect()),
					"%s: '%s' at %s in %s" % [why, node.get("text"), (node as Control).get_global_rect(), ground])
			if not node is ScrollContainer and not node is CardPreview:
				todo.append_array(node.get_children())


func _list() -> ScrollContainer:
	return _window().find_children("*", "ScrollContainer", true, false)[0]


func _button(words: String) -> Button:
	for node in _window().find_children("*", "Button", true, false):
		if (node as Button).text == words: return node
	return null


func _ask(choice: PlayerChoice) -> void:
	g.awaiting_choice = choice      # held, or the screen closes its window
	screen._close_choice_overlay()
	screen._build_choice_overlay(choice)


func test_lotus_vales_question_keeps_cancel_on_its_window() -> void:
	await _open()
	_ask(g._lost_question(0, give_hand(0, "Lotus Vale")))
	await _all_inside("Lotus Vale")
	assert_not_null(_button("Cancel"))


func test_a_question_of_any_length_leaves_room_to_answer() -> void:
	await _open()
	var vale := give_hand(0, "Lotus Vale")
	for words in [1, 12, 25, 40, 80, 200]:
		for answers in [1, 20]:
			var choice := g._lost_question(0, vale)
			choice.prompt = "question ".repeat(words)
			choice.optional = false
			choice.decline_label = ""
			choice.kind = PlayerChoice.Kind.OPTION
			for i in answers:
				choice.options.append("Answer %d" % i)
			_ask(choice)
			await _all_inside("%d words, %d answers" % [words, answers])
			assert_gt(_list().size.y, 90.0, "%d words: three answers show at once" % words)


func test_a_mode_window_with_many_rows_scrolls_and_a_short_one_is_as_it_was() -> void:
	await _open()
	g.players[0].battlefield.clear()
	screen._open_mode_menu(give_hand(0, "Healing Salve"))
	await _all_inside("Healing Salve")
	var back := _button("Cancel").get_global_rect()
	assert_almost_eq(back.position.y - _list().get_global_rect().end.y, 26.0, 1.0, "Cancel right under the modes")
	assert_false(_list().get_v_scroll_bar().visible, "nothing to scroll")
	var list := _list().get_child(0) as VBoxContainer
	for i in 12:
		list.add_child(OriginalDialog.choice_line("Pay {R}, and discard a card that shares a color with it (Dream Halls)"))
	await _all_inside("fourteen rows")
	assert_true(_list().get_v_scroll_bar().visible, "they scroll")


func _height(node: CanvasItem) -> int:
	return node.z_index + (_height(node.get_parent()) if node.z_as_relative and node.get_parent() is CanvasItem else 0)


## The owner, 2027-01-02: "why is large card over the duel gui menu?"
func test_a_windows_large_card_lies_under_the_window_in_front() -> void:
	await _open()
	g.players[0].battlefield.clear()
	var salve := give_hand(0, "Healing Salve")
	screen._open_mode_menu(salve)
	for held in [false, true]:
		if held:
			screen._close_mode_overlay()
			_ask(g._lost_question(0, give_hand(0, "Lotus Vale")))
		await wait_process_frames(2)
		var face: CardPreview = _window().find_children("*", "CardPreview", true, false)[0]
		assert_true(face.visible, "the card shows")
		screen._open_pause()
		assert_lt(_height(face), _height(screen._pause_menu), "under the Pause window")
		assert_lt(_height(face), DuelScreen.LEAVE_Z, "and under the question to leave")
		screen._close_pause()


## Seen in the same window: "… (Dream Halls) (Dream Halls)".
func test_a_row_another_card_grants_names_it_once() -> void:
	await _open()
	g.players[0].battlefield.clear()
	put_battlefield(0, "Dream Halls")
	put_battlefield(0, "Aluren")
	for card_name in ["Lightning Bolt", "Capsize", "Grizzly Bears"]:
		var labels: Array = g.payment_rows(0, give_hand(0, card_name)).map(
			func(row: Dictionary) -> String: return DuelScreen.payment_row_label(row))
		assert_gt(labels.size(), 1, card_name)
		for label: String in labels:
			for source in ["Dream Halls", "Aluren"]:
				assert_lte(label.count(source), 1, label)
