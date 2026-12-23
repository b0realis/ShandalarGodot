extends GutTest
## THE SEVEN ADDITIONS TO THE PLAYERS' SCREENS AND ARCANE INK (the owner,
## 2026-12-22): a booster's cards seen large, a mix button held down, the
## collection by set, the ink earned in all, the Gauntlet's player, the hint
## that the ink pays for something, the new cards marked in the Collection.

var _folder := ""
var _alice := ""
var _profiles_was: Variant = null
var _upright_was: Variant = null


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	_upright_was = Settings.get_value(UprightMode.KEY, null) if Settings.has_value(UprightMode.KEY) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	UprightMode.set_mode(UprightMode.OFF)
	_folder = "user://c1222d_ink_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	DuelRecordBook.read_again()
	ArcaneInk.read_again()
	ArcaneInk.now_unix = 1_800_000_000
	_alice = String(PlayerProfiles.add("Alice", "G")["profile"]["id"])
	PlayerProfiles.set_active(_alice)


func after_each() -> void:
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	if _upright_was == null: Settings.clear_value(UprightMode.KEY)
	else: Settings.set_value(UprightMode.KEY, _upright_was)
	ArcaneInk.now_unix = -1
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	DuelRecordBook.read_again()
	ArcaneInk.read_again()
	_erase(_folder)


func _erase(folder: String) -> void:
	for sub in DirAccess.get_directories_at(folder): _erase(folder.path_join(sub))
	for each in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(each))
	DirAccess.remove_absolute(folder)


func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame


func _opened() -> Array:
	var out := []
	for i in 15:
		out.append({"card": ["Shivan Dragon", "Giant Growth", "Terror", "Counterspell", "Healing Salve"][i % 5],
			"rarity": "rare" if i == 14 else "common", "new": i % 2 == 0})
	return out


func _all_shown() -> InkBooster:
	var stage := InkBooster.play(self, _opened(), {"W": 12, "U": 12, "B": 12, "R": 12, "G": 12})
	stage.show_all()
	return stage


func _action(action: String, target: Control = null) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	if target != null: target.gui_input.emit(event)
	else: Input.parse_input_event(event)


func _click(stage: Control, at: Vector2, index := MOUSE_BUTTON_LEFT) -> void:
	var button := InputEventMouseButton.new()
	button.button_index = index
	button.pressed = true
	button.position = at
	stage._gui_input(button)


## A place on card [param i] its right-hand neighbor leaves open: its left
## strip, where a player points at it.
func _strip(stage: InkBooster, i: int) -> Vector2:
	var slot := stage.slot(i)
	return (slot["at"] as Vector2) + Vector2(-CardPreview.SIZE.x * 0.42 * float(slot["scale"]), 0.0).rotated(float(slot["angle"]))


func _point(stage: Control, at: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	stage._gui_input(move)


# ------------------------------------------------- a booster's cards large --

func test_a_card_of_the_fan_is_raised_whole_and_put_back() -> void:
	var stage := _all_shown()
	await _frames(2)
	_point(stage, _strip(stage, 4))
	await wait_seconds(InkBooster.RAISE_TIME + 0.2)
	var card: Control = stage._cards[4]
	assert_almost_eq(card.rotation, 0.0, 0.001, "upright")
	assert_almost_eq(card.scale.x, float(stage.slot(4)["scale"]) * InkBooster.RAISED, 0.001)
	assert_eq(card.z_index, 1, "over its neighbors")
	assert_true(stage.get_viewport_rect().encloses(Rect2(card.position + CardPreview.SIZE * 0.5 * (1.0 - card.scale.x), CardPreview.SIZE * card.scale.x)), "whole on the screen")
	_point(stage, _strip(stage, 5))
	assert_eq(stage._raised, 5, "along the fan, one after another")
	stage.mouse_exited.emit()
	await wait_seconds(InkBooster.RAISE_TIME + 0.2)
	assert_eq(stage._raised, -1)
	assert_almost_eq(card.scale.x, float(stage.slot(4)["scale"]), 0.001, "back in the fan")
	stage.close()
	await _frames(2)


func test_no_card_is_raised_or_large_before_all_are_shown() -> void:
	var stage := InkBooster.play(self, _opened(), {"W": 60})
	stage.finish_tear()
	stage.raise_card(3)
	assert_eq(stage._raised, -1)
	stage.look_at_card(3)
	assert_eq(stage.looked, -1)
	stage.close()
	await _frames(2)


func test_a_click_shows_a_card_large_and_the_next_goes_back() -> void:
	var stage := _all_shown()
	await _frames(2)
	_click(stage, Vector2(3, 3))
	assert_eq(stage.looked, -1, "beside the fan: nothing")
	_click(stage, stage.slot(14)["at"])
	assert_eq(stage.looked, 14)
	await _frames(1)
	var look := stage.get_node("Look") as Control
	assert_eq((look.get_node("LookName") as Label).text, stage.card_name(14))
	assert_eq((look.get_node("LookRarity") as Label).text, "Rare · new to your collection")
	assert_eq((look.get_node("LookPlace") as Label).text, "15 of 15")
	assert_true(stage._look_seal.visible)
	assert_false(stage._done.visible, "no Done under the card")
	var screen := stage.get_viewport_rect().grow(1.0)
	assert_true(screen.encloses(stage._look_plate.get_global_rect()), "the words on the screen")
	assert_false(stage._look_seal.get_rect().intersects(Rect2(stage._look_card.position, Vector2(CardPreview.SIZE.x, 24.0) * stage._look_card.scale.x)),
		"the seal is off the name and the mana cost")
	stage.look_at_card(1)
	assert_false(stage._look_seal.visible, "an old card wears no seal")
	assert_eq((look.get_node("LookRarity") as Label).text, "Common")
	_click(stage, Vector2(5, 5))
	assert_eq(stage.looked, -1, "back to the fan")
	assert_true(stage._done.visible)
	assert_true(stage._done.has_focus(), "the ring on Done")
	stage.close()
	await _frames(2)


func test_the_arrows_the_wheel_and_the_buttons_go_round() -> void:
	var stage := _all_shown()
	await _frames(2)
	_action("ui_right", stage._done)
	assert_eq(stage.looked, 0, "Right from Done: the first")
	assert_true(stage.has_focus(), "the ring is the stage's: the arrows turn cards")
	_action("ui_left", stage)
	await _frames(1)
	stage.look_at_card(0)
	(stage.get_node("Look/LookPrevious") as Button).pressed.emit()
	assert_eq(stage.looked, 14, "round at the end")
	(stage.get_node("Look/LookNext") as Button).pressed.emit()
	assert_eq(stage.looked, 0)
	_click(stage, Vector2(5, 5), MOUSE_BUTTON_WHEEL_DOWN)
	assert_eq(stage.looked, 1)
	_click(stage, Vector2(5, 5), MOUSE_BUTTON_WHEEL_UP)
	assert_eq(stage.looked, 0)
	stage.close_look()
	_action("ui_left", stage._done)
	assert_eq(stage.looked, 14, "Left from Done: the last")
	stage.close()
	await _frames(2)


func test_space_goes_back_to_the_fan_and_space_again_is_done() -> void:
	var stage := _all_shown()
	await _frames(2)
	stage.look_at_card(7)
	await _frames(1)
	_action("ui_accept")
	await _frames(2)
	assert_eq(stage.looked, -1)
	assert_false(stage.is_queued_for_deletion(), "the booster stays")
	assert_true(stage._done.has_focus())
	stage.close()
	await _frames(2)


func test_escape_goes_back_one_step_at_a_time() -> void:
	var stage := _all_shown()
	await _frames(2)
	stage.look_at_card(2)
	_action("ui_cancel")
	await _frames(2)
	assert_eq(stage.looked, -1, "first the card")
	assert_false(stage.is_queued_for_deletion())
	# Counted by hand: the booster frees itself as it closes, and GUT cannot
	# be asked about a signal of something freed.
	var closed := [0]
	stage.closed.connect(func() -> void: closed[0] += 1)
	_action("ui_cancel")
	await _frames(1)
	assert_eq(closed[0], 1, "then the booster")
	await _frames(2)


# -------------------------------------------------------- a button held down --

func _stepper(window: InkwellsWindow, button_name: String) -> Button:
	return window.find_child(button_name, true, false) as Button


func test_a_mix_button_held_down_goes_on_and_a_click_is_one() -> void:
	ArcaneInk.grant(_alice, {"W": 60, "U": 60})
	var window := InkwellsWindow.open(self, _alice)
	window.set_process(false)
	await _frames(2)
	assert_eq(int(window.mix["W"]), 30)
	var less := _stepper(window, "Less_W")
	less.button_down.emit()
	less.button_up.emit()
	less.pressed.emit()
	assert_eq(int(window.mix["W"]), 29, "a click is one")
	less.button_down.emit()
	window._go_on(InkwellsWindow.HOLD_DELAY - 0.05)
	assert_eq(int(window.mix["W"]), 29, "not before the delay")
	for i in 11: window._go_on(0.1)
	assert_eq(int(window.mix["W"]), 18, "held: eleven more")
	less.button_up.emit()
	less.pressed.emit()
	assert_eq(int(window.mix["W"]), 18, "letting go adds nothing")
	window._go_on(1.0)
	assert_eq(int(window.mix["W"]), 18, "and it has stopped")
	less.button_down.emit()
	less.button_up.emit()
	less.pressed.emit()
	assert_eq(int(window.mix["W"]), 17, "the next click is one again")
	var more := _stepper(window, "More_U")
	more.button_down.emit()
	for i in 40: window._go_on(0.5)
	assert_eq(window.mix_total(), ArcaneInk.BOOSTER_COST, "it ends at 60")
	assert_true(more.disabled)
	assert_null(window._held, "and lets go of itself")
	window.close()
	await _frames(2)


func test_a_finger_resting_on_it_holds_it() -> void:
	var layer: Node = get_tree().root.get_node("TouchControls")
	var was: Variant = Settings.get_value(TouchControls.KEY, null) if Settings.has_value(TouchControls.KEY) else null
	Settings.set_value(TouchControls.KEY, TouchControls.ON)
	layer.apply_settings()
	ArcaneInk.grant(_alice, {"W": 60, "U": 60})
	var over := CanvasLayer.new()
	over.layer = 200
	add_child_autofree(over)
	var window := InkwellsWindow.open(over, _alice)
	await _frames(4)
	var less := _stepper(window, "Less_W")
	var touch := InputEventScreenTouch.new()
	touch.position = get_tree().root.get_final_transform() * less.get_global_rect().get_center()
	touch.pressed = true
	Input.parse_input_event(touch)
	await wait_seconds((TouchGestures.LONG_PRESS_MS / 1000.0) + InkwellsWindow.HOLD_DELAY + 0.6)
	assert_lt(int(window.mix["W"]), 28, "it goes on under the finger")
	var lift := touch.duplicate() as InputEventScreenTouch
	lift.pressed = false
	Input.parse_input_event(lift)
	await _frames(3)
	var there := int(window.mix["W"])
	assert_null(window._held)
	await wait_seconds(0.3)
	assert_eq(int(window.mix["W"]), there, "and stops with it")
	assert_false(layer._left_held or layer._holding, "nothing stays pressed")
	window.close()
	if was == null: Settings.clear_value(TouchControls.KEY)
	else: Settings.set_value(TouchControls.KEY, was)
	layer.apply_settings()
	await _frames(2)


# ------------------------------------------------------ the collection by set --

func test_the_inkwells_say_how_much_of_the_sets_is_found() -> void:
	ArcaneInk._give_cards(_alice, ["Shivan Dragon", "Shivan Dragon", "Juzám Djinn", "Not A Card"])
	var window := InkwellsWindow.open(self, _alice)
	await _frames(3)
	var whole := int(ArcaneInk.progress(_alice)["whole"])
	assert_true((window.find_child("CollectionLine", true, false) as Label).text.begins_with("Your collection: 4 cards, 2 of %d different:" % whole))
	(window.find_child("BySet", true, false) as Button).pressed.emit()
	await _frames(3)
	var sets := window.get_node("CollectionSets") as CollectionSets
	assert_eq((sets.find_child("Whole", true, false) as Label).text, "2 of %d in all" % whole)
	var arabian := sets.find_child("Set_arn", true, false)
	assert_true((arabian.get_node("Count") as Label).text.begins_with("1 of "))
	assert_true(get_viewport().get_visible_rect().encloses((sets._panel as Control).get_global_rect()), "on the screen: %s" % sets._panel.get_global_rect())
	assert_true(sets._done.has_focus())
	_action("ui_cancel")
	await _frames(2)
	assert_null(window.get_node_or_null("CollectionSets"), "Escape closes it")
	assert_false(window.is_queued_for_deletion(), "and it alone")
	assert_true((window.find_child("BySet", true, false) as Button).has_focus(), "the ring where it was")
	window.close()
	await _frames(2)


func test_the_sets_stand_in_the_games_order_and_fit_an_upright_screen() -> void:
	var said := CollectionSets.in_order([{"code": "zzz"}, {"code": "vis"}, {"code": "2ed"}, {"code": "por"}, {"code": "mir"}, {"code": "past"}])
	assert_eq(said.map(func(one: Dictionary) -> String: return one["code"]), ["2ed", "past", "por", "mir", "vis", "zzz"])
	var window_was := get_window().size
	var canvas_was := get_window().content_scale_size
	for canvas: Vector2i in [Vector2i(576, 1024), Vector2i(480, 1067)]:
		get_window().size = canvas
		get_window().content_scale_size = canvas
		await _frames(2)
		var sets := CollectionSets.open(self, _alice)
		await _frames(3)
		assert_true(get_viewport().get_visible_rect().encloses(sets._panel.get_global_rect()), "%s: %s" % [canvas, sets._panel.get_global_rect()])
		assert_gte(sets._done.size.y, 48.0, "a finger tall")
		sets.close()
		await _frames(2)
	get_window().size = window_was
	get_window().content_scale_size = canvas_was
	await _frames(2)


# --------------------------------------------- the record page, the Gauntlet --

func test_the_page_says_the_ink_earned_in_all() -> void:
	assert_eq(ProfileRecordScreen.earned_words({"W": 0, "U": 0, "B": 0, "R": 0, "G": 0}), "")
	assert_eq(ProfileRecordScreen.earned_words({"W": 12, "U": 0, "B": 0, "R": 30, "G": 0}), "Ink earned in duels: 42 in all (12 white, 30 red).")
	var page := ProfileRecordScreen.open(self, _alice, _folder)
	await _frames(2)
	assert_false((page.find_child("EarnedLine", true, false) as Label).visible, "none yet: no line")
	page.queue_free()
	await _frames(1)
	ArcaneInk.award({"id": _alice, "kind": "battle", "result": "won", "at": "x", "cards": ["Giant Growth"], "against": ["Terror"]})
	page = ProfileRecordScreen.open(self, _alice, _folder)
	await _frames(2)
	assert_eq((page.find_child("EarnedLine", true, false) as Label).text, "Ink earned in duels: 10 in all (10 green).")
	page.queue_free()
	await _frames(2)


func test_the_gauntlets_window_says_who_runs_it() -> void:
	var none: Array[String] = []
	var words := func() -> String:
		var dialog := GauntletOptions.new().window(none, Callable(), Callable())
		var label := dialog.find_child("WhoPlaysWords", true, false) as Label
		var said := label.text if label != null else ""
		dialog.free()
		return said
	assert_eq(words.call(), "Player: Alice — counted in their record")
	PlayerProfiles.set_active("")
	assert_eq(words.call(), "Player: a guest — not counted")
	Settings.set_value(PlayerProfiles.SETTING, false)
	assert_eq(words.call(), "", "players off: the window as it was")


# ------------------------------------------------- the ink pays for something --

func test_the_players_button_wears_a_well_when_the_ink_pays() -> void:
	var strip := ProfileStrip.new()
	add_child_autofree(strip)
	await _frames(1)
	assert_false(strip._well.visible)
	var narrow := strip.custom_minimum_size.x
	ArcaneInk.grant(_alice, {"B": 15, "G": 3})
	strip.refresh()
	assert_true(strip._well.visible)
	assert_eq(strip._well.letter, "B", "its deepest ink")
	assert_string_contains(strip.tooltip_text, ProfileStrip.TIP_CARD)
	assert_gt(strip.custom_minimum_size.x, narrow, "room for it")
	ArcaneInk.grant(_alice, {"G": 42})
	strip.refresh()
	assert_eq(strip._well.letter, "G")
	assert_string_contains(strip.tooltip_text, ProfileStrip.TIP_BOOSTER)
	PlayerProfiles.set_active("")
	strip.refresh()
	assert_false(strip._well.visible, "a guest has no ink")
	assert_eq(strip.tooltip_text, ProfileStrip.TIP)


func test_the_well_goes_when_the_ink_is_spent_in_the_inkwells() -> void:
	ArcaneInk.grant(_alice, {"B": 15})
	var strip := ProfileStrip.new()
	add_child_autofree(strip)
	await _frames(1)
	assert_true(strip._well.visible)
	strip.open_players()
	await _frames(2)
	var window := get_tree().root.find_child("PlayersWindow", true, false)
	assert_not_null(window)
	assert_false(ArcaneInk.reveal_card(_alice, "B").is_empty())
	window.call("close")
	await _frames(3)
	assert_false(strip._well.visible)
	assert_eq(strip.tooltip_text, ProfileStrip.TIP)


func test_the_end_of_duel_says_what_the_ink_pays_for() -> void:
	var screen := autofree(DuelScreen.new()) as DuelScreen
	var config := DuelConfig.new()
	config.player_names[0] = "Alice"
	config.player_names[1] = "HAL"
	config.pilots[1] = AiProfile.wizard()
	screen.config = config
	screen.set_meta(DuelRecordBook.COUNTED_META, true)
	var said: Array = []
	for i in 2:
		ArcaneInk.grant(_alice, {"G": 5 if i == 0 else 35})
		DuelRecordBook.count_all([{"id": _alice, "duel": {"kind": "battle", "them": "HAL", "level": "Wizard", "deck": "Green",
			"rules": "Modern", "result": "won", "rec": "", "at": "2027-01-15T08:0%d:00Z" % i,
			"ink": {"cards": ["Giant Growth"], "against": ["Terror"], "conceded": false}}}])
		said.append(screen.ink_award_lines())
	assert_eq(said[0], ["Alice: +10 green ink", "Alice has enough ink to reveal a card."])
	assert_eq(said[1], ["Alice: +10 green ink", "Alice has enough ink for a booster."])


# ------------------------------------------------------- the new cards marked --

func test_the_collection_marks_the_new_cards_once_and_puts_them_first() -> void:
	ArcaneInk._give_cards(_alice, ["Air Elemental", "Bad Moon", "Shivan Dragon"])
	var changing := ArcaneInk._changing(_alice)
	for card_name in ["Terror", "Wrath of God", "Shivan Dragon", "Forest"]: ArcaneInk._find_card(changing["doc"], card_name)
	ArcaneInk._write(changing)
	var builder := CollectionBuilder.make(_alice)
	add_child(builder)
	await _frames(4)
	assert_eq(builder.fresh.keys(), ["Terror", "Wrath of God"], "not a second copy, not a free land")
	var shown: Array = builder._inventory._visible_entries().map(func(entry: Array) -> String: return (entry[0] as CardData).card_name)
	assert_eq(shown.slice(0, 2), ["Terror", "Wrath of God"], "they come first")
	assert_lt(shown.find("Air Elemental"), shown.find("Bad Moon"), "the rest in the sort's order")
	var marked: Array = []
	for cell in builder._inventory._cells:
		if cell.visible and cell.mark != null and cell.mark.visible: marked.append(cell.card_name)
	assert_eq(marked, ["Terror", "Wrath of God"])
	assert_eq(builder._status_label.text, "2 new cards since your last visit: they come first.")
	builder.queue_free()
	await _frames(2)
	builder = CollectionBuilder.make(_alice)
	add_child(builder)
	await _frames(4)
	assert_true(builder.fresh.is_empty(), "seen: new no more")
	assert_eq(builder._status_label.text, CollectionBuilder.WELL_LINE)
	builder.queue_free()
	await _frames(2)
