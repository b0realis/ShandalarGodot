class_name ProfileStrip
extends Button
## [QoL] THE PLAYER ON THE TITLE (the owner, 2026-12-18: "a new player input
## menu just above the set icons at the game's main menu"): one button,
## "Player: <emblem> <name>" — or "Player: Guest" — that opens the Players
## window ([PlayersWindow]). In the group [constant GROUP], so a layout that
## re-seats the title (the upright one) can find it and seat it above the
## set badges.
##
## ENOUGH INK FOR A CARD OR A BOOSTER (the owner, 2026-12-22: "A hint when
## you can afford a reveal or booster"): while the player's wells pay for one
## ([method ArcaneInk.affords]) a small full well of their deepest ink stands
## after the name, and the tooltip says what it is for.

const GROUP := &"title_profile_strip"
const GUEST := "Guest"
const HEIGHT := 34.0
## The button's most width: a name wider than that is cut with an ellipsis
## (bug campaign 2026-12-22, bui-7: 24 wide letters made it 516 wide, wider
## than a tall upright canvas of 480).
const MOST_WIDTH := 440.0

const TIP := "Choose who is playing, add players and see each player's record."
const TIP_CARD := "Enough ink to reveal a card: open Inkwells… in here."
const TIP_BOOSTER := "Enough ink for a booster: open Inkwells… in here."
const WELL := Vector2(20, 24)

var _emblem: ProfileEmblem
var _name: Label
var _well: InkDrawing.Well


func _init() -> void:
	name = "ProfileStrip"
	add_to_group(GROUP)
	var style := UiChrome.menu_button("", Vector2(0, HEIGHT), 17)
	for key in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		add_theme_stylebox_override(key, style.get_theme_stylebox(key))
	style.free()
	tooltip_text = TIP
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 12
	row.offset_right = -12
	add_child(row)
	row.add_child(_ink("Player:"))
	_emblem = ProfileEmblem.make("", 20.0)
	row.add_child(_emblem)
	_name = _ink(GUEST)
	row.add_child(_name)
	_well = InkDrawing.Well.new("R", 1.0)
	_well.name = "InkHint"
	_well.custom_minimum_size = WELL
	_well.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_well)
	pressed.connect(open_players)
	refresh()


## Show the player playing now ([method PlayerProfiles.active]).
func refresh() -> void:
	var player := PlayerProfiles.active()
	_name.text = GUEST if player.is_empty() else String(player["name"])
	_emblem.wear(player)
	var id := String(player.get("id", ""))
	var pays := ArcaneInk.affords(id)
	_well.visible = pays != ""
	tooltip_text = TIP
	if pays != "":
		tooltip_text = TIP + "\n" + (TIP_BOOSTER if pays == ArcaneInk.AFFORDS_BOOSTER else TIP_CARD)
		var ink := ArcaneInk.ink_of(id)
		var deepest := ArcaneInk.COLORS[0]
		for color in ArcaneInk.COLORS:
			if int(ink[color]) > int(ink[deepest]): deepest = color
		_well.letter = deepest
		_well.queue_redraw()
	var font: Font = _name.get_theme_font("font")
	var words := 0.0
	if font != null:
		words = font.get_string_size("Player: " + _name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var wanted := words + 20.0 + 6.0 * 2 + 24.0 + 4.0 + (WELL.x + 6.0 if pays != "" else 0.0)
	var cut := wanted > MOST_WIDTH
	_name.clip_text = cut
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if cut else TextServer.OVERRUN_NO_TRIMMING
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL if cut else Control.SIZE_FILL
	custom_minimum_size = Vector2(minf(wanted, MOST_WIDTH), HEIGHT)


## The Players window over the screen this strip is on; the strip follows
## whatever was chosen there.
func open_players() -> PlayersWindow:
	var host: Node = get_tree().current_scene
	if host == null or not host.is_ancestor_of(self):
		host = self
		while host.get_parent() is Control: host = host.get_parent()
	# The ring comes back here when the window closes (bug campaign
	# 2026-12-22, bui-2: it was nobody's, and the title's keys were dead).
	var viewport := get_viewport()
	var before := viewport.gui_get_focus_owner()
	var hidden := before != null and not before.has_focus(true)
	var window := PlayersWindow.open(host)
	window.changed.connect(refresh)
	# The Inkwells open from there: ink spent, the well after the name may go.
	window.tree_exited.connect(_window_gone)
	window.tree_exited.connect(PlayersWindow.ring_back.bind(viewport, weakref(before) if before != null else null, hidden))
	return window


func _window_gone() -> void:
	if is_inside_tree(): refresh()


static func _ink(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", UiChrome.INK)
	var font := GameSkin.font("font_body")
	if font != null: label.add_theme_font_override("font", font)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_FILL
	return label
