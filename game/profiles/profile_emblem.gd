class_name ProfileEmblem
extends Control
## [QoL] A PLAYER'S EMBLEM ([PlayerProfiles]): a color — one of the five
## mana symbols, cut from the 1997 sheet when the skin is worn ([method
## ManaIcons.symbol]), else a disc of the color's own ink ([constant
## ManaIcons.INK]) — and, if the player chose one, a glyph ([member mark],
## one of [EmblemArt]'s hundred, campaign 2026-12-21, femb) drawn in that
## color on its own round ground, skin or no skin. A mark unknown here (a
## later build's) shows the mana symbol. With no emblem ([member letter] "")
## it draws a plain figure: the guest.

## "W", "U", "B", "R", "G", or "" for the guest's figure.
var letter := "":
	set(value):
		letter = value
		queue_redraw()
## The glyph's name, or "" for the plain mana symbol.
var mark := "":
	set(value):
		mark = value
		queue_redraw()
var side := 22.0:
	set(value):
		side = value
		custom_minimum_size = Vector2(value, value)
		queue_redraw()

const COLORS := {"W": Mtg.ManaColor.W, "U": Mtg.ManaColor.U, "B": Mtg.ManaColor.B,
	"R": Mtg.ManaColor.R, "G": Mtg.ManaColor.G}
const FIGURE := Color8(70, 60, 56)
## The guest's figure's ink here: [constant FIGURE], or the players' look's
## light ink on its dark field ([method ProfileLook.figure_ink]).
var figure := FIGURE


static func make(emblem: String, width := 22.0, glyph := "") -> ProfileEmblem:
	var out := ProfileEmblem.new()
	out.letter = emblem
	out.mark = glyph
	out.side = width
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return out


## The emblem of [param player] (a [PlayerProfiles] row; {} for the guest).
static func of(player: Dictionary, width := 22.0) -> ProfileEmblem:
	var out := make("", width)
	out.wear(player)
	return out


## Show [param player]'s emblem ({}: the guest's figure).
func wear(player: Dictionary) -> void:
	letter = String(player.get("emblem", ""))
	mark = String(player.get("mark", ""))


func _ready() -> void:
	custom_minimum_size = Vector2(side, side)
	# The canvas turned (upright, or a window resized): drawn again at the
	# new number of pixels.
	get_viewport().size_changed.connect(queue_redraw)


## Whether a glyph is drawn: a color and a mark known here.
func wears_glyph() -> bool:
	return COLORS.has(letter) and EmblemArt.has(mark)


## The picture [method _draw] draws: the glyph at this emblem's own pixels
## on the canvas, the 1997 mana symbol, or null (the flat disc, the figure).
func picture() -> Texture2D:
	if letter == "": return null
	if wears_glyph(): return EmblemArt.texture(mark, letter, _pixels())
	return ManaIcons.symbol(letter) if COLORS.has(letter) else null


## [member side] in the canvas's own pixels (an upright canvas is 125% or
## 150%, a large window more): the glyph is drawn at exactly that.
func _pixels() -> int:
	var scale := 1.0
	if is_inside_tree():
		scale = absf(get_global_transform_with_canvas().get_scale().x) \
			* absf(get_viewport().get_final_transform().get_scale().x)
	return clampi(roundi(side * clampf(scale, 1.0, 4.0)), 8, 256)


func _draw() -> void:
	var box := Rect2(Vector2((size.x - side) / 2.0, (size.y - side) / 2.0), Vector2(side, side))
	if letter == "":
		_figure(box)
		return
	var shown := picture()
	if shown != null:
		draw_texture_rect(shown, box, false)
		return
	var ink: Color = ManaIcons.INK.get(COLORS.get(letter, Mtg.ManaColor.W), Color.WHITE)
	var centre := box.get_center()
	draw_circle(centre, side / 2.0, Color(0.08, 0.06, 0.05))
	draw_circle(centre, side / 2.0 - 1.5, ink)


## The guest: a head over shoulders, in plain ink.
func _figure(box: Rect2) -> void:
	var centre := box.get_center()
	draw_circle(centre + Vector2(0, -side * 0.16), side * 0.2, figure)
	var shoulders := PackedVector2Array()
	for i in 13:
		var angle := PI + PI * i / 12.0
		shoulders.append(centre + Vector2(cos(angle) * side * 0.36, side * 0.44 + sin(angle) * side * 0.34))
	draw_colored_polygon(shoulders, figure)


## The emblem as a picture [param pixels] wide, for a menu's row: the glyph
## [param glyph] in the color [param emblem], or the mana symbol.
static func icon(emblem: String, pixels := 18, glyph := "") -> Texture2D:
	if COLORS.has(emblem) and EmblemArt.has(glyph): return EmblemArt.texture(glyph, emblem, pixels)
	var symbol: Texture2D = ManaIcons.symbol(emblem) if COLORS.has(emblem) else null
	var image := Image.create(pixels, pixels, false, Image.FORMAT_RGBA8)
	if symbol != null:
		var cell := symbol.get_image()
		if cell != null:
			cell.convert(Image.FORMAT_RGBA8)
			cell.resize(pixels, pixels, Image.INTERPOLATE_BILINEAR)
			return ImageTexture.create_from_image(cell)
	var ink: Color = ManaIcons.INK.get(COLORS.get(emblem, Mtg.ManaColor.W), FIGURE)
	var middle := (pixels - 1) / 2.0
	for y in pixels:
		for x in pixels:
			var dist := Vector2(x - middle, y - middle).length()
			if dist <= pixels / 2.0 - 1.5: image.set_pixel(x, y, ink)
			elif dist <= pixels / 2.0: image.set_pixel(x, y, Color(0.08, 0.06, 0.05))
	return ImageTexture.create_from_image(image)


## [method icon] of [param player]'s emblem.
static func icon_of(player: Dictionary, pixels := 18) -> Texture2D:
	return icon(String(player.get("emblem", "")), pixels, String(player.get("mark", "")))
