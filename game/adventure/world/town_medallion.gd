class_name TownMedallion
extends Container
## A TOWN'S CHOICE UNDER ITS 1997 MEDALLION [ours: the owner's word of
## 2026-12-04, "lets try to use them above our buttons for decor"]. 1997
## drew each choice of a village, town or city as a round picture in a
## ring with its words in a blue bubble over the ring's feet
## (`DrawTownMenuIconWithTooltip`, visitLocation.c 703-788; the pictures
## `Icons.spr`, the rings and bubbles `Iconb.spr`, skin keys
## `town_medallions` and `town_rings`). Here the choice stays our button —
## its words, its letter, its press — and the medallion stands over it, its
## feet behind the button's top edge as they stood behind 1997's bubble.
##
## As 1997 drew it: the picture inside the blue ring, the LIT ring while the
## pointer is on the choice (or the keys are), and the medallion sunk while
## it is pressed (1997 redrew it 4 x 2 px smaller). Ours: a choice that
## cannot be taken (food with too little gold) wears the GREY ring, the
## row 1997 loaded and never drew. Clicking the picture takes the choice.
##
## Without the two sheets (no skin, an older skin) [method wrap] gives the
## button back alone: the town is its row of buttons, as before.

## The picture for each of a town's choices (1997's `g_town_icon_menu_controls`,
## selection values 5, 1, 2, 4, 3 less one): Buy Cards the tent, Edit deck the
## arch of light, the wise man / quest / trade the door, food the stall,
## Leave the forest path.
const SCENES := {"buy": 3, "deck": 4, "wiseman": 2, "trade": 2, "quest": 2, "food": 0, "leave": 1}
## THE SCENES 1997 NEVER DREW, over the choices of the other places and
## meetings (ours: the owner's pick of 2026-12-04, "use the rest for other
## popup windows we have and other world encounters"): by the place's kind
## ([member VisitPane.place]), then the choice. A castle's way in is the
## doorway of its own color ([constant CASTLE_DOORS]); a plain "Continue"
## has none.
const PLACE_SCENES := {
	"castle": {"leave": 11},
	"fallen": {"leave": 11},
	"dungeon": {"enter": 10, "leave": 11},
	"ruled": {"leave": 1, "duel": 12},
	"lair": {"ghost": 13, "mine": 6, "bazaar": 3, "oasis": 17, "leave": 11},
	"wiseman": {"accept": 14, "copy": 8, "next": 15, "leave": 1},
}
const CASTLE_DOORS := {"black": 7, "blue": 18, "green": 20, "red": 19, "white": 21}
## A creature met on the road ([EncounterPane]) and the choices inside a
## dungeon or a castle ([DungeonPane]).
const MEETING_SCENES := {"duel": 12, "fight": 12, "pay": 0, "tribute": 0, "riddle": 5, "change": 4,
	"leave": 11}
const ROOM_SCENES := {"leave": 10, "stay": 15, "swap": 4, "keep": 5}
const SCENE_KEY := "town_medallions"
const RING_KEY := "town_rings"
## The rings' frames: blue, lit (a row on), grey (two rows on).
const RING_BLUE := 0
const RING_LIT := 4
const RING_GREY := 8
## Where 1997 drew the picture within the ring's frame, and where its
## bubble stood: the button's top edge, over the ring's feet.
const SCENE_AT := Vector2i(8, 6)
const FEET := 56.0
## How far a press sinks the medallion (1997: 4 x 2 px smaller).
const SINK := 2.0

## How large a medallion is drawn, against the pane's own scale (1997's
## size at 1.0).
static var size_factor := 1.0

## The composed medallions, by scene, ring and the two sheets.
static var _made := {}

var button: Button
var _picture: TextureRect
var _textures: Array[Texture2D] = []   # blue, lit, grey
var _k := 1.0
var _lit := false
var _sunk := false
## Room kept after the medallion, so the medallions of its row stand
## evenly apart ([method even_out]); 0 for none.
var pad_right := 0.0
## Put away: the button alone, the picture hidden ([method fold]).
var folded := false
## No picture over this choice, only its room ([method wrap_scene]).
var blank := false


## [param choice] under its medallion for town action [param action], at
## scale [param k]; [param choice] itself when the action has none or the
## skin lacks the sheets.
static func wrap(choice: Button, action: String, k: float) -> Control:
	return wrap_scene(choice, int(SCENES.get(action, -1)), k)


## The scene for choice [param action] of place [param place] (a
## [member VisitPane.place]): a town's ([constant SCENES]), a castle's way
## in by its color, the others' ([constant PLACE_SCENES]); −1 for none.
static func scene_for(place: Dictionary, action: String) -> int:
	var kind := String(place.get("kind", ""))
	if kind in ["village", "town", "city"]:
		return int(SCENES.get(action, -1))
	if kind == "castle" and action == "enter":
		return int(CASTLE_DOORS.get(String(place.get("picture", "")).trim_prefix("visit_castle_"), -1))
	return int((PLACE_SCENES.get(kind, {}) as Dictionary).get(action, -1))


## [param choice] under scene [param scene]'s medallion, at scale [param k];
## [param choice] itself for scene −1 or without the sheets — or, with
## [param keep_room], under an UNSEEN medallion that keeps its room (a pane
## of one size whatever it offers: the dungeon's board).
static func wrap_scene(choice: Button, scene: int, k: float, keep_room := false) -> Control:
	var blank := scene < 0
	if blank and not keep_room:
		return choice
	var textures: Array[Texture2D] = []
	for ring in [RING_BLUE, RING_LIT, RING_GREY]:
		var made := medallion(SCENES["leave"] if blank else scene, ring)
		if made == null:
			return choice
		textures.append(made)
	var holder := TownMedallion.new()
	holder.name = "Medallion_" + String(choice.name).trim_prefix("Choice_")
	holder.button = choice
	holder._textures = textures
	holder.blank = blank
	holder._k = k * size_factor
	holder._build()
	return holder


## THE BUTTON of a choice in a row of choices: [param node] itself, or the
## button a medallion holds.
static func button_of(node: Node) -> Button:
	if node is TownMedallion:
		return (node as TownMedallion).button
	return node as Button


## Scene [param scene] in ring frame [param ring], composed once: the
## picture drawn at [constant SCENE_AT] in the ring's frame, the ring over
## it, cut to what is drawn. Null without the sheets.
static func medallion(scene: int, ring: int) -> Texture2D:
	var scenes := GameSkin.texture(SCENE_KEY)
	var rings := GameSkin.texture(RING_KEY)
	if scenes == null or rings == null:
		return null
	var scale := GameSkin.scale_of(scenes)
	# Keyed on the sheets themselves: a skin worn anew is new textures.
	var key := "%d/%d/%d/%d" % [scene, ring, scenes.get_instance_id(), rings.get_instance_id()]
	if _made.has(key):
		return _made[key]
	var scene_cut := _frame(scenes, SCENE_KEY, scene)
	var ring_cut := _frame(rings, RING_KEY, ring)
	if scene_cut == null or ring_cut == null:
		return null
	if scene_cut.get_format() != Image.FORMAT_RGBA8: scene_cut.convert(Image.FORMAT_RGBA8)
	if ring_cut.get_format() != Image.FORMAT_RGBA8: ring_cut.convert(Image.FORMAT_RGBA8)
	# The two sheets may be of different scales (a picture put back under
	# its name); the ring is brought to the picture's.
	var ring_scale := GameSkin.scale_of(rings)
	if ring_scale != scale:
		ring_cut.resize(ring_cut.get_width() * scale / ring_scale, ring_cut.get_height() * scale / ring_scale,
			Image.INTERPOLATE_NEAREST)
	var at := SCENE_AT * scale
	var size := Vector2i(maxi(ring_cut.get_width(), at.x + scene_cut.get_width()),
		maxi(ring_cut.get_height(), at.y + scene_cut.get_height()))
	var canvas := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	canvas.blend_rect(scene_cut, Rect2i(Vector2i.ZERO, scene_cut.get_size()), at)
	canvas.blend_rect(ring_cut, Rect2i(Vector2i.ZERO, ring_cut.get_size()), Vector2i.ZERO)
	var used := canvas.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		return null
	var cut := canvas.get_region(used)
	var made := GameSkin.texture_of(cut, Vector2i(cut.get_width() / scale, cut.get_height() / scale))
	made.set_meta("feet", (FEET - used.position.y / float(scale)))
	# THE RING'S OWN MIDDLE, where the button is centred (the owner,
	# 2026-12-04: "center the button with the image"): the ring is not in
	# the middle of its frame, nor the frame of what is drawn.
	var ring_used := ring_cut.get_used_rect()
	var middle := ring_used.position.x + ring_used.size.x / 2.0 if ring_used.size.x > 0 else size.x / 2.0
	made.set_meta("middle", (middle - used.position.x) / float(scale))
	_made[key] = made
	return made


## Frame [param frame] of sheet [param key] as an image at the sheet's own
## pixels: its sidecar's grid (`frame_width`, `frame_height`, `cols`) and,
## for a sheet of several sizes, the frame's own (`sizes`).
static func _frame(sheet: Texture2D, key: String, frame: int) -> Image:
	var meta := GameSkin.metadata(key)
	if not meta.has("frame_width") or not meta.has("frame_height"):
		return null
	var cell := Vector2i(int(meta["frame_width"]), int(meta["frame_height"]))
	var columns := maxi(1, int(meta.get("cols", 1)))
	var size := cell
	var sizes: Variant = meta.get("sizes")
	if sizes is Array and frame < (sizes as Array).size() and sizes[frame] is Array and (sizes[frame] as Array).size() >= 2:
		size = Vector2i(int(sizes[frame][0]), int(sizes[frame][1]))
	var rect := Rect2i(Vector2i((frame % columns) * cell.x, (frame / columns) * cell.y), size)
	var logical := Vector2i(sheet.get_width(), sheet.get_height())
	if rect.end.x > logical.x or rect.end.y > logical.y or size.x <= 0 or size.y <= 0:
		return null
	return GameSkin.cut(sheet, rect)


## Forget the composed medallions (a skin worn anew).
static func clear_cache() -> void:
	_made.clear()


func _build() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture = TextureRect.new()
	_picture.name = "Picture"
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_STOP
	_picture.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_picture.tooltip_text = button.tooltip_text
	_picture.visible = not blank
	add_child(_picture)
	add_child(button)
	button.mouse_entered.connect(func() -> void: _set_lit(true))
	button.mouse_exited.connect(_settle)
	button.focus_entered.connect(_settle)
	button.focus_exited.connect(_settle)
	button.button_down.connect(func() -> void: _set_sunk(true))
	button.button_up.connect(func() -> void: _set_sunk(false))
	_picture.mouse_entered.connect(func() -> void: _set_lit(true))
	_picture.mouse_exited.connect(_settle)
	_picture.gui_input.connect(_picture_input)
	refresh()


## The ring again for the button as it stands now: grey when it cannot be
## taken, lit while the pointer or the keys are on it, else blue.
func refresh() -> void:
	if _picture == null:
		return
	var ring := 2 if button.disabled else (1 if _lit else 0)
	_picture.texture = _textures[ring]
	_picture.modulate = Color(1, 1, 1, 0.8) if button.disabled else Color.WHITE
	queue_sort()
	update_minimum_size()


func _settle() -> void:
	var pointer := get_global_mouse_position() if is_inside_tree() else Vector2(-1, -1)
	var over := is_inside_tree() and (button.get_global_rect().has_point(pointer) \
		or _picture.get_global_rect().has_point(pointer))
	_set_lit(over or button.has_focus())


func _set_lit(on: bool) -> void:
	if _lit == on:
		return
	_lit = on
	refresh()


func _set_sunk(on: bool) -> void:
	if _sunk == on:
		return
	_sunk = on
	queue_sort()


## A click on the picture is a click on the choice — not when it cannot be
## taken, and never a double click's second press (the button's own guard,
## [method VisitPane._button]).
func _picture_input(event: InputEvent) -> void:
	var press := event as InputEventMouseButton
	if press == null or press.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	if press.double_click or button.disabled:
		return
	if press.pressed:
		_set_sunk(true)
	else:
		_set_sunk(false)
		if _picture.get_global_rect().has_point(press.global_position):
			button.pressed.emit()


## EVEN SPACING (the owner, 2026-12-04: "make even spacing between imaged
## buttons"): the medallions of a row of them stand at one pitch, the
## widest neighbouring pair's half-widths and the row's gap apart, the
## group centred as the row centres it — each holder keeps room after
## itself ([member pad_right]) so that the next one's middle lands there.
## A row that would not hold them so on one line, or one with a plain
## button among them, keeps its own spacing. Run as [param row] sorts.
static func even_out(row: Container) -> void:
	var holders: Array[TownMedallion] = []
	for child in row.get_children():
		var control := child as Control
		if control == null or not control.visible or control.is_queued_for_deletion():
			continue
		if not control is TownMedallion or (control as TownMedallion).folded:
			_unpad(row)
			return
		holders.append(control as TownMedallion)
	if holders.size() < 2:
		_unpad(row)
		return
	var gap := float(row.get_theme_constant("h_separation"))
	var widths: Array[float] = []
	for holder in holders:
		widths.append(holder.natural_width())
	var pitch := 0.0
	for i in range(holders.size() - 1):
		pitch = maxf(pitch, (widths[i] + widths[i + 1]) / 2.0 + gap)
	var span := pitch * (holders.size() - 1) + (widths[0] + widths[-1]) / 2.0
	if span > row.size.x + 0.5:
		_unpad(row)
		return
	for i in holders.size():
		var room := 0.0
		if i < holders.size() - 1:
			room = pitch - (widths[i] + widths[i + 1]) / 2.0 - gap
		holders[i].set_pad(room)


static func _unpad(row: Container) -> void:
	for child in row.get_children():
		if child is TownMedallion:
			(child as TownMedallion).set_pad(0.0)


## Keep [param row] evenly spaced from now on ([method even_out]).
static func keep_even(row: Container) -> void:
	if row.has_meta("medallions_even"):
		return
	row.set_meta("medallions_even", true)
	row.pre_sort_children.connect(even_out.bind(row))


## THE MEDALLIONS GIVE WAY TO THE SCREEN: a pane that would not fit the
## window even at its least picture (a meeting at 1024 x 600 with big
## buttons) puts its row's medallions away, the buttons as they were
## before them. A pane folds them as it fits itself; the next choices it
## offers come unfolded and are measured again. True when one was folded.
static func fold(row: Container) -> bool:
	var any := false
	for child in row.get_children():
		var holder := child as TownMedallion
		if holder != null and not holder.folded and not holder.is_queued_for_deletion():
			holder.folded = true
			holder._picture.visible = false
			holder.update_minimum_size()
			holder.queue_sort()
			any = true
	return any


func set_pad(width: float) -> void:
	if is_equal_approx(pad_right, width):
		return
	pad_right = width
	update_minimum_size()


## The holder's width of its own: the button, or the medallion either side
## of the ring's middle.
func natural_width() -> float:
	var choice := button.get_combined_minimum_size().x if button != null else 0.0
	var picture := _picture_size()
	var middle := _middle()
	return maxf(choice, 2.0 * maxf(middle, picture.x - middle))


## The ring's middle in the drawn picture, from its left edge.
func _middle() -> float:
	var texture := _picture.texture if _picture != null else null
	if texture == null:
		return 0.0
	return float(texture.get_meta("middle", texture.get_size().x / 2.0)) * _k


## The medallion's drawn size at this scale.
func _picture_size() -> Vector2:
	var texture := _picture.texture if _picture != null else null
	return texture.get_size() * _k if texture != null else Vector2.ZERO


## How far the button's top edge stands from the medallion's top: its feet.
func _feet() -> float:
	var texture := _picture.texture if _picture != null else null
	if texture == null:
		return 0.0
	return float(texture.get_meta("feet", FEET)) * _k


func _get_minimum_size() -> Vector2:
	var picture := _picture_size()
	var choice := button.get_combined_minimum_size() if button != null else Vector2.ZERO
	if folded:
		return choice
	return Vector2(natural_width() + pad_right, maxf(picture.y, _feet() + choice.y))


func _notification(what: int) -> void:
	if what != NOTIFICATION_SORT_CHILDREN or button == null:
		return
	var picture := _picture_size()
	var choice := button.get_combined_minimum_size()
	if folded:
		fit_child_in_rect(button, Rect2(Vector2((size.x - choice.x) / 2.0, 0.0), choice))
		return
	var sink := SINK * _k if _sunk else 0.0
	var shrink := Vector2(4.0, 2.0) * _k if _sunk else Vector2.ZERO
	# The ring's middle over the middle of the holder's own width (the room
	# kept after it is the row's), the button centred under it (the owner,
	# 2026-12-04).
	var middle := (size.x - pad_right) / 2.0
	fit_child_in_rect(_picture, Rect2(Vector2(middle - _middle() + shrink.x / 2.0, sink),
		picture - shrink))
	fit_child_in_rect(button, Rect2(Vector2(middle - choice.x / 2.0, _feet()), choice))
