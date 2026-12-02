extends GutTest
## THE DUEL SCREEN'S SMOOTHNESS FIXES (campaign 2026-12-01, round two):
##
## 1. the player's own spell on top of the chain passes itself when they
##    hold nothing to answer it with, even in a stopped phase — the phase
##    still stops once the chain is empty, an instant in hand still holds
##    the window, and the computer's spell is still held by the Stop;
## 2. the computer's reading pause waits only what is left of it when its
##    timer fires a little early, and Space or Return cut it short;
## 3. a dual land's plate is the same picture, made many times faster;
## 4. a card that taps or untaps keeps its widget (and a pile its rows),
##    and the kept table reads exactly as a rebuilt one.

## Stands in for the computer: it only passes, and counts its turns to act.
class PassingSeat:
	extends RefCounted
	var acted := 0
	func act(game: MtgGame) -> String:
		acted += 1
		return game.pass_priority(1)

var screen: DuelScreen
var pilot: PassingSeat
var g: MtgGame
var _saved_stops: Variant


func before_each() -> void:
	_saved_stops = Settings.get_value(PhaseStops.SETTING_KEY, null)
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = DuelConfig.vs_ai_default(AiProfile.wizard())
	screen.config.pace = 1000.0   # the setup's own timer never fires in a test
	add_child_autofree(screen)
	await get_tree().process_frame
	get_viewport().gui_release_focus()
	pilot = PassingSeat.new()
	screen._ais[1] = pilot
	screen._ai_pending = true
	screen.stops.from_masks(PhaseStops.default_masks())
	g = screen.game
	g._probing = true
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.priority_player = 0
	g.stack.clear()
	for player in g.players:
		player.hand.clear()
		player.battlefield.clear()
		player.mana_pool.clear()
	g.recalculate()
	g._probing = false
	screen.mode = DuelScreen.Mode.NORMAL
	screen._reset_pacing()


func after_each() -> void:
	get_viewport().gui_release_focus()
	if _saved_stops == null:
		Settings.clear_value(PhaseStops.SETTING_KEY)
	else:
		Settings.set_value(PhaseStops.SETTING_KEY, _saved_stops)


func _card(card_name: String, pid: int, zone: int) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, pid)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	inst.zone = zone
	match zone:
		Mtg.Zone.HAND: g.players[pid].hand.append(inst)
		Mtg.Zone.BATTLEFIELD:
			g._put_on_battlefield(inst, pid)
			inst.summoning_sick = false
	return inst


func _press(keycode: Key) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.pressed = pressed
		get_viewport().push_input(key)
	await get_tree().process_frame


func _cast_bears() -> CardInstance:
	var bears := _card("Grizzly Bears", 0, Mtg.Zone.HAND)
	g.players[0].mana_pool.add(Mtg.ManaColor.G, 2)
	assert_eq(g.cast_spell(0, bears, []), "", "control: the Bears are cast")
	screen._refresh()
	return bears


# ------------------------------------- 1. your own spell on top of the chain --

func test_your_own_creature_resolves_without_a_press_in_a_stopped_main_phase() -> void:
	var bears := _cast_bears()
	assert_eq(g.priority_player, 1, "the pass was made for the player: nothing to answer their own Bears with")
	assert_eq(g.stack.size(), 1, "the Bears wait on the computer's reply alone")
	screen._ai_step()
	assert_eq(pilot.acted, 1)
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD, "and resolve")
	assert_eq(g.current_step(), Mtg.Step.MAIN1, "the main phase is not left")
	assert_eq(g.priority_player, 0, "the Stop holds it with the chain empty, as before")
	assert_false(screen._auto_pass_applies())


func test_an_instant_in_hand_with_its_mana_still_holds_the_window() -> void:
	_card("Forest", 0, Mtg.Zone.BATTLEFIELD)
	_card("Llanowar Elves", 0, Mtg.Zone.BATTLEFIELD)   # something to aim it at
	_card("Giant Growth", 0, Mtg.Zone.HAND)
	g.recalculate()
	var bears := _cast_bears()
	assert_eq(g.priority_player, 0, "a response the player could make keeps the window")
	assert_eq(bears.zone, Mtg.Zone.STACK)
	assert_false(screen._auto_pass_applies())


func test_the_computers_spell_is_still_held_by_the_stop() -> void:
	var bolt := _card("Lightning Bolt", 1, Mtg.Zone.HAND)
	g.priority_player = 1
	g.players[1].mana_pool.add(Mtg.ManaColor.R, 1)
	assert_eq(g.cast_spell(1, bolt, [TargetRef.player(0)]), "")
	assert_eq(g.pass_priority(1), "")
	screen._refresh()
	assert_eq(g.priority_player, 0, "control: the player holds priority over the Bolt")
	assert_eq(bolt.zone, Mtg.Zone.STACK, "the Stop holds the computer's spell for them to see")
	assert_false(screen._auto_pass_applies())


func test_the_phase_an_order_came_to_rest_in_passes_your_own_spell_too() -> void:
	screen.stops.clear_all()
	screen._rested_at = screen._phase_key()
	var bears := _cast_bears()
	assert_eq(g.priority_player, 1, "the rest mark does not hold the player's own Bears")
	screen._ai_step()
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(g.priority_player, 0, "and holds the phase once the chain is empty")
	assert_eq(g.current_step(), Mtg.Step.MAIN1)


# ------------------------------------------------- 2. the reading pause --

## The computer's Swords to Plowshares at the player's Bears, on its own turn.
func _their_swords() -> Dictionary:
	var bear := _card("Grizzly Bears", 0, Mtg.Zone.BATTLEFIELD)
	var swords := _card("Swords to Plowshares", 1, Mtg.Zone.HAND)
	g.active_player = 1
	g.priority_player = 1
	g.players[1].mana_pool.add(Mtg.ManaColor.W, 1)
	g.recalculate()
	screen.config.pace = 0.35
	screen._reset_pacing()
	assert_eq(g.cast_spell(1, swords, [TargetRef.card(bear)]), "")
	return {"bear": bear, "swords": swords}


func test_a_timer_that_fires_early_waits_only_what_is_left_of_the_pause() -> void:
	var board := _their_swords()
	screen._opponent_action_wait()   # the Swords noted: two seconds armed
	screen._pace_action_until = Time.get_ticks_msec() + 40
	screen._ai_step()                # the timer fired 40 ms early
	assert_eq(pilot.acted, 0, "the computer still waits")
	assert_true(screen._ai_pending, "on a timer")
	assert_lt(screen._ai_timer.time_left, 0.1,
		"of what was left (40 ms), not a fresh dwell of 0.35 s on top")
	await get_tree().create_timer(0.25).timeout
	assert_eq(pilot.acted, 1, "and acts once that is spent")
	assert_eq((board["bear"] as CardInstance).zone, Mtg.Zone.EXILE)


func _armed_pause() -> Dictionary:
	var board := _their_swords()
	screen._ai_pending = false
	screen._refresh()
	assert_true(screen._ai_pending, "control: the computer's next act is armed")
	assert_gt(screen._ai_timer.time_left, 1.5, "control: behind the two-second reading pause")
	return board


func test_without_a_press_the_pause_stands() -> void:
	var board := _armed_pause()
	await get_tree().create_timer(0.6).timeout
	assert_eq(pilot.acted, 0, "a player who presses nothing sees the pause as before")
	assert_eq((board["bear"] as CardInstance).zone, Mtg.Zone.BATTLEFIELD)


func test_space_cuts_the_reading_pause_short() -> void:
	var board := _armed_pause()
	await _press(KEY_SPACE)
	assert_eq(screen._opponent_action_wait(), 0.0, "the pause is over")
	assert_lte(screen._ai_timer.time_left, 0.351, "the computer acts after its ordinary dwell")
	await get_tree().create_timer(0.6).timeout
	assert_eq(pilot.acted, 1)
	assert_eq((board["bear"] as CardInstance).zone, Mtg.Zone.EXILE,
		"the Swords resolved: the player had nothing to answer with")


func test_return_cuts_the_reading_pause_short_too() -> void:
	# ...and the Done it also gives has not seen the Swords (campaign
	# 2026-12-02, duel F1): with a Counterspell to answer them the player
	# still gets the window.
	_card("Island", 0, Mtg.Zone.BATTLEFIELD)
	_card("Island", 0, Mtg.Zone.BATTLEFIELD)
	_card("Counterspell", 0, Mtg.Zone.HAND)
	var board := _armed_pause()
	await _press(KEY_ENTER)
	assert_eq(screen._opponent_action_wait(), 0.0)
	assert_lte(screen._ai_timer.time_left, 0.351)
	await get_tree().create_timer(0.6).timeout
	assert_eq(pilot.acted, 1, "the computer acted after its ordinary dwell")
	assert_eq(g.priority_player, 0, "the player holds priority")
	assert_eq((board["swords"] as CardInstance).zone, Mtg.Zone.STACK,
		"the Swords wait for the Counterspell")
	assert_eq((board["bear"] as CardInstance).zone, Mtg.Zone.BATTLEFIELD)


# --------------------------------------------------- 3. the dual land plate --

## The plate as it was painted until this campaign: every pixel in turn.
static func _painted_pixel_by_pixel(card_name: String) -> Image:
	var size := DualLandTextBox.TEXTURE_SIZE
	var pair: String = DualLandTextBox.PAIRS[card_name]
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			var edge := mini(mini(x, size.x - 1 - x), mini(y, size.y - 1 - y))
			var band := int(maxi(edge - 3, 0) / float(DualLandTextBox.BAND_WIDTH)) % 2
			var ink: Color = DualLandTextBox.INKS[pair[band]]
			if edge == 0:
				ink = ink.darkened(0.38)
			elif edge == 1:
				ink = ink.lightened(0.20)
			var grain := float((x * 37 + y * 71 + x * y * 13) % 23 - 11) / 1100.0
			img.set_pixel(x, y, Color(ink.r + grain, ink.g + grain, ink.b + grain))
	return img


func test_each_dual_land_plate_is_the_same_picture_made_faster() -> void:
	var made_us := 0
	var painted_us := 0
	for card_name in DualLandTextBox.PAIRS:
		var t0 := Time.get_ticks_usec()
		var made := DualLandTextBox.image_for(card_name)
		made_us += Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()
		var painted := _painted_pixel_by_pixel(card_name)
		painted_us += Time.get_ticks_usec() - t0
		assert_eq(made.get_size(), painted.get_size())
		assert_eq(made.get_format(), painted.get_format())
		assert_true(made.get_data() == painted.get_data(), "%s: pixel for pixel the same" % card_name)
	assert_null(DualLandTextBox.image_for("Forest"))
	gut.p("ten plates: %.1f ms made, %.1f ms painted pixel by pixel" % [made_us / 1000.0, painted_us / 1000.0])
	assert_lt(made_us * 3, painted_us, "a fraction of the pixel-by-pixel time")


# ------------------------------------------- 4. a tap turns the kept card --

## The table card drawing [param inst], wherever it stands.
func _widget_of(inst: CardInstance) -> MiniCard:
	for found: MiniCard in screen.find_children("*", "MiniCard", true, false):
		if found.instance == inst and not found.is_queued_for_deletion():
			return found
	return null


## What a player could read off the table: every control's kind, words,
## tint, turn and place.
func _reading(node: Node, out: Array) -> void:
	for child in node.get_children():
		if child.is_queued_for_deletion() or not (child is Control):
			continue
		var c := child as Control
		var line: Array = [c.get_class(), c.visible, c.tooltip_text, c.modulate,
			snappedf(c.rotation_degrees, 0.01), c.position.round(), c.size.round(),
			c.pivot_offset, c.z_index]
		if c is Label or c is Button:
			line.append(c.get("text"))
		if c is BaseButton:
			line.append((c as BaseButton).disabled)
		if c is TextureRect:
			line.append((c as TextureRect).texture)
		out.append(line)
		_reading(c, out)


func _table_reading() -> Array:
	var out: Array = []
	for pid in 2:
		for row in screen._field_rows[pid]:
			_reading(screen._field_rows[pid][row], out)
		_reading(screen._free_layers[pid], out)
	return out


func _draw(keep: bool) -> void:
	screen.keep_table_widgets = keep
	g.recalculate()
	screen._refresh()
	await get_tree().process_frame
	await get_tree().process_frame


func _big_table() -> Dictionary:
	var out := {"lands": [], "plains": []}
	for i in 7:
		out["lands"].append(_card("Forest", 0, Mtg.Zone.BATTLEFIELD))
	for i in 4:
		out["plains"].append(_card("Plains", 1, Mtg.Zone.BATTLEFIELD))
	out["bear"] = _card("Grizzly Bears", 0, Mtg.Zone.BATTLEFIELD)
	out["angel"] = _card("Serra Angel", 0, Mtg.Zone.BATTLEFIELD)
	out["lion"] = _card("Savannah Lions", 1, Mtg.Zone.BATTLEFIELD)
	var elves := _card("Llanowar Elves", 0, Mtg.Zone.BATTLEFIELD)
	var aura := _card("Holy Strength", 0, Mtg.Zone.BATTLEFIELD)
	aura.attached_to = elves.id
	elves.attachments.append(aura.id)
	out["elves"] = elves
	var placed := _card("Mountain", 0, Mtg.Zone.BATTLEFIELD)
	screen._placements[placed.id] = Vector2(260, 12)
	out["placed"] = placed
	await _draw(true)
	return out


func test_a_tap_or_an_untap_keeps_the_widgets_and_reads_as_a_rebuilt_table() -> void:
	var t := await _big_table()
	var lands: Array = t["lands"]
	var plains: Array = t["plains"]
	var all_mine: Array = g.players[0].battlefield.duplicate()
	var all_theirs: Array = g.players[1].battlefield.duplicate()
	var tap := func(cards: Array, on: bool) -> void:
		for inst: CardInstance in cards: inst.tapped = on
	# [what, the change, slots it may build (only the enchanted Elves' fan)]
	var changes: Array = [
		["three lands of a pile", tap.bind(lands.slice(1, 4), true), 0],
		["the bear attacks", tap.bind([t["bear"]], true), 0],
		["a seat taps out", tap.bind(plains, true), 0],
		["the placed land", tap.bind([t["placed"]], true), 0],
		["the enchanted elves", tap.bind([t["elves"]], true), 1],
		["my untap step", tap.bind(all_mine, false), 1],
		["its untap step", tap.bind(all_theirs, false), 0],
		["the angel and two lands", tap.bind([t["angel"], lands[0], lands[6]], true), 0],
	]
	for change in changes:
		var what: String = change[0]
		var bear := _widget_of(t["bear"])
		var land_row := _widget_of(lands[2]).get_parent()
		(change[1] as Callable).call()
		var built := screen.slots_built
		await _draw(true)
		assert_lte(screen.slots_built - built, int(change[2]), "%s: no card built again but a fan" % what)
		assert_eq(_widget_of(t["bear"]), bear, "%s: the bear keeps its widget" % what)
		assert_eq(_widget_of(lands[2]).get_parent(), land_row, "%s: the pile keeps its rows" % what)
		var kept := _table_reading()
		await _draw(false)
		var rebuilt := _table_reading()
		assert_eq(kept.size(), rebuilt.size(), "%s: as many controls kept as rebuilt" % what)
		if kept.size() == rebuilt.size():
			for i in kept.size():
				if kept[i] != rebuilt[i]:
					assert_eq(str(kept[i]), str(rebuilt[i]), "%s, control %d" % [what, i])
					break
		assert_eq(kept.hash(), rebuilt.hash(), "%s: the kept table reads as a rebuilt one" % what)
		await _draw(true)


func test_a_kept_card_sweeps_round_when_it_taps() -> void:
	var t := await _big_table()
	var bear := _widget_of(t["bear"])
	var row := _widget_of(t["lands"][0])
	bear.animate_turn = true
	row.animate_turn = true
	(t["bear"] as CardInstance).tapped = true
	(t["lands"][0] as CardInstance).tapped = true
	g.recalculate()
	screen._refresh()
	assert_eq(_widget_of(t["bear"]), bear, "control: the bear's widget was kept")
	assert_true(bear._turn != null and bear._turn.is_valid(), "it turns (the 0.22 s sweep), not jumps")
	assert_lt(bear.rotation_degrees, MiniCard.TAP_TURN_DEGREES)
	assert_true(row._turn != null and row._turn.is_valid(), "and so does a pile's row")
	await get_tree().create_timer(MiniCard.TAP_TURN_SECONDS + 0.1).timeout
	assert_eq(bear.rotation_degrees, MiniCard.TAP_TURN_DEGREES, "landing turned")
	assert_eq(row.rotation_degrees, MiniCard.TAP_TURN_DEGREES)
	(t["bear"] as CardInstance).tapped = false
	g.recalculate()
	screen._refresh()
	assert_eq(_widget_of(t["bear"]), bear)
	assert_eq(bear.rotation_degrees, 0.0, "and flat again at once when it untaps, as a new card is")
