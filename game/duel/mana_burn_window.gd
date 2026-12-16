class_name ManaBurnWindow
extends Control
## THE MANA BURN! WINDOW — `[1997]`, the duel-screen campaign of 2026-12-15.
##
## WHAT THE 1997 GAME DID, read from the install's own `Magic.exe` (the
## dialog's template and its procedure; nothing here is copied from it):
##  - dialog template 243: a popup with a thin border and NO BUTTONS, two
##    centred lines of text — `Mana Burn!` and the loss;
##  - its ground is a picture of its own, `Winbk_Manaburn.pic` (260 x 170,
##    a burst of fire), opened by the dialog's first message;
##  - the words are `@DIALOG_MANABURN` (`UIStrings.txt:582`): `Mana Burn!`,
##    `%s loses %d life`, `You lose %d life` — the last for the player —
##    lettered in palette entry 154, pale yellow (249, 239, 144);
##  - `ManaBurn.wav` plays as it opens; a three-second timer, any key and
##    either mouse button end it; the duel waits under it;
##  - one window per burned player.
##
## OURS: the same window, behind a switch that is OFF unless chosen (the
## Duel Screen Options window, [DuelScreenOptions]) —
##  - `Window (1997)`: the picture at [constant WINDOW_SCALE] with the two
##    lines, standing IN THE BURNED SEAT'S OWN TERRITORY (the owner's
##    pick; a 1997 dialog stood mid-screen, which here lies across the
##    Situation Bar). It takes the next key, mouse button or pad button
##    and holds the duel ([member holds]) for [constant WINDOW_HOLD]
##    seconds at most. Both seats burned on one boundary: a window in each
##    territory, one press or one clock for both;
##  - `Short notice`: one line on a strip of the same picture over the
##    Situation Bar, [constant NOTICE_HOLD] seconds, no input and no hold.
##    A burn that ENDS the duel is told this way whatever the switch says:
##    the End of Duel window is what the player answers next.
##
## The letters wear a thin dark edge all round. 1997 drew a second, dark
## copy of each line two pixels down and right; that doubled look is the
## one thing of the dialog left out (the owner's standing rule).
##
## THE CLOCK IS ITS OWN ([method advance]): frame time, never the wall's,
## so a test steps it and the Pause window can hold it ([member paused]).
## Without the picture in the skin the window is a plain dark red panel
## of the same size with the same words.

## `@DIALOG_MANABURN`, verbatim.
const TITLE := "Mana Burn!"
const LINE_OTHER := "%s loses %d life"
const LINE_YOU := "You lose %d life"

## The skin's key for `Winbk_Manaburn.pic` (tools/import_original.py).
const SKIN_KEY := "mana_burn_panel"
## The picture's 1997 size, and how large the window draws it: 1997's 260
## rows were a third of an 800-wide screen, ours is 1280 wide.
const PICTURE := Vector2(260, 170)
const WINDOW_SCALE := 1.5
## 1997's own three seconds; the strip's.
const WINDOW_HOLD := 3.0
const NOTICE_HOLD := 2.2
const FADE := 0.2
## The strip's height.
const STRIP_HEIGHT := 38.0
## Palette entry 154, the dialog's letters; entry 201, their dark edge.
const INK := Color8(249, 239, 144)
const INK_EDGE := Color8(47, 47, 47)
## The ground without the picture.
const PLAIN := Color8(96, 22, 18)

const STYLE_KEY := "duel_mana_burn_window"
const STYLE_OFF := "off"
const STYLE_WINDOW := "window"
const STYLE_NOTICE := "notice"
const STYLES: Array[String] = [STYLE_OFF, STYLE_WINDOW, STYLE_NOTICE]
## The switch's words (Duel Screen Options).
const LABEL := "Mana Burn! window"
const STYLE_LABELS: Array[String] = ["Off", "Window (1997)", "Short notice"]
const TIP := "When unspent mana burns: 1997's window in the burned player's territory (three seconds, or any key or click), a short line over the Situation Bar, or only the sound and the log."

## A press this close after the last is the same press told twice (a
## controller button that also types a key): [constant DuelScreen.DOUBLED_MS].
const DOUBLED_MS := 100

## The window has gone (faded out or pressed away).
signal closed

## Does this one hold the duel while it is up (the 1997 window)?
var holds := false
## Asked every frame and at every press: true while a window of the
## screen's own stands over this one (the Pause window, a Quit question) —
## the clock stands and the presses are not this window's.
var paused := Callable()
## The boxes drawn: one, or one a burned seat.
var boxes: Array[Control] = []
var _left := 0.0
var _fading := -1.0
var _gone := false
var _last_press_ms := -1000000
## The frame the window opened in: a press the fence plays again after a
## decision that ended then was made before it ([method ThinkGate.replays_before]).
var _opened_frame := -1


static func style() -> String:
	var stored: Variant = Settings.get_value(STYLE_KEY, STYLE_OFF)
	return String(stored) if stored is String and STYLES.has(stored) else STYLE_OFF


static func set_style(value: String) -> void:
	Settings.set_value(STYLE_KEY, value if STYLES.has(value) else STYLE_OFF)


## One burn's line, in 1997's words: the second person for the seat the
## screen serves, the name for any other.
static func line_for(is_viewer: bool, seat_name: String, amount: int) -> String:
	return LINE_YOU % amount if is_viewer else LINE_OTHER % [seat_name, amount]


## The 1997 window: one box a line, each with its middle at the matching
## point of [param centers] (the burned seat's territory), drawn at
## [param window_scale]. It holds the duel and takes the next press.
func open_window(lines: Array, centers: Array, window_scale := WINDOW_SCALE) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holds = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_opened_frame = Engine.get_process_frames()
	for i in lines.size():
		var box := _window(str(lines[i]), window_scale)
		add_child(box)
		var middle: Vector2 = centers[mini(i, centers.size() - 1)]
		box.position = (middle - box.size * 0.5).round()
		boxes.append(box)
	_left = WINDOW_HOLD


## The short notice: every line on one strip whose top-left corner is
## [param at], drawn at [param strip_scale] (the Situation Bar's own).
func open_notice(lines: Array, at: Vector2, strip_scale := 1.0) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holds = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := _strip(lines)
	add_child(box)
	box.scale = Vector2(strip_scale, strip_scale)
	box.position = at.round()
	boxes.append(box)
	_left = NOTICE_HOLD


func _process(delta: float) -> void:
	if paused.is_valid() and paused.call():
		return
	advance(delta)


## Move the window's clock on by [param seconds]: it fades when its time
## is up and is gone [constant FADE] later.
func advance(seconds: float) -> void:
	if _gone:
		return
	if _fading < 0.0:
		_left -= seconds
		if _left > 0.0:
			return
		seconds = -_left   # what is left of the step is the fade's
		_fade()
	_fading += seconds
	modulate.a = clampf(1.0 - _fading / FADE, 0.0, 1.0)
	if _fading >= FADE:
		_end()


## Any key, mouse button, pad button or touch: the 1997 window is gone
## (1997's own rule), and the press is the window's alone.
func _input(event: InputEvent) -> void:
	if touch_layer_owns(self, event):
		return   # the layer's own click on the lift is the press (rduel-1)
	if not holds or _gone or _fading >= 0.0 or not is_press(event):
		return
	if paused.is_valid() and paused.call():
		return   # the Pause window is over it: the press is that window's
	if ThinkGate.replays_before(_opened_frame):
		return   # made while the computer thought, before this window was there
	get_viewport().set_input_as_handled()
	var now := Time.get_ticks_msec()
	if now - _last_press_ms <= DOUBLED_MS:
		return
	_last_press_ms = now
	press()


## The press itself: the window goes at once.
func press() -> void:
	if holds and not _gone and _fading < 0.0:
		_fade()


## Is the window still holding the duel?
func is_holding() -> bool:
	return holds and not _gone and _fading < 0.0


## A press that sends a window away: a key going down (not its repeat), a
## mouse button that is not the wheel, a pad button, a finger.
static func is_press(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo
	if event is InputEventMouseButton:
		return event.pressed and event.button_index in [MOUSE_BUTTON_LEFT,
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]
	if event is InputEventJoypadButton or event is InputEventScreenTouch:
		return event.pressed
	return false


## A FINGER IS THE TOUCH LAYER'S (the robustness campaign of 2026-12-16,
## rduel-1). While the layer ([TouchControls]) is active, Godot's mouse copy
## of a touch and the raw touch behind it are its own, and it clicks once,
## on the lift. A window that took the copy for its press and let the raw
## touch go on was sent away by the copy while the layer's click landed on
## the card under it. So with the layer active these are left to it, and the
## window's press is the layer's click (the card reader's rule, [method
## FullscreenCard._input]). Resolved through the tree, as there.
static func touch_layer_owns(node: Node, event: InputEvent) -> bool:
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag \
			or (event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION)):
		return false
	var touch: Node = null
	if node.is_inside_tree():
		touch = node.get_node_or_null(^"/root/TouchControls")
	return touch != null and touch.has_method("is_active") and bool(touch.call("is_active"))


func _fade() -> void:
	_fading = 0.0
	# It holds nothing from here: the duel goes on under the fade.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	closed.emit()


func _end() -> void:
	_gone = true
	queue_free()


# ------------------------------------------------------------- the window --

func _window(line: String, window_scale: float) -> Control:
	var box := Control.new()
	box.name = "ManaBurnWindow"
	box.size = (PICTURE * window_scale).round() + Vector2(2, 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The dialog's thin border (its template's WS_BORDER).
	box.add_child(_edge())
	box.add_child(_picture(Rect2(Vector2.ONE, box.size - Vector2(2, 2))))
	var title := ink(TITLE, roundi(17.0 * window_scale))
	title.name = "Title"
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 14.0 * window_scale
	title.offset_bottom = 46.0 * window_scale
	box.add_child(title)
	var body := ink(line, roundi(13.0 * window_scale))
	body.name = "Line"
	body.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	body.offset_top = -62.0 * window_scale
	body.offset_bottom = -26.0 * window_scale
	body.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	box.add_child(body)
	return box


# -------------------------------------------------------------- the strip --

## The picture's middle rows as a band, the title and every line on it.
func _strip(lines: Array) -> Control:
	var words := ink("%s  %s" % [TITLE, "  ·  ".join(PackedStringArray(lines))], 17)
	words.name = "Line"
	var box := Control.new()
	box.name = "ManaBurnNotice"
	box.size = Vector2(maxf(330.0, text_width(words.text, 17) + 40.0), STRIP_HEIGHT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.clip_contents = true
	box.add_child(_edge())
	# The burst's middle, at the band's width: the picture's rows 60 to 90.
	var grow := (box.size.x - 2.0) / PICTURE.x
	box.add_child(_picture(Rect2(Vector2(1, 1 + STRIP_HEIGHT * 0.5 - PICTURE.y * grow * 0.44),
		PICTURE * grow)))
	words.set_anchors_preset(Control.PRESET_FULL_RECT)
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	box.add_child(words)
	return box


# ----------------------------------------------------------------- pieces --

static func _edge() -> ColorRect:
	var edge := ColorRect.new()
	edge.color = Color8(12, 10, 10)
	edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return edge


## The picture over [param rect] — at any size the skin brings it (the 2x
## skin's is twice the 1997 one) — or the plain ground without it.
static func _picture(rect: Rect2) -> Control:
	var art := GameSkin.skin_texture(SKIN_KEY)
	if art == null:
		var flat := ColorRect.new()
		flat.name = "Plain"
		flat.color = PLAIN
		flat.position = rect.position
		flat.size = rect.size
		flat.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return flat
	var pic := TextureRect.new()
	pic.name = "Picture"
	pic.texture = art
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_SCALE
	pic.position = rect.position
	pic.size = rect.size
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pic


## How wide [param text] is in the dialog's letters at [param font_size].
static func text_width(text: String, font_size: int) -> float:
	var face := GameSkin.font("font_body")
	if face == null:
		face = ThemeDB.fallback_font
	return face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## The dialog's letters: the pale yellow, edged dark all round so they
## read on the fire.
static func ink(text: String, font_size: int) -> Label:
	var lab := Label.new()
	lab.text = text
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.add_theme_font_size_override("font_size", font_size)
	lab.add_theme_color_override("font_color", INK)
	lab.add_theme_color_override("font_outline_color", INK_EDGE)
	lab.add_theme_constant_override("outline_size", 5)
	var face := GameSkin.font("font_body")
	if face != null:
		lab.add_theme_font_override("font", face)
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lab
