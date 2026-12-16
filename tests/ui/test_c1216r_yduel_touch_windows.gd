extends GutTest
## ONE TAP, ONE THING (the robustness campaign of 2026-12-16, rduel-1 and
## rduel-3). With the touch layer on ([TouchControls]) a finger is the
## layer's: Godot's own mouse copy of the touch and the raw touch go to it,
## and it clicks once, on the lift. Three places took the copy for their own
## and let the raw touch go on to the layer, so the one tap did two things:
##  - the 1997 Mana Burn! window, sent away by the copy, while the layer's
##    click on the lift landed on the card under it (a land tapped, a burn
##    again at the next phase's end);
##  - a card's coin window after its coin had landed, the same;
##  - the dying total's count, hurried by the tap, while the lift pressed
##    the End of Duel window's OK where it opened under the finger.
## Pinned: the windows go on the layer's own click and nothing under them
## is clicked; a mouse click is as it was; a tap on a turning coin lands it
## and leaves the window up; a tap that hurries the count makes no click.

var _xform: Transform2D
var _stage: CanvasLayer
var layer: Node
var _made: Array[InputEvent] = []
var _saved := {}


func before_each() -> void:
	layer = get_tree().root.get_node_or_null("TouchControls")
	_xform = get_tree().root.get_final_transform()
	for key in [TouchControls.KEY, ManaBurnWindow.STYLE_KEY, CoinFlipShow.STYLE_KEY]:
		_saved[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
	_made.clear()
	layer.synthesized.connect(_on_made)


func after_each() -> void:
	layer.synthesized.disconnect(_on_made)
	for key in _saved:
		if _saved[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _saved[key])
	layer.apply_settings()
	await get_tree().process_frame


func _on_made(event: InputEvent) -> void:
	_made.append(event)


func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _finger(at: Vector2, pressed: bool) -> void:
	var st := InputEventScreenTouch.new()
	st.index = 0
	st.position = _xform * at
	st.pressed = pressed
	Input.parse_input_event(st)


func _mouse(at: Vector2, pressed: bool) -> void:
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = pressed
	mb.position = _xform * at
	mb.global_position = mb.position
	mb.device = 0
	Input.parse_input_event(mb)


## The duel screen on a stage of its own, seat 0 to act in its main phase.
func _screen() -> DuelScreen:
	_stage = CanvasLayer.new()
	_stage.layer = 200
	add_child_autofree(_stage)
	var table := Control.new()
	table.size = Vector2(1280, 800)
	_stage.add_child(table)
	var screen: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	table.add_child(screen)
	await _settle()
	var g := screen.game
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.priority_player = 0
	screen.mode = DuelScreen.Mode.NORMAL
	return screen


## Ten Forests in seat 0's rows (the windows stand over some of them).
func _lands(screen: DuelScreen) -> Array:
	var g := screen.game
	var out := []
	for i in 10:
		var inst := CardInstance.new(CardRegistry.get_card("Forest"), 95000 + i, 0)
		g._instances[inst.id] = inst
		g._put_on_battlefield(inst, 0)
		out.append(inst)
	screen._refresh()
	return out


func _find(node: Node, inst: CardInstance) -> MiniCard:
	if node is MiniCard and (node as MiniCard).instance == inst and (node as MiniCard).is_visible_in_tree():
		return node
	for child in node.get_children():
		var found := _find(child, inst)
		if found != null:
			return found
	return null


## A point inside [param box] over one of [param lands]' cards.
func _spot(screen: DuelScreen, box: Rect2, lands: Array) -> Vector2:
	for inst in lands:
		var card := _find(screen, inst)
		if card == null:
			continue
		var over := card.get_global_rect().intersection(box)
		if over.size.x > 6 and over.size.y > 6:
			return over.get_center()
	return Vector2(-1, -1)


func _tapped(lands: Array) -> int:
	var n := 0
	for inst in lands:
		if inst.tapped:
			n += 1
	return n


func _left_presses() -> int:
	var n := 0
	for e in _made:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed \
				and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			n += 1
	return n


# -------------------------------------------------------- rduel-1: burn --

func test_a_tap_on_the_burn_window_sends_it_away_and_clicks_nothing_under_it() -> void:
	layer.choose(TouchControls.ON)
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	var screen := await _screen()
	var lands := _lands(screen)
	await _settle()
	screen._table_notices.note_burn(0, 2)
	await _settle()
	var burn: ManaBurnWindow = screen._table_notices.burn_window
	assert_true(burn != null and burn.is_holding(), "control: the window holds the duel")
	if burn == null:
		return
	var at := _spot(screen, burn.boxes[0].get_global_rect(), lands)
	assert_true(at.x >= 0.0, "control: a Forest lies under the window")
	if at.x < 0.0:
		return
	_finger(at, true)
	await _settle()
	assert_true(is_instance_valid(burn) and burn.is_holding(),
		"the touch going down is the layer's: the window waits for its click")
	_finger(at, false)
	await _settle()
	await _settle()
	assert_false(is_instance_valid(burn) and burn.is_holding(), "the tap sent the window away")
	assert_eq(_tapped(lands), 0, "and the card under it was not clicked")
	assert_eq(screen.game.players[0].mana_pool.total(), 0, "no mana made")


func test_a_mouse_click_on_the_burn_window_is_as_it_was() -> void:
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	var screen := await _screen()
	var lands := _lands(screen)
	await _settle()
	screen._table_notices.note_burn(0, 2)
	await _settle()
	var burn: ManaBurnWindow = screen._table_notices.burn_window
	var at := _spot(screen, burn.boxes[0].get_global_rect(), lands)
	if at.x < 0.0:
		fail_test("no Forest under the window")
		return
	_mouse(at, true)
	await _settle()
	assert_false(is_instance_valid(burn) and burn.is_holding(), "the press sent the window away")
	_mouse(at, false)
	await _settle()
	assert_eq(_tapped(lands), 0, "a mouse click only closes the window")


# -------------------------------------------------------- rduel-1: coin --

func test_a_tap_closing_a_landed_coin_window_clicks_nothing_under_it() -> void:
	layer.choose(TouchControls.ON)
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	var screen := await _screen()
	var lands := _lands(screen)
	await _settle()
	screen._table_notices.note_flip(0, true, "Mana Clash")
	await _settle()
	var coin: CoinFlipShow = screen._table_notices.coin_show
	assert_not_null(coin, "control: the coin window opened")
	if coin == null:
		return
	coin.advance(CoinFlipShow.FIRST_SPIN + 0.05)
	assert_eq(coin.phase, CoinFlipShow.Phase.LAST, "control: the coin has landed")
	var at := _spot(screen, coin._panel.get_global_rect(), lands)
	if at.x < 0.0:
		fail_test("no Forest under the coin window")
		return
	_finger(at, true)
	await _settle()
	_finger(at, false)
	await _settle()
	await _settle()
	assert_true(not is_instance_valid(coin) or coin.phase == CoinFlipShow.Phase.FADING
		or coin.phase == CoinFlipShow.Phase.GONE, "the tap closed the window")
	assert_eq(_tapped(lands), 0, "and the card under it was not clicked")


func test_a_tap_on_a_turning_coin_lands_it_and_leaves_the_window_up() -> void:
	layer.choose(TouchControls.ON)
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	var screen := await _screen()
	screen._table_notices.note_flip(0, true, "Mana Clash")
	await get_tree().process_frame
	var coin: CoinFlipShow = screen._table_notices.coin_show
	assert_eq(coin.phase, CoinFlipShow.Phase.TURNING, "control: the coin turns")
	var at: Vector2 = coin._panel.get_global_rect().get_center()
	_finger(at, true)
	await _settle()
	_finger(at, false)
	await _settle()
	await _settle()
	assert_true(is_instance_valid(coin), "the window is up")
	if is_instance_valid(coin):
		assert_eq(coin.phase, CoinFlipShow.Phase.LAST, "the coin has landed and the window stands")
		assert_eq(coin.landed, 1)


# ---------------------------------------------------- rduel-3: the count --

func test_a_tap_that_hurries_the_dying_count_makes_no_click() -> void:
	layer.choose(TouchControls.ON)
	var screen := await _screen()
	screen._last_life[1] = 6
	screen.game.players[1].life = -2
	var done := [false]
	var count := func() -> void:
		await screen._run_death_countdown()
		done[0] = true
	count.call()
	await get_tree().process_frame
	assert_true(screen._death_counting, "control: the count runs")
	var at := Vector2(700, 515)   # where the End of Duel window's OK stands
	_finger(at, true)
	await _settle()
	assert_true(done[0], "the tap ended the count")
	assert_eq(layer.gestures().finger_count(), 0, "the tap is not the layer's to click with")
	_made.clear()
	await get_tree().create_timer(0.1).timeout
	_finger(at, false)
	await _settle()
	await _settle()
	assert_eq(_left_presses(), 0, "the lift clicks nothing (the window opening there keeps its OK)")


func test_a_mouse_click_still_hurries_the_count_with_the_layer_on() -> void:
	layer.choose(TouchControls.ON)
	var screen := await _screen()
	screen._last_life[1] = 6
	screen.game.players[1].life = -2
	var done := [false]
	var count := func() -> void:
		await screen._run_death_countdown()
		done[0] = true
	count.call()
	await get_tree().process_frame
	_mouse(Vector2(640, 400), true)
	_mouse(Vector2(640, 400), false)
	await _settle()
	assert_true(done[0], "a real mouse's click ends the count")
