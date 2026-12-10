extends GameTest
## `CHOOSE MANA BY HAND` REACHES A RESOLUTION'S PAYMENTS (campaign
## 2026-12-10, fpay P1(a)). The Options switch (GitHub issue #24) is told to
## every seat the duel screen sits down ([method DuelScreen
## ._arm_payments_by_hand], [member HumanAgent.payments_by_hand]); with it
## on, a toll the player never marked — an opponent's Nether Void — is put
## card by card through the question window, "Tap the rest for me" the way
## back, exactly as a marked card's always was. Off, it pays automatically.

var screen: DuelScreen
var _saved: Dictionary = {}


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	for key in [NoAutoTapMark.SHOW_KEY, Settings.CHOOSE_MANA]:
		_saved[key] = [Settings.has_value(key), Settings.get_value(key, null)]
	Settings.set_value(NoAutoTapMark.SHOW_KEY, false)


func after_each() -> void:
	for key in _saved:
		if bool(_saved[key][0]):
			Settings.set_value(key, _saved[key][1])
		else:
			Settings.clear_value(key)
	g = null
	await get_tree().process_frame


func _open(switch: bool) -> void:
	Settings.set_value(Settings.CHOOSE_MANA, switch)
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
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
	game.active_player = 0
	game._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	game.priority_player = 0
	game._probing = false
	g = game


func _line(choice: PlayerChoice, words: String) -> int:
	var labels := DuelScreen.choice_options(choice)
	for i in labels.size():
		if String(labels[i]).contains(words):
			return i
	return -1


func _land(card_name: String) -> CardInstance:
	for inst in g.players[0].battlefield:
		if inst.data.card_name == card_name:
			return inst
	return null


## Seat 0 casts Grizzly Bears into seat 1's Nether Void and agrees to pay.
func _toll() -> CardInstance:
	put_battlefield(1, "Nether Void")
	for card_name in ["Island", "Swamp", "Mountain", "Plains"]:
		put_battlefield(0, card_name)
	var bears := give_hand(0, "Grizzly Bears")
	add_mana(0, Mtg.ManaColor.G, 2)
	assert_eq(g.cast_spell(0, bears, []), "")
	g.pass_priority(0)
	g.pass_priority(1)
	var offer: PlayerChoice = g.awaiting_choice
	assert_not_null(offer, "the toll is held for the player")
	if offer != null:
		screen._build_choice_overlay(offer)
		screen._on_choice_option(0)   # pay
	return bears


func test_the_switch_on_puts_an_unmarked_toll_card_by_card() -> void:
	await _open(true)
	var human: HumanAgent = screen._humans[0]
	assert_true(human.payments_by_hand, "the seat is told the switch")
	assert_true(screen._choose_mana.is_empty(), "nothing is marked")
	var bears := _toll()
	var card_q: PlayerChoice = g.awaiting_choice
	assert_not_null(card_q, "the card to tap")
	if card_q == null:
		return
	assert_eq(card_q.kind, PlayerChoice.Kind.CARD)
	assert_eq(card_q.prompt, "Nether Void: choose a card to tap for mana ({3} left to pay).")
	var lines := DuelScreen.choice_options(card_q)
	assert_eq(String(lines[-1]), "Tap the rest for me")
	screen._build_choice_overlay(card_q)
	assert_not_null(screen._choice_overlay)
	screen._on_choice_option(_line(card_q, "Plains"))
	var next_q: PlayerChoice = g.awaiting_choice
	assert_not_null(next_q, "the next card")
	if next_q == null:
		return
	screen._build_choice_overlay(next_q)
	screen._on_choice_option(DuelScreen.choice_options(next_q).size() - 1)   # the way back
	assert_null(g.awaiting_choice)
	assert_eq(bears.zone, Mtg.Zone.STACK, "paid: not countered")
	assert_true(_land("Plains").tapped, "the land the player named")
	assert_eq(g.unanswered_choices.size(), 0)
	await get_tree().process_frame


func test_the_switch_off_pays_the_toll_automatically() -> void:
	await _open(false)
	assert_false((screen._humans[0] as HumanAgent).payments_by_hand)
	var bears := _toll()
	assert_null(g.awaiting_choice, "no card question")
	assert_eq(bears.zone, Mtg.Zone.STACK)
	await get_tree().process_frame
