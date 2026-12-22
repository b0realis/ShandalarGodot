extends GutTest
## AN EMBLEM'S RIM AND GROUND ARE PAINTED ONCE A SIZE (smoothness campaign
## 2026-12-22, [method EmblemArt._ground]) — and every emblem is, pixel for
## pixel, what it was.


func before_each() -> void:
	EmblemArt._grounds.clear()


func test_the_ground_is_painted_once_for_every_glyph_and_color() -> void:
	EmblemArt.image("tower", "W", 24)
	var kept: Image = EmblemArt._grounds[24]
	EmblemArt.image("crown", "R", 24)
	EmblemArt.image("no_such_mark", "G", 24)
	assert_same(EmblemArt._grounds[24], kept)
	assert_eq(EmblemArt._grounds.size(), 1)


func test_an_emblem_is_the_same_after_others_were_painted() -> void:
	for color in ["W", "B"]:
		EmblemArt._grounds.clear()
		var fresh := EmblemArt.image("dragon", color, 40)
		EmblemArt.image("tower", "U", 40)
		EmblemArt.image("crown", "G", 40)
		assert_eq(EmblemArt.image("dragon", color, 40).get_data(), fresh.get_data(), color)
	var bare := EmblemArt.image("no_such_mark", "W", 40)
	assert_eq(bare.get_data(), (EmblemArt._grounds[40] as Image).get_data(), "the ground alone, no glyph left on it")


func test_the_grounds_kept_are_few() -> void:
	for px in range(8, 8 + EmblemArt.GROUNDS_MOST + 4): EmblemArt.image("tower", "W", px)
	assert_lte(EmblemArt._grounds.size(), EmblemArt.GROUNDS_MOST)
