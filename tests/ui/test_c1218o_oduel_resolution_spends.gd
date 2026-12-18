extends GameTest
## SPEND 1 MANA IN A PAYMENT A CARD ASKS FOR AS IT RESOLVES (campaign
## 2026-12-18, oduel D2; the owner: "Yes, under the switch"). With Choose
## mana by hand on, an echo, an upkeep, Mana Vault's {4} or an "unless you
## pay" toll used to spend the floating mana first, by itself; 1997's
## `charge_mana` (magic.exe 0x00432f00) paid by itself only each colored
## pip from floating mana of its color and the generic from floating
## colorless (`auto_pay_colored_mana`), and the player gave the rest from
## the pool or a card. Now the pool waits for the player's word there too:
## the payment asks `Spend 1 mana: <color>` beside "Tap a card for mana"
## and "Tap the rest for me" (which spends the floating mana first, as
## before). Off, nothing changes. Every seat: the player, a hotseat's second
## seat, a LAN seat (its table's referee asks it).

const B := Mtg.ManaColor.B
const C := Mtg.ManaColor.C

var screen: DuelScreen
var _saved: Dictionary = {}


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	super.before_each()
	for key in [NoAutoTapMark.SHOW_KEY, Settings.CHOOSE_MANA]:
		_saved[key] = [Settings.has_value(key), Settings.get_value(key, null)]
	Settings.set_value(NoAutoTapMark.SHOW_KEY, false)
	screen = null


func after_each() -> void:
	for key in _saved:
		if bool(_saved[key][0]):
			Settings.set_value(key, _saved[key][1])
		else:
			Settings.clear_value(key)
	g = null
	screen = null
	await get_tree().process_frame


## A duel screen with the switch [param switch]: seat 0 a person against
## the Wizard, or two people at a hotseat.
func _open(switch: bool, hotseat := false) -> void:
	Settings.set_value(Settings.CHOOSE_MANA, switch)
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, null] if hotseat else [null, AiProfile.wizard()]
	config.hotseat_privacy = false
	config.pace = 0.0
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	screen.stops.clear_all()
	var game: MtgGame = screen.game
	game._probing = true
	for p in game.players:
		p.hand.clear()
	game._probing = false
	g = game


func _main(pid: int) -> void:
	g._probing = true
	g.active_player = pid
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.priority_player = pid
	g._probing = false


func _lines(choice: PlayerChoice) -> Array:
	return Array(DuelScreen.choice_options(choice))


func _answer(words: String) -> void:
	var choice: PlayerChoice = g.awaiting_choice
	assert_not_null(choice, "a question for: " + words)
	if choice == null:
		return
	var at := -1
	var lines := _lines(choice)
	for i in lines.size():
		if String(lines[i]).contains(words):
			at = i
			break
	assert_gt(at, -1, "%s is a line of %s" % [words, str(lines)])
	if at < 0:
		return
	screen._build_choice_overlay(choice)
	screen._on_choice_option(at)


## Seat [param pid] casts Grizzly Bears into the other seat's Nether Void
## with [param floating] black left floating, and agrees to pay its {3}.
func _toll(pid: int, floating: int, floating_color := B) -> CardInstance:
	put_battlefield(1 - pid, "Nether Void")
	for card_name in ["Island", "Swamp", "Mountain", "Plains"]:
		put_battlefield(pid, card_name)
	var bears := give_hand(pid, "Grizzly Bears")
	add_mana(pid, Mtg.ManaColor.G, 2)
	assert_eq(g.cast_spell(pid, bears, []), "")
	add_mana(pid, floating_color, floating)
	g.pass_priority(pid)
	g.pass_priority(1 - pid)
	assert_not_null(g.awaiting_choice, "the toll is held for the player")
	_answer("Yes")
	return bears


func _land(pid: int, card_name: String) -> CardInstance:
	for inst in g.players[pid].battlefield:
		if inst.data.card_name == card_name:
			return inst
	return null


func _untapped_lands(pid: int) -> int:
	var count := 0
	for name in ["Island", "Swamp", "Mountain", "Plains"]:
		if not _land(pid, name).tapped:
			count += 1
	return count


func test_switch_on_the_pool_waits_and_is_given_a_mana_at_a_time() -> void:
	await _open(true)
	_main(0)
	var bears := _toll(0, 2)
	var spend: PlayerChoice = g.awaiting_choice
	assert_not_null(spend)
	if spend == null:
		return
	assert_eq(spend.kind, PlayerChoice.Kind.OPTION)
	assert_eq(spend.prompt, "Nether Void: spend mana from your mana pool, or tap a card ({3} left to pay).")
	assert_eq(_lines(spend), ["Spend 1 mana: black", "Tap a card for mana", "Tap the rest for me"])
	_answer("Spend 1 mana: black")
	assert_eq(g.awaiting_choice.prompt,
		"Nether Void: spend mana from your mana pool, or tap a card ({2} left to pay).")
	_answer("Spend 1 mana: black")
	var card_q: PlayerChoice = g.awaiting_choice
	assert_not_null(card_q, "the pool is spent: a card to tap")
	if card_q == null:
		return
	assert_eq(card_q.kind, PlayerChoice.Kind.CARD)
	assert_eq(card_q.prompt, "Nether Void: choose a card to tap for mana ({1} left to pay).")
	_answer("Plains")
	assert_null(g.awaiting_choice)
	assert_eq(bears.zone, Mtg.Zone.STACK, "paid: not countered")
	assert_true(_land(0, "Plains").tapped, "the card the player named")
	assert_eq(_untapped_lands(0), 3)
	assert_eq(g.players[0].mana_pool.total(), 0, "both black went into the toll")
	assert_eq(g.unanswered_choices.size(), 0)


func test_switch_on_the_pool_keeps_what_was_not_given() -> void:
	await _open(true)
	_main(0)
	var bears := _toll(0, 2)
	for land in ["Island", "Swamp", "Mountain"]:
		_answer("Tap a card for mana")
		_answer(land)
	assert_null(g.awaiting_choice)
	assert_eq(bears.zone, Mtg.Zone.STACK, "three lands paid the toll")
	assert_eq(g.players[0].mana_pool.total_of(B), 2, "the two black still float")
	assert_false(g.players[0].mana_pool.has_aside(), "nothing is left aside")


func test_switch_on_tap_the_rest_spends_the_floating_mana_first() -> void:
	await _open(true)
	_main(0)
	var bears := _toll(0, 2)
	_answer("Tap the rest for me")
	assert_null(g.awaiting_choice)
	assert_eq(bears.zone, Mtg.Zone.STACK)
	assert_eq(g.players[0].mana_pool.total(), 0, "the black went first, as before")
	assert_eq(_untapped_lands(0), 3, "and one land for the rest")


func test_switch_on_colorless_pays_the_generic_by_itself_as_in_1997() -> void:
	await _open(true)
	_main(0)
	var bears := _toll(0, 3, C)
	assert_null(g.awaiting_choice, "1997 paid generic from floating colorless by itself")
	assert_eq(bears.zone, Mtg.Zone.STACK)
	assert_eq(_untapped_lands(0), 4)
	assert_eq(g.players[0].mana_pool.total(), 0)


func test_switch_off_nothing_changes() -> void:
	await _open(false)
	_main(0)
	var bears := _toll(0, 2)
	assert_null(g.awaiting_choice, "no question: paid by itself")
	assert_eq(bears.zone, Mtg.Zone.STACK)
	assert_eq(g.players[0].mana_pool.total(), 0, "the floating black paid first")
	assert_eq(_untapped_lands(0), 3)


func test_a_hotseats_second_seat_is_asked_for_its_own_pool() -> void:
	await _open(true, true)
	_main(1)
	var bears := _toll(1, 1)
	var spend: PlayerChoice = g.awaiting_choice
	assert_not_null(spend)
	if spend == null:
		return
	assert_eq(spend.pid, 1, "the paying seat is asked")
	assert_eq(_lines(spend)[0], "Spend 1 mana: black")
	_answer("Spend 1 mana: black")
	_answer("Island")
	_answer("Swamp")
	assert_null(g.awaiting_choice)
	assert_eq(bears.zone, Mtg.Zone.STACK)
	assert_eq(g.players[1].mana_pool.total(), 0)


# ------------------------------------------------- a LAN table's referee --

func _card_named(pid: int, card_name: String) -> CardInstance:
	for inst in g.players[pid].battlefield:
		if inst.data.card_name == card_name:
			return inst
	return null


func _option(view: Dictionary, part: String) -> int:
	var lines: Array = view.get("options", [])
	for i in lines.size():
		if String(lines[i]).contains(part):
			return i
	return -1


func test_a_lan_seat_is_asked_by_its_referee() -> void:
	# The referee's agent for the seat has the switch (the seat's own word,
	# carried to the referee); the seat answers on the `choice` op.
	var vault := put_battlefield(1, "Mana Vault")
	for card_name in ["Island", "Swamp"]:
		put_battlefield(1, card_name)
	advance_to_step(Mtg.Step.MAIN1)
	g.tap_permanent(vault)
	advance_to_step(Mtg.Step.UPKEEP)
	assert_eq(g.active_player, 1)
	var duel := SgPracticeMatch.new(42)
	duel.game = g
	g.set_agent(0, HumanAgent.new())
	var payer := HumanAgent.new()
	payer.payments_by_hand = true
	g.set_agent(1, payer)
	g.interactive_choices = true
	add_mana(1, B, 2)
	duel.view(0)
	duel.view(1)
	var guard := 0
	while g.awaiting_choice == null and not g.stack.is_empty() and guard < 6:
		assert_ok(duel.act(g.priority_player, {"op": "pass"}))
		guard += 1
	assert_ok(duel.act(1, {"op": "choice", "picks": [0]}))   # Yes, pay {4}
	var view: Dictionary = duel.view(1).choice
	assert_eq(view.get("options", []), ["Spend 1 mana: black", "Tap a card for mana", "Tap the rest for me"])
	assert_ok(duel.act(1, {"op": "choice", "picks": [_option(view, "Spend 1 mana: black")]}))
	view = duel.view(1).choice
	assert_ok(duel.act(1, {"op": "choice", "picks": [_option(view, "Spend 1 mana: black")]}))
	# {2} left and two lands, both needed: nothing more to choose.
	assert_null(g.awaiting_choice)
	assert_true(_card_named(1, "Island").tapped and _card_named(1, "Swamp").tapped)
	assert_false(vault.tapped, "paid: the Vault untaps")
	assert_eq(g.players[1].mana_pool.total(), 0)
	assert_eq(duel.view(0).choice, {}, "the other seat is shown no question")
