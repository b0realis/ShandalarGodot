class_name StaticAbility
extends RefCounted
## A static ability contributing a continuous effect while its source is on
## the battlefield — e.g. Holy Strength's "Enchanted creature gets +1/+2",
## or Crusade's "White creatures get +1/+1".
##
## Static abilities do not resolve; they simply ARE. On every
## ContinuousEffects.recalculate() pass the engine calls [member apply] for
## each battlefield permanent's static abilities, letting it mutate the
## cur_* characteristics of whatever it affects:
## [code]func(game: MtgGame, source: CardInstance) -> void[/code]
##
## Ordering: ContinuousEffects runs statics in passes that stand in for the
## CR 613 layers — first the ones that change TYPES (layer 4, tagged with
## [method changing_types]), then the base-P/T SETTERS (layer 7a/7b,
## [method setting_base_pt]), then everything else (layer 7c and the rest).
## Within a pass, battlefield timestamp order decides. Anything a card does
## not tag lands in the last pass, which is right for the additive majority.
##
## One tag takes its static OUT of the passes: [method changing_abilities]
## (CR 613 layer 6) is applied from ContinuousEffects._layer_six, among the
## floating grants and losses and in timestamp order with them. One more
## moves it to the END of them: [method reading_pt], for a static that asks
## a question ABOUT a power rather than writing one (Meekstone).
##
## Two floating (until-end-of-turn) passes are interleaved between those
## three, and a static must expect to be on the losing side of both: the
## layer-7b base-P/T SETS (Island of Wak-Wak) run right after the setter
## pass and therefore beat a characteristic-defining static, and the layer-5
## COLOUR changes (Dwarven Song) run right after those, so the last pass of
## statics — the anthems — already sees the repainted colours.
##
## A source whose abilities were silenced (Titania's Song, a layer-6 effect
## applied in the first pass) contributes nothing in the later passes — the
## pipeline skips it, so a static never has to check whether it still exists.
##
## Dependency (CR 613.8) is decided per layer by [LayerDependency] since the
## campaign of 2026-12-10: the land-type retypers try each other in place,
## the silencers likewise, and the other passes compare what their statics
## declare they read and write ([member dependency_reads]); what is still
## approximated is documented in docs/ROADMAP.md.

## func(game, source) -> void; adjust cur_power/cur_toughness/cur_keywords
## of affected instances. Runs on every recalculation, always from printed
## base values — never accumulate.
var apply: Callable

## Card-English text, for UI and logs.
var text: String = ""

## Does this static SET a base power/toughness rather than modify one?
## Characteristic-defining abilities ("Nightmare's power and toughness are
## each equal to the number of Swamps you control") and animations ("each
## Swamp is a 1/1 creature") live in CR 613 sublayer 7b and must run
## BEFORE additive boosts in 7c (Crusade, Bad Moon) whatever their
## timestamps — otherwise an anthem that entered first is silently
## overwritten and the answer depends on play order. ContinuousEffects
## runs the setters in their own pass; within each pass timestamp order
## still decides. Mark such an ability with [method setting_base_pt].
##
## THE 7b CLOCK (Pack 9 E5, CR 613.7). The setters' pass is ONE list in
## timestamp order with the floating base-P/T sets (Island of Wak-Wak,
## Sorceress Queen) and the P/T half of an animation (Mishra's Factory):
## a static's timestamp is its source's. Humility's "have base power and
## toughness 1/1" is such a static — a Factory animated after Humility is
## a 2/2, one animated before it a 1/1. Paired with
## [method reading_abilities] the setter is a characteristic-defining
## ability that COUNTS an ability (Dauthi Warlord's "creatures with
## shadow") and is applied after layer 6 instead (CR 613.1, 613.4a).
var sets_base_pt: bool = false

## Fluent: mark this static as a CR 613 layer-7b base-P/T setter.
func setting_base_pt() -> StaticAbility:
	sets_base_pt = true
	return self


## Does this static change what an object IS — its card types or subtypes
## (CR 613 layer 4)? "Nonbasic lands are Mountains" (Blood Moon),
## "enchanted land is a Swamp" (Evil Presence), "all Swamps are 1/1
## creatures" (Kormus Bell), "all artifacts are creatures" (Titania's
## Song). Layer 4 precedes every P/T layer, so these run in their own
## FIRST pass: otherwise a P/T ability that counts Swamps (Nightmare) or
## animates them reads the board before the retuning happened, and the
## answer depends on which permanent entered first. An ability that both
## retypes and sets P/T (Kormus Bell) belongs here — its P/T write is
## still ahead of every 7c anthem.
var changes_types: bool = false

## Fluent: mark this static as a CR 613 layer-4 type changer.
func changing_types() -> StaticAbility:
	changes_types = true
	return self


## Does this static RETYPE lands — replace their basic land types
## ("nonbasic lands are Mountains", "enchanted land is a Swamp")? These run
## BEFORE the other layer-4 statics, because everything that animates or
## counts land types (Kormus Bell, Living Lands, Nightmare) has to see the
## retuned board: that ordering is the CR 613.8 dependency between the two,
## resolved by construction instead of by analysis.
var changes_land_types: bool = false

## Fluent: mark this static as a land RETYPER (implies [member changes_types]).
func changing_land_types() -> StaticAbility:
	changes_land_types = true
	changes_types = true
	return self


## Does this layer-4 static READ a land type to decide what it applies to?
## "All Mountains are Plains" (Conversion) does; "Nonbasic lands are
## Mountains" (Blood Moon), "enchanted land is a Swamp" (Evil Presence,
## Phantasmal Terrain, Cyclopean Tomb) do not — they read a supertype or an
## attachment and WRITE a land type.
##
## THE DEPENDENCY (CR 613.8). Applying Blood Moon changes what Conversion
## applies to, so Conversion is dependent on Blood Moon and is applied
## after it WHATEVER the two timestamps say: a Mishra's Factory under both
## is a Plains, not a Mountain. Since the campaign of 2026-12-10 the
## question is asked of the board itself ([method
## ContinuousEffects._land_type_depends]): the other retyper is tried in
## place and the lands carrying a type the reader reads (below) are
## compared — the same lands, no dependency, and timestamps decide (a
## Blanket of Night that only ADDS a Swamp changes nothing Conversion
## reads). Ice Age adds two more readers — Glaciers (Conversion's twin)
## and Illusionary Terrain, which READS whichever basic type its
## controller chose, Plains included, the type the other two WRITE — and
## the same question orders them among themselves ([LayerDependency]).
var reads_land_types: bool = false

## What this reader READS and WRITES, as basic land type names, for the
## dependency step among readers: Conversion reads "mountain" and writes
## "plains". A reader whose two types are chosen as it enters answers
## through [member land_types_edge] instead.
var land_types_read: Array[String] = []
var land_types_written: Array[String] = []
## func(source: CardInstance) -> [reads: Array[String], writes: Array[String]]
var land_types_edge: Callable = Callable()

## Fluent: mark this layer-4 static as reading a land type (CR 613.8),
## with the types it reads and writes when they are printed on the card.
func reading_land_types(reads: Array[String] = [], writes: Array[String] = []) -> StaticAbility:
	reads_land_types = true
	land_types_read = reads
	land_types_written = writes
	return self


## Fluent: a reader whose types are chosen as its source enters
## (Illusionary Terrain) — [param edge] reads them off the source.
func reading_chosen_land_types(edge: Callable) -> StaticAbility:
	reads_land_types = true
	land_types_edge = edge
	return self


## Pack 10 E3 — does this layer-4 static decide whom it affects by a CARD
## TYPE that other layer-4 effects write? Opalescence's "each other non-Aura
## enchantment is a creature" does: an Opal Caryatid that "becomes a 2/2
## Soldier creature" stops being an enchantment (CR 205.1a), and a creature
## that "becomes an enchantment" (Soul Sculptor, Opal Acrolith's {0}) starts
## being one. Applying such a type change changes what the reader applies
## to, so the reader DEPENDS on it (CR 613.8a) and applies after it whatever
## the two timestamps say (613.8b): a Grizzly Bears a Soul Sculptor made an
## enchantment under an older Opalescence is an enchantment creature 2/2.
##
## [method ContinuousEffects.recalculate] orders the flagged statics with
## every other non-land layer-4 writer — type statics, animations and type
## changes ([method ContinuousEffects.add_type_change]) — by what each
## declares it reads and writes ([member dependency_reads], [LayerDependency],
## campaign 2026-12-10): a writer that declares nothing writes every type, so
## the reader still waits for it. The readers among themselves follow their
## declarations: Opalescence reads enchantments and Auras and writes only
## the creature type (two Opalescences each animate the other), so neither
## changes what the other applies to and timestamps decide.
var reads_card_types: bool = false

## Fluent: mark this layer-4 static as reading a card type (CR 613.8a);
## implies [member changes_types].
func reading_card_types() -> StaticAbility:
	reads_card_types = true
	changes_types = true
	return self


## Pack 10 E3 — CR 613.6, ONE EFFECT IN SEVERAL LAYERS. The halves of one
## printed ability that the engine runs as separate statics (Opalescence's
## creature type in layer 4 and its size in 7b; Humility's "lose all
## abilities" in layer 6 and its 1/1 in 7b) share this key. "If an effect
## starts to apply in one layer and/or sublayer, it will continue to be
## applied to the same set of objects in each other applicable layer and/or
## sublayer, even if the ability generating the effect is removed during
## this process": once a keyed half has RUN this recalculation, every other
## half with the same key on the same source still applies after the source
## lost its abilities (layer 7b, the general pass and the P/T definitions
## that count an ability) — Humility made a creature by Opalescence humbles
## itself in layer 6 and its 1/1 still lands in 7b. A static without a key
## (a characteristic-defining P/T, a plain anthem) has nothing that started
## earlier and stays skipped. Empty = no key.
var part_key: StringName = &""

## Fluent: name the printed ability this static is one half of (CR 613.6).
## The key need only be unique among the statics of one card.
func part_of(key: StringName) -> StaticAbility:
	part_key = key
	return self


## Pack 10 E3 — does this static READ A LIFE TOTAL (Serra Avatar's "power
## and toughness are each equal to your life total")? A life total is not
## the board, and nothing used to recalculate when one changed: an Avatar
## whose controller dropped from 20 to 4 in combat was judged by the
## state-based check with its old toughness. A flagged static makes
## [method MtgGame.adjust_life] and a player's damage recompute the
## characteristics as the life total changes (CR 604.3, 704.5f-g) — see
## [method MtgGame._refresh_after_life_change]. The flag costs nothing on a
## board without one.
var reads_life: bool = false

## Fluent: mark this static as reading a life total.
func reading_life() -> StaticAbility:
	reads_life = true
	return self


## `[reads, writes]` of this reader on [param source] — its printed types,
## or the chosen ones (empty before the choice, so nothing depends on it).
func land_type_edge(source: CardInstance) -> Array:
	if land_types_edge.is_valid():
		return land_types_edge.call(source)
	return [land_types_read, land_types_written]


## Does this static READ a creature's live POWER or TOUGHNESS to decide
## what it does? Meekstone's "creatures with power 3 or greater don't
## untap" and the two "can't attack if the defending player controls an
## untapped creature with power 3 or greater" bodies (Orgg, Goblin Mutant)
## are the pool's three. A static that only WRITES a P/T — every anthem and
## every Aura — is not one of them.
##
## THE DEPENDENCY (CR 613.8), the layer-7 twin of [member
## reads_land_types]. Every P/T layer has to have settled before the
## question is asked, or the answer depends on which permanent entered
## first: in the anthem pass a Scathe Zombies under a Bad Moon that entered
## AFTER the Meekstone was a 3/3 the Meekstone never saw, and a creature a
## Giant Growth had just made huge was invisible to all three, because the
## floating pumps of layer 7c run a pass later still. A flagged static is
## therefore applied in a pass of its own, after layer 7e's switches — the
## last thing [method ContinuousEffects.recalculate] does to a power.
## Nothing in the pool reads a power to WRITE one, so that pass has no
## readers of its own and one round is the whole analysis, exactly as it is
## for the retypers.
var reads_pt: bool = false

## Fluent: mark this static as reading a live power/toughness (CR 613.8).
func reading_pt() -> StaticAbility:
	reads_pt = true
	return self


## Does this static GRANT or REMOVE one named ability — CR 613 LAYER 6?
## Flying (Flight), fear, first strike (Lance), haste (Concordant
## Crossroads), banding (Fortified Area), a landwalk (Fishliver Oil, Lord
## of Atlantis) on the granting side; "all creatures lose flying" (Gravity
## Sphere), "enchanted creature loses flying" (Earthbind) and "as though it
## didn't have defender" (Animate Wall) on the other. NOT
## [method silencing_abilities], which is "loses ALL abilities" and runs
## before every layer because what it removes cannot contribute anywhere.
##
## THE TIMESTAMP (CR 613.7), since 2026-09-11. Layer 6 applies its effects
## in the order they were created, and a static's is the moment its source
## entered the battlefield ([member CardInstance.layer_timestamp], CR
## 613.7b). A flagged static therefore runs inside
## [method ContinuousEffects._layer_six] among the floating grants and the
## floating LOSSES rather than in a statics pass, and a Flight cast after a
## Radjan Spirit has grounded the creature puts the wings back — which it
## could not do while every static ran ahead of every floating entry.
##
## The flag is the LAYER, so it names the whole ability: an ability that
## both grants a keyword and boosts P/T is two effects in two layers (CR
## 613.1) and is printed as two statics, the flagged one carrying only the
## layer-6 half (Lord of Atlantis, Goblin King, Fortified Area, Web, Kobold
## Drill Sergeant, Primal Clay). `tests/unit/
## test_static_layer_six_2026_09_11.gd` pins that every card in the pool
## whose static writes a layer-6 ability declares itself.
var changes_abilities: bool = false

## Fluent: mark this static as a CR 613 layer-6 ability grant or removal.
func changing_abilities() -> StaticAbility:
	changes_abilities = true
	return self


## Does this LAYER-6 static decide whom it affects by an ABILITY other
## layer-6 effects grant or remove — Chaosphere's "creatures WITHOUT
## FLYING have reach"? CR 613.8a: it depends on every effect that changes
## who has flying (an Earthbind, Mist Dragon's "{0}: loses flying", a
## Jump), so those apply FIRST whatever the timestamps say, and the
## flagged static runs after the rest of layer 6 has settled
## ([method ContinuousEffects._layer_six]). Until the Mirage bug pass
## (0.50.11) Chaosphere asked at its own timestamp, and an Earthbind cast
## after it left the Angel with neither flying nor reach. Pairs with
## [method changing_abilities], which still names the layer. AMONG
## THEMSELVES (campaign 2026-12-10) the flagged ones follow what each
## declares it reads and writes ([member dependency_reads]): Escaped
## Shapeshifter WRITES flying, which Chaosphere READS, so the Shapeshifter
## applies first whatever the timestamps say and a Shapeshifter that copies
## an opposing flyer's flying gets no reach from an older Chaosphere.
var reads_abilities: bool = false

## Fluent: mark this layer-6 static as reading a layer-6 ability (CR 613.8a).
## On a [method setting_base_pt] static (Pack 9 E5) it marks a
## characteristic-defining P/T that counts an ability — Dauthi Warlord —
## applied after the whole of layer 6 (and any layer-7b setter still wins
## over it, CR 613.4).
func reading_abilities() -> StaticAbility:
	reads_abilities = true
	return self


## CR 613.8a, DECLARED (campaign 2026-12-10, [LayerDependency]): what this
## static READS of its own layer to decide what it applies to or what it
## does, and what it WRITES there — keys `&"kind:value"`, `&"kind:*"` for a
## whole kind: `&"ability:flying"`, `&"type:enchantment"`, `&"subtype:aura"`,
## `&"color"`, `&"pt"`. A pass whose effects cannot be tried in place
## (layer 4's card types, layers 5, 6 and 7b) orders its effects by these: A
## depends on B when something A reads is something B writes, a loop is
## broken by timestamp. Empty reads: the static's flags speak for it
## ([method dependency_reads_or]) — a [member reads_card_types] reader
## reads every type, a [member reads_abilities] reader every ability, and
## a static flagged neither reads nothing of its layer and depends on
## nothing. Empty writes: everything its layer writes (the safe answer: a
## reader waits for it). Chaosphere and Escaped Shapeshifter (layer 6),
## Opalescence and — since the campaign of 2026-12-18 — every other layer-4
## writer that decides by a type whom it animates (Kormus Bell: `type:land`
## and `subtype:swamp`; Titania's Song and Animate Artifact: `type:artifact`
## and `type:creature`) say exactly what they read and write; a layer-4
## writer that read a type without saying so would apply before an effect
## that changes it (a census test lists the pool's). A FLOATING layer-4
## static (built as a spell or an ability resolves — Arcum's Weathervane's
## "becomes snow") says what it writes: one that declares nothing writes
## every type, and a declared reader (Melting) then waits for it whatever
## the timestamps (bug-fix campaign 2026-12-18, hduel-2; a second census
## reads the source for them). The land-type readers
## do not need to — their layer tries the other effect instead
## ([method ContinuousEffects._land_type_depends]).
var dependency_reads: Array[StringName] = []
var dependency_writes: Array[StringName] = []


## Fluent: declare what this static reads and writes within its layer
## (CR 613.8a; see [member dependency_reads]).
func declaring_dependency(reads: Array, writes: Array) -> StaticAbility:
	for key in reads:
		dependency_reads.append(StringName(key))
	for key in writes:
		dependency_writes.append(StringName(key))
	return self


## What this static reads of its layer: its declaration, else what its
## reader flags imply ([param layer_wildcard] for a flagged reader), else
## nothing.
func dependency_reads_or(layer_wildcard: Array) -> Array:
	if not dependency_reads.is_empty():
		return dependency_reads
	if reads_card_types or reads_abilities:
		return layer_wildcard
	return []


## What this static writes in its layer: its declaration, else
## [param layer_wildcard] (everything the layer writes).
func dependency_writes_or(layer_wildcard: Array) -> Array:
	return dependency_writes if not dependency_writes.is_empty() else layer_wildcard


## Does this static REMOVE abilities (CR 613 layer 6 — Titania's Song's
## "each noncreature artifact loses all abilities")? Since the gap review of
## 2026-11-10 (the owner's ruling: CR 613) these run AFTER layers 4 and 5,
## so the type and color effects of the cards they silence apply first
## (Kormus Bell under the Song still makes 1/1 black creatures); the passes
## after them (layer 6 on, and the later halves of an effect, CR 613.6)
## skip a source whose abilities are gone.
##
## THE CONTRACT: the callback raises [member CardInstance.cur_abilities_silenced]
## on every permanent it affects, and nothing else ([method
## removing_all_abilities] builds exactly that). The ENGINE does the rest:
##
## - Dependency (CR 613.8a): a silenced permanent's own statics, triggers,
##   activated and mana abilities do nothing, whatever the timestamps — a
##   Talon Sliver entering after Humility grants no first strike.
## - Timestamp (Pack 9 E5, CR 613.7): the removal itself happens in layer 6
##   at its source's timestamp ([method ContinuousEffects._layer_six]):
##   keywords, landwalk, protection, rampage, banding, shroud, evasion,
##   mana/activated/triggered abilities — printed or granted EARLIER — go,
##   and a grant made LATER (an Aura attached after Humility, a Jump cast
##   after it, a Life Matrix activation) survives.
## - When: every silencer runs after layers 4 and 5, so it reaches a Forest
##   Living Lands made a creature; a silencer's retyping half (the Song's
##   "is an artifact creature") is a [method changing_types] static of its
##   own, ordered by timestamp with the other layer-4 writers.
var silences_abilities: bool = false

## Fluent: mark this static as an ability remover.
func silencing_abilities() -> StaticAbility:
	silences_abilities = true
	return self


# ------------------------------------------- Pack 9 E5: ready-made statics --

## "<Affected permanents> lose all abilities." (Humility: "All creatures").
## [param affects] is `func(game: MtgGame, source: CardInstance,
## inst: CardInstance) -> bool`, asked of every battlefield permanent after
## layer 4 (so an animated land is a creature by then). See
## [member silences_abilities] for what the engine does with it.
static func removing_all_abilities(affects: Callable, p_text: String) -> StaticAbility:
	return StaticAbility.new(StaticAbility._silence_matching.bind(affects),
		p_text).silencing_abilities()


static func _silence_matching(game: MtgGame, source: CardInstance, affects: Callable) -> void:
	for inst in game.all_battlefield():
		if not inst.phased_out and affects.call(game, source, inst):
			inst.cur_abilities_silenced = true


## "<Affected permanents> have base power and toughness P/T." (Humility's
## 1/1) — a layer-7b setter at its source's timestamp (see
## [member sets_base_pt]). [param affects] as in [method removing_all_abilities].
static func base_pt_for(affects: Callable, power: int, toughness: int,
		p_text: String) -> StaticAbility:
	return StaticAbility.new(StaticAbility._set_matching.bind(affects, power, toughness),
		p_text).setting_base_pt()


static func _set_matching(game: MtgGame, source: CardInstance, affects: Callable,
		power: int, toughness: int) -> void:
	for inst in game.all_battlefield():
		if not inst.phased_out and affects.call(game, source, inst):
			inst.cur_power = power
			inst.cur_toughness = toughness


## Does this static change COLOURS — CR 613 LAYER 5 ("Nonland permanents
## you control are white", Celestial Dawn)? Layer 5 precedes layer 6 and
## every P/T layer, and the anthems that READ a colour (Crusade: "white
## creatures get +1/+1") must see it whatever entered first, so a flagged
## static runs in the colour pass of [method ContinuousEffects.recalculate]
## — in TIMESTAMP order (CR 613.7) with the floating until-end-of-turn
## colour changes, its own timestamp being its source's
## [member CardInstance.layer_timestamp] — instead of with the untagged
## statics.
var changes_colors: bool = false

## Fluent: mark this static as a CR 613 layer-5 colour changer.
func changing_colors() -> StaticAbility:
	changes_colors = true
	return self


## Does this static keep working while its source is a TAPPED artifact
## under the 1997 rule (manual p.124, [member
## RulesOptions.tapped_artifacts_stop]: "When an artifact is tapped, its
## continuous effects cease")? Two kinds of static are ABOUT being tapped
## and so cannot cease with it:
##  * the card's own UNTAP LOCK — "This artifact doesn't untap during your
##    untap step" (Basalt Monolith, Mana Vault, Time Vault). The lock only
##    ever matters while the artifact is tapped; switched off by the rule it
##    let all three untap for free every turn (Time Vault: an extra turn
##    every turn);
##  * the bonus that lasts "for as long as this artifact remains tapped"
##    (Tawnos's Weaponry, Ashnod's Battle Gear, Zelyon Sword, Spirit
##    Shield) — a duration that starts by tapping it, so ceasing whenever
##    it is tapped meant the card did nothing at all.
## [method ContinuousEffects.recalculate] skips a suspended source's
## statics one by one and passes over a flagged one; every other static of
## the same artifact still ceases. Campaign fix-engine (w4-1, w2-1).
var works_while_tapped: bool = false

## Fluent: mark this static as one the 1997 "tapped artifacts stop
## working" rule does not switch off (see [member works_while_tapped]).
func working_while_tapped() -> StaticAbility:
	works_while_tapped = true
	return self


## Mtg.EventType values of the TRIGGERED abilities this static grants to
## other permanents (Energy Flux's upkeep tax on every artifact). The
## dispatcher's early-out index is rebuilt from the printed lists when the
## battlefield changes — before the grants of that recalculation exist —
## so a granting static declares what it hands out and the index counts
## it while the source is on the battlefield.
var grants_trigger_types: Array[int] = []

## Fluent: declare the event types of the triggers this static grants.
func granting_triggers(event_types: Array) -> StaticAbility:
	for t in event_types:
		grants_trigger_types.append(int(t))
	return self


func _init(p_apply: Callable, p_text: String = "") -> void:
	apply = p_apply
	text = p_text


func _to_string() -> String:
	return text if text != "" else "static ability"
