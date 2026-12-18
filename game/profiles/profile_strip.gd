class_name ProfileStrip
extends Button
## [QoL] THE PLAYER ON THE TITLE (the owner, 2026-12-18: "a new player input
## menu just above the set icons at the game's main menu"): one button,
## "Player: <emblem> <name>" — or "Player: Guest" — that opens the Players
## window ([PlayersWindow]). In the group [constant GROUP], so a layout that
## re-seats the title (the upright one) can find it and seat it above the
## set badges.

const GROUP := &"title_profile_strip"
const GUEST := "Guest"
const HEIGHT := 34.0

var _emblem: ProfileEmblem
var _name: Label


func _init() -> void:
	name = "ProfileStrip"
	add_to_group(GROUP)
	var style := UiChrome.menu_button("", Vector2(0, HEIGHT), 17)
	for key in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		add_theme_stylebox_override(key, style.get_theme_stylebox(key))
	style.free()
	tooltip_text = "Choose who is playing, add players and see each player's record."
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
	pressed.connect(open_players)
	refresh()


## Show the player playing now ([method PlayerProfiles.active]).
func refresh() -> void:
	var player := PlayerProfiles.active()
	_name.text = GUEST if player.is_empty() else String(player["name"])
	_emblem.letter = "" if player.is_empty() else String(player["emblem"])
	var font: Font = _name.get_theme_font("font")
	var words := 0.0
	if font != null:
		words = font.get_string_size("Player: " + _name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	custom_minimum_size = Vector2(words + 20.0 + 6.0 * 2 + 24.0 + 4.0, HEIGHT)


## The Players window over the screen this strip is on; the strip follows
## whatever was chosen there.
func open_players() -> PlayersWindow:
	var host: Node = get_tree().current_scene
	if host == null or not host.is_ancestor_of(self):
		host = self
		while host.get_parent() is Control: host = host.get_parent()
	var window := PlayersWindow.open(host)
	window.changed.connect(refresh)
	return window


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
