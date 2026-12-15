extends GameTest
## THE HAND WINDOW'S HOME, AND THE ROWS BESIDE IT (the follow-up round of
## 2026-12-15, H3). The owner: *"The default hand window lies over the land
## column, which hides the land Take back mana acts on."* — and his pick,
## "rows end beside the hand, always".
##
## The player's hand window, until it is dragged, stands against the right
## edge of the screen just under the seam (1120, 412 on 1280 x 800), and
## the land and artifact rows of a territory end at the left side of a hand
## window that stands against that edge over it — decided once, as the
## duel opens ([method DuelScreen._seat_hand_windows]). So no pile lies
## under the window, and a land tapped by a click stays in sight.
##
## Dragging the window during a duel moves no card: the ruling of
## 2026-09-04 (*"When I move my hand stack, also other cards move on the
## table. They shouldn't."*) stands, and is pinned here again. A window the
## player has dragged keeps its place over the duels; if that place is not
## against the right edge, the rows run to the half's end as they did.

var screen: DuelScreen
var referee: SgPracticeMatch
var _saved := {}
const KEYS := ["hand_stack_pos", "opp_hand_stack_pos", "hand_style", DuelScreenOptions.UI_SCALE_KEY]
const HOME := Vector2(1120, 412)        # on 1280 x 800
const GAP := 6.0
const MID := ["Forest", "Mountain", "Forest", "Mountain", "Forest", "Mountain", "Sol Ring",
	"Grizzly Bears", "Hill Giant"]


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	for key: String in KEYS:
		_saved[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
		Settings.clear_value(key)
	super.before_each()


func after_each() -> void:
	for key: String in KEYS:
		if _saved[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _saved[key])
	referee = null
	screen = null
	g = null
	await get_tree().process_frame


# ---------------------------------------------------------------- fixture --

## A Test hands duel (a staged position) on a table of 1280 x 800
## pixels: [param mine] in play for the seat below and seven cards in its
## hand.
func _open(mine: Array) -> void:
	var position := DuelPosition.new()
	for n in mine:
		position.add(0, DuelPosition.TABLE, n)
	for n in ["Craw Wurm", "Giant Growth", "Lightning Bolt", "Forest", "Fireball", "Llanowar Elves", "Shatter"]:
		position.add(0, DuelPosition.HAND, n)
	for n in ["Swamp", "Swamp", "Island", "Scathe Zombies"]:
		position.add(1, DuelPosition.TABLE, n)
	position.active_player = 0
	position.step = Mtg.Step.MAIN1
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = DuelConfig.vs_ai_default(AiProfile.wizard()).for_test(position, 6061)
	screen.config.pace = 1000.0
	var stage := CanvasLayer.new()
	stage.layer = 200
	add_child_autofree(stage)
	var holder := Control.new()
	holder.size = Vector2(1280, 800)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(holder)
	holder.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await wait_process_frames(3)
	g = screen.game
	for card in g.players[0].battlefield:
		card.summoning_sick = false
	screen._refresh()
	await wait_process_frames(3)


func _window(on: DuelScreen = null) -> StackHand:
	return (screen if on == null else on)._hand_rows[1] as StackHand


## The rectangles of seat [param pid]'s land and artifact piles.
func _piles(pid := 0, on: DuelScreen = null) -> Array[Rect2]:
	var table: DuelScreen = screen if on == null else on
	var out: Array[Rect2] = []
	for row_id in [DuelScreen.Row.LANDS, DuelScreen.Row.OTHER]:
		for pile in (table._field_rows[pid][row_id] as Control).get_children():
			if pile is Control and (pile as Control).visible and not pile.is_queued_for_deletion():
				out.append((pile as Control).get_global_rect())
	return out


## The furthest right any of those piles reaches.
func _piles_end(pid := 0, on: DuelScreen = null) -> float:
	var end := 0.0
	for box in _piles(pid, on):
		end = maxf(end, box.end.x)
	return end


## Where each card drawn on the board stands, by instance id.
func _board_cards() -> Dictionary:
	var out := {}
	_collect(screen, out)
	return out


func _collect(node: Node, out: Dictionary) -> void:
	if node is StackHand:
		return
	if node is MiniCard and (node as MiniCard).instance != null and (node as MiniCard).is_visible_in_tree():
		out[(node as MiniCard).instance.id] = (node as MiniCard).get_global_rect()
	for child in node.get_children():
		_collect(child, out)


func _assert_piles_clear_of(window: Control, label: String) -> void:
	var box := window.get_global_rect()
	var piles := _piles()
	assert_gt(piles.size(), 0, "control: piles on the table (%s)" % label)
	for pile in piles:
		assert_false(pile.intersects(box), "%s: the pile at %s is not under the hand window %s" % [
			label, str(pile), str(box)])


# ------------------------------------------------------------- the home --

func test_the_window_stands_against_the_right_edge_under_the_seam() -> void:
	await _open(MID)
	var hand := _window()
	assert_false(Settings.has_value("hand_stack_pos"), "control: never dragged")
	assert_eq(hand.position, HOME, "its home on 1280 x 800")
	assert_almost_eq(hand.get_global_rect().end.x, 1280.0 - GAP, 0.5, "against the right edge")
	assert_gt(hand.position.y, 400.0, "its title bar under the seam")
	assert_eq(Settings.hand_stack_pos(), HOME, "and the settings' own answer agrees")
	assert_false(Settings.has_value("hand_stack_pos"), "seating it stores nothing")


func test_the_home_follows_the_size_of_the_screen() -> void:
	# A game window of another size (a viewport of its own, as a LAN test's).
	var position := DuelPosition.new()
	for n in MID:
		position.add(0, DuelPosition.TABLE, n)
	for n in ["Craw Wurm", "Giant Growth", "Lightning Bolt"]:
		position.add(0, DuelPosition.HAND, n)
	position.active_player = 0
	position.step = Mtg.Step.MAIN1
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1600, 900)
	add_child_autofree(viewport)
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = DuelConfig.vs_ai_default(AiProfile.wizard()).for_test(position, 6062)
	screen.config.pace = 1000.0
	viewport.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await wait_process_frames(4)
	g = screen.game
	var hand := _window()
	assert_eq(screen.size, Vector2(1600, 900), "control: the screen fills the window")
	assert_eq(hand.position, Vector2(1600.0 - StackHand.WIDTH - GAP, 462.0), "right edge, 12 rows under the seam")
	_assert_piles_clear_of(hand, "1600 x 900")
	assert_almost_eq(_piles_end(), hand.position.x - GAP, 0.5, "the piles hug the window")
	# The game's window made smaller during the duel: the window that was
	# never dragged goes with the edge, and the piles with it.
	viewport.size = Vector2i(1280, 800)
	await wait_process_frames(4)
	assert_eq(hand.position, HOME)
	_assert_piles_clear_of(hand, "back on 1280 x 800")
	assert_almost_eq(_piles_end(), HOME.x - GAP, 0.5)
	assert_false(Settings.has_value("hand_stack_pos"), "and nothing was stored")


# ------------------------------------------------- the rows beside it --

func test_no_pile_lies_under_the_window_in_mid_game() -> void:
	await _open(MID)
	var hand := _window()
	_assert_piles_clear_of(hand, "six lands and Sol Ring")
	assert_almost_eq(_piles_end(), hand.position.x - GAP, 0.5, "the last pile stands beside the window")
	assert_eq(_piles().size(), 3, "control: two land piles and the artifact")


func test_the_first_land_stands_whole_beside_it() -> void:
	await _open(["Forest"])
	var hand := _window()
	_assert_piles_clear_of(hand, "turn one")
	var land := _piles()[0]
	assert_almost_eq(land.end.x, hand.position.x - GAP, 0.5)
	assert_almost_eq(land.size.x, CardPile.WIDTH, 0.5, "at its whole width")


func test_a_land_tapped_by_a_click_stays_in_sight() -> void:
	await _open(MID)
	var hand := _window()
	var forest: CardInstance = g.players[0].battlefield[0]
	screen._on_card_clicked(forest)
	await wait_process_frames(4)
	assert_true(forest.tapped, "control: the click tapped it")
	_assert_piles_clear_of(hand, "a Forest tapped")
	var cards := _board_cards()
	assert_true(cards.has(forest.id), "the tapped Forest is drawn")
	if cards.has(forest.id):
		assert_false((cards[forest.id] as Rect2).intersects(hand.get_global_rect()),
			"and not under the hand window")


func test_the_opponents_rows_and_the_creatures_are_as_they_were() -> void:
	await _open(MID)
	assert_almost_eq(_piles_end(1), 1280.0 - DuelScreen.BOARD_INSET, 0.5,
		"the opponent's piles run to their half's end: no window stands over it at the edge")
	var creatures: Control = screen._field_rows[0][DuelScreen.Row.CREATURES]
	var first: Control = null
	for child in creatures.get_children():
		if child is Control and (child as Control).visible:
			first = child
			break
	assert_not_null(first)
	if first != null:
		assert_almost_eq(first.get_global_rect().position.x, creatures.get_global_rect().position.x, 0.5,
			"the creature row still begins at the left")


func test_a_card_may_still_be_dropped_under_the_window() -> void:
	await _open(MID)
	var layer: Control = screen._free_layers[0]
	assert_almost_eq(screen._placement_bounds(0).end.x, layer.size.x, 0.5,
		"the playfield a moved card may stand in runs to the half's own edge")


# ------------------------- the ruling of 2026-09-04: a drag moves no card --

func test_dragging_the_window_during_a_duel_moves_no_card() -> void:
	await _open(MID)
	var hand := _window()
	var before := _board_cards()
	assert_gt(before.size(), 6, "control: cards on the board")
	var ends := []
	for row_id in [DuelScreen.Row.LANDS, DuelScreen.Row.OTHER]:
		ends.append((screen._field_rows[0][row_id] as SqueezeRow).get("end_before"))
	# A real drag by the title bar's middle, across the table and back.
	var grip := hand._title_bg.get_global_rect().get_center()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = hand._title_bg.size * 0.5
	press.global_position = grip
	hand._on_title_input(press)
	for to in [grip - Vector2(300, 0), grip - Vector2(600, -100), Vector2(500, 500)]:
		var pull := InputEventMouseMotion.new()
		pull.position = to
		pull.global_position = to
		hand._on_title_input(pull)
		await wait_process_frames(2)
		screen._refresh()
		await wait_process_frames(2)
		var during := _board_cards()
		for id in before:
			assert_eq(during.get(id), before[id], "card %d stood still with the window at %s" % [id, str(hand.position)])
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = Vector2(500, 500)
	release.global_position = Vector2(500, 500)
	hand._on_title_input(release)
	await wait_process_frames(3)
	assert_ne(hand.position, HOME, "control: the window was dragged away")
	assert_true(Settings.has_value("hand_stack_pos"), "and its place is remembered")
	screen._refresh()
	await wait_process_frames(3)
	var after := _board_cards()
	for id in before:
		assert_eq(after.get(id), before[id], "card %d did not move when the window was dropped" % id)
	var now := []
	for row_id in [DuelScreen.Row.LANDS, DuelScreen.Row.OTHER]:
		now.append((screen._field_rows[0][row_id] as SqueezeRow).get("end_before"))
	assert_eq(now, ends, "the rows end where they ended when the duel opened")
	for con in hand.item_rect_changed.get_connections():
		assert_ne((con["callable"] as Callable).get_object(), screen, "the board does not listen to the window")


# --------------------------------------------------- a remembered place --

func test_a_remembered_place_is_kept_and_the_rows_run_to_the_edge() -> void:
	# The old default, as a profile holds it after a drag dropped it there.
	Settings.set_value("hand_stack_pos", Vector2(1062, 412))
	await _open(MID)
	var hand := _window()
	assert_eq(hand.position, Vector2(1062, 412), "a dragged window opens where it was left")
	assert_almost_eq(_piles_end(), 1280.0 - DuelScreen.BOARD_INSET, 0.5,
		"not against the right edge: the rows run to the half's end, as before")
	assert_eq(Settings.get_value("hand_stack_pos", null), Vector2(1062, 412), "the stored place is untouched")


func test_a_remembered_place_against_the_edge_has_the_rows_beside_it() -> void:
	Settings.set_value("hand_stack_pos", Vector2(1126, 470))
	await _open(MID)
	var hand := _window()
	assert_eq(hand.position, Vector2(1126, 470))
	_assert_piles_clear_of(hand, "dropped against the right edge")
	assert_almost_eq(_piles_end(), 1126.0 - GAP, 0.5)


func test_the_fan_hand_changes_nothing() -> void:
	Settings.set_value("hand_style", "fan")
	await _open(MID)
	assert_null(_window(), "control: no hand window")
	assert_almost_eq(_piles_end(), 1280.0 - DuelScreen.BOARD_INSET, 0.5, "the rows run to the half's end")


# ------------------------------------------------------------ UI scale --

func test_at_ui_scale_150_the_window_and_the_rows_stand_the_same() -> void:
	Settings.set_value(DuelScreenOptions.UI_SCALE_KEY, 1.5)
	await _open(MID)
	var hand := _window()
	assert_eq(hand.position, HOME, "the table is not scaled: the same home")
	assert_eq(hand.scale, Vector2.ONE)
	_assert_piles_clear_of(hand, "150%")
	assert_almost_eq(_piles_end(), HOME.x - GAP, 0.5)


## Every land pile of the half below starts at or under the bar's foot.
func _assert_lands_under_the_bar(label: String, piles_expected := -1) -> void:
	var bar: Control = screen._situation_bar
	var foot := bar.global_position.y + screen._bar_line_height() * bar.scale.y
	var lands: Control = screen._field_rows[0][DuelScreen.Row.LANDS]
	var piles := 0
	for pile in lands.get_children():
		if pile is Control and (pile as Control).visible:
			piles += 1
			assert_gte((pile as Control).get_global_rect().position.y, foot,
				"%s: a land pile starts under the bar's foot, no name band hidden" % label)
	if piles_expected >= 0:
		assert_eq(piles, piles_expected, "control: the land piles (%s)" % label)


func test_the_land_piles_start_under_the_bars_foot() -> void:
	await _open(MID)
	var bar: Control = screen._situation_bar
	assert_almost_eq(screen._bar_line_height(), bar.size.y, 1.0,
		"control: the screen measures the bar's one line as it stands (42 rows with the skin, 45 without)")
	var foot := bar.global_position.y + bar.size.y
	var lands: Control = screen._field_rows[0][DuelScreen.Row.LANDS]
	assert_almost_eq(lands.get_global_rect().position.y, 406.0, 0.5, "control: the row's top")
	assert_gt(foot, 406.0, "control: the bar's foot lies over the row's top")
	_assert_lands_under_the_bar("100%", 2)
	var tops: Array = []
	for pile in lands.get_children():
		if pile is Control and (pile as Control).visible:
			tops.append((pile as Control).get_global_rect().position.y)
	assert_almost_eq(float(tops.min()), foot + 2.0, 1.0, "the full pile hangs just under the bar's foot")
	assert_almost_eq(float(tops.max()), 440.0, 0.5, "the single land, centred in the row, did not move")


func test_at_150_they_start_under_the_larger_bars_foot() -> void:
	Settings.set_value(DuelScreenOptions.UI_SCALE_KEY, 1.5)
	await _open(MID)
	var bar: Control = screen._situation_bar
	assert_gt(bar.global_position.y + bar.size.y * bar.scale.y, 440.0,
		"control: at 150% the bar reaches well into the half below")
	_assert_lands_under_the_bar("150%", 2)
	# The scale put back in Duel Screen Options: the piles follow the bar.
	Settings.set_value(DuelScreenOptions.UI_SCALE_KEY, 1.0)
	screen._apply_ui_scale()
	await wait_process_frames(3)
	_assert_lands_under_the_bar("back at 100%", 2)
	var lands: Control = screen._field_rows[0][DuelScreen.Row.LANDS]
	assert_almost_eq(float((lands as SqueezeRow).get("top_inset")),
		bar.global_position.y + screen._bar_line_height() + 2.0 - lands.get_global_rect().position.y, 1.0,
		"the inset is the bar's one-line foot again")


# ------------------------------------------------------ a hotseat table --

func test_at_a_private_hotseat_each_seats_rows_end_beside_its_window() -> void:
	# A dealt duel, not a staged one: a Test hands duel is never private.
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = DuelConfig.hotseat_default()
	screen.config.hotseat_privacy = true
	screen.config.rng_seed = 92000
	var stage := CanvasLayer.new()
	stage.layer = 200
	add_child_autofree(stage)
	# A seat's window is placed against the game's window, not the table:
	# the table is given the window's own size.
	var view := get_viewport().get_visible_rect().size
	var holder := Control.new()
	holder.size = view
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(holder)
	holder.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await wait_process_frames(3)
	g = screen.game
	assert_true(screen.config.private_hotseat(), "control: a private hotseat table")
	var next := 97000
	for pid in 2:
		for card_name in ["Forest", "Forest", "Mountain", "Sol Ring"]:
			var card := CardInstance.new(CardRegistry.get_card(card_name), next, pid)
			next += 1
			g._instances[card.id] = card
			g._put_on_battlefield(card, pid)
	screen._refresh()
	await wait_process_frames(4)
	for pid in 2:
		var seat := screen._hand_rows[1 - pid] as HotseatHand
		assert_not_null(seat, "seat %d has its own window" % pid)
		if seat == null:
			continue
		var edge := seat.global_position.x + seat._full_width()
		assert_gt(edge, view.x - 16.0, "seat %d's window stands against the right edge (%s)" % [pid, str(seat.position)])
		var piles := _piles(pid)
		assert_gt(piles.size(), 0, "control: seat %d has piles" % pid)
		assert_almost_eq(_piles_end(pid), seat.global_position.x - GAP, 0.5,
			"seat %d's rows end beside its window" % pid)
	assert_false(Settings.has_value("hand_stack_pos"), "a hotseat table stores no corner")
	_assert_lands_under_the_bar("hotseat")


# ----------------------------------------------------------- a LAN seat --

func _room(seat: int) -> Dictionary:
	return {"id": "r1", "name": "Home table", "seat": seat,
		"names": ["Azure Fox", "Amber Owl"], "revision": 1,
		"ready": [true, true], "connected": [true, true], "game": referee.view(seat),
		"deck_names": referee.deck_names.duplicate(), "deck": {}}


func test_a_lan_seats_view_has_the_same_home_and_rows(seat = use_parameters([0, 1])) -> void:
	for card_name in ["Forest", "Forest", "Mountain", "Sol Ring"]:
		put_battlefield(seat, card_name)
	referee = SgPracticeMatch.new(42)
	referee.game = g
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	advance_to_step(Mtg.Step.MAIN1)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var view := SgDuelView.new()
	view.stops.from_masks(PackedInt32Array([255, 255, 255, 255]))
	viewport.add_child(view)
	view.present(_room(seat), true, false)
	await wait_process_frames(5)
	var hand := _window(view)
	assert_not_null(hand, "control: the seat's hand window")
	if hand == null:
		return
	assert_eq(hand.position, HOME, "the seat's own window at its home")
	var piles := _piles(0, view)
	assert_gt(piles.size(), 0, "control: the seat's piles, on the half below")
	for pile in piles:
		assert_false(pile.intersects(hand.get_global_rect()), "no pile under the window")
	assert_almost_eq(_piles_end(0, view), HOME.x - GAP, 0.5)


# ------------------------------------------------------------- the row --

func test_a_row_ends_before_the_column_it_is_given() -> void:
	var row := SqueezeRow.new()
	row.align = SqueezeRow.Align.END
	row.position = Vector2(100, 50)
	row.size = Vector2(600, 110)
	add_child_autofree(row)
	var cards: Array[Control] = []
	for i in 3:
		var card := Control.new()
		card.custom_minimum_size = Vector2(132, 106)
		row.add_child(card)
		cards.append(card)
	await wait_process_frames(2)
	assert_almost_eq(cards[2].get_global_rect().end.x, 700.0, 0.5, "control: an END row hugs its own end")
	row.set("end_before", 540.0)
	await wait_process_frames(2)
	assert_almost_eq(cards[2].get_global_rect().end.x, 540.0, 0.5, "now it ends before the column")
	assert_almost_eq(cards[0].get_global_rect().position.x, 540.0 - 3 * 132.0 - 2 * SqueezeRow.SEPARATION, 0.5)
	# Too little room before the column: the cards slide under one another
	# and the last keeps its whole width, as in any full row.
	row.set("end_before", 400.0)
	await wait_process_frames(2)
	assert_almost_eq(cards[2].get_global_rect().end.x, 400.0, 0.5)
	assert_almost_eq(cards[0].get_global_rect().position.x, 100.0, 0.5)
	row.set("end_before", INF)
	await wait_process_frames(2)
	assert_almost_eq(cards[2].get_global_rect().end.x, 700.0, 0.5, "and without one it is as it was")
