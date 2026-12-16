class_name BlockNeedMarks
extends Control
## THE COUNT PLATES over attackers that "can't be blocked except by N or
## more creatures" (CR 509.1b; Goblin War Drums and kin,
## [member CardInstance.cur_min_blockers]) while a seat at this screen
## chooses blockers: `needs 2` before a blocker is on it, `1 of 2` while
## the block is short, nothing once it has enough (campaign 2026-12-15,
## pblock B1; the owner's pick over a frame alone).
##
## [QoL], and ours: the 1997 pool has no such card, so the original has no
## mark for it, and the reference remake says nothing before Done. The
## plate's rim is the manual's color for "you must" (p.128, the frame
## [constant MiniCard.Highlight.MANDATORY] wears, and the short attacker
## with it). Plain text, no shadow behind the letters.
##
## Owns no game state: [method DuelScreen._update_block_need_marks] hands
## it [method CombatDeclaration.block_needs]'s rows once per refresh, and
## it finds each attacker's widget at draw time, as [TargetArrows] does —
## the containers settle after the refresh returns. A networked seat's
## rows come from the count the referee sends, so its plates are the same.

const RIM := Color(0.95, 0.55, 0.10)
const GROUND := Color(0.10, 0.08, 0.07, 0.92)
const INK := Color8(240, 232, 214)
const FONT_SIZE := 14
const PAD := Vector2(7.0, 3.0)

## The subtree scanned for MiniCard widgets — the duel screen.
var board_root: Node = null
## `[attacker id, blockers on it, blockers it needs]` rows.
var _rows: Array = []
## attacker id -> its widget, found once when the rows are shown: the
## board is rebuilt on every refresh and the rows come after it.
var _widgets: Dictionary = {}


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func show_needs(rows: Array) -> void:
	_rows = rows
	_widgets = {}
	if board_root != null and is_instance_valid(board_root):
		# ONE WALK FOR EVERY SHORT ATTACKER (the smoothness campaign of
		# 2026-12-16, sduel-6): a walk of the screen each made a redraw
		# under Goblin War Drums 25% longer at eight attackers.
		var wanted := {}
		for row: Array in _rows:
			if words(int(row[1]), int(row[2])) != "":
				wanted[int(row[0])] = null
		if not wanted.is_empty():
			_widgets = _widgets_of(board_root, wanted)
	set_process(not _widgets.is_empty())
	queue_redraw()


## How many walks of the screen [method show_needs] has made — a plain
## counter for the tests.
var walks := 0


## Each id of [param wanted] -> its widget under [param root], null where
## there is none: what [method _widget_of] finds for each, in one walk.
func _widgets_of(root: Node, wanted: Dictionary) -> Dictionary:
	walks += 1
	var found := {}
	for id in wanted:
		found[id] = null
	_collect_widgets(root, found, [wanted.size()])
	return found


## [method _widget_of]'s walk, for every id of [param found] at once: the
## first widget of each in the screen's order, never a hidden one or one
## on its way out. [param left] counts the ids still to find.
func _collect_widgets(node: Node, found: Dictionary, left: Array) -> void:
	if node.is_queued_for_deletion():
		return
	if node is CanvasItem and not (node as CanvasItem).visible:
		return
	if node is MiniCard and (node as MiniCard).instance != null:
		var id := (node as MiniCard).instance.id
		if found.has(id) and found[id] == null:
			found[id] = node
			left[0] = int(left[0]) - 1
	for child in node.get_children():
		if int(left[0]) <= 0:
			return
		_collect_widgets(child, found, left)


## The rows last shown (tests read them).
func rows() -> Array:
	return _rows


func _process(_delta: float) -> void:
	queue_redraw()


## The words one row shows, or "" when the attacker has the blockers it
## needs.
static func words(on: int, need: int) -> String:
	if on >= need:
		return ""
	if on <= 0:
		return "needs %d" % need
	return "%d of %d" % [on, need]


func _draw() -> void:
	if _widgets.is_empty():
		return
	var font: Font = GameSkin.font("font_body")
	if font == null:
		font = get_theme_default_font()
	for row: Array in _rows:
		var text := words(int(row[1]), int(row[2]))
		# A widget the next rebuild has doomed is still a child this frame.
		var widget: Variant = _widgets.get(int(row[0]))
		if text == "" or widget == null or not is_instance_valid(widget) \
				or (widget as Node).is_queued_for_deletion():
			continue
		var rect := TargetArrows.anchor_rect(widget)
		if rect.size.x <= 0.0:
			continue
		var size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE) + PAD * 2.0
		var origin := get_global_transform().affine_inverse() * Vector2(
			rect.get_center().x - size.x * 0.5, rect.position.y + 4.0)
		origin = origin.round()
		var plate := Rect2(origin, size.round())
		draw_rect(plate, GROUND)
		draw_rect(plate, RIM, false, 2.0)
		draw_string(font, origin + Vector2(PAD.x, PAD.y + font.get_ascent(FONT_SIZE)),
			text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, INK)


func _widget_of(node: Node, id: int) -> MiniCard:
	if node.is_queued_for_deletion():
		return null
	if node is CanvasItem and not (node as CanvasItem).visible:
		return null
	if node is MiniCard and (node as MiniCard).instance != null \
			and (node as MiniCard).instance.id == id:
		return node
	for child in node.get_children():
		var found := _widget_of(child, id)
		if found != null:
			return found
	return null
