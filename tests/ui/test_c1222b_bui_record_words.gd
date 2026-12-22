extends GutTest
## ONE DUEL IS "1 duel" (bug campaign 2026-12-22; found by bink, the file
## given to bui). The line beside "Player record: 1/0/0 (100%)" counted the
## duels played in the plural only: "1 duels since December 22, 2026" for a
## player's first duel — on a player's page and in the Hall of Fame's glass.


func _view(total: Array, since := "2026-12-22T10:00:00Z") -> DuelRecordView:
	var book := DuelRecordBook.blank()
	book["total"] = total
	book["since"] = since
	var view := DuelRecordView.new()
	view.book = book
	add_child_autofree(view)
	return view


func _said(view: DuelRecordView) -> Array[String]:
	var out: Array[String] = []
	for label in view.find_children("*", "Label", true, false): out.append((label as Label).text)
	return out


func test_one_duel_is_said_in_the_singular() -> void:
	var said := _said(_view([1, 0, 0, 0]))
	assert_has(said, "1 duel since December 22, 2026", "a first duel, won")
	for line in said: assert_false(line.contains("1 duels"), "never \"1 duels\": %s" % line)
	assert_has(_said(_view([0, 1, 0, 0])), "1 duel since December 22, 2026", "a first duel, lost")
	assert_has(_said(_view([0, 0, 1, 2])), "1 duel since December 22, 2026 · 2 left unfinished")
	assert_has(_said(_view([0, 0, 1, 1])), "1 duel since December 22, 2026 · 1 left unfinished")
	assert_has(_said(_view([1, 0, 0, 0], "")), "1 duel", "with no day to say")


func test_none_and_many_duels_are_said_as_before() -> void:
	assert_has(_said(_view([0, 0, 0, 0])), "0 duels since December 22, 2026")
	assert_has(_said(_view([2, 1, 0, 0])), "3 duels since December 22, 2026")
	assert_has(_said(_view([41, 23, 2, 3])), "66 duels since December 22, 2026 · 3 left unfinished")
	assert_has(_said(_view([0, 0, 0, 1], "")), "0 duels · 1 left unfinished")

