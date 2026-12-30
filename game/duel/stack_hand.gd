class_name StackHand
extends Control
## The MicroProse hand window: the original's own Hand_<colour> chrome
## wrapped around a CardPile (full card faces offset so each shows its name
## band, last card fully visible — the owner's reference screenshots /
## s30's drawHandPanel).
##
## THE CHROME IS ONE CONTINUOUS PIECE, as it is in the original: the
## patterned deck-coloured border runs unbroken down both sides from the
## title bar to the foot of the list, with the speckled title bar sitting
## INSIDE it at the top. That is a NINE-PATCH of the imported
## hand_panel_<colour> texture (see [method window_texture] for the
## measured geometry), NOT a title strip with a separate box under it.
##
## The ▲ end of the bar COLLAPSES the pile to bands only (s30's
## handCollapsed "[+]"), the ▼ end expands it — and so does a click
## anywhere else on the header that does not become a drag, or the `H`
## key (§3.6). The window drags by the middle of its title bar; position
## persists (Settings [member settings_key] — "hand_stack_pos" for the
## player's own window).
##
## THE OPPONENT'S HAND IS THIS SAME WINDOW. Manual p.114: *"Only the
## title bar of your opponent's hand is visible; this is to keep you
## aware of how many cards are in that hand."* So while their hand is
## hidden the window stands at its EMPTY height — the top cap and the
## foot, the count on the bar, nothing listed — and when it is revealed
## (Glasses of Urza, an unfair opponent's open hand) the cards stack under
## the bar exactly as the player's own do. It floats and drags like the
## player's, with a corner of its own ("opp_hand_stack_pos"): *"the enemy
## hand stack should be movable also (in player vs ai or ai vs ai) so it
## does not occlude anything"* (the owner, 2026-09-27). It used to be a
## static plate nailed into a row of the opponent's half.
##
## THE ▲/▼ PAINTED INTO THE 1997 SHEET ARE SCROLL ARROWS, AND THEY SCROLL
## (campaign 2026-12-15). `Duel.hlp`, topic **Hands**: *"Each window has
## a maximum size. If there are too many cards in your hand to display all
## at once, use the scroll arrows at the top to see the rest. This is a
## **revolving** scroll, which means that the top cards cycle to the
## bottom."* The window's maximum here is what fits between its title bar
## and the foot of the screen where it stands ([method room_for]); a hand
## larger than that used to run off the screen, the last card — the only
## one drawn whole — cut. Now the window lists as many as fit, ending at
## the hand's newest card.
##
## `[QoL]` THE LIST STOPS AT ITS ENDS AND WEARS A SLIM SCROLLBAR (the
## owner's pick of 2026-12-15: *"Dont we have scrollbar now?"*, then
## "slim scrollbar, always"). 1997's window listed eight cards
## (`Magic.exe` 0x47D2F9, `min(8, cards)`), turned one card a click going
## round, and showed nothing but the title's count: its arrows were never
## lit, and a ring has no place a thumb could stand. Ours, for a hand that
## does not fit: a bar on the frame's right border whose thumb shows where
## the list stands and how much is off it ([method _dress_scroll]); ▲
## scrolls toward the hand's first card and ▼ toward its newest, a card a
## click ([method scroll]); the mouse wheel over the window does the same
## (a pad's right stick is the wheel), the thumb drags, a click on the
## track goes a window's worth; and an arrow is LIT only while cards lie
## off the list that way ([method lit_arrows]). While there is something
## to scroll the two arrows are hop targets for a pad's D-pad. The title
## keeps the whole count.
##
## `[QoL]` With a hand that fits there is nothing to scroll — no bar, no
## lit arrow — and there the arrows keep the fold s30 gave them: ▲ folds,
## ▼ unfolds.

# ---------------------------------------------------------------- geometry --
# Measured off assets/original/hand_panel_red.png (the 1997 Hand_Red.pic,
# 145x51 — s30 loads the same file as its handBg):
#   rows   0..6    patterned border
#   rows   7..28   grey speckled title bar; ▲ at x 1..9, ▼ at x 125..132
#   rows  29..35   patterned band under the bar
#   rows  36..43   ONE tan list row — the stretchable middle
#   rows  44..50   patterned foot
#   cols 134..140  patterned right border, cols 141..144 outer stone
# All five colours share that layout exactly.

## Side thickness of the window frame (7px pattern + 4px outer stone).
const BORDER := 11.0
## The whole top cap — border + title bar + the band beneath it. Drawn
## UNSTRETCHED by the nine-patch, so the bar keeps its 1997 proportions.
const TITLE_HEIGHT := 36.0
## The speckled bar itself, inside that cap: the drag handle and the
## ▲/▼ hit zones.
const BAR_TOP := 7.0
const BAR_HEIGHT := 22.0
## The patterned foot under the list.
const FOOT := 7.0
## The window is exactly its cards plus the frame, so the border is never
## covered by a row and the rows never spill past it.
const WIDTH := CardPile.WIDTH + 2.0 * BORDER
## Bar ends reserved for the ▲ (left, collapse) / ▼ (right, expand) hit
## zones — the border plus the arrow painted on the Hand_* texture.
const ARROW_ZONE := 22.0

## Sampled from the OUTER EDGE of each original Hand_<colour>.pic — the
## window's actual frame colour, used only when the 1997 skin is absent.
## (Sampling the bar's interior gave the shared tan chrome, which is why
## white looked wrong before.)
const DECK_BORDERS := {
	"white": Color8(110, 110, 112), "blue": Color8(20, 47, 109),
	"black": Color8(67, 67, 67), "red": Color8(155, 36, 28),
	"green": Color8(28, 28, 28),
}

## PINNED: placed by whoever owns it and NOT by the player — no drag, no
## clamp to the screen, and never a word to `hand_stack_pos`. The opening
## window's copy of the hand ([method OpeningWindow.show_hand]) is pinned
## between the two figures of its ground; the duel's own window is never
## pinned. The ▲/▼ ends of the bar still fold and unfold it; the middle,
## with nothing to drag, does nothing.
var pinned := false

## The word on the bar: `Your hand` for the player's own window,
## `Opponent` for the other seat's — `@WINDOWTITLES` (UIStrings.txt:155)
## gives that window the single word, s30's `Opp Hand` is s30's. The count
## in brackets follows it on both, in the same form.
var title_word := "Your hand"

## Where the dragged corner persists (Settings). The player's own window
## keeps the single-player preference; the opponent's keeps its own, so
## dragging one never moves the other.
var settings_key := "hand_stack_pos"

## THE LOWEST ROW THE LIST MAY REACH (the bug campaign of 2026-12-18,
## hupright-6), in canvas units like [member Control.global_position]: set
## by a screen whose foot is not the window's to cover — the upright table
## ([UprightTable]) gives the player's window the Situation Bar's top and a
## hotseat seat's window its own seat's foot, so a long hand scrolls there
## rather than running under the bar and over the piles. INF, as ever
## elsewhere: the foot of the screen ([method _foot]).
var foot_limit := INF

## THE BAR IS ALL THERE IS while the hand is hidden — no list, no
## face-down strips, the count on the bar being the whole point (manual
## p.114). The opponent's window sets this; a hotseat seat looking away
## keeps its strips.
var bar_only_when_hidden := false

## The shared enlarged-card preview (owned by the DuelScreen, docked).
var preview: CardPreview = null:
	set(value):
		preview = value
		_pile.preview = value

var _pile: CardPile
var _frame: NinePatchRect
var _fallback: Panel
var _frame_box: StyleBoxFlat
var _title: Label
var _title_bg: Control
var _dragging := false
var _drag_offset := Vector2.ZERO
## Where the press landed, and whether the pointer has since travelled far
## enough for the gesture to be a drag rather than a header click (§3.6).
var _drag_from := Vector2.ZERO
var _drag_moved := false
# Last populate arguments, replayed on collapse/expand.
var _hand: Array = []
var _hidden := false
var _click_cb: Callable
var _highlight_cb: Callable


func _init() -> void:
	set_meta(&"pad_wheel", true)    # the pad's right stick is its wheel ([PadScroll])
	custom_minimum_size = Vector2(WIDTH, TITLE_HEIGHT + FOOT)
	z_index = 60   # floats above the board rows

	# The 1997 window, nine-patched so the pattern wraps the WHOLE window.
	_frame = NinePatchRect.new()
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frame.patch_margin_left = int(BORDER)
	_frame.patch_margin_right = int(BORDER)
	_frame.patch_margin_top = int(TITLE_HEIGHT)
	_frame.patch_margin_bottom = int(FOOT)
	# The stretchable parts are the tan list row and the side borders: TILE
	# them so the stone speckle and the border pattern repeat at their own
	# scale instead of smearing over a tall window.
	_frame.axis_stretch_vertical = NinePatchRect.AXIS_STRETCH_MODE_TILE
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame)

	# No 1997 skin: a plain frame in the deck's colour, same proportions.
	_fallback = Panel.new()
	_fallback.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_box = StyleBoxFlat.new()
	_frame_box.bg_color = Color(0.12, 0.10, 0.08, 0.96)
	_frame_box.border_color = Color(0.45, 0.38, 0.24)
	_frame_box.set_border_width_all(int(BORDER * 0.5))
	_fallback.add_theme_stylebox_override("panel", _frame_box)
	add_child(_fallback)
	# Until a deck colour picks a texture, the flat frame is what shows.
	_frame.visible = false

	# The speckled bar: drag handle in the middle, ▲/▼ at the ends. It is
	# TRANSPARENT — the painted bar comes from the frame behind it.
	_title_bg = Control.new()
	_title_bg.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_title_bg.offset_top = BAR_TOP
	_title_bg.offset_bottom = BAR_TOP + BAR_HEIGHT
	_title_bg.gui_input.connect(_on_title_input)
	_title_bg.mouse_default_cursor_shape = Control.CURSOR_MOVE
	add_child(_title_bg)
	_title = bar_label("Your hand")
	_title_bg.add_child(_title)

	_pile = CardPile.new()
	# An unchanged hand keeps its rows over a redraw (review 2026-11-21,
	# [member CardPile.keeps_rows]): the row under the pointer stays.
	_pile.keeps_rows = true
	_pile.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_pile.offset_top = TITLE_HEIGHT
	_pile.offset_left = BORDER
	_pile.offset_right = -BORDER
	add_child(_pile)


## The window wears the DECK's dominant colour — the reference frames the
## hand in the player's colour (Hand_<colour> chrome all round).
func set_deck_color(color_name: String) -> void:
	if _frame_box != null:
		_frame_box.border_color = DECK_BORDERS.get(color_name,
			Color(0.55, 0.45, 0.30))
	var tex := window_texture(color_name)
	_frame.texture = tex
	_frame.visible = tex != null
	_fallback.visible = tex == null


## THE TEXT ON THE SPECKLED BAR, laid out once for both windows — the
## player's own and the opponent's. LIGHT GREY, as the
## original's bar reads (not the yellow an earlier pass used: that yellow
## belongs to CASTABLE CARD NAMES, and having both wear it made the title
## look like a card row), left-aligned just past the ▲ exactly as s30
## places it (`duel.go`: `elements.NewText(16, label, dp.handX+15,
## dp.handY+13)`), and trimmed rather than shrunk when it will not fit.
static func bar_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(0.94, 0.93, 0.90))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.add_theme_constant_override("shadow_outline_size", 2)
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.offset_left = ARROW_ZONE + 2.0
	label.offset_right = -(ARROW_ZONE - 1.0)   # short of the painted ▼ (x 135 of 154)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## The original's Hand_<colour>.pic MADE WHOLE, ready to nine-patch.
##
## The 1997 file carries the window's top-left three quarters: the top
## border, the speckled title bar with its ▲/▼, the band under it, ONE list
## row, the foot — and, at x 134..144, the right border and the outer
## stone. It has NO left border (the file starts flush against the title
## bar), so the 11 right-hand columns are MIRRORED onto the left. The
## result is a symmetric 156x51 window that nine-patches to any height with
## the pattern unbroken down both sides. Cached per colour, as [the
## picture's instance id, the window made of it] — never a null, and a
## skin that arrives is a new picture and so a new window (0.50.66 bug
## campaign, h4-1: a null kept by the warm-up before the skin was dropped
## on the title left every duel of the session in the plain window).
static var _window_cache: Dictionary = {}

static func window_texture(color_name: String) -> Texture2D:
	var source := GameSkin.texture("hand_panel_" + color_name)
	if source == null:
		return null
	var kept: Array = _window_cache.get(color_name, [])
	if kept.size() == 2 and int(kept[0]) == source.get_instance_id():
		return kept[1]
	var src := source.get_image()
	src.convert(Image.FORMAT_RGBA8)
	# BORDER is in drawn pixels; a 2x picture mirrors twice as many of
	# its own (GameSkin, THE 2x PICTURES).
	var scale := GameSkin.scale_of(source)
	var edge := int(BORDER) * scale
	var w := src.get_width()
	var h := src.get_height()
	var mirror := src.get_region(Rect2i(w - edge, 0, edge, h))
	mirror.flip_x()
	var whole := Image.create_empty(w + edge, h, false, Image.FORMAT_RGBA8)
	whole.blit_rect(mirror, Rect2i(0, 0, edge, h), Vector2i.ZERO)
	whole.blit_rect(src, Rect2i(0, 0, w, h), Vector2i(edge, 0))
	var result := GameSkin.texture_of(whole, Vector2i(whole.get_size() / scale))
	_window_cache[color_name] = [source.get_instance_id(), result]
	return result


## The room the bar's words have between the two painted arrows: from
## just past the ▲ to just short of the ▼.
const TITLE_ROOM := WIDTH - (ARROW_ZONE + 2.0) - (ARROW_ZONE - 1.0)


## The bar's words: the title and the count, and s30's `[+]` while the
## list is folded. THE MARKER NEVER RUNS INTO THE ▼: with a count of two
## digits `Your hand (18) [+]` is wider than the room between the arrows,
## and its last bracket was drawn over the ▼ (seen 2026-12-15). The space
## before the marker goes first, then its brackets; and the label itself
## ends short of the arrow ([method bar_label]).
func _title_text(count: int, folded: bool) -> String:
	var plain := "%s (%d)" % [title_word, count]
	if not folded:
		return plain
	for mark: String in [" [+]", "[+]", " +"]:
		if title_width(plain + mark) <= TITLE_ROOM:
			return plain + mark
	return plain + "+"


## How wide [param text] is drawn on the bar, its dark edge included.
func title_width(text: String) -> float:
	var font := _title.get_theme_font("font")
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		_title.get_theme_font_size("font_size")).x + 2.0


## Rebuild from the hand (see CardPile.populate for the callbacks).
func populate(hand: Array, hidden: bool, click_cb: Callable,
		highlight_cb: Callable) -> void:
	_hand = hand.duplicate()
	_hidden = hidden
	_click_cb = click_cb
	_highlight_cb = highlight_cb
	# The opponent's hidden hand lists nothing; the count still reads —
	# but for its 1997 POTENTIAL DRAWS ([PotentialDrawCards]), which are
	# public: those are listed under the bar, face up as `Draw a card`.
	var withheld := hidden and bar_only_when_hidden
	var listed: Array = PotentialDrawCards.only_potential_draws(hand) if withheld else hand
	var listed_hidden := hidden and not withheld
	# s30's collapsed marker — not on a bar that withholds its list anyway.
	_title.text = _title_text(hand.size(), _pile.collapsed and not withheld)
	listed = _windowed(listed, listed_hidden)   # a full window lists what fits
	# sduel-2: a scroll reads the marks the last listing asked for.
	_pile.populate(listed, listed_hidden, click_cb, highlight_cb, _marks if _reuse_marks else {})
	_keep_marks()
	var pile_height := _pile.pile_height(listed.size(), listed_hidden)
	custom_minimum_size = Vector2(WIDTH, TITLE_HEIGHT + pile_height + FOOT)
	size = custom_minimum_size
	_dress_scroll(pile_height)
	_clamp_on_screen()


# ------------------------------------------- title bar: drag & collapse --

## The pointer is read FROM THE EVENT, not `get_global_mouse_position()`:
## the same number under a mouse, and the only one a finger on the touch
## layer has (game/input/touch_controls.gd — it moves no OS pointer).
func _on_title_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			# Bar ends toggle the pile (the painted ▲/▼ arrows); the
			# middle is the drag handle.
			var local_x: float = event.position.x
			# (A full window's two ends are its scroll arrows, which lie
			# over these zones and take the press: [method _mark_arrows].)
			if local_x < ARROW_ZONE:
				_set_collapsed(true)
				return
			if local_x > _title_bg.size.x - ARROW_ZONE:
				_set_collapsed(false)
				return
			if pinned:
				return
			_dragging = true
			_drag_moved = false
			_drag_from = event.global_position
			_drag_offset = _drag_from - global_position
		else:
			if _dragging:
				# A PRESS THAT NEVER BECAME A DRAG IS A CLICK (§3.6), and
				# a click on the header toggles the hand. Both gestures
				# live on the same pixels because both references put them
				# there: `Duel.hlp`, topic **Hands**, is explicit that this
				# bar is the drag handle — *"To move a hand window, click
				# and drag on the bar at the top of the window"* — and s30
				# binds a plain click on the whole header to
				# `toggleHand()` (`duel.go:1681-1686`), having no drag of
				# its own to protect. Telling them apart by MOVEMENT keeps
				# the 1997 gesture intact and costs the s30 one nothing.
				if _drag_moved:
					_remember_position()
					_refit()   # another place, another room under it
				else:
					toggle_collapsed()
			_dragging = false
	elif event is InputEventMouseMotion and _dragging:
		# DRAG_SLOP, not "any motion at all": a mouse moves a pixel or two
		# under the finger during an ordinary click, and without the
		# threshold every header click would be read as a one-pixel drag
		# and toggle nothing.
		if event.global_position.distance_to(_drag_from) > DRAG_SLOP:
			_drag_moved = true
		# THE SLOP GATES THE MOVEMENT, not just the flag. It used to gate
		# only `_drag_moved`, so the pixel or two a mouse travels under
		# the finger during a click nudged the window — and the release
		# branch above, seeing `_drag_moved == false`, then toggled the
		# hand and never saved the new corner. The window drifted on every
		# header click and snapped back next duel.
		if not _drag_moved:
			return
		global_position = event.global_position - _drag_offset
		_clamp_on_screen()


## How far the pointer must travel between press and release before the
## gesture counts as a DRAG rather than a click on the header.
const DRAG_SLOP := 3.0


## Each window writes its own key ([member settings_key]); the hotseat
## seats override this and write nothing.
func _remember_position() -> void:
	Settings.set_value(settings_key, position)


## Is the card list hidden? (The header bar always stays.)
func is_collapsed() -> bool:
	return _pile.collapsed


## Fold the list away, or unfold it — s30's `toggleHand`
## (`duel.go:1673-1677`): *"Collapsing hides the hand card list so it no
## longer covers the player's attackers during combat, while the header
## bar stays visible so the hand can be expanded again."* That is the
## whole reason the control exists, and it is why §3.6 wanted it on a KEY:
## the moment you need it is the moment your own attackers are underneath
## it, mid-declaration, with the pointer busy picking creatures.
func toggle_collapsed() -> void:
	_set_collapsed(not _pile.collapsed)


func _set_collapsed(value: bool) -> void:
	if _pile.collapsed == value:
		return
	_pile.collapsed = value
	populate(_hand, _hidden, _click_cb, _highlight_cb)


## The view changing size re-fits the window at once (campaign 2026-10-12,
## r2-8): a desktop window dragged smaller, a Deck docked or undocked, left
## the hand hanging off the edge until something redrew it. (The hotseat's
## seat windows, [HotseatHand], connect their own clamp in their own
## `_ready`.)
func _ready() -> void:
	get_viewport().size_changed.connect(_clamp_on_screen)
	get_viewport().size_changed.connect(_refit)


func _clamp_on_screen() -> void:
	if get_parent() == null or pinned:
		return
	var view := get_viewport_rect().size
	position.x = clampf(position.x, 0.0, maxf(0.0, view.x - size.x))
	position.y = clampf(position.y, 0.0, maxf(0.0, view.y - TITLE_HEIGHT))

# ------------------------------------------------- the long hand's scroll --
# See the class doc. The window lists a run of the hand: as many cards as
# fit, never going round. At rest it ends with the hand's last card, so the
# card just drawn is the one drawn whole, as in a window that holds its
# whole hand.

## The pad layer's mark for a control its D-pad may hop to — the literal
## of `PadControls.TARGET_META` (an autoload's constant is not named from
## a script the tools load without the autoloads).
const PAD_TARGET := "pad_target"
## A hand is listed whole below this many cards wherever the window
## stands: a window dragged to the foot of the screen still shows three.
const LEAST_LISTED := 3
## The scrollbar's width: it stands on the frame's patterned right border
## ([constant BORDER] is 11), clear of the cards.
const BAR_WIDTH := 8.0
## A lit arrow, and the thumb under the pointer.
const LIT := Color8(255, 214, 72)
## The arrows' hints while the window scrolls.
const HINT_UP := "Scroll up"
const HINT_DOWN := "Scroll down"

## How many of the hand's cards lie off the list BELOW its last row. 0 is
## the rest: the list ends with the hand's newest card.
var _below := 0
## Does the hand hold more than the window lists where it stands?
var _over_full := false
## How many the hand held when it was last listed: a card more is a card
## drawn, and the list goes back to its rest to show it.
var _listed_of := 0
## How many of them the window listed.
var _listed_fit := 0
## The two arrows as the pad's hop targets, over the painted ones.
var _arrows: Array[Control] = []
## The scrollbar, made the first time a hand does not fit.
var _bar: VScrollBar = null
## Draws the lit arrows over the painted ones.
var _lights: Control = null
## The bar's value is being set by the window, not moved by the player.
var _setting_bar := false


## The row the window may reach down to: the foot of the screen it stands
## on (its parent's rectangle; the viewport's without one), or [member
## foot_limit] where that is higher.
func _foot() -> float:
	var holder := get_parent() as Control
	if holder != null and holder.size.y > 0.0:
		return minf(holder.get_global_rect().end.y, foot_limit)
	return minf(get_viewport_rect().size.y, foot_limit)


## How many of [param count] cards the window lists where it stands: what
## fits between its title bar and the foot of the screen, and never fewer
## than [constant LEAST_LISTED].
func room_for(count: int, hidden: bool) -> int:
	if not is_inside_tree():
		return count
	var room := _foot() - global_position.y - TITLE_HEIGHT - FOOT
	var fits := count
	while fits > LEAST_LISTED and _pile.pile_height(fits, hidden) > room:
		fits -= 1
	return fits


## The cards the window lists: the hand whole, or — more than fit — a run
## of it ([method listed_at]).
func _windowed(listed: Array, hidden: bool) -> Array:
	if listed.size() > _listed_of:
		_below = 0
	_listed_of = listed.size()
	_listed_fit = room_for(listed.size(), hidden)
	_over_full = _listed_fit < listed.size()
	_mark_arrows()
	if not _over_full:
		_below = 0
		return listed
	_below = clampi(_below, 0, listed.size() - _listed_fit)
	return listed_at(listed, _listed_fit, hidden_above())


## [param fits] cards of [param hand] in its own order, the first of them
## the one with [param above] cards before it. Never past either end.
## Pure.
static func listed_at(hand: Array, fits: int, above: int) -> Array:
	var count := hand.size()
	var shown := clampi(fits, 0, count)
	var first := clampi(above, 0, count - shown)
	return hand.slice(first, first + shown)


## The scroll, a card a step: +1 (▼) toward the hand's newest card, -1
## (▲) toward its first. It stops at either end. Nothing when the hand
## fits.
func scroll(steps: int) -> void:
	if not _over_full or steps == 0:
		return
	var to := clampi(_below - steps, 0, _listed_of - _listed_fit)
	if to == _below:
		return
	_below = to
	_relist()   # sduel-2


## Is the hand larger than the window, so that it scrolls?
func is_scrolling() -> bool:
	return _over_full


## How many cards lie off the list above its first row.
func hidden_above() -> int:
	return _listed_of - _listed_fit - _below if _over_full else 0


## How many cards lie off the list below its last row (0 at rest).
func hidden_below() -> int:
	return _below if _over_full else 0


## Which arrows are lit: x is ▲ (1 while cards lie off the list above), y
## is ▼ (1 while cards lie off it below). Neither when the hand fits.
func lit_arrows() -> Vector2i:
	return Vector2i(1 if hidden_above() > 0 else 0, 1 if hidden_below() > 0 else 0)


## `func() -> bool`: true while the hand may not be listed again now — the
## duel screen hands in its [method DuelScreen.thinking] ([ThinkGate]: the
## game is the computer's decision's until it ends, and every row's
## castable mark is asked of the game). Unset elsewhere.
var blocked: Callable = Callable()


## The window moved or the screen changed size: list again when a
## different number of cards fits. NOT WHILE THE COMPUTER THINKS (the bug
## campaign of 2026-12-16, hduel-3): the screen's redraw after the decision
## lists the hand again, where the window stands then.
func _refit() -> void:
	if not is_inside_tree() or _listed_of == 0:
		return
	if blocked.is_valid() and bool(blocked.call()):
		return
	var withheld := _hidden and bar_only_when_hidden
	if room_for(_listed_of, _hidden and not withheld) != _listed_fit:
		populate(_hand, _hidden, _click_cb, _highlight_cb)


## THE WHEEL OVER A FULL WINDOW SCROLLS IT: a notch down is ▼, a notch up
## ▲. Read before the cards under the pointer (each takes the mouse for
## its own clicks), and only with the pointer on this window.
func _input(event: InputEvent) -> void:
	if not _over_full or not (event is InputEventMouseButton) or not event.pressed:
		return
	var wheel := event as InputEventMouseButton
	if wheel.button_index != MOUSE_BUTTON_WHEEL_DOWN and wheel.button_index != MOUSE_BUTTON_WHEEL_UP:
		return
	if not is_visible_in_tree() or not _pointer_is_here(wheel.position):
		return
	get_viewport().set_input_as_handled()
	_scroll_soon(1 if wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)   # sduel-2


## Is the pointer on this window and on nothing lying over it?
func _pointer_is_here(at: Vector2) -> bool:
	if not get_global_rect().has_point(at):
		return false
	var under := get_viewport().gui_get_hovered_control()
	return under == null or under == self or is_ancestor_of(under)


## While there is something to scroll, the title bar's two ends — the
## painted ▲ and ▼ — are the scroll arrows: a control each, over the
## zones that fold a hand that fits, taking the press for a step of the
## list and marked as the pad's hop targets (a hop lands on one and A
## presses it). Put away when the hand fits again.
func _mark_arrows() -> void:
	if _arrows.is_empty():
		if not _over_full:
			return
		for right: bool in [false, true]:
			var arrow := Control.new()
			arrow.name = "ScrollDown" if right else "ScrollUp"
			arrow.mouse_filter = Control.MOUSE_FILTER_STOP
			arrow.gui_input.connect(_on_arrow_input.bind(1 if right else -1))
			arrow.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			arrow.tooltip_text = HINT_DOWN if right else HINT_UP
			arrow.set_anchors_preset(Control.PRESET_RIGHT_WIDE if right else Control.PRESET_LEFT_WIDE)
			arrow.offset_left = -ARROW_ZONE if right else 0.0
			arrow.offset_right = 0.0 if right else ARROW_ZONE
			_title_bg.add_child(arrow)
			_arrows.append(arrow)
	for arrow in _arrows:
		arrow.visible = _over_full
		if _over_full:
			arrow.set_meta(PAD_TARGET, true)
		elif arrow.has_meta(PAD_TARGET):
			arrow.remove_meta(PAD_TARGET)


## A press on a scroll arrow (a mouse button, a finger, the pad's A): one
## step its way.
func _on_arrow_input(event: InputEvent, steps: int) -> void:
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		scroll(steps)


## The scrollbar and the lit arrows, as the list now stands: the bar on
## the frame's right border beside a pile [param pile_height] rows tall,
## its thumb the listed run of the hand; put away, and the arrows left
## unlit, when the hand fits.
func _dress_scroll(pile_height: float) -> void:
	if _over_full and _bar == null:
		_bar = _make_bar()
	if _bar != null:
		_bar.visible = _over_full
		if _over_full:
			_bar.position = Vector2(WIDTH - BORDER, TITLE_HEIGHT)
			_bar.size = Vector2(BAR_WIDTH, pile_height)
			_setting_bar = true
			_bar.max_value = _listed_of
			_bar.page = _listed_fit
			_bar.value = hidden_above()
			_setting_bar = false
	if _over_full and _lights == null:
		_lights = Control.new()
		_lights.name = "ArrowLights"
		_lights.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lights.set_anchors_preset(Control.PRESET_FULL_RECT)
		_lights.draw.connect(_draw_lights)
		_title_bg.add_child(_lights)
	if _lights != null:
		_lights.queue_redraw()


## The bar: Godot's own vertical scrollbar (its thumb drags, a click on
## its track goes a page), eight pixels wide and flat — a dark track, a
## thumb in the 1997 rule's pale stone that lights under the pointer. No
## skin picture: it looks the same with and without one.
func _make_bar() -> VScrollBar:
	var bar := VScrollBar.new()
	bar.name = "ScrollBar"
	bar.custom_minimum_size = Vector2(BAR_WIDTH, 0)
	bar.step = 1.0
	bar.focus_mode = Control.FOCUS_NONE   # Enter and Space stay the duel's
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.05, 0.04, 0.04, 0.9)
	bar.add_theme_stylebox_override("scroll", track)
	bar.add_theme_stylebox_override("scroll_focus", track)
	for state: Array in [["grabber", Color8(207, 209, 209)], ["grabber_highlight", LIT],
			["grabber_pressed", LIT]]:
		var grab := StyleBoxFlat.new()
		grab.bg_color = state[1]
		grab.border_color = Color(0.1, 0.09, 0.08)
		grab.set_border_width_all(1)
		bar.add_theme_stylebox_override(state[0], grab)
	bar.value_changed.connect(_on_bar_moved)
	add_child(bar)
	return bar


## The thumb was dragged, or the track clicked: list from there.
func _on_bar_moved(value: float) -> void:
	if _setting_bar or not _over_full:
		return
	var to := clampi(_listed_of - _listed_fit - int(roundf(value)), 0, _listed_of - _listed_fit)
	if to != _below:
		_below = to
		_relist()   # sduel-2


## A lit arrow over each painted one that has cards its way: ▲ at the
## bar's left end, ▼ at its right ([method lit_arrows]). A dark edge under
## the gold keeps it readable on the speckled bar.
func _draw_lights() -> void:
	var lit := lit_arrows()
	var mid := _title_bg.size.y * 0.5
	for right: bool in [false, true]:
		if (lit.y if right else lit.x) == 0:
			continue
		var x := (_title_bg.size.x - 15.5) if right else 16.0
		var tip := mid + (7.0 if right else -7.0)
		var tail := mid - (7.0 if right else -7.0)
		var back := 5.0 if right else -5.0
		for ink: Array in [[Color(0.1, 0.08, 0.02), 4.0], [LIT, 2.0]]:
			_lights.draw_line(Vector2(x, tail), Vector2(x, tip), ink[0], ink[1])
			_lights.draw_line(Vector2(x - 4.5, tip - back), Vector2(x, tip), ink[0], ink[1])
			_lights.draw_line(Vector2(x + 4.5, tip - back), Vector2(x, tip), ink[0], ink[1])


# --- the smoothness campaign of 2026-12-16 (sduel-2): a step of the scroll ---
# A step of the long hand's scroll listed the hand again from scratch: every
# listed row built anew and every listed card's castable mark asked of the
# game again, 13 ms a wheel notch with fifteen listed (40-50 ms on a Deck or a
# Quest), and a flick of three notches three times over in one frame. Now
# the rows of the cards still listed are kept ([method CardPile.populate]),
# the marks are the ones the last redraw asked for — the game has not moved
# between a redraw and a scroll; one that did is drawn again at the end of
# its frame — and the wheel's notches in one frame are listed once.

## The castable marks the window last listed with (card -> highlight): the
## last redraw's, and those of the cards a scroll has listed since.
var _marks: Dictionary = {}
## Is the window listed again from another place in the same hand?
var _reuse_marks := false
## The wheel's listing is asked for at the end of the frame.
var _relist_queued := false


## The marks of the cards just listed, kept; a redraw's listing starts
## them afresh.
func _keep_marks() -> void:
	if not _reuse_marks:
		_marks = {}
	var cards := _pile.shown_cards()
	var lights := _pile.shown_highlights()
	if lights.size() != cards.size():
		return
	for at in cards.size():
		_marks[cards[at]] = lights[at]


## The same hand listed again from another place in it: the marks are the
## last listing's, asked again only of a card new to the list.
func _relist() -> void:
	_reuse_marks = true
	populate(_hand, _hidden, _click_cb, _highlight_cb)
	_reuse_marks = false


## A notch of the wheel: the step now ([method hidden_above] and
## [method hidden_below] read it at once), the listing at the end of the
## frame, once for every notch in it.
func _scroll_soon(steps: int) -> void:
	if not _over_full or steps == 0:
		return
	var to := clampi(_below - steps, 0, _listed_of - _listed_fit)
	if to == _below:
		return
	_below = to
	if not _relist_queued:
		_relist_queued = true
		_relist_now.call_deferred()


## The wheel's listing. Not while the computer thinks ([member blocked]):
## the redraw after its decision lists the hand where the scroll left it.
func _relist_now() -> void:
	_relist_queued = false
	if not is_inside_tree() or _listed_of == 0:
		return
	if blocked.is_valid() and bool(blocked.call()):
		return
	_relist()
# --- end the smoothness campaign of 2026-12-16 (sduel-2) ---



# --- the upright table (campaign 2026-12-18, oport) ---
## The window's rows [param pitch] apart: [constant CardPile.OVERLAP] at a
## desk, taller for a finger on the upright table ([UprightTable]). The
## window lists its hand again at the new pitch.
func set_row_pitch(pitch: float) -> void:
	if is_equal_approx(_pile.row_pitch, pitch):
		return
	_pile.row_pitch = pitch
	_pile._built_key = []
	if is_inside_tree() and (not _hand.is_empty() or _listed_of > 0):
		_relist()


## The window's row pitch now.
func row_pitch() -> float:
	return _pile.row_pitch
# --- end the upright table ---
