class_name DuelRecordView
extends VBoxContainer
## [QoL] THE PLAYER RECORD, SHOWN ([DuelRecordBook]): the 1997 line
## "Player record: 41/23/2 (62%)" over the streaks, the last ten duels and
## three columns — the opponents (the computer by level, the people met,
## the adventure's foes), the ways to play (and the rules), and the decks.
## Plain letters on the screen's own ground, no shadow behind them; each
## column in a faint well. PHASE 1 (campaign 2026-12-18): the page the
## options' pictures show; where it lives is the owner's pick.

signal clear_asked

const LIGHT := Color("f0e7d6")
const DIM := Color("b4a894")
const GOLD := Color8(232, 190, 110)
const WIN := Color("8fca72")
const LOSS := Color("d77a68")
const DRAW := Color("b9b2a6")
## How many duels the row of the last ones shows.
const LAST_SHOWN := 10
## Rows a table shows before "+N more".
const FOES_SHOWN := 5
const DECKS_SHOWN := 9

var book: Dictionary = {}
## Inside a pane (the glass of the Hall of Fame): the headings in the title
## face, gold; on a screen of its own, the body face, light.
var framed := false
## The Clear record button, when shown.
var clear_button: Button
var show_clear := true
## On a narrow (upright) page: the headline over its count, the three
## columns one under another, the note over Clear record, which is a
## finger tall (the bug-fix campaign of 2026-12-18, hprof-2).
var narrow := false
const NARROW_BUTTON := 48.0
## The adventure's pane look, for a view [member framed] in its glass.
const PANE_STYLE := "res://game/adventure/world/pane_style.gd"


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	if book.is_empty(): book = DuelRecordBook.blank()
	var total: Array = book["total"]
	var head: BoxContainer = _box(narrow)
	add_child(head)
	var headline := _label(DuelRecordBook.headline(book), 26, GOLD if framed else LIGHT, framed)
	headline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(headline)
	var played := DuelRecordBook.finished(total)
	var about := duels_words(played)
	var since := DuelRecordBook.date_words(String(book.get("since", "")))
	if since == "": since = String(book.get("since", ""))
	if since != "": about += " since %s" % since
	if int(total[DuelRecordBook.LEFT]) > 0: about += " · %d left unfinished" % int(total[DuelRecordBook.LEFT])
	var about_label := _label(about, 16, DIM)
	about_label.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(about_label)
	var streak := _label(DuelRecordBook.streak_words(book), 16, LIGHT)
	add_child(streak)
	if narrow:
		for label in [about_label, streak]:
			(label as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			(label as Label).custom_minimum_size.x = 200
	add_child(_last_row())
	var columns: BoxContainer = _box(narrow)
	columns.add_theme_constant_override("separation", 12)
	add_child(columns)
	columns.add_child(_column("Opponents", [
		["The computer", _levels()],
		["People", DuelRecordBook.rows(book, "person", FOES_SHOWN)],
		["In Shandalar", DuelRecordBook.rows(book, "foe", FOES_SHOWN)]]))
	columns.add_child(_column("Ways to play", [
		["", _kinds()],
		["Rules", DuelRecordBook.rows(book, "rules", 4)]], _match_words()))
	columns.add_child(_column("Decks", [["", DuelRecordBook.rows(book, "deck", DECKS_SHOWN)]]))
	var room := Control.new()
	room.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(room)
	var foot: BoxContainer = _box(narrow)
	foot.add_theme_constant_override("separation", 12)
	add_child(foot)
	var note := _label(_note_words(), 14, DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if narrow: note.custom_minimum_size.x = 200
	foot.add_child(note)
	if show_clear:
		# The glass's own button, its script loaded here: named, it would
		# compile the duel's screens with the title (hwhole-1).
		clear_button = (load(PANE_STYLE) as GDScript).call("button", "Clear record", "", 1.0, 17) if framed \
			else UiChrome.menu_button("Clear record", Vector2(160, NARROW_BUTTON if narrow else 36.0), 17)
		if narrow: clear_button.size_flags_horizontal = Control.SIZE_SHRINK_END
		clear_button.name = "ClearRecord"
		clear_button.pressed.connect(func() -> void: clear_asked.emit())
		foot.add_child(clear_button)


## "0 duels", "1 duel", "66 duels" (bug campaign 2026-12-22: a first duel
## read "1 duels since …").
static func duels_words(played: int) -> String:
	return "1 duel" if played == 1 else "%d duels" % played


func _note_words() -> String:
	var said := "LAN, Test hands and Try out duels never count. A duel left unfinished is not a loss."
	if int(book.get("seeded", 0)) > 0:
		said += " %d older duel%s counted from the recordings." % [int(book["seeded"]),
			" was" if int(book["seeded"]) == 1 else "s were"]
	return said


func _match_words() -> String:
	var matches: Array = book.get("matches", [0, 0, 0])
	if int(matches[0]) + int(matches[1]) + int(matches[2]) == 0: return ""
	var said := "Matches won %d, lost %d" % [int(matches[0]), int(matches[1])]
	if int(matches[2]) > 0: said += ", tied %d" % int(matches[2])
	return said


## The computer's rows in Magic Battle's order, levels never met left out.
func _levels() -> Array:
	var out: Array = []
	var source: Dictionary = book["by"].get("level", {})
	for level in DuelRecordBook.LEVELS:
		if source.has(level): out.append([level, source[level]])
	return out


func _kinds() -> Array:
	var out: Array = []
	var source: Dictionary = book["by"].get("kind", {})
	for pair in DuelRecordBook.KINDS:
		if source.has(pair[0]): out.append([pair[1], source[pair[0]]])
	return out


## The last duels as chips, newest on the left: W, L, D or a dash for one
## left unfinished; each says on its tooltip when, whom and how.
func _last_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var said := _label("Last %d:" % LAST_SHOWN, 16, LIGHT)
	said.custom_minimum_size.x = 76
	row.add_child(said)
	var last: Array = book.get("last", [])
	for i in mini(LAST_SHOWN, last.size()):
		row.add_child(_chip(last[i]))
	if last.is_empty():
		row.add_child(_label("no duel yet", 16, DIM))
	return row


func _chip(duel: Dictionary) -> Control:
	var result := String(duel.get("result", ""))
	var fill: Color = {"won": WIN, "lost": LOSS, "drawn": DRAW}.get(result, Color(DRAW, 0.35))
	var chip := PanelContainer.new()
	var face := StyleBoxFlat.new()
	face.bg_color = fill
	face.set_corner_radius_all(5)
	face.content_margin_left = 0
	face.content_margin_right = 0
	chip.add_theme_stylebox_override("panel", face)
	chip.custom_minimum_size = Vector2(28, 26)
	var letter := _label({"won": "W", "lost": "L", "drawn": "D"}.get(result, "–"), 16, Color("1c1712"))
	letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chip.add_child(letter)
	var whom := String(duel.get("them", ""))
	if String(duel.get("level", "")) != "": whom += " (%s)" % String(duel["level"])
	# The day on the player's own clock, as the games' list says it (bug
	# campaign 2026-12-22: this was the file's own UTC time, as written).
	var parts := [DuelRecordBook.date_words(String(duel.get("at", ""))), whom,
		DuelRecordBook.kind_words(String(duel.get("kind", ""))), result if result != "left" else "left unfinished"]
	chip.tooltip_text = " · ".join(PackedStringArray(parts.filter(func(s: String) -> bool: return s != "")))
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	return chip


## A column: its heading, then each part `[sub-heading, rows]` — a table of
## name, record and share won; [param tail] a line under them.
func _column(heading: String, parts: Array, tail := "") -> Control:
	var well := PanelContainer.new()
	var face := StyleBoxFlat.new()
	face.bg_color = Color(0, 0, 0, 0.42)
	face.border_color = Color(GOLD, 0.3)
	face.set_border_width_all(1)
	face.set_corner_radius_all(6)
	face.set_content_margin_all(10)
	well.add_theme_stylebox_override("panel", face)
	well.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	well.add_child(column)
	column.add_child(_label(heading, 20, GOLD if framed else LIGHT, framed))
	for part in parts:
		var rows: Array = part[1]
		if rows.is_empty(): continue
		if String(part[0]) != "":
			var sub := _label(String(part[0]), 15, DIM)
			column.add_child(sub)
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 1)
		column.add_child(grid)
		for row in rows:
			var name_label := _label(String(row[0]), 15, LIGHT)
			name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			name_label.custom_minimum_size.x = 60
			name_label.clip_text = true
			grid.add_child(name_label)
			var counts: Array = row[1]
			var record := _label("%d/%d/%d" % [int(counts[0]), int(counts[1]), int(counts[2])], 15, LIGHT)
			record.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			grid.add_child(record)
			var share := _label("%d%%" % DuelRecordBook.percent(counts), 15, DIM)
			share.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			share.custom_minimum_size.x = 44
			grid.add_child(share)
		column.add_child(_gap(6))
	if tail != "":
		column.add_child(_label(tail, 15, LIGHT))
	return well


## A column of [param vertical], else a row.
static func _box(vertical: bool) -> BoxContainer:
	if vertical: return VBoxContainer.new()
	return HBoxContainer.new()


static func _gap(height: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	return gap


## Plain lettering — no shadow, no outline (no doubled text): the body face,
## or the 1997 title face for a pane's headings.
static func _label(text: String, size: int, color: Color, title_face := false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	var font := GameSkin.font("font_title" if title_face else "font_body")
	if font != null: label.add_theme_font_override("font", font)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
