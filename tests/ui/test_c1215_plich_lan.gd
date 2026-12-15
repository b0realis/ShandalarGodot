extends GameTest
## THE LICH REGISTER, THE REGISTERS' CUE CARDS AND THE NEW SOUND CUES AT A LAN
## TABLE (SGManalink; the duel-screen campaign of 2026-12-15). A seat at a
## network table — the host's own and a guest's alike — sees what a local
## table sees: the Lich picture and the cards in play on a Lich'd player's
## register, the hints in 1997's words, and hears the cues the referee
## sends. The register's number is the REFEREE's count
## (`presentation.players[i].lich_cards`): a seat's view does not say which
## permanents are tokens, so the seat's own count would include them.
##
## THROUGH THE WIRE, NO SOCKET — the fixture of
## `tests/ui/test_c1208i_flan_table.gd`: the networked screen
## ([SgDuelView]) is shown the host's state as [SgLocalClient] would show
## it — encoded, decoded and checked ([method SgViewProtocol.valid]) — by a
## real [SgLocalServer] whose only stand-in is its transport. Nothing
## listens, nothing connects.

const CUES_KEY := "ShowCueCards"

var _had_picture := false
var _kept_picture: Variant = null
var _had_cues := false
var _kept_cues: Variant = null


## The skin's Lich picture and the player's `Show cue cards`, kept so each
## test can lend its own and hand them back.
func _keep_the_players_own() -> void:
	_had_picture = GameSkin._texture_cache.has(LichRegister.SKIN_KEY)
	_kept_picture = GameSkin._texture_cache.get(LichRegister.SKIN_KEY)
	_had_cues = Settings.has_value(CUES_KEY)
	_kept_cues = Settings.get_value(CUES_KEY, null) if _had_cues else null
	Settings.clear_value(CUES_KEY)


func _give_back_the_players_own() -> void:
	if _had_picture:
		GameSkin._texture_cache[LichRegister.SKIN_KEY] = _kept_picture
	else:
		GameSkin._texture_cache.erase(LichRegister.SKIN_KEY)
	if _had_cues:
		Settings.set_value(CUES_KEY, _kept_cues)
	else:
		Settings.clear_value(CUES_KEY)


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
	_keep_the_players_own()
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
	assert_eq(server._command(1, {"op": "host", "name": "Lich table", "decks": "own", "deck": {}}, 0), "")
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
	_give_back_the_players_own()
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


## A stand-in Lich picture under the skin's key (taken back after the test).
func _lend_picture() -> Texture2D:
	var size: Vector2i = GameSkin.SIZES[LichRegister.SKIN_KEY]
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.1, 0.3, 0.1))
	var picture := GameSkin.texture_of(image, size)
	GameSkin._texture_cache[LichRegister.SKIN_KEY] = picture
	return picture


## Seat 1 under a Lich: the Lich, two Swamps and a creature token. Its
## price is paid (the fixture puts it into play, which pays it).
func _lich_for_seat_1() -> void:
	put_battlefield(1, "Lich")
	put_battlefield(1, "Swamp")
	put_battlefield(1, "Swamp")
	g.create_token(1, CardRegistry.get_card("Grizzly Bears"))
	put_battlefield(0, "Forest")
	assert_eq(g.players[1].life, 0, "the Lich took its controller's life total")


func _worn(pid: int) -> Texture2D:
	var box := screen._life_buttons[pid].get_theme_stylebox("normal") as StyleBoxTexture
	return box.texture if box != null else null


func test_a_guest_under_a_lich_sees_the_lich_register_with_the_referees_count() -> void:
	var picture := _lend_picture()
	_lich_for_seat_1()
	_screen(1)
	await _settle()
	# The guest's own seat is the lower one on its screen.
	assert_true(LichRegister.is_liched(screen.game, 0), "the Lich is on the guest's table")
	assert_true(screen._lich_register_up(0))
	assert_eq(_worn(0), picture, "the register wears the Lich picture")
	assert_eq(screen._life_buttons[0].text, "3",
		"the Lich and two Swamps — the referee's count, which leaves the token out")
	assert_eq(LichRegister.cards_in_play(screen.game, 0), 4,
		"control: the view does not say the fourth permanent is a token")
	assert_eq(screen._life_buttons[0].tooltip_text,
		"Your life points (you are Lich'd)\nCards in play: 3")
	# The host's register, above, is a life register.
	assert_false(screen._lich_register_up(1))
	assert_eq(screen._life_buttons[1].text, "20")
	assert_eq(screen._life_buttons[1].tooltip_text,
		"%s's life points" % screen.config.seat_name(1))


func test_the_host_sees_the_guests_lich_register() -> void:
	var picture := _lend_picture()
	_lich_for_seat_1()
	_screen(0)
	await _settle()
	assert_true(screen._lich_register_up(1), "the opponent's register")
	assert_eq(_worn(1), picture)
	assert_eq(screen._life_buttons[1].text, "3")
	assert_eq(screen._life_buttons[1].tooltip_text,
		"%s's life points (opponent is Lich'd)\nCards in play: 3" % screen.config.seat_name(1))
	assert_eq(screen._life_buttons[0].text, "20")
	assert_eq(screen._life_buttons[0].tooltip_text, "Your life points")


func test_the_number_follows_the_referees_table() -> void:
	_lend_picture()
	_lich_for_seat_1()
	_screen(1)
	await _settle()
	assert_eq(screen._life_buttons[0].text, "3")
	g.sacrifice_permanent(g.find_on_battlefield(1, "Swamp"))
	_publish()
	await _settle()
	assert_eq(screen._life_buttons[0].text, "2")


func test_a_seat_without_the_picture_keeps_its_life_register() -> void:
	GameSkin._texture_cache[LichRegister.SKIN_KEY] = null
	_lich_for_seat_1()
	_screen(1)
	await _settle()
	assert_false(screen._lich_register_up(0))
	assert_eq(screen._life_buttons[0].text, "0", "the life total, as before")
	assert_eq(screen._life_buttons[0].tooltip_text,
		"Your life points (you are Lich'd)\nCards in play: 3", "the hint is words")


func test_poison_and_the_mana_rows_are_named_at_a_lan_seat() -> void:
	g.add_poison(0, 2)
	_screen(1)
	await _settle()
	var host := screen.config.seat_name(1)
	assert_eq(screen._life_buttons[1].tooltip_text, "%s's life points and poison counters" % host)
	assert_eq(screen._life_buttons[0].tooltip_text, "Your life points")
	var black := Vector2(40, DuelScreen.POOL_ROW_TOP + DuelScreen.POOL_ROW_STEP * 0.5)
	assert_eq(screen._pool_cue_at(black, 0), "Your mana pool: amount of Black")
	assert_eq(screen._pool_cue_at(black, 1), "%s's mana pool: amount of Black" % host)
	DuelOptions.set_toggle(CUES_KEY, false)
	_publish()
	await _settle()
	assert_eq(screen._life_buttons[0].tooltip_text, "", "Show cue cards off")
	assert_eq(screen._pool_cue_at(black, 0), "")


func test_a_guest_hears_the_new_cues() -> void:
	var bears := put_battlefield(0, "Grizzly Bears")
	_screen(1)
	await _settle()
	var audio: DuelAudio = screen._audio
	audio.recent.clear()
	g.shuffle_library(0)
	g.add_counters(bears, "+1/+1", 1)
	g.change_control(bears, 1)
	g.exile_permanent(bears)
	_publish()
	await _settle()
	for cue in ["sfx_shuffle", "sfx_counter", "sfx_control", "sfx_exile"]:
		assert_has(audio.recent, cue, "the guest is played %s" % cue)
