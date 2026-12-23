class_name RulesOptions
extends RefCounted
## THE RULES FORKS — where the 1997 game's ruleset and modern Magic
## genuinely disagree, as switches rather than as a silent default.
##
## The original states its ruleset outright (manual p.108): *"This version
## of Magic: The Gathering enforces the official FIFTH EDITION rules"*,
## and *"the new rulings... are ruthlessly enforced, and there is no room
## for negotiation."* Our engine, meanwhile, cites the modern
## Comprehensive Rules throughout — better specified, better known, and
## what a card's oracle text assumes.
##
## Both are defensible, so the owner's call (2026-08-31) is that each
## CRITICAL rule is an option: Fifth Edition for fidelity, modern for
## familiarity. This class is the one place those forks live, so a fork is
## never discovered card by card. Each flag below carries the manual page
## that establishes the 1997 behaviour and what modern rules do instead.
##
## Every flag defaults to the MODERN answer, so an engine built without
## touching this class behaves exactly as it did before the class existed.
## For most forks that means false; for `attackers_revocable` the modern
## answer is TRUE, which is why each fork declares its own direction.
## Two flags default to their 1997 answer instead: `sacrifice_clauses_wait`
## and `modern_legend_rule`, which the "Modern rules" preset itself keeps
## off (see [member PRESETS]), so a fresh engine still reads as that preset.
##
## Adding a fork: add the flag, cite the manual, implement it behind the
## flag, then flip [member IMPLEMENTED] — the Options screen greys out
## anything not in that set rather than offering a switch that does
## nothing.

## Which forks actually DO something today. The Options screen reads this
## to disable the rest. Every fork in [constant FORKS] is in it (2026-10-27);
## a new fork joins once its flag is built, greyed out until then.
const IMPLEMENTED := ["mana_burn", "attackers_revocable",
	"tapped_artifacts_stop", "life_checked_at_phase_end",
	"pool_empties_on_attack", "free_damage_assignment",
	"damage_prevention_window", "damage_effects_fixed_order",
	"sacrifice_clauses_wait", "modern_legend_rule",
	"delayed_effects_at_once", "earthbind_always_grounds",
	"potential_draws", "no_window_after_combat_damage",
	"shields_before_damage_effects"]

## THE PRESETS — the Options screen's list, in its order. A preset is one
## edition's answers ([method set_edition]) with named exceptions on top,
## and the readout names the preset the flags match EXACTLY; any other
## mix reads "Custom". "Modern rules, mana burn on" is what a fresh
## install plays under: the owner's ruling of 2026-09-13 has mana burn on
## by default (Settings.rule), and their word of 2026-09-25 is that this
## one mix has a name — *"all other mix and match should be custom"*.
##
## "MANA BURN ON" EMPTIES THE POOLS AT PHASE ENDS (the owner's ruling of
## 2026-12-04 on GitHub issue #22, "I took mana burn between declaring
## attackers and declaring blockers"): Magic emptied pools only at the end
## of each phase for as long as mana burn was a rule, and the two left
## together in 2009. So that preset keeps `pool_empties_on_attack` on —
## combat is one phase, and mana made in it burns only when it is over —
## and plain "Modern rules" keeps the every-step clear. Older settings on
## the old mix move with it (`Settings._migrate_burn_pool_timing`).
##
## BOTH MODERN PRESETS keep `sacrifice_clauses_wait` at the 1997 answer
## (the owner's ruling of 2026-10-13: "leave it as is" under every preset),
## so a sacrifice clause is checked at once whichever preset is chosen and
## switching it on is a "Custom" mix of the player's own. So do they keep
## `modern_legend_rule` (the owner's word of 2026-11-30: "keep [the
## rules] as is" — every preset plays the 1997 legend rule, and the modern
## one is a switch of its own).
const PRESETS := [
	{"id": "modern", "label": "Modern rules", "edition": "modern",
		"except": {"sacrifice_clauses_wait": false, "modern_legend_rule": false}},
	{"id": "modern_mana_burn", "label": "Modern rules, mana burn on",
		"edition": "modern", "except": {"mana_burn": true, "pool_empties_on_attack": true,
			"sacrifice_clauses_wait": false, "modern_legend_rule": false}},
	{"id": "fifth", "label": "1997 — Fifth Edition", "edition": "fifth", "except": {}},
]

## The preset a fresh install plays under — Settings.rule's fallback, so
## the player default and the readout's name for it cannot drift apart.
const DEFAULT_PRESET := "modern_mana_burn"

## The Options screen's word for flags that match no preset.
const CUSTOM_LABEL := "Custom"

## Every fork, with the label and explanation the Options screen shows.
## Order is the order they appear on screen.
##
## `fifth_value` is what the 1997 ruleset says — usually true, but NOT
## always: the original made attacker selection final, so its Fifth
## Edition answer is `false`. set_edition() reads this per fork rather
## than assuming a direction, which lets every row be phrased the way a
## player thinks about it instead of all being forced into "1997 = on".
const FORKS := [
	{
		"key": "mana_burn",
		"label": "Mana burn",
		"fifth_value": true,
		"fifth": "Lose 1 life for each unspent mana when your pool empties.",
		"modern": "Unspent mana is simply lost.",
		"source": "UIStrings @DIALOG_MANABURN; dropped from Magic in 2009",
	},
	{
		"key": "attackers_revocable",
		"label": "Attacker selection revocable",
		"fifth_value": false,
		"fifth": "Once you name an attacker it is committed — no taking it back.",
		"modern": "Click an attacker again to un-declare it, until you press Done.",
		"source": "manual p.86; the owner keeps ours ON as a deliberate divergence",
	},
	{
		"key": "tapped_artifacts_stop",
		"fifth_value": true,
		"label": "Tapped artifacts stop working",
		"fifth": "A tapped artifact's continuous effects cease (artifact creatures excepted).",
		"modern": "Tapping an artifact does nothing to its abilities.",
		"source": "manual p.124 — no modern counterpart at all",
	},
	{
		"key": "life_checked_at_phase_end",
		"fifth_value": true,
		"label": "Negative life is survivable",
		"fifth": "Life is checked at phase boundaries: go below 0 and live, if you gain it back before the phase ends.",
		"modern": "0 or less loses immediately, as a state-based action.",
		"source": "manual p.174 (Glossary)",
	},
	{
		"key": "pool_empties_on_attack",
		"fifth_value": true,
		"label": "1997 mana-pool timing",
		"fifth": "The pool empties at the end of each PHASE — the upkeep and the draw are one each, and combat counts as one, emptying when it is over.",
		"modern": "The pool empties at the end of every step.",
		"source": "manual p.176",
	},
	{
		"key": "damage_prevention_window",
		"label": "Damage prevention step",
		"fifth_value": true,
		"fifth": "Damage waits: after it is dealt, both players may use "
			+ "prevention, healing and redirection effects on it, and then "
			+ "regenerate whatever still has lethal damage. A blocker "
			+ "that is tapped before combat damage deals none.",
		"modern": "Prevention is applied automatically as the damage is "
			+ "dealt, with no window to respond in. A tapped blocker "
			+ "still deals its combat damage.",
		"source": "Duel.hlp topic Damage Dealing (\"During damage dealing, "
			+ "players may use only damage prevention fast effects\", \"Tapped "
			+ "blockers do not deal combat damage\"); both were removed in "
			+ "Sixth Edition (1999), which is why modern CR 615 has "
			+ "replacement effects and no step, and CR 506.4b says tapping "
			+ "a blocker \"doesn't prevent its combat damage\"",
	},
	{
		"key": "free_damage_assignment",
		"label": "Free combat damage division",
		"fifth_value": true,
		"modern_value": true,
		"fifth": "Divide an attacker's damage among its blockers however you like.",
		"modern": "The same: Foundations (2024) dropped the damage assignment "
			+ "order. Switch this off for the 2009-2024 rule, which assigned "
			+ "lethal damage to each blocker in order before the next.",
		"source": "UIStrings @PROMPT_RESOLVECOMBAT (\"%s: Assign damage to "
			+ "blockers, %d points left\"); the damage assignment order came "
			+ "with Magic 2010 (CR 509.2/510.1c, 2009) and left with "
			+ "Foundations (CR 510.1c, November 2024)",
	},
	{
		"key": "damage_effects_fixed_order",
		"label": "Fixed order for damage effects",
		"fifth_value": true,
		"fifth": "When several effects would change the same damage, they "
			+ "apply in a fixed order and nobody is asked (the 1997 game).",
		"modern": "The player — or the controller of the creature — the "
			+ "damage would hit chooses which effect applies first, then "
			+ "the rest apply to the result; the computer picks the order "
			+ "best for itself.",
		"source": "CR 616.1 (\"the affected object's controller ... or the "
			+ "affected player chooses one to apply, and then the rule is "
			+ "applied again\"); the owner's ruling of 2026-10-12 keeps the "
			+ "1997 game's fixed order as the Fifth Edition answer",
	},
	{
		"key": "sacrifice_clauses_wait",
		"label": "Forced sacrifices wait on the chain",
		"fifth_value": false,
		"fifth": "A card that must go when its condition is met — a Pirate "
			+ "Ship when you control no Islands, Goblins of the Flarg when "
			+ "you control a Dwarf — is sacrificed the moment it happens, "
			+ "with no chance to use it once more.",
		"modern": "The sacrifice waits on the Spell Chain like any other "
			+ "triggered ability, so the card gets one more use: a Pirate "
			+ "Ship can ping once more as your last Island goes. It is "
			+ "sacrificed even if an Island comes back in the meantime. "
			+ "Every preset leaves this off; switch it on to play this way.",
		"source": "CR 603.8 (a state trigger triggers once while its "
			+ "condition holds and not again until it has left the stack) "
			+ "and the modern Oracle wording \"When you control no Islands, "
			+ "sacrifice Pirate Ship\", which has no intervening \"if\"; the "
			+ "1997 printings read \"Bury ... if at any time you control no "
			+ "islands\", a check with no response. The owner's ruling of "
			+ "2026-10-13 keeps the 1997 answer under every preset",
	},
	{
		"key": "modern_legend_rule",
		"label": "Modern legend rule (choose which to keep)",
		"fifth_value": false,
		"fifth": "Only one legend of a name may be in play, whoever controls "
			+ "it: when a second arrives, the newest is buried at once and "
			+ "nobody is asked.",
		"modern": "Each player may keep one legendary permanent of a name, "
			+ "so your opponent's copy does not count. When you control two "
			+ "or more with the same name, you choose which one to keep and "
			+ "the rest go to the graveyard. Every preset leaves this off; "
			+ "switch it on to play this way.",
		"source": "CR 704.5j (\"If a player controls two or more legendary "
			+ "permanents with the same name, that player chooses one of "
			+ "them, and the rest are put into their owners' graveyards\", "
			+ "since 2013); the 1997 rule buries the newest across both "
			+ "players (MtgGame._newest_duplicate_legend, the owner's ruling "
			+ "of 2026-10-21). The owner's word of 2026-11-30 (player report: "
			+ "a second Tolarian Academy) keeps the 1997 rule under every "
			+ "preset and makes the modern one a switch",
	},
	{
		"key": "delayed_effects_at_once",
		"label": "End-of-turn effects happen at once",
		"fifth_value": true,
		"fifth": "When a card says a creature is destroyed or sacrificed at "
			+ "end of combat or at end of turn (Cockatrice, Berserk, Dragon "
			+ "Whelp), or that a token is made or a card returns to its "
			+ "owner's hand then (Rukh Egg, Rakalite), it simply happens as "
			+ "that step begins. Nobody can answer it.",
		"modern": "Each of them is a triggered ability that waits on the "
			+ "Spell Chain, so both players may answer it before it happens: "
			+ "save the creature, or use it once more.",
		"source": "Duel.hlp topic Cleanup Phase (\"Anything that a card says "
			+ "happens at end of turn happens at the very end of the cleanup "
			+ "phase ... neither player can use fast effects (except for the "
			+ "aforementioned damage prevention stuff)\") and topic Combat "
			+ "(\"Finally, combat ends. Any effects that happen at end of "
			+ "combat take place. Neither player can do anything during this "
			+ "step.\"); CR 603.7 (delayed triggered abilities, on the stack "
			+ "since the Sixth Edition rules of 1999)",
	},
	{
		"key": "earthbind_always_grounds",
		"label": "Earthbind always grounds its creature",
		"fifth_value": true,
		"fifth": "Enchanted creature loses flying for as long as Earthbind "
			+ "is on it, even flying it gains later. The 2 damage is still "
			+ "dealt only to a creature that has flying when Earthbind comes "
			+ "into play.",
		"modern": "Earthbind deals 2 damage to a creature that has flying "
			+ "when it comes into play and takes that flying away; a "
			+ "creature that had no flying then keeps any flying it gains "
			+ "later.",
		"source": "Duel.hlp, Earthbind (\"Enchanted creature loses flying. "
			+ "When Earthbind comes into play, if enchanted creature has "
			+ "flying, Earthbind deals 2 damage to that creature.\"); the "
			+ "Oracle text makes the loss part of the trigger (\"... this "
			+ "Aura deals 2 damage to that creature and this Aura gains "
			+ "'Enchanted creature loses flying.'\"). The owner's request "
			+ "of 2026-12-09 (rules campaign): the 1997 wording in the 1997 "
			+ "preset, the Oracle text in the modern ones",
	},
	{
		"key": "potential_draws",
		"label": "Potential draws",
		"fifth_value": true,
		"fifth": "The cards you draw in your draw phase wait in your hand "
			+ "face down, titled Draw a card. Click one to draw it: both "
			+ "players may use fast effects before and after each draw, and "
			+ "any you leave are drawn before the phase ends. The computer "
			+ "draws its own at once.",
		"modern": "You draw as your draw step begins, before anyone can act.",
		"source": "manual p.130 (\"the single card that you would normally "
			+ "draw is represented in your hand by a face-down 'potential "
			+ "draw.' The card itself is still in your library\") and Duel.hlp, "
			+ "topics Draw a Card and Draw Phase (\"Clicking on this to draw "
			+ "the card is considered a fast effect\"; Howling Mine's extra "
			+ "card is one more); CR 504.1 draws as the step begins, a "
			+ "turn-based action nobody can answer. The rules-engine campaign "
			+ "of 2026-12-10 (the owner: \"implement/fix all!\")",
	},
	{
		"key": "no_window_after_combat_damage",
		"label": "No fast effects after combat damage",
		# OFF under every preset, the 1997 one included (the owner's ruling
		# of 2026-12-10), so both editions answer OFF here — see the var.
		"fifth_value": false,
		"modern_value": false,
		"fifth": "Both players may use fast effects after combat damage is "
			+ "dealt, once any damage prevention step is over, and again as "
			+ "combat ends. The 1997 preset keeps both chances, as the modern "
			+ "rules do, though the 1997 game had neither.",
		"modern": "The same. Switch this on for the 1997 game's own timing: "
			+ "\"Once damage dealing has begun, no player can use fast effects "
			+ "until combat has ended\" (damage prevention and regeneration "
			+ "only, in the damage prevention step), and as combat ends "
			+ "\"neither player can do anything.\" What triggers then still "
			+ "happens, but nobody can answer it.",
		"source": "Duel.hlp, topic Damage Dealing (\"Once damage dealing has "
			+ "begun, no player can use fast effects until combat has ended. "
			+ "However, any damage dealing step during which damage is dealt "
			+ "is followed by a damage prevention step ... Finally, combat "
			+ "ends. Any effects that happen at end of combat take place. "
			+ "Neither player can do anything during this step.\"); CR 510.3 "
			+ "and 511.2 give priority in both steps. The owner's ruling of "
			+ "2026-12-10 (rules-engine campaign): \"yes make a switch - "
			+ "default is as in now\" — off under every preset",
	},
	{
		"key": "shields_before_damage_effects",
		"label": "Shields before other damage effects",
		# OFF under every preset, the 1997 one included (the owner's ruling
		# of 2026-12-11), so both editions answer OFF here — see the var.
		"fifth_value": false,
		"modern_value": false,
		"fifth": "With a fixed order for damage effects, a creature's "
			+ "\"prevent the next damage\" shields are used last: Rock Hydra "
			+ "loses its heads first, and the damage Personal Incarnation, "
			+ "Jade Monolith or Blood of the Martyr sends to a player goes "
			+ "there first. The 1997 preset keeps this order.",
		"modern": "The creature's controller chooses the order, so this "
			+ "changes nothing. With Fixed order for damage effects on, "
			+ "switch it on for the 1997 game's own order: the shields come "
			+ "first, as they did in its damage prevention step, before the "
			+ "damage was dealt.",
		"source": "Duel.hlp, topic Damage Dealing (prevention, healing and "
			+ "redirection effects are used in the damage prevention step, "
			+ "before the damage is dealt) and Program/promptsX1.txt "
			+ "@ROCK_HYDRA (\"Select a damage card on Rock Hydra.\"); CR "
			+ "616.1 lets the "
			+ "creature's controller choose. The owner's ruling of 2026-12-11 "
			+ "(AI campaign): \"Leave it but lets have a switch in option "
			+ "rules for this!\" — off under every preset",
	},
]

# ------------------------------------------------------------- the forks --

## Lose 1 life per unspent mana when the pool empties (manual p.176 and
## @DIALOG_MANABURN, "Mana Burn! / %s loses %d life"). LIVE.
##
## Note MANALINK is what turned this off for this game (config.txt
## ManaBurn:0) — MicroProse shipped it on. Modern Magic dropped the rule
## in 2009.
var mana_burn := false

## Clicking a declared attacker again takes it back, right up until Done.
## The 1997 game did NOT allow this (manual p.86); the owner's call
## (2026-08-31) is to keep ours revocable by DEFAULT and label the
## divergence rather than hide it. LIVE.
var attackers_revocable := true

## A tapped artifact's continuous effects cease; artifact creatures are
## exempt (manual p.124). LIVE — the recalculation marks a tapped
## artifact's statics suspended, so the rule holds in every CR 613 layer
## (continuous.gd). Its activated abilities are untouched: the manual
## suspends CONTINUOUS effects only.
var tapped_artifacts_stop := false

## Life is checked at PHASE boundaries rather than continuously, so a
## player may drop below 0 and survive by regaining it within the phase
## (manual p.174). Poison still outranks it and kills immediately
## (p.177). LIVE — the state-based check steps aside and
## MtgGame._check_lethal_life runs at the phase boundary instead; two
## players dying on the same boundary is a DRAW (p.168).
var life_checked_at_phase_end := false

## The 1997 emptying schedule: end of each PHASE, plus the beginning and
## end of an attack (manual p.176) — a different SHAPE from our
## every-step clear, not merely a different frequency. LIVE, per the
## owner's ruling (2026-08-31): pools empty at each PHASE end, with
## combat counting as ONE phase that empties only when it is over. Pairs
## with mana_burn, which is then charged on those boundaries. The phases
## are the manual's six (p.60, `Mtg.phase_of_1997`): the upkeep and the
## draw are a phase EACH — the owner's ruling of 2026-10-21, "as separate
## phases!" — where the modern map lumps them into one beginning phase.
## On under "Modern rules, mana burn on" too since issue #22 (2026-12-04):
## see [constant PRESETS].
var pool_empties_on_attack := false

## The attacking player divides combat damage among the blockers with no
## announced ORDER and no "lethal to each before the next" constraint —
## which is what the 1997 game's own click loop was
## (`@PROMPT_RESOLVECOMBAT`: "%s: Assign damage to blockers, %d points
## left"). The damage assignment order came with Magic 2010 (CR
## 509.2/510.1c, 2009) and LEFT with Foundations (November 2024): the
## current rules divide freely again, so the 1997 game and modern Magic
## agree and this is the only fork whose `modern_value` is its
## `fifth_value`. It stays on the switchboard because the 2009-2024 order
## is a real rule real players learned, and because the engine still
## enforces it when asked. The owner's playtest (2026-09-18) — *"I should
## be able to assign damage arbitrarily amongst all blockers"* — is what
## turned the default from the 2009 answer to the 2024 one. Trample's
## own rule — every blocker must have lethal before any point spills to
## the player (CR 702.19b) — holds under BOTH, because the original
## enforced it too ("Assign trample damage to blockers" is its own later
## prompt). LIVE — MtgGame validates a split against whichever applies
## (docs/duel-todo.md §1.4, §6.9).
var free_damage_assignment := true

## THE DAMAGE-PREVENTION WINDOW (docs/duel-todo.md §6.8). 1997 makes
## damage an object that sits on the table for a moment: `Duel.hlp`, topic
## **Damage Dealing** — *"any damage dealing step during which damage is
## dealt is followed by a damage prevention step, during which both
## players can use effects that prevent and redirect damage. also,
## creatures killed or destroyed during combat can be regenerated"* — and
## topic **Combat**: *"During damage dealing, players may use only damage
## prevention fast effects — those that prevent, heal, or redirect damage.
## ... No other kind of fast effects or spells are permitted."*
##
## Modern Magic has no such step at all: prevention is a replacement
## effect (CR 615) applied automatically in a fixed order, which is
## exactly what our eight prevention gates already are. So this is a fork
## of the real kind — the two rulesets disagree about whether the PLAYER
## chooses which prevention applies to which damage, not merely about how
## much is prevented.
##
## Two windows, not one, because `Duel.hlp`'s **Regeneration** topic is
## explicit that regeneration is not a prevention effect: *"Nor is
## regeneration one of the damage prevention fast effects that you are
## allowed to use during damage prevention steps. You can use
## regeneration ONLY at the time when a creature is about to go to the
## graveyard."*
var damage_prevention_window := false

## WHO ORDERS THE DAMAGE EFFECTS (the owner's ruling of 2026-10-12). When
## two or more replacement and/or prevention effects would modify the same
## damage, the order can change what lands: a Lightning Bolt into a
## Forethought Amulet ("3 or more ... deals 2 instead") and a Furnace of
## Rath ("double that damage") deals 4 with the Amulet taken first and 2
## with the Furnace first.
##
## Modern Magic puts it to the affected one — CR 616.1: *"the affected
## object's controller ... or the affected player chooses one to apply, and
## then the rule is applied again"* — so with this OFF (the modern answer)
## the damaged player, or the damaged creature's controller, picks which
## applies first ([method MtgGame._c2o_walk_player] and
## [method MtgGame._c2o_walk_creature]); a person is shown the choice and
## the computer picks the order that leaves it the least damage
## ([method MtgGame.damage_order_outcomes]). The 1997 game asked nobody:
## ON, every walk takes the engine's fixed order — what helps the victim
## first, what hurts it last — the way the original applied its effects.
## LIVE.
var damage_effects_fixed_order := false

## THE SACRIFICE CLAUSES (the owner's ruling of 2026-10-13). "When you
## control no Islands, sacrifice this" (Pirate Ship, Sea Serpent, Dandân
## and every land type in the pool), its mirror "when you control a Dwarf"
## (Goblins of the Flarg) and the general "when <condition>, sacrifice
## this" (Jihad, Drop of Honey, Floodgate, Phyrexian Devourer ...) — the
## CardData fields `sacrifice_if_no_land_type`,
## `sacrifice_if_you_control_subtype` and `sacrifice_condition`.
##
## The 1997 printings read "Bury ... if at any time you control no
## islands": a check with no response, which is what OFF does — the
## state-based check sacrifices the permanent the moment its condition
## holds. Modern Oracle prints a STATE TRIGGER (CR 603.8): ON, the clause
## triggers once while its condition holds, waits on the stack (so the
## doomed permanent gets one more use — a Pirate Ship pings once more as
## its last Island goes), cannot trigger again while it waits, and on
## resolution sacrifices the permanent with no intervening "if" — an
## Island that came back does not save it
## ([method MtgGame._c2s_queue_clause_triggers]).
##
## OFF UNDER EVERY PRESET, the modern ones included: "leave it as is" is
## the owner's word, so this is the one fork whose default is NOT its
## modern answer, and turning it on reads "Custom". LIVE.
var sacrifice_clauses_wait := false

## THE MODERN LEGEND RULE (player report and the owner's word of
## 2026-11-30). OFF — every preset — the 1997 rule: while two or more
## legendary permanents share a name, whoever controls them, the NEWEST is
## buried and nobody is asked ([method MtgGame._newest_duplicate_legend]).
## ON, CR 704.5j: per CONTROLLER — each player may have one of their own —
## and a player who controls two or more of a name chooses one; the rest
## are put into their owners' graveyards, not destroyed, so nothing
## regenerates them ([LegendRule]). A human seat's choice is a held
## question where the state-based actions are checked
## ([method RegenerationHold.hold_sweep], the pre-flight in a
## resolution); the computer keeps the copy worth most.
##
## OFF UNDER EVERY PRESET, like [member sacrifice_clauses_wait]: the
## modern edition alone ([method set_edition]) turns it on, and switching
## it on reads "Custom". LIVE.
var modern_legend_rule := false

## THE DELAYED EFFECTS AT END OF COMBAT AND AT THE END STEP (the rules and
## AI campaign of 2026-12-09, R3). "Destroy that creature at end of combat"
## (Cockatrice, the basilisk gazes), "destroy / sacrifice it at the
## beginning of the next end step" (Berserk, Stone Giant, Dragon Whelp,
## Sneak Attack ...), Rukh Egg's bird and Rakalite's return — the pools of
## [method MtgGame.doom_at_end_of_combat], [method
## MtgGame.doom_at_next_end_step], [method MtgGame.schedule_end_step_token]
## and [method MtgGame.schedule_end_step_action].
##
## ON, the 1997 answer: they happen as the step begins and nobody can
## answer them — `Duel.hlp`, topic **Cleanup Phase**: *"Anything that a
## card says happens at end of turn happens at the very end of the cleanup
## phase ... neither player can use fast effects (except for the
## aforementioned damage prevention stuff)"*; topic **Combat**: *"Finally,
## combat ends. Any effects that happen at end of combat take place.
## Neither player can do anything during this step."* (Our END step keeps
## them at its beginning under both answers, not after the discard.)
## OFF, the modern answer (CR 603.7): each is a delayed triggered ability
## that goes on the stack as the step begins, with the step's other
## triggers in APNAP order, and both players may answer it
## ([method MtgGame._stack_end_of_combat_pools],
## [method MtgGame._stack_end_step_pools]). LIVE.
var delayed_effects_at_once := false

## EARTHBIND'S 1997 WORDING (the owner's request of 2026-12-09, rules
## campaign R5). The 1997 game's Duel.hlp prints "Enchanted creature loses
## flying" as a static ability of its own beside the 2-damage trigger; the
## Oracle text makes the loss part of the trigger ("... this Aura gains
## 'Enchanted creature loses flying'"), so a creature that had no flying
## when the Aura entered keeps any flying it gains later. ON (the 1997
## preset), the loss applies for as long as Earthbind is attached, in layer
## 6 at its timestamp (CR 613.7 — a newer grant still flies); OFF (both
## modern presets), the Oracle text (cards/sets/2ed/earthbind.gd). LIVE.
var earthbind_always_grounds := false

## THE 1997 POTENTIAL DRAW (docs/duel-todo.md §6.20d; the rules-engine
## campaign of 2026-12-10). Manual p.130: *"the single card that you would
## normally draw is represented in your hand by a face-down 'potential
## draw.' The card itself is still in your library."* `Duel.hlp`, topic
## **Draw a Card**: *"When the time comes to actually draw the card or
## cards, you do so by clicking on the face down representations one at a
## time. Each time you draw a card in this way, it is considered a fast
## effect"*, and *"Both before and after you actually draw, there is an
## opportunity for both you and your opponent to use fast effects"*.
##
## ON (the 1997 preset), the draws a person's draw step owes — the normal
## draw and every "draws an additional card" of the step (Howling Mine,
## Grafted Skullcap) — wait in that seat's hand as potential draws
## ([member MtgPlayer.potential_draws], [method MtgGame.owe_draws]); the
## seat draws them one at a time with priority ([method
## MtgGame.draw_potential]), each through every draw replacement exactly as
## a draw always goes, and the step does not end while one waits (the next
## is drawn as every player passes). OFF (both modern presets), CR 504.1:
## the draw is a turn-based action as the step begins and nobody can act
## before it.
##
## A PERSON'S SEAT ONLY, like the damage-prevention window: the fork AND
## [method DecisionAgent.wants_potential_draws] (the human seat at the
## table, a hotseat seat, a LAN guest). The computer draws its own at once,
## as before, so an AI-only duel plays the same under either answer. LIVE.
var potential_draws := false


## THE 1997 COMBAT'S TWO MISSING WINDOWS (the rules-engine campaign of
## 2026-12-10, fphase T4). `Duel.hlp`, topic **Damage Dealing**: *"Once
## damage dealing has begun, no player can use fast effects until combat
## has ended. However, any damage dealing step during which damage is dealt
## is followed by a damage prevention step"* ... *"Finally, combat ends.
## Any effects that happen at end of combat take place. Neither player can
## do anything during this step."* The modern rules give priority after
## each combat damage step and in the end of combat step (CR 510.3,
## 511.2).
##
## OFF — the engine default and EVERY PRESET, the 1997 one included (the
## owner's ruling of 2026-12-10: *"yes make a switch - default is as in
## now!!!"*) — both windows stay. So this is the one fork whose
## `fifth_value` is not the 1997 GAME's answer but the 1997 PRESET's, and
## [method set_edition] — the 1997 edition the tools and tests play —
## keeps the windows as well. ON (a Custom table): nobody receives priority
## after first-strike or normal combat damage — the damage prevention and
## regeneration steps of [member damage_prevention_window] stay — nor at
## the end of combat ([method MtgGame._pass_closed_combat_window]). What
## triggers in those moments still goes on the stack and resolves, with
## nobody able to answer it: the 1997 game processed its triggered effects
## there and allowed nothing else (`Duel.hlp`, Spell Chain: "only if an
## effect results in a damage prevention step or triggered effects can
## anyone play new spells, and then only the appropriate spells are
## allowed"). The pools, mana burn and the 1997 life check keep their
## boundaries. LIVE.
var no_window_after_combat_damage := false

## A CREATURE'S SHIELDS BEFORE ITS OTHER DAMAGE EFFECTS (the AI campaign of
## 2026-12-11, fplay). Under [member damage_effects_fixed_order] every walk
## takes the engine's fixed order, and that order puts a creature's
## prevention pools — "prevent the next N damage that would be dealt to this
## creature" ([member CardInstance.prevention], its tracked pools) — after
## every other effect: Rock Hydra sheds its heads before its own {R} shield
## is touched, and a 0/0 dies with the shield unused; Personal Incarnation's
## point, a Jade Monolith or Blood of the Martyr sends the damage to a
## player while a shield on the creature waits. The 1997 game spent its
## shields first, in the damage prevention step, before the damage was dealt
## (`Duel.hlp`, Damage Dealing; `@ROCK_HYDRA`: "Select a damage card on
## Rock Hydra.").
##
## OFF — the engine default and EVERY PRESET, the 1997 one included (the
## owner's ruling of 2026-12-11: *"Leave it but lets have a switch in option
## rules for this!"*) — the fixed order is exactly as it was; like
## [member no_window_after_combat_damage], `fifth_value` is the 1997
## PRESET's answer. ON (a Custom table), under the fixed order, a creature's
## pools come before the first of the effects that make it or its side pay
## for the damage — its counters (Rock Hydra), the damage its owner or
## controller takes instead (Personal Incarnation, Jade Monolith, Blood of
## the Martyr) or another creature takes instead
## ([method MtgGame._shields_first]); an event with none of those keeps the
## order (protection still stops it before a shield is spent). Under the
## modern order the creature's controller chooses (CR 616.1) and this
## changes nothing. LIVE.
var shields_before_damage_effects := false


## CR 704.5q — "if a permanent has both a +1/+1 counter and a -1/-1
## counter on it, N +1/+1 and N -1/-1 counters are removed from it" — is
## a MODERN state-based action (Amonkhet, 2017). The Fifth Edition rules
## the 1997 game enforces (manual p.108) have nothing like it: the two
## kinds sit side by side and simply add up.
##
## NOT A FORK OF ITS OWN, and that is deliberate: a fork is an Options
## row, a settings key and a field of the LAN table rules, and this is not
## a choice the original ever offered. It follows the switch that already
## marks the Fifth/Sixth Edition boundary in this engine — the 1997
## damage-prevention step, removed with the Sixth Edition rules overhaul
## (1999) — so the "1997 — Fifth Edition" preset keeps the two kinds and
## both modern presets annihilate them; a hand-mixed ("Custom") table
## follows that fork. Derived, never stored: the referee's game
## (SgTableRules.apply) and every seat's view of the table
## (SgTableRules.options) compute it from the same transmitted forks.
func counters_annihilate() -> bool:
	return not damage_prevention_window


## THE 1997 MANA SOURCES (GitHub issue #29, 2026-12-10: "With 2 swamps in
## play and a dark ritual in hand, Paralyze does not prompt to pay during
## upkeep"). Under the Fifth Edition rules Dark Ritual is a MANA SOURCE,
## not a spell to answer (Duel.hlp, Dark Ritual: "This spell is a mana
## source, not an interrupt"), and a payment may draw on it: "You're
## prompted to provide mana ... At this point, you can draw from your mana
## pool, directly from land, or from any other source you have", and
## "Nothing can interrupt the process of drawing mana from a mana source."
## So a payment a resolution asks of a person (an upkeep's "may pay", an
## "unless you pay") may play a mana source spell from the hand, and the
## question is put whenever that makes the payment possible
## ([method MtgGame.can_afford_cost], [method MtgGame.try_pay]). Under
## the modern rules an instant is never cast while a cost is paid (CR
## 605.3a): the Ritual is cast while the trigger waits on the stack, and
## its floating mana then pays.
##
## NOT A FORK OF ITS OWN, for [method counters_annihilate]'s reason: the
## mana source left the game with the Sixth Edition rules (1999), as the
## damage-prevention step did, so it follows that switch — derived, never
## stored, the same on the referee's game and every seat's view.
func mana_sources_while_paying() -> bool:
	return damage_prevention_window


## DOES A TAPPED BLOCKER DEAL ITS COMBAT DAMAGE? The two rulesets answer
## the opposite of each other (the owner's question of 2026-12-23, "block
## with a creature, say a Samite Healer, and then tap it to do its special
## and it still does combat damage").
##
## 1997, FIFTH EDITION: NO, when it is tapped before the damage. `Duel.hlp`
## says so in three topics. **Dealing Damage**: "If a blocker is tapped,
## then that blocker deals no combat damage. The tapped blocker can still
## be damaged (or destroyed) by the creature it blocked, which still deals
## its damage. Attacking usually requires tapping the attacking creature,
## so attacking creatures deal damage whether they are tapped or not."
## **Fast Effects**: "If a blocker becomes tapped, it will not deal combat
## damage. Any creature blocked by it remains blocked, and the blocker
## might still receive damage." **Damage Dealing**: "Tapped blockers do not
## deal combat damage, though they can certainly receive it." The 1997
## program does what they say: `Shandalar.exe` 0x422294, the combat damage
## routine, runs once for each of the two damage steps, and at 0x42277E it
## leaves a blocker with the tapped bit at no damage; the attackers' loop
## above it asks no such thing.
##
## AND YES for a blocker tapped AFTER the damage: prevention effects are
## used in the damage prevention step, which follows the damage ("any
## damage dealing step during which damage is dealt is followed by a damage
## prevention step"), so a Samite Healer that heals there has dealt its
## point already.
##
## MODERN: YES, always. CR 506.4b: "Tapping or untapping a creature that's
## already been declared as an attacker or blocker doesn't remove it from
## combat and doesn't prevent its combat damage." The change came with the
## Sixth Edition rules (1999).
##
## NOT A FORK OF ITS OWN (the owner, 2026-12-23), for [method
## counters_annihilate]'s reason: it left the game together with the damage
## prevention step, so it follows that switch — derived, never stored. The
## engine asks it through [method MtgGame.blocker_sits_out].
func tapped_blockers_deal_nothing() -> bool:
	return damage_prevention_window


## Read one fork by name (the Options screen and tests address them as
## data). Unknown keys return false rather than erroring, so a stale
## setting from an older build cannot break a duel.
func get_fork(key: String) -> bool:
	return get(key) if key in self else false


## Set one fork by name. Ignores unknown keys, for the same reason.
func set_fork(key: String, value: bool) -> void:
	if key in self:
		set(key, value)


## What modern Magic answers for [param fork]: the opposite of the 1997
## answer unless the entry says otherwise with a `modern_value` — the two
## rulesets have converged on one fork since (free combat damage
## division, Foundations 2024).
static func modern_answer(fork: Dictionary) -> bool:
	return bool(fork.get("modern_value", not bool(fork["fifth_value"])))


## Turn every fork to one edition's answer. "fifth" is the 1997 game's
## ruleset (manual p.108); anything else is modern Magic.
func set_edition(edition: String) -> void:
	var fifth := edition == "fifth"
	for fork in FORKS:
		set_fork(fork["key"], fork["fifth_value"] if fifth else modern_answer(fork))


## One of [member PRESETS] by id, or `{}`.
static func find_preset(id: String) -> Dictionary:
	for preset in PRESETS:
		if preset["id"] == id:
			return preset
	return {}


## The Options screen's name for a preset id; [member CUSTOM_LABEL] for
## anything else, "custom" included.
static func preset_label(id: String) -> String:
	return String(find_preset(id).get("label", CUSTOM_LABEL))


## Turn every fork to one preset's answers: its edition, then its
## exceptions. An unknown id is plain modern — the engine's own default —
## so a stale saved name cannot break a duel.
func set_preset(id: String) -> void:
	var preset := find_preset(id)
	# Plain modern is the "Modern rules" PRESET, its exceptions included:
	# the modern edition alone would switch the sacrifice clauses' wait on
	# (2026-10-13), which no preset does.
	if preset.is_empty():
		preset = find_preset("modern")
	set_edition(String(preset.get("edition", "modern")))
	var except: Dictionary = preset.get("except", {})
	for key in except:
		set_fork(key, bool(except[key]))


## The preset the current flags match exactly — "modern",
## "modern_mana_burn", "fifth" — or "custom" when they match none. The
## Options screen shows this back; one fork off any preset's answer is
## enough for "custom", a fork the presets agree on included.
func preset() -> String:
	for candidate in PRESETS:
		var wanted := RulesOptions.new()
		wanted.set_preset(candidate["id"])
		if matches(wanted):
			return candidate["id"]
	return "custom"


## The first of [member PRESETS] whose answers match every fork named in
## [param known] (key → bool), or "" when none does. For a ruleset an
## OLDER build saved, which knew fewer forks: the forks added since take
## that preset's answers, so a 1997 table stays the 1997 table
## (`Settings._migrate_rules`, `SgTableRules.upgraded`; 2026-10-12).
static func preset_matching(known: Dictionary) -> String:
	for entry in PRESETS:
		var candidate := RulesOptions.new()
		candidate.set_preset(entry["id"])
		var same := true
		for key in known:
			if candidate.get_fork(String(key)) != bool(known[key]):
				same = false
				break
		if same:
			return String(entry["id"])
	return ""


## Every fork answered the same as [param other]'s.
func matches(other: RulesOptions) -> bool:
	for fork in FORKS:
		if get_fork(fork["key"]) != other.get_fork(fork["key"]):
			return false
	return true
