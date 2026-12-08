extends GutTest
## A LAN peer's words crowded with emoji are refused before anything shows
## them (the robustness campaign of 2026-12-07: Godot 4.7.2's text server
## stops the game on a line of many emoji between letters; TextGuard).
## Pure checks only: no text here is ever put in a box or a label.

const SMILE := 0x1F600


func _crowded(count: int) -> String:
	return (String.chr(SMILE) + "a").repeat(count)


func test_a_line_crowded_with_emoji_is_refused() -> void:
	assert_false(SgViewProtocol.text(_crowded(TextGuard.EMOJI_MOST + 1), 512),
		"more emoji in a line than a text box can hold: refused")


func test_a_few_emoji_and_plain_words_still_pass() -> void:
	assert_true(SgViewProtocol.text("Amber Owl " + String.chr(SMILE), 40))
	assert_true(SgViewProtocol.text(_crowded(TextGuard.EMOJI_MOST), 512),
		"up to the guard's count, as every other text")
	assert_true(SgViewProtocol.text("Welcome to the tournament!", 280))
	assert_true(SgViewProtocol.text("", 40))


func test_the_count_is_per_line() -> void:
	var two_lines := _crowded(20) + "\n" + _crowded(20)
	assert_true(SgViewProtocol.text(two_lines, 512),
		"twenty a line is no crowd, whatever the whole holds")
