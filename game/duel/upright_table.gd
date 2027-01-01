class_name UprightTable
extends Control
## THE UPRIGHT DUEL — layout B, "the thumb table" (the owner's pick of
## 2026-12-18; the design record is `docs/duel-todo.md` §6.3c). `[QoL]`:
## the 1997 duel is a 640x480 landscape screen and has nothing to port.
##
## While the switch is on ([UprightMode]) and the window is clearly taller
## than wide, the duel screen's canvas is an upright one (576 x 1024 on a
## 16:9 phone, 480 x 1040 on a taller one) and THIS SEAT takes the
## screen's own pieces — no copies — and lays them out upright, from the
## top:
##
## * the opponent's strip: their life register, library, graveyard, exile
##   and face, and at its right end the six option buttons of the strip
##   under the large card, three to a row; their mana pool folded away,
##   shown laid flat over their territory while it holds mana;
## * their territory, their hand window's title bar at its top left;
## * your territory, straight under it — the seam stays free for the
##   Combat window;
## * your hand as the fan — past one row (seven cards at 125%, six at 150%)
##   ONE row that slides under a finger, the wheel and the tabs at its ends
##   ([member FanHand.upright], campaign 2026-12-18, hfan), moved by its
##   grip to a place of its own upright (round 3, 2026-12-19) — or the 1997
##   hand window with rows a finger can take;
## * the Situation Bar across the width: the phase being played at its
##   left end (a tap lays the whole Phase Bar, or the Combat Bar, flat over
##   it), the sentence, and a large Done — and Cancel, Skip — at its right
##   end, where the thumb rests;
## * your registers at the foot: life, the mana pool laid flat, library,
##   graveyard and exile (your own face and name folded away).
##
## The Showcase is folded: a card touched or pointed at raises it over the
## half of the screen the finger is not on, and touching the bare table
## puts it away again (a tap on it opens the full-screen reader, as ever).
## The Spell Chain's column runs down the left edge of the two territories.
##
## Every piece goes back exactly where it came from when the screen turns
## sideways ([method disengage]); with the switch off this seat is never
## made, and the duel is the game as it was.

## The height of each seat's registers (the opponent's strip, your foot).
const STRIP := 80.0
## The Situation Bar's height upright: two lines of its sentence.
const BAR_H := 62.0
## Done, Cancel and Skip upright — about 11 x 6.8 mm on a 6-inch phone.
const BAR_BUTTON := Vector2(84.0, 52.0)
## The phase being played, at the bar's left end.
const PHASE_NOW := Vector2(40.0, 46.0)
## The six option buttons, three to a row; narrower on a narrow canvas.
const OPTION_FACE := Vector2(48.0, 34.0)
const OPTION_FACE_NARROW := Vector2(44.0, 34.0)
const OPTION_GAP := 4.0
## One cell of a mana pool laid flat: the 1997 panel's row, cut.
const POOL_CELL := Vector2(78.0, 30.0)
## The flat Phase Bar's height (two rows of eight), the Combat Bar's (one).
const PHASE_STRIP_H := 104.0
const COMBAT_STRIP_H := 56.0
## The hand window's rows upright (a desk's are 17 apart).
const HAND_ROW_PITCH := 34.0
## Where the opponent's hand window's title bar stands upright.
const OPP_HAND_AT := Vector2(8.0, STRIP + 6.0)
## Over the fan's cards ([constant FanHand.FRONT_Z] and up): the bars laid
## flat over the Situation Bar, and the Showcase over the far half.
const STRIP_Z := 120
const SHOWCASE_Z := 125
## The settings keys of the places a player leaves windows at upright —
## kept apart from the sideways places (the brief: "upright places kept
## apart from landscape places").
const UPRIGHT_SUFFIX := "_upright"
## The mini-menus' rows upright: taller, for a finger.
const MENU_ROW_GAP := 18
## The question windows' foot buttons upright.
const DIALOG_BUTTON_H := 40.0
## The width a canvas needs for the Spell Chain's band to stand beside the
## opponent's hand window rather than over its own column.
const CHAIN_BESIDE_W := 560.0

var screen: DuelScreen = null
## Laid out upright now.
var active := false

## Where every piece came from: {node, parent, index, props}, in the order
## taken, put back in the reverse order.
var _homes: Array[Dictionary] = []
var _homed: Dictionary = {}
## What this seat made itself and frees when it lets go.
var _made: Array[Node] = []
## The two mana pools laid flat (index pid).
var _pools: Array[Control] = [null, null]
## The phase being played, at the bar's left end.
var _phase_now: TextureRect = null
## The whole Phase / Combat Bar laid flat over the Situation Bar (a tap).
var _strip_open := false
## The Showcase stands over the far half.
var _showcase_up := false
var _mode_seen := -1
var _laying := false
var _layout_queued := false
## The six strip buttons, in the strip's order.
var _options: Array[Control] = []
## Whatever else the strip under the large card holds (a test's Restart, a
## LAN table's connection badge).
var _extras: Array[Control] = []
## The rects the last layout gave, for the tests: name -> Rect2 (global).
var seats: Dictionary = {}
## The canvas the player's hand window was last seated on: a new one (the
## seat engaged, the device turned) puts a window dragged upright back at
## its saved upright place ([method _seat_hand_windows_upright]).
var _hands_seated_on := Vector2.ZERO

const PROPS: Array[StringName] = [&"anchor_left", &"anchor_top", &"anchor_right",
	&"anchor_bottom", &"offset_left", &"offset_top", &"offset_right", &"offset_bottom",
	&"custom_minimum_size", &"size_flags_horizontal", &"size_flags_vertical", &"scale",
	&"visible", &"z_index", &"pivot_offset", &"grow_horizontal", &"grow_vertical",
	&"rotation"]


func _init() -> void:
	name = "UprightTable"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process_input(false)


func _ready() -> void:
	resized.connect(_queue_layout)


# ================================================================ the seat --

## Take the screen's pieces and lay them out upright.
func engage() -> void:
	if active or screen == null:
		return
	active = true
	visible = true
	_hands_seated_on = Vector2.ZERO
	_mode_seen = -1
	_showcase_up = false
	_strip_open = false
	screen._swap_placements()
	var root := landscape_root()
	if root != null:
		_remember(root)
		root.visible = false
	var s := screen
	# The opponent's strip.
	_take(s._life_buttons[1])
	_take(_piles_row(1))
	_options.clear()
	for b in [s._arrange_button, s._expand_button, s._log_button, s._screen_options_button,
			s._no_auto_tap_button, s._effect_cards_button]:
		if b != null:
			_options.append(b)
			_take(b)
	_extras.clear()
	if s._qol_reserve != null:
		for child in s._qol_reserve.get_children():
			if child is Control and not _options.has(child):
				_extras.append(child)
		for child in _extras:
			_take(child)
	# The two territories.
	_take(_half(1))
	_take(_half(0))
	# Your hand: the fan above the bar; a floating window stays a window.
	var fan := s._hand_rows[1] as FanHand if s._hand_rows.size() > 1 else null
	if fan != null:
		_take(fan)
		if not fan.minimum_size_changed.is_connected(_queue_layout):
			fan.minimum_size_changed.connect(_queue_layout)
		# Upright a hand past one row is one sliding row, whatever `Big
		# hand:` says (the owner, 2026-12-18: "B one sliding row"); its grip
		# is a finger large and its place upright is its own (2026-12-19).
		fan.upright = true
	for row in s._hand_rows:
		var window := row as StackHand
		if window == null:
			continue
		_remember(window)
		window.set_row_pitch(HAND_ROW_PITCH if not window.pinned else window.row_pitch())
		if not (window is HotseatHand):
			_remember_key(window, window.settings_key)
			window.settings_key = _upright_key(window.settings_key)
	# The seats' faces at the end of their piles rows fold as room asks.
	for pid in 2:
		_remember(_portrait_of(pid))
	# Your registers, both mana pools laid flat.
	_take(s._life_buttons[0])
	_take(_piles_row(0))
	for pid in 2:
		_pools[pid] = _flat_pool(pid)
	# The bar, the phase being played on it, the bars laid flat over it.
	_seat_bar_pieces()
	# The Showcase, folded.
	if s._preview_dock != null:
		_take(s._preview_dock)
		s._preview_dock.visible = false
		s._preview_dock.z_index = SHOWCASE_Z
	# The Spell Chain and its band: their own seat (layout()).
	for node in [s._chain_box, s._chain_head]:
		if node != null:
			_remember(node)
	if s._combat_window != null:
		_remember_key(s._combat_window, s._combat_window.pos_key)
		s._combat_window.keep_place_under(_upright_key(CombatWindow.POS_SETTING))
	_dress_menus(true)
	if s._card_preview != null and not s._card_preview.face_changed.is_connected(_on_face_changed):
		s._card_preview.face_changed.connect(_on_face_changed)
	set_process_input(true)
	if not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)
	layout()
	_after_turn()


## Put every piece back where it came from.
func disengage() -> void:
	if not active:
		return
	active = false
	set_process_input(false)
	if is_inside_tree() and get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)
	var s := screen
	if s._card_preview != null and s._card_preview.face_changed.is_connected(_on_face_changed):
		s._card_preview.face_changed.disconnect(_on_face_changed)
	var fan := s._hand_rows[1] as FanHand if s._hand_rows.size() > 1 else null
	if fan != null and fan.minimum_size_changed.is_connected(_queue_layout):
		fan.minimum_size_changed.disconnect(_queue_layout)
	for flat in [s._phase_bar, s._combat_bar]:
		if flat != null:
			flat.flat = false
	if s._phase_bar != null and s._phase_bar.slot_pressed.is_connected(_close_strip_phase):
		s._phase_bar.slot_pressed.disconnect(_close_strip_phase)
	if s._combat_bar != null and s._combat_bar.slot_pressed.is_connected(_close_strip_combat):
		s._combat_bar.slot_pressed.disconnect(_close_strip_combat)
	if s._situation_bar != null and s._situation_bar.minimum_size_changed.is_connected(_queue_layout):
		s._situation_bar.minimum_size_changed.disconnect(_queue_layout)
	_dress_menus(false)
	# What this seat made goes first (the icon on the bar's row, the strip's
	# stone), so every piece finds its old index among its old neighbours.
	for node in _made:
		if is_instance_valid(node) and node.get_parent() != null:
			node.get_parent().remove_child(node)
	for i in range(_homes.size() - 1, -1, -1):
		_restore(_homes[i])
	_homes.clear()
	_homed.clear()
	for node in _made:
		if is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.queue_free()
	_made.clear()
	# Sideways the fan slides only where `Big hand:` says so, and stands at
	# its sideways place; after the pieces are home, so its height is the
	# one it lays out now.
	if fan != null:
		fan.upright = false
	_pools = [null, null]
	_phase_now = null
	_options.clear()
	_extras.clear()
	seats.clear()
	_showcase_up = false
	_strip_open = false
	visible = false
	s._swap_placements()
	_after_turn()


## What a turn of the screen leaves to the screen: the bar's scale and
## sentence, the land row's inset, the hand windows' homes, the windows'
## places and the table itself.
func _after_turn() -> void:
	var s := screen
	s._apply_ui_scale()
	s._seat_situation_bar()
	s._seat_hand_windows()
	if s.duel_log_is_open():
		s._close_duel_log()
		s._open_duel_log()
	if s.game != null:
		s._refresh()


# -------------------------------------------------- taking and giving back --

## The sideways arrangement: the screen's sidebar, Phase Bar column and
## board in one row ([method DuelScreen._build_ui]); put away while upright.
func landscape_root() -> Control:
	for child in screen.get_children():
		if child is HBoxContainer:
			return child as Control
	return null


func _remember(node: Control) -> void:
	if node == null or _homed.has(node):
		return
	var props := {}
	for key in PROPS:
		props[key] = node.get(key)
	var home := {"node": node, "parent": node.get_parent(),
		"index": node.get_index() if node.get_parent() != null else -1, "props": props}
	_homes.append(home)
	_homed[node] = home


## A settings key a window keeps its place under, given back as it was.
func _remember_key(node: Control, key: String) -> void:
	_remember(node)
	_homed[node]["key"] = key


static func _upright_key(key: String) -> String:
	return key if key.ends_with(UPRIGHT_SUFFIX) else key + UPRIGHT_SUFFIX


## Move [param node] into this seat (remembering its home).
func _take(node: Control) -> void:
	if node == null:
		return
	_remember(node)
	if node.get_parent() != self:
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		add_child(node)
	node.set_anchors_preset(Control.PRESET_TOP_LEFT)
	node.scale = Vector2.ONE
	node.rotation = 0.0


func _restore(home: Dictionary) -> void:
	var node: Control = home["node"]
	if not is_instance_valid(node):
		return
	var parent: Node = home["parent"]
	if parent != null and is_instance_valid(parent):
		if node.get_parent() != parent:
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			parent.add_child(node)
		var index := clampi(int(home["index"]), 0, parent.get_child_count() - 1)
		if node.get_index() != index:
			parent.move_child(node, index)
	var props: Dictionary = home["props"]
	for key in [&"anchor_left", &"anchor_top", &"anchor_right", &"anchor_bottom"]:
		node.set(key, props[key])
	for key in props:
		if not String(key).begins_with("anchor_"):
			node.set(key, props[key])
	if home.has("key"):
		if node is CombatWindow:
			(node as CombatWindow).keep_place_under(String(home["key"]))
		elif node is StackHand:
			(node as StackHand).settings_key = String(home["key"])
	if node is StackHand:
		(node as StackHand).set_row_pitch(CardPile.OVERLAP)
		(node as StackHand).foot_limit = INF


## Put [param node] at [param at] (its own size where [param at] has none).
func _put(node: Control, at: Rect2) -> void:
	if node == null:
		return
	node.position = at.position
	if at.size != Vector2.ZERO:
		node.size = at.size
	seats[String(node.name)] = Rect2(global_position + at.position,
		at.size if at.size != Vector2.ZERO else node.size)


# ----------------------------------------------------------- the pieces --

func _half(pid: int) -> Control:
	var rows: Control = screen._half_rows[pid]
	return rows.get_parent() as Control if rows != null else null


func _piles_row(pid: int) -> Control:
	var stack: Control = screen._deck_stacks[pid] if screen._deck_stacks.size() > pid else null
	return stack.get_parent() as Control if stack != null else null


## The seat's face and name at the end of its piles row.
func _portrait_of(pid: int) -> Control:
	var row := _piles_row(pid)
	if row == null or row.get_child_count() == 0:
		return null
	return row.get_child(row.get_child_count() - 1) as Control


## THE MANA POOL LAID FLAT: the six rows of the 1997 panel cut apart and
## set three to a line, the screen's own live counts moved onto them. Each
## cell is a [ManaPoolCue] with the panel's own cue card, and a click on it
## is the click on the panel's row ([method DuelScreen._on_mana_input]):
## the `@MENU_MANAPOOL` menu, and a spend while a cast paid by hand waits.
func _flat_pool(pid: int) -> Control:
	var box := Control.new()
	box.name = "ManaFlat%d" % pid
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex := GameSkin.texture("mana_pool_panel")
	var labels: Dictionary = screen._mana_labels[pid] if screen._mana_labels.size() > pid else {}
	for row in DuelScreen.POOL_ROWS.size():
		var color: int = DuelScreen.POOL_ROWS[row]
		var cell := ManaPoolCue.new()
		cell.name = "Pool%d" % row
		cell.mouse_filter = Control.MOUSE_FILTER_STOP
		cell.position = Vector2((row % 3) * POOL_CELL.x, (row / 3) * (POOL_CELL.y + 1.0))
		cell.size = POOL_CELL
		var at := Vector2(4.0, DuelScreen.POOL_ROW_TOP + row * DuelScreen.POOL_ROW_STEP + 1.0)
		var seat := pid
		cell.cue = func(_where: Vector2) -> String: return screen._pool_cue_at(at, seat)
		cell.gui_input.connect(_on_pool_cell_input.bind(pid, at))
		if tex != null:
			var picture := TextureRect.new()
			var cut := AtlasTexture.new()
			cut.atlas = tex
			cut.region = Rect2(0, 3.0 + row * 31.0, POOL_CELL.x, POOL_CELL.y)
			picture.texture = cut
			picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			picture.stretch_mode = TextureRect.STRETCH_SCALE
			picture.set_anchors_preset(Control.PRESET_FULL_RECT)
			picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(picture)
		else:
			var ground := Panel.new()
			ground.add_theme_stylebox_override("panel", UiChrome.stone_panel(0.0))
			ground.set_anchors_preset(Control.PRESET_FULL_RECT)
			ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(ground)
			var letter := Label.new()
			letter.text = ["B", "U", "G", "R", "W", "C"][row] + ":"
			letter.add_theme_font_size_override("font_size", 12)
			letter.position = Vector2(8, 6)
			letter.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(letter)
		var count: Label = labels.get(color)
		if count != null:
			_remember(count)
			count.get_parent().remove_child(count)
			cell.add_child(count)
			count.position = Vector2(44, 1)
		cell.add_child(screen._pool_frame(pid, color, Rect2(Vector2.ZERO, POOL_CELL)))
		box.add_child(cell)
	box.size = Vector2(3 * POOL_CELL.x, 2 * POOL_CELL.y + 1.0)
	box.custom_minimum_size = box.size
	add_child(box)
	_made.append(box)
	return box


func _on_pool_cell_input(event: InputEvent, pid: int, at: Vector2) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := (event as InputEventMouseButton).duplicate() as InputEventMouseButton
	mb.position = at
	screen._on_mana_input(mb, pid)


## The bar's pieces: its sentence first and its buttons at the right end
## ("At the rightmost end of this bar is a Done button, a Cancel button, or
## both" — `Duel.hlp`), large; the phase being played at its left end; the
## Phase Bar and the Combat Bar laid flat over it, shown on a tap.
func _seat_bar_pieces() -> void:
	var s := screen
	var bar := s._situation_bar
	if bar == null:
		return
	_remember(bar)
	var row := s._prompt_label.get_parent() as BoxContainer
	_remember(s._prompt_label)
	row.move_child(s._prompt_label, 0)
	s._prompt_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for b in [s._pass_button, s._cancel_button, s._skip_button]:
		if b != null:
			_remember(b)
			(b as Control).custom_minimum_size = BAR_BUTTON
	_phase_now = TextureRect.new()
	_phase_now.name = "PhaseNow"
	_phase_now.custom_minimum_size = PHASE_NOW
	_phase_now.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_phase_now.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_phase_now.mouse_filter = Control.MOUSE_FILTER_STOP
	_phase_now.set_meta("pad_target", true)
	_phase_now.gui_input.connect(_on_phase_now_input)
	_phase_now.visible = s._bar_holder != null
	row.add_child(_phase_now)
	row.move_child(_phase_now, 0)
	_made.append(_phase_now)
	if s._window_icon != null:
		_remember(s._window_icon)
		s._window_icon.get_parent().remove_child(s._window_icon)
		row.add_child(s._window_icon)
		row.move_child(s._window_icon, 1)
		s._window_icon.custom_minimum_size = Vector2(28.0, PHASE_NOW.y)
	if s._bar_holder != null:
		_take(s._bar_holder)
		s._bar_holder.visible = false
		s._bar_holder.z_index = STRIP_Z
		# Laid flat over the table, the strip stands on the bar's own stone.
		var ground := Panel.new()
		ground.name = "StripGround"
		ground.add_theme_stylebox_override("panel", OriginalDialog.bar_style(2.0))
		ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ground.mouse_filter = Control.MOUSE_FILTER_STOP
		s._bar_holder.add_child(ground)
		s._bar_holder.move_child(ground, 0)
		_made.append(ground)
		for flat in [s._phase_bar, s._combat_bar]:
			if flat != null:
				_remember(flat)
				flat.flat = true
		# A phase run to puts the strip away again.
		if s._phase_bar != null:
			s._phase_bar.slot_pressed.connect(_close_strip_phase)
		if s._combat_bar != null:
			s._combat_bar.slot_pressed.connect(_close_strip_combat)


## The mini-menus upright: taller rows, for a finger.
func _dress_menus(on: bool) -> void:
	for child in screen.get_children():
		if child is PopupMenu:
			var menu := child as PopupMenu
			if on:
				menu.add_theme_constant_override("v_separation", MENU_ROW_GAP)
				menu.add_theme_constant_override("item_start_padding", 12)
				menu.add_theme_constant_override("item_end_padding", 12)
			else:
				menu.remove_theme_constant_override("v_separation")
				menu.remove_theme_constant_override("item_start_padding")
				menu.remove_theme_constant_override("item_end_padding")


# --------------------------------------------------------------- layout --

func _queue_layout() -> void:
	if not active or _layout_queued or not is_inside_tree():
		return
	_layout_queued = true
	(func() -> void:
		_layout_queued = false
		layout()).call_deferred()


## The canvas this seat lays out on.
func canvas() -> Vector2:
	return size if size.x > 0.0 else get_viewport_rect().size


## Lay the pieces out on the canvas, top to bottom (the class doc).
func layout() -> void:
	if not active or _laying or screen == null:
		return
	_laying = true
	seats.clear()
	var s := screen
	var c := canvas()
	var w := c.x
	var h := c.y
	var fan := s._hand_rows[1] as FanHand if s._hand_rows.size() > 1 else null
	var fan_h := fan.custom_minimum_size.y if fan != null else 0.0
	var bar_top := h - STRIP - BAR_H
	var room := bar_top - STRIP - fan_h
	var opp_h := floorf(room * 0.485)
	var my_h := room - opp_h
	var seam := STRIP + opp_h
	# The opponent's strip.
	_put(s._life_buttons[1], Rect2(2, 2, 96, 76))
	var face := OPTION_FACE if w >= CHAIN_BESIDE_W else OPTION_FACE_NARROW
	var grid_w := 3.0 * face.x + 2.0 * OPTION_GAP
	var grid_x := w - grid_w - 4.0
	for i in _options.size():
		var b := _options[i]
		b.custom_minimum_size = face
		_put(b, Rect2(Vector2(grid_x + (i % 3) * (face.x + OPTION_GAP),
			4.0 + (i / 3) * (face.y + OPTION_GAP)), face))
	var piles := _piles_row(1)
	var portrait := _portrait_of(1)
	var extras_w := 0.0
	for e in _extras:
		if e.visible:
			extras_w += e.get_combined_minimum_size().x + 4.0
	if portrait != null:
		portrait.visible = true
		var piles_end := 102.0 + piles.get_combined_minimum_size().x
		if extras_w > 0.0 and piles_end + extras_w > grid_x - 4.0:
			portrait.visible = false   # folded for the strip's extras
	if piles != null:
		piles.size = piles.get_combined_minimum_size()
		_put(piles, Rect2(Vector2(102, 9), Vector2.ZERO))
	var ex := (102.0 + (piles.get_combined_minimum_size().x if piles != null else 0.0)) + 6.0
	for e in _extras:
		var want := e.get_combined_minimum_size()
		var fit := minf(want.x, maxf(grid_x - 4.0 - ex, 40.0))
		_put(e, Rect2(Vector2(ex, 8.0), Vector2(fit, maxf(want.y, 30.0))))
		ex += fit + 4.0
	# The territories, the hand, the bar.
	_put(_half(1), Rect2(0, STRIP, w, opp_h))
	_put(_half(0), Rect2(0, seam, w, my_h))
	if fan != null:
		_put(fan, Rect2(10, seam + my_h, w - 20, fan_h))
	_seat_hand_windows_upright(w, seam, bar_top)
	_seat_bar(w, bar_top)
	# Your registers at the foot.
	_put(s._life_buttons[0], Rect2(2, h - 78, 96, 76))
	if _pools[0] != null:
		_put(_pools[0], Rect2(Vector2(102, h - 70), Vector2.ZERO))
	var mine := _piles_row(0)
	var my_face := _portrait_of(0)
	if my_face != null:
		my_face.visible = false
	if mine != null:
		mine.size = mine.get_combined_minimum_size()
		_put(mine, Rect2(Vector2(w - mine.size.x - 2.0, h - 70), Vector2.ZERO))
	if _pools[1] != null:
		_put(_pools[1], Rect2(Vector2(w - _pools[1].size.x - 6.0, STRIP + 4.0), Vector2.ZERO))
		_pools[1].z_index = DuelScreen.FREE_LAYER_Z + 2
	_seat_chain(w, opp_h + my_h)
	_seat_strip(w, bar_top)
	if _showcase_up:
		_raise_showcase(_showcase_far_top)
	seats["canvas"] = Rect2(global_position, c)
	seats["seam"] = Rect2(Vector2(0, seam) + global_position, Vector2(w, 0))
	_laying = false


## The Situation Bar across the width at [param top].
func _seat_bar(w: float, top: float) -> void:
	var bar := screen._situation_bar
	if bar == null:
		return
	bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
	bar.scale = Vector2.ONE
	bar.pivot_offset = Vector2.ZERO
	screen._fit_prompt()
	bar.custom_minimum_size = Vector2(w, BAR_H)
	if not bar.minimum_size_changed.is_connected(_queue_layout):
		bar.minimum_size_changed.connect(_queue_layout)
	var want := bar.get_combined_minimum_size()
	var h := maxf(BAR_H, want.y)
	# A sentence of three lines grows the bar upward, over the fan's foot,
	# rather than pushing the table about.
	_put(bar, Rect2(Vector2(0, top + BAR_H - h), Vector2(w, h)))


## The hand windows upright: the opponent's title bar at their territory's
## top left; your own (the 1997 window) at its home under the seam at the
## right edge ([method DuelScreen.hand_home]) — or, dragged upright before,
## at the place it was dragged to (hupright-5: read back as the seat
## engages and when the device turns, never on a plain relayout, which
## leaves a window where it stands); a hotseat's two seat windows at the
## right edge, each ending at its own seat's foot. Your window lists no
## lower than the bar's top, a seat's window no lower than its seat's
## foot ([member StackHand.foot_limit], hupright-6): a long hand scrolls.
func _seat_hand_windows_upright(w: float, seam: float, bar_top: float) -> void:
	var s := screen
	var turned := _hands_seated_on != canvas()
	_hands_seated_on = canvas()
	for row in s._hand_rows:
		var window := row as StackHand
		if window == null:
			continue
		if window is HotseatHand:
			var seat := window as HotseatHand
			var width := seat._full_width()
			var tall := StackHand.TITLE_HEIGHT + StackHand.FOOT + seat._pile.pile_height(7)
			var foot := seam if seat.seat == 1 else bar_top
			seat._positioned = true
			seat.position = Vector2(maxf(w - width - 8.0, 0.0), maxf(foot - tall - 8.0,
				STRIP if seat.seat == 1 else seam))
			_limit_foot(seat, foot)
			seats[String(window.name)] = Rect2(window.global_position, window.size)
		elif window == s._hand_rows[0]:
			var at: Variant = Settings.get_value(window.settings_key, OPP_HAND_AT)
			window.position = at if at is Vector2 else OPP_HAND_AT
			window._clamp_on_screen()
		else:
			if turned:
				var at: Variant = Settings.get_value(window.settings_key, null)
				window.position = at if at is Vector2 else s.hand_home()
				window._clamp_on_screen()
			elif not Settings.has_value(window.settings_key):
				window.position = s.hand_home()
			_limit_foot(window, bar_top)


## [param window] lists no lower than [param foot] (this seat's units),
## and lists again if that changes what fits.
func _limit_foot(window: StackHand, foot: float) -> void:
	var limit := global_position.y + foot
	if is_equal_approx(window.foot_limit, limit):
		return
	window.foot_limit = limit
	window._refit()


## The Spell Chain's column down the left edge of the two territories
## ([param tall] units), its band beside the opponent's hand window's title
## bar where the canvas has the room, over the column where it has not.
func _seat_chain(w: float, tall: float) -> void:
	var s := screen
	var head := s._chain_head
	var chain := s._chain_box
	if chain == null:
		return
	var top := STRIP + 46.0
	var head_h := DuelScreen.CHAIN_HEAD_H
	if head != null:
		head_h = maxf(head_h, head.get_combined_minimum_size().y)
	var head_at := Vector2(8.0 + StackHand.WIDTH + 4.0, STRIP + 9.0)
	if w < CHAIN_BESIDE_W:
		head_at = Vector2(8.0, STRIP + 44.0)
		top = head_at.y + head_h + 3.0
	chain.set_anchors_preset(Control.PRESET_TOP_LEFT)
	chain.position = Vector2(8.0, top)
	chain.size = Vector2(MiniCard.SIZE.x, maxf(STRIP + tall - 6.0 - top, MiniCard.SIZE.y))
	seats["chain"] = Rect2(chain.global_position, chain.size)
	if head != null:
		head.set_anchors_preset(Control.PRESET_TOP_LEFT)
		head.grow_vertical = Control.GROW_DIRECTION_END
		head.position = head_at
		head.size = Vector2(MiniCard.SIZE.x, head_h)
		seats["chain_head"] = Rect2(head.global_position, head.size)


## The Phase Bar (or the Combat Bar during an attack) laid flat over the
## Situation Bar, while a tap on the phase being played has opened it.
func _seat_strip(w: float, bar_top: float) -> void:
	var holder := screen._bar_holder
	if holder == null:
		return
	var combat := screen._combat_bar != null and screen._combat_bar.visible
	var h := COMBAT_STRIP_H if combat else PHASE_STRIP_H
	holder.custom_minimum_size = Vector2.ZERO
	_put(holder, Rect2(Vector2(0, bar_top - h - 2.0), Vector2(w, h)))
	holder.visible = _strip_open
	for bar in [screen._phase_bar, screen._combat_bar]:
		if bar != null:
			(bar as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# ------------------------------------------------ the phase being played --

func _on_phase_now_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		set_strip_open(not _strip_open)


## Lay the whole bar flat over the Situation Bar, or put it away.
func set_strip_open(on: bool) -> void:
	_strip_open = on
	if screen._bar_holder != null:
		screen._bar_holder.visible = on and active


func strip_open() -> bool:
	return _strip_open


func _close_strip_phase(_half: int, _slot: int) -> void:
	set_strip_open(false)


func _close_strip_combat(_slot: int) -> void:
	set_strip_open(false)


## The lit icon at the bar's left end: the Combat Bar's sub-phase during an
## attack, the Phase Bar's phase otherwise.
func _dress_phase_now() -> void:
	if _phase_now == null:
		return
	var s := screen
	var cut: AtlasTexture = null
	if s._combat_bar != null and s._combat_bar.visible:
		var sheet := GameSkin.texture("combat_bar")
		if sheet != null:
			cut = AtlasTexture.new()
			cut.atlas = sheet
			cut.region = CombatBar.active_region(s._combat_bar._is_player_seat, s._combat_bar.slot())
			_phase_now.tooltip_text = CombatBar.TOOLTIPS[s._combat_bar.slot()]
	elif s._phase_bar != null:
		var sheet := GameSkin.texture("phase_bar")
		if sheet != null:
			var state: Array = s._phase_bar.state()
			cut = AtlasTexture.new()
			cut.atlas = sheet
			cut.region = PhaseBar.active_region(int(state[0]), int(state[1]))
			_phase_now.tooltip_text = PhaseBar.cue_card(int(state[0]), int(state[1]),
				s._phase_bar.opponent_name)
	_phase_now.texture = cut
	_phase_now.visible = cut != null


# --------------------------------------------------------- the Showcase --

## The far half: the top of the screen (over the opponent's strip and
## territory) when [param top], else the bottom (over your territory, hand
## and bar). The card is drawn as large as that half lets it, never larger
## than its own size (Dynamic: [constant CardView.MOST] of it).
func _raise_showcase(top: bool) -> void:
	var dock := screen._preview_dock
	if dock == null:
		return
	var c := canvas()
	var seam := c.y * 0.5
	if seats.has("seam"):
		seam = (seats["seam"] as Rect2).position.y - global_position.y
	var region := Rect2(0, 2, c.x, seam - 4.0) if top else Rect2(0, seam + 2.0, c.x, c.y - seam - 4.0)
	var k := minf(CardView.most(1.0),
		minf(region.size.y / CardPreview.SIZE.y, (c.x - 8.0) / CardPreview.SIZE.x))
	dock.scale = Vector2(k, k)
	dock.position = Vector2(roundf((c.x - CardPreview.SIZE.x * k) * 0.5),
		roundf(region.position.y + (region.size.y - CardPreview.SIZE.y * k) * 0.5))
	dock.size = CardPreview.SIZE
	dock.visible = true
	_showcase_up = true
	_showcase_far_top = top
	seats["showcase"] = Rect2(dock.global_position, CardPreview.SIZE * k)


var _showcase_far_top := true


func fold_showcase() -> void:
	_showcase_up = false
	if screen._preview_dock != null:
		screen._preview_dock.visible = false
	seats.erase("showcase")


func showcase_up() -> bool:
	return _showcase_up


## The Showcase changed its card. A card the pointer (or a finger) is on
## raises it over the far half; a card shown for another reason — one just
## drawn, the chain's top — leaves a folded Showcase folded.
func _on_face_changed() -> void:
	if active and not _look_queued:
		# Once the pointer's move has reached the table: the card it is on
		# is the hovered control by then. What the duel asked for is read
		# now: a tap that names a target has ended the asking by then.
		_look_queued = true
		_look_asking = screen.mode != DuelScreen.Mode.NORMAL
		_raise_for_look.call_deferred()


var _look_queued := false
## The left button (a finger) is down on the table.
var _finger_down := false
## The look was begun while the duel asked for a target or a declaration.
var _look_asking := false


func _raise_for_look() -> void:
	_look_queued = false
	if not active or not is_inside_tree():
		return
	if (_look_asking or screen.mode != DuelScreen.Mode.NORMAL) and not _finger_down:
		# Asking for a target or a declaration: a look lasts only while the
		# finger rests on the card; the tap itself is the choice.
		return
	var hovered := get_viewport().gui_get_hovered_control()
	var card := _card_under(hovered)
	if card == null:
		return
	var at := card.get_global_rect().get_center()
	var seam := (seats["seam"] as Rect2).position.y if seats.has("seam") else canvas().y * 0.5
	_raise_showcase(at.y >= seam)


## The small card [param control] is, or lies on.
static func _card_under(control: Control) -> Control:
	var node: Node = control
	while node != null and node is Control:
		if node is MiniCard:
			return node as Control
		node = node.get_parent()
	return null


func _input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseMotion and _showcase_up \
			and event.device != InputEvent.DEVICE_ID_EMULATION \
			and (event as InputEventMouseMotion).button_mask == 0:
		# A mouse (not a finger) moving onto the raised Showcase: it gives
		# way, so the cards under it can be pointed at.
		if seats.has("showcase") \
				and (seats["showcase"] as Rect2).has_point((event as InputEventMouseMotion).global_position):
			fold_showcase()
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_finger_down = (event as InputEventMouseButton).pressed
	if not (event is InputEventMouseButton) or not (event as InputEventMouseButton).pressed:
		if event is InputEventMouseButton and not (event as InputEventMouseButton).pressed \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT \
				and _showcase_up and screen.mode != DuelScreen.Mode.NORMAL:
			# Asking for a target or a declaration: a look lasts while the
			# finger rests, and the release is the choice.
			fold_showcase.call_deferred()
		return
	var mb := event as InputEventMouseButton
	var at := mb.global_position
	if _strip_open and screen._bar_holder != null \
			and not screen._bar_holder.get_global_rect().has_point(at) \
			and (_phase_now == null or not _phase_now.get_global_rect().has_point(at)):
		set_strip_open(false)
	if _showcase_up and seats.has("showcase") and (seats["showcase"] as Rect2).has_point(at):
		fold_showcase.call_deferred()   # the reader opens over it (FullscreenCard)
		return
	_settle_press.call_deferred(at)


## After a press has reached the table: a press on no card puts the
## Showcase away (a press on a card raised it, [method _on_face_changed]).
func _settle_press(at: Vector2) -> void:
	if not active or not _showcase_up:
		return
	if _card_under(get_viewport().gui_get_hovered_control()) != null:
		return
	if seats.has("showcase") and (seats["showcase"] as Rect2).has_point(at):
		return
	fold_showcase()


# ------------------------------------------------------- each refresh --

## Run at the end of every redraw of the table.
func refreshed() -> void:
	if not active:
		return
	_dress_phase_now()
	var s := screen
	if s.mode != _mode_seen:
		if _mode_seen != -1 and _showcase_up:
			fold_showcase()
		_mode_seen = s.mode
	if _pools[1] != null and s.game != null:
		var pool: ManaPool = s.game.players[1].mana_pool
		var holds := false
		for color in DuelScreen.POOL_ROWS:
			if pool.total_of(color) > 0:
				holds = true
				break
		_pools[1].visible = holds
	if s._bar_holder != null:
		var combat := s._combat_bar != null and s._combat_bar.visible
		var want := COMBAT_STRIP_H if combat else PHASE_STRIP_H
		if not is_equal_approx(s._bar_holder.size.y, want):
			_queue_layout()


## A dialog's scale upright: the duel's UI scale, but never wider than the
## canvas less the dialogs' own margin ([constant OriginalDialog.SCREEN_MARGIN]);
## its foot buttons are made a finger tall.
func dialog_scale(dialog: Control, wanted: float) -> float:
	var room := canvas().x - 2.0 * OriginalDialog.SCREEN_MARGIN
	var k := wanted
	if dialog.size.x > 0.0 and dialog.size.x * k > room:
		k = room / dialog.size.x
	if dialog is OriginalDialog:
		for b in (dialog as OriginalDialog).foot_buttons():
			var face := b as Control
			face.custom_minimum_size.y = maxf(face.custom_minimum_size.y, DIALOG_BUTTON_H)
	return k


## A FILE WINDOW OVER THE UPRIGHT TABLE (the bug campaign of 2026-12-18,
## hupright-9): End of Duel's `Export MPN` — and the lobby's, over a LAN
## seat's table — opened the desk's 700-wide file window on the 480- or
## 576-unit canvas, its Save button off the right edge. While this seat is
## laid out, a file window that opens anywhere is fitted to the canvas less
## a margin and centred on it, its side lists (favorites, recent folders)
## folded away so it can be that narrow. Sideways nothing is touched.
const FILE_WINDOW := Vector2i(700, 480)
const FILE_WINDOW_MARGIN := 8


func _on_node_added(node: Node) -> void:
	if active and node is FileDialog:
		_fit_file_window.call_deferred(node)


## After the window has popped up at its own size (the frame's end).
func _fit_file_window(window: FileDialog) -> void:
	if not active or not is_instance_valid(window) or not window.is_inside_tree() \
			or window.use_native_dialog or not window.is_embedded():
		return
	var view := Vector2i(get_viewport().get_visible_rect().size)
	window.favorites_enabled = false
	window.recent_list_enabled = false
	window.size = Vector2i(mini(FILE_WINDOW.x, view.x - 2 * FILE_WINDOW_MARGIN),
		mini(FILE_WINDOW.y, view.y - 2 * FILE_WINDOW_MARGIN))
	window.position = (view - window.size) / 2


## The canvas rows a window may use upright without covering the bar:
## from the top of the screen to the bar's top edge.
func room_above_bar() -> float:
	var bar := screen._situation_bar
	if bar == null:
		return canvas().y
	return bar.global_position.y - global_position.y
