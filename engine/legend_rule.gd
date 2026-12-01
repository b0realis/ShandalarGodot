class_name LegendRule
extends RefCounted
## THE MODERN LEGEND RULE (CR 704.5j) — [member RulesOptions.modern_legend_rule],
## a switch of its own (player report and the owner's word of 2026-11-30:
## *"When playing a second Tolarian Academy the game does not let you
## choose which one to keep"* — *"keep [the rules] as is but let's
## implement a new modern legend rule on/off switch in Options that lets
## you pick which one"*). Off under every preset: the 1997 rule stays the
## default ([method MtgGame._newest_duplicate_legend]).
##
## *"If a player controls two or more legendary permanents with the same
## name, that player chooses one of them, and the rest are put into their
## owners' graveyards."* So, as a state-based action
## ([method MtgGame.check_state_based_actions], its slow pass):
## - per CONTROLLER — each player may have one of their own; the
##   opponent's copy is no duplicate;
## - the controller CHOOSES, a CARD question "Keep which <name>?" listing
##   the copies best first, its hint the computer's pick ([method value]);
## - the rest are put into the graveyard together, not destroyed (no
##   regeneration), and the log says so without the 1997 word "buried";
## - every name with duplicates is asked in the same check, and nothing
##   goes before every question is answered;
## - a face-down permanent has no name (CR 708.2) and a phased-out one is
##   treated as though it does not exist (CR 702.26b): neither counts.
##
## A HUMAN SEAT'S QUESTION IS HELD where the check is made: inside a
## resolution by the pre-flight (a second legend cast, a Clone arriving as
## a copy), at the end of a land play and as a player would receive
## priority by [method RegenerationHold.hold_sweep]. A check made anywhere
## else (a turn-based action's own sweep — a legend phasing in, a masked
## legend turned face up by a tap) answers with the hint and puts it on
## the unanswered ledger, as every unheld question does.
##
## No state of its own: the question wears the legends' name outside a
## resolution (the answer is parked under it on the seat's mailbox, and
## [method RegenerationHold.settle] drops what the real check did not take).

## The question, with the legends' name.
const PROMPT := "Keep which %s?"
const _HEAD := "Keep which "

## The weights of [method value]: an Aura or Equipment of its controller's
## outweighs everything else (a card spent on it); then the body (live
## power and toughness, so +1/+1 and -1/-1 counters and pumps count), the
## other counters, being in combat, being able to attack or tap this turn,
## being untapped; marked damage counts against it.
const ATTACHED := 40
const BODY := 3
const COUNTER := 5
const IN_COMBAT := 10
const UNTAPPED := 8
const READY := 6
const DAMAGE := 2


## Is [param choice] this rule's question?
static func is_question(choice: PlayerChoice) -> bool:
	if choice == null or choice.kind != PlayerChoice.Kind.CARD \
			or not choice.prompt.begins_with(_HEAD) or not choice.prompt.ends_with("?"):
		return false
	var name := choice.prompt.substr(_HEAD.length(), choice.prompt.length() - _HEAD.length() - 1)
	if choice.candidates.size() < 2:
		return false
	for inst in choice.candidates:
		if inst.data.card_name != name:
			return false
	return true


## The duplicates the rule acts on now: each player's legendary permanents
## sharing a name, two or more of them — `{"pid", "name", "members"}`, the
## active player's first, then in battlefield order. Read off the state-based
## index ([member MtgGame._sba_watch], legends included), so a board with no
## legend pays nothing; empty while the switch is off.
static func groups(game: MtgGame) -> Array:
	var out: Array = []
	if not game.rules.modern_legend_rule:
		return out
	game.all_battlefield()   # the index is rebuilt with the battlefield cache
	var keyed := {}
	var order: Array[String] = []
	for inst in game._sba_watch:
		if inst.zone != Mtg.Zone.BATTLEFIELD or inst.face_down or inst.phased_out \
				or (inst.cur_supertypes & Mtg.Supertype.LEGENDARY) == 0:
			continue
		var key := "%d|%s" % [inst.controller_id, inst.data.card_name]
		if not keyed.has(key):
			keyed[key] = []
			order.append(key)
		(keyed[key] as Array).append(inst)
	for active_first in [true, false]:
		for key in order:
			var members: Array = keyed[key]
			if members.size() < 2:
				continue
			var pid: int = (members[0] as CardInstance).controller_id
			if (pid == game.active_player) != active_first:
				continue
			out.append({"pid": pid, "name": (members[0] as CardInstance).data.card_name,
				"members": members})
	return out


## The names whose question the rule would put to a seat that wants to be
## asked right now — [method RegenerationHold.hold_sweep]'s cheap gate. Empty
## on nearly every board.
static func asked_names(game: MtgGame) -> Array[String]:
	var out: Array[String] = []
	if not game.interactive_choices or game.is_probing() or not game.rules.modern_legend_rule:
		return out
	for group in groups(game):
		var pid: int = group["pid"]
		if pid >= 0 and pid < game.agents.size() and game.agents[pid].wants_to_be_asked() \
				and not out.has(String(group["name"])) and not twins(game, group["members"]):
			out.append(String(group["name"]))
	return out


## What [param inst] is worth to its controller as the one to keep: public
## state only (fair play) — what is attached to it and whose, its body and
## counters, combat, summoning sickness, tapped, damage. Copies of one name
## differ in nothing else.
static func value(game: MtgGame, inst: CardInstance) -> int:
	var score := 0
	for id in inst.attachments:
		var other := game.find_instance(int(id))
		if other == null or other.zone != Mtg.Zone.BATTLEFIELD:
			continue
		score += ATTACHED if other.controller_id == inst.controller_id else -ATTACHED
	var creature := inst.is_creature()
	for kind in inst.counters:
		if creature and (kind == "+1/+1" or kind == "-1/-1"):
			continue   # read through the live power and toughness below
		score += COUNTER * int(inst.counters[kind])
	if creature:
		score += BODY * (inst.cur_power + inst.cur_toughness)
		if not inst.summoning_sick or inst.has_keyword(Mtg.Keyword.HASTE):
			score += READY
		if game.combat.attackers.has(inst.id) or game.combat.blocks.has(inst.id):
			score += IN_COMBAT
		score -= DAMAGE * inst.damage
	if not inst.tapped:
		score += UNTAPPED
	return score


## TWINS (smoothness campaign 2026-12-01): do [param members] differ in
## nothing a player could care about? A second untapped Karakas beside the
## first was a question with two identical answers. Copies are twins when
## they agree on all that [method value] reads and on every other mark one
## copy can carry and the other not — tapped, counters, damage, whether a
## creature is ready, in combat, its live body, keywords, colors, types and
## protection, shields, a skipped untap, uses of its abilities, its owner and
## any control-changing effect, being a token or a copy — and neither has
## anything attached or is attached to anything. A face-down copy has no
## name and is never a member. A seat that wants to be asked keeps the first
## of [method ranked] (the older) without the question; the computer's seat
## is asked as before.
static func twins(game: MtgGame, members: Array) -> bool:
	if members.size() < 2:
		return false
	var first := _twin_marks(game, members[0])
	if first.is_empty():
		return false
	for i in range(1, members.size()):
		if _twin_marks(game, members[i]) != first:
			return false
	return true


## What [method twins] compares; empty when [param inst] has something
## attached or is attached (never a twin).
static func _twin_marks(game: MtgGame, inst: CardInstance) -> Array:
	if not inst.attachments.is_empty() or inst.attached_to >= 0:
		return []
	var creature := inst.is_creature()
	var sickness := creature or _animates_itself(inst)   # CR 302.6
	return [inst.tapped, inst.damage, inst.counters, inst.owner_id, inst.controller_id,
		inst.controlled_via, inst.control_upkeep_mark, inst.is_token, inst.is_copy,
		inst.printed_data.card_name if inst.printed_data != null else "",
		creature, sickness and (not inst.summoning_sick or inst.has_keyword(Mtg.Keyword.HASTE)),
		creature and (game.combat.attackers.has(inst.id) or game.combat.blocks.has(inst.id)),
		inst.cur_power, inst.cur_toughness, inst.cur_keywords, inst.cur_colors,
		inst.cur_types, inst.cur_subtypes, inst.cur_protection, inst.cur_abilities_silenced,
		inst.regeneration_shields, inst.prevention, inst.destruction_shields,
		inst.skip_next_untap, inst.skip_untaps, inst.skip_untap_for, inst.phase_hold,
		inst.cant_attack_next_turn, inst.must_attack_this_turn, inst.ability_uses,
		inst.memory, inst.exile_instead_of_dying]


## Can [param inst] make itself a creature (Mishra's Factory's shape)? Then
## its summoning sickness matters while it is not one yet.
static func _animates_itself(inst: CardInstance) -> bool:
	for ability in inst.cur_activated_abilities:
		for effect in ability.effects:
			if effect is AnimateSelfEffect:
				return true
	return false


## [param members], the one worth most first ([method value]); a tie keeps
## battlefield order, the older first.
static func ranked(game: MtgGame, members: Array) -> Array[CardInstance]:
	var rows: Array = []
	for i in members.size():
		rows.append([value(game, members[i]), i, members[i]])
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		return int(a[0]) > int(b[0]) if int(a[0]) != int(b[0]) else int(a[1]) < int(b[1]))
	var out: Array[CardInstance] = []
	for row in rows:
		out.append(row[2])
	return out


## THE STATE-BASED ACTION. True when something went to the graveyard.
## Every duplicate's controller is asked first, then every one not kept
## leaves at once, as one state-based action (CR 704.3).
static func apply(game: MtgGame) -> bool:
	var found := groups(game)
	if found.is_empty():
		return false
	var losers: Array[CardInstance] = []
	var keepers: Array[String] = []
	for group in found:
		var pid: int = group["pid"]
		var name := String(group["name"])
		var candidates := ranked(game, group["members"])
		var kept: CardInstance = candidates[0]
		if pid >= 0 and pid < game.agents.size() \
				and not (game.agents[pid].wants_to_be_asked() and twins(game, candidates)):
			# Outside a resolution the question wears the legends' name: a
			# held sweep parks the answer under it ([RegenerationHold]).
			var outer_turn := game._turn_source
			if game.current_resolution_source() == "":
				game._turn_source = name
			var picked := game.agents[pid].choose_card(game, pid, candidates,
				PROMPT % name, false, false, true)
			game._turn_source = outer_turn
			if picked != null and candidates.has(picked):
				kept = picked
		for inst in candidates:
			if inst != kept:
				losers.append(inst)
				keepers.append(game.players[pid].player_name)
	game._rec(game, &"_departure_batch")
	game._departure_batch = game._death_listener_snapshot()
	game._hold_departures()
	for i in losers.size():
		var loser := losers[i]
		if loser.zone != Mtg.Zone.BATTLEFIELD:
			continue
		game.log_line("%s is put into the graveyard — the legend rule (%s keeps one)" % [
			loser.data.card_name, keepers[i]], loser)
		game._move_to_graveyard(loser, true)
	game._release_departures()
	game._departure_batch = []
	return true


## A copy of [param original] entering under [param controller] — a Clone,
## a Vesuvan Doppelganger's arrival — would be a second legend of a name
## that player already controls: under the modern rule the copy is no loss
## at once, but the player then keeps only one of the two. The arrival
## question offers such a shape last and says so
## ([method MtgGame._apply_enters_as_copy]).
static func copy_keeps_one(game: MtgGame, original: CardInstance, controller: int) -> bool:
	if not game.rules.modern_legend_rule or original == null \
			or original.zone != Mtg.Zone.BATTLEFIELD:
		return false
	var values := game.copiable_data(original)
	if values == null or values.card_name == "" \
			or (values.supertypes & Mtg.Supertype.LEGENDARY) == 0:
		return false
	for inst in game.all_battlefield():
		if inst.controller_id == controller and not inst.face_down \
				and (inst.cur_supertypes & Mtg.Supertype.LEGENDARY) != 0 \
				and inst.data.card_name == values.card_name:
			return true
	return false


## The words a "Keep which ...?" line adds to a copy's name, so copies of
## one name can be told apart in the list (DuelScreen.choice_card_lines,
## and so the network table): tapped or untapped, its counters, what is
## attached to it. " (untapped)", " (tapped, 2 +1/+1, enchanted)".
static func state_note(card: CardInstance) -> String:
	var parts: Array[String] = ["tapped" if card.tapped else "untapped"]
	var kinds: Array = card.counters.keys()
	kinds.sort()
	for kind in kinds:
		var count := int(card.counters[kind])
		if count > 0:
			parts.append("%d %s" % [count, String(kind)])
	if not card.attachments.is_empty():
		parts.append("enchanted" if card.attachments.size() == 1 else "%d attached" % card.attachments.size())
	return " (%s)" % ", ".join(parts)
