class_name CardView
extends Control
## `[QoL]` CARD VIEW — how large the card on show is, everywhere the game
## shows one beside a list or a table (GitHub issue #32, points 7 and 10;
## the owner, 2026-12-28: *"The big card should be the default. But in
## settings lets have the in-game card view - one size (as now big
## card)/dynamic - the resize option"*).
##
## `One size`, the default, is each screen as it always was. `Dynamic` lets
## the large card grow into the room its screen has to spare, never smaller
## than its one size and never larger than [constant MOST] of the duel's
## 300 × 428: on a squarish screen (a fold phone, a tablet) the duel and
## the Deck Builder have that room, and the adventure's panes have it on
## any screen. A screen reads the setting as it is laid out.
##
## The node itself is the seat of such a card in a pane of the adventure:
## a holder as large as the card in it, which works its size out from the
## window less everything else the pane holds.

const SETTING := "card_view"
const ONE_SIZE := "one"
const DYNAMIC := "dynamic"
## In the order Options lists them.
const CHOICES: Array[String] = [ONE_SIZE, DYNAMIC]
## The largest a Dynamic card grows, of [constant CardPreview.SIZE]: about
## 400 points wide.
const MOST := 1.35
## The duel's column is taken from the table beside it: never more than
## this share of the screen's width.
const DUEL_SHARE := 0.3
## Room for less than this much more is no room: a card a hair over its size
## has softer letters and nothing to show for it.
const LEAST_GAIN := 1.05
## Kept clear between a pane and the window's edges, each side.
const EDGE := 16.0

var _pane: Control
var _card: CardPreview
var _least := 1.0
## Room the pane keeps under the card for its words ([CardShopPane]'s "You
## own 3"): a Dynamic card leaves it.
var below := 0.0


## The seat of [param card] in [param pane], [param least] of the
## Showcase's size at one size.
func _init(pane: Control = null, card: CardPreview = null, least := 1.0) -> void:
	name = "LargeHolder"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pane = pane
	_card = card
	_least = least
	if card != null:
		add_child(card)
		_grow_to(least)


func _ready() -> void:
	if _pane == null or not dynamic():
		return
	# The rest of the pane is built after this seat, and its words may
	# change with the choice: worked out again whenever either moves.
	_pane.minimum_size_changed.connect(refit)
	get_viewport().size_changed.connect(refit)
	refit.call_deferred()


func _exit_tree() -> void:
	var window := get_viewport()
	if window != null and window.size_changed.is_connected(refit):
		window.size_changed.disconnect(refit)


## The card's one size changed to [param least]: its pane has grown
## ([method CardTradePane.fit]).
func set_least(least: float) -> void:
	_least = least
	_grow_to(least)
	if is_node_ready() and dynamic():
		refit.call_deferred()


## The card as large as the pane can stand in the window.
func refit() -> void:
	if not is_inside_tree() or not is_instance_valid(_pane) or not is_instance_valid(_card):
		return
	var others := _pane.get_combined_minimum_size().x - custom_minimum_size.x
	var frame := _pane.get_theme_stylebox("panel").get_minimum_size().y \
		if _pane.has_theme_stylebox("panel") else 0.0
	var room := get_viewport_rect().size - Vector2(2.0 * EDGE + others, 2.0 * EDGE + frame + below)
	_grow_to(grown(_least, room))


func _grow_to(factor: float) -> void:
	if is_equal_approx(_card.scale.x, factor) and custom_minimum_size != Vector2.ZERO:
		return
	_card.scale = Vector2(factor, factor)
	custom_minimum_size = CardPreview.SIZE * factor


static func dynamic() -> bool:
	return String(Settings.get_value(SETTING, ONE_SIZE)) == DYNAMIC


## A card's size in [param room], of [constant CardPreview.SIZE]: [param
## least] at one size; Dynamic, as large as the room lets it.
static func grown(least: float, room: Vector2) -> float:
	if not dynamic():
		return least
	var fit := minf(minf(room.x / CardPreview.SIZE.x, room.y / CardPreview.SIZE.y), MOST)
	return fit if fit >= least * LEAST_GAIN else least


## The cap of a screen that works its card's size out itself: [param one]
## at one size.
static func most(one: float) -> float:
	return maxf(one, MOST) if dynamic() else one
