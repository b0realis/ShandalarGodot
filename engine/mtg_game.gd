class_name MtgGame
extends RefCounted
const OBJECT_COSTS := preload("res://engine/additional_object_costs.gd")
const X_PAYMENT := preload("res://engine/x_payment.gd")
## The duel: two players, the turn structure, the stack, priority, combat,
## and — crucially — EVERY rule-relevant mutation of game state.
##
## Design contract (the most important sentence in the engine):
## [b]All game-state changes go through this class.[/b] Effects, abilities
## and card files never touch zones, life totals or characteristics
## directly; they call the mutation helpers here (deal_damage, draw_cards,
## destroy, ...). That single rule is what keeps the engine auditable,
## loggable, and later network/replay-able.
##
## How a UI, an AI, or a test drives a game — the public API:
##   setup(...)              build players and decks
##   start()                 begin turn 1
##   begin_from_position(p)  or begin turn 1 from a hand-built position
##                           (Magic Battle's Test hands, [DuelPosition])
##   play_land / tap_for_mana / cast_spell / activate_ability
##   declare_attackers / declare_blockers
##   pass_priority           advances resolution and, eventually, the turn
## The engine is fully synchronous: each call completes all its
## consequences (triggers, state-based actions, step advancement) before
## returning. Signals mirror everything for presentation layers; a headless
## test needs none of them.
##
## Error handling: action methods return String — "" on success, else a
## human-readable refusal ("can only cast sorceries in your main phase").
## UIs show refusals verbatim; tests assert on them. Nothing throws.
##
## Scope notes (the full list is docs/ROADMAP.md; card-scoped deviations are
## docs/simplified-cards.md, and docs/mechanics.md catalogues what IS
## implemented): the end-step and end-of-combat pools are turn-based
## actions rather than stacked delayed triggers (the ones that must outlive
## their source use [member delayed_triggers], which are real ones), and
## the CR 613 layer passes have no GENERAL dependency analysis (layer 4's
## land-type dependency is resolved in two waves and by
## [method ContinuousEffects._ordered_readers]). Each has its row in
## docs/ROADMAP.md and is marked SIMPLIFIED: inline at the exact spot a
## future implementation replaces. The cleanup step does give priority
## when CR 514.3a says so ([method _cleanup_triggers]). Ante, first
## strike, regeneration, protection, banding, phasing, poison, copying and
## multi-blocker combat all DO exist — this comment used to say otherwise,
## which is why it now names the docs instead.

# ------------------------------------------------------------------ signals --
# Presentation hooks. The engine never depends on anyone listening.

## A game event happened (also offered to triggered abilities).
signal event_occurred(event: GameEvent)
## A seat was asked a MID-RESOLUTION question and it has been answered —
## by the player if [member PlayerChoice.answered_by_player], otherwise by
## a heuristic on their behalf (docs/duel-todo.md §1.3).
signal choice_requested(choice: PlayerChoice)
## CR 701.16 / 701.20: explicit rule-authorized looks and reveals. Names only;
## viewer -1 means public. A networking UI must filter the audience itself.
signal information_revealed(viewer: int, title: String, names: Array)
## A line was added to the game log, with its [member log_meta] entry —
## the turn and step it was written in, the seat and the card it is about.
signal log_appended(line: String, meta: Dictionary)
## Some state changed; UIs should refresh. Coarse by design.
signal state_changed
## The game ended. winner_id is 0 or 1.
signal game_ended(winner_id: int)

## The key in a combat-damage split that means THE DEFENDING PLAYER rather
## than a creature — trample's spill-over (CR 702.19b). No instance ever
## has id -1, so a split is a plain {id: points} dictionary either way.
const DAMAGE_TO_PLAYER := -1

# -------------------------------------------------------------------- state --

var players: Array[MtgPlayer] = []
var stack: Array[StackItem] = []

## One DecisionAgent per seat for mid-resolution choices (see that class).
## setup() fills these with defaults; set_agent replaces one (the AI does).
var agents: Array[DecisionAgent] = []
var continuous := ContinuousEffects.new()
var combat := CombatState.new()
## Turn-long, incarnation-bound pairs, including reassigned blockers. Unlike
## combat.blocks this survives deaths and combat ending (Venomous Breath).
var combat_pair_history: Array[Dictionary] = []

## THE RULES FORKS — where the 1997 ruleset (which the original enforced,
## manual p.108) and modern Magic disagree. Each is a switch, defaulting
## to the modern answer; the Options screen drives them and the duel
## screen hands them here. See RulesOptions for the full table.
var rules := RulesOptions.new()

## Deterministic randomness: every shuffle/coin flip uses this RNG, so a
## seed reproduces a game exactly (vital for bug reports and AI training).
var rng := RandomNumberGenerator.new()

var turn_number := 0
var active_player := 0
## Index into _turn_steps; see [method current_step].
var _step_index := 0
## Per-turn phase sequence. Extra combats insert their own main phase
## without starting a turn, untapping lands or granting another land play.
var _turn_steps: Array = Mtg.STEP_ORDER.duplicate()
var priority_player := 0
var _passes := 0

## Combat flow gates: when true, the named declaration must happen before
## priority actions are accepted.
var awaiting_attackers := false
var awaiting_blockers := false

## THE DISCARD PHASE (docs/duel-todo.md §1.1). True while the cleanup step
## is held open waiting for the active player to choose which cards to
## discard down to their maximum hand size. Only ever set for a seat whose
## agent asked to be consulted ([method DecisionAgent.wants_to_choose_discard]);
## every other seat's agent answers and the turn never stops.
## Cleared by [method discard_to_hand_size], which then finishes cleanup.
var awaiting_discard := false

## How many cards [member awaiting_discard] is waiting for. 0 when it isn't.
var discard_count := 0

## COMBAT DAMAGE ASSIGNMENT (docs/duel-todo.md §1.4, §6.9). True while a
## combat damage step is held open waiting for one seat to divide one
## attacker's (or blocker's) damage — the original's
## `%s: Assign damage to blockers, %d points left` loop. Only ever set for
## a seat whose agent asked to be consulted
## ([method DecisionAgent.wants_to_assign_combat_damage]).
## [method damage_assignment_request] says what it is waiting for;
## [method assign_combat_damage] answers it.
var awaiting_damage_assignment := false

var game_over := false
var winner := -1

## True when the game ended in a DRAW rather than a win (CR 104.4 —
## Divine Intervention). [member winner] stays -1 in that case.
var is_draw := false

## Extra turns queued by Time Walk-style effects: player ids, taken in
## order before the turn passes normally (CR 500.7).
var extra_turns: Array[int] = []
## Extra-turn riders travel with their exact queued turn, not simply the
## player's next turn. Skipping that turn also skips its end-step rider.
var extra_turn_losses := {}
var _pending_extra_turn_loss: CardInstance = null
var _resume_after_extra := -1
var next_turn_statics: Array[Dictionary] = []
var skip_combat_this_turn := false # derived by continuous effects
var foreign_land_mana: Array[int] = [] # derived permission until cleanup

## CR 101.1 / Piracy: permission to activate a foreign land's TAP mana
## ability is not control and cannot pay a sacrifice of that foreign land.
func may_tap_foreign_land(pid: int, inst: CardInstance, index := -1) -> bool:
	if inst.zone != Mtg.Zone.BATTLEFIELD or not inst.is_land() or inst.controller_id == pid or not foreign_land_mana.has(pid): return false
	for n in inst.cur_mana_abilities.size():
		if index >= 0 and index != n: continue
		var ability: ManaAbility = inst.cur_mana_abilities[n]
		if ability.activation_zone == Mtg.Zone.BATTLEFIELD and ability.taps_source and not ability.sacrifice_source: return true
	return false

## Resolve the actual player's version of a mana ability.
func mana_ability_for(pid: int, inst: CardInstance, index: int) -> ManaAbility:
	var ability: ManaAbility = inst.cur_mana_abilities[index]
	# Deep Water requires its player to tap a land they control. Piracy
	# satisfies neither half for that player; land-wide replacements remain.
	if pid != inst.controller_id and ability.controller_replacement and ability.unreplaced_ability != null:
		ability = ability.unreplaced_ability
		if not inst.cur_land_mana_replacements.is_empty():
			# Contamination's "and amount" stays fixed (Pack 10 E8).
			var color: int = inst.cur_land_mana_replacements[0]
			ability = ability.forcing_color(color, false, false, ManaAbility.land_fixed_amount(inst, color))
	return ability


## Has [param inst]'s mana ability [param index] an activation left this
## turn ("Activate only once each turn" — Wall of Roots)? Always true for
## an ability with no such limit. Read by tap_for_mana and ManaPlanner.
func mana_ability_ready(inst: CardInstance, index: int) -> bool:
	if index < 0 or index >= inst.cur_mana_abilities.size():
		return false
	var ability: ManaAbility = inst.cur_mana_abilities[index]
	return ability.max_per_turn <= 0 \
		or int(inst.ability_uses.get("mana:%d" % index, 0)) < ability.max_per_turn


## CR 500.8: an additional combat followed by a main phase goes directly
## after THIS main phase. Repeated resolutions insert repeated pairs.
func add_combat_after_current_main() -> void:
	if current_step() not in [Mtg.Step.MAIN1, Mtg.Step.MAIN2]: return
	_rec(self, &"_turn_steps")
	var extra := [Mtg.Step.COMBAT_BEGIN, Mtg.Step.DECLARE_ATTACKERS, Mtg.Step.DECLARE_BLOCKERS,
		Mtg.Step.FIRST_STRIKE_DAMAGE, Mtg.Step.COMBAT_DAMAGE, Mtg.Step.COMBAT_END, Mtg.Step.MAIN2]
	for n in extra.size(): _turn_steps.insert(_step_index + 1 + n, extra[n])
	log_line("An additional combat and main phase follow this main phase")

## Fog: all combat damage this turn is prevented. Cleared at cleanup.
var combat_damage_prevented := false

## THE DAMAGE-PREVENTION WINDOW's queue (docs/duel-todo.md §6.8): the
## [DamagePacket]s that have been PLANNED but not yet landed, which is
## what the players get to point a prevention effect at. Empty except
## while a window is open, so nothing reads it in a duel played under the
## modern default (`RulesOptions.damage_prevention_window`).
var damage_pending: Array[DamagePacket] = []

## THE DAMAGE REPLACEMENT SUITE (Pack 8) — `engine/damage_replacements.gd`
## holds the rules; these are its state. [member damage_effects] are the
## effects a resolved spell or ability created ("the next time a source of
## your choice would deal damage ...", Reflect Damage, Blind Fury,
## Zhalfirin Crusader's points), journaled whole before any entry changes;
## [member static_damage_effects] are DERIVED — rebuilt every recalculation
## by the statics that write them (Benevolent Unicorn, Lichenthrope; see
## [method add_static_damage_effect]). Both are offered as gates of kind
## `&"fx"` in the two CR 616.1 walks.
const DAMAGE_FX := preload("res://engine/damage_replacements.gd")
var damage_effects: Array[Dictionary] = []
var static_damage_effects: Array[Dictionary] = []
var _next_damage_effect_id := 1
## ONE DAMAGE EVENT, numbered (see `engine/damage_replacements.gd`): the
## unit a "the next time ..." shield is used up by. Bumped by
## [method _begin_damage_event]; [member _damage_event_item] is the stack
## object whose resolution the current event belongs to, so one spell's
## damage to several victims is one event (CR 608.2).
var _damage_event_serial := 0
var _damage_event_item: StackItem = null

## Caps on how many permanents of a kind a player may UNTAP during their
## untap step (Smoke, Winter Orb, Damping Field): keys "creature",
## "land", "artifact" -> maximum. Absent = no cap. Rebuilt from scratch
## by the continuous pipeline on every recalculation (statics write it
## through [method cap_untaps]). WHICH permanents untap under a cap is the
## controller's choice, asked in the untap step ([method _untap_step]).
var untap_caps: Dictionary = {}
## Which card set each cap — the name the untap step's "Select creature to
## untap." question wears (see [method cap_untaps]).
var untap_cap_sources: Dictionary = {}


## Cap how many permanents of [param kind] ("creature" / "land" /
## "artifact") each player untaps in their untap step (Smoke, Winter Orb,
## Damping Field). Called from a static on every recalculation; the
## tightest cap wins when two locks name the same kind.
func cap_untaps(kind: String, cap: int, source: CardInstance) -> void:
	var current: int = int(untap_caps.get(kind, -1))
	if current >= 0 and current <= cap:
		return
	untap_caps[kind] = cap
	untap_cap_sources[kind] = source.data.card_name

## "Each player chooses artifact, creature, or land during their untap
## step. That player can untap only permanents of the chosen type this
## step" (Storage Matrix — Pack 10 E9, CR 502.3): {source instance id: its
## name}, one entry per effect, each asked as its own question by
## [method _untap_step]. DERIVED like [member untap_caps]: cleared by every
## recalculation and rebuilt by the statics that call
## [method restrict_untap_to_chosen_kind].
var untap_kind_choices: Dictionary = {}

## The kinds the untap-step question offers, in its order (Oracle's).
const UNTAP_KIND_LABELS: Array[String] = ["Artifact", "Creature", "Land"]
const UNTAP_KINDS: Array[String] = ["artifact", "creature", "land"]


## Register [param source]'s "choose artifact, creature, or land — untap
## only that kind" for every player's untap step. Called from a static on
## every recalculation while its condition holds (the Matrix's own "as long
## as this artifact is untapped" is the card's test).
func restrict_untap_to_chosen_kind(source: CardInstance) -> void:
	untap_kind_choices[source.id] = source.data.card_name

## Player ids allowed to play ANY number of lands this turn (Fastbond).
## Rebuilt from scratch every recalculation.
var unlimited_land_plays: Dictionary = {}
var extra_land_plays: Dictionary = {}

func land_drop_available(pid: int) -> bool:
	return unlimited_land_plays.has(pid) or players[pid].lands_played_this_turn < 1 + int(extra_land_plays.get(pid, 0))

## Instance ids condemned to be destroyed at the beginning of the next
## end step (Berserk's attacker, Stone Giant's flier). Processed and
## cleared when the END step begins.
var _end_step_doom: Array[int] = []

## The subset of [member _end_step_doom] whose destruction only happens if
## the creature ATTACKED this turn (Berserk). Instance id -> true.
var _end_step_doom_if_attacked: Dictionary = {}

## The mirror clause: "destroy it at the beginning of the next end step if
## it DIDN'T attack this turn" (Nettling Imp).
var _end_step_doom_unless_attacked: Dictionary = {}

## The subset of [member _end_step_doom] that is SACRIFICED rather than
## destroyed at the end step (Dragon Whelp's fourth breath). A sacrifice
## can't be regenerated and ignores indestructible (CR 701.17).
## Instance id -> Array of sacrificers: -1 "its controller", or the player
## id who must still control it (see [method doom_at_next_end_step]).
var _end_step_doom_sacrifice: Dictionary = {}

## Instance id -> the battlefield timestamp ([member CardInstance.layer_timestamp])
## of the OBJECT each [member _end_step_doom] entry condemned. An id survives
## a zone change and the object does not (CR 400.7): a Rocket Launcher
## bounced and recast the same turn is a new object, and the old doom must
## not destroy it (bug pass 2026-10-03).
var _end_step_doom_stamps: Dictionary = {}

## Tokens queued to be created at the beginning of the next end step
## (Rukh Egg's bird), as {controller: int, data: CardData}.
var _end_step_tokens: Array = []

## DELAYED TRIGGERED ABILITIES (CR 603.7) — "at the beginning of your next
## upkeep, ...", created by a resolving spell or ability and living on the
## GAME rather than on the object that made them, so they survive that
## object leaving (CR 603.7a: Hazezon Tamar exiled in response still
## raises his sandstorm; Nafs Asp's debt outlives the Asp). Each entry is
## {id, trigger: TriggeredAbility, controller, source: CardInstance,
## repeats, memory: Dictionary, desc, settle_cost: ManaCost, settle_by} —
## see [method schedule_delayed_trigger]. Fired by [method dispatch_event]
## in APNAP order with the battlefield's triggers; a once-only entry
## leaves the queue as it triggers (CR 603.7c), a repeating one ("at the
## beginning of each of your upkeeps for the rest of the game") stays.
var delayed_triggers: Array[Dictionary] = []
var _next_delayed_id: int = 1

## Caps on how many creatures may be declared as attackers / blockers
## this combat (Caverns of Despair). 0 = no limit. Rebuilt from scratch
## by the continuous pipeline on every recalculation, so a static that
## imposes the cap can come and go.
var max_attackers: int = 0
var max_blockers: int = 0

## Land subtypes whose landwalk is currently NULLIFIED — "creatures with
## <X>walk can be blocked as though they didn't have <X>walk" (Undertow,
## Deadfall, Great Wall, Quagmire, Crevasse, Gosta Dirk, Ur-Drago, Lord
## Magnus). Rebuilt from scratch by the continuous pipeline on every
## recalculation; consulted by CombatState.block_illegality. Kept OUT of
## cur_landwalk because the printed effect changes the blocking rules,
## not the creature's abilities.
var nullified_landwalk: Dictionary = {}

## Instance ids condemned to die when this combat ends ("destroy that
## creature at end of combat" — Cockatrice, Thicket Basilisk, Venom).
## Processed and cleared on entering the end-of-combat step; regeneration
## applies (it is a destruction).
var _end_of_combat_doom: Array[int] = []
## The same CR 400.7 guard for [member _end_of_combat_doom]: id -> stamp.
var _end_of_combat_doom_stamps: Dictionary = {}

## Control changes that end at cleanup ("gain control of that creature
## until end of turn" — Disharmony). Entries are {instance_id, owner_pid}.
var _control_until_eot: Array[Dictionary] = []
var _control_layers: Dictionary = {}
var deaths_this_turn: Array[Dictionary] = []
## Every CARD put into a graveyard from the battlefield this turn, whatever
## it was as it left — {id, entry} with the graveyard visit
## ([member CardInstance.graveyard_entry]) it began. "Creature cards in your
## graveyard that were put there from the battlefield this turn" (No Rest
## for the Wicked) reads the card AS IT IS in the graveyard, so a creature
## card that left as an enchantment (Soul Sculptor) or an Aura (a Licid)
## counts, though it never DIED as a creature ([member deaths_this_turn]
## has only those; campaign 2026-12-02). Emptied at cleanup.
var graveyard_from_battlefield_this_turn: Array[Dictionary] = []
var _next_prevention_receipt := 1
## Last-known death listeners for a simultaneous move/destruction batch.
var _departure_batch: Array[Dictionary] = []
## THE VICTIM SIDE OF A SIMULTANEOUS DAMAGE EVENT (CR 510.2, 120.3): one
## row per creature or player dealt damage inside the open
## [method begin_simultaneous] bracket, {to_instance? / to_player?, stamp,
## amount, sources, packets, is_combat}, summed as the packets land and
## dispatched as ONE [constant Mtg.EventType.WAS_DEALT_DAMAGE] each by
## [method _flush_damage_received]. Empty outside a bracket.
var _damage_received_batch: Array[Dictionary] = []
## THE SOURCE SIDE of the same event (the bug campaign c12, h3-8): one row
## per source that dealt damage inside the open bracket, {source, stamp,
## amount, packets, to_instances, to_players, is_combat}, dispatched as ONE
## [constant Mtg.EventType.SOURCE_DEALT_DAMAGE] each by
## [method _flush_damage_dealt]. Empty outside a bracket.
var _damage_dealt_batch: Array[Dictionary] = []
var _refreshing_control := false
const CONTROL_LAYERS := preload("res://engine/core/control_layers.gd")

## "Creatures can't attack this turn" (Festival). Checked by
## declare_attackers, cleared at cleanup.
var no_attacks_this_turn: bool = false

## Player ids for whom "attacking doesn't cause creatures you control to
## tap this combat" (Johan). Set by a card, read by
## [method declare_attackers], cleared when the combat phase ends — the same
## moment the until-end-of-combat effects expire (CR 700.5).
## The value is the id of the permanent whose condition must still hold as
## the attackers are declared ("...if Johan is untapped", judged then, not
## when the offer resolved — bug pass 2026-10-03); a plain `true` is an
## unconditional grant.
var attacks_without_tapping: Dictionary = {}


## Does [member attacks_without_tapping] spare [param pid]'s attackers from
## tapping RIGHT NOW? An entry naming a permanent applies only while that
## permanent is on the battlefield and untapped (Johan).
func _attacks_without_tapping_now(pid: int) -> bool:
	if not attacks_without_tapping.has(pid):
		return false
	var held: Variant = attacks_without_tapping[pid]
	if held is bool:
		return bool(held)
	var anchor := find_instance(int(held))
	return is_present(anchor) and not anchor.tapped   # CR 702.26b


## "Instead of declaring blockers, blocks are assigned at random this turn"
## (Camouflage). Set by the spell, honoured by declare_blockers, cleared at
## cleanup.
var camouflage_this_turn: bool = false

## DELAYED end-of-combat ACTIONS (Glyph of Doom's "at this turn's next end
## of combat, destroy all creatures that were blocked by that creature this
## turn"). Each entry is a Callable(game: MtgGame) -> void, run once when
## the end-of-combat step begins and then dropped. Independent of any
## permanent — the effect that scheduled it may be long gone (CR 603.7a).
var _end_of_combat_actions: Array[Callable] = []

## Delayed actions to run at the beginning of the next END STEP — the
## end-step twin of [member _end_of_combat_actions]. Rakalite.
var _end_step_actions: Array[Callable] = []
## "At the beginning of the next cleanup step, ..." (Bounty of the Hunt,
## Thawing Glaciers, the Mirage flash riders' sacrifice). Each entry is
## {"action": Callable(game) -> void, "source": CardInstance or null,
## "controller": int, "desc": String} — see [method
## schedule_cleanup_action]. Like the end-step actions these outlive their
## source and are journaled; unlike them they are DELAYED TRIGGERS that use
## the stack (CR 514.3a — [method _cleanup_triggers]).
var _cleanup_actions: Array[Dictionary] = []

## "You may cast <these> spells this turn as though they had flash"
## (Winding Canyons, CR 702.8a/601.3): {"player", "filter":
## Callable(game, inst) -> bool, "desc"}. Emptied at cleanup (CR 514.2).
## See [method grant_flash].
var flash_permissions: Array[Dictionary] = []

## Until-end-of-turn PLAY bans (Solfatara's "can't play lands this turn",
## Abeyance's "can't cast instant or sorcery spells"): {"player", "filter":
## Callable(game, pid, data: CardData) -> bool, "desc"}; read by
## [method play_banned] beside the battlefield statics' CardData.play_ban.
var floating_play_bans: Array[Dictionary] = []

## Until-end-of-turn ACTIVATION bans (Abeyance's "can't activate abilities
## that aren't mana abilities"): {"player" (-1 = everyone), "filter":
## Callable(game, pid, inst, ability, is_mana) -> bool, "desc"}; read by
## [method activation_ban_reason] beside CardData.activation_ban.
var floating_activation_bans: Array[Dictionary] = []

## Stack objects whose targets are locked but whose BECAME_TARGET events
## have not been dispatched yet — a trigger (whose targets a human seat may
## still be naming) and a copy (whose controller may still re-aim it, CR
## 707.10c). Flushed the next time a player would receive priority (CR
## 603.3) by [method _flush_target_announcements].
var _target_announcements: Array[StackItem] = []

## Monotonic id of each flash-rider cast — "the permanent it becomes"
## (CR 400.7) is the instance that carries the same id in its memory.
var _flash_cast_serial := 0

## Delayed actions to run at the beginning of one player's NEXT main phase.
## Each entry is {"player": int, "action": Callable}. Mana Drain's "at the
## beginning of your next main phase, add {C} equal to that spell's mana
## value" is the pool's only user.
var _next_main_actions: Array[Dictionary] = []

## Delayed actions to run during one player's NEXT untap step that happens,
## as their permanents untap (CR 502.3) — {"player", "action":
## Callable(game) -> void, "source": instance id or -1, "stamp"}. See
## [method schedule_untap_step_action] (Undiscovered Paradise). Journaled.
var _untap_actions: Array[Dictionary] = []

## "Whenever <that creature> is dealt damage this turn, you gain that much
## life" (Glyph of Life). Entries are {instance_id: int, controller: int,
## attackers_only: bool}; MtgGame.deal_damage pays them out. Cleared at
## cleanup — the watch is for this turn only.
var life_on_damage_watchers: Array[Dictionary] = []

## How much damage each SOURCE has dealt this turn, by instance id. The
## bookkeeping CardInstance.damaged_by_this_turn always wanted but never
## had (docs/ROADMAP.md): "half the damage dealt by one of those sorcery
## spells this turn" (Backdraft) is a question about amounts, not sources.
## Cleared at cleanup.
var damage_dealt_this_turn: Dictionary = {}

## Floating "when this creature dies this turn, ..." watches — the delayed
## dies-trigger the engine has no stack object for (CR 603.7a; see
## docs/ROADMAP.md). Each entry is {"instance_id": int,
## "callback": Callable(game, dead: CardInstance)}. Fired by
## _move_to_graveyard when that object actually DIES, then dropped;
## whatever is left is cleared at cleanup. Reincarnation is the pool's
## first user.
var death_watchers: Array[Dictionary] = []

## The death watches whose creature has died and whose callback has yet to
## run: {"callback": Callable(game, dead), "dead": CardInstance}. Filled by
## _move_to_graveyard, emptied by [method _run_due_death_watches] once the
## departure — and any batch of simultaneous ones — is complete (review
## 2026-11-21). Journaled with [member death_watchers].
var _due_death_watches: Array[Dictionary] = []
var _running_death_watches := false


## Floating "whenever this creature deals damage to a creature this turn,
## ..." watches (Runesword). Each entry is {"source_id": int,
## "callback": Callable(game, source, victim, amount)}. Fired by
## _land_damage_impl as the damage is marked, so the victim is still on the
## battlefield; cleared at cleanup.
var damage_watchers: Array[Dictionary] = []


## Watch damage [param inst] DEALS to creatures this turn (Runesword).
func watch_damage_dealt(inst: CardInstance, callback: Callable) -> void:
	if inst == null:
		return
	_rec(self, &"damage_watchers")
	damage_watchers.append({"source_id": inst.id, "source_stamp": inst.layer_timestamp, "callback": callback})


## Watch for [param inst] dying THIS TURN and run [param callback] when it
## does — "when that creature dies this turn, ..." (Reincarnation). The
## watch outlives whatever placed it, which is the point (CR 603.6d).
func watch_death(inst: CardInstance, callback: Callable) -> void:
	if inst == null:
		return
	# The stamp pins the watch to THIS object (CR 400.7): the same card
	# bounced and replayed is a new creature (bug pass 2026-10-03).
	death_watchers.append({"instance_id": inst.id, "stamp": inst.layer_timestamp,
		"callback": callback})

## How many creatures DIED this turn (Khabál Ghoul, Osai Vultures,
## Scavenging Ghoul read it). Reset at cleanup with the other per-turn
## bookkeeping.
var creatures_died_this_turn := 0

## The CardData of every spell cast THIS TURN, per player id — index 0 is
## player 0's list, in casting order. Cards that count what has been cast
## (Ichneumon Druid's "other than the first instant spell that player
## casts each turn") read it; appended by cast_spell, cleared at cleanup.
var spells_cast_this_turn: Array = [[], []]

var log_lines := PackedStringArray()
## THE LOG'S SECOND COLUMN, one Dictionary per line of [member log_lines],
## index for index: what a reader cannot parse back out of the prose.
## `turn` and `step` (a [enum Mtg.Step], -1 before the first turn) place
## the line; `pid` is the seat the line is about (-1 for none — derived
## from the sentence when the writer did not say, see [method log_line]);
## `kind` names the sentence's shape where a reader wants to tell casts
## from consequences ("turn", "cast", "play", "activate", "trigger",
## "resolve", "draw", "attack", "block", "damage", "end", or ""); `card`
## and `colors` name the card the line is about and its colour mask (a
## basic land carries the colour it taps for), so a viewer can letter the
## name in the card's own colour. The duel log window and the running
## log file both read it; the engine itself never does.
## A PRIVATE line (hidden information — a tutored card, a card put back on
## top of a library; see [method log_line]) also carries `private_to`, the
## one seat that may read the line as written, and `public`, the sentence
## every other viewer is shown instead; its `card` is "" and `colors` 0.
## The two keys are absent from every public line (bug pass 2026-10-03).
var log_meta: Array[Dictionary] = []

# ------------------------------------------------- the mid-resolution ask --
#
# docs/duel-todo.md §1.3. The engine asks 81 questions in the middle of a
# resolution ("Pay {U} to keep Stasis?", "Choose a color", "Sacrifice an
# Island") and, being synchronous, cannot wait for a dialog.
#
# THE ANSWER IS A PRE-FLIGHT, NOT AN AWAIT (see [method _preflight]): a
# resolution that a human seat has an unanswered question in is RUN TWICE.
# The first run is a PROBE over a [GameSnapshot] — it is rewound, so nobody
# sees it — and all it is for is finding out what the card asks. The engine
# then HOLDS THE RESOLUTION OPEN on [member awaiting_choice], exactly as it
# already holds the turn open for attackers, blockers, the discard phase and
# the damage division, and the UI answers at leisure. The real run then
# resolves the card with the player's own answers parked on their agent.
#
# Every question is also filed here regardless, so a UI can show what was
# decided for the player when no one was asked.

## Every question asked this game, oldest first.
var choice_log: Array[PlayerChoice] = []

## The subset a seat that wanted to answer for itself did not answer — the
## honest ledger of what the referee decided on a human's behalf.
var unanswered_choices: Array[PlayerChoice] = []

## What each CARD asked the last time it resolved and asked anything, by
## card name. This is what lets a UI see a question coming: nearly every
## question in this pool is asked by an upkeep trigger that asks the same
## thing every turn.
var choice_history: Dictionary = {}

## The card whose resolution is running right now, "" outside one.
var _resolving_source := ""
var _resolving_choices: Array[PlayerChoice] = []

## The chosen targets of the object being resolved right now, flat and in
## slot order — read by cards through [method current_targets], set and
## restored by [method _run_effects] and by the TRIGGER branch of
## [method _run_item] (a targeted trigger's one target) alone.
var _resolving_targets: Array = []

## How many targets the targeting effect resolving right now was CHOSEN
## with, the ones that have since become illegal included — read by cards
## through [method chosen_target_count], set and restored around each
## effect by [method _run_effects_impl] alone. 0 outside one.
var _resolving_chosen := 0

## The MODE of the modal trigger being resolved right now
## (TriggeredAbility.modal; [member StackItem.mode]) — read by cards through
## [method current_mode], set and restored by the TRIGGER branch of
## [method _run_item] alone. 0 outside one.
var _resolving_mode := 0
var _resolving_delayed: Dictionary = {}

## WHAT THE COST OF THE ABILITY BEING RESOLVED ATE
## ([member StackItem.cost_paid]), for the duration of that resolution.
## Saved and restored around every item exactly as [member _resolving_targets]
## is, so a resolution nested inside another one (a copy, a trigger that
## resolves mid-resolution) cannot read the outer item's record. Cards ask
## through [method cost_paid].
var _resolving_cost: Dictionary = {}

## Who CONTROLS the object being resolved right now, -1 outside a
## resolution. "A spell or ability an opponent controls causes you to
## discard this card" (Psychic Purge) is the one question that needs it.
var _resolving_controller: int = -1

## The stack object being resolved right now — already popped off
## [member stack], so [method find_stack_item] cannot see it — null
## outside a resolution. A spell that copies ITSELF as it resolves (Chain
## Lightning's rider) reads its own targets, mode and X from here.
var _resolving_item: StackItem = null
## The trigger whose targets [method _trigger_target_candidates] is ranking
## for its controller, or null — read by [method controller_acting_for].
var _ranking_item: StackItem = null
## The trigger whose context [method _push_trigger] is capturing, or null —
## read by [method controller_acting_for].
var _capturing_item: StackItem = null

## OPT IN to the pre-flight. Off by default, so the AI, the heuristic agent
## and every headless test resolve exactly as they always did; the DuelScreen
## turns it on because it has somewhere to put the question. A seat still has
## to say [method DecisionAgent.wants_to_be_asked] for anything to happen.
var interactive_choices := false

## The question a resolution is being HELD OPEN for, null when none. While
## it is set the item is back on top of the stack, untouched, and every
## action is refused until [method answer_choice] arrives — the same
## contract as awaiting_attackers / awaiting_discard.
var awaiting_choice: PlayerChoice = null

## True while a probe resolution is running: its log lines, its events, its
## state signals and its choice ledger are all suppressed, because the whole
## run is about to be rewound and a listener's reaction cannot be.
var _probing := false
## Presentation-only scratch during preflight, not rules state or an AI input.
var _probe_information: Array = []
## True while [method forecast_damage] runs (the bug campaign c12, h3-2).
## The forecast reads the PUBLIC board, so a face-down Illusionary Mask
## creature stays the nameless 2/2 everyone sees: [method turn_face_up]
## and [method _turn_face_up_quietly] leave it face down, and the AI's
## answer never depends on the card under the mask (docs/fair-play.md).
## Until then the forecast's own damage turned it up and read it: a masked
## Shivan Dragon blocking a Hill Giant was forecast to live, as a 5/5.
var _forecasting := false
## THE SEARCH'S OWN TARGET FOR A TRIGGER (2026-10-19, the AI's loop finder,
## `engine/ai/card_combos.gd`). A probe answers a trigger's target with the
## ranked first ([method _probe_target]) — the answer of a seat that is not
## asked. A loop search needs the other answer as well: a Man-o'-War cast
## free under Aluren returning ITSELF to its owner's hand is the whole loop,
## and the ranking puts the opponent's creature, or our cheapest one, first.
## A search sets this to `func(game, item: StackItem, refs: Array[TargetRef])
## -> TargetRef` for the length of its walk and clears it after; null, or an
## answer that is not one of the refs, keeps the ranked first. Read ONLY in
## probe mode, so a real duel never sees it, and never journaled: it is the
## walk's setting, not game state.
var probe_target_pick: Callable = Callable()

## A HOST'S HOLD ON A RESOLUTION (Shahrazad's sub-battle, [Subgame]):
## `func(game: MtgGame, item: StackItem) -> PlayerChoice`, asked by
## [method _resolve_top] before the top object resolves FOR REAL — never in
## a probe, never in a search. A [PlayerChoice] back holds the resolution
## open on it, exactly as a pre-flight question does (every action is
## refused until [method answer_choice], which asks again); null lets the
## object resolve. Set by a front end that can host what the object needs
## ([method Subgame.host]); unset, as in every headless duel, nothing is
## ever held by it. The front end's setting, not game state: never
## journaled.
var resolution_gate: Callable = Callable()

## THE LOOP LIMIT (2026-10-19, [QoL]). The owner: *"Yes all infinity loops
## should be accompanied by a message - You created and infinity loop -
## stopping at 1000 steps. And lets stop these loops at 1000 steps so no
## freeze can happen!"*
##
## Every spell cast, every ability activated (mana abilities too) and every
## triggered ability put on the stack is a STEP of [member loop_steps],
## counted afresh in each step of the turn ([method _enter_step]). The
## [constant LOOP_LIMIT]th stops the loop for the rest of that step: a cast
## or an activation is refused with [constant LOOP_REFUSAL], and no new
## triggered ability goes on the stack — which is what ends a MANDATORY
## loop, one that needs nobody's input. What is already on the stack
## resolves or is passed as usual, the game moves on, and the next step
## starts clean. The line "<Name> created an infinite loop — stopping at
## 1000 steps." goes into the log (kind `loop_limit`, the looping seat's
## pid), and the duel screen shows it — "You created ..." to the player who
## did it.
##
## A DELIBERATE DEPARTURE from the comprehensive rules: a mandatory loop no
## player can stop is a draw (CR 104.4b), and an optional one is taken as a
## number of iterations named in advance (CR 732). Here neither: the loop
## is cut, and the game goes on. Nothing legitimate comes near it — a busy
## turn of this pool is a few dozen steps — and below it the computer has
## its own, quieter guards (`AiPlayer._guard_seen`, the loop runner's caps).
const LOOP_LIMIT := 1000
## Why a cast or activation is refused once [constant LOOP_LIMIT] is reached.
const LOOP_REFUSAL := "an infinite loop was stopped at 1000 steps: nothing more is cast or activated this step"
## Casts, activations and triggered abilities put on the stack in this step.
var loop_steps := 0
## The seat whose action or trigger was the [constant LOOP_LIMIT]th step,
## for the rest of the step; -1 while no loop has been stopped.
var loop_stopped_by := -1
## The two above as [method make_mark] found them when it allocated the
## journal, so [method end_search] can hand an outer probe back untouched.
var _search_outer_probing := false
var _search_outer_information: Array = []
## [member _resolution_sba_hold] as the outermost search found it; see
## [method make_mark].
var _search_outer_sba_hold := 0

## THE SEARCH JOURNAL, or null — and null is the default, so a normal duel
## pays one reference comparison per instrumented write and nothing else.
##
## When an [AiPlayer] search sets this, the mutation helpers below record
## the PREVIOUS value of what they are about to change (via [method _rec]
## and its cousins [method _rec_move], [method _rec_departure],
## [method _rec_stack_push], [method _rec_resolution]), so the search can
## unmake a move in time proportional to the MOVE rather than to the board
## — see `engine/undo_log.gd` for why that is the whole difference between
## a rewind and a fork, and for WHAT IS COVERED AND THE BOUNDARY: the
## helper surface, departures and resolutions as whole objects, the
## floating lists, and — since 2026-09-05, through [method _rec_turn] —
## the turn machinery, so a node may cross a step boundary.
## `tests/ai/test_undo_log.gd` pins the coverage move by move against
## [GameSnapshot].
##
## THE CONTRACT IS A PAIR: [method make_mark] opens a node,
## [method unmake_to] closes it, and [method end_search] hands the game
## back. A search that forgets `end_search` leaves the journal allocated,
## and the rest of the duel then records every mutation into a log nobody
## reads — slower and unbounded. `tests/ai/test_undo_log.gd` pins that
## ending a search really does put the game back to paying nothing.
var undo_log: UndoLog = null


## Note the current value of [param prop] on [param obj] for the search
## journal. Costs a null test when no search is running.
func _rec(obj: Object, prop: StringName) -> void:
	if undo_log != null:
		undo_log.record(obj, prop, obj.get(prop))


## A card is about to change zone ARRAYS: note its `zone`, the array of
## its current zone on BOTH seats (a stolen card sits on its controller's
## battlefield but its owner's everything else; recording both is cheaper
## than deciding), and the array it is about to be appended to. Callers
## then move the card however they did before. For a card leaving the
## BATTLEFIELD use [method _rec_departure] instead — it records far more.
func _rec_move(inst: CardInstance, to_pid: int, to_zone: int) -> void:
	if undo_log == null:
		return
	undo_log.record(inst, &"zone", inst.zone)
	if inst.zone == Mtg.Zone.HAND:   # the `zone` setter wipes these on leaving
		undo_log.record(inst, &"hand_lock_turn", inst.hand_lock_turn)
		undo_log.record(inst, &"revealed_in_hand", inst.revealed_in_hand)
	var from_field: StringName = ZONE_FIELD.get(inst.zone, &"")
	if from_field != &"":
		for p in players:
			undo_log.record(p, from_field, p.get(from_field))
	var to_field: StringName = ZONE_FIELD.get(to_zone, &"")
	if to_field != &"" and to_field != from_field:
		undo_log.record(players[to_pid], to_field, players[to_pid].get(to_field))


## A permanent is about to LEAVE the battlefield — through whichever door:
## graveyard, hand, exile, ante, phasing. [method
## CardInstance.clear_battlefield_state] wipes ~45 of its fields and
## `restore_printed_identity` swaps its `data`, so the whole object is
## recorded rather than the fields one by one; the departure also
## disturbs the battlefield lists, combat, the floating effects, the
## death watches and the dies count. [param to_pid]/[param to_zone] name
## where it lands (-1 for nowhere: phasing, a token ceasing to exist).
func _rec_departure(inst: CardInstance, to_pid := -1, to_zone := -1) -> void:
	if undo_log == null:
		return
	undo_log.record_object(inst)
	var seat := players[inst.controller_id]
	undo_log.record(seat, &"battlefield", seat.battlefield)
	undo_log.record(seat, &"phased_out", seat.phased_out)
	undo_log.record(self, &"_battlefield_order", _battlefield_order)
	undo_log.record(self, &"creatures_died_this_turn", creatures_died_this_turn)
	undo_log.record(self, &"death_watchers", death_watchers)
	undo_log.record(self, &"_due_death_watches", _due_death_watches)
	undo_log.record_object(combat)
	continuous.record_all()
	if inst.is_token or inst.is_copy:
		undo_log.record(self, &"_instances", _instances)
	if to_pid >= 0:
		var to_field: StringName = ZONE_FIELD.get(to_zone, &"")
		if to_field != &"":
			undo_log.record(players[to_pid], to_field, players[to_pid].get(to_field))


## Something is about to go onto the stack outside [method cast_spell] and
## [method activate_ability]: a trigger, a copy of a spell.
func _rec_stack_push() -> void:
	if undo_log != null:
		undo_log.record(self, &"stack", stack)
		undo_log.record(self, &"_next_stack_id", _next_stack_id)


## A stack item is about to RESOLVE, and its card script may now write
## anything: onto its own card and its targets (card scripts set `memory`,
## `prevention`, the shields, `must_attack_this_turn` ... directly, outside
## the helpers), onto a few per-turn tables of the game and the players
## they fill by hand, and into the delayed-action pools the scheduling
## helpers keep. All of those are recorded whole here, once per
## resolution, which is what lets the journal cover a resolution the
## field-by-field helpers alone would not — see undo_log.gd, THE BOUNDARY.
func _rec_resolution(item: StackItem) -> void:
	if undo_log == null:
		return
	if item.card != null:
		undo_log.record_object(item.card)
	for ref in item.targets:
		if not ref.is_player:
			var target := find_instance(ref.instance_id)
			if target != null:
				undo_log.record_object(target)
	for field in RESOLUTION_TABLES:
		undo_log.record(self, field, get(field))
	for p in players:
		for field in PLAYER_RESOLUTION_FIELDS:
			undo_log.record(p, field, p.get(field))


## A MANA ABILITY'S SIDE EFFECT is about to run ("then choose a random
## color" — Gem Bazaar; a pain land's damage; a depletion counter; a
## delayed draw or sacrifice). A mana ability never uses the stack (CR
## 605.3a), so it never reaches [method _rec_resolution], and a card
## script's side effect may write its own card by hand just as a
## resolving effect may: Gem Bazaar's reroll wrote `memory` with nothing
## recorded, and a search that tapped it (the combo walk does) handed the
## real game back a Bazaar of another colour (whole-project review
## 2026-10-21, engine-4). So the same things a resolution's are recorded:
## the source whole, and the per-turn tables a card script fills by hand.
## Only while a search runs, and only for the few mana abilities that have
## a side effect at all.
func _rec_mana_side_effect(source: CardInstance) -> void:
	if undo_log == null:
		return
	undo_log.record_object(source)
	for field in RESOLUTION_TABLES:
		undo_log.record(self, field, get(field))
	for p in players:
		for field in PLAYER_RESOLUTION_FIELDS:
			undo_log.record(p, field, p.get(field))


## The per-turn state a RESOLUTION may write outside the zone/damage/stack
## helpers — the delayed-action pools ([method doom_at_next_end_step],
## [method schedule_end_step_action], [method watch_death] ...) and the
## tables card scripts assign to by hand. Recorded whole by
## [method _rec_resolution]; all small.
const RESOLUTION_TABLES: Array[StringName] = [
	&"_end_step_doom", &"_end_step_doom_if_attacked",
	&"_end_step_doom_unless_attacked", &"_end_step_doom_sacrifice",
	&"_end_step_tokens", &"_end_of_combat_doom", &"_control_until_eot", &"_control_layers",
	&"_end_step_doom_stamps", &"_end_of_combat_doom_stamps",
	&"_end_of_combat_actions", &"_end_step_actions", &"_cleanup_actions", &"_next_main_actions",
	&"_untap_actions",   # Pack 8 E8 (Undiscovered Paradise)
	&"life_on_damage_watchers", &"death_watchers", &"damage_watchers",
	&"_due_death_watches",
	&"extra_turns", &"combat_damage_prevented", &"no_attacks_this_turn",
	&"extra_turn_losses", &"_pending_extra_turn_loss", &"_resume_after_extra", &"next_turn_statics",
	&"camouflage_this_turn", &"attacks_without_tapping",
	&"_one_shot_draws", &"delayed_triggers",
	# Pack 8 E3/E4: the this-turn grants and bans cleanup empties.
	&"flash_permissions", &"floating_play_bans", &"floating_activation_bans",
	&"_target_announcements", &"_flash_cast_serial",
	# Pack 8 E5: the damage replacement suite's own registry and clock.
	&"damage_effects", &"_next_damage_effect_id", &"_damage_event_serial",
	&"_damage_event_item",
]
## The [MtgPlayer] fields a resolution may write by hand — every one a
## this-turn flag or shield the cleanup step clears — minus the ones
## [method ContinuousEffects.recalculate] rebuilds from statics.
const PLAYER_RESOLUTION_FIELDS: Array[StringName] = [
	&"life_for_mana", &"any_color_spells", &"reverse_damage_sources",
	&"land_mana_becomes", &"may_take_creature_damage", &"paid_prevention",
	&"prevention_shields", &"prevention_shield_filters",
	&"damage_replacements", &"damage_prevention", &"poison",
	&"untapped_lands_at_turn_start",
	&"skip_draw_steps", &"last_red_spell_damage_controller",
	&"skip_untap_steps", &"turns_to_skip",   # Pack 8 E8 (Avizoa, Chronatog)
]


## THE TURN MACHINERY'S OWN STATE (2026-09-05) — what [method _advance_step],
## [method _enter_step], [method _next_turn] and the turn-based actions they
## run write DIRECTLY, outside the mutation helpers. Recorded whole by
## [method _rec_turn] at every step boundary, which is what lets a search
## node CROSS one: until this list existed the journal's documented
## boundary was the turn machinery, and `engine/ai/combat_search.gd` had to
## run over a flat model instead of over the engine itself.
##
## HAND-LISTED rather than taken with [method UndoLog.record_object],
## which is what a departure and a resolution use. [MtgGame] also carries
## the three things a per-boundary record must NOT copy — `log_lines`
## (thousands of strings by turn 20), `_instances`, and the battlefield
## caches — and `record_object` would duplicate all of them every time a
## step changed. Everything on this list is a scalar or a small container.
##
## What is deliberately NOT here, because something else already covers it:
## the zone arrays and `life` (their helpers record them), `_instances` and
## `_battlefield_order` ([method _rec_departure]), the mana pools and
## `rng.state` ([method make_mark]), `cur_*` and the player-level static
## flags (rebuilt by [method ContinuousEffects.recalculate] — see
## `engine/undo_log.gd`, PRIMARY STATE ONLY), and the per-turn pools of
## [constant RESOLUTION_TABLES], which [method _rec_turn] records as well.
const TURN_FIELDS: Array[StringName] = [
	# where the turn is
	&"_step_index", &"_turn_steps", &"turn_number", &"active_player", &"priority_player",
	&"_passes", &"_skip_first_draw",
	# the steps that hold themselves open
	&"awaiting_attackers", &"awaiting_blockers", &"awaiting_discard",
	&"discard_count",
	# the combat damage step's own bookkeeping
	&"_first_strike_ids", &"_damage_requests", &"_damage_splits",
	&"_damage_cursor", &"_wave_assigned", &"awaiting_damage_assignment",
	&"awaiting_damage_prevention", &"awaiting_regeneration",
	&"regeneration_candidates", &"damage_pending",
	&"_damage_window_floor",   # campaign fix-engine w4-2
	# the per-turn tallies CLEANUP empties wholesale — each is journaled
	# at its own write site as well, but nothing else records the wipe
	&"damage_dealt_this_turn", &"creatures_died_this_turn",
	&"deaths_this_turn", &"graveyard_from_battlefield_this_turn",
	&"_departure_batch", &"_damage_received_batch", &"_damage_dealt_batch",
	&"spells_cast_this_turn",
	# a turn-based action can end the duel (the 1997 phase-end life check)
	&"game_over", &"winner", &"is_draw",
	# and the question machinery a turn-based action may open
	&"awaiting_choice", &"unanswered_choices", &"_resolving_choices",
	&"choice_log", &"choice_history", &"_pending_action", &"_held_answered",
	&"_turn_source", &"_cost_answers", &"_cost_asked", &"_cost_values",
	&"_replaying_cost", &"_cost_source", &"_announced_tops",
	&"_defer_state_based_actions", &"_defer_depth",
	# the loop limit's count, reset at every step (2026-10-19)
	&"loop_steps", &"loop_stopped_by",
]

## The [MtgPlayer] fields the turn machinery writes on top of
## [constant PLAYER_RESOLUTION_FIELDS] — the untap sweep's counters, the
## draw step's per-step tally, and the per-turn flags cleanup wipes.
const TURN_PLAYER_FIELDS: Array[StringName] = [
	&"draws_this_step", &"lands_played_this_turn", &"attacked_this_turn",
	&"acted_this_turn", &"acted_last_turn", &"last_turn_number", &"artifact_damage_this_turn",
	&"damage_taken_this_turn", &"drawn_this_turn", &"has_lost",
	&"mana_substitutions", &"damage_caps",
	# Pack 8 E10: the per-turn trackers cleanup empties.
	&"creatures_to_graveyard_this_turn", &"tapped_land_for_mana_this_turn",
	&"cast_permanents_this_turn",
	# Pack 8 E7: Bösium Strip's until-end-of-turn graveyard permission.
	&"graveyard_cast_permissions",
	# Pack 10 E1: echo's clock, counted as each upkeep begins.
	&"upkeeps_begun",
]

## The [CardInstance] fields the UNTAP STEP writes on every permanent
## (CR 502.2-502.3) plus the per-turn combat flags it clears for both
## seats. `tapped` is recorded at its own site, where the step already
## knows which permanents actually change.
const UNTAP_INSTANCE_FIELDS: Array[StringName] = [
	&"skip_next_untap", &"skip_untaps", &"summoning_sick",
	&"skip_untap_for",
	&"cant_attack_this_turn", &"cant_attack_next_turn",
	&"attacked_this_turn", &"could_attack_this_turn",
]


## Note the whole turn machinery's state before a step boundary changes it.
##
## Called at the top of [method _advance_step] and of [method _enter_step]
## — both, because either can be entered on its own ([method answer_choice]
## re-runs a held step, [method _next_turn] enters step 0 directly) and a
## duplicate record is free: [method UndoLog.undo_to] replays backwards, so
## the older value is written last and wins.
##
## COST, measured on the same workload as `engine/undo_log.gd`'s own
## figures: about 90 records, ~12 us — against the ~3.4 ms a
## [GameSnapshot] of the same board costs. Paid only while a search is
## running; a normal duel pays one null test.
func _rec_turn() -> void:
	if undo_log == null:
		return
	for field in TURN_FIELDS:
		undo_log.record(self, field, get(field))
	for field in RESOLUTION_TABLES:
		undo_log.record(self, field, get(field))
	for p in players:
		for field in PLAYER_RESOLUTION_FIELDS:
			undo_log.record(p, field, p.get(field))
		for field in TURN_PLAYER_FIELDS:
			undo_log.record(p, field, p.get(field))
	# Combat is emptied wholesale at the top of declare-attackers and again
	# as the combat phase ends, and the floating effects expire at three
	# different boundaries; both are small and both record themselves whole.
	undo_log.record_object(combat)
	continuous.record_all()


## Open a search node. Returns the mark [method unmake_to] takes back; the
## journal records `rng.state` here so exploring cannot move the real
## game's random stream (CONTRIBUTING.md rule 7). The FIRST call allocates the
## journal and puts the game into probe mode — [method end_search] is what
## takes both away again, and it is not optional.
func make_mark() -> int:
	if undo_log == null:
		undo_log = UndoLog.new()
		continuous.journal = undo_log
		# A SEARCH CAN START INSIDE THE PRE-FLIGHT'S OWN PROBE. The probe
		# asks the seat's agent (`cumulative_upkeep_hint`, `answer_option`
		# …) and a strategy answers by valuing the board, which opens a
		# search of its own — with [member _probing] ALREADY true and no
		# journal yet. [method end_search] throws the journal away rather
		# than replaying it, so the flag it found is kept here instead:
		# without it the outer probe finished unprobed and its rewound log
		# lines, state signals and reveals reached the duel screen.
		_search_outer_probing = _probing
		_search_outer_information = _probe_information
		# The same for the resolution's state-based-action hold (see
		# [member _resolution_sba_hold]): a search opened by an agent
		# answering mid-resolution simulates OTHER moves, whose own
		# resolutions must sweep as they end — so it starts from zero and
		# [method end_search] gives the outer resolution its hold back.
		_search_outer_sba_hold = _resolution_sba_hold
		_resolution_sba_hold = 0
	var m := undo_log.mark(self)
	# A search node IS a probe: its log lines never happened, its signals
	# must not reach a UI, and its questions must not hold a resolution
	# open. [member _probing] already means all three, so a search reuses
	# it rather than inventing a second flag — and the journal puts it back.
	undo_log.record(self, &"_probing", _probing)
	_probing = true
	_probe_information = []
	# The MANA POOLS are recorded here rather than at their eight mutation
	# sites: two small dictionaries a side, touched by nearly every move,
	# and cheaper to save unconditionally than to instrument.
	for pl in players:
		undo_log.record(pl.mana_pool, &"_mana", pl.mana_pool._mana)
		undo_log.record(pl.mana_pool, &"_restricted", pl.mana_pool._restricted)
	return m


## Unmake every recorded change back to [param mark] and rebuild the
## derived layer. The journal carries PRIMARY state only; `cur_*` and the
## player-level static flags come back from the CR 613 pipeline, which is
## what makes the journal small enough to be worth having.
func unmake_to(mark: int) -> void:
	if undo_log == null:
		return
	undo_log.undo_to(mark)
	# The battlefield cache and the derived indexes are rebuilt, not
	# journaled: `all_battlefield()` regenerates both from
	# `_battlefield_order`, which IS journaled, and `recalculate()` asks
	# for them on its first line.
	_battlefield_dirty = true
	continuous.recalculate(self)


## Hand the game back after a search: drop the journal so a normal duel
## stops recording, and give probe mode back to whoever held it when the
## journal was allocated — normally nobody, but a pre-flight probe that
## asked an agent is still running underneath (see [method make_mark]).
## Unwind to the ROOT mark first — `end_search` throws the journal away
## rather than replaying it, so anything still outstanding is lost, not
## undone.
func end_search() -> void:
	if undo_log != null:
		undo_log.clear()
		undo_log = null
	continuous.journal = null
	_probing = _search_outer_probing
	_probe_information = _search_outer_information
	_search_outer_probing = false
	_search_outer_information = []
	_resolution_sba_hold = _search_outer_sba_hold
	_search_outer_sba_hold = 0

## How many of the current item's questions the player had answered the
## last time the engine held it open, -1 before the first hold. If a probe
## comes back with no MORE of them answered than last time, the answer that
## was parked is not being served — a bug rather than a new question — so
## the engine resolves for real rather than hold the duel open forever.
var _held_answered := -1

# ------------------------------------------------------ the COST hold --
#
# docs/duel-todo.md §1.3's last four rows, and the one family of questions
# the pre-flight above cannot reach. A COST is assembled and paid BEFORE the
# spell it pays for is on the stack (CR 601.2h), and a mana ability never
# touches the stack at all (CR 605.3a) — so there is no stack item to probe.
#
# They do not need one. Every one of these asks happens at a point where the
# whole cost has been checked (no refusal is left) and NOTHING has been
# mutated yet, so the hold is simply a RECORD OF THE ACTION TO RE-ISSUE:
# [method answer_choice] parks the player's answer on their agent and calls
# the same action again, which now serves it from the mailbox instead of
# asking. Cheaper than a rewind point, and it cannot drift out of sync with
# the state, because there is no saved state to drift.

## The action a cost question is holding open — {} when none. Keys: "kind"
## (`cast` / `activate` / `mana`), "pid", "inst", and whatever that action
## needs to be re-issued ("targets", "x", "mode", "index").
var _pending_action: Dictionary = {}

## How many of the pending action's cost questions the player has ALREADY
## answered, and how many the run in progress has asked — of a seat that can
## be held ([method _hold_cost_choice]); a question a computer seat answers
## on the spot is in neither count. A replayed action
## must serve the answers it has and stop on the NEXT question rather than
## re-ask the first — these two counters are the whole of that bookkeeping,
## and they are what stops a card with two cost questions looping forever.
var _cost_answers := 0
var _cost_asked := 0

## The answers themselves, in the order they were given. Each is parked on
## the seat JUST IN TIME — inside [method _hold_cost_choice], at the moment
## the replay reaches the question it answers — never up front. Parking
## them all at once broke an action with two questions of the same kind:
## the replay's re-ask of the FIRST question took the SECOND answer from the
## mailbox (the first had been spent by the previous replay), so a card
## with a repeated cost question was served its answers shifted by one.
var _cost_values: Array = []

## True for exactly the one action call [method answer_choice] re-issues, so
## that call keeps [member _cost_answers] instead of resetting it.
var _replaying_cost := false

## The card whose COST is being paid right now, "" outside one. A cost
## question wears it as its `source` (see [method current_resolution_source])
## so the answer the player parks is matched to the card that asked for it,
## exactly as a resolution's questions are.
var _cost_source := ""

## Depth of [method try_pay]'s plan run: the ENGINE is tapping a seat's
## sources for a cost it is paying on that seat's behalf (echo, "unless
## pays", an attack or block tax). Such a tap can be neither held open (the
## hold re-issues the mana ability alone — the trigger or declaration it was
## paying for would be lost) nor pre-flown, so the plan that priced it
## answers its questions ([method _plan_answers]; bug pass 0.60.19, h1-1).
var _engine_paying := 0

## The mana a PLAN priced the tap in progress at, -1 when no plan did — set
## by [method tap_for_mana_as_planned] for the one call, so a "reveal any
## number" source makes what the plan counted on and no more (h4-3).
var _planned_amount := -1

## The card whose TURN-BASED ACTION is asking a question right now (a
## Smoke choosing which creature untaps, an Old Man of the Sea choosing
## not to), "" outside one. Scopes the question the way [member _cost_source]
## scopes a cost's, without making it a cost (see [method is_paying_cost]).
var _turn_source := ""

var _next_instance_id := 1
## Packet ids are handed out per GAME and never reused: a [TargetRef] that
## names damage names it by this id, so recycling one would silently
## re-point a chosen target (see [DamagePacket]).
var _next_packet_id := 1

## Ids for stack items, so a [TargetRef] can name an ABILITY on the stack
## (which has no card of its own — Rust, Ayesha Tanaka). Never reused, for
## the same reason packet ids never are: "the ability you aimed at has
## resolved" has to stay detectable.
var _next_stack_id := 1

# --------------------------------------------------- the waiting-trigger queue --
#
# CR 603.3: a triggered ability does nothing when it triggers — it is put
# on the stack THE NEXT TIME A PLAYER WOULD RECEIVE PRIORITY. While a
# spell is being cast or an ability activated, nobody receives priority
# between the announcement (CR 601.2a) and the object being on the stack
# (601.2i), so every trigger raised by PAYING THE COST — the {T} that
# wakes Blight, the creature a sacrifice cost eats, the land Dingus Egg
# mourns, the life Book of Rass charges — waits and goes on the stack
# ABOVE the thing that was being paid for, not below it. Until 2026-09-10
# ours went on as it fired, which put it under the spell.
#
# So the two fields below are a FREEZE: `_freeze_stack` before the first
# cost is paid, `_unfreeze_stack` once the object is on the stack and its
# own cast/activation event has been dispatched, and every trigger
# collected in between is flushed in one APNAP pass (CR 603.3b). It is
# Forge's `MagicStack.freezeStack` / `waitingTriggers` / `addAndUnfreeze`
# shape [forge] (`forge-game/src/main/java/forge/game/zone/MagicStack.java`
# 120-167, `TriggerHandler.java` 243-285, commit as pinned in
# docs/forge/rules.md §4.1) in the two fields this engine needs.
#
# TRIGGERED MANA ABILITIES NEVER WAIT (CR 605.1b): their mana has to be
# spendable mid-payment, so [method dispatch_event] resolves them on the
# spot and they never reach [method _push_trigger].
var _stack_frozen := false
var _waiting_triggers: Array[StackItem] = []

var _instances: Dictionary = {}        # id -> CardInstance
var _battlefield_order: Array[int] = [] # instance ids in entry (timestamp) order
## Cached [method all_battlefield] result + its staleness flag and the
## derived "who listens for what" index. See all_battlefield().
var _battlefield_cache: Array[CardInstance] = []
var _battlefield_dirty := true
var _trigger_index: Dictionary = {}
var _battlefield_statics: Array[CardInstance] = []
## The permanents whose statics change TYPES (CR 613 layer 4) — the tiny
## first pass of the continuous pipeline.
var _battlefield_type_statics: Array[CardInstance] = []
## The permanents whose statics GRANT an ability (CR 613 layer 6 — Flight,
## Fear, Concordant Crossroads, the landwalk lords). Their own pass merges
## them with the floating grants and losses in timestamp order, so the
## pipeline needs them as a list of their own.
var _battlefield_ability_statics: Array[CardInstance] = []
var _battlefield_cost_modifiers: Array[CardInstance] = []

## The permanents carrying a CR 614 draw replacement / draw-STEP replacement,
## rebuilt with the rest of the battlefield index. Both are empty in almost
## every duel, which is what keeps _replace_draw off the hot path.
var _battlefield_draw_replacements: Array[CardInstance] = []
var _battlefield_draw_step_replacements: Array[CardInstance] = []
## Permanents carrying a rare state-based clause (legend/world supertype,
## Aura, "sacrifice this when ..."). check_state_based_actions walks only
## these for the expensive checks.
var _sba_watch: Array[CardInstance] = []
var _skip_first_draw := true            # the starting player skips turn 1's draw
## The instance id last announced as each player's revealed library top
## (Field of Dreams), so [method _emit_state] logs a top card once, when
## it becomes the top; -1 = nothing announced.
var _announced_tops: Array[int] = [-1, -1]
## True while a SIMULTANEOUS batch of mutations is being applied: state-based
## actions wait until all of it has landed, so a creature that dies to the
## first packet still deals its own damage AND still hears its damage
## triggers (CR 510.4 / 704.3). Set through
## [method begin_simultaneous] / [method end_simultaneous].
var _defer_state_based_actions := false
## How many nested [method begin_simultaneous] calls are open.
var _defer_depth := 0
## How many stack objects are mid-resolution ([method _run_item]). While it
## is above 0 state-based actions wait (CR 704.3: they are checked only when
## a player would receive priority, never inside one resolution), so a
## Psionic Blast lethal to both duelists is a draw (CR 104.4a) rather than a
## win for the seat hit second (bug pass 2026-10-03). Kept apart from
## [member _defer_depth] on purpose: [method begin_simultaneous] also takes
## the departure snapshot, and a whole resolution must not freeze that at
## its first line — a sweeper inside it snapshots its own board.
var _resolution_sba_hold := 0
## Seats that tried to draw from an empty library and have not yet been
## judged for it — the state-based loss of CR 704.5b, collected with life
## and poison in ONE simultaneous pass (bug pass 2026-10-03).
var _empty_library_draws: Array[int] = []
## Who had FIRST STRIKE when the first combat damage step began (CR 510.5).
## Frozen there and read again by the normal damage step, so a creature
## that gains or loses first strike in the priority window between the two
## still strikes exactly once. Cleared as each declare-attackers step opens.
var _first_strike_ids: Dictionary = {}
## The current damage step's planned divisions, the answers gathered so
## far, and which one is being asked about. See _collect_damage_requests.
var _damage_requests: Array = []
var _damage_splits: Array = []
var _damage_cursor := 0
## Damage this step has already assigned, per instance id — what "lethal"
## is measured against as the divisions are answered one by one.
var _wave_assigned: Dictionary = {}


# -------------------------------------------------------------------- setup --

## Build a two-player game. Decks are card-name lists resolved through the
## CardRegistry. Unknown names error loudly. Both libraries are shuffled
## with [param seed_value]; pass a fixed seed in tests for reproducibility.
func setup(deck0: Array, deck1: Array, name0 := "Player 1", name1 := "Player 2",
		life0 := 20, life1 := 20, seed_value := 0) -> void:
	CardRegistry.ensure_loaded()
	# Determinism (CONTRIBUTING.md rule 7): 0 is an ordinary seed like any other —
	# the Deck Lab derives per-game seeds arithmetically and would otherwise
	# leave exactly one game of a `--seed 0` run unreproducible. Pass
	# [param seed_value] = -1 for a deliberately random game.
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	players = [MtgPlayer.new(0, name0, life0), MtgPlayer.new(1, name1, life1)]
	agents = [DecisionAgent.new(), DecisionAgent.new()]
	_build_library(0, deck0)
	_build_library(1, deck1)
	for p in players:
		_shuffle(p.library)
	log_line("Game set up: %s (%d cards) vs %s (%d cards)" % [
		name0, deck0.size(), name1, deck1.size()])


## Deal opening hands and begin turn 1 in one call — no mulligan offered.
## [param first_player] is who goes first; tools that alternate explicitly
## (the Deck Lab) pass 0 and swap decks instead. A driver that WANTS the
## mulligan (the duel screen) calls [method deal_opening_hands], runs the
## offers, and then [method start_duel].
func start(opening_hand := 7, first_player := 0) -> void:
	deal_opening_hands(opening_hand)
	start_duel(first_player)


# ------------------------------------------------------- the opening hand --
#
# THE MULLIGAN. Two rules have stood here, and the second replaced the
# first on the owner's word (2026-09-08), so both are written down.
#
# THE 1997 RULE, `Duel.hlp`, topic "Mulligan": *"If either player draws no
# land in this seven cards or draws all land, then that player has the
# option to declare a mulligan… that player must shuffle her hand back
# into her library and draw seven new cards… The other player has the
# option to do so as well… Each player has only one chance to redraw, and
# once that's used or waived, the duel begins."* Seven for seven, once,
# and only a hand with no land or nothing but land. That is what this
# block did until today.
#
# THE RULE NOW — `[QoL]`, the owner's playtest of 2026-09-08: *"After
# each mulligan you draw one card less (up to seven mulligans where you
# start with empty hand). If you have no lands or all lands in hand, the
# ai or human decision to take mulligan is almost automatic - no special
# rules needed."* So: ANY hand may be thrown back, as many times as its
# owner likes, and each redraw is ONE CARD FEWER — seven, six, five …
# down to an empty hand after the seventh. No bottoming: this is the
# PARIS mulligan (the tournament rule of 1997-2015), not the London one,
# and not the game's own. The no-land / all-land test survives only as
# advice — [method hand_is_a_mulligan_hand] names the hand for the
# announcement and is the plain agent's whole reason to redraw.
#
# WHO DECIDES WHEN is the opening window's business (`OpeningHand.run`):
# the toss winner first, with their hand in view, then the other seat.
# The engine only keeps the count and the door.

## True while the opening-hand phase is running and mulligans may be taken.
var mulligan_open := false

## How many hands each seat has thrown back this opening (0..7). Each
## redraw is one card fewer than the hand it replaces, so the count also
## says how big the hand is: `7 - mulligans_taken[pid]`.
var mulligans_taken: Array[int] = [0, 0]

## Whether each seat has KEPT — said no to the offer. A keep is final:
## the offer does not come back to a seat that declined it, whatever the
## other seat does next.
var mulligan_kept: Array[bool] = [false, false]


## Deal both opening hands and open the mulligan phase. The duel does not
## begin until [method start_duel].
func deal_opening_hands(opening_hand := 7) -> void:
	mulligans_taken.fill(0)
	mulligan_kept.fill(false)
	mulligan_open = true
	for p in players:
		draw_cards(p.id, opening_hand)
	_emit_state()


## Is [param pid]'s hand the kind the 1997 rule spoke of — no land at all,
## or nothing but land? (An empty hand is neither.) No longer a gate on
## the redraw, only the reason the announcement names and the plain
## agent's rule of thumb.
func hand_is_a_mulligan_hand(pid: int) -> bool:
	var hand := players[pid].hand
	if hand.is_empty():
		return false
	var lands := 0
	for inst in hand:
		if inst.is_land():
			lands += 1
	return lands == 0 or lands == hand.size()


## Whether [param pid] has thrown a hand back at all this opening — what
## turns the other seat's announcement into "will ALSO take a mulligan".
func has_mulliganed(pid: int) -> bool:
	return pid >= 0 and pid < players.size() and mulligans_taken[pid] > 0


## May [param pid] still redraw? While the opening is open, until they
## keep, and while there is a hand left to throw back — the seventh
## mulligan draws nothing, and nothing cannot be shuffled away again.
## Under [constant MULLIGAN_1997] the 1997 adventure's narrower door
## ([method _may_mulligan_1997]).
func may_mulligan(pid: int) -> bool:
	if not mulligan_open or game_over:
		return false
	if pid < 0 or pid >= players.size() or mulligan_kept[pid]:
		return false
	if players[pid].hand.is_empty() or (pid < mulligans_barred.size() and mulligans_barred[pid]):
		return false
	if mulligan_rule == MULLIGAN_1997:
		return _may_mulligan_1997(pid)
	return true


# --- part B (W2): the 1997 adventure mulligan ---
## THE 1997 ADVENTURE MULLIGAN — [member mulligan_rule]'s other value,
## asked for by `DuelConfig.mulligan_rule` (the PLAN's lead default: *"1997's
## mulligan in adventure duels (free redraw only at 0 or 7 lands; the
## creature's own rule)"*). What `play_duel` did after the deal
## (`duel.c:2399-2470`, the land counts in `evaluate_opening_hand_land_counts`
## `duel.c:2077-2124`, the offer in `dlgproc_duel_redraw_ante`,
## `duel_engine_coin_flip.c`):
##  - THE ADVENTURER (seat [constant MULLIGAN_1997_HERO]) is offered ONE
##    redraw, of a hand of no land or nothing but land — or of any hand
##    when the creature's no-land / all-land hand went back;
##  - THE CREATURE (the other seat) redraws AUTOMATICALLY — a hand of no
##    land or all land always, and one of fewer than two lands or more
##    than five when the adventurer redrew;
##  - each redraw is FREE: the hand goes back and as many cards come out
##    (seven for seven — `play_duel` dealt `opening_hand_count` again), and
##    there is never a second one.
## Which seat answers how is the opening's business (`OpeningHand`): the
## engine keeps the door. Seat roles are fixed because they were in 1997 —
## `play_duel` always seats the adventurer at 0.
const MULLIGAN_1997 := "1997"
## The adventurer's seat under [constant MULLIGAN_1997]; the creature is
## the other one.
const MULLIGAN_1997_HERO := 0

## THE MULLIGAN RULE of this opening: "" is ours — the Paris mulligan the
## owner ruled on 2026-09-08, any hand, one card fewer each time — and
## [constant MULLIGAN_1997] the adventure's. Set before
## [method deal_opening_hands]; nothing but an adventure duel sets it, so
## every other duel keeps exactly the opening it had.
var mulligan_rule := ""

## A SEAT THAT MAY TAKE NO MULLIGAN at all ([member
## DuelConfig.mulligans_barred]: an adventurer's "No mulligans" handicap) —
## [method may_mulligan] is false for it whatever [member mulligan_rule]
## says, so under 1997's rule the creature's answer to the adventurer's
## redraw never comes either. Set before [method deal_opening_hands].
var mulligans_barred: Array[bool] = [false, false]


## The 1997 door for [param pid] (see [constant MULLIGAN_1997]): once, and
## only for the hand the rule names — the adventurer's no land / all land,
## the creature's the same or, after the adventurer's redraw, fewer than
## two lands or more than five (`evaluate_opening_hand_land_counts`; the
## creature's hand is still the one it was dealt, as in 1997, because it
## has not redrawn). The adventurer is ALSO offered one when the
## creature's own no-land / all-land hand went back, whatever the
## adventurer holds: `dlgproc_duel_redraw_ante` showed its `Take mulligan`
## button on the creature's land count alone (GitHub issue #21).
func _may_mulligan_1997(pid: int) -> bool:
	if mulligans_taken[pid] > 0:
		return false
	if hand_is_a_mulligan_hand(pid):
		return true
	if pid == MULLIGAN_1997_HERO:
		return has_mulliganed(opponent_of(pid))
	if not has_mulliganed(opponent_of(pid)):
		return false
	var lands := 0
	for inst in players[pid].hand:
		if inst.is_land():
			lands += 1
	return lands < 2 or lands > 5
# --- end part B (W2) ---


## Take the mulligan: the whole hand is shuffled back and ONE CARD FEWER
## drawn in its place. "" on success, else a refusal string. Under
## [constant MULLIGAN_1997] as many cards come back as went in (1997's free
## redraw of seven).
func take_mulligan(pid: int) -> String:
	if not may_mulligan(pid):
		return "no mulligan is available to %s" % players[pid].player_name \
			if pid >= 0 and pid < players.size() else "no such player"
	var p := players[pid]
	var count := p.hand.size() - (0 if mulligan_rule == MULLIGAN_1997 else 1)
	for inst in p.hand:
		inst.zone = Mtg.Zone.LIBRARY
		p.library.append(inst)
	p.hand.clear()
	_shuffle(p.library)
	draw_cards(pid, count)
	mulligans_taken[pid] += 1
	# `@DIALOG_MULLIGAN` entry 7, Program/UIStrings.txt:499 — with the
	# count that is ours, because the 1997 line never had one to give.
	log_line("%s has chosen to take a mulligan, drawing %d" % [p.player_name, count])
	_emit_state()
	return ""


## Keep the hand. Final for this seat: the offer does not return to it.
func decline_mulligan(pid: int) -> String:
	if not mulligan_open:
		return "the opening hand is already settled"
	if pid < 0 or pid >= players.size():
		return "no such player"
	mulligan_kept[pid] = true
	# `@DIALOG_MULLIGAN` entry 8.
	log_line("%s did not take a mulligan" % players[pid].player_name)
	_emit_state()
	return ""


## Close the opening hand and begin turn 1. [param first_player] plays
## first and therefore skips their first draw (`Duel.hlp`, "Play or Draw
## Rule" — the toss winner picks which of the two they want). What
## [method arrange_opening] asked for happens first, between the settled
## hands and the turn, where 1997 put it.
func start_duel(first_player := 0) -> void:
	mulligan_open = false
	_run_opening_arrangements()
	turn_number = 1
	active_player = clampi(first_player, 0, 1)
	_skip_first_draw = true
	log_line("== Turn %d — %s ==" % [turn_number, players[active_player].player_name],
		null, "turn", active_player)
	_enter_step(0)


# --- part B (W2): between the opening hands and turn 1 ---
#
# THE ADVENTURE'S OPENING ARRANGEMENTS. After both hands were settled and
# before the first turn, 1997's `play_duel` (`duel.c:2483-2526`) did two
# things a creature's meeting could ask for:
#  - MIND CONTROL (`preduel_flags & 2`, `duel.c:2483-2499`): the creature's
#    library became a copy of the adventurer's, shuffled, and its hand a
#    copy of the adventurer's hand — the hand as it stood after the
#    mulligans;
#  - CARDS IN PLAY (`duel.c:2502-2526`): the creature's card(s) and the
#    adventurer's next-duel card were each made and put into play under
#    that side's control, `process_card_enters_play` running their
#    entering — so a card's own "as this enters" and its static abilities
#    apply at once, and an "enters the battlefield" trigger waits, as every
#    trigger of the untap step does, for turn 1's upkeep.
# [method arrange_opening] notes them after setup; [method start_duel] runs
# them ([method _run_opening_arrangements]), so every way into turn 1 —
# the opening window, the headless deal, a tool — gets them, and a duel
# that arranged nothing is the duel it always was.

## Mind Control: [method mirror_opening] from seat 0 to seat 1 at the
## start. See [method arrange_opening].
var _opening_mirror := false
## Per seat, the card names to put into play at the start.
var _opening_in_play: Array = [[], []]


## Note what happens between the settled opening hands and turn 1:
## [param mirror_seat0] copies seat 0's library and final hand to seat 1
## ([method mirror_opening]); [param in_play] is `[[names], [names]]`, each
## seat's cards put into play under its control ([method create_into_play]),
## seat 0's first. Called after [method setup], before [method start_duel].
func arrange_opening(mirror_seat0: bool, in_play: Array = [[], []]) -> void:
	_opening_mirror = mirror_seat0
	_opening_in_play = [[], []]
	for pid in mini(2, in_play.size()):
		if in_play[pid] is Array:
			(_opening_in_play[pid] as Array).assign(in_play[pid])


## Run what [method arrange_opening] noted, once: the mirror first (it
## copies hands, and a card in play is not in a hand), then the cards in
## play — the order of `duel.c:2483-2526`.
func _run_opening_arrangements() -> void:
	var mirror := _opening_mirror
	var in_play := _opening_in_play
	_opening_mirror = false
	_opening_in_play = [[], []]
	if mirror:
		mirror_opening(0, 1)
	for pid in mini(2, in_play.size()):
		for card_name in in_play[pid]:
			create_into_play(pid, String(card_name))
	# No turn has begun: putting a permanent into play on "your turn"
	# (Arboria's "during their last turn") is not something either seat did.
	for p in players:
		p.acted_this_turn = false


## MIND CONTROL (`duel.c:2483-2499`): [param target]'s library becomes a
## SHUFFLED copy of [param source]'s library and its hand a copy of
## [param source]'s hand, card for card. Called after the opening hands are
## settled — 1997 copied the adventurer's hand after the mulligans. The
## target's own library and hand are gone from the game; its ante and
## anything else stay its own. Its decklist becomes the source's (the deck
## it now plays is the one a card may be named from), and its agent studies
## it again, as a seat whose list changed does ([method begin_from_position]).
## The copies are new cards OWNED by [param target]. Each keeps its card's
## look (the printing chosen for the original).
func mirror_opening(source := 0, target := 1) -> void:
	if source == target or players.size() != 2:
		return
	var src := players[source]
	var dst := players[target]
	for inst in dst.library + dst.hand:
		_instances.erase(inst.id)
	dst.library.clear()
	dst.hand.clear()
	for inst in src.library:
		dst.library.append(_copy_card_for(target, inst))
	_shuffle(dst.library)
	for inst in src.hand:
		var copy := _copy_card_for(target, inst)
		copy.zone = Mtg.Zone.HAND
		dst.hand.append(copy)
	dst.deck_names.assign(src.deck_names)
	log_line("%s's library and hand are a copy of %s's" % [dst.player_name, src.player_name])
	if agents.size() > target and agents[target] != null:
		agents[target].prepare(self, target)
	_emit_state()


## The card called [param card_name], or null — quietly: a name the
## registry does not know is the caller's to report (the adventure names
## its cards; [method CardRegistry.get_card] would raise an error).
func _known_card(card_name: String) -> CardData:
	return CardRegistry.get_card(card_name) if CardRegistry.has_card(card_name) else null


## A new card of [param original]'s printed name, owned by [param pid], in
## no zone array yet (its zone reads LIBRARY), registered with the game,
## wearing [param original]'s metadata (its printing).
func _copy_card_for(pid: int, original: CardInstance) -> CardInstance:
	var copy := CardInstance.new(original.printed_data, _next_instance_id, pid)
	_next_instance_id += 1
	_instances[copy.id] = copy
	for key in original.get_meta_list():
		copy.set_meta(key, original.get_meta(key))
	return copy


## A CARD IN PLAY AT THE START (`duel.c:2502-2526`): a new card of
## [param card_name], owned and controlled by [param pid], put onto the
## battlefield through the ordinary arrival — replacement effects, "as this
## enters", static abilities and the ENTERS_BATTLEFIELD event all run
## (1997's `process_card_enters_play`). It comes from outside the deck: it is
## not added to the seat's decklist. Meant for before turn 1 (see
## [method arrange_opening]); a question its arrival asks there is answered
## by the seat's agent as any ask outside a resolution is. Returns the card,
## or null — an unknown name, or a card that is not a permanent (an instant
## or a sorcery is never in play, CR 304.4 / 307.4) — with a log line.
func create_into_play(pid: int, card_name: String) -> CardInstance:
	var data := _known_card(card_name)
	if data == null or pid < 0 or pid >= players.size():
		log_line("No card %s can start the duel in play" % card_name)
		return null
	if not data.is_permanent_type():
		log_line("%s is not a permanent and cannot start the duel in play" % data.card_name)
		return null
	var inst := CardInstance.new(data, _next_instance_id, pid)
	_next_instance_id += 1
	_instances[inst.id] = inst
	log_line("%s starts the duel with %s in play" % [players[pid].player_name, data.card_name],
		inst, "", pid)
	put_into_play(inst, pid)
	return inst
# --- end part B (W2) ---


# ------------------------------------------------------ the test position --
#
# MAGIC BATTLE'S `Test hands` (2026-10-19, `[QoL]`). The owner: *"design a
# tool to start a duel with two predefined hands besides decks so a player
# can instantly test a combo … upon "go test" button you are instant in the
# turn"*. [DuelPosition] is what the player built; this is the one door it
# goes through, so every card it moves is moved HERE (CONTRIBUTING rule 2)
# and the screen never touches a zone.
#
# THE POSITION IS A TABLE THAT ALREADY STANDS, not a sequence of plays.
# Nothing named onto the battlefield ENTERS it: no ENTERS_BATTLEFIELD event
# (Soul Warden gains nothing for the creatures beside it, an
# enters-the-battlefield trigger does not fire), no entry payment (a Mox
# Diamond on the table discards nothing), no copy choice and no "as this
# enters" choice — the arrival happened before the test began. What a
# permanent carries from its arrival IS kept: the counters its card says it
# enters with (Workhorse's four +1/+1, a Triskelion's three). A card whose
# body is decided as it enters (Clone, Wood Elemental) should be put in the
# hand and cast; an Aura put on the table has nothing to enchant and goes
# to the graveyard at the first state-based check. A card put into a
# graveyard is put there, not milled: no "put into a graveyard from your
# library" trigger (Gaea's Blessing) hears it.

## Begin turn 1 from [param position] instead of an opening deal: called
## after [method setup] — the libraries built and shuffled on the duel's
## seed — and INSTEAD of [method deal_opening_hands] / [method start_duel].
## "" on success, else a refusal and nothing moved (rule 3).
##
## Each card the position names is TAKEN out of its seat's library (any
## copy of that name; the library is shuffled, so which one is the seed's),
## or MADE when the deck has no copy left — an EXTRA, registered like any
## card and written into the seat's decklist the way a card from outside
## the game is ([method take_from_outside_the_game]): from now on it is a
## card that seat plays with. Then, per seat: the random cards off the top
## of what is left, the named library tops back on top (next draw first),
## the hand, the graveyard (the last name on top), the table, the life
## total. Then turn 1 of [member DuelPosition.active_player] begins in
## [member DuelPosition.step] — straight into it, no untap step before it:
## a tapped permanent stays tapped, and the turn's first draw is NOT
## skipped (a test that begins in the upkeep draws in its draw step).
##
## The same seed and the same position give the same game, random cards
## and library order included — which is what `Restart test` is.
func begin_from_position(position: DuelPosition) -> String:
	if position == null:
		return "there is no position to begin from"
	if players.size() != 2:
		return "the duel has not been set up"
	if turn_number != 0 or mulligan_open or not players[0].hand.is_empty() \
			or not players[1].hand.is_empty():
		return "a test position is set before the opening hands, not after"
	var refused := position.refusal()
	if refused != "":
		return refused
	var extras: Array[int] = [0, 0]
	for pid in 2:
		var p := players[pid]
		# Every named card out of the library FIRST, so the random cards
		# below come from what is left and the library tops go back on top
		# of it.
		var taken := {}
		for zone in DuelPosition.ZONES:
			var cards: Array[CardInstance] = []
			for card_name in position.names_in(pid, zone):
				cards.append(_position_card(pid, card_name, extras))
			taken[zone] = cards
		# The random cards: the top of the rest, the seed's shuffle.
		var random_hand: Array[CardInstance] = []
		for i in mini(position.random_cards[pid], p.library.size()):
			random_hand.append(p.library.pop_back())
		# Library tops: pushed in reverse, so the FIRST named is drawn first
		# (the library's top is its back, as [method draw_cards] reads it).
		var tops: Array[CardInstance] = taken[DuelPosition.LIBRARY_TOP]
		for i in range(tops.size() - 1, -1, -1):
			tops[i].zone = Mtg.Zone.LIBRARY
			p.library.append(tops[i])
		var in_hand: Array[CardInstance] = taken[DuelPosition.HAND]
		for inst in in_hand + random_hand:
			inst.zone = Mtg.Zone.HAND
			p.hand.append(inst)
		var buried: Array[CardInstance] = taken[DuelPosition.GRAVEYARD]
		for inst in buried:
			inst.zone = Mtg.Zone.GRAVEYARD
			p.graveyard.append(inst)
		var on_table: Array[CardInstance] = taken[DuelPosition.TABLE]
		for i in on_table.size():
			var entry := position.table_entry(pid, i)
			_place_from_position(on_table[i], pid, bool(entry.get("tapped", false)),
				bool(entry.get("sick", false)))
			# Echo owed at this seat's next upkeep, as if it had just come
			# under its control (Pack 10 E1); otherwise it owes nothing.
			if bool(entry.get("echo_due", false)):
				on_table[i].control_upkeep_mark = p.upkeeps_begun
		p.life = position.lives[pid]
	recalculate()
	# A seat whose decklist grew by an extra tells its agent so: an AI
	# studies its own registered deck as it is seated ([method
	# AiPlayer.prepare]), and the extra is part of that deck now.
	for pid in 2:
		if extras[pid] > 0 and agents.size() > pid and agents[pid] != null:
			agents[pid].prepare(self, pid)
	# The turn. No untap step ran, so the one piece of its bookkeeping that
	# reads the board as the turn begins is done here: Power Surge's census
	# of the untapped lands.
	mulligan_open = false
	turn_number = 1
	active_player = position.active_player
	_skip_first_draw = false
	_take_untap_census(active_player)
	for pid in 2:
		log_line(_position_line(pid, position, extras[pid]), null, "", pid)
	log_line("Test hands: %s's turn, %s" % [players[active_player].player_name,
		Mtg.step_name(position.step)])
	log_line("== Turn %d — %s ==" % [turn_number, players[active_player].player_name],
		null, "turn", active_player)
	_enter_step(_turn_steps.find(position.step))
	return ""


## A card of [param card_name] for [param pid]: a copy out of the library
## (taken out of it), or a new one when the deck has none left — an EXTRA,
## counted in [param extras] and written into the seat's decklist. The name
## has been checked by [method DuelPosition.refusal]. The card's zone is
## still LIBRARY; the caller puts it where it goes.
func _position_card(pid: int, card_name: String, extras: Array[int]) -> CardInstance:
	var library := players[pid].library
	for i in range(library.size() - 1, -1, -1):
		if library[i].data.card_name == card_name:
			var found := library[i]
			library.remove_at(i)
			return found
	var inst := CardInstance.new(CardRegistry.get_card(card_name), _next_instance_id, pid)
	_next_instance_id += 1
	_instances[inst.id] = inst
	players[pid].deck_names.append(inst.data.card_name)
	extras[pid] += 1
	return inst


## [param inst] on [param pid]'s table as a permanent that was already
## there (see the block above): what [method _put_on_battlefield] does to
## an arrival, less everything that belongs to ARRIVING — the entry
## refusal, payment, copy, "as this enters" and the ENTERS_BATTLEFIELD
## event. Its printed "enters with counters" are kept. Not summoning sick
## unless [param sick]: it has been under its controller's control since
## before the turn began (CR 302.6) unless the player says otherwise.
func _place_from_position(inst: CardInstance, pid: int, tapped: bool, sick: bool) -> void:
	# An instant or a sorcery is never a permanent, and "if it would enter
	# the battlefield, it remains in its previous zone instead" (CR 304.4,
	# 307.4) — here the library it was taken out of. DuelPosition.refusal()
	# turns such a position down first; this is for a caller that did not
	# ask it (whole-project review 2026-10-21, engine-5).
	if not inst.data.is_permanent_type():
		inst.zone = Mtg.Zone.LIBRARY
		players[inst.owner_id].library.insert(0, inst)
		log_line("Test hands: %s is not a permanent and stays in the library" % inst.data.card_name)
		return
	inst.zone = Mtg.Zone.BATTLEFIELD
	inst.controller_id = pid
	inst.layer_timestamp = continuous.next_timestamp()
	inst.tapped = tapped
	inst.summoning_sick = sick
	for kind in inst.data.enters_with_counters:
		inst.counters[kind] = int(inst.data.enters_with_counters[kind])
	players[pid].battlefield.append(inst)
	_battlefield_order.append(inst.id)
	_battlefield_changed()


## The log's line for one seat of a test position. The table and the
## graveyard are public and are named; the hand and the library tops are
## not, and are COUNTED — the line reaches the duel log the other seat
## reads, and an AI seat's hand is that seat's secret (rule 8 is about the
## AI; this is the same courtesy to the player).
func _position_line(pid: int, position: DuelPosition, extra_count: int) -> String:
	var table_names := PackedStringArray()
	for i in position.table[pid].size():
		var entry := position.table_entry(pid, i)
		table_names.append(String(entry["name"]) + (" (tapped)" if bool(entry.get("tapped", false)) else ""))
	var parts := PackedStringArray()
	parts.append("%d cards in hand" % players[pid].hand.size())
	if not table_names.is_empty():
		parts.append("on the table: " + ", ".join(table_names))
	var buried := position.names_in(pid, DuelPosition.GRAVEYARD)
	if not buried.is_empty():
		parts.append("in the graveyard: " + ", ".join(PackedStringArray(buried)))
	var tops := position.names_in(pid, DuelPosition.LIBRARY_TOP).size()
	if tops > 0:
		parts.append("%d chosen on top of the library" % tops)
	if extra_count > 0:
		parts.append("%d not from the deck" % extra_count)
	parts.append("%d life" % players[pid].life)
	return "Test hands: %s — %s" % [players[pid].player_name, "; ".join(parts)]


func _build_library(pid: int, names: Array) -> void:
	for n in names:
		var data := CardRegistry.get_card(n)
		if data == null:
			continue
		var inst := CardInstance.new(data, _next_instance_id, pid)
		_next_instance_id += 1
		_instances[inst.id] = inst
		players[pid].library.append(inst)
		players[pid].deck_names.append(data.card_name)   # the decklist


## Fisher–Yates with the game RNG (never Array.shuffle(): that uses the
## global RNG and would break reproducibility).
func _shuffle(cards: Array[CardInstance]) -> void:
	for i in range(cards.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := cards[i]
		cards[i] = cards[j]
		cards[j] = tmp
	# A shuffled LIBRARY's top has moved, whatever shuffled it: "for as
	# long as that card remains on top" ends on any shuffle, even one that
	# leaves it there (Temporal Aperture, Pack 10; Forge's ShuffleCheck,
	# temporal_aperture.txt).
	for p in players:
		if is_same(p.library, cards):
			_library_top_moved(p)


## THE TOP OF [param p]'s LIBRARY MOVED ([member
## MtgPlayer.library_top_epoch], bug pass 0.60.19): every helper that takes
## the top card off a library, puts a card on it, or shuffles or reorders
## it calls this, journaled, so "for as long as that card remains on top"
## (Temporal Aperture) ends for good — a card that comes back to the top
## did not REMAIN there. With [param leaving], a card about to be taken
## out of the library: the top moves only when it IS the top card.
func _library_top_moved(p: MtgPlayer, leaving: CardInstance = null) -> void:
	if leaving != null and (p.library.is_empty() or p.library.back() != leaving):
		return   # from deeper down: the top card stays where it is
	_rec(p, &"library_top_epoch")
	p.library_top_epoch += 1


# ------------------------------------------------------------------ queries --

## The current Mtg.Step.
func current_step() -> int:
	return _turn_steps[_step_index]


## Does a [param step] still lie AHEAD this turn — after the one we are
## in, counting the combat and main a Relentless Assault inserted? This
## is what a printed "before X" rider asks: an X step yet to come. In an
## ordinary turn it is the canonical order read from the step we are in;
## with an extra combat pending, "before attackers are declared" is open
## again in the main phase that precedes it (the Master Warcraft ruling:
## a turn with several combat phases has the window before each of them).
## The step we are IN is not ahead: "before the combat damage step" is
## refused in the combat damage step.
func step_is_ahead(step: int) -> bool:
	return _turn_steps.find(step, _step_index + 1) != -1


## Is [param step] BEHIND us this turn — taken already and not coming
## back? "After X" riders read this: true only once every X step of the
## turn has passed. In an ordinary turn it is the canonical order again
## (Reset "after their upkeep" is open from the draw step on); a Glyph of
## Reincarnation "after combat" waits for the last combat of the turn.
func step_is_behind(step: int) -> bool:
	return _turn_steps.find(step) < _step_index and not step_is_ahead(step)

## The seat with id [param pid] (0 or 1).
func player(pid: int) -> MtgPlayer:
	return players[pid]

## The other seat. Two-player only by design (docs/ROADMAP.md); every
## "each opponent" clause in the 1997 pool has exactly one answer here.
func opponent_of(pid: int) -> int:
	return 1 - pid


## "As this artifact enters, choose an opponent" — Black Vise, The Rack,
## Cursed Rack. The question is put to [param controller]'s seat with the
## other seats' names as its lines, and the chosen seat's id comes back.
##
## At this table there is exactly one opponent ([method opponent_of]), so
## the answer is never in doubt — and THE CHOOSER IS PUT ANYWAY. The
## playtest of 2026-09-27: *"Black Vise card does not work"*, then the
## ruling — *"opponent chooser should fire and then effects upon upkeep"*.
## A Vise that arrived without a word looked like a Vise that did nothing;
## the printed line says a choice is made, and the player is shown making
## it. A seat that answers for itself (HumanAgent) is held open on this as
## on any other resolution question (docs/duel-todo.md §1.3), one line to
## pick; a seat that does not want to be asked takes the hint and the duel
## never pauses. Filed like every other ask, so the choice log carries it.
func choose_opponent(controller: int, source: CardInstance) -> int:
	var seats: Array[int] = []
	var labels: Array[String] = []
	for p in players:
		if p.id != controller:
			seats.append(p.id)
			labels.append(p.player_name)
	var picked: int = agents[controller].choose_option(self, controller, labels,
		"Choose an opponent for %s" % source.data.card_name, 0)
	return seats[clampi(picked, 0, seats.size() - 1)]

## The CardInstance with this id, or null. Ids are stable for the whole
## game and are how TargetRef, the UI and every delayed effect refer to
## objects — never by pointer, so a stale reference cannot resurrect one.
func find_instance(id: int) -> CardInstance:
	return _instances.get(id)

## Every battlefield permanent, both players, in entry (timestamp) order —
## the iteration order the continuous-effects pipeline relies on.
##
## PERFORMANCE: this is the engine's most-called query (the continuous
## pipeline, every state-based-action pass, ~70 card statics), so the list
## is CACHED and rebuilt only when the battlefield actually changes. The
## rebuild always produces a BRAND NEW array and never mutates the one it
## handed out, so a caller iterating the result while permanents die keeps
## a stable snapshot — the same guarantee the old copy-every-time version
## gave. Callers must treat the result as READ-ONLY.
func all_battlefield() -> Array[CardInstance]:
	if _battlefield_dirty:
		var out: Array[CardInstance] = []
		out.resize(_battlefield_order.size())
		var i := 0
		for id in _battlefield_order:
			out[i] = _instances[id]
			i += 1
		_battlefield_cache = out
		_rebuild_battlefield_index()
		_battlefield_dirty = false
	return _battlefield_cache


## The battlefield permanents that actually carry STATIC abilities, in
## timestamp order. Most permanents (lands, vanilla creatures) carry none,
## so the continuous pipeline walks this short list instead of the whole
## board — twice per recalculation, once per CR 613 sublayer.
func battlefield_with_statics() -> Array[CardInstance]:
	all_battlefield()   # refreshes the index when stale
	return _battlefield_statics


## The battlefield permanents carrying a TYPE-CHANGING static (CR 613 layer
## 4) — Blood Moon, Evil Presence, Kormus Bell, Titania's Song — or an
## ability-REMOVING one (layer 6), which the pipeline runs after layer 5.
## Usually empty, which is why the pipeline's first passes cost nothing.
func battlefield_with_type_statics() -> Array[CardInstance]:
	all_battlefield()
	return _battlefield_type_statics


## The battlefield permanents carrying a layer-6 ability GRANT (CR 613.6 —
## Flight, Fear, Lance, Concordant Crossroads, Fishliver Oil, the landwalk
## lords). [method ContinuousEffects._layer_six] applies them in timestamp
## order among the floating grants and the ability losses (CR 613.7).
func battlefield_with_ability_statics() -> Array[CardInstance]:
	all_battlefield()
	return _battlefield_ability_statics


## Derived indexes rebuilt with the battlefield cache:
## - [member _trigger_index]: which Mtg.EventType values ANY permanent
##   listens for, so dispatch_event can skip building a listener list for
##   the (very common) event nobody cares about;
## - [member _battlefield_statics] / [member _battlefield_cost_modifiers]:
##   the permanents worth iterating for continuous effects and for spell/
##   ability surcharges.
func _rebuild_battlefield_index() -> void:
	_trigger_index.clear()
	_battlefield_statics.clear()
	_battlefield_type_statics.clear()
	_battlefield_ability_statics.clear()
	_battlefield_cost_modifiers.clear()
	_battlefield_draw_replacements.clear()
	_battlefield_draw_step_replacements.clear()
	_sba_watch.clear()
	# FLANKING (CR 702.25a) is a BLOCKED trigger the recalculation
	# synthesises from a live keyword count — and a grant (Jabari's Banner)
	# changes that count without changing the battlefield, so this index
	# would not hear of it. BLOCKED fires once per block pair; always
	# listening for it costs nothing worth saving.
	_trigger_index[Mtg.EventType.BLOCKED] = true
	for inst in _battlefield_cache:
		for trig in inst.data.triggered_abilities:
			_trigger_index[trig.event_type] = true
			for event in trig.extra_event_types: _trigger_index[event] = true
		if not inst.data.static_abilities.is_empty():
			_battlefield_statics.append(inst)
			for st in inst.data.static_abilities:
				# The layer-6 GRANTS (CR 613.6), which are applied from the
				# timestamped layer-6 pass rather than from a statics pass.
				if st.changes_abilities \
						and not _battlefield_ability_statics.has(inst):
					_battlefield_ability_statics.append(inst)
				# Granted triggers (Energy Flux) are appended to OTHER
				# permanents' live lists by the recalculation that follows
				# this rebuild, so the granting static declares them.
				for granted_type in st.grants_trigger_types:
					_trigger_index[granted_type] = true
				# The EARLY passes' sources: layer 4 (types) and layer 6
				# (silencing). A silencer that changed no types used to be
				# missing from this list, so its layer-6 pass never saw it
				# and it ran late, in the general pass (2026-09-02).
				if st.changes_types or st.silences_abilities:
					_battlefield_type_statics.append(inst)
					break
		if not inst.data.cost_modifier.is_empty():
			_battlefield_cost_modifiers.append(inst)
		# Draws happen thousands of times a duel and almost nothing replaces
		# them, so the scan is indexed exactly like the statics are.
		if inst.data.draw_replacement.is_valid():
			_battlefield_draw_replacements.append(inst)
		if inst.data.draw_step_replacement.is_valid():
			_battlefield_draw_step_replacements.append(inst)
		if (inst.data.supertypes & (Mtg.Supertype.LEGENDARY | Mtg.Supertype.WORLD)) != 0 \
				or inst.data.is_aura() \
				or inst.data.sacrifice_if_you_control_subtype != "" \
				or inst.data.sacrifice_if_no_land_type != "" \
				or inst.data.sacrifice_condition.is_valid():
			_sba_watch.append(inst)


## Does ANY permanent on the battlefield subscribe to [param type]? Reads
## the same index [method dispatch_event] uses for its early-out, so a
## caller on a hot path can skip BUILDING the event as well as dispatching
## it. Only worth asking where the event is dispatched thousands of times a
## duel and heard by almost nothing — [method tap_for_mana]'s
## ABILITY_ACTIVATED, which runs for every land every turn.
func has_trigger_listener(type: int) -> bool:
	all_battlefield()
	return _trigger_index.has(type)


## Mark the battlefield snapshot stale. Called by every helper that adds
## to or removes from [member _battlefield_order].
func _battlefield_changed() -> void:
	_battlefield_dirty = true

## Find a battlefield permanent of [param pid] by card name (test/AI sugar).
func find_on_battlefield(pid: int, card_name: String) -> CardInstance:
	for inst in players[pid].battlefield:
		if inst.data.card_name == card_name:
			return inst
	return null

## Find a card in [param pid]'s hand by name.
func find_in_hand(pid: int, card_name: String) -> CardInstance:
	for inst in players[pid].hand:
		if inst.data.card_name == card_name:
			return inst
	return null


# ----------------------------------------------------------- player actions --
# All return "" on success or a refusal reason. See class doc.

## Play a land from hand (special action — no stack, CR 305).
## A FACE-DOWN exiled card is playable only by a seat that may LOOK at it
## (Three Wishes: "You may look at those cards for as long as they remain
## exiled. Until your next turn, you may play those cards" — CR 406.3); it
## stays hidden from everybody else until it is played (it is turned face
## up as it leaves exile, MtgGame.cast_spell / play_land).
func can_play_from_exile(pid: int, inst: CardInstance) -> bool:
	return inst != null and inst.zone == Mtg.Zone.EXILE \
		and (not inst.face_down or inst.exile_visible_to == pid) \
		and inst.exile_playable_by == pid and players[inst.owner_id].exile.has(inst)


## Available identities are public or in the player's own hand. A permission
## expands the source zone, never timing, land limits, or payment rules.
## A graveyard permission (Bösium Strip) adds the card it currently names;
## a zone permission (Pack 10 E5, [method grant_zone_play]) its graveyard
## lands and spells (Yawgmoth's Will) and the REVEALED top card of the
## library it names (Temporal Aperture) — never a hidden one (fair play).
func playable_cards(pid: int) -> Array[CardInstance]:
	var out: Array[CardInstance] = players[pid].hand.duplicate()
	for p in players:
		for inst in p.exile:
			if can_play_from_exile(pid, inst): out.append(inst)
	if not players[pid].graveyard_cast_permissions.is_empty():
		for inst in players[pid].graveyard:
			if can_play_from_zone(pid, inst): out.append(inst)
		var library := players[pid].library
		if not library.is_empty() and can_play_from_zone(pid, library.back()):
			out.append(library.back())
	return out


func grant_exile_play(inst: CardInstance, pid: int, next_upkeep := false) -> void:
	if inst == null or inst.zone != Mtg.Zone.EXILE: return
	if inst.face_down and inst.exile_visible_to != pid: return   # unseen: unplayable
	_rec(inst, &"exile_playable_by")
	_rec(inst, &"exile_play_until_upkeep_of")
	inst.exile_playable_by = pid
	inst.exile_play_until_upkeep_of = pid if next_upkeep else -1


# ------------------------------------------- casting from the graveyard --
# "Until end of turn, you may cast instant and sorcery spells from the top
# of your graveyard. If a spell cast this way would be put into a
# graveyard, exile it instead." (Bösium Strip.) A PERMISSION widens the
# zone a spell may be cast from (CR 601.3) and nothing else: timing, the
# mana and every other cost stay the printed ones.

## Grant [param pid] the right, until end of turn, to cast spells passing
## [param filter] (Callable(card) -> bool; unset = any) from their own
## graveyard — only its TOP card when [param top_only]. With
## [param exile_instead] a spell cast this way is exiled wherever it would
## go to a graveyard (CR 614.1). Journaled; cleared at cleanup.
func grant_graveyard_cast(pid: int, filter: Callable, desc: String,
		top_only := true, exile_instead := true, source: CardInstance = null) -> void:
	_rec(players[pid], &"graveyard_cast_permissions")
	players[pid].graveyard_cast_permissions.append({"filter": filter, "desc": desc,
		"top_only": top_only, "exile_instead": exile_instead,
		"source_id": source.id if source != null else -1})
	log_line("%s may cast %s from their graveyard this turn" % [players[pid].player_name, desc])


## The permission row that lets [param pid] cast [param inst] from their
## graveyard right now, or {} — the card must be theirs, in their
## graveyard, on top when the permission says so, and pass its filter.
## Never a LAND: a land is played, not cast — a `lands` zone permission
## covers it ([method zone_play_permission], Pack 10 E5).
func graveyard_cast_permission(pid: int, inst: CardInstance) -> Dictionary:
	if inst == null or inst.zone != Mtg.Zone.GRAVEYARD or inst.is_land():
		return {}
	return zone_play_permission(pid, inst)


## May [param pid] cast [param inst] from their graveyard right now?
func can_cast_from_graveyard(pid: int, inst: CardInstance) -> bool:
	return not graveyard_cast_permission(pid, inst).is_empty()


# ---------------------------------------- playing from another zone --
# Pack 10 E5. "Until end of turn, you may play lands and cast spells from
# your graveyard" (Yawgmoth's Will) and "Until end of turn, for as long as
# that card remains on top of your library, ... you may play that card
# without paying its mana cost" (Temporal Aperture): Bösium Strip's
# permission (above) widened to LANDS — PLAYED from there, so they spend
# the land drop (CR 305.1, 305.2) — to the TOP card of the library, and to
# a FREE cast: "without paying its mana cost" is an alternative cost (CR
# 118.9), offered as payment rows of its own ([method payment_rows]), X is
# 0 (CR 107.3b), and the printed rows are refused from there
# ([method zone_play_row_refusal]). A permission widens the zone a card may
# be played from (CR 601.3) and nothing else: timing, the land drop and
# every other cost stay. The rows share Bösium Strip's journaled list
# ([member MtgPlayer.graveyard_cast_permissions]), so they are cleared at
# cleanup with it.

## Grant [param pid] an until-end-of-turn permission to PLAY cards from
## another of their own zones. [param spec]:
## - `zone`: Mtg.Zone.GRAVEYARD (default) or Mtg.Zone.LIBRARY;
## - `spells` (default true) / `lands` (default false): cast spells / play
##   lands from there (a land as the turn's land drop);
## - `card`: the one CardInstance the permission names (its graveyard
##   incarnation is pinned, CR 400.7). REQUIRED for the library, whose
##   permission is always for its TOP card: a library card is hidden, and
##   only the card an effect has revealed may be offered (fair play) — so
##   a draw, a shuffle or a card put on top of it ends the permission;
## - `top_only` (the graveyard's; default false): only its top card;
## - `filter`: Callable(card) -> bool;
## - `free`: "you may play that card without paying its mana cost" — cast
##   only through the "Without paying its mana cost" rows;
## - `exile_instead`: a spell cast this way is exiled wherever it would go
##   to a graveyard (CR 614.1);
## - `while`: Callable(game, card) -> bool — "for as long as ...": the
##   permission holds only while it answers true;
## - `source`: the card granting it (named on the free row and the stack);
## - `desc`: the log's words for what may be played.
## Journaled; cleared at cleanup.
func grant_zone_play(pid: int, spec: Dictionary) -> void:
	var zone := int(spec.get("zone", Mtg.Zone.GRAVEYARD))
	var card: CardInstance = spec.get("card", null)
	var source: CardInstance = spec.get("source", null)
	_rec(players[pid], &"graveyard_cast_permissions")
	players[pid].graveyard_cast_permissions.append({"zone": zone,
		"filter": spec.get("filter", Callable()), "desc": String(spec.get("desc", "")),
		"top_only": bool(spec.get("top_only", false)) or zone == Mtg.Zone.LIBRARY,
		"exile_instead": bool(spec.get("exile_instead", false)),
		"source_id": source.id if source != null else -1,
		"spells": bool(spec.get("spells", true)), "lands": bool(spec.get("lands", false)),
		"free": bool(spec.get("free", false)),
		"card_id": card.id if card != null else -1,
		"entry": card.graveyard_entry if card != null and zone == Mtg.Zone.GRAVEYARD else -1,
		"while": spec.get("while", Callable())})
	var what := String(spec.get("desc", ""))
	if what == "":
		what = "the top card of their library" if zone == Mtg.Zone.LIBRARY \
			else "cards from their graveyard"
	log_line("%s may play %s this turn" % [players[pid].player_name, what])


## Every permission row that lets [param pid] play [param inst] from where
## it lies right now — their OWN graveyard, or the top of their own library
## for a row naming that card — in grant order. A land needs a `lands` row,
## a spell a `spells` row. Pure.
func _zone_play_rows(pid: int, inst: CardInstance) -> Array:
	var out: Array = []
	if inst == null or pid < 0 or pid >= players.size() or inst.owner_id != pid:
		return out
	var rows := players[pid].graveyard_cast_permissions
	if rows.is_empty():
		return out
	var pile: Array[CardInstance]
	if inst.zone == Mtg.Zone.GRAVEYARD:
		pile = players[pid].graveyard
	elif inst.zone == Mtg.Zone.LIBRARY:
		pile = players[pid].library
	else:
		return out
	if pile.is_empty() or not pile.has(inst):
		return out
	var land := inst.is_land()
	for row in rows:
		if int(row.get("zone", Mtg.Zone.GRAVEYARD)) != inst.zone: continue
		if land and not bool(row.get("lands", false)): continue
		if not land and not bool(row.get("spells", true)): continue
		if bool(row.get("top_only", true)) and pile.back() != inst: continue
		var card_id := int(row.get("card_id", -1))
		if inst.zone == Mtg.Zone.LIBRARY and card_id < 0: continue   # a hidden card is never offered
		if card_id >= 0 and card_id != inst.id: continue
		if inst.zone == Mtg.Zone.GRAVEYARD and card_id >= 0 \
				and int(row.get("entry", -1)) != inst.graveyard_entry: continue
		var filter: Callable = row.get("filter", Callable())
		if filter.is_valid() and not bool(filter.call(inst)): continue
		var hold: Callable = row.get("while", Callable())
		if hold.is_valid() and not bool(hold.call(self, inst)): continue
		out.append(row)
	return out


## The permission row that lets [param pid] PLAY [param inst] from their
## graveyard or the top of their library right now ([method
## grant_zone_play], Bösium Strip's [method grant_graveyard_cast] too), or
## {}. A row that lets the printed cost be paid wins over a `free` one, so
## the row returned is `free` only when nothing else covers the card —
## and then it is cast only without paying its mana cost.
func zone_play_permission(pid: int, inst: CardInstance) -> Dictionary:
	var rows := _zone_play_rows(pid, inst)
	for row in rows:
		if not bool(row.get("free", false)):
			return row
	return rows[0] if not rows.is_empty() else {}


## May [param pid] play [param inst] — cast it, or play it as a land — from
## their graveyard or the top of their library right now? The question the
## duel screen's piles, SGManalink and [method playable_cards] ask.
func can_play_from_zone(pid: int, inst: CardInstance) -> bool:
	return not zone_play_permission(pid, inst).is_empty()


## Why [param pid] can't cast [param inst] in payment row [param mode]
## because a FREE zone permission alone lets them cast it from where it
## lies (Temporal Aperture: "you may play that card without paying its
## mana cost") and [param mode] is not one of its "Without paying its mana
## cost" rows — "" otherwise. [method cast_spell] asks it; it is pure, so a
## row menu may grey a row with it.
func zone_play_row_refusal(pid: int, inst: CardInstance, mode: int) -> String:
	if inst == null or (inst.zone != Mtg.Zone.GRAVEYARD and inst.zone != Mtg.Zone.LIBRARY):
		return ""
	var row := zone_play_permission(pid, inst)
	if row.is_empty() or not bool(row.get("free", false)):
		return ""
	if bool(payment_option_for(pid, inst.data, mode, inst).get("zone_free", false)):
		return ""
	return "%s can be cast from your %s only without paying its mana cost" % [
		inst.data.card_name, "library" if inst.zone == Mtg.Zone.LIBRARY else "graveyard"]


## The FREE permission row covering [param inst] for [param pid], or {} —
## the rows [method payment_rows] adds its free rows for.
func _zone_free_permission(pid: int, inst: CardInstance) -> Dictionary:
	for row in _zone_play_rows(pid, inst):
		if bool(row.get("free", false)):
			return row
	return {}


## The "Without paying its mana cost" row built on printed row
## [param base_row] (index [param index]) under the free permission
## [param perm]: {0} and an alternative cost (CR 118.9; X is 0, CR
## 107.3b); a buyback row keeps its buyback, any other additional cost
## stays (CR 118.9d). `zone_free` marks it for [method
## zone_play_row_refusal]; the granting card, when known, is named
## (`granted_by`, as a permanent's granted row is).
func _zone_free_row(base_row: Dictionary, index: int, perm: Dictionary) -> Dictionary:
	var base: Dictionary = base_row.get("payment", {})
	var source := find_instance(int(perm.get("source_id", -1)))
	var pay := {"cost": ManaCost.parse(""), "alt": true, "zone_free": true}
	var label := "Without paying its mana cost"
	var printed_label := String(base_row.get("label", ""))
	if printed_label != "" and not printed_label.begins_with("Pay "):
		label = "%s — without paying its mana cost" % printed_label   # a mode's own words
	if bool(base.get("buyback", false)):
		pay["cost"] = CardData.sum_costs(pay["cost"], base["buyback_cost"])
		pay["buyback"] = true
		pay["buyback_cost"] = base["buyback_cost"]
		pay["buyback_text"] = base.get("buyback_text", "")
		if printed_label.begins_with("Pay "):
			label = "%s with buyback (%s)" % [label, String(base.get("buyback_text", ""))]
	var groups: Array = base.get("object_costs", [])
	if not groups.is_empty():
		pay["object_costs"] = groups
	if int(base.get("life", 0)) > 0:
		pay["life"] = int(base["life"])
	if source != null:
		pay["granted_by"] = source.id
		label = "%s (%s)" % [label, source.data.card_name]
	return {"label": label, "effects": base_row["effects"], "payment": pay,
		"effects_mode": index, "granted_by": source.id if source != null else -1}


## "You may discard this card any time you could cast an instant"
## (Circling Vultures, [member CardData.discard_special_action]): a SPECIAL
## ACTION (CR 116.2) taken from the hand — it needs priority, never uses
## the stack and cannot be responded to, and its taker receives priority
## again afterwards (CR 116.3). Not an effect's discard, so Library of
## Leng has no say (`by_effect` false). "" on success, else the refusal.
func discard_as_special_action(pid: int, inst: CardInstance) -> String:
	var err := _act_precheck(pid)
	if err != "":
		return err
	if inst == null or inst.zone != Mtg.Zone.HAND or inst.owner_id != pid \
			or not players[pid].hand.has(inst):
		return "that card is not in your hand"
	if not inst.data.discard_special_action:
		return "%s can't be discarded this way" % inst.data.card_name
	if priority_player != pid:
		return "you don't have priority"
	# The 1997 damage-prevention window admits prevention effects only
	# (`Duel.hlp`; the same refusal play_land gives).
	if awaiting_damage_prevention or awaiting_regeneration:
		return "no other kind of fast effects or spells are permitted " \
			+ "during damage prevention"
	log_line("%s discards %s (special action)" % [players[pid].player_name, inst.data.card_name],
		inst, "", pid)
	discard_cards(pid, [inst], false)
	_resume_priority(pid)
	return ""


## Is Word of Command's resolution making its player play a card right now
## (engine/player_command.gd keeps the record on the resolving item)?
func _commanded_play() -> bool:
	if _resolving_item == null or not _resolving_item.cost_paid.has("_command"):
		return false
	return bool((_resolving_item.cost_paid["_command"] as Dictionary).get("playing", false))


func play_land(pid: int, inst: CardInstance) -> String:
	var err := _act_precheck(pid)
	if err != "":
		return err
	if not inst.is_land():
		return "%s is not a land" % inst.data.card_name
	# Pack 10 E5: a land in the graveyard (Yawgmoth's Will) or on top of the
	# library (Temporal Aperture) under a zone permission is PLAYED from
	# there — the land drop and every timing rule below unchanged (CR
	# 305.1, 305.2).
	var from_zone := (inst.zone == Mtg.Zone.GRAVEYARD or inst.zone == Mtg.Zone.LIBRARY) \
		and can_play_from_zone(pid, inst)
	if not ((inst.zone == Mtg.Zone.HAND and inst.owner_id == pid) or can_play_from_exile(pid, inst)
			or from_zone):
		return "that land is not in your hand"
	var locked_why := hand_lock_reason(inst)
	if locked_why != "":
		return locked_why
	# CR 305.1: playing a land is a special action, taken only by a player
	# who HAS priority (during their own main phase, with an empty stack).
	if priority_player != pid:
		return "you don't have priority"
	if pid != active_player or ((not Mtg.is_main_step(current_step()) or not stack.is_empty())
			and not _commanded_play()):   # Word of Command: CR 305.2-3 only
		return "lands can only be played in your main phase with an empty stack"
	# A spell can deal damage in a main phase, so the window really can be
	# open here. `Duel.hlp`: "No other kind of fast effects or spells are
	# permitted" — and a land drop is not a prevention effect (§6.8).
	if awaiting_damage_prevention or awaiting_regeneration:
		return "no other kind of fast effects or spells are permitted " \
			+ "during damage prevention"
	if not land_drop_available(pid):
		return "you already played a land this turn"
	var land_banned_by := play_banned(pid, inst.data)
	if land_banned_by != "":
		return "%s can't be played (%s)" % [inst.data.card_name, land_banned_by]
	# "Lands can't enter the battlefield" is a SECOND, separate prohibition
	# (Worms of the Earth prints both lines). Asked here, before the card
	# leaves the hand and before the land drop is spent, so a player who
	# tries it is REFUSED rather than silently charged for nothing
	# (CONTRIBUTING.md rule 3).
	var entry_banned_by := entry_refused(inst, pid)
	if entry_banned_by != "":
		return "%s can't enter the battlefield (%s)" % [
			inst.data.card_name, entry_banned_by]
	# THE ENTRY PAYMENT'S QUESTIONS (bug pass 2026-10-04, H5-F4): Lotus
	# Vale's "sacrifice two untapped lands instead", Lake of the Dead's
	# Swamp. Every refusal is behind us and nothing has moved, so the land
	# drop can be HELD on the first question the seat has not answered
	# ([method _hold_entry_payment]) and replayed with the answer parked.
	var entry_answers := 0
	# A land that would have no abilities on the battlefield (Lotus Vale under
	# Blood Moon) pays no entry of its own (CR 614.12): nothing to ask.
	if inst.data.entry_payment.is_valid() and not _enters_without_abilities(inst, pid):
		_begin_cost_choices()
		if _hold_entry_payment(pid, inst):
			return ""
		entry_answers = _cost_answers
	if undo_log != null:
		_rec(players[pid], &"hand")
		_rec(players[pid], &"lands_played_this_turn")
	if inst.zone == Mtg.Zone.EXILE:
		_rec(players[inst.owner_id], &"exile")
		players[inst.owner_id].exile.erase(inst)
		_turn_face_up_leaving_exile(inst)
	elif from_zone and inst.zone == Mtg.Zone.GRAVEYARD:
		_rec(players[pid], &"graveyard")
		players[pid].graveyard.erase(inst)
	elif from_zone:
		_rec(players[pid], &"library")
		_library_top_moved(players[pid], inst)
		players[pid].library.erase(inst)
	else: players[pid].hand.erase(inst)
	players[pid].lands_played_this_turn += 1
	_put_on_battlefield(inst, pid)
	if entry_answers > 0:
		# An answer the payment did not take (a stale pick) must not wait
		# in the mailbox for the next question this land's name asks.
		agents[pid].end_resolution(inst.data.card_name)
	dispatch_event(Mtg.EventType.LAND_PLAYED, {"instance": inst, "controller": pid})
	log_line("%s plays %s" % [players[pid].player_name, inst.data.card_name],
		inst, "play", pid)
	# A special action: its taker receives priority afterwards (CR 116.3),
	# and state-based actions are checked first (CR 704.3) — the legend
	# rule for a second legendary land (Pack 9 F).
	_after_land_drop(pid)
	return ""


## The end of [method play_land]: the state-based check as the land's
## player receives priority. A human seat's question it would ask — "Keep
## which Tolarian Academy?" under the modern legend rule ([LegendRule]) —
## holds it first ([method RegenerationHold.hold_sweep]); the replay comes
## back here (`{"kind": "sweep", "at": "land"}`) with the land already
## played, so the land drop is made exactly once.
func _after_land_drop(pid: int) -> void:
	if RegenerationHold.hold_sweep(self, {"kind": "sweep", "at": "land", "pid": pid}):
		return
	check_state_based_actions()


## Activate a mana ability (tap a land / Sol Ring...). Does not use the
## stack (CR 605.3) and needs no priority — usable any time you could pay
## a cost. [param ability_index] picks among the card's mana abilities.
## CHANNEL: "any time you could activate a mana ability, you may pay 1
## life. If you do, add {C}." A player-level mana source, so it is an
## ACTION on the game rather than an ability on a permanent — the UI, the
## AI and a test all reach it the same way, and it obeys the same timing
## gate [method tap_for_mana] does (CR 605.3a: any time a cost could be
## paid, including in the middle of paying one).
##
## Life may be paid down to exactly 0 (CR 118.4), and the state-based
## actions then do what they always do — which is the whole Channel-Fireball
## story.
func pay_life_for_mana(pid: int, amount := 1) -> String:
	if game_over:
		return "the game is over"
	if awaiting_choice != null:
		return "waiting for a choice to be made"
	if pid < 0 or pid >= players.size():
		return "no such player"
	if not players[pid].life_for_mana:
		return "you have no way to turn life into mana"
	if amount <= 0:
		return "pay at least 1 life"
	if players[pid].life < amount:
		return "not enough life to pay %d" % amount
	adjust_life(pid, -amount)
	players[pid].mana_pool.add(Mtg.ManaColor.C, amount)
	log_line("%s channels %d life into {C}" % [players[pid].player_name, amount])
	_emit_state()
	return ""


## Grant [param pid] Guardian Angel's rider on [param target]: "until end
## of turn, you may pay {1} any time you could cast an instant. If you do,
## prevent the next 1 damage that would be dealt to that permanent or
## player this turn." Spent through [method pay_for_prevention]; one entry
## per resolution, so two Angels on the same Bears are two permissions
## that each cost {1} per point — which is the same as one, and the
## duplicate is kept only so the log can name both.
func grant_paid_prevention(pid: int, target: TargetRef, desc: String,
		data: CardData = null) -> void:
	if target == null or target.is_damage or target.is_ability:
		return
	if not target.is_player:
		var inst := find_instance(target.instance_id)
		if inst == null or inst.zone != Mtg.Zone.BATTLEFIELD:
			return
	_rec(players[pid], &"paid_prevention")
	players[pid].paid_prevention.append({"target": target, "desc": desc, "data": data})
	log_line("%s may pay {1} to prevent 1 more damage to %s this turn (%s)" % [
		players[pid].player_name, target_label(target), desc])


## The rider [param pid] holds on [param target], or an empty Dictionary.
## The UI's "can this be bought?" question and the AI's; the action itself
## is [method pay_for_prevention].
func paid_prevention_for(pid: int, target: TargetRef) -> Dictionary:
	if target == null or pid < 0 or pid >= players.size():
		return {}
	for entry in players[pid].paid_prevention:
		if (entry["target"] as TargetRef).same_object(target):
			return entry
	return {}


## Every seat's riders on the object that just left the battlefield
## (CR 400.7). Called from the leave seam, so a Bears that is bounced and
## replayed the same turn is not "that permanent".
func _drop_paid_prevention_for(instance_id: int) -> void:
	for p in players:
		for i in range(p.paid_prevention.size() - 1, -1, -1):
			var ref: TargetRef = p.paid_prevention[i]["target"]
			if not ref.is_player and ref.instance_id == instance_id:
				_rec(p, &"paid_prevention")
				p.paid_prevention.remove_at(i)


## PAY {1} for one more point of prevention on [param target] (Guardian
## Angel's rider — see [method grant_paid_prevention]). "Any time you could
## cast an instant" is priority (CR 117.1a), the 1997 damage-prevention
## step included — that step is where the original's `@GUARDIAN_EFFECT`
## prompt ("Select a damage card.") lived — and never the regeneration
## step, which admits regeneration only. Paying does not use the stack:
## the point goes straight into the target's prevention pool, the same
## pool the spell's own X fills, and the pool is what
## [method _land_damage] draws down when damage lands. The 1997 game had
## no stack to put it on; under the CR it is an effect of the resolved
## spell, not an activated ability (CR 113.3b is "[Cost]: [Effect]"), so
## there is nothing to respond to either way.
func pay_for_prevention(pid: int, target: TargetRef) -> String:
	var err := _act_precheck(pid)
	if err != "":
		return err
	if priority_player != pid:
		return "you don't have priority"
	if awaiting_regeneration:
		return "only regeneration effects may be used now"
	var entry := paid_prevention_for(pid, target)
	if entry.is_empty():
		return "you have no prevention to buy for %s" % (
			"that" if target == null else target_label(target))
	var inst: CardInstance = null
	if not target.is_player:
		inst = find_instance(target.instance_id)
		if inst == null or inst.zone != Mtg.Zone.BATTLEFIELD:
			return "%s is no longer on the battlefield" % target_label(target)
	var one := ManaCost.parse("{1}")
	var pool: ManaPool = players[pid].mana_pool
	var subs: Array = players[pid].mana_substitutions
	if not pool.can_pay(one, 0, [], subs):
		return "can't pay {1}"
	pool.pay(one, 0, [], subs)   # not undoable (CR 601.2h), like any cost
	if inst != null:
		_rec(inst, &"prevention")
		_rec(inst, &"prevention_source")
		inst.prevention += 1
		var shield: CardData = entry.get("data")
		if shield != null:
			inst.prevention_source = shield   # the Angel's, for the table
	else:
		_rec(players[target.player_id], &"damage_prevention")
		players[target.player_id].damage_prevention += 1
	log_line("%s pays {1}: %s will prevent the next 1 damage to %s this turn" % [
		players[pid].player_name, String(entry["desc"]), target_label(target)])
	_emit_state()
	return ""


## Would [method tap_for_mana] refuse [param inst]'s mana ability
## [param ability_index] for [param pid] before any cost is weighed — the
## holds, the zone and who may tap it, phasing, the bans, "activate only as
## an instant", "only once each turn", a {T} on a tapped or summoning-sick
## source? "" when the source may be tapped as far as those go (its
## sacrifice, life, counters and floating-mana costs are still asked by
## the activation). The block tap_for_mana runs first, lifted out whole
## (2026-10-04) so SGManalink's options offer only sources the engine
## would take — a tapped land was listed as a source. Pure reads.
func mana_ability_refusal(pid: int, inst: CardInstance, ability_index := 0) -> String:
	if game_over:
		return "the game is over"
	# A mana ability skips [method _act_precheck] on purpose — CR 605.3a lets
	# one be activated any time a cost could be paid, including in the middle
	# of paying one. It still must not run while the duel is HELD OPEN on a
	# question, which is the one hold this method can raise itself.
	if awaiting_choice != null:
		return "waiting for a choice to be made"
	# Nor while the damage step waits for a division: nobody has priority
	# and no cost is being paid (CR 605.3a), and an Ashnod's Altar that ate
	# an attacker here left its planned damage standing (bug pass
	# 2026-10-03).
	if awaiting_damage_assignment:
		return "waiting for combat damage to be assigned"
	if loop_stopped_by >= 0:
		return LOOP_REFUSAL
	# LIVE mana abilities: a land turned into a Swamp taps for {B}.
	if inst.cur_mana_abilities.is_empty():
		return "%s has no mana ability" % inst.data.card_name
	if ability_index < 0 or ability_index >= inst.cur_mana_abilities.size():
		return "no such mana ability"
	var ability := mana_ability_for(pid, inst, ability_index)
	var borrowed := may_tap_foreign_land(pid, inst, ability_index)
	var object_why := OBJECT_COSTS.refusal(self, pid, ability.object_costs, inst)
	if object_why != "": return object_why
	if inst.zone == Mtg.Zone.BATTLEFIELD and inst.controller_id != pid and not borrowed:
		return "you don't control that permanent"
	if inst.zone != ability.activation_zone or ((inst.owner_id if inst.zone == Mtg.Zone.HAND else inst.controller_id) != pid and not borrowed):
		return "that mana ability is not available to you from this zone"
	if inst.phased_out:
		return "%s is phased out" % inst.data.card_name   # CR 702.26b
	# A mana ability IS an activated ability (CR 605.1a): Null Rod, Cursed
	# Totem and City of Solitude stop it too ([method activation_ban_reason]).
	var mana_banned_by := activation_ban_reason(pid, inst, ability, true)
	if mana_banned_by != "":
		return "%s's mana ability can't be activated (%s)" % [inst.data.card_name, mana_banned_by]
	# "Activate only as an instant" (Lion's Eye Diamond): only by a seat
	# HOLDING PRIORITY, outside every resolution and every cost payment —
	# never in the middle of casting a spell (the LED ruling; CR 605.1a).
	if ability.instant_only:
		if _act_precheck(pid) != "" or priority_player != pid or _resolving_item != null:
			return "%s: activate only as an instant (you need priority, not a payment in progress)" \
				% inst.data.card_name
	# "Activate only once each turn" (Wall of Roots).
	if not mana_ability_ready(inst, ability_index):
		return "activate only %s each turn" % ("once" if ability.max_per_turn == 1
			else "%d times" % ability.max_per_turn)
	# {T} in the cost: the usual case. Ashnod's Altar-style abilities skip
	# both the tap and (CR 302.6) the summoning-sickness gate.
	if ability.taps_source:
		if inst.tapped:
			return "%s is already tapped" % inst.data.card_name
		if inst.is_creature() and inst.summoning_sick \
				and not inst.has_keyword(Mtg.Keyword.HASTE):
			return "summoning sickness (CR 602.5g applies to {T} mana abilities too)"
	return ""


## [method tap_for_mana] as a PLAN step runs it ([method ManaPlanner.run_step]):
## [param planned] is the mana the plan priced this tap at, -1 when none —
## a "reveal any number" source (Metalworker) then offers the fewest cards
## that make it as its default instead of every card, so a {2} bill no
## longer reveals three, floats four and burns them (bug pass 0.60.19,
## h4-3). A seat that is asked still answers for itself. Its own entry
## point, so an override of tap_for_mana (the LAN projection) keeps its
## signature.
func tap_for_mana_as_planned(pid: int, inst: CardInstance, ability_index := 0,
		chosen := -1, planned := -1) -> String:
	var outer := _planned_amount
	_planned_amount = planned
	var result := tap_for_mana(pid, inst, ability_index, chosen)
	_planned_amount = outer
	return result


## Activate [param inst]'s mana ability [param ability_index] for
## [param pid]. [param chosen] is the colour a PLAN already picked for a
## colour-choice source (Fellwar Stone; [method ManaPlanner.step_of]) —
## one the ability offers is made without a question, any other value
## (the default -1, or the {C} an auto-tap plans a many-coloured Stone
## for) leaves the colour to the activating player as before.
func tap_for_mana(pid: int, inst: CardInstance, ability_index := 0,
		chosen := -1) -> String:
	# The mana a plan step priced this tap at ([method tap_for_mana_as_planned])
	# is this tap's alone; and a tap the ENGINE makes while it pays a cost
	# ([member _engine_paying]) holds nothing, so it starts no question count
	# of its own — the one running belongs to the action being paid for.
	var planned := _planned_amount
	_planned_amount = -1
	if _engine_paying == 0:
		_begin_cost_choices()
	var refusal := mana_ability_refusal(pid, inst, ability_index)
	if refusal != "":
		return refusal
	var ability := mana_ability_for(pid, inst, ability_index)
	var borrowed := may_tap_foreign_land(pid, inst, ability_index)
	# "Sacrifice a <filter>" costs need a legal body BEFORE anything is paid.
	# LEGALITY only — which body goes is asked below, once nothing can still
	# refuse (CR 601.2h; cast_spell carries the same split).
	var mana_bodies: Array[CardInstance] = []
	var mana_sacrifice: CardInstance = null
	if ability.sacrifice_filter.is_valid():
		for perm in players[pid].battlefield:
			# Most old abilities require another permanent. Explicitly allowed
			# self-sacrifices (such as Soldevi Adnate) use the same cost funnel.
			if (perm != inst or ability.sacrifice_allows_self) and ability.sacrifice_filter.call(perm):
				mana_bodies.append(perm)
		if mana_bodies.is_empty():
			return "no %s to sacrifice" % ability.sacrifice_filter_desc
	# "Remove a dream counter: Add {C}" (Rasputin Dreamweaver) — the
	# counters come off with the rest of the cost (CR 601.2h).
	if ability.counter_cost_kind != "" \
			and int(inst.counters.get(ability.counter_cost_kind, 0)) \
				< ability.counter_cost_count:
		return "not enough %s counters to remove" % ability.counter_cost_kind
	var drought_groups: Array = []
	if not mana_bodies.is_empty(): drought_groups.append({"bodies": mana_bodies, "count": 1})
	var drought_excluded: Array = [inst] if ability.sacrifice_source else []
	if not BLACK_SYMBOL_COST.can_pay(self, pid, ability.cost, drought_groups, drought_excluded):
		return "Drought requires a separate Swamp sacrifice for each black mana symbol"
	# CR 601.2h: the WHOLE cost is checked before any part of it is paid —
	# a refused activation must leave the pool, the counters and the
	# permanent exactly as they were.
	if ability.life_cost > 0 and players[pid].life < ability.life_cost:
		return "not enough life to pay %d" % ability.life_cost
	# Costed mana abilities ("{2}, {T}: Add …" — Celestial Prism, Coal
	# Golem) pay from the FLOATING pool only (they resolve mid-payment).
	if ability.cost != null and not players[pid].mana_pool.can_pay(ability.cost, 0, ability_mana_usage_keys(inst)):
		return "not enough floating mana (%s)" % ability.cost.text
	# THE COST IS PAYABLE — ask now, not before, and nothing below this line
	# can refuse. That is what lets both questions HOLD THE DUEL OPEN with
	# nothing but a record of this call to re-issue (docs/duel-todo.md §1.3):
	# there is no stack item to probe, and nothing to rewind either.
	var replay := {"kind": "mana", "pid": pid, "inst": inst,
		"index": ability_index, "chosen": chosen, "planned": planned}
	var object_picks := OBJECT_COSTS.choose(self, pid, inst, ability.object_costs, replay)
	if awaiting_choice != null: return ""
	var drought_picks := BLACK_SYMBOL_COST.choose(self, pid, inst, ability.cost, replay, drought_groups, drought_excluded)
	if awaiting_choice != null: return ""
	for i in drought_picks: mana_bodies.erase(i)
	if not mana_bodies.is_empty():
		var body_q := _cost_question(pid, inst, PlayerChoice.Kind.CARD,
			PlayerChoice.sacrifice_prompt(ability.sacrifice_filter_desc))
		body_q.candidates = mana_bodies
		if _hold_cost_choice(body_q, replay):
			return ""
		mana_sacrifice = _ask_cost_card(pid, inst, mana_bodies, body_q.prompt)
	# "Add one mana of any color that ..." (Fellwar Stone): the COLOUR is
	# part of activating the ability, not of resolving anything, so the
	# engine asks it here rather than the card asking from inside
	# `dynamic_color` — this is the only point in the activation where the
	# duel can still be held open for the answer. It is also asked ONCE:
	# `produce_into_for` is handed the result rather than calling back.
	var chosen_color := -1
	if ability.borrow_paid_land_type and not object_picks.is_empty():
		var land: CardInstance = object_picks[0].card
		var offered := mana_types_of(land)
		if not offered.is_empty():
			var question := _cost_question(pid, inst, PlayerChoice.Kind.COLOR, "Choose a mana type the untapped land could produce")
			question.colors.assign(offered)
			if _hold_cost_choice(question, replay): return ""
			chosen_color = _ask_cost_color(pid, inst, offered, question.prompt)
	# THE OWNER'S RULE (2026-09-17): a Stone whose opponent has lands of
	# ONE colour makes that colour — "we know" — with no question; one the
	# plan has already chosen a colour for makes that (the AI's plan, or a
	# human's whose choice the auto-tap only ever leaves to them); and only
	# a Stone with several colours on offer and nothing decided asks.
	if ability.color_options.is_valid():
		var offered: Array = ability.color_options.call(self, inst)
		if offered.size() == 1 or offered.has(chosen):
			chosen_color = chosen if offered.has(chosen) else int(offered[0])
		elif not offered.is_empty():
			var color_q := _cost_question(pid, inst, PlayerChoice.Kind.COLOR,
				PlayerChoice.mana_color_prompt(inst.data.card_name))
			color_q.colors.assign(offered)
			if _hold_cost_choice(color_q, replay):
				return ""
			chosen_color = _ask_cost_color(pid, inst, offered, color_q.prompt)
	# "Remove ANY NUMBER of charge counters" (the mana batteries): HOW MANY
	# is the activating player's call, made with the rest of the activation
	# (CR 601.2b) — `@MANABATTERY` (prompts.txt:566) is the original's own
	# question. Nothing to ask with no counters on; zero is a legal answer.
	var counters_spent := 0
	if ability.any_number_counter_kind != "":
		var have: int = int(inst.counters.get(ability.any_number_counter_kind, 0))
		if have > 0:
			var labels: Array[String] = []
			for n in have + 1:
				labels.append(str(n))
			var count_q := _cost_question(pid, inst, PlayerChoice.Kind.OPTION,
				"How many counters do you wish to spend for additional mana? (max: %d)"
				% have)
			count_q.options = labels
			count_q.hint = have
			if _hold_cost_choice(count_q, replay):
				return ""
			counters_spent = _ask_cost_option(pid, inst, labels, count_q.prompt, have)
	# "Reveal any number of artifact cards in your hand. Add {C}{C} for each
	# card revealed this way" (Metalworker — Pack 10 E8, CR 605.1a/701.16a):
	# HOW MANY, then — fewer than all — WHICH, asked with the rest of the
	# activation and each held for a human seat like a battery's count.
	var revealed: Array[CardInstance] = []
	if ability.reveal_filter.is_valid():
		var offered := ability.reveal_candidates(players[pid].hand)
		if not offered.is_empty():
			var counts: Array[String] = []
			for n in offered.size() + 1:
				counts.append(str(n))
			var reveal_q := _cost_question(pid, inst, PlayerChoice.Kind.OPTION,
				"How many %s cards do you reveal? (max: %d)" % [ability.reveal_desc, offered.size()])
			reveal_q.options = counts
			# The default is every card — or, for a tap a PLAN priced, the
			# fewest that make what it counted on (h4-3: a {2} bill revealed
			# three cards, floated four mana and burned it).
			var default_count := offered.size()
			if planned >= 0 and ability.reveal_per_card > 0:
				var short := planned - ManaPlanner.tap_amount(self, inst, ability, pid)
				default_count = clampi(ceili(float(short) / ability.reveal_per_card), 0, offered.size())
			reveal_q.hint = default_count
			var wanted := default_count
			if not _plan_answers(pid):
				if _hold_cost_choice(reveal_q, replay):
					return ""
				wanted = _ask_cost_option(pid, inst, counts, reveal_q.prompt, default_count)
			if wanted >= offered.size():
				revealed = offered
			elif _plan_answers(pid):
				# The engine paying for the seat shows the fewest NEW cards:
				# one already revealed in hand first (CR 701.16a).
				for card in offered:
					if card.revealed_in_hand and revealed.size() < wanted: revealed.append(card)
				for card in offered:
					if not revealed.has(card) and revealed.size() < wanted: revealed.append(card)
			else:
				var left: Array[CardInstance] = offered.duplicate()
				for n in wanted:
					var pick_q := _cost_question(pid, inst, PlayerChoice.Kind.CARD,
						"Select %s card to reveal." % ability.reveal_desc)
					pick_q.candidates = left
					if _hold_cost_choice(pick_q, replay):
						return ""
					var pick := _ask_cost_card(pid, inst, left, pick_q.prompt)
					revealed.append(pick)
					left.erase(pick)
	# THE MANA TRIGGERS' QUESTIONS, ASKED BEFORE THE TAP IS PAID (Pack 10 E8 —
	# CR 605.1b, 106.1, 605.3b): Fertile Ground's "one mana of any color" and
	# Mana Flare's "any type that land produced" resolve the moment the land
	# is tapped, where a human seat cannot be held; their choices are put
	# here, one per trigger (ManaPlanner.bonus_color_questions), and ride the
	# TAPPED_FOR_MANA event as `bonus_colors` {trigger source id: colour}.
	var bonus_colors := {}
	# A tap that makes no mana fires none of them (CR 106.12a — h4-2), so
	# the rows need what the riders asked above add.
	var rider_bonus := counters_spent * ability.bonus_per_counter \
		+ revealed.size() * ability.reveal_per_card
	for row in ManaPlanner.bonus_color_questions(self, inst, ability, pid, chosen_color,
			borrowed, rider_bonus):
		var asking: CardInstance = row["source"]
		var asks := int(row["asks"])
		var offered_colors: Array = row["colors"]
		var hint_color := int(row["hint"])
		var bonus_q := _cost_question(asks, asking, int(row["kind"]),
			PlayerChoice.mana_color_prompt(asking.data.card_name))
		bonus_q.adverse = asks != pid   # the land's controller, not the hand that tapped it
		if _plan_answers(asks):
			# The colour the plan counted the bonus as (h1-1).
			bonus_colors[asking.id] = hint_color
			continue
		if int(row["kind"]) == PlayerChoice.Kind.OPTION:
			var type_labels: Array[String] = []
			for color in offered_colors:
				type_labels.append(Mtg.COLOR_NAMES[int(color)])
			bonus_q.options = type_labels
			bonus_q.hint = maxi(offered_colors.find(hint_color), 0)
			if _hold_cost_choice(bonus_q, replay):
				return ""
			bonus_colors[asking.id] = int(offered_colors[_ask_cost_option(asks, asking,
				type_labels, bonus_q.prompt, int(bonus_q.hint))])
		else:
			bonus_q.colors.assign(offered_colors)
			bonus_q.hint = hint_color
			if _hold_cost_choice(bonus_q, replay):
				return ""
			var hint_first: Array = [hint_color]   # _ask_cost_color's hint is the first
			for color in offered_colors:
				if int(color) != hint_color:
					hint_first.append(int(color))
			bonus_colors[asking.id] = _ask_cost_color(asks, asking, hint_first, bonus_q.prompt)
	if ability.cost != null:
		players[pid].mana_pool.pay(ability.cost, 0, ability_mana_usage_keys(inst))
	if ability.counter_cost_kind != "":
		var left: int = int(inst.counters.get(ability.counter_cost_kind, 0)) \
			- ability.counter_cost_count
		_rec(inst, &"counters")
		if left <= 0:
			inst.counters.erase(ability.counter_cost_kind)
		else:
			inst.counters[ability.counter_cost_kind] = left
		_counter_removal_event(inst, ability.counter_cost_kind, ability.counter_cost_count)
	if counters_spent > 0:
		var kind := ability.any_number_counter_kind
		var kept: int = int(inst.counters.get(kind, 0)) - counters_spent
		_rec(inst, &"counters")
		if kept <= 0:
			inst.counters.erase(kind)
		else:
			inst.counters[kind] = kept
		_counter_removal_event(inst, kind, counters_spent)
	# The counters a cost took may have been part of the source's size
	# (Workhorse's +1/+1, Pack 9 F): recompute its characteristics now, as
	# the E7 object counter cost does — the state-based check below (or the
	# next one, mid-payment) must see the 0/0.
	if ability.counter_cost_kind != "" or counters_spent > 0:
		recalculate()
	var bonus: int = counters_spent * ability.bonus_per_counter \
		+ revealed.size() * ability.reveal_per_card
	if not revealed.is_empty():
		# Revealed to every player (CR 701.16a): the names are public now.
		var shown: Array = []
		for card in revealed:
			shown.append(card.data.card_name)
		reveal_information(-1, "%s — revealed from %s's hand" % [inst.data.card_name,
			players[pid].player_name], shown)
		log_line("%s reveals %s (%s)" % [players[pid].player_name,
			", ".join(PackedStringArray(shown)), inst.data.card_name], inst, "", pid)
	OBJECT_COSTS.pay(self, pid, object_picks)
	if ability.life_cost > 0:
		adjust_life(pid, -ability.life_cost)
	_count_loop_step(pid)
	if ability.max_per_turn > 0:
		_rec(inst, &"ability_uses")
		var use_key := "mana:%d" % ability_index
		inst.ability_uses[use_key] = int(inst.ability_uses.get(use_key, 0)) + 1
	if ability.put_counter_kind != "":
		# "Put a -0/-1 counter on this creature:" (Wall of Roots) — a cost,
		# paid before the mana is made; a counter that kills the source
		# still leaves its mana (the mana ability has already resolved by
		# the time anyone could act, CR 605.3a).
		add_counters(inst, ability.put_counter_kind, maxi(1, ability.put_counter_count))
	if ability.taps_source:
		# A masked creature tapped for mana it was given is turned face up
		# as it taps (Illusionary Mask; bug hunt 2026-10-21).
		_turn_face_up_quietly(inst)
		if undo_log != null: _rec(inst, &"tapped")
		inst.tapped = true
	# What this activation actually made — Mana Flare's bonus must match the
	# colour a dynamic source produced, not the seed colour it was built
	# with. Captured BEFORE any side effect can reroll it (Gem Bazaar).
	var produced_color: int = ability.produces[0][0]
	if chosen_color != -1:
		produced_color = chosen_color
	elif ability.dynamic_color.is_valid():
		produced_color = int(ability.dynamic_color.call(self, inst))
	# "Until end of turn, if you tap a land you control for mana, it produces
	# {U} instead of any other type" (Deep Water). The AMOUNT is whatever
	# the ability would have made, so the production runs into a scratch
	# pool and only its total crosses over — which keeps this working for
	# dynamic amounts (the Urzatron) without knowing how they are computed.
	var recolor: int = ability.forced_output_color
	if recolor == 0 and not borrowed: recolor = players[pid].land_mana_becomes
	var output := ManaPool.new() if borrowed else players[pid].mana_pool
	var made_before := output.total()
	# EVERY type this activation made, for "one mana of any type that land
	# produced" (Mana Flare): the first colour as it came out above, plus
	# any later literal entry — a two-type ability lets the Flare's player
	# choose (Duel.hlp, Mana Flare). `color` stays the first, for the
	# mono-producing lands that are the whole pool.
	var produced_types: Array = [produced_color]
	if ManaPlanner.replaced_makes_nothing(self, inst, ability, pid):
		# CR 106.12b: "instead of any other type and amount" (Contamination)
		# replaces a mana PRODUCTION event — an empty Gaea's Cradle has none
		# to replace, so it makes nothing at all (lead ruling, h4-Q1).
		produced_types.clear()
	elif ability.borrow_paid_land_type and chosen_color == -1:
		produced_types.clear() # a land with no mana ability supplies no type
	elif recolor != 0 and inst.is_land() and not ability.scales_with_sacrifice_mv:
		var scratch := ManaPool.new()
		ability.produce_into_for(scratch, self, inst, chosen_color, bonus, pid)
		if ability.restriction_key == "": output.add(recolor, scratch.total())
		else: output.add_restricted(recolor, scratch.total(), ability.restriction_key)
		produced_color = recolor
		produced_types = [recolor]
	elif ability.scales_with_sacrifice_mv and mana_sacrifice != null:
		var scaled: int = mana_sacrifice.data.cost.mana_value()
		if ability.restriction_key == "":
			output.add(ability.produces[0][0], scaled)
		else:
			output.add_restricted(
				ability.produces[0][0], scaled, ability.restriction_key)
	else:
		ability.produce_into_for(output, self, inst, chosen_color, bonus, pid)
		for i in range(1, ability.produces.size()):
			var extra: int = int(ability.produces[i][0])
			if int(ability.produces[i][1]) > 0 and not produced_types.has(extra):
				produced_types.append(extra)
	var made := output.total() - made_before
	if borrowed:
		for color in output._mana:
			players[pid].mana_pool.add_restricted(int(color), int(output._mana[color]), "spell")
		for key in output._restricted:
			for color in output._restricted[key]:
				players[pid].mana_pool.add_restricted(int(color), int(output._restricted[key][color]), "spell:" + String(key))
	if mana_sacrifice != null:
		sacrifice_permanent(mana_sacrifice)
	if ability.side_effect.is_valid():
		_rec_mana_side_effect(inst)
		ability.side_effect.call(self, inst, pid)
	# Mana triggers (Mana Flare, Wild Growth) fire off-stack right now.
	#
	# TWO PLAYERS, TWO KEYS (2026-09-10). This event's four watchers are
	# worded two different ways: Manabarbs deals its damage "to THAT
	# PLAYER" and Mana Flare has "THAT PLAYER adds", both meaning the hand
	# that tapped the land, while Gauntlet of Might and Wild Growth say
	# "ITS CONTROLLER", meaning the land's. So it carries both, the way
	# Mtg.EventType.ABILITY_ACTIVATED does: `controller` is the
	# PERMANENT'S controller, as on every other event in the catalogue,
	# and `player` is the ACTING one. Piracy can make these different seats:
	# borrowing a land's mana ability does not change its controller.
	if inst.is_land() and ability.taps_source:
		# "Each player who tapped a land for mana this turn" (Desolation):
		# the ACTING player, whoever controls the land (Piracy).
		if not players[pid].tapped_land_for_mana_this_turn:
			_rec(players[pid], &"tapped_land_for_mana_this_turn")
			players[pid].tapped_land_for_mana_this_turn = true
		var tapped_data := {"instance": inst, "controller": inst.controller_id, "player": pid,
			"color": produced_color, "colors": produced_types}
		if not bonus_colors.is_empty():
			tapped_data["bonus_colors"] = bonus_colors   # asked above (Pack 10 E8)
		# CR 106.12a: "is tapped for mana" triggers when the ability RESOLVES
		# AND PRODUCES MANA — an empty Gaea's Cradle, Tolarian Academy or
		# Serra's Sanctum was still tapped for mana (Desolation's flag above,
		# CR 106.12) but feeds no Mana Flare, Fertile Ground or Manabarbs
		# (bug pass 0.60.19, h4-2).
		if made > 0:
			dispatch_event(Mtg.EventType.TAPPED_FOR_MANA, tapped_data)
	# "Becomes tapped" triggers (City of Brass) — normal stacked triggers.
	#
	# `controller` IS THE PERMANENT'S CONTROLLER on this event, as on every
	# other event that carries the key (see Mtg.EventType.ABILITY_ACTIVATED,
	# which spells the convention out and carries the ACTING player in a
	# second key, `player`, precisely because the two are not the same
	# thing). "Becomes tapped" is a state change of the permanent, not an
	# action of a player: every watcher in the pool asks whose permanent it
	# was — Psychic Venom stings the land's controller, Lifetap wants "a
	# Forest AN OPPONENT controls", Powerleech drinks off "an artifact an
	# opponent controls". Two sites here used to send the ACTIVATING player
	# instead (fixed 2026-09-09); no card read the key, so nothing was
	# wrong, and the next one to read it would have been.
	#
	# TAPPED_FOR_MANA, dispatched above, keeps the SAME convention on its
	# `controller` key and carries the acting player beside it as `player`
	# — see the note there for why it needs both.
	if ability.taps_source:
		dispatch_event(Mtg.EventType.BECAME_TAPPED,
			{"instance": inst, "controller": inst.controller_id})
	# CR 605.1a: a mana ability is still an ACTIVATED ability, so "whenever
	# a player activates an ability of ..." hears one (Artifact Possession,
	# Powerleech and Haunting Wind all watch artifacts, and Ashnod's Altar
	# is an artifact whose mana ability costs a sacrifice, not a tap). The
	# listener check is the hot-path guard Mtg.EventType.ABILITY_ACTIVATED
	# documents — this runs for every land, every turn.
	if has_trigger_listener(Mtg.EventType.ABILITY_ACTIVATED):
		dispatch_event(Mtg.EventType.ABILITY_ACTIVATED, {
			"instance": inst, "controller": inst.controller_id, "player": pid,
			"ability": ability, "index": ability_index,
			"taps": ability.taps_source,
			"stack_id": -1,   # a mana ability never uses the stack
		})
	if ability.exile_source:
		exile_from_hand(inst)
	elif ability.sacrifice_source:
		# "{T}, Sacrifice ...:" — the mana is already in the pool; the
		# permanent goes to the graveyard as part of the cost (Black Lotus).
		sacrifice_permanent(inst)
	else:
		_recalculate_for_tap_change()
	for i in drought_picks: sacrifice_permanent(i)
	# A mana ability is an activated ability, so its activator receives
	# priority afterward (CR 117.3c) — the moment a trigger the tap fired
	# (Relic Bind's "whenever enchanted artifact becomes tapped") is put on
	# the stack and its controller names its target (CR 603.3d). A human
	# seat's question holds the duel open here; priority does not move.
	# State-based actions are checked first (CR 704.3, Pack 9 F): the
	# Workhorse that paid its last +1/+1 counter for this mana dies now.
	# Not while the mana pays for something still being done — a cast or
	# activation in progress (the stack is frozen), an attack or block
	# being declared (its tax) — and not inside a resolution (the hold):
	# no player receives priority there (CR 601.2g-h, 508.1g-h).
	_after_mana_tap()
	return ""


## The end of [method tap_for_mana]: the state-based sweep and the trigger
## targets as the activator receives priority (see the notes there). A held
## sweep's replay comes back here (`{"kind": "sweep", "at": "mana"}`).
func _after_mana_tap() -> void:
	if not _stack_frozen and not awaiting_attackers and not awaiting_blockers \
			and awaiting_choice == null:
		# A human seat's creature the sweep would destroy with shields that
		# differ — the mana ability's cost left it lethal damage (Workhorse's
		# counter) — holds it first; never while the engine pays or a
		# resolution taps ([method RegenerationHold.hold_sweep] refuses).
		if RegenerationHold.hold_sweep(self, {"kind": "sweep", "at": "mana"}):
			return
		check_state_based_actions()
	# Nobody receives priority after a tap the ENGINE made paying a cost, or
	# one a resolution made (Drain Power): the trigger's target is named the
	# next time a player would receive priority (CR 603.3) — a hold here
	# re-issued only this tap and lost the payment around it (h1-1).
	if _engine_paying == 0 and _resolving_item == null \
			and _hold_trigger_targets(priority_player):
		return
	_emit_state()


## Is [param pid] forbidden to cast or play [param data] right now? ""
## when it is legal, else the banning permanent's name (City in a Bottle).
## "Until that player's next turn, that player plays with that card
## revealed in their hand and can't play it" (Firestorm Phoenix): stamp
## the card now in its owner's hand. Lifted by [method _end_turn] as its
## owner's next turn begins; wiped early if the card leaves the hand (the
## CardInstance `zone` setter — CR 400.7).
func _lock_in_hand(inst: CardInstance) -> void:
	if undo_log != null:
		_rec(inst, &"hand_lock_turn")
		_rec(inst, &"revealed_in_hand")
	inst.hand_lock_turn = turn_number
	inst.revealed_in_hand = true
	log_line("%s is revealed in %s's hand and can't be played until their next turn" % [
		inst.data.card_name, players[inst.owner_id].player_name])


## Why [param inst] may not be played from the hand it sits in right now
## (the Firestorm Phoenix lock), or "".
func hand_lock_reason(inst: CardInstance) -> String:
	if inst.zone == Mtg.Zone.HAND and inst.hand_lock_turn != -1:
		return "%s can't be played until your next turn" % inst.data.card_name
	return ""


## Lift every hand lock of [param pid]'s that was stamped on an earlier
## turn — "until your next turn" ends as that turn begins.
func _release_hand_locks(pid: int) -> void:
	for inst in players[pid].hand:
		if inst.hand_lock_turn == -1 or inst.hand_lock_turn == turn_number:
			continue
		if undo_log != null:
			_rec(inst, &"hand_lock_turn")
			_rec(inst, &"revealed_in_hand")
		inst.hand_lock_turn = -1
		inst.revealed_in_hand = false
		log_line("%s may be played again" % inst.data.card_name)


func play_banned(pid: int, data: CardData) -> String:
	# A ban is a STATIC ability of the permanent radiating it: it works only
	# while that permanent is on the battlefield and phased in (the list
	# below holds nothing else, CR 702.26b) and still has the ability — not
	# silenced (Titania's Song, CR 613 layer 6) and not a tapped artifact
	# under the 1997 rule (manual p.124) — the same gate entry_refused
	# applies to the entry bans. A callback that takes a FOURTH argument
	# is told the radiating permanent (Pack 10 E9), so the card can ask
	# for itself — Damping Engine's effect_ignored_by(source, pid); the
	# three-argument bans written before (Arcane Laboratory, City in a
	# Bottle) are called as they always were.
	for inst in all_battlefield():
		if not inst.data.play_ban.is_valid() or not is_present(inst) \
				or inst.cur_abilities_silenced or inst.cur_statics_suspended:
			continue
		var ban: Callable = inst.data.play_ban
		var banned: bool = bool(ban.call(self, pid, data, inst)) if ban.get_argument_count() >= 4 \
			else bool(ban.call(self, pid, data))
		if banned:
			return inst.data.card_name
	# Until-end-of-turn bans a resolved spell left behind (Solfatara,
	# Abeyance — [method add_floating_play_ban]).
	for ban in floating_play_bans:
		var who := int(ban["player"])
		if (who < 0 or who == pid) and bool((ban["filter"] as Callable).call(self, pid, data)):
			return String(ban["desc"])
	return ""


## "Target player can't play lands this turn" (Solfatara), "... can't cast
## instant or sorcery spells" (Abeyance): until end of turn, [param pid]
## (-1 = every player) can't play what [param filter] —
## `func(game: MtgGame, pid: int, data: CardData) -> bool` — accepts.
## [param desc] names the ban in the refusal. Read by [method play_banned]
## (so by the cast, the land drop and the AI's own checks); emptied at
## cleanup and journaled.
func add_floating_play_ban(pid: int, filter: Callable, desc: String) -> void:
	_rec(self, &"floating_play_bans")
	floating_play_bans.append({"player": pid, "filter": filter, "desc": desc})
	log_line("%s can't play some cards this turn (%s)" % [
		players[pid].player_name if pid >= 0 else "Every player", desc])


## "Activated abilities of artifacts can't be activated" — WHY [param pid]
## may not activate [param ability] of [param inst] right now, or "" when
## nothing forbids it. [param is_mana] says whether it is a mana ability
## (a [ManaAbility]; CR 605.1a — still an activated ability, which is why
## Null Rod stops a Mox). Two sources of bans: every battlefield permanent
## radiating [member CardData.activation_ban] (live — a silenced or
## phased-out source radiates nothing) and the until-end-of-turn
## [member floating_activation_bans]. Asked by [method activate_ability]
## (through [method ability_timing_refusal]), [method tap_for_mana] and
## [method ManaPlanner.sources], so no payment plan counts a banned source.
##
## The ban is a STATIC ability, gated exactly as [method play_banned]
## gates its own: present (CR 702.26b), not silenced (CR 613.1f) and —
## the 1997 rule (manual p.124, RulesOptions.tapped_artifacts_stop) — not
## a tapped noncreature artifact whose continuous effects have ceased. A
## Twiddled Null Rod or Cursed Totem used to keep banning under the fifth
## profile (Mirage bug pass, H3-F5).
func activation_ban_reason(pid: int, inst: CardInstance, ability: Variant, is_mana: bool) -> String:
	for source in all_battlefield():
		if not source.data.activation_ban.is_valid() or not is_present(source) \
				or source.cur_abilities_silenced or source.cur_statics_suspended:
			continue
		if bool(source.data.activation_ban.call(self, source, pid, inst, ability, is_mana)):
			return source.data.card_name
	for ban in floating_activation_bans:
		var who := int(ban["player"])
		if (who < 0 or who == pid) \
				and bool((ban["filter"] as Callable).call(self, pid, inst, ability, is_mana)):
			return String(ban["desc"])
	return ""


## Is ANY activation ban in force? The cheap gate [method
## ManaPlanner.sources] asks once per build before it asks
## [method activation_ban_reason] per source.
func has_activation_bans() -> bool:
	if not floating_activation_bans.is_empty():
		return true
	for source in all_battlefield():
		if source.data.activation_ban.is_valid():
			return true
	return false


## "Until end of turn, target player can't activate abilities that aren't
## mana abilities" (Abeyance): [param pid] (-1 = every player) can't
## activate what [param filter] —
## `func(game, pid, inst, ability, is_mana: bool) -> bool` — accepts.
## Emptied at cleanup (CR 514.2) and journaled.
func add_floating_activation_ban(pid: int, filter: Callable, desc: String) -> void:
	_rec(self, &"floating_activation_bans")
	floating_activation_bans.append({"player": pid, "filter": filter, "desc": desc})
	log_line("%s can't activate some abilities this turn (%s)" % [
		players[pid].player_name if pid >= 0 else "Every player", desc])


## WHAT is targeting with [param spec] from [param source]: a SPELL, an
## activated ABILITY or a TRIGGER (Mtg.StackKind) — for the bans worded
## "can't be the targets of spells or activated abilities" (Peace Talks),
## whose filters see only (source, spec). Read off the spec's owner: the
## spell's own effects or Aura target, one of the source's activated
## abilities (live list, so a granted one counts), or one of its triggers;
## a spec owned by none of them (a delayed trigger's) is a TRIGGER, unless
## the source is itself being cast.
func targeting_kind(source: CardInstance, spec: TargetSpec) -> int:
	if source == null or spec == null:
		return Mtg.StackKind.TRIGGER
	var data := source.data
	# A card off the battlefield targets with its spell effects only while
	# it is being cast — from the hand, or from exile with a permission —
	# or on the stack; a permanent never does.
	var being_cast := source.zone != Mtg.Zone.BATTLEFIELD
	if being_cast:
		if data.aura_target == spec:
			return Mtg.StackKind.SPELL
		for e in data.spell_effects:
			if e.target_spec == spec:
				return Mtg.StackKind.SPELL
		for m in data.modes:
			for e in m["effects"]:
				if e.target_spec == spec:
					return Mtg.StackKind.SPELL
	for ability in source.cur_activated_abilities:
		for e in ability.effects:
			if e.target_spec == spec:
				return Mtg.StackKind.ABILITY
	for ability in data.activated_abilities:
		for e in ability.effects:
			if e.target_spec == spec:
				return Mtg.StackKind.ABILITY
	for trig in source.cur_triggered_abilities:
		if trig.target_spec == spec:
			return Mtg.StackKind.TRIGGER
	for trig in data.triggered_abilities:
		if trig.target_spec == spec:
			return Mtg.StackKind.TRIGGER
	# Nothing of the card owns the spec: a delayed or zone trigger's — unless
	# the card is in the middle of being cast (an effect built on the fly).
	return Mtg.StackKind.SPELL if source.zone in [Mtg.Zone.HAND, Mtg.Zone.STACK] \
		else Mtg.StackKind.TRIGGER


## Does [param ability] — an [ActivatedAbility] or a [ManaAbility] — have
## {T} in its cost? Katabatic Winds' "activated abilities with {T} in their
## costs".
static func ability_has_tap_cost(ability: Variant) -> bool:
	if ability is ActivatedAbility:
		return (ability as ActivatedAbility).tap_cost
	if ability is ManaAbility:
		return (ability as ManaAbility).taps_source
	return false


## The RESTRICTION KEYS a spell qualifies for — which restricted mana
## ("spend this mana only to cast artifact spells") may pay for it.
func mana_usage_keys(data: CardData, inst: CardInstance = null) -> Array:
	var keys: Array = ["spell"]
	if inst != null: keys.append("spell_instance:%d" % inst.id)
	if inst != null and inst.zone == Mtg.Zone.EXILE:
		keys.append("exiled_card:%d:%d" % [inst.id, inst.exile_entry])
	if data.is_type(Mtg.CardType.ARTIFACT):
		keys.append("artifact")
	if data.is_creature():
		keys.append("creature")
	for key in keys.duplicate():
		if key != "spell": keys.append("spell:" + String(key))
	return keys

## Public characteristics only. This answers what a chosen land could
## produce, independently of whether its activation cost can be paid now.
func mana_types_of(land: CardInstance) -> Array[int]:
	var result: Array[int] = []
	for ability in land.cur_mana_abilities:
		var colors: Array = []
		if ability.color_options.is_valid(): colors = ability.color_options.call(self, land)
		elif ability.dynamic_color.is_valid(): colors = [ability.dynamic_color.call(self, land)]
		else:
			for pair in ability.produces: colors.append(pair[0])
		for color in colors:
			if int(color) in Mtg.ManaColor.values() and not result.has(int(color)): result.append(int(color))
	return result

## Artifact-ability mana is distinct from artifact-SPELL mana. Use live
## types: an animated or type-changed permanent may gain/lose eligibility.
func ability_mana_usage_keys(inst: CardInstance) -> Array:
	return ["artifact_ability"] if inst.is_type(Mtg.CardType.ARTIFACT) else []


# ============================ the X a spell is being cast for, and the DRY RUN --
#
# WHY THIS EXISTS. "Target artifact with mana value X" (Detonate) and
# "target spell with mana value X" (Spell Blast) are TARGETING
# restrictions (CR 115.4): the X is part of the spell's identity while it
# is being cast, so a target's legality cannot be answered without one.
# The X used to reach those filters exactly one way — [method cast_spell]
# stamping `memory["x_value"]` on its way past — which meant nobody could
# ask the question BEFORE announcing the spell. A planner that has to pay
# to find out is a planner that leaks mana: it taps its lands, the engine
# rules the target illegal, and the mana is gone (the AI did exactly that
# on Fire and Brimstone, Detonate and Orcish Catapult — docs/ROADMAP.md,
# "The AI block audit and dead-card sweep", class 4).
#
# The seam is two halves, and both are read-only:
#
#   * [method casting_x] is the ONE reader a card's filter uses. It
#     answers "what X is this card being cast for?" with the value a
#     planner has PROPOSED while trying an X on, and with the stamped one
#     otherwise — so the same filter gives the same answer at plan time,
#     at announcement and at resolution.
#   * [method cast_refusal] is [method cast_spell]'s whole validation half
#     run as a DRY RUN: same code, nothing paid, nothing moved, no roll
#     consumed, no question asked. `cast_spell` calls it too, so the two
#     can never drift.
#
# The proposal is scoped to one question and never observable outside it,
# so it needs no undo record and no snapshot entry: every push is matched
# by its pop inside the same synchronous call.

## Instance id -> the X a planner is currently TRYING ON for that card.
## Transient by construction (see the block comment above): pushed and
## popped around a single query, never left set between actions.
var _proposed_x: Dictionary = {}


## The X [param inst] is being cast for, as the game understands it right
## now: the value a planner has proposed while trying an X on, else the
## value [method cast_spell] stamped. A card whose TARGETING restriction
## reads its own X ("... with mana value X") must ask this and not
## `memory` directly, or it can only be asked after the mana is spent.
func casting_x(inst: CardInstance) -> int:
	if inst == null:
		return 0
	if _proposed_x.has(inst.id):
		return int(_proposed_x[inst.id])
	if _resolving_item != null and _resolving_item.card == inst:
		return _resolving_item.x_value
	return int(inst.memory.get("x_value", 0))


## Start proposing X = [param x] for [param inst]; returns what to hand
## [method _pop_proposed_x] to undo it (-1 = there was no proposal).
func _push_proposed_x(inst: CardInstance, x: int) -> int:
	if inst == null:
		return -1
	var was: int = int(_proposed_x.get(inst.id, -1))
	_proposed_x[inst.id] = maxi(x, 0)
	return was


func _pop_proposed_x(inst: CardInstance, was: int) -> void:
	if inst == null:
		return
	if was < 0:
		_proposed_x.erase(inst.id)
	else:
		_proposed_x[inst.id] = was


## THE CASTER, PROPOSED AS THE SPELL'S CONTROLLER (whole-project review
## 2026-10-21, engine-2). A spell is controlled by the player who casts it
## (CR 110.2), and the card is on the stack before its targets are chosen
## (CR 601.2a, 601.2c), so "target opponent", "your graveyard" and a
## shroud's exemption are judged from the CASTER's seat. The engine checks
## the targets before it moves the card, while its controller_id is still
## its owner's — the same seat for every card but one cast out of an
## opponent's library (Grinning Totem). So the caster is proposed for the
## checks and withdrawn right after them, as [method _push_proposed_x]
## does for X; [method cast_spell] makes it real as the card goes on the
## stack. Returns the seat to give back.
func _propose_caster(inst: CardInstance, pid: int) -> int:
	if inst == null:
		return -1
	var was := inst.controller_id
	inst.controller_id = pid
	return was


func _withdraw_caster(inst: CardInstance, was: int) -> void:
	if inst != null and was >= 0:
		inst.controller_id = was


## A card leaving the stack other than onto the battlefield is its OWNER's
## again: off the battlefield and the stack a card has no controller of
## its own (CR 110.2), and the engine reads its owner there. A spell cast
## out of an opponent's library (Grinning Totem) goes home this way —
## countered, fizzled, resolved, exiled (review 2026-10-21, engine-2).
## Journaled; a no-op for every card its owner cast.
func _spell_goes_home(inst: CardInstance) -> void:
	if inst != null and inst.controller_id != inst.owner_id:
		_rec(inst, &"controller_id")
		inst.controller_id = inst.owner_id


## Is [param ref] a legal target for [param spec] if [param source] were
## cast for X = [param x_value]? The prospective twin of
## [method TargetSpec.is_legal] — see the block comment above.
func target_legal_at(spec: TargetSpec, ref: TargetRef, source: CardInstance,
		x_value: int, earlier: Array = []) -> bool:
	var was := _push_proposed_x(source, x_value)
	var owner_seat := _propose_prospective_caster(source)
	var ok := spec.is_legal(self, ref, source, earlier)
	_withdraw_caster(source, owner_seat)
	_pop_proposed_x(source, was)
	return ok


## Every legal target for [param spec] if [param source] were cast for
## X = [param x_value]. The prospective twin of
## [method TargetSpec.legal_targets].
func legal_targets_at(spec: TargetSpec, source: CardInstance, x_value: int,
		earlier: Array = []) -> Array[TargetRef]:
	var was := _push_proposed_x(source, x_value)
	var owner_seat := _propose_prospective_caster(source)
	var out := spec.legal_targets(self, source, earlier)
	_withdraw_caster(source, owner_seat)
	_pop_proposed_x(source, was)
	return out


## The three prospective target readers above and [method
## target_refusal_at] judge a card about to be cast from its CASTER's
## seat (CR 110.2, see [method _propose_caster]): for a card a permission
## lets another seat play out of exile (Grinning Totem's thief), that
## seat — so the duel screen, SGManalink and the AI offer the stolen
## "target opponent" spell the thief's opponent (review 2026-10-21,
## engine-2). Every other source's controller_id already answers. Returns
## what to hand [method _withdraw_caster] (-1: nothing was proposed).
func _propose_prospective_caster(source: CardInstance) -> int:
	if source == null or source.zone != Mtg.Zone.EXILE or source.exile_playable_by < 0 \
			or source.exile_playable_by == source.controller_id:
		return -1
	return _propose_caster(source, source.exile_playable_by)


## Would [param inst]'s "Cast this spell only ..." rider admit a cast in
## [param pid]'s OWN main phase — either of them — with the board as it
## stands? True for a rider that names a moment its caster's turn also
## has (Berserk's "before the combat damage step", Rapid Fire's "before
## blockers are declared", Glyph of Reincarnation's "after combat"), false
## for one whose every legal moment is on the other side of the table or
## inside combat (Reset, Festival, Siren's Call, Teleport, False Orders,
## Blaze of Glory, Disharmony, Camouflage). A spell without a rider is
## trivially admitted.
##
## Asked by [method AiPlayer._cast_in_window], whose gate is exactly this
## question: a spell the main-phase planner could cast on some turn of
## its own belongs to that planner, and only a spell that NEVER gets a
## main-phase window may be cast outside one (docs/ROADMAP.md, the dead-
## card sweep's class 1). The rider is put the hypothetical the way
## [method target_legal_at] puts a spell an X: the turn structure is set
## to the caller's main phase for the length of one call and restored.
## Every rider in the pool reads only [member active_player] and [method
## current_step], and a rider is a predicate over the game — it moves
## nothing — so nothing else can notice the question being asked.
func rider_admits_own_main(pid: int, inst: CardInstance) -> bool:
	if inst == null or not inst.data.cast_condition.is_valid():
		return true
	var was_active := active_player
	var was_index := _step_index
	active_player = pid
	var admitted := false
	for step in [Mtg.Step.MAIN1, Mtg.Step.MAIN2]:
		_step_index = _turn_steps.find(step)
		if String(inst.data.cast_condition.call(self, pid)) == "":
			admitted = true
			break
	active_player = was_active
	_step_index = was_index
	return admitted


## Would [method cast_spell] refuse this announcement, and why? Everything
## it checks that can be answered without paying: the zone, priority and
## timing gates, the mode, the damage window, the whole target plan at
## THIS X (legality, the no-duplicate rule, the divided arithmetic, the
## arity a rolled or opponent-chosen slot demands) and the additional
## sacrifice cost. "" means only the mana is left to find.
##
## It is deliberately the SAME code the real cast runs, so a planner that
## asks first can never be surprised by an answer it did not mirror.
func cast_refusal(pid: int, inst: CardInstance, targets: Array = [],
		x_value := 0, mode := 0) -> String:
	return String(_cast_checks(pid, inst, targets, x_value, mode)["error"])


## Would [method cast_spell] refuse this announcement for a reason no
## CHOICE and no PAYMENT can fix — the zone, the hand lock, the ban list,
## the sorcery-speed window and the card's own "Cast this spell only ..."
## rider? "" means the announcement may be STARTED: the mode, the targets,
## X and the mana are all still ahead of it, and any of them may refuse it
## yet.
##
## It is the half of [method cast_refusal] that can be asked with NOTHING
## decided. `cast_refusal` wants the whole plan, so a spell whose targets
## have not been chosen yet is refused by it for the missing targets —
## which says nothing about whether the step allows the cast at all. A
## caller standing at the START of a cast — before a target has been
## named, before X has been asked for — asks this one instead.
##
## PRIORITY IS DELIBERATELY NOT AMONG THEM, and that is the one place this
## is narrower than the cast itself. Priority is a MOMENT, not a property
## of the card or of the clock: it crosses the table between one paced
## beat and the next, and a player who reaches for a card while the other
## seat is still finishing has always been allowed to start aiming and
## land the cast when it arrives. [method cast_spell] is still the referee
## on it, and refuses the submission if it never came.
func cast_timing_refusal(pid: int, inst: CardInstance) -> String:
	var err := _act_precheck(pid)
	if err != "":
		return err
	return _cast_announce_checks(pid, inst)


## Could [param pid] cast a SORCERY right now, as far as the clock goes —
## their own main phase with an empty stack (CR 307.1)? The Mirage flash
## riders' "if you cast it any time a sorcery couldn't have been cast"
## reads exactly this, before the spell itself is on the stack.
func sorcery_timing_open(pid: int) -> bool:
	return pid == active_player and Mtg.is_main_step(current_step()) and stack.is_empty()


## May [param inst] be cast any time [param pid] could cast an instant?
## FLASH (CR 702.8a, King Cheetah), the Mirage rider "you may cast this
## spell as though it had flash" ([member CardData.flash_rider]), or a
## seat permission "you may cast <these> spells this turn as though they
## had flash" ([method grant_flash], Winding Canyons).
func has_flash(pid: int, inst: CardInstance) -> bool:
	# Pack 9 E2: a permanent's STATIC permission (Rootwater Shaman) is in
	# [method _flash_without_rows]; a GRANTED ROW's flash (Aluren) opens the
	# clock here but holds only for that row — [method _cast_checks] refuses
	# the other rows ([method _p9e2_row_timing_refusal]).
	return _flash_without_rows(pid, inst) or _p9e2_row_flash(pid, inst)


## [method has_flash] without a granted row's flash: the keyword, the
## Mirage rider, a seat permission ([method grant_flash]) and a
## permanent's static permission ([method CardData.with_granted_flash],
## Pack 9 E2) — flash for every row of the spell.
func _flash_without_rows(pid: int, inst: CardInstance) -> bool:
	if inst.has_keyword(Mtg.Keyword.FLASH) or inst.data.has_keyword(Mtg.Keyword.FLASH) \
			or inst.data.flash_rider:
		return true
	for grant in flash_permissions:
		if int(grant["player"]) == pid and bool((grant["filter"] as Callable).call(self, inst)):
			return true
	return _p9e2_static_flash(pid, inst)


## The AI's and the duel screen's question for a response window: may
## [param pid] cast [param inst] NOW although a sorcery could not be —
## an instant, or a spell with flash in any of its three forms. Timing
## only, like [method cast_timing_refusal] (which it also asks).
func casts_at_instant_speed(pid: int, inst: CardInstance) -> bool:
	if not inst.is_type(Mtg.CardType.INSTANT) and not has_flash(pid, inst):
		return false
	return cast_timing_refusal(pid, inst) == ""


## "You may cast <[param filter]> spells this turn as though they had
## flash" for [param pid] (Winding Canyons: creature spells). [param filter]
## is `func(game: MtgGame, inst: CardInstance) -> bool`. The permission
## ends with the turn (CR 514.2) and is journaled.
func grant_flash(pid: int, filter: Callable, desc := "") -> void:
	_rec(self, &"flash_permissions")
	flash_permissions.append({"player": pid, "filter": filter, "desc": desc})
	if desc != "":
		log_line("%s may cast %s as though they had flash" % [players[pid].player_name, desc])


## The block of [method _cast_checks] that judges the CARD and the CLOCK,
## lifted out whole so that [method cast_timing_refusal] runs the SAME
## code the cast runs rather than a copy of it that can drift. Nothing in
## here reads the mode, the targets, X or the pool, which is what lets it
## be asked before any of them exists.
func _cast_announce_checks(pid: int, inst: CardInstance) -> String:
	# The zone: the hand, an exile permission, or a graveyard / library-top
	# permission (Bösium Strip; Pack 10 E5 — Yawgmoth's Will, Temporal
	# Aperture: [method can_play_from_zone]). A land it covers is refused
	# just below, in words.
	if not ((inst.zone == Mtg.Zone.HAND and inst.owner_id == pid) or can_play_from_exile(pid, inst)
			or can_play_from_zone(pid, inst)):
		return "%s is not in your hand" % inst.data.card_name
	var locked_why := hand_lock_reason(inst)
	if locked_why != "":
		return locked_why
	if inst.is_land():
		return "lands are played, not cast"
	var ante_why := not_for_ante_refusal(inst)
	if ante_why != "":
		return ante_why
	var banned_by := play_banned(pid, inst.data)
	if banned_by != "":
		return "%s can't be cast (%s)" % [inst.data.card_name, banned_by]
	if not inst.is_type(Mtg.CardType.INSTANT) and not sorcery_timing_open(pid) \
			and not has_flash(pid, inst):
		return "%s can only be cast in your main phase with an empty stack" \
			% inst.data.card_name
	# "Cast this spell only ..." timing riders (Reset, Berserk, Teleport).
	if inst.data.cast_condition.is_valid():
		var when_why: String = inst.data.cast_condition.call(self, pid)
		if when_why != "":
			return when_why
	return ""


## Would [method cast_spell] refuse [param inst] cast in [param mode] at
## [param x_value] for a reason no TARGET and no MANA can fix — the clock
## and the zone ([method cast_timing_refusal]), the mode, the damage
## window, X, the payment row's object costs, card to exile and life
## ([method _spell_cost_checks]) and an additional sacrifice's body
## ([method spell_cost_bodies])? "" when only the targets and the mana
## are left. The half of [method cast_refusal] askable before a target is
## named; [method _cast_checks] runs the same pieces (2026-10-04, so the
## network's options and `prepare` cannot disagree with the cast).
## Priority, as in [method cast_timing_refusal], is not among them.
func spell_announce_refusal(pid: int, inst: CardInstance, x_value := 0, mode := 0) -> String:
	var why := cast_timing_refusal(pid, inst)
	if why != "":
		return why
	# The PAYMENT ROW (Pack 9 E2, [method payment_rows]): a printed mode or
	# row, or one a permanent grants; a granted row casts its printed row.
	var row := _p9e2_resolve_row(pid, inst, mode)
	if String(row["error"]) != "":
		return String(row["error"])
	mode = int(row["mode"])
	why = _p9e2_row_timing_refusal(pid, inst, row["payment"])
	if why != "":
		return why
	why = _damage_window_refusal(inst.data.modes[int(row["effects_mode"])]["effects"]
		if inst.data.is_modal() else inst.data.spell_effects)
	if why != "":
		return why
	if inst.data.cost.has_x and x_value < 0:
		return "X must be 0 or more"
	why = _spell_cost_checks(pid, inst, x_value, mode)
	if why != "":
		return why
	# A row that FORCES X to 0 (an alternative cost without the {X} the
	# card prints — Dream Halls, Aluren: CR 107.3b) leaves the card's own
	# announcement rule only X = 0 to judge, whatever X is proposed: "X
	# can't be 0" (Ertai's Meddling) can never be cast that way, so the row
	# is refused here as [method _cast_checks] refuses the cast (Pack 9 bug
	# pass h2-6). Any other X is the cast's to judge once it is announced.
	if inst.data.announcement_condition.is_valid() and _row_forces_x_zero(inst, row["payment"]):
		why = String(inst.data.announcement_condition.call(self, pid, inst, 0, []))
		if why != "":
			return why
	if inst.data.additional_sacrifice.is_empty():
		return ""
	return String(spell_cost_bodies(pid, inst).error)


## The payment row's NON-MANA costs of casting [param inst] in
## [param mode] at [param x_value]: the additional object costs and the
## chosen alternative cost's (Fireblast's two Mountains; Infernal
## Harvest's X Swamps), a card to exile for a pitch row, and the life.
## Lifted out of [method _cast_checks] whole (2026-10-04). Pure reads.
func _spell_cost_checks(pid: int, inst: CardInstance, x_value: int, mode: int) -> String:
	# Pack 10 E5: a card only a FREE zone permission covers (Temporal
	# Aperture) is cast only "without paying its mana cost" — so every
	# asker (the cast, the row menu, the network's options, the AI) refuses
	# its other rows alike ([method zone_play_row_refusal]).
	var zone_why := zone_play_row_refusal(pid, inst, mode)
	if zone_why != "":
		return zone_why
	var alternate := payment_option_for(pid, inst.data, mode, inst)
	# X is 0 when the cost paid is an alternative one without the {X} the
	# mana cost prints (CR 107.3b; Aluren: "X can only be 0") — Pack 9 E2.
	if x_value != 0 and inst.data.cost.x_count > 0 and is_alternative_payment(alternate) \
			and not (alternate.get("cost", inst.data.cost) as ManaCost).has_x:
		return "X must be 0 when %s is cast without paying its mana cost" % inst.data.card_name
	# Additional object costs AND the chosen alternative cost's (Fireblast's
	# two Mountains), with X announced (Infernal Harvest's X Swamps).
	var object_why := OBJECT_COSTS.refusal(self, pid, spell_object_costs(inst.data, mode, pid, inst),
		inst, x_value)
	if object_why != "":
		return object_why
	if int(alternate.get("exile_color", 0)) != 0 and pitch_candidates(pid, inst, mode).is_empty():
		return "no other eligible card in your hand to exile"
	# Only when a life payment is DUE (the bug campaign c12, h3-1): with no
	# life cost the test read "life < 0", so a player below 0 life (Lich;
	# the 1997 rule that checks life at the end of the phase, manual p.174)
	# could cast nothing — not even the Stream of Life that would save them.
	var life_due := inst.data.life_payment(x_value) + int(alternate.get("life", 0))
	if life_due > 0 and players[pid].life < life_due:
		return "not enough life to pay the additional cost"
	return ""


## "As an additional cost, sacrifice (or exile) a <filter>" (Metamorphosis):
## every legal body, `{error, bodies}`, `error` set when there is none.
## LEGALITY only — which body goes is asked by [method cast_spell] once no
## refusal is left (CR 601.2h). Lifted out of [method _cast_checks]
## (2026-10-04). Pure reads.
func spell_cost_bodies(pid: int, inst: CardInstance) -> Dictionary:
	var bodies: Array[CardInstance] = []
	var want: Dictionary = inst.data.additional_sacrifice
	if want.is_empty():
		return {"error": "", "bodies": bodies}
	for perm in players[pid].battlefield:
		if want["filter"].call(perm):
			bodies.append(perm)
	if bodies.is_empty():
		return {"error": "no %s to %s" % [String(want["desc"]), "exile" if want.get("exile", false) else "sacrifice"],
			"bodies": bodies}
	return {"error": "", "bodies": bodies}


## The validation half of [method cast_spell]: `{error, plan, bodies}`.
## Pays nothing, moves nothing, rolls nothing and asks nothing — the rolls
## (CR 601.2c) and the cost questions come after every refusal, in
## `cast_spell` itself.
func _cast_checks(pid: int, inst: CardInstance, targets: Array,
		x_value: int, mode: int) -> Dictionary:
	var no_bodies: Array[CardInstance] = []
	var out := {"error": "", "plan": null, "bodies": no_bodies, "mode": 0, "effects_mode": 0}
	var err := _act_precheck(pid)
	if err != "":
		out["error"] = err
		return out
	if priority_player != pid:
		out["error"] = "you don't have priority"
		return out
	if loop_stopped_by >= 0:
		out["error"] = LOOP_REFUSAL
		return out
	var announce_why := _cast_announce_checks(pid, inst)
	if announce_why != "":
		out["error"] = announce_why
		return out
	# --- mode (modal spells: chosen while casting, CR 601.2b / 700.2) ---
	# Pack 9 E2: `mode` indexes [method payment_rows] — the printed modes
	# and rows, then the rows a permanent grants (Dream Halls, Aluren). A
	# granted row PAYS its own way and casts printed row `effects_mode`,
	# which is what the targets, the stack item and a copy read.
	var row := _p9e2_resolve_row(pid, inst, mode)
	if String(row["error"]) != "":
		out["error"] = String(row["error"])
		return out
	mode = int(row["mode"])
	var effects_mode := int(row["effects_mode"])
	out["mode"] = mode
	out["effects_mode"] = effects_mode
	var row_timing := _p9e2_row_timing_refusal(pid, inst, row["payment"])
	if row_timing != "":
		out["error"] = row_timing
		return out
	# THE DAMAGE-PREVENTION WINDOW (§6.8) is a restricted ALLOW, and the
	# MODE decides: Healing Salve's second mode is a prevention effect and
	# its first one is not, which is exactly what `Duel.hlp` says of it
	# ("It may only be played in this way during damage prevention").
	var window_why := _damage_window_refusal(
		inst.data.modes[effects_mode]["effects"] if inst.data.is_modal()
		else inst.data.spell_effects)
	if window_why != "":
		out["error"] = window_why
		return out
	# --- targets ---
	# TargetPlan groups the flat ref list per targeting effect (variable
	# counts, divided amounts) and checks legality, the no-duplicate rule
	# and the division arithmetic in one place — CR 601.2c/d. The whole
	# group is judged with X PROPOSED, so a spec that reads it ("target
	# artifact with mana value X") gets the same answer here as it will
	# when the spell is really announced.
	if inst.data.cost.has_x and x_value < 0:
		out["error"] = "X must be 0 or more"
		return out
	if inst.data.announcement_condition.is_valid():
		var why: String = inst.data.announcement_condition.call(self, pid, inst, x_value, targets)
		if why != "":
			out.error = why
			return out
	var alternate: Dictionary = row["payment"]
	var cost_why := _spell_cost_checks(pid, inst, x_value, mode)
	if cost_why != "":
		out.error = cost_why
		return out
	var was := _push_proposed_x(inst, x_value)
	var owner_seat := _propose_caster(inst, pid)
	var plan := TargetPlan.for_spell(self, inst.data, effects_mode, targets, x_value, inst)
	var target_why := plan.error
	if target_why == "":
		target_why = _adverse_targets_refusal(plan, inst)
	if target_why == "":
		target_why = _random_targets_refusal(plan, inst)
	_withdraw_caster(inst, owner_seat)
	_pop_proposed_x(inst, was)
	if target_why != "":
		out["error"] = target_why
		return out
	# "This spell costs N life more to cast for each target" (Phyrexian
	# Purge, CR 601.2f): priced once the target count is known.
	var target_life := inst.data.extra_life_per_target * plan.count()
	if target_life > 0 and players[pid].life < inst.data.life_payment(x_value) \
			+ int(alternate.get("life", 0)) + target_life:
		out["error"] = "not enough life to pay %d life for %d target(s)" % [target_life, plan.count()]
		return out
	out["plan"] = plan
	# ADDITIONAL COSTS: "as an additional cost, sacrifice a creature"
	# (Metamorphosis) needs a legal body BEFORE any mana is spent. Only the
	# LEGALITY is settled here — WHICH body goes is asked in `cast_spell`,
	# once no refusal is left (CR 601.2h: a refused cast leaves everything
	# as it was, and the choice ledger is part of "everything").
	if not inst.data.additional_sacrifice.is_empty():
		var extra := spell_cost_bodies(pid, inst)
		if String(extra.error) != "":
			out["error"] = String(extra.error)
			return out
		out["bodies"] = extra.bodies
	var drought_groups: Array = []
	if not out.bodies.is_empty(): drought_groups.append({"bodies": out.bodies, "count": 1})
	if not BLACK_SYMBOL_COST.can_pay(self, pid, inst.data.cost, drought_groups):
		out.error = "Drought requires a separate Swamp sacrifice for each black mana symbol"
	return out


## Cast a spell from hand. [param targets] holds one TargetRef per
## targeting effect of the card, in effect order (auras: exactly one — the
## permanent to enchant). Mana must already be floating (tap_for_mana
## first); the cost is paid here. [param mode] picks a mode of a modal
## ("Choose one —") spell; non-modal spells ignore it.
func cast_spell(pid: int, inst: CardInstance, targets: Array = [], x_value := 0,
		mode := 0) -> String:
	_begin_cost_choices()
	var checks := _cast_checks(pid, inst, targets, x_value, mode)
	if String(checks["error"]) != "":
		return String(checks["error"])
	# The payment row and the printed row it casts (Pack 9 E2: they differ
	# only for a granted row — see [method payment_rows]).
	mode = int(checks["mode"])
	# Pack 10 E5: a card only a FREE zone permission lets this seat cast
	# from where it lies (Temporal Aperture) is cast "without paying its
	# mana cost" or not at all — refused before anything is asked or paid.
	var free_why := zone_play_row_refusal(pid, inst, mode)
	if free_why != "":
		return free_why
	var effects_mode := int(checks["effects_mode"])
	var plan: TargetPlan = checks["plan"]
	var extra_bodies: Array[CardInstance] = checks["bodies"]
	var extra_sacrifice: CardInstance = null
	# The graveyard or library-top permission it is cast under (Bösium
	# Strip; Pack 10 E5 — Yawgmoth's Will, Temporal Aperture).
	var from_graveyard := zone_play_permission(pid, inst) \
		if inst.zone == Mtg.Zone.GRAVEYARD or inst.zone == Mtg.Zone.LIBRARY else {}
	# The Mirage flash rider's condition is judged NOW, before the spell
	# itself is on the stack: "if you cast it any time a sorcery couldn't
	# have been cast" (CR 307.1 timing; [member CardData.flash_rider]).
	var rider_sacrifice := inst.data.flash_rider and not sorcery_timing_open(pid)
	# --- cost (base + cost-modifier surcharges, CR 601.2f) ---
	# Cost modifiers may REDUCE (Mana Matrix, Planar Gate, Stone Calendar);
	# a reduction can never eat into the coloured part of the cost, so the
	# surcharge is clamped at minus the printed generic (CR 601.2f).
	# {X}{X}{U} (Part Water) charges the chosen X once per printed {X}. X is
	# part of the total cost BEFORE reductions apply (CR 601.2f), so the
	# discount floor is the printed generic PLUS what X contributed — a
	# Mana Matrix really does make a Howl from Beyond for X=3 cost {1}{B}.
	# "Spend only black mana on X" (Drain Life) pays X as COLOURED pips
	# instead, which no generic reduction may eat (CR 601.2f).
	# "Costs {1} more for each target beyond the first" (Fireball) is part
	# of it and is priced only once the target group is known. Restricted
	# mana ("spend this only to cast artifact spells"), colour
	# substitutions (Sunglasses of Urza) and North Star's any-type charge
	# all widen what this pool can cover (CR 106.6). A spell that targets a
	# Kaervek's Torch on the stack pays its surcharge too (`targets`).
	var payment := spell_payment(pid, inst.data, x_value, plan.count(), inst, mode,
		plan.flat())
	var pay_cost: ManaCost = payment["cost"]
	var pay_extra: int = payment["extra"]
	var surcharge: int = payment["surcharge"]
	var usage: Array = payment["usage"]
	var subs: Array = players[pid].mana_substitutions
	var pool := players[pid].mana_pool
	var wildcard := false
	if not pool.can_pay(pay_cost, pay_extra, usage, subs):
		if players[pid].any_color_spells > 0 \
				and pool.can_pay(pay_cost, pay_extra, usage, subs, true):
			wildcard = true
		else:
			return _p9e2_unpaid_refusal(pid, inst, mode, surcharge)
	# The chosen X is stamped on the card now that nothing can refuse the
	# cast (CR 601.2h — a refused announcement leaves everything as it
	# was). It used to be stamped above the mana check, so a Rock Hydra
	# refused at X=5 kept the 5 in hand and a later Eureka entered it with
	# five counters (CR 107.3b; bug pass 2026-10-03) — a held cast that is
	# then withdrawn forgets it in [method cancel_choice]. Its targets were
	# validated at exactly this X a moment ago, by the PROPOSAL the checks
	# ran under; the stamp is what carries the same answer forward to the
	# rolls below, to resolution, and to a permanent that "enters with X
	# counters" (Frankenstein's Monster, Rock Hydra).
	if inst.data.cost.has_x:
		_rec(inst, &"memory")
		inst.memory["x_value"] = x_value
	# THE COST IS PAYABLE — from here nothing can refuse, so this is where
	# the seat is asked which body the additional cost eats. Asking earlier
	# filed a PlayerChoice (and a "(decided for …)" log line) for a cast the
	# engine then turned down. An opponent's own target comes first (CR
	# 601.2c) — no spell in the pool has one, but the plan carries the slot.
	var owner_seat := _propose_caster(inst, pid)   # CR 110.2 (see the helper)
	var adverse_filled := _fill_adverse_targets(plan, pid, inst, {"kind": "cast", "pid": pid,
			"inst": inst, "targets": targets, "x": x_value, "mode": mode})
	_withdraw_caster(inst, owner_seat)
	if not adverse_filled:
		return ""
	# "An opponent chooses one —" ([member CardData.opponent_modes]): the
	# mode is the opponent's to choose during the announcement (CR 601.2b),
	# asked like their target above — after every refusal, before anything
	# is paid, a human opponent held on it and the cast re-issued.
	var opponent_mode := -1
	if not inst.data.opponent_modes.is_empty():
		var mode_chooser := opponent_of(pid)
		var mode_labels: Array[String] = []
		mode_labels.assign(inst.data.opponent_modes)
		var mode_hint := 0
		if inst.data.opponent_mode_hint.is_valid():
			mode_hint = clampi(int(inst.data.opponent_mode_hint.call(self, inst, pid)),
				0, mode_labels.size() - 1)
		var mode_q := _cost_question(mode_chooser, inst, PlayerChoice.Kind.OPTION,
			"%s — choose" % inst.data.card_name)
		mode_q.options = mode_labels
		mode_q.adverse = true
		mode_q.hint = mode_hint
		# A computer opponent answers every run of the cast afresh; the
		# cost hold counts only the questions of a seat it can hold, so
		# the caster's answers (Fatal Lore's targets follow,
		# [OpponentModeCast]) keep their places on the replay.
		if _hold_cost_choice(mode_q, {"kind": "cast", "pid": pid, "inst": inst,
				"targets": targets, "x": x_value, "mode": mode}):
			return ""
		var outer_cost_source := _cost_source
		_cost_source = inst.data.card_name
		opponent_mode = clampi(agents[mode_chooser].choose_option(self, mode_chooser,
			mode_labels, mode_q.prompt, mode_hint, true), 0, mode_labels.size() - 1)
		_cost_source = outer_cost_source
	# A mode with targets of the caster's (Fatal Lore): chosen now, after
	# the opponent's mode and before any cost (CR 601.2b-c), each a held
	# question of this cast ([OpponentModeCast]).
	var opponent_effects: Array = OpponentModeCast.effects_for(inst.data, opponent_mode)
	if not opponent_effects.is_empty():
		var mode_groups: Variant = OpponentModeCast.choose_targets(self, pid, inst,
			opponent_effects, x_value, {"kind": "cast", "pid": pid, "inst": inst,
			"targets": targets, "x": x_value, "mode": mode})
		if mode_groups == null:
			return ""
		plan.groups = mode_groups
		plan.specs = OpponentModeCast.specs_of(opponent_effects)
	var drought_groups: Array = []
	if not extra_bodies.is_empty(): drought_groups.append({"bodies": extra_bodies, "count": 1})
	var drought_picks := BLACK_SYMBOL_COST.choose(self, pid, inst, inst.data.cost,
		{"kind": "cast", "pid": pid, "inst": inst, "targets": targets, "x": x_value, "mode": mode}, drought_groups)
	if awaiting_choice != null: return ""
	for i in drought_picks: extra_bodies.erase(i)
	if not extra_bodies.is_empty():
		var want2: Dictionary = inst.data.additional_sacrifice
		var body_q := _cost_question(pid, inst, PlayerChoice.Kind.CARD,
			PlayerChoice.sacrifice_prompt(String(want2["desc"])))
		if want2.get("exile", false):
			body_q.prompt = "Exile a " + String(want2["desc"])
		body_q.candidates = extra_bodies
		# Nothing below refuses and nothing above mutated, so the question
		# can HOLD THE WHOLE CAST OPEN on a record of this call
		# (docs/duel-todo.md §1.3) — the spell is not on the stack yet, so
		# there is nothing for the pre-flight to probe.
		if _hold_cost_choice(body_q, {"kind": "cast", "pid": pid, "inst": inst,
				"targets": targets, "x": x_value, "mode": mode}):
			return ""
		extra_sacrifice = _ask_cost_card(pid, inst, extra_bodies, body_q.prompt)
	var pitch: CardInstance = null
	var alternate := payment_option_for(pid, inst.data, mode, inst)
	if int(alternate.get("exile_color", 0)) != 0:
		var candidates := pitch_candidates(pid, inst, mode)
		var question := _cost_question(pid, inst, PlayerChoice.Kind.CARD,
			"Exile another %s card from your hand" % Mtg.COLOR_NAMES[int(alternate.exile_color)])
		question.candidates = candidates
		if _hold_cost_choice(question, {"kind": "cast", "pid": pid, "inst": inst,
				"targets": targets, "x": x_value, "mode": mode}): return ""
		pitch = _ask_cost_card(pid, inst, candidates, question.prompt)
	var object_picks := OBJECT_COSTS.choose(self, pid, inst, spell_object_costs(inst.data, mode, pid, inst),
		{"kind": "cast", "pid": pid, "inst": inst, "targets": targets, "x": x_value, "mode": mode},
		x_value)
	if awaiting_choice != null: return ""
	# Every question is answered and nothing can refuse: the game rolls
	# the targets that are its to roll (CR 601.2c, before the cost of
	# 601.2h) — once, since a held cast reaches here only on its replay.
	owner_seat = _propose_caster(inst, pid)
	_fill_random_targets(plan, inst)
	_withdraw_caster(inst, owner_seat)
	# THE STACK FREEZES HERE (CR 603.3, 601.2h). Nothing below refuses, so
	# the cost is about to be paid and nobody receives priority again until
	# the spell is on the stack — every trigger the payment raises waits and
	# goes on ABOVE it (see [member _waiting_triggers]).
	_freeze_stack()
	if wildcard:
		players[pid].any_color_spells -= 1
		log_line("%s spends mana as though it were any type (North Star)"
			% players[pid].player_name)
	var restricted_x_paid := pool.pay(pay_cost, pay_extra, usage, subs, wildcard)
	var object_receipt := OBJECT_COSTS.pay(self, pid, object_picks)
	if pitch != null: exile_from_hand(pitch)
	if int(alternate.get("life", 0)) > 0: adjust_life(pid, -int(alternate.life))
	for i in drought_picks: sacrifice_permanent(i)
	# --- to the stack ---
	if extra_sacrifice != null:
		# The spell remembers what it ate — Metamorphosis' X reads it.
		_rec(inst, &"memory")
		inst.memory["sacrificed_mv"] = extra_sacrifice.data.cost.mana_value()
		inst.memory["sacrificed_power"] = extra_sacrifice.cur_power
		inst.memory["paid_creature_subtypes"] = extra_sacrifice.cur_subtypes.duplicate()
		if inst.data.additional_sacrifice.get("exile", false):
			exile_permanent(extra_sacrifice)
		else:
			sacrifice_permanent(extra_sacrifice)
	if inst.data.life_payment(x_value) > 0:
		adjust_life(pid, -inst.data.life_payment(x_value))
	if inst.data.extra_life_per_target > 0 and plan.count() > 0:
		adjust_life(pid, -inst.data.extra_life_per_target * plan.count())   # Phyrexian Purge
	# A spell cast through a graveyard permission (Bösium Strip) leaves the
	# graveyard, and keeps the permission's "exile it instead" as it goes.
	# The permission was read at announcement (CR 601.2a: the card is on
	# the stack before any cost is paid, so a sacrifice burying a land on
	# top of it cannot take the permission away).
	if not from_graveyard.is_empty():
		_rec(inst, &"zone")
		if inst.zone == Mtg.Zone.LIBRARY:   # Pack 10 E5: the library's revealed top
			_rec(players[inst.owner_id], &"library")
			_library_top_moved(players[inst.owner_id], inst)
			players[inst.owner_id].library.erase(inst)
		else:
			_rec(players[inst.owner_id], &"graveyard")
			players[inst.owner_id].graveyard.erase(inst)
		if bool(from_graveyard.get("exile_instead", false)):
			_rec(inst, &"graveyard_exile_spell")
			inst.graveyard_exile_spell = true
	if undo_log != null:
		_rec(players[pid], &"hand")
		_rec(inst, &"zone")
	if not from_graveyard.is_empty():
		pass
	elif inst.zone == Mtg.Zone.EXILE:
		_turn_face_up_leaving_exile(inst)
		_rec(players[inst.owner_id], &"exile")
		players[inst.owner_id].exile.erase(inst)
	else: players[pid].hand.erase(inst)
	inst.zone = Mtg.Zone.STACK
	# A spell's controller is the player who cast it (CR 110.2), owner or
	# not: Grinning Totem's thief, whose stolen spell reads "opponent",
	# "you" and "its controller" from the thief's seat until it leaves the
	# stack ([method _spell_goes_home]). Review 2026-10-21, engine-2.
	if inst.controller_id != pid:
		_rec(inst, &"controller_id")
		inst.controller_id = pid
	var item := StackItem.new()
	item.kind = Mtg.StackKind.SPELL
	item.card = inst
	item.controller = pid
	item.cost_paid["restricted_x_paid"] = restricted_x_paid
	item.cost_paid["_object_costs"] = object_receipt
	if extra_sacrifice != null:
		item.cost_paid["_sacrificed_power"] = inst.memory["sacrificed_power"]
	# BUYBACK (CR 702.27a, Pack 9 E2): the stack remembers it was paid, and
	# [method _resolve_spell] puts the card into its owner's hand. A copy
	# carries the record (CR 707.10) but is never a card to return.
	if bool(alternate.get("buyback", false)):
		item.cost_paid["buyback"] = true
	item.mode = effects_mode
	if inst.data.is_modal():
		var mode_effects: Array[EffectBase] = []
		for e in inst.data.modes[effects_mode]["effects"]:
			mode_effects.append(e)
		item.effects = mode_effects
	else:
		item.effects = inst.data.spell_effects
	if not opponent_effects.is_empty():
		var mode_typed: Array[EffectBase] = []
		mode_typed.assign(opponent_effects)
		item.effects = mode_typed   # the opponent's mode, with its targets
	# The plan's refs (not the raw list): a divided effect with one chosen
	# target has had the whole total folded into that ref by now.
	for t in plan.flat():
		item.targets.append(t)
	item.target_groups = plan.groups
	# Which OBJECTS those are (CR 400.7, review 2026-10-21 engine-1).
	_pin_target_incarnations(item)
	item.x_value = x_value
	# (memory["x_value"] was stamped above, once the cost was known to be
	# payable — the permanent this becomes reads it for "enters with X
	# counters".)
	# SIMPLIFIED: the description names the caster and the card and no
	# more. s30's is `"<controller> casts <name>[ for N][ targeting A,
	# B]"`, and this string is the game LOG's sentence as well as the
	# chain window's tooltip, so filling in the targets and the chosen X
	# would improve both at once. `docs/duel-todo.md` §3.9 and
	# `docs/ROADMAP.md` carry it.
	item.description = "%s casts %s" % [players[pid].player_name, inst.data.card_name]
	# How it was paid, when the table could not otherwise know (Pack 9 E2):
	# with buyback, or through a permanent's granted alternative cost.
	if alternate.has("granted_by") and find_instance(int(alternate["granted_by"])) != null:
		item.description += " (%s)" % find_instance(int(alternate["granted_by"])).data.card_name
	if bool(alternate.get("buyback", false)):
		item.description += " with buyback"
	if opponent_mode >= 0:
		# The opponent's mode is public from the announcement on.
		item.cost_paid["_opponent_mode"] = opponent_mode
		item.description += " — %s chose: %s" % [players[opponent_of(pid)].player_name,
			inst.data.opponent_modes[opponent_mode]]
	if undo_log != null:
		_rec(self, &"stack")
		_rec(self, &"_next_stack_id")
		_rec(self, &"spells_cast_this_turn")
		_rec(players[pid], &"acted_this_turn")
		_rec(self, &"priority_player")
		_rec(self, &"_passes")
	item.id = _next_stack_id
	_next_stack_id += 1
	stack.append(item)
	spells_cast_this_turn[pid].append(inst.data)
	_count_loop_step(pid)
	# "Target creature you cast this turn" (Cycle of Life): the PERMANENT
	# spell, by instance — its battlefield stamp is filled in as it resolves.
	if inst.data.is_permanent_type():
		_rec(players[pid], &"cast_permanents_this_turn")
		players[pid].cast_permanents_this_turn.append({"id": inst.id, "stamp": -1})
	# A static that functions ON THE STACK (CR 611.3, Torrent of Lava)
	# applies from the moment the spell is there; its leaving is covered by
	# the recalculation every resolution ends with.
	if not inst.data.stack_static_abilities.is_empty():
		recalculate()
	if rider_sacrifice:
		_schedule_flash_rider_sacrifice(inst, pid)
	# Arboria: "cast a spell ... during their last turn" — only what a
	# player does on their OWN turn counts.
	if pid == active_player:
		players[pid].acted_this_turn = true
	# "When you cast this spell, ..." (Mana Vortex): the spell itself, on
	# the stack, is a listener for its own cast event — offered only when
	# its printed triggers include one that says so
	# ([member TriggeredAbility.hears_own_cast]; a "whenever a player casts
	# a spell" permanent does not hear itself being cast), so the common
	# cast keeps the dispatcher's fast path.
	var self_listener: CardInstance = null
	for trig in inst.data.triggered_abilities:
		if trig.event_type == Mtg.EventType.SPELL_CAST and trig.hears_own_cast:
			self_listener = inst
			break
	dispatch_event(Mtg.EventType.SPELL_CAST, {"instance": inst, "controller": pid},
		self_listener)
	# Its targets are locked: each one BECOMES THE TARGET now (CR 601.2i —
	# those triggers wait with the cast triggers and go on above it).
	_announce_targets(item)
	log_line(item.description, inst, "cast", pid)
	# The spell is on the stack and its own cast event has been dispatched:
	# everything that triggered since the announcement goes on now, in one
	# APNAP pass, on top of it (CR 603.3b).
	_unfreeze_stack()
	# Caster keeps priority after casting (CR 117.3c).
	_resume_priority(pid)
	return ""


## THE PRINTED TIMING RIDERS of [param ability] on [param inst], asked
## for the seat [param pid] in the step we are in: "" when the moment is
## open, else the refusal [method activate_ability] would give. "Activate
## only during combat" (Jade Statue), "only during the X step" (Desert),
## "only before the X step" (Angus Mackenzie — an X step still ahead this
## turn, [method step_is_ahead]), the card's own `only_if` condition
## (Nettling Imp's "before attackers are declared", Illusionary Mask's
## sorcery speed), and "only during your turn" / "an opponent's turn".
##
## ONE READING FOR EVERY ASKER (2026-09-25). This was inline in
## activate_ability and copied twice into the AI, each copy comparing
## against the canonical step order — which knows nothing of the extra
## combat a Relentless Assault inserts — and the duel screen's "has a
## fast effect" predicates never asked at all, so an untapped Nettling
## Imp held every priority window of BOTH turns open although its only
## moment is the opponent's turn before attackers. Nothing here pays,
## records or asks a seat anything: the conditions are pure reads, so
## the AI and the screen may ask as often as they like.
func ability_timing_refusal(pid: int, inst: CardInstance, ability: ActivatedAbility) -> String:
	# An ante card in a duel not played for ante does nothing (the owner's
	# ruling of 2026-10-21, [method not_for_ante_refusal]) — first, so its
	# own first line is the reason every asker hears.
	var ante_why := not_for_ante_refusal(inst)
	if ante_why != "":
		return ante_why
	# The activation BANS ride along (Null Rod, Cursed Totem, City of
	# Solitude, Abeyance — CR 602.5 via the card text): every asker of this
	# one reading (activate_ability, the AI, the duel screen) hears them.
	var banned_by := activation_ban_reason(pid, inst, ability, false)
	if banned_by != "":
		return "that ability can't be activated (%s)" % banned_by
	if ability.only_during_combat and not Mtg.is_combat_step(current_step()):
		return "activate only during combat"
	if ability.only_during_step >= 0 and current_step() != ability.only_during_step:
		return "activate only during the %s step" % \
			Mtg.step_name(ability.only_during_step).to_lower()
	if ability.only_before_step >= 0 and not step_is_ahead(ability.only_before_step):
		return "activate only before the %s step" % \
			Mtg.step_name(ability.only_before_step).to_lower()
	if ability.activation_condition.is_valid():
		var why: String = ability.activation_condition.call(self, inst)
		if why != "":
			return why
	if ability.turn_restriction > 0 and pid != active_player:
		return "activate only during your turn"
	if ability.turn_restriction < 0 and pid == active_player:
		return "activate only during an opponent's turn"
	return ""


## THE COST BODIES of [param inst]'s [param ability] for [param pid] —
## "sacrifice a <filter>", "exile a <something> you control", "exile a
## <something> from your graveyard", "tap an untapped <something>": every
## legal body of each, `{error, sacrifice, exile, grave, tap}`, with
## `error` the refusal when one has too few. LEGALITY only — WHICH body
## goes is asked by [method activate_ability] once nothing can refuse
## (CR 601.2h). Lifted out of it whole (2026-10-04) so
## [method ability_announce_refusal] asks the same: a Zuran Orb with no
## land to sacrifice was offered over the network after an Armageddon.
## Pure reads.
func ability_cost_bodies(pid: int, inst: CardInstance, ability: ActivatedAbility) -> Dictionary:
	var out := {"error": "", "sacrifice": [], "exile": [], "grave": [], "tap": []}
	# "Sacrifice a <filter>" costs need a legal body BEFORE anything is paid.
	# LEGALITY only: which body goes is asked by activate_ability, once
	# nothing can refuse (CR 601.2h — see cast_spell for the same split).
	var sacrifice_bodies: Array[CardInstance] = []
	if ability.sacrifice_filter.is_valid():
		for perm in players[pid].battlefield:
			if (perm != inst or ability.sacrifice_may_be_source) \
					and ability.sacrifice_filter.call(perm):
				sacrifice_bodies.append(perm)
		# The SOURCE goes last (Fallen Angel): the funnel's callers pre-sort
		# by desirability, and eating the permanent whose ability you are
		# paying for is never the answer while any other body is on offer.
		if ability.sacrifice_may_be_source and sacrifice_bodies.size() > 1 \
				and sacrifice_bodies.has(inst):
			sacrifice_bodies.erase(inst)
			sacrifice_bodies.append(inst)
		if sacrifice_bodies.size() < ability.sacrifice_count and not ability.sacrifice_any_number:
			out.error = "no %s to sacrifice" % ability.sacrifice_filter_desc
			return out
	# "Exile a <something> you control" — same split (City of Shadows).
	var exile_bodies: Array[CardInstance] = []
	if ability.exile_filter.is_valid():
		for perm in players[pid].battlefield:
			if perm != inst and ability.exile_filter.call(perm):
				exile_bodies.append(perm)
		if exile_bodies.is_empty():
			out.error = "no %s to exile" % ability.exile_filter_desc
			return out
	# "Exile a <something> from your graveyard" — same split as above:
	# legality now, WHICH card once nothing can refuse (Necropolis).
	var grave_bodies: Array[CardInstance] = []
	if ability.graveyard_exile_filter.is_valid():
		for owner in players.size():
			if owner != pid and not ability.graveyard_exile_any_player:
				continue
			var same_grave: Array[CardInstance] = []
			for buried in players[owner].graveyard:
				if ability.graveyard_exile_filter.call(buried):
					same_grave.append(buried)
			if same_grave.size() >= ability.graveyard_exile_count:
				grave_bodies.append_array(same_grave)
		if grave_bodies.is_empty():
			out.error = "no %s in your graveyard to exile" % ability.graveyard_exile_desc
			return out
	var tap_bodies: Array[CardInstance] = []
	if ability.tap_permanent_filter.is_valid():
		for perm in players[pid].battlefield:
			if not perm.tapped and (perm != inst or not ability.tap_cost) and ability.tap_permanent_filter.call(perm):
				tap_bodies.append(perm)
		if tap_bodies.size() < ability.tap_permanent_count:
			out.error = "not enough untapped permanents to pay this ability's tap cost"
			return out
	out.sacrifice = sacrifice_bodies
	out.exile = exile_bodies
	out.grave = grave_bodies
	out.tap = tap_bodies
	return out


## The NON-MANA RESOURCES [param ability] costs [param pid]: the life, the
## library cards to exile, the cards to discard (random, any, of a kind,
## the last one drawn) and [param inst]'s counters to remove. "" when
## each is there. [method activate_ability] asks it after the mana, where
## it always asked; [method ability_announce_refusal] asks it before any
## is made. Pure reads.
func _ability_resource_checks(pid: int, inst: CardInstance, ability: ActivatedAbility) -> String:
	# The life — fixed, or worked out now (Pack 10 E2, [method ability_life_cost]).
	var life_due := ability_life_cost(pid, inst, ability)
	if life_due > 0 and players[pid].life < life_due:
		return "not enough life to pay %d" % life_due
	# "Discard this card" (Pack 10 E2, cycling): the card must still be in
	# the payer's hand (CR 601.2h — a cost that can't be paid can't be).
	if ability.discard_self_cost \
			and (inst.zone != Mtg.Zone.HAND or not players[pid].hand.has(inst)):
		return "%s is not in your hand to discard" % inst.data.card_name
	if players[pid].library.size() < ability.library_exile_cost:
		return "not enough cards in your library to exile"
	if ability.random_discard_cost > 0 \
			and players[pid].hand.size() < ability.random_discard_cost:
		return "not enough cards in hand to discard"
	if ability.discard_cost > 0 and players[pid].hand.size() < ability.discard_cost:
		return "not enough cards in hand to discard"
	var filtered_discards := 0
	if ability.discard_cost > 0 and ability.discard_filter.is_valid():
		for card in players[pid].hand:
			if ability.discard_filter.call(card): filtered_discards += 1
		if filtered_discards < ability.discard_cost: return "not enough %s cards to discard" % ability.discard_filter_desc
	if ability.discard_last_drawn_cost:
		# "Discard the last card you drew this turn" names ONE specific card
		# (CR 601.2g): none drawn, nothing to discard; drawn but gone from
		# the hand since, nothing to discard either.
		if players[pid].drawn_this_turn.is_empty():
			return "you haven't drawn a card this turn"
		if not players[pid].hand.has(players[pid].drawn_this_turn[-1]):
			return "the last card you drew this turn is no longer in your hand"
	if ability.counter_cost_kind != "" \
			and int(inst.counters.get(ability.counter_cost_kind, 0)) \
				< ability.counter_cost_count:
		return "not enough %s counters to remove" % ability.counter_cost_kind
	return ""


## Pack 10 E2 — THE LIFE [param pid] would pay for [param inst]'s
## [param ability] right now: the fixed [member ActivatedAbility.life_cost],
## or what its [member ActivatedAbility.life_cost_fn] works out (Lurking
## Evil's half, rounded up). Never negative: a player can always pay 0 life
## (CR 119.4). The one reading of the refusal, the payment and the AI's
## price. Pure read.
func ability_life_cost(pid: int, inst: CardInstance, ability: ActivatedAbility) -> int:
	if ability == null:
		return 0
	if ability.life_cost_fn.is_valid():
		return maxi(0, int(ability.life_cost_fn.call(self, inst, pid)))
	return maxi(0, ability.life_cost)


## Would [method activate_ability] refuse [param inst]'s ability
## [param index] for [param pid] for a reason no TARGET, no X and no MANA
## can fix? "" means the activation may be STARTED: the targets, X and
## the payment are still ahead of it, and any of them may refuse it yet.
## The ability's counterpart of [method cast_timing_refusal], and like it
## PRIORITY IS NOT AMONG THEM (a moment, not a property of the ability —
## [method activate_ability] still refuses a submission without it).
##
## What it reads: the open holds ([method _act_precheck]), the object
## costs at the least X the ability takes, the zone, phasing, who may
## activate it, the damage window, the printed timing and the bans
## ([method ability_timing_refusal]), "activate only once each turn"
## ([member ActivatedAbility.max_per_turn]), a {T} cost's tapped or
## summoning-sick source, the cost bodies ([method ability_cost_bodies]:
## a land for Zuran Orb to sacrifice, a creature to tap) and the life,
## cards and counters it costs ([method _ability_resource_checks]).
##
## ONE READING (2026-10-04, the MCP play-through): SGManalink offered a
## Knight of Valor's once-a-turn ability after its use, the program's
## auto-pay tapped two lands for it and only the cast was refused — the
## mana floated and burned. The network's options and its `prepare` ask
## this, and [method activate_ability] runs the same checks
## ([method _ability_announce_checks], [method ability_cost_bodies],
## [method _ability_resource_checks]), so the two cannot drift. Pure reads.
func ability_announce_refusal(pid: int, inst: CardInstance, index: int) -> String:
	var err := _act_precheck(pid)
	if err != "":
		return err
	if inst == null or index < 0 or index >= inst.cur_activated_abilities.size():
		return "no such ability"
	var ability: ActivatedAbility = inst.cur_activated_abilities[index]
	var object_why := OBJECT_COSTS.refusal(self, pid, ability.object_costs, inst, maxi(0, ability.min_x))
	if object_why != "": return object_why
	var announce_why := _ability_announce_checks(pid, inst, ability, index)
	if announce_why != "":
		return announce_why
	var bodies_why := String(ability_cost_bodies(pid, inst, ability).error)
	if bodies_why != "":
		return bodies_why
	return _ability_resource_checks(pid, inst, ability)


## The block of [method activate_ability] that judges the SOURCE, the
## SEAT and the CLOCK — lifted out whole so that
## [method ability_announce_refusal] runs the code the activation runs.
## Nothing here reads targets, X or the pool.
func _ability_announce_checks(pid: int, inst: CardInstance, ability: ActivatedAbility, index: int) -> String:
	if inst.zone != ability.activation_zone:
		return "that ability is not available from this zone"
	if inst.phased_out:
		return "%s is phased out" % inst.data.card_name   # CR 702.26b
	if ability.activation_zone == Mtg.Zone.GRAVEYARD and inst.owner_id != pid:
		return "only the card's owner may activate it from their graveyard"
	# Normally only the controller may activate; Clergy of the Holy
	# Nimbus hands one ability to the opponents instead.
	if ability.activation_zone == Mtg.Zone.HAND:
		# Pack 10 E2: a HAND ability (cycling, CR 702.29a) is its OWNER'S —
		# a card in a hand is no permanent and has no controller (CR 109.2,
		# 108.4), so the controller branches below do not apply.
		if inst.owner_id != pid or not players[pid].hand.has(inst):
			return "only the card's owner may activate it from their hand"
	elif ability.any_player_may_activate:
		pass   # anybody may activate it
	elif ability.only_owner_may_activate:
		# "Only this creature's owner may activate this ability" (Personal
		# Incarnation) — OWNER, not controller, so a stolen Incarnation
		# still answers to the player whose card it is.
		if inst.owner_id != pid:
			return "only its owner may activate that ability"
	elif ability.only_opponents_may_activate:
		if inst.controller_id == pid:
			return "only your opponents may activate that ability"
	elif inst.controller_id != pid:
		return "you don't control that permanent"
	if ability.activator_condition.is_valid():
		var activator_why: String = ability.activator_condition.call(self, inst, pid)
		if activator_why != "":
			return activator_why
	var ability_window_why := _damage_window_refusal(ability.effects)
	if ability_window_why != "":
		return ability_window_why
	var timing_why := ability_timing_refusal(pid, inst, ability)
	if timing_why != "":
		return timing_why
	if ability.max_per_turn > 0 \
			and inst.ability_uses_at(index) >= ability.max_per_turn:
		return "activate only %s each turn" % (
			"once" if ability.max_per_turn == 1 else "%d times" % ability.max_per_turn)
	# A {T} cost on a tapped or summoning-sick source (CR 602.5g). Asked
	# after the cost bodies until 2026-10-04; the order of two refusals of
	# the same activation is the only thing that moved.
	if ability.tap_cost:
		if inst.tapped:
			return "%s is already tapped" % inst.data.card_name
		if inst.is_creature() and inst.summoning_sick \
				and not inst.has_keyword(Mtg.Keyword.HASTE):
			return "summoning sickness (CR 602.5g)"
	return ""


## Activate a (non-mana) activated ability of a battlefield permanent — or
## of a card in its owner's graveyard or hand, for an ability that
## functions there (Ashen Ghoul; cycling, Pack 10 E2 — CR 113.6).
func activate_ability(pid: int, inst: CardInstance, index: int, targets: Array = [],
		x_value := 0) -> String:
	_begin_cost_choices()
	var err := _act_precheck(pid)
	if err != "":
		return err
	if priority_player != pid:
		return "you don't have priority"
	if loop_stopped_by >= 0:
		return LOOP_REFUSAL
	# LIVE abilities: statics may have granted extras (Zombie Master).
	if index < 0 or index >= inst.cur_activated_abilities.size():
		return "no such ability"
	var ability: ActivatedAbility = inst.cur_activated_abilities[index]
	var object_why := OBJECT_COSTS.refusal(self, pid, ability.object_costs, inst, x_value)
	if object_why != "": return object_why
	var announce_why := _ability_announce_checks(pid, inst, ability, index)
	if announce_why != "":
		return announce_why
	# The COST BODIES — sacrifice, exile, graveyard exile, tap — need a
	# legal body BEFORE anything is paid ([method ability_cost_bodies]).
	var bodies := ability_cost_bodies(pid, inst, ability)
	if String(bodies.error) != "":
		return String(bodies.error)
	var sacrifice_bodies: Array[CardInstance] = []
	sacrifice_bodies.assign(bodies.sacrifice)
	var sacrifice_pick: CardInstance = null
	var exile_bodies: Array[CardInstance] = []
	exile_bodies.assign(bodies.exile)
	var exile_pick: CardInstance = null
	var grave_bodies: Array[CardInstance] = []
	grave_bodies.assign(bodies.grave)
	var grave_pick: CardInstance = null
	var grave_picks: Array[CardInstance] = []
	var tap_bodies: Array[CardInstance] = []
	tap_bodies.assign(bodies.tap)
	var tap_picks: Array[CardInstance] = []
	if ability.cost.has_x and x_value < 0:
		return "X must be 0 or more"
	if ability.min_x > 0 and x_value < ability.min_x:
		return "X can't be less than %d" % ability.min_x
	if ability.x_condition.is_valid():
		var x_why: String = ability.x_condition.call(self, inst, x_value, targets)
		if x_why != "":
			return x_why
	var previous_x := _push_proposed_x(inst, x_value)
	var plan := TargetPlan.for_ability(self, ability, targets, x_value, inst)
	_pop_proposed_x(inst, previous_x)
	if plan.error != "":
		return plan.error
	var adverse_why := _adverse_targets_refusal(plan, inst)
	if adverse_why != "":
		return adverse_why
	var random_why := _random_targets_refusal(plan, inst)
	if random_why != "":
		return random_why
	# "Pay {R} for each target" (Goblin Polka Band) pays X in COLOUR; every
	# other {X} ability pays it as generic (CR 601.2f).
	var payment := ability_payment(pid, inst, index, x_value)
	var pay_cost: ManaCost = payment["cost"]
	var surcharge: int = payment["extra"]
	# Abilities never qualify for "spend this only to CAST ..." mana, but
	# colour substitutions apply to every payment.
	var ability_subs: Array = players[pid].mana_substitutions
	if not players[pid].mana_pool.can_pay(pay_cost, surcharge, payment["usage"], ability_subs):
		if surcharge > 0:
			return "not enough mana (%s plus {%d} more)" % [ability.cost.text, surcharge]
		return "not enough mana (%s)" % ability.cost.text
	var resource_why := _ability_resource_checks(pid, inst, ability)
	if resource_why != "":
		return resource_why
	var filtered_discards: Array[CardInstance] = []
	if ability.discard_cost > 0 and ability.discard_filter.is_valid():
		for card in players[pid].hand:
			if ability.discard_filter.call(card): filtered_discards.append(card)
	# THE COST IS PAYABLE — nothing below refuses, so this is where the seat
	var drought_groups: Array = []
	if not sacrifice_bodies.is_empty() and not ability.sacrifice_any_number:
		drought_groups.append({"bodies": sacrifice_bodies, "count": ability.sacrifice_count})
	if not exile_bodies.is_empty(): drought_groups.append({"bodies": exile_bodies, "count": 1})
	var drought_excluded: Array = [inst] if ability.sacrifice_cost or ability.exile_cost or ability.return_cost else []
	if not BLACK_SYMBOL_COST.can_pay(self, pid, ability.cost, drought_groups, drought_excluded):
		return "Drought requires a separate Swamp sacrifice for each black mana symbol"
	# picks the body its sacrifice cost eats — and, first, where an OPPONENT
	# names the target that is theirs to choose (CR 601.2c: targets are
	# chosen before costs are paid).
	if not _fill_adverse_targets(plan, pid, inst, {"kind": "activate",
			"pid": pid, "inst": inst, "index": index, "targets": targets,
			"x": x_value}):
		return ""
	var drought_picks := BLACK_SYMBOL_COST.choose(self, pid, inst, ability.cost,
		{"kind": "activate", "pid": pid, "inst": inst, "index": index, "targets": targets, "x": x_value}, drought_groups, drought_excluded)
	if awaiting_choice != null: return ""
	for i in drought_picks:
		sacrifice_bodies.erase(i)
		exile_bodies.erase(i)
	var sacrifice_picks: Array[CardInstance] = []
	var object_picks := OBJECT_COSTS.choose(self, pid, inst, ability.object_costs,
		{"kind": "activate", "pid": pid, "inst": inst, "index": index, "targets": targets, "x": x_value},
		x_value)
	if awaiting_choice != null: return ""
	if ability.sacrifice_any_number or ability.sacrifice_count > 1:
		# "Sacrifice any number of <desc>" (Sword of the Ages): one optional
		# question per body, until the payer declines or runs out. Each is
		# its own cost question, so a human seat is held on every one and
		# the replay serves each answer in turn (see [member _cost_values]).
		var left: Array[CardInstance] = sacrifice_bodies.duplicate()
		while not left.is_empty() and (ability.sacrifice_any_number or sacrifice_picks.size() < ability.sacrifice_count):
			var more_q := _cost_question(pid, inst, PlayerChoice.Kind.CARD,
				"Sacrifice a %s? (%d chosen so far)" % [
					ability.sacrifice_filter_desc, sacrifice_picks.size()])
			more_q.candidates = left
			more_q.optional = ability.sacrifice_any_number
			if _hold_cost_choice(more_q, {"kind": "activate", "pid": pid,
					"inst": inst, "index": index, "targets": targets,
					"x": x_value}):
				return ""
			var one := _ask_cost_card_optional(pid, inst, left, more_q.prompt) if ability.sacrifice_any_number \
				else _ask_cost_card(pid, inst, left, more_q.prompt)
			if one == null:
				break
			sacrifice_picks.append(one)
			left.erase(one)
	elif not sacrifice_bodies.is_empty():
		var body_q := _cost_question(pid, inst, PlayerChoice.Kind.CARD,
			PlayerChoice.sacrifice_prompt(ability.sacrifice_filter_desc))
		body_q.candidates = sacrifice_bodies
		# As in cast_spell: no refusal left, nothing mutated, so the
		# question holds the activation open on a record of this call
		# (docs/duel-todo.md §1.3).
		if _hold_cost_choice(body_q, {"kind": "activate", "pid": pid,
				"inst": inst, "index": index, "targets": targets,
				"x": x_value}):
			return ""
		sacrifice_pick = _ask_cost_card(pid, inst, sacrifice_bodies,
			body_q.prompt)
	if not exile_bodies.is_empty():
		var exile_q := _cost_question(pid, inst, PlayerChoice.Kind.CARD,
			"Exile a %s" % ability.exile_filter_desc)
		exile_q.candidates = exile_bodies
		if _hold_cost_choice(exile_q, {"kind": "activate", "pid": pid,
				"inst": inst, "index": index, "targets": targets,
				"x": x_value}):
			return ""
		exile_pick = _ask_cost_card(pid, inst, exile_bodies, exile_q.prompt)
	while grave_picks.size() < ability.graveyard_exile_count and not grave_bodies.is_empty():
		var grave_q := _cost_question(pid, inst, PlayerChoice.Kind.CARD,
			"Exile a %s from %s graveyard (%d/%d)" % [ability.graveyard_exile_desc,
				"one" if ability.graveyard_exile_any_player else "your", grave_picks.size() + 1, ability.graveyard_exile_count])
		grave_q.candidates = grave_bodies
		if _hold_cost_choice(grave_q, {"kind": "activate", "pid": pid,
				"inst": inst, "index": index, "targets": targets,
				"x": x_value}):
			return ""
		grave_pick = _ask_cost_card(pid, inst, grave_bodies, grave_q.prompt)
		grave_picks.append(grave_pick)
		grave_bodies.erase(grave_pick)
		for other in grave_bodies.duplicate():
			if other.owner_id != grave_pick.owner_id:
				grave_bodies.erase(other)
	while tap_picks.size() < ability.tap_permanent_count and not tap_bodies.is_empty():
		var tap_q := _cost_question(pid, inst, PlayerChoice.Kind.CARD,
			"Tap a permanent for %s (%d/%d)" % [inst.data.card_name, tap_picks.size() + 1, ability.tap_permanent_count])
		tap_q.candidates = tap_bodies
		if _hold_cost_choice(tap_q, {"kind": "activate", "pid": pid,
				"inst": inst, "index": index, "targets": targets, "x": x_value}):
			return ""
		var picked := _ask_cost_card(pid, inst, tap_bodies, tap_q.prompt)
		tap_picks.append(picked)
		tap_bodies.erase(picked)
	var discard_picks: Array[CardInstance] = []
	while ability.discard_filter.is_valid() and discard_picks.size() < ability.discard_cost:
		var discard_q := _cost_question(pid, inst, PlayerChoice.Kind.CARD, "Discard a %s as the activation cost" % ability.discard_filter_desc)
		discard_q.candidates = filtered_discards
		if _hold_cost_choice(discard_q, {"kind": "activate", "pid": pid, "inst": inst, "index": index, "targets": targets, "x": x_value}): return ""
		var pick := _ask_cost_card(pid, inst, filtered_discards, discard_q.prompt)
		filtered_discards.erase(pick)
		discard_picks.append(pick)
	# "Discard a card:" with NO filter (Land's Edge) is the player's choice
	# as much as the filtered one above, so it holds the activation open the
	# same way (bug pass 2026-10-03 — it went straight to the heuristic and
	# the ledger). The answer is parked here and served by the
	# _ask_cost_discard at payment below, which keeps its place after any
	# random discard.
	if ability.discard_cost > 0 and not ability.discard_filter.is_valid():
		var hand_q := _cost_question(pid, inst, PlayerChoice.Kind.DISCARD,
			"Select card to discard.")
		hand_q.count = ability.discard_cost
		hand_q.candidates = players[pid].hand.duplicate()
		if _hold_cost_choice(hand_q, {"kind": "activate", "pid": pid, "inst": inst,
				"index": index, "targets": targets, "x": x_value}):
			return ""
	var stored_mana := {}
	if ability.capture_mana_spent:
		# These abilities have only generic mana costs. Taxes/discounts
		# belong to the amount actually spent, not the printed X.
		if not pay_cost.colored.is_empty(): return "mana-storage payment must have a generic cost"
		var available := players[pid].mana_pool._spendable(payment["usage"])
		for n in maxi(0, pay_cost.generic + surcharge):
			var colors: Array = []
			var labels: Array[String] = []
			for color in available:
				if int(available[color]) > 0:
					colors.append(color)
					labels.append(Mtg.COLOR_NAMES[color])
			var mana_q := _cost_question(pid, inst, PlayerChoice.Kind.OPTION, "Choose mana type to store (%d/%d)" % [n + 1, pay_cost.generic + surcharge])
			mana_q.options = labels
			if _hold_cost_choice(mana_q, {"kind": "activate", "pid": pid, "inst": inst, "index": index, "targets": targets, "x": x_value}): return ""
			var color: int = colors[_ask_cost_option(pid, inst, labels, mana_q.prompt, 0)]
			available[color] -= 1
			stored_mana[color] = int(stored_mana.get(color, 0)) + 1
	# Every question is answered and nothing can refuse: the game rolls
	# the targets that are its to roll (CR 601.2c — so the Polka Band's
	# own untapped body is a candidate, its {T} not yet paid) — once.
	_fill_random_targets(plan, inst)
	# THE STACK FREEZES HERE, as in cast_spell: the {T}, the sacrificed
	# body, the land Dingus Egg mourns and the life Book of Rass charges
	# all raise their triggers below, and every one of them waits for the
	# ability to be on the stack first (CR 603.3).
	_freeze_stack()
	# Pay costs (not undoable, CR 601.2h).
	if ability.capture_mana_spent:
		for color in stored_mana: players[pid].mana_pool._take(color, int(stored_mana[color]), payment["usage"])
	elif ability.record_mana_spent:
		# The quiet record (Illusionary Mask): what left the pool.
		var pool_before: Dictionary = players[pid].mana_pool._spendable(payment["usage"])
		players[pid].mana_pool.pay(pay_cost, surcharge, payment["usage"], ability_subs)
		stored_mana = X_PAYMENT.spent(pool_before, players[pid].mana_pool._spendable(payment["usage"]))
	else: players[pid].mana_pool.pay(pay_cost, surcharge, payment["usage"], ability_subs)
	if ability.counter_cost_kind != "":
		# Counters come off NOW, so a second activation in response cannot
		# spend the same ones (Triskelion, Osai Vultures, Scavenging Ghoul).
		var left: int = int(inst.counters.get(ability.counter_cost_kind, 0)) \
			- ability.counter_cost_count
		if left <= 0:
			_rec(inst, &"counters")
			inst.counters.erase(ability.counter_cost_kind)
		else:
			_rec(inst, &"counters")
			inst.counters[ability.counter_cost_kind] = left
		log_line("%s removes %d %s counter(s)" % [
			inst.data.card_name, ability.counter_cost_count, ability.counter_cost_kind])
		_counter_removal_event(inst, ability.counter_cost_kind, ability.counter_cost_count)
		recalculate()
	_count_loop_step(pid)
	# EVERY activation is counted (campaign 2026-10-12 b4-1), not only one
	# with a fixed max_per_turn: a limit that varies — Withering Wisps' "no
	# more times each turn than the number of snow Swamps you control" —
	# reads the same tally through its activation condition.
	_rec(inst, &"ability_uses")
	# Counted for the ABILITY, not its place in the live list (review
	# 2026-11-21): a grant ending mid-turn shifts the ones after it, and a
	# once-a-turn ability then read its neighbor's count.
	var use_slot: Variant = inst.ability_use_key(index)
	inst.ability_uses[use_slot] = int(inst.ability_uses.get(use_slot, 0)) + 1
	if ability.tap_cost:
		# A masked creature paying {T} with an ability it was given is
		# turned face up as it taps (Illusionary Mask; bug hunt 2026-10-21).
		_turn_face_up_quietly(inst)
		if undo_log != null: _rec(inst, &"tapped")
		inst.tapped = true
		# Campaign fix-engine (w4-4): the tap feeds the statics that read
		# tapped state (Castle's +0/+2, Maraxus) and the 1997 "tapped
		# artifacts stop" mark at once — as tap_permanent and tap_for_mana
		# do — so the state-based check before the activator keeps priority
		# sees the tapped creature's real toughness (CR 613, 704.3).
		_recalculate_for_tap_change()
		# The PERMANENT'S controller, not the activator — the convention
		# this event keeps at all five of its dispatch sites (the long note
		# at the BECAME_TAPPED dispatch in tap_for_mana has the reasoning,
		# and names the one neighbouring event that means the other thing).
		# The two differ the moment a card hands a {T} ability to somebody
		# else the way Clergy of the Holy Nimbus, Ifh-Bíff Efreet and
		# Land's Edge hand out their untapped ones.
		dispatch_event(Mtg.EventType.BECAME_TAPPED,
			{"instance": inst, "controller": inst.controller_id})
	# The life — fixed, or worked out as it is paid (Pack 10 E2: Lurking
	# Evil's half, rounded up — [method ability_life_cost]).
	var life_paid := ability_life_cost(pid, inst, ability)
	if life_paid > 0:
		adjust_life(pid, -life_paid)
	if ability.random_discard_cost > 0:
		discard_random(pid, ability.random_discard_cost, false)
	# WHAT THE COST ATE, collected for THIS activation and handed to the
	# StackItem below — never written onto the permanent, which has one
	# slot and would let two stacked activations read each other's record.
	# See [member StackItem.cost_paid] for the bug that taught us.
	# `_source_zone`: where it was ACTIVATED from, before any cost moved it
	# — a cycling card's is its hand, a permanent's the battlefield (CR
	# 109.2; Interdict, bug pass 0.60.19).
	var cost_record := {"_source_timestamp": inst.layer_timestamp,
		"_source_graveyard_entry": inst.graveyard_entry,
		"_source_zone": inst.zone,
		"_source_untap_sequence": inst.untap_sequence,
		"_source_control_sequence": inst.control_sequence}
	if ability.capture_mana_spent or ability.record_mana_spent: cost_record["_mana_spent"] = stored_mana
	cost_record["_object_costs"] = OBJECT_COSTS.pay(self, pid, object_picks)
	if ability.library_exile_cost > 0:
		var exiled: Array = []
		for unused in ability.library_exile_cost:
			var card := exile_top_of_library(pid, false)
			exiled.append({"id": card.id, "mana_value": card.data.cost.mana_value(),
				"types": card.cur_types, "supertypes": card.cur_supertypes})
		cost_record["_library_exiled"] = exiled
	# An Aura's ability refers to the creature it enchanted on activation,
	# even if the Aura moves before resolution. This is not sacrifice-only.
	cost_record["_source_attached_to"] = inst.attached_to
	var attached := find_instance(inst.attached_to)
	cost_record["_source_attached_timestamp"] = attached.layer_timestamp if attached != null else -1
	if ability.discard_cost > 0:
		# The chooser is the PAYING player, and what went is recorded for
		# the ability's effects to read (Land's Edge).
		var thrown := discard_picks if ability.discard_filter.is_valid() else _ask_cost_discard(pid, inst, ability.discard_cost)
		if not thrown.is_empty():
			cost_record["_discarded_types"] = thrown[0].data.types
			cost_record["_discarded_name"] = thrown[0].data.card_name
		discard_cards(pid, thrown, false)
	if ability.discard_last_drawn_cost:
		# The card itself, checked payable above; a COST discard, so
		# Library of Leng has no say in where it goes (CR 701.8a, and the
		# 1997 help's own ruling on the Library).
		var last_drawn: CardInstance = players[pid].drawn_this_turn[-1]
		cost_record["_discarded_types"] = last_drawn.data.types
		cost_record["_discarded_name"] = last_drawn.data.card_name
		discard_cards(pid, [last_drawn], false)
	if ability.discard_self_cost:
		# Pack 10 E2 — "Discard this card" (cycling, CR 702.29a): the source
		# itself, checked in the payer's hand above. A COST discard, so
		# Library of Leng has no say, Megrim hears it and Psychic Purge does
		# not ([method discard_cards]); the ability then resolves with its
		# card in the graveyard (CR 113.7a), as Ashen Ghoul's does.
		cost_record["_discarded_types"] = inst.data.types
		cost_record["_discarded_name"] = inst.data.card_name
		discard_cards(pid, [inst], false)
	if sacrifice_pick != null:
		# Record what the cost ate so the ability's OWN effects can read it
		# on resolution ("You gain life equal to the sacrificed creature's
		# toughness" — Diamond Valley, Life Chisel). The values are last
		# known information (CR 608.2h), snapshotted while the body is
		# still on the battlefield.
		cost_record["_sacrificed_power"] = sacrifice_pick.cur_power
		cost_record["_sacrificed_toughness"] = sacrifice_pick.cur_toughness
		cost_record["_sacrificed_mana_value"] = sacrifice_pick.data.cost.mana_value()
		cost_record["_sacrificed_subtypes"] = sacrifice_pick.cur_subtypes.duplicate()
		sacrifice_permanent(sacrifice_pick)
	if not sacrifice_picks.is_empty():
		# "Any number of" — the whole set, with its total power snapshotted
		# while the bodies still stand (CR 608.2h), and the instances kept
		# so the ability can find the cards they left behind (Sword of the
		# Ages exiles them).
		var names := PackedStringArray()
		var total_power := 0
		for body in sacrifice_picks:
			names.append(body.data.card_name)
			total_power += maxi(body.cur_power, 0)
		cost_record["_sacrificed_names"] = names
		cost_record["_sacrificed_total_power"] = total_power
		cost_record["_sacrificed_instances"] = sacrifice_picks
		for body in sacrifice_picks:
			sacrifice_permanent(body)
	if exile_pick != null:
		cost_record["_exiled_mana_value"] = exile_pick.data.cost.mana_value()
		cost_record["_exiled_name"] = exile_pick.data.card_name
		exile_permanent(exile_pick)
	if not tap_picks.is_empty():
		var tapped_ids: Array[int] = []
		for body in tap_picks:
			tapped_ids.append(body.id)
			tap_permanent(body)
		cost_record["_tapped_instances"] = tapped_ids
	for grave_body in grave_picks:
		# The ability's own effects read what the cost ate, the same way
		# they read a sacrifice cost's body (CR 608.2h last known
		# information, snapshotted before the card leaves the graveyard).
		cost_record["_exiled_mana_value"] = grave_body.data.cost.mana_value()
		cost_record["_exiled_name"] = grave_body.data.card_name
		exile_from_graveyard(grave_body)
	if ability.sacrifice_cost:
		cost_record["_source_counters"] = inst.counters.duplicate()
		sacrifice_permanent(inst)
	if ability.exile_cost:
		exile_permanent(inst)
	if ability.return_cost:
		# "Return this permanent to its owner's hand" (Cycle of Life,
		# Gossamer Chains, Ovinomancer): paid with the rest of the cost, so
		# the ability resolves with its source already in a hand (CR 602.2b).
		cost_record["_source_returned"] = true
		return_to_hand(inst)
	for i in drought_picks: sacrifice_permanent(i)
	if life_paid > 0:
		cost_record["_life_paid"] = life_paid
	if ability.grantor_id >= 0:
		# Pack 10 E2 — THE GRANTOR LINK ([method ActivatedAbility.granted_by]):
		# the permanent that gave this ability, as it was now, for a text
		# that names it (Archery Training's arrow counters, CR 613.7 and
		# 608.2h) — read back by ActivatedAbility.grantor_counters.
		var grantor := find_instance(ability.grantor_id)
		cost_record["_grantor"] = ability.grantor_id
		cost_record["_grantor_timestamp"] = grantor.layer_timestamp if grantor != null else -1
		cost_record["_grantor_counters"] = grantor.counters.duplicate() if grantor != null else {}
	if ability.on_cost_paid.is_valid():
		ability.on_cost_paid.call(self, inst, cost_record)
	var item := StackItem.new()
	item.kind = Mtg.StackKind.ABILITY
	item.card = inst
	item.controller = pid
	item.effects = ability.effects
	item.x_value = x_value
	item.cost_paid = cost_record
	for t in plan.flat():
		item.targets.append(t)
	item.target_groups = plan.groups
	# Which OBJECTS those are (CR 400.7, review 2026-10-21 engine-1).
	_pin_target_incarnations(item)
	item.description = "%s activates %s: %s" % [
		players[pid].player_name, inst.data.card_name, ability.text]
	if undo_log != null:
		_rec(self, &"stack")
		_rec(self, &"_next_stack_id")
		_rec(self, &"priority_player")
		_rec(self, &"_passes")
	item.id = _next_stack_id
	_next_stack_id += 1
	stack.append(item)
	log_line(item.description, inst, "activate", pid)
	# CR 602.2b — the ability is now ON the stack, so anything that triggers
	# on its activation goes on TOP of it and resolves first (Artifact
	# Possession stings before the Basalt Monolith untaps). Dispatched after
	# the append for exactly that ordering.
	dispatch_event(Mtg.EventType.ABILITY_ACTIVATED, {
		"instance": inst, "controller": inst.controller_id, "player": pid,
		"ability": ability, "index": index, "taps": ability.tap_cost,
		# The ability's own STACK id, so a trigger that fires on the
		# activation can counter exactly it (Imprison). A mana ability
		# never uses the stack (CR 605.3a) and so carries -1.
		"stack_id": item.id,
	})
	# Its targets are locked: each one BECOMES THE TARGET (CR 602.2b).
	_announce_targets(item)
	# Everything the cost raised goes on top of the ability now (CR 603.3b).
	_unfreeze_stack()
	# The activator keeps priority afterward (CR 117.3c).
	_resume_priority(pid)
	return ""


## Pass priority. When both players pass in succession the top of the stack
## resolves — or, with an empty stack, the game moves to the next step
## (CR 117.4).
func pass_priority(pid: int) -> String:
	var err := _act_precheck(pid)
	if err != "":
		return err
	if priority_player != pid:
		return "you don't have priority"
	# A seat passing with its announcement bracket open has abandoned the
	# cast (campaign fix-engine w7-5): what its payment triggered goes on
	# the stack FIRST, and the pass then starts a fresh round over it.
	if _announcing == pid:
		end_announcement(pid)
		if game_over or awaiting_choice != null or priority_player != pid:
			return ""   # held on a trigger's target question, or over
	if undo_log != null:
		_rec(self, &"_passes")
		_rec(self, &"priority_player")
	_passes += 1
	if _passes < 2:
		priority_player = opponent_of(pid)
		_emit_state()
		return ""
	# Both passed.
	_passes = 0
	if (awaiting_damage_prevention or awaiting_regeneration) \
			and stack.size() <= _damage_window_floor:
		# Nothing was cast IN the step: it ends. An OLDER item (a Giant
		# Growth cast before the Bolt whose damage is waiting) does not
		# resolve inside it (campaign fix-engine w4-2, `Duel.hlp`).
		_close_damage_window()
	elif not stack.is_empty():
		# A prevention effect cast INSIDE the window still resolves inside
		# it — the window is a priority round like any other, and its
		# pools are drawn down when the packets land (§6.8).
		_resolve_top()
	else:
		_advance_step()
	return ""


## Declare attackers (active player, during the declare-attackers step).
## [param attacker_ids] may be empty — that skips combat. [param band_list]
## optionally groups attacker ids into attack bands (Array of Arrays;
## banding legality per CR 702.22c is validated).
func declare_attackers(pid: int, attacker_ids: Array, band_list: Array = []) -> String:
	_begin_cost_choices()
	if game_over:
		return "the game is over"
	if not awaiting_attackers:
		return "not the time to declare attackers"
	if pid != active_player:
		return "only the active player declares attackers"
	# The restrictions are judged on the characteristics AS THEY ARE NOW
	# (CR 508.1c): a static that reads something no board change touches —
	# a hand size (Ensnaring Bridge) — may be stale since the last
	# recalculation, so recalculate once before judging (Pack 9 F).
	recalculate()
	if no_attacks_this_turn and not attacker_ids.is_empty():
		return "creatures can't attack this turn"
	# "This creature attacks this turn if able" (Nettling Imp, Siren's Call).
	# CR 508.1d: requirements are obeyed only as far as the RESTRICTIONS
	# allow. A blanket ban (Festival) or an attacker cap (Caverns of
	# Despair) therefore excuses every must-attacker — without this the
	# declare-attackers step could not be left at all and the game hung.
	var defender := opponent_of(pid)
	var declared: Array[CardInstance] = []
	for id in attacker_ids:
		var inst := find_instance(id)
		# is_present: a phased-out creature doesn't exist (CR 702.26b).
		if not is_present(inst) or inst.controller_id != pid:
			return "attacker #%s is not a permanent you control" % str(id)
		# One creature is declared once (review 2026-11-21): a repeated id
		# was charged its attack cost twice and counted twice against the
		# attacker limit.
		if declared.has(inst):
			return "%s is declared as an attacker twice" % inst.data.card_name
		var why := CombatState.attack_illegality(self, inst, defender)
		if why != "":
			return "%s can't attack: %s" % [inst.data.card_name, why]
		declared.append(inst)
	# A creature is in at most ONE band, once (CR 702.22c). [[a, a]] read
	# as a band of two and two bands sharing a member were both accepted,
	# and the member then dealt its damage twice — reachable from a LAN
	# client's attack_bands (bug pass 2026-10-03).
	var banded := {}
	for band in band_list:
		for id in band:
			if not attacker_ids.has(id):
				return "band member #%s is not among the declared attackers" % str(id)
			if banded.has(int(id)):
				return "a creature can be in only one band"
			banded[int(id)] = true
		var band_why := CombatState.band_illegality(self, band)
		if band_why != "":
			return band_why
	# "Attacks each combat if able" (Juggernaut): every able must-attacker
	# has to be in the declaration (CR 508.1d attack requirements).
	var declaration_why: String = load("res://engine/core/combat_declaration.gd").attack_error(self, pid, attacker_ids)
	if declaration_why != "": return declaration_why
	if max_attackers > 0 and declared.size() > max_attackers:
		return "no more than %d creatures can attack each combat" % max_attackers
	# ATTACK COSTS (CR 508.1g — "as attackers are declared"): every cost of
	# every declared attacker is checked FIRST, so a declaration that has to
	# be refused leaves nothing spent (CONTRIBUTING.md rule 3), and only then paid.
	var attack_mana := 0
	for inst in declared:
		for cost in inst.cur_attack_costs:
			attack_mana += int(cost.get("generic_mana", 0))
			if not cost["can_pay"].call(self, pid):
				return "%s can't attack unless %s" % [
					inst.data.card_name, String(cost["desc"])]
	# CR 508.1f-i: the attackers are tapped BEFORE the cost of attacking is
	# paid, so a creature that taps to attack cannot also tap for the mana
	# of that cost (review 2026-11-21 — a Llanowar Elves paid its own
	# Propaganda and still attacked). A vigilant one stays untapped and may.
	var attack_payers_barred := attack_tax_barred_payers(pid, declared) \
		if attack_mana > 0 else {}
	if attack_mana > 0 and not can_afford_cost(pid, ManaCost.parse("{%d}" % attack_mana),
			[], -1, attack_payers_barred):
		return "not enough mana to pay the combined attack cost {%d}" % attack_mana
	var land_count := 0
	for inst in declared: land_count += inst.cur_attack_land_sacrifices
	var land_candidates: Array[CardInstance] = []
	for i in players[pid].battlefield:
		if i.is_land(): land_candidates.append(i)
	if land_candidates.size() < land_count: return "not enough lands to sacrifice for all attackers"
	var land_picks: Array[CardInstance] = []
	while land_picks.size() < land_count:
		var q := _turn_question(pid, "Attack cost", PlayerChoice.Kind.CARD, "Sacrifice a land to attack (%d/%d)" % [land_picks.size() + 1, land_count])
		q.candidates = land_candidates
		if _hold_cost_choice(q, {"kind": "attackers", "pid": pid, "ids": attacker_ids, "bands": band_list}): return ""
		var picked := _ask_turn_card(pid, "Attack cost", land_candidates, q.prompt)
		land_picks.append(picked)
		land_candidates.erase(picked)
	# THE MANA FIRST (the bug campaign c12, h3-10): the combined tax is paid
	# before any non-mana cost, as CR 508.1g-h has it (mana abilities, then
	# the costs), so the Islands a Leviathan sacrifices can still be tapped
	# for a Propaganda's {2}; and a payment that fails refuses the attack
	# before anything else is spent. Until then the Islands went first, the
	# {2} then failed unread, and the Leviathan attacked untaxed.
	if attack_mana > 0 and not try_pay(pid, ManaCost.parse("{%d}" % attack_mana),
			[], attack_payers_barred):
		return "not enough mana to pay the combined attack cost {%d}" % attack_mana
	for inst in declared:
		for cost in inst.cur_attack_costs:
			if not cost.has("generic_mana"): cost["pay"].call(self, pid)
	begin_simultaneous()
	for land in land_picks: sacrifice_permanent(land)
	end_simultaneous()
	# Animated lands may themselves pay; a departed object never enters
	# combat or causes an attack trigger as its former incarnation.
	declared = declared.filter(func(i: CardInstance) -> bool: return i.zone == Mtg.Zone.BATTLEFIELD and i.controller_id == pid)
	var live_bands: Array = []
	for band in band_list:
		var live: Array = []
		for id in band:
			if declared.has(find_instance(id)): live.append(id)
		if live.size() > 1: live_bands.append(live)
	# THE CENSUS (Season of the Witch's "creatures that couldn't attack"):
	# taken NOW, whether or not anything attacks, because the declaration
	# is the only moment a creature can attack (CR 508.1a). A creature
	# tapped now and untapped later still couldn't attack; one that gets
	# defender after combat still could have.
	for inst in players[pid].battlefield:
		if not inst.is_creature():
			continue
		var able := not no_attacks_this_turn \
			and CombatState.attack_illegality(self, inst, defender) == ""
		if able:
			for cost in inst.cur_attack_costs:
				if not cost["can_pay"].call(self, pid):
					able = false
					break
		if undo_log != null: _rec(inst, &"could_attack_this_turn")
		inst.could_attack_this_turn = able
	if undo_log != null:
		_rec(combat, &"bands")
		_rec(combat, &"attackers")
		_rec(self, &"awaiting_attackers")
		_rec(self, &"priority_player")
		_rec(self, &"_passes")
	combat.bands = live_bands
	var newly_tapped: Array[CardInstance] = []
	for inst in declared:
		combat.attackers[inst.id] = true
		_rec(combat, &"participant_stamps")
		combat.participant_stamps[inst.id] = inst.layer_timestamp
		if undo_log != null: _rec(inst, &"attacked_this_turn")
		inst.attacked_this_turn = true
		_rec(inst, &"memory")
		inst.memory["attack_turn_" + str(pid)] = turn_number
		if not inst.has_keyword(Mtg.Keyword.VIGILANCE) and not inst.tapped \
				and not _attacks_without_tapping_now(pid):
			# Illusionary Mask: "would become tapped" — turned face up
			# instead, and tapped (bug hunt 2026-10-21, handover).
			_turn_face_up_quietly(inst)
			if undo_log != null: _rec(inst, &"tapped")
			inst.tapped = true   # attacking taps (CR 508.1f)
			newly_tapped.append(inst)
	# Tap state feeds conditional statics (Castle's "untapped creatures...").
	recalculate()
	# Attacking is "becoming tapped" too (an animated land with Psychic
	# Venom attached stings its controller for attacking).
	for inst in newly_tapped:
		dispatch_event(Mtg.EventType.BECAME_TAPPED,
			{"instance": inst, "controller": inst.controller_id})
	awaiting_attackers = false
	if declared.is_empty():
		log_line("%s declares no attackers" % players[pid].player_name, null, "attack", pid)
	else:
		var names := PackedStringArray()
		for inst in declared:
			names.append(inst.data.card_name)
		var line := "%s attacks with: %s" % [players[pid].player_name, ", ".join(names)]
		# The bands, named — the log is the one record of a declaration
		# the window has already folded away (2026-09-18).
		for band in live_bands:
			var members := PackedStringArray()
			for id in band:
				var member := find_instance(id)
				if member != null:
					members.append(member.data.card_name)
			line += " (a band: %s)" % " + ".join(members)
		log_line(line, null, "attack", pid)
		if undo_log != null: _rec(players[pid], &"attacked_this_turn")
		players[pid].attacked_this_turn = true
		dispatch_event(Mtg.EventType.DECLARED_ATTACKERS, {"attackers": declared})
	_open_priority()
	return ""


## Declare blockers (defending player, during the declare-blockers step).
## [param block_map] maps blocker instance id -> attacker instance id.
## Any number of blockers may gang up on one attacker (multi-block);
## blocking a band member commits the blocker against the whole band.
## ONE BLOCK MAP SHAPE, whatever the caller wrote. `{blocker: attacker}`
## and `{blocker: [attacker, attacker]}` are both accepted — the first is
## what every caller wrote before one-to-many blocks existed and what the
## UI, the AI and Camouflage still write — and both come out as
## `{blocker: Array[int]}`. Duplicates and empty lists are dropped, so a
## caller cannot declare the same block twice or name a blocker with
## nothing to block.
## The mana sources that may NOT pay an attack tax for [param attackers]
## (instance id -> true): every one of them that taps to attack — it is
## tapped as an attacker before the cost is paid (CR 508.1f-i), so it
## cannot tap for that mana too. A vigilant attacker, and every attacker
## while a Johan spares them the tap, stays a legal payer. Pure; the AI's
## attack planning may ask it (review 2026-11-21).
func attack_tax_barred_payers(pid: int, attackers: Array) -> Dictionary:
	var out := {}
	if _attacks_without_tapping_now(pid):
		return out
	for inst in attackers:
		if inst != null and not inst.tapped \
				and not inst.has_keyword(Mtg.Keyword.VIGILANCE):
			out[inst.id] = true
	return out


func _normalise_block_map(block_map: Dictionary) -> Dictionary:
	var out := {}
	for blocker_id in block_map:
		var value: Variant = block_map[blocker_id]
		var against: Array = []
		if value is Array:
			for id in value:
				if not against.has(int(id)):
					against.append(int(id))
		else:
			against.append(int(value))
		if not against.is_empty():
			out[int(blocker_id)] = against
	return out


## HOW MANY ATTACKERS [param blocker] MAY BLOCK right now (CR 509.1b): 1
## for almost every creature, more where an effect says so, and -1 for any
## number. The printed permission
## ([member CardInstance.cur_extra_blocks], Two-Headed Giant of Foriys) and
## the granted one ([member CardInstance.extra_blocks_this_turn], Blaze of
## Glory, Yare) ADD UP — each says "an additional" creature, so Two-Headed
## Giant of Foriys under Yare blocks 1 + 1 + 2 — with "any number" winning
## over any count.
##
## PUBLIC because the duel screen needs the same answer to know when to
## stop offering a second block; a UI that computed it separately would be
## a second opinion about a rule.
func blocks_allowed(blocker: CardInstance) -> int:
	if blocker.cur_extra_blocks < 0 or blocker.extra_blocks_this_turn < 0:
		return -1
	return 1 + blocker.cur_extra_blocks + blocker.extra_blocks_this_turn


func declare_blockers(chooser: int, block_map: Dictionary) -> String:
	var pid := opponent_of(active_player)
	if game_over:
		return "the game is over"
	if not awaiting_blockers:
		return "not the time to declare blockers"
	# As for attackers (CR 509.1b): judge the blocks on characteristics as
	# they are now — a hand-size static may be stale (Pack 9 F).
	recalculate()
	if chooser != block_chooser():
		return "only the designated player chooses blockers"
	# CAMOUFLAGE: "instead of declaring blockers, each defending player
	# chooses any number of creatures they control and divides them into
	# a number of piles equal to the number of attacking creatures …
	# Assign each pile to a different one of those attacking creatures at
	# random." The defender's declaration is discarded; the piles are the
	# defender's CHOICE, one turn-based question per creature (the hold
	# below — a human seat answers them pile by pile), and the deal is
	# game.rng's, so a seeded duel replays it.
	_begin_cost_choices()
	if camouflage_this_turn:
		block_map = _camouflage_block_map(pid)
		if awaiting_choice != null:
			return ""   # held on a pile question; nothing was changed
	# ONE-TO-MANY BLOCKS (CR 509.1b). A value may be a single attacker id —
	# what every caller wrote before 2026-09-02 and still writes — or an
	# ARRAY of them, for a creature an effect lets block more than one
	# (Two-Headed Giant of Foriys, Blaze of Glory). Normalised once here so
	# nothing below has to know which form it was given.
	var declared_blocks := _normalise_block_map(block_map)
	for blocker_id in declared_blocks:
		var blocker := find_instance(int(blocker_id))
		if not is_present(blocker) \
				or blocker.controller_id != pid:   # (CR 702.26b)
			return "blocker #%s is not a creature you control" % str(blocker_id)
		var against: Array = declared_blocks[blocker_id]
		# A creature blocks ONE attacker unless something says otherwise
		# (CR 509.1b). -1 on either field means any number.
		var allowance := blocks_allowed(blocker)
		if allowance >= 0 and against.size() > allowance:
			return "%s can block only %d attacker(s)" % [
				blocker.data.card_name, allowance]
		for attacker_id in against:
			var attacker := find_instance(int(attacker_id))
			if attacker == null:
				return "#%s is not an attacking creature" % str(attacker_id)
			if not combat.attackers.has(attacker.id):
				# A dead attacker has been dropped from combat as this step
				# began (see _enter_step); say why, by name.
				if attacker.zone != Mtg.Zone.BATTLEFIELD:
					return "%s is no longer on the battlefield" % attacker.data.card_name
				return "%s is not an attacking creature" % (
					"a face-down creature" if attacker.face_down else attacker.data.card_name)
			var why := CombatState.block_illegality(self, blocker, attacker, pid)
			if why != "":
				return "%s can't block %s: %s" % [
					blocker.data.card_name, attacker.data.card_name, why]
	# THE CAP IS ON BLOCKING CREATURES, not on blocks (Caverns of Despair:
	# "no more than one creature can block each combat"), so a creature
	# that blocks two attackers still counts once.
	if max_blockers > 0 and declared_blocks.size() > max_blockers:
		return "no more than %d creatures can block each combat" % max_blockers
	var declaration_why: String = load("res://engine/core/combat_declaration.gd").block_error(self, declared_blocks)
	if declaration_why != "": return declaration_why
	var block_fee: int = load("res://engine/core/combat_declaration.gd").block_fee(self, declared_blocks)
	if block_fee > 0 and not can_afford_cost(pid, ManaCost.parse("{%d}" % block_fee)):
		return "not enough mana for all blocking costs"
	# LIFE to block (Heat Wave, CR 509.1d): the total is locked in with the
	# declaration and paid with it, and a player may pay life only while
	# their life total is at least the payment (CR 119.4).
	var block_life: int = load("res://engine/core/combat_declaration.gd").block_life_fee(self, declared_blocks)
	if block_life > 0 and players[pid].life < block_life:
		return "not enough life for all blocking costs (%d life)" % block_life
	for attacker_id in combat.attackers:
		var attacker := find_instance(attacker_id)
		if attacker == null or attacker.cur_min_blockers <= 1:
			continue
		var assigned := 0
		for against in declared_blocks.values():
			if against.has(attacker_id):
				assigned += 1
		if assigned > 0 and assigned < attacker.cur_min_blockers:
			return "%s must be blocked by at least %d creatures" % [attacker.data.card_name, attacker.cur_min_blockers]
	# BLOCK REQUIREMENTS (CR 509.1c): "All creatures able to block it do
	# so" (Lure, and the narrowed Lures — Marble Priest's Walls, Trumpeting
	# Armodon's chosen creature), "blocks each combat / this turn if able"
	# (Watchdog, Invasion Plans, Provoke) and Blaze of Glory's "blocks EACH
	# attacking creature" — counted over the whole declaration, which must
	# obey as many as any legal declaration that pays no cost could
	# (CombatDeclaration.must_block_error). Asked one at a time they refused
	# every answer when two orders needed the same menace partner, and a
	# full blocker cap excused them all (Pack 9 bug pass). A VALIDATION,
	# above the first write like the others (CONTRIBUTING.md rule 3 — a
	# refusal changes nothing). Under Camouflage the blocks are the spell's
	# procedure, not a declaration, and nothing is checked.
	var must_why: String = load("res://engine/core/combat_declaration.gd").must_block_error(self, pid, declared_blocks)
	if must_why != "": return must_why
	if (block_fee > 0 or block_life > 0) and chooser != pid:
		var price := PackedStringArray()
		if block_fee > 0: price.append("{%d}" % block_fee)
		if block_life > 0: price.append("%d life" % block_life)
		var priced := " and ".join(price)
		var q := _turn_question(pid, "Blocking cost", PlayerChoice.Kind.OPTION, "Pay %s for the blocks chosen by the opponent?" % priced)
		q.options = ["Decline — opponent must choose different blocks", "Pay %s" % priced]
		q.hint = 0
		if _hold_cost_choice(q, {"kind": "blockers", "pid": chooser, "map": block_map}): return ""
		if _ask_turn_option(pid, "Blocking cost", q.options, q.prompt, 0) != 1: return "defender declined the blocking cost; choose different blocks"
	if block_fee > 0 and not try_pay(pid, ManaCost.parse("{%d}" % block_fee)):
		return "unable to pay blocking costs"
	if block_life > 0:
		# Paying life is losing it (CR 119.4, 118.3).
		adjust_life(pid, -block_life)
		log_line("%s pays %d life to block" % [players[pid].player_name, block_life],
			null, "block", pid)
	# THE JOURNAL (see `undo_log`): nothing above this line has written
	# anything, and everything below does — the combat collections as a
	# whole (the way declare_attackers records them), the per-blocker
	# history, and the fields _open_priority rewrites. A search that
	# explored a block used to leave `combat.blocks` populated after its
	# unwind, with the declare-blockers window closed (2026-09-02).
	if undo_log != null:
		undo_log.record_object(combat)
		_rec(self, &"awaiting_blockers")
		_rec(self, &"priority_player")
		_rec(self, &"_passes")
		for blocker_id in declared_blocks:
			var blocker := find_instance(int(blocker_id))
			_rec(blocker, &"blocked_this_turn")
			_rec(blocker, &"blocked_ids_this_turn")
	for blocker_id in declared_blocks:
		var against: Array = declared_blocks[blocker_id]
		var blocker := find_instance(int(blocker_id))
		# The FIRST attacker goes in `blocks` and the rest in
		# `extra_blocks`, which is the shape CR 509.1b describes and the
		# shape two dozen cards' `blocks.has(id)` depends on.
		combat.blocks[int(blocker_id)] = int(against[0])
		if against.size() > 1:
			var also: Array = against.slice(1)
			combat.extra_blocks[int(blocker_id)] = also
		blocker.blocked_this_turn = true
		for attacker_id in against:
			# CR 509.1h: being blocked is a status the attacker keeps for
			# the rest of the combat, even if every blocker later dies or
			# leaves. And CR 702.22h: blocking one member of a BAND blocks
			# every member (campaign fix-engine w3-1) — the band stays
			# blocked if the member named here leaves combat.
			for member_id in combat.band_of(int(attacker_id)):
				combat.blocked_attackers[int(member_id)] = true
			var blocked := find_instance(int(attacker_id))
			# BLOCK HISTORY (the Glyph cycle): the blocker remembers WHO it
			# blocked this turn and who controlled them at that moment —
			# "the player who controlled that creature the last time it
			# became blocked by that Wall" is Glyph of Reincarnation,
			# verbatim.
			blocker.blocked_ids_this_turn[blocked.id] = blocked.controller_id
			log_line("%s blocks %s" % [
				blocker.data.card_name, blocked.data.card_name],
				blocker, "block", blocker.controller_id)
	awaiting_blockers = false
	# "Blocks or becomes blocked" triggers, one event per PAIR
	# (Cockatrice/Basilisk hear both directions from the same event) — so a
	# creature blocking two attackers fires two.
	for blocker_id in declared_blocks:
		var heard := {}
		for attacker_id in declared_blocks[blocker_id]:
			for member_id in combat.band_of(int(attacker_id)):
				if heard.has(member_id): continue
				heard[member_id] = true
				dispatch_event(Mtg.EventType.BLOCKED, {
					"attacker": find_instance(int(member_id)),
					"blocker": find_instance(int(blocker_id))})
	# RAMPAGE (CR 702.23): a blocked attacker with rampage N gets +N/+N
	# for each blocker beyond the first. Applied before the
	# blockers-declared event so triggers that read power see the pumped
	# value.
	for attacker_id in combat.attackers:
		var attacker := find_instance(attacker_id)
		if attacker == null or attacker.cur_rampage <= 0:
			continue
		var blocker_count := combat.blockers_of_band(combat.band_of(attacker_id)).size()
		if blocker_count <= 1:
			continue
		var bonus: int = attacker.cur_rampage * (blocker_count - 1)
		continuous.add_until_eot_pump(attacker_id, bonus, bonus)
		log_line("%s's rampage %d gives it +%d/+%d (%d blockers)" % [
			attacker.data.card_name, attacker.cur_rampage, bonus, bonus, blocker_count])
	recalculate()
	# THE DAMAGE ASSIGNMENT ORDER (CR 509.2): announced by the ATTACKING
	# player as blockers are declared, once per attacker with more than one
	# blocker. Under the 1997 ruleset there is no such order at all
	# (RulesOptions.free_damage_assignment) — but announcing it costs
	# nothing and the fork simply stops enforcing it.
	for band in combat.all_bands():
		var ganged := combat.blockers_of_band(band)
		if ganged.size() < 2 or band.is_empty():
			continue
		var lead := find_instance(int(band[0]))
		if lead == null:
			continue
		var wanted: Array = agents[active_player].order_blockers(self, lead, ganged)
		var ordered: Array = []
		for id in wanted:
			if ganged.has(int(id)) and not ordered.has(int(id)):
				ordered.append(int(id))
		for id in ganged:
			if not ordered.has(id):
				ordered.append(id)
		combat.damage_order[int(band[0])] = ordered
	# …then the all-blocks-final event ("attacks and isn't blocked").
	for blocker_id in declared_blocks:
		var body := find_instance(int(blocker_id))
		dispatch_event(Mtg.EventType.BECOMES_BLOCKER, {"instance": body, "controller": body.controller_id})
	for attacker_id in combat.attackers:
		if combat.was_blocked(combat.band_of(attacker_id)):
			var body := find_instance(int(attacker_id))
			dispatch_event(Mtg.EventType.BECOMES_BLOCKED, {"instance": body, "controller": body.controller_id})
	dispatch_event(Mtg.EventType.BLOCKERS_DECLARED, {})
	for id in combat.attackers.keys():
		var i := find_instance(id)
		if i != null and not combat.was_blocked(combat.band_of(id)):
			dispatch_event(Mtg.EventType.UNBLOCKED_ATTACKER, {"instance": i, "controller": i.controller_id})
	_open_priority()
	return ""


## CAMOUFLAGE's piles. "Each defending player chooses any number of
## creatures they control and divides them into a number of piles equal to
## the number of attacking creatures … Assign each pile to a different one
## of those attacking creatures at random. Each creature in a pile that can
## block the creature that pile is assigned to does so."
##
## The defender is asked ONE turn-based OPTION question per creature that
## could block at all — "No pile" or "Pile 1" … "Pile N" (N = the
## attackers) — through the cost hold, so a human seat answers them one by
## one and the declaration is re-issued with the answers parked (see
## [method _replay_cost_action], kind "blockers"). The hint is a random
## pile, which is what the engine used to roll on the defender's behalf;
## it is rolled only for a question that is actually being asked fresh
## (not held, not served from the mailbox), so a seeded duel's rng stream
## does not depend on how many times a human seat re-ran the declaration
## (CONTRIBUTING.md rule 7). Then the attackers are shuffled and pile i goes to
## the i-th of them; a pile member that can legally block its attacker
## blocks it, the rest stay home — Caverns of Despair's cap on blocking
## creatures still applies (CR 509.1b).
##
## A tapped creature, or one that could block none of the attackers, is
## not asked: it could be put in a pile but would block nothing, so the
## question would change nothing. Returns the block map; when a seat is
## holding the duel on a question, [member awaiting_choice] is set and the
## map is empty — the caller returns "" having changed nothing.
func _camouflage_block_map(pid: int) -> Dictionary:
	var out: Dictionary = {}
	var attacker_ids: Array = combat.attackers.keys()
	if attacker_ids.is_empty():
		return out
	var labels: Array[String] = ["No pile"]
	for i in attacker_ids.size():
		labels.append("Pile %d" % (i + 1))
	var piles: Dictionary = {}   # blocker id → pile number (1-based)
	for inst in players[pid].battlefield:
		if not inst.is_creature() or inst.tapped:
			continue
		var can_block_something := false
		for attacker_id in attacker_ids:
			var attacker := find_instance(attacker_id)
			if attacker != null \
					and CombatState.block_illegality(self, inst, attacker, pid) == "":
				can_block_something = true
				break
		if not can_block_something:
			continue
		var q := _turn_question(pid, "Camouflage", PlayerChoice.Kind.OPTION,
			"Camouflage: which pile for %s?" % inst.data.card_name)
		q.options = labels
		var counted := _cost_asked
		if _hold_cost_choice(q, {"kind": "blockers", "pid": block_chooser()}):
			return {}
		var hint := 0
		# Asked fresh, not served parked: a served question is one the hold
		# counted (a seat that is never held is not) among the answers.
		if not (_cost_asked > counted and _cost_asked <= _cost_answers):
			hint = 1 + rng.randi_range(0, attacker_ids.size() - 1)
		q.hint = hint
		var pile := _ask_turn_option(pid, "Camouflage", labels, q.prompt, hint)
		if pile > 0:
			piles[inst.id] = pile
	# The deal: shuffle the attackers, pile i → the i-th of them.
	for i in range(attacker_ids.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap = attacker_ids[i]
		attacker_ids[i] = attacker_ids[j]
		attacker_ids[j] = swap
	for blocker_id in piles:
		if max_blockers > 0 and out.size() >= max_blockers:
			break   # Caverns of Despair caps the piles' blocks too (CR 509.1b)
		var blocker := find_instance(int(blocker_id))
		var attacker := find_instance(int(attacker_ids[int(piles[blocker_id]) - 1]))
		if blocker == null or attacker == null:
			continue
		if CombatState.block_illegality(self, blocker, attacker, pid) != "":
			log_line("%s's pile went to %s, which it can't block" % [
				blocker.data.card_name, attacker.data.card_name])
			continue
		out[blocker.id] = attacker.id
	log_line("Camouflage deals the piles to the attackers at random")
	return out


# -------------------------------------------------------- mutation helpers --
# The ONLY functions that change life totals, zones, or damage. Effects,
# triggers and combat all funnel through here.

## Deal damage from [param source] to a target (player or creature).
## Protection from the source's color prevents damage to a creature —
## the D of DEBT (CR 702.16e). Returns the amount ACTUALLY dealt after
## prevention (Drain Life's "damage dealt this way" reads it).
## [param is_combat] marks COMBAT damage (set by the combat-damage waves);
## effects that prevent only combat damage — Gaseous Form's "dealt to and
## dealt by enchanted creature" — read it, so a creature under Gaseous
## Form can still be Bolted and can still use a ping ability.
##
## TWO HALVES since docs/duel-todo.md §6.8: [method _plan_damage] builds
## the [DamagePacket] — damage as an OBJECT, which is what the 1997 game
## let a prevention effect target — and [method _land_damage] runs it
## through the victim's prevention gates and applies what survives. With
## no damage-prevention window open the two run back to back and this is
## the same function it always was. The window goes between them.
## Damage-only color override: this must not alter targeting, casting,
## protection's blocking rule, or a permanent's actual color.
var ghostly_flame_active := false
var black_symbol_sacrifices := 0 # derived; each Drought adds one
var block_chooser_override := -1 # derived, Melee lasts one combat
var melee_active_effects: Array[int] = []
const BLACK_SYMBOL_COST := preload("res://engine/core/black_symbol_cost.gd")

func block_chooser() -> int:
	return block_chooser_override if block_chooser_override >= 0 else opponent_of(active_player)
func damage_source_colors(source: CardInstance) -> int:
	if source == null: return 0
	# Last-known for a source that has left (CR 113.7a): [method source_colors].
	var colors := source_colors(source)
	if ghostly_flame_active and (colors & (Mtg.ManaColor.B | Mtg.ManaColor.R)) != 0: return 0
	return colors

func deal_damage(source: CardInstance, target: TargetRef, amount: int,
		is_combat := false, after := Callable(), unpreventable_to_creatures := false, local_prevention := 0) -> int:
	var packet := _plan_damage(source, target, amount, is_combat, false, unpreventable_to_creatures)
	if packet == null:
		if after.is_valid():
			after.call(0)
		return 0
	if local_prevention > 0:
		packet.local_prevention = DamagePacket.PreventionBudget.new()
		packet.local_prevention.remaining = local_prevention
	if after.is_valid():
		packet.after_landing.append(after)
	if _queue_damage(packet):
		# The window has it now; it lands when the step ends. The return
		# value is what is PLANNED, which is all anyone can know yet —
		# a caller that needs the real answer passes [param after].
		return packet.remaining()
	if _defer_depth == 0:
		_begin_damage_event()   # inside a bracket the bracket is the event
	return _land_damage(packet)


## A DAMAGE EVENT begins (`engine/damage_replacements.gd`): the unit a
## "the next time a source would deal damage ..." shield is used up by
## (CR 615.8). Every damage dealt by one stack object's resolution is one
## event (CR 608.2 — a spell's damage is dealt at once), and so is every
## simultaneous bracket ([method begin_simultaneous]); anything else is an
## event of its own. Prunes the one-shot effects an earlier event spent.
func _begin_damage_event() -> void:
	if _resolving_item != null and _resolving_item == _damage_event_item:
		return
	_rec(self, &"_damage_event_serial")
	_rec(self, &"_damage_event_item")
	_damage_event_serial += 1
	_damage_event_item = _resolving_item
	if not damage_effects.is_empty():
		DAMAGE_FX.prune_spent(self)


## The PLANNING half: create the damage event unless a source-wide or
## combat-wide prevention already covers it. Unpreventable recipients are
## exempt (CR 615.12), even when Fog prevents damage to every other target.
##
## [param from_redirect] marks a packet produced by redirection rather
## than by an original event — see [member DamagePacket.from_redirect].
func _plan_damage(source: CardInstance, target: TargetRef, amount: int,
		is_combat: bool, from_redirect := false, unpreventable_to_creatures := false) -> DamagePacket:
	if amount <= 0 or target == null:
		return null
	if source.face_down:
		turn_face_up(source)   # dealing damage turns it up too
	if _damage_prevented_before_gates(source, target, is_combat, unpreventable_to_creatures):
		log_line("%s's damage is prevented" % source.data.card_name)
		return null
	var packet := DamagePacket.new()
	_rec(self, &"_next_packet_id")
	packet.id = _next_packet_id
	_next_packet_id += 1
	packet.source = source
	packet.source_was_spell = source.zone == Mtg.Zone.STACK
	packet.source_controller = source_controller(source)   # h3-6
	packet.source_timestamp = source.layer_timestamp
	if _resolving_item != null and _resolving_item.card == source:
		packet.source_timestamp = int(cost_paid("_source_timestamp", source.layer_timestamp))
	packet.unpreventable_to_creatures = unpreventable_to_creatures
	packet.target = target
	if not target.is_player:
		var victim := find_instance(target.instance_id)
		if victim != null: packet.target_timestamp = victim.layer_timestamp
	packet.amount = amount
	packet.is_combat = is_combat
	packet.from_redirect = from_redirect
	return packet


## Shared by planning and landing: a Fifth Edition prevention window may
## have changed these effects after the packet was created (CR 615.12).
func _damage_prevented_before_gates(source: CardInstance, target: TargetRef,
		is_combat: bool, unpreventable_to_creatures := false) -> bool:
	if not target.is_player:
		if unpreventable_to_creatures: return false
		var victim := find_instance(target.instance_id)
		if victim != null and victim.damage_unpreventable_this_turn:
			return false
	return source.cur_prevent_all_damage_dealt or (is_combat and (
		combat_damage_prevented or source.cur_prevent_combat_damage_dealt))


## The LANDING half: the victim's own prevention gates, in the order
## docs/mechanics.md §6 lists them, and then the damage itself. Returns
## the amount ACTUALLY dealt.
##
## A gate that eats the WHOLE event (a Circle of Protection shield,
## protection, an immunity) marks the packet fully prevented rather than
## just returning, so a caller holding the packet can still read what
## happened to it.
func _land_damage(packet: DamagePacket) -> int:
	# A packet may predate this search mark (classic pending damage).
	# Rewind its own spent budgets, not only the recipient's shields.
	_rec(packet, &"prevented")
	_rec(packet, &"redirected")
	_rec(packet, &"applied_creature_redirects")
	var patient := packet.target.player_id if packet.target != null and packet.target.is_player else -1
	var taken_before := players[patient].damage_taken_this_turn if patient >= 0 else 0
	var dealt := _land_damage_impl(packet)
	# Count only damage that reached the ORIGINAL player. _land_damage_impl
	# can instead return damage redirected elsewhere; that must not heal us.
	if patient >= 0 and not packet.retroactive_heals.is_empty():
		var taken := maxi(0, players[patient].damage_taken_this_turn - taken_before)
		var recoveries := packet.retroactive_heals.duplicate()
		_rec(packet, &"retroactive_heals")
		packet.retroactive_heals.clear()
		for recovery in recoveries:
			_apply_damage_recovery(patient, taken, recovery)
	# EVERY path fires the callbacks, 0 included: "you gain life equal to
	# the damage dealt this way" gains nothing when the damage was
	# prevented, and the card's own `if dealt > 0` is what says so.
	for cb in packet.after_landing:
		cb.call(dealt)
	return dealt


## Reverse Polarity / Simulacrum: Oracle's already-dealt damage, plus the
## current prevention window under the classic timing fork (Duel.hlp,
## Damage Prevention). A window recovery waits for actual damage, then
## runs inside its simultaneous bracket, before lethal state checks.
func recover_damage_this_turn(pid: int, multiplier: int, artifacts_only := false,
		source: CardInstance = null, recipient: CardInstance = null) -> void:
	var recovery := {"multiplier": multiplier, "source": source,
		"recipient": recipient.id if recipient != null else -1,
		"timestamp": recipient.layer_timestamp if recipient != null else -1}
	var taken := players[pid].artifact_damage_this_turn if artifacts_only else players[pid].damage_taken_this_turn
	# Capture the window BEFORE Simulacrum creates any new damage of its own.
	if rules.damage_prevention_window and awaiting_damage_prevention:
		for packet in damage_pending:
			if packet.target == null or not packet.target.is_player or packet.target.player_id != pid:
				continue
			if artifacts_only and (packet.source == null or not packet.source.is_type(Mtg.CardType.ARTIFACT)):
				continue
			_rec(packet, &"retroactive_heals")
			packet.retroactive_heals.append(recovery.duplicate())
	_apply_damage_recovery(pid, taken, recovery)


func _apply_damage_recovery(pid: int, taken: int, recovery: Dictionary) -> void:
	if taken <= 0: return
	adjust_life(pid, taken * int(recovery.multiplier))
	var recipient := find_instance(int(recovery.recipient))
	if recovery.source != null and recipient != null and recipient.zone == Mtg.Zone.BATTLEFIELD \
			and recipient.layer_timestamp == int(recovery.timestamp):
		deal_damage(recovery.source, TargetRef.card(recipient), taken)


func _land_damage_impl(packet: DamagePacket) -> int:
	var source: CardInstance = packet.source
	var target: TargetRef = packet.target
	var amount := packet.remaining()
	if source == null or target == null or amount <= 0:
		return 0
	if not target.is_player and packet.target_timestamp >= 0:
		var recipient := find_instance(target.instance_id)
		if recipient == null or recipient.zone != Mtg.Zone.BATTLEFIELD or recipient.layer_timestamp != packet.target_timestamp:
			return 0
	if _damage_prevented_before_gates(source, target, packet.is_combat, packet.unpreventable_to_creatures):
		_rec(packet, &"prevented")
		packet.prevent(amount)
		return 0
	# "ALL damage that would be dealt this turn by <this source> is dealt to
	# <someone> instead" (Reverberation) — a replacement on the SOURCE, and
	# a candidate among the victim's own effects on BOTH branches now: CR
	# 616.1 orders it with them ([method _damage_gates] for a player,
	# [method _creature_damage_gates] for a creature). A packet that is
	# itself the product of a redirect is left alone, or the two would loop.
	if target.is_player:
		var p := players[target.player_id]
		# CR 616.1 — THE AFFECTED PLAYER ORDERS THEM (2026-09-11). "If two
		# or more replacement and/or prevention effects are attempting to
		# modify the way an event affects an object or player, the affected
		# object's controller ... or the affected player chooses one to
		# apply, and then the rule is applied again." This chain used to
		# run its gates in ONE fixed order with every REPLACEMENT ahead of
		# every PREVENTION, and the pool can tell the difference: a Circle
		# of Protection: Red naming a Lightning Bolt and a Nova Pentacle
		# watching the same Bolt both apply to the same three points, and
		# taking the Circle prevents them outright AND leaves the Pentacle
		# waiting, while taking the Pentacle deflects them and leaves the
		# Circle up. Forcefield, Dark Sphere, Eye for an Eye and Shimian
		# Night Stalker are the same shape (tests/unit/
		# test_damage_gate_order_2026_09_11.gd).
		#
		# [method _damage_gates] collects what applies, in the order the
		# fixed chain ran them; the damaged seat picks one; the rule is put
		# again to what is left and still applies. ONE candidate is not a
		# choice and nobody is asked; NONE skips the walk altogether
		# ([method _has_damage_gates]), which is every packet of almost
		# every duel and is why the combat-damage path costs what it did.
		#
		# The hint is index 0 — the head of the old order — and
		# [method DecisionAgent.answer_option] returns its hint, so every
		# heuristic seat plays the board this engine always played.
		#
		# WHO IS ASKED IS A RULES FORK (the owner's ruling of 2026-10-12,
		# `RulesOptions.damage_effects_fixed_order`): the 1997 game asked
		# nobody and took the fixed order; modern rules ask, and the
		# computer answers from a look-ahead over this very walk
		# ([method damage_order_outcomes]). The walk lives in
		# [method _c2o_walk_player] so that look-ahead can run it with
		# scripted picks.
		if _has_damage_gates(p, source, packet):
			var verdict := _c2o_walk_player(packet, p, source, [])
			if verdict >= 0:
				return verdict
			amount = packet.remaining()
			if amount <= 0:
				return 0
		if undo_log != null:
			_rec(p, &"artifact_damage_this_turn")
			_rec(p, &"damage_taken_this_turn")
			_rec(p, &"life")
			_rec(self, &"damage_dealt_this_turn")
			_rec(source, &"damaged_players_this_turn")
		# Live types — or last-known ones for a source that has left
		# (CR 113.7a): a sacrificed artifact's ping is an artifact's damage.
		if (source_types(source) & Mtg.CardType.ARTIFACT) != 0:
			p.artifact_damage_this_turn += amount
		p.damage_taken_this_turn += amount
		if packet.source_was_spell and source.is_type(Mtg.CardType.INSTANT | Mtg.CardType.SORCERY) and (source.cur_colors & Mtg.ManaColor.R) != 0 and amount > 0:
			_rec(p, &"last_red_spell_damage_controller")
			p.last_red_spell_damage_controller = source.controller_id
		damage_dealt_this_turn[source.id] = \
			int(damage_dealt_this_turn.get(source.id, 0)) + amount
		# The DAMAGE is dealt in full; a life floor (Ali from Cairo,
		# Worship) limits only the LIFE it costs (0.60.19 bug pass, h6-1;
		# [method damage_life_loss]). Every reader of the damage — this
		# turn's tallies, DAMAGE_DEALT, "the damage dealt this way" — sees
		# all of it; LIFE_LOST hears only what was really lost, if anything.
		var loss := damage_life_loss(target.player_id, amount)
		p.life -= loss
		_refresh_after_life_change()   # Pack 10 E3: judged at the same check (CR 704.5f-g)
		if loss > 0:
			dispatch_event(Mtg.EventType.LIFE_LOST, {"player": target.player_id, "amount": loss})
		if not source.damaged_players_this_turn.has(target.player_id):
			source.damaged_players_this_turn.append(target.player_id)
		log_line("%s deals %d damage to %s (life %d)" % [
			source.data.card_name, amount, p.player_name, p.life],
			source, "damage")
		if loss < amount:
			log_line("%s's life can't go below %d (life floor)" % [
				p.player_name, p.min_life_from_damage])
		dispatch_event(Mtg.EventType.DAMAGE_DEALT,
			{"source": source, "amount": amount, "to_player": target.player_id,
			"packet": packet})
		_note_damage_received(packet, amount, null, target.player_id)
		_note_damage_dealt(packet, amount, null, target.player_id)
	else:
		var inst := find_instance(target.instance_id)
		if not is_present(inst):   # gone, or phased out (CR 702.26b)
			return 0
		# A face-down creature that would be dealt damage is turned face up
		# FIRST (Illusionary Mask), ahead of every gate rather than in the
		# middle of them: the gates read the creature's own characteristics
		# (CR 613) and a face-down 2/2 has no protection, no immunity, no
		# counters and no aura on it.
		if inst.face_down:
			turn_face_up(inst)
		# CR 616.1 — THE PERMANENT'S CONTROLLER ORDERS THEM (2026-09-11).
		# "If two or more replacement and/or prevention effects are
		# attempting to modify the way an event affects an object or player,
		# the affected object's controller ... or the affected player
		# chooses one to apply, and then the rule is applied again." The
		# affected object here is the CREATURE, so the choice is ITS
		# CONTROLLER'S — not the damaged player's (there is none), not the
		# source's controller's, and not the controller of the effect: a
		# Jade Monolith the opponent activated on your blocker is still your
		# blocker's event to order.
		#
		# The chain ran ONE fixed order until today — Reverberation, Blood
		# of the Martyr, Rock Hydra's counters, protection, Uncle Istvan,
		# Jade Monolith, Personal Incarnation, a whole-damage prevention,
		# Gaseous Form, the source-filtered immunities, a prevention pool —
		# and it is a wider job than the player branch for two reasons the
		# 2026-09-11 note named. The gates SPANNED TWO METHODS, which is why
		# [method _mark_creature_damage] now holds nothing but the marking.
		# And THREE OF THEM ARE METERED rather than one-shot: Rock Hydra's
		# counters, Personal Incarnation's points and the prevention pool
		# each absorb as much of the event as they can and let the rest
		# carry on.
		#
		# A METERED GATE ORDERS LIKE ANY OTHER, and this is the question the
		# note left open. It is applied ONCE, in full, exactly as the fixed
		# chain applied it, and CR 616.1 is then put again to what is left —
		# the rule never asks an effect to apply by halves, so ordering one
		# does not change what it means. What it is not is interchangeable:
		# a Rock Hydra with three +1/+1 counters and two points of
		# prevention on it ends a 2-damage event as a 1/1 with its pool
		# intact or as a 3/3 with its pool spent, and which of those happens
		# is not the engine's to pick (tests/unit/
		# test_creature_damage_gate_order_2026_09_11.gd).
		#
		# The hint is index 0 — the head of the old order — and
		# [method DecisionAgent.answer_option] returns its hint, so every
		# heuristic seat plays the board this engine always played. ONE
		# candidate is not a choice and nobody is asked; NONE skips the walk
		# altogether ([method _has_creature_damage_gates]), which is every
		# creature in every ordinary combat and is what keeps this off the
		# price of the combat-damage path.
		#
		# Who is asked is the same rules fork as on the player branch
		# (`RulesOptions.damage_effects_fixed_order`, 2026-10-12), and the
		# walk is [method _c2o_walk_creature] for the same reason.
		var elsewhere := 0
		if _has_creature_damage_gates(inst, source, packet):
			# A metered REDIRECT is the one gate that both moves damage
			# away and lets the event carry on, so what it landed
			# elsewhere is added to this call's answer whatever happens
			# next (see [method _apply_creature_damage_gate]).
			var tally := {"elsewhere": 0}
			var verdict := _c2o_walk_creature(packet, inst, source, [], tally)
			elsewhere = int(tally["elsewhere"])
			if verdict >= 0:
				return elsewhere + verdict
		return elsewhere + _mark_creature_damage(packet, inst)
	check_state_based_actions()
	return amount


## The LIFE that [param amount] damage dealt to seat [param pid] costs it
## right now: all of it, unless a LIFE FLOOR holds — "damage that would
## reduce your life total to less than 1 reduces it to 1 instead" (Ali from
## Cairo, Worship; [member MtgPlayer.min_life_from_damage]).
##
## The floor replaces the life REDUCTION, never the damage (0.60.19 bug
## pass, h6-1). Gatherer 2004-10-04 on Worship: "It doesn't prevent damage;
## it changes the result of the damage dealt to you"; Forge models both
## cards as a replacement of the life reduction (`res/cardsfolder/w/
## worship.txt`, `Event$ LifeReduced | IsDamage$ True`, revision b09a3d3f).
## So the damage is dealt in full and every reader of it sees it, and the
## floor is no line of the CR 616.1 damage-order question. A player already
## below the floor loses as normal (Forge's `ValidPlayer$ You.lifeGE1`).
## Public: the AI's face-damage forecasts price the same loss.
func damage_life_loss(pid: int, amount: int) -> int:
	if amount <= 0 or pid < 0 or pid >= players.size():
		return 0
	var p := players[pid]
	if p.min_life_from_damage <= 0 or p.life < p.min_life_from_damage:
		return amount
	return mini(amount, p.life - p.min_life_from_damage)


## Could ANY replacement or prevention touch a packet aimed at [param p]?
## One cheap test per list, in front of building a candidate list at all:
## a table with none of these on it takes this branch, allocates nothing
## and asks nobody — which is nearly every packet of nearly every duel,
## and is what keeps CR 616.1 off the price of the combat-damage path.
func _has_damage_gates(p: MtgPlayer, source: CardInstance,
		packet: DamagePacket) -> bool:
	return (packet.local_prevention != null and packet.local_prevention.remaining > 0) or not p.damage_replacements.is_empty() \
		or not p.damage_caps.is_empty() \
		or not p.reverse_damage_sources.is_empty() \
		or not p.prevention_shields.is_empty() \
		or not p.prevention_shield_filters.is_empty() \
		or not p.static_prevention_shields.is_empty() \
		or p.damage_prevention > 0 \
		or p.combat_damage_redirect != -1 \
		or p.all_damage_redirect != -1 \
		or p.artifact_damage_redirect != -1 \
		or (source.damage_all_redirect_to >= 0 and not packet.from_redirect) \
		or DAMAGE_FX.any(self)


## Every replacement and prevention effect that would apply to [param packet]
## right now (CR 616.1) — [param p]'s own, plus the one on the SOURCE —
## built in the order the fixed chain ran them before the choice existed.
## That order is therefore the default answer, and one candidate takes it
## with nobody asked anything.
func _damage_gates(packet: DamagePacket, p: MtgPlayer,
		source: CardInstance) -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	if packet.local_prevention != null and packet.local_prevention.remaining > 0:
		candidates.append({"kind": &"local_prevention", "label": "Prevent %d of this damage" % packet.local_prevention.remaining})
	if source.damage_all_redirect_to >= 0 and not packet.from_redirect:
		candidates.append({"kind": &"source_redirect",
			"label": "%s's damage goes to %s" % [source.data.card_name,
				players[source.damage_all_redirect_to].player_name]})
	# The damage replacement suite (`engine/damage_replacements.gd`): what
	# helps the victim is offered here, what hurts it at the very end — the
	# default hint only; the seat orders them (CR 616.1).
	var fx_late: Array[Dictionary] = []
	if DAMAGE_FX.any(self):
		var fx_front: Array[Dictionary] = []
		DAMAGE_FX.collect(self, packet, fx_front, fx_late)
		for gate in fx_front + fx_late:
			gate["label"] = String(gate["entry"]["desc"])
		candidates.append_array(fx_front)
	# The one-shot list is walked from the BACK, the way the chain walked
	# it: the last shield put up is the first candidate offered.
	for i in range(p.damage_replacements.size() - 1, -1, -1):
		var rep: Dictionary = p.damage_replacements[i]
		candidates.append({"kind": &"replacement", "entry": rep,
			"label": String(rep["desc"])})
	for cap in p.damage_caps:
		candidates.append({"kind": &"cap", "entry": cap,
			"label": String(cap["desc"])})
	if not p.reverse_damage_sources.is_empty():
		candidates.append({"kind": &"reverse", "label": "Reverse Damage"})
	# The two unblocked-creature redirects keep a slot each (campaign
	# 2026-12-02): Kjeldoran Royal Guard's combat-only one first — the one
	# the shared slot used to give the damage to — then Veteran
	# Bodyguard's "all damage" one; with both there the player picks.
	if p.combat_damage_redirect != -1:
		var guard := find_instance(p.combat_damage_redirect)
		if guard != null:
			candidates.append({"kind": &"bodyguard",
				"label": guard.data.card_name})
	if p.all_damage_redirect != -1:
		var guard := find_instance(p.all_damage_redirect)
		if guard != null:
			candidates.append({"kind": &"bodyguard_all",
				"label": guard.data.card_name})
	if p.artifact_damage_redirect != -1:
		var soak := find_instance(p.artifact_damage_redirect)
		if soak != null:
			candidates.append({"kind": &"artifact",
				"label": soak.data.card_name})
	for mask in p.prevention_shields:
		candidates.append({"kind": &"colour_shield", "mask": int(mask),
			"label": "circle of protection"})
	for entry in p.prevention_shield_filters:
		candidates.append({"kind": &"filter_shield", "entry": entry,
			"label": String(entry["desc"])})
	for entry in p.static_prevention_shields:
		candidates.append({"kind": &"static_shield", "entry": entry,
			"label": String(entry["desc"])})
	if p.damage_prevention > 0:
		candidates.append({"kind": &"pool",
			"label": "%d prevented damage" % p.damage_prevention})
	# No life floor here (Ali from Cairo, Worship): it replaces the LIFE the
	# damage costs, not the damage, so it changes no line of this question
	# and lands with the damage instead ([method damage_life_loss]).
	candidates.append_array(fx_late)
	var out: Array[Dictionary] = []
	for gate in candidates:
		if _damage_gate_applies(packet, p, gate):
			out.append(gate)
	return out


## Does [param gate] still apply to [param packet]? Asked when the list is
## built and again after every gate taken, because CR 616.1 is re-applied
## only to effects that are STILL "attempting to modify" the event — a
## halved packet can fall below a damage cap's threshold, and a packet with
## nothing left is nobody's business.
##
## PURE: this asks, it never applies. A gate that answered by running would
## have modified the event before the question was put, which is the same
## trap [member CardData.draw_replacement_applies] was built to avoid
## (2026-09-10).
func _damage_gate_applies(packet: DamagePacket, p: MtgPlayer,
		gate: Dictionary) -> bool:
	var source: CardInstance = packet.source
	var amount := packet.remaining()
	if source == null or amount <= 0:
		return false
	match StringName(gate["kind"]):
		&"local_prevention": return packet.local_prevention != null and packet.local_prevention.remaining > 0
		&"fx": return DAMAGE_FX.applies(self, packet, gate["entry"])
		&"source_redirect":
			return source.damage_all_redirect_to >= 0 and not packet.from_redirect
		&"replacement":
			return bool(gate["entry"]["filter"].call(self, packet))
		&"cap":
			var cap: Dictionary = gate["entry"]
			return amount >= int(cap["threshold"]) \
				and int(cap["becomes"]) < amount \
				and bool(cap["filter"].call(self, source))
		&"reverse":
			return p.reverse_damage_sources.has(source.id)
		&"bodyguard", &"bodyguard_all":
			# "All damage UNBLOCKED creatures would deal to you" — the
			# blocked STATUS, not "does it have a blocker right now": a
			# trampler whose blocker regenerated is still blocked and its
			# spill-over is not redirected (CR 509.1h).
			if not source.is_creature() \
					or not combat.attackers.has(source.id) \
					or combat.was_blocked(combat.band_of(source.id)):
				return false
			# Kjeldoran Royal Guard takes combat damage only; Veteran
			# Bodyguard "all damage" (campaign 2026-12-01) — from a creature
			# that IS unblocked, which it is only once blockers are declared
			# (CR 509.1h).
			var all_damage := StringName(gate["kind"]) == &"bodyguard_all"
			if not packet.is_combat and (not all_damage \
					or awaiting_blockers or not current_step() in [Mtg.Step.DECLARE_BLOCKERS,
					Mtg.Step.FIRST_STRIKE_DAMAGE, Mtg.Step.COMBAT_DAMAGE, Mtg.Step.COMBAT_END]):
				return false
			var guard := find_instance(_unblocked_redirect_of(p, gate))
			return guard != null and guard.zone == Mtg.Zone.BATTLEFIELD \
				and guard != source
		&"artifact":
			# LIVE types (CR 611.2, 613): a creature something has turned
			# into an artifact counts, a card printed as one but not now
			# does not.
			if not source.is_type(Mtg.CardType.ARTIFACT):
				return false
			var soak := find_instance(p.artifact_damage_redirect)
			return soak != null and soak.zone == Mtg.Zone.BATTLEFIELD
		&"colour_shield":
			return (int(gate["mask"]) & damage_source_colors(source)) != 0
		&"filter_shield":
			return bool(gate["entry"]["filter"].call(source))
		&"static_shield":
			if gate["entry"].has("packet_filter"):
				return bool(gate["entry"]["packet_filter"].call(packet))
			return bool(gate["entry"]["filter"].call(source))
		&"pool":
			return p.damage_prevention > 0
	return false


## The permanent an unblocked-creature redirect gate sends the damage to:
## Veteran Bodyguard's "all damage" slot for a `bodyguard_all` gate,
## Kjeldoran Royal Guard's combat-only one for a `bodyguard` gate.
func _unblocked_redirect_of(p: MtgPlayer, gate: Dictionary) -> int:
	return p.all_damage_redirect if StringName(gate["kind"]) == &"bodyguard_all" \
		else p.combat_damage_redirect


## Apply ONE gate the affected player picked. Returns -1 when the event
## carries on with whatever is left of [param packet], or the amount
## ACTUALLY dealt when the gate ended it — a whole-event prevention, or a
## redirection that landed the damage somewhere else.
func _apply_local_prevention(packet: DamagePacket) -> void:
	if packet.local_prevention == null: return
	_rec(packet, &"prevented")
	_rec(packet.local_prevention, &"remaining")
	var stopped := packet.prevent(packet.local_prevention.remaining)
	packet.local_prevention.remaining -= stopped

func _apply_damage_gate(packet: DamagePacket, p: MtgPlayer,
		gate: Dictionary) -> int:
	var source: CardInstance = packet.source
	var amount := packet.remaining()
	match StringName(gate["kind"]):
		&"local_prevention":
			_apply_local_prevention(packet)
			return -1
		&"fx":
			# The damage replacement suite (`engine/damage_replacements.gd`).
			return DAMAGE_FX.apply(self, packet, gate)
		&"source_redirect":
			log_line("%s's damage is turned on %s" % [
				source.data.card_name,
				players[source.damage_all_redirect_to].player_name])
			return _redirect_damage(packet,
				TargetRef.player(source.damage_all_redirect_to))
		&"replacement":
			# ONE-SHOT REPLACEMENTS aimed at this seat (Forcefield, Dark
			# Sphere, Eye for an Eye, Nova Pentacle, Shimian Night Stalker).
			# Consumed BEFORE it runs, so a handler that deals damage of its
			# own cannot be caught by itself (CR 614.5).
			var rep: Dictionary = gate["entry"]
			if not bool(rep.get("all_turn", false)):
				for i in p.damage_replacements.size():
					if is_same(p.damage_replacements[i], rep):
						p.damage_replacements.remove_at(i)
						break
			log_line("%s replaces %s's damage" % [
				String(rep["desc"]), source.data.card_name])
			return int(rep["apply"].call(self, packet))
		&"cap":
			# DAMAGE CAPS (Forethought Amulet): a REPLACEMENT, so the packet
			# is not "prevented" — it was only ever this big (CR 614.1).
			var cap: Dictionary = gate["entry"]
			var capped: int = int(cap["becomes"])
			log_line("%s's damage to %s is reduced to %d (%s)" % [
				source.data.card_name, p.player_name, capped,
				String(cap["desc"])])
			packet.amount = capped
			return -1
		&"reverse":
			# "The next time a source of your choice would deal damage to
			# you this turn, prevent that damage. You gain life equal to the
			# damage prevented" (Reverse Damage) — one shot, and only from
			# the source it named.
			var at := p.reverse_damage_sources.find(source.id)
			if at >= 0:
				p.reverse_damage_sources.remove_at(at)
			packet.prevent(amount)
			log_line("%s turns %d damage from %s into life" % [
				p.player_name, amount, source.data.card_name])
			adjust_life(packet.target.player_id, amount)
			return 0
		&"bodyguard", &"bodyguard_all":
			# "All damage unblocked creatures would deal to you is dealt to
			# this creature instead" (Veteran Bodyguard). The body is
			# re-read here rather than carried on the gate: a replacement
			# taken before this one may have killed it, and a replacement
			# that cannot be applied simply does not apply (CR 614.6).
			var guard := find_instance(_unblocked_redirect_of(p, gate))
			if guard == null or guard.zone != Mtg.Zone.BATTLEFIELD:
				return -1
			log_line("%s takes the blow for %s" % [
				guard.data.card_name, p.player_name])
			return _redirect_damage(packet, TargetRef.card(guard))
		&"artifact":
			# "All damage that would be dealt to you by artifacts is dealt
			# to this creature instead" (Martyrs of Korlis) — re-read for
			# the same reason (CR 614.6).
			var soak := find_instance(p.artifact_damage_redirect)
			if soak == null or soak.zone != Mtg.Zone.BATTLEFIELD:
				return -1
			log_line("%s's damage is redirected to %s" % [
				source.data.card_name, soak.data.card_name])
			return _redirect_damage(packet, TargetRef.card(soak))
		&"colour_shield":
			# Circle of Protection shields keyed on a COLOUR mask: one-shot,
			# and the shield eats the WHOLE damage event, like the original
			# CoP wording. No card in the 1997 pool writes this list — every
			# Circle names one source and lands in the predicate list below
			# (tests/unit/test_replacement_choice_2026_09_10.gd).
			for i in p.prevention_shields.size():
				if (p.prevention_shields[i] & damage_source_colors(source)) != 0:
					p.prevention_shields.remove_at(i)
					break
			packet.prevent(amount)
			log_line("%s's damage to %s is prevented (circle of protection)" % [
				source.data.card_name, p.player_name])
			return 0
		&"filter_shield":
			# Predicate shields (Circle of Protection: Artifacts, Scarecrow).
			# An "all_turn" shield is not consumed: Scarecrow buys the whole
			# turn against one KIND of source, not one packet.
			var entry: Dictionary = gate["entry"]
			if not bool(entry.get("all_turn", false)):
				for i in p.prevention_shield_filters.size():
					if is_same(p.prevention_shield_filters[i], entry):
						p.prevention_shield_filters.remove_at(i)
						break
			packet.prevent(amount)
			log_line("%s's damage to %s is prevented (circle of protection)" % [
				source.data.card_name, p.player_name])
			return 0
		&"static_shield":
			packet.prevent(amount)
			return 0
		&"pool":
			# Amount-based prevention (Healing Salve): eats damage point for
			# point. SIMPLIFIED (docs/ROADMAP.md), and only under the 1997
			# window: `Duel.hlp` lets the player SPREAD a pool across packets
			# by hand ("you may prevent the damage from three ..."); ours is
			# spent greedily on the packets in the order they land. Identical
			# with one packet, which is every case outside a prevention step.
			var soaked := packet.prevent(mini(p.damage_prevention, amount))
			_rec(p, &"damage_prevention")
			p.damage_prevention -= soaked
			log_line("%d damage to %s is prevented" % [soaked, p.player_name])
			return -1
	return -1


## Could ANY replacement or prevention touch a packet aimed at [param inst]?
## One cheap FIELD test per gate, in front of building a candidate list at
## all: a creature with none of these on it takes this branch, allocates
## nothing and asks nobody. That is every creature in every ordinary
## combat, and this branch is the combat-damage path — so the early-out is
## not an optimisation here, it is the reason CR 616.1 can be afforded at
## all (docs/ROADMAP.md carries the measured price).
func _has_creature_damage_gates(inst: CardInstance, source: CardInstance,
		packet: DamagePacket) -> bool:
	# The damage replacement suite first: a damage MODIFIER (Blind Fury) and
	# damage-into-counters (Lichenthrope) still apply to damage that can't
	# be prevented (CR 615.12) — `engine/damage_replacements.gd` sorts out
	# which of its entries may.
	if DAMAGE_FX.any(self):
		return true
	if inst.damage_unpreventable_this_turn or packet.unpreventable_to_creatures:
		return false  # Whippoorwill also forbids the redirects and Hydra's prevention
	if packet.local_prevention != null and packet.local_prevention.remaining > 0: return true
	if source.damage_all_redirect_to >= 0 and not packet.from_redirect:
		return true
	if inst.damage_eats_counters != "":
		return true
	if not packet.from_redirect:
		for taker in players:
			if taker.may_take_creature_damage:
				return true
	# Whippoorwill: "damage ... can't be prevented or dealt instead to
	# another permanent or player". Everything below is a prevention or a
	# redirection — protection included, since CR 702.16e makes protection
	# prevent the damage — so none of it is even a candidate.
	return (inst.cur_protection & damage_source_colors(source)) != 0 \
		or inst.cur_prevent_damage_from_creatures \
		or inst.damage_redirects > 0 \
		or inst.damage_point_redirects > 0 \
		or not inst.creature_damage_redirects.is_empty() \
		or inst.cur_prevent_all_damage_taken \
		or (packet.is_combat and inst.cur_prevent_combat_damage_taken) \
		or not inst.cur_damage_immunity.is_empty() \
		or inst.tracked_prevention.any(func(row: Dictionary) -> bool: return int(row.remaining) > 0) \
		or inst.prevention > 0


## Every replacement and prevention effect that would apply to [param packet]
## right now (CR 616.1) — [param inst]'s own, the one on the SOURCE, and the
## seat-level offer Blood of the Martyr makes — built in the order the fixed
## chain ran them before the choice existed. That order is therefore the
## default answer, and one candidate takes it with nobody asked anything.
##
## NO LABELS ARE BUILT HERE, and the reason is a measurement rather than a
## preference: this runs on the combat-damage path for every creature that
## has ANY gate on it, and formatting eleven prompt lines for a Wall under a
## Gaseous Form cost 10.7 microseconds a packet — more than the whole rest
## of `deal_damage`. [method _creature_damage_gate_label] builds one only
## when there is really a question to put, which is the rarest case of all.
## The structural pre-checks are the same reasoning one step further:
## whether a gate APPLIES is [method _creature_damage_gate_applies]'s
## business alone and it is asked about every candidate below before this
## returns, but there is no sense allocating a candidate for a redirect
## nobody booked.
func _creature_damage_gates(packet: DamagePacket, inst: CardInstance,
		source: CardInstance) -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	# The damage replacement suite (`engine/damage_replacements.gd`): what
	# helps the creature is offered early, what hurts it (a doubling,
	# Lichenthrope's counters) last — the default hint only, CR 616.1. Its
	# entries judge unpreventable damage themselves (CR 615.12).
	var fx_front: Array[Dictionary] = []
	var fx_late: Array[Dictionary] = []
	if DAMAGE_FX.any(self):
		DAMAGE_FX.collect(self, packet, fx_front, fx_late)
	if inst.damage_unpreventable_this_turn or packet.unpreventable_to_creatures:
		return fx_front + fx_late
	if packet.local_prevention != null and packet.local_prevention.remaining > 0:
		candidates.append({"kind": &"local_prevention"})
	if source.damage_all_redirect_to >= 0 and not packet.from_redirect:
		candidates.append({"kind": &"source_redirect"})
	if not packet.from_redirect:
		for taker in players:
			if taker.may_take_creature_damage:
				candidates.append({"kind": &"martyr", "pid": taker.id})
	candidates.append_array(fx_front)
	if inst.damage_eats_counters != "":
		candidates.append({"kind": &"counters"})
	if not inst.damage_unpreventable_this_turn:
		if inst.cur_protection != 0:
			candidates.append({"kind": &"protection"})
		if inst.cur_prevent_damage_from_creatures:
			candidates.append({"kind": &"istvan"})
		if inst.damage_redirects > 0 and inst.damage_redirect_to >= 0:
			candidates.append({"kind": &"monolith"})
		if inst.damage_point_redirects > 0 and inst.damage_point_redirect_to >= 0:
			candidates.append({"kind": &"incarnation"})
		for index in inst.creature_damage_redirects.size():
			candidates.append({"kind": &"creature_redirect", "index": index})
		if inst.cur_prevent_all_damage_taken:
			candidates.append({"kind": &"prevent_all"})
		if packet.is_combat and inst.cur_prevent_combat_damage_taken:
			candidates.append({"kind": &"prevent_combat"})
		for immunity in inst.cur_damage_immunity:
			candidates.append({"kind": &"immunity", "entry": immunity})
		if inst.prevention > 0:
			candidates.append({"kind": &"pool"})
		for row in inst.tracked_prevention:
			if int(row.remaining) > 0: candidates.append({"kind": &"tracked_pool", "receipt": int(row.id)})
	candidates.append_array(fx_late)
	var out: Array[Dictionary] = []
	for gate in candidates:
		if _creature_damage_gate_applies(packet, inst, gate):
			out.append(gate)
	return out


## The prompt line for [param gate], built ONLY when two or more of them
## apply and the controller really is being asked (see
## [method _creature_damage_gates] for why that matters).
func _creature_damage_gate_label(inst: CardInstance, source: CardInstance,
		gate: Dictionary) -> String:
	match StringName(gate["kind"]):
		&"local_prevention": return "Prevention paid for this damage"
		&"fx": return String(gate["entry"]["desc"])
		&"source_redirect":
			return "%s's damage goes to %s" % [source.data.card_name,
				players[source.damage_all_redirect_to].player_name]
		&"martyr":
			return "%s takes it instead" % players[int(gate["pid"])].player_name
		&"counters":
			return "%s sheds %s counters" % [
				inst.data.card_name, inst.damage_eats_counters]
		&"protection":
			return "%s's protection" % inst.data.card_name
		&"istvan":
			return "no creature damage to %s" % inst.data.card_name
		&"monolith":
			var soak_seat := inst.damage_redirect_to_for(source.id) \
				if source != null else inst.damage_redirect_to
			return "all of it to %s" % players[
				soak_seat if soak_seat >= 0 else inst.damage_redirect_to].player_name
		&"incarnation":
			if inst.damage_point_redirect_rows.size() > 1:
				var shares := PackedStringArray()
				for share in inst.damage_point_redirect_rows:
					shares.append("%d to %s" % [int(share["points"]),
						players[int(share["to"])].player_name])
				return "%d of it: %s" % [inst.damage_point_redirects, ", ".join(shares)]
			return "%d of it to %s" % [inst.damage_point_redirects,
				players[inst.damage_point_redirect_to].player_name]
		&"creature_redirect":
			var row: Dictionary = inst.creature_damage_redirects[int(gate.index)]
			var recipient := find_instance(int(row.destination))
			return "%d of it to %s" % [int(row.remaining), recipient.data.card_name if recipient != null else "the other creature"]
		&"prevent_all":
			return "all damage to %s is prevented" % inst.data.card_name
		&"prevent_combat":
			return "combat damage to %s is prevented" % inst.data.card_name
		&"immunity":
			return String(gate["entry"]["desc"])
		&"pool":
			return "%d prevented damage" % inst.prevention
		&"tracked_pool":
			var row := prevention_receipt(inst, int(gate.receipt))
			return "%s: prevent up to %d" % [String(row.get("desc", "Shield")), int(row.get("remaining", 0))]
	return ""


## Does [param gate] still apply to [param packet]? Asked when the list is
## built and again after every gate taken, because CR 616.1 is re-applied
## only to effects that are STILL "attempting to modify" the event — a
## metered gate can have spent its last counter or its last point, and a
## packet with nothing left is nobody's business.
##
## PURE: this asks, it never applies. A gate that answered by running would
## have modified the event before the question was put, which is the same
## trap [member CardData.draw_replacement_applies] was built to avoid
## (2026-09-10). Blood of the Martyr's "you MAY" is the one that had to be
## split to keep the promise: the OFFER is made in
## [method _apply_creature_damage_gate], and all this predicate reads is
## whether the seat is still offering.
func _creature_damage_gate_applies(packet: DamagePacket, inst: CardInstance,
		gate: Dictionary) -> bool:
	var source: CardInstance = packet.source
	var amount := packet.remaining()
	if StringName(gate["kind"]) == &"fx":
		# Judges unpreventable damage itself (CR 615.12): a modifier or the
		# counters replacement still applies to it.
		return inst.zone == Mtg.Zone.BATTLEFIELD \
			and DAMAGE_FX.applies(self, packet, gate["entry"])
	if source == null or amount <= 0 or inst.zone != Mtg.Zone.BATTLEFIELD \
			or inst.damage_unpreventable_this_turn or packet.unpreventable_to_creatures:
		return false
	match StringName(gate["kind"]):
		&"local_prevention": return packet.local_prevention != null and packet.local_prevention.remaining > 0
		&"source_redirect":
			return source.damage_all_redirect_to >= 0 and not packet.from_redirect
		&"martyr":
			return not packet.from_redirect \
				and players[int(gate["pid"])].may_take_creature_damage
		&"counters":
			var kind: String = inst.damage_eats_counters
			return kind != "" and int(inst.counters.get(kind, 0)) > 0
		&"protection":
			# CR 702.16e: protection from a colour PREVENTS the damage, so
			# it belongs on this list rather than above it.
			return (inst.cur_protection & damage_source_colors(source)) != 0
		&"istvan":
			# "Prevent all damage dealt to this creature by creatures"
			# (Uncle Istvan) — combat AND creature-sourced ability damage.
			return inst.cur_prevent_damage_from_creatures and source.is_creature()
		&"monolith":
			# "That damage is dealt to you instead" (Jade Monolith) — one
			# shot, and from the source the Monolith named when it has one
			# (Personal Incarnation names none: any source).
			return inst.damage_redirects > 0 and inst.damage_redirect_to >= 0 \
				and (inst.damage_redirect_sources.is_empty()
					or inst.damage_redirect_sources.has(source.id))
		&"incarnation":
			return inst.damage_point_redirects > 0 \
				and inst.damage_point_redirect_to >= 0
		&"creature_redirect":
			var index := int(gate.index)
			if index >= inst.creature_damage_redirects.size(): return false
			var row: Dictionary = inst.creature_damage_redirects[index]
			var recipient := find_instance(int(row.destination))
			return int(row.remaining) > 0 and recipient != null and recipient.zone == Mtg.Zone.BATTLEFIELD \
				and not recipient.phased_out and recipient.is_creature() and recipient.layer_timestamp == int(row.stamp) \
				and not packet.applied_creature_redirects.has("%d:%d:%d" % [inst.id, inst.layer_timestamp, index])
		&"prevent_all":
			return inst.cur_prevent_all_damage_taken
		&"prevent_combat":
			# Gaseous Form's "dealt to and dealt by" is COMBAT damage only,
			# which is why a Bolt still kills what it protects.
			return packet.is_combat and inst.cur_prevent_combat_damage_taken
		&"immunity":
			# Source-filtered immunities ("...by creatures it's blocking",
			# "...by artifact sources", "...by Deserts"); an entry marked
			# combat-only (Enchanted Being, Marble Priest) lets a pinger
			# through.
			var immunity: Dictionary = gate["entry"]
			if bool(immunity.get("combat", false)) and not packet.is_combat:
				return false
			if immunity.has("packet_filter"):
				return bool(immunity["packet_filter"].call(packet))
			return bool(immunity["filter"].call(self, source))
		&"pool":
			return inst.prevention > 0
		&"tracked_pool":
			return int(prevention_receipt(inst, int(gate.receipt)).get("remaining", 0)) > 0
	return false


## Apply ONE gate the creature's controller picked. Returns -1 when the
## event carries on with whatever is left of [param packet], or the amount
## ACTUALLY dealt when the gate ended it — a whole-event prevention, or a
## redirection that landed the damage somewhere else.
##
## A METERED REDIRECT is both at once: Personal Incarnation's points leave
## the event and the rest of it carries on down the remaining gates, so
## what the split-off packet dealt is written back onto [param gate] under
## `"elsewhere"` for the caller to add to its answer. The gate dictionaries
## are built fresh for every packet ([method _creature_damage_gates]), so
## nothing survives the event that produced it.
func _apply_creature_damage_gate(packet: DamagePacket, inst: CardInstance,
		gate: Dictionary) -> int:
	var source: CardInstance = packet.source
	var amount := packet.remaining()
	match StringName(gate["kind"]):
		&"local_prevention":
			_apply_local_prevention(packet)
			return -1
		&"fx":
			# The damage replacement suite (`engine/damage_replacements.gd`);
			# a METERED redirect writes what it landed elsewhere back onto
			# the gate, like Personal Incarnation's points.
			return DAMAGE_FX.apply(self, packet, gate)
		&"tracked_pool":
			var row := prevention_receipt(inst, int(gate.receipt))
			var stopped := packet.prevent(mini(int(row.get("remaining", 0)), amount))
			_rec(inst, &"tracked_prevention")
			row.remaining = int(row.remaining) - stopped
			row.prevented = int(row.prevented) + stopped
			log_line("%s prevents %d damage to %s" % [row.desc, stopped, inst.data.card_name])
			return -1
		&"source_redirect":
			# "All damage that would be dealt this turn by target sorcery
			# spell is dealt to that spell's controller instead"
			# (Reverberation) — a replacement on the SOURCE, ordered against
			# the victim's own effects like any other (CR 616.1).
			log_line("%s's damage is turned on %s" % [
				source.data.card_name,
				players[source.damage_all_redirect_to].player_name])
			return _redirect_damage(packet,
				TargetRef.player(source.damage_all_redirect_to))
		&"martyr":
			# "Until end of turn, if damage would be dealt to any creature,
			# you MAY have that damage dealt to you instead" (Blood of the
			# Martyr). The offer is really made, once per packet; a seat
			# that declines simply does not apply (CR 614.6) and the
			# candidate has already been taken off the list, so one event
			# never asks the same seat twice.
			var taker: int = int(gate["pid"])
			if not agents[taker].choose_yes_no(self, taker,
					"Take %d damage from %s in %s's place?" % [
						amount, source.data.card_name, inst.data.card_name],
					true):
				return -1
			return _redirect_damage(packet, TargetRef.player(taker))
		&"counters":
			# "For each 1 damage that would be dealt to this creature, if it
			# has a +1/+1 counter on it, remove a counter and prevent that 1
			# damage" (Rock Hydra) — METERED: a replacement that eats
			# counters point for point and lets the rest through.
			var kind: String = inst.damage_eats_counters
			var have: int = int(inst.counters.get(kind, 0))
			var eaten: int = mini(have, amount)
			if eaten <= 0:
				return -1
			_rec(inst, &"counters")
			if have - eaten <= 0:
				inst.counters.erase(kind)
			else:
				inst.counters[kind] = have - eaten
			packet.prevent(eaten)
			_counter_removal_event(inst, kind, eaten)
			log_line("%s sheds %d %s counter(s) and prevents %d damage" % [
				inst.data.card_name, eaten, kind, eaten])
			recalculate()
			return -1
		&"protection":
			packet.prevent(amount)
			log_line("%s's damage to %s is prevented (protection)" % [
				source.data.card_name, inst.data.card_name])
			return 0
		&"istvan":
			packet.prevent(amount)
			log_line("%s's damage to %s is prevented (creature damage)" % [
				source.data.card_name, inst.data.card_name])
			return 0
		&"monolith":
			if undo_log != null:
				_rec(inst, &"damage_redirects")
				_rec(inst, &"damage_redirect_to")
				_rec(inst, &"damage_redirect_sources")
				_rec(inst, &"damage_redirect_tos")
			# The seat THIS booking named (review 2026-11-21): two players'
			# Monoliths on one creature each send their own source's damage
			# to their own controller.
			var soak := inst.take_damage_redirect(source.id)
			if soak < 0:
				return -1
			log_line("%s's damage is redirected to %s" % [
				inst.data.card_name, players[soak].player_name])
			return _redirect_damage(packet, TargetRef.player(soak))
		&"incarnation":
			# "The next 1 damage that would be dealt to this creature this
			# turn is dealt to its owner instead" (Personal Incarnation) —
			# METERED: each booked point moves ONE point and the rest of the
			# event carries on. `Duel.hlp`: *"owner may redirect any amount
			# of damage from it to himself or herself."*
			gate["elsewhere"] = _divert_damage_points(packet, inst)
			return -1
		&"creature_redirect":
			gate["elsewhere"] = _divert_to_creature(packet, inst, int(gate.index))
			return -1
		&"prevent_all":
			packet.prevent(amount)
			log_line("all damage to %s is prevented" % inst.data.card_name)
			return 0
		&"prevent_combat":
			packet.prevent(amount)
			log_line("combat damage to %s is prevented" % inst.data.card_name)
			return 0
		&"immunity":
			var immunity: Dictionary = gate["entry"]
			packet.prevent(amount)
			log_line("damage to %s from %s is prevented (%s)" % [
				inst.data.card_name, source.data.card_name, immunity["desc"]])
			return 0
		&"pool":
			# Amount-based prevention (Healing Salve, Samite Healer, Rock
			# Hydra's own {R}) — METERED: point for point, and the rest of
			# the event carries on down the remaining gates.
			var soaked := packet.prevent(mini(inst.prevention, amount))
			_rec(inst, &"prevention")
			inst.prevention -= soaked
			log_line("%d damage to %s is prevented" % [
				soaked, inst.data.card_name])
			return -1
	return -1


## The tail of [method _land_damage_impl]'s creature branch: the damage
## itself, once every gate CR 616.1 ordered has had its say. Returns what
## was marked on [param inst].
##
## It used to be the OTHER HALF OF THE CHAIN as well — a whole-damage
## prevention, Gaseous Form, the source-filtered immunities and the
## prevention pool lived here, which is what "the gates span two methods"
## meant in the 2026-09-11 note and why they could not be ordered against
## the four above them. They are gates in [method _creature_damage_gates]
## now and this function only marks.
func _mark_creature_damage(packet: DamagePacket, inst: CardInstance) -> int:
	var source: CardInstance = packet.source
	var amount := packet.remaining()
	if amount <= 0:
		return 0
	if undo_log != null:
		_rec(inst, &"damage")
		_rec(inst, &"damaged_by_this_turn")
		_rec(inst, &"damage_from_this_turn")
		_rec(self, &"damage_dealt_this_turn")
	inst.damage += amount
	damage_dealt_this_turn[source.id] = \
		int(damage_dealt_this_turn.get(source.id, 0)) + amount
	if not inst.damaged_by_this_turn.has(source.id):
		inst.damaged_by_this_turn.append(source.id)
	inst.damage_from_this_turn[source.id] = \
		int(inst.damage_from_this_turn.get(source.id, 0)) + amount
	_rec(inst, &"damage_origins_this_turn")
	inst.damage_origins_this_turn["%d:%d" % [source.id, packet.source_timestamp]] = true
	# MARKED damage per SOURCE (Ogre Enforcer: "unless lethal damage dealt by
	# a single source is marked on it") — wiped with the marked damage itself.
	_rec(inst, &"marked_damage_by_source")
	var marker := "%d:%d" % [source.id, packet.source_timestamp]
	inst.marked_damage_by_source[marker] = \
		int(inst.marked_damage_by_source.get(marker, 0)) + amount
	log_line("%s deals %d damage to %s (%d marked)" % [
		source.data.card_name, amount, inst.data.card_name, inst.damage],
		source, "damage")
	# "Whenever this creature deals damage to a creature this turn, ..."
	# (Runesword) — fired while the victim is still on the battlefield.
	for watcher in damage_watchers.duplicate():
		if int(watcher["source_id"]) == source.id and int(watcher.get("source_stamp", packet.source_timestamp)) == packet.source_timestamp:
			watcher["callback"].call(self, source, inst, amount)
	# "Whenever that creature is dealt damage this turn, you gain that
	# much life" (Glyph of Life) — a floating watch, not a permanent's
	# trigger, so it survives the Glyph itself being long gone.
	for watch in life_on_damage_watchers.duplicate():
		if int(watch["instance_id"]) != inst.id \
				or int(watch.get("stamp", inst.layer_timestamp)) != inst.layer_timestamp:
			continue
		if bool(watch["attackers_only"]) and not combat.attackers.has(source.id):
			continue
		adjust_life(int(watch["controller"]), amount)
	dispatch_event(Mtg.EventType.DAMAGE_DEALT,
		{"source": source, "amount": amount, "to_instance": inst,
		"packet": packet})
	_note_damage_received(packet, amount, inst, -1)
	_note_damage_dealt(packet, amount, inst, -1)
	check_state_based_actions()
	return amount


## The VICTIM side of the damage just marked (CR 120.3): "whenever ~ is
## dealt damage" triggers ONCE per damage event, for the total — and every
## packet of a combat damage step, whatever its source, is ONE event
## (CR 510.2; the Boros Reckoner ruling). Inside a
## [method begin_simultaneous] bracket the packet joins its victim's row
## of [member _damage_received_batch] and [method _flush_damage_received]
## announces the sum when the bracket's damage has landed; outside one the
## packet is the whole event and is announced at once. Until the Mirage
## bug pass (0.50.11) those listeners heard DAMAGE_DEALT, one per source:
## a Craw Wurm blocked by two bears made Binding Agony trigger twice.
func _note_damage_received(packet: DamagePacket, amount: int,
		to_instance: CardInstance, to_player: int) -> void:
	if amount <= 0:
		return
	if _defer_depth <= 0:
		var data := {"amount": amount, "sources": [packet.source],
			"packets": [packet], "is_combat": packet.is_combat}
		if to_instance != null:
			data["to_instance"] = to_instance
		else:
			data["to_player"] = to_player
		dispatch_event(Mtg.EventType.WAS_DEALT_DAMAGE, data)
		return
	_rec(self, &"_damage_received_batch")
	for row in _damage_received_batch:
		var same := false
		if to_instance != null:
			same = row.get("to_instance") == to_instance \
				and int(row.get("stamp", -1)) == to_instance.layer_timestamp
		else:
			same = not row.has("to_instance") and int(row.get("to_player", -1)) == to_player
		if not same:
			continue
		row["amount"] = int(row["amount"]) + amount
		if not (row["sources"] as Array).has(packet.source):
			(row["sources"] as Array).append(packet.source)
		(row["packets"] as Array).append(packet)
		row["is_combat"] = bool(row["is_combat"]) or packet.is_combat
		return
	var fresh := {"amount": amount, "sources": [packet.source],
		"packets": [packet], "is_combat": packet.is_combat}
	if to_instance != null:
		fresh["to_instance"] = to_instance
		fresh["stamp"] = to_instance.layer_timestamp
	else:
		fresh["to_player"] = to_player
	_damage_received_batch.append(fresh)


## Announce every victim row the open bracket collected — one
## WAS_DEALT_DAMAGE each, in the order the victims were first hit — and
## empty the batch. Called as a bracket's damage has all landed and BEFORE
## its state-based actions, so a creature that took lethal damage is still
## on the battlefield to be heard (its Aura's trigger, Fungusaur's own).
func _flush_damage_received() -> void:
	if _damage_received_batch.is_empty():
		return
	var rows := _damage_received_batch
	_rec(self, &"_damage_received_batch")
	_damage_received_batch = []
	for row in rows:
		var data := {"amount": int(row["amount"]), "sources": row["sources"],
			"packets": row["packets"], "is_combat": bool(row["is_combat"])}
		if row.has("to_instance"):
			var victim: CardInstance = row["to_instance"]
			if victim == null or victim.layer_timestamp != int(row["stamp"]):
				continue   # not the object that was dealt the damage (CR 400.7)
			data["to_instance"] = victim
		else:
			data["to_player"] = int(row["to_player"])
		dispatch_event(Mtg.EventType.WAS_DEALT_DAMAGE, data)


## The SOURCE side of the damage just marked — [method _note_damage_received]'s
## mirror (the bug campaign c12, h3-8). "Whenever ~ deals damage" triggers
## ONCE per damage event, for the total it dealt (CR 603.2c; a combat
## damage step is one event, CR 510.2), and the 1997 El-Hajjâj gathers
## every damage card and resolves one trigger (`creatures.c`,
## `card_el_hajjaj`). Those cards heard DAMAGE_DEALT, one per packet: a
## Spirit Link on a Craw Wurm blocked by two bears put two triggers on the
## stack. Inside a [method begin_simultaneous] bracket the packet joins its
## source's row of [member _damage_dealt_batch] and
## [method _flush_damage_dealt] announces the sum; outside one the packet
## is the whole event. DAMAGE_DEALT itself stays per packet.
func _note_damage_dealt(packet: DamagePacket, amount: int,
		to_instance: CardInstance, to_player: int) -> void:
	if amount <= 0 or packet.source == null:
		return
	if _defer_depth <= 0:
		dispatch_event(Mtg.EventType.SOURCE_DEALT_DAMAGE, {"source": packet.source,
			"amount": amount, "packets": [packet],
			"to_instances": [to_instance] if to_instance != null else [],
			"to_players": [to_player] if to_instance == null else [],
			"is_combat": packet.is_combat})
		return
	_rec(self, &"_damage_dealt_batch")
	for row in _damage_dealt_batch:
		if row["source"] != packet.source or int(row["stamp"]) != packet.source_timestamp:
			continue
		row["amount"] = int(row["amount"]) + amount
		(row["packets"] as Array).append(packet)
		if to_instance != null:
			if not (row["to_instances"] as Array).has(to_instance):
				(row["to_instances"] as Array).append(to_instance)
		elif not (row["to_players"] as Array).has(to_player):
			(row["to_players"] as Array).append(to_player)
		row["is_combat"] = bool(row["is_combat"]) or packet.is_combat
		return
	_damage_dealt_batch.append({"source": packet.source, "stamp": packet.source_timestamp,
		"amount": amount, "packets": [packet],
		"to_instances": [to_instance] if to_instance != null else [],
		"to_players": [to_player] if to_instance == null else [],
		"is_combat": packet.is_combat})


## Announce every source row the open bracket collected — one
## SOURCE_DEALT_DAMAGE each, in the order the sources first dealt damage —
## and empty the batch. Called beside [method _flush_damage_received]: as
## the bracket's damage has all landed, before its state-based actions.
func _flush_damage_dealt() -> void:
	if _damage_dealt_batch.is_empty():
		return
	var rows := _damage_dealt_batch
	_rec(self, &"_damage_dealt_batch")
	_damage_dealt_batch = []
	for row in rows:
		dispatch_event(Mtg.EventType.SOURCE_DEALT_DAMAGE, {"source": row["source"],
			"amount": int(row["amount"]), "packets": row["packets"],
			"to_instances": row["to_instances"], "to_players": row["to_players"],
			"is_combat": bool(row["is_combat"])})


func book_tracked_prevention(inst: CardInstance, amount: int, desc: String) -> int:
	_rec(self, &"_next_prevention_receipt")
	_rec(inst, &"tracked_prevention")
	var id := _next_prevention_receipt
	_next_prevention_receipt += 1
	inst.tracked_prevention.append({"id": id, "remaining": amount, "prevented": 0, "collected": false, "desc": desc})
	return id


## A redirect names the recipient's current incarnation, not a physical
## card that might later leave and return. It is not a prevention shield.
func book_creature_redirect(inst: CardInstance, recipient: CardInstance, amount: int) -> void:
	if inst == null or recipient == null or amount <= 0: return
	if inst.zone != Mtg.Zone.BATTLEFIELD or recipient.zone != Mtg.Zone.BATTLEFIELD: return
	_rec(inst, &"creature_damage_redirects")
	inst.creature_damage_redirects.append({"destination": recipient.id, "stamp": recipient.layer_timestamp, "remaining": amount})
	_emit_state()


func _divert_to_creature(packet: DamagePacket, inst: CardInstance, index: int) -> int:
	var row: Dictionary = inst.creature_damage_redirects[index]
	var recipient := find_instance(int(row.destination))
	var moved := packet.divert(int(row.remaining))
	if moved <= 0: return 0
	_rec(inst, &"creature_damage_redirects")
	row.remaining = int(row.remaining) - moved
	packet.applied_creature_redirects.append("%d:%d:%d" % [inst.id, inst.layer_timestamp, index])
	var split := _plan_damage(packet.source, TargetRef.card(recipient), moved,
		packet.is_combat, true, packet.unpreventable_to_creatures)
	if split == null: return 0
	split.source_was_spell = packet.source_was_spell
	split.source_timestamp = packet.source_timestamp
	split.source_controller = packet.source_controller   # h3-6: the same damage
	split.local_prevention = packet.local_prevention
	split.applied_creature_redirects = packet.applied_creature_redirects.duplicate()
	log_line("%d damage to %s is dealt to %s instead" % [moved, inst.data.card_name, recipient.data.card_name])
	if _damage_window_armed():
		split.after_landing = packet.after_landing.duplicate()
		if _queue_damage(split): return 0
	return _land_damage(split)

func prevention_receipt(inst: CardInstance, id: int) -> Dictionary:
	for row in inst.tracked_prevention:
		if int(row.id) == id: return row
	return {}


## Public face of [method _redirect_damage], for the cards whose printed
## replacement redirects damage themselves (Nova Pentacle, Shimian Night
## Stalker, Reverberation). Returns what the redirected packet dealt.
func redirect_damage(packet: DamagePacket, to: TargetRef) -> int:
	return _redirect_damage(packet, to)


## METERED redirection to ANY victim — "the next 1 damage that would be
## dealt to this creature this turn is dealt to any target instead"
## (Zhalfirin Crusader): split [param n] points of [param packet] off into
## a NEW packet aimed at [param to] and land it (or, with the 1997 window
## armed, queue it for the second damage-prevention step). The rest of the
## original event carries on. Returns what the split-off packet dealt (0
## while it waits). The generalisation of [method _divert_damage_points]
## (its owner only) and [method _divert_to_creature] (a creature only).
func _split_damage(packet: DamagePacket, to: TargetRef, n: int) -> int:
	# Onto a creature that is gone or phased out the split can't happen: the
	# points stay in the event (CR 614.6, 702.26b).
	if to != null and not to.is_player and not is_present(find_instance(to.instance_id)):
		return 0
	var moved := packet.divert(n)
	if moved <= 0 or to == null:
		return 0
	var split := _plan_damage(packet.source, to, moved, packet.is_combat, true,
		packet.unpreventable_to_creatures)
	if split == null:
		return 0
	split.source_was_spell = packet.source_was_spell
	split.source_timestamp = packet.source_timestamp
	split.source_controller = packet.source_controller   # h3-6: the same damage
	split.local_prevention = packet.local_prevention
	split.applied_creature_redirects = packet.applied_creature_redirects.duplicate()
	if _damage_window_armed():
		split.after_landing = packet.after_landing.duplicate()
		if _queue_damage(split):
			return 0
	return _land_damage(split)


# ------------------------------- THE DAMAGE REPLACEMENT SUITE (Pack 8) --
# The public face of `engine/damage_replacements.gd` — read its class note
# for the spec, the event rule and the CR 616.1 ordering.

## Register a damage replacement or prevention effect created by a
## resolving spell or ability (CR 614, 615). [param spec] is the
## dictionary `engine/damage_replacements.gd` documents. Returns the
## effect's id, or -1 when the spec cannot describe an effect (an unknown
## kind, a redirect with nowhere to go). Journaled.
func add_damage_effect(spec: Dictionary) -> int:
	var e := DAMAGE_FX.normalize(self, spec)
	if e.is_empty():
		return -1
	_rec(self, &"damage_effects")
	_rec(self, &"_next_damage_effect_id")
	e["id"] = _next_damage_effect_id
	_next_damage_effect_id += 1
	damage_effects.append(e)
	_emit_state()
	return int(e["id"])


## End a damage effect early (its source's "until ..." ended). Journaled.
func remove_damage_effect(id: int) -> void:
	for i in damage_effects.size():
		if int(damage_effects[i].get("id", -1)) == id:
			_rec(self, &"damage_effects")
			damage_effects.remove_at(i)
			_emit_state()
			return


## The live entry of effect [param id], or `{}` once it is gone (used up,
## expired or removed). Read-only by contract.
func damage_effect(id: int) -> Dictionary:
	for e in damage_effects:
		if int(e.get("id", -1)) == id:
			return e
	return {}


## A STATIC damage replacement — "If a spell would deal damage to a
## permanent or player, it deals that much damage minus 1 ... instead"
## (Benevolent Unicorn), "If damage would be dealt to this creature, put
## that many -1/-1 counters on it instead" (Lichenthrope). Call it from a
## [StaticAbility]'s apply: the list is rebuilt from scratch by every
## recalculation, so the effect lasts exactly as long as its source is on
## the battlefield with its abilities (CR 611.3a), and is never journaled.
## Same spec as [method add_damage_effect]; durations do not apply.
func add_static_damage_effect(source: CardInstance, spec: Dictionary) -> void:
	var e := DAMAGE_FX.normalize(self, spec)
	if e.is_empty() or source == null:
		return
	var ordinal := 0
	var prefix := "%d:%d:" % [source.id, source.layer_timestamp]
	for live in static_damage_effects:
		if String(live.get("static_key", "")).begins_with(prefix):
			ordinal += 1
	e["static_key"] = prefix + str(ordinal)
	e["one_shot"] = false
	e["points"] = 0
	e["lasts"] = &"static"
	if e["card"] == "":
		e["card"] = source.data.card_name
	if int(e["controller"]) < 0:
		e["controller"] = source.controller_id
	static_damage_effects.append(e)


## "A source of your choice" (CR 609.7a) — [param pid] names one of
## [method damage_sources] (narrowed by [param accept], ranked for
## [param threatened] so the default is the one about to deal damage).
## [param threatened] is a [TargetRef], an Array of them (ranked by the
## worst threat to any — "you and/or creatures you control"), or null for
## [param pid] and every creature they control (Reflect Damage's "would
## deal damage" to anyone: what the chooser cares about is their own side).
## Null when there is nothing to name: a choice with nothing to choose does
## nothing (CR 608.2), which is why these effects are cast in RESPONSE.
func choose_damage_source(pid: int, prompt: String, accept := Callable(),
		threatened: Variant = null) -> CardInstance:
	var victims: Array = []
	if threatened is TargetRef:
		victims = [threatened]
	elif threatened is Array:
		victims = threatened
	else:
		victims = [TargetRef.player(pid)]
		for inst in players[pid].battlefield:
			if inst.is_creature():
				victims.append(TargetRef.card(inst))
	var choices := damage_sources(accept)
	if choices.is_empty():
		return null
	var scored: Array = []
	for inst in choices:
		var best := -1
		for victim in victims:
			best = maxi(best, _threat_score(inst, victim))
		scored.append([best, inst])
	scored.sort_custom(func(a: Array, b: Array) -> bool:
		if a[0] != b[0]:
			return a[0] > b[0]
		return (a[1] as CardInstance).id < (b[1] as CardInstance).id)
	choices.clear()
	for pair in scored:
		choices.append(pair[1])
	var named := agents[pid].choose_card(self, pid, choices, prompt, false, false, true)
	if named == null or not choices.has(named):
		named = choices[0]
	return named


## "The next time [param source] would deal damage to [param victims]
## this turn, prevent that damage" — ONE shield, used up by ONE damage
## event however many of the victims it touches (CR 615.8). [param victims]
## is an Array of [TargetRef] / [CardInstance]; [param creatures_of] >= 0
## also covers every creature that player controls when the damage would be
## dealt ("you and/or creatures you control", Shadowbane). [param then] is
## the rider, `func(game, packet, prevented: int)` (CR 615.5). Circle of
## Despair, Honorable Passage, Kithkin Armor, Shadowbane.
func shield_next_damage(controller: int, card_name: String,
		source: CardInstance, victims: Array, creatures_of := -1,
		then := Callable()) -> int:
	var spec := {"kind": DAMAGE_FX.KIND_PREVENT, "one_shot": true,
		"controller": controller, "card": card_name, "source": source,
		"victims": victims, "creatures_of": creatures_of,
		"desc": "%s (%s)" % [card_name, source.data.card_name if source != null else "?"]}
	if then.is_valid():
		spec["then"] = then
	return add_damage_effect(spec)


## "The next time [param source] would deal damage this turn, that damage
## is dealt to that source's controller instead" (Reflect Damage) — every
## victim, one event.
func reflect_next_damage(controller: int, card_name: String,
		source: CardInstance) -> int:
	return add_damage_effect({"kind": DAMAGE_FX.KIND_REDIRECT, "one_shot": true,
		"to_source_controller": true, "controller": controller,
		"card": card_name, "source": source,
		"desc": "%s (%s)" % [card_name, source.data.card_name if source != null else "?"]})


## "The next time [param source] would deal damage this turn, it deals
## double that damage instead" (Desperate Gambit's win: [param factor] 2)
## — every victim, one event. [param delta] adds after the factor.
func modify_next_damage(controller: int, card_name: String,
		source: CardInstance, factor := 2, delta := 0) -> int:
	return add_damage_effect({"kind": DAMAGE_FX.KIND_MODIFY, "one_shot": true,
		"factor": factor, "delta": delta, "controller": controller,
		"card": card_name, "source": source,
		"desc": "%s (%s)" % [card_name, source.data.card_name if source != null else "?"]})


## "The next [param points] damage that would be dealt to [param victim]
## this turn is dealt to [param to] instead" (Zhalfirin Crusader: 1 point,
## any target). Metered: each point moves one point of a later event and
## the rest of that event carries on. Nothing is booked when [param to]
## names nothing.
func redirect_next_damage_points(controller: int, card_name: String,
		victim: CardInstance, points: int, to: TargetRef) -> int:
	if victim == null or points <= 0 or to == null:
		return -1
	return add_damage_effect({"kind": DAMAGE_FX.KIND_REDIRECT, "points": points,
		"to": to, "victims": [victim], "controller": controller,
		"card": card_name,
		"desc": "%s: the next %d damage to %s goes elsewhere" % [card_name, points,
			victim.data.card_name]})


## "Prevent the next [param points] damage that would be dealt to
## [param victim] (a [TargetRef] or [CardInstance]) by [param source] this
## turn" — a metered shield keyed to one source (Torrent of Lava's granted
## ability). [param source] null = any source.
func prevent_next_damage_points(controller: int, card_name: String,
		victim: Variant, points: int, source: CardInstance = null) -> int:
	if points <= 0:
		return -1
	var spec := {"kind": DAMAGE_FX.KIND_PREVENT, "points": points,
		"victims": [victim], "controller": controller, "card": card_name,
		"desc": "%s: prevent the next %d damage" % [card_name, points]}
	if source != null:
		spec["source"] = source
	return add_damage_effect(spec)


## THE DAMAGE PREDICTION — what [param amount] damage from [param source]
## to [param target] would ACTUALLY do right now, through every
## replacement, prevention and redirection on the table and the
## state-based actions after it. Runs the live engine under the search
## journal and puts everything back (the same mechanism as
## [method forecast_damage]); the heuristic DecisionAgent answers any
## question on the way, so nothing is asked and no seat's memory is read.
## [param as_spell]: 1 = the source deals it as a spell (Benevolent
## Unicorn), 0 = not, -1 = judge from the source (on the stack, or an
## instant/sorcery not on the battlefield).
##
## Returns `{"dealt": damage that landed on the target (life lost for a
## player, damage marked for a creature), "prevented": int, "elsewhere":
## damage that landed somewhere else instead, "dies": the target creature
## is gone or holds lethal damage afterwards, "toughness": its toughness
## afterwards (counters included), "life": the target player's life
## afterwards}`. Public information only: every effect it consults is on
## the table — pass the asking seat as [param viewer] so a face-down object
## it does not control is predicted as the 2/2 it shows (the AI must; -1 is
## the referee's full knowledge).
func predict_damage(source: CardInstance, target: TargetRef, amount: int,
		is_combat := false, as_spell := -1, viewer := -1) -> Dictionary:
	var result := {"dealt": 0, "prevented": 0, "elsewhere": 0, "dies": false,
		"toughness": 0, "life": 0}
	if source == null or target == null or target.is_damage or target.is_ability:
		return result
	var victim: CardInstance = null
	if not target.is_player:
		victim = find_instance(target.instance_id)
		if victim == null or victim.zone != Mtg.Zone.BATTLEFIELD:
			return result
		result["toughness"] = victim.cur_toughness
	else:
		result["life"] = players[target.player_id].life
	# FAIR INFORMATION (CONTRIBUTING.md rule 8): dealing damage turns a
	# face-down source or victim face up, and the live run would then read
	# its hidden face. A [param viewer] who does not control such an object
	# gets the public answer instead — the 2/2 it shows, no gates.
	if viewer >= 0 and ((source.face_down and source.controller_id != viewer)
			or (victim != null and victim.face_down and victim.controller_id != viewer)):
		result["dealt"] = maxi(amount, 0)
		if victim != null:
			result["dies"] = victim.damage + amount >= victim.cur_toughness
		else:
			result["life"] = int(result["life"]) - maxi(amount, 0)
		return result
	var nested := undo_log != null
	var mark := make_mark()
	_rec_turn()
	_rec(self, &"agents")
	agents = [DecisionAgent.new(), DecisionAgent.new()]
	var life_before: Array[int] = [players[0].life, players[1].life]
	var marked_before := victim.damage if victim != null else 0
	var taken_before := players[target.player_id].damage_taken_this_turn if victim == null else 0
	var packet := _plan_damage(source, target, amount, is_combat)
	if packet != null:
		if as_spell == 1 or (as_spell < 0 and (source.zone == Mtg.Zone.STACK
				or (source.zone != Mtg.Zone.BATTLEFIELD
					and source.is_type(Mtg.CardType.INSTANT | Mtg.CardType.SORCERY)))):
			packet.source_was_spell = true
		elif as_spell == 0:
			packet.source_was_spell = false
		begin_simultaneous()
		var total := _land_damage(packet)
		if victim != null:
			var landed := victim.damage - marked_before \
				if victim.zone == Mtg.Zone.BATTLEFIELD else 0
			result["dealt"] = maxi(landed, 0)
			result["toughness"] = victim.cur_toughness
		else:
			result["dealt"] = maxi(life_before[target.player_id] - players[target.player_id].life, 0)
		result["prevented"] = packet.prevented
		# Damage a life floor kept from costing life still landed on the
		# player (h6-1, [method damage_life_loss]) — it went nowhere else.
		var on_target := int(result["dealt"]) if victim != null else maxi(int(result["dealt"]),
			players[target.player_id].damage_taken_this_turn - taken_before)
		result["elsewhere"] = maxi(total - on_target, 0)
		end_simultaneous()
	if victim != null:
		result["dies"] = victim.zone != Mtg.Zone.BATTLEFIELD \
			or victim.cur_toughness <= 0 \
			or (not victim.cur_indestructible and victim.regeneration_shields <= 0
				and victim.damage >= victim.cur_toughness and not lethal_damage_spared(victim))
	else:
		result["life"] = players[target.player_id].life
	unmake_to(mark)
	if not nested:
		end_search()
	return result


## "This creature can't be destroyed by lethal damage unless lethal damage
## dealt by a SINGLE source is marked on it" (Ogre Enforcer, CR 704.5g as
## the card modifies it): true when [param inst] holds lethal damage in all
## but no one source's share of it is lethal by itself. Read by the
## lethal-damage state-based action and by [method predict_damage].
func lethal_damage_spared(inst: CardInstance) -> bool:
	if not inst.cur_lethal_needs_single_source or inst.cur_abilities_silenced:
		return false
	for key in inst.marked_damage_by_source:
		if int(inst.marked_damage_by_source[key]) >= inst.cur_toughness:
			return false
	return true


## [param pid]'s upkeep begins: every damage replacement that lasted "until
## your next upkeep" ends (CR 611.2b) — the registry's (`"lasts": &"upkeep"`)
## and the seat-level [member MtgPlayer.damage_replacements] entries that
## carry `"until_upkeep_of"` (Soul Echo's echo counters).
func _expire_damage_effects_upkeep_of(pid: int) -> void:
	DAMAGE_FX.expire_upkeep_of(self, pid)
	for p in players:
		var kept: Array[Dictionary] = []
		for row in p.damage_replacements:
			if int(row.get("until_upkeep_of", -1)) != pid:
				kept.append(row)
		if kept.size() != p.damage_replacements.size():
			_rec(p, &"damage_replacements")
			p.damage_replacements = kept


## "The next 1 damage that would be dealt to this creature this turn is
## dealt to its owner instead" (Personal Incarnation): book [param n]
## points of metered redirection on [param inst] toward seat [param to].
## Each point moves ONE point of one later damage event; the rest of that
## event lands on the creature. Cleared at cleanup and when the card
## leaves the battlefield.
func add_point_redirect(inst: CardInstance, to: int, n := 1) -> void:
	if not is_present(inst) or n <= 0 \
			or to < 0 or to >= players.size():
		return
	if undo_log != null:
		_rec(inst, &"damage_point_redirect_to")
		_rec(inst, &"damage_point_redirects")
		_rec(inst, &"damage_point_redirect_rows")
	_adopt_loose_point_redirects(inst)
	# One row per destination, oldest first (review 2026-11-21): a second
	# seat's booking no longer takes the first seat's points with it.
	var rows := inst.damage_point_redirect_rows
	if not rows.is_empty() and int(rows[-1]["to"]) == to:
		rows[-1]["points"] = int(rows[-1]["points"]) + n
	else:
		rows.append({"to": to, "points": n})
	inst.damage_point_redirects += n
	inst.damage_point_redirect_to = int(rows[0]["to"])
	var booked := 0
	for row in rows:
		if int(row["to"]) == to:
			booked += int(row["points"])
	log_line("the next %d damage to %s will be dealt to %s instead" % [
		booked, inst.data.card_name, players[to].player_name])


## Points written straight onto [member CardInstance.damage_point_redirects]
## without a row (a position, an older caller) become the oldest row, so
## the rows always add up to the pool.
func _adopt_loose_point_redirects(inst: CardInstance) -> void:
	var in_rows := 0
	for row in inst.damage_point_redirect_rows:
		in_rows += int(row["points"])
	var loose := inst.damage_point_redirects - in_rows
	if loose > 0 and inst.damage_point_redirect_to >= 0:
		inst.damage_point_redirect_rows.push_front(
			{"to": inst.damage_point_redirect_to, "points": loose})


## The metered half of redirection: take as many of [param inst]'s
## booked points as [param packet] has left, split that many off into a
## NEW packet aimed at the booked seat, and either land it now or — with
## the 1997 window armed — queue it for `Duel.hlp`'s "second
## damage-prevention step". Returns what the split-off packet dealt (0
## when it is still waiting). The original packet keeps its
## [member DamagePacket.after_landing] callbacks and its caller's answer
## includes what landed here; a QUEUED split carries a copy of them so
## "you gain life equal to the damage dealt this way" still counts the
## moved point when that step ends — the two parts add up, never double.
func _divert_damage_points(packet: DamagePacket, inst: CardInstance) -> int:
	if undo_log != null:
		_rec(inst, &"damage_point_redirects")
		_rec(inst, &"damage_point_redirect_to")
		_rec(inst, &"damage_point_redirect_rows")
	_adopt_loose_point_redirects(inst)
	# Oldest booking first, each to its own seat (review 2026-11-21).
	var dealt := 0
	while packet.remaining() > 0 and not inst.damage_point_redirect_rows.is_empty():
		var row: Dictionary = inst.damage_point_redirect_rows[0]
		var before := inst.damage_point_redirects
		dealt += _divert_points_to(packet, inst, int(row["to"]), int(row["points"]))
		var took := before - inst.damage_point_redirects
		if took <= 0:
			break
		# The landing may have swept the creature away, pool and all.
		if inst.damage_point_redirect_rows.is_empty() \
				or not is_same(inst.damage_point_redirect_rows[0], row):
			break
		if took >= int(row["points"]):
			inst.damage_point_redirect_rows.remove_at(0)
		else:
			row["points"] = int(row["points"]) - took
	inst.damage_point_redirect_to = -1 if inst.damage_point_redirect_rows.is_empty() \
		else int(inst.damage_point_redirect_rows[0]["to"])
	return dealt


## One destination's share of [method _divert_damage_points]: up to
## [param points] of [param packet] go to seat [param to].
func _divert_points_to(packet: DamagePacket, inst: CardInstance, to: int,
		points: int) -> int:
	var moved := packet.divert(points)
	if moved <= 0:
		return 0
	inst.damage_point_redirects -= moved
	log_line("%d of %s's damage to %s is dealt to %s instead" % [
		moved, packet.source.data.card_name, inst.data.card_name,
		players[to].player_name])
	var split := _plan_damage(packet.source, TargetRef.player(to), moved,
		packet.is_combat, true, packet.unpreventable_to_creatures)
	if split == null:
		return 0
	split.source_was_spell = packet.source_was_spell
	split.source_timestamp = packet.source_timestamp
	split.source_controller = packet.source_controller   # h3-6: the same damage
	split.local_prevention = packet.local_prevention
	split.applied_creature_redirects = packet.applied_creature_redirects.duplicate()
	if _damage_window_armed():
		split.after_landing = packet.after_landing.duplicate()
		if _queue_damage(split):
			return 0
	return _land_damage(split)


## REDIRECTION (Veteran Bodyguard, Martyrs of Korlis, Jade Monolith): the
## damage does not land here, it lands somewhere else, as a NEW packet with
## the same source and amount. CR 614 makes redirection a replacement, so
## the original packet never becomes damage at all — which is why this
## returns what the new packet dealt and not what the old one was worth.
## -1 — the gates' "the event carries on" — when [param to] names a creature
## that is gone or PHASED OUT: a replacement that can't do what it says
## doesn't apply (CR 614.6), so the damage goes where it was going instead
## of vanishing (702.26b).
func _redirect_damage(packet: DamagePacket, to: TargetRef) -> int:
	if to != null and not to.is_player and not is_present(find_instance(to.instance_id)):
		return -1
	var moved := _plan_damage(packet.source, to, packet.remaining(),
		packet.is_combat, true, packet.unpreventable_to_creatures)
	if moved == null:
		return 0
	moved.source_was_spell = packet.source_was_spell
	moved.source_timestamp = packet.source_timestamp
	moved.source_controller = packet.source_controller   # h3-6: the same damage
	moved.local_prevention = packet.local_prevention
	moved.applied_creature_redirects = packet.applied_creature_redirects.duplicate()
	# The waiting caller follows the damage: it is the same damage.
	moved.after_landing = packet.after_landing
	packet.after_landing = []
	if _queue_damage(moved):
		# `Duel.hlp`, Veteran Bodyguard: *"if a Bodyguard does redirect
		# damage, this causes a SECOND damage-prevention step that follows
		# the current one."* The redirected packet lands in THAT one.
		return 0
	return _land_damage(moved)


# ------------------------------------ THE DAMAGE-PREVENTION WINDOW (§6.8) --
#
# `Duel.hlp`, topic **Damage Dealing**: *"Once damage dealing has begun, no
# player can use fast effects until combat has ended. However, any damage
# dealing step during which damage is dealt is followed by a damage
# prevention step, during which both players can use effects that prevent
# and redirect damage. also, creatures killed or destroyed during combat
# can be regenerated."* And topic **Combat**: *"During damage dealing,
# players may use only damage prevention fast effects — those that
# prevent, heal, or redirect damage. ... No other kind of fast effects or
# spells are permitted."*
#
# It is TWO windows, because topic **Regeneration** says regeneration is
# not a prevention effect: *"You can use regeneration ONLY at the time
# when a creature is about to go to the graveyard."* So: damage is
# planned into [member damage_pending] instead of landing; the prevention
# window opens; when it closes every packet lands AT ONCE (the Circle of
# Protection ruling: *"This effect is applied to damage at the end of the
# damage prevention step, before any effects triggered by the damage take
# place"*); a redirect makes a SECOND prevention window; and then the
# regeneration window opens over whatever still holds lethal damage,
# with state-based actions still deferred so nothing has died yet.
#
# THE WHOLE THING IS A FORK (`RulesOptions.damage_prevention_window`,
# default OFF). Modern Magic has no such step at all — prevention is a
# replacement effect applied automatically, which is what our eight
# prevention gates already are. It is ALSO opt-in per seat
# ([method DecisionAgent.wants_damage_prevention_window]), so an AI-only
# duel and every headless test never pause even with the fork on.

## True while the DAMAGE PREVENTION step is open. Its own hold-open flag,
## shaped like [member awaiting_damage_assignment] — but the opposite kind
## of gate: every other hold-open flag is a blanket DENY, and this one is a
## restricted ALLOW (see [method _damage_window_refusal]).
## `@PROMPT_CHECKFEPHASE[0]` (`UIStrings.txt:1026`) is the original's name
## for it: `Damage prevention`.
var awaiting_damage_prevention := false

## True while the REGENERATION step is open — the moment `Duel.hlp` says a
## creature is "about to go to the graveyard".
## `@PROMPT_CHECKFEPHASE[11]` (`UIStrings.txt:1037`): `Use Regeneration
## Effects`.
var awaiting_regeneration := false

## The creatures the open regeneration window is about: instance ids
## holding lethal damage that nothing has swept yet.
var regeneration_candidates: Array[int] = []


## The waiting packet with [param id], or null once it has landed (or if
## it was never in a window at all). The mirror of [method find_instance],
## and what makes "the damage you aimed at is gone" detectable — a Circle
## targeting a packet that has already landed simply fizzles.
func find_packet(id: int) -> DamagePacket:
	for packet in damage_pending:
		if packet.id == id:
			return packet
	return null


## "A source of your choice" (CR 609.7): every object a player may name
## as a source of damage right now — each permanent on either side, each
## spell on the stack, and the source of each ability on the stack wherever
## that card now is (the objects on the stack refer to; the command zone
## does not exist here). Classic pending damage also retains
## its source after that spell resolves or permanent leaves play.
## [param accept] narrows it
## (`func(source: CardInstance) -> bool` — "a red source", "an artifact
## source"); a source need not be able to deal damage to be chosen.
## Ranked by [method rank_damage_sources] for [param threatened] when it
## is given, so the first entry is the one about to deal damage.
func damage_sources(accept: Callable = Callable(),
		threatened: TargetRef = null) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for inst in all_battlefield():
		if not accept.is_valid() or bool(accept.call(inst)):
			out.append(inst)
	for item in stack:
		if item.card != null and item.card.zone == Mtg.Zone.STACK \
				and not out.has(item.card):
			if not accept.is_valid() or bool(accept.call(item.card)):
				out.append(item.card)
	# CR 609.7a: also "any object referred to by an object on the stack ...
	# even if that object is no longer in the zone it used to be in" — the
	# source of an ability waiting there, sacrificed to pay for it (Mogg
	# Fanatic) or killed in response (a Prodigal Sorcerer). It is read as
	# it last existed ([method source_colors]); campaign 2026-10-12, b3-3.
	for item in stack:
		if item.kind != Mtg.StackKind.SPELL and item.card != null \
				and not out.has(item.card):
			if not accept.is_valid() or bool(accept.call(item.card)):
				out.append(item.card)
	for packet in damage_pending:
		if packet.source != null and not out.has(packet.source):
			if not accept.is_valid() or bool(accept.call(packet.source)):
				out.append(packet.source)
	if threatened != null:
		out = rank_damage_sources(out, threatened)
	return out


## [param sources] ordered by how likely each is to be the NEXT to deal
## damage to [param victim] — the hint of every "source of your choice"
## question (the Circles of Protection, Reverse Damage, Jade Monolith,
## Nova Pentacle): damage already waiting for this victim in a classic
## window (largest remaining packet first), then a spell or ability on the
## stack aimed at the victim (topmost first), then a creature in combat
## (an unblocked attacker for a player, a blocker or blocked attacker for
## a creature; the biggest first), then the other side's creatures by
## power, then the other side's other permanents, then the chooser's own.
func rank_damage_sources(sources: Array[CardInstance],
		victim: TargetRef) -> Array[CardInstance]:
	var scored: Array = []
	for inst in sources:
		scored.append([_threat_score(inst, victim), inst])
	scored.sort_custom(func(a: Array, b: Array) -> bool:
		if a[0] != b[0]:
			return a[0] > b[0]
		return (a[1] as CardInstance).id < (b[1] as CardInstance).id)
	var out: Array[CardInstance] = []
	for pair in scored:
		out.append(pair[1])
	return out


## Keep every legal choice available to the human, but do not recommend
## spending a second Reverse Damage on a source already covered this turn.
func reverse_damage_choices(pid: int) -> Array[CardInstance]:
	var choices := damage_sources(Callable(), TargetRef.player(pid))
	var uncovered: Array[CardInstance] = []
	var covered: Array[CardInstance] = []
	for source in choices:
		if players[pid].reverse_damage_sources.has(source.id): covered.append(source)
		else: uncovered.append(source)
	uncovered.append_array(covered)
	return uncovered


## Public, presentation-only descriptions. No Callables, hidden identities
## or engine ids cross the LAN boundary; remote projections override this.
func player_damage_effects(pid: int) -> Array[String]:
	var p := players[pid]
	var raw: Array[String] = []
	for source_id in p.reverse_damage_sources:
		raw.append("Reverse Damage — %s: prevent the next hit and gain that much life; this turn" % _public_damage_source_name(source_id))
	if p.damage_prevention > 0:
		raw.append("Prevent the next %d damage; this turn" % p.damage_prevention)
	for mask in p.prevention_shields:
		var colors: Array[String] = []
		for color in Mtg.COLOR_NAMES:
			if (int(mask) & int(color)) != 0: colors.append(Mtg.COLOR_NAMES[color])
		raw.append("Prevent the next hit from a %s source; this turn" % "/".join(colors))
	for row in p.prevention_shield_filters:
		var description := String(row.get("desc", "Damage prevention"))
		if row.has("chosen_source"):
			description = description.get_slice(" (", 0) + " — " + _public_damage_source_name(int(row.chosen_source))
		raw.append(description + (": prevent all matching damage; this turn" if row.get("all_turn", false) else ": prevent the next matching hit; this turn"))
	for row in p.damage_replacements:
		var description := String(row.get("desc", "Damage replacement"))
		if row.has("chosen_source"): description += " — " + _public_damage_source_name(int(row.chosen_source))
		var action := String(row.get("display_effect", "replace damage"))
		if row.has("redirect_target"): action = "redirect damage to " + _public_damage_source_name(int(row.redirect_target))
		raw.append(description + ": " + action + ("; all matching hits this turn" if row.get("all_turn", false) else "; next matching hit this turn"))
	for row in p.static_prevention_shields:
		raw.append(String(row.get("desc", "Damage prevention")) + "; while active")
	raw.append_array(DAMAGE_FX.describe_for_player(self, pid))   # Pack 8 E5
	if combat_damage_prevented: raw.append("Prevent all combat damage; this turn")
	if p.all_damage_redirect >= 0:
		raw.append("Damage from unblocked creatures goes to %s; while active" % \
			_public_damage_source_name(p.all_damage_redirect))
	if p.combat_damage_redirect >= 0:
		raw.append("Unblocked combat damage goes to %s; while active" % \
			_public_damage_source_name(p.combat_damage_redirect))
	if p.artifact_damage_redirect >= 0:
		raw.append("Artifact damage goes to %s; while active" % _public_damage_source_name(p.artifact_damage_redirect))
	for packet in damage_pending:
		if packet.target != null and packet.target.is_player and packet.target.player_id == pid:
			for row in packet.retroactive_heals:
				var action := "gain twice the damage that reaches you"
				if int(row.multiplier) == 1:
					action = "regain actual damage; deal that much to " + _public_damage_source_name(int(row.recipient))
				raw.append("%s — %s: %s; this prevention window" % [
					"Reverse Polarity" if int(row.multiplier) == 2 else "Simulacrum", _public_damage_source_name(packet.source_id()), action])
	var counts := {}
	for line in raw: counts[line] = int(counts.get(line, 0)) + 1
	var out: Array[String] = []
	for line in counts:
		if out.size() == 63:
			out.append("Additional damage effects are active.")
			break
		out.append(("%d × " % int(counts[line]) if int(counts[line]) > 1 else "") + String(line))
	return out


func _public_damage_source_name(id: int) -> String:
	var source := find_instance(id)
	if source == null: return "the chosen source"
	if source.face_down: return "a face-down card"
	if source.zone not in [Mtg.Zone.BATTLEFIELD, Mtg.Zone.GRAVEYARD, Mtg.Zone.STACK, Mtg.Zone.EXILE]:
		return "the chosen source"
	return source.data.card_name


func _threat_score(inst: CardInstance, victim: TargetRef) -> int:
	var pending := 0
	for packet in damage_pending:
		if packet.source == inst and packet.target != null \
				and packet.target.same_object(victim):
			pending = maxi(pending, packet.remaining())
	if pending > 0:
		return 20000 + mini(pending, 9999)
	var whose := victim.player_id if victim.is_player else -1
	var victim_inst: CardInstance = null
	if not victim.is_player:
		victim_inst = find_instance(victim.instance_id)
		if victim_inst != null:
			whose = victim_inst.controller_id
	# On the stack, aimed at the victim: a spell, or an ability of this
	# source. The top of the stack resolves first.
	for i in range(stack.size() - 1, -1, -1):
		var item := stack[i]
		if item.card != inst:
			continue
		for ref in item.targets:
			if ref.same_object(victim):
				return 10000 + i
	# In combat with the victim.
	if inst.is_creature() and combat != null:
		if victim.is_player:
			if combat.attackers.has(inst.id) and inst.controller_id != whose \
					and not combat.was_blocked(combat.band_of(inst.id)):
				return 5000 + inst.cur_power
		elif victim_inst != null:
			if combat.is_blocking(inst.id, victim_inst.id) \
					or combat.is_blocking(victim_inst.id, inst.id):
				return 5000 + inst.cur_power
	if inst.controller_id == whose:
		return 0
	if inst.is_creature():
		return 1000 + inst.cur_power
	return 100


## Is a damage-prevention window possible at all right now? Both gates
## must say yes: the RULES FORK, and at least one seat that asked to be
## given the window. The second gate is what keeps `tests/cards/` and the
## Deck Lab untouched — without it every one of the 78 damage call sites
## would become a suspension point.
func _damage_window_armed() -> bool:
	if not rules.damage_prevention_window or game_over:
		return false
	for agent in agents:
		if agent.wants_damage_prevention_window():
			return true
	return false


## Put [param packet] in the window's queue instead of landing it, merging
## it into an existing packet with the same source and victim. Returns
## false when no window is armed, which is when [method deal_damage] lands
## the damage on the spot exactly as it always did.
##
## The merge is the Manabarbs ruling: *"damage ... during a damage
## prevention step is added to an existing Manabarbs damage packet (if
## there is one), so a single use of the CoP would target and prevent all
## of that damage."*
func _queue_damage(packet: DamagePacket) -> bool:
	if not _damage_window_armed():
		return false
	for existing in damage_pending:
		# A packet somebody is WAITING on ("you gain life equal to the
		# damage dealt this way") never merges: the answer has to stay its
		# own answer.
		if existing.matches(packet) and existing.after_landing.is_empty() \
				and packet.after_landing.is_empty():
			if undo_log != null: undo_log.record_object(existing)   # w4-5
			existing.absorb(packet)
			return true
	_rec(self, &"damage_pending")   # campaign fix-engine w4-5: journaled
	damage_pending.append(packet)
	return true


## Open the prevention window if there is damage waiting and anyone could
## do something about it. Called from [method _open_priority], which is
## every moment a player would receive priority — the same moment CR 704.3
## checks state-based actions, and the moment `Duel.hlp` puts the step.
##
## AUTO-SKIP when no seat COULD hold a prevention effect — judged on PUBLIC
## information only ([method _window_publicly_possible], campaign
## fix-engine w4-3): the window's ONLY legal action is a prevention effect,
## so a window nobody could act in can only be passed. Until the campaign
## this read the HANDS, and whether the step appeared told a seat with
## nothing to use that the other held a Healing Salve. Each seat now passes
## the step on its own information (the AI at once; the duel screen
## auto-passes a human with nothing usable).
##
## THE FLOOR (w4-2): the stack height as the step opens. Both players
## passing in the step resolves only what was cast IN it (a prevention
## effect); with nothing above the floor they end the step — an older
## spell (a Giant Growth cast before the Bolt) waits until after it.
func _maybe_open_damage_window() -> bool:
	if awaiting_damage_prevention or awaiting_regeneration:
		return false
	if damage_pending.is_empty() or not _damage_window_armed():
		return false
	if not _window_publicly_possible(true):
		_land_pending_damage()
		return awaiting_regeneration
	_rec(self, &"awaiting_damage_prevention")
	_rec(self, &"_damage_window_floor")
	awaiting_damage_prevention = true
	_damage_window_floor = stack.size()
	log_line("Damage prevention")   # @PROMPT_CHECKFEPHASE[0]
	return true


## The original's own verb for leaving the window: `@PROMPT_ENDHEALING` =
## `end damage prevention` (`promptsX1.txt:1`). Identical to passing
## priority inside the window — it is the same round — and named
## separately because the 1997 button was.
func end_damage_prevention(pid: int) -> String:
	if not awaiting_damage_prevention and not awaiting_regeneration:
		return "no damage prevention step is open"
	return pass_priority(pid)


## What the open window is waiting for, for the UI:
## `{kind, prompt, packets, creatures}`. `kind` is `"prevention"` or
## `"regeneration"`; `prompt` is the original's own word for the step.
## Empty when no window is open.
func damage_prevention_request() -> Dictionary:
	if awaiting_damage_prevention:
		return {
			"kind": "prevention",
			"prompt": "Damage prevention",       # @PROMPT_CHECKFEPHASE[0]
			"packets": damage_pending.duplicate(),
			"creatures": [],
		}
	if awaiting_regeneration:
		var doomed: Array[CardInstance] = []
		for id in regeneration_candidates:
			var inst := find_instance(id)
			if inst != null:
				doomed.append(inst)
		return {
			"kind": "regeneration",
			"prompt": "Use Regeneration Effects",  # @PROMPT_CHECKFEPHASE[11]
			"packets": [],
			"creatures": doomed,
		}
	return {}


## Close whichever window is open. The prevention window lands its damage;
## the regeneration window releases the deferred state-based actions, which
## is when the creatures nobody saved finally die.
func _close_damage_window() -> void:
	# Campaign fix-engine w4-5: every write journaled, so a search that
	# explored a step's end puts it back.
	if awaiting_regeneration:
		_rec(self, &"awaiting_regeneration")
		_rec(self, &"regeneration_candidates")
		_rec(self, &"_defer_depth")
		_rec(self, &"_defer_state_based_actions")
		awaiting_regeneration = false
		regeneration_candidates.clear()
		_finish_damage_deaths()   # closes the bracket _land_pending_damage left open
		return
	_rec(self, &"awaiting_damage_prevention")
	awaiting_damage_prevention = false
	_land_pending_damage()


## Every waiting packet lands AT ONCE. The Circle of Protection ruling is
## explicit that this is the moment: *"This effect is applied to damage at
## the END of the damage prevention step, before any effects triggered by
## the damage take place."* Bracketed as SIMULTANEOUS so two lethal blows
## are still simultaneous (CR 510.4 / 104.4b) — and so nothing dies before
## the regeneration window, which is why the bracket is left OPEN across it.
func _land_pending_damage() -> void:
	# Campaign fix-engine w4-5: the waiting packets and the simultaneous
	# bracket (left OPEN across a regeneration step) are journaled.
	_rec(self, &"damage_pending")
	_rec(self, &"_defer_depth")
	_rec(self, &"_defer_state_based_actions")
	var packets := damage_pending.duplicate()
	damage_pending.clear()
	begin_simultaneous()
	for packet in packets:
		_land_damage(packet)
	# The victims hear the damage now, as it lands — not after the
	# regeneration window the bracket may stay open across (CR 510.2).
	_flush_damage_received()
	_flush_damage_dealt()   # and one "deals damage" event per source (h3-8)
	# A REDIRECT during landing queues a fresh packet — `Duel.hlp`'s
	# Veteran Bodyguard ruling calls that "a second damage-prevention step
	# that follows the current one".
	if not damage_pending.is_empty():
		_finish_damage_deaths()
		return
	if _open_regeneration_window():
		# The step is a priority round of its own, and it starts with the
		# ACTIVE player, as every other priority round does — not with
		# whoever happened to pass the prevention step last (campaign
		# fix-engine: the prevention step now opens on public information,
		# so the two steps follow each other far more often).
		_rec(self, &"priority_player")
		_rec(self, &"_passes")
		priority_player = active_player
		_passes = 0
		_emit_state()
		return
	_finish_damage_deaths()


## Close the bracket the landed damage was dealt in — the creatures nobody
## saved die now — and open priority. A human seat's creature with
## regeneration shields that differ holds this moment on "Which
## regeneration shield?" first ([RegenerationHold], as
## [method _finish_combat_damage] does for the modern damage step);
## answer_choice comes back here.
func _finish_damage_deaths() -> void:
	var shielded := RegenerationHold.names(self)
	if not shielded.is_empty():
		_begin_cost_choices()
		if RegenerationHold.hold(self, end_simultaneous, {"kind": "damage_deaths"}):
			return
	end_simultaneous()
	RegenerationHold.settle(self, shielded)
	_open_priority()


## BACKSTOP: a damage packet must never survive the turn that made it.
## Every real path lands one at the next priority (the window opens and
## closes in [method _open_priority]), but an ordinary cleanup grants no
## priority (CR 514.3a gives it only when a state-based action or a trigger
## happens there — [method _cleanup_triggers]) and its damage wipe would
## otherwise erase a packet's victim's marked damage before the packet
## ever landed. Lands whatever is still
## waiting, redirects included, without opening a window over it — there
## is nobody left to answer one.
func _flush_stranded_damage() -> void:
	var guard := 0
	while not damage_pending.is_empty() and guard < 16:
		guard += 1
		var stranded := damage_pending.duplicate()
		damage_pending.clear()
		begin_simultaneous()
		for packet in stranded:
			_land_damage(packet)
		end_simultaneous()


## The SECOND window: `Duel.hlp`, topic **Regeneration** — *"You can use
## regeneration only at the time when a creature is about to go to the
## graveyard."* State-based actions are still deferred when this opens, so
## the doomed creatures are still on the battlefield and their controller
## can still pay.
##
## Auto-skips when nobody COULD hold a regeneration effect, for the same
## reason the prevention window does: it is the window's only legal action
## — judged on public information only, and with the same stack FLOOR
## (campaign fix-engine w4-3, w4-2; see [method _maybe_open_damage_window]).
func _open_regeneration_window() -> bool:
	if not _damage_window_armed():
		return false
	var doomed := _creatures_about_to_die()
	if doomed.is_empty():
		return false
	if not _window_publicly_possible(false):
		return false
	_rec(self, &"regeneration_candidates")
	_rec(self, &"awaiting_regeneration")
	_rec(self, &"_damage_window_floor")
	regeneration_candidates = doomed
	awaiting_regeneration = true
	_damage_window_floor = stack.size()
	log_line("Use Regeneration Effects")   # @PROMPT_CHECKFEPHASE[11]
	return true


## Who is holding lethal damage right now and could still be saved. Zero
## toughness is NOT here: CR 704.5f is not destruction and regeneration
## cannot answer it, which is also `Duel.hlp`'s **Toughness** ruling
## ("There is no damage prevention step when toughness is lowered").
func _creatures_about_to_die() -> Array[int]:
	var out: Array[int] = []
	for inst in all_battlefield():
		if not inst.is_creature() or inst.cur_indestructible:
			continue
		if inst.regeneration_banned_this_turn:
			continue
		if inst.cur_toughness > 0 and inst.damage >= inst.cur_toughness:
			out.append(inst.id)
	return out


## Does [param pid] hold anything they could legally use in the window —
## a spell in hand or an activated ability on the battlefield whose every
## effect is of the right family? [param prevention] picks which window.
## THE SEAT'S OWN QUESTION (it reads [param pid]'s hand): for that seat's
## agent or screen deciding to pass an open step at once — never for
## whether the step opens, which [method _window_publicly_possible] decides
## on public information (campaign fix-engine w4-3).
## Affordability is deliberately NOT checked: a player may tap lands
## during the step (a mana source "is neither a spell nor an effect",
## manual p.95).
func _has_window_effect(pid: int, prevention: bool) -> bool:
	for inst in players[pid].hand:
		if inst.is_land():
			continue
		if inst.data.is_modal():
			for m in inst.data.modes:
				if _effects_fit_window(m["effects"], prevention):
					return true
		elif _effects_fit_window(inst.data.spell_effects, prevention):
			return true
	for inst in players[pid].battlefield:
		for ability in inst.cur_activated_abilities:
			if _effects_fit_window(ability.effects, prevention):
				return true
	# Guardian Angel's "pay {1}: prevent 1 more" is a prevention effect the
	# seat holds without a card for it — `@GUARDIAN_EFFECT` ("Select a
	# damage card.") is the 1997 window asking for exactly this.
	if prevention and not players[pid].paid_prevention.is_empty():
		return true
	return false


## Are these effects all of the window's family, and are there any? An
## empty list is not a prevention effect — `Duel.hlp` is a whitelist, not
## a blacklist: *"No other kind of fast effects or spells are permitted."*
func _effects_fit_window(effects: Array, prevention: bool) -> bool:
	if effects.is_empty():
		return false
	for e in effects:
		if prevention:
			if not e.is_damage_prevention:
				return false
		elif not e.is_regeneration:
			return false
	return true


## THE RESTRICTED ALLOW. Every other hold-open flag in this engine is a
## blanket DENY in [method _act_precheck]; this window is the opposite
## shape, and this is the one refusal it adds. `Duel.hlp`, topic
## **Combat**, supplies the sentence.
func _damage_window_refusal(effects: Array) -> String:
	if awaiting_regeneration:
		if not _effects_fit_window(effects, false):
			return "only regeneration effects may be used now"
		return ""
	if awaiting_damage_prevention:
		if not _effects_fit_window(effects, true):
			return "no other kind of fast effects or spells are permitted " \
				+ "during damage prevention"
		return ""
	return ""


## Remove up to [param count] poison counters and return the actual number.
func remove_poison(pid: int, count: int) -> int:
	var removed := mini(maxi(count, 0), players[pid].poison)
	if removed == 0: return 0
	_rec(players[pid], &"poison")
	players[pid].poison -= removed
	log_line("%s loses %d poison counter(s)" % [players[pid].player_name, removed])
	_emit_state()
	return removed


## Give poison counters; ten kills as a state-based action (CR 704.5c).
func add_poison(pid: int, count := 1) -> void:
	if count <= 0:
		return
	_rec(players[pid], &"poison")
	players[pid].poison += count
	log_line("%s gets %d poison counter(s) (%d total)" % [
		players[pid].player_name, count, players[pid].poison])
	check_state_based_actions()
	_emit_state()


## Move a card from OUTSIDE THE GAME into [param pid]'s hand (Ring of
## Ma'rûf). The zone is empty in a plain duel; the adventure layer fills it
## with the player's collection.
func take_from_outside_the_game(inst: CardInstance, pid: int) -> void:
	if inst == null or not players[pid].outside_the_game.has(inst):
		return
	if undo_log != null:
		_rec(players[pid], &"outside_the_game")
		_rec(players[pid], &"hand")
		_rec(players[pid], &"deck_names")
		_rec(inst, &"zone")
	players[pid].outside_the_game.erase(inst)
	inst.zone = Mtg.Zone.HAND
	players[pid].hand.append(inst)
	# Announced, so from here on it is a name the opponent may say.
	players[pid].deck_names.append(inst.data.card_name)
	log_line("%s comes in from outside the game" % inst.data.card_name)
	_emit_state()


## A NEW CARD of [param card_name] into [param pid]'s hand, from outside
## the game: Ring of Ma'rûf the 1997 way, which may fetch any card of the
## original game's list ([method CardRegistry.original_names]). Registered
## like any card, owned by [param pid], and written into the seat's
## decklist, as [method take_from_outside_the_game] does. Returns the
## card, or null for a name the registry does not know.
func put_new_card_into_hand(pid: int, card_name: String) -> CardInstance:
	var data := _known_card(card_name)
	if data == null or pid < 0 or pid >= players.size():
		return null
	var p := players[pid]
	if undo_log != null:
		_rec(self, &"_next_instance_id")
		_rec(self, &"_instances")
		_rec(p, &"hand")
		_rec(p, &"deck_names")
	var inst := CardInstance.new(data, _next_instance_id, pid)
	_next_instance_id += 1
	_instances[inst.id] = inst
	inst.zone = Mtg.Zone.HAND
	p.hand.append(inst)
	p.deck_names.append(data.card_name)
	log_line("%s comes in from outside the game" % data.card_name)
	_emit_state()
	return inst


## Player [param pid] draws [param count] cards. Drawing from an empty
## library loses the game (CR 120.3).
func draw_cards(pid: int, count: int) -> void:
	var p := players[pid]
	var drawn := 0
	var ran_out := false
	for _i in count:
		# CR 614: a draw can be REPLACED before it happens (Island
		# Sanctuary, Chains of Mephistopheles, Aladdin's Lamp). A replaced
		# draw is not a draw at all — no card moves, no CARD_DRAWN event,
		# and an empty library does not kill anybody.
		if _replace_draw(pid):
			continue
		if p.library.is_empty():
			# The cards already drawn are still announced, and announced
			# first (the bug campaign c12, h3-19): this returned here, so a
			# draw of 2 from a library of 1 logged no "draws a card" and
			# sent no state for the card that did move.
			ran_out = true
			break
		if undo_log != null:
			_rec(p, &"library")
			_rec(p, &"hand")
			_rec(p, &"drawn_this_turn")
		_library_top_moved(p)
		var inst: CardInstance = p.library.pop_back()
		if undo_log != null:
			_rec(inst, &"zone")
		inst.zone = Mtg.Zone.HAND
		p.hand.append(inst)
		# "Cards drawn this turn" — Sylvan Library asks which ones, not how
		# many, so the cards themselves are kept. Cleared at cleanup.
		p.drawn_this_turn.append(inst)
		# `instance` rides along so a listener can name the card that was
		# just drawn. The 1997 Showcase does exactly that — `Duel.hlp`,
		# topic **Showcase**: *"Cards drawn into your hand are displayed
		# when you draw them."* (docs/duel-todo.md §2.14). No rules code
		# reads it; triggers still key off `player`.
		dispatch_event(Mtg.EventType.CARD_DRAWN,
			{"player": pid, "instance": inst})
		drawn += 1
	# The log names the draw and not the card: the log window is read at
	# the table, and the opponent's hand is theirs to know.
	if drawn == 1:
		log_line("%s draws a card" % p.player_name, null, "draw", pid)
	elif drawn > 1:
		log_line("%s draws %d cards" % [p.player_name, drawn], null, "draw", pid)
	if ran_out:
		log_line("%s tries to draw from an empty library" % p.player_name)
		# A STATE-BASED loss (CR 704.5b), not an immediate one: noted
		# here and judged with life and poison in the same pass, so a
		# Wheel of Fortune that empties BOTH libraries is a draw (CR
		# 104.4a) rather than a win for whichever seat drew second (bug
		# pass 2026-10-03). The check below acts at once outside a
		# resolution (the draw step) and at its end inside one.
		if not _empty_library_draws.has(pid):
			_rec(self, &"_empty_library_draws")
			_empty_library_draws = _empty_library_draws.duplicate()
			_empty_library_draws.append(pid)
		check_state_based_actions()
	_emit_state()


# ------------------------------------------- DRAW REPLACEMENTS (CR 614) --
#
# "If you would draw a card, instead ..." is a replacement effect, and this
# is the one place every draw in the engine passes through, so it is the one
# place they are applied. Two kinds, deliberately kept apart:
#
# - STATIC ones live on a battlefield permanent (`CardData.draw_replacement`)
#   and apply for as long as it is there — Island Sanctuary, Chains of
#   Mephistopheles.
# - ONE-SHOT ones are registered by a resolving effect
#   ([method replace_next_draw]) and are consumed by the first draw they
#   catch — "the NEXT time you would draw a card this turn" (Aladdin's Lamp).
#   They expire at cleanup.
#
# CR 614.5 — a replacement effect is applied at most once to a given event —
# is what [member _draw_replacements_running] enforces: while a card's own
# replacement is running, its own "then draw a card" cannot be caught by it
# again, which is exactly Chains of Mephistopheles' printed behaviour.
#
# CR 616.1 — WHEN MORE THAN ONE APPLIES, THE AFFECTED PLAYER CHOOSES which
# one to apply first, and the rule is then applied again to what is left.
# The drawing player is the affected player for every draw, so the question
# goes to them. Building the candidate list needs a PURE "would you apply?"
# from each static ([member CardData.draw_replacement_applies]), because a
# replacement that answered by running would have asked its own question
# first. A one-shot is a candidate as soon as its seat matches.
#
# The pool CAN see this, which is what closed the ledger row on 2026-09-10:
# with a Howling Mine out, the extra card in your own draw step is caught by
# BOTH Chains of Mephistopheles (which exempts only the first draw of your
# draw step) and Island Sanctuary (which offers to skip any draw in it).
# Ours ran Chains first on battlefield timestamp: you discarded a card AND
# — because Chains' own "they draw a card" is a new event that Island
# Sanctuary then caught — got nothing back. Choosing the Sanctuary keeps
# the card in hand.

## One-shot draw replacements waiting to catch a draw. Each entry is
## {"player": int, "callback": Callable(game, pid, ctx)}.
var _one_shot_draws: Array[Dictionary] = []

## Source ids whose draw replacement is running right now (CR 614.5).
var _draw_replacements_running: Array[int] = []


## Register a ONE-SHOT draw replacement for [param pid] — "the next time
## you would draw a card this turn, instead ...". [param callback] is
## [code]func(game: MtgGame, pid: int, ctx: Dictionary)[/code] and is
## responsible for whatever happens instead (including drawing, if the card
## says so). Consumed by the first draw it catches; dropped at cleanup.
## [param desc] is what the entry is called when CR 616.1 puts the choice
## between two applicable replacements to the drawing seat.
func replace_next_draw(pid: int, callback: Callable, desc := "") -> void:
	_one_shot_draws.append({"player": pid, "callback": callback, "desc": desc})


## Would-be draw number [param pid] is on within the current step, plus the
## context a replacement needs to decide. Returns true when the draw was
## replaced and must not happen.
func _replace_draw(pid: int) -> bool:
	var p := players[pid]
	_rec(p, &"draws_this_step")
	p.draws_this_step += 1
	var ctx := {
		"player": pid,
		# "during your draw step" (Island Sanctuary) / "in each of their
		# draw steps" (Chains of Mephistopheles).
		"in_draw_step": current_step() == Mtg.Step.DRAW and active_player == pid,
		"draw_number": p.draws_this_step,
	}
	# THE CANDIDATES (CR 616.1). One-shots first in the list and statics in
	# battlefield timestamp order after them — which is the order the engine
	# used to apply them in, and so is the order a single candidate still
	# takes with nobody asked anything.
	var candidates: Array[Dictionary] = []
	for entry in _one_shot_draws:
		if int(entry["player"]) == pid:
			candidates.append({"one_shot": entry})
	all_battlefield()   # refreshes the index below if it is stale
	for inst in _battlefield_draw_replacements:
		if _draw_replacements_running.has(inst.id):
			continue   # CR 614.5 — once per event
		if inst.cur_abilities_silenced:
			continue   # it lost the ability (a humbled Abundance made a creature)
		if not bool(inst.data.draw_replacement_applies.call(self, inst, pid, ctx)):
			continue
		candidates.append({"static": inst})
	# CR 616.1 again for each survivor: a candidate that declines its own
	# "you may" (Island Sanctuary) has still been applied and cannot apply
	# twice (CR 614.5), so the rule is re-applied to the rest.
	while not candidates.is_empty():
		var pick := 0
		if candidates.size() > 1:
			var labels: Array[String] = []
			for c in candidates:
				labels.append(_draw_replacement_label(c))
			pick = maxi(0, agents[pid].choose_option(self, pid, labels,
				"Which replacement applies to your draw first?", 0, false, true))
		var chosen: Dictionary = candidates[pick]
		candidates.remove_at(pick)
		if chosen.has("one_shot"):
			var entry: Dictionary = chosen["one_shot"]
			_one_shot_draws.erase(entry)
			entry["callback"].call(self, pid, ctx)
			return true
		var inst: CardInstance = chosen["static"]
		_draw_replacements_running.append(inst.id)
		var replaced: bool = inst.data.draw_replacement.call(self, inst, pid, ctx)
		_draw_replacements_running.erase(inst.id)
		if replaced:
			return true
	return false


## The name a waiting draw replacement goes by in the CR 616.1 question.
func _draw_replacement_label(candidate: Dictionary) -> String:
	if candidate.has("static"):
		var inst: CardInstance = candidate["static"]
		return inst.data.card_name
	return String(candidate["one_shot"].get("desc", "the pending replacement"))


## Is [param pid]'s draw STEP itself replaced away? ("If you would begin
## your draw step, you may skip that step instead" — Fasting.) A skipped
## step happens not at all: no draw, no DRAW_STEP event, no priority in it
## (CR 500.9 / 614.1).
func _draw_step_skipped(pid: int) -> bool:
	if players[pid].skip_draw_steps > 0:
		_rec(players[pid], &"skip_draw_steps")
		players[pid].skip_draw_steps -= 1
		return true
	all_battlefield()   # refreshes the index below if it is stale
	for inst in _battlefield_draw_step_replacements:
		if inst.cur_abilities_silenced:
			continue   # as for a draw's own replacement
		if inst.data.draw_step_replacement.call(self, inst, pid):
			return true
	return false


# ------------------------------- Pack 10 E11: the draw step's held questions --
#
# The draw step's draw is a TURN-BASED action (CR 504.1), so a question one
# of its replacements asks — Island Sanctuary's "skip that draw?",
# Abundance's land or nonland, Fasting's "skip that step?", Breathstealer's
# Crypt's 3 life — has no stack item for the pre-flight to probe. It is
# held the entry payment's way ([method _hold_entry_payment]): the step's
# action is run once over a [GameSnapshot] with the answers given so far
# parked on the seats, its questions recorded, everything put back; the
# first one a human seat has not answered holds the step on a `draw_step`
# pending action, which [method answer_choice] parks and replays by
# entering the step again. Every question of that action wears
# [constant DRAW_STEP_SOURCE], in the probe and in the real run alike, so
# a parked answer matches the question it was given for.

## The name the draw step's questions wear (their [member PlayerChoice.source]).
const DRAW_STEP_SOURCE := "Draw step"


## The draw step's turn-based action for [param pid]: Fasting's skip of the
## whole step (CR 614.1b — no draw, no DRAW_STEP event, no priority: true
## is returned and the caller moves on), the first player's skipped first
## draw, else the draw (with its replacements, [method _replace_draw]).
func _draw_step_turn_action(pid: int) -> bool:
	if _draw_step_skipped(pid):
		log_line("%s skips their draw step" % players[pid].player_name)
		return true
	if _skip_first_draw and turn_number == 1:
		log_line("%s skips the first draw" % players[pid].player_name)
	else:
		draw_cards(pid, 1)
	return false


## Could the draw step ask anybody anything? Only a replacement can — of
## the step or of a draw — so a board with none (nearly every board) is
## never probed.
func _draw_step_may_ask(pid: int) -> bool:
	all_battlefield()   # refreshes the indexes below if they are stale
	if not _battlefield_draw_step_replacements.is_empty() \
			or not _battlefield_draw_replacements.is_empty():
		return true
	for entry in _one_shot_draws:
		if int(entry["player"]) == pid:
			return true
	return false


## HOLD the draw step on its next unanswered question — true when it did,
## and the step then does nothing until [method answer_choice]. False when
## interactive choices are off, a probe is running, nothing could ask, every
## question is answered (the real run serves them), or — the liveness check
## — an answer the player gave was not served (asking again could never
## consume it, so the heuristic answers instead and is ledgered).
func _hold_draw_step(pid: int) -> bool:
	if not interactive_choices or _probing or awaiting_choice != null:
		return false
	if not _draw_step_may_ask(pid):
		return false
	var snapshot := GameSnapshot.take(self)
	var outer_choices := _resolving_choices
	var outer_turn := _turn_source
	_probing = true
	_probe_information = []
	_resolving_choices = []
	_turn_source = DRAW_STEP_SOURCE
	_draw_step_turn_action(pid)
	var asked: Array = _resolving_choices.duplicate()
	_probing = false
	_probe_information = []
	snapshot.restore()
	_resolving_choices = outer_choices
	_turn_source = outer_turn
	var answered := 0
	var open_question: PlayerChoice = null
	for entry in asked:
		var choice: PlayerChoice = entry
		if choice.answered_by_player:
			answered += 1
		elif open_question == null and choice.pid >= 0 and choice.pid < agents.size() \
				and agents[choice.pid].wants_to_be_asked() \
				and agents[choice.pid].can_answer(choice):
			open_question = choice
	if open_question == null or answered < _cost_answers:
		return false
	awaiting_choice = open_question
	_pending_action = {"kind": "draw_step", "pid": pid}
	_emit_state()
	return true


## Put a card from [param pid]'s HAND on top of their library (Sylvan
## Library's "put the card on top of your library"). Not a draw in reverse:
## nothing is shuffled and no event fires.
func put_from_hand_on_top_of_library(inst: CardInstance) -> void:
	if inst == null or inst.zone != Mtg.Zone.HAND:
		return
	var p := players[inst.owner_id]
	if not p.hand.has(inst):
		return
	_rec_move(inst, inst.owner_id, Mtg.Zone.LIBRARY)
	p.hand.erase(inst)
	inst.zone = Mtg.Zone.LIBRARY
	_library_top_moved(p)
	p.library.append(inst)
	# Hand to library: hidden zone to hidden zone, so the name is the
	# owner's alone (bug pass 2026-10-03 — Sylvan Library's put-backs
	# were read out to the whole table).
	log_line("%s puts %s on top of their library" % [
		p.player_name, inst.data.card_name], null, "", p.id,
		"%s puts a card on top of their library" % p.player_name)
	# A hand changed size with no draw/discard/cast event to say so (a
	# library-top COST: Penance, Hidden Retreat) — the statics that read
	# one follow at once (CR 611.3a; Pack 9 bug pass h5-2).
	_refresh_after_hand_change()
	_emit_state()


## Put a card from [param pid]'s HAND on the BOTTOM of their library.
## Aladdin's Lamp buries the cards it did not choose.
func put_on_bottom_of_library(inst: CardInstance) -> void:
	if inst == null:
		return
	if _exile_departure_instead(inst): return
	var p := players[inst.owner_id]
	_rec_move(inst, inst.owner_id, Mtg.Zone.LIBRARY)
	_remove_from_zone(inst)
	inst.zone = Mtg.Zone.LIBRARY
	if p.library.is_empty():
		_library_top_moved(p)   # the bottom of an empty library is its top
	p.library.insert(0, inst)
	_emit_state()


## Destroy a permanent. A regeneration shield (CR 701.15) replaces the
## destruction with: tap, clear damage, remove from combat — unless the
## destroyer says "can't be regenerated" (Terror, Wrath of God).
func destroy(inst: CardInstance, can_regenerate := true) -> void:
	# is_present: a phased-out permanent can't be affected (CR 702.26b) —
	# a doom or a stale reference must not move it out of `phased_out`.
	if not is_present(inst):
		return
	# INDESTRUCTIBLE (CR 700.4): destruction simply does nothing.
	if inst.cur_indestructible:
		log_line("%s is indestructible" % inst.data.card_name)
		return
	if inst.regeneration_banned_this_turn:
		can_regenerate = false   # Hurr Jackal, Whippoorwill (CR 701.15d)
	# "The next time this permanent would be destroyed this turn, remove all
	# damage marked on it instead" (Pyramids). A replacement effect like
	# regeneration, but WITHOUT regeneration's tap and removal from combat —
	# and it is not regeneration, so "can't be regenerated" does not stop it.
	if inst.destruction_shields > 0:
		if undo_log != null:
			_rec(inst, &"destruction_shields")
			_rec(inst, &"damage")
		inst.destruction_shields -= 1
		inst.damage = 0
		_rec(inst, &"marked_damage_by_source")
		inst.marked_damage_by_source.clear()
		log_line("%s survives — all damage is removed from it"
			% inst.data.card_name)
		recalculate()
		return
	if can_regenerate and inst.regeneration_shields > 0:
		# WHICH SHIELD (CR 616.1): several regeneration effects could each
		# replace this destruction, and the creature's controller chooses
		# the one that does. Shields differ only by what rides on them
		# ([member CardInstance.regeneration_draws]: Soldevi Sentry's draw,
		# a "regenerates this way" rider — Matopi Golem, Debt of Loyalty,
		# Skeleton Scavengers), so shields that all carry the same rider
		# are not asked about.
		var selected := 0
		if not inst.regeneration_draws.is_empty() and inst.regeneration_shields > 1 \
				and not _regeneration_shields_alike(inst):
			var labels: Array[String] = []
			var hint := 0
			var wanted := -1
			var riders := false
			for index in inst.regeneration_draws:
				if (inst.regeneration_draws[index] as Dictionary).has("label"): riders = true
			for index in inst.regeneration_shields:
				var entry: Dictionary = inst.regeneration_draws.get(index, {})
				if entry.has("label"):
					labels.append(String(entry["label"]))
					if wanted < 0 and bool(entry.get("wanted", false)): wanted = index
				elif not entry.is_empty():
					labels.append("Regenerate; opponent may draw")
				else:
					labels.append("Regenerate; nothing more" if riders else "Regenerate without a draw")
					hint = index
			if wanted >= 0: hint = wanted
			# Outside a resolution the question wears the creature's own
			# name: a held damage step parks the answer under it
			# ([RegenerationHold]).
			var outer_turn := _turn_source
			if current_resolution_source() == "": _turn_source = inst.data.card_name
			selected = agents[inst.controller_id].choose_option(self, inst.controller_id, labels, RegenerationHold.PROMPT, hint)
			_turn_source = outer_turn
		var reward: Dictionary = inst.regeneration_draws.get(selected, {})
		_rec(inst, &"regeneration_draws")
		var remaining := {}
		for index in inst.regeneration_draws:
			if int(index) != selected: remaining[int(index) - (1 if int(index) > selected else 0)] = inst.regeneration_draws[index]
		inst.regeneration_draws = remaining
		_rec(inst, &"regenerations_this_turn")
		inst.regenerations_this_turn += 1
		if undo_log != null:
			_rec(inst, &"regeneration_shields")
			_rec(inst, &"tapped")
			_rec(inst, &"damage")
			undo_log.record_object(combat)   # remove_from_combat
		inst.regeneration_shields -= 1
		var became_tapped := not inst.tapped
		inst.tapped = true
		inst.damage = 0
		_rec(inst, &"marked_damage_by_source")
		inst.marked_damage_by_source.clear()
		# "Instead tap it": a masked creature that becomes tapped is turned
		# face up (Illusionary Mask; bug hunt 2026-10-21) — after its damage
		# left with the same regeneration, so its own face never meets it.
		if became_tapped:
			_turn_face_up_quietly(inst)
		# CR 701.15a removes the REGENERATED creature from combat — and only
		# it. An attacker it was blocking stays blocked (CR 509.1h) and, with
		# no trample, deals no damage at all.
		remove_from_combat(inst)
		log_line("%s regenerates" % inst.data.card_name)
		if reward.has("beneficiary"):
			var trigger := TriggeredAbility.new(Mtg.EventType.REGENERATED, _optional_regeneration_draw.bind(int(reward.beneficiary)), "That opponent may draw a card.")
			schedule_delayed_trigger(trigger, int(reward.controller), inst)
		# "shield": what rode on the shield that was used ({} for a plain
		# one) — a "regenerates this way" rider answers only its own.
		dispatch_event(Mtg.EventType.REGENERATED, {"instance": inst, "controller": inst.controller_id, "shield": reward})
		# The tap must feed conditional statics (Castle) NOW, and it is a
		# real "becomes tapped" event (CR 701.15c tap → 603.2).
		recalculate()
		if became_tapped:
			dispatch_event(Mtg.EventType.BECAME_TAPPED,
				{"instance": inst, "controller": inst.controller_id})
		return
	log_line("%s is destroyed" % inst.data.card_name, inst)
	_move_to_graveyard(inst, true)


## Sacrifice a permanent (CR 701.17): straight to its owner's graveyard.
## NOT destruction — regeneration cannot replace it — but the permanent
## still DIES (dies-triggers fire). Cost payments (Strip Mine) and effects
## (Animate Dead's departing aura) both come through here.
func sacrifice_permanent(inst: CardInstance) -> void:
	if not is_present(inst):   # CR 702.26b
		return
	log_line("%s is sacrificed" % inst.data.card_name, inst)
	_move_to_graveyard(inst, true, true)

## Do all of [param inst]'s regeneration shields carry the same "this
## way" rider (two activations of Matopi Golem, two of Soldevi Sentry for
## the same opponent)? Then which one is used makes no difference and
## nobody is asked. A plain shield and a rider differ, as do two riders.
func _regeneration_shields_alike(inst: CardInstance) -> bool:
	var first := ""
	for index in inst.regeneration_shields:
		var key := _regeneration_shield_key(inst.regeneration_draws.get(index, {}))
		if index == 0:
			first = key
		elif key != first:
			return false
	return true


## What tells one shield's rider from another's: its label, a Soldevi
## Sentry draw's beneficiary and controller (campaign 2026-12-01: two
## Sentry shields used to hold the duel on two identical lines), or ""
## for a plain shield.
static func _regeneration_shield_key(entry: Dictionary) -> String:
	if entry.has("label"):
		return "label:" + String(entry["label"])
	if entry.has("beneficiary"):
		return "draw:%d:%d" % [int(entry["beneficiary"]), int(entry.get("controller", -1))]
	return ""


static func _optional_regeneration_draw(g: MtgGame, _s: CardInstance, _event: GameEvent, who: int) -> void:
	if g.agents[who].choose_yes_no(g, who, "Draw a card after that creature regenerated?", not g.players[who].library.is_empty()): g.draw_cards(who, 1)


## Forget the X a spell was cast for, as it leaves the STACK without
## becoming a permanent. CR 107.3b: the value of X in a mana cost is 0
## while the object is anywhere but the stack, so a Frankenstein's Monster
## countered after being cast for X=3 must not still be worth three corpses
## when Animate Dead raises it, and a countered Rock Hydra must not grow
## three heads. A permanent spell that RESOLVES keeps the value — its
## as-enters replacement is the one thing entitled to read it — and
## [method CardInstance.clear_battlefield_state] wipes it when that
## permanent later leaves.
func _forget_x(inst: CardInstance) -> void:
	_rec(inst, &"memory")
	inst.memory.erase("x_value")
	# A colour change made to the SPELL (Purelace on the stack) ends with
	# it too: off the stack the card is a new object (CR 400.7). Only the
	# permanent a resolving permanent spell becomes keeps it (CR 400.7a),
	# and that path never comes here. [method _spell_leaves_stack] has
	# read the stack colours before this (Opal Titan).
	if inst.color_override >= 0:
		_rec(inst, &"color_override")
		_rec(inst, &"color_override_ts")
		_rec(inst, &"cur_colors")
		inst.color_override = -1
		inst.color_override_ts = 0
		inst.cur_colors = inst.data.color_mask()


## A spell is leaving the stack WITHOUT resolving (countered, exiled, put
## into a graveyard): keep what it last was there (CR 608.2h) — see
## [member CardInstance.last_stack_colors]. Called while it is still the
## stack object [param item], before anything about it is reset.
func _spell_leaves_stack(inst: CardInstance, item: StackItem) -> void:
	_rec(inst, &"last_stack_colors")
	_rec(inst, &"last_stack_item")
	inst.last_stack_colors = inst.cur_colors
	inst.last_stack_item = item.id


## Counter a spell on the stack (CR 701.5a): its stack item vanishes, the
## card goes to its owner's graveyard. No effects run, no ETB happens.
## [param destination] is the counterspell's own replacement of that move:
## Mtg.Zone.LIBRARY (Memory Lapse's top of the library), Mtg.Zone.EXILE
## ("exile it instead of putting it into its owner's graveyard" —
## Dissipate) or Mtg.Zone.BATTLEFIELD ("put that card onto the battlefield
## under your control instead" — Desertion; [param controller] is "you",
## and the card ENTERS: summoning sickness, ETB triggers, X = 0 per CR
## 107.3b). A spell that would go to a graveyard and is marked to be
## exiled instead (Bösium Strip), or whose owner's graveyard exiles
## (Forbidden Crypt), is exiled.
func counter_spell(inst: CardInstance, destination: int = Mtg.Zone.GRAVEYARD,
		controller := -1) -> void:
	if inst.zone != Mtg.Zone.STACK:
		return
	# Pack 9 E6 — "This spell can't be countered" (Scragnoth, CR 101.2: a
	# "can't" beats a "can"): every counterspell ends here, the "unless its
	# controller pays" kind included, and the spell stays where it is.
	if spell_cant_be_countered(inst):
		log_line("%s can't be countered" % inst.data.card_name, inst)
		return
	if destination == Mtg.Zone.BATTLEFIELD and controller < 0:
		destination = Mtg.Zone.GRAVEYARD
	# Pack 10 E4: who CAST it — its stack controller (CR 110.2), read
	# before it goes home to its owner — for SPELL_COUNTERED below.
	var caster := inst.controller_id
	_rec(self, &"stack")
	for i in range(stack.size() - 1, -1, -1):
		if stack[i].kind == Mtg.StackKind.SPELL and stack[i].card == inst:
			caster = stack[i].controller
			_spell_leaves_stack(inst, stack[i])
			stack.remove_at(i)
			break
	log_line("%s is countered" % inst.data.card_name, inst)
	_forget_x(inst)
	_spell_goes_home(inst)   # Desertion's battlefield sets its own controller
	if inst.is_copy:
		# A copy of a spell is not a card: countering it makes it cease to
		# exist rather than putting a phantom card in a graveyard where
		# Regrowth or a Millstone count could find it (CR 707.10a/608.2m).
		if undo_log != null:
			_rec(inst, &"zone")
			_rec(self, &"_instances")
		inst.zone = Mtg.Zone.EXILE
		_instances.erase(inst.id)
		_emit_state()
		_announce_countered(inst, caster)
		return
	# Memory Lapse replaces the destination. Never visit the graveyard:
	# graveyard-entry effects and timestamps must not see an intermediate move.
	if destination == Mtg.Zone.GRAVEYARD and inst.graveyard_exile_spell:
		destination = Mtg.Zone.EXILE   # Bösium Strip: exiled instead (CR 614.1)
	if inst.graveyard_exile_spell:
		_rec(inst, &"graveyard_exile_spell")
		inst.graveyard_exile_spell = false
	if destination == Mtg.Zone.BATTLEFIELD:
		# Desertion: onto the battlefield under the counterer's control.
		_rec(inst, &"zone")
		log_line("%s is put onto the battlefield under %s's control" % [
			inst.data.card_name, players[controller].player_name], inst)
		_put_on_battlefield(inst, controller)
		_emit_state()
		_announce_countered(inst, caster)
		return
	_rec_move(inst, inst.owner_id, destination)
	if destination == Mtg.Zone.LIBRARY:
		inst.zone = Mtg.Zone.LIBRARY
		_library_top_moved(players[inst.owner_id])
		players[inst.owner_id].library.append(inst)
	elif destination == Mtg.Zone.EXILE:
		_enter_exile(inst)
		players[inst.owner_id].exile.append(inst)
		log_line("%s is exiled" % inst.data.card_name, inst)
	else:
		_land_in_graveyard(inst)
	_emit_state()
	_announce_countered(inst, caster)


## Pack 10 E4 — "Whenever a spell you've cast is countered" (Multani's
## Presence): [constant Mtg.EventType.SPELL_COUNTERED] for the spell
## [param inst] [method counter_spell] has just countered (CR 701.5a), cast
## by [param caster]. Dispatched once its card has gone where the counter
## sent it — `destination` is that zone ([member CardInstance.zone] now;
## -1 for a copy, which ceased to exist, CR 707.10a), so a trigger of the
## countered card's own move ([constant Mtg.EventType.CARD_PUT_INTO_GRAVEYARD])
## goes on below this one. Not gated: countering is rare. A FIZZLE never
## comes here — it is not a counter under the modern rules (CR 608.2b),
## and [RulesOptions] has no Fifth Edition fork that would make it one.
func _announce_countered(inst: CardInstance, caster: int) -> void:
	dispatch_event(Mtg.EventType.SPELL_COUNTERED, {"instance": inst,
		"controller": caster, "owner": inst.owner_id, "is_copy": inst.is_copy,
		"destination": -1 if inst.is_copy else inst.zone})


## An AURA is leaving the battlefield: unhook it from its host's
## attachment list and settle the host's fate — a stolen host goes home
## (Control Magic, Steal Artifact), a reanimated one is sacrificed
## (Animate Dead). Every exit from the battlefield runs this, not just
## destruction: bouncing or exiling the aura ends its effects too
## (CR 400.7 / 702.16-adjacent), and a stale id left in
## [code]host.attachments[/code] would keep counting for the cards that
## read that list (Rabid Wombat, Time Elemental, Ramses Overdark).
func _detach_departing_aura(inst: CardInstance) -> void:
	if not inst.data.is_aura() or inst.attached_to == -1:
		return
	var host := find_instance(inst.attached_to)
	if host == null:
		return
	_rec(host, &"attachments")
	host.attachments.erase(inst.id)
	if host.zone != Mtg.Zone.BATTLEFIELD: return
	if inst.data.aura_reanimates:
		log_line("%s wears off — %s's controller sacrifices it" % [
			inst.data.card_name, host.data.card_name])
		# "That creature's controller sacrifices it" (modern oracle) —
		# a SACRIFICE, so regeneration can't save it.
		sacrifice_permanent(host)


## Bounce a permanent to its OWNER's hand (Unsummon). Not destruction:
## no dies-trigger, regeneration irrelevant; attached auras fall off via SBA.
func return_to_hand(inst: CardInstance) -> void:
	_return_from_battlefield(inst, Mtg.Zone.HAND)


func return_permanent_to_library_top(inst: CardInstance) -> void:
	_return_from_battlefield(inst, Mtg.Zone.LIBRARY)


func _return_from_battlefield(inst: CardInstance, destination: int) -> void:
	if not is_present(inst):   # CR 702.26b
		return
	if _exile_departure_instead(inst): return
	_rec_departure(inst, inst.owner_id, destination)
	_detach_departing_aura(inst)
	players[inst.controller_id].battlefield.erase(inst)
	_battlefield_order.erase(inst.id)
	_battlefield_changed()
	# CR 506.4: a permanent that leaves the battlefield is removed from
	# combat. Without this a dead, bounced or anted ATTACKER kept its
	# entry and the defender could still spend a blocker on it (exile
	# and arrival were already guarded; these paths were the gap).
	combat.forget(inst.id)
	var was_controller := inst.controller_id
	var parting_memory := inst.memory.duplicate()
	var was_token := inst.is_token
	inst.clear_battlefield_state()
	inst.zone = destination
	# A TOKEN that would go anywhere but the battlefield ceases to exist
	# (CR 111.7): it must never become a card in a hand, where it could be
	# cast again — for free, in The Hive's case.
	if was_token:
		inst.zone = Mtg.Zone.EXILE   # nowhere, really — it stops existing
		log_line("%s ceases to exist" % inst.data.card_name)
	elif destination == Mtg.Zone.LIBRARY:
		_library_top_moved(players[inst.owner_id])
		players[inst.owner_id].library.append(inst)
		log_line("%s goes on top of its owner's library" % inst.data.card_name)
	else:
		players[inst.owner_id].hand.append(inst)
		log_line("%s returns to %s's hand" % [
			inst.data.card_name, players[inst.owner_id].player_name])
	dispatch_event(Mtg.EventType.LEAVES_BATTLEFIELD,
		{"instance": inst, "from_controller": was_controller,
			"memory": parting_memory},
		inst)   # the departing card hears its own leave-trigger (CR 603.6d)
	if was_token:
		_instances.erase(inst.id)   # CR 111.7 — it is gone for good
	# CR 400.7: whatever comes back later is a NEW object, so drop every
	# until-end-of-turn effect still keyed to this id, and a copy stops
	# being a copy now that its own leave-trigger has been heard (707.2).
	continuous.forget_instance(inst.id)
	_run_leave_hook(inst, was_controller, parting_memory)
	inst.restore_printed_identity()
	recalculate()
	check_state_based_actions()


## Exile a permanent (Swords to Plowshares). Like bouncing, exiling is not
## destruction — no dies-trigger, no regeneration.
func exile_permanent(inst: CardInstance) -> void:
	if not is_present(inst):   # CR 702.26b
		return
	_rec_departure(inst, inst.owner_id, Mtg.Zone.EXILE)
	_detach_departing_aura(inst)
	players[inst.controller_id].battlefield.erase(inst)
	_battlefield_order.erase(inst.id)
	_battlefield_changed()
	# CR 506.4: a permanent that leaves the battlefield is removed from
	# combat — an exiled attacker can no longer be blocked, and an exiled
	# blocker stops blocking (what it blocked stays blocked, 509.1h).
	combat.forget(inst.id)
	var was_controller := inst.controller_id
	var parting_memory := inst.memory.duplicate()
	var was_token := inst.is_token
	inst.clear_battlefield_state()
	_enter_exile(inst)
	if was_token:
		log_line("%s ceases to exist" % inst.data.card_name)   # CR 111.7
	else:
		players[inst.owner_id].exile.append(inst)
		log_line("%s is exiled" % inst.data.card_name, inst)
	dispatch_event(Mtg.EventType.LEAVES_BATTLEFIELD,
		{"instance": inst, "from_controller": was_controller,
			"memory": parting_memory},
		inst)   # the departing card hears its own leave-trigger (CR 603.6d)
	if was_token:
		_instances.erase(inst.id)   # CR 111.7 — it is gone for good
	# CR 400.7: whatever comes back later is a NEW object, so drop every
	# until-end-of-turn effect still keyed to this id, and a copy stops
	# being a copy now that its own leave-trigger has been heard (707.2).
	continuous.forget_instance(inst.id)
	_run_leave_hook(inst, was_controller, parting_memory)
	inst.restore_printed_identity()
	recalculate()
	check_state_based_actions()


## Condemn a creature to destruction at the end of this combat
## (Cockatrice's gaze). Duplicates are harmless (destroy checks the zone).
func doom_at_end_of_combat(inst: CardInstance) -> void:
	if not _end_of_combat_doom.has(inst.id) \
			or int(_end_of_combat_doom_stamps.get(inst.id, -1)) != inst.layer_timestamp:
		if not _end_of_combat_doom.has(inst.id):
			_end_of_combat_doom.append(inst.id)
		_end_of_combat_doom_stamps[inst.id] = inst.layer_timestamp
		log_line("%s will be destroyed at end of combat" % inst.data.card_name)


## Schedule [param action] to run once when this turn's end-of-combat step
## begins (Glyph of Doom). The action outlives its source (CR 603.7a).
## Run [param action] at the beginning of the next END STEP, whatever
## happens to whatever scheduled it — the end-step twin of
## [method schedule_end_of_combat_action] (CR 603.7a delayed triggers, which
## this stands in for; see docs/ROADMAP.md). Rakalite's "return this
## artifact to its owner's hand at the beginning of the next end step" is
## the pool's first user.
func schedule_end_step_action(action: Callable) -> void:
	_end_step_actions.append(action)

## "At the beginning of the next cleanup step, [param action]" — a DELAYED
## TRIGGER (CR 603.7) that goes on the stack in the cleanup step AFTER the
## hand-size discard and the damage removal (CR 514.1-514.3a), with the
## active player getting priority and a further cleanup step following
## (514.3b); see [method _cleanup_triggers]. [param action] is
## `func(game: MtgGame) -> void`, run when the trigger RESOLVES.
## [param source] is the object the trigger is shown as coming from (the
## spell or permanent that created it — it may have left by then) and
## [param controller] the player who controlled that spell or ability
## (CR 603.7d; -1 = the source's controller). A null [param source] is the
## legacy stackless form: the action runs at the same 514.3a moment
## without a stack object. "Next" is the first cleanup step to BEGIN after
## this call, so a call made inside a cleanup step's own priority window
## waits for the following one.
func schedule_cleanup_action(action: Callable, source: CardInstance = null,
		controller := -1, desc := "") -> void:
	_rec(self, &"_cleanup_actions")
	if controller < 0:
		controller = source.controller_id if source != null else active_player
	_cleanup_actions.append({"action": action, "source": source,
		"controller": controller,
		"desc": desc if desc != "" else "At the beginning of the next cleanup step, its delayed effect happens."})


## The Mirage flash rider (CardData.flash_rider), cast when a sorcery
## couldn't have been: stamp the spell and schedule "the controller of the
## permanent it becomes sacrifices it at the beginning of the next cleanup
## step" — a delayed trigger created AS IT IS CAST, the way Forge's
## `MayFlashSac` builds it ([forge] forge-game/src/main/java/forge/game/
## card/CardFactoryUtil.java:2025-2036, commit b09a3d3f). "The permanent it
## becomes" is this instance id carrying this cast's serial in its memory
## with no graveyard/exile visit in between (CR 400.7): a countered spell,
## a bounced-and-recast Aura or a copy (another id) is never sacrificed.
func _schedule_flash_rider_sacrifice(inst: CardInstance, pid: int) -> void:
	_rec(self, &"_flash_cast_serial")
	_flash_cast_serial += 1
	_rec(inst, &"memory")
	inst.memory["flash_cast"] = true
	inst.memory["flash_cast_serial"] = _flash_cast_serial
	schedule_cleanup_action(MtgGame._sacrifice_flash_cast.bind(inst.id,
		_flash_cast_serial, inst.graveyard_entry, inst.exile_entry), inst, pid,
		"%s was cast as though it had flash: its controller sacrifices it." % inst.data.card_name)


static func _sacrifice_flash_cast(game: MtgGame, id: int, serial: int,
		grave_entry: int, exile_entry: int) -> void:
	var inst := game.find_instance(id)
	if inst == null or inst.zone != Mtg.Zone.BATTLEFIELD:
		return
	if int(inst.memory.get("flash_cast_serial", -1)) != serial \
			or inst.graveyard_entry != grave_entry or inst.exile_entry != exile_entry:
		return
	game.sacrifice_permanent(inst)   # by whoever controls it now


# ------------------------------------------------ BECOMES THE TARGET --
#
# CR 603.2 with CR 115: an object or player "becomes the target" of a
# spell, activated ability or triggered ability as that object is put on
# the stack with its targets chosen — and again when a target is CHANGED
# (CR 115.7) or a COPY is put on the stack aimed at it (CR 707.10c, with
# the copy's FINAL targets). Skulking Ghost and Tar Pit Warrior sacrifice
# themselves; Forsaken Wastes drains the spell's controller.
#
# Where each kind is announced: a spell and an activated ability inside
# cast_spell / activate_ability, while the stack is frozen, so the
# triggers wait with the cast triggers and go on above it (CR 601.2i,
# 602.2b). A trigger and a copy are QUEUED ([member _target_announcements])
# and flushed the next time a player would receive priority (CR 603.3):
# a human seat may still be naming the trigger's target, and a copy's
# controller may still re-aim it. A redirection announces its new target
# at once.

## Dispatch BECAME_TARGET for every distinct object and player
## [param item] targets — once each, however many slots name it.
func _announce_targets(item: StackItem) -> void:
	if item == null or item.targets.is_empty():
		return
	var seen := {}
	for ref in item.targets:
		if ref == null or ref.is_damage or ref.is_ability:
			continue
		var key := ("p%d" % ref.player_id) if ref.is_player else ("c%d" % ref.instance_id)
		if seen.has(key):
			continue
		seen[key] = true
		_announce_target_ref(item, ref)


func _announce_target_ref(item: StackItem, ref: TargetRef) -> void:
	var data := {"source": item.card, "controller": item.controller,
		"kind": item.kind, "is_spell": item.kind == Mtg.StackKind.SPELL,
		"item": item, "instance": null, "player": -1}
	if ref.is_player:
		data["player"] = ref.player_id
	else:
		var target := find_instance(ref.instance_id)
		if target == null:
			return
		data["instance"] = target
	dispatch_event(Mtg.EventType.BECAME_TARGET, data)


## Queue [param item]'s BECAME_TARGET announcement for the next priority
## moment (see the block comment above).
func _queue_target_announcement(item: StackItem) -> void:
	if item == null or item.targets.is_empty():
		return
	_rec(self, &"_target_announcements")
	_target_announcements.append(item)


## Announce every queued item that is still on the stack with its targets
## final; a trigger whose target a human is still naming waits.
func _flush_target_announcements() -> void:
	var guard := 0
	while not _target_announcements.is_empty() and guard < 32:
		guard += 1
		var pending := _target_announcements
		_rec(self, &"_target_announcements")
		_target_announcements = []
		var held: Array[StackItem] = []
		var progressed := false
		for item in pending:
			if not stack.has(item):
				progressed = true
				continue   # removed (CR 603.3d) or already resolved
			if item.target_held:
				held.append(item)
				continue
			_announce_targets(item)   # may queue the triggers it caused
			progressed = true
		_target_announcements.append_array(held)
		if not progressed:
			return   # only held ones are left


## Run [param action] at the beginning of [param pid]'s NEXT main phase
## (Mana Drain). A delayed action rather than an event, so the dispatcher's
## hot path grows nothing for a card only one spell in the pool needs.
func schedule_next_main_phase_action(pid: int, action: Callable) -> void:
	_next_main_actions.append({"player": pid, "action": action})


func schedule_end_of_combat_action(action: Callable) -> void:
	_end_of_combat_actions.append(action)


## "Whenever [param inst] is dealt damage this turn, [param controller]
## gains that much life" (Glyph of Life). [param attackers_only] narrows it
## to damage from ATTACKING creatures, which is exactly what the Glyph says.
func watch_damage_for_life(inst: CardInstance, controller: int,
		attackers_only := false) -> void:
	if inst == null:
		return
	life_on_damage_watchers.append({
		"instance_id": inst.id, "controller": controller,
		"attackers_only": attackers_only,
		# CR 400.7: this object, not the next one to wear its id.
		"stamp": inst.layer_timestamp,
	})


## Permanently strip a keyword from a battlefield permanent (Elder Land
## Wurm's "loses defender") — persists through recalculations until the
## card leaves the battlefield.
func remove_keyword_permanently(inst: CardInstance, keyword: int) -> void:
	if not is_present(inst):   # CR 702.26e: a phased-out one isn't affected
		return
	if not inst.removed_keywords.has(keyword):
		_rec(inst, &"removed_keywords")
		inst.removed_keywords.append(keyword)
	recalculate()


## Grant a keyword with NO DURATION — "and that creature gains flying"
## with nothing after it (Cocoon). It lasts for as long as the permanent
## stays on the battlefield, which is what an effect with no duration
## means (CR 611.2), and it survives the source that granted it leaving.
## For "until end of turn" use ContinuousEffects.add_until_eot_pump's
## keyword list instead.
##
## The grant is STAMPED on the layer-6 clock (CR 613.7, Pack 9 bug pass
## h4-4): one made after a "loses all abilities" (Humility) survives it,
## one made before is removed ([member CardInstance.added_keyword_stamps]).
## A second grant of the same keyword is a newer effect and moves the stamp.
func grant_keyword_permanently(inst: CardInstance, keyword: int) -> void:
	if not is_present(inst):   # CR 702.26e: a phased-out one isn't affected
		return
	if not inst.added_keywords.has(keyword):
		_rec(inst, &"added_keywords")
		inst.added_keywords.append(keyword)
	_rec(inst, &"added_keyword_stamps")
	inst.added_keyword_stamps[keyword] = continuous.next_timestamp()
	recalculate()


## Move an AURA from the permanent it is attached to onto [param new_host]
## (CR 701.3 "attach"). This is NOT a zone change: the Aura never leaves
## the battlefield, so nothing triggers, its counters and until-end-of-turn
## effects survive, and its timestamp does not move. Kudzu hops to another
## land; Enchantment Alteration re-points someone else's Aura.
##
## Refuses silently when the Aura is not on the battlefield, when the new
## host is the current one, or when the new host is not something this Aura
## could enchant (CR 701.3d) — attachment legality asks only what the host
## IS, exactly like the state-based check.
func move_aura(aura: CardInstance, new_host: CardInstance) -> void:
	if aura == null or new_host == null:
		return
	if not is_present(aura) or not is_present(new_host):   # CR 702.26b
		return
	if not aura.data.is_aura() or aura.attached_to == new_host.id or aura == new_host:
		return
	if not aura_can_enchant(aura, new_host):
		return
	var old_host := find_instance(aura.attached_to)
	if undo_log != null:
		_rec(aura, &"attached_to")
		_rec(new_host, &"attachments")
		if old_host != null:
			_rec(old_host, &"attachments")
	if old_host != null:
		old_host.attachments.erase(aura.id)
	aura.attached_to = new_host.id
	new_host.attachments.append(aura.id)
	log_line("%s moves to %s" % [aura.data.card_name, new_host.data.card_name])
	recalculate()
	check_state_based_actions()
	_emit_state()


## Put a card from [param pid]'s hand onto the battlefield FACE DOWN
## (Illusionary Mask). It arrives as a 2/2 colourless creature with no
## abilities until something turns it up.
func put_from_hand_face_down(inst: CardInstance, pid: int) -> void:
	if inst == null or inst.zone != Mtg.Zone.HAND:
		return
	if undo_log != null:
		_rec(players[inst.owner_id], &"hand")
		_rec(inst, &"face_down")
	players[inst.owner_id].hand.erase(inst)
	inst.face_down = true
	if not _put_on_battlefield(inst, pid):
		inst.face_down = false   # refused entry: it is back in the hand, face up
		return
	log_line("%s puts a masked creature onto the battlefield" % players[pid].player_name)


## Exile the top card of [param pid]'s library FACE DOWN (Knowledge
## Vault). Returns the card, or null on an empty library. [param viewer]
## is the one seat that may look at a face-down card (Three Wishes: "You
## may look at those cards for as long as they remain exiled" — its owner);
## -1 = nobody. The other seat never learns its name (CONTRIBUTING.md
## rule 8).
func exile_top_of_library(pid: int, face_down := true, viewer := -1) -> CardInstance:
	if players[pid].library.is_empty():
		return null
	var inst: CardInstance = players[pid].library.back()
	_rec_move(inst, pid, Mtg.Zone.EXILE)
	_rec(inst, &"face_down")
	_library_top_moved(players[pid])
	players[pid].library.pop_back()
	_enter_exile(inst)
	inst.face_down = face_down
	inst.exile_visible_to = viewer if face_down else -1
	players[pid].exile.append(inst)
	log_line("%s exiles %s from the top of their library" % [players[pid].player_name,
		"a card face down" if face_down else inst.data.card_name])
	_emit_state()
	return inst


func exile_from_hand(inst: CardInstance, face_down := false, viewer := -1) -> void:
	if inst == null or inst.zone != Mtg.Zone.HAND: return
	_rec_move(inst, inst.owner_id, Mtg.Zone.EXILE)
	_rec(inst, &"face_down")
	players[inst.owner_id].hand.erase(inst)
	_enter_exile(inst)
	inst.face_down = face_down
	inst.exile_visible_to = viewer if face_down else -1
	players[inst.owner_id].exile.append(inst)
	log_line("%s exiles %s from hand" % [players[inst.owner_id].player_name, "a card face down" if face_down else inst.data.card_name])
	# A hand changed size (an exile-from-hand cost: Elvish Spirit Guide) —
	# the statics that read one follow at once (CR 611.3a; bug pass h5-2).
	_refresh_after_hand_change()
	_emit_state()


## Put an AURA from anywhere onto the battlefield attached to
## [param host] under [param controller]'s control (Takklemaggot's return).
## A host in a GRAVEYARD is for the Auras that enchant a card there, put
## onto the battlefield without being cast (Eureka, CR 303.4f; bug pass
## 2026-10-03): Animate Dead raises the card first, exactly as its resolving
## spell does; Dance of the Dead enters attached to the card and its own
## enters trigger raises it.
func attach_aura_from_anywhere(aura: CardInstance, host: CardInstance,
		controller: int) -> void:
	if aura == null or host == null:
		return
	if host.zone == Mtg.Zone.GRAVEYARD and aura.data.aura_reanimates:
		reanimate(host, controller)
	var graveyard_entry := host.zone == Mtg.Zone.GRAVEYARD and aura.data.aura_graveyard_entry
	if not is_present(host) and not graveyard_entry:   # CR 702.26b
		return
	_remove_from_zone(aura)
	if not _put_on_battlefield(aura, controller, host):
		return   # refused entry: it went back where it came from
	log_line("%s attaches to %s" % [aura.data.card_name, host.data.card_name])
	recalculate()
	check_state_based_actions()
	_emit_state()


## Put an Aura card onto the battlefield from wherever it is "as a non-Aura
## enchantment" that "loses 'enchant creature'" (Takklemaggot's second
## clause): it enters attached to nothing, [member CardInstance.
## lost_enchant] keeps the orphaned-Aura state-based action (CR 704.5m)
## off it, and the card's own abilities tell the two states apart. Returns
## false when the entry was refused (it went back where it came from).
func return_aura_unattached(aura: CardInstance, controller: int) -> bool:
	if aura == null or not aura.data.is_aura() or aura.zone == Mtg.Zone.BATTLEFIELD:
		return false
	_remove_from_zone(aura)
	if undo_log != null: _rec(aura, &"lost_enchant")
	aura.lost_enchant = true   # before entry: nothing ever sees it as an orphan
	if not _put_on_battlefield(aura, controller):
		aura.lost_enchant = false
		return false   # refused entry: it went back where it came from
	log_line("%s returns to the battlefield as a non-Aura enchantment"
		% aura.data.card_name)
	recalculate()
	check_state_based_actions()
	_emit_state()
	return true


## NECROMANCY'S HALF (CR 303.4, the card's own text): "it becomes an Aura
## with 'enchant creature put onto the battlefield with [this]'. Put target
## creature card from a graveyard onto the battlefield under your control
## and attach this enchantment to it." [param aura] must be on the
## battlefield and [param card] in a graveyard; the card enters under
## [param controller] ("you": the enchantment's controller when -1), and
## [method become_aura] then attaches. False — nothing attached — when the
## card could not be raised (it left its graveyard, or its entry was
## refused). Leaving, the Aura makes its creature's controller sacrifice it
## ([member CardData.aura_reanimates]); the creature leaving puts the Aura
## into its owner's graveyard (CR 704.5m).
func reanimate_as_aura(aura: CardInstance, card: CardInstance, controller := -1) -> bool:
	if aura == null or card == null or aura.zone != Mtg.Zone.BATTLEFIELD \
			or card.zone != Mtg.Zone.GRAVEYARD:
		return false
	var pid := aura.controller_id if controller < 0 else controller
	reanimate(card, pid)
	if card.zone != Mtg.Zone.BATTLEFIELD:
		return false
	become_aura(aura, card)
	return true


## An enchantment on the battlefield BECOMES an Aura attached to
## [param host] (Necromancy) — an INSTANCE-level identity: its definition
## is swapped for a derived one carrying "enchant creature put onto the
## battlefield with this" (the raised-creature check Animate Dead's kind
## already uses, [method aura_can_enchant]), the Aura subtype and the
## leaves-the-battlefield sacrifice, the way [method become_copy] swaps a
## copy's. It is the permanent's own state: leaving the battlefield
## restores the printed card ([method CardInstance.restore_printed_identity],
## CR 400.7), so Necromancy in a hand or graveyard is a plain enchantment
## again. Aura hate (Serene Heart, Hope Charm) sees an Aura.
func become_aura(aura: CardInstance, host: CardInstance) -> void:
	if aura == null or host == null or aura.zone != Mtg.Zone.BATTLEFIELD \
			or host.zone != Mtg.Zone.BATTLEFIELD:
		return
	var derived := aura.data.shallow_copy()
	derived.aura_target = TargetSpec.creature("creature put onto the battlefield with %s"
		% aura.data.card_name)
	derived.aura_graveyard_entry = true   # "...put onto the battlefield with this"
	derived.aura_reanimates = true        # leaving: its creature is sacrificed
	var subtypes: Array[String] = aura.data.subtypes.duplicate()
	if not subtypes.has("aura"):
		subtypes.append("aura")
	derived.subtypes = subtypes
	if undo_log != null:
		_rec(aura, &"data")
		_rec(aura, &"memory")
		_rec(aura, &"attached_to")
		_rec(host, &"attachments")
	var old_host := find_instance(aura.attached_to)
	if old_host != null and old_host != host:
		_rec(old_host, &"attachments")
		old_host.attachments.erase(aura.id)
	aura.data = derived
	aura.memory["raised"] = true
	aura.memory["raised_id"] = host.id
	aura.memory["raised_stamp"] = host.layer_timestamp
	aura.attached_to = host.id
	if not host.attachments.has(aura.id):
		host.attachments.append(aura.id)
	log_line("%s becomes an Aura attached to %s" % [aura.data.card_name, host.data.card_name])
	# The trigger/static/SBA indexes are derived from `data` (become_copy).
	_battlefield_changed()
	recalculate()
	check_state_based_actions()
	_emit_state()


## Return an EXILED card to the battlefield (Tawnos's Coffin).
## [param tapped] brings it back tapped, as the Coffin says.
func return_from_exile_to_play(inst: CardInstance, controller: int,
		tapped := false) -> void:
	if inst == null or inst.zone != Mtg.Zone.EXILE:
		return
	if undo_log != null:
		_rec(players[inst.owner_id], &"exile")
		_rec(inst, &"face_down")
	players[inst.owner_id].exile.erase(inst)
	inst.face_down = false
	# "Return ... tapped" (Tawnos's Coffin): it ENTERS tapped — its own
	# "as it enters" and its arrival's listeners see it so (campaign
	# 2026-12-01: Rasputin read it as having entered untapped).
	if not _put_on_battlefield(inst, controller, null, tapped):
		return   # refused entry: it stayed in exile
	log_line("%s returns from exile to the battlefield" % inst.data.card_name)
	recalculate()
	_emit_state()


## Move an EXILED card into its owner's hand (Knowledge Vault's payout).
func return_from_exile_to_hand(inst: CardInstance, reveal := true) -> void:
	if inst == null or inst.zone != Mtg.Zone.EXILE:
		return
	_rec_move(inst, inst.owner_id, Mtg.Zone.HAND)
	_rec(inst, &"face_down")
	players[inst.owner_id].exile.erase(inst)
	inst.zone = Mtg.Zone.HAND
	inst.face_down = false
	players[inst.owner_id].hand.append(inst)
	log_line("%s returns from exile to %s's hand" % [
		inst.data.card_name if reveal else "A face-down card", players[inst.owner_id].player_name])
	_emit_state()


## Move an EXILED card into its owner's graveyard (Bronze Tablet's ransom:
## "put this card into its owner's graveyard" once both cards are already
## exiled). Rare — exile is normally one-way.
func return_from_exile_to_graveyard(inst: CardInstance) -> void:
	if inst == null or inst.zone != Mtg.Zone.EXILE:
		return
	_rec_move(inst, inst.owner_id, Mtg.Zone.GRAVEYARD)
	_rec(inst, &"face_down")
	players[inst.owner_id].exile.erase(inst)
	inst.face_down = false
	if _land_in_graveyard(inst):   # Forbidden Crypt: back into exile, a new object
		log_line("%s is put into its owner's graveyard" % inst.data.card_name)
	_emit_state()


## Move a card from a graveyard to exile (Cyclopean Mummy's dies-trigger,
## Sword of the Ages' payload). No trigger fires on this move in the 1997
## pool.
func exile_from_graveyard(inst: CardInstance) -> void:
	if inst.zone != Mtg.Zone.GRAVEYARD:
		return
	_rec_move(inst, inst.owner_id, Mtg.Zone.EXILE)
	players[inst.owner_id].graveyard.erase(inst)
	_enter_exile(inst)
	players[inst.owner_id].exile.append(inst)
	log_line("%s is exiled from the graveyard" % inst.data.card_name)
	_emit_state()


## Tap / untap a permanent by effect (Icy Manipulator, Twiddle-style).
func tap_permanent(inst: CardInstance) -> void:
	if is_present(inst) and not inst.tapped:   # CR 702.26b
		# A face-down Illusionary Mask creature turns up rather than being
		# tapped face down (CR 708 as the card words it).
		if inst.face_down:
			turn_face_up(inst)
		if undo_log != null: _rec(inst, &"tapped")
		inst.tapped = true
		log_line("%s becomes tapped" % inst.data.card_name)
		_recalculate_for_tap_change()
		dispatch_event(Mtg.EventType.BECAME_TAPPED,
			{"instance": inst, "controller": inst.controller_id})


## Untap a permanent by effect (Ley Druid, Twiddle, an Instill Energy
## untap). Fires BECAME_UNTAPPED, which Tawnos's Coffin listens for.
func untap_permanent(inst: CardInstance) -> void:
	if is_present(inst) and inst.tapped:   # CR 702.26b
		if undo_log != null: _rec(inst, &"tapped")
		_rec(inst, &"untap_sequence")
		inst.untap_sequence += 1
		inst.tapped = false
		log_line("%s becomes untapped" % inst.data.card_name)
		_recalculate_for_tap_change()
		dispatch_event(Mtg.EventType.BECAME_UNTAPPED,
			{"instance": inst, "controller": inst.controller_id})


## Put the top card of [param pid]'s library into their HAND WITHOUT
## drawing it. "Puts it into their hand" is not a draw (CR 121.8), so
## nothing that watches draws sees it — Underworld Dreams stays quiet, and
## an empty library is not a loss. Returns the card, or null if there was
## none. Petra Sphinx.
func top_of_library_to_hand(pid: int) -> CardInstance:
	var p := players[pid]
	if p.library.is_empty():
		return null
	var inst: CardInstance = p.library.back()
	_rec_move(inst, p.id, Mtg.Zone.HAND)
	_library_top_moved(p)
	p.library.pop_back()
	inst.zone = Mtg.Zone.HAND
	p.hand.append(inst)
	# Library to hand. Every caller that REVEALED the card (Petra Sphinx,
	# Demonic Consultation) has logged it already; the others (look at the
	# top cards, keep one) must not name it to the table.
	log_line("%s puts %s into their hand" % [p.player_name, inst.data.card_name],
		null, "", p.id,
		"%s puts the top card of their library into their hand" % p.player_name)
	_emit_state()
	return inst


## Mill: move the top [param count] cards of [param pid]'s library to
## their graveyard (Millstone). Milling out is NOT a loss — only drawing
## from an empty library is (CR 120.3); milling an empty library does
## nothing.
func mill(pid: int, count: int) -> void:
	var p := players[pid]
	var milled: Array[CardInstance] = []
	for _i in count:
		if p.library.is_empty():
			break
		var inst: CardInstance = p.library.back()
		_rec_move(inst, p.id, Mtg.Zone.GRAVEYARD)
		_library_top_moved(p)
		p.library.pop_back()
		log_line("%s mills %s" % [p.player_name, inst.data.card_name])
		if _land_in_graveyard(inst):   # Forbidden Crypt exiles it instead
			milled.append(inst)
	_emit_state()
	# One event per card that REACHED the graveyard, after the whole move
	# (the cards leave together): Gaea's Blessing hears its own.
	for inst in milled:
		_announce_library_to_graveyard(pid, inst)


## A card went from [param pid]'s library into their graveyard — say so
## ([constant Mtg.EventType.PUT_INTO_GRAVEYARD_FROM_LIBRARY]; the card's own
## graveyard triggers hear it, CR 603.10a). Every library -> graveyard path
## ends here: [method mill], [method put_into_graveyard] of a card picked
## out of a library, [method put_library_card_into_graveyard].
func _announce_library_to_graveyard(pid: int, inst: CardInstance) -> void:
	if inst.zone == Mtg.Zone.GRAVEYARD:
		dispatch_event(Mtg.EventType.PUT_INTO_GRAVEYARD_FROM_LIBRARY,
			{"instance": inst, "player": pid, "controller": pid})


## Put [param inst], a card in its owner's LIBRARY (any position — Thran
## Tome's and Wand of Denial's looked-at cards), into their graveyard: the
## library-to-graveyard move every "put it into your graveyard" of a library
## card makes, Forbidden Crypt and the milled event included.
func put_library_card_into_graveyard(inst: CardInstance) -> void:
	if inst == null or inst.zone != Mtg.Zone.LIBRARY:
		return
	var p := players[inst.owner_id]
	if not p.library.has(inst):
		return
	_rec(p, &"library")
	_library_top_moved(p, inst)
	p.library.erase(inst)
	put_into_graveyard(inst)


# ---------------------------------------------------------------- phasing --
# CR 702.26 (Pack 8 E1). A phased-out permanent is "treated as though it
# doesn't exist" (702.26b), but it never changed zones or control (702.26d)
# — so no zone-change trigger fires on the way out or the way in, a token
# stays a token, counters stay, and it keeps its timestamp, its place in the
# battlefield order and its summoning-sickness clock. Here that means
# lifting it out of the battlefield arrays (which every query, static,
# trigger and state-based action reads) and parking it in the
# `MtgPlayer.phased_out` of the seat that controlled it as it phased out —
# the seat whose untap step brings it back (CR 502.1). It KEEPS
# `zone == BATTLEFIELD`: whether a remembered permanent is there is
# [method is_present]'s question, never the zone's.
#
# ONE DOOR. Every phase-out and phase-in — the untap step's turn-based
# action ([method _phasing_step]), a one-shot "phases out" (Reality Ripple,
# Mist Dragon), a whole category at once (Time and Tide, Taniwha, Teferi's
# Realm, Equipoise), Oubliette's "until" — goes through
# [method phase_simultaneously], so the indirect riders (702.26g-i), the
# "can't phase out" ban, the single recalculation and the events are
# written exactly once.

## Does [param inst] EXIST on the battlefield right now — on it AND phased
## in (CR 702.26b)? The liveness question for a REMEMBERED permanent: a
## leash's source, a doomed creature, an aura's host, the object of a
## delayed action. A phased-out permanent keeps `zone == BATTLEFIELD`, so
## the zone alone answers "yes" for something the rules treat as though it
## does not exist. Null-safe.
func is_present(inst: CardInstance) -> bool:
	return inst != null and inst.zone == Mtg.Zone.BATTLEFIELD and not inst.phased_out


func _init() -> void:
	# CR 702.26e at the one door every floating effect comes through: an
	# instance-keyed ContinuousEffects adder registers nothing for a
	# phased-out instance (ContinuousEffects.phased_out_check).
	continuous.phased_out_check = _instance_phased_out


func _instance_phased_out(instance_id: int) -> bool:
	var inst := find_instance(instance_id)
	return inst != null and inst.phased_out


## Every phased-out permanent — both seats' when [param pid] is -1, else
## the ones that phased out under [param pid]'s control (the ones
## [param pid]'s untap step brings back, holds and riders aside). Public
## information: a phased-out card lies face up on the table. A fresh array.
func phased_out_permanents(pid := -1) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for p in players:
		if pid < 0 or p.id == pid:
			out.append_array(p.phased_out)
	return out


## Phase [param inst] out — the one-shot "phases out" (Reality Ripple,
## Mist Dragon, Vodalian Illusionist, Teferi's Veil): it phases back in
## before its controller untaps during their next untap step (CR 502.1),
## Auras attached to it riding along indirectly (702.26g).
##
## [param hold_source] makes it an "until" instead — "phases out until this
## enchantment leaves the battlefield" (Oubliette): the untap step leaves it
## alone (CR 610.4a) and only [method release_phase_hold] by that source,
## or an effect that phases phased-out permanents in (Time and Tide), brings
## it back.
##
## False, and nothing happens, when it is not present or can't phase out
## ([member CardInstance.cur_cant_phase_out]).
func phase_out(inst: CardInstance, hold_source: CardInstance = null) -> bool:
	if not is_present(inst) or inst.cur_cant_phase_out:
		return false
	var done := phase_simultaneously([inst], [], hold_source)
	return (done["out"] as Array).has(inst)


## Phase [param inst] back in by an effect (Time and Tide's half, a test).
## [param tapped] taps it as it arrives — Oubliette's "Tap that creature as
## it phases in this way", which is not a "becomes tapped" event. False
## when it is not phased out, or phased out INDIRECTLY: a rider comes back
## only with its host (702.26g).
func phase_in(inst: CardInstance, tapped := false) -> bool:
	if inst == null or not inst.phased_out or inst.phased_indirectly:
		return false
	var done := phase_simultaneously([], [inst], null, tapped)
	return (done["in"] as Array).has(inst)


## End [param hold_source]'s "until" hold on [param inst] (see
## [method phase_out]): it phases in — tapped when [param tapped] — if it is
## STILL phased out under that hold. If it came back some other way in the
## meantime, nothing happens, even if it has phased out again since (CR
## 610.4a). True when it phased in.
func release_phase_hold(inst: CardInstance, hold_source: CardInstance,
		tapped := false) -> bool:
	if inst == null or hold_source == null or not inst.phased_out \
			or inst.phase_hold != hold_source.id:
		return false
	return phase_in(inst, tapped)


## THE PHASING EVENT, SIMULTANEOUS (CR 702.26a, 502.1): every permanent in
## [param outs] phases out and every one in [param ins] phases in, AT ONCE
## — Time and Tide's "simultaneously, all phased-out creatures phase in and
## all creatures with phasing phase out", Taniwha's lands, Teferi's Realm,
## Equipoise's chosen permanents, and the untap step's own action. Nothing
## moves until everything has been decided; then one recalculation, one
## state-based check, and only then the events, so every trigger sees the
## finished board.
##
## Callers may pass whole categories; this filters:
## - an OUT must be present and may not have "can't phase out". Its
##   attached Auras ride out INDIRECTLY (702.26g) — even one that was named
##   directly too (702.26h) — unless that Aura can't phase out, in which
##   case it stays behind and falls off (CR 704.5m);
## - an IN must be phased out and must not be an indirect rider: a rider
##   comes back only with its host, and attached to it (702.26g, 702.26i).
##   An Aura that phased out DIRECTLY comes back still pointing at its old
##   host, and the state-based check takes it if that host is gone.
## [param hold_source] marks every direct OUT as held (see
## [method phase_out]); [param tap_ins] taps every direct IN as it arrives.
##
## Events: [constant Mtg.EventType.PHASED_OUT] for each permanent that
## phased out — heard by that permanent although it is gone (CR 603.10a
## looks back for phase-out triggers) — then
## [constant Mtg.EventType.PHASED_IN] for each that phased in, riders
## included, each with {instance, controller, indirect}.
##
## Returns {"out": Array[CardInstance], "in": Array[CardInstance]}: what
## actually phased, riders included.
func phase_simultaneously(outs: Array, ins: Array, hold_source: CardInstance = null,
		tap_ins := false) -> Dictionary:
	# ---- 1. decide, mutating nothing ----------------------------------
	var going: Array[CardInstance] = []
	for x in outs:
		var inst := x as CardInstance
		if is_present(inst) and not inst.cur_cant_phase_out and not going.has(inst):
			going.append(inst)
	var riders := {}   # instance id -> true: phasing out INDIRECTLY
	var scan := 0
	while scan < going.size():   # an Aura on an Aura rides too
		for aura_id in going[scan].attachments:
			var aura := find_instance(aura_id)
			if not is_present(aura) or aura.cur_cant_phase_out:
				continue
			riders[aura.id] = true
			if not going.has(aura):
				going.append(aura)
		scan += 1
	var coming: Array[CardInstance] = []
	for x in ins:
		var inst := x as CardInstance
		if inst != null and inst.phased_out and not inst.phased_indirectly \
				and not coming.has(inst):
			coming.append(inst)
	var direct_ins := coming.size()
	scan = 0
	while scan < coming.size():
		for aura_id in coming[scan].attachments:
			var aura := find_instance(aura_id)
			if aura != null and aura.phased_out and aura.phased_indirectly \
					and not coming.has(aura):
				coming.append(aura)
		scan += 1
	if going.is_empty() and coming.is_empty():
		return {"out": going, "in": coming}
	# ---- 2. commit ------------------------------------------------------
	for inst in going:
		_rec_phasing(inst)
		var seat := players[inst.controller_id]
		# 702.26b: removed from combat (CR 506.4). A blocked attacker whose
		# blocker phased out stays blocked (509.1h) — CombatState.forget
		# leaves that flag on the attacker.
		combat.forget(inst.id)
		seat.battlefield.erase(inst)
		_battlefield_order.erase(inst.id)
		seat.phased_out.append(inst)
		inst.phased_out = true
		inst.phased_indirectly = riders.has(inst.id)
		inst.phase_hold = hold_source.id \
			if hold_source != null and not riders.has(inst.id) else -1
		# CR 702.26f: "for as long as" durations that track it END — not
		# pause — so the continuity markers move (CardInstance.untap_sequence
		# for "remains tapped", phase_sequence for the rest) and a stamp
		# taken before never matches again, even if it comes back tapped.
		inst.untap_sequence += 1
		inst.phase_sequence += 1
		log_line("%s phases out" % inst.data.card_name, inst)
	var unmasked: Array[CardInstance] = []
	for i in coming.size():
		var inst := coming[i]
		_rec_phasing(inst)
		players[inst.controller_id].phased_out.erase(inst)
		_reinsert_phased(inst)
		inst.phased_out = false
		inst.phased_indirectly = false
		inst.phase_hold = -1
		if tap_ins and i < direct_ins:
			inst.tapped = true
			# Illusionary Mask: a masked creature that would become tapped
			# is turned face up and tapped — Oubliette's prisoner too (the
			# bug campaign c12, h3-17), once the battlefield has it back.
			if inst.face_down:
				unmasked.append(inst)
		log_line("%s phases in" % inst.data.card_name, inst)
	_battlefield_changed()
	for inst in unmasked:
		_turn_face_up_quietly(inst)
	recalculate()
	check_state_based_actions()
	# ---- 3. the events, on the finished board ---------------------------
	#
	# SIMPLIFIED (docs/ROADMAP.md, "Phase-out look-back"): each phasing-out
	# permanent hears its OWN phase-out (also_listen); the look-back of CR
	# 603.10a is not modelled further — a permanent that phases in in this
	# same event hears the others phase out, and two that phase out
	# together do not hear each other. No card in the pool listens for
	# another permanent phasing out.
	for inst in going:
		dispatch_event(Mtg.EventType.PHASED_OUT, {"instance": inst,
			"controller": inst.controller_id, "indirect": inst.phased_indirectly}, inst)
	for i in coming.size():
		var inst := coming[i]
		dispatch_event(Mtg.EventType.PHASED_IN, {"instance": inst,
			"controller": inst.controller_id, "indirect": i >= direct_ins}, inst)
	_emit_state()
	return {"out": going, "in": coming}


## Journal one permanent about to phase: the whole object (its flags, its
## tapped state), both seats' battlefield and phased-out arrays, the
## battlefield order and combat.
func _rec_phasing(inst: CardInstance) -> void:
	if undo_log == null:
		return
	undo_log.record_object(inst)
	for p in players:
		undo_log.record(p, &"battlefield", p.battlefield)
		undo_log.record(p, &"phased_out", p.phased_out)
	undo_log.record(self, &"_battlefield_order", _battlefield_order)
	undo_log.record_object(combat)


## Put a permanent that phased in back where its TIMESTAMP puts it, in both
## the battlefield order and its seat's array. Phasing is no zone change
## (702.26d), so it keeps the timestamp it entered with (CR 613.7d) — and
## the battlefield order IS timestamp order here (statics apply in it), so
## it must not come back as the newest arrival.
func _reinsert_phased(inst: CardInstance) -> void:
	var stamp := inst.layer_timestamp
	var at := _battlefield_order.size()
	for i in _battlefield_order.size():
		var other: CardInstance = _instances.get(_battlefield_order[i])
		if other != null and other.layer_timestamp > stamp:
			at = i
			break
	_battlefield_order.insert(at, inst.id)
	var seat := players[inst.controller_id].battlefield
	var pos := seat.size()
	for i in seat.size():
		if seat[i].layer_timestamp > stamp:
			pos = i
			break
	seat.insert(pos, inst)


## THE UNTAP STEP'S FIRST TURN-BASED ACTION (CR 502.1, 702.26a): every
## phased-in permanent with phasing [param pid] controls phases out and,
## simultaneously, every permanent that phased out under [param pid]'s
## control phases in — but not an indirect rider (it comes with its host,
## 702.26g) and not one held by an "until" (Oubliette, CR 610.4a). Run once
## per untap step that happens — never in a skipped one (702.26m) — before
## anything untaps, so a permanent that phases in untaps with the rest
## (502.3). Multiple instances of phasing are redundant (702.26p).
func _phasing_step(pid: int) -> void:
	var outs: Array[CardInstance] = []
	for inst in players[pid].battlefield:
		if inst.has_keyword(Mtg.Keyword.PHASING):
			outs.append(inst)
	var ins: Array[CardInstance] = []
	for inst in players[pid].phased_out:
		if not inst.phased_indirectly and inst.phase_hold < 0:
			ins.append(inst)
	if not outs.is_empty() or not ins.is_empty():
		phase_simultaneously(outs, ins)


## "Until your next upkeep, target permanent can't phase out" (Spatial
## Binding; Ertai's Familiar on itself): [param inst] can't phase out —
## not at an untap step, not by a one-shot, not riding with a host — until
## [param until_upkeep_of]'s next upkeep begins. That player's own untap
## step comes first, so it is covered. A floating static (CR 611.2b): it
## outlives [param source] (default: [param inst] itself) and ends early
## only if [param inst] leaves the battlefield (CR 400.7). Nothing happens
## unless [param inst] is present.
func forbid_phasing_out(inst: CardInstance, until_upkeep_of: int,
		source: CardInstance = null) -> void:
	if not is_present(inst):
		return
	var ability := StaticAbility.new(
		_cant_phase_out_apply.bind(inst.id, inst.layer_timestamp),
		"%s can't phase out." % inst.data.card_name)
	continuous.add_floating_static(source if source != null else inst, ability,
		ContinuousEffects.Duration.UNTIL_UPKEEP_OF, until_upkeep_of, false, inst.id)
	log_line("%s can't phase out until %s's next upkeep" % [
		inst.data.card_name, players[until_upkeep_of].player_name], inst)
	recalculate()


static func _cant_phase_out_apply(game: MtgGame, _source: CardInstance,
		id: int, stamp: int) -> void:
	var inst := game.find_instance(id)
	if game.is_present(inst) and inst.layer_timestamp == stamp:
		inst.cur_cant_phase_out = true


# ------------------------------------------------------------- face down --

## Turn [param inst] face down (Illusionary Mask): a 2/2 colourless
## creature with no name and no abilities until it is turned up.
func turn_face_down(inst: CardInstance) -> void:
	if inst == null:
		return
	_rec(inst, &"face_down")
	inst.face_down = true
	recalculate()
	check_state_based_actions()


## Turn a face-down permanent face up — what it really is, with everything
## printed on it (CR 708.4). Damage, tapping and dealing damage all do this
## to an Illusionary Mask creature.
func turn_face_up(inst: CardInstance) -> void:
	if inst == null or not inst.face_down or _forecasting:
		return
	_turn_face_up_quietly(inst)
	check_state_based_actions()
	_emit_state()


## [method turn_face_up] without the state-based check — for a face-down
## creature turned up AS IT BECOMES TAPPED in the middle of something the
## check must wait for (bug hunt 2026-10-21, handover): attacking (CR
## 508.1f), a regeneration shield's tap, a {T} cost and a mana ability's
## tap — the Mask's "would become tapped" clause, which until then only
## [method tap_permanent] honoured, so a masked Shivan Dragon attacked as a
## nameless 2/2. Costs never run the check halfway through a payment (see
## [method _counter_removal_event]); the enclosing action does.
func _turn_face_up_quietly(inst: CardInstance) -> void:
	# A forecast keeps it face down: the public board ([member _forecasting]).
	if inst == null or not inst.face_down or _forecasting:
		return
	_rec(inst, &"face_down")
	inst.face_down = false
	# Nameless until now (CR 708.2): a legend from this moment on for the
	# 1997 legend rule ([method legend_since]).
	note_identity_change(inst)
	log_line("%s is turned face up" % inst.data.card_name)
	recalculate()


# ---------------------------------------------------------------- copying --
# CR 707: a copy takes the COPIABLE VALUES of what it copies — everything
# printed, before any other effect. In this engine "printed" IS
# CardInstance.data, so copying is exactly repointing that reference; the
# object keeps its own id, counters, damage and controller, and
# CardInstance.printed_data restores it the moment it leaves the
# battlefield (CR 707.2).

## The COPIABLE VALUES of [param inst] (CR 707.2) — the definition a Clone
## or a Vesuvan Doppelganger adopts when it copies it. Its own definition,
## unless it is FACE DOWN: then it is a 2/2 creature with no name, no mana
## cost, no colour, no subtypes and no abilities (CR 707.2 / 708.2), and the
## card underneath is hidden information no copy may read (CONTRIBUTING.md
## rule 8). Until the bug pass of 2026-10-03 a Clone of a masked Shivan
## Dragon became a 5/5 flier and the log announced the Dragon's name.
## A LICID that is an Aura (Pack 9) copies as the licid it reverts to
## ([member CardData.licid_base]: its printed card, or the copy it is):
## "becomes an Aura enchantment" and "loses this ability" are effects
## (CR 613.1d, 613.1f), not copiable values (CR 707.2).
func copiable_data(inst: CardInstance) -> CardData:
	if inst == null:
		return null
	if inst.face_down:
		return face_down_copiable_data()
	if inst.data.licid_base != null:
		return inst.data.licid_base
	return inst.data


## A fresh face-down definition (CR 708.2) — built per call, never cached:
## no static may hold a CardData (CONTRIBUTING.md, run_tests.sh notes).
static func face_down_copiable_data() -> CardData:
	return CardData.new("", "", Mtg.CardType.CREATURE).pt(2, 2)


## Make [param inst] a copy of [param source_data] (Clone, Copy Artifact,
## Vesuvan Doppelganger's upkeep). [param extra_types] is OR'd on top for
## "except it's an enchantment in addition to its other types" (Copy
## Artifact); [param keep_own_colors] leaves the copy its own colours
## (Vesuvan Doppelganger's "it doesn't copy that creature's color").
## A licid that is an Aura stays one, an Aura copy of [param source_data]
## (bug pass 2026-10-06, [method licid_rewrite]).
##
## "Its own colours" are its own COPIABLE colour, written into the values
## it adopts (CR 707.9b: an exception of a copy effect becomes part of the
## copiable values) — bug hunt 2026-10-21, handover. Until then they were
## its CURRENT colours kept as a colour change of its own (layer 5): a
## colour something else painted on it (Celestial Dawn) stayed for good
## once that something was gone, and a Clone of the Doppelganger's shape
## took the shape's colour rather than the Doppelganger's.
func become_copy(inst: CardInstance, source_data: CardData,
		extra_types: int = 0, keep_own_colors := false) -> void:
	if inst == null or source_data == null or inst.phased_out:   # CR 702.26b
		return
	var own_colors := copiable_data(inst).color_mask()
	var was_name := inst.data.card_name
	var was_legend := (inst.data.supertypes & Mtg.Supertype.LEGENDARY) != 0
	if undo_log != null:
		_rec(inst, &"data")
		_rec(inst, &"added_types")
	var values := source_data
	if keep_own_colors and source_data.color_mask() != own_colors:
		# A copy of the values, never the values themselves: the source's
		# definition (a registry card) is shared by every object printed
		# with it.
		values = (source_data.licid_base if source_data.licid_base != null \
			else source_data).shallow_copy().with_colors(own_colors)
	# A licid that is an Aura keeps being one: the copy rewrites the values
	# UNDER its effect (CR 613.1a before 613.1d/f; [method licid_rewrite]).
	inst.data = licid_rewrite(inst, values)
	# A new name or a new legendariness is a new legend from NOW for the
	# 1997 legend rule ([method _newest_duplicate_legend], the owner's ruling
	# of 2026-10-21): a Doppelganger that becomes a copy of a legend already
	# in play is the one buried.
	if inst.data.card_name != was_name \
			or ((inst.data.supertypes & Mtg.Supertype.LEGENDARY) != 0) != was_legend:
		note_identity_change(inst)
	inst.added_types |= extra_types
	# A nameless definition is what copying a face-down creature adopts
	# (see [method copiable_data]); the line says that and no more.
	log_line("%s becomes a copy of %s" % [
		inst.printed_data.card_name,
		source_data.card_name if source_data.card_name != "" else "a face-down creature"])
	# The trigger/static/cost-modifier/SBA indexes are derived from
	# `data`, so a copy made while the battlefield is otherwise unchanged
	# (Vesuvan Doppelganger's upkeep shift) has to mark them stale — else
	# the copy's abilities silently do nothing and a copied 0/0 body with a
	# characteristic-defining static dies on the spot.
	_battlefield_changed()
	recalculate()
	check_state_based_actions()
	_emit_state()


## The StackItem currently carrying [param inst], or null (Fork needs the
## spell's chosen targets and X, which live on the item, not the card).
## The ABILITY on the stack with [param ability_id], or null when it has
## already resolved or been countered — find_instance's mirror for the one
## kind of stack object that is not a card (CR 113.3b). Only ABILITY items
## answer: a triggered ability is not what "target activated ability" means.
func find_stack_ability(ability_id: int) -> StackItem:
	for item in stack:
		if item.id == ability_id and item.kind == Mtg.StackKind.ABILITY:
			return item
	return null


## COUNTER an activated ability on the stack (CR 701.5a — countering an
## ability removes it; nothing goes anywhere, because an ability is not a
## card). Costs already paid stay paid. Rust, Ayesha Tanaka.
## RETARGET a spell already on the stack: replace target slot
## [param index] with [param ref] (Reflecting Mirror's "change the target of
## target spell"). Both the flat list and the per-effect group are rewritten
## so resolution and the fizzle check agree. A redirection's extra
## restriction never waives the original spell's targeting restrictions.
## Returns true when a slot was actually replaced.
func retarget_spell(spell: CardInstance, index: int, ref: TargetRef) -> bool:
	var item := find_stack_item(spell)
	if item == null or index < 0 or index >= item.targets.size():
		return false
	var old_ref: TargetRef = item.targets[index]
	ref.amount = old_ref.amount
	var replacements: Array = item.targets.duplicate()
	replacements[index] = ref
	var plan := _spell_retarget_plan(item, spell, replacements)
	if plan.error != "": return false
	_rec(item, &"targets")
	_rec(item, &"target_groups")
	item.targets = plan.flat()
	item.target_groups = plan.groups
	_pin_new_target(item, ref)   # the object named NOW (CR 400.7)
	log_line("%s is redirected to %s" % [spell.data.card_name, str(ref)])
	# CR 115.7: the NEW target becomes the target of the spell.
	if not ref.same_object(old_ref):
		_announce_target_ref(item, ref)
	_emit_state()
	return true


## Pure alternatives for a single-target spell. A divided allocation
## stays on its target; changing targets does not redistribute damage.
func single_spell_retargets(spell: CardInstance) -> Array[TargetRef]:
	var out: Array[TargetRef] = []
	var item := find_stack_item(spell)
	if item == null or item.kind != Mtg.StackKind.SPELL or item.targets.size() != 1: return out
	var spec := spell.data.aura_target
	if spec == null:
		for effect in item.effects:
			if effect.target_spec != null:
				spec = effect.target_spec
				break
	if spec == null: return out
	var candidates := spec.legal_targets(self, spell)
	# The resolving Deflection remains a spell on the stack even though
	# this engine popped its work item into _resolving_item. Counterspell
	# may legally be redirected to it, then fizzle after it finishes.
	if _resolving_item != null and _resolving_item.kind == Mtg.StackKind.SPELL and _resolving_item.card != null:
		var resolving := TargetRef.card(_resolving_item.card)
		if spec.is_legal(self, resolving, spell): candidates.append(resolving)
	for ref in candidates:
		if ref.same_object(item.targets[0]) or (not ref.is_player and ref.instance_id == spell.id): continue
		ref.amount = item.targets[0].amount
		if _spell_retarget_plan(item, spell, [ref]).error == "": out.append(ref)
	return out


## The plan the spell [param item] would have with [param targets] — judged
## against what it targets ON THE STACK: an opponent-chosen mode's own
## effects when it has one (Fatal Lore's destroy mode, [OpponentModeCast];
## campaign 2026-12-01 — the printed card targets nothing, so Deflection
## used to resolve and change nothing), else the card's own.
func _spell_retarget_plan(item: StackItem, spell: CardInstance, targets: Array) -> TargetPlan:
	var mode_effects := OpponentModeCast.item_effects(item)
	if not mode_effects.is_empty():
		return TargetPlan.for_effects(self, mode_effects, targets, item.x_value, spell)
	return TargetPlan.for_spell(self, spell.data, item.mode, targets, item.x_value, spell)


func counter_ability(ability_id: int) -> void:
	for i in range(stack.size() - 1, -1, -1):
		if stack[i].id != ability_id or stack[i].kind != Mtg.StackKind.ABILITY:
			continue
		log_line("%s is countered" % stack[i].description)
		stack.remove_at(i)
		_emit_state()
		return


func find_stack_item(inst: CardInstance) -> StackItem:
	for item in stack:
		if item.card == inst:
			return item
	return null


## Put a COPY of the spell [param spell] on the stack under
## [param controller]'s control (Fork, Chain Lightning's rider). The copy
## is not a card: it ceases to exist when it finishes resolving
## (CR 707.10a). [param new_targets] replaces the original's targets when
## non-empty; otherwise the copy keeps them — the copied spell's own
## (CR 707.10), read off its stack item, which for a spell copying ITSELF
## as it resolves is the item being resolved right now.
func copy_spell_on_stack(spell: CardInstance, controller: int,
		new_targets: Array = []) -> CardInstance:
	if spell == null:
		return null
	var original := find_stack_item(spell)
	if original == null and _resolving_item != null and _resolving_item.card == spell:
		original = _resolving_item
	if undo_log != null:
		_rec(self, &"_next_instance_id")
		_rec(self, &"_instances")
		_rec_stack_push()
	var copy := CardInstance.new(spell.data, _next_instance_id, controller)
	_next_instance_id += 1
	copy.is_copy = true
	copy.zone = Mtg.Zone.STACK
	# A copy of a spell copies the choices made when it was cast — mode,
	# X, targets AND what was paid for its additional costs (CR 707.10):
	# a forked Sacrifice adds mana for the same creature the original ate,
	# a forked Detonate still knows its X. Those live in the card-local
	# memory the caster wrote (x_value, sacrificed_mv ...) and in the stack
	# item's cost record, so both ride along.
	copy.memory = spell.memory.duplicate(true)
	_instances[copy.id] = copy
	var made := StackItem.new()
	made.kind = Mtg.StackKind.SPELL
	made.card = copy
	made.controller = controller
	made.mode = 0 if original == null else original.mode
	made.x_value = 0 if original == null else original.x_value
	if original != null:
		made.cost_paid = original.cost_paid.duplicate(true)
		if made.kind == Mtg.StackKind.SPELL: made.cost_paid.erase("restricted_x_paid")
	var effects: Array = spell.data.spell_effects
	if spell.data.is_modal():
		effects = spell.data.modes[clampi(made.mode, 0, spell.data.modes.size() - 1)]["effects"]
	# An opponent-chosen mode with effects of its own is copied with the
	# mode ([OpponentModeCast], CR 707.10).
	if not OpponentModeCast.item_effects(made).is_empty():
		effects = OpponentModeCast.item_effects(made)
	var typed: Array[EffectBase] = []
	for e in effects:
		typed.append(e)
	made.effects = typed
	var refs: Array = new_targets
	if refs.is_empty() and original != null:
		refs = original.targets
	for t in refs:
		made.targets.append(t)
	# Regroup the refs PER TARGETING EFFECT (StackItem.target_groups holds
	# one group per effect, not one per ref). A copy that keeps the
	# original's targets keeps its grouping; a copy given new ones is
	# regrouped with the same shape, so a forked Pyrotechnics still splits
	# its damage among all its targets instead of dumping the lot on the
	# first (CR 707.10c).
	if new_targets.is_empty() and original != null:
		var cloned_groups: Array = []
		for group in original.target_groups:
			cloned_groups.append((group as Array).duplicate())
		made.target_groups = cloned_groups
	elif original != null and not original.target_groups.is_empty():
		var shaped: Array = []
		var at := 0
		for group in original.target_groups:
			var size: int = (group as Array).size()
			var slice: Array = []
			for _i in size:
				if at < refs.size():
					slice.append(refs[at])
					at += 1
			shaped.append(slice)
		while at < refs.size():          # extra refs: one group each
			shaped.append([refs[at]])
			at += 1
		made.target_groups = shaped
	else:
		var groups: Array = []
		for t in refs:
			groups.append([t])
		made.target_groups = groups
	# A copy that keeps the original's targets keeps the OBJECTS the
	# original was cast at (CR 707.10 copies the choices; CR 400.7) — a
	# target that has blinked since is no target of the copy either. New
	# targets are pinned to what stands there now.
	if new_targets.is_empty() and original != null:
		made.target_incarnations = original.target_incarnations.duplicate()
	_pin_target_incarnations(made)
	made.description = "%s copies %s" % [
		players[controller].player_name, spell.data.card_name]
	# A stack id of its own, as every other stack object gets (bug pass
	# 2026-10-03: every copy used to be id 0, so a forecast's "was this
	# here already?" could not tell two of them, or a copy and the default,
	# apart). _rec_stack_push above journaled the counter.
	made.id = _next_stack_id
	_next_stack_id += 1
	stack.append(made)
	# A copy was not CAST, so no flash rider follows it (it carries the
	# original's memory above); and its targets — after any re-aim
	# (offer_new_targets, CR 707.10c) — become the targets at the next
	# priority moment.
	copy.memory.erase("flash_cast")
	copy.memory.erase("flash_cast_serial")
	_queue_target_announcement(made)
	log_line(made.description)
	if not copy.data.stack_static_abilities.is_empty():
		recalculate()   # the copy's statics function on the stack too (CR 611.3)
	_emit_state()
	return copy


## "You may choose new targets for the copy" (CR 707.10c): let
## [param pid], the copy's controller, re-aim [param copy], slot by slot.
## Each slot of each targeting effect is one question, offered every
## object legal for that slot right now (the copy is checked as if it were
## being cast, CR 115.3 / 707.10c) minus what a sibling slot of the same
## effect already took (one object per instance of "target", CR 115.3);
## the list is a CARD question when every candidate is a card and an
## OPTION list of target_label() names otherwise, ORDERED so the leading
## entry is the heuristic's answer: [param prefer_player]'s face when a
## player may be named (Fork's copy at the opponent, Chain Lightning's at
## the player who passed it on), else the old target when it is still
## legal, else the first legal one. A slot with one legal candidate is
## kept without asking; a slot with none stays as it was (the copy fizzles
## on it like any spell, CR 608.2b). The divided share of a damage ref
## rides along onto the new ref (TargetRef.with_amount).
func offer_new_targets(copy: CardInstance, pid: int, prefer_player := -1) -> void:
	var item := find_stack_item(copy)
	if item == null or item.target_groups.is_empty():
		return
	var specs := OpponentModeCast.item_specs(item, _spell_target_specs(copy.data, item.mode))
	if specs.size() != item.target_groups.size():
		return   # a shape this helper does not understand: keep the targets
	var flat_at := 0
	for i in specs.size():
		var spec: TargetSpec = specs[i]
		var group: Array = item.target_groups[i]
		var taken: Array = []   # refs already chosen for earlier slots
		for j in group.size():
			var old: TargetRef = group[j]
			var refs: Array[TargetRef] = []
			for ref in spec.legal_targets(self, copy, taken):
				var dup := false
				for t in taken:
					if t.same_object(ref):
						dup = true
						break
				if not dup:
					refs.append(ref)
			var chosen: TargetRef = old
			if refs.size() == 1:
				chosen = refs[0]
			elif refs.size() > 1:
				chosen = _ask_new_target(copy, pid, spec, refs, old, prefer_player)
			if chosen != old:
				var replaced := chosen.with_amount(old.amount) if old.amount > 0 else chosen
				_rec(item, &"targets")
				_rec(item, &"target_groups")
				item.targets[flat_at + j] = replaced
				group[j] = replaced
				_pin_new_target(item, replaced)   # chosen now (CR 707.10c, 400.7)
				log_line("%s's copy is aimed at %s" % [
					copy.data.card_name, target_label(replaced)])
				chosen = replaced
			taken.append(chosen)
		flat_at += group.size()
	_emit_state()


## One slot of [method offer_new_targets]: the ordered question and its
## answer. Never optional — a stale answer is the leading candidate.
func _ask_new_target(copy: CardInstance, pid: int, spec: TargetSpec,
		refs: Array[TargetRef], old: TargetRef, prefer_player: int) -> TargetRef:
	var lead: TargetRef = null
	if prefer_player >= 0:
		for ref in refs:
			if ref.is_player and ref.player_id == prefer_player:
				lead = ref
				break
	if lead == null:
		for ref in refs:
			if ref.same_object(old):
				lead = ref
				break
	if lead == null:
		lead = refs[0]
	var ordered: Array[TargetRef] = [lead]
	for ref in refs:
		if ref != lead:
			ordered.append(ref)
	var prompt := "%s: Select %s for the copy." % [copy.data.card_name, spec.description]
	var cards: Array[CardInstance] = []
	for ref in ordered:
		if ref.is_player or ref.is_damage or ref.is_ability:
			cards.clear()
			break
		cards.append(find_instance(ref.instance_id))
	if not cards.is_empty():
		var pick := agents[pid].choose_card(self, pid, cards, prompt, false, false, true)
		var at := cards.find(pick)
		return ordered[at] if at >= 0 else lead
	var labels: Array[String] = []
	for ref in ordered:
		labels.append(target_label(ref))
	var index := agents[pid].choose_option(self, pid, labels, prompt, 0, false, true)
	if index < 0 or index >= ordered.size():
		return lead
	return ordered[index]


# ------------------------------------------------------------------- ante --
# The 1997 game is played FOR ANTE (CR 407, and Shandalar's whole economy):
# each player stakes a card before the duel, the ante zone is public, and
# the winner takes every card in it. The opening stake is stake_ante(),
# which a driver calls AFTER setup() and BEFORE deal_opening_hands() —
# the manual's own order (p.118, "after the ante but before the shuffle").
# SETTLING the ante when the duel ends is the ADVENTURE layer's job and is
# deliberately absent here (docs/duel-todo.md §7). Cards can move into and out of the ante
# mid-game (Contract from Below, Jeweled Bird), and two of them change a
# card's OWNER permanently (Bronze Tablet, Tempest Efreet) — which is what
# decides who keeps it once the game is settled. A card lives in the ante
# array of the player who owns it.

## Every card in the ante, both players, owner order.
func all_ante() -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for p in players:
		out.append_array(p.ante)
	return out


## Move [param inst] into the ante from wherever it is. Tokens can't be
## anted (they would cease to exist, CR 704.5e). True when it went — the
## "if you do" of Jeweled Bird. False, moving nothing, in a duel NOT
## played for ante (the owner's ruling of 2026-10-21; the backstop behind
## [method not_for_ante_refusal], as for [method ante_top_of_library]).
func move_to_ante(inst: CardInstance) -> bool:
	if not ante_enabled:
		return false
	# A phased-out permanent can't be affected (CR 702.26b) — moved, it
	# ended in the ante still listed in MtgPlayer.phased_out.
	if inst == null or inst.is_token or inst.zone == Mtg.Zone.ANTE or inst.phased_out:
		return false
	if _exile_departure_instead(inst): return false
	var was_battlefield := inst.zone == Mtg.Zone.BATTLEFIELD
	if was_battlefield:
		_rec_departure(inst, inst.owner_id, Mtg.Zone.ANTE)
		_detach_departing_aura(inst)
	else:
		_rec_move(inst, inst.owner_id, Mtg.Zone.ANTE)
	_remove_from_zone(inst)
	if was_battlefield:
		_battlefield_order.erase(inst.id)
		_battlefield_changed()   # every derived index reads the battlefield
		# CR 506.4: a permanent that leaves the battlefield is removed from
		# combat. Without this a dead, bounced or anted ATTACKER kept its
		# entry and the defender could still spend a blocker on it (exile
		# and arrival were already guarded; these paths were the gap).
		combat.forget(inst.id)
		var ante_controller := inst.controller_id
		var ante_memory := inst.memory.duplicate()
		# Same order as every other battlefield exit: wipe first (which
		# snapshots last known information, CR 608.2h), set the new zone,
		# then let the departing card hear its own leave-trigger — a
		# listener that reads the zone (Lich asks for the graveyard) must
		# see where the card went, as on every other exit.
		inst.clear_battlefield_state()
		inst.zone = Mtg.Zone.ANTE
		dispatch_event(Mtg.EventType.LEAVES_BATTLEFIELD,
			{"instance": inst, "from_controller": ante_controller,
				"memory": ante_memory}, inst)
		continuous.forget_instance(inst.id)
		_run_leave_hook(inst, ante_controller, ante_memory)
		inst.restore_printed_identity()
	inst.zone = Mtg.Zone.ANTE
	players[inst.owner_id].ante.append(inst)
	log_line("%s is put into the ante" % inst.data.card_name)
	recalculate()
	_emit_state()
	return true


## Whether this duel is played FOR ANTE — the original's `&Ante` match
## parameter (`Program/Text.res:2861`, `@SHELLPAGE_SINGLEDUEL`) and the
## manual's Gauntlet checkbox (p.138: *"ANTE is a checkbox that determines
## whether you play each duel for an ante card"*). Set by
## [method stake_ante] and by nothing else; the duel screen and the
## adventure layer read it — a duel that was not played for ante has
## nothing to settle when it ends — and so do the rules, since the owner's
## ruling of 2026-10-21: in a duel NOT played for ante the nine cards that
## print [constant NOT_FOR_ANTE_LINE] do nothing
## ([method not_for_ante_refusal]) and nothing reaches the ante
## ([method ante_top_of_library], [method move_to_ante]).
##
## OFF unless something stakes. An ante is a card LIFTED OUT OF A LIBRARY
## and one RNG draw spent, so every caller that does not ask for one — the
## Deck Lab, the AI benchmarks, `start()`, every headless test, a `Test
## hands` duel (`DuelConfig.for_test`), an SGManalink table — keeps the
## exact shuffle and the exact opening hand it had before ante existed.
var ante_enabled := false


## The first line of the nine ANTE CARDS' Oracle text (Contract from Below,
## Darkpact, Demonic Attorney, Jeweled Bird, Bronze Tablet, Rebirth,
## Tempest Efreet, Timmerian Fiends, Amulet of Quoz) — the line that makes
## each of them an ante card, and the one the engine reads to know it.
const NOT_FOR_ANTE_LINE := "Remove this card from your deck before playing if you're not playing for ante."


## Is [param data] an ANTE CARD — does its Oracle text begin with
## [constant NOT_FOR_ANTE_LINE]? Read off the text rather than a list of
## names, so a copy of one (a Clone that entered as a Tempest Efreet) is
## one too, as its copied text says.
static func is_ante_card(data: CardData) -> bool:
	return data != null and data.oracle_text.begins_with(NOT_FOR_ANTE_LINE)


## THE ANTE CARDS IN A DUEL NOT PLAYED FOR ANTE (the owner's ruling of
## 2026-10-21, verbatim: *"fix ante off (only back side of mtg cards shown
## instead of ante, no ante used!)"*). Each of the nine prints *"Remove this
## card from your deck before playing if you're not playing for ante."* —
## a rule a paper player obeys before the game and a deck here may not
## (a Deck Lab deck, a Test hands position, a free-play duel with Ante
## unticked). So the line is enforced where it can be: with
## [member ante_enabled] off such a card DOES NOTHING — its spell cannot be
## cast and its abilities cannot be activated — and this is the one
## reason every asker hears: [method _cast_announce_checks] (so
## [method cast_timing_refusal], [method cast_refusal] and the cast
## itself) and [method ability_timing_refusal] (so
## [method activation_refusal], [method activate_ability], the AI's
## legal-move reads and the duel screen's cues). Without it Contract from
## Below was a {B} draw-seven and Amulet of Quoz a coin flip for the game
## in a duel that had no ante at all. "" when the card may act.
func not_for_ante_refusal(inst: CardInstance) -> String:
	if ante_enabled or inst == null or not is_ante_card(inst.data):
		return ""
	# The owner, 2026-10-21: *"Message player - ante must be on for this card!"*
	return "Ante must be on for %s: this duel is not played for ante" % inst.data.card_name


## STAKE THE OPENING ANTE: [param count] cards out of [param pid]'s deck,
## into the ante zone, before the opening hands are dealt. Returns what was
## staked (empty if the library could not supply it).
##
## THE MANUAL, p.60: *"Before the duel begins, both players put up one or
## more cards from their decks as ante. In Shandalar, whoever wins the duel
## will get to keep the ante cards."* One card each is the default because
## the original's own option is singular — *"whether you play each duel for
## AN ANTE CARD"* (p.138) — while `count` stays open because the manual says
## "one or more" and the Challenge screen offers *"the card (or one of the
## cards) you stand to win"* (p.42).
##
## WHEN, exactly: the ante comes off the deck BEFORE the shuffle. The manual
## pins the order in passing, describing the minimum-deck padding as random
## basic lands added to your library *"(after the ante but before the
## shuffle)"* (p.118). We shuffle in [method setup], so this picks a
## UNIFORMLY RANDOM card out of the already-shuffled library instead —
## distributionally identical to drawing one from the unshuffled deck and
## shuffling the rest, and one `rng` draw either way.
##
## [param exclude_basic_lands] is SHANDALAR'S OWN KINDNESS, and it applies
## to the player's stake only: the FAQ's question 1.9, *"Why don't I ante
## basic lands? Basic lands are too weak a card to ante"* — while the
## creature you are duelling may perfectly well put up a Mountain, as the
## owner's 1997 screenshot shows Cromer doing. Only BASIC lands are spared;
## a Strip Mine or a Library of Alexandria is a real card and a real stake.
## A deck with nothing but basic lands falls back to them rather than
## refusing to stake (the original loses that duel outright — FAQ 1.9 —
## which is an adventure-layer verdict, not a rules one).
##
## Deterministic: `rng` only, per the engine's contract.
func stake_ante(pid: int, count := 1, exclude_basic_lands := false) -> Array[CardInstance]:
	var staked: Array[CardInstance] = []
	if pid < 0 or pid >= players.size() or count <= 0:
		return staked
	var p := players[pid]
	for _i in count:
		var pool: Array[CardInstance] = []
		if exclude_basic_lands:
			for inst in p.library:
				if not (inst.data.supertypes & Mtg.Supertype.BASIC):
					pool.append(inst)
		if pool.is_empty():
			pool.assign(p.library)
		if pool.is_empty():
			break
		var picked: CardInstance = pool[rng.randi_range(0, pool.size() - 1)]
		_rec_move(picked, pid, Mtg.Zone.ANTE)
		_library_top_moved(p, picked)
		p.library.erase(picked)
		picked.zone = Mtg.Zone.ANTE
		p.ante.append(picked)
		staked.append(picked)
		log_line("%s antes %s" % [p.player_name, picked.data.card_name])
	if not staked.is_empty():
		_rec(self, &"ante_enabled")
		ante_enabled = true
		_emit_state()
	return staked


# --- part B (W2): the adventure's named stakes ---
#
# THE ADVENTURE CHOOSES THE STAKES ITSELF. A creature's meeting draws both
# antes before the duel (`world_lair_monster_encounter.c:1576-1611`), a
# ruled town picks the adventurer's by its seed walk (`visitLocation.c`),
# and a lair puts up a hoard of rares the creature never had in its deck
# (`RunRandomCreatureAnteDuel`, `:517-601`). So two doors besides the
# random [method stake_ante], both called between [method setup] and the
# deal, and both PLAYING THE DUEL FOR ANTE even when they name nothing (the
# adventurer at a lair stakes nothing, and the duel is still for the
# hoard):
#  - [method stake_named_ante]: the named cards are LIFTED OUT OF THE
#    LIBRARY — 1997 marked them `0x8000` in the deck so no draw could reach
#    them (`duel.c:2360-2370`);
#  - [method stake_extra_ante]: the named cards are MADE straight into the
#    ante — a lair's hoard; the adventurer's own card when it plays a
#    creature's deck ("Why don't you try this deck!").
# Neither SETTLES anything when the duel ends: the adventure moves its own
# cards (docs/duel-todo.md §7), reading the piles by owner.
#
# A stake stays in the ante whatever the hand does. [ours: 1997 slip —
# after the adventurer's mulligan `play_duel` cleared every deck mark and
# marked only the FIRST stake out again (`duel.c:2419-2430`), so a ruled
# town's second and third stakes went back into the deck the redraw and
# the library were drawn from.]

## Lift each of [param names] out of [param pid]'s library into its ante,
## one copy per name (a name twice stakes two copies). A name the library
## does not hold is logged and skipped. Returns what was staked. Sets
## [member ante_enabled] whatever it finds.
func stake_named_ante(pid: int, names: Array) -> Array[CardInstance]:
	var staked: Array[CardInstance] = []
	if pid < 0 or pid >= players.size():
		return staked
	var p := players[pid]
	for card_name in names:
		var data := _known_card(String(card_name))
		var wanted := data.card_name if data != null else String(card_name)
		var picked: CardInstance = null
		for i in range(p.library.size() - 1, -1, -1):
			if p.library[i].data.card_name == wanted:
				picked = p.library[i]
				break
		if picked == null:
			log_line("%s has no %s in the library to ante" % [p.player_name, wanted])
			continue
		_rec_move(picked, pid, Mtg.Zone.ANTE)
		_library_top_moved(p, picked)
		p.library.erase(picked)
		picked.zone = Mtg.Zone.ANTE
		p.ante.append(picked)
		staked.append(picked)
		log_line("%s antes %s" % [p.player_name, picked.data.card_name])
	_rec(self, &"ante_enabled")
	ante_enabled = true
	_emit_state()
	return staked


## Make each of [param names] as a new card OWNED by [param pid] straight in
## its ante — a card from outside the deck, so not added to the decklist
## (it is not a card the deck holds; the ante is public all the same).
## An unknown name is logged and skipped. Returns what was staked. Sets
## [member ante_enabled] whatever it finds.
func stake_extra_ante(pid: int, names: Array) -> Array[CardInstance]:
	var staked: Array[CardInstance] = []
	if pid < 0 or pid >= players.size():
		return staked
	var p := players[pid]
	for card_name in names:
		var data := _known_card(String(card_name))
		if data == null:
			log_line("No card %s can be anted" % String(card_name))
			continue
		var inst := CardInstance.new(data, _next_instance_id, pid)
		_next_instance_id += 1
		_instances[inst.id] = inst
		inst.zone = Mtg.Zone.ANTE
		p.ante.append(inst)
		staked.append(inst)
		log_line("%s antes %s" % [p.player_name, data.card_name])
	_rec(self, &"ante_enabled")
	ante_enabled = true
	_emit_state()
	return staked
# --- end part B (W2) ---


## Ante the top card of [param pid]'s library (Contract from Below,
## Demonic Attorney, Rebirth). Returns the card, or null on an empty library
## — and null, moving nothing, in a duel NOT played for ante (the owner's
## ruling of 2026-10-21: there nothing ever reaches the ante; the cards
## that would ask are refused first, [method not_for_ante_refusal], and
## this is the backstop).
func ante_top_of_library(pid: int) -> CardInstance:
	if not ante_enabled:
		return null
	var p := players[pid]
	if p.library.is_empty():
		return null
	var inst: CardInstance = p.library.back()
	_rec_move(inst, inst.owner_id, Mtg.Zone.ANTE)
	_library_top_moved(p)
	p.library.pop_back()
	inst.zone = Mtg.Zone.ANTE
	players[inst.owner_id].ante.append(inst)
	log_line("%s antes %s from the top of their library" % [
		p.player_name, inst.data.card_name])
	_emit_state()
	return inst


## Take [param inst] out of the ante into [param to_zone] (Jeweled Bird
## dumps the ante into a graveyard; Darkpact pulls one back onto a library).
func remove_from_ante(inst: CardInstance, to_zone: int) -> void:
	if inst == null or inst.zone != Mtg.Zone.ANTE:
		return
	_rec_move(inst, inst.owner_id, to_zone)
	players[inst.owner_id].ante.erase(inst)
	if to_zone == Mtg.Zone.GRAVEYARD:
		# Pack 10 E4: through THE graveyard door — a new graveyard object
		# (CR 400.7), Forbidden Crypt's "exile it instead" (CR 614.1), and
		# the arrival announced (CR 603.6a). It used to be appended here.
		log_line("%s leaves the ante" % inst.data.card_name)
		_land_in_graveyard(inst)
		_emit_state()
		return
	inst.zone = to_zone
	match to_zone:
		Mtg.Zone.HAND:      players[inst.owner_id].hand.append(inst)
		Mtg.Zone.EXILE:     players[inst.owner_id].exile.append(inst)
		Mtg.Zone.LIBRARY:
			_library_top_moved(players[inst.owner_id])
			players[inst.owner_id].library.append(inst)
		_:
			inst.zone = Mtg.Zone.ANTE
			players[inst.owner_id].ante.append(inst)
			return
	log_line("%s leaves the ante" % inst.data.card_name)
	_emit_state()


## EVERY PERMANENT CHANGE OF OWNER this duel, in order (part B, W2): one
## `{"id", "card", "from", "to"}` per [method change_owner] — the instance
## id, its printed name (the physical card, whatever it is a copy of now),
## the old owner and the new. An owner change is the one thing that
## outlives the duel, and the adventure settles it after the duel from this
## list (`DuelReport.owner_changes`). Journaled, so a search that explored
## a Tempest Efreet leaves no line behind.
var owner_changes: Array[Dictionary] = []


## PERMANENT change of ownership (Bronze Tablet, Tempest Efreet, Darkpact).
## The card physically moves to the new owner's copy of its current zone —
## an owner change is the one thing that outlives the duel, and it is noted
## in [member owner_changes].
func change_owner(inst: CardInstance, new_owner: int) -> void:
	# A phased-out permanent can't be affected (CR 702.26b) — moved, it was
	# appended to a battlefield list while still parked (Bronze Tablet).
	if inst == null or inst.owner_id == new_owner or inst.is_token or inst.phased_out:
		return
	var zone := inst.zone
	_rec(self, &"owner_changes")
	owner_changes = owner_changes.duplicate()
	owner_changes.append({"id": inst.id, "card": inst.printed_data.card_name,
		"from": inst.owner_id, "to": new_owner})
	if undo_log != null:
		_rec(inst, &"owner_id")
		_rec(inst, &"controller_id")
		var field: StringName = ZONE_FIELD.get(zone, &"")
		if field != &"":
			_rec(players[new_owner], field)
	_remove_from_zone(inst)
	var was_controller := inst.controller_id
	inst.owner_id = new_owner
	if zone != Mtg.Zone.BATTLEFIELD:
		inst.controller_id = new_owner
	match zone:
		Mtg.Zone.ANTE:       players[new_owner].ante.append(inst)
		# Pack 10 E4: into ANOTHER player's graveyard — another zone, so a
		# new object (CR 400.7) — through THE graveyard door: the new
		# owner's Forbidden Crypt exiles it (Tempest Efreet "into that
		# player's graveyard"), else the arrival is announced (CR 603.6a).
		Mtg.Zone.GRAVEYARD:  _land_in_graveyard(inst, was_controller)
		Mtg.Zone.HAND:       players[new_owner].hand.append(inst)
		Mtg.Zone.EXILE:      players[new_owner].exile.append(inst)
		Mtg.Zone.LIBRARY:
			_library_top_moved(players[new_owner])
			players[new_owner].library.append(inst)
		Mtg.Zone.BATTLEFIELD:
			players[inst.controller_id].battlefield.append(inst)
	log_line("%s now owns %s" % [players[new_owner].player_name, inst.data.card_name])
	_emit_state()


## A TOKEN changes owner (Timmerian Fiends' exchange with an artifact
## token; CR 111.2 gives a token an owner). [method change_owner] is for
## cards: it notes the change for after the duel, and a token is no card —
## nothing of it outlives the duel, so nothing is noted here. A token sits
## on its CONTROLLER'S battlefield and nowhere else, so no list moves.
func change_token_owner(inst: CardInstance, new_owner: int) -> void:
	if inst == null or not inst.is_token or inst.owner_id == new_owner \
			or inst.zone != Mtg.Zone.BATTLEFIELD or inst.phased_out:
		return
	_rec(inst, &"owner_id")
	inst.owner_id = new_owner
	log_line("%s now owns %s" % [players[new_owner].player_name, inst.data.card_name])
	_emit_state()


## Pull [param inst] out of whichever zone array currently holds it. Does
## not touch inst.zone, and does not touch the battlefield TIMESTAMP order
## (a change of owner keeps a permanent's place in it) — callers that
## really move a card off the battlefield clear that themselves.
## Zone -> the [MtgPlayer] array that holds a card in it. Used by the search
## journal to record exactly the one list a zone change disturbs.
## Mtg.Zone.STACK is absent on purpose: the stack lives on the game.
const ZONE_FIELD := {
	Mtg.Zone.LIBRARY: &"library",
	Mtg.Zone.HAND: &"hand",
	Mtg.Zone.BATTLEFIELD: &"battlefield",
	Mtg.Zone.GRAVEYARD: &"graveyard",
	Mtg.Zone.EXILE: &"exile",
	Mtg.Zone.ANTE: &"ante",
}


func _remove_from_zone(inst: CardInstance) -> void:
	if undo_log != null:
		# Record only the array the card is actually leaving. Recording all
		# six a side was measured at a third of a node's cost on a wide
		# board, because a duplicate of an 80-permanent battlefield is not
		# free. An unknown zone falls back to all of them.
		var field: StringName = ZONE_FIELD.get(inst.zone, &"")
		for p in players:
			if field != &"":
				undo_log.record(p, field, p.get(field))
			else:
				for f in ZONE_FIELD.values():
					undo_log.record(p, f, p.get(f))
	for p in players:
		_library_top_moved(p, inst)   # only when it was that library's top card
		p.library.erase(inst)
		p.hand.erase(inst)
		p.graveyard.erase(inst)
		p.exile.erase(inst)
		p.ante.erase(inst)
		p.battlefield.erase(inst)


## Replace one seat's DecisionAgent (the AI registers itself here).
func set_agent(pid: int, agent: DecisionAgent) -> void:
	agents[pid] = agent
	agent.prepare(self, pid)


## Discard specific cards from [param pid]'s hand (agent-chosen discards).
## [param by_effect] says a spell or ability's EFFECT is doing the
## discarding — the default, and what almost every caller is. The
## exceptions pass false: a discard paid as a COST (Land's Edge, Jandor's
## Ring — CR 601.2h, no effect has resolved) and the cleanup step's
## hand-size discard (a turn-based action, CR 514.1). The distinction is
## Library of Leng's: only an effect's discard may go to the top of the
## library instead ([method _discard_to_library_instead]).
func discard_cards(pid: int, cards: Array, by_effect := true) -> void:
	var p := players[pid]
	var fired: Array[CardInstance] = []
	for inst in cards:
		if inst == null or not p.hand.has(inst):
			continue
		if inst.data.on_discarded.is_valid():
			fired.append(inst)
		if _discard_to_library_instead(pid, inst, by_effect):
			_announce_discard(pid, inst, by_effect, true)
			continue
		_rec_move(inst, pid, Mtg.Zone.GRAVEYARD)
		p.hand.erase(inst)
		log_line("%s discards %s" % [p.player_name, inst.data.card_name])
		_land_in_graveyard(inst)   # still a discard when Forbidden Crypt exiles it
		_announce_discard(pid, inst, by_effect, false)
	_emit_state()
	# After the whole discard, so a card that punishes the discarder sees a
	# settled hand (CR 603.2 — the ability triggers on the event, and every
	# card in one instruction leaves together).
	for inst in fired:
		inst.data.on_discarded.call(self, inst, pid, _resolving_controller)


## Search [param pid]'s library for a card matching [param filter] (their
## agent chooses among candidates), put it into their hand, shuffle.
## Null filter = any card. The searching player sees their whole library
## (CR 701.19b) — candidates are the real list.
## [param to_battlefield]: the found card enters the battlefield instead of
## the hand (Untamed Wilds) — via _put_on_battlefield, so ETB rules
## (summoning sickness, enters-tapped, triggers) all apply.
## Search [param pid]'s library for a card matching [param filter] and
## REMOVE it, shuffling afterwards — the caller decides where it goes
## (Transmute Artifact puts it onto the battlefield or buries it depending
## on a payment). Returns null when nothing is found.
func pick_from_library(pid: int, filter: Callable, prompt: String) -> CardInstance:
	var p := players[pid]
	var candidates: Array[CardInstance] = []
	for inst in p.library:
		if not filter.is_valid() or filter.call(inst):
			candidates.append(inst)
	var chosen := agents[pid].choose_card(self, pid, candidates, prompt, true)
	# The library is rewritten on BOTH paths — the pick leaves it and the
	# shuffle reorders it — so it is journaled once here, as
	# search_library does; the card's own zone is recorded by whichever
	# helper the caller then puts it somewhere with (2026-09-02).
	_rec(p, &"library")
	if chosen == null or not p.library.has(chosen):
		log_line("%s searches their library and finds nothing" % p.player_name)
		_shuffle(p.library)
		_emit_state()
		return null
	p.library.erase(chosen)
	# Private: the caller decides where it goes next, and that move says
	# what the table may learn (bug pass 2026-10-03).
	log_line("%s searches their library and finds %s" % [
		p.player_name, chosen.data.card_name], null, "", pid,
		"%s searches their library and finds a card" % p.player_name)
	_shuffle(p.library)
	_emit_state()
	return chosen


## Put a card that is currently in NO zone array (just picked out of a
## library) onto the battlefield under [param controller].
func put_into_play(inst: CardInstance, controller: int) -> void:
	if inst == null:
		return
	_put_on_battlefield(inst, controller)

## Search effects with an explicit tapped entry must not fire became-tapped
## events or let arrival listeners see the land untapped (CR 614.1c).
func put_library_card_onto_battlefield(inst: CardInstance, controller: int, tapped := false) -> void:
	if inst == null or inst.zone != Mtg.Zone.LIBRARY: return
	_rec_move(inst, controller, Mtg.Zone.BATTLEFIELD)
	_library_top_moved(players[inst.owner_id], inst)
	players[inst.owner_id].library.erase(inst)
	_put_on_battlefield(inst, controller, null, tapped)


## Put a card from a player's HAND onto the battlefield without casting it
## (Eureka, Gaea's Touch, Triassic Egg, Goblin Wizard). The card leaves the
## hand first — [method put_into_play] alone expects a card that is already
## out of every zone array, and leaving it in the hand would let the same
## card be offered twice.
func put_from_hand_into_play(inst: CardInstance, controller: int) -> void:
	if inst == null or inst.zone != Mtg.Zone.HAND:
		return
	# _put_on_battlefield journals the ARRIVAL; the hand it leaves is this
	# helper's to record, or an unwind puts the card's zone back to HAND
	# with no hand holding it — a phantom (2026-09-02).
	_rec_move(inst, controller, Mtg.Zone.BATTLEFIELD)
	players[inst.owner_id].hand.erase(inst)
	_put_on_battlefield(inst, controller)


## Put a card that was just picked out of a library into its owner's
## graveyard (Transmute Artifact's unpaid difference).
func put_into_graveyard(inst: CardInstance) -> void:
	if inst == null:
		return
	# A card still marked as in the LIBRARY (picked out of it, or moved by
	# card_to_graveyard_from_anywhere) is making the library -> graveyard
	# trip Gaea's Blessing listens for.
	var from_library := inst.zone == Mtg.Zone.LIBRARY
	_rec_move(inst, inst.owner_id, Mtg.Zone.GRAVEYARD)
	if _land_in_graveyard(inst):   # Forbidden Crypt exiles it instead
		log_line("%s is put into its owner's graveyard" % inst.data.card_name)
	_emit_state()
	if from_library:
		_announce_library_to_graveyard(inst.owner_id, inst)


## Unqualified move from anywhere (Timmerian Fiends), not discard, destroy
## or counter. Battlefield departures still observe replacement effects,
## LKI and leaves/dies triggers, without an intermediate zone.
func card_to_graveyard_from_anywhere(inst: CardInstance) -> void:
	if inst == null or inst.zone == Mtg.Zone.GRAVEYARD: return
	if inst.zone == Mtg.Zone.BATTLEFIELD:
		_move_to_graveyard(inst, inst.is_creature())
		return
	_rec_move(inst, inst.owner_id, Mtg.Zone.GRAVEYARD)
	if inst.zone == Mtg.Zone.STACK:
		_rec(self, &"stack")
		for index in range(stack.size() - 1, -1, -1):
			if stack[index].kind == Mtg.StackKind.SPELL and stack[index].card == inst:
				_spell_leaves_stack(inst, stack[index])
				stack.remove_at(index)
		_forget_x(inst)
		_spell_goes_home(inst)
	_remove_from_zone(inst)
	put_into_graveyard(inst)


## Search [param pid]'s library for a card matching [param filter], put it
## into their hand (or, with [param to_battlefield], onto the battlefield
## through the full ETB path), then shuffle. The searching player's agent
## chooses among the real candidates — they see their whole library
## (CR 701.19b) — and "fail to find" is legal, so a null choice is honoured.
## [param shuffle_after] false leaves the library UNSHUFFLED for a caller
## that searches several times and shuffles once at the end (Land Tax's
## "up to three basic land cards ... then shuffle" — CR 701.19a puts the
## shuffle after the whole search); it then owes [method shuffle_library].
## A nonempty [param reveal_title] publicly reveals the found card. Leave
## empty for private searches such as Demonic Tutor.
func search_library(pid: int, filter: Callable, prompt: String,
		to_battlefield := false, shuffle_after := true, reveal_title := "") -> void:
	var p := players[pid]
	var candidates: Array[CardInstance] = []
	for inst in p.library:
		if not filter.is_valid() or filter.call(inst):
			candidates.append(inst)
	var chosen := agents[pid].choose_card(self, pid, candidates, prompt, true)
	if chosen != null and p.library.has(chosen):
		if not reveal_title.is_empty():
			reveal_information(-1, reveal_title, [chosen.data.card_name])
		_rec_move(chosen, pid, Mtg.Zone.HAND)
		_library_top_moved(p, chosen)
		p.library.erase(chosen)
		# A private search (Demonic Tutor) names its card to its searcher
		# only; a revealed one, or one that goes onto the battlefield face
		# up, is public (bug pass 2026-10-03).
		var public_find := "" if not reveal_title.is_empty() or to_battlefield \
			else "%s searches their library and finds a card" % p.player_name
		log_line("%s searches their library and finds %s" % [
			p.player_name, chosen.data.card_name], null, "", pid, public_find)
		if to_battlefield:
			_put_on_battlefield(chosen, pid)
		else:
			chosen.zone = Mtg.Zone.HAND
			p.hand.append(chosen)
	else:
		log_line("%s searches their library and finds nothing" % p.player_name)
	if shuffle_after:
		_rec(p, &"library")
		_shuffle(p.library)
	_emit_state()


## Discard [param pid]'s whole hand (Wheel of Fortune). An effect's
## discard, so with a Library of Leng each card may go to the top of the
## library instead — the Library + Wheel trick that keeps a hand, the 1997
## help's own example of a discard the Library catches.
func discard_hand(pid: int) -> void:
	var p := players[pid]
	if undo_log != null:
		_rec(p, &"hand")
		_rec(p, &"graveyard")
		for inst in p.hand:
			_rec(inst, &"zone")
	# The cards' own "when you discard this" abilities (Psychic Purge,
	# Pack 10's B8 found them silent under Wheel of Fortune), fired after
	# the whole hand has gone, as discard_cards fires them.
	var fired: Array[CardInstance] = []
	while not p.hand.is_empty():
		var inst: CardInstance = p.hand[-1]
		if inst.data.on_discarded.is_valid():
			fired.append(inst)
		if _discard_to_library_instead(pid, inst, true):
			_announce_discard(pid, inst, true, true)
			continue
		p.hand.pop_back()
		_land_in_graveyard(inst)   # (Forbidden Crypt: exiled, still discarded)
		_announce_discard(pid, inst, true, false)
	log_line("%s discards their hand" % p.player_name)
	_emit_state()
	for inst in fired:
		inst.data.on_discarded.call(self, inst, pid, _resolving_controller)


## One card has left [param pid]'s hand as a discard — say so on the
## event bus ([constant Mtg.EventType.CARD_DISCARDED]), for the table's
## ear. After the move, never before: a listener that reads the card's
## zone must see where it went.
func _announce_discard(pid: int, inst: CardInstance, by_effect: bool,
		to_library: bool) -> void:
	dispatch_event(Mtg.EventType.CARD_DISCARDED, {
		"player": pid, "instance": inst,
		"by_effect": by_effect, "to_library": to_library,
		"effect_controller": current_resolution_controller() if by_effect else -1}, inst)


## Library of Leng's second half (CR 614.1a-style "instead"): with
## [member MtgPlayer.discard_to_library_top] set and an EFFECT doing the
## discarding, the discarder is asked whether [param inst] goes to the top
## of their library instead of the graveyard. Returns true when it did —
## the card has left the hand and is on top of the library; the caller
## skips its own graveyard move. It is STILL a discard ("you are still
## discarding, just to your library" — Duel.hlp, Library of Leng), so the
## card's on-discard trigger fires either way.
##
## Hint: a spell is worth drawing again next turn, a land is not.
func _discard_to_library_instead(pid: int, inst: CardInstance,
		by_effect: bool) -> bool:
	var p := players[pid]
	if not by_effect or not p.discard_to_library_top:
		return false
	var keep := agents[pid].choose_yes_no(self, pid,
		"Library of Leng: Put %s on top of your library instead of into your graveyard?"
			% inst.data.card_name, not inst.is_land())
	if not keep:
		return false
	_rec_move(inst, pid, Mtg.Zone.LIBRARY)
	p.hand.erase(inst)
	inst.zone = Mtg.Zone.LIBRARY
	_library_top_moved(p)
	p.library.append(inst)
	# Library of Leng: the card goes from the hand to the top of the
	# library — both hidden — so only its owner hears its name.
	log_line("%s discards %s to the top of their library" % [
		p.player_name, inst.data.card_name], null, "", pid,
		"%s discards a card to the top of their library" % p.player_name)
	return true


## Shuffle [param pid]'s hand and graveyard into their library
## (Timetwister's per-player reset). The caller draws afterwards.
func shuffle_hand_and_graveyard_into_library(pid: int) -> void:
	var p := players[pid]
	if undo_log != null:
		_rec(p, &"hand")
		_rec(p, &"graveyard")
		_rec(p, &"library")
		for inst in p.hand:
			_rec(inst, &"zone")
		for inst in p.graveyard:
			_rec(inst, &"zone")
	for inst in p.hand:
		inst.zone = Mtg.Zone.LIBRARY
		p.library.append(inst)
	for inst in p.graveyard:
		inst.zone = Mtg.Zone.LIBRARY
		p.library.append(inst)
	p.hand.clear()
	p.graveyard.clear()
	_shuffle(p.library)
	log_line("%s shuffles hand and graveyard into their library" % p.player_name)
	_emit_state()


## Move a creature card from a graveyard to its owner's hand (Raise Dead).
func return_from_graveyard_to_hand(inst: CardInstance) -> void:
	if inst.zone != Mtg.Zone.GRAVEYARD:
		return
	_rec_move(inst, inst.owner_id, Mtg.Zone.HAND)
	players[inst.owner_id].graveyard.erase(inst)
	inst.zone = Mtg.Zone.HAND
	players[inst.owner_id].hand.append(inst)
	log_line("%s returns from the graveyard to %s's hand" % [
		inst.data.card_name, players[inst.owner_id].player_name])
	_emit_state()


## Move a card from a graveyard to the TOP of its owner's library
## (Drafna's Restoration, Ring of Ma'rûf's cousins). The card keeps no
## battlefield state — it never had any in the graveyard.
func return_from_graveyard_to_library_top(inst: CardInstance) -> void:
	if inst.zone != Mtg.Zone.GRAVEYARD:
		return
	_rec_move(inst, inst.owner_id, Mtg.Zone.LIBRARY)
	players[inst.owner_id].graveyard.erase(inst)
	inst.zone = Mtg.Zone.LIBRARY
	# The library's TOP is the END of the array (draw_cards pops the back),
	# so cards land on top in the order they are handed to this method.
	_library_top_moved(players[inst.owner_id])
	players[inst.owner_id].library.append(inst)
	log_line("%s goes on top of %s's library" % [
		inst.data.card_name, players[inst.owner_id].player_name])
	_emit_state()


## Discard [param count] cards at random from [param pid]'s hand
## (Hypnotic Specter). Uses the game RNG — deterministic under a seed.
## [param by_effect] as in [method discard_cards]: a random discard paid as
## a cost passes false and Library of Leng stays out of it.
func discard_random(pid: int, count := 1, by_effect := true) -> void:
	var p := players[pid]
	for _i in count:
		if p.hand.is_empty():
			return
		var idx := rng.randi_range(0, p.hand.size() - 1)
		var inst: CardInstance = p.hand[idx]
		log_line("%s discards %s at random" % [p.player_name, inst.data.card_name])
		var to_library := _discard_to_library_instead(pid, inst, by_effect)
		if not to_library:
			_rec_move(inst, pid, Mtg.Zone.GRAVEYARD)
			p.hand.remove_at(idx)
			_land_in_graveyard(inst)
		_announce_discard(pid, inst, by_effect, to_library)
		if inst.data.on_discarded.is_valid():
			inst.data.on_discarded.call(self, inst, pid, _resolving_controller)
	_emit_state()


## Gain/lose life outside of damage.
func adjust_life(pid: int, delta: int) -> void:
	# "Players can't gain life" (Forsaken Wastes) — CR 119.7: the gain does
	# not happen, and "effects that would replace having the player gain
	# life with some other event won't be applied" — so this comes FIRST,
	# ahead of Lich's draw below. Loss is untouched.
	if delta > 0 and players[pid].cant_gain_life:
		log_line("%s can't gain life" % players[pid].player_name)
		return
	# "If you would gain life, draw that many cards instead" (Lich) — a
	# REPLACEMENT effect, so no life is gained at all.
	if delta > 0 and players[pid].life_gain_becomes_draw:
		log_line("%s draws %d instead of gaining life" % [
			players[pid].player_name, delta])
		draw_cards(pid, delta)
		return
	if undo_log != null: _rec(players[pid], &"life")
	players[pid].life += delta
	_refresh_after_life_change()   # Pack 10 E3: Serra Avatar's size is live
	if delta < 0: dispatch_event(Mtg.EventType.LIFE_LOST, {"player": pid, "amount": -delta})
	log_line("%s %s %d life (now %d)" % [players[pid].player_name,
		"gains" if delta >= 0 else "loses", absi(delta), players[pid].life])
	check_state_based_actions()


# -------------------------------------------- Pack 8 E10: player state --

## Is [param inst] — a permanent on the battlefield — the object a spell
## [param pid] CAST THIS TURN resolved into? "Target creature you cast this
## turn" (Cycle of Life). The cast is remembered by instance and the
## permanent by the timestamp it entered with, so a creature put onto the
## battlefield without being cast, one cast last turn, or one that has left
## and come back since (CR 400.7 — a new object) is not it.
func cast_this_turn_by(inst: CardInstance, pid: int) -> bool:
	if inst == null or inst.zone != Mtg.Zone.BATTLEFIELD or pid < 0 or pid >= players.size():
		return false
	for row in players[pid].cast_permanents_this_turn:
		if int(row["id"]) == inst.id and int(row["stamp"]) == inst.layer_timestamp:
			return true
	return false


## The permanent spell [param inst] that [param pid] cast has just resolved
## onto the battlefield: pin the cast to the object it became.
func _stamp_cast_permanent(inst: CardInstance, pid: int) -> void:
	if inst.zone != Mtg.Zone.BATTLEFIELD or pid < 0 or pid >= players.size():
		return
	var rows := players[pid].cast_permanents_this_turn
	for i in range(rows.size() - 1, -1, -1):
		if int(rows[i]["id"]) == inst.id and int(rows[i]["stamp"]) < 0:
			_rec(players[pid], &"cast_permanents_this_turn")
			rows[i]["stamp"] = inst.layer_timestamp
			return


## "You may spend white mana as though it were mana of any color. You may
## spend other mana only as though it were colorless mana" (Celestial
## Dawn): set [param pid]'s spending rule — [param any_mask] the colours
## that may pay any coloured pip, [param colorless_mask] the colours that
## may pay only generic mana. Call it from a [StaticAbility]: the rule is
## derived, reset by every recalculation (see [member
## ManaPool.spend_as_any]). Two such statics combine.
func set_mana_spending_rule(pid: int, any_mask: int, colorless_mask: int) -> void:
	if pid < 0 or pid >= players.size():
		return
	var pool := players[pid].mana_pool
	pool.spend_as_any |= any_mask
	pool.colorless_only |= colorless_mask


## "The same is true for spells you control and nonland cards you own that
## aren't on the battlefield" (Celestial Dawn): paint [param pid]'s cards
## off the battlefield [param color_mask] (see
## [member MtgPlayer.offzone_color]). Call it from a [StaticAbility]; the
## pipeline applies it at the end of the recalculation.
func set_offzone_color(pid: int, color_mask: int) -> void:
	if pid >= 0 and pid < players.size():
		players[pid].offzone_color = color_mask


# --------------------------------------------------------------- internals --

## Common refusals shared by every priority action.
func _act_precheck(pid: int) -> String:
	if game_over:
		return "the game is over"
	if pid < 0 or pid >= players.size():
		return "no such player"
	if awaiting_attackers:
		return "waiting for attackers to be declared"
	if awaiting_blockers:
		return "waiting for blockers to be declared"
	if awaiting_discard:
		return "waiting for the discard phase to be answered"
	if awaiting_damage_assignment:
		return "waiting for combat damage to be assigned"
	if awaiting_choice != null:
		return "waiting for a choice to be made"
	return ""


func _spell_target_specs(data: CardData, mode := 0) -> Array[TargetSpec]:
	# Auras target what they will enchant (CR 303.4a).
	if data.is_aura():
		var specs: Array[TargetSpec] = [data.aura_target]
		return specs
	var specs: Array[TargetSpec] = []
	var effects: Array = data.spell_effects
	if data.is_modal():
		effects = data.modes[clampi(mode, 0, data.modes.size() - 1)]["effects"]
	for e in effects:
		if e.target_spec != null:
			specs.append(e.target_spec)
	return specs


# -------------------------------------------------------- triggered payments --
# "You may pay {N}" / "unless you pay" costs resolved MID-TRIGGER (the
# lucky charms, Phantasmal Forces, Mana Vault, Paralyze) — mage-go's
# TryPayMana. Floating mana is used first; what's missing is produced by
# auto-tapping the payer's untapped mana sources through tap_for_mana, so
# mana triggers and became-tapped triggers all fire.
#
# EVERY SOURCE, NOT ONLY LANDS (2026-09-11). CR 605.3a: a player may
# activate a mana ability whenever a rule or effect asks them to pay a mana
# cost, which is exactly what "unless you pay {N}" is doing — so the plan
# is built by the ONE planner the AI seat and the human's own double-click
# auto-cast already share ([ManaPlanner]). Until today it scanned
# `inst.is_land()` and nothing else, and a board whose untapped mana was a
# Sol Ring, a Mox or a Mana Crypt could not pay an upkeep it plainly could:
# The Tabernacle at Pendrell Vale killed a Grizzly Bears with the Ring
# standing untapped beside it.
#
# SIMPLIFIED (engine-wide, docs/ROADMAP.md): the payer does not CHOOSE the
# sources — the planner's own order decides (sacrifice last, then a tap an
# Aura punishes, then a source that does not untap, painful after
# painless; the least surplus within those) — unless the payer marked the
# card asking "Choose the mana for its payments" ([method
# PlayerCommand.pay_by_hand], 2026-11-30); and the two shapes that would
# ASK a question to activate are left out of the plan (see [method
# _mana_ability_asks]).

## Can [param pid] cover [param cost] right now? (Pure check — the hint
## for choose_yes_no offers, and the duel screen's activatable highlight.)
## [param viewer] is the seat asking when it is not [param pid]: the
## answer then counts no hidden hand card of theirs (see [method
## ManaPlanner.sources]) — how the AI reads an opponent's blocking tax.
func can_afford_cost(pid: int, cost: ManaCost, usage_keys: Array = [],
		viewer := -1, excluded: Dictionary = {}) -> bool:
	return _payment_plan(pid, cost, usage_keys, viewer, excluded) != null


## Attempt to actually pay [param cost]. Returns true and pays, tapping
## sources as needed. Returns false when no plan covers the cost (nothing
## is touched) — or, should a plan go stale mid-execution, it stops tapping
## at the first refusal and reports failure with the mana already produced
## still floating (it empties at the end of the step, CR 500.4).
func try_pay(pid: int, cost: ManaCost, usage_keys: Array = [],
		excluded: Dictionary = {}) -> bool:
	var plan: Variant = _payment_plan(pid, cost, usage_keys, -1, excluded)
	if plan == null:
		return false
	# THE SEAT MAY NAME ITS SOURCES (a player's report, 2026-11-30: "Mana
	# Vault on upkeep — does not let you choose the mana used to untap
	# it"). A payment a RESOLUTION asks of a seat that marked the card
	# asking — "Choose the mana for its payments", the duel screen's
	# right-click menu — is tapped card by card at the seat's word (CR
	# 605.3a, [method PlayerCommand.pay_by_hand]), and whatever is still
	# owed after "Tap the rest for me" is planned afresh here. Unmarked
	# (the default), a computer seat's, or outside a resolution (an attack
	# or block tax, a special action), the plan below pays as before.
	if PlayerCommand.chooses_payment(self, pid) \
			and PlayerCommand.pay_by_hand(self, pid, cost, usage_keys, excluded, plan):
		plan = _payment_plan(pid, cost, usage_keys, -1, excluded)
		if plan == null:
			plan = []
	# THE ENGINE IS PAYING (bug pass 0.60.19, h1-1): a tap below that asks
	# (Fertile Ground's colour, Metalworker's count) is answered by this
	# plan, never held — see [member _engine_paying].
	_engine_paying += 1
	for step in plan:
		# Campaign fix-mana (2026-10-07, w1-1): covered already — a mana
		# trigger the plan did not price (Mana Flare) made the rest, and
		# every further tap would only float mana to burn.
		if players[pid].mana_pool.can_pay(cost, 0, usage_keys):
			break
		if step[0] == null:
			continue   # mana already floating — there is nothing to tap
		if ManaPlanner.run_step(self, pid, step) != "":
			break   # the plan went stale — stop before tapping more
	_engine_paying -= 1
	if not players[pid].mana_pool.can_pay(cost, 0, usage_keys):
		return false   # a tap trigger disturbed the pool — refuse safely
	players[pid].mana_pool.pay(cost, 0, usage_keys)
	log_line("%s pays %s" % [players[pid].player_name,
		cost.text if cost.text != "" else "{0}"])
	_emit_state()
	return true


## Build the tap plan covering [param cost]: Array of
## `[source, ability_index]` pairs as [method ManaPlanner.plan] builds
## them — a null source is mana already floating, which [method try_pay]
## skips — `[]` when the cost is free, or null when nothing covers it.
##
## THE PLAN IS THE SHARED PLANNER'S (2026-09-11). This used to walk the
## battlefield itself and take `inst.is_land()` only; [ManaPlanner] reads
## every untapped source the payer controls, seeds floating mana as the
## same zero-cost source this method's own simulation used to, honours
## RESTRICTED mana (Mishra's Workshop pays for artifact spells and not for
## an upkeep, CR 106.6) and refuses the riders neither planner models. One
## planner means a triggered payment cannot tap a different set of sources
## than a cast of the same cost would.
##
## LIVE mana abilities throughout, never the printed list: under Blood
## Moon / Conversion / Evil Presence a land taps for something else
## entirely, and tap_for_mana indexes `cur_mana_abilities`.
func _payment_plan(pid: int, cost: ManaCost, usage_keys: Array = [],
		viewer := -1, excluded: Dictionary = {}) -> Variant:
	# A free cost plans as [] in the planner's vocabulary and so does "no
	# plan" ([method ManaPlanner.cost_is_free] is why every executor asks
	# this first); this method's callers tell the two apart by null, so the
	# free one is answered before the plan is built.
	if ManaPlanner.cost_is_free(cost):
		return []
	var plan := ManaPlanner.plan_from(_payment_rows(pid, viewer, excluded), cost, 0, usage_keys)
	return plan if not plan.is_empty() else null


## The source rows a triggered payment may use ([method _payment_plan]'s,
## and the ones a seat choosing its own sources is offered — [method
## PlayerCommand.pay_by_hand]): every row [method ManaPlanner.sources]
## lists, floating mana first, less the sources whose tap would ask.
func _payment_rows(pid: int, viewer := -1, excluded: Dictionary = {}) -> Array:
	var src: Array = []
	# [param excluded] (instance id -> true): sources this payment may not
	# tap — the attackers an attack tax is paid for (review 2026-11-21).
	for s in ManaPlanner.sources(self, pid, excluded, true, viewer):
		if s[0] != null and _mana_ability_asks(s[0], int(s[1])):
			continue
		src.append(s)
	return src


## Would activating [param inst]'s mana ability [param index] put a
## QUESTION to its controller? [method _payment_plan] leaves those sources
## out, and this is the one rule it keeps of its own.
##
## A triggered payment runs inside a resolution, and the COST hold that
## catches such a question ([member _pending_action]) re-issues the mana
## ability ALONE — the resolution it was nested in would be lost, the
## trigger would already have destroyed the creature the mana was for, and
## a seat that wants to be asked would be left holding a question about a
## payment that no longer exists. Two shapes ask, both in
## [method tap_for_mana]: a colour CHOICE (Fellwar Stone's census of what
## an opponent's lands could make) and a mana battery with charge counters
## on it, whose "how many" is announced with the activation (CR 601.2b).
##
## Six cards in the pool, and the cost is that the plan UNDER-reports them
## — the safe direction, the one [method could_afford] already takes: a
## board with nothing else keeps the answer 1997 gives for a source the
## auto-tapper will not touch, which is to tap it by hand before the
## trigger. A battery with no counters on it asks nothing and is planned
## like any other source, and so is a Stone with ONE colour on offer —
## [method tap_for_mana] makes it without a question (2026-09-17).
##
## NOT IN THIS RULE: the questions Pack 10 E8 put into the tap — a mana
## trigger's colour (Fertile Ground, Mana Flare on a two-type land) and
## Metalworker's count. The plan prices each of them (the bonus as the
## land's colour, the count it needs), so while [method try_pay] runs it
## the plan's answer is taken and nothing is held ([member _engine_paying],
## bug pass 0.60.19 h1-1 — they used to be held, and the echo was lost).
func _mana_ability_asks(inst: CardInstance, index: int) -> bool:
	if index < 0 or index >= inst.cur_mana_abilities.size():
		return true
	var ability: ManaAbility = inst.cur_mana_abilities[index]
	if ability.color_options.is_valid():
		return ability.color_options.call(self, inst).size() > 1
	return ability.any_number_counter_kind != "" \
		and int(inst.counters.get(ability.any_number_counter_kind, 0)) > 0


# ------------------------------------------------------------ cost modifiers --
# Battlefield permanents may tax spells or abilities (Gloom). The AI's mana
# planner calls these too, so plans and payments always agree.

## Could [param pid] pay for [param data] out of their floating mana right
## now? Applies everything cast_spell applies — cost modifiers under the
## CR 601.2f floor, restricted mana, colour substitutions and North Star's
## charge — so a UI castability hint cannot drift from what cast_spell
## will actually accept. An {X} spell is priced at X=0, the cheapest it
## can be cast for. Payability ONLY: timing, priority and legal targets
## remain the caller's business.
##
## [param inst], when given, is the card being asked about: the floor of a
## targeting surcharge ([method targeting_surcharge_floor] — Kaervek's
## Torch) is read with it as the source. Without it the floor is read with
## no source, which is the same answer for every spec that does not filter
## on its caster.
func can_afford(pid: int, data: CardData, inst: CardInstance = null) -> bool:
	var cost := spell_cost_for(pid, data)
	var surcharge: int = maxi(spell_surcharge(pid, data), -data.cost.generic) \
		+ targeting_surcharge_floor(pid, data, inst)
	var usage := mana_usage_keys(data)
	var subs: Array = players[pid].mana_substitutions
	var pool: ManaPool = players[pid].mana_pool
	if pool.can_pay(cost, surcharge, usage, subs):
		return true
	return players[pid].any_color_spells > 0 \
		and pool.can_pay(cost, surcharge, usage, subs, true)


## THE POTENTIAL-MANA COMPANION of [method can_afford]: could [param pid]
## cast [param data] if they tapped what they still have UNTAPPED? An {X}
## spell is priced at X=0, as `can_afford` prices it.
##
## `docs/ROADMAP.md` has asked for this query since the duel screen's Done
## order was written ("No POTENTIAL-mana query… the castable highlight and
## the AI planner want the same thing"), and the 1997 screen needs it to
## mean what it says: `Duel.hlp`, topic **Hands**, *"At any given time,
## some, all, or none of the cards in your hand might be useable. Just for
## starters, you must have enough MANA AVAILABLE… When all the necessary
## conditions are met, a card in your hand is useable, and therefore will
## be highlighted as such."* In a game that auto-tapped, *"mana available"*
## is untapped sources, not a floating pool.
##
## Payability ONLY, exactly like [method can_afford]: timing, priority and
## legal targets remain the caller's business. [param excluded] is the
## `Don't auto tap this card` set — see [method ManaPlanner.sources].
##
## SIMPLIFIED: colour SUBSTITUTIONS (Sunglasses of Urza) and North Star's
## any-type charge widen only the FLOATING half of the answer, because
## `can_afford` is asked first and the planner models neither. It therefore
## under-reports for those two cards and never over-reports, which is the
## safe direction for a highlight. (docs/ROADMAP.md)
func could_afford(pid: int, data: CardData, excluded: Dictionary = {},
		inst: CardInstance = null) -> bool:
	if can_afford(pid, data, inst):
		return true
	var surcharge: int = maxi(spell_surcharge(pid, data), -data.cost.generic) \
		+ targeting_surcharge_floor(pid, data, inst)
	return not ManaPlanner.plan(self, pid, spell_cost_for(pid, data), surcharge,
		mana_usage_keys(data), excluded).is_empty()


## Is [param refusal] the "you have not paid for it yet" answer — the one
## refusal a front end can fix by tapping another land, rather than by
## giving up on the action? Both [method cast_spell]'s and
## [method activate_ability]'s mana refusals begin with these words, and
## nothing else in this file does.
##
## The duel screen needs the distinction because 1997's casting flow puts
## the payment AFTER the click: *"Click on it to cast it. You're prompted
## to provide mana to pay the casting cost"* (`Duel.hlp`, topic
## **Spells**), so an unpaid cast is a cast in progress, not a mistake.
static func is_unpaid_refusal(refusal: String) -> bool:
	return refusal.begins_with("not enough mana")


## WHAT A CAST ACTUALLY COSTS, as three numbers: `{"cost": ManaCost,
## "extra": int, "surcharge": int, "usage": Array}` — exactly what
## [method cast_spell] hands `ManaPool.can_pay`, and it hands them over
## from HERE, so an auto-tapper planning the payment and the engine
## demanding it can never disagree.
##
## `cost` is the printed cost resolved for [param x_value] (CR 601.2f);
## `extra` is the generic on top of it (the X that pays as generic, plus
## cost modifiers, plus Fireball's per-target charge); `surcharge` is the
## modifier half of `extra` on its own, which is the only part the refusal
## message names; `usage` is the restricted-mana keys the spell qualifies
## for ("artifact" for an artifact spell). [param target_count] is how many
## targets the cast ended up with.
##
## Cost reductions can never eat into the coloured part of a cost, so the
## surcharge is clamped at minus the printed generic PLUS what X
## contributed — a Mana Matrix really does make a Howl from Beyond for X=3
## cost {1}{B}.
func pitch_candidates(pid: int, source: CardInstance, mode: int) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	var color := int(payment_option_for(pid, source.data, mode, source).get("exile_color", 0))
	for card in players[pid].hand:
		if card != source and (card.cur_colors & color) != 0: out.append(card)
	return out


## The object-cost groups casting [param data] in [param mode] pays: its
## ADDITIONAL costs (Infernal Harvest's X Swamps, Kaervek's Spite) plus the
## chosen ALTERNATIVE cost's (Fireblast's two Mountains — CR 118.9; see
## [method CardData.with_alternative_cost]) or BUYBACK's ("Sacrifice a
## land", "Discard two cards" — Pack 9 E2). A row a permanent GRANTS
## (Dream Halls' discard) is found with the caster [param pid] and the
## spell [param inst] ([method payment_option_for]); without them only
## the card's own rows are known.
func spell_object_costs(data: CardData, mode := 0, pid := -1,
		inst: CardInstance = null) -> Array:
	var alternate: Array = payment_option_for(pid, data, mode, inst).get("object_costs", [])
	if alternate.is_empty():
		return data.object_costs
	return data.object_costs + alternate


## Would paying [param groups] (engine/additional_object_costs.gd) for
## [param pid] be refused right now, and why? "" = payable.
func object_costs_refusal(pid: int, groups: Array, source: CardInstance = null, x := 0) -> String:
	return OBJECT_COSTS.refusal(self, pid, groups, source, x)


## Pay [param groups] NOW, while a spell or ability RESOLVES — "sacrifice
## it unless you return three basic lands you control to their owner's
## hand" (Ovinomancer), "unless you exile the top creature card of your
## graveyard" (Circling Vultures). The payer chooses through their agent
## (the resolution pre-flight holds a human seat, docs/duel-todo.md §1.3).
## Returns false, paying nothing, when the groups cannot be paid.
## True while [method pay_object_costs] chooses what a resolution pays with.
var _paying_in_resolution := false


func pay_object_costs(pid: int, source: CardInstance, groups: Array, x := 0) -> bool:
	if OBJECT_COSTS.refusal(self, pid, groups, source, x) != "":
		return false
	# PAID WHILE SOMETHING RESOLVES ("sacrifice this unless you discard a
	# card", Masticore), so WHICH object is a question of the resolution:
	# the seat is held open for it like any other ([method _preflight_probe]
	# passes a cost's questions by — those belong to an action being
	# announced, and here there is none). Until 0.70.9 it was stamped a
	# cost's, never shown, and the first card in hand went (a player's
	# report, 2026-11-23: "The game forces a random card instead of being
	# able to choose one").
	# Masticore bug was fixed by the help of Chris! Thank You!
	var outer := _paying_in_resolution
	_paying_in_resolution = true
	var picks := OBJECT_COSTS.choose(self, pid, source, groups, {}, x)
	_paying_in_resolution = outer
	OBJECT_COSTS.pay(self, pid, picks)
	return true


## "... unless [param payer] <pays [param groups]>": the object-cost twin of
## [method EffectBase.unless_paid]. TRUE when the payer could pay, agreed
## ([param prompt], [param hint] — the agent's default) and paid.
func unless_objects_paid(payer: int, source: CardInstance, groups: Array,
		prompt: String, hint := true, x := 0) -> bool:
	if OBJECT_COSTS.refusal(self, payer, groups, source, x) != "":
		return false
	if not agents[payer].choose_yes_no(self, payer, prompt, hint):
		return false
	return pay_object_costs(payer, source, groups, x)


## A face-down exiled card a seat may look at (Three Wishes) is played FACE
## UP: the spell on the stack, the land on the battlefield, are public.
func _turn_face_up_leaving_exile(inst: CardInstance) -> void:
	if inst.face_down:
		_rec(inst, &"face_down")
		inst.face_down = false


func spell_payment(pid: int, data: CardData, x_value := 0,
		target_count := 1, inst: CardInstance = null, mode := 0,
		targets: Array = []) -> Dictionary:
	var payment := _spell_payment_base(pid, data, x_value, target_count, inst, mode)
	# "As long as this is on the stack, spells that target it cost {2} more
	# to cast" (Kaervek's Torch, CR 601.2f) — once per targeted spell,
	# however many of this spell's slots name it. [param targets] are the
	# chosen [TargetRef]s; a caller that has none yet prices without it
	# (a castable check asks [method targeting_surcharge_floor] instead).
	var fee := targets_surcharge(targets, inst)
	payment["extra"] = int(payment["extra"]) + fee
	payment["surcharge"] = int(payment["surcharge"]) + fee
	return payment


## The targeting surcharge [param targets] carry for the spell [param inst]
## (Kaervek's Torch's "{2} more", CR 601.2f): each distinct spell on the
## stack that charges one and that a ref names, once — however many slots
## name it. 0 for a target list that names no such spell.
func targets_surcharge(targets: Array, inst: CardInstance = null) -> int:
	var fee := 0
	var aimed := {}
	for ref in targets:
		if not (ref is TargetRef) or ref.is_player or ref.is_damage or ref.is_ability:
			continue
		var spell := find_instance(ref.instance_id)
		if spell != null and spell != inst and spell.zone == Mtg.Zone.STACK \
				and spell.data.targeting_surcharge > 0 and not aimed.has(spell.id):
			aimed[spell.id] = true
			fee += spell.data.targeting_surcharge
	return fee


## THE TARGETING SURCHARGE AT ITS FLOOR (Pack 8, 2026-10-03): the least
## [method targets_surcharge] any legal target set for [param data] (cast
## by [param pid] as [param inst], in [param mode]) could carry right now.
## A castable check is made before a target is chosen — the duel screen's
## highlight ([method can_afford], [method could_afford]) and the AI's
## counter ranking — and without this a Counterspell on two Islands read
## as castable against a Kaervek's Torch, then the cast was refused "plus
## {2} more". {2} when every legal target of a required slot is a
## surcharged spell; 0 when any slot may name something free, or nothing
## surcharged is on the stack at all (the fast path, which is every
## ordinary priority round). A FLOOR: a slot a later slot must differ from
## is not modelled, so it may under-report and never over-report.
func targeting_surcharge_floor(pid: int, data: CardData, inst: CardInstance = null,
		mode := 0) -> int:
	if data == null or data.is_aura():
		return 0   # an Aura targets what it will enchant: a permanent
	var taxed := false
	for item in stack:
		if item.card != null and item.card.zone == Mtg.Zone.STACK \
				and item.card != inst and item.card.data.targeting_surcharge > 0:
			taxed = true
			break
	if not taxed:
		return 0
	var effects: Array = data.spell_effects
	if data.is_modal():
		effects = data.modes[clampi(mode, 0, data.modes.size() - 1)]["effects"]
	var charged := {}
	var total := 0
	for e in effects:
		var spec: TargetSpec = e.target_spec
		if spec == null or e.target_min <= 0 or (spec.kind != TargetSpec.Kind.SPELL
				and spec.kind != TargetSpec.Kind.SPELL_OR_PERMANENT):
			continue
		var cheapest := -1
		var cheapest_id := -1
		for ref in spec.legal_targets(self, inst):
			var spell := find_instance(ref.instance_id) if not ref.is_player else null
			var fee := 0
			if spell != null and spell.zone == Mtg.Zone.STACK and spell != inst \
					and not charged.has(spell.id):
				fee = spell.data.targeting_surcharge
			if cheapest < 0 or fee < cheapest:
				cheapest = fee
				cheapest_id = spell.id if spell != null else -1
			if cheapest == 0:
				break
		if cheapest > 0:
			total += cheapest
			charged[cheapest_id] = true
	return total


func _spell_payment_base(pid: int, data: CardData, x_value := 0,
		target_count := 1, inst: CardInstance = null, mode := 0) -> Dictionary:
	# The row's mana (Pack 9 E2: a granted row's too — [method payment_option_for]).
	var base: ManaCost = payment_option_for(pid, data, mode, inst).get("cost", data.cost)
	var total_cost := spell_cost_for(pid, data, x_value, mode, inst)
	var x_paid: int = 0 if data.x_color != 0 else x_value * base.x_count
	# A multi-colour X ("X mana of any of these types", Soul Burn) is
	# RESTRICTED mana in [method ManaCost.plus_colored]'s own terms — the
	# same test it applies — and a reduction may eat into it as into
	# generic; a single-colour X (Drain Life) is coloured pips and may not.
	var restricted_generic_x := x_value * base.x_count if (data.x_color & (data.x_color - 1)) != 0 else 0
	var surcharge: int = maxi(spell_surcharge(pid, data),
		-(total_cost.generic + x_paid + restricted_generic_x))
	if data.extra_cost_per_target > 0:
		surcharge += data.extra_cost_per_target * maxi(target_count - 1, 0)
	if data.extra_target_color_mask != 0:
		total_cost = total_cost.plus_colored(data.extra_target_color_mask, maxi(target_count - 1, 0))
	return {
		"cost": total_cost,
		"extra": x_paid + surcharge,
		"surcharge": surcharge,
		"usage": mana_usage_keys(data, inst),
	}


## [method spell_payment] for an activated ability. Abilities never qualify
## for "spend this only to CAST …" mana. Artifact abilities do qualify
## for Soldevi Machinist's separate restriction. The
## the generic X is folded into `extra` and into `surcharge` together —
## which is what the ability's own refusal message has always reported.
func ability_payment(pid: int, inst: CardInstance, index: int,
		x_value := 0) -> Dictionary:
	var ability: ActivatedAbility = inst.cur_activated_abilities[index]
	var ability_x: int = 0 if ability.x_color != 0 else x_value * ability.cost.x_count
	var surcharge: int = maxi(ability_surcharge(pid, inst),
		-(ability.cost.generic + ability_x)) + ability_x
	# Pack 9 E7: the reductions that see the ABILITY and keep a floor under
	# its mana (Heartstone) come last, on the cost as modified so far.
	surcharge -= ability_floored_reduction(pid, inst, ability, ability.cost_for(x_value), surcharge)
	var bill_cost: ManaCost = ability.cost_for(x_value)
	if ability.x_payment_shapes.is_valid():
		# The colours this ability would like its {X} paid in (Illusionary
		# Mask), quoted as the bill every payer plans for: engine/x_payment.gd.
		var shaped: Array = X_PAYMENT.shape(self, pid, inst, ability, x_value, bill_cost, surcharge)
		bill_cost = shaped[0]
		surcharge = int(shaped[1])
	return {
		"cost": bill_cost,
		"extra": surcharge,
		"surcharge": surcharge,
		"usage": ability_mana_usage_keys(inst),
	}


## Total extra GENERIC mana [param pid] must pay to cast [param data] now.
## PERFORMANCE: the AI asks this once per castable card per decision, so it
## walks only the permanents that actually carry a cost modifier (usually
## none) instead of the whole battlefield.
func spell_cost_for(pid: int, data: CardData, x_value := 0, mode := 0,
		spell: CardInstance = null) -> ManaCost:
	# The payment row (Pack 9 E2): [method payment_option_for] finds a row a
	# permanent grants as well as the card's own; [param spell] is the card
	# being cast when the caller has it.
	var row := payment_option_for(pid, data, mode, spell)
	var cost: ManaCost = data.cost_for(x_value) if row.is_empty() else row.get("cost", data.cost)
	if bool(row.get("buyback", false)) and not is_alternative_payment(row):
		# The printed cost as this X spells it, plus the buyback's mana.
		cost = CardData.sum_costs(data.cost_for(x_value), row["buyback_cost"])
	if data.repeated_additional_cost != "": cost = ManaCost.parse(cost.text + data.repeated_additional_cost.repeat(maxi(0, x_value)))
	all_battlefield()
	for inst in _battlefield_cost_modifiers:
		var cb: Callable = inst.data.cost_modifier.get("spell_colored", Callable())
		if cb.is_valid() and cost_modifier_works(inst):
			var extra: Dictionary = cb.call(self, pid, data, inst)
			for color in extra:
				var changed := cost.plus_colored(int(color), int(extra[color]))
				changed.has_x = cost.has_x
				changed.x_count = cost.x_count
				cost = changed
	# "Buyback costs cost {2} less" (Memory Crystal, Pack 9 E2): only the
	# buyback's own generic mana ([method _p9e2_buyback_adjusted]).
	if bool(row.get("buyback", false)):
		cost = _p9e2_buyback_adjusted(pid, data, cost, row.get("buyback_cost"))
	return cost


## Could [param attacker] be blocked by enough creatures for its minimum
## (menace, CR 509.1b)? With [param blocks] (blocks pencilled so far,
## {blocker id: attacker id or Array of them}) a creature already sent
## against OTHER attackers is no partner, and it holds a place under the
## blocker cap — the duel screen's "must block" cue asks it that way
## (Pack 9 bug pass: a spent partner used to count).
func can_meet_minimum_blockers(attacker: CardInstance, defender: int,
		blocks: Dictionary = {}) -> bool:
	if attacker.cur_max_blockers > 0 and attacker.cur_min_blockers > attacker.cur_max_blockers:
		return false
	if attacker.cur_min_blockers <= 1:
		return true
	if max_blockers > 0 and max_blockers < attacker.cur_min_blockers:
		return false
	var possible := 0
	var elsewhere := 0
	for inst in players[defender].battlefield:
		if blocks.has(inst.id):
			var against: Variant = blocks[inst.id]
			if not (against if against is Array else [against]).has(attacker.id):
				elsewhere += 1
				continue
		if CombatState.block_illegality(self, inst, attacker, defender) == "":
			possible += 1
	if max_blockers > 0 and max_blockers - elsewhere < attacker.cur_min_blockers:
		return false
	return possible >= attacker.cur_min_blockers


## Does [param inst]'s cost modifier apply right now? "Spells cost {1}
## less" (Helm of Awakening), Gloom's tax, Derelor's {B} are STATIC
## abilities, gated as [ContinuousEffects] gates every other static:
## only while present (CR 702.26b), not silenced (Titania's Song, CR
## 613.1f) and — the 1997 rule (manual p.124,
## RulesOptions.tapped_artifacts_stop) — not a tapped noncreature
## artifact whose continuous effects have ceased. Asked by all three
## surcharge helpers below, so the cast, the castability highlight
## ([method can_afford], [method could_afford]) and the AI's planner agree
## (Mirage bug pass, H4-F2).
func cost_modifier_works(inst: CardInstance) -> bool:
	return is_present(inst) and not inst.cur_abilities_silenced \
		and not inst.cur_statics_suspended


func spell_surcharge(pid: int, data: CardData) -> int:
	all_battlefield()   # refresh the index if the battlefield moved
	if _battlefield_cost_modifiers.is_empty():
		return 0
	var total := 0
	for inst in _battlefield_cost_modifiers:
		var cb: Callable = inst.data.cost_modifier.get("spell", Callable())
		if cb.is_valid() and cost_modifier_works(inst):
			# The MODIFIER is passed its own source, so "spells YOU cast"
			# means the source's controller. Without it every Mana Matrix on
			# the board scanned for any Matrix and two opposing copies
			# doubled each other's discount.
			total += int(cb.call(self, pid, data, inst))
	return total


## Total extra GENERIC mana [param pid] must pay to activate an ability of
## [param source] now.
func ability_surcharge(pid: int, source: CardInstance) -> int:
	all_battlefield()
	if _battlefield_cost_modifiers.is_empty():
		return 0
	var total := 0
	for inst in _battlefield_cost_modifiers:
		var cb: Callable = inst.data.cost_modifier.get("ability", Callable())
		if cb.is_valid() and cost_modifier_works(inst):
			total += int(cb.call(self, pid, source, inst))
	return total


## Resolve the top object of the stack (CR 608).
func _resolve_top() -> void:
	# THE PRE-FLIGHT (docs/duel-todo.md §1.3). Before anything happens, find
	# out what this item is going to ASK — by resolving it once over a
	# rewind point and throwing the run away. If it asks a human something
	# they have not answered, the item goes back on the stack and the
	# resolution is HELD OPEN until answer_choice() arrives.
	if stack.is_empty():
		# [member _held_answered] is scoped to ONE item's hold cycle. A
		# resolution that ends without resolving (the stack emptied under it)
		# must not leave its count standing: the next item's first probe
		# compares against it, and a stale count reads as "the answer that
		# was parked is not being served", which silently resolves that item
		# on the heuristic instead of holding it open.
		_held_answered = -1
		return
	var question := _preflight()
	if question == null and resolution_gate.is_valid() and not _probing \
			and undo_log == null:
		question = resolution_gate.call(self, stack[-1])   # a host's hold ([Subgame])
	if question != null:
		awaiting_choice = question
		_emit_state()
		return
	if undo_log != null:
		_rec(self, &"stack")
		_rec(self, &"_held_answered")
		_rec(self, &"_resolving_source")
		_rec(self, &"_resolving_controller")
		_rec(self, &"_resolving_item")
		_rec(self, &"_resolving_choices")
		_rec(self, &"choice_history")
	var item: StackItem = stack.pop_back()
	_rec_resolution(item)
	_held_answered = -1
	# THE QUESTION WINDOW: every mid-resolution question this item asks is
	# filed under the card that asked it, and any answer a UI parked for
	# THIS resolution is live for exactly its duration. See PlayerChoice and
	# HumanAgent.
	_resolving_source = item.card.data.card_name if item.card != null else ""
	_resolving_controller = item.controller
	_resolving_item = item
	_resolving_choices = []
	for agent in agents:
		agent.begin_resolution(_resolving_source)
	_run_item(item)
	for agent in agents:
		agent.end_resolution(_resolving_source)
	if _resolving_source != "" and not _resolving_choices.is_empty():
		choice_history[_resolving_source] = _resolving_choices
	_resolving_source = ""
	_resolving_controller = -1
	_resolving_item = null
	_resolving_choices = []
	check_state_based_actions()
	recalculate()
	if not game_over:
		_open_priority()


## Run one stack object's own resolution — the body of CR 608 with none of
## the bookkeeping around it. Split out of [method _resolve_top] because the
## pre-flight probe runs exactly this and nothing else.
func _run_item(item: StackItem) -> void:
	# ONE RESOLUTION, ONE STATE-BASED CHECK (CR 704.3, bug pass 2026-10-03):
	# nothing is swept until the whole item has finished, so two lethal
	# blows in one resolution (Psionic Blast, Orcish Artillery, Fire and
	# Brimstone, Mana Clash...) land together and both seats at 0 is a draw
	# (CR 104.4a). The check runs here as well as in _resolve_top so the
	# pre-flight probe, which runs only this, sees the same fallout.
	_resolution_sba_hold += 1
	_run_item_body(item)
	_resolution_sba_hold = maxi(_resolution_sba_hold - 1, 0)
	if _resolution_sba_hold == 0:
		check_state_based_actions()


func _run_item_body(item: StackItem) -> void:
	match item.kind:
		Mtg.StackKind.TRIGGER:
			# CR 608.2b — a targeted trigger whose target has become
			# illegal (left, gained shroud) fizzles: nothing happens.
			if _trigger_target_illegal(item):
				log_line("%s fizzles (illegal target)" % item.description)
			else:
				log_line("Resolving trigger: %s" % item.description, item.card, "resolve")
				# The chosen target is readable as [method current_targets]
				# while the trigger resolves, exactly as an ability's is.
				var outer_targets := _resolving_targets
				var outer_mode := _resolving_mode
				var outer_delayed := _resolving_delayed
				_resolving_targets = _legal_trigger_targets(item)
				_resolving_mode = item.mode
				_resolving_delayed = item.delayed
				item.trigger.on_resolve.call(self, item.card, item.event)
				_resolving_targets = outer_targets
				_resolving_delayed = outer_delayed
				_resolving_mode = outer_mode
		Mtg.StackKind.ABILITY:
			# CR 608.2b — an ability whose targets are ALL illegal is
			# countered: none of its effects happen, not even the
			# untargeted riders (Psionic Entity's self-damage).
			if _all_targets_illegal(item):
				log_line("%s is countered (no legal targets)" % item.description)
			else:
				log_line("Resolving: %s" % item.description, item.card, "resolve")
				_run_effects(item)
		Mtg.StackKind.SPELL:
			_resolve_spell(item)


# ------------------------------------------------------------ the pre-flight --
#
# docs/duel-todo.md §1.3, and the answer to the question that item poses:
# "either the choice points become awaitable, or every one of them grows a
# pre-flight the UI can fill". They are not awaitable — a GDScript function
# that awaits returns a coroutine to its caller, and every one of these
# questions is asked from inside a Callable several frames deep in a card's
# effect, so making the ask awaitable would make the whole engine a
# coroutine and break every synchronous caller in it, tests included.
#
# So: the pre-flight. But it is not written out by hand 109 times — it is
# COMPUTED, by resolving the item once over a [GameSnapshot] and rewinding.
# The probe answers every question with the heuristic (so it always
# terminates and always follows a real branch), records what was asked, and
# is then undone: no log lines, no events, no state signals, no ledger, and
# the rng put back where it was. What survives is the QUESTION.
#
# The player answers it, the answer is parked on their agent, and the probe
# runs again — now serving the parked answer and finding whatever the card
# asks NEXT. That loop is what makes branching questions work ("don't pay"
# leads somewhere else than "pay") without any card knowing about it.

## The question the item on top of the stack will ask a seat that wants to
## be asked and has not answered yet — or null, in which case the item is
## ready to resolve for real.
func _preflight() -> PlayerChoice:
	if not interactive_choices or stack.is_empty() or _probing:
		return null
	var asks_anyone := false
	for agent in agents:
		if agent.wants_to_be_asked():
			asks_anyone = true
			break
	if not asks_anyone:
		return null
	# THE PROBE IS A WHOLE-GAME SNAPSHOT AND A SECOND RESOLUTION, so it is
	# skipped for the one shape that provably asks nothing (review
	# 2026-11-21, [method _resolution_asks_nothing]). Nothing else changes:
	# a probe that finds no question returns null exactly as this does.
	if _resolution_asks_nothing(stack[-1]):
		preflight_skips += 1
		return null
	return _preflight_probe()


## How many resolutions [method _preflight] let through without a probe —
## a tally for the tests, read by nothing in the game.
var preflight_skips := 0


## Can resolving [param item] put NO question to anyone, whatever the
## seats are? Conservative on purpose: true only for a plain permanent
## spell arriving on a board where nothing can react to an arrival before
## the next priority — every other shape is probed as before.
##
## What a resolution can ask comes from card script hooks (a card's own
## "as it enters", an entry payment, a copy choice, a leave hook, a death
## watch) and from the choices state-based deaths open (a regeneration
## shield). So this demands, of the SPELL: a permanent that is no Aura and
## no copy, with no target, no X, no trigger, no static, no characteristic
## definition, none of the entry hooks, not legendary or world, no
## sacrifice clause, and for a creature a printed toughness above 0 with
## no counters it enters with. And of the BOARD: no static ability
## anywhere (printed, floating or on the stack), no characteristic
## definition, no control effect, no "until an event" duration, no entry
## ban or enters-tapped rule, no sacrifice clause, and nobody listening
## for an arrival or a state check. Then the arrival changes no other
## permanent's characteristics (CR 613: nothing reads the board), the
## state-based check finds what it found before the spell resolved —
## nothing — and no hook runs at all; the triggers the arrival raises
## never ask inside a resolution ([method _arm_trigger_targets]).
func _resolution_asks_nothing(item: StackItem) -> bool:
	if item == null or item.kind != Mtg.StackKind.SPELL or item.card == null:
		return false
	var inst := item.card
	var data := inst.data
	if inst.is_copy or inst.face_down or inst.zone != Mtg.Zone.STACK \
			or data != inst.printed_data:
		return false
	if not data.is_permanent_type() or data.is_aura() or data.is_modal():
		return false
	if not item.targets.is_empty() or not item.target_groups.is_empty() \
			or not _spell_target_specs(data, item.mode).is_empty():
		return false
	if data.cost.has_x or data.flash_rider or not _data_is_inert_on_arrival(data):
		return false
	if not data.triggered_abilities.is_empty() or not data.static_abilities.is_empty() \
			or not data.stack_static_abilities.is_empty():
		return false
	if (data.supertypes & (Mtg.Supertype.LEGENDARY | Mtg.Supertype.WORLD)) != 0:
		return false
	if data.is_creature() and (data.toughness <= 0 or not data.enters_with_counters.is_empty()):
		return false
	# --- the board ---
	if not battlefield_with_statics().is_empty() \
			or not continuous._floating_statics.is_empty() \
			or continuous._event_watch != 0 or not _control_layers.is_empty():
		return false
	if _trigger_index.has(Mtg.EventType.ENTERS_BATTLEFIELD) \
			or _trigger_index.has(Mtg.EventType.STATE_CHECK) \
			or _delayed_listens(Mtg.EventType.ENTERS_BATTLEFIELD):
		return false
	for other in stack:
		if other.card != null and not other.card.data.stack_static_abilities.is_empty():
			return false
	for other in all_battlefield() + phased_out_permanents():
		if not _data_is_inert_on_arrival(other.data) \
				or not _data_is_inert_on_arrival(other.printed_data):
			return false
	return true


## The part of [method _resolution_asks_nothing] asked of the arriving card
## and of every permanent it joins: no hook that runs, or changes what a
## permanent is, when something enters.
static func _data_is_inert_on_arrival(data: CardData) -> bool:
	if data == null:
		return true
	return not data.characteristic_definition.is_valid() \
		and not data.as_enters.is_valid() and not data.entry_condition.is_valid() \
		and not data.entry_payment.is_valid() and data.enters_as_copy.is_empty() \
		and not data.enters_ban_rule.is_valid() and not data.enters_tapped_rule.is_valid() \
		and not data.sacrifice_condition.is_valid() \
		and data.sacrifice_if_no_land_type == "" \
		and data.sacrifice_if_you_control_subtype == ""


## The probe itself: resolve the top item once over a snapshot, note what
## it asked, rewind ([method _preflight] decides whether it is needed).
func _preflight_probe() -> PlayerChoice:
	var snapshot := GameSnapshot.take(self)
	# Pop it exactly as the real resolution will: an effect that reads the
	# stack must see what it would really see. The rewind puts it back.
	var item: StackItem = stack.pop_back()
	var outer_source := _resolving_source
	var outer_controller := _resolving_controller
	var outer_item := _resolving_item
	var outer_choices := _resolving_choices
	_probing = true
	_probe_information = []
	_resolving_source = item.card.data.card_name if item.card != null else ""
	_resolving_controller = item.controller
	_resolving_item = item
	_resolving_choices = []
	_run_item(item)
	var asked: Array = _resolving_choices.duplicate()
	_probing = false
	_probe_information = []
	snapshot.restore()
	_resolving_source = outer_source
	_resolving_controller = outer_controller
	_resolving_item = outer_item
	_resolving_choices = outer_choices
	var answered := 0
	var open_question: PlayerChoice = null
	for entry in asked:
		var choice: PlayerChoice = entry
		if choice.answered_by_player:
			answered += 1
			continue   # the player already parked this one
		if open_question != null:
			continue
		if choice.pid < 0 or choice.pid >= agents.size():
			continue
		# A COST question asked INSIDE the resolution (a land it taps asking
		# its Aura's colour — Drain Power) is no question for this hold: its
		# answer would go to the cost replay ([method answer_choice]), which
		# has no action to re-issue, and the real run never holds it
		# ([method _hold_cost_choice]). The seat's agent answers it there, on
		# the ledger (bug pass 0.60.19, h1-1 — it was asked twice, in vain).
		if choice.is_cost:
			continue
		# A seat is only held open on a question it can actually ANSWER
		# (DecisionAgent.can_answer). A kind its front end has no case for
		# would otherwise stop the duel dead; skipped, it falls through to
		# the heuristic and is ledgered like any other unanswered ask.
		if agents[choice.pid].wants_to_be_asked() \
				and agents[choice.pid].can_answer(choice):
			open_question = choice
	if open_question == null:
		return null
	# The LIVENESS CHECK. Every hold must consume the answer the last one
	# collected; if it did not, the answer is being parked under a name the
	# question does not match and asking again would loop forever. Resolve
	# on the heuristic instead — which is ledgered and logged, so the
	# player can see it happened.
	if answered <= _held_answered:
		return null
	_held_answered = answered
	return open_question


## Answer the question a resolution is being held open for
## (docs/duel-todo.md §1.3). [param value] is handed VERBATIM to the asked
## seat's [method DecisionAgent.accept_answer]; what it must be is that
## agent's business. HumanAgent, the only implementation, wants: a bool for
## a YES_NO, an Mtg.ManaColor bitmask for a COLOR, a card NAME for a CARD
## ("" declines, where declining is legal), and an Array of card names for a
## DISCARD — names rather than instances, because a shuffle between the
## question and the answer can replace the instances.
##
## The item then resolves, with this answer parked on the agent — and stops
## again for whatever the card asks next.
func answer_choice(value: Variant) -> String:
	if awaiting_choice == null:
		return "nothing is waiting on a choice"
	var choice := awaiting_choice
	awaiting_choice = null
	if choice.is_cost or not _pending_action.is_empty():
		# A COST question (CR 601.2h), or a TURN-BASED ACTION's (the untap
		# step — see [method _untap_step]). There is no stack item to
		# resolve and no rewind to undo — nothing was mutated when it was
		# asked — so the whole ACTION is simply re-issued, and each answer
		# is parked on the seat as the replay reaches the question it
		# belongs to (see [member _cost_values]). It may stop again on the
		# next question, which is why the answers are only cleared once
		# nothing is held.
		var action := _pending_action
		_pending_action = {}
		_cost_values.append(value)
		_cost_answers += 1
		if String(action.get("kind", "")) in ["land", "draw_step", "combat_damage", "damage_deaths",
				"end_of_combat", "end_step", "sweep"]:
			# A land's ENTRY PAYMENT is asked from inside the card's own
			# callable, so its answers ride the seat's MAILBOX the way a
			# resolution's do: each one parked as given, kept across the
			# probes by the rewind, served by the real run
			# ([method _hold_entry_payment]). So is a draw replacement's in
			# the draw step (Pack 10 E11, [method _hold_draw_step]).
			agents[choice.pid].accept_answer(choice, value)
		_replaying_cost = true
		var err := _replay_cost_action(action)
		_replaying_cost = false
		if awaiting_choice == null:
			_cost_answers = 0
			_cost_values.clear()
		_emit_state()
		return err
	agents[choice.pid].accept_answer(choice, value)
	# The answer is parked; the item resolves from the top with it in hand.
	# (Nothing can have emptied the stack in the meantime — every action is
	# refused while a choice is open — but a caller that set the hold by hand
	# gets a parked answer and no crash rather than a popped null.)
	_resolve_top()
	_emit_state()
	return ""


## Withdraw the ACTION a cost question is holding open — the player clicked
## Ashnod's Altar, saw "Select creature to sacrifice", and thought better
## of it. Legal because of what the hold IS (see [member _pending_action]):
## a cost is paid only when the whole of it is known (CR 601.2h), and the
## hold is taken BEFORE anything is paid, so there is nothing to undo — the
## proposal is simply retracted (CR 728.1: a player may back out of an
## incomplete action). Only the player's OWN cost questions (a cast, an
## activation, a mana ability, a land's entry payment) can be withdrawn: a
## turn-based action's (`untap`, `begin_turn`), a trigger's target and an
## ADVERSE question put to the opponent must be answered, exactly as before.
## A withdrawn LAND play leaves the land in hand and the land drop unspent
## — distinct from DECLINING the payment, the Oracle's "if you don't", which
## plays the land into its owner's graveyard.
func cancel_choice() -> String:
	if awaiting_choice == null:
		return "nothing is waiting on a choice"
	var kind := String(_pending_action.get("kind", ""))
	if awaiting_choice.adverse or not (kind == "cast" or kind == "activate"
			or kind == "mana" or kind == "land" or kind == "special"):
		return "that question must be answered"
	awaiting_choice = null
	# A withdrawn CAST was stamped with its X before the question was put
	# (see cast_spell); the card is back to being a card in hand (CR 107.3b).
	var held_card: CardInstance = _pending_action.get("inst") as CardInstance
	if kind == "cast" and held_card != null and held_card.zone != Mtg.Zone.STACK:
		_forget_x(held_card)
	if kind == "land" and held_card != null:
		# The answers given so far are parked in the seat's mailbox
		# (answer_choice): they go with the play.
		agents[int(_pending_action["pid"])].end_resolution(held_card.data.card_name)
	_pending_action = {}
	_cost_answers = 0
	_cost_values.clear()
	_emit_state()
	return ""


## True while a rewound PROBE resolution is running. Anything that keeps
## state the engine cannot rewind — an agent's mailbox, a UI's animation —
## must read this and hold still.
func is_probing() -> bool:
	return _probing


# --------------------------------------------------------- the COST hold --
#
# See the block beside [member _pending_action] for why these four sites —
# a mana ability's "Sacrifice a <X>" (CR 605.3a), Fellwar Stone's colour, a
# cast's additional sacrifice and an activation's (CR 601.2h) — cannot use
# the pre-flight, and why they do not need to.

## Start one action's cost-question count. Called at the top of every action
## that can ask one; a REPLAYED action (see [method answer_choice]) keeps the
## answers already given so it can serve them instead of re-asking.
func _begin_cost_choices() -> void:
	# Journaled (Pack 8, 2026-10-03): a search node that casts or activates
	# with a cost question moves this counter, and its unmake must put it
	# back like any other field.
	_rec(self, &"_cost_asked")
	_cost_asked = 0
	if not _replaying_cost:
		_cost_answers = 0
		_cost_values.clear()
	_replaying_cost = false


## Build one COST question, wearing the card whose cost is being paid.
func _cost_question(pid: int, source: CardInstance, kind: int,
		prompt: String) -> PlayerChoice:
	var question := PlayerChoice.new(kind, pid, prompt)
	question.source = source.data.card_name
	question.step = current_step()
	question.is_cost = true
	return question


## HOLD the duel open on [param question] — true when it did, and the caller
## must then abandon the action with "" and change nothing: [param action] is
## the record [method answer_choice] re-issues once the answer is parked.
##
## False (carry on and ask the heuristic) when the pre-flight's own gates say
## so: interactive choices are off, a probe is running, the seat does not
## want to be asked, or its front end has no case for the kind
## ([method DecisionAgent.can_answer]) — and, crucially, when this question
## is one the player has ALREADY answered in an earlier run of the same
## action, whose answer is waiting in the mailbox.
##
## NEVER inside a payment or a resolution (bug pass 0.60.19, h1-1 / h4-1):
## the hold re-issues [param action] ALONE, so a tap held while
## [method try_pay] pays an echo, or while a resolution taps lands (Drain
## Power), lost the trigger or the rest of the resolution and left the mana
## floating. The engine's payment is answered by its plan
## ([method _plan_answers]); a resolution's ask falls to the seat's agent.
func _hold_cost_choice(question: PlayerChoice, action: Dictionary) -> bool:
	if _engine_paying > 0:
		return false   # the counters belong to the action being paid for
	# ONLY THE QUESTIONS OF A SEAT THAT CAN BE HELD ARE COUNTED. The two
	# counters pair the n-th question with the n-th answer, and only a held
	# seat ever gives one: a computer seat's question (an opponent's mode,
	# an opponent's own target) is answered afresh by its agent on every
	# run, and counted it took the place of the human seat's first answer
	# on the replay — the human was asked the same thing twice.
	var pid := question.pid
	if pid < 0 or pid >= agents.size():
		return false
	if not agents[pid].wants_to_be_asked() or not agents[pid].can_answer(question):
		return false
	_rec(self, &"_cost_asked")
	_cost_asked += 1
	if _cost_asked <= _cost_answers:
		# The player's own answer to THIS question, parked now so the ask
		# that follows serves it (see [member _cost_values]).
		agents[pid].accept_answer(question, _cost_values[_cost_asked - 1])
		return false
	if not interactive_choices or _probing or awaiting_choice != null \
			or _resolving_item != null:
		return false
	awaiting_choice = question
	_pending_action = action
	_emit_state()
	return true


## Does the PLAN answer [param pid]'s question in the tap in progress,
## instead of the seat? While [method try_pay] pays (h1-1): the engine is
## paying on the seat's behalf with its own plan, the way the 1997
## auto-tapper did, so the answer is the one the plan priced — a mana
## trigger's colour counted as the land's own, Metalworker's count the bill
## needs. Only for a seat that WANTS to be asked: it can be neither held
## nor pre-flown here, and an ask would only put the heuristic on its
## ledger. A computer seat is asked as before (its hint is the same answer).
func _plan_answers(pid: int) -> bool:
	return _engine_paying > 0 and pid >= 0 and pid < agents.size() \
		and agents[pid].wants_to_be_asked()


## HOLD a land drop open on its ENTRY PAYMENT's next unanswered question —
## true when it did, and [method play_land] then returns "" having changed
## nothing (bug pass 2026-10-04, H5-F4).
##
## The payment ([member CardData.entry_payment]: Lotus Vale's "sacrifice two
## untapped lands instead", Lake of the Dead's Swamp) replaces the land's
## arrival (CR 614.1c) and asks from inside the card's own callable while
## the land is PLAYED — a special action (CR 305.1), so there is no stack
## item for the pre-flight to probe and no question the cost hold above
## could build in advance. It is probed the pre-flight's way instead: run
## once over a [GameSnapshot] with the answers given so far parked on the
## seat ([method answer_choice] parks each as it comes, and the rewind keeps
## them), its questions recorded, everything put back. The first one the
## player has not answered holds the drop on a `land` pending action, which
## answer_choice replays. The questions wear the land's name as COST
## questions ([method _pay_entry]), so a front end offers both ways out:
## decline (the Oracle's "if you don't") and withdraw ([method cancel_choice]).
##
## False on the gates [method _hold_cost_choice] keeps, once every question
## is answered (the real run serves them), and — the liveness check — when
## an answer the player gave was not served: asking again could never
## consume it, so the heuristic answers instead and is ledgered.
func _hold_entry_payment(pid: int, inst: CardInstance) -> bool:
	if not interactive_choices or _probing or awaiting_choice != null:
		return false
	if pid < 0 or pid >= agents.size() or not agents[pid].wants_to_be_asked():
		return false
	var snapshot := GameSnapshot.take(self)
	var outer_choices := _resolving_choices
	_probing = true
	_probe_information = []
	_resolving_choices = []
	_pay_entry(inst, pid)
	var asked: Array = _resolving_choices.duplicate()
	_probing = false
	_probe_information = []
	snapshot.restore()
	_resolving_choices = outer_choices
	var answered := 0
	var open_question: PlayerChoice = null
	for entry in asked:
		var choice: PlayerChoice = entry
		if choice.answered_by_player:
			answered += 1
		elif open_question == null and choice.pid >= 0 and choice.pid < agents.size() \
				and agents[choice.pid].wants_to_be_asked() \
				and agents[choice.pid].can_answer(choice):
			open_question = choice
	if open_question == null or answered < _cost_answers:
		return false
	awaiting_choice = open_question
	_pending_action = {"kind": "land", "pid": pid, "inst": inst}
	_emit_state()
	return true


## Ask [param pid] which body a cost eats. Scoped so the filed question wears
## [param source]'s name — that is what matches the answer the player parked
## to the card that asked for it. A cost's sacrifice is never optional
## (CR 601.2h), so a declined or stale answer falls back to the first body.
func _ask_cost_card(pid: int, source: CardInstance,
		candidates: Array[CardInstance], prompt: String) -> CardInstance:
	var outer := _cost_source
	# A resolution's payment ([member _paying_in_resolution]) is held open
	# for a seat that wants to be asked. A seat that answers for itself
	# (the computer) still gets it stamped a cost: that stamp is how it
	# knows the card named is a price and gives up its LEAST valuable — a
	# bare "Return a basic land ..." read as a gain, and took its best.
	if not _paying_in_resolution or not agents[pid].wants_to_be_asked():
		_cost_source = source.data.card_name
	var picked := agents[pid].choose_card(self, pid, candidates, prompt)
	_cost_source = outer
	if picked == null or not candidates.has(picked):
		picked = candidates[0]
	return picked


## Ask [param pid] whether — and which — body an OPTIONAL cost ask eats
## ("sacrifice any number of": each ask may be declined). Null = done.
func _ask_cost_card_optional(pid: int, source: CardInstance,
		candidates: Array[CardInstance], prompt: String) -> CardInstance:
	var outer := _cost_source
	_cost_source = source.data.card_name
	var picked := agents[pid].choose_card(self, pid, candidates, prompt, true)
	_cost_source = outer
	if picked != null and not candidates.has(picked):
		picked = null
	return picked


## Ask [param pid] which cards a DISCARD cost eats, scoped to
## [param source] the way [method _ask_cost_card] is.
func _ask_cost_discard(pid: int, source: CardInstance,
		count: int) -> Array[CardInstance]:
	var outer := _cost_source
	_cost_source = source.data.card_name
	var picked := agents[pid].choose_discard(self, pid, count)
	_cost_source = outer
	return picked


## Ask [param pid] which colour a mana ability makes (CR 605.1a — the choice
## is made as the ability is activated, and it never uses the stack).
## [param offered] is the Mtg.ManaColor flags on offer, and an answer outside
## it falls back to the first.
func _ask_cost_color(pid: int, source: CardInstance, offered: Array,
		prompt: String) -> int:
	var outer := _cost_source
	_cost_source = source.data.card_name
	var picked: int = agents[pid].choose_color(self, pid, prompt, int(offered[0]))
	_cost_source = outer
	return picked if offered.has(picked) else int(offered[0])


## Ask [param pid] one OPTION question that is part of a COST — how many
## charge counters a mana battery spends (CR 601.2b: a variable in a cost
## is announced with the activation). Returns the chosen INDEX, which for a
## "0".."N" list is the number itself; scoped to [param source] the way
## [method _ask_cost_card] is.
func _ask_cost_option(pid: int, source: CardInstance, options: Array[String],
		prompt: String, hint: int) -> int:
	var outer := _cost_source
	_cost_source = source.data.card_name
	var picked: int = agents[pid].choose_option(self, pid, options, prompt, hint)
	_cost_source = outer
	return clampi(picked, 0, options.size() - 1)


# ------------------------------------------- targets an OPPONENT chooses --
#
# "… of an opponent's choice" (Arena, Preacher, Nova Pentacle, Cuombajj
# Witches): a real target (CR 115.1) that the ACTIVATOR does not name. It is
# chosen when the ability is put on the stack, with the activator's own
# targets (CR 601.2c), by asking that opponent — and the ask rides the COST
# hold above: it comes after every refusal, before anything is mutated, and
# a human opponent is held on it exactly as a human payer is held on a
# sacrifice pick, the activation re-issued once their answer is parked.

## The refusal an opponent-chosen spec makes BEFORE anyone is asked: with
## no legal candidate the ability can't be activated at all (CR 601.2c —
## a target must be chosen for every instance of "target").
func _adverse_targets_refusal(plan: TargetPlan, source: CardInstance) -> String:
	for gi in plan.adverse_groups:
		var spec: TargetSpec = plan.specs[gi]
		if spec.legal_targets(self, source, _earlier_refs(plan, gi)).is_empty():
			return "no legal target for '%s'" % spec.description
	return ""


## The refs [param plan] holds for the groups BEFORE [param gi] — what a
## [member TargetSpec.sibling_filter] on group [param gi] reads.
func _earlier_refs(plan: TargetPlan, gi: int) -> Array:
	var out: Array = []
	for k in mini(gi, plan.groups.size()):
		out.append_array(plan.groups[k])
	return out


## Fill every opponent-chosen group of [param plan] by asking the
## opponent of [param pid]. False when a question HELD the action open
## ([method _hold_cost_choice]) — the caller then returns "" and the
## re-issued action reaches here again with the answer parked.
##
## A list of cards is one CARD question; "any target" (Cuombajj Witches)
## can name a player too, so that list is an OPTION question whose labels
## are the candidates' names, answered by index. Either way the candidates
## come ordered by the spec's [member TargetSpec.chooser_order], so the
## first is what the chooser's heuristic takes ([member PlayerChoice.adverse]).
func _fill_adverse_targets(plan: TargetPlan, pid: int, source: CardInstance,
		action: Dictionary) -> bool:
	for gi in plan.adverse_groups:
		var spec: TargetSpec = plan.specs[gi]
		var chooser := opponent_of(pid)
		var refs: Array[TargetRef] = spec.legal_targets(self, source,
			_earlier_refs(plan, gi))
		if refs.is_empty():
			continue   # refused before we got here; nothing to fill
		if spec.chooser_order.is_valid():
			# The order may weigh the ACTIVATOR's own picks (Arena's
			# champion is chosen against a known foe), so they are readable
			# as [method current_targets] while it sorts.
			var order: Callable = spec.chooser_order
			var outer_targets := _resolving_targets
			_resolving_targets = plan.flat()
			refs.sort_custom(func(a: TargetRef, b: TargetRef) -> bool:
				return bool(order.call(self, source, a, b)))
			_resolving_targets = outer_targets
		var prompt: String = spec.chooser_prompt
		if prompt == "":
			prompt = "Select %s." % spec.description
		var cards: Array[CardInstance] = []
		for ref in refs:
			if ref.is_player or ref.is_damage or ref.is_ability:
				cards.clear()
				break
			cards.append(find_instance(ref.instance_id))
		if not cards.is_empty():
			var card_q := _cost_question(chooser, source, PlayerChoice.Kind.CARD,
				prompt)
			card_q.candidates = cards
			card_q.adverse = true
			card_q.hint = cards[0]
			if _hold_cost_choice(card_q, action):
				return false
			var picked := _ask_adverse_card(chooser, source, cards, prompt)
			plan.groups[gi] = [TargetRef.card(picked)]
			continue
		var labels: Array[String] = []
		for ref in refs:
			labels.append(target_label(ref))
		var option_q := _cost_question(chooser, source, PlayerChoice.Kind.OPTION,
			prompt)
		option_q.options = labels
		option_q.adverse = true
		option_q.hint = 0
		if _hold_cost_choice(option_q, action):
			return false
		var index := _ask_adverse_option(chooser, source, labels, prompt)
		plan.groups[gi] = [refs[index]]
	return true


# ------------------------------------------------- targets the GAME rolls --
#
# "… random target creature(s)" (Faerie Dragon, Goblin Polka Band, Orcish
# Catapult): a real target (CR 115.1) that NOBODY names. The roll is made
# when the spell or ability is put on the stack, with the caster's own
# targets (CR 601.2c), on [member rng] so a seeded duel replays it — and
# it comes after every refusal and every cost question, so a cast that is
# refused or held never consumes a roll, and a held one rolls exactly once.

## The refusal a rolled spec makes BEFORE anything is rolled: with no legal
## candidate and at least one target required, the spell can't be cast at
## all (CR 601.2c — a target must be chosen for every instance of
## "target"). A divided effect with nothing to divide (Orcish Catapult for
## X=0) requires none, and "any number" (the Polka Band for X=0) never did.
func _random_targets_refusal(plan: TargetPlan, source: CardInstance) -> String:
	for k in plan.random_groups.size():
		var gi: int = plan.random_groups[k]
		var need: int = plan.random_spans[k].x
		if plan.random_totals[k] == 0:
			need = 0
		if need <= 0:
			continue
		var spec: TargetSpec = plan.specs[gi]
		if spec.legal_targets(self, source, _earlier_refs(plan, gi)).is_empty():
			return "no legal target for '%s'" % spec.description
	return ""


## Fill every rolled group of [param plan]: HOW MANY (the effect's range,
## bounded by what exists and by a divided total — and rolled within it
## for a [member TargetSpec.random_count] spec, else as many as allowed),
## then WHICH ([method RandomEffects.sample] — distinct, CR 601.2c), then
## for a divided effect the SHARES (every target at least one, the rest
## dropped one by one into random hands — CR 601.2d, locked in now: a
## target that leaves takes its share with it, nothing is redistributed).
## Logged, so the roll is on the record the moment it is made.
func _fill_random_targets(plan: TargetPlan, source: CardInstance) -> void:
	for k in plan.random_groups.size():
		var gi: int = plan.random_groups[k]
		var spec: TargetSpec = plan.specs[gi]
		var span: Vector2i = plan.random_spans[k]
		var total: int = plan.random_totals[k]
		var refs: Array[TargetRef] = spec.legal_targets(self, source,
			_earlier_refs(plan, gi))
		var hi: int = span.y
		if hi < 0 or hi > refs.size():
			hi = refs.size()
		if total >= 0:
			hi = mini(hi, total)
		var lo: int = mini(span.x, hi)
		var count: int = hi
		if spec.random_count and hi > lo:
			count = lo + RandomEffects.roll(self, hi - lo + 1)
		var chosen: Array = RandomEffects.sample(self, refs, count)
		var group: Array = []
		if total > 0 and not chosen.is_empty():
			var shares: Array = RandomEffects.distribute(self,
				total - chosen.size(), chosen.size())
			for i in chosen.size():
				var extra: int = int(shares[i]) if i < shares.size() else 0
				group.append(chosen[i].with_amount(1 + extra))
		else:
			group = chosen
		plan.groups[gi] = group
		var names: Array[String] = []
		for ref in group:
			var label := target_label(ref)
			if total > 0:
				label += " (%d)" % ref.amount
			names.append(label)
		log_line("%s's random target%s: %s" % [source.data.card_name,
			"" if group.size() == 1 else "s",
			", ".join(names) if not names.is_empty() else "none"])


## Ask [param pid] — the OPPONENT of the activator — which of
## [param candidates] their choice names, scoped to [param source] the way
## [method _ask_cost_card] is. Never optional: a stale or declined answer
## is the first candidate, the one the order put there.
func _ask_adverse_card(pid: int, source: CardInstance,
		candidates: Array[CardInstance], prompt: String) -> CardInstance:
	var outer := _cost_source
	_cost_source = source.data.card_name
	var picked := agents[pid].choose_card(self, pid, candidates, prompt,
		false, true)
	_cost_source = outer
	if picked == null or not candidates.has(picked):
		picked = candidates[0]
	return picked


## As [method _ask_adverse_card], for a list that includes players:
## returns the index into [param labels].
func _ask_adverse_option(pid: int, source: CardInstance,
		labels: Array[String], prompt: String) -> int:
	var outer := _cost_source
	_cost_source = source.data.card_name
	var picked: int = agents[pid].choose_option(self, pid, labels, prompt,
		0, true)
	_cost_source = outer
	return clampi(picked, 0, labels.size() - 1)


## The name a target wears in a list: the card's, or the player's.
func target_label(ref: TargetRef) -> String:
	if ref.is_player:
		return players[ref.player_id].player_name
	if ref.is_damage:
		return "damage #%d" % ref.packet_id
	if ref.is_ability:
		return "ability #%d" % ref.ability_id
	var inst := find_instance(ref.instance_id)
	if inst == null:
		return str(ref)
	# A face-down permanent has no name (CR 708.2): the label is read out on
	# the stack and in the log to both seats (bug pass 2026-10-03 — "(targeting
	# Shivan Dragon)" named the card under an Illusionary Mask).
	if inst.face_down:
		return "a face-down creature"
	return inst.data.card_name


## Re-issue the action a cost question was held open on. Nothing had been
## mutated when the question was put and no refusal was left, so this is a
## plain second call with the answer now in the seat's mailbox.
func _replay_cost_action(action: Dictionary) -> String:
	match String(action.get("kind", "")):
		"cast":
			return cast_spell(int(action["pid"]), action["inst"],
				action["targets"], int(action["x"]), int(action["mode"]))
		"activate":
			return activate_ability(int(action["pid"]), action["inst"],
				int(action["index"]), action["targets"], int(action["x"]))
		"mana":
			# With the colour and the amount the PLAN gave the first run
			# (h4-4): without them a Reflecting Pool held on its Aura's
			# colour came back asking its own colour as well.
			return tap_for_mana_as_planned(int(action["pid"]), action["inst"],
				int(action["index"]), int(action.get("chosen", -1)),
				int(action.get("planned", -1)))
		"land":
			# A land's entry payment ([method _hold_entry_payment]): the
			# land drop again, with the answers in the seat's mailbox.
			return play_land(int(action["pid"]), action["inst"])
		"special":
			# A special action's cost (Pack 9 E3 — Volrath's Curse's
			# sacrifice, [method ignore_static_effect]).
			return _replay_special_action(action)
		"blockers":
			# Camouflage's pile questions (see [method _camouflage_block_map]):
			# the declaration is re-issued with the answers in hand — the
			# map itself is discarded under Camouflage, so an empty one
			# is all the replay needs.
			return declare_blockers(int(action["pid"]), action.get("map", {}))
		"attackers":
			return declare_attackers(int(action["pid"]), action["ids"], action.get("bands", []))
		"untap":
			# The untap step's own hold (CR 502.3): re-run its decisions
			# with the answers in hand, and move on once none is left.
			if _untap_step():
				_advance_step()
			return ""
		"begin_turn":
			# The turn's own hold ("if you would begin your turn" — Time
			# Vault): re-run the asking with the answer in hand. "Play"
			# goes on into the untap step, which may hold on a question
			# of its own; "skip" has already entered the next turn.
			if not _begin_turn():
				return ""
			# What _enter_step does between the two (bug pass 2026-10-03:
			# the replay skipped it, so "until your next untap step"
			# effects outlived a human's "Play this turn." by a turn) —
			# one shared helper since Pack 8, so the census, the skip and
			# the phasing cannot be forgotten here either.
			_run_untap_step()
			return ""
		"upkeep_batch":
			# The upkeep's trigger batch (CR 503.1a): re-run the ordering
			# questions with the answers in hand, then priority as usual.
			if _flush_upkeep_batch(int(action.get("untap_raised", 0))):
				_open_priority()
			return ""
		"combat_damage":
			# The combat damage step's shield question
			# ([method _finish_combat_damage]): nothing had been dealt.
			_finish_combat_damage()
			return ""
		"damage_deaths":
			# The same question as a damage step's deferred deaths were
			# about to happen ([method _finish_damage_deaths]).
			_finish_damage_deaths()
			return ""
		"draw_step":
			# The draw step's held question (Pack 10 E11): nothing of the
			# step had happened, so it is entered again with the answers
			# parked — it may hold on the next question.
			_enter_step(_step_index)
			return ""
		"end_of_combat", "end_step":
			# The shield question the step's pools would ask
			# ([RegenerationHold]): nothing of the step had happened, so it
			# is entered again, as the draw step is.
			_enter_step(_step_index)
			return ""
		"sweep":
			# The shield question of the state-based sweep as a player
			# would receive priority ([method RegenerationHold.hold_sweep]):
			# nothing had been swept, so the moment is given again.
			match String(action.get("at", "")):
				"resume":
					_resume_priority(int(action["pid"]))
				"mana":
					_after_mana_tap()
				"land":
					# The legend rule's question at the end of a land play.
					_after_land_drop(int(action["pid"]))
				_:
					_open_priority()
			return ""
		"trigger_target":
			# A targeted trigger's question (CR 603.3d), put as a player
			# was about to receive priority: give it again, which re-runs
			# the pass with the answer in hand and may stop on the next
			# held trigger's question. `pid` names the player who was
			# keeping priority after their own action (CR 117.3c); absent,
			# priority was being opened afresh.
			var actor := int(action.get("pid", -1))
			if actor >= 0:
				_resume_priority(actor)
			else:
				_open_priority()
			return ""
	return ""


# ------------------------------------------------ the TURN-BASED hold --
#
# A question asked by a turn-based action (CR 500.1: the untap step's
# "which creature untaps under Smoke", "does the Old Man stay tapped") has
# no stack item for the pre-flight to probe and no cost to replay — but the
# COST hold's record-and-replay fits it exactly: the action collects every
# decision BEFORE it mutates anything, so it can be re-issued from the top
# with the answers parked, and it stops again on the next question. These
# helpers are the cost hold's, scoped by [member _turn_source] instead of
# [member _cost_source] so the question is not stamped as a cost.

## Build one turn-based question, wearing [param source_name].
func _turn_question(pid: int, source_name: String, kind: int,
		prompt: String) -> PlayerChoice:
	var question := PlayerChoice.new(kind, pid, prompt)
	question.source = source_name
	question.step = current_step()
	return question


## Ask [param pid] to pick one of [param candidates] for a turn-based
## action, scoped to [param source_name]. Never optional: a declined or
## stale answer falls back to the first candidate.
func _ask_turn_card(pid: int, source_name: String,
		candidates: Array[CardInstance], prompt: String) -> CardInstance:
	var outer := _turn_source
	_turn_source = source_name
	var picked := agents[pid].choose_card(self, pid, candidates, prompt)
	_turn_source = outer
	if picked == null or not candidates.has(picked):
		picked = candidates[0]
	return picked


## Ask [param pid] one of [param options] for a turn-based action, scoped
## to [param source_name]; returns the index.
func _ask_turn_option(pid: int, source_name: String, options: Array[String],
		prompt: String, hint: int) -> int:
	var outer := _turn_source
	_turn_source = source_name
	var picked := agents[pid].choose_option(self, pid, options, prompt, hint)
	_turn_source = outer
	return picked


## Does [param item] target, with every one of its chosen targets now
## illegal? (CR 608.2b — the fizzle test, shared by spells and abilities.)
func _all_targets_illegal(item: StackItem) -> bool:
	var targeting := false
	var group_i := 0
	var earlier: Array = []   # the slots before this one, for sibling specs
	for effect in item.effects:
		if effect.target_spec == null:
			continue
		var group: Array = []
		if group_i < item.target_groups.size():
			group = item.target_groups[group_i]
		elif group_i < item.targets.size():
			group = [item.targets[group_i]]
		group_i += 1
		# A slot with NO target in it does not make this a targeted
		# ability at all (CR 115.5, 601.2c), so it cannot fizzle for
		# having no legal one — a Circle of Protection with no damage
		# window open still puts up its shield (§6.8), and a Polka Band
		# activated for X=0 resolves doing nothing rather than fizzling.
		if group.is_empty():
			continue
		targeting = true
		for ref in group:
			# Judged from the ABILITY's controller, not its source's
			# current one (CR 113.7a): a sacrificed source has gone home.
			# And still the object chosen (CR 400.7, review 2026-10-21).
			if effect.target_spec.is_legal(self, ref, item.card, earlier, item.controller) \
					and _target_still_chosen(item, ref):
				return false
		earlier.append_array(group)
	return targeting


func _resolve_spell(item: StackItem) -> void:
	var inst := item.card
	# Fizzle check: a spell with targets, all of which are now illegal, is
	# countered on resolution (CR 608.2b).
	var specs := OpponentModeCast.item_specs(item, _spell_target_specs(inst.data, item.mode))
	if not specs.is_empty():
		var any_legal := false
		var targeting := false   # a slot with no ref in it targets nothing (CR 115.5)
		var earlier: Array = []   # the slots before this one, for sibling specs
		for i in specs.size():
			var group: Array = []
			if i < item.target_groups.size():
				group = item.target_groups[i]
			elif i < item.targets.size():
				group = [item.targets[i]]
			if not group.is_empty():
				targeting = true
			for ref in group:
				# Judged from the SPELL's controller (CR 110.2) and only for
				# the object it was cast at (CR 400.7) — both whole-project
				# review 2026-10-21 (engine-2, engine-1).
				if specs[i].is_legal(self, ref, inst, earlier, item.controller) \
						and _target_still_chosen(item, ref):
					any_legal = true
			earlier.append_array(group)
		if targeting and not any_legal:
			log_line("%s fizzles (no legal targets) " % inst.data.card_name)
			_spell_to_graveyard(inst)
			return
	if inst.data.is_permanent_type():
		log_line("Resolving: %s enters the battlefield" % inst.data.card_name,
			inst, "resolve")
		if inst.is_copy:
			# Pack 9 E6 — CR 608.3f: a COPY of a permanent spell becomes a
			# token as it enters (so it ceases to exist when it leaves).
			_rec(inst, &"is_copy")
			_rec(inst, &"is_token")
			inst.is_copy = false
			inst.is_token = true
		if inst.data.is_aura():
			var host := find_instance(item.targets[0].instance_id)
			# Animate Dead: raise the graveyard target FIRST, then attach.
			if inst.data.aura_reanimates and host.zone == Mtg.Zone.GRAVEYARD:
				reanimate(host, item.controller)
			# It enters ATTACHED (CR 303.4a) — the host rides along.
			if not _put_on_battlefield(inst, item.controller, host):
				return   # refused entry: it is already in its owner's graveyard
			# Control auras are tracked by the layer/duration registry.
			recalculate()
		else:
			_put_on_battlefield(inst, item.controller)
		_stamp_cast_permanent(inst, item.controller)
	else:
		log_line("Resolving: %s" % inst.data.card_name, inst, "resolve")
		_run_effects(item)
		_spell_to_graveyard(inst, bool(item.cost_paid.get("buyback", false)))


## Where a finished instant/sorcery goes. A card goes to its owner's
## graveyard; a COPY of a spell (Fork) is not a card and simply ceases to
## exist (CR 707.10a / 608.2m). [param buyback]: the spell RESOLVED with
## its buyback paid, and goes to its owner's hand instead (CR 702.27a,
## Pack 9 E2) — never passed for a fizzle, which does not resolve.
func _spell_to_graveyard(inst: CardInstance, buyback := false) -> void:
	_forget_x(inst)
	_spell_goes_home(inst)
	# "Exile Recall" — a spell that removes itself on resolution.
	if inst.exile_after_resolution and not inst.is_copy:
		_rec_move(inst, inst.owner_id, Mtg.Zone.EXILE)
		_rec(inst, &"exile_after_resolution")
		inst.exile_after_resolution = false
		_rec(inst, &"graveyard_exile_spell")
		inst.graveyard_exile_spell = false
		_enter_exile(inst)
		players[inst.owner_id].exile.append(inst)
		log_line("%s is exiled" % inst.data.card_name, inst)
		return
	if inst.is_copy:
		if undo_log != null:
			_rec(inst, &"zone")
			_rec(self, &"_instances")
		inst.zone = Mtg.Zone.EXILE   # nowhere, really — it stops existing
		_instances.erase(inst.id)
		return
	if buyback:
		_p9e2_return_to_hand(inst)
		return
	_rec_move(inst, inst.owner_id, Mtg.Zone.GRAVEYARD)
	# Bösium Strip's "exile it instead" and Forbidden Crypt both apply here,
	# to a resolved spell and to a fizzled one alike.
	_land_in_graveyard(inst)


## Run a stack item's effects in order, pairing each targeting effect with
## its chosen target. Individually illegal targets skip just that effect
## (CR 608.2c — the rest of the spell still happens).
func _run_effects(item: StackItem) -> void:
	# The whole object's target list, for the effect that needs a SIBLING
	# slot (see [method current_targets]). Restored rather than cleared so a
	# resolution nested inside another one (a copy resolving mid-resolution)
	# hands the outer one its list back.
	var outer_targets := _resolving_targets
	var outer_cost := _resolving_cost
	_resolving_targets = item.targets
	_resolving_cost = item.cost_paid
	_run_effects_impl(item)
	_resolving_targets = outer_targets
	_resolving_cost = outer_cost


func _run_effects_impl(item: StackItem) -> void:
	var group_i := 0
	var earlier: Array = []   # the slots before this one, for sibling specs
	for effect in item.effects:
		var group: Array = []
		var chosen := 0   # the group's size as cast, for chosen_target_count
		if effect.target_spec != null:
			# Each targeting effect owns one GROUP of refs (one for the
			# single-target majority, N for "X target creatures" and the
			# divided spells) — see TargetPlan.
			if group_i < item.target_groups.size():
				group = item.target_groups[group_i]
			elif group_i < item.targets.size():
				group = [item.targets[group_i]]   # triggers/legacy callers
			group_i += 1
			chosen = group.size()
			# Targets that became illegal drop out individually; the rest of
			# the effect still happens (CR 608.2c). A slot stated relative
			# to an earlier one (TargetSpec.sibling_filter) is judged with
			# the refs that slot holds, illegal or not — the requirement is
			# about the object that was named.
			var still_legal: Array = []
			for ref in group:
				# A card that left its zone and came back is a new object
				# and no target of this one (CR 400.7, review 2026-10-21).
				if effect.target_spec.is_legal(self, ref, item.card, earlier, item.controller) \
						and _target_still_chosen(item, ref):
					still_legal.append(ref)
			earlier.append_array(group)
			if still_legal.size() < group.size():
				log_line("(target for '%s' is illegal — skipped)" % effect.target_spec.description)
			if still_legal.is_empty():
				# ...unless the target was OPTIONAL and none was taken, in
				# which case the effect has its own untargeted behaviour
				# (§6.8: a Circle of Protection outside a damage window).
				if not (effect.resolves_untargeted and group.is_empty()):
					continue
			group = still_legal
		# Restored, not cleared: an effect may resolve another object
		# inside itself (a copy), as for _resolving_targets above.
		var outer_chosen := _resolving_chosen
		_resolving_chosen = chosen
		effect.resolve_multi(self, item.card, item.controller, group, item.x_value)
		_resolving_chosen = outer_chosen


## Run [param inst]'s ENTRY PAYMENT ([member CardData.entry_payment]) for
## [param controller]; true when it paid. Asked outside any resolution or
## turn-based action — a land PLAYED (CR 305.1) — its questions wear the
## land's name as COST questions, the shape [method _hold_entry_payment]
## holds and parks answers under (bug pass 2026-10-04, H5-F4). Inside a
## resolution they stay that resolution's, which the pre-flight holds.
func _pay_entry(inst: CardInstance, controller: int) -> bool:
	if _resolving_item != null or _resolving_source != "" or _turn_source != "":
		return bool(inst.data.entry_payment.call(self, inst, controller))
	var outer := _cost_source
	_cost_source = inst.data.card_name
	var paid := bool(inst.data.entry_payment.call(self, inst, controller))
	_cost_source = outer
	return paid


## [param host]: the object an AURA enters attached to. An Aura enters the
## battlefield ALREADY attached (CR 303.4a-b: "an Aura spell that resolves
## enters attached to the object it targeted"), so the attachment is made
## here, before the first recalculation, before "as this enters" and
## before the ENTERS_BATTLEFIELD event — an Aura's own arrival trigger
## (Earthbind's "if enchanted creature has flying") and its static
## abilities see their host from the very first moment.
##
## [param extra_counters] ({kind: count}): counters an EFFECT puts on the
## permanent as it enters — "return it to the battlefield with a +1/+1
## counter on it" (Sand Golem). They are there before the first
## recalculation and before any "enters" listener looks, as the permanent's
## own [member CardData.enters_with_counters] are; and, being the effect's
## and not the permanent's, they come whatever abilities it has (the bug
## campaign c12, h3-16).
func _put_on_battlefield(inst: CardInstance, controller: int,
		host: CardInstance = null, tapped := false, extra_counters: Dictionary = {}) -> bool:
	# Pack 10 E10 split this arrival into its three moments, so that
	# [method put_onto_battlefield_together] can run the first for every
	# card of a batch before the second runs for any (CR 101.4, 303.4f):
	# the replacements and choices, the placement, the announcement.
	var arrival := _arrival_replacements(inst, controller)
	if arrival.is_empty():
		return false
	var silenced := bool(arrival["silenced"])
	_place_arrival(inst, controller, host, tapped, extra_counters, silenced)
	recalculate()
	_announce_arrival(inst, controller, silenced)
	return true


## The FIRST moment of an arrival ([method _put_on_battlefield]): what
## replaces or refuses it, asked before the permanent touches the
## battlefield. Returns `{}` when it does not enter at all (refused — it is
## back where it came from — or an entry payment not made — it is in its
## owner's graveyard), else `{"silenced": bool}`.
func _arrival_replacements(inst: CardInstance, controller: int) -> Dictionary:
	# "Lands can't enter the battlefield" (Worms of the Earth) and "put this
	# creature into its owner's graveyard instead of onto the battlefield"
	# (Frankenstein's Monster): a refusal, asked before anything about the
	# arrival has happened. Returns false to every caller that has post-work
	# to skip; the object itself is put back where it came from.
	var refused := entry_refused(inst, controller)
	if refused != "":
		_arrival_refused(inst, refused)
		return {}
	# THE PERMANENT'S OWN ENTRY REPLACEMENTS (CR 614.12, Pack 9 bug pass
	# h4-2 / h2-7): which apply is judged on the permanent AS IT WOULD EXIST
	# on the battlefield — with the continuous effects that already exist
	# (Humility, Titania's Song, Blood Moon) and with the replacements that
	# already modified how it enters (the copy). One that would have no
	# abilities there (or enters face down) gets none of its own: no copy,
	# no entry payment, no own "enters tapped", no counters, no "as this
	# enters". What OTHER permanents radiate (Kismet) still applies.
	var silenced := _enters_without_abilities(inst, controller)
	# "You may have this enter as a copy of ..." is a REPLACEMENT effect
	# (CR 614.1c): it applies as the permanent enters, before anything —
	# including state-based actions — ever sees the printed 0/0 body. It
	# comes FIRST: a Copy Artifact that copies a Mox Diamond is a Mox
	# Diamond for the payment below.
	var copied := false
	var was_added_types := inst.added_types
	var was_color_override := inst.color_override
	if not silenced and not inst.data.enters_as_copy.is_empty():
		var printed := inst.data
		_apply_enters_as_copy(inst, controller)
		copied = inst.data != printed
		if copied:
			silenced = _enters_without_abilities(inst, controller)
	if not silenced and inst.data.entry_payment.is_valid() \
			and not _pay_entry(inst, controller):
		if copied:
			# It never entered: no copy is left behind (CR 707.2).
			_rec(inst, &"added_types")
			_rec(inst, &"color_override")
			inst.added_types = was_added_types
			inst.color_override = was_color_override
			inst.restore_printed_identity()
		if inst.zone == Mtg.Zone.GRAVEYARD:
			# Already its owner's graveyard card (raised and refused): it
			# stays there — card_to_graveyard_from_anywhere would see the
			# zone and do nothing, leaving it in no zone array (E10).
			if not players[inst.owner_id].graveyard.has(inst):
				_rec(players[inst.owner_id], &"graveyard")
				players[inst.owner_id].graveyard.append(inst)
		else:
			card_to_graveyard_from_anywhere(inst)
		return {}
	return {"silenced": silenced}


## The SECOND moment of an arrival: the permanent is on the battlefield —
## zone, controller, timestamp, host, sickness, tapped, counters — with
## nothing recalculated and nothing announced yet. [param check_tapped]
## false: [param tapped] was decided already (a batch decides it for every
## card before any is placed, so a Kismet arriving in the same batch does
## not reach the others).
func _place_arrival(inst: CardInstance, controller: int, host: CardInstance,
		tapped: bool, extra_counters: Dictionary, silenced: bool,
		check_tapped := true) -> void:
	if undo_log != null:
		_rec(inst, &"zone")
		_rec(inst, &"controller_id")
		_rec(inst, &"summoning_sick")
		_rec(inst, &"tapped")
		_rec(inst, &"counters")
		_rec(inst, &"layer_timestamp")
		_rec(inst, &"control_upkeep_mark")
		_rec(players[controller], &"battlefield")
		_rec(players[controller], &"acted_this_turn")
		_rec(self, &"_battlefield_order")
	inst.zone = Mtg.Zone.BATTLEFIELD
	inst.controller_id = controller
	# Echo's clock (CR 702.30a, Pack 10 E1): it came under this player's
	# control now — see [method came_under_control_since_last_upkeep].
	inst.control_upkeep_mark = players[controller].upkeeps_begun
	if inst.graveyard_exile_spell:
		# A spell's "if it would be put into a graveyard, exile it instead"
		# (Bösium Strip) ends when it stops being a spell (CR 400.7).
		_rec(inst, &"graveyard_exile_spell")
		inst.graveyard_exile_spell = false
	# CR 613.7b — a permanent receives a timestamp when it enters the
	# battlefield, and it is the same clock every floating effect is stamped
	# from, so a static's layer-6 grant can be ordered against an
	# until-end-of-turn loss (CardInstance.layer_timestamp, 2026-09-11).
	# CR 400.7: what comes back is a new object and is stamped afresh.
	inst.layer_timestamp = continuous.next_timestamp()
	if host != null:
		if undo_log != null:
			_rec(inst, &"attached_to")
			_rec(host, &"attachments")
		inst.attached_to = host.id
		host.attachments.append(inst.id)
	# Arboria: "put a nontoken permanent onto the battlefield during their
	# last turn" — again, only on that player's own turn.
	if not inst.is_token and controller == active_player:
		players[controller].acted_this_turn = true
	# CR 400.7 + 506.4: what arrives is a NEW object and was never declared
	# as an attacker or a blocker. A card that left the battlefield mid-combat
	# and comes straight back keeps its instance id (Tawnos's Coffin releasing
	# its prisoner when the Coffin is untapped), so a stale combat entry under
	# that id would let it deal its combat damage a second time.
	combat.forget(inst.id)
	# EVERY permanent starts "sick" — the flag really means "not under its
	# controller's control since their turn began" (CR 302.6), and a LAND
	# animated into a creature the turn it was played must not attack.
	inst.summoning_sick = true
	inst.tapped = tapped or (check_tapped and _arrives_tapped(inst, controller, not silenced))
	if not silenced:   # CR 614.12 (above)
		for kind in inst.data.enters_with_counters:   # Triskelion, Clockwork Beast
			inst.counters[kind] = int(inst.data.enters_with_counters[kind])
	for kind in extra_counters:   # an effect's "with N counters on it" (h3-16)
		inst.counters[kind] = int(inst.counters.get(kind, 0)) + int(extra_counters[kind])
	if not silenced:   # a cap is its own ability too ([method counter_cap])
		for kind in inst.data.counter_caps:
			if int(inst.counters.get(kind, 0)) > int(inst.data.counter_caps[kind]):
				inst.counters[kind] = int(inst.data.counter_caps[kind])
	players[controller].battlefield.append(inst)
	_battlefield_order.append(inst.id)
	_battlefield_changed()


## The THIRD moment of an arrival, after the board has been recalculated
## with it: "as this enters" and then the ENTERS_BATTLEFIELD event.
func _announce_arrival(inst: CardInstance, controller: int, silenced: bool) -> void:
	_as_enters(inst, controller, silenced)
	dispatch_event(Mtg.EventType.ENTERS_BATTLEFIELD,
		{"instance": inst, "controller": controller})


## "As this permanent enters, ..." — a REPLACEMENT effect (CR 614.1c).
## It runs with the permanent already on the battlefield, so it may
## sacrifice, pay life or ask its controller something, but before state
## -based actions and before the ENTERS_BATTLEFIELD trigger: a */* body
## (Wood Elemental, Nameless Race) has to settle its size before anything
## could see a 0/0. The recalculate is what publishes whatever the
## callback wrote into memory. Not for a permanent with no abilities as it
## exists here (CR 614.12: Dracoplasm under Humility).
func _as_enters(inst: CardInstance, controller: int, silenced: bool) -> void:
	if not silenced and inst.data.as_enters.is_valid():
		inst.data.as_enters.call(self, inst, controller)
		recalculate()


## Why [param inst] may NOT enter the battlefield under [param controller],
## or "" when it may. Two sources, and both are CR 614.1c-shaped
## prohibitions rather than modifications:
## - the card's OWN veto ([member CardData.entry_condition]) — "if you
##   can't, put this creature into its owner's graveyard instead of onto
##   the battlefield" (Frankenstein's Monster);
## - a ban RADIATED by something already on the battlefield
##   ([member CardData.enters_ban_rule]) — "lands can't enter the
##   battlefield" (Worms of the Earth).
##
## Asked before the permanent touches the battlefield, which is what makes
## the printed wording true: a refused arrival fires no
## enters-the-battlefield trigger and, because the object never entered, no
## leave- or dies-trigger either.
func entry_refused(inst: CardInstance, controller: int) -> String:
	if inst == null:
		return ""
	# Its OWN veto is one of its abilities: a permanent that would have none
	# on the battlefield (CR 614.12) does not refuse its own arrival.
	if inst.data.entry_condition.is_valid() and not _enters_without_abilities(inst, controller):
		var own_veto := String(
			inst.data.entry_condition.call(self, inst, controller))
		if own_veto != "":
			return own_veto
	for other in all_battlefield():
		if other == inst or other.cur_abilities_silenced \
				or other.cur_statics_suspended:
			continue
		if not other.data.enters_ban_rule.is_valid():
			continue
		if bool(other.data.enters_ban_rule.call(self, other, inst, controller)):
			return other.data.card_name
	return ""


## An arrival was refused ([method entry_refused]). The object never enters
## the battlefield, so it stays in the zone it was about to leave: a
## fetched land goes back into the library (which its search shuffles
## anyway), a card offered from a hand, a graveyard or exile stays there.
## A permanent SPELL has no zone to stay in — the stack is not a resting
## place — so it is put into its owner's graveyard, and a TOKEN that cannot
## enter simply ceases to exist (CR 111.7).
func _arrival_refused(inst: CardInstance, why: String) -> void:
	log_line("%s can't enter the battlefield (%s)" % [inst.data.card_name, why])
	if inst.is_token:
		if undo_log != null:
			_rec(inst, &"zone")
			_rec(self, &"_instances")
		inst.zone = Mtg.Zone.EXILE   # nowhere, really — it stops existing
		_instances.erase(inst.id)
		return
	var home := players[inst.owner_id]
	if undo_log != null:
		_rec(inst, &"zone")
		for f in ZONE_FIELD.values():
			_rec(home, f)
	match inst.zone:
		Mtg.Zone.LIBRARY:
			if not home.library.has(inst):
				home.library.append(inst)
				_shuffle(home.library)
		Mtg.Zone.HAND:
			if not home.hand.has(inst):
				home.hand.append(inst)
		Mtg.Zone.EXILE:
			if not home.exile.has(inst):
				home.exile.append(inst)
		Mtg.Zone.GRAVEYARD:
			if not home.graveyard.has(inst):
				home.graveyard.append(inst)
		_:
			if not home.graveyard.has(inst):
				_spell_goes_home(inst)
				_land_in_graveyard(inst)   # a refused permanent SPELL (Forbidden Crypt applies)
	_emit_state()


## Does [param inst] arrive TAPPED? Its own printed clause (Nevinyrral's
## Disk), or a replacement radiated by something already on the battlefield
## (Kismet) — CR 614.1c, so the permanent is never untapped for an instant
## and no became-tapped trigger fires. [param inst] is not on the
## battlefield yet, which is exactly why this is asked here and not by a
## trigger. [param own] false: the permanent would have no abilities as it
## exists on the battlefield (CR 614.12 — a nonbasic land under Blood Moon),
## so only the radiated clauses are asked (Pack 9 bug pass h4-2).
##
## A radiated clause is asked about the permanent AS IT WOULD EXIST on the
## battlefield, too (CR 614.12; 0.60.19 bug pass, h2-2): an enchantment
## entering under an Opalescence already there is a creature there, and
## Kismet taps it. The clauses that apply are the board's as it is — what
## the arriving permanent would do to THEM is no part of the question.
func _arrives_tapped(inst: CardInstance, controller: int, own := true) -> bool:
	if own and inst.data.enters_tapped:
		return true
	var radiating: Array[CardInstance] = []
	for other in all_battlefield():
		if other == inst or other.cur_abilities_silenced or other.cur_statics_suspended:
			continue
		if other.data.enters_tapped_rule.is_valid():
			radiating.append(other)
	if radiating.is_empty():
		return false
	var first_yes := func() -> CardInstance:
		for other in radiating:
			if bool(other.data.enters_tapped_rule.call(self, other, inst, controller)):
				return other
		return null
	var tapper: CardInstance = null
	if not inst.face_down and _entry_silencer_possible(inst) \
			and not players[controller].battlefield.has(inst) \
			and not _battlefield_order.has(inst.id):
		tapper = _as_it_would_exist(inst, controller, first_yes)
	else:
		tapper = first_yes.call()
	if tapper == null:
		return false
	log_line("%s enters tapped (%s)" % [inst.data.card_name, tapper.data.card_name])
	return true


## Resolve a card's enters-as-a-copy replacement (Clone, Copy Artifact,
## Vesuvan Doppelganger). The controller's agent picks what to copy; with
## nothing legal to copy the permanent simply enters as printed.
func _apply_enters_as_copy(inst: CardInstance, controller: int) -> void:
	var spec: Dictionary = inst.data.enters_as_copy
	var filter: Callable = spec["filter"]
	var candidates: Array[CardInstance] = []
	for other in all_battlefield():
		if other != inst and (not filter.is_valid() or filter.call(other)):
			candidates.append(other)
	if candidates.is_empty():
		return
	# "YOU MAY have this enter as a copy of ..." — declining is legal and
	# is sometimes the only sane line (a forced copy of an opponent's Lord
	# of the Pit or Ankh of Mishra is worse than entering as a 0/0), so the
	# question is OPTIONAL: a null answer means "enter as printed".
	# A LEGEND ALREADY IN PLAY IS A SHAPE THAT BURIES THE COPY (the polish
	# pass, 2026-10-28; hunt of 2026-10-21): under the 1997 legend rule
	# the newest legend of a name goes ([method _newest_duplicate_legend]),
	# and a copy has been that legend for no time at all. 1997's Clone
	# offered every creature in play (`card_clone`, SHANDALAR 0x00473c2e),
	# so the shape stays a legal answer — offered LAST, the question saying
	# why, and never a heuristic's pick ([member PlayerChoice.copying]).
	# Under the MODERN legend rule (RulesOptions.modern_legend_rule) nothing
	# is buried at once: a copy of a legend its controller already controls
	# is offered last too, the question saying the player then keeps one
	# of the two ([method LegendRule.copy_keeps_one]); the opponent's
	# legend is a shape like any other.
	var lives: Array[CardInstance] = []
	var buried: Array[CardInstance] = []
	var keeps_one: Array[CardInstance] = []
	for other in candidates:
		if legend_copy_is_buried(other):
			buried.append(other)
		elif LegendRule.copy_keeps_one(self, other, controller):
			keeps_one.append(other)
		else:
			lives.append(other)
	var prompt := "Copy %s?" % String(spec.get("desc", "a permanent"))
	if not buried.is_empty():
		prompt += " A copy of a legend already in play is buried at once."
		lives.append_array(buried)
		candidates = lives
	elif not keeps_one.is_empty():
		prompt += " If it copies a legend you control, you then keep only one of the two."
		lives.append_array(keeps_one)
		candidates = lives
	var chosen := agents[controller].choose_card(self, controller, candidates,
		prompt, true, false, false, true)
	if chosen == null:
		return
	if not candidates.has(chosen):
		chosen = candidates[0]
	var adopted: CardData = copiable_data(chosen)
	var transform: Callable = spec.get("transform", Callable())
	if transform.is_valid():
		adopted = transform.call(adopted)
	become_copy(inst, adopted, int(spec.get("extra_types", 0)),
		bool(spec.get("keep_own_colors", false)))


## Run a departing permanent's IMMEDIATE leave hook
## ([member CardData.as_leaves]). Every one of the battlefield's four exits
## — graveyard, exile, hand and ante — calls this at exactly the same
## point: after the leave-triggers are on the stack (CR 603.6d) and after
## this object's own floating effects are forgotten (CR 400.7), and before
## [method recalculate] recomputes the world without it.
##
## That instant is the whole reason the hook exists. A trigger resolves
## from the stack, by which time the departing permanent's statics have
## already been un-applied, so "this effect continues until end of turn"
## (Titania's Song) has nothing left to continue. Here the board is still
## exactly as the permanent left it, and the callback can register floating
## effects with a duration of their own ([ContinuousEffects.Duration]).
##
## [param parting_memory] is the same snapshot of
## [member CardInstance.memory] the LEAVES_BATTLEFIELD event carries. The
## live one is already gone — [method CardInstance.clear_battlefield_state]
## wipes card-local choices as the permanent leaves — so a hook that has to
## remember something (Oubliette's prisoner) reads it from here.
func _run_leave_hook(inst: CardInstance, was_controller: int,
		parting_memory: Dictionary) -> void:
	# Seat-level permissions keyed to the departed object go with it, for
	# the reason [method ContinuousEffects.forget_instance] just ran: what
	# comes back is a NEW object (CR 400.7), not "that permanent".
	_drop_paid_prevention_for(inst.id)
	if inst.data.as_leaves.is_valid():
		inst.data.as_leaves.call(self, inst, was_controller, parting_memory)


## [param sacrificed]: the permanent was SACRIFICED rather than destroyed
## or put there by a rule. It rides on the LEAVES_BATTLEFIELD and DIES
## events as `sacrificed`, because "if it wasn't sacrificed" is a clause
## real cards carry (Urza's Miter) and nothing else can tell the two apart
## once the permanent is in the graveyard.
func _move_to_graveyard(inst: CardInstance, died: bool,
		sacrificed := false) -> void:
	if _exile_departure_instead(inst): return
	# The two "if this creature would die" replacements below are the
	# creature's OWN abilities: a face-down permanent has none (CR 708.2,
	# Illusionary Mask) and neither has one that lost them (Titania's Song,
	# the same flag) — so either simply dies.
	var own_replacements := not inst.face_down and not inst.cur_abilities_silenced
	# "If this creature would die, return it to its owner's hand instead"
	# (Firestorm Phoenix) — a replacement effect, so no dies-trigger fires.
	# A TOKEN copy too (the bug campaign c12, h3-11): "this creature" is
	# the token, so it goes to the hand and there ceases to exist (CR
	# 111.7, [method _return_from_battlefield]) — it never dies. Until then
	# tokens were left out, so a token Phoenix died and fed a Grim Feast.
	if died and own_replacements and inst.data.dies_returns_to_hand:
		log_line("%s returns to its owner's hand instead of dying" % inst.data.card_name)
		return_to_hand(inst)
		if inst.data.dies_to_hand_locks and inst.zone == Mtg.Zone.HAND:
			_lock_in_hand(inst)
		return
	# "If it would die this turn, exile it instead" (Disintegrate) — a
	# replacement, so no dies-trigger fires and nothing hits a graveyard.
	# A TOKEN too (bug hunt 2026-10-21, handover): it is exiled, then
	# ceases to exist (CR 111.7, [method exile_permanent]); until then it
	# was let die, and its dies-triggers fired.
	if died and inst.exile_instead_of_dying:
		log_line("%s is exiled instead of dying" % inst.data.card_name)
		exile_permanent(inst)
		return
	# "If this creature would die, put it on top of its owner's library
	# instead" (Gravebane Zombie, CR 614.1) — no dies-trigger either.
	# SIMPLIFIED (docs/ROADMAP.md, "Two dying-card replacements"): with a
	# Forbidden Crypt also applying, the card's own replacement is applied
	# without asking (CR 616.1 lets its controller choose; this order keeps
	# the card). A token copy is replaced too and ceases to exist on the
	# library (CR 111.7; h3-11, as the Phoenix above).
	if died and own_replacements and inst.data.dies_to_library_top:
		log_line("%s goes on top of its owner's library instead of dying" % inst.data.card_name)
		return_permanent_to_library_top(inst)
		return
	# Forbidden Crypt: the card is exiled instead of being put into its
	# owner's graveyard — so it never DIES (CR 700.4), no dies-trigger.
	if _graveyard_becomes_exile(inst):
		log_line("%s is exiled instead of being put into a graveyard" % inst.data.card_name)
		exile_permanent(inst)
		return
	var controller := inst.controller_id
	_rec_departure(inst, inst.owner_id, Mtg.Zone.GRAVEYARD)
	# Snapshot per-turn bookkeeping BEFORE the battlefield-state wipe —
	# dies-triggers (Sengir Vampire) read it from the event.
	var damaged_by := inst.damaged_by_this_turn.duplicate()
	var damaged_by_amounts := inst.damage_from_this_turn.duplicate()
	var origins := inst.damage_origins_this_turn.duplicate()
	# Card-local choices die with the battlefield state, so leave- and
	# dies-triggers get a SNAPSHOT of them (Dance of Many remembers which
	# token it made; Jihad remembers its colour).
	var parting_memory := inst.memory.duplicate()
	# Departing control/reanimation auras settle their host's fate first:
	# stolen hosts go home (Control Magic), reanimated ones die again
	# (Animate Dead) — checked before attachment state wipes.
	_detach_departing_aura(inst)
	players[controller].battlefield.erase(inst)
	_battlefield_order.erase(inst.id)
	_battlefield_changed()
	# Anything attached to it is now orphaned; SBA sweeps it to the graveyard.
	inst.clear_battlefield_state()
	_enter_graveyard(inst)
	# "For each creature put into YOUR graveyard from the battlefield this
	# turn" (Asmira, Urborg Justice): its OWNER's tally — a token included,
	# it reached that graveyard before it ceased to exist (CR 111.7). Last
	# known information decides what it was (CR 608.2h).
	if (inst.last_types & Mtg.CardType.CREATURE) != 0:
		_rec(players[inst.owner_id], &"creatures_to_graveyard_this_turn")
		players[inst.owner_id].creatures_to_graveyard_this_turn += 1
	# A TOKEN ceases to exist instead of resting in a graveyard
	# (CR 704.5e) — its dies-trigger still fires, then it is gone.
	if not inst.is_token:
		players[inst.owner_id].graveyard.append(inst)
		_rec(self, &"graveyard_from_battlefield_this_turn")
		graveyard_from_battlefield_this_turn.append(
			{"id": inst.id, "entry": inst.graveyard_entry})
	dispatch_event(Mtg.EventType.LEAVES_BATTLEFIELD,
		{"instance": inst, "from_controller": controller,
			"sacrificed": sacrificed, "memory": parting_memory},
		inst)   # the departing card hears its own leave-trigger (CR 603.6d)
	if died:
		# LAST KNOWN INFORMATION (CR 608.2h): an animated Mishra's Factory
		# died as a creature even though its printed types say otherwise.
		if (inst.last_types & Mtg.CardType.CREATURE) != 0:
			creatures_died_this_turn += 1
			_rec(self, &"deaths_this_turn")
			deaths_this_turn.append({"id": inst.id, "entry": inst.graveyard_entry,
				"origins": origins, "token": inst.is_token})
		dispatch_event(Mtg.EventType.DIES,
			{"instance": inst, "controller": controller,
				"graveyard_entry": inst.graveyard_entry,
				"damaged_by": damaged_by,
				"damaged_by_amounts": damaged_by_amounts,
				"damage_origins": origins,
				"sacrificed": sacrificed, "memory": parting_memory},
			inst)   # the dead card hears its own dies-trigger (603.6b)
		# Floating "when that creature dies this turn" watches
		# (Reincarnation) — they outlive whatever placed them, and each
		# fires once.
		for i in range(death_watchers.size() - 1, -1, -1):
			if int(death_watchers[i]["instance_id"]) != inst.id \
					or int(death_watchers[i].get("stamp", inst.layer_timestamp)) != inst.layer_timestamp:
				continue
			var watch: Dictionary = death_watchers[i]
			death_watchers.remove_at(i)
			# DUE, not run here (review 2026-11-21): the rest of this
			# departure has yet to happen — the copy's identity restored,
			# the leave hook, the floating effects forgotten — and so has
			# the rest of a simultaneous batch. Run inline, a Reincarnation
			# that raised the same Clone had it reset to a bare 0/0 by the
			# lines below, and a creature dying in the same Wrath was not
			# yet in the graveyard to be chosen.
			_due_death_watches.append({"callback": watch["callback"], "dead": inst})
	if inst.is_token:
		inst.zone = Mtg.Zone.EXILE   # gone for good; nothing can find it
		_instances.erase(inst.id)
	# The object that left is a NEW object wherever it landed (CR 400.7):
	# drop every until-end-of-turn effect still keyed to its id, or replaying
	# the card this turn would inherit them.
	continuous.forget_instance(inst.id)
	_run_leave_hook(inst, controller, parting_memory)
	# A copy is only a copy while it is on the battlefield (CR 707.2). The
	# identity is restored HERE, after its own leave- and dies-triggers have
	# been offered the event, so a Clone of Onulet still pays out (608.2h).
	inst.restore_printed_identity()
	recalculate()
	# Pack 10 E4: a CARD put into a graveyard from the battlefield (a token
	# rests nowhere, CR 111.7) — announced LAST, after its own leave and
	# dies events, as the new graveyard object it is (CR 400.7: printed
	# characteristics again). A "from anywhere" listener never looks back
	# (CR 603.6c), so the departed permanent itself is not offered it.
	_announce_graveyard_arrival(inst, Mtg.Zone.BATTLEFIELD, controller)
	# A Living Lands going takes its Forests out of combat at once (CR
	# 506.4; campaign 2026-10-12 b3-6) — this departure runs no state-based
	# check of its own. Held inside a departure batch: its close checks.
	if _depart_hold == 0:
		_drop_noncreatures_from_combat()
	_run_due_death_watches()


## Run the death watches that came due ([member _due_death_watches]) — once
## the departure that raised them is complete and no batch of simultaneous
## departures is still open ([method depart_together], a
## [method begin_simultaneous] bracket, the state-based sweep): each closes
## through here. A watch may itself bury something; what that raises runs
## in the same pass.
func _run_due_death_watches() -> void:
	if _depart_hold > 0 or _defer_depth > 0 or _running_death_watches:
		return
	_running_death_watches = true
	while not _due_death_watches.is_empty() and not game_over:
		_rec(self, &"_due_death_watches")
		var due: Dictionary = _due_death_watches.pop_front()
		(due["callback"] as Callable).call(self, due["dead"])
	_running_death_watches = false


## Create [param count] TOKENS from [param data] under [param controller]'s
## control (Rukh Egg's bird, The Hive's wasps, Boris Devilboon's demons).
## Tokens are ordinary CardInstances with is_token set: they get ETB
## triggers, summoning sickness and everything else, but cease to exist
## when they leave the battlefield (CR 704.5e).
## Returns the tokens created.
func create_token(controller: int, data: CardData, count := 1) -> Array[CardInstance]:
	var made: Array[CardInstance] = []
	for _i in count:
		var inst := CardInstance.new(data, _next_instance_id, controller)
		_rec(self, &"_next_instance_id")
		_rec(self, &"_instances")
		_next_instance_id += 1
		inst.is_token = true
		_instances[inst.id] = inst
		if not _put_on_battlefield(inst, controller):
			continue   # refused entry: it never existed (CR 111.7)
		made.append(inst)
		log_line("%s creates %s" % [players[controller].player_name, data.card_name])
	return made


## Queue a TOKEN to be created at the beginning of the next end step
## (Rukh Egg's 4/4 bird). Survives its source leaving the battlefield —
## the delayed effect is independent of the card that scheduled it.
func schedule_end_step_token(controller: int, data: CardData) -> void:
	_end_step_tokens.append({"controller": controller, "data": data})


## Create a DELAYED triggered ability (CR 603.7a) — see [member
## delayed_triggers]. [param trig] is an ordinary [TriggeredAbility]
## whose condition and resolution are handed [param source] as usual;
## "you" in its text is [param controller], the player who controlled
## the spell or ability that created it (CR 603.7d), fixed here — a
## card that binds the controller into its callables reads the same
## value. It triggers ONCE (CR 603.7c) unless [param repeats], and
## [param memory] is state the trigger may keep between firings, read
## and written on resolution through [method current_delayed] (it is
## journaled with the queue, which a Callable's bound arguments are
## not). Returns the entry, so the caller may add a settlement (Nafs
## Asp: [method settle_delayed_trigger]).
func schedule_delayed_trigger(trig: TriggeredAbility, controller: int,
		source: CardInstance, repeats := false, memory := {},
		desc := "") -> Dictionary:
	_rec(self, &"delayed_triggers")
	_rec(self, &"_next_delayed_id")
	var entry := {
		"id": _next_delayed_id, "trigger": trig, "controller": controller,
		"source": source, "repeats": repeats, "memory": memory,
		"desc": desc if desc != "" else trig.text,
	}
	_next_delayed_id += 1
	delayed_triggers.append(entry)
	return entry


## CR 400.7: entering the graveyard creates a new object, even if this
## physical card has been there before. Used by delayed zone-change effects.
func _enter_graveyard(inst: CardInstance) -> void:
	_rec(inst, &"zone")
	_rec(inst, &"graveyard_entry")
	inst.zone = Mtg.Zone.GRAVEYARD
	inst.graveyard_entry += 1


## FORBIDDEN CRYPT'S GATE: "If a card would be put into your graveyard from
## anywhere, exile that card instead" (CR 614.1). True when [param inst] —
## a CARD (a token or a spell copy is not one) — is about to be put into
## the graveyard of an owner whose graveyard exiles.
func _graveyard_becomes_exile(inst: CardInstance) -> bool:
	return inst != null and not inst.is_token and not inst.is_copy \
		and players[inst.owner_id].graveyard_becomes_exile


## THE ONE DOOR INTO A GRAVEYARD for a card already out of every zone
## array: its owner's graveyard, or exile when [method
## _graveyard_becomes_exile] says so. The caller journaled the move with
## [method _rec_move] (toward the graveyard); the exile array is recorded
## here. Returns true when the card is in the graveyard — and then it has
## been announced ([method _announce_graveyard_arrival], Pack 10 E4: the
## card's zone is still the one it left as it comes through this door;
## [param from_controller] names who held it there when the caller has
## already rewritten its controller — [method change_owner]).
func _land_in_graveyard(inst: CardInstance, from_controller := -1) -> bool:
	var home := players[inst.owner_id]
	var from_zone := inst.zone
	if from_controller < 0:
		from_controller = inst.controller_id
	var spell_exiled := inst.graveyard_exile_spell   # Bösium Strip's cast
	if spell_exiled:
		_rec(inst, &"graveyard_exile_spell")
		inst.graveyard_exile_spell = false
	if spell_exiled or _graveyard_becomes_exile(inst):
		_rec(home, &"exile")
		_rec(inst, &"face_down")
		_enter_exile(inst)
		inst.face_down = false
		home.exile.append(inst)
		log_line("%s is exiled instead of being put into a graveyard" % inst.data.card_name, inst)
		return false
	_enter_graveyard(inst)
	home.graveyard.append(inst)
	_announce_graveyard_arrival(inst, from_zone, from_controller)
	return true


## Pack 10 E4 — "WHEN/WHENEVER A CARD IS PUT INTO A GRAVEYARD FROM
## ANYWHERE" (CR 603.6a): announce that the CARD [param inst] has just
## landed in its owner's graveyard, out of [param from_zone] where
## [param from_controller] controlled it — one
## [constant Mtg.EventType.CARD_PUT_INTO_GRAVEYARD] per card, from
## [method _land_in_graveyard] (every door but the battlefield's) and
## [method _move_to_graveyard] (the battlefield's). A token or a spell
## copy is not a card (CR 111.7/111.8) and a card a replacement exiled
## never got here (CR 614.1). GATED: every resolving spell passes this
## door, so the event is built only when something can hear it — a
## battlefield trigger, a delayed one, or the moved card's own graveyard
## trigger ([method _graveyard_arrival_heard]). The UI's
## [signal event_occurred] therefore carries unheard arrivals no more
## than unheard mana activations (Mtg.EventType.ABILITY_ACTIVATED).
func _announce_graveyard_arrival(inst: CardInstance, from_zone: int,
		from_controller: int) -> void:
	if inst == null or inst.is_token or inst.is_copy or inst.zone != Mtg.Zone.GRAVEYARD:
		return
	if not _graveyard_arrival_heard(inst):
		return
	dispatch_event(Mtg.EventType.CARD_PUT_INTO_GRAVEYARD, {"instance": inst,
		"owner": inst.owner_id, "from_zone": from_zone,
		"from_controller": from_controller, "graveyard_entry": inst.graveyard_entry})


## Could anything hear [param inst] arrive in a graveyard? A battlefield
## listener (the trigger index), a delayed trigger, or one of the card's
## OWN graveyard triggers (Serra Avatar) — the only graveyard listener the
## event is offered to ([method dispatch_event]).
func _graveyard_arrival_heard(inst: CardInstance) -> bool:
	var type := Mtg.EventType.CARD_PUT_INTO_GRAVEYARD
	if has_trigger_listener(type) or _delayed_listens(type):
		return true
	for trig in inst.data.graveyard_triggers:
		if trig.listens(type):
			return true
	return false


func _enter_exile(inst: CardInstance) -> void:
	_rec(inst, &"zone")
	_rec(inst, &"exile_entry")
	_rec(inst, &"exile_visible_to")
	_rec(inst, &"exile_playable_by")
	_rec(inst, &"exile_play_until_upkeep_of")
	inst.zone = Mtg.Zone.EXILE
	inst.exile_entry += 1
	inst.exile_visible_to = -1
	inst.exile_playable_by = -1
	inst.exile_play_until_upkeep_of = -1


## A library search can select arbitrary cards, not only its top. This
## helper does not grant permission to inspect the library; its caller's
## resolving search supplies that permission and performs the final shuffle.
func exile_library_card(inst: CardInstance) -> void:
	if inst == null or inst.zone != Mtg.Zone.LIBRARY or not players[inst.owner_id].library.has(inst): return
	_rec_move(inst, inst.owner_id, Mtg.Zone.EXILE)
	_rec(inst, &"face_down")
	_library_top_moved(players[inst.owner_id], inst)
	players[inst.owner_id].library.erase(inst)
	_enter_exile(inst)
	inst.face_down = false
	players[inst.owner_id].exile.append(inst)
	log_line("%s is exiled from the library" % inst.data.card_name)
	_emit_state()


func library_card_to_hand(inst: CardInstance) -> void:
	if inst == null or inst.zone != Mtg.Zone.LIBRARY or not players[inst.owner_id].library.has(inst): return
	_rec_move(inst, inst.owner_id, Mtg.Zone.HAND)
	_library_top_moved(players[inst.owner_id], inst)
	players[inst.owner_id].library.erase(inst)
	inst.zone = Mtg.Zone.HAND
	players[inst.owner_id].hand.append(inst)
	_emit_state()


## Whippoorwill's three clauses: two this-turn restrictions, and a delayed
## exile AFTER death (CR 603.7), never an exile replacement. Inspired by
## Forge's Whippoorwill decomposition at b09a3d3f (see Provenance.md).
func mark_unpreventable_death(inst: CardInstance, source: CardInstance,
		controller: int) -> void:
	if inst == null or inst.zone != Mtg.Zone.BATTLEFIELD:
		return
	_rec(inst, &"regeneration_banned_this_turn")
	_rec(inst, &"damage_unpreventable_this_turn")
	inst.regeneration_banned_this_turn = true
	inst.damage_unpreventable_this_turn = true
	var entry := schedule_delayed_trigger(TriggeredAbility.new(
		Mtg.EventType.DIES, _exile_after_death,
		"When the marked creature dies this turn, exile it.",
		_marked_creature_died.bind(inst.id, inst.layer_timestamp, turn_number)),
		controller, source)
	entry["expires_turn"] = turn_number
	log_line("%s is marked by %s" % [inst.data.card_name, source.data.card_name])


static func _marked_creature_died(game: MtgGame, _source: CardInstance,
		event: GameEvent, instance_id: int, timestamp: int, turn: int) -> bool:
	var dead: CardInstance = event.data.get("instance")
	return game.turn_number == turn and dead != null and dead.id == instance_id \
		and dead.layer_timestamp == timestamp


static func _exile_after_death(game: MtgGame, _source: CardInstance,
		event: GameEvent) -> void:
	var dead: CardInstance = event.data.get("instance")
	if dead != null and dead.zone == Mtg.Zone.GRAVEYARD \
			and dead.graveyard_entry == int(event.data.get("graveyard_entry", -1)):
		game.exile_from_graveyard(dead)


## "... unless they pay {1} before that draw step" (Nafs Asp): the entry
## may be SETTLED — paid off and dropped — by [param pid] before it
## triggers, any time they have priority. The card sets `settle_cost`
## and `settle_by` on the entry [method schedule_delayed_trigger]
## returned. The payment goes through [method try_pay] (floating mana
## first, then auto-tapped mana sources — every source, not only lands,
## since 2026-09-11).
func settle_delayed_trigger(pid: int, entry_id: int) -> String:
	var refusal := _act_precheck(pid)
	if refusal != "":
		return refusal
	if priority_player != pid:
		return "you don't have priority"
	var at := _delayed_index(entry_id)
	if at < 0:
		return "no such pending effect"
	var entry: Dictionary = delayed_triggers[at]
	if entry.get("settle_cost") == null:
		return "%s can't be paid off" % entry["desc"]
	if int(entry.get("settle_by", -1)) != pid:
		return "that is not yours to pay off"
	var cost: ManaCost = entry["settle_cost"]
	if not can_afford_cost(pid, cost):
		return "not enough mana to pay %s" % str(cost)
	# OFF THE QUEUE BEFORE THE PAYMENT: paying taps sources and announces
	# the state (try_pay -> _emit_state), and a synchronous state_changed
	# listener may move the game on in between — the local duel screen's
	# automatic pass did, into the upkeep where this very entry triggers
	# (Sabertooth Cobra), and the index read above then pointed past the
	# queue. Settled first, it can't fire mid-payment; a payment that fails
	# after all puts it back where it was.
	_rec(self, &"delayed_triggers")
	delayed_triggers.remove_at(at)
	if not try_pay(pid, cost):
		_rec(self, &"delayed_triggers")
		delayed_triggers.insert(mini(at, delayed_triggers.size()), entry)
		return "not enough mana to pay %s" % str(cost)
	log_line("%s pays %s: %s" % [players[pid].player_name, str(cost), entry["desc"]])
	# Paying it off is an ACTION (CR 117.3c, 117.4): the payer keeps
	# priority and the passes before it no longer count as "in succession"
	# (Pack 9 bug pass h3-6) — as the licid end and the Curse's ignore do.
	_resume_priority(pid)
	return ""


## The delayed-trigger entries [param pid] may pay off right now — what a
## UI would offer as buttons. See [method settle_delayed_trigger].
func settleable_delayed_triggers(pid: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry in delayed_triggers:
		if entry.get("settle_cost") != null and int(entry.get("settle_by", -1)) == pid:
			out.append(entry)
	return out


## Drop a delayed trigger that has nothing left to do — a REPEATING one
## whose duration is "the rest of the game" but whose work is spent
## (Cyclopean Tomb with every mired land reverted). Safe to call from
## the entry's own resolution.
func retire_delayed_trigger(entry_id: int) -> void:
	var at := _delayed_index(entry_id)
	if at < 0:
		return
	_rec(self, &"delayed_triggers")
	delayed_triggers.remove_at(at)


func _delayed_index(entry_id: int) -> int:
	for i in delayed_triggers.size():
		if int(delayed_triggers[i]["id"]) == entry_id:
			return i
	return -1


func _delayed_listens(type: int) -> bool:
	for entry in delayed_triggers:
		if (entry["trigger"] as TriggeredAbility).listens(type):
			return true
	return false


## Put every delayed trigger [param pid] controls that [param event]
## fires on the stack — the once-only ones leaving the queue as they go
## (CR 603.7c). Called by [method dispatch_event] in that player's APNAP
## slot, after their permanents' triggers.
func _dispatch_delayed(pid: int, event: GameEvent) -> void:
	var due: Array[Dictionary] = []
	for entry in delayed_triggers:
		if int(entry["controller"]) != pid:
			continue
		var trig: TriggeredAbility = entry["trigger"]
		if trig.matches(self, entry["source"], event):
			due.append(entry)
	for entry in due:
		if not bool(entry.get("repeats", false)):
			var at := _delayed_index(int(entry["id"]))
			if at >= 0:
				_rec(self, &"delayed_triggers")
				delayed_triggers.remove_at(at)
		var source: CardInstance = entry["source"]
		var triggered: TriggeredAbility = entry["trigger"]
		if triggered.is_mana_trigger:
			# A delayed mana trigger still resolves immediately (High Tide).
			triggered.on_resolve.call(self, source, event)
			continue
		var item := StackItem.new()
		item.kind = Mtg.StackKind.TRIGGER
		item.card = source
		item.controller = pid
		item.trigger = entry["trigger"]
		item.event = event
		item.delayed = entry
		item.description = "%s — %s" % [
			source.data.card_name if source != null else "Delayed trigger",
			(entry["trigger"] as TriggeredAbility).text]
		_push_trigger(item)


## "Target spell or permanent becomes <colour>." — an INDEFINITE colour
## change (CR 613 layer 5): the Laces, Alchor's Tomb, Aisling Leprechaun.
## [param color_mask] is an Mtg.ManaColor bitmask (0 = colourless). Works
## on a card on the STACK too, and the change rides along when that spell
## resolves into a permanent, exactly as printed.
func set_color(inst: CardInstance, color_mask: int) -> void:
	# A spell on the stack may be painted; a phased-out permanent may not
	# (CR 702.26e).
	if inst == null or inst.phased_out:
		return
	_rec(inst, &"color_override")
	_rec(inst, &"color_override_ts")
	inst.color_override = color_mask
	# Stamped, so layer 5 orders it against the other colour effects
	# (CR 613.7; the bug campaign c12, h3-5: a Chaoslace cast after a
	# Touch of Darkness lost to it).
	inst.color_override_ts = continuous.next_timestamp()
	inst.cur_colors = color_mask
	var names := PackedStringArray()
	for c in Mtg.WUBRG:
		if (color_mask & c) != 0:
			names.append(Mtg.COLOR_NAMES[c])
	log_line("%s becomes %s" % [inst.data.card_name,
		"colorless" if names.is_empty() else " and ".join(names).to_lower()])
	recalculate()
	check_state_based_actions()
	_emit_state()


## TEXT-CHANGING effects (CR 613 layer 3, indefinite): Magical Hack's
## "replace all instances of one basic land type with another", Sleight of
## Mind's colour words, Quarum Trench Gnomes' mana. [param kind] is one of
## "land_type", "color_word", "mana_color"; see CardInstance.text_changes
## for what each one reaches. [param until_eot] (Pack 9 E8 — Whim of
## Volrath's "until end of turn"): the change ends at cleanup with the
## turn's other effects (CR 514.2, 612); off = indefinite, as before.
func change_text(inst: CardInstance, kind: String, from_value: Variant,
		to_value: Variant, until_eot := false) -> void:
	if inst == null:
		return
	_rec(inst, &"text_changes")
	var change := {"kind": kind, "from": from_value, "to": to_value}
	if until_eot:
		# The duration is kept BESIDE the change (_eot_text_changes), so
		# the entry keeps the three-key shape SGManalink validates.
		_rec(self, &"_eot_text_changes")
		_eot_text_changes.append({"id": inst.id, "stamp": inst.layer_timestamp,
			"index": inst.text_changes.size(), "change": change.duplicate()})
	inst.text_changes.append(change)
	log_line("%s's text changes: %s becomes %s%s" % [
		inst.data.card_name, str(from_value), str(to_value),
		" until end of turn" if until_eot else ""])
	recalculate()
	check_state_based_actions()
	_emit_state()


## Flip a coin (CR 705). True = the flipping player WON the flip. Uses
## game.rng, so a seeded game reproduces every flip exactly.
func flip_coin(pid: int) -> bool:
	var won := (rng.randi() % 2) == 0
	log_line("%s flips a coin: %s" % [
		players[pid].player_name, "wins the flip" if won else "loses the flip"])
	return won


## Remove [param inst] from combat (Mijae Djinn's failed flip, Ydwen
## Efreet's, Disharmony). It stops attacking or blocking; anything it was
## blocking alone becomes unblocked, which is what the printed cards say.
## [param unblock_solo_attackers]: the printed exception to CR 509.1h —
## "creatures it was blocking that had become blocked by ONLY that creature
## this combat become unblocked" (False Orders). Without it, the creatures
## it was blocking stay blocked and simply have nothing blocking them, which
## is the default rule.
func remove_from_combat(inst: CardInstance, unblock_solo_attackers := false) -> void:
	if undo_log != null:
		undo_log.record_object(combat)   # every collection may lose it
	var was_blocking: Array[int] = combat.attackers_blocked_by(inst.id)
	# CombatState.forget drops it as attacker, band member, blocked flag and
	# blocker. Whatever it was blocking STAYS blocked (509.1h) unless the
	# card below says otherwise.
	combat.forget(inst.id)
	# A BAND it was blocking (CR 702.22h) had become blocked by it as a
	# whole, so the whole band goes free only when nothing ELSE blocked the
	# band this combat (campaign fix-engine w3-1: every member is marked
	# blocked now). "Had become blocked by ONLY that creature THIS COMBAT"
	# asks who blocked, not who is left (bug hunt 2026-10-21, handover):
	# until then an attacker blocked by two, its first blocker dead or
	# removed already, went free when False Orders took the second.
	if unblock_solo_attackers:
		var freed_bands: Array = []
		for attacker_id in was_blocking:
			var band: Array = combat.band_of(attacker_id)
			if freed_bands.has(band) or not combat.attackers.has(attacker_id):
				continue
			if not combat.blockers_of_band(band).is_empty() \
					or _blocked_by_another_this_combat(band, inst):
				continue
			freed_bands.append(band)
			for member_id in band:
				combat.blocked_attackers.erase(int(member_id))
				var freed := find_instance(int(member_id))
				if freed != null:
					log_line("%s is unblocked" % freed.data.card_name)
	recalculate()


## Did a creature other than [param blocker] block any member of
## [param band] THIS combat — still blocking, dead, bounced or removed
## from combat since? Read off the turn's block pairs
## ([member combat_pair_history]), each kept with the blocker's timestamp,
## and held to this combat by the participants it recorded
## ([member CombatState.participant_stamps]).
func _blocked_by_another_this_combat(band: Array, blocker: CardInstance) -> bool:
	for pair in combat_pair_history:
		if int(pair.blocker) == blocker.id or not band.has(int(pair.attacker)):
			continue
		var member := find_instance(int(pair.attacker))
		if member == null or member.layer_timestamp != int(pair.attacker_stamp):
			continue
		if int(combat.participant_stamps.get(int(pair.blocker), -1)) == int(pair.blocker_stamp):
			return true
	return false


## Re-assign an existing blocker to a different attacker mid-combat (False
## Orders, Sorrow's Path). No legality check — the callers do their own,
## because the printed cards override the normal restrictions.
func set_block(blocker: CardInstance, attacker: CardInstance) -> void:
	if blocker == null or attacker == null:
		return
	var previously_blocking := combat.blocks.has(blocker.id)
	var previously_blocked := combat.was_blocked(combat.band_of(attacker.id))
	var previous_targets := combat.attackers_blocked_by(blocker.id)
	if undo_log != null:
		undo_log.record_object(combat)
		_rec(blocker, &"blocked_this_turn")
		_rec(blocker, &"blocked_ids_this_turn")
	combat.blocks[blocker.id] = attacker.id
	# RE-POINTED, not added to: *"that creature is now blocking"* is one
	# block, so a creature that was blocking several (CR 509.1b) is left
	# blocking only the one it was pointed at.
	combat.extra_blocks.erase(blocker.id)
	combat.blocked_attackers[attacker.id] = true
	blocker.blocked_this_turn = true
	blocker.blocked_ids_this_turn[attacker.id] = attacker.controller_id
	for id in combat.band_of(attacker.id):
		var body := find_instance(int(id))
		if body == null: continue
		if not previous_targets.has(id): dispatch_event(Mtg.EventType.BLOCKED, {"attacker": body, "blocker": blocker})
		else: record_combat_pair(body, blocker)
	if not previously_blocking:
		dispatch_event(Mtg.EventType.BECOMES_BLOCKER, {"instance": blocker, "controller": blocker.controller_id})
	if not previously_blocked:
		for id in combat.band_of(attacker.id):
			var body := find_instance(int(id))
			if body != null: dispatch_event(Mtg.EventType.BECOMES_BLOCKED, {"instance": body, "controller": body.controller_id})
	log_line("%s now blocks %s" % [blocker.data.card_name, attacker.data.card_name])
	recalculate()


## "Target creature BECOMES BLOCKED" — by an EFFECT, with no creature
## blocking it (Dazzling Beauty, Choking Vines; [MakeBlockedEffect]).
## CR 509.1h: an attacking creature stays unblocked "until ... an effect
## says that it becomes blocked", and stays blocked from then on — so the
## damage step treats it exactly like an attacker whose blockers have all
## gone: no combat damage, unless it has TRAMPLE, which then assigns all
## of it to the player (CR 702.19e; [method _collect_damage_requests] reads
## [method CombatState.was_blocked]). "Can't be blocked" restricts the
## DECLARATION (CR 509.1b), not this. A member of an attacking band takes
## the whole band with it (CR 702.22i).
##
## Triggers: BECOMES_BLOCKED for every creature that was unblocked
## (CR 509.3c) — and nothing on BLOCKED, because no creature blocked it
## (CR 509.3d: flanking and "becomes blocked by a creature" stay silent).
## "Attacks and isn't blocked" has already triggered as blockers were
## declared and is not undone (CR 509.3g).
##
## Returns false, having changed nothing, when [param attacker] is not an
## attacking creature on the battlefield or is already blocked.
func make_blocked(attacker: CardInstance) -> bool:
	if not is_present(attacker) or not combat.attackers.has(attacker.id):
		return false
	var band: Array = combat.band_of(attacker.id)
	if combat.was_blocked(band):
		return false
	_rec(combat, &"blocked_attackers")
	for id in band:
		combat.blocked_attackers[int(id)] = true
	log_line("%s becomes blocked" % attacker.data.card_name, attacker, "block",
		attacker.controller_id)
	for id in band:
		var body := find_instance(int(id))
		if body != null:
			dispatch_event(Mtg.EventType.BECOMES_BLOCKED,
				{"instance": body, "controller": body.controller_id})
	recalculate()
	return true


## Record without redispatching a "blocks" trigger. General Jarkeld changes
## the pair, not whether a creature became a blocker. Integer-only history
## also works after tokens disappear and never retains departed objects.
func record_combat_pair(attacker: CardInstance, blocker: CardInstance) -> void:
	_rec(combat, &"participant_stamps")
	combat.participant_stamps[attacker.id] = attacker.layer_timestamp
	combat.participant_stamps[blocker.id] = blocker.layer_timestamp
	var pair := {"attacker": attacker.id, "attacker_stamp": attacker.layer_timestamp,
		"attacker_colors": attacker.cur_colors, "blocker_colors": blocker.cur_colors,
		"blocker": blocker.id, "blocker_stamp": blocker.layer_timestamp}
	if combat_pair_history.has(pair): return
	_rec(self, &"combat_pair_history")
	combat_pair_history.append(pair)


func combat_opponents_this_turn(id: int, stamp: int) -> Dictionary:
	var result := {}
	for pair in combat_pair_history:
		if int(pair.attacker) == id and int(pair.attacker_stamp) == stamp:
			result[int(pair.blocker)] = int(pair.blocker_stamp)
		elif int(pair.blocker) == id and int(pair.blocker_stamp) == stamp:
			result[int(pair.attacker)] = int(pair.attacker_stamp)
	return result


## "Gain control of that creature until end of turn" (Disharmony). The
## permanent goes home at cleanup, even if the effect's source is gone.
func gain_control_until_eot(inst: CardInstance, pid: int) -> void:
	CONTROL_LAYERS.add(self, inst, pid, "eot")
	recalculate()


## Move control of a battlefield permanent to [param new_pid] (Control
## Magic). The permanent changes battlefield lists, keeps its timestamp,
## and picks up "summoning sickness" for its new controller (it hasn't
## been under their control since their turn began, CR 302.6).
func change_control(inst: CardInstance, new_pid: int) -> void:
	CONTROL_LAYERS.add(self, inst, new_pid)
	recalculate()


## ECHO'S INTERVENING IF (CR 702.30a, Pack 10 E1): did [param inst] come
## under its current controller's control since the beginning of that
## player's last upkeep? Asked as the upkeep begins and again as the echo
## trigger resolves (CR 603.4), after [member MtgPlayer.upkeeps_begun] has
## counted the upkeep under way — so "your last upkeep" is the one before
## it, and a permanent that arrived during it (or since) is due. The mark
## is written by the only two doors a permanent comes under a player's
## control through ([method _put_on_battlefield], [method _set_controller]);
## phasing passes through neither (CR 702.26d). See [EchoAbility].
func came_under_control_since_last_upkeep(inst: CardInstance) -> bool:
	if inst == null or inst.control_upkeep_mark < 0 \
			or inst.controller_id < 0 or inst.controller_id >= players.size():
		return false
	return inst.control_upkeep_mark >= players[inst.controller_id].upkeeps_begun - 1


## Physical move used only after evaluating all active control effects.
func _set_controller(inst: CardInstance, new_pid: int) -> void:
	# A phased-out permanent never changes control (CR 702.26d) — moving it
	# would also append it to a battlefield array while it is parked.
	if not is_present(inst) or inst.controller_id == new_pid:
		return
	# "Other players can't gain control of them" (Guardian Beast). Every
	# control change in the engine comes through here, so one gate covers
	# the leashes, the until-EOT borrows and the CR 701.10 exchange.
	if inst.cur_cant_change_control:
		log_line("%s can't change controllers" % inst.data.card_name)
		return
	if undo_log != null:
		_rec(players[inst.controller_id], &"battlefield")
		_rec(players[new_pid], &"battlefield")
		_rec(inst, &"controller_id")
		_rec(inst, &"summoning_sick")
		undo_log.record_object(combat)
	var previous := inst.controller_id
	players[previous].battlefield.erase(inst)
	_rec(inst, &"control_sequence")
	inst.control_sequence += 1
	inst.controller_id = new_pid
	players[new_pid].battlefield.append(inst)
	inst.summoning_sick = true
	# Echo's clock (CR 702.30a, Pack 10 E1): it came under the new
	# controller's control now, whoever had it before.
	_rec(inst, &"control_upkeep_mark")
	inst.control_upkeep_mark = players[new_pid].upkeeps_begun
	# CR 506.4: a permanent is removed from combat when its controller
	# changes — otherwise a stolen attacker keeps swinging at its new
	# controller, and a stolen blocker keeps fighting for the thief.
	if combat.attackers.has(inst.id) or combat.blocks.has(inst.id):
		# CombatState.forget does all five collections, the one-to-many
		# block map included — spelling four of them out here is how a
		# sixth would get missed.
		combat.forget(inst.id)
	log_line("%s gains control of %s" % [
		players[new_pid].player_name, inst.data.card_name])
	dispatch_event(Mtg.EventType.CONTROL_CHANGED,
		{"instance": inst, "from_controller": previous, "to_controller": new_pid})


## EXCHANGE control of two battlefield permanents (CR 701.10) — Juxtapose,
## Gauntlets of Chaos and Power Struggle are the pool's three.
##
## This is one helper rather than two [method change_control] calls because
## CR 701.10c makes the exchange ALL-OR-NOTHING: it happens only if both
## permanents are still on the battlefield and each is controlled by a
## different player. Swapping by hand invites the half-trade — the first
## permanent changes seats, the second turns out to be gone, and somebody
## is a permanent up. The pair is also swapped inside a
## [method begin_simultaneous] bracket so an Aura that loses its host, or a
## legend rule the trade triggers, is judged on the finished board rather
## than on the half-done one.
##
## Returns true when the exchange actually happened.
func exchange_control(a: CardInstance, b: CardInstance) -> bool:
	if a == null or b == null or a == b:
		return false
	if not is_present(a) or not is_present(b):   # CR 701.10c, 702.26b
		return false
	var pa := a.controller_id
	var pb := b.controller_id
	if pa == pb:
		return false
	# A permanent nobody else may gain control of (Guardian Beast) stops the
	# WHOLE exchange, not just its own half — otherwise the ban would hand
	# the other permanent over for nothing.
	if a.cur_cant_change_control or b.cur_cant_change_control:
		log_line("%s and %s can't exchange controllers" % [
			a.data.card_name, b.data.card_name])
		return false
	begin_simultaneous()
	change_control(a, pb)
	change_control(b, pa)
	end_simultaneous()
	log_line("%s and %s exchange controllers" % [
		a.data.card_name, b.data.card_name])
	return true


## Reanimate a creature card from a graveyard onto the battlefield under
## [param controller] (Animate Dead's engine half). [param counters]
## ({kind: count}) are put on it AS it enters (see [method
## _put_on_battlefield]): Sand Golem's "with a +1/+1 counter on it".
func reanimate(inst: CardInstance, controller: int, tapped := false,
		counters: Dictionary = {}) -> void:
	if inst.zone != Mtg.Zone.GRAVEYARD:
		return
	_rec_move(inst, controller, Mtg.Zone.BATTLEFIELD)
	players[inst.owner_id].graveyard.erase(inst)
	var riders := PackedStringArray()
	for kind in counters:
		riders.append("%d %s counter(s)" % [int(counters[kind]), kind])
	log_line("%s returns from the graveyard under %s's control%s" % [
		inst.data.card_name, players[controller].player_name,
		"" if riders.is_empty() else " with " + ", ".join(riders)])
	_put_on_battlefield(inst, controller, null, tapped, counters)


func _exile_departure_instead(inst: CardInstance) -> bool:
	if inst.zone != Mtg.Zone.BATTLEFIELD or not inst.cur_exile_on_leaving: return false
	log_line("%s is exiled instead of leaving for another zone" % inst.data.card_name)
	exile_permanent(inst)
	return true


func aura_can_enchant(aura: CardInstance, host: CardInstance) -> bool:
	if host == null: return false
	if aura_barred_by_another(aura, host): return false
	if aura.data.aura_graveyard_entry:
		if not aura.memory.get("raised", false):
			return host.zone == Mtg.Zone.GRAVEYARD and host.graveyard_entry == int(aura.memory.get("grave_entry", host.graveyard_entry))
		return host.zone == Mtg.Zone.BATTLEFIELD and host.is_creature() and host.id == int(aura.memory.get("raised_id", -1)) and host.layer_timestamp == int(aura.memory.get("raised_stamp", -1))
	var spec: TargetSpec = aura.data.aura_target
	if spec == null:
		return true
	if not spec.can_attach_to(self, host):
		return false
	# CR 303.4d/704.5m: an enchant restriction stated relative to the Aura's
	# controller ("enchant creature you control", "… an opponent controls")
	# is re-checked as a state-based action, so a control change of either
	# object can make the Aura fall off.
	return not spec.source_filter.is_valid() or spec.source_filter.call(self, aura, host)


## Does an Aura on [param host] that says it "can't be enchanted by other
## Auras" (Consecrate Land, Anti-Magic Aura —
## [member CardInstance.cur_other_auras_barred_by]) bar [param aura]? Every
## Aura but the one saying it; two such Auras bar each other. An attached
## Aura so barred is illegal (CR 303.4d) and the state-based check puts it
## into its owner's graveyard (CR 704.5m) — Animate Dead too, whose own
## enchant restriction that check otherwise skips (bug hunt 2026-10-21).
func aura_barred_by_another(aura: CardInstance, host: CardInstance) -> bool:
	if host == null or aura == null or host.zone != Mtg.Zone.BATTLEFIELD:
		return false
	for id in host.cur_other_auras_barred_by:
		if id != aura.id:
			return true
	return false


## Put [param count] counters of [param kind] on a permanent ("+1/+1",
## "-1/-1", ...). Characteristics recompute; -1/-1 deaths fall out of the
## toughness state-based action. A [param count] of 0 or less puts nothing
## (campaign 2026-10-12 b3-7): taking counters off is [method
## remove_counters], which never leaves a counter "at 0" and announces it.
func add_counters(inst: CardInstance, kind: String, count := 1) -> void:
	if not is_present(inst) or count <= 0:   # CR 702.26b
		return
	# "Can't have more than seven dream counters on it" (Rasputin): every
	# way counters arrive honours the cap — a Tawnos's Coffin release too
	# (campaign 2026-12-01). The surplus is simply not put.
	var most := counter_cap(inst, kind)
	if most >= 0:
		count = mini(count, most - int(inst.counters.get(kind, 0)))
		if count <= 0:
			return
	_rec(inst, &"counters")
	inst.counters[kind] = int(inst.counters.get(kind, 0)) + count
	log_line("%s gets %d %s counter(s) (now %d)" % [
		inst.data.card_name, count, kind, inst.counters[kind]])
	recalculate()
	check_state_based_actions()


## The most [param kind] counters [param inst] may have
## ([member CardData.counter_caps]), or -1 for no limit. The cap is the
## permanent's own ability: a face-down one or one that lost its
## abilities has none (CR 708.2, 613).
func counter_cap(inst: CardInstance, kind: String) -> int:
	if inst == null or inst.data.counter_caps.is_empty() or inst.face_down \
			or inst.cur_abilities_silenced:
		return -1
	return int(inst.data.counter_caps.get(kind, -1))


## Take [param count] counters of [param kind] off a permanent — all of
## them when it carries fewer (Cyclopean Tomb's reversion). Journaled,
## so a resolution may strip a permanent that is neither its source nor
## its target. Characteristics recompute.
func remove_counters(inst: CardInstance, kind: String, count := 1) -> void:
	if not is_present(inst):   # CR 702.26b
		return
	var had := int(inst.counters.get(kind, 0))
	if had <= 0 or count <= 0:
		return
	_rec(inst, &"counters")
	var left := had - count
	if left > 0:
		inst.counters[kind] = left
	else:
		inst.counters.erase(kind)
	log_line("%s loses %d %s counter(s) (now %d)" % [
		inst.data.card_name, mini(count, had), kind, maxi(left, 0)])
	_counter_removal_event(inst, kind, mini(count, had))
	recalculate()
	check_state_based_actions()


## Cost/replacement callers must not run an SBA halfway through payment.
## Emit the same removal fact after their own journaled mutation, leaving
## recalculation, stack freezing and SBA timing with the enclosing action.
func _counter_removal_event(inst: CardInstance, kind: String, removed: int) -> void:
	if removed > 0:
		dispatch_event(Mtg.EventType.COUNTERS_REMOVED, {"instance": inst,
			"kind": kind, "removed": removed, "remaining": int(inst.counters.get(kind, 0))})


## Shuffle [param pid]'s GRAVEYARD into their library (Feldon's Cane).
## The graveyard empties; the library is reshuffled with game.rng.
func shuffle_graveyard_into_library(pid: int) -> void:
	var p := players[pid]
	if undo_log != null:
		_rec(p, &"graveyard")
		_rec(p, &"library")
		for inst in p.graveyard:
			_rec(inst, &"zone")
	for inst in p.graveyard:
		inst.zone = Mtg.Zone.LIBRARY
		p.library.append(inst)
	p.graveyard.clear()
	_shuffle(p.library)
	log_line("%s shuffles their graveyard into their library" % p.player_name)
	_emit_state()


## Shuffle [param pid]'s hand into their library (Winds of Change — the
## graveyard stays put, unlike Timetwister's full reset).
func shuffle_hand_into_library(pid: int) -> void:
	var p := players[pid]
	if undo_log != null:
		_rec(p, &"hand")
		_rec(p, &"library")
		for inst in p.hand:
			_rec(inst, &"zone")
	for inst in p.hand:
		inst.zone = Mtg.Zone.LIBRARY
		p.library.append(inst)
	p.hand.clear()
	_shuffle(p.library)
	log_line("%s shuffles their hand into their library" % p.player_name)
	_emit_state()


## Shuffle [param pid]'s library where it stands (Natural Selection's "you
## may have that player shuffle"). Journaled; uses [member rng].
func shuffle_library(pid: int) -> void:
	var p := players[pid]
	_rec(p, &"library")
	_shuffle(p.library)
	log_line("%s shuffles their library" % p.player_name)
	_emit_state()


## Move a selected library card without visiting another zone or exposing
## its name. Only resolving legal search/look effects call this helper.
func move_library_card_to_top(inst: CardInstance) -> void:
	if inst == null or inst.zone != Mtg.Zone.LIBRARY: return
	var p := players[inst.owner_id]
	if not p.library.has(inst): return
	_rec(p, &"library")
	if p.library.back() != inst:
		_library_top_moved(p)
	p.library.erase(inst)
	p.library.append(inst)
	_emit_state()


## Reorder the looked-at top cards ("put them back in any order"). Every
## card in [param ordered] must already be one of the top
## [code]ordered.size()[/code] cards, or nothing moves. [param ordered][0]
## ends on top (Natural Selection's ordering). Journaled.
func reorder_top_of_library(pid: int, ordered: Array[CardInstance]) -> void:
	var p := players[pid]
	var n := ordered.size()
	if n == 0 or n > p.library.size():
		return
	var floor_index := p.library.size() - n
	for inst in ordered:
		if p.library.find(inst) < floor_index:
			return
	_rec(p, &"library")
	if p.library.back() != ordered[0]:
		_library_top_moved(p)   # another card on top: the old one did not remain there
	for inst in ordered:
		p.library.erase(inst)
	for i in range(n - 1, -1, -1):
		p.library.append(ordered[i])
	_emit_state()


## State-based actions (CR 704): checked after every mutation, looped until
## nothing more applies. v0.1 checks: player at 0 or less life loses;
## lethal-damage / zero-toughness creatures die; orphaned auras fall off.
## CR 704.3: state-based actions are checked when a player WOULD receive
## priority — NEVER in the middle of one effect. An effect that hits several
## things AT ONCE (a sweeper's "each creature and each player", a combat
## damage wave) brackets itself with this pair, so nothing is swept until
## all of it has landed. That is what makes two lethal blows SIMULTANEOUS,
## and simultaneous lethal blows to both seats are a draw (CR 104.4b).
##
## Nests: only the outermost [method end_simultaneous] sweeps.
func begin_simultaneous() -> void:
	if _defer_depth == 0:
		_rec(self, &"_departure_batch")
		_departure_batch = _death_listener_snapshot()
		_begin_damage_event()   # the bracket's damage is ONE event (CR 615.8)
	_defer_depth += 1
	_defer_state_based_actions = true


## Close a [method begin_simultaneous] bracket and sweep if it was the last.
func end_simultaneous() -> void:
	_defer_depth = maxi(_defer_depth - 1, 0)
	if _defer_depth == 0:
		_flush_damage_received()   # one "is dealt damage" event per victim
		_flush_damage_dealt()   # one "deals damage" event per source (h3-8)
		_defer_state_based_actions = false
		_rec(self, &"_departure_batch")
		_departure_batch = []
		_run_due_death_watches()   # the bracket is complete (review 2026-11-21)
		check_state_based_actions()


## CR 704.5q's whole action, every permanent at once: "If a permanent has
## both a +1/+1 counter and a -1/-1 counter on it, N +1/+1 and N -1/-1
## counters are removed from it, where N is the smaller of the number of
## +1/+1 and -1/-1 counters on it." Only those two kinds — a +1/+0 or a
## -0/-1 counter is no part of it. Journaled; each removal is announced
## (COUNTERS_REMOVED) like any other. Returns whether anything was removed.
## The caller gates it on [method RulesOptions.counters_annihilate].
func _annihilate_counters() -> bool:
	var acted := false
	for inst in all_battlefield():
		if inst.counters.size() < 2:
			continue
		var pairs := mini(int(inst.counters.get("+1/+1", 0)),
			int(inst.counters.get("-1/-1", 0)))
		if pairs <= 0:
			continue
		_rec(inst, &"counters")
		for kind in ["+1/+1", "-1/-1"]:
			var left := int(inst.counters[kind]) - pairs
			if left > 0:
				inst.counters[kind] = left
			else:
				inst.counters.erase(kind)
		log_line("%s: %d +1/+1 and %d -1/-1 counter(s) cancel out" % [
			inst.data.card_name, pairs, pairs], inst)
		_counter_removal_event(inst, "+1/+1", pairs)
		_counter_removal_event(inst, "-1/-1", pairs)
		acted = true
	if acted:
		recalculate()
	return acted


func _death_listener_snapshot() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for i in all_battlefield():
		var triggers: Array[TriggeredAbility] = []
		for t in i.cur_triggered_abilities:
			# A silenced permanent keeps the triggers granted after the
			# silencer (CR 613.7) — only its printed ones are skipped, as the
			# dispatcher does ([method trigger_silenced]).
			if i.cur_abilities_silenced and trigger_silenced(i, t): continue
			if t.listens(Mtg.EventType.DIES) or t.listens(Mtg.EventType.LEAVES_BATTLEFIELD): triggers.append(t)
		if not triggers.is_empty(): rows.append({"source": i, "pid": i.controller_id, "stamp": i.layer_timestamp, "triggers": triggers})
	return rows


func check_state_based_actions() -> void:
	# _depart_hold: a batch of victims is still leaving (campaign 2026-10-12
	# b3-4) — its own close checks, on the settled board.
	if game_over or _defer_state_based_actions or _resolution_sba_hold > 0 \
			or _depart_hold > 0:
		return
	# A sweep is no part of the resolution before it (CR 704.3): "you
	# control that player while that spell is resolving" (Word of Command)
	# is over, so its questions go to their own seats ([member _sweeping],
	# [method PlayerCommand.current]; campaign 2026-12-01).
	_sweeping += 1
	_sweep_state_based_actions()
	_sweeping = maxi(_sweeping - 1, 0)


## How many state-based sweeps are running ([method
## check_state_based_actions]). While one is, no player is controlled by
## another ([method PlayerCommand.current]).
var _sweeping := 0


func _sweep_state_based_actions() -> void:
	var acted := true
	while acted:
		acted = false
		# THE LOSS CHECKS ARE COLLECTED, NOT ACTED ON ONE AT A TIME.
		# CR 704.4 performs every applicable state-based action
		# SIMULTANEOUSLY, and CR 104.4b: if all remaining players lose at
		# once, the game is a DRAW. An Earthquake for lethal to both seats
		# used to hand the win to whichever player this loop reached second.
		var losers: Array[int] = []
		var reasons := PackedStringArray()
		for p in players:
			if p.has_lost:
				continue
			# "You don't lose the game for having 0 or less life" (Lich).
			# Under the 1997 ruleset this check moves to the PHASE
			# boundary instead, so a player may drop below 0 and live by
			# regaining it in time (manual p.174) — see _check_lethal_life.
			if p.life <= 0 and not p.cant_lose_to_life \
					and not rules.life_checked_at_phase_end:
				losers.append(p.id)
				reasons.append("life total is 0 or less")
			# POISON (CR 704.5c): ten or more poison counters loses the game.
			elif p.poison >= 10:
				losers.append(p.id)
				reasons.append("ten poison counters")
			# CR 704.5b: drew from an empty library since the last check.
			elif _empty_library_draws.has(p.id):
				losers.append(p.id)
				reasons.append("drew from an empty library")
		if losers.size() >= players.size():
			draw_game("both duelists lost at the same time")
			return
		if losers.size() > 0:
			_lose(losers[0], reasons[0])
			return
		# CR 704.5q — MODERN rules only (RulesOptions.counters_annihilate;
		# the Fifth Edition rules of 1997 keep both kinds): +1/+1 and -1/-1
		# counters on one permanent are removed in pairs. A pair adds up to
		# no power and no toughness, so performing it ahead of the lethal
		# checks is the same as performing it with them (CR 704.4).
		if rules.counters_annihilate() and _annihilate_counters():
			acted = true
			continue
		# CR 506.4 (campaign 2026-10-12 b3-6): no longer a creature, no
		# longer in combat. Two emptiness tests outside combat.
		_drop_noncreatures_from_combat()
		# FAST PASS — the checks that apply to any permanent at all. This
		# whole method runs on every mutation AND every time a player would
		# get priority, so it stays two comparisons per permanent.
		var lethal: Array = []
		for inst in all_battlefield():
			if not inst.is_creature(): continue
			if inst.cur_toughness <= 0: lethal.append([inst, true])
			elif not inst.cur_indestructible and inst.damage >= inst.cur_toughness \
					and not (inst.cur_lethal_needs_single_source and lethal_damage_spared(inst)):
				lethal.append([inst, false])   # Ogre Enforcer: one source's share must be lethal
		if not lethal.is_empty():
			_rec(self, &"_departure_batch")
			_departure_batch = _death_listener_snapshot()
			# Decide the simultaneous set BEFORE an anthem or a death
			# listener leaves. Every member sees the same pre-event board —
			# and is READ on it as it leaves: the recalculation each death
			# would run is held until the whole set has gone (campaign
			# 2026-10-12 b3-4, [method depart_together]).
			_hold_departures()
			for row in lethal:
				var inst: CardInstance = row[0]
				if inst.zone != Mtg.Zone.BATTLEFIELD: continue
				if bool(row[1]):
					log_line("%s has toughness 0 and dies" % inst.data.card_name, inst)
					_move_to_graveyard(inst, true)
				else:
					log_line("%s has lethal damage" % inst.data.card_name, inst)
					destroy(inst, true)
			_release_departures()   # the board settles once
			_departure_batch = []
			acted = true
		if acted:
			continue
		# SLOW PASS — the printed clauses only a handful of cards carry.
		# _sba_watch (rebuilt with the battlefield cache) holds exactly the
		# permanents with one, so a board of lands and vanilla creatures
		# never enters this loop at all.
		for inst in _sba_watch:
			if inst.zone != Mtg.Zone.BATTLEFIELD:
				continue   # left the battlefield since the index was built
			# THE LEGEND RULE, 1997 flavor: while two or more LEGENDARY
			# permanents with the same name are on the battlefield, the
			# NEWEST one is buried (the era's "first in time, first in
			# right" rule — not the modern controller-chooses 704.5j).
			# Timestamp = position in _battlefield_order.
			# LIVE supertypes, and never a face-down permanent: it has no
			# name and no supertypes (CR 708.2; bug pass 2026-10-03 — a
			# masked second Sir Shandlar used to be buried by name).
			if (inst.cur_supertypes & Mtg.Supertype.LEGENDARY) != 0 and not inst.face_down:
				# THE MODERN LEGEND RULE instead when its switch is on
				# (RulesOptions.modern_legend_rule, off under every preset;
				# the owner's word of 2026-11-30): CR 704.5j, per controller,
				# each controller choosing, every name at once ([LegendRule]).
				if rules.modern_legend_rule:
					if LegendRule.apply(self):
						acted = true
						break
				else:
					var doomed := _newest_duplicate_legend(inst.data.card_name)
					if doomed != null:
						log_line("%s is buried — the legend rule (a %s already in play)" % [
							doomed.data.card_name, doomed.data.card_name])
						_move_to_graveyard(doomed, true)
						acted = true
						break
			# The three printed "sacrifice" clauses below are ABILITIES
			# (state triggers): a face-down permanent (CR 708.2) or one that
			# lost all its abilities obeys none of them (bug pass
			# 2026-10-03 — a masked Sea Serpent was sacrificed for want of
			# an Island).
			#
			# A RULES FORK (the owner's ruling of 2026-10-13,
			# RulesOptions.sacrifice_clauses_wait, off under every preset):
			# checked HERE, the 1997 printings' "Bury ... if at any time" —
			# no response — unless the player switched the modern state
			# trigger on, when [method _check_state_triggers] puts each
			# clause on the stack instead ([method _c2s_queue_clause_triggers]).
			# The three conditions are one predicate either way
			# ([method sacrifice_clause_holds]).
			var printed_clauses := not inst.cur_abilities_silenced \
				and not rules.sacrifice_clauses_wait
			# "When you control a Dwarf, sacrifice this" (Goblins of the
			# Flarg) — the mirror of the clause below.
			if printed_clauses and sacrifice_clause_holds(inst, SacrificeClause.SUBTYPE):
				log_line("%s is sacrificed — its controller has a %s" % [
					inst.data.card_name, inst.data.sacrifice_if_you_control_subtype.capitalize()])
				sacrifice_permanent(inst)
				acted = true
				break
			# "When you control no Islands, sacrifice this" (Sea Serpent,
			# Dandan, Merchant Ship). Printed as a state trigger; checked
			# here because a state-based check fires at exactly the same
			# moments and needs no stack.
			if printed_clauses and sacrifice_clause_holds(inst, SacrificeClause.NO_LAND):
				log_line("%s is sacrificed — its controller has no %s" % [
					inst.data.card_name, inst.data.sacrifice_if_no_land_type.capitalize()])
				sacrifice_permanent(inst)
				acted = true
				break
			# The general "When <condition>, sacrifice this permanent"
			# (Jihad). Same state-trigger-as-SBA treatment as the clause
			# above; the predicate lives on the card.
			if printed_clauses and sacrifice_clause_holds(inst, SacrificeClause.CONDITION):
				log_line("%s is sacrificed — its condition is no longer met" % \
					inst.data.card_name)
				sacrifice_permanent(inst)
				acted = true
				break
			# THE WORLD RULE (CR 704.5k): while two or more WORLD
			# permanents are on the battlefield, all but the newest are
			# put into their owners' graveyards. Legends' world
			# enchantments (Concordant Crossroads, Gravity Sphere,
			# Living Plane, The Abyss...) police each other by name AND
			# across names — unlike the legend rule, which is per-name.
			# Every loser goes at once, as one state-based action (CR 704.3):
			# a tie buries all of them, and burying one at a time would
			# leave the last of a tie alone and alive (h2-4).
			if (inst.data.supertypes & Mtg.Supertype.WORLD) != 0:
				var superseded := _superseded_world_permanents()
				if not superseded.is_empty():
					_rec(self, &"_departure_batch")
					_departure_batch = _death_listener_snapshot()
					_hold_departures()
					for loser in superseded:
						if loser.zone != Mtg.Zone.BATTLEFIELD:
							continue
						log_line("%s is put into the graveyard — the world rule" % \
							loser.data.card_name)
						_move_to_graveyard(loser, false)
					_release_departures()
					_departure_batch = []
					acted = true
					break
			# inst.is_aura(), not the printed answer: an Aura that came back
			# "as a non-Aura enchantment" (Takklemaggot) is attached to
			# nothing and is nobody's orphan.
			if inst.is_aura():
				var host := find_instance(inst.attached_to)
				if inst.data.aura_graveyard_entry and not inst.memory.get("raised", false) and aura_can_enchant(inst, host):
					continue
				# is_present: an Aura left behind by a host that phased out
				# (it couldn't ride along) is attached to something that is
				# treated as though it doesn't exist (CR 702.26b, 704.5m).
				if not is_present(host):
					log_line("%s is no longer attached and is put into the graveyard" % inst.data.card_name)
					_move_to_graveyard(inst, false)
					acted = true
					break
				# CR 704.5m: the host must still be something this Aura
				# COULD enchant — a Mishra's Factory whose animation expired
				# is no longer a creature, so Firebreathing falls off.
				# can_attach_to asks only what the host IS: protection is the
				# clause below (which knows the Wards' self-exemption), and a
				# host that gained shroud keeps its Aura (Spectral Cloak
				# grants shroud to the very creature it enchants).
				# Animate Dead's kind is exempt: the modern oracle has it
				# swap "enchant creature card in a graveyard" for "enchant
				# creature put onto the battlefield with this Aura" as it
				# enters, so its host is legally on the battlefield — but
				# not past "can't be enchanted by other Auras" (Anti-Magic
				# Aura; [method aura_barred_by_another]).
				if (not inst.data.aura_reanimates and not aura_can_enchant(inst, host)) \
						or aura_barred_by_another(inst, host):
					log_line("%s can no longer enchant %s and is put into the graveyard" % [
						inst.data.card_name, host.data.card_name])
					# Journaled FIRST (campaign 2026-10-12 b3-1): an AI search
					# that sheds the Aura must get the whole list back.
					_rec(host, &"attachments")
					host.attachments.erase(inst.id)
					_move_to_graveyard(inst, false)
					acted = true
					break
				# Protection's E of DEBT (CR 702.16d): a host that gained
				# protection from the aura's color sheds it — EXCEPT the
				# protection this very aura grants ("This effect doesn't
				# remove this Aura" — the Wards).
				# The exemption is THIS aura's own GRANT, never its colour
				# (CR 702.16, 704.5m; Mirage bug pass 0.50.11): protection
				# from white from a Goblin Wizard, a printed one or another
				# Ward still removes a White Ward or a Ward of Lights naming
				# white. Until then a colour mask
				# (CardData.self_protection_mask, still read by the AI) let it
				# ride out every source of its colour.
				if (host.protection_apart_from(inst.id) & inst.cur_colors) != 0:
					log_line("%s falls off %s (protection)" % [
						inst.data.card_name, host.data.card_name])
					_rec(host, &"attachments")   # b3-1, as above
					host.attachments.erase(inst.id)
					_move_to_graveyard(inst, false)
					acted = true
					break


	_check_state_triggers()


## CR 603.8: a state trigger waits on the stack, and cannot trigger again
## until that occurrence resolves or leaves the stack. Ordinary pools pay
## only the listener-index lookup; no extra battlefield scan.
func _check_state_triggers() -> void:
	# The printed sacrifice clauses join the state triggers when the rules
	# fork says so (campaign 2026-10-13 f-sac); off, nothing below changes.
	var clauses := rules.sacrifice_clauses_wait and _c2s_any_clause()
	if not clauses and not _trigger_index.has(Mtg.EventType.STATE_CHECK):
		return
	# Once the loop limit has stopped this step no trigger goes on the
	# stack ([method _push_trigger]), so there is nothing to look for — and
	# looking logged "not put on the stack" for a looping state trigger at
	# EVERY state-based check (the bug campaign c12, h3-20).
	if loop_stopped_by >= 0:
		return
	var event := GameEvent.new(Mtg.EventType.STATE_CHECK, {})
	for pid in [active_player, opponent_of(active_player)]:
		for inst in players[pid].battlefield:
			if inst.phased_out:
				continue
			if clauses:
				_c2s_queue_clause_triggers(inst, pid, event)
			for trig in inst.cur_triggered_abilities:
				# Silenced: only a grant made after the removal (Pack 9 F).
				if inst.cur_abilities_silenced and trigger_silenced(inst, trig):
					continue
				if not trig.matches(self, inst, event):
					continue
				var pending := false
				var queued: Array = stack + _waiting_triggers
				if _resolving_item != null:
					queued.append(_resolving_item)
				for item in queued:
					if item.card == inst and item.trigger == trig:
						pending = true
						break
				if pending:
					continue
				var item := StackItem.new()
				item.kind = Mtg.StackKind.TRIGGER
				item.card = inst
				item.controller = pid
				item.trigger = trig
				item.event = event
				item.description = "%s — %s" % [inst.data.card_name, trig.text]
				_push_trigger(item)


## World-rule helper (CR 704.5k): if 2+ WORLD permanents are on the
## battlefield, return every one that loses — all but the newest, or ALL of
## them when the newest arrived together with another (a tie for the
## shortest time, [method _tie_arriving_worlds]; 0.60.19 bug pass, h2-4);
## else none.
func _superseded_world_permanents() -> Array[CardInstance]:
	var worlds: Array[CardInstance] = []
	for id in _battlefield_order:   # oldest → newest
		var inst: CardInstance = _instances[id]
		if inst.zone == Mtg.Zone.BATTLEFIELD \
				and (inst.data.supertypes & Mtg.Supertype.WORLD) != 0:
			worlds.append(inst)
	if worlds.size() < 2:
		worlds.clear()
		return worlds
	var tie := int(worlds.back().memory.get(WORLD_TIE_KEY, -1))
	if tie < 0 or int(worlds[worlds.size() - 2].memory.get(WORLD_TIE_KEY, -1)) != tie:
		worlds.pop_back()   # the newest stays
	return worlds


## Is [param inst] currently sustaining something that would end if it
## untapped — a control leash, or a "for as long as this remains tapped"
## effect it remembers? Used by the untap step for permanents that say
## "you may choose not to untap this".
func _is_sustaining(inst: CardInstance) -> bool:
	var oyster: Array = inst.memory.get("hml_oyster", [])
	if oyster.size() == 3 and inst.untap_sequence == int(oyster[2]):
		var captive := find_instance(int(oyster[0]))
		if is_present(captive) and captive.layer_timestamp == int(oyster[1]): return true
	# Fallen Empires' shield/sword bonuses last only while the artifact
	# stays tapped, and only for the original battlefield incarnation.
	var fem_held: Array = inst.memory.get("fem_held", [])
	if fem_held.size() == 4:
		var held := find_instance(int(fem_held[0]))
		if is_present(held) and held.layer_timestamp == int(fem_held[3]):
			return true
	if inst.memory.has("holding"):
		var held := find_instance(int(inst.memory["holding"]))
		if is_present(held):   # 702.26f: a phased-out one is no longer held
			return true
	# Tawnos's Coffin keeps its prisoner in exile only while it stays tapped.
	if inst.memory.has("buried"):
		var buried := find_instance(int(inst.memory["buried"]))
		if buried != null and buried.zone == Mtg.Zone.EXILE:
			return true
	for other in all_battlefield():
		if other.controlled_via == inst.id:
			return true
	return false


## Take control of [param victim] "for as long as" [param leash] stays on
## the battlefield (and, with [param needs_tapped], stays tapped). The
## engine hands the permanent back through a state-based action the
## instant the condition fails.
## [param power_capped]: the leash ALSO ends the moment the held creature's
## power exceeds the leash's — Old Man of the Sea's *"and that creature's
## power remains less than or equal to this creature's power"*.
func gain_control_leashed(victim: CardInstance, leash: CardInstance,
		needs_tapped := false, power_capped := false, control_bound := true) -> void:
	if not is_present(victim) or not is_present(leash):   # CR 702.26b
		return
	CONTROL_LAYERS.add(self, victim, leash.controller_id, "leash", leash,
		needs_tapped, power_capped, control_bound)
	recalculate()


## Every untap CAP category a permanent belongs to. A permanent can be
## several at once — an artifact creature is capped by BOTH Damping Field
## and Smoke, and an animated Mishra's Factory is a land AND a creature —
## so the untap step must check them all and count against each.
static func _untap_kinds(inst: CardInstance) -> Array[String]:
	var kinds: Array[String] = []
	if inst.is_land():
		kinds.append("land")
	if inst.is_type(Mtg.CardType.ARTIFACT):
		kinds.append("artifact")
	if inst.is_creature():
		kinds.append("creature")
	# Pack 9 E8: every permanent is a "permanent" — Static Orb's "can't
	# untap more than two permanents" counts all of them, with the rest.
	kinds.append("permanent")
	return kinds


## Condemn [param inst] to be destroyed at the beginning of the next end
## step (Berserk, Stone Giant). Regeneration applies — it is a
## destruction, not a sacrifice.
## [param only_if_attacked]: Berserk's "destroy that creature IF IT
## ATTACKED this turn" — the condition belongs to the delayed trigger, not
## to the moment the spell resolved, so a precombat-main Berserk still
## kills the creature that goes on to attack.
## [param as_sacrifice]: the printed word is "sacrifice", not "destroy"
## (Dragon Whelp's fourth breath) — regeneration and indestructible do not
## apply (CR 701.17).
## [param sacrificer] (a sacrifice only): who sacrifices it. -1, the
## default, is "ITS CONTROLLER sacrifices it" — whoever controls it at that
## end step (Celestial Sword). A player id is a bare "sacrifice it" from a
## spell or ability: "you" is the delayed trigger's controller, the player
## who controlled that spell or ability (CR 603.7d), and a player can
## sacrifice only a permanent they control (CR 701.17a) — so if someone
## else controls it by then, nothing happens (Tidal Wave's Wall,
## Soulshriek's creature, stolen in the meantime). Every doom keeps its
## own sacrificer ([member _end_step_doom_sacrifice] holds the list).
func doom_at_next_end_step(inst: CardInstance, only_if_attacked := false,
		only_if_it_did_not_attack := false, as_sacrifice := false,
		sacrificer := -1) -> void:
	if _end_step_doom.has(inst.id) \
			and int(_end_step_doom_stamps.get(inst.id, inst.layer_timestamp)) != inst.layer_timestamp:
		# A stale entry for an EARLIER object with this id (CR 400.7): it
		# condemns nothing any more, so this doom starts from scratch.
		_end_step_doom.erase(inst.id)
		_end_step_doom_if_attacked.erase(inst.id)
		_end_step_doom_unless_attacked.erase(inst.id)
		_end_step_doom_sacrifice.erase(inst.id)
	_end_step_doom_stamps[inst.id] = inst.layer_timestamp
	if _end_step_doom.has(inst.id):
		if not only_if_attacked and not only_if_it_did_not_attack:
			_end_step_doom_if_attacked.erase(inst.id)   # unconditional wins
			_end_step_doom_unless_attacked.erase(inst.id)
		if as_sacrifice:
			_add_doom_sacrificer(inst.id, sacrificer)
		return
	_end_step_doom.append(inst.id)
	if only_if_attacked:
		_end_step_doom_if_attacked[inst.id] = true
	if only_if_it_did_not_attack:
		_end_step_doom_unless_attacked[inst.id] = true
	if as_sacrifice:
		_add_doom_sacrificer(inst.id, sacrificer)


## One more sacrificer for the end-step doom of instance [param id] (see
## [method doom_at_next_end_step]). A fresh Array each time: the journal
## records the table by value, never an inner array shared with it.
func _add_doom_sacrificer(id: int, sacrificer: int) -> void:
	var by: Array = (_end_step_doom_sacrifice.get(id, []) as Array).duplicate()
	if not by.has(sacrificer):
		by.append(sacrificer)
	_end_step_doom_sacrifice[id] = by


## "Destroy it at the beginning of the next end step if it didn't attack
## this turn" (Nettling Imp) — the mirror image of Berserk's clause.
func doom_at_next_end_step_if_it_did_not_attack(inst: CardInstance) -> void:
	doom_at_next_end_step(inst, false, true)


## Whether [param inst] is already on the end-step doom list (any of its
## three shapes). The AI asks before it dooms a body a second time.
func is_doomed_at_end_step(inst: CardInstance) -> bool:
	return _end_step_doom.has(inst.id) \
		and int(_end_step_doom_stamps.get(inst.id, inst.layer_timestamp)) == inst.layer_timestamp


## Instance id -> the moment that permanent last CHANGED IDENTITY on the
## battlefield (its name or legendariness — a copy, a face-down permanent
## turned up), on the layer-timestamp clock. Read by [method legend_since]
## for the 1997 legend rule; written by [method note_identity_change] only.
var _identity_since: Dictionary = {}


## Legend-rule helper: if 2+ battlefield permanents share [param legend_name],
## return the NEWEST — the one that has been a legendary permanent with
## that name the SHORTEST time ([method legend_since]); else null.
##
## THE 1997 LEGEND RULE AND A COPY (the owner's ruling of 2026-10-21,
## verbatim: *"the 1997 legend rule when a Vesuvan Doppelganger becomes a
## copy of a newer legend (rule as per 1997 and document it)"*). The rule
## of the era is "first in time, first in right": a second Legend of a name
## already in play could be cast, but *"the newest one would immediately be
## put into the graveyard"* (the Legend rule's history, mtg.fandom.com
## "Legendary/Legend rule"). "Newest" is newest AS THAT LEGEND, not newest
## on the table — the Comprehensive Rules that followed (rule 420.5e) ask
## how long each has been a legend of that name, and a judge's column of
## 2002 applied that to exactly this case (Pojo's Judge's Corner, 22 April
## 2002, "Vesuvan Doppelganger - A Jack Of All Trades"): *"If a Vesuvan
## Doppelganger already in play changes forms and copies a Legend ... The
## Vesuvan Doppelganger will be put into the graveyard due to the legend
## rule, as it will be the legend with the same name that has been a
## legend a shorter time than the other legend."* — *"The game asks,
## 'Which of you has been Reya Dawnbringer the longest?' The original card
## Reya Dawnbringer claims that status"*. Until this ruling the order read
## was battlefield ENTRY, so a Doppelganger that entered before a legend and
## later became a copy of it buried the ORIGINAL. The 1997 game itself
## never met the case: its card pool had no legends (they came with the
## 1998 Duels of the Planeswalkers expansion), so the program cannot be
## asked — docs/mechanics.md, "The legend rule".
##
## A tie (two that became that legend at the same moment) goes to the
## later in battlefield order, as before; the engine never buries both.
func _newest_duplicate_legend(legend_name: String) -> CardInstance:
	var seen := 0
	var newest: CardInstance = null
	var newest_since := -1
	for id in _battlefield_order:   # oldest → newest
		var inst: CardInstance = _instances[id]
		# A face-down permanent has no name and is no legend (CR 708.2).
		if inst.zone == Mtg.Zone.BATTLEFIELD and not inst.face_down \
				and (inst.cur_supertypes & Mtg.Supertype.LEGENDARY) != 0 \
				and inst.data.card_name == legend_name:
			seen += 1
			var since := legend_since(inst)
			if since >= newest_since:
				newest = inst
				newest_since = since
	return newest if seen >= 2 else null


## Would a COPY of [param original] — a permanent entering as one (Clone,
## Copy Artifact, Vesuvan Doppelganger's arrival) or becoming one — be
## buried at once by the 1997 legend rule? True when its copiable values
## ([method copiable_data]) are LEGENDARY: [param original] is on the
## battlefield with that name, and the copy is the newer legend ([method
## _newest_duplicate_legend]). A face-down permanent copies as a nameless
## 2/2 (CR 707.2) and buries nothing. Public information only.
## Never under the modern legend rule (RulesOptions.modern_legend_rule):
## a copy of the opponent's legend is no duplicate at all, and a copy of
## one's own is a choice of which to keep, later ([LegendRule]).
func legend_copy_is_buried(original: CardInstance) -> bool:
	if original == null or original.zone != Mtg.Zone.BATTLEFIELD \
			or rules.modern_legend_rule:
		return false
	var values := copiable_data(original)
	return values != null and values.card_name != "" \
		and (values.supertypes & Mtg.Supertype.LEGENDARY) != 0


## WHEN [param inst] BECAME WHAT IT IS NOW — the moment, on the clock every
## layer timestamp is taken from ([method ContinuousEffects.next_timestamp]),
## since which it has been a permanent of its current name and
## legendariness: the moment it ENTERED ([member CardInstance.layer_timestamp])
## unless it has changed identity on the battlefield since
## ([method note_identity_change] — a copy, a face-down permanent turned up).
## The 1997 legend rule's "newest" ([method _newest_duplicate_legend]).
func legend_since(inst: CardInstance) -> int:
	# A stale entry (an earlier life of this id, CR 400.7) is older than
	# the timestamp it entered with this time, so max() discards it.
	return maxi(inst.layer_timestamp, int(_identity_since.get(inst.id, 0)))


## [param inst], ON THE BATTLEFIELD, has just become something with another
## name or another legendariness without leaving it (CR 400.7 makes no new
## object of it): note the moment, so the legend rule counts its time as
## that legend from now ([method legend_since]). Called by
## [method become_copy] (Vesuvan Doppelganger's upkeep shift, Unstable
## Shapeshifter, a Clone's arrival) and [method turn_face_up]; any other
## change of a permanent's name — Volrath's Shapeshifter's text swap in
## [method ContinuousEffects._graveyard_top_copies] — calls it too.
## Journaled.
func note_identity_change(inst: CardInstance) -> void:
	if inst == null or inst.zone != Mtg.Zone.BATTLEFIELD:
		return
	_rec(self, &"_identity_since")
	_identity_since[inst.id] = continuous.next_timestamp()


## End the game in a DRAW (CR 104.4 — Divine Intervention). Nobody wins:
## [member winner] stays -1 and [member is_draw] records why.
func draw_game(reason: String) -> void:
	if game_over:
		return
	# Journaled (campaign fix-engine w4-5): a search that explored a
	# game-ending line puts the game back unfinished.
	_rec(self, &"game_over")
	_rec(self, &"is_draw")
	_rec(self, &"winner")
	game_over = true
	is_draw = true
	winner = -1
	_release_pending_actions()
	log_line("The game is a draw: %s" % reason, null, "end")
	if not _probing:
		game_ended.emit(-1)
	_emit_state()


## The game has ended: let go of the delayed-ACTION pools. Each holds
## Callables a card handed the game, and nothing runs them once the duel is
## over (they fire only at turn-structure moments). A card's lambda that
## captured the game strongly (Rakalite's did until the bug pass of
## 2026-10-03) is a reference cycle through these arrays, and a duel that
## ended with it pending leaked the whole game. Recorded, so a search that
## explored a game-ending line puts them back. Deliberately NOT here:
## [member delayed_triggers] and [member death_watchers], which are read by
## index in loops a game-ending effect can be inside of — none of their
## users captures the game.
func _release_pending_actions() -> void:
	for field in [&"_end_step_actions", &"_end_of_combat_actions",
			&"_cleanup_actions", &"_next_main_actions", &"damage_watchers",
			&"life_on_damage_watchers", &"_one_shot_draws"]:
		_rec(self, field)
		(get(field) as Array).clear()


## PUBLIC loss: a card says "you lose the game" (Lich). Same path as every
## other loss condition.
func lose_game(pid: int, reason: String) -> void:
	_lose(pid, reason)


## CONCEDE — `@MENU_TERRITORY` entry 24 (`docs/duel-todo.md` §6.3).
##
## `Duel.hlp`, topic **Territory**: *"**Concede** announces to your
## opponent that you're giving up, accepting a loss rather than continue
## this duel. You must confirm this decision."* The confirmation is the
## menu's own entry 25, `Yes, I'm sure`; it belongs to the UI, and by the
## time this is called the player has already given it.
##
## CR 104.3a — *"A player can concede the game at any time. A player who
## concedes leaves the game immediately."* AT ANY TIME is the whole rule:
## it does not use the stack, it does not wait for priority, and it is not
## something an opponent can respond to. So this refuses only what is
## already over.
##
## Three cards in the 1997 pool offer conceding as a CHOICE rather than as
## a menu command — `@DEMONIC_ATTORNEY` (`Program/promptsX1.txt:121`),
## `@BRONZE_TABLET` (`prompts.txt:151`) and `@TEMPEST_EFREET`
## (`prompts.txt:877`) each print `Concede game.` as an option — which is
## why this is an engine action and not a screen one.
func concede(pid: int) -> String:
	if game_over:
		return "the duel is already over"
	if pid < 0 or pid >= players.size():
		return "no such player"
	_lose(pid, "conceded")
	return ""


func _lose(pid: int, reason: String) -> void:
	# A FINISHED GAME STAYS FINISHED (bug pass 2026-10-03): a second loss —
	# the other seat's, or anyone's after a draw — must not rewrite
	# [member winner] or emit [signal game_ended] again.
	if game_over or players[pid].has_lost:
		return
	# Journaled (campaign fix-engine w4-5), as draw_game is.
	_rec(players[pid], &"has_lost")
	_rec(self, &"game_over")
	_rec(self, &"winner")
	players[pid].has_lost = true
	game_over = true
	winner = opponent_of(pid)
	_release_pending_actions()
	# "You" TAKES ITS OWN VERB (0.50.66 bug campaign, leftover): the
	# Gauntlet seated the human as "You" until 0.60.0, and its log read
	# "You wins!" / "You loses: …". It seats them by their Magic Battle
	# name now; a seat still called "You" — a name typed so, a duel
	# recorded before — still reads right at its end.
	var loser_name := players[pid].player_name
	var winner_name := players[winner].player_name
	log_line("%s %s: %s. %s %s!" % [loser_name, "lose" if loser_name == "You" else "loses",
		reason, winner_name, "win" if winner_name == "You" else "wins"],
		null, "end", pid)
	if not _probing:
		game_ended.emit(winner)
	_emit_state()


## Offer [param event] to every triggered ability on the battlefield, in
## APNAP order: the active player's triggers go on the stack first so the
## non-active player's resolve first (CR 603.3b). Also mirrors the event
## to the [signal event_occurred] signal for UIs.
## [param also_listen]: a card that just LEFT the battlefield but whose
## triggers still see this event — dying creatures hear their own
## dies-triggers (CR 603.6b look-back; Su-Chi taught the engine this) —
## or a SPELL on the stack hearing its own SPELL_CAST ("When you cast
## this spell", Mana Vortex), which listens with its controller's seat.
func dispatch_event(type: int, data: Dictionary, also_listen: CardInstance = null) -> void:
	# Pack 10 E3: "until a player casts a creature spell" ends AS the event happens, before anyone hears it (CR 611.2b, 603.10).
	if continuous.expire_on_event(self, type, data): recalculate()
	if type == Mtg.EventType.BLOCKED:
		record_combat_pair(data.attacker, data.blocker)
		for body in [data.attacker, data.blocker]:
			_rec(body, &"block_history_sequence")
			body.block_history_sequence += 1
	elif type == Mtg.EventType.BECOMES_BLOCKED:
		_note_became_blocked(data.get("instance"))   # campaign 2026-10-12 b4-2
	var event := GameEvent.new(type, data)
	if not _probing:
		event_occurred.emit(event)
	if game_over:
		return
	# A hand changed size (Pack 9 F): recompute the statics that read one
	# before anything hears the event — see [method _refresh_after_hand_change].
	if type == Mtg.EventType.CARD_DRAWN or type == Mtg.EventType.CARD_DISCARDED \
			or type == Mtg.EventType.SPELL_CAST:
		_refresh_after_hand_change()
	# PERFORMANCE: most events (damage, draws, taps) have no listener at
	# all. all_battlefield() keeps an index of the event types the current
	# battlefield subscribes to, so the common case costs one Dictionary
	# probe instead of building a listener list. A departing card that must
	# still hear its own trigger (also_listen) always takes the long path.
	# GRAVEYARD listeners (Nether Shadow) — only the turn-based events reach
	# them, so the dispatcher's hot path (damage, taps, draws) is untouched.
	#
	# APNAP (CR 603.3b) ACROSS ZONES (campaign fix-engine w4-6). Graveyard
	# triggers are no longer all self-scoped: Krovikan Horror's "at the
	# beginning of THE end step" fires for both seats on either turn. So
	# they are COLLECTED here per seat and put on the stack with that
	# seat's battlefield triggers in the APNAP pass below — the active
	# player's first (each seat's graveyard ones ahead of its battlefield
	# ones, the order among one player's own triggers being that player's
	# choice). Until the campaign they went on in seat order ahead of every
	# battlefield trigger, so on the second seat's turn the first seat's
	# trigger went on first and resolved last.
	var grave_items: Array = [[], []]
	if type == Mtg.EventType.UPKEEP_START or type == Mtg.EventType.END_STEP_START:
		for p in players:
			var crawl: Array[CardInstance] = []
			crawl.append_array(p.graveyard)
			crawl.append_array(p.exile)
			for buried in crawl:
				var listeners: Array[TriggeredAbility] = \
					buried.data.graveyard_triggers if buried.zone == Mtg.Zone.GRAVEYARD \
					else buried.data.exile_triggers
				for grave_trig in listeners:
					if not grave_trig.matches(self, buried, event):
						continue
					var grave_item := StackItem.new()
					grave_item.kind = Mtg.StackKind.TRIGGER
					grave_item.card = buried
					grave_item.controller = buried.owner_id
					grave_item.trigger = grave_trig
					grave_item.event = event
					grave_item.description = "%s — %s" % [
						buried.data.card_name, grave_trig.text]
					(grave_items[buried.owner_id] as Array).append(grave_item)
	# "When this card is put into your graveyard from your library" (Gaea's
	# Blessing, CR 603.6a): the card that just MOVED hears its own trip
	# with its graveyard triggers. Only the moved card is offered, so the
	# event stays off every other graveyard's hot path.
	if type == Mtg.EventType.PUT_INTO_GRAVEYARD_FROM_LIBRARY:
		var moved: CardInstance = data.get("instance", null)
		if moved != null and moved.zone == Mtg.Zone.GRAVEYARD:
			for grave_trig in moved.data.graveyard_triggers:
				if not grave_trig.matches(self, moved, event):
					continue
				var moved_item := StackItem.new()
				moved_item.kind = Mtg.StackKind.TRIGGER
				moved_item.card = moved
				moved_item.controller = moved.owner_id
				moved_item.trigger = grave_trig
				moved_item.event = event
				moved_item.description = "%s — %s" % [moved.data.card_name, grave_trig.text]
				_push_trigger(moved_item)
	# Pack 10 E4 — "When this is put into a graveyard from anywhere" (Serra
	# Avatar, CR 603.6a/603.10a): the card that just ARRIVED hears its own
	# trip with its graveyard triggers, as the library event above does;
	# no other graveyard card is offered it. Collected with its OWNER's
	# seat, so it goes on in APNAP order with the battlefield's triggers
	# (CR 603.3b) — the event is gated on a listener before it gets here
	# ([method _announce_graveyard_arrival]).
	elif type == Mtg.EventType.CARD_PUT_INTO_GRAVEYARD:
		var arrived: CardInstance = data.get("instance", null)
		if arrived != null and arrived.zone == Mtg.Zone.GRAVEYARD:
			for grave_trig in arrived.data.graveyard_triggers:
				if not grave_trig.matches(self, arrived, event):
					continue
				var arrived_item := StackItem.new()
				arrived_item.kind = Mtg.StackKind.TRIGGER
				arrived_item.card = arrived
				arrived_item.controller = arrived.owner_id
				arrived_item.trigger = grave_trig
				arrived_item.event = event
				arrived_item.description = "%s — %s" % [arrived.data.card_name, grave_trig.text]
				(grave_items[arrived.owner_id] as Array).append(arrived_item)
	all_battlefield()
	var delayed_listen := _delayed_listens(type)
	var death_batch := type in [Mtg.EventType.DIES, Mtg.EventType.LEAVES_BATTLEFIELD] and not _departure_batch.is_empty()
	if also_listen == null and not delayed_listen and not death_batch and not _trigger_index.has(type):
		# No battlefield listener: the graveyard triggers alone, APNAP.
		for seat in [active_player, opponent_of(active_player)]:
			for grave_item in grave_items[seat]:
				_push_trigger(grave_item)
		return
	# APNAP: the active player's permanents are offered the event first, so
	# their triggers go on the stack first and resolve last (CR 603.3b) —
	# and each player's DELAYED triggers (CR 603.7) go on with their
	# permanents', after them: the order among one player's own triggers
	# is that player's to choose (CR 603.3b), and this is the choice.
	var seats: Array[int] = [active_player, opponent_of(active_player)]
	# A SPELL hearing its own cast (Mana Vortex) listens with its
	# controller's seat; a card that just LEFT the battlefield listens with
	# the seat of the player who controlled it last (CR 603.3a/603.3b,
	# 608.2h — its own controller_id has already gone home to the owner),
	# after that seat's permanents. Until the bug pass of 2026-10-03 the
	# departed card was always offered with the NON-ACTIVE seat, so the
	# active player's dying Onulet went on above the opponent's Soul Net;
	# the dies-trigger stacks the suite had pinned to that order were
	# re-pinned to APNAP.
	# A PHASED-OUT permanent hearing its own phase-out (Teferi's Imp, CR
	# 603.10a) listens the same way: it is off the battlefield arrays while
	# keeping zone BATTLEFIELD.
	var departed_seat := -1
	if also_listen != null and (also_listen.zone != Mtg.Zone.BATTLEFIELD or also_listen.phased_out):
		departed_seat = also_listen.controller_id if also_listen.zone == Mtg.Zone.STACK \
			else int(data.get("from_controller", data.get("controller", also_listen.controller_id)))
	for seat_index in seats.size():
		var pid := seats[seat_index]
		for grave_item in grave_items[pid]:   # this seat's graveyard triggers (w4-6)
			_push_trigger(grave_item)
		var listeners: Array[CardInstance] = players[pid].battlefield.duplicate()
		if departed_seat == pid and not listeners.has(also_listen):
			listeners.append(also_listen)
		for inst in listeners:
			# The LIVE list: printed triggers plus whatever a static
			# granted (Energy Flux's tax rides on each artifact). A
			# permanent that lost all its abilities (Humility, Titania's
			# Song) keeps only the grants made AFTER the removal (CR
			# 613.7, Pack 9 F) — [method trigger_silenced] skips its
			# printed ones whatever the timestamps (CR 613.8a).
			#
			# The card that just LEFT hears its own departure with what it
			# had AS IT LEFT (CR 603.10a look-back, Pack 9 bug pass h4-1):
			# its live list and flag are back to printed by now, so a
			# humbled Personal Incarnation would otherwise still fire.
			var looks_back := inst == also_listen and departed_seat >= 0 \
				and (type == Mtg.EventType.DIES or type == Mtg.EventType.LEAVES_BATTLEFIELD) \
				and inst.zone != Mtg.Zone.BATTLEFIELD
			var heard: Array[TriggeredAbility] = inst.last_triggered_abilities if looks_back \
				else inst.cur_triggered_abilities
			var silenced := inst.last_abilities_silenced if looks_back \
				else inst.cur_abilities_silenced
			for trig in heard:
				if silenced and trigger_silenced(inst, trig):
					continue
				if trig.matches(self, inst, event):
					if trig.is_mana_trigger:
						# Triggered mana abilities skip the stack entirely
						# (CR 605.1b) — their mana must be usable mid-payment.
						trig.on_resolve.call(self, inst, event)
						continue
					var item := StackItem.new()
					item.kind = Mtg.StackKind.TRIGGER
					item.card = inst
					# The departed card's trigger is its LAST controller's
					# (CR 603.3a), the seat it was offered with above.
					item.controller = pid if inst == also_listen and departed_seat >= 0 \
						else inst.controller_id
					item.trigger = trig
					item.event = event
					item.description = "%s — %s" % [inst.data.card_name, trig.text]
					_push_trigger(item)
		if death_batch:
			for row in _departure_batch:
				var inst: CardInstance = row.source
				if int(row.pid) != pid or listeners.has(inst) or inst == also_listen: continue
				# Still-present listeners ran normally; only the simultaneous
				# departed objects need last-known abilities (CR 603.10).
				if inst.zone == Mtg.Zone.BATTLEFIELD and inst.layer_timestamp == int(row.stamp): continue
				for trig in row.triggers:
					if not trig.matches(self, inst, event): continue
					var item := StackItem.new()
					item.kind = Mtg.StackKind.TRIGGER
					item.card = inst
					item.controller = pid
					item.trigger = trig
					item.event = event
					item.description = "%s — %s" % [inst.data.card_name, trig.text]
					_push_trigger(item)
		if delayed_listen:
			_dispatch_delayed(pid, event)


## Stop putting triggers on the stack: everything raised from here until
## [method _unfreeze_stack] is parked in [member _waiting_triggers]
## instead. Called by [method cast_spell] and [method activate_ability] the
## moment before the first cost is paid — from there to the stack append
## nothing can refuse, so the freeze is always closed by the unfreeze in
## the same call (CR 601.2h, 602.2b).
func _freeze_stack() -> void:
	if undo_log != null:
		_rec(self, &"_stack_frozen")
		_rec(self, &"_waiting_triggers")
	_stack_frozen = true


## The object is on the stack and its own cast/activation event has been
## dispatched: put every trigger that fired while the cost was being paid
## on top of it, in APNAP order (CR 603.3b — the active player's first,
## then the non-active player's; the order among one player's own is that
## player's choice, and the order they fired in is the one this engine
## offers, as [method dispatch_event] already does for one event).
func _unfreeze_stack() -> void:
	if undo_log != null:
		_rec(self, &"_stack_frozen")
		_rec(self, &"_waiting_triggers")
	_stack_frozen = false
	# The object an announcement was paying for is on the stack: the
	# bracket ([method begin_announcement], campaign fix-engine w7-5)
	# ends with this freeze, and what it held goes on above the object.
	if _announcing != -1:
		_rec(self, &"_announcing")
		_announcing = -1
	if _waiting_triggers.is_empty():
		return
	var waiting := _waiting_triggers
	_waiting_triggers = []
	for seat in [active_player, opponent_of(active_player)]:
		for item in waiting:
			if item.controller == seat:
				_push_trigger(item)


## Put one triggered ability on the stack — unless it TARGETS and has no
## legal target, in which case it is removed instead (CR 603.3d). A
## targeted trigger's controller names the target here, as it goes on the
## stack, and a modal trigger's controller announces the mode first (CR
## 603.3c) — see [method _arm_trigger_targets].
## A reflexive trigger created while another ability resolves (CR 603.12).
## It joins the ordinary held/APNAP trigger path, not a future state check.
func queue_reflexive_trigger(trig: TriggeredAbility, controller: int,
		source: CardInstance, event: GameEvent) -> void:
	var item := StackItem.new()
	item.kind = Mtg.StackKind.TRIGGER
	item.card = source
	item.controller = controller
	item.trigger = trig
	item.event = event
	item.description = "%s — %s" % [source.data.card_name, trig.text]
	_push_trigger(item)

func _push_trigger(item: StackItem) -> void:
	# THE LOOP LIMIT ([constant LOOP_LIMIT]): once a loop has been stopped
	# this step, no new triggered ability goes on the stack — the end of a
	# loop that needs nobody's input.
	if loop_stopped_by >= 0:
		log_line("Trigger: %s — not put on the stack: the loop was stopped this step"
			% item.description, item.card, "trigger", item.controller)
		return
	if item.trigger.capture_context.is_valid() and not item.cost_paid.has("_trigger_context"):
		# Captured FOR the trigger's controller (CR 603.3a, 603.7d):
		# [method controller_acting_for] answers with it while the capture
		# runs — a stolen Tarpan that died is its owner's again, its
		# trigger is still its last controller's (campaign 2026-12-01).
		var outer_capturing := _capturing_item
		_capturing_item = item
		item.cost_paid["_trigger_context"] = item.trigger.capture_context.call(self, item.card, item.event)
		_capturing_item = outer_capturing
	if _stack_frozen:
		# A cost is being paid: nobody receives priority until the object
		# being paid for is on the stack, so this waits (CR 603.3) — and
		# waits UNARMED, because a targeted trigger names its target as it
		# goes on the stack, not as it fires (CR 603.3d).
		_waiting_triggers.append(item)
		return
	if not _arm_trigger_targets(item):
		log_line("Trigger: %s — no legal target, removed (CR 603.3d)"
			% item.description)
		return
	_rec_stack_push()
	item.id = _next_stack_id
	_next_stack_id += 1
	stack.append(item)
	# A target (or mode) a human seat is still to name is a provisional
	# pick: the line waits until it is named ([method _hold_trigger_targets];
	# campaign 2026-12-01 — the log used to keep the guess).
	if not item.target_held:
		log_line("Trigger: %s" % item.description, item.card, "trigger", item.controller)
	_count_loop_step(item.controller)
	# Its targets become the targets at the next priority moment, once a
	# human seat has named them (see _flush_target_announcements).
	_queue_target_announcement(item)


## One STEP of a possible loop ([constant LOOP_LIMIT]) by [param seat]:
## the [constant LOOP_LIMIT]th stops the loop for the rest of this step and
## says whose it was, once.
func _count_loop_step(seat: int) -> void:
	_rec(self, &"loop_steps")
	loop_steps += 1
	if loop_steps < LOOP_LIMIT or loop_stopped_by >= 0:
		return
	_rec(self, &"loop_stopped_by")
	loop_stopped_by = maxi(seat, 0)
	log_line("%s created an infinite loop — stopping at %d steps." % [
		players[loop_stopped_by].player_name, LOOP_LIMIT], null, "loop_limit", loop_stopped_by)


# ------------------------------------------------- targeted TRIGGERS --
#
# CR 603.3d: a triggered ability with a target chooses it AS IT IS PUT ON
# THE STACK, and is removed from the stack instead when no legal target
# exists. The choice is the trigger's controller's. A heuristic or AI seat
# answers on the spot, inside whatever mutation fired the trigger (a
# creature dying in combat, a step beginning) — its answer_* is pure, so
# that is safe. A HUMAN seat cannot be asked there: nothing can pause a
# combat-damage wave to open a dialog. So for a seat that wants to be
# asked the trigger goes on with a PROVISIONAL pick and
# [member StackItem.target_held] set, and the moment a player would
# receive priority (CR 603.3 — exactly when the rules put triggers on the
# stack) [method _hold_trigger_targets] puts the question to that seat
# through the cost hold's record-and-replay: the duel is held open on
# MtgGame.awaiting_choice, and answer_choice re-runs the pass with the
# answer parked. Nothing has resolved in between, so re-running is safe.
#
# During a PROBE (the pre-flight, an AI search) no seat is asked: the
# ranked list's first entry is taken silently. It is what the AI and the
# heuristic would answer anyway (PlayerChoice.ordered), and asking the
# human seat inside a probe would put the question on the pre-flight's
# list and hold the RESOLUTION open on it — a question the hold below is
# about to ask properly once the resolution is over.

## Announce the mode of a modal trigger and name the target of a targeted
## trigger as it goes on the stack — mode first (CR 603.3c, 700.2d). True
## when the trigger may go on (context-only triggers always may); false
## when it targets and nothing is legal (CR 603.3d).
func _arm_trigger_targets(item: StackItem) -> bool:
	var trig := item.trigger
	if trig == null or (trig.target_spec == null and trig.modes.is_empty()):
		return true
	var refs: Array[TargetRef] = []
	var slot_refs: Array = []
	if trig.target_spec != null:
		refs = _trigger_target_candidates(item)
		if refs.size() < trig.target_min:
			return false
		# SEVERAL SLOTS (TriggeredAbility.and_targeting): every slot needs a
		# legal target, or the trigger is removed (CR 603.3d).
		if trig.target_slot_count() > 1:
			slot_refs = _trigger_slot_candidates(item, refs)
			if slot_refs.is_empty():
				return false
	if not trig.modes.is_empty():
		var mode_q := _trigger_mode_question(item)
		if _seat_will_be_held(mode_q):
			item.target_held = true
			_set_trigger_mode(item, mode_q.hint)   # provisional
		else:
			_set_trigger_mode(item, mode_q.hint if _probing
				else _ask_trigger_mode(item, mode_q))
	if trig.target_spec == null:
		return true
	if not slot_refs.is_empty():
		var first_q := _trigger_question(item, slot_refs[0], 0)
		if item.target_held or _seat_will_be_held(first_q):
			item.target_held = true
			var provisional: Array[TargetRef] = []
			for candidates in slot_refs:
				provisional.append(candidates[0])
			_set_trigger_targets(item, provisional)   # replaced at priority
		else:
			_pick_trigger_slots(item, slot_refs)
		return true
	if trig.target_min != 1 or trig.target_max != 1:
		var count_q := _trigger_count_question(item, refs.size())
		if item.target_held or _seat_will_be_held(count_q):
			item.target_held = true
			_set_trigger_targets(item, refs.slice(0, mini(refs.size(), trig.target_max)))
		else:
			_pick_multiple_trigger_targets(item, refs)
		return true
	var question := _trigger_question(item, refs)
	if item.target_held or _seat_will_be_held(question):
		item.target_held = true
		_set_trigger_target(item, refs[0])   # provisional; replaced at priority
		return true
	var ref: TargetRef = _probe_target(item, refs) if _probing \
		else _ask_trigger_target(item, refs, question)
	_set_trigger_target(item, ref)
	return true


## A probe's answer to a trigger's target: the ranked first, unless a
## search has asked for its own pick ([member probe_target_pick]).
func _probe_target(item: StackItem, refs: Array[TargetRef]) -> TargetRef:
	if probe_target_pick.is_valid():
		var picked: Variant = probe_target_pick.call(self, item, refs)
		if picked is TargetRef and refs.has(picked):
			return picked
	return refs[0]


## The mode question of a modal trigger: an OPTION list of its labels,
## hinted with the trigger's own preference (TriggeredAbility.mode_hint).
func _trigger_mode_question(item: StackItem) -> PlayerChoice:
	var trig := item.trigger
	var name: String = item.card.data.card_name
	var prompt: String = trig.mode_prompt
	if prompt == "":
		prompt = "%s: choose one" % name
	var question := _turn_question(item.controller, name,
		PlayerChoice.Kind.OPTION, prompt)
	question.options = trig.modes.duplicate()
	var hint := 0
	if trig.mode_hint.is_valid():
		hint = int(trig.mode_hint.call(self, item.card, item.event))
	question.hint = clampi(hint, 0, trig.modes.size() - 1)
	return question


## Ask the trigger's controller which mode, scoped to the trigger's card.
func _ask_trigger_mode(item: StackItem, question: PlayerChoice) -> int:
	var pid := item.controller
	var outer := _turn_source
	_turn_source = item.card.data.card_name
	var index := agents[pid].choose_option(self, pid, question.options,
		question.prompt, int(question.hint))
	_turn_source = outer
	return clampi(index, 0, question.options.size() - 1)


## Record the announced mode and say so in the stack line.
func _set_trigger_mode(item: StackItem, mode: int) -> void:
	item.mode = mode
	item.description = "%s — %s (%s)" % [
		item.card.data.card_name, item.trigger.text, item.trigger.modes[mode]]


## Every legal target of [param item]'s trigger right now, ranked with the
## trigger's own order (TriggeredAbility.target_order) — first is best for
## its controller. [param slot] picks one of a multi-target trigger's slots
## (TriggeredAbility.and_targeting); 0 is the first, and the only one most
## triggers have.
func _trigger_target_candidates(item: StackItem, slot := 0) -> Array[TargetRef]:
	var trig := item.trigger
	# Drawn from the trigger's CONTROLLER's seat, the seat its targets are
	# judged from on resolution ([method _trigger_ref_legal]): a stolen
	# Junk Diver that dies is the thief's trigger (CR 603.3a), so "your
	# graveyard" is the thief's though the card has gone home (campaign
	# 2026-12-02 — it used to offer the owner's cards and fizzle).
	var refs: Array[TargetRef] = trig.slot_spec(slot).legal_targets_from(
		self, item.card, [], item.controller)
	var slot_order: Callable = trig.slot_order(slot)
	if slot_order.is_valid() and refs.size() > 1:
		var order: Callable = slot_order
		var source: CardInstance = item.card
		var outer := _ranking_item
		_ranking_item = item      # whose preference it is: controller_acting_for
		refs.sort_custom(func(a: TargetRef, b: TargetRef) -> bool:
			return bool(order.call(self, source, a, b)))
		_ranking_item = outer
	return refs


## A MULTI-TARGET trigger's candidates per slot (CR 603.3d, 601.2c):
## [param first] is slot 0's, already ranked; the rest are ranked here.
## Empty when any slot has no legal target — the trigger cannot go on.
## Slots are independent: the same object may fill two of them (CR 115.3).
func _trigger_slot_candidates(item: StackItem, first: Array[TargetRef]) -> Array:
	if first.is_empty():
		return []
	var out: Array = [first]
	for slot in range(1, item.trigger.target_slot_count()):
		var refs := _trigger_target_candidates(item, slot)
		if refs.is_empty():
			return []
		out.append(refs)
	return out


## Ask the seat for one target PER SLOT, in slot order, through the same
## record/replay funnel as [method _pick_multiple_trigger_targets]: with a
## [param replay] a question the seat has not answered yet holds the duel
## (true is returned and nothing is recorded); otherwise every answer is
## taken on the spot (a probe takes each slot's ranked first).
func _pick_trigger_slots(item: StackItem, slot_refs: Array, replay := {}) -> bool:
	var picks: Array[TargetRef] = []
	for slot in slot_refs.size():
		var refs: Array[TargetRef] = slot_refs[slot]
		var question := _trigger_question(item, refs, slot)
		if not replay.is_empty() and _hold_cost_choice(question, replay):
			return true
		picks.append(_probe_target(item, refs) if _probing else _ask_trigger_target(item, refs, question))
	_set_trigger_targets(item, picks)
	return false


## The question a targeted trigger puts to its controller: a CARD list
## when every candidate is a card, an OPTION list of names when a player
## is among them ("target player" — Axelrod Gunnarson, Relic Bind). Ranked
## (PlayerChoice.ordered), so the first entry is the hint. [param slot]:
## which of a multi-target trigger's slots it asks for.
func _trigger_question(item: StackItem, refs: Array[TargetRef], slot := 0) -> PlayerChoice:
	var trig := item.trigger
	var prompt: String = trig.slot_prompt(slot)
	if prompt == "":
		prompt = "Select %s." % trig.slot_spec(slot).description
	var name: String = item.card.data.card_name
	var cards: Array[CardInstance] = []
	for ref in refs:
		if ref.is_player or ref.is_damage or ref.is_ability:
			cards.clear()
			break
		cards.append(find_instance(ref.instance_id))
	# Asked of the seat that CHOOSES (Pack 9 E7 — Pandemonium's "of their
	# choice"); that is also the seat a held question waits on.
	var chooser := trigger_chooser(item)
	if not cards.is_empty():
		var card_q := _turn_question(chooser, name,
			PlayerChoice.Kind.CARD, prompt)
		card_q.candidates = cards
		card_q.ordered = true
		card_q.hint = cards[0]
		return card_q
	var labels: Array[String] = []
	for ref in refs:
		labels.append(target_label(ref))
	var option_q := _turn_question(chooser, name,
		PlayerChoice.Kind.OPTION, prompt)
	option_q.options = labels
	option_q.ordered = true
	option_q.hint = 0
	return option_q


## Will [param question] be HELD for its seat rather than answered on the
## spot — the cost hold's own gate ([method _hold_cost_choice]), asked
## without counting the question.
func _seat_will_be_held(question: PlayerChoice) -> bool:
	if not interactive_choices or _probing or awaiting_choice != null:
		return false
	var pid := question.pid
	if pid < 0 or pid >= agents.size():
		return false
	return agents[pid].wants_to_be_asked() and agents[pid].can_answer(question)


## Ask the trigger's controller which of [param refs] it targets, scoped
## to the trigger's card the way a turn-based question is. Never optional:
## a declined or stale answer is the first candidate, the one the order put
## there.
func _ask_trigger_target(item: StackItem, refs: Array[TargetRef],
		question: PlayerChoice) -> TargetRef:
	var pid := trigger_chooser(item)   # Pack 9 E7
	var outer := _turn_source
	_turn_source = item.card.data.card_name
	var index := 0
	if question.kind == PlayerChoice.Kind.CARD:
		var cards: Array[CardInstance] = question.candidates
		var picked := agents[pid].choose_card(self, pid, cards, question.prompt,
			false, false, true)
		if picked != null and cards.has(picked):
			index = cards.find(picked)
	else:
		index = agents[pid].choose_option(self, pid, question.options,
			question.prompt, 0, false, true)
	_turn_source = outer
	return refs[clampi(index, 0, refs.size() - 1)]


## Record [param ref] as the trigger's target — the same two fields a
## single-target ability carries — and say so in the stack line.
func _set_trigger_target(item: StackItem, ref: TargetRef) -> void:
	var targets: Array[TargetRef] = [ref]
	_set_trigger_targets(item, targets)


func _set_trigger_targets(item: StackItem, targets: Array[TargetRef]) -> void:
	item.targets = targets
	item.target_groups = [targets]
	if item.trigger.target_slot_count() > 1:
		# One group per SLOT (TriggeredAbility.and_targeting), in slot order.
		item.target_groups = []
		for ref in targets:
			var group: Array[TargetRef] = [ref]
			item.target_groups.append(group)
	item.trigger_target_incarnations = {}
	var labels: Array[String] = []
	for ref in targets:
		labels.append(target_label(ref))
		if not ref.is_player and not ref.is_damage and not ref.is_ability:
			var i := find_instance(ref.instance_id)
			if i != null: item.trigger_target_incarnations[i.id] = _trigger_incarnation(i)
	var chosen := ""
	if not item.trigger.modes.is_empty():
		chosen = "%s, " % item.trigger.modes[item.mode]
	item.description = "%s — %s (%stargeting %s)" % [
		item.card.data.card_name, item.trigger.text, chosen, ", ".join(labels) if not labels.is_empty() else "none"]


func _trigger_count_question(item: StackItem, available: int) -> PlayerChoice:
	var q := _turn_question(item.controller, item.card.data.card_name, PlayerChoice.Kind.OPTION, "How many targets?")
	for count in range(item.trigger.target_min, mini(item.trigger.target_max, available) + 1):
		q.options.append("%d target%s" % [count, "" if count == 1 else "s"])
	q.hint = q.options.size() - 1
	return q


## Same record/replay funnel as a one-target trigger. Count is chosen
## before objects, with no mutation until every answer is available.
func _pick_multiple_trigger_targets(item: StackItem, refs: Array[TargetRef], replay := {}) -> bool:
	var q := _trigger_count_question(item, refs.size())
	if not replay.is_empty() and _hold_cost_choice(q, replay): return true
	var index := int(q.hint) if _probing else _ask_turn_option(item.controller, item.card.data.card_name, q.options, q.prompt, int(q.hint))
	var count := item.trigger.target_min + clampi(index, 0, q.options.size() - 1)
	var remaining: Array[TargetRef] = refs.duplicate()
	var selected: Array[TargetRef] = []
	for n in count:
		var target_q := _trigger_question(item, remaining)
		target_q.prompt += " (%d of %d)" % [n + 1, count]
		if not replay.is_empty() and _hold_cost_choice(target_q, replay): return true
		var ref: TargetRef = remaining[0] if _probing else _ask_trigger_target(item, remaining, target_q)
		selected.append(ref)
		remaining.erase(ref)
	_set_trigger_targets(item, selected)
	return false


## The moment a player would receive priority: put every HELD trigger's
## mode and target questions to its seat, in stack order. True when the
## duel is now held open on one of them (MtgGame.awaiting_choice) — the
## caller must then stop short of giving priority; answer_choice re-runs
## this pass. [param actor] is the player keeping priority after their
## own action (CR 117.3c — [method _resume_priority]), or -1 when
## priority is being opened afresh ([method _open_priority]); it is what
## the replay hands priority back to. A held trigger whose legal targets
## have all gone in the meantime is removed from the stack (CR 603.3d —
## the rules put it there only now).
func _hold_trigger_targets(actor := -1) -> bool:
	var held: Array[StackItem] = []
	for item in stack:
		if item.kind == Mtg.StackKind.TRIGGER and item.target_held:
			held.append(item)
	if held.is_empty():
		return false
	var replay := {"kind": "trigger_target", "pid": actor}
	_begin_cost_choices()
	for item in held:
		var trig := item.trigger
		var refs: Array[TargetRef] = []
		var slot_refs: Array = []
		if trig.target_spec != null:
			refs = _trigger_target_candidates(item)
			if trig.target_slot_count() > 1:
				slot_refs = _trigger_slot_candidates(item, refs)
			if refs.size() < trig.target_min \
					or (trig.target_slot_count() > 1 and slot_refs.is_empty()):
				# Named without its provisional pick: nobody chose that.
				log_line("Trigger: %s — %s — no legal target, removed (CR 603.3d)"
					% [item.card.data.card_name, trig.text])
				_rec(self, &"stack")
				stack.erase(item)
				item.target_held = false
				continue
		if not trig.modes.is_empty():
			# The mode is announced before the target (CR 603.3c, 700.2d).
			var mode_q := _trigger_mode_question(item)
			if _hold_cost_choice(mode_q, replay):
				return true
			_set_trigger_mode(item, _ask_trigger_mode(item, mode_q))
		if trig.target_spec == null:
			continue
		# ONE LEGAL TARGET PER SLOT IS NO QUESTION (campaign 2026-10-12
		# b6-7): "target opponent" in a duel, the only creature in play. A
		# trigger is mandatory — there is no take-back for the one-line
		# question to protect — so the lone candidate is set without
		# holding the duel on it, every Mogg Maniac hit and every upkeep.
		if not slot_refs.is_empty():
			var lone: Array[TargetRef] = []
			for candidates in slot_refs:
				if (candidates as Array).size() == 1:
					lone.append(candidates[0])
			if lone.size() == slot_refs.size():
				_set_trigger_targets(item, lone)
				continue
			if _pick_trigger_slots(item, slot_refs, replay): return true
			continue
		if trig.target_min != 1 or trig.target_max != 1:
			if _pick_multiple_trigger_targets(item, refs, replay): return true
			continue
		if refs.size() == 1:
			_set_trigger_target(item, refs[0])
			continue
		var question := _trigger_question(item, refs)
		if _hold_cost_choice(question, replay):
			return true
		_set_trigger_target(item, _ask_trigger_target(item, refs, question))
	# Every question answered: the picks are final, and the trigger's line
	# ([method _push_trigger] held it back) names them.
	for item in held:
		if item.target_held and stack.has(item):
			log_line("Trigger: %s" % item.description, item.card, "trigger", item.controller)
		item.target_held = false
	return false


## Is the targeted trigger [param item] about to resolve with an ILLEGAL
## target (CR 608.2b — it fizzles)? Never one that "still resolves if
## its target becomes illegal" (Gilded Drake, Pack 10 E4 —
## [member TriggeredAbility.resolves_untargeted], the printed exception
## to 608.2b): it resolves, and [method current_trigger_target] answers
## null for the target that is gone.
func _trigger_target_illegal(item: StackItem) -> bool:
	var spec: TargetSpec = item.trigger.target_spec
	if spec == null or item.trigger.resolves_untargeted:
		return false
	if item.targets.is_empty():
		return item.trigger.target_min > 0
	return _legal_trigger_targets(item).is_empty()


static func _trigger_incarnation(i: CardInstance) -> Array:
	return [i.zone, i.layer_timestamp if i.zone == Mtg.Zone.BATTLEFIELD else
		i.graveyard_entry if i.zone == Mtg.Zone.GRAVEYARD else i.exile_entry if i.zone == Mtg.Zone.EXILE else 0]


func _legal_trigger_targets(item: StackItem) -> Array[TargetRef]:
	var out: Array[TargetRef] = []
	if item.trigger.target_spec == null: return out
	for i in item.targets.size():
		if _trigger_ref_legal(item, i):
			out.append(item.targets[i])
	return out


## Is the [param index]-th chosen target of trigger [param item] still
## legal — for its own slot's spec (TriggeredAbility.and_targeting), and
## still the object that was chosen (CR 400.7)?
func _trigger_ref_legal(item: StackItem, index: int) -> bool:
	var trig := item.trigger
	var ref: TargetRef = item.targets[index]
	var spec: TargetSpec = trig.slot_spec(index) \
		if trig.target_slot_count() > 1 and index < trig.target_slot_count() \
		else trig.target_spec
	# The trigger's controller, not its departed source's (CR 603.3a).
	if not spec.is_legal(self, ref, item.card, [], item.controller): return false
	if item.trigger_target_incarnations.has(ref.instance_id):
		var i := find_instance(ref.instance_id)
		if i == null or _trigger_incarnation(i) != item.trigger_target_incarnations[ref.instance_id]: return false
	return true


# ------------------------------------- CR 400.7 for spells and abilities --
#
# Whole-project review 2026-10-21, engine-1. A card keeps its instance id
# when it leaves a zone and comes back, and a TargetRef names nothing else,
# so a spell or an activated ability whose target was bounced and recast
# in response (Aluren), or let out of a Tawnos's Coffin, found "its" target
# on the battlefield again and hit the NEW object. Triggers already pinned
# the incarnation they aimed at (above); a spell or an ability now pins it
# too as it goes on the stack ([member StackItem.target_incarnations]),
# and every place that judges its targets on resolution — the ability's
# fizzle test [method _all_targets_illegal], the spell's in
# [method _resolve_spell], and the per-ref filter of
# [method _run_effects_impl] (CR 608.2c) — asks [method _target_still_chosen]
# beside the spec's own legality.

## Pin the zone incarnation of every card target of [param item] that has
## none pinned yet — as it goes on the stack, or after its targets were
## rebuilt with a pin already in place for the old ones. A fresh StackItem
## needs no journal record; a change to one already on the stack is
## recorded by the caller.
func _pin_target_incarnations(item: StackItem) -> void:
	for ref in item.targets:
		if ref == null or ref.is_player or ref.is_damage or ref.is_ability:
			continue
		if item.target_incarnations.has(ref.instance_id):
			continue
		var target := find_instance(ref.instance_id)
		if target != null:
			item.target_incarnations[ref.instance_id] = _trigger_incarnation(target)


## A target NAMED NOW for [param item], already on the stack (a
## redirection, CR 115.7; a copy's new target, CR 707.10c): pinned to the
## object that is there now, whatever was pinned under that id before.
## Journaled.
func _pin_new_target(item: StackItem, ref: TargetRef) -> void:
	if ref == null or ref.is_player or ref.is_damage or ref.is_ability:
		return
	var target := find_instance(ref.instance_id)
	if target == null:
		return
	_rec(item, &"target_incarnations")
	item.target_incarnations[ref.instance_id] = _trigger_incarnation(target)


## Is the card [param ref] names still the OBJECT [param item] chose — has
## it not left its zone since (CR 400.7)? Players, damage and abilities
## always are; so is a card [param item] has no pin for.
func _target_still_chosen(item: StackItem, ref: TargetRef) -> bool:
	if ref == null or ref.is_player or ref.is_damage or ref.is_ability:
		return true
	if not item.target_incarnations.has(ref.instance_id):
		return true
	var target := find_instance(ref.instance_id)
	return target != null \
		and _trigger_incarnation(target) == item.target_incarnations[ref.instance_id]


## Recalculate after a permanent's TAPPED state changed.
##
## PERFORMANCE: tapping is by far the most frequent state change in a game
## (every land, every turn), and the only way a tap can alter any current
## characteristic is through a STATIC ability that reads tapped state
## (Castle's "untapped creatures you control get +0/+2", Meekstone). Every
## other input to the pipeline — printed values, counters, floating
## until-end-of-turn effects, the per-instance permanent modifiers — is
## blind to it, and the game-level fields the pipeline resets are written
## only by statics. So with no static anywhere on the battlefield the whole
## pass is provably a no-op and only the UI refresh is needed. Any path
## that adds a static to the battlefield recalculates on its own.
func _recalculate_for_tap_change() -> void:
	if not _control_layers.is_empty():
		recalculate()
		return
	# Under the 1997 rule a tap SUSPENDS an artifact's continuous effects —
	# its play and entry bans too (City in a Bottle), which are not statics
	# in this list — so the flag must be re-derived whatever the list says.
	if battlefield_with_statics().is_empty() and continuous._floating_statics.is_empty() \
			and not rules.tapped_artifacts_stop:
		_emit_state()
		return
	recalculate()


## Re-derive all current characteristics (continuous-effects pipeline).
func recalculate() -> void:
	# Campaign 2026-10-12 f-engB (b3-4): held while a batch of victims is
	# leaving together — see [method depart_together].
	if _depart_hold > 0:
		_depart_recalc_due = true
		return
	continuous.recalculate(self)
	if CONTROL_LAYERS.refresh(self): continuous.recalculate(self)
	# Floating grants can outlive the permanent that originally registered
	# their event type (Musician). Keep the dispatch fast-path conservative.
	if not continuous._floating_statics.is_empty():
		for inst in all_battlefield():
			for trigger in inst.cur_triggered_abilities:
				_trigger_index[trigger.event_type] = true
				for event in trigger.extra_event_types: _trigger_index[event] = true
	_emit_state()


## Append one line to the game log and mirror it on [signal log_appended].
## The log is the engine's audit trail: every mutation helper writes one,
## which is what makes a bug report reproducible from a seed plus a log.
##
## [param about] is the card the line is about, [param kind] the shape of
## the sentence and [param pid] the seat it belongs to — all three
## optional, all three landing in [member log_meta]. A writer that names
## no seat gets one derived from the prose: a sentence that OPENS with a
## player's name ("HAL 9000 plays Island") is that player's, and nothing
## else is — "HAL 9000's damage to Serra Angel is prevented" is about a
## card, not an act, and stays unattributed.
##
## [param public_msg] makes the line PRIVATE to seat [param pid] (which the
## caller must then name): [param msg] says what only that seat may know
## ("P0 searches their library and finds Shivan Dragon") and
## [param public_msg] what everyone else may ("P0 searches their library
## and finds a card"). The engine's own log keeps [param msg] — the audit
## trail, and a seed plus a log still reproduces the game — and the meta
## carries both, so each reader shows a viewer the line that viewer may
## see (CONTRIBUTING.md rule 8; bug pass 2026-10-03).
func log_line(msg: String, about: CardInstance = null, kind := "", pid := -1,
		public_msg := "") -> void:
	if _probing:
		return   # a probe is rewound; its log lines never happened
	if pid < 0:
		pid = _seat_of_sentence(msg)
	var private_seat := pid if public_msg != "" else -1
	# A FACE-DOWN PERMANENT HAS NO NAME (CR 708.2), and some 330 writers
	# name the card they are about (counters, pumps, damage, regeneration,
	# the cards' own lines). Rather than each of them asking, the line is
	# read here: one that names a face-down permanent is private to that
	# permanent's controller, and everyone else reads it with the name
	# replaced (bug pass 2026-10-03). Both seats' secrets in one line: the
	# private seat is FACE_DOWN_NOBODY, and every viewer reads the redaction.
	if public_msg == "":
		var redacted := _redact_face_down(msg)
		if String(redacted["text"]) != msg:
			public_msg = String(redacted["text"])
			private_seat = int(redacted["seat"])
	var private := public_msg != "" and private_seat != -1
	var nameless := about != null and about.face_down
	var meta := {
		"turn": turn_number,
		"step": current_step() if turn_number > 0 else -1,
		"pid": pid,
		"kind": kind,
		# A private line names no card in its meta: `card` is read for
		# lettering by viewers that may only see `public`. Nor does a line
		# about a face-down permanent, whatever its prose says.
		"card": "" if about == null or private or nameless else about.data.card_name,
		"colors": 0 if about == null or private or nameless else _log_ink(about),
	}
	if private:
		meta["private_to"] = private_seat
		meta["public"] = public_msg
	log_lines.append(msg)
	log_meta.append(meta)
	log_appended.emit(msg, meta)


## What a face-down permanent is called where its name would be read out.
const FACE_DOWN_NAME := "a face-down creature"
## [member log_meta]'s `private_to` for a line that names BOTH seats'
## face-down permanents: a secret of each, so no seat may read it whole.
const FACE_DOWN_NOBODY := -2


## [param msg] with the real name of every face-down permanent replaced by
## [constant FACE_DOWN_NAME], and whose secret it was: {text, seat} — seat
## -1 when nothing was named, the controller when one seat's were,
## [constant FACE_DOWN_NOBODY] when both seats' were. A face-up permanent
## that shares the name is redacted with it: the line cannot say which one
## it meant without saying which one is hidden.
func _redact_face_down(msg: String) -> Dictionary:
	var text := msg
	var seat := -1
	for p in players:
		for inst in p.battlefield:
			if not inst.face_down:
				continue
			var real: String = inst.data.card_name
			if real.is_empty() or not text.contains(real):
				continue
			text = text.replace(real, FACE_DOWN_NAME)
			seat = inst.controller_id if seat in [-1, inst.controller_id] else FACE_DOWN_NOBODY
	if text != msg and text.begins_with(FACE_DOWN_NAME):
		text = text.left(1).to_upper() + text.substr(1)
	return {"text": text, "seat": seat}


## The seat whose name opens [param msg], or -1. The longer name is tried
## first so "Bob" never claims "Bobby plays Island"; the name must be
## followed by a space, so a possessive ("Bob's Serra Angel ...") is not
## an act of Bob's.
func _seat_of_sentence(msg: String) -> int:
	var best := -1
	var best_len := 0
	for i in players.size():
		var who: String = players[i].player_name
		if who.is_empty() or who.length() <= best_len:
			continue
		if msg.begins_with(who + " "):
			best = i
			best_len = who.length()
	return best


## The colour a log line letters [param inst]'s name in: the card's own
## colour mask, or for a basic land the colour it taps for — so "plays
## Island" reads blue and "plays Mountain" red, the way the table's own
## land art does.
func _log_ink(inst: CardInstance) -> int:
	var mask := inst.data.color_mask()
	if mask == 0 and inst.data.is_land():
		for sub in inst.data.subtypes:
			mask |= int(Mtg.BASIC_LAND_COLORS.get(String(sub).to_lower(), 0))
	return mask


func _emit_state() -> void:
	if _probing:
		return
	_announce_revealed_tops()
	state_changed.emit()


## "Players play with the top card of their libraries revealed" (Field of
## Dreams): the top card of [param pid]'s library when it is public, else
## null. The single read for the duel screen and the AI — a library's top
## is otherwise hidden information. A reveal limited to ONE card (Temporal
## Aperture, [member MtgPlayer.top_revealed_card_id]) is judged here, live:
## only that card, and only while its top has not moved — between two
## recalculations (a resolution's draw, mill or shuffle) the card under it
## stays hidden (bug pass 0.60.19).
func revealed_top_card(pid: int) -> CardInstance:
	var p := players[pid]
	if p.library.is_empty():
		return null
	var top: CardInstance = p.library[-1]
	if p.top_card_revealed:
		return top
	if top != null and p.top_revealed_card_id == top.id \
			and p.top_revealed_epoch == p.library_top_epoch:
		return top
	return null


## Log a revealed library top the first time it is that card, so the
## reveal is a matter of record for both seats (a draw, a shuffle or a
## Millstone puts a new card there). Called as state is published, never
## from a probe (which is rewound).
func _announce_revealed_tops() -> void:
	for pid in players.size():
		var top := revealed_top_card(pid)
		var top_id := top.id if top != null else -1
		if top_id == _announced_tops[pid]:
			continue
		if undo_log != null:
			_rec(self, &"_announced_tops")
		_announced_tops[pid] = top_id
		if top != null:
			log_line("The top card of %s's library is revealed: %s" % [
				players[pid].player_name, top.data.card_name])


## The card whose resolution is running right now — or, outside one, whose
## COST is being paid ([member _cost_source]). "" when neither. The
## DecisionAgent funnel stamps it on every question so a UI can park an
## answer FOR ONE CARD and never have it served to another.
func current_resolution_source() -> String:
	if _resolving_source != "":
		return _resolving_source
	return _cost_source if _cost_source != "" else _turn_source


## Every target the object being resolved right now chose, FLAT and in slot
## order — the same list [member StackItem.targets] holds. Empty outside a
## resolution.
##
## Why this exists: one targeting effect owns one target slot, so a card
## whose two slots take DIFFERENT specs ("target artifact, creature, or land
## you control AND target permanent an opponent controls") is two effects,
## and the effect that does the work has to see the OTHER slot. mage-go's
## `EffectContext.Targets` hands every effect the whole spell's target list
## for exactly this reason; this is that, without changing the signature
## every effect in the pool already implements.
##
## Cards read it; nothing writes it. Gauntlets of Chaos is the pool's first
## user. A TARGETED TRIGGER's one target (TriggeredAbility.targeting) is
## read here too, by its on_resolve callable — Oubliette's prisoner,
## Erhnam Djinn's forestwalker.
func current_targets() -> Array:
	return _resolving_targets


## How many targets the TARGETING EFFECT resolving right now was given as
## its spell or ability was put on the stack — the ones still legal AND
## the ones that have since gone (left, gained protection), which
## [method _run_effects_impl] drops before the effect hears of them
## (CR 608.2b). 0 outside an effect's resolution and for an untargeted one.
##
## A DIVISION FIXED AS THE SPELL IS CAST reads it. The owner's ruling of
## 2026-10-21, verbatim: *"how Fireball divides its damage when one of its
## targets is gone (it is ignored if target dissapears - the spell crushes
## empty space :))"* — Fireball's "X damage divided evenly, rounded down,
## among any number of targets" is X over the targets CHOSEN (CR 601.2d:
## the division is announced as the spell is cast), and a target that is
## gone on resolution simply loses its share instead of handing it to the
## others. The "divided as you choose" family needs no reader: each ref
## carries its own share ([member TargetRef.amount], fixed by TargetPlan
## as the spell is cast), and a dropped ref takes its share with it.
func chosen_target_count() -> int:
	return _resolving_chosen


## The target chosen for SLOT [param slot] of the multi-target trigger
## being resolved right now (TriggeredAbility.and_targeting — Goblin
## Grenadiers' slot 0 "target creature", slot 1 "target land"), or null
## when that target has become illegal: CR 608.2b — the trigger fizzles
## only when EVERY target is illegal, and otherwise does what it can to the
## rest. [method current_targets] lists only the legal ones and so cannot
## say WHICH slot is missing; this can. Null outside a trigger resolution
## and for a slot the trigger does not have.
func current_trigger_target(slot: int) -> TargetRef:
	var item := _resolving_item
	if item == null or item.kind != Mtg.StackKind.TRIGGER or item.trigger == null \
			or item.trigger.target_spec == null:
		return null
	if slot < 0 or slot >= item.targets.size():
		return null
	return item.targets[slot] if _trigger_ref_legal(item, slot) else null


## The mode the modal trigger being resolved right now was put on the
## stack with (TriggeredAbility.modal — an index into its modes; CR
## 603.3c), read by its on_resolve callable. Relic Bind is the pool's
## reader. 0 outside one.
func current_mode() -> int:
	return _resolving_mode


## The delayed-trigger entry (see [member delayed_triggers]) whose
## trigger is resolving right now — its `memory` is the state a
## repeating delayed trigger keeps between firings (Cyclopean Tomb's
## list of mired lands). Empty outside a delayed trigger's resolution.
## A repeating entry is looked up in the queue by id, so the Dictionary
## returned is the live one even after a journal rewind replaced the
## queue's contents.
func current_delayed() -> Dictionary:
	if _resolving_delayed.is_empty():
		return _resolving_delayed
	var at := _delayed_index(int(_resolving_delayed.get("id", -1)))
	return delayed_triggers[at] if at >= 0 else _resolving_delayed


## Who controls the object being resolved right now, or -1 outside a
## resolution. Psychic Purge's "a spell or ability an OPPONENT controls
## causes you to discard this card" is the pool's only reader.
func current_resolution_controller() -> int:
	return _resolving_controller


## The seat [param source]'s ability is acting for: the controller of the
## stack object being resolved when [param source] is its card, else
## [param source]'s own controller. A sacrificed cost source has gone home
## to its owner while the ability it paid for is still its activator's
## (CR 113.7a) — what a card's targeting predicate reading "you control" /
## "an opponent controls" must ask instead of `source.controller_id`
## (Gauntlets of Chaos, docs/ROADMAP.md; bug pass 2026-10-03). The same
## while a trigger's targets are RANKED for its controller: a stolen
## Axelrod Gunnarson that died in the wave that triggered him is his
## owner's again, and his "opponent first" preference must still be his
## trigger controller's (`_trigger_target_candidates`).
func controller_acting_for(source: CardInstance) -> int:
	if source == null:
		return -1
	if _capturing_item != null and _capturing_item.card == source:
		return _capturing_item.controller   # a trigger's context being captured
	if _resolving_item != null and _resolving_item.card == source:
		return _resolving_item.controller
	if _ranking_item != null and _ranking_item.card == source:
		return _ranking_item.controller
	return source.controller_id


## WHAT THE COST OF THE ABILITY BEING RESOLVED ATE — the key an effect wants
## out of [member StackItem.cost_paid], or [param fallback] when this
## resolution paid no such cost.
##
## The four keys in use: `_sacrificed_toughness` (Diamond Valley, Life
## Chisel), `_exiled_mana_value` (Necropolis), `_discarded_types` (Land's
## Edge); `_sacrificed_power`, `_exiled_name` and `_discarded_name` ride
## along for the next card that wants them.
##
## THIS IS PER ACTIVATION, which is the whole reason it is a method and not
## a look in `source.memory`: the record belongs to the object on the stack,
## not to the permanent that put it there, and every one of those four cards
## has a cheap enough cost to have two activations waiting at once. See
## [member StackItem.cost_paid].
func cost_paid(key: String, fallback: Variant = 0) -> Variant:
	return _resolving_cost.get(key, fallback)


## Context of THIS triggered occurrence, not the source's later state.
func trigger_context(source: CardInstance = null) -> Dictionary:
	if _resolving_item == null or _resolving_item.kind != Mtg.StackKind.TRIGGER \
			or (source != null and _resolving_item.card != source):
		return {}
	return _resolving_item.cost_paid.get("_trigger_context", {})


## Is the question being asked right now part of a COST (CR 601.2h) rather
## than part of a resolution (CR 608)? Stamped on every [PlayerChoice] by the
## funnel: the two are held open by different machinery and wear different
## 1997 words. See the COST HOLD block above.
func is_paying_cost() -> bool:
	return _cost_source != ""


## File one answered mid-resolution question (docs/duel-todo.md §1.3).
## Called by the DecisionAgent funnel, never by cards.
## [param seat_wanted_it] is the asked seat's own
## [method DecisionAgent.wants_to_be_asked]: when it is true and the answer
## did NOT come from the player, the question goes on the unanswered ledger
## and into the log, because a decision taken on a human's behalf should be
## visible rather than invisible.
func record_choice(choice: PlayerChoice, seat_wanted_it := false) -> void:
	if _probing:
		choice.information = _probe_information.duplicate(true)
		# A probe exists ONLY to collect the questions: they go on the
		# resolution's list (which _preflight reads and the rewind then
		# clears) and nowhere else. No log line, no ledger, no signal —
		# none of this has happened yet.
		_rec(self, &"_resolving_choices")   # a search node's ask, unmade with it
		_resolving_choices.append(choice)
		return
	choice_log.append(choice)
	if _resolving_source != "":
		_resolving_choices.append(choice)
	if seat_wanted_it and not choice.answered_by_player:
		unanswered_choices.append(choice)
		# SIMPLIFIED (docs/ROADMAP.md, "A draw replacement asks OUTSIDE a
		# resolution"): a question the engine cannot hold open for a human
		# seat — one asked from a turn-based action, the draw step's Island
		# Sanctuary — is answered by the heuristic, so the engine says out
		# loud what it decided instead. A question asked INSIDE a resolution
		# is held open by the pre-flight (docs/duel-todo.md §1.3).
		# A card picked out of a HIDDEN place (a library search, a hand,
		# a face-down permanent) is the seat's own business: the line is
		# private to it and the table hears only the question (bug pass
		# 2026-10-03).
		var picked: CardInstance = choice.answer as CardInstance \
			if choice.kind == PlayerChoice.Kind.CARD and choice.answer is CardInstance else null
		var hidden := picked != null and (picked.face_down
			or picked.zone == Mtg.Zone.LIBRARY or picked.zone == Mtg.Zone.HAND)
		log_line("(decided for %s) %s" % [
			players[choice.pid].player_name, choice.describe()], null, "",
			choice.pid if hidden else -1,
			"(decided for %s) %s — a card" % [players[choice.pid].player_name,
				choice.prompt] if hidden else "")
	choice_requested.emit(choice)


## Only effects that explicitly authorize seeing these names call this API.
## Probes keep prior information on their question, never emit future reveals.
func reveal_information(viewer: int, title: String, names: Array) -> void:
	if viewer not in [-1, 0, 1]: return
	if _probing:
		_probe_information.append({"viewer": viewer, "title": title, "cards": names.duplicate()})
	else:
		information_revealed.emit(viewer, title, names.duplicate())


# ---------------------------------------------------------- turn structure --

## Give priority to the active player at the start of a step / after a
## resolution (CR 117.3a-b).
## The player who cast a spell, activated an ability (a mana ability
## included) or took a special action keeps priority afterward (CR
## 117.3c) — which is "the next time a player would receive priority"
## (CR 603.3) for every trigger the action fired, so a human seat's held
## trigger question (Relic Bind, as the enchanted artifact is tapped for
## mana) is put HERE, before the actor may act again.
##
## THE STATE-BASED SWEEP comes first, as in [method _open_priority]: CR
## 704.3 checks them whenever a player WOULD receive priority, and the
## actor keeping it is such a moment (Pack 9 F). The cost helpers run no
## check halfway through a payment, so until then a creature that paid
## its last +1/+1 counter as a cost stood at 0/0, and an Aura whose
## creature was sacrificed as a cost stayed attached to nothing, until the
## next priority was opened. Nothing else of [method _open_priority]
## applies: no damage window, and priority stays with the actor rather
## than going to the active player.
func _resume_priority(pid: int) -> void:
	# A human seat's creature the sweep would destroy with shields that
	# differ — the cost just paid left it lethal damage (Spike Feeder's
	# counter) — holds it first ([method RegenerationHold.hold_sweep]).
	if RegenerationHold.hold_sweep(self, {"kind": "sweep", "at": "resume", "pid": pid}):
		return
	check_state_based_actions()
	priority_player = pid
	_passes = 0
	if _hold_trigger_targets(pid):
		return
	if _announce_queued_targets(pid):
		return
	_emit_state()


## The queued BECAME_TARGET announcements go out as a player would receive
## priority, after every held trigger target is named; what they trigger
## may itself need a target named, so the hold is asked again. True when
## the duel is held on such a question.
func _announce_queued_targets(actor := -1) -> bool:
	if _target_announcements.is_empty():
		return false
	_flush_target_announcements()
	check_state_based_actions()
	return _hold_trigger_targets(actor)


func _open_priority() -> void:
	# CR 704.3: state-based actions are checked whenever a player WOULD
	# receive priority — this is that moment. Most mutation helpers already
	# check eagerly, but some turn-based actions (the end-of-combat and
	# end-step dooms) destroy permanents outside those paths, and their
	# fallout (orphaned auras, a creature at 0 toughness) must be swept
	# before anyone may respond. A human seat's creature it would destroy
	# with shields that differ (an "until end of combat" toughness ended)
	# holds it first ([method RegenerationHold.hold_sweep]).
	if RegenerationHold.hold_sweep(self, {"kind": "sweep", "at": "open"}):
		return
	check_state_based_actions()
	# CR 603.3: triggered abilities are put on the stack the next time a
	# player would receive priority — which is when a targeted trigger's
	# controller names its target (CR 603.3d). A human seat's question is
	# put HERE and holds the duel open; see the targeted-triggers block.
	if _hold_trigger_targets():
		return
	# Their targets (and a copy's) BECOME the targets now (CR 603.2).
	if _announce_queued_targets():
		return
	# THE DAMAGE-PREVENTION WINDOW (§6.8) sits exactly here, because
	# `Duel.hlp` puts it at the same moment: damage has been dealt and
	# nobody has had priority since. A no-op unless the fork is on and a
	# seat asked for the window.
	_maybe_open_damage_window()
	priority_player = active_player
	_passes = 0
	_emit_state()


## What happens as ANY step is left, the last step of the turn included:
## the pool empties (and burns), and the 1997 phase-end life check. Shared
## by [method _advance_step] and [method _end_turn] — the CLEANUP step
## passes the turn without going through _advance_step, so under the
## Fifth-Edition preset (whose END -> CLEANUP boundary is inside one phase)
## mana floated in the end step survived into the next turn unburned and a
## player below 0 lived to heal in the next upkeep (bug pass 2026-10-03).
func _close_step_boundary() -> void:
	# Mana pools empty at the end of each STEP (CR 500.4) — or, under the
	# 1997 ruleset, at the end of each PHASE, combat counting as one phase
	# that empties only when it is over (RulesOptions.pool_empties_on_attack;
	# the owner's ruling, 2026-08-31). MANA BURN, when switched on, is
	# charged on whichever boundary applies.
	if _pool_empties_now():
		var burns: Array[Dictionary] = []
		for p in players:
			if rules.mana_burn:
				var burned := p.mana_pool.total()
				if burned > 0:
					# LIFE LOSS, not damage: prevention and damage floors
					# do not apply. Do not use adjust_life here: its SBA
					# check would decide lethal before the other seat burns.
					# Apply/journal both losses before any announcement.
					_rec(p, &"life")
					p.life -= burned
					log_line("Mana Burn! %s loses %d life (life %d)" % [
						p.player_name, burned, p.life])
					burns.append({"player": p.id, "amount": burned})
			p.mana_pool.clear()
		# Pack 10 E3: a size that reads a life total (Serra Avatar) is
		# recomputed from the burned totals before anything hears the loss
		# and before the state-based check below judges its damage (CR
		# 604.3, 704.5f-g) — the same order adjust_life keeps.
		if not burns.is_empty():
			_refresh_after_life_change()
		for burn in burns:
			# Public fact, never a damage event. dispatch_event suppresses
			# presentation signals during speculative search as usual.
			dispatch_event(Mtg.EventType.MANA_BURN, burn)
			dispatch_event(Mtg.EventType.LIFE_LOST, burn)
		# A lethal burn is a state-based loss NOW (CR 514.3a performs them
		# in cleanup), not at the next turn's first priority (bug pass
		# 2026-10-03). Both seats have burned already, so this is one
		# simultaneous judgement. A no-op under the 1997 life fork, whose
		# check is the one just below.
		if not burns.is_empty():
			check_state_based_actions()
			if game_over:
				return
	# The 1997 ruleset checks for a dead player at PHASE boundaries; the
	# modern one has already done it continuously as a state-based action.
	#
	# AFTER THE BURN, NOT BEFORE, and the order is load-bearing under the
	# full 1997 preset (2026-09-02 audit): both rules fire on the SAME
	# boundary — the pool empties and burns there (manual p.176), the
	# lethal check runs there (p.174) — so checking first handed a player
	# burned below 0 a whole free phase at negative life. The manual's own
	# escape clause ("if you manage to gain back enough life ... before the
	# end of the phase") cannot rescue a mana burn either way, because the
	# burn IS the end of the phase. Each fork was right on its own; only
	# the two together were wrong, which is why no single-fork test saw it.
	if rules.life_checked_at_phase_end and _phase_ends_now():
		_check_lethal_life()


## Advance to the next step; runs turn-based actions and grants priority
## (or auto-advances for steps that have none — untap, cleanup).
func _advance_step() -> void:
	_rec_turn()   # the search journal, if one is running (see TURN_FIELDS)
	_close_step_boundary()
	if game_over:
		return
	# CR 514.3b: a cleanup step in which players received priority is
	# followed by ANOTHER cleanup step, not by the next turn — the hand
	# size, the damage and the "next cleanup step" triggers are all asked
	# again ([method _cleanup_triggers]).
	if _turn_steps[_step_index] == Mtg.Step.CLEANUP:
		_enter_step(_step_index)
		return
	# "Until the end of your next upkeep" (Halfdane) ends as the upkeep
	# step ends (CR 611.2b) — the effects created before this turn only.
	if _turn_steps[_step_index] == Mtg.Step.UPKEEP \
			and continuous.expire_end_of_upkeep_of(active_player, turn_number):
		recalculate()   # only when something actually ended
	# Leaving the end-of-combat step = the combat phase is over: "until
	# end of combat" effects expire NOW, not at cleanup (CR 700.5 — a
	# Jade Statue is a plain artifact again in the second main phase).
	if _turn_steps[_step_index] == Mtg.Step.COMBAT_END:
		continuous.expire_end_of_combat()
		attacks_without_tapping.clear()   # Johan's offer is per-combat
		# "Attacking"/"blocking" status ends with the combat PHASE, not at
		# the start of its last step (CR 506.4/511.3) — Desert's
		# end-of-combat ping must still find a legal attacking target.
		combat.clear()
		recalculate()
	# Skip blockers/damage when no attackers were declared.
	var next_index := _step_index + 1
	if _turn_steps[next_index] == Mtg.Step.COMBAT_BEGIN and skip_combat_this_turn:
		while _turn_steps[next_index] != Mtg.Step.MAIN2: next_index += 1
	if _turn_steps[_step_index] == Mtg.Step.DECLARE_ATTACKERS \
			and combat.attackers.is_empty():
		while _turn_steps[next_index] != Mtg.Step.COMBAT_END:
			next_index += 1
	# CR 510.5: there IS no first-strike damage step unless someone in
	# combat has first strike.
	if _turn_steps[next_index] == Mtg.Step.FIRST_STRIKE_DAMAGE \
			and not _has_first_strike_damage():
		next_index += 1
	if next_index >= _turn_steps.size():
		_end_turn()
		return
	_enter_step(next_index)


## The 1997 lethal-life check, run at a PHASE boundary rather than
## continuously (manual p.174: *"If a player has less than 1 life at the
## end of a phase... that player loses the duel. You can go below 0 life
## and not lose if you manage to gain back enough life to put you above 0
## before the end of the phase."*). Only reached when
## RulesOptions.life_checked_at_phase_end is on; poison is unaffected and
## still kills immediately through the normal state-based actions, which
## is what p.177 requires.
##
## Both players dying on the same boundary is a DRAW (manual p.168), not a
## race won by seat order.
func _check_lethal_life() -> void:
	if game_over:
		return
	var doomed: Array[int] = []
	for p in players:
		if p.life <= 0 and not p.has_lost and not p.cant_lose_to_life:
			doomed.append(p.id)
	if doomed.is_empty():
		return
	if doomed.size() >= players.size():
		# CR 104.4b — and this used to say the word "draw" in the log while
		# _lose handed the win to the other seat.
		draw_game("both duelists are at 0 or less life at the end of the phase")
		return
	_lose(doomed[0], "life total is 0 or less at the end of the phase")


## Does the boundary we are crossing right now empty the mana pools?
##
## Modern rules: every step boundary (CR 500.4). The 1997 ruleset: every
## PHASE boundary, with combat counting as ONE phase that empties only
## when it is over — the owner's ruling (2026-08-31) resolving the
## manual's p.176 wording. The end of the turn always empties, whichever
## ruleset is in force.
func _pool_empties_now() -> bool:
	return true if not rules.pool_empties_on_attack else _phase_ends_now()


## Is the step we are LEAVING the last one of its phase? (The end of the
## turn counts.) Shared by the two 1997 rules that key off phases rather
## than steps: the mana-pool emptying and the lethal-life check. The
## phases are the 1997 ones ([method Mtg.phase_of_1997]): the upkeep and
## the draw are a phase each (the owner's ruling of 2026-10-21, "as
## separate phases!"); until then the modern map lumped them into one, so
## mana floated in the upkeep was still there, unburned, in the draw step.
func _phase_ends_now() -> bool:
	var next_index := _step_index + 1
	if next_index >= _turn_steps.size():
		return true        # the turn is ending
	return Mtg.phase_of_1997(_turn_steps[_step_index]) \
		!= Mtg.phase_of_1997(_turn_steps[next_index])


## The untap step's turn-based actions (CR 502.2–502.3). True when done;
## FALSE when held open on a question a human seat must answer (the turn
## then waits on [member awaiting_choice], and [method answer_choice]
## re-runs this from the top with the answer parked — see the TURN-BASED
## hold block).
##
## Every decision is collected before anything is mutated, which is what
## makes the re-run safe:
## - "You may choose not to untap this during your untap step" (Old Man
##   of the Sea, Rubinia Soulsinger, Preacher, Tawnos's Coffin …) is the
##   controller's call, asked per tapped permanent in the 1997 game's own
##   two-line form (`@ISLAND_FISH_JASCONIUS`: *"Untap Island Fish."* /
##   *"Don't untap."*), the heuristic being "stay tapped while it is
##   sustaining a leash or a remembered effect".
## - Under an untap CAP (Smoke: *"players can't untap more than one
##   creature during their untap steps"*, Winter Orb's land, Damping
##   Field's artifact) WHICH permanent untaps is the controller's choice
##   too — *"PROCESSING Smoke: Select creature to untap."* — and a
##   permanent of two capped kinds (an artifact creature under both Smoke
##   and Damping Field) counts against both.
## The turn's BEGINNING, before its untap step (CR 502 lists the untap step
## first, but "if you would begin your turn" is an event of its own): the
## one replacement effect the pool has for it is Time Vault's "if you
## would begin your turn while this artifact is tapped, you may skip that
## turn instead. If you do, untap this artifact" (CardData.
## skips_turn_to_untap, CR 614.10). Each tapped one the active player
## controls asks in battlefield order — `@TIME_VAULT`'s two lines, "Play
## this turn." / "Skip this turn to untap." — through the turn-based hold,
## so a human seat is held on it like an untap-step question; the first
## "skip" ends the asking, because a turn once skipped is no longer
## beginning and no further replacement can apply to it (CR 616.1;
## Duel.hlp: "You cannot untap multiple Time Vaults by skipping the same
## turn"). The heuristic's answer is the 1997 one: skip one turn in five
## (`card_time_vault`, 0x420280 — decompiled), rolled on game.rng so a
## seeded duel repeats it. A Titania's Song has silenced the clause.
##
## Returns TRUE when the turn goes on into its untap step; FALSE when HELD
## on a question (answer_choice re-runs this from the top), or when the
## turn was skipped whole and the next one has been entered.
func _begin_turn() -> bool:
	_begin_cost_choices()
	var pid := active_player
	# "You skip your next turn" (Chronatog, CR 614.10): the turn that would
	# begin is replaced by nothing, the next one follows. Applied BEFORE
	# Time Vault's optional replacement — the affected player's CR 616.1
	# order, and never a worse one for them: a Vault still tapped is asked
	# again as their next turn begins, while spending this turn on the
	# Vault would leave the skip pending for that next turn as well.
	if players[pid].turns_to_skip > 0:
		_rec(players[pid], &"turns_to_skip")
		players[pid].turns_to_skip -= 1
		_skip_turn()
		return false
	for inst in players[pid].battlefield:
		if not inst.data.skips_turn_to_untap or not inst.tapped \
				or inst.cur_abilities_silenced:
			continue
		var name := inst.data.card_name
		var labels: Array[String] = ["Play this turn.", "Skip this turn to untap."]
		var q := _turn_question(pid, name, PlayerChoice.Kind.OPTION,
			"Skip this turn to untap %s?" % name)
		q.options = labels
		if _hold_cost_choice(q, {"kind": "begin_turn"}):
			return false
		# The heuristic's one-in-five is rolled only once the seat is NOT
		# held: a held human seat re-runs this from the top on every
		# answer, and a roll above the hold moved game.rng once per re-run
		# — a seeded duel would then roll a different stream depending on
		# whether a human sat here (CONTRIBUTING.md rule 7; 2026-09-02).
		var hint := 1 if rng.randi() % 5 == 0 else 0
		q.hint = hint
		if _ask_turn_option(pid, name, labels, q.prompt, hint) != 1:
			continue
		untap_permanent(inst)
		_skip_turn()
		return false
	_release_hand_locks(pid)   # "until your next turn" — it is here
	for entry in next_turn_statics.duplicate():
		# pid -1: "next turn" whoever's it is — the first turn that actually
		# BEGINS, so it is placed after the skips above (a skipped turn does
		# not happen, CR 614.10) and an extra turn counts (CR 500.7).
		if int(entry.pid) == pid or int(entry.pid) < 0:
			_rec(self, &"next_turn_statics")
			next_turn_statics.erase(entry)
			continuous.add_floating_static(entry.source, entry.ability)
	if _pending_extra_turn_loss != null:
		var trigger := TriggeredAbility.new(Mtg.EventType.END_STEP_START,
			_extra_turn_lose, "At this extra turn's end step, you lose the game.",
			_extra_turn_end.bind(turn_number, pid))
		schedule_delayed_trigger(trigger, pid, _pending_extra_turn_loss)
		_rec(self, &"_pending_extra_turn_loss")
		_pending_extra_turn_loss = null
	return true


## Apply [param ability] (from [param source]) as a floating static for
## the whole of a later turn: [param pid]'s next turn ("during target
## player's next turn" — False Peace, Taunt), or, with [param pid] -1, the
## NEXT TURN that actually begins, whoever's it is ("this turn and next
## turn" — Peace Talks): a skipped turn is not it (CR 614.10) and an extra
## turn taken next is (CR 500.7). Added as that turn begins, after its
## skip replacements ([method _begin_turn]).
func queue_next_turn_static(pid: int, source: CardInstance, ability: StaticAbility) -> void:
	_rec(self, &"next_turn_statics")
	next_turn_statics.append({"pid": pid, "source": source, "ability": ability})


func add_extra_turn(pid: int, lose_at_end: CardInstance = null) -> void:
	_rec(self, &"extra_turns")
	_rec(self, &"extra_turn_losses")
	var shifted := {}
	for index in extra_turn_losses: shifted[int(index) + 1] = extra_turn_losses[index]
	if lose_at_end != null: shifted[0] = lose_at_end
	extra_turn_losses = shifted
	extra_turns.push_front(pid) # CR 500.7: most recently created turn first.


static func _extra_turn_end(g: MtgGame, _s: CardInstance, e: GameEvent, turn: int, pid: int) -> bool:
	return g.turn_number == turn and int(e.data.player) == pid


## The loss names the card that granted the turn — Last Chance or Final
## Fortune — the delayed trigger's source (CR 603.7d).
static func _extra_turn_lose(g: MtgGame, s: CardInstance, e: GameEvent) -> void:
	g.lose_game(int(e.data.player), s.data.card_name if s != null else "Last Chance")


## Skip the turn that was about to begin: proceed past it as though it did
## not exist (CR 500.9) — no untap step, no upkeep, no draw, no cleanup,
## and no turn's-end bookkeeping either, since the player's "last turn"
## (Arboria) is still the one they actually took. The turn after it
## follows as it would have (an extra turn queued behind it is next).
func _skip_turn() -> void:
	log_line("%s skips the turn" % players[active_player].player_name)
	_next_turn()


func skip_untap_during_next_step(inst: CardInstance, pid: int) -> void:
	if not is_present(inst) or inst.skip_untap_for.has(pid): return
	_rec(inst, &"skip_untap_for")
	inst.skip_untap_for.append(pid)


# ------------------------------------------------ turn structure (Pack 8 E8) --

## "You skip your next turn" (Chronatog): [param count] more of
## [param pid]'s turns are skipped, the next one first. "Skip" is a
## replacement (CR 614.10: "instead of taking that turn, do nothing"), so
## the turn does not happen at all — no untap, upkeep, draw or cleanup, and
## nothing scheduled for that player's "next turn" fires (614.10a: it waits
## for one that is not skipped); two such effects skip the next two.
## Consumed as the turn would begin ([method _begin_turn]); the turn after
## it follows as usual, an extra turn queued behind it included.
func skip_next_turn(pid: int, count := 1) -> void:
	if count <= 0:
		return
	_rec(players[pid], &"turns_to_skip")
	players[pid].turns_to_skip += count
	log_line("%s will skip their next turn" % players[pid].player_name, null, "", pid)


## "You skip your next untap step" (Avizoa): [param count] more of
## [param pid]'s untap steps are skipped (CR 614.10, 614.10a). A skipped
## untap step does nothing at all — nothing phases (CR 702.26m), nothing
## untaps, and "your next untap step" effects wait for one that happens —
## but the turn still began, so summoning sickness ends and the land drop
## resets ([method _turn_start_sweep]). The STATIC skip (Sands of Time's
## "each player skips their untap step") is [member MtgPlayer.skips_untap_step],
## written by a static on every recalculation.
func skip_next_untap_step(pid: int, count := 1) -> void:
	if count <= 0:
		return
	_rec(players[pid], &"skip_untap_steps")
	players[pid].skip_untap_steps += count
	log_line("%s will skip their next untap step" % players[pid].player_name,
		null, "", pid)


## "During your next untap step, as you untap your permanents, return this
## land to its owner's hand" (Undiscovered Paradise): run [param action]
## (`func(game: MtgGame) -> void`) during [param pid]'s next untap step
## that actually happens — a skipped one does not count (CR 614.10a) — as
## that player's permanents untap (CR 502.3): after the untap, in the same
## turn-based action, with no priority (502.4). With [param source] the
## action is ABOUT that permanent and is dropped unless the very same
## object is still there and phased in (CR 400.7, 702.26b). The action
## outlives whatever scheduled it.
func schedule_untap_step_action(pid: int, action: Callable,
		source: CardInstance = null) -> void:
	_rec(self, &"_untap_actions")
	_untap_actions.append({"player": pid, "action": action,
		"source": source.id if source != null else -1,
		"stamp": source.layer_timestamp if source != null else -1})


## The untap step as the turn machinery ENTERS it — once per turn that
## begins (from [method _enter_step], and from the replay of a held
## "begin your turn" question). Everything the step does exactly once sits
## here, around [method _untap_step]'s own decisions, which may be HELD on a
## question and re-run (answer_choice, kind "untap") without repeating any
## of this:
## 0. the pre-untap census — Power Surge counts what was untapped AS THE
##    TURN BEGAN, before anything phases or untaps, and whether or not the
##    step happens;
## 1. a SKIPPED untap step (Sands of Time, Avizoa — CR 614.10) does nothing:
##    no phasing (702.26m), no untapping, and no "until your next untap
##    step" effect ends (614.10a). The turn's own beginning still happens
##    ([method _turn_start_sweep]);
## 2. otherwise: "until your next untap step" effects end (Orcish Farmer),
##    then the phasing (CR 502.1, [method _phasing_step]), then the untap
##    itself (502.3) — and no priority in it (502.4).
func _run_untap_step() -> void:
	var pid := active_player
	# CR 502.4 / 503.1a: nobody gets priority in the untap step, so whatever
	# triggers in it (a phase-in, an untap) WAITS and goes on the stack with
	# the upkeep's own triggers as ONE batch — see _flush_upkeep_batch.
	_freeze_stack()
	_take_untap_census(pid)
	if _untap_step_skipped(pid):
		log_line("%s skips their untap step" % players[pid].player_name, null, "", pid)
		_turn_start_sweep(pid)
		recalculate()
		_advance_step()
		return
	continuous.expire_untap_of(pid)
	recalculate()
	_phasing_step(pid)
	if game_over:
		return
	if _untap_step():
		_advance_step()   # no priority in untap (CR 502.4)


## Is [param pid]'s untap step replaced away (CR 614.10)? A pending one-shot
## (Avizoa) or the static skip (Sands of Time). When both want the same
## step the one-shot is spent on it — the affected player's CR 616.1 order,
## and never a worse one: kept, it would only skip a later step as well.
func _untap_step_skipped(pid: int) -> bool:
	var p := players[pid]
	if p.skip_untap_steps > 0:
		_rec(p, &"skip_untap_steps")
		p.skip_untap_steps -= 1
		return true
	return p.skips_untap_step


## Power Surge counts what is untapped AS THE TURN BEGINS, which is before
## the untap step unties — or phases — anything: the whole "tap out or
## burn" bargain of the card (2026-09-17). Taken once, by
## [method _run_untap_step], before the phasing; a held untap step re-runs
## [method _untap_step] but not this.
func _take_untap_census(pid: int) -> void:
	var standing := 0
	for inst in players[pid].battlefield:
		if inst.is_land() and not inst.tapped:
			standing += 1
	_rec(players[pid], &"untapped_lands_at_turn_start")
	players[pid].untapped_lands_at_turn_start = standing


## What BEGINNING [param pid]'s turn does to the permanents — run by the
## untap step, and by a skipped one too, because a skipped untap step is
## not a skipped turn:
## - summoning sickness ends for everything [param pid] controls, the
##   phased-out ones included (CR 302.6 asks only for control since the
##   turn began, and phasing never interrupts control, 702.26d);
## - Wall of Dust's "can't attack during its controller's next turn"
##   becomes this turn's ban, and last turn's ends;
## - "attacked this turn" and "could attack this turn" are per-TURN state
##   and expire for every permanent, not just the active player's — Berserk,
##   Clockwork Beast and Lurker read them about the OTHER player's creatures;
##   cleared here rather than at cleanup because Goblin Rock Sled reads them
##   at the end step;
## - the land drop resets.
func _turn_start_sweep(pid: int) -> void:
	var mine: Array[CardInstance] = []
	mine.append_array(players[pid].battlefield)
	mine.append_array(players[pid].phased_out)
	var everyone: Array[CardInstance] = []
	everyone.append_array(all_battlefield())
	everyone.append_array(phased_out_permanents())
	if undo_log != null:
		for inst in everyone:
			for field in UNTAP_INSTANCE_FIELDS:
				undo_log.record(inst, field, inst.get(field))
		_rec(players[pid], &"lands_played_this_turn")
	for inst in mine:
		inst.summoning_sick = false
		inst.cant_attack_this_turn = inst.cant_attack_next_turn
		inst.cant_attack_next_turn = false
	for inst in everyone:
		inst.attacked_this_turn = false
		inst.could_attack_this_turn = false
	players[pid].lands_played_this_turn = 0


## Run [param pid]'s due [method schedule_untap_step_action] entries, as
## that player's permanents untap.
func _run_untap_actions(pid: int) -> void:
	if _untap_actions.is_empty():
		return
	var due: Array[Dictionary] = []
	var still: Array[Dictionary] = []
	for entry in _untap_actions:
		if int(entry["player"]) == pid:
			due.append(entry)
		else:
			still.append(entry)
	if due.is_empty():
		return
	_rec(self, &"_untap_actions")
	_untap_actions = still
	for entry in due:
		var source_id := int(entry["source"])
		if source_id >= 0:
			var source := find_instance(source_id)
			if not is_present(source) or source.layer_timestamp != int(entry["stamp"]):
				continue   # gone, back as a new object, or phased out
		(entry["action"] as Callable).call(self)
		if game_over:
			return


## The prompt of the upkeep batch's ordering question (one per pick).
const TRIGGER_ORDER_PROMPT := "Which of your triggered abilities resolves first?"


## THE UPKEEP'S TRIGGER BATCH (CR 503.1a): "any abilities that triggered
## during the untap step and any abilities that triggered at the beginning
## of the upkeep are put onto the stack before the active player gets
## priority; the order in which they triggered doesn't matter." The untap
## step froze the stack ([method _run_untap_step]); everything that
## triggered since — the untap step's phase-ins and untaps, the upkeep's
## own triggers, anything a state-based action or a glyph tick raised on
## the way — waits in [member _waiting_triggers] and goes on here as ONE
## batch: the active player's first, then the other's (APNAP, CR 603.3b),
## each player putting their own on in the order THEY choose — Warping
## Wurm's phase-in counter before its "phases out unless you pay".
##
## A seat whose share MIXES the two moments — something that triggered in
## the untap step and something at the beginning of the upkeep, the order
## the engine used to force (untap step's under the upkeep's) — is asked,
## one pick at a time, which of its triggers resolves first
## ([constant TRIGGER_ORDER_PROMPT]); the hint, which is what the heuristic
## and the AI answer, is the one that triggered first (so a phase-in
## resolves before the upkeep trigger it came back for). A human seat is
## HELD on each pick through the turn-based hold (kind "upkeep_batch"):
## every pick is asked before anything goes on the stack, so the replay is
## safe. A share from ONE moment keeps the order it triggered in, unasked —
## the convention every other simultaneous batch in this engine follows
## ([method _unfreeze_stack], [method dispatch_event]).
## [param untap_raised]: how many of [member _waiting_triggers] were waiting
## as the upkeep began (they triggered in the untap step). Returns false
## while held, true once the batch is on the stack (targets are named as
## each goes on, CR 603.3d — [method _push_trigger]).
func _flush_upkeep_batch(untap_raised: int) -> bool:
	if not _stack_frozen:
		return true
	_begin_cost_choices()
	var plan: Array[StackItem] = []
	for seat in [active_player, opponent_of(active_player)]:
		var own: Array[StackItem] = []
		var from_untap := false
		var from_upkeep := false
		for i in _waiting_triggers.size():
			var item := _waiting_triggers[i]
			if item.controller != seat:
				continue
			own.append(item)
			if i < untap_raised:
				from_untap = true
			else:
				from_upkeep = true
		if not (from_untap and from_upkeep):
			plan.append_array(own)   # one moment: the order they triggered in
			continue
		var resolving := _order_own_triggers(seat, own, untap_raised)
		if resolving.size() != own.size():
			return false   # held on this seat's question
		# The one that resolves FIRST goes on the stack LAST.
		resolving.reverse()
		plan.append_array(resolving)
	for item in _waiting_triggers:   # a seat neither player holds: as fired
		if not plan.has(item):
			plan.append(item)
	if undo_log != null:
		_rec(self, &"_stack_frozen")
		_rec(self, &"_waiting_triggers")
	_stack_frozen = false
	_waiting_triggers = []
	for item in plan:
		_push_trigger(item)
	return true


## [param seat]'s own [param items] in the order they will RESOLVE, asked
## pick by pick (CR 603.3b). An EMPTY array (with items given) means the
## seat is held on its question.
func _order_own_triggers(seat: int, items: Array[StackItem],
		untap_raised: int) -> Array[StackItem]:
	var left: Array[StackItem] = items.duplicate()
	var order: Array[StackItem] = []
	while left.size() > 1:
		var labels: Array[String] = []
		for item in left:
			var label := item.description
			for other in left:
				if other != item and other.description == item.description:
					label += " (#%d)" % (item.card.id if item.card != null else 0)
					break
			labels.append(label)
		# The hint: the one that triggered first ([member _waiting_triggers]
		# keeps firing order — the untap step's before the upkeep's).
		var q := _turn_question(seat, "Triggered abilities", PlayerChoice.Kind.OPTION,
			TRIGGER_ORDER_PROMPT)
		q.options = labels
		q.hint = 0
		if _hold_cost_choice(q, {"kind": "upkeep_batch", "untap_raised": untap_raised}):
			return []
		var pick := clampi(_ask_turn_option(seat, "Triggered abilities", labels,
			TRIGGER_ORDER_PROMPT, 0), 0, left.size() - 1)
		order.append(left[pick])
		left.remove_at(pick)
	order.append_array(left)
	return order


func _untap_step() -> bool:
	_begin_cost_choices()
	var pid := active_player
	var mine := players[pid].battlefield
	# ---- 0. (the pre-untap census and the phasing ran once, before this:
	#         _run_untap_step — this part may be held and re-run) -----------
	# ---- 0b. "Choose artifact, creature, or land ... untap only permanents
	#          of the chosen type this step" (Storage Matrix — Pack 10 E9,
	#          CR 502.3): one question per effect, before anything else is
	#          worked out; a tapped permanent then untaps only if it is of
	#          EVERY chosen kind (an artifact land counts for either), and
	#          the may-skip question and the caps apply to what is left.
	#          Nothing tapped that could untap: nothing to ask. --------------
	var only_kinds: Array[String] = []
	if not untap_kind_choices.is_empty():
		var tapped_of := {"artifact": 0, "creature": 0, "land": 0}
		var any_tapped := false
		for inst in mine:
			if not inst.tapped or inst.skip_next_untap or inst.skip_untaps > 0 \
					or inst.skip_untap_for.has(pid) or inst.cur_skips_untap \
					or glyph_holds(inst):
				continue
			any_tapped = true
			for kind in _untap_kinds(inst):
				if tapped_of.has(kind):
					tapped_of[kind] = int(tapped_of[kind]) + 1
		if any_tapped:
			# The default: the kind the seat has most of tapped — lands on a
			# tie, then creatures (its own public permanents).
			var kind_hint := 2
			for k in [1, 0]:
				if int(tapped_of[UNTAP_KINDS[k]]) > int(tapped_of[UNTAP_KINDS[kind_hint]]):
					kind_hint = k
			for source_id in untap_kind_choices:
				var source_name := String(untap_kind_choices[source_id])
				var labels: Array[String] = UNTAP_KIND_LABELS.duplicate()
				var kind_q := _turn_question(pid, source_name, PlayerChoice.Kind.OPTION,
					"Untap only artifacts, creatures, or lands this step?")
				kind_q.options = labels
				kind_q.hint = kind_hint
				if _hold_cost_choice(kind_q, {"kind": "untap"}):
					return false
				only_kinds.append(UNTAP_KINDS[clampi(_ask_turn_option(pid, source_name,
					labels, kind_q.prompt, kind_hint), 0, UNTAP_KINDS.size() - 1)])
	# ---- 1. classify, mutating nothing --------------------------------
	var eligible: Array[CardInstance] = []   # untaps unless a cap says no
	var may_stay: Array[CardInstance] = []   # tapped, "may choose not to"
	for inst in mine:
		if inst.skip_next_untap or inst.skip_untaps > 0 or inst.skip_untap_for.has(pid):
			continue   # Barl's Cage one-shots, Telekinesis-style locks
		if glyph_holds(inst):
			continue   # "doesn't untap while it has a glyph counter"
			           # (Glyph of Delusion; the counters tick down at its
			           # controller's upkeep)
		if inst.cur_skips_untap:
			continue   # Meekstone-style locks
		if inst.tapped and not only_kinds.is_empty():
			var of_kinds := true
			for kind in only_kinds:
				if not _untap_kinds(inst).has(kind):
					of_kinds = false
			if not of_kinds:
				continue   # not of the type chosen for Storage Matrix (0b)
		# "You may choose not to untap" is the permanent's own static
		# ability: one that lost all abilities (Humility) has none (CR
		# 613.1f, Pack 9 bug pass h4-3) and simply untaps.
		if inst.data.may_skip_untap and inst.tapped and not inst.cur_abilities_silenced:
			may_stay.append(inst)
		else:
			eligible.append(inst)
	# ---- 2. the questions (each may hold the step) --------------------
	for inst in may_stay:
		var name := inst.data.card_name
		var labels: Array[String] = ["Untap %s." % name, "Don't untap."]
		var hint := 0 if not _is_sustaining(inst) else 1
		for ability in inst.cur_mana_abilities:
			if int(ability.produces[0][1]) == 0 and ability.any_number_counter_kind != "" \
					and int(inst.counters.get(ability.any_number_counter_kind, 0)) < 2:
				hint = 1   # bank storage fuel; the player may always choose otherwise
		var q := _turn_question(pid, name, PlayerChoice.Kind.OPTION,
			"Untap %s?" % name)
		q.options = labels
		q.hint = hint
		if _hold_cost_choice(q, {"kind": "untap"}):
			return false
		if _ask_turn_option(pid, name, labels, q.prompt, hint) == 0:
			eligible.append(inst)
	var untapping: Array[CardInstance] = []
	var chosen_of := {}   # capped kind -> how many chosen to untap
	var capped: Array[CardInstance] = []
	for inst in eligible:
		var under_cap := false
		for kind in _untap_kinds(inst):
			if int(untap_caps.get(kind, -1)) >= 0:
				under_cap = true
		if under_cap and inst.tapped:
			capped.append(inst)
		else:
			untapping.append(inst)
	# The broadest cap is asked FIRST (Pack 9 E8): under Static Orb and
	# Smoke the player may spend both picks on lands, never forced onto a
	# creature by the narrower lock's question coming first; each pick
	# still counts against every kind it belongs to.
	for kind in ["permanent", "creature", "land", "artifact"]:
		var cap: int = int(untap_caps.get(kind, -1))
		if cap < 0:
			continue
		var lock := String(untap_cap_sources.get(kind, ""))
		while int(chosen_of.get(kind, 0)) < cap:
			var candidates: Array[CardInstance] = []
			for inst in capped:
				if untapping.has(inst) or not _untap_kinds(inst).has(kind):
					continue
				var room := true
				for other in _untap_kinds(inst):
					var other_cap: int = int(untap_caps.get(other, -1))
					if other_cap >= 0 \
							and int(chosen_of.get(other, 0)) >= other_cap:
						room = false
				if room:
					candidates.append(inst)
			if candidates.is_empty():
				break
			var prompt := "Select %s to untap." % kind
			var pick_q := _turn_question(pid, lock, PlayerChoice.Kind.CARD,
				prompt)
			pick_q.candidates = candidates
			if _hold_cost_choice(pick_q, {"kind": "untap"}):
				return false
			var pick := _ask_turn_card(pid, lock, candidates, prompt)
			untapping.append(pick)
			for other in _untap_kinds(pick):
				if int(untap_caps.get(other, -1)) >= 0:
					chosen_of[other] = int(chosen_of.get(other, 0)) + 1
	# ---- 3. commit ----------------------------------------------------
	var just_untapped: Array[CardInstance] = []
	if undo_log != null:
		# The sweep writes seven fields on every permanent on the table —
		# both seats', because "attacked this turn" is per-TURN state that
		# expires for everyone (below).
		for inst in all_battlefield():
			for field in UNTAP_INSTANCE_FIELDS:
				undo_log.record(inst, field, inst.get(field))
	for inst in mine:
		if inst.skip_next_untap:       # Barl's Cage one-shots
			inst.skip_next_untap = false
		elif inst.skip_untaps > 0:     # Telekinesis-style multi-turn locks
			inst.skip_untaps -= 1
		var wind := inst.cur_wind_untap_replacement and int(inst.counters.get("wind", 0)) > 0
		if untapping.has(inst) and inst.tapped and wind:
			var removed := int(inst.counters.get("wind", 0))
			_rec(inst, &"counters")
			inst.counters.erase("wind")
			_counter_removal_event(inst, "wind", removed)
		elif untapping.has(inst):
			if inst.tapped:
				just_untapped.append(inst)
				_rec(inst, &"untap_sequence")
				inst.untap_sequence += 1
			if undo_log != null: _rec(inst, &"tapped")
			inst.tapped = false
	# The named player's step consumes the duration even if the creature
	# changed sides or is phased out. Other players' untaps do not consume it.
	for inst in all_battlefield() + players[0].phased_out + players[1].phased_out:
		if inst.skip_untap_for.has(pid):
			_rec(inst, &"skip_untap_for")
			inst.skip_untap_for.erase(pid)
	# Summoning sickness, Wall of Dust's ban, the per-turn attack flags and
	# the land drop: the turn's beginning, shared with a SKIPPED untap step
	# (which must still do all of it — CR 302.6).
	_turn_start_sweep(pid)
	# "As you untap your permanents" (Undiscovered Paradise, CR 502.3).
	_run_untap_actions(pid)
	if game_over:
		return true
	recalculate()   # untapping re-enables Castle-style statics
	for woken in just_untapped:
		dispatch_event(Mtg.EventType.BECAME_UNTAPPED,
			{"instance": woken, "controller": woken.controller_id})
	return true


## The end-of-combat step's turn-based actions, as the step begins: the
## basilisk gaze's condemned creatures die (CR 511-era "at end of combat"),
## before combat state clears, then the delayed end-of-combat actions run.
## One call, so [RegenerationHold] probes exactly what the step does.
func _end_of_combat_turn_action() -> void:
	for doomed_id in _end_of_combat_doom:
		var doomed := find_instance(doomed_id)
		if doomed != null and doomed.zone == Mtg.Zone.BATTLEFIELD \
				and doomed.layer_timestamp == int(_end_of_combat_doom_stamps.get(doomed_id, doomed.layer_timestamp)):
			destroy(doomed, true)
	_end_of_combat_doom.clear()
	_end_of_combat_doom_stamps.clear()
	# Delayed end-of-combat ACTIONS (Glyph of Doom). Taken as a
	# snapshot so an action that schedules another does not loop.
	var pending := _end_of_combat_actions.duplicate()
	_end_of_combat_actions.clear()
	for action in pending:
		action.call(self)


## The end step's turn-based actions, as the step begins: the delayed
## dooms, then the delayed tokens, then the delayed actions. One call, so
## [RegenerationHold] probes exactly what the step does.
func _end_step_turn_action() -> void:
	# Delayed "destroy it at the beginning of the next end step"
	# (Berserk, Stone Giant, Glyph of Destruction).
	for doomed_id in _end_step_doom:
		var doomed := find_instance(doomed_id)
		if doomed == null or doomed.zone != Mtg.Zone.BATTLEFIELD:
			continue
		# CR 400.7: the object the doom named, not a later one
		# wearing its id (bounced and replayed this turn).
		if doomed.layer_timestamp != int(_end_step_doom_stamps.get(doomed_id, doomed.layer_timestamp)):
			continue
		# Berserk's intervening "if it attacked this turn" is
		# checked HERE, when the delayed trigger goes off.
		if _end_step_doom_if_attacked.has(doomed_id) \
				and not doomed.attacked_this_turn:
			continue
		if _end_step_doom_unless_attacked.has(doomed_id) \
				and doomed.attacked_this_turn:
			continue
		if _end_step_doom_sacrifice.has(doomed_id):
			# "Sacrifice it": only by a sacrificer who controls it
			# now (CR 603.7d, 701.17a) — a stolen one stays.
			var by: Array = _end_step_doom_sacrifice[doomed_id]
			if by.has(-1) or by.has(doomed.controller_id):
				sacrifice_permanent(doomed)   # "sacrifice", not "destroy"
		else:
			destroy(doomed, true)
	_end_step_doom.clear()
	_end_step_doom_stamps.clear()
	_end_step_doom_sacrifice.clear()
	_end_step_doom_if_attacked.clear()
	_end_step_doom_unless_attacked.clear()
	# Delayed token creation (Rukh Egg).
	var pending := _end_step_tokens.duplicate()
	_end_step_tokens.clear()
	for entry in pending:
		create_token(int(entry["controller"]), entry["data"])
	# Delayed end-step ACTIONS that outlive their source (Rakalite).
	var end_actions := _end_step_actions.duplicate()
	_end_step_actions.clear()
	for action in end_actions:
		action.call()


func _enter_step(index: int) -> void:
	_rec_turn()   # the search journal, if one is running (see TURN_FIELDS)
	_step_index = index
	var step := current_step()
	# THE LOOP LIMIT counts per step: a new step starts clean.
	loop_steps = 0
	loop_stopped_by = -1
	# "The first card they draw in each of their draw steps" counts per
	# STEP, so the counter resets on every boundary (CR 614 context).
	for seat in players:
		seat.draws_this_step = 0
	match step:
		Mtg.Step.UNTAP:
			# The turn BEGINS before its first step, and one replacement
			# effect can apply to that — "if you would begin your turn
			# while this artifact is tapped, you may skip that turn
			# instead" (Time Vault, CR 614.10). Held on its question, or
			# the turn was skipped whole and the next one has already
			# begun: either way nothing more happens here.
			if not _begin_turn():
				return
			# Turn-based actions (CR 502): the census, a skipped step,
			# phasing, untap everything, clear sickness and per-turn combat
			# bookkeeping — unless the step is HELD on one of its
			# questions, in which case answer_choice re-runs _untap_step.
			_run_untap_step()
		Mtg.Step.UPKEEP:
			# What waits now triggered in the UNTAP STEP (the stack has been
			# frozen since it began); everything from here on triggered at
			# the beginning of the upkeep — see _flush_upkeep_batch.
			var untap_raised := _waiting_triggers.size()
			for p in players:
				for card in p.exile:
					if card.exile_play_until_upkeep_of == active_player:
						_rec(card, &"exile_playable_by")
						_rec(card, &"exile_play_until_upkeep_of")
						card.exile_playable_by = -1
						card.exile_play_until_upkeep_of = -1
			# "Until your next upkeep" ends HERE (CR 611.2b) — before the
			# glyph tick and before any upkeep trigger goes on the stack,
			# so an artifact Xenic Poltergeist animated last turn is a
			# plain artifact again by the time anything can look at it.
			continuous.expire_upkeep_of(active_player)
			_expire_damage_effects_upkeep_of(active_player)
			recalculate()
			check_state_based_actions()
			# "At the beginning of your upkeep, remove a glyph counter from
			# this creature" (Glyph of Delusion). A turn-based tick, so it
			# needs no permanent to carry the granted ability.
			for inst in players[active_player].battlefield:
				var glyphs: int = int(inst.counters.get("glyph", 0))
				if glyphs <= 0 or not glyph_holds(inst):
					continue
				_rec(inst, &"counters")
				if glyphs == 1:
					inst.counters.erase("glyph")
				else:
					inst.counters["glyph"] = glyphs - 1
				log_line("%s loses a glyph counter" % inst.data.card_name)
				_counter_removal_event(inst, "glyph", 1)
			# ECHO'S CLOCK (CR 702.30a, Pack 10 E1): this upkeep has begun.
			# Counted HERE, after the "until your next upkeep" expiries
			# above: a permanent those hand back now came under its
			# controller's control before this count, so it owes echo at
			# this upkeep and not again at the next.
			_rec(players[active_player], &"upkeeps_begun")
			players[active_player].upkeeps_begun += 1
			dispatch_event(Mtg.EventType.UPKEEP_START, {"player": active_player})
			# CR 503.1a: the untap step's triggers and the upkeep's go on
			# the stack together, ordered by their controllers — which may
			# HOLD on a human seat's ordering question.
			if not _flush_upkeep_batch(untap_raised):
				return
			_open_priority()
		Mtg.Step.DRAW:
			# Pack 10 E11: a question the draw step's replacements ask
			# (Island Sanctuary, Abundance, Fasting, Breathstealer's
			# Crypt) is HELD for a human seat like the untap step's — the
			# step is probed first and re-run once the answer is parked.
			_begin_cost_choices()
			if _hold_draw_step(active_player):
				return
			var outer_turn := _turn_source
			_turn_source = DRAW_STEP_SOURCE
			var skipped := _draw_step_turn_action(active_player)
			_turn_source = outer_turn
			if _cost_answers > 0:
				# An answer the real run did not take must not wait in the
				# mailbox for the next draw step's question.
				for seat_agent in agents:
					seat_agent.end_resolution(DRAW_STEP_SOURCE)
				_cost_answers = 0
				_cost_values.clear()
			if skipped:
				_advance_step()
				return
			if game_over:
				return
			# Howling Mine et al. hook in here, after the normal draw.
			dispatch_event(Mtg.EventType.DRAW_STEP, {"player": active_player})
			_open_priority()
		Mtg.Step.COMBAT_BEGIN:
			# "At the beginning of combat on your turn ..." (Battering Ram,
			# Johan). Dispatched before attackers are declared, which is the
			# window both cards need.
			dispatch_event(Mtg.EventType.COMBAT_START, {"player": active_player})
			_open_priority()
		Mtg.Step.DECLARE_ATTACKERS:
			combat.clear()
			_first_strike_ids.clear()
			awaiting_attackers = true
			_emit_state()
		Mtg.Step.DECLARE_BLOCKERS:
			# An attacker that died in the declare-attackers step keeps its
			# combat entry only until its own dies-trigger has resolved
			# (Abu Ja'far reads it — see CombatState.block_illegality); the
			# stack is empty by now, so it is dropped here (CR 506.4). Left
			# standing it was announced UNBLOCKED from the graveyard and
			# Camouflage dealt it a pile (bug pass 2026-10-03).
			for attacker_id in combat.attackers.keys():
				var gone := find_instance(int(attacker_id))
				if gone == null or gone.zone != Mtg.Zone.BATTLEFIELD:
					combat.forget(int(attacker_id))
			awaiting_blockers = true
			_emit_state()
		Mtg.Step.FIRST_STRIKE_DAMAGE:
			# _combat_damage_step hands out priority itself when its damage
			# has landed — it may pause first, waiting on a division.
			_combat_damage_step(true)
		Mtg.Step.COMBAT_DAMAGE:
			_combat_damage_step(false)
		Mtg.Step.COMBAT_END:
			# SIMPLIFIED (docs/ROADMAP.md, "Delayed effects are turn-based
			# actions"): the end-of-combat pools here and the end-step pools
			# below (the dooms, the actions, the tokens) run as the step
			# begins, not as delayed triggers on the stack (CR 603.7), so
			# nobody can respond to them.
			#
			# A human seat's creature the pools would destroy with
			# regeneration shields that differ holds the step on "Which
			# regeneration shield?" before any of it happens
			# ([RegenerationHold]); answer_choice re-enters the step.
			var shielded := RegenerationHold.names(self)
			if not shielded.is_empty():
				_begin_cost_choices()
				if RegenerationHold.hold(self, _end_of_combat_turn_action, {"kind": "end_of_combat"}):
					return
			_end_of_combat_turn_action()
			RegenerationHold.settle(self, shielded)
			recalculate()
			dispatch_event(Mtg.EventType.END_OF_COMBAT, {"player": active_player})
			_open_priority()
		Mtg.Step.END:
			# The end step's pools, held like the end of combat's.
			var shielded := RegenerationHold.names(self)
			if not shielded.is_empty():
				_begin_cost_choices()
				if RegenerationHold.hold(self, _end_step_turn_action, {"kind": "end_step"}):
					return
			_end_step_turn_action()
			RegenerationHold.settle(self, shielded)
			dispatch_event(Mtg.EventType.END_STEP_START, {"player": active_player})
			_open_priority()
		Mtg.Step.CLEANUP:
			_cleanup_step()
		Mtg.Step.MAIN1, Mtg.Step.MAIN2:
			# "At the beginning of your next main phase ..." (Mana Drain).
			var due: Array[Dictionary] = []
			var still: Array[Dictionary] = []
			for entry in _next_main_actions:
				if int(entry["player"]) == active_player:
					due.append(entry)
				else:
					still.append(entry)
			_next_main_actions = still
			for entry in due:
				entry["action"].call()
			if game_over:
				return
			# CR 505: the main phase has begun — "at the beginning of your
			# first (precombat) main phase" (Ventifact Bottle). Only the
			# turn's first main phase is precombat (505.1a): a MAIN2, and
			# any main phase after an extra combat, is postcombat.
			dispatch_event(Mtg.EventType.MAIN_PHASE_START,
				{"player": active_player, "precombat": step == Mtg.Step.MAIN1})
			_open_priority()
		_:
			_open_priority()


## Preview the remaining DECLARED combat and, optionally, a top-of-stack
## damage spell/ability. Uses the live assignment, prevention and SBA code
## under the journal. No future plays are guessed; optional aftermath
## resolves only reviewed deterministic public triggers. Default public-board
## decisions replace the live agents, so no UI prompts, agent memory or
## opposing hidden cards are consulted. The caller validates the damage
## effect shape before asking to resolve the top object.
func forecast_damage(include_combat: bool, resolve_damage_top := false,
		settle_aftermath := false) -> Dictionary:
	var nested := undo_log != null
	var mark := make_mark()
	_rec_turn()
	_rec(self, &"agents")
	agents = [DecisionAgent.new(), DecisionAgent.new()]
	# A masked creature stays face down for the whole forecast (h3-2).
	var was_forecasting := _forecasting
	_forecasting = true
	var incoming := {}
	var old_stack: Array = stack.map(func(item: StackItem) -> int: return item.id)
	var aftermath := {"resolved": 0, "complete": true}
	if resolve_damage_top and can_forecast_damage_top():
		_resolve_top()
		if settle_aftermath: _forecast_aftermath(old_stack, aftermath)
	if include_combat and not game_over and not awaiting_blockers \
			and current_step() in [Mtg.Step.DECLARE_BLOCKERS, Mtg.Step.FIRST_STRIKE_DAMAGE]:
		if current_step() == Mtg.Step.DECLARE_BLOCKERS:
			_remember_first_strikers()
			if _has_first_strike_damage():
				_forecast_damage_wave(true, incoming)
				if settle_aftermath: _forecast_aftermath(old_stack, aftermath)
		if not game_over:
			_forecast_damage_wave(false, incoming)
			if settle_aftermath: _forecast_aftermath(old_stack, aftermath)
	var alive := {}
	var marked := {}
	var stats := {}
	for inst in all_battlefield():
		alive[inst.id] = true
		marked[inst.id] = inst.damage
		stats[inst.id] = Vector2i(inst.cur_power, inst.cur_toughness)
	var result := {"alive": alive, "damage": marked, "incoming": incoming,
		"life": [players[0].life, players[1].life], "stats": stats,
		"aftermath": aftermath}
	_forecasting = was_forecasting
	unmake_to(mark)
	if not nested:
		end_search()
	return result


## Resolve only newly generated, reviewed public damage/death triggers.
## Stop at the first unknown item: never reorder the stack or run a draw,
## tutor, random payload, optional payment or live agent during a forecast.
func _forecast_aftermath(old_stack: Array, result: Dictionary) -> void:
	while not stack.is_empty() and not game_over:
		var item: StackItem = stack.back()
		if old_stack.has(item.id): return
		if int(result["resolved"]) >= 32 or item.kind != Mtg.StackKind.TRIGGER \
				or item.trigger == null or not item.trigger.forecast_safe:
			result["complete"] = false
			return
		_resolve_top()
		result["resolved"] += 1


## Static-board counterfactual, NOT a simulated exile/death. It deliberately
## dispatches no leave hooks, triggers or choices. Used to price support
## dependencies; real removal and its aftermath remain separate questions.
## The reader must be public-board-only and must not mutate the position.
func value_without_permanent(inst: CardInstance, reader: Callable) -> float:
	var nested := undo_log != null
	var mark := make_mark()
	_rec(players[inst.controller_id], &"battlefield")
	_rec(self, &"_battlefield_order")
	_rec(inst, &"zone")
	players[inst.controller_id].battlefield.erase(inst)
	_battlefield_order.erase(inst.id)
	inst.zone = Mtg.Zone.EXILE
	_battlefield_changed()
	recalculate()
	var result := float(reader.call())
	unmake_to(mark)
	if not nested: end_search()
	return result


## Only composable damage effects are safe to resolve in this forecast.
## No card draws, searches, arbitrary custom payloads or future choices.
func can_forecast_damage_top() -> bool:
	if stack.is_empty() or stack.back().effects.is_empty():
		return false
	for effect in stack.back().effects:
		if not (effect is DamageEffect or effect is DamageAllEffect):
			return false
	return true


func _forecast_damage_wave(first_strike_wave: bool, incoming: Dictionary) -> void:
	_damage_requests = _collect_damage_requests(first_strike_wave)
	_damage_splits = []
	_damage_splits.resize(_damage_requests.size())
	_damage_cursor = 0
	_wave_assigned = {}
	while _damage_cursor < _damage_requests.size():
		_commit_split(_agent_split(_damage_requests[_damage_cursor]))
	var before := {}
	for inst in all_battlefield():
		before[inst.id] = inst.damage
	begin_simultaneous()
	_apply_damage_requests()
	# Read landed damage before SBAs clear a dying or regenerating body.
	for inst in all_battlefield():
		incoming[inst.id] = int(incoming.get(inst.id, 0)) \
			+ maxi(inst.damage - int(before.get(inst.id, 0)), 0)
	end_simultaneous()


func _remember_first_strikers() -> void:
	_first_strike_ids = {}
	for inst in all_battlefield():
		if inst.has_keyword(Mtg.Keyword.FIRST_STRIKE):
			_first_strike_ids[inst.id] = true


## ONE combat damage STEP. Combat damage is dealt in two steps when anyone
## in combat has first strike (CR 510.4/510.5) — and the two are separated
## by a full priority round, which is when you finish off the survivor or
## pump the creature that has yet to strike. The 1997 game drew them as two
## Combat Bar icons, "Resolve 1st strike damage" and "Resolve normal
## damage" (`@CUECARD_PHASEBAR`), so this is its shape as well as the CR's.
##
## [param first_strike_wave] says which step this is; membership is frozen
## when the FIRST one begins (see [member _first_strike_ids]).
func _combat_damage_step(first_strike_wave: bool) -> void:
	if first_strike_wave:
		# CR 510.4: the SECOND damage step is for "the remaining attackers
		# and blockers that had neither first strike nor double strike as
		# the first combat damage step began" — membership is decided once,
		# here, not re-read per wave. Otherwise a creature that loses first
		# strike between the steps (its granting lord died in the first)
		# strikes twice.
		_remember_first_strikers()
	# THE DIVISIONS (docs/duel-todo.md §1.4): every packet this step will
	# deal is planned first, then each assigner answers for its own, then
	# they all land together.
	_damage_requests = _collect_damage_requests(first_strike_wave)
	# ILLUSIONARY MASK: "If the creature would assign … damage … instead
	# it's turned face up and assigns … damage" — so a masked creature
	# that is about to assign combat damage is turned up FIRST and assigns
	# as itself (bug hunt 2026-10-21, handover). Until then the requests
	# were planned with the face-down 2/2's power and the creature turned
	# up only as its packet landed: a masked Craw Wurm blocking a Hill
	# Giant dealt it 2. Turning up can change what the step deals (its
	# power, trample), so the requests are collected again. The
	# state-based check waits until the damage is dealt (CR 704.3): what
	# was turned up assigns its damage as it is.
	var unmasked := false
	for request in _damage_requests:
		var source: CardInstance = request.source
		if source.face_down and _assigns_combat_damage(request):
			_turn_face_up_quietly(source)
			unmasked = true
	if unmasked:
		_damage_requests = _collect_damage_requests(first_strike_wave)
	_damage_splits = []
	_damage_splits.resize(_damage_requests.size())
	_damage_cursor = 0
	_wave_assigned = {}
	_resume_damage_assignment()


## Will [param request] (one of [method _collect_damage_requests]') assign
## any combat damage at all? A creature with no power assigns none (CR
## 510.1a), and a BLOCKED one with nothing left to fight and no trample
## assigns none either (CR 510.1c) — so neither turns an Illusionary Mask
## creature face up.
func _assigns_combat_damage(request: Dictionary) -> bool:
	if int(request.amount) <= 0:
		return false
	return not bool(request.blocked) or not (request.targets as Array).is_empty() \
		or bool(request.trample) or String(request.get("special", "")) == "bypass"


## Is there a first-strike damage step this combat? CR 510.5: only when at
## least one attacking or blocking creature has first strike as the
## declare-blockers step ends. [method _advance_step] skips the step
## outright otherwise, so a combat without first strikers stops for damage
## exactly once, as it always did.
func _has_first_strike_damage() -> bool:
	for id in combat.attackers:
		var attacker := find_instance(id)
		if attacker != null and attacker.zone == Mtg.Zone.BATTLEFIELD \
				and attacker.has_keyword(Mtg.Keyword.FIRST_STRIKE):
			return true
	for id in combat.blocks:
		var blocker := find_instance(id)
		if blocker != null and blocker.zone == Mtg.Zone.BATTLEFIELD \
				and blocker.has_keyword(Mtg.Keyword.FIRST_STRIKE):
			return true
	return false


## THE DAMAGE REQUESTS of one combat damage step: one entry per creature
## that deals damage in this step, in the order the packets will be built.
## Each is
## `{source, targets (ids, in assignment order), amount, trample, blocked,
##   spill_to_last, assigner, defender}`.
## Collected BEFORE anything is dealt, because combat damage in a step is
## simultaneous (CR 510.4) and because a seat that assigns its own damage
## has to be shown every division before any of them lands.
func _collect_damage_requests(first_strike_wave: bool) -> Array:
	var defender := opponent_of(active_player)
	var out: Array = []
	# blocker id -> every attacker it is fighting, across every band it
	# blocks into; and the blockers in the order they were first seen, so
	# the request list stays deterministic. See the blocker side below.
	var blocker_targets := {}
	var blocker_order: Array[CardInstance] = []
	# blocker id -> the attacking player, for every blocker that fights an
	# attacking BAND (two or more live members, so CR 702.22c put a
	# banding creature in it). OFFENSIVE BANDING (CR 702.22j, first
	# sentence; Fifth Edition's "the attacking player divides the damage
	# from blocking creatures among the band"): that blocker's damage is
	# divided by the ATTACKING player, freely, among the band — the
	# 1997 `%s: Assign damage to attackers` pass. Until 0.50.4 the
	# blocker's controller divided it lethal-first and killed as much of
	# the band as the points reached.
	var blocker_band_owner := {}
	for band in combat.all_bands():
		# Live band members and live blockers committed against the band.
		var members: Array[CardInstance] = []
		for id in band:
			var m := find_instance(id)
			if m != null and m.zone == Mtg.Zone.BATTLEFIELD:
				members.append(m)
		if members.is_empty():
			continue
		var was_blocked := combat.was_blocked(band)
		var blockers: Array[CardInstance] = []
		# CR 509.2: the attacking player's announced order, not the
		# defender's declaration order (CombatState.damage_order).
		for blocker_id in combat.ordered_blockers_of_band(band):
			var b := find_instance(blocker_id)
			if b != null and b.zone == Mtg.Zone.BATTLEFIELD:
				blockers.append(b)
		var blocker_ids: Array = []
		for b2 in blockers:
			blocker_ids.append(b2.id)
		var member_ids: Array = []
		for m2 in members:
			member_ids.append(m2.id)
		# DEFENSIVE BANDING (CR 702.22j): if ANY creature blocking this
		# band has banding — or "both a [quality] creature with 'bands
		# with other [quality]' and another [quality] creature" are among
		# the blockers (the Legends banding lands) — the DEFENDING player
		# divides each attacker's combat damage among its blockers, and
		# does it FREELY — the lethal-first order of CR 510.1c does not
		# apply. That is the whole point of blocking with a Benalish Hero:
		# the damage goes where the defender wants it, not where it kills
		# most.
		var banded_block := CombatState.bands_with_among(blockers)
		for b3 in blockers:
			if b3.has_keyword(Mtg.Keyword.BANDING):
				banded_block = true
				break
		# Pack 10 E6 — DEFENSIVE FORMATION: "Rather than the attacking
		# player, you assign the combat damage of each creature attacking
		# you. You can divide that creature's combat damage as you choose"
		# — the same hand-over as a banding block, for every band
		# ([member MtgPlayer.assigns_attackers_damage]; CR 510.1a-d).
		var defender_divides := banded_block or players[defender].assigns_attackers_damage

		# --- attacker side ---
		for member in members:
			if member.cur_assigns_no_combat_damage:
				continue
			if _first_strike_ids.has(member.id) != first_strike_wave:
				continue
			# Pack 10 E6 — OUTMANEUVER: "assign their combat damage this
			# turn as though they weren't blocked", MANDATORY — an
			# unblocked-shaped request, all of it to the defending player
			# and no question. The creature stays blocked (combat is not
			# touched, CR 509.1h) and its blockers still strike it below.
			var forced := was_blocked and member.cur_damage_as_unblocked_forced
			var divided := was_blocked and not forced
			# An unblocked attacker's own options (Cunning Giant's creature)
			# stay its controller's, as they always were.
			var defender_assigns := divided and defender_divides
			out.append({
				"source": member,
				"targets": [] if not divided else blocker_ids.duplicate(),
				"amount": member.cur_power,
				"trample": divided and member.has_keyword(Mtg.Keyword.TRAMPLE),
				"blocked": divided,
				"spill_to_last": false,
				"assigner": defender if defender_assigns else member.controller_id,
				"free_order": defender_assigns,
				"defender": defender,
			})
			var request: Dictionary = out[-1]
			if divided and member.cur_damage_as_unblocked:
				request["special"] = "bypass"
				request["normal_assigner"] = request.assigner
				request.assigner = member.controller_id
			elif not was_blocked and member.cur_unblocked_damage_to_creature:
				request["special"] = "redirect"
				request.blocked = true # Explicit split; combat's blocked status is unchanged.
				for creature in players[defender].battlefield:
					if creature.is_creature(): request.targets.append(creature.id)

		# --- blocker side ---
		# COLLECTED, NOT EMITTED, because a blocker may be in more than one
		# band (CR 509.1b — Two-Headed Giant of Foriys blocks two attackers,
		# which can be two different bands). Emitting inside this loop gave
		# it one request per band and had it deal its full power twice.
		for blocker in blockers:
			if blocker.cur_assigns_no_combat_damage:
				continue
			if _first_strike_ids.has(blocker.id) != first_strike_wave:
				continue
			if not blocker_targets.has(blocker.id):
				blocker_targets[blocker.id] = []
				blocker_order.append(blocker)
			var reach: Array = blocker_targets[blocker.id]
			for id in member_ids:
				if not reach.has(id):
					reach.append(id)
			if members.size() >= 2:
				blocker_band_owner[blocker.id] = members[0].controller_id
	for blocker in blocker_order:
		var banded_attack := blocker_band_owner.has(blocker.id)
		out.append({
			"source": blocker,
			"targets": (blocker_targets[blocker.id] as Array).duplicate(),
			"amount": blocker.cur_power,
			"trample": false,
			"blocked": true,
			# A single-target blocker must deal its damage as ONE packet
			# (Jade Monolith's redirection soaks a whole packet, not a
			# lethal-sized sliver), and a band's leftover joins the last
			# member (CR 510.1d) — both are this flag.
			"spill_to_last": true,
			"assigner": int(blocker_band_owner[blocker.id]) if banded_attack \
				else blocker.controller_id,
			"free_order": banded_attack,
			"defender": defender,
		})
	return out


## The engine's own lethal-first division — the heuristic that used to be
## the only answer, now the DecisionAgent's documented default and the
## backstop for any answer the engine judges illegal.
##
## Walks [param targets] in assignment order, giving each exactly its
## remaining lethal until the damage runs out; [param already] is what this
## step has assigned so far, so two 2/2s gang-blocking a 3/3 split 2+1 and
## not 2+2. A [param trample] surplus goes to the defending player
## (CR 702.19b); without trample the surplus joins the final creature —
## all power must be assigned, even when it exceeds lethal (CR 510.1c-d).
## [param free_order] is a BANDING division, which the owner of the bodies
## makes: the DEFENDING player dividing an attacker's damage among banding
## blockers (CR 702.22f-h), or the ATTACKING player dividing a blocker's
## damage among their own band (CR 702.22j). Lethal-first is exactly the
## wrong default there — it would kill as many of their own creatures as
## the damage can reach — so the whole amount goes onto the ONE body they
## mind losing least, and every other one walks away. On the defence,
## piling it on a single creature also denies a trampling attacker its
## spill-over, which is the printed interaction and the reason to
## band-block a trampler at all.
func default_damage_split(_source: CardInstance, targets: Array, amount: int,
		trample: bool, already: Dictionary, free_order := false) -> Dictionary:
	if free_order and amount > 0:
		var cheapest: CardInstance = null
		for id in targets:
			var blocker := find_instance(int(id))
			if blocker == null or blocker.zone != Mtg.Zone.BATTLEFIELD:
				continue
			if cheapest == null or _defensive_value(blocker) \
					< _defensive_value(cheapest):
				cheapest = blocker
		if cheapest != null:
			return {cheapest.id: amount}
	var out: Dictionary = {}
	var left := amount
	for id in targets:
		if left <= 0:
			break
		var t := find_instance(int(id))
		if t == null or t.zone != Mtg.Zone.BATTLEFIELD:
			continue
		var lethal: int = maxi(
			t.cur_toughness - t.damage - int(already.get(t.id, 0)), 0)
		if lethal <= 0:
			continue
		var chunk: int = mini(left, lethal)
		out[t.id] = int(out.get(t.id, 0)) + chunk
		left -= chunk
	if left > 0 and trample:
		out[DAMAGE_TO_PLAYER] = left
	elif left > 0 and not targets.is_empty():
		var last := int(targets[-1])
		out[last] = int(out.get(last, 0)) + left
	return out


## What a creature is worth to the player who has to choose which of their
## own eats the damage a band is dealt or deals. Cheap and honest: body
## size first, mana value to break the tie.
func _defensive_value(inst: CardInstance) -> int:
	return (inst.cur_power + inst.cur_toughness) * 100 \
		+ inst.data.cost.mana_value()


## How much more damage would bury [param inst] right now, counting damage
## already marked on it and everything assigned to it this damage step.
func lethal_remaining(inst: CardInstance, already: Dictionary) -> int:
	return maxi(inst.cur_toughness - inst.damage - int(already.get(inst.id, 0)), 0)


## Does [param request] present a real DIVISION for its assigner to make?
## Two or more blockers, or trample with more damage than the blocker still
## needs (how much spills over is then a choice on its own). A single
## blocker with no trample has exactly one legal answer — and so does a
## trampler that cannot even reach lethal on its one blocker: every point
## must go there first (CR 702.19b), so a War Mammoth blocked by a Wall of
## Stone is not a question (campaign 2026-10-12, b6-6). "Lethal" counts the
## damage already marked and what this step has already put on it.
func _request_is_a_choice(request: Dictionary) -> bool:
	if int(request["amount"]) <= 0:
		return false
	var targets: Array = request["targets"]
	if request.get("special", "") == "bypass": return true
	if request.get("special", "") == "redirect": return not targets.is_empty()
	if bool(request["spill_to_last"]):
		return targets.size() >= 2
	if targets.size() >= 2:
		return true
	if not bool(request["trample"]) or targets.is_empty():
		return false
	var needed := 0
	for id in targets:
		var blocker := find_instance(int(id))
		if blocker != null and blocker.zone == Mtg.Zone.BATTLEFIELD:
			needed += lethal_remaining(blocker, _wave_assigned)
	return int(request["amount"]) > needed


## Validate one split against its request. "" when legal, else the refusal
## the player reads — the 1997 counter ("%d points left") included.
func _split_illegality(request: Dictionary, split: Dictionary) -> String:
	var targets: Array = request["targets"]
	var amount := int(request["amount"])
	var trample := bool(request["trample"])
	var spill := bool(request["spill_to_last"])
	var special: String = request.get("special", "")
	var total := 0
	for key in split:
		var points := int(split[key])
		if points < 0:
			return "damage can't be negative"
		if key == DAMAGE_TO_PLAYER:
			if not trample and special.is_empty():
				return "only a trampling attacker may assign damage to the player"
		elif not targets.has(int(key)):
			var stray := find_instance(int(key))
			return "%s is not blocking %s" % [
				stray.data.card_name if stray != null else "#%d" % int(key),
				request["source"].data.card_name]
		total += points
	if total > amount:
		return "%s has only %d points to assign" % [
			request["source"].data.card_name, amount]
	# These are alternative whole-damage assignments, not trample. Choosing
	# ordinary damage against banding hands its division back to the defender.
	if not special.is_empty():
		if int(split.get(DAMAGE_TO_PLAYER, 0)) == amount and total == amount: return ""
		if special == "redirect":
			var recipients := 0
			for key in split:
				if int(split[key]) > 0: recipients += 1
			return "" if total == amount and recipients == 1 else "Choose one creature or the player for all damage."
		if int(request.get("normal_assigner", request.assigner)) != int(request.assigner):
			return "" if total == amount and int(split.get(DAMAGE_TO_PLAYER, 0)) == 0 else "Choose the player or ordinary blocker damage."
	# CR 510.1c: lethal to each blocker before the next one in the order.
	# The 1997 ruleset had no order at all — RulesOptions.free_damage_assignment.
	var all_lethal := true
	for id in targets:
		var inst := find_instance(int(id))
		if inst == null:
			continue
		var points2 := int(split.get(int(id), 0))
		var need := lethal_remaining(inst, _wave_assigned)
		if points2 > 0 and not all_lethal \
				and not rules.free_damage_assignment and not spill \
				and not bool(request.get("free_order", false)):
			return "assign lethal damage to the earlier blockers before %s" \
				% inst.data.card_name
		if points2 < need:
			all_lethal = false
	if int(split.get(DAMAGE_TO_PLAYER, 0)) > 0 and not all_lethal:
		# True under BOTH rulesets: the original made trample its own second
		# prompt, after the blockers had been dealt with (CR 702.19b).
		return "every blocker needs lethal damage before any tramples through"
	if total < amount and not spill and (trample or not targets.is_empty()):
		return "%s: assign damage to blockers, %d points left" % [
			request["source"].data.card_name, amount - total]
	return ""


## The step's current unanswered division, for the UI:
## `{source, targets, amount, trample, assigner, assigned}` — `assigned` is
## what the step has already put on each creature, which is what the
## "points left" counter and the lethal marks are computed from.
## Empty when [member awaiting_damage_assignment] is false.
func damage_assignment_request() -> Dictionary:
	if not awaiting_damage_assignment \
			or _damage_cursor >= _damage_requests.size():
		return {}
	var request: Dictionary = _damage_requests[_damage_cursor].duplicate()
	request["assigned"] = _wave_assigned.duplicate()
	return request


## Answer the division the damage step is waiting on. [param split] maps a
## blocker (or attacker) instance id to points, plus the optional
## [constant DAMAGE_TO_PLAYER] key for trample. "" on success, else a
## refusal — the step stays open either way until a legal split arrives.
func assign_combat_damage(pid: int, split: Dictionary) -> String:
	if game_over:
		return "the game is over"
	if not awaiting_damage_assignment:
		return "no combat damage is waiting to be assigned"
	var request: Dictionary = _damage_requests[_damage_cursor]
	if pid != int(request["assigner"]):
		return "%s's damage is not yours to assign" % request["source"].data.card_name
	var why := _split_illegality(request, split)
	if why != "":
		return why
	awaiting_damage_assignment = false
	_commit_split(split)
	_resume_damage_assignment()
	return ""


## Record one answered division and move the cursor on, adding it to the
## step's running total so the next division's "lethal" accounts for it.
func _commit_split(split: Dictionary) -> void:
	var request: Dictionary = _damage_requests[_damage_cursor]
	if request.get("special", "") == "bypass" \
			and int(split.get(DAMAGE_TO_PLAYER, 0)) == 0 \
			and int(request.get("normal_assigner", request.assigner)) != int(request.assigner):
		request.assigner = request.normal_assigner
		request.erase("special")
		return
	var final := split.duplicate()
	if bool(request["spill_to_last"]):
		# CR 510.1d: a blocker's leftover power has to land somewhere — it
		# joins the last creature it is facing.
		var total := 0
		for key in final:
			total += int(final[key])
		var targets: Array = request["targets"]
		if total < int(request["amount"]) and not targets.is_empty():
			var last := int(targets[-1])
			final[last] = int(final.get(last, 0)) + int(request["amount"]) - total
	for key in final:
		if key == DAMAGE_TO_PLAYER:
			continue
		_wave_assigned[int(key)] = int(_wave_assigned.get(int(key), 0)) \
			+ int(final[key])
	_damage_splits[_damage_cursor] = final
	_damage_cursor += 1


## Walk the step's divisions, asking each assigner in turn. A seat that
## wants to choose for itself (the human) stops the walk here; everyone
## else answers through their DecisionAgent and the step runs straight
## through, exactly as it always did.
func _resume_damage_assignment() -> void:
	while _damage_cursor < _damage_requests.size():
		var request: Dictionary = _damage_requests[_damage_cursor]
		var assigner := int(request["assigner"])
		if _request_is_a_choice(request) \
				and agents[assigner].wants_to_assign_combat_damage():
			awaiting_damage_assignment = true
			# `@PROMPT_RESOLVECOMBAT` entries 1 and 7, Program/UIStrings.txt:999
			# — the second is a blocker's damage divided among the band it
			# blocked, by the attacking player.
			var source: CardInstance = request["source"]
			log_line("%s: Assign damage to %s, %d points left" % [
				source.data.card_name,
				"blockers" if combat.attackers.has(source.id) else "attackers",
				int(request["amount"])])
			_emit_state()
			return
		_commit_split(_agent_split(request))
	_finish_combat_damage()


## Every division is in: deal the step's damage and go on — unless a human
## seat's creature would be destroyed with regeneration shields that
## differ (CR 616.1), in which case the step is HELD on "Which
## regeneration shield?" before any of it happens ([RegenerationHold];
## the pre-flight only wraps stack resolutions). answer_choice comes back
## here, and the damage is dealt once, with every answer in hand.
func _finish_combat_damage() -> void:
	var shielded := RegenerationHold.names(self)
	if not shielded.is_empty():
		_begin_cost_choices()
		if RegenerationHold.hold(self, _apply_damage_requests, {"kind": "combat_damage"}):
			return
	_apply_damage_requests()
	RegenerationHold.settle(self, shielded)
	_after_combat_damage()


## One seat's answer for one division, validated. An illegal answer is
## replaced by [method default_damage_split] rather than refused: an agent
## is engine code, and a duel must not stall on a bad one.
func _agent_split(request: Dictionary) -> Dictionary:
	if not String(request.get("special", "")).is_empty() and int(request.amount) > 0:
		var visible := request.duplicate()
		visible["assigned"] = _wave_assigned.duplicate()
		var special_split := agents[int(request.assigner)].assign_special_combat_damage(self, visible)
		if _split_illegality(request, special_split).is_empty(): return special_split
		return {DAMAGE_TO_PLAYER: int(request.amount)}
	if not bool(request["blocked"]):
		return {}   # unblocked: the whole amount goes to the player
	var targets: Array = request["targets"]
	var amount := int(request["amount"])
	var trample := bool(request["trample"])
	var source: CardInstance = request["source"]
	if amount <= 0:
		return {}
	var free_order := bool(request.get("free_order", false))
	var split: Dictionary = agents[int(request["assigner"])].assign_combat_damage(
		self, source, targets, amount, trample, _wave_assigned, free_order)
	if _split_illegality(request, split) != "":
		return default_damage_split(source, targets, amount, trample,
			_wave_assigned, free_order)
	return split


## Deal every division of this step at once. CR 510.4 / 704.3: all combat
## damage in a step is dealt SIMULTANEOUSLY, and state-based actions are
## performed afterwards as a single event. Checking them between packets
## would bury a creature before its own damage-dealt trigger is offered
## (El-Hajjâj drinking the damage it deals while dying).
func _apply_damage_requests() -> void:
	var packets: Array = []
	for i in _damage_requests.size():
		var request: Dictionary = _damage_requests[i]
		var source: CardInstance = request["source"]
		var defender := int(request["defender"])
		# The requests were planned as the step began; a source that has
		# since left the battlefield or combat deals nothing (CR 510.1,
		# 506.4 — bug pass 2026-10-03). Leaving forgets its combat entry
		# (combat.forget), so a creature that left and came back is out too.
		if source == null or source.zone != Mtg.Zone.BATTLEFIELD \
				or not (combat.attackers.has(source.id) or combat.blocks.has(source.id)):
			continue
		if not bool(request["blocked"]):
			# CR 509.1h: only an UNBLOCKED attacker hits the player directly.
			packets.append([source, TargetRef.player(defender),
				int(request["amount"])])
			continue
		var split: Dictionary = _damage_splits[i]
		if split == null:
			continue
		for key in split:
			var points := int(split[key])
			if points <= 0:
				continue
			if key == DAMAGE_TO_PLAYER:
				packets.append([source, TargetRef.player(defender), points])
				continue
			var victim := find_instance(int(key))
			if victim != null and victim.zone == Mtg.Zone.BATTLEFIELD:
				packets.append([source, TargetRef.card(victim), points])
	_damage_requests = []
	_damage_splits = []
	_damage_cursor = 0
	begin_simultaneous()
	for p in packets:
		deal_damage(p[0], p[1], p[2], true)   # combat damage
	end_simultaneous()


## What the damage step does once its damage has landed: hand priority
## round, so the players can respond before the step ends.
func _after_combat_damage() -> void:
	if game_over:
		return
	_open_priority()


## Cleanup (CR 514): discard to hand size (514.1), damage wears off and
## until-EOT effects expire (514.2) — and only THEN, if a state-based
## action is performed or a trigger is waiting ("at the beginning of the
## next cleanup step" among them), the triggers go on the stack and the
## active player gets priority; once the stack is empty and both pass,
## ANOTHER cleanup step begins (514.3a/b, [method _cleanup_triggers]).
## Otherwise the turn passes. The discard is either answered by the seat's
## DecisionAgent or — for a seat that asked to choose, i.e. the human —
## held open as THE DISCARD PHASE until [method discard_to_hand_size]
## arrives (docs/duel-todo.md §1.1).
## Until Pack 8 the delayed actions ran at the TOP of this step, before
## the discard and the damage removal and with no priority: an
## instant-speed Armor of Thorns was sacrificed while its creature still
## carried the damage the +2/+2 had been holding off.
func _cleanup_step() -> void:
	_flush_stranded_damage()
	# Volrath's Curse's "ignore this effect until end of turn" (CR 116.2d,
	# [method ignore_static_effect]) ends with the turn's other "until end
	# of turn" effects (CR 514.2) — before anyone may receive priority in
	# this step (514.3a), and again in a further cleanup step for an ignore
	# taken during one (Pack 9 bug pass h3-7). Nothing reads it between
	# here and 514.2: the discard below does not.
	for inst in all_battlefield() + phased_out_permanents():
		if inst.memory.has("ignored"):
			_rec(inst, &"memory")
			inst.memory.erase("ignored")
	var p := players[active_player]
	var over := p.hand.size() - p.max_hand_size
	if over > 0:
		# THE DISCARD PHASE (§1.1): a seat that wants to choose for itself
		# holds the turn here until discard_to_hand_size answers. The 1997
		# game's own words for this moment are "Paused: Discard phase".
		if agents[active_player].wants_to_choose_discard():
			awaiting_discard = true
			discard_count = over
			log_line("%s must discard %d card%s" % [
				p.player_name, over, "" if over == 1 else "s"])
			_emit_state()
			return
		var chosen := agents[active_player].choose_discard(self, active_player, over)
		discard_cards(active_player, chosen, false)   # CR 514.1: no effect
		# Backstop against a misbehaving agent returning too few.
		while p.hand.size() > p.max_hand_size:
			discard_cards(active_player, [p.hand[-1]], false)
	_finish_cleanup()


## The active player's answer to the discard phase: exactly
## [member discard_count] cards from their own hand. Returns "" on success
## (cleanup then finishes and the turn passes) or a refusal string.
func discard_to_hand_size(pid: int, cards: Array) -> String:
	if game_over:
		return "the game is over"
	if not awaiting_discard:
		return "not the time to discard"
	if pid != active_player:
		return "only the active player discards at cleanup"
	if cards.size() != discard_count:
		# @PROMPT_DISCARDACARD's own verb, with the count the phase wants.
		return "select %d card%s to discard" % [
			discard_count, "" if discard_count == 1 else "s"]
	var seen := {}
	for inst in cards:
		if inst == null or not players[pid].hand.has(inst):
			return "that card is not in your hand"
		if seen.has(inst.id):
			return "you can't discard the same card twice"
		seen[inst.id] = true
	discard_cards(pid, cards, false)   # CR 514.1: a turn-based action
	awaiting_discard = false
	discard_count = 0
	_finish_cleanup()
	return ""


## Everything cleanup does AFTER the discard: damage wears off, the
## until-end-of-turn ledgers empty, and the turn passes (CR 514.2).
func _finish_cleanup() -> void:
	# Taken before 514.2 so a state-based action performed anywhere from
	# here to 514.3a (an Aura shed as a control change goes home, a 0/0
	# whose pump wore off) is seen by [method _cleanup_triggers].
	var zones_before := _cleanup_zone_signature()
	_rec(self, &"combat_pair_history")
	combat_pair_history.clear()
	if undo_log != null:
		# CLEANUP writes twenty-six fields per permanent, so the whole
		# object goes down rather than a list that would rot the next time
		# a this-turn flag is added below (`engine/undo_log.gd`,
		# [method UndoLog.record_object]). It is the one boundary whose
		# record is linear in the board, and it is once a turn.
		for inst in all_battlefield() + phased_out_permanents():
			undo_log.record_object(inst)
	# CR 514.2: "all damage marked on permanents (including phased-out
	# permanents) is removed and all 'until end of turn' and 'this turn'
	# effects end" — the phased-out ones too (Pack 8 E1).
	for inst in all_battlefield() + phased_out_permanents():
		inst.damage = 0
		inst.damaged_by_this_turn.clear()
		inst.damage_from_this_turn.clear()
		inst.damage_origins_this_turn.clear()
		inst.marked_damage_by_source.clear()   # with the damage itself
		for row in inst.tracked_prevention: row.remaining = 0
		inst.tracked_prevention = inst.tracked_prevention.filter(func(row: Dictionary) -> bool: return not bool(row.collected))
		inst.damaged_players_this_turn.clear()
		inst.blocked_this_turn = false
		inst.blocked_ids_this_turn.clear()   # block history is per-turn
		inst.must_block_this_turn = false
		inst.must_block_this_turn_any = false   # Pack 9 E4 (Provoke)
		# The grant that came with the order — Blaze of Glory's "can block
		# any number of creatures THIS TURN" — expires here too (CR 514.2);
		# until 2026-09-02 it did not, and a Wall once conscripted could
		# block the whole team every turn for the rest of the game.
		inst.extra_blocks_this_turn = 0
		inst.must_attack_this_turn = false
		inst.damage_redirect_to = -1
		inst.damage_redirects = 0
		inst.damage_redirect_sources.clear()
		inst.damage_redirect_tos.clear()
		inst.damage_point_redirect_to = -1   # Personal Incarnation's points
		inst.damage_point_redirects = 0
		inst.damage_point_redirect_rows.clear()
		inst.creature_damage_redirects.clear()
		inst.exile_instead_of_dying = false
		inst.regeneration_shields = 0   # shields last one turn (CR 701.15)
		inst.regeneration_draws.clear()
		inst.regenerations_this_turn = 0
		inst.destruction_shields = 0    # Pyramids' shield is this-turn too
		inst.damage_all_redirect_to = -1   # Reverberation is this-turn only
		inst.regeneration_banned_this_turn = false
		inst.damage_unpreventable_this_turn = false
		inst.prevention = 0             # damage prevention is this-turn only
		inst.prevention_source = null   # ...and so is the card drawn for it
		inst.ability_uses.clear()       # "N times each turn" counters reset
	for pl in players:
		pl.artifact_damage_this_turn = 0
		pl.damage_taken_this_turn = 0
		pl.reverse_damage_sources.clear()
		pl.prevention_shields.clear()   # CoP shields are this-turn only
		pl.prevention_shield_filters.clear()
		pl.damage_prevention = 0
		# "The next time ... THIS TURN" ends here; an entry that says
		# "until_upkeep_of" lasts until that player's next upkeep instead
		# (CR 611.2b — Soul Echo) and is dropped as that upkeep begins.
		pl.damage_replacements = pl.damage_replacements.filter(
			func(row: Dictionary) -> bool: return int(row.get("until_upkeep_of", -1)) >= 0)
		pl.may_take_creature_damage = false   # Blood of the Martyr
		pl.drawn_this_turn.clear()      # "cards drawn this turn" (Sylvan Library)
		pl.attacked_this_turn = false   # "who attacked this turn" (Fire and Brimstone)
		pl.life_for_mana = false        # Channel is an until-end-of-turn grant
		pl.paid_prevention.clear()      # Guardian Angel's rider is too
		pl.land_mana_becomes = 0        # Deep Water is until end of turn too
		pl.graveyard_cast_permissions.clear()   # Bösium Strip's "until end of turn"
	# "The next time you would draw a card THIS TURN" expires unspent
	# (Aladdin's Lamp).
	_one_shot_draws.clear()
	# "Until end of turn" control changes go home (Disharmony).
	CONTROL_LAYERS.refresh(self, true)
	_control_until_eot.clear()
	deaths_this_turn.clear()
	graveyard_from_battlefield_this_turn.clear()
	camouflage_this_turn = false
	no_attacks_this_turn = false
	life_on_damage_watchers.clear()   # Glyph of Life is a this-turn watch
	death_watchers.clear()            # "when it dies THIS TURN" (Reincarnation)
	_rec(self, &"delayed_triggers")
	for i in range(delayed_triggers.size() - 1, -1, -1):
		var expiry := int(delayed_triggers[i].get("expires_turn", -1))
		if expiry >= 0 and expiry <= turn_number:
			delayed_triggers.remove_at(i)
	damage_watchers.clear()           # Runesword's watch is this-turn only
	damage_dealt_this_turn.clear()
	for pl2 in players:
		pl2.any_color_spells = 0      # North Star's charge is this-turn only
		pl2.last_red_spell_damage_controller = -1
		# Pack 8 E10: the per-turn trackers (recorded by _rec_turn's
		# TURN_PLAYER_FIELDS at the step boundary).
		pl2.creatures_to_graveyard_this_turn = 0
		pl2.tapped_land_for_mana_this_turn = false
		pl2.cast_permanents_this_turn.clear()
	# The damage replacement suite's "this turn" effects (CR 514.2).
	DAMAGE_FX.expire_turn(self)
	combat_damage_prevented = false
	creatures_died_this_turn = 0
	spells_cast_this_turn = [[], []]
	# "This turn" grants and bans end with the turn's other effects
	# (CR 514.2): Winding Canyons' flash, Solfatara, Abeyance.
	_rec(self, &"flash_permissions")
	_rec(self, &"floating_play_bans")
	_rec(self, &"floating_activation_bans")
	flash_permissions.clear()
	floating_play_bans.clear()
	floating_activation_bans.clear()
	continuous.expire_until_eot()
	_expire_eot_text_changes()   # Pack 9 E8 (Whim of Volrath)
	recalculate()
	if _cleanup_triggers(zones_before):
		return   # priority in the cleanup step (CR 514.3a)
	_end_turn()


## CR 514.3a — what follows the discard and the damage removal: perform the
## state-based actions, put every waiting trigger on the stack ("at the
## beginning of the next cleanup step" ones included — [member
## _cleanup_actions] and the CLEANUP_START delayed triggers), and if either
## happened give the ACTIVE player priority and return true. Once the stack
## is empty and both players pass, [method _advance_step] begins ANOTHER
## cleanup step (514.3b). False — nothing happened — lets the turn pass
## with no priority at all, which is every ordinary cleanup.
func _cleanup_triggers(zones_before: Array) -> bool:
	if game_over:
		return true
	check_state_based_actions()
	if game_over:
		return true
	var sba_acted := zones_before != _cleanup_zone_signature()
	if not _cleanup_actions.is_empty():
		var due := _cleanup_actions
		_rec(self, &"_cleanup_actions")
		_cleanup_actions = []
		for entry in due:
			var source: CardInstance = entry.get("source")
			if source == null:
				(entry["action"] as Callable).call(self)   # the stackless form
				continue
			# A one-shot delayed trigger (CR 603.7c) that the CLEANUP_START
			# dispatch below puts on the stack in APNAP order with every
			# other one, and drops from the queue as it does.
			schedule_delayed_trigger(TriggeredAbility.new(Mtg.EventType.CLEANUP_START,
				MtgGame._run_cleanup_action.bind(entry["action"]), String(entry["desc"])),
				int(entry["controller"]), source)
		if game_over:
			return true
	dispatch_event(Mtg.EventType.CLEANUP_START, {"player": active_player})
	if game_over:
		return true
	if stack.is_empty() and not sba_acted:
		return false
	log_line("Cleanup: priority before the turn ends (CR 514.3a)")
	_open_priority()
	return true


static func _run_cleanup_action(game: MtgGame, _source: CardInstance,
		_event: GameEvent, action: Callable) -> void:
	action.call(game)


## The sizes of the public and hidden zones, summed over both seats — a
## state-based action always moves a card (or ends the game), and a control
## change moves none, so a difference across [method _finish_cleanup] is
## "a state-based action was performed" (CR 514.3a).
func _cleanup_zone_signature() -> Array:
	var out := [0, 0, 0, 0, 0]
	for p in players:
		out[0] += p.battlefield.size()
		out[1] += p.graveyard.size()
		out[2] += p.exile.size()
		out[3] += p.hand.size()
		out[4] += p.library.size()
	return out


func _end_turn() -> void:
	if game_over:
		return
	# Arboria: roll THIS player's activity into "their last turn" as their
	# turn ends, so every seat carries its own history.
	players[active_player].acted_last_turn = players[active_player].acted_this_turn
	players[active_player].last_turn_number = turn_number
	players[active_player].acted_this_turn = false
	# The turn's last step is being left too (see _close_step_boundary).
	_close_step_boundary()
	if game_over:
		return
	_next_turn()


## Hand the game to whoever takes the next turn — a queued extra turn's
## player first (CR 500.7), otherwise the opponent — and begin it. Shared
## by a turn that ended and a turn that was skipped (see [method
## _skip_turn]); the hand locks of "until your next turn" are released as
## the new turn actually begins (see [method _begin_turn]).
func _next_turn() -> void:
	_rec_turn()
	_pending_extra_turn_loss = null
	if not extra_turns.is_empty():
		if _resume_after_extra < 0: _resume_after_extra = opponent_of(active_player)
		_pending_extra_turn_loss = extra_turn_losses.get(0)
		var shifted := {}
		for index in extra_turn_losses:
			if int(index) > 0: shifted[int(index) - 1] = extra_turn_losses[index]
		extra_turn_losses = shifted
		# Time Walk: the queued player takes the next turn (CR 500.7).
		active_player = extra_turns.pop_front()
		log_line("%s takes an extra turn!" % players[active_player].player_name)
	else:
		active_player = _resume_after_extra if _resume_after_extra >= 0 else opponent_of(active_player)
		_resume_after_extra = -1
	turn_number += 1
	_turn_steps = Mtg.STEP_ORDER.duplicate()
	# The turn line below is logged from the old turn's cleanup. After an
	# extra combat (Relentless Assault) that index lies past the standard
	# order just put back — point it at the new order's cleanup first, the
	# step a plain turn's line has always carried (2026-09-26).
	_step_index = _turn_steps.size() - 1
	_skip_first_draw = false
	log_line("== Turn %d — %s ==" % [turn_number, players[active_player].player_name],
		null, "turn", active_player)
	_enter_step(0)


# --- Pack 9 E4: Combat requirements ---

## "That creature blocks this turn if able" (Provoke): order [param inst]
## to make ONE block this turn against any attacker it can block without a
## cost (CR 509.1c-d) — [member CardInstance.must_block_this_turn_any],
## enforced by [method declare_blockers] through
## CombatDeclaration.must_block_error and cleared at cleanup (CR 514.2)
## and by a zone change (CR 400.7). Journaled, so a search that explores
## the spell unwinds the order. A creature not on the battlefield (or
## phased out) is left alone.
func require_block_this_turn(inst: CardInstance) -> void:
	if not is_present(inst):
		return
	_rec(inst, &"must_block_this_turn_any")
	inst.must_block_this_turn_any = true


# --- Pack 9 E3: Licids and special actions ---
#
# CR 116.2c: "Some effects allow a player to take an action at a later time,
# usually to end a continuous effect or to stop a delayed triggered ability
# from triggering. Doing so is a special action." CR 116.2d: "Some effects
# from static abilities allow a player to take an action to ignore the
# effect from that ability for a duration. Doing so is a special action."
# Either is taken any time the player has priority, never uses the stack,
# and the taker receives priority afterwards (CR 116.3).
#
# ONE LIST AND ONE DOOR. [method special_actions] lists every such action a
# seat holds — the Sabertooth Cobra / Nafs Asp ransom (`settle`, read off
# [method settleable_delayed_triggers], whose own list and door stay
# exactly what the duel screen, SGManalink and the AI already read), a
# licid's "You may pay {R} to end this effect" (`licid_end`) and Volrath's
# Curse's "sacrifice a permanent … to ignore this effect until end of turn"
# (`ignore_effect`) — and [method take_special_action] takes one; [method
# special_action_refusal] is the pure "why not now" a front end greys a
# row with. The two new kinds are refused inside the 1997
# damage-prevention window (`Duel.hlp`: "No other kind of fast effects or
# spells are permitted"), as [method discard_as_special_action] is.
#
# THE LICID (CR 205.1a, 303.4, 613.1d, 613.1f, 704.5m). [method
# become_licid_aura] is the effect of the ability [method CardData.as_licid]
# builds: the INSTANCE's definition is swapped for a derived one — an Aura
# enchantment and nothing else (the Licid creature type goes with the
# creature type, CR 205.3d), "enchant creature", the licid ability gone,
# every other ability kept, [member CardData.aura_steals] for Dominating
# Licid — the recipe [method become_aura] (Necromancy) and [method
# become_copy] already use, journaled the same way. No zone change: no new
# object, no summoning sickness, the tapped state and counters stay
# (CR 302.6). Ending the effect swaps [member CardData.licid_base] back IN
# PLACE and unattaches it (a creature can't stay attached, CR 704.5p).
# Leaving the battlefield restores the printed card as for any data swap
# ([method CardInstance.restore_printed_identity], CR 400.7); a host that
# leaves, stops being a creature or gains protection from the licid's
# colour sends it to the graveyard through the ordinary Aura state-based
# action (CR 704.5m). A later copy or "full text of" change rewrites the
# values UNDER the effect and the Aura is derived again ([method
# licid_rewrite]); the effect's count and end cost live on the instance.

## Is [param inst] a licid that is an Aura right now (its effect running)?
func is_licid_aura(inst: CardInstance) -> bool:
	return inst != null and inst.data != null and inst.data.licid_base != null


## The Aura definition [param inst] — a licid creature, or a licid that is
## an Aura already — becomes. Pure: a preview for the AI. null when
## [param inst] is no licid.
func licid_aura_data(inst: CardInstance) -> CardData:
	if inst == null or inst.data == null:
		return null
	if inst.data.licid_base != null:
		return inst.data
	if inst.data.licid_ability == null:
		return null
	return _licid_derived(inst.data)


## The derived Aura definition of [param base] (see the block above).
## Built per call and held only by the instance: no static may hold a
## CardData (CONTRIBUTING.md).
static func _licid_derived(base: CardData) -> CardData:
	var aura := base.shallow_copy()
	aura.types = Mtg.CardType.ENCHANTMENT
	var subtypes: Array[String] = ["aura"]
	aura.subtypes = subtypes
	aura.aura_target = TargetSpec.creature("creature")
	aura.aura_steals = base.licid_steals
	var kept: Array[ActivatedAbility] = []
	for ability in base.activated_abilities:
		if ability != base.licid_ability:
			kept.append(ability)
	aura.activated_abilities = kept
	aura.licid_base = base
	return aura


## THE EFFECT OUTLIVES A REWRITE (bug pass 2026-10-06; CR 611.2c, 613.1a,
## 707.2): the definition [param inst] takes when a copy effect ([method
## become_copy] — Unstable Shapeshifter, Vesuvan Doppelganger) or a
## "has the full text of" change (ContinuousEffects._graveyard_top_copies
## — Volrath's Shapeshifter) hands it the copiable values [param values].
## Those values — or, while a licid effect applies to [param inst], the
## Aura derived from them: the effect (layers 4 and 6) still applies on
## top of the new layer-1 values, so the object stays an Aura enchantment
## attached where it is, with the new name, colour and abilities. What the
## EFFECT carries — how many apply and what ending one costs — lives on
## the instance (`memory["licid_effects"]`, `memory["licid_end_cost"]`),
## not in the definition, and survives the rewrite; "You control enchanted
## creature" is printed text (Dominating Licid's second paragraph) and
## follows the new values. Ending the effect returns it to [param values].
func licid_rewrite(inst: CardInstance, values: CardData) -> CardData:
	if values == null or not is_licid_aura(inst):
		return values
	if values.licid_base != null:
		values = values.licid_base   # a licid Aura's values are its creature's (copiable_data)
	return _licid_derived(values)


## THE LICID'S EFFECT: [param licid] "loses this ability and becomes an
## Aura enchantment with enchant creature. Attach it to target creature."
## Called by [class CardData.LicidEffect] once the stack has re-checked the
## target. A licid that is an Aura already (a second activation, untapped
## in response) keeps its definition and moves to [param host]; each
## resolution is one more effect, and [method end_licid_effect] ends one
## at a time (`memory["licid_effects"]`). Attaching follows CR 701.3b: the
## licid that cannot be attached — to itself (CR 303.4d), to a host that
## left or stopped being a creature — stays an unattached Aura, which the
## state-based action puts into the graveyard (CR 704.5m). Returns true
## when it is attached to [param host].
##
## SIMPLIFIED (the engine-wide CR 613 entry, docs/ROADMAP.md): CR 613.7e
## gives an Aura a NEW timestamp when it becomes attached; the licid keeps
## the one it entered with, because [member CardInstance.layer_timestamp]
## is also this engine's object identity (control rows, cost records,
## Animate Dead's raise) — as for every Aura moved after it entered. Its
## grants are ordered against another source's timestamped layer-6 change
## by its entry. (Under Humility a creature licid has no ability to
## activate, so Humility itself never meets the gap.)
func become_licid_aura(licid: CardInstance, host: CardInstance) -> bool:
	if licid == null or not is_present(licid):
		return false
	var aura := licid.data if licid.data.licid_base != null else _licid_derived(licid.data)
	_rec(licid, &"data")
	_rec(licid, &"memory")
	_rec(licid, &"attached_to")
	var old_host := find_instance(licid.attached_to)
	if old_host != null:
		_rec(old_host, &"attachments")
		old_host.attachments.erase(licid.id)
	licid.attached_to = -1
	# The end cost is the EFFECT's ("You may pay {end} to end this
	# effect"), read off the licid as its first effect begins and kept on
	# the instance, where a later copy cannot rewrite it ([method
	# licid_rewrite]).
	if not licid.memory.get("licid_end_cost") is ManaCost:
		var end_cost: ManaCost = licid.data.licid_end_cost
		licid.memory["licid_end_cost"] = end_cost if end_cost != null else ManaCost.parse("")
	licid.data = aura
	licid.memory["licid_effects"] = int(licid.memory.get("licid_effects", 0)) + 1
	# CR 506.4: a permanent that stops being a creature leaves combat.
	if combat.attackers.has(licid.id) or combat.blocks.has(licid.id):
		remove_from_combat(licid)
	_battlefield_changed()
	recalculate()
	var attached := host != null and host != licid and is_present(host) \
		and aura_can_enchant(licid, host)
	if attached:
		_rec(host, &"attachments")
		licid.attached_to = host.id
		host.attachments.append(licid.id)
		log_line("%s becomes an Aura attached to %s" % [licid.data.card_name,
			host.data.card_name], licid)
	else:
		log_line("%s becomes an Aura but can't be attached" % licid.data.card_name, licid)
	recalculate()
	check_state_based_actions()
	_emit_state()
	return attached


## The cost of ending [param licid]'s effect ({0} for a licid that names
## none): the one recorded as the effect began ([method
## become_licid_aura]) — a later copy rewrites the definition, not the
## effect — else its definition's.
func _licid_end_cost(licid: CardInstance) -> ManaCost:
	var stored: Variant = licid.memory.get("licid_end_cost")
	if stored is ManaCost:
		return stored
	var cost: ManaCost = licid.data.licid_end_cost
	return cost if cost != null else ManaCost.parse("")


## "You may pay {end} to end this effect" (CR 116.2c): [param pid], the
## licid's controller, holding priority, pays the cost — floating mana
## first, then the payer's mana sources through the shared planner
## ([method try_pay]) — and one licid effect ends: with none left the
## licid is its creature self again, unattached, IN PLACE (still tapped,
## no new sickness). No stack: nobody can respond, and [param pid] keeps
## priority (CR 116.3). Refused, with nothing paid, when unaffordable, in
## the 1997 damage-prevention window, without priority or for anyone
## else's licid. "" on success, else the refusal.
func end_licid_effect(pid: int, licid: CardInstance) -> String:
	var why := _special_action_gate(pid)
	if why != "":
		return why
	if not is_licid_aura(licid) or not is_present(licid):
		return "that effect has already ended"
	if licid.controller_id != pid:
		return "that is not yours to end"
	var cost := _licid_end_cost(licid)
	if not can_afford_cost(pid, cost):
		return "not enough mana to pay %s" % str(cost)
	if not try_pay(pid, cost):
		return "not enough mana to pay %s" % str(cost)
	# Paying taps sources and announces the state; a synchronous listener
	# could in principle have moved the game on (see settle_delayed_trigger).
	if not is_licid_aura(licid) or not is_present(licid):
		return "that effect has already ended"
	log_line("%s pays %s to end %s's effect" % [players[pid].player_name, str(cost),
		licid.data.card_name], licid, "", pid)
	var left := int(licid.memory.get("licid_effects", 1)) - 1
	if left > 0:
		_rec(licid, &"memory")
		licid.memory["licid_effects"] = left
		_emit_state()
	else:
		_end_licid_aura(licid)
	_resume_priority(pid)
	return ""


## The swap back: [param licid]'s pre-effect definition, unattached.
func _end_licid_aura(licid: CardInstance) -> void:
	_rec(licid, &"data")
	_rec(licid, &"memory")
	_rec(licid, &"attached_to")
	var host := find_instance(licid.attached_to)
	if host != null:
		_rec(host, &"attachments")
		host.attachments.erase(licid.id)
	licid.attached_to = -1
	licid.data = licid.data.licid_base
	licid.memory.erase("licid_effects")
	licid.memory.erase("licid_end_cost")
	log_line("%s is a creature again" % licid.data.card_name, licid)
	_battlefield_changed()
	recalculate()
	check_state_based_actions()
	_emit_state()


## Is [param source]'s static effect being ignored by [param pid] this
## turn (CR 116.2d — Volrath's Curse, [method ignore_static_effect])? The
## card's own statics and bans ask this and stand aside for that player.
## "Until end of turn" is the turn number it was taken in, and the cleanup
## step erases it (CR 514.2, [method _cleanup_step]) before anyone may
## receive priority there.
func effect_ignored_by(source: CardInstance, pid: int) -> bool:
	if source == null:
		return false
	var ignored: Variant = source.memory.get("ignored")
	return ignored is Dictionary and int((ignored as Dictionary).get(pid, -1)) == turn_number


## The seat [param source]'s ignore action is offered to — the card's own
## PAYER when it names one (Damping Engine's "that player", the one who
## controls the most permanents — Pack 10 E9, [method
## CardData.ignorable_by_sacrifice]), else the controller of the permanent
## it enchants — or -1 when none (not such a card, not attached, gone, or
## its abilities are lost or have ceased — a tapped artifact under the 1997
## rule: no effect left to ignore).
func _ignore_payer(source: CardInstance) -> int:
	if source == null or source.data.ignore_effect_sacrifice.is_empty() \
			or not is_present(source) or source.cur_abilities_silenced \
			or source.cur_statics_suspended:
		return -1
	var payer: Callable = source.data.ignore_effect_sacrifice.get("payer", Callable())
	if payer.is_valid():
		return int(payer.call(self, source))
	var host := find_instance(source.attached_to)
	return host.controller_id if is_present(host) else -1


## The permanents [param pid] may sacrifice to ignore [param source].
func _ignore_bodies(pid: int, source: CardInstance) -> Array[CardInstance]:
	var filter: Callable = source.data.ignore_effect_sacrifice.get("filter", Callable())
	var out: Array[CardInstance] = []
	for inst in players[pid].battlefield:
		if is_present(inst) and (not filter.is_valid() or bool(filter.call(inst))):
			out.append(inst)
	return out


## "That creature's controller may sacrifice a permanent of their choice
## for that player to ignore this effect until end of turn" (Volrath's
## Curse, CR 116.2d, [member CardData.ignore_effect_sacrifice]). The
## sacrifice is a COST question: a seat that wants to be asked is HELD on
## it before anything moves ([method _hold_cost_choice]) and the action is
## replayed with the answer ([method answer_choice]), or withdrawn
## ([method cancel_choice]). Then the ignore is recorded for [param pid]
## for this turn, the body is sacrificed, and [param pid] keeps priority.
## "" on success (or while held), else the refusal.
func ignore_static_effect(pid: int, source: CardInstance) -> String:
	_begin_cost_choices()
	var why := _special_action_gate(pid)
	if why != "":
		return why
	if _ignore_payer(source) != pid:
		return "that effect is not yours to ignore"
	if effect_ignored_by(source, pid):
		return "you already ignore %s this turn" % source.data.card_name
	var desc := String(source.data.ignore_effect_sacrifice.get("desc", "permanent"))
	var bodies := _ignore_bodies(pid, source)
	if bodies.is_empty():
		return "you have no %s to sacrifice" % desc
	var question := _cost_question(pid, source, PlayerChoice.Kind.CARD,
		PlayerChoice.sacrifice_prompt(desc))
	question.candidates = bodies
	if _hold_cost_choice(question, {"kind": "special", "pid": pid,
			"action": "ignore_effect", "inst": source}):
		return ""
	var pick := _ask_cost_card(pid, source, bodies, question.prompt)
	log_line("%s sacrifices %s to ignore %s this turn" % [players[pid].player_name,
		pick.data.card_name, source.data.card_name], source, "", pid)
	# Recorded first: a sacrifice that takes the Curse with it (its own
	# host) leaves nothing to remember, and its memory goes with it.
	_rec(source, &"memory")
	var ignored: Dictionary = {}
	if source.memory.get("ignored") is Dictionary:
		ignored = (source.memory["ignored"] as Dictionary).duplicate()
	ignored[pid] = turn_number
	source.memory["ignored"] = ignored
	sacrifice_permanent(pick)
	recalculate()
	check_state_based_actions()
	_resume_priority(pid)
	return ""


## The refusals every E3 special action shares: the common priority-action
## gates, priority itself (CR 116.2c-d), and the 1997 damage-prevention
## window.
func _special_action_gate(pid: int) -> String:
	var err := _act_precheck(pid)
	if err != "":
		return err
	if priority_player != pid:
		return "you don't have priority"
	if awaiting_damage_prevention or awaiting_regeneration:
		return "no other kind of fast effects or spells are permitted " \
			+ "during damage prevention"
	return ""


## Every special action [param pid] holds right now, whether or not it can
## be taken this moment — what a front end lists (greyed with [method
## special_action_refusal]). Each row: `kind` ("settle", "licid_end",
## "ignore_effect"), `id` (the delayed-trigger entry id for `settle`, the
## permanent's instance id otherwise), `label` (the menu line), `cost` (a
## [ManaCost]; {0} for an ignore), `by` (= [param pid]), `card` (the
## permanent concerned, or the ransom's source), `desc`; an ignore row also
## has `sacrifice` (what must be sacrificed). The `settle` rows are
## [method settleable_delayed_triggers] word for word as the duel screen
## labels them.
func special_actions(pid: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if pid < 0 or pid >= players.size():
		return out
	for entry in settleable_delayed_triggers(pid):
		var cost: ManaCost = entry["settle_cost"]
		out.append({"kind": "settle", "id": int(entry["id"]), "by": pid,
			"cost": cost, "card": entry.get("source"), "desc": String(entry["desc"]),
			"label": "Pay %s: %s" % [str(cost), String(entry["desc"])]})
	for inst in all_battlefield():
		if not is_present(inst):
			continue
		if is_licid_aura(inst) and inst.controller_id == pid:
			var end_cost := _licid_end_cost(inst)
			out.append({"kind": "licid_end", "id": inst.id, "by": pid,
				"cost": end_cost, "card": inst,
				"desc": "end %s's effect" % inst.data.card_name,
				"label": "Pay %s: end %s's effect" % [str(end_cost), inst.data.card_name]})
		if _ignore_payer(inst) == pid and not effect_ignored_by(inst, pid):
			var what := String(inst.data.ignore_effect_sacrifice.get("desc", "permanent"))
			var article := "an" if what.length() > 0 and "aeiou".contains(what[0].to_lower()) else "a"
			out.append({"kind": "ignore_effect", "id": inst.id, "by": pid,
				"cost": ManaCost.parse(""), "card": inst, "sacrifice": what,
				"desc": "ignore %s this turn" % inst.data.card_name,
				"label": "Sacrifice %s %s: ignore %s this turn" % [article, what,
					inst.data.card_name]})
	return out


## [param row] as [method special_actions] lists it NOW for [param pid]
## (matched by kind and id), or {} when it is no longer on offer.
func _live_special_row(pid: int, row: Dictionary) -> Dictionary:
	var kind := String(row.get("kind", ""))
	var id := int(row.get("id", -1))
	for live in special_actions(pid):
		if String(live["kind"]) == kind and int(live["id"]) == id:
			return live
	return {}


## Why [param pid] can't take [param row] right now, in the engine's own
## words, or "" — pure, for a front end to grey a row with. The action
## itself stays the referee ([method take_special_action]).
func special_action_refusal(pid: int, row: Dictionary) -> String:
	var live := _live_special_row(pid, row)
	if live.is_empty():
		return "That special action is no longer available."
	var kind := String(live["kind"])
	var why := ""
	if kind == "settle":
		# The ransom's own door refuses exactly these (settle_delayed_trigger).
		why = _act_precheck(pid)
		if why == "" and priority_player != pid:
			why = "you don't have priority"
	else:
		why = _special_action_gate(pid)
	if why != "":
		return why
	match kind:
		"settle", "licid_end":
			if not can_afford_cost(pid, live["cost"]):
				return "not enough mana to pay %s" % str(live["cost"])
		"ignore_effect":
			if _ignore_bodies(pid, live["card"]).is_empty():
				return "you have no %s to sacrifice" % String(live["sacrifice"])
	return ""


## Take [param row] (as [method special_actions] listed it) for
## [param pid]. The row is found again in the live list first, so a stale
## menu is refused rather than acted on; then the action's own door runs:
## [method settle_delayed_trigger], [method end_licid_effect] or
## [method ignore_static_effect]. "" on success (or while a sacrifice
## question is held), else the refusal, verbatim.
func take_special_action(pid: int, row: Dictionary) -> String:
	var live := _live_special_row(pid, row)
	if live.is_empty():
		return "That special action is no longer available."
	match String(live["kind"]):
		"settle":
			return settle_delayed_trigger(pid, int(live["id"]))
		"licid_end":
			return end_licid_effect(pid, live["card"])
		"ignore_effect":
			return ignore_static_effect(pid, live["card"])
	return "That special action is no longer available."


## Re-issue a special action held on its cost question ([method
## _replay_cost_action]'s `special` kind).
func _replay_special_action(action: Dictionary) -> String:
	match String(action.get("action", "")):
		"ignore_effect":
			return ignore_static_effect(int(action["pid"]), action["inst"])
	return ""


# --- Pack 9 E2: Spell payment (buyback, granted alternative costs, static flash) ---
#
# A spell's PAYMENT ROWS are what its caster chooses between as it is
# announced (CR 601.2b): its printed rows — the plain "Pay <cost>", the
# modes of a modal spell, the alternative costs and BUYBACK rows its own
# card declares ([method CardData.with_alternative_cost], [method
# CardData.with_buyback]) — and then the rows a permanent GRANTS it
# ([method CardData.with_granted_alternative_cost]: Dream Halls, Aluren).
# `cast_spell`'s `mode` is an index into [method payment_rows]; with
# nothing granting a row the list is exactly `data.modes` (or the one
# implicit row of a non-modal card), so no existing index moves. A
# granted row PAYS differently and casts the printed row it was built on:
# its `effects_mode` is the index the stack item, the target plan, a copy
# and the fizzle check read.

## Every PAYMENT ROW [param pid] may cast [param inst] with right now, in
## `cast_spell` mode order: `{label, effects, payment, effects_mode,
## granted_by}` — `payment` empty for a row that pays the printed cost,
## `effects_mode` the printed row whose spell it casts, `granted_by` the
## id of the permanent granting the row (-1 for the card's own). Granted
## rows follow the printed ones: one per granted alternative per printed
## row that is not itself an alternative cost (only one alternative cost
## may be applied, CR 118.9a); a printed BUYBACK row keeps its buyback
## (an additional cost, payable on top — the Dream Halls ruling). Pure
## reads; the rows are derived from the board every time, never stored.
func payment_rows(pid: int, inst: CardInstance) -> Array:
	var data := inst.data
	var printed: Array = data.modes if data.is_modal() else [{
		"label": "Pay " + (data.cost.text if data.cost.text != "" else "{0}"),
		"effects": data.spell_effects}]
	var rows: Array = []
	for i in printed.size():
		var row: Dictionary = (printed[i] as Dictionary).duplicate()
		row["effects_mode"] = i
		row["granted_by"] = -1
		rows.append(row)
	if inst.is_land():
		return rows   # lands are played, never cast (CR 305.1)
	for source in _p9e2_modifiers("alternative_cost"):
		var offered: Array = (source.data.cost_modifier["alternative_cost"] as Callable) \
			.call(self, pid, inst, source)
		for alt in offered:
			for i in printed.size():
				if is_alternative_payment(Dictionary(printed[i]).get("payment", {})):
					continue
				rows.append(_p9e2_granted_row(printed[i], i, alt, source))
	# Pack 10 E5 — "you may play that card without paying its mana cost"
	# (Temporal Aperture): a card a FREE zone permission covers where it
	# lies gets one "Without paying its mana cost" row per printed row that
	# is not itself an alternative cost (only one may apply, CR 118.9a) —
	# after every other row, so no index moves ([method _zone_free_row]).
	if inst.zone == Mtg.Zone.GRAVEYARD or inst.zone == Mtg.Zone.LIBRARY:
		var free := _zone_free_permission(pid, inst)
		if not free.is_empty():
			for i in printed.size():
				if is_alternative_payment(Dictionary(printed[i]).get("payment", {})):
					continue
				rows.append(_zone_free_row(printed[i], i, free))
	return rows


## Is [param payment] (a row's `payment`) an ALTERNATIVE cost — one that
## replaces the mana cost (CR 118.9: Fireblast's Mountains, a pitch, a
## granted row) — rather than the printed cost with or without buyback?
static func is_alternative_payment(payment: Dictionary) -> bool:
	return not payment.is_empty() and (bool(payment.get("alt", false))
		or not bool(payment.get("buyback", false)))


## The `payment` of row [param mode] of [param data] cast by [param pid]
## ([method payment_rows]); `{}` for a row that pays the printed cost.
## The card's own rows are read off the definition, as
## [method CardData.payment_option] reads them; a GRANTED row needs the
## spell — [param inst], or, for a caller that only holds the definition
## (the AI planners price `spell_cost_for(pid, data, x, mode)`), a card of
## that definition [param pid] may play. Every payment helper below asks
## this instead of `data.payment_option`.
func payment_option_for(pid: int, data: CardData, mode: int,
		inst: CardInstance = null) -> Dictionary:
	if mode < maxi(data.modes.size(), 1):
		return data.payment_option(mode)
	if pid < 0 or pid >= players.size():
		return {}
	var spell := inst if inst != null else _p9e2_stand_in(pid, data)
	if spell == null:
		return {}
	var rows := payment_rows(pid, spell)
	return Dictionary(rows[mode].get("payment", {})) if mode < rows.size() else {}


## Could [param pid] pay row [param mode] of [param inst] now — its
## non-mana costs ([method _spell_cost_checks] at X = 0, an additional
## sacrifice's body) and its mana with every surcharge and the Torch floor,
## from the pool or, when [param potential], from what the planner can
## still tap? "" when payable, else why not. Timing and targets are the
## caller's ([method spell_announce_refusal], [method cast_refusal]). The
## question a row menu asks of each row of [method payment_rows].
func payment_row_refusal(pid: int, inst: CardInstance, mode: int, potential := true) -> String:
	var row := _p9e2_resolve_row(pid, inst, mode)
	if String(row["error"]) != "":
		return String(row["error"])
	mode = int(row["mode"])
	var why := _spell_cost_checks(pid, inst, 0, mode)
	if why != "":
		return why
	if not inst.data.additional_sacrifice.is_empty():
		why = String(spell_cost_bodies(pid, inst)["error"])
		if why != "":
			return why
	var payment := spell_payment(pid, inst.data, 0, 1, inst, mode)
	var cost: ManaCost = payment["cost"]
	var extra := int(payment["extra"]) \
		+ targeting_surcharge_floor(pid, inst.data, inst, int(row["effects_mode"]))
	if ManaPlanner.cost_is_free(cost) and extra <= 0:
		return ""
	var p := players[pid]
	if p.mana_pool.can_pay(cost, extra, payment["usage"], p.mana_substitutions) \
			or (p.any_color_spells > 0 and p.mana_pool.can_pay(cost, extra, payment["usage"],
				p.mana_substitutions, true)):
		return ""
	if potential and not ManaPlanner.plan(self, pid, cost, extra, payment["usage"]).is_empty():
		return ""
	return "not enough mana for %s" % inst.data.card_name


## How many spells [param pid] has cast this turn — every spell, whatever
## its type, never a copy (a copy is not cast, CR 707.10) — read off
## [member spells_cast_this_turn], which cast_spell appends and cleanup
## clears (journaled with the turn's fields). "Cast this spell only if
## you've cast another spell this turn" (Skyshroud Condor) asks it from
## its `cast_condition`, before the spell itself is counted.
func spells_cast_count(pid: int) -> int:
	if pid < 0 or pid >= spells_cast_this_turn.size():
		return 0
	return (spells_cast_this_turn[pid] as Array).size()


## Was BUYBACK paid for the spell [param inst] on the stack? (Its stack
## item remembers; a copy carries the record but is never returned.)
func buyback_paid(inst: CardInstance) -> bool:
	var item := find_stack_item(inst)
	return item != null and bool(item.cost_paid.get("buyback", false))


## Every battlefield permanent radiating the [member CardData.cost_modifier]
## [param key] whose static works now ([method cost_modifier_works]), in
## timestamp order. Walks the cost-modifier index only — usually empty.
func _p9e2_modifiers(key: String) -> Array[CardInstance]:
	all_battlefield()
	var out: Array[CardInstance] = []
	for source in _battlefield_cost_modifiers:
		if (source.data.cost_modifier.get(key, Callable()) as Callable).is_valid() \
				and cost_modifier_works(source):
			out.append(source)
	return out


## The granted row [param alt] (see [method
## CardData.with_granted_alternative_cost]) of [param source] built on
## printed row [param base_row] (index [param index]).
func _p9e2_granted_row(base_row: Dictionary, index: int, alt: Dictionary,
		source: CardInstance) -> Dictionary:
	var base: Dictionary = base_row.get("payment", {})
	var mana := ManaCost.parse(String(alt.get("mana", "")))
	var pay := {"cost": mana, "alt": true, "granted_by": source.id}
	var label := String(alt.get("label", "Alternative cost"))
	if bool(base.get("buyback", false)):
		pay["cost"] = CardData.sum_costs(mana, base["buyback_cost"])
		pay["buyback"] = true
		pay["buyback_cost"] = base["buyback_cost"]
		pay["buyback_text"] = base.get("buyback_text", "")
		label = "%s with buyback (%s)" % [label, String(base.get("buyback_text", ""))]
	var groups: Array = alt.get("object_costs", [])
	groups = groups + Array(base.get("object_costs", []))
	if not groups.is_empty():
		pay["object_costs"] = groups
	var life := int(alt.get("life", 0)) + int(base.get("life", 0))
	if life > 0:
		pay["life"] = life
	if bool(alt.get("flash", false)):
		pay["flash"] = true
	return {"label": "%s (%s)" % [label, source.data.card_name], "effects": base_row["effects"],
		"payment": pay, "effects_mode": index, "granted_by": source.id}


## A card of [param data] that [param pid] may play — the spell a caller
## holding only the definition means (see [method payment_option_for]).
func _p9e2_stand_in(pid: int, data: CardData) -> CardInstance:
	for card in players[pid].hand:
		if card.data == data:
			return card
	for card in playable_cards(pid):
		if card.data == data:
			return card
	return null


## Row [param mode] of [param inst] for [param pid], resolved:
## `{error, mode, effects_mode, payment}`. A printed row is itself; a
## granted row is checked against the board as it stands; a non-modal
## card that is granted nothing ignores its mode, as it always did.
func _p9e2_resolve_row(pid: int, inst: CardInstance, mode: int) -> Dictionary:
	var data := inst.data
	var printed := maxi(data.modes.size(), 1)
	if mode >= 0 and mode < printed:
		var m := mode if data.is_modal() else 0
		return {"error": "", "mode": m, "effects_mode": m, "payment": data.payment_option(m)}
	if mode >= printed:
		var rows := payment_rows(pid, inst)
		if mode < rows.size():
			return {"error": "", "mode": mode, "effects_mode": int(rows[mode]["effects_mode"]),
				"payment": Dictionary(rows[mode].get("payment", {}))}
		if not data.is_modal() and rows.size() == printed:
			return {"error": "", "mode": 0, "effects_mode": 0, "payment": {}}
	elif not data.is_modal():
		return {"error": "", "mode": 0, "effects_mode": 0, "payment": {}}
	return {"error": "%s has no mode %d" % [data.card_name, mode], "mode": 0,
		"effects_mode": 0, "payment": {}}


## Is the instant-speed cast of [param inst] in a row with [param payment]
## allowed? A row that grants flash (Aluren) is the only door when nothing
## else gives the spell flash: "You can't choose to cast a creature as
## though it had flash via Aluren and still pay the mana cost" (Aluren
## ruling, 2004-10-04). "" when the timing is open for this row.
func _p9e2_row_timing_refusal(pid: int, inst: CardInstance, payment: Dictionary) -> String:
	if inst.is_type(Mtg.CardType.INSTANT) or sorcery_timing_open(pid) \
			or _flash_without_rows(pid, inst) or bool(payment.get("flash", false)):
		return ""
	return "%s can be cast at instant speed only without paying its mana cost" \
		% inst.data.card_name


## Does a GRANTED row give [param inst] flash for [param pid] (Aluren)?
func _p9e2_row_flash(pid: int, inst: CardInstance) -> bool:
	if inst.is_land():
		return false
	for source in _p9e2_modifiers("alternative_cost"):
		var offered: Array = (source.data.cost_modifier["alternative_cost"] as Callable) \
			.call(self, pid, inst, source)
		for alt in offered:
			if bool(Dictionary(alt).get("flash", false)):
				return true
	return false


## Does a permanent's STATIC flash permission cover [param inst] for
## [param pid] (Rootwater Shaman, [method CardData.with_granted_flash])?
func _p9e2_static_flash(pid: int, inst: CardInstance) -> bool:
	for source in _p9e2_modifiers("flash"):
		if bool((source.data.cost_modifier["flash"] as Callable).call(self, pid, inst, source)):
			return true
	return false


## [param cost] (a buyback row's total) with the BUYBACK modifiers of the
## board applied (Memory Crystal, [method CardData.with_buyback_modifier]):
## their sum, as a reduction, eats only the buyback's own GENERIC mana —
## never below zero, never its pips, never the rest of the spell (CR
## 601.2f; "Only affects generic mana portions of Buyback costs", "Can't
## reduce the cost below zero").
func _p9e2_buyback_adjusted(pid: int, data: CardData, cost: ManaCost,
		buyback: ManaCost) -> ManaCost:
	if buyback == null:
		return cost
	var total := 0
	for source in _p9e2_modifiers("buyback"):
		total += int((source.data.cost_modifier["buyback"] as Callable).call(self, pid, data, source))
	if total < 0:
		var cut := mini(-total, buyback.generic)
		return cost.minus_generic(cut) if cut > 0 else cost
	if total > 0:
		return CardData.sum_costs(cost, ManaCost.parse("{%d}" % total))
	return cost


## A resolved spell whose buyback was paid goes to its OWNER's hand
## instead of the graveyard (CR 702.27a, 608.2n). Never a graveyard, so a
## graveyard replacement (Bösium Strip's "exile it instead", Forbidden
## Crypt) has nothing to replace, and the Strip's mark is spent.
func _p9e2_return_to_hand(inst: CardInstance) -> void:
	_rec_move(inst, inst.owner_id, Mtg.Zone.HAND)
	if inst.graveyard_exile_spell:
		_rec(inst, &"graveyard_exile_spell")
		inst.graveyard_exile_spell = false
	inst.zone = Mtg.Zone.HAND
	players[inst.owner_id].hand.append(inst)
	log_line("%s returns to %s's hand (buyback)" % [inst.data.card_name,
		players[inst.owner_id].player_name], inst)


## [method cast_spell]'s "not enough mana" refusal for row [param mode]:
## the printed cost, as it always said — plus the buyback a buyback row
## adds, or a granted row's own mana instead. It still begins "not enough
## mana" ([method is_unpaid_refusal]).
func _p9e2_unpaid_refusal(pid: int, inst: CardInstance, mode: int, surcharge: int) -> String:
	var row_pay := payment_option_for(pid, inst.data, mode, inst)
	var shown := inst.data.cost.text
	if row_pay.has("granted_by"):
		var own: ManaCost = row_pay["cost"]
		shown = own.text if own.text != "" else "{0}"
	elif bool(row_pay.get("buyback", false)):
		shown += " with buyback %s" % String(row_pay.get("buyback_text", ""))
	if surcharge > 0:
		return "not enough mana for %s (%s plus {%d} more)" % [
			inst.data.card_name, shown, surcharge]
	return "not enough mana for %s (%s)" % [inst.data.card_name, shown]


# --- Pack 9 E7: Cost and target vocabulary ---

## The seat that CHOOSES the targets of trigger [param item] (CR 603.3d —
## the card says whose choice it is): [member TriggeredAbility
## .target_chooser]'s answer, or the trigger's controller when it names
## nobody (or a seat that does not exist). Pandemonium's "any target of
## THEIR choice" is the entering creature's controller. The trigger itself
## stays its controller's: legality and the fizzle check are judged from
## that seat; only the target questions go to this one.
func trigger_chooser(item: StackItem) -> int:
	if item == null:
		return -1
	if item.trigger == null or not item.trigger.target_chooser.is_valid():
		return item.controller
	var seat := int(item.trigger.target_chooser.call(self, item.card, item.event))
	return seat if seat >= 0 and seat < players.size() else item.controller


## While a trigger's legal targets are RANKED with its [member
## TriggeredAbility.target_order]: the seat whose preference the ranking
## is — its chooser ([method trigger_chooser]); -1 at any other time. The
## order of a trigger somebody else chooses for reads this rather than
## [method controller_acting_for] (Pandemonium: the entering creature's
## controller wants the best target for THEM).
func ranking_chooser() -> int:
	return trigger_chooser(_ranking_item) if _ranking_item != null else -1


## The ACTIVATED or TRIGGERED ability on the stack with stack id
## [param item_id], or null — [method find_stack_ability]'s sibling for
## "target spell or ability" (TargetSpec.Kind.SPELL_OR_ABILITY), which
## names a trigger too. A spell's item is never returned: a spell is named
## by its card ([method find_stack_item]).
func find_stack_object(item_id: int) -> StackItem:
	for item in stack:
		if item.id == item_id and item.kind != Mtg.StackKind.SPELL:
			return item
	return null


## The stack object a "target spell or ability" ref names: an ability
## ref's item ([method find_stack_object]), a card ref's SPELL item. Null
## when it is not (or no longer) on the stack.
func stack_item_for_ref(ref: TargetRef) -> StackItem:
	if ref == null or ref.is_player or ref.is_damage:
		return null
	if ref.is_ability:
		return find_stack_object(ref.ability_id)
	var inst := find_instance(ref.instance_id)
	if inst == null or inst.zone != Mtg.Zone.STACK:
		return null
	var item := find_stack_item(inst)
	return item if item != null and item.kind == Mtg.StackKind.SPELL else null


## Does [param item] target [param inst] and NOTHING ELSE — "target spell
## or ability that targets only this creature" (Silver Wyvern)? Every
## target it has must name [param inst]; an object with no target at all
## does not qualify. Pure.
static func stack_item_targets_only(item: StackItem, inst: CardInstance) -> bool:
	if item == null or inst == null or item.targets.is_empty():
		return false
	for ref in item.targets:
		if ref == null or ref.is_player or ref.is_damage or ref.is_ability \
				or ref.instance_id != inst.id:
			return false
	return true


## RETARGET the stack object with stack id [param item_id] — a spell, an
## activated or a triggered ability (CR 115.7: "change the target of target
## spell or ability" — Silver Wyvern): its target slot [param index]
## becomes [param ref]. The new target must be legal for the object's OWN
## targeting — re-planned with the ref in place, so every restriction and
## the no-duplicate rule still hold; the changer's own extra ("the new
## target must be a creature") is the caller's to apply. A divided share
## stays with the slot. Journaled; the new target BECOMES the target. True
## when the slot was replaced. A spell goes through [method retarget_spell],
## of which this is the sibling.
func retarget_stack_item(item_id: int, index: int, ref: TargetRef) -> bool:
	var item: StackItem = null
	for candidate in stack:
		if candidate.id == item_id:
			item = candidate
			break
	if item == null or ref == null or index < 0 or index >= item.targets.size():
		return false
	if item.kind == Mtg.StackKind.SPELL:
		return item.card != null and retarget_spell(item.card, index, ref)
	var old_ref: TargetRef = item.targets[index]
	var replacement := ref.with_amount(old_ref.amount)
	var replacements: Array[TargetRef] = item.targets.duplicate()
	replacements[index] = replacement
	if item.kind == Mtg.StackKind.ABILITY:
		var plan := TargetPlan.for_effects(self, item.effects, replacements, item.x_value, item.card)
		if plan.error != "":
			return false
		_rec(item, &"targets")
		_rec(item, &"target_groups")
		item.targets = plan.flat()
		item.target_groups = plan.groups
		_pin_new_target(item, replacement)   # the object named NOW (CR 400.7)
	else:
		if not _trigger_retarget_legal(item, index, replacement):
			return false
		for field in [&"targets", &"target_groups", &"trigger_target_incarnations", &"description"]:
			_rec(item, field)
		_set_trigger_targets(item, replacements)
	log_line("%s's ability is redirected to %s" % [
		item.card.data.card_name if item.card != null else "An ability", target_label(replacement)])
	if not replacement.same_object(old_ref):
		_announce_target_ref(item, replacement)   # CR 115.7
	_emit_state()
	return true


## The legal NEW targets of a stack object with exactly ONE target — a
## spell ([method single_spell_retargets]), an activated or a triggered
## ability: every legal target of its own spec except the current one,
## each one [method retarget_stack_item] would accept. Pure.
func single_target_retargets(item: StackItem) -> Array[TargetRef]:
	var out: Array[TargetRef] = []
	if item == null or item.targets.size() != 1:
		return out
	if item.kind == Mtg.StackKind.SPELL:
		return single_spell_retargets(item.card) if item.card != null else out
	var current: TargetRef = item.targets[0]
	var spec: TargetSpec = null
	if item.kind == Mtg.StackKind.ABILITY:
		for effect in item.effects:
			if effect.target_spec != null:
				spec = effect.target_spec
				break
	elif item.trigger != null:
		spec = item.trigger.target_spec
	if spec == null:
		return out
	# From the item's controller, the seat its target is judged from on
	# resolution (CR 603.3a, 113.7a; campaign 2026-12-02).
	for ref in spec.legal_targets_from(self, item.card, [], item.controller):
		if ref.same_object(current):
			continue
		var candidate := ref.with_amount(current.amount)
		if item.kind == Mtg.StackKind.ABILITY:
			var trial: Array[TargetRef] = [candidate]
			if TargetPlan.for_effects(self, item.effects, trial, item.x_value, item.card).error != "":
				continue
		elif not _trigger_retarget_legal(item, 0, candidate):
			continue
		out.append(candidate)
	return out


## May trigger [param item]'s target slot [param index] become
## [param ref]? Legal for that slot's own spec, judged from the trigger's
## CONTROLLER (CR 603.3a), and — within one slot of several same-spec
## targets ([method TriggeredAbility.targeting_up_to]) — not a target it
## already has.
func _trigger_retarget_legal(item: StackItem, index: int, ref: TargetRef) -> bool:
	var trig := item.trigger
	if trig == null or trig.target_spec == null:
		return false
	var multi_slot := trig.target_slot_count() > 1
	var spec: TargetSpec = trig.slot_spec(index) if multi_slot and index < trig.target_slot_count() \
		else trig.target_spec
	if not spec.is_legal(self, ref, item.card, [], item.controller):
		return false
	if not multi_slot:
		for i in item.targets.size():
			if i != index and item.targets[i].same_object(ref):
				return false
	return true


## THE ABILITY-COST FLOOR (Heartstone: "Activated abilities of creatures
## cost {1} less to activate. This effect can't reduce the mana in that
## cost to less than one mana" — CR 601.2f, 602.2b): the generic mana the
## reductions that SEE THE ABILITY take off [param cost] plus [param extra]
## — the payment [method ability_payment] has built so far, every other
## modifier and the X already in it. Each such modifier ([method
## CardData.with_ability_cost_reduction]) applies to what the ones before
## it left, in battlefield order, takes only generic mana and never leaves
## less total mana than its own floor — so two Heartstones turn {2}{G}
## into {G} and {3} into {1}. Gated like every cost modifier ([method
## cost_modifier_works]). A sibling of [method ability_surcharge], whose
## signature many callers share; that one does not include these, so a
## reader that prices an ability through it alone sees the unreduced cost.
func ability_floored_reduction(pid: int, source: CardInstance, ability: ActivatedAbility,
		cost: ManaCost, extra: int) -> int:
	all_battlefield()
	if _battlefield_cost_modifiers.is_empty():
		return 0
	var generic := cost.generic + extra
	var total := cost.mana_value() + extra
	var taken := 0
	for modifier in _battlefield_cost_modifiers:
		var row: Dictionary = modifier.data.cost_modifier.get("ability_floored", {})
		if row.is_empty() or not cost_modifier_works(modifier):
			continue
		var applies: Callable = row.get("applies", Callable())
		if applies.is_valid() and not bool(applies.call(self, pid, source, ability, modifier)):
			continue
		var cut := mini(int(row.get("amount", 0)), mini(generic, total - int(row.get("min_mana", 0))))
		if cut <= 0:
			continue
		taken += cut
		generic -= cut
		total -= cut
	return taken


# --- Pack 9 E8: Durations and caps ---

## Is [param inst] ENCHANTED — an Aura on the battlefield, not phased out,
## attached to it ("for as long as that creature is enchanted" — Rootwater
## Matriarch)?
func is_enchanted(inst: CardInstance) -> bool:
	if inst == null:
		return false
	for aura_id in inst.attachments:
		var aura := find_instance(aura_id)
		if aura != null and aura.zone == Mtg.Zone.BATTLEFIELD and not aura.phased_out \
				and aura.is_aura() and aura.attached_to == inst.id:
			return true
	return false


## Gain control of [param victim] for [param pid] FOR AS LONG AS
## [param predicate] holds of it — `func(game: MtgGame, victim:
## CardInstance) -> bool` (Rootwater Matriarch: "for as long as that
## creature is enchanted", CR 611.2b). The duration tracks the VICTIM:
## [param source] leaving the battlefield changes nothing (it is kept for
## display only); the predicate failing ends it, and so does the victim
## phasing out (702.26f); once ended it never revives. A predicate that
## does not hold right now means the duration ended before it began, and
## nothing happens. A control effect like the others (engine/core/
## control_layers.gd): timestamp order, journaled.
func gain_control_while(victim: CardInstance, pid: int, predicate: Callable,
		source: CardInstance = null) -> void:
	if not is_present(victim) or not predicate.is_valid():
		return
	if not bool(predicate.call(self, victim)):
		log_line("%s: the duration has already ended — no control change" % victim.data.card_name)
		return
	CONTROL_LAYERS.add(self, victim, pid, "while", null, false, false, true, predicate, source)
	recalculate()


## The until-end-of-turn TEXT CHANGES made this turn ([method change_text]
## with `until_eot` — Whim of Volrath): `{id, stamp, index, change}` — the
## object, its battlefield timestamp, where the change sits in its
## [member CardInstance.text_changes] and the change itself. Kept BESIDE the
## change, not in it, so every entry keeps the `{kind, from, to}` shape
## SGManalink validates (SgViewProtocol.text_effects). Emptied at cleanup by
## [method _expire_eot_text_changes]; journaled where it is written.
var _eot_text_changes: Array = []


## Drop every until-end-of-turn TEXT CHANGE ([member _eot_text_changes]) —
## [method _finish_cleanup] runs it with the turn's other "until end of
## turn" effects (CR 514.2). A change whose object has left the battlefield
## since went with it (the object is new, CR 400.7: its timestamp
## differs, and the zone change cleared its text). Journaled.
func _expire_eot_text_changes() -> void:
	if _eot_text_changes.is_empty():
		return
	_rec(self, &"_eot_text_changes")
	var due := _eot_text_changes
	_eot_text_changes = []
	# Latest first: an earlier change's index on the same object is still
	# right when its turn comes.
	for i in range(due.size() - 1, -1, -1):
		var row: Dictionary = due[i]
		var inst := find_instance(int(row["id"]))
		if inst == null or inst.layer_timestamp != int(row["stamp"]):
			continue
		var at := int(row["index"])
		if at >= inst.text_changes.size() or inst.text_changes[at] != row["change"]:
			continue
		_rec(inst, &"text_changes")
		inst.text_changes.remove_at(at)


# --- Pack 9 E6: Stack (delayed spells, "can't be countered") ---

## "This spell can't be countered" (Scragnoth; CR 101.2, 701.5): true when
## [param inst] is such a spell ([member CardData.cant_be_countered]).
## [method counter_spell] asks it, so EVERY counterspell — the shared
## CounterEffect, the card-local ones, "unless its controller pays" —
## leaves the spell on the stack; the AI and a UI read it before offering
## a counter. Exiling a spell from the stack is not countering it.
func spell_cant_be_countered(inst: CardInstance) -> bool:
	return inst != null and inst.data.cant_be_countered


## EXILE A SPELL FROM THE STACK without countering it (CR 701.5a — Ertai's
## Meddling works on a spell that can't be countered). Its stack item
## goes, the card goes to its OWNER's exile face up, and only then are
## [param count] counters of [param counter_kind] put on it ("exiles it
## with X delay counters on it"). Returns the SNAPSHOT of the choices the
## spell was cast with ([method StackItem.snapshot] plus the card's own
## memory, its targets' zone incarnations and its exile stamp) for
## [method put_exiled_spell_on_stack]; {} when nothing was exiled — not a
## spell on the stack, or a COPY, which off the stack simply ceases to
## exist (CR 707.10a). Journaled.
func exile_spell_from_stack(spell: CardInstance, counter_kind := "",
		count := 0) -> Dictionary:
	if spell == null or spell.zone != Mtg.Zone.STACK:
		return {}
	var item := find_stack_item(spell)
	if item == null or item.kind != Mtg.StackKind.SPELL:
		return {}
	var snapshot := item.snapshot()
	snapshot["memory"] = spell.memory.duplicate(true)
	snapshot["incarnations"] = _p9e6_target_incarnations(item)
	_spell_leaves_stack(spell, item)
	_rec(self, &"stack")
	stack.erase(item)
	if spell.is_copy:
		log_line("%s is exiled and ceases to exist" % spell.data.card_name, spell)
		if undo_log != null:
			_rec(spell, &"zone")
			_rec(self, &"_instances")
		spell.zone = Mtg.Zone.EXILE   # nowhere, really — it stops existing
		_instances.erase(spell.id)
		_emit_state()
		return {}
	_forget_x(spell)   # CR 107.3b off the stack; the snapshot keeps it
	_spell_goes_home(spell)   # the snapshot keeps the controller too
	if spell.graveyard_exile_spell:
		# Bösium Strip's "if it would be put into a graveyard, exile it
		# instead" ends as the spell stops being one (CR 400.7).
		_rec(spell, &"graveyard_exile_spell")
		spell.graveyard_exile_spell = false
	_rec_move(spell, spell.owner_id, Mtg.Zone.EXILE)
	_rec(spell, &"face_down")
	_rec(spell, &"counters")
	_enter_exile(spell)
	spell.face_down = false
	players[spell.owner_id].exile.append(spell)
	if counter_kind != "" and count > 0:
		spell.counters[counter_kind] = int(spell.counters.get(counter_kind, 0)) + count
		log_line("%s is exiled with %d %s counter%s on it" % [spell.data.card_name,
			count, counter_kind, "" if count == 1 else "s"], spell)
	else:
		log_line("%s is exiled" % spell.data.card_name, spell)
	snapshot["exile_entry"] = spell.exile_entry
	_emit_state()
	return snapshot


## "[That player] puts it onto the stack as a copy of the original spell"
## (Ertai's Meddling): the exiled CARD [param card] goes back on the stack
## carrying the choices of [param snapshot] ([method exile_spell_from_stack])
## — mode, X, targets, the paid-cost record and its memory (CR 707.10) —
## under the snapshot's controller. It is PUT there, not cast: no
## SPELL_CAST, no "spells cast this turn", no cast row for "a creature you
## cast this turn". Its counters stay behind (CR 122.2). A target that
## changed zones since is a new object (CR 400.7) and is no longer this
## spell's target, so the usual fizzle check settles the rest when it
## resolves. It resolves like any spell: an instant or sorcery into its
## owner's graveyard, a permanent spell onto the battlefield as the card.
## Returns the new stack item, or null when [param card] is not in exile.
func put_exiled_spell_on_stack(card: CardInstance, snapshot: Dictionary) -> StackItem:
	if card == null or snapshot.is_empty() or card.zone != Mtg.Zone.EXILE \
			or not players[card.owner_id].exile.has(card):
		return null
	var item := StackItem.from_snapshot(snapshot, card)
	_p9e6_drop_moved_targets(item, snapshot.get("incarnations", {}))
	_pin_target_incarnations(item)   # what is left has not moved (CR 400.7)
	_rec_move(card, card.owner_id, Mtg.Zone.STACK)
	_rec(card, &"counters")
	_rec(card, &"memory")
	players[card.owner_id].exile.erase(card)
	_turn_face_up_leaving_exile(card)
	card.zone = Mtg.Zone.STACK
	if card.controller_id != item.controller:   # CR 110.2 (review 2026-10-21)
		_rec(card, &"controller_id")
		card.controller_id = item.controller
	card.counters = {}
	card.memory = (snapshot.get("memory", {}) as Dictionary).duplicate(true)
	card.memory.erase("flash_cast")   # not cast: no flash rider follows it
	card.memory.erase("flash_cast_serial")
	item.description = "%s puts %s onto the stack" % [
		players[item.controller].player_name, card.data.card_name]
	_rec_stack_push()
	item.id = _next_stack_id
	_next_stack_id += 1
	stack.append(item)
	_queue_target_announcement(item)
	log_line(item.description, card)
	if not card.data.stack_static_abilities.is_empty():
		recalculate()   # its statics function on the stack (CR 611.3)
	_emit_state()
	return item


## ERTAI'S MEDDLING, whole: [param spell]'s controller exiles it with
## [param delay_counters] counters of [param counter_kind] on it
## ([method exile_spell_from_stack]); at the beginning of each of THAT
## player's upkeeps, if that card is still exiled (the same object, CR
## 603.4 — checked as the upkeep begins and again on resolution), a counter
## is removed, and when none is left the player puts it onto the stack as
## a copy of the original spell ([method put_exiled_spell_on_stack]). The
## repeating delayed trigger (CR 603.7) is controlled by [param by], the
## controller of the spell or ability that did it (CR 603.7d), with
## [param source] as its source, and retires itself once spent or once the
## card has left exile. Returns false when nothing was exiled (a copy
## ceased to exist, or [param spell] is not a spell on the stack).
func delay_spell(spell: CardInstance, delay_counters: int, source: CardInstance,
		by: int, counter_kind := "delay") -> bool:
	if spell == null:
		return false
	var spell_name := spell.data.card_name
	var snapshot := exile_spell_from_stack(spell, counter_kind, delay_counters)
	if snapshot.is_empty():
		return false
	var pid := int(snapshot["controller"])
	var stamp := int(snapshot["exile_entry"])
	var trig := TriggeredAbility.new(Mtg.EventType.UPKEEP_START,
		_p9e6_delay_tick.bind(spell.id, stamp, counter_kind),
		"At the beginning of %s's upkeep, if %s is exiled, remove a %s counter from it. If it has none, it is put onto the stack as a copy of the original spell." % [
			players[pid].player_name, spell_name, counter_kind],
		_p9e6_delay_due.bind(pid, spell.id, stamp))
	schedule_delayed_trigger(trig, by, source, true, {"snapshot": snapshot},
		"%s: a %s counter comes off at %s's upkeep" % [spell_name, counter_kind,
			players[pid].player_name])
	return true


## "At the beginning of each of that player's upkeeps, if that card is
## exiled" — the trigger condition (CR 603.4: an intervening "if").
static func _p9e6_delay_due(game: MtgGame, _source: CardInstance, event: GameEvent,
		pid: int, card_id: int, stamp: int) -> bool:
	return int(event.data.get("player", -1)) == pid \
		and _p9e6_still_exiled(game, card_id, stamp)


static func _p9e6_still_exiled(game: MtgGame, card_id: int, stamp: int) -> bool:
	var card := game.find_instance(card_id)
	return card != null and card.zone == Mtg.Zone.EXILE and card.exile_entry == stamp \
		and game.players[card.owner_id].exile.has(card)


## The delayed trigger's resolution: the "if" again (CR 603.4), one counter
## off, and at none the spell comes back. The entry retires itself when it
## has nothing left to do.
static func _p9e6_delay_tick(game: MtgGame, _source: CardInstance, _event: GameEvent,
		card_id: int, stamp: int, counter_kind: String) -> void:
	var entry := game.current_delayed()
	var entry_id := int(entry.get("id", -1))
	if not _p9e6_still_exiled(game, card_id, stamp):
		game.retire_delayed_trigger(entry_id)
		return
	var card := game.find_instance(card_id)
	game._rec(card, &"counters")
	var left := int(card.counters.get(counter_kind, 0)) - 1
	if left > 0:
		card.counters[counter_kind] = left
	else:
		card.counters.erase(counter_kind)
	game.log_line("A %s counter is removed from %s (%d left)" % [counter_kind,
		card.data.card_name, maxi(left, 0)], card)
	if left > 0:
		return
	game.retire_delayed_trigger(entry_id)
	var memory: Dictionary = entry.get("memory", {})
	game.put_exiled_spell_on_stack(card, memory.get("snapshot", {}))


## The zone incarnation (CR 400.7) of every card [param item] targets, by
## instance id — [method _trigger_incarnation]'s reading. The one pinned
## as the spell was cast wins ([member StackItem.target_incarnations],
## review 2026-10-21): a target that had already left and come back
## before the spell was exiled is not its target when it returns either.
func _p9e6_target_incarnations(item: StackItem) -> Dictionary:
	var out := {}
	for ref in item.targets:
		if ref.is_player or ref.is_damage or ref.is_ability:
			continue
		if item.target_incarnations.has(ref.instance_id):
			out[ref.instance_id] = item.target_incarnations[ref.instance_id]
			continue
		var target := find_instance(ref.instance_id)
		if target != null:
			out[target.id] = _trigger_incarnation(target)
	return out


## Replace every card target of [param item] whose object has changed
## zones since [param incarnations] were read — or that was a SPELL then:
## that spell has resolved or left since, and a recast one is a new object
## — with a reference to nothing, which no target spec accepts (CR 400.7).
func _p9e6_drop_moved_targets(item: StackItem, incarnations: Dictionary) -> void:
	var swap := {}
	for ref in item.targets:
		if ref.is_player or ref.is_damage or ref.is_ability:
			continue
		var target := find_instance(ref.instance_id)
		var was: Variant = incarnations.get(ref.instance_id)
		if target == null or was == null or int((was as Array)[0]) == Mtg.Zone.STACK \
				or _trigger_incarnation(target) != was:
			var lost := TargetRef.new()
			lost.amount = ref.amount
			swap[ref] = lost
	if swap.is_empty():
		return
	var flat: Array[TargetRef] = []
	for ref in item.targets:
		flat.append(swap.get(ref, ref))
	item.targets = flat
	var groups: Array = []
	for group in item.target_groups:
		var regrouped: Array = []
		for ref in group:
			regrouped.append(swap.get(ref, ref))
		groups.append(regrouped)
	item.target_groups = groups


# --- Pack 9 F: engine follow-ups ---

## Is [param trig], in the live list of [param inst] (a permanent that LOST
## ALL ITS ABILITIES — Humility, Titania's Song, a CR 305.7 retype), one
## that does nothing? Its PRINTED triggers: removing an ability changes the
## existence of the permanent's own abilities, so the remover applies first
## whatever the timestamps (CR 613.8a). A trigger GRANTED by another effect
## is in the live list only if it was granted after the removal — the
## layer-6 strip at the remover's timestamp
## ([method ContinuousEffects._layer_six]) took every older one — and it
## works (CR 613.7; Pack 9 ruling of 2026-10-06): Energy Flux entering after
## Titania's Song taxes the artifact, Pendrell Mists after Humility taxes
## the creature. The callers ask only when the permanent is silenced:
## [method dispatch_event], [method _check_state_triggers] and
## [method ManaPlanner._source_row].
static func trigger_silenced(inst: CardInstance, trig: TriggeredAbility) -> bool:
	return inst.data.triggered_abilities.has(trig)


## Does [param inst] still have Glyph of Delusion's two granted abilities
## ("doesn't untap … if it has a glyph counter on it", "at the beginning of
## your upkeep, remove a glyph counter") — that is, does it carry glyph
## counters and has no "loses all abilities" newer than the grant stripped
## it (CR 613.7: a Humble or a Humility after the Glyph takes both; one
## before it leaves the grant alone)? The grant's timestamp is
## `memory["glyph_ts"]`, stamped as the counters are put on.
func glyph_holds(inst: CardInstance) -> bool:
	if int(inst.counters.get("glyph", 0)) <= 0:
		return false
	if not inst.cur_abilities_silenced:
		return true
	return continuous.last_strip_of(inst) < int(inst.memory.get("glyph_ts", -1))


## A card was drawn, discarded or cast: a hand changed size, and a static
## that READS a hand size (Ensnaring Bridge's "the number of cards in your
## hand", Maro's P/T) is a continuous effect whose answer changes with it
## (CR 611.3a) — but a hand is not the board, and nothing else
## recalculates for it. So the characteristics are recomputed here, before
## the event's listeners hear it and before the next state-based check (a
## Maro whose hand was emptied is a 0/0). Skipped inside a resolution (it
## ends with a recalculation before anyone receives priority) and on a
## board with no static at all. Attacks and blocks are judged on a fresh
## recalculation anyway ([method declare_attackers], [method declare_blockers]).
func _refresh_after_hand_change() -> void:
	if _resolution_sba_hold > 0:
		return
	if battlefield_with_statics().is_empty() and continuous._floating_statics.is_empty():
		return
	recalculate()


## Pack 10 E3 — a LIFE TOTAL changed ([method adjust_life], a player's
## damage landing): a static that READS one ([member
## StaticAbility.reads_life], Serra Avatar's "power and toughness are each
## equal to your life total") is a continuous effect whose answer changes
## with it (CR 604.3, 611.3a), and a life total is not the board. So the
## characteristics are recomputed here — before the LIFE_LOST listeners hear
## it and before the next state-based check, which must judge the Avatar's
## new toughness against its damage (CR 704.5f-g): an Avatar that blocked
## a 5/5 while its controller fell from 7 to 4 dies in that same combat
## check. Unlike [method _refresh_after_hand_change] it runs inside a
## resolution too — an effect reading the Avatar's power after "lose half
## your life" sees the new one — but only while such a static is on the
## battlefield or floating: one flag test per static otherwise.
func _refresh_after_life_change() -> void:
	for inst in battlefield_with_statics():
		for ability in inst.data.static_abilities:
			if ability.reads_life:
				recalculate()
				return
	for entry in continuous._floating_statics:
		if (entry["ability"] as StaticAbility).reads_life:
			recalculate()
			return


# --- Pack 9 AI: the ranking event ---

## The event of the trigger whose targets are being RANKED right now (a
## [member TriggeredAbility.target_order] running), or null —
## [method ranking_chooser]'s sibling, so an order can read what its
## trigger is about: Pandemonium's entering creature and its power. Public:
## the event is on the stack for both seats.
func ranking_event() -> GameEvent:
	return _ranking_item.event if _ranking_item != null else null


# --- Pack 9 bug pass (fix-engine): entering as it would exist, durationless protection, forced-X rows ---

## CR 614.12: would [param inst] have NO abilities as it would exist on the
## battlefield under [param controller] — "taking into account ...
## continuous effects from the permanent's own static abilities that would
## apply to it once it's on the battlefield, and continuous effects that
## already exist and would apply to the permanent"? True for a creature
## entering under Humility, a noncreature artifact under Titania's Song, a
## nonbasic land under Blood Moon (CR 305.7) and anything entering face
## down (CR 708.2). Its OWN entry replacements then do not apply
## ([method _put_on_battlefield]).
##
## Answered by a PROBE: the permanent is put on the battlefield arrays for
## one recalculation, read, and taken off again — nothing is dispatched,
## logged or journaled (a probe run, [member _probing]), and the board is
## recalculated without it. Only when something that could take abilities
## away exists at all ([method _entry_silencer_possible]); the common board
## pays nothing.
func _enters_without_abilities(inst: CardInstance, controller: int) -> bool:
	if inst.face_down:
		return true
	if not _entry_silencer_possible(inst):
		return false
	if players[controller].battlefield.has(inst) or _battlefield_order.has(inst.id):
		return inst.cur_abilities_silenced   # already there: ask it
	return bool(_as_it_would_exist(inst, controller,
		func() -> bool: return inst.cur_abilities_silenced))


## THE CR 614.12 PROBE: [param read] (no arguments) is called with
## [param inst] on the battlefield arrays under [param controller] for one
## recalculation — the permanent as it would exist there — and its answer
## returned once the permanent is taken off again. Nothing is dispatched,
## logged or journaled (a probe run, [member _probing]), and the board is
## recalculated without it. The caller pays for it only when something
## could change the answer ([method _entry_silencer_possible]); shared by
## [method _enters_without_abilities] and [method _arrives_tapped].
func _as_it_would_exist(inst: CardInstance, controller: int, read: Callable) -> Variant:
	var was_zone := inst.zone
	var was_controller := inst.controller_id
	var was_stamp := inst.layer_timestamp
	var was_data := inst.data
	var outer_probing := _probing
	_probing = true
	inst.zone = Mtg.Zone.BATTLEFIELD
	inst.controller_id = controller
	# It will be stamped next, later than everything already there (CR 613.7b).
	inst.layer_timestamp = continuous._timestamp + 1
	players[controller].battlefield.append(inst)
	_battlefield_order.append(inst.id)
	_battlefield_changed()
	continuous.recalculate(self)
	var answer: Variant = read.call()
	players[controller].battlefield.erase(inst)
	_battlefield_order.erase(inst.id)
	_battlefield_changed()
	inst.zone = was_zone
	inst.controller_id = was_controller
	inst.layer_timestamp = was_stamp
	inst.data = was_data   # a graveyard-text copy (layer 1) it took meanwhile
	_probing = outer_probing
	inst.reset_characteristics()
	recalculate()
	return answer


## Could anything take [param inst]'s abilities away as it enters? A
## permanent with a layer-4 retyping or layer-6 "loses all abilities" static
## ([method battlefield_with_type_statics]), a floating one (Titania's Song
## gone this turn), a static functioning on the stack, or one of its own.
## A cheap over-approximation: [method _enters_without_abilities] probes
## only when this says yes.
func _entry_silencer_possible(inst: CardInstance) -> bool:
	if not battlefield_with_type_statics().is_empty():
		return true
	for entry in continuous._floating_statics:
		var floater: StaticAbility = entry["ability"]
		if floater.silences_abilities or floater.changes_types:
			return true
	for item in stack:
		if item.card != null and not item.card.data.stack_static_abilities.is_empty():
			return true
	for own in inst.data.static_abilities:
		if own.silences_abilities or own.changes_types:
			return true
	return false


## "[param inst] gains protection from [param colors] permanently" — a
## grant with NO duration (Rainbow Knights). It lasts while the permanent
## stays on the battlefield (CR 611.2) and is STAMPED on the layer-6 clock
## (CR 613.7), so one made after a Humility survives it and one made before
## is removed ([member CardInstance.added_protection_stamps]). The
## protection twin of [method grant_keyword_permanently].
func grant_protection_permanently(inst: CardInstance, colors: int) -> void:
	if not is_present(inst) or colors == 0:   # CR 702.26e
		return
	_rec(inst, &"added_protection")
	_rec(inst, &"added_protection_stamps")
	var stamp := continuous.next_timestamp()
	for color in Mtg.WUBRG:
		if (colors & int(color)) != 0:
			inst.added_protection_stamps[int(color)] = stamp
	inst.added_protection |= colors
	recalculate()


## Does paying [param inst] through a row with [param payment] fix X at 0 —
## an alternative cost that lacks the {X} the card's mana cost prints (CR
## 107.3b; Dream Halls, Aluren)? The same reading [method _spell_cost_checks]
## refuses any other X with.
func _row_forces_x_zero(inst: CardInstance, payment: Dictionary) -> bool:
	return inst.data.cost.x_count > 0 and is_alternative_payment(payment) \
		and not (payment.get("cost", inst.data.cost) as ManaCost).has_x


# --- Campaign fix-engine: the 1997 damage steps on public information, the announcement bracket ---

## The stack height as the open damage-prevention or regeneration step
## began (campaign w4-2). Both players passing in the step resolve only
## an item ABOVE it — a prevention or regeneration effect used in the step
## — and with nothing above it they end the step; an older spell waits
## until after. Set by [method _maybe_open_damage_window] and [method
## _open_regeneration_window]; read by [method pass_priority]. Journaled
## at its writes and in [constant TURN_FIELDS].
var _damage_window_floor := 0


## COULD anyone act in a damage step of this kind — asked on PUBLIC
## information only (campaign w4-3 = w5-8): an activated ability of the
## step's family on a seat's battlefield, a paid prevention the seat holds
## (Guardian Angel, [member MtgPlayer.paid_prevention]), or ANY card in a
## seat's hand — how many cards a hand holds is public, which ones is not,
## so a hand that is not empty may hold the Healing Salve. This is what
## decides whether the step appears; whether a seat has anything USABLE
## is that seat's own question ([method _has_window_effect]), asked by the
## seat's agent or screen to pass the step at once. Every hand card that
## [method _has_window_effect] would find opens the step here too, so no
## seat that holds an answer ever loses the step.
func _window_publicly_possible(prevention: bool) -> bool:
	for p in players:
		if not p.hand.is_empty():
			return true
		if prevention and not p.paid_prevention.is_empty():
			return true
		for inst in p.battlefield:
			for ability in inst.cur_activated_abilities:
				if _effects_fit_window(ability.effects, prevention):
					return true
	return false


## THE ANNOUNCEMENT BRACKET (campaign w7-5, CR 601.2a-i, 603.3). The seat
## whose announced spell or ability is being paid for, or -1. While it is
## open the stack is FROZEN ([member _stack_frozen]): what the seat's mana
## abilities trigger as it pays — City of Brass's "becomes tapped",
## Manabarbs, Kudzu, Psychic Venom — waits in [member _waiting_triggers],
## because nobody receives priority between the announcement and the
## object being on the stack. Journaled at every write.
var _announcing := -1


## [param pid] has ANNOUNCED a spell or an ability (CR 601.2a) and is about
## to activate mana abilities to pay for it (601.2g) — the front end's call
## as it starts paying for its pending cast (the duel screen's paying
## mode and auto-tap, the network referee's autopay). Opens the bracket:
## every trigger raised from here on waits, and the cast or activation
## that follows ([method cast_spell], [method activate_ability]) closes it
## by putting them on the stack ABOVE the object, in APNAP order — the
## freeze those two already take for the cost they pay themselves. Without
## an announcement a mana ability's trigger goes on the stack at once (CR
## 117.3c: its activator receives priority afterward), and a creature
## cannot then be cast over it.
##
## "" when open (also when it already was, for this seat), else why not:
## only the seat holding priority announces, and not while a question, a
## declaration or a cost being paid holds the duel. The bracket ends with
## the cast or activation, [method end_announcement] (an abandoned
## announcement), the seat passing priority, or the step ending.
func begin_announcement(pid: int) -> String:
	if _announcing == pid:
		return ""
	var err := _act_precheck(pid)
	if err != "":
		return err
	if priority_player != pid:
		return "you don't have priority"
	if _announcing != -1 or _stack_frozen:
		return "a cost is already being paid"
	_rec(self, &"_announcing")
	_announcing = pid
	_freeze_stack()
	return ""


## Close [param pid]'s announcement bracket WITHOUT casting (the player
## cancelled, or the front end gave up on the cast): whatever its payment
## triggered goes on the stack now, in APNAP order, and the seat keeps
## priority (CR 117.3c) with the mana it made still in its pool. A no-op
## when the seat has no bracket open — safe to call from every way out of
## a pending cast, the successful one included.
func end_announcement(pid: int) -> void:
	if _announcing != pid or pid < 0:
		return
	_rec(self, &"_announcing")
	_announcing = -1
	_unfreeze_stack()
	if not game_over:
		_resume_priority(pid)


## Is [param pid]'s announcement bracket open ([method begin_announcement])?
func announcement_open(pid: int) -> bool:
	return pid >= 0 and _announcing == pid


# --- Campaign fix-ui helpers ---

## WOULD [method activate_ability] REFUSE [param inst]'s ability
## [param index] for [param pid] whatever targets and X the player chose?
## "" when some choice of them goes through now. The front end's one
## reading of "this ability can be used" — the actionable-permanent cue,
## the response test and the floated-mana stop of the duel screen ask it,
## so a light or a held window is never an activation the engine refuses
## (campaign w5-4, w5-7, w5-10).
##
## What it reads, in [method activate_ability]'s order: the announcement
## ([method ability_announce_refusal] — the holds, the zone, phasing, WHO
## may activate it (an opponents-only ability on your own permanent is
## refused, an any-player one on theirs is not), the damage window, the
## printed timing and the bans, once each turn, a {T} source, the cost
## bodies, the life, cards and counters), then a legal candidate for every
## target group that wants one — the caster's AND the ones the game or an
## opponent fills, which the engine refuses just the same when empty —
## judged at the least X the ability takes ([method casting_x]), then the
## MANA at that X ([method ability_payment]): the floating pool alone with
## [param floating_only], else the pool and every source [ManaPlanner]
## could still tap, minus [param excluded] (the 1997 `Don't auto tap`
## set) and minus the source itself when the ability taps it.
##
## PRIORITY IS NOT AMONG THEM — a moment, not a property of the ability,
## exactly as for [method ability_announce_refusal]. Pure reads: the
## proposed X is pushed and popped inside this call.
func activation_refusal(pid: int, inst: CardInstance, index: int,
		excluded: Dictionary = {}, floating_only := false) -> String:
	var why := ability_announce_refusal(pid, inst, index)
	if why != "":
		return why
	var ability: ActivatedAbility = inst.cur_activated_abilities[index]
	var x := maxi(0, ability.min_x)
	var was := _push_proposed_x(inst, x)
	for effect in ability.effects:
		var spec: TargetSpec = effect.target_spec
		if spec == null or effect.target_count_is_x or effect.target_range(x).x <= 0:
			continue
		if spec.legal_targets(self, inst).is_empty():
			why = "no legal target for '%s'" % spec.description
			break
	_pop_proposed_x(inst, was)
	if why != "":
		return why
	var payment := ability_payment(pid, inst, index, x)
	var cost: ManaCost = payment["cost"]
	var extra := int(payment["extra"])
	if ManaPlanner.cost_is_free(cost) and extra <= 0:
		return ""
	if players[pid].mana_pool.can_pay(cost, extra, payment["usage"],
			players[pid].mana_substitutions):
		return ""
	var unpaid := "not enough mana (%s)" % (ability.cost.text if ability.cost.text != "" else "{0}")
	if floating_only:
		return unpaid
	var skip := excluded
	if ability.tap_cost:
		skip = excluded.duplicate()
		skip[inst.id] = true
	if ManaPlanner.plan(self, pid, cost, extra, payment["usage"], skip).is_empty():
		return unpaid
	return ""


## [param spec]'s refusal of [param ref] if [param source] were cast or
## activated for X = [param x_value] — the WHY-word twin of
## [method target_legal_at], for a front end aiming a "mana value X" spell
## (Detonate, Spell Blast, Gorilla Shaman) before it is announced
## (campaign w5-2). "" when legal. Pure: the proposal is popped inside.
func target_refusal_at(spec: TargetSpec, ref: TargetRef, source: CardInstance,
		x_value: int, earlier: Array = []) -> String:
	var was := _push_proposed_x(source, x_value)
	var owner_seat := _propose_prospective_caster(source)   # CR 110.2
	var why := spec.refusal_reason(self, ref, source, earlier)
	_withdraw_caster(source, owner_seat)
	_pop_proposed_x(source, was)
	return why


# --- campaign 2026-10-12 f-engB: simultaneous departures, combat, blocked stamps ---

## How many [method depart_together] batches are open. While it is above 0
## [method recalculate] only notes that it is due ([member
## _depart_recalc_due]) and the state-based check waits; the batch's close
## runs both. Opened and closed inside one engine call, so a search mark
## never falls inside one and neither field needs the journal.
var _depart_hold := 0
var _depart_recalc_due := false


## ONE SIMULTANEOUS DEPARTURE (campaign 2026-10-12 b3-4): a mass removal —
## "destroy all", "exile all", "return all" — moves its [param victims] at
## once, so each is judged on the board as it was BEFORE any of them left:
## its own triggers as it left (CR 603.10a), its own "would die" replacement
## (a Firestorm Phoenix under Humility has none, CR 614.12), the text
## Volrath's Shapeshifter borrows from its graveyard (CR 613.2). The
## victims still move one call at a time, so the batch HOLDS the
## recalculation every departure would run until the last has moved — the
## board is settled once, then the bracket's state-based check runs.
## [param move] is called with each victim still on the battlefield
## (destroy, exile_permanent, return_to_hand…). Brackets itself
## ([method begin_simultaneous]); the state-based death batch in
## [method check_state_based_actions] holds the same way.
func depart_together(victims: Array, move: Callable) -> void:
	begin_simultaneous()
	_hold_departures()
	for inst in victims:
		if inst != null and inst.zone == Mtg.Zone.BATTLEFIELD:
			move.call(inst)
	_release_departures()
	end_simultaneous()


func _hold_departures() -> void:
	_depart_hold += 1


## Close one hold; the last one recalculates if anything asked to.
func _release_departures() -> void:
	_depart_hold = maxi(_depart_hold - 1, 0)
	if _depart_hold == 0 and _depart_recalc_due:
		_depart_recalc_due = false
		recalculate()
	if _depart_hold == 0:
		_run_due_death_watches()   # the batch is complete (review 2026-11-21)


# --- Pack 10 E10: simultaneous arrivals ---

## ONE SIMULTANEOUS ARRIVAL (Pack 10 E10) — the arrival twin of
## [method depart_together]: "put all those cards onto the battlefield"
## (Living Death, Replenish, Show and Tell, Exhume) puts them there at
## ONE moment, so each "whenever another creature enters" sees every
## other card of the batch (CR 603.6a, 603.10), and no card of the batch
## sees another as already there while it is being decided how it enters.
##
## [param entries]: Dictionaries, one per card —
##   "instance":   the CardInstance, in any zone but the battlefield and
##                 the stack (a hand, a graveyard, exile, a library) or
##                 in none (just picked out of a library);
##   "controller": the seat it enters under (default its owner);
##   "tapped":     enters tapped (default false);
##   "counters":   {kind: n} put on it as it enters (default none);
##   "host":       an Aura's host chosen by the effect (default: asked).
##
## The order of events:
## 1. every card leaves its zone (journaled) — none is in two places;
## 2. THE CHOICES, APNAP (CR 101.4: the active player's cards first, each
##    seat's in the order given): each card's refusal, copy, entry payment
##    ([method _arrival_replacements]) and whether it enters tapped are
##    decided while NONE of the batch is on the battlefield — so a Clone
##    can't copy a card entering with it and a Kismet entering with the
##    batch does not tap the others; an AURA's controller chooses what it
##    enchants among what is ALREADY there (CR 303.4f — it can't enchant a
##    card entering with it), and an Aura with nothing to enchant stays
##    where it was (CR 303.4g);
## 3. inside one [method begin_simultaneous] bracket, every card is placed,
##    the board is recalculated once, each "as this enters" runs, and then
##    each ENTERS_BATTLEFIELD event is dispatched; the bracket's close runs
##    the state-based actions once.
## An Aura that raises its host from a graveyard as it attaches (Animate
## Dead, [member CardData.aura_reanimates]) chooses its card with the
## others and then arrives through [method attach_aura_from_anywhere]
## right after the batch — the engine's model of that Aura raises the
## creature first, which the printed card does by a trigger anyway.
## Returns the cards that entered, in batch order.
func put_onto_battlefield_together(entries: Array) -> Array[CardInstance]:
	var entered: Array[CardInstance] = []
	var plan: Array[Dictionary] = []
	for seat in [active_player, opponent_of(active_player)]:
		for raw in entries:
			if not (raw is Dictionary):
				continue
			var inst: CardInstance = (raw as Dictionary).get("instance")
			if inst == null or inst.zone == Mtg.Zone.BATTLEFIELD or inst.zone == Mtg.Zone.STACK:
				continue
			var pid := int((raw as Dictionary).get("controller", inst.owner_id))
			if pid != seat:
				continue
			var host: Variant = (raw as Dictionary).get("host")
			plan.append({"instance": inst, "controller": pid,
				"tapped": bool((raw as Dictionary).get("tapped", false)),
				"counters": (raw as Dictionary).get("counters", {}),
				"host": host if host is CardInstance else null})
	# 1. Out of every zone first.
	for row in plan:
		var inst: CardInstance = row["instance"]
		_rec_move(inst, int(row["controller"]), Mtg.Zone.BATTLEFIELD)
		_remove_from_zone(inst)
		if inst.zone == Mtg.Zone.EXILE:
			_turn_face_up_leaving_exile(inst)
	# 2. The choices, APNAP, with none of the batch on the battlefield.
	var arriving: Array[Dictionary] = []
	var raise_after: Array[Dictionary] = []
	for row in plan:
		var inst: CardInstance = row["instance"]
		var pid := int(row["controller"])
		var reanimating := inst.data.is_aura() and inst.data.aura_reanimates
		var arrival := {"silenced": false} if reanimating else _arrival_replacements(inst, pid)
		if arrival.is_empty():
			continue
		var host: CardInstance = row["host"]
		if inst.data.is_aura() and host == null:
			var hosts := aura_entry_hosts(inst, pid)
			if hosts.is_empty():
				_arrival_refused(inst, "nothing to enchant")   # CR 303.4g
				continue
			host = _ask_aura_entry_host(inst, pid, hosts)
		row["host"] = host
		if reanimating:
			raise_after.append(row)
			continue
		var silenced := bool(arrival["silenced"])
		row["silenced"] = silenced
		row["tapped"] = bool(row["tapped"]) or _arrives_tapped(inst, pid, not silenced)
		arriving.append(row)
	# 2b. Each seat's own arrivals in the order it chooses (CR 613.7m),
	# asked only where the order would change the board.
	_order_arrivals(arriving)
	# 3. One moment.
	begin_simultaneous()
	for row in arriving:
		var inst: CardInstance = row["instance"]
		var pid := int(row["controller"])
		var host: CardInstance = row["host"]
		if host != null and not _entry_host_still_legal(inst, host):
			_arrival_refused(inst, "nothing to enchant")   # it left meanwhile
			continue
		_place_arrival(inst, pid, host, bool(row["tapped"]), row["counters"],
			bool(row["silenced"]), false)
		entered.append(inst)
		log_line("%s is put onto the battlefield under %s's control" % [
			inst.data.card_name, players[pid].player_name], inst)
	_tie_arriving_worlds(entered)
	if not entered.is_empty():
		recalculate()
	for row in arriving:
		if entered.has(row["instance"]):
			_as_enters(row["instance"], int(row["controller"]), bool(row["silenced"]))
	for row in arriving:
		if entered.has(row["instance"]):
			dispatch_event(Mtg.EventType.ENTERS_BATTLEFIELD,
				{"instance": row["instance"], "controller": int(row["controller"])})
	end_simultaneous()
	for row in raise_after:
		var aura: CardInstance = row["instance"]
		var host: CardInstance = row["host"]
		if host != null and host.zone == Mtg.Zone.GRAVEYARD:
			attach_aura_from_anywhere(aura, host, int(row["controller"]))
		else:
			_arrival_refused(aura, "nothing to enchant")
		if aura.zone == Mtg.Zone.BATTLEFIELD:
			entered.append(aura)
	_emit_state()
	return entered


# --- 0.60.19 bug pass (h2-3, h2-4): arriving together, in order and in a tie ---

## The orders [method _arrival_order_matters] tries, by row count.
const _ARRIVAL_ORDERS := {
	2: [[0, 1], [1, 0]],
	3: [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]],
}

## The [member CardInstance.memory] key that ties WORLD permanents which
## arrived at one moment ([method _tie_arriving_worlds]).
const WORLD_TIE_KEY := "world_arrival_tie"


## CR 613.7m: "If two or more objects would receive a timestamp
## simultaneously ... their relative timestamps are determined in APNAP
## order ... Objects controlled by the active player ... have an earlier
## relative timestamp in the order of that player's choice, followed by
## each other player in turn order." [param arriving] is APNAP already (the
## active player's rows first); each seat orders its OWN rows here, in
## place. It is asked only when two or more of them carry a static ordered
## by timestamp ([method _arrival_order_sensitive]) and a trial shows the
## order would really change the board ([method _arrival_order_matters]):
## Replenish with Opalescence and Humility makes Humility a 4/4 or a 1/1;
## two Crusades, or two Opalescences sizing each other, ask nothing. The
## hint is the order the effect listed them in, and a computer seat answers
## an ordered card question with its first candidate — so its answer is
## that order: deterministic, and read off nothing but the cards arriving.
func _order_arrivals(arriving: Array[Dictionary]) -> void:
	for seat in [active_player, opponent_of(active_player)]:
		var slots: Array[int] = []
		for i in arriving.size():
			if int(arriving[i]["controller"]) == seat \
					and _arrival_order_sensitive(arriving[i]["instance"]):
				slots.append(i)
		if slots.size() < 2 or not _arrival_order_matters(arriving, slots):
			continue
		var rows := {}
		var rest: Array[CardInstance] = []
		for i in slots:
			var card: CardInstance = arriving[i]["instance"]
			rows[card.id] = arriving[i]
			rest.append(card)
		var by := current_resolution_source()
		var ask := "which of your permanents enters first (each next one is newer: where their effects clash, the newer one wins)"
		var prompt := ("%s: choose %s" % [by, ask]) if by != "" else ("Choose %s" % ask)
		var chosen: Array[CardInstance] = []
		while rest.size() > 1:
			var next: CardInstance = agents[int(seat)].choose_card_in_order(self, int(seat), rest, prompt)
			if next == null or not rest.has(next):
				next = rest[0]
			chosen.append(next)
			rest.erase(next)
		chosen.append_array(rest)
		for k in slots.size():
			arriving[slots[k]] = rows[chosen[k].id]


## Does [param inst]'s place in the timestamp order matter to one of its
## own statics — a type, colour or ability change, or a layer-7b size (CR
## 613.7)? A plain anthem (layer 7c) adds up the same in any order.
func _arrival_order_sensitive(inst: CardInstance) -> bool:
	for ability in inst.data.static_abilities:
		if ability.changes_types or ability.changes_colors \
				or ability.changes_abilities or ability.silences_abilities \
				or ability.sets_base_pt:
			return true
	return false


## Would another order of the rows at [param slots] leave a different
## board? Every order is tried ([method _arrival_trial_board]) up to three
## rows (six orders); four or more are taken to matter.
func _arrival_order_matters(arriving: Array[Dictionary], slots: Array[int]) -> bool:
	if not _ARRIVAL_ORDERS.has(slots.size()):
		return true
	var first := ""
	var tried := false
	for order in _ARRIVAL_ORDERS[slots.size()]:
		var rows: Array[Dictionary] = arriving.duplicate()
		for k in slots.size():
			rows[slots[k]] = arriving[slots[int(order[k])]]
		var board := _arrival_trial_board(rows)
		if not tried:
			first = board
			tried = true
		elif board != first:
			return true
	return false


## ONE TRIAL of an arrival order: [param rows] placed in that order, as
## step 3 of [method put_onto_battlefield_together] places them, the board
## recalculated and every permanent's characteristics read — then all of it
## taken back ([method make_mark] / [method unmake_to]): a search node, so
## nothing it does reaches the duel. The board comes back as one string,
## the same whatever order the permanents sit in.
func _arrival_trial_board(rows: Array[Dictionary]) -> String:
	var nested := undo_log != null
	var mark := make_mark()
	_rec_turn()
	for row in rows:
		var inst: CardInstance = row["instance"]
		var host: CardInstance = row["host"]
		if host != null and not _entry_host_still_legal(inst, host):
			continue
		_place_arrival(inst, int(row["controller"]), host, bool(row["tapped"]),
			row["counters"], bool(row["silenced"]), false)
	recalculate()
	var parts := PackedStringArray()
	for inst in all_battlefield():
		var keywords := inst.cur_keywords.duplicate()
		keywords.sort()
		parts.append("%d %d %d %d %d %s %d/%d %s %d %s %d %d" % [inst.id,
			inst.controller_id, inst.cur_types, inst.cur_supertypes,
			inst.cur_colors, ",".join(PackedStringArray(inst.cur_subtypes)),
			inst.cur_power, inst.cur_toughness, str(keywords),
			inst.cur_protection, str(inst.cur_abilities_silenced),
			inst.cur_activated_abilities.size(), inst.cur_triggered_abilities.size()])
	parts.sort()
	unmake_to(mark)
	if not nested:
		end_search()
	return "|".join(parts)


## CR 704.5k: "all except the one that has had the world supertype for the
## shortest amount of time are put into their owners' graveyards. In the
## event of a tie for the shortest amount of time, all are put into their
## owners' graveyards." Worlds among [param entered] arrived at one moment
## — such a tie — and are marked with one tie (the first one's timestamp)
## in their battlefield memory, which leaving clears (CR 400.7);
## [method _superseded_world_permanents] reads it.
func _tie_arriving_worlds(entered: Array[CardInstance]) -> void:
	var worlds: Array[CardInstance] = []
	for inst in entered:
		if inst.zone == Mtg.Zone.BATTLEFIELD \
				and (inst.data.supertypes & Mtg.Supertype.WORLD) != 0:
			worlds.append(inst)
	if worlds.size() < 2:
		return
	var tie := worlds[0].layer_timestamp
	for inst in worlds:
		_rec(inst, &"memory")
		inst.memory[WORLD_TIE_KEY] = tie


## What [param aura] may enchant as it is PUT onto the battlefield under
## [param pid]'s control, not cast (CR 303.4f): what its enchant ability
## and protection allow — nothing it would have to target. An Aura that
## enchants a creature card in a graveyard (Animate Dead, Dance of the
## Dead) names the cards its enchant spec allows there. The batch's own
## cards are in no zone while this is asked, so none is offered.
func aura_entry_hosts(aura: CardInstance, _pid: int = -1) -> Array[CardInstance]:
	var hosts: Array[CardInstance] = []
	if aura == null or not aura.data.is_aura():
		return hosts
	if aura.data.aura_reanimates or aura.data.aura_graveyard_entry:
		if aura.data.aura_target == null:
			return hosts
		for ref in aura.data.aura_target.legal_targets(self, aura):
			var card := find_instance(ref.instance_id)
			if card != null and card.zone == Mtg.Zone.GRAVEYARD \
					and players[card.owner_id].graveyard.has(card):
				hosts.append(card)
		return hosts
	for inst in all_battlefield():
		if inst == aura or inst.phased_out:
			continue
		if not aura_can_enchant(aura, inst):
			continue
		if (inst.cur_protection & aura.data.color_mask()) != 0:
			continue
		hosts.append(inst)
	return hosts


## The Aura's controller chooses its host (CR 303.4f). The hint: the
## helpful side's biggest body for a friendly Aura, the other side's for
## a hostile one (Eureka's order, cards/sets/leg/eureka.gd).
func _ask_aura_entry_host(aura: CardInstance, pid: int,
		hosts: Array[CardInstance]) -> CardInstance:
	var friendly := EffectIntent.aura_aim(aura.data) != EffectIntent.Aim.HOSTILE
	var ordered: Array[CardInstance] = []
	ordered.assign(hosts)
	ordered.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		if a.zone == Mtg.Zone.BATTLEFIELD and b.zone == Mtg.Zone.BATTLEFIELD:
			var a_side := (a.controller_id == pid) == friendly
			var b_side := (b.controller_id == pid) == friendly
			if a_side != b_side:
				return a_side
		var a_size := a.cur_power + a.cur_toughness if a.zone == Mtg.Zone.BATTLEFIELD \
			else a.data.power + a.data.toughness
		var b_size := b.cur_power + b.cur_toughness if b.zone == Mtg.Zone.BATTLEFIELD \
			else b.data.power + b.data.toughness
		if a_size != b_size:
			return a_size > b_size
		return a.id < b.id)
	var picked := agents[pid].choose_card(self, pid, ordered,
		"Choose what %s enchants" % aura.data.card_name, false, false, true)
	if picked == null or not ordered.has(picked):
		picked = ordered[0]
	return picked


## Is [param host] still something [param aura] may enter attached to
## (it was chosen a moment ago; a later card's entry payment may have
## taken it away)?
func _entry_host_still_legal(aura: CardInstance, host: CardInstance) -> bool:
	if aura.data.aura_graveyard_entry:
		return host.zone == Mtg.Zone.GRAVEYARD
	return is_present(host) and aura_can_enchant(aura, host)


## CR 506.4 (campaign 2026-10-12 b3-6): "A permanent that's removed from
## combat stops being an attacking, blocking, blocked, and/or unblocked
## creature" — and one that stops being a CREATURE is removed. A Forest
## animated by Living Lands kept attacking after the Living Lands was
## destroyed and was dealt combat damage as a land. Checked with the
## state-based actions and as a permanent goes to the graveyard (the one
## departure that runs no state-based check of its own). Whatever a
## removed blocker blocked stays blocked (CR 509.1h). True when anything
## was removed.
func _drop_noncreatures_from_combat() -> bool:
	if combat.attackers.is_empty() and combat.blocks.is_empty():
		return false
	var gone: Array[CardInstance] = []
	for id in combat.attackers.keys() + combat.blocks.keys():
		var inst := find_instance(int(id))
		if inst != null and inst.zone == Mtg.Zone.BATTLEFIELD \
				and not inst.is_creature() and not gone.has(inst):
			gone.append(inst)
	for inst in gone:
		log_line("%s is no longer a creature and is removed from combat"
			% inst.data.card_name, inst)
		remove_from_combat(inst)
	return not gone.is_empty()


## Campaign 2026-10-12 b4-2: [param inst] just BECAME BLOCKED (CR 509.3c —
## declared blockers, a blocker re-pointed onto it, or an effect such as
## Dazzling Beauty's): remember the turn, for "if it was blocked this turn"
## (Fyndhorn Druid). Journaled. Called from [method dispatch_event] on
## BECOMES_BLOCKED, the one event all three paths send.
func _note_became_blocked(inst: CardInstance) -> void:
	if inst == null:
		return
	_rec(inst, &"became_blocked_turn")
	inst.became_blocked_turn = turn_number


## Did [param inst] become blocked during the current turn? Reads the
## last-known value for a card that has left the battlefield (CR 608.2h).
func was_blocked_this_turn(inst: CardInstance) -> bool:
	if inst == null:
		return false
	var stamp := inst.became_blocked_turn if inst.zone == Mtg.Zone.BATTLEFIELD \
		else inst.last_became_blocked_turn
	return stamp == turn_number


# --- campaign 2026-10-12 f-engA: damage, sources, the trample question ---

## CR 614.5 in the CR 616.1 walk: "a replacement effect ... gets only one
## opportunity to affect an event". [method _land_damage_impl] rebuilds its
## candidate list after every effect it applies (CR 616.1e — an effect the
## modified event reaches only now must be offered), and these name a gate
## so the rebuild can leave out what was already applied. A String for a
## gate that is one of a kind, the entry Dictionary itself for an effect
## held in a seat's own list. The DERIVED lists (damage caps, the static
## shields, a creature's immunities) are rebuilt by every recalculation —
## which a gate applied in between can run — so their entries are named
## by place instead.
func _c2a_player_gate_id(p: MtgPlayer, gate: Dictionary) -> Variant:
	var kind := StringName(gate["kind"])
	match kind:
		&"fx":
			return "fx|" + DAMAGE_FX.guard_key(gate["entry"])
		&"replacement", &"filter_shield":
			# An entry that LASTS the turn (Shimian Night Stalker,
			# Scarecrow) stays in its list once applied, and a look-ahead's
			# rewind puts the list back as COPIES (UndoLog duplicates
			# containers), so it is named by its place among the lasting
			# ones (campaign 2026-10-12 f-order). A one-shot leaves the
			# list as it is applied and is named by the entry itself.
			var entry: Dictionary = gate["entry"]
			if bool(entry.get("all_turn", false)):
				return "%s|turn|%d" % [kind, _c2o_lasting_index(
					p.damage_replacements if kind == &"replacement"
						else p.prevention_shield_filters, entry)]
			return entry
		&"cap":
			return "cap|%d" % _c2a_index_of(p.damage_caps, gate["entry"])
		&"static_shield":
			return "static_shield|%d" % _c2a_index_of(
				p.static_prevention_shields, gate["entry"])
		&"colour_shield":
			return "colour_shield|%d" % int(gate["mask"])
	return String(kind)


func _c2a_creature_gate_id(inst: CardInstance, gate: Dictionary) -> Variant:
	var kind := StringName(gate["kind"])
	match kind:
		&"fx":
			return "fx|" + DAMAGE_FX.guard_key(gate["entry"])
		&"martyr":
			return "martyr|%d" % int(gate["pid"])
		&"creature_redirect":
			return "creature_redirect|%d" % int(gate["index"])
		&"tracked_pool":
			return "tracked_pool|%d" % int(gate["receipt"])
		&"immunity":
			return "immunity|%d" % _c2a_index_of(
				inst.cur_damage_immunity, gate["entry"])
	return String(kind)


func _c2a_index_of(list: Array, entry: Variant) -> int:
	for i in list.size():
		if is_same(list[i], entry):
			return i
	return -1


func _c2a_gate_applied(applied: Array, id: Variant) -> bool:
	for done in applied:
		if typeof(done) != typeof(id):
			continue
		if id is Dictionary:
			if is_same(done, id):
				return true
		elif done == id:
			return true
	return false


## The player branch's candidates for the MODIFIED event (CR 616.1e): what
## applies now, less what [param applied] already holds. More than
## [constant _C2A_MAX_GATES] effects on one event is no board anyone plays,
## and stopping there keeps the walk finite whatever a card's handler adds.
const _C2A_MAX_GATES := 32

func _c2a_player_gates_again(packet: DamagePacket, p: MtgPlayer,
		source: CardInstance, applied: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if applied.size() >= _C2A_MAX_GATES:
		return out
	for gate in _damage_gates(packet, p, source):
		if not _c2a_gate_applied(applied, _c2a_player_gate_id(p, gate)):
			out.append(gate)
	return out


## The creature branch's twin of [method _c2a_player_gates_again].
func _c2a_creature_gates_again(packet: DamagePacket, inst: CardInstance,
		source: CardInstance, applied: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if applied.size() >= _C2A_MAX_GATES:
		return out
	for gate in _creature_damage_gates(packet, inst, source):
		if not _c2a_gate_applied(applied, _c2a_creature_gate_id(inst, gate)):
			out.append(gate)
	return out


## The COLOURS [param source] has for every rule that reads a source's
## colour — protection's targeting and damage halves, "a red source of your
## choice", a colour-keyed shield. LAST-KNOWN (CR 113.7a, 608.2h) for a
## source that has left the zone its ability expects it in: a Mogg Fanatic
## made blue by Thoughtlace and then sacrificed pings as a BLUE source, and
## a Clone that was a Mogg Fanatic as a RED one, though the card in the
## graveyard has gone back to its printed colour (campaign 2026-10-12,
## b3-5). Live everywhere else. [method damage_source_colors] adds Ghostly
## Flame's damage-only rule on top of this.
func source_colors(source: CardInstance) -> int:
	if source == null:
		return 0
	return source.last_colors if source_reads_last_known(source) \
		else source.cur_colors


## The card TYPES [param source] has, by the same rule as
## [method source_colors] — a sacrificed artifact's damage is an
## artifact's damage.
func source_types(source: CardInstance) -> int:
	if source == null:
		return 0
	return source.last_types if source_reads_last_known(source) \
		else source.cur_types


## Is [param source] read as it LAST EXISTED? Only when it is no longer
## where the object dealing its damage expects it (CR 113.7a): off the
## battlefield and off the stack, with that object still in flight —
##  * an ABILITY being resolved or waiting on the stack, unless it was
##    activated in the graveyard and its card is still there (the same
##    graveyard entry the activation recorded);
##  * a TRIGGER, unless it is one that listens from the graveyard or exile
##    and its card is still there;
##  * damage waiting in the 1997 prevention step that a permanent dealt.
## A card nothing refers to any more is just its own card again — the
## laced Fanatic in the graveyard is red once its ping has resolved — and
## a card that never left the battlefield has nothing captured to read.
func source_reads_last_known(source: CardInstance) -> bool:
	if source == null or source.zone == Mtg.Zone.BATTLEFIELD \
			or source.zone == Mtg.Zone.STACK:
		return false
	if source.last_types == 0 and source.last_colors == 0:
		return false
	var item := _c2a_item_of(source)
	if item == null:
		for packet in damage_pending:
			if packet.source == source and not packet.source_was_spell \
					and packet.source_timestamp == source.layer_timestamp:
				return true
		return false
	match item.kind:
		Mtg.StackKind.SPELL:
			return false
		Mtg.StackKind.ABILITY:
			return not (source.zone == Mtg.Zone.GRAVEYARD
				and source.graveyard_entry
					== int(item.cost_paid.get("_source_graveyard_entry", -1)))
	if item.trigger != null:
		if source.zone == Mtg.Zone.GRAVEYARD \
				and source.data.graveyard_triggers.has(item.trigger):
			return false
		if source.zone == Mtg.Zone.EXILE \
				and source.data.exile_triggers.has(item.trigger):
			return false
	return true


## The ability or trigger [param source] is acting through right now: the
## one resolving, else the topmost one waiting on the stack. Null when none
## is (a spell is its own card, on the stack).
func _c2a_item_of(source: CardInstance) -> StackItem:
	if _resolving_item != null and _resolving_item.card == source:
		return _resolving_item
	for i in range(stack.size() - 1, -1, -1):
		if stack[i].card == source and stack[i].kind != Mtg.StackKind.SPELL:
			return stack[i]
	return null


## The CONTROLLER [param source] had, by the same rule as
## [method source_colors]. Leaving the battlefield sends a card home to its
## owner, but "that source's controller" for a stolen Mogg Fanatic the
## thief sacrificed is the thief (CR 113.7a) — the seat its ability on the
## stack belongs to. Live everywhere else.
func source_controller(source: CardInstance) -> int:
	if source == null:
		return -1
	if source_reads_last_known(source):
		var item := _c2a_item_of(source)
		if item != null:
			return item.controller
	return source.controller_id


## "That source's controller" for the damage [param packet] carries: the
## seat that controlled its source WHEN IT DEALT the damage
## ([member DamagePacket.source_controller]) once the source has left the
## battlefield and the stack, the live answer ([method source_controller])
## while it is still there. Under the 1997 damage-prevention window a
## stolen spell's damage waits while the card goes home to its owner, and
## a Reflect Damage then sent it to the owner (the bug campaign c12, h3-6;
## the whole-project review's "engine-2" limit).
func packet_source_controller(packet: DamagePacket) -> int:
	if packet == null or packet.source == null:
		return -1
	var source := packet.source
	if packet.source_controller >= 0 and source.zone != Mtg.Zone.BATTLEFIELD \
			and source.zone != Mtg.Zone.STACK:
		return packet.source_controller
	return source_controller(source)


# --- campaign 2026-10-12 f-order: who orders the damage effects ---
#
# THE OWNER'S RULING OF 2026-10-12. When several replacement and prevention
# effects would modify the same damage, the order can change what lands: a
# Lightning Bolt into a Forethought Amulet ("3 or more ... deals 2 instead")
# and a Furnace of Rath ("double that damage") deals 4 with the Amulet
# taken first and 2 with the Furnace first. The 1997 game asked nobody;
# modern Magic (CR 616.1) asks the affected player, or the affected
# creature's controller, and then applies the rule again. Both are kept, as
# `RulesOptions.damage_effects_fixed_order`.
#
# The two CR 616.1 walks of [method _land_damage_impl] live here, so that
# [method damage_order_outcomes] — the look-ahead an agent reads to answer
# the question — runs the very walk the damage does, with scripted picks
# and under the search journal, rather than a model of it.

## What a trial walk returns when its script has run out at a choice point
## (the trial dictionary's `open` then says how many lines it had).
const _C2O_OPEN := -2

## The look-ahead is EXHAUSTIVE over the remaining orders while the
## question has at most this many lines, and greedy beyond (see
## [method damage_order_outcomes]).
const DAMAGE_ORDER_EXHAUSTIVE := 5

## The most trial walks one look-ahead runs: 5! orders with room to spare.
## Past it every unsettled question takes the fixed order.
const _C2O_TRIAL_BUDGET := 720

## The CR 616.1 question being put right now — `{}` when none. Set around
## the ask in [method _c2o_ask_player] / [method _c2o_ask_creature] (an ask
## nested inside it puts the outer one back), and read through
## [method damage_order_question].
var _c2o_question: Dictionary = {}


## The CR 616.1 question being put to a seat right now, or `{}`:
## `branch` (&"player" / &"creature"), `seat` (who is asked), `player`
## (the damaged player) or `creature` + `stamp` (the damaged creature's id
## and battlefield incarnation), `packet`, `labels` (the lines, in the
## order offered — index 0 is the fixed order's first) and `applied` (the
## effects already applied to this event). An agent answering
## [method DecisionAgent.answer_option] reads it to know the question is
## this one.
func damage_order_question() -> Dictionary:
	return _c2o_question.duplicate()


## THE LOOK-AHEAD FOR THE CR 616.1 QUESTION being put right now (see
## [method damage_order_question]; `[]` when none): for each line, in the
## order offered, `{pick, label, damage, gone}` — the damage that would
## finally land on the AFFECTED player or creature if that effect were
## applied first and every later question were answered as well as it can
## be ([method damage_order_better]: the creature kept on the battlefield
## first, then the least damage).
##
## HOW: each line is the engine's own walk ([method _c2o_walk_player] /
## [method _c2o_walk_creature]) run with SCRIPTED picks between a
## [method make_mark] and an [method unmake_to] — the packet, the seats'
## shield lists and the damage-effect registry recorded first — with the
## default agents in the seats, so nothing inside asks anyone. The later
## questions are searched EXHAUSTIVELY while the first has at most
## [constant DAMAGE_ORDER_EXHAUSTIVE] lines, and GREEDILY beyond (at each
## later question the line that does best with the fixed order after it),
## within [constant _C2O_TRIAL_BUDGET] trials. Deterministic: the journal
## puts the random stream back, and a search node is a probe — no log
## line, signal or question of a trial reaches the duel.
##
## WHAT COUNTS: only damage that lands on the affected one. A
## REDIRECTION counts where it lands — what goes to another player or
## creature counts nothing here (and damage that comes back to the
## affected one counts). A LIFE FLOOR (Ali from Cairo, Worship) is no line
## and changes no line's damage: the damage lands in full and only the life
## it costs is limited ([method damage_life_loss]). Life gained on the way (Reverse
## Damage) is not damage and is not netted. A creature that leaves the
## battlefield during the walk (Rock Hydra shedding its last counter) is
## `gone`, with 0 damage.
func damage_order_outcomes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var question := _c2o_question
	if question.is_empty():
		return out
	var labels: Array = question["labels"]
	var budget := {"trials": 0,
		"exhaustive": labels.size() <= DAMAGE_ORDER_EXHAUSTIVE}
	for i in labels.size():
		var best := _c2o_best(question, [i], budget)
		out.append({"pick": i, "label": String(labels[i]),
			"damage": int(best["damage"]), "gone": bool(best["gone"])})
	return out


## Is outcome [param a] better for the affected one than [param b]? A
## creature kept on the battlefield beats one that is not; then less damage
## beats more. A tie is not better, so a caller scanning from the hint
## keeps the hint.
static func damage_order_better(a: Dictionary, b: Dictionary) -> bool:
	if bool(a.get("gone", false)) != bool(b.get("gone", false)):
		return not bool(a.get("gone", false))
	return int(a.get("damage", 0)) < int(b.get("damage", 0))


## The best outcome of [param question] with [param picks] taken at its
## first choice points (see [method damage_order_outcomes]).
func _c2o_best(question: Dictionary, picks: Array, budget: Dictionary) -> Dictionary:
	if int(budget["trials"]) >= _C2O_TRIAL_BUDGET:
		return _c2o_trial(question, picks, true, budget)
	var result := _c2o_trial(question, picks, false, budget)
	var lines := int(result["open"])
	if lines == 0:
		return result
	if bool(budget["exhaustive"]):
		var best := {}
		for j in lines:
			var line := _c2o_best(question, picks + [j], budget)
			if best.is_empty() or damage_order_better(line, best):
				best = line
		return best
	var take := 0
	var top := {}
	for j in lines:
		var line := _c2o_trial(question, picks + [j], true, budget)
		if top.is_empty() or damage_order_better(line, top):
			top = line
			take = j
	return _c2o_best(question, picks + [take], budget)


## ONE TRIAL: the rest of [param question]'s walk with [param picks]
## scripted, measured and rewound. Returns `{damage, gone, open}` — `open`
## is the line count of the first unscripted question when the script ran
## out ([param hint_after] takes the fixed order there instead).
func _c2o_trial(question: Dictionary, picks: Array, hint_after: bool,
		budget: Dictionary) -> Dictionary:
	budget["trials"] = int(budget["trials"]) + 1
	var packet: DamagePacket = question["packet"]
	var result := {"damage": 0, "gone": false, "open": 0}
	var nested := undo_log != null
	var mark := make_mark()
	_rec_turn()
	_rec(self, &"agents")
	# The packet predates the mark, and its gates write it directly.
	undo_log.record_object(packet)
	if packet.local_prevention != null:
		_rec(packet.local_prevention, &"remaining")
	agents = [DecisionAgent.new(), DecisionAgent.new()]
	var trial := {"picks": picks, "hint_after": hint_after, "open": 0}
	var applied: Array = (question["applied"] as Array).duplicate()
	if StringName(question["branch"]) == &"player":
		var p := players[int(question["player"])]
		var before := p.damage_taken_this_turn
		var verdict := _c2o_walk_player(packet, p, packet.source, applied, trial)
		if verdict != _C2O_OPEN:
			result["damage"] = maxi(0, p.damage_taken_this_turn - before
				+ (packet.remaining() if verdict < 0 else 0))
	else:
		var inst := find_instance(int(question["creature"]))
		var stamp := int(question["stamp"])
		if inst != null:
			var before := inst.damage
			var tally := {"elsewhere": 0}
			var verdict := _c2o_walk_creature(packet, inst, packet.source,
				applied, tally, trial)
			if verdict != _C2O_OPEN:
				if inst.zone != Mtg.Zone.BATTLEFIELD or inst.layer_timestamp != stamp:
					result["gone"] = true
				else:
					result["damage"] = maxi(0, inst.damage - before
						+ (packet.remaining() if verdict < 0 else 0))
	result["open"] = int(trial["open"])
	unmake_to(mark)
	if not nested:
		end_search()
	return result


## How a choice point of [param count] lines is settled WITHOUT asking: a
## trial's next scripted pick (the fixed order's first once the script is
## spent, when the trial says so — or [constant _C2O_OPEN] to stop there),
## the fixed order's first under the 1997 rules
## (`RulesOptions.damage_effects_fixed_order`), or -1: ask.
func _c2o_settled_pick(trial: Dictionary, asked: int, count: int) -> int:
	if not trial.is_empty():
		var picks: Array = trial["picks"]
		if asked < picks.size():
			return clampi(int(picks[asked]), 0, count - 1)
		if bool(trial.get("hint_after", false)):
			return 0
		trial["open"] = count
		return _C2O_OPEN
	if rules.damage_effects_fixed_order:
		return 0
	return -1


## THE PLAYER BRANCH'S CR 616.1 WALK (out of [method _land_damage_impl]):
## every effect that would apply to [param packet] aimed at [param p], the
## seat's pick of which applies first (or the fixed order, under the 1997
## rules or in a [param trial]), then the rule put again to the MODIFIED
## event — CR 616.1e: the list is built afresh, so an effect the event
## reaches only now joins it (Ali from Cairo after Furnace of Rath doubled
## a Bolt), less every effect already applied ([param applied], CR 614.5).
## Returns -1 when the event carries on with what is left of the packet,
## the amount dealt when an effect ended it, or [constant _C2O_OPEN] when a
## trial's script ran out.
func _c2o_walk_player(packet: DamagePacket, p: MtgPlayer, source: CardInstance,
		applied: Array, trial: Dictionary = {}) -> int:
	var gates := _damage_gates(packet, p, source) if applied.is_empty() \
		else _c2a_player_gates_again(packet, p, source, applied)
	var asked := 0
	while not gates.is_empty():
		var pick := 0
		if gates.size() > 1:
			pick = _c2o_settled_pick(trial, asked, gates.size())
			asked += 1
			if pick == _C2O_OPEN:
				return _C2O_OPEN
			if pick < 0:
				pick = _c2o_ask_player(packet, p, gates, applied)
				# The seat may have LOOKED AHEAD, and a search's rewind
				# puts the shield lists back as copies — so the candidates
				# are collected again (they are pure) and the pick is taken
				# at the same place.
				gates = _c2a_player_gates_again(packet, p, source, applied)
				if gates.is_empty():
					break
				pick = clampi(pick, 0, gates.size() - 1)
		var chosen: Dictionary = gates[pick]
		applied.append(_c2a_player_gate_id(p, chosen))
		var verdict := _apply_damage_gate(packet, p, chosen)
		if verdict >= 0:
			return verdict
		if packet.remaining() <= 0:
			return 0
		gates = _c2a_player_gates_again(packet, p, source, applied)
	return -1


## THE CREATURE BRANCH'S CR 616.1 WALK, the twin of
## [method _c2o_walk_player] for a packet aimed at [param inst]: the
## question goes to the creature's CONTROLLER. Returns the same codes;
## what a metered redirect landed elsewhere on the way is added to
## [param tally]'s `elsewhere`. An effect that empties the packet may also
## have changed the body (Rock Hydra sheds +1/+1 counters to do it and can
## shed its last point of toughness with them), so the state-based actions
## are checked before 0 is returned.
func _c2o_walk_creature(packet: DamagePacket, inst: CardInstance,
		source: CardInstance, applied: Array, tally: Dictionary,
		trial: Dictionary = {}) -> int:
	var gates := _creature_damage_gates(packet, inst, source) if applied.is_empty() \
		else _c2a_creature_gates_again(packet, inst, source, applied)
	var asked := 0
	while not gates.is_empty():
		var pick := 0
		if gates.size() > 1:
			pick = _c2o_settled_pick(trial, asked, gates.size())
			asked += 1
			if pick == _C2O_OPEN:
				return _C2O_OPEN
			if pick < 0:
				pick = _c2o_ask_creature(packet, inst, source, gates, applied)
				gates = _c2a_creature_gates_again(packet, inst, source, applied)
				if gates.is_empty():
					break
				pick = clampi(pick, 0, gates.size() - 1)
		var chosen: Dictionary = gates[pick]
		applied.append(_c2a_creature_gate_id(inst, chosen))
		var verdict := _apply_creature_damage_gate(packet, inst, chosen)
		tally["elsewhere"] = int(tally.get("elsewhere", 0)) \
			+ int(chosen.get("elsewhere", 0))
		if verdict >= 0:
			return verdict
		if packet.remaining() <= 0:
			check_state_based_actions()
			return 0
		gates = _c2a_creature_gates_again(packet, inst, source, applied)
	return -1


## Put the player branch's question to the damaged seat. The labels are
## the gates' own; the prompt names the damage ([method _c2o_prompt]).
##
## SIMPLIFIED (docs/ROADMAP.md, "The damage-order question during combat
## damage"): a person can be held on this question, and on
## [method _c2o_ask_creature]'s, only while a spell or ability resolves.
## Asked from combat damage, a person's seat answers with the hint (the
## fixed order) and [method record_choice] logs it as decided for them.
func _c2o_ask_player(packet: DamagePacket, p: MtgPlayer,
		gates: Array[Dictionary], applied: Array) -> int:
	var labels: Array[String] = []
	for gate in gates:
		labels.append(String(gate["label"]))
	var outer := _c2o_question
	_c2o_question = {"branch": &"player", "seat": p.id, "player": p.id,
		"packet": packet, "applied": applied.duplicate(),
		"labels": labels.duplicate()}
	var pick := agents[p.id].choose_option(self, p.id, labels,
		_c2o_prompt(packet, null), 0, false, true)
	_c2o_question = outer
	return maxi(0, pick)


## Put the creature branch's question to the creature's controller. The
## lines are built only here, where there really is a question
## ([method _creature_damage_gates] says why that matters).
func _c2o_ask_creature(packet: DamagePacket, inst: CardInstance,
		source: CardInstance, gates: Array[Dictionary], applied: Array) -> int:
	var labels: Array[String] = []
	for gate in gates:
		labels.append(_creature_damage_gate_label(inst, source, gate))
	var seat := inst.controller_id
	var outer := _c2o_question
	_c2o_question = {"branch": &"creature", "seat": seat,
		"creature": inst.id, "stamp": inst.layer_timestamp, "packet": packet,
		"applied": applied.duplicate(), "labels": labels.duplicate()}
	var pick := agents[seat].choose_option(self, seat, labels,
		_c2o_prompt(packet, inst), 0, false, true)
	_c2o_question = outer
	return maxi(0, pick)


## The question's own words: the damage as it stands now, its source and,
## for a creature, the creature — "Which applies first to the 3 damage
## from Lightning Bolt?", "... to Craw Wurm?".
func _c2o_prompt(packet: DamagePacket, victim: CardInstance) -> String:
	var from := packet.source.data.card_name if packet.source != null else "its source"
	if victim == null:
		return "Which applies first to the %d damage from %s?" % [
			packet.remaining(), from]
	return "Which applies first to the %d damage from %s to %s?" % [
		packet.remaining(), from, victim.data.card_name]


## [param entry]'s place among the entries of [param list] that last the
## turn, -1 when it is not there (see [method _c2a_player_gate_id]).
func _c2o_lasting_index(list: Array, entry: Dictionary) -> int:
	var place := 0
	for other in list:
		if is_same(other, entry):
			return place
		if bool((other as Dictionary).get("all_turn", false)):
			place += 1
	return -1


# --- campaign 2026-10-13 f-sac: the sacrifice clauses' option ---
#
# "WHEN YOU CONTROL NO ISLANDS, SACRIFICE THIS" AND ITS FAMILY, AS A RULES
# FORK (the owner's ruling of 2026-10-13, RulesOptions.sacrifice_clauses_wait).
# Three printed clauses live on CardData: `sacrifice_if_no_land_type` (Sea
# Serpent, Pirate Ship, Dandân, Gorilla Pack's Forests ...),
# `sacrifice_if_you_control_subtype` (Goblins of the Flarg's Dwarf) and
# `sacrifice_condition` (Jihad, Drop of Honey, Serendib Djinn, Floodgate,
# Phyrexian Devourer ...). The 1997 printings read "Bury ... if at any time
# you control no islands" — a check nobody can answer — and that stays the
# answer under every preset: [method check_state_based_actions] sacrifices
# the permanent the moment its clause holds. The modern Oracle text is a
# STATE TRIGGER (CR 603.8), and the player may switch that on: the clause
# then triggers once while it holds, waits on the stack (the doomed
# permanent gets one more use — a Pirate Ship pings once more as its last
# Island goes), cannot trigger again while it waits, and on resolution
# sacrifices the permanent with NO intervening "if" — none of the modern
# Oracle lines prints one, so an Island that came back does not save it.
#
# One trigger per clause kind, shared by every permanent; a waiting
# occurrence is told apart by its card and that card's timestamp. The
# trigger captures the source's timestamp and controller as it triggers:
# a permanent that left (even if it came back — a new object, CR 400.7),
# phased out (CR 702.26b) or changed controllers (CR 701.17a — only its
# controller may sacrifice it) is not sacrificed, and the next check asks
# its clause again for the new controller.

## The three printed clauses (see [method sacrifice_clause_holds]).
enum SacrificeClause { SUBTYPE, NO_LAND, CONDITION }

## The clause triggers, by [enum SacrificeClause]. Definitions, built once
## per game and never written to; a [StackItem] points at one of them.
var _c2s_clause_triggers: Array[TriggeredAbility] = _c2s_build_clause_triggers()


static func _c2s_build_clause_triggers() -> Array[TriggeredAbility]:
	var out: Array[TriggeredAbility] = []
	for text in ["When you control a creature of that type, sacrifice this.",
			"When you control no land of that type, sacrifice this.",
			"When its condition is met, sacrifice this."]:
		# Public, deterministic aftermath: a forecast may resolve it like a
		# death trigger (MtgGame._forecast_aftermath), so a preview reads
		# the doomed permanent as gone under both answers of the fork.
		out.append(TriggeredAbility.new(Mtg.EventType.STATE_CHECK,
			_c2s_resolve_clause, text).capturing(_c2s_clause_context).public_aftermath())
	return out


## Does [param inst]'s printed sacrifice clause of [param kind] hold right
## now? "You" is the permanent's controller. The state-based check and the
## state trigger ask this one predicate, so the two answers of the fork can
## never disagree about WHEN; whether the permanent has abilities at all
## (face down, humbled) is the caller's question.
func sacrifice_clause_holds(inst: CardInstance, kind: int) -> bool:
	match kind:
		SacrificeClause.SUBTYPE:
			var hated := inst.data.sacrifice_if_you_control_subtype
			if hated == "":
				return false
			for other in players[inst.controller_id].battlefield:
				if other != inst and other.is_creature() and other.has_subtype(hated):
					return true
			return false
		SacrificeClause.NO_LAND:
			var land_type := inst.data.sacrifice_if_no_land_type
			if land_type == "":
				return false
			for land in players[inst.controller_id].battlefield:
				if land.is_land() and land.has_subtype(land_type):
					return false
			return true
		SacrificeClause.CONDITION:
			return inst.data.sacrifice_condition.is_valid() \
				and bool(inst.data.sacrifice_condition.call(self, inst))
	return false


## Does [param data] print any of the three clauses?
static func _c2s_has_clause(data: CardData) -> bool:
	return data.sacrifice_if_you_control_subtype != "" \
		or data.sacrifice_if_no_land_type != "" \
		or data.sacrifice_condition.is_valid()


## Is any permanent on the battlefield carrying a clause? Every one is in
## [member _sba_watch], so a board without one pays one short scan.
func _c2s_any_clause() -> bool:
	all_battlefield()
	for inst in _sba_watch:
		if _c2s_has_clause(inst.data):
			return true
	return false


## CR 603.8 for [param inst]'s clauses, with the fork on: each one that
## holds triggers, unless an occurrence of it for this very object is
## already waiting — on the stack, in the cost freeze, or resolving.
## [param pid] is the seat whose battlefield it is on: its controller, who
## controls the trigger (CR 603.3a).
func _c2s_queue_clause_triggers(inst: CardInstance, pid: int, event: GameEvent) -> void:
	if inst.cur_abilities_silenced or not _c2s_has_clause(inst.data):
		return   # face down (CR 708.2) or humbled: no abilities at all
	for kind in [SacrificeClause.SUBTYPE, SacrificeClause.NO_LAND, SacrificeClause.CONDITION]:
		if not sacrifice_clause_holds(inst, kind):
			continue
		var trig: TriggeredAbility = _c2s_clause_triggers[kind]
		if _c2s_clause_pending(inst, trig):
			continue
		var item := StackItem.new()
		item.kind = Mtg.StackKind.TRIGGER
		item.card = inst
		item.controller = pid
		item.trigger = trig
		item.event = event
		item.description = "%s — %s" % [inst.data.card_name, _c2s_clause_text(inst.data, kind)]
		_push_trigger(item)


## Is an occurrence of [param trig] for this incarnation of [param inst]
## still waiting? A permanent that left and came back is a new object
## (CR 400.7) whose clause may trigger at once.
func _c2s_clause_pending(inst: CardInstance, trig: TriggeredAbility) -> bool:
	var queued: Array = stack + _waiting_triggers
	if _resolving_item != null:
		queued.append(_resolving_item)
	for item: StackItem in queued:
		if item.trigger == trig and item.card == inst \
				and _c2s_captured(item, "timestamp") == inst.layer_timestamp:
			return true
	return false


static func _c2s_captured(item: StackItem, key: String) -> int:
	var context: Dictionary = item.cost_paid.get("_trigger_context", {})
	return int(context.get(key, -1))


## What the clause trigger remembers as it triggers: which incarnation of
## its source, under whose control.
static func _c2s_clause_context(_g: MtgGame, s: CardInstance, _e: GameEvent) -> Dictionary:
	return {"timestamp": s.layer_timestamp, "controller": s.controller_id}


## "... sacrifice this." No intervening "if": the clause is not asked
## again. The same object, still on the battlefield and still its
## controller's to sacrifice — or nothing happens.
static func _c2s_resolve_clause(g: MtgGame, s: CardInstance, _e: GameEvent) -> void:
	var context := g.trigger_context(s)
	if not g.is_present(s) \
			or s.layer_timestamp != int(context.get("timestamp", -1)) \
			or s.controller_id != int(context.get("controller", -1)):
		return
	g.sacrifice_permanent(s)


## The card's own printed line for the clause, for the stack and the log
## ("Pirate Ship — When you control no Islands, sacrifice Pirate Ship.").
static func _c2s_clause_text(data: CardData, kind: int) -> String:
	var marker := ""
	match kind:
		SacrificeClause.SUBTYPE: marker = "control a"
		SacrificeClause.NO_LAND: marker = "control no"
	for line in data.oracle_text.split("\n"):
		if line.begins_with("When ") and line.contains(", sacrifice ") \
				and (marker == "" or line.contains(marker)):
			return line
	match kind:
		SacrificeClause.SUBTYPE:
			return "When you control a %s, sacrifice it." % \
				data.sacrifice_if_you_control_subtype.capitalize()
		SacrificeClause.NO_LAND:
			return "When you control no %s, sacrifice it." % \
				data.sacrifice_if_no_land_type.capitalize()
	return "Sacrifice it."


## The permanent [param item] will sacrifice as it resolves, or null: a
## waiting clause trigger whose source is still the same object under the
## same controller. Public reading for the AI — a stack item is public.
func sacrifice_clause_victim(item: StackItem) -> CardInstance:
	if item == null or item.kind != Mtg.StackKind.TRIGGER \
			or item.trigger == null or not _c2s_clause_triggers.has(item.trigger):
		return null
	var s := item.card
	if not is_present(s) or s.layer_timestamp != _c2s_captured(item, "timestamp") \
			or s.controller_id != _c2s_captured(item, "controller"):
		return null
	return s


## Is [param inst] doomed by a clause trigger waiting on the stack (or in
## the cost freeze)? Never true with the fork off: the clause has already
## sacrificed it.
func sacrifice_clause_pending(inst: CardInstance) -> bool:
	if inst == null or (stack.is_empty() and _waiting_triggers.is_empty()):
		return false
	for item in stack + _waiting_triggers:
		if sacrifice_clause_victim(item) == inst:
			return true
	return false
# --- end campaign 2026-10-13 f-sac ---
