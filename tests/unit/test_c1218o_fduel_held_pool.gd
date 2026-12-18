extends GameTest
## THE POOL HELD FOR THE PLAYER'S WORD (bug-fix campaign 2026-12-18, fduel;
## hduel-1 and hduel-4).
##
## hduel-1: with Options' `Choose mana by hand` on, a payment a card asks
## for as it resolves holds the floating mana and asks `Spend 1 mana:
## <color>` / "Tap a card for mana" / "Tap the rest for me". "Tap a card
## for mana" planned the card steps WITHOUT the held mana, so where the
## untapped cards alone could not pay the rest no card was asked and the
## held mana was spent by itself — the opposite of the player's word. The
## card steps now plan with the held mana counted (it is still the
## player's to give), and the line is offered only when a card can follow.
##
## hduel-4: the attack and block taxes (Brainwash, Hipparion, Propaganda,
## Elephant Grass, Koskun Falls ...) under the switch hold the pool as the
## resolution payments do; the switch off, nothing changes; a LAN seat
## (its `payments_by_hand` op, [member HumanAgent.payments_by_hand]) the same.
##
## Seat 0 is the person unless a test says otherwise.

const B := Mtg.ManaColor.B
const R := Mtg.ManaColor.R
const SPEND_B := "Spend 1 mana: black"
const SPEND_R := "Spend 1 mana: red"

var _packs_before: Array = []


## Hipparion (Pack 3) is the one block tax the tests need: Ice Age on for
## the file, once.
func before_all() -> void:
	CardRegistry.ensure_loaded()
	_packs_before = []
	for id in CardPacks.available_ids():
		if CardPacks.is_enabled(id):
			_packs_before.append(id)
	if not CardPacks.is_enabled("pack-3"):
		CardPacks.set_enabled("pack-3", true)


func after_all() -> void:
	if CardPacks.is_enabled("pack-3") and not ("pack-3" in _packs_before):
		CardPacks.set_enabled("pack-3", false)


func after_each() -> void:
	g = null


## A resolution that asks its controller to pay [member cost_text]
## ([method MtgGame.try_pay] — the shape every "you may pay" card reaches).
class TollEffect extends EffectBase:
	var cost_text := "{3}"
	var results: Array = []

	func resolve(game: MtgGame, _source: CardInstance, controller: int,
			_target: TargetRef, _x_value: int = 0) -> void:
		results.append(game.try_pay(controller, ManaCost.parse(cost_text)))

	func describe() -> String:
		return "asks its controller to pay"


## The person at [param pid] with the Options switch as [param switch] and
## Shift's (or the switch's) combat-tax mode as [param tax_mode].
func _human(pid: int, switch: bool, tax_mode := false) -> HumanAgent:
	var human := HumanAgent.new()
	g.set_agent(pid, human)
	g.interactive_choices = true
	human.payments_by_hand = switch
	human.mana_by_hand = tax_mode
	return human


func _land(card_name: String, pid := 0) -> CardInstance:
	for inst in g.players[pid].battlefield:
		if inst.data.card_name == card_name:
			return inst
	return null


func _lands(pid: int, names: Array) -> void:
	for card_name in names:
		put_battlefield(pid, String(card_name))


func _tapped(pid := 0) -> Array:
	var out: Array = []
	for inst in g.players[pid].battlefield:
		if inst.is_land() and inst.tapped:
			out.append(inst.data.card_name)
	out.sort()
	return out


func _lines() -> Array:
	var choice: PlayerChoice = g.awaiting_choice
	return [] if choice == null else Array(choice.options)


## Answer the open OPTION question with the line [param words].
func _pick(words: String) -> void:
	var lines := _lines()
	var at := lines.find(words)
	assert_gt(at, -1, "%s is a line of %s" % [words, str(lines)])
	if at >= 0:
		assert_ok(g.answer_choice(at))


func _pass_until_held() -> void:
	var guard := 0
	while g.awaiting_choice == null and not g.stack.is_empty() and not g.game_over \
			and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1


## Seat 0 casts a toll of [param cost_text] in its main phase with
## [param floating] black floating, and lets it resolve up to its first
## question.
func _toll(cost_text: String, floating: int, lands: Array) -> TollEffect:
	_lands(0, lands)
	advance_to_step(Mtg.Step.MAIN1)
	_human(0, true)
	var effect := TollEffect.new()
	effect.cost_text = cost_text
	var data := CardData.new("Toll Test", "{0}", Mtg.CardType.INSTANT).spell(effect)
	assert_ok(g.cast_spell(0, give_synthetic(0, data), []))
	add_mana(0, B, floating)
	_pass_until_held()
	return effect


# =================================== hduel-1: "Tap a card for mana" plans ==

## The finding's own board: Island and Mountain untapped, BB floating, a
## {3} toll — the cards alone cannot pay {3}.
func test_tap_a_card_asks_a_card_when_the_cards_alone_cannot_pay() -> void:
	var effect := _toll("{3}", 2, ["Island", "Mountain"])
	assert_not_null(g.awaiting_choice, "the pool is held: the player is asked")
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.prompt,
		"Toll Test: spend mana from your mana pool, or tap a card ({3} left to pay).")
	assert_eq(_lines(), [SPEND_B, PlayerCommand.TAP_A_CARD, PlayerCommand.TAP_THE_REST])
	_pick(PlayerCommand.TAP_A_CARD)
	var card_q: PlayerChoice = g.awaiting_choice
	assert_not_null(card_q, "a card question follows the player's word")
	if card_q == null: return
	assert_eq(card_q.kind, PlayerChoice.Kind.CARD)
	assert_eq(card_q.prompt, "Toll Test: choose a card to tap for mana ({3} left to pay).")
	assert_eq(card_q.candidates.size(), 2, "either land, the held black pays the rest")
	assert_eq(_tapped(), [], "nothing tapped while it is asked")
	assert_eq(g.players[0].mana_pool.total_of(B), 2, "and nothing spent")
	assert_ok(g.answer_choice(_land("Mountain").id))
	assert_not_null(g.awaiting_choice, "the pool is asked again")
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.prompt,
		"Toll Test: spend mana from your mana pool, or tap a card ({2} left to pay).")
	_pick(SPEND_B)
	_pick(SPEND_B)
	assert_null(g.awaiting_choice)
	assert_true(bool(effect.results.back()), "paid")
	assert_eq(_tapped(), ["Mountain"], "only the land the player named")
	assert_eq(g.players[0].mana_pool.total(), 0)
	assert_false(g.players[0].mana_pool.has_aside())
	assert_true(g.unanswered_choices.is_empty())


## Tapping a card never spends the held mana by itself: two cards named,
## the black given once, the other black still floats.
func test_the_held_mana_is_spent_only_at_the_players_word() -> void:
	var effect := _toll("{3}", 2, ["Island", "Mountain"])
	if g.awaiting_choice == null:
		fail_test("no question")
		return
	_pick(PlayerCommand.TAP_A_CARD)
	assert_ok(g.answer_choice(_land("Island").id))
	_pick(PlayerCommand.TAP_A_CARD)
	# One land is left and it pays: nothing to choose, it is tapped (the
	# resolution's taps land once every question is answered).
	assert_not_null(g.awaiting_choice, "{1} still to pay: the pool is asked")
	if g.awaiting_choice == null: return
	assert_eq(_lines(), [SPEND_B, PlayerCommand.TAP_THE_REST], "no card is left to tap")
	_pick(SPEND_B)
	assert_null(g.awaiting_choice)
	assert_true(bool(effect.results.back()), "paid")
	assert_eq(_tapped(), ["Island", "Mountain"])
	assert_eq(g.players[0].mana_pool.total_of(B), 1, "the black not given still floats")
	assert_false(g.players[0].mana_pool.has_aside())


## The held mana alone could pay and no card plan exists without it (BBB
## held, {3}, one Island): the Island may still be tapped at the player's
## word, and the rest given from the pool.
func test_a_card_can_be_tapped_where_only_the_held_mana_plans() -> void:
	var effect := _toll("{3}", 3, ["Island"])
	if g.awaiting_choice == null:
		fail_test("no question")
		return
	assert_eq(_lines(), [SPEND_B, PlayerCommand.TAP_A_CARD, PlayerCommand.TAP_THE_REST])
	_pick(PlayerCommand.TAP_A_CARD)
	assert_not_null(g.awaiting_choice, "the one card that pays is tapped; the pool is asked")
	if g.awaiting_choice == null: return
	assert_eq(_lines(), [SPEND_B, PlayerCommand.TAP_THE_REST])
	_pick(SPEND_B)
	_pick(SPEND_B)
	assert_null(g.awaiting_choice)
	assert_true(bool(effect.results.back()), "paid")
	assert_eq(_tapped(), ["Island"], "the card the player chose")
	assert_eq(g.players[0].mana_pool.total_of(B), 1, "no black spent but the two given")


# ======================================== hduel-4: the combat taxes ==

## Seat 0's Grizzly Bears under a Brainwash ({3} to attack), the switch
## [param switch], the tax mode [param tax_mode], [param floating] black
## floating; declared and agreed to pay.
func _attack(switch: bool, tax_mode: bool, floating: int) -> CardInstance:
	var bears := put_battlefield(0, "Grizzly Bears")
	var aura := _make_instance(1, "Brainwash")
	g._put_on_battlefield(aura, 1, bears)
	g.recalculate()
	_lands(0, ["Forest", "Mountain", "Island", "Plains"])
	advance_to_step(Mtg.Step.MAIN1)
	_human(0, switch, tax_mode)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	add_mana(0, B, floating)
	assert_ok(g.declare_attackers(0, [bears.id]))
	assert_not_null(g.awaiting_choice, "Pay for attacker?")
	if g.awaiting_choice != null:
		assert_eq(g.awaiting_choice.kind, PlayerChoice.Kind.YES_NO)
		assert_ok(g.answer_choice(true))
	return bears


func test_an_attack_tax_holds_the_pool_under_the_switch() -> void:
	var bears := _attack(true, true, 2)
	assert_not_null(g.awaiting_choice, "the pool is held: the player is asked")
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.kind, PlayerChoice.Kind.OPTION)
	assert_eq(g.awaiting_choice.prompt,
		"Pay for attacker: spend mana from your mana pool, or tap a card ({3} left to pay).")
	assert_eq(_lines(), [SPEND_B, PlayerCommand.TAP_A_CARD, PlayerCommand.TAP_THE_REST])
	assert_false(g.combat.attackers.has(bears.id), "nothing happens while it is asked")
	assert_eq(g.players[0].mana_pool.total_of(B), 2)
	_pick(SPEND_B)
	_pick(PlayerCommand.TAP_A_CARD)
	assert_not_null(g.awaiting_choice, "which card")
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.kind, PlayerChoice.Kind.CARD)
	assert_ok(g.answer_choice(_land("Island").id))
	_pick(PlayerCommand.TAP_A_CARD)
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_ok(g.answer_choice(_land("Plains").id))
	assert_null(g.awaiting_choice)
	assert_true(g.combat.attackers.has(bears.id), "paid: it attacks")
	assert_eq(_tapped(), ["Island", "Plains"])
	assert_eq(g.players[0].mana_pool.total_of(B), 1, "the black not given still floats")
	assert_false(g.players[0].mana_pool.has_aside(), "nothing is left aside")
	assert_true(g.unanswered_choices.is_empty())


func test_tap_the_rest_spends_the_floating_mana_first_as_before() -> void:
	var bears := _attack(true, true, 2)
	if g.awaiting_choice == null:
		fail_test("no question")
		return
	_pick(PlayerCommand.TAP_THE_REST)
	assert_null(g.awaiting_choice)
	assert_true(g.combat.attackers.has(bears.id))
	assert_eq(g.players[0].mana_pool.total(), 0, "the black went first")
	assert_eq(_tapped().size(), 1, "one land for the rest")


func test_switch_off_the_tax_mode_alone_changes_nothing() -> void:
	# Shift on Done (the tax mode) without the switch: the cards are asked as
	# before, the floating mana pays first by itself.
	var bears := _attack(false, true, 2)
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.kind, PlayerChoice.Kind.CARD, "the card question, as before")
	assert_eq(g.awaiting_choice.prompt,
		"Pay for attacker: choose a card to tap for mana ({1} left to pay).")
	assert_ok(g.answer_choice(_land("Island").id))
	assert_null(g.awaiting_choice)
	assert_true(g.combat.attackers.has(bears.id))
	assert_eq(_tapped(), ["Island"])
	assert_eq(g.players[0].mana_pool.total(), 0, "both black paid by themselves")


func test_switch_off_and_no_mode_the_planner_pays_as_before() -> void:
	var bears := _attack(false, false, 2)
	assert_null(g.awaiting_choice)
	assert_true(g.combat.attackers.has(bears.id))
	assert_eq(g.players[0].mana_pool.total(), 0)
	assert_eq(_tapped().size(), 1)


## A LAN seat: its `payments_by_hand` op sets the switch on its agent; the
## wire carries no tax mode. Its taxes are asked and its pool held as a
## local seat's with the switch on.
func test_a_lan_seats_switch_holds_its_pool_for_a_tax() -> void:
	var bears := _attack(true, false, 2)
	assert_not_null(g.awaiting_choice, "the seat is asked")
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.kind, PlayerChoice.Kind.OPTION)
	assert_eq(_lines(), [SPEND_B, PlayerCommand.TAP_A_CARD, PlayerCommand.TAP_THE_REST])
	_pick(SPEND_B)
	_pick(SPEND_B)
	assert_not_null(g.awaiting_choice, "{1} left: a card")
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.kind, PlayerChoice.Kind.CARD)
	assert_ok(g.answer_choice(_land("Forest").id))
	assert_null(g.awaiting_choice)
	assert_true(g.combat.attackers.has(bears.id))
	assert_eq(_tapped(), ["Forest"])
	assert_eq(g.players[0].mana_pool.total(), 0)


func test_a_block_tax_holds_the_defenders_pool() -> void:
	var giant := put_battlefield(0, "Hill Giant")
	var hipparion := put_battlefield(1, "Hipparion")
	_lands(1, ["Plains"])
	_human(1, true, true)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [giant.id]))
	var guard := 0
	while not g.awaiting_blockers and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	add_mana(1, R, 1)
	assert_ok(g.declare_blockers(1, {hipparion.id: giant.id}))
	assert_not_null(g.awaiting_choice, "Pay for blocker?")
	if g.awaiting_choice == null: return
	assert_ok(g.answer_choice(true))
	assert_not_null(g.awaiting_choice, "the pool is held")
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.prompt,
		"Pay for blocker: spend mana from your mana pool, or tap a card ({1} left to pay).")
	assert_eq(_lines(), [SPEND_R, PlayerCommand.TAP_A_CARD, PlayerCommand.TAP_THE_REST])
	_pick(PlayerCommand.TAP_A_CARD)
	assert_null(g.awaiting_choice, "the Plains is the one card: tapped")
	assert_true(g.combat.blocks.has(hipparion.id))
	assert_true(_land("Plains", 1).tapped)
	assert_eq(g.players[1].mana_pool.total_of(R), 1, "the red still floats")
	assert_false(g.players[1].mana_pool.has_aside())
