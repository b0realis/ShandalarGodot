extends GutTest
## WHAT THE ENGINE'S TEXT BOX CAN HOLD (the robustness campaign of
## 2026-12-07): Godot 4.7.2 stops the whole game when a LineEdit, a
## TextEdit, a Label or a RichTextLabel lays out many emoji between letters
## (49 emoji each followed by a letter, the fewest measured). [TextGuard]
## counts the characters drawn from an emoji font and leaves them out of a
## text holding more than [constant TextGuard.EMOJI_MOST]; every other text
## is returned as it was. No text here goes into a box.


func _u(codes: Array) -> String:
	var text := ""
	for code in codes:
		text += String.chr(code)
	return text


const GRIN := 0x1F600
const THUMB := 0x1F44D


func test_the_count_is_of_what_an_emoji_font_draws() -> void:
	var grin := String.chr(GRIN)
	assert_eq(TextGuard.emoji_count(""), 0)
	assert_eq(TextGuard.emoji_count("Serra Angel, 4/4 — flying"), 0, "letters and dashes")
	assert_eq(TextGuard.emoji_count((grin + "a").repeat(7)), 7)
	assert_eq(TextGuard.emoji_count(_u([0x2B50, 0x231A, 0x2705])), 3, "the first plane's emoji shown as emoji")
	assert_eq(TextGuard.emoji_count(_u([0x2764, 0xFE0F])), 1, "a heart with the emoji mark: the mark")
	assert_eq(TextGuard.emoji_count(_u([0x1F1FA, 0x1F1F8])), 2, "a flag: its two letters")
	assert_eq(TextGuard.emoji_count(_u([THUMB, 0x1F3FD])), 2, "a thumb and its skin tone")
	# Measured safe between letters: not counted.
	assert_eq(TextGuard.emoji_count(_u([0x2764, 0x263A]) + "ab"), 0, "a heart, a smiley without the mark")
	assert_eq(TextGuard.emoji_count(_u([0x1D400, 0x10330, 0x20000]) + "ab"), 0,
		"letters beyond the first plane that are no emoji")
	assert_eq(TextGuard.emoji_count("日本語のテキスト العربية"), 0, "Han, kana, Arabic")
	assert_true(TextGuard.is_emoji(GRIN))
	assert_true(TextGuard.is_emoji(0x2B50))
	assert_false(TextGuard.is_emoji(0x61))
	assert_false(TextGuard.is_emoji(0))
	assert_false(TextGuard.is_emoji(0x263A))


func test_a_count_stops_one_past_the_most_asked() -> void:
	var many := (String.chr(GRIN) + "a").repeat(200000)
	var t0 := Time.get_ticks_usec()
	assert_eq(TextGuard.emoji_count(many, TextGuard.EMOJI_MOST), TextGuard.EMOJI_MOST + 1)
	var took := (Time.get_ticks_usec() - t0) / 1000.0
	assert_lt(took, 50.0, "400,000 letters read no further than needed: %.2f ms" % took)
	assert_true(TextGuard.too_many(many))


func test_clean_leaves_every_text_alone_up_to_the_most() -> void:
	var grin := String.chr(GRIN)
	var most := ("gg " + grin + " nice ").repeat(TextGuard.EMOJI_MOST)
	assert_eq(TextGuard.emoji_count(most), TextGuard.EMOJI_MOST)
	assert_false(TextGuard.too_many(most))
	assert_eq(TextGuard.clean(most), most, "24 emoji: the text as it was")
	for plain in ["", "Mishra's Factory", "日本語", "a‍b", "1" + _u([0xFE0F, 0x20E3]) + " go"]:
		assert_eq(TextGuard.clean(plain), plain)


func test_past_the_most_the_emoji_are_left_out_and_the_rest_kept() -> void:
	var grin := String.chr(GRIN)
	var chat := ("gg " + grin + " try this code " + String.chr(THUMB) + " ").repeat(60)
	var cleaned := TextGuard.clean(chat)
	assert_eq(cleaned, "gg  try this code  ".repeat(60), "letters and spaces kept, in order")
	assert_eq(TextGuard.emoji_count(cleaned), 0)
	# What goes with an emoji: its skin tone, joiners, keycap and tag marks.
	var family := _u([0x1F468, 0x200D, 0x1F469, 0x200D, 0x1F467])
	var keycap := "7" + _u([0xFE0F, 0x20E3])
	var scotland := _u([0x1F3F4, 0xE0067, 0xE0062, 0xE0073, 0xE0063, 0xE0074, 0xE007F])
	var mixed := (family + "a" + keycap + "b" + scotland + "c" + _u([0x2764, 0xFE0F]) + "d").repeat(10)
	assert_true(TextGuard.too_many(mixed))
	assert_eq(TextGuard.clean(mixed), ("a7b" + "c" + String.chr(0x2764) + "d").repeat(10),
		"no joiner, keycap mark or tag letter left behind; a heart without its mark stays")
	# A long text is cleaned quickly.
	var long := (grin + "abc").repeat(250000)
	var t0 := Time.get_ticks_usec()
	var out := TextGuard.clean(long)
	var took := (Time.get_ticks_usec() - t0) / 1000.0
	assert_eq(out.length(), 750000)
	assert_lt(took, 500.0, "a million letters: %.1f ms" % took)


func test_a_many_line_text_is_counted_a_line_at_a_time() -> void:
	# A TextEdit, a Label and a RichTextLabel lay out each line apart: ten
	# lines of 24 emoji each are ten safe lines (measured to 32 a line).
	var line := ("ok " + String.chr(GRIN) + " ").repeat(TextGuard.EMOJI_MOST)
	var notes := "\n".join(PackedStringArray([line, line, line, line, line, line, line, line, line, line]))
	assert_true(TextGuard.too_many(notes), "240 in all")
	assert_false(TextGuard.too_many_in_a_line(notes), "but no line past the most")
	assert_eq(TextGuard.clean_lines(notes), notes, "kept whole")
	assert_true(TextGuard.too_many_in_a_line(notes, 1), "a line it lands on with one more beside it")
	assert_false(TextGuard.too_many_in_a_line("plain\ntext", TextGuard.EMOJI_MOST))
	# Only the crowded line loses its emoji.
	var crowded := _mixed_line(TextGuard.EMOJI_MOST + 1)
	var mixed := line + "\n" + crowded + "\nlast " + String.chr(GRIN)
	assert_true(TextGuard.too_many_in_a_line(mixed))
	assert_eq(TextGuard.clean_lines(mixed), line + "\n" + "a".repeat(TextGuard.EMOJI_MOST + 1) + "\nlast " + String.chr(GRIN))
	assert_eq(TextGuard.clean_lines("one\ntwo"), "one\ntwo")


func _mixed_line(pairs: int) -> String:
	return (String.chr(GRIN) + "a").repeat(pairs)
