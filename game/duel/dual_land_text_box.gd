class_name DualLandTextBox
extends RefCounted
## [QoL] The ten original dual lands' nested, two-color rules panels.
## Geometry observed in the Unlimited Tundra, Badlands and Bayou scans:
## https://scryfall.com/card/2ed/285/tundra
## https://scryfall.com/card/2ed/278/badlands
## https://scryfall.com/card/2ed/279/bayou
## Original procedural drawing, not a crop of those images. Pale inks keep
## our dark rules text readable. No imported skin, card art or RNG required.

const PAIRS := {
	"Tundra": "WU", "Underground Sea": "UB", "Badlands": "RB",
	"Taiga": "RG", "Savannah": "GW", "Scrubland": "WB",
	"Volcanic Island": "UR", "Bayou": "BG", "Plateau": "RW",
	"Tropical Island": "GU",
}
const INKS := {
	"W": Color("eee0bd"), "U": Color("b3cbd6"),
	"B": Color("b8b1af"), "R": Color("dda79a"),
	"G": Color("bdc99c"),
}
const TEXTURE_SIZE := Vector2i(512, 272)
const BAND_WIDTH := 16
## Textures only, never CardData/CardInstance (see CONTRIBUTING.md).
static var _cache: Dictionary = {}


static func texture_for(card_name: String) -> Texture2D:
	if not PAIRS.has(card_name):
		return null
	if _cache.has(card_name):
		return _cache[card_name]
	var result := ImageTexture.create_from_image(image_for(card_name))
	_cache[card_name] = result
	return result


## The paper grain `(37x + 71y + 13xy) mod 23` repeats every this many
## pixels across and down.
const GRAIN_PERIOD := 23


## THE PLATE'S PICTURE, pure (no cache, nothing shared): pixel for pixel
## what a loop over all 139,264 pixels painted until the smoothness campaign
## of 2026-12-01, which measured that loop at 34-42 ms on the drawing thread
## at each dual land's first look. Every pixel is its ring's ink plus the
## grain, and the grain repeats every [constant GRAIN_PERIOD] pixels both
## ways — so each ink is painted once on a small tile, the tile is repeated
## over a sheet the size of the plate, and the rings are laid from the
## outside in as rectangles cut from those sheets at their own place.
static func image_for(card_name: String) -> Image:
	if not PAIRS.has(card_name):
		return null
	var pair: String = PAIRS[card_name]
	var img := Image.create(TEXTURE_SIZE.x, TEXTURE_SIZE.y, false, Image.FORMAT_RGBA8)
	var deepest := mini(TEXTURE_SIZE.x - 1, TEXTURE_SIZE.y - 1) >> 1
	var sheets := {}
	var laid := ""
	for edge in deepest + 1:
		var band := int(maxi(edge - 3, 0) / float(BAND_WIDTH)) % 2
		# Thin inset keyline, then alternating rectangular rings. Equal
		# pixel widths on both axes, as in the old printed rules panel.
		var variant := mini(edge, 2)
		var ink_key := "%d%d" % [band, variant]
		if ink_key == laid:
			continue
		laid = ink_key
		if not sheets.has(ink_key):
			var ink: Color = INKS[pair[band]]
			if variant == 0:
				ink = ink.darkened(0.38)
			elif variant == 1:
				ink = ink.lightened(0.20)
			sheets[ink_key] = _grain_sheet(ink)
		var ring := Rect2i(edge, edge, TEXTURE_SIZE.x - 2 * edge, TEXTURE_SIZE.y - 2 * edge)
		img.blit_rect(sheets[ink_key], ring, ring.position)
	return img


## A plate-sized sheet of [param ink] with the paper grain on it.
static func _grain_sheet(ink: Color) -> Image:
	var tile := Image.create(GRAIN_PERIOD, GRAIN_PERIOD, false, Image.FORMAT_RGBA8)
	for y in GRAIN_PERIOD:
		for x in GRAIN_PERIOD:
			# Tiny deterministic paper grain: no game RNG and no source pixels.
			var grain := float((x * 37 + y * 71 + x * y * 13) % 23 - 11) / 1100.0
			tile.set_pixel(x, y, Color(ink.r + grain, ink.g + grain, ink.b + grain))
	var strip := Image.create(TEXTURE_SIZE.x, GRAIN_PERIOD, false, Image.FORMAT_RGBA8)
	for x in range(0, TEXTURE_SIZE.x, GRAIN_PERIOD):
		strip.blit_rect(tile, Rect2i(Vector2i.ZERO, tile.get_size()), Vector2i(x, 0))
	var sheet := Image.create(TEXTURE_SIZE.x, TEXTURE_SIZE.y, false, Image.FORMAT_RGBA8)
	for y in range(0, TEXTURE_SIZE.y, GRAIN_PERIOD):
		sheet.blit_rect(strip, Rect2i(Vector2i.ZERO, strip.get_size()), Vector2i(0, y))
	return sheet
