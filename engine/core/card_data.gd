class_name CardData
extends RefCounted
## The immutable, printed definition of a card — name, cost, types, stats,
## rules text, and its attached behavior (effects and abilities).
##
## One CardData exists per card NAME (created once by that card's file in
## cards/sets/ and stored in the CardRegistry). Runtime copies of a card in
## a game are CardInstance objects, which point back at their CardData and
## never mutate it.
##
## Card files build a CardData with the fluent builder methods below, e.g.:
## [codeblock]
## func build() -> CardData:
##     return CardData.new("Lightning Bolt", "{R}", Mtg.CardType.INSTANT) \
##         .spell(DamageEffect.new(3).any_target()) \
##         .oracle("Lightning Bolt deals 3 damage to any target.")
## [/codeblock]
## Every builder method returns [code]self[/code] so calls chain. See
## docs/adding-cards.md for the full card-authoring guide.

## Card name — the registry key. Must exactly match the printed name.
var card_name: String

## Parsed mana cost. Lands have an empty cost (they are played, not cast).
var cost: ManaCost

## Bitmask of Mtg.CardType flags.
var types: int = 0

## Bitmask of Mtg.Supertype flags (BASIC, LEGENDARY).
var supertypes: int = 0

## Subtype strings, lowercase ("angel", "aura", "plains"...). Used by
## effects that filter on creature type and by basic-land identification.
var subtypes: Array[String] = []

## Printed power/toughness (creatures only; 0/0 otherwise).
var power: int = 0
var toughness: int = 0

## Printed keyword abilities (Array of Mtg.Keyword values).
var keywords: Array[int] = []

## Oracle rules text — REQUIRED on every card. Shown by UIs and used as
## living documentation: tests compare behavior against this text.
var oracle_text: String = ""

## Flavor text, shown in italics under the rules where the card has any
## (a card made in the game's card creator, [CommunityCard]); no rule reads
## it.
var flavor_text: String = ""

## Set code of the FOLDER this card's file lives in — a Scryfall code
## ("2ed", "4ed", "arn", "atq", "leg", "drk", "past", "phpr"), filled in by
## the CardRegistry loader. It is NOT the card's original printing: ask
## CardRegistry.originally_printed_in() for that (Millstone is an
## Antiquities card that ships in cards/sets/4ed/).
var set_code: String = ""

## THE ILLUSTRATOR, as the printed card credits them: `Duel.hlp`'s "Parts
## of the Card" topic numbers the twelve labelled parts of the enlarged
## card and **part 6 is `Artist`**, which the card face itself prints in
## its bottom-left corner as `Illus. <name>`.
##
## Like [member set_code] it is filled in by the `CardRegistry` loader from
## the Scryfall snapshot in `cards/data/`, NOT written into the card files
## — a credit is metadata about a printing, not behaviour, and putting it
## in `build()` would mean touching every card in the pool to record
## something no rule ever reads.
##
## EMPTY IS LEGAL and must render as nothing at all (never `Illus. `): an
## older `cards/data/` snapshot has no artists in it, and a card the
## snapshot does not name gets no credit rather than a broken one.
var artist: String = ""

## For instants/sorceries: the effects that run, in order, when the spell
## resolves. Each effect may demand targets (see EffectBase.target_spec).
var spell_effects: Array[EffectBase] = []

## Activated abilities usable while the card is on the battlefield.
var activated_abilities: Array[ActivatedAbility] = []

## Triggered abilities that listen for events while on the battlefield.
var triggered_abilities: Array[TriggeredAbility] = []

## Static abilities contributing continuous effects while on the battlefield.
var static_abilities: Array[StaticAbility] = []
## A self-only characteristic definition outside the battlefield (CR 604.3).
## Its battlefield half remains a normal, removable layer-7a static.
var characteristic_definition: Callable

## Triggered abilities that listen while this card is in a GRAVEYARD
## (Nether Shadow's upkeep crawl). Only the turn-based events —
## UPKEEP_START and END_STEP_START — reach graveyard cards, which is every
## timing the 1997 pool uses and keeps the dispatcher's hot path untouched.
var graveyard_triggers: Array[TriggeredAbility] = []

## Triggered abilities that listen while this card is in EXILE — the
## sibling of [member graveyard_triggers], and reached by the same
## turn-based crawl (UPKEEP_START / END_STEP_START only), so the
## dispatcher's hot path is untouched. All Hallow's Eve, which exiles
## ITSELF with counters and ticks them down from there, is the pool's only
## user.
var exile_triggers: Array[TriggeredAbility] = []

## Fluent: add an ability that listens from EXILE.
func with_exile_trigger(ability: TriggeredAbility) -> CardData:
	exile_triggers.append(ability)
	return self

## Append a graveyard-listening triggered ability.
func with_graveyard_trigger(ability: TriggeredAbility) -> CardData:
	graveyard_triggers.append(ability)
	return self

## Mana abilities (tap for mana). Kept separate from activated_abilities
## because mana abilities do not use the stack (CR 605.3b).
var mana_abilities: Array[ManaAbility] = []

## For Auras: what the aura may enchant. Non-null marks the card as an aura;
## it is cast targeting this spec and enters attached to that target.
var aura_target: TargetSpec = null

## Control-Magic-style aura: while attached, the AURA's controller
## controls the host (control changes on attach, reverts to the owner
## when the aura leaves — both handled engine-side in MtgGame).
var aura_steals: bool = false

## An Aura that harms or takes its host, said as data (a community card's:
## [CommunityCard] knows what it built) — [method EffectIntent.aura_aim]
## aims it at the opponent's side.
var ai_aura_hostile: bool = false

## MODAL spell: choose-one modes, each {label: String, effects: Array}.
## Non-empty marks the card modal; spell_effects is then unused. The mode
## index travels with the cast (MtgGame.cast_spell's mode argument).
var modes: Array = []
var object_costs: Array = []
## Announced count of optional repeated additional mana costs, not printed X.
var repeated_additional_cost := ""
## A colored pip in addition to extra_cost_per_target (Primitive Justice).
var extra_target_color_mask := 0
## "An opponent chooses one —" (Fatal Lore, Library of Lat-Nam,
## Misfortune): the labels of the modes the caster's OPPONENT chooses
## between as the spell is cast (CR 601.2b, 700.2) — asked by
## [method MtgGame.cast_spell] once the cost is known to be payable, held
## for a human seat like an opponent-chosen target. The answer rides the
## stack item's cost record as "_opponent_mode" (a copy copies it,
## CR 707.10); the spell's effect reads it with
## `game.cost_paid("_opponent_mode", -1)`. Empty for every other card.
var opponent_modes: Array[String] = []
## The default answer to that question: `(game, spell, caster) -> int`,
## from the CHOOSER's point of view, reading public state only.
var opponent_mode_hint: Callable = Callable()
## The effects a CAST spell resolves with under each of those modes,
## `{mode index: Array of EffectBase}`, for a card whose mode has targets
## of the caster's (Fatal Lore's "up to two target creatures that player
## controls"): they are chosen after the opponent's mode, inside the same
## announcement, and become the stack item's targets ([OpponentModeCast]).
## Empty for a card whose modes target nothing — its [member spell_effects]
## read the mode themselves.
var opponent_mode_effects: Dictionary = {}

## Alternative payment choices share the ordinary mode/target UI, but do
## not change the printed mana cost or mana value (CR 118.9, 601.2b/f/h).
## A payment row has the SAME effects as its printed-cost row. Copies keep
## those effects; costs are never paid a second time by copying a spell.
func with_pitch_cost(color: int, life := 0) -> CardData:
	var effects := spell_effects.duplicate()
	modes = [{"label": "Pay " + cost.text, "effects": effects},
		{"label": "Exile another %s card from your hand%s" % [Mtg.COLOR_NAMES[color],
			" and pay %d life" % life if life > 0 else ""], "effects": effects,
			"payment": {"cost": ManaCost.parse(""), "exile_color": color, "life": life}}]
	return self

func payment_option(mode: int) -> Dictionary:
	return modes[mode].get("payment", {}) if mode >= 0 and mode < modes.size() else {}

func payment_base(mode: int) -> ManaCost:
	return payment_option(mode).get("cost", cost)

## AI's mode chooser for modal cards: Callable(game, pid) -> int.
## Unset = mode 0. Cards ship their own judgment (see red_elemental_blast).
var ai_mode_picker: Callable = Callable()

## COST MODIFIERS this permanent radiates while on the battlefield
## (Gloom's tax, Mana Matrix's discount). Optional keys:
##   "spell":   Callable(game, caster_pid, data: CardData,
##                       modifier: CardInstance) -> int
##   "ability": Callable(game, caster_pid, source: CardInstance,
##                       modifier: CardInstance) -> int
## Each returns extra GENERIC mana added to the cost (negative reduces it).
## "spell_colored": same arguments as "spell", returning a dictionary
## of ManaColor -> additional pips (Derelor). Applied before substitutions.
## MtgGame sums across every battlefield permanent that carries one at
## cast/activation time, passing each callback ITS OWN source as
## [code]modifier[/code] — that is how "spells YOU cast cost less" knows
## whose spells it means, and why two opposing Matrices no longer discount
## each other's.
var cost_modifier: Dictionary = {}

## Animate-Dead-style aura: it targets a creature card in a GRAVEYARD;
## resolving returns that card to the battlefield under the aura
## controller's control and attaches; when the aura leaves, the creature
## is destroyed (the modern oracle's behavior). Engine-side in MtgGame.
var aura_reanimates: bool = false
## An Aura initially enchanting a graveyard card, with a real ETB
## reanimation trigger (Dance of the Dead), not immediate resurrection.
var aura_graveyard_entry := false

## For protection-granting auras (the Wards): the colors THIS aura grants
## its host protection from. The aura-vs-protection state-based action
## ignores these colors for this aura only — the printed "This effect
## doesn't remove this Aura" rider (White Ward survives its own grant;
## any OTHER pro-white source still evicts it, CR 702.16d). Set by
## [method grants_host_protection], which also installs the granting
## static ability.
var aura_grants_protection: int = 0

## Protection from colors, as an Mtg.ManaColor bitmask (0 = none).
## Grants the full DEBT bundle (CR 702.16): can't be Damaged by, Enchanted
## by, Blocked by, or Targeted by sources of these colors. Enforced in
## MtgGame.deal_damage, check_state_based_actions, CombatState, and
## TargetSpec.is_legal respectively.
var protection_from: int = 0

## Landwalk land types (lowercase subtype strings, e.g. ["swamp"]).
## A creature with landwalk can't be blocked while the defending player
## controls a land of that type (CR 702.14) — checked in CombatState.
var landwalk: Array[String] = []

## Subtypes that can't block this creature (Juggernaut's "can't be blocked
## by Walls" → ["wall"]). Checked in CombatState.block_illegality.
var cant_be_blocked_by: Array[String] = []

## "This creature can't block creatures with power N or greater"
## (Ironclaw Orcs → 2). 0 = no restriction. CombatState checks the
## attacker's LIVE power against it.
var cant_block_power_ge: int = 0

## "This creature can't be blocked by creatures with power N or greater"
## (Amrou Kithkin → 3). 0 = no restriction. CombatState checks the
## blocker's LIVE power against it.
var cant_be_blocked_by_power_ge: int = 0

## "This creature can block an ADDITIONAL creature each combat"
## (Two-Headed Giant of Foriys → 1). 0 = the one attacker every blocker
## may block (CR 509.1b); -1 = any number. MtgGame.declare_blockers checks
## the LIVE value ([member CardInstance.cur_extra_blocks]).
var extra_blocks: int = 0

## "This creature can't be the target of Aura spells" (Bartel Runeaxe,
## Tetsuo Umezawa). Checked by TargetSpec.is_legal when the targeting
## source is an Aura spell on the stack — abilities and non-aura spells
## are unaffected.
var cant_be_aura_target: bool = false

## RAMPAGE N (CR 702.23, Legends' signature keyword): "Whenever this
## creature becomes blocked, it gets +N/+N until end of turn for each
## creature blocking it beyond the first." 0 = no rampage. Applied by
## MtgGame right after blockers are declared, as an until-end-of-turn
## pump — so a second combat this turn (extra-turn shenanigans aside)
## keeps the bonus, exactly as printed.
var rampage: int = 0

## "If this creature would die, return it to its owner's hand instead"
## (Firestorm Phoenix). A REPLACEMENT effect: MtgGame bounces it and no
## dies-trigger fires.
var dies_returns_to_hand: bool = false

## The rider on the line above: "Until that player's next turn, that
## player plays with that card revealed in their hand and can't play it"
## (Firestorm Phoenix). MtgGame stamps CardInstance.hand_lock_turn /
## revealed_in_hand on the returned card.
var dies_to_hand_locks: bool = false

## "You may choose not to untap this permanent during your untap step"
## (Rubinia Soulsinger, Old Man of the Sea, Preacher, Phyrexian Gremlins,
## Ashnod's Battle Gear). The controller is asked in their untap step
## (MtgGame._untap_step, `@ISLAND_FISH_JASCONIUS`'s "Untap <name>." /
## "Don't untap."); the heuristic keeps the permanent tapped while it is
## sustaining something (a control leash or a remembered "for as long as
## this remains tapped" effect) and untaps it otherwise.
var may_skip_untap: bool = false

## "If you would begin your turn while this artifact is tapped, you may
## skip that turn instead. If you do, untap this artifact." (Time Vault.)
## A CR 614.10 replacement of the turn's BEGINNING: MtgGame._begin_turn
## asks its controller before the untap step (`@TIME_VAULT`: "Play this
## turn." / "Skip this turn to untap."), and a skipped turn is proceeded
## past as though it did not exist (CR 500.9) — no untap, upkeep, draw or
## cleanup step. One skipped turn untaps ONE such permanent (CR 616.1).
var skips_turn_to_untap: bool = false

## "This permanent enters with N <kind> counters on it" (Triskelion's
## three +1/+1, Clockwork Beast's seven +1/+0, Rasputin's seven dream
## counters). Kind -> count; applied by MtgGame as the permanent enters.
var enters_with_counters: Dictionary = {}

## "This permanent can't have more than N <kind> counters on it"
## (Rasputin's seven dream counters). Kind -> most. Honoured wherever
## counters arrive — [method MtgGame.add_counters] and the counters a
## permanent enters with — while the permanent has its abilities.
var counter_caps: Dictionary = {}

## "This permanent enters the battlefield tapped." (Nevinyrral's Disk.)
var enters_tapped: bool = false

## "Can't attack unless defending player controls a [land type]"
## (Sea Serpent's island clause). Lowercase land subtype, "" = no clause.
var attack_needs_defender_land: String = ""

## "When you control no [land type], sacrifice this" (Sea Serpent,
## Pirate Ship, Dandan, Merchant Ship, Gorilla Pack's Forests). Lowercase
## land subtype, "" = no clause. A RULES FORK since 2026-10-13
## (RulesOptions.sacrifice_clauses_wait, off under every preset): off, it
## is checked as a state-based action — the 1997 printings' "Bury … if at
## any time", no response window; on, it is the modern Oracle's state
## trigger (CR 603.8), waiting on the stack so the doomed permanent gets
## one more use (MtgGame.sacrifice_clause_holds, docs/mechanics.md). The
## two clauses below follow the same switch.
var sacrifice_if_no_land_type: String = ""

## "Cast this spell only ..." — a TIMING rider on a spell (Reset's "only
## during an opponent's turn after their upkeep step", Berserk's "only
## before the combat damage step", Teleport's "only during the declare
## attackers step"). A predicate
## [code]func(game: MtgGame, pid: int) -> String[/code] returning "" when
## the cast is legal, or a human-readable refusal. Checked by
## MtgGame.cast_spell before any cost is paid — and consulted by the AI,
## so it never plans a cast the engine will bounce. Unset = the ordinary
## instant/sorcery timing rules only. Set it with [method castable_only_when].
var cast_condition: Callable = Callable()
## Pure post-announcement check: func(game, pid, card, x, targets).
## Unlike cast_condition this is called only after X has been chosen.
var announcement_condition: Callable = Callable()

## Fluent: attach a "Cast this spell only ..." rider.
func castable_only_when(cb: Callable) -> CardData:
	cast_condition = cb
	return self


## THE STEP THIS CARD IS WAITED FOR IN (a [enum Mtg.Step]; -1 = none), for
## an instant whose clause above leaves it a moment no window of the duel
## screen covers — Festival's "only during an opponent's upkeep", the last
## step before an attack for Siren's Call, your own end step for
## Necrologia. Read by a front end that passes priority for the player
## (GitHub issue #56): the step holds while the card could be cast. No
## rule reads it.
var hold_step: int = -1

## Fluent: see [member hold_step].
func held_for(step: int) -> CardData:
	hold_step = step
	return self


## The general form of the clause above: "When <condition>, sacrifice
## this permanent" (Jihad's "when the chosen player controls no nontoken
## permanents of the chosen color", Floodgate's "when this creature has
## flying"). A predicate
## [code]func(game: MtgGame, source: CardInstance) -> bool[/code] that
## returns true when the permanent must go. Unset = no such clause.
## Enforced by MtgGame exactly like its land-typed sibling — a state-based
## check, or a state trigger under the rules fork — so a card never writes
## this clause as a trigger of its own; set it with [method sacrifices_when].
var sacrifice_condition: Callable = Callable()

## Fluent: attach a "sacrifice this when <condition>" clause.
func sacrifices_when(cb: Callable) -> CardData:
	sacrifice_condition = cb
	return self


func _init(p_name: String = "", p_cost: String = "", p_types: int = 0) -> void:
	card_name = p_name
	cost = ManaCost.parse(p_cost)
	types = p_types


## THE SAME CARD UNDER ANOTHER NAME: every field of this one (its
## abilities are shared, as every copy of a card shares them; the lists
## that hold them are its own), for a card that keeps this one's rules.
func copy_named(new_name: String) -> CardData:
	var out := CardData.new(new_name, "", types)
	for property in get_property_list():
		if (int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0:
			continue
		var key := String(property["name"])
		var value: Variant = get(key)
		if value is Array or value is Dictionary:
			value = value.duplicate()
		out.set(key, value)
	out.card_name = new_name
	return out


# ---------------------------------------------------------------- builders --

## Set printed power/toughness. Creatures only.
func pt(p_power: int, p_toughness: int) -> CardData:
	power = p_power
	toughness = p_toughness
	return self

## Add printed keywords, e.g. .with_keywords([Mtg.Keyword.FLYING]).
func with_keywords(list: Array) -> CardData:
	for k in list:
		keywords.append(k)
	return self

## Add supertypes (Mtg.Supertype flags OR'd together).
func with_supertypes(mask: int) -> CardData:
	supertypes |= mask
	return self

## Add subtype strings (stored lowercase).
func with_subtypes(list: Array) -> CardData:
	for s in list:
		subtypes.append(String(s).to_lower())
	return self

## Set the oracle text. Required — the registry warns on cards without it.
func oracle(text: String) -> CardData:
	oracle_text = text
	return self

## Append a resolution effect (instants/sorceries).
func spell(effect: EffectBase) -> CardData:
	spell_effects.append(effect)
	return self

## Append an activated ability.
func activated(ability: ActivatedAbility) -> CardData:
	activated_abilities.append(ability)
	return self

## Append a triggered ability.
func triggered(ability: TriggeredAbility) -> CardData:
	triggered_abilities.append(ability)
	return self

## Append a static ability.
func static_ability(ability: StaticAbility) -> CardData:
	static_abilities.append(ability)
	return self


# ------------------------------------------- Pack 8 E5: stack statics --

## STATIC ABILITIES THAT FUNCTION WHILE THIS CARD IS A SPELL ON THE STACK
## (CR 611.3, 113.6b): "As long as Torrent of Lava is on the stack, each
## creature has '{T}: Prevent the next 1 damage that would be dealt to this
## creature by Torrent of Lava this turn.'" Run by
## [method ContinuousEffects.recalculate] for every spell on the stack that
## carries one, in the same layer passes and with the same tags as a
## battlefield static ([member StaticAbility.changes_types] ...); the
## `source` handed to `apply` is the spell's [CardInstance] on the stack.
## They stop the moment the spell leaves the stack, resolved or not.
var stack_static_abilities: Array[StaticAbility] = []

## Fluent: add a static that functions while this card is on the stack.
func stack_static(ability: StaticAbility) -> CardData:
	stack_static_abilities.append(ability)
	return self


## "As long as this is on the stack, spells that target it cost {N} more
## to cast" (Kaervek's Torch): generic mana added to the cost of every
## SPELL cast with this spell among its targets ([method
## MtgGame.spell_payment]'s `targets`, CR 601.2f). 0 = none.
var targeting_surcharge: int = 0

## Fluent: set [member targeting_surcharge].
func with_targeting_surcharge(n: int) -> CardData:
	targeting_surcharge = maxi(n, 0)
	return self


## "This creature can't be destroyed by lethal damage unless lethal damage
## dealt by a single source is marked on it" (Ogre Enforcer): installs the
## static that sets [member CardInstance.cur_lethal_needs_single_source], so
## the rule follows the live object (a silenced or face-down Ogre loses it)
## and the lethal-damage state-based action reads it
## ([method MtgGame.lethal_damage_spared]).
func with_lethal_needs_single_source() -> CardData:
	static_abilities.append(StaticAbility.new(CardData._lethal_needs_single_source,
		"This creature can't be destroyed by lethal damage unless lethal damage dealt by a single source is marked on it."))
	return self


static func _lethal_needs_single_source(_game: MtgGame, source: CardInstance) -> void:
	source.cur_lethal_needs_single_source = true

## Append a mana ability (tap-for-mana).
func mana(ability: ManaAbility) -> CardData:
	mana_abilities.append(ability)
	return self

## Mark this card as an Aura enchanting [param spec] (also adds the "aura"
## subtype so filters can find it).
func enchants(spec: TargetSpec) -> CardData:
	aura_target = spec
	if not subtypes.has("aura"):
		subtypes.append("aura")
	return self

## Grant protection from the colors in [param color_mask] (Mtg.ManaColor
## flags OR'd together).
func with_protection_from(color_mask: int) -> CardData:
	protection_from |= color_mask
	return self

## Grant landwalk of the given land types (lowercase strings).
func with_landwalk(land_types: Array) -> CardData:
	for t in land_types:
		landwalk.append(String(t).to_lower())
	return self

## Declare subtypes that can't block this creature (lowercase strings).
func with_cant_be_blocked_by(subtype_list: Array) -> CardData:
	for t in subtype_list:
		cant_be_blocked_by.append(String(t).to_lower())
	return self

## "Can't block creatures with power [threshold] or greater" (Ironclaw Orcs).
func with_cant_block_power_ge(threshold: int) -> CardData:
	cant_block_power_ge = threshold
	return self

## "Can't be blocked by creatures with power [threshold] or greater"
## (Amrou Kithkin).
func with_cant_be_blocked_by_power_ge(threshold: int) -> CardData:
	cant_be_blocked_by_power_ge = threshold
	return self

## Fluent: this creature may block [param n] attackers beyond the first
## (-1 = any number). Two-Headed Giant of Foriys.
func with_extra_blocks(n: int) -> CardData:
	extra_blocks = n
	return self

## Mark the card as untargetable by Aura spells.
func with_no_aura_targeting() -> CardData:
	cant_be_aura_target = true
	return self

## Grant rampage [param n] (see [member rampage]).
func with_rampage(n: int) -> CardData:
	rampage = n
	return self

## Mark the card as returning to hand instead of dying. With
## [param locked_until_next_turn] the returned card is also revealed in
## its owner's hand and can't be played until that player's next turn
## (Firestorm Phoenix's full text).
func with_dies_to_hand(locked_until_next_turn := false) -> CardData:
	dies_returns_to_hand = true
	dies_to_hand_locks = locked_until_next_turn
	return self

## Mark the card as "you may choose not to untap this permanent".
func with_may_skip_untap() -> CardData:
	may_skip_untap = true
	return self

## Mark the card as "if you would begin your turn while this is tapped, you
## may skip that turn instead. If you do, untap this" (Time Vault).
func with_skip_turn_to_untap() -> CardData:
	skips_turn_to_untap = true
	return self

## Add an "enters with N <kind> counters" clause.
func with_enters_counters(kind: String, count: int) -> CardData:
	enters_with_counters[kind] = count
	return self

## Add a "can't have more than N <kind> counters" clause ([member counter_caps]).
func with_counter_cap(kind: String, most: int) -> CardData:
	counter_caps[kind] = most
	return self

## Mark the card as entering the battlefield tapped.
func with_enters_tapped() -> CardData:
	enters_tapped = true
	return self

## Add a "can't attack unless defender controls a <land type>" clause.
func with_attack_needs_defender_land(land_type: String) -> CardData:
	attack_needs_defender_land = land_type.to_lower()
	return self

## "When you control a <creature subtype>, sacrifice this" (Goblins of
## the Flarg's Dwarf clause). Lowercase subtype, "" = no clause;
## enforced by MtgGame like [member sacrifice_if_no_land_type], under the
## same rules fork.
var sacrifice_if_you_control_subtype: String = ""

## Add a "when you control a <subtype>, sacrifice this" clause.
func with_sacrifice_if_you_control(subtype: String) -> CardData:
	sacrifice_if_you_control_subtype = subtype.to_lower()
	return self

## "You may have this permanent enter as a copy of ..." (Clone, Copy
## Artifact, Vesuvan Doppelganger). A REPLACEMENT effect, applied by
## MtgGame as the permanent enters — before state-based actions, so a 0/0
## Clone never dies on the way in. Keys:
##   "filter":          Callable(inst: CardInstance) -> bool (what may be copied)
##   "desc":            String (agent prompt / refusal text)
##   "extra_types":     int   (Copy Artifact's "...in addition")
##   "keep_own_colors": bool  (Vesuvan Doppelganger)
var enters_as_copy: Dictionary = {}

## Mark this card as entering as a copy (see [member enters_as_copy]).
## [param transform] optionally rewrites the copied definition before it is
## adopted — Vesuvan Doppelganger's "and it has this ability".
func with_enters_as_copy(filter: Callable, desc: String,
		extra_types := 0, keep_own_colors := false,
		transform := Callable()) -> CardData:
	enters_as_copy = {
		"filter": filter, "desc": desc,
		"extra_types": extra_types, "keep_own_colors": keep_own_colors,
		"transform": transform,
	}
	return self


## "As this permanent enters, <choose / pay / sacrifice>" — a REPLACEMENT
## effect (CR 614.1c), not a triggered ability:
## [code]func(game: MtgGame, inst: CardInstance, controller: int) -> void[/code].
## MtgGame runs it as the permanent arrives — once it is on the battlefield,
## so the callback may sacrifice, pay life or ask its controller something
## through the usual funnel, but BEFORE state-based actions or any
## ENTERS_BATTLEFIELD trigger has seen it. That window is what lets a */*
## body settle its size before the 0/0 check could kill it (Wood Elemental,
## Nameless Race) and what makes the choice unobservable, exactly as a
## replacement effect should be.
##
## What was decided belongs in [member CardInstance.memory], where the
## card's own characteristic-defining static reads it and which the engine
## clears when the permanent leaves (CR 400.7).
var as_enters: Callable = Callable()

## Fluent: install an "as this enters" replacement (see [member as_enters]).
func as_it_enters(cb: Callable) -> CardData:
	as_enters = cb
	return self


## "If this enchantment leaves the battlefield, this effect continues until
## end of turn" (Titania's Song) — the IMMEDIATE half of leaving the
## battlefield, and the twin of [member as_enters].
##
## Neither a replacement nor a trigger. A trigger cannot express this: it
## goes on the stack and resolves after [method ContinuousEffects.recalculate]
## has already recomputed the world WITHOUT the departing permanent's
## statics, and by then there is nothing left to continue. MtgGame calls
## this at the instant the permanent leaves, from every exit the
## battlefield has — graveyard, exile, hand and ante — after the
## leave-triggers are on the stack and after this object's own floating
## effects are dropped (CR 400.7), but BEFORE the recalculation. So the
## callback sees the board exactly as this permanent left it, and may
## register floating effects of its own with a duration
## ([ContinuousEffects.Duration], CR 611.2b).
##
## [code]func(game: MtgGame, inst: CardInstance, controller: int,
## parting_memory: Dictionary) -> void[/code] — `controller` is who
## controlled it as it left, which is not necessarily its owner (Control
## Magic), and `parting_memory` is the snapshot of [member
## CardInstance.memory] taken before the battlefield-state wipe, the same
## one the LEAVES_BATTLEFIELD event carries (Oubliette's prisoner).
var as_leaves: Callable = Callable()

## Fluent: install an immediate leave hook (see [member as_leaves]).
func as_it_leaves(cb: Callable) -> CardData:
	as_leaves = cb
	return self


## A SHALLOW copy of this definition — same name, same cost, same effect and
## ability objects. Used to build the modified definition a copy adopts
## ("except it has this ability" — Vesuvan Doppelganger); CardData is
## immutable in practice, so sharing the inner objects is safe.
## Copies every script variable, so new fields are picked up automatically.
func shallow_copy() -> CardData:
	var out := CardData.new(card_name, cost.text, types)
	for prop in get_property_list():
		if (prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0:
			out.set(prop.name, get(prop.name))
	return out


## A shallow copy of this definition carrying one EXTRA triggered ability.
func with_extra_trigger(trigger: TriggeredAbility) -> CardData:
	var out := shallow_copy()
	var triggers: Array[TriggeredAbility] = []
	triggers.append_array(triggered_abilities)
	triggers.append(trigger)
	out.triggered_abilities = triggers
	return out


## Add a "when you control no <land type>, sacrifice this" clause.
func with_sacrifice_if_no_land(land_type: String) -> CardData:
	sacrifice_if_no_land_type = land_type.to_lower()
	return self

## PLAY BAN this permanent radiates while on the battlefield ("players
## can't cast spells or play lands with a name originally printed in the
## Arabian Nights expansion" — City in a Bottle).
## [code]Callable(game, pid, data: CardData) -> bool[/code]; returning true
## forbids the cast or land drop. MtgGame checks every battlefield
## permanent at cast/play time.
## "When a spell or ability an opponent controls causes you to discard this
## card, ..." — a trigger that fires while the card is in a HAND, which is
## the one zone no ability list reaches. Called by MtgGame.discard_cards /
## discard_random as the card leaves:
## [code]func(game: MtgGame, inst: CardInstance, pid: int,
## cause_pid: int) -> void[/code], where cause_pid is the controller of the
## spell or ability that caused it ([method MtgGame.current_resolution_controller])
## or -1 for a discard nobody caused (the cleanup discard). Psychic Purge is
## the pool's only user.
var on_discarded: Callable = Callable()

## Fluent: attach a discard trigger (see [member on_discarded]).
func triggers_when_discarded(cb: Callable) -> CardData:
	on_discarded = cb
	return self


## "If a player would draw a card, instead ..." — a REPLACEMENT effect
## (CR 614) that applies for as long as this permanent is on the
## battlefield. Signature:
## [code]func(game: MtgGame, source: CardInstance, pid: int,
## ctx: Dictionary) -> bool[/code]; return TRUE when the draw was replaced
## (no card is drawn), FALSE to let it happen. [code]ctx[/code] carries
## `player`, `in_draw_step` and `draw_number` (1-based within the current
## step). Applied by MtgGame._replace_draw, which is the only caller.
## Island Sanctuary, Chains of Mephistopheles.
var draw_replacement: Callable = Callable()

## THE PURE HALF of the same replacement — "would you apply to this draw?",
## asked of every candidate BEFORE any of them runs, because CR 616.1 gives
## the affected player the choice when more than one applies. Same signature
## as [member draw_replacement] but with no side effects and no question
## put to any seat: [code]func(game: MtgGame, source: CardInstance,
## pid: int, ctx: Dictionary) -> bool[/code]. Required beside every
## `draw_replacement` — MtgGame._replace_draw cannot build the candidate
## list without it, and a replacement that answered by RUNNING would have
## already asked its own question by the time the choice was put.
var draw_replacement_applies: Callable = Callable()

## Fluent: attach a draw replacement (see [member draw_replacement]) and
## the pure predicate that says whether it applies (CR 616.1).
func replaces_draws(cb: Callable, applies: Callable) -> CardData:
	draw_replacement = cb
	draw_replacement_applies = applies
	return self


## "If you would begin your draw step, you may skip that step instead"
## (Fasting) — the same CR 614 replacement applied to a turn-based action
## rather than to a draw. [code]func(game: MtgGame, source: CardInstance,
## pid: int) -> bool[/code]; TRUE skips the whole step, so no draw happens,
## no DRAW_STEP event fires and nobody gets priority in it.
var draw_step_replacement: Callable = Callable()

## Fluent: attach a draw-step replacement (see [member draw_step_replacement]).
func replaces_draw_step(cb: Callable) -> CardData:
	draw_step_replacement = cb
	return self


var play_ban: Callable = Callable()

## Fluent: radiate a play ban (see [member play_ban]).
func bans_playing(cb: Callable) -> CardData:
	play_ban = cb
	return self


## "Activated abilities of artifacts can't be activated" (Null Rod) — an
## ACTIVATION ban this permanent radiates while it is on the battlefield
## (and not silenced or phased out). A predicate
## [code]func(game: MtgGame, source: CardInstance, pid: int,
## inst: CardInstance, ability: Variant, is_mana: bool) -> bool[/code]:
## TRUE forbids [param pid] to activate [param ability] (an
## ActivatedAbility, or a ManaAbility when [param is_mana]) of
## [param inst]. Mana abilities are activated abilities (CR 605.1a), so a
## ban that does not test [param is_mana] reaches them too — read by
## MtgGame.activation_ban_reason for activate_ability, tap_for_mana and
## ManaPlanner.sources. Set with [method bans_activations].
var activation_ban: Callable = Callable()

## Fluent: radiate an activation ban (see [member activation_ban]).
func bans_activations(cb: Callable) -> CardData:
	activation_ban = cb
	return self


## Mirage's "You may cast this spell as though it had flash. If you cast it
## any time a sorcery couldn't have been cast, the controller of the
## permanent it becomes sacrifices it at the beginning of the next cleanup
## step" (Armor of Thorns, Soar, Parapet, Necromancy ...). MtgGame reads it
## twice: the timing check lets the spell be cast like an instant, and
## cast_spell — when a sorcery could NOT have been cast at that moment —
## stamps `memory["flash_cast"] = true` on the spell and schedules the
## cleanup-step sacrifice of the permanent it becomes (CR 514.3a). Set with
## [method with_flash_rider].
var flash_rider: bool = false

## Fluent: the Mirage flash rider (see [member flash_rider]).
func with_flash_rider() -> CardData:
	flash_rider = true
	return self


## "Artifacts, creatures and lands your opponents control ENTER TAPPED"
## (Kismet) — a REPLACEMENT effect (CR 614.1c), not a trigger: the
## permanent is never untapped, so nothing that watches for a permanent
## becoming tapped (Psychic Venom, Powerleech, Haunting Wind) ever fires.
## [code]func(game: MtgGame, source: CardInstance, entering: CardInstance,
## controller: int) -> bool[/code], asked of every battlefield permanent as
## something arrives; TRUE means it arrives tapped.
var enters_tapped_rule: Callable = Callable()

## Fluent: radiate an enters-tapped replacement (see
## [member enters_tapped_rule]).
func taps_permanents_entering(cb: Callable) -> CardData:
	enters_tapped_rule = cb
	return self


## "Lands can't enter the battlefield" (Worms of the Earth) — the REFUSAL
## twin of [member enters_tapped_rule]. Same shape, same question, asked of
## every permanent already on the battlefield as something arrives; the
## difference is the answer, because this one has to deny an arrival rather
## than modify one. TRUE means the object does not enter at all, so no
## enters-the-battlefield trigger fires and — since it never entered —
## neither does any leave- or dies-trigger.
## [code]func(game: MtgGame, source: CardInstance, entering: CardInstance,
## controller: int) -> bool[/code]
var enters_ban_rule: Callable = Callable()

## Fluent: radiate an enters-the-battlefield ban (see
## [member enters_ban_rule]).
func bans_permanents_entering(cb: Callable) -> CardData:
	enters_ban_rule = cb
	return self


## "If you can't, put this creature into its owner's graveyard INSTEAD OF
## onto the battlefield" (Frankenstein's Monster) — a card's veto on its
## OWN arrival, the self-scoped half of [member enters_ban_rule]. Asked
## before the permanent touches the battlefield, which is the whole point
## of the printed wording: a Monster that cannot be assembled never enters,
## so nothing ever sees it on the battlefield and nothing sees it die.
## [code]func(game: MtgGame, inst: CardInstance, controller: int) -> String[/code]
## — "" to enter, otherwise the reason it cannot.
var entry_condition: Callable = Callable()

## A replacement that pays before entry, after pure arrival prohibitions.
## Return false to replace entry with the owner's graveyard. The card has
## never entered, so no ETB/leaves/dies event fires. Never called by dry runs.
var entry_payment: Callable = Callable()

## WHAT THIS CARD ASKS FOR AS IT ENTERS, in a player's words — "two untapped
## lands to sacrifice" (Lotus Vale's [member entry_payment]), "an untapped
## Forest to return to your hand" (Jungle Basin's trigger, [member
## entry_returns]), "a land card to discard" (Mox Diamond). Said when it isn't
## there and the card would be lost ([method MtgGame.play_land], [method
## MtgGame.cast_spell], GitHub issue #75). "" for every other card.
var entry_asks: String = ""

## The basic land type of the untapped land an arrival trigger returns to hand
## or else sacrifices this land ("forest": Jungle Basin). "" for none.
var entry_returns: String = ""

## Fluent: install an arrival veto (see [member entry_condition]).
func enters_only_if(cb: Callable) -> CardData:
	entry_condition = cb
	return self


## ADDITIONAL COST: "As an additional cost to cast this spell, sacrifice a
## <desc>" (Metamorphosis). {"desc": String, "filter": Callable(inst) -> bool}
## or empty. MtgGame picks a body through the caster's DecisionAgent, refuses
## the cast when there is none, and sacrifices it as the spell is put on the
## stack (CR 601.2h) — recording its mana value in the spell's own memory so
## the resolving effect can read it.
var additional_sacrifice: Dictionary = {}

## A spell's additional life payment is a COST, not damage or life loss
## on resolution. X may be chosen even when no {X} appears in the mana cost.
var additional_life: int = 0
var additional_life_is_x: bool = false

func with_additional_life(amount: int, uses_x := false) -> CardData:
	additional_life = amount
	additional_life_is_x = uses_x
	if uses_x: cost.has_x = true
	return self

func life_payment(x_value: int) -> int:
	return x_value if additional_life_is_x else additional_life

## Add an "as an additional cost, sacrifice a <desc>" clause.
func with_additional_sacrifice(desc: String, filter: Callable) -> CardData:
	additional_sacrifice = {"desc": desc, "filter": filter}
	return self


## "This spell costs {N} more to cast for each target beyond the first"
## (Fireball). 0 = no such clause. MtgGame adds it as generic mana once the
## targets are known (CR 601.2f).
var extra_cost_per_target: int = 0

## Add the "costs {n} more for each target beyond the first" clause.
func with_extra_cost_per_target(n: int) -> CardData:
	extra_cost_per_target = n
	return self

## "This spell costs N life more to cast for each target" (Phyrexian
## Purge) — a cost increase paid in LIFE (CR 601.2f), for EVERY target
## (not "beyond the first"). MtgGame refuses the cast when the caster's
## life is below it and pays it with the rest of the cost.
var extra_life_per_target: int = 0

## Fluent: see [member extra_life_per_target].
func with_life_per_target(n: int) -> CardData:
	extra_life_per_target = n
	return self

## Add one ADDITIONAL object-cost group (engine/additional_object_costs.gd)
## — "As an additional cost to cast this spell, return X Swamps you control
## to their owner's hand" (Infernal Harvest), "sacrifice all permanents you
## control and discard your hand" (Kaervek's Spite). A count-is-X group
## makes X an announced value even with no {X} in the mana cost (CR 107.3,
## 601.2b); the mana value stays the printed one.
func with_object_cost(group: Dictionary) -> CardData:
	object_costs.append(group)
	if group.get("count_is_x", false):
		cost.has_x = true
	return self

## An ALTERNATIVE COST — "You may sacrifice two Mountains rather than pay
## this spell's mana cost" (Fireblast), "You may exile the top three black
## cards of your graveyard rather than pay this spell's mana cost"
## (Spinning Darkness). [param payment] keys, all optional:
##   "mana": String — the mana paid instead (default: none);
##   "object_costs": Array — groups from engine/additional_object_costs.gd;
##   "life": int — life paid with it;
##   "exile_color": int — "exile a <color> card from your hand" (the pitch
##   cost [method with_pitch_cost] makes).
## It is the same mode/payment row with_pitch_cost writes: the spell gets a
## "Pay <printed cost>" row and one row per alternative, sharing the SAME
## effects, so the caster picks the payment exactly as they pick a mode.
## The printed mana cost and so the mana value never change (CR 118.9,
## 202.3). Call it once per alternative; call it on a non-modal card only.
func with_alternative_cost(label: String, payment: Dictionary) -> CardData:
	var effects := spell_effects.duplicate()
	if modes.is_empty():
		modes = [{"label": "Pay " + cost.text, "effects": effects}]
	var row := {"cost": ManaCost.parse(String(payment.get("mana", "")))}
	if payment.has("object_costs"): row["object_costs"] = payment.object_costs
	if int(payment.get("life", 0)) > 0: row["life"] = int(payment.life)
	if int(payment.get("exile_color", 0)) != 0: row["exile_color"] = int(payment.exile_color)
	modes.append({"label": label, "effects": modes[0]["effects"], "payment": row})
	return self

## "If this creature would die, put it on top of its owner's library
## instead" (Gravebane Zombie) — a REPLACEMENT (CR 614.1): MtgGame puts it
## on top of the library and it never dies, so no dies-trigger fires. The
## sibling of [member dies_returns_to_hand].
var dies_to_library_top: bool = false

## Fluent: see [member dies_to_library_top].
func with_dies_to_library_top() -> CardData:
	dies_to_library_top = true
	return self

## "You may discard this card any time you could cast an instant"
## (Circling Vultures) — a SPECIAL ACTION from the hand (CR 116.2, no
## stack): MtgGame.discard_as_special_action.
var discard_special_action: bool = false

## Fluent: see [member discard_special_action].
func with_discard_special_action() -> CardData:
	discard_special_action = true
	return self

## Pack 10 E2 — "Cycling [cost] ([cost], Discard this card: Draw a card.)"
## (CR 702.29a): an activated ability that functions only from its owner's
## hand ([method ActivatedAbility.from_hand]), costs [param cost] and
## discarding this card ([method ActivatedAbility.with_discard_self_cost]),
## uses the stack and draws a card. Marked [member
## ActivatedAbility.is_cycling] for Fluctuator. APPENDED, so any printed
## battlefield ability keeps its index; a cycling land played as a land
## has the ability on its list but cannot activate it there.
func with_cycling(cost := "{2}") -> CardData:
	activated_abilities.append(ActivatedAbility.new(cost, false, [DrawEffect.new(1)],
		"Cycling %s (%s, Discard this card: Draw a card.)" % [cost, cost]) \
		.from_hand().with_discard_self_cost().as_cycling())
	return self

## Pack 10 E2: does this card print a cycling ability ([method with_cycling])?
func has_cycling() -> bool:
	for ability in activated_abilities:
		if ability.is_cycling:
			return true
	return false

## "Spend only black mana on X" (Drain Life) — the spell's X is paid in
## COLOURED mana of this Mtg.ManaColor instead of generic. 0 = the usual
## generic X. The 1997 exe charged Drain Life's X as black
## (`charge_mana(player, COLOR_BLACK, -1)`, routine 0x41E9B0). The
## ability-side twin is [member ActivatedAbility.x_color].
var x_color: int = 0

## Fluent: make this spell's X a coloured payment (see [member x_color]).
func with_colored_x(color: int) -> CardData:
	x_color = color
	return self

## The cost actually paid for a cast with [param x_value]: the printed
## cost, plus X coloured pips per printed {X} when [member x_color] is set
## (the {X} itself drops out — see [method ManaCost.plus_colored]).
func cost_for(x_value: int) -> ManaCost:
	if x_color == 0 or x_value <= 0:
		return cost
	return cost.plus_colored(x_color, x_value * maxi(cost.x_count, 1))

## Ward-style aura: enchanted permanent has protection from the colors in
## [param color_mask], and this aura is exempt from being removed by its
## OWN grant ("This effect doesn't remove this Aura"). Installs both the
## granting static and the exemption in one call.
func grants_host_protection(color_mask: int, text := "") -> CardData:
	aura_grants_protection |= color_mask
	# Protection is an ability: a CR 613 layer-6 grant at the Aura's
	# timestamp (Pack 9 F), so a Humility that entered after the Ward
	# removes it and one that entered before does not (CR 613.7).
	static_abilities.append(StaticAbility.new(
		CardData._apply_host_protection.bind(color_mask),
		text if text != "" else "Enchanted creature has protection.").changing_abilities())
	return self


## The grant is BOOKED against this Aura on the host
## ([member CardInstance.cur_aura_protection]) and merged into
## `cur_protection` by the last pass of
## [method ContinuousEffects.recalculate], which notes first what every
## OTHER source gave ([member CardInstance.cur_protection_unwarded]). The
## exemption is for THIS Aura's own grant only (CR 702.16, 704.5m): a
## Goblin Wizard's protection from white still removes a White Ward, and
## until the Mirage bug pass (0.50.11) the exemption was a colour mask
## that let the Ward survive it.
static func _apply_host_protection(game: MtgGame, source: CardInstance, mask: int) -> void:
	if source.attached_to == -1:
		return
	var host := game.find_instance(source.attached_to)
	if host != null and host.zone == Mtg.Zone.BATTLEFIELD:
		host.cur_aura_protection[source.id] = \
			int(host.cur_aura_protection.get(source.id, 0)) | mask


## The memory key of a CHOSEN-colour protection grant ("As this Aura
## enters, choose a color. Enchanted creature has protection from the
## chosen color. This effect doesn't remove this Aura." — Ward of Lights):
## the aura-vs-protection state-based action exempts THIS aura from the
## colour stored under `memory[key]` on this instance, as
## [member aura_grants_protection] does for a printed colour. "" = none.
var aura_protection_memory_key: String = ""

## Fluent: Ward of Lights' grant — enchanted permanent has protection from
## the colour (an Mtg.ManaColor mask) this Aura keeps under
## `memory[key]`, and that grant never removes this Aura (CR 702.16d).
## The CHOICE is the card's own "as it enters" ([method as_it_enters]);
## until it is made the grant is empty.
func grants_host_protection_from_chosen(key := "chosen_color", text := "") -> CardData:
	aura_protection_memory_key = key
	# Layer 6 at the Aura's timestamp, as [method grants_host_protection].
	static_abilities.append(StaticAbility.new(
		CardData._apply_chosen_host_protection.bind(key),
		text if text != "" else "Enchanted creature has protection from the chosen color.") \
		.changing_abilities())
	return self


static func _apply_chosen_host_protection(game: MtgGame, source: CardInstance, key: String) -> void:
	var mask := int(source.memory.get(key, 0))
	if mask != 0:
		_apply_host_protection(game, source, mask)


## The colours [param inst] (an Aura of this definition) grants its host
## protection from and is therefore not removed by: the printed
## [member aura_grants_protection] plus the colour it chose as it entered.
func self_protection_mask(inst: CardInstance) -> int:
	var mask := aura_grants_protection
	if aura_protection_memory_key != "" and inst != null:
		mask |= int(inst.memory.get(aura_protection_memory_key, 0))
	return mask


## Mark this aura as taking control of its host (Control Magic).
func steals_control() -> CardData:
	aura_steals = true
	return self

## Mark this aura as reanimating its graveyard target (Animate Dead).
func reanimates() -> CardData:
	aura_reanimates = true
	return self

## Add one mode to a modal spell ("Choose one —").
func mode(label: String, effects: Array) -> CardData:
	var effect_list: Array = []
	for e in effects:
		effect_list.append(e)
	modes.append({"label": label, "effects": effect_list})
	return self

## Give the AI a mode chooser for this modal card.
func with_ai_mode(picker: Callable) -> CardData:
	ai_mode_picker = picker
	return self

## Attach cost modifiers (see [member cost_modifier]).
func with_cost_modifier(spell_cb: Callable, ability_cb := Callable()) -> CardData:
	if spell_cb.is_valid():
		cost_modifier["spell"] = spell_cb
	if ability_cb.is_valid():
		cost_modifier["ability"] = ability_cb
	return self

## True when this card has "Choose one —" modes.
func is_modal() -> bool:
	return not modes.is_empty()


# --- Pack 9 E3: Licids and special actions ---
#
# THE LICIDS (Tempest block; CR 116.2c, 205.1a, 303.4, 613.1d, 613.1f,
# 704.5m): "{cost}, {T}: This creature loses this ability and becomes an
# Aura enchantment with enchant creature. Attach it to target creature.
# You may pay {end} to end this effect." [method as_licid] builds that
# ability; its effect, resolving with a legal target, hands the licid to
# [method MtgGame.become_licid_aura], which swaps the INSTANCE's
# definition for a derived Aura one (the Necromancy recipe, [method
# MtgGame.become_aura]) whose [member licid_base] remembers what to go
# back to. "Pay {end} to end this effect" is a SPECIAL ACTION ([method
# MtgGame.end_licid_effect], listed by [method MtgGame.special_actions]).
# The licid's other abilities ("Enchanted creature has haste") are
# written as ordinary Aura statics/triggers keyed to `attached_to`: on
# the creature they enchant nothing, on the Aura they work.

## The licid ability [method as_licid] built — the one the Aura loses.
var licid_ability: ActivatedAbility = null
## "You may pay {end} to end this effect": the special action's cost.
var licid_end_cost: ManaCost = null
## "You control enchanted creature" (Dominating Licid): the Aura half
## carries [member aura_steals].
var licid_steals: bool = false
## Set ONLY on the derived Aura definition [method
## MtgGame.become_licid_aura] builds: the definition the licid returns to
## when its effect ends (its printed card, or the copy it is — CR 707.2).
## null on every printed card.
var licid_base: CardData = null


## Fluent: the licid ability — "[param activation_cost], {T}: This
## creature loses this ability and becomes an Aura enchantment with
## enchant creature. Attach it to target creature. You may pay
## [param end_cost] to end this effect." [param steals] is Dominating
## Licid's "You control enchanted creature". Call it before the card's
## other activated abilities so the licid ability is index 0.
func as_licid(activation_cost: String, end_cost: String, steals := false) -> CardData:
	var effect := LicidEffect.new()
	effect.target_spec = TargetSpec.creature("target creature")
	effect.end_cost = ManaCost.parse(end_cost)
	effect.with_ai_role(&"licid", {"steals": steals, "end_cost": end_cost})
	var ability := ActivatedAbility.new(activation_cost, true, [effect],
		("%s, {T}: This creature loses this ability and becomes an Aura enchantment "
			+ "with enchant creature. Attach it to target creature. You may pay %s to "
			+ "end this effect.") % [activation_cost, end_cost])
	licid_ability = ability
	licid_end_cost = ManaCost.parse(end_cost)
	licid_steals = steals
	return activated(ability)


## The licid ability's effect. The target was re-checked by the stack
## (an illegal one counters the ability, CR 608.2b: the licid stays a
## tapped creature); a licid that left the battlefield — or left and came
## back, a new object (CR 400.7) — is not the one the ability names, and
## nothing happens. [member end_cost] is THIS ability's "You may pay {end}
## to end this effect" (rules campaign 2026-12-09): the effect it makes is
## ended by that cost, whatever the licid's text says by then (CR 116.2c).
class LicidEffect extends EffectBase:
	var end_cost: ManaCost = null

	func resolve(game: MtgGame, source: CardInstance, _controller: int,
			target: TargetRef, _x_value: int = 0) -> void:
		if target == null or target.is_player or source == null:
			return
		if int(game.cost_paid("_source_timestamp", source.layer_timestamp)) \
				!= source.layer_timestamp:
			return
		game.become_licid_aura(source, game.find_instance(target.instance_id), end_cost)

	func describe() -> String:
		return "becomes an Aura enchantment attached to target creature"


## VOLRATH'S CURSE (CR 116.2d): "That creature's controller may sacrifice
## a permanent of their choice for that player to ignore this effect until
## end of turn." A SPECIAL ACTION offered, while this Aura is attached, to
## the controller of the permanent it enchants ([method
## MtgGame.ignore_static_effect], listed by [method
## MtgGame.special_actions]); `{"desc", "filter"}` describe the sacrifice
## (filter: `func(inst: CardInstance) -> bool`, invalid = any permanent).
## The card's own statics and bans ask [method MtgGame.effect_ignored_by]
## and stand aside for that player for the rest of the turn. Empty = none.
## A non-Aura names its PAYER (Pack 10 E9 — Damping Engine's "that player",
## the one who controls more permanents than each other player):
## `payer: func(game: MtgGame, source: CardInstance) -> int`, the one seat
## the action is offered to right now, -1 for none.
var ignore_effect_sacrifice: Dictionary = {}


## Fluent: see [member ignore_effect_sacrifice]. [param payer] invalid =
## the enchanted permanent's controller (Volrath's Curse).
func ignorable_by_sacrifice(desc := "permanent", filter := Callable(),
		payer := Callable()) -> CardData:
	ignore_effect_sacrifice = {"desc": desc, "filter": filter, "payer": payer}
	return self


# ------------------------------------------------------------------ queries --

## Does the PRINTED type mask contain [param type_flag]? Rules code about
## a battlefield object asks the INSTANCE instead (its types can change).
func is_type(type_flag: int) -> bool:
	return (types & type_flag) != 0

## Printed creature-ness (see [method is_type] for the live caveat).
func is_creature() -> bool:
	return is_type(Mtg.CardType.CREATURE)

## Printed land-ness.
func is_land() -> bool:
	return is_type(Mtg.CardType.LAND)

## True when this card is an Aura — i.e. it declared what it enchants.
func is_aura() -> bool:
	return aura_target != null

## Instants and sorceries go to the graveyard on resolution; everything
## else becomes a permanent on the battlefield.
func is_permanent_type() -> bool:
	return not (is_type(Mtg.CardType.INSTANT) or is_type(Mtg.CardType.SORCERY))

## PRINTED COLOUR when it is NOT the one its mana cost implies: the three
## Legends Kobolds cost {0} and are red anyway (a colour indicator in modern
## terms, CR 105.2b). -1 = derive the colour from the cost, which is right
## for every other card in the pool.
var printed_colors: int = -1

## Fluent: give this card a printed colour its cost does not imply.
func with_colors(color_mask_value: int) -> CardData:
	printed_colors = color_mask_value
	return self

## The card's color mask: its printed colour when it has one, else the
## colours of its mana cost (CR 105.2).
func color_mask() -> int:
	return printed_colors if printed_colors >= 0 else cost.color_mask()

## THE CREATURE TYPE THIS CARD CHOSE, shown behind it as a card of its
## own (2026-09-08, `[QoL]`): the key in [member CardInstance.memory]
## under which the card keeps the creature type it picked as it came
## into play — Aswan Jaguar's roll over the opponent's deck — so the
## duel screen can draw the choice as a ghost card in the fan behind the
## creature, titled with the type (`DuelScreen._chosen_ghost`). Empty for
## every card that chooses nothing. DECLARED here rather than read off
## `memory["type"]` in general, because Phantasmal Terrain keeps a LAND
## type under that very key and must not grow a ghost for it.
## A missing memory key means not resolved yet; a present but empty value
## records that no creature type was available, shown as "No creatures".
var chosen_type_key: String = ""

## Fluent: this card keeps the creature type it chose under
## `memory[key]`, and the table shows the choice behind it.
func with_chosen_type(key: String) -> CardData:
	chosen_type_key = key
	return self

## Printed keyword check. Rules code reads CardInstance.cur_keywords.
func has_keyword(keyword: int) -> bool:
	return keywords.has(keyword)


func _to_string() -> String:
	return card_name


# --- Pack 9 E2: Spell payment (buyback, granted alternative costs, static flash) ---
#
# BUYBACK (CR 702.27a, 118.8, 601.2b/f-h): "You may pay an additional
# <cost> as you cast this spell. If you do, put this card into your hand
# as it resolves." An OPTIONAL ADDITIONAL cost, so it is a PAYMENT ROW —
# the shape [method with_alternative_cost] already gives Fireblast — and
# the caster picks it exactly as a mode: the row index travels through
# MtgGame.cast_spell's `mode`, the duel screen's row menu, SGManalink and
# the AI, and cast_spell needs no new parameter (SgDuelProjection
# overrides it). The row's payment carries `"buyback": true`; MtgGame
# remembers on the stack that it was paid and puts a RESOLVED spell into
# its owner's hand (a countered, fizzled or copied one is not).
#
# The other three E2 statics ride on [member cost_modifier] — a static a
# permanent radiates while it is on the battlefield, gated as every cost
# modifier is ([method MtgGame.cost_modifier_works]: present, not
# silenced, not a tapped artifact under the 1997 rules) and indexed with
# them, so a board that carries none pays nothing for the lookup:
#   "buyback"          — [method with_buyback_modifier] (Memory Crystal);
#   "alternative_cost" — [method with_granted_alternative_cost] (Dream
#                        Halls, Aluren), read by MtgGame.payment_rows;
#   "flash"            — [method with_granted_flash] (Rootwater Shaman),
#                        read by MtgGame.has_flash.

## Fluent: BUYBACK (CR 702.27a). [param spec] keys, all optional:
##   "mana": String — the buyback's mana ("{3}", "{2}{U}");
##   "object_costs": Array — groups from engine/additional_object_costs.gd
##     ("Buyback—Sacrifice a land": `sacrificing("a land", is_land)`,
##     "Buyback—Discard two cards": `discarding("card", Callable(), 2)`);
##   "life": int — life paid with it ("Buyback—Pay 4 life");
##   "text": String — how the row names the buyback ("Sacrifice a land");
##     default: the mana, else "pay N life".
## Appends ONE BUYBACK ROW per row the card already has — the printed
## "Pay <cost>" row it creates when there is none, a mode of a modal
## spell, an alternative-cost row — with the SAME effects, so existing
## row indices never move: a plain buyback spell is `[printed, buyback]`.
## The row's mana is the row's own plus the buyback's; the printed mana
## cost and the mana value never change (CR 118.8d, 202.3). Call it AFTER
## the spell's effects, modes and alternative costs, once.
func with_buyback(spec: Dictionary) -> CardData:
	if modes.is_empty():
		modes = [{"label": "Pay " + (cost.text if cost.text != "" else "{0}"),
			"effects": spell_effects.duplicate()}]
	var extra := ManaCost.parse(String(spec.get("mana", "")))
	var life := int(spec.get("life", 0))
	var objects: Array = spec.get("object_costs", [])
	var text := String(spec.get("text", ""))
	if text == "":
		text = extra.text if extra.text != "" else ("pay %d life" % life if life > 0 else "its cost")
	for row in modes.duplicate():
		var base: Dictionary = row.get("payment", {})
		var paid := base.duplicate()
		if not base.is_empty():
			paid["alt"] = true   # an alternative-cost row keeps replacing the mana cost
		paid["cost"] = sum_costs(base.get("cost", cost), extra)
		paid["buyback"] = true
		paid["buyback_cost"] = extra
		paid["buyback_text"] = text
		var groups: Array = base.get("object_costs", [])
		if not objects.is_empty():
			paid["object_costs"] = groups + objects
		if life > 0:
			paid["life"] = int(base.get("life", 0)) + life
		modes.append({"label": "%s with buyback (%s)" % [String(row["label"]), text],
			"effects": row["effects"], "payment": paid})
	return self


## The indices of this card's BUYBACK rows (see [method with_buyback]),
## in row order; empty for a card without buyback.
func buyback_rows() -> Array[int]:
	var out: Array[int] = []
	for i in modes.size():
		if bool(Dictionary(modes[i].get("payment", {})).get("buyback", false)):
			out.append(i)
	return out


## Does this card have buyback?
func has_buyback() -> bool:
	return not buyback_rows().is_empty()


## A COST THAT PAYS FOR BOTH [param a] and [param b]: their generic, pips
## and {X}s added up, the text concatenated. The buyback rows' mana and
## MtgGame's pricing of them use it.
static func sum_costs(a: ManaCost, b: ManaCost) -> ManaCost:
	var out := ManaCost.new()
	out.generic = a.generic + b.generic
	out.has_x = a.has_x or b.has_x
	out.x_count = a.x_count + b.x_count
	out.restricted_x_mask = a.restricted_x_mask if a.restricted_x_mask != 0 else b.restricted_x_mask
	out.restricted_x_amount = a.restricted_x_amount + b.restricted_x_amount
	out.restricted_x_additional = a.restricted_x_additional or b.restricted_x_additional
	for c in a.colored:
		out.colored[c] = int(out.colored.get(c, 0)) + int(a.colored[c])
	for c in b.colored:
		out.colored[c] = int(out.colored.get(c, 0)) + int(b.colored[c])
	out.text = a.text + b.text
	return out


## Fluent: "Buyback costs cost {2} less" (Memory Crystal) — a static
## modifier of every BUYBACK cost while this permanent is on the
## battlefield. [param cb] is
## `func(game: MtgGame, caster_pid: int, spell: CardData, modifier: CardInstance) -> int`,
## the GENERIC mana it adds to the buyback (negative reduces it). MtgGame
## sums them over the board and applies the total to the buyback's own
## generic part only: never below zero, never into its coloured pips or
## the rest of the spell's cost, never to a non-mana buyback (CR 601.2f;
## the Memory Crystal rulings).
func with_buyback_modifier(cb: Callable) -> CardData:
	cost_modifier["buyback"] = cb
	return self


## Fluent: an ALTERNATIVE COST this permanent GRANTS to spells (CR 118.9):
## "Rather than pay the mana cost for a spell, its controller may discard
## a card that shares a color with that spell" (Dream Halls), "Any player
## may cast creature spells with mana value 3 or less without paying
## their mana costs and as though they had flash" (Aluren). [param cb] is
## `func(game: MtgGame, caster_pid: int, spell: CardInstance, modifier: CardInstance) -> Array`,
## asked for each spell being cast (in hand, or wherever it is cast
## from), returning the rows it offers — usually none or one:
##   {"label": String, "mana": String (default none),
##    "object_costs": Array (engine/additional_object_costs.gd groups; a
##      group's `source_filter(game, card, spell)` sees the spell, and the
##      spell itself is never a card it may discard),
##    "life": int, "flash": bool — the spell may be cast as though it had
##      flash THROUGH THIS ROW ONLY (Aluren: "You can't choose to cast a
##      creature as though it had flash via Aluren and still pay the mana
##      cost")}.
## MtgGame.payment_rows adds one granted row per printed row that is not
## itself an alternative cost (CR 118.9a), keeping that row's buyback.
func with_granted_alternative_cost(cb: Callable) -> CardData:
	cost_modifier["alternative_cost"] = cb
	return self


## Fluent: a STATIC FLASH PERMISSION this permanent grants (CR 702.8a,
## 601.3): "You may cast Aura spells with enchant creature as though they
## had flash" (Rootwater Shaman). [param cb] is
## `func(game: MtgGame, caster_pid: int, spell: CardInstance, modifier: CardInstance) -> bool`
## — TRUE when [param caster_pid] may cast that spell any time they could
## cast an instant. "You may" is the card's own test (`caster_pid ==
## modifier.controller_id`). Read by MtgGame.has_flash.
func with_granted_flash(cb: Callable) -> CardData:
	cost_modifier["flash"] = cb
	return self


# --- Pack 9 E7: Cost and target vocabulary ---

## Fluent: an ACTIVATED-ABILITY cost reduction that sees the ability and
## keeps a FLOOR under its mana — "Activated abilities of creatures cost
## {1} less to activate. This effect can't reduce the mana in that cost to
## less than one mana" (Heartstone; CR 601.2f, 602.2b). [param amount]
## generic mana off every ability [param applies] accepts —
## `func(game: MtgGame, activator_pid: int, source: CardInstance,
## ability: ActivatedAbility, modifier: CardInstance) -> bool`, invalid =
## every ability — but never below [param min_mana] mana in total (X and
## every other modifier counted). Stored as `cost_modifier["ability_floored"]`
## and applied by MtgGame.ability_floored_reduction, last, inside
## MtgGame.ability_payment; gated like every cost modifier.
func with_ability_cost_reduction(amount: int, applies := Callable(), min_mana := 1) -> CardData:
	cost_modifier["ability_floored"] = {"amount": maxi(0, amount), "applies": applies,
		"min_mana": maxi(0, min_mana)}
	return self


# --- Pack 9 E5/E6: Layers (graveyard-top copy) and Stack (can't be countered) ---

## E5 — "As long as the top card of your graveyard is a creature card, this
## creature has the full text of that card and has the text '[extra]'"
## (Volrath's Shapeshifter; CR 613.2 layer 1, 707.2). The extra ability,
## also printed on the card itself ([method with_graveyard_top_copy]).
## Read by ContinuousEffects._graveyard_top_copies every recalculation.
var graveyard_top_copy: ActivatedAbility = null

## E5 — on a DERIVED definition only ([method graveyard_top_copy_of]): the
## printed definition it was derived from, the graveyard card whose text it
## carries, and the id of the permanent that derived it. A copy of the
## derived body made by another permanent (a Clone) carries these too, and
## the holder id is what tells the two apart. -1/null on every card.
var graveyard_top_base: CardData = null
var graveyard_top_source: CardData = null
var graveyard_top_holder: int = -1

## E6 — "This spell can't be countered." (Scragnoth; CR 101.2, 701.5):
## MtgGame.counter_spell — and so every counterspell, the "unless its
## controller pays" kind included — leaves such a spell on the stack.
## Exiling it from the stack is not countering it (Ertai's Meddling).
var cant_be_countered: bool = false


## Fluent (E5): Volrath's Shapeshifter's text-copying ability, with
## [param extra] the ability it adds ("{2}: Discard a card."), which this
## card also prints — so it is appended to [member activated_abilities].
func with_graveyard_top_copy(extra: ActivatedAbility) -> CardData:
	graveyard_top_copy = extra
	activated_abilities.append(extra)
	return self


## E5: the definition a permanent printing [method with_graveyard_top_copy]
## has while [param top] (a creature card's definition) is the top card of
## its controller's graveyard: that card's full text — name, mana cost,
## colour, types, every ability, power and toughness — plus this card's
## extra ability, derived for permanent [param holder_id]. Built per change
## and never cached statically (CONTRIBUTING.md: no static CardData).
func graveyard_top_copy_of(top: CardData, holder_id: int) -> CardData:
	var out := top.shallow_copy()
	var abilities: Array[ActivatedAbility] = []
	abilities.append_array(top.activated_abilities)
	abilities.append(graveyard_top_copy)
	out.activated_abilities = abilities
	out.oracle_text = "%s\n%s" % [top.oracle_text, graveyard_top_copy.text] \
		if top.oracle_text != "" else graveyard_top_copy.text
	out.graveyard_top_base = self
	out.graveyard_top_source = top
	out.graveyard_top_holder = holder_id
	return out


## Fluent (E6): "This spell can't be countered." — see [member cant_be_countered].
func with_cant_be_countered() -> CardData:
	cant_be_countered = true
	return self


# --- Campaign fix-ai-c: the price of being in combat ---
## THE COMBAT PRICE (whole-game campaign, 2026-10-07): what this creature
## costs its own controller for attacking or blocking at all, declared for
## the AI's combat readings — `{"sacrifice": true, "life": 5}` for Time
## Elemental ("When this creature attacks or blocks, at end of combat,
## sacrifice it and it deals 5 damage to you"). The card's own triggers do
## the charging; nothing in the rules engine reads this. Empty for every
## other card. Read by AiPlayer's block declaration.
var combat_price: Dictionary = {}


## Fluent: see [member combat_price].
func with_combat_price(sacrifice: bool, life: int) -> CardData:
	combat_price = {"sacrifice": sacrifice, "life": life}
	return self
# --- end Campaign fix-ai-c ---


# --- Campaign fix-ai-b: the script's own set ---
## THE FOLDER THE IMPLEMENTATION SHIPS IN (whole-game campaign 2026-10-07,
## w3-3) — "ice" for res://cards/sets/ice/necropotence.gd whichever pack
## provides the card. [member set_code] is the DISPLAYED set: a reprint pack
## loads that same script under its own code (Fifth Edition's Necropotence
## is "5ed"), so a policy written for the script's own rules — the Ice Age
## and Fallen Empires AI modules — asks this, never [member set_code].
## Filled in by the CardRegistry loader; equal to [member set_code] for a
## card loaded from its own folder.
var script_set: String = ""
# --- end Campaign fix-ai-b ---
