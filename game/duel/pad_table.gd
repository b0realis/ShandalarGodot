class_name PadTable
extends RefCounted
## THE DUEL ANSWERS THE CONTROLLER: what on the table is an answer to what is
## asked now ([PadControls], THE POINTER GOES WHERE THE QUESTION IS). `[QoL]`,
## campaign 2026-12-30, two players' reports: *"having the controller
## automatically jump to 'target players only' or 'target creatures only' or
## even 'target opponent only' would be great … so that you don't have to
## cycle through a ton of targets"*.
##
## The answer is read, never guessed: a card answers when the table would
## light it for this very question ([method DuelScreen._highlight_for]), a
## player when a click on the register would be taken, a pile when it holds a
## legal card. So the pad stops nowhere the click would be refused, at a
## local table and at SGManalink's alike.
##
##   - A TARGET, A DISCARD, THE DIVISION OF DAMAGE: the D-pad stops at the
##     answers and at the bar's buttons, nowhere else ([method only]);
##   - THE ATTACK, THE BLOCK, THE PAYMENT: the answers first, then the rest —
##     one looks at the other side before attacking it;
##   - with nothing asked, or a window over the table, this says nothing.
##
## Which answer comes first ([method order]): for a spell that harms, the
## opponent and theirs; for one that helps, you and yours — by the computer
## player's own reading ([method AiPlayer.harms]); a creature that must attack
## before one that may; then from left to right; and once under way, the one
## nearest to where the pointer is.
##
## Static; the two words it remembers are the screen's
## ([member DuelScreen.pad_asked_last], [member DuelScreen.pad_family]).


## What is asked now, as a word that changes when the pointer should go on;
## "" for nothing. A target or a discard picked is no new question: the
## pointer stays on it, so A takes it back, and the next one is one press of
## the D-pad away. An attacker goes over to the combat, a land tapped is
## spent: on to the next.
static func question(s: DuelScreen) -> String:
	if s.game == null or s.game.game_over or s._thinking or s._hotseat_passing or covered(s):
		return ""
	match s.mode:
		DuelScreen.Mode.TARGETING:
			if s._pending_card == null or s._pending_slot >= s._pending_slots.size():
				return ""
			return "aim:%d:%d:%d" % [s._pending_card.id, s._pending_slot, s._grave_open_pile]
		DuelScreen.Mode.ATTACKERS:
			return "attack:%d:%d" % [s._selected_attackers.size(), s._band_candidate]
		DuelScreen.Mode.BLOCKERS:
			var blocks := 0
			for id in s._block_map:
				blocks += (s._block_map[id] as Array).size()
			return "block:%d:%d" % [s._selected_blocker, blocks]
		DuelScreen.Mode.DISCARD:
			return "discard"
		DuelScreen.Mode.DAMAGE:
			return "damage"
		DuelScreen.Mode.PAYING:
			var tapped := 0
			for inst in s.game.players[s._pending_pid].battlefield:
				tapped += int(inst.tapped)
			# A color given from the pool is spent like a tapped land.
			tapped += s.game.players[s._pending_pid].mana_pool.total()
			for color in DuelScreen.POOL_ROWS:
				tapped += 1000 * s.game.players[s._pending_pid].mana_pool.aside_of(color)
			return "pay:%d:%d" % [s._pending_card.id if s._pending_card != null else -1, tapped]
	return ""


## Whether a window has the table's buttons: its own answers are the pad's
## then ([method PadControls.opened]). A pile opened to aim at one of its
## cards is part of the table.
static func covered(s: DuelScreen) -> bool:
	if s.graveyard_is_open():
		if s.mode != DuelScreen.Mode.TARGETING or s._window_over_table():
			return true
	elif s._modal_open():
		return true
	return s._dialogs_open() or s._question_holds_duel()


static func only(s: DuelScreen) -> bool:
	return s.mode in [DuelScreen.Mode.TARGETING, DuelScreen.Mode.DISCARD, DuelScreen.Mode.DAMAGE]


## What [param control] is to the question: a [enum PadControls.Ask], by its
## number (the tools parse this without the autoloads).
const NO := 0
const BESIDE := 1
const TAKEN := 2
const ANSWER := 3


static func ask(s: DuelScreen, control: Control) -> int:
	if control in [s._pass_button, s._cancel_button, s._skip_button]:
		return BESIDE
	if s.graveyard_is_open() and s._grave_view != null and s._grave_view.is_ancestor_of(control) \
			and _face(control) == null:
		return BESIDE       # its Done, its shelves' arrows
	if control.has_meta(&"pool"):
		return ANSWER    # lit only while a click on it gives mana
	var pid := _at(s._life_buttons, control)
	if pid >= 0:
		return _player(s, pid)
	pid = maxi(_at(s._grave_icons, control), _at(s._exile_icons, control))
	if pid >= 0:
		return ANSWER if not s.graveyard_is_open() and s._pile_holds_a_target(pid) else NO
	if control is DamageMarker:
		return _lit(s, (control as DamageMarker)._highlight) if s.mode == DuelScreen.Mode.TARGETING else NO
	var card := _face(control)
	if card == null or card.instance == null:
		return NO
	if card.has_meta(&"chain_ability_id"):
		for item in s.game.stack:
			if item.id == int(card.get_meta(&"chain_ability_id")) and s._chain_names_ability(item):
				return _lit(s, s._ability_highlight(item))
	return _card(s, card.instance)


## The card [param control] shows, or null. A pile's row ([CardPile]: piled
## lands, the hand window) is a button with the card's picture inside it.
static func _face(control: Control) -> MiniCard:
	if control is MiniCard:
		return control as MiniCard
	if control is Button and control.get_parent() is CardPile:
		for child in control.get_children():
			if child is MiniCard:
				return child as MiniCard
	return null


## Where [param control] stands in [param list], -1 for nowhere: a typed list
## will not be asked for a control of another kind.
static func _at(list: Array, control: Control) -> int:
	for i in list.size():
		if list[i] == control:
			return i
	return -1


static func _player(s: DuelScreen, pid: int) -> int:
	match s.mode:
		DuelScreen.Mode.TARGETING:
			for chosen in s._pending_groups[s._pending_slot]:
				if chosen.is_player and chosen.player_id == pid:
					return ANSWER if _divides(s) else TAKEN
			return ANSWER if s._player_is_targetable(pid) else NO
		DuelScreen.Mode.DAMAGE:
			if pid == s._damage_player_seat() and s._damage_candidates().has(MtgGame.DAMAGE_TO_PLAYER):
				return ANSWER
	return NO


static func _card(s: DuelScreen, inst: CardInstance) -> int:
	match s.mode:
		DuelScreen.Mode.TARGETING, DuelScreen.Mode.ATTACKERS:
			return _lit(s, s._highlight_for(inst))
		DuelScreen.Mode.BLOCKERS:
			return _block(s, inst)
		DuelScreen.Mode.DISCARD:
			if inst.zone != Mtg.Zone.HAND or inst.owner_id != s.game.active_player:
				return NO
			return ANSWER if s._discard_picks.size() < s.game.discard_count \
				and not s._discard_picks.has(inst.id) else TAKEN
		DuelScreen.Mode.DAMAGE:
			if s._damage_candidates().has(inst.id):
				return ANSWER
			return TAKEN if int(s._damage_picks.get(inst.id, 0)) > 0 else NO
		DuelScreen.Mode.PAYING:
			if s._highlight_for(inst) == MiniCard.Highlight.OPTIONAL:
				return ANSWER
			if inst.owner_id == s._pending_pid and s._hand_mana(inst):
				return TAKEN    # reached, never gone to: it is given up for the mana
			return TAKEN if inst.tapped and s._takeback_on() \
				and s._takeback.sources(s._pending_pid).has(inst.id) else NO
	return NO


## THE BLOCK is not lit on the table: whose turn it is to be picked is only in
## the prompt ("Choose blockers", "Block which attacker?").
static func _block(s: DuelScreen, inst: CardInstance) -> int:
	var defender := s.game.opponent_of(s.game.active_player)
	if s._selected_blocker == -1:
		if inst.controller_id != defender or not inst.is_creature() or inst.zone != Mtg.Zone.BATTLEFIELD:
			return NO
		if s._block_map.has(inst.id):
			return TAKEN
		return ANSWER if s._cannot_block_anything(inst) == "" else NO
	if inst.id == s._selected_blocker:
		return TAKEN
	if not s.game.combat.attackers.has(inst.id):
		return NO
	var blocker := s.game.find_instance(s._selected_blocker)
	if blocker == null or (s._block_map.get(s._selected_blocker, []) as Array).has(inst.id):
		return NO
	return ANSWER if s._block_refusal(blocker, inst, defender) == "" else NO


static func _lit(s: DuelScreen, highlight: int) -> int:
	match highlight:
		MiniCard.Highlight.TARGET_LEGAL, MiniCard.Highlight.OPTIONAL, MiniCard.Highlight.MANDATORY:
			return ANSWER
		MiniCard.Highlight.TARGET_CHOSEN:
			return ANSWER if _divides(s) else TAKEN
		MiniCard.Highlight.COMMITTED:
			return TAKEN
	return NO


static func _divides(s: DuelScreen) -> bool:
	return s._pending_slot < s._pending_slots.size() and int(s._pending_slots[s._pending_slot]["divided"]) > 0


## [param answers], the best first (the class doc), with the pointer at
## [param from].
static func order(s: DuelScreen, answers: Array, from: Vector2) -> Array:
	var family := question(s).get_slice(":", 0)
	var under_way := s.pad_family == family
	s.pad_family = family
	var wanted := -1
	if s.mode == DuelScreen.Mode.TARGETING:
		wanted = s.game.opponent_of(s._pending_pid) if harms(s) else s._pending_pid
	var keys := {}
	for control: Control in answers:
		var at := (control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)).get_center()
		keys[control] = [_rank(s, control, wanted),
			at.distance_to(from) if under_way else at.x + at.y * 0.001]
	var out := answers.duplicate()
	out.sort_custom(func(a: Control, b: Control) -> bool: return keys[a] < keys[b])
	return out


static func _rank(s: DuelScreen, control: Control, wanted: int) -> int:
	if control.has_meta(&"pool"):
		return -1    # mana that is there already, before a card to tap
	var face := _face(control)
	if s.mode == DuelScreen.Mode.PAYING and face != null:
		# What the bill needs first, and a land before a creature that taps.
		var inst := face.instance
		return (0 if not s._payment_pick(inst).is_empty() else 2) + (0 if inst.is_land() else 1)
	if s.mode == DuelScreen.Mode.ATTACKERS and face != null:
		return 0 if s._highlight_for(face.instance) == MiniCard.Highlight.MANDATORY else 1
	if wanted < 0:
		return 0
	var pid := _at(s._life_buttons, control)
	if pid >= 0:
		return 0 if pid == wanted else 3
	pid = maxi(_at(s._grave_icons, control), _at(s._exile_icons, control))
	if pid < 0 and face != null:
		var inst := face.instance
		pid = inst.controller_id if inst.zone in [Mtg.Zone.BATTLEFIELD, Mtg.Zone.STACK] else inst.owner_id
	return 1 if pid < 0 or pid == wanted else 2


## Whether what is being aimed harms its target: the slot's own effect; at a
## networked table, whose slots name none, the card's.
static func harms(s: DuelScreen) -> bool:
	var data := s._pending_card.data
	var effect: Variant = s._pending_slots[s._pending_slot].get("effect")
	if not effect is EffectBase and not data.is_aura():
		var effects: Array = data.spell_effects
		if s._pending_ability_index >= 0:
			var abilities := s._pending_card.cur_activated_abilities
			effects = abilities[s._pending_ability_index].effects if s._pending_ability_index < abilities.size() else []
		var aimed := effects.filter(func(e: EffectBase) -> bool:
			return e.target_spec != null and e.target_spec.is_supplied_by_caster())
		if s._pending_slot >= aimed.size():
			return true
		effect = aimed[s._pending_slot]
	return AiPlayer.harms(data, effect as EffectBase)


## After a redraw: the pad is told when something new is asked, or nothing
## any more. Nothing at all while the mouse has the pointer.
static func tell(s: DuelScreen) -> void:
	var layer := s.get_node_or_null(^"/root/PadControls")
	if layer == null or not layer.is_awake():
		s.pad_asked_last = ""
		s.pad_family = ""
		return
	if s._thinking or covered(s):
		return
	var now := question(s)
	if now == s.pad_asked_last:
		return
	s.pad_asked_last = now
	if now == "":
		s.pad_family = ""
		layer.answered(s)
	else:
		layer.asked(s)
