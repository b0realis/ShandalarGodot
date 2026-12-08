class_name TextGuard
extends RefCounted
## WHAT THE ENGINE'S TEXT BOX CAN HOLD — the rule the paste guard
## ([code]game/input/paste_guard.gd[/code], autoload `PasteGuard`) and the
## screens that put outside text in a box share.
##
## The robustness campaign of 2026-12-07: Godot 4.7.2's text server stops
## the whole game (`FATAL: Index p_index = N+2 is out of bounds (size() =
## N+1)`, cowdata.h, signal 4) when one line it lays out holds many emoji
## between letters. Measured on the desk: in a [LineEdit], 49 emoji each
## followed by a letter (98 characters) in a 300-pixel box, 100 hearts with
## the emoji mark (U+2764 U+FE0F) between letters, a chat line of about 124
## emoji in 1,300 letters; the hearts also in a [TextEdit] and a [Label]
## (wrapped or not), 150 emoji between letters in a [RichTextLabel]. No stop
## with emoji alone, emoji with spaces or digits only, a heart or a smiley
## without the mark, Han, Arabic or kana between letters, or letters from
## beyond the first plane that are no emoji (mathematical letters, Gothic,
## rare Han). So the count that matters is of the characters the text
## server draws from an emoji font: those shown as emoji at once
## (Emoji_Presentation), and any character followed by the emoji mark
## U+FE0F (the mark is counted).
##
## [constant EMOJI_MOST] is half the fewest measured: a text (a line) with
## more has its emoji left out ([method clean], [method clean_lines]); every
## other text is left exactly as it is — the guard acts only on text that
## could stop the game. 24 and 32 emoji between letters (alone, in chat,
## hearts, stars, families, flags, skin tones; on one line of up to 3,000
## letters) never stopped a [LineEdit] or a [TextEdit] at 100 to 1,920
## pixels, in the game's font or the engine's; nor ten such lines in a
## [TextEdit], a [Label] or a [RichTextLabel].

## The most emoji a text keeps (half the 49 of the first stop measured).
const EMOJI_MOST := 24

## A box that checks its own pastes carries this meta (true): the paste
## guard leaves it alone (the challenge code's box, which takes codes only).
const OWN_PASTE := &"text_guard_own_paste"

## The characters counted as emoji: the emoji planes' pictographs
## (U+1F000–U+1FAFF, with the flags' letters and the skin tones), the emoji
## mark U+FE0F, and the first plane's characters shown as emoji at once
## (Emoji_Presentation=Yes in Unicode's emoji-data.txt).
const _EMOJI := "[\\x{1F000}-\\x{1FAFF}\\x{FE0F}\\x{231A}\\x{231B}\\x{23E9}-\\x{23EC}" \
	+ "\\x{23F0}\\x{23F3}\\x{25FD}\\x{25FE}\\x{2614}\\x{2615}\\x{2648}-\\x{2653}\\x{267F}" \
	+ "\\x{2693}\\x{26A1}\\x{26AA}\\x{26AB}\\x{26BD}\\x{26BE}\\x{26C4}\\x{26C5}\\x{26CE}" \
	+ "\\x{26D4}\\x{26EA}\\x{26F2}\\x{26F3}\\x{26F5}\\x{26FA}\\x{26FD}\\x{2705}\\x{270A}" \
	+ "\\x{270B}\\x{2728}\\x{274C}\\x{274E}\\x{2753}-\\x{2755}\\x{2757}\\x{2795}-\\x{2797}" \
	+ "\\x{27B0}\\x{27BF}\\x{2B1B}\\x{2B1C}\\x{2B50}\\x{2B55}]"
## What an emoji takes with it when it is left out: the joiner and keycap
## marks and the tag letters that follow it inside one emoji.
const _FOLLOWERS := "[\\x{200D}\\x{20E3}\\x{E0020}-\\x{E007F}]*"

# Built as the script loads, never lazily (a static built on first use
# can be raced by a worker thread).
static var _emoji: RegEx = _compiled(_EMOJI)
static var _emoji_with_followers: RegEx = _compiled(_EMOJI + _FOLLOWERS)


static func _compiled(pattern: String) -> RegEx:
	var re := RegEx.new()
	re.compile(pattern)
	return re


## The emoji in [param text] ([constant _EMOJI]); with [param most] at 0 or
## more, the count stops one past it (a long text is not read to its end).
static func emoji_count(text: String, most := -1) -> int:
	var found := 0
	var at := 0
	while most < 0 or found <= most:
		var hit := _emoji.search(text, at)
		if hit == null:
			break
		found += 1
		at = hit.get_end()
	return found


## True when [param text] holds more emoji than [constant EMOJI_MOST].
static func too_many(text: String) -> bool:
	return emoji_count(text, EMOJI_MOST) > EMOJI_MOST


## True when the character [param code] counts as an emoji.
static func is_emoji(code: int) -> bool:
	return code > 0 and code <= 0x10FFFF and _emoji.search(String.chr(code)) != null


## [param text] with every emoji left out (letters, digits, spaces and
## every other character kept).
static func without_emoji(text: String) -> String:
	return _emoji_with_followers.sub(text, "", true)


## True when one line of [param text] (lines end at "\n") holds more than
## [constant EMOJI_MOST] emoji — a [TextEdit], a [Label] and a
## [RichTextLabel] lay out each line apart (measured: ten lines of 32 emoji
## each between letters, no stop). [param crowded] more stand beside its
## first and last lines: a paste's ends join the line it lands on.
static func too_many_in_a_line(text: String, crowded := 0) -> bool:
	if emoji_count(text, EMOJI_MOST) + crowded <= EMOJI_MOST:
		return false
	var lines := text.split("\n")
	for i in lines.size():
		var beside := crowded if i == 0 or i == lines.size() - 1 else 0
		if emoji_count(lines[i], EMOJI_MOST) + beside > EMOJI_MOST:
			return true
	return false


## [param text] as a one-line box ([LineEdit]) may hold it: the same text,
## unless it holds more than [constant EMOJI_MOST] emoji — then without
## them. For a box's text set from outside data (a file, a peer, a path).
static func clean(text: String) -> String:
	return without_emoji(text) if too_many(text) else text


## [param text] as a many-line box ([TextEdit]), a [Label] or a
## [RichTextLabel] may show it: each line as it is, unless that line holds
## more than [constant EMOJI_MOST] emoji — then that line without them.
static func clean_lines(text: String) -> String:
	if not too_many(text):
		return text
	var lines := text.split("\n")
	for i in lines.size():
		if too_many(lines[i]):
			lines[i] = without_emoji(lines[i])
	return "\n".join(lines)
