class_name Mtg
extends RefCounted
## Central namespace for the rules engine's shared enums and constants.
##
## Every other engine file refers to these through the [code]Mtg.[/code] prefix
## (e.g. [code]Mtg.Zone.HAND[/code], [code]Mtg.Step.UPKEEP[/code]). Keeping all
## cross-cutting vocabulary in one file means a card author or engine developer
## only ever has to learn one set of names.
##
## Design notes:
## - Colors and card types are BITMASKS, because Magic objects can be several
##   at once (a gold card is W|U; an artifact creature is ARTIFACT|CREATURE).
## - Steps are a flat enum covering the whole turn; [constant STEP_ORDER] is
##   the canonical progression the turn engine walks through.
## - This class is never instantiated; it only carries statics.


## The five mana colors plus colorless, as bit flags (named ManaColor because
## Godot reserves the plain name "Color" for its built-in type) so a card's color
## identity is a single int. C is "colorless" (used by mana like Sol Ring's).
enum ManaColor { W = 1, U = 2, B = 4, R = 8, G = 16, C = 32 }

## Human-readable color names, keyed by Color flag. Used for logs and UI.
const COLOR_NAMES := {
	ManaColor.W: "White", ManaColor.U: "Blue", ManaColor.B: "Black",
	ManaColor.R: "Red", ManaColor.G: "Green", ManaColor.C: "Colorless",
}

## The five BASIC LAND TYPES and the mana each one taps for. Text-changing
## effects (Magical Hack) and land-retuning statics (Evil Presence, Blood
## Moon) both read it, so "what does a Swamp produce" has one answer.
const BASIC_LAND_COLORS := {
	"plains": ManaColor.W, "island": ManaColor.U, "swamp": ManaColor.B,
	"mountain": ManaColor.R, "forest": ManaColor.G,
}

## The five colors in canonical WUBRG order (no colorless) — iteration helper.
const WUBRG: Array[int] = [ManaColor.W, ManaColor.U, ManaColor.B, ManaColor.R, ManaColor.G]

## Card types as bit flags (a card can be more than one, e.g. artifact creature).
enum CardType {
	LAND = 1, CREATURE = 2, ARTIFACT = 4,
	ENCHANTMENT = 8, INSTANT = 16, SORCERY = 32,
}

## Supertypes as bit flags. BASIC matters for the "any number in deck" rule
## and for not being targeted by some effects; LEGENDARY for the legend
## rule; WORLD for the world rule (CR 704.5k — when two or more world
## permanents are on the battlefield, all but the NEWEST are put into
## their owners' graveyards). Legends is where world enchantments live.
enum Supertype { BASIC = 1, LEGENDARY = 2, WORLD = 4, SNOW = 8 }

## The zones a card can occupy. ANTE is Shandalar-specific (the 1997 game
## plays for ante); it is defined now so zone plumbing never needs a rework.
enum Zone { LIBRARY, HAND, BATTLEFIELD, GRAVEYARD, STACK, EXILE, ANTE }

## Every step of a Magic turn, in one flat enum. Phases are implicit:
## Beginning = UNTAP..DRAW, Combat = COMBAT_BEGIN..COMBAT_END,
## Ending = END..CLEANUP.
## FIRST_STRIKE_DAMAGE only happens when someone in combat has first strike
## (CR 510.5); MtgGame skips it otherwise, exactly as the CR describes.
enum Step {
	UNTAP, UPKEEP, DRAW,
	MAIN1,
	COMBAT_BEGIN, DECLARE_ATTACKERS, DECLARE_BLOCKERS,
	FIRST_STRIKE_DAMAGE, COMBAT_DAMAGE, COMBAT_END,
	MAIN2,
	END, CLEANUP,
}

## Canonical step progression for a turn. The turn engine in MtgGame walks
## this array; CLEANUP wraps to the next player's UNTAP.
const STEP_ORDER: Array[int] = [
	Step.UNTAP, Step.UPKEEP, Step.DRAW,
	Step.MAIN1,
	Step.COMBAT_BEGIN, Step.DECLARE_ATTACKERS, Step.DECLARE_BLOCKERS,
	Step.FIRST_STRIKE_DAMAGE, Step.COMBAT_DAMAGE, Step.COMBAT_END,
	Step.MAIN2,
	Step.END, Step.CLEANUP,
]

## Steps in which players receive priority. UNTAP and (normally) CLEANUP do
## not grant priority per CR 500.3 / 514.1.
const PRIORITY_STEPS: Array[int] = [
	Step.UPKEEP, Step.DRAW, Step.MAIN1,
	Step.COMBAT_BEGIN, Step.DECLARE_ATTACKERS, Step.DECLARE_BLOCKERS,
	Step.FIRST_STRIKE_DAMAGE, Step.COMBAT_DAMAGE, Step.COMBAT_END,
	Step.MAIN2, Step.END,
]

## Evergreen keyword abilities implemented by the engine.
## Adding a keyword: extend this enum, then teach the relevant subsystem
## about it (combat.gd for combat keywords, mtg_game.gd otherwise) and
## document it in docs/ROADMAP.md.
## - FIRST_STRIKE: deals combat damage in the first-strike wave (CR 702.7).
## - MUST_ATTACK: "attacks each combat if able" (Juggernaut) — enforced by
##   MtgGame.declare_attackers.
## Protection and landwalk are NOT keywords here: they are parameterized
## (by color / by land type), so they live as CardData/CardInstance fields
## (protection_from, landwalk) instead of enum values.
## - BANDING: may attack in a band (CR 702.22, simplified — see combat.gd).
## - UNBLOCKABLE: can't be blocked at all — usually GRANTED until end of
##   turn (Dwarven Warriors) rather than printed.
## - FEAR: can't be blocked except by artifact creatures and/or black
##   creatures (CR 702.36) — granted by the Fear aura in this pool.
## - FLASH: may be cast any time its controller could cast an instant
##   (CR 702.8a) — MtgGame._cast_announce_checks honours it.
## - PHASING: phases out (or back in) before its controller untaps during
##   each of their untap steps (CR 702.26a) — MtgGame._phasing_step. Printed
##   (Teferi's Drake) or granted by a layer-6 static (Teferi's Curse);
##   multiple instances are redundant (CR 702.26p).
## - FLANKING: "whenever a creature without flanking blocks this creature,
##   the blocking creature gets -1/-1 until end of turn" (CR 702.25a) — a
##   TRIGGER per instance (702.25b), so unlike every keyword above it may
##   appear in `cur_keywords` more than once: one entry per instance
##   ([Flanking], engine/abilities/flanking.gd).
## - SHADOW: "can block or be blocked by only creatures with shadow"
##   (CR 702.28b) — CombatState.block_illegality checks both directions on
##   LIVE keywords; "can block creatures with shadow as though it had
##   shadow" is CardInstance.cur_blocks_shadow (CombatState.blocks_shadow).
##   Printed (Tempest's Soltari/Dauthi), granted or lost until end of turn;
##   multiple instances are redundant (702.28c). Pack 9.
## APPEND ONLY: the ordinals are serialised (saved games, the SGManalink
## view protocol checks keyword ints against `Keyword.size()`).
enum Keyword { FLYING, REACH, VIGILANCE, HASTE, TRAMPLE, DEFENDER, FIRST_STRIKE, MUST_ATTACK, BANDING, UNBLOCKABLE, FEAR, FLASH, PHASING, FLANKING, SHADOW }

## Events the engine dispatches. TriggeredAbility instances subscribe to
## these; the UI layer can also listen (via MtgGame's signals) to animate.
enum EventType {
	ENTERS_BATTLEFIELD,   ## data: {instance, controller}
	LEAVES_BATTLEFIELD,   ## data: {instance, from_controller, memory} —
	                      ## `memory` is a SNAPSHOT of the departing
	                      ## permanent's card-local choices, taken before
	                      ## battlefield state was wiped (CR 400.7)
	DIES,                 ## data: {instance, controller, damaged_by, memory}
	SPELL_CAST,           ## data: {instance, controller}
	CARD_DRAWN,           ## data: {player, instance} — `instance` is
	                      ## the card that was drawn (the duel screen's
	                      ## Showcase displays it, Duel.hlp "Showcase")
	DAMAGE_DEALT,         ## data: {source, amount, to_player? / to_instance?,
	                      ## packet} — `packet` is the [DamagePacket] that
	                      ## landed, which knows how much was PREVENTED as
	                      ## well as how much was dealt (§6.8).
	UPKEEP_START,         ## data: {player}  (the active player's upkeep)
	END_STEP_START,       ## data: {player}
	DECLARED_ATTACKERS,   ## data: {attackers: Array[CardInstance]}
	LAND_PLAYED,          ## data: {instance, controller}
	TAPPED_FOR_MANA,      ## data: {instance, controller, player, color,
	                      ## colors} — a LAND was tapped for mana, and the
	                      ## event carries BOTH seats because its four
	                      ## watchers are worded two ways. `controller` is
	                      ## the LAND'S controller, as on every other event
	                      ## here ("its controller adds an additional {R}"
	                      ## — Gauntlet of Might, Wild Growth); `player` is
	                      ## the hand that TAPPED it, the same meaning
	                      ## ABILITY_ACTIVATED gives the key ("Manabarbs
	                      ## deals 1 damage to that player", "that player
	                      ## adds" — Mana Flare). MtgGame.tap_for_mana
	                      ## refuses a permanent its activator does not
	                      ## control, so the two are one seat today and the
	                      ## split is there for the day they are not.
	                      ## `color` is the type the activation made and
	                      ## `colors` every type it made (Mana Flare's "any
	                      ## type that land produced"). Mana triggers
	                      ## resolve off-stack (CR 605.1b); ordinary ones
	                      ## (Manabarbs) use the stack like any other.
	BECAME_TAPPED,        ## data: {instance, controller} — ANY tap: for
	                      ## mana, by cost, by effect (Icy), by attacking,
	                      ## by regenerating. NOT fired for entering tapped
	                      ## (that isn't "becoming tapped"). City of Brass,
	                      ## Psychic Venom. `controller` is the TAPPED
	                      ## PERMANENT'S controller at every one of the five
	                      ## dispatch sites, never the player who tapped it
	                      ## — two of them sent the activator until
	                      ## 2026-09-09; MtgGame.tap_for_mana carries the
	                      ## note.
	BECAME_UNTAPPED,      ## data: {instance, controller} — ANY untap: the
	                      ## untap step, an Untap effect, a Candelabra.
	                      ## Tawnos's Coffin releases its prisoner on it.
	DRAW_STEP,            ## data: {player} — after the normal draw
	                      ## (Howling Mine's "additional card" hook)
	BLOCKED,              ## data: {attacker, blocker} — one event per
	                      ## declared block pair (Cockatrice both ways)
	END_OF_COMBAT,        ## data: {player} — the end-of-combat step has
	                      ## begun and doomed creatures have died, but
	                      ## attacking/blocking status still stands
	                      ## (Clockwork Beast winds down, The Wretched)
	BLOCKERS_DECLARED,    ## data: {} — after ALL blocks are declared;
	UNBLOCKED_ATTACKER,  ## data: {instance, controller}, once per unblocked attacker
	                      ## "attacks and isn't blocked" reads combat state
	                      ## (Murk Dwellers)
	COMBAT_START,         ## data: {player} — the beginning-of-combat step
	                      ## of `player`'s turn has begun, before attackers
	                      ## are declared (Battering Ram's banding, Johan's
	                      ## offer). Named COMBAT_START rather than
	                      ## COMBAT_BEGIN so it cannot be misread as the
	                      ## Mtg.Step of the same name.
	ABILITY_ACTIVATED,    ## data: {instance, controller, player, ability,
	                      ## index, taps} — `player` ACTIVATED an ability of
	                      ## `instance` (CR 602); `controller` is the
	                      ## permanent's controller, as on every other event
	                      ## here, and the two differ only where a card
	                      ## hands its ability to the table (Land's Edge).
	                      ## `taps` is true when {T} was part of the
	                      ## activation cost, which is what the printed
	                      ## "without {T} in its activation cost" clauses
	                      ## read (Artifact Possession, Powerleech, Haunting
	                      ## Wind). Dispatched when the ability goes on the
	                      ## stack, so the trigger sits ABOVE it and
	                      ## resolves first (CR 603.3b).
	                      ## `ability` is an ActivatedAbility, or a
	                      ## ManaAbility for the off-stack kind (CR 605.1a
	                      ## — a mana ability is still an activated one).
	                      ## MANA abilities announce this only when
	                      ## something is listening (MtgGame.tap_for_mana
	                      ## gates on [method MtgGame.has_trigger_listener]):
	                      ## that path runs for every land every turn and
	                      ## the event object is otherwise built and thrown
	                      ## away thousands of times a duel. The only
	                      ## observable difference is that MtgGame's
	                      ## event_occurred signal does not carry unheard
	                      ## mana activations.
	CARD_DISCARDED,       ## data: {player, instance, by_effect, to_library}
	                      ## — `player` discarded `instance` from their
	                      ## hand: at cleanup (`by_effect` false, CR 514.1)
	                      ## or because a spell or ability said so. One
	                      ## event per card, AFTER the card has moved;
	                      ## `to_library` is Library of Leng's "instead"
	                      ## (the card is on top of its library and it is
	                      ## still a discard). Dispatched for the table —
	                      ## `Discard.wav` is played INSIDE the original's
	                      ## discard itself, once per card
	                      ## (`functions.c:14861`), and until 2026-09-06
	                      ## only the human's own cleanup discard sounded.
	                      ## No rules code reads it: a card's own
	                      ## on-discard hook is [member CardData.on_discarded],
	                      ## which runs after the whole instruction.
	MANA_BURN,            ## data: {player, amount} — positive life loss from
	                      ## unspent mana. Both seats' losses and pool clears
	                      ## are complete before announcement; not DAMAGE_DEALT.
	STATE_CHECK,          ## Engine-only state-trigger polling (CR 603.8).
	LIFE_LOST,            ## data: {player, amount}; damage, costs and other loss.
	CONTROL_CHANGED,     ## data: {instance, from_controller, to_controller,
	                     ## reverted} — `reverted`: no control effect holds
	                     ## it any more and it went back to the controller
	                     ## it had before them (a Control Magic destroyed),
	                     ## rather than being taken by an effect.
	COUNTERS_REMOVED,    ## data: {instance, kind, removed, remaining}.
	REGENERATED,         ## data: {instance, controller}; actual replacement, not shield creation.
	BECOMES_BLOCKED,     ## data: {instance, controller}; once on unblocked -> blocked.
	BECOMES_BLOCKER,     ## data: {instance, controller}; once when a creature starts blocking.
	CLEANUP_START,       ## data: {player} — CR 514.3a: dispatched in the cleanup
	                     ## step AFTER the 514.1 discard and the 514.2 damage
	                     ## removal, which is when "at the beginning of the next
	                     ## cleanup step" triggers go on the stack. Each further
	                     ## cleanup step (514.3b) dispatches it again.
	BECAME_TARGET,       ## data: {instance? / player?, source, controller, kind,
	                     ## is_spell, item} — CR 603.2 / 115: an object or player
	                     ## BECOMES THE TARGET as a spell, activated ability or
	                     ## trigger is put on the stack with its targets locked
	                     ## (also a copy put on the stack with targets, and a
	                     ## changed target, CR 115.7). Once per distinct target
	                     ## per stack object. `kind` is the Mtg.StackKind of
	                     ## the targeting object, `controller` its controller.
	PHASED_OUT,          ## data: {instance, controller, indirect} — CR 702.26:
	                     ## a permanent phased out (directly, or `indirect`ly
	                     ## with the permanent it is attached to, 702.26g).
	                     ## One event per permanent, dispatched after the whole
	                     ## simultaneous batch (MtgGame.phase_simultaneously);
	                     ## the phased-out permanent hears its OWN event
	                     ## (CR 603.10a looks back in time for phase-out
	                     ## triggers). Not a zone change (702.26d): no
	                     ## LEAVES_BATTLEFIELD.
	PHASED_IN,           ## data: {instance, controller, indirect} — CR 702.26c:
	                     ## the permanent exists again. No ENTERS_BATTLEFIELD.
	                     ## Raised in the untap step, its triggers wait for the
	                     ## upkeep's priority (CR 502.4).
	MAIN_PHASE_START,    ## data: {player, precombat} — CR 505: a main phase of
	                     ## `player`'s turn has begun, before anyone gets
	                     ## priority in it. `precombat` is true only for the
	                     ## turn's FIRST main phase (CR 505.1a); an additional
	                     ## main phase after an extra combat is postcombat.
	CUMULATIVE_UPKEEP_UNPAID,  ## data: {instance, controller, player, ages} —
	                     ## CR 702.24a: `player` did not pay `instance`'s
	                     ## cumulative upkeep (declined or could not). Dispatched
	                     ## BEFORE the sacrifice, so the permanent hears its own
	                     ## "when a player doesn't pay" (Heart of Bogardan);
	                     ## `ages` is its age-counter count at that moment.
	PUT_INTO_GRAVEYARD_FROM_LIBRARY,  ## data: {instance, player} — a card went
	                     ## from `player`'s library into their graveyard (mill,
	                     ## a search that buries, MtgGame.
	                     ## put_library_card_into_graveyard). The moved card's
	                     ## own GRAVEYARD triggers hear it (Gaea's Blessing,
	                     ## CR 603.6a/603.10a), and so does the battlefield.
	WAS_DEALT_DAMAGE,    ## data: {to_instance? / to_player?, amount, sources,
	                     ## packets, is_combat} — the VICTIM's side of one
	                     ## damage event: ONE event per creature or player per
	                     ## event, `amount` the total it was dealt, however many
	                     ## sources dealt it (CR 510.2: a combat damage step's
	                     ## damage is one simultaneous event; CR 120.3). What
	                     ## "whenever ~ is dealt damage" / "whenever you're dealt
	                     ## damage" listens for (Binding Agony, Mortal Wound,
	                     ## Fungusaur, Living Artifact, Lich); DAMAGE_DEALT stays
	                     ## the per-source, per-packet event for "whenever ~
	                     ## deals damage". Inside a simultaneous bracket
	                     ## (MtgGame.begin_simultaneous) it is dispatched as the
	                     ## bracket's damage has all landed, before any
	                     ## state-based action; otherwise right after the packet.
	SOURCE_DEALT_DAMAGE, ## data: {source, amount, packets, to_instances,
	                     ## to_players, is_combat} — the SOURCE's side of one
	                     ## damage event, WAS_DEALT_DAMAGE's mirror: ONE event
	                     ## per source per event, `amount` the total it dealt to
	                     ## everything it hit (CR 510.2, 603.2c). What "whenever
	                     ## ~ deals damage, you gain that much life" listens for
	                     ## (El-Hajjâj, Spirit Link, Zebra Unicorn, Emberwilde
	                     ## Caliph, Warrior Angel): a Craw Wurm double-blocked
	                     ## by two bears triggers once, for 6 — not twice, once
	                     ## per packet (the bug campaign c12, h3-8). Dispatched
	                     ## with WAS_DEALT_DAMAGE, inside a bracket or out.
	CARD_PUT_INTO_GRAVEYARD,  ## data: {instance, owner, from_zone,
	                     ## from_controller, graveyard_entry} — Pack 10 E4: a
	                     ## CARD was put into its owner's graveyard, from
	                     ## anywhere (CR 603.6a): a resolved, countered or
	                     ## fizzled spell, a refused permanent spell, a
	                     ## discard, a mill, a death, the legend rule, exile,
	                     ## the ante, another graveyard (an owner change). ONE
	                     ## event per card, after it is there; `from_zone` is
	                     ## the Mtg.Zone it left, `from_controller` the seat
	                     ## that controlled it there (off the battlefield its
	                     ## owner: a spell goes home before it lands, CR
	                     ## 110.2), `graveyard_entry` the
	                     ## card's graveyard incarnation (CR 400.7 — a resolving
	                     ## trigger compares it). Never for a token or a spell
	                     ## copy (not cards, CR 111.7/111.8), never for a card a
	                     ## graveyard replacement exiled instead (Forbidden
	                     ## Crypt, CR 614.1). The battlefield hears it, and so
	                     ## do the MOVED card's own graveyard triggers (Serra
	                     ## Avatar); a "from anywhere" trigger never looks back
	                     ## (CR 603.6c), so a listener that left hears nothing.
	                     ## Dispatched only when something listens
	                     ## (MtgGame._announce_graveyard_arrival) — every
	                     ## spell resolution passes here.
	SPELL_COUNTERED,     ## data: {instance, controller, owner, is_copy,
	                     ## destination} — Pack 10 E4: MtgGame.counter_spell
	                     ## countered a spell (CR 701.5a), whatever replaced
	                     ## its destination (`destination`: the Mtg.Zone it went
	                     ## to). `controller` is the player who CAST it (its
	                     ## stack controller, read before it went home to its
	                     ## owner — CR 110.2); `is_copy` marks a copy, which was
	                     ## never cast ("a spell you've cast" skips it —
	                     ## Multani's Presence). Not for a spell that can't be
	                     ## countered (it stays on the stack), and not for a
	                     ## fizzle: a spell whose targets are all illegal does
	                     ## not resolve (CR 608.2b) — it is not countered.
	# THE TABLE'S EVENTS (campaign 2026-12-15): the five below are announced
	# for the table — the 1997 game has a sound for each ([DuelAudio]) — by
	# MtgGame._tell_table, once the change is complete. No card listens for
	# one yet; inside a probe, where the table does not listen either, they
	# are not built unless a trigger subscribes.
	COUNTERS_ADDED,      ## data: {instance, kind, added, total} — MtgGame.
	                     ## add_counters put `added` counters of `kind` on a
	                     ## permanent (`total` of that kind now). One event
	                     ## per call, after the recalculation and the
	                     ## state-based check it ends with. The mirror of
	                     ## COUNTERS_REMOVED. Not for poison (a player's).
	CARD_EXILED,         ## data: {instance, owner, from_zone, token} — a card
	                     ## went into exile from `from_zone` (a Mtg.Zone),
	                     ## whatever sent it: one event per card, after it
	                     ## is there. A `token` exiled from the battlefield
	                     ## is announced too, though it then ceases to exist
	                     ## (CR 111.7).
	COLOR_CHANGED,       ## data: {instance, colors, until_eot} — an effect
	                     ## gave a spell or permanent the colors `colors`
	                     ## (a Mtg.ManaColor mask): MtgGame.set_color, and
	                     ## ChangeColorEffect's until-end-of-turn half.
	TEXT_CHANGED,        ## data: {instance, kind, until_eot} — MtgGame.
	                     ## change_text rewrote a card's text (`kind` as
	                     ## CardInstance.text_changes keeps it).
	LIBRARY_SHUFFLED,    ## data: {player} — `player`'s library was shuffled
	                     ## during the duel: a search, a mulligan, a
	                     ## Timetwister. Not the opening shuffle (MtgGame.
	                     ## setup), which is before anyone sits down.
	COIN_FLIPPED,        ## data: {player, won, source} — MtgGame.flip_coin
	                     ## flipped a coin for `player` (CR 705): `won` is the
	                     ## flip's answer, `source` the name of the card whose
	                     ## spell or ability is resolving ("" outside a
	                     ## resolution). One event per flip, as it is flipped —
	                     ## before whatever the flip decides. FOR THE TABLE
	                     ## ONLY (the duel screen's coin window; a LAN
	                     ## seat's view): no rule reads it and nothing listens
	                     ## for it on the battlefield. Like every event, never
	                     ## announced inside a search or a probe.
}

## What kind of object a StackItem is.
enum StackKind { SPELL, ABILITY, TRIGGER }


## Pretty name for a step — used in the game log and by UIs.
static func step_name(step: int) -> String:
	var names := {
		Step.UNTAP: "Untap", Step.UPKEEP: "Upkeep", Step.DRAW: "Draw",
		Step.MAIN1: "First Main",
		Step.COMBAT_BEGIN: "Beginning of Combat",
		Step.DECLARE_ATTACKERS: "Declare Attackers",
		Step.DECLARE_BLOCKERS: "Declare Blockers",
		# The 1997 Combat Bar's own two names for the damage pair
		# (`@CUECARD_PHASEBAR`, Program/UIStrings.txt:706): "Resolve 1st
		# strike damage" and "Resolve normal damage".
		Step.FIRST_STRIKE_DAMAGE: "First-Strike Damage",
		Step.COMBAT_DAMAGE: "Combat Damage", Step.COMBAT_END: "End of Combat",
		Step.MAIN2: "Second Main",
		Step.END: "End Step", Step.CLEANUP: "Cleanup",
	}
	return names.get(step, "Unknown")


## True when [param step] belongs to the combat phase.
static func is_combat_step(step: int) -> bool:
	return step >= Step.COMBAT_BEGIN and step <= Step.COMBAT_END


## True when [param step] is a main phase (the only time sorcery-speed
## spells and lands may be played, and only with an empty stack).
static func is_main_step(step: int) -> bool:
	return step == Step.MAIN1 or step == Step.MAIN2


## The five PHASES a turn is made of under the modern rules (CR 500.1).
## Our Step enum is flat and phases are implicit (see its comment); this
## names them. The 1997 ruleset does several things per PHASE where modern
## rules do them per STEP — emptying the mana pool and checking for a dead
## player, both of which RulesOptions can switch to the 1997 shape — but
## its phases are not these: see [enum Phase1997] below, which is what
## those two forks read (review 2026-10-21).
enum Phase { BEGINNING, PRECOMBAT_MAIN, COMBAT, POSTCOMBAT_MAIN, ENDING }


## Which phase [param step] belongs to.
static func phase_of(step: int) -> int:
	if step <= Step.DRAW:
		return Phase.BEGINNING
	if step == Step.MAIN1:
		return Phase.PRECOMBAT_MAIN
	if is_combat_step(step):
		return Phase.COMBAT
	if step == Step.MAIN2:
		return Phase.POSTCOMBAT_MAIN
	return Phase.ENDING


## THE 1997 PHASES, which is what the 1997 forks mean by "the end of each
## phase" (RulesOptions.pool_empties_on_attack, .life_checked_at_phase_end).
## The manual names six (p.60, docs/glossary-1997.md §3): *"1) Untap
## 2) Upkeep 3) Draw 4) Main 5) Discard 6) Cleanup"* — so Untap, Upkeep and
## Draw are a phase EACH, where the modern map above lumps them into one
## beginning phase. The owner's ruling of 2026-10-21 on the whole-project
## review (engine-3): *"as separate phases!"*. Main stays the three parts
## the Phase Bar draws, with combat ONE of them (the ruling of 2026-08-31:
## the pool empties "at the beginning and end of an attack", p.176), and
## our END and CLEANUP are the one phase the Phase Bar's broom stands for.
enum Phase1997 { UNTAP, UPKEEP, DRAW, MAIN_PRECOMBAT, MAIN_COMBAT,
	MAIN_POSTCOMBAT, CLEANUP }


## Which 1997 phase [param step] belongs to ([enum Phase1997]).
static func phase_of_1997(step: int) -> int:
	match step:
		Step.UNTAP:
			return Phase1997.UNTAP
		Step.UPKEEP:
			return Phase1997.UPKEEP
		Step.DRAW:
			return Phase1997.DRAW
		Step.MAIN1:
			return Phase1997.MAIN_PRECOMBAT
		Step.MAIN2:
			return Phase1997.MAIN_POSTCOMBAT
	if is_combat_step(step):
		return Phase1997.MAIN_COMBAT
	return Phase1997.CLEANUP
