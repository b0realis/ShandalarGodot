extends GameTest
## Campaign 2026-12-15b — THE TRY OUT DOORS ([method MtgGame.try_out_refusal]
## and the seven `try_out_*` actions behind the Territory menu's `Try out`
## block). `[QoL]`, ours; the 1997 duel program kept a developers' menu of
## this kind locked (`Put a specific card IN PLAY`, `Put a specific card into
## your/oppon's HAND`, `DRAW a card`, a life prompt, `Win`, `Tie (draw)`).
##
## What is pinned: each door changes the game as a real change would (a card
## put into play ARRIVES — its enters trigger goes on the stack; a draw is a
## draw; state-based actions run), writes its `Try out:` line, and refuses
## (rule 3, nothing changed) before the duel has begun, after it is over,
## while a question is held, while something is resolving and inside a
## search — the search journal is never open when a door has run.


func before_each() -> void:
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func _logged(text: String) -> bool:
	for line in g.log_lines:
		if String(line).contains(text):
			return true
	return false


func _names(cards: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for inst in cards:
		out.append(inst.data.card_name)
	return out


# ------------------------------------------------------------- into play --

func test_a_card_put_into_play_arrives_on_that_side() -> void:
	assert_ok(g.try_out_put_into_play(1, "Grizzly Bears"))
	assert_true(_names(g.players[1].battlefield).has("Grizzly Bears"), "on seat 1's battlefield")
	var bears: CardInstance = g.players[1].battlefield.back()
	assert_eq(bears.owner_id, 1)
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)
	assert_true(bears.summoning_sick, "it arrived just now")
	assert_true(g.players[1].deck_names.has("Grizzly Bears"), "one of that seat's cards from now on")
	assert_true(_logged("Try out: Grizzly Bears is put into play on P1's side."))
	assert_null(g.undo_log, "no search was opened")


func test_an_enters_trigger_goes_on_the_spell_chain() -> void:
	assert_true(g.stack.is_empty())
	assert_ok(g.try_out_put_into_play(0, "Stangg"))
	assert_eq(g.stack.size(), 1, "When Stangg enters is on the stack")
	assert_eq(g.priority_player, 0, "the player who had priority keeps it")
	resolve_stack()
	assert_true(_names(g.players[0].battlefield).has("Stangg Twin"), "the trigger resolved")


func test_into_play_refuses_what_cannot_simply_arrive() -> void:
	assert_refused(g.try_out_put_into_play(0, "Lightning Bolt"), "not a permanent")
	assert_refused(g.try_out_put_into_play(0, "Holy Strength"), "Aura")
	assert_refused(g.try_out_put_into_play(0, "Clone"), "as it enters")
	assert_refused(g.try_out_put_into_play(0, "No Such Card Anywhere"), "no such card")
	assert_refused(g.try_out_put_into_play(7, "Grizzly Bears"), "no such player")
	assert_true(g.players[0].battlefield.is_empty(), "nothing arrived")
	assert_false(_logged("Try out:"), "a refusal writes no line")
	assert_eq(g.try_out_play_refusal("Grizzly Bears"), "")
	assert_ne(g.try_out_play_refusal("Clone"), "")


# ------------------------------------------------------------- into hand --

func test_a_card_put_into_the_hand() -> void:
	var before := g.players[0].hand.size()
	var library := g.players[0].library.size()
	assert_ok(g.try_out_put_into_hand(0, "Lightning Bolt"))
	assert_eq(g.players[0].hand.size(), before + 1)
	assert_eq(g.players[0].hand.back().data.card_name, "Lightning Bolt")
	assert_eq(g.players[0].library.size(), library, "a new card, not one of the library's")
	assert_true(_logged("Try out: Lightning Bolt is put into P0's hand."))
	assert_refused(g.try_out_put_into_hand(0, "No Such Card Anywhere"), "no such card")
	assert_refused(g.try_out_put_into_hand(-1, "Lightning Bolt"), "no such player")


# ------------------------------------------------------------------ draw --

func test_draw_is_a_real_draw() -> void:
	var top: CardInstance = g.players[1].library.back()
	var before := g.players[1].hand.size()
	var drawn := g.players[1].drawn_this_turn.size()
	assert_ok(g.try_out_draw(1))
	assert_eq(g.players[1].hand.size(), before + 1)
	assert_eq(top.zone, Mtg.Zone.HAND, "the library's top card")
	assert_eq(g.players[1].drawn_this_turn.size(), drawn + 1, "counted as a card drawn this turn")
	assert_true(_logged("Try out: P1 draws a card."))


func test_a_draw_from_an_empty_library_loses_as_it_would() -> void:
	g.players[1].library.clear()
	assert_ok(g.try_out_draw(1))
	assert_true(g.game_over)
	assert_eq(g.winner, 0)


# ------------------------------------------------------------------ life --

func test_set_life() -> void:
	assert_ok(g.try_out_set_life(1, 7))
	assert_eq(g.players[1].life, 7)
	assert_true(_logged("Try out: P1's life is set to 7."))
	assert_refused(g.try_out_set_life(1, 0), "1 to 999")
	assert_refused(g.try_out_set_life(1, 1000), "1 to 999")
	assert_refused(g.try_out_set_life(2, 5), "no such player")
	assert_eq(g.players[1].life, 7)
	assert_false(g.game_over)


# ------------------------------------------------------------------ mana --

func test_add_mana() -> void:
	assert_ok(g.try_out_add_mana(0, Mtg.ManaColor.R))
	assert_ok(g.try_out_add_mana(0, Mtg.ManaColor.R))
	assert_ok(g.try_out_add_mana(0, Mtg.ManaColor.C))
	assert_eq(g.players[0].mana_pool.total_of(Mtg.ManaColor.R), 2)
	assert_eq(g.players[0].mana_pool.total_of(Mtg.ManaColor.C), 1)
	assert_true(_logged("Try out: P0 gets one red mana."))
	assert_true(_logged("Try out: P0 gets one colorless mana."))
	assert_refused(g.try_out_add_mana(0, 99), "no such mana")
	# The mana pays for a spell like any other.
	var bolt := give_hand(0, "Lightning Bolt")
	assert_ok(g.cast_spell(0, bolt, [TargetRef.player(1)]))


# ----------------------------------------------------------------- untap --

func test_untap_everything_untaps_that_side_only() -> void:
	var mine := put_battlefield(0, "Grizzly Bears")
	var land := put_battlefield(0, "Forest")
	var theirs := put_battlefield(1, "Grizzly Bears")
	for inst in [mine, land, theirs]:
		g.tap_permanent(inst)
	assert_ok(g.try_out_untap_all(0))
	assert_false(mine.tapped)
	assert_false(land.tapped)
	assert_true(theirs.tapped, "the other side stays as it was")
	assert_true(_logged("Try out: P0's cards untap."))


# ------------------------------------------------------------------- end --

func test_win_ends_the_duel_for_that_seat() -> void:
	assert_ok(g.try_out_end(0))
	assert_true(g.game_over)
	assert_eq(g.winner, 0)
	assert_true(_logged("P1 loses: try out. P0 wins!"))
	assert_refused(g.try_out_end(1), "over")


func test_lose_and_tie() -> void:
	assert_ok(g.try_out_end(1))
	assert_eq(g.winner, 1)
	before_each()
	assert_ok(g.try_out_end(-1))
	assert_true(g.game_over)
	assert_true(g.is_draw)
	assert_eq(g.winner, -1)
	before_each()
	assert_refused(g.try_out_end(5), "no such player")
	assert_false(g.game_over)


# -------------------------------------------------------------- refusals --

## Every door, with arguments it would otherwise take.
func _every_door() -> Array[Callable]:
	return [
		g.try_out_put_into_play.bind(0, "Grizzly Bears"),
		g.try_out_put_into_hand.bind(0, "Lightning Bolt"),
		g.try_out_draw.bind(0),
		g.try_out_set_life.bind(0, 5),
		g.try_out_add_mana.bind(0, Mtg.ManaColor.G),
		g.try_out_untap_all.bind(0),
		g.try_out_end.bind(0),
	]


func _assert_all_refuse(why: String) -> void:
	var hand := g.players[0].hand.size()
	var lines := g.log_lines.size()
	for door in _every_door():
		assert_refused(door.call(), why)
	assert_eq(g.players[0].hand.size(), hand, "nothing moved")
	assert_true(g.players[0].battlefield.is_empty(), "nothing arrived")
	assert_eq(g.players[0].life, 20)
	assert_eq(g.players[0].mana_pool.total(), 0)
	assert_eq(g.log_lines.size(), lines, "no line written")


func test_every_door_refuses_while_a_question_is_held() -> void:
	g.awaiting_choice = PlayerChoice.new(PlayerChoice.Kind.YES_NO, 0, "a held question")
	assert_ne(g.try_out_refusal(), "")
	_assert_all_refuse("waiting for a choice")
	g.awaiting_choice = null
	assert_eq(g.try_out_refusal(), "")


func test_every_door_refuses_while_something_resolves() -> void:
	g._resolving_source = "Wrath of God"
	_assert_all_refuse("resolved")
	g._resolving_source = ""
	g._stack_frozen = true
	_assert_all_refuse("resolved")
	g._stack_frozen = false
	assert_eq(g.try_out_refusal(), "")


func test_every_door_refuses_inside_a_search() -> void:
	var mark := g.make_mark()
	assert_not_null(g.undo_log)
	_assert_all_refuse("thinking")
	g.unmake_to(mark)
	g.end_search()
	assert_null(g.undo_log)
	assert_eq(g.try_out_refusal(), "")
	# And no door ever opens one.
	for door in _every_door().slice(0, 6):
		assert_ok(door.call())
		assert_null(g.undo_log, "the search journal is not involved")


func test_every_door_refuses_during_a_declaration_and_a_discard() -> void:
	g.awaiting_attackers = true
	_assert_all_refuse("attackers")
	g.awaiting_attackers = false
	g.awaiting_discard = true
	_assert_all_refuse("discard")
	g.awaiting_discard = false
	g.awaiting_regeneration = true
	_assert_all_refuse("regeneration")
	g.awaiting_regeneration = false


func test_every_door_refuses_before_the_duel_has_begun() -> void:
	var fresh := MtgGame.new()
	var filler: Array = []
	for i in 30:
		filler.append("Forest")
	fresh.setup(filler, filler, "P0", "P1", 20, 20, 7)
	assert_refused(fresh.try_out_refusal(), "not begun")
	assert_refused(fresh.try_out_draw(0), "not begun")
	assert_refused(fresh.try_out_end(0), "not begun")
	assert_false(fresh.game_over)


func test_state_based_actions_run_after_a_door() -> void:
	# A creature already carrying lethal damage that a held sweep has not
	# seen yet goes when the door settles, as after any real change.
	var bears := put_battlefield(1, "Grizzly Bears")
	bears.damage = 2
	assert_ok(g.try_out_add_mana(0, Mtg.ManaColor.W))
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD, "the state-based check ran")
