class_name ProfileSeatButton
extends Button
## [QoL] THE PLAYER BESIDE A NAME FIELD (the owner, 2026-12-18: "in Magic
## Battle and in Gauntlet, where the player inputs his name, we will add
## additional option to just pre-fill this with the player profile name …
## But still, we will keep the functionality to just also enter random or
## whatever name the player wishes, just for some quick anonymous games
## that are not tracked"). A small button in the field's own row: it wears
## the emblem of the player whose name the field holds — the seat is that
## player's, and its duels count for them ([DuelRecordBook]) — or a plain
## figure for a guest. Pressed, it lists the players; one picked writes its
## name in the field. Any other name typed is a guest's, not counted; a
## short note under the row says which.

## A player was picked, or the guest.
signal picked(id: String)

const GUEST_ITEM := "Play as a guest"
## The two everyday notes under a seat's name: one line each ([method _say]).
const GUEST_NOTE := "A guest: not counted."
const COUNTED_NOTE := "Counted for %s."
const NONE_YET := "No players yet: add them with Player on the title screen."
## A player's name longer than the field takes, where the field has no
## rule of its own to say why ([member name_rule]).
const TOO_LONG := "%s is too long for this seat: up to %d letters."
const SIDE := 38.0
## The list's letters and row gap on an upright canvas: the upright Magic
## Battle's own lists' (its `UPRIGHT_LIST_FONT` and `UPRIGHT_LIST_GAP`,
## not named here so the title's compile does not take that screen in).
const UPRIGHT_LIST_FONT := 20
const UPRIGHT_LIST_GAP := 16

var field: LineEdit
## The note under the row, or null.
var note: Label
## The seat's words ("Seat 1") and its number, for the same player twice.
var seat_words := ""
var seat_index := 0
## The other seat's button, when there is one ([method same_player]).
var partner: ProfileSeatButton
## The name a guest's seat takes back ("Play as a guest").
var guest_name := Callable()
## Whether the seat is a person's (a computer's seat has no player).
var person := true
## A name that cannot be used here, and why ("" for any): a field's own
## rule for its names (the LAN lobby's, until LAN duels left the players'
## records on 2026-12-20).
var name_rule := Callable()
var _emblem: ProfileEmblem
var _menu: PopupMenu
var _seen := "\u0000"


## THE ROW for [param field]: the field (as it is, growing), this button
## beside it, and the note under both. The row is a VBoxContainer; its
## button is its meta `profile_button`.
static func row_for(name_field: LineEdit, words := "", index := 0, guest := Callable()) -> VBoxContainer:
	var row := VBoxContainer.new()
	row.name = "NameRow"
	row.add_theme_constant_override("separation", 2)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	row.add_child(line)
	name_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name_field)
	var button := beside(name_field, words, index, guest)
	line.add_child(button)
	var said := Label.new()
	said.name = "PlayerNote"
	said.add_theme_font_size_override("font_size", 13)
	said.add_theme_color_override("font_color", UiChrome.INK)
	var font := GameSkin.font("font_body")
	if font != null: said.add_theme_font_override("font", font)
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	said.mouse_filter = Control.MOUSE_FILTER_PASS   # its tooltip, the whole note
	row.add_child(said)
	button.note = said
	row.set_meta(&"profile_button", button)
	button.refresh()
	return row


## Just the button, for a row that is already there.
static func beside(name_field: LineEdit, words := "", index := 0, guest := Callable()) -> ProfileSeatButton:
	var button := ProfileSeatButton.new()
	button.field = name_field
	button.seat_words = words
	button.seat_index = index
	button.guest_name = guest
	return button


func _init() -> void:
	name = "PlayerButton"
	custom_minimum_size = Vector2(SIDE, SIDE)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tooltip_text = "Play as one of the players, counted in their record, or as a guest."
	var look := UiChrome.menu_button("", Vector2(SIDE, SIDE), 15)
	for key in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		add_theme_stylebox_override(key, look.get_theme_stylebox(key))
	look.free()
	_emblem = ProfileEmblem.make("", 24.0)
	_emblem.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_emblem)
	_menu = PopupMenu.new()
	_menu.name = "Players"
	add_child(_menu)
	_menu.id_pressed.connect(_on_menu)
	pressed.connect(open_menu)


func _ready() -> void:
	if field != null:
		field.text_changed.connect(func(_value: String) -> void: refresh())
	refresh()


## A name set by the screen itself (a remembered name, the dice) is seen
## the next frame.
func _process(_delta: float) -> void:
	if field != null and field.text != _seen: refresh()


## The player whose name the field holds, or {} — none for a computer's seat.
func linked() -> Dictionary:
	if field == null or not person: return {}
	return PlayerProfiles.by_name(field.text)


## The emblem and the note for the name the field holds now.
func refresh() -> void:
	_seen = field.text if field != null else ""
	var player := linked()
	_emblem.wear(player)
	visible = person
	if partner != null and partner.is_inside_tree() and partner != self: partner._tell()
	_tell()


func _tell() -> void:
	if note == null: return
	note.visible = person and PlayerProfiles.count() > 0
	var words := note_words()
	var player := linked()
	_say(words, words == GUEST_NOTE or (not player.is_empty() and words == COUNTED_NOTE % String(player["name"])))


## THE NOTE'S WORDS, the two everyday ones on ONE LINE (bug campaign
## 2026-12-22, bui-9): the note wrapped, so "Counted for <24 wide letters>."
## stood on three lines and the seat's dice — which roll a guest's name —
## took two of them back, moving every row under the name (what Magic
## Battle's dice were to stop doing, fdice 2026-12-21). [param one_line]:
## cut with an ellipsis, never wrapped; the whole note is its tooltip. A
## refusal (the same player twice, a name too long for the seat) still
## wraps: it is to be read whole.
func _say(words: String, one_line: bool) -> void:
	note.autowrap_mode = TextServer.AUTOWRAP_OFF if one_line else TextServer.AUTOWRAP_WORD_SMART
	note.clip_text = one_line
	note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if one_line else TextServer.OVERRUN_NO_TRIMMING
	note.text = words
	note.tooltip_text = words


## The note under the row: whose record the seat counts for, or why not.
func note_words() -> String:
	var player := linked()
	if player.is_empty(): return GUEST_NOTE
	var refusal := same_player()
	if refusal != "": return refusal
	if name_rule.is_valid():
		var why: String = name_rule.call(String(player["name"]))
		if why != "": return why
	return COUNTED_NOTE % String(player["name"])


## "Alice is already in Seat 1." when the other seat holds the same player
## and comes first; "" otherwise.
func same_player() -> String:
	var player := linked()
	if player.is_empty() or partner == null or partner.seat_index >= seat_index: return ""
	if String(partner.linked().get("id", "")) != String(player["id"]): return ""
	return "%s is already in %s." % [String(player["name"]), partner.seat_words]


## The seat is a person's ([param on]) or the computer's: the button and
## the note only for a person.
func seat_is_person(on: bool) -> void:
	person = on
	refresh()


## Write the player playing now in the field — the first seat's, as a
## screen opens with one chosen ([method PlayerProfiles.active]) — unless
## the other seat holds them already: a hotseat pair remembered the other
## way round stays as it was (the bug-fix campaign of 2026-12-18, hprof-5).
func prefill_active() -> bool:
	var player := PlayerProfiles.active()
	if player.is_empty() or field == null or not person: return false
	if partner != null and partner != self and String(partner.linked().get("id", "")) == String(player["id"]):
		return false
	field.text = String(player["name"])
	refresh()
	return true


func open_menu() -> void:
	_menu.clear()
	var players := PlayerProfiles.all()
	var current := String(linked().get("id", ""))
	for i in players.size():
		_menu.add_icon_check_item(ProfileEmblem.icon_of(players[i]), String(players[i]["name"]), i)
		_menu.set_item_checked(i, String(players[i]["id"]) == current)
		_menu.set_item_metadata(i, String(players[i]["id"]))
	if players.is_empty():
		_menu.add_item(NONE_YET, 1000)
		_menu.set_item_disabled(0, true)
	_menu.add_separator()
	_menu.add_item(GUEST_ITEM, 2000)
	var font := GameSkin.font("font_body")
	if font != null: _menu.add_theme_font_override("font", font)
	# UPRIGHT, finger rows as the upright Magic Battle's other lists have
	# them (hupright-1); sideways as it was.
	var upright := UprightMode.is_upright_canvas(get_window())
	_menu.add_theme_font_size_override("font_size", UPRIGHT_LIST_FONT if upright else 16)
	if upright: _menu.add_theme_constant_override("v_separation", UPRIGHT_LIST_GAP)
	else: _menu.remove_theme_constant_override("v_separation")
	_menu.reset_size()
	var at := get_screen_position() + Vector2(0, size.y)
	_menu.popup(Rect2i(Vector2i(at), Vector2i.ZERO))


func _on_menu(id: int) -> void:
	if id == 2000:
		pick("")
		return
	var index := _menu.get_item_index(id)
	if index >= 0: pick(String(_menu.get_item_metadata(index)))


## Seat the player [param id] here ("" a guest: the seat's own name back).
## A name longer than the field takes is never cut into another name (a
## guest's): the field stays as it was and the note says why (the LAN
## table's 20 letters against a player's 24; hprof-8).
func pick(id: String) -> void:
	if field == null: return
	var player := PlayerProfiles.by_id(id)
	if player.is_empty():
		if not linked().is_empty():
			field.text = String(guest_name.call()) if guest_name.is_valid() else ""
	elif field.max_length > 0 and String(player["name"]).length() > field.max_length:
		if note != null:
			var why: String = name_rule.call(String(player["name"])) if name_rule.is_valid() else ""
			_say(why if why != "" else TOO_LONG % [String(player["name"]), field.max_length], false)
			note.visible = true
		return
	else:
		field.text = String(player["name"])
	field.text_changed.emit(field.text)
	refresh()
	picked.emit(String(player.get("id", "")))


## Why seats [param names] (each a person's when [param persons] says so)
## cannot all play: the same player in two seats ("" when they can). With
## the players switched off every seat is a guest's ([method
## PlayerProfiles.enabled]): never refused.
static func same_player_refusal(names: Array, persons: Array) -> String:
	if not PlayerProfiles.enabled(): return ""
	var first := PlayerProfiles.by_name(String(names[0])) if bool(persons[0]) else {}
	var second := PlayerProfiles.by_name(String(names[1])) if bool(persons[1]) else {}
	if first.is_empty() or second.is_empty() or String(first["id"]) != String(second["id"]): return ""
	return "%s is already in Seat 1. Each player plays one seat." % String(first["name"])
