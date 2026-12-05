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
## worn anew is new textures, so new looks.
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


static func _made_once(look: int, source: Texture2D) -> Texture2D:
	var key := "%d/%d" % [look, source.get_instance_id()]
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
	img.convert(Image.FORMAT_RGB8)
	img.adjust_bcs(LIT_BRIGHTNESS, LIT_CONTRAST, 1.0)
	var size := ground.get_size()
	return GameSkin.texture_of(img, Vector2i(int(size.x), int(size.y)))


static func _stalagmites(cave: Texture2D) -> Texture2D:
	var size := cave.get_size()
	if size.x < STALAGMITES_RECT.end.x or size.y < STALAGMITES_RECT.end.y:
		return null
	var whole := _copy(cave)
	if whole == null:
		return null
	# At the picture's own pixels: twice the rectangle in a hi-res skin.
	var img := whole.get_region(GameSkin.image_rect(cave, STALAGMITES_RECT))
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
