class_name SgDuelView
extends DuelScreen
## Transport adapter for the actual duel screen, not a second interface.
## All gameplay state comes from a filtered view; no client rules simulation.

signal action_requested(action: Dictionary)
signal reconnect_requested
signal exit_requested
## OK on a friendly duel's result: leave this room for the lobby, keeping
## the connection — and, on a host, every other table (2026-10-03).
signal leave_requested
signal hall_requested
signal tournament_requested
signal mpn_requested
## Leave table on a table whose host has ended the seat for good: the lobby
## forgets the seat and comes back (gap review 2026-11-10, R4-2).
signal disconnect_requested

var projection := SgDuelProjection.new()
var _room: Dictionary = {}
var _online := false
var _busy := false
var _built := false
var _presenting := false
var _sent_revision := -1
var _awaiting_ack := false
## The client's state last presented whole ([method present]'s
## from_client), and whether the table was locked when last drawn.
var _client_room: Dictionary = {}
var _drawn_locked := false
var _sent_op := ""
var _prepared_key := ""
var _auto_pay_requested := false
var _last_cue := -1
var _last_visual_event := -1
var _network_badge: Button
var _connection_banner: PanelContainer
var _banner_text: Label
var _network_opening: SgDuelOpening
var _network_dialog: OriginalDialog
var _connection_status: Label
var _opening_snapshot: Dictionary = {}
var _opening_started := false
var _intro_seen := false
var _shown_choice: Dictionary = {}
var _result_seen := false
var _hosting := false
var _announcement_refused := false
var _tournament_panel_open := false
## Why the client stopped, or "" while it still reconnects by itself; and
## whether that was the host's last word ([member SgLocalClient.host_final]).
var _ended := ""
var _final := false
var _banner_button: Button
## Set by the lobby on the machine that hosts this table ([method
## SgLobby._hurry_host_reading]): asks the host's referee to end a bot
## seat's reading pause; true when it did. Unset anywhere else.
var hurry_reading := Callable()


## A LAN table's computer seats think at the referee's, which speaks to the
## network from the game's signals: never on a thread of their own here
## ([ThinkGate]).
func _thinks_here() -> bool:
	return false


## The Lich Register's number is the referee's count: this seat's view does
## not say which permanents are tokens ([SgDuelProjection.lich_cards]).
func _cards_in_play(pid: int) -> int:
	return projection.lich_cards[pid] if pid >= 0 and pid < projection.lich_cards.size() else 0


func _ready() -> void:
	# Never run the parent's local _new_game/setup. Wait for the filtered view.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The Pause window's one leave (the owner's pick B, 2026-12-08): a LAN
	# table is left for the main menu, the lobby closing over the title
	# ([method _request_exit] asks first).
	pause_leave = DuelPause.Action.MAIN_MENU


## Export MPN on the result window: the duel is over AND the host has its
## public record to send — the room names one only then (the bug campaign
## c12, h5-5). A host that records nothing used to be asked anyway, and
## its refusal was all the player got.
func mpn_available() -> bool:
	return game != null and game.game_over and String(_room.get("mpn", "")) != ""


func export_mpn() -> void:
	mpn_requested.emit()


## [param ended] is the client's reason when it has stopped
## ([method SgLocalClient.stopped]), "" while it still reconnects by itself;
## [param final] that it was the host's last word, which no Reconnect
## answers (gap review 2026-11-10, R4-2). [param from_client]: [param room]
## is the client's own state ([member SgLocalClient.state]), which checked
## it on arrival and never changes it in place — it is not checked again,
## and the same one again only moves the transport state ([method
## _present_transport]).
func present(room: Dictionary, online: bool, busy: bool, hosting := false, ended := "", final := false, from_client := false) -> void:
	_hosting = hosting
	_online = online
	_busy = busy
	_ended = "" if online else ended
	_final = not online and not ended.is_empty() and final
	if _presenting:
		projection.locked = true
		return
	if from_client and _built and is_same(room, _client_room) and _present_transport(): return
	if not from_client and not SgViewProtocol.room(room):
		# NEVER DROPPED WITHOUT A WORD (bug pass 2026-10-04): protocol 26's
		# Heat Wave rows outgrew the validator on a legal board and the
		# table simply froze. The last valid table stays; the log and the
		# prompt say why.
		push_warning("SGManalink: a view of room %s at revision %s failed the protocol check and was not shown." % [
			str(room.get("id", "?")), str(room.get("revision", "?"))])
		if _built: _report("The host's latest table could not be shown (it failed the protocol check); the last valid table stays.")
		return
	if room.is_empty() or room.game.is_empty(): return
	_presenting = true
	_room = room.duplicate(true)
	_client_room = room if from_client else {}
	if _awaiting_ack and int(room.revision) > _sent_revision and not busy: _awaiting_ack = false
	projection.locked = _table_locked(room)
	projection.ingest(_room)
	# The seat's own "Choose the mana for its payments" marks are the
	# referee's (protocol 33): the menu's tick and the strip read this copy.
	_choose_mana = projection.seat_mana_marks.duplicate()
	hidden_hands.assign([] if projection.players[1].hand_revealed else [1])
	if not _built:
		game = projection
		config = DuelConfig.new()
		# THE TABLE RULES: the opening card names the table's starting life.
		config.lives = [SgTableRules.life(room.get("rules", {})), SgTableRules.life(room.get("rules", {}))]
		for remote in 2:
			var pid := projection.local_seat(remote)
			config.player_names[pid] = room.names[remote]
			config.deck_names[pid] = room.deck_names[remote]
			config.panel_colors[pid] = room.game.presentation.players[remote].color
			var bot: Dictionary = room.get("bots", [{}, {}])[remote]
			if not bot.is_empty():
				# Presentation metadata only. No computer player runs on a client.
				config.pilots[pid] = SgBotPlayer.create(pid, bot).profile
				config.unfair[pid] = bot.unfair
		config.decks[0] = room.deck.cards.duplicate() if not room.deck.is_empty() else []
		_humans[0] = HumanAgent.new()
		projection.action_requested.connect(_dispatch)
		projection.log_appended.connect(_on_log_line)
		_build_ui()
		_build_network_controls()
		_built = true
		# The upright table, as the local duel has it (campaign 2026-12-18):
		# each device lays its own table out for its own shape, and nothing
		# of it goes over the wire.
		_arm_upright.call_deferred()
		# Rejoining a finished duel has no previous painted total to animate.
		for pid in 2: _last_life[pid] = game.players[pid].life
		_play_music()
	if _shown_choice != room.game.choice:
		_close_choice_overlay()
		_choice_picks.clear()
		_shown_choice = room.game.choice.duplicate(true)
	_present_visual_events()
	if not projection.locked: _sync_announcement()
	if game.game_over and not _result_seen:
		_result_seen = true
		# The shared death countdown starts from the last PAINTED life.
		# A refresh here would overwrite it with the final remote total.
		_on_game_over(game.winner)
		if is_instance_valid(_intro_overlay): _intro_overlay.go_pressed.emit()
	_refresh()
	_present_cues()
	if game.mulligan_open and not game.game_over and not _opening_started:
		_opening_started = true
		# With the shuffle shown, the toss plays the sound with its row.
		if not shuffle_fan_wanted():
			_play_sfx("sfx_shuffle")
		_run_coin_toss(projection.local_seat(int(room.game.presentation.toss)))
	_update_opening()
	# This seat's Choose mana by hand switch, told to the referee once
	# seated and again whenever it changes (protocol 41): a payment a card
	# asks for as it resolves then holds the pool as at a local table.
	# Deferred, so no command is sent from inside a presentation.
	if _online and _built: _send_payments_by_hand.call_deferred()
	_presenting = false


## Does [param room] lock the table for this seat: the connection down or
## busy, its own op unanswered, a seat away, a tournament hold.
func _table_locked(room: Dictionary) -> bool:
	return not _online or _busy or _awaiting_ack or not (room.connected[0] and room.connected[1]) \
		or String(room.get("tournament", {}).get("hold", "")) != ""


## THE SAME TABLE AGAIN, ONLY THE CONNECTION MOVED (smoothness campaign
## 2026-12-16, slan-1): the lobby presents its client's state on every
## change of the client — its own command going out ("Sending…") among
## them — and each was a whole redraw of a table that had not changed:
## 9–22 ms a click. When the client's state is the one shown and the table
## stays locked as it was last drawn, only the lock, the Done button, the
## badge, the status line, the banner and the opening's answers follow; a
## table that unlocks, or was drawn unlocked, is presented whole as before.
## False when it was not this case.
func _present_transport() -> bool:
	if _awaiting_ack and int(_room.revision) > _sent_revision and not _busy: _awaiting_ack = false
	if not _table_locked(_room) or not _drawn_locked: return false
	projection.locked = true
	_refresh_transport()
	_update_opening()
	return true


func _dispatch(action: Dictionary) -> void:
	if action.op != "submit": _announcement_refused = false
	_sent_revision = int(_room.revision)
	_awaiting_ack = true
	_sent_op = action.op
	action_requested.emit(action)


func _send(action: Dictionary) -> void:
	# A CONCESSION GOES PAST A SUSPENDED TABLE (whole-project review
	# 2026-11-21). The table locks while the other seat is away, and the
	# lock refused "Concede game" too ("Waiting for the host.") — though the
	# referee takes a concession then ([SgLocalServer]), and a tournament
	# seat never expires: the series stood until the organiser ruled.
	if SgProtocol.literal(action.get("op"), "concede") and projection.locked and _concede_past_lock():
		_dispatch(action)
		return
	var error := projection.send(action)
	if not error.is_empty(): _report(error)


## The table is locked only because a seat is away: the connection is up,
## nothing of this seat's is in flight, the duel is on and no tournament
## hold stands (the referee refuses everything under one).
func _concede_past_lock() -> bool:
	return _built and _online and not _busy and not _awaiting_ack and not game.game_over \
		and not _room.is_empty() and not (_room.connected[0] and _room.connected[1]) \
		and String(_room.get("tournament", {}).get("hold", "")) == ""


## A seat away suspends a duel that is on, never one that is over
## (robustness campaign 2026-12-16, rlan-1): the other player clicking OK on
## their result first (the `leave` op empties their seat), quitting or
## never coming back left the winner reading "Waiting for … to reconnect.
## The duel is suspended." with a Reconnect button over the result, the
## badge saying Suspended. The lock ([method _suspended]) is not this.
func _seat_away_suspends() -> bool:
	return not _room.is_empty() and not (_room.connected[0] and _room.connected[1]) \
		and not (game != null and game.game_over)


## A seat away or a tournament hold: the table stays locked whatever the
## referee answered ([method show_notice]).
func _suspended() -> bool:
	return not _room.is_empty() and (not (_room.connected[0] and _room.connected[1]) \
		or String(_room.get("tournament", {}).get("hold", "")) != "")


func _is_human(pid: int) -> bool:
	return pid == 0


func _network_opponent() -> bool:
	return true


## `Choose the mana for its payments` AT A NETWORK TABLE (protocol 33,
## 2026-11-30): the referee pays here, so the tick is the seat's
## `mana_mark` op, and the mark the referee then keeps comes back in the
## view ([method present]) — the referee's word is the tick, the strip's
## mark and the payment alike, so a refused or lost op leaves nothing
## half-set, and a reconnected seat finds its marks again. The words are
## the local screen's.
func _toggle_choose_mana(inst: CardInstance) -> void:
	if not asks_for_mana(inst): return
	var handle := projection.handle(inst.id)
	if handle.is_empty(): return
	var on := not _choose_mana.has(inst.id)
	# Said first: a refusal, whenever it comes, is said over it.
	_note("%s: %s" % [CHOOSE_MANA_ENTRY, inst.data.card_name] if on
		else "%s: pays its costs automatically" % inst.data.card_name)
	var error := projection.send({"op": "mana_mark", "card": handle, "on": on})
	if not error.is_empty(): _report(error)


## The Choose mana by hand value the referee holds for this seat: off until
## told otherwise, so a seat with the switch off sends nothing at all.
var _payments_by_hand_sent := false


## Tells the referee this seat's Choose mana by hand switch when it is not
## the value last told (protocol 41, the `payments_by_hand` op).
func _send_payments_by_hand() -> void:
	if not _online or not _built or projection == null:
		return
	var on := Settings.choose_mana_by_hand()
	if _payments_by_hand_sent == on:
		return
	if projection.send({"op": "payments_by_hand", "on": on}).is_empty():
		_payments_by_hand_sent = on


# ------------------- CHOOSING THE MANA BY HAND AT A NETWORK TABLE (issue #24) --
#
# The local screen's `Choose mana by hand` and Shift+click (DuelScreen,
# "CHOOSING THE MANA BY HAND") for this seat, through the referee
# (protocol 34; SgDuelActions, "THE MANA CHOSEN BY HAND"). The click is
# read as at a local table ([method _wants_mana_by_hand]); the cast's
# `submit` says `hand`, and the referee sets the seat's pool aside and
# refuses the cast unpaid, which parks it in PAYING here as any unpaid
# cast is parked ([method show_notice]). The view then names what waits
# aside (`presentation.draft.aside`): the projection keeps it under the
# pool's aside key, so the mana panel shows it, the Situation Bar's bill
# counts only what was given ([method DuelScreen._paying_prompt]) and the
# shared panel's clicks and menu reach [method _give_floating], which asks
# for it back with `spend`. A tapped land pays as ever (`mana`); each move
# of the pool retries the cast ([method _retry_payment]). The double-click
# and Escape go to the referee too: `autopay` and `cancel` give everything
# back there. Restricted mana is not in the view, so the pool menu's
# `Spend 1 mana: artifact` stays greyed here; a colour click gives the
# referee's restricted mana first when the cast may spend it.

## A colour a double-click on the mana panel asked for while the table
## waited for the host: given whole once it answers ([method _retry_payment]).
var _spend_all := 0


## The mana the pool gives with nothing to ask ([method
## ManaPool.choice_left]'s own part), still to be asked back from the referee,
## which sets the whole pool aside: `[color, count]` each.
var _own_part: Array = []


## THE POOL ASKS BY ITSELF HERE TOO (issue #64): the submit says `hand`, and
## once the referee has parked the cast its own part is asked back with
## `spend`, a color at a time ([method _retry_payment]).
func _ask_the_pool() -> void:
	var choice := _pool_choice()
	if choice.is_empty():
		return
	_by_hand = true
	_pool_asked = true
	_own_part.clear()
	for color: int in choice["own"]:
		if int(choice["own"][color]) > 0:
			_own_part.append([color, int(choice["own"][color])])


## The local reading, without its network refusal: the Options switch, or
## Shift held on the click ([param shift]: one a menu recorded).
func _wants_mana_by_hand(shift := false) -> bool:
	return shift or _by_hand_click or Input.is_key_pressed(KEY_SHIFT) \
		or Settings.choose_mana_by_hand()


func _paying_by_hand() -> bool:
	return _by_hand and _pending_card != null


## This seat's panel gives mana while its cast paid by hand waits for it.
## The referee holds the mana aside, not this screen, so no local aside is
## asked for.
func _picks_from_pool(pid: int) -> bool:
	return pid == 0 and mode == Mode.PAYING and _paying_by_hand() and pid == _pending_pid \
		and game.awaiting_choice == null and not _modal_open()


## One mana of [param color] — with [param every], all that waits aside —
## asked back from the referee for the waiting cast.
func _give_floating(color: int, every := false) -> void:
	if not _picks_from_pool(_pending_pid):
		return
	var held := game.players[0].mana_pool.aside_of(color)
	if held <= 0:
		return
	if projection.locked and every:
		_spend_all = color
		return
	_send({"op": "spend", "color": color, "count": held if every else 1})


func _clear_pending(cast := false) -> void:
	_spend_all = 0
	_own_part.clear()
	super._clear_pending(cast)


func _waiting_for_action() -> bool:
	return projection.locked


func _maybe_schedule_ai() -> void:
	pass


## THE BOT'S READING PAUSE CAN BE HURRIED AT A LAN TABLE (campaign
## 2026-12-02, lan L3). This view schedules no computer ([method
## _maybe_schedule_ai]), so the local screen's Space, Return and pad
## buttons found no timer to cut: the host's referee holds the bot's next
## step ([constant SgLocalServer.BOT_READING_MS]). On the host's own
## machine the lobby asks it directly — no op crosses the wire, so a
## published 0.70.18 at the table sees nothing new. A seat on another
## computer still waits the pause out: that needs a new op (protocol 34).
## The local screen's own conditions: the table bare, a computer seat's
## object on the chain and that seat the one to act.
func _hurry_opponent_action() -> bool:
	if not hurry_reading.is_valid() or not _built or game == null or game.game_over \
			or mode != Mode.NORMAL or _pending_card != null or _modal_open() \
			or _pace_chain_ids.is_empty() or not _computer_seat(game.priority_player):
		return false
	return bool(hurry_reading.call())


## A BOT SEAT IS A COMPUTER OPPONENT HERE TOO (0.60.13 bug campaign, h4-1):
## the host runs it, so this view has no `_ais`, and the 0.60.9 notice — the
## bar naming the computer's new spell and its target, the docked Showcase
## showing it — never came: "Still thinking..." while a bot's Swords to
## Plowshares resolved. The room names its bot seats ([member
## DuelConfig.pilots], presentation only); the host keeps the reading pause
## itself ([SgLocalServer]).
func _computer_seat(pid: int) -> bool:
	return config != null and config.is_ai(pid)


## THE TABLE IS KEPT HERE TOO (campaign 2026-11-26). The projection hands a
## card the same object for as long as the referee's handle stands
## ([method SgDuelProjection._face] over [method SgCardPresentation.make]),
## so the slots' names hold from one received table to the next; until now
## every table received built all of it again (51 ms at 32 permanents, 73 ms
## at 52, measured).
func _keeps_table_widgets() -> bool:
	return keep_table_widgets


## ...and a handle whose card became another one — a masked creature turned
## up, a hidden card shown — is a slot built anew: what it is called is
## part of the slot's name here, where the definition can change under the
## same object.
func _slot_key(cards: Array) -> Array:
	var key := super._slot_key(cards)
	for card: CardInstance in cards:
		key.append(card.data.card_name)
		key.append(card.face_down)
	return key


## Every table received rebuilds the chain's objects; the referee's handle
## ([member StackItem.id] here) is what stays the same object to object.
func _chain_key(item: StackItem) -> int:
	return item.id


## The engine's sentence ("Wizard casts Swords to Plowshares") is not sent:
## the referee's row is the object's kind, " — " and its chosen mode, then
## its targets on a line of their own ([SgDuelProjection]). The same words
## from what was sent; the shared bar adds the targets.
func _opponent_action_line(item: StackItem) -> String:
	var head := item.description.get_slice("\n", 0)
	var chosen := head.get_slice(" — ", 1) if head.contains(" — ") else ""
	var who: String = game.players[item.controller].player_name
	var what := item.card.data.card_name
	var line := "%s casts %s" % [who, what]
	match item.kind:
		Mtg.StackKind.ABILITY:
			line = "%s activates %s" % [who, what]
		Mtg.StackKind.TRIGGER:
			# The bar leaves a trigger's targets to its sentence, as the
			# engine's carries them.
			line = DuelLogText.with_details("%s — triggered ability" % what,
				DuelLogText.details(game, item))
	return line if chosen.is_empty() else "%s — %s" % [line, chosen]


func _refresh() -> void:
	if not _built: return
	# A received view can cross several engine transitions at once. Drop the
	# previous declaration before the shared refresh enters the next one.
	var gates := {Mode.ATTACKERS: "attack", Mode.BLOCKERS: "block", Mode.DISCARD: "discard", Mode.DAMAGE: "damage"}
	if gates.has(mode) and projection.view.mode != gates[mode]:
		mode = Mode.NORMAL
		_clear_attack_lineup()
		_block_map.clear()
		_selected_blocker = -1
		_discard_picks.clear()
		_damage_picks.clear()
	_prune_attack_lineup()
	_drawn_locked = projection.locked
	super._refresh()
	# A bot's new spell to the docked Showcase, as at a local table (h4-1).
	if game.game_over: _pace_chain_ids.clear()
	else: _note_opponent_chain()
	_refresh_transport()


## The table's transport state beside its controls: the Done button, the
## connection badge, the status line and the banner.
func _refresh_transport() -> void:
	_pass_button.disabled = projection.locked or game.game_over
	# Transport state belongs beside the table controls, never on top of a
	# combat/target/payment instruction. Even a brief ACK wait used to flash
	# over the phase message on every action.
	_network_badge.text = "Tournament" if _room.has("tournament") else "Online"
	if not _online: _network_badge.text = "Offline" if _final else "Reconnect"
	elif _seat_away_suspends(): _network_badge.text = "Suspended"
	elif _busy or _awaiting_ack: _network_badge.text = "Sending…"
	_network_badge.tooltip_text = _connection_message() + ("\nClick for the Tournament Hall and duel controls.\n" if _room.has("tournament") else "\nClick for connection controls.\n") \
		+ "Friendly, unrated player-hosted duel. Hidden opponent cards are not sent to this client; the host runs the referee."
	if is_instance_valid(_connection_status): _connection_status.text = _connection_message()
	_update_banner()


## A lost or suspended connection deserves more than a badge: one calm line
## over the table, out of the way of the phase prompt and the hand.
func _update_banner() -> void:
	if not is_instance_valid(_connection_banner): return
	var suspended: bool = _online and _seat_away_suspends()
	_connection_banner.visible = not _online or suspended or String(_room.get("tournament", {}).get("hold", "")) != ""
	if not _connection_banner.visible: return
	_banner_text.text = _connection_message() + (_offline_advice() if not _online
		else ("\nThe referee keeps the table exactly as it stands." if String(_room.get("tournament", {}).get("hold", "")) != ""
		else "\nThe referee keeps the table; play resumes when both seats are back."))
	# A HOST'S LAST WORD IS NOT RETRIED (gap review 2026-11-10, R4-2): the
	# banner kept "Reconnecting… The game reconnects by itself" over a host
	# that had closed, its reason shown nowhere; Reconnect asked it again.
	_banner_button.text = "Leave table" if _final else "Reconnect"
	# Never wider than the canvas: an upright table's is 480-576 wide.
	_banner_text.custom_minimum_size.x = minf(520.0, maxf(size.x - 180.0, 200.0))
	_connection_banner.reset_size()
	var area := _board_area()
	var origin := get_global_rect().position
	_connection_banner.position = Vector2(area.position.x + (area.size.x - _connection_banner.size.x) * 0.5, area.position.y + 12) - origin


## The banner's second line while offline: what happens next.
func _offline_advice() -> String:
	if _ended.is_empty(): return "\nThe game reconnects by itself; Reconnect tries at once."
	return "\nLeave the table to return to SGManalink." if _final else "\nReconnect tries again."


func _on_banner_button() -> void:
	if _final: disconnect_requested.emit()
	else: reconnect_requested.emit()


func _connection_message() -> String:
	# A client that has stopped says why: its reason is the host's or its own.
	if not _online and not _ended.is_empty(): return _ended + " Your last confirmed table is shown."
	if not _online: return "Reconnecting to the host. Your last confirmed table is shown."
	var hold := String(_room.get("tournament", {}).get("hold", ""))
	if hold == "storage": return "Tournament paused: the organiser must retry saving progress."
	if hold == "organiser": return "Tournament paused by the organiser. Play resumes when they continue the event."
	if not _room.connected[int(_room.seat)] and _seat_away_suspends():
		return "Restoring your seat. The duel is suspended."
	if not _room.connected[1 - int(_room.seat)] and _seat_away_suspends():
		return "Waiting for %s to reconnect. The duel is suspended." % config.player_names[1]
	if _busy or _awaiting_ack: return "Waiting for the host to confirm your action."
	return "Connected to the host."


func _drive_advance() -> void:
	if projection.locked or game.mulligan_open: return
	super._drive_advance()


func _auto_pass_applies() -> bool:
	return not projection.locked and not game.mulligan_open and super._auto_pass_applies()


func _could_respond(pid: int) -> bool:
	return pid == 0 and projection.presentation.respond


func _has_affordable_fast_effect(pid: int) -> bool:
	return pid == 0 and projection.presentation.floating


func _attack_refusal(inst: CardInstance) -> String:
	return projection.attack_refusal(inst)


func _block_refusal(blocker: CardInstance, attacker: CardInstance, _defender: int) -> String:
	return projection.block_refusal(blocker, attacker)


func _on_done() -> void:
	if not projection.locked: super._on_done()


func _on_card_clicked(inst: CardInstance) -> void:
	if not projection.locked: _announcement_refused = false
	if projection.locked: return
	# A PHASED-OUT permanent is read, never used (Pack 8): the shared screen
	# says so and when it comes back, and sends nothing.
	if mode == Mode.NORMAL and inst.zone == Mtg.Zone.BATTLEFIELD and not inst.phased_out \
			and not _modal_open() and not _toss_active:
		# Shift held on the click reaches the ability menu it opens (issue
		# #24), as at a local table.
		_by_hand_click = Input.is_key_pressed(KEY_SHIFT)
		_click_permanent(inst)
		_by_hand_click = false
		return
	super._on_card_clicked(inst)


func _on_life_clicked(pid: int) -> void:
	if not projection.locked: _announcement_refused = false
	if not projection.locked: super._on_life_clicked(pid)


func _click_hand_card(inst: CardInstance) -> void:
	if projection.locked or game.priority_player != 0: return
	if not _castable_source(inst): return
	# A CARD WITH AN ABILITY THAT WORKS FROM THE HAND (Pack 10 — cycling,
	# CR 702.29a) asks which, as at a local table: Cast (Play, for a
	# cycling land) or "Cycling {2}" ([method _start_hand_ability]).
	if inst.zone == Mtg.Zone.HAND and not _hand_ability_indices(inst).is_empty():
		_open_hand_action_menu(inst)
		return
	if inst.is_land():
		_report(game.play_land(0, inst))
		return
	# A hand card with a SPECIAL ACTION too (Pack 8 — Circling Vultures)
	# asks Cast or Discard, as at a local table; the discard is a message
	# (SgDuelProjection.discard_as_special_action).
	if inst.zone == Mtg.Zone.HAND and inst.data.discard_special_action:
		_open_hand_action_menu(inst)
		return
	_start_cast(inst)


## Where this seat may cast from (Pack 8): its hand, an exiled card it may
## play (a Three Wishes card it alone may look at) and the graveyard card
## the referee offers a cast for (Bösium Strip) — and (Pack 10) a card a
## zone permission covers: a graveyard land under Yawgmoth's Will, the
## library top Temporal Aperture revealed (SgDuelProjection.can_play_from_zone).
func _castable_source(inst: CardInstance) -> bool:
	return (inst.zone == Mtg.Zone.HAND and inst.owner_id == 0) or game.can_play_from_exile(0, inst) \
		or game.can_cast_from_graveyard(0, inst) or game.can_play_from_zone(0, inst)


## Pack 10 E2: the networked seat starts its hand abilities too — through
## the referee ([method _start_hand_ability]).
func _offers_hand_abilities() -> bool:
	return true


## Pack 10 E2: a hand ability the referee does not offer now.
const HAND_ABILITY_UNAVAILABLE := "That ability can't be activated now."


## Why the hand menus grey hand ability [param index] of [param inst]: what
## the local screen says (something already pending, priority), the host
## still answering, and then the REFEREE's verdict — the face lists the
## ability as an option only while the engine would take it now
## (SgDuelActions.options: the owner alone, the timing, the mana in reach).
func _hand_ability_refusal(inst: CardInstance, index: int) -> String:
	if _pending_card != null:
		return VULTURES_CASTING % inst.data.card_name if _pending_card == inst else HAND_ABILITY_BUSY
	if game.priority_player != 0 or inst.owner_id != 0:
		return "you don't have priority"
	if projection.locked:
		return "Waiting for the host."
	return "" if not _hand_ability_option(inst, index).is_empty() else HAND_ABILITY_UNAVAILABLE


## The referee's option for [param inst]'s hand ability [param index], or {}.
func _hand_ability_option(inst: CardInstance, index: int) -> Dictionary:
	for option in projection.faces.get(projection.handle(inst.id), {}).get("actions", []):
		if option.kind == "ability" and int(option.index) == index:
			return option
	return {}


## Pack 10 E2 — A HAND ABILITY IS ANNOUNCED TO THE REFEREE like a
## permanent's ([method _on_ability_chosen]): `prepare` with its index,
## then its targets, the payment and `submit`. The engine discards the card
## as part of the cost when it activates it (CR 702.29a); the projection
## never moves it.
func _start_hand_ability(inst: CardInstance, index: int) -> void:
	if projection.locked or game.priority_player != 0 or inst == null \
			or inst.zone != Mtg.Zone.HAND or inst.owner_id != 0:
		return
	if mode != Mode.NORMAL or _modal_open() or _pending_card != null:
		_report(VULTURES_CASTING % inst.data.card_name if _pending_card == inst else HAND_ABILITY_BUSY)
		return
	var option := _hand_ability_option(inst, index)
	if option.is_empty():
		_report(HAND_ABILITY_UNAVAILABLE)
		return
	_announcement_refused = false
	_pending_card = inst
	_pending_pid = 0
	_pending_ability_index = index
	_pending_targets = []
	_pending_x = 0
	_pending_mode = 0
	_prepared_key = ""
	_by_hand = _wants_mana_by_hand()   # issue #24
	if option.x: _open_x_dialog()
	else: _prepare()


## The cast chain of a card the seat has chosen to CAST — the click's, the
## hand menu's Cast line's and the double-click's. Its announcement is the
## referee's ([method _prepare]); nothing is cast on the projection.
func _start_cast(inst: CardInstance) -> void:
	if projection.locked or game.priority_player != 0 or not _castable_source(inst) or inst.is_land(): return
	_pending_card = inst
	_pending_pid = 0
	_pending_ability_index = -1
	_pending_targets = []
	_pending_x = 0
	_pending_mode = 0
	_prepared_key = ""
	_by_hand = _wants_mana_by_hand()   # issue #24
	# THE REFEREE'S ROWS (Pack 9): more than one — a modal spell, a buyback
	# row, a row Dream Halls or Aluren grants — is a question
	# (SgDuelProjection.payment_rows reads them off the face).
	if game.payment_rows(0, inst).size() > 1: _open_mode_menu(inst)
	else: _continue_cast_chain()


func _continue_cast_chain() -> void:
	# Searches wait for a rule-authorized question from the referee. The X
	# is asked as at a local table ([method DuelScreen._pending_wants_x]):
	# not for an ALTERNATIVE row without {X} (Pack 9 — Dream Halls'
	# discard, Aluren's free cast, CR 107.3b), whose cost the referee's
	# row names (SgDuelProjection.payment_rows).
	if _pending_wants_x(): _open_x_dialog()
	else: _prepare()


func _prepare() -> void:
	if _pending_card == null: return
	_send({"op": "prepare", "card": projection.handle(_pending_card.id),
		"kind": "spell" if _pending_ability_index < 0 else "ability",
		"index": maxi(0, _pending_ability_index), "x": _pending_x, "mode": _pending_mode})


func _sync_announcement() -> void:
	var announcement: Dictionary = projection.view.announcement
	var draft: Dictionary = projection.presentation.draft
	if announcement.is_empty():
		if not _prepared_key.is_empty():
			_clear_pending(true)
			_prepared_key = ""
		return
	# A mana source can suspend payment for a colour/cost question. Do not
	# submit the draft until that question (and any subsequent one) is done.
	if game.awaiting_choice != null or _announcement_refused: return
	if mode == Mode.PAYING and not draft.reachable:
		_clear_pending()
		_send({"op": "cancel"})
		_report("Not enough available mana for this action.")
		return
	var key := "%s/%s/%d/%d/%d" % [draft.card, draft.kind, draft.index, draft.x, draft.mode]
	var starting := key != _prepared_key
	if starting:
		var target_count := _pending_target_count
		var by_hand := _by_hand   # the click's choice outlives the reset (issue #24)
		var by_itself := _pays_by_itself
		_clear_pending()
		_pays_by_itself = by_itself
		_pending_target_count = target_count
		_by_hand = by_hand
		_pending_card = game.find_instance(projection.local_id(draft.card))
		if _pending_card == null: return
		_pending_pid = 0
		_pending_ability_index = -1 if draft.kind == "spell" else int(draft.index)
		_pending_x = int(draft.x)
		_pending_mode = int(draft.mode)
		_prepared_key = key
	var refs := {}
	for entry in projection.presentation.targets: refs[entry.token] = entry.ref
	_pending_slots.clear()
	_pending_specs.clear()
	for slot in announcement.slots:
		var spec := SgTargetSpec.new(int(slot.kind), slot.label)
		for candidate in slot.targets:
			var ref: Dictionary = refs.get(candidate.id, {})
			if ref.is_empty(): continue
			spec.candidates.append(projection.target(ref))
			spec.tokens.append(candidate.id)
		var minimum := int(slot.min)
		var maximum := int(slot.max)
		if _pending_target_count > 0 and maximum > 1:
			minimum = _pending_target_count
			maximum = _pending_target_count
		# A count an earlier target sets (Pack 9 — Reap): the referee's
		# range per candidate of that target ([method _counted_range]).
		var counts := {}
		for row in slot.get("counts", []):
			counts[String(row[0])] = Vector2i(int(row[1]), int(row[2]))
		_pending_slots.append({"spec": spec, "min": minimum, "max": maximum, "divided": int(slot.divided),
			"counts": counts})
		_pending_specs.append(spec)
	if starting:
		_pending_groups.clear()
		for slot in _pending_slots: _pending_groups.append([])
		_pending_slot = 0
		if _auto_pay_requested:
			_auto_pay_requested = false
			_auto_tap_for_pending()
		else: _advance_pending()
	elif mode == Mode.NORMAL and _pending_card != null: _advance_pending()


func _submit_pending() -> void:
	if projection.locked or _pending_card == null or game.awaiting_choice != null or _announcement_refused: return
	var targets: Array = []
	for i in _pending_groups.size():
		for ref in _pending_groups[i]:
			var token := (_pending_slots[i].spec as SgTargetSpec).token_for(ref)
			if token.is_empty():
				_report("That target is no longer available. Choose again.")
				_pending_groups[i] = []
				_pending_slot = i
				_advance_pending()
				return
			targets.append([token, ref.amount])
	var action := {"op": "submit", "targets": targets}
	# A cast paid by hand says so (protocol 34): the referee sets the pool
	# aside for it. Without it the submit is exactly as before.
	_ask_the_pool()
	if _paying_by_hand(): action["hand"] = true
	_send(action)


## A NOTE FROM THIS COMPUTER'S OWN HOST, not an answer from the table
## (2026-12-04: the host's public record of this duel stopped): flashed on
## the Situation Bar as a local duel's recording failure is ([method
## DuelScreen._report]), without [method show_notice]'s unlocking of a
## refused action.
func flash_host_note(message: String) -> void:
	_report(message)


func show_notice(message: String) -> void:
	var answered := _awaiting_ack   # this seat's own op was in flight
	_awaiting_ack = false
	# NOT SENT IS NOT REFUSED (gap review 2026-11-10, R4-3). The lobby
	# refuses on the spot while the connection is down or busy
	# ([constant SgLocalClient.NOT_CONNECTED]): nothing reached the referee,
	# so the table stays locked until the next view ([method present]) says
	# it may act. Unlocked here, an automatic pass was sent again in the
	# same frame, refused again, without end — the game crashed.
	# Nor under a suspension: a refused concession must not open the table
	# the other seat's absence keeps shut.
	projection.locked = message == SgLocalClient.NOT_CONNECTED or _suspended()
	if _sent_op == "submit" and MtgGame.is_unpaid_refusal(message) and _pending_card != null:
		mode = Mode.PAYING
		_paying_pool = _payment_pool_state()
		_set_target_cursor(false)
		# The local screen's line, CASTING: <card>, Tap <mana still owed>,
		# and what a target adds (Pack 8, Kaervek's Torch) said the same
		# way; the referee's own payment and auto-tap include it.
		_set_prompt(_paying_prompt(_flatten_pending_targets()))
		return
	if _sent_op in ["prepare", "autoprepare"]: _clear_pending()
	if _sent_op == "submit":
		_announcement_refused = true
		_pending_slot = 0
		_pending_groups.clear()
		for slot in _pending_slots: _pending_groups.append([])
		mode = Mode.TARGETING if not _pending_slots.is_empty() else Mode.NORMAL
		_set_target_cursor(mode == Mode.TARGETING)
	if _sent_op == "choice" and game.awaiting_choice != null and game.awaiting_choice.pid == 0:
		# A refused answer was never spent and the SAME question is still
		# open — present() only drops the picks when the question's own DTO
		# changes, and a refusal changes nothing. Keeping them made the next
		# click toggle the standing pick off instead of answering.
		_choice_picks = PackedInt32Array()
		_close_choice_overlay()
		_build_choice_overlay(game.awaiting_choice)
	# A REFUSED ATTACK DECLARED NOTHING (campaign 2026-12-15b, flan L1):
	# the pencilled lineup stayed ([method _declaration_awaits_answer]) and
	# is the seat's to mend under every rules preset
	# ([method DuelScreen._attack_refused_words]). Not sent is not refused.
	if answered and _sent_op == "attack_bands" and mode == Mode.ATTACKERS \
			and message != SgLocalClient.NOT_CONNECTED:
		message = _attack_refused_words(message)
	_report(message)


func _retry_payment() -> void:
	if projection.locked: return
	while not _own_part.is_empty() and _picks_from_pool(0):
		var own: Array = _own_part.pop_front()
		var waits := mini(int(own[1]), game.players[0].mana_pool.aside_of(int(own[0])))
		if waits > 0:
			_send({"op": "spend", "color": int(own[0]), "count": waits})
			return
	# A double-click on a pool colour that came while the table waited for
	# the host (issue #24): all of that colour, once it answers.
	if _spend_all != 0:
		var color := _spend_all
		_spend_all = 0
		var held := game.players[0].mana_pool.aside_of(color)
		if _picks_from_pool(0) and held > 0:
			_send({"op": "spend", "color": color, "count": held})
			return
	super._retry_payment()


func _auto_cast(inst: CardInstance) -> void:
	if _pending_card != inst:
		if projection.locked: return
		# The gesture is a CAST: a card with a second hand action (Circling
		# Vultures) goes straight to the cast chain, as at a local table.
		if inst.is_land(): _click_hand_card(inst)
		else: _start_cast(inst)
	if _pending_card != inst: return
	# THE GESTURE PAYS AUTOMATICALLY under `Choose mana by hand` too (issue
	# #24): the referee gives back what it set aside ([method
	# SgDuelActions.autopay]) and the pool pays first, as ever.
	_by_hand = false
	_pool_asked = false
	_pays_by_itself = true
	_own_part.clear()
	_spend_all = 0
	if _x_dialog != null:
		if _pending_ability_index < 0 and _pending_card.data.additional_life_is_x: return
		# ...nor a count of the seat's cards or permanents (Pack 8): an
		# object-counted X is always asked (the referee refuses it too).
		if not _object_x_groups().is_empty(): return
		var count := int(_x_dialog.get_meta("targets").value) if _x_dialog.has_meta("targets") else 1
		_pending_target_count = count if _pending_card.data.extra_cost_per_target > 0 else -1
		_x_dialog.dismiss()
		_x_dialog = null
		_send({"op": "autoprepare", "card": projection.handle(inst.id),
			"kind": "spell" if _pending_ability_index < 0 else "ability", "index": maxi(0, _pending_ability_index),
			"mode": _pending_mode, "excluded": _excluded_sources(), "count": count})
		return
	if projection.locked:
		_auto_pay_requested = true
		return
	_auto_tap_for_pending()


func _auto_tap_for_pending() -> void:
	_by_hand = false   # paid automatically: no `hand` on the submit after it (issue #24)
	_pool_asked = false
	_pays_by_itself = true
	if projection.locked or _prepared_key.is_empty():
		_auto_pay_requested = true
		return
	_send({"op": "autopay", "excluded": _excluded_sources(), "count": maxi(maxi(1, _pending_target_count), _flatten_pending_targets().size())})


func _excluded_sources() -> Array:
	var excluded: Array = []
	for id in _no_auto_tap:
		var handle := projection.handle(id)
		if not handle.is_empty(): excluded.append(handle)
	return excluded


## The referee's row for the pending cast or activation. A spell's FIRST
## spell row is its printed cost; one more follows for each mode or
## payment row it may be cast in now (SgDuelPresentation.build,
## 2026-10-04), so a chosen mode reads its own row's cost and X budget
## when there is one, else the first.
func _option_detail() -> Dictionary:
	if _pending_card == null: return {}
	var detail: Dictionary = projection.details.get(projection.handle(_pending_card.id), {})
	var first := {}
	var spells := 0
	for option in detail.get("abilities", []):
		if option.kind == "ability" and _pending_ability_index >= 0 and option.index == _pending_ability_index: return option
		if option.kind != "spell" or _pending_ability_index >= 0: continue
		spells += 1
		if spells == 1: first = option
		elif int(option.index) == _pending_mode: return option
	return first


func _open_x_dialog() -> void:
	var option := _option_detail()
	var cost := ManaCost.parse(option.get("cost", ""))
	var per_x := maxi(1, cost.x_count)
	var per_target := _pending_card.data.extra_cost_per_target if _pending_ability_index < 0 else 0
	var life_x := _pending_ability_index < 0 and _pending_card.data.additional_life_is_x
	var prompt := "Life to pay (X):" if life_x else FireballDialog.ASK_MANA
	if _pending_ability_index < 0 and not _pending_card.data.repeated_additional_cost.is_empty():
		prompt = "Number of additional %s payments:" % _pending_card.data.repeated_additional_cost
	# X COUNTS OBJECTS (Pack 8 — Infernal Harvest, Haunting Misery,
	# Firestorm): the cost's own words, never pre-filled. The bound is the
	# referee's (SgPayment.budget asks AdditionalObjectCosts.max_x).
	var object_x := _object_x_groups()
	if not object_x.is_empty(): prompt = object_x_prompt(object_x)
	# The referee reports maximum X; the shared dialog dials X payment units.
	_x_dialog = FireballDialog.window(_pending_card.data.card_name, int(option.get("budget", 0)) * per_x, per_target, SgProtocol.MAX_CARDS, per_x, prompt)
	_x_spin = _x_dialog.get_meta("mana")
	if life_x or not object_x.is_empty(): _x_spin.value = 0
	_x_dialog.add_button("OK").pressed.connect(_on_x_confirmed)
	_x_dialog.add_button("Cancel").pressed.connect(_on_x_canceled)
	add_child(_x_dialog)


func _on_x_confirmed() -> void:
	if _pending_card == null: return
	var per_x := maxi(1, ManaCost.parse(_option_detail().get("cost", "")).x_count)
	var per_target := _pending_card.data.extra_cost_per_target if _pending_ability_index < 0 else 0
	var count := int(_x_dialog.get_meta("targets").value) if _x_dialog.has_meta("targets") else 1
	var plan := FireballDialog.plan(int(_x_spin.value), int(_x_spin.value), count, per_target, per_x)
	_pending_x = int(plan.x)
	_pending_target_count = count if per_target > 0 else -1
	_x_dialog.dismiss()
	_x_dialog = null
	_prepare()


## A TARGET COUNT AN EARLIER TARGET SETS (Pack 9 — Reap): the referee's
## `counts` for the slot, read at the token of the one earlier target the
## seat picked — the opponent whose black permanents X counts. (-1, -1)
## for every other slot, which keeps its own range.
func _counted_range(slot: Dictionary, earlier: Array) -> Vector2i:
	var counts: Dictionary = slot.get("counts", {})
	if counts.is_empty() or earlier.size() != 1:
		return Vector2i(-1, -1)
	for other in _pending_slots:
		if not other.spec is SgTargetSpec: continue
		var token := (other.spec as SgTargetSpec).token_for(earlier[0])
		if counts.has(token): return counts[token]
	return Vector2i(-1, -1)


## Magnetic Web's companions (Pack 9): the referee's rows for this seat's
## attackers, followed for the pencilled plan
## (SgDuelProjection.attack_companions_for).
func _attack_companions() -> Array:
	if not game.awaiting_attackers or _selected_attackers.is_empty(): return []
	return projection.attack_companions_for(_selected_attackers)


## A blocker under orders (Pack 9 — Watchdog, Invasion Plans, Provoke):
## the referee's flags say it must block, its block matrix that it has an
## attacker to block. The matrix counts a block with a cost as well, which
## a requirement never asks for (CR 509.1d) — the light is then a hint
## and the referee's declaration check is the judge.
func _must_block_now(inst: CardInstance) -> bool:
	if inst == null or inst.zone != Mtg.Zone.BATTLEFIELD or inst.tapped or inst.phased_out \
			or inst.controller_id == game.active_player or _block_map.has(inst.id):
		return false
	if not (inst.cur_must_block or inst.must_block_this_turn_any): return false
	return not projection._block_matrix.get(projection.handle(inst.id), {}).is_empty()


## THE BLOCK CHECK AT A NETWORKED SEAT (campaign 2026-12-15, pblock B1).
## The seat has no engine: Done answers from what it is sent, before
## anything goes out — a companion rule (the referee's rows, Okk) and a
## short block (`cur_min_blockers`, the plates' own count), in the engine's
## order — and the referee asks the engine about the rest of the lineup
## before it declares (SgPracticeMatch, the `block` op): the same sentence
## either way.
func _whole_block_refusal() -> String:
	var why := projection.companion_refusal("block", _block_map.keys())
	return why if why != "" else DECLARATION.short_block_error(game, _block_map)


## "" from this seat's declaration is "sent": the pencilled blocks — and,
## since the campaign of 2026-12-15b (flan L1), the pencilled attackers and
## their bands — stay until the referee's next view takes the declaration
## ([method _refresh] drops them when the view leaves `block` or `attack`)
## or its refusal comes back over a lineup that is still there
## ([method show_notice]).
func _declaration_awaits_answer() -> bool:
	return true


## A KEPT LINEUP HOLDS ONLY WHAT THE TABLE HOLDS (flan L1). The attack
## lineup now lives across the views that answer a declaration, and a view
## is another computer's: a pencilled attacker it no longer shows as this
## seat's creature on the table leaves the lineup and its band, so what is
## left can still be declared.
func _prune_attack_lineup() -> void:
	if mode != Mode.ATTACKERS or _selected_attackers.is_empty(): return
	for id: int in _selected_attackers.duplicate():
		var card := game.find_instance(id)
		if card != null and card.zone == Mtg.Zone.BATTLEFIELD and card.controller_id == 0 \
				and not card.phased_out and card.is_creature():
			continue
		_selected_attackers.erase(id)
		_unband(id)
		if _band_candidate == id: _band_candidate = -1


## THE CONTROLLER'S LOOK AT A NETWORKED SEAT (protocol 39, CR 708.5): this
## seat's own face-down permanent whose card the referee named in this
## seat's view ([method SgCardPresentation.look]). One person sits at this
## screen, so there is no "who is looking" to ask as at a hotseat; the other
## seat's face-down card has no name here at all.
func _controller_may_look(inst: CardInstance) -> bool:
	return inst != null and inst.controller_id == 0 and inst.has_meta(SgCardPresentation.LOOK_META)


## Heat Wave's life tax on the pencilled blocks (Pack 8): the referee's
## rows, priced as it will charge them, so the shared block lineup refuses
## a block the seat cannot pay for and notes what the rest cost.
func _block_life_fee(blocks: Dictionary) -> int:
	return projection.block_life_fee(blocks)


func _click_permanent(inst: CardInstance) -> void:
	if inst.phased_out: return
	var options: Array = projection.faces.get(projection.handle(inst.id), {}).get("actions", [])
	if options.size() == 1 and options[0].kind == "mana" \
			and _shown_colors(inst, int(options[0].index)).is_empty():
		_report(game.tap_for_mana(0, inst, int(options[0].index)))
	elif not options.is_empty(): _open_ability_menu(inst)


## A guest's payment click: the colour the bill needs when that is clear
## ([method _guest_payment_pick], GitHub issue #7, as at a local table),
## otherwise the referee's mana options as a menu (one taps at once).
func _tap_for_payment(inst: CardInstance) -> void:
	var pick := _guest_payment_pick(inst)
	if not pick.is_empty():
		_report(game.tap_for_mana(0, inst, int(pick[1]),
			int(pick[2]) if ManaPlanner.source_chooses_color(pick) else -1))
		return
	_open_ability_menu(inst, true)


## THE LOCAL SCREEN'S CHOICE, MADE FROM WHAT THIS SEAT IS SHOWN (issue #7):
## the row of [param inst]'s mana option to tap, or `[]` for the menu. The
## options are the referee's (the face's `mana` actions — only what the
## engine would tap now); the bill is the one the bar says
## ([method DuelScreen._paying_prompt]); [method ManaPlanner.payment_pick]
## decides. A colour-choice source (Fellwar Stone, Reflecting Pool) picks
## its colour from the colours this seat's board offers it (2026-11-11) —
## the `mana` command names it, and a colour the referee's board does not
## offer is asked there as before — unless the seat marked it `Don't auto
## tap this card`. An option is read only when its label is its printed
## ability's own words: a land a Magical Hack or a Blood Moon has
## rewritten taps from the menu. The other sources are this seat's own
## faces read the same way — a source that cannot be read is left out,
## which can only send a choice back to the menu, never pick a colour the
## rest of the bill cannot follow.
func _guest_payment_pick(inst: CardInstance) -> Array:
	if _pending_card == null or inst.controller_id != 0:
		return []
	var payment := _pending_payment()
	if payment.is_empty():
		return []
	var shown := _guest_mana_rows(inst)
	var indices := {}
	for pair in shown:
		indices[int(pair[0][1])] = true
	if shown.size() < 2 or indices.size() != _guest_mana_options(inst).size():
		return []
	var options: Array = []
	var abilities: Array = []
	for pair in shown:
		options.append(pair[0])
		abilities.append(pair[1])
	var others: Array = []
	var pool := game.players[0].mana_pool
	for color in Mtg.ManaColor.values():
		for unit in pool.amount_of(color):
			others.append([null, unit, color, 1, 0, "", 0, 0])
	for card in game.players[0].battlefield + game.players[0].hand:
		if card == inst: continue
		for pair in _guest_mana_rows(card): others.append(pair[0])
	return ManaPlanner.payment_pick(options, others, payment["cost"],
		int(payment["extra"]), payment["usage"], abilities, _no_auto_tap.has(inst.id))


## The referee's mana options on [param card]'s face.
func _guest_mana_options(card: CardInstance) -> Array:
	return projection.faces.get(projection.handle(card.id), {}).get("actions", []) \
		.filter(func(option: Dictionary) -> bool: return option.kind == "mana")


## [param card]'s mana options as planner rows, `[row, ability]` — only the
## ones whose label is the printed ability's own (`str()` of it: the
## referee labels its live ability the same way) and that make one fixed
## colour without a cost, the shape a dual land or Birds of Paradise has.
func _guest_mana_rows(card: CardInstance) -> Array:
	var out: Array = []
	for option in _guest_mana_options(card):
		var index := int(option.index)
		if index >= card.cur_mana_abilities.size() or _pending_mana_conflicts(card, index): continue
		var ability: ManaAbility = card.cur_mana_abilities[index]
		var choice := ability.color_options.is_valid()
		if str(ability) != String(option.label) or ability.produces.size() != 1 \
				or ability.cost != null or ability.dynamic_color.is_valid() \
				or (ability.dynamic_amount.is_valid() and not choice) \
				or ability.reveal_filter.is_valid() or ability.any_number_counter_kind != "" \
				or not ability.object_costs.is_empty() or ability.sacrifice_filter.is_valid() \
				or ability.life_cost > 0 or ability.counter_cost_kind != "":
			continue
		var rank := ManaPlanner.RANK_SPENDS_SOURCE if ability.sacrifice_source or ability.exile_source else 0
		var amount := int(ability.produces[0][1])
		var colors: Array = [int(ability.produces[0][0])]
		if choice:
			# One row per colour this seat's board offers it, as
			# [method ManaPlanner.sources] lists it (2026-11-11).
			colors = ability.color_options.call(game, card)
			if ability.dynamic_amount.is_valid():
				amount = ability.amount_for(game, card, 0)
			if amount <= 0:
				continue
		for color in colors:
			out.append([[card, index, int(color), amount,
				rank, ability.restriction_key, ability.pain, 0], ability])
	return out


func _on_graveyard_card(inst: CardInstance) -> void:
	if projection.locked: return
	if mode == Mode.TARGETING:
		super._on_graveyard_card(inst)
		return
	if inst.face_down:
		if _card_preview != null: _card_preview.show_back()
		return
	if _card_preview != null: _card_preview.show_card(inst)
	if game.priority_player != 0: return
	# Only a quiet table starts something from a pile (the local rule).
	if mode != Mode.NORMAL or _pending_card != null: return
	# An exiled card this seat may play (Three Wishes, the Bottle) and the
	# graveyard card the referee offers a cast for (Bösium Strip, Pack 8);
	# Pack 10, a graveyard land Yawgmoth's Will lets it play (the face's
	# `zone_playable`), played as the land drop.
	if game.can_play_from_exile(0, inst) or game.can_cast_from_graveyard(0, inst) \
			or game.can_play_from_zone(0, inst):
		_close_graveyard()
		_click_hand_card(inst)
	elif not projection.faces.get(projection.handle(inst.id), {}).get("actions", []).is_empty():
		_close_graveyard()
		_open_ability_menu(inst)


## The colors the referee's mana option [param index] on [param inst] would
## ask for, as this seat's own board shows them ([method _colors_to_ask]); []
## where the option is not the printed ability's.
func _shown_colors(inst: CardInstance, index: int) -> Array[int]:
	var none: Array[int] = []
	if index < 0 or index >= inst.cur_mana_abilities.size(): return none
	for option in _guest_mana_options(inst):
		if int(option.index) == index and String(option.label) == str(inst.cur_mana_abilities[index]):
			return _colors_to_ask(0, inst, index)
	return none


func _open_ability_menu(inst: CardInstance, mana_only := false) -> void:
	_ability_menu.clear()
	var options: Array = []
	for option in projection.faces.get(projection.handle(inst.id), {}).get("actions", []):
		if mana_only and option.kind != "mana": continue
		# A line for each color of a source that asks for one (issue #69, as
		# at a local table): the `mana` command names it.
		var colors: Array[int] = []
		if option.kind == "mana": colors = _shown_colors(inst, int(option.index))
		for color in colors:
			var line: Dictionary = option.duplicate()
			line["label"] = str(inst.cur_mana_abilities[int(option.index)].forcing_color(color))
			line["color"] = color
			options.append(line)
		if colors.is_empty(): options.append(option)
	if mana_only and options.size() == 1:
		_report(game.tap_for_mana(0, inst, int(options[0].index)))
		return
	if options.is_empty(): return
	for i in options.size(): _ability_menu.add_item(options[i].label, i)
	_ability_menu.set_meta("network_options", options)
	_ability_menu.set_meta("instance_id", inst.id)
	_ability_menu.set_meta("by_hand", _by_hand_click)   # issue #24: the click's Shift
	_ability_menu.position = Vector2i(_pointer())
	_ability_menu.popup()


func _on_ability_chosen(index: int) -> void:
	if projection.locked: return
	var inst := game.find_instance(int(_ability_menu.get_meta("instance_id")))
	var options: Array = _ability_menu.get_meta("network_options", [])
	if inst == null or index < 0 or index >= options.size(): return
	var option: Dictionary = options[index]
	if option.kind == "mana":
		_report(game.tap_for_mana(0, inst, int(option.index), int(option.get("color", -1))))
		return
	_pending_card = inst
	_pending_pid = 0
	_pending_ability_index = int(option.index)
	_pending_x = 0
	_pending_mode = 0
	_prepared_key = ""
	_by_hand = _wants_mana_by_hand(bool(_ability_menu.get_meta("by_hand", false)))   # issue #24
	if option.x: _open_x_dialog()
	else: _prepare()


func _on_cancel() -> void:
	if projection.locked: return
	if _pending_card != null and not _prepared_key.is_empty(): _send({"op": "cancel"})
	super._on_cancel()
	_prepared_key = ""
	_auto_pay_requested = false


## THE GRAVEYARD/EXILE RING AT A NETWORKED TABLE (Mirage bug pass,
## 2026-10-04, H8-6): the referee's own answer, never the projection's
## timing-only reading, which rang an exiled Three Wishes land on the
## opponent's turn — and the click was refused. A LAND rings on the face's
## `playable` (SgPracticeMatch._playable: the seat's main phase, an empty
## stack, a land drop unspent); a spell as a hand card lights
## ([method _highlight_for]): `playable`, or the row's `castable` (its
## timing allows it and the mana the seat could still tap pays for it).
func _pile_card_playable(_seat: int, inst: CardInstance) -> bool:
	var key := projection.handle(inst.id)
	var face: Dictionary = projection.faces.get(key, {})
	if inst.is_land() or bool(face.get("land", false)): return bool(face.get("playable", false))
	return bool(face.get("playable", false)) or bool(projection.details.get(key, {}).get("castable", false))


func _highlight_for(inst: CardInstance) -> int:
	if mode == Mode.NORMAL and inst.zone == Mtg.Zone.HAND:
		var face: Dictionary = projection.faces.get(projection.handle(inst.id), {})
		var detail: Dictionary = projection.details.get(projection.handle(inst.id), {})
		return MiniCard.Highlight.OPTIONAL if face.get("playable", false) or detail.get("castable", false) else MiniCard.Highlight.NONE
	return super._highlight_for(inst)


## THE PAYMENT CUE READS THE LIVE LIST, like everything else the board
## lights. `cur_mana_abilities` is the one list [SgCardPresentation] leaves
## PRINTED at a guest, so a Titania's Song-silenced Sol Ring kept lighting
## in [constant DuelScreen.Mode.PAYING] — a promise that clicking it makes
## mana, where [method _click_permanent] reads the referee's own options
## and finds none. The host sends those options per face; this asks them.
func _has_payment_mana(inst: CardInstance) -> bool:
	for option in projection.faces.get(projection.handle(inst.id), {}).get("actions", []):
		if option.kind != "mana": continue
		# A live index past the printed list has no conflict to read.
		if int(option.index) >= inst.cur_mana_abilities.size(): return true
		if not _pending_mana_conflicts(inst, int(option.index)): return true
	return false


func _can_act_on(inst: CardInstance) -> bool:
	if game.priority_player != 0: return false
	for option in projection.faces.get(projection.handle(inst.id), {}).get("actions", []):
		if option.kind == "ability": return true
	return false


func _open_choice_overlay() -> void:
	# Never over a finished duel, as the local screen (bug hunt 2026-10-21):
	# a question the host still names then is about a duel nobody plays on.
	if game.game_over: return
	if _choice_overlay == null and game.awaiting_choice != null and game.awaiting_choice.pid == 0:
		_build_choice_overlay(game.awaiting_choice)


func _on_choice_option(index: int) -> void:
	if projection.locked or projection.view.choice.is_empty() or game.game_over: return
	var choice: Dictionary = projection.view.choice
	if index < 0 or index >= choice.options.size(): return
	if _several_colors(choice):
		# "The color or colors": a colour line ticks or unticks, the last
		# line answers with every one ticked (bug hunt 2026-10-21).
		if index == choice.options.size() - 1:
			if not _choice_picks.is_empty(): _report(game.answer_choice(Array(_choice_picks)))
			return
		if _choice_picks.has(index): _choice_picks.remove_at(_choice_picks.find(index))
		elif _choice_picks.size() < int(choice.count): _choice_picks.append(index)
		_close_choice_overlay()
		_build_choice_overlay(game.awaiting_choice)
		return
	if _choice_picks.has(index): _choice_picks.remove_at(_choice_picks.find(index))
	else: _choice_picks.append(index)
	if _choice_picks.size() == int(choice.count): _report(game.answer_choice(Array(_choice_picks)))
	else:
		_close_choice_overlay()
		_build_choice_overlay(game.awaiting_choice)


## Is the host's question "the color or colors of your choice"
## (SgDuelActions.several_colors)? Its lines are the colours and then the
## local screen's `Done.`, and its count the colour lines.
static func _several_colors(choice: Dictionary) -> bool:
	var lines: Array = choice.get("options", [])
	return lines.size() > 1 and String(lines.back()) == DuelScreen.COLORS_DONE \
		and int(choice.get("count", 1)) == lines.size() - 1


func _run_coin_toss(first: int) -> void:
	_toss_active = true
	await _run_intro()
	if not is_inside_tree(): return
	# THE SHUFFLE, SEEN, AT A LAN TABLE TOO (campaign 2026-12-07, duel F2):
	# with Shuffle animation on, [method present] leaves the sound to the
	# row, which only the local duel ran — the table opened silent. The
	# local duel's row and sound, and the coin waits for a Pause window
	# opened over it; over a duel already under way, the sound alone.
	if shuffle_fan_wanted() and not game.game_over:
		if game.mulligan_open:
			await _shuffle_before_toss()
			if not is_inside_tree(): return
		else:
			_play_sfx("sfx_shuffle")
	# A restored snapshot or an opponent conceding may finish the opening
	# while this player reads. Never replay it over an active/finished duel.
	if game.mulligan_open and not game.game_over and DisplayServer.get_name() != "headless":
		_play_sfx("sfx_toss")
		var toss := CoinToss.new()
		toss.z_index = 250
		if _audio != null: toss.video_skipped.connect(_audio.stop.bind("sfx_toss"))
		add_child(toss)
		_toss_overlay = toss
		await toss.run(config, first, _is_human(first), _human_seat())
		if is_instance_valid(toss): toss.queue_free()
		_toss_overlay = null
	if game.mulligan_open and not game.game_over: _run_opening_hand(first)
	_toss_active = false
	_refresh()


## Once per new duel; reconnecting an active table never replays the intro.
func _run_intro() -> void:
	if _intro_seen: return
	_intro_seen = true
	var intro := SgDuelOpening.new()
	intro.z_index = 260
	add_child(intro)
	intro.build_match(config, game.rules, _room.get("tournament", {}))
	intro.show_introduction()
	_intro_overlay = intro
	intro.reconfigure_pressed.connect(_request_exit)
	await intro.go_pressed
	if is_instance_valid(intro): intro.queue_free()
	_intro_overlay = null


func _run_opening_hand(_winner: int) -> void:
	_opening_snapshot.clear()
	_network_opening = SgDuelOpening.new()
	_network_opening.z_index = 230
	add_child(_network_opening)
	_network_opening.build_match(config, game.rules, _room.get("tournament", {}))
	_network_opening.answered.connect(_opening_answer)
	_network_opening.offer_deck(_deck_readable(0))   # issue #59
	_network_opening.deck_asked.connect(_open_deck.bind(0))
	_update_opening()
	_toss_active = false


func _update_opening() -> void:
	for row in _hand_rows: row.visible = not game.mulligan_open and not _toss_active
	if _network_opening == null: return
	if not game.mulligan_open or game.game_over:
		_network_opening.close()
		_network_opening = null
		return
	var deciding := projection.local_seat(int(projection.view.actor)) == 0
	var hand_view := {"cards": projection.view.hand, "color": config.panel_colors[0]}
	if hand_view != _opening_snapshot:
		_network_opening.show_hand(game, 0, config.panel_colors[0])
		_opening_snapshot = hand_view.duplicate(true)
	var ordered: bool = projection.presentation.order
	_network_opening.set_lead(("You will take the first turn" if projection.local_seat(int(projection.view.first)) == 0 else "%s will take the first turn" % config.player_names[1]) \
		if ordered else ("You won the coin toss" if deciding else "%s won the coin toss" % config.player_names[1]))
	_network_opening.set_status("" if deciding else "Waiting for %s" % config.player_names[1])
	_network_opening.set_answers([
		{"answer": 0, "label": "Take mulligan" if ordered else "Play first", "disabled": not deciding or projection.locked or (ordered and game.players[0].hand.is_empty())},
		{"answer": 1, "label": "Start the duel" if ordered else "Draw first", "disabled": not deciding or projection.locked}])
	_focus_opening()


# --- robustness campaign 2026-12-07, RD-1: the row takes the keys ---
## THE ROW THIS SEAT ANSWERS HOLDS THE KEYS. The local window's [method
## OpeningWindow.ask] gives them to its answer; this row is filled through
## [method OpeningWindow.set_answers], which never did, so Return, Space
## and the pad's A answered nothing and a pad without the pointer could not
## reach it. `Play first` and `Start the duel` take them, as at a local
## table — whenever the row is this seat's to answer and the keys are
## nowhere that matters: not in a window over it (the Pause window, the
## table's own windows, the lobby's), not in a box being typed in. Called
## as the row is filled and as a window over it closes.
func _focus_opening() -> void:
	if not is_inside_tree() or not is_instance_valid(_network_opening) \
			or _network_opening.is_queued_for_deletion() or projection.locked \
			or projection.local_seat(int(projection.view.actor)) != 0:
		return
	if is_paused() or _dialogs_open() or mini_help_open() or _fullscreen_card_open() \
			or _tournament_panel_open or (get_parent() != null and UiChrome.open_popup(get_parent()) != null):
		return
	var owner := get_viewport().gui_get_focus_owner()
	if owner != null and (_network_opening.is_ancestor_of(owner) or not is_ancestor_of(owner) \
			or owner is LineEdit or owner is TextEdit):
		return
	_network_opening.focus_answer(1 if projection.presentation.order else 0)


func _close_pause() -> void:
	super._close_pause()
	_focus_opening()
# --- end RD-1 ---


func _opening_answer(answer: int) -> void:
	if _intro_overlay != null or _toss_active or not is_instance_valid(_network_opening): return
	if int(projection.view.actor) != projection.seat or projection.locked: return
	if not projection.presentation.order: _send({"op": "order", "play": answer == 0})
	else: _send({"op": "mulligan" if answer == 0 else "keep"})


func _present_cues() -> void:
	for item in projection.presentation.cues:
		if _last_cue >= 0 and int(item.serial) > _last_cue: _play_cue(String(item.cue), int(item.serial))
	var cues: Array = projection.presentation.cues
	_last_cue = maxi(_last_cue, int(cues.back().serial)) if not cues.is_empty() else maxi(_last_cue, 0)


## One sound of the referee's — at once, or, a card's coin still in the
## air on this screen, when the flip before it has landed. The serial the
## referee gave it says which flip that is ([member DuelTableNotices.stamp]):
## a view's flips are presented before its sounds.
func _play_cue(cue: String, serial: int) -> void:
	if _table_notices == null:
		_play_sfx(cue)
		return
	_table_notices.stamp = serial
	if not _table_notices.hold_call(_play_sfx.bind(cue)): _play_sfx(cue)
	_table_notices.stamp = -1


## A burn or a card's coin flip the referee told this seat (campaign
## 2026-12-15): shown as this screen's own switches say. The seat is the
## referee's; the screen numbers its own seat 0.
func _present_table_notice(event: Dictionary) -> void:
	if _table_notices == null: return
	var seat := projection.local_seat(int(event.seat))
	if event.kind == "burn": _table_notices.note_burn(seat, int(event.amount))
	else: _table_notices.note_flip(seat, bool(event.won), String(event.card))


func _present_visual_events() -> void:
	for event in projection.presentation.events:
		if int(event.serial) <= _last_visual_event or _last_visual_event < 0: continue
		# Whatever this event starts on the screen takes the referee's
		# serial for its place among a card's coin flips.
		if _table_notices != null: _table_notices.stamp = int(event.serial)
		if event.kind in ["burn", "coin"]:
			_present_table_notice(event)
			continue
		var card := game.find_instance(projection.local_id(event.card))
		if card == null: continue
		if event.kind == "draw" and card.owner_id == 0 and game.turn_number > 0:
			_card_preview.show_card(card)
		elif event.kind == "dies":
			game.event_occurred.emit(GameEvent.new(Mtg.EventType.DIES, {"instance": card, "sacrificed": event.sacrificed}))
	if _table_notices != null: _table_notices.stamp = -1
	var events: Array = projection.presentation.events
	_last_visual_event = maxi(_last_visual_event, int(events.back().serial)) if not events.is_empty() else maxi(_last_visual_event, 0)



## The connection badge stands at the strip's left end, so the strip's six
## buttons close up beside it ([method DuelScreen._strip_is_shared]).
func _strip_is_shared() -> bool:
	return true


func _build_network_controls() -> void:
	# A restored snapshot may already be in combat before containers have
	# their first layout. Fit again when the board settles or resizes; a full
	# refresh here would needlessly rebuild the live combat card widgets.
	for rows in _half_rows:
		rows.get_parent().resized.connect(_refit_network_combat, CONNECT_DEFERRED)
	_network_badge = Button.new()
	_network_badge.text = "Online"
	# The strip's left end, beside the strip's buttons (five since
	# 2026-11-11, six closed up into the same width since 2026-12-15): its
	# longest word, "Tournament", fits at the strip's label size.
	_network_badge.custom_minimum_size = Vector2(DuelScreen.STRIP_LEFT_ROOM, 30)
	OriginalDialog.dress_bar_button(_network_badge)
	_network_badge.add_theme_font_size_override("font_size", DuelScreen.STRIP_LABEL_FONT)
	_network_badge.position = Vector2(4, 4)
	_network_badge.tooltip_text = "Unrated player-hosted duel. Your opponent's hidden hand and library are not sent to this client. The host runs the referee."
	_network_badge.pressed.connect(func() -> void:
		if _room.has("tournament"): tournament_requested.emit()
		else: _show_connection())
	_qol_reserve.add_child(_network_badge)
	_connection_banner = PanelContainer.new()
	_connection_banner.name = "ConnectionBanner"
	_connection_banner.add_theme_stylebox_override("panel", OriginalDialog.panel_style("panel_dark_stone", 12))
	_connection_banner.z_index = 150
	_connection_banner.hide()
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	_connection_banner.add_child(line)
	_banner_text = OriginalDialog.label("", 15)
	_banner_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner_text.custom_minimum_size.x = 520
	_banner_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(_banner_text)
	_banner_button = OriginalDialog.button("Reconnect", Vector2(110, 30))
	_banner_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_banner_button.pressed.connect(_on_banner_button)
	line.add_child(_banner_button)
	add_child(_connection_banner)
	resized.connect(func() -> void: _update_banner())


func _refit_network_combat() -> void:
	if not _built or not is_inside_tree(): return
	if is_instance_valid(_combat_window) and _combat_window.visible:
		_combat_window.fit(_board_area())


func _show_connection() -> void:
	var dialog := _network_window("SGManalink · " + String(_room.get("name", "Friendly duel")), Vector2(560, 330))
	var column := VBoxContainer.new()
	column.position = Vector2(24, 54)
	column.custom_minimum_size.x = 510
	column.add_theme_constant_override("separation", 6)
	_connection_status = OriginalDialog.label(_connection_message(), 16)
	_connection_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_connection_status.custom_minimum_size.x = 510
	column.add_child(_connection_status)
	var seat := int(_room.seat)
	var facts := OriginalDialog.label("You: %s  ·  Opponent: %s\n%s  ·  %s" % [_room.names[seat], _room.names[1 - seat],
		"You host this table" if _hosting else "Hosted by your opponent's computer",
		"Tournament duel" if _room.has("tournament") else "Friendly duel, unrated"], 14)
	facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	facts.custom_minimum_size.x = 510
	facts.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	column.add_child(facts)
	column.add_child(Control.new())
	for entry in [["Revealed information", _show_information], ["Special actions", _show_specials],
		["Leave table", disconnect_requested.emit] if _final else ["Reconnect", reconnect_requested.emit],
		["Duel menu", _toggle_pause]]:
		var button := OriginalDialog.choice_line(entry[0])
		var callback: Callable = entry[1]
		button.pressed.connect(func() -> void:
			dialog.dismiss()
			callback.call())
		column.add_child(button)
	dialog.add_child(column)
	_walk_network_window(dialog, column)


func _show_information() -> void:
	var dialog := _network_window("Revealed information")
	var lines: Array[String] = []
	for player in projection.view.players:
		if not player.top.is_empty(): lines.append("%s — revealed library top: %s" % [_room.names[int(player.seat)], player.top])
		if not player.revealed.is_empty():
			var names: Array[String] = []
			for card in player.revealed: names.append(card.name)
			lines.append("%s — currently revealed hand cards\n%s" % [_room.names[int(player.seat)], ", ".join(names)])
	for info in projection.view.information: lines.append(info.title + "\n" + ", ".join(info.cards))
	if lines.is_empty(): lines.append("No cards have been revealed by an effect.")
	var text := OriginalDialog.label("\n\n".join(lines), 14)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(24, 54)
	scroll.size = Vector2(510, 300)
	text.custom_minimum_size.x = 490
	scroll.add_child(text)
	dialog.add_child(scroll)


func _show_specials() -> void:
	var dialog := _network_window("Special actions")
	var column := VBoxContainer.new()
	column.position = Vector2(24, 54)
	column.size = Vector2(510, 280)
	for i in projection.view.specials.size():
		var button := OriginalDialog.choice_line(projection.view.specials[i])
		button.disabled = projection.locked or game.priority_player != 0
		button.pressed.connect(func() -> void:
			dialog.dismiss()
			_send({"op": "special", "index": i}))
		column.add_child(button)
	if column.get_child_count() == 0: column.add_child(OriginalDialog.label("No special actions available.", 14))
	dialog.add_child(column)
	_walk_network_window(dialog, column)


## The arrows walk a table menu's lines and its Close, as every selection
## window of the duel ([method DuelScreen._walk_selection], 2026-11-20).
func _walk_network_window(dialog: OriginalDialog, column: Control) -> void:
	var lines: Array = []
	for child in column.get_children():
		if child is BaseButton: lines.append(child)
	lines.append_array(dialog.foot_buttons())
	OriginalDialog.walk_lines(dialog, lines)
	_free_keys_from_table(dialog)


## The table's own window is on top of every other while it is open.
func _selection_window() -> Control:
	if is_instance_valid(_network_dialog):
		return _network_dialog
	return super._selection_window()


func _network_window(title: String, size := Vector2(560, 420)) -> OriginalDialog:
	if is_instance_valid(_network_dialog): _network_dialog.dismiss()
	_network_dialog = OriginalDialog.create(title, size)
	_network_dialog.z_index = 280
	_network_dialog.add_button("Close").pressed.connect(_network_dialog.dismiss)
	# Closed over the opening, the row this seat answers has the keys again
	# (RD-1) — at the end of the frame, once the window is on its way out.
	_network_dialog.closed.connect(_focus_opening, CONNECT_DEFERRED)
	add_child(_network_dialog)
	return _network_dialog


func _modal_open() -> bool:
	return _tournament_panel_open or is_instance_valid(_intro_overlay) or is_instance_valid(_network_dialog) or is_instance_valid(_network_opening) or super._modal_open()


# --- repo check 2026-10-13 fx-code: the Master Panel covers the table ---
## NO KEY REACHES A TABLE THE MASTER PANEL COVERS. A tournament organiser
## opens the lobby's Master Panel over their own table; it is opaque and on
## top, and the lobby closes it on Escape ([method SgLobby._unhandled_key_input]).
## But the table is the lobby's child and had every key first: one Escape
## withdrew a cast begun on the table and THEN closed the panel, and the
## pause key, the log key and the rest acted on a table nobody could see.
## While the panel is open the table takes no key at all, so Escape does
## one thing — it closes the panel.
func _on_control(event: InputEvent) -> void:
	if _tournament_panel_open:
		return
	# NOR A TABLE UNDER THE LOBBY'S POPUP (gap review 2026-11-10, R4-4):
	# Export MPN's answer is the lobby's, on top of the table; the lobby's
	# Escape (or B) closes it ([method SgLobby._back]), and no
	# key reaches the table while it is up — Escape opened the Pause window
	# under it.
	if get_parent() != null and UiChrome.open_popup(get_parent()) != null:
		return
	# ESC IS THE TABLE'S OWN WINDOW'S CLOSE WHEREVER IT IS UP (robustness
	# campaign 2026-12-07, RD-2). Over the opening's splash every Esc went
	# to the Pause window ([method DuelScreen._on_control]), which opened
	# hidden under "Leave SGManalink?" with the keys on its `Return to
	# game`; over the End of Duel window Esc pressed the OK beneath. The
	# rung [method _on_escape] has, before anything under the window — what
	# stands over it (the Pause window, the mini help, the card reader, a
	# protection badge's details) keeps the key.
	if _network_window_up() and Controls.pressed(event, "duel_cancel") and not is_paused() \
			and not mini_help_open() and not _fullscreen_card_open() and not _badge_details_open():
		if not _is_doubled(event):
			_network_dialog.dismiss()
		return
	super._on_control(event)
# --- end repo check 2026-10-13 fx-code ---


## The table's own window is up and not on its way out.
func _network_window_up() -> bool:
	return is_instance_valid(_network_dialog) and not _network_dialog.is_queued_for_deletion()


## A protection badge's details are open (they keep Esc: [method
## DuelScreen._on_control]).
func _badge_details_open() -> bool:
	for badge in _protection_badges:
		if badge != null and badge.details_open():
			return true
	return false


## THE TOP RUNG OF THE CANCEL LADDER IS THE WINDOW THAT IS OPEN, and the
## Manalink windows are bare [OriginalDialog]s exactly as `Give up this
## duel?` and `Duel Options...` are — so [method DuelScreen._dialogs_open]
## is already true for them and Escape was routed into the ladder. With no
## rung of their own it peeled a layer of the duel UNDERNEATH instead: one
## press over the connection window un-declared the attackers the player
## had lined up while they were looking at a different window.
func _on_escape() -> void:
	if is_instance_valid(_network_dialog):
		_network_dialog.dismiss()
		return
	# The opening and the introduction own the screen and carry their own
	# answers; there is nothing under them for Escape to peel — so with no
	# question over them, Esc (the pad's B) opens the Pause window, as over a
	# local duel's opening (robustness campaign 2026-12-07, RD-2: it did
	# nothing, and only Q or Start reached Pause → Exit duel).
	if is_instance_valid(_intro_overlay) or is_instance_valid(_network_opening):
		if _dialogs_open():
			super._on_escape()   # the Concede question's Cancel, and the like
		else:
			_toggle_pause()
		return
	super._on_escape()


func toggle_menu() -> void:
	_toggle_pause()


func focus_action() -> void:
	if _built and not _pass_button.disabled: _pass_button.grab_focus()


## THE PAUSE WINDOW AT A LAN TABLE (the owner, 2026-12-08): its one leave,
## `Quit to main menu` ([member pause_leave]; `Exit duel` too, for a caller
## that still sends it), asks [method _request_exit] as it always has. No
## Pause button sends `QUIT` since 2026-12-08 ([constant
## DuelPause.ENTRIES]); kept for a caller that still sends it, it exits the
## game after the same question, whose yes is `Exit game` ([method
## _quit_game]).
func _on_pause_chosen(action: int) -> void:
	if action in [DuelPause.Action.EXIT_DUEL, DuelPause.Action.MAIN_MENU]:
		_close_pause()
		_request_exit()
	elif action == DuelPause.Action.QUIT:
		_close_pause()
		_request_exit(true)
	else: super._on_pause_chosen(action)


## Leave the table — or, [param quit] (`QUIT`, which no Pause button sends
## since 2026-12-08), the game — after a word on what that does to the duel.
func _request_exit(quit := false) -> void:
	var was := _focus_now()
	if _room.has("tournament") and not quit:
		var dialog := _network_window("Tournament duel")
		var info := OriginalDialog.label("A concession ends this game, not the entire series. To withdraw from the tournament, use the Tournament Hall. The organiser must keep the host running.", 16)
		info.position = Vector2(24, 60)
		info.size = Vector2(510, 180)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dialog.add_child(info)
		dialog.add_button("Tournament").pressed.connect(func() -> void:
			dialog.dismiss()
			tournament_requested.emit())
		if not game.game_over:
			dialog.add_button("Concede game").pressed.connect(func() -> void:
				dialog.dismiss()
				_send({"op": "concede"}))
		else: dialog.add_button("Return to hall").pressed.connect(hall_requested.emit)
		_keys_to_window(dialog, was)
		return
	var dialog := _network_window("Leave SGManalink?")
	var label := OriginalDialog.label("Closing the host disconnects both players and ends this hosted session." if _hosting else "Closing forgets this seat. Concede first if you want to record a result.", 16)
	label.position = Vector2(24, 60)
	label.size = Vector2(510, 180)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialog.add_child(label)
	if quit:
		dialog.add_button(DuelPause.ENTRIES[DuelPause.Action.QUIT]).pressed.connect(_quit_game)
	else:
		dialog.add_button("Confirm close").pressed.connect(exit_requested.emit)
	_keys_to_window(dialog, was)


## THE LEAVE WINDOW HOLDS THE KEYS (robustness campaign 2026-12-07, RD-2):
## its harmless `Close` has them — the reflex Return closes it, as `Cancel`
## on the held duel's question — they go round its buttons and nowhere else
## ([method DuelScreen._fence_buttons]), and as it closes they go back to
## what had them ([param was], [method DuelScreen._focus_now]). They stayed
## on the splash's `Leave duel` under it, and Return asked again.
func _keys_to_window(dialog: OriginalDialog, was: Array) -> void:
	var buttons := dialog.foot_buttons()
	if buttons.is_empty():
		return
	_fence_buttons(buttons)
	dialog.closed.connect(func() -> void: _give_focus_back(was, dialog))
	if is_inside_tree():
		(buttons[0] as Control).grab_focus()


## OK LEAVES THE ROOM, NOT SGMANALINK (bug pass 2026-10-03). It emitted
## exit_requested, which frees the whole lobby: the guest lost its seat
## and connection, and a host's server stopped with every other table's
## running duel — past the confirmation [method _request_exit] asks for.
## A finished room is left like any other; the referee allows it once the
## game is over, and the lobby comes back with its connection.
func _on_game_over_dismissed() -> void:
	super._on_game_over_dismissed()
	if _room.has("tournament"): hall_requested.emit()
	else: leave_requested.emit()


# --- 0.50.65 bug campaign, k3-5: targets and X at a LAN table ---
## THE HOST'S LABELS NAME THE TARGETS ALREADY. A projected chain object's
## description is the host's label for this seat — its kind, then each
## target ("Serra Angel — opponent's", a divided spell's points) on a
## second line ([SgDuelProjection]) — so the local reading's
## `(X=3, targeting Serra Angel)` named every target twice on the chain's
## tooltip. Here the switch adds only what the label leaves out: the X.
func _chain_words(item: StackItem) -> String:
	if not DuelScreenOptions.log_targets() or item.kind == Mtg.StackKind.TRIGGER:
		return item.description
	var said := DuelLogText.details(game, item)
	# [method DuelLogText.details] names the X first: "X=3, targeting ...".
	var x_words := said.get_slice(", ", 0) if said.begins_with("X=") else ""
	return DuelLogText.with_details(item.description, x_words)


## Chain objects whose cast or activation line has been noted already, by
## id, so a batch that brings two lines for two objects names each its own.
var _noted_chain: Dictionary = {}


## THE HOST'S HISTORY LINES ARE NOT THE CHAIN'S WORDS. The local screen
## notes a cast's targets when the line IS the top object's description;
## the host's journal writes its own sentence ("P0 casts Lightning Bolt."),
## so nothing ever matched and the LAN log named no target. A line arrives
## with the view it came in, its chain already projected: the object it
## was written for is the lowest one not yet noted that the same seat put
## there, of the line's kind, under the name the line ends with. Checked,
## never assumed: no such object (it resolved in the same view, or the
## line names "a face-down card"), or a target this seat cannot see, and
## the line is left as the host wrote it. What is named is the
## projection's — what the host showed this seat — and nothing more.
func _note_log_details(index: int, line: String, meta: Dictionary) -> void:
	if index < 0 or game == null or game.stack.is_empty():
		return
	var kind := String(meta.get("kind", ""))
	var wanted: int = Mtg.StackKind.SPELL if kind == "cast" \
		else (Mtg.StackKind.ABILITY if kind == "ability" else -1)
	if wanted < 0:
		return
	var on_chain := {}
	for item in game.stack:
		on_chain[item.id] = true
	for id in _noted_chain.keys():
		if not on_chain.has(id):
			_noted_chain.erase(id)
	var pid := int(meta.get("pid", -1))
	for item in game.stack:
		if _noted_chain.has(item.id) or item.kind != wanted or item.controller != pid \
				or item.card == null or item.card.face_down \
				or not line.ends_with(" %s." % item.card.data.card_name):
			continue
		_noted_chain[item.id] = true
		for ref in item.targets:
			if not ref.is_player and not ref.is_ability and not ref.is_damage \
					and game.find_instance(ref.instance_id) == null:
				return   # a target this seat has no card for: nothing added
		var said := DuelLogText.details(game, item)
		if not said.is_empty():
			_log_details[index] = said
		return
# --- end 0.50.65 bug campaign, k3-5 ---
