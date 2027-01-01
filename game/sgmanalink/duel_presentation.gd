class_name SgDuelPresentation
extends RefCounted
## A deliberate allowlist for the existing duel renderer. Never a snapshot.
## References are viewer-local capabilities, not engine ids. Even the host's
## UI consumes this filtered representation instead of its referee object.

## `phased_out` / `phased_indirectly` (Pack 8): public, like the table they
## lie on (CR 702.26); the board ghosts the card and its tooltip says how
## it comes back (MiniCard.phase_note). A holder rides in `phase_holds`.
## `cur_must_block` / `must_block_this_turn_any` (Pack 9, CR 509.1c — a
## Watchdog, Invasion Plans, Provoke) light a blocker that owes a block,
## and `cur_blocks_shadow` (Heartwood Dryad) is said on its tooltip; all
## three are public facts about cards on the table.
## `cur_min_blockers` (campaign 2026-12-15, pblock B1 — "can't be blocked
## except by N or more creatures", CR 509.1b: Goblin War Drums and kin):
## the count a seat's screen needs for the plates on such attackers, the
## Situation Bar's count and Done's answer to a short block before it is
## sent ([method DuelScreen._block_needs]); public like the rest.
const FLAGS := ["cur_extra_blocks", "extra_blocks_this_turn", "cur_cant_attack",
	"cur_attacks_as_if_hasty", "cur_must_be_blocked", "must_attack_this_turn",
	"cur_indestructible", "cur_skips_untap", "skip_next_untap", "skip_untaps",
	"phased_out", "phased_indirectly", "cur_must_block", "must_block_this_turn_any",
	"cur_blocks_shadow", "cur_min_blockers"]
## The engine's whole-declaration checks (no class_name).
const DECLARATION := preload("res://engine/core/combat_declaration.gd")
## The rows of [constant FLAGS] that carry a COUNT rather than a yes/no.
## `-1` is "any number" on either block permission — the static one and
## Blaze of Glory's grant for the turn.
const COUNTED_FLAGS := ["cur_extra_blocks", "extra_blocks_this_turn", "skip_untaps",
	"cur_min_blockers"]
## The rules forks every seat's view carries — exactly the implemented ones,
## in their order. It was a hand-kept copy of the first seven, so the
## eighth (`damage_effects_fixed_order`, 2026-10-12) reached no guest and
## the duel's opening showed it Off at a 1997 table (campaign 2026-10-12
## f-order).
const RULES := RulesOptions.IMPLEMENTED
## The cues a seat's view may carry — every key [method DuelAudio.cue_for]
## can answer (the land files are checked from [DuelAudio]'s own tables).
## A seat refuses the whole view on any other key, so a new cue joins here
## the day it joins the map: `sfx_kill`, `sfx_sacrifice` and
## `sfx_end_turn` with the 1997 death and turn-end sounds (the polish
## pass, 2026-10-28).
const CUES := ["sfx_cast", "sfx_land", "sfx_draw", "sfx_tap", "sfx_attack",
	"sfx_block", "sfx_life_loss", "sfx_damage", "sfx_mana_burn", "sfx_buried", "sfx_discard",
	"sfx_summon", "sfx_cast_artifact", "sfx_cast_enchantment", "sfx_cast_sorcery",
	"sfx_cast_interrupt", "sfx_cast_instant", "sfx_land_grey",
	"sfx_kill", "sfx_sacrifice", "sfx_end_turn",
	# The eight cues of 2026-12-15 (the fast effect has two keys, see
	# DuelAudio.SAME_FILE).
	"sfx_regen", "sfx_control", "sfx_fast_effect", "sfx_fast_effect_tap",
	"sfx_counter", "sfx_exile", "sfx_color_change", "sfx_text_change",
	"sfx_shuffle"]


## THE EVENTS A SEAT'S VIEW CARRIES (`events`), by `kind`, each with the
## `serial` that tells a new one from an old one:
##   `draw`, `dies`  `card` (the viewer's handle), `sacrificed`;
##   `burn`          `seat` (0 or 1, the referee's), `amount` (1 to
##                   [constant MAX_BURN]) — unspent mana burned that seat;
##   `coin`          `seat`, `won`, `card` (the name of the card whose
##                   spell or ability flipped, "" when none; display text
##                   of [constant MAX_COIN_CARD] characters at most).
## The last two since the campaign of 2026-12-15: every key is required,
## nothing else is accepted (SgViewProtocol.presentation), and a seat's
## screen shows them as its own switches say ([DuelTableNotices]).
const EVENT_KEYS := {
	"draw": ["serial", "kind", "card", "sacrificed"],
	"dies": ["serial", "kind", "card", "sacrificed"],
	"burn": ["serial", "kind", "seat", "amount"],
	"coin": ["serial", "kind", "seat", "won", "card"],
}
const MAX_BURN := 1000000
const MAX_COIN_CARD := 128


## The `burn` or `coin` event [param event] is for a seat's view, without
## its serial — or `{}` for any other event. Public: a burn is a life loss
## both seats see, and a flip's card is the spell or ability resolving.
static func table_notice(event: GameEvent) -> Dictionary:
	var seat := int(event.data.get("player", -1))
	if seat < 0 or seat > 1: return {}
	if event.type == Mtg.EventType.MANA_BURN:
		var amount := int(event.data.get("amount", 0))
		if amount <= 0: return {}
		return {"kind": "burn", "seat": seat, "amount": mini(amount, MAX_BURN)}
	if event.type == Mtg.EventType.COIN_FLIPPED:
		var card := str(event.data.get("source", "")).left(MAX_COIN_CARD)
		if not SgViewProtocol.text(card, MAX_COIN_CARD): card = ""
		return {"kind": "coin", "seat": seat, "won": bool(event.data.get("won", false)), "card": card}
	return {}


static func object_handle(match_state: SgPracticeMatch, pid: int, kind: String, id: int) -> String:
	var key := kind + str(id)
	var handles: Dictionary = match_state._object_handles[pid]
	match_state._used_objects[pid][key] = true
	if not handles.has(key):
		match_state._object_serial[pid] += 1
		handles[key] = "o%d" % match_state._object_serial[pid]
	return handles[key]


static func target_reference(m: SgPracticeMatch, pid: int, target: TargetRef) -> Dictionary:
	if target == null: return {}
	if target.is_player: return {"kind": "player", "id": str(target.player_id), "amount": target.amount}
	if target.is_ability:
		return {"kind": "ability", "id": object_handle(m, pid, "ability", target.ability_id), "amount": target.amount}
	if target.is_damage:
		return {"kind": "damage", "id": object_handle(m, pid, "damage", target.packet_id), "amount": target.amount}
	var card := m.game.find_instance(target.instance_id)
	if not m._visible(pid, card): return {}
	return {"kind": "card", "id": m._handle(pid, card), "amount": target.amount}


## A LIFE TAX ON BLOCKING (Heat Wave, Pack 8 — CR 509.1d), for the seat
## choosing blocks: what its pencilled lineup will cost, so its own screen
## (DuelScreen._block_life_fee) prices the declaration as the referee
## charges it (CombatState.block_life_owed — each blocking creature owes
## each imposing source once, whatever it blocks). Public: the taxes come
## from permanents on the table and a blocker's own colour; the filter
## itself never crosses.
##
## ONE ROW PER TAX (protocol 27, bug pass 2026-10-04): `[tax, life,
## attackers, blockers]` — the imposing source's opaque handle, the life it
## asks, the attacking creatures it protects and [param blockers] (this
## seat's creatures with a legal block, `[card, handle]`) that owe it.
## Protocol 26 sent a row per blocker × legal attacker × tax, which two Heat
## Waves, 17 attackers and 16 blockers took past `SgProtocol.MAX_CARDS`
## (544 rows): the defender's view was refused and the guest cut off. Now
## the rows are bounded by the taxes and each list by the table. A source
## that taxes different creatures with a different amount or blocker filter
## gets a row for each (the same `tax` handle), so the price stays exact.
static func block_taxes(m: SgPracticeMatch, pid: int, blockers: Array, result: Dictionary) -> void:
	if blockers.is_empty(): return
	var g := m.game
	var groups: Array = []
	for attacker_id in g.combat.attackers:
		var attacker := g.find_instance(attacker_id)
		if attacker == null or attacker.zone != Mtg.Zone.BATTLEFIELD or not m._visible(pid, attacker): continue
		for tax in attacker.cur_blocked_by_life_taxes:
			var filter: Callable = tax.get("filter", Callable())
			var group := {}
			for existing: Dictionary in groups:
				if existing.source == int(tax.source) and existing.life == int(tax.life) and existing.filter == filter:
					group = existing
					break
			if group.is_empty():
				group = {"source": int(tax.source), "life": int(tax.life), "filter": filter, "attackers": []}
				groups.append(group)
			var handle := m._handle(pid, attacker)
			if not group.attackers.has(handle): group.attackers.append(handle)
	for group: Dictionary in groups:
		var owing: Array = []
		for entry: Array in blockers:
			var filter: Callable = group.filter
			if filter.is_valid() and not bool(filter.call(entry[0])): continue
			owing.append(entry[1])
		if not owing.is_empty():
			result.block_taxes.append([object_handle(m, pid, "tax", group.source), group.life, group.attackers, owing])


## THE CREATURES AN ATTACK DRAGS IN (Pack 9 — Magnetic Web, CR 508.1d),
## for the seat declaring attackers: per creature it could attack with,
## the others a predicate requirement then obliges to attack —
## `[attacker, [companions]]`, the engine's own fixpoint
## ([method CombatDeclaration.predicate_companions]) asked of that one
## creature. The seat's screen lights the union for its pencilled plan
## (SgDuelProjection.attack_companions_for); the referee still judges the
## declaration. Empty — and nothing is computed — unless a predicate
## requirement is on the table. Public: counters and the Web are on it.
static func attack_companions(m: SgPracticeMatch, pid: int, result: Dictionary) -> void:
	var g := m.game
	if not g.awaiting_attackers or g.active_player != pid \
			or DECLARATION.predicate_attackers(g, pid).is_empty():
		return
	for card: CardInstance in g.players[pid].battlefield:
		if not card.is_creature() or card.phased_out \
				or not CombatState.attack_illegality(g, card, 1 - pid).is_empty():
			continue
		var dragged: Array = []
		for id in DECLARATION.predicate_companions(g, pid, [card.id]):
			var other := g.find_instance(int(id))
			if m._visible(pid, other): dragged.append(m._handle(pid, other))
		if not dragged.is_empty():
			result.attack_companions.append([m._handle(pid, card), dragged])


## THE DECLARING SEAT'S COMPANION REQUIREMENTS (rules campaign
## 2026-12-09 — Okk: "can't attack unless a creature with greater power
## also attacks", "can't block unless ... also blocks", CR 508.1c / 509.1b):
## while [param pid] declares attackers, or blockers, one row per such
## requirement of a creature it declares with — `[kind, creature, words,
## [the other creatures that meet it now]]`, `kind` "attack" or "block",
## `words` the requirement's own ("a creature with greater power") — so the
## seat's screen refuses a declaration that lacks the companion before it
## is sent, in the local game's words (SgDuelProjection.companion_refusal).
## The engine's own predicate, asked of the live values now; the referee
## still judges the declaration (CombatDeclaration). Public: powers and the
## printed requirement are on the table. Empty unless the seat declares.
static func companions(m: SgPracticeMatch, pid: int, result: Dictionary) -> void:
	var g := m.game
	var kind := ""
	var side := -1
	if g.awaiting_attackers and g.active_player == pid:
		kind = "attack"
		side = pid
	elif g.awaiting_blockers and g.block_chooser() == pid:
		kind = "block"
		side = g.opponent_of(g.active_player)
	if side < 0:
		return
	for card: CardInstance in g.players[side].battlefield:
		if not card.is_creature() or card.phased_out or not m._visible(pid, card):
			continue
		var entries: Array[Dictionary] = card.cur_block_companion if kind == "block" \
			else card.cur_attack_companion
		for entry: Dictionary in entries:
			var words := String(entry.get("desc", ""))
			var filter: Variant = entry.get("filter")
			if not SgProtocol.short_text(words, 64) or not filter is Callable \
					or not (filter as Callable).is_valid():
				continue   # not to be said on the wire: the referee alone judges it
			var met: Array = []
			for other: CardInstance in g.players[side].battlefield:
				if other == card or not other.is_creature() or other.phased_out \
						or not m._visible(pid, other):
					continue
				if bool((filter as Callable).call(card, other)):
					met.append(m._handle(pid, other))
			result.companions.append([kind, m._handle(pid, card), words, met])


## THE SEAT'S SPECIAL ACTIONS AS ROWS (Pack 9): `[kind, card]` for each
## entry of `specials` (SgDuelActions.special_entries — the same list,
## the same order, so `index` is the `special` op's), `card` the handle
## of the permanent the action belongs to — a licid's end on the licid,
## Volrath's Curse's ignore on the Curse — or "" (Channel, a point of
## prevention on a player, a ransom whose source is gone). The client's
## card menus offer an action on its card (SgDuelProjection.special_actions).
static func special_rows(m: SgPracticeMatch, pid: int, result: Dictionary) -> void:
	for entry: Dictionary in m.actions.special_entries(pid):
		var card: Variant = entry.get("card")
		var handle := m._handle(pid, card) if card is CardInstance and m._visible(pid, card) else ""
		result.special_rows.append([String(entry.kind), handle])


## A PAYMENT ON THE SEAT IS A RESPONSE (whole-game campaign 2026-10-07):
## `respond` read only fast spells and abilities, and the networked
## screen's automatic pass walked a bitten seat past the opponent's end
## step — the last window for Sabertooth Cobra's "pay {2} before your next
## upkeep". As the local screen counts them (DuelScreen._could_respond,
## Mirage bug pass H1-F1): a ransom or a paid point of prevention the seat
## can pay now ([method SgDuelActions.special_entries] lists only those);
## a licid's end or a Curse's ignore only while something waits on the
## chain; never Channel, which is mana.
static func special_response(m: SgPracticeMatch, pid: int, result: Dictionary) -> void:
	# The 1997 damage steps admit their own effects only: a point of
	# prevention in the damage-prevention step (special_entries leaves it
	# out of the regeneration step), never a ransom, a licid's end or an
	# ignore — the step would otherwise hold a seat at every damage step.
	var window_open := m.game.awaiting_damage_prevention or m.game.awaiting_regeneration
	for entry: Dictionary in m.actions.special_entries(pid):
		if window_open and String(entry.kind) != "prevention": continue
		match String(entry.kind):
			"settle", "prevention":
				result.respond = true
			"licid_end", "ignore_effect":
				if not m.game.stack.is_empty(): result.respond = true


static func build(m: SgPracticeMatch, pid: int, view: Dictionary) -> Dictionary:
	var g := m.game
	var sources := ManaPlanner.sources(g, pid)
	var budgets := {}
	var tax_blockers: Array = []
	var result := {"priority": g.priority_player, "toss": m.toss_winner, "order": m.order_chosen,
		"rules": {}, "cues": m.cues.duplicate(true), "events": m.visual_events[pid].duplicate(true), "cards": [], "players": [],
		"chain": [], "packets": [], "bands": [], "blocks": [], "blocked": [],
		"attackable": [], "blockable": [], "assignment": {}, "targets": [],
		"prevention": g.awaiting_damage_prevention, "regeneration": g.awaiting_regeneration,
		"doomed": [], "draft": {}, "respond": false, "floating": false,
		# "Won't all untap": a cap (Winter Orb, Smoke) or, Pack 10, a kind
		# chosen in the untap step (Storage Matrix — MtgGame.untap_kind_choices).
		"untap_capped": not g.untap_caps.is_empty() or not g.untap_kind_choices.is_empty(),
		"block_taxes": [], "phase_holds": [],
		"attack_companions": [], "special_rows": [], "companions": [],
		# Protocol 33: this seat's own "Choose the mana for its payments"
		# marks, as the referee keeps them (SgPracticeMatch.mana_marks) —
		# the other seat's never cross.
		"mana_marks": m.mana_mark_handles(pid)}
	for key in RULES: result.rules[key] = g.rules.get(key)
	# THE EFFECT CARDS' NOTES WITH NO PERMANENT UNDER THEM (campaign
	# 2026-12-15, `Show invisible effects`): each seat's waiting delayed
	# triggers as rows of strings, seat 0's first — public, the same at
	# both seats. (A permanent's own ride on its card, `effects`.)
	result["seat_effects"] = [SgViewProtocol.effect_rows_of(g.effect_notes_loose(0)),
		SgViewProtocol.effect_rows_of(g.effect_notes_loose(1))]
	var window_open := g.awaiting_damage_prevention or g.awaiting_regeneration
	for seat in 2:
		var p := g.players[seat]
		# The land drop as the whole rule, not just the counter: a seat's
		# allowance (Storm Cauldron's extra play, Fastbond's "any number")
		# is what MtgGame.land_drop_available reads beside it, and without
		# both the other end can only ever offer the turn's first land.
		result.players.append({"poison": p.poison, "lands": p.lands_played_this_turn,
			"extra_lands": int(g.extra_land_plays.get(seat, 0)),
			"unlimited_lands": g.unlimited_land_plays.has(seat),
			"hand_revealed": p.hand_revealed, "color": m.panel_colors[seat],
			"damage_effects": g.player_damage_effects(seat),
			# The 1997 potential draws waiting in the seat's hand — public
			# (RulesOptions.potential_draws), shown at both seats.
			"potential_draws": p.potential_draws,
			# THE LICH REGISTER'S NUMBER (2026-12-15): the seat's nontoken
			# permanents, counted here because a view's cards do not say
			# which are tokens ([LichRegister], DuelScreen._cards_in_play).
			# Public: every card it counts is on the table.
			"lich_cards": mini(LichRegister.cards_in_play(g, seat), SgProtocol.MAX_CARDS)})
		# The PHASED-OUT permanents lie on the table too (Pack 8, CR 702.26):
		# public, and rows of their own for the two phasing flags.
		var visible: Array = p.battlefield + p.graveyard + p.exile + p.ante + p.phased_out
		for card in p.hand:
			if m._visible(pid, card): visible.append(card)
		# The library's top card when this seat may see it (Pack 10 —
		# Temporal Aperture; SgPracticeMatch._library_top_seen): its row
		# carries `castable` and its free payment row like a hand card's.
		if not p.library.is_empty() and m._visible(pid, p.library.back()):
			visible.append(p.library.back())
		for card: CardInstance in visible:
			var row := {"id": m._handle(pid, card), "flags": {}, "abilities": [], "castable": false}
			var open_modes: Array = []
			for key in FLAGS:
				row.flags[key] = (0 if key in COUNTED_FLAGS else false) if card.face_down and card.zone != Mtg.Zone.BATTLEFIELD else card.get(key)
			if card.phased_out and card.phase_hold >= 0:
				var holder := g.find_instance(card.phase_hold)
				if m._visible(pid, holder): result.phase_holds.append([row.id, m._handle(pid, holder)])
			# Where this seat may cast from (Pack 8): its hand, an exiled card
			# it may play — a Three Wishes card face down to everyone else —
			# and the top of its graveyard under Bösium Strip, the engine's
			# own permissions, as MtgGame.playable_cards reads them; Pack 10
			# E5, its graveyard under Yawgmoth's Will (a land there stays
			# uncastable: lands are played) and the library top Temporal
			# Aperture names.
			if (card.zone == Mtg.Zone.HAND and card.owner_id == pid) or g.can_play_from_exile(pid, card) \
					or g.can_cast_from_graveyard(pid, card) or g.can_play_from_zone(pid, card):
				# Something to AIM AT too (2026-10-04): `castable` is the
				# referee's "the cast would be accepted", read by the
				# program's `prepare.casts`; a hand Aura with no creature on
				# the table keeps its row and its cost, never the flag. A
				# spell with MODES or payment rows is castable when one of
				# them is ([method SgDuelActions.open_modes]).
				# Pack 9: the rows are the engine's (MtgGame.payment_rows) —
				# a buyback row, a row a permanent grants (Dream Halls,
				# Aluren) — so a plain spell under Dream Halls has two.
				var rowed := card.data.is_modal() or g.payment_rows(pid, card).size() > 1
				open_modes = SgDuelActions.open_modes(g, pid, card) if rowed else []
				row.castable = g.cast_timing_refusal(pid, card).is_empty() \
					and (not open_modes.is_empty() if rowed
						else SgPayment.affordable(g, pid, card, true) and SgDuelActions.spell_aimed(g, pid, card, 0, -1))
				# THE 1997 DAMAGE STEPS ADMIT THEIR OWN EFFECTS ONLY (whole-game
				# campaign 2026-10-07): under the fifth rules the damage-
				# prevention step opens whenever damage is pending and a hand
				# holds a card, and a Lightning Bolt was `castable` — and so a
				# response — in it, holding a network seat at every damage
				# step. The engine's own announcement check says what the step
				# admits (MtgGame.spell_announce_refusal; a spell with modes
				# or rows asked it already, through its open modes).
				if row.castable and not rowed and window_open:
					row.castable = g.spell_announce_refusal(pid, card, 0, 0).is_empty()
				# A FAST EFFECT is anything castable now although a sorcery
				# could not be (Pack 8): an instant, FLASH, the Mirage flash
				# rider or a Winding Canyons grant — the engine's own
				# question, the one the local screen asks (DuelScreen
				# ._fast_spells). It asked `is_type(INSTANT)` until then, so a
				# networked King Cheetah never held a window.
				if g.casts_at_instant_speed(pid, card):
					# FLOATING is the printed row only, as the local screen's
					# _has_affordable_fast_effect asks it: a free ALTERNATIVE
					# row (Fireblast's two Mountains) would otherwise stop
					# every Done and auto-pass of the duel. RESPOND weighs
					# every row, like the local _payable_now.
					result.floating = result.floating or (SgPayment.affordable(g, pid, card, false, false)
						and (row.castable or not window_open))
					result.respond = result.respond or row.castable
					# A spell waited for in this step (Festival in the other
					# seat's upkeep, [member CardData.hold_step]) holds the
					# standing orders too, as it does at the local table
					# (DuelScreen._has_one_step_effect, issue #56).
					result.floating = result.floating or (row.castable and g.stack.is_empty()
						and card.data.hold_step == g.current_step())
			# A face-down card this seat may LOOK at (Three Wishes) offers its
			# actions to that seat; every other face-down card offers none.
			var hidden := card.face_down and not (card.zone == Mtg.Zone.EXILE and card.exile_visible_to == pid)
			for option in ([] if hidden else SgDuelActions.options(card, pid, g)):
				var cost: ManaCost = card.data.cost if option.kind == "spell" else ManaCost.new()
				if option.kind == "ability": cost = card.cur_activated_abilities[option.index].cost
				var budget := 0
				if option.x:
					var key := card.data.card_name if option.kind == "spell" else "%d/%d" % [card.id, option.index]
					if not budgets.has(key): budgets[key] = SgPayment.budget(g, pid, card, option.kind, option.index, sources)
					budget = budgets[key]
				row.abilities.append({"kind": option.kind, "index": option.index, "cost": str(cost), "budget": budget})
				# THE OPEN MODES (2026-10-04): after a spell's own row — its
				# printed cost, always first, read by every board — one row
				# per mode or payment row the seat could cast now, `index`
				# the mode and `cost` that row's mana. The referee's
				# `usable_modes` is read off them; nothing else changes.
				if option.kind == "spell":
					for mode: int in open_modes:
						var mode_budget := 0
						if option.x:
							var mode_key := "%s/mode%d" % [card.data.card_name, mode]
							if not budgets.has(mode_key):
								budgets[mode_key] = SgPayment.budget(g, pid, card, "spell", 0, sources, 1, mode)
							mode_budget = budgets[mode_key]
						row.abilities.append({"kind": "spell", "index": mode,
							"cost": str(SgDuelActions.row_cost(g, pid, card, mode)), "budget": mode_budget})
				# An ABILITY OPTION is one the engine would take now — its
				# once-a-turn limit, timing, bans, a tapped or sick {T}
				# source, a target and the mana are all asked before it is
				# offered (SgDuelActions.ability_refusal, 2026-10-04). It
				# asked `_ability_usable`, the timing and the mana here, and
				# a Knight of Valor's used once-a-turn ability held every
				# window of the opponent's turn open for an MCP program.
				#
				# ...AND NO RESPONSE WHERE IT WOULD DO NOTHING (issue #56,
				# MtgGame.activation_idle): a Crimson Hellkite with no mana
				# for X = 1 held every window. It stays on offer.
				if option.kind == "ability" and not g.activation_idle(pid, card, int(option.index)):
					result.respond = true
					# AN ABILITY THAT WORKS FROM THE HAND (Pack 10 — cycling)
					# holds the standing orders only with its cost FLOATING,
					# the local screen's rule for its fast effects
					# (DuelScreen._has_affordable_fast_effect): a cycling card
					# beside two untapped lands is a response every window
					# offers (`respond`), not one the seat has prepared.
					if card.zone != Mtg.Zone.HAND or _floated(g, pid, card, int(option.index)):
						result.floating = true
			result.cards.append(row)
			# Nothing about a phased-out permanent attacks or blocks (702.26b).
			if card.phased_out: continue
			if card.zone == Mtg.Zone.BATTLEFIELD and card.controller_id == pid:
				if CombatState.attack_illegality(g, card, 1 - pid).is_empty(): result.attackable.append(row.id)
			if card.zone == Mtg.Zone.BATTLEFIELD and card.controller_id == 1 - g.active_player and g.block_chooser() == pid:
				var legal: Array = []
				for attacker_id in g.combat.attackers:
					var attacker := g.find_instance(attacker_id)
					# The VIEWER, not the defender: Melee hands the declaration to
					# the attacker, and a blocking tax (Hipparion, Awesome Presence)
					# is a mana question mana in a hand can answer. Rule 8 — this
					# seat may not be told what the other one holds; its own seat
					# reads its own hand exactly as the rules-exact check does.
					if attacker != null and CombatState.block_illegality(g, card, attacker, card.controller_id, true, pid).is_empty():
						legal.append(m._handle(pid, attacker))
				if not legal.is_empty():
					result.blockable.append([row.id, legal])
					tax_blockers.append([card, row.id])
	block_taxes(m, pid, tax_blockers, result)
	attack_companions(m, pid, result)
	companions(m, pid, result)
	special_rows(m, pid, result)
	special_response(m, pid, result)
	for item in g.stack:
		var card := item.card
		# A source can have left for a private zone while its ability remains.
		# Give that chain item only its already-public name, not a hidden-zone card.
		var face: Dictionary = m._cards(pid, [card])[0] if m._visible(pid, card) else {}
		var refs: Array = []
		if not item.target_held:
			for target in item.targets:
				var ref := target_reference(m, pid, target)
				if not ref.is_empty(): refs.append(ref)
		result.chain.append({"id": object_handle(m, pid, "ability", item.id), "kind": item.kind,
			"face": face, "refs": refs})
	for packet in g.damage_pending:
		result.packets.append({"id": object_handle(m, pid, "damage", packet.id),
			"source": m._handle(pid, packet.source) if m._visible(pid, packet.source) else "",
			"target": target_reference(m, pid, packet.target), "amount": packet.remaining(), "combat": packet.is_combat})
	for band in g.combat.bands:
		var members: Array = []
		for id in band: members.append(m._handle(pid, g.find_instance(id)))
		result.bands.append(members)
	for id in g.combat.blocks:
		var blocker := g.find_instance(id)
		if blocker == null or blocker.zone != Mtg.Zone.BATTLEFIELD: continue
		var linked := false
		for attacker in [g.combat.blocks[id]] + g.combat.extra_blocks.get(id, []):
			var card := g.find_instance(attacker)
			if card == null or card.zone != Mtg.Zone.BATTLEFIELD or not g.combat.attackers.has(attacker): continue
			result.blocks.append([m._handle(pid, blocker), m._handle(pid, card)])
			linked = true
		# Empty destination means "still blocking, no remaining attacker".
		# Preserve that public status without a link to a private/ceased object.
		if not linked: result.blocks.append([m._handle(pid, blocker), ""])
	for id in g.combat.blocked_attackers:
		var card := g.find_instance(id)
		if card != null: result.blocked.append(m._handle(pid, card))
	# WHO THE OPEN REGENERATION WINDOW IS ABOUT. The bool alone says a
	# window is open; the doomed creatures are the question it asks, and
	# they are public — they are standing on a battlefield holding lethal
	# damage. Empty whenever no window is open, so this costs nothing.
	for id in g.regeneration_candidates:
		var card := g.find_instance(id)
		if m._visible(pid, card): result.doomed.append(m._handle(pid, card))
	if g.awaiting_damage_assignment:
		var request := g.damage_assignment_request()
		var assigned: Array = []
		for id in request.assigned:
			var card := g.find_instance(id)
			if card != null: assigned.append([m._handle(pid, card), int(request.assigned[id])])
		# The division's AMOUNT and its TARGETS are public — the source's
		# power and the creatures blocking or blocked, all of them already
		# on the board — so the watching seat's own board can paint the
		# groups the assigner has answered. The per-target "lethal" hint
		# stays private, in `damage_request`, for the assigner alone.
		var targets: Array = []
		for id: int in request.targets:
			var target := g.find_instance(id)
			if target != null: targets.append(m._handle(pid, target))
		result.assignment = {"source": m._handle(pid, request.source), "assigner": int(request.assigner),
			"amount": int(request.amount), "targets": targets,
			"trample": bool(request.trample), "assigned": assigned,
			"special": String(request.get("special", "")), "normal_assigner": int(request.get("normal_assigner", request.assigner)),
			"free_order": bool(request.get("free_order", false))}
	if not view.announcement.is_empty():
		for slot in view.announcement.slots:
			for target in slot.targets:
				result.targets.append({"token": target.id, "ref": target_reference(m, pid, m.actions._targets[target.id])})
		var d := m.actions.draft
		result.draft = {"card": m._handle(pid, d.card), "kind": d.kind, "index": d.index, "x": d.x, "mode": d.mode,
			"reachable": m.actions.payment_reachable()}
		# Protocol 34: the seat's floating mana its cast paid by hand has
		# not been given yet (issue #24) — its mana panel shows these.
		if m.actions.holds_aside(pid):
			result.draft.aside = SgDuelActions.aside_counts(m.game.players[pid].mana_pool)
	return result


## Is hand ability [param index] of [param card] paid for by [param pid]'s
## FLOATING pool now — and does it cost mana at all (a free cycling, two
## Fluctuators' {0}, prepares nothing, as the local screen judges it)?
static func _floated(g: MtgGame, pid: int, card: CardInstance, index: int) -> bool:
	var due := g.ability_payment(pid, card, index, 0)
	if ManaPlanner.cost_is_free(due.cost) and int(due.extra) <= 0:
		return false
	return SgPayment.can_pay_now(g, pid, due, "ability")


## Has [param card] something to be cast at now? A modal spell is left to
## its modes ([method SgDuelActions.open_modes]); any other asks
## [method SgDuelActions.spell_aimed] — with [param pid], at any X that
## seat could pay for (Detonate's "mana value X"), else at X = 0.
static func has_aim(g: MtgGame, card: CardInstance, pid := -1) -> bool:
	if card.data.is_modal(): return true
	return SgDuelActions.spell_aimed(g, pid, card, 0, -1)
