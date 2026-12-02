class_name CardPackBadges
extends GridContainer
## Compact numbered pack buttons below the title's original set strip.
## Five per line keeps future packs out of the main menu column. [QoL]

signal pack_clicked(id: String)

# Match the compact set plaque; a square pack button used to stretch the
# entire bottom-left strip to 72 px tall.
const SIZE := Vector2(72, 38)
const COLUMNS := 5


func _ready() -> void:
	columns = COLUMNS
	add_theme_constant_override("h_separation", 6)
	add_theme_constant_override("v_separation", 6)
	rebuild()
	CardPacks.changed.connect(_on_pack_changed)
	CardPacks.rescanned.connect(rebuild)


## THE BADGES STAY PUT (bug campaign 2026-12-02): a switch from a badge's
## notice freed every badge, the one that opened the notice too, so the
## notice's ring had nowhere to go back to and a pad's D-pad and the arrows
## did nothing until Tab or the mouse. The same packs only have their dot
## and tooltip redressed; a different row is built anew, and a badge that
## held the ring gives it to its namesake.
func rebuild() -> void:
	var ids := CardPacks.available_ids()
	if _same_row(ids):
		for i in ids.size():
			_dress(get_child(i) as Button, ids[i])
		return
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var ring := ""
	var ring_hidden := true
	if focused != null and focused.get_parent() == self:
		ring = String(focused.name)
		ring_hidden = not focused.has_focus(true)
	for child in get_children():
		child.free()
	for id in ids:
		add_child(_badge(id))
	# Keep the row alive for a later Rescan, but reserve no gap/height when
	# no ZIPs are present. Disabled-but-present packs still have a grey dot.
	visible = get_child_count() > 0
	var again := get_node_or_null(NodePath(ring)) as Control if ring != "" else null
	if again != null and again.is_visible_in_tree():
		again.grab_focus(ring_hidden)


## Whether the row already holds a badge for each of [param ids], in order,
## with the words it would have now.
func _same_row(ids: Array[String]) -> bool:
	if get_child_count() != ids.size() or ids.is_empty():
		return false
	for i in ids.size():
		var button := get_child(i) as Button
		if button == null or button.name != _badge_name(ids[i]) \
				or button.text != _badge_text(ids[i]):
			return false
	return true


static func _badge_name(id: String) -> String:
	return "Pack" + id.trim_prefix("pack-")


static func _badge_text(id: String) -> String:
	return String(CardPacks.info(id).get("badge", "1-tDotP" if id == CardPacks.ID else id))


func _badge(id: String) -> Button:
	var button := UiChrome.menu_button(_badge_text(id), SIZE, 14, 0.04)
	button.name = _badge_name(id)
	button.custom_minimum_size = SIZE
	button.size = SIZE
	button.pressed.connect(pack_clicked.emit.bind(id))

	var dot := ColorRect.new()
	dot.name = "Status"
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.custom_minimum_size = Vector2(8, 8)
	dot.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	dot.position = Vector2(-11, 3)
	button.add_child(dot)
	_dress(button, id)
	return button


## The badge's tooltip and status dot as the pack stands now.
func _dress(button: Button, id: String) -> void:
	var info := CardPacks.info(id)
	button.tooltip_text = "%s — %s (%s)" % [CardPacks.label_for(id),
		String(info.get("name", id)),
		"enabled" if CardPacks.is_enabled(id) else "disabled"]
	var dot := button.get_node_or_null("Status") as ColorRect
	if dot != null:
		dot.color = Color("54b86a") if CardPacks.is_enabled(id) else Color("77736b")


func _on_pack_changed(_id: String, _enabled: bool) -> void:
	rebuild()
