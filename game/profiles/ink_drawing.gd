class_name InkDrawing
extends RefCounted
## [QoL] ARCANE INK'S DRAWN PIECES (campaign 2026-12-20, iui; the owner's
## picks of the PHASE 1 pictures): the inkwell, the ink's swirl, the rare's
## sunburst and sparks, the large card that turns over, the booster's
## wrapper, the "New" seal and the watercolor flood of a rare. Drawn in the
## game's own pieces — the duel's large card ([CardPreview]) and its back,
## the 1997 mana symbols ([ManaIcons]), the title face — with plain
## lettering (no doubled text). Each piece is posed by its screen
## ([InkReveal], [InkBooster], [InkwellsWindow]); none animates by itself.

## The five inks in the color wheel's order, the words for them.
const COLORS: Array[String] = ["W", "U", "B", "R", "G"]
const WORDS := {"W": "white", "U": "blue", "B": "black", "R": "red", "G": "green"}
## Deep ink per color, the lit surface of it, and the glow it throws on a
## dark stage.
const INK := {
	"W": Color8(226, 206, 150), "U": Color8(34, 84, 172), "B": Color8(46, 32, 58),
	"R": Color8(170, 32, 26), "G": Color8(28, 112, 52)}
const SHEEN := {
	"W": Color8(255, 246, 214), "U": Color8(112, 170, 240), "B": Color8(150, 120, 178),
	"R": Color8(246, 104, 72), "G": Color8(118, 200, 120)}
const GLOW := {
	"W": Color8(255, 236, 170), "U": Color8(90, 150, 255), "B": Color8(170, 110, 220),
	"R": Color8(255, 96, 50), "G": Color8(110, 230, 120)}
const PARCHMENT := Color8(240, 228, 200)
## Light lettering on the dark stage.
const STAGE_INK := Color8(240, 228, 200)
## A rarity's ink: the set symbol's own ([constant GameSkin.SET_SYMBOL_INK]).
const RARITY_INK := {"common": Color8(236, 236, 236), "uncommon": Color8(184, 198, 222),
	"rare": Color8(240, 192, 80), "special": Color8(240, 192, 80)}
const RARITY_WORDS := {"common": "Common", "uncommon": "Uncommon", "rare": "Rare", "special": "Rare"}
## The sunburst's gold.
const GOLD := Color8(255, 210, 110)
## THE DUEL'S LARGE CARD, made by its path, and its size (CardPreview.SIZE,
## pinned by test_c1220i_hink_title.gd): named, it would compile the duel
## screen with the title through the Players window (hink-1, the hwhole-1
## ruling: the title compiles no screen).
const CARD_PREVIEW := "res://game/duel/card_preview.gd"
const CARD_SIZE := Vector2(300, 428)


## Whether [param rarity] has the rare's flourish ("special" sits with the
## rares, [method ArcaneInk.rarity_of]).
static func is_rare(rarity: String) -> bool:
	return rarity == "rare" or rarity == "special"


## The ink a card's flood is drawn in: its first color in the wheel's
## order, else [param fallback] (a land, an artifact).
static func card_ink(card_name: String, fallback: String) -> String:
	if CardRegistry.has_card(card_name):
		var mask := CardRegistry.get_card(card_name).color_mask()
		for color in COLORS:
			if mask & int(ArcaneInk.COLOR_BITS[color]): return color
	return fallback


## Plain lettering: no seat, no shadow, no outline (no doubled text) — the
## body face, or the 1997 title face.
static func words(text: String, size: int, color: Color, title := false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 0)
	label.add_theme_constant_override("outline_size", 0)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	var face := GameSkin.font("font_title") if title else GameSkin.font("font_body")
	if face != null: label.add_theme_font_override("font", face)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## A font to draw with: [param title]'s face, the body's, the engine's.
static func face(title := false) -> Font:
	var found := GameSkin.font("font_title") if title else null
	if found == null: found = GameSkin.font("font_body")
	return found if found != null else ThemeDB.fallback_font


## A soft round glow of [param color] centered on [param at], [param radius] wide.
static func glow(color: Color, at: Vector2, radius: float) -> TextureRect:
	var gradient := Gradient.new()
	gradient.set_color(0, color)
	gradient.set_color(1, Color(color.r, color.g, color.b, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 128
	var rect := TextureRect.new()
	rect.texture = tex
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place_glow(rect, at, radius)
	return rect


static func place_glow(rect: Control, at: Vector2, radius: float) -> void:
	rect.size = Vector2(radius, radius) * 2.0
	rect.position = at - Vector2(radius, radius)


static func ellipse(center: Vector2, radii: Vector2, points := 40) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points + 1:
		var a := TAU * i / points
		out.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	return out


## The 1997 mana symbol of [param letter], drawn into [param rect] on
## [param canvas]; a disc in its color with the letter when there is no
## sheet (no skin).
static func draw_symbol(canvas: CanvasItem, letter: String, rect: Rect2, dim := false) -> void:
	var sym := ManaIcons.symbol(letter)
	var tint := Color(0.55, 0.55, 0.55) if dim else Color.WHITE
	if sym != null:
		canvas.draw_texture_rect(sym, rect, false, tint)
		return
	var at := rect.get_center()
	var r := minf(rect.size.x, rect.size.y) * 0.5
	canvas.draw_circle(at, r, (ManaIcons.INK[int(ArcaneInk.COLOR_BITS[letter])] as Color) * tint)
	var font := face()
	var size := maxi(8, int(r * 1.3))
	var width := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	canvas.draw_string(font, at + Vector2(-width * 0.5, size * 0.36), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
		Color8(28, 24, 26))


# ------------------------------------------------------------ the well --

## AN INKWELL: a glass bottle of one color's ink, as high as [member level]
## (0..1), the 1997 symbol on a parchment roundel. [member dim] for a well
## too low to spend; [member lit] glows.
class Well extends Control:
	var letter := "R"
	var level := 0.5
	var lit := false
	var dim := false
	var symbol_scale := 1.0

	func _init(p_letter := "R", p_level := 0.5) -> void:
		letter = p_letter
		level = p_level
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(80, 90)

	## The bottle's outline in a box [param w] wide, [param h] tall: a short
	## neck, round shoulders, near-straight sides, a rounded foot.
	static func outline(w: float, h: float) -> PackedVector2Array:
		var cx := w * 0.5
		var neck := w * 0.15
		var side := w * 0.42
		var pts := PackedVector2Array()
		pts.append(Vector2(cx - neck, h * 0.08))
		pts.append(Vector2(cx + neck, h * 0.08))
		for i in 9:
			var t := float(i) / 8.0
			pts.append(Vector2(cx + lerpf(neck, side, sin(t * PI * 0.5)), lerpf(h * 0.22, h * 0.40, 1.0 - cos(t * PI * 0.5))))
		pts.append(Vector2(cx + side * 1.02, h * 0.80))
		for i in 7:
			var a := float(i) / 6.0 * PI * 0.5
			pts.append(Vector2(cx + side * 0.80 + cos(a) * side * 0.22, h * 0.80 + sin(a) * h * 0.14))
		for i in 7:
			var a := PI * 0.5 + float(i) / 6.0 * PI * 0.5
			pts.append(Vector2(cx - side * 0.80 + cos(a) * side * 0.22, h * 0.80 + sin(a) * h * 0.14))
		pts.append(Vector2(cx - side * 1.02, h * 0.80))
		for i in 9:
			var t := 1.0 - float(i) / 8.0
			pts.append(Vector2(cx - lerpf(neck, side, sin(t * PI * 0.5)), lerpf(h * 0.22, h * 0.40, 1.0 - cos(t * PI * 0.5))))
		return pts

	func _draw() -> void:
		var h := size.y
		var w := minf(size.x, h * 0.86)
		draw_set_transform(Vector2((size.x - w) * 0.5, 0), 0.0, Vector2.ONE)
		var cx := w * 0.5
		var ink: Color = InkDrawing.INK[letter]
		var sheen: Color = InkDrawing.SHEEN[letter]
		var light: Color = InkDrawing.GLOW[letter]
		draw_colored_polygon(InkDrawing.ellipse(Vector2(cx, h * 0.95), Vector2(w * 0.44, h * 0.04)), Color(0, 0, 0, 0.40))
		if lit:
			draw_colored_polygon(InkDrawing.ellipse(Vector2(cx, h * 0.55), Vector2(w * 0.64, h * 0.54)),
				Color(light.r, light.g, light.b, 0.22))
		var body := outline(w, h)
		draw_colored_polygon(body, Color(0.26, 0.26, 0.30, 0.92) if not dim else Color(0.20, 0.20, 0.22, 0.92))
		var top_y := lerpf(h * 0.92, h * 0.34, clampf(level, 0.0, 1.0))
		var below := PackedVector2Array([Vector2(-10, top_y), Vector2(w + 10, top_y), Vector2(w + 10, h + 10), Vector2(-10, h + 10)])
		var inked := Geometry2D.intersect_polygons(body, below)
		for poly in inked:
			draw_colored_polygon(poly, ink.darkened(0.10) if not dim else ink.darkened(0.55))
		if level > 0.02:
			var span := 0.0
			for poly in inked:
				for p in poly:
					if absf(p.y - top_y) < 1.5: span = maxf(span, absf(p.x - cx))
			if span > 2.0:
				draw_colored_polygon(InkDrawing.ellipse(Vector2(cx, top_y), Vector2(span, maxf(2.0, span * 0.14))),
					sheen if not dim else sheen.darkened(0.5))
		var streak := PackedVector2Array()
		for i in 8: streak.append(Vector2(cx - w * 0.34, lerpf(h * 0.44, h * 0.82, float(i) / 7.0)))
		draw_polyline(streak, Color(1, 1, 1, 0.28), 3.0, true)
		draw_line(Vector2(cx - w * 0.22, h * 0.31), Vector2(cx - w * 0.30, h * 0.37), Color(1, 1, 1, 0.45), 2.5, true)
		var ring := body.duplicate()
		ring.append(body[0])
		draw_polyline(ring, Color(0.03, 0.03, 0.03, 0.95), 2.0, true)
		var lip := Color8(184, 148, 76) if not dim else Color8(110, 92, 60)
		draw_colored_polygon(InkDrawing.ellipse(Vector2(cx, h * 0.08), Vector2(w * 0.20, h * 0.045)), lip)
		draw_colored_polygon(InkDrawing.ellipse(Vector2(cx, h * 0.08), Vector2(w * 0.13, h * 0.026)), ink.darkened(0.5))
		draw_polyline(InkDrawing.ellipse(Vector2(cx, h * 0.08), Vector2(w * 0.20, h * 0.045)), Color(0.18, 0.12, 0.04), 1.5, true)
		var r := minf(w, h) * 0.15 * symbol_scale
		var at := Vector2(cx, h * 0.64)
		draw_circle(at, r + 3.0, Color8(60, 44, 24))
		draw_circle(at, r + 1.5, InkDrawing.PARCHMENT if not dim else InkDrawing.PARCHMENT.darkened(0.45))
		InkDrawing.draw_symbol(self, letter, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), dim)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ----------------------------------------------------------- the swirl --

## INK CURLING IN THE AIR round [member center]: strands on a spiral turned
## by [member phase] (0..1 a turn), fading along their length, with drops.
class Swirl extends Control:
	var color := Color.RED
	var light := Color.WHITE
	var center := Vector2.ZERO
	var radius := 160.0
	var phase := 0.0
	var strength := 1.0
	var strands := 7

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		if strength <= 0.01: return
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for s in strands:
			var base := TAU * s / strands + phase * TAU
			var reach := radius * rng.randf_range(0.7, 1.15)
			var width := rng.randf_range(8.0, 16.0) * strength
			var prev := Vector2.ZERO
			for i in 28:
				var t := float(i) / 27.0
				var a := base + t * 2.4
				var r := reach * (0.25 + t * 0.85)
				var p := center + Vector2(cos(a) * r, sin(a) * r * 0.55) + Vector2(0, -t * radius * 0.35)
				if i > 0:
					var c := color.lerp(light, t * 0.6)
					c.a = 0.85 * (1.0 - t) * strength
					draw_line(prev, p, c, maxf(1.0, width * (1.0 - t * 0.8)), true)
				prev = p
			var da := base + 2.6
			var drop := center + Vector2(cos(da) * reach * 1.25, sin(da) * reach * 0.69) + Vector2(0, -radius * 0.45)
			draw_circle(drop, rng.randf_range(2.0, 4.5) * strength, Color(light, 0.7 * strength))
		draw_colored_polygon(InkDrawing.ellipse(center, Vector2(radius * 1.1, radius * 0.6)), Color(color, 0.14 * strength))


# ------------------------------------------------------ rays and sparks --

## THE RARE'S SUNBURST: soft gold wedges turned by [member turn], and sparks.
class Rays extends Control:
	var color := InkDrawing.GOLD
	var center := Vector2.ZERO
	var radius := 420.0
	var turn := 0.0
	var strength := 1.0
	var count := 18

	func _init() -> void:
		name = "Rays"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		if strength <= 0.01: return
		var inner := Color(color, 0.34 * strength)
		var outer := Color(color, 0.0)
		for i in count:
			var a := TAU * i / count + turn
			var half := PI / count * 0.42
			draw_polygon(PackedVector2Array([center, center + Vector2(cos(a - half), sin(a - half)) * radius,
				center + Vector2(cos(a + half), sin(a + half)) * radius]), PackedColorArray([inner, outer, outer]))
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		for i in 14:
			var a := rng.randf() * TAU + turn * 0.5
			var p := center + Vector2(cos(a), sin(a)) * rng.randf_range(radius * 0.35, radius * 0.85)
			var s := rng.randf_range(4.0, 11.0) * strength
			var c := Color(1.0, 0.95, 0.80, 0.9 * strength)
			draw_line(p - Vector2(s, 0), p + Vector2(s, 0), c, 1.6, true)
			draw_line(p - Vector2(0, s), p + Vector2(0, s), c, 1.6, true)
			draw_circle(p, 1.8, c)


## A burst of sparks flying out to [member reach] (0..1) — a turn's flourish.
class Sparks extends Control:
	var color := Color.WHITE
	var center := Vector2.ZERO
	var radius := 200.0
	var reach := 1.0
	var count := 22

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		if reach <= 0.0 or reach >= 1.0: return
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		for i in count:
			var a := rng.randf() * TAU
			var r := rng.randf_range(radius * 0.5, radius) * reach
			var p := center + Vector2(cos(a), sin(a)) * r
			var tail := center + Vector2(cos(a), sin(a)) * maxf(0.0, r - rng.randf_range(12, 30))
			var c := Color(color, rng.randf_range(0.5, 0.95) * (1.0 - reach))
			draw_line(tail, p, c, 2.0, true)
			draw_circle(p, 2.2, c)


# -------------------------------------------------------- a card turning --

## A LARGE CARD THAT TURNS OVER ([CardPreview], its back and its face):
## [method set_turn] 0 the back, 1 the face, a narrow card between. The
## face may be a [Flood] (a rare's): set it with [method use_face].
class CardTurn extends Control:
	var card_name := ""
	var pivot: Control
	var face: Control
	## The back: a [CardPreview] ([constant InkDrawing.CARD_PREVIEW]).
	var back: Control

	func _init(p_name: String) -> void:
		card_name = p_name
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = InkDrawing.CARD_SIZE
		pivot_offset = InkDrawing.CARD_SIZE * 0.5
		pivot = Control.new()
		pivot.name = "Pivot"
		pivot.size = InkDrawing.CARD_SIZE
		pivot.pivot_offset = InkDrawing.CARD_SIZE * 0.5
		pivot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(pivot)
		back = InkDrawing.large_card()
		pivot.add_child(back)

	func _ready() -> void:
		back.call("show_back")
		if face == null:
			var preview := InkDrawing.large_card()
			pivot.add_child(preview)
			pivot.move_child(preview, 0)
			face = preview
			if CardRegistry.has_card(card_name):
				preview.call("show_card", CardInstance.new(CardRegistry.get_card(card_name), -1, 0))
		InkDrawing.quiet(self)

	## [param control] (a [Flood]) as the face, before the card is in the tree.
	func use_face(control: Control) -> void:
		face = control
		pivot.add_child(control)
		pivot.move_child(control, 0)

	func set_turn(t: float) -> void:
		var lift := 1.0 + sin(clampf(t, 0.0, 1.0) * PI) * 0.06
		back.visible = t < 0.5
		if face != null: face.visible = t >= 0.5
		var squeeze := 1.0 - t * 2.0 if t < 0.5 else (t - 0.5) * 2.0
		pivot.scale = Vector2(maxf(0.02, squeeze), lift)

	## Centered on [param at] at [param card_scale].
	func place(at: Vector2, card_scale: float) -> void:
		scale = Vector2(card_scale, card_scale)
		position = at - InkDrawing.CARD_SIZE * 0.5


## The duel's large card ([constant CARD_PREVIEW]), docked: drawn at its
## screen's own level.
static func large_card() -> Control:
	var card := (load(CARD_PREVIEW) as GDScript).new() as Control
	card.set("docked", true)
	return card


## Nothing under [param node] takes the mouse or keeps a tooltip.
static func quiet(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		(node as Control).tooltip_text = ""
	for child in node.get_children(): quiet(child)


# ----------------------------------------------------------- the flood --

const FLOOD_SHADER := """
shader_type canvas_item;
uniform vec4 ink : source_color = vec4(0.6, 0.1, 0.1, 1.0);
uniform float wash : hint_range(0.0, 1.3) = 0.0;
uniform vec4 paper : source_color = vec4(0.93, 0.88, 0.76, 1.0);
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) { float v = 0.0; float a = 0.5; for (int k = 0; k < 4; k++) { v += a * noise(p); p *= 2.03; a *= 0.5; } return v; }
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float lum = dot(c.rgb, vec3(0.30, 0.59, 0.11));
	float n = fbm(UV * vec2(7.0, 9.0));
	vec3 sketch = mix(paper.rgb, ink.rgb * 0.62, smoothstep(0.78, 0.18, lum));
	float d = distance(UV, vec2(0.5, 0.42)) * 1.35 + (n - 0.5) * 0.42;
	float inside = smoothstep(wash, wash - 0.07, d);
	float tide = smoothstep(wash - 0.12, wash - 0.035, d) * smoothstep(wash + 0.01, wash - 0.035, d);
	vec3 col = mix(sketch, c.rgb, inside);
	col = mix(col, ink.rgb * 0.45, tide * 0.6 * step(wash, 1.25));
	COLOR = vec4(col, c.a);
}
"""

## The flood's shader, one for every rare: a new one each time was compiled
## each time. The game's own thread only.
static var _flood_code: Shader = null


static func flood_shader() -> Shader:
	if _flood_code == null:
		_flood_code = Shader.new()
		_flood_code.code = FLOOD_SHADER
	return _flood_code


## A RARE'S FLOOD DRAWN ONCE BEFORE A RARE NEEDS IT (smoothness campaign
## 2026-12-22): the graphics driver compiles what it draws the first time it
## draws it, and the session's first rare stood still twice for it — as its
## card began to rise and, a tenth of a second, as it turned its face. One
## card's flood is drawn whole here, a few points large and all but clear, a
## moment after the Inkwells open, while nothing but the counter moves; once
## a session.
class FloodWarm extends Control:
	const WAIT := 8
	const SHOWN := 4
	## Drawn already, this session.
	static var done := false
	var _frame := 0

	func _init() -> void:
		name = "FloodWarm"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		scale = Vector2(0.01, 0.01)
		modulate.a = 0.012   # the canvas leaves out what is clearer than this

	func _process(_delta: float) -> void:
		_frame += 1
		if _frame == WAIT:
			done = true
			add_child(InkDrawing.Flood.new("Forest", InkDrawing.INK["G"], false))
		elif _frame >= WAIT + SHOWN:
			queue_free()


## THE RARE'S WATERCOLOR FLOOD (the owner: "A, with B's flood for rares"):
## the card's face drawn as an ink sketch in its color, its colors flooding
## in from the middle with a tide line — [method set_wash] 0 the sketch,
## 1 the card. FULL: the face in a viewport of its own through
## [constant FLOOD_SHADER]. LIGHT (the Quest, the browser, the handhelds):
## the face under a wash of its ink that clears from the middle — no
## offscreen picture, no shader.
class Flood extends Control:
	var card_name := ""
	var ink := Color.RED
	var light := false
	## The face: a [CardPreview] ([constant InkDrawing.CARD_PREVIEW]).
	var preview: Control
	var _material: ShaderMaterial
	var _veil: ColorRect

	func _init(p_name: String, p_ink: Color, p_light: bool) -> void:
		name = "Flood"
		card_name = p_name
		ink = p_ink
		light = p_light
		size = InkDrawing.CARD_SIZE
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview = InkDrawing.large_card()
		if light:
			add_child(preview)
			_veil = ColorRect.new()
			_veil.size = InkDrawing.CARD_SIZE
			_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_veil.color = Color(ink.lerp(InkDrawing.PARCHMENT, 0.35), 0.9)
			add_child(_veil)
			return
		var viewport := SubViewport.new()
		viewport.size = Vector2i(InkDrawing.CARD_SIZE)
		viewport.transparent_bg = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(viewport)
		viewport.add_child(preview)
		var picture := TextureRect.new()
		picture.texture = viewport.get_texture()
		picture.size = InkDrawing.CARD_SIZE
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_material = ShaderMaterial.new()
		_material.shader = InkDrawing.flood_shader()
		_material.set_shader_parameter("ink", ink)
		picture.material = _material
		add_child(picture)

	func _ready() -> void:
		if CardRegistry.has_card(card_name):
			preview.call("show_card", CardInstance.new(CardRegistry.get_card(card_name), -1, 0))
		InkDrawing.quiet(self)

	func set_wash(t: float) -> void:
		var w := clampf(t, 0.0, 1.0)
		if _material != null:
			_material.set_shader_parameter("wash", w * 1.3)
		elif _veil != null:
			_veil.color.a = 0.9 * (1.0 - w)


# ------------------------------------------------------- the booster --

## A BOOSTER'S WRAPPER in the inks it was bought with: crimped ends, bands
## of the mix's colors, a wax seal of their dots, "15 cards" on a parchment
## label; [member tear] 0 sealed, 1 the top strip torn off and flown, the
## cards' tops showing ([member peek]).
class PackWrap extends Control:
	var mix := {}
	var tear := 0.0
	var peek := 0.0

	func _init(p_mix := {}) -> void:
		name = "Pack"
		mix = p_mix
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2(240, 360)
		pivot_offset = size * 0.5

	func _colors() -> Array:
		var out := []
		for l in InkDrawing.COLORS:
			if int(mix.get(l, 0)) > 0: out.append([l, int(mix[l])])
		if out.is_empty(): out.append(["W", 1])
		return out

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var cols := _colors()
		var total := 0
		for c in cols: total += int(c[1])
		var strip := h * 0.13
		var body_top := strip if tear > 0.0 else 0.0
		draw_colored_polygon(InkDrawing.ellipse(Vector2(w * 0.5, h + 8), Vector2(w * 0.55, 14)), Color(0, 0, 0, 0.35))
		if tear > 0.0:
			var card_back := GameSkin.texture("card_back")
			for k in 3:
				var r := Rect2(Vector2(w * 0.12 + k * 6, strip - h * 0.10 * peek - k * 4), Vector2(w * 0.76, h * 0.5))
				if card_back != null: draw_texture_rect(card_back, r, false)
				else:
					draw_rect(r, Color(0.18, 0.11, 0.06))
					draw_rect(r, Color(0.07, 0.05, 0.03), false, 3.0)
		var body := PackedVector2Array()
		for i in 21: body.append(Vector2(w * i / 20.0, body_top))
		for i in range(20, -1, -1): body.append(Vector2(w * i / 20.0, h - (5.0 if i % 2 == 1 else 0.0)))
		var x := 0.0
		for c in cols:
			var bw := w * float(c[1]) / maxf(1.0, total)
			var ink: Color = InkDrawing.INK[c[0]]
			var band := PackedVector2Array([Vector2(x, -10), Vector2(x + bw, -10), Vector2(x + bw, h + 10), Vector2(x, h + 10)])
			for poly in Geometry2D.intersect_polygons(body, band):
				var shades := PackedColorArray()
				for p in poly: shades.append(ink.lightened(0.10).lerp(ink.darkened(0.35), clampf(p.y / h, 0.0, 1.0)))
				draw_polygon(poly, shades)
			x += bw
		var sheen := PackedVector2Array([Vector2(w * 0.18, body_top), Vector2(w * 0.40, body_top), Vector2(w * 0.10, h), Vector2(-w * 0.12, h)])
		for poly in Geometry2D.intersect_polygons(body, sheen): draw_colored_polygon(poly, Color(1, 1, 1, 0.13))
		for i in 6:
			var yy := h - h * 0.075 + i * (h * 0.07 / 6.0)
			draw_line(Vector2(1, yy), Vector2(w - 1, yy), Color(0, 0, 0, 0.28), 1.0)
		var rim := body.duplicate()
		rim.append(body[0])
		draw_polyline(rim, Color(0, 0, 0, 0.55), 2.0, true)
		var lc := Vector2(w * 0.5, h * 0.50)
		draw_colored_polygon(InkDrawing.ellipse(lc, Vector2(w * 0.38, h * 0.20)), Color8(60, 44, 24))
		draw_colored_polygon(InkDrawing.ellipse(lc, Vector2(w * 0.36, h * 0.19)), InkDrawing.PARCHMENT)
		draw_polyline(InkDrawing.ellipse(lc, Vector2(w * 0.32, h * 0.165)), Color8(150, 120, 70), 1.5, true)
		var sym_r := 15.0
		for i in cols.size():
			var at := Vector2(lc.x + (i - (cols.size() - 1) * 0.5) * (sym_r * 2.3), lc.y - 14)
			InkDrawing.draw_symbol(self, String(cols[i][0]), Rect2(at - Vector2(sym_r, sym_r), Vector2(sym_r, sym_r) * 2.0))
		var font := InkDrawing.face(true)
		var label := "15 cards"
		var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		draw_string(font, Vector2(lc.x - tw * 0.5, lc.y + 30), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color8(60, 40, 30))
		var strip_poly := PackedVector2Array()
		for i in 21: strip_poly.append(Vector2(w * i / 20.0, 5.0 if i % 2 == 1 else 0.0))
		var tear_edge := PackedVector2Array()
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		for i in 17: tear_edge.append(Vector2(w * (16 - i) / 16.0, strip + rng.randf_range(-5, 5)))
		strip_poly.append_array(tear_edge)
		var lift := Transform2D(-0.35 * tear, Vector2(w * 0.10 * tear, -h * 0.30 * tear))
		var moved := PackedVector2Array()
		for p in strip_poly: moved.append(lift * p)
		var first_ink: Color = InkDrawing.INK[cols[0][0]]
		var strip_color := first_ink.darkened(0.25)
		draw_colored_polygon(moved, Color(strip_color, 1.0 - clampf((tear - 0.6) / 0.4, 0.0, 1.0)))
		if tear < 1.0:
			var outline := moved.duplicate()
			outline.append(moved[0])
			draw_polyline(outline, Color(0, 0, 0, 0.45), 1.5, true)
		if tear <= 0.0: _seal(Vector2(w * 0.5, strip), 26.0, cols)
		else: draw_polyline(tear_edge, Color(1, 0.95, 0.85, 0.8), 2.0, true)

	func _seal(at: Vector2, r: float, cols: Array) -> void:
		var wax := Color8(150, 24, 30)
		draw_colored_polygon(InkDrawing.ellipse(at + Vector2(2, 3), Vector2(r + 3, r + 2)), Color(0, 0, 0, 0.35))
		draw_circle(at, r, wax)
		draw_circle(at, r * 0.72, wax.lightened(0.12))
		draw_arc(at, r * 0.72, 0, TAU, 32, wax.darkened(0.35), 2.0, true)
		for i in cols.size():
			var a := -PI * 0.5 + TAU * i / maxf(1, cols.size())
			draw_circle(at + Vector2(cos(a), sin(a)) * r * 0.38, 5.0, InkDrawing.SHEEN[cols[i][0]])


# ----------------------------------------------------------- the seal --

## "NEW": a red wax seal on a card's corner — the first copy of a card.
class NewSeal extends Control:
	var radius := 30.0

	func _init(p_radius := 30.0) -> void:
		name = "NewSeal"
		radius = p_radius
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2(radius, radius) * 2.4
		pivot_offset = size * 0.5
		rotation = -0.2

	func _draw() -> void:
		var at := size * 0.5
		var wax := Color8(150, 24, 30)
		draw_colored_polygon(InkDrawing.ellipse(at + Vector2(2, 3), Vector2(radius + 3, radius + 2)), Color(0, 0, 0, 0.40))
		var blob := PackedVector2Array()
		for i in 28:
			var a := TAU * i / 28.0
			blob.append(at + Vector2(cos(a), sin(a)) * (radius + sin(i * 2.7) * 2.5))
		draw_colored_polygon(blob, wax)
		draw_circle(at, radius * 0.76, wax.lightened(0.10))
		draw_arc(at, radius * 0.76, 0, TAU, 40, wax.darkened(0.40), 2.0, true)
		var font := InkDrawing.face(true)
		var size_px := maxi(8, int(radius * 0.78))
		var text := "New"
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		draw_string(font, at + Vector2(-tw * 0.5, font.get_ascent(size_px) * 0.38), text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			size_px, Color8(250, 226, 200))


# ------------------------------------------------------------ the sound --

## [param key] once on the effects bus, through the game's sound switch
## ([method Settings.sound_enabled]); [param asked] (a screen's list) gets
## the key when the switch is on. Silent with the sound off; no voice in a
## headless run.
static func sound(host: Node, key: String, asked: Array) -> void:
	if not Settings.sound_enabled() or host == null or not host.is_inside_tree(): return
	asked.append(key)
	if DisplayServer.get_name() == "headless": return
	var stream := GameSkin.sound(key)
	if stream == null: return
	var voice := AudioStreamPlayer.new()
	voice.bus = GameAudio.SFX_BUS
	voice.stream = stream
	host.add_child(voice)
	voice.finished.connect(voice.queue_free)
	voice.play()


# ----------------------------------------------------------- the plate --

## A CALM PLATE UNDER A CAPTION (the lead's ruling of 2026-12-20 on the
## booster's lifted rare: "give captions a calm plate or place, no text over
## art"; hink-4): a dark rounded panel laid behind the lettering of a group
## of words ([method cover]) — drawn after the stage's art (the cards, the
## sunburst, the sparks) and before the words, so no caption is written over
## a picture. Its screen places it in that order; plain lettering stays
## plain (no doubled text).
class Plate extends Control:
	## The room around the lettering.
	const MARGIN := Vector2(18, 4)
	## This plate's room round the lettering and its look (null: [method
	## InkDrawing.plate_style]) — the players' look ([ProfileLook]) sets both.
	var margin := MARGIN
	var style: StyleBox = null

	func _init(p_name := "Plate") -> void:
		name = p_name
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## Laid behind the lettering of [param controls] (those shown, with
	## words); hidden when none is.
	func cover(controls: Array) -> void:
		var box := Rect2()
		var any := false
		for each in controls:
			var control := each as Control
			if control == null or not control.visible or not control.is_inside_tree(): continue
			var words := InkDrawing.lettering(control)
			if words.size.x <= 0.0: continue
			box = words if not any else box.merge(words)
			any = true
		visible = any
		if not any: return
		size = box.size + margin * 2.0
		global_position = box.position - margin
		queue_redraw()

	func _draw() -> void:
		draw_style_box(style if style != null else InkDrawing.plate_style(), Rect2(Vector2.ZERO, size))


## The plate's look: the stage's dark, nearly opaque, a hairline of its
## lettering's parchment round it.
static func plate_style() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.035, 0.03, 0.035, 0.94)
	box.border_color = Color(STAGE_INK, 0.22)
	box.set_border_width_all(1)
	box.set_corner_radius_all(6)
	box.anti_aliasing = true
	return box


## Where [param control]'s lettering lies on the canvas: a label's rect
## narrowed to its words as its alignment sets them; a column's to the
## widest of its children's; anything else (a row of buttons) its rect
## narrowed to its least width, centered. Empty for a label with no words.
static func lettering(control: Control) -> Rect2:
	var rect := control.get_global_rect()
	var wide := lettering_width(control, rect.size.x)
	if control is Label and (control as Label).horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT:
		pass
	elif control is Label and (control as Label).horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		rect.position.x += rect.size.x - wide
	else:
		rect.position.x += (rect.size.x - wide) * 0.5
	rect.size.x = wide
	return rect


static func lettering_width(control: Control, room: float) -> float:
	if control is Label:
		var label := control as Label
		if label.text == "": return 0.0
		var font := label.get_theme_font("font")
		var size := label.get_theme_font_size("font_size")
		var width := room if label.autowrap_mode != TextServer.AUTOWRAP_OFF else -1.0
		return minf(room, font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, width, size).x)
	if control is VBoxContainer:
		var widest := 0.0
		for child in control.get_children():
			if child is Control and (child as Control).visible:
				widest = maxf(widest, lettering_width(child as Control, room))
		return minf(room, widest)
	return minf(room, control.get_combined_minimum_size().x)


# ------------------------------------------------------------ the keys --

## THE RING STAYS ON A WINDOW: each of [param controls] leads on its four
## sides to the nearest of the others that way (itself when there is none),
## and Tab goes round them in order — never to what lies under the veil.
static func fence(controls: Array[Control]) -> void:
	var live: Array[Control] = []
	for c in controls:
		if is_instance_valid(c) and c.is_visible_in_tree() and c.focus_mode != Control.FOCUS_NONE \
				and not (c is BaseButton and (c as BaseButton).disabled):
			live.append(c)
	for c in live:
		var at := c.get_global_rect().get_center()
		var best := [c, c, c, c]
		var score := [INF, INF, INF, INF]
		for other in live:
			if other == c: continue
			var d := other.get_global_rect().get_center() - at
			var ways := [-d.x, -d.y, d.x, d.y]   # left, up, right, down
			var across := [absf(d.y), absf(d.x), absf(d.y), absf(d.x)]
			for side in 4:
				if ways[side] <= 1.0: continue
				var s: float = ways[side] + across[side] * 2.0
				if s < score[side]:
					score[side] = s
					best[side] = other
		c.focus_neighbor_left = c.get_path_to(best[0])
		c.focus_neighbor_top = c.get_path_to(best[1])
		c.focus_neighbor_right = c.get_path_to(best[2])
		c.focus_neighbor_bottom = c.get_path_to(best[3])
	for k in live.size():
		live[k].focus_next = live[k].get_path_to(live[(k + 1) % live.size()])
		live[k].focus_previous = live[k].get_path_to(live[(k - 1 + live.size()) % live.size()])


## THE RING IS A STAGE'S WHILE IT PLAYS (bug campaign 2026-12-22, bui-1): a
## reveal or a booster lies over the Inkwells, whose button that opened it
## kept the ring — and a button with the ring takes Space and Enter, so the
## key that plays the stage on pressed that button again (a second booster
## bought under the first). [param stage] takes the ring itself: it draws
## none, the arrows and Tab lead back to it, and Space, Enter and Escape
## reach its own ears.
static func hold_ring(stage: Control) -> void:
	if stage == null or not stage.is_inside_tree(): return
	stage.focus_mode = Control.FOCUS_ALL
	var here := NodePath(".")
	stage.focus_neighbor_left = here
	stage.focus_neighbor_top = here
	stage.focus_neighbor_right = here
	stage.focus_neighbor_bottom = here
	stage.focus_next = here
	stage.focus_previous = here
	stage.grab_focus()


# ------------------------------------------------------- the laboratory --

## THE WALL'S PLAN ([method lab_plan]): [param rect] from the room's top to
## the counter's lip; the window between the first two wells ([param
## gaps]), under the pipe and over the counter's back, when there is room
## for it; the lamp at [param lamp], behind the still.
static func lab_wall_plan(rect: Rect2, k: float, gaps: Array[float], pipe_y: float, back: float, lamp: Vector2,
		frame: Color) -> Dictionary:
	var wall := {"kind": "wall", "rect": rect, "s": k, "top": rect.position.y + 0.5, "lamp": lamp, "frame": frame,
		"glow": Vector2(minf(rect.size.x * 0.34, 330.0 * k), minf(rect.size.y * 0.95, 190.0 * k))}
	var half := 26.0 * k
	var top := pipe_y + 12.0 * k
	var foot := back - 4.0 * k
	if foot - top < 46.0 * k: top = rect.position.y + 8.0 * k
	if foot - top >= 46.0 * k: wall["window"] = Rect2(gaps[0] - half, top, half * 2.0, foot - top)
	return wall


## A number in 0..1 that [param a] and [param b] always give.
static func lab_hash(a: float, b: float) -> float:
	return fposmod(sin(a * 12.9898 + b * 78.233) * 43758.5453, 1.0)


const WALL_STONE := Color8(124, 112, 96)
const WALL_MORTAR := Color8(58, 50, 42)
const WALL_SKY_TOP := Color8(12, 18, 46)
const WALL_SKY_LOW := Color8(46, 58, 104)
const WALL_LAMP := Color(1.0, 0.74, 0.38, 0.42)

## The wall ([method lab_wall_plan]): the stone courses, the window, the
## lamplight and the darker edges, with the counter's own strokes.
static func lab_wall(c: Object, p: Dictionary) -> void:
	var r: Rect2 = p["rect"]
	var k := float(p["s"])
	var course := 24.0 * k
	c.draw_rect(r, WALL_MORTAR)
	var y := r.position.y - course * 0.35
	var row := 0
	while y < r.end.y:
		var x := r.position.x - lab_hash(row, 1.0) * course * 2.0
		var n := 0
		while x < r.end.x:
			var long := course * (1.6 + 1.6 * lab_hash(row, n))
			var b := Rect2(x + 1.5, y + 1.5, long - 3.0, course - 3.0).intersection(r)
			if b.size.x > 2.0 and b.size.y > 2.0:
				var tone := (lab_hash(n * 3.1, row * 1.7) - 0.5) * 0.16
				c.draw_rect(b, WALL_STONE.lightened(tone) if tone > 0.0 else WALL_STONE.darkened(-tone))
				c.draw_line(b.position + Vector2(1, 0.5), Vector2(b.end.x - 1, b.position.y + 0.5), Color(1, 0.95, 0.85, 0.22), 1.0)
				c.draw_line(Vector2(b.position.x + 1, b.end.y - 0.5), Vector2(b.end.x - 1, b.end.y - 0.5), Color(0, 0, 0, 0.30), 1.0)
			x += long
			n += 1
		y += course
		row += 1
	if p.has("window"): lab_window(c, p["window"], k)
	# The lamplight behind the still: two rings fading out.
	var at: Vector2 = p["lamp"]
	var radii: Vector2 = p["glow"]
	var sides := 28
	for i in sides:
		var a := Vector2.from_angle(TAU * i / sides)
		var b := Vector2.from_angle(TAU * (i + 1) / sides)
		var mid := WALL_LAMP * Color(1, 1, 1, 0.45)
		var clear := Color(WALL_LAMP, 0.0)
		c.draw_polygon(PackedVector2Array([at, at + a * radii * 0.5, at + b * radii * 0.5]), PackedColorArray([WALL_LAMP, mid, mid]))
		c.draw_polygon(PackedVector2Array([at + a * radii * 0.5, at + a * radii, at + b * radii, at + b * radii * 0.5]),
			PackedColorArray([mid, clear, clear, mid]))
	# The edges darker.
	var dark := Color(0.04, 0.02, 0.0, 0.55)
	var none := Color(dark, 0.0)
	var w := 34.0 * k
	var tl := r.position
	var tr := Vector2(r.end.x, r.position.y)
	var br := r.end
	var bl := Vector2(r.position.x, r.end.y)
	var shades := PackedColorArray([dark, dark, none, none])
	c.draw_polygon(PackedVector2Array([tl, tr, tr + Vector2(-w, w), tl + Vector2(w, w)]), shades)
	c.draw_polygon(PackedVector2Array([bl, br, br + Vector2(-w, -w), bl + Vector2(w, -w)]), shades)
	c.draw_polygon(PackedVector2Array([tl, bl, bl + Vector2(w, -w), tl + Vector2(w, w)]), shades)
	c.draw_polygon(PackedVector2Array([tr, br, br + Vector2(-w, -w), tr + Vector2(-w, w)]), shades)
	var frame: Color = p["frame"]
	if frame.a > 0.0: c.draw_rect(r.grow(2.0), frame, false, 1.0)


## The small arched window in [param box]: a stone surround, the night sky
## darkening upward, stars, the moon, iron cross bars, a sill, the moonlight.
static func lab_window(c: Object, box: Rect2, k: float) -> void:
	var cx := box.get_center().x
	var half := box.size.x * 0.5
	var top := box.position.y
	var foot := box.end.y
	var outer := lab_arch(cx, top - 6.0 * k, foot, half + 6.0 * k)
	var inner := lab_arch(cx, top, foot, half)
	c.draw_colored_polygon(outer, Color8(176, 164, 142))
	c.draw_polyline(outer, Color(0, 0, 0, 0.45), 1.0)
	var sky := PackedColorArray()
	for q in inner: sky.append(WALL_SKY_TOP.lerp(WALL_SKY_LOW, clampf((q.y - top) / maxf(1.0, foot - top), 0.0, 1.0)))
	c.draw_polygon(inner, sky)
	for i in 14:
		var star := Vector2(cx - half + 2.0 * half * lab_hash(i, 3.0), top + (foot - top) * 0.85 * lab_hash(i, 7.0) + 4.0)
		if Geometry2D.is_point_in_polygon(star, inner):
			c.draw_circle(star, 0.7 + 0.6 * lab_hash(i, 9.0), Color(1, 1, 0.9, 0.85))
	var moon := Vector2(cx + half * 0.38, top + half * 0.55)
	c.draw_circle(moon, 13.0 * k, Color(1, 0.95, 0.75, 0.12))
	c.draw_circle(moon, 7.5 * k, Color8(240, 232, 196))
	c.draw_circle(moon + Vector2(3.2, -2.0) * k, 6.6 * k, WALL_SKY_TOP)
	var bars := Color8(30, 26, 24)
	c.draw_line(Vector2(cx, top + half * 0.1), Vector2(cx, foot), bars, 2.0 * k)
	var mid := (top + half + foot) * 0.5
	c.draw_line(Vector2(cx - half, mid), Vector2(cx + half, mid), bars, 2.0 * k)
	c.draw_polyline(inner, bars, 2.0 * k)
	var sill := Rect2(cx - half - 7.0 * k, foot, (half + 7.0 * k) * 2.0, 6.0 * k)
	c.draw_rect(sill, Color8(184, 172, 150))
	c.draw_line(sill.position, Vector2(sill.end.x, sill.position.y), Color(1, 1, 0.9, 0.4), 1.0)
	c.draw_line(Vector2(sill.position.x, sill.end.y), sill.end, Color(0, 0, 0, 0.5), 1.0)
	c.draw_colored_polygon(PackedVector2Array([Vector2(cx - half, sill.end.y), Vector2(cx + half, sill.end.y),
		Vector2(cx + half * 2.6, sill.end.y + 14.0 * k), Vector2(cx - half * 0.2, sill.end.y + 14.0 * k)]), Color(0.7, 0.8, 1.0, 0.07))


## An arch: straight sides from [param foot] up to [param top] + [param
## half], a half circle over them.
static func lab_arch(cx: float, top: float, foot: float, half: float) -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2(cx - half, foot)])
	for i in 17:
		pts.append(Vector2(cx, top + half) + Vector2.from_angle(PI + PI * i / 16.0) * half)
	pts.append(Vector2(cx + half, foot))
	return pts


## THE LABORATORY COUNTER (campaign 2026-12-21, flab2; the owner's pick of
## the PHASE 1 pictures, "B, the living counter", made busy: "more life,
## add plants, a crystal, a water pipe, redesign the distillator … make it
## busy!!", "full and busy like an old chem laboratory"). Behind the five
## inkwells of [InkwellsWindow], on the stone under its column, so the
## wells, their numbers, words and buttons and the booster row are drawn
## over it and never covered:
##  - a wooden counter the wells stand on;
##  - behind them, in the gaps, a distillation set: a clamp stand with a
##    heavy foot holding a round-bottom flask of blue ink, stoppered, a
##    thermometer standing out of it, a burner under it; from its neck a
##    side arm into a long condenser (a tube in a water jacket, its two
##    cooling hoses) sloping down into an Erlenmeyer receiver;
##  - a potted herb and a candle, a brass balance, a crystal cluster on its
##    stand, a beaker over a spirit lamp, a basin under the brass tap of the
##    copper water pipe along the wall, a bundle of dried herbs hanging from
##    the pipe;
##  - above, a back shelf of an old laboratory's things: dusty bottles and
##    cobwebs, apothecary jars (plain marks for labels, no words), old books
##    with a bookmark, an hourglass, a rack of test tubes, corked vials of
##    the five inks, a mortar and pestle, scrolls — and, a messy lab's
##    other half (flab3, the owner's crop of it: "replace the items in my
##    supplied photo with books, a jar of shells, and lots of plants, some
##    items can even overlap, some plants hang down … Be a bit messy lab"):
##    a pile of books with an open one on top, a glass jar full of shells,
##    a fern, a tall rubber plant, standing books with one leaning on a
##    succulent's pot, ivy and a trailing pothos whose strands hang down
##    over the shelf's edge past the copper pipe, a seedling, a cactus —
##    overlapping, unevenly spaced, a few askew ([constant LAB_SHELF]);
##  - on the counter behind the wells, partly hidden by them: standing
##    books, a spider plant, a leaning chart, a tall jar, a fern, a green
##    bottle ([method lab_behind]).
## [method lab_plan] lays it out from where the wells stand; [Lab] draws
## the still picture once per layout; [LabLife] draws the motion over it
## (flames, boiling, drops, vapor, the crystal's glint, leaves swaying, the
## hanging strands swaying), advanced by its window ([method
## InkwellsWindow.lab_moving]). No text over art; plain lettering nowhere
## in it. The new pieces are drawn with batched primitives ([method
## lab_tri], [method lab_quad], [method lab_fan]) and lines, a handful of
## draw calls for all of them.

const LAB_WOOD := Color8(128, 86, 48)
const LAB_WOOD_DARK := Color8(76, 48, 26)
const LAB_WOOD_LIGHT := Color8(176, 128, 78)
const LAB_IRON := Color8(52, 50, 56)
const LAB_IRON_LIGHT := Color8(128, 126, 136)
const LAB_COPPER := Color8(170, 96, 46)
const LAB_COPPER_LIGHT := Color8(236, 166, 104)
const LAB_BRASS := Color8(184, 148, 76)
const LAB_BRASS_LIGHT := Color8(238, 210, 134)
const LAB_GLASS := Color(0.84, 0.92, 0.98, 0.32)
const LAB_EDGE := Color(0.08, 0.10, 0.12, 0.85)
const LAB_CORK := Color8(178, 138, 92)
const LAB_STONE := Color8(150, 142, 132)
const LAB_CLAY := Color8(178, 92, 56)
const LAB_RUBBER := Color8(104, 42, 34)
const LAB_LEAF := Color8(86, 140, 62)
const LAB_LEAF_DARK := Color8(46, 92, 42)
const LAB_DRY := Color8(146, 128, 74)
const LAB_WAX := Color8(240, 228, 198)
const LAB_CRYSTAL := Color8(150, 118, 220)
const LAB_CRYSTAL_LIGHT := Color8(232, 222, 255)
const LAB_WATER := Color(0.60, 0.82, 1.0, 0.50)
const LAB_WEB := Color(0.96, 0.96, 0.94, 0.42)
const LAB_FLAME := Color8(255, 176, 60)
const LAB_FLAME_CORE := Color8(255, 238, 160)
const LAB_BLUE_FLAME := Color8(110, 160, 255)
const LAB_POT_GLAZE := Color8(70, 112, 128)
const LAB_POT_CREAM := Color8(222, 206, 172)
const LAB_POT_DARK := Color8(54, 66, 98)
const LAB_PAGE := Color8(244, 236, 214)
## Old bindings: oxblood, forest, navy, ochre, plum, teal, tan, black.
const LAB_BINDINGS := [Color8(122, 40, 34), Color8(44, 84, 56), Color8(42, 54, 100), Color8(176, 128, 52),
	Color8(96, 48, 88), Color8(36, 96, 104), Color8(150, 112, 70), Color8(44, 38, 44)]
## The back shelf's things, in their order along it: [kind, width, rank,
## height, pull, tilt] at a sideways well's scale; the rank says which stay
## where the shelf is short (upright), lowest first; a pull (optional) draws
## it that far INTO its left neighbor, no gap between them — a messy shelf's
## overlaps; a tilt (optional, radians) leans it about its foot. The left
## half is the old laboratory's (flab2); the right half the owner's books,
## jar of shells and plants (flab3).
const LAB_SHELF := [
	["dusty", 34, 9, 42], ["jars", 66, 2, 32], ["books", 52, 3, 34], ["hourglass", 22, 7, 32],
	["rack", 54, 1, 48], ["vials", 56, 12, 44], ["mortar", 50, 14, 45], ["scrolls", 40, 16, 18],
	["bookpile", 46, 13, 30, 0, -0.025], ["shelljar", 30, 6, 38, 4], ["fern", 36, 4, 46, 7],
	["tallplant", 30, 8, 50, 2, 0.045], ["bookstand", 56, 11, 40], ["aloe", 26, 18, 38, 3],
	["ivy", 30, 5, 32, 3], ["sprout", 16, 15, 25, 4, 0.07], ["bookstack", 40, 19, 44, 0, 0.02],
	["cactus", 18, 17, 28, 2, -0.05], ["trailing", 30, 10, 30, 0]]
## Upright the counter's gaps are too narrow to show its small things: the
## crystal, the candle and the potted herb go up on the shelf too; the
## shelf is short, and its plants and books win their places first.
const LAB_SHELF_UPRIGHT := [
	["dusty", 34, 17, 42], ["jars", 66, 5, 32], ["crystal", 30, 12, 44], ["books", 52, 4, 34],
	["hourglass", 22, 16, 32], ["rack", 54, 1, 48], ["herb", 28, 10, 40], ["mortar", 50, 19, 45],
	["candle", 20, 15, 30], ["vials", 56, 18, 44], ["scrolls", 40, 20, 18],
	["bookpile", 46, 14, 30, 0, -0.025], ["shelljar", 30, 9, 38, 4], ["fern", 36, 2, 46, 7],
	["tallplant", 30, 8, 50, 2, 0.045], ["bookstand", 56, 6, 40], ["aloe", 26, 21, 38, 3],
	["ivy", 30, 3, 32, 3], ["sprout", 16, 11, 25, 4, 0.07], ["bookstack", 40, 22, 44, 0, 0.02],
	["cactus", 18, 13, 28, 2, -0.05], ["trailing", 30, 7, 30, 0]]
## How far a shelf piece is drawn past its width on each side (leaves,
## fronds, a pot), at the same scale: its drawn span.
const LAB_REACH := {"fern": 9.0, "tallplant": 2.0, "ivy": 3.0, "trailing": 3.0, "bookstand": 7.0, "shelljar": 7.0,
	"herb": 6.0, "aloe": 4.0, "bookstack": 2.0}
## The gaps between the shelf's things, uneven: each one's share of the
## room left, in turn.
const LAB_SPACING := [1.25, 0.55, 1.6, 0.8, 1.15, 0.45, 1.45, 0.95, 0.6, 1.3, 0.7, 1.5, 0.5, 1.1]
## The hanging strands of a pot: [x offset, length, which way they curl] at
## the shelf's scale; the plan shortens a strand that would hang in front
## of the counter's things ([method _lab_strand_room]).
const LAB_STRANDS := {
	"ivy": [[-11.0, 46.0, 1.0], [0.5, 86.0, -1.0], [10.0, 64.0, 1.0]],
	"trailing": [[-7.0, 72.0, -1.0], [7.0, 98.0, 1.0]]}

## Test seam: -1 the platform decides, 0 a desk, 1 a light device.
static var light_forced := -1


## Whether this is a light device — the Quest and the other phones and
## tablets, the browser, the handhelds — where the counter holds still.
static func light() -> bool:
	if light_forced >= 0: return light_forced == 1
	return OS.has_feature("web") or OS.has_feature("android") or OS.has_feature("mobile") \
		or Settings.handheld() != ""


## THE COUNTER'S PLAN for an [param area] (the panel's inside) with the five
## bottles at [param boxes] (the drawn bottle of each [Well], in the same
## space) and the room for it starting at [param room_top]: `{pieces, life,
## extent, k}` — the still picture's pieces in drawing order, the moving
## bits, and the rect it all lies in (from the room's top to the wells'
## foot). Empty before the window is laid out (no polygon of nothing). A
## piece that would reach above the room is left out.
##
## THE WALL BEHIND IT ALL (campaign 2026-12-21, flook; the owner's pick "e,
## stone blocks + night window"): the first piece, so everything of the
## counter is drawn over it — dressed stone blocks from the room's top down
## to the counter's lip, a small arched window between the first two wells
## with the night sky, a few stars and the moon, the warm lamplight behind
## the still and darker edges, framed in [param frame] (none when clear).
## Drawn with the counter's own strokes, so a light device's one mesh holds
## it too ([LabMesh]).
static func lab_plan(area: Vector2, boxes: Array[Rect2], room_top: float, upright: bool,
		frame := Color(0, 0, 0, 0)) -> Dictionary:
	if boxes.size() != 5 or area.x < 200.0 or area.y < 40.0: return {}
	for box in boxes:
		if box.size.x < 20.0 or box.size.y < 40.0: return {}
	var h := boxes[0].size.y
	var k := h / 124.0
	var top := boxes[0].position.y
	var feet := top + h * 0.94
	var lip := top + h
	var roof := clampf(room_top, 0.0, top)
	var x0 := -12.0
	var x1 := area.x + 12.0
	var pieces: Array[Dictionary] = []
	var life: Array[Dictionary] = []
	var back := feet - (34.0 * k if not upright else h * 0.50)
	var base := back + (9.0 if not upright else 6.0) * k
	var gaps: Array[float] = []
	for i in 4: gaps.append((boxes[i].end.x + boxes[i + 1].position.x) * 0.5)
	var end_l := (x0 + boxes[0].position.x) * 0.5
	var end_r := (boxes[4].end.x + x1) * 0.5
	var room := top - roof
	# The wall: the back shelf and its things, the water pipe under it.
	var pipe_y := roof + 10.0 * k
	if room >= 84.0 * k:
		var shelf_y := roof + 56.0 * k
		pipe_y = shelf_y + 18.0 * k
		pieces.append({"kind": "cobweb", "at": Vector2(x0, roof), "s": k, "dir": 1.0, "top": roof})
		pieces.append({"kind": "cobweb", "at": Vector2(x1, roof), "s": k * 0.8, "dir": -1.0, "top": roof})
		pieces.append({"kind": "shelf", "at": Vector2(x0, shelf_y), "x1": x1, "s": k, "top": shelf_y})
		_lab_shelf_things(pieces, life, x0, x1, shelf_y, k, upright)
	var tap := Vector2(end_r + 4.0 * k if not upright else area.x - 6.0 * k, base - 40.0 * k)
	var bundle := Vector2(gaps[3] + 6.0 * k, pipe_y + 3.0 * k)
	if room >= 24.0 * k:
		pieces.append({"kind": "pipe", "at": Vector2(x0, pipe_y), "tap": tap, "s": k, "top": pipe_y - 4.0 * k})
		life.append({"kind": "bundle", "at": bundle, "s": k, "top": pipe_y})
		life.append({"kind": "drip", "at": tap, "surface": base - 8.0 * k, "s": k, "period": 3.1,
			"color": Color(0.78, 0.90, 1.0, 0.95), "top": tap.y})
	# The counter and its things; behind the wells, partly hidden by them, the clutter at its back.
	pieces.append({"kind": "counter", "at": Vector2(x0, back), "x1": x1, "front": top + h * 0.95, "lip": lip,
		"s": k, "top": back})
	pieces.append({"kind": "basin", "at": Vector2(tap.x - 2.0 * k, base + 3.0 * k), "s": k, "top": base - 12.0 * k})
	for piece in lab_behind(boxes, back, roof, k): pieces.append(piece)
	if not upright:
		var herb := Vector2(end_l - 4.0 * k, base + 2.0 * k)
		pieces.append({"kind": "pot", "at": herb, "s": k, "top": herb.y - 20.0 * k})
		life.append({"kind": "herb", "at": herb + Vector2(0, -20.0 * k), "s": k, "top": herb.y - 58.0 * k})
		var candle := Vector2(end_l + 22.0 * k, base + 4.0 * k)
		pieces.append({"kind": "candle", "at": candle, "s": k, "top": candle.y - 20.0 * k})
		life.append({"kind": "flame", "at": candle + Vector2(0, -22.0 * k), "tall": 11.0 * k, "s": k, "top": candle.y - 36.0 * k})
		pieces.append({"kind": "balance", "at": Vector2(gaps[0], base), "s": k, "top": base - 56.0 * k})
		var crystal := Vector2(gaps[3] - 17.0 * k, base)
		pieces.append({"kind": "crystal", "at": crystal, "s": k, "top": crystal.y - 44.0 * k})
		life.append({"kind": "glint", "at": crystal, "s": k, "top": crystal.y - 44.0 * k})
		var beaker := Vector2(gaps[3] + 20.0 * k, base)
		pieces.append({"kind": "beaker", "at": beaker, "s": k, "top": beaker.y - 52.0 * k})
		life.append({"kind": "flame", "at": beaker + Vector2(0, -15.0 * k), "tall": 9.0 * k, "s": k * 0.8, "top": beaker.y - 26.0 * k})
		life.append({"kind": "vapor", "at": beaker + Vector2(0, -51.0 * k), "s": k, "top": beaker.y - 88.0 * k})
	var still := lab_still_plan(Vector2(gaps[1], base), Vector2(gaps[2], base), k * (1.05 if not upright else 1.0), roof)
	pieces.append(still)
	var s := float(still["s"])
	var flask: Vector2 = still["flask"]
	var r := float(still["r"])
	var burner_top := float(still["burner_top"])
	life.append({"kind": "blue_flame", "at": Vector2(flask.x, burner_top), "tall": burner_top - (flask.y + r) - 1.0 * s,
		"s": s, "top": flask.y + r})
	life.append({"kind": "boil", "at": flask, "r": r, "level": float(still["level"]), "s": s, "top": flask.y - r})
	life.append({"kind": "drip", "at": still["tip"], "surface": float(still["surface"]), "s": s, "period": 1.9,
		"color": Color(0.62, 0.80, 1.0, 0.95), "top": float(still["surface"]) - 30.0 * s})
	# The hanging strands, as long as they may be where they hang.
	var still_span := Vector2(float(still["rod_x"]) - 30.0 * k, (still["receiver"] as Vector2).x + 34.0 * k)
	pieces.insert(0, lab_wall_plan(Rect2(x0, roof - 1.0, x1 - x0, lip - roof + 1.0), k, gaps, pipe_y, back,
		Vector2(flask.x, back - 30.0 * k), frame))
	for bit in life:
		if String(bit["kind"]) == "strand":
			bit["length"] = _lab_strand_room(bit, boxes, pipe_y, bundle.x, still_span, k)
	# Nothing above the room; the rest is the extent.
	var kept: Array[Dictionary] = []
	for piece in pieces:
		if float(piece["top"]) >= roof - 0.5: kept.append(piece)
	var moving: Array[Dictionary] = []
	for bit in life:
		if float(bit["top"]) >= roof - 0.5: moving.append(bit)
	if not kept.has(still):   # the still's own motion goes with it
		var rest: Array[Dictionary] = []
		for bit in moving:
			if not (String(bit["kind"]) in ["blue_flame", "boil"] or (String(bit["kind"]) == "drip" and float(bit["period"]) < 2.0)):
				rest.append(bit)
		moving = rest
	var highest := lip
	for piece in kept: highest = minf(highest, float(piece["top"]))
	for bit in moving: highest = minf(highest, float(bit["top"]))
	return {"pieces": kept, "life": moving, "k": k,
		"extent": Rect2(Vector2(x0, highest), Vector2(x1 - x0, lip - highest))}


## The back shelf's things along [param y], as many as its length takes by
## their rank, in their order: a pulled one into its left neighbor, the
## room left spread unevenly between the rest ([constant LAB_SPACING]).
## Each piece says where it is drawn (`span`) and that it is the shelf's
## (`shelf`); the hanging strands of the ivy and the pothos go into the
## motion at their full length ([method lab_plan] shortens them).
static func _lab_shelf_things(pieces: Array[Dictionary], life: Array[Dictionary], x0: float, x1: float, y: float,
		k: float, upright: bool) -> void:
	var s := k * 1.1
	var order: Array = LAB_SHELF_UPRIGHT if upright else LAB_SHELF
	var run := x1 - x0 - 16.0 * k
	var ranked := order.duplicate()
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return int(a[2]) < int(b[2]))
	var chosen := {}
	var used := 0.0
	for item in ranked:
		var w := (float(item[1]) - _lab_pull(item)) * s
		if used + w > run * 0.88: continue
		chosen[String(item[0])] = true
		used += w
	var items: Array = []
	for item in order:
		if chosen.has(String(item[0])): items.append(item)
	# The room left, in uneven shares: before each piece that is not pulled, and after the last.
	var shares: Array[float] = []
	for i in items.size():
		if i == 0 or _lab_pull(items[i]) <= 0.0: shares.append(float(LAB_SPACING[shares.size() % LAB_SPACING.size()]))
	shares.append(float(LAB_SPACING[shares.size() % LAB_SPACING.size()]))
	var whole := 0.0
	for share in shares: whole += share
	var room := maxf(0.0, run - used)
	var x := x0 + 8.0 * k
	var next := 0
	for i in items.size():
		var item: Array = items[i]
		var kind := String(item[0])
		var w := float(item[1]) * s
		if i == 0 or _lab_pull(item) <= 0.0:
			x += room * shares[next] / whole
			next += 1
		else:
			x -= _lab_pull(item) * s
		var at := Vector2(x + w * 0.5, y)
		var top := y - float(item[3]) * s
		var reach := float(LAB_REACH.get(kind, 0.0)) * s
		var piece := {"kind": kind, "at": at, "s": s, "top": top, "shelf": true,
			"span": Vector2(at.x - w * 0.5 - reach, at.x + w * 0.5 + reach)}
		if item.size() > 5: piece["tilt"] = float(item[5])
		pieces.append(piece)
		match kind:
			"candle": life.append({"kind": "flame", "at": at + Vector2(0, -22.0 * s), "tall": 9.0 * s, "s": s * 0.9, "top": top})
			"crystal": life.append({"kind": "glint", "at": at, "s": s * 0.9, "top": top})
			"herb":
				life.append({"kind": "herb", "at": at + Vector2(0, -16.0 * s), "s": s * 0.8, "top": top})
			"ivy", "trailing":
				var n := 0
				for strand in LAB_STRANDS[kind]:
					life.append({"kind": "strand", "at": at + Vector2(float(strand[0]) * s, -1.0 * k), "length": float(strand[1]) * s,
						"want": float(strand[1]) * s, "curl": float(strand[2]), "phase": at.x * 0.07 + n * 2.1,
						"leaf": kind, "s": s, "top": y - 2.0 * k})
					n += 1
		x += w


static func _lab_pull(item: Array) -> float:
	return float(item[4]) if item.size() > 4 else 0.0


## How long a hanging strand may be: over a well, down behind its neck and
## shoulders (the well is drawn over it); elsewhere to just above the wells
## — the things in the gaps stand lower, while the motion is drawn over the
## still picture — but over the still only past the copper pipe, beside
## the bundle of dried herbs only to the pipe.
static func _lab_strand_room(bit: Dictionary, boxes: Array[Rect2], pipe_y: float, bundle_x: float, still_span: Vector2,
		k: float) -> float:
	var at: Vector2 = bit["at"]
	var floor_y := boxes[0].position.y - 6.0 * k
	if at.x > still_span.x and at.x < still_span.y: floor_y = pipe_y + 16.0 * k
	if absf(at.x - bundle_x) < 16.0 * k: floor_y = pipe_y + 5.0 * k
	for box in boxes:
		if at.x > box.position.x + box.size.x * 0.16 and at.x < box.end.x - box.size.x * 0.16:
			floor_y = maxf(floor_y, box.position.y + box.size.y * 0.24)
	return clampf(float(bit["want"]), 8.0 * k, maxf(8.0 * k, floor_y - at.y))


## THE CLUTTER BEHIND THE WELLS (flab3, the owner's "behind ink wells some
## items can overlap"): things standing at the counter's back [param back],
## each mostly hidden by a well (the column is drawn over the whole
## counter) and peeking out above its shoulders or past its side —
## standing books behind the white well, a philodendron on a pile of books
## behind the blue, a leaning chart and a tall jar behind the black, a fern
## in an urn behind the red, a green bottle and more books behind the
## green. Each reaches as high on its well as it should (sideways and
## upright alike), less where the room up to [param roof] is short, none
## where it could no longer peek out; a plant stands lifted on books where
## its crown would sit too low. `well` the well it stands behind, `span`
## where it is drawn, `behind` true.
static func lab_behind(boxes: Array[Rect2], back: float, roof: float, k: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if boxes.size() != 5: return out
	var foot := back + 2.0 * k
	# [well, kind, place (of the well's width from its middle), its top (of the well's height from its top),
	#  span left, span right (at the scale), flip, a plant's crown (of the well's height) and its pot's height]
	var specs := [[0, "back_books", -0.24, 0.10, -19.0, 34.0, false, 0.0, 0.0],
		[1, "back_plant", 0.04, -0.06, -40.0, 40.0, false, 0.40, 19.0],
		[2, "back_scroll", -0.24, -0.04, -36.0, 7.0, false, 0.0, 0.0],
		[2, "back_jar", 0.35, 0.14, -12.0, 12.0, false, 0.0, 0.0],
		[3, "back_fern", 0.06, -0.10, -46.0, 46.0, false, 0.24, 24.0],
		[4, "back_bottle", -0.30, 0.0, -10.0, 10.0, false, 0.0, 0.0],
		[4, "back_books", 0.24, 0.16, -34.0, 19.0, true, 0.0, 0.0]]
	for spec in specs:
		var i := int(spec[0])
		var box := boxes[i]
		var h := box.size.y
		var tall := minf(foot - (box.position.y + float(spec[3]) * h), foot - roof - 4.0 * k)
		if foot - tall > box.position.y + h * 0.40 - 6.0 * k: continue   # it could not peek out
		var at := Vector2(box.get_center().x + float(spec[2]) * box.size.x, foot)
		var piece := {"kind": String(spec[1]), "at": at, "s": k, "tall": tall, "flip": bool(spec[6]), "well": i,
			"behind": true, "span": Vector2(at.x + float(spec[4]) * k, at.x + float(spec[5]) * k), "top": foot - tall}
		if float(spec[7]) > 0.0:
			piece["lift"] = clampf(foot - (box.position.y + float(spec[7]) * h) - float(spec[8]) * k, 0.0, tall * 0.5)
		out.append(piece)
	return out


## The still's geometry: the clamp stand's rod at the left of [param g1]
## (a gap's foot on the counter), the flask over its burner in that gap,
## the receiver at [param g2]; [param roof] the room's top. `top` its
## highest point (the thermometer, when there is room for one).
static func lab_still_plan(g1: Vector2, g2: Vector2, s: float, roof: float) -> Dictionary:
	var base := g1.y
	var r := 23.0 * s
	var flask := Vector2(g1.x + 6.0 * s, base - 64.0 * s)
	var half := 5.5 * s
	var bulb_top := flask.y - sqrt(r * r - half * half)
	var neck_top := bulb_top - 30.0 * s
	var stopper_top := neck_top - 9.0 * s
	var thermo_top := maxf(roof + 6.0 * s, stopper_top - 84.0 * s)
	var thermometer := thermo_top < stopper_top - 22.0 * s
	var rod_top := maxf(roof + 6.0 * s, base - 150.0 * s)
	var arm := Vector2(flask.x + half, neck_top + 9.0 * s)
	var c0 := arm + Vector2(15.0, 5.0) * s
	var mouth := g2.y - 58.0 * s
	var c1 := Vector2(g2.x - 12.0 * s, mouth - 22.0 * s)
	var highest := minf(stopper_top, rod_top)
	highest = minf(highest, c0.y - 24.0 * s)
	if thermometer: highest = minf(highest, thermo_top)
	return {"kind": "still", "s": s, "flask": flask, "r": r, "neck": half, "bulb_top": bulb_top, "neck_top": neck_top,
		"stopper_top": stopper_top, "thermo_top": thermo_top, "thermometer": thermometer, "rod_x": flask.x - 36.0 * s,
		"rod_top": rod_top, "arm": arm, "c0": c0, "c1": c1, "receiver": g2, "mouth": mouth,
		"tip": Vector2(g2.x, mouth + 7.0 * s), "surface": g2.y - 11.0 * s, "burner_top": flask.y + r + 14.0 * s,
		"level": flask.y - 2.0 * s, "top": highest}


## THE STILL PICTURE: the counter's pieces ([method lab_plan]), drawn once
## for each layout (the window's size, the wells' place, the room) — never
## each frame. The panel's first child: everything of the window lies over it.
class Lab extends Control:
	## The room above the wells for the back shelf and the still, at a
	## sideways well's height (124); the window scales it with its wells and
	## gives less where it would not fit ([method InkwellsWindow._fit_room]).
	const ROOM := 112.0
	## Less room than this is none: the room's row is hidden.
	const ROOM_LEAST := 24.0
	## The window's row of five cells, each with its [Well] first.
	var wells: Control
	## The window's room above the wells.
	var room: Control
	var upright := false
	## The wall's frame line ([method InkDrawing.lab_plan]); clear for none.
	var wall_frame := Color(0, 0, 0, 0)
	var _plan := {}
	var _key := []
	## On a light device the whole still picture, with the motion at its
	## still pose, as ONE mesh ([LabMesh]): one draw call, not hundreds.
	var _mesh: ArrayMesh
	var _mesh_key := []
	## On a desk the wall alone as one mesh too ([method InkDrawing.lab_wall]):
	## its hundreds of stones one draw call, the counter's soft strokes over it.
	var _wall_mesh: ArrayMesh
	var _wall_key := []

	func _init() -> void:
		name = "LabCounter"
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## The drawn bottle of each well, here ([Well]: its box).
	func bottles() -> Array[Rect2]:
		var out: Array[Rect2] = []
		if wells == null or not is_inside_tree() or not wells.is_inside_tree(): return out
		for cell in wells.get_children():
			var well := (cell as Control).get_child(0) as Control
			var g := well.get_global_rect()
			var w := minf(g.size.x, g.size.y * 0.86)
			out.append(Rect2(g.position.x - global_position.x + (g.size.x - w) * 0.5, g.position.y - global_position.y, w, g.size.y))
		return out

	## The plan for the window as it is laid out now, kept while nothing moved.
	func plan_now() -> Dictionary:
		var boxes := bottles()
		var roof := -1.0
		if room != null and room.is_visible_in_tree(): roof = room.get_global_rect().position.y - global_position.y
		elif boxes.size() == 5: roof = boxes[0].position.y
		var key := [size, boxes, roof, upright, wall_frame]
		if key != _key:
			_key = key
			_plan = InkDrawing.lab_plan(size, boxes, roof, upright, wall_frame)
		return _plan

	## The wall ([param piece]) as one mesh, painted once per layout.
	func _draw_wall(piece: Dictionary) -> void:
		if _wall_mesh == null or _wall_key != _key:
			var painter := InkDrawing.LabMesh.new()
			InkDrawing.lab_wall(painter, piece)
			_wall_mesh = painter.mesh()
			_wall_key = _key
		if _wall_mesh != null: draw_mesh(_wall_mesh, null)

	## Whether the counter is drawn as one mesh now (a light device).
	func one_mesh() -> bool:
		return _mesh != null and _mesh_key == _key and InkDrawing.light()

	func _draw() -> void:
		var plan := plan_now()
		if plan.is_empty(): return
		if not InkDrawing.light():
			_mesh = null
			for piece in plan["pieces"]:
				if String(piece["kind"]) == "wall": _draw_wall(piece)
				else: InkDrawing.lab_piece(self, piece)
			return
		if _mesh == null or _mesh_key != _key:
			var painter := InkDrawing.LabMesh.new()
			for piece in plan["pieces"]: InkDrawing.lab_piece(painter, piece)
			for bit in plan["life"]: InkDrawing.lab_life(painter, bit, InkDrawing.LabLife.STILL)
			_mesh = painter.mesh()
			_mesh_key = _key
		if _mesh != null: draw_mesh(_mesh, null)


## THE MOTION over the counter: the flames, the flask boiling, the drops
## into the receiver and the basin, the beaker's vapor, the crystal's
## glint, the herbs and the hanging ivy and pothos swaying ([method
## lab_strand]) — small strokes, most of them batched, drawn again at most
## [constant FPS] times a second while its window lets it move ([method
## advance]), else held at its still pose.
class LabLife extends Control:
	const FPS := 30.0
	## The pose it holds still at, seconds.
	const STILL := 0.35
	var lab: InkDrawing.Lab
	## The clock, seconds.
	var t := STILL
	var _since := 0.0

	func _init(p_lab: InkDrawing.Lab) -> void:
		name = "LabLife"
		lab = p_lab
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## [param delta] seconds on: drawn again once a [constant FPS]th of a
	## second has gone by.
	func advance(delta: float) -> void:
		t += delta
		_since += delta
		if _since < 1.0 / FPS: return
		_since = 0.0
		queue_redraw()

	func _draw() -> void:
		if lab == null or InkDrawing.light(): return   # a light device: in the counter's one mesh
		var plan := lab.plan_now()
		if plan.is_empty(): return
		for bit in plan["life"]: InkDrawing.lab_life(self, bit, t)


## THE COUNTER'S STROKES PAINTED INTO ONE MESH, for a light device: the
## same calls a [CanvasItem] takes ([method lab_piece], [method lab_life]
## paint either), each shape cut into triangles in drawing order, so one
## draw call lays them over each other as the canvas would — without the
## canvas's soft line edges.
class LabMesh extends RefCounted:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	## The transform painted with, as the canvas's ([method draw_set_transform_matrix]).
	var xf := Transform2D.IDENTITY

	func _tri(a: Vector2, b: Vector2, c: Vector2, ca: Color, cb: Color, cc: Color) -> void:
		points.append(xf * a)
		points.append(xf * b)
		points.append(xf * c)
		colors.append(ca)
		colors.append(cb)
		colors.append(cc)

	func _fill(poly: PackedVector2Array, shades: PackedColorArray) -> void:
		var at := Geometry2D.triangulate_polygon(poly)
		for i in range(0, at.size(), 3):
			_tri(poly[at[i]], poly[at[i + 1]], poly[at[i + 2]], shades[at[i] % shades.size()],
				shades[at[i + 1] % shades.size()], shades[at[i + 2] % shades.size()])

	func _segment(a: Vector2, b: Vector2, ca: Color, cb: Color, width: float) -> void:
		var d := b - a
		if d.length_squared() < 0.0001: return
		var n := Vector2(-d.y, d.x).normalized() * maxf(width, 1.0) * 0.5
		_tri(a + n, b + n, b - n, ca, cb, cb)
		_tri(a + n, b - n, a - n, ca, cb, ca)

	func _disc(at: Vector2, r: float, color: Color, sides: int) -> void:
		for i in sides:
			_tri(at, at + Vector2.from_angle(TAU * i / sides) * r, at + Vector2.from_angle(TAU * (i + 1) / sides) * r, color, color, color)

	func draw_colored_polygon(poly: PackedVector2Array, color: Color, _uvs := PackedVector2Array(), _texture: Texture2D = null) -> void:
		_fill(poly, PackedColorArray([color]))

	func draw_polygon(poly: PackedVector2Array, shades: PackedColorArray, _uvs := PackedVector2Array(), _texture: Texture2D = null) -> void:
		_fill(poly, shades)

	func draw_primitive(pts: PackedVector2Array, shades: PackedColorArray, _uvs := PackedVector2Array(), _texture: Texture2D = null) -> void:
		var cols := PackedColorArray()
		for i in pts.size(): cols.append(shades[i] if i < shades.size() else (shades[0] if not shades.is_empty() else Color.WHITE))
		match pts.size():
			2: _segment(pts[0], pts[1], cols[0], cols[1], 1.0)
			3: _tri(pts[0], pts[1], pts[2], cols[0], cols[1], cols[2])
			4:
				_tri(pts[0], pts[1], pts[2], cols[0], cols[1], cols[2])
				_tri(pts[0], pts[2], pts[3], cols[0], cols[2], cols[3])

	func draw_set_transform_matrix(m: Transform2D) -> void:
		xf = m

	func draw_line(a: Vector2, b: Vector2, color: Color, width := -1.0, _antialiased := false) -> void:
		_segment(a, b, color, color, width)

	func draw_polyline(pts: PackedVector2Array, color: Color, width := -1.0, _antialiased := false) -> void:
		for i in pts.size() - 1: _segment(pts[i], pts[i + 1], color, color, width)
		if width > 2.5:
			for i in range(1, pts.size() - 1): _disc(pts[i], width * 0.5, color, 8)

	func draw_polyline_colors(pts: PackedVector2Array, shades: PackedColorArray, width := -1.0, _antialiased := false) -> void:
		for i in pts.size() - 1: _segment(pts[i], pts[i + 1], shades[i], shades[i + 1], width)

	func draw_rect(rect: Rect2, color: Color, filled := true, width := -1.0, _antialiased := false) -> void:
		var a := rect.position
		var b := rect.position + Vector2(rect.size.x, 0)
		var c := rect.end
		var d := rect.position + Vector2(0, rect.size.y)
		if filled:
			_tri(a, b, c, color, color, color)
			_tri(a, c, d, color, color, color)
			return
		for edge in [[a, b], [b, c], [c, d], [d, a]]: _segment(edge[0], edge[1], color, color, width)

	func draw_circle(at: Vector2, r: float, color: Color, _filled := true, _width := -1.0, _antialiased := false) -> void:
		_disc(at, r, color, 16)

	func draw_arc(at: Vector2, r: float, from: float, to: float, count: int, color: Color, width := -1.0, _antialiased := false) -> void:
		var pts := PackedVector2Array()
		for i in count + 1: pts.append(at + Vector2.from_angle(lerpf(from, to, float(i) / count)) * r)
		draw_polyline(pts, color, width)

	## The mesh of everything painted, or null for nothing.
	func mesh() -> ArrayMesh:
		if points.is_empty(): return null
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_COLOR] = colors
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return out


# ------------------------------------------------- the counter's strokes --

static func lab_piece(c: Object, p: Dictionary) -> void:
	var o: Vector2 = p.get("at", Vector2.ZERO)
	var s := float(p["s"])
	var tilt := float(p.get("tilt", 0.0))
	if tilt != 0.0:   # askew, about its foot
		c.draw_set_transform_matrix(Transform2D(tilt, o) * Transform2D(0.0, -o))
	match String(p["kind"]):
		"wall": lab_wall(c, p)
		"cobweb": lab_cobweb(c, o, s, float(p["dir"]))
		"shelf": lab_shelf(c, o, float(p["x1"]), s)
		"pipe": lab_pipe(c, o, p["tap"], s)
		"counter": lab_counter(c, o, float(p["x1"]), float(p["front"]), float(p["lip"]), s)
		"basin": lab_basin(c, o, s)
		"pot": lab_pot(c, o, s)
		"herb": lab_pot(c, o, s * 0.8)
		"candle": lab_candle(c, o, s)
		"balance": lab_balance(c, o, s)
		"crystal": lab_crystal(c, o, s)
		"beaker": lab_beaker(c, o, s)
		"still": lab_still(c, p)
		"dusty": lab_dusty(c, o, s)
		"jars": lab_jars(c, o, s)
		"books": lab_books(c, o, s)
		"hourglass": lab_hourglass(c, o, s)
		"rack": lab_rack(c, o, s * 0.72)
		"vials": lab_vials(c, o, s)
		"mortar": lab_mortar(c, o, s * 0.7)
		"scrolls": lab_scrolls(c, o, s)
		"bookpile": lab_bookpile(c, o, s)
		"shelljar": lab_shelljar(c, o, s)
		"fern": lab_fern(c, o, s)
		"tallplant": lab_tallplant(c, o, s)
		"bookstand": lab_bookstand(c, o, s)
		"ivy": lab_ivy(c, o, s)
		"sprout": lab_sprout(c, o, s)
		"cactus": lab_cactus(c, o, s)
		"aloe": lab_aloe(c, o, s)
		"bookstack": lab_bookstack(c, o, s)
		"trailing": lab_trailing(c, o, s)
		"back_books": lab_back_books(c, o, s, float(p["tall"]), bool(p.get("flip", false)))
		"back_plant": lab_back_plant(c, o, s, float(p["tall"]), float(p.get("lift", 0.0)))
		"back_scroll": lab_back_scroll(c, o, s, float(p["tall"]))
		"back_jar": lab_back_jar(c, o, s, float(p["tall"]))
		"back_fern": lab_back_fern(c, o, s, float(p["tall"]), float(p.get("lift", 0.0)))
		"back_bottle": lab_back_bottle(c, o, s, float(p["tall"]))
	if tilt != 0.0:
		c.draw_set_transform_matrix(Transform2D.IDENTITY)


static func lab_life(c: Object, b: Dictionary, t: float) -> void:
	var o: Vector2 = b["at"]
	var s := float(b["s"])
	match String(b["kind"]):
		"flame": lab_flame(c, o, float(b["tall"]), s, t, false)
		"blue_flame": lab_flame(c, o, float(b["tall"]), s, t, true)
		"boil": lab_boil(c, o, float(b["r"]), float(b["level"]), s, t)
		"drip": lab_drip(c, o, float(b["surface"]), s, t, float(b["period"]), b["color"])
		"vapor": lab_vapor(c, o, s, t)
		"glint": lab_glint(c, o, s, t)
		"herb": lab_herb(c, o, s, t)
		"bundle": lab_bundle(c, o, s, t)
		"strand": lab_strand(c, b, t)


# ------------------------------------------------------------ the glass --

## A soft shadow under a thing (batched primitives).
static func lab_shadow(c: Object, at: Vector2, rx: float, ry: float) -> void:
	lab_oval(c, at, Vector2(rx, ry), Color(0, 0, 0, 0.22), 16)


# -------------------------------------------------- batched primitives --
# A polygon is a draw call of its own; primitives (up to four points) and
# lines are drawn in one batch with their neighbors (measured, flab3: 200
# triangles one draw call, 200 polygons two hundred). The pieces of flab3
# are drawn with these.

## A filled triangle — as a quad with its last corner twice: a batch holds
## one kind of primitive, and a triangle among quads would start another.
static func lab_tri(c: Object, a: Vector2, b: Vector2, d: Vector2, color: Color) -> void:
	c.draw_primitive(PackedVector2Array([a, b, d, d]), PackedColorArray([color]), PackedVector2Array())


## A straight stroke [param width] wide as a quad (no soft edge; in the
## same batch as the fills round it, which a line would not be).
static func lab_stroke(c: Object, a: Vector2, b: Vector2, width: float, color: Color) -> void:
	var d := b - a
	if d.length_squared() < 0.0001: return
	var n := Vector2(-d.y, d.x).normalized() * maxf(width, 1.0) * 0.5
	c.draw_primitive(PackedVector2Array([a + n, b + n, b - n, a - n]), PackedColorArray([color]), PackedVector2Array())


## A quad [param a] [param b] [param d] [param e] in order: drawn as the
## triangles a-b-d and a-d-e (so [param a] must see the other three).
static func lab_quad(c: Object, a: Vector2, b: Vector2, d: Vector2, e: Vector2, color: Color) -> void:
	c.draw_primitive(PackedVector2Array([a, b, d, e]), PackedColorArray([color]), PackedVector2Array())


## [param poly] filled as a fan from its first point (convex, or seen whole from it).
static func lab_fan(c: Object, poly: PackedVector2Array, color: Color) -> void:
	var cols := PackedColorArray([color])
	var n := poly.size()
	var i := 1
	while i + 2 < n:
		c.draw_primitive(PackedVector2Array([poly[0], poly[i], poly[i + 1], poly[i + 2]]), cols, PackedVector2Array())
		i += 2
	if i + 1 < n:
		c.draw_primitive(PackedVector2Array([poly[0], poly[i], poly[i + 1], poly[i + 1]]), cols, PackedVector2Array())


## A filled ellipse at [param at].
static func lab_oval(c: Object, at: Vector2, radii: Vector2, color: Color, sides := 12) -> void:
	var cols := PackedColorArray([color])
	var step := TAU / sides
	var i := 0
	while i < sides:
		var a0 := Vector2(cos(i * step) * radii.x, sin(i * step) * radii.y)
		var a1 := Vector2(cos((i + 1) * step) * radii.x, sin((i + 1) * step) * radii.y)
		if i + 1 < sides:
			var a2 := Vector2(cos((i + 2) * step) * radii.x, sin((i + 2) * step) * radii.y)
			c.draw_primitive(PackedVector2Array([at, at + a0, at + a1, at + a2]), cols, PackedVector2Array())
		else:
			c.draw_primitive(PackedVector2Array([at, at + a0, at + a1, at + a1]), cols, PackedVector2Array())
		i += 2


## [param poly]'s outline in lines (batched), closed.
static func lab_outline(c: Object, poly: PackedVector2Array, color: Color, width: float) -> void:
	for i in poly.size():
		c.draw_line(poly[i], poly[(i + 1) % poly.size()], color, width, true)


## A point [param v] of a thing's own frame (x along, y down) turned by
## [param angle] about [param base].
static func lab_at(base: Vector2, angle: float, v: Vector2) -> Vector2:
	return base + v.rotated(angle)


static func lab_ring(c: Object, poly: PackedVector2Array, color: Color, width: float) -> void:
	var ring := poly.duplicate()
	ring.append(poly[0])
	c.draw_polyline(ring, color, width, true)


static func lab_glass(c: Object, poly: PackedVector2Array, s: float) -> void:
	c.draw_colored_polygon(poly, LAB_GLASS)
	lab_ring(c, poly, LAB_EDGE, maxf(1.0, 1.4 * s))


static func lab_shine(c: Object, a: Vector2, b: Vector2, s: float) -> void:
	c.draw_line(a, b, Color(1, 1, 1, 0.55), maxf(1.0, 2.0 * s), true)


## [param poly] filled with [param ink] below [param level], its surface lit with [param sheen].
static func lab_liquid(c: Object, poly: PackedVector2Array, level: float, ink: Color, sheen: Color) -> void:
	var below := PackedVector2Array([Vector2(-9999, level), Vector2(9999, level), Vector2(9999, 9999), Vector2(-9999, 9999)])
	var span := Vector2(INF, -INF)
	for part in Geometry2D.intersect_polygons(poly, below):
		c.draw_colored_polygon(part, ink)
		for p in part:
			if absf(p.y - level) < 0.75:
				span.x = minf(span.x, p.x)
				span.y = maxf(span.y, p.x)
	if span.y > span.x + 2.0:
		var r := (span.y - span.x) * 0.5
		c.draw_colored_polygon(ellipse(Vector2(span.x + r, level), Vector2(r, maxf(1.2, r * 0.18)), 20), sheen)


static func lab_ink(letter: String) -> Color:
	return (INK[letter] as Color).lightened(0.05)


## A round-bottom flask: the bulb at [param at], radius [param r], a neck
## [param neck] tall and [param half] half-wide; its outline.
static func lab_round_flask(c: Object, at: Vector2, r: float, neck: float, half: float, level: float, ink: Color,
		sheen: Color, s: float) -> PackedVector2Array:
	var a := asin(clampf(half / r, 0.0, 1.0))
	var foot := at.y - r * cos(a)
	var poly := PackedVector2Array([Vector2(at.x - half, foot - neck)])
	for i in 37:
		var ang := lerpf(-PI * 0.5 - a, -PI * 0.5 - a - (TAU - 2.0 * a), float(i) / 36.0)
		poly.append(at + Vector2(cos(ang), sin(ang)) * r)
	poly.append(Vector2(at.x + half, foot - neck))
	c.draw_colored_polygon(poly, LAB_GLASS)
	lab_liquid(c, poly, level, ink, sheen)
	lab_ring(c, poly, LAB_EDGE, maxf(1.0, 1.4 * s))
	var lip := ellipse(Vector2(at.x, foot - neck), Vector2(half + 1.8 * s, 1.8 * s), 14)
	c.draw_colored_polygon(lip, LAB_GLASS)
	c.draw_polyline(lip, LAB_EDGE, maxf(1.0, 1.1 * s), true)
	var shine := PackedVector2Array()
	for i in 9: shine.append(at + Vector2(cos(lerpf(PI * 1.05, PI * 1.35, i / 8.0)), sin(lerpf(PI * 1.05, PI * 1.35, i / 8.0))) * r * 0.72)
	c.draw_polyline(shine, Color(1, 1, 1, 0.55), maxf(1.0, 2.2 * s), true)
	return poly


## An Erlenmeyer flask [param tall] high on [param o], its ink up to [param fill] of it.
static func lab_erlenmeyer(c: Object, o: Vector2, s: float, tall: float, fill: float, ink: Color, sheen: Color) -> void:
	lab_shadow(c, o + Vector2(0, 1), 28.0 * s * tall / 72.0, 3.0 * s)
	var f := tall / 72.0
	var poly := PackedVector2Array([
		Vector2(o.x - 7.0 * s, o.y - 72.0 * f * s), Vector2(o.x - 7.0 * s, o.y - 52.0 * f * s),
		Vector2(o.x - 28.0 * f * s, o.y - 7.0 * f * s), Vector2(o.x - 27.0 * f * s, o.y - 2.0 * f * s), Vector2(o.x - 24.0 * f * s, o.y),
		Vector2(o.x + 24.0 * f * s, o.y), Vector2(o.x + 27.0 * f * s, o.y - 2.0 * f * s), Vector2(o.x + 28.0 * f * s, o.y - 7.0 * f * s),
		Vector2(o.x + 7.0 * s, o.y - 52.0 * f * s), Vector2(o.x + 7.0 * s, o.y - 72.0 * f * s)])
	c.draw_colored_polygon(poly, LAB_GLASS)
	lab_liquid(c, poly, o.y - tall * s * fill, ink, sheen)
	lab_ring(c, poly, LAB_EDGE, maxf(1.0, 1.4 * s))
	var lip := ellipse(Vector2(o.x, o.y - tall * s), Vector2(9.0 * s, 2.0 * s), 14)
	c.draw_colored_polygon(lip, LAB_GLASS)
	c.draw_polyline(lip, LAB_EDGE, maxf(1.0, 1.1 * s), true)
	lab_shine(c, Vector2(o.x - 13.0 * f * s, o.y - 34.0 * f * s), Vector2(o.x - 20.0 * f * s, o.y - 12.0 * f * s), s)


## A glass tube along [param line] (points), [param half] half-wide at its start and [param end_half] at its end.
static func lab_tube(c: Object, line: PackedVector2Array, half: float, end_half: float, s: float,
		fill := LAB_GLASS) -> void:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in line.size():
		var dir := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		var w := lerpf(half, end_half, float(i) / maxf(1.0, line.size() - 1))
		left.append(line[i] + nrm * w)
		right.append(line[i] - nrm * w)
	var poly := left.duplicate()
	for i in range(right.size() - 1, -1, -1): poly.append(right[i])
	c.draw_colored_polygon(poly, fill)
	c.draw_polyline(left, LAB_EDGE, maxf(1.0, 1.2 * s), true)
	c.draw_polyline(right, LAB_EDGE, maxf(1.0, 1.2 * s), true)


static func lab_bezier(a: Vector2, ctrl: Vector2, b: Vector2, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n + 1:
		var u := float(i) / n
		out.append(a.lerp(ctrl, u).lerp(ctrl.lerp(b, u), u))
	return out


## A leaf from [param at] pointing at [param angle], [param length] long.
static func lab_leaf(c: Object, at: Vector2, angle: float, length: float, width: float, color: Color) -> void:
	var dir := Vector2(cos(angle), sin(angle))
	var nrm := Vector2(-dir.y, dir.x) * width
	var p1 := at + dir * length * 0.3
	var p2 := at + dir * length * 0.68
	var tip := at + dir * length
	lab_tri(c, at, p1 + nrm * 0.82, p1 - nrm * 0.82, color)
	lab_quad(c, p1 + nrm * 0.82, p2 + nrm * 0.84, p2 - nrm * 0.84, p1 - nrm * 0.82, color)
	lab_tri(c, p2 + nrm * 0.84, tip, p2 - nrm * 0.84, color)
	lab_stroke(c, at, at + dir * length * 0.85, 1.0, color.darkened(0.3))


## A heart-shaped leaf (ivy, pothos) from its stalk at [param at] pointing
## at [param angle], [param length] long: two quads; [param vein] a lighter
## line along it.
static func lab_heart(c: Object, at: Vector2, angle: float, length: float, color: Color, vein := Color(0, 0, 0, 0)) -> void:
	var d := Vector2(cos(angle), sin(angle)) * length
	var n := Vector2(-d.y, d.x)
	var notch := at + d * 0.12
	var tip := at + d
	lab_quad(c, notch, at + n * 0.45 - d * 0.04, at + d * 0.42 + n * 0.52, tip, color)
	lab_quad(c, notch, tip, at + d * 0.42 - n * 0.52, at - n * 0.45 - d * 0.04, color)
	if vein.a > 0.0: lab_stroke(c, notch, at + d * 0.8, 1.0, vein)


# ------------------------------------------------------------ the room --

static func lab_counter(c: Object, o: Vector2, x1: float, front: float, lip: float, k: float) -> void:
	var x0 := o.x
	var back := o.y
	var inset := 14.0 * k
	var surface := PackedVector2Array([Vector2(x0 + inset, back), Vector2(x1 - inset, back), Vector2(x1, front), Vector2(x0, front)])
	c.draw_polygon(surface, PackedColorArray([LAB_WOOD.darkened(0.30), LAB_WOOD.darkened(0.30), LAB_WOOD.lightened(0.04),
		LAB_WOOD.lightened(0.04)]))
	for i in 4:
		var f := (i + 0.6) / 4.6
		var y := lerpf(back, front, f)
		var xa := lerpf(x0 + inset, x0, f) + 4.0
		var xb := lerpf(x1 - inset, x1, f) - 4.0
		var pts := PackedVector2Array()
		for j in 41:
			var x := lerpf(xa, xb, j / 40.0)
			pts.append(Vector2(x, y + sin(x * 0.021 + i * 1.9) * 1.3 * k))
		c.draw_polyline(pts, Color(LAB_WOOD_DARK, 0.32), 1.0, true)
	c.draw_line(Vector2(x0 + inset, back), Vector2(x1 - inset, back), Color(LAB_WOOD_DARK, 0.85), 1.5, true)
	c.draw_line(Vector2(x0, front), Vector2(x0 + inset, back), Color(LAB_WOOD_DARK, 0.85), 1.5, true)
	c.draw_line(Vector2(x1, front), Vector2(x1 - inset, back), Color(LAB_WOOD_DARK, 0.85), 1.5, true)
	c.draw_rect(Rect2(x0, front, x1 - x0, lip - front), LAB_WOOD_DARK)
	c.draw_line(Vector2(x0, front + 0.5), Vector2(x1, front + 0.5), LAB_WOOD_LIGHT, 1.5)
	c.draw_line(Vector2(x0, lip - 0.5), Vector2(x1, lip - 0.5), Color(0, 0, 0, 0.45), 1.0)


## The back shelf: a board on three iron brackets, its top at [param o].y.
static func lab_shelf(c: Object, o: Vector2, x1: float, k: float) -> void:
	var thick := 7.0 * k
	c.draw_rect(Rect2(o.x, o.y + thick, x1 - o.x, 3.0 * k), Color(0, 0, 0, 0.12))
	c.draw_rect(Rect2(o.x, o.y, x1 - o.x, thick), LAB_WOOD)
	c.draw_line(Vector2(o.x, o.y + 0.5), Vector2(x1, o.y + 0.5), LAB_WOOD_LIGHT, 1.5)
	c.draw_line(Vector2(o.x, o.y + thick), Vector2(x1, o.y + thick), Color(0, 0, 0, 0.45), 1.0)
	for bx in [o.x + 30.0 * k, (o.x + x1) * 0.5, x1 - 30.0 * k]:
		var b := float(bx)
		var arm := 12.0 * k
		c.draw_colored_polygon(PackedVector2Array([Vector2(b - 2.0 * k, o.y + thick), Vector2(b + arm, o.y + thick),
			Vector2(b - 2.0 * k, o.y + thick + arm)]), LAB_IRON)
		c.draw_line(Vector2(b + arm, o.y + thick), Vector2(b - 2.0 * k, o.y + thick + arm), LAB_IRON_LIGHT, 1.0, true)


static func lab_cobweb(c: Object, corner: Vector2, k: float, dir: float) -> void:
	var r := 38.0 * k
	var ends := PackedVector2Array()
	for i in 5:
		var a := lerpf(0.06, PI * 0.5 - 0.06, i / 4.0)
		var end := corner + Vector2(cos(a) * dir, sin(a)) * r * (0.75 + 0.25 * sin(i * 1.7 + 1.0))
		ends.append(end)
		c.draw_line(corner, end, LAB_WEB, 1.0, true)
	for ring in [0.35, 0.6, 0.85]:
		var pts := PackedVector2Array()
		for i in 5:
			var p := corner.lerp(ends[i], float(ring))
			if i > 0:
				var mid := (pts[pts.size() - 1] + p) * 0.5
				pts.append(mid.lerp(corner, 0.08))
			pts.append(p)
		c.draw_polyline(pts, LAB_WEB, 1.0, true)


## The copper water pipe along the wall from [param o], its elbow and its
## run down to a brass tap whose spout ends at [param tap]; a valve wheel.
static func lab_pipe(c: Object, o: Vector2, tap: Vector2, k: float) -> void:
	var w := 7.0 * k
	var corner := Vector2(tap.x + 8.0 * k, o.y)
	var down := corner + Vector2(0, w)
	var body := tap + Vector2(4.0 * k, -12.0 * k)
	c.draw_line(o, corner - Vector2(w, 0), LAB_COPPER, w)
	c.draw_line(o + Vector2(0, -w * 0.28), corner + Vector2(-w, -w * 0.28), LAB_COPPER_LIGHT, maxf(1.0, w * 0.25))
	c.draw_arc(corner + Vector2(-w, w), w, -PI * 0.5, 0.0, 8, LAB_COPPER, w, true)
	c.draw_line(down, Vector2(corner.x, body.y), LAB_COPPER, w)
	c.draw_line(down + Vector2(-w * 0.28, 0), Vector2(corner.x - w * 0.28, body.y), LAB_COPPER_LIGHT, maxf(1.0, w * 0.25))
	var x := o.x + 70.0 * k
	while x < corner.x - 20.0 * k:
		c.draw_rect(Rect2(x - 1.5 * k, o.y - w * 0.62, 3.0 * k, w * 1.24), LAB_COPPER.darkened(0.30))
		c.draw_rect(Rect2(x + 8.0 * k, o.y - w * 0.5 - 2.0 * k, 4.0 * k, w + 4.0 * k), Color(LAB_IRON, 0.85))
		x += 150.0 * k
	var wheel := Vector2(corner.x, lerpf(down.y, body.y, 0.4))
	for i in 4:
		var a := i * PI * 0.25
		c.draw_line(wheel - Vector2(cos(a), sin(a)) * 7.0 * k, wheel + Vector2(cos(a), sin(a)) * 7.0 * k, LAB_BRASS, maxf(1.0, 1.4 * k), true)
	c.draw_arc(wheel, 7.0 * k, 0.0, TAU, 20, LAB_BRASS.darkened(0.15), maxf(1.0, 2.0 * k), true)
	c.draw_circle(wheel, 2.2 * k, LAB_BRASS_LIGHT)
	# the tap: a brass body, its handle, its spout bent down
	c.draw_rect(Rect2(body.x - 3.0 * k, body.y - 5.0 * k, corner.x - body.x + 6.0 * k, 9.0 * k), LAB_BRASS)
	c.draw_line(Vector2(body.x - 3.0 * k, body.y - 5.0 * k), Vector2(corner.x + 3.0 * k, body.y - 5.0 * k), LAB_BRASS_LIGHT, 1.0)
	c.draw_line(Vector2(body.x + 2.0 * k, body.y - 5.0 * k), Vector2(body.x + 2.0 * k, body.y - 11.0 * k), LAB_BRASS.darkened(0.2), maxf(1.0, 2.0 * k))
	c.draw_line(Vector2(body.x - 4.0 * k, body.y - 11.0 * k), Vector2(body.x + 8.0 * k, body.y - 11.0 * k), LAB_BRASS, maxf(1.5, 3.0 * k), true)
	c.draw_polyline(lab_bezier(Vector2(body.x - 1.0 * k, body.y), Vector2(tap.x, body.y), tap, 6), LAB_BRASS, maxf(1.5, 3.6 * k), true)


static func lab_basin(c: Object, o: Vector2, k: float) -> void:
	lab_shadow(c, o + Vector2(0, 1), 22.0 * k, 3.0 * k)
	var rim := Vector2(o.x, o.y - 12.0 * k)
	var bowl := PackedVector2Array()
	for i in 17: bowl.append(rim + Vector2(cos(PI * i / 16.0) * 20.0 * k, sin(PI * i / 16.0) * 12.0 * k))
	c.draw_colored_polygon(bowl, LAB_STONE.darkened(0.10))
	c.draw_colored_polygon(ellipse(rim, Vector2(20.0 * k, 4.5 * k), 20), LAB_STONE.darkened(0.45))
	c.draw_colored_polygon(ellipse(rim + Vector2(0, 1.0 * k), Vector2(16.0 * k, 3.2 * k), 20), LAB_WATER)
	c.draw_polyline(ellipse(rim, Vector2(20.0 * k, 4.5 * k), 20), LAB_STONE.lightened(0.25), maxf(1.0, 1.6 * k), true)


# ---------------------------------------------------- the counter's things --

## A flower pot standing on [param o], 20 high at [param s] 1, its rim 26
## wide, of [param clay] (terracotta unless glazed).
static func lab_pot(c: Object, o: Vector2, s: float, clay := LAB_CLAY) -> void:
	lab_shadow(c, o + Vector2(0, 1), 13.0 * s, 2.5 * s)
	var pot := PackedVector2Array([Vector2(o.x - 11.0 * s, o.y - 16.0 * s), Vector2(o.x + 11.0 * s, o.y - 16.0 * s),
		Vector2(o.x + 8.0 * s, o.y), Vector2(o.x - 8.0 * s, o.y)])
	c.draw_primitive(pot, PackedColorArray([clay.lightened(0.12), clay.darkened(0.25), clay.darkened(0.30), clay]), PackedVector2Array())
	c.draw_rect(Rect2(o.x - 13.0 * s, o.y - 20.0 * s, 26.0 * s, 5.0 * s), clay.darkened(0.08))
	c.draw_line(Vector2(o.x - 13.0 * s, o.y - 20.0 * s), Vector2(o.x + 13.0 * s, o.y - 20.0 * s), clay.lightened(0.3), 1.0)
	lab_oval(c, Vector2(o.x, o.y - 20.0 * s), Vector2(11.0 * s, 2.2 * s), Color8(58, 40, 28), 12)


static func lab_candle(c: Object, o: Vector2, s: float) -> void:
	lab_shadow(c, o + Vector2(0, 1), 11.0 * s, 2.5 * s)
	c.draw_arc(o + Vector2(10.0 * s, -3.0 * s), 3.5 * s, -PI * 0.5, PI * 0.5, 10, LAB_BRASS.darkened(0.2), maxf(1.0, 1.6 * s), true)
	c.draw_colored_polygon(ellipse(o + Vector2(0, -2.0 * s), Vector2(10.0 * s, 3.0 * s), 18), LAB_BRASS)
	c.draw_polyline(ellipse(o + Vector2(0, -2.0 * s), Vector2(10.0 * s, 3.0 * s), 18), LAB_BRASS.darkened(0.3), 1.0, true)
	var wax := Rect2(o.x - 3.6 * s, o.y - 20.0 * s, 7.2 * s, 17.0 * s)
	c.draw_rect(wax, LAB_WAX)
	c.draw_rect(Rect2(wax.position + Vector2(4.6 * s, 0), Vector2(2.6 * s, wax.size.y)), LAB_WAX.darkened(0.12))
	c.draw_colored_polygon(ellipse(Vector2(o.x, wax.position.y), Vector2(3.6 * s, 1.2 * s), 12), LAB_WAX.lightened(0.3))
	for d in [[-3.6, 7.0], [3.6, 4.0]]:
		var x := o.x + float(d[0]) * s
		var tip := wax.position.y + float(d[1]) * s
		c.draw_colored_polygon(PackedVector2Array([Vector2(x - 1.2 * s, wax.position.y), Vector2(x + 1.2 * s, wax.position.y),
			Vector2(x + 1.0 * s, tip), Vector2(x, tip + 1.6 * s), Vector2(x - 1.0 * s, tip)]), LAB_WAX.lightened(0.15))
	c.draw_line(Vector2(o.x, wax.position.y), Vector2(o.x, wax.position.y - 2.5 * s), Color8(40, 30, 20), maxf(1.0, 1.2 * s))


static func lab_balance(c: Object, o: Vector2, s: float) -> void:
	lab_shadow(c, o + Vector2(0, 1), 26.0 * s, 3.0 * s)
	c.draw_rect(Rect2(o.x - 22.0 * s, o.y - 6.0 * s, 44.0 * s, 6.0 * s), LAB_WOOD_DARK)
	c.draw_line(Vector2(o.x - 22.0 * s, o.y - 6.0 * s), Vector2(o.x + 22.0 * s, o.y - 6.0 * s), LAB_WOOD_LIGHT, 1.0)
	for i in 3:
		var wx := o.x + 10.0 * s + i * 4.5 * s
		var wh := (5.0 - i) * s
		c.draw_rect(Rect2(wx - 1.6 * s, o.y - 6.0 * s - wh, 3.2 * s, wh), LAB_BRASS)
	var pivot := Vector2(o.x, o.y - 50.0 * s)
	c.draw_line(Vector2(o.x, o.y - 6.0 * s), pivot, LAB_BRASS, maxf(1.5, 3.0 * s))
	c.draw_line(Vector2(o.x - 1.0 * s, o.y - 6.0 * s), pivot - Vector2(1.0 * s, 0), LAB_BRASS_LIGHT, 1.0)
	var tilt := -0.06
	var arm := Vector2(cos(tilt), sin(tilt)) * 27.0 * s
	var ends := [pivot - arm, pivot + arm]
	c.draw_line(ends[0], ends[1], LAB_BRASS, maxf(1.5, 2.6 * s), true)
	c.draw_line(pivot, pivot + Vector2(0, 12.0 * s), LAB_IRON, maxf(1.0, 1.2 * s), true)
	c.draw_circle(pivot, 3.0 * s, LAB_BRASS_LIGHT)
	c.draw_circle(pivot + Vector2(0, -5.0 * s), 2.0 * s, LAB_BRASS)
	for side in 2:
		var end: Vector2 = ends[side]
		var pan := end + Vector2(0, 30.0 * s)
		c.draw_line(end, pan + Vector2(-10.0 * s, 0), Color(LAB_IRON, 0.8), 1.0, true)
		c.draw_line(end, pan + Vector2(10.0 * s, 0), Color(LAB_IRON, 0.8), 1.0, true)
		c.draw_circle(end, 1.8 * s, LAB_BRASS.darkened(0.2))
		var dish := PackedVector2Array()
		for i in 11: dish.append(pan + Vector2(cos(PI * i / 10.0) * 11.0 * s, sin(PI * i / 10.0) * 4.0 * s))
		c.draw_colored_polygon(dish, LAB_BRASS)
		c.draw_line(pan + Vector2(-11.0 * s, 0), pan + Vector2(11.0 * s, 0), LAB_BRASS_LIGHT, maxf(1.0, 1.4 * s), true)
		if side == 0:
			c.draw_colored_polygon(ellipse(pan + Vector2(0, -1.5 * s), Vector2(6.0 * s, 2.6 * s), 12), PARCHMENT)
		else:
			c.draw_rect(Rect2(pan + Vector2(-5.0 * s, -5.0 * s), Vector2(4.0 * s, 5.0 * s)), LAB_BRASS.darkened(0.15))
			c.draw_rect(Rect2(pan + Vector2(1.0 * s, -3.5 * s), Vector2(3.0 * s, 3.5 * s)), LAB_BRASS.darkened(0.15))


## A crystal cluster on a small wooden stand, glowing softly.
static func lab_crystal(c: Object, o: Vector2, s: float) -> void:
	lab_shadow(c, o + Vector2(0, 1), 14.0 * s, 2.5 * s)
	c.draw_colored_polygon(ellipse(o + Vector2(0, -22.0 * s), Vector2(22.0 * s, 22.0 * s), 24), Color(LAB_CRYSTAL_LIGHT, 0.16))
	c.draw_rect(Rect2(o.x - 11.0 * s, o.y - 6.0 * s, 22.0 * s, 6.0 * s), LAB_WOOD_DARK)
	c.draw_colored_polygon(ellipse(o + Vector2(0, -6.0 * s), Vector2(11.0 * s, 2.4 * s), 14), LAB_WOOD)
	for spec in [[-7.0, -0.42, 18.0, 4.0], [7.0, 0.40, 22.0, 4.5], [-3.0, -0.14, 32.0, 5.5], [3.5, 0.16, 38.0, 6.0], [0.0, 0.02, 26.0, 5.0]]:
		var foot := o + Vector2(float(spec[0]) * s, -6.0 * s)
		var ang := float(spec[1])
		var up := Vector2(sin(ang), -cos(ang))
		var side := Vector2(-up.y, up.x)
		var tall := float(spec[2]) * s
		var w := float(spec[3]) * s
		var shoulder := foot + up * (tall - w * 1.4)
		var apex := foot + up * tall
		c.draw_colored_polygon(PackedVector2Array([foot - side * w, foot, shoulder, apex, shoulder - side * w]), LAB_CRYSTAL_LIGHT.lerp(LAB_CRYSTAL, 0.35))
		c.draw_colored_polygon(PackedVector2Array([foot, foot + side * w, shoulder + side * w, apex, shoulder]), LAB_CRYSTAL)
		lab_ring(c, PackedVector2Array([foot - side * w, shoulder - side * w, apex, shoulder + side * w, foot + side * w]),
			Color(LAB_CRYSTAL.darkened(0.45), 0.9), 1.0)
		c.draw_line(foot, shoulder, Color(1, 1, 1, 0.35), 1.0, true)


## A beaker of green ink on a tripod over a spirit lamp.
static func lab_beaker(c: Object, o: Vector2, s: float) -> void:
	lab_shadow(c, o + Vector2(0, 1), 15.0 * s, 2.5 * s)
	var lamp := ellipse(Vector2(o.x, o.y - 6.0 * s), Vector2(8.0 * s, 6.0 * s), 18)
	c.draw_colored_polygon(lamp, LAB_GLASS)
	lab_liquid(c, lamp, o.y - 5.0 * s, LAB_WAX.darkened(0.1), LAB_WAX)
	c.draw_polyline(lamp, LAB_EDGE, maxf(1.0, 1.2 * s), true)
	c.draw_rect(Rect2(o.x - 2.5 * s, o.y - 15.0 * s, 5.0 * s, 4.0 * s), LAB_BRASS)
	for dx in [-13.0, 13.0]:
		c.draw_line(Vector2(o.x + float(dx) * s, o.y), Vector2(o.x + float(dx) * 0.75 * s, o.y - 27.0 * s), LAB_IRON, maxf(1.0, 1.8 * s), true)
	var bottom := o.y - 28.0 * s
	var cup := PackedVector2Array([Vector2(o.x - 9.0 * s, bottom - 22.0 * s), Vector2(o.x - 9.0 * s, bottom - 1.5 * s),
		Vector2(o.x - 7.5 * s, bottom), Vector2(o.x + 7.5 * s, bottom), Vector2(o.x + 9.0 * s, bottom - 1.5 * s), Vector2(o.x + 9.0 * s, bottom - 22.0 * s)])
	c.draw_colored_polygon(cup, LAB_GLASS)
	lab_liquid(c, cup, bottom - 9.0 * s, lab_ink("G"), SHEEN["G"])
	lab_ring(c, cup, LAB_EDGE, maxf(1.0, 1.3 * s))
	c.draw_line(Vector2(o.x - 9.0 * s, bottom - 22.0 * s), Vector2(o.x - 11.5 * s, bottom - 24.0 * s), LAB_EDGE, maxf(1.0, 1.3 * s), true)
	lab_shine(c, Vector2(o.x - 6.0 * s, bottom - 19.0 * s), Vector2(o.x - 6.0 * s, bottom - 4.0 * s), s * 0.7)
	c.draw_line(Vector2(o.x - 12.0 * s, o.y - 27.5 * s), Vector2(o.x + 12.0 * s, o.y - 27.5 * s), LAB_IRON, maxf(1.0, 2.0 * s), true)


## THE STILL after the owner's arrangement (a classic distillation set):
## the clamp stand, the burner, the receiver, the condenser and its hoses,
## the side arm, the flask, the stopper, the thermometer, the clamp.
static func lab_still(c: Object, p: Dictionary) -> void:
	var s := float(p["s"])
	var flask: Vector2 = p["flask"]
	var r := float(p["r"])
	var half := float(p["neck"])
	var q: Vector2 = p["receiver"]
	var base := q.y
	var rod_x := float(p["rod_x"])
	var neck_top := float(p["neck_top"])
	# the clamp stand: a heavy round foot, a tall rod
	lab_shadow(c, Vector2(rod_x, base + 1.0), 28.0 * s, 4.0 * s)
	c.draw_colored_polygon(ellipse(Vector2(rod_x, base - 3.0 * s), Vector2(24.0 * s, 5.5 * s), 24), LAB_IRON)
	var dome := PackedVector2Array()
	for i in 13: dome.append(Vector2(rod_x, base - 4.0 * s) + Vector2(cos(PI + PI * i / 12.0) * 17.0 * s, sin(PI + PI * i / 12.0) * 7.0 * s))
	c.draw_colored_polygon(dome, LAB_IRON.lightened(0.08))
	c.draw_polyline(dome, LAB_IRON_LIGHT, 1.0, true)
	c.draw_line(Vector2(rod_x, base - 9.0 * s), Vector2(rod_x, float(p["rod_top"])), LAB_IRON, maxf(2.0, 4.0 * s))
	c.draw_line(Vector2(rod_x - 1.0 * s, base - 9.0 * s), Vector2(rod_x - 1.0 * s, float(p["rod_top"])), LAB_IRON_LIGHT, 1.0)
	c.draw_circle(Vector2(rod_x, float(p["rod_top"])), 2.4 * s, LAB_IRON)
	# the burner, its gas hose along the counter
	var bt := float(p["burner_top"])
	c.draw_polyline(lab_bezier(Vector2(flask.x - 8.0 * s, base - 3.0 * s), Vector2(flask.x - 20.0 * s, base + 1.0 * s),
		Vector2(flask.x - 30.0 * s, base - 1.0 * s), 6), LAB_RUBBER, maxf(1.5, 3.0 * s), true)
	c.draw_colored_polygon(ellipse(Vector2(flask.x, base - 2.0 * s), Vector2(11.0 * s, 3.5 * s), 16), LAB_IRON)
	c.draw_rect(Rect2(flask.x - 3.0 * s, bt, 6.0 * s, base - 4.0 * s - bt), LAB_BRASS)
	c.draw_line(Vector2(flask.x - 1.5 * s, bt), Vector2(flask.x - 1.5 * s, base - 4.0 * s), LAB_BRASS_LIGHT, 1.0)
	c.draw_rect(Rect2(flask.x - 4.0 * s, base - 13.0 * s, 8.0 * s, 4.0 * s), LAB_BRASS.darkened(0.25))
	# the receiver on the counter, pale distillate in it
	lab_erlenmeyer(c, q, s, 58.0, 0.22, Color(0.62, 0.80, 1.0, 0.85), Color(0.86, 0.94, 1.0))
	# the condenser: a tube in a water jacket, sloping down to the receiver
	var c0: Vector2 = p["c0"]
	var c1: Vector2 = p["c1"]
	var axis := c1 - c0
	var dir := axis.normalized()
	var nrm := Vector2(-dir.y, dir.x)
	if nrm.y < 0.0: nrm = -nrm   # nrm points down
	var out_at := c0 + axis * 0.18 - nrm * 8.0 * s
	var in_at := c0 + axis * 0.84 + nrm * 8.0 * s
	# the cooling hoses: water in at the low end, out at the high end
	c.draw_line(out_at, out_at - nrm * 4.0 * s, LAB_EDGE, maxf(1.5, 3.0 * s), true)
	c.draw_polyline(lab_bezier(out_at - nrm * 4.0 * s, out_at + Vector2(0, -16.0 * s), out_at + Vector2(-14.0 * s, -18.0 * s), 8),
		LAB_RUBBER, maxf(2.0, 4.0 * s), true)
	c.draw_line(in_at, in_at + nrm * 4.0 * s, LAB_EDGE, maxf(1.5, 3.0 * s), true)
	c.draw_polyline(lab_bezier(in_at + nrm * 4.0 * s, in_at + Vector2(0, 16.0 * s), in_at + Vector2(9.0 * s, 20.0 * s), 8),
		LAB_RUBBER, maxf(2.0, 4.0 * s), true)
	var j0 := c0 + axis * 0.08
	var j1 := c0 + axis * 0.94
	var inner := 2.2 * s
	var wide := 8.0 * s
	var jacket := PackedVector2Array([j0 - nrm * inner, j0 + dir * 6.0 * s - nrm * wide, j1 - dir * 6.0 * s - nrm * wide, j1 - nrm * inner,
		j1 + nrm * inner, j1 - dir * 6.0 * s + nrm * wide, j0 + dir * 6.0 * s + nrm * wide, j0 + nrm * inner])
	# the tube and the adapter bent down into the receiver's mouth
	var tip: Vector2 = p["tip"]
	var bend := c1 + dir * 8.0 * s
	lab_tube(c, PackedVector2Array([c0 - dir * 2.0 * s, bend]), inner, inner, s)
	lab_tube(c, lab_bezier(bend, Vector2(tip.x, bend.y + 2.0 * s), tip, 8), inner, inner * 0.8, s)
	c.draw_colored_polygon(jacket, LAB_WATER)
	lab_ring(c, jacket, LAB_EDGE, maxf(1.0, 1.4 * s))
	c.draw_line(j0 + dir * 5.0 * s - nrm * inner, j1 - dir * 5.0 * s - nrm * inner, Color(LAB_EDGE, 0.55), 1.0, true)
	c.draw_line(j0 + dir * 5.0 * s + nrm * inner, j1 - dir * 5.0 * s + nrm * inner, Color(LAB_EDGE, 0.55), 1.0, true)
	c.draw_line(j0 + dir * 8.0 * s - nrm * (wide - 2.5 * s), j1 - dir * 8.0 * s - nrm * (wide - 2.5 * s), Color(1, 1, 1, 0.6), maxf(1.0, 1.6 * s), true)
	# the side arm from the neck into the condenser
	lab_tube(c, PackedVector2Array([Vector2(flask.x, (p["arm"] as Vector2).y), c0 + dir * 4.0 * s]), inner, inner, s)
	# the flask of blue ink, its stopper and the thermometer standing out of it
	lab_round_flask(c, flask, r, float(p["bulb_top"]) - neck_top, half, float(p["level"]), lab_ink("U"), SHEEN["U"], s)
	var stopper_top := float(p["stopper_top"])
	if bool(p["thermometer"]):
		var ttop := float(p["thermo_top"])
		var tube := PackedVector2Array([Vector2(flask.x - 1.8 * s, ttop + 1.8 * s), Vector2(flask.x + 1.8 * s, ttop + 1.8 * s),
			Vector2(flask.x + 1.8 * s, neck_top + 14.0 * s), Vector2(flask.x - 1.8 * s, neck_top + 14.0 * s)])
		c.draw_colored_polygon(tube, Color(1, 1, 1, 0.55))
		c.draw_colored_polygon(ellipse(Vector2(flask.x, ttop + 1.8 * s), Vector2(1.8 * s, 1.8 * s), 10), Color(1, 1, 1, 0.55))
		lab_ring(c, tube, Color(LAB_EDGE, 0.7), 1.0)
		var red := Color8(200, 40, 34)
		c.draw_line(Vector2(flask.x, neck_top + 14.0 * s), Vector2(flask.x, lerpf(neck_top, ttop, 0.62)), red, maxf(1.0, 1.3 * s))
		c.draw_circle(Vector2(flask.x, neck_top + 14.0 * s), 2.4 * s, red)
		var y := neck_top - 14.0 * s
		while y > ttop + 6.0 * s:
			c.draw_line(Vector2(flask.x + 1.8 * s, y), Vector2(flask.x + 4.0 * s, y), Color(LAB_EDGE, 0.6), 1.0)
			y -= 7.0 * s
	var stopper := PackedVector2Array([Vector2(flask.x - half - 1.8 * s, stopper_top), Vector2(flask.x + half + 1.8 * s, stopper_top),
		Vector2(flask.x + half + 0.4 * s, neck_top + 1.5 * s), Vector2(flask.x - half - 0.4 * s, neck_top + 1.5 * s)])
	c.draw_colored_polygon(stopper, Color8(92, 44, 36))
	c.draw_line(Vector2(flask.x - half - 1.4 * s, stopper_top + 2.0 * s), Vector2(flask.x - half, neck_top), Color(1, 1, 1, 0.25), 1.0, true)
	# the clamp from the rod round the neck
	var clamp_y := neck_top + 20.0 * s
	c.draw_rect(Rect2(rod_x - 4.0 * s, clamp_y - 4.0 * s, 8.0 * s, 8.0 * s), LAB_IRON.lightened(0.15))
	c.draw_line(Vector2(rod_x, clamp_y), Vector2(flask.x - half - 3.0 * s, clamp_y), LAB_IRON, maxf(1.5, 3.0 * s))
	c.draw_circle(Vector2(rod_x + 7.0 * s, clamp_y - 3.5 * s), 2.0 * s, LAB_IRON_LIGHT)
	c.draw_rect(Rect2(flask.x - half - 3.0 * s, clamp_y - 3.5 * s, (half + 3.0 * s) * 2.0, 7.0 * s), LAB_BRASS)
	c.draw_rect(Rect2(flask.x - half - 3.0 * s, clamp_y - 3.5 * s, (half + 3.0 * s) * 2.0, 7.0 * s), Color(LAB_EDGE, 0.6), false, 1.0)


# ------------------------------------------------------ the back shelf --

## A bottle's outline on [param o]: a body [param half] half-wide and [param body] tall, a neck.
static func lab_bottle(o: Vector2, half: float, body: float, neck_half: float, neck: float) -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2(o.x - neck_half, o.y - body - neck), Vector2(o.x - neck_half, o.y - body - neck * 0.35)])
	for i in 6:
		var a := PI * 0.5 * i / 5.0
		pts.append(Vector2(o.x - neck_half - (half - neck_half) * sin(a), o.y - body - neck * 0.35 * cos(a)))
	pts.append(Vector2(o.x - half, o.y - 1.5))
	pts.append(Vector2(o.x - half + 2.0, o.y))
	pts.append(Vector2(o.x + half - 2.0, o.y))
	pts.append(Vector2(o.x + half, o.y - 1.5))
	for i in range(5, -1, -1):
		var a := PI * 0.5 * i / 5.0
		pts.append(Vector2(o.x + neck_half + (half - neck_half) * sin(a), o.y - body - neck * 0.35 * cos(a)))
	pts.append(Vector2(o.x + neck_half, o.y - body - neck * 0.35))
	pts.append(Vector2(o.x + neck_half, o.y - body - neck))
	return pts


static func lab_dusty(c: Object, o: Vector2, s: float) -> void:
	var green := lab_bottle(o + Vector2(-8.0 * s, 0), 7.0 * s, 26.0 * s, 2.4 * s, 14.0 * s)
	c.draw_colored_polygon(green, Color8(42, 74, 50, 235))
	lab_ring(c, green, LAB_EDGE, 1.0)
	c.draw_rect(Rect2(o.x - 10.6 * s, o.y - 42.0 * s, 5.2 * s, 4.0 * s), LAB_CORK)
	lab_shine(c, o + Vector2(-12.0 * s, -22.0 * s), o + Vector2(-12.0 * s, -5.0 * s), s * 0.6)
	var brown := lab_bottle(o + Vector2(9.0 * s, 0), 8.0 * s, 16.0 * s, 3.0 * s, 9.0 * s)
	c.draw_colored_polygon(brown, Color8(96, 58, 30, 235))
	lab_ring(c, brown, LAB_EDGE, 1.0)
	c.draw_rect(Rect2(o.x + 5.8 * s, o.y - 28.0 * s, 6.4 * s, 3.5 * s), LAB_CORK)
	for poly in [green, brown]:
		var dust := PackedVector2Array()
		for p in poly:
			if p.y < o.y - 14.0 * s: dust.append(p)
		if dust.size() >= 3: c.draw_colored_polygon(dust, Color(0.85, 0.84, 0.80, 0.30))
	c.draw_line(o + Vector2(-8.0 * s, -38.0 * s), o + Vector2(9.0 * s, -25.0 * s), LAB_WEB, 1.0, true)
	c.draw_line(o + Vector2(-8.0 * s, -33.0 * s), o + Vector2(12.0 * s, -21.0 * s), LAB_WEB, 1.0, true)
	c.draw_line(o + Vector2(0.0, -34.5 * s), o + Vector2(2.0 * s, -26.0 * s), LAB_WEB, 1.0, true)


static func lab_jars(c: Object, o: Vector2, s: float) -> void:
	var fills := [Color8(112, 120, 64), Color8(172, 44, 32), Color8(232, 226, 210)]
	for i in 3:
		var at := o + Vector2((i - 1) * 22.0 * s, 0)
		var jar := lab_bottle(at, 9.0 * s, 22.0 * s, 6.0 * s, 6.0 * s)
		c.draw_colored_polygon(jar, LAB_GLASS)
		lab_liquid(c, jar, at.y - 16.0 * s, fills[i], (fills[i] as Color).lightened(0.25))
		lab_ring(c, jar, LAB_EDGE, maxf(1.0, 1.2 * s))
		c.draw_rect(Rect2(at.x - 7.0 * s, at.y - 32.0 * s, 14.0 * s, 4.5 * s), LAB_BRASS if i != 1 else LAB_CORK)
		c.draw_rect(Rect2(at.x - 6.5 * s, at.y - 15.0 * s, 13.0 * s, 9.0 * s), PARCHMENT)
		c.draw_rect(Rect2(at.x - 6.5 * s, at.y - 15.0 * s, 13.0 * s, 9.0 * s), Color(LAB_EDGE, 0.5), false, 1.0)
		c.draw_line(Vector2(at.x - 4.0 * s, at.y - 12.0 * s), Vector2(at.x + 4.0 * s, at.y - 12.0 * s), Color(0.2, 0.15, 0.1, 0.7), 1.0)
		c.draw_line(Vector2(at.x - 4.0 * s, at.y - 9.0 * s), Vector2(at.x + 1.5 * s, at.y - 9.0 * s), Color(0.2, 0.15, 0.1, 0.7), 1.0)
		lab_shine(c, at + Vector2(-7.0 * s, -20.0 * s), at + Vector2(-7.0 * s, -17.0 * s), s * 0.6)


static func lab_books(c: Object, o: Vector2, s: float) -> void:
	var colors := [Color8(110, 32, 30), Color8(40, 72, 48), Color8(96, 64, 36)]
	var y := o.y
	for i in 3:
		var w := (40.0 - i * 4.0) * s
		var x := o.x - 6.0 * s - w * 0.5 + (i % 2) * 3.0 * s
		var book := Rect2(x, y - 7.0 * s, w, 7.0 * s)
		c.draw_rect(book, colors[i])
		c.draw_rect(Rect2(x + w - 3.0 * s, y - 6.0 * s, 3.0 * s, 5.0 * s), PARCHMENT)
		c.draw_line(Vector2(x + 5.0 * s, y - 7.0 * s), Vector2(x + 5.0 * s, y), LAB_BRASS_LIGHT, 1.0)
		c.draw_line(Vector2(x + 8.0 * s, y - 7.0 * s), Vector2(x + 8.0 * s, y), LAB_BRASS_LIGHT, 1.0)
		c.draw_rect(book, Color(0, 0, 0, 0.45), false, 1.0)
		y -= 7.0 * s
	var lean := -0.18
	var up := Vector2(sin(lean), -cos(lean))
	var side := Vector2(-up.y, up.x)
	var foot := o + Vector2(19.0 * s, 0)
	var standing := PackedVector2Array([foot, foot + side * 8.0 * s, foot + side * 8.0 * s + up * 32.0 * s, foot + up * 32.0 * s])
	c.draw_colored_polygon(standing, Color8(44, 52, 96))
	lab_ring(c, standing, Color(0, 0, 0, 0.45), 1.0)
	c.draw_line(foot + up * 6.0 * s + side * 0.5 * s, foot + up * 6.0 * s + side * 7.5 * s, LAB_BRASS_LIGHT, 1.0)
	c.draw_line(foot + up * 26.0 * s + side * 0.5 * s, foot + up * 26.0 * s + side * 7.5 * s, LAB_BRASS_LIGHT, 1.0)
	var mark := foot + up * 32.0 * s + side * 4.0 * s
	c.draw_polyline(PackedVector2Array([mark, mark + Vector2(1.5 * s, 8.0 * s), mark + Vector2(0.5 * s, 16.0 * s)]), Color8(190, 30, 40), maxf(1.0, 1.6 * s), true)


static func lab_hourglass(c: Object, o: Vector2, s: float) -> void:
	c.draw_rect(Rect2(o.x - 10.0 * s, o.y - 3.0 * s, 20.0 * s, 3.0 * s), LAB_WOOD_DARK)
	c.draw_rect(Rect2(o.x - 10.0 * s, o.y - 32.0 * s, 20.0 * s, 3.0 * s), LAB_WOOD_DARK)
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	for i in 9:
		var f := i / 8.0
		var w := lerpf(7.0, 1.2, pow(f, 0.7)) * s
		top.append(Vector2(o.x - w, o.y - 29.0 * s + f * 13.0 * s))
		bottom.append(Vector2(o.x - w, o.y - 3.0 * s - f * 13.0 * s))
	for i in range(8, -1, -1):
		var f := i / 8.0
		var w := lerpf(7.0, 1.2, pow(f, 0.7)) * s
		top.append(Vector2(o.x + w, o.y - 29.0 * s + f * 13.0 * s))
		bottom.append(Vector2(o.x + w, o.y - 3.0 * s - f * 13.0 * s))
	var sand := Color8(214, 180, 110)
	for bulb in [top, bottom]: c.draw_colored_polygon(bulb, LAB_GLASS)
	lab_liquid(c, bottom, o.y - 9.0 * s, sand, sand.lightened(0.2))
	lab_liquid(c, top, o.y - 19.0 * s, sand, sand.lightened(0.2))
	c.draw_line(Vector2(o.x, o.y - 16.0 * s), Vector2(o.x, o.y - 9.0 * s), sand, 1.0)
	for bulb in [top, bottom]: lab_ring(c, bulb, LAB_EDGE, 1.0)
	for dx in [-9.0, 9.0]:
		c.draw_line(Vector2(o.x + float(dx) * s, o.y - 29.0 * s), Vector2(o.x + float(dx) * s, o.y - 3.0 * s), LAB_WOOD, maxf(1.0, 1.8 * s))


## A wooden rack of five test tubes, one of each ink.
static func lab_rack(c: Object, o: Vector2, s: float) -> void:
	lab_shadow(c, o + Vector2(0, 1), 38.0 * s, 3.5 * s)
	c.draw_rect(Rect2(o.x - 36.0 * s, o.y - 5.0 * s, 72.0 * s, 5.0 * s), LAB_WOOD)
	c.draw_rect(Rect2(o.x - 35.0 * s, o.y - 38.0 * s, 4.0 * s, 34.0 * s), LAB_WOOD_DARK)
	c.draw_rect(Rect2(o.x + 31.0 * s, o.y - 38.0 * s, 4.0 * s, 34.0 * s), LAB_WOOD_DARK)
	c.draw_rect(Rect2(o.x - 33.0 * s, o.y - 18.0 * s, 66.0 * s, 3.0 * s), LAB_WOOD_DARK)
	var levels := [0.55, 0.72, 0.46, 0.82, 0.62]
	for i in 5:
		var x := o.x + (i - 2) * 13.0 * s
		var top := o.y - 66.0 * s
		var bottom := o.y - 8.0 * s
		var half := 4.5 * s
		var tube := PackedVector2Array([Vector2(x - half, top), Vector2(x - half, bottom - half)])
		for j in 9: tube.append(Vector2(x + cos(PI - PI * j / 8.0) * half, bottom - half + sin(PI - PI * j / 8.0) * half))
		tube.append(Vector2(x + half, top))
		c.draw_colored_polygon(tube, LAB_GLASS)
		var letter: String = COLORS[i]
		lab_liquid(c, tube, lerpf(bottom, top, float(levels[i])), lab_ink(letter), SHEEN[letter])
		c.draw_polyline(tube, LAB_EDGE, maxf(1.0, 1.2 * s), true)
		c.draw_line(Vector2(x - half - 1.0 * s, top), Vector2(x + half + 1.0 * s, top), LAB_EDGE, maxf(1.0, 1.4 * s), true)
	c.draw_rect(Rect2(o.x - 37.0 * s, o.y - 40.0 * s, 74.0 * s, 6.0 * s), LAB_WOOD)
	c.draw_line(Vector2(o.x - 37.0 * s, o.y - 40.0 * s), Vector2(o.x + 37.0 * s, o.y - 40.0 * s), LAB_WOOD_LIGHT, 1.0)
	c.draw_line(Vector2(o.x - 37.0 * s, o.y - 34.0 * s), Vector2(o.x + 37.0 * s, o.y - 34.0 * s), Color(0, 0, 0, 0.35), 1.0)


## Corked vials of the five inks.
static func lab_vials(c: Object, o: Vector2, s: float) -> void:
	for i in 5:
		var letter: String = COLORS[i]
		var x := o.x + (i - 2) * 11.0 * s
		var tall := (34.0 + (i % 2) * 8.0) * s
		var half := 4.5 * s
		var vial := PackedVector2Array([Vector2(x - half * 0.6, o.y - tall), Vector2(x - half * 0.6, o.y - tall + 5.0 * s),
			Vector2(x - half, o.y - tall + 8.0 * s), Vector2(x - half, o.y), Vector2(x + half, o.y),
			Vector2(x + half, o.y - tall + 8.0 * s), Vector2(x + half * 0.6, o.y - tall + 5.0 * s), Vector2(x + half * 0.6, o.y - tall)])
		c.draw_colored_polygon(vial, LAB_GLASS)
		lab_liquid(c, vial, o.y - tall * 0.55, lab_ink(letter), SHEEN[letter])
		lab_ring(c, vial, LAB_EDGE, 1.0)
		c.draw_rect(Rect2(x - half * 0.7, o.y - tall - 4.0 * s, half * 1.4, 5.0 * s), LAB_CORK)


## A stone mortar of white powder, its pestle.
static func lab_mortar(c: Object, o: Vector2, s: float) -> void:
	lab_shadow(c, o + Vector2(0, 1), 30.0 * s, 3.5 * s)
	var rim := Vector2(o.x, o.y - 28.0 * s)
	var bowl := PackedVector2Array()
	for i in 21: bowl.append(rim + Vector2(cos(PI * (20 - i) / 20.0) * 27.0 * s, sin(PI * (20 - i) / 20.0) * 22.0 * s))
	var shades := PackedColorArray()
	for p in bowl: shades.append(LAB_STONE.lerp(LAB_STONE.darkened(0.45), clampf((p.x - o.x) / (54.0 * s) + 0.5, 0.0, 1.0)))
	c.draw_rect(Rect2(o.x - 14.0 * s, o.y - 7.0 * s, 28.0 * s, 7.0 * s), LAB_STONE.darkened(0.25))
	c.draw_polygon(bowl, shades)
	c.draw_colored_polygon(ellipse(rim, Vector2(27.0 * s, 6.5 * s), 28), LAB_STONE.darkened(0.55))
	c.draw_colored_polygon(ellipse(rim + Vector2(-3.0 * s, 1.5 * s), Vector2(15.0 * s, 3.4 * s), 20), PARCHMENT)
	var head := rim + Vector2(4.0 * s, 1.0 * s)
	var end := rim + Vector2(26.0 * s, -36.0 * s)
	c.draw_line(head, end, LAB_STONE.lightened(0.12), maxf(2.0, 7.0 * s), true)
	c.draw_circle(end, maxf(1.0, 3.6 * s), LAB_STONE.lightened(0.12))
	var front := PackedVector2Array()
	for i in 15: front.append(rim + Vector2(cos(PI * i / 14.0) * 27.0 * s, sin(PI * i / 14.0) * 6.5 * s))
	c.draw_colored_polygon(ellipse(head + Vector2(0, 2.0 * s), Vector2(6.0 * s, 3.0 * s), 12), LAB_STONE.lightened(0.05))
	c.draw_polyline(front, LAB_STONE.lightened(0.30), maxf(1.2, 2.4 * s), true)


static func lab_scrolls(c: Object, o: Vector2, s: float) -> void:
	for i in 2:
		var y := o.y - 4.0 * s - i * 8.0 * s
		var x := o.x - 17.0 * s + i * 4.0 * s
		var w := 32.0 * s
		c.draw_rect(Rect2(x, y - 4.0 * s, w, 8.0 * s), PARCHMENT.darkened(0.05 * i))
		c.draw_line(Vector2(x, y - 4.0 * s), Vector2(x + w, y - 4.0 * s), Color(1, 1, 1, 0.5), 1.0)
		c.draw_line(Vector2(x, y + 4.0 * s), Vector2(x + w, y + 4.0 * s), Color(0.45, 0.35, 0.2, 0.6), 1.0)
		for end_x in [x, x + w]:
			c.draw_colored_polygon(ellipse(Vector2(float(end_x), y), Vector2(2.4 * s, 4.0 * s), 12), PARCHMENT.darkened(0.18))
			c.draw_arc(Vector2(float(end_x), y), 1.8 * s, 0.0, TAU, 10, Color(0.45, 0.35, 0.2, 0.7), 1.0, true)
	var tie := o + Vector2(-1.0 * s, -12.0 * s)
	c.draw_line(tie + Vector2(0, -4.0 * s), tie + Vector2(0, 4.0 * s), Color8(170, 30, 36), maxf(1.0, 2.0 * s))
	c.draw_line(tie, tie + Vector2(-3.0 * s, 7.0 * s), Color8(170, 30, 36), maxf(1.0, 1.2 * s), true)
	c.draw_line(tie, tie + Vector2(3.0 * s, 7.0 * s), Color8(170, 30, 36), maxf(1.0, 1.2 * s), true)


# -------------------------------------- the messy half: books, shells, plants --

## A book standing on [param foot] (the middle of its bottom edge), its
## spine to us, leaning [param angle] (top to the right for more than 0):
## [param thick] wide, [param tall] high, two gilt bands.
static func lab_book(c: Object, foot: Vector2, angle: float, thick: float, tall: float, color: Color, s: float) -> void:
	var up := Vector2(sin(angle), -cos(angle))
	var side := Vector2(-up.y, up.x) * thick * 0.5
	var a := foot - side
	var b := foot + side
	lab_quad(c, a, b, b + up * tall, a + up * tall, color)
	lab_quad(c, b - side * 0.55, b, b + up * tall, b - side * 0.55 + up * tall, color.darkened(0.22))
	for f in [0.13, 0.20, 0.83]:
		lab_stroke(c, a + up * tall * float(f), b + up * tall * float(f), maxf(1.0, 0.9 * s), Color(LAB_BRASS_LIGHT, 0.85))
	lab_stroke(c, a + up * tall, b + up * tall, 1.0, color.lightened(0.28))
	lab_stroke(c, a, a + up * tall, 1.0, Color(0, 0, 0, 0.35))


## A book lying flat, the middle of its bottom edge on [param base], turned
## by [param angle]: [param length] long, [param thick] thick; [param pages]
## its fore-edge to us (the pages between the boards), else its spine.
static func lab_flat_book(c: Object, base: Vector2, angle: float, length: float, thick: float, color: Color, s: float,
		pages: bool) -> void:
	var h := length * 0.5
	var p := [lab_at(base, angle, Vector2(-h, 0)), lab_at(base, angle, Vector2(h, 0)),
		lab_at(base, angle, Vector2(h, -thick)), lab_at(base, angle, Vector2(-h, -thick))]
	lab_quad(c, p[0], p[1], p[2], p[3], color)
	if pages:
		var board := minf(1.4 * s, thick * 0.25)
		var q := [lab_at(base, angle, Vector2(-h + 1.5 * s, -board)), lab_at(base, angle, Vector2(h - 0.6 * s, -board)),
			lab_at(base, angle, Vector2(h - 0.6 * s, -thick + board)), lab_at(base, angle, Vector2(-h + 1.5 * s, -thick + board))]
		lab_quad(c, q[0], q[1], q[2], q[3], LAB_PAGE.darkened(0.06))
		lab_stroke(c, (q[0] + q[3]) * 0.5, (q[1] + q[2]) * 0.5, 1.0, Color(0.55, 0.48, 0.36, 0.45))
	else:
		for f in [0.16, 0.84]:
			var x := -h + length * float(f)
			lab_stroke(c, lab_at(base, angle, Vector2(x, -0.5)), lab_at(base, angle, Vector2(x, -thick + 0.5)), maxf(1.0, 0.9 * s), Color(LAB_BRASS_LIGHT, 0.85))
	lab_stroke(c, p[3], p[2], 1.0, color.lightened(0.25))
	lab_stroke(c, p[0], p[1], 1.0, Color(0, 0, 0, 0.4))


## A pile of three books lying askew, the top one OPEN (its pages fanned,
## lines for words, no words), a red ribbon hanging out of it down the pile.
static func lab_bookpile(c: Object, o: Vector2, s: float) -> void:
	lab_shadow(c, o + Vector2(0, 1), 24.0 * s, 2.5 * s)
	lab_flat_book(c, o + Vector2(-1.0 * s, 0), 0.0, 44.0 * s, 8.0 * s, LAB_BINDINGS[1], s, true)
	lab_flat_book(c, o + Vector2(2.5 * s, -8.0 * s), -0.04, 38.0 * s, 7.0 * s, LAB_BINDINGS[0], s, false)
	lab_flat_book(c, o + Vector2(-2.5 * s, -14.8 * s), 0.05, 34.0 * s, 5.0 * s, LAB_BINDINGS[4], s, true)
	var b := o + Vector2(0.5 * s, -20.2 * s)
	var a := -0.03
	lab_quad(c, lab_at(b, a, Vector2(-18.0 * s, 1.0 * s)), lab_at(b, a, Vector2(18.0 * s, 1.0 * s)),
		lab_at(b, a, Vector2(17.0 * s, -1.6 * s)), lab_at(b, a, Vector2(-17.0 * s, -1.6 * s)), Color8(84, 50, 30))
	for side in [-1.0, 1.0]:
		var d := float(side)
		var page := PackedVector2Array([lab_at(b, a, Vector2(0, -0.5 * s)), lab_at(b, a, Vector2(d * 16.0 * s, -1.4 * s)),
			lab_at(b, a, Vector2(d * 15.0 * s, -8.0 * s)), lab_at(b, a, Vector2(d * 7.0 * s, -9.4 * s)), lab_at(b, a, Vector2(0, -7.2 * s))])
		lab_fan(c, page, LAB_PAGE if d < 0.0 else LAB_PAGE.darkened(0.07))
		for j in 3:
			var y0 := -3.0 - j * 1.7
			lab_stroke(c, lab_at(b, a, Vector2(d * 3.0 * s, (y0 + 0.3) * s)), lab_at(b, a, Vector2(d * 13.0 * s, (y0 - 0.9) * s)), 1.0, Color(0.35, 0.30, 0.25, 0.45))
	lab_stroke(c, lab_at(b, a, Vector2(0, -0.5 * s)), lab_at(b, a, Vector2(0, -7.2 * s)), 1.0, Color(0.4, 0.3, 0.2, 0.6))
	var ribbon := lab_at(b, a, Vector2(1.0 * s, -0.8 * s))
	var red := Color8(180, 30, 40)
	lab_stroke(c, ribbon, ribbon + Vector2(1.5 * s, 8.0 * s), maxf(1.0, 1.6 * s), red)
	lab_stroke(c, ribbon + Vector2(1.5 * s, 8.0 * s), ribbon + Vector2(0.8 * s, 15.0 * s), maxf(1.0, 1.6 * s), red)
	lab_tri(c, ribbon + Vector2(-0.2 * s, 15.0 * s), ribbon + Vector2(1.8 * s, 15.0 * s), ribbon + Vector2(0.8 * s, 13.6 * s), red.darkened(0.2))


const LAB_SHELL_COLORS := [Color8(240, 196, 176), Color8(244, 232, 210), Color8(222, 150, 120), Color8(250, 246, 236),
	Color8(196, 168, 200), Color8(176, 124, 84)]


## A sea shell [param size] across at [param at]: [param type] 0 a scallop,
## 1 a snail's spiral, 2 an auger, 3 a cowrie.
static func lab_seashell(c: Object, at: Vector2, size: float, angle: float, type: int, color: Color) -> void:
	var line := color.darkened(0.35)
	match type:
		0:
			var hinge := lab_at(at, angle, Vector2(0, size * 0.42))
			var fan := PackedVector2Array([hinge])
			for i in 7:
				var a := lerpf(PI * 1.10, PI * 1.90, i / 6.0) + angle
				fan.append(hinge + Vector2(cos(a), sin(a)) * size * 0.85)
			lab_fan(c, fan, color)
			for i in 3:
				var a := lerpf(PI * 1.3, PI * 1.7, i / 2.0) + angle
				lab_stroke(c, hinge, hinge + Vector2(cos(a), sin(a)) * size * 0.8, 1.0, line)
		1:
			lab_oval(c, at, Vector2(size * 0.5, size * 0.44), color, 10)
			lab_oval(c, at + Vector2(size * 0.08, -size * 0.04), Vector2(size * 0.26, size * 0.22), color.darkened(0.15), 8)
			lab_stroke(c, at + Vector2(size * 0.08, -size * 0.04), at + Vector2(size * 0.3, size * 0.12), 1.0, line)
		2:
			var tip := lab_at(at, angle, Vector2(0, -size * 0.7))
			lab_tri(c, lab_at(at, angle, Vector2(-size * 0.28, size * 0.4)), lab_at(at, angle, Vector2(size * 0.28, size * 0.4)), tip, color)
			lab_stroke(c, lab_at(at, angle, Vector2(-size * 0.2, 0.1 * size)), lab_at(at, angle, Vector2(size * 0.2, -0.05 * size)), 1.0, line)
		_:
			lab_oval(c, at, Vector2(size * 0.5, size * 0.32), color, 10)
			lab_stroke(c, at - Vector2(size * 0.32, 0), at + Vector2(size * 0.32, 0), 1.0, line)


## A wide glass jar full of sea shells, its cork set askew on its mouth, a
## scallop fallen out beside it.
static func lab_shelljar(c: Object, o: Vector2, s: float) -> void:
	lab_shadow(c, o + Vector2(0, 1), 15.0 * s, 2.5 * s)
	var jar := lab_bottle(o, 13.0 * s, 27.0 * s, 10.0 * s, 6.0 * s)
	c.draw_colored_polygon(jar, LAB_GLASS)
	for r in 5:
		var y := -4.0 - r * 5.6
		for col in 3:
			var x := -7.5 + col * 7.4 + (1.6 if r % 2 == 1 else -0.4) + sin(r * 2.1 + col) * 0.8
			var type := (r * 3 + col * 2) % 4
			var tone: Color = LAB_SHELL_COLORS[(r * 2 + col * 3) % LAB_SHELL_COLORS.size()]
			lab_seashell(c, o + Vector2(x * s, y * s), (4.3 + 0.6 * sin(r + col * 1.7)) * s, sin(r * 1.7 + col * 2.3) * 0.7, type, tone)
	lab_seashell(c, o + Vector2(-2.5 * s, -29.5 * s), 4.0 * s, 0.4, 0, LAB_SHELL_COLORS[0])
	lab_seashell(c, o + Vector2(4.0 * s, -30.0 * s), 3.6 * s, 0.0, 1, LAB_SHELL_COLORS[3])
	lab_outline(c, jar, LAB_EDGE, maxf(1.0, 1.2 * s))
	lab_stroke(c, o + Vector2(-10.0 * s, -24.0 * s), o + Vector2(-10.0 * s, -6.0 * s), maxf(1.0, 1.8 * s), Color(1, 1, 1, 0.5))
	var cork := o + Vector2(3.0 * s, -33.0 * s)
	lab_quad(c, lab_at(cork, 0.22, Vector2(-8.0 * s, 0)), lab_at(cork, 0.22, Vector2(8.0 * s, 0)),
		lab_at(cork, 0.22, Vector2(7.0 * s, -4.5 * s)), lab_at(cork, 0.22, Vector2(-7.0 * s, -4.5 * s)), LAB_CORK)
	lab_stroke(c, lab_at(cork, 0.22, Vector2(-7.0 * s, -4.5 * s)), lab_at(cork, 0.22, Vector2(7.0 * s, -4.5 * s)), 1.0, LAB_CORK.lightened(0.25))
	lab_seashell(c, o + Vector2(17.0 * s, -2.6 * s), 5.5 * s, 0.35, 0, LAB_SHELL_COLORS[2])


## Fern fronds from [param root]: [param count] of them, the middle one
## [param length] long, fanned over [param spread] radians each way, the
## outer ones drooping; leaflets in pairs along each.
static func lab_fronds(c: Object, root: Vector2, s: float, length: float, spread: float, count: int, rise := 0.75,
		droop_side := 0.9) -> void:
	var greens := [LAB_LEAF, LAB_LEAF_DARK, Color8(104, 156, 70), Color8(70, 122, 56)]
	for i in count:
		var side := (float(i) / float(count - 1)) * 2.0 - 1.0
		var ang := side * spread
		var big := length * (1.0 - 0.32 * absf(side))
		var droop := (1.0 - rise) + droop_side * absf(side)
		var dir := Vector2(sin(ang), -cos(ang))
		var green: Color = greens[(i * 3 + 1) % greens.size()]
		var prev := root
		for j in 7:
			var u := (j + 1) / 7.0
			var p := root + dir * big * u + Vector2(0, droop * big * u * u)
			lab_stroke(c, prev, p, maxf(1.0, 1.1 * s), green.darkened(0.25))
			prev = p
		for j in 8:
			var u := 0.16 + j * 0.105
			var p := root + dir * big * u + Vector2(0, droop * big * u * u)
			var tangent := (dir * big + Vector2(0, 2.0 * droop * big * u)).normalized()
			var nrm := Vector2(-tangent.y, tangent.x)
			var leaf := 6.5 * s * (1.0 - (u - 0.16) * 0.78)
			lab_quad(c, p - tangent * 0.8 * s, p + nrm * leaf + tangent * leaf * 0.45, p + tangent * 1.2 * s,
				p - nrm * leaf + tangent * leaf * 0.45, green if j % 2 == 0 else green.lightened(0.08))


## A fern in a clay pot, its fronds spilling over its neighbors.
static func lab_fern(c: Object, o: Vector2, s: float) -> void:
	lab_pot(c, o, s * 0.95)
	lab_fronds(c, o + Vector2(0, -18.5 * s), s, 36.0 * s, 1.45, 8)


## A tall rubber plant in a big glazed pot, tied to a cane: broad glossy
## leaves along its stem, a new leaf rolled up at the top.
static func lab_tallplant(c: Object, o: Vector2, s: float) -> void:
	lab_pot(c, o, s * 1.25, LAB_POT_GLAZE)
	var soil := o + Vector2(0, -25.0 * s)
	var crown := soil + Vector2(1.5 * s, -19.0 * s)
	lab_stroke(c, soil + Vector2(-4.0 * s, 0), soil + Vector2(-4.0 * s, -20.0 * s), maxf(1.0, 1.3 * s), LAB_DRY.lightened(0.2))
	lab_stroke(c, soil + Vector2(-5.0 * s, -15.0 * s), soil + Vector2(0.5 * s, -15.0 * s), 1.0, Color8(200, 190, 150))
	lab_stroke(c, soil, crown, maxf(1.5, 2.0 * s), Color8(92, 74, 48))
	var glossy := Color8(40, 88, 54)
	var leaves := [[0.10, -1.0, 15.0, 2.05], [0.24, 1.0, 14.0, 1.95], [0.42, -1.0, 13.5, 1.6], [0.56, 1.0, 12.5, 1.25],
		[0.72, -1.0, 11.0, 1.0], [0.86, 1.0, 9.5, 0.7]]
	for leaf in leaves:
		var at := soil.lerp(crown, float(leaf[0]))
		var ang := -PI * 0.5 + float(leaf[1]) * float(leaf[3])
		var tone := glossy if int(float(leaf[0]) * 10.0) % 2 == 0 else glossy.lightened(0.10)
		lab_leaf(c, at, ang, float(leaf[2]) * s, 3.4 * s, tone)
		var dir := Vector2(cos(ang), sin(ang))
		lab_stroke(c, at + dir * 3.0 * s + Vector2(-dir.y, dir.x) * 1.2 * s, at + dir * 8.0 * s + Vector2(-dir.y, dir.x) * 1.4 * s, 1.0, Color(1, 1, 1, 0.25))
	lab_leaf(c, crown, -PI * 0.5 - 0.05, 5.0 * s, 1.2 * s, Color8(150, 60, 50))


## Standing books of different heights and colors, a red ribbon out of
## one, and one book LEANING on a small pot with a succulent in it.
static func lab_bookstand(c: Object, o: Vector2, s: float) -> void:
	lab_shadow(c, o + Vector2(-2.0 * s, 1), 30.0 * s, 2.5 * s)
	var books := [[-25.0, 7.0, 38.0, 2], [-18.0, 7.0, 32.0, 3], [-12.5, 5.0, 40.0, 0]]
	for b in books:
		lab_book(c, o + Vector2(float(b[0]) * s, 0), 0.0, float(b[1]) * s, float(b[2]) * s, LAB_BINDINGS[int(b[3])], s)
	var ribbon := o + Vector2(-17.0 * s, -32.0 * s)
	lab_stroke(c, ribbon, ribbon + Vector2(0.6 * s, 8.0 * s), maxf(1.0, 1.5 * s), Color8(180, 30, 40))
	var pot := o + Vector2(24.0 * s, 0)
	lab_pot(c, pot, s * 0.8, LAB_POT_CREAM)
	var heart := pot + Vector2(0, -16.5 * s)
	var flesh := Color8(122, 172, 146)
	for i in 9:
		var a := lerpf(-PI * 0.97, -PI * 0.03, i / 8.0)
		lab_leaf(c, heart, a, (7.5 - absf(i - 4.0) * 0.4) * s, 2.4 * s, flesh if i % 2 == 0 else flesh.darkened(0.12))
	for i in 5:
		var a := lerpf(-PI * 0.85, -PI * 0.15, i / 4.0)
		lab_leaf(c, heart, a, 5.0 * s, 2.0 * s, flesh.lightened(0.12))
		lab_tri(c, heart + Vector2(cos(a), sin(a)) * 4.4 * s, heart + Vector2(cos(a + 0.12), sin(a + 0.12)) * 5.2 * s,
			heart + Vector2(cos(a - 0.12), sin(a - 0.12)) * 5.2 * s, Color8(206, 120, 136))
	# the leaning book's top corner on the pot's rim
	var rim := pot + Vector2(-10.4 * s, -16.0 * s)
	var lean := acos(16.0 / 26.0)
	var up := Vector2(sin(lean), -cos(lean))
	var side := Vector2(-up.y, up.x)
	var foot := rim - up * 26.0 * s - side * 3.0 * s
	lab_book(c, foot, lean, 6.0 * s, 26.0 * s, LAB_BINDINGS[6], s)


## Ivy in a cream pot at the shelf's edge, its leaves over the rim (its
## strands hang from the motion, [method lab_strand]).
static func lab_ivy(c: Object, o: Vector2, s: float) -> void:
	lab_pot(c, o, s * 0.85, LAB_POT_CREAM)
	var soil := o + Vector2(0, -17.0 * s)
	var leaves := [[-11.0, 2.0, 2.4, 7.0], [-6.0, -3.0, -2.2, 8.0], [0.0, -5.0, -1.6, 8.5], [6.0, -2.0, -0.9, 7.5],
		[11.0, 2.5, 0.6, 7.0], [-3.0, 1.0, 1.9, 6.5], [4.0, 1.5, 1.2, 6.5], [-8.5, -6.0, -2.6, 6.0], [8.0, -6.5, -0.5, 6.0]]
	for i in leaves.size():
		var l: Array = leaves[i]
		lab_heart(c, soil + Vector2(float(l[0]) * s, float(l[1]) * s), float(l[2]), float(l[3]) * s,
			LAB_LEAF_DARK if i % 2 == 0 else Color8(64, 112, 56), Color(0.75, 0.85, 0.6, 0.6))


## A seedling in a tiny pot: a bent stem, two round seed leaves, a first true leaf.
static func lab_sprout(c: Object, o: Vector2, s: float) -> void:
	lab_pot(c, o, s * 0.5, LAB_CLAY.lightened(0.08))
	var soil := o + Vector2(0, -10.0 * s)
	var top := soil + Vector2(2.0 * s, -10.0 * s)
	lab_stroke(c, soil, soil + Vector2(-1.0 * s, -5.0 * s), maxf(1.0, 1.1 * s), Color8(120, 150, 80))
	lab_stroke(c, soil + Vector2(-1.0 * s, -5.0 * s), top, maxf(1.0, 1.1 * s), Color8(120, 150, 80))
	lab_oval(c, top + Vector2(-3.0 * s, -0.5 * s), Vector2(3.0 * s, 1.6 * s), Color8(120, 176, 84), 8)
	lab_oval(c, top + Vector2(3.0 * s, -1.0 * s), Vector2(3.0 * s, 1.6 * s), Color8(104, 160, 74), 8)
	lab_leaf(c, top, -PI * 0.5 + 0.3, 5.0 * s, 1.8 * s, LAB_LEAF)


## A round cactus in a small pot, its ribs and spines, a pink flower on it.
static func lab_cactus(c: Object, o: Vector2, s: float) -> void:
	lab_pot(c, o, s * 0.6, LAB_POT_GLAZE.lightened(0.15))
	var at := o + Vector2(0, -17.5 * s)
	var green := Color8(84, 138, 82)
	lab_oval(c, at, Vector2(6.0 * s, 6.5 * s), green, 12)
	lab_oval(c, at + Vector2(2.2 * s, 0.5 * s), Vector2(3.6 * s, 6.0 * s), green.darkened(0.15), 10)
	for dx in [-3.5, 0.0, 3.5]:
		lab_stroke(c, at + Vector2(float(dx) * s, -6.0 * s), at + Vector2(float(dx) * 1.1 * s, 6.0 * s), 1.0, green.lightened(0.2))
	for i in 7:
		var a := TAU * i / 7.0
		var p := at + Vector2(cos(a) * 6.0 * s, sin(a) * 6.5 * s)
		lab_stroke(c, p, p + Vector2(cos(a), sin(a)) * 1.8 * s, 1.0, Color(1, 1, 0.9, 0.8))
	var bloom := at + Vector2(0.5 * s, -7.5 * s)
	for i in 5:
		var a := -PI * 0.5 + (i - 2) * 0.55
		lab_leaf(c, bloom, a, 3.6 * s, 1.5 * s, Color8(236, 120, 160))
	lab_oval(c, bloom, Vector2(1.2 * s, 1.0 * s), Color8(250, 220, 110), 6)


## An aloe in a clay pot: thick pointed leaves fanning up, pale-spotted.
static func lab_aloe(c: Object, o: Vector2, s: float) -> void:
	lab_pot(c, o, s * 0.8)
	var root := o + Vector2(0, -15.0 * s)
	var green := Color8(108, 150, 104)
	for i in 9:
		var side := (float(i) / 8.0) * 2.0 - 1.0
		var ang := -PI * 0.5 + side * 1.05 + sin(i * 2.3) * 0.06
		var length := (22.0 - absf(side) * 8.0) * s
		var dir := Vector2(cos(ang), sin(ang))
		var nrm := Vector2(-dir.y, dir.x) * 2.6 * s
		var mid := root + dir * length * 0.45 + Vector2(0, absf(side) * 2.0 * s)
		var tip := root + dir * length + Vector2(0, absf(side) * absf(side) * 7.0 * s)
		var tone := green if i % 2 == 0 else green.darkened(0.14)
		lab_quad(c, root - nrm, mid - nrm * 0.9, tip, root + nrm, tone)
		lab_tri(c, root + nrm, tip, mid + nrm * 0.9, tone)
		for j in 2:
			lab_oval(c, root.lerp(tip, 0.35 + j * 0.22) + nrm * 0.2, Vector2(0.7, 0.5) * s, Color(0.9, 0.95, 0.85, 0.7), 4)


## A stack of four books lying askew, a tiny pot of string-of-pearls on
## top, its beads trailing down the books' front.
static func lab_bookstack(c: Object, o: Vector2, s: float) -> void:
	lab_shadow(c, o + Vector2(0, 1), 22.0 * s, 2.5 * s)
	var books := [[0.0, 0.0, 40.0, 9.0, 3, true], [2.5, -0.05, 34.0, 7.0, 7, false], [-2.0, 0.04, 36.0, 8.0, 5, true],
		[1.0, -0.02, 30.0, 6.0, 0, false]]
	var y := 0.0
	for b in books:
		lab_flat_book(c, o + Vector2(float(b[0]) * s, -y * s), float(b[1]), float(b[2]) * s, float(b[3]) * s, LAB_BINDINGS[int(b[4])], s,
			bool(b[5]))
		y += float(b[3])
	var pot := o + Vector2(5.0 * s, -y * s)
	lab_pot(c, pot, s * 0.5, LAB_POT_CREAM)
	var pearl := Color8(130, 176, 96)
	for strand in [[-4.0, 26.0, 0.8], [-1.0, 18.0, -0.6], [3.0, 30.0, 0.5]]:
		var start := pot + Vector2(float(strand[0]) * s, -9.0 * s)
		var prev := start
		for j in 9:
			var f := (j + 1) / 9.0
			var p := start + Vector2(float(strand[2]) * sin(f * 4.0) * 3.0 * s - f * 3.0 * s, f * float(strand[1]) * s)
			lab_stroke(c, prev, p, 1.0, Color8(96, 120, 64))
			lab_oval(c, p, Vector2(1.5, 1.5) * s, pearl if j % 2 == 0 else pearl.lightened(0.1), 6)
			prev = p
	for j in 5:
		lab_oval(c, pot + Vector2((j - 2) * 2.6 * s, -10.0 * s - (j % 2) * 1.5 * s), Vector2(1.6, 1.6) * s, pearl, 6)


## A trailing pothos in a dark glazed pot: heart leaves, light green with
## yellow (its strands hang from the motion, [method lab_strand]).
static func lab_trailing(c: Object, o: Vector2, s: float) -> void:
	lab_pot(c, o, s * 0.8, LAB_POT_DARK)
	var soil := o + Vector2(0, -16.0 * s)
	var leaves := [[-9.0, 1.0, 2.6, 8.0], [-4.0, -4.0, -2.0, 9.0], [2.0, -5.5, -1.2, 9.0], [8.0, -1.0, -0.5, 8.5],
		[10.0, 2.5, 0.7, 7.5], [-1.0, 0.5, 1.6, 7.0]]
	for i in leaves.size():
		var l: Array = leaves[i]
		lab_heart(c, soil + Vector2(float(l[0]) * s, float(l[1]) * s), float(l[2]), float(l[3]) * s,
			Color8(118, 170, 74) if i % 2 == 0 else Color8(136, 182, 86), Color8(214, 214, 120))


# ------------------------------------------------- behind the inkwells --

## Standing tomes and one leaning on them ([param flip] the other way), [param tall] high.
static func lab_back_books(c: Object, o: Vector2, s: float, tall: float, flip: bool) -> void:
	var d := -1.0 if flip else 1.0
	var tomes := [[-13.0, 10.0, 0.86, 6 if flip else 0], [-3.0, 11.0, 1.0, 2 if flip else 5], [6.5, 8.0, 0.78, 1 if flip else 3]]
	for t in tomes:
		lab_book(c, o + Vector2(d * float(t[0]) * s, 0), 0.0, float(t[1]) * s, tall * float(t[2]), LAB_BINDINGS[int(t[3])], s)
	var rest := o + Vector2(d * 10.5 * s, -tall * 0.78)   # the third tome's top corner
	var lean := 0.24
	var up := Vector2(-d * sin(lean), -cos(lean))
	var length := (tall * 0.78) / cos(lean)
	var side := Vector2(-up.y, up.x) * 5.0 * s * d
	lab_book(c, rest - up * length + side, -d * lean, 10.0 * s, tall * 0.92, LAB_BINDINGS[4 if flip else 7], s)


## Books lying in a pile [param lift] high under something set on them.
static func lab_book_stand(c: Object, o: Vector2, s: float, lift: float, colors: Array) -> void:
	if lift < 3.0 * s: return
	var n := maxi(1, roundi(lift / (7.0 * s)))
	var thick := lift / n
	for j in n:
		lab_flat_book(c, o + Vector2((1.5 if j % 2 == 1 else -1.0) * s, -thick * j), 0.03 * (j % 2) - 0.015, (34.0 - j * 3.0) * s,
			thick, colors[j % colors.size()], s, j % 2 == 0)


## A philodendron in a clay pot set on a pile of books ([param lift] high):
## long stalks rising out of it, a big heart-shaped leaf drooping from each,
## over the well's shoulders.
static func lab_back_plant(c: Object, o: Vector2, s: float, tall: float, lift: float) -> void:
	lab_book_stand(c, o, s, lift, [LAB_BINDINGS[5], LAB_BINDINGS[3], LAB_BINDINGS[0]])
	var pot := o + Vector2(0, -lift)
	lab_pot(c, pot, s * 0.95, LAB_CLAY)
	var crown := pot + Vector2(0, -18.0 * s)
	var reach := maxf(10.0 * s, crown.y - (o.y - tall))
	# [where it ends across (of the reach), how high (of the reach), its leaf's length, its leaf's droop]
	var stalks := [[-0.10, 0.48, 13.0, -0.15], [-0.52, 0.70, 16.0, 0.55], [0.48, 0.66, 15.0, 0.65], [-0.24, 0.98, 17.0, 0.25],
		[0.22, 0.88, 17.0, 0.35], [0.62, 0.42, 14.0, 0.95], [-0.66, 0.38, 14.0, 0.95], [0.04, 0.74, 15.0, 0.05]]
	for st in stalks:
		var end := crown + Vector2(float(st[0]) * reach, -float(st[1]) * (reach - 3.0 * s))
		var bend := crown.lerp(end, 0.5) + Vector2(-float(st[0]) * 4.0 * s, -2.0 * s)
		lab_stroke(c, crown, bend, maxf(1.0, 1.3 * s), Color8(96, 128, 60))
		lab_stroke(c, bend, end, maxf(1.0, 1.2 * s), Color8(96, 128, 60))
	for idx in stalks.size():
		var st: Array = stalks[idx]
		var end := crown + Vector2(float(st[0]) * reach, -float(st[1]) * (reach - 3.0 * s))
		var outward := signf(float(st[0])) if absf(float(st[0])) > 0.05 else 1.0
		var ang := (float(st[3]) - 0.6) if outward > 0.0 else PI - (float(st[3]) - 0.6)
		var green := LAB_LEAF_DARK if idx % 2 == 0 else Color8(64, 118, 58)
		lab_heart(c, end, ang, float(st[2]) * s, green, Color(0.78, 0.88, 0.62, 0.55))


## Two rolled charts leaning on the wall, one tied with a red ribbon.
static func lab_back_scroll(c: Object, o: Vector2, s: float, tall: float) -> void:
	for spec in [[9.0, 0.10, 0.74, 3.6, 0.10], [0.0, -0.32, 1.0, 5.0, 0.0]]:
		var foot := o + Vector2(float(spec[0]) * s, 0)
		var lean := float(spec[1])
		var length := tall * float(spec[2])
		var r := float(spec[3]) * s
		var up := Vector2(sin(lean), -cos(lean))
		var side := Vector2(-up.y, up.x) * r
		var paper := PARCHMENT.darkened(float(spec[4]))
		var end := foot + up * length
		lab_quad(c, foot - side, foot, end, end - side, paper)
		lab_quad(c, foot, foot + side, end + side, end, paper.darkened(0.12))
		var cap := PackedVector2Array()
		for i in 10:
			var a := TAU * i / 10.0
			cap.append(end + side * cos(a) + up * sin(a) * r * 0.45)
		lab_fan(c, cap, paper.lightened(0.08))
		lab_oval(c, end, Vector2(r * 0.35, r * 0.3), paper.darkened(0.3), 6)
		lab_stroke(c, foot - side, end - side, 1.0, Color(0.45, 0.35, 0.2, 0.5))
		if lean < 0.0:
			var tie := foot + up * length * 0.62
			lab_stroke(c, tie - side * 1.15, tie + side * 1.15, maxf(1.5, 2.2 * s), Color8(170, 30, 36))
			lab_stroke(c, tie + side, tie + side + Vector2(2.0 * s, 7.0 * s), maxf(1.0, 1.2 * s), Color8(170, 30, 36))


## A tall specimen jar of amber liquid, a coiled root in it, a glass lid.
static func lab_back_jar(c: Object, o: Vector2, s: float, tall: float) -> void:
	var half := 11.0 * s
	var jar := lab_bottle(o, half, tall - 9.0 * s, half * 0.85, 6.0 * s)
	c.draw_colored_polygon(jar, LAB_GLASS)
	var level := o.y - (tall - 9.0 * s) * 0.72
	lab_quad(c, Vector2(o.x - half + 1.2 * s, level), Vector2(o.x + half - 1.2 * s, level), Vector2(o.x + half - 1.2 * s, o.y - 1.5 * s),
		Vector2(o.x - half + 1.2 * s, o.y - 1.5 * s), Color(0.70, 0.52, 0.20, 0.75))
	lab_oval(c, Vector2(o.x, level), Vector2(half - 1.2 * s, 1.6 * s), Color(0.92, 0.76, 0.40, 0.85), 10)
	var prev := o + Vector2(0, -4.0 * s)
	for i in 14:
		var f := (i + 1) / 14.0
		var p := o + Vector2(sin(f * 9.0) * (2.0 + 5.0 * f) * s, -4.0 * s - f * (o.y - level - 8.0 * s))
		lab_stroke(c, prev, p, maxf(1.0, 1.6 * s), Color8(88, 70, 40))
		prev = p
	for b in [[-5.0, 0.3], [4.0, 0.55], [-2.0, 0.8]]:
		lab_oval(c, Vector2(o.x + float(b[0]) * s, lerpf(o.y, level, float(b[1]))), Vector2(1.1, 1.1) * s, Color(1, 1, 1, 0.55), 6)
	lab_outline(c, jar, LAB_EDGE, maxf(1.0, 1.2 * s))
	lab_stroke(c, Vector2(o.x - half + 3.0 * s, o.y - tall * 0.8), Vector2(o.x - half + 3.0 * s, o.y - 6.0 * s), maxf(1.0, 1.8 * s), Color(1, 1, 1, 0.45))
	var lid := Vector2(o.x, o.y - tall + 3.0 * s)
	lab_oval(c, lid, Vector2(half * 0.95, 2.6 * s), Color(0.84, 0.92, 0.98, 0.6), 12)
	lab_oval(c, lid + Vector2(0, -2.6 * s), Vector2(2.2 * s, 2.2 * s), Color(0.84, 0.92, 0.98, 0.75), 8)


## A fern behind a well: a terracotta urn (set on books, [param lift]
## high), its fronds arching up and over the shoulders.
static func lab_back_fern(c: Object, o: Vector2, s: float, tall: float, lift: float) -> void:
	lab_book_stand(c, o, s, lift, [LAB_BINDINGS[2], LAB_BINDINGS[6]])
	var u := o + Vector2(0, -lift)
	var clay := LAB_CLAY.darkened(0.05)
	lab_shadow(c, u + Vector2(0, 1), 12.0 * s, 2.2 * s)
	var body := PackedVector2Array([u + Vector2(-7.0 * s, 0), u + Vector2(-11.0 * s, -8.0 * s), u + Vector2(-12.0 * s, -16.0 * s),
		u + Vector2(-9.0 * s, -21.0 * s), u + Vector2(9.0 * s, -21.0 * s), u + Vector2(12.0 * s, -16.0 * s), u + Vector2(11.0 * s, -8.0 * s),
		u + Vector2(7.0 * s, 0)])
	lab_fan(c, body, clay)
	lab_quad(c, u + Vector2(3.0 * s, -1.0 * s), u + Vector2(10.0 * s, -9.0 * s), u + Vector2(10.0 * s, -16.0 * s), u + Vector2(4.0 * s, -20.0 * s),
		clay.darkened(0.2))
	lab_quad(c, u + Vector2(-13.0 * s, -21.0 * s), u + Vector2(13.0 * s, -21.0 * s), u + Vector2(13.0 * s, -25.0 * s), u + Vector2(-13.0 * s, -25.0 * s),
		clay.lightened(0.08))
	lab_stroke(c, u + Vector2(-11.0 * s, -12.0 * s), u + Vector2(11.0 * s, -12.0 * s), maxf(1.0, 1.2 * s), clay.darkened(0.3))
	var crown := u + Vector2(0, -24.0 * s)
	var reach := maxf(12.0 * s, crown.y - (o.y - tall))
	lab_fronds(c, crown, s * 1.4, reach / 0.86, 1.15, 11, 0.86, 0.6)


## A tall green glass bottle with a long neck and its cork.
static func lab_back_bottle(c: Object, o: Vector2, s: float, tall: float) -> void:
	var bottle := lab_bottle(o, 10.0 * s, tall * 0.52, 3.2 * s, tall * 0.48 - 4.0 * s)
	c.draw_colored_polygon(bottle, Color8(46, 96, 66, 225))
	lab_outline(c, bottle, LAB_EDGE, maxf(1.0, 1.1 * s))
	lab_stroke(c, o + Vector2(-6.0 * s, -tall * 0.48), o + Vector2(-6.0 * s, -6.0 * s), maxf(1.0, 1.6 * s), Color(1, 1, 1, 0.35))
	lab_quad(c, Vector2(o.x - 3.6 * s, o.y - tall), Vector2(o.x + 3.6 * s, o.y - tall), Vector2(o.x + 3.6 * s, o.y - tall + 5.0 * s),
		Vector2(o.x - 3.6 * s, o.y - tall + 5.0 * s), LAB_CORK)

# ------------------------------------------------------------ the motion --

## A flame at [param at], [param tall] high; [param blue] a burner's.
static func lab_flame(c: Object, at: Vector2, tall: float, s: float, t: float, blue: bool) -> void:
	if tall < 1.0: return
	var h := tall * (1.0 + 0.14 * sin(t * 9.0) + 0.07 * sin(t * 23.0 + 1.0))
	var wide := 4.2 * s
	var outer := PackedVector2Array()
	for i in 13: outer.append(at + Vector2(-wide * sin(PI * i / 12.0), -h * i / 12.0))
	for i in 13: outer.append(at + Vector2(wide * 0.9 * sin(PI * (12 - i) / 12.0), -h * (12 - i) / 12.0))
	var glow := Color(LAB_FLAME if not blue else LAB_BLUE_FLAME, 0.20)
	c.draw_colored_polygon(ellipse(at + Vector2(0, -h * 0.45), Vector2(wide * 2.6, h * 0.75), 18), glow)
	c.draw_colored_polygon(outer, LAB_FLAME if not blue else Color(LAB_BLUE_FLAME, 0.75))
	var inner := PackedVector2Array()
	for p in outer: inner.append(at + (p - at) * Vector2(0.5, 0.5))
	c.draw_colored_polygon(inner, LAB_FLAME_CORE if not blue else Color8(60, 90, 230))


## The flask's ink boiling: bubbles rising, a little steam curling in the bulb above it.
static func lab_boil(c: Object, at: Vector2, r: float, level: float, s: float, t: float) -> void:
	for i in 5:
		var ph := fmod(t * 0.55 + i * 0.21, 1.0)
		var y := lerpf(at.y + r * 0.80, level + 2.0 * s, ph)
		var x := at.x + sin(ph * 7.0 + i * 2.1) * r * 0.40
		var rad := (1.2 + 1.0 * ph) * s
		c.draw_arc(Vector2(x, y), rad, 0.0, TAU, 10, Color(1, 1, 1, 0.8), 1.0, true)
	for j in 2:
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		for i in 10:
			var f := i / 9.0
			pts.append(Vector2(at.x + sin(f * 5.0 - t * 1.4 + j * 2.6) * r * 0.30 + (j - 0.5) * r * 0.4, level - 2.0 * s - f * r * 0.85))
			cols.append(Color(1, 1, 1, 0.50 * sin(PI * f)))
		c.draw_polyline_colors(pts, cols, maxf(1.0, 2.2 * s), true)


## A drop forming at [param tip], falling to [param surface], a ring where it lands.
static func lab_drip(c: Object, tip: Vector2, surface: float, s: float, t: float, period: float, color: Color) -> void:
	var ph := fmod(t / period, 1.0)
	if ph < 0.55:
		c.draw_circle(tip + Vector2(0, 2.0 * s * ph / 0.55), maxf(0.8, 2.2 * s * ph / 0.55), color)
	elif ph < 0.78:
		var fall := (ph - 0.55) / 0.23
		c.draw_circle(Vector2(tip.x, lerpf(tip.y + 2.0 * s, surface, fall * fall)), 2.0 * s, color)
	else:
		var ring := (ph - 0.78) / 0.22
		c.draw_polyline(ellipse(Vector2(tip.x, surface), Vector2(2.0 + ring * 6.0 * s, 0.8 + ring * 1.5 * s), 14),
			Color(1, 1, 1, 0.8 * (1.0 - ring)), 1.0, true)


## Two wisps of vapor winding up from [param mouth], fading as they rise.
static func lab_vapor(c: Object, mouth: Vector2, s: float, t: float) -> void:
	for j in 2:
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		for i in 14:
			var f := i / 13.0
			pts.append(mouth + Vector2(sin(f * 6.0 - t * 1.1 - j * 2.6) * (1.5 + f * 7.0) * s + (j * 2.0 - 1.0) * 1.5 * s, -f * 34.0 * s))
			cols.append(Color(1, 1, 1, 0.62 * (1.0 - f) * minf(1.0, f * 5.0 + 0.2)))
		c.draw_polyline_colors(pts, cols, maxf(1.5, 3.0 * s), true)


## The crystal's glow breathing, a glint running over its points.
static func lab_glint(c: Object, o: Vector2, s: float, t: float) -> void:
	var breath := 0.10 + 0.08 * sin(t * 1.6)
	c.draw_colored_polygon(ellipse(o + Vector2(0, -24.0 * s), Vector2(16.0 * s, 18.0 * s), 18), Color(LAB_CRYSTAL_LIGHT, breath))
	var spots := [Vector2(1.0, -40.0), Vector2(-5.0, -30.0), Vector2(6.0, -24.0), Vector2(-8.0, -20.0)]
	var cycle := t / 1.4
	var which := int(floorf(cycle)) % spots.size()
	var f := cycle - floorf(cycle)
	var a := sin(PI * f)
	if a < 0.05: return
	var at := o + (spots[which] as Vector2) * s
	var r := (2.0 + 4.0 * a) * s
	var col := Color(1, 1, 1, 0.9 * a)
	c.draw_line(at - Vector2(r, 0), at + Vector2(r, 0), col, 1.2, true)
	c.draw_line(at - Vector2(0, r), at + Vector2(0, r), col, 1.2, true)
	c.draw_circle(at, 1.3 * s, col)


## The potted herb's leaves on four stems from [param soil], swaying.
static func lab_herb(c: Object, soil: Vector2, s: float, t: float) -> void:
	var tips: Array[Vector2] = []
	var leans: Array[float] = []
	for i in 4:   # the stems first, then the leaves: two batches, not eight
		var lean := (i - 1.5) * 0.32 + sin(t * 1.3 + i * 1.1) * 0.07
		var tall := (30.0 + (i % 2) * 8.0) * s
		var tip := soil + Vector2(sin(lean), -cos(lean)) * tall
		c.draw_line(soil, tip, LAB_LEAF_DARK, maxf(1.0, 1.4 * s), true)
		tips.append(tip)
		leans.append(lean)
	for i in 4:
		for j in 3:
			var at := soil.lerp(tips[i], 0.40 + j * 0.25)
			var side := 1.0 if (i + j) % 2 == 0 else -1.0
			lab_leaf(c, at, -PI * 0.5 + leans[i] + side * 0.9, (8.0 - j) * s, 3.0 * s, LAB_LEAF if j % 2 == 0 else LAB_LEAF_DARK)
		lab_leaf(c, tips[i], -PI * 0.5 + leans[i], 6.0 * s, 2.6 * s, LAB_LEAF)


## A bundle of dried herbs hanging from a hook at [param hook], swaying a little.
static func lab_bundle(c: Object, hook: Vector2, s: float, t: float) -> void:
	var sway := sin(t * 0.9) * 0.05
	var down := Vector2(sin(sway), cos(sway))
	var side := Vector2(down.y, -down.x)
	c.draw_arc(hook + Vector2(0, -1.0 * s), 2.5 * s, 0.0, PI, 8, LAB_IRON, maxf(1.0, 1.4 * s), true)
	var tie := hook + down * 7.0 * s
	c.draw_line(hook + Vector2(0, 1.5 * s), tie, Color8(170, 150, 110), 1.0, true)
	var ends: Array[Vector2] = []
	for i in 9:   # the stems first, then the leaves and the flowers: a few batches, not forty
		var dir := down.rotated((i - 4) * 0.075)
		var end := tie + dir * (24.0 + (i % 3) * 5.0) * s
		c.draw_line(tie - dir * 4.0 * s, end, LAB_DRY.darkened(0.15 * (i % 2)), maxf(1.0, 1.2 * s), true)
		ends.append(end)
	c.draw_line(tie - side * 4.0 * s, tie + side * 4.0 * s, Color8(170, 150, 110), maxf(1.0, 2.0 * s), true)
	for i in 9:
		var dir := (ends[i] - tie).normalized()
		for j in 2: lab_leaf(c, tie.lerp(ends[i], 0.45 + j * 0.3), atan2(dir.y, dir.x) + (0.8 if (i + j) % 2 == 1 else -0.8), 5.0 * s, 1.8 * s, LAB_DRY)
		if i % 2 == 0: lab_oval(c, ends[i], Vector2(1.6, 1.6) * s, Color8(150, 118, 176), 8)


## A hanging strand's points, from where it hangs on the shelf's edge down
## its length: its own lazy curve (set by where it hangs), swaying a little
## at [param t] — the more, the lower; the first point never moves.
static func lab_strand_points(b: Dictionary, t: float) -> PackedVector2Array:
	var at: Vector2 = b["at"]
	var length := float(b["length"])
	var s := float(b["s"])
	var curl := float(b.get("curl", 1.0))
	var ph := float(b.get("phase", 0.0))
	var n := clampi(int(length / (6.0 * s)) + 2, 3, 18)
	var out := PackedVector2Array()
	for i in n:
		var f := float(i) / float(n - 1)
		var lazy := curl * (sin(f * 3.0 + ph) * 2.6 + f * 3.0) * s * f
		var sway := (sin(t * 0.9 + ph - f * 1.8) + 0.45 * sin(t * 1.7 + ph * 1.3 - f * 2.6)) * 2.4 * s * f * f
		out.append(Vector2(at.x + lazy + sway, at.y + f * length))
	return out


## An ivy or pothos strand hanging over the shelf's edge, past the copper
## pipe: its stem, a heart-shaped leaf at every joint, smaller toward its end.
static func lab_strand(c: Object, b: Dictionary, t: float) -> void:
	var pts := lab_strand_points(b, t)
	var s := float(b["s"])
	var ivy := String(b.get("leaf", "ivy")) == "ivy"
	var stem := Color8(70, 96, 46) if ivy else Color8(104, 136, 62)
	for i in pts.size() - 1: lab_stroke(c, pts[i], pts[i + 1], maxf(1.0, 1.1 * s), stem)
	var tones := [LAB_LEAF_DARK, Color8(64, 112, 56)] if ivy else [Color8(118, 170, 74), Color8(140, 186, 90)]
	for i in range(1, pts.size()):
		var f := float(i) / float(pts.size() - 1)
		var along := (pts[i] - pts[i - 1]).normalized()
		var side := 1.0 if i % 2 == 0 else -1.0
		var size := ((7.0 - 2.6 * f) if ivy else (8.0 - 2.4 * f)) * s
		lab_heart(c, pts[i], atan2(along.y, along.x) + side * 1.0, size, tones[i % 2])
