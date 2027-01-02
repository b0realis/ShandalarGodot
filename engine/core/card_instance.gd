class_name CardInstance
extends RefCounted
## One physical copy of a card inside one game: its zone, its battlefield
## state (tapped, damage, attachments...), and its CURRENT characteristics
## after continuous effects.
##
## CardInstance is deliberately a passive data object: all rules logic lives
## in MtgGame, which is the only mutator. This keeps the engine auditable —
## to know everything that can change game state, read mtg_game.gd.
##
## Current vs printed characteristics:
## [member data] holds what is printed; [member cur_power],
## [member cur_toughness] and [member cur_keywords] hold the live values
## after the continuous-effects pipeline (ContinuousEffects.recalculate)
## has applied static abilities and until-end-of-turn effects. UI and rules
## checks must ALWAYS read the cur_* fields, never data.power etc.

## True for TOKENS (Rukh Egg's bird, The Hive's wasps). A token that
## leaves the battlefield ceases to exist (CR 704.5e) — MtgGame drops it
## instead of putting it in a graveyard — and nothing may return it.
var is_token: bool = false

## Unique per-game id, assigned by MtgGame at instantiation. Stable for the
## whole game; TargetRef and the UI layer refer to instances by this id.
var id: int = -1

## The card definition this object currently uses (shared, immutable).
## For a COPY (Clone, Copy Artifact, Vesuvan Doppelganger) this points at
## the copied card's definition — everything downstream (name, P/T,
## abilities, statics) then just works, because the whole engine reads
## [member data] for printed values. [member printed_data] remembers what
## the card really is, and leaving the battlefield restores it (CR 707.2).
var data: CardData

## What is actually printed on this card. Set once at creation; only ever
## differs from [member data] while this object is a copy.
var printed_data: CardData

## True for a COPY OF A SPELL on the stack (Fork, Chain Lightning's
## rider). It is not a card: when it finishes resolving it ceases to
## exist instead of going to a graveyard (CR 707.10a / 608.2m).
var is_copy: bool = false

## Player id (0/1) who owns the card (whose deck it started in).
var owner_id: int = 0

## Player id currently controlling it. Changed by MtgGame.change_control
## (Control Magic, Old Man of the Sea's leash, Disharmony's until-EOT
## borrow) and reset to the owner when the object leaves the battlefield
## (CR 110.2).
var controller_id: int = 0

## Which Mtg.Zone the card is in right now. Only MtgGame moves cards.
## Leaving the HAND wipes the hand-scoped state below (CR 400.7: the card
## that leaves is a new object, and "that card" of a rider on its stay in
## the hand no longer exists).
var zone: int = Mtg.Zone.LIBRARY:
	set(value):
		if zone == Mtg.Zone.HAND and value != Mtg.Zone.HAND:
			hand_lock_turn = -1
			revealed_in_hand = false
		# A SPELL IS A NEW OBJECT (CR 400.7; issue #41): what the card was
		# when it was last on the table — an aura's +2/+1, an animation, a
		# painted colour — is not what it is on the stack. Not reset on
		# leaving the table: `cur_*` is then what it last was there.
		if value == Mtg.Zone.STACK and zone != Mtg.Zone.STACK:
			zone = value
			reset_characteristics()
			return
		zone = value

# ------------------------------------------------------ hand-only state --

## "Until your next turn, you play with that card revealed in your hand
## and can't play it" (Firestorm Phoenix): the turn number on which the
## card was locked, or -1 when it may be played. MtgGame refuses
## cast_spell/play_land while it is set and lifts it as its owner's next
## turn begins (MtgGame._end_turn).
var hand_lock_turn: int = -1

## The card is PUBLIC while in the hand (the rider above): the duel screen
## may show it to the opponent and the AI may read it.
var revealed_in_hand: bool = false

# ------------------------------------------------ battlefield-only state --

## Tapped/untapped.
var tapped: bool = false

## Monotonic continuity markers for "for as long as" effects. An untap or
## control change breaks a duration even if the old state is restored before
## resolution. Updated and journaled by MtgGame, never reset on a new turn.
## PHASING OUT breaks them too (CR 702.26f: "for as long as" effects that
## track a permanent end when it phases out): [method
## MtgGame.phase_simultaneously] bumps [member untap_sequence] — so every
## "for as long as it remains tapped" stamp ends — and [member
## phase_sequence], the marker for the durations that track nothing but the
## permanent itself ("for as long as it remains on the battlefield",
## Stromgald Spy).
var untap_sequence: int = 0
var control_sequence: int = 0
var phase_sequence: int = 0

## Damage marked this turn (cleared at cleanup, CR 514.2).
var damage: int = 0

## True until its controller has begun a turn with it (summoning sickness,
## CR 302.6). Cleared by MtgGame during the untap step. Haste bypasses it.
var summoning_sick: bool = false

## ECHO'S CLOCK (CR 702.30a, Pack 10 E1): its controller's
## [member MtgPlayer.upkeeps_begun] at the moment this permanent came under
## that controller's control — written (journaled) by MtgGame's two doors,
## `_put_on_battlefield` and `_set_controller`, and read by
## [method MtgGame.came_under_control_since_last_upkeep]. -1 = no such
## moment on record (a permanent a Test hands position placed, or one off
## the battlefield): never "came under your control since …".
var control_upkeep_mark: int = -1

## CONTROL LEASH: the instance id of the permanent whose presence (and,
## when [member leash_needs_tapped] is set, whose tapped state) sustains
## this permanent's change of control — Old Man of the Sea, Rubinia
## Soulsinger, Aladdin, Preacher. -1 = this permanent's control isn't
## leashed. MtgGame checks the leash as a state-based action and hands
## the permanent back the moment the condition fails.
var controlled_via: int = -1
var leash_needs_tapped: bool = false

## The other half of Old Man of the Sea's leash: "...and that creature's
## power remains less than or equal to this creature's power". A CONTINUING
## condition, not a one-off check at activation, so it lives here beside
## [member leash_needs_tapped] and is tested by the same state-based
## action — Giant Growth on the stolen creature hands it straight back.
var leash_power_capped: bool = false

## For auras: the id of the permanent this is attached to (-1 = none).
var attached_to: int = -1

## Ids of auras (later: equipment) attached to this permanent.
var attachments: Array[int] = []

## THE LAYER TIMESTAMP (CR 613.7b): the moment this permanent entered the
## battlefield, taken from the same clock [member ContinuousEffects._timestamp]
## gives every floating effect. 0 while the object is anywhere else.
##
## It is what lets a static's continuous effect be compared with a floating
## one inside a layer. Only layer 6 asks so far — a Flight granting flying
## against a Radjan Spirit taking it away, where CR 613.7 gives the later
## effect the last word — and everything else still settles its layer by
## construction or by battlefield order, which is the same order this
## number counts in.
var layer_timestamp: int = 0

## CR 613.7e — "An Aura, Equipment, or Fortification receives a new
## timestamp each time it becomes attached to an object": that timestamp,
## from the same clock, or -1 while this permanent has had none since it
## entered (campaign 2026-12-10). A licid that becomes an Aura ([method
## MtgGame.become_licid_aura]), an Aura moved to another object ([method
## MtgGame.move_aura] — Enchantment Alteration, Kudzu, Crown of the Ages)
## and an enchantment that becomes an Aura attached to a creature ([method
## MtgGame.become_aura], Necromancy) are stamped here. It is a LAYER-ORDER
## timestamp only ([method order_timestamp]): [member layer_timestamp]
## stays the object's identity — control rows, cost records, Animate
## Dead's raise all key on it — and does not move. Cleared with the rest of
## the battlefield state.
var attachment_timestamp: int = -1


## The timestamp the CR 613 layer passes order this permanent's static
## effects by (CR 613.7a, 613.7e): its newest attachment's, else its
## entry's.
func order_timestamp() -> int:
	return attachment_timestamp if attachment_timestamp >= 0 else layer_timestamp

## Distinguish successive graveyard objects of the same physical card
## (CR 400.7). A delayed exile must not follow a Regrowth and rediscard.
var graveyard_entry: int = 0
## Each real entry to exile creates a new object, including re-exiling a
## card after it returned to a hand or graveyard.
var exile_entry: int = 0
## Permission is attached to this exile incarnation, not to ownership.
var exile_visible_to := -1
var exile_playable_by: int = -1
## -1 = no time limit; otherwise expire as that player's next upkeep begins.
var exile_play_until_upkeep_of: int = -1

## Counters on this permanent, kind -> count ("+1/+1", "-1/-1", ...).
## The continuous pipeline applies any counter whose NAME parses as a P/T
## delta in CR 613 layer 7d — after the base-P/T setters (so a Nightmare's
## own ability cannot wipe them) and before the layer-7c anthems and the
## statics that READ power (Meekstone). Counters vanish when the card
## leaves the battlefield (CR 121.2).
var counters: Dictionary = {}

## Instance ids of sources that dealt damage to this creature THIS TURN
## (Sengir Vampire's bookkeeping). Cleared at cleanup; snapshotted into
## the DIES event before battlefield state wipes.
var damaged_by_this_turn: Array[int] = []

## The same ledger with AMOUNTS: source instance id -> total damage that
## source has dealt to this permanent this turn. `damaged_by_this_turn`
## answers "who bit me" (Sengir Vampire, Giant Shark); this answers "how
## much did THAT source deal to ME", which is what Blazing Effigy's
## *"3 plus the amount of damage dealt to this creature this turn by other
## sources named Blazing Effigy"* is a question about. Kept beside the list
## rather than replacing it because the two are asked separately and the
## list is the cheap one. Cleared and snapshotted with it.
var damage_from_this_turn: Dictionary = {}
## Source id AND battlefield incarnation; a returned Vampire is a new
## object and must not claim damage dealt by its previous incarnation.
var damage_origins_this_turn: Dictionary = {}
## The damage MARKED on it right now, per source incarnation
## ("source id:timestamp" -> amount) — unlike the two ledgers above this
## one is wiped whenever the marked damage is (regeneration, Pyramids,
## cleanup), because "lethal damage dealt by a single source is marked on
## it" (Ogre Enforcer, MtgGame.lethal_damage_spared) asks about MARKED
## damage, not damage dealt this turn.
var marked_damage_by_source: Dictionary = {}

## Regeneration shields built up this turn (CR 701.15): each one replaces
## the next destruction with tap + clear damage + leave combat. Created by
## RegenerateEffect, consumed by MtgGame.destroy, expired at cleanup.
var regeneration_shields: int = 0
var regenerations_this_turn := 0
## What rides on a shield, by shield index (a plain shield has no entry);
## the creature's controller chooses which shield a destruction uses
## (CR 616.1, [method MtgGame.destroy]) and only that one's rider applies.
## {beneficiary, controller}: Soldevi Sentry's delayed draw.
## {rider, label[, wanted]}: a "regenerates this way" rider (Matopi Golem,
## Debt of Loyalty, Skeleton Scavengers) — `rider` is the id its delayed
## trigger answers to (the REGENERATED event carries the used entry as
## "shield"), `label` what the choice shows, `wanted` that the default
## answer prefers it.
var regeneration_draws: Dictionary = {}
## Which card's spell or ability raised each shield, by shield index like
## [member regeneration_draws]: its name, or "" for a face-down source
## (campaign 2026-12-15, `Show invisible effects` — [EffectNotes] reads it;
## no rule does). Written only by [method MtgGame.add_regeneration_shield],
## so a shield with no entry is one nothing resolving raised — a
## permanent's own standing rule (Clergy of the Holy Nimbus), which no
## effect card is drawn for.
var regeneration_sources: Dictionary = {}

## "This creature can't be regenerated this turn" (Hurr Jackal,
## Whippoorwill). MtgGame.destroy ignores every shield while this is set;
## cleared at cleanup with the shields themselves.
var regeneration_banned_this_turn: bool = false

## ATTACK COSTS (CR 508.1g): "can't attack unless its controller pays {3}"
## (Brainwash), "can't attack unless you sacrifice two Islands"
## (Leviathan). Each entry is a Dictionary
## {"desc": String, "can_pay": Callable(game, pid) -> bool,
##  "pay": Callable(game, pid) -> void} — or, where the cost sacrifices
## permanents the player names, {"sacrifices": int, "candidates":
## Callable(game, pid) -> Array[CardInstance], "prompt": String} in place of
## "pay" (GitHub issue #53, MtgGame.attack_sacrifice_slots).
## MtgGame.declare_attackers checks every declared attacker's costs BEFORE
## paying any of them, so a
## declaration it has to refuse leaves nothing spent. Set by statics each
## recalculation, exactly like cur_cant_attack.
var cur_attack_costs: Array[Dictionary] = []
## Declaration-wide restrictions/costs. These are live derived values,
## not card-name checks: copies and removed abilities use the same rules.
var cur_attacks_alone := false
var cur_min_attack_group := 1
var cur_min_block_group := 1
## Pack 10 E6 — PREDICATE COMPANIONS (CR 508.1c / 509.1b): "This creature
## can't attack unless a creature with greater power also attacks" and its
## block twin (Okk). Each entry {desc: String, filter: Callable(holder:
## CardInstance, other: CardInstance) -> bool}: the declaration must hold
## ANOTHER attacking (blocking) creature the filter accepts, judged on the
## characteristics as they are when it is declared. Added by
## CombatState.attack_companion / block_companion each recalculation.
var cur_attack_companion: Array[Dictionary] = []
var cur_block_companion: Array[Dictionary] = []
## Zero means unlimited; a restriction, so it takes precedence over Lure.
var cur_max_blockers := 0
var cur_attack_land_sacrifices := 0
var cur_block_power_tax_threshold := 0
var cur_block_power_tax := 0
var cur_blocked_by_tax := 0
## LIFE TO BLOCK THIS CREATURE (CR 509.1d, 119.4): "nonblue creatures can't
## block creatures you control unless their controller pays 1 life for each
## blocking creature they control" (Heat Wave). One entry per imposing
## effect, {source: int (its permanent's id), life: int, filter:
## Callable(blocker) -> bool (which blockers owe it), desc: String}, added
## through CombatState.add_block_life_tax by a static each recalculation.
## A blocker owes each SOURCE once, however many of its creatures it blocks
## (CombatState.block_life_owed); the defender pays as blockers are declared.
var cur_blocked_by_life_taxes: Array[Dictionary] = []
## "If a creature you control attacks, this creature also attacks if able"
## (Ekundu Cyclops) — a CONDITIONAL attack requirement (CR 508.1d), enforced
## by the declaration check. Set by a static each recalculation
## (CombatState.attacks_with_others), so a silenced creature has none.
var cur_attacks_if_others_attack := false
## Pack 9 E4 — the PREDICATE form of the conditional attack requirement
## above (CR 508.1d): "if a creature with a magnet counter on it attacks,
## all creatures with magnet counters on them attack if able" (Magnetic
## Web). One entry per imposing effect, {source: int (the permanent's id),
## desc: String (the condition, for the refusal), condition:
## Callable(game: MtgGame, declared: Array) -> bool — `declared` is the
## Array of CardInstances in the declaration being checked}, added by
## CombatState.add_attack_requirement from a static each recalculation.
## While a condition holds for a declaration, this creature must be in it
## if able; engine/core/combat_declaration.gd enforces it.
var cur_attack_requirements: Array[Dictionary] = []

## Derived land-mana replacement choices, collected by continuous effects.
var cur_land_mana_replacements: Array[int] = []
## Pack 10 E8 — "... instead of any other type AND AMOUNT" (Contamination):
## {replacement colour: the amount that colour's variant is fixed at},
## written beside [member cur_land_mana_replacements] by
## ManaAbility.replace_land_mana; empty = every amount as the ability makes.
var cur_land_mana_fixed: Dictionary = {}
## "... mana of the chosen color instead of any other COLOR" (Hall of
## Gemstone): colours-only recolours of this land's mana, written by
## ManaAbility.recolor_land_mana (rules campaign 2026-12-09). Derived.
var cur_land_mana_recolors: Array[int] = []
## The land the defending player must control for this creature to attack,
## when a GRANTED clause bans it ("can't attack unless defending player
## controls an Island" — Veiled Serpent): the refusal names it, as it
## names a printed clause's (CombatState.attack_illegality). Derived, set
## beside [member cur_cant_attack]; "" = none.
var cur_cant_attack_needs_land := ""
var cur_wind_untap_replacement := false

## "For each 1 damage that would be dealt to this creature, if it has a
## <kind> counter on it, remove one and prevent that 1 damage" (Rock
## Hydra). A REPLACEMENT and one of the three METERED gates: it eats
## counters point for point and lets the rest of the event through, and
## since 2026-09-11 the creature's controller orders it against the others
## (CR 616.1, MtgGame._creature_damage_gates). "" = none;
## the value is the counter kind, so the same field would serve any
## counter-eating armour. Set by a static each recalculation.
var damage_eats_counters: String = ""

## "ALL damage that would be dealt this turn by this source is dealt to
## <player> instead" (Reverberation) — a replacement on the SOURCE rather
## than on a victim. It used to be applied before anything about the
## target; since 2026-09-11 it is a candidate among the victim's own
## effects on both branches and CR 616.1 orders it with them
## (MtgGame._damage_gates, _creature_damage_gates).
## -1 = none. Cleared at cleanup and by a zone change.
var damage_all_redirect_to: int = -1

## DESTRUCTION SHIELDS: "the next time this permanent would be destroyed
## this turn, remove all damage marked on it instead" (Pyramids). A
## replacement effect like regeneration (CR 614/701.15) but WITHOUT
## regeneration's tap and remove-from-combat, which is why it is its own
## counter — a land the Pyramids saved is not tapped. Consumed one per
## destruction, checked before the regeneration shields; cleared at cleanup.
var destruction_shields: int = 0

## "Damage that would be dealt to that creature this turn can't be
## prevented or dealt instead to another permanent or player"
## (Whippoorwill). Read by MtgGame._land_damage_impl, which then skips
## every prevention and redirection gate — protection included, since
## CR 702.16e makes protection prevent the damage. Cleared at cleanup.
var damage_unpreventable_this_turn: bool = false

## Damage-prevention pool for THIS TURN (Healing Salve, Samite Healer):
## incoming damage consumes it point for point. Cleared at cleanup.
var prevention: int = 0
## Individually metered shields whose actual prevention has a later
## consequence (Sacred Boon). Receipts survive cleanup until collected.
var tracked_prevention: Array[Dictionary] = []

## THE CARD THE SHIELD CAME FROM — the definition of whatever last filled
## [member prevention]: the Healing Salve, the Samite Healer, the creature
## itself for a Rock Hydra's `{R}`. The table draws it behind the creature
## the way an aura is drawn, for the turn the pool lasts (`[QoL]`,
## 2026-09-07: *"Cast Healing Salve on a creature should be like an aura
## (mini card behind a creature), just last only one turn … so the player
## knows that creature has Healing Salve on it"*). The engine reads
## nothing off it; an instant is in the graveyard by the time anyone
## looks, which is why the definition is kept and not the instance. Set
## by every writer of the pool, left alone while damage drains the pool
## (the table hides it at 0), cleared with the pool at cleanup.
var prevention_source: CardData = null

## BLOCK HISTORY: creatures this permanent BLOCKED this turn, as
## {attacker instance id: the controller it had when the block happened}.
## The whole Glyph cycle reads it ("target creature that target Wall
## blocked this turn"; "the player who controlled that creature the last
## time it became blocked by that Wall"). Cleared at cleanup with the rest
## of the per-turn bookkeeping.
var blocked_ids_this_turn: Dictionary = {}

## "It blocks each attacking creature this turn if able" (Blaze of Glory).
## While set, declare_blockers refuses a declaration that leaves this
## creature out of a block it could legally make — EACH of them, since the
## same card also sets [member extra_blocks_this_turn] to -1 and the
## engine's blocks became one-to-many on 2026-09-02. Cleared at cleanup.
var must_block_this_turn: bool = false

## Pack 9 E4 — "that creature blocks this turn if able" (Provoke): unlike
## [member must_block_this_turn] it asks for ONE block, against any
## attacker it can legally block without a cost (CR 509.1c-d). Set through
## MtgGame.require_block_this_turn (journaled), cleared at cleanup and by
## a zone change. [member cur_must_block] is the static "blocks each
## combat if able" twin.
var must_block_this_turn_any: bool = false

## Pack 9 E4 — "this creature blocks each combat if able" (Watchdog; every
## creature under Invasion Plans). A static's live value
## (CombatState.blocks_each_combat), rebuilt each recalculation, read by
## CombatDeclaration.must_block_error (the engine's refusal) and
## repair_blocks (the AI's declaration).
var cur_must_block: bool = false

## PHASED OUT (CR 702.26b): still on the battlefield in the rules sense,
## but "treated as though it doesn't exist" — MtgGame keeps it out of the
## battlefield arrays, so no query, static, trigger or state-based action
## sees it, and TargetSpec refuses it. It keeps `zone == BATTLEFIELD`, so a
## liveness check on a remembered instance asks [method MtgGame.is_present],
## never the zone alone. It sits in the `phased_out` array of the seat that
## controlled it as it phased out — the seat whose untap step brings it back
## (CR 502.1).
var phased_out: bool = false

## It phased out INDIRECTLY, riding with the permanent it is attached to
## (CR 702.26g). Such a permanent never phases in by itself — only along
## with its host (702.26g), and attached to it (702.26i). Cleared as it
## phases in.
var phased_indirectly: bool = false

## The id of the permanent whose "until" holds this one phased out — "phases
## out until this enchantment leaves the battlefield" (Oubliette). -1 = none.
## A held permanent does not phase in during the untap step (CR 610.4a);
## only its holder's release ([method MtgGame.release_phase_hold]) or
## another effect that names phased-out permanents (Time and Tide) brings it
## back, and once it is back by any route the hold is gone, so a later
## release does nothing (610.4a, second sentence).
var phase_hold: int = -1

## "If it would die this turn, exile it instead" (Disintegrate). A
## replacement honoured by MtgGame; cleared at cleanup.
var exile_instead_of_dying: bool = false

## "Exile <this spell>" as part of its own resolution (Recall). Set by the
## resolving effect; MtgGame sends the finished spell to exile instead of
## its owner's graveyard.
var exile_after_resolution: bool = false

## "If a spell cast this way would be put into a graveyard, exile it
## instead" (Bösium Strip): stamped by MtgGame.cast_spell on a spell cast
## through a graveyard permission that says so, honoured wherever the
## spell leaves the stack for a graveyard — resolution, a fizzle, a
## counter (CR 614.1) — and cleared as it does.
var graveyard_exile_spell: bool = false

## "The next time a source of your choice would deal damage to this
## creature this turn, that damage is dealt to <player> instead" (Jade
## Monolith). -1 = no redirection; [member damage_redirects] counts how
## many one-shot redirections are pending. Cleared at cleanup.
var damage_redirect_to: int = -1
var damage_redirects: int = 0
## The instance ids of the sources those redirections were bought against
## — "a source of your choice", one entry per Monolith activation. Empty
## = any source (Personal Incarnation's "the next 1 damage"). Cleared
## with the two above.
var damage_redirect_sources: Array[int] = []
## WHERE each of those redirections sends its damage — one seat per entry
## of [member damage_redirect_sources], index for index (review
## 2026-11-21: two players' Monoliths on one creature used to share the
## one [member damage_redirect_to], and the later activation took both).
## [member damage_redirect_to] stays the newest one, for the readers that
## show a single destination.
var damage_redirect_tos: Array[int] = []


## Book one Jade Monolith redirection: the next damage [param source_id]
## would deal to this creature goes to seat [param to] instead.
func book_damage_redirect(to: int, source_id: int) -> void:
	damage_redirect_to = to
	damage_redirects += 1
	damage_redirect_sources.append(source_id)
	damage_redirect_tos.append(to)


## The seat a redirection booked against [param source_id] sends its damage
## to — the oldest such booking's — or [member damage_redirect_to] when the
## redirections name no source. -1 when none applies.
func damage_redirect_to_for(source_id: int) -> int:
	if damage_redirects <= 0:
		return -1
	var at := damage_redirect_sources.find(source_id)
	if at >= 0 and at < damage_redirect_tos.size():
		return damage_redirect_tos[at]
	if at >= 0 or damage_redirect_sources.is_empty():
		return damage_redirect_to
	return -1


## Spend the redirection [method damage_redirect_to_for] answers with and
## return its seat (-1: none).
func take_damage_redirect(source_id: int) -> int:
	var to := damage_redirect_to_for(source_id)
	if to < 0:
		return -1
	damage_redirects -= 1
	var at := damage_redirect_sources.find(source_id)
	if at >= 0:
		damage_redirect_sources.remove_at(at)
		if at < damage_redirect_tos.size():
			damage_redirect_tos.remove_at(at)
	if damage_redirects <= 0:
		damage_redirect_to = -1
		damage_redirect_sources.clear()
		damage_redirect_tos.clear()
	elif not damage_redirect_tos.is_empty():
		damage_redirect_to = damage_redirect_tos[-1]
	return to


## "The next 1 damage that would be dealt to this creature this turn is
## dealt to its owner instead" (Personal Incarnation) — a METERED redirect,
## one point per activation, the rest of the event still landing here.
## -1 = nobody; [member damage_point_redirects] is the pool of points.
## Cleared at cleanup and when the card leaves the battlefield.
var damage_point_redirect_to: int = -1
var damage_point_redirects: int = 0
## The pool by destination, oldest first: {"to": seat, "points": n} per
## booking (review 2026-11-21 — one seat used to take every booked point).
## [member damage_point_redirects] stays their total and
## [member damage_point_redirect_to] the seat the next point goes to.
var damage_point_redirect_rows: Array[Dictionary] = []
## Individually metered redirects to another battlefield incarnation.
## Each row is {destination, stamp, remaining}; expires at cleanup.
var creature_damage_redirects: Array[Dictionary] = []

## "This creature attacks this turn if able" (Nettling Imp, Siren's Call).
## declare_attackers refuses a declaration that leaves it at home; cleared
## at cleanup.
var must_attack_this_turn: bool = false

## FACE DOWN (Illusionary Mask): a 2/2 colourless creature with no name,
## types beyond Creature, or abilities, until it is turned face up.
var face_down: bool = false

## Whether this creature BLOCKED this turn (set in declare_blockers,
## cleared at cleanup). Lurker's "unless it attacked or blocked this
## turn" reads it alongside attacked_this_turn. NOT "was blocked" — that is
## [member became_blocked_turn].
var blocked_this_turn: bool = false

## The turn this creature last BECAME BLOCKED (CR 509.1h, 509.3c: by
## declared blockers, a blocker re-pointed onto it, or an effect such as
## Dazzling Beauty's), -1 for never; stamped by MtgGame on BECOMES_BLOCKED.
## "If it was blocked this turn" (Fyndhorn Druid) is
## [method MtgGame.was_blocked_this_turn]. A turn number rather than a
## per-turn flag, so nothing has to clear it at cleanup (campaign
## 2026-10-12 b4-2).
var became_blocked_turn := -1

## Increments whenever this object blocks or becomes blocked. Unlike the
## per-turn flag it survives cleanup (Wiitigo's "since your last upkeep").
var block_history_sequence: int = 0

## Whether this creature attacked this turn (set in declare_attackers,
## cleared at its controller's untap). Erg Raiders-style punishments and
## future AI heuristics read this.
var attacked_this_turn: bool = false

## Whether this creature COULD have been declared as an attacker this turn
## — the census MtgGame.declare_attackers takes of the active player's
## creatures as attackers are declared, whether or not any attack (CR
## 508.1a is the only moment a creature can attack, so "creatures that
## couldn't attack" — Season of the Witch — is judged there and nowhere
## else). Cleared with attacked_this_turn.
var could_attack_this_turn: bool = false

## Player ids this permanent DEALT DAMAGE to this turn (Whirling Dervish's
## "if this creature dealt damage to an opponent this turn"; Nicol Bolas
## and Merchant Ship read the same list). Filled by MtgGame.deal_damage,
## cleared at cleanup with the rest of the per-turn bookkeeping.
var damaged_players_this_turn: Array[int] = []

## Card TYPES permanently ADDED while on the battlefield (Ashnod's
## Transmogrant's "that creature becomes an artifact in addition to its
## other types"). Re-applied after every characteristics reset; cleared
## when the card leaves the battlefield.
var added_types: int = 0

## Keywords PERMANENTLY stripped while on the battlefield (Elder Land
## Wurm's "loses defender") — re-removed after every characteristics
## reset; cleared when the card leaves the battlefield.
var removed_keywords: Array[int] = []

## Keywords granted with NO DURATION — "that creature gains flying" with
## nothing after it (Cocoon's hatching), which lasts for as long as the
## creature stays on the battlefield rather than until end of turn. The
## mirror of [member removed_keywords]: re-added after every
## characteristics reset, cleared when the card leaves the battlefield.
## Until-end-of-turn grants do NOT come here — they float in
## ContinuousEffects (PumpEffect's keyword list).
var added_keywords: Array[int] = []

## Protection colours granted PERMANENTLY while on the battlefield
## (Rainbow Knights' "gains protection from a random color permanently").
## OR'd into cur_protection after every characteristics reset; cleared when
## the card leaves the battlefield.
var added_protection: int = 0

## Pack 9 bug pass (h4-4) — WHEN each durationless grant above was made,
## on the layer-6 clock (ContinuousEffects.next_timestamp): {keyword: ts}
## and {colour bit: ts}. A grant is an effect with a timestamp (CR 613.7),
## so one made AFTER a "loses all abilities" (Humility) survives it:
## ContinuousEffects._strip_abilities puts back what is stamped later than
## the strip. An unstamped grant counts as the oldest. Written by
## MtgGame.grant_keyword_permanently / grant_protection_permanently;
## cleared with the grants.
var added_keyword_stamps: Dictionary = {}
var added_protection_stamps: Dictionary = {}

## TEXT CHANGES (CR 613 layer 3) applied to this object indefinitely —
## Magical Hack's basic land types, Sleight of Mind's colour words, Quarum
## Trench Gnomes' mana. Each entry is one of:
##   {"kind": "land_type",  "from": String, "to": String}
##   {"kind": "color_word", "from": int,    "to": int}
##   {"kind": "mana_color", "from": int,    "to": int}
## Re-applied at the END of every characteristics reset (layer 3 runs before
## types, colours, abilities and P/T), cleared when the card leaves the
## battlefield.
## SIMPLIFIED (docs/simplified-cards.md, "text changes"): a text change
## reaches subtypes, landwalk types, protection colours and a land's mana —
## not arbitrary rules text, which this engine does not store as text.
var text_changes: Array[Dictionary] = []

## INDEFINITE colour change (CR 613 layer 5) — the Laces, Alchor's Tomb,
## Aisling Leprechaun, Dream Coat. -1 = this object still has its printed
## colours; otherwise an Mtg.ManaColor bitmask (0 is legal and means
## "colourless"). A Lace aimed at a SPELL sets it while the card is on the
## stack, and the change rides along when the spell resolves into a
## permanent — exactly as printed. It ends when the object changes zones
## off the battlefield (clear_battlefield_state).
var color_override: int = -1
## WHEN [member color_override] was set, on the layer clock every permanent
## and floating effect is stamped from (CR 613.7, [member layer_timestamp]):
## the override is the base colour every recalculation starts from, and
## ContinuousEffects._layer_five applies it again in timestamp order, so a
## Chaoslace cast after a Touch of Darkness or a Celestial Dawn wins and
## one cast before them loses (the bug campaign c12, h3-5). 0 while there
## is no override.
var color_override_ts: int = 0

## An Aura that returned to the battlefield "as a non-Aura enchantment"
## and "loses 'enchant creature'" (Takklemaggot, MtgGame.
## return_aura_unattached): it sits on the battlefield attached to nothing
## and the orphaned-Aura state-based action (CR 704.5m) leaves it alone,
## because [method is_aura] is false. Wiped when it leaves the battlefield
## (CR 400.7) — the printed card is an Aura again.
var lost_enchant: bool = false

## Card-local scratch state for choices a permanent remembers while it is
## on the battlefield ("as this enters, choose a basic land type" —
## Phantasmal Terrain; "choose a colour and an opponent" — Jihad). Cards
## own the keys; the engine only clears the dictionary when the permanent
## leaves the battlefield (CR 400.7).
var memory: Dictionary = {}

## Per-turn activation counts for this permanent's activated abilities
## (ability index -> uses this turn) — Fire Drake's "only once each
## turn". Cleared every cleanup step.
var ability_uses: Dictionary = {}


## The key [member ability_uses] counts the live ability at [param index]
## under — the ABILITY's, not its place in [member cur_activated_abilities]
## (review 2026-11-21): a printed ability keeps its printed position (what
## the index always was while the list is whole), a granted one is keyed by
## its grantor and text, so a grant that ends mid-turn cannot hand its
## count to the ability that slides into its place.
func ability_use_key(index: int) -> Variant:
	if index < 0 or index >= cur_activated_abilities.size():
		return index
	var ability: ActivatedAbility = cur_activated_abilities[index]
	var printed := data.activated_abilities.find(ability)
	if printed >= 0:
		return printed
	return "granted:%d:%s" % [ability.grantor_id, ability.text]


## How often the live ability at [param index] was activated this turn.
func ability_uses_at(index: int) -> int:
	return int(ability_uses.get(ability_use_key(index), 0))

## One-shot "doesn't untap during its controller's NEXT untap step"
## (Barl's Cage) — consumed and cleared by that untap step.
var skip_next_untap: bool = false
## "Your next untap step" fixes the player when the effect resolves;
## changing this creature's controller does not change that player.
var skip_untap_for: Array[int] = []

## "Doesn't untap during its controller's next N untap steps"
## (Telekinesis: two). Decremented by each of those untap steps.
var skip_untaps: int = 0

## "Can't attack during its controller's next turn" (Wall of Dust):
## the NEXT flag is raised when the ban is imposed; the controller's
## untap step shifts it into the THIS flag (checked by attack legality)
## and clears it a turn later.
var cant_attack_next_turn: bool = false
var cant_attack_this_turn: bool = false

# ------------------------------------------- current characteristics --
# Rebuilt from scratch by ContinuousEffects.recalculate() after every
# game-state change. Never write these outside that pipeline.

var cur_power: int = 0
var cur_toughness: int = 0

## LAST KNOWN INFORMATION (CR 608.2h): the live characteristics this object
## had at the moment it LEFT the battlefield. Zone changes reset cur_* to
## printed values, so anything that reads a dead or sacrificed permanent's
## characteristics — Creature Bond's "that creature's toughness", Diamond
## Valley, Life Chisel, "whenever a creature dies" counters, Necropolis of
## Azar's "non-black creature" — must read these instead of cur_* or data.
## [member last_types] is why an animated Mishra's Factory that dies counts
## as a creature dying, and [member last_colors] is why a Deathlaced bear
## does not.
var last_power: int = 0
var last_counters: Dictionary = {}
## Whether it was tapped as it left — an intervening "if" rechecked
## against a departed permanent (Voodoo Doll's "if it's untapped",
## CR 603.4) reads this (2026-10-03).
var last_tapped := false
var last_blocked_this_turn := false
## [member became_blocked_turn] as it left (campaign 2026-10-12 b4-2).
var last_became_blocked_turn := -1
var last_regenerations_this_turn := 0
var last_toughness: int = 0
var last_types: int = 0
var last_colors: int = 0
var last_subtypes: Array[String] = []
## LAST KNOWN INFORMATION for a SPELL that left the stack without resolving
## (CR 608.2h): the colors it had as it left — countered, exiled or put
## into a graveyard from the stack — and the id of the stack object it
## was ([member StackItem.id]), so a reader knows it is describing that
## cast and no other. Written by [method MtgGame._spell_leaves_stack];
## read by "that spell's colors" (Opal Titan).
var last_stack_colors: int = 0
var last_stack_item: int = -1
## Attachment at departure, for simultaneous leaves-the-battlefield triggers.
var last_attached_to: int = -1
## Who controlled it as it left (CR 608.2h): [member controller_id] goes
## home to the owner with the wipe, so a stolen Tablet of Epityr leaving
## with other artifacts reads "you" here (campaign 2026-12-01). -1 until
## it first leaves; meaningful only while it is off the battlefield.
var last_controller_id: int = -1
## Pack 9 E1 — the live KEYWORDS it had as it left (CR 608.2h / 603.10a):
## "whenever a creature with shadow dies" (Dauthi Ghoul) must see granted
## shadow and must not see shadow it had lost, and `cur_keywords` is back
## to the printed list by the time DIES is dispatched. Ask
## [method had_keyword].
var last_keywords: Array[int] = []
## Pack 9 bug pass (h4-1) — the live TRIGGERED abilities it had as it left
## and whether it had lost all its abilities then (Humility, Titania's
## Song, face down), for its OWN leaves/dies triggers: a leaves-the-
## battlefield ability looks back in time (CR 603.10a), and by the time
## MtgGame.dispatch_event offers the departure, [method
## reset_characteristics] has put the printed triggers back and lowered
## the flag. A trigger granted to it (and not removed) is heard too.
var last_triggered_abilities: Array[TriggeredAbility] = []
var last_abilities_silenced := false
## Effects that may deal damage after this incarnation leaves opt in to
## retaining an immutable source snapshot. Old records survive a blink;
## ordinary permanents do not allocate them. Never register these copies
## as live game objects or mutate them after construction.
var capture_departure_source := false
var departed_sources: Dictionary = {}

var cur_keywords: Array[int] = []
## Live COLOURS as an Mtg.ManaColor bitmask (CR 105.2 / 613 layer 5).
## Printed colours come from the mana cost; the Laces, Dream Coat and
## friends replace them. Rules code and card filters ask the INSTANCE
## (inst.cur_colors / inst.has_color), never data.color_mask().
var cur_colors: int = 0
## Live TYPE mask and subtypes — animation effects (Mishra's Factory)
## add to these until end of turn. Rules code asks the INSTANCE
## (is_creature()/has_subtype()), never data, for battlefield objects.
var cur_types: int = 0
## Live supertypes: snow can be granted/removed without changing land types
## or BASIC status. Snow-Covered basics remain unlimited in decks.
var cur_supertypes: int = 0
var cur_subtypes: Array[String] = []
## Live ACTIVATED ABILITIES. Reset to the printed list every
## recalculation; statics may APPEND granted abilities (Zombie Master
## hands "{B}: Regenerate this permanent" to every other Zombie).
## MtgGame.activate_ability reads THIS list, never data.activated_abilities.
var cur_activated_abilities: Array[ActivatedAbility] = []

## Live TRIGGERED ABILITIES. Reset to the printed list every
## recalculation; statics may APPEND granted abilities (Energy Flux hands
## "At the beginning of your upkeep, sacrifice this artifact unless you
## pay {2}" to every artifact). MtgGame.dispatch_event reads THIS list,
## never data.triggered_abilities, so a granted trigger belongs to the
## permanent that carries it — its controller controls the trigger, and
## a silencer (Titania's Song) takes it away with the printed ones. A
## static that grants triggers declares their event types
## (StaticAbility.granting_triggers) so the dispatcher's index knows to
## look.
var cur_triggered_abilities: Array[TriggeredAbility] = []

## Live MANA ABILITIES. Reset to the printed list every recalculation;
## statics that change what a land IS (Evil Presence, Phantasmal Terrain,
## Blood Moon, Conversion) replace it wholesale, which is what makes an
## "enchanted land is a Swamp" actually tap for {B}. MtgGame.tap_for_mana
## reads THIS list, never data.mana_abilities.
var cur_mana_abilities: Array[ManaAbility] = []

## Live protection mask (CR 702.16). Rebuilt every recalculation from the
## printed value plus [member added_protection] (Rainbow Knights' permanent
## grant) plus whatever the Wards and other statics add.
var cur_protection: int = 0
## The protection each WARD-STYLE Aura grants this permanent, as
## {aura instance id: colour mask} ([method CardData.grants_host_protection]
## — "This effect doesn't remove this Aura"), and what `cur_protection`
## was before they were merged in: the grants of every OTHER source.
## Derived, rebuilt every recalculation. The aura-vs-protection
## state-based action reads them through [method protection_apart_from].
var cur_aura_protection: Dictionary = {}
var cur_protection_unwarded: int = 0
## Live landwalk types — statics can grant these (Goblin King, Burrowing).
var cur_landwalk: Array[String] = []
## Live RAMPAGE N (CR 702.23). Printed on Legends' creatures, but also
## GRANTED — by a static that changes every upkeep (Gabriel Angelfire) and
## as an until-end-of-turn floating effect (Rapid Fire). Combat reads this,
## never data.rampage (CONTRIBUTING.md rule 5).
var cur_rampage: int = 0

## The three PRINTED BLOCK RESTRICTIONS, live. Juggernaut's "can't be
## blocked by Walls", Ironclaw Orcs' "can't block creatures with power 2 or
## greater", Amrou Kithkin's "can't be blocked by creatures with power 3 or
## greater". These were the last combat characteristics CombatState still
## read off `data`, which meant a permanent put onto the battlefield FACE
## DOWN — a nameless 2/2 with no abilities at all, CR 708.2 — kept
## announcing them. Rebuilt from the printed values every recalculation,
## and cleared with everything else by the face-down branch below.
var cur_cant_be_blocked_by: Array[String] = []
var cur_cant_block_power_ge: int = 0
var cur_cant_block_power_ge_toughness := false
var cur_min_blockers: int = 1
var cur_cant_block_filter: Callable = Callable()
var cur_cant_be_blocked_by_power_ge: int = 0

## HOW MANY ADDITIONAL ATTACKERS THIS CREATURE MAY BLOCK, beyond the one
## every blocker may block (CR 509.1b). 0 for almost everything; -1 means
## ANY NUMBER.
##
## Two sources, and they are different in kind, which is why there are two
## fields. This one is the PRINTED permission — Two-Headed Giant of Foriys'
## *"can block an additional creature each combat"* — rebuilt from
## [member CardData.extra_blocks] every recalculation and cleared by the
## face-down branch like every other printed combat characteristic
## (CR 708.2). [member extra_blocks_this_turn] is the granted one.
var cur_extra_blocks: int = 0

## A GRANTED "may block more" for this turn — Blaze of Glory's *"can block
## any number of creatures this turn"*, which is -1. Lives beside
## [member must_block_this_turn] (the same card sets both) and is cleared
## at cleanup with it, so it survives a recalculation the way a turn-scoped
## flag must.
var extra_blocks_this_turn: int = 0
## "Doesn't untap during its controller's untap step" — set by statics
## (Meekstone) each recalculation; the untap step honors it.
var cur_skips_untap: bool = false
var cur_exile_on_leaving := false
## "Can't attack" — set by statics (Moat bans non-flyers) each
## recalculation; checked in CombatState.attack_illegality.
var cur_cant_attack: bool = false
## "LOSES ALL ABILITIES" (Titania's Song). The mana and activated lists
## are live and simply get cleared; TRIGGERED and STATIC abilities are
## still read off [member data], so this flag is what tells MtgGame's
## dispatcher and the continuous pipeline to skip them. Set by statics
## each recalculation.
var cur_abilities_silenced: bool = false

## 1997 RULE (manual p.124): "When an artifact is tapped, its continuous
## effects cease. This does not apply to artifact creatures." Set during
## the recalculation when RulesOptions.tapped_artifacts_stop is on, and
## checked by the static passes. SEPARATE from cur_abilities_silenced
## because the 1997 rule suspends only CONTINUOUS effects — a tapped
## artifact's activated abilities (an untap cost, a sacrifice) still work.
var cur_statics_suspended: bool = false

## "Can attack as though it had haste" (Instill Energy). Deliberately NOT
## the HASTE keyword: haste also unlocks {T} costs (CR 302.6), which this
## wording does not — an enchanted Llanowar Elves may swing the turn it
## arrives but still cannot tap for mana. Set by statics each recalculation.
var cur_attacks_as_if_hasty: bool = false
## "Can't be blocked except by …" restrictions — each entry is a
## Dictionary {"desc": String, "filter": Callable(blocker) -> bool}; a
## would-be blocker must satisfy EVERY entry (multiple restrictions
## intersect). Set by statics each recalculation (Invisibility → Walls,
## Elven Riders → Walls/flyers, Seeker → artifact/white).
var cur_block_restrictions: Array[Dictionary] = []
## "Bands with other [quality]" (CR 702.22c, second sentence) — each entry
## is a Dictionary {"desc": String, "filter": Callable(CardInstance) ->
## bool}: a band is legal when one member holds an entry and EVERY member
## passes its filter, and two blockers who both pass one of them hand the
## attacker's division to the defender (CR 702.22j). NOT banding: the
## keyword is not granted with it, and a creature with only this is the
## band's "one creature without banding" under the first form. Set by
## statics each recalculation (the Legends banding lands); losing banding
## clears it too (CR 702.22b — Tolaria).
var cur_bands_with: Array[Dictionary] = []
## "Prevent all damage that would be dealt to this creature by creatures"
## (Uncle Istvan) — set by statics; honored in MtgGame.deal_damage for
## combat damage and creature-sourced ability damage alike.
var cur_prevent_damage_from_creatures: bool = false
## "All creatures able to block this creature do so" (Lure). Set by
## statics each recalculation; MtgGame.declare_blockers refuses a
## declaration that leaves an able blocker at home.
var cur_must_be_blocked: bool = false

## Narrows [member cur_must_be_blocked] to a subset of would-be blockers
## — Marble Priest's "all WALLS able to block this creature do so".
## Unset = every able creature must block. func(blocker) -> bool.
var cur_must_be_blocked_filter: Callable = Callable()

## Pack 9 E1 — "can block creatures with shadow AS THOUGH it had shadow"
## (Heartwood Dryad, Wall of Diffusion; CR 702.28b). Read ONLY by the
## attacker-has-shadow check of CombatState.block_illegality: the creature
## does not have shadow, so it still blocks creatures without shadow
## normally, and nothing that asks "has shadow" counts it. Set by a static
## each recalculation (CombatState.blocks_shadow), so a silenced or
## face-down creature has no such permission.
var cur_blocks_shadow: bool = false

## SHROUD: "can't be the target of spells or abilities" (Spectral Cloak).
## Set by statics each recalculation; TargetSpec refuses every source.
var cur_shroud: bool = false
## Autumn Willow grants individual players permission to ignore this
## permanent's shroud, without removing shroud or other targeting bans.
var cur_shroud_ignored_by: Array[int] = []

## "Can't be enchanted by other Auras" (Anti-Magic Aura's second clause).
## Set by statics; TargetSpec refuses AURA sources other than the one
## granting the ban.
var cur_cant_be_aura_target: bool = false

## The Auras that say this host "can't be enchanted by OTHER Auras"
## (Consecrate Land, Anti-Magic Aura), by instance id. Set by their
## statics each recalculation beside [member cur_cant_be_aura_target]; the
## state-based Aura check reads it (MtgGame.aura_can_enchant), so an Aura
## already attached that is not one of these becomes illegal and is put
## into its owner's graveyard (CR 303.4d, 704.5m; bug hunt 2026-10-21).
## Guardian Beast sets only the targeting ban: "This effect doesn't remove
## Auras already attached".
var cur_other_auras_barred_by: Array[int] = []

## "Prevent all damage that would be dealt BY this creature this turn"
## (Kry Shield) — unlike cur_prevent_combat_damage_dealt this covers
## non-combat damage too.
var cur_prevent_all_damage_dealt: bool = false

## "Can't be the target of SPELLS" (Lurker while it has neither attacked
## nor blocked; the Spectral Cloak shroud). Set by statics each
## recalculation; TargetSpec refuses spell sources aimed at it, while
## abilities still work — which is exactly Lurker's printed wording.
var cur_cant_be_spell_target: bool = false

## "Prevent all COMBAT damage that would be dealt BY this creature"
## (Gaseous Form, Demonic Torment) — honored in MtgGame.deal_damage only
## for damage flagged as combat damage, so the creature's own ping
## abilities still work.
var cur_prevent_combat_damage_dealt: bool = false
## Delif/Farrel replacements suppress assignment, not damage prevention.
var cur_assigns_no_combat_damage: bool = false
var cur_damage_as_unblocked: bool = false
## Pack 10 E6 — the MANDATORY form of the line above: "assign their combat
## damage this turn as though they weren't blocked" (Outmaneuver, CR
## 510.1a-c). A blocked creature with it deals all of its combat damage to
## the defending player and is asked nothing; it stays blocked (CR 509.1h)
## and its blockers still deal theirs. Set by statics each recalculation
## (CombatState.assign_as_though_unblocked_this_turn binds one to a target).
var cur_damage_as_unblocked_forced: bool = false
var cur_unblocked_damage_to_creature: bool = false
## Vodalian War Machine retains defender but may ignore it while attacking.
var cur_can_attack_with_defender: bool = false
## "Prevent all COMBAT damage that would be dealt TO this creature"
## (Gaseous Form) — same combat-only gate.
var cur_prevent_combat_damage_taken: bool = false
## INDESTRUCTIBLE (CR 700.4): destruction and lethal damage do nothing to
## it. Set by statics each recalculation (Consecrate Land).
var cur_indestructible: bool = false

## "Other players can't gain control of it" (Guardian Beast). Set by
## statics each recalculation and honoured by MtgGame.change_control, which
## is the one door every control change goes through — the leashes, the
## until-end-of-turn borrows and the CR 701.10 exchange included.
var cur_cant_change_control: bool = false

## "Can't phase out" (Spatial Binding, Ertai's Familiar). Set by statics
## each recalculation — printed, or a floating one from
## [method MtgGame.forbid_phasing_out]. Honoured by every phase-out
## ([method MtgGame.phase_simultaneously]): the untap step's phasing, a
## one-shot "phases out" and riding out indirectly with a host alike.
var cur_cant_phase_out: bool = false

## "This creature can't be destroyed by lethal damage unless lethal damage
## dealt by a single source is marked on it" (Ogre Enforcer) — set by the
## static [method CardData.with_lethal_needs_single_source] installs, so a
## silenced or face-down Ogre loses it. Read by
## MtgGame.lethal_damage_spared.
var cur_lethal_needs_single_source: bool = false

## "Prevent ALL damage that would be dealt to this creature this turn"
## (Glyph of Destruction) — combat and non-combat alike.
var cur_prevent_all_damage_taken: bool = false
## SOURCE-FILTERED TARGETING BANS: "can't be the target of abilities from
## artifact sources" (Artifact Ward). Each entry is a Dictionary
## {"desc": String, "filter": Callable(game, source, spec) -> bool}; if ANY
## filter accepts the targeting source, this object is not a legal target.
## Set by statics each recalculation, read by TargetSpec.is_legal.
var cur_target_bans: Array[Dictionary] = []

## "Can't be the target of spells or abilities that can TARGET ONLY WALLS"
## (Wall of Shadows). The Glyph cycle's specs declare themselves with
## TargetSpec.only_walls(); this flag is set by statics each recalculation.
var cur_immune_to_wall_only: bool = false

## SOURCE-FILTERED damage immunities: "prevent all damage that would be
## dealt to this creature by <X>". Each entry is a Dictionary
## {"desc": String, "filter": Callable(game, source) -> bool} plus an
## optional "combat": true for the "all COMBAT damage" wordings
## (Enchanted Being, Marble Priest); if ANY filter accepts the damage
## source, the damage is prevented entirely.
## Set by statics each recalculation (Wall of Vapor's "creatures it's
## blocking", Argothian Pixies' artifact creatures, Wall of Putrid
## Flesh's enchanted creatures, Desert Nomads' Deserts).
var cur_damage_immunity: Array[Dictionary] = []


func _init(p_data: CardData, p_id: int, p_owner: int) -> void:
	data = p_data
	printed_data = p_data
	id = p_id
	owner_id = p_owner
	controller_id = p_owner
	reset_characteristics()


## Restore cur_* to printed values — step one of every recalculation.
##
## PERFORMANCE: this runs for every battlefield permanent on every single
## recalculation, which makes it the engine's hottest allocation site. The
## live lists are therefore REFILLED IN PLACE (Array.assign — one call, no
## new Array per permanent per pass) rather than replaced with fresh
## duplicates. Nothing may hold on to one of these arrays expecting a
## snapshot — they are live views by contract (see the class doc).
func reset_characteristics() -> void:
	cur_land_mana_replacements.clear()
	if not cur_land_mana_fixed.is_empty():
		cur_land_mana_fixed.clear()   # Pack 10 E8 (Contamination)
	if not cur_land_mana_recolors.is_empty():
		cur_land_mana_recolors.clear()   # Hall of Gemstone (campaign 2026-12-09)
	cur_wind_untap_replacement = false
	cur_statics_suspended = false
	cur_power = data.power
	cur_toughness = data.toughness
	cur_protection = data.protection_from | added_protection
	if not cur_aura_protection.is_empty():
		cur_aura_protection.clear()   # the Wards book theirs again
	cur_types = data.types | added_types   # permanent grants (Transmogrant)
	cur_supertypes = data.supertypes
	cur_colors = data.color_mask() if color_override < 0 else color_override
	cur_keywords.assign(data.keywords)
	cur_landwalk.assign(data.landwalk)
	cur_rampage = data.rampage
	cur_cant_be_blocked_by.assign(data.cant_be_blocked_by)
	cur_cant_block_power_ge = data.cant_block_power_ge
	cur_cant_block_power_ge_toughness = false
	cur_cant_be_blocked_by_power_ge = data.cant_be_blocked_by_power_ge
	cur_extra_blocks = data.extra_blocks
	cur_subtypes.assign(data.subtypes)
	if lost_enchant:
		cur_subtypes.erase("aura")   # "as a non-Aura enchantment" (Takklemaggot)
	cur_mana_abilities.assign(data.mana_abilities)
	cur_activated_abilities.assign(data.activated_abilities)
	cur_triggered_abilities.assign(data.triggered_abilities)
	cur_block_restrictions.clear()
	cur_min_blockers = 1
	cur_cant_block_filter = Callable()
	cur_bands_with.clear()
	cur_damage_immunity.clear()
	cur_target_bans.clear()
	cur_immune_to_wall_only = false
	cur_skips_untap = false
	cur_exile_on_leaving = false
	cur_cant_attack = false
	cur_cant_attack_needs_land = ""
	cur_attack_costs = []
	cur_attacks_alone = false
	cur_min_attack_group = 1
	cur_min_block_group = 1
	cur_attack_companion.clear()   # Pack 10 E6
	cur_block_companion.clear()    # Pack 10 E6
	cur_max_blockers = 0
	cur_attack_land_sacrifices = 0
	cur_block_power_tax_threshold = 0
	cur_block_power_tax = 0
	cur_blocked_by_tax = 0
	cur_blocked_by_life_taxes.clear()
	cur_attacks_if_others_attack = false
	cur_attack_requirements.clear()   # Pack 9 E4
	cur_must_block = false            # Pack 9 E4
	cur_attacks_as_if_hasty = false
	cur_abilities_silenced = false
	cur_prevent_damage_from_creatures = false
	cur_cant_be_spell_target = false
	cur_shroud = false
	cur_shroud_ignored_by.clear()
	cur_cant_be_aura_target = false
	cur_other_auras_barred_by.clear()
	cur_prevent_all_damage_dealt = false
	cur_must_be_blocked = false
	cur_must_be_blocked_filter = Callable()
	cur_must_be_blocked_by_all = false   # Pack 9 bug pass (fix-combat)
	cur_blocks_shadow = false   # Pack 9 E1
	cur_prevent_combat_damage_dealt = false
	cur_assigns_no_combat_damage = false
	cur_damage_as_unblocked = false
	cur_damage_as_unblocked_forced = false   # Pack 10 E6
	cur_unblocked_damage_to_creature = false
	cur_can_attack_with_defender = false
	cur_prevent_combat_damage_taken = false
	cur_prevent_all_damage_taken = false
	cur_indestructible = false
	cur_lethal_needs_single_source = false
	cur_cant_change_control = false
	cur_cant_phase_out = false
	damage_eats_counters = ""
	for k in added_keywords:     # durationless grants (Cocoon's flying)
		if not cur_keywords.has(k):
			cur_keywords.append(k)
	for k in removed_keywords:   # permanent losses (Elder Land Wurm)
		cur_keywords.erase(k)
	if not text_changes.is_empty():
		_apply_text_changes()
	if face_down:
		# A face-down permanent is a 2/2 colourless creature with no name,
		# no other types and NO ABILITIES at all (CR 708.2) — including the
		# triggered and static ones, which live on `data` and are therefore
		# suppressed through the same flag Titania's Song uses.
		cur_power = 2
		cur_toughness = 2
		cur_types = Mtg.CardType.CREATURE
		cur_supertypes = 0
		cur_colors = 0
		cur_subtypes.clear()
		cur_keywords.clear()
		cur_landwalk.clear()
		cur_rampage = 0
		cur_cant_be_blocked_by.clear()
		cur_cant_block_power_ge = 0
		cur_cant_be_blocked_by_power_ge = 0
		cur_extra_blocks = 0
		cur_protection = 0
		cur_mana_abilities.clear()
		cur_activated_abilities.clear()
		cur_triggered_abilities.clear()
		cur_abilities_silenced = true


## CR 613 layer 3, applied right after the printed values are restored —
## in dependency order ([method _text_change_order], CR 613.8).
func _apply_text_changes() -> void:
	# A colour word lives in the TEXT, so only the printed protection is
	# rewritten; a protection another effect granted with no duration
	# ([member added_protection], Rainbow Knights) is no text and keeps its
	# colour (CR 612.3 — gap review 2026-11-10, r2-7). It is OR'd back after.
	var worded := data.protection_from
	var rewords := false
	for change in _text_change_order(_text_words(data.protection_from)):
		match String(change["kind"]):
			"land_type":
				var from_type := String(change["from"])
				var to_type := String(change["to"])
				var had := false
				for i in cur_subtypes.size():
					if cur_subtypes[i] == from_type:
						cur_subtypes[i] = to_type
						had = true
				# "Land — Plains Island" with "plains" rewritten to
				# "island" is an Island, not an "Island Island": a
				# duplicate would hand out the same intrinsic mana ability
				# twice below. Kept in place (first occurrence wins) so the
				# array reset_characteristics() refills is never replaced.
				if had:
					var scan := cur_subtypes.size() - 1
					while scan > 0:
						if cur_subtypes.find(cur_subtypes[scan]) < scan:
							cur_subtypes.remove_at(scan)
						scan -= 1
				for i in cur_landwalk.size():
					if cur_landwalk[i] == from_type:
						cur_landwalk[i] = to_type
				# A land's mana follows the basic land types it carries —
				# ONE intrinsic mana ability per type (CR 305.6), which is
				# why a Tundra taps for {W} or {U}. This used to install a
				# single ability for `to_type` and drop the rest, so
				# Magical Hack on a Tundra ("island" -> "swamp") deleted
				# the {W} the untouched Plains half still grants.
				if had and is_land():
					var intrinsic: Array[ManaAbility] = []
					for subtype in cur_subtypes:
						if Mtg.BASIC_LAND_COLORS.has(subtype):
							intrinsic.append(ManaAbility.new(
								int(Mtg.BASIC_LAND_COLORS[subtype])))
					if not intrinsic.is_empty():
						cur_mana_abilities = intrinsic
			"color_word":
				worded = _reworded(worded, change)
				rewords = true
			"mana_color":
				var was := int(change["from"])
				var now := int(change["to"])
				var retuned: Array[ManaAbility] = []
				for ability in cur_mana_abilities:
					var swapped := false
					for pair in ability.produces:
						if int(pair[0]) == was:
							swapped = true
					# The copy keeps every rider the ability carries
					# (ManaAbility.retuned); a bare `ManaAbility.new` here
					# used to lose the tap, the cost and the side effect.
					retuned.append(ability.retuned(was, now) if swapped else ability)
				cur_mana_abilities = retuned
	if rewords:
		cur_protection = worded | added_protection


## The protection colours this permanent's TEXT names: the printed ones
## ([member CardData.protection_from]) as its colour-word text changes have
## rewritten them (CR 612, Sleight of Mind) — never a protection another
## effect granted ([member added_protection], a layer-6 grant). What a
## colour-word change can reach; gap review 2026-11-10 (r2-7). A face-down
## permanent has no text (CR 708.2): none, whatever is printed under the
## mask (campaign 2026-12-16 — Sleight of Mind could target a masked White
## Knight and offered its `Black`).
func text_protection() -> int:
	if face_down and zone == Mtg.Zone.BATTLEFIELD:
		return 0
	var worded := data.protection_from
	var words := {"land_type": [], "color_word": worded, "mana_color": []}
	for change in _text_change_order(words):
		if String(change["kind"]) == "color_word":
			worded = _reworded(worded, change)
	return worded


## CR 613.8 IN LAYER 3 (campaign 2026-12-10): the order this object's
## [member text_changes] apply in. A change DEPENDS ON another when
## applying the other would change what it does — bring more of the word
## it replaces into the text, or take every instance of it out (CR 613.8a,
## [method _text_depends]); it then waits for that one, a loop goes by
## timestamp — the order the changes were made in — and the question is
## asked again after each ([LayerDependency]). Two Magical Hacks on a
## Tundra, "Island" to "Swamp" and then "Plains" to "Island": the first
## waits for the second, which gives it an Island to change, and the Tundra
## is a Swamp. Two Sleights of Mind on Paladin en-Vec ("red" to "white",
## then "black" to "red") the same way: protection from white alone.
## [param words] is the text as the changes find it ([method
## _text_words]); it is used up. The stored list keeps its order (the
## end-of-turn ones are found in it by position).
func _text_change_order(words: Dictionary) -> Array:
	if text_changes.size() < 2:
		return text_changes
	var order: Array = []
	LayerDependency.run(text_changes, _text_depends.bind(words),
		func(change: Dictionary) -> void:
			order.append(change)
			CardInstance._reword(words, change, is_land()))
	return order


## The words this object's text carries for a text change to replace: its
## land types (subtypes and landwalk), [param colors] (its colour words) and
## the colours its mana abilities make.
func _text_words(colors: int) -> Dictionary:
	var lands: Array = []
	for word in cur_subtypes:
		if not lands.has(word):
			lands.append(word)
	for word in cur_landwalk:
		if not lands.has(word):
			lands.append(word)
	var mana: Array = []
	for ability in cur_mana_abilities:
		for pair in ability.produces:
			if not mana.has(int(pair[0])):
				mana.append(int(pair[0]))
	return {"land_type": lands, "color_word": colors, "mana_color": mana}


## Would applying text change [param other] to [param words] change what
## [param change] does (CR 613.8a)? Of one kind: when [param other] has
## something to replace and either writes the word [param change] replaces
## (more of it to change — two "red"s after "black to red") or replaces
## that word itself (none left). Across kinds (a land type's change moves
## the land's intrinsic mana): when it changes whether [param change] has
## a word to replace.
func _text_depends(change: Dictionary, other: Dictionary, words: Dictionary) -> bool:
	if not CardInstance._has_word(words, other) or other["from"] == other["to"]:
		return false   # the other would change nothing
	if String(other["kind"]) == String(change["kind"]):
		return other["to"] == change["from"] or other["from"] == change["from"]
	var after := words.duplicate(true)
	CardInstance._reword(after, other, is_land())
	return CardInstance._has_word(words, change) != CardInstance._has_word(after, change)


static func _has_word(words: Dictionary, change: Dictionary) -> bool:
	var kind := String(change["kind"])
	if kind == "color_word":
		return (int(words["color_word"]) & int(change["from"])) != 0
	if kind == "land_type":
		return (words["land_type"] as Array).has(String(change["from"]))
	return (words["mana_color"] as Array).has(int(change["from"]))


## [param change] applied to [param words], as [method _apply_text_changes]
## applies it — a land's intrinsic mana follows its basic land types.
static func _reword(words: Dictionary, change: Dictionary, land: bool) -> void:
	if not CardInstance._has_word(words, change):
		return
	var kind := String(change["kind"])
	if kind == "color_word":
		words["color_word"] = _reworded(int(words["color_word"]), change)
		return
	if kind == "mana_color":
		var colors: Array = words["mana_color"]
		colors.erase(int(change["from"]))
		if not colors.has(int(change["to"])):
			colors.append(int(change["to"]))
		return
	var list: Array = words["land_type"]
	list.erase(String(change["from"]))
	if not list.has(String(change["to"])):
		list.append(String(change["to"]))
	if land:
		var mana: Array = []
		for word in list:
			if Mtg.BASIC_LAND_COLORS.has(word):
				mana.append(int(Mtg.BASIC_LAND_COLORS[word]))
		if not mana.is_empty():
			words["mana_color"] = mana


## [param mask] with [param change]'s colour word replaced, if it has it.
static func _reworded(mask: int, change: Dictionary) -> int:
	var from_color := int(change["from"])
	if (mask & from_color) == 0:
		return mask
	return (mask & ~from_color) | int(change["to"])


## Replace this permanent's live land type and the mana it taps for —
## "enchanted land is a Swamp" (Evil Presence), "nonbasic lands are
## Mountains" (Blood Moon). Called from layer-4 statics during
## recalculation.
##
## CR 305.7: a land whose subtype is changed to a BASIC land type "loses all
## abilities generated from its rules text" and gains the matching mana
## ability. So this drops the activated abilities outright and raises the
## same silencing flag Titania's Song uses for the triggered and static
## ones — under Blood Moon a Strip Mine really is nothing but a Mountain.
## The card is still a land and still has its name.
##
## The PRINTED KEYWORDS go too (Mirage bug pass, 0.50.11): Teferi's Isle
## under Celestial Dawn is a Plains with no phasing, and before this it
## still phased out every other turn. Layer 4 runs before every grant of
## layer 6, so what [method reset_characteristics] restored here is the
## printed set plus the durationless grants — the printed one is dropped
## and a grant (`added_keywords`, `added_protection`: Cocoon's flying, a
## Rainbow Knights-style protection) stays, as does every layer-6 grant
## applied after this; it does not come from the rules text.
func become_basic_land_type(land_type: String, color: int) -> void:
	cur_subtypes = [land_type]
	cur_mana_abilities = [ManaAbility.new(color)]
	cur_activated_abilities.clear()
	cur_abilities_silenced = true
	for k in data.keywords:
		if not added_keywords.has(k):
			while cur_keywords.has(k):
				cur_keywords.erase(k)
	cur_landwalk.clear()
	cur_rampage = 0
	cur_protection = added_protection
	cur_cant_be_blocked_by.clear()
	cur_cant_block_power_ge = 0
	cur_cant_be_blocked_by_power_ge = 0
	cur_extra_blocks = 0


## The basic land types this land has now, when they are not the printed ones
## (Phantasmal Terrain, Blood Moon, Magical Hack); empty while they are. Every
## live type is listed: gaining Swamp does not take an existing Forest away.
func changed_land_types() -> Array[String]:
	var live: Array[String] = []
	if data == null or not is_land():
		return live
	for subtype in cur_subtypes:
		if Mtg.BASIC_LAND_COLORS.has(subtype) and not live.has(subtype):
			live.append(subtype)
	var printed := 0
	for subtype in data.subtypes:
		if Mtg.BASIC_LAND_COLORS.has(subtype):
			printed += 1
			if not live.has(subtype):
				return live
	return live if live.size() != printed else ([] as Array[String])


## WHAT THE TABLE CALLS THIS CARD: its name, or the basic types a changed land
## has now ("Forest" for an Island under Phantasmal Terrain) — the small card's
## title, and so the word for it in every list a player picks it from (GitHub
## issue #76: Jungle Basin asked for a Forest and offered "Island"). For
## showing only: no rule reads it, the card's NAME does not change (CR 201.2,
## 305.7).
func table_name() -> String:
	if data == null:
		return ""
	var types := changed_land_types() if zone == Mtg.Zone.BATTLEFIELD else ([] as Array[String])
	if types.is_empty():
		return data.card_name
	return "/".join(types.map(func(subtype: String) -> String: return subtype.capitalize()))


## "Each land is a Swamp IN ADDITION TO its other land types" (Blanket of
## Night) — the exception CR 305.7 carves out of the retyping above: the
## land GAINS the basic land type [param land_type] and the intrinsic mana
## ability that comes with it (CR 305.6), and keeps every other subtype and
## ability it had. A land that already has the type is left alone (one
## intrinsic ability per type). Called from layer-4 land-type statics
## (`StaticAbility.changing_land_types`) during recalculation, in timestamp
## order with the replacing retypers: a Blood Moon that applies after the
## Blanket still makes a nonbasic land a Mountain and nothing else.
func add_basic_land_type(land_type: String) -> void:
	var kind := land_type.to_lower()
	if cur_subtypes.has(kind):
		return
	cur_subtypes.append(kind)
	var color := int(Mtg.BASIC_LAND_COLORS.get(kind, 0))
	if color != 0:
		cur_mana_abilities.append(ManaAbility.new(color))


## The protection this permanent has from every source EXCEPT the
## Ward-style grant of Aura [param aura_id] — what CR 702.16's "This effect
## doesn't remove this Aura" leaves for the aura-vs-protection
## state-based action (CR 704.5m) to read: another Ward's grant, a Goblin
## Wizard's, a printed protection all count.
func protection_apart_from(aura_id: int) -> int:
	if cur_aura_protection.is_empty():
		return cur_protection
	var out := cur_protection_unwarded
	for id in cur_aura_protection:
		if int(id) != aura_id:
			out |= int(cur_aura_protection[id])
	return out


## Live keyword check (use this, not data.has_keyword, in rules code).
func has_keyword(keyword: int) -> bool:
	return cur_keywords.has(keyword)


## LAST KNOWN keyword check (Pack 9 E1, CR 608.2h): did this object have
## [param keyword] at the moment it last LEFT the battlefield? For a
## dies/leaves trigger reading the departed object ("whenever a creature
## with shadow dies" — Dauthi Ghoul); on a permanent still in play ask
## [method has_keyword].
func had_keyword(keyword: int) -> bool:
	return last_keywords.has(keyword)


## Give this creature "bands with other [param desc]" for the rest of the
## recalculation — [param filter] is the quality, and this creature is
## expected to have it too (the printed grants only reach creatures that
## do). The same grant from two sources counts once.
func grant_bands_with(desc: String, filter: Callable) -> void:
	for entry in cur_bands_with:
		if String(entry["desc"]) == desc:
			return
	cur_bands_with.append({"desc": desc, "filter": filter})


## Live COLOUR check: does this object have ANY of [param color_mask]'s
## colours right now? (Use this, not data.color_mask(), in rules code —
## a Deathlaced Serra Angel really is a legal Terror target.)
func has_color(color_mask: int) -> bool:
	return (cur_colors & color_mask) != 0


## True when this object has no colour at all (artifacts, Ornithopter, and
## anything a Lace has painted colourless).
func is_colorless() -> bool:
	return cur_colors == 0


## LIVE type checks — what the object IS right now (an animated Mishra's
## Factory is a creature; its printed data never was). Rules code uses
## these for anything on the battlefield.
func is_creature() -> bool:
	return (cur_types & Mtg.CardType.CREATURE) != 0

## Live land-ness — an animated Mishra's Factory is still a land.
func is_land() -> bool:
	return (cur_types & Mtg.CardType.LAND) != 0

## Live type check against the CURRENT type mask.
func is_type(type_flag: int) -> bool:
	return (cur_types & type_flag) != 0

## Live subtype check (lowercase) — Blood Moon really does make a
## nonbasic land a "mountain" for everything that asks.
func has_subtype(subtype: String) -> bool:
	return cur_subtypes.has(subtype)

## Live name check: "a creature named ..." — a face-down permanent has no
## name at all (CR 708.2, Illusionary Mask), so it is named nothing.
func is_named(card_name: String) -> bool:
	return not face_down and data.card_name == card_name

## Live supertype check: a face-down permanent is not legendary (CR 708.2;
## [method reset_characteristics] clears its supertypes).
func is_legendary() -> bool:
	return (cur_supertypes & Mtg.Supertype.LEGENDARY) != 0


## Would this creature die to marked damage? (State-based action 704.5g.)
##
## LIVE type, like every other rules read (CONTRIBUTING.md rule 5). It asked
## `data.is_creature()` until 2026-09-01, which answered `false` for an
## animated Mishra's Factory or a Kormus Bell'd Swamp sitting on lethal
## damage. Nothing called it then — MtgGame's own state-based-action pass
## does this check inline — so the bug was a trap for the next caller
## rather than a live one.
func has_lethal_damage() -> bool:
	return is_creature() and zone == Mtg.Zone.BATTLEFIELD \
		and damage >= cur_toughness


## Is this object an Aura? The printed answer (CardData.is_aura) unless it
## returned to the battlefield as a non-Aura enchantment ([member
## lost_enchant]).
func is_aura() -> bool:
	return data.is_aura() and not lost_enchant


## Reset battlefield state when leaving the battlefield — a card in the
## graveyard remembers nothing (CR 400.7) — but first snapshot the live
## power/toughness into [member last_power] / [member last_toughness].
func clear_battlefield_state() -> void:
	if capture_departure_source:
		var departed := CardInstance.new(data, id, owner_id)
		departed.controller_id = controller_id
		departed.layer_timestamp = layer_timestamp
		departed.zone = Mtg.Zone.GRAVEYARD # explicitly not a live permanent
		for property in get_property_list():
			var key := String(property.name)
			if not key.begins_with("cur_"): continue
			var value = get(key)
			departed.set(key, value.duplicate() if value is Array or value is Dictionary else value)
		departed_sources[layer_timestamp] = departed
	capture_departure_source = false
	# LAST KNOWN INFORMATION (CR 608.2h) must be captured BEFORE the wipe.
	last_power = cur_power
	last_counters = counters.duplicate()
	last_tapped = tapped
	last_blocked_this_turn = blocked_this_turn
	last_became_blocked_turn = became_blocked_turn
	last_regenerations_this_turn = regenerations_this_turn
	last_toughness = cur_toughness
	last_types = cur_types
	last_colors = cur_colors
	last_subtypes = cur_subtypes.duplicate()
	last_attached_to = attached_to
	last_controller_id = controller_id
	last_keywords.assign(cur_keywords)   # Pack 9 E1 (Dauthi Ghoul)
	# Pack 9 bug pass (h4-1): its own triggers as it left (CR 603.10a).
	last_triggered_abilities.assign(cur_triggered_abilities)
	last_abilities_silenced = cur_abilities_silenced
	tapped = false
	damage = 0
	summoning_sick = false
	control_upkeep_mark = -1   # Pack 10 E1: a new object when it returns (CR 400.7)
	attached_to = -1
	attachment_timestamp = -1   # CR 613.7e: a new object is stamped as it enters
	lost_enchant = false
	controlled_via = -1
	leash_needs_tapped = false
	leash_power_capped = false
	attachments.clear()
	counters.clear()
	damaged_by_this_turn.clear()
	damage_from_this_turn.clear()
	damage_origins_this_turn.clear()
	marked_damage_by_source.clear()
	tracked_prevention.clear()
	damaged_players_this_turn.clear()
	regeneration_shields = 0
	regenerations_this_turn = 0
	regeneration_draws.clear()
	regeneration_sources.clear()
	destruction_shields = 0
	damage_eats_counters = ""
	damage_all_redirect_to = -1
	regeneration_banned_this_turn = false
	damage_unpreventable_this_turn = false
	prevention = 0
	prevention_source = null
	attacked_this_turn = false
	could_attack_this_turn = false
	blocked_this_turn = false
	became_blocked_turn = -1   # a new object was never blocked (CR 400.7)
	block_history_sequence = 0
	blocked_ids_this_turn.clear()
	must_block_this_turn = false
	must_block_this_turn_any = false   # Pack 9 E4
	extra_blocks_this_turn = 0
	must_attack_this_turn = false
	damage_redirect_to = -1
	damage_redirects = 0
	damage_redirect_sources.clear()
	damage_redirect_tos.clear()
	damage_point_redirect_to = -1
	damage_point_redirects = 0
	damage_point_redirect_rows.clear()
	creature_damage_redirects.clear()
	removed_keywords.clear()
	added_keywords.clear()
	added_keyword_stamps.clear()      # Pack 9 bug pass (h4-4)
	added_types = 0
	added_protection = 0
	added_protection_stamps.clear()   # Pack 9 bug pass (h4-4)
	phased_out = false
	phased_indirectly = false
	phase_hold = -1
	face_down = false
	exile_instead_of_dying = false
	text_changes.clear()
	color_override = -1   # colour changes end with the zone change (CR 400.7)
	color_override_ts = 0
	cant_attack_next_turn = false
	cant_attack_this_turn = false
	ability_uses.clear()
	memory.clear()
	skip_next_untap = false
	skip_untap_for.clear()
	skip_untaps = 0
	controller_id = owner_id
	reset_characteristics()


## Stop being a copy (CR 707.2 — a copy is only a copy on the battlefield).
## Deliberately NOT part of [method clear_battlefield_state]: the zone-change
## helpers call it only AFTER the departing object's own leave- and
## dies-triggers have been offered the event, so a Clone of Onulet still pays
## out its borrowed trigger (CR 608.2h last known information).
func restore_printed_identity() -> void:
	if printed_data != null and data != printed_data:
		data = printed_data
		reset_characteristics()


func _to_string() -> String:
	return "%s#%d" % [data.card_name, id]


# --- Pack 9 bug pass (fix-combat): a Lure that asks every creature ---

## "All creatures able to block this creature do so" — a Lure asking EVERY
## creature (Lure, Alluring Scent, Tempting Licid, Elvish Bard), raised with
## [member cur_must_be_blocked] by those statics each recalculation. It
## outranks [member cur_must_be_blocked_filter] whichever static ran first:
## a narrowed Lure (Trumpeting Armodon's chosen creature, Magnetic Web's
## magnet creatures) writes the filter, and before this flag a plain Lure
## made after one was silently narrowed with it (CR 509.1c). Read through
## CombatDeclaration.lure_binds.
var cur_must_be_blocked_by_all: bool = false
