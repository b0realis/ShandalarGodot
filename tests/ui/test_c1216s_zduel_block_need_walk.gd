extends GutTest
## THE COUNT PLATES FIND THEIR ATTACKERS IN ONE WALK (the smoothness campaign
## of 2026-12-16, sduel-6). While blockers are chosen under Goblin War Drums
## every click redraws, and [method BlockNeedMarks.show_needs] walked the
## whole duel screen (~1,000 nodes) once per short attacker: 0.37 ms an
## attacker, 3 ms at eight. Pinned: one walk a call, and every attacker's
## widget is the one a walk of its own finds — the first in the screen's
## order, never a hidden one or one on its way out — with an id the board
## does not show kept as nothing, as before.

var _next_id := 951000


func _card(card_name: String) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), _next_id, 1)
	_next_id += 1
	return inst


func _face(inst: CardInstance) -> MiniCard:
	var face := MiniCard.new(inst, null)
	face.size = MiniCard.SIZE
	return face


func test_one_walk_finds_what_a_walk_each_found() -> void:
	var root := Control.new()
	add_child_autofree(root)
	var a := _card("Grizzly Bears")
	var b := _card("Hill Giant")
	var c := _card("Craw Wurm")
	var missing := _card("Shivan Dragon")
	# A hidden copy of a's widget first in the order: a walk skips it.
	var hidden := Control.new()
	hidden.visible = false
	root.add_child(hidden)
	hidden.add_child(_face(a))
	var row := HBoxContainer.new()
	root.add_child(row)
	var face_a := _face(a)
	row.add_child(face_a)
	# b's widget holds c's inside it (a pile's front card and its row).
	var face_b := _face(b)
	row.add_child(face_b)
	var face_c := _face(c)
	face_b.add_child(face_c)
	# A second widget of a, later in the order: the first one is kept.
	row.add_child(_face(a))
	var marks := BlockNeedMarks.new()
	root.add_child(marks)
	marks.board_root = root
	var rows := [[a.id, 0, 2], [b.id, 1, 2], [c.id, 0, 3], [missing.id, 0, 2], [b.id, 2, 2]]
	marks.show_needs(rows)
	assert_eq(marks.walks, 1, "one walk of the screen for every short attacker")
	for id in [a.id, b.id, c.id, missing.id]:
		assert_eq(marks._widgets.get(id), marks._widget_of(root, id),
			"%d: the widget its own walk finds" % id)
	assert_eq(marks._widgets.get(a.id), face_a, "the first shown, not the hidden one")
	assert_eq(marks._widgets.get(c.id), face_c, "found inside another card's widget")
	assert_true(marks._widgets.has(missing.id), "an attacker not on the board is kept as nothing")
	assert_null(marks._widgets.get(missing.id))
	assert_true(marks.is_processing(), "and the plates are drawn, as before")


func test_nothing_short_walks_nothing() -> void:
	var root := Control.new()
	add_child_autofree(root)
	var a := _card("Grizzly Bears")
	root.add_child(_face(a))
	var marks := BlockNeedMarks.new()
	root.add_child(marks)
	marks.board_root = root
	marks.show_needs([[a.id, 2, 2]])
	assert_eq(marks.walks, 0, "an attacker with its blockers needs no plate and no walk")
	assert_true(marks._widgets.is_empty())
	assert_false(marks.is_processing())


func test_a_widget_on_its_way_out_is_not_found() -> void:
	var root := Control.new()
	add_child_autofree(root)
	var a := _card("Grizzly Bears")
	var doomed := _face(a)
	root.add_child(doomed)
	doomed.queue_free()
	var kept := _face(a)
	root.add_child(kept)
	var marks := BlockNeedMarks.new()
	root.add_child(marks)
	marks.board_root = root
	marks.show_needs([[a.id, 0, 2]])
	assert_eq(marks._widgets.get(a.id), kept, "the rebuilt widget, not the doomed one")
