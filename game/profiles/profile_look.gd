class_name ProfileLook
extends RefCounted
## [QoL] THE PLAYERS' OWN LOOK (campaign 2026-12-21, flook; the owner's pick
## of the PHASE 1 pictures: "C, the 1997 pieces"). The Players window and its
## questions, a player's record page, the Inkwells and the reveal and the
## booster wear it, so a player can tell their memory book of duels from the
## rest of the game; every other screen keeps the shell's sandstone
## ([UiChrome]), the Collection's Deck Builder and the title's player button
## included.
##
## THE 1997 PIECES, from the player's own skin through [GameSkin] like every
## skinned screen (never copied; a 2x skin's pictures carry their 1997 size,
## so every region here is in drawn units, and a cut goes through
## [method GameSkin.cut]):
##  - the hero sheet's dark scratched field (`adventure_hero_background`,
##    1997's Menu4, Embark's ground) under every window, cut to its shape,
##    with a dark rim and a gold hairline ([FieldBox]);
##  - the open quest scroll (the second frame of `quest_scroll`) behind
##    every heading ([ScrollBox]);
##  - the end plaque (`end_plaque`, the blue plaque with brass rivets, the
##    spoils of a duel) as every button ([EndPlaqueBox]);
##  - the deck builder's gold plaques (`deck_slot_plaques`' top row; its
##    columns are B W R G U, [constant MANA_COLUMNS]) as the booster mix's
##    color marks ([method mana_plaque]);
##  - the wise man in his study (`visit_wiseman`) at the head of a player's
##    page, "the chronicler" ([method chronicler]).
## Light lettering on the dark field, as on Embark.
##
## WITHOUT THE SKIN (any of the pieces missing: CI, a fresh install, the
## browser before its skin), THE MEMORY BOOK, drawn by code: a parchment page
## in a dark leather binding with brass corners ([PageBox]), red ink for the
## headings in the hand-lettered face (the 1997 title face, else our
## Spectral leaned, [method hand_face]), black ink for the words, brass
## plaques for buttons ([PlaqueBox]) and a red wax seal for Done and Back
## ([SealBox]), ledger lines for the players ([LedgerBox]).
##
## READABILITY (the PHASE 1 measurements): a focus ring two pixels wide with
## three of room ([method focus_ring]: glass blue on the field, 10:1; deep
## blue ink on the page, 8:1), where the shell's one-pixel pale line was
## 1.3:1 on sandstone; the chosen player's row lettered light on a dark well
## with the gold ring (the book: black ink on a gold wash in a red frame),
## where the shell's was 1.8:1. The binding is drawn OUTSIDE a window's
## rect ([method binding]): every window keeps its size, and the fits count
## it. No word is new: every word is the windows' own.

# ------------------------------------------------------------ the pieces --

const FIELD := "adventure_hero_background"
const SCROLL := "quest_scroll"
const PLAQUE := "end_plaque"
const MANA_PLAQUES := "deck_slot_plaques"
const CHRONICLER := "visit_wiseman"
## The open quest scroll: the second of `quest_scroll`'s two 237x115 frames,
## its opaque part (measured), drawn at [constant SCROLL_SCALE].
const SCROLL_REGION := Rect2(281, 11, 169, 104)
const SCROLL_SCALE := 0.72
## The end plaque's rivets and rim: the nine-patch's margins.
const PLAQUE_MARGIN := 12.0
## The mana plaques: five cells of 117x100 a row, the TOP row gold, the
## columns B W R G U (`card_area.gd`, the deck area's quilt, `PLAQUE`).
const MANA_CELL := Vector2i(117, 100)
const MANA_COLUMNS: Array[String] = ["B", "W", "R", "G", "U"]
## The chronicler's frame on a player's page, sideways.
const CHRONICLER_SIZE := Vector2(220, 120)

# -------------------------------------------------------------- the inks --

## On the 1997 field.
const FIELD_TONE := Color8(47, 46, 46)
const LIGHT := Color8(244, 232, 206)
const QUIET := Color8(200, 182, 150)
const AMBER := Color8(244, 172, 124)
const GOLD := Color8(252, 206, 108)
const GLASS := Color8(150, 216, 255)
## In the book.
const PARCH := Color8(238, 226, 194)
const PARCH_DEEP := Color8(210, 190, 146)
const LEATHER := Color8(86, 42, 30)
const LEATHER_DARK := Color8(40, 18, 12)
const BRASS := Color8(198, 160, 84)
const BRASS_LIGHT := Color8(246, 220, 150)
const BRASS_DARK := Color8(104, 74, 30)
const PEWTER := Color8(156, 146, 126)
const IRON_GALL := Color8(36, 26, 22)
const SEPIA := Color8(98, 72, 50)
const RUBRIC := Color8(140, 28, 24)
const BLUE_INK := Color8(26, 56, 130)
const WAX := Color8(150, 28, 32)
const WAX_LIGHT := Color8(206, 76, 70)
const WAX_TEXT := Color8(250, 238, 214)

## How far a window's ground is drawn outside its rect: the field's rim, the
## book's binding.
const RIM := 8.0
const BIND := 12.0

## Test seam: -1 the skin decides, 0 the book, 1 the 1997 pieces (when the
## skin holds them).
static var pieces_forced := -1
## The noise of the book's parchment and leather, made once ([method noise]).
static var _noise := {}


## Whether the 1997 pieces are worn: the skin holds every one of them.
static func pieces() -> bool:
	if pieces_forced == 0: return false
	for key in [FIELD, SCROLL, PLAQUE, MANA_PLAQUES]:
		if GameSkin.texture(key) == null: return false
	return true


## How far the ground is drawn outside a window's rect.
static func binding() -> float:
	return RIM if pieces() else BIND


## The words' ink.
static func ink() -> Color:
	return LIGHT if pieces() else IRON_GALL


## Quieter words.
static func quiet() -> Color:
	return QUIET if pieces() else SEPIA


## The word a sentence turns on, a warning, a notice.
static func accent() -> Color:
	return AMBER if pieces() else RUBRIC


## A heading's ink: dark on the scroll, red in the book.
static func heading_ink() -> Color:
	return IRON_GALL if pieces() else RUBRIC


## A big number's or a column heading's ink: gold on the field, red in the book.
static func title_ink() -> Color:
	return GOLD if pieces() else RUBRIC


## The ground's tone, for the contrast of what lies on it.
static func ground_tone() -> Color:
	return FIELD_TONE if pieces() else PARCH


## The guest's figure on a row.
static func figure_ink() -> Color:
	return LIGHT.darkened(0.1) if pieces() else ProfileEmblem.FIGURE


## The hand-lettered face: the 1997 title face, else our Spectral leaned —
## a COPY of the body's variation, so it keeps its tightened spacing
## ([method GameSkin.emboldened]): a line in it stands as tall as the body's.
static func hand_face() -> Font:
	var title := GameSkin.font("font_title")
	if title != null: return title
	var leaned := GameSkin.emboldened(GameSkin.font("font_body"), 0.2) if GameSkin.font("font_body") != null else null
	if leaned is FontVariation:
		(leaned as FontVariation).variation_transform = Transform2D(Vector2(1.0, 0.2), Vector2(0.0, 1.0), Vector2.ZERO)
	return leaned


# ============================================================== the pens ==

static func _flat(bg: Color, radius := 0, border := 0, edge := Color(0, 0, 0, 0), center := true) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.draw_center = center
	box.set_corner_radius_all(radius)
	box.set_border_width_all(border)
	box.border_color = edge
	box.anti_aliasing = true
	return box


static func _fill(ci: RID, r: Rect2, c: Color, radius := 0) -> void:
	_flat(c, radius).draw(ci, r)


static func _ring(ci: RID, r: Rect2, c: Color, width := 1, radius := 0) -> void:
	_flat(Color(0, 0, 0, 0), radius, width, c, false).draw(ci, r)


static func _shadow(ci: RID, r: Rect2, size := 12, alpha := 0.55, offset := Vector2(0, 6), radius := 8) -> void:
	var box := _flat(Color(0, 0, 0, 0), radius)
	box.shadow_size = size
	box.shadow_color = Color(0, 0, 0, alpha)
	box.shadow_offset = offset
	box.draw(ci, r)


static func _line(ci: RID, a: Vector2, b: Vector2, c: Color, w := 1.0) -> void:
	RenderingServer.canvas_item_add_line(ci, a, b, c, w, true)


static func _poly(ci: RID, pts: PackedVector2Array, c: Color) -> void:
	RenderingServer.canvas_item_add_polygon(ci, pts, PackedColorArray([c]))


static func _dot(ci: RID, at: Vector2, r: float, c: Color) -> void:
	RenderingServer.canvas_item_add_circle(ci, at, r, c, true)


## [param tex] laid over [param r] as COVER does: cut to the rect's shape.
static func cover(ci: RID, r: Rect2, tex: Texture2D, tint := Color.WHITE) -> void:
	var t := tex.get_size()
	var k := maxf(r.size.x / t.x, r.size.y / t.y)
	var src := Rect2((t - r.size / k) * 0.5, r.size / k)
	RenderingServer.canvas_item_add_texture_rect_region(ci, r, tex.get_rid(), src, tint)


## Edges shaded [param width] deep in [param c], fading inward.
static func vignette(ci: RID, r: Rect2, width: float, c: Color) -> void:
	var clear := Color(c, 0.0)
	var a := r.position
	var b := Vector2(r.end.x, r.position.y)
	var d := r.end
	var e := Vector2(r.position.x, r.end.y)
	var i := Vector2(width, width)
	var shades := PackedColorArray([c, c, clear, clear])
	RenderingServer.canvas_item_add_polygon(ci, PackedVector2Array([a, b, b + Vector2(-width, width), a + i]), shades)
	RenderingServer.canvas_item_add_polygon(ci, PackedVector2Array([e, d, d - i, e + Vector2(width, -width)]), shades)
	RenderingServer.canvas_item_add_polygon(ci, PackedVector2Array([a, e, e + Vector2(width, -width), a + i]), shades)
	RenderingServer.canvas_item_add_polygon(ci, PackedVector2Array([b, d, d - i, b + Vector2(-width, width)]), shades)


## The book's noise, white with the noise as its alpha, seamless, made once:
## "stains" (parchment), "fibers", "leather" (a fine pebble).
static func noise(kind: String) -> Texture2D:
	if _noise.has(kind): return _noise[kind]
	var n := FastNoiseLite.new()
	n.seed = 1221
	var side := 192
	var lo := 0.0
	var hi := 1.0
	match kind:
		"stains":
			n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			n.frequency = 0.014
			n.fractal_octaves = 4
			lo = 0.42
			hi = 0.95
		"fibers":
			n.noise_type = FastNoiseLite.TYPE_SIMPLEX
			n.frequency = 0.11
			n.fractal_octaves = 2
			lo = 0.55
		"leather":
			n.noise_type = FastNoiseLite.TYPE_CELLULAR
			n.frequency = 0.21
			n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
			n.fractal_type = FastNoiseLite.FRACTAL_NONE
			hi = 0.6
	var grey := n.get_seamless_image(side, side, false, false, 0.1, true).get_data()
	var out := PackedByteArray()
	out.resize(side * side * 2)
	for i in side * side:
		out[2 * i] = 255
		out[2 * i + 1] = int(clampf((grey[i] / 255.0 - lo) / (hi - lo), 0.0, 1.0) * 255.0)
	var made := ImageTexture.create_from_image(Image.create_from_data(side, side, false, Image.FORMAT_LA8, out))
	_noise[kind] = made
	return made


static func _grain(ci: RID, r: Rect2, kind: String, c: Color) -> void:
	RenderingServer.canvas_item_add_texture_rect(ci, r, noise(kind).get_rid(), true, c)


static func _rivet(ci: RID, at: Vector2, r: float) -> void:
	_dot(ci, at + Vector2(0.6, 0.8), r, Color(0, 0, 0, 0.45))
	_dot(ci, at, r, BRASS_DARK)
	_dot(ci, at, r * 0.72, BRASS)
	_dot(ci, at - Vector2(r, r) * 0.28, r * 0.32, BRASS_LIGHT)


## A brass corner protector at [param p], its legs along [param dir], [param s] long.
static func _brass_corner(ci: RID, p: Vector2, dir: Vector2, s: float) -> void:
	var ax := Vector2(dir.x * s, 0)
	var ay := Vector2(0, dir.y * s)
	_poly(ci, PackedVector2Array([p + Vector2(1.5, 2), p + ax + Vector2(1.5, 2), p + ay + Vector2(1.5, 2)]), Color(0, 0, 0, 0.35))
	RenderingServer.canvas_item_add_polygon(ci, PackedVector2Array([p, p + ax, p + ay]), PackedColorArray([BRASS_LIGHT, BRASS, BRASS_DARK]))
	_line(ci, p + ax, p + ay, BRASS_DARK.darkened(0.3), 1.5)
	_line(ci, p + ax * 0.78 + ay * 0.06, p + ay * 0.78 + ax * 0.06, Color(BRASS_LIGHT, 0.7))
	_rivet(ci, p + ax * 0.28 + ay * 0.28, s * 0.075)


## An ink blot of radius [param r] at [param at].
static func _blot(ci: RID, at: Vector2, r: float, c: Color, seed_value := 3) -> void:
	var pts := PackedVector2Array()
	for k in 18:
		var t := TAU * k / 18.0
		var wob := 1.0 + 0.18 * sin(t * 3.0 + seed_value) + 0.10 * sin(t * 5.0 + seed_value * 2.0)
		pts.append(at + Vector2(cos(t), sin(t) * 0.86) * r * wob)
	_poly(ci, pts, c)
	for k in 2:
		var t := seed_value * 1.7 + k * 2.6
		_dot(ci, at + Vector2(cos(t), sin(t)) * r * (1.45 + 0.3 * k), r * (0.18 - 0.04 * k), c)


## A stadium round [param r] grown [param grow], its rim wobbling [param wob]: melted wax.
## Its ends are half as round as [param r] is tall, and no more than half as
## round as it is wide (bug campaign 2026-12-22, bui-6: on a button narrower
## than tall the two ends crossed — a polygon the engine refuses to draw,
## with an error at every redraw).
static func _stadium(r: Rect2, grow: float, wob: float, seed_value: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var rad := minf(r.size.y, r.size.x) * 0.5
	var y := r.position.y + r.size.y * 0.5
	var c1 := Vector2(r.position.x + rad, y)
	var c2 := Vector2(r.end.x - rad, y)
	for k in 13:
		var a := -PI * 0.5 + PI * k / 12.0
		pts.append(c2 + Vector2(cos(a), sin(a)) * (rad + grow + wob * sin(a * 5.0 + seed_value)))
	var steps := maxi(1, int((c2.x - c1.x) / 7.0))
	for k in range(1, steps):
		var x := lerpf(c2.x, c1.x, float(k) / steps)
		pts.append(Vector2(x, y + rad + grow + wob * sin(x * 0.4 + seed_value)))
	for k in 13:
		var a := PI * 0.5 + PI * k / 12.0
		pts.append(c1 + Vector2(cos(a), sin(a)) * (rad + grow + wob * sin(a * 4.0 + seed_value * 2.0)))
	for k in range(1, steps):
		var x := lerpf(c1.x, c2.x, float(k) / steps)
		pts.append(Vector2(x, y - rad - grow - wob * sin(x * 0.33 + seed_value * 3.0)))
	return pts


# ========================================================= the grounds ==

## THE 1997 FIELD under a window: the hero sheet's ground cut to the
## window's shape, [constant RIM] outside it, a dark rim and a gold hairline.
class FieldBox extends StyleBox:
	func _draw(ci: RID, rect: Rect2) -> void:
		var outer := rect.grow(ProfileLook.RIM)
		ProfileLook._shadow(ci, outer, 16, 0.6, Vector2(0, 8), 4)
		ProfileLook._fill(ci, outer, Color8(30, 22, 20), 4)
		var tex := GameSkin.texture(ProfileLook.FIELD)
		if tex != null: ProfileLook.cover(ci, outer.grow(-2.0), tex)
		ProfileLook._ring(ci, outer, Color(0, 0, 0, 0.9), 2, 4)
		ProfileLook._ring(ci, outer.grow(-4.0), Color(ProfileLook.GOLD, 0.55), 1, 3)


## THE BOOK'S PAGE: parchment at the rect, the leather binding [constant
## BIND] round it, brass corners, the page block under it, an old blot.
class PageBox extends StyleBox:
	func _draw(ci: RID, rect: Rect2) -> void:
		var outer := rect.grow(ProfileLook.BIND)
		ProfileLook._shadow(ci, outer, 16, 0.6, Vector2(0, 8), 9)
		ProfileLook._fill(ci, outer, ProfileLook.LEATHER, 9)
		ProfileLook._grain(ci, outer.grow(-2), "leather", Color(0, 0, 0, 0.30))
		ProfileLook._grain(ci, outer.grow(-2), "stains", Color(1, 0.8, 0.6, 0.06))
		ProfileLook._ring(ci, outer, ProfileLook.LEATHER_DARK, 3, 9)
		ProfileLook._ring(ci, outer.grow(-5.0), Color(ProfileLook.BRASS_LIGHT, 0.45), 1, 5)
		ProfileLook._fill(ci, Rect2(rect.position + Vector2(3, 3), rect.size), ProfileLook.PARCH_DEEP.darkened(0.12))
		ProfileLook._fill(ci, Rect2(rect.position + Vector2(1.5, 1.5), rect.size), ProfileLook.PARCH_DEEP)
		ProfileLook._fill(ci, rect, ProfileLook.PARCH)
		ProfileLook._grain(ci, rect, "stains", Color(0.52, 0.36, 0.16, 0.20))
		ProfileLook._grain(ci, rect, "fibers", Color(0.45, 0.32, 0.18, 0.10))
		ProfileLook.vignette(ci, rect, minf(22.0, rect.size.y * 0.1), Color(0.42, 0.28, 0.12, 0.26))
		ProfileLook._ring(ci, rect, Color(0.30, 0.20, 0.10, 0.55), 1)
		if rect.size.x > 300.0:
			ProfileLook._blot(ci, Vector2(rect.end.x - 34.0, rect.position.y + 26.0), 5.5, Color(ProfileLook.IRON_GALL, 0.78), 5)
		var c := 30.0 if rect.size.x > 300.0 else 24.0
		ProfileLook._brass_corner(ci, outer.position, Vector2(1, 1), c)
		ProfileLook._brass_corner(ci, Vector2(outer.end.x, outer.position.y), Vector2(-1, 1), c)
		ProfileLook._brass_corner(ci, Vector2(outer.position.x, outer.end.y), Vector2(1, -1), c)
		ProfileLook._brass_corner(ci, outer.end, Vector2(-1, -1), c)


## A window's ground, its content [param margin] inside.
static func panel_style(margin := 18.0) -> StyleBox:
	var box: StyleBox = FieldBox.new() if pieces() else PageBox.new()
	box.set_content_margin_all(margin)
	return box


## [param inner] on the look's ground.
static func panel_around(inner: Control, margin := 18.0) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", panel_style(margin))
	panel.add_child(inner)
	return panel


## A whole screen's ground (a player's page): the window's ground [param
## inset] in from the canvas's edges, [param upright_inset] on a canvas
## taller than wide.
class Ground extends Control:
	var inset := 14.0
	var upright_inset := 14.0
	var box: StyleBox

	func _init(p_inset := 14.0, p_upright_inset := 14.0) -> void:
		inset = p_inset
		upright_inset = p_upright_inset
		name = "LookGround"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		box = ProfileLook.panel_style(0.0)
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		resized.connect(queue_redraw)

	func _draw() -> void:
		box.draw(get_canvas_item(), Rect2(Vector2.ZERO, size).grow(-(upright_inset if size.y > size.x else inset)))


static func ground(inset := 14.0, upright_inset := 14.0) -> Control:
	return Ground.new(inset, upright_inset)


# ========================================================== the buttons ==

## THE END PLAQUE as a button face in [member state], a nine-patch, lit or
## darkened.
class EndPlaqueBox extends StyleBox:
	var state := "normal"

	func _draw(ci: RID, rect: Rect2) -> void:
		var tex := GameSkin.texture(ProfileLook.PLAQUE)
		if tex == null: return
		var tint: Color = {"normal": Color.WHITE, "hover": Color(1.25, 1.25, 1.3), "pressed": Color(0.75, 0.75, 0.8),
			"disabled": Color(0.40, 0.40, 0.42)}.get(state, Color.WHITE)
		if state != "pressed": ProfileLook._shadow(ci, rect, 3, 0.5, Vector2(0, 2), 2)
		var m := ProfileLook.PLAQUE_MARGIN
		RenderingServer.canvas_item_add_nine_patch(ci, rect, Rect2(Vector2.ZERO, tex.get_size()), tex.get_rid(),
			Vector2(m, m), Vector2(m, m), RenderingServer.NINE_PATCH_STRETCH, RenderingServer.NINE_PATCH_STRETCH, true, tint)


## A BRASS PLAQUE in [member state] (the book).
class PlaqueBox extends StyleBox:
	var state := "normal"

	func _draw(ci: RID, rect: Rect2) -> void:
		var base: Color = {"normal": ProfileLook.BRASS, "hover": ProfileLook.BRASS.lightened(0.14),
			"pressed": ProfileLook.BRASS.darkened(0.16), "disabled": ProfileLook.PEWTER}.get(state, ProfileLook.BRASS)
		var r := rect
		if state != "pressed": ProfileLook._shadow(ci, r, 3, 0.45, Vector2(0, 2), 4)
		ProfileLook._fill(ci, r, base.darkened(0.45), 4)
		ProfileLook._fill(ci, r.grow(-1.0), base, 3)
		var top := Rect2(r.position + Vector2(2, 2), Vector2(r.size.x - 4, r.size.y * 0.42))
		var low := Rect2(Vector2(r.position.x + 2, r.end.y - r.size.y * 0.38 - 2), Vector2(r.size.x - 4, r.size.y * 0.38))
		if state == "pressed":
			ProfileLook._fill(ci, top, Color(0.2, 0.12, 0.0, 0.18), 2)
		else:
			ProfileLook._fill(ci, top, Color(1, 0.98, 0.85, 0.26 if state != "disabled" else 0.14), 2)
			ProfileLook._fill(ci, low, Color(0.30, 0.18, 0.0, 0.16), 2)
		ProfileLook._line(ci, Vector2(r.position.x + 3, r.position.y + 1.5), Vector2(r.end.x - 3, r.position.y + 1.5),
			Color(1, 1, 0.9, 0.55 if state != "pressed" else 0.1))
		ProfileLook._line(ci, Vector2(r.position.x + 3, r.end.y - 1.5), Vector2(r.end.x - 3, r.end.y - 1.5), Color(0.25, 0.15, 0.0, 0.45))


## A RED WAX SEAL in [member state] (the book's Done and Back).
class SealBox extends StyleBox:
	var state := "normal"

	func _draw(ci: RID, rect: Rect2) -> void:
		var base: Color = {"normal": ProfileLook.WAX, "hover": ProfileLook.WAX.lightened(0.12),
			"pressed": ProfileLook.WAX.darkened(0.2), "disabled": Color8(120, 92, 88)}.get(state, ProfileLook.WAX)
		var radius := int(minf(rect.size.y * 0.5, 22.0))
		if state != "pressed": ProfileLook._shadow(ci, rect, 3, 0.45, Vector2(0, 2), radius)
		ProfileLook._poly(ci, ProfileLook._stadium(rect, 2.2, 1.6, 1.3), base.darkened(0.35))
		ProfileLook._poly(ci, ProfileLook._stadium(rect, 0.6, 1.2, 2.9), base)
		ProfileLook._ring(ci, rect.grow(-4.0), Color(ProfileLook.WAX_LIGHT, 0.55), 1, maxi(radius - 4, 2))
		ProfileLook._fill(ci, Rect2(rect.position + Vector2(rect.size.y * 0.35, 3), Vector2(rect.size.x * 0.4, rect.size.y * 0.22)),
			Color(1, 0.85, 0.8, 0.13 if state != "pressed" else 0.05), radius)


## The look's focus ring: two pixels wide, glass blue on the field, deep
## blue ink in the book; [param inside] keeps it in the rect (a row in a
## scrolled list, whose edges clip).
static func focus_ring(inside := false) -> StyleBoxFlat:
	var box := _flat(Color(0, 0, 0, 0), 5, 2, GLASS if pieces() else BLUE_INK, false)
	if not inside: box.set_expand_margin_all(3)
	return box


static func _face(kind: GDScript, state: String) -> StyleBox:
	var box: StyleBox = kind.new()
	box.set("state", state)
	# The shell's own margins (UiChrome.menu_button's stone, 6): every
	# button keeps the size it had.
	box.set_content_margin_all(6)
	return box


## [param button] dressed: the end plaque (the book: a brass plaque, or the
## wax seal when [param seal]), light or dark lettering, the look's focus
## ring, no seat behind the letters.
static func dress_button(button: Button, seal := false) -> void:
	var kind: GDScript = EndPlaqueBox
	var letters := LIGHT
	var dim := Color8(128, 124, 134)
	if not pieces():
		kind = SealBox if seal else PlaqueBox
		letters = WAX_TEXT if seal else IRON_GALL
		dim = Color8(220, 200, 190) if seal else Color8(84, 76, 66)
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, _face(kind, state))
	button.add_theme_stylebox_override("hover_pressed", _face(kind, "pressed"))
	button.add_theme_stylebox_override("focus", focus_ring())
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(key, letters)
	button.add_theme_color_override("font_disabled_color", dim)
	plain(button)


## A button in the look ([method dress_button]) as the shell makes one.
static func button(text: String, min_size := Vector2(140, 38), font_size := 17, seal := false) -> Button:
	var made := UiChrome.menu_button(text, min_size, font_size)
	dress_button(made, seal)
	return made


## A DARK WELL on the field for a row or a toggle; chosen, the gold ring.
class WellBox extends StyleBox:
	var state := "normal"

	func _draw(ci: RID, rect: Rect2) -> void:
		ProfileLook._fill(ci, rect, Color(0, 0, 0, 0.55), 3)
		ProfileLook._fill(ci, rect.grow(-1.0), face_tone(), 3)
		ProfileLook._line(ci, Vector2(rect.position.x + 3, rect.end.y - 1), Vector2(rect.end.x - 3, rect.end.y - 1), Color(1, 0.88, 0.6, 0.10))
		if state == "pressed": ProfileLook._ring(ci, rect, ProfileLook.GOLD, 2, 3)

	## The well's face as it lies on the field.
	func face_tone() -> Color:
		return ProfileLook.FIELD_TONE.darkened(0.42 if state == "normal" else (0.30 if state == "hover" else 0.50))


## A LEDGER LINE in the book: a rule under it; chosen, a gold wash, a red
## ribbon and the red ink round it.
class LedgerBox extends StyleBox:
	var state := "normal"

	func _draw(ci: RID, rect: Rect2) -> void:
		match state:
			"hover": ProfileLook._fill(ci, rect, Color(0.55, 0.38, 0.15, 0.12), 3)
			"pressed":
				ProfileLook._fill(ci, rect, Color(0.86, 0.66, 0.26, 0.30), 3)
				ProfileLook._fill(ci, Rect2(rect.position + Vector2(2, 2), Vector2(6, rect.size.y - 4)), ProfileLook.RUBRIC)
				ProfileLook._ring(ci, rect, ProfileLook.RUBRIC, 2, 3)
		if state != "pressed":
			ProfileLook._line(ci, Vector2(rect.position.x + 4, rect.end.y - 0.5), Vector2(rect.end.x - 4, rect.end.y - 0.5),
				Color(ProfileLook.SEPIA, 0.45))

	func face_tone() -> Color:
		match state:
			"hover": return ProfileLook.PARCH.lerp(Color(0.55, 0.38, 0.15), 0.12)
			"pressed": return ProfileLook.PARCH.lerp(Color(0.86, 0.66, 0.26), 0.30)
		return ProfileLook.PARCH


## [param row] (a toggle: a player's row, a color pick, the glyph's box) as
## a dark well on the field or a ledger line in the book; the ring inside.
static func dress_row(row: Button) -> void:
	var kind: GDScript = WellBox if pieces() else LedgerBox
	for state in ["normal", "hover", "pressed", "disabled"]:
		var box: StyleBox = kind.new()
		box.set("state", "normal" if state == "disabled" else state)
		box.set_content_margin_all(4)
		row.add_theme_stylebox_override(state, box)
	var held: StyleBox = kind.new()
	held.set("state", "pressed")
	held.set_content_margin_all(4)
	row.add_theme_stylebox_override("hover_pressed", held)
	row.add_theme_stylebox_override("focus", focus_ring(true))
	for key in ["font_color", "font_hover_color", "font_focus_color"]:
		row.add_theme_color_override(key, ink())
	for key in ["font_pressed_color", "font_hover_pressed_color"]:
		row.add_theme_color_override(key, GOLD if pieces() else RUBRIC)
	plain(row)


## No seat, shadow or outline behind [param control]'s letters (no doubled text).
static func plain(control: Control) -> void:
	control.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	control.add_theme_constant_override("shadow_offset_x", 0)
	control.add_theme_constant_override("shadow_offset_y", 0)
	control.add_theme_constant_override("shadow_outline_size", 0)


# =========================================================== the words ==

## THE QUEST SCROLL behind a heading, at [constant SCROLL_SCALE].
class ScrollBox extends StyleBox:
	func _draw(ci: RID, rect: Rect2) -> void:
		var tex := GameSkin.texture(ProfileLook.SCROLL)
		if tex == null: return
		var k := ProfileLook.SCROLL_SCALE
		RenderingServer.canvas_item_add_set_transform(ci, Transform2D(0.0, Vector2(k, k), 0.0, rect.position))
		RenderingServer.canvas_item_add_nine_patch(ci, Rect2(Vector2.ZERO, rect.size / k), ProfileLook.SCROLL_REGION,
			tex.get_rid(), Vector2(22, 30), Vector2(22, 28), RenderingServer.NINE_PATCH_STRETCH,
			RenderingServer.NINE_PATCH_STRETCH, true, Color.WHITE)
		RenderingServer.canvas_item_add_set_transform(ci, Transform2D.IDENTITY)


static func scroll_band() -> StyleBox:
	var band := ScrollBox.new()
	band.content_margin_left = 34
	band.content_margin_right = 34
	band.content_margin_top = 21
	band.content_margin_bottom = 19
	return band


## [param label] as a heading: on the quest scroll in dark ink (at least
## [param least] wide), or red ink in the book; the hand-lettered face.
static func heading(label: Label, least := 280.0) -> void:
	var face := hand_face()
	if face != null: label.add_theme_font_override("font", face)
	label.add_theme_color_override("font_color", heading_ink())
	plain(label)
	if not pieces(): return
	label.add_theme_stylebox_override("normal", scroll_band())
	label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	label.clip_text = false
	label.custom_minimum_size.x = maxf(label.custom_minimum_size.x, least)


## A HEADING NO WIDER THAN ITS WINDOW (bug campaign 2026-12-22, bui-4). A
## heading is one line as wide as its words, and a window is as wide as its
## widest line: a long player's name made the Inkwells, a player's page, the
## Rename question and the "Delete …?" question wider than an upright canvas,
## their buttons off the screen. Where [param label]'s words (with the
## scroll's rolls) are wider than [param most], it says as many of their
## first letters as fit and [constant CUT]; where they fit it says them
## whole, as [method heading] made it. Asked again whenever the window's
## width changes: the whole words are kept on the label.
##
## Cut here, not by the label's own ellipsis: the 1997 title face has no
## "…" to draw (its buttons' "Add player…" show none), and a name cut with
## nothing after it reads as another name.
static func cap_heading(label: Label, most: float) -> void:
	if label == null: return
	if not label.has_meta(&"look_least"): label.set_meta(&"look_least", label.custom_minimum_size.x)
	# The words whole: what the label says, unless it says what was cut here.
	if not label.has_meta(&"look_cut") or String(label.get_meta(&"look_cut")) != label.text:
		label.set_meta(&"look_words", label.text)
	var words := String(label.get_meta(&"look_words"))
	var said := words
	if most > 0.0 and heading_width(label, words) > most:
		var keep := words.length()
		while keep > 1:
			keep -= 1
			said = words.left(keep).strip_edges(false, true) + CUT
			if heading_width(label, said) <= most: break
	label.text = said
	label.set_meta(&"look_cut", said)
	var least := float(label.get_meta(&"look_least"))
	label.custom_minimum_size.x = minf(least, most) if most > 0.0 else least


## What follows a heading's words cut short ([method cap_heading]).
const CUT := "..."


## How wide [param words] stand in [param label]'s face, its ground's
## margins (the scroll's rolls) with them.
static func heading_width(label: Label, words: String) -> float:
	var font := label.get_theme_font("font")
	var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
	return ceilf(wide + label.get_theme_stylebox("normal").get_minimum_size().x)


## A rule under a heading: a gold hairline on the field; the book's red and
## blue ink with a lozenge and a blot.
class Rule extends Control:
	func _init() -> void:
		name = "LookRule"
		custom_minimum_size = Vector2(0, 12)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var ci := get_canvas_item()
		var y := size.y * 0.5
		var w := size.x
		if ProfileLook.pieces():
			ProfileLook._line(ci, Vector2(w * 0.08, y), Vector2(w * 0.92, y), Color(ProfileLook.GOLD, 0.55))
			return
		ProfileLook._line(ci, Vector2(w * 0.06, y - 1.5), Vector2(w * 0.94, y - 1.5), Color(ProfileLook.RUBRIC, 0.85), 1.6)
		ProfileLook._line(ci, Vector2(w * 0.10, y + 2.0), Vector2(w * 0.90, y + 2.0), Color(ProfileLook.BLUE_INK, 0.6))
		var c := Vector2(w * 0.5, y)
		ProfileLook._poly(ci, PackedVector2Array([c + Vector2(0, -5), c + Vector2(6, 0), c + Vector2(0, 5), c + Vector2(-6, 0)]),
			ProfileLook.RUBRIC)
		ProfileLook._blot(ci, Vector2(w * 0.94 + 7.0, y + 1.0), 3.4, Color(ProfileLook.IRON_GALL, 0.8), 2)


static func rule() -> Control:
	return Rule.new()


## The gifts' line ("While you were away"): a dark well with a gold rim on
## the field, a cream slip in blue ink in the book.
static func gift_style() -> StyleBox:
	var slip: StyleBoxFlat
	if pieces():
		slip = _flat(Color(0, 0, 0, 0.40), 3, 1, Color(GOLD, 0.5))
	else:
		slip = _flat(Color8(250, 243, 222), 2, 1, Color(SEPIA, 0.6))
		slip.shadow_size = 3
		slip.shadow_color = Color(0, 0, 0, 0.25)
		slip.shadow_offset = Vector2(1, 2)
	slip.set_content_margin_all(8)
	return slip


static func gift_ink() -> Color:
	return GOLD if pieces() else BLUE_INK


## [param color]'s gold plaque of the deck builder's sheet (the top row,
## columns [constant MANA_COLUMNS]), or null without the 1997 pieces.
static func mana_plaque(color: String) -> Texture2D:
	if not pieces() or not MANA_COLUMNS.has(color): return null
	var sheet := GameSkin.texture(MANA_PLAQUES)
	if sheet == null or sheet.get_width() < MANA_COLUMNS.size() * MANA_CELL.x or sheet.get_height() < MANA_CELL.y: return null
	var rect := mana_region(color)
	return GameSkin.texture_of(GameSkin.cut(sheet, rect), rect.size)


## [param color]'s cell of the plaques' sheet, in drawn units.
static func mana_region(color: String) -> Rect2i:
	return Rect2i(MANA_COLUMNS.find(color) * MANA_CELL.x, 0, MANA_CELL.x, MANA_CELL.y)


## THE CHRONICLER: the wise man in his study, framed, at the head of a
## player's page; null without the 1997 pieces.
static func chronicler() -> Control:
	var art := GameSkin.texture(CHRONICLER)
	if art == null or not pieces(): return null
	var frame := PanelContainer.new()
	frame.name = "Chronicler"
	var rim := _flat(Color(0, 0, 0, 1), 2, 2, Color(GOLD, 0.7))
	rim.set_content_margin_all(2)
	frame.add_theme_stylebox_override("panel", rim)
	var picture := TextureRect.new()
	picture.texture = art
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.custom_minimum_size = CHRONICLER_SIZE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(picture)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return frame


## A popup of [method UiChrome.action_popup] over one of these windows,
## dressed: the ground, its heading, its words and its buttons.
static func dress_popup(veil: Control) -> Control:
	if veil == null: return veil
	for node in veil.get_children():
		if node is PanelContainer:
			(node as PanelContainer).add_theme_stylebox_override("panel", panel_style(18.0))
			var first := true
			# The title no wider than the popup (bui-4): a long name in it is cut.
			var room := (node as PanelContainer).custom_minimum_size.x - 36.0
			for label in node.find_children("*", "Label", true, false):
				if first:
					heading(label as Label, minf(200.0, room) if room > 0.0 else 200.0)
					if room > 0.0: cap_heading(label as Label, room)
					first = false
				else:
					(label as Label).add_theme_color_override("font_color", ink())
					plain(label as Label)
			for each in node.find_children("*", "Button", true, false):
				dress_button(each as Button)
	return veil


## A text field (a player's name): a dark well with a gold rim on the
## field, a light inset in the book; lit by the look's ring when it has the
## keys.
static func dress_field(field: LineEdit) -> void:
	var well := _flat(Color(0, 0, 0, 0.5), 3, 1, Color(GOLD, 0.5)) if pieces() \
		else _flat(Color(1, 0.98, 0.92, 0.75), 3, 1, Color(SEPIA, 0.7))
	well.set_content_margin_all(6)
	field.add_theme_stylebox_override("normal", well)
	var lit := _flat(Color(0, 0, 0, 0), 3, 2, GLASS if pieces() else BLUE_INK, false)
	lit.set_expand_margin_all(2)
	field.add_theme_stylebox_override("focus", lit)
	field.add_theme_color_override("font_color", ink())
	field.add_theme_color_override("font_placeholder_color", Color(quiet(), 0.8))
	field.add_theme_color_override("caret_color", ink())


## A list of games on a player's page.
static func dress_list(list: ItemList) -> void:
	var box := _flat(Color(0, 0, 0, 0.45), 4, 1, Color(GOLD, 0.35)) if pieces() \
		else _flat(Color(1, 1, 1, 0.18), 3, 1, Color(SEPIA, 0.55))
	box.set_content_margin_all(6)
	list.add_theme_stylebox_override("panel", box)
	for key in ["font_color", "font_hovered_color", "font_selected_color", "font_hovered_selected_color"]:
		list.add_theme_color_override(key, ink())
	list.add_theme_color_override("guide_color", Color(GOLD, 0.22) if pieces() else Color(SEPIA, 0.35))
	list.add_theme_stylebox_override("hovered", _flat(Color(1, 0.85, 0.6, 0.08) if pieces() else Color(0.55, 0.38, 0.15, 0.14), 2))
	list.add_theme_stylebox_override("focus", focus_ring(true))


## The record ([DuelRecordView]) on a player's page: its wells, and in the
## book its lettering in black and red ink (the view's own inks are light,
## for a dark ground); the headings in the hand-lettered face.
static func dress_record(view: Control) -> void:
	var map := [] if pieces() else [[DuelRecordView.LIGHT, IRON_GALL], [DuelRecordView.DIM, SEPIA], [DuelRecordView.GOLD, RUBRIC]]
	for node in view.find_children("*", "Label", true, false):
		var label := node as Label
		var now := label.get_theme_color("font_color")
		for pair in map:
			if now.is_equal_approx(pair[0]):
				label.add_theme_color_override("font_color", pair[1])
				break
		if label.get_theme_font_size("font_size") >= 19:
			var face := hand_face()
			if face != null: label.add_theme_font_override("font", face)
			label.add_theme_color_override("font_color", title_ink())
	for node in view.find_children("*", "PanelContainer", true, false):
		var well := node as PanelContainer
		if well.get_parent() is BoxContainer and well.get_child_count() > 0 and well.get_child(0) is VBoxContainer:
			var box := _flat(Color(0, 0, 0, 0.45), 4, 1, Color(GOLD, 0.35)) if pieces() \
				else _flat(Color(0.55, 0.40, 0.20, 0.10), 3, 1, Color(SEPIA, 0.55))
			box.set_content_margin_all(10)
			well.add_theme_stylebox_override("panel", box)
	for node in view.find_children("*", "Button", true, false): dress_button(node as Button)


# ============================================================ the stage ==

## The stage's veil under a reveal or a booster.
static func veil_color() -> Color:
	return Color(0.03, 0.02, 0.02, 0.90) if pieces() else Color(0.11, 0.055, 0.035, 0.94)


## The words on the stage's plates.
static func stage_ink() -> Color:
	return InkDrawing.STAGE_INK if pieces() else IRON_GALL


## A rarity's ink on the stage's plates.
static func rarity_ink(rarity: String) -> Color:
	if pieces(): return InkDrawing.RARITY_INK.get(rarity, InkDrawing.STAGE_INK)
	return {"common": Color8(70, 64, 58), "uncommon": Color8(52, 74, 118), "rare": Color8(150, 96, 14),
		"special": Color8(150, 96, 14)}.get(rarity, IRON_GALL)


## A calm plate under a stage's words: dark with a gold hairline on the
## field (the heading's: the quest scroll), a parchment slip in the book.
static func plate_style(for_heading := false) -> StyleBox:
	if pieces():
		if for_heading: return ScrollBox.new()
		return _flat(Color(0.03, 0.02, 0.02, 0.92), 5, 1, Color(GOLD, 0.55))
	var slip := _flat(PARCH, 3, 1, Color(SEPIA, 0.8))
	slip.shadow_size = 6
	slip.shadow_color = Color(0, 0, 0, 0.5)
	slip.shadow_offset = Vector2(0, 3)
	return slip


## [param plate] in the look: its style and its room round the letters.
static func dress_plate(plate: Control, for_heading := false) -> void:
	plate.set("style", plate_style(for_heading))
	plate.set("margin", plate_margin(for_heading))


## The quieter words on the stage's plates (what is left, the mix).
static func stage_quiet() -> Color:
	return InkDrawing.STAGE_INK.darkened(0.15) if pieces() else SEPIA


## How far a heading's plate reaches past its letters (the scroll needs room
## for its rolls).
static func plate_margin(for_heading := false) -> Vector2:
	return Vector2(38, 14) if for_heading and pieces() else InkDrawing.Plate.MARGIN


## A stage's heading: on the scroll lower and smaller (the scroll needs room
## above the card), red ink in the book.
static func stage_heading(label: Label) -> void:
	label.add_theme_color_override("font_color", heading_ink())
	if pieces():
		label.offset_top = 20
		label.add_theme_font_size_override("font_size", 26)


## THE STAGE'S FRAME round the screen, over the veil: the field's own dark
## ground with a gold hairline; the book's leather with its tooling line
## and four brass corners.
class StageFrame extends Control:
	func _init() -> void:
		name = "LookFrame"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		var ci := get_canvas_item()
		var rect := Rect2(Vector2.ZERO, size)
		if ProfileLook.pieces():
			var tex := GameSkin.texture(ProfileLook.FIELD)
			if tex != null: ProfileLook.cover(ci, rect, tex, Color(0.55, 0.55, 0.55, 0.85))
			ProfileLook.vignette(ci, rect, 160.0, Color(0, 0, 0, 0.6))
			ProfileLook._ring(ci, rect.grow(-6.0), Color(ProfileLook.GOLD, 0.5), 1)
			return
		ProfileLook._grain(ci, rect, "leather", Color(0, 0, 0, 0.16))
		ProfileLook.vignette(ci, rect, 160.0, Color(0, 0, 0, 0.55))
		ProfileLook._ring(ci, rect.grow(-16.0), Color(ProfileLook.BRASS_LIGHT, 0.45), 1, 4)
		ProfileLook._brass_corner(ci, rect.position, Vector2(1, 1), 46.0)
		ProfileLook._brass_corner(ci, Vector2(rect.end.x, rect.position.y), Vector2(-1, 1), 46.0)
		ProfileLook._brass_corner(ci, Vector2(rect.position.x, rect.end.y), Vector2(1, -1), 46.0)
		ProfileLook._brass_corner(ci, rect.end, Vector2(-1, -1), 46.0)


## A stage dressed: its veil (its first child) in the look's dark, the
## frame over it.
static func dress_stage(stage: Control) -> void:
	var veil := stage.get_child(0) as ColorRect
	if veil != null: veil.color = veil_color()
	var frame := StageFrame.new()
	stage.add_child(frame)
	stage.move_child(frame, 1)


# ========================================================== the wall ==

## The laboratory wall's frame line: the field's gold hairline, the book's ink.
static func wall_frame() -> Color:
	return Color(GOLD, 0.5) if pieces() else Color(IRON_GALL, 0.85)
