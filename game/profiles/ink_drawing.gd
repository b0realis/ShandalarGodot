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
		var shader := Shader.new()
		shader.code = InkDrawing.FLOOD_SHADER
		_material = ShaderMaterial.new()
		_material.shader = shader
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
		size = box.size + MARGIN * 2.0
		global_position = box.position - MARGIN
		queue_redraw()

	func _draw() -> void:
		draw_style_box(InkDrawing.plate_style(), Rect2(Vector2.ZERO, size))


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
