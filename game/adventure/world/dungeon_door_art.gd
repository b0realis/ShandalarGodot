class_name DungeonDoorArt
extends RefCounted
## THE PICTURE AT A DUNGEON'S DOOR [ours; the owner, 2026-12-05: *"Can we
## make B and C randomly chosen and when players click enter the dungeon it
## goes to normal dungeon background as in A?"*]. 1997 showed no picture at
## a dungeon's door: it went straight to the board, drawn on the cave's
## ground (`visit_dungeon`, CaveBkgd.pic), and the door's pane used to show
## that ground bare, a near black stone. The door now wears one of two looks
## made of 1997's own pictures, drawn at random each time it opens:
##  - [constant LIT]: the cave's ground lit up, so the rock reads as rock;
##  - [constant STALAGMITES]: the stalagmites of the cave a dungeon's card
##    is found in (`dungeon_treasure`, Staceybk.pic), its corner clear of
##    the open book and of the black edge above it ([constant
##    STALAGMITES_RECT]).
## The draw is for the eye alone, never on the adventure's dice. The board
## behind the door keeps the dark ground ([DungeonView]): only the door's
## picture is made here, from copies; the skin's pictures stay as they are.
## A look whose picture the skin lacks gives way to the other; without the
## ground, null, and the door shows what it did before.

const LIT := 0
const STALAGMITES := 1
const LOOKS := 2
## The cave's ground: the board's, and the door's picture until now.
const GROUND_KEY := "visit_dungeon"
## The cave with the open book, where a dungeon's card is found.
const CAVE_KEY := "dungeon_treasure"
## The stalagmites' corner of the 640 x 480 cave, in its 1997 pixels: the
## black edge above ends at row 14; the book's glow begins right of 300 and
## below 180. 300 x 164 is the door picture's own shape (512 x 280).
const STALAGMITES_RECT := Rect2i(0, 15, 300, 164)
## The ground lit up ([method Image.adjust_bcs]): 1997 drew it dark, for the
## board's corridors to glow against.
const LIT_BRIGHTNESS := 2.3
const LIT_CONTRAST := 1.0

## The looks made, keyed on the look and the skin's picture itself: a skin
## worn anew is new textures, so new looks. Main thread only.
static var _made: Dictionary = {}


## A look drawn at random: [constant LIT] or [constant STALAGMITES].
static func random_look() -> int:
	return randi() % LOOKS


## The door's picture in look [param look]; the other look when the skin
## lacks this one's picture; null without the cave's ground.
static func texture(look: int) -> Texture2D:
	var ground := GameSkin.texture(GROUND_KEY)
	if ground == null:
		return null
	var cave := GameSkin.texture(CAVE_KEY)
	if look == STALAGMITES and cave != null:
		return _made_once(STALAGMITES, cave)
	return _made_once(LIT, ground)


## Forget the looks made (a skin worn anew).
static func clear_cache() -> void:
	_made.clear()


# --- campaign 2026-12-07, duel F4: the looks made before the door opens ---
## MADE BEFORE THE FIRST DOOR OPENS. The first door of a session made its
## look on the thread that draws, as its pane was built: the ground read
## back off the graphics card, lit up and sent back — about 12 ms with the
## 2x skin, 3 with the 1997 one, a hitch on a handheld. The world's pane
## warm-up ([PaneWarmer]) now makes both looks on a worker from the skin's
## files ([method image_of]) and keeps them here ([method keep]); a door
## opened before it is done makes its look as before.

## The look made of the skin's picture [param key]: the ground's is
## [constant LIT], the cave's [constant STALAGMITES].
static func look_of(key: String) -> int:
	return STALAGMITES if key == CAVE_KEY else LIT


## Whether look [param look] of [param source] is made already.
static func kept(look: int, source: Texture2D) -> bool:
	return source != null and _made.has(_key(look, source))


## LOOK [param look] OF A PICTURE'S PIXELS: [param img], a copy of its own
## that this changes, [param scale] times its drawn size [param drawn].
## Null when the cave is too small for the stalagmites' corner. Any thread:
## it touches only [param img] and constants.
static func image_of(look: int, img: Image, scale: int, drawn: Vector2i) -> Image:
	if img == null or img.is_empty():
		return null
	if look == LIT:
		img.convert(Image.FORMAT_RGB8)
		img.adjust_bcs(LIT_BRIGHTNESS, LIT_CONTRAST, 1.0)
		return img
	if drawn.x < STALAGMITES_RECT.end.x or drawn.y < STALAGMITES_RECT.end.y:
		return null
	# At the picture's own pixels: twice the rectangle in a hi-res skin.
	var rect := Rect2i(STALAGMITES_RECT.position * scale, STALAGMITES_RECT.size * scale)
	if not Rect2i(Vector2i.ZERO, img.get_size()).encloses(rect):
		return null
	return img.get_region(rect)


## Look [param look] of [param source], made by a warm-up from its pixels
## ([method image_of]), kept as [method texture] keeps the looks it makes.
## Main thread: it makes the texture.
static func keep(look: int, source: Texture2D, img: Image) -> void:
	if source == null or img == null or kept(look, source):
		return
	var drawn := Vector2i(source.get_size()) if look == LIT else STALAGMITES_RECT.size
	_made[_key(look, source)] = GameSkin.texture_of(img, drawn)
# --- end campaign 2026-12-07, duel F4 ---


static func _key(look: int, source: Texture2D) -> String:
	return "%d/%d" % [look, source.get_instance_id()]


static func _made_once(look: int, source: Texture2D) -> Texture2D:
	var key := _key(look, source)
	if _made.has(key):
		return _made[key]
	var made := _lit(source) if look == LIT else _stalagmites(source)
	if made != null:
		_made[key] = made
	return made


static func _lit(ground: Texture2D) -> Texture2D:
	var img := _copy(ground)
	if img == null:
		return null
	var size := Vector2i(ground.get_size())
	img = image_of(LIT, img, GameSkin.scale_of(ground), size)
	return GameSkin.texture_of(img, size)


static func _stalagmites(cave: Texture2D) -> Texture2D:
	var size := Vector2i(cave.get_size())
	if size.x < STALAGMITES_RECT.end.x or size.y < STALAGMITES_RECT.end.y:
		return null
	var whole := _copy(cave)
	if whole == null:
		return null
	var img := image_of(STALAGMITES, whole, GameSkin.scale_of(cave), size)
	if img == null:
		return null
	return GameSkin.texture_of(img, STALAGMITES_RECT.size)


## [param tex]'s pixels as a copy of its own, decompressed: a renderer may
## hand back the very image the texture keeps, and the skin's picture must
## stay as it is (the board is drawn on it). Null when it has none.
static func _copy(tex: Texture2D) -> Image:
	var img := tex.get_image()
	if img == null or img.is_empty():
		return null
	img = img.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	return img
