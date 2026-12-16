extends RefCounted
const F := preload("res://cards/sets/fem/_rules.gd")

static func configure(c: CardData) -> bool:
	match c.card_name:
		"Rysorian Badger":
			var spec := TargetSpec.new(TargetSpec.Kind.CREATURE_IN_ANY_GRAVEYARD, "target creature card in defending player's graveyard").with_source_filter(_defending_graveyard)
			c.triggered(TriggeredAbility.new(Mtg.EventType.UNBLOCKED_ATTACKER, _badger, "You may exile up to two targets, gain life and assign no combat damage this turn.", F._self_enter).targeting_up_to(spec, 2, _largest_first))
		"Timmerian Fiends":
			# TOKENS take part as the printed text has it (campaign
			# 2026-11-27; they were refused until then) — see [method _fiends].
			var spec := TargetSpec.new(TargetSpec.Kind.PERMANENT, "target artifact", _artifact)
			c.activated(F._ability("{B}{B}{B}", false, F.Action.new(_fiends, "artifact's owner may ante their top card; otherwise exchange ownership and put both cards into their new owners' graveyards", spec)).with_sacrifice_cost())
		_: return false
	return true

static func _defending_graveyard(g: MtgGame, s: CardInstance, i: CardInstance) -> bool:
	return i.owner_id == 1 - int(g.trigger_context(s).get("controller", s.controller_id))
static func _largest_first(g: MtgGame, _s: CardInstance, a: TargetRef, b: TargetRef) -> bool:
	var ia := g.find_instance(a.instance_id)
	var ib := g.find_instance(b.instance_id)
	return ia.cur_power + ia.cur_toughness > ib.cur_power + ib.cur_toughness
static func _badger(g: MtgGame, s: CardInstance, _e: GameEvent) -> void:
	var refs := g.current_targets()
	if refs.is_empty(): return
	var pid := int(g.trigger_context(s).controller)
	if not g.agents[pid].choose_yes_no(g, pid, "Exile the targeted creature cards and gain life instead of assigning combat damage?", g.players[pid].life <= 8): return
	var exiled := 0
	for ref in refs:
		var i := g.find_instance(ref.instance_id)
		g.exile_from_graveyard(i)
		if i.zone == Mtg.Zone.EXILE: exiled += 1
	g.adjust_life(pid, exiled)
	if F._same_trigger_source(g, s) and g.is_present(s): F._no_assignment(g, s, s.id)   # CR 702.26e
static func _artifact(i: CardInstance) -> bool: return i.is_type(Mtg.CardType.ARTIFACT)
## "The owner of target artifact may ante the top card of their library. If
## that player doesn't, exchange ownership of that artifact and Timmerian
## Fiends. Put the artifact card into your graveyard and Timmerian Fiends
## from anywhere into that player's graveyard."
##
## TOKENS. An exchange happens whole or not at all (CR 701.12a), and it
## needs both objects:
##  - an artifact TOKEN has an owner (CR 111.2) and changes it like a card
##    ([method MtgGame.change_token_owner] — nothing is noted for after the
##    duel, a token is no card); put into its new owner's graveyard it
##    ceases to exist (CR 111.7). The Fiends CARD is its old owner's for good.
##  - a TOKEN COPY of the Fiends was sacrificed for the cost and has ceased
##    to exist: nothing can be exchanged with it, so nothing is. The
##    artifact is still put into a graveyard — its owner's, where "your
##    graveyard" sends a card that is not yours (CR 400.3).
static func _fiends(g: MtgGame, s: CardInstance, _pid: int, t: TargetRef, _x: int) -> void:
	var artifact := g.find_instance(t.instance_id)
	if artifact == null: return
	var their_owner := artifact.owner_id
	if not g.players[their_owner].library.is_empty() and g.agents[their_owner].choose_yes_no(g, their_owner, "Ante the top card of your library to keep %s?" % g.name_for(artifact, their_owner), true):
		g.ante_top_of_library(their_owner)
		return
	var our_owner := s.owner_id
	g.begin_simultaneous()
	if not s.is_token:
		if artifact.is_token: g.change_token_owner(artifact, our_owner)
		else: g.change_owner(artifact, our_owner)
		g.change_owner(s, their_owner)
	# CR 400.3 redirects any wrong-owner graveyard instruction to the
	# actual owner's graveyard, including a stolen Fiends' exchange.
	g.card_to_graveyard_from_anywhere(artifact)
	if not s.is_token: g.card_to_graveyard_from_anywhere(s)
	g.end_simultaneous()
