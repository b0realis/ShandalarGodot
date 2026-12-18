class_name ProfileEmblem
extends Control
## [QoL] A PLAYER'S EMBLEM ([PlayerProfiles]): one of the five mana symbols,
## cut from the 1997 sheet when the skin is worn ([method ManaIcons.symbol]),
## else a disc of the color's own ink ([constant ManaIcons.INK]). With no
## emblem ([member letter] "") it draws a plain figure: the guest.

## "W", "U", "B", "R", "G", or "" for the guest's figure.
var letter := "":
	set(value):
		letter = value
		queue_redraw()
var side := 22.0:
	set(value):
		side = value
		custom_minimum_size = Vector2(value, value)
		queue_redraw()

const COLORS := {"W": Mtg.ManaColor.W, "U": Mtg.ManaColor.U, "B": Mtg.ManaColor.B,
	"R": Mtg.ManaColor.R, "G": Mtg.ManaColor.G}
const FIGURE := Color8(70, 60, 56)


static func make(emblem: String, width := 22.0) -> ProfileEmblem:
	var out := ProfileEmblem.new()
	out.letter = emblem
	out.side = width
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return out


func _ready() -> void:
	custom_minimum_size = Vector2(side, side)


func _draw() -> void:
	var box := Rect2(Vector2((size.x - side) / 2.0, (size.y - side) / 2.0), Vector2(side, side))
	if letter == "":
		_figure(box)
		return
	var symbol: Texture2D = ManaIcons.symbol(letter) if COLORS.has(letter) else null
	if symbol != null:
		draw_texture_rect(symbol, box, false)
		return
	var ink: Color = ManaIcons.INK.get(COLORS.get(letter, Mtg.ManaColor.W), Color.WHITE)
	var centre := box.get_center()
	draw_circle(centre, side / 2.0, Color(0.08, 0.06, 0.05))
	draw_circle(centre, side / 2.0 - 1.5, ink)


## The guest: a head over shoulders, in plain ink.
func _figure(box: Rect2) -> void:
	var centre := box.get_center()
	draw_circle(centre + Vector2(0, -side * 0.16), side * 0.2, FIGURE)
	var shoulders := PackedVector2Array()
	for i in 13:
		var angle := PI + PI * i / 12.0
		shoulders.append(centre + Vector2(cos(angle) * side * 0.36, side * 0.44 + sin(angle) * side * 0.34))
	draw_colored_polygon(shoulders, FIGURE)


## The emblem as a picture [param pixels] wide, for a menu's row.
static func icon(emblem: String, pixels := 18) -> Texture2D:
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
