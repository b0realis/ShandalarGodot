class_name SgProtocol
extends RefCounted
## [QoL] Unrated loopback/LAN protocol. Data only; no Variant object decoding or RPC.
## Version this independently from the application release and future rated protocol.

## 26 (Pack 8, 2026-10-03): phased-out permanents (each seat's `phased_out`
## list, two flags, the "held by" pairs), Heat Wave's block life taxes and
## the hand's special-action discard (`discard_special`).
## 27 (Mirage bug pass, 2026-10-04): Heat Wave's `block_taxes` are one row
## per tax, `[tax, life, attackers, blockers]` — 26's row per blocker ×
## attacker × tax outgrew [constant MAX_CARDS] on a legal board.
## 28 (Pack 9 — the Tempest block, 2026-10-06): three combat flags (a block
## requirement each combat or this turn, "blocks shadow"), the seat's
## special actions as rows (`special_rows`: a licid's end, an ignored
## curse), the attack companions a predicate requirement drags in
## (`attack_companions`, Magnetic Web) and a target slot whose count an
## earlier target sets (`counts`, Reap). Payment rows a permanent grants
## (Dream Halls, Aluren) and buyback rows ride the existing `modes`.
## 29 (whole-game campaign, 2026-10-07): a choice's lines name the board
## card each stands for (`choice.cards`, a handle or "" per line), so two
## same-named permanents can be told apart at a network table.
## 30: read-only, bounded public MPN download for either finished seat.
## 31 (Pack 10 — the Urza block, 2026-11-06): the top card of a library a
## seat may see — played with revealed (Field of Dreams, Temporal
## Aperture's reveal) or named by a zone permission of its owner's — is a
## card of the view (`library_top`, a handle, a face and a presentation
## row), so the permitted seat plays or casts it with the existing `play`
## and `prepare` ops; and each face says whether a zone permission covers
## it (`zone_playable`: a graveyard land under Yawgmoth's Will). Cycling
## and the Urza block's new questions ride the existing `ability` action
## and question kinds. A `mana` command may name the colour of a
## colour-choice source (`color`, optional — Fellwar Stone, Reflecting
## Pool, 2026-11-11); without it the referee asks as before. Added to 31
## before any build that speaks 31 was released.
## 32 (2026-11-17): the build stamp may carry an optional `community` key
## and the room view an optional `community` seat pair; an older build
## would drop such a stamp, so it lists a 32 host as another version.
## Before any hello, a connection holding the access code may ask for the
## host's community cards ([SgCardTransfer]): their list (`cards`: each
## card's name, playing digest and zip size, and the host's mark) and
## each card's zip in chunks (`card`, by name and offset). The host serves
## only the zips of its own cards, by name; no path crosses the wire.
## 33 (2026-11-30, folded into 0.70.18): a seat sets or clears its own
## "Choose the mana for its payments" mark on a card with `mana_mark`
## (`card`, a handle of its view; `on`, a bool) — the op names no seat, the
## connection does — and the seat's view names its own marks
## (`presentation.mana_marks`, handles of permanents that view carries).
## A 32 host dropped a guest over the unknown op and a 32 guest refused the
## view over the unknown key, so the version moved; 32 is still named
## ([method subprotocols]), so a 32 build is told, not hung up on.
## 34 (2026-12-08, GitHub issue #24): a seat CHOOSES THE MANA of its own
## waiting cast (Options' `Choose mana by hand`, or Shift+click). Its
## `submit` may say so (`hand`, optional, only ever true): the referee then
## sets that seat's floating mana aside, where no payment reaches it, and
## the mana the seat gives the cast pays it — a source tapped with `mana`,
## or the pool's mana one colour at a time with the new `spend` op
## (`color`, one Mtg.ManaColor flag; `count`, how many of it, at most what
## is set aside). The seat's view names what waits aside
## (`presentation.draft.aside`, optional: [W, U, B, R, G, C]). A 33 host
## dropped a guest over the unknown key and op, so the version moved.
## 35 (2026-12-09, the rules campaign): while a seat declares attackers or
## blockers, its view names each creature's companion rule
## (`presentation.companions`, optional: Okk's "can't block unless a
## creature with greater power also blocks" and its kin), so a guest's own
## screen refuses an illegal declaration in the local words before it is
## sent. A 34 guest refused the view over the unknown key, so the version
## moved. The same release's held questions (the damage order in combat,
## "Pay for attacker / blocker") ride the existing `choice` op.
## 36 (2026-12-10, the rules-engine campaign): the 1997 potential draws —
## each player's `presentation.players[i].potential_draws` (required) and
## the `draw` command (no fields) a guest sends to draw one — and the table
## rules carry the new fork `no_window_after_combat_damage`. A 35 guest
## refused the view over the unknown key, so the version moved.
## 37 (2026-12-11, the AI campaign): the table rules and each seat's
## `presentation.rules` carry the new fork `shields_before_damage_effects`
## ("Shields before other damage effects"). A 36 guest refused the exact-key
## table rules over the unknown key, so the version moved.
## 38 (2026-12-15, the duel-screen campaign), five additions to a seat's
## view, one bump: each row of `presentation.cards[].flags` carries
## `cur_min_blockers` (a count, required: the blockers an attacker that
## "can't be blocked except by N or more creatures" needs), so a seat's own
## screen shows the count plates and answers a short block before it is
## sent, and the referee answers a whole block lineup before it declares
## it (`Illegal block. ….`) on the existing `block` op; every card carries
## `effects` and the presentation `seat_effects` (the effect cards' notes
## of `Show invisible effects`, rows `[title, text, source]` of strings, at
## most 16 a card or a seat — [method SgViewProtocol.effect_rows]);
## `presentation.players[i].lich_cards` (required: the Lich register's
## number, counted by the referee, who alone knows the tokens);
## `presentation.events` tells a mana burn and a card's coin flip as two
## more kinds, `burn` (`seat`, `amount`) and `coin` (`seat`, `won`,
## `card`), each with a `serial` of its own; and nine more sound cue
## names ([constant SgDuelPresentation.CUES]: regenerate, control change,
## the fast effect's two, counter, removed from game, color change, text
## change, shuffle). A 37 guest refused the view over the unknown keys, so
## the version moved.
## 39 (2026-12-15, the follow-up round): THE CONTROLLER'S LOOK (CR 708.5,
## "you may look at ... face-down permanents you control at any time"). A
## card row may carry one more key, `look` — the card's name — and the
## referee writes it only on the row of a face-down permanent (on the
## battlefield or phased out), in the view of the seat that controls it
## (SgPracticeMatch._cards); that seat's own question lines and target
## labels word the card `<name> (face down) — yours`. The other seat's row
## and labels are what they were (`Face-down creature`, no such key). A
## seat refuses a `look` on anything else — a card that is not `masked`, a
## card off the table, a card another seat controls
## ([method SgViewProtocol.cards], [method SgViewProtocol.linked_cards],
## [method SgViewProtocol.own_looks]). The name alone crosses: the seat's own
## catalogue supplies the card. A 38 guest refused the view over the
## unknown key, so the version moved. (The same round: a refused attack
## declaration no longer empties a seat's pencilled attackers — the seat's
## own screen, nothing on the wire.)
## PROTOCOL 40 (the smoothness campaign, 2026-12-16): a state's `journal`
## carries only the lines its connection has not had at that room — the
## whole journal on the first state after a hello, a new room or a gap —
## and the client appends them to what it holds (the newest 256 kept). The
## field's shape is unchanged, its meaning is not: a 39 seat would read a
## short journal as the whole one, so the version moved.
## PROTOCOL 41 (the campaign of 2026-12-18): a text change in a seat's view
## names the card that made it and whether it ends at end of turn
## (`text_effects`: `source`, `until_eot`); a waiting payment's aside carries
## a seventh count, the artifact-only colorless; and a person's seat sends
## its Choose mana by hand switch (`payments_by_hand`), so a payment a card
## asks for as it resolves holds the pool for that seat as at a local table.
## A 40 seat's six-count aside is refused, so the version moved.
const VERSION := 41
const SUBPROTOCOL := "sgmanalink-local-v41"
## THE OPEN TABLE (2026-09-18): a table is hosted with a deck rule — "own"
## (everyone brings a deck) or "fixed" (the host's deck is dealt to both).
const DECK_RULES := ["own", "fixed"]
const NICKNAME_LIMIT := 20
const MAX_BYTES := 2097152
const MAX_COMMAND_BYTES := 32768
const MAX_CARDS := 512
const FIELDS := {
	"host": ["name", "decks", "deck"], "join": ["room"], "ready": ["value"], "leave": [],
	"keep": [], "mulligan": [], "pass": [], "play": ["card"],
	"tap": ["card"], "attack": ["cards"], "block": ["pairs"],
	"damage": ["points"], "discard": ["cards"], "concede": [],
	"deck": ["name", "cards", "sideboard"],
	"prepare": ["card", "kind", "index", "x", "mode"],
	"submit": ["targets"], "cancel": [], "choice": ["picks"],
	"attack_bands": ["cards", "bands"],
	"special": ["index"],
	"discard_special": ["card"],
	"order": ["play"], "mana": ["card", "index"],
	"mana_mark": ["card", "on"],
	# Protocol 41 (campaign 2026-12-18, oduel D2): the seat's `Choose mana
	# by hand` for the payments a card asks for as it resolves.
	"payments_by_hand": ["on"],
	"spend": ["color", "count"],
	# The 1997 potential draw (RulesOptions.potential_draws): take one.
	"draw": [],
	"autopay": ["excluded", "count"],
	"autoprepare": ["card", "kind", "index", "mode", "excluded", "count"],
	"remove_guest": [],
	"add_bot": ["bot", "deck"], "remove_bot": [],
	"t_bots": ["event", "count", "bot", "deck"],
	"t_join": ["event"], "t_ready": ["event", "value", "round", "game"],
	"t_deck": ["event", "name", "cards", "sideboard"], "t_choose": ["event", "index"],
	"t_start": ["event"], "t_next": ["event"], "t_return": ["event"],
	"t_withdraw": ["event"], "t_remove": ["event", "player"],
	"t_recover": ["event", "code"], "t_cancel": ["event"], "t_retry": ["event"],
	"t_clear": ["event"],
	"t_close": ["event"],
	"t_pause": ["event"], "t_resume": ["event"],
	"t_rule": ["event", "pair", "winner"],
}
## Earlier versions a handshake still names (see [method subprotocols]).
const OLDER_SUBPROTOCOLS := 64
const SUBPROTOCOL_PREFIX := "sgmanalink-local-v"
## Bit 7 of each of eight bytes read as one little-endian int64
## (0x8080808080808080): [method decode_payload]'s ASCII check.
const _HIGH_BITS := -9187201950435737472
## THE WIRE'S PATTERNS ARE BUILT AS THE SCRIPT LOADS (campaign 2026-12-20,
## flan), read-only after: never assigned on a first ask, which two threads
## could make together — a LAN host's computer decides on a thread of its
## own (SgLocalServer._think), and the Deck Lab's 2026-12-06 crash was a
## static filled that way (tests/unit/test_c13_G3_thread_caches.gd).
static var _unicode_pattern := RegEx.create_from_string("[^\\x{0}-\\x{7f}]")
static var _short_pattern := RegEx.create_from_string("^[A-Za-z0-9 _-]+\\z")
static var _token_pattern := RegEx.create_from_string("^[0-9a-f]{64}\\z")


## THE OTHER VERSION IS NAMED, NOT HUNG UP ON (bug pass 2026-10-03). Every
## protocol bump renames the WebSocket subprotocol, so two builds a version
## apart failed the handshake itself: no message could cross, and the guest
## retried "Host unavailable" forever. Both ends now name this version first
## and every earlier one after it. A host completes an earlier guest's
## handshake only to refuse it with the versions named; a guest that finds
## its host chose an earlier version names that itself and stops. Wire
## messages and [constant VERSION] are unchanged.
static func subprotocols() -> PackedStringArray:
	var names := PackedStringArray([SUBPROTOCOL])
	for older in range(VERSION - 1, maxi(0, VERSION - 1 - OLDER_SUBPROTOCOLS), -1):
		names.append(subprotocol_name(older))
	return names


static func subprotocol_name(version: int) -> String:
	return SUBPROTOCOL_PREFIX + str(version)


## The protocol version a negotiated subprotocol names; 0 for any other text.
static func subprotocol_version(name: String) -> int:
	if not name.begins_with(SUBPROTOCOL_PREFIX): return 0
	var digits := name.substr(SUBPROTOCOL_PREFIX.length())
	if not digits.is_valid_int() or str(int(digits)) != digits or int(digits) < 1: return 0
	return int(digits)


static func integer(value: Variant, low := 0, high := 1000000) -> bool:
	return (value is int or value is float) and is_finite(float(value)) \
		and float(value) == floor(float(value)) and value >= low and value <= high


static func exact(value: Dictionary, keys: Array) -> bool:
	if value.size() != keys.size():
		return false
	for key in keys:
		if not value.has(key):
			return false
	return true


## Letters, digits, spaces, dashes and underscores, not all spaces. The
## character test is one native match, not a GDScript loop per character
## (robustness campaign 2026-10-12: every state a guest reads checks
## hundreds of these).
static func short_text(value: Variant, limit := 32) -> bool:
	if not value is String or value.is_empty() or value.length() > limit:
		return false
	return _short_pattern.search(value) != null and not value.strip_edges().is_empty()


static func token(value: Variant) -> bool:
	if not value is String or value.length() != 64:
		return false
	return _token_pattern.search(value) != null


static func nickname(value: Variant) -> bool:
	return value is String and (value.is_empty() or short_text(value, NICKNAME_LIMIT)) \
		and value == value.strip_edges()


## Is an UNTRUSTED field exactly this word? GDScript raises "Invalid
## operands" on `5 == "hello"` instead of answering false, so a decoded
## message's own text is compared through this, never with == directly.
static func literal(value: Variant, expected: String) -> bool:
	return value is String and value == expected


static func decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() > MAX_COMMAND_BYTES:
		return {}
	var message := decode_payload(bytes, 6)
	return message if valid(message) else {}


## ASCII JSON, an object at the top, nested at most [param max_depth] deep
## (the top object counts one) — or {}.
##
## CHECKED NATIVELY (robustness campaign 2026-10-12). A GDScript loop over
## every byte — NUL, past 127, bracket depth — was 6-14 ms of a late-game
## state (40-80 KB) on every guest action, twice that on a slow machine.
## Now a NUL is found natively, bytes past 127 are tested eight at a time,
## Godot's own parser (which refuses its own recursion limit, 1024 deep,
## without a word) reads the text, and the nesting is measured on the
## parsed tree, containers only.
static func decode_payload(bytes: PackedByteArray, max_depth := 12) -> Dictionary:
	if bytes.is_empty() or bytes.size() > MAX_BYTES:
		return {}
	if bytes.find(0) >= 0 or not _ascii(bytes):
		return {}
	var parser := JSON.new()
	if parser.parse(bytes.get_string_from_ascii()) != OK or not parser.data is Dictionary:
		return {}
	if not _nested_within(parser.data, max_depth):
		return {}
	return parser.data


## No byte past 127: the bytes read as little-endian int64 words, each
## tested against the eight high bits at once.
static func _ascii(bytes: PackedByteArray) -> bool:
	var padded := bytes
	if bytes.size() % 8 != 0:
		padded = bytes.duplicate()
		padded.resize((bytes.size() + 7) / 8 * 8)
	for word in padded.to_int64_array():
		if word & _HIGH_BITS != 0:
			return false
	return true


## Does [param value] open at most [param room] containers, itself included?
static func _nested_within(value: Variant, room: int) -> bool:
	if value is Dictionary:
		if room <= 0:
			return false
		for item in value.values():
			if (item is Dictionary or item is Array) and not _nested_within(item, room - 1):
				return false
	elif value is Array:
		if room <= 0:
			return false
		for item in value:
			if (item is Dictionary or item is Array) and not _nested_within(item, room - 1):
				return false
	return true


static func valid(message: Dictionary) -> bool:
	if not integer(message.get("v"), VERSION, VERSION):
		return false
	if literal(message.get("type"), "hello"):
		return exact(message, ["v", "type", "access", "resume", "nickname", "build", "stamp"]) \
			and token(message.access) and (literal(message.resume, "") or token(message.resume)) \
			and nickname(message.nickname) and token(message.build) and SgCompatibility.valid_stamp(message.stamp)
	if literal(message.get("type"), "abandon"): return exact(message, ["v", "type"])
	# THE COMMUNITY CARDS' TRANSFER (32, 2026-11-17), before any hello.
	if literal(message.get("type"), "cards"):
		return exact(message, ["v", "type", "access"]) and token(message.access)
	if literal(message.get("type"), "card"):
		return exact(message, ["v", "type", "access", "name", "offset"]) and token(message.access) \
			and SgCardTransfer.card_name(message.name) and integer(message.offset, 0, CommunityCards.MAX_ZIP)
	if literal(message.get("type"), "mpn"):
		return exact(message, ["v", "type", "room", "record", "offset"]) \
			and short_text(message.room, 16) and message.record is String \
			and (message.record == "" or short_text(message.record, 24)) \
			and integer(message.offset, 0, MpnCodec.MAX_BYTES)
	if not exact(message, ["v", "type", "seq", "room", "revision", "action"]):
		return false
	if not message.room is String or (message.room != "" and not short_text(message.room, 16)):
		return false
	if not literal(message.type, "command") or not integer(message.seq, 1) \
		or not integer(message.revision) or not message.action is Dictionary:
		return false
	var action: Dictionary = message.action
	var op: Variant = action.get("op")
	if not op is String or not FIELDS.has(op):
		return false
	var keys: Array = ["op"] + FIELDS[op]
	if op in ["deck", "t_deck"] and action.has("printings"): keys.append("printings")
	# THE TABLE RULES (2026-10-02): optional on a host command, so a sender
	# that says nothing opens the standard table.
	if op == "host" and action.has("rules"): keys.append("rules")
	if op == "mana" and action.has("color"): keys.append("color")
	# Protocol 34: a submit that chooses its mana by hand (issue #24).
	if op == "submit" and action.has("hand"): keys.append("hand")
	if not exact(action, keys):
		return false
	if op.begins_with("t_") and not token(action.event): return false
	match op:
		"add_bot": return SgBotPlayer.valid(action.bot) and SgDeckCatalog.valid_payload(action.deck)
		"t_bots":
			return SgBotPlayer.valid(action.bot) and SgTournament.valid_deck(action.deck) \
				and integer(action.count, 1, SgTournament.MAX_PLAYERS)
		"t_recover": return token(action.code)
		"t_remove": return integer(action.player, 1)
		"t_rule": return integer(action.pair, 1, SgTournament.MAX_PAIR_ID) and integer(action.winner, 1)
		"t_choose": return integer(action.index, 0, 15)
		"order": return action.play is bool
		"mana":
			return short_text(action.card, 16) and integer(action.index, 0, 63) \
				and (not action.has("color") or integer(action.color, 1, 63))
		"autopay": return handles(action.excluded) and integer(action.count, 1, MAX_CARDS)
		"autoprepare":
			return short_text(action.card, 16) and action.kind in ["spell", "ability"] \
				and integer(action.index, 0, 63) and integer(action.mode, 0, 63) \
				and handles(action.excluded) and integer(action.count, 1, MAX_CARDS)
		"special": return integer(action.index, 0, MAX_CARDS)
		"deck", "t_deck":
			return SgViewProtocol.text(action.name, 128) and not action.name.strip_edges().is_empty() \
				and names(action.cards, 250) and names(action.sideboard, 250) \
				and DeckPrintings.valid_map(action.get("printings", {}), action.cards + action.sideboard)
		"prepare":
			return short_text(action.card, 16) and action.kind in ["spell", "ability", "mana"] \
				and integer(action.index, 0, 63) and integer(action.x, 0, 1000) and integer(action.mode, 0, 63)
		"spend": return spend_color(action.color) and integer(action.count, 1, 1000000)
		"submit":
			if action.has("hand") and not action.hand is bool:
				return false
			if not action.targets is Array or action.targets.size() > MAX_CARDS:
				return false
			for target in action.targets:
				if not target is Array or target.size() != 2 or not short_text(target[0], 16) \
					or not integer(target[1], 0, 1000):
					return false
		"choice": return indices(action.picks, MAX_CARDS)
		"attack_bands":
			if not handles(action.cards) or not action.bands is Array or action.bands.size() > MAX_CARDS:
				return false
			for band in action.bands:
				if not handles(band): return false
		"host":
			if not short_text(action.name) or not action.decks in DECK_RULES or not action.deck is Dictionary:
				return false
			if action.has("rules") and not SgTableRules.valid(action.rules): return false
			return action.deck.is_empty() if action.decks == "own" else SgDeckCatalog.valid_payload(action.deck)
		"join": return short_text(action.room, 16)
		"ready": return action.value is bool
		"t_ready": return action.value is bool and integer(action.round, 0, SgTournament.MAX_ROUNDS) and integer(action.game, 0, SgTournament.MAX_GAMES)
		"play", "tap", "discard_special": return short_text(action.card, 16)
		"mana_mark": return short_text(action.card, 16) and action.on is bool
		"payments_by_hand": return action.on is bool
		"attack", "discard":
			if not action.cards is Array or action.cards.size() > MAX_CARDS:
				return false
			for handle in action.cards:
				if not short_text(handle, 16):
					return false
		"block", "damage":
			var pairs: Variant = action.get("pairs", action.get("points"))
			if not pairs is Array or pairs.size() > MAX_CARDS:
				return false
			for pair in pairs:
				if not pair is Array or pair.size() != 2 or not short_text(pair[0], 16):
					return false
				if op == "block" and not short_text(pair[1], 16):
					return false
				if op == "damage" and not integer(pair[1], 0, 1000000):
					return false
	return true


## The six colours of mana a `spend` may name (protocol 34): one
## Mtg.ManaColor flag, never a mask.
const SPEND_COLORS: Array[int] = [Mtg.ManaColor.W, Mtg.ManaColor.U, Mtg.ManaColor.B,
	Mtg.ManaColor.R, Mtg.ManaColor.G, Mtg.ManaColor.C]


static func spend_color(value: Variant) -> bool:
	return integer(value, 1, 32) and SPEND_COLORS.has(int(value))


static func names(value: Variant, maximum: int) -> bool:
	if not value is Array or value.size() > maximum: return false
	for item in value:
		if not SgViewProtocol.text(item, 128) or item.is_empty(): return false
	return true


static func handles(value: Variant) -> bool:
	if not value is Array or value.size() > MAX_CARDS: return false
	for item in value:
		if not short_text(item, 16): return false
	return true


static func indices(value: Variant, maximum: int) -> bool:
	if not value is Array or value.size() > maximum: return false
	for item in value:
		if not integer(item, 0, 4095): return false
	return true


## ASCII wire framing still permits printed names such as Junún Efreet.
static func encode(value: Dictionary) -> String:
	# Scan in native code and join chunks once, not one allocation per character.
	var json := JSON.stringify(value)
	var chunks := PackedStringArray()
	var start := 0
	for found in _unicode_pattern.search_all(json):
		chunks.append(json.substr(start, found.get_start() - start))
		var code: int = found.get_string().unicode_at(0)
		if code <= 65535:
			chunks.append("\\u%04x" % code)
		else:
			code -= 65536
			chunks.append("\\u%04x\\u%04x" % [55296 + (code >> 10), 56320 + (code & 1023)])
		start = found.get_end()
	chunks.append(json.substr(start))
	return "".join(chunks)
