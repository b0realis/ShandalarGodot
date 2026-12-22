class_name MpnDuelTable
extends DuelScreen
## [QoL] The real duel furniture, with no local game driver or action inputs.
## Only the rendering helpers are called. Missing MPN effects are not guessed.
##
## THE TABLE LIKE THE GAME (campaign 2026-12-17; the owner chose from
## pictures): each seat's hand is the duel's own hand window as the duel
## shows an opponent's — the bar with the count the record gives, a card
## the record shows in that hand listed face up under it; the Situation
## Bar carries the step in the duel's own phase names, or the event; the
## Showcase shows the card that acted; combat is the 1997 Combat window
## and Combat Bar, read-only ([method _refresh]); what happened is shown
## on the table ([MpnEventShow]); the duel's log window is one click (its
## Log button, or L) away. Nothing of it writes a setting of the player's:
## the hand windows are pinned, and the Combat window and the log window
## are dragged without keeping their place ([method _keep_place_unsaved]).

var projection := MpnProjection.new()
var _built := false
## What happened, shown on the table.
var cues: MpnEventShow = null
## The strip's Log button, or [method open_log]'s caller, asked for the log
## window: the player fills it, as only the player knows the record.
signal log_toggled(on: bool)

## A replay's table has no computer to think ([ThinkGate]).
func _thinks_here() -> bool:
	return false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game = projection
	config = DuelConfig.new()
	config.panel_colors.assign(["blue", "red"])
	stops = PhaseStops.new() # don't display or edit the player's live phase stops
	_build_ui()
	_built = true
	# Strip every action callback installed by the duel furniture. Replay
	# cards are built later, with inspection callbacks only. No menu, pass,
	# concede, drag-to-play, transport action or duel-layout toggle can fire.
	_disconnect_actions(self)
	# THE SPELL CHAIN STILL FOLDS (0.50.65 bug campaign, k3-7): its band's
	# ▼ is a way of looking, not an action, and the strip above cut it
	# too — the gadget stood there and did nothing. The gadget and a left
	# click on the folded band (the window icon's job) come back; the
	# band's right-click menu does not, as no menu fires in a replay.
	_chain_gadget.pressed.connect(func() -> void:
		_set_chain_minimized(not _chain_minimized))
	_chain_head.gui_input.connect(_on_replay_chain_head_input)
	_chain_box.under_band_changed.connect(func(_count: int) -> void:
		_dress_chain_head())
	# The Don't auto tap marks button too (the bug campaign of 2026-12-16,
	# hshell-5): its own toggle writes the player's saved switch, which a
	# replay must never touch, and it did nothing on this table. The
	# Situation Bar stays, without its Done, Cancel and Skip.
	for control in [_arrange_button, _expand_button, _screen_options_button,
		_no_auto_tap_button, _effect_cards_button, _combat_window, _combat_bar, _window_icon,
		_pass_button, _cancel_button, _skip_button]:
		if control != null: control.hide()
	_situation_bar.show()
	# The duel's own Log button on the strip: a way of looking.
	if _log_button != null:
		_log_button.show()
		_log_button.toggled.connect(func(on: bool) -> void: log_toggled.emit(on))
	# Minimize and restore are ways of looking too (the window's ▼ and the
	# window icon in the Phase Bar), as in the duel.
	_combat_window.minimize_toggled.connect(func(on: bool) -> void:
		_combat_minimized = on
		_refresh())
	if _window_icon != null:
		_window_icon.pressed.connect(func() -> void:
			_combat_minimized = false
			_combat_window.minimized = false
			_refresh())
	_keep_place_unsaved(_combat_window)
	_flight.queue_free()
	_flight = null
	_seat_hand_bars()
	for pid in 2:
		_grave_icons[pid].gui_input.connect(_open_public_pile.bind(pid))
		_exile_icons[pid].gui_input.connect(_open_public_pile.bind(pid))
		_life_buttons[pid].resized.connect(_fit_life_panel.bind(pid))
		if _deck_stacks.size() == 2 and _deck_stacks[pid] != null:
			_deck_stacks[pid].gui_input.connect(_open_public_cards.bind(pid))
	resized.connect(_fit_hands.call_deferred)
	resized.connect(_fit_combat_window.call_deferred)
	# Whenever the board or the bar has moved — a new size, the table's
	# first place inside Past Games — once their containers have sorted.
	var lands := _field_rows[0].get(Row.LANDS) as Control if _field_rows.has(0) else null
	if lands != null: lands.item_rect_changed.connect(_fit_hands.call_deferred)
	_situation_bar.item_rect_changed.connect(_fit_hands.call_deferred)
	_fit_hands.call_deferred()
	cues = MpnEventShow.new()
	cues.table = self
	add_child(cues)

## Each seat's hand window, as the duel shows an opponent's: the opponent's
## window is one already; the player's own may be the fan (the Options'
## hand display), which a replay does not use — a window like the other
## stands in for it. Pinned: a replay keeps no window place of the player's.
func _seat_hand_bars() -> void:
	if _hand_rows.size() != 2: return
	if not _hand_rows[1] is StackHand:
		_hand_rows[1].hide()
		var own := StackHand.new()
		own.set_deck_color(config.panel_colors[0])
		add_child(own)
		_hand_rows[1] = own
	for row in _hand_rows:
		(row as StackHand).pinned = true
		row.preview = _card_preview
		row.show()
	_arrows.hand_anchors = [_hand_rows[1], _hand_rows[0]]

## No row of the table ends short for a hand window at the duel's place:
## the replay's stand at the top middle of each half ([method _fit_hands]).
func _band_beside_hand(_pid: int, _right: float) -> float:
	return 0.0

## THE LAND ROW UNDER THE BAR'S FOOT, IN THE TABLE'S OWN UNITS (the lead's
## review of the tour, 2026-12-17). The duel measures the room the lower
## seat's land row leaves for the Situation Bar from the two global
## positions, once, as the duel opens — right for a duel that fills the
## screen unscaled. This table is drawn smaller than the screen ([method
## MpnPlayer._fit_table]) and, inside Past Games, gets its place after its
## first frame: the room came out as the whole upper half, and the land
## piles stood below the board, under the player's controls. Measured here
## in the table's own units, again whenever the table is laid out ([method
## _fit_hands]).
func _keep_lands_under_the_bar() -> void:
	if not _field_rows.has(0) or size.y <= 0.0 or _situation_bar == null: return
	var row := _field_rows[0].get(Row.LANDS) as SqueezeRow
	if row == null: return
	var inverse := get_global_transform().affine_inverse()
	var foot := (inverse * _situation_bar.global_position).y + _bar_line_height() * DuelScreenOptions.ui_scale()
	var inset := maxf(roundf(foot + 2.0 - (inverse * row.global_position).y), 0.0)
	if not is_equal_approx(row.top_inset, inset): row.top_inset = inset

## The windows have no double-click cast and no drag in a replay.
func _arm_hand_auto_cast(_hand: Control) -> void:
	pass

## A hand window lists what the record shows of that hand, nothing more;
## its bar says the count the record gives ([method _refresh]).
func _hand_shown(pid: int) -> Array:
	return game.players[pid].hand.duplicate()

## The Combat window over the seam of the board as it is laid out now, in
## the table's own coordinates: the table may be drawn smaller than the
## screen ([method MpnPlayer._fit_table]), and on its first observation
## it is not laid out yet.
func _fit_combat_window() -> void:
	if _combat_window == null or not _combat_window.visible or not is_inside_tree(): return
	var area := get_global_transform().affine_inverse() * _board_area()
	if area.size.x > 0.0 and area.size.y > 0.0: _combat_window.fit(area)

## The words on the Situation Bar.
func say(text: String) -> void:
	if _prompt_label != null:
		_prompt_label.text = text
		_fit_prompt()

## The Showcase shows [param inst]: the card that acted. A face-down or
## absent card shows the back.
func showcase(inst: CardInstance) -> void:
	if inst == null or inst.face_down: _card_preview.show_back()
	else: _card_preview.show_card(inst)

## THE DUEL'S LOG WINDOW over the upper right of the table, holding
## [param lines] (the record's words up to the step shown); [method
## append_log] follows it a line at a time.
func open_log(lines: PackedStringArray) -> void:
	if not duel_log_is_open():
		var window := DuelLog.new()
		window.closed.connect(_on_duel_log_closed)
		window.notice.connect(say)
		window.failed.connect(say)
		add_child(window)
		# The table may be drawn smaller than the screen ([method
		# MpnPlayer._fit_table]): the duel's corner, in the table's own units.
		var factor := maxf(0.01, get_global_transform().get_scale().x)
		window.place(Vector2(get_viewport_rect().size.x / factor - DuelLog.SIZE.x - 12.0, 8.0))
		window.set_names(PackedStringArray([config.player_names[0], config.player_names[1]]))
		_keep_place_unsaved(window)
		_duel_log = window
	_duel_log.fill(lines)
	if _log_button != null: _log_button.set_pressed_no_signal(true)

func append_log(line: String) -> void:
	if duel_log_is_open(): _duel_log.append_line(line)

func close_log() -> void:
	_close_duel_log()

## A WINDOW DRAGGED WITHOUT KEEPING ITS PLACE: the Combat window and the
## log window save where the player leaves them (`combat_window_pos`,
## `duel_log_pos`) — the duel's settings, which a replay never writes. Their
## title bars are handed a drag of this table's that moves them and keeps
## nothing.
func _keep_place_unsaved(window: Control) -> void:
	var stack: Array[Node] = [window]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children())
		if not node is Control: continue
		for connection in node.get_signal_connection_list("gui_input"):
			var callback: Callable = connection.callable
			if callback.get_object() == window and callback.get_method() == &"_on_bar_input":
				node.gui_input.disconnect(callback)
				node.gui_input.connect(_drag_unsaved.bind(window))

func _drag_unsaved(event: InputEvent, window: Control) -> void:
	var press := event as InputEventMouseButton
	if press != null and press.button_index == MOUSE_BUTTON_LEFT:
		if press.pressed: window.set_meta(&"mpn_drag", press.global_position - window.global_position)
		else: window.remove_meta(&"mpn_drag")
		return
	var motion := event as InputEventMouseMotion
	if motion != null and window.has_meta(&"mpn_drag"):
		window.global_position = motion.global_position - Vector2(window.get_meta(&"mpn_drag"))
		if window is CombatWindow: (window as CombatWindow)._user_positioned = true
		window.call(&"_clamp_on_screen")

## Every card drawn on the table by its record handle: handle -> Rect2.
func card_rects() -> Dictionary:
	var found := {}
	_collect_cards(self, found)
	var rects := {}
	for handle in found:
		var rect := TargetArrows.anchor_rect(found[handle])
		if rect.size != Vector2.ZERO: rects[handle] = rect
	return rects

func widget_for(handle: String) -> MiniCard:
	var found := {}
	_collect_cards(self, found)
	return found.get(handle)

func _collect_cards(node: Node, found: Dictionary) -> void:
	if node == cues or node.is_queued_for_deletion(): return
	if node is CanvasItem and not (node as CanvasItem).visible: return
	if node is MiniCard:
		var inst: CardInstance = (node as MiniCard).instance
		if inst != null and inst.has_meta("mpn_handle") and not found.has(inst.get_meta("mpn_handle")):
			found[inst.get_meta("mpn_handle")] = node
	for child in node.get_children(): _collect_cards(child, found)

func hand_rect(pid: int) -> Rect2:
	var anchor: Control = _arrows.hand_anchors[pid] if pid >= 0 and pid < 2 else null
	return anchor.get_global_rect() if anchor != null and anchor.is_visible_in_tree() else Rect2()

func life_rect(pid: int) -> Rect2:
	return _life_buttons[pid].get_global_rect() if pid >= 0 and pid < 2 else Rect2()

func library_rect(pid: int) -> Rect2:
	return _deck_stacks[pid].get_global_rect() if pid >= 0 and pid < 2 and _deck_stacks.size() == 2 and _deck_stacks[pid] != null else Rect2()

func graveyard_rect(pid: int) -> Rect2:
	return _grave_icons[pid].get_global_rect() if pid >= 0 and pid < 2 else Rect2()

## The life total of [param pid] flashes: red for a loss, green for a gain.
func flash_life(pid: int, gain: bool, seconds: float) -> void:
	var life := _life_buttons[pid]
	life.modulate = Color(0.6, 1.6, 0.6) if gain else Color(1.8, 0.55, 0.5)
	var tween := life.create_tween()
	tween.tween_property(life, "modulate", Color.WHITE, clampf(seconds * 0.8, 0.1, 0.6))

## A display copy of a recorded row (the Showcase's card that has left).
var _maker: MpnProjection = null

func display_card(row: Dictionary) -> CardInstance:
	if _maker == null or _maker._ids.size() > 4096: _maker = MpnProjection.new()
	return _maker._card(row)

## A left click on the folded band restores the chain (k3-7).
func _on_replay_chain_head_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and _chain_minimized:
		_set_chain_minimized(false)

func _disconnect_actions(node: Node) -> void:
	for signal_info in node.get_signal_list():
		for connection in node.get_signal_connection_list(signal_info.name):
			var callback: Callable = connection.callable
			if callback.get_object() == self: node.disconnect(signal_info.name, callback)
	for child in node.get_children(): _disconnect_actions(child)

func present(state: Dictionary, headers: Dictionary) -> void:
	projection.ingest(state, headers)
	_keep_cards()
	for pid in 2: config.player_names[pid] = projection.players[pid].player_name
	# A card shown at a later instant must never remain visible after rewind
	# or concealment. Full-screen inspection belongs to the same observation.
	_card_preview.show_back()
	if _fullscreen_card != null: _fullscreen_card.dismiss()
	_close_graveyard()
	_refresh()

# --- campaign 2026-11-26: the replay table kept between steps ---
#
# Every step shown freed every card on the table and built each again
# (42 ms at 33 permanents, 73 ms at 53, measured), because the projection
# makes every card a new object for each observation and the table's kept
# slots are named by the card objects ([method DuelScreen._slot_key]).
#
# ONE OBJECT A HANDLE, FOR AS LONG AS IT IS THE SAME CARD: after each
# observation the card last shown under a handle takes over EVERYTHING the
# new one holds and stands in its place in the projection, so a card that
# did not change is the same object the table already draws. Nothing of the
# earlier observation is left on it; a handle that names another card, or
# one turned face up or down, is a new object and is built anew.
var _kept_cards: Dictionary = {}
static var _card_fields: PackedStringArray = []

func _keeps_table_widgets() -> bool:
	return keep_table_widgets

func _keep_cards() -> void:
	var standing: Dictionary = {}
	var swap: Dictionary = {}
	for handle in projection.rows:
		var fresh := projection.find_instance(projection.local_id(handle))
		if fresh == null: continue
		var kept: CardInstance = _kept_cards.get(handle)
		if kept != null and kept != fresh and kept.face_down == fresh.face_down \
				and kept.data.card_name == fresh.data.card_name:
			_take_over(kept, fresh)
			swap[fresh] = kept
			standing[handle] = kept
		else:
			standing[handle] = fresh
	_kept_cards = standing
	if swap.is_empty(): return
	for id in projection._instances.keys():
		if swap.has(projection._instances[id]): projection._instances[id] = swap[projection._instances[id]]
	for player in projection.players:
		for zone: Array in [player.battlefield, player.phased_out, player.hand,
				player.library, player.graveyard, player.exile, player.ante]:
			for at in zone.size():
				if swap.has(zone[at]): zone[at] = swap[zone[at]]
	for zone: Array in projection.command:
		for at in zone.size():
			if swap.has(zone[at]): zone[at] = swap[zone[at]]
	for item in projection.stack:
		if swap.has(item.card): item.card = swap[item.card]

## [param kept] becomes what [param fresh] is: every field and every note.
static func _take_over(kept: CardInstance, fresh: CardInstance) -> void:
	if _card_fields.is_empty():
		for property in fresh.get_property_list():
			if int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
				_card_fields.append(String(property.name))
	for field in _card_fields:
		kept.set(field, fresh.get(field))
	for note in kept.get_meta_list():
		if not fresh.has_meta(note): kept.remove_meta(note)
	for note in fresh.get_meta_list():
		kept.set_meta(note, fresh.get_meta(note))

## What [method _make_card] sets on a new card, set again on a kept one.
func _redress_card(w: MiniCard, inst: CardInstance) -> void:
	w.face_down = inst.face_down
	w.refresh()
	w.set_highlight(MiniCard.Highlight.COMMITTED if game.combat.attackers.has(inst.id) or game.combat.blocks.has(inst.id) else MiniCard.Highlight.NONE)
# --- end campaign 2026-11-26 ---

func _refresh() -> void:
	if not _built or projection.observation.is_empty(): return
	for pid in 2:
		var row: Dictionary = projection.observation.players[pid]
		_life_buttons[pid].text = str(int(row.life))
		_life_buttons[pid].tooltip_text = seat_words(pid)
		# The seat's own label under the portrait, as recorded (mpn-6,
		# campaign 2026-12-17): it was built once from a fresh config and
		# read "Player 1" / "Player 2" whatever the record said.
		if _seat_name_labels.size() == 2 and _seat_name_labels[pid] != null:
			_seat_name_labels[pid].text = config.player_names[pid]
			_seat_name_labels[pid].tooltip_text = config.player_names[pid]
		_fit_life_panel(pid)
		# Poison is one of the player's counters (MPN 0.3; an older record's
		# `poison` is read as one): the duel's own mark.
		var poison := int(projection.counters[pid].get("poison", 0))
		_poison_labels[pid].visible = poison > 0
		_poison_labels[pid].text = str(poison)
		if _poison_marks.size() == 2 and _poison_marks[pid] != null:
			_poison_marks[pid].count = poison
		_lib_labels[pid].text = str(int(row.library))
		_dress_deck_stack(pid, int(row.library))
		if _deck_stacks.size() == 2 and _deck_stacks[pid] != null:
			_deck_stacks[pid].tooltip_text = "Library: %d cards. Click to inspect public cards only." % int(row.library)
		_grave_labels[pid].text = str(game.players[pid].graveyard.size())
		_exile_labels[pid].text = str(game.players[pid].exile.size())
		for color in _mana_labels[pid]: _mana_labels[pid][color].text = str(game.players[pid].mana_pool.total_of(color))
	if _phase_bar != null:
		_phase_bar.visible = projection.observation.step in ["untap", "upkeep", "draw", "main1", "combat_begin", "declare_attackers", "declare_blockers", "first_strike_damage", "combat_damage", "combat_end", "main2", "end", "cleanup"]
		_phase_bar.set_state(PhaseStops.half_for_seat(game.active_player, 0), _phase_icon_slot(game.current_step()))
	# THE 1997 COMBAT WINDOW, READ-ONLY (mpn-5): the duel's own, filled from
	# the recorded attackers and blocks before the territories are drawn,
	# as the duel does, so a fighter in the window is not drawn twice. Its
	# title names the attacker: nobody watching is "you". Its ▼ folds it to
	# the window icon, as in the duel, until the attack is over.
	_update_combat()
	if _combat_window != null and _combat_window.visible:
		_combat_window._title.text = CombatWindow.title_for(game.active_player, -1, config.player_names[game.active_player])
		_fit_combat_window()
		_fit_combat_window.call_deferred()
	for pid in 2: _rebuild_field(pid)
	if _hand_rows.size() == 2:
		for pid in 2:
			var window := _hand_rows[1 - pid] as StackHand
			window.title_word = PastGamesScreen.clip_text(config.player_names[pid], 14)
			_rebuild_hand(pid, window)
			# The count the record gives, whatever is listed under the bar.
			window._title.text = "%s (%d)" % [window.title_word, int(projection.observation.players[pid].hand)]
	_rebuild_stack()
	_update_arrows()
	_fit_hands.call_deferred()

## WHAT STANDS ON A PLAYER, under the name on the life total (MPN 0.3): the
## seat's name; then its counters as the record names them, in name order
## ("energy 3, experience 1, poison 2"); then what is attached to the player
## ("Attached: Curse of Thirst"). The duel has no furniture for a counter
## other than poison or for an Aura on a player — the 1997 game has neither —
## so the table says them here, in the record's own words, cut as the viewer
## cuts a name. A seat with neither reads as it always did: its name.
const SEAT_WORDS := 8

func seat_words(pid: int) -> String:
	var lines := PackedStringArray([config.player_names[pid]])
	var labels: Array = projection.counters[pid].keys()
	labels.sort()
	var said: Array[String] = []
	for label: String in labels.slice(0, SEAT_WORDS):
		said.append("%s %d" % [PastGamesScreen.clip_text(label, 24).replace("\n", " "), int(projection.counters[pid][label])])
	if not said.is_empty(): lines.append(PastGamesScreen.clip_list(said, labels.size()))
	var names: Array[String] = []
	for title: String in projection.on_player[pid].slice(0, SEAT_WORDS):
		names.append(PastGamesScreen.clip_name(title).replace("\n", " "))
	if not names.is_empty(): lines.append("Attached: " + PastGamesScreen.clip_list(names, projection.on_player[pid].size()))
	return "\n".join(lines)

## THE HAND WINDOWS: each seat's in its own half, at the top of its middle,
## clear of the Spell Chain on the left and of the land piles on the right;
## the lower seat's below an open Combat window.
func _fit_hands() -> void:
	_keep_lands_under_the_bar()
	if _hand_rows.size() != 2: return
	var area := get_global_transform().affine_inverse() * _board_area()
	for pid in 2:
		var at := Vector2(roundf(area.position.x + area.size.x * 0.42),
			area.position.y + (area.size.y * 0.5 if pid == 0 else 0.0) + 2.0)
		if pid == 0 and _combat_window != null and _combat_window.visible:
			at.y = maxf(at.y, _combat_window.position.y + _combat_window.size.y + 6.0)
		_hand_rows[1 - pid].position = at

func _make_card(inst: CardInstance, _chain_item: StackItem = null) -> MiniCard:
	# No game argument: MiniCard cannot infer untap permissions, targeting
	# legality or other unrecorded rules from this partial observation.
	var card := MiniCard.new(inst)
	card.face_down = inst.face_down
	_observed_cues(card)
	if _chain_item != null: card.set_meta("chain_ability_id", _chain_item.id)
	card.set_highlight(MiniCard.Highlight.COMMITTED if game.combat.attackers.has(inst.id) or game.combat.blocks.has(inst.id) else MiniCard.Highlight.NONE)
	card.pressed.connect(_on_card_clicked.bind(inst))
	card.mouse_entered.connect(_on_card_clicked.bind(inst))
	return card

func _flush_pile(container: Container, cards: Array) -> void:
	# Keep the standard card/pile geometry, but never arm drag-to-play.
	if cards.is_empty(): return
	if cards.size() == 1:
		container.add_child(_make_widget(cards[0]))
		return
	var pile := CardPile.new()
	pile.preview = _card_preview
	pile.framed = true
	pile.populate(cards, false, _on_card_clicked, _highlight_for)
	_limit_pile_cues(pile)
	container.add_child(pile)

func _observed_cues(card: MiniCard) -> void:
	# Sickness, untap restrictions and indestructibility are not recorded.
	# A damage total alone cannot establish whether a creature is dying.
	card.omitted_states.assign([MiniCard.State.WILL_UNTAP,
		MiniCard.State.DYING, MiniCard.State.SUMMONING_SICK])
	card.refresh()

func _limit_pile_cues(node: Node) -> void:
	if node is MiniCard: _observed_cues(node)
	for child in node.get_children(): _limit_pile_cues(child)

func _on_card_clicked(inst: CardInstance) -> void:
	if inst == null or inst.face_down: _card_preview.show_back()
	else: _card_preview.show_card(inst)

func _on_chain_ability_clicked(item: StackItem) -> void:
	_on_card_clicked(item.card)

func _on_graveyard_card(inst: CardInstance) -> void:
	_on_card_clicked(inst)

## A click on a seat's library: the cards the record shows of that hand and
## that library, to look at one by one.
func _open_public_cards(event: InputEvent, pid: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_show_public_hand(pid)

func _show_public_hand(pid: int) -> void:
	var dialog := OriginalDialog.create(config.player_names[pid] + " — public cards", Vector2(560, 360))
	dialog.set_as_top_level(true)
	var text := OriginalDialog.label("Unrevealed cards are not recorded. Library positions and hand order are not reconstructed.", 16)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialog.body().add_child(text)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dialog.body().add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	# The seat's command zone too (MPN 0.3: a commander, an emblem): the
	# duel has no place for one, so it is listed here with its zone's name.
	for listed: Array in [[game.players[pid].hand, "hand"], [game.players[pid].library, "library"], [projection.command[pid], "command zone"]]:
		for card: CardInstance in listed[0]:
			# A recorded name, cut as the viewer cuts it (MPN bug pass 2026-12-04).
			var button := OriginalDialog.button("%s (%s)" % [PastGamesScreen.clip_name(card.data.card_name), listed[1]], Vector2(420, 30))
			button.pressed.connect(func() -> void:
				_on_card_clicked(card)
				dialog.dismiss())
			list.add_child(button)
	dialog.add_button("Close").pressed.connect(dialog.dismiss)
	dialog.set_meta("mpn_inspection", true)
	add_child(dialog)

func _open_public_pile(event: InputEvent, pid: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_on_grave_pile_clicked(pid)

func _open_graveyard(pid: int) -> void:
	if _grave_view == null:
		_grave_view = GraveyardView.new()
		# This view positions shelves in global coordinates. Keep inspection
		# at native scale even when the table is fitted above the toolbar.
		_grave_view.set_as_top_level(true)
		_grave_view.card_picked.connect(_on_graveyard_card)
		_grave_view.dismissed.connect(_close_graveyard)
		add_child(_grave_view)
		_grave_view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		get_viewport().size_changed.connect(_refit_graveyard_soon)
	_grave_view.preview = _card_preview
	_grave_view.reset_paging()
	_grave_open_pile = pid
	_grave_view.show()
	_grave_view.opened()
	_card_preview.z_index = _grave_view.z_index + 1
	_repopulate_graveyard()

func _repopulate_graveyard() -> void:
	if _grave_view == null or not _grave_view.visible: return
	_grave_view.position = Vector2.ZERO
	_grave_view.size = get_viewport_rect().size
	_grave_view.board_area = _board_area()
	_grave_view.populate(game, -1) # neutral observer; no playable/legal callbacks

func dismiss_inspection() -> void:
	if _fullscreen_card != null: _fullscreen_card.dismiss()
	for child in get_children():
		if child.has_meta("mpn_inspection"): child.queue_free()
	_close_graveyard()

func inspection_open() -> bool:
	if graveyard_is_open() or _fullscreen_card.is_open(): return true
	for child in get_children():
		if child.has_meta("mpn_inspection") and not child.is_queued_for_deletion(): return true
	return false

# Read-only rendering never schedules or advances a live game. These are
# also defensive guards for inherited delayed layout/inspection callbacks.
func _drive_advance() -> void: pass
func _maybe_schedule_ai() -> void: pass
func _on_control(_event: InputEvent) -> void: pass
func _on_done() -> void: pass
func _on_pass() -> void: pass
func _on_cancel() -> void: pass
func _on_card_look(_event: InputEvent, _widget: MiniCard, _inst: CardInstance) -> void: pass
func _on_chain_band_input(_event: InputEvent, _band: Control) -> void: pass
func _is_human(_pid: int) -> bool: return false
func _pile_card_playable(_seat: int, _inst: CardInstance) -> bool: return false
func _highlight_for(_inst: CardInstance) -> int: return MiniCard.Highlight.NONE
