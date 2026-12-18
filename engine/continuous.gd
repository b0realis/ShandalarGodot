class_name ContinuousEffects
extends RefCounted
## The continuous-effects pipeline: computes every permanent's CURRENT
## characteristics from its printed values plus all active modifiers.
##
## Three modifier sources exist:
## 1. Static abilities of battlefield permanents (incl. auras) — re-applied
##    from scratch every pass.
## 1b. FLOATING statics ([method add_floating_static]) — the same abilities,
##    kept running after their source has left the battlefield because the
##    card says so ("this effect continues until end of turn", Titania's
##    Song). Same layers, same callbacks, a duration instead of a source.
## 2. Floating until-end-of-turn effects (Giant Growth) — registered by
##    resolving effects via [method add_until_eot_pump], expired by the
##    cleanup step via [method expire_until_eot], and dropped early by
##    [method forget_instance] when their object leaves the battlefield
##    (CR 400.7 — what comes back is a new object).
##
## The pipeline ([method recalculate]) is intentionally "recompute the
## world": reset every permanent to printed values, then apply everything in
## CR 613 LAYER order, timestamps deciding within a layer:
## [codeblock]
##   graveyard-top copies         layer 1             (Volrath's Shapeshifter)
##   reset to printed             (and CR 613 layer 3 text changes)
##   animations                   layer 4, floating   (Mishra's Factory)
##   type-changing statics        layer 4             (Blood Moon, Kormus Bell,
##                                                     Titania's Song)
##   floating statics             the same layers     (Titania's Song, once gone)
##   type changes that SET types  layer 4, by stamp   (Opal Caryatid, Soul
##                                                     Sculptor — Pack 10)
##   card-type readers            layer 4 (dependency) (Opalescence)
##   colour changes               layer 5             (Touch of Darkness,
##                                                     Kormus Bell's black)
##   "loses all abilities"        layer 6 (dependency) (Titania's Song, Humility)
##   base-P/T sets, BY TIMESTAMP  layer 7a/7b         (Nightmare, Humility's
##                                                     1/1, Island of Wak-Wak,
##                                                     an animation's 2/2)
##   LAYER 6, WHOLE, BY TIMESTAMP (Flight, Jump, Radjan Spirit, Hammerheim,
##                                 Humility's strip, Life Matrix, protection)
##   P/T definitions that count   layer 7a after 6    (Dauthi Warlord)
##   an ability
##   counters                     layer 7d            (any "+A/+B" kind)
##   the remaining statics        layer 7c and misc.  (Crusade, Bad Moon)
##   floating pumps               layer 7c, floating  (Giant Growth)
##   block restrictions, damage immunities
##   combat-damage shields
##   P/T switches                 layer 7e            (Transmutation)
##   the statics that READ a P/T  CR 613.8            (Meekstone, Orgg)
## [/codeblock]
## Recomputing from scratch after every change is exactly how XMage/mage-go
## stay correct, and at duel scale (tens of permanents) the cost is
## irrelevant — see docs/audit-2026-09.md for the measurements that decided
## which parts of it to make cheaper.
##
## TIMESTAMPS AND DEPENDENCY. Layer 6 applies in TIMESTAMP order (CR 613.7,
## [member _timestamp], [method _layer_six]), so a Jump cast after a Radjan
## Spirit puts the wings back — and since 2026-09-11 that is the WHOLE
## layer, printed statics included: a static flagged
## [member StaticAbility.changes_abilities] carries its source's
## [member CardInstance.layer_timestamp] (CR 613.7b) into the same sorted
## pass, so a Flight cast after the Spirit wins and a Gravity Sphere that
## enters after the Flight takes the flying away again. The pass moved with
## it, ahead of every layer-7 pass, which is where CR 613.1 prints layer 6
## and is what lets a rules-modifying static that READS an ability (Moat)
## see the abilities every layer settled.
##
## DEPENDENCY (CR 613.8, campaign 2026-12-10). Within a layer, an effect
## that depends on another applies after it whatever the timestamps say, a
## loop is broken by timestamp, and the question is asked again after each
## application — [LayerDependency] is that order, for every pass below that
## has a reader among its effects (the common board has none and pays
## nothing). WHETHER one depends on another is asked of the board where it
## can be: the land-type retypers try the other effect in place and compare
## the lands the reader reads ([method _land_type_depends]) — a Mishra's
## Factory under a Blood Moon and a Conversion is a Plains whichever entered
## first, while a Blanket of Night, which only ADDS a Swamp, leaves
## Conversion's Mountains as they were and timestamps decide; the silencers
## try each other the same way ([method _silencer_depends]). The other
## passes compare what their statics DECLARE they read and write ([member
## StaticAbility.dependency_reads]): a card-type reader (Opalescence) waits
## for every layer-4 writer that does not say it leaves card types alone, a
## writer that animates by a type (Kormus Bell's Swamps) waits for every
## effect that may change that type (campaign 2026-12-18), and among the
## layer-6 readers Escaped Shapeshifter's flying goes before Chaosphere's
## "creatures without flying". Layer 3's text changes of one
## object are ordered the same way ([method CardInstance._apply_text_changes]).
##
## ONE EFFECT, SEVERAL LAYERS (CR 613.6, Pack 10). A source that loses its
## abilities in layer 6 contributes nothing in the later layers — except the
## later halves of an effect that already STARTED: a keyed static half
## ([method StaticAbility.part_of]) that ran in layer 4 or as a silencer
## keeps its 6/7b/7c halves. Humility made a creature by Opalescence humbles
## itself and still sets every creature 1/1 ([member _started]); a half that
## decides whom it affects in its first layer names them there
## ([method lock_in]), and its later halves reach the same set.
##
## "LOSES ALL ABILITIES" IS LAYER 6, AND ONLY LAYER 6 (the owner's ruling of
## 2026-11-10, CR 613.1 / 613.6 — the gap review's r2-1). The layer-4 and
## layer-5 effects of the permanents a silencer reaches have applied before
## it: a Kormus Bell under Titania's Song still makes the Swamps 1/1 black
## creatures, a Darkest Hour humbled by Humility still paints every creature
## black. What the removal stops is the victim's layer-6 and layer-7 effects
## (a lord's islandwalk and its +1/+1) — unless they are later halves of an
## effect that started earlier. The 2026-09 audit's contrary ruling (its row
## 33) is lifted.

## How long a floating effect lasts (CR 611.2b — a one-shot effect that
## creates a continuous effect states its own duration).
##
## [constant Duration.END_OF_TURN] and [constant Duration.END_OF_COMBAT]
## are the pair this pipeline has always had; the latter still rides on
## each entry's `until_combat` flag, which is what
## [method expire_end_of_combat] reads. The two below it are the durations
## the 1997 pool actually asks for and this pipeline used to approximate
## with end-of-turn:
##
## - [constant Duration.UNTIL_UPKEEP_OF] — "until your next upkeep"
##   (Xenic Poltergeist, Erhnam Djinn). Ends at the BEGINNING of that
##   player's upkeep step, before its triggers are put on the stack, so a
##   creature that stops being animated cannot also trigger off the upkeep.
## - [constant Duration.INDEFINITE] — no duration at all. Brine Hag's
##   reminder text says it outright: *"(This effect lasts indefinitely.)"*
##   Only the object leaving the battlefield ends it
##   ([method forget_instance], CR 400.7).
## - [constant Duration.UNTIL_END_OF_UPKEEP_OF] — "until the end of your
##   next upkeep" (Halfdane). Ends as that player's NEXT upkeep step ends
##   ([method expire_end_of_upkeep_of], called by MtgGame on leaving the
##   step) — "next" meaning an upkeep that BEGAN after the effect did, so
##   an effect created during your upkeep of turn N lasts through your
##   upkeep of turn N+2. The entry stamps the turn it was created on
##   (`lasts_turn`) to tell the two apart.
##
## - [constant Duration.UNTIL_EVENT] (Pack 10 E3) — "until a player casts a
##   creature spell" (Soul Sculptor). Ends AS a game event happens: the
##   entry carries `ends_on` ({event_type, predicate}, see
##   [method until_spell_cast]) and [method expire_on_event], called by
##   [method MtgGame.dispatch_event] before anything hears the event, drops
##   it (CR 611.2b; a spell "is cast" at CR 601.2i, before it resolves).
##   `ends_on` may ride on an entry with another duration too ("until end
##   of turn or until ...") — whichever comes first ends it.
##
## An entry carries `lasts` (one of these) and, for the two upkeep
## durations, `lasts_pid` (plus `lasts_turn` for the second). Absent, all
## default to END_OF_TURN, which is why every existing caller keeps
## working untouched.
enum Duration { END_OF_TURN, END_OF_COMBAT, UNTIL_UPKEEP_OF, INDEFINITE,
	UNTIL_END_OF_UPKEEP_OF, UNTIL_UNTAP_OF, UNTIL_EVENT }

## THE LAYER-6 CLOCK (CR 613.7). Every effect that GRANTS or REMOVES an
## ability is stamped with the moment it was created, and
## [method recalculate] applies them in that order rather than "every grant,
## then every loss". Radjan Spirit grounding a Serra Angel and a Jump cast
## afterwards is the pool's own pair: under CR 613 the later effect wins,
## and it is the Jump.
##
## A plain counter is enough because nothing here compares a floating
## effect's timestamp with a PERMANENT's (CR 613.7c) — a static's layer-6
## grant still applies from its own sub-pass, which is earlier than every
## floating effect. See the note in [method recalculate].
var _timestamp := 0

## Active until-end-of-turn pumps:
## {instance_id, power, toughness, keywords: Array[int], ts: int}
var _floating: Array[Dictionary] = []

## Active ANIMATIONS (Mishra's Factory): the object gains types/subtypes
## and its base P/T is SET before pumps apply. Most last until end of
## turn; `until_combat` entries (Jade Statue) expire when the combat
## phase ends instead (CR 700.5).
## {instance_id, add_types: int, set_power, set_toughness, add_subtypes,
##  until_combat: bool}
var _animations: Array[Dictionary] = []

## Active "has base power/toughness N until end of turn" effects (Island
## of Wak-Wak, Singing Tree, Sorceress Queen), as
## {instance_id, set_power: bool, power: int, set_toughness: bool,
##  toughness: int, until_combat: bool}. Applied in CR 613 layer 7b —
## right after animations and before counters and pumps, so a later Giant
## Growth still adds on top.
var _base_pt: Array[Dictionary] = []

## Active until-end-of-turn LANDWALK grants (Scarwood Hag, Wormwood
## Treefolk, War Barge), as {instance_id, types: Array, until_combat, ts}.
## Applied with the other keyword grants, in timestamp order against the
## ability losses (CR 613.7).
var _landwalk_grants: Array[Dictionary] = []

## Active until-end-of-turn RAMPAGE grants (Rapid Fire), as
## {instance_id, amount: int, until_combat}. Applied with the other keyword
## grants; the LARGEST grant wins rather than stacking, because rampage is
## a parameterized keyword and CR 702.23b counts each instance separately —
## nothing in this pool ever grants two, so taking the maximum keeps the
## single case exact without pretending to handle a stack.
var _rampage_grants: Array[Dictionary] = []

## Active "loses <ability> until end of turn" effects (Hammerheim strips
## landwalk, Urborg strips first strike, Wall of Wonder drops its own
## defender), as {instance_id, keywords: Array[int], landwalk: bool,
## landwalk_types: Array[String], until_combat: bool} — `landwalk` is
## Hammerheim's "all landwalk abilities", `landwalk_types` Urborg's
## "swampwalk" / Scarwood Hag's "forestwalk", one type each and no other.
## Applied in TIMESTAMP order against the grants (CR 613.7,
## [member _timestamp]): a loss removes a keyword granted before it and is
## undone by a grant made after it — Radjan Spirit then Jump leaves the
## Angel flying, Jump then Radjan Spirit grounds it.
var _losses: Array[Dictionary] = []

## Active until-end-of-turn DAMAGE IMMUNITIES ("if a spell or ability that
## targets that creature would cause a source to deal damage to it this
## turn, prevent that damage" — Silhouette), as {instance_id, desc, filter,
## until_combat}. Applied into the same CardInstance.cur_damage_immunity
## list the statics write.
var _damage_immunities: Array[Dictionary] = []

## Active until-end-of-turn PROTECTION grants ("gains protection from
## white until end of turn" — Goblin Wizard), as {instance_id,
## colors: int, until_combat: bool}. Applied in layer 6 with the keyword
## grants; the durationless kind rides on CardInstance.added_protection.
var _protection_grants: Array[Dictionary] = []

## Active GRANTED ACTIVATED ABILITIES ("that creature gains 'Remove a
## matrix counter from this creature: Regenerate this creature'" — Life
## Matrix), as {instance_id, ability: ActivatedAbility, until_combat,
## lasts, lasts_pid}. Applied in CR 613 layer 6 with the keyword grants.
##
## This is the list a durationless grant needs: CR 611.2b says an effect
## that names no duration lasts INDEFINITELY, so a granted ability must
## outlive the permanent that granted it. A static of the granting source
## cannot do that — it is re-derived every recalculation and vanishes with
## its source — which is why Life Matrix wanted a registry rather than a
## static.
var _ability_grants: Array[Dictionary] = []

## Active FLOATING STATICS — a static ability that outlives the permanent
## that printed it, as {instance_id: -1, source: CardInstance,
## ability: StaticAbility, until_combat, lasts, lasts_pid}.
##
## Titania's Song is the pool's example: *"If this enchantment leaves the
## battlefield, this effect continues until end of turn."* That rider is an
## exception to CR 611.3b (a static's effect applies while its source is on
## the battlefield) and to nothing else — CR 611.3a still holds, so the
## effect is NOT locked in to the objects it was affecting and keeps
## applying to whatever its text indicates, including an artifact that
## arrives after the Song has gone.
##
## Which is why this list holds the ABILITY rather than its results: the
## same `apply` callback, run in the same five sub-passes of
## [method recalculate] and in the same layer order as if the source were
## still on the table, with only the source's presence lifted. `source` is
## the departed permanent, passed to the callback exactly as a live one
## would be (a static that reads its own source can therefore still read
## last known information, CR 608.2h).
##
## `instance_id` is -1 on purpose: [method forget_instance] keys on it, and
## an effect that is meant to outlive its source must not be dropped when
## that source leaves. Duration is the only thing that ends one.
var _floating_statics: Array[Dictionary] = []


## Pack 10 E3 — active TYPE CHANGES that SET a card type (CR 205.1a): "it
## becomes a 2/2 Soldier creature" (the Opal, Veiled, Hidden and Lurking
## enchantments — no longer an enchantment), "this permanent becomes an
## enchantment" (Opal Acrolith, Hidden Stag, Soul Sculptor — no longer a
## creature), as {instance_id, set_types: int, set_subtypes: Array[String],
## retain_types: bool, until_combat, lasts, lasts_pid, ts[, ends_on]}.
## [member _animations] only ever ADD a type; these replace. Applied in layer
## 4 on ONE timestamp clock with the type-changing statics and the
## animations' type half ([method _layer_four_writers]); the statics that
## READ a card type (Opalescence) apply after all of them (CR 613.8a). See
## [method add_type_change].
var _type_changes: Array[Dictionary] = []

## Pack 10 E3 — how many entries were registered with an `ends_on` event
## ([constant Duration.UNTIL_EVENT]) since [method expire_on_event] last
## found none left. 0 lets that method, which runs on EVERY event the game
## dispatches, return at once on the common board. Journaled with the lists.
var _event_watch := 0

## Pack 10 E3 — CR 613.6, DERIVED (rebuilt by every [method recalculate],
## never journaled): source instance id → {part key: {instance id: true}}
## for each keyed static half ([member StaticAbility.part_key]) that has RUN
## this recalculation in layer 4 or as a silencer — the inner set the
## objects that half applied to ([method lock_in]; empty when the half
## names none). A silenced source's other halves with a started key still
## apply in the later layers.
var _started: Dictionary = {}

## Gap review 2026-11-10 (r2-8) — the cards that carry a characteristic
## definition ([member CardData.characteristic_definition], CR 604.3), which
## the off-battlefield pass of [method recalculate] walks instead of every
## card in the game: see [method _definition_index]. A CACHE, not game state
## — it checks its own key on every use — so it lives in this object's
## METADATA ([constant _DEFINITION_INDEX]), outside its script variables:
## [GameSnapshot], the search journal and the audits that fingerprint every
## script variable leave it alone, and a probe or a rewind that changes the
## game's cards changes the key it is checked against.
const _DEFINITION_INDEX := &"definition_index"


## Active until-end-of-turn / until-end-of-combat KEYWORD GRANTS ("gains
## banding until end of combat" — Battering Ram), as {instance_id,
## keywords: Array[int], until_combat: bool, ts: int}. Applied in CR 613
## layer 6 in TIMESTAMP order against the losses — see [member _losses].
var _keyword_grants: Array[Dictionary] = []

## Active until-end-of-turn COMBAT-damage preventions (Lady Evangela,
## Horn of Deafening, Subdue), as {instance_id, dealt: bool, taken: bool,
## until_combat: bool}. Applied as instance flags that MtgGame.deal_damage
## honours for combat damage only.
var _combat_prevention: Array[Dictionary] = []

## Active "becomes <colour> until end of turn" effects (Dwarven Song,
## Heaven's Gate, Sea Kings' Blessing, Sylvan Paradise, Touch of Darkness),
## as {instance_id, colors: int, until_combat: bool}. CR 613 layer 5, which
## nothing else in this pipeline depends on, so they apply in creation
## order right after the statics — the last one cast wins.
var _color_changes: Array[Dictionary] = []

## Active "switch power and toughness until end of turn" effects
## (Transmutation), as {instance_id, until_combat: bool}. Applied LAST —
## CR 613.4e puts P/T switching in the final sublayer, after every other
## power/toughness change. Two switches on the same creature cancel out,
## which falls out of applying them in order.
var _switches: Array[Dictionary] = []

## DERIVED, rebuilt at the top of every [method recalculate]: the spells on
## the stack carrying statics that function there
## ([member CardData.stack_static_abilities], CR 611.3 — Torrent of Lava).
## Read by [method _floating_statics_pass], [method _layer_five],
## [method _layer_six] and [method _silence_pass]; never journaled.
var _stack_sources: Array[CardInstance] = []

## Did the LAST recalculation paint any card outside the battlefield
## ([member MtgPlayer.offzone_color], Celestial Dawn)? When neither it nor
## the current one does, [method _offzone_colors] touches nothing, so the
## common board pays one test. Deliberately NOT journaled with the
## floating lists: after a search unmakes a Celestial Dawn's arrival the
## flag must still say "painted" so the next recalculation restores the
## printed colours (the journal does not keep `cur_*`).
var _offzone_painted: bool = false

## THE game's one FLANKING trigger (CR 702.25a, [Flanking]): the last pass
## of [method recalculate] appends it once per flanking instance to the
## permanent's live trigger list. A DEFINITION, built once and never
## written — shared so the live lists stay identical across
## recalculations (the rewinds compare them by identity).
var flanking_trigger: TriggeredAbility = Flanking.trigger()


## Register "+P/+T (and keywords) until end of turn" on an instance.
## [param until_end_of_combat]: expire when the combat phase ends instead
## (Murk Dwellers' "until end of combat").
## THE SEARCH JOURNAL, or null. [method MtgGame.make_mark] hands it over and
## [method MtgGame.end_search] takes it back. Card scripts append to the
## floating lists through `game.continuous.add_*` DIRECTLY — this object
## is the helper surface for them — so the "record the old list" call has
## to live here rather than in MtgGame. One null test per add.
var journal: UndoLog = null


## Note [param list_name]'s current contents before an add disturbs it.
func _rec(list_name: StringName) -> void:
	if journal != null:
		journal.record(self, list_name, get(list_name))


## CR 702.26e — "if a continuous effect generated by the resolution of a
## spell or ability modifies the characteristics or changes the controller
## of any objects, a phased-out permanent won't be included in the set of
## affected objects". Every instance-keyed adder below ([code]add_until_eot_*[/code],
## [method add_granted_activated_ability]) asks this first and registers
## NOTHING for an instance that is phased out right now — so a card need not
## guard it. An effect registered BEFORE the instance phased out still
## applies once it is back (the same object; it expires as usual).
## [method add_floating_static] is not guarded: its bound id is the LIFETIME
## anchor of the effect ("until this creature leaves" — Gaea's Liege), not
## necessarily what it affects; its callback asks [method MtgGame.is_present]
## of whatever it writes to.
## MtgGame hands this in (`func(instance_id: int) -> bool`, true while that
## instance is phased out); unset, nothing is excluded.
var phased_out_check: Callable = Callable()


func _phased(instance_id: int) -> bool:
	return phased_out_check.is_valid() and bool(phased_out_check.call(instance_id))


## WHICH CARD MADE A FLOATING EFFECT (campaign 2026-12-15, `Show invisible
## effects`): the name of the card whose spell or ability is resolving now,
## "" for none — and "" for a face-down source, whose name the table may not
## say. MtgGame hands this in (`func() -> String`,
## [method MtgGame.floating_effect_source]); the adders the effect cards
## read ([EffectNotes]: pumps, keyword, landwalk, protection and rampage
## grants) stamp it on their row as `src`. A name only: public, journaled
## with the row it rides on, read by no rule and by no computer player.
var source_check: Callable = Callable()


func _src() -> String:
	return String(source_check.call()) if source_check.is_valid() else ""


## The next layer-6 timestamp (CR 613.7). Monotonic for the life of the
## game, so two entries can never tie and the sort needs no tie-break.
func _stamp() -> int:
	_rec(&"_timestamp")
	_timestamp += 1
	return _timestamp


## The next timestamp, for a caller outside this object: MtgGame stamps
## every permanent as it enters the battlefield (CR 613.7b,
## [member CardInstance.layer_timestamp]) so that a static's layer-6 effect
## and a floating one can be compared on the same clock.
func next_timestamp() -> int:
	return _stamp()


## Note EVERY floating list — for the passes that may touch any of them
## ([method forget_instance], the expiries).
func record_all() -> void:
	if journal == null:
		return
	for list_name in LIST_NAMES:
		journal.record(self, list_name, get(list_name))


func add_until_eot_pump(instance_id: int, power: int, toughness: int,
		keywords: Array[int] = [], until_end_of_combat := false,
		lasts := Duration.END_OF_TURN) -> void:
	if _phased(instance_id): return   # CR 702.26e
	_rec(&"_floating")
	_floating.append({
		"instance_id": instance_id, "src": _src(),
		"power": power, "toughness": toughness,
		"keywords": keywords.duplicate(),
		"until_combat": until_end_of_combat,
		"lasts": lasts,
		"ts": _stamp(),
	})


## Register "becomes an X/Y [types] until end of turn" on an instance
## (CR 613 layers 4 and 7b, hoisted into this simplified pipeline).
## [param until_end_of_combat]: expire when the combat phase ends instead
## of at cleanup (Jade Statue's "until end of combat").
## [param lasts] / [param lasts_pid]: a longer duration than end of turn —
## Xenic Poltergeist's "until your next upkeep" (see [enum Duration]).
func add_until_eot_animation(instance_id: int, add_types: int,
		set_power: int, set_toughness: int, add_subtypes: Array = [],
		until_end_of_combat := false, lasts := Duration.END_OF_TURN,
		lasts_pid := -1) -> void:
	if _phased(instance_id): return   # CR 702.26e
	_rec(&"_animations")
	_animations.append({
		"instance_id": instance_id, "add_types": add_types,
		"set_power": set_power, "set_toughness": set_toughness,
		"add_subtypes": add_subtypes.duplicate(),
		"until_combat": until_end_of_combat,
		"lasts": lasts, "lasts_pid": lasts_pid,
		# Pack 9 E5: the P/T half is a layer-7b effect ordered by this
		# timestamp against the static setters (Humility) — CR 613.7.
		"ts": _stamp(),
	})


## Register "has base power/toughness N until end of turn". Pass -1 for a
## half you do not want to change (Island of Wak-Wak sets power only) —
## unless [param exact] is true, in which case BOTH halves are set even
## when negative: Halfdane copying a Wall of Wood that a Weakness left at
## -2/2 becomes -2/2 itself (a negative power is a value like any other,
## CR 107.1b).
## [param lasts] / [param lasts_pid]: a longer duration than end of turn —
## Brine Hag's indefinite 0/2 curse (see [enum Duration]); [param
## lasts_turn] is the turn the effect is created on, which
## UNTIL_END_OF_UPKEEP_OF needs (Halfdane's borrowed body). [param ends_on]
## (Pack 10 E3): an event that ends it, see [constant Duration.UNTIL_EVENT].
## [param toughness_exact]: the toughness is set even when negative and the
## power is left alone (Sentinel's "base toughness becomes 1 plus the power
## of ..." facing a creature with power -2).
func add_until_eot_base_pt(instance_id: int, power: int, toughness: int,
		until_end_of_combat := false, lasts := Duration.END_OF_TURN,
		lasts_pid := -1, lasts_turn := -1, exact := false,
		ends_on: Dictionary = {}, toughness_exact := false) -> void:
	if _phased(instance_id): return   # CR 702.26e
	_rec(&"_base_pt")
	_base_pt.append(_ending_on({
		"instance_id": instance_id,
		"set_power": (power >= 0 or exact) and not toughness_exact, "power": power,
		"set_toughness": toughness >= 0 or exact or toughness_exact, "toughness": toughness,
		"until_combat": until_end_of_combat,
		"lasts": lasts, "lasts_pid": lasts_pid, "lasts_turn": lasts_turn,
		"ts": _stamp(),   # Pack 9 E5: layer 7b in timestamp order (CR 613.7)
	}, ends_on))


## Register "gains <type>walk until end of turn" on an instance.
## [param lasts] / [param lasts_pid]: a longer duration than end of turn —
## Erhnam Djinn's "until your next upkeep" (see [enum Duration]).
func add_until_eot_landwalk(instance_id: int, types: Array,
		until_end_of_combat := false, lasts := Duration.END_OF_TURN,
		lasts_pid := -1) -> void:
	if _phased(instance_id): return   # CR 702.26e
	_rec(&"_landwalk_grants")
	_landwalk_grants.append({
		"instance_id": instance_id, "src": _src(), "types": types.duplicate(),
		"until_combat": until_end_of_combat,
		"lasts": lasts, "lasts_pid": lasts_pid,
		"ts": _stamp(),
	})


## Register "gains rampage N until end of turn" on an instance (Rapid Fire).
func add_until_eot_rampage(instance_id: int, amount: int,
		until_end_of_combat := false) -> void:
	if _phased(instance_id): return   # CR 702.26e
	_rec(&"_rampage_grants")
	_rampage_grants.append({
		"instance_id": instance_id, "src": _src(), "amount": amount,
		"until_combat": until_end_of_combat,
		"ts": _stamp(),   # Pack 9 E5: layer 6 in timestamp order (CR 613.7)
	})


## Register "prevent all damage that <filter> would deal to this creature
## this turn". [param filter] is func(game: MtgGame, source: CardInstance)
## -> bool — the same shape CardInstance.cur_damage_immunity takes.
func add_until_eot_damage_immunity(instance_id: int, desc: String,
		filter: Callable, until_end_of_combat := false) -> void:
	if _phased(instance_id): return   # CR 702.26e
	_rec(&"_damage_immunities")
	_damage_immunities.append({
		"instance_id": instance_id, "desc": desc, "filter": filter,
		"until_combat": until_end_of_combat,
	})


## Register "gains protection from [param colors] until end of turn".
func add_until_eot_protection(instance_id: int, colors: int,
		until_end_of_combat := false) -> void:
	if _phased(instance_id): return   # CR 702.26e
	_rec(&"_protection_grants")
	_protection_grants.append({
		"instance_id": instance_id, "src": _src(), "colors": colors,
		"until_combat": until_end_of_combat,
		"ts": _stamp(),   # Pack 9 E5: layer 6 in timestamp order (CR 613.7)
	})


## Register "gains [param keywords] until end of turn (or end of combat)"
## on an instance. See [member _keyword_grants].
func add_until_eot_keywords(instance_id: int, keywords: Array,
		until_end_of_combat := false) -> void:
	if _phased(instance_id): return   # CR 702.26e
	var list: Array[int] = []
	for k in keywords:
		list.append(int(k))
	_rec(&"_keyword_grants")
	_keyword_grants.append({
		"instance_id": instance_id, "src": _src(), "keywords": list,
		"until_combat": until_end_of_combat,
		"ts": _stamp(),
	})


## Register [param ability] as a FLOATING static — one that goes on
## applying after [param source] has left the battlefield (Titania's Song).
## See [member _floating_statics]. [param lasts] defaults to END_OF_TURN,
## which is the duration the pool's only user prints. [param ends_on]
## (Pack 10 E3): an event that ends it — Soul Sculptor's "loses all
## abilities until a player casts a creature spell", see
## [constant Duration.UNTIL_EVENT].
##
## [param ts] (gap review 2026-11-10, r2-2): the timestamp the effect
## carries. Omitted, it is stamped now — an effect a spell or ability creates
## as it resolves is that new. An effect that CONTINUES a static ability
## after its source left ("this effect continues until end of turn",
## Titania's Song) keeps the timestamp it already had, its source's
## [member CardInstance.layer_timestamp] (CR 613.7a): a Humility that
## arrived after the Song is still the newer effect, and a Jump cast after
## the Song still beats the Song's removal once the Song is gone.
func add_floating_static(source: CardInstance, ability: StaticAbility,
		lasts := Duration.END_OF_TURN, lasts_pid := -1,
		until_end_of_combat := false, bound_instance_id := -1,
		ends_on: Dictionary = {}, ts := -1) -> void:
	_rec(&"_floating_statics")
	_floating_statics.append(_ending_on({
		"instance_id": bound_instance_id, "source": source, "ability": ability,
		"until_combat": until_end_of_combat,
		"lasts": lasts, "lasts_pid": lasts_pid,
		"ts": ts if ts >= 0 else _stamp(),
	}, ends_on))


# ------------------------------------------- Pack 10 E3: type changes --

## Register "[param instance_id] BECOMES <types>" — a type change that SETS
## the card types (CR 205.1a) rather than adding one:
## [codeblock]
## {"set_types": Mtg.CardType.CREATURE,   # the new card types (required)
##  "set_subtypes": ["soldier"],           # optional; lowercase
##  "retain_types": false}                 # optional; true = "in addition"
## [/codeblock]
## - The new card types REPLACE the old ones, and a subtype goes with its
##   card type: a Grizzly Bears that becomes an enchantment is no Bear, a
##   Mishra's Factory no Assembly-Worker and no land (205.1a).
## - A given subtype replaces the existing subtypes OF ITS OWN KIND only
##   (creature types, land types, ...; [method subtype_card_type]): a land
##   that becomes a "Soldier land creature" keeps Forest.
## - `retain_types` keeps every prior card type and subtype (CR 205.1b,
##   "in addition to its other types") and still replaces the creature
##   types when creature types are given ("a [type] artifact creature").
## The SIZE is a separate layer-7b effect: pair it with
## [method add_until_eot_base_pt] at the same duration ("it becomes a 2/2
## Soldier creature" = this + a 2/2 base). Keywords: [method
## MtgGame.grant_keyword_permanently].
##
## [param lasts] defaults to INDEFINITE — no stated duration means the rest
## of the game (CR 611.2a), and only the object leaving the battlefield
## ends it ([method forget_instance], CR 400.7); a control change does not.
## [param ends_on]: an event that ends it ([constant Duration.UNTIL_EVENT],
## Soul Sculptor). Stamped on the layer-4 clock (CR 613.7): the later of two
## changes wins, an animation made after it adds its types on top, one made
## before it is overwritten. An INDEFINITE full set makes every older
## change of the same object moot, so those are dropped (the list stays as
## short as the board, however often Opal Acrolith flips).
func add_type_change(instance_id: int, change: Dictionary,
		lasts := Duration.INDEFINITE, lasts_pid := -1,
		ends_on: Dictionary = {}) -> void:
	if _phased(instance_id): return   # CR 702.26e
	var subtypes: Array[String] = []
	for subtype in change.get("set_subtypes", []):
		subtypes.append(String(subtype).to_lower())
	var retain := bool(change.get("retain_types", false))
	_rec(&"_type_changes")
	if lasts == Duration.INDEFINITE and not retain and ends_on.is_empty():
		for i in range(_type_changes.size() - 1, -1, -1):
			if int(_type_changes[i]["instance_id"]) == instance_id:
				_type_changes.remove_at(i)
	_type_changes.append(_ending_on({
		"instance_id": instance_id,
		"set_types": int(change.get("set_types", 0)),
		"set_subtypes": subtypes,
		"retain_types": retain,
		"until_combat": false,
		"lasts": lasts, "lasts_pid": lasts_pid,
		"ts": _stamp(),
	}, ends_on))


## "Until a player casts a <kind> spell" — the `ends_on` an adder takes
## (Soul Sculptor: [param types] = CREATURE). The spell's types are read
## LIVE off the stack (an Opalescence-made creature card in hand is still
## an enchantment spell). [param caster] >= 0 narrows it to one seat ("until
## you cast ..."). The effect ends as the spell BECOMES cast (CR 601.2i),
## before it resolves, and before anything triggered by the cast is looked
## at (CR 603.10: the continuous effects that exist immediately after the
## event decide what the triggers see).
static func until_spell_cast(types: int, caster := -1) -> Dictionary:
	return {"event_type": Mtg.EventType.SPELL_CAST,
		"predicate": ContinuousEffects._spell_cast_matches.bind(types, caster)}


static func _spell_cast_matches(_game: MtgGame, event: GameEvent, types: int,
		caster: int) -> bool:
	var spell: CardInstance = event.data.get("instance", null)
	if spell == null or (types != 0 and not spell.is_type(types)):
		return false
	return caster < 0 or int(event.data.get("controller", -1)) == caster


## Attach [param ends_on] to [param entry] (an adder's new entry) and note
## that [method expire_on_event] has something to look at.
func _ending_on(entry: Dictionary, ends_on: Dictionary) -> Dictionary:
	if not ends_on.is_empty():
		entry["ends_on"] = ends_on
		_rec(&"_event_watch")
		_event_watch += 1
	return entry


## Pack 10 E3 — [constant Duration.UNTIL_EVENT]: drop every entry whose
## `ends_on` names this event and whose predicate (`func(game, event) ->
## bool`, none = any) accepts it. Called by [method MtgGame.dispatch_event]
## BEFORE the event's listeners hear it, which recalculates when this
## returns true: "until a player casts a creature spell" is over at the
## moment the spell becomes cast (CR 601.2i), so a trigger on that cast
## sees the permanent as it is without the effect (CR 603.10). Journaled
## ([method record_all]) only when something ends; one integer test
## otherwise ([member _event_watch]).
func expire_on_event(game: MtgGame, type: int, data: Dictionary) -> bool:
	if _event_watch == 0:
		return false
	var event: GameEvent = null
	var watched := false
	var hits := 0
	for list in _all_lists():
		for entry in list:
			var ends: Dictionary = entry.get("ends_on", {})
			if ends.is_empty():
				continue
			watched = true
			if int(ends.get("event_type", -1)) != type:
				continue
			if event == null:
				event = GameEvent.new(type, data)
			var predicate: Callable = ends.get("predicate", Callable())
			if predicate.is_valid() and not bool(predicate.call(game, event)):
				continue
			entry["_ends_now"] = true
			hits += 1
	if not watched:
		_rec(&"_event_watch")
		_event_watch = 0
		return false
	if hits == 0:
		return false
	# The marks went onto the live entries; take them off again before the
	# journal copies the lists, so a rewind restores clean entries.
	var doomed: Array = []
	for list in _all_lists():
		for i in list.size():
			if list[i].has("_ends_now"):
				list[i].erase("_ends_now")
				doomed.append([list, i])
	record_all()
	doomed.reverse()   # last index first within each list
	for pair in doomed:
		(pair[0] as Array).remove_at(int(pair[1]))
	return true


## Register "[param instance_id] gains [param ability]" (Life Matrix).
## [param lasts] defaults to INDEFINITE because that is what a grant with
## no stated duration means (CR 611.2b) — and the durations the other
## adders take are available for a grant that does state one.
##
## A grant the instance already carries is DROPPED rather than duplicated.
## That is not a shortcut: two copies of an identical ability, each paid
## for out of the same counter pile, are indistinguishable in play from one
## copy activated twice — and one entry keeps the card menu readable.
func add_granted_activated_ability(instance_id: int, ability: ActivatedAbility,
		lasts := Duration.INDEFINITE, lasts_pid := -1,
		until_end_of_combat := false) -> void:
	if _phased(instance_id): return   # CR 702.26e
	for entry in _ability_grants:
		if int(entry["instance_id"]) == instance_id \
				and String(entry["ability"].text) == String(ability.text):
			return
	_rec(&"_ability_grants")
	_ability_grants.append({
		"instance_id": instance_id, "ability": ability,
		"until_combat": until_end_of_combat,
		"lasts": lasts, "lasts_pid": lasts_pid,
		"ts": _stamp(),   # Pack 9 E5: layer 6 in timestamp order (CR 613.7)
	})


## Register "loses [param keywords] (and/or all landwalk, and/or the
## landwalk of [param landwalk_types] — "swamp", "forest"...) until end of
## turn" on an instance. See [member _losses].
func add_until_eot_loss(instance_id: int, keywords: Array[int] = [],
		lose_landwalk := false, until_end_of_combat := false,
		landwalk_types: Array = [], lose_bands_with := false) -> void:
	if _phased(instance_id): return   # CR 702.26e
	_rec(&"_losses")
	var types: Array[String] = []
	for t in landwalk_types:
		types.append(String(t))
	_losses.append({
		"instance_id": instance_id,
		"keywords": keywords.duplicate(),
		"landwalk": lose_landwalk,
		"landwalk_types": types,
		# "loses all 'bands with other' abilities" WITHOUT losing banding
		# (Shelkin Brownie); losing banding implies it anyway, below.
		"bands_with": lose_bands_with,
		"until_combat": until_end_of_combat,
		"ts": _stamp(),
	})


## Register "prevent all combat damage that would be dealt by (and/or to)
## this creature this turn".
func add_until_eot_combat_prevention(instance_id: int, prevent_dealt: bool,
		prevent_taken: bool, until_end_of_combat := false,
		prevent_all_damage_dealt := false,
		prevent_all_damage_taken := false) -> void:
	if _phased(instance_id): return   # CR 702.26e
	_rec(&"_combat_prevention")
	_combat_prevention.append({
		"instance_id": instance_id, "dealt": prevent_dealt,
		"taken": prevent_taken, "until_combat": until_end_of_combat,
		"all_damage": prevent_all_damage_dealt,
		"all_damage_taken": prevent_all_damage_taken,
	})


## Active until-end-of-turn BLOCK RESTRICTIONS ("can't be blocked by Walls
## this turn" — Tower of Coireall), as {instance_id, desc, filter,
## until_combat}. Applied alongside the static restrictions the same
## CombatState check reads.
var _block_restrictions: Array[Dictionary] = []


## Register "can't be blocked except by <desc>" on an instance until end of
## turn. [param filter] is func(blocker: CardInstance) -> bool.
func add_until_eot_block_restriction(instance_id: int, desc: String,
		filter: Callable, until_end_of_combat := false) -> void:
	if _phased(instance_id): return   # CR 702.26e
	_rec(&"_block_restrictions")
	_block_restrictions.append({
		"instance_id": instance_id, "desc": desc, "filter": filter,
		"until_combat": until_end_of_combat,
	})


## Register "becomes <colours> until end of turn" on an instance. Pass an
## Mtg.ManaColor bitmask; 0 makes the object colourless.
func add_until_eot_color(instance_id: int, colors: int,
		until_end_of_combat := false, lasts := Duration.END_OF_TURN) -> void:
	if _phased(instance_id): return   # CR 702.26e
	_rec(&"_color_changes")
	_color_changes.append({
		"instance_id": instance_id, "colors": colors,
		"until_combat": until_end_of_combat,
		"lasts": lasts,
		"ts": _stamp(),   # CR 613.7, against the layer-5 statics (_layer_five)
	})


## Register "switch this creature's power and toughness until end of turn"
## (Transmutation). See [member _switches] for the layer note.
func add_until_eot_pt_switch(instance_id: int, until_end_of_combat := false) -> void:
	if _phased(instance_id): return   # CR 702.26e
	_rec(&"_switches")
	_switches.append({"instance_id": instance_id, "until_combat": until_end_of_combat})


## Drop every floating effect keyed to [param instance_id]. Called by
## MtgGame when that object LEAVES the battlefield: whatever comes back is a
## new object (CR 400.7), so a Giant Growth cast on a creature that is then
## bounced must not follow the card back onto the battlefield. Phasing is
## deliberately NOT a caller — a phased-out permanent never changed zones
## (CR 702.25), so its until-end-of-turn effects survive.
func forget_instance(instance_id: int) -> void:
	record_all()
	for list in _all_lists():
		for i in range(list.size() - 1, -1, -1):
			if int(list[i]["instance_id"]) == instance_id:
				list.remove_at(i)


## Is [param instance_id] a creature only until this turn ends? True when
## an animation that adds the creature type is registered on it and every
## such animation expires at cleanup or at end of combat — so the body
## attacks now and is a land (or an artifact) again before the opponent's
## turn. A permanent whose animation lasts longer (Xenic Poltergeist's
## "until your next upkeep") or that is a creature by its printed types
## or by a static is not. Read by the AI's crack-back model, which
## otherwise counted an animated Mishra's Factory held home as a blocker
## for a turn on which it would not be a creature
## ([method AiPlayer._build_combat_model], 2026-09-08).
## Pack 10 E3: a type change ([method add_type_change]) that makes it a
## creature for longer than this turn (an Opal enchantment that "becomes a
## 2/2 Soldier creature", indefinitely) answers false whatever animation is
## on it too — it is still a creature next turn.
func creature_until_end_of_turn(instance_id: int) -> bool:
	for change in _type_changes:
		if int(change["instance_id"]) == instance_id \
				and (int(change["set_types"]) & Mtg.CardType.CREATURE) != 0 \
				and int(change.get("lasts", Duration.END_OF_TURN)) != Duration.END_OF_TURN:
			return false
	var found := false
	for animation in _animations:
		if int(animation["instance_id"]) != instance_id \
				or (int(animation["add_types"]) & Mtg.CardType.CREATURE) == 0:
			continue
		if int(animation.get("lasts", Duration.END_OF_TURN)) != Duration.END_OF_TURN:
			return false
		found = true
	return found


## Every floating list, so the expiry passes do not have to name them
## twice and a new one cannot be forgotten by half of them.
func _all_lists() -> Array:
	return [_floating, _animations, _switches, _losses, _keyword_grants,
		_protection_grants, _damage_immunities, _base_pt, _combat_prevention,
		_landwalk_grants, _rampage_grants, _color_changes, _block_restrictions,
		_ability_grants, _floating_statics, _type_changes]


## The same lists BY NAME, for the journal ([method record_all]) — kept
## beside [method _all_lists] so the two cannot drift apart unnoticed.
const LIST_NAMES: Array[StringName] = [&"_floating", &"_animations",
	&"_switches", &"_losses", &"_keyword_grants", &"_protection_grants",
	&"_damage_immunities", &"_base_pt", &"_combat_prevention",
	&"_landwalk_grants", &"_rampage_grants", &"_color_changes",
	&"_block_restrictions", &"_ability_grants", &"_floating_statics",
	&"_type_changes"]


## Drop all until-end-of-turn effects (cleanup step, CR 514.2).
##
## Entries carrying a LONGER duration survive: an "until your next upkeep"
## effect is meant to cross the cleanup step (that is the whole difference
## between the two), and an indefinite one never ends here at all. Both are
## still dropped by [method forget_instance] when their object leaves the
## battlefield, so nothing can outlive the permanent it is written on.
func expire_until_eot() -> void:
	record_all()
	for list in _all_lists():
		for i in range(list.size() - 1, -1, -1):
			if int(list[i].get("lasts", Duration.END_OF_TURN)) \
					== Duration.END_OF_TURN:
				list.remove_at(i)


## Drop the "until [param pid]'s next upkeep" effects (CR 611.2b). Called
## by MtgGame as the upkeep step begins, BEFORE its triggers go on the
## stack: an artifact that stops being a creature must already be one
## again when anything looks.
func expire_upkeep_of(pid: int) -> void:
	record_all()
	for list in _all_lists():
		for i in range(list.size() - 1, -1, -1):
			var entry: Dictionary = list[i]
			if int(entry.get("lasts", Duration.END_OF_TURN)) \
					== Duration.UNTIL_UPKEEP_OF \
					and int(entry.get("lasts_pid", -1)) == pid:
				list.remove_at(i)


## Ends before untapping or applying untap restrictions (Orcish Farmer).
func expire_untap_of(pid: int) -> void:
	record_all()
	for list in _all_lists():
		for i in range(list.size() - 1, -1, -1):
			if int(list[i].get("lasts", -1)) == Duration.UNTIL_UNTAP_OF and int(list[i].get("lasts_pid", -1)) == pid:
				list.remove_at(i)


## Drop the "until the end of [param pid]'s next upkeep" effects (CR
## 611.2b) that were created BEFORE turn [param turn] — called by MtgGame
## as that player's upkeep step ends. An effect created during this very
## upkeep is not "next": it stays. Returns whether anything ended.
func expire_end_of_upkeep_of(pid: int, turn: int) -> bool:
	record_all()
	var dropped := false
	for list in _all_lists():
		for i in range(list.size() - 1, -1, -1):
			var entry: Dictionary = list[i]
			if int(entry.get("lasts", Duration.END_OF_TURN)) \
					== Duration.UNTIL_END_OF_UPKEEP_OF \
					and int(entry.get("lasts_pid", -1)) == pid \
					and int(entry.get("lasts_turn", -1)) < turn:
				list.remove_at(i)
				dropped = true
	return dropped


## Drop "until end of combat" effects — called by MtgGame when the combat
## phase ends (CR 700.5). Everything else keeps floating until cleanup.
func expire_end_of_combat() -> void:
	record_all()
	for list in _all_lists():
		for i in range(list.size() - 1, -1, -1):
			if list[i].get("until_combat", false) or int(list[i].get("lasts", -1)) == Duration.END_OF_COMBAT:
				list.remove_at(i)


## Parse a P/T counter name like "+1/+1", "-0/-2" or "+1/+0" into its
## power/toughness delta. Non-P/T counters (dream, storage, mire...)
## return ZERO and are ignored by the characteristics pipeline.
##
## PUBLIC since 2026-09-09 because it is the one place that says whether a
## counter is part of a creature's SIZE: [method
## AiPlayer._counter_cost_spendable] asks it before it lets the pilot pay a
## counter as a cost, so "a Triskelion's +1/+1 counter is its own body" and
## "a carrion counter is fuel" are the same reading the pipeline makes,
## made once.
static func parse_pt_counter(kind: String) -> Vector2i:
	var halves := kind.split("/")
	if halves.size() != 2:
		return Vector2i.ZERO
	if not (halves[0].begins_with("+") or halves[0].begins_with("-")):
		return Vector2i.ZERO
	if not (halves[1].begins_with("+") or halves[1].begins_with("-")):
		return Vector2i.ZERO
	if not halves[0].substr(1).is_valid_int() or not halves[1].substr(1).is_valid_int():
		return Vector2i.ZERO
	return Vector2i(int(halves[0]), int(halves[1]))


## The sub-passes [method recalculate] runs the static abilities in, named
## so [method _floating_statics_pass] can be asked for one of them. The
## order is CR 613's layer order as this pipeline resolves it: the layer-4
## land retypers and their readers, the other layer-4 writers, the card-type
## readers, layer 5 (its own pass), ability removal (layer 6's dependency
## half), the layer-7a/7b setters, then everything else — and last of all
## the statics that READ a power or toughness ([member
## StaticAbility.reads_pt]), which every P/T layer has to have finished with
## before their question can be answered.
enum _StaticPass { SILENCE, LAND_TYPES, LAND_TYPE_READERS, TYPES, BASE_PT, REST,
	PT_READERS, BASE_PT_READERS, TYPE_READERS }


## Run the FLOATING statics ([member _floating_statics]) that belong to
## sub-pass [param which], right after the battlefield's own statics of the
## same sub-pass. Later within the layer is the right timestamp: a floating
## static is created by an event — its source leaving — that happened after
## every permanent still on the table arrived.
##
## The conditions below MIRROR the sub-pass conditions in
## [method recalculate] exactly, so a floating static runs in the same
## layer it would have run in while its source was on the battlefield.
## What is deliberately NOT mirrored is the two skips: a source that has
## left the battlefield can be neither silenced nor tap-suspended.
##
## LAYER 4's LAND TYPES, ONE LIST (campaign 2026-12-10). Every static that
## changes land types — the writers (Blood Moon, Evil Presence, Blanket of
## Night) and the readers (Conversion, Glaciers, Illusionary Terrain), live,
## floating or on the stack — in timestamp order (CR 613.7). It used to be
## two waves, writers then readers, with the readers ordered among
## themselves; CR 613.8 is the one rule behind both, asked of the board
## ([method _land_type_depends]) when a reader is among them. Without one
## the list is the first wave as it always ran.
func _land_type_entries(type_sources: Array[CardInstance]) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for inst in type_sources:
		if inst.cur_abilities_silenced:
			continue
		for ability in inst.data.static_abilities:
			if ability.changes_land_types and not _tap_suspended(inst, ability):
				entries.append({"ts": inst.order_timestamp(), "i": entries.size(),
					"source": inst, "ability": ability, "live": true})
	for spell in _stack_sources:   # statics functioning on the stack (CR 611.3)
		for stacked in spell.data.stack_static_abilities:
			if _runs_in(stacked, _StaticPass.LAND_TYPES) \
					or _runs_in(stacked, _StaticPass.LAND_TYPE_READERS):
				entries.append({"ts": _timestamp + 1, "i": entries.size(),
					"source": spell, "ability": stacked})
	for entry in _floating_statics:
		var floater: StaticAbility = entry["ability"]
		if _runs_in(floater, _StaticPass.LAND_TYPES) \
				or _runs_in(floater, _StaticPass.LAND_TYPE_READERS):
			entries.append({"ts": int(entry.get("ts", 0)), "i": entries.size(),
				"source": entry["source"], "ability": floater})
	if entries.size() > 1:
		entries.sort_custom(_by_timestamp_then_entry)
	return entries


## Apply one land-type entry. A live source an earlier entry retyped has
## lost its abilities (CR 305.7) and contributes nothing more.
func _apply_land_type(entry: Dictionary, game: MtgGame) -> void:
	var source: CardInstance = entry["source"]
	if entry.has("live") and (source.cur_abilities_silenced \
			or _tap_suspended(source, entry["ability"])):
		return
	entry["ability"].apply.call(game, source)
	_note_started(source, entry["ability"])


## CR 613.8a, ASKED OF THE BOARD: does land-type entry [param a] depend on
## [param b] right now — would applying [param b] change the lands [param a]
## applies to (the lands carrying a type it reads, [method
## StaticAbility.land_type_edge]) or [param a]'s existence (its own source a
## land that [param b] makes a basic type, CR 305.7)? [param b] is TRIED: the
## battlefield's characteristics are noted ([method _trial_take]), [param b]
## applies, the answer is read and everything is put back ([method
## _trial_restore]). Illusionary Terrain's "Plains are Forests" depends on
## Conversion while a Mountain is there to become a Plains; Conversion
## depends on Blood Moon while a nonbasic land that is not a Mountain is
## there; a Blanket of Night, which only adds a Swamp, changes no
## Mountain and no Plains — and the Terrain set to "Swamps are Islands"
## depends on it.
func _land_type_depends(a: Dictionary, b: Dictionary, game: MtgGame) -> bool:
	var ability: StaticAbility = a["ability"]
	var source: CardInstance = a["source"]
	var reads: Array = ability.land_type_edge(source)[0] if ability.reads_land_types else []
	var mortal: bool = a.has("live") and source.is_land() and not source.cur_abilities_silenced
	if reads.is_empty() and not mortal:
		return false
	var other: CardInstance = b["source"]
	if b.has("live") and (other.cur_abilities_silenced \
			or _tap_suspended(other, b["ability"])):
		return false   # it would apply nothing
	var before := _lands_reading(game, reads)
	var trial := _trial_take(game)
	b["ability"].apply.call(game, other)
	var changed: bool = _lands_reading(game, reads) != before \
		or (mortal and source.cur_abilities_silenced)
	_trial_restore(trial)
	return changed


## The ids of the battlefield lands carrying any of [param types], in
## battlefield order.
static func _lands_reading(game: MtgGame, types: Array) -> Array[int]:
	var ids: Array[int] = []
	if types.is_empty():
		return ids
	for inst in game.all_battlefield():
		if not inst.is_land():
			continue
		for land_type in types:
			if inst.has_subtype(String(land_type)):
				ids.append(inst.id)
				break
	return ids


## What a LAND-TYPE effect can change, noted for every land on the
## battlefield — so [method _land_type_depends] can TRY one and put the
## board back ([method _trial_restore]). The contract of [method
## StaticAbility.changing_land_types]: such a static writes lands only, and
## only through [method CardInstance.become_basic_land_type] (the type, and
## what CR 305.7 takes with it) and [method CardInstance.add_basic_land_type]
## (a type and its mana ability) — the fields below. An Array is kept as the
## very object the land holds plus a copy of its contents: an effect may
## replace it (`cur_subtypes = [...]`) or change it in place, and either way
## the land ends up holding its own object again, as it was. The CR 613.6
## records ([member _started]) are kept too.
func _trial_take(game: MtgGame) -> Array:
	var rows: Array = [_started.duplicate(true)]
	for inst in game.all_battlefield():
		if not inst.is_land():
			continue
		rows.append([inst,
			inst.cur_subtypes, inst.cur_subtypes.duplicate(),
			inst.cur_mana_abilities, inst.cur_mana_abilities.duplicate(),
			inst.cur_activated_abilities, inst.cur_activated_abilities.duplicate(),
			inst.cur_keywords, inst.cur_keywords.duplicate(),
			inst.cur_landwalk, inst.cur_landwalk.duplicate(),
			inst.cur_cant_be_blocked_by, inst.cur_cant_be_blocked_by.duplicate(),
			inst.cur_abilities_silenced, inst.cur_rampage, inst.cur_protection,
			inst.cur_cant_block_power_ge, inst.cur_cant_be_blocked_by_power_ge,
			inst.cur_extra_blocks])
	return rows


func _trial_restore(rows: Array) -> void:
	_started = rows[0]
	for k in range(1, rows.size()):
		var row: Array = rows[k]
		var inst: CardInstance = row[0]
		inst.cur_subtypes = row[1]
		inst.cur_subtypes.assign(row[2])
		inst.cur_mana_abilities = row[3]
		inst.cur_mana_abilities.assign(row[4])
		inst.cur_activated_abilities = row[5]
		inst.cur_activated_abilities.assign(row[6])
		inst.cur_keywords = row[7]
		inst.cur_keywords.assign(row[8])
		inst.cur_landwalk = row[9]
		inst.cur_landwalk.assign(row[10])
		inst.cur_cant_be_blocked_by = row[11]
		inst.cur_cant_be_blocked_by.assign(row[12])
		inst.cur_abilities_silenced = row[13]
		inst.cur_rampage = row[14]
		inst.cur_protection = row[15]
		inst.cur_cant_block_power_ge = row[16]
		inst.cur_cant_be_blocked_by_power_ge = row[17]
		inst.cur_extra_blocks = row[18]


## Sort key of the land-type waves: timestamp (CR 613.7), then the order
## the entry was collected in — two abilities of one source share a
## timestamp, and `sort_custom` is not stable.
static func _by_timestamp_then_entry(a: Dictionary, b: Dictionary) -> bool:
	if int(a["ts"]) != int(b["ts"]):
		return int(a["ts"]) < int(b["ts"])
	return int(a["i"]) < int(b["i"])


## Sort key of [method _layer_six] (Pack 9 E5): timestamp, then RANK — a
## strip ("loses all abilities", rank 0) before any grant of the same
## timestamp (rank 1: a source that strips and grants means both) — then
## collection order, since `sort_custom` is not stable.
static func _by_timestamp_rank_entry(a: Dictionary, b: Dictionary) -> bool:
	if int(a["ts"]) != int(b["ts"]):
		return int(a["ts"]) < int(b["ts"])
	var rank_a := int(a.get("rank", 1))
	var rank_b := int(b.get("rank", 1))
	if rank_a != rank_b:
		return rank_a < rank_b
	return int(a["i"]) < int(b["i"])


# --- Campaign fix-engine: statics that work while tapped (w4-1, w2-1) ---
## Has [param ability] of [param inst] CEASED under the 1997 rule (manual
## p.124, [member RulesOptions.tapped_artifacts_stop])? The rule marks the
## whole tapped artifact ([member CardInstance.cur_statics_suspended]) and
## every static pass asks this per ABILITY, so a static that is about being
## tapped ([member StaticAbility.works_while_tapped]: an untap lock, a
## "for as long as this artifact remains tapped" bonus) keeps working while
## the rest of the same artifact's statics stop.
static func _tap_suspended(inst: CardInstance, ability: StaticAbility) -> bool:
	return inst.cur_statics_suspended and not ability.works_while_tapped
# --- end campaign fix-engine block ---


func _floating_statics_pass(game: MtgGame, which: int) -> void:
	# The statics of SPELLS ON THE STACK (CR 611.3) ride the same sub-pass
	# as the floating ones: like them, their source is not on the
	# battlefield and can be neither silenced nor tap-suspended.
	if not _stack_sources.is_empty():
		for spell in _stack_sources:
			for ability in spell.data.stack_static_abilities:
				if _runs_in(ability, which):
					ability.apply.call(game, spell)
	if _floating_statics.is_empty():
		return
	for entry in _floating_statics:
		var ability: StaticAbility = entry["ability"]
		if _runs_in(ability, which):
			ability.apply.call(game, entry["source"])


## Does [param ability] belong to sub-pass [param which]? The conditions
## MIRROR the battlefield sub-passes in [method recalculate] exactly. A
## layer-6 GRANT has no sub-pass of its own: it is applied from
## [method _layer_six], among the floating grants and the losses, in
## timestamp order (CR 613.7); a layer-5 COLOUR change likewise runs in the
## colour pass ([method _layer_five]).
static func _runs_in(ability: StaticAbility, which: int) -> bool:
	match which:
		# Every "loses all abilities", after layers 4 and 5 (gap review
		# 2026-11-10, r2-1; CR 613.1): it reaches what layer 4 made a
		# creature, and the layer-4/5 effects of what it silences have
		# applied. A card whose one ability also changes types prints the
		# two halves as two statics (Titania's Song): the type half is a
		# layer-4 writer, the removal this pass. (A static flagged both
		# runs here only, after layer 4 — split it.)
		_StaticPass.SILENCE:
			return ability.silences_abilities
		_StaticPass.LAND_TYPES:
			return ability.changes_land_types and not ability.reads_land_types
		_StaticPass.LAND_TYPE_READERS:
			return ability.changes_land_types and ability.reads_land_types
		_StaticPass.TYPES:
			return ability.changes_types and not ability.changes_land_types \
				and not ability.silences_abilities and not ability.reads_card_types
		# Pack 10 E3: a layer-4 static that decides by CARD TYPE whom it
		# affects (Opalescence) — after every other layer-4 writer, CR 613.8a.
		_StaticPass.TYPE_READERS:
			return ability.reads_card_types and not ability.changes_land_types \
				and not ability.silences_abilities
		_StaticPass.BASE_PT:
			return ability.sets_base_pt and not ability.changes_types \
				and not ability.changes_abilities \
				and not ability.silences_abilities \
				and not ability.reads_abilities
		# Pack 9 E5: a characteristic-defining P/T that COUNTS an ability
		# (Dauthi Warlord) — layer 7a, applied after layer 6 has settled.
		_StaticPass.BASE_PT_READERS:
			return ability.sets_base_pt and ability.reads_abilities \
				and not ability.changes_types \
				and not ability.changes_abilities \
				and not ability.silences_abilities
		_StaticPass.REST:
			return not ability.sets_base_pt and not ability.changes_types \
				and not ability.changes_abilities \
				and not ability.silences_abilities \
				and not ability.reads_pt and not ability.changes_colors
		_StaticPass.PT_READERS:
			return ability.reads_pt
	return false


## CR 613 LAYER 5, in TIMESTAMP order (CR 613.7): every static flagged
## [member StaticAbility.changes_colors] — on the battlefield (its source's
## [member CardInstance.layer_timestamp]), floating, or functioning from the
## stack — every floating until-end-of-turn colour change ([member
## _color_changes], stamped as it was created) and, beside any of those,
## every indefinite one (a Lace's [member CardInstance.color_override], at
## [member CardInstance.color_override_ts]). Celestial Dawn's "nonland
## permanents you control are white" and a Dwarven Song cast afterwards:
## the later one wins, whichever it is.
##
## Layer 5 runs BEFORE the silence pass (gap review 2026-11-10, r2-1): a
## permanent that loses its abilities in layer 6 still paints here (Darkest
## Hour humbled by Humility). What is silenced already is a permanent with
## no abilities from the start — face down (CR 708.2), or a land a layer-4
## retyper made a basic type (CR 305.7) — unless the colour is a later half
## of an effect that started earlier (CR 613.6).
func _layer_five(game: MtgGame) -> void:
	var entries: Array[Dictionary] = []
	for inst in game.battlefield_with_statics():
		var quiet := inst.cur_abilities_silenced
		if quiet and not _started.has(inst.id):
			continue
		for ability in inst.data.static_abilities:
			if quiet and not _continues(inst, ability):
				continue
			if ability.changes_colors and not _tap_suspended(inst, ability):
				entries.append({"ts": inst.order_timestamp(), "static": ability, "source": inst})
	for entry in _floating_statics:
		var floater: StaticAbility = entry["ability"]
		if floater.changes_colors:
			entries.append({"ts": int(entry.get("ts", 0)), "static": floater,
				"source": entry["source"]})
	for spell in _stack_sources:
		for ability in spell.data.stack_static_abilities:
			if ability.changes_colors:
				entries.append({"ts": _timestamp + 1, "static": ability, "source": spell})
	# THE INDEFINITE CHANGES TAKE THEIR TURN TOO (the bug campaign c12,
	# h3-5). A Lace's colour ([member CardInstance.color_override]) is the
	# base every recalculation starts from, so on its own it needs nothing
	# here — but beside another colour effect it is applied again at its
	# own timestamp ([member CardInstance.color_override_ts]). Until then
	# it only ever came first: a Chaoslace cast after a Touch of Darkness
	# left the creature black, and after a Celestial Dawn white.
	if not entries.is_empty() or not _color_changes.is_empty():
		for inst in game.all_battlefield():
			if inst.color_override >= 0:
				entries.append({"ts": inst.color_override_ts, "override": inst})
	if entries.is_empty():
		# The common board: the floating changes alone, in creation order.
		for change in _color_changes:
			_paint(game, change)
		return
	for change in _color_changes:
		entries.append({"ts": int(change.get("ts", 0)), "change": change})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["ts"]) < int(b["ts"]))
	if _declares_reads(entries):   # CR 613.8, by declaration
		entries.assign(LayerDependency.order(entries, _declared_depends.bind(_COLOR_KEYS)))
	for entry in entries:
		if entry.has("static"):
			entry["static"].apply.call(game, entry["source"])
		elif entry.has("override"):
			var laced: CardInstance = entry["override"]
			if not laced.phased_out:
				laced.cur_colors = laced.color_override
		else:
			_paint(game, entry["change"])


func _paint(game: MtgGame, change: Dictionary) -> void:
	var painted := game.find_instance(change.instance_id)
	if painted == null or painted.zone != Mtg.Zone.BATTLEFIELD or painted.phased_out:
		return
	painted.cur_colors = change.colors


## Celestial Dawn's "The same is true for spells you control and nonland
## cards you own that aren't on the battlefield" (CR 105, layer 5 outside
## the battlefield): every card off the battlefield is reset to its own
## colour (an indefinite change it carries — a Laced spell — or its printed
## one) and then painted with its seat's [member MtgPlayer.offzone_color]:
## a NONLAND card its OWNER's anywhere but the battlefield, a spell its
## CONTROLLER's on the stack. Runs only while some seat has an override or
## the last pass painted something (see [member _offzone_painted]), so the
## printed colours come back the recalculation after the source leaves.
func _offzone_colors(game: MtgGame) -> void:
	var active := false
	for p in game.players:
		if p.offzone_color >= 0:
			active = true
	if not active and not _offzone_painted:
		return
	_offzone_painted = active
	var spell_controller := {}
	for item in game.stack:
		if item.card != null and item.card.zone == Mtg.Zone.STACK:
			spell_controller[item.card.id] = item.controller
	for id in game._instances:
		var card: CardInstance = game._instances[id]
		if card.zone == Mtg.Zone.BATTLEFIELD:
			continue
		card.cur_colors = card.data.color_mask() if card.color_override < 0 \
			else card.color_override
		if card.data.characteristic_definition.is_valid():
			card.data.characteristic_definition.call(game, card)
		if not active:
			continue
		var seat := card.owner_id
		if card.zone == Mtg.Zone.STACK:
			seat = int(spell_controller.get(card.id, card.controller_id))
		elif card.data.is_land():
			continue   # "NONLAND cards you own"
		if seat >= 0 and seat < game.players.size() \
				and game.players[seat].offzone_color >= 0:
			card.cur_colors = game.players[seat].offzone_color


## CR 613 LAYER 6, WHOLE, in timestamp order (CR 613.7).
##
## Six lists contribute and they contend: a pump's granted keywords
## ([member _floating]), a bare keyword grant ([member _keyword_grants]), a
## landwalk grant ([member _landwalk_grants]), the ability losses
## ([member _losses]), and — since 2026-09-11 — every STATIC flagged
## [member StaticAbility.changes_abilities], live or floating. Each floating
## entry carries the `ts` [method _stamp] gave it and a static carries its
## source's [member CardInstance.layer_timestamp], which is the same clock
## (CR 613.7b: a permanent is stamped as it enters the battlefield).
## Applying them in that order is the whole rule: "loses flying" strips a
## Jump — or a Flight — created before it and is undone by one created
## after it.
##
## THE STATIC HALF is why this pass moved AHEAD of the layer-7 statics in
## [method recalculate]. A grant printed on a permanent used to be applied
## in the anthem pass, which ran before every floating entry, so a floating
## loss beat a static grant whatever the two timestamps said: Radjan Spirit
## then Flight left the Angel grounded. Running the whole layer here also
## puts it where CR 613.1 prints it — layer 6 before layer 7 — which is
## what lets a rules-modifying effect that READS an ability (Moat's
## "creatures without flying can't attack", applied in the 7c pass) see the
## abilities every layer settled.
##
## Since Pack 9 E5 two more kinds join the clock. "LOSES ALL ABILITIES"
## (Humility, CR 613.1f) is a strip at its source's timestamp ([member
## _silence_strips], [method _strip_abilities]): what a creature had then —
## printed or granted earlier — goes, what is granted later stays. And the
## registries a strip can now remove — granted activated abilities ([member
## _ability_grants], Life Matrix), floating protection and rampage — are
## stamped and applied here too. Block restrictions and damage immunities
## stay in their own passes: they are effects ON a creature, not abilities
## it has, so nothing removes them.
func _layer_six(game: MtgGame) -> void:
	var entries: Array[Dictionary] = []
	# CR 613.8a: the statics that READ a layer-6 ability (Chaosphere's
	# "creatures without flying") depend on everything else here, so they
	# are applied after it, in their own timestamp order
	# ([member StaticAbility.reads_abilities]).
	var dependent: Array[Dictionary] = []
	for fx in _floating:
		if not fx["keywords"].is_empty():
			entries.append({"ts": int(fx.get("ts", 0)), "grant": fx})
	for grant in _keyword_grants:
		entries.append({"ts": int(grant.get("ts", 0)), "grant": grant})
	for grant in _landwalk_grants:
		entries.append({"ts": int(grant.get("ts", 0)), "walk": grant})
	for loss in _losses:
		entries.append({"ts": int(loss.get("ts", 0)), "loss": loss})
	for inst in game.battlefield_with_ability_statics():
		if inst.cur_abilities_silenced:
			continue   # a silencer reached it (the silence pass, 2a5)
		for ability in inst.data.static_abilities:
			if ability.changes_abilities and not ability.changes_types \
					and not ability.silences_abilities \
					and not _tap_suspended(inst, ability):
				(dependent if ability.reads_abilities else entries).append(
					{"ts": inst.order_timestamp(), "static": ability, "source": inst})
	for entry in _floating_statics:
		var floater: StaticAbility = entry["ability"]
		if floater.changes_abilities and not floater.changes_types \
				and not floater.silences_abilities:
			(dependent if floater.reads_abilities else entries).append(
				{"ts": int(entry.get("ts", 0)), "static": floater, "source": entry["source"]})
	for spell in _stack_sources:   # statics functioning on the stack (CR 611.3)
		for stacked in spell.data.stack_static_abilities:
			if stacked.changes_abilities and not stacked.changes_types \
					and not stacked.silences_abilities:
				(dependent if stacked.reads_abilities else entries).append(
					{"ts": _timestamp + 1, "static": stacked, "source": spell})
	# Pack 9 E5 — "LOSES ALL ABILITIES" AT ITS OWN TIMESTAMP (Humility,
	# CR 613.1f / 613.7). Each silencer the silence passes ran this
	# recalculation strips what its victims have AT THAT MOMENT — printed
	# abilities and every grant applied before it — and a grant stamped
	# later is applied after the strip and survives. A strip sorts ahead
	# of any other entry with the same timestamp (rank 0).
	for strip in _silence_strips:
		entries.append({"ts": int(strip["ts"]), "rank": 0, "strip": strip["victims"]})
	# Pack 9 E5 — the grants nothing used to remove, now that Humility does
	# (see [member _ability_grants] and the two below): on the same clock.
	if not _ability_grants.is_empty() or not _protection_grants.is_empty() \
			or not _rampage_grants.is_empty():
		for grant in _ability_grants:
			entries.append({"ts": int(grant.get("ts", 0)), "ability_grant": grant})
		for shield in _protection_grants:
			entries.append({"ts": int(shield.get("ts", 0)), "protect": shield})
		for grant in _rampage_grants:
			entries.append({"ts": int(grant.get("ts", 0)), "rampage": grant})
	if entries.size() > 1:
		for i in entries.size():
			entries[i]["i"] = i
		entries.sort_custom(_by_timestamp_rank_entry)
	if dependent.size() > 1:
		for i in dependent.size():
			dependent[i]["i"] = i
		dependent.sort_custom(_by_timestamp_rank_entry)
		# Among themselves, CR 613.8 by what each declares (campaign
		# 2026-12-10): Escaped Shapeshifter writes the flying Chaosphere reads.
		dependent.assign(LayerDependency.order(dependent, _ability_depends))
	entries.append_array(dependent)
	for entry in entries:
		if entry.has("strip"):
			for victim in entry["strip"]:
				_strip_abilities(victim)
			continue
		if entry.has("ability_grant"):
			var armed := game.find_instance(int(entry["ability_grant"]["instance_id"]))
			if armed != null and armed.zone == Mtg.Zone.BATTLEFIELD \
					and not armed.phased_out:
				armed.cur_activated_abilities.append(entry["ability_grant"]["ability"])
			continue
		if entry.has("protect"):
			var warded := game.find_instance(int(entry["protect"]["instance_id"]))
			if warded != null and warded.zone == Mtg.Zone.BATTLEFIELD \
					and not warded.phased_out:
				warded.cur_protection |= int(entry["protect"]["colors"])
			continue
		if entry.has("rampage"):
			var rager := game.find_instance(int(entry["rampage"]["instance_id"]))
			if rager != null and rager.zone == Mtg.Zone.BATTLEFIELD \
					and not rager.phased_out:
				rager.cur_rampage = maxi(rager.cur_rampage, int(entry["rampage"]["amount"]))
			continue
		if entry.has("static"):
			# A layer-6 grant PRINTED on a permanent (Flight, Fear, Lance,
			# Concordant Crossroads, the landwalk lords). Its own callback
			# does the granting, exactly as it did in the statics pass — the
			# only thing that changed is WHEN, and the answer is CR 613.7's:
			# at the moment its source entered the battlefield.
			var source: CardInstance = entry["source"]
			entry["static"].apply.call(game, source)
			continue
		if entry.has("grant"):
			var grant: Dictionary = entry["grant"]
			var gains := game.find_instance(int(grant["instance_id"]))
			if gains == null or gains.zone != Mtg.Zone.BATTLEFIELD \
					or gains.phased_out:
				continue
			for k in grant["keywords"]:
				# FLANKING counts its instances (CR 702.25b, [Flanking]):
				# every grant is one more. Every other keyword is redundant.
				if k == Mtg.Keyword.FLANKING or not gains.cur_keywords.has(k):
					gains.cur_keywords.append(k)
		elif entry.has("walk"):
			var walk: Dictionary = entry["walk"]
			var walker := game.find_instance(int(walk["instance_id"]))
			if walker == null or walker.zone != Mtg.Zone.BATTLEFIELD \
					or walker.phased_out:
				continue
			for t in walk["types"]:
				if not walker.cur_landwalk.has(t):
					walker.cur_landwalk.append(t)
		else:
			var loss: Dictionary = entry["loss"]
			var victim := game.find_instance(int(loss["instance_id"]))
			if victim == null or victim.zone != Mtg.Zone.BATTLEFIELD \
					or victim.phased_out:
				continue
			for k in loss["keywords"]:
				# EVERY instance: Array.erase removes only the first, and a
				# keyword can be present twice (flanking's instances, or a
				# static that appended one the creature already printed).
				while victim.cur_keywords.has(k):
					victim.cur_keywords.erase(k)
			if loss["keywords"].has(Mtg.Keyword.BANDING) \
					or bool(loss.get("bands_with", false)):
				# CR 702.22b: losing banding loses every "bands with other"
				# — and Shelkin Brownie takes those alone, leaving banding.
				victim.cur_bands_with.clear()
			if loss["landwalk"]:
				victim.cur_landwalk.clear()
			for t in loss.get("landwalk_types", []):
				victim.cur_landwalk.erase(t)   # "loses swampwalk": that one


## CR 613.8a, DECLARED, among the layer-6 statics that READ an ability
## ([member StaticAbility.reads_abilities]): [param a] depends on [param b]
## when [param a] reads an ability [param b] writes ([member
## StaticAbility.dependency_reads]; one that declares nothing reads and
## writes every ability, and a loop goes by timestamp as before).
static func _ability_depends(a: Dictionary, b: Dictionary) -> bool:
	return LayerDependency.declared(
		(a["static"] as StaticAbility).dependency_reads_or(_ABILITY_KEYS),
		(b["static"] as StaticAbility).dependency_writes_or(_ABILITY_KEYS))


const _ABILITY_KEYS: Array[StringName] = [&"ability:*"]
const _COLOR_KEYS: Array[StringName] = [&"color"]
const _PT_KEYS: Array[StringName] = [&"pt"]


## CR 613.8a, DECLARED, for a pass whose entries are statics or effects that
## declare nothing (layer 5, layer 7b): [param a] depends on [param b] when
## [param a] is a static that declares a read of something [param b] writes
## — [param b]'s declaration, else everything of [param layer_keys].
## Nothing in the pool reads a colour to change a colour or a P/T to set a
## P/T, so these passes only call it when one of their statics declares a
## read ([method _declares_reads]).
static func _declared_depends(a: Dictionary, b: Dictionary, layer_keys: Array) -> bool:
	if not a.has("static"):
		return false
	var reads: Array = (a["static"] as StaticAbility).dependency_reads
	if reads.is_empty():
		return false
	var writes: Array = layer_keys
	if b.has("static"):
		writes = (b["static"] as StaticAbility).dependency_writes_or(layer_keys)
	return LayerDependency.declared(reads, writes)


## Does a static among [param entries] declare a read of its layer?
static func _declares_reads(entries: Array) -> bool:
	for entry in entries:
		if entry.has("static") and not (entry["static"] as StaticAbility).dependency_reads.is_empty():
			return true
	return false


## Rebuild cur_* characteristics of every battlefield permanent.
## MtgGame calls this after every state change; it must stay idempotent.
func recalculate(game: MtgGame) -> void:
	# Pack 9 E5 — LAYER 1 before anything reads a definition: a permanent
	# with "the full text of the top creature card of your graveyard"
	# (Volrath's Shapeshifter) adopts it or drops it here, and the
	# battlefield indexes the next line rebuilds follow the new text.
	_graveyard_top_copies(game)
	_silence_strips.clear()
	if not _started.is_empty():
		_started.clear()   # Pack 10 E3: CR 613.6, derived per pass
	var battlefield: Array[CardInstance] = game.all_battlefield()

	# Pass 1: reset to printed values; ANIMATIONS then rewrite the base
	# (type grants + P/T SETTING, CR 613 layers 4/7b).
	game.nullified_landwalk.clear()   # rebuilt by statics in pass 2
	game.max_attackers = 0
	game.max_blockers = 0
	game.skip_combat_this_turn = false
	game.foreign_land_mana.clear()
	game.ghostly_flame_active = false
	game.black_symbol_sacrifices = 0
	game.block_chooser_override = -1
	game.melee_active_effects.clear()
	game.untap_caps.clear()
	game.untap_cap_sources.clear()
	game.untap_kind_choices.clear()   # Storage Matrix rebuilds it (Pack 10 E9)
	game.unlimited_land_plays.clear()
	game.extra_land_plays.clear()
	for p in game.players:
		p.mana_substitutions.clear()   # Sunglasses of Urza rebuilds it
		p.cur_target_bans.clear()      # Peace Talks rebuilds it (Pack 8)
		p.cant_lose_to_life = false    # Lich rebuilds both of these
		p.life_gain_becomes_draw = false
		p.max_hand_size = 7
		p.top_card_revealed = false   # Field of Dreams rebuilds it
		p.top_revealed_card_id = -1   # Temporal Aperture rebuilds both
		p.top_revealed_epoch = -1
		p.hand_revealed = false       # Revelation rebuilds it
		p.discard_to_library_top = false   # Library of Leng rebuilds both
		p.graveyard_becomes_exile = false  # Forbidden Crypt rebuilds it
		p.min_life_from_damage = 0
		p.artifact_damage_redirect = -1
		p.combat_damage_redirect = -1   # Kjeldoran Royal Guard rebuilds it
		p.all_damage_redirect = -1      # Veteran Bodyguard rebuilds it
		p.assigns_attackers_damage = false   # Pack 10 E6: Defensive Formation rebuilds it
		p.damage_caps.clear()           # Forethought Amulet rebuilds it
		p.static_prevention_shields.clear()
		p.skips_untap_step = false      # Sands of Time rebuilds it
		# Pack 8 E10 — Forsaken Wastes and Celestial Dawn rebuild these.
		p.cant_gain_life = false
		p.offzone_color = -1
		p.mana_pool.spend_as_any = 0
		p.mana_pool.colorless_only = 0
	# Pack 8 E5 — Benevolent Unicorn, Lichenthrope (MtgGame.add_static_damage_effect).
	game.static_damage_effects.clear()
	# Pack 8 E5 — the spells on the stack whose statics function there (CR
	# 611.3, CardData.stack_static_abilities): found once, run in every pass.
	_stack_sources.clear()
	for item in game.stack:
		if item.card != null and item.card.zone == Mtg.Zone.STACK \
				and not item.card.data.stack_static_abilities.is_empty():
			_stack_sources.append(item.card)
	for inst in battlefield:
		inst.reset_characteristics()
	for animation in _animations:
		var inst := game.find_instance(animation.instance_id)
		if inst == null or inst.zone != Mtg.Zone.BATTLEFIELD or inst.phased_out:
			continue
		inst.cur_types |= animation.add_types
		inst.cur_power = animation.set_power
		inst.cur_toughness = animation.set_toughness
		for subtype in animation.add_subtypes:
			if not inst.cur_subtypes.has(subtype):
				inst.cur_subtypes.append(subtype)
	# 1997 RULE (manual p.124), when switched on: a TAPPED artifact's
	# continuous effects cease — artifact creatures excepted. Marking the
	# source here means every static sub-pass below skips it, so the rule
	# holds in all CR 613 layers rather than only the one we remembered.
	# AFTER the animations, not before: the exemption is for artifact
	# CREATURES, and Jade Statue and Xenic Poltergeist both animate through
	# the registry above. Judged before it, this read pass-1 types and
	# suspended a Cursed Rack the Poltergeist had just made a creature —
	# while the comment here claimed the opposite. A permanent a STATIC
	# animates in layer 4 (Animate Artifact) is excepted from layer 5 on,
	# where the rule is judged again (gap review 2026-11-10, r2-6); its own
	# layer-4 statics, if it has any, were stopped before it became one.
	# The mark is the ARTIFACT's; each pass below then skips its statics
	# one by one, except a static that is about being tapped ([method
	# _tap_suspended] — campaign fix-engine, w4-1/w2-1).
	if game.rules.tapped_artifacts_stop:
		for inst in battlefield:
			if inst.tapped and inst.is_type(Mtg.CardType.ARTIFACT) \
					and not inst.is_creature():
				inst.cur_statics_suspended = true

	# Pass 2: static abilities, in battlefield order (entry order — our
	# arrays append on entry, so iteration order IS timestamp order).
	# Sub-passes, because CR 613.1 orders layers before timestamps:
	#   2a — layer 4: statics that change TYPES or subtypes (Blood Moon,
	#        Evil Presence, Kormus Bell, Titania's Song). Everything that
	#        counts land types or animates must see the retuned board.
	#   2a' — layer 5 (colours), then the layer-6 dependency half of every
	#        "loses all abilities" (Titania's Song, Humility).
	#   2b — layer 7a/7b: statics that SET a base P/T (Nightmare's
	#        characteristic-defining ability, Keldon Warlord).
	#   2c — everything else, notably the layer-7c anthems (Crusade, Bad
	#        Moon) that add ON TOP of a set base whatever entered first.
	# Only the permanents that CARRY a static are worth walking (the game
	# keeps that short list beside its battlefield cache).
	# "Loses all abilities" is a layer-6 effect (CR 613.1f): a source it
	# silences has applied its layer-4 and layer-5 effects already and
	# contributes nothing in 6 or 7 — except the later halves of an effect
	# that started earlier (CR 613.6, [method _continues]). Until the gap
	# review of 2026-11-10 (r2-1) the Song ran ahead of layer 4 and Humility
	# ahead of layer 5, so a silenced Kormus Bell animated nothing.
	var static_sources := game.battlefield_with_statics()
	var type_sources := game.battlefield_with_type_statics()
	# 2a-1 — LAYER 4, retypers first: "nonbasic lands are Mountains"
	# and "enchanted land is a Swamp" REPLACE a land's basic types, and
	# everything that animates or counts those types has to see the
	# result. That dependency (CR 613.8) is resolved by construction —
	# retype, then read — rather than by analysis.
	#
	# AMONG THE RETYPERS, CR 613.8 ITSELF (campaign 2026-12-10). A retyper
	# that READS a land type ([member StaticAbility.reads_land_types]) waits
	# for every retyper whose application would change the lands it reads
	# — asked of the board by trying the other ([method _land_type_depends],
	# [LayerDependency]) — so Conversion ("All Mountains are Plains") under
	# Blood Moon ("Nonbasic lands are Mountains") turns a Mishra's Factory
	# into a Plains whichever entered first, Illusionary Terrain set to
	# "Plains are Forests" follows Conversion, and "Plains are Mountains"
	# against "Mountains are Plains" is a loop broken by timestamp. Until
	# then every writer ran before every reader, so a Conversion older than
	# a Blanket of Night ("each land is a Swamp IN ADDITION") still undid
	# the Blanket's Swamp on a Mountain, which CR 613.7 does not.
	#
	# TIMESTAMP ORDER otherwise (CR 613.7) — and since the Mirage bug pass
	# (0.50.11) that is ONE list: the battlefield statics (their source's
	# timestamp), the FLOATING ones a resolved spell left behind (Vision
	# Charm's "Forests become Islands until end of turn", stamped as it
	# resolved) and the statics of spells on the stack. The floating ones
	# used to run after every battlefield static whatever their age, so a
	# Blanket of Night cast AFTER the Charm was undone by it, and the
	# Forest was an Island where CR 613.7 makes it an Island Swamp.
	#
	# SIMPLIFIED (docs/ROADMAP.md, "Simplified layers"): CR 613.8 is asked
	# of the board (the other effect tried in place) for the land retypers
	# and the silencers only; the other writers and readers of layer 4,
	# layers 5 and 6 and layer 7b compare what their statics DECLARE they
	# read and write ([member StaticAbility.dependency_reads] — a static
	# that declares nothing writes everything of its layer and reads
	# nothing), so a new static that reads without declaring it is missed;
	# every one in the pool declares (campaign 2026-12-18, a census test).
	# Three orders stand by construction because no pair of cards in the
	# pool reaches a different answer (tests/unit/test_c1218o_olayer_*):
	# the land retypers go before every other layer-4 effect (the one
	# effect a retyper depends on, Soul Sculptor ending a land's land type,
	# also strips all the retyper wrote); a characteristic-defining P/T
	# (7a) shares the 7b clock (its object is older than every 7b effect
	# that can reach it, and Humility removes it first); and layer 1 is
	# the copy itself, the newest last, with Volrath's Shapeshifter's text
	# derived first ([method _graveyard_top_copies]). Layer 2 is a
	# timestamp list run to a fixed point (engine/core/control_layers.gd),
	# and the 7c pass walks entry order because additions commute. See
	# [LayerDependency].
	var land_entries := _land_type_entries(type_sources)
	var land_reader := false
	for entry in land_entries:
		if entry["ability"].reads_land_types or (entry.has("live") \
				and (entry["source"] as CardInstance).is_land()):
			land_reader = true
			break
	if land_reader and land_entries.size() > 1:
		LayerDependency.run(land_entries, _land_type_depends.bind(game),
			_apply_land_type.bind(game))
	else:
		for entry in land_entries:
			_apply_land_type(entry, game)
	# 2a-2 — LAYER 4, the rest: animations that ADD a type ("all Swamps
	# are 1/1 creatures"), reading the board the retypers just settled, and
	# since Pack 10 the type changes that SET one ([member _type_changes]),
	# all on one timestamp clock ([method _layer_four_writers]) — with the
	# statics that decide by CARD TYPE whom they affect (Opalescence), which
	# wait for every one of those that may change a card type (CR 613.8a,
	# [method _layer_four_readers]).
	_layer_four_writers(game, type_sources)
	# The 1997 tapped-artifact rule, JUDGED AGAIN now that layer 4 has
	# settled (gap review 2026-11-10, r2-6): an artifact a static made a
	# creature (Animate Artifact on a tapped Meekstone) is an artifact
	# creature, and those are excepted. Only lifted, never raised: a mark
	# raised here would stop the later halves of a layer-4 effect that has
	# already applied.
	if game.rules.tapped_artifacts_stop:
		for inst in battlefield:
			if inst.cur_statics_suspended and inst.is_creature():
				inst.cur_statics_suspended = false

	# Pass 2a4: COLOUR changes (CR 613 layer 5) — after every type change
	# and before the anthems, which read colour (Bad Moon must see a
	# Touch-of-Darkness'd bear, and Kormus Bell's black Swamps). INDEFINITE
	# changes ride on CardInstance.color_override and were already restored
	# in pass 1; these are the floating until-end-of-turn ones, applied in
	# creation order so the last spell cast wins — and, since Pack 8, the
	# layer-5 STATICS (Celestial Dawn, Kormus Bell's black) among them in
	# timestamp order ([method _layer_five]), with the indefinite ones
	# applied again at their own stamps beside them (the bug campaign c12,
	# h3-5). BEFORE the silencers (gap review 2026-11-10, r2-1): layer 5
	# precedes layer 6, so a permanent that loses its abilities still paints.
	_layer_five(game)

	# 2a5 — LAYER 6's DEPENDENCY HALF of every "loses all abilities"
	# (Titania's Song's removal, Humility): it applies to what layer 4 left a
	# creature (Living Lands' Forests, an animated Mishra's Factory, the
	# artifacts the Song's own layer-4 half animated), and a source it
	# silences contributes nothing in layers 6 and 7 — CR 613.8a: removing an
	# ability changes the existence of that ability's effect, so the remover
	# goes first whatever the timestamps. WHAT it removes, and when, is the
	# timestamped strip in [method _layer_six].
	_silence_pass(game, type_sources)

	# Pass 2b: LAYER 7a/7b IN TIMESTAMP ORDER (CR 613.4a-b, 613.7) — the
	# static base-P/T setters (Nightmare's characteristic-defining ability,
	# Humility's 1/1, the mass animations' 1/1), the floating ones (Island of
	# Wak-Wak, Singing Tree, Sorceress Queen) and an animation's P/T
	# (Mishra's Factory's 2/2), on one clock: a Factory animated after
	# Humility is a 2/2, one animated before it a 1/1. Before Pack 9 the
	# floating sets simply ran after every static, which is the same answer
	# whenever no static setter reaches other permanents. See
	# [method _layer_seven_b].
	_layer_seven_b(game, static_sources)

	# Pass 2b4: LAYER 6 WHOLE, IN TIMESTAMP ORDER (CR 613.6, 613.7) — the
	# ability grants and the ability losses, floating and printed alike.
	# It sits HERE, in front of every layer-7 pass, for two reasons and both
	# are CR 613's own: 613.1 puts layer 6 before layer 7, and a continuous
	# effect that modifies the RULES rather than an object (Moat's
	# "creatures without flying can't attack", applied with the 7c statics
	# below) has to read the abilities every layer settled. Before
	# 2026-09-11 this ran at the very END of the pipeline, which put every
	# static grant ahead of every floating loss AND left a Flight invisible
	# to the Moat that entered before it.
	_layer_six(game)
	# Pack 9 E5 — a characteristic-defining P/T that COUNTS an ability
	# (Dauthi Warlord's "creatures with shadow"): layer 7a, which CR 613.1
	# puts after layer 6, so it reads the grants and losses just settled.
	# A 7b setter is still the later sublayer, so when one of those ran the
	# 7b list is applied again after it (absolute writes: idempotent).
	if _cda_readers_pass(game, static_sources):
		_layer_seven_b(game, static_sources)

	# Pass 2c: COUNTERS (layer 7d) — BEFORE the general statics, because a
	# static that READS power (Meekstone's "creatures with power 3 or
	# greater") must see the counters a Clockwork Beast entered with. The
	# 7b setters already ran, so nothing can wipe them, and the layer-7c
	# anthems below are additive and commute with them.
	# Counter KINDS are parsed from their names ("+1/+1", "-0/-2",
	# "+1/+0"), so any P/T counter a card invents just works.
	for inst in battlefield:
		for kind in inst.counters:
			var delta := parse_pt_counter(kind)
			if delta == Vector2i.ZERO:
				continue
			var n: int = inst.counters[kind]
			inst.cur_power += delta.x * n
			inst.cur_toughness += delta.y * n

	# LAYER 7c ADDS, AND ADDITIONS COMMUTE (campaign 2026-12-18, the
	# ledger's duel-007 L4): every P/T this pass writes — an anthem, an
	# Aura's bonus — is a "+N/+N", like the floating pumps below and the
	# counters above, so the entry order this walk follows cannot change a
	# power or a toughness (tests/unit/test_c1218o_olayer_layers_seven_two_one.gd).
	# What SETS one is 7b, what READS one waits for pass 5; the rules
	# effects beside them (CR 613.10) keep this walk's order.
	for inst in static_sources:
		var silenced := inst.cur_abilities_silenced
		if silenced and not _started.has(inst.id):
			continue   # a silencer reached it in the silence pass (2a5)
		for ability in inst.data.static_abilities:
			if silenced and not _continues(inst, ability):
				continue   # Pack 10 E3: only a started effect goes on (CR 613.6)
			# The silencers ran in 2a5; they do not run again here,
			# and neither does a layer-6 grant — pass 2c-0 above took it.
			# A static that READS a power waits for pass 5, below; a
			# layer-5 colour changer already ran in [method _layer_five].
			if not ability.sets_base_pt and not ability.changes_types \
					and not ability.changes_abilities \
					and not ability.silences_abilities \
					and not ability.reads_pt and not ability.changes_colors \
					and not _tap_suspended(inst, ability):
				ability.apply.call(game, inst)
	_floating_statics_pass(game, _StaticPass.REST)

	# Pass 3: floating until-EOT effects, in creation order. The P/T half
	# only (CR 613 layer 7c) — a pump's KEYWORDS are layer 6 and go into the
	# timestamped pass below with the grants and the losses.
	for fx in _floating:
		var inst := game.find_instance(fx.instance_id)
		if inst == null or inst.zone != Mtg.Zone.BATTLEFIELD or inst.phased_out:
			continue  # target left the battlefield; effect does nothing
		inst.cur_power += fx.power
		inst.cur_toughness += fx.toughness

	# (Floating RAMPAGE grants — Rapid Fire, the biggest wins, see
	# [member _rampage_grants] — are applied in [method _layer_six] since
	# Pack 9 E5, on the layer-6 clock that Humility's strip runs on.)

	# Pass 3a3: floating BLOCK RESTRICTIONS (Tower of Coireall) — the same
	# list the static "can't be blocked except by …" effects write into.
	for restriction in _block_restrictions:
		var restricted := game.find_instance(restriction.instance_id)
		if restricted == null or restricted.zone != Mtg.Zone.BATTLEFIELD or restricted.phased_out:
			continue
		restricted.cur_block_restrictions.append({
			"desc": restriction.desc, "filter": restriction.filter,
		})

	# (GRANTED ACTIVATED ABILITIES — Life Matrix, mostly durationless — and
	# floating PROTECTION grants are CR 613 layer 6 and, since Pack 9 E5,
	# applied in [method _layer_six] in timestamp order: Humility removes a
	# grant made before it and keeps one made after it. A granted ability
	# is appended to the live list exactly as a static grant would be, so
	# it is activated and paid for like a printed one.)

	# Pass 3a4: floating DAMAGE IMMUNITIES (Silhouette) — into the same
	# per-instance list the statics write (Argothian Pixies, Wall of Vapor).
	for immunity in _damage_immunities:
		var guarded := game.find_instance(immunity.instance_id)
		if guarded == null or guarded.zone != Mtg.Zone.BATTLEFIELD \
				or guarded.phased_out:
			continue
		guarded.cur_damage_immunity.append({
			"desc": immunity.desc, "filter": immunity.filter,
		})

	# Pass 3c: floating COMBAT-damage preventions (Lady Evangela, Horn of
	# Deafening) — the same instance flags Gaseous Form's static sets.
	for shield in _combat_prevention:
		var shielded := game.find_instance(shield.instance_id)
		if shielded == null or shielded.zone != Mtg.Zone.BATTLEFIELD or shielded.phased_out:
			continue
		if shield.dealt:
			shielded.cur_prevent_combat_damage_dealt = true
		if shield.taken:
			shielded.cur_prevent_combat_damage_taken = true
		if shield.get("all_damage", false):
			shielded.cur_prevent_all_damage_dealt = true
		if shield.get("all_damage_taken", false):
			shielded.cur_prevent_all_damage_taken = true

	# Pass 4: P/T SWITCHES (CR 613.4e) — the last sublayer, applied after
	# every other power/toughness modification, in creation order.
	for sw in _switches:
		var inst := game.find_instance(sw.instance_id)
		if inst == null or inst.zone != Mtg.Zone.BATTLEFIELD or inst.phased_out:
			continue
		var p := inst.cur_power
		inst.cur_power = inst.cur_toughness
		inst.cur_toughness = p

	# Pass 5: the statics that READ a live power or toughness — CR 613.8's
	# dependency one layer up from the retyper waves of pass 2a-1. Meekstone
	# ("creatures with power 3 or greater don't untap"), Orgg and Goblin
	# Mutant ("can't attack if the defending player controls an untapped
	# creature with power 3 or greater") ask a question ABOUT a power, so
	# every layer that writes one — the setters, the counters, the anthems,
	# the floating pumps and the switches above — has to be finished first.
	# In the anthem pass the answer depended on which permanent entered
	# first, and no entry order could have shown them a Giant Growth at all.
	for inst in static_sources:
		if inst.cur_abilities_silenced:
			continue
		for ability in inst.data.static_abilities:
			if ability.reads_pt and not _tap_suspended(inst, ability):
				ability.apply.call(game, inst)
	_floating_statics_pass(game, _StaticPass.PT_READERS)
	# Characteristic definitions work in every zone. Ordinary battlefield
	# statics must not run here: a lord in hand grants no battlefield bonus.
	# Only the cards that carry one are walked ([method definition_holders],
	# gap review 2026-11-10, r2-8) — the libraries are most of the game's
	# cards and almost none of them has a definition.
	for card in _definition_index(game):
		if card.zone != Mtg.Zone.BATTLEFIELD \
				and card.data.characteristic_definition.is_valid() \
				and is_same(game._instances.get(card.id, null), card):
			card.data.characteristic_definition.call(game, card)
	# Layer 5 OUTSIDE the battlefield (Celestial Dawn) — one test on a
	# board without it; see [method _offzone_colors].
	_offzone_colors(game)

	# These replacements change mana PRODUCTION, not land subtypes or the
	# abilities a land has. Each applicable final color is an equivalent
	# ordering choice under CR 616.1; the UI and mana planner see the same
	# variants. Costs, restrictions, amounts and side effects are preserved.
	for inst in battlefield:
		if not inst.is_land(): continue
		var colors := inst.cur_land_mana_replacements.duplicate()
		var deep := game.players[inst.controller_id].land_mana_becomes
		if deep != 0 and not colors.has(deep): colors.append(deep)
		if colors.is_empty() and inst.cur_land_mana_recolors.is_empty(): continue
		var replaced: Array[ManaAbility] = []
		for ability in inst.cur_mana_abilities:
			if not ability.taps_source:
				replaced.append(ability)
				continue
			if colors.is_empty():
				replaced.append_array(_recolored_alone(inst, ability))
				continue
			# Contamination's "and amount" (Pack 10 E8): fixed in every variant.
			var type_last := _type_last_reachable(inst, ability, colors)
			if type_last:
				for color in colors: replaced.append(ability.forcing_color(color, color == deep and not inst.cur_land_mana_replacements.has(color), false, ManaAbility.land_fixed_amount(inst, color)))
			replaced.append_array(_recolored_last(inst, ability, colors, deep, type_last))
		inst.cur_mana_abilities = replaced

	# THE WARDS' PROTECTION (CR 702.16), merged after every other source of
	# protection has written its share: what `cur_protection` holds by now
	# is the protection the Wards' "This effect doesn't remove this Aura"
	# does NOT cover, and the aura-vs-protection state-based action needs
	# it apart (CardInstance.protection_apart_from). The grants themselves
	# are booked in layer 6 at each Ward's timestamp (Pack 9 F), where a
	# later "loses all abilities" clears them ([method _strip_abilities]);
	# only the MERGE waits for the end, which changes no order.
	for inst in battlefield:
		if inst.cur_aura_protection.is_empty():
			continue
		inst.cur_protection_unwarded = inst.cur_protection
		for mask in inst.cur_aura_protection.values():
			inst.cur_protection |= int(mask)

	# LAST: FLANKING (CR 702.25a-b) — one trigger per instance, counted off
	# the keyword list every layer above has settled (printed, granted,
	# lost). See [Flanking].
	Flanking.synthesise(battlefield, flanking_trigger)


# ------------------------------------------------- Pack 9 E5: layers --

## The silencers ("loses all abilities") the silence pass ran THIS
## recalculation, as {ts, victims: Array[CardInstance]}: what each removed
## and at what timestamp, for [method _layer_six] to strip in order.
## DERIVED — rebuilt by every [method recalculate], never journaled.
var _silence_strips: Array[Dictionary] = []


## Run every silencer ("loses all abilities" — Humility, Titania's Song's
## removal) after layers 4 and 5: live, floating and functioning-on-the-
## stack alike, in timestamp order (CR 613.7) — and in DEPENDENCY order
## (CR 613.8, campaign 2026-12-10, [LayerDependency]): a LIVE silencer
## whose own source another silencer would reach depends on that one
## ([method _silencer_depends], asked by trying it) and applies after it,
## by which time it has nothing left to apply — two that reach each other
## (two Humilities Opalescence made creatures) are a loop and the older
## wins (CR 613.8b). A floating silencer (Soul Sculptor's "loses all
## abilities until ...", the lingering Song's removal) or one functioning
## from the stack can never lose its own ability, so it never waits; it
## used to run before every live one by construction, which is the same
## answer wherever it reaches one. The exception is the later half of an
## effect that started in layer 4 (CR 613.6): the Song's removal still
## reaches the artifacts its type half animated after a Humility humbled
## the Song, so it depends on nothing.
func _silence_pass(game: MtgGame, type_sources: Array[CardInstance]) -> void:
	var which := _StaticPass.SILENCE
	var entries: Array[Dictionary] = []
	for inst in type_sources:
		for ability in inst.data.static_abilities:
			if ability.silences_abilities and _runs_in(ability, which) \
					and not _tap_suspended(inst, ability):
				entries.append({"ts": inst.order_timestamp(), "i": entries.size(),
					"source": inst, "ability": ability, "live": true})
	for spell in _stack_sources:   # statics functioning on the stack (CR 611.3)
		for stacked in spell.data.stack_static_abilities:
			if _runs_in(stacked, which):
				entries.append({"ts": _timestamp + 1, "i": entries.size(),
					"source": spell, "ability": stacked})
	for entry in _floating_statics:
		var floater: StaticAbility = entry["ability"]
		if _runs_in(floater, which):
			entries.append({"ts": int(entry.get("ts", 0)), "i": entries.size(),
				"source": entry["source"], "ability": floater})
	if entries.is_empty():
		return
	var battlefield: Array[CardInstance] = game.all_battlefield()
	if entries.size() == 1:
		_apply_silencer(entries[0], game, battlefield)
		return
	entries.sort_custom(_by_timestamp_then_entry)
	LayerDependency.run(entries, _silencer_depends.bind(game, battlefield),
		_apply_silencer.bind(game, battlefield))


## Apply one silencer entry of [method _silence_pass] — unless it is live
## and its own source has lost its abilities, and it is not the later half
## of an effect that started already (CR 613.6, [method _continues]).
func _apply_silencer(entry: Dictionary, game: MtgGame,
		battlefield: Array[CardInstance]) -> void:
	var source: CardInstance = entry["source"]
	if entry.has("live") and source.cur_abilities_silenced \
			and not _continues(source, entry["ability"]):
		return
	_run_silencer(game, battlefield, entry["ability"], source, int(entry["ts"]))
	_note_started(source, entry["ability"])


## CR 613.8a, ASKED OF THE BOARD: would silencer [param b] remove the
## abilities of live silencer [param a]'s source — the existence of
## [param a]'s effect? [param b] is tried ([method _silencer_victims], which
## puts every flag back). A floating or stacked [param a], one whose source
## is silent already, and the later half of a started effect (CR 613.6)
## depend on nothing; a live [param b] whose source is silent applies
## nothing.
func _silencer_depends(a: Dictionary, b: Dictionary, game: MtgGame,
		battlefield: Array[CardInstance]) -> bool:
	if not a.has("live"):
		return false
	var source: CardInstance = a["source"]
	if source.cur_abilities_silenced or _continues(source, a["ability"]):
		return false
	var other: CardInstance = b["source"]
	if b.has("live") and other.cur_abilities_silenced \
			and not _continues(other, b["ability"]):
		return false
	return _silencer_victims(game, battlefield, b["ability"], other, false).has(source)


## Apply one silencer and note WHOM it silenced. A silencer's callback says
## so by raising [member CardInstance.cur_abilities_silenced] — the contract
## Titania's Song has always had — so the flags already up (an earlier
## silencer, a face-down permanent) are lowered for the call and restored
## after it: a permanent two silencers reach is stripped at BOTH
## timestamps, and the later one is what a grant must beat.
func _run_silencer(game: MtgGame, battlefield: Array[CardInstance],
		ability: StaticAbility, source: CardInstance, ts: int) -> void:
	var victims := _silencer_victims(game, battlefield, ability, source, true)
	if not victims.is_empty():
		_silence_strips.append({"ts": ts, "victims": victims})


## Whom silencer [param ability] of [param source] reaches on
## [param battlefield]: the flags already up are lowered for the call, the
## callback raises its victims', and the flags are put back — the victims'
## left up when [param keep] (the silencer applied), lowered again when not
## (the silencer only TRIED, [method _silencer_depends]).
static func _silencer_victims(game: MtgGame, battlefield: Array[CardInstance],
		ability: StaticAbility, source: CardInstance, keep: bool) -> Array[CardInstance]:
	var already: Array[CardInstance] = []
	for inst in battlefield:
		if inst.cur_abilities_silenced:
			already.append(inst)
			inst.cur_abilities_silenced = false
	ability.apply.call(game, source)
	var victims: Array[CardInstance] = []
	for inst in battlefield:
		if inst.cur_abilities_silenced:
			victims.append(inst)
			if not keep:
				inst.cur_abilities_silenced = false
	for inst in already:
		inst.cur_abilities_silenced = true
	return victims


## "LOSES ALL ABILITIES" at one moment of layer 6 (CR 613.1f): every ability
## [param inst] has right now — what [method CardInstance.reset_characteristics]
## restored from its printed text and every grant applied before this
## point of [method _layer_six] — is removed. The printed STATIC abilities
## are not in a list; [member CardInstance.cur_abilities_silenced] (raised
## by the silence pass) is what keeps them, and the printed triggers, from
## doing anything. A grant applied after this call survives.
func _strip_abilities(inst: CardInstance) -> void:
	if inst.zone != Mtg.Zone.BATTLEFIELD or inst.phased_out:
		return
	inst.cur_keywords.clear()
	inst.cur_landwalk.clear()
	inst.cur_rampage = 0
	inst.cur_protection = 0
	# A Ward's protection booked so far (Pack 9 F: the Wards' grant is a
	# layer-6 static at the Aura's timestamp) — merged into cur_protection
	# only at the end of the pass, so it is removed here or not at all.
	inst.cur_aura_protection.clear()
	inst.cur_bands_with.clear()
	inst.cur_shroud = false
	inst.cur_blocks_shadow = false
	inst.cur_cant_be_blocked_by.clear()
	inst.cur_cant_block_power_ge = 0
	inst.cur_cant_be_blocked_by_power_ge = 0
	inst.cur_extra_blocks = 0
	# Menace-style "can't be blocked except by two or more" granted EARLIER
	# (Imposing Visage, Goblin War Drums — layer-6 grants since campaign
	# fix-cards w3-7) goes with every other ability (campaign fix-engine,
	# relayed for fix-cards).
	inst.cur_min_blockers = 1
	inst.cur_mana_abilities.clear()
	inst.cur_activated_abilities.clear()
	inst.cur_triggered_abilities.clear()
	# The DURATIONLESS grants (Cocoon's flying, Rainbow Knights'
	# protection) were merged by reset_characteristics, ahead of every
	# layer-6 entry — but each is an effect with its own timestamp (CR
	# 613.7, Pack 9 bug pass h4-4): one made after the LAST strip that
	# reaches this permanent is put back. (Comparing against the last strip
	# at every strip gives the same end state: a later strip clears and
	# re-applies again.)
	if not inst.added_keywords.is_empty() or inst.added_protection != 0:
		_restore_newer_durationless_grants(inst)


## The timestamp of the newest "loses all abilities" that strips
## [param inst] this recalculation ([member _silence_strips]), -1 for none.
## A grant stamped later survives it (CR 613.7) — read for the abilities an
## engine rule carries for a card (MtgGame.glyph_holds).
func last_strip_of(inst: CardInstance) -> int:
	var last := -1
	for strip in _silence_strips:
		if int(strip["ts"]) > last and (strip["victims"] as Array).has(inst):
			last = int(strip["ts"])
	return last


## Pack 9 bug pass (h4-4): put back on [param inst] the durationless grants
## ([member CardInstance.added_keywords] / [member
## CardInstance.added_protection]) stamped later than the newest silencer
## that strips it this recalculation ([member _silence_strips]). Removed
## permanent losses ([member CardInstance.removed_keywords]) stay removed.
func _restore_newer_durationless_grants(inst: CardInstance) -> void:
	var last_strip := -1
	for strip in _silence_strips:
		if int(strip["ts"]) > last_strip and (strip["victims"] as Array).has(inst):
			last_strip = int(strip["ts"])
	for k in inst.added_keywords:
		if int(inst.added_keyword_stamps.get(k, -1)) > last_strip \
				and not inst.cur_keywords.has(k) and not inst.removed_keywords.has(k):
			inst.cur_keywords.append(k)
	for color in inst.added_protection_stamps:
		if (inst.added_protection & int(color)) != 0 \
				and int(inst.added_protection_stamps[color]) > last_strip:
			inst.cur_protection |= int(color)


## CR 613.4b, LAYER 7b IN TIMESTAMP ORDER (CR 613.7): every static flagged
## [method StaticAbility.setting_base_pt] (its source's
## [member CardInstance.layer_timestamp]; floating and stack statics as
## elsewhere), every floating base-P/T set ([member _base_pt]) and the P/T
## half of every animation ([member _animations], whose type half already
## ran in pass 1). An entry made before Pack 9 carried no stamp: a floating
## set then sorts after every static and an animation before them, which
## is where the old passes put them. A characteristic-defining setter that
## READS an ability waits for [method _cda_readers_pass].
##
## 7a ON THE 7b CLOCK (CR 613.4a; the ledger's duel-007 L3, campaign
## 2026-12-18). A characteristic-defining P/T (Nightmare's Swamps) is a
## setter at its own object's timestamp, so it goes before every 7b effect
## that can reach that object in the pool: a floating set (Sorceress Queen,
## Island of Wak-Wak) has to target the object and is newer, and the 7b
## statics that reach other permanents either come with "loses all
## abilities" (Humility, which removes the definition first) or reach only
## lands, enchantments and noncreature artifacts, none of which defines its
## own P/T. A pass of its own would change no answer; the pins are in
## tests/unit/test_c1218o_olayer_layers_seven_two_one.gd.
func _layer_seven_b(game: MtgGame, static_sources: Array[CardInstance],
		sorted := false) -> void:
	# THE COMMON BOARD: no floating setter, no animation, nothing on the
	# stack or floating — the live setters alone, in battlefield order,
	# which IS timestamp order (a permanent is stamped as it enters, and
	# the order is append-on-entry). No list built on the hot path. A setter
	# that breaks that — an Aura attached or moved after it entered (CR
	# 613.7e, [method CardInstance.order_timestamp]) or one that declares a
	# read of P/T (CR 613.8) — sends the pass round again, sorted: the
	# setters write absolute values, so the second round's order is the
	# one that stands (campaign 2026-12-10).
	if not sorted and _animations.is_empty() and _base_pt.is_empty() \
			and _floating_statics.is_empty() and _stack_sources.is_empty():
		var again := false
		for inst in static_sources:
			var quiet := inst.cur_abilities_silenced
			if quiet and not _started.has(inst.id):
				continue
			for ability in inst.data.static_abilities:
				if quiet and not _continues(inst, ability):
					continue   # Pack 10 E3: CR 613.6
				if ability.sets_base_pt and not ability.changes_types \
						and not ability.changes_abilities \
						and not ability.silences_abilities \
						and not ability.reads_abilities \
						and not _tap_suspended(inst, ability):
					ability.apply.call(game, inst)
					if inst.attachment_timestamp >= 0 \
							or not ability.dependency_reads.is_empty():
						again = true
		if again:
			_layer_seven_b(game, static_sources, true)
		return
	var entries: Array[Dictionary] = []
	for inst in static_sources:
		var quiet := inst.cur_abilities_silenced
		if quiet and not _started.has(inst.id):
			continue
		for ability in inst.data.static_abilities:
			if quiet and not _continues(inst, ability):
				continue   # Pack 10 E3: CR 613.6
			if ability.sets_base_pt and _runs_in(ability, _StaticPass.BASE_PT) \
					and not _tap_suspended(inst, ability):
				entries.append({"ts": inst.order_timestamp(), "i": entries.size(),
					"static": ability, "source": inst})
	for entry in _floating_statics:
		var floater: StaticAbility = entry["ability"]
		if _runs_in(floater, _StaticPass.BASE_PT):
			entries.append({"ts": int(entry.get("ts", 0)), "i": entries.size(),
				"static": floater, "source": entry["source"]})
	for spell in _stack_sources:   # statics functioning on the stack (CR 611.3)
		for stacked in spell.data.stack_static_abilities:
			if _runs_in(stacked, _StaticPass.BASE_PT):
				entries.append({"ts": _timestamp + 1, "i": entries.size(),
					"static": stacked, "source": spell})
	for animation in _animations:
		entries.append({"ts": int(animation.get("ts", -1)), "i": entries.size(),
			"animation": animation})
	for setter in _base_pt:
		entries.append({"ts": int(setter.get("ts", _timestamp + 1)), "i": entries.size(),
			"base_pt": setter})
	if entries.is_empty():
		return
	if entries.size() > 1:
		entries.sort_custom(_by_timestamp_then_entry)
		if _declares_reads(entries):   # CR 613.8, by declaration
			entries.assign(LayerDependency.order(entries, _declared_depends.bind(_PT_KEYS)))
	for entry in entries:
		if entry.has("static"):
			entry["static"].apply.call(game, entry["source"])
		elif entry.has("animation"):
			var animation: Dictionary = entry["animation"]
			var body := game.find_instance(int(animation["instance_id"]))
			if body == null or body.zone != Mtg.Zone.BATTLEFIELD or body.phased_out:
				continue
			body.cur_power = int(animation["set_power"])
			body.cur_toughness = int(animation["set_toughness"])
		else:
			var setter: Dictionary = entry["base_pt"]
			var target := game.find_instance(int(setter["instance_id"]))
			if target == null or target.zone != Mtg.Zone.BATTLEFIELD or target.phased_out:
				continue
			if setter["set_power"]:
				target.cur_power = int(setter["power"])
			if setter["set_toughness"]:
				target.cur_toughness = int(setter["toughness"])


## CR 613.4a AFTER LAYER 6: the base-P/T statics flagged
## [method StaticAbility.reading_abilities] — a characteristic-defining
## ability that COUNTS an ability ("the number of creatures on the
## battlefield with shadow", Dauthi Warlord). Layer 6 precedes layer 7, so
## the count includes a creature that gained the ability this turn and
## leaves out one that lost it. Returns whether any ran (the caller then
## re-applies layer 7b over it).
func _cda_readers_pass(game: MtgGame, static_sources: Array[CardInstance]) -> bool:
	var entries: Array[Dictionary] = []
	for inst in static_sources:
		var quiet := inst.cur_abilities_silenced
		if quiet and not _started.has(inst.id):
			continue
		for ability in inst.data.static_abilities:
			if quiet and not _continues(inst, ability):
				continue   # Pack 10 E3: CR 613.6
			if ability.reads_abilities and ability.sets_base_pt \
					and _runs_in(ability, _StaticPass.BASE_PT_READERS) \
					and not _tap_suspended(inst, ability):
				entries.append({"ts": inst.order_timestamp(), "i": entries.size(),
					"static": ability, "source": inst})
	for entry in _floating_statics:
		var floater: StaticAbility = entry["ability"]
		if _runs_in(floater, _StaticPass.BASE_PT_READERS):
			entries.append({"ts": int(entry.get("ts", 0)), "i": entries.size(),
				"static": floater, "source": entry["source"]})
	for spell in _stack_sources:
		for stacked in spell.data.stack_static_abilities:
			if _runs_in(stacked, _StaticPass.BASE_PT_READERS):
				entries.append({"ts": _timestamp + 1, "i": entries.size(),
					"static": stacked, "source": spell})
	if entries.is_empty():
		return false
	if entries.size() > 1:
		entries.sort_custom(_by_timestamp_then_entry)
	for entry in entries:
		entry["static"].apply.call(game, entry["source"])
	return true


## CR 613.2 / 707.2 — LAYER 1, "has the full text of the top creature card
## of your graveyard" ([method CardData.with_graveyard_top_copy], Volrath's
## Shapeshifter). For each such permanent: the top card of its
## CONTROLLER's graveyard is a creature card → its definition becomes that
## card's plus the printed extra ability ([method
## CardData.graveyard_top_copy_of]); otherwise its own. The swap is IN
## PLACE — not a zone change (CR 400.7 does not apply): the object keeps its
## id, counters, damage, tapped state, summoning sickness, controller and
## timestamp, and nothing enters. Only a CHANGE is written (journaled, so
## a search rewinds it) and marks the battlefield indexes stale, so the
## next [method MtgGame.all_battlefield] rebuilds the trigger, static and
## state-based-action watch lists from the new text (the legend rule sees a
## legendary name).
##
## Whose derivation is it? The derived definition names its holder
## ([member CardData.graveyard_top_holder]); another object holding it
## (a Clone or a Vesuvan Doppelganger copied the shifted body) holds plain
## copiable values and follows nothing (CR 707.2). A copy of the UNshifted
## printed card has the ability itself and follows ITS controller's
## graveyard. A phased-out permanent is left as it is.
##
## LAYER 1's ORDER (the ledger's duel-007 L4, campaign 2026-12-18). Every
## other copy effect of the pool (Clone, Copy Artifact, Vesuvan
## Doppelganger, Unstable Shapeshifter) REPLACES the copiable values once
## ([method MtgGame.become_copy]), so the newest is the one that stands —
## CR 613.7's order. The text derived here is the one layer-1 effect that
## applies beside another, and it depends on it (it exists only on the
## values a copy gave, CR 613.8a): it is derived first in every pass from
## whatever values the object holds, and a later copy that brings no such
## ability ends it for good.
##
## A Shapeshifter that used a licid's text and is an Aura (bug pass
## 2026-10-06, CR 611.2c): the text changes UNDER the licid effect — the
## values beneath it ([member CardData.licid_base]) are what is compared
## and replaced, and the Aura is derived again from the new ones ([method
## MtgGame.licid_rewrite]), still attached, its end action kept.
func _graveyard_top_copies(game: MtgGame) -> void:
	var swapped := false
	for inst in game.all_battlefield():
		var current: CardData = inst.data
		var values: CardData = current.licid_base if current.licid_base != null else current
		var base: CardData = values
		var holds := values.graveyard_top_holder == inst.id \
			and values.graveyard_top_base != null
		if holds:
			base = values.graveyard_top_base
		if base.graveyard_top_copy == null or inst.phased_out:
			continue
		var wanted: CardData = base
		var grave: Array = game.players[inst.controller_id].graveyard
		if not grave.is_empty():
			var top: CardInstance = grave[grave.size() - 1]
			if top.data.is_creature():
				if holds and values.graveyard_top_source == top.data:
					continue   # the same card is still on top
				wanted = base.graveyard_top_copy_of(top.data, inst.id)
		if wanted == values:
			continue
		wanted = game.licid_rewrite(inst, wanted)
		# A new name or a new legendariness is a new legend from NOW for the
		# 1997 legend rule (the owner's ruling of 2026-10-21, [method
		# MtgGame.legend_since]): a Shapeshifter that takes the text of a
		# legend already in play has been that legend the shorter time.
		var renamed: bool = wanted.card_name != inst.data.card_name \
			or (wanted.supertypes & Mtg.Supertype.LEGENDARY) \
				!= (inst.data.supertypes & Mtg.Supertype.LEGENDARY)
		if journal != null:
			journal.record(inst, &"data", inst.data)
		inst.data = wanted
		if renamed:
			game.note_identity_change(inst)
		swapped = true
		game.log_line("%s now has the text of %s" % [
			inst.printed_data.card_name, wanted.card_name], inst)
	if swapped:
		game._battlefield_changed()


# ------------------------------------------------ Pack 10 E3: layers --

## CR 613.6: note that [param ability] of [param source] has RUN in an early
## layer this recalculation, so its other keyed halves keep applying after
## [param source] loses its abilities ([member _started]).
func _note_started(source: CardInstance, ability: StaticAbility) -> void:
	if ability.part_key == &"" or source == null:
		return
	var keys: Dictionary = _started.get(source.id, {})
	if not keys.has(ability.part_key):
		keys[ability.part_key] = {}
	_started[source.id] = keys


## CR 613.6 — "it will continue to be applied to the same set of objects".
## The first half of a keyed effect (its layer-4 type, [method
## StaticAbility.part_of]) names each object it applies to, as it applies;
## the later halves ask [method locked_in] instead of deciding again — so
## Titania's Song removes the abilities of, and sizes, exactly the artifacts
## it animated, and Kormus Bell paints and sizes exactly its Swamps. A later
## half whose first half did not run this recalculation (a tapped artifact
## under the 1997 rule, a face-down source) reaches nothing. DERIVED, in
## [member _started], rebuilt by every [method recalculate] (gap review
## 2026-11-10, r2-1/r2-4).
func lock_in(source: CardInstance, key: StringName, inst: CardInstance) -> void:
	if source == null or inst == null or key == &"":
		return
	var keys: Dictionary = _started.get(source.id, {})
	var objects: Dictionary = keys.get(key, {})
	objects[inst.id] = true
	keys[key] = objects
	_started[source.id] = keys


## Did the first half of [param source]'s effect [param key] apply to
## [param inst] this recalculation? See [method lock_in].
func locked_in(source: CardInstance, key: StringName, inst: CardInstance) -> bool:
	if source == null or inst == null:
		return false
	var keys: Dictionary = _started.get(source.id, {})
	var objects: Variant = keys.get(key, null)
	return objects is Dictionary and (objects as Dictionary).has(inst.id)


# ----------------- a land's mana, recoloured and replaced (campaign 2026-12-09) --
#
# HALL OF GEMSTONE BESIDE CONTAMINATION OR DEEP WATER (CR 616.1, 616.1f).
# Hall's "mana of the chosen color instead of any other COLOR" and
# Contamination's "{B} instead of any other type and amount" (or Deep
# Water's "{U} instead of any other type") replace the same production, and
# the land's controller orders them: the one applied LAST names the colour,
# and a fixed amount stands in either order. Hall applies only to coloured
# mana, so it can go first only on an ability that makes a colour; a
# replacement of every type makes the mana coloured, so Hall can always go
# after one. One variant per final colour, as for Deep Water and
# Contamination: the variant tapped IS the order chosen — the planner picks
# the one a bill needs and nobody is asked at a land tap. Contamination used
# to overwrite Hall's colour every time.

## [param ability] under the colours-only recolours alone (Hall of
## Gemstone): every colour it makes becomes the chosen one, colourless stays.
static func _recolored_alone(inst: CardInstance, ability: ManaAbility) -> Array[ManaAbility]:
	var out: Array[ManaAbility] = []
	if not ManaAbility.makes_color(ability):
		out.append(ability)
		return out
	for color in inst.cur_land_mana_recolors:
		out.append(ability.forcing_color(color, false, true))
	return out


## Can a replacement of every type ([param colors]) be the LAST one applied
## to [param ability]? Always without a recolour; with one, only when the
## recolour can go first — the ability makes a colour, or another
## replacement of every type makes it one.
static func _type_last_reachable(inst: CardInstance, ability: ManaAbility, colors: Array) -> bool:
	return inst.cur_land_mana_recolors.is_empty() or colors.size() > 1 \
		or ManaAbility.makes_color(ability)


## The variants with a recolour applied LAST, after the replacements of
## every type: the whole production becomes the chosen colour, at the fixed
## amount if one was fixed. Deep Water's ({U}, [param deep]) is its
## controller's alone, so a variant that only Deep Water made reachable is
## too. One per colour the replacements' own variants ([param type_last])
## do not already make.
static func _recolored_last(inst: CardInstance, ability: ManaAbility, colors: Array,
		deep: int, type_last: bool) -> Array[ManaAbility]:
	var out: Array[ManaAbility] = []
	var deep_only: bool = colors.size() == 1 and colors[0] == deep \
		and not inst.cur_land_mana_replacements.has(deep)
	for color in inst.cur_land_mana_recolors:
		if type_last and colors.has(color):
			continue
		out.append(ability.forcing_color(color, deep_only, false,
			ManaAbility.land_fixed_amount(inst, color)))
	return out


## The ids of the cards in the game whose card carries a characteristic
## definition (CR 604.3) — the cards the off-battlefield pass of [method
## recalculate] walks (gap review 2026-11-10, r2-8: it used to walk every
## card, libraries included, on every recalculation). A copy.
func definition_holders(game: MtgGame) -> Array:
	var ids: Array = []
	for card in _definition_index(game):
		ids.append(card.id)
	return ids


## The cards [method recalculate]'s off-battlefield pass walks, rebuilt
## first when the game's cards changed since they were listed. The cache is
## [cards, key]: key = [the game's next instance id, its number of cards, the
## newest card (or null)] — a new card bumps the id, a card gone for good
## lowers the count, and a rewind that hands an id out again hands it to a
## NEW object, so the newest differs; any of them rebuilds the list. A card
## counts when its current or its printed definition carries one; the pass
## asks again, of the current one and of the game still holding the card,
## as it calls it.
func _definition_index(game: MtgGame) -> Array[CardInstance]:
	var instances: Dictionary = game._instances
	var newest: Variant = instances.get(game._next_instance_id - 1, null)
	# has_meta first: get_meta with a null default reports an error.
	var cached: Variant = get_meta(_DEFINITION_INDEX) if has_meta(_DEFINITION_INDEX) else null
	if cached is Array:
		var key: Array = cached[1]
		if int(key[0]) == game._next_instance_id and int(key[1]) == instances.size() \
				and is_same(key[2], newest):
			return cached[0]
	var cards: Array[CardInstance] = []
	for id in instances:
		var card: CardInstance = instances[id]
		if card.data.characteristic_definition.is_valid() \
				or (card.printed_data != null
					and card.printed_data.characteristic_definition.is_valid()):
			cards.append(card)
	set_meta(_DEFINITION_INDEX, [cards, [game._next_instance_id, instances.size(), newest]])
	return cards


## Has a "loses all abilities" effect NEWER than [param stamp] (a value from
## [method next_timestamp]) reached [param inst] in this recalculation? For
## an ability a card grants through a floating static that writes a live
## field the layer-6 strip does not clear — Veiled Serpent's "can't attack
## unless defending player controls an Island" on
## [member CardInstance.cur_cant_attack]: a grant made at [param stamp] is
## removed by a Humility that arrived later and survives one that was
## there first (CR 613.7), exactly as [method _layer_six] treats a keyword.
## Answers from the silence passes onward (the layer-7 passes, the REST
## pass where such a static runs).
func ability_removed_since(inst: CardInstance, stamp: int) -> bool:
	for strip in _silence_strips:
		if int(strip["ts"]) > stamp and (strip["victims"] as Array).has(inst):
			return true
	return false


## Does [param ability] of the SILENCED [param source] still apply — is it
## one half of an effect whose other half already started (CR 613.6)?
func _continues(source: CardInstance, ability: StaticAbility) -> bool:
	if ability.part_key == &"":
		return false
	var keys: Dictionary = _started.get(source.id, {})
	return keys.has(ability.part_key)


## LAYER 4's writers after the land retypers: the type-changing statics
## (Living Lands, Kormus Bell, Animate Artifact's creature type, Titania's
## Song's), the floating and stack ones, and — Pack 10 E3 — the type changes
## that SET a card type ([member _type_changes]). With only live writers on
## the board this is the pass as it always ran (battlefield order, which is
## entry order). Otherwise every writer joins ONE list in timestamp order
## (CR 613.7), the animations' type half included (pass 1 added it already;
## adding it again at its own stamp is how an animation made AFTER a type
## change still adds its types, and one made before it is overwritten —
## adding a type twice changes nothing). A floating writer keeps its own
## age there (gap review 2026-11-10): the lingering Song, older than an
## Animate Artifact attached after it, still applies first.
##
## TITANIA'S SONG AND ANIMATE ARTIFACT (the gap review's Q2, CR 613.8b):
## each changes whether the other applies — the Aura's "as long as enchanted
## artifact isn't a creature", the Song's "each noncreature artifact" — a
## dependency loop, so they apply in timestamp order, which is this list's
## order: the older one wins. That is why the Song's type half is a writer
## here and not a card-type reader ([method _layer_four_readers]): nothing
## else in the pool makes a noncreature artifact a creature in layer 4 (Jade
## Statue, Karn and Xenic Poltergeist animate through [member _animations],
## pass 1, before every static).
##
## THE WRITERS THAT READ (campaign 2026-12-18, the ledger's duel-007 L2). A
## writer that decides by a TYPE whom it animates declares what it reads
## ([member StaticAbility.dependency_reads]: Kormus Bell's land Swamps,
## Living Lands' Forests, Living Plane's, Nature's Revolt's and Melting's
## lands, the Song's and Animate Artifact's creature-ness) and waits for
## every entry that writes it (CR 613.8a-b, [method _type_depends]) — the
## Song and the Aura still in a loop. Until then only the card-type readers
## waited: a Swamp Kormus Bell animated and Soul Sculptor made an enchantment
## was named by the older Bell first and stayed black, although it is no
## Swamp once the Sculptor applies (CR 205.1a). A writer that declares
## nothing reads nothing — it applies to what it is attached to or to one
## object (Transmogrifying Licid, Thran Forge, Arcum's Weathervane); the
## census in tests/unit/test_c1218o_olayer_layer_four.gd keeps the pool's
## statics classified. Such a writer that declares nothing still WRITES
## every type, so a declared reader waits for it whatever the timestamps:
## a FLOATING one says what it writes (Arcum's Weathervane: the snow
## supertype alone, so Melting and it go by timestamp — bug-fix campaign
## 2026-12-18, hduel-2), and tests/unit/test_c1218o_fduel_layer_four_floaters.gd
## keeps the floaters classified from the source.
func _layer_four_writers(game: MtgGame, type_sources: Array[CardInstance]) -> void:
	var readers := _layer_four_readers(type_sources)
	if readers.is_empty() and _type_changes.is_empty() and not _floating_writers() \
			and not _reattached(type_sources) and not _reading_writers(type_sources):
		for inst in type_sources:
			if inst.cur_abilities_silenced:
				continue
			for ability in inst.data.static_abilities:
				if _runs_in(ability, _StaticPass.TYPES) \
						and not _tap_suspended(inst, ability):
					ability.apply.call(game, inst)
					_note_started(inst, ability)
		return
	var entries: Array[Dictionary] = []
	for inst in type_sources:
		if inst.cur_abilities_silenced:
			continue
		for ability in inst.data.static_abilities:
			if _runs_in(ability, _StaticPass.TYPES) and not _tap_suspended(inst, ability):
				entries.append({"ts": inst.order_timestamp(), "i": entries.size(),
					"source": inst, "ability": ability, "live": true})
	for spell in _stack_sources:   # statics functioning on the stack (CR 611.3)
		for stacked in spell.data.stack_static_abilities:
			if _runs_in(stacked, _StaticPass.TYPES):
				entries.append({"ts": _timestamp + 1, "i": entries.size(),
					"source": spell, "ability": stacked})
	for entry in _floating_statics:
		var floater: StaticAbility = entry["ability"]
		if _runs_in(floater, _StaticPass.TYPES):
			entries.append({"ts": int(entry.get("ts", 0)), "i": entries.size(),
				"source": entry["source"], "ability": floater})
	for animation in _animations:
		if int(animation["add_types"]) != 0 or not animation["add_subtypes"].is_empty():
			entries.append({"ts": int(animation.get("ts", -1)), "i": entries.size(),
				"animation": animation})
	for change in _type_changes:
		entries.append({"ts": int(change["ts"]), "i": entries.size(), "change": change})
	for reader in readers:
		reader["i"] = entries.size()
		entries.append(reader)
	if entries.size() > 1:
		entries.sort_custom(_by_timestamp_then_entry)
		if not readers.is_empty() or _type_reads_declared(entries):
			entries.assign(LayerDependency.order(entries, _type_depends))
	for entry in entries:
		if entry.has("change"):
			_apply_type_change(game, entry["change"])
		elif entry.has("animation"):
			var animation: Dictionary = entry["animation"]
			var body := game.find_instance(int(animation["instance_id"]))
			if body == null or body.zone != Mtg.Zone.BATTLEFIELD or body.phased_out:
				continue
			body.cur_types |= int(animation["add_types"])
			for subtype in animation["add_subtypes"]:
				if not body.cur_subtypes.has(subtype):
					body.cur_subtypes.append(subtype)
		else:
			var source: CardInstance = entry["source"]
			if entry.has("live") and source.cur_abilities_silenced:
				continue
			entry["ability"].apply.call(game, source)
			_note_started(source, entry["ability"])


## The card, sub- and supertypes — everything a layer-4 effect that is not a
## land retyper may write, and what a card-type reader that declares nothing
## reads ([method _type_depends]).
const _TYPE_KEYS: Array[StringName] = [&"type:*", &"subtype:*", &"supertype:*"]


## CR 613.8a, DECLARED, for the layer-4 writers and the card-type readers:
## [param a] depends on [param b] when [param a] reads a type [param b]
## writes ([member StaticAbility.dependency_reads]). A card-type reader
## reads every type unless it says otherwise; a writer reads what it
## declares (Kormus Bell: a land with the Swamp type) and nothing when it
## declares nothing. An animation, a type change or a static that declares
## nothing writes every type — so Opalescence still waits for each of them,
## as it did as a second wave, and so does the Bell for Soul Sculptor's
## "becomes an enchantment" — and Opalescence itself writes only the
## creature type, so two of them are independent and go by timestamp.
static func _type_depends(a: Dictionary, b: Dictionary) -> bool:
	if not a.has("ability"):
		return false
	var reads: Array = (a["ability"] as StaticAbility).dependency_reads_or(_TYPE_KEYS)
	if reads.is_empty():
		return false
	var writes: Array = _TYPE_KEYS
	if b.has("ability"):
		writes = (b["ability"] as StaticAbility).dependency_writes_or(_TYPE_KEYS)
	return LayerDependency.declared(reads, writes)


## Does an entry of [param entries] declare what it reads
## ([member StaticAbility.dependency_reads])? Then [method
## _layer_four_writers] orders them by [method _type_depends].
static func _type_reads_declared(entries: Array) -> bool:
	for entry in entries:
		if entry.has("ability") \
				and not (entry["ability"] as StaticAbility).dependency_reads.is_empty():
			return true
	return false


## Do two or more live layer-4 writers stand among [param sources], one of
## them declaring what it reads? Then the board's order is not enough: the
## reader may have to wait for a newer writer ([method _type_depends]).
## One writer alone, or writers that read nothing, keep the walk.
static func _reading_writers(sources: Array[CardInstance]) -> bool:
	var writers := 0
	var reads := false
	for inst in sources:
		if inst.cur_abilities_silenced:
			continue
		for ability in inst.data.static_abilities:
			if _runs_in(ability, _StaticPass.TYPES):
				writers += 1
				reads = reads or not ability.dependency_reads.is_empty()
	return reads and writers > 1


## Does any of [param sources] carry an attachment timestamp ([method
## CardInstance.order_timestamp], CR 613.7e) — an Aura that became attached
## or moved after it entered? Then battlefield order is not timestamp order
## for it, and a pass that walks the battlefield sorts instead.
static func _reattached(sources: Array[CardInstance]) -> bool:
	for inst in sources:
		if inst.attachment_timestamp >= 0:
			return true
	return false


## Is a floating static, or one functioning from the stack, among the
## layer-4 writers? Then [method _layer_four_writers] sorts them in.
func _floating_writers() -> bool:
	for entry in _floating_statics:
		if _runs_in(entry["ability"], _StaticPass.TYPES):
			return true
	for spell in _stack_sources:
		for stacked in spell.data.stack_static_abilities:
			if _runs_in(stacked, _StaticPass.TYPES):
				return true
	return false


## LAYER 4's CARD-TYPE READERS (Pack 10 E3, [member
## StaticAbility.reads_card_types] — Opalescence's "each other non-Aura
## enchantment is a creature"), as entries for [method _layer_four_writers]
## to order among the writers. A type change decides what such a static
## applies to — the Opal creature is no enchantment any more, the creature
## a Soul Sculptor made an enchantment is one — so the reader depends on it
## and applies after it whatever the timestamps (CR 613.8a-b, [method
## _type_depends]); among themselves the readers follow their declarations
## (Opalescence only ADDS the creature type, so none changes what another
## applies to).
func _layer_four_readers(type_sources: Array[CardInstance]) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for inst in type_sources:
		if inst.cur_abilities_silenced:
			continue
		for ability in inst.data.static_abilities:
			if _runs_in(ability, _StaticPass.TYPE_READERS) \
					and not _tap_suspended(inst, ability):
				entries.append({"ts": inst.order_timestamp(), "i": entries.size(),
					"source": inst, "ability": ability, "live": true})
	for spell in _stack_sources:
		for stacked in spell.data.stack_static_abilities:
			if _runs_in(stacked, _StaticPass.TYPE_READERS):
				entries.append({"ts": _timestamp + 1, "i": entries.size(),
					"source": spell, "ability": stacked})
	for entry in _floating_statics:
		var floater: StaticAbility = entry["ability"]
		if _runs_in(floater, _StaticPass.TYPE_READERS):
			entries.append({"ts": int(entry.get("ts", 0)), "i": entries.size(),
				"source": entry["source"], "ability": floater})
	return entries


## Apply one [member _type_changes] entry — CR 205.1a; see
## [method add_type_change] for the three rules it follows.
func _apply_type_change(game: MtgGame, change: Dictionary) -> void:
	var inst := game.find_instance(int(change["instance_id"]))
	if inst == null or inst.zone != Mtg.Zone.BATTLEFIELD or inst.phased_out:
		return
	var set_types := int(change["set_types"])
	var new_types := (inst.cur_types | set_types) if bool(change["retain_types"]) \
		else set_types
	var given: Array = change["set_subtypes"]
	var given_kinds := 0
	for subtype in given:
		given_kinds |= subtype_card_type(String(subtype))
	var kept: Array[String] = []
	for subtype in inst.cur_subtypes:
		var kind := subtype_card_type(subtype)
		if (kind & given_kinds) != 0:
			continue   # replaced from its own set (205.1a)
		if (kind & new_types) == 0:
			continue   # its card type was removed (205.1a)
		kept.append(subtype)
	for subtype in given:
		# CR 205.3d: no subtype without its card type.
		if not kept.has(subtype) and (subtype_card_type(String(subtype)) & new_types) != 0:
			kept.append(String(subtype))
	inst.cur_types = new_types
	inst.cur_subtypes.assign(kept)


## The land types (CR 205.3i) the pool and its successors print — every
## other word that is not an artifact, enchantment or spell type below is a
## creature type (CR 205.3m).
const _LAND_SUBTYPES: Array[String] = ["plains", "island", "swamp", "mountain",
	"forest", "desert", "gate", "lair", "locus", "mine", "power-plant", "tower",
	"urza's", "cave", "sphere", "town"]
const _ENCHANTMENT_SUBTYPES: Array[String] = ["aura", "cartouche", "class",
	"curse", "rune", "saga", "shard", "shrine", "background", "case", "role", "room"]
const _ARTIFACT_SUBTYPES: Array[String] = ["equipment", "fortification",
	"vehicle", "contraption", "attraction", "blood", "clue", "food", "gold",
	"incubator", "map", "powerstone", "treasure", "junk", "bobblehead",
	"spacecraft"]
const _SPELL_SUBTYPES: Array[String] = ["arcane", "trap", "adventure", "lesson",
	"chorus", "omen"]


## Which card type a SUBTYPE belongs to (CR 205.3): LAND for a land type,
## ARTIFACT / ENCHANTMENT for theirs, INSTANT | SORCERY for a spell type, and
## CREATURE for everything else (the creature types). Lowercase, as
## [member CardInstance.cur_subtypes] holds them. Public: what a type change
## keeps and drops ([method add_type_change]) is decided by it.
static func subtype_card_type(subtype: String) -> int:
	if _LAND_SUBTYPES.has(subtype):
		return Mtg.CardType.LAND
	if _ENCHANTMENT_SUBTYPES.has(subtype):
		return Mtg.CardType.ENCHANTMENT
	if _ARTIFACT_SUBTYPES.has(subtype):
		return Mtg.CardType.ARTIFACT
	if _SPELL_SUBTYPES.has(subtype):
		return Mtg.CardType.INSTANT | Mtg.CardType.SORCERY
	return Mtg.CardType.CREATURE
