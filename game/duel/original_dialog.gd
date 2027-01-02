class_name OriginalDialog
extends Control
## THE 1997 POPUP. One component for every centre dialog, message box and
## button in the duel, so they all wear the same chrome — which is what
## the owner means by "the original has a different style of button,
## border, text".
##
## Nothing here is invented. Every number below was measured with PIL on
## the original files (`tools/import_original.py` imports them; the survey
## is recorded in docs/duel-screen-design.md, twenty-eighth pass):
##
## THE FRAME. Each 1997 dialog ground bakes its own bevel into its edge
## pixels — a 2-4px HIGHLIGHT along top+left and the same width of SHADOW
## along bottom+right — so a NinePatchRect of exactly that width
## reproduces the window frame at any size. `PANELS` carries the measured
## width per ground plus whether its middle may TILE (a stone speckle) or
## must STRETCH (a picture).
##
## THE BUTTON. `Winbk_Startduelbutton{Normal,Depressed,Disabled}.pic`
## (131x36) is the only generic button art in DuelArt and it defines the
## era's button language: a DOUBLE rule — 2px highlight (207,209,209) on
## top+left, 2px slate shadow (82,111,140) on bottom+right, 3px of
## speckled face, then that pair AGAIN 5-6px in, then the face. Normal is
## raised twice; Depressed inverts both rules; Disabled inverts only the
## inner one. A 9-patch margin of 8 keeps both rules intact at any size.
##
## THE TEXT. Two voices, both taken from the art: PALE (207,209,209) with
## a hard one-pixel dark (28,24,26) shadow on the dark grounds — the
## Situation Bar's "Fast Effects?...Discard Phase" — and DARK INK
## (28,24,26) on the light button face, which is exactly how the original
## letters its own DONE button (Statbutt cells 11-13: dark letters on a
## light face).
##
## Wording comes from the 1997 string table, `shandalar-src/Program/
## UIStrings.txt` — see `docs/glossary-1997.md`. `@DIALOGBUTTONS` is
## "OK / Cancel / Done" and nothing else.

## The 1997 duel palette (`shandalar-src/Duel.plogpal`), by role.
const HIGHLIGHT := Color8(207, 209, 209)   ## top/left rule; pale text
const SHADOW := Color8(82, 111, 140)       ## bottom/right rule (slate)
const INK := Color8(28, 24, 26)            ## outline; letters on a light face
const CHOICE := Color8(205, 176, 143)      ## an unpicked list line
const CHOICE_LIT := Color8(247, 240, 208)  ## the line under the pointer
const PLACEHOLDER := Color(0.72, 0.68, 0.60, 0.7)  ## an empty field saying what it is for

## Measured per ground: 9-patch margin (= the baked bevel's own width,
## plus a pixel of texture so a corner never samples the face) and
## whether the middle TILES.
##
## TILE only where the window is always SMALLER than its ground, so
## exactly one tile is laid and clipped — that keeps the stone's grain at
## its native scale with no seam. A window WIDER than its ground would
## lay a second tile and show the join, which no 1997 window does — unless
## the ground is marked `seamless`: the game makes it a tile with no join
## first ([method ground], THE SEAMLESS GROUNDS), so it tiles at any
## window size. Every stone and pattern ground is; only the two PICTURES
## (a painting, the line-art mourners) stretch, since a picture cut into
## tiles is no longer the picture.
## The keys whose ART is LIGHT, and whose skinless fallback must be light
## too — see [method panel_style]. Everything not named here falls back
## dark, which is right for the dark stone, the knot and the end-duel ring.
const LIGHT_PANELS := {"panel_stone": true, "versus_background": true}

const PANELS := {
	# Winbk_Options 400x350 — sandstone, 3px bevel. The general dialog,
	# and every stone window and button of the shell (UiChrome).
	# A seamless ground's margin is its 3px bevel and a pixel of the tile.
	"panel_stone": {"margin": 4, "tile": true, "seamless": true},
	# Winbk_Questmana 289x274 — dark grey stone, 3px bevel. Questions.
	"panel_dark_stone": {"margin": 4, "tile": true, "seamless": true},
	# Winbk_Changetext 481x323 — blue celtic knot, 3px bevel. Lists. A
	# pattern drawn to repeat every 94x52 (measured: shifted by that, it
	# differs by under 1 level in 255), so its tile is whole repeats and
	# its light is left as drawn.
	"panel_knot": {"margin": 4, "tile": true, "seamless": true,
		"period": Vector2i(94, 52), "flatten": false},
	# Winbk_Endduel 272x422 — blue/gold rings, 3px INSET bevel. The last
	# word of a duel is carved in, not raised. Stretched, the 430x200
	# windows of the match and the gauntlet drew its rings as ovals.
	"panel_end_duel": {"margin": 4, "tile": true, "seamless": true},
	# Winbk_Bigcard 552x402 — a painting (a skeleton rider); never tile.
	"big_card_panel": {"margin": 5, "tile": false},
	# Winbk_Startduel 659x394 — the classical line-art mourners, the
	# START-OF-DUEL window's own ground (OpeningWindow, duel-todo §6.19).
	# Measured: 3px of dithered highlight (174,180,204)/(184,184,184) along
	# top+left, 3px of dithered shadow (114,138,144)/(147,147,147) along
	# bottom+right. A PICTURE, so its middle stretches — and the window
	# that wears it is sized to its aspect so that stretch stays uniform.
	"versus_background": {"margin": 4, "tile": false},
	# Winbk_Telluser 600x35 — the Situation Bar's stone. The ONE ground
	# with no bevel of its own: `bar_style()` rules it instead. The bar is
	# never as wide as 600, so its single tile keeps the stone 1:1.
	"message_panel": {"margin": 3, "tile": true},
}

## The button art's frame: 2px rule + 3px face + 2px rule = 7, plus one.
const BUTTON_MARGIN := 8

## What the column keeps from every edge of the ground ([method create]);
## a line in the window is [member size].x less twice this wide.
const MARGIN := 16

## What the window keeps from every edge of the SCREEN
## ([method keep_on_screen]).
const SCREEN_MARGIN := 24

signal closed


var _column: VBoxContainer = null
var _body: VBoxContainer = null
var _buttons: HBoxContainer = null
## The vertical scroll the body sits in once the screen has cut the
## window shorter than it was made ([method _scroll_body]); null while
## the window is whole.
var _scroll: ScrollContainer = null


# ------------------------------------------------------------- the frame --

## A NinePatchRect wearing [param key]'s ground, its patch margins set to
## that ground's own measured bevel width. Null when the skin is absent.
static func frame(key: String) -> NinePatchRect:
	var art := ground(key)
	if art == null:
		return null
	var spec: Dictionary = PANELS.get(key, {"margin": 4, "tile": true})
	var patch := NinePatchRect.new()
	patch.texture = art
	patch.patch_margin_left = spec["margin"]
	patch.patch_margin_top = spec["margin"]
	patch.patch_margin_right = spec["margin"]
	patch.patch_margin_bottom = spec["margin"]
	if spec["tile"]:
		# A stone speckle keeps its own grain at any window size; smearing
		# a 289px stone across 600px is what made our dialogs look painted
		# rather than built.
		patch.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE
		patch.axis_stretch_vertical = NinePatchRect.AXIS_STRETCH_MODE_TILE
	var picture := GameSkin.texture(key)
	if art != picture:
		# A WINDOW THAT FITS WEARS THE GROUND ITSELF: no bigger than the
		# 1997 picture, it is one tile of it, clipped — the 1997 look, with
		# no join and the light as drawn (the duel's own 272x300 verdict on
		# the 272x422 rings). Only a bigger window needs the seamless tile.
		patch.resized.connect(func() -> void: _wear_fitting(patch, picture, art))
	patch.set_anchors_preset(Control.PRESET_FULL_RECT)
	return patch


## [param patch] in [param picture] while it is no bigger than the
## picture, else in [param tile] (THE SEAMLESS GROUNDS).
static func _wear_fitting(patch: NinePatchRect, picture: Texture2D,
		tile: Texture2D) -> void:
	var fits := patch.size.x <= picture.get_width() \
		and patch.size.y <= picture.get_height()
	patch.texture = picture if fits else tile


## The same ground as a StyleBox, for Panel/PanelContainer/Button slots
## that take a stylebox rather than a child node.
static func panel_style(key: String, content_margin := 10.0) -> StyleBox:
	var art := ground(key)
	if art != null:
		var spec: Dictionary = PANELS.get(key, {"margin": 4, "tile": true})
		var box := StyleBoxTexture.new()
		box.texture = art
		box.texture_margin_left = spec["margin"]
		box.texture_margin_top = spec["margin"]
		box.texture_margin_right = spec["margin"]
		box.texture_margin_bottom = spec["margin"]
		if spec["tile"]:
			box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
			box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		box.set_content_margin_all(content_margin)
		return box
	# No skin: the same GEOMETRY in flat colour, so layout never shifts.
	# AND THE SAME VALUE. A near-black box for EVERY key was wrong for the
	# light grounds: `panel_stone` is sandstone, its callers letter it in
	# dark ink, and a player with no imported art therefore got dark ink on
	# a dark face (found 2026-09-04 in the Deck Builder's pause menu, which
	# had to work around it locally). The fallback now keeps each key's
	# LIGHTNESS, not just its geometry. The colours are spelled out here
	# rather than taken from [code]UiChrome.flat_panel[/code] because
	# [code]UiChrome[/code] already calls [method focus_ring] — reaching
	# back would make the two classes cyclic.
	var flat := StyleBoxFlat.new()
	if LIGHT_PANELS.has(key):
		flat.bg_color = Color8(196, 179, 146)   # UiChrome.FACE
		flat.border_color = Color8(120, 100, 70)  # UiChrome.FACE_EDGE
	else:
		flat.bg_color = Color(0.16, 0.14, 0.12)
		flat.border_color = Color(0.45, 0.38, 0.26)
	flat.set_border_width_all(2)
	flat.set_content_margin_all(content_margin)
	return flat


# ------------------------------------------------- the seamless grounds --

## THE SEAMLESS GROUNDS (2026-10-18). The 1997 window grounds are small —
## `Winbk_Options` 400x350, `Winbk_Questmana` 289x274, `Winbk_Changetext`
## 481x323, `Winbk_Endduel` 272x422 — and our windows are not: Magic
## Battle and Options stand about 820x600, so a ground stretched to fill
## them was blown up two to four times on a big screen. The owner's
## playtest: *"the background of options and magic battle ... looks like
## a blur too much"*, then *"fix all the rest!"*. Squeezed into a button
## or a field it streaked, and the match's 430x200 window drew the
## end-of-duel rings as ovals. Tiled at its own size instead, a ground
## keeps its grain — but none was drawn to tile: each stone is lit (the
## sandstone some twenty levels darker at its left than at its right, the
## dark stone darker at its top left), so tiles side by side band, and
## their edges do not meet.
##
## So the game makes the tile ([method seamless]), once per picture, from
## whatever picture the worn skin has in the slot:
##  - the bevel is set aside (the outer [constant SEAMLESS_BEVEL] pixels);
##  - the light is flattened: the stone divided by its own light, which is
##    the stone shrunk to a handful of blocks and smoothed back up, so the
##    grain stays and the fall of the light goes. Not for a pattern drawn
##    flat (`flatten: false` in [constant PANELS]);
##  - the edges are made to meet, across and then down: the tile is a
##    band narrower than the stone ([constant SEAMLESS_BAND] pixels, or
##    what makes the tile whole repeats of a ground's `period`), and in
##    its first band each row switches from the stone that follows its
##    last column to its own — at the CUT, the one path down the band
##    where the two are most alike, mixed over a few pixels
##    ([constant SEAMLESS_FEATHER]). The way texture quilting joins two
##    pieces: no stone is laid over another, so a ring or a crack is
##    never doubled and the grain keeps its contrast;
##  - the bevel goes back round it, its edges cut to the new length (a
##    bevel is one line all along), with one pixel of the tile's own wrap
##    between bevel and tile, so a tile's edge drawn smooth reads the
##    stone that follows it and never the bevel.
## A 2x picture gives a 2x tile, drawn at the same size. A [method frame]
## no bigger than its ground wears the 1997 picture itself, clipped; a
## [method panel_style] cannot know its size and always wears the tile.
const SEAMLESS_BEVEL := 3
const SEAMLESS_BAND := 40
const SEAMLESS_FEATHER := 6

## [param key]'s ground as [method frame] and [method panel_style] wear
## it: the worn skin's picture, or for a ground [constant PANELS] marks
## `seamless`, the tile made of that picture. Null without a skin.
static func ground(key: String) -> Texture2D:
	var art := GameSkin.texture(key)
	var spec: Dictionary = PANELS.get(key, {})
	if art == null or not spec.get("seamless", false):
		return art
	# Made once per picture, the tile of [method seamless]: THE DERIVED
	# STONES' three steps, so a warm-up can make it off the thread too.
	return _stone(STONE_GROUND, key)


## The seamless tile made of the ground [param source], a picture at
## [param scale] times its drawn size (THE SEAMLESS GROUNDS). A
## [param period] (drawn pixels, 0 for none) makes the tile whole
## repeats of a pattern along that axis; [param flatten] false leaves the
## light as drawn. Too small a picture to make one comes back as it is.
static func seamless(source: Image, scale := 1, period := Vector2i.ZERO,
		flatten := true) -> Image:
	var img := source.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var bevel := SEAMLESS_BEVEL * scale
	var least := SEAMLESS_BAND * scale
	var inner := img.get_size() - Vector2i(bevel, bevel) * 2
	var band := Vector2i(_band(inner.x, period.x * scale, least),
		_band(inner.y, period.y * scale, least))
	if inner.x <= band.x + least or inner.y <= band.y + least:
		return img
	var tile := img.get_region(Rect2i(Vector2i(bevel, bevel), inner))
	if flatten:
		_flatten_light(tile)
	tile = _meet_edges(tile, band.x, SEAMLESS_FEATHER * scale)
	# Down as across: turned so its top row is the left column.
	tile.rotate_90(COUNTERCLOCKWISE)
	tile = _meet_edges(tile, band.y, SEAMLESS_FEATHER * scale)
	tile.rotate_90(CLOCKWISE)
	var ring := bevel + scale
	var out := Image.create_empty(tile.get_width() + 2 * ring,
		tile.get_height() + 2 * ring, false, Image.FORMAT_RGBA8)
	var whole := Rect2i(Vector2i.ZERO, tile.get_size())
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			out.blit_rect(tile, whole, Vector2i(ring + dx * tile.get_width(),
				ring + dy * tile.get_height()))
	_bevel_round(img, out, bevel)
	return out


## The band a [param length] of stone gives up to make its edges meet:
## [param least] pixels, or for a pattern repeating every [param period]
## the length less as many whole repeats as leave at least that.
static func _band(length: int, period: int, least: int) -> int:
	if period <= 0 or length - least < period:
		return least
	return length - (length - least) / period * period


## Divides [param img] by its own light: each pixel times the stone's
## mean over the light where it stands. The light is the stone shrunk to
## a handful of blocks across (no more than eight, so a pattern's own
## figures — the end-of-duel rings stand ~31 pixels apart — are averaged
## away and only the light is left) and smoothed back up. Done as a shade
## of black laid over the bright parts (down to the darkest light) and
## the whole then brightened back, so the pixels are worked by the
## engine, not one by one here.
static func _flatten_light(img: Image) -> void:
	var light := img.duplicate() as Image
	while light.get_width() > 8 and light.get_height() > 2:
		light.shrink_x2()
	var lums := PackedFloat32Array()
	var mean := 0.0
	var least := INF
	for y in light.get_height():
		for x in light.get_width():
			var c := light.get_pixel(x, y)
			var lum := (c.r + c.g + c.b) / 3.0
			lums.append(lum)
			mean += lum
			least = minf(least, lum)
	mean /= lums.size()
	if least <= 0.0:
		return
	var shade := Image.create_empty(light.get_width(), light.get_height(),
		false, Image.FORMAT_RGBA8)
	for y in light.get_height():
		for x in light.get_width():
			shade.set_pixel(x, y, Color(0, 0, 0,
				1.0 - least / lums[y * light.get_width() + x]))
	shade.resize(img.get_width(), img.get_height(), Image.INTERPOLATE_BILINEAR)
	img.blend_rect(shade, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ZERO)
	img.adjust_bcs(mean / least, 1.0, 1.0)


## [param img] made [param band] columns narrower, its right edge running
## on into its left. In the first band each row takes, left of the cut,
## the column that followed the new last one ([code]x + width[/code]) and,
## right of it, its own — mixed across [param feather] pixels each side.
## The cut is the cheapest path down the band, a column at most aside per
## row, where the two differ least (squared, summed over the channels),
## kept a feather clear of the band's ends.
static func _meet_edges(img: Image, band: int, feather: int) -> Image:
	var full := img.get_width()
	var w := full - band
	var h := img.get_height()
	var out := img.get_region(Rect2i(0, 0, w, h))
	if band <= 0:
		return out
	var src := img.get_data()
	var dst := out.get_data()
	var lo := mini(feather, (band - 1) / 2)
	var hi := band - lo
	# How unlike the two stones are at each pixel the cut may cross...
	var cost := PackedFloat32Array()
	cost.resize(band * h)
	for y in h:
		for x in range(lo, hi):
			var own := (y * full + x) * 4
			var unlike := 0.0
			for c in 3:
				var d := float(src[own + c]) - float(src[own + w * 4 + c])
				unlike += d * d
			cost[y * band + x] = unlike
	# ...summed down the cheapest way to each from the top row...
	for y in range(1, h):
		for x in range(lo, hi):
			var above := (y - 1) * band + x
			var cheapest := cost[above]
			if x > lo:
				cheapest = minf(cheapest, cost[above - 1])
			if x < hi - 1:
				cheapest = minf(cheapest, cost[above + 1])
			cost[y * band + x] += cheapest
	# ...and the cut followed back up from the cheapest foot.
	var cut := PackedInt32Array()
	cut.resize(h)
	var at := lo
	for x in range(lo, hi):
		if cost[(h - 1) * band + x] < cost[(h - 1) * band + at]:
			at = x
	cut[h - 1] = at
	for y in range(h - 2, -1, -1):
		var below := at
		for x in range(maxi(lo, below - 1), mini(hi, below + 2)):
			if cost[y * band + x] < cost[y * band + at]:
				at = x
		cut[y] = at
	for y in h:
		for x in band:
			var t := clampf((x - cut[y] + 0.5) / (2.0 * feather) + 0.5, 0.0, 1.0)
			var own := (y * full + x) * 4
			for c in 3:
				dst[(y * w + x) * 4 + c] = roundi(lerpf(src[own + w * 4 + c],
					src[own + c], t))
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, dst)


## Puts [param src]'s bevel round [param out]: the four corners as they
## are, the four edges cut to [param out]'s length.
static func _bevel_round(src: Image, out: Image, bevel: int) -> void:
	var s := src.get_size()
	var o := out.get_size()
	for corner in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		out.blit_rect(src, Rect2i((s - Vector2i(bevel, bevel)) * corner,
			Vector2i(bevel, bevel)), (o - Vector2i(bevel, bevel)) * corner)
	var across := Vector2i(o.x - 2 * bevel, bevel)
	var down := Vector2i(bevel, o.y - 2 * bevel)
	for edge in [[Rect2i(bevel, 0, s.x - 2 * bevel, bevel), Vector2i(bevel, 0), across],
			[Rect2i(bevel, s.y - bevel, s.x - 2 * bevel, bevel),
				Vector2i(bevel, o.y - bevel), across],
			[Rect2i(0, bevel, bevel, s.y - 2 * bevel), Vector2i(0, bevel), down],
			[Rect2i(s.x - bevel, bevel, bevel, s.y - 2 * bevel),
				Vector2i(o.x - bevel, bevel), down]]:
		var strip := src.get_region(edge[0])
		strip.resize(edge[2].x, edge[2].y, Image.INTERPOLATE_NEAREST)
		out.blit_rect(strip, Rect2i(Vector2i.ZERO, strip.get_size()), edge[1])


# --- the smoothness pass (0.50.66, M1): the derived stones kept ---
## THE DERIVED STONES ARE MADE ONCE (the smoothness pass, 0.50.66; the
## owner, 2026-10-29: *"I really want our adventure to play silky butter
## smooth"*). A ruled ground ([method ruled_texture]), the bar's button
## ([method bar_button_texture]), a Classic frame ([method
## ridged_texture]) and a seamless ground ([method ground], which was
## always made once) are each the skin's picture walked pixel by pixel —
## and every duel built them again, sixteen times over for the four
## buttons under the large card alone, the Combat window's 888x316 field of
## skulls on top: 240 ms of every duel's opening on the desk, 700 with the
## 2x skin, whose pictures hold four times the pixels. Each is now made
## once per picture and handed out again — the same texture, so the same
## pixels — while the skin wears that picture: a skin that arrives
## ([method GameSkin.clear_caches]) gives a new picture, and the stone is
## made afresh from it. Nothing draws into these textures after they are
## made. Memory: the stones a session has shown, each its picture's size —
## about 1.6 MB of textures with the 1997 skin, 6.5 MB with the 2x skin,
## which every duel held anyway while it was up.
##
## A STONE IS MADE IN THREE STEPS, so a warmer ([DuelWarmup]) can make it
## off the thread that draws, before a duel asks: [method stone_job] (main
## thread) — the picture's pixels and what to make of them, `{}` when it is
## kept already or the skin has no such picture; [method make_stone] (ANY
## thread: it reads the job and constants only); [method keep_stone] (main
## thread). The three functions above take the same three steps at once,
## so a stone is the same pixels whichever way it was made.
##
## cache key -> [the picture's instance id, the texture made of it].
static var _derived: Dictionary = {}

## The kinds of stone: [method ruled_texture]'s, [method
## bar_button_texture]'s, [method ridged_texture]'s.
const STONE_RULED := "ruled"
const STONE_BUTTON := "button"
const STONE_RIDGED := "ridged"
## [method ground]'s seamless tile.
const STONE_GROUND := "ground"


## What [method make_stone] needs to make a stone of [param kind] from the
## skin's picture [param key] — [param raised] for a ruled ground or a
## button (a button is raised when not pressed), [param gain] a button's,
## [param frame] a Classic frame's — or `{}` when that stone is kept
## already for the picture worn, or the skin has no such picture. Main
## thread: it reads the picture's pixels back.
##
## [param pixels]: the picture's pixels when the caller has read them back
## already (several stones of one picture), else they are read here.
static func stone_job(kind: String, key: String, raised := true, gain := 1.55,
		frame := "", pixels: Image = null) -> Dictionary:
	var art := GameSkin.texture(key)
	if art == null:
		return {}
	var cache_key := _stone_key(kind, key, raised, gain, frame)
	if _derived_of(cache_key, art) != null:
		return {}
	return {"kind": kind, "cache_key": cache_key, "art": art.get_instance_id(), "key": key,
		"src": pixels if pixels != null else art.get_image(), "scale": GameSkin.scale_of(art),
		"raised": raised, "gain": gain, "frame": frame}


static func _stone_key(kind: String, key: String, raised: bool, gain: float,
		frame: String) -> String:
	match kind:
		STONE_BUTTON:
			return "bar_button|%d|%s" % [int(not raised), var_to_str(gain)]
		STONE_RIDGED:
			return "ridged|%s|%s" % [key, frame]
		STONE_GROUND:
			return "ground|%s" % key
	return "ruled|%s|%d" % [key, int(raised)]


## [param job]'s stone made into it (`img`). Any thread: it reads only the
## job and constants, and writes only `img`.
static func make_stone(job: Dictionary) -> void:
	if job.is_empty() or not (job.get("src") is Image):
		return
	if String(job["kind"]) == STONE_GROUND:
		var spec: Dictionary = PANELS.get(String(job["key"]), {})
		job["img"] = seamless(job["src"], int(job["scale"]), spec.get("period", Vector2i.ZERO),
			spec.get("flatten", true))
		return
	var img := (job["src"] as Image).duplicate() as Image
	img.convert(Image.FORMAT_RGBA8)
	var scale := int(job["scale"])
	match String(job["kind"]):
		STONE_BUTTON:
			var gain := float(job["gain"])
			for y in img.get_height():
				for x in img.get_width():
					var c: Color = img.get_pixel(x, y)
					img.set_pixel(x, y, Color(minf(c.r * gain, 1.0),
						minf(c.g * gain, 1.0), minf(c.b * gain, 1.0), c.a))
			_rule(img, bool(job["raised"]), scale)
		STONE_RIDGED:
			var frame := String(job["frame"])
			var pale := HIGHLIGHT
			var dark := INK
			if frame != DuelOptions.BAR_FRAME_CLASSIC:
				var mean := _mean_colour(img)
				pale = Color(minf(mean.r * RIDGE_LIGHT, 1.0), minf(mean.g * RIDGE_LIGHT, 1.0),
					minf(mean.b * RIDGE_LIGHT, 1.0))
				dark = Color(mean.r * RIDGE_DARK, mean.g * RIDGE_DARK, mean.b * RIDGE_DARK)
			_ridge(img, pale, dark, ridge_width(frame), scale)
		_:
			_rule(img, bool(job["raised"]), scale)
	job["img"] = img


## [param job]'s stone as a texture, kept — the one kept already when there
## is one; null for a job never made, or one whose picture the skin no
## longer wears (nothing is kept then). Main thread.
static func keep_stone(job: Dictionary) -> ImageTexture:
	if job.is_empty():
		return null
	var art := GameSkin.texture(String(job["key"]))
	if art == null or art.get_instance_id() != int(job["art"]):
		return null
	var cache_key := String(job["cache_key"])
	var kept := _derived_of(cache_key, art)
	if kept != null:
		return kept
	if not (job.get("img") is Image):
		return null
	var img: Image = job["img"]
	return _keep_derived(cache_key, art, GameSkin.texture_of(img, img.get_size() / int(job["scale"])))


## [param kind]'s stone of picture [param key], made now when it is not
## kept — the three steps at once.
static func _stone(kind: String, key: String, raised := true, gain := 1.55,
		frame := "") -> ImageTexture:
	var art := GameSkin.texture(key)
	if art == null:
		return null
	var kept := _derived_of(_stone_key(kind, key, raised, gain, frame), art)
	if kept != null:
		return kept
	var job := stone_job(kind, key, raised, gain, frame)
	make_stone(job)
	return keep_stone(job)


## The texture kept under [param cache_key] when it was made of [param
## art], else null.
static func _derived_of(cache_key: String, art: Texture2D) -> ImageTexture:
	var made: Array = _derived.get(cache_key, [])
	if made.size() == 2 and int(made[0]) == art.get_instance_id():
		return made[1]
	return null


## [param tex], kept under [param cache_key] as made of [param art].
static func _keep_derived(cache_key: String, art: Texture2D, tex: ImageTexture) -> ImageTexture:
	_derived[cache_key] = [art.get_instance_id(), tex]
	return tex
# --- end the smoothness pass (M1): the derived stones ---


# ------------------------------------------------- the Situation Bar rule --

## The Situation Bar's ground. `Winbk_Telluser.pic` is 600x35 of mottled
## red-brown stone with NO frame of its own (measured: every edge row and
## column is plain texture), yet the original's bar clearly carries "a
## thin lighter inset border line running around the inside" — so the bar
## is stone RULED by the same routine that draws the buttons. This paints
## that rule onto a copy of the tile: the era's dark outline at the very
## edge and the highlight one pixel in, raised (light top/left) or sunken.


static func bar_texture(raised := true) -> ImageTexture:
	return ruled_texture("message_panel", raised)


## The same treatment for any BEVEL-LESS 1997 ground. Two files in DuelArt
## carry no frame of their own and are meant to be framed in code:
## `Winbk_Telluser` (the Situation Bar) and `Winbk_Attack` (the Combat
## window's field of skulls). Both are ruled by the routine below, so the
## bar and the window read as the same piece of furniture.
static func ruled_texture(key: String, raised := true) -> ImageTexture:
	return _stone(STONE_RULED, key, raised)


## A ruled ground as a StyleBox. Patch margin 4 keeps the outline and the
## inset rule crisp while the texture between them tiles at 1:1 — which is
## what these grounds want, since both are larger than the surfaces we lay
## them on and a single tile is therefore laid and clipped.
static func ruled_style(key: String, content_margin := 6.0,
		raised := true) -> StyleBox:
	var tex := ruled_texture(key, raised)
	if tex == null:
		var flat := StyleBoxFlat.new()
		flat.bg_color = Color(0.20, 0.18, 0.15)
		flat.border_color = HIGHLIGHT
		flat.set_border_width_all(1)
		flat.set_content_margin_all(content_margin)
		return flat
	var box := StyleBoxTexture.new()
	box.texture = tex
	box.texture_margin_left = 4
	box.texture_margin_top = 4
	box.texture_margin_right = 4
	box.texture_margin_bottom = 4
	box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	box.set_content_margin_all(content_margin)
	return box


## THE SITUATION BAR'S OWN BUTTON — a LIGHTENED patch of the bar's stone,
## ruled by the same routine, lettered pale.
##
## The owner arbitrated this against the reading that shipped first
## (2026-08-31): in his 1997 photo the duel's Done button is a TAN/SALMON
## mottled face with a light blue-grey label, and his photo is the
## authority. It cannot come from a button sprite — `Statbutt.spr`'s DONE
## cells are plainly GREY, and `Winbk_Startduelbutton*.pic` is light
## BLUE-GREY. What it matches is the bar it sits on: the same mottle,
## lighter. So the original does not blit a button onto the Situation Bar
## at all — it rules a lightened patch of the bar's own Telluser stone,
## which is why the button shares the bar's texture and its warm cast.
##
## [param gain] multiplies the stone's own channels rather than blending
## it toward white: a palette ramp brightens a colour along its own hue,
## so a gain keeps the stone's warmth where `lightened()` washes it out to
## beige. At 1.55 the bar's mean RGB(125,89,93) becomes ~(194,138,144) —
## the photo's tan/salmon face.
static func bar_button_texture(pressed := false, gain := 1.55) -> ImageTexture:
	# The gain walk and the rule: [method make_stone] (THE DERIVED STONES).
	return _stone(STONE_BUTTON, "message_panel", not pressed, gain)


## Paint the era's frame onto [param img]: the dark outline at the very
## edge and the highlight/shadow pair one pixel in, raised or sunken.
## Shared by the bar and the bar's button so they are ruled identically.
## How wide the era's rule is, measured on `Winbk_Startduelbutton`
## (`assets/original/button_normal.png`, 131x36): rows 0 AND 1 are pure
## HIGHLIGHT right across the top and columns 0 and 1 right down the left,
## with the last two rows and columns pure SHADOW. TWO pixels, hard
## against the edge, and NO black outline anywhere.
const RULE_WIDTH := 2


## [param scale]: image pixels per drawn pixel — a 2x picture's rule is
## twice as many of its own pixels, and it is drawn at the 1997 size
## (GameSkin, THE 2x PICTURES).
## The rule is painted onto [param img], which is returned; any thread
## (THE DERIVED STONES).
static func _rule(img: Image, raised: bool, scale := 1) -> Image:
	# THE RULE IS THE ART'S OWN, remeasured 2026-09-03 after the owner's
	# playtest note on the Situation Bar — *"in the central message I am
	# missing the lighter border"*. It was: a 1px INK outline at the very
	# edge with ONE pale pixel two in from it, which reads as a hairline on
	# a dark board and is not what any 1997 ground does. The button art
	# above says 2px of HIGHLIGHT hard against the top and left edge, 2px
	# of SHADOW against the bottom and right, and no outline at all.
	#
	# The corners are MITRED, which the art also settles: at the top-right
	# the pale band steps down one pixel per column into the slate one
	# (x=w-1 is slate at y=0 while x=w-2 is still pale; at y=1 both are
	# slate), and the bottom-left mirrors it. Whichever edge is NEARER
	# wins, with the shadow taking a tie — which reproduces that step
	# exactly.
	var w: int = img.get_width()
	var h: int = img.get_height()
	var top := HIGHLIGHT if raised else SHADOW
	var bottom := SHADOW if raised else HIGHLIGHT
	for y in h:
		for x in w:
			var near_tl: int = mini(y, x)
			var near_br: int = mini(h - 1 - y, w - 1 - x)
			if near_br < RULE_WIDTH * scale and near_br <= near_tl:
				img.set_pixel(x, y, bottom)
			elif near_tl < RULE_WIDTH * scale:
				img.set_pixel(x, y, top)
	return img


## The Done button as it sits on the Situation Bar (see
## bar_button_texture). Pale letters, not the dark ink a dialog button on
## a light grey face wants.
static func bar_button(label: String, min_size := Vector2(64, 24)) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.custom_minimum_size = min_size
	btn.focus_mode = Control.FOCUS_ALL
	return dress_bar_button(btn)


## Put the bar's own stone on a button that already exists — the same
## chrome [method bar_button] applies, for callers that need a SUBCLASS of
## Button rather than a fresh one (ArrangeButton). Returns [param btn] so
## it composes; falls back to the flat button when the skin is absent,
## which is the same condition that leaves the whole table unskinned.
static func dress_bar_button(btn: Button) -> Button:
	var raised := bar_button_texture(false)
	if raised == null:
		return _flat_button(btn)
	btn.add_theme_stylebox_override("normal", _stone_box(raised))
	var depressed := _stone_box(bar_button_texture(true))
	btn.add_theme_stylebox_override("pressed", depressed)
	# HOVER_PRESSED IS NOT OPTIONAL. Godot draws `hover_pressed` while a
	# button is held down WITH THE CURSOR ON IT, and falls back to the
	# DEFAULT theme's box when nobody overrides it — so the depressed art
	# only appeared once the pointer left the button, which is what the
	# 2026-09-03 playtest reported: "nothing happens under the cursor -
	# button reads pressed only when the cursor is moved away".
	btn.add_theme_stylebox_override("hover_pressed", depressed)
	btn.add_theme_stylebox_override("disabled",
		_stone_box(bar_button_texture(false, 1.18)))
	var hover := _stone_box(bar_button_texture(false, 1.78))
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", focus_ring())
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		btn.add_theme_color_override(state, HIGHLIGHT)
	btn.add_theme_color_override("font_disabled_color", Color8(140, 128, 126))
	btn.add_theme_font_size_override("font_size", 14)
	return btn


## THE FOCUS BOX IS A RING, NOT A FACE.
##
## Godot paints `focus` ON TOP of the draw-mode box — probed on the pinned
## 4.7.2 with a toggle carrying five differently-coloured boxes: a focused
## button reads the focus colour whatever its state or latch. So binding
## `focus` to an opaque face hides `pressed` and `hover_pressed` outright,
## which silently undoes the 2026-09-03 fix that named those states in the
## first place — for every button that has focus. And
## [method UiChrome.explain_popup] focuses its OK button as it opens, so
## the button the player is about to press was exactly the one that could
## not show the press.
##
## Found by the Deck Builder pass, which measured it rather than reasoning
## about it, and fixed here because all three call sites share this file's
## chrome.
static var _focus_ring: StyleBoxFlat = null

static func focus_ring() -> StyleBoxFlat:
	if _focus_ring == null:
		_focus_ring = StyleBoxFlat.new()
		_focus_ring.draw_center = false
		_focus_ring.border_color = HIGHLIGHT
		_focus_ring.set_border_width_all(1)
	return _focus_ring


static func _stone_box(tex: ImageTexture) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = tex
	box.texture_margin_left = 4
	box.texture_margin_top = 4
	box.texture_margin_right = 4
	box.texture_margin_bottom = 4
	box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	box.set_content_margin_all(5)
	return box


## The ruled Situation Bar as a StyleBox. Patch margin 4 keeps the outline
## and the inset rule crisp while the stone between them tiles.
##
## IN THE FRAME THE PLAYER CHOSE ([method DuelOptions.bar_frame], the
## Options screen, 2026-10-19): ShandalarGodot is the rule above, the three
## Classic frames are [method ridged_texture]'s ridge. A ridge is wider
## than the rule, so its sides keep at least a pixel of stone between the
## frame and what the bar holds; the top and bottom keep the margin asked
## for, because the title bars that pass 2 have a fixed height.
static func bar_style(content_margin := 6.0) -> StyleBox:
	var frame := DuelOptions.bar_frame()
	var tex := ridged_texture("message_panel", frame) \
		if frame != DuelOptions.BAR_FRAME_SHANDALARGODOT else null
	if tex == null:
		return ruled_style("message_panel", content_margin)
	var band := 2 * ridge_width(frame)
	var box := StyleBoxTexture.new()
	box.texture = tex
	box.texture_margin_left = band + 2
	box.texture_margin_top = band + 2
	box.texture_margin_right = band + 2
	box.texture_margin_bottom = band + 2
	box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	box.set_content_margin_all(content_margin)
	box.content_margin_left = maxf(content_margin, band + 1.0)
	box.content_margin_right = maxf(content_margin, band + 1.0)
	return box


# ------------------------------------------------------ the 1997 ridge --

## How much lighter and darker than the stone's own average colour the
## Classic pale and Classic thin lines are — a gain, like
## [method bar_button_texture]'s, so they keep the stone's warm cast. Read
## off the owner's photo: its pale line and its dark one sit either side of
## the stone, the pale one about as far up as the Done button's face.
const RIDGE_LIGHT := 1.6
const RIDGE_DARK := 0.45


## Each line of a Classic frame, in 1997 pixels: the rule's two, and one
## for Classic thin.
static func ridge_width(frame: String) -> int:
	return 1 if frame == DuelOptions.BAR_FRAME_CLASSIC_THIN else RULE_WIDTH


## [param key]'s ground with the 1997 bar's ridge painted round it, in
## [param frame]'s colours, or null when the skin has no such ground.
static func ridged_texture(key: String, frame: String) -> ImageTexture:
	# The colours from the stone's mean, and the ridge: [method make_stone].
	return _stone(STONE_RIDGED, key, true, 1.55, frame)


## THE RIDGE, measured on the owner's photo of the 1997 bar (2026-10-19):
## two lines all the way round, an outer one [param pale] along the top and
## left and [param dark] along the bottom and right, and an inner one the
## other way round — so a pale line runs on all four sides, with a dark one
## inside it at the top and left and outside it at the bottom and right.
## The corners are mitred as [method _rule]'s are: the nearer edge wins,
## the bottom and right taking a tie.
## Painted onto [param img], which is returned; any thread (THE DERIVED
## STONES).
static func _ridge(img: Image, pale: Color, dark: Color, line: int,
		scale := 1) -> Image:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var band: int = line * scale
	for y in h:
		for x in w:
			var near_tl: int = mini(y, x)
			var near_br: int = mini(h - 1 - y, w - 1 - x)
			var near: int = mini(near_tl, near_br)
			if near >= 2 * band:
				continue
			var outer := near < band
			if near_br <= near_tl:
				img.set_pixel(x, y, dark if outer else pale)
			else:
				img.set_pixel(x, y, pale if outer else dark)
	return img


## The average colour of [param img], from every other pixel each way.
static func _mean_colour(img: Image) -> Color:
	var sum := Vector3.ZERO
	var n := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			sum += Vector3(c.r, c.g, c.b)
			n += 1
	if n == 0:
		return Color.BLACK
	sum /= float(n)
	return Color(sum.x, sum.y, sum.z)


# ------------------------------------------------------------ the button --

## THE button: the 1997 three-state art, 9-patched so the double rule
## survives at any size, lettered in dark ink the way the original letters
## its own DONE. Godot wants five states and the original ships three —
## hover reuses `normal` brightened (the era had no hover at all; a mouse
## cue is a modern affordance we owe the player), focus follows hover.
##
## THE LETTERING IS A UI SANS, ON PURPOSE (2026-09-10), and it is the one
## thing on a dialog that does NOT take `font_body`. Every label, line and
## text field below reaches for the body face (our Spectral for every
## player since 2026-10-15, [method GameSkin.font]); a BUTTON does not,
## and 1997 drew the same line where it had to draw one: the duel screen's
## font table (`Duelart/Duel.dat`) names a face for the card text, the
## card titles, the P/T, the damage, the life, the message strip, the chat
## and the cue cards — and NO face for a duel button, because the era's
## duel buttons were art with the lettering baked in. Where the original
## did letter a button it chose a sans against a serif for the prose
## beside it: `fontShellButtons = "Verdana"` against `fontShellText =
## "CentSchbook BT"`. Serif for reading, sans for chrome.
##
## The practical half is the same conclusion. These buttons are 20 to 28
## pixels tall and their words are 13 or 14, sitting on TEXTURED STONE; a
## serif at that size spends its detail on serifs the art then swallows,
## and the owner's 2026-09-07 playtest already called an earlier pale
## treatment *"unreadable buttons"*. So the face is left to the theme's UI
## sans deliberately rather than by omission — checked by looking on
## 2026-09-10, beside MPlantin labels, and kept. If a project-wide theme
## font is ever set, this is the place that has to opt out of it.
static func button(label: String, min_size := Vector2(96, 26)) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.custom_minimum_size = min_size
	btn.focus_mode = Control.FOCUS_ALL
	var normal := _button_style("button_normal")
	if normal == null:
		return _flat_button(btn)
	btn.add_theme_stylebox_override("normal", normal)
	var depressed := _button_style("button_pressed")
	btn.add_theme_stylebox_override("pressed", depressed)
	# See dress_bar_button: without this the press is invisible while the
	# cursor is still on the button.
	btn.add_theme_stylebox_override("hover_pressed", depressed)
	btn.add_theme_stylebox_override("disabled",
		_button_style("button_disabled"))
	var hover := _button_style("button_normal")
	hover.modulate_color = Color(1.14, 1.14, 1.12)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", focus_ring())
	btn.add_theme_color_override("font_color", INK)
	btn.add_theme_color_override("font_hover_color", INK)
	btn.add_theme_color_override("font_pressed_color", INK)
	# The theme's pale focus text on stone read as disabled (the online
	# introduction's focused Continue looked greyed out).
	btn.add_theme_color_override("font_focus_color", INK)
	btn.add_theme_color_override("font_disabled_color", Color8(110, 110, 112))
	btn.add_theme_font_size_override("font_size", 14)
	return ManaLines.wear(btn) as Button   # "Pay {2}" (issue #48)


## A WINDOW'S GADGET: the same three-state art as [method button], cut
## down to a title bar's height — 20px tall, lettered a size smaller and
## with its content margins pinched (the art's 8px 9-patch margin would
## otherwise ask for 30px of height and overflow a 28px bar). No focus:
## a gadget on a window that floats over the table must never take the
## table's keys.
##
## WHY NOT [method bar_button]. The duel log's Copy, Save and × wore the
## Situation Bar's lightened patch — pale letters on pale tan — and the
## owner's playtest of 2026-09-07 read them as *"unreadable buttons"*: a
## 13px word has no room for a bevel to carry it. The 1997 button art is
## dark ink on a light face, which is the contrast a small word needs;
## the Done button already made the same move (2026-09-03).
static func gadget(label: String, width := 48.0) -> Button:
	var btn := button(label, Vector2(width, 20.0))
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 13)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var box: StyleBox = btn.get_theme_stylebox(state).duplicate()
		box.content_margin_top = 1.0
		box.content_margin_bottom = 1.0
		box.content_margin_left = 6.0
		box.content_margin_right = 6.0
		btn.add_theme_stylebox_override(state, box)
	return btn


static func _button_style(key: String) -> StyleBoxTexture:
	var art := GameSkin.texture(key)
	if art == null:
		return null
	var box := StyleBoxTexture.new()
	box.texture = art
	box.texture_margin_left = BUTTON_MARGIN
	box.texture_margin_top = BUTTON_MARGIN
	box.texture_margin_right = BUTTON_MARGIN
	box.texture_margin_bottom = BUTTON_MARGIN
	# The face is a speckle: tile it so a wide button is not a smear.
	box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	box.set_content_margin_all(6)
	return box


## No skin imported: the same bevel geometry drawn flat, so the button
## reads the same shape and every layout measurement still holds.
static func _flat_button(btn: Button) -> Button:
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.68, 0.68, 0.66)
		if state == "hover":
			box.bg_color = Color(0.78, 0.78, 0.76)
		elif state == "pressed" or state == "hover_pressed":
			box.bg_color = Color(0.54, 0.54, 0.53)
		elif state == "disabled":
			box.bg_color = Color(0.52, 0.52, 0.52)
		box.border_color = INK
		box.set_border_width_all(1)
		box.set_content_margin_all(6)
		btn.add_theme_stylebox_override(state, box)
	btn.add_theme_color_override("font_color", INK)
	btn.add_theme_color_override("font_hover_color", INK)
	btn.add_theme_color_override("font_focus_color", INK)
	btn.add_theme_color_override("font_pressed_color", INK)
	return btn


# -------------------------------------------------------------- the text --

## PALE text with the era's hard one-pixel dark shadow — the Situation
## Bar's voice, and every line that sits on a dark ground.
static func label(text: String, size := 14, bold := false) -> Label:
	var lab := Label.new()
	lab.text = text
	lab.add_theme_font_size_override("font_size", size)
	lab.add_theme_color_override("font_color", HIGHLIGHT)
	lab.add_theme_color_override("font_shadow_color", INK)
	lab.add_theme_constant_override("shadow_offset_x", 1)
	lab.add_theme_constant_override("shadow_offset_y", 1)
	if bold:
		# The original's bar type is heavy; Godot's default face has no
		# bold cut, so weight it with a hairline outline in its own colour.
		lab.add_theme_constant_override("outline_size", 1)
		lab.add_theme_color_override("font_outline_color", HIGHLIGHT)
	var body := GameSkin.font("font_body")
	if body != null:
		lab.add_theme_font_override("font", body)
	return ManaLines.wear(lab) as Label


## [method label] that WRAPS at the window's edge instead of walking
## through it. A dialog line is as long as what it names — a gauntlet
## opponent is called after its deck, and a deck in `decks/` is called
## `Menendian — Eternal Weekend 2016 Old School finalist (UR Aggro-Control)`
## — so a line that cannot fold cannot be trusted with a name. Word-smart:
## a word longer than the line folds inside the word.
static func wrapped(text: String, size := 14, bold := false) -> Label:
	var lab := label(text, size, bold)
	lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return lab


## DARK INK, for the LIGHT grounds — the sandstone Winbk_Options and the
## button face. The era uses exactly two voices and both are readable off
## the art: pale-with-a-dark-shadow on dark stone (the Situation Bar), and
## dark letters on a light face (the original's own DONE button, Statbutt
## cells 11-13). The pale outline here does for ink what the dark shadow
## does for pale text — lifts it off a speckle without needing a text box.
static func ink_label(text: String, size := 14) -> Label:
	var lab := Label.new()
	lab.text = text
	lab.add_theme_font_size_override("font_size", size)
	lab.add_theme_color_override("font_color", Color8(46, 32, 12))
	lab.add_theme_color_override("font_outline_color", Color8(226, 219, 190))
	lab.add_theme_constant_override("outline_size", 4)
	var body := GameSkin.font("font_body")
	if body != null:
		lab.add_theme_font_override("font", body)
	return ManaLines.wear(lab) as Label


## A NUMERIC FIELD, for the dialogs that ask for an amount (the original's
## own is @DIALOG_FIREBALL's "Generic mana to put into the spell:").
## A field is the bevel RUN BACKWARDS — shadow on top and left, highlight
## on bottom and right, so the box reads as cut INTO the stone, the same
## inversion the Depressed button art makes.
static func field(min_width := 96.0) -> SpinBox:
	var spin := SpinBox.new()
	spin.custom_minimum_size.x = min_width
	var sunken := StyleBoxFlat.new()
	sunken.bg_color = INK
	sunken.border_color = SHADOW
	sunken.set_border_width_all(1)
	sunken.border_width_right = 0
	sunken.border_width_bottom = 0
	sunken.set_content_margin_all(4)
	var line := spin.get_line_edit()
	line.add_theme_stylebox_override("normal", sunken)
	line.add_theme_stylebox_override("focus", sunken)
	line.add_theme_stylebox_override("read_only", sunken)
	line.add_theme_color_override("font_color", HIGHLIGHT)
	line.add_theme_color_override("caret_color", HIGHLIGHT)
	line.add_theme_font_size_override("font_size", 15)
	var body := GameSkin.font("font_body")
	if body != null:
		line.add_theme_font_override("font", body)
	return spin


## A TEXT FIELD on the dark stone — the box the Filter strip's type-ahead
## wears, the Deck Info title field, and the Load Deck list's finder, so a
## place to type looks the same wherever a dialog offers one. Pale letters
## on `panel_dark_stone`, the placeholder a shade dimmer than the letters
## so an empty field still says what it is for.
##
## [QoL] `clears` puts a small × at the right edge while the field has
## text, and the × empties it. Not 1997 — the original's type-in had no
## such thing, you deleted what you had typed — and so it is off unless a
## caller asks. The callers that ask are the FINDERS: a field whose text
## is a filter, where "turn it off" is the question, and where the only
## other answers (Escape, or Select All on the mini-menu) are not written
## anywhere on the field itself. The Deck Info title is a name, not a
## filter, and keeps the plain box.
static func text_field(placeholder := "",
		min_size := Vector2(360, 28), clears := false) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = placeholder
	edit.custom_minimum_size = min_size
	for state in ["normal", "focus"]:
		edit.add_theme_stylebox_override(state,
			panel_style("panel_dark_stone", 5.0))
	edit.add_theme_color_override("font_color", CHOICE_LIT)
	edit.add_theme_color_override("caret_color", CHOICE_LIT)
	edit.add_theme_color_override("font_placeholder_color",
		PLACEHOLDER)
	var body := GameSkin.font("font_body")
	if body != null:
		edit.add_theme_font_override("font", body)
	if clears:
		edit.clear_button_enabled = true
		# The × in the placeholder's shade, so it reads as furniture of
		# the box and not as a third colour; lit like the letters while
		# it is being pressed.
		edit.add_theme_color_override("clear_button_color", PLACEHOLDER)
		edit.add_theme_color_override("clear_button_color_pressed", CHOICE_LIT)
	return edit


## A CLICKABLE LIST LINE — the original's dialogs answer a question by
## offering lines, not radio buttons (Primal Clay's "Creature type?",
## `prompts.txt:670`). Tan when idle, pale under the pointer.
static func choice_line(text: String) -> Button:
	var line := Button.new()
	line.flat = true
	line.text = text
	line.alignment = HORIZONTAL_ALIGNMENT_LEFT
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_font_size_override("font_size", 14)
	line.add_theme_color_override("font_color", CHOICE)
	line.add_theme_color_override("font_hover_color", CHOICE_LIT)
	line.add_theme_color_override("font_focus_color", CHOICE_LIT)
	line.add_theme_color_override("font_pressed_color", CHOICE_LIT)
	var body := GameSkin.font("font_body")
	if body != null:
		line.add_theme_font_override("font", body)
	return ManaLines.wear(line) as Button   # "Pay {2}: …" draws its symbol (issue #48)


# ------------------------------------------------- the arrows walk a list --

## Where a window keeps the lines the arrows walk ([method walk_lines]).
const WALK_META := &"walk_lines"


## THE ARROWS WALK THE LINES (the owner, 2026-11-20: *"you should be able
## to go through the menu with up and down arrow. This holds true for all
## selection menus in magic battles"*). [param lines] are [param window]'s
## lines in the order they are read, top to bottom, the window's own
## buttons last. Up and Down step along them and wrap round at either
## end; Left, Right and Tab never leave them, so a step can never land on
## a card of the table under the window (Godot otherwise hands the focus
## to the nearest control in that direction, wherever it is). A line
## wears the window's focus ring ([method focus_ring]) while it holds the
## keys, and Enter (or Space, `ui_accept`) presses it.
##
## Nothing is focused here: the first arrow starts the walk
## ([method start_walk]). A question that pops up while the player is
## pressing Space to pass must not take that Space as an answer.
## Disabled buttons are left out; call this once every line is a child
## of [param window] (the paths are relative). An [ItemList] in the
## lines walks its own rows and hands the focus on at its first and last.
static func walk_lines(window: Control, lines: Array) -> void:
	var walk: Array[Control] = []
	for line in lines:
		if line is Control and is_instance_valid(line) \
				and not (line is BaseButton and (line as BaseButton).disabled):
			walk.append(line)
	window.set_meta(WALK_META, walk)
	var n := walk.size()
	for i in n:
		var line := walk[i]
		line.focus_mode = Control.FOCUS_ALL
		var up := line.get_path_to(walk[(i - 1 + n) % n])
		var down := line.get_path_to(walk[(i + 1) % n])
		line.focus_neighbor_top = up
		line.focus_neighbor_bottom = down
		line.focus_previous = up
		line.focus_next = down
		line.focus_neighbor_left = NodePath(".")
		line.focus_neighbor_right = NodePath(".")
		if line is Button and (line as Button).flat:
			line.add_theme_stylebox_override("focus", focus_ring())


## Where [method relink_lines] keeps the neighbours it last gave each line.
const LINKS_META := &"walk_links"


## [method walk_lines] FOR A LIST THAT CHANGES A LITTLE AT A TIME (the
## smoothness campaign of 2026-12-16, sduel-1): the same walk, the same
## links and the same ring, but a line whose neighbours are the ones this
## last gave it is left as it stands. A long list's search line hides and
## shows hundreds of lines a key, and its lines come in over frames
## ([method DuelScreen._grow_choice_lines]); walking all nine hundred again
## each time cost 15 ms. Every link of [param window]'s lines must come from
## here for that to hold.
static func relink_lines(window: Control, lines: Array) -> void:
	var walk: Array[Control] = []
	for line in lines:
		if line is Control and is_instance_valid(line) \
				and not (line is BaseButton and (line as BaseButton).disabled):
			walk.append(line)
	window.set_meta(WALK_META, walk)
	if not window.has_meta(LINKS_META):
		window.set_meta(LINKS_META, {})
	var links: Dictionary = window.get_meta(LINKS_META)
	var n := walk.size()
	for i in n:
		var line := walk[i]
		var above := walk[(i - 1 + n) % n]
		var below := walk[(i + 1) % n]
		var was: Variant = links.get(line)
		if was is Array and (was as Array)[0] == above and (was as Array)[1] == below:
			continue
		links[line] = [above, below]
		line.focus_mode = Control.FOCUS_ALL
		var up := line.get_path_to(above)
		var down := line.get_path_to(below)
		line.focus_neighbor_top = up
		line.focus_neighbor_bottom = down
		line.focus_previous = up
		line.focus_next = down
		line.focus_neighbor_left = NodePath(".")
		line.focus_neighbor_right = NodePath(".")
		if line is Button and (line as Button).flat:
			line.add_theme_stylebox_override("focus", focus_ring())


## The first arrow on [param window]: the keys go to its first line
## ([param down]) or its last, and an [ItemList] there selects its first
## or last row. False when the window has no line to walk, is hidden, or
## already holds the keys (the engine's own walk moves them then).
static func start_walk(window: Control, down: bool) -> bool:
	if window == null or not is_instance_valid(window) or not window.is_visible_in_tree() \
			or not window.has_meta(WALK_META):
		return false
	var walk: Array = window.get_meta(WALK_META)
	var live: Array[Control] = []
	for line in walk:
		if is_instance_valid(line) and (line as Control).is_visible_in_tree():
			live.append(line)
	if live.is_empty():
		return false
	var owner := window.get_viewport().gui_get_focus_owner()
	if owner != null and live.has(owner):
		return false
	var first: Control = live[0] if down else live[live.size() - 1]
	# A list starts inside itself, on the row in the direction pressed.
	for line in live:
		if line is ItemList and (line as ItemList).item_count > 0:
			first = line
			break
	first.grab_focus()
	if first is ItemList:
		var list := first as ItemList
		var row := 0 if down else list.item_count - 1
		list.select(row)
		list.ensure_current_is_visible()
		list.item_selected.emit(row)
	return true


## LEAVE [param width] PIXELS ON THE LEFT for something the window draws
## there itself — the tutor picker's large card — and lay the title, the
## body and the buttons out in what is left.
func leave_left(width: float) -> void:
	if _column != null:
		_column.offset_left = width


# ------------------------------------------------ beside a large card --

## The column right of a window's large card: where it begins, how wide it is,
## and what it leaves free under its last button.
const SIDE_LEFT := 300.0
const SIDE_WIDTH := 235.0
const SIDE_FOOT := 18.0
## Words above a list taller than this go into the list and scroll with it.
const SIDE_WORDS_MOST := 120.0


## THE WORDS AND THE ANSWERS BESIDE A LARGE CARD (the question window, the mode
## window), from [param top] down to the window's own foot and never past it.
## The list ([method side_list]) is what gives way: until 2027-01-02 it had a
## height of its own, and a question of three lines pushed Cancel out over the
## window's lower edge (the owner, on Lotus Vale's: *"This button here is
## off?"*).
func side_column(top: float, separation: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", separation)
	column.anchor_bottom = 1.0
	column.offset_left = SIDE_LEFT
	column.offset_right = SIDE_LEFT + SIDE_WIDTH
	column.offset_top = top
	column.offset_bottom = -SIDE_FOOT
	add_child(column)
	return column


## The list of answers in [param column], in a scroll that takes the rows the
## words and the buttons leave; with [param snug] only as many as the answers
## need, so that what follows stands right under them. Returns the box the
## answers go into; its parent is the scroll.
static func side_list(column: VBoxContainer, snug := false) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true      # the line the arrows reach scrolls into view
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	column.add_child(scroll)
	if snug:
		# Two sharers of the free rows: the list, held to what it needs, and
		# the nothing under the last button.
		scroll.size_flags_vertical = Control.SIZE_FILL
		var fit := func() -> void:
			var others := 0.0
			var shown := 0
			for child: Control in column.get_children():
				if child.visible:
					shown += 1
					others += child.get_combined_minimum_size().y if child != scroll else 0.0
			var room := column.size.y - others \
				- column.get_theme_constant(&"separation") * maxi(0, shown - 1)
			scroll.custom_minimum_size.y = clampf(list.get_combined_minimum_size().y, 0.0, maxf(0.0, room))
		list.minimum_size_changed.connect(fit)
		column.sort_children.connect(fit)
	return list


## Whether [param text] is too long to stand still over a list.
static func side_words_scroll(words: Label) -> bool:
	return words.get_theme_font(&"font").get_multiline_string_size(words.text,
		HORIZONTAL_ALIGNMENT_LEFT, SIDE_WIDTH, words.get_theme_font_size(&"font_size")).y > SIDE_WORDS_MOST


# ------------------------------------------------------------ the dialog --

## Build a centred modal on [param panel_key]'s ground. `title_text` is
## the window's own line (the 1997 dialogs title themselves in their body,
## e.g. `Start of Duel`, `@DIALOG_STARTCOINFLIP`); pass "" for none.
static func create(title_text: String, size: Vector2,
		panel_key := "panel_dark_stone") -> OriginalDialog:
	var dialog := OriginalDialog.new()
	dialog.name = "OriginalDialog"
	dialog.size = size
	# KEEP_SIZE writes real offsets around the centre anchor; the bare
	# preset leaves them at 0 and hangs the panel off screen-centre.
	dialog.set_anchors_and_offsets_preset(Control.PRESET_CENTER,
		Control.PRESET_MODE_KEEP_SIZE)
	dialog.z_index = 200

	var ground := frame(panel_key)
	if ground != null:
		dialog.add_child(ground)
	else:
		var fallback := Panel.new()
		fallback.add_theme_stylebox_override("panel",
			panel_style(panel_key, 0.0))
		fallback.set_anchors_preset(Control.PRESET_FULL_RECT)
		dialog.add_child(fallback)

	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT,
		Control.PRESET_MODE_MINSIZE, MARGIN)
	column.add_theme_constant_override("separation", 10)
	dialog.add_child(column)
	dialog._column = column

	if title_text != "":
		# THE TITLE FOLDS TOO. A title wider than the window used to widen
		# the whole column past the ground — every line under it left
		# with it (2026-09-27, `%s won` with a gauntlet opponent's name).
		var head := wrapped(title_text, 18, true)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(head)

	dialog._body = VBoxContainer.new()
	dialog._body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dialog._body.add_theme_constant_override("separation", 8)
	column.add_child(dialog._body)

	dialog._buttons = HBoxContainer.new()
	dialog._buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	dialog._buttons.add_theme_constant_override("separation", 12)
	column.add_child(dialog._buttons)
	return dialog


func _ready() -> void:
	keep_on_screen()
	PadFocus.opened(self)


## The answer a controller's pointer starts on ([PadFocus]): the first line
## the arrows walk that is no text to type; null for a window without a walk.
func pad_first(_layer: Node) -> Control:
	for line: Variant in get_meta(WALK_META, []):
		if is_instance_valid(line) and line is Control and (line as Control).is_visible_in_tree() \
				and not (line is LineEdit or line is TextEdit) \
				and not (line is BaseButton and (line as BaseButton).disabled):
			return line as Control
	return null


## Where callers put the dialog's content.
func body() -> VBoxContainer:
	return _body


## NEVER PAST THE SCREEN. [method create] sizes a window for the 1280x800
## the game lays out on, and the Steam Deck's 16:10 screen and a 16:9
## monitor both land on 800 logical rows — a window made 800 tall fills
## them edge to edge, and a window that grew for its lines hangs off
## them. The 2026-09-28 Deck playtest: *"Some windows overflow the screen
## like AutoDeck window in the deck builder is too large."* This cuts the
## window to the screen less [constant SCREEN_MARGIN] on every side and
## recentres it; a cut that takes ROWS puts the body behind a scroll
## ([method _scroll_body]) so the foot buttons stay on the stone and the
## wheel — a pad's right stick — reaches every line. Runs on entering the
## tree and again after [method fit_height] grows the window; nothing to
## do for a window that fits, which is every window on a desktop.
func keep_on_screen() -> void:
	if not is_inside_tree():
		return
	# AS DRAWN: a dialog the duel's UI scale grows about its centre (the
	# polish pass, [method DuelScreen._scale_dialog]) has that much less
	# room in its own units.
	var room := (get_viewport().get_visible_rect().size
		- Vector2.ONE * (2 * SCREEN_MARGIN)) / maxf(scale.x, 0.01)
	if size.x <= room.x and size.y <= room.y:
		return
	if size.y > room.y:
		_scroll_body()
	size = size.min(room)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER,
		Control.PRESET_MODE_KEEP_SIZE)


## Put the body behind a vertical scroll, once: the scroll takes the
## body's place in the column and its EXPAND, so the title and the
## buttons keep their rows; `follow_focus` brings a line the D-pad hops
## to into view.
func _scroll_body() -> void:
	if _scroll != null or _column == null:
		return
	_scroll = ScrollContainer.new()
	_scroll.name = "BodyScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.follow_focus = true
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var at := _body.get_index()
	_column.remove_child(_body)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)
	_column.add_child(_scroll)
	_column.move_child(_scroll, at)


## A window that scrolls shown from its first line: the scroll follows the
## ring, and a ring set before the rows are laid out left the first one cut
## (the Campaign Settings, 2026-12-24). Nothing for a window that fits.
func scroll_to_top() -> void:
	if _scroll != null:
		_scroll.set_deferred("scroll_vertical", 0)


## GROW TO WHAT IS WRITTEN. [method create] sizes a window for the lines
## it usually carries; a window whose lines FOLD ([method wrapped]) can
## need more rows than that, and a column taller than its ground pushes
## the buttons off the stone. Call this once the window is in the tree
## and its last line is in — it measures the column at the window's own
## width and grows the window to hold it, never shrinks it, and keeps it
## centred. The 2026-09-27 playtest: *"in the gauntlet with long named
## decks the text can overflow the you won window"*.
func fit_height() -> void:
	if _column == null:
		return
	# A folded line knows its height only once it knows its width, and the
	# containers hand widths out on their next sort. Hand each line its
	# width now so the measurement below is the one the sort will make —
	# and say so upward: sizing a line folds it afresh but leaves the
	# containers' cached measure of it as it was, at one letter a row.
	# (The column's own width: [method leave_left] can take more than the
	# margin off its left.)
	var width := size.x - _column.offset_left + _column.offset_right
	for line in _column.get_children() + _body.get_children():
		if line is Label and line.autowrap_mode != TextServer.AUTOWRAP_OFF:
			line.size = Vector2(width, 0)
			line.update_minimum_size()
	var wanted := _column.get_combined_minimum_size().y + 2 * MARGIN
	if _scroll != null:
		# A scroll asks the column for nothing on behalf of what it
		# scrolls; the body's own wish is what the window would need.
		wanted += _body.get_combined_minimum_size().y
	if wanted <= size.y:
		return
	size.y = wanted
	set_anchors_and_offsets_preset(Control.PRESET_CENTER,
		Control.PRESET_MODE_KEEP_SIZE)
	keep_on_screen()


## Add a button to the dialog's foot. Use the 1997 labels — `@DIALOGBUTTONS`
## is "OK", "Cancel", "Done".
func add_button(text: String) -> Button:
	var btn := button(text)
	_buttons.add_child(btn)
	return btn


## The buttons on the dialog's foot, left to right.
func foot_buttons() -> Array:
	var out: Array = []
	if _buttons != null:
		for child in _buttons.get_children():
			if child is BaseButton: out.append(child)
	return out


## Give the keyboard — and a pad's D-pad, which walks the same focus —
## to the first button on the bar, so a window that opens on its own
## (the gauntlet's startup, `gauntlet_screen.gd`) has something for an
## arrow to move from and for Enter to press. Nothing when the window
## has no button yet or is not in the tree.
func focus_first_button() -> void:
	if not is_inside_tree():
		return
	for child in _buttons.get_children():
		if child is BaseButton and (child as Control).focus_mode == Control.FOCUS_ALL:
			(child as Control).grab_focus()
			return


## Close and free, emitting [signal closed] once.
func dismiss() -> void:
	closed.emit()
	queue_free()
