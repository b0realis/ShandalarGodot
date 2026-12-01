extends GutTest
## THE CARD PANES WITH THE KEYS AND A CONTROLLER (smoothness campaign of
## 2026-12-01, sa-2 and sa-3): the shop's cards are the pad hop's targets
## and ←/→ and Enter choose and buy; a list of cards (a pick, a trader's)
## takes the keys as it opens — the arrows walk and choose its rows, Enter
## picks or lights the trade's Yes —, the D-pad walks it row by row, and X
## looks at its rows before any Choose, never at Never mind; a reward's
## list is not given up by Escape or by B pressed twice; a long list has
## the traders' name box, a letter typed on the list goes there.
##
## Every key and pad event is the engine's own (`Input.parse_input_event`),
## the pad layer flushed by hand; the world stands in the window's own
## viewport, where the layer's pointer goes.

const SAVES := "user://adventure_tests_c1201_sadv_panes"


class Probe extends WorldScreen:
	func _go_to_title() -> void:
		_leaving = true


var screen: Probe
var layer: Node
var over: CanvasLayer
var _saved_pad: Variant = null


func before_each() -> void:
	AdventurePlayer.saves_folder = SAVES
	layer = get_tree().root.get_node_or_null("PadControls")
	_saved_pad = Settings.get_value(PadControls.KEY, null) if Settings.has_value(PadControls.KEY) else null
	Settings.set_value(PadControls.KEY, PadControls.ON)
	layer.apply_settings()
	get_viewport().gui_release_focus()
	var setup := AdventureSetup.new()
	setup.player_name = "Pad Shopper"
	setup.color = "green"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	screen = Probe.new()
	screen.record = setup.resolve({})
	# Over the test runner's own window, where the pad's pointer goes: the
	# panes' lower buttons are under the runner's output otherwise.
	over = CanvasLayer.new()
	over.layer = 200
	add_child_autofree(over)
	over.add_child(screen)
	await wait_process_frames(3)
	screen.set_process(false)
	screen._shield_until = 0
	screen.player.gold = 20000


func after_each() -> void:
	for button in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT,
			JOY_BUTTON_A, JOY_BUTTON_X, JOY_BUTTON_B]:
		_pad(button, false)
	layer.flush()
	Input.flush_buffered_events()
	if _saved_pad == null:
		Settings.clear_value(PadControls.KEY)
	else:
		Settings.set_value(PadControls.KEY, _saved_pad)
	layer.apply_settings()
	get_viewport().gui_release_focus()
	await wait_process_frames(2)
	AdventurePlayer.finish_saves()
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER


## A pad button down or up, through the engine; the layer spends it at once.
func _pad(button: int, pressed: bool) -> void:
	var jb := InputEventJoypadButton.new()
	jb.device = 0
	jb.button_index = button as JoyButton
	jb.pressed = pressed
	Input.parse_input_event(jb)
	Input.flush_buffered_events()
	layer.flush()
	Input.flush_buffered_events()


func _press(button: int) -> void:
	_pad(button, true)
	_pad(button, false)


## A key pressed and let go; [param text] the character it types, if any.
func _key(code: Key, text := "") -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = pressed
		if text != "":
			key.unicode = text.unicode_at(0)
		Input.parse_input_event(key)
		Input.flush_buffered_events()


func _type(word: String) -> void:
	for letter in word:
		_key(OS.find_keycode_from_string(letter.to_upper()), letter)


func _shop() -> CardShopPane:
	for site: Dictionary in screen.world.sites:
		if int(site["type"]) == ShandalarWorld.TOWN:
			var slot := VisitPane.site_slot(screen.world, Vector2i(int(site["x"]), int(site["y"])))
			var shop := screen.open_shop(slot)
			await wait_process_frames(2)
			return shop
	return null


func _names(count: int) -> Dictionary:
	var out := {}
	for card_name in CardRegistry.all_names():
		if out.size() >= count:
			break
		out[String(card_name)] = 1
	return out


func _rows_under_pointer(list: ItemList) -> int:
	var at: Vector2 = list.get_global_transform_with_canvas().affine_inverse() * layer.pointer()
	return list.get_item_at_position(at, true)


# ------------------------------------------------------------- the shop --

func test_the_shops_cards_are_the_pads_targets_and_x_buys_one() -> void:
	var shop := await _shop()
	assert_not_null(shop, "control: a town's shop")
	var targets: Array[Control] = layer._targets(get_tree().root, get_viewport().get_visible_rect())
	var offers := targets.filter(func(c: Control) -> bool: return String(c.name).begins_with("Offer_"))
	assert_gt(offers.size(), 0, "the hop reaches the shop's cards (it reached Done alone)")
	var owned := screen.player.cards.size()
	_press(JOY_BUTTON_X)
	await wait_process_frames(1)
	assert_true(layer.is_awake())
	assert_eq(shop.chosen, -1, "X: the pointer on the first card, nothing chosen yet")
	assert_true(WorldScreen._alive(shop), "and not on Done")
	_press(JOY_BUTTON_X)
	await wait_process_frames(1)
	assert_gt(shop.chosen, -1, "X again: that card chosen")
	_press(JOY_BUTTON_X)
	await wait_process_frames(1)
	assert_eq(screen.player.cards.size(), owned, "X: the pointer on Buy")
	_press(JOY_BUTTON_X)
	await wait_process_frames(2)
	assert_eq(screen.player.cards.size(), owned + 1, "X again: bought")


func test_the_shops_arrows_choose_and_enter_buys() -> void:
	var shop := await _shop()
	var owned := screen.player.cards.size()
	_key(KEY_RIGHT)
	var first := shop.chosen
	assert_gt(first, -1, "→ chooses the first card")
	_key(KEY_RIGHT)
	assert_gt(shop.chosen, first, "→ the next")
	_key(KEY_LEFT)
	assert_eq(shop.chosen, first, "← back")
	var card_name := CardShop.offers(screen.player, shop.slot)[first]
	_key(KEY_ENTER)
	await wait_process_frames(1)
	assert_eq(screen.player.cards.size(), owned + 1, "Enter buys it")
	assert_eq(String(screen.player.cards[-1]["card"]), card_name)


# ------------------------------------------------------------ the lists --

func test_a_long_pick_has_the_name_box_and_the_list_has_the_keys() -> void:
	var list := screen.open_card_list("Pick a card", "", _names(120), true)
	var got: Array[String] = []
	list.picked.connect(func(card_name: String) -> void: got.append(card_name))
	await wait_process_frames(2)
	var box := list.find_child("ListSearch", true, false) as LineEdit
	assert_not_null(box, "a long list: the name box")
	var rows := list.find_child("ListCards", true, false) as ItemList
	assert_true(rows.has_focus(), "the list has the keys as it opens")
	_key(KEY_DOWN)
	_key(KEY_DOWN)
	assert_ne(list.chosen, "", "the arrows choose a row")
	var walked := list.chosen
	_key(KEY_ENTER)
	await wait_process_frames(1)
	assert_eq(got, [walked] as Array[String], "Enter picks it")


func test_typing_on_the_list_goes_to_the_name_box() -> void:
	var cards := _names(120)
	var list := screen.open_card_list("Pick a card", "", cards, true)
	await wait_process_frames(2)
	var box := list.find_child("ListSearch", true, false) as LineEdit
	var target := String(cards.keys()[77])
	var look := target.substr(0, mini(5, target.length())).to_lower()
	_type(look)
	assert_true(box.has_focus(), "a letter on the list: the name box")
	assert_eq(box.text, look, "every letter in it")
	box.text_changed.emit(box.text)
	await wait_seconds(CardTradePane.TYPING_PAUSE + 0.1)
	for card_name in list.names():
		assert_true(card_name.to_lower().contains(look), "%s holds %s" % [card_name, look])
	assert_true(target in list.names())
	assert_lt(list.names().size(), cards.size(), "narrowed")
	_key(KEY_ENTER)
	assert_eq(list.chosen, list.names()[0], "Enter: the first name left chosen")
	var rows := list.find_child("ListCards", true, false) as ItemList
	assert_true(rows.has_focus(), "and the keys back on the list")
	box.grab_focus()
	_key(KEY_ESCAPE)
	assert_eq(box.text, "", "Escape in the box clears it")
	assert_true(WorldScreen._alive(list), "and closes nothing")
	assert_eq(list.names().size(), cards.size(), "every name again")


func test_a_short_list_has_no_name_box() -> void:
	var list := screen.open_card_list("The deck of a creature", "", _names(20), false)
	await wait_process_frames(2)
	assert_null(list.find_child("ListSearch", true, false), "20 names: no box")


func test_x_looks_at_the_rows_never_at_never_mind() -> void:
	var list := screen.open_card_list("Pick a card", "", _names(30), true)
	list.escape_gives_up = false
	var got: Array[String] = []
	var gave_up := [false]
	list.picked.connect(func(card_name: String) -> void: got.append(card_name))
	list.done.connect(func() -> void: gave_up[0] = true)
	await wait_process_frames(2)
	var rows := list.find_child("ListCards", true, false) as ItemList
	_press(JOY_BUTTON_X)
	await wait_process_frames(1)
	assert_true(layer.is_on(rows), "X: the pointer on the list, not on Never mind")
	assert_eq(_rows_under_pointer(rows), 0, "on its first row")
	# The D-pad walks the rows: down a row (two columns), right a column.
	_press(JOY_BUTTON_DPAD_DOWN)
	await wait_process_frames(1)
	assert_eq(_rows_under_pointer(rows), 2, "down: the row below")
	_press(JOY_BUTTON_DPAD_RIGHT)
	await wait_process_frames(1)
	assert_eq(_rows_under_pointer(rows), 3, "right: the next column")
	_press(JOY_BUTTON_X)
	await wait_process_frames(1)
	assert_eq(list.chosen, list.names()[3], "X there: that row chosen")
	_press(JOY_BUTTON_X)
	await wait_process_frames(1)
	_press(JOY_BUTTON_X)
	await wait_process_frames(2)
	assert_eq(got, [list.names()[3]] as Array[String], "X on Choose: picked")
	assert_false(gave_up[0])


func test_the_dpad_scrolls_a_long_list_and_leaves_it_at_its_end() -> void:
	var list := screen.open_card_list("Pick a card", "", _names(120), true)
	await wait_process_frames(2)
	var rows := list.find_child("ListCards", true, false) as ItemList
	_press(JOY_BUTTON_X)
	await wait_process_frames(1)
	for i in 40:
		_press(JOY_BUTTON_DPAD_DOWN)
	await wait_process_frames(1)
	assert_eq(_rows_under_pointer(rows), 80, "forty rows down, scrolled to")
	assert_gt(rows.get_v_scroll_bar().value, 0.0, "the list scrolled")
	_press(JOY_BUTTON_DPAD_RIGHT)
	for i in 25:
		_press(JOY_BUTTON_DPAD_DOWN)
		if not layer.is_on(rows):
			break
		assert_true(_rows_under_pointer(rows) <= 119, "within the list")
	await wait_process_frames(1)
	assert_false(list.pad_walk(Vector2.DOWN, layer), "below the last row the list lets go")
	assert_true(layer.is_on(list.find_child("ListNever", true, false) as Control),
		"and the hop goes on to the buttons")


func test_b_twice_does_not_give_up_a_reward() -> void:
	var list := screen.open_card_list("Pick a card", "", _names(30), true)
	list.escape_gives_up = false
	var gave_up := [false]
	list.done.connect(func() -> void: gave_up[0] = true)
	await wait_process_frames(2)
	_key(KEY_DOWN)
	assert_ne(list.chosen, "")
	_press(JOY_BUTTON_B)
	await wait_process_frames(1)
	_press(JOY_BUTTON_B)
	await wait_process_frames(2)
	_key(KEY_ESCAPE)
	await wait_process_frames(2)
	assert_false(gave_up[0], "B, B and Escape give up nothing")
	assert_true(WorldScreen._alive(list), "the reward still waits")
	assert_eq(list.chosen, "", "only the card chosen put back")


func test_a_list_to_look_at_still_closes_on_escape() -> void:
	var list := screen.open_card_list("The deck of a creature", "", _names(20), false)
	await wait_process_frames(2)
	_key(KEY_ESCAPE)
	await wait_process_frames(2)
	assert_false(WorldScreen._alive(list), "control: Escape closes a list to look at")


# ---------------------------------------------------------- the trader --

func test_the_traders_list_has_the_keys_and_enter_lights_yes() -> void:
	var trade := screen.open_trade(CardTrade.BAZAAR)
	await wait_process_frames(2)
	trade.fill_now()
	var rows := trade.find_child("TradeCards", true, false) as ItemList
	assert_true(rows.has_focus(), "the list has the keys as the trader opens")
	var owned := screen.player.cards.size()
	_key(KEY_DOWN)
	assert_ne(trade.chosen, "", "an arrow chooses a row")
	var card_name := trade.chosen
	_key(KEY_ENTER)
	var yes := trade.find_child("TradeYes", true, false) as Button
	assert_true(yes.has_focus(), "Enter lights Yes")
	assert_eq(screen.player.cards.size(), owned, "nothing traded yet")
	_key(KEY_ENTER)
	await wait_process_frames(1)
	assert_eq(screen.player.cards.size(), owned + 1, "Enter again trades")
	assert_eq(String(screen.player.cards[-1]["card"]), card_name)
	assert_true(rows.has_focus(), "the keys back on the list")
	_type("x")
	assert_true((trade.find_child("TradeSearch", true, false) as LineEdit).has_focus(),
		"a letter on the list: the name box")


func test_x_in_the_trader_looks_at_the_list_not_a_chip() -> void:
	var trade := screen.open_trade(CardTrade.BAZAAR)
	await wait_process_frames(2)
	trade.fill_now()
	var rows := trade.find_child("TradeCards", true, false) as ItemList
	_press(JOY_BUTTON_X)
	await wait_process_frames(1)
	assert_true(layer.is_on(rows), "X: the list (the first choice was the Colorless chip)")
	_press(JOY_BUTTON_X)
	await wait_process_frames(1)
	assert_ne(trade.chosen, "", "X again: its row chosen")
	_press(JOY_BUTTON_X)
	await wait_process_frames(1)
	assert_true(layer.is_on(trade.find_child("TradeYes", true, false) as Control), "then Yes")


# ------------------------------------------------------ the castle's picks --

func _castle() -> CastleWinPane:
	# The castle's board under it, hidden as the board hides under his pane.
	var board := Control.new()
	board.visible = false
	screen.add_child(board)
	screen._board = board
	var pane := CastleWinPane.make(screen.player, CastleWin.beat(screen.player, 3))
	screen.add_child(pane)
	PaneStyle.centre(pane)
	await wait_process_frames(3)
	pane.choose("continue")
	pane.choose("continue")
	await wait_process_frames(2)
	return pane


func test_the_castles_picks_take_the_keys_and_y_still_lights_yes() -> void:
	var pane := await _castle()
	assert_eq(pane.step, "pick", "control: the picks")
	var rows := pane.find_child("PickCards", true, false) as ItemList
	assert_true(rows.has_focus(), "the list has the keys at a pick")
	_key(KEY_DOWN)
	assert_ne(pane.chosen, "", "an arrow chooses a row")
	var card_name := pane.chosen
	_key(KEY_ENTER)
	var yes := pane.choice("yes")
	assert_true(yes != null and yes.has_focus(), "Enter lights Yes")
	assert_true(pane.picked.is_empty(), "nothing taken yet")
	_key(KEY_ENTER)
	await wait_process_frames(2)
	assert_eq(pane.picked, [card_name] as Array[String], "Enter again takes it")
	assert_true(rows.has_focus(), "the keys on the list for the next pick")
	_key(KEY_DOWN)
	_key(KEY_Y, "y")
	yes = pane.choice("yes")
	assert_true(yes != null and yes.has_focus(), "Y lights Yes, as it did")


func test_x_at_the_castles_picks_looks_at_the_list() -> void:
	var pane := await _castle()
	var rows := pane.find_child("PickCards", true, false) as ItemList
	_press(JOY_BUTTON_X)
	await wait_process_frames(1)
	assert_true(layer.is_on(rows), "X: the list, not the All chip")
	_press(JOY_BUTTON_DPAD_DOWN)
	_press(JOY_BUTTON_X)
	await wait_process_frames(1)
	assert_ne(pane.chosen, "", "X there: its row chosen")
	_press(JOY_BUTTON_X)
	await wait_process_frames(1)
	assert_true(layer.is_on(pane.choice("yes")), "then Yes")
