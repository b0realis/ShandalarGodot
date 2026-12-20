class_name SgViewProtocol
extends RefCounted
## [QoL] Validate untrusted host DTOs before the client UI indexes any field.
## No object/resource decoding or unconstrained UI arrays.


## Built as the script loads, read-only after (campaign 2026-12-20, flan):
## a decision's thread at a LAN host reads it too ([method text]).
static var _plain_pattern := RegEx.create_from_string(
	"^[^\\x{0}-\\x{9}\\x{b}-\\x{1f}\\x{7f}-\\x{9f}\\x{202a}-\\x{202e}\\x{2066}-\\x{2069}]*\\z")


## Display-safe text: no control character but the newline, no C1 control,
## no bidirectional override or isolate. One native match over the whole
## string (robustness campaign 2026-10-12) — the GDScript loop per
## character it replaces was most of a guest's 6-10 ms validating a
## late-game state (rules texts run to 4 KB). The match fails closed: text
## the matcher cannot read at all is refused, as text with a forbidden
## character is.
static func text(value: Variant, limit := 128) -> bool:
	if not value is String or value.length() > limit:
		return false
	if value.is_empty():
		return true
	# Another computer's words: a line crowded with emoji would stop the
	# engine's text server where it is shown (TextGuard).
	if TextGuard.too_many_in_a_line(value):
		return false
	return _plain_pattern.search(value) != null


static func valid(message: Dictionary) -> bool:
	# Every field below arrives from another computer with an unknown type,
	# and GDScript raises on `5 == "welcome"` rather than answering false.
	# Match on text only, and read each field through a typed check.
	if not message.get("type") is String:
		return false
	match message.type:
		"mpn": return MpnDownload.valid_message(message)
		"welcome":
			return SgProtocol.exact(message, ["type", "v", "resume", "seq", "guest", "build"]) \
				and SgProtocol.integer(message.v, SgProtocol.VERSION, SgProtocol.VERSION) and SgProtocol.token(message.resume) \
				and SgProtocol.integer(message.seq) and text(message.guest, 40) and SgProtocol.token(message.build)
		"ack":
			return SgProtocol.exact(message, ["type", "seq", "ok", "error"]) \
				and SgProtocol.integer(message.seq, 1) and message.ok is bool and text(message.error, 512)
		"fatal":
			return SgProtocol.exact(message, ["type", "error"]) and text(message.error, 512)
		"state":
			var fields := ["type", "rooms", "room"]
			if message.has("tournament"):
				fields.append("tournament")
				if not SgTournamentProtocol.view(message.tournament): return false
			if not SgProtocol.exact(message, fields) \
				or not message.rooms is Array or message.rooms.size() > SgLocalServer.MAX_ROOMS or not room(message.room):
				return false
			for item in message.rooms:
				if not item is Dictionary: return false
				var row_fields := ["id", "name", "host", "open", "decks", "deck"]
				if item.has("rules"):
					row_fields.append("rules")
					if not text(item.rules, 64): return false
				if not SgProtocol.exact(item, row_fields) \
					or not SgProtocol.short_text(item.id, 16) or not SgProtocol.short_text(item.name) \
					or not text(item.host, 40) or not item.open is bool \
					or not item.decks in SgProtocol.DECK_RULES or not text(item.deck, 128):
					return false
			return true
	return false


static func pair(value: Variant, booleans := false) -> bool:
	if not value is Array or value.size() != 2:
		return false
	for item in value:
		if (booleans and not item is bool) or (not booleans and not text(item, 40)):
			return false
	return true


static func room(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	if value.is_empty():
		return true
	var fields := ["id", "name", "seat", "names", "revision", "ready", "connected", "game", "deck_names", "deck"]
	if value.has("mpn"):
		fields.append("mpn")
		if not SgProtocol.short_text(value.mpn, 24): return false
	# THE OPEN TABLE (2026-09-18): the table's deck rule and the assigned
	# deck's name. Optional in the DTO so a seat view built by hand stays valid.
	if value.has("decks") or value.has("fixed_deck"):
		fields.append_array(["decks", "fixed_deck"])
		if not value.get("decks") in SgProtocol.DECK_RULES or not text(value.get("fixed_deck"), 128): return false
	# THE TABLE RULES (2026-10-02): the table's life and forks, the same
	# shape the host command carried. Optional for the same reason.
	if value.has("rules"):
		fields.append("rules")
		if not SgTableRules.valid(value.rules): return false
	if value.has("bots"):
		fields.append("bots")
		if not value.bots is Array or value.bots.size() != 2: return false
		for bot in value.bots:
			if not bot is Dictionary or (not bot.is_empty() and not SgBotPlayer.valid(bot)): return false
	if value.has("tournament"):
		fields.append("tournament")
		if not SgTournamentProtocol.context(value.tournament): return false
	# The seats whose decks hold community cards (2026-11-17), optional.
	if value.has("community"):
		fields.append("community")
		if not pair(value.community, true): return false
	if not SgProtocol.exact(value, fields) \
		or not SgProtocol.short_text(value.id, 16) or not SgProtocol.short_text(value.name) \
		or not SgProtocol.integer(value.seat, 0, 1) or not SgProtocol.integer(value.revision) \
		or not pair(value.names) or not pair(value.ready, true) or not pair(value.connected, true) \
		or not game(value.game) or not SgProtocol.names(value.deck_names, 2) or value.deck_names.size() != 2 \
		or not deck(value.deck):
		return false
	# Protocol 39: a look is the view's own seat's and nobody else's.
	if not own_looks(value.game, int(value.seat)): return false
	return value.game.is_empty() or value.game.mode != "damage" or value.game.actor != value.seat \
		or not value.game.damage_request.is_empty()


## THE CONTROLLER'S LOOK IS ITS OWN (protocol 39, CR 708.5): in a view made
## for [param seat], every card that carries a `look` is one that seat
## controls. [param view] has passed [method game], which keeps a look on
## the table and on its controller's side ([method linked_cards]); the
## room names the seat the view is for.
static func own_looks(view: Dictionary, seat: int) -> bool:
	if view.is_empty(): return true
	for player in view.players:
		for zone in ["battlefield", "phased_out"]:
			for card in player[zone]:
				if card.has("look") and int(card.controller) != seat: return false
	return true


## A face's live activated abilities: a cost string and a regeneration
## flag each, bounded like the rest of the face.
static func abilities(value: Variant) -> bool:
	if not value is Array or value.size() > 64: return false
	for row in value:
		if not row is Dictionary or not SgProtocol.exact(row, ["cost", "regen"]) \
				or not text(row.cost, 128) or not row.regen is bool:
			return false
	return true


static func cards(value: Variant) -> bool:
	if not value is Array or value.size() > SgProtocol.MAX_CARDS:
		return false
	for card in value:
		if not card is Dictionary or not SgProtocol.exact(card, ["id", "name", "rules", "land",
			"power", "toughness", "print_power", "print_toughness", "tapped", "sick", "damage",
			"attacking", "blocking", "playable",
			"creature", "owner", "controller", "masked", "types", "colors", "keywords", "subtypes", "counters",
			"protection", "landwalk", "rampage", "prevention", "regeneration", "chosen", "shield", "attached", "abilities", "actions", "exile_playable", "zone_playable", "text_effects", "warded", "effects"] + (["printing"] if card.has("printing") else []) + (["look"] if card.has("look") else [])) \
			or not SgProtocol.short_text(card.id, 16) or not card_name(card.name) \
			or not text(card.rules, 4096) \
			or not text(card.shield, 128) \
			or not text(card.blocking, 16) \
			or (card.blocking != "" and not SgProtocol.short_text(card.blocking, 16)) \
			or not text(card.chosen, 128) or not text(card.attached, 16) \
			or (card.attached != "" and not SgProtocol.short_text(card.attached, 16)) \
			or not SgProtocol.indices(card.keywords, 64) or not SgProtocol.names(card.subtypes, 64) \
			or not SgProtocol.names(card.landwalk, 64) or not counters(card.counters) or not options(card.actions) \
			or not text_effects(card.text_effects) or (card.masked and not card.text_effects.is_empty()) \
			or not effect_rows(card.effects) or (card.masked and not card.effects.is_empty()) \
			or not abilities(card.abilities) or (card.masked and not card.abilities.is_empty()):
			return false
		for key in ["land", "tapped", "sick", "attacking", "playable", "creature", "masked", "exile_playable", "zone_playable", "warded"]:
			if not card[key] is bool:
				return false
		# THE CONTROLLER'S LOOK (protocol 39, CR 708.5): the name of a
		# face-down card, so only a masked row may carry one, and a card
		# name as `name` is one. Where it may lie and whose it may be:
		# [method linked_cards], [method own_looks].
		if card.has("look") and (not card.masked or not card_name(card.look)): return false
		# A zone permission (protocol 31) names a card its seat can see.
		if card.masked and card.zone_playable: return false
		# A masked face carries no ward: the board badges nothing on a
		# face-down card, and the flag would name what the mask hides.
		if card.masked and card.warded: return false
		var printing: Variant = card.get("printing", "")
		if not SgProtocol.literal(printing, "") and (card.masked or not DeckPrintings.valid_id(printing)): return false
		# ...and no PRINTED pair, for the same reason: the print is the
		# identity a face-down card exists to withhold.
		if card.masked and (card.print_power != 0 or card.print_toughness != 0): return false
		for key in ["power", "toughness", "print_power", "print_toughness", "damage", "rampage", "prevention", "regeneration"]:
			if not SgProtocol.integer(card[key], -1000000 if key.ends_with("power") or key.ends_with("toughness") else 0, 1000000):
				return false
		for key in ["types", "colors", "protection"]:
			if not SgProtocol.integer(card[key], 0, 65535): return false
		for keyword in card.keywords:
			if not SgProtocol.integer(keyword, 0, Mtg.Keyword.size() - 1): return false
		if not SgProtocol.integer(card.owner, 0, 1) or not SgProtocol.integer(card.controller, 0, 1): return false
		# A named shield without a shield left to spend is not a state the
		# referee can be in; the board would draw a reminder for nothing.
		if card.shield != "" and int(card.prevention) <= 0: return false
	return true


## THE EFFECT CARDS' NOTES (campaign 2026-12-15, `Show invisible
## effects`): rows `[title, text, source]` — what an effect card is titled,
## what it says, and the name of the card whose picture it wears ("" when
## that may not be said). Strings only, as the shield chip's lines are: no
## id, no Callable. On a card (`effects`, the lasting effects on that
## permanent) and for each seat (`presentation.seat_effects[seat]`, that
## seat's delayed triggers with no permanent under them). At most
## [constant EFFECT_ROWS] rows, each line bounded; a masked card carries
## none.
const EFFECT_ROWS := 16
const EFFECT_TITLE := 64
const EFFECT_TEXT := 512


static func effect_rows(value: Variant) -> bool:
	if not value is Array or value.size() > EFFECT_ROWS:
		return false
	for row in value:
		if not row is Array or row.size() != 3 \
				or not text(row[0], EFFECT_TITLE) or row[0].is_empty() \
				or not text(row[1], EFFECT_TEXT) or row[1].is_empty() \
				or not (literal_empty(row[2]) or card_name(row[2])):
			return false
	return true


static func literal_empty(value: Variant) -> bool:
	return value is String and value.is_empty()


## The referee's side of [method effect_rows]: [param notes]
## ([method MtgGame.effect_notes_on], [method MtgGame.effect_notes_loose])
## as rows the check above takes — cut to the bounds rather than refused,
## so a long line can never cost a guest the whole view.
static func effect_rows_of(notes: Array) -> Array:
	var rows: Array = []
	for note in notes:
		if rows.size() == EFFECT_ROWS:
			break
		var row := [String(note.get("title", "")).left(EFFECT_TITLE),
			String(note.get("text", "")).left(EFFECT_TEXT),
			String(note.get("source", "")).left(128)]
		if effect_rows([row]):
			rows.append(row)
	return rows


static func text_effects(value: Variant) -> bool:
	if not value is Array or value.size() > SgProtocol.MAX_CARDS:
		return false
	for effect in value:
		if not effect is Dictionary or not effect.get("kind") is String:
			return false
		var circle: bool = effect.kind == "circle_color"
		# Protocol 41 (campaign 2026-12-18, oduel D1): who made the change
		# ("" when the host may not say) and whether it ends at end of turn.
		if not SgProtocol.exact(effect, (["kind", "to"] if circle else ["kind", "from", "to"])
				+ ["source", "until_eot"]):
			return false
		if not effect.until_eot is bool or not (literal_empty(effect.source) or card_name(effect.source)):
			return false
		if effect.kind == "land_type":
			if not effect.from is String or not effect.to is String \
					or not Mtg.BASIC_LAND_COLORS.has(effect.from) or not Mtg.BASIC_LAND_COLORS.has(effect.to):
				return false
		elif effect.kind in ["color_word", "mana_color", "circle_color"]:
			var colors: Array = Mtg.ManaColor.values() if effect.kind == "mana_color" else Array(Mtg.WUBRG)
			for key in (["to"] if circle else ["from", "to"]):
				if not SgProtocol.integer(effect[key], 1, 32) or not colors.has(int(effect[key])):
					return false
		else:
			return false
	return true


static func game(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	if value.is_empty():
		return true
	if not SgProtocol.exact(value, ["players", "hand", "stack", "mode", "actor", "active", "turn",
		"step", "first", "winner", "draw", "discard_count", "damage_request", "choice", "announcement", "information", "specials", "presentation", "journal"]) \
		or not value.players is Array or value.players.size() != 2 or not cards(value.hand) \
		or not value.stack is Array or value.stack.size() > SgProtocol.MAX_CARDS \
		or value.mode not in ["priority", "opening", "attack", "block", "discard", "damage", "finished", "choice"] \
		or value.step not in Mtg.Step or not value.draw is bool \
		or not SgProtocol.integer(value.discard_count, 0, SgProtocol.MAX_CARDS) or not SgProtocol.integer(value.turn, 0, 1000000) \
		or not damage(value.damage_request) or not choice(value.choice) or not announcement(value.announcement) or not information(value.information) \
		or not labels(value.specials, SgProtocol.MAX_CARDS) or not presentation(value.presentation) or not journal(value.journal) \
		or value.presentation.chain.size() != value.stack.size() \
		or value.presentation.special_rows.size() != value.specials.size():
		return false
	for key in ["actor", "winner", "active", "first"]:
		if not SgProtocol.integer(value[key], -1 if key in ["actor", "winner"] else 0, 1):
			return false
	for i in 2:
		var player: Variant = value.players[i]
		if not player is Dictionary or not SgProtocol.exact(player, ["seat", "life", "hand_count",
			"library_count", "mana", "kept", "battlefield", "graveyard", "deck_name", "mana_colors", "revealed", "top", "library_top", "exile", "ante", "phased_out"]) \
			or not SgProtocol.integer(player.seat, i, i) \
			or not SgProtocol.integer(player.life, -1000000, 1000000) or not player.kept is bool \
			or not cards(player.battlefield) or not cards(player.graveyard) or not cards(player.revealed) \
			or not cards(player.phased_out) \
			or not cards(player.library_top) or player.library_top.size() > 1 \
			or (not player.library_top.is_empty() and int(player.library_top[0].owner) != i) \
			or not cards(player.exile) or not cards(player.ante) or not text(player.top, 128) \
			or not text(player.deck_name, 128) or not numbers(player.mana_colors, 6) or player.mana_colors.size() != 6:
			return false
		for key in ["hand_count", "library_count", "mana"]:
			if not SgProtocol.integer(player[key], 0, 1000000 if key == "mana" else SgProtocol.MAX_CARDS):
				return false
	for item in value.stack:
		if not item is Dictionary or not SgProtocol.exact(item, ["name", "controller", "details", "x", "targets"]) \
			or not text(item.name, 128) or not SgProtocol.integer(item.controller, 0, 1) \
			or not text(item.details, 4096) or not SgProtocol.integer(item.x, 0, 1000) \
			or not labels(item.targets, SgProtocol.MAX_CARDS):
			return false
	if value.mode == "damage":
		if value.presentation.assignment.is_empty(): return false
		var found := false
		for player in value.players:
			for card in player.battlefield:
				if card.id == value.presentation.assignment.source: found = true
		if not found: return false
	return linked_cards(value)


static func _zone_cards(index: Dictionary, values: Array, zone: String) -> bool:
	var seen := {}
	for card in values:
		if seen.has(card.id): return false
		seen[card.id] = true
		if index.has(card.id) and (index[card.id].zone != zone or index[card.id].card != card): return false
		index[card.id] = {"zone": zone, "card": card}
	return true


static func linked_cards(value: Dictionary) -> bool:
	# Physical zones cannot alias a handle. Own revealed hands and stack-source
	# faces may repeat a card, but must describe the same object consistently.
	var index := {}
	if not value.hand.is_empty():
		var owner := int(value.hand[0].owner)
		for card in value.hand:
			if int(card.owner) != owner: return false
		if not _zone_cards(index, value.hand, "hand/%d" % owner): return false
	for seat in 2:
		# A PHASED-OUT permanent is no battlefield card (CR 702.26b) but lies
		# on the table: a zone of its own here, never aliasing a present one.
		# So is a library's top card the seat may see (protocol 31).
		for zone in ["battlefield", "graveyard", "exile", "ante", "revealed", "phased_out", "library_top"]:
			if not _zone_cards(index, value.players[seat][zone],
				"%s/%d" % ["hand" if zone == "revealed" else zone, seat]): return false
	var objects := {}
	for row in value.presentation.chain:
		if objects.has(row.id): return false
		objects[row.id] = true
		if not row.face.is_empty():
			if index.has(row.face.id):
				if index[row.face.id].card != row.face: return false
			else: index[row.face.id] = {"zone":"stack", "card":row.face}
	for row in value.presentation.packets:
		if objects.has(row.id): return false
		objects[row.id] = true
	for id in objects:
		if index.has(id): return false
	# Protocol 39: a look rides a PERMANENT (phased out too), in the list of
	# the seat that controls it — never a card of a hand, a pile or the
	# stack alone.
	for entry in index.values():
		if not entry.card.has("look"): continue
		var side := str(int(entry.card.controller))
		if entry.zone != "battlefield/" + side and entry.zone != "phased_out/" + side: return false
	for row in value.presentation.cards:
		if not index.has(row.id): return false
	for entry in index.values():
		if entry.card.blocking != "" and not index.has(entry.card.blocking): return false
		# An attachment is a link the board draws between two cards it holds:
		# the aura gets no slot of its own and its HOST draws it again. A host
		# this view never carried would take the aura off the board entirely.
		if entry.card.attached != "" and not index.has(entry.card.attached): return false
	for pair_value in value.presentation.blocks:
		if not index.has(pair_value[0]) or (pair_value[1] != "" and not index.has(pair_value[1])): return false
	for band in value.presentation.bands:
		for id in band:
			if not index.has(id): return false
	for id in value.presentation.attackable + value.presentation.blocked:
		if not index.has(id): return false
	for row in value.presentation.blockable:
		if not index.has(row[0]): return false
		for id in row[1]:
			if not index.has(id): return false
	# Heat Wave's tax rows name attackers and blockers this view carries; the
	# "held by" pairs two cards (a phased-out permanent and its Oubliette).
	for row in value.presentation.block_taxes:
		for id in row[2] + row[3]:
			if not index.has(id): return false
	for pair_value in value.presentation.phase_holds:
		if not index.has(pair_value[0]) or not index.has(pair_value[1]): return false
	# Pack 9: the attack companions and the special actions name cards this
	# view carries (a special row may name none).
	for row in value.presentation.attack_companions:
		if not index.has(row[0]): return false
		for id in row[1]:
			if not index.has(id): return false
	for row in value.presentation.special_rows:
		if row[1] != "" and not index.has(row[1]): return false
	for row in value.presentation.companions:
		if not index.has(row[1]): return false
		for id in row[3]:
			if not index.has(id): return false
	# Protocol 33: the seat's own mana marks name permanents on the table
	# this view carries (phased out too), each once.
	var marked := {}
	for id in value.presentation.mana_marks:
		if marked.has(id) or not index.has(id): return false
		marked[id] = true
		var zone := String(index[id].zone)
		if not zone.begins_with("battlefield/") and not zone.begins_with("phased_out/"): return false
	if not value.damage_request.is_empty():
		for target in value.damage_request.targets:
			if target.id != "player" and not index.has(target.id): return false
	return true


static func journal(value: Variant) -> bool:
	if not value is Array or value.size() > SgJournal.LIMIT: return false
	var serial := 0
	for entry in value:
		if not entry is Dictionary or not SgProtocol.exact(entry, ["serial", "turn", "step", "pid", "kind", "text"]) \
			or not SgProtocol.integer(entry.serial, serial + 1) or (serial > 0 and entry.serial != serial + 1) \
			or not SgProtocol.integer(entry.turn) or not SgProtocol.integer(entry.step, 0, Mtg.Step.size() - 1) \
			or not SgProtocol.integer(entry.pid, -1, 1) or not SgProtocol.short_text(entry.kind, 16) or not text(entry.text, 512): return false
		serial = int(entry.serial)
	return true


static func damage(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	if value.is_empty():
		return true
	if not SgProtocol.exact(value, ["source", "amount", "targets"]) \
		or not text(value.source, 128) or not SgProtocol.integer(value.amount, 0, 1000000) \
		or not value.targets is Array or value.targets.size() > SgProtocol.MAX_CARDS:
		return false
	for target in value.targets:
		if not target is Dictionary or not SgProtocol.exact(target, ["id", "name", "lethal"]) \
			or not SgProtocol.short_text(target.id, 16) or not text(target.name, 128) \
			or not SgProtocol.integer(target.lethal, 0, 1000000):
			return false
	return true


static func deck(value: Variant) -> bool:
	return value is Dictionary and (value.is_empty() or (SgProtocol.exact(value, ["name", "cards", "sideboard"] + (["printings"] if value.has("printings") else [])) \
		and text(value.name, 128) and SgProtocol.names(value.cards, 250) and SgProtocol.names(value.sideboard, 250) \
		and DeckPrintings.valid_map(value.get("printings", {}), value.cards + value.sideboard)))


static func card_name(value: Variant) -> bool:
	return text(value, 128) and not value.is_empty() and not value.contains("..") \
		and not value.contains("/") and not value.contains("\\")


static func numbers(value: Variant, maximum: int) -> bool:
	if not value is Array or value.size() > maximum: return false
	for item in value:
		if not SgProtocol.integer(item, 0, 1000000): return false
	return true


static func counters(value: Variant) -> bool:
	if not value is Dictionary or value.size() > 64: return false
	for key in value:
		if not text(key, 64) or not SgProtocol.integer(value[key], 0, 1000000): return false
	return true


static func options(value: Variant) -> bool:
	if not value is Array or value.size() > 64: return false
	for option in value:
		if not option is Dictionary or not SgProtocol.exact(option, ["kind", "index", "label", "x", "modes"]) \
			or option.kind not in ["spell", "ability", "mana"] or not SgProtocol.integer(option.index, 0, 63) \
			or not text(option.label, 4096) or not option.x is bool or not SgProtocol.names(option.modes, 64): return false
	return true


static func choice(value: Variant) -> bool:
	if not value is Dictionary: return false
	if value.is_empty(): return true
	return SgProtocol.exact(value, ["prompt", "source", "options", "count", "cancel", "information", "cards"]) \
		and text(value.prompt, 4096) and text(value.source, 128) and labels(value.options, 4096) \
		and SgProtocol.integer(value.count, 0, mini(SgProtocol.MAX_CARDS, value.options.size())) \
		and value.cancel is bool and information(value.information) and choice_cards(value.cards, value.options.size())


## A choice's `cards` (protocol 29): one opaque handle or "" per line.
static func choice_cards(value: Variant, lines: int) -> bool:
	if not value is Array or value.size() != lines: return false
	for item in value:
		if not (SgProtocol.literal(item, "") or SgProtocol.short_text(item, 16)): return false
	return true


static func information(value: Variant) -> bool:
	if not value is Array or value.size() > 64: return false
	for item in value:
		if not item is Dictionary or not SgProtocol.exact(item, ["title", "cards"]) \
			or not text(item.title, 4096) or not SgProtocol.names(item.cards, SgProtocol.MAX_CARDS): return false
	return true


static func labels(value: Variant, maximum: int) -> bool:
	if not value is Array or value.size() > maximum: return false
	for item in value:
		if not text(item, 4096): return false
	return true


static func announcement(value: Variant) -> bool:
	if not value is Dictionary: return false
	if value.is_empty(): return true
	if not SgProtocol.exact(value, ["name", "kind", "x", "slots"]) or not text(value.name, 128) \
		or value.kind not in ["spell", "ability", "mana"] or not SgProtocol.integer(value.x, 0, 1000) \
		or not value.slots is Array or value.slots.size() > 64: return false
	var tokens := {}
	for slot in value.slots:
		if not slot is Dictionary or not SgProtocol.exact(slot, ["label", "kind", "min", "max", "divided", "targets", "counts"]) \
			or not SgProtocol.integer(slot.kind, 0, TargetSpec.Kind.size() - 1) \
			or not text(slot.label, 4096) or not slot.targets is Array or slot.targets.size() > SgProtocol.MAX_CARDS \
			or not slot.counts is Array or slot.counts.size() > SgProtocol.MAX_CARDS: return false
		for key in ["min", "max", "divided"]:
			if not SgProtocol.integer(slot[key], 0, 1000000): return false
		# A count an EARLIER target sets (protocol 28 — Reap): `[token,
		# min, max]`, the token one of an earlier slot's candidates.
		for row in slot.counts:
			if not row is Array or row.size() != 3 or not SgProtocol.short_text(row[0], 16) \
				or not tokens.has(row[0]) or not SgProtocol.integer(row[1], 0, 1000000) \
				or not SgProtocol.integer(row[2], 0, 1000000) or int(row[1]) > int(row[2]): return false
		for target in slot.targets:
			if not target is Dictionary or not SgProtocol.exact(target, ["id", "label"]) \
				or not SgProtocol.short_text(target.id, 16) or not text(target.label, 4096): return false
		for target in slot.targets: tokens[target.id] = true
	return true


static func target_reference(value: Variant) -> bool:
	return value is Dictionary and (value.is_empty() or (SgProtocol.exact(value, ["kind", "id", "amount"]) \
		and value.kind in ["card", "player", "ability", "damage"] and SgProtocol.short_text(value.id, 16) \
		and (value.kind != "player" or value.id in ["0", "1"]) and SgProtocol.integer(value.amount, 0, 1000000)))


static func pairs(value: Variant, amounts := false, departed_target := false) -> bool:
	if not value is Array or value.size() > SgProtocol.MAX_CARDS: return false
	for pair_value in value:
		if not pair_value is Array or pair_value.size() != 2 or not SgProtocol.short_text(pair_value[0], 16): return false
		if amounts:
			if not SgProtocol.integer(pair_value[1], 0, 1000000): return false
		elif not (departed_target and SgProtocol.literal(pair_value[1], "")) and not SgProtocol.short_text(pair_value[1], 16): return false
	return true


## Heat Wave's tax on blocking (Pack 8; protocol 27): `[tax, life,
## attackers, blockers]` per imposing tax — `tax` an opaque id for the
## source, so a blocker pays each one ONCE however many of its creatures it
## blocks (CombatState.block_life_owed); the attacking creatures it protects
## and the blockers that owe it. Rows and both lists are bounded apart, like
## [method block_matrix]: protocol 26's row per blocker × attacker × tax
## outgrew `MAX_CARDS` on a legal board (SgDuelPresentation.block_taxes).
static func block_taxes(value: Variant) -> bool:
	if not value is Array or value.size() > SgProtocol.MAX_CARDS: return false
	for row in value:
		if not row is Array or row.size() != 4 or not SgProtocol.short_text(row[0], 16) \
			or not SgProtocol.integer(row[1], 1, 1000000) or not SgProtocol.handles(row[2]) \
			or not SgProtocol.handles(row[3]): return false
	return true


static func block_matrix(value: Variant) -> bool:
	# Bound rows and columns separately: legal relationships are not cards.
	if not value is Array or value.size() > SgProtocol.MAX_CARDS: return false
	var seen := {}
	for row in value:
		if not row is Array or row.size() != 2 or not SgProtocol.short_text(row[0], 16) \
			or not SgProtocol.handles(row[1]) or seen.has(row[0]): return false
		seen[row[0]] = true
		var columns := {}
		for column in row[1]:
			if columns.has(column): return false
			columns[column] = true
	return true


## The kinds of a seat's special action (SgDuelActions.special_entries):
## the Pack 7/8 three and Pack 9's licid end and ignored curse.
const SPECIAL_KINDS := ["channel", "prevention", "settle", "licid_end", "ignore_effect"]


## THE COMPANION REQUIREMENTS of the declaring seat (rules campaign
## 2026-12-09, SgDuelPresentation.companions): `[kind, creature, words,
## [creatures]]` — "attack" or "block", a handle, the requirement's words,
## the handles that meet it.
const COMPANION_KINDS := ["attack", "block"]


static func companion_rows(value: Variant) -> bool:
	if not value is Array or value.size() > SgProtocol.MAX_CARDS: return false
	for row in value:
		if not row is Array or row.size() != 4 or not row[0] is String or row[0] not in COMPANION_KINDS \
			or not SgProtocol.short_text(row[1], 16) or not SgProtocol.short_text(row[2], 64) \
			or not SgProtocol.handles(row[3]): return false
	return true


## `special_rows` (protocol 28): `[kind, card]` per special action, the
## card an opaque handle or "".
static func special_rows(value: Variant) -> bool:
	if not value is Array or value.size() > SgProtocol.MAX_CARDS: return false
	for row in value:
		if not row is Array or row.size() != 2 or not row[0] is String or row[0] not in SPECIAL_KINDS \
			or not (SgProtocol.literal(row[1], "") or SgProtocol.short_text(row[1], 16)): return false
	return true


## One entry of a view's `events`: a known kind with exactly that kind's
## keys ([constant SgDuelPresentation.EVENT_KEYS]), each of its own type and
## inside its bounds. A burn's amount and a flip's card are another
## computer's: a whole number from 1 to [constant
## SgDuelPresentation.MAX_BURN], and display-safe text of [constant
## SgDuelPresentation.MAX_COIN_CARD] characters at most (it may be empty).
static func table_event(event: Variant) -> bool:
	if not event is Dictionary or not event.get("kind") is String \
			or not SgDuelPresentation.EVENT_KEYS.has(event.kind) \
			or not SgProtocol.exact(event, SgDuelPresentation.EVENT_KEYS[event.kind]) \
			or not SgProtocol.integer(event.serial, 1): return false
	match String(event.kind):
		"draw", "dies":
			return SgProtocol.short_text(event.card, 16) and event.sacrificed is bool
		"burn":
			return SgProtocol.integer(event.seat, 0, 1) \
				and SgProtocol.integer(event.amount, 1, SgDuelPresentation.MAX_BURN)
		"coin":
			return SgProtocol.integer(event.seat, 0, 1) and event.won is bool \
				and event.card is String and text(event.card, SgDuelPresentation.MAX_COIN_CARD)
	return false


static func presentation(value: Variant) -> bool:
	if not value is Dictionary or not SgProtocol.exact(value, ["priority", "toss", "order", "rules", "cues",
		"cards", "players", "chain", "packets", "bands", "blocks", "blocked", "attackable", "blockable", "events",
		"assignment", "targets", "prevention", "regeneration", "doomed", "draft", "respond", "floating",
		"untap_capped", "block_taxes", "phase_holds", "attack_companions", "special_rows",
		"mana_marks", "companions", "seat_effects"]): return false
	# Pack 9 (protocol 28): rows shaped like the block matrix, and the
	# special actions' kinds and cards.
	if not block_matrix(value.attack_companions) or not special_rows(value.special_rows): return false
	# Rules campaign 2026-12-09: the declaring seat's companion requirements.
	if not companion_rows(value.companions): return false
	# Campaign 2026-12-15: each seat's effect-card notes with no permanent
	# under them ([method effect_rows]), seat 0's first.
	if not value.seat_effects is Array or value.seat_effects.size() != 2 \
			or not effect_rows(value.seat_effects[0]) or not effect_rows(value.seat_effects[1]): return false
	for key in ["priority", "toss"]:
		if not SgProtocol.integer(value[key], 0, 1): return false
	for key in ["order", "prevention", "regeneration", "respond", "floating", "untap_capped"]:
		if not value[key] is bool: return false
	if not value.rules is Dictionary or not SgProtocol.exact(value.rules, SgDuelPresentation.RULES): return false
	for key in SgDuelPresentation.RULES:
		if not value.rules[key] is bool: return false
	for key in ["cues", "cards", "players", "chain", "packets", "bands", "targets", "events"]:
		if not value[key] is Array or value[key].size() > SgProtocol.MAX_CARDS: return false
	if value.players.size() != 2 or value.cues.size() > 64: return false
	if not SgProtocol.handles(value.blocked) or not SgProtocol.handles(value.attackable) \
		or not SgProtocol.handles(value.doomed) or not SgProtocol.handles(value.mana_marks) \
		or not pairs(value.blocks, false, true) or not block_matrix(value.blockable) \
		or not pairs(value.phase_holds) or not block_taxes(value.block_taxes): return false
	for cue in value.cues:
		if not cue is Dictionary or not SgProtocol.exact(cue, ["serial", "cue"]) or not SgProtocol.integer(cue.serial, 1): return false
		if cue.cue not in SgDuelPresentation.CUES and cue.cue not in DuelAudio.LAND_PAIR_SOUNDS.values() \
			and cue.cue not in DuelAudio.LAND_SOLO_SOUNDS.values(): return false
	if value.events.size() > 64: return false
	for event in value.events:
		if not table_event(event): return false
	for player in value.players:
		if not player is Dictionary or not SgProtocol.exact(player, ["poison", "lands", "extra_lands",
			"unlimited_lands", "hand_revealed", "color", "damage_effects", "potential_draws",
			"lich_cards"]) \
			or not SgProtocol.integer(player.potential_draws, 0, SgProtocol.MAX_CARDS) \
			or not SgProtocol.integer(player.lich_cards, 0, SgProtocol.MAX_CARDS) \
			or not SgProtocol.integer(player.poison) or not SgProtocol.integer(player.lands) \
			or not SgProtocol.integer(player.extra_lands) or not player.unlimited_lands is bool \
			or not player.hand_revealed is bool or not labels(player.damage_effects, 64) \
			or player.color not in ["white", "blue", "black", "red", "green"]: return false
	for card in value.cards:
		if not card is Dictionary or not SgProtocol.exact(card, ["id", "flags", "abilities", "castable"]) \
			or not SgProtocol.short_text(card.id, 16) or not card.castable is bool or not card.flags is Dictionary \
			or not SgProtocol.exact(card.flags, SgDuelPresentation.FLAGS) or not card.abilities is Array or card.abilities.size() > 64: return false
		for key in SgDuelPresentation.FLAGS:
			if key in SgDuelPresentation.COUNTED_FLAGS:
				if not SgProtocol.integer(card.flags[key], -1, SgProtocol.MAX_CARDS): return false
			elif not card.flags[key] is bool: return false
		for ability in card.abilities:
			if not ability is Dictionary or not SgProtocol.exact(ability, ["kind", "index", "cost", "budget"]) \
				or ability.kind not in ["spell", "ability", "mana"] or not SgProtocol.integer(ability.index, 0, 63) \
				or not text(ability.cost, 128) or not SgProtocol.integer(ability.budget, 0, 1000): return false
	for item in value.chain:
		if not item is Dictionary or not SgProtocol.exact(item, ["id", "kind", "face", "refs"]) \
			or not SgProtocol.short_text(item.id, 16) or not SgProtocol.integer(item.kind, 0, 2) \
			or not item.face is Dictionary or (not item.face.is_empty() and not cards([item.face])) \
			or not item.refs is Array or item.refs.size() > SgProtocol.MAX_CARDS: return false
		for ref in item.refs:
			if not target_reference(ref): return false
	for packet in value.packets:
		if not packet is Dictionary or not SgProtocol.exact(packet, ["id", "source", "target", "amount", "combat"]) \
			or not SgProtocol.short_text(packet.id, 16) or not text(packet.source, 16) \
			or not target_reference(packet.target) or packet.target.is_empty() or not SgProtocol.integer(packet.amount) or not packet.combat is bool: return false
	for band in value.bands:
		if not SgProtocol.handles(band): return false
	for target in value.targets:
		if not target is Dictionary or not SgProtocol.exact(target, ["token", "ref"]) \
			or not SgProtocol.short_text(target.token, 16) or not target_reference(target.ref): return false
	if not value.draft is Dictionary: return false
	# Protocol 34: the mana a cast paid by hand holds aside, six counts
	# (SgDuelActions.ASIDE_ORDER), only while it holds any for this seat;
	# since protocol 41 a seventh, the colorless that is artifact mana
	# (never more than the colorless). A six-count aside is refused.
	var draft_keys := ["card", "kind", "index", "x", "mode", "reachable"]
	if value.draft.has("aside"):
		draft_keys.append("aside")
		if not numbers(value.draft.aside, 7) or value.draft.aside.size() != 7 \
				or int(value.draft.aside[6]) > int(value.draft.aside[5]): return false
	if not value.draft.is_empty() and (not SgProtocol.exact(value.draft, draft_keys) \
		or not value.draft.reachable is bool \
		or not SgProtocol.short_text(value.draft.card, 16) or value.draft.kind not in ["spell", "ability", "mana"] \
		or not SgProtocol.integer(value.draft.index, 0, 63) or not SgProtocol.integer(value.draft.x, 0, 1000) \
		or not SgProtocol.integer(value.draft.mode, 0, 63)): return false
	if not value.assignment is Dictionary: return false
	return value.assignment.is_empty() or (SgProtocol.exact(value.assignment, ["source", "assigner", "amount",
		"targets", "trample", "assigned", "special", "normal_assigner", "free_order"]) \
		and value.assignment.special in ["", "bypass", "redirect"] \
		and SgProtocol.integer(value.assignment.normal_assigner, 0, 1) and value.assignment.free_order is bool \
		and SgProtocol.short_text(value.assignment.source, 16) and SgProtocol.integer(value.assignment.assigner, 0, 1) \
		and SgProtocol.integer(value.assignment.amount, 0, 1000000) and SgProtocol.handles(value.assignment.targets) \
		and value.assignment.trample is bool and pairs(value.assignment.assigned, true))
