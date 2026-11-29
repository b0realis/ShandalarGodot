extends CardScript
## Illusionary Mask — {2} — Artifact — (2ed, rare)
## Oracle: {X}: You may choose a creature card in your hand whose mana cost
##         could be paid by some amount of, or all of, the mana you spent on
##         {X}. If you do, you may cast that card face down as a 2/2
##         creature spell without paying its mana cost. If the creature that
##         spell becomes as it resolves has not been turned face up and
##         would assign or deal damage, be dealt damage, or become tapped,
##         instead it's turned face up and assigns or deals damage, is dealt
##         damage, or becomes tapped. Activate only as a sorcery.
##
## Implementation: real FACE-DOWN permanents (CardInstance.face_down) — a
## 2/2 colourless creature with no name, no other types and no abilities
## until something turns it up. MtgGame turns it face up the moment it
## would assign or deal damage, be dealt damage or become tapped, which is
## exactly the printed replacement: in combat before the step's damage is
## divided (`_combat_damage_step`), so it assigns as itself; and on EVERY
## tap — an effect's (`tap_permanent`), attacking, a {T} cost, a mana
## ability, a regeneration shield (`_turn_face_up_quietly`). Until the bug
## hunt of 2026-10-21 only an effect's tap and a landing packet did: a
## masked Shivan Dragon attacked as the 2/2, and a masked blocker
## assigned 2.
##
## In a duel NOT played for ante the nine ante cards cannot be cast (the
## owner's ruling of 2026-10-21, [method MtgGame.not_for_ante_refusal]),
## and the Mask casts what it hides: with Ante off it offers no ante card
## (the owner's ruling of 2026-11-10). Effects that PUT a card into play
## without casting it are not bound by that.
##
## "Activate only as a sorcery" is the full sorcery-timing test (CR 307.1,
## via CR 117.1a): the source controller's own turn, a MAIN phase, and an
## empty stack. Pinning it to MAIN1 instead would both allow the
## opponent's precombat main and forbid your own second main.
##
## SIMPLIFIED (docs/simplified-cards.md, "Illusionary Mask"): the creature
## goes straight onto the battlefield face down rather than being cast as a
## face-down spell — so Counterspell or Remove Soul, which could counter a
## face-down creature SPELL, get no say. (WHICH creature is masked is the
## controller's own optional choice, asked on resolution.) Left 2026-09-07: a face-down spell on the
## stack is an engine mechanic, not a prompt, and the owner's ruling of
## that day asks for the simple thing that reuses what exists.
##
## THE COLOUR CHECK (campaign 2026-11-27; until then any creature of mana
## value <= X was offered, and five colourless mana masked a Serra Angel):
## "whose mana cost could be paid by some amount of, or all of, the mana
## you spent on {X}". Each activation quietly records the mana that paid it
## ([member ActivatedAbility.record_mana_spent]) and the resolution offers
## only the creatures that mana could pay for (`could_pay`,
## engine/x_payment.gd). Nobody is asked X colour questions: the BILL for
## the X asks for the colours of the dearest creature in hand the payer can
## meet ([method _wanted_shapes]) — `{W}{W}` and three more for an X of 5
## with a Serra Angel — so the auto-tap and the computer tap the right
## lands. A player who means another creature floats its mana first: mana
## that already covers the X is spent as floated.

## "Activate only as a sorcery" (CR 307.1): your turn, a main phase,
## nothing on the stack. Returns "" when that holds, a refusal otherwise.
static func _sorcery_speed(game: MtgGame, source: CardInstance) -> String:
	if game.active_player != source.controller_id \
			or not Mtg.is_main_step(game.current_step()) \
			or not game.stack.is_empty():
		return "activate only as a sorcery"
	return ""


func build() -> CardData:
	return CardData.new("Illusionary Mask", "{2}", Mtg.CardType.ARTIFACT) \
		.activated(_ability()) \
		.oracle("{X}: You may choose a creature card in your hand whose mana cost could be paid by some amount of, or all of, the mana you spent on {X}. If you do, you may cast that card face down as a 2/2 creature spell without paying its mana cost. If the creature that spell becomes as it resolves has not been turned face up and would assign or deal damage, be dealt damage, or become tapped, instead it's turned face up and assigns or deals damage, is dealt damage, or becomes tapped. Activate only as a sorcery.")


static func _ability() -> ActivatedAbility:
	var ability := ActivatedAbility.new("{X}", false, [MaskEffect.new()],
		"{X}: You may choose a creature card in your hand whose mana cost could be paid by some amount of, or all of, the mana you spent on {X}. If you do, put it onto the battlefield face down as a 2/2. Activate only as a sorcery.") \
		.only_if(_sorcery_speed)
	ability.record_mana_spent = true
	ability.x_payment_shapes = _wanted_shapes
	return ability


## The mana costs the X would best be paid as: the creature cards in the
## payer's own hand that an X of [param x_value] could cover and the duel
## lets them cast, dearest first (hand order among equals).
static func _wanted_shapes(game: MtgGame, pid: int, _source: CardInstance, x_value: int) -> Array:
	var out: Array = []
	for card in game.players[pid].hand:
		if not card.data.is_creature() or card.data.cost.mana_value() > x_value \
				or card.data.cost.colored.is_empty() \
				or game.not_for_ante_refusal(card) != "":
			continue
		# A stable insertion (Array.sort_custom is not): the same hand names
		# the same shape when the bill is planned and when it is paid.
		var at := out.size()
		while at > 0 and (out[at - 1] as ManaCost).mana_value() < card.data.cost.mana_value():
			at -= 1
		out.insert(at, card.data.cost)
	return out


class MaskEffect extends EffectBase:
	func resolve(game: MtgGame, _source: CardInstance, controller: int,
			_target: TargetRef, x_value: int = 0) -> void:
		var candidates: Array[CardInstance] = []
		# ANTE CARDS WITH ANTE OFF (the owner's ruling of 2026-11-10, gap
		# review r6-3): the Mask CASTS the creature it hides, and an ante
		# card "can't be cast" in a duel not played for ante
		# ([method MtgGame.not_for_ante_refusal]) — so a Tempest Efreet or
		# Timmerian Fiends is not offered. Where that leaves nothing to
		# hide, the reason goes to the controller alone (a private line;
		# the table reads only that nothing was hidden): the hand is theirs
		# to know.
		var refused := ""
		# The mana THIS activation's {X} was paid with (its own record).
		var spent: Dictionary = game.cost_paid("_mana_spent", {})
		for card in game.players[controller].hand:
			# Mana value <= X as well as the colours: a tax on the activation
			# is mana spent, but not mana spent on {X}.
			if card.data.is_creature() and card.data.cost.mana_value() <= x_value \
					and preload("res://engine/x_payment.gd").could_pay(game, controller, spent, card.data.cost):
				var why := game.not_for_ante_refusal(card)
				if why != "":
					if refused == "":
						refused = why
					continue
				candidates.append(card)
		if candidates.is_empty():
			if refused != "":
				game.log_line("Illusionary Mask finds nothing to hide — %s" % refused,
					null, "", controller, "Illusionary Mask finds nothing to hide")
			else:
				game.log_line("Illusionary Mask finds nothing to hide")
			return
		candidates.sort_custom(MaskEffect._pricier_first)
		# "You MAY choose": an OPTIONAL ask, and nothing chosen masks nothing.
		# It was a forced pick until the bug hunt of 2026-10-21 — a seat that
		# answered nothing had the dearest creature masked for it. The
		# question names no refused card: its prompt can reach the table
		# (a "decided for" line, a network seat waiting on it).
		var chosen := game.agents[controller].choose_card(game, controller,
			candidates, "Put a creature onto the battlefield face down", true)
		if chosen == null:
			game.log_line("Illusionary Mask: nothing is masked")
			return
		if not candidates.has(chosen):
			chosen = candidates[0]
		game.put_from_hand_face_down(chosen, controller)

	static func _pricier_first(a: CardInstance, b: CardInstance) -> bool:
		return a.data.cost.mana_value() > b.data.cost.mana_value()

	func describe() -> String:
		return "puts a masked creature onto the battlefield as a 2/2"
