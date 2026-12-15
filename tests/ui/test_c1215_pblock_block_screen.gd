extends GutTest
## Campaign 2026-12-15 (pblock B1) — THE BLOCK CHECK BEFORE DONE, on the
## real duel screen at a local table (two people at one screen: whichever
## seat is declaring wears the marks).
##
## The owner's picks: every attacker that "can't be blocked except by N or
## more creatures" wears a count plate (`needs 2`, then `1 of 2`), a short
## one wears the manual's "you must" frame, the Situation Bar counts, and
## Done over a lineup the engine would refuse WHOLE answers in red behind
## the original's `Illegal block.`, sends nothing and keeps the lineup —
## the short block and, with it, every rule that used to be told only by
## the refusal after Done: Okk's companion, Mogg Flunkies' "can't block
## alone", "can't be blocked by more than one creature", Caverns of
## Despair, Lure and a blocker under orders. No switch: no rule changes.

const PACKS: Array[String] = ["pack-2", "pack-5", "pack-6", "pack-9", "pack-10"]

var screen: DuelScreen
var g: MtgGame


func before_all() -> void:
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, false)
	CardPacks.set_enabled_many(PACKS, true)


func after_all() -> void:
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, false)


func before_each() -> void:
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	g = screen.game


func after_each() -> void:
	g = null


func _summon(card_name: String, pid: int) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, pid)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	g._put_on_battlefield(inst, pid)
	inst.summoning_sick = false
	return inst


## [param attacking] attacks with [param attackers] through the engine's
## own declaration; the other seat is asked for its blocks and the screen
## stands in its block declaration.
func _attack(attackers: Array, attacking := 1) -> void:
	g._probing = true
	g.active_player = attacking
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.DECLARE_ATTACKERS))
	g.awaiting_attackers = true
	g._probing = false
	var ids: Array = []
	for card: CardInstance in attackers: ids.append(card.id)
	assert_eq(g.declare_attackers(attacking, ids), "", "control: the attack is declared")
	for _i in 10:
		if g.awaiting_blockers: break
		g.pass_priority(g.priority_player)
	assert_true(g.awaiting_blockers, "control: the blocks are asked for")
	screen._refresh()
	assert_eq(screen.mode, DuelScreen.Mode.BLOCKERS, "control: the screen asks for them")


func _block(blocker: CardInstance, attacker: CardInstance) -> void:
	screen._pick_block(blocker)
	screen._pick_block(attacker)


func _prompt() -> String:
	return screen._prompt_label.text


## Done over [param lineup] (blocker -> attacker pairs) must answer
## [param why] before anything is declared and keep the lineup.
func _assert_answered(pairs: Array, why: String) -> void:
	for pair: Array in pairs: _block(pair[0], pair[1])
	var before := screen._block_map.duplicate(true)
	screen._on_done()
	assert_eq(_prompt(), "Illegal block. %s." % why)
	assert_eq(screen._prompt_label.get_theme_color("font_color"), DuelScreen.WARNING, "in the refusal's red")
	assert_true(g.awaiting_blockers, "nothing was declared")
	assert_true(g.combat.blocks.is_empty())
	assert_eq(screen._block_map, before, "the lineup stays")
	assert_eq(screen.mode, DuelScreen.Mode.BLOCKERS)


# ============================================================== the marks ==

func test_the_plate_says_needs_then_how_many_of_how_many() -> void:
	assert_eq(BlockNeedMarks.words(0, 2), "needs 2")
	assert_eq(BlockNeedMarks.words(1, 2), "1 of 2")
	assert_eq(BlockNeedMarks.words(2, 2), "", "enough: no plate")
	assert_eq(BlockNeedMarks.words(0, 3), "needs 3")
	assert_eq(BlockNeedMarks.words(2, 3), "2 of 3")
	assert_eq(BlockNeedMarks.words(4, 3), "")


func test_every_attacker_that_needs_two_wears_a_plate_from_the_start() -> void:
	_summon("Goblin War Drums", 1)
	var minotaur := _summon("Hurloon Minotaur", 1)
	var ogre := _summon("Gray Ogre", 1)
	var knight := _summon("White Knight", 0)
	_attack([minotaur, ogre])
	assert_not_null(screen._block_need_marks, "the plates' layer is up")
	assert_eq(screen._block_need_marks.rows(), [[minotaur.id, 0, 2], [ogre.id, 0, 2]])
	assert_eq(_prompt(), "Combat phase: Choose blockers.", "nothing is short yet")
	assert_eq(screen._highlight_for(minotaur), MiniCard.Highlight.TARGET_LEGAL)
	_block(knight, minotaur)
	assert_eq(screen._block_need_marks.rows(), [[minotaur.id, 1, 2], [ogre.id, 0, 2]])
	assert_eq(screen._highlight_for(minotaur), MiniCard.Highlight.MANDATORY, "the short one: you must")
	assert_eq(screen._highlight_for(ogre), MiniCard.Highlight.TARGET_LEGAL, "the unblocked one: you may")


func test_a_duel_without_such_an_attacker_builds_no_plates() -> void:
	var minotaur := _summon("Hurloon Minotaur", 1)
	var knight := _summon("White Knight", 0)
	_attack([minotaur])
	_block(knight, minotaur)
	assert_null(screen._block_need_marks)
	assert_eq(_prompt(), "Combat phase: Choose blockers.")
	assert_eq(screen._highlight_for(minotaur), MiniCard.Highlight.TARGET_LEGAL)
	screen._on_done()
	assert_false(g.awaiting_blockers, "and an ordinary block is declared as ever")


func test_the_plates_go_when_the_declaration_is_over() -> void:
	_summon("Goblin War Drums", 1)
	var minotaur := _summon("Hurloon Minotaur", 1)
	_summon("White Knight", 0)
	_attack([minotaur])
	assert_eq(screen._block_need_marks.rows().size(), 1)
	screen._on_done()
	assert_false(g.awaiting_blockers, "control: no blockers, declared")
	screen._refresh()
	assert_eq(screen._block_need_marks.rows(), [], "no plate outside the declaration")


func test_the_tooltip_says_the_count_a_card_was_granted() -> void:
	_summon("Goblin War Drums", 1)
	var minotaur := _summon("Hurloon Minotaur", 1)
	var knight := _summon("White Knight", 0)
	g.recalculate()
	var mini := MiniCard.new(minotaur, g)
	add_child_autofree(mini)
	assert_true(mini.combat_notes().has("It can't be blocked except by 2 or more creatures."))
	var other := MiniCard.new(knight, g)
	add_child_autofree(other)
	assert_eq(other.combat_notes(), [] as Array[String], "control: an ordinary creature says nothing")


# ======================================================== the bar's count ==

func test_the_bar_counts_while_a_block_is_short() -> void:
	_summon("Goblin War Drums", 1)
	var minotaur := _summon("Hurloon Minotaur", 1)
	var knight := _summon("White Knight", 0)
	var hero := _summon("Benalish Hero", 0)
	_attack([minotaur])
	_block(knight, minotaur)
	assert_eq(_prompt(), "Combat phase: Choose blockers. Hurloon Minotaur needs 2 blockers (1 so far).")
	screen._pick_block(hero)
	assert_eq(_prompt(), "Block which attacker? Hurloon Minotaur needs 2 blockers (1 so far).")
	screen._pick_block(minotaur)
	assert_eq(_prompt(), "Combat phase: Choose blockers.", "enough: the count goes")
	assert_eq(screen._highlight_for(minotaur), MiniCard.Highlight.TARGET_LEGAL)
	# Taking one back brings the count back.
	screen._pick_block(hero)
	assert_eq(_prompt(), "Combat phase: Choose blockers. Hurloon Minotaur needs 2 blockers (1 so far).")


func test_three_are_counted_for_gorilla_berserkers() -> void:
	var apes := _summon("Gorilla Berserkers", 1)
	var knight := _summon("White Knight", 0)
	var hero := _summon("Benalish Hero", 0)
	_attack([apes])
	assert_eq(screen._block_need_marks.rows(), [[apes.id, 0, 3]])
	_block(knight, apes)
	_block(hero, apes)
	assert_eq(_prompt(), "Combat phase: Choose blockers. Gorilla Berserkers needs 3 blockers (2 so far).")


func test_a_face_down_attacker_is_not_named_on_the_bar() -> void:
	_summon("Goblin War Drums", 1)
	var minotaur := _summon("Hurloon Minotaur", 1)
	var knight := _summon("White Knight", 0)
	_attack([minotaur])
	minotaur.face_down = true
	_block(knight, minotaur)
	assert_eq(_prompt(), "Combat phase: Choose blockers. A face-down creature needs 2 blockers (1 so far).")


# ======================================= Done answers before anything is sent ==

func test_done_over_a_short_block_answers_and_keeps_the_lineup() -> void:
	_summon("Goblin War Drums", 1)
	var minotaur := _summon("Hurloon Minotaur", 1)
	var knight := _summon("White Knight", 0)
	var hero := _summon("Benalish Hero", 0)
	_attack([minotaur])
	_assert_answered([[knight, minotaur]], "Hurloon Minotaur must be blocked by at least 2 creatures")
	_block(hero, minotaur)
	screen._on_done()
	assert_false(g.awaiting_blockers, "two blockers: declared")
	assert_true(g.combat.is_blocking(knight.id, minotaur.id))
	assert_true(g.combat.is_blocking(hero.id, minotaur.id))
	assert_eq(screen._block_map, {}, "and the pencilled lineup is spent")


func test_an_unblocked_attacker_that_needs_two_is_declared() -> void:
	_summon("Goblin War Drums", 1)
	var minotaur := _summon("Hurloon Minotaur", 1)
	_summon("White Knight", 0)
	_attack([minotaur])
	screen._on_done()
	assert_false(g.awaiting_blockers, "no blocker on it is a legal lineup")


func test_a_blocker_in_hand_is_still_put_down_first() -> void:
	_summon("Goblin War Drums", 1)
	var minotaur := _summon("Hurloon Minotaur", 1)
	var knight := _summon("White Knight", 0)
	var hero := _summon("Benalish Hero", 0)
	_attack([minotaur])
	_block(knight, minotaur)
	screen._pick_block(hero)
	screen._on_done()
	assert_eq(_prompt(), "Benalish Hero is not blocking. Press Done again to declare.")
	screen._on_done()
	assert_eq(_prompt(), "Illegal block. Hurloon Minotaur must be blocked by at least 2 creatures.")
	assert_true(screen._block_map.has(knight.id))


func test_done_answers_okk_blocking_alone() -> void:
	var raider := _summon("Hill Giant", 1)
	var okk := _summon("Okk", 0)
	_summon("Craw Wurm", 0)
	_attack([raider])
	_assert_answered([[okk, raider]], "Okk can't block unless a creature with greater power also blocks")


func test_done_answers_mogg_flunkies_blocking_alone() -> void:
	var raider := _summon("Hill Giant", 1)
	var flunkies := _summon("Mogg Flunkies", 0)
	_summon("Grizzly Bears", 0)
	_attack([raider])
	_assert_answered([[flunkies, raider]], "Mogg Flunkies needs at least 2 blocking creatures")


func test_done_answers_two_blockers_on_an_attacker_that_takes_one() -> void:
	var tiger := _summon("Stalking Tiger", 1)
	var knight := _summon("White Knight", 0)
	var hero := _summon("Benalish Hero", 0)
	_attack([tiger])
	_assert_answered([[knight, tiger], [hero, tiger]],
		"Stalking Tiger can't be blocked by more than 1 creature(s)")


func test_done_answers_caverns_of_despair() -> void:
	_summon("Caverns of Despair", 1)
	var a := _summon("Hill Giant", 1)
	var b := _summon("Gray Ogre", 1)
	var one := _summon("White Knight", 0)
	var two := _summon("Benalish Hero", 0)
	var three := _summon("Pearled Unicorn", 0)
	_attack([a, b])
	_assert_answered([[one, a], [two, a], [three, b]], "no more than 2 creatures can block each combat")


func test_done_answers_a_lure_left_unblocked() -> void:
	var bear := _summon("Grizzly Bears", 1)
	var giant := _summon("Hill Giant", 1)
	var lure := CardInstance.new(CardRegistry.get_card("Lure"), g._next_instance_id, 1)
	g._next_instance_id += 1
	g._instances[lure.id] = lure
	lure.zone = Mtg.Zone.HAND
	g.players[1].hand.append(lure)
	g.attach_aura_from_anywhere(lure, bear, 1)
	var wurm := _summon("Craw Wurm", 0)
	_attack([bear, giant])
	assert_eq(screen._highlight_for(bear), MiniCard.Highlight.MANDATORY, "control: the Lure's light, as before")
	_assert_answered([[wurm, giant]], "Craw Wurm must block Grizzly Bears if able")


func test_done_answers_a_blocker_under_orders_left_home() -> void:
	var bear := _summon("Grizzly Bears", 1)
	var dog := _summon("Watchdog", 0)
	_attack([bear])
	assert_eq(screen._highlight_for(dog), MiniCard.Highlight.MANDATORY, "control: its light, as before")
	_assert_answered([], "Watchdog blocks each combat if able")


# ============================================= the other seat, pad and keys ==

func test_the_other_seat_declaring_gets_the_same_marks_and_answer() -> void:
	# Two people at one screen: here seat 0 attacks and seat 1 declares.
	_summon("Goblin War Drums", 0)
	var minotaur := _summon("Hurloon Minotaur", 0)
	var ogre := _summon("Gray Ogre", 1)
	_attack([minotaur], 0)
	assert_eq(g.block_chooser(), 1, "control: seat 1 chooses the blocks")
	assert_eq(screen._block_need_marks.rows(), [[minotaur.id, 0, 2]])
	_assert_answered([[ogre, minotaur]], "Hurloon Minotaur must be blocked by at least 2 creatures")
	assert_eq(screen._highlight_for(minotaur), MiniCard.Highlight.MANDATORY)


func test_return_is_done_and_gets_the_answer() -> void:
	_summon("Goblin War Drums", 1)
	var minotaur := _summon("Hurloon Minotaur", 1)
	var knight := _summon("White Knight", 0)
	_attack([minotaur])
	_block(knight, minotaur)
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.physical_keycode = KEY_ENTER
	key.pressed = true
	screen._unhandled_key_input(key)
	assert_eq(_prompt(), "Illegal block. Hurloon Minotaur must be blocked by at least 2 creatures.")
	assert_true(g.awaiting_blockers)
	assert_true(screen._block_map.has(knight.id))


func test_the_pads_done_gets_the_answer() -> void:
	var pad: InputEvent = null
	for event in InputMap.action_get_events("duel_done"):
		if event is InputEventJoypadButton:
			pad = event.duplicate()
			break
	if pad == null:
		pass_test("no pad button is bound to Done here")
		return
	_summon("Goblin War Drums", 1)
	var minotaur := _summon("Hurloon Minotaur", 1)
	var knight := _summon("White Knight", 0)
	_attack([minotaur])
	_block(knight, minotaur)
	(pad as InputEventJoypadButton).pressed = true
	screen._unhandled_input(pad)
	assert_eq(_prompt(), "Illegal block. Hurloon Minotaur must be blocked by at least 2 creatures.")
	assert_true(g.awaiting_blockers)
	assert_true(screen._block_map.has(knight.id))
