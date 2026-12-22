class_name EmblemArt
extends RefCounted
## [QoL] THE HUNDRED GLYPHS A PLAYER'S EMBLEM MAY WEAR (the owner,
## 2026-12-21: "can you create 100 simple but beautiful emblems for choosing
## besides 5 mana symbols?" — style C, "player chooses mana symbol and the
## glyph becomes colored in that mana"). A player's emblem is a color (W, U,
## B, R or G) and, if they chose one, a glyph ([member PlayerProfiles]'s
## `mark`); with none it is the plain mana symbol ([ProfileEmblem]).
##
## THE LOOK: the glyph in the color's ink on a dark neutral round ground
## inside a thin gold rim. A mana symbol is the other way round — a disc of
## its color with a dark glyph — so an emblem never passes for one.
##
## DRAWN HERE, AT THE SIZE SHOWN: every glyph is a list of ops in a 0..1
## square, y down — `[1, polygon]` adds, `[0, polygon]` cuts, a third
## element the least glyph size in pixels the op is drawn from (a detail
## left out when small). [method image] fills each op span by span on a grid
## [constant SS] times finer ([method Image.fill_rect]) and boxes it down
## ([method Image.shrink_x2]): an anti-aliased edge at exactly the pixels
## asked for, on the canvas's own scale ([method ProfileEmblem.picture]),
## which a shrunk master does not give (femb phase 1 measured both:
## `compare_sizes`). 3–11 ms a glyph at 20–64 pixels on the desk. Nothing
## is read from anywhere: these shapes are this project's own drawings, as
## `tools/draw_our_art.gd`'s are, and no skin changes them.

## Subsamples per axis (a power of two: boxed down by halves).
const SS := 8
const COUNT := 100

## THE HUNDRED, in the order the picker shows them: [mark, words]. A mark is
## stored in the players file ([method PlayerProfiles.clean_mark]): never
## rename one; a new glyph goes at the end.
const GLYPHS := [
	["tower", "Tower"], ["crown", "Crown"], ["chalice", "Chalice"], ["dove", "Dove"], ["lion", "Lion"],
	["eagle", "Eagle"], ["wing", "Wing"], ["lily", "Fleur-de-lis"], ["lantern", "Lantern"], ["bell", "Bell"],
	["scales", "Scales"], ["helm", "Helm"], ["ring", "Ring"], ["laurel", "Laurel"], ["unicorn", "Unicorn"],
	["horn", "Horn"], ["star", "Star"], ["harp", "Harp"], ["candle", "Candle"], ["feather", "Feather"],
	["wave", "Wave"], ["key", "Key"], ["owl", "Owl"], ["book", "Book"], ["anchor", "Anchor"],
	["fish", "Fish"], ["kraken", "Kraken"], ["shell", "Shell"], ["trident", "Trident"], ["scroll", "Scroll"],
	["quill", "Quill"], ["lighthouse", "Lighthouse"], ["turtle", "Turtle"], ["swan", "Swan"], ["crystal", "Crystal"],
	["mask", "Mask"], ["compass", "Compass"], ["seahorse", "Seahorse"], ["moon", "Moon"], ["bat", "Bat"],
	["spider", "Spider"], ["hourglass", "Hourglass"], ["raven", "Raven"], ["serpent", "Serpent"], ["scorpion", "Scorpion"],
	["dagger", "Dagger"], ["scythe", "Scythe"], ["rat", "Rat"], ["cauldron", "Cauldron"], ["tombstone", "Tombstone"],
	["web", "Web"], ["chain", "Chain"], ["rose", "Rose"], ["vial", "Vial"], ["cat", "Cat"],
	["lock", "Lock"], ["die", "Die"], ["hand", "Hand"], ["ghost", "Ghost"], ["flame", "Flame"],
	["sword", "Sword"], ["pickaxe", "Pickaxe"], ["volcano", "Volcano"], ["dragon", "Dragon"], ["phoenix", "Phoenix"],
	["axe", "Axe"], ["boar", "Boar"], ["bull", "Bull"], ["horseshoe", "Horseshoe"], ["torch", "Torch"],
	["mountain", "Mountain"], ["shield", "Shield"], ["drum", "Drum"], ["horned_helm", "Horned helm"], ["fist", "Fist"],
	["ram", "Ram"], ["lightning", "Lightning"], ["goblin", "Goblin"], ["lizard", "Lizard"], ["leaf", "Oak leaf"],
	["stag", "Stag"], ["acorn", "Acorn"], ["paw", "Paw"], ["wolf", "Wolf"], ["bear", "Bear"],
	["mushroom", "Mushroom"], ["bow", "Bow"], ["pinecone", "Pine cone"], ["grapes", "Grapes"], ["hare", "Hare"],
	["fox", "Fox"], ["beetle", "Beetle"], ["butterfly", "Butterfly"], ["clover", "Clover"], ["sprout", "Sprout"],
	["wheat", "Wheat"], ["apple", "Apple"], ["snail", "Snail"], ["hedgehog", "Hedgehog"], ["mirror", "Mirror"],
]

## Each color's ink, [lit, dark]: the glyph runs from one to the other top to
## bottom. Black's is the grey-violet the 1997 black mana symbol is drawn
## in, so it shows on the dark ground.
const INKS := {
	"W": [Color(1.00, 0.98, 0.90), Color(0.90, 0.84, 0.66)],
	"U": [Color(0.64, 0.82, 1.00), Color(0.32, 0.56, 0.92)],
	"B": [Color(0.82, 0.76, 0.88), Color(0.56, 0.49, 0.64)],
	"R": [Color(1.00, 0.62, 0.48), Color(0.90, 0.32, 0.22)],
	"G": [Color(0.68, 0.92, 0.60), Color(0.34, 0.70, 0.36)],
}
## The ground, [lit, dark], lit from the top left; the rim's gold; the
## hairline outside it that keeps the rim on a pale panel.
const GROUND := [Color(0.27, 0.25, 0.25), Color(0.11, 0.10, 0.10)]
const GOLD_LIT := Color(1.00, 0.88, 0.52)
const GOLD_DARK := Color(0.60, 0.38, 0.08)
const EDGE := Color(0.10, 0.07, 0.04, 0.9)
## The ground's radius and the glyph's box, of the picture's width.
const DISC := 0.44
const GLYPH_BOX := 0.58

## Mark -> its place (1..[constant COUNT]). Built as the script loads, never
## on a first ask (a lazily filled static can be raced; the 2026-12-06
## lesson).
static var _places: Dictionary = _placed()
## The textures drawn so far: "mark|color|pixels" -> texture. The game's
## own thread only (the screens draw from it); cleared past
## [constant KEEP_MOST].
static var _kept := {}
const KEEP_MOST := 600
## The rim and the ground without a glyph, by their pixels ([method
## _ground]): the same for every glyph and every color.
static var _grounds := {}
const GROUNDS_MOST := 16


static func _placed() -> Dictionary:
	var out := {}
	for i in GLYPHS.size(): out[String(GLYPHS[i][0])] = i + 1
	return out


## Whether [param mark] is one of the hundred.
static func has(mark: String) -> bool:
	return _places.has(mark)


## [param mark]'s place, 1 to [constant COUNT]; 0 for none or one unknown
## here (the plain mana symbol).
static func position_of(mark: String) -> int:
	return int(_places.get(mark, 0))


## The mark at [param position] (1 to [constant COUNT]); "" at 0 and
## beyond.
static func mark_at(position: int) -> String:
	if position < 1 or position > GLYPHS.size(): return ""
	return String(GLYPHS[position - 1][0])


## The glyph's name as the picker says it; "" when unknown.
static func words_of(mark: String) -> String:
	var at := position_of(mark)
	return String(GLYPHS[at - 1][1]) if at > 0 else ""


## The emblem of [param mark] in [param color], [param pixels] square, kept.
static func texture(mark: String, color: String, pixels: int) -> Texture2D:
	var key := "%s|%s|%d" % [mark, color, pixels]
	var kept: Variant = _kept.get(key)
	if kept is Texture2D: return kept
	if _kept.size() >= KEEP_MOST: _kept.clear()
	var made := ImageTexture.create_from_image(image(mark, color, pixels))
	_kept[key] = made
	return made


## The emblem of [param mark] in [param color] ("W" for one not a color),
## [param pixels] square: the gold rim, the dark ground, the glyph in the
## color's ink. A mark unknown here draws the ground alone.
static func image(mark: String, color: String, pixels: int) -> Image:
	var px := clampi(pixels, 8, 512)
	var ink: Array = INKS.get(color, INKS["W"])
	var img := Image.new()
	img.copy_from(_ground(px))
	if has(mark):
		var glyph := fit(glyph_ops(mark), Vector2(0.5, 0.5), GLYPH_BOX)
		var top := 0.5 - GLYPH_BOX / 2.0
		_paint(img, _mask(glyph, px, px * GLYPH_BOX), _ramp(ink[0], ink[1], px, top, top + GLYPH_BOX))
	return img


## THE RIM AND THE GROUND, PAINTED ONCE A SIZE (smoothness campaign
## 2026-12-22): they are five sixths of an emblem's work and the same under
## every glyph, so turning the glyphs and a list of players painted them
## over and over. Copied by [method image], never changed in place.
static func _ground(px: int) -> Image:
	var kept: Variant = _grounds.get(px)
	if kept is Image: return kept
	var img := Image.create_empty(px, px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var middle := Vector2(0.5, 0.5)
	var rim := maxf(1.0, px * 0.035) / px
	var hair := maxf(0.6, px * 0.012) / px
	_paint(img, _mask([[1, circle(middle, DISC + rim + hair)]], px), _flat(EDGE))
	_paint(img, _mask([[1, circle(middle, DISC + rim)]], px), _ramp(GOLD_LIT, GOLD_DARK, px, 0.05, 0.95))
	_paint(img, _mask([[1, circle(middle, DISC)]], px), _sheen(GROUND[0], GROUND[1], px))
	if _grounds.size() >= GROUNDS_MOST: _grounds.clear()
	_grounds[px] = img
	return img


# -------------------------------------------------------- the painting --

static func _flat(c: Color) -> Callable:
	return func(_x: int, _y: int) -> Color: return c


## A ramp from [param lit] at [param from] of the height to [param dark] at
## [param to].
static func _ramp(lit: Color, dark: Color, px: int, from: float, to: float) -> Callable:
	return func(_x: int, y: int) -> Color:
		return lit.lerp(dark, clampf(((y + 0.5) / px - from) / maxf(0.01, to - from), 0.0, 1.0))


## A ramp lit from the top left.
static func _sheen(lit: Color, dark: Color, px: int) -> Callable:
	return func(x: int, y: int) -> Color:
		return lit.lerp(dark, clampf(((x + 0.5) * 0.35 + (y + 0.5) * 0.65) / px * 1.15 - 0.1, 0.0, 1.0))


## [param cover] (0..1 a pixel) painted over [param img] with [param paint].
static func _paint(img: Image, cover: PackedFloat32Array, paint: Callable) -> void:
	var px := img.get_width()
	for y in px:
		for x in px:
			var a: float = cover[y * px + x]
			if a <= 0.002: continue
			var top: Color = paint.call(x, y)
			top.a *= a
			var under := img.get_pixel(x, y)
			var alpha: float = top.a + under.a * (1.0 - top.a)
			var keep: float = under.a * (1.0 - top.a)
			img.set_pixel(x, y, Color((top.r * top.a + under.r * keep) / alpha,
				(top.g * top.a + under.g * keep) / alpha, (top.b * top.a + under.b * keep) / alpha, alpha))


## How much of each of [param px] x [param px] pixels [param ops] cover: the
## ops filled in order on the fine grid, then boxed down. An op whose least
## size is above [param glyph_px] is left out.
static func _mask(ops: Array, px: int, glyph_px := 1.0e9) -> PackedFloat32Array:
	var n := px * SS
	var grid := Image.create_empty(n, n, false, Image.FORMAT_L8)
	grid.fill(Color(0, 0, 0))
	for op in ops:
		if (op as Array).size() > 2 and glyph_px < float(op[2]): continue
		_fill(grid, n, op[1], Color(1, 1, 1) if int(op[0]) == 1 else Color(0, 0, 0))
	var k := SS
	while k > 1:
		grid.shrink_x2()
		k /= 2
	var bytes := grid.get_data()
	var out := PackedFloat32Array()
	out.resize(px * px)
	for i in px * px: out[i] = bytes[i] / 255.0
	return out


## [param shape] filled on [param grid] ([param n] square) one span a row,
## even-odd.
static func _fill(grid: Image, n: int, shape: PackedVector2Array, ink: Color) -> void:
	if shape.size() < 3: return
	var top := 1.0e9
	var bottom := -1.0e9
	for p in shape:
		top = minf(top, p.y)
		bottom = maxf(bottom, p.y)
	var count := shape.size()
	for row in range(maxi(0, int(floor(top * n))), mini(n - 1, int(ceil(bottom * n))) + 1):
		var y := (row + 0.5) / n
		var xs: Array[float] = []
		var j := count - 1
		for i in count:
			var a := shape[i]
			var b := shape[j]
			if (a.y > y) != (b.y > y): xs.append(a.x + (y - a.y) / (b.y - a.y) * (b.x - a.x))
			j = i
		if xs.size() < 2: continue
		xs.sort()
		var k := 0
		while k + 1 < xs.size():
			var x0 := maxi(0, int(ceil(xs[k] * n - 0.5)))
			var x1 := mini(n - 1, int(floor(xs[k + 1] * n - 0.5)))
			if x1 >= x0: grid.fill_rect(Rect2i(x0, row, x1 - x0 + 1, 1), ink)
			k += 2


# ----------------------------------------------------- shapes and moves --

static func circle(c: Vector2, r: float) -> PackedVector2Array:
	return ellipse(c, r, r)


static func ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var n := clampi(int(maxf(rx, ry) * 220.0), 16, 96)
	var out := PackedVector2Array()
	for i in n:
		var t := TAU * i / n
		out.append(c + Vector2(cos(t) * rx, sin(t) * ry))
	return out


## The arc of an ellipse from [param a0] to [param a1] (radians; y down, so
## a quarter turn is the bottom).
static func arc(c: Vector2, rx: float, ry: float, a0: float, a1: float, steps := 24) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in steps + 1:
		var t := lerpf(a0, a1, float(i) / steps)
		out.append(c + Vector2(cos(t) * rx, sin(t) * ry))
	return out


static func rect(x0: float, y0: float, x1: float, y1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])


static func poly(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points: out.append(Vector2(p[0], p[1]))
	return out


## A capsule from [param a] to [param b], [param r] round.
static func capsule(a: Vector2, b: Vector2, r: float) -> PackedVector2Array:
	var normal := (b - a).normalized().orthogonal() * -1.0 if a != b else Vector2.UP
	var out := PackedVector2Array()
	for i in 13: out.append(b + normal.rotated(-PI * i / 12.0) * r)
	for i in 13: out.append(a - normal.rotated(-PI * i / 12.0) * r)
	return out


## An almond from [param a] to [param b], [param width] wide at its middle.
static func almond(a: Vector2, b: Vector2, width: float) -> PackedVector2Array:
	var along := b - a
	var side := along.orthogonal().normalized() * width / 2.0
	var out := PackedVector2Array()
	for i in 13:
		var t := float(i) / 12.0
		out.append(a + along * t + side * sin(PI * t))
	for i in range(11, 0, -1):
		var t := float(i) / 12.0
		out.append(a + along * t - side * sin(PI * t))
	return out


## A stroke along [param points], [param w0] wide at the start to [param w1]
## at the end, round at every joint: each segment and joint its own add.
static func stroke(points: Array, w0: float, w1 := -1.0) -> Array:
	if w1 < 0.0: w1 = w0
	var pts: Array[Vector2] = []
	for p in points: pts.append(p if p is Vector2 else Vector2(p[0], p[1]))
	var total := 0.0
	for i in range(1, pts.size()): total += pts[i].distance_to(pts[i - 1])
	var ops := []
	var run := 0.0
	for i in pts.size():
		var w := lerpf(w0, w1, run / maxf(total, 0.0001)) / 2.0
		ops.append([1, circle(pts[i], w)])
		if i + 1 < pts.size():
			var seg := pts[i + 1].distance_to(pts[i])
			var w_next := lerpf(w0, w1, (run + seg) / maxf(total, 0.0001)) / 2.0
			var normal := (pts[i + 1] - pts[i]).normalized().orthogonal()
			ops.append([1, PackedVector2Array([pts[i] + normal * w, pts[i + 1] + normal * w_next,
				pts[i + 1] - normal * w_next, pts[i] - normal * w])])
			run += seg
	return ops


## [method stroke] as cuts, from [param least] pixels (0: always).
static func groove(points: Array, width: float, least := 0.0) -> Array:
	var out := []
	for op in stroke(points, width):
		out.append([0, op[1], least] if least > 0.0 else [0, op[1]])
	return out


## A curve through [param points] ([x, y], or [x, y, 1] for a sharp corner),
## closed, smoothed as a Catmull-Rom spline.
static func smooth(points: Array, steps := 10) -> PackedVector2Array:
	var pts: Array[Vector2] = []
	var sharp: Array[bool] = []
	for p in points:
		pts.append(Vector2(p[0], p[1]))
		sharp.append((p as Array).size() > 2 and int(p[2]) == 1)
	var n := pts.size()
	var out := PackedVector2Array()
	for i in n:
		var p1 := pts[i]
		var p2 := pts[(i + 1) % n]
		var p0 := p1 if sharp[i] else pts[(i - 1 + n) % n]
		var p3 := p2 if sharp[(i + 1) % n] else pts[(i + 2) % n]
		for s in steps:
			var t := float(s) / steps
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t))
	return out


## The left-right mirror (about 0.5) of a point list for [method smooth],
## in the opposite order.
static func mirrored(points: Array) -> Array:
	var out := []
	for i in range(points.size() - 1, -1, -1):
		var p: Array = (points[i] as Array).duplicate()
		p[0] = 1.0 - float(p[0])
		out.append(p)
	return out


## [param left] and its mirror as one closed outline, the two ends on the
## middle line shared.
static func both_sides(left: Array) -> PackedVector2Array:
	var right := mirrored(left)
	return smooth(left + right.slice(1, right.size() - 1))


static func mirror_ops(ops: Array) -> Array:
	return _moved(ops, func(p: Vector2) -> Vector2: return Vector2(1.0 - p.x, p.y))


static func translate(ops: Array, by: Vector2) -> Array:
	return _moved(ops, func(p: Vector2) -> Vector2: return p + by)


## [param ops] turned by [param angle] and scaled by [param scale] about the
## middle.
static func turn(ops: Array, angle: float, scale := 1.0) -> Array:
	return _moved(ops, func(p: Vector2) -> Vector2: return Vector2(0.5, 0.5) + (p - Vector2(0.5, 0.5)).rotated(angle) * scale)


## The unit-square glyph [param ops] set in a box [param scale] wide about
## [param centre].
static func fit(ops: Array, centre: Vector2, scale: float) -> Array:
	return _moved(ops, func(p: Vector2) -> Vector2: return centre + (p - Vector2(0.5, 0.5)) * scale)


static func _moved(ops: Array, move: Callable) -> Array:
	var out := []
	for op in ops:
		var moved := PackedVector2Array()
		for p in (op[1] as PackedVector2Array): moved.append(move.call(p))
		var copy: Array = (op as Array).duplicate()
		copy[1] = moved
		out.append(copy)
	return out


static func star(c: Vector2, outer: float, inner: float, points: int, rot := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points * 2:
		var t := rot - PI / 2.0 + PI * i / points
		out.append(c + Vector2(cos(t), sin(t)) * (outer if i % 2 == 0 else inner))
	return out


## A ring: [param r] round, [param width] wide (an add and a cut).
static func ring(c: Vector2, r: float, width: float) -> Array:
	return [[1, circle(c, r)], [0, circle(c, r - width)]]


# ------------------------------------------------------------ the glyphs --

## The ops of [param mark] in the unit square.
static func glyph_ops(mark: String) -> Array:
	match mark:
		"tower": return _m_tower()
		"crown": return _m_crown()
		"chalice": return _m_chalice()
		"dove": return _m_dove()
		"lion": return _m_lion()
		"eagle": return _m_eagle()
		"wing": return _m_wing()
		"lily": return _m_lily()
		"lantern": return _m_lantern()
		"bell": return _m_bell()
		"scales": return _m_scales()
		"helm": return _m_helm()
		"ring": return _m_ring()
		"laurel": return _m_laurel()
		"unicorn": return _m_unicorn()
		"horn": return _m_horn()
		"star": return _m_star()
		"harp": return _m_harp()
		"candle": return _m_candle()
		"feather": return _m_feather()
		"wave": return _m_wave()
		"key": return _m_key()
		"owl": return _m_owl()
		"book": return _m_book()
		"anchor": return _m_anchor()
		"fish": return _m_fish()
		"kraken": return _m_kraken()
		"shell": return _m_shell()
		"trident": return _m_trident()
		"scroll": return _m_scroll()
		"quill": return _m_quill()
		"lighthouse": return _m_lighthouse()
		"turtle": return _m_turtle()
		"swan": return _m_swan()
		"crystal": return _m_crystal()
		"mask": return _m_mask()
		"compass": return _m_compass()
		"seahorse": return _m_seahorse()
		"moon": return _m_moon()
		"bat": return _m_bat()
		"spider": return _m_spider()
		"hourglass": return _m_hourglass()
		"raven": return _m_raven()
		"serpent": return _m_serpent()
		"scorpion": return _m_scorpion()
		"dagger": return _m_dagger()
		"scythe": return _m_scythe()
		"rat": return _m_rat()
		"cauldron": return _m_cauldron()
		"tombstone": return _m_tombstone()
		"web": return _m_web()
		"chain": return _m_chain()
		"rose": return _m_rose()
		"vial": return _m_vial()
		"cat": return _m_cat()
		"lock": return _m_lock()
		"die": return _m_die()
		"hand": return _m_hand()
		"ghost": return _m_ghost()
		"flame": return _m_flame()
		"sword": return _m_sword()
		"pickaxe": return _m_pickaxe()
		"volcano": return _m_volcano()
		"dragon": return _m_dragon()
		"phoenix": return _m_phoenix()
		"axe": return _m_axe()
		"boar": return _m_boar()
		"bull": return _m_bull()
		"horseshoe": return _m_horseshoe()
		"torch": return _m_torch()
		"mountain": return _m_mountain()
		"shield": return _m_shield()
		"drum": return _m_drum()
		"horned_helm": return _m_horned_helm()
		"fist": return _m_fist()
		"ram": return _m_ram()
		"lightning": return _m_lightning()
		"goblin": return _m_goblin()
		"lizard": return _m_lizard()
		"leaf": return _m_leaf()
		"stag": return _m_stag()
		"acorn": return _m_acorn()
		"paw": return _m_paw()
		"wolf": return _m_wolf()
		"bear": return _m_bear()
		"mushroom": return _m_mushroom()
		"bow": return _m_bow()
		"pinecone": return _m_pinecone()
		"grapes": return _m_grapes()
		"hare": return _m_hare()
		"fox": return _m_fox()
		"beetle": return _m_beetle()
		"butterfly": return _m_butterfly()
		"clover": return _m_clover()
		"sprout": return _m_sprout()
		"wheat": return _m_wheat()
		"apple": return _m_apple()
		"snail": return _m_snail()
		"hedgehog": return _m_hedgehog()
		"mirror": return _m_mirror()
	return []


static func _m_tower() -> Array:
	return [
		[1, rect(0.29, 0.34, 0.71, 0.95)],
		[1, poly([[0.20, 0.30], [0.80, 0.30], [0.71, 0.40], [0.29, 0.40]])],
		[1, rect(0.20, 0.07, 0.80, 0.31)],
		[0, rect(0.34, 0.07, 0.43, 0.18)],
		[0, rect(0.57, 0.07, 0.66, 0.18)],
		[0, rect(0.42, 0.74, 0.58, 0.96)],
		[0, circle(Vector2(0.5, 0.74), 0.08)],
		[0, capsule(Vector2(0.5, 0.50), Vector2(0.5, 0.58), 0.035), 30],
	]


static func _m_crown() -> Array:
	return [
		[1, poly([[0.17, 0.76], [0.11, 0.30], [0.33, 0.52], [0.50, 0.22], [0.67, 0.52], [0.89, 0.30], [0.83, 0.76]])],
		[1, rect(0.16, 0.70, 0.84, 0.88)],
		[1, circle(Vector2(0.11, 0.26), 0.075)],
		[1, circle(Vector2(0.50, 0.17), 0.08)],
		[1, circle(Vector2(0.89, 0.26), 0.075)],
		[0, rect(0.16, 0.695, 0.84, 0.725), 30],
		[0, circle(Vector2(0.33, 0.80), 0.04), 15],
		[0, circle(Vector2(0.50, 0.80), 0.045), 15],
		[0, circle(Vector2(0.67, 0.80), 0.04), 15],
	]


static func _m_chalice() -> Array:
	var bowl := PackedVector2Array([Vector2(0.17, 0.08), Vector2(0.83, 0.08)])
	bowl.append_array(arc(Vector2(0.5, 0.10), 0.33, 0.38, 0.0, PI, 28))
	return [
		[1, bowl],
		[1, rect(0.45, 0.44, 0.55, 0.82)],
		[1, ellipse(Vector2(0.5, 0.60), 0.09, 0.065)],
		[1, poly([[0.25, 0.92], [0.75, 0.92], [0.61, 0.79], [0.39, 0.79]])],
		[1, capsule(Vector2(0.25, 0.92), Vector2(0.75, 0.92), 0.04)],
		[0, rect(0.16, 0.19, 0.84, 0.225), 30],
	]


static func _m_dove() -> Array:
	var body := smooth([[0.05, 0.47, 1], [0.12, 0.40], [0.20, 0.38], [0.27, 0.42], [0.42, 0.50], [0.60, 0.54],
		[0.76, 0.55], [0.96, 0.48, 1], [0.92, 0.58], [0.97, 0.66, 1], [0.76, 0.66], [0.54, 0.72], [0.34, 0.68],
		[0.20, 0.59], [0.12, 0.52], [0.07, 0.50, 1]])
	var wing := smooth([[0.28, 0.50], [0.32, 0.30], [0.46, 0.14], [0.64, 0.07], [0.86, 0.04, 1], [0.76, 0.13, 1],
		[0.88, 0.15, 1], [0.76, 0.23, 1], [0.86, 0.27, 1], [0.72, 0.33, 1], [0.79, 0.39, 1], [0.64, 0.44, 1],
		[0.62, 0.53]])
	return [[1, body], [1, wing], [0, circle(Vector2(0.17, 0.45), 0.025), 20]]


static func _m_lion() -> Array:
	var ops := [[1, smooth([[0.40, 0.10], [0.60, 0.05], [0.78, 0.12], [0.90, 0.28], [0.95, 0.48], [0.90, 0.68],
		[0.78, 0.84], [0.60, 0.94], [0.42, 0.90], [0.36, 0.70], [0.34, 0.40]])]]
	for i in 9:
		var t := -PI * 0.55 + PI * 1.15 * i / 8.0
		ops.append([1, circle(Vector2(0.62, 0.50) + Vector2(cos(t), sin(t)) * 0.34, 0.095)])
	ops.append_array(groove([Vector2(0.47, 0.16), Vector2(0.53, 0.36), Vector2(0.52, 0.60), Vector2(0.44, 0.84)], 0.05))
	ops.append([1, smooth([[0.46, 0.20], [0.30, 0.26], [0.16, 0.36], [0.06, 0.44, 1], [0.06, 0.56, 1], [0.14, 0.60],
		[0.20, 0.66], [0.13, 0.72, 1], [0.24, 0.80], [0.40, 0.80], [0.48, 0.62], [0.50, 0.40]])])
	ops.append([0, almond(Vector2(0.24, 0.38), Vector2(0.36, 0.36), 0.06)])
	ops.append([0, poly([[0.14, 0.62], [0.30, 0.64], [0.30, 0.66], [0.14, 0.65]]), 30])
	return ops


static func _m_eagle() -> Array:
	var wing := [[0.44, 0.40], [0.30, 0.28], [0.16, 0.16], [0.04, 0.10, 1], [0.10, 0.25, 1], [0.03, 0.29, 1],
		[0.12, 0.39, 1], [0.05, 0.45, 1], [0.16, 0.52, 1], [0.12, 0.58, 1], [0.28, 0.58], [0.44, 0.56]]
	return [
		[1, smooth(wing)], [1, smooth(mirrored(wing))],
		[1, ellipse(Vector2(0.5, 0.50), 0.11, 0.21)],
		[1, circle(Vector2(0.5, 0.22), 0.085)],
		[1, poly([[0.44, 0.20], [0.34, 0.25], [0.45, 0.28]])],
		[1, poly([[0.42, 0.66], [0.58, 0.66], [0.68, 0.90], [0.5, 0.82], [0.32, 0.90]])],
		[0, circle(Vector2(0.47, 0.20), 0.02), 20],
	] + stroke([Vector2(0.44, 0.66), Vector2(0.34, 0.78)], 0.05) + stroke([Vector2(0.56, 0.66), Vector2(0.66, 0.78)], 0.05)


static func _m_wing() -> Array:
	var ops := [[1, ellipse(Vector2(0.24, 0.40), 0.17, 0.15)]]
	var feathers := [[Vector2(0.28, 0.30), Vector2(0.94, 0.08), 0.16], [Vector2(0.26, 0.38), Vector2(0.88, 0.30), 0.15],
		[Vector2(0.24, 0.46), Vector2(0.78, 0.52), 0.14], [Vector2(0.22, 0.52), Vector2(0.64, 0.72), 0.13],
		[Vector2(0.20, 0.56), Vector2(0.46, 0.90), 0.12]]
	for f in feathers: ops.append_array(stroke([f[0], f[1]], f[2], 0.05))
	for k in 4:
		var a: Vector2 = (feathers[k][1] as Vector2).lerp(feathers[k + 1][1], 0.5)
		ops.append_array(groove([Vector2(0.36, 0.42 + k * 0.05), a], 0.025, 15))
	return ops


static func _m_lily() -> Array:
	var ops := [[1, smooth([[0.5, 0.03, 1], [0.61, 0.17], [0.64, 0.34], [0.57, 0.52], [0.5, 0.60, 1], [0.43, 0.52],
		[0.36, 0.34], [0.39, 0.17]])]]
	var curl := stroke([Vector2(0.44, 0.58), Vector2(0.30, 0.46), Vector2(0.17, 0.34), Vector2(0.07, 0.40),
		Vector2(0.08, 0.53), Vector2(0.17, 0.55)], 0.13, 0.06)
	ops.append_array(curl)
	ops.append_array(mirror_ops(curl))
	ops.append([1, capsule(Vector2(0.28, 0.63), Vector2(0.72, 0.63), 0.055)])
	ops.append([1, smooth([[0.43, 0.66], [0.5, 0.96, 1], [0.57, 0.66]])])
	var foot := stroke([Vector2(0.42, 0.68), Vector2(0.30, 0.78), Vector2(0.24, 0.90)], 0.09, 0.04)
	ops.append_array(foot)
	ops.append_array(mirror_ops(foot))
	return ops


static func _m_lantern() -> Array:
	return [
		[1, circle(Vector2(0.5, 0.13), 0.12)], [0, circle(Vector2(0.5, 0.13), 0.065)],
		[1, poly([[0.26, 0.30], [0.74, 0.30], [0.62, 0.20], [0.38, 0.20]])],
		[1, rect(0.30, 0.30, 0.70, 0.80)],
		[0, rect(0.37, 0.37, 0.63, 0.73)],
		[1, smooth([[0.5, 0.42, 1], [0.58, 0.56], [0.56, 0.66], [0.5, 0.70], [0.44, 0.66], [0.42, 0.56]])],
		[1, poly([[0.22, 0.80], [0.78, 0.80], [0.70, 0.93], [0.30, 0.93]])],
	]


static func _m_bell() -> Array:
	return [
		[1, smooth([[0.5, 0.12], [0.66, 0.17], [0.72, 0.34], [0.75, 0.60], [0.92, 0.78, 1], [0.08, 0.78, 1],
			[0.25, 0.60], [0.28, 0.34], [0.34, 0.17]])],
		[1, capsule(Vector2(0.10, 0.79), Vector2(0.90, 0.79), 0.045)],
		[1, circle(Vector2(0.5, 0.89), 0.075)],
		[1, circle(Vector2(0.5, 0.08), 0.065)], [0, circle(Vector2(0.5, 0.08), 0.03)],
		[0, rect(0.27, 0.66, 0.73, 0.69), 30],
	]


static func _m_scales() -> Array:
	var ops := [
		[1, rect(0.46, 0.16, 0.54, 0.86)],
		[1, capsule(Vector2(0.10, 0.25), Vector2(0.90, 0.25), 0.04)],
		[1, circle(Vector2(0.5, 0.14), 0.06)],
		[1, poly([[0.28, 0.94], [0.72, 0.94], [0.60, 0.84], [0.40, 0.84]])],
	]
	for side in [0.0, 1.0]:
		var c := Vector2(absf(side - 0.15), 0.60)
		var pan := PackedVector2Array([c + Vector2(-0.15, 0.0), c + Vector2(0.15, 0.0)])
		pan.append_array(arc(c, 0.15, 0.11, 0.0, PI, 14))
		ops.append([1, pan])
		ops.append_array(stroke([Vector2(absf(side - 0.13), 0.27), c + Vector2(-0.12, 0.0)], 0.03))
		ops.append_array(stroke([Vector2(absf(side - 0.13), 0.27), c + Vector2(0.12, 0.0)], 0.03))
	return ops


static func _m_helm() -> Array:
	# A crested helmet seen from the side, facing left: the crest arching
	# over it, the eyes and the mouth open in one T.
	var ops := [[1, smooth([[0.82, 0.92, 1], [0.86, 0.62], [0.78, 0.38], [0.60, 0.28], [0.40, 0.30], [0.26, 0.38],
		[0.18, 0.50], [0.16, 0.66, 1], [0.24, 0.70], [0.28, 0.92, 1], [0.52, 0.92, 1], [0.56, 0.78], [0.64, 0.92, 1]])]]
	ops.append([0, poly([[0.15, 0.48], [0.42, 0.47], [0.42, 0.55], [0.32, 0.56], [0.34, 0.94], [0.27, 0.94],
		[0.25, 0.57], [0.15, 0.58]])])
	ops.append_array(groove([Vector2(0.24, 0.34), Vector2(0.38, 0.22), Vector2(0.58, 0.18), Vector2(0.76, 0.26),
		Vector2(0.88, 0.44)], 0.15, 15))
	ops.append_array(stroke([Vector2(0.24, 0.30), Vector2(0.38, 0.12), Vector2(0.58, 0.06), Vector2(0.78, 0.12),
		Vector2(0.92, 0.30), Vector2(0.96, 0.50)], 0.13, 0.06))
	return ops


static func _m_ring() -> Array:
	return [
		[1, circle(Vector2(0.5, 0.62), 0.33)], [0, circle(Vector2(0.5, 0.62), 0.23)],
		[1, poly([[0.36, 0.30], [0.64, 0.30], [0.58, 0.38], [0.42, 0.38]])],
		[1, poly([[0.5, 0.03], [0.68, 0.17], [0.5, 0.34], [0.32, 0.17]])],
		[0, poly([[0.5, 0.06], [0.52, 0.17], [0.5, 0.30], [0.48, 0.17]]), 30],
	]


static func _m_laurel() -> Array:
	var ops := []
	var centre := Vector2(0.5, 0.52)
	var branch: Array = []
	var stem: Array[Vector2] = []
	for i in 8:
		var t := deg_to_rad(lerpf(100.0, 250.0, i / 7.0))
		stem.append(centre + Vector2(cos(t), sin(t)) * 0.34)
	branch.append_array(stroke(stem, 0.06))
	for i in 5:
		var t := deg_to_rad(lerpf(115.0, 238.0, i / 4.0))
		var at := centre + Vector2(cos(t), sin(t)) * 0.34
		var along := Vector2(-sin(t), cos(t))
		var out := (at - centre).normalized()
		branch.append([1, almond(at, at + (along + out * 0.8).normalized() * 0.21, 0.12)])
		branch.append([1, almond(at, at + (along - out * 0.8).normalized() * 0.18, 0.10)])
	ops.append_array(branch)
	ops.append_array(mirror_ops(branch))
	return ops


static func _m_unicorn() -> Array:
	var ops := [[1, smooth([[0.88, 0.96, 1], [0.82, 0.62], [0.70, 0.40], [0.62, 0.30], [0.66, 0.12, 1],
		[0.56, 0.24], [0.44, 0.30], [0.28, 0.46], [0.15, 0.60], [0.09, 0.70, 1], [0.15, 0.79], [0.28, 0.79],
		[0.40, 0.72], [0.50, 0.80], [0.48, 0.96, 1]])]]
	ops.append_array(stroke([Vector2(0.46, 0.30), Vector2(0.28, 0.03)], 0.09, 0.02))
	for i in 4: ops.append([1, circle(Vector2(0.76 + i * 0.03, 0.36 + i * 0.13), 0.07)])
	ops.append([0, almond(Vector2(0.38, 0.42), Vector2(0.48, 0.40), 0.05), 15])
	ops.append([0, circle(Vector2(0.16, 0.70), 0.022), 30])
	return ops


static func _m_horn() -> Array:
	# A drinking horn: the thin tip curling low on the left, the mouth open
	# high on the right.
	var ops := stroke([Vector2(0.07, 0.58), Vector2(0.12, 0.78), Vector2(0.28, 0.88), Vector2(0.48, 0.82),
		Vector2(0.63, 0.62), Vector2(0.71, 0.42)], 0.05, 0.30)
	var mouth := PackedVector2Array()
	var hollow := PackedVector2Array()
	for i in 32:
		var t := TAU * i / 32.0
		var p := Vector2(cos(t) * 0.18, sin(t) * 0.09).rotated(0.42)
		mouth.append(Vector2(0.75, 0.32) + p)
		hollow.append(Vector2(0.755, 0.31) + p * 0.62)
	ops.append([1, mouth])
	ops.append([0, hollow])
	ops.append_array(groove([Vector2(0.40, 0.76), Vector2(0.52, 0.96)], 0.025, 30))
	ops.append_array(groove([Vector2(0.54, 0.56), Vector2(0.74, 0.70)], 0.025, 30))
	return ops


static func _m_star() -> Array:
	return [[1, star(Vector2(0.5, 0.53), 0.48, 0.21, 7)], [0, circle(Vector2(0.5, 0.53), 0.06), 30]]


static func _m_harp() -> Array:
	var ops := stroke([Vector2(0.20, 0.92), Vector2(0.22, 0.10)], 0.10)
	ops.append_array(stroke([Vector2(0.22, 0.10), Vector2(0.40, 0.20), Vector2(0.62, 0.16), Vector2(0.80, 0.07),
		Vector2(0.86, 0.16)], 0.09))
	ops.append_array(stroke([Vector2(0.86, 0.16), Vector2(0.56, 0.58), Vector2(0.34, 0.90)], 0.11))
	ops.append_array(stroke([Vector2(0.18, 0.92), Vector2(0.40, 0.92)], 0.08))
	for i in 4:
		var x := 0.32 + i * 0.11
		var bottom := 0.86 - i * 0.16
		ops.append_array(stroke([Vector2(x, 0.20), Vector2(x, bottom)], 0.03))
	return ops


static func _m_candle() -> Array:
	return [
		[1, rect(0.38, 0.38, 0.62, 0.84)],
		[1, capsule(Vector2(0.40, 0.38), Vector2(0.40, 0.50), 0.035)],
		[1, smooth([[0.5, 0.04, 1], [0.59, 0.18], [0.58, 0.28], [0.5, 0.32], [0.42, 0.28], [0.41, 0.18]])],
		[1, rect(0.485, 0.30, 0.515, 0.38)],
		[1, ellipse(Vector2(0.5, 0.88), 0.32, 0.07)],
		[1, circle(Vector2(0.86, 0.80), 0.07)], [0, circle(Vector2(0.86, 0.80), 0.035)],
		[0, rect(0.38, 0.38, 0.62, 0.40), 30],
	]


static func _m_feather() -> Array:
	var ops := [[1, smooth([[0.90, 0.04, 1], [0.84, 0.30], [0.66, 0.54], [0.44, 0.72], [0.24, 0.80, 1],
		[0.26, 0.60], [0.40, 0.38], [0.62, 0.18]])]]
	ops.append_array(stroke([Vector2(0.08, 0.96), Vector2(0.30, 0.70)], 0.06))
	ops.append([0, poly([[0.74, 0.44], [0.86, 0.34], [0.82, 0.40]])])
	ops.append([0, poly([[0.36, 0.44], [0.28, 0.54], [0.30, 0.48]])])
	ops.append_array(groove([Vector2(0.28, 0.76), Vector2(0.84, 0.10)], 0.022, 15))
	return ops


static func _m_wave() -> Array:
	var ops := [[1, smooth([[0.03, 0.93, 1], [0.03, 0.76], [0.18, 0.68], [0.36, 0.58], [0.52, 0.44], [0.64, 0.30],
		[0.78, 0.20], [0.92, 0.24], [0.97, 0.40], [0.97, 0.93, 1]])]]
	ops.append_array(stroke([Vector2(0.90, 0.25), Vector2(0.78, 0.14), Vector2(0.62, 0.10), Vector2(0.47, 0.15),
		Vector2(0.38, 0.26), Vector2(0.38, 0.37), Vector2(0.45, 0.43), Vector2(0.53, 0.40)], 0.15, 0.05))
	for c in [Vector2(0.20, 0.80), Vector2(0.48, 0.74), Vector2(0.76, 0.66)]:
		ops.append([0, arc(c, 0.10, 0.06, PI * 1.1, PI * 1.9, 10) + arc(c + Vector2(0, 0.025), 0.10, 0.06,
			PI * 1.9, PI * 1.1, 10), 15])
	return ops


static func _m_key() -> Array:
	return turn([
		[1, circle(Vector2(0.5, 0.21), 0.19)], [0, circle(Vector2(0.5, 0.21), 0.08)],
		[1, rect(0.435, 0.36, 0.565, 0.94)],
		[1, rect(0.40, 0.37, 0.60, 0.44)],
		[1, rect(0.565, 0.68, 0.74, 0.78)],
		[1, rect(0.565, 0.84, 0.71, 0.94)],
	], -PI / 4.0, 1.10)


static func _m_owl() -> Array:
	return [
		[1, ellipse(Vector2(0.5, 0.60), 0.28, 0.33)],
		[1, ellipse(Vector2(0.5, 0.35), 0.25, 0.21)],
		[1, poly([[0.25, 0.10], [0.39, 0.20], [0.28, 0.27]])],
		[1, poly([[0.75, 0.10], [0.61, 0.20], [0.72, 0.27]])],
		[0, circle(Vector2(0.405, 0.35), 0.085)],
		[0, circle(Vector2(0.595, 0.35), 0.085)],
		[1, circle(Vector2(0.41, 0.36), 0.042)],
		[1, circle(Vector2(0.59, 0.36), 0.042)],
		[0, poly([[0.465, 0.42], [0.535, 0.42], [0.5, 0.50]]), 15],
		[1, capsule(Vector2(0.42, 0.92), Vector2(0.44, 0.96), 0.035)],
		[1, capsule(Vector2(0.58, 0.92), Vector2(0.56, 0.96), 0.035)],
	] + groove([Vector2(0.30, 0.48), Vector2(0.28, 0.62), Vector2(0.35, 0.80)], 0.03, 15) \
		+ groove([Vector2(0.70, 0.48), Vector2(0.72, 0.62), Vector2(0.65, 0.80)], 0.03, 15)


static func _m_book() -> Array:
	var page := [[0.5, 0.28, 1], [0.32, 0.20], [0.07, 0.24, 1], [0.07, 0.80, 1], [0.30, 0.76], [0.5, 0.84, 1]]
	var ops := [[1, smooth(page)], [1, smooth(mirrored(page))], [0, rect(0.485, 0.30, 0.515, 0.86), 15]]
	for i in 4:
		var y := 0.36 + i * 0.1
		ops.append([0, poly([[0.14, y], [0.42, y + 0.02], [0.42, y + 0.045], [0.14, y + 0.025]]), 30])
		ops.append([0, poly([[0.86, y], [0.58, y + 0.02], [0.58, y + 0.045], [0.86, y + 0.025]]), 30])
	return ops


static func _m_anchor() -> Array:
	var ops := [[1, circle(Vector2(0.5, 0.10), 0.09)], [0, circle(Vector2(0.5, 0.10), 0.04)],
		[1, rect(0.44, 0.17, 0.56, 0.84)], [1, capsule(Vector2(0.27, 0.26), Vector2(0.73, 0.26), 0.06)]]
	ops.append_array(stroke(Array(arc(Vector2(0.5, 0.52), 0.36, 0.36, deg_to_rad(15.0), deg_to_rad(165.0), 16)), 0.12))
	ops.append([1, poly([[0.13, 0.46], [0.02, 0.68], [0.24, 0.66]])])
	ops.append([1, poly([[0.87, 0.46], [0.98, 0.68], [0.76, 0.66]])])
	return ops


static func _m_fish() -> Array:
	return [
		[1, smooth([[0.06, 0.50, 1], [0.22, 0.31], [0.46, 0.25], [0.65, 0.35], [0.74, 0.50, 1], [0.65, 0.65],
			[0.46, 0.75], [0.22, 0.69]])],
		[1, poly([[0.70, 0.50], [0.95, 0.24], [0.88, 0.50], [0.95, 0.76]])],
		[1, poly([[0.36, 0.28], [0.50, 0.13], [0.56, 0.29]])],
		[1, poly([[0.40, 0.72], [0.46, 0.84], [0.54, 0.72]])],
		[0, circle(Vector2(0.21, 0.45), 0.035)],
		[0, arc(Vector2(0.20, 0.50), 0.14, 0.20, -0.7, 0.7, 8) + arc(Vector2(0.22, 0.50), 0.14, 0.20, 0.7, -0.7, 8), 15],
	]


static func _m_kraken() -> Array:
	var ops := [[1, smooth([[0.5, 0.05], [0.71, 0.13], [0.78, 0.33], [0.70, 0.52], [0.30, 0.52], [0.22, 0.33],
		[0.29, 0.13]])]]
	var arms := [[Vector2(0.34, 0.48), Vector2(0.18, 0.60), Vector2(0.06, 0.78), Vector2(0.14, 0.90),
		Vector2(0.22, 0.84)], [Vector2(0.42, 0.50), Vector2(0.34, 0.70), Vector2(0.30, 0.94)],
		[Vector2(0.48, 0.52), Vector2(0.47, 0.74), Vector2(0.42, 0.88)]]
	for arm in arms:
		var one := stroke(arm, 0.10, 0.035)
		ops.append_array(one)
		ops.append_array(mirror_ops(one))
	ops.append([0, almond(Vector2(0.35, 0.34), Vector2(0.45, 0.36), 0.07)])
	ops.append([0, almond(Vector2(0.65, 0.34), Vector2(0.55, 0.36), 0.07)])
	return ops


static func _m_shell() -> Array:
	var ops := [[1, smooth([[0.5, 0.92, 1], [0.30, 0.84], [0.11, 0.65], [0.05, 0.42], [0.12, 0.22], [0.30, 0.09],
		[0.5, 0.05], [0.70, 0.09], [0.88, 0.22], [0.95, 0.42], [0.89, 0.65], [0.70, 0.84]])]]
	ops.append([1, rect(0.36, 0.84, 0.64, 0.95)])
	for i in 5:
		var t := deg_to_rad(lerpf(-160.0, -20.0, (i + 0.5) / 5.0))
		ops.append_array(groove([Vector2(0.5, 0.86), Vector2(0.5, 0.86) + Vector2(cos(t), sin(t)) * 0.80], 0.035, 15))
	return ops


static func _m_trident() -> Array:
	var ops := [[1, rect(0.44, 0.30, 0.56, 0.97)], [1, rect(0.44, 0.12, 0.56, 0.40)]]
	ops.append_array(stroke([Vector2(0.20, 0.16), Vector2(0.22, 0.33), Vector2(0.5, 0.42), Vector2(0.78, 0.33),
		Vector2(0.80, 0.16)], 0.11))
	for x in [0.20, 0.5, 0.80]:
		ops.append([1, poly([[x - 0.09, 0.18], [x, 0.01], [x + 0.09, 0.18]])])
	ops.append([1, capsule(Vector2(0.38, 0.56), Vector2(0.62, 0.56), 0.045)])
	return ops


static func _m_scroll() -> Array:
	var ops := [[1, rect(0.24, 0.18, 0.76, 0.82)],
		[1, capsule(Vector2(0.15, 0.17), Vector2(0.85, 0.17), 0.085)],
		[1, capsule(Vector2(0.15, 0.83), Vector2(0.85, 0.83), 0.085)],
		[0, circle(Vector2(0.15, 0.17), 0.035)], [0, circle(Vector2(0.85, 0.83), 0.035)],
		[0, rect(0.20, 0.255, 0.80, 0.27), 15], [0, rect(0.20, 0.73, 0.80, 0.745), 15]]
	for i in 4: ops.append([0, rect(0.32, 0.36 + i * 0.09, 0.68 - (i % 2) * 0.08, 0.38 + i * 0.09), 30])
	return ops


static func _m_quill() -> Array:
	var ops := [[1, smooth([[0.10, 0.94], [0.08, 0.78], [0.18, 0.68], [0.42, 0.68], [0.52, 0.78], [0.50, 0.94]])],
		[1, rect(0.20, 0.60, 0.40, 0.70)], [1, capsule(Vector2(0.17, 0.60), Vector2(0.43, 0.60), 0.03)]]
	ops.append([1, smooth([[0.94, 0.04, 1], [0.86, 0.24], [0.72, 0.40], [0.52, 0.52], [0.40, 0.56, 1], [0.46, 0.44],
		[0.60, 0.28], [0.76, 0.14]])])
	ops.append_array(stroke([Vector2(0.30, 0.66), Vector2(0.86, 0.12)], 0.035))
	ops.append([0, rect(0.10, 0.80, 0.50, 0.83), 30])
	return ops


static func _m_lighthouse() -> Array:
	return [
		[1, poly([[0.38, 0.32], [0.62, 0.32], [0.69, 0.90], [0.31, 0.90]])],
		[0, poly([[0.37, 0.48], [0.64, 0.48], [0.65, 0.56], [0.36, 0.56]]), 15],
		[0, poly([[0.35, 0.68], [0.66, 0.68], [0.67, 0.76], [0.34, 0.76]]), 15],
		[1, rect(0.40, 0.18, 0.60, 0.32)],
		[0, rect(0.45, 0.21, 0.55, 0.29)],
		[1, poly([[0.35, 0.18], [0.5, 0.05], [0.65, 0.18]])],
		[1, poly([[0.36, 0.23], [0.04, 0.12], [0.04, 0.33]])],
		[1, poly([[0.64, 0.23], [0.96, 0.12], [0.96, 0.33]])],
		[1, ellipse(Vector2(0.5, 0.92), 0.40, 0.065)],
	]


static func _m_turtle() -> Array:
	var ops := []
	for c in [Vector2(0.24, 0.30), Vector2(0.76, 0.30), Vector2(0.25, 0.76), Vector2(0.75, 0.76)]:
		ops.append([1, circle(c, 0.09)])
	ops.append([1, circle(Vector2(0.5, 0.12), 0.095)])
	ops.append([1, poly([[0.46, 0.86], [0.54, 0.86], [0.5, 0.97]])])
	ops.append([0, ellipse(Vector2(0.5, 0.53), 0.30, 0.34)])
	ops.append([1, ellipse(Vector2(0.5, 0.53), 0.27, 0.31)])
	var hexagon := PackedVector2Array()
	for i in 6: hexagon.append(Vector2(0.5, 0.53) + Vector2(cos(i * PI / 3.0), sin(i * PI / 3.0)) * 0.13)
	ops.append([0, hexagon, 15])
	ops.append([1, star(Vector2(0.5, 0.53), 0.10, 0.10, 3, PI / 6.0), 15])
	return ops


static func _m_swan() -> Array:
	var ops := [[1, smooth([[0.22, 0.64], [0.40, 0.58], [0.60, 0.52], [0.80, 0.42], [0.95, 0.32, 1], [0.90, 0.56],
		[0.76, 0.74], [0.52, 0.84], [0.30, 0.82], [0.17, 0.74]])]]
	ops.append_array(stroke([Vector2(0.30, 0.66), Vector2(0.19, 0.52), Vector2(0.18, 0.34), Vector2(0.25, 0.20),
		Vector2(0.36, 0.14)], 0.11, 0.08))
	ops.append([1, circle(Vector2(0.38, 0.15), 0.07)])
	ops.append([1, poly([[0.40, 0.10], [0.58, 0.20], [0.42, 0.20]])])
	ops.append([0, circle(Vector2(0.37, 0.13), 0.02), 20])
	ops.append_array(groove([Vector2(0.44, 0.66), Vector2(0.62, 0.62), Vector2(0.80, 0.50)], 0.03, 15))
	return ops


static func _m_crystal() -> Array:
	return [
		[1, poly([[0.39, 0.92], [0.39, 0.24], [0.5, 0.05], [0.61, 0.24], [0.61, 0.92]])],
		[1, poly([[0.12, 0.92], [0.10, 0.48], [0.20, 0.34], [0.30, 0.46], [0.34, 0.92]])],
		[1, poly([[0.88, 0.92], [0.90, 0.48], [0.80, 0.34], [0.70, 0.46], [0.66, 0.92]])],
		[0, poly([[0.49, 0.22], [0.51, 0.22], [0.51, 0.88], [0.49, 0.88]]), 30],
	]


static func _m_mask() -> Array:
	return [
		[1, smooth([[0.04, 0.36], [0.20, 0.26], [0.40, 0.28], [0.5, 0.35], [0.60, 0.28], [0.80, 0.26], [0.96, 0.36],
			[0.92, 0.54], [0.76, 0.66], [0.58, 0.62], [0.5, 0.54], [0.42, 0.62], [0.24, 0.66], [0.08, 0.54]])],
		[0, almond(Vector2(0.18, 0.44), Vector2(0.40, 0.42), 0.12)],
		[0, almond(Vector2(0.82, 0.44), Vector2(0.60, 0.42), 0.12)],
	] + stroke([Vector2(0.80, 0.62), Vector2(0.88, 0.96)], 0.06)


static func _m_compass() -> Array:
	return ring(Vector2(0.5, 0.5), 0.33, 0.06) + [
		[1, star(Vector2(0.5, 0.5), 0.48, 0.11, 4)],
		[1, star(Vector2(0.5, 0.5), 0.30, 0.08, 4, PI / 4.0)],
		[0, circle(Vector2(0.5, 0.5), 0.045)],
	]


static func _m_seahorse() -> Array:
	var ops := [[1, smooth([[0.52, 0.05], [0.61, 0.13], [0.63, 0.26], [0.59, 0.36], [0.68, 0.48], [0.68, 0.62],
		[0.60, 0.73], [0.47, 0.75], [0.38, 0.66], [0.34, 0.52], [0.40, 0.40], [0.34, 0.30], [0.12, 0.27, 1],
		[0.12, 0.19, 1], [0.36, 0.14], [0.44, 0.06]])]]
	ops.append_array(stroke([Vector2(0.52, 0.72), Vector2(0.56, 0.85), Vector2(0.66, 0.93), Vector2(0.75, 0.87),
		Vector2(0.71, 0.79), Vector2(0.64, 0.81)], 0.10, 0.045))
	ops.append([1, smooth([[0.66, 0.38], [0.80, 0.46], [0.80, 0.56], [0.67, 0.60]])])
	ops.append([0, circle(Vector2(0.47, 0.18), 0.03)])
	for i in 3: ops.append([0, rect(0.42, 0.46 + i * 0.08, 0.60, 0.475 + i * 0.08), 30])
	return ops


static func _m_moon() -> Array:
	return [
		[1, circle(Vector2(0.47, 0.50), 0.43)],
		[0, circle(Vector2(0.68, 0.42), 0.37)],
		[0, circle(Vector2(0.20, 0.42), 0.035), 15],
		[0, circle(Vector2(0.27, 0.66), 0.05), 15],
		[0, circle(Vector2(0.17, 0.58), 0.025), 30],
	]


static func _m_bat() -> Array:
	var wing := [[0.48, 0.42, 1], [0.36, 0.33], [0.20, 0.27], [0.03, 0.30, 1], [0.08, 0.44], [0.13, 0.64, 1],
		[0.19, 0.55], [0.29, 0.68, 1], [0.35, 0.58], [0.47, 0.66, 1]]
	return [
		[1, ellipse(Vector2(0.5, 0.54), 0.08, 0.17)],
		[1, circle(Vector2(0.5, 0.34), 0.08)],
		[1, poly([[0.43, 0.32], [0.44, 0.18], [0.49, 0.29]])],
		[1, poly([[0.57, 0.32], [0.56, 0.18], [0.51, 0.29]])],
		[1, smooth(wing)], [1, smooth(mirrored(wing))],
	]


static func _m_spider() -> Array:
	var ops := [[1, circle(Vector2(0.5, 0.64), 0.17)], [1, circle(Vector2(0.5, 0.40), 0.11)]]
	var knees := [0.16, 0.30, 0.46, 0.60]
	var feet := [0.06, 0.34, 0.64, 0.92]
	for side in [-1.0, 1.0]:
		for k in 4:
			ops.append_array(stroke([Vector2(0.5 + side * 0.05, 0.40 + k * 0.06),
				Vector2(0.5 + side * 0.27, knees[k]), Vector2(0.5 + side * 0.43, feet[k])], 0.08, 0.055))
	return ops


static func _m_hourglass() -> Array:
	return [
		[1, rect(0.20, 0.06, 0.80, 0.16)], [1, rect(0.20, 0.84, 0.80, 0.94)],
		[1, rect(0.23, 0.15, 0.30, 0.85)], [1, rect(0.70, 0.15, 0.77, 0.85)],
		[1, poly([[0.33, 0.15], [0.67, 0.15], [0.67, 0.24], [0.54, 0.50], [0.67, 0.76], [0.67, 0.85], [0.33, 0.85],
			[0.33, 0.76], [0.46, 0.50], [0.33, 0.24]])],
		[0, poly([[0.38, 0.20], [0.62, 0.20], [0.62, 0.24], [0.51, 0.45], [0.49, 0.45], [0.38, 0.24]]), 30],
		[0, poly([[0.49, 0.55], [0.51, 0.55], [0.62, 0.76], [0.62, 0.80], [0.38, 0.80], [0.38, 0.76]]), 30],
		[1, poly([[0.41, 0.30], [0.59, 0.30], [0.505, 0.44], [0.495, 0.44]]), 30],
		[1, poly([[0.39, 0.80], [0.61, 0.80], [0.61, 0.78], [0.50, 0.66], [0.39, 0.78]]), 30],
	]


static func _m_raven() -> Array:
	return [
		[1, smooth([[0.06, 0.30, 1], [0.22, 0.22], [0.34, 0.16], [0.47, 0.20], [0.56, 0.32], [0.70, 0.42],
			[0.95, 0.64, 1], [0.86, 0.74, 1], [0.66, 0.68], [0.50, 0.68], [0.36, 0.58], [0.30, 0.44], [0.24, 0.35],
			[0.08, 0.35, 1]])],
		[0, circle(Vector2(0.32, 0.25), 0.03), 20],
		[0, arc(Vector2(0.62, 0.46), 0.22, 0.12, PI * 0.95, PI * 0.25, 10) + arc(Vector2(0.62, 0.49), 0.22, 0.12,
			PI * 0.25, PI * 0.95, 10), 15],
	] + stroke([Vector2(0.44, 0.66), Vector2(0.42, 0.88), Vector2(0.36, 0.92)], 0.045) \
		+ stroke([Vector2(0.54, 0.66), Vector2(0.56, 0.88), Vector2(0.50, 0.92)], 0.045)


static func _m_serpent() -> Array:
	var ops := stroke([Vector2(0.62, 0.17), Vector2(0.40, 0.18), Vector2(0.26, 0.31), Vector2(0.37, 0.46),
		Vector2(0.60, 0.52), Vector2(0.73, 0.66), Vector2(0.64, 0.82), Vector2(0.42, 0.88), Vector2(0.20, 0.80)],
		0.19, 0.05)
	ops.append([1, ellipse(Vector2(0.72, 0.16), 0.14, 0.10)])
	ops.append([0, circle(Vector2(0.75, 0.13), 0.028), 15])
	ops.append_array(stroke([Vector2(0.84, 0.17), Vector2(0.93, 0.15)], 0.03))
	ops.append([1, poly([[0.91, 0.11], [0.98, 0.09], [0.95, 0.15], [0.98, 0.21], [0.91, 0.19]])])
	return ops


static func _m_scorpion() -> Array:
	var ops := [[1, ellipse(Vector2(0.5, 0.44), 0.12, 0.17)], [1, ellipse(Vector2(0.5, 0.27), 0.10, 0.07)]]
	var claw := stroke([Vector2(0.44, 0.26), Vector2(0.30, 0.20), Vector2(0.20, 0.10)], 0.07)
	claw.append([1, almond(Vector2(0.24, 0.12), Vector2(0.08, 0.02), 0.07)])
	claw.append([1, almond(Vector2(0.20, 0.12), Vector2(0.10, 0.18), 0.06)])
	for k in 3:
		claw.append_array(stroke([Vector2(0.42, 0.38 + k * 0.08), Vector2(0.26, 0.40 + k * 0.10),
			Vector2(0.18, 0.50 + k * 0.10)], 0.045))
	ops.append_array(claw)
	ops.append_array(mirror_ops(claw))
	ops.append_array(stroke([Vector2(0.5, 0.58), Vector2(0.52, 0.76), Vector2(0.62, 0.88), Vector2(0.76, 0.84),
		Vector2(0.82, 0.70), Vector2(0.78, 0.60)], 0.10, 0.06))
	ops.append([1, poly([[0.74, 0.62], [0.84, 0.48], [0.84, 0.64]])])
	return ops


static func _m_dagger() -> Array:
	return [
		[1, poly([[0.5, 0.03], [0.60, 0.15], [0.58, 0.58], [0.42, 0.58], [0.40, 0.15]])],
		[1, capsule(Vector2(0.24, 0.63), Vector2(0.76, 0.63), 0.06)],
		[1, rect(0.44, 0.66, 0.56, 0.86)],
		[1, circle(Vector2(0.5, 0.90), 0.075)],
		[0, poly([[0.49, 0.14], [0.51, 0.14], [0.51, 0.54], [0.49, 0.54]]), 30],
	]


static func _m_scythe() -> Array:
	var ops := stroke([Vector2(0.26, 0.96), Vector2(0.35, 0.56), Vector2(0.42, 0.10)], 0.10)
	ops.append([1, smooth([[0.38, 0.06, 1], [0.62, 0.03], [0.85, 0.12], [0.98, 0.34, 1], [0.78, 0.25], [0.58, 0.24],
		[0.40, 0.26, 1]])])
	ops.append_array(stroke([Vector2(0.34, 0.60), Vector2(0.16, 0.55)], 0.08))
	return ops


static func _m_rat() -> Array:
	var ops := [[1, smooth([[0.05, 0.64, 1], [0.15, 0.53], [0.28, 0.46], [0.46, 0.40], [0.64, 0.42], [0.77, 0.53],
		[0.80, 0.68], [0.70, 0.77], [0.40, 0.78], [0.24, 0.74], [0.12, 0.70]])]]
	ops.append([1, circle(Vector2(0.29, 0.42), 0.085)])
	ops.append([0, circle(Vector2(0.29, 0.42), 0.04), 15])
	ops.append_array(stroke([Vector2(0.78, 0.66), Vector2(0.90, 0.60), Vector2(0.95, 0.44), Vector2(0.89, 0.28)],
		0.05, 0.02))
	ops.append([0, circle(Vector2(0.17, 0.56), 0.025), 15])
	ops.append_array(stroke([Vector2(0.30, 0.76), Vector2(0.28, 0.86)], 0.05))
	ops.append_array(stroke([Vector2(0.60, 0.76), Vector2(0.62, 0.86)], 0.05))
	return ops


static func _m_cauldron() -> Array:
	return [
		[1, smooth([[0.13, 0.40], [0.87, 0.40], [0.91, 0.60], [0.80, 0.80], [0.62, 0.88], [0.38, 0.88], [0.20, 0.80],
			[0.09, 0.60]])],
		[1, capsule(Vector2(0.10, 0.40), Vector2(0.90, 0.40), 0.055)],
		[1, poly([[0.24, 0.80], [0.32, 0.84], [0.20, 0.96]])],
		[1, poly([[0.76, 0.80], [0.68, 0.84], [0.80, 0.96]])],
		[1, circle(Vector2(0.40, 0.26), 0.07)], [1, circle(Vector2(0.57, 0.17), 0.06)],
		[1, circle(Vector2(0.65, 0.29), 0.045)], [1, circle(Vector2(0.46, 0.06), 0.04)],
		[0, rect(0.12, 0.46, 0.88, 0.48), 30],
	]


static func _m_tombstone() -> Array:
	return [
		[1, smooth([[0.24, 0.86, 1], [0.24, 0.34], [0.30, 0.17], [0.5, 0.09], [0.70, 0.17], [0.76, 0.34],
			[0.76, 0.86, 1]])],
		[1, capsule(Vector2(0.10, 0.88), Vector2(0.90, 0.88), 0.06)],
		[0, rect(0.34, 0.38, 0.66, 0.43), 15],
		[0, rect(0.34, 0.52, 0.66, 0.56), 15],
		[0, rect(0.34, 0.64, 0.58, 0.68), 15],
	]


static func _m_web() -> Array:
	var ops := []
	var centre := Vector2(0.5, 0.5)
	for i in 8:
		var t := PI / 8.0 + i * PI / 4.0
		ops.append_array(stroke([centre, centre + Vector2(cos(t), sin(t)) * 0.48], 0.075))
	for r in [0.20, 0.38]:
		var loop: Array[Vector2] = []
		for i in 9:
			var t := PI / 8.0 + i * PI / 4.0
			loop.append(centre + Vector2(cos(t), sin(t)) * r)
		ops.append_array(stroke(loop, 0.065))
	return ops


static func _m_chain() -> Array:
	var ops := [
		[1, capsule(Vector2(0.5, 0.15), Vector2(0.5, 0.31), 0.15)], [0, capsule(Vector2(0.5, 0.15), Vector2(0.5, 0.31), 0.07)],
		[1, capsule(Vector2(0.5, 0.69), Vector2(0.5, 0.85), 0.15)], [0, capsule(Vector2(0.5, 0.69), Vector2(0.5, 0.85), 0.07)],
		[1, capsule(Vector2(0.5, 0.30), Vector2(0.5, 0.70), 0.055)],
	]
	return turn(ops, PI / 4.0, 0.98)


static func _m_rose() -> Array:
	var ops := [[1, circle(Vector2(0.5, 0.33), 0.25)], [1, circle(Vector2(0.36, 0.18), 0.12)],
		[1, circle(Vector2(0.64, 0.18), 0.12)], [0, circle(Vector2(0.5, 0.07), 0.06)]]
	ops.append_array(groove(Array(arc(Vector2(0.5, 0.33), 0.13, 0.12, PI * 0.9, PI * 2.4, 14)), 0.035, 15))
	ops.append_array(groove(Array(arc(Vector2(0.5, 0.36), 0.21, 0.17, PI * 0.15, PI * 0.85, 10)), 0.035, 15))
	ops.append_array(stroke([Vector2(0.5, 0.56), Vector2(0.48, 0.76), Vector2(0.52, 0.96)], 0.065))
	ops.append([1, almond(Vector2(0.48, 0.74), Vector2(0.20, 0.64), 0.14)])
	ops.append([1, almond(Vector2(0.50, 0.70), Vector2(0.80, 0.62), 0.13)])
	ops.append([1, poly([[0.52, 0.84], [0.62, 0.82], [0.52, 0.88]])])
	return ops


static func _m_vial() -> Array:
	return [
		[1, circle(Vector2(0.5, 0.64), 0.31)],
		[1, rect(0.41, 0.16, 0.59, 0.40)],
		[1, capsule(Vector2(0.37, 0.18), Vector2(0.63, 0.18), 0.035)],
		[1, rect(0.43, 0.04, 0.57, 0.15)],
		[0, smooth([[0.26, 0.60], [0.38, 0.55], [0.5, 0.60], [0.62, 0.55], [0.74, 0.60], [0.74, 0.63], [0.62, 0.58],
			[0.5, 0.63], [0.38, 0.58], [0.26, 0.63]], 6), 15],
		[0, circle(Vector2(0.42, 0.74), 0.035), 15],
		[0, circle(Vector2(0.56, 0.82), 0.025), 30],
	]


static func _m_cat() -> Array:
	var ops := [[1, smooth([[0.30, 0.94], [0.25, 0.72], [0.31, 0.52], [0.40, 0.42], [0.60, 0.42], [0.69, 0.55],
		[0.73, 0.76], [0.70, 0.94]])]]
	ops.append([1, circle(Vector2(0.5, 0.29), 0.155)])
	ops.append([1, poly([[0.37, 0.22], [0.35, 0.04], [0.48, 0.16]])])
	ops.append([1, poly([[0.63, 0.22], [0.65, 0.04], [0.52, 0.16]])])
	ops.append_array(stroke([Vector2(0.70, 0.92), Vector2(0.86, 0.88), Vector2(0.93, 0.72), Vector2(0.86, 0.58)],
		0.075, 0.05))
	ops.append([0, almond(Vector2(0.39, 0.28), Vector2(0.47, 0.29), 0.05), 15])
	ops.append([0, almond(Vector2(0.61, 0.28), Vector2(0.53, 0.29), 0.05), 15])
	return ops


static func _m_lock() -> Array:
	var ops := stroke([Vector2(0.30, 0.46), Vector2(0.30, 0.28), Vector2(0.36, 0.14), Vector2(0.5, 0.09),
		Vector2(0.64, 0.14), Vector2(0.70, 0.28), Vector2(0.70, 0.46)], 0.10)
	ops.append([1, rect(0.18, 0.44, 0.82, 0.94)])
	ops.append([0, circle(Vector2(0.5, 0.62), 0.065)])
	ops.append([0, poly([[0.465, 0.64], [0.535, 0.64], [0.56, 0.82], [0.44, 0.82]])])
	return ops


static func _m_die() -> Array:
	var ops := [
		[1, poly([[0.5, 0.06], [0.90, 0.25], [0.5, 0.44], [0.10, 0.25]])],
		[1, poly([[0.08, 0.30], [0.47, 0.49], [0.47, 0.95], [0.08, 0.76]])],
		[1, poly([[0.53, 0.49], [0.92, 0.30], [0.92, 0.76], [0.53, 0.95]])],
		[0, ellipse(Vector2(0.5, 0.25), 0.08, 0.045)],
		[0, circle(Vector2(0.20, 0.47), 0.05)], [0, circle(Vector2(0.36, 0.78), 0.05)],
		[0, circle(Vector2(0.64, 0.48), 0.05)], [0, circle(Vector2(0.725, 0.625), 0.05)],
		[0, circle(Vector2(0.81, 0.77), 0.05)],
	]
	return ops


static func _m_hand() -> Array:
	return [
		[1, smooth([[0.27, 0.94], [0.23, 0.62], [0.26, 0.46], [0.75, 0.46], [0.78, 0.62], [0.73, 0.94]])],
		[1, capsule(Vector2(0.31, 0.50), Vector2(0.31, 0.20), 0.055)],
		[1, capsule(Vector2(0.445, 0.48), Vector2(0.445, 0.09), 0.058)],
		[1, capsule(Vector2(0.58, 0.48), Vector2(0.58, 0.11), 0.058)],
		[1, capsule(Vector2(0.71, 0.52), Vector2(0.71, 0.24), 0.052)],
		[1, capsule(Vector2(0.26, 0.68), Vector2(0.09, 0.46), 0.06)],
		[0, arc(Vector2(0.5, 0.80), 0.12, 0.05, PI * 1.1, PI * 1.9, 8) + arc(Vector2(0.5, 0.82), 0.12, 0.05,
			PI * 1.9, PI * 1.1, 8), 30],
	]


static func _m_ghost() -> Array:
	return [
		[1, smooth([[0.5, 0.05], [0.70, 0.11], [0.80, 0.32], [0.82, 0.62], [0.86, 0.94, 1], [0.72, 0.83],
			[0.61, 0.95, 1], [0.5, 0.83], [0.39, 0.95, 1], [0.28, 0.83], [0.14, 0.94, 1], [0.18, 0.62], [0.20, 0.32],
			[0.30, 0.11]])],
		[0, ellipse(Vector2(0.40, 0.36), 0.065, 0.095)],
		[0, ellipse(Vector2(0.60, 0.36), 0.065, 0.095)],
		[0, ellipse(Vector2(0.5, 0.58), 0.055, 0.075), 15],
	]


static func _m_flame() -> Array:
	return [
		[1, smooth([[0.50, 0.95], [0.30, 0.89], [0.19, 0.72], [0.21, 0.52], [0.30, 0.40], [0.27, 0.26, 1],
			[0.39, 0.38], [0.42, 0.24], [0.48, 0.05, 1], [0.58, 0.24], [0.62, 0.34], [0.73, 0.17, 1], [0.76, 0.36],
			[0.81, 0.56], [0.80, 0.74], [0.70, 0.89]])],
		[0, smooth([[0.50, 0.88], [0.39, 0.80], [0.38, 0.66], [0.45, 0.55], [0.50, 0.42, 1], [0.56, 0.56],
			[0.62, 0.68], [0.61, 0.80]]), 15],
	]


static func _m_sword() -> Array:
	return turn([
		[1, poly([[0.5, 0.02], [0.585, 0.13], [0.585, 0.65], [0.415, 0.65], [0.415, 0.13]])],
		[1, capsule(Vector2(0.25, 0.69), Vector2(0.75, 0.69), 0.06)],
		[1, rect(0.45, 0.70, 0.55, 0.87)],
		[1, circle(Vector2(0.5, 0.90), 0.075)],
		[0, capsule(Vector2(0.5, 0.17), Vector2(0.5, 0.60), 0.015), 30],
	], PI / 4.0, 1.16)


static func _m_pickaxe() -> Array:
	var ops := stroke([Vector2(0.20, 0.95), Vector2(0.60, 0.24)], 0.11)
	ops.append([1, smooth([[0.04, 0.42, 1], [0.18, 0.21], [0.40, 0.10], [0.60, 0.08], [0.80, 0.13], [0.97, 0.30, 1],
		[0.80, 0.27], [0.60, 0.25], [0.40, 0.27], [0.22, 0.33]])])
	ops.append([1, rect(0.51, 0.10, 0.67, 0.28)])
	return ops


static func _m_volcano() -> Array:
	return [
		[1, poly([[0.04, 0.94], [0.96, 0.94], [0.65, 0.50], [0.58, 0.55], [0.50, 0.49], [0.42, 0.55], [0.35, 0.50]])],
		[1, circle(Vector2(0.47, 0.38), 0.075)],
		[1, circle(Vector2(0.55, 0.27), 0.09)],
		[1, circle(Vector2(0.67, 0.17), 0.095)],
		[1, circle(Vector2(0.81, 0.12), 0.075)],
		[0, poly([[0.47, 0.56], [0.53, 0.56], [0.48, 0.69], [0.55, 0.80], [0.50, 0.94], [0.44, 0.94], [0.49, 0.80],
			[0.42, 0.69]]), 15],
	]


static func _m_dragon() -> Array:
	return [
		[1, smooth([[0.05, 0.42, 1], [0.20, 0.36], [0.32, 0.30], [0.40, 0.22], [0.47, 0.24], [0.60, 0.05, 1],
			[0.59, 0.20], [0.67, 0.20], [0.89, 0.09, 1], [0.75, 0.30], [0.83, 0.40], [0.97, 0.44, 1], [0.85, 0.52],
			[0.89, 0.64], [0.98, 0.75, 1], [0.84, 0.76], [0.79, 0.95, 1], [0.56, 0.95, 1], [0.54, 0.74],
			[0.44, 0.66], [0.26, 0.65], [0.11, 0.63, 1], [0.21, 0.55], [0.32, 0.53, 1], [0.17, 0.50], [0.05, 0.48, 1]])],
		[0, almond(Vector2(0.34, 0.36), Vector2(0.47, 0.32), 0.06)],
		[0, circle(Vector2(0.12, 0.43), 0.02), 30],
	]


static func _m_phoenix() -> Array:
	# Rising, seen from the side: one wing high, the tail a trail of flame.
	var ops := [[1, smooth([[0.56, 0.44], [0.44, 0.30], [0.30, 0.18], [0.12, 0.03, 1], [0.21, 0.20], [0.07, 0.24, 1],
		[0.22, 0.33], [0.10, 0.42, 1], [0.28, 0.46], [0.40, 0.56]])]]
	ops.append_array(stroke([Vector2(0.72, 0.22), Vector2(0.56, 0.44), Vector2(0.40, 0.64)], 0.17, 0.12))
	ops.append([1, circle(Vector2(0.75, 0.19), 0.08)])
	ops.append([1, poly([[0.80, 0.14], [0.95, 0.19], [0.80, 0.24]])])
	ops.append([1, poly([[0.70, 0.14], [0.64, 0.02], [0.75, 0.11], [0.80, 0.01], [0.80, 0.12]])])
	ops.append_array(stroke([Vector2(0.40, 0.62), Vector2(0.22, 0.78), Vector2(0.06, 0.94)], 0.11, 0.02))
	ops.append_array(stroke([Vector2(0.44, 0.66), Vector2(0.38, 0.84), Vector2(0.34, 0.98)], 0.09, 0.02))
	ops.append_array(stroke([Vector2(0.38, 0.62), Vector2(0.18, 0.62), Vector2(0.03, 0.56)], 0.08, 0.02))
	ops.append([0, circle(Vector2(0.76, 0.17), 0.022), 15])
	return ops


static func _m_axe() -> Array:
	var ops := stroke([Vector2(0.30, 0.96), Vector2(0.50, 0.06)], 0.08)
	ops.append([1, smooth([[0.46, 0.14], [0.66, 0.06], [0.86, 0.10, 1], [0.94, 0.30], [0.86, 0.52, 1],
		[0.66, 0.54], [0.42, 0.44]])])
	ops.append([1, poly([[0.46, 0.20], [0.30, 0.24], [0.44, 0.36]])])
	ops.append([0, smooth([[0.84, 0.15], [0.89, 0.30], [0.84, 0.46], [0.81, 0.46], [0.86, 0.30], [0.81, 0.15]], 6), 30])
	return ops


static func _m_boar() -> Array:
	# A boar's head: long snout, a pointed ear, a tusk curving up.
	var ops := [[1, smooth([[0.05, 0.55, 1], [0.05, 0.72, 1], [0.22, 0.76], [0.42, 0.84], [0.64, 0.92],
		[0.90, 0.92, 1], [0.94, 0.62], [0.86, 0.38], [0.74, 0.28], [0.80, 0.06, 1], [0.60, 0.22], [0.44, 0.30],
		[0.24, 0.42]])]]
	ops.append_array(groove([Vector2(0.24, 0.74), Vector2(0.12, 0.60), Vector2(0.10, 0.40)], 0.12))
	ops.append_array(stroke([Vector2(0.24, 0.74), Vector2(0.13, 0.60), Vector2(0.11, 0.42)], 0.07, 0.025))
	ops.append([0, almond(Vector2(0.40, 0.44), Vector2(0.52, 0.42), 0.06)])
	ops.append([0, circle(Vector2(0.09, 0.62), 0.025), 15])
	return ops


static func _m_bull() -> Array:
	var horn := stroke([Vector2(0.38, 0.32), Vector2(0.22, 0.28), Vector2(0.11, 0.16), Vector2(0.12, 0.03)], 0.11, 0.03)
	var ear := [[1, almond(Vector2(0.32, 0.40), Vector2(0.10, 0.44), 0.10)]]
	var ops := [[1, smooth([[0.35, 0.28], [0.65, 0.28], [0.71, 0.46], [0.63, 0.80], [0.57, 0.93], [0.43, 0.93],
		[0.37, 0.80], [0.29, 0.46]])]]
	ops.append_array(horn + mirror_ops(horn) + ear + mirror_ops(ear))
	ops.append([0, almond(Vector2(0.36, 0.46), Vector2(0.44, 0.48), 0.05)])
	ops.append([0, almond(Vector2(0.64, 0.46), Vector2(0.56, 0.48), 0.05)])
	ops.append([0, circle(Vector2(0.45, 0.82), 0.03), 15])
	ops.append([0, circle(Vector2(0.55, 0.82), 0.03), 15])
	return ops


static func _m_horseshoe() -> Array:
	var ops := stroke(Array(arc(Vector2(0.5, 0.44), 0.32, 0.36, deg_to_rad(-40.0), deg_to_rad(220.0), 24)), 0.17)
	for i in 6:
		var t := deg_to_rad(lerpf(-10.0, 190.0, (i + 0.5) / 6.0))
		ops.append([0, circle(Vector2(0.5, 0.44) + Vector2(cos(t) * 0.32, sin(t) * 0.36), 0.025), 15])
	return ops


static func _m_torch() -> Array:
	return [
		[1, poly([[0.43, 0.46], [0.57, 0.46], [0.535, 0.95], [0.465, 0.95]])],
		[1, poly([[0.34, 0.37], [0.66, 0.37], [0.59, 0.48], [0.41, 0.48]])],
		[1, smooth([[0.5, 0.02, 1], [0.60, 0.14], [0.70, 0.08, 1], [0.69, 0.24], [0.62, 0.36], [0.38, 0.36],
			[0.31, 0.26], [0.36, 0.14]])],
		[0, rect(0.44, 0.60, 0.56, 0.62), 30], [0, rect(0.45, 0.74, 0.55, 0.76), 30],
	]


static func _m_mountain() -> Array:
	return [
		[1, poly([[0.02, 0.90], [0.36, 0.24], [0.48, 0.46], [0.64, 0.14], [0.98, 0.90]])],
		[0, poly([[0.26, 0.44], [0.31, 0.40], [0.36, 0.46], [0.41, 0.40], [0.43, 0.44], [0.41, 0.44], [0.36, 0.50],
			[0.31, 0.44], [0.27, 0.48]]), 15],
		[0, poly([[0.53, 0.36], [0.58, 0.32], [0.64, 0.38], [0.70, 0.32], [0.75, 0.36], [0.73, 0.39], [0.70, 0.36],
			[0.64, 0.42], [0.58, 0.36], [0.55, 0.40]]), 15],
	]


static func _m_shield() -> Array:
	var outline := PackedVector2Array([Vector2(0.14, 0.06), Vector2(0.86, 0.06)])
	for i in 17:
		var t := float(i) / 16.0
		outline.append(Vector2(0.86, 0.44).lerp(Vector2(0.86, 0.78), t).lerp(Vector2(0.86, 0.78).lerp(Vector2(0.5, 0.96), t), t))
	for i in range(15, -1, -1):
		var t := float(i) / 16.0
		outline.append(Vector2(0.14, 0.44).lerp(Vector2(0.14, 0.78), t).lerp(Vector2(0.14, 0.78).lerp(Vector2(0.5, 0.96), t), t))
	return [
		[1, outline],
		[0, poly([[0.14, 0.62], [0.5, 0.30], [0.86, 0.62], [0.86, 0.76], [0.5, 0.44], [0.14, 0.76]])],
	]


static func _m_drum() -> Array:
	var ops := [[1, rect(0.16, 0.42, 0.84, 0.82)], [1, ellipse(Vector2(0.5, 0.82), 0.34, 0.11)],
		[0, ellipse(Vector2(0.5, 0.42), 0.36, 0.13)], [1, ellipse(Vector2(0.5, 0.42), 0.32, 0.10)]]
	for i in 4:
		ops.append_array(groove([Vector2(0.22 + i * 0.16, 0.56), Vector2(0.30 + i * 0.16, 0.76)], 0.03, 15))
	ops.append_array(stroke([Vector2(0.14, 0.06), Vector2(0.44, 0.34)], 0.045))
	ops.append_array(stroke([Vector2(0.86, 0.06), Vector2(0.56, 0.34)], 0.045))
	ops.append([1, circle(Vector2(0.14, 0.06), 0.055)])
	ops.append([1, circle(Vector2(0.86, 0.06), 0.055)])
	return ops


static func _m_horned_helm() -> Array:
	var dome := PackedVector2Array([Vector2(0.20, 0.62)])
	dome.append_array(arc(Vector2(0.5, 0.62), 0.30, 0.38, PI, TAU, 24))
	var horn := stroke([Vector2(0.24, 0.50), Vector2(0.12, 0.38), Vector2(0.06, 0.20), Vector2(0.11, 0.04)], 0.13, 0.03)
	var ops := [[1, dome], [1, rect(0.16, 0.58, 0.84, 0.72)], [1, poly([[0.45, 0.70], [0.55, 0.70], [0.53, 0.92],
		[0.47, 0.92]])]]
	ops.append_array(horn + mirror_ops(horn))
	ops.append([0, rect(0.20, 0.575, 0.80, 0.595), 30])
	for i in 5: ops.append([0, circle(Vector2(0.24 + i * 0.13, 0.65), 0.02), 30])
	return ops


static func _m_fist() -> Array:
	var ops := [[1, smooth([[0.20, 0.32], [0.80, 0.32], [0.86, 0.50], [0.82, 0.72], [0.68, 0.84], [0.40, 0.84],
		[0.24, 0.74], [0.17, 0.52]])]]
	for x in [0.29, 0.44, 0.59, 0.73]: ops.append([1, circle(Vector2(x, 0.30), 0.085)])
	for x in [0.365, 0.515, 0.66]: ops.append_array(groove([Vector2(x, 0.22), Vector2(x, 0.44)], 0.025, 15))
	ops.append_array(groove([Vector2(0.18, 0.60), Vector2(0.56, 0.50)], 0.17, 15))
	ops.append([1, capsule(Vector2(0.22, 0.60), Vector2(0.56, 0.50), 0.065)])
	ops.append([1, rect(0.34, 0.82, 0.68, 0.97)])
	return ops


static func _m_ram() -> Array:
	var horn := stroke([Vector2(0.40, 0.26), Vector2(0.28, 0.13), Vector2(0.13, 0.15), Vector2(0.05, 0.33),
		Vector2(0.11, 0.52), Vector2(0.24, 0.55), Vector2(0.29, 0.43), Vector2(0.21, 0.36)], 0.13, 0.05)
	var ops := [[1, smooth([[0.38, 0.24], [0.62, 0.24], [0.66, 0.48], [0.60, 0.80], [0.5, 0.93], [0.40, 0.80],
		[0.34, 0.48]])]]
	ops.append_array(horn + mirror_ops(horn))
	ops.append([0, almond(Vector2(0.40, 0.46), Vector2(0.46, 0.48), 0.045)])
	ops.append([0, almond(Vector2(0.60, 0.46), Vector2(0.54, 0.48), 0.045)])
	ops.append([0, poly([[0.44, 0.80], [0.56, 0.80], [0.5, 0.86]]), 15])
	return ops


static func _m_lightning() -> Array:
	return [[1, poly([[0.64, 0.02], [0.20, 0.55], [0.46, 0.55], [0.32, 0.98], [0.82, 0.39], [0.56, 0.39],
		[0.76, 0.02]])]]


static func _m_goblin() -> Array:
	var ear := [[1, poly([[0.32, 0.38], [0.02, 0.22], [0.30, 0.56]])]]
	return [
		[1, smooth([[0.5, 0.16], [0.67, 0.22], [0.73, 0.42], [0.68, 0.64], [0.58, 0.82], [0.5, 0.90], [0.42, 0.82],
			[0.32, 0.64], [0.27, 0.42], [0.33, 0.22]])],
		[0, almond(Vector2(0.35, 0.42), Vector2(0.47, 0.47), 0.07)],
		[0, almond(Vector2(0.65, 0.42), Vector2(0.53, 0.47), 0.07)],
		[0, smooth([[0.38, 0.66], [0.5, 0.71], [0.62, 0.66], [0.58, 0.74], [0.5, 0.77], [0.42, 0.74]], 6)],
		[1, poly([[0.45, 0.68], [0.48, 0.68], [0.465, 0.73]]), 30],
		[1, poly([[0.52, 0.68], [0.55, 0.68], [0.535, 0.73]]), 30],
	] + ear + mirror_ops(ear)


static func _m_lizard() -> Array:
	var ops := stroke([Vector2(0.5, 0.18), Vector2(0.5, 0.36), Vector2(0.51, 0.56), Vector2(0.58, 0.72),
		Vector2(0.70, 0.83), Vector2(0.76, 0.95)], 0.15, 0.02)
	ops.append([1, ellipse(Vector2(0.5, 0.12), 0.08, 0.10)])
	var legs := stroke([Vector2(0.46, 0.30), Vector2(0.30, 0.25), Vector2(0.23, 0.14)], 0.06) \
		+ stroke([Vector2(0.46, 0.52), Vector2(0.31, 0.58), Vector2(0.24, 0.70)], 0.06)
	ops.append_array(legs + mirror_ops(legs))
	return ops


static func _m_leaf() -> Array:
	var left := [[0.5, 0.90, 1], [0.40, 0.87], [0.28, 0.81], [0.23, 0.71], [0.36, 0.66, 1], [0.21, 0.60], [0.14, 0.49],
		[0.20, 0.41], [0.33, 0.43, 1], [0.19, 0.33], [0.21, 0.23], [0.31, 0.21], [0.38, 0.27, 1], [0.35, 0.15],
		[0.42, 0.07], [0.5, 0.04, 1]]
	var ops := [[1, both_sides(left)], [1, capsule(Vector2(0.5, 0.82), Vector2(0.5, 0.98), 0.04)],
		[0, capsule(Vector2(0.5, 0.20), Vector2(0.5, 0.84), 0.016), 15]]
	return turn(ops, PI / 7.0, 0.98)


static func _m_stag() -> Array:
	var ear := [[0.40, 0.44], [0.27, 0.36], [0.13, 0.42, 1], [0.26, 0.50], [0.38, 0.53]]
	var ops := [[1, smooth([[0.40, 0.38], [0.60, 0.38], [0.64, 0.52], [0.58, 0.84], [0.5, 0.92], [0.42, 0.84],
		[0.36, 0.52]])], [1, smooth(ear)], [1, smooth(mirrored(ear))]]
	var antler := stroke([Vector2(0.44, 0.38), Vector2(0.38, 0.27), Vector2(0.28, 0.18), Vector2(0.15, 0.08)], 0.08, 0.045)
	antler.append_array(stroke([Vector2(0.36, 0.25), Vector2(0.39, 0.10)], 0.06, 0.04))
	antler.append_array(stroke([Vector2(0.27, 0.18), Vector2(0.24, 0.05)], 0.055, 0.035))
	antler.append_array(stroke([Vector2(0.41, 0.33), Vector2(0.27, 0.30)], 0.055, 0.035))
	ops.append_array(antler + mirror_ops(antler))
	ops.append([0, circle(Vector2(0.44, 0.56), 0.03), 15])
	ops.append([0, circle(Vector2(0.56, 0.56), 0.03), 15])
	return ops


static func _m_acorn() -> Array:
	var cap := arc(Vector2(0.5, 0.45), 0.31, 0.21, PI, TAU, 24)
	cap.append_array(arc(Vector2(0.5, 0.45), 0.31, 0.07, 0.0, PI, 16))
	return [
		[1, ellipse(Vector2(0.5, 0.64), 0.23, 0.28)],
		[1, poly([[0.46, 0.88], [0.54, 0.88], [0.5, 0.97]])],
		[0, smooth([[0.18, 0.47], [0.5, 0.56], [0.82, 0.47], [0.82, 0.53], [0.5, 0.62], [0.18, 0.53]], 6)],
		[1, cap],
		[1, capsule(Vector2(0.5, 0.28), Vector2(0.57, 0.12), 0.045)],
		[0, rect(0.30, 0.36, 0.70, 0.38), 30],
	]


static func _m_paw() -> Array:
	return [
		[1, smooth([[0.5, 0.50], [0.70, 0.55], [0.78, 0.72], [0.66, 0.87], [0.5, 0.82], [0.34, 0.87], [0.22, 0.72],
			[0.30, 0.55]])],
		[1, ellipse(Vector2(0.20, 0.42), 0.085, 0.10)],
		[1, ellipse(Vector2(0.37, 0.27), 0.09, 0.11)],
		[1, ellipse(Vector2(0.63, 0.27), 0.09, 0.11)],
		[1, ellipse(Vector2(0.80, 0.42), 0.085, 0.10)],
	]


static func _m_wolf() -> Array:
	return [
		[1, smooth([[0.04, 0.52, 1], [0.14, 0.44], [0.30, 0.38], [0.40, 0.30], [0.44, 0.04, 1], [0.54, 0.22],
			[0.60, 0.06, 1], [0.66, 0.26], [0.76, 0.40], [0.86, 0.58], [0.94, 0.94, 1], [0.48, 0.94, 1],
			[0.46, 0.74], [0.34, 0.64], [0.16, 0.62], [0.06, 0.58, 1]])],
		[0, almond(Vector2(0.36, 0.42), Vector2(0.48, 0.40), 0.06)],
		[1, circle(Vector2(0.05, 0.53), 0.045)],
		[0, poly([[0.10, 0.585], [0.30, 0.575], [0.30, 0.595], [0.10, 0.60]]), 30],
		[0, poly([[0.56, 0.84], [0.62, 0.70], [0.66, 0.84], [0.72, 0.66], [0.76, 0.84]]), 30],
	]


static func _m_bear() -> Array:
	return [
		[1, circle(Vector2(0.23, 0.24), 0.12)], [1, circle(Vector2(0.77, 0.24), 0.12)],
		[0, circle(Vector2(0.23, 0.24), 0.05), 15], [0, circle(Vector2(0.77, 0.24), 0.05), 15],
		[1, ellipse(Vector2(0.5, 0.56), 0.35, 0.33)],
		[0, circle(Vector2(0.37, 0.50), 0.045)], [0, circle(Vector2(0.63, 0.50), 0.045)],
		[0, ellipse(Vector2(0.5, 0.68), 0.085, 0.06)],
		[0, rect(0.49, 0.70, 0.51, 0.80), 30],
	]


static func _m_mushroom() -> Array:
	var cap := PackedVector2Array()
	cap.append_array(arc(Vector2(0.5, 0.50), 0.44, 0.42, PI, TAU, 28))
	cap.append_array(arc(Vector2(0.5, 0.50), 0.44, 0.06, 0.0, PI, 14))
	return [
		[1, cap],
		[0, circle(Vector2(0.32, 0.30), 0.07)], [0, circle(Vector2(0.58, 0.22), 0.06)],
		[0, circle(Vector2(0.70, 0.40), 0.055)], [0, circle(Vector2(0.46, 0.44), 0.045), 15],
		[0, rect(0.30, 0.55, 0.70, 0.59)],
		[1, smooth([[0.38, 0.58], [0.62, 0.58], [0.66, 0.88], [0.5, 0.95], [0.34, 0.88]])],
	]


static func _m_bow() -> Array:
	var ops := stroke(Array(arc(Vector2(0.70, 0.5), 0.46, 0.46, deg_to_rad(118.0), deg_to_rad(242.0), 16)), 0.11)
	ops.append_array(stroke([Vector2(0.48, 0.10), Vector2(0.48, 0.90)], 0.035))
	ops.append_array(stroke([Vector2(0.14, 0.5), Vector2(0.90, 0.5)], 0.065))
	ops.append([1, poly([[0.02, 0.5], [0.18, 0.40], [0.18, 0.60]])])
	ops.append([1, poly([[0.78, 0.5], [0.96, 0.37], [0.90, 0.5]])])
	ops.append([1, poly([[0.78, 0.5], [0.96, 0.63], [0.90, 0.5]])])
	return ops


static func _m_pinecone() -> Array:
	var ops := []
	var rows := [[0.28, 2, 0.10], [0.42, 3, 0.11], [0.57, 3, 0.115], [0.71, 3, 0.10], [0.84, 2, 0.08]]
	for row in rows:
		var n := int(row[1])
		for i in n:
			var x := 0.5 + (i - (n - 1) / 2.0) * 0.17
			ops.append([0, circle(Vector2(x, row[0]), float(row[2]) + 0.025), 15])
			ops.append([1, circle(Vector2(x, row[0]), row[2])])
	ops.append([1, capsule(Vector2(0.5, 0.18), Vector2(0.55, 0.05), 0.04)])
	return ops


static func _m_grapes() -> Array:
	var ops := []
	var rows := [[0.30, 4], [0.46, 3], [0.62, 2], [0.78, 1]]
	for row in rows:
		var n := int(row[1])
		for i in n:
			var c := Vector2(0.5 + (i - (n - 1) / 2.0) * 0.18, row[0])
			ops.append([0, circle(c, 0.115), 15])
			ops.append([1, circle(c, 0.09)])
	ops.append_array(stroke([Vector2(0.5, 0.22), Vector2(0.5, 0.05)], 0.05))
	ops.append([1, almond(Vector2(0.52, 0.12), Vector2(0.86, 0.06), 0.13)])
	return ops


static func _m_hare() -> Array:
	return [
		[1, smooth([[0.30, 0.92], [0.27, 0.72], [0.35, 0.56], [0.52, 0.50], [0.72, 0.56], [0.84, 0.72],
			[0.83, 0.88], [0.70, 0.93]])],
		[1, circle(Vector2(0.31, 0.42), 0.13)],
		[1, poly([[0.18, 0.42], [0.12, 0.48], [0.22, 0.50]])],
		[1, almond(Vector2(0.34, 0.32), Vector2(0.44, 0.03), 0.10)],
		[1, almond(Vector2(0.38, 0.32), Vector2(0.60, 0.08), 0.10)],
		[1, circle(Vector2(0.88, 0.78), 0.065)],
		[1, capsule(Vector2(0.34, 0.90), Vector2(0.20, 0.92), 0.04)],
		[0, circle(Vector2(0.27, 0.39), 0.025), 15],
	]


static func _m_fox() -> Array:
	return [
		[1, smooth([[0.5, 0.92, 1], [0.38, 0.77], [0.20, 0.61], [0.06, 0.52, 1], [0.18, 0.44], [0.20, 0.28],
			[0.13, 0.05, 1], [0.36, 0.21], [0.5, 0.23], [0.64, 0.21], [0.87, 0.05, 1], [0.80, 0.28], [0.82, 0.44],
			[0.94, 0.52, 1], [0.80, 0.61], [0.62, 0.77]])],
		[0, almond(Vector2(0.32, 0.44), Vector2(0.43, 0.49), 0.06)],
		[0, almond(Vector2(0.68, 0.44), Vector2(0.57, 0.49), 0.06)],
		[0, poly([[0.22, 0.14], [0.34, 0.25], [0.26, 0.30]]), 15],
		[0, poly([[0.78, 0.14], [0.66, 0.25], [0.74, 0.30]]), 15],
	]


static func _m_beetle() -> Array:
	var ops := [[1, ellipse(Vector2(0.5, 0.60), 0.24, 0.31)], [0, rect(0.20, 0.31, 0.80, 0.345)],
		[1, ellipse(Vector2(0.5, 0.26), 0.13, 0.08)], [0, rect(0.488, 0.35, 0.512, 0.90)]]
	var side := stroke([Vector2(0.46, 0.20), Vector2(0.34, 0.06)], 0.035)
	for k in 3:
		side.append_array(stroke([Vector2(0.30, 0.44 + k * 0.15), Vector2(0.15, 0.40 + k * 0.17),
			Vector2(0.09, 0.48 + k * 0.17)], 0.045))
	ops.append_array(side + mirror_ops(side))
	ops.append([0, circle(Vector2(0.40, 0.58), 0.035), 30])
	ops.append([0, circle(Vector2(0.60, 0.72), 0.035), 30])
	return ops


static func _m_butterfly() -> Array:
	var upper := [[0.47, 0.42], [0.30, 0.16], [0.12, 0.09], [0.03, 0.22], [0.07, 0.40], [0.24, 0.50], [0.46, 0.50]]
	var lower := [[0.46, 0.55], [0.25, 0.58], [0.14, 0.74], [0.22, 0.89], [0.38, 0.85], [0.47, 0.66]]
	var ops := [[1, smooth(upper)], [1, smooth(mirrored(upper))], [1, smooth(lower)], [1, smooth(mirrored(lower))],
		[0, circle(Vector2(0.21, 0.28), 0.06), 15], [0, circle(Vector2(0.79, 0.28), 0.06), 15],
		[0, rect(0.45, 0.20, 0.55, 0.86)],
		[1, capsule(Vector2(0.5, 0.30), Vector2(0.5, 0.82), 0.04)]]
	ops.append_array(stroke([Vector2(0.48, 0.30), Vector2(0.42, 0.14), Vector2(0.36, 0.08)], 0.025))
	ops.append_array(stroke([Vector2(0.52, 0.30), Vector2(0.58, 0.14), Vector2(0.64, 0.08)], 0.025))
	return ops


static func _m_clover() -> Array:
	var ops := []
	var centre := Vector2(0.5, 0.45)
	for i in 3:
		var t := -PI / 2.0 + i * TAU / 3.0
		var out := Vector2(cos(t), sin(t))
		var across := out.orthogonal()
		var mid := centre + out * 0.24
		ops.append([1, circle(mid + across * 0.10 + out * 0.04, 0.13)])
		ops.append([1, circle(mid - across * 0.10 + out * 0.04, 0.13)])
		ops.append([1, poly([[centre.x, centre.y], [mid.x + across.x * 0.2, mid.y + across.y * 0.2],
			[mid.x - across.x * 0.2, mid.y - across.y * 0.2]])])
	for i in 3:
		var t := -PI / 2.0 + PI / 3.0 + i * TAU / 3.0
		ops.append_array(groove([centre, centre + Vector2(cos(t), sin(t)) * 0.45], 0.035))
	ops.append_array(stroke([Vector2(0.5, 0.48), Vector2(0.58, 0.76), Vector2(0.70, 0.96)], 0.06))
	return ops


static func _m_sprout() -> Array:
	var ops := stroke([Vector2(0.5, 0.92), Vector2(0.5, 0.54), Vector2(0.47, 0.40)], 0.07)
	ops.append([1, almond(Vector2(0.48, 0.48), Vector2(0.08, 0.22), 0.20)])
	ops.append([1, almond(Vector2(0.50, 0.42), Vector2(0.92, 0.12), 0.22)])
	ops.append([1, ellipse(Vector2(0.5, 0.94), 0.28, 0.06)])
	ops.append_array(groove([Vector2(0.44, 0.45), Vector2(0.16, 0.27)], 0.02, 30))
	ops.append_array(groove([Vector2(0.54, 0.39), Vector2(0.84, 0.17)], 0.02, 30))
	return ops


static func _m_wheat() -> Array:
	var ops := stroke([Vector2(0.5, 0.97), Vector2(0.5, 0.22)], 0.06)
	ops.append([1, almond(Vector2(0.5, 0.24), Vector2(0.5, 0.02), 0.14)])
	for i in 3:
		var y := 0.30 + i * 0.15
		ops.append([1, almond(Vector2(0.48, y + 0.08), Vector2(0.22, y - 0.08), 0.15)])
		ops.append([1, almond(Vector2(0.52, y + 0.08), Vector2(0.78, y - 0.08), 0.15)])
	ops.append([1, almond(Vector2(0.5, 0.86), Vector2(0.14, 0.70), 0.10)])
	ops.append([1, almond(Vector2(0.5, 0.80), Vector2(0.84, 0.70), 0.09)])
	return ops


static func _m_apple() -> Array:
	return [
		[1, smooth([[0.5, 0.30, 1], [0.62, 0.24], [0.80, 0.27], [0.91, 0.46], [0.86, 0.70], [0.72, 0.88],
			[0.58, 0.90], [0.5, 0.86, 1], [0.42, 0.90], [0.28, 0.88], [0.14, 0.70], [0.09, 0.46], [0.20, 0.27],
			[0.38, 0.24]])],
		[1, almond(Vector2(0.54, 0.20), Vector2(0.84, 0.10), 0.14)],
		[0, capsule(Vector2(0.24, 0.44), Vector2(0.28, 0.36), 0.03), 30],
	] + stroke([Vector2(0.5, 0.30), Vector2(0.53, 0.08)], 0.045)


static func _m_snail() -> Array:
	var ops := [[1, capsule(Vector2(0.10, 0.84), Vector2(0.88, 0.84), 0.075)]]
	ops.append_array(stroke([Vector2(0.15, 0.84), Vector2(0.13, 0.58)], 0.12))
	ops.append_array(stroke([Vector2(0.12, 0.60), Vector2(0.05, 0.42)], 0.035))
	ops.append_array(stroke([Vector2(0.16, 0.60), Vector2(0.23, 0.42)], 0.035))
	ops.append([1, circle(Vector2(0.05, 0.41), 0.035)])
	ops.append([1, circle(Vector2(0.23, 0.41), 0.035)])
	ops.append([0, circle(Vector2(0.58, 0.48), 0.35)])
	ops.append([1, circle(Vector2(0.58, 0.48), 0.32)])
	var spiral: Array[Vector2] = []
	for i in 25:
		var t := float(i) / 24.0
		var angle := -PI / 2.0 + t * TAU * 1.6
		spiral.append(Vector2(0.58, 0.48) + Vector2(cos(angle), sin(angle)) * lerpf(0.27, 0.04, t))
	ops.append_array(groove(spiral, 0.045))
	return ops


static func _m_hedgehog() -> Array:
	var coat := PackedVector2Array()
	for i in 21:
		var t := lerpf(PI * 0.95, PI * 2.05, float(i) / 20.0)
		var r := 1.0 if i % 2 == 0 else 0.78
		coat.append(Vector2(0.58, 0.62) + Vector2(cos(t) * 0.40, sin(t) * 0.46) * r)
	coat.append(Vector2(0.58, 0.88))
	# Facing right: the boar faces left, and side by side they were twins.
	return mirror_ops([
		[1, coat],
		[1, ellipse(Vector2(0.56, 0.70), 0.36, 0.20)],
		[1, smooth([[0.36, 0.54], [0.03, 0.70, 1], [0.24, 0.80], [0.40, 0.76]])],
		[1, circle(Vector2(0.04, 0.70), 0.045)],
		[0, circle(Vector2(0.22, 0.64), 0.03), 15],
		[1, capsule(Vector2(0.34, 0.86), Vector2(0.34, 0.94), 0.04)],
		[1, capsule(Vector2(0.74, 0.86), Vector2(0.74, 0.94), 0.04)],
	])


static func _m_mirror() -> Array:
	return [
		[1, ellipse(Vector2(0.5, 0.36), 0.29, 0.33)],
		[0, ellipse(Vector2(0.5, 0.36), 0.20, 0.24)],
		[1, capsule(Vector2(0.38, 0.30), Vector2(0.46, 0.20), 0.035), 15],
	] + stroke([Vector2(0.5, 0.68), Vector2(0.5, 0.94)], 0.10) + [[1, circle(Vector2(0.5, 0.94), 0.06)]]
