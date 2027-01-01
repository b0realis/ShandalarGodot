extends GameTest
## GITHUB ISSUE #24 AT A LAN TABLE (SGManalink protocol 34, 2026-12-08 —
## the owner: "Yes, protocol 34"). `Choose mana by hand` and Shift+click
## work for a seat at a network table, the host's own seat and a guest's
## alike, with the referee keeping the truth: the seat's `submit` says
## `hand`, the referee sets that seat's floating mana aside, the seat gives
## the cast mana by tapping a source (`mana`) or by clicking a colour of
## its mana panel (`spend`), and the view names what waits aside
## (`presentation.draft.aside`). Switch off and no Shift, nothing changes.
##
## THROUGH THE WIRE, NO SOCKET: the networked screen ([SgDuelView]) sends
## each command as [SgLocalClient] builds it — checked as the client checks
## it, encoded, decoded as the host decodes it — to a real [SgLocalServer]
## whose only stand-in is its transport ([WireHost]: what it would send is
## kept here); the host's ack and state come back encoded, decoded and
## checked as the client checks them ([method SgViewProtocol.valid]), and
## the screen is shown them as the lobby shows them (a refusal first, then
## the state). Nothing listens, nothing connects.
##
## The issue's board: two Swamps, two Islands, Dark Ritual and two
## Hypnotic Specters.

const KEY := Settings.CHOOSE_MANA
const B := Mtg.ManaColor.B
const U := Mtg.ManaColor.U
const R := Mtg.ManaColor.R


## The host with its transport cut off: what it would send is kept.
class WireHost:
	extends SgLocalServer
	var outbox: Dictionary = {}

	func _send(id: int, message: Dictionary) -> void:
		if not outbox.has(id):
			outbox[id] = []
		outbox[id].append(message.duplicate(true))


var server: WireHost
var room: Dictionary
var duel: SgPracticeMatch
var screen: SgDuelView
var seat := 0
## The commands the screen sent (as it built them), the host's refusals,
## and the commands the client itself refused to send.
var commands: Array = []
var refusals: Array = []
var unsent: Array = []
var _queue: Array = []
var _seq := {}
var _revision := {}
var _held_ack := {}


func before_each() -> void:
	Settings.clear_value(KEY)
	_shift(false)
	super.before_each()
	commands.clear()
	refusals.clear()
	unsent.clear()
	_queue.clear()
	_held_ack.clear()
	server = WireHost.new()
	add_child_autofree(server)
	for sid in [1, 2]:
		server._sessions[sid] = {"peer": 900 + sid, "room": "", "seq": 0, "acks": {},
			"nickname": "", "disconnected_at": 0, "token_hash": "h%d" % sid,
			"address": "127.0.0.1", "last_command": 0}
		server._peers[900 + sid] = {"session": sid}
		_seq[sid] = 0
		_revision[sid] = 0
	assert_eq(server._command(1, {"op": "host", "name": "Mana table", "decks": "own", "deck": {}}, 0), "")
	var room_id := String(server._sessions[1].room)
	assert_eq(server._command(2, {"op": "join", "room": room_id}, 0), "")
	room = server._rooms[room_id]
	assert_eq(server._command(1, {"op": "ready", "value": true}, int(room.revision)), "")
	assert_eq(server._command(2, {"op": "ready", "value": true}, int(room.revision)), "")
	duel = room.match
	# The test's own duel on the table (as the network fixtures do).
	duel.game = g
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())


func after_each() -> void:
	_shift(false)
	Settings.clear_value(KEY)
	# The stand-in peers have no socket for the host's goodbye.
	if server != null:
		server._peers.clear()
	screen = null
	duel = null
	server = null
	g = null
	await get_tree().process_frame


# ------------------------------------------------------------ the wire --

func _sid(of_seat: int) -> int:
	return int(room.seats[of_seat])


func _peer(of_seat: int) -> int:
	return 900 + _sid(of_seat)


## [param at]'s networked screen, shown its first state.
func _screen(at: int) -> SgDuelView:
	seat = at
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 600)
	add_child_autofree(viewport)
	screen = SgDuelView.new()
	screen.stops.from_masks(PackedInt32Array([255, 255, 255, 255]))
	viewport.add_child(screen)
	screen.action_requested.connect(_on_action)
	_publish()
	return screen


## The screen's command, on its way: the network is never synchronous.
func _on_action(action: Dictionary) -> void:
	_queue.append(action.duplicate(true))
	_wire.call_deferred()


func _wire() -> void:
	while not _queue.is_empty():
		var action: Dictionary = _queue.pop_front()
		commands.append(action)
		var sid := _sid(seat)
		var message := {"v": SgProtocol.VERSION, "type": "command", "seq": int(_seq[sid]) + 1,
			"room": String(room.id), "revision": int(_revision[sid]), "action": action}
		# SgLocalClient.command: a message the protocol refuses never leaves.
		if not SgProtocol.valid(message):
			unsent.append(action)
			screen.show_notice("This action is not supported.")
			continue
		_seq[sid] = int(_seq[sid]) + 1
		var read := SgProtocol.decode(SgProtocol.encode(message).to_ascii_buffer())
		assert_false(read.is_empty(), "the host reads the command: %s" % str(action))
		if read.is_empty():
			continue
		server._receive(_peer(seat), read)
		server._flush_publish()
		_deliver()


## What the host sent the screen's seat, read as the client reads it.
func _deliver() -> void:
	for peer in server.outbox.keys():
		if int(peer) != _peer(seat):
			server.outbox.erase(peer)
	var sid := _sid(seat)
	var messages: Array = server.outbox.get(_peer(seat), [])
	server.outbox.erase(_peer(seat))
	for message: Dictionary in messages:
		var read := SgProtocol.decode_payload(SgProtocol.encode(message).to_ascii_buffer())
		assert_true(SgViewProtocol.valid(read), "the client reads the host's %s" % str(message.get("type")))
		if not SgViewProtocol.valid(read):
			continue
		match String(read.type):
			"ack":
				_held_ack[sid] = read
			"state":
				_revision[sid] = int(read.room.get("revision", 0))
				var ack: Dictionary = _held_ack.get(sid, {})
				_held_ack.erase(sid)
				if not ack.is_empty() and not bool(ack.ok):
					refusals.append(String(ack.error))
					screen.show_notice(String(ack.error))
				screen.present(read.room, true, false, seat == 0)


## The board moved outside the screen (a fixture, the other seat): the
## room moves on and every view is sent.
func _publish() -> void:
	room.revision += 1
	server._publish()
	server._flush_publish()
	_deliver()


## [param at] passes priority, through the host.
func _seat_passes(at: int) -> void:
	assert_eq(server._command(_sid(at), {"op": "pass"}, int(room.revision)), "", "seat %d passes" % at)
	server._publish(String(room.id), 0, false)
	server._flush_publish()
	_deliver()


## Both seats pass until the chain is empty.
func _resolve() -> void:
	var guard := 0
	while not g.stack.is_empty() and guard < 6:
		_seat_passes(g.priority_player)
		guard += 1
	await _settle()


func _settle() -> void:
	for i in 12:
		await get_tree().process_frame


func _local(card: CardInstance) -> CardInstance:
	return screen.game.find_instance(screen.projection.local_id(duel._handle(seat, card)))


func _click(card: CardInstance) -> void:
	screen._on_card_clicked(_local(card))
	await _settle()


func _shift(down: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_SHIFT
	key.physical_keycode = KEY_SHIFT
	key.pressed = down
	Input.parse_input_event(key)
	Input.flush_buffered_events()


## The pool's number beside [param color] on the seat's own panel.
func _shown(color: int) -> String:
	return (screen._mana_labels[0][color] as Label).text


## A left click on [param color]'s row of the seat's own mana panel.
func _click_pool(color: int, double := false) -> void:
	_press_pool(color, double)
	await _settle()


## The press alone, the host not yet heard from.
func _press_pool(color: int, double := false) -> void:
	var count: Label = screen._mana_labels[0][color]
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.double_click = double
	press.position = Vector2(20, count.position.y + 8)
	(count.get_parent() as Control).gui_input.emit(press)


func _pool() -> ManaPool:
	return g.players[seat].mana_pool


func _prompt() -> String:
	return screen._prompt_label.text


func _sent(op: String) -> Array:
	return commands.filter(func(a: Dictionary) -> bool: return String(a.op) == op)


## [param at]'s first main phase with the issue's board.
func _issue_board(at: int) -> Dictionary:
	advance_to_step(Mtg.Step.MAIN1)
	if at == 1:
		advance_to_next_turn()
	assert_eq(g.active_player, at)
	var board := {
		"swamps": [put_battlefield(at, "Swamp"), put_battlefield(at, "Swamp")],
		"islands": [put_battlefield(at, "Island"), put_battlefield(at, "Island")],
		"ritual": give_hand(at, "Dark Ritual"),
		"specters": [give_hand(at, "Hypnotic Specter"), give_hand(at, "Hypnotic Specter")],
	}
	_screen(at)
	await _settle()
	return board


## Dark Ritual off the first Swamp, resolved: {B}{B}{B} floating.
func _ritual(board: Dictionary) -> void:
	await _click(board["ritual"])
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "the Ritual waits for its Swamp")
	await _click(board["swamps"][0])
	assert_eq((board["ritual"] as CardInstance).zone, Mtg.Zone.STACK, "the referee cast the Ritual")
	await _resolve()
	assert_eq(_pool().total_of(B), 3, "{B}{B}{B} floating at the referee")
	assert_eq(_shown(B), "3")


## Both Specters, the mana chosen: B, B and an Island, then the last B, a
## Swamp and an Island. [param shift]: each cast by Shift+click.
func _both_specters(board: Dictionary, shift: bool) -> void:
	await _ritual(board)
	var first: CardInstance = board["specters"][0]
	if shift: _shift(true)
	await _click(first)
	_shift(false)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "waits although the pool could pay")
	assert_eq(first.zone, Mtg.Zone.HAND)
	assert_eq(_pool().aside_of(B), 3, "the referee set the three black aside")
	assert_eq(_prompt(), "CASTING: Hypnotic Specter, Tap {1}{B}{B}")
	assert_eq(_shown(B), "3", "the panel shows what waits to be given")
	await _click_pool(B)
	assert_eq(_prompt(), "CASTING: Hypnotic Specter, Tap {1}{B}")
	assert_eq(_shown(B), "2", "one black given to the Specter")
	await _click_pool(B)
	assert_eq(_prompt(), "CASTING: Hypnotic Specter, Tap {1}")
	await _click(board["islands"][0])
	assert_eq(first.zone, Mtg.Zone.STACK, "B, B and an Island: cast")
	assert_eq(screen.mode, DuelScreen.Mode.NORMAL)
	assert_eq(_pool().total_of(B), 1, "the third black still floats")
	assert_false(_pool().has_aside(), "nothing waits aside once the cast is made")
	assert_eq(_shown(B), "1")
	await _resolve()
	var second: CardInstance = board["specters"][1]
	if shift: _shift(true)
	await _click(second)
	_shift(false)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	await _click_pool(B)
	await _click(board["swamps"][1])
	assert_eq(_prompt(), "CASTING: Hypnotic Specter, Tap {1}")
	await _click(board["islands"][1])
	assert_eq(second.zone, Mtg.Zone.STACK, "the last black, a Swamp and an Island")
	await _resolve()
	assert_eq(first.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(second.zone, Mtg.Zone.BATTLEFIELD, "both Specters on the battlefield")
	assert_eq(_pool().total(), 0)
	assert_eq(refusals.filter(func(r: String) -> bool: return not MtgGame.is_unpaid_refusal(r)), [],
		"no refusal but the unpaid ones that park a cast")
	assert_eq(unsent, [], "every command was a protocol-34 command")
	assert_eq(_sent("spend").size(), 3, "three black given from the pool")
	for spend: Dictionary in _sent("spend"):
		assert_eq(int(spend.color), B)
		assert_eq(int(spend.count), 1)
	assert_true(_sent("submit").any(func(a: Dictionary) -> bool: return a.get("hand", false) == true))


# --------------------------------------------- the switch on: both seats --

func test_a_guest_with_the_switch_casts_both_specters() -> void:
	Settings.set_value(KEY, true)
	var board := await _issue_board(1)
	await _both_specters(board, false)


func test_the_hosts_own_seat_with_the_switch_casts_both_specters() -> void:
	Settings.set_value(KEY, true)
	var board := await _issue_board(0)
	await _both_specters(board, false)


# ------------------------------------------ Shift+click, the switch off --

func test_a_guests_shift_click_casts_both_specters() -> void:
	var board := await _issue_board(1)
	await _both_specters(board, true)


func test_the_hosts_shift_click_casts_both_specters() -> void:
	var board := await _issue_board(0)
	await _both_specters(board, true)


# ----------------------------------------------------- the switch off: today --

func test_switch_off_a_guest_plays_exactly_as_before() -> void:
	var board := await _issue_board(1)
	await _ritual(board)
	var first: CardInstance = board["specters"][0]
	await _click(first)
	assert_eq(first.zone, Mtg.Zone.STACK, "cast at once from the pool")
	assert_eq(_pool().total(), 0, "floating mana pays first: all three black went")
	await _resolve()
	var second: CardInstance = board["specters"][1]
	await _click(second)
	assert_eq(second.zone, Mtg.Zone.HAND, "one Swamp cannot pay {B}{B}")
	assert_ne(screen.mode, DuelScreen.Mode.PAYING)
	assert_eq(_sent("spend"), [], "no spend")
	for submit: Dictionary in _sent("submit"):
		assert_eq(submit.keys(), ["op", "targets"], "the submit exactly as protocol 33 sent it")


func test_switch_off_the_pool_panel_does_not_answer_a_click() -> void:
	var board := await _issue_board(0)
	g.players[0].mana_pool.add(U, 1)
	_publish()
	await _settle()
	await _click(board["specters"][0])
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	assert_eq(_prompt(), "CASTING: Hypnotic Specter, Tap {B}{B}", "the blue paid the generic at once")
	await _click_pool(U)
	assert_eq(_sent("spend"), [], "nothing sent")
	assert_eq(_prompt(), "CASTING: Hypnotic Specter, Tap {B}{B}")


# --------------------------------------------------------------- the rest --

func test_escape_gives_everything_back_at_the_referee() -> void:
	Settings.set_value(KEY, true)
	var board := await _issue_board(1)
	await _ritual(board)
	await _click(board["specters"][0])
	await _click_pool(B)
	await _click(board["islands"][0])
	assert_true(_pool().has_aside(), "two black still wait aside")
	screen._on_cancel()
	await _settle()
	assert_eq(screen.mode, DuelScreen.Mode.NORMAL)
	assert_eq(screen._pending_card, null)
	assert_true(g.stack.is_empty())
	assert_false(_pool().has_aside(), "the referee gave everything back")
	assert_eq(_pool().amount_of(B), 3, "all three black spendable again")
	assert_eq(_pool().amount_of(U), 1, "and the Island's blue floats")
	assert_eq(_shown(B), "3")
	assert_eq(_shown(U), "1")


func test_a_double_click_pays_automatically_under_the_switch() -> void:
	Settings.set_value(KEY, true)
	var board := await _issue_board(1)
	await _ritual(board)
	var first: CardInstance = board["specters"][0]
	await _click(first)                     # the first click of the pair
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	screen._auto_cast(_local(first))        # the second
	await _settle()
	assert_eq(first.zone, Mtg.Zone.STACK, "paid automatically")
	assert_eq(_pool().total(), 0, "floating mana first, as the double-click always paid")
	for land: CardInstance in board["islands"] + [board["swamps"][1]]:
		assert_false(land.tapped, "no land was needed")
	assert_eq(_sent("autopay").size(), 1)


func test_a_double_click_on_a_colour_gives_all_it_can() -> void:
	Settings.set_value(KEY, true)
	var board := await _issue_board(1)
	await _ritual(board)
	var first: CardInstance = board["specters"][0]
	await _click(first)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	assert_eq(_shown(B), "3")
	await _click_pool(B, true)
	assert_eq(first.zone, Mtg.Zone.STACK, "{1}{B}{B} from three black")
	assert_eq(_pool().total(), 0)
	assert_eq(_sent("spend").map(func(a: Dictionary) -> int: return int(a.count)), [3], "all three in one spend")


func test_the_double_clicks_second_press_waits_for_the_host() -> void:
	# The mouse's own pair: a press, and a double press before the host has
	# answered the first — all of the colour once it has.
	Settings.set_value(KEY, true)
	var board := await _issue_board(0)
	await _ritual(board)
	var first: CardInstance = board["specters"][0]
	await _click(first)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	_press_pool(B)
	_press_pool(B, true)
	await _settle()
	assert_eq(first.zone, Mtg.Zone.STACK, "{1}{B}{B} from three black")
	assert_eq(_pool().total(), 0)
	assert_eq(_sent("spend").map(func(a: Dictionary) -> int: return int(a.count)), [1, 2],
		"one, then the rest")


func test_the_pool_menu_spends_one_mana() -> void:
	Settings.set_value(KEY, true)
	var board := await _issue_board(1)
	await _ritual(board)
	await _click(board["specters"][0])
	screen._open_mana_menu(Vector2.ZERO)
	var black := screen._mana_menu.get_item_index(0)
	var blue := screen._mana_menu.get_item_index(1)
	assert_false(screen._mana_menu.is_item_disabled(black), "Spend 1 mana: black is live")
	assert_true(screen._mana_menu.is_item_disabled(blue), "no blue floats")
	screen._mana_menu.hide()
	screen._on_mana_menu_chosen(0)
	await _settle()
	assert_eq(_prompt(), "CASTING: Hypnotic Specter, Tap {1}{B}")


func test_an_ability_waits_for_its_mana() -> void:
	Settings.set_value(KEY, true)
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()
	var dragon := put_battlefield(1, "Shivan Dragon")
	put_battlefield(1, "Mountain")
	g.players[1].mana_pool.add(R, 2)
	_screen(1)
	await _settle()
	await _click(dragon)
	assert_true(screen._ability_menu.visible, "the Dragon's menu")
	screen._ability_menu.hide()
	screen._on_ability_chosen(0)
	await _settle()
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "the pump waits for its mana")
	assert_eq(_prompt(), "ACTIVATING: Shivan Dragon, Tap {R}")
	assert_eq(_shown(R), "2")
	await _click_pool(R)
	assert_eq(g.stack.size(), 1, "the firebreathing is on the chain")
	assert_eq(_pool().total_of(R), 1)
	assert_eq(_shown(R), "1")


func test_shift_on_a_permanent_carries_to_its_menu() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var dragon := put_battlefield(0, "Shivan Dragon")
	g.players[0].mana_pool.add(R, 1)
	_screen(0)
	await _settle()
	_shift(true)
	await _click(dragon)
	_shift(false)
	screen._ability_menu.hide()
	screen._on_ability_chosen(0)
	await _settle()
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "the pump waits for its mana")
	assert_true(g.stack.is_empty())
	screen._on_cancel()
	await _settle()
	await _click(dragon)
	screen._ability_menu.hide()
	screen._on_ability_chosen(0)
	await _settle()
	assert_eq(g.stack.size(), 1, "a plain click: the pool pays, as today")


func test_an_x_spell_is_paid_by_hand() -> void:
	Settings.set_value(KEY, true)
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()
	var mountain := put_battlefield(1, "Mountain")
	var victim := put_battlefield(0, "Grizzly Bears")
	g.players[1].mana_pool.add(R, 3)
	var disintegrate := give_hand(1, "Disintegrate")
	_screen(1)
	await _settle()
	await _click(disintegrate)
	assert_not_null(screen._x_dialog, "X is asked")
	if screen._x_dialog == null:
		return
	screen._x_spin.value = 2
	screen._on_x_confirmed()
	await _settle()
	await _click(victim)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	assert_eq(_prompt(), "CASTING: Disintegrate, Tap {2}{R}")
	await _click_pool(R)
	await _click_pool(R)
	await _click(mountain)
	assert_eq(g.stack.size(), 1, "X = 2 from two red and the Mountain")
	if g.stack.size() == 1:
		assert_eq(g.stack[0].x_value, 2)
	assert_eq(_pool().total_of(R), 1, "the third red still floats")


# ------------------------------------- issue #64: the pool asks by itself --

## The switch off, no Shift: a pool that leaves a choice waits for the seat's
## color here too, its own part asked back from the referee first.
func _pool_asks(at: int) -> void:
	var board := await _issue_board(at)
	_pool().add(B, 3)
	_pool().add(R, 1)
	_publish()
	await _settle()
	var specter: CardInstance = board["specters"][0]
	await _click(specter)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "seat %d is asked" % at)
	assert_eq(_sent("submit")[0].get("hand"), true)
	assert_eq(_sent("spend"), [{"op": "spend", "color": B, "count": 2}], "the {B}{B} given at once")
	assert_eq(_prompt(), "CASTING: Hypnotic Specter, Tap {1} (click a color in your mana pool)")
	assert_eq([_shown(B), _shown(R)], ["1", "1"])
	await _click_pool(R)
	assert_eq(specter.zone, Mtg.Zone.STACK)
	assert_eq([_pool().amount_of(B), _pool().amount_of(R), _pool().has_aside()], [1, 0, false])
	assert_eq(unsent, [])


func test_the_pool_asks_the_host_where_it_leaves_a_choice() -> void:
	await _pool_asks(0)


func test_the_pool_asks_a_guest_where_it_leaves_a_choice() -> void:
	await _pool_asks(1)


func test_a_double_click_still_pays_by_itself_with_a_choice_left() -> void:
	var board := await _issue_board(1)
	_pool().add(B, 3)
	_pool().add(R, 1)
	_publish()
	await _settle()
	var specter: CardInstance = board["specters"][0]
	screen._auto_cast(_local(specter))
	await _settle()
	assert_eq(specter.zone, Mtg.Zone.STACK)
	assert_eq(_pool().total(), 1)
	assert_false(_pool().has_aside())
	assert_eq(_sent("spend"), [])


# ------------------------------- issue #67: which target, and the table seen --

## Man-o'-War's question at a LAN seat: each line says what is seen of its
## creature, and the window folds away and comes back with the same question.
func test_a_questions_lines_and_its_fold_at_a_lan_seat() -> void:
	CardPacks.set_enabled(PortalPack.ID, true)
	await _issue_board(1)
	var small := put_battlefield(0, "Grizzly Bears")
	var big := put_battlefield(0, "Grizzly Bears")
	big.counters["+1/+1"] = 2
	g.recalculate()
	var dragon := give_hand(1, "Fire Dragon")
	add_mana(1, R, 9)
	assert_ok(g.cast_spell(1, dragon, []))
	assert_ok(g.pass_priority(1))
	assert_ok(g.pass_priority(0))
	assert_not_null(g.awaiting_choice, "control: it asks")
	_publish()
	await _settle()
	var lines: Array = Array(screen.game.awaiting_choice.options)
	assert_true(lines.has("Grizzly Bears — opponent's #%d (2/2)" % _local(small).id), str(lines))
	assert_true(lines.has("Grizzly Bears — opponent's #%d (4/4)" % _local(big).id), str(lines))
	assert_eq(DuelScreen.choice_question(screen.game.awaiting_choice), "Select target creature. Fire Dragon deals 0 damage.")
	var at := lines.find("Grizzly Bears — opponent's #%d (4/4)" % _local(big).id)
	assert_eq(DuelScreen.choice_line_card(screen.game.awaiting_choice, at), _local(big), "the board's own card beside the list")
	if screen._choice_overlay == null:
		screen._build_choice_overlay(screen.game.awaiting_choice)
	screen._fold_question(true)
	_publish()
	await _settle()
	assert_true(screen.question_folded(), "the same question again leaves it aside")
	assert_eq(screen._pass_button.text, "Answer")
	commands.clear()
	await _click(small)
	screen._on_done()
	assert_false(screen.question_folded())
	assert_eq(commands, [], "nothing was sent")
	screen._on_choice_option(at)
	await _settle()
	assert_eq(g.stack.back().targets[0].instance_id, big.id)
	CardPacks.set_enabled(PortalPack.ID, false)
