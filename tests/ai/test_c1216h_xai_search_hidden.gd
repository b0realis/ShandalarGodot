extends GameTest
## THE TURN SEARCH NEVER SCORES A HIDDEN CARD A LINE MADE PUBLIC (the bug
## campaign of 2026-12-16, xai, hai-1; engine/ai/turn_search.gd). The
## Wizard's search plays its lines on the real engine, so a line can MOVE a
## card out of a hidden place: Mind Twist puts their real hand into their
## graveyard (and the rollout's Animate Dead then raised the best of it), a
## Millstone their library's top, a Bolt at their Illusionary Mask creature
## turns it face up (damage reveals it first). Such a line is no line: its
## score hangs on cards the seat may not read (docs/fair-play.md,
## CONTRIBUTING.md rule 8). What is pinned here:
##  * the same public board with other hidden cards searches the same way —
##    the same values, the same move, the same first act — for a discard
##    line and for a masked creature turned up inside a line;
##  * a PUBLIC change still moves it (their graveyard, open to both);
##  * the rule itself: a draw of ours and a fetch from our own library (a
##    search reads the deck's contents, never its order) leave a line
##    clean; their hand discarded, their library milled, their face-down
##    creature turned up, and a card of our library reaching a graveyard
##    (milled, or drawn and then discarded) taint it.

const TS := preload("res://engine/ai/turn_search.gd")


func _pilot(nodes := 48) -> AiPlayer:
	var profile := AiProfile.wizard()
	profile.turn_search_nodes = nodes
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	g.set_agent(1, AiPlayer.new(1, AiProfile.wizard()))
	return ai


## The search's values and move, and the pilot's real first act, from here.
func _search_and_act(ai: AiPlayer) -> Array:
	var found := TS.choose(g, ai)
	var act := ai.act(g)
	return [found["values"], (found["move"] as Dictionary).get("card", ""), act]


# ------------------------------------------------- the same public board --

## Five Swamps; Mind Twist (unless [param twist] is off), Animate Dead and
## Drudge Skeletons in hand; their one Mountain and two hidden cards named
## [param theirs]; [param grave] in their graveyard (public) when given.
func _discard_board(theirs: String, grave := "", twist := true) -> AiPlayer:
	before_each()
	var ai := _pilot()
	for i in 5: put_battlefield(0, "Swamp")
	if twist:
		give_hand(0, "Mind Twist")
	give_hand(0, "Animate Dead")
	give_hand(0, "Drudge Skeletons")
	put_battlefield(1, "Mountain")
	give_hand(1, theirs)
	give_hand(1, theirs)
	if grave != "":
		var dead := _make_instance(1, grave)
		dead.zone = Mtg.Zone.GRAVEYARD
		g.players[1].graveyard.append(dead)
	advance_to_step(Mtg.Step.MAIN1)
	return ai


func test_a_discard_line_never_reads_their_hand() -> void:
	var rows: Array = []
	for theirs in ["Shivan Dragon", "Mountain"]:
		rows.append(_search_and_act(_discard_board(theirs)))
	assert_eq(rows[0][0], rows[1][0], "every line scores the same, whatever their hand holds")
	assert_eq(rows[0][1], rows[1][1], "the same move")
	assert_eq(rows[0][2], rows[1][2], "the same first act")
	assert_ne(rows[0][1], "Mind Twist", "never cast for the Dragon it would raise")


func test_their_graveyard_is_public_and_still_moves_it() -> void:
	# The control: what lies in their graveyard is open to both seats, and
	# the Animate Dead line is scored on it. (With the Mind Twist in hand the
	# pick's own line casts it in its rollout, and the search stands down.)
	var with_dragon := _search_and_act(_discard_board("Mountain", "Shivan Dragon", false))
	var with_bears := _search_and_act(_discard_board("Mountain", "Grizzly Bears", false))
	assert_eq((with_dragon[0] as Array).size(), 2, "searched: %s" % str(with_dragon))
	assert_eq((with_bears[0] as Array).size(), 2, "searched: %s" % str(with_bears))
	assert_ne(with_dragon[0], with_bears[0], "a public card still counts")


## Two Grizzly Bears of ours ready to attack, four Mountains, a Hill Giant
## and a Lightning Bolt; their life 4 and their one blocker a face-down
## Illusionary Mask creature that is really [param hidden_name].
func _mask_board(hidden_name: String) -> AiPlayer:
	before_each()
	var ai := _pilot()
	for i in 2: put_battlefield(0, "Grizzly Bears")
	for i in 4: put_battlefield(0, "Mountain")
	var masked := give_hand(1, hidden_name)
	g.put_from_hand_face_down(masked, 1)
	masked.summoning_sick = false
	g.players[1].life = 4
	give_hand(0, "Hill Giant")
	give_hand(0, "Lightning Bolt")
	advance_to_step(Mtg.Step.MAIN1)
	assert_true(masked.face_down)
	return ai


func test_a_masked_creature_turned_up_inside_a_line_is_never_read() -> void:
	var rows: Array = []
	for hidden in ["Grizzly Bears", "Shivan Dragon"]:
		rows.append(_search_and_act(_mask_board(hidden)))
	assert_eq(rows[0][0], rows[1][0], "every line scores the same, whatever is under the mask")
	assert_eq(rows[0][1], rows[1][1])
	assert_eq(rows[0][2], rows[1][2], "the same first act")


# ----------------------------------------------------------------- the rule --

## A walk over the position as it stands, as [method TurnSearch.choose]
## opens one.
func _walk(ai: AiPlayer) -> TS.Walk:
	var walk := TS.Walk.new()
	walk.ai = ai
	walk.pid = 0
	walk.budget = 48
	walk.deadline = Time.get_ticks_usec() + 60000000
	walk.hidden = TS._hidden_at(g, 0)
	walk.reveals_root = g._probe_reveals
	return walk


## Does [param move] (`func() -> void`, made on a search journal) taint a
## line opened from the position as it stands?
func _taints(move: Callable) -> bool:
	var walk := _walk(_pilot())
	var mark := g.make_mark()
	move.call()
	var shown := TS._shown(g, walk)
	g.unmake_to(mark)
	g.end_search()
	return shown


func test_a_draw_and_a_fetch_of_ours_leave_the_line_clean() -> void:
	var walk := _walk(_pilot())
	var deep: CardInstance = g.players[0].library[0]   # the bottom card
	var mark := g.make_mark()
	g.draw_cards(0, 2)
	assert_false(TS._shown(g, walk), "our draw")
	assert_eq(walk.drawn.size(), 2)
	g.put_library_card_onto_battlefield(deep, 0)
	assert_false(TS._shown(g, walk), "a search of ours: the deck's contents, not its order")
	g.unmake_to(mark)
	g.end_search()
	assert_true(walk.drawn.is_empty(), "the journal takes the draws back with the line")


func test_a_card_we_drew_and_then_discarded_taints_it() -> void:
	var walk := _walk(_pilot())
	var mark := g.make_mark()
	g.draw_cards(0, 1)
	assert_false(TS._shown(g, walk))
	g.discard_cards(0, [g.players[0].hand.back()])
	assert_true(TS._shown(g, walk), "the library's order, read through the graveyard")
	g.unmake_to(mark)
	g.end_search()


func test_a_hidden_card_made_public_taints_it() -> void:
	assert_true(_taints(func() -> void: g.mill(0, 2)), "our library milled")
	before_each()
	assert_true(_taints(func() -> void: g.mill(1, 2)), "their library milled")
	before_each()
	var theirs := give_hand(1, "Shivan Dragon")
	assert_true(_taints(func() -> void: g.discard_cards(1, [theirs])), "their hand discarded")
	before_each()
	var masked := give_hand(1, "Shivan Dragon")
	g.put_from_hand_face_down(masked, 1)
	assert_true(_taints(func() -> void: g.turn_face_up(masked)), "their face-down creature turned up")
	before_each()
	var shown := give_hand(1, "Shivan Dragon")
	shown.revealed_in_hand = true
	assert_false(_taints(func() -> void: g.discard_cards(1, [shown])),
		"control: a card they revealed was no secret")
