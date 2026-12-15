extends GutTest
## THE 1997 EFFECT CARDS ON THE TABLE (campaign 2026-12-15, pfx — `Show
## invisible effects`, Ctrl+I; [EffectCards], [EffectCardLayer]).
##
## WHAT IS PINNED. With the switch off the table is today's: no effect
## card anywhere, and the whole tree of both territories identical to a
## table that has no lasting effect at all. With it on, each lasting
## effect on a permanent is a yellow card behind it in its fan — titled by
## its 1997 family, wearing its source's picture, one card a source — and a
## delayed trigger with no permanent under it stands in its seat's
## territory. The card leaves with its effect (the turn, the shield used,
## the permanent gone, the switch). Resting the pointer on one shows it on
## the large card; the keys and the pad's D-pad reach it too; an attacker
## takes its cards into the Combat window; the chrome at 150% moves
## nothing on the table. With the 1997 frame in the skin the card wears
## it, without it a flat yellow.

const SCREEN := Vector2(1280, 800)

var screen: DuelScreen
var _saved := {}
var _next_id := 96400
var layer: Node


func before_each() -> void:
	_saved = {}
	for key in [EffectCards.TOGGLE, DuelScreenOptions.UI_SCALE_KEY, PadControls.KEY]:
		_saved[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
	Settings.set_value(EffectCards.TOGGLE, false)
	layer = get_tree().root.get_node_or_null("PadControls")
	get_viewport().gui_release_focus()
	# On a layer of its own above the test runner's panel, at the window's
	# origin: the pad's pointer and the hover work in the window.
	var stage := CanvasLayer.new()
	stage.layer = 200
	add_child_autofree(stage)
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	stage.add_child(screen)
	screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	screen.size = SCREEN
	await get_tree().process_frame
	await get_tree().process_frame
	screen.stops.clear_all()
	for pid in 2:
		screen.game.players[pid].battlefield.clear()
	await _redraw()


func after_each() -> void:
	if layer != null:
		layer.flush()
	get_viewport().gui_release_focus()
	for key in _saved:
		if _saved[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _saved[key])
	if layer != null:
		layer.apply_settings()
	await get_tree().process_frame


# ---------------------------------------------------------------- helpers --

func _summon(card_name: String, pid: int) -> CardInstance:
	var g: MtgGame = screen.game
	var inst := CardInstance.new(CardRegistry.get_card(card_name), _next_id, pid)
	_next_id += 1
	g._instances[inst.id] = inst
	g._put_on_battlefield(inst, pid)
	inst.summoning_sick = false
	return inst


## Do [param work] as the resolution of [param source]'s spell or ability:
## the engine's own stamp reads the resolving card, so this is the door a
## real cast comes through (tests/unit/test_c1215_pfx_effect_notes.gd makes
## the real casts).
func _as(source: CardInstance, work: Callable) -> void:
	var g: MtgGame = screen.game
	var item := StackItem.new()
	item.kind = Mtg.StackKind.SPELL
	item.card = source
	item.controller = source.controller_id
	g._resolving_item = item
	g._resolving_source = source.data.card_name
	work.call()
	g._resolving_item = null
	g._resolving_source = ""


func _spell(card_name: String) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), _next_id, 0)
	_next_id += 1
	screen.game._instances[inst.id] = inst
	return inst


func _growth(on: CardInstance) -> void:
	_as(_spell("Giant Growth"), func() -> void:
		screen.game.continuous.add_until_eot_pump(on.id, 3, 3))


func _show(on: bool) -> void:
	Settings.set_value(EffectCards.TOGGLE, on)
	await _redraw()


func _redraw() -> void:
	screen.game.recalculate()
	screen._refresh()
	await get_tree().process_frame
	await get_tree().process_frame


func _cards(root: Node = null) -> Array[MiniCard]:
	var out: Array[MiniCard] = []
	var stack: Array = [screen if root == null else root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.is_queued_for_deletion():
			continue
		if n is MiniCard:
			out.append(n)
		for c in n.get_children():
			stack.append(c)
	return out


## Every effect card on the screen.
func _effect_cards(root: Node = null) -> Array[MiniCard]:
	var out: Array[MiniCard] = []
	for card in _cards(root):
		if card.instance != null and EffectCards.is_effect(card.instance.data):
			out.append(card)
	return out


func _host_widget(inst: CardInstance) -> MiniCard:
	for card in _cards():
		if card.instance == inst:
			return card
	return null


func _titles(cards: Array) -> Array:
	var out: Array = []
	for card in cards:
		out.append((card as MiniCard).instance.data.card_name)
	out.sort()
	return out


## The whole tree under both territories as text: every node's class,
## name, place, size, visibility and words.
func _table_print() -> PackedStringArray:
	var out := PackedStringArray()
	for pid in 2:
		_print_node((screen._half_rows[pid] as Control).get_parent(), "", out)
	return out


func _print_node(node: Node, indent: String, out: PackedStringArray) -> void:
	if node.is_queued_for_deletion():
		return
	var line := "%s%s %s" % [indent, node.get_class(), node.name if not node.name.begins_with("@") else "@"]
	if node is Control:
		var c := node as Control
		line += " %s %s v=%s t=%s" % [c.position, c.size, c.visible, c.tooltip_text]
	if node is Label:
		line += " '%s'" % (node as Label).text
	out.append(line)
	for child in node.get_children():
		_print_node(child, indent + " ", out)


# ================================================ off: today's table --

func test_the_switch_is_off_until_the_player_turns_it_on() -> void:
	assert_false(EffectCards.shown())
	assert_true(DuelOptions.menu_toggle_live(EffectCards.TOGGLE), "and it is live")
	for row in DuelOptions.MENU_TOGGLES:
		if row["key"] == EffectCards.TOGGLE:
			assert_false(bool(row["default"]), "off is the default")


func test_off_the_table_is_what_it_is_without_any_lasting_effect() -> void:
	# The three kinds today's table shows nothing of: a regeneration
	# shield, a doom at end of turn, a waiting trigger.
	var skeletons := _summon("Drudge Skeletons", 0)
	var goblin := _summon("Mons's Goblin Raiders", 0)
	var giant := _summon("Stone Giant", 0)
	_summon("Hill Giant", 1)
	await _redraw()
	var bare := _table_print()
	var g: MtgGame = screen.game
	_as(skeletons, func() -> void: g.add_regeneration_shield(skeletons))
	_as(giant, func() -> void: g.doom_at_next_end_step(goblin))
	g.schedule_end_step_token(1, CardRegistry.get_card("Grizzly Bears"), _spell("Rukh Egg"))
	assert_eq(EffectNotes.all(g).size(), 3, "control: three lasting effects in the engine")
	await _redraw()
	assert_eq(_effect_cards().size(), 0, "no effect card anywhere")
	assert_eq(screen._effect_layer.get_child_count(), 0, "and none in the territories")
	assert_false(screen._effect_layer.is_processing(), "the layer sleeps")
	for inst in [skeletons, goblin, giant]:
		assert_eq(screen._fan_steps(inst), 0, "%s's fan is as it was" % inst.data.card_name)
		assert_eq(screen._fan_reminders(inst), screen._text_change_ghost_data(inst))
	assert_eq(_table_print(), bare, "the whole tree of both territories is unchanged")


func test_on_and_off_again_leaves_the_table_as_it_was() -> void:
	var bear := _summon("Grizzly Bears", 0)
	_growth(bear)
	await _redraw()
	var off := _table_print()
	await _show(true)
	assert_eq(_effect_cards().size(), 1, "control: the card came")
	assert_ne(_table_print(), off)
	await _show(false)
	assert_eq(_effect_cards().size(), 0)
	assert_eq(_table_print(), off, "off again is the same table, node for node")


# ====================================================== on: the cards --

func test_a_pumped_creature_wears_a_powerup_effect_card_behind_it() -> void:
	var bear := _summon("Grizzly Bears", 0)
	_growth(bear)
	await _show(true)
	var host := _host_widget(bear)
	var cards := _effect_cards()
	assert_eq(cards.size(), 1)
	var card: MiniCard = cards[0]
	assert_eq(card.name, "EffectCard0")
	assert_eq(card.instance.data.card_name, "PowerUp Effect", "the 1997 family title")
	assert_eq(card.instance.data.oracle_text, "Grizzly Bears gains +3/+3 until end of turn.")
	assert_eq(EffectCards.source_of(card.instance.data), "Giant Growth")
	assert_eq(card.instance.id, -1, "a reminder, not a card of the game")
	assert_eq(card.get_parent(), host.get_parent(), "in the host's fan")
	assert_lt(card.get_index(), host.get_index(), "behind the host")
	assert_eq(card.size, MiniCard.SIZE, "a whole card, like an Aura")
	assert_eq(card.position, host.position + Vector2(DuelScreen.AURA_PEEK.x, -DuelScreen.AURA_PEEK.y),
		"one fan step out, where an Aura would stand")
	assert_true(card.disabled, "for information only: it never presses")
	assert_true(card.has_meta(DuelScreen.GHOST_META))
	assert_eq(card.art_override, EffectCards.art_for("Giant Growth"), "its source's picture")
	assert_eq(screen._fan_steps(bear), 1)


func test_each_kind_of_the_slice_is_a_card_with_its_1997_title() -> void:
	var g: MtgGame = screen.game
	var bear := _summon("Grizzly Bears", 0)
	var giant := _summon("Hill Giant", 1)
	var skeletons := _summon("Drudge Skeletons", 0)
	var goblin := _summon("Mons's Goblin Raiders", 0)
	var orcs := _summon("Ironclaw Orcs", 1)
	_growth(bear)
	_as(_spell("Pradesh Gypsies"), func() -> void: g.continuous.add_until_eot_pump(giant.id, -2, 0))
	_as(skeletons, func() -> void: g.add_regeneration_shield(skeletons))
	_as(_spell("Jump"), func() -> void:
		g.continuous.add_until_eot_pump(orcs.id, 0, 0, [Mtg.Keyword.FLYING]))
	_as(_spell("Berserk"), func() -> void: g.doom_at_next_end_step(goblin))
	await _show(true)
	var by_host := {}
	for card in _effect_cards():
		for other in card.get_parent().get_children():
			if other is MiniCard and (other as MiniCard).instance != null \
					and (other as MiniCard).instance.id >= 0 \
					and (other as MiniCard).instance.zone == Mtg.Zone.BATTLEFIELD \
					and (other as MiniCard).instance.attached_to == -1:
				by_host[(other as MiniCard).instance.data.card_name] = card.instance.data.card_name
	assert_eq(by_host, {
		"Grizzly Bears": "PowerUp Effect",
		"Hill Giant": "Weakness Effect",
		"Drudge Skeletons": "Regeneration Effect",
		"Ironclaw Orcs": "Ability Effect",
		"Mons's Goblin Raiders": "Death Effect",
	}, "on both seats' permanents: the table is one table")


func test_one_source_on_one_permanent_is_one_card() -> void:
	# Stone Giant's throw, 1997: one `Ability Effect` card that says both
	# halves.
	var g: MtgGame = screen.game
	var stone := _summon("Stone Giant", 0)
	var goblin := _summon("Mons's Goblin Raiders", 0)
	_as(stone, func() -> void:
		g.continuous.add_until_eot_pump(goblin.id, 0, 0, [Mtg.Keyword.FLYING])
		g.doom_at_next_end_step(goblin))
	_growth(goblin)
	await _show(true)
	var cards := _effect_cards()
	assert_eq(_titles(cards), ["Ability Effect", "PowerUp Effect"], "two sources, two cards")
	for card in cards:
		if card.instance.data.card_name == "Ability Effect":
			assert_eq(card.instance.data.oracle_text, "Mons's Goblin Raiders gains flying until end of turn. Mons's Goblin Raiders is destroyed at end of turn.")
	assert_eq(screen._fan_steps(goblin), 2)


func test_effect_cards_stand_outside_the_auras() -> void:
	var g: MtgGame = screen.game
	var bear := _summon("Grizzly Bears", 0)
	var aura := CardInstance.new(CardRegistry.get_card("Holy Strength"), _next_id, 0)
	_next_id += 1
	g._instances[aura.id] = aura
	aura.zone = Mtg.Zone.HAND
	g.players[0].hand.append(aura)
	g.attach_aura_from_anywhere(aura, bear, 0)
	_growth(bear)
	await _show(true)
	var host := _host_widget(bear)
	var card: MiniCard = _effect_cards()[0]
	var aura_w := _host_widget(aura)
	assert_eq(aura_w.position, host.position + Vector2(DuelScreen.AURA_PEEK.x, -DuelScreen.AURA_PEEK.y),
		"the Aura keeps its place nearest the host")
	assert_eq(card.position, host.position + Vector2(DuelScreen.AURA_PEEK.x, -DuelScreen.AURA_PEEK.y) * 2.0,
		"the effect card one step further out")
	assert_lt(card.get_index(), aura_w.get_index(), "and behind it")


# ================================================ leaving with the effect --

func test_the_card_leaves_at_end_of_turn() -> void:
	var bear := _summon("Grizzly Bears", 0)
	_growth(bear)
	await _show(true)
	assert_eq(_effect_cards().size(), 1)
	screen.game.continuous.expire_until_eot()
	await _redraw()
	assert_eq(_effect_cards().size(), 0)
	assert_eq(screen._fan_steps(bear), 0, "the fan closes")


func test_the_card_leaves_when_the_shield_is_used() -> void:
	var g: MtgGame = screen.game
	var skeletons := _summon("Drudge Skeletons", 0)
	_as(skeletons, func() -> void: g.add_regeneration_shield(skeletons))
	await _show(true)
	assert_eq(_titles(_effect_cards()), ["Regeneration Effect"])
	g.destroy(skeletons)
	assert_eq(skeletons.zone, Mtg.Zone.BATTLEFIELD, "control: it regenerated")
	await _redraw()
	assert_eq(_effect_cards().size(), 0)


func test_the_card_leaves_with_its_permanent() -> void:
	var bear := _summon("Grizzly Bears", 0)
	_growth(bear)
	await _show(true)
	assert_eq(_effect_cards().size(), 1)
	screen.game.destroy(bear, false)
	await _redraw()
	assert_eq(_effect_cards().size(), 0, "no card stands for an effect on nothing")


func test_a_face_down_permanent_wears_none() -> void:
	var bear := _summon("Grizzly Bears", 0)
	_growth(bear)
	bear.face_down = true
	await _show(true)
	assert_eq(_effect_cards().size(), 0, "every line of it would say the card's name")


# ================================================== the large card --

func test_resting_the_pointer_on_it_shows_it_on_the_large_card() -> void:
	var bear := _summon("Grizzly Bears", 0)
	_growth(bear)
	await _show(true)
	var card: MiniCard = _effect_cards()[0]
	assert_eq(card.mouse_filter, Control.MOUSE_FILTER_PASS, "the board under the fan keeps its clicks")
	card.mouse_entered.emit()
	var big: CardPreview = screen._card_preview
	assert_eq(big._shown, card.instance)
	assert_eq(big._name_label.text, "PowerUp Effect")
	assert_eq(big._type_label.text, "Effect — Giant Growth", "the source card is named on the type line")
	assert_eq(big._oracle.text, "Grizzly Bears gains +3/+3 until end of turn.")
	assert_false(big._set_text.visible, "an effect card is of no set")
	assert_eq(big._pt_label.text, "", "and has no power and toughness")
	assert_eq(big._art.texture, EffectCards.art_for("Giant Growth"))


func test_a_source_that_may_not_be_named_is_an_effect_alone() -> void:
	var bear := _summon("Grizzly Bears", 0)
	screen.game.continuous.add_until_eot_pump(bear.id, 1, 1)   # nothing resolving
	await _show(true)
	var card: MiniCard = _effect_cards()[0]
	card.mouse_entered.emit()
	assert_eq(screen._card_preview._type_label.text, "Effect")
	assert_null(card.art_override, "no picture: there is no card to take it from")


# ============================================== no permanent under it --

func test_a_waiting_trigger_stands_in_its_seats_territory() -> void:
	var g: MtgGame = screen.game
	_summon("Hill Giant", 1)
	g.schedule_end_step_token(1, CardRegistry.get_card("Grizzly Bears"), _spell("Rukh Egg"))
	await _show(true)
	var theirs: Array = screen._effect_layer.cards_of(1)
	assert_eq(theirs.size(), 1)
	assert_eq(screen._effect_layer.cards_of(0).size(), 0)
	var card: MiniCard = theirs[0]
	assert_eq(card.name, "LooseEffectCard")
	assert_eq(card.instance.data.card_name, "Rukh Egg", "a delayed trigger wears its source's name")
	assert_eq(card.instance.data.oracle_text, "Put a Grizzly Bears token into play at end of turn.")
	await get_tree().process_frame
	var half: Rect2 = ((screen._half_rows[1] as Control).get_parent() as Control).get_global_rect()
	var rect := card.get_global_rect()
	assert_true(half.encloses(rect), "inside the opponent's territory: %s in %s" % [rect, half])
	assert_almost_eq(rect.position.x, half.position.x + EffectCardLayer.LANE, 0.5,
		"one card in from the left: the Spell Chain's lane stays clear")
	assert_eq(rect.size, MiniCard.SIZE)
	card.mouse_entered.emit()
	assert_eq(screen._card_preview._type_label.text, "Effect — Rukh Egg")
	# ...and it leaves when the trigger fires, or the switch goes off.
	g._end_step_tokens.clear()
	await _redraw()
	assert_eq(screen._effect_layer.get_child_count(), 0)
	assert_false(screen._effect_layer.is_processing())


func test_my_own_waiting_trigger_stands_under_the_situation_bar() -> void:
	var g: MtgGame = screen.game
	var bear := _summon("Grizzly Bears", 0)
	g.schedule_end_step_action(func() -> void: pass, bear, 0, "At end of turn, something happens.")
	for scale in [1.0, 1.5]:
		DuelScreenOptions.set_ui_scale(scale)
		screen._apply_ui_scale()
		await _show(true)
		await get_tree().process_frame
		var card: MiniCard = screen._effect_layer.cards_of(0)[0]
		var rect := card.get_global_rect()
		var bar: Control = screen._situation_bar
		var over: Rect2 = bar.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, bar.size)
		assert_false(over.intersects(rect), "at %d%%: clear of the bar (%s vs %s)" % [roundi(scale * 100), rect, over])
		assert_eq(rect.size, MiniCard.SIZE, "at %d%%: the table's one card size" % roundi(scale * 100))
		var half: Rect2 = ((screen._half_rows[0] as Control).get_parent() as Control).get_global_rect()
		assert_true(half.encloses(rect), "inside my territory")
		await _show(false)


func test_a_players_damage_shield_is_no_effect_card() -> void:
	# The portrait's shield chip tells it (the owner's pick).
	var g: MtgGame = screen.game
	g.players[0].prevention_shield_filters.append({"desc": "Circle of Protection: Red (Hill Giant)",
		"filter": func(_source: CardInstance) -> bool: return false})
	g.combat_damage_prevented = true
	await _show(true)
	assert_eq(_effect_cards().size(), 0)
	assert_eq(screen._effect_layer.get_child_count(), 0)
	assert_true(screen._protection_badges[0].visible, "control: the chip is up")


# ================================================= the Combat window --

func test_an_attacker_takes_its_effect_cards_into_the_combat_window() -> void:
	assert_eq(screen._combat_window.card_builder, Callable(screen, "_make_widget"),
		"control: the window builds its cards as the territories do")
	var bear := _summon("Grizzly Bears", 0)
	_growth(bear)
	await _show(true)
	var built: Control = screen._combat_window.card_builder.call(bear)
	add_child_autofree(built)
	var inside := _effect_cards(built)
	assert_eq(inside.size(), 1, "the fan comes with the creature")
	assert_eq(inside[0].instance.data.card_name, "PowerUp Effect")


# =================================================== the keys, the pad --

func _key(action: String) -> void:
	for pressed in [true, false]:
		var ev := InputEventAction.new()
		ev.action = action
		ev.pressed = pressed
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await get_tree().process_frame
	await get_tree().process_frame


func test_the_keys_walk_up_into_the_fan_and_show_the_card() -> void:
	Settings.set_value(PadControls.KEY, PadControls.OFF)
	layer.apply_settings()
	var g: MtgGame = screen.game
	var bear := _summon("Grizzly Bears", 0)
	_growth(bear)
	_as(_spell("Jump"), func() -> void:
		g.continuous.add_until_eot_pump(bear.id, 0, 0, [Mtg.Keyword.FLYING]))
	await _show(true)
	var host := _host_widget(bear)
	var first := host.get_parent().get_node("EffectCard0") as MiniCard
	var second := host.get_parent().get_node("EffectCard1") as MiniCard
	assert_eq(first.focus_mode, Control.FOCUS_ALL, "the keys can stand on it")
	host.grab_focus()
	await get_tree().process_frame
	await _key("ui_up")
	assert_eq(get_viewport().gui_get_focus_owner(), first, "Up from the host: its nearest effect card")
	assert_eq(screen._card_preview._shown, first.instance, "and the large card shows it")
	await _key("ui_up")
	assert_eq(get_viewport().gui_get_focus_owner(), second, "Up again: the next")
	assert_eq(screen._card_preview._shown, second.instance)
	await _key("ui_down")
	await _key("ui_down")
	assert_eq(get_viewport().gui_get_focus_owner(), host, "Down comes back to the creature")


func test_the_pads_d_pad_hops_onto_the_effect_card() -> void:
	Settings.set_value(PadControls.KEY, PadControls.ON)
	layer.apply_settings()
	# The pad's pointer works in the viewport: the screen at its origin.
	var bear := _summon("Grizzly Bears", 0)
	_growth(bear)
	await _show(true)
	await get_tree().process_frame
	var host := _host_widget(bear)
	var card: MiniCard = _effect_cards()[0]
	assert_true(card.has_meta("pad_target"), "a hop target, though it never presses")
	assert_true(PadControls._listens(card))
	layer.point_at(host)
	layer.flush()
	await get_tree().process_frame
	await get_tree().process_frame
	for pressed in [true, false]:
		var jb := InputEventJoypadButton.new()
		jb.device = 0
		jb.button_index = JOY_BUTTON_DPAD_UP
		jb.pressed = pressed
		Input.parse_input_event(jb)
		Input.flush_buffered_events()
		layer.flush()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(get_tree().root.gui_get_hovered_control(), card, "Up from the creature lands on what is seen of its effect card")
	assert_eq(screen._card_preview._shown, card.instance, "and the large card shows it")
	layer.flush()


# ============================================ the frame, with a skin and without --

func test_the_card_wears_the_1997_frame_or_a_flat_yellow() -> void:
	var bear := _summon("Grizzly Bears", 0)
	_growth(bear)
	await _show(true)
	var card: MiniCard = _effect_cards()[0]
	assert_eq(MiniCard.frame_skin_key(card.instance.data), "card_frame_special")
	assert_eq(MiniCard.frame_color(card.instance.data), EffectCards.YELLOW)
	var box := card.get_theme_stylebox("normal")
	var frame := GameSkin.texture(EffectCards.FRAME_KEY)
	if frame != null:
		assert_true(box is StyleBoxTexture, "with the skin: the 1997 frame")
		assert_eq((box as StyleBoxTexture).texture, frame)
		assert_eq(Vector2i(frame.get_size()), GameSkin.SIZES[EffectCards.FRAME_KEY],
			"at its 1997 size, whatever the file's pixels")
	else:
		assert_true(box is StyleBoxFlat, "without it: a flat card")
		assert_eq((box as StyleBoxFlat).bg_color, EffectCards.YELLOW.darkened(0.45), "in the effect cards' yellow")
	# The host keeps its own frame either way.
	assert_ne(MiniCard.frame_skin_key(bear.data), EffectCards.FRAME_KEY)


func test_the_skin_knows_the_frames_1997_size_so_a_2x_picture_is_worn_at_it() -> void:
	assert_eq(GameSkin.SIZES.get(EffectCards.FRAME_KEY), Vector2i(228, 325))
	var path := "user://c1215_pfx_frame_2x.png"
	var image := Image.create_empty(456, 650, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.9, 0.6, 0.2))
	assert_eq(image.save_png(path), OK)
	var worn := GameSkin.picture(ProjectSettings.globalize_path(path), EffectCards.FRAME_KEY)
	assert_not_null(worn)
	assert_eq(Vector2i(worn.get_size()), Vector2i(228, 325), "a 2x file is the same card on the table")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
