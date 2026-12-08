extends GutTest
## IDENTICAL ACTIVATIONS IN A ROW ARE ONE ENTRY (issue #23, the owner's pick
## D, 2026-12-08). A creature pumped six times put six whole cards on the
## Spell Chain. Now a run of the same ability of the same card, by the same
## player, aimed alike and with the same X, stands as ONE entry — its
## newest object — marked "×N" on its card's name bar; the title band still
## counts every object, and the mark counts down as the run resolves.

var screen: DuelScreen
var _next_id := 96400
var _next_item := 7100
const SCREEN := Vector2(1280, 800)
const PUMP := "Ilse activates Shivan Dragon: {R}: This creature gets +1/+0 until end of turn."


func before_each() -> void:
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	screen.size = SCREEN
	await get_tree().process_frame
	await get_tree().process_frame


func after_each() -> void:
	await get_tree().process_frame


func _card(card_name: String, controller := 0) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), _next_id, controller)
	_next_id += 1
	screen.game._instances[inst.id] = inst
	return inst


func _item(kind: int, card: CardInstance, description: String, controller := 0) -> StackItem:
	var item := StackItem.new()
	item.id = _next_item
	_next_item += 1
	item.kind = kind
	item.controller = controller
	item.card = card
	item.description = description
	screen.game.stack.append(item)
	return item


func _pump(dragon: CardInstance) -> StackItem:
	return _item(Mtg.StackKind.ABILITY, dragon, PUMP)


func _redraw() -> void:
	screen._refresh()
	await get_tree().process_frame
	await get_tree().process_frame


func _shown() -> Array[Control]:
	var out: Array[Control] = []
	for child in screen._chain_box.get_children():
		if (child as Control).visible:
			out.append(child as Control)
	return out


## The "×N" an entry wears, or "" without one.
func _mark(entry: Control) -> String:
	var chip := entry.find_child("ChainRunChip", true, false)
	if chip == null:
		return ""
	for label in chip.find_children("*", "Label", true, false):
		return (label as Label).text
	return ""


func test_a_creature_pumped_four_times_is_one_entry_marked_x4() -> void:
	var dragon := _card("Shivan Dragon")
	for i in 4:
		_pump(dragon)
	await _redraw()
	var shown := _shown()
	assert_eq(shown.size(), 1, "one entry for the run")
	assert_eq(_mark(shown[0]), "×4", "marked with the run's length")
	assert_eq(screen._chain_box.get_child(3), shown[0], "the entry shown is the newest")
	assert_string_contains(screen._chain_head_text(), "(4)", "the title still counts objects")


func test_the_mark_counts_down_as_the_run_resolves() -> void:
	var dragon := _card("Shivan Dragon")
	for i in 3:
		_pump(dragon)
	await _redraw()
	screen.game.stack.pop_back()
	await _redraw()
	var shown := _shown()
	assert_eq(shown.size(), 1)
	assert_eq(_mark(shown[0]), "×2")
	screen.game.stack.pop_back()
	await _redraw()
	shown = _shown()
	assert_eq(shown.size(), 1)
	assert_eq(_mark(shown[0]), "", "one object wears no mark")
	assert_true((shown[0].get_child(0) as Control).visible, "and stands as one object always did")


func test_only_identical_activations_in_a_row_are_one() -> void:
	var dragon := _card("Shivan Dragon")
	_pump(dragon)
	_pump(dragon)                                   # ×2 with the first
	var aimed := _pump(dragon)
	aimed.targets.append(TargetRef.player(1))       # aimed differently
	var x := _pump(dragon)
	x.x_value = 2                                   # another X
	_item(Mtg.StackKind.ABILITY, dragon, PUMP, 1)   # another player
	_item(Mtg.StackKind.TRIGGER, dragon, PUMP)      # a trigger, not an activation
	_pump(_card("Shivan Dragon"))                   # another card
	_pump(dragon)
	_item(Mtg.StackKind.SPELL, _card("Lightning Bolt"), "Lightning Bolt (test)")
	_pump(dragon)                                   # broken by the Bolt
	await _redraw()
	var marks: Array = []
	for entry in _shown():
		marks.append(_mark(entry))
	assert_eq(marks, ["×2", "", "", "", "", "", "", "", ""],
		"only the first two pumps are one entry")


func test_two_spells_of_one_card_are_never_one_entry() -> void:
	var bolt := _card("Lightning Bolt")
	_item(Mtg.StackKind.SPELL, bolt, "Lightning Bolt (test)")
	_item(Mtg.StackKind.SPELL, bolt, "Lightning Bolt (test)")
	await _redraw()
	assert_eq(_shown().size(), 2)


func test_a_run_is_named_by_its_newest_object() -> void:
	var dragon := _card("Shivan Dragon")
	for i in 3:
		_pump(dragon)
	await _redraw()
	var card := _shown()[0].get_child(1) as Control
	assert_eq(card.get_meta("chain_ability_id", -1), screen.game.stack.back().id,
		"a click on the run names its newest activation (Rust, Ayesha Tanaka)")


func test_a_run_lies_in_the_pile_as_one_entry() -> void:
	var dragon := _card("Shivan Dragon")
	_item(Mtg.StackKind.SPELL, _card("Lightning Bolt", 1), "Lightning Bolt (test)", 1)
	for i in 5:
		_pump(dragon)
	_item(Mtg.StackKind.SPELL, _card("Lightning Bolt", 1), "Lightning Bolt (test)", 1)
	await _redraw()
	var shown := _shown()
	assert_eq(shown.size(), 3, "Bolt, the run, Bolt")
	assert_eq(_mark(shown[1]), "×5")
	assert_almost_eq(shown[2].position.y - shown[1].position.y, CardPile.OVERLAP, 0.5,
		"the run is covered like any entry, its mark on its name bar")
	assert_string_contains(screen._chain_head_text(), "(7)")
