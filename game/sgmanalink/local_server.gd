class_name SgLocalServer
extends Node
## [QoL] Volatile loopback/LAN referee. Not a public authentication service.
## Access and resume capabilities live in memory, never game settings or duel logs.
## LAN binds one private IPv4 address, uses TLS, and never opens router ports.

## Sockets, like sessions, have room for a whole field twice over: after a
## network blip every client reconnects while its half-open socket still
## holds a slot until the kernel gives it up, and a +4 headroom let three of
## forty-one back in (2026-10-02). A resumed session closes its old socket.
##
## THE SPARE SOCKETS (the bug campaign c12, h6-1): there are
## [constant SPARE_CONNECTIONS] more sockets than sessions, so a player who
## arrives at a full host still gets far enough in to read
## [constant HOST_FULL] at the hello. Before, the two limits were equal, and
## a full host dropped the connection at the door, before a word could
## travel: the player read "Host unavailable… reconnecting" forever.
## THIS HOST'S PUBLIC RECORD OF A TABLE STOPPED (2026-12-04): the
## referee in this process could not write it ([signal
## SgPracticeMatch.record_failed]). The lobby of this same process tells
## the host player ([method SgLobby._on_record_failed]); nothing goes on
## the wire.
signal record_failed(room_id: String, message: String)

const MAX_SESSIONS := SgTournament.MAX_PLAYERS * 2 + 8
const SPARE_CONNECTIONS := 8
const MAX_CONNECTIONS := MAX_SESSIONS + SPARE_CONNECTIONS
const MAX_ROOMS := SgTournament.MAX_PLAYERS / 2
const ACK_WINDOW := 128
const RECONNECT_GRACE_MS := 300000
const LOBBY_GRACE_MS := 30000
## What a new guest reads when every session is taken and none can be
## reclaimed.
const HOST_FULL := "Host is full. Wait for a seat to become available, then reconnect."
## ONE COMPUTER, A FEW SEATS (the bug campaign c12, h6-1). An open host
## publishes its invitation to the whole LAN, and one machine holding it
## could open session after session: 87 idle ones filled a host, and the
## next real player was turned away. On a LAN host, one address may hold
## [constant SEATS_PER_ADDRESS] sessions that hold anything (a live
## connection, a table, a tournament entry) and may register as many
## tournament entrants. The host's own machine ([member own_addresses]) is
## not counted: its lobby and any second window are the organiser's.
const SEATS_PER_ADDRESS := 4
const ADDRESS_FULL := "This computer already holds as many seats at this host as one computer may (%d). Close another connection to this host, then reconnect."
const ENTRIES_FULL := "This computer has already registered as many entrants as one computer may (%d)."
## THE IDLE SEAT GIVES WAY (h6-1): when every session is taken, a newcomer
## takes the place of the connected session that has sent no command for
## longest, at least [constant IDLE_RECLAIM_MS], holding no table and no
## tournament seat, and not on the host's own machine. That guest reads
## why. A connected session used to be kept for as long as it stayed
## connected, however idle.
const IDLE_RECLAIM_MS := LOBBY_GRACE_MS
const IDLE_RECLAIMED := "The host was full and this connection had been idle, so its place went to another player. Connect again when a seat is free."
## What Export MPN reads when the host has no public record of the duel
## to send (h5-5). It used to say "Export before leaving the finished
## table" to a player still sitting at it.
const MPN_UNAVAILABLE := "The host has no public record of this duel to send."
## What a seat reads when the referee's view of its duel fails the wire
## validator its own client runs (see [method _room_game]).
const VIEW_REFUSED := "The host could not send this duel's table: it failed its own check (a host bug; the host's log names the room). Connection stopped."
## A game action refused while either seat is disconnected (the other
## seat keeps its chair for [constant RECONNECT_GRACE_MS]): the referee's
## pipe (DeckLab/referee.gd) holds such an answer instead of counting it.
const SEAT_AWAY := "Waiting for the other player to reconnect."
## A hello whose access code is not this host's.
const INVALID_INVITATION := "Invalid invitation. Ask the host for a current invitation."
## A HOST THAT CLOSES TELLS ITS GUESTS (robustness campaign 2026-10-12):
## what every connected guest reads when [method stop] closes the host, and
## the WebSocket close code that carries it — read by the guest even when
## the fatal message and the close land in one poll (the socket then drops
## the message unread).
const HOST_CLOSED := "The host closed its tables."
const HOST_CLOSED_CODE := 4002
## A seat resumed at a host that has restarted since: the old invitation's
## access code is gone with the old process, and so is the seat.
const HOST_RESTARTED := "The host restarted; this seat is gone. Ask the host for the new invitation."
## A HANDSHAKE IS CHECKED BEFORE IT IS POLLED (robustness campaign
## 2026-10-12; see [method _handshake_fair]): the host's own polling time a
## connection may spend in its WebSocket handshake, the bytes it may send
## before that handshake is done (Godot's socket reads 4 KB of upgrade
## headers, then prints an error on every poll), the host's polling time
## before its hello, and how many such unfinished connections one address
## may hold at once.
const HANDSHAKE_MS := 1500
const HANDSHAKE_BYTES := 4096
const HELLO_MS := 5000
const PENDING_PER_ADDRESS := 16
## How long a told TLS guest's connection is kept open for it to read why
## (see [method _tell_closing]), and how long a host being freed still
## waits for those guests.
const CLOSING_MS := 1000
const CLOSING_WAIT_MS := 150
var port := 0
var access_code := ""
var _listener := TCPServer.new()
var _peers: Dictionary = {}
var _sessions: Dictionary = {}
var _tokens: Dictionary = {}
var _rooms: Dictionary = {}
var _next_peer := 1
var _next_session := 1
var _next_room := 1
var lan_address := ""
## THE OPEN TABLE (2026-09-18): an open host publishes its invitation in
## its LAN advert, so any player on the LAN joins from the Game Browser.
## Invitation-only keeps the 2026-09-17 rule: the secret travels by hand.
var open_to_lan := true
var lan_certificate: X509Certificate
var _lan_pem := ""
var discovery: SgLanDiscovery
var discovery_error := OK
var _tls_options: TLSOptions
var _view_cache: Dictionary = {}
## Session id -> {room, serial}: the newest journal line of that room this
## connection has been sent ([method _journal_news]); forgotten at its hello.
var _journal_sent: Dictionary = {}
var _pending_publish: Dictionary = {}
var _flush_queued := false
var tournament: SgTournamentHost
var _bot_due: Dictionary = {}
var _bot_cursor := 0
# Test-only pacing override; never accepted from a network command.
var bot_pace_override := -1
## [QoL] THE READING PAUSE AT A BOT TABLE (0.60.13 bug campaign, h4-1): a
## computer seat's newly shown spell or ability stands this long before the
## bot's next step — the local screen's two seconds
## (`DuelScreen.OPPONENT_ACTION_SECONDS`, the 0.60.9 notice), which the
## seats' views name on the bar meanwhile. The bot used to step at its pace
## (350 ms by default) whatever it had just cast, so an unanswerable Swords
## to Plowshares resolved before it could be read. Counted from the step
## that showed it, per stack object; a table of two bots and the tests' zero
## pace keep their speed, as demo play and zero-pace tools do locally.
const BOT_READING_MS := 2000
## [s30] THE COMPUTER ANSWERS A PERSON'S OWN TURN AT A THIRD OF ITS PACE
## (smoothness campaign 2026-12-16, slan-4): a local table waits the pace
## times `DuelScreen.DWELL_QUIET` (s30's 100 ms of 300, "the active player
## is YOU") for the computer's answer while the person's turn is on, and
## the whole pace on the computer's own turn. The host waited the whole
## pace before every pass: a quiet turn of the person's took 3.2 s at the
## default pace against the local table's 1.05 s.
const BOT_QUIET_DWELL := 1.0 / 3.0
## The bot seats' objects on each table's chain, by room id: {object id: true}.
var _bot_reading: Dictionary = {}
## When each table's bot may step at its pace alone, by room id: its last
## step's time plus the pace — the floor [method hurry_reading] keeps.
var _bot_paced: Dictionary = {}
## [QoL] THE COMPUTER SEAT THINKS ON A THREAD OF ITS OWN AT A LAN TABLE TOO
## (the owner, 2026-12-16, on the smoothness campaign's open item slan-5:
## "implement it"). A computer seat's decision ([method AiPlayer.act],
## through [method SgBotPlayer.step]) ran inside [method poll], on the
## host's drawing thread: Wizard decisions of up to 148 ms on ordinary
## boards and seconds on very wide ones froze the host's whole window and
## every other table it referees. Where a local table thinks on a thread
## ([method ThinkGate.available]: the Options switch, a build with threads,
## two cores at least) the host now runs each such decision on a thread of
## its own ([method _think]) and goes on polling, answering and drawing.
##
## ONE OWNER PER GAME, as [ThinkGate] has it. While a room's decision runs,
## this thread never reads or writes that room's match, game, journal,
## views, record or handles:
##  - THE SNAPSHOT: its seats are served the views taken just before the
##    decision started, the hall reads its table's life, turn and step from
##    the same moment ([method table_summary]), and its duel is not over
##    while it thinks ([method room_finished]);
##  - HELD COMMANDS: a command of a seat of that table (a concession, a mana
##    mark, a pass, an abandon) waits, unanswered, and runs here once the
##    decision has landed, in the order they came — acknowledged then, so
##    the revision rules say what they always said ("The room changed.
##    Please try again." when the computer moved meanwhile; a concession and
##    a mark are taken whatever moved). A tournament command, which may read
##    or end any table, waits until no table thinks, and no new decision
##    starts meanwhile ([member _after_thinking]). A disconnected seat of a
##    thinking table expires once the decision has landed;
##  - THE SIGNALS: the referee's own handlers of the game's signals (its
##    journal, public record and handles) run on the decision's thread, as
##    the Deck Lab's records do; a record's failure, which reaches the
##    host's lobby, is kept and told on this thread ([method
##    _record_failed_in]).
## THE LANDING ([method _land]) does here what the synchronous path does
## right after a step ([method _stepped]): the next wait counted from the
## poll that started it, the reading pause, the revision, the tournament's
## result, the publish; then the held commands. The same seed and the same
## commands make the same duel: only the timing differs. The opening's
## order and mulligan, and a step with no decision in it, stay here
## ([method SgBotPlayer.thinks]). [method stop] waits for every decision
## first ([method settle_bots]). Test-settable; never from a network command.
var bot_threads := ThinkGate.available()
## How many decisions may run at once: one core stays the host's own. The
## other tables wait their turn in [method _poll_bots]' round, and a poll
## starts one decision's thread at most (campaign 2026-12-22, bduel-3).
var bot_thread_limit := maxi(1, OS.get_processor_count() - 1)
## Room id -> the decision running for it ([method _think]): `thread`, the
## `match` it decides for, the poll's `now` and `pace` it started at, the
## seats' `views` and `refused` marks, the `record` id, the hall's `table`
## line, and the commands `held` for it.
var _thinking: Dictionary = {}
## Tournament commands that wait until no table thinks, in arrival order.
var _after_thinking: Array = []
## Record failures raised on a decision's thread, `[room id, message]`, kept
## for this thread ([method _tell_held_failures]); guarded by the lock.
var _held_failures: Array = []
var _failures_lock := Mutex.new()
## Whether the caches a decision's thread reads have been filled here
## ([method _warm_shared_reads]).
var _shared_reads_warm := false
## Encrypted connections told [constant HOST_CLOSED], kept open until the
## guest has read it: [{socket, until}] (see [method _tell_closing]).
var _closing: Array = []
## The host's own machine on a LAN host: loopback and the address it
## listens on, never counted per address (h6-1). A test empties it to play
## a LAN neighbour from loopback; no network command reaches it.
var own_addresses := PackedStringArray()
## Tournament entrants registered from each counted address, this event
## (h6-1): an entry outlives its session, so a count of live sessions
## alone would let one computer register again after every abandon.
var _entries_from: Dictionary = {}
## THE COMMUNITY CARDS THIS HOST SENDS (2026-11-17): a guest whose cards
## differ gets them from the lobby ([SgCardTransfer], [method _transfer]).
## Read from this game's own scan once per pool; a test's host stands in
## its own `{name, path, spec}` rows here. No network command reaches it.
var community_rows: Array = []
var _shelf: Array = []
var _shelf_revision := -1
## The list a guest reads, made once per pool.
var _list_reply: Dictionary = {}
## The zips sent this pool, `{name, bytes}`, the latest last, at most
## [constant SENDING_BYTES] in all: one card's bytes stay the same for every
## chunk of it, and a card of a set zip is packed once, not on each request
## ([method CommunityCards.zip_bytes_of] packs it anew each time).
const SENDING_BYTES := 64 * 1024 * 1024
var _sending: Array = []
var _sending_size := 0
## The ports hosted in THIS process ([method hosts_port]): a client leaving
## the tree does not wait for a host that cannot poll meanwhile.
static var _listening: Dictionary = {}


## Whether a host in this process listens on [param local_port].
static func hosts_port(local_port: int) -> bool:
	return local_port != 0 and _listening.has(local_port)


## Local organiser entry point, deliberately not a remote command. A visitor
## knowing the shared invitation does not acquire organiser authority.
func open_tournament(options: Dictionary, resume_code: String, folder: String, restore_path := "") -> String:
	var sid := int(_tokens.get(resume_code.sha256_text(), 0))
	if not _connected(sid): return "Connect the organiser to this host first."
	if not _rooms.is_empty() or (tournament != null and tournament.event.phase in ["registration", "running"]):
		return "Finish or cancel the existing tables and tournament first."
	var candidate := SgTournament.new()
	var error := candidate.configure(options) if restore_path.is_empty() \
		else candidate.restore(SgTournamentStore.read_checkpoint(restore_path))
	if not error.is_empty(): return error
	var bot_seats := 0
	for player: Dictionary in candidate.entrants:
		if player.has("bot") and not player.withdrawn: bot_seats += 1
	if _sessions.size() + bot_seats > MAX_SESSIONS:
		return "Not enough free host seats to restore every computer player. Close unused guest connections and try again."
	if SgTournamentStore.save(candidate, folder) != OK: return "Cannot save tournament progress. Check the tournaments folder."
	if tournament != null:
		remove_child(tournament)
		tournament.queue_free()
	tournament = SgTournamentHost.new()
	tournament.event = candidate
	tournament.organiser = sid
	tournament.folder = folder
	_entries_from.clear()
	add_child(tournament)
	tournament.restore_bots()
	_publish()
	return ""


## Local organiser entry point, like [method open_tournament]: the host's
## own lobby takes the chair of a live event whose organiser session is gone
## — vacated by an abandon, or disconnected past any hope of its resume code
## — with a session it holds right now. Nothing at the tables moves. A
## connected organiser is never displaced; a visitor never reaches this.
func reclaim_tournament(resume_code: String) -> String:
	var sid := int(_tokens.get(resume_code.sha256_text(), 0))
	if not _connected(sid): return "Connect the organiser to this host first."
	# A finished or cancelled event is still this host's until closed: its
	# chair is taken back too, so Close is reachable (2026-10-02).
	if tournament == null: return "No tournament is under way on this host."
	if sid == tournament.organiser: return "This session already holds the tournament."
	if _connected(tournament.organiser): return "The organiser is still connected."
	tournament.organiser = sid
	tournament.event.revision += 1
	_publish()
	return ""


## [param discovery_port] exists so a test — or a second service on one
## development machine — need not take the single system-wide UDP 17898;
## [method SgLanDiscovery.advertise] already carries it for that reason.
## A player's host always uses the default.
func start_lan(address: String, requested_port := 17897, visible := true, nickname := "",
	discovery_port := SgLanDiscovery.PORT, open := true) -> Error:
	if OS.has_feature("web") or _listener.is_listening():
		return ERR_UNAVAILABLE
	if not SgLanInvite.address(address) or not IP.get_local_addresses().has(address) \
		or not SgProtocol.integer(requested_port, 0, 65535) or not SgProtocol.nickname(nickname):
		return ERR_INVALID_PARAMETER
	var crypto := Crypto.new()
	var key := crypto.generate_rsa(2048)
	if key == null:
		return ERR_CANT_CREATE
	# Wide clock tolerance; the key and invitation die when the host stops.
	var certificate := crypto.generate_self_signed_certificate(key,
		"CN=" + SgLanInvite.COMMON_NAME + ",O=SGManalink,C=XX", "20200101000000", "20400101000000")
	if certificate == null:
		return ERR_CANT_CREATE
	var pem := SgLanInvite.public_pem(certificate)
	if pem.is_empty():
		return ERR_CANT_CREATE
	var result := _listener.listen(requested_port, address)
	if result != OK:
		return result
	lan_address = address
	own_addresses = PackedStringArray(["127.0.0.1", address])
	lan_certificate = certificate
	_lan_pem = pem
	_tls_options = TLSOptions.server(key, certificate)
	port = _listener.get_local_port()
	_listening[port] = true
	CardPacks.lock_catalogue(self)
	access_code = crypto.generate_random_bytes(32).hex_encode()
	if not SgProtocol.token(access_code):
		stop()
		return ERR_CANT_CREATE
	open_to_lan = open
	if visible:
		discovery = SgLanDiscovery.new()
		add_child(discovery)
		var advert := {"address": address, "port": port,
			"name": nickname if not nickname.is_empty() else "Guest host",
			"fingerprint": pem.sha256_text(), "rooms": 0, "tables": [],
			"access": "open" if open else "invitation",
			"build": SgCompatibility.fingerprint(), "stamp": SgCompatibility.stamp()}
		if open: advert.invitation = invitation()
		discovery_error = discovery.advertise(advert, discovery_port)
	return OK


func invitation() -> String:
	return SgLanInvite.create(lan_address, port, access_code, _lan_pem)


func start_local(requested_port := 17897) -> Error:
	if OS.has_feature("web") or _listener.is_listening():
		return ERR_UNAVAILABLE
	if requested_port < 0 or requested_port > 65535:
		return ERR_INVALID_PARAMETER
	var secret := Crypto.new().generate_random_bytes(32)
	if secret.size() != 32:
		return ERR_CANT_CREATE
	var result := _listener.listen(requested_port, "127.0.0.1")
	if result != OK:
		return result
	port = _listener.get_local_port()
	_listening[port] = true
	access_code = secret.hex_encode()
	CardPacks.lock_catalogue(self)
	return OK


func stop() -> void:
	# Every decision running at a table is waited for and landed first: its
	# move stands, a finished game's result reaches the tournament's
	# checkpoint, and no thread outlives the tables (2026-12-16).
	settle_bots()
	_tell_closing()
	CardPacks.unlock_catalogue(self)
	_listener.stop()
	if tournament != null:
		remove_child(tournament)
		tournament.queue_free()
		tournament = null
	if discovery != null:
		discovery.stop()
		discovery.queue_free()
		discovery = null
	for peer: Dictionary in _peers.values():
		peer.socket.close(-1)
	_peers.clear()
	_sessions.clear()
	_tokens.clear()
	_rooms.clear()
	_view_cache.clear()
	_journal_sent.clear()
	_pending_publish.clear()
	_bot_due.clear()
	_bot_reading.clear()
	_bot_paced.clear()
	_after_thinking.clear()
	_entries_from.clear()
	_shelf = []
	_shelf_revision = -1
	_list_reply = {}
	_sending.clear()
	_sending_size = 0
	_flush_queued = false
	access_code = ""
	_listening.erase(port)
	port = 0
	lan_address = ""
	own_addresses = PackedStringArray()
	lan_certificate = null
	_lan_pem = ""
	_tls_options = null
	discovery_error = OK


## A HOST THAT CLOSES TELLS ITS GUESTS (robustness campaign 2026-10-12).
## Every open connection hears [constant HOST_CLOSED] twice before
## [method stop] drops it: as the fatal message every client has read since
## protocol 6, then as the reason of a close frame with
## [constant HOST_CLOSED_CODE] — which the client reads when both land in
## one poll, where the socket drops the message unread. Before, the drop
## alone left a seated guest reconnecting forever over the finished duel.
## An encrypted connection is not cut at once: a guest's TLS layer that
## reads the end of the stream with the frames throws them away unread,
## so the connection is kept (polled by [method poll], by a host being
## freed for [constant CLOSING_WAIT_MS]) until the guest closes it or
## [constant CLOSING_MS] pass.
func _tell_closing() -> void:
	var now := Time.get_ticks_msec()
	for id: int in _peers.keys():
		var peer: Dictionary = _peers[id]
		var socket: WebSocketPeer = peer.socket
		if peer.has("reject_until") or socket.get_ready_state() != WebSocketPeer.STATE_OPEN: continue
		_send(id, {"type": "fatal", "error": HOST_CLOSED})
		if socket.get_ready_state() != WebSocketPeer.STATE_OPEN: continue
		socket.close(HOST_CLOSED_CODE, HOST_CLOSED)
		socket.poll()
		if peer.get("tls") != null:
			_closing.append({"socket": socket, "until": now + CLOSING_MS})
			_peers.erase(id)


## The told encrypted connections: each polled until its guest has closed
## it, or its time is up.
func _poll_closing() -> void:
	if _closing.is_empty(): return
	var now := Time.get_ticks_msec()
	for row: Dictionary in _closing.duplicate():
		var socket: WebSocketPeer = row.socket
		socket.poll()
		if socket.get_ready_state() == WebSocketPeer.STATE_CLOSED or now >= int(row.until):
			socket.close(-1)
			_closing.erase(row)


## How many told connections are still open (a host polled by hand — the
## referee's — polls until none is).
func closing() -> int:
	return _closing.size()


func _notification(what: int) -> void:
	# Freed without stop() (a tool's host freed by hand): a decision still
	# running is waited for, so no thread outlives this host.
	if what == NOTIFICATION_PREDELETE:
		for think: Dictionary in _thinking.values():
			(think.thread as Thread).wait_to_finish()
		_thinking.clear()
	# Freed right after stop() (the lobby's Disconnect): the guests get a
	# moment to read why, then the connections go.
	if what == NOTIFICATION_PREDELETE and not _closing.is_empty():
		var deadline := Time.get_ticks_msec() + CLOSING_WAIT_MS
		while not _closing.is_empty() and Time.get_ticks_msec() < deadline:
			_poll_closing()
			OS.delay_msec(5)
		for row: Dictionary in _closing:
			row.socket.close(-1)
		_closing.clear()


func _exit_tree() -> void:
	stop()


func _process(_delta: float) -> void:
	poll()


func poll() -> void:
	_poll_closing()
	if not _listener.is_listening():
		return
	var now := Time.get_ticks_msec()
	_expire_disconnected(now)
	if discovery != null:
		var available := 0
		discovery.update_tournament("" if tournament == null else String(tournament.event.config.name))
		if tournament != null and tournament.event.phase == "registration": available += 1
		var tables: Array = []
		for room: Dictionary in _rooms.values():
			if room.has("t_pair"): continue
			var open: bool = room.match == null and room.seats[1] == 0 and _connected(room.seats[0])
			if open: available += 1
			tables.append({"name": room.name, "decks": _deck_rule(room),
				"deck": String(room.get("fixed", {}).get("name", "")), "open": open,
				"rules": _table_brief(room)})
		discovery.update_rooms(available)
		discovery.update_tables(tables)
	# Bounded work per frame, even if an unauthenticated local process floods us.
	for i in 8:
		if not _listener.is_connection_available():
			break
		var stream := _listener.take_connection()
		var address := stream.get_connected_host()
		if _peers.size() >= MAX_CONNECTIONS or (not lan_address.is_empty() \
			and not SgLanInvite.address(address)) or _pending_from(address) >= PENDING_PER_ADDRESS:
			stream.disconnect_from_host()
			continue
		var transport: StreamPeer = stream
		if _tls_options != null:
			var tls := StreamPeerTLS.new()
			if tls.accept_stream(stream, _tls_options) != OK:
				stream.disconnect_from_host()
				continue
			transport = tls
		var socket := WebSocketPeer.new()
		# Earlier versions too, only to tell such a guest why (2026-10-03).
		socket.supported_protocols = SgProtocol.subprotocols()
		socket.inbound_buffer_size = 65536
		socket.outbound_buffer_size = SgProtocol.MAX_BYTES * 2
		socket.max_queued_packets = 64
		socket.heartbeat_interval = 10.0
		if socket.accept_stream(transport) == OK:
			# `waited` is the host's own polling time before the hello, so a
			# host that stalls (a long think) drops no guest mid-handshake.
			_peers[_next_peer] = {"socket": socket, "session": 0,
				"opened": now, "window": now, "count": 0, "address": address, "tcp": stream,
				"tls": transport if _tls_options != null else null, "waited": 0, "polled": now,
				"handshake_bytes": 0}
			_next_peer += 1
	for id: int in _peers.keys():
		if not _peers.has(id):
			continue
		var peer: Dictionary = _peers[id]
		var socket: WebSocketPeer = peer.socket
		if peer.session == 0 and not peer.has("reject_until"):
			peer.waited = int(peer.get("waited", 0)) + mini(now - int(peer.get("polled", now)), 50)
			peer.polled = now
			if socket.get_ready_state() == WebSocketPeer.STATE_CONNECTING and not _handshake_fair(peer):
				_drop(id)
				continue
		socket.poll()
		if peer.has("reject_until"):
			if now >= int(peer.reject_until): _drop(id)
			continue
		if socket.get_ready_state() == WebSocketPeer.STATE_CLOSED \
			or (peer.session == 0 and int(peer.get("waited", 0)) > HELLO_MS):
			_drop(id)
			continue
		if socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
			continue
		# Another version's handshake is never a session: its first message
		# is answered below with both versions, never read as a hello.
		var negotiated := SgProtocol.subprotocol_version(socket.get_selected_protocol())
		if negotiated == 0 or (negotiated != SgProtocol.VERSION and peer.session != 0):
			_drop(id)
			continue
		for i in 16:
			if not _peers.has(id) or _peers[id].has("reject_until") or socket.get_available_packet_count() == 0:
				break
			var bytes := socket.get_packet()
			if now - int(peer.window) >= 1000:
				peer.window = now
				peer.count = 0
			peer.count += 1
			var text := socket.was_string_packet()
			var message := SgProtocol.decode(bytes) if text and negotiated == SgProtocol.VERSION else {}
			# THE OTHER VERSION HEARS WHY (bug pass 2026-10-03): a guest of
			# another protocol version was dropped without a word, and
			# retried "Host unavailable" forever.
			if message.is_empty() and peer.session == 0 and text and peer.count <= 64:
				var refusal := _version_refusal(bytes, negotiated)
				if not refusal.is_empty():
					_reject(id, refusal)
					break
			if message.is_empty() or peer.count > 64:
				_drop(id)
				break
			_receive(id, message)
	_poll_bots(now)
	_flush_publish()


## [param peer] (still in its WebSocket handshake) may be polled: its
## stream is up, it has sent less than [constant HANDSHAKE_BYTES] and spent
## less than [constant HANDSHAKE_MS] of the host's polling on it. Godot's
## socket prints an error on EVERY poll of a handshake whose headers have
## filled its 4 KB buffer, or whose stream has failed under it: one
## connection, no invitation needed, had the host print every frame for
## five seconds (robustness campaign 2026-10-12). Such a peer is let go
## before that poll, quietly. An honest handshake — TLS included — is a
## fraction of the bytes and of the time.
##
## THE BYTES THAT LAND LATE (2026-10-18). The count is taken just before
## the poll, so bytes that land between the two are read uncounted — on a
## host under load the loopback delivers late, and the gate's six shards
## caught a TLS connection whose whole 4 KB of headers landed so: its socket
## filled, printed on every poll, and only the handshake time let it go,
## 211 lines later. A TLS socket gives itself away: TLS decrypts only when
## the socket reads, so decrypted bytes the socket left untaken at its last
## poll mean it had stopped reading — its 4 KB was full. An honest guest
## sends its request and waits for the answer, so it never leaves any.
## Such a peer goes before the poll that would print, whatever the timing.
## (On a plain connection the untaken bytes wait on the socket itself and
## are counted again each poll, so the count passes the limit in a few.)
func _handshake_fair(peer: Dictionary) -> bool:
	var tcp: StreamPeerTCP = peer.tcp
	tcp.poll()
	if tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return false
	var tls: Variant = peer.tls
	if tls is StreamPeerTLS:
		var status: int = tls.get_status()
		if not status in [StreamPeerTLS.STATUS_HANDSHAKING, StreamPeerTLS.STATUS_CONNECTED]:
			return false
		if status == StreamPeerTLS.STATUS_CONNECTED and tls.get_available_bytes() > 0:
			return false
	peer.handshake_bytes = int(peer.handshake_bytes) + tcp.get_available_bytes()
	return int(peer.handshake_bytes) < HANDSHAKE_BYTES and int(peer.waited) <= HANDSHAKE_MS


## Connections from [param address] that have not said hello yet.
func _pending_from(address: String) -> int:
	var count := 0
	for peer: Dictionary in _peers.values():
		if int(peer.session) == 0 and String(peer.get("address", "")) == address:
			count += 1
	return count


## Whether [param address] is held to [constant SEATS_PER_ADDRESS]: a peer
## of a LAN host that is not the host's own machine (h6-1).
func _counted(address: String) -> bool:
	return not lan_address.is_empty() and not own_addresses.has(address)


## The sessions opened from [param address] that hold something: a live
## connection, a table or a tournament seat (h6-1). A disconnected one in
## the lobby is not counted: it is reclaimed under pressure, and expires.
func _seats_from(address: String) -> int:
	var count := 0
	for sid: int in _sessions:
		var session: Dictionary = _sessions[sid]
		if _is_bot(sid) or String(session.get("address", "")) != address: continue
		if int(session.peer) != 0 or not String(session.room).is_empty() \
			or (tournament != null and tournament.holds(sid)):
			count += 1
	return count


## THE IDLE SEAT GIVES WAY (h6-1; see [constant IDLE_RECLAIM_MS]): the
## connected session idle longest, holding no table and no tournament
## seat and not on the host's own machine, is told
## [constant IDLE_RECLAIMED] and let go. Its connection is parted from the
## session first, so it stays open long enough to carry the reason.
## True when one was let go.
func _reclaim_idle() -> bool:
	var oldest := 0
	var oldest_at := Time.get_ticks_msec() - IDLE_RECLAIM_MS
	for sid: int in _sessions:
		var session: Dictionary = _sessions[sid]
		if _is_bot(sid) or int(session.peer) == 0 or not String(session.room).is_empty(): continue
		if tournament != null and tournament.holds(sid): continue
		if not _counted(String(session.get("address", ""))): continue
		var at := int(session.get("last_command", 0))
		if at <= oldest_at:
			oldest = sid
			oldest_at = at
	if oldest == 0: return false
	var peer := int(_sessions[oldest].peer)
	_sessions[oldest].peer = 0
	if _peers.has(peer):
		_peers[peer].session = 0
		_reject(peer, IDLE_RECLAIMED)
	_abandon(oldest)
	return true


func _drop(id: int) -> void:
	if not _peers.has(id):
		return
	var peer: Dictionary = _peers[id]
	peer.socket.close(-1)
	_peers.erase(id)
	var session: Dictionary = _sessions.get(peer.session, {})
	if not session.is_empty() and session.peer == id:
		session.peer = 0
		session.disconnected_at = Time.get_ticks_msec()
		_bump_room(session.room)
		_publish(session.room, 0, true)


## What a guest of another protocol version reads, or "" when [param bytes]
## are merely malformed. [param negotiated] is the version its handshake
## chose; within this version's own handshake, a hello whose `v` differs
## names that version instead. The fatal envelope — `type` and `error`, no
## `v` — has had this shape since protocol 6, so an older client reads it.
## Only a guest holding the access code hears this host's release.
func _version_refusal(bytes: PackedByteArray, negotiated: int) -> String:
	var hello := SgProtocol.decode_payload(bytes, 6) if bytes.size() <= SgProtocol.MAX_COMMAND_BYTES else {}
	var theirs := negotiated
	if theirs == SgProtocol.VERSION:
		if not SgProtocol.literal(hello.get("type"), "hello") or not SgProtocol.integer(hello.get("v"), 1) \
			or int(hello.v) == SgProtocol.VERSION:
			return ""
		theirs = int(hello.v)
	if not SgProtocol.literal(hello.get("access"), access_code):
		return INVALID_INVITATION
	var stamp: Variant = hello.get("stamp")
	var their_game := String(stamp.game) if stamp is Dictionary and SgCompatibility.plain(stamp.get("game"), 24) else ""
	return SgCompatibility.protocol_difference(theirs, SgProtocol.VERSION, their_game, SgCompatibility.game_version())


func _reject(id: int, reason: String) -> void:
	_send(id, {"type": "fatal", "error": reason})
	# Keep the transport alive long enough for the peer to consume the reason.
	if _peers.has(id): _peers[id].reject_until = Time.get_ticks_msec() + 1000


func _expire_disconnected(now: int) -> void:
	for sid in _sessions.keys():
		if _is_bot(sid): continue
		if tournament != null and tournament.holds(sid): continue
		var session: Dictionary = _sessions[sid]
		# A seat of a table whose computer thinks expires once the decision
		# has landed: its abandon concedes that game ([member _thinking]).
		if _thinking.has(String(session.room)): continue
		var grace := LOBBY_GRACE_MS if session.room.is_empty() else RECONNECT_GRACE_MS
		if session.peer == 0 and now - int(session.disconnected_at) >= grace: _abandon(sid)


func _abandon(sid: int) -> void:
	if not _sessions.has(sid): return
	var session: Dictionary = _sessions[sid]
	var room_id: String = session.room
	var room: Dictionary = _rooms.get(room_id, {})
	# A seat of a table whose computer thinks leaves once the decision has
	# landed: its concession is a move of that game ([member _thinking]).
	if _thinking.has(room_id) and (room.get("seats", []) as Array).has(sid):
		var held: Array = _thinking[room_id].held
		for entry: Dictionary in held:
			if int(entry.get("abandon", 0)) == sid: return
		held.append({"abandon": sid})
		return
	# The organiser walking away vacates the chair, not the event: the
	# session is gone with its resume code, but the event stays saved and
	# running for [method reclaim_tournament] or a restored checkpoint. An
	# organiser who also plays departs as an entrant as well.
	if tournament != null and sid == tournament.organiser: tournament.vacated_by_organiser()
	if tournament != null and tournament.member(sid) != 0:
		tournament.departed(sid)
		room = {}
	if not room.is_empty():
		var seat: int = room.seats.find(sid)
		if seat >= 0:
			if room.match != null and not room.match.game.game_over: room.match.game.concede(seat)
			room.seats[seat] = 0
			room.ready = [false, false]
			room.decks[seat] = _table_deck(room)
			room.revision += 1
			if room.seats == [0, 0] or (room.match == null and seat == 0):
				for member in room.seats:
					if _sessions.has(member): _sessions[member].room = ""
				_rooms.erase(room_id)
	var peer := int(session.peer)
	_sessions.erase(sid)
	_journal_sent.erase(sid)
	_tokens.erase(session.token_hash)
	_drop(peer)
	_publish(room_id, 0, true)


func _send(id: int, message: Dictionary) -> void:
	if not _peers.has(id):
		return
	var socket: WebSocketPeer = _peers[id].socket
	if socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	var text := SgProtocol.encode(message)
	if text.length() > SgProtocol.MAX_BYTES or socket.get_current_outbound_buffered_amount() > SgProtocol.MAX_BYTES:
		socket.close(-1)
		return
	if socket.send_text(text) != OK:
		socket.close(-1)


func _receive(id: int, message: Dictionary) -> void:
	var sid := int(_peers[id].session)
	if sid == 0:
		if message.type in ["cards", "card"]:
			_transfer(id, message)
			return
		if message.type != "hello" or message.access != access_code:
			# A seat resumed with an access code this host never gave out:
			# the host it was seated at has restarted since (2026-10-12).
			var resumed: bool = message.type == "hello" and not String(message.resume).is_empty()
			_reject(id, HOST_RESTARTED if resumed else INVALID_INVITATION)
			return
		if message.build != SgCompatibility.fingerprint():
			# Name the difference for the guest, who reads this refusal.
			var why := SgCompatibility.difference(message.stamp, SgCompatibility.stamp())
			_reject(id, why if not why.is_empty() else SgCompatibility.catalogue_mismatch())
			return
		var resume := String(message.resume)
		if not resume.is_empty():
			sid = int(_tokens.get(resume.sha256_text(), 0))
			if sid == 0:
				_reject(id, "This temporary seat has expired. Disconnect and join with the current invitation.")
				return
		else:
			var address := String(_peers[id].address)
			if _counted(address) and _seats_from(address) >= SEATS_PER_ADDRESS:
				_reject(id, ADDRESS_FULL % SEATS_PER_ADDRESS)
				return
			# Reclaim only disconnected, roomless guests under capacity pressure.
			if _sessions.size() >= MAX_SESSIONS:
				for candidate in _sessions.keys():
					if tournament != null and tournament.holds(candidate): continue
					if not _connected(candidate) and _sessions[candidate].room.is_empty():
						_abandon(candidate)
						break
			# Then the connected guest idle longest in the lobby (h6-1).
			if _sessions.size() >= MAX_SESSIONS:
				_reclaim_idle()
			if _sessions.size() >= MAX_SESSIONS:
				_reject(id, HOST_FULL)
				return
			var secret := Crypto.new().generate_random_bytes(32)
			if secret.size() != 32:
				_drop(id)
				return
			resume = secret.hex_encode()
			sid = _next_session
			_next_session += 1
			# Where it came from and when it last asked for anything (h6-1).
			_sessions[sid] = {"peer": 0, "room": "", "seq": 0, "acks": {},
				"nickname": message.nickname, "disconnected_at": 0, "token_hash": resume.sha256_text(),
				"address": address, "last_command": Time.get_ticks_msec()}
			_tokens[resume.sha256_text()] = sid
		var session: Dictionary = _sessions[sid]
		session.last_command = Time.get_ticks_msec()
		var previous := int(session.peer)
		# Assign replacement first; dropping the old socket cannot detach the new one.
		session.peer = id
		session.disconnected_at = 0
		# A connection that says hello holds no journal yet: the whole one.
		_journal_sent.erase(sid)
		_peers[id].session = sid
		if previous != 0 and _peers.has(previous):
			_peers[previous].session = 0
			_peers[previous].opened = Time.get_ticks_msec()
			_peers[previous].waited = 0
			_peers[previous].polled = Time.get_ticks_msec()
			_peers[previous].socket.close(4001, "Session moved")
		# Readiness survives a reconnect, so a seat that readied while the other
		# one was away comes back to a room already marked [true, true]. Nothing
		# else re-read those marks, and the waiting room then offered "Not ready"
		# at both seats: the duel had to be un-readied and readied again.
		_start_if_both_ready(_rooms.get(session.room, {}))
		_bump_room(session.room)
		_send(id, {"type": "welcome", "v": SgProtocol.VERSION,
			"resume": resume, "seq": session.seq, "guest": _guest_name(sid), "build": SgCompatibility.fingerprint()})
		_publish(session.room, sid, true)
		return
	_sessions[sid].last_command = Time.get_ticks_msec()
	if message.type == "abandon":
		_abandon(sid)
		return
	if message.type == "mpn":
		_send(id, _mpn_reply(sid, message))
		return
	if message.type != "command":
		_drop(id)
		return
	var session: Dictionary = _sessions[sid]
	var seq := int(message.seq)
	# The replay cache keeps a digest of each command, not its text (bug
	# pass 2026-10-03): ACK_WINDOW full commands of up to MAX_COMMAND_BYTES
	# each, refused ones too, were ~15 MiB a session, and one LAN peer with
	# an open host's advertised access code can hold dozens of sessions.
	var digest := JSON.stringify(message).sha256_text()
	if seq <= int(session.seq):
		var previous: Dictionary = session.acks.get(seq, {})
		if previous.is_empty() or previous.digest != digest:
			_reject(id, "Expired or conflicting command. Disconnect and start a new session.")
			return
		_send(id, previous.ack)
		_publish("", sid, false)
		return
	if seq != int(session.seq) + 1:
		_drop(id)
		return
	# The client sends an unanswered command again every two seconds: one
	# held while a computer thinks ([method _hold]) is answered when it runs.
	if int(session.get("held", 0)) == seq:
		return
	if _hold(sid, message, digest):
		return
	_run_command(sid, message, digest)


## [param sid]'s next command [param message] ([param digest] its replay
## key), run and acknowledged now: to the session's connection, which is the
## one it came from — or, for a command held while a computer thought, the
## one the session has when it runs.
func _run_command(sid: int, message: Dictionary, digest: String) -> void:
	var session: Dictionary = _sessions[sid]
	var seq := int(message.seq)
	var error := "The room changed. Please try again."
	var old_room: String = session.room
	var old_revision := int(_rooms.get(old_room, {}).get("revision", -1))
	if message.room == session.room:
		error = _command(sid, message.action, int(message.revision))
	var ack := {"type": "ack", "seq": seq, "ok": error.is_empty(), "error": error}
	session.seq = seq
	session.acks[seq] = {"digest": digest, "ack": ack}
	session.acks.erase(seq - ACK_WINDOW)
	_send(int(session.peer), ack)
	var current_room: String = session.room
	var changed := current_room != old_room or int(_rooms.get(current_room, {}).get("revision", -1)) != old_revision
	if current_room != old_room and not old_room.is_empty(): _publish(old_room, 0, true)
	_publish(current_room if changed else "", sid, action_changes_listings(message.action.op) and changed)


## What [param message] of [param sid] waits for before it may run: "room"
## while the computer of the session's own table thinks, "all" for a
## tournament command while any table thinks (it may read or end any of
## them); "" when it runs now ([member _thinking]).
func _waits_for(sid: int, message: Dictionary) -> String:
	if _thinking.has(String(_sessions[sid].room)): return "room"
	var action: Variant = message.get("action")
	if action is Dictionary and String(action.get("op", "")).begins_with("t_") and not _thinking.is_empty():
		return "all"
	return ""


## HELD WHILE A COMPUTER THINKS (2026-12-16, [member _thinking]): keeps
## [param message] — [param sid]'s next command, [param digest] its replay
## key — unanswered until what it waits for ([method _waits_for]) is over,
## and says true; false when it may run now. One a session at most: the
## client sends its next command only once this one is answered.
func _hold(sid: int, message: Dictionary, digest: String) -> bool:
	var waits := _waits_for(sid, message)
	if waits.is_empty(): return false
	var session: Dictionary = _sessions[sid]
	session.held = int(message.seq)
	var entry := {"sid": sid, "message": message, "digest": digest}
	if waits == "room": _thinking[String(session.room)].held.append(entry)
	else: _after_thinking.append(entry)
	return true


## Run a held [param entry] ([method _hold], or an abandon [method
## _abandon] kept) — or hold it again if what it waits for is on again.
func _run_held(entry: Dictionary) -> void:
	if entry.has("abandon"):
		_abandon(int(entry.abandon))
		return
	var sid := int(entry.sid)
	var message: Dictionary = entry.message
	if not _sessions.has(sid) or int(_sessions[sid].get("held", 0)) != int(message.seq):
		return
	_sessions[sid].erase("held")
	if _hold(sid, message, String(entry.digest)): return
	_run_command(sid, message, String(entry.digest))


## THE HOST'S COMMUNITY CARDS FOR A GUEST WHOSE CARDS DIFFER (2026-11-17):
## a connection that has not said hello, holding the access code, reads
## the list and each card's zip in chunks ([SgCardTransfer]) — never a
## session, a table or a path. Only a request answered with what it asked
## for gives the connection another [constant HELLO_MS]; a refused one does
## not. A connection reads at most [constant SgCardTransfer.MAX_LISTS]
## lists, one transfer's bytes and one zip more, in at most
## [constant SgCardTransfer.MAX_REQUESTS] chunk requests, however little
## each asks for; past that it is told so and let go.
func _transfer(id: int, message: Dictionary) -> void:
	if message.access != access_code:
		_reject(id, INVALID_INVITATION)
		return
	var peer: Dictionary = _peers[id]
	var reply: Dictionary
	if message.type == "cards":
		peer.lists = int(peer.get("lists", 0)) + 1
		if int(peer.lists) > SgCardTransfer.MAX_LISTS:
			_reject(id, SgCardTransfer.TOO_MANY)
			return
		reply = _card_list()
	else:
		# THE ALLOWANCE COVERS A WHOLE PLAN (whole-project review 2026-11-21):
		# the bytes really sent, and the requests counted beside them. Each
		# request used to cost a whole chunk of the byte allowance, so the
		# 205th was refused — and a plan within the guest's own limits (110
		# cards of 600 KB: two requests a card) never completed, try after try.
		var served := int(peer.get("served", 0))
		peer.requests = int(peer.get("requests", 0)) + 1
		if served >= SgCardTransfer.MAX_TOTAL + CommunityCards.MAX_ZIP \
				or int(peer.requests) > SgCardTransfer.MAX_REQUESTS:
			_reject(id, SgCardTransfer.TOO_MANY)
			return
		var row := SgCardTransfer.shelf_row(_card_shelf(), String(message.name))
		reply = SgCardTransfer.chunk_reply(row, String(message.name), int(message.offset), _sending_bytes(row))
		peer.served = served + String(reply.data).length() / 4 * 3
	if String(reply.error) == "":
		peer.waited = 0
	_send(id, reply)


## [param row]'s zip, kept while this pool lasts ([member _sending]).
func _sending_bytes(row: Dictionary) -> PackedByteArray:
	if not SgCardTransfer.sendable(row):
		return PackedByteArray()
	for kept: Dictionary in _sending:
		if String(kept["name"]) == String(row["name"]):
			_sending.erase(kept)
			_sending.append(kept)
			return kept["bytes"]
	var bytes := SgCardTransfer.bytes_of(row)
	if bytes.is_empty():
		return bytes
	_sending.append({"name": String(row["name"]), "bytes": bytes})
	_sending_size += bytes.size()
	while _sending_size > SENDING_BYTES and _sending.size() > 1:
		var gone: Dictionary = _sending.pop_front()
		var gone_bytes: PackedByteArray = gone["bytes"]
		_sending_size -= gone_bytes.size()
	return bytes


## The cards this host may send, read once per pool (the catalogue is
## locked while it hosts); nothing is packed to list them.
func _card_shelf() -> Array:
	if not community_rows.is_empty():
		return SgCardTransfer.shelf(community_rows)
	if _shelf_revision != CardRegistry.revision:
		_shelf = SgCardTransfer.shelf()
		_shelf_revision = CardRegistry.revision
		_list_reply = {}
		_sending.clear()
		_sending_size = 0
	return _shelf


func _card_list() -> Dictionary:
	if not community_rows.is_empty():
		return SgCardTransfer.list_reply(_card_shelf())
	var cards := _card_shelf()
	if _list_reply.is_empty():
		_list_reply = SgCardTransfer.list_reply(cards)
	return _list_reply


func action_changes_listings(op: String) -> bool:
	return op in ["host", "join", "leave", "ready", "remove_guest", "concede", "add_bot", "remove_bot"]


## Only a current participant may read their finished table's public file.
## The client never supplies a path, session token, deck or engine object.
func _mpn_reply(sid: int, request: Dictionary) -> Dictionary:
	var reply := {"type": "mpn", "record": "", "offset": int(request.offset), "total": 0,
		"data": "", "error": MPN_UNAVAILABLE}
	var session: Dictionary = _sessions.get(sid, {})
	var room: Dictionary = _rooms.get(session.get("room", ""), {})
	if room.is_empty() or room.id != request.room or not room.seats.has(sid) \
		or not room_finished(room): return reply
	var archive := _record_of(room)
	if archive == null or (request.record != "" and request.record != archive.record_id): return reply
	var file := FileAccess.open(archive.path, FileAccess.READ)
	if file == null: return reply
	var size := file.get_length()
	if size > MpnCodec.MAX_BYTES or int(request.offset) >= size:
		file.close()
		return reply
	file.seek(int(request.offset))
	var chunk := file.get_buffer(mini(MpnDownload.CHUNK, size - int(request.offset)))
	file.close()
	reply.record = archive.record_id
	reply.total = size
	reply.data = Marshalls.raw_to_base64(chunk)
	reply.error = ""
	return reply


## The public record of [param room]'s duel when the host really has one:
## its recording started cleanly (its recorder is attached, which happens
## only once the headers are written) and its file is there; null
## otherwise (the bug campaign c12, h5-5). A recorder whose start failed
## (a records folder that cannot be written) still had a record id, the
## seats were told of a record, and Export MPN was offered for a file
## that was never made. A recording stopped later keeps its prefix, and
## that stays on offer, as the local result window offers it.
func _record_of(room: Dictionary) -> MpnArchive:
	if room.is_empty() or room.match == null: return null
	var archive: MpnArchive = room.match.public_archive
	if archive == null or archive.recorder == null or archive.path == "" \
		or not FileAccess.file_exists(archive.path):
		return null
	return archive


func _bump_room(room_id: String) -> void:
	if _rooms.has(room_id):
		_rooms[room_id].revision += 1


func _connected(sid: int) -> bool:
	return sid != 0 and _sessions.has(sid) and (_is_bot(sid) or int(_sessions[sid].peer) != 0)


## Connected people seated at one of this host's tables (a computer seat
## is no person): the referee's hosted table waits for them to leave.
func seated_guests() -> int:
	var count := 0
	for sid: int in _sessions:
		if not _is_bot(sid) and _connected(sid) and not String(_sessions[sid].room).is_empty():
			count += 1
	return count


func _is_bot(sid: int) -> bool:
	return _sessions.has(sid) and _sessions[sid].has("bot")


func _new_bot(options: Dictionary, nickname: String) -> int:
	if not SgBotPlayer.valid(options) or _sessions.size() >= MAX_SESSIONS: return 0
	var sid := _next_session
	_next_session += 1
	# No resume token or socket: a human cannot claim a computer seat.
	_sessions[sid] = {"peer": 0, "room": "", "seq": 0, "acks": {}, "nickname": nickname,
		"disconnected_at": 0, "token_hash": "", "bot": options.duplicate(true)}
	return sid


func _attach_bots(room: Dictionary) -> void:
	for seat in 2:
		if _is_bot(room.seats[seat]): room.match.set_bot(seat, _sessions[room.seats[seat]].bot)


func _poll_bots(now: int) -> void:
	# A decision finished on its thread lands first, whatever holds play:
	# its move is made, and its seats and held commands wait for it.
	_land_thoughts(false)
	var stepping := _after_thinking.is_empty()
	if not stepping and _thinking.is_empty():
		_run_after_thinking()
		stepping = true
	# One decision per table per poll, with round-robin fairness and a soft
	# 12ms frame budget. A single bounded Wizard decision is not preemptible:
	# with [member bot_threads] it runs on a thread of its own ([method
	# _think]) and this poll goes on; at most [member bot_thread_limit] at
	# once. While a tournament command waits for every table ([member
	# _after_thinking]) no table steps.
	if tournament != null:
		if not tournament.hold().is_empty(): return
		tournament.prepare_bots()
		# Automatic return/readiness can itself fail to save this frame.
		if not tournament.hold().is_empty(): return
	var room_ids := _rooms.keys()
	var started := Time.get_ticks_msec()
	# ONE DECISION'S THREAD IS STARTED PER POLL (campaign 2026-12-22,
	# bduel-3). Godot's GDScript VM writes an operator's own function into
	# the shared bytecode the first time an instruction with operands of
	# unknown type runs, and a second thread running the same never-run
	# instruction in between calls a null pointer — the Deck Lab's rare
	# crash at the start of a run on threads (DeckLab/simulate.gd
	# `_play_pending`). Threads started together run the same first lines
	# side by side; started a poll apart, the first is well on its way. So
	# the next table that wants a thread is the first asked next time, as
	# when every thread is taken. Timing only: the same duels.
	var thread_started := false
	for offset in (room_ids.size() if stepping else 0):
		var index := (_bot_cursor + offset) % room_ids.size()
		var room: Dictionary = _rooms.get(room_ids[index], {})
		if room.is_empty() or _thinking.has(room.id) or room.match == null or room.match.game.game_over: continue
		if not _connected(room.seats[0]) or not _connected(room.seats[1]): continue
		var match_game: SgPracticeMatch = room.match
		var actor := int(match_game.decision_state().actor)
		if not match_game.bots.has(actor): continue
		var pace := int(match_game.bot_options[actor].pace_ms) if bot_pace_override < 0 else bot_pace_override
		# An object shown by the other seat's action (a bot's trigger) is
		# read from the moment the bot would answer it (h4-1).
		_note_bot_reading(room, now, pace)
		if now < int(_bot_due.get(room.id, 0)): continue
		var pilot: AiPlayer = match_game.bots[actor]
		if bot_threads and SgBotPlayer.thinks(match_game, pilot):
			if _thinking.size() >= bot_thread_limit or thread_started:
				# Every thread this host spares is thinking, or this poll
				# has started its one: this table is the first asked next
				# time.
				_bot_cursor = index
				break
			if _think(room, pilot, now, pace):
				thread_started = true
			else:
				SgBotPlayer.step(match_game, pilot)
				_stepped(room, now, pace)
		else:
			SgBotPlayer.step(match_game, pilot)
			_stepped(room, now, pace)
		if tournament != null and not tournament.hold().is_empty(): break
		if Time.get_ticks_msec() - started >= 12:
			_bot_cursor = index + 1
			break
	# Human departure must not leave a bot-only ordinary room or a session
	# occupying capacity forever. Tournament bots remain registered instead.
	for room_id in _rooms.keys():
		var room: Dictionary = _rooms[room_id]
		if room.has("t_pair") or _thinking.has(room_id): continue
		if room.seats.all(func(sid: int) -> bool: return sid == 0 or _is_bot(sid)):
			for sid: int in room.seats:
				if _is_bot(sid): _sessions[sid].room = ""
			_rooms.erase(room_id)
			_view_cache.erase(room_id)
	for sid in _sessions.keys():
		if _is_bot(sid) and _sessions[sid].room.is_empty() and (tournament == null or not tournament.holds(sid)):
			_sessions.erase(sid)
	for room_id in _bot_due.keys():
		if not _rooms.has(room_id): _bot_due.erase(room_id)
	for room_id in _bot_reading.keys():
		if not _rooms.has(room_id): _bot_reading.erase(room_id)
	for room_id in _bot_paced.keys():
		if not _rooms.has(room_id): _bot_paced.erase(room_id)


## What follows a computer seat's step at [param room], on this thread: the
## step started at [param now] with its [param pace] — whether it ran here
## or on a thread of its own ([method _land]).
func _stepped(room: Dictionary, now: int, pace: int) -> void:
	var match_game: SgPracticeMatch = room.match
	# Whose turn it is once the step is taken says how long the next
	# one waits, as a local table arms its wait after each action.
	var wait := _bot_wait(match_game, pace)
	_bot_due[room.id] = now + wait
	_bot_paced[room.id] = now + wait
	_note_bot_reading(room, now, pace)
	room.revision += 1
	if tournament != null: tournament.collect_result(room)
	_publish(room.id, 0, match_game.game.game_over)


## Start [param pilot]'s decision at [param room] on a thread of its own
## ([member bot_threads]); [param now] and [param pace] are the poll's, for
## [method _land]. The seats' views and the hall's line are taken here
## first — the snapshot served while it thinks. False when the system gave
## no thread: the caller steps here instead.
func _think(room: Dictionary, pilot: AiPlayer, now: int, pace: int) -> bool:
	var match_game: SgPracticeMatch = room.match
	var think := {"match": match_game, "now": now, "pace": pace, "views": {}, "refused": {},
		"record": "", "table": _table_now(match_game.game), "held": []}
	# A person's seat's view at this revision: the one its last state was
	# built from, kept by [method _room_game] — built now when not kept. A
	# computer's seat is never sent one. A DEEP COPY (campaign 2026-12-20,
	# flan): this thread encodes it while the decision's thread changes the
	# game, so no Array or Dictionary in it may be one the game holds — a
	# card row's keywords once were, and JSON.stringify crashed walking them
	# (CI run 50593596936). The copy is taken here, before the thread starts.
	for seat in 2:
		if _is_bot(room.seats[seat]): continue
		think.views[seat] = _room_game(room, seat).duplicate(true)
		if _view_cache.get(room.id, {}).get("refused", {}).has(seat):
			think.refused[seat] = true
	var record := _record_of(room)
	if record != null:
		think.record = record.record_id
	_warm_shared_reads()
	var thread := Thread.new()
	if thread.start(func() -> void: SgBotPlayer.step(match_game, pilot)) != OK:
		return false
	think.thread = thread
	_thinking[room.id] = think
	return true


## Land each decision whose thread has finished — every one, waiting for
## it, with [param wait] — on this thread ([method _land]).
func _land_thoughts(wait: bool) -> void:
	for room_id: String in _thinking.keys():
		var think: Dictionary = _thinking[room_id]
		var thread: Thread = think.thread
		if not wait and thread.is_alive(): continue
		thread.wait_to_finish()
		_thinking.erase(room_id)
		_land(room_id, think)


## THE LANDING: [param think]'s decision has finished at [param room_id].
## Here, as the synchronous path does right after the step: the failures
## its record raised, then [method _stepped] from the poll that started it
## (the same timing: the wait counts from that poll), then the commands held
## for it, in the order they came.
func _land(room_id: String, think: Dictionary) -> void:
	_tell_held_failures()
	var room: Dictionary = _rooms.get(room_id, {})
	if not room.is_empty() and room.match == think.match:
		_stepped(room, int(think.now), int(think.pace))
	for entry: Dictionary in think.held:
		_run_held(entry)


## Wait for every decision running at this host's tables and land each one
## here ([method _land]), with the commands held for it; then the commands
## that waited for no table to think. For whatever must read a game now:
## [method stop], a test that looks at a game.
func settle_bots() -> void:
	_land_thoughts(true)
	_run_after_thinking()


## The tournament commands that waited for no table to think, in order.
func _run_after_thinking() -> void:
	var waiting := _after_thinking.duplicate()
	_after_thinking.clear()
	for entry: Dictionary in waiting:
		_run_held(entry)


## Is [param room]'s duel over, as this thread may know it? Never while its
## computer thinks: the decision started on a duel in play, and the game is
## not read meanwhile ([member _thinking]). For the tournament's host too.
func room_finished(room: Dictionary) -> bool:
	if room.is_empty() or room.get("match") == null or _thinking.has(String(room.get("id", ""))):
		return false
	return (room.match as SgPracticeMatch).game.game_over


## The hall's line of [param room]'s duel — `life`, `turn`, `step` — as it
## stood when its computer started thinking, while it thinks; as it stands
## otherwise ([method SgTournamentHost.view]).
func table_summary(room: Dictionary) -> Dictionary:
	var think: Dictionary = _thinking.get(String(room.get("id", "")), {})
	if not think.is_empty():
		return (think.table as Dictionary).duplicate(true)
	return _table_now((room.match as SgPracticeMatch).game)


static func _table_now(game: MtgGame) -> Dictionary:
	return {"life": [game.players[0].life, game.players[1].life], "turn": game.turn_number,
		"step": Mtg.Step.keys()[game.current_step()]}


## THE CACHE A DECISION'S THREAD READS IS FILLED HERE FIRST. The
## referee's handlers on a decision's thread reach a cache filled on a
## first ask: the wire's plain-text pattern ([method SgViewProtocol.text]:
## a coin flip's card for the table notice, a seat's own face-down card in
## its journal). Two tables thinking at once, or one thinking while this
## thread records another table's op, would fill it together. Filled here,
## before the first decision's thread starts, it is only read after. (The
## public record's names, MpnRecorder's `_zone_names` and its kin, are
## built as that script loads; since 2026-12-20 that pattern and the wire's
## own ([SgProtocol]) are too, and this first ask only makes sure.)
func _warm_shared_reads() -> void:
	if _shared_reads_warm: return
	_shared_reads_warm = true
	SgViewProtocol.text("warm")


## A recording failure of [param room_id]'s referee ([method _watch_record]):
## told at once on this thread; kept, when it was raised on a decision's,
## for the landing to tell — the lobby that hears it draws.
func _record_failed_in(room_id: String, message: String) -> void:
	if ThinkGate.on_main():
		record_failed.emit(room_id, message)
		return
	_failures_lock.lock()
	_held_failures.append([room_id, message])
	_failures_lock.unlock()


## The record failures kept from decisions' threads, told in order.
func _tell_held_failures() -> void:
	_failures_lock.lock()
	var kept := _held_failures.duplicate()
	_held_failures.clear()
	_failures_lock.unlock()
	for failure: Array in kept:
		record_failed.emit(String(failure[0]), String(failure[1]))


## The wait after a computer seat's step at [param match_game] with its
## [param pace]: the whole pace on a computer's turn (a table of two bots
## is always that), [constant BOT_QUIET_DWELL] of it on a person's turn.
## Timing only: the same steps in the same order.
func _bot_wait(match_game: SgPracticeMatch, pace: int) -> int:
	if match_game.bots.has(match_game.game.active_player): return pace
	return roundi(pace * BOT_QUIET_DWELL)


## [constant BOT_READING_MS]: remembers [param room]'s bot-seat objects on
## the chain and, when one is new, holds the bot's next step until it has
## stood that long from [param now] — never sooner than [param pace] would.
## The same rule as `DuelScreen._opponent_action_wait`: keyed by stack
## object, so a redraw or an older object back on top does not restart it.
func _note_bot_reading(room: Dictionary, now: int, pace: int) -> void:
	var match_game: SgPracticeMatch = room.match
	var seen: Dictionary = _bot_reading.get(room.id, {})
	var live := {}
	var fresh := false
	if pace > 0 and match_game.bots.size() == 1:
		for item: StackItem in match_game.game.stack:
			if not match_game.bots.has(item.controller) or item.card == null:
				continue
			var key := item.get_instance_id()
			live[key] = true
			fresh = fresh or not seen.has(key)
	_bot_reading[room.id] = live
	if fresh:
		_bot_due[room.id] = maxi(int(_bot_due.get(room.id, 0)), now + BOT_READING_MS)


## THE READING PAUSE CAN BE HURRIED HERE TOO (campaign 2026-12-02, lan L3):
## Space, Return and the pad's buttons for them end a local table's pause
## (`DuelScreen._hurry_opponent_action`); at a bot table this host's own
## seat asks this, through its lobby — no op crosses the wire. Drops the
## [constant BOT_READING_MS] part of the seat's table's next bot step,
## never below the bot's pace from its last step. [param resume_code] is
## the asking client's own; true when a pause was running and is cut short.
## A room host on another computer has no op for it (protocol 33).
func hurry_reading(resume_code: String, now := -1) -> bool:
	if resume_code.is_empty(): return false
	var sid := int(_tokens.get(resume_code.sha256_text(), 0))
	if _is_bot(sid) or not _connected(sid): return false
	var room_id := String(_sessions[sid].room)
	var room: Dictionary = _rooms.get(room_id, {})
	if room.is_empty() or room.match == null or room_finished(room): return false
	if now < 0: now = Time.get_ticks_msec()
	var due := int(_bot_due.get(room_id, 0))
	var floor_at := maxi(int(_bot_paced.get(room_id, 0)), now)
	if due <= floor_at: return false
	_bot_due[room_id] = floor_at
	return true


func _command(sid: int, action: Dictionary, revision: int) -> String:
	var session: Dictionary = _sessions[sid]
	var op := String(action.op)
	var room: Dictionary = _rooms.get(session.room, {})
	if op.begins_with("t_"):
		if tournament == null: return "No tournament is hosted here."
		# One computer registers a few entrants, however many sessions it
		# opens one after another (h6-1; see [member _entries_from]).
		var address := String(session.get("address", ""))
		var joining := op == "t_join" and _counted(address)
		if joining and int(_entries_from.get(address, 0)) >= SEATS_PER_ADDRESS:
			return ENTRIES_FULL % SEATS_PER_ADDRESS
		var outcome := tournament.command(sid, action, revision)
		if joining and outcome.is_empty(): _entries_from[address] = int(_entries_from.get(address, 0)) + 1
		return outcome
	if tournament != null:
		if op in ["host", "join", "deck", "ready", "remove_guest", "leave", "add_bot", "remove_bot"]:
			return "Use the Tournament Hall while this host runs a tournament."
		if not tournament.hold().is_empty(): return tournament.hold()
	# A concession is not a move that a fresher room can make wrong: it asks
	# for the one outcome no later state changes, and a bot's polling bumps
	# the revision while a human is still deciding to give up. Nor is
	# leaving a finished duel (2026-10-03): OK on the result leaves the
	# room, and the opponent leaving first bumps the revision under it.
	var finished: bool = not room.is_empty() and room.match != null and room.match.game.game_over
	# Nor is a seat's own mana mark (protocol 33): a preference about a card
	# its handle names, judged by the referee as it stands now, never a move
	# a fresher table could make wrong. And a command a mark alone made
	# stale is not stale either ([method _marks_alone_since]).
	if not room.is_empty() and revision != int(room.revision) and op != "concede" \
		and op != "mana_mark" and op != "payments_by_hand" and not (op == "leave" and finished) \
		and not _marks_alone_since(room, revision):
		return "The room changed. Please try again."
	if op == "host":
		if not room.is_empty() or _rooms.size() >= MAX_ROOMS:
			return "Leave your room first, or wait for room space."
		var room_id := "r%d" % _next_room
		_next_room += 1
		# An assigned-deck table deals the host's deck to both seats; it is
		# the table's, not the seat's, so a departure never takes it away.
		var fixed: Dictionary = action.deck.duplicate(true) if action.decks == "fixed" else {}
		# THE TABLE RULES (2026-10-02): the host's life and forks, the
		# standard table when the command says nothing. The table's, like
		# the assigned deck: the referee reads them when both seats are ready.
		_rooms[room_id] = {"id": room_id, "name": action.name.strip_edges(),
			"seats": [sid, 0], "ready": [false, false], "revision": 1, "match": null,
			"decks": [fixed.duplicate(true), fixed.duplicate(true)], "fixed": fixed,
			"rules": SgTableRules.normalize(action.get("rules", {}))}
		session.room = room_id
		return ""
	if op == "join":
		if not room.is_empty() or not _rooms.has(action.room):
			return "Room unavailable."
		var target: Dictionary = _rooms[action.room]
		if target.seats[1] != 0 or target.match != null or not _connected(target.seats[0]):
			return "Room unavailable."
		target.seats[1] = sid
		target.ready = [false, false]
		target.decks[1] = _table_deck(target)
		target.revision += 1
		session.room = action.room
		return ""
	if room.is_empty():
		return "Join a room first."
	var seat := int(room.seats.find(sid))
	if seat < 0:
		return "Seat unavailable."
	if op in ["add_bot", "remove_bot"]:
		if seat != 0 or room.match != null: return "Only the room host can change computer seats before play."
		if op == "remove_bot":
			if not _is_bot(room.seats[1]): return "No computer seat to remove."
			_sessions.erase(room.seats[1])
			room.seats[1] = 0
			room.decks[1] = _table_deck(room)
			room.ready = [false, false]
		else:
			if room.seats[1] != 0: return "The opponent's seat is occupied."
			if not SgBotPlayer.valid(action.bot) or not SgDeckCatalog.valid_payload(action.deck): return "Choose a computer level and valid deck."
			var bot_sid := _new_bot(action.bot, SgBotPlayer.label(action.bot) + " bot")
			if bot_sid == 0: return "Host is full."
			room.seats[1] = bot_sid
			_sessions[bot_sid].room = room.id
			room.decks[1] = _table_deck(room) if _deck_rule(room) == "fixed" else action.deck.duplicate(true)
			room.ready = [false, true]
		room.revision += 1
		return ""
	if op == "remove_guest":
		if seat != 0 or room.match != null or room.seats[1] == 0 or _connected(room.seats[1]):
			return "Only the room host can remove a disconnected guest before the duel starts."
		_abandon(int(room.seats[1]))
		return ""
	if op == "leave":
		if room.match != null and not room.match.game.game_over:
			return "Concede before leaving a running duel."
		session.room = ""
		if room.match == null and seat == 0:
			for member: int in room.seats:
				if member != 0:
					_sessions[member].room = ""
			_rooms.erase(room.id)
		else:
			room.seats[seat] = 0
			room.ready = [false, false]
			room.decks[seat] = _table_deck(room)
			room.revision += 1
			if room.seats == [0, 0]:
				_rooms.erase(room.id)
		return ""
	if op == "deck":
		if room.match != null:
			return "The duel has started."
		if _deck_rule(room) == "fixed":
			return "This table plays the host's assigned deck: %s." % room.fixed.name
		var error := SgDeckCatalog.validate(action.cards, action.sideboard)
		if not error.is_empty(): return error
		room.decks[seat] = SgDeckCatalog.payload(action)
		room.ready = [_is_bot(room.seats[0]), _is_bot(room.seats[1])]
		room.revision += 1
		return ""
	if op == "ready":
		if room.match != null:
			return "The duel has started."
		room.ready[seat] = action.value
		_start_if_both_ready(room)
		room.revision += 1
		return ""
	if room.match == null:
		return "Both players must be ready."
	if op != "concede" and (not _connected(room.seats[0]) or not _connected(room.seats[1])):
		return SEAT_AWAY
	var generation: int = room.match.state_generation
	var draft: Dictionary = room.match.actions.draft.duplicate()
	var error: String = room.match.act(seat, action)
	# A refused cast may still change its private target-count/payment draft;
	# multi-step payments can also change rules state before a later refusal.
	# A seat's Choose mana by hand switch (protocol 41) moves the room on the
	# same way: a preference, never a move.
	if (op == "mana_mark" or op == "payments_by_hand") and generation == room.match.state_generation \
			and draft == room.match.actions.draft:
		# A mark moves the room on as a mark (campaign 2026-12-01,
		# [method _mark_bump]): never a move the other seat's command can
		# be stale for. A taken one moves it on even when it changed
		# nothing (clearing a card that wears no mark): a client's
		# SgDuelView keeps its table locked after a taken op until a view
		# of a later revision arrives, and every published client does.
		if error.is_empty():
			_mark_bump(room)
	elif error.is_empty() or generation != room.match.state_generation or draft != room.match.actions.draft:
		room.revision += 1
	if tournament != null:
		var storage_error := tournament.collect_result(room)
		if not storage_error.is_empty(): return storage_error
	return error


## A MARK MOVES THE ROOM ON, AND NOTHING ELSE (campaign 2026-12-01). A
## taken mana mark bumps the room's revision as before — the marking
## seat's view names its marks, and the views are cached by revision — and
## the room remembers the run of bumps that were marks alone: `mark_base`,
## the revision before the first of them, and `marked_at`, the revision
## after the last. Any other bump leaves `marked_at` behind.
func _mark_bump(room: Dictionary) -> void:
	if int(room.get("marked_at", -1)) != int(room.revision):
		room.mark_base = int(room.revision)
	room.revision += 1
	room.marked_at = int(room.revision)


## Did only mana marks move [param room] on since [param revision]? Then a
## command built on that revision was built on the same duel: a mark is a
## seat's preference, never a move ([method SgPracticeMatch.act] takes it
## from either seat at any moment), and the other seat's Attack or Pass
## sent as the mark arrived is no older for it. Before this, an idle seat's
## marks — even ones that changed nothing — made every move of the
## deciding seat fail with "The room changed." No wire change: the
## revision a client echoes is the one it was sent.
func _marks_alone_since(room: Dictionary, revision: int) -> bool:
	var now := int(room.get("revision", -1))
	return now >= 0 and int(room.get("marked_at", -1)) == now and revision < now \
		and revision >= int(room.get("mark_base", now))


## Two Ready marks and two live connections are the whole condition for a
## duel, whichever of them arrives last: a Ready click, or a reconnection.
func _start_if_both_ready(room: Dictionary) -> void:
	if room.is_empty() or room.match != null or room.ready != [true, true]:
		return
	if not _connected(room.seats[0]) or not _connected(room.seats[1]):
		return
	room.match = _create_match(room.decks, [_guest_name(room.seats[0]), _guest_name(room.seats[1])], _table_rules(room))
	_watch_record(room)
	_attach_bots(room)


## Pass [param room]'s recording failures to [signal record_failed] — one
## that stopped the recording as it started, inside [method _create_match],
## at once.
func _watch_record(room: Dictionary) -> void:
	var match_value: SgPracticeMatch = room.get("match")
	if match_value == null: return
	var room_id := String(room.get("id", ""))
	# Raised on a decision's thread too ([member bot_threads]): the lobby
	# hears it on its own ([method _record_failed_in]).
	match_value.record_failed.connect(func(message: String) -> void: _record_failed_in(room_id, message))
	if match_value.record_error != "":
		record_failed.emit(room_id, match_value.record_error)


func _create_match(decks: Array, names: Array, rules: Dictionary = {}) -> SgPracticeMatch:
	# The referee chooses its seed. Tests may override this factory on their
	# own server; no wire command can choose or retrieve a live game's seed.
	var match_value := SgPracticeMatch.new(-1, decks, names, rules)
	match_value.record_public()
	return match_value


func _guest_name(sid: int) -> String:
	if not _sessions.has(sid):
		return "Empty seat"
	var nickname: String = _sessions[sid].nickname
	if _is_bot(sid): return nickname
	# Display only. Seat authority always comes from the secret session capability.
	return "Guest %d" % sid if nickname.is_empty() else "%s (Guest %d)" % [nickname, sid]


## "own" when every seat brings a deck, "fixed" when the table deals one.
func _deck_rule(room: Dictionary) -> String:
	return "fixed" if not room.get("fixed", {}).is_empty() else "own"


func _table_deck(room: Dictionary) -> Dictionary:
	return room.get("fixed", {}).duplicate(true)


## The table's rules: what the host command carried, or the standard table
## for a room built without one (a tournament table carries its event's).
func _table_rules(room: Dictionary) -> Dictionary:
	return SgTableRules.normalize(room.get("rules", {}))


## The table's one-line rules readout, written on the room the first time it
## is asked for: the brief builds a few RulesOptions, and the advert and
## every session's listing asked for it per room per frame (2026-10-02).
func _table_brief(room: Dictionary) -> String:
	if not room.has("brief"): room.brief = SgTableRules.brief(_table_rules(room))
	return room.brief


func _state(sid: int) -> Dictionary:
	var rooms: Array = []
	for room: Dictionary in _rooms.values():
		rooms.append({"id": room.id, "name": room.name, "host": _guest_name(room.seats[0]),
			"open": room.match == null and room.seats[1] == 0 and _connected(room.seats[0]),
			"decks": _deck_rule(room), "deck": String(room.get("fixed", {}).get("name", "")),
			"rules": _table_brief(room)})
	var own: Dictionary = _rooms.get(_sessions[sid].room, {})
	var view: Dictionary = {}
	if not own.is_empty():
		var seat := int(own.seats.find(sid))
		view = {"id": own.id, "name": own.name, "seat": seat,
			"names": [_guest_name(own.seats[0]), _guest_name(own.seats[1])],
			"revision": own.revision, "ready": own.ready.duplicate(),
			"connected": [_connected(own.seats[0]), _connected(own.seats[1])],
			"deck_names": [own.decks[0].get("name", "Forest practice"), own.decks[1].get("name", "Forest practice")],
			"deck": own.decks[seat].duplicate(true),
			"decks": _deck_rule(own), "fixed_deck": String(own.get("fixed", {}).get("name", "")),
			"rules": _table_rules(own), "game": _room_game(own, seat)}
		# Only a record the host really has (h5-5): the seat's Export MPN
		# is offered by this field. While the table's computer thinks, the
		# record as it stood when it started ([member _thinking]).
		var think: Dictionary = _thinking.get(String(own.id), {})
		if not think.is_empty():
			if String(think.record) != "": view.mpn = String(think.record)
		else:
			var record := _record_of(own)
			if record != null:
				view.mpn = record.record_id
		# A seat whose deck holds community cards is tagged at the table.
		var community := [not SgDeckCatalog.community_cards(own.decks[0]).is_empty(),
			not SgDeckCatalog.community_cards(own.decks[1]).is_empty()]
		if community[0] or community[1]:
			view.community = community
		if _is_bot(own.seats[0]) or _is_bot(own.seats[1]):
			view.bots = []
			for sid_value: int in own.seats:
				view.bots.append(_sessions[sid_value].bot.duplicate(true) if _is_bot(sid_value) else {})
		if own.has("t_pair") and tournament != null:
			view.tournament = tournament.context(own)
			view.names = []
			for pid: int in tournament.event.pairing(own.t_pair).players: view.names.append(tournament.event.entrant(pid).name)
	var result := {"type": "state", "rooms": rooms, "room": view}
	if tournament != null: result.tournament = tournament.view(sid)
	return result


func _room_game(room: Dictionary, seat: int) -> Dictionary:
	if room.match == null: return {}
	# While the table's computer thinks, the view taken as it started: the
	# game is the decision's, and a view is never built from it meanwhile
	# ([member _thinking]; [method _publish] may have emptied the cache).
	var think: Dictionary = _thinking.get(String(room.id), {})
	if not think.is_empty() and think.match == room.match:
		return think.views.get(seat, {})
	var cached: Dictionary = _view_cache.get(room.id, {})
	if cached.is_empty() or cached.revision != room.revision or cached.match != room.match:
		cached = {"revision": room.revision, "match": room.match, "views": {}, "refused": {}}
		_view_cache[room.id] = cached
	if not cached.views.has(seat):
		cached.views[seat] = room.match.view(seat)
		# NEVER A VIEW THE OTHER END MUST REFUSE (bug pass 2026-10-04). The
		# client validates every state (SgViewProtocol) and stops on a bad
		# one with "Host sent an invalid response" — protocol 26's Heat Wave
		# rows outgrew MAX_CARDS on a legal board and cut the defender off
		# with no word of why. The host runs the same check once per view
		# built, logs the room, and tells that seat why (_flush_publish).
		if not SgViewProtocol.game(cached.views[seat]):
			cached.refused[seat] = true
			push_warning("SGManalink: the referee's view of room %s (%s) for seat %d at revision %d fails the protocol check; that seat is told and disconnected." % [
				room.id, room.name, seat, int(room.revision)])
	return cached.views[seat]


## Did the referee's latest view of [param sid]'s own duel fail the wire
## check? Read after [method _state] built it.
func _view_refused(sid: int) -> bool:
	var room: Dictionary = _rooms.get(_sessions[sid].room, {})
	if room.is_empty() or room.match == null: return false
	var think: Dictionary = _thinking.get(String(room.id), {})
	if not think.is_empty() and think.match == room.match:
		return think.refused.has(room.seats.find(sid))
	var cached: Dictionary = _view_cache.get(room.id, {})
	return not cached.is_empty() and cached.match == room.match and cached.revision == room.revision \
		and cached.refused.has(room.seats.find(sid))


func _publish(changed_room := "*", requester := 0, listings := true) -> void:
	# A no-argument call is an explicit refresh (also used by test fixtures).
	# An explicitly empty room only updates listings; it cannot dirty all duels.
	var refresh_all := changed_room == "*"
	if refresh_all: _view_cache.clear()
	elif not changed_room.is_empty(): _view_cache.erase(changed_room)
	for sid: int in _sessions:
		if _connected(sid) and not _is_bot(sid):
			if refresh_all or sid == requester or (tournament != null and sid == tournament.organiser) \
				or (not changed_room.is_empty() and _sessions[sid].room == changed_room) or listings:
				_pending_publish[sid] = true
	if not _flush_queued:
		_flush_queued = true
		_flush_publish.call_deferred()


func _flush_publish() -> void:
	_flush_queued = false
	var pending := _pending_publish.keys()
	_pending_publish.clear()
	for sid in pending:
		if _connected(sid) and not _is_bot(sid):
			var message := _state(sid)
			if _view_refused(sid): _reject(_sessions[sid].peer, VIEW_REFUSED)
			else: _send(_sessions[sid].peer, _journal_news(sid, message))


## ONLY THE JOURNAL'S NEWS GOES OUT AGAIN (smoothness campaign 2026-12-16,
## slan-3). Every state carried the seat's whole journal — up to
## [constant SgJournal.LIMIT] lines, a third of a late game's bytes, encoded
## by the host and decoded and checked by the guest every time — to a
## connection that held all but the newest. [param message] ([method
## _state]) goes out with only the lines [param sid]'s connection has not
## been sent at its room; the first state after its hello, a new room or a
## gap carries the whole journal, as before. The field keeps its shape (a
## run of consecutive lines, [method SgViewProtocol.journal]), and the
## client puts the news after what it holds ([method SgLocalClient
## ._with_journal]): every reader of its state sees the whole journal. The
## referee's cached view is never changed: the message's game is a copy.
func _journal_news(sid: int, message: Dictionary) -> Dictionary:
	var room: Dictionary = message.get("room", {})
	var game: Variant = room.get("game")
	if not game is Dictionary or (game as Dictionary).is_empty() or not game.get("journal") is Array:
		return message
	var journal: Array = game.journal
	var mark: Dictionary = _journal_sent.get(sid, {})
	var last := int(mark.get("serial", 0)) if String(mark.get("room", "")) == String(room.id) else 0
	_journal_sent[sid] = {"room": String(room.id), "serial": int(journal.back().serial) if not journal.is_empty() else last}
	if last <= 0 or journal.is_empty() or int(journal[0].serial) > last + 1:
		return message
	var news: Dictionary = (game as Dictionary).duplicate()
	news.journal = journal.slice(clampi(last - int(journal[0].serial) + 1, 0, journal.size()))
	room.game = news
	return message
