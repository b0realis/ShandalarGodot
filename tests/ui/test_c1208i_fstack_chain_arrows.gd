extends GutTest
## A COVERED CHAIN ENTRY'S ARROW STARTS AT ITS NAME BAR (issue #23, the
## owner's pick D, 2026-12-08). The arrows ride UNDER the Spell Chain (z 35
## against 80), so an arrow from the middle of a card covered by the pile
## surfaced from under the NEXT entry and read as that one's. Now an end on
## a covered entry touches its name bar ([method DuelScreen.ChainColumn.strip_of]),
## at the side facing the other end.


## Stands in for the chain's column: one covered name bar for one node.
class FakeColumn:
	extends Control
	var covered: Node = null
	var strip := Rect2()

	func strip_of(node: Node) -> Rect2:
		return strip if node == covered else Rect2()


var arrows: TargetArrows
var column: FakeColumn
var card: Control


func before_each() -> void:
	arrows = TargetArrows.new()
	add_child_autofree(arrows)
	column = FakeColumn.new()
	add_child_autofree(column)
	card = Control.new()
	card.position = Vector2(362, 150)
	card.size = MiniCard.SIZE
	column.add_child(card)
	column.covered = card
	column.strip = Rect2(362, 150, 132, 17)
	arrows.chain_column = column
	arrows._cards = {7: card}


func _from(to: Variant) -> Vector2:
	arrows._links = [{"from": 7, "from_edge": TargetArrows.Edge.CENTER,
		"to": to, "to_edge": TargetArrows.Edge.CENTER, "color": TargetArrows.SPELL_COLOR}]
	var out := arrows.resolved_arrows()
	assert_eq(out.size(), 1)
	return out[0]["from"] if not out.is_empty() else Vector2.INF


func test_a_covered_source_starts_at_its_name_bar_facing_the_target() -> void:
	assert_eq(_from(Vector2(900, 300)), Vector2(494, 158.5), "a target to the right: the bar's right end")
	assert_eq(_from(Vector2(90, 760)), Vector2(362, 158.5), "to the left: its left end")


func test_a_covered_target_is_touched_at_its_name_bar_too() -> void:
	arrows._links = [{"from": Vector2(900, 300), "from_edge": TargetArrows.Edge.CENTER,
		"to": card, "to_edge": TargetArrows.Edge.CENTER, "color": TargetArrows.SPELL_COLOR}]
	var out := arrows.resolved_arrows()
	assert_eq(out.size(), 1)
	assert_eq(out[0]["to"], Vector2(494, 158.5), "a counterspell's arrow ends on the bar")


func test_an_uncovered_card_is_anchored_as_before() -> void:
	column.covered = null
	assert_eq(_from(Vector2(900, 300)), card.get_global_rect().get_center(),
		"the top of the chain, whole: its middle, as any card")
	arrows.chain_column = null
	column.covered = card
	assert_eq(_from(Vector2(900, 300)), card.get_global_rect().get_center(),
		"no column given: nothing changes")


## Through the real screen: three Bolts at a creature, the oldest covered.
func test_the_duel_screens_covered_bolt_points_from_its_name_bar() -> void:
	var screen: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	screen.size = Vector2(1280, 800)
	await get_tree().process_frame
	var g: MtgGame = screen.game
	var angel := CardInstance.new(CardRegistry.get_card("Serra Angel"), g._next_instance_id, 1)
	g._next_instance_id += 1
	g._instances[angel.id] = angel
	g._put_on_battlefield(angel, 1)
	var first: StackItem = null
	for i in 3:
		var bolt := CardInstance.new(CardRegistry.get_card("Lightning Bolt"), g._next_instance_id, 0)
		g._next_instance_id += 1
		g._instances[bolt.id] = bolt
		var item := StackItem.new()
		item.kind = Mtg.StackKind.SPELL
		item.controller = 0
		item.card = bolt
		item.description = "Lightning Bolt (test)"
		item.targets.append(TargetRef.card(angel))
		g.stack.append(item)
		if first == null:
			first = item
	screen._refresh()
	await get_tree().process_frame
	await get_tree().process_frame
	screen._update_arrows()
	var entry := screen._chain_box.get_child(0) as Control
	var bar := entry.get_global_rect()
	var found := false
	for arrow in screen._arrows.resolved_arrows():
		var from: Vector2 = arrow["from"]
		if from.y >= bar.position.y - 0.5 and from.y <= bar.position.y + CardPile.OVERLAP + 0.5 \
				and (is_equal_approx(from.x, bar.position.x) or is_equal_approx(from.x, bar.end.x)):
			found = true
	assert_true(found, "the oldest Bolt's arrow starts at the side of its name bar (%s)"
		% str(screen._arrows.resolved_arrows()))
