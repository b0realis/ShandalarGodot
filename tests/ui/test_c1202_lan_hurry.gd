extends GameTest
## SPACE, RETURN AND THE PAD CUT A BOT'S READING PAUSE SHORT AT A LAN TABLE
## TOO (campaign 2026-12-02, lan L3). The host's referee holds a computer
## seat's next step for two seconds after its new spell
## ([constant SgLocalServer.BOT_READING_MS]); the local screen's keys for
## it ([method DuelScreen._hurry_opponent_action], campaign 2026-12-01)
## found no timer on a network view and did nothing. On the host's own
## machine the view now asks the lobby, which asks its own service — no op
## on the wire (protocol 33 stays). The bot then steps once its pace from
## its last step is over, as the local computer does after its dwell.

class ScriptedBot extends AiPlayer:
	var acted := 0
	## The first act, when set (a cast); every later one passes.
	var opening := Callable()

	func _init(seat := 1) -> void:
		super(seat, AiProfile.wizard())

	func act(game: MtgGame) -> String:
		acted += 1
		if opening.is_valid():
			var first := opening
			opening = Callable()
			return first.call()
		return game.pass_priority(pid)


const RESUME := "c0ffee00c0ffee00c0ffee00c0ffee00c0ffee00c0ffee00c0ffee00c0ffee00"
const PACE := 350

var referee: SgPracticeMatch
var server: SgLocalServer
var pilot: ScriptedBot
var revision := 1


func before_each() -> void:
	super.before_each()
	referee = SgPracticeMatch.new(42)
	referee.game = g
	revision = 1


# ------------------------------------------------------------- the host

## A running table at a host (as test_c26_X5_lan_bot_notice): the human's
## session 1 in seat 0, holding [constant RESUME]; the bot's session 2 in
## seat 1. [param second_bot] seats a bot in seat 0 too.
func _host_table(second_bot := false) -> Dictionary:
	server = SgLocalServer.new()
	add_child_autofree(server)
	server.set_process(false)
	server._sessions[1] = {"peer": 7, "room": "r1", "seq": 0, "acks": {}, "nickname": "Fox",
		"disconnected_at": 0, "token_hash": RESUME.sha256_text()}
	server._tokens[RESUME.sha256_text()] = 1
	if second_bot:
		server._sessions[1].peer = 0
		server._sessions[1].bot = SgBotPlayer.defaults()
		referee.bots[0] = ScriptedBot.new(0)
		referee.bot_options[0] = SgBotPlayer.defaults()
	server._sessions[2] = {"peer": 0, "room": "r1", "seq": 0, "acks": {}, "nickname": "Wizard bot",
		"disconnected_at": 0, "token_hash": "", "bot": SgBotPlayer.defaults()}
	pilot = ScriptedBot.new()
	referee.bots[1] = pilot
	referee.bot_options[1] = SgBotPlayer.defaults()
	assert_eq(int(referee.bot_options[1].pace_ms), PACE, "control: the bot's default pace")
	var room := {"id": "r1", "name": "Computer duel", "seats": [1, 2], "ready": [true, true],
		"revision": 1, "match": referee, "decks": [{}, {}], "fixed": {}, "rules": SgTableRules.normalize({})}
	if second_bot:
		room.t_pair = 0
	server._rooms["r1"] = room
	return room


## One poll of the host's computer seats, its decision landed. At a host
## whose computer thinks on a thread of its own (SgLocalServer.bot_threads,
## 2026-12-16) a step lands at a later poll; settled here at once, the step,
## its timing (counted from [param now], the poll that started it) and its
## publish are what one synchronous poll made.
func _poll(now: int) -> void:
	server._poll_bots(now)
	server.settle_bots()


## The bot seat's main phase, its Swords to Plowshares ready for the
## human seat's Grizzly Bears.
func _swords_ready() -> Array[CardInstance]:
	advance_to_next_turn()
	var bear := put_battlefield(0, "Grizzly Bears")
	var swords := give_hand(1, "Swords to Plowshares")
	add_mana(1, Mtg.ManaColor.W)
	return [bear, swords]


## The bot casts its Swords at [param at] ms; the reading pause stands.
func _cast_at(at: int) -> Array[CardInstance]:
	var cards := _swords_ready()
	_host_table()
	pilot.opening = func() -> String: return g.cast_spell(1, cards[1], [TargetRef.card(cards[0])])
	_poll(at)
	assert_eq(pilot.acted, 1)
	assert_eq(cards[1].zone, Mtg.Zone.STACK)
	assert_eq(int(server._bot_due["r1"]), at + SgLocalServer.BOT_READING_MS, "control: the pause")
	return cards


func test_the_hosts_seat_cuts_the_pause_to_the_bots_pace() -> void:
	var cards := _cast_at(10000)
	assert_true(server.hurry_reading(RESUME, 10100), "a pause was running")
	_poll(10100 + PACE - 101)
	assert_eq(pilot.acted, 1, "the bot's own pace still stands")
	_poll(10000 + PACE)
	assert_eq(pilot.acted, 2, "then it acts, long before two seconds")
	assert_eq(g.priority_player, 0, "and the human seat answers")
	assert_eq(cards[0].zone, Mtg.Zone.BATTLEFIELD)
	assert_false(server.hurry_reading(RESUME, 10400), "nothing left to hurry")
	await get_tree().process_frame   # the host's deferred publish


func test_after_the_pace_the_bot_acts_at_once() -> void:
	_cast_at(10000)
	assert_true(server.hurry_reading(RESUME, 10800))
	_poll(10800)
	assert_eq(pilot.acted, 2)
	await get_tree().process_frame


func test_a_second_press_changes_nothing() -> void:
	_cast_at(10000)
	assert_true(server.hurry_reading(RESUME, 10100))
	assert_false(server.hurry_reading(RESUME, 10200))
	assert_eq(int(server._bot_due["r1"]), 10000 + PACE)
	await get_tree().process_frame


func test_only_the_tables_own_connected_seat_hurries() -> void:
	_cast_at(10000)
	assert_false(server.hurry_reading("", 10100))
	assert_false(server.hurry_reading("d".repeat(64), 10100), "another code")
	server._sessions[1].peer = 0   # the seat is away
	assert_false(server.hurry_reading(RESUME, 10100))
	server._sessions[1].peer = 7
	_poll(11999)
	assert_eq(pilot.acted, 1, "the pause stood")
	_poll(12000)
	assert_eq(pilot.acted, 2)
	await get_tree().process_frame


func test_no_pause_nothing_to_hurry() -> void:
	# The human seat's own spell gives the bot no reading pause (h4-1).
	advance_to_step(Mtg.Step.MAIN1)
	var bear := put_battlefield(0, "Grizzly Bears")
	var growth := give_hand(0, "Giant Growth")
	add_mana(0, Mtg.ManaColor.G)
	_host_table()
	assert_ok(g.cast_spell(0, growth, [TargetRef.card(bear)]))
	assert_ok(g.pass_priority(0))
	assert_false(server.hurry_reading(RESUME, 10000))
	_poll(10000)
	assert_eq(pilot.acted, 1)
	assert_false(server.hurry_reading(RESUME, 10100), "the pace alone is not hurried")
	await get_tree().process_frame


func test_the_pace_floor_goes_with_the_room() -> void:
	advance_to_next_turn()   # the bot's turn: it is the one to act
	var room := _host_table()
	_poll(10000)
	assert_true(server._bot_paced.has("r1"))
	room.seats[0] = 0   # the human left: the bot-only room closes
	_poll(10400)
	assert_false(server._bot_paced.has("r1"))
	server.stop()
	assert_true(server._bot_paced.is_empty())
	await get_tree().process_frame


# ------------------------------------------------------------ the seat's view

var viewport: SubViewport
var hurried := 0
var hurry_answer := true


func _room(seat: int) -> Dictionary:
	return {"id": "r1", "name": "Computer duel", "seat": seat,
		"names": ["Azure Fox", "Wizard bot"], "revision": revision,
		"ready": [true, true], "connected": [true, true], "game": referee.view(seat),
		"deck_names": referee.deck_names.duplicate(), "deck": {}, "bots": [{}, SgBotPlayer.defaults()]}


func _screen(with_hurry := true) -> SgDuelView:
	viewport = SubViewport.new()
	viewport.size = Vector2i(960, 600)
	add_child_autofree(viewport)
	var screen := SgDuelView.new()
	viewport.add_child(screen)
	hurried = 0
	if with_hurry:
		screen.hurry_reading = func() -> bool:
			hurried += 1
			return hurry_answer
	screen.present(_room(0), true, false, true)
	return screen


func _pump() -> void:
	for i in 8: await get_tree().process_frame


## The bot's Swords on the chain, the bot to act (the host's pause).
func _bots_spell_shown(with_hurry := true) -> SgDuelView:
	var cards := _swords_ready()
	var screen := _screen(with_hurry)
	await _pump()
	assert_ok(g.cast_spell(1, cards[1], [TargetRef.card(cards[0])]))
	revision += 1
	screen.present(_room(0), true, false, true)
	await _pump()
	assert_true(screen._computer_seat(1), "control: the bot seat")
	assert_eq(screen.game.priority_player, 1, "control: the bot is to act")
	assert_false(screen._pace_chain_ids.is_empty(), "control: its spell is noted")
	viewport.gui_release_focus()
	return screen


func _press(event: InputEvent) -> void:
	viewport.push_input(event)
	await get_tree().process_frame


func _key(keycode: Key) -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = keycode
	key.physical_keycode = keycode
	key.pressed = true
	return key


func test_space_asks_the_host_to_end_the_pause() -> void:
	await _bots_spell_shown()
	await _press(_key(KEY_SPACE))
	assert_eq(hurried, 1)


func test_return_asks_too() -> void:
	await _bots_spell_shown()
	await _press(_key(KEY_ENTER))
	assert_eq(hurried, 1)


func test_the_pads_button_for_space_asks_too() -> void:
	await _bots_spell_shown()
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_RIGHT_SHOULDER
	button.pressed = true
	assert_true(Controls.pressed(button, "duel_space"), "control: RB is Space")
	await _press(button)
	assert_eq(hurried, 1)


func test_the_answer_is_the_hosts() -> void:
	var screen: SgDuelView = await _bots_spell_shown()
	hurry_answer = false
	assert_false(screen._hurry_opponent_action())
	hurry_answer = true
	assert_true(screen._hurry_opponent_action())
	assert_eq(hurried, 2)


func test_a_seat_on_another_computer_has_nothing_to_ask() -> void:
	var screen: SgDuelView = await _bots_spell_shown(false)
	assert_false(screen._hurry_opponent_action())
	await _press(_key(KEY_SPACE))   # no error, nothing else
	assert_eq(hurried, 0)


func test_nothing_is_asked_while_the_human_seat_is_to_act() -> void:
	var screen: SgDuelView = await _bots_spell_shown()
	assert_ok(g.pass_priority(1))
	revision += 1
	screen.present(_room(0), true, false, true)
	await _pump()
	assert_eq(screen.game.priority_player, 0)
	assert_false(screen._hurry_opponent_action())
	assert_eq(hurried, 0)


# ------------------------------------------------------------- the lobby

func test_the_hosts_lobby_hands_its_table_the_service() -> void:
	var cards := _swords_ready()
	_host_table()
	pilot.opening = func() -> String: return g.cast_spell(1, cards[1], [TargetRef.card(cards[0])])
	var holder := SubViewport.new()
	holder.size = Vector2i(1280, 800)
	add_child_autofree(holder)
	var lobby := SgLobby.new()
	holder.add_child(lobby)
	await get_tree().process_frame
	var now := Time.get_ticks_msec()
	_poll(now)
	assert_eq(pilot.acted, 1)
	lobby.service = server
	lobby.client.online = true
	lobby.client._resume = RESUME
	var room := _room(0)
	room.merge({"decks": "own", "fixed_deck": "", "rules": SgTableRules.standard()})
	lobby.client.state = {"rooms": [], "room": room}
	lobby._refresh()
	await _pump()
	assert_true(is_instance_valid(lobby._duel), "control: the table is on")
	assert_true(lobby._duel.hurry_reading.is_valid())
	assert_true(lobby._duel.hurry_reading.call(), "this machine's own service ends the pause")
	assert_lt(int(server._bot_due["r1"]), now + SgLocalServer.BOT_READING_MS)
	assert_gte(int(server._bot_due["r1"]), now + PACE)
	# Without a service (a table on another computer): nothing to ask.
	lobby.service = null
	assert_false(lobby._duel.hurry_reading.call())
	lobby.client.online = false
	lobby.client.forget()
