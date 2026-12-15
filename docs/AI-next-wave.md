# The next wave of the AI — a plan, written 2026-09-08, ~~to be done later~~ DONE 2026-09-09 to 09-11

> **Status (2026-10-27): historical.** Every row of the five waves, the
> Angel and the engine pass below is closed — built, built and refused
> by measurement, or swept with no change, each marked where it stands
> (2026-09-09 to 2026-09-11); the knobs are on `AiProfile`.
> Only the two "if wanted" items at the end of the engine pass were
> never built.
> The plan is kept as the record of what was measured and why.

The Deck's third pass is merged (ROADMAP: THE DECK, THIRD PASS,
2026-09-08) and the Forge study is read (`docs/forge/`, a reference and
not a port). What follows is the work that comes next, in the order it
will be built, with each item's knob, rung and measurement pinned to the
paragraph that designed it — so that starting is a matter of opening
this file. Nothing here is built. The owner's word starts it. (2026-10-27:
all of it is built now — see the status note above.)

The rules of the ladder hold for every line (`docs/ai-difficulty.md` §1,
`CONTRIBUTING.md`): a knob on `AiProfile`, off below the rung named and
on above it; no card name in any decision; nothing read that the seat
may not see; ported from a source with a marker at the site (`[forge]`
naming file, lines and commit; `[1997]`; `[s30]`) rather than invented;
measured in the Deck Lab before it is kept — the candidate pair, the
null pair, the control pair replayed game for game (`--sweep`), and the
no-harm matrix — and a cut that measures nothing is written down and not
kept. The two Weissman controls: the Winter 1994–95 list loads; the
1995-05 and 1996 lists hold one proxy each (Chaos Orb, Zuran Orb) and
do not, a pool fact.

---

## Wave 1 — a day of small deterministic wins (all S)

The cheapest first day, in the order the casting note ranks it: P10,
P12, P11's sweep, then the rest.

| # | Knob | Designed in | Rung | What it fixes | Measured by |
|---|---|---|---|---|---|
| 1 | ~~counter order + Power Sink's X, inside `holds_instants`~~ **DONE 2026-09-10, `ranks_counters`** | casting P10 | Magician+ | ~~Mana Drain on the Serra and Power Sink on the Bear, not the first in hand order; Sink's X = their open mana + 1, and no Sink at all when they can pay it and a hard counter is in hand~~ REPRODUCED on one board: a Wizard on eight Islands answering a Serra Angel spent the Drain from a hand of `[Mana Drain, Power Sink]` and the Sink from `[Power Sink, Mana Drain]`, and paid the Sink's X at SEVEN to make a price of one unpayable. Built as a SORT over the counters that can answer this spell (`AiPlayer._counter_order`), five keys and no card name: can we pay for it, does it actually stop the spell, what it costs us now with its X, the narrow card before the wide one, the card we would rather keep. The unless-cost is the card's own oracle line (`_unless_price`) against the planner's source list asked of the other seat (`_their_open_mana`), and the X is that plus one. A THIRD thing the probe found that the plan did not name: the loop RETURNS what `_cast_response` gives it, so a legal counter the mana did not cover ended the search with a PASS — one Island, a Counterspell and a Force Spike in hand, and the Serra resolved. Key 1 fixes it. MEASURED, seed 11: the pairs the plan named cannot see the knob, and the reason is a pool fact — Blue Skies' main deck is two Counterspells and nothing else (0 of 1,000 games differ, and 0 of 1,000 with `--best-of 3 --sideboard on` too), The Deck's counters are four Counterspells plus a Mana Drain that ties them on every key and one Red Elemental Blast that counters BLUE spells (0 of 1,000 against Black-Red Raiders and against White Knights), and `sligh_geeba_1996` cannot be played at all (9 proxies). The pair that CAN see it is Kevin Bane's **Coral Reef** (4 Counterspell, 3 Power Sink, 2 Spell Blast): vs White Knights **35.3% → 36.4% at 4,000 games an arm (+1.1 ±2.1)**, vs Big Green 35.9% → 37.4% at 1,000 (+1.5 ±4.2), with 140 of 1,000 games differing from the null and 14 flipped to a win against 4 flipped away. Control `big_green` vs `mountain_artillery` byte-identical to its own null in every arm of six runs |
| 2 | ~~the mulligan's low-land escape, in `AiMulligan.KEEP_LANDS`~~ **DONE 2026-09-10 — a plain correction, no knob** | casting P12 | all | ~~a Channel/Lotus deck keeps its one-lander when the library holds fewer than one land in seven~~. THE NOTE'S OWN ESCAPE MEASURES NOTHING HERE: Forge's `library / landsInDeck > 6` fires on ONE of the 217 decks this pool can load, and `wc1994_lestree` — the deck named to measure it on — is at 3.05 cards per land and does not load at all (Chaos Orb). What was actually wrong is one line up from it: the keep band read `land_count` at BOTH ends where its floor meant MANA, so five Moxen, a Black Lotus and a Mana Crypt counted for nothing and a seven of one Island and two Moxen went back as "1 land in 7". The floor now reads `AiMulligan.mana_sources`, the ceiling still the lands (a Mox is a spell), and the colour check reads the free sources too. Named by shape, one-directional, and no knob invented — `mulligans` already owns the judgement at every rung | measured: 69 of 217 loadable decks hold one of the seven cards, nineteen of them 1997 enemy decks. Sevens thrown back, 4 000 hands a deck: The Deck 20.2 → 8.3%, 22.6 → 9.8%, 36.2 → 16.6%; Dracur 33.6 → 22.2%, Prismat 30.5 → 17.9%, Kiska-Ra 29.6 → 21.1%; the landless `twist_of_fire` 100 → 3.1% (mean kept hand 4.00 → 6.97); the shipped five unchanged to the tenth. The Lab, `--mulligan on --sweep mulligans=on,off` at 2 000 games an arm over four pairs, two trees: a WASH (669 won / 630 lost of the 1 299 games that ended differently), with every `off` arm and every arm of `big_green` vs `white_knights` byte-identical across the trees — 24 000 games, not one different |
| 3 | ~~`W_HAND` sweep 1.5 / 2.0 / 2.5~~ **DONE 2026-09-10 — swept, NO CHANGE, the incumbent 1.5 stays** | casting P11 | — | ~~may move the Deck mirror more than any knob~~ — it moves it by −0.2 ±3.1. `Evaluator.position_score` now takes an optional profile and reads `AiProfile.w_hand`, so the question is one command; the answer is that the three arms are indistinguishable. The finding under it: `W_HAND` has exactly TWO readers — `_combat_tolerance`'s `> 5.0` posture flag and `_level_value`'s Balance price — so a full point on the weight changes 6 games of 2 000 on the control pair | 2 000 games an arm, seed 11, control `big_green` vs `mountain_artillery` (`sligh_geeba_1996` does not load — Dwarven Ruins — so Mountain Artillery is the aggro seat, and the Deck mirror is `the_deck_playable` vs `the_deck_weissman_1996_02` since the 1996 list does not load either): mirror 51.8 / 51.8 / 51.6 / 51.6, vs Mountain Artillery 39.2 / 39.2 / 39.4 / 39.1, `big_green` vs `white_knights` 53.8 / 53.8 / 53.8 / 53.8. The 1.5 arm is byte-identical to the null on all three pairs and on the control (0 of 2 000, four times over); 2.0 and 2.5 move the control by 6 and 12 games, which is why P11 said it can have no true control |
| ~~4~~ | ~~`reads_gaze`~~ **DONE 2026-09-10** | combat P3 | Sorcerer+ | ~~attacking into a Cockatrice, ignoring rampage, tapping into a Royal Assassin~~ — all three built at `_dies_to` / `_best_block_for` / `_attack_risk` / `_build_combat_model`, each a printed line read as a shape. Measured: `docs/ai-difficulty.md` §4 — Big Green vs Forest Dragon 77.8% → 79.3% (+1.5 ±2.5), vs A Royal Pain 65.8% → 68.3% at 2 000 and **66.6% → 69.1%, +2.4 ±2.0 clear of zero, at 4 000** | the note's pairs at 2 000 games; control `big_green` vs `white_knights`, byte-identical in every arm. Measured at EVERY RUNG as the note asked: −1.2 / +2.1 / +2.7 / +2.6, monotone and negative at the Apprentice, so the numbers and the ramp ruling agree. The RAMPAGE half is not measurable at all — no deck in `decks/` holds one of the pool's seven rampage cards — and is pinned by `tests/ai/` alone |
| ~~5~~ | ~~`reads_manlands`~~ **DONE 2026-09-10** | combat P7 | Sorcerer+ | ~~a Factory with `{1}` up counted as a blocker~~ — and, in the same knob, ours animated to BLOCK: the two halves of one fact, shipped together because either alone is a lie. Measured: `docs/ai-difficulty.md` §4 — The Deck vs Big Green 42.0% → 44.5% (+2.5 ±3.1, 56 games won against 6 lost of the 62 that turned) | `the_deck_playable` vs `big_green`; **`sligh_geeba_1996` CANNOT BE PLAYED — nine proxies, the Lab exits 2** — so Mountain Artillery stands in (39.4% → 40.4%), and Big Green vs The Deck is the ATTACK half on its own (−0.1 ±3.1, 0 games won of the 3 that turned: the proof that the halves must ship together). Control `big_green` vs `white_knights`, byte-identical in every arm |
| 6 | ~~`tutors_for_the_turn`~~ **DONE 2026-09-10** | casting P9 | Sorcerer+ | ~~Demonic Tutor takes a land when short, then a card castable next turn, then the card worth most on THIS board~~ Built as designed, on the seam a card ask whose candidates all sit in the LIBRARY (`AiPlayer._tutor_ask`) — which is Demonic Tutor, Untamed Wilds, Land Tax, Transmute Artifact and Aladdin's Lamp, and nothing else the pilot is asked. The three steps are `_land_light` + no land in hand + nothing the board's own mana can cast (Forge's three clauses, the third asked of the mana we HAVE rather than of what is untapped, because a search resolves with its own payment tapped); then the candidates next turn's mana reaches; then `_tutor_worth`, which is `_sweep_value` for a sweeper, `_level_value` for a leveller and the printed worth for everything else. Measured: a WASH that removes a visible malfunction — The Deck vs `white_knights` +0.7 ±4.0 at 1 000, vs `black_red_raiders` +0.6 ±4.3, control byte-identical in every arm, and the census is the argument: over 150 logged games the null's Demonic Tutor named exactly THREE cards out of the sixty in the deck (Jayemdae Tome, The Abyss, Nevinyrral's Disk) and never once a land, where the knob names six and fetches a Balance eleven times and a City of Brass twice | The Deck vs `white_knights`, `black_red_raiders`; control `big_green` vs `white_knights`. TWO POOL FACTS: `sligh_geeba_1996` cannot be played (9 proxies) and neither can `necropotence_1996` (6 proxies — and it holds no tutor, so the pair the plan named could not have exercised the knob from seat A either) |
| 7 | ~~`holds_x_burn` (the hold half; the chain is wave 3 work)~~ **DONE 2026-09-10** | casting P7 | Sorcerer 3, Wizard 5 | ~~the two-point Disintegrate at a Bear on turn three; `in_danger` must read their clock~~ REPRODUCED (a Wizard on three Mountains Fireballed a Grizzly Bears for two) and built as a hold inside `_size_x_burn`'s creature branch, on the REACH rather than on the shot: gating on the X actually paid refuses a Fireball for four at a Serra Angel for a game's first nine turns, which `test_ai_capabilities.gd` has pinned as correct since the Fireball was first sized — and Forge's `dmg` is its own maximum X too. `AiPlayer._in_danger` is [member AiProfile.chump_threshold] read a fourth time against `_damage_after_value_blocks`: their whole board as attackers, ours as blockers, so a swing three Walls of Stone eat is no clock. Lethal is returned before the hold is asked and the face arm still runs under it. MEASURED, seed 11, 1,000 games an arm: a WASH on both pairs (White Knights 53.9% null / 52.9% at 3 / 53.6% at 5, ±4.4; Big Green 48.0 / 48.0 / 47.6) with the knob plainly firing — 119 and 296 of 1,000 games differ from the null at 3 and 5 against White Knights, 39 and 189 against Big Green — and the null replayed game for game (the `0` arm is byte-identical to the null in 1,000 of 1,000, both pairs). Control `blue_skies` vs `white_knights` 701-299 byte-identical in every arm of both runs. The CHAIN half stays wave 3's |
| 8 | ~~the next-attack test, inside `levels_boards`~~ **HALF DONE, HALF DID NOT REPRODUCE, 2026-09-10** | casting P14 | Sorcerer+ | ~~Wrath at a board that kills us next turn even when we are ahead on value~~ **DID NOT REPRODUCE — it was built on 2026-09-08 and nobody had noticed.** `times_sweeps`' RELIEF (`AiPlayer._sweep_relief`) already reads their next attack through the block planner and adds `LETHAL_WORTH` when the attack as it stands is lethal and the sweep's remainder is not, at the SAME rung. Reproduced on the row's own board — our Colossus of Sardia (worth 18) against five Savannah Lions (15) at six life, the raw swing −8.00 and against the sweep: the shipped Wizard prices the Wrath at 1008.00 and casts. A second copy of that test under `levels_boards` would fire on exactly the boards `times_sweeps` already answers, so it was not built; the board is pinned in `tests/ai/test_ai_land_sweep_2026_09_10.gd` so nobody builds it a third time. ~~Armageddon only when our creatures out-value theirs~~ **BUILT**, as THE LAND SWEEP inside `levels_boards` (`AiPlayer._land_sweep`): a sweeper whose every kill is a land is priced by `Evaluator.land_value` rather than by a head count, and the clock their board gets through that ours does not is charged against the swing. A WASH that removes a malfunction (−0.1 ±2.0, +0.0 ±2.1 at 4 000 games an arm; the whole knob on those pairs is +2.5, which is the leveller's 2026-09-07 number), control byte-identical in every arm, and THREE CUTS are written down in `docs/ai-difficulty.md` §4 because the first two measured worse: Forge's own `evaluateCreatureList` comparison is power-plus-toughness here, so an Ironroot Treefolk outweighs two Savannah Lions and the white weenie deck reads as behind against the wall it is walking past | Armies of Light (4 Armageddon) vs `big_green` / `white_knights`, and High Priest vs `big_green`; control `big_green` vs `mountain_artillery`. POOL FACT: `sligh_geeba_1996` cannot be played (9 proxies), and The Deck holds no all-lands sweeper, so its pairs read the LEVELLER and not this reading |

Two of the third pass's open rows belong here, being the same size:

* ~~**Animating a Factory to BLOCK** — the mirror of
  `_would_attack_once_animated` probed at the moment
  `_defensive_combat_response` already owns; goes with `reads_manlands`
  (row 5), the two halves of the same read.~~ **DONE 2026-09-10**, under
  `reads_manlands` and exactly as described: `AiPlayer._combat_animation`
  at their declare-attackers, `AiPlayer._would_block_once_animated` as
  the probe, and the body bought only when the declaration would use it
  AND it comes back — `_animation_value`'s own refusal mirrored, because
  what animates is almost always a land.
* ~~**`trusts_abyss` and the shelter cast** — a creature let through as
  the next meal sheltered by a cheaper creature cast after it (Blue
  Skies' fliers, the −0.3), and a second copy let through as level with
  its twin: the "after" board read once more after our own main
  phase.~~ **DONE 2026-09-10**, both halves, as an EXTENSION of
  `trusts_abyss` rather than a knob of its own — the knob's promise is
  *the counter is kept because the feeder answers this creature*, and
  both rows are boards where it does not. The twin is one comparison in
  `AiPlayer._is_next_meal` (`<` became `<=`: a feeder takes one body a
  turn); the shelter is the "after" board read once more
  (`AiPlayer._shelter_swing`), priced at what the displacement buys them
  and read BEFORE `counter_threshold`, because the whole point of it is
  a one-drop the bar would never look at. Measured on the pair the third
  pass flagged with its −0.3: The Deck (playable) vs Blue Skies at 1 000
  games an arm, seed 11, run on both trees — the knob's own delta goes
  from **−1.9 ±4.4 to +0.9 ±4.4**, every `off`, `null` and control arm
  byte-identical between the two trees (5 000 games, not one different),
  and of the 36 `on`-arm games that end differently **32 are won and 4
  lost**.

## Wave 2 — timing and the counter's mind (M)

The two gaps a human notices first (`docs/forge/README.md`, verdict 3
and 4).

| Knob | Designed in | Rung | What it fixes |
|---|---|---|---|
| ~~`develops_late`~~ **DONE 2026-09-10 — BUILT, MEASURED AND REFUSED; every preset ships it OFF** | casting P1 | ~~Sorcerer+~~ no rung | ~~everything cast in main 1; the land drop played before it is needed~~ REPRODUCED and not in doubt: a Wizard on four Forests with an Ironroot Treefolk in hand plays the land, casts the Treefolk and stands at their declare-blockers with all of it shown and nothing open. Built whole — Forge's `castPermanentInMain1` list read off `EffectIntent` and the board (a win, floating mana, haste, a non-creature mana source, what changes THIS combat), the mana sink held with it, and the land drop under Forge's own four guards. **THE ROW'S OWN HAZARD IS REAL AND IT IS THE PILOT'S OWN ATTACK**: a card held for Main 2 is mana that looks open in between, and Big Green's Llanowar Elves — tapped for mana in Main 1 at HEAD, so never an attacker — is sent the moment the hold leaves it untapped (mana sources attacking 1.49 → 3.00 a game, a whole cast fewer each game, first sweep −4.7 ±4.4). `AiPlayer._main2_mana_held` is Forge's `reserveManaSourcesForMain2` and closes it to −0.5. **AND THE ANSWER IS STILL NO**: nine pairs at 1,000 games an arm read −0.5, −0.2, +0.8, −2.0, −0.8, −2.9, −1.1, −3.1, −1.8 — eight of nine against the knob, none clear of its interval, a drift of about a point and a quarter — and **the PAIRED count is the instrument that is clear**: 748 of the 8,825 games that ended differently changed hands, 316 to a win and 432 away, where a fair toss sits at 374 ± 14. The ladder's own rule is that a capability is as good or better one rung up. No half explains it (the land drop alone flips one game each way of 1,000; `pumps_to_attack` pinned off on both seats leaves the loss where it was). What the row needs is an opponent that PUNISHES an open board — `holds_tricks` and a hand read — since hiding a card from a seat that never guesses is a cost with no buyer. Control: the forty-FACTORY pair, `DeckLab/README.md` |
| ~~`EffectIntent.wheels` — the field first~~ **DONE 2026-09-10** | casting P5 | — | ~~a prerequisite of the next two rows~~ — built as a READER and no knob, because a field that says what a card does is not a difficulty. `EffectIntent.wheels` is the number of cards each player is left holding (Wheel of Fortune, Timetwister: seven) or `WHEEL_REDRAW` when the count is each player's own hand size (Winds of Change) — the COUNT and not a flag, because a fixed refill hands whoever has the emptier hand a pile and a reroll nets nobody anything. Read off the effect's own `describe()` line, the `_aimed_discard` precedent, with `unknown` deliberately still set so every older reading is unchanged; Mind Bomb (discards, never refills) and Eureka (empties a hand onto the table, draws nothing) are refused by shape and pinned as such. **The pool holds exactly three**, and a census test says so. Its first consumer is `counters_by_shape`'s wheel clause |
| ~~`counters_by_shape`~~ **DONE 2026-09-10, Sorcerer+ BY MEASUREMENT** | casting P2 | ~~Wizard (the ALWAYS half at Sorcerer if it measures)~~ Sorcerer, Wizard | ~~counter by what the spell does; Weissman's rule~~ REPRODUCED in four numbers — Wrath of God prices at 5.00, Fireball at 2.50, Time Walk at 3.00, Wheel of Fortune at 4.00 — so a Sorcerer watched a Wrath take four Serra Angels off its own table and every rung let a Fireball for eight resolve at eight life. Built as `AiPlayer._counter_shape`: ALWAYS / NEVER / ask-the-bar, five ALWAYS clauses and no card name. **MEASURED: The Deck (playable) vs Mountain Artillery 40.2% → 51.6% (+11.4 ±4.3), 122 games flipped to a win against 8 flipped away; vs Black-Red Raiders 42.7% → 49.9% (+7.2 ±4.4)**; vs White Knights −0.1 ±4.0. At every rung on the first pair: Apprentice inert, Magician +0.3, **Sorcerer +12.0 ±4.3**, Wizard +11.4 — so the note's conditional is answered by the number and the whole knob goes at Sorcerer. THE LAB REWROTE ONE HALF: P2's NEVER rule as written measured −1.7 with 3 games won against 20 lost, because The Deck let every White Knights creature through on the strength of ONE Swords; the answer must be SPARE (`answers > their creatures in play`) and it then reads −0.1 with 2 against 3. P2's SIXTH clause — the steal — DID NOT REPRODUCE and was not built: `_try_counter` has priced a Control Magic by the Serra Angel it names since long before this knob. Control byte-identical in every arm of six runs |
| ~~`reads_lethal_x`~~ **DONE 2026-09-10, the pilot's half; the defender's half is one line of the row above and one that did not reproduce** | casting P6 | Sorcerer+ | ~~Channel-Fireball as the pilot~~ REPRODUCED: `MtgGame.pay_life_for_mana` had never been called by any seat in this AI's life, so a Wizard holding Channel and Fireball cast Channel into an empty board on turn three and finished with the card in the graveyard and its life at twenty. Built as ONE action — the life is paid and the spell fired together, so no rung can pay for mana it fails to spend — over TWO printed shapes, the aimed burn and the sweeper that hits players (Channel-Hurricane is the 1997 Summoner's own kill). MEASURED as a WASH THAT REMOVES A MALFUNCTION: Summoner vs White Knights −0.1 ±1.8 and vs Big Green +0.2 ±1.9 at 2 000 games an arm, with **829 of 4 000 games ending differently and 3 flipped to a win against 1 away**. ~~"X equals my life" as the defender~~: the counter half is one of `counters_by_shape`'s ALWAYS clauses exactly as P6 asks, and the **Circle of Protection half DID NOT REPRODUCE** — with the 1997 prevention fork on, the shipped pilot already answers a lethal Fireball with the Circle and lives; with the fork off there is no window for any seat, which is a ruleset and not an AI gap |

With it, the third pass's **Time Walk's worth beyond the draw** — the
untap, the attack and the land drop priced, so a Walk waits for a
Factory attack instead of going off on an empty board — which is
`extra_turns` read on our own side.

## Wave 3 — the combat reads (M)

| Knob | Designed in | Rung | What it fixes |
|---|---|---|---|
| ~~`reads_race`~~ | combat P1 | Sorcerer+ | ~~the tolerance moves with the two clocks, the block trade margin with it~~ **HALF SHIPPED, HALF REFUSED 2026-09-10.** The BLOCK MARGIN ships and is a wash that removes a malfunction: rung 2 of `_best_block_for` takes a voluntary trade at `attacker_value + 0.5` at twenty life as at four, so our Serra Angel traded itself for a Craw Wurm while one turn from winning at 20 against 4, and our Craw Wurm let an Erhnam Djinn through at 8 life because it was worth ONE POINT more. `AiPlayer._trade_margin` reads P1's three states (−0.5 / +0.5 / +1.5) off two clocks of public numbers, with a dead band of a turn and `RACE_HORIZON` (four turns) under it — the horizon is the tree's, because the clamp saturates on a 20-20 board and the first cut refused a Rasputin Dreamweaver a trade the suite has pinned since 2026-09-04. Twenty-matchup matrix −0.6 to +0.8, 63 won to 48 lost; four pairs at 2 000 an arm +0.6 / +0.2 / +0.1 / +0.0. **THE TOLERANCE HALF — P1's headline — IS REFUSED**: built with the floor and the horizon, it ended 42 games in a win against **170 in a loss** over the eight starter matchups it moves most (White Knights vs Black-Red Raiders −3.1), and without the evasive clock 58 to 165, so it is the clamp itself; it moves the deck P1's own Risk paragraph says it must not. The block half alone reads 16 won to 17 lost on the same eight. **AND IT DOES NOT ANSWER `crack_back_margin`'s question**: `_attack_is_reasonable` returns on `risk < 0` before any bar is read, so the Air Elemental is declared on both arms |
| ~~`reads_pumps`~~ | combat P2 | Sorcerer+ | ~~a bear into a Frozen Shade with Swamps up~~ **SHIPPED 2026-09-10** — a wash that removes the malfunction (+0.6 / −0.3 / −1.0 on three pairs at 2,000 an arm), and the note's own risk arrived on DEFENCE: read in both directions it measured −3.2 against Mountain Artillery, so the power half is asked only where a body of ours is being SENT into theirs (`docs/ai-difficulty.md` §4) |
| ~~`reinforces_blocks`~~ | combat P4 | Sorcerer+ | ~~Wall of Stone plus Grizzly Bears kill the Craw Wurm~~ **SHIPPED 2026-09-10** — a GAIN, and the note's own headline board is the one thing in it that does not add up: a Wall of Stone is 0/8, so that pair deals TWO to a toughness of four. What DOES reproduce is the ladder returning too early — rung 1.5's free absorb sits above the trade and the gang, so a wall blocks alone every time and two Walls of Swords watched a Serra Angel walk away for nothing. `AiPlayer._reinforce_blocks` is one pass over the finished plan: safe bodies free, then ONE that dies to close the kill exactly, priced on what the pair actually RISKS. Priestess (8 walls) vs Big Green 6.6% → 10.9% (**+4.4 ±1.7**), vs Blue Skies 1.5% → 3.4% (**+2.0 ±1.0**), both clear of zero; 110 won to 42 lost across the twenty-matchup starter matrix (`docs/ai-difficulty.md` §4) |
| ~~`holds_tricks`~~ | combat P5 / casting P13 | Wizard | ~~the bait attacker sent on the strength of the Giant Growth, its mana booked~~ **SHIPPED 2026-09-10** — a GAIN, and the malfunction is measured rather than argued: over 200 whole games of Big Green vs White Knights the pilot reached declare-blockers holding a pump instant **2 051 times and could no longer pay for it in 531 of them (25.9%)**, because `_held_reserve` books removal, a draw and a counterspell and skips a pump outright. `AiPlayer._trick_reserve` puts the pump's cost into that same reserve, on our own turn only, before the blocks only, and only where there is a BAIT — the rider's own pair of readings asked one phase earlier — so an empty board over there books nothing. Big Green vs White Knights 54.1% → 55.4%, Beast Master (4 Giant Growth) vs White Knights 20.5% → 21.9%, vs Mountain Artillery +0.7, vs Black-Red Raiders +0.4; no single delta clear of its interval and **104 flips won to 28 lost** across the four pairs, which a coin does not do. **P5's OTHER HALF DID NOT REPRODUCE** and is not built: *remember the body's id so the response prefers it* answers a question the response was asked in ONE declare-blockers step in 200 games. Pool fact: the shape is Giant Growth and Righteousness and nothing else, only Big Green holds one of the five starters, so 16 of the 20 starter matchups are byte-identical |
| ~~`crack_back_margin`~~ | combat P8 | Wizard | ~~the crack-back search asked below lethal, at the chump line~~ **BUILT, MEASURED AND REFUSED 2026-09-10 — the knob exists and every preset ships its null (0 = today's gate).** The row reproduces (our Air Elemental against two Craw Wurms at 14 life: the null swings for four and takes twelve back to sit at 2; at 6 it holds the body and blocks) and the gate is one line, `reach >= life - crack_back_margin`. The Lab said no: twenty arms at 0/6/10, seed 11, control PASS byte-identical everywhere, **not one delta clear of its interval** and the flips a coin (212 won to 228 lost at 6). Where it moves a deck systematically it moves the CREATURE deck the wrong way — Big Green vs Blue Skies −2.4 then −4.3, a green deck that stops attacking into a deck it cannot block. THE COST BUDGET WAS MET WITH ROOM (0.92–1.06× the null's seconds per game against P8's two), so the cost is not what refused it. Kept as a field on `w_hand`'s precedent so the question is one Lab command; what it actually needs is `reads_race` |
| ~~`holds_x_burn`, the chain half~~ | casting P7 | Sorcerer+ | ~~two burn spells that kill together: the first sized for its share, the second's cost booked~~ **SHIPPED 2026-09-10 as an EXTENSION of `holds_x_burn`, not a knob of its own** — the two halves would contradict each other at a reach the hold refuses, and Forge arranges it the same way (its chain chance is forced to 100 exactly where its hold stops refusing). REPRODUCED: a Fireball and a Lightning Bolt on four Mountains, a Serra Angel across the table, and the pilot PASSES — `_best_victim` asks `EffectIntent.kills` of ONE card at a time and both answer honestly. `AiPlayer._burn_chain` sizes the X to its SHARE, refuses the pair unless one plan pays for both, and books the partner in `_held_reserve`; `AiPlayer._finishes_damaged` releases the second half, because a shot that borrows MARKED damage cannot wait for their end step (CR 514.2). A second X spell is refused on arithmetic — each pays a coloured pip of overhead, so one reaches further alone than two do. **A WASH ON THE SCOREBOARD** and a malfunction removed; the pool facts are below |

And the third pass's ~~**Disk deferral**: `times_sweeps` holds an
activated sweeper only from the moment it is offered in their combat, so
a Disk worth firing in our main phase still fires there; the deferral is
the relief read one phase earlier, and the "after" board must apply the
statics the sweep removes (a Moat the Disk takes no longer holds the
ground).~~ **SHIPPED 2026-09-10, both halves, as an EXTENSION of
`times_sweeps`** — the knob that offers the later moment is the knob that
may defer to it. REPRODUCED: a Disk and two Jayemdae Tomes of ours
against three Grizzly Bears went off in our own first main phase, both
Tomes in the graveyard, on a turn where waiting cost nothing.
`AiPlayer._defers_sweep` waits while a creature of theirs could attack —
in our main phase AND at their upkeep, which is also one phase earlier
than their combat, a correction a probe made rather than the design — and
fires at home when no combat is coming, so the Disk under our own Moat
still goes off rather than waiting on a moment the Moat has refused.
`AiPlayer._ground_the_sweep_opens` is the statics half: at two life with
a Moat and a Disk against a Serra Angel and a REGENERATING 2/2 the relief
read **1008.00** and now reads 4.00. **THE NOTE'S OWN EXAMPLE CANNOT SHOW
IT and that is recorded rather than forced**: a Nevinyrral's Disk kills
every creature a Moat was holding, so the after-board is empty and the
clause changes nothing — the boards where it bites are the ones where a
creature SURVIVES the sweep, which under a Disk means a regeneration
shield (the Disk's printed line carries no clause against regeneration).

## Wave 4 — the old loops (S–M; `docs/arzakon.strategy` §4)

Forge knows none of them; these are ours. The measure is the median turn
the loop first runs, from `games.csv`, beside the win rate.
*(Readable since 2026-12-15 with `--cards`: `first_turn_median` in `cards.csv`, per arm, and each game's own first turns in the `a_played` cell of `games.csv`.)*

| Knob | Designed in | Rung | Loop |
|---|---|---|---|
| ~~`counts_the_race`~~ **DONE 2026-09-10 — Wave 4 and the plan closed** | casting P3 | Sorcerer+ | ~~decking as the clock: Millstone, Braingeyser at us, a Timetwister into the smaller library. Two liability rows were closed onto this one and both want the same thing from it — a HORIZON, the turns a game has left~~ REPRODUCED four times, and the first is not a mispricing but a decision the pilot had never made: **a MILLSTONE IS NEVER ACTIVATED** — `{2}, {T}: target player mills two cards` falls out of `AiPlayer._ability_option`'s last `else` ("pumps, regeneration, mana, untaps, unknowns") because nothing there has an arm for a payload that is a card off a LIBRARY, and with their library at **two**, where the mill is the game (CR 704.5b), the option is still `{}`; **our own Millstone made no difference to the pace** — 12 cards against their 30 is a race we hold by two turns and `_library_slack` answered `1 << 20`, "the race is lost already"; **their Millstone priced at 2.60** while the one Disenchant took a Jayemdae Tome at 4.20 with our library at six; and **a Timetwister cast at 11.50 into a library of three** with twenty cards in their graveyard, handing it back at 21. Built as ONE reading: the RATE a library loses cards at (`_mill_rate`, a `{T}` mill counted once because the tap is what makes a rate), the CLOCK in turns (`_deck_clock`), the pace counting turns instead of cards, the mill bought at `LETHAL_WORTH` when it decks them and at a card's worth at the mana sink otherwise, `_mill_relief` for taking one of theirs off the table, and `_hands_back_the_race` for the wheel that shuffles the GRAVEYARDS back (`EffectIntent.wheel_recycles`). **THE HORIZON QUESTION THE FOUR ROWS SENT HERE IS ANSWERED, AND THE ANSWER IS NO** (`docs/ai-difficulty.md` §5): a library is the one quantity in this game that never grows back, so a rate taken off it is a fact and `library ÷ rate` is an honest number of turns — while a combat clock changes the moment a creature is cast (which is why `RACE_HORIZON` saturates at four), a toll stops when its permanent leaves, a rebuild is half hidden in a hand, and what a Moat still answers is a question about the cards left in a LIBRARY, a hidden zone this AI may not read. So the general turn horizon is REFUSED with its reasons written down, the decking clock is the only one built, and it needs no new constant — the bound is `PACE_HORIZON`. **A WASH ON EVERY WIN RATE and it says so** — +1.4 ±3.0, +0.8 ±2.5, +0.6 ±2.1, +0.1 ±1.4, not one clear of its interval — but all four arms positive, 1 084 of 8 000 games ending differently and **88 flipped to a win against 28 away**, where a fair toss over 116 sits at 58 ± 5.4; it ships on `runs_loops`' and `holds_x_burn`'s precedent, and because it removes a malfunction the Lab cannot even reach. **THE POOL CANNOT MEASURE THE MILL AT ALL**: Millstone is the only `MillEffect` in the pool, five decks play one in the maindeck and **NOT ONE LOADS** — `ptcs_regnier`, `ptcs_loconto` and `wc1995_redi`, the three P3 names for its own measurement, among them — so the mill half is pinned by `tests/ai/` alone, as The Rack's slope is. The measurable half is the wheel, in the games P3 itself prescribes (`--lives 400,400`, two long control decks). **AND HALF OF P3's CLAUSE (b) IS NOT BUILDABLE**: the draw-that-decks-us was already `counters_by_shape`'s third shape, and a Millstone ACTIVATION cannot be countered by anything — `TargetSpec.Kind` has `SPELL` and no `ABILITY` |
| ~~`minds_the_vise`~~ **DONE 2026-09-10** | casting P4 | Sorcerer+ | ~~the hand under a Vise or a Rack, the board under a Moat~~ REPRODUCED three times over: a Wizard holding seven with a Black Vise across the table went on drawing (the Jayemdae Tome's tick offered at a hand of five, where `_draw_need` already returns exactly **0.00** — so half of clause (a) was built before the row was written), cast a Grizzly Bears at its printed 4.00, and sent its one Disenchant at a **Jayemdae Tome (4.20) instead of the Vise (1.00)** that was squeezing it for three a turn; a Moat with two Craw Wurms of ours behind it priced at **3.20**. Built as three readings, all of them zero with no such permanent on the table: THE ROOM, THE RELIEF and THE PRICE. **THE NOTE'S RACK CLAUSE IS ONE SUBTRACTION OUT** — *"The Rack shares (a)-(c) with the threshold at three"*, but the Rack's X is three MINUS the hand, so emptying a hand under one takes the maximum instead of nothing; the reading is the SLOPE, which gets the Vise, the Rack and Storm World right and is one-directional (it may refuse a draw, never demand one). **P4's `PACE_HORIZON` CLAUSE IS REFUSED and the reason is this repository's own ruling of the same day** (the `TOLL_BEATS` census): a stream times a horizon, and there is no horizon here — every reading prices ONE BEAT. **P4's LAST CLAUSE IS THE DEFENDER DISCOUNT UNDER ANOTHER NAME** and that constant was measured and refused the same day, so it was left. **The Deck (Feb 1996) vs Astral Visionary's four Black Vises 45.9% → 52.7%, +6.8 ±4.4, clear of zero, 92 games flipped to a win against 24 away**; control Big Green vs White Knights 533-467 byte-identical in every arm. **ALL FOUR DECKS P4 NAMES FOR ITS OWN MEASUREMENT ARE UNPLAYABLE** and The Rack's two decks are as well, so the slope is pinned by `tests/ai/` alone |
| ~~`runs_loops`~~ **DONE 2026-09-10** | casting P5 | Wizard | ~~Time Walk priced as a turn; Regrowth on the Walk; the Twister that restarts it~~ REPRODUCED at one seam, three times: a **Wheel of Fortune priced at 4.00 with our hand at seven and theirs at nothing AND at 4.00 with ours at one and theirs at seven** — the same number for a gift of six cards and a gain of six; **Time Walk at 3.00 behind three Serra Angels** (the flat 3.0 `docs/arzakon.strategy` §5 names), 20.70 now; and a **Regrowth taking the Serra Angel over the Time Walk**, 10.00 against 3.00, which is why §3C's loop could never start. `EffectIntent.wheels` — built the same morning and the field P5 asked for — is what the wheel arm reads. The ORDER is a value and not a fourth rule: a turn taken with a returner in hand is credited the card it does not spend, which puts the Walk ahead of the Regrowth beside it. **A WASH ON EVERY WIN RATE and it says so** — +2.2 ±4.1, +3.1 ±3.6, +2.7 ±3.9, +1.6 ±3.8, not one clear of its interval — but all four arms positive, 834 of 4 000 games ending differently and **142 flipped to a win against 46 away**, where a fair toss over 188 sits at 94 ± 6.9; it ships on `holds_x_burn`'s and `reads_pumps`' own precedent. **BOTH DECKS P5 NAMES CANNOT BE PLAYED** (Zuran Orb), and of the twenty-nine decks holding all three pieces only nine load, each with exactly one of each because all three are restricted — so the loop is rare by construction. **P5's OWN MEASURE IS NOT IN THE LAB**: `games.csv` carries no card, so "the median turn the loop first runs" cannot be read from it *(it is since 2026-12-15: `--cards`)* |

## Wave 5 — the veto and the evaluator (M / L)

| Knob | Designed in | Rung | What it fixes |
|---|---|---|---|
| ~~`checks_before_casting`~~ **DONE 2026-09-10** | casting P8 | Wizard | ~~Forge's one-ply safety veto on `Evaluator.position_score` with a projected position — no game copy~~ REPRODUCED on the third board tried: a **Savannah Lions cast in front of an untapped Prodigal Sorcerer**, pinged off the table before it blocked once, the card gone and the pilot reading the cast as a gain. Built with no game copy at all, because `position_score` is a sum of four counted quantities and the position after a cast is therefore ARITHMETIC (`AiPlayer._cast_projection`). THE ANSWER IS THE ONE THE TABLE IS ALREADY SHOWING and no other — an activated ability on THEIR battlefield they can pay for now that would take the body straight off again (`AiPlayer._answered_on_arrival`), their open sources counted as `_shieldable` counts them, the effect read as a shape. IT ABSTAINS unless that answer is there (the note's own "pessimistic projection that never casts" answered) and `_in_danger` lifts it, which is Forge's own escape. **THE NOTE'S OTHER CLAUSE IS NOT BUILT and the reason is structural**: the guessed Bolt is gated on `AiMatchMemory.copies_seen`, and `AiMatchMemory` belongs to the SIDEBOARD — no `AiPlayer` carries one and free play has none, so the clause would have been inert in the very runs that measure it (`docs/ai-difficulty.md` §5) |
| ~~evaluator constants~~ **MEASURED 2026-09-10 — NOT SHIPPED, the incumbent constants stay, and the ability to ask ships instead** | combat P6 | all, no knob | ~~Terror on the Wall of Stone (7.0) instead of the Hypnotic Specter (5.5): a toughness-scaled defender discount, +0.5 per ability~~ REPRODUCED TWICE — a Swords to Plowshares takes the Wall over the Specter and a Control Magic STEALS the Wall over the Specter, cast and resolved through the real path — and **the note's own Terror cannot be played**: it may legally target neither of the two cards the note contrasts the Wall with (the Specter is black, the White Knight has protection from black). Its arithmetic is also one subtraction out: `-(toughness*0.4+1.0)` on eight stat points is **3.8**, not 2.8, and 3.8 is where Forge puts the card. Measured with the two numbers carried by the profile for the run (`defender_scale`, `ability_bonus` — fields, not knobs, shipping at the evaluator's own 0.0, no rung moving them), so P6's own "a null build kept in a worktree" became one command. THE DEFENDER DISCOUNT on all nine wall pairs the pool can play (four of them MIRRORS): **1 340 of 9 000 games end differently, 65 flipped to a win and 56 to a loss, +0.8 SE — a coin**, no pair below its negative interval and none above its positive one. THE ABILITY BONUS on the WHOLE twenty-matchup starter gauntlet: **1 757 of 20 000 differ, 91 won to 104 lost**, if anything the wrong way. A wash that removes a malfunction ships for a KNOB; a constant with no null needs more, and it does not have it. Baseline: the discount leaves the manual's own `pays_sacrifices` sweep **byte for byte, 0 of 6 000 games**, and the published ladder unmoved at every rung, because no starter and neither Dracur nor Big Green holds a defender — the bonus moves **829 of the same 6 000** and the control pair itself from 525-475 to 523-477. **A NEW FACT THE NOTE HAD WRONG**: `counter_threshold` is NOT an inheritor of `permanent_value`'s ranking — `_try_counter` prices the stack with `Evaluator.card_value` — so a Magician still counters a Wall of Stone (7.0 on a 7.0 bar) and lets a Hypnotic Specter (5.5) resolve. Left open in `docs/ai-difficulty.md` §5, deliberately, rather than widened into a measurement in progress |
| ~~a liability reading~~ **DONE 2026-09-09, `prices_liabilities`** | the owner's Detonate, 2026-09-08 | all, on at every rung | ~~`Evaluator.permanent_value` never goes below zero, so `spares_own`'s one door — a permanent of ours a harmful spell may take because giving it up is worth LESS than nothing — never opens.~~ Built as three readings in `AiPlayer._own_value`, the board score untouched: THE RECKONING (a printed "you lose the game" on leaving — the Lich, and the pool's only one), THE DEAD WEIGHT (tapped, not untapping, every ability needing the {T} it cannot pay — the Mana Vault, a creature under a Paralyze) and THE TOLL, priced for the turns our mana needs to reach the price the card itself prints. Of the four candidates named here only the Vault survived: the **Lich is the OPPOSITE of a liability** (destroying it loses the game, and the old evaluator's 3.2 had the AI feeding it to its own trigger), **Illusions of Grandeur is not in the pool**, and **Pestilence is not a liability** — its harm is an activated ability nobody makes it use. `_cast_value` charges the own-side victim and the sting the card deals its controller (`EffectIntent.damage_to_target_controller`). Measured: a wash on the Detonate pairs with 13 own-side Detonates in 150 games where there had been 0, **+3.2 ±2.2 on Azaar Lichlord at 4 000 games an arm, clear of zero**, control byte-identical, the null replayed game for game over 6 000 games |
| ~~`EffectIntent` controller damage~~ **DONE 2026-09-10, both halves** | the same look | `prices_liabilities` | ~~no field says "damage to the target's controller"~~: `EffectIntent.damage_to_target_controller` exists, Detonate carries `controller_damage: -1`, and since 2026-09-10 BOTH sides of it are read through one line (`AiPlayer._controller_sting`) under the knob that owns the field — ours charged at the reaper's rate, theirs credited on the AI's own clock (`_face_damage_value`) and worth `LETHAL_WORTH` when it is lethal. The objection that deferred it ("pricing it moves the shipped pilot on both arms") was an objection to a KNOBLESS reader change; gated on `prices_liabilities` the null is untouched and the Lab can run it. Measured on the pass's own Detonate pair, War Mage vs Crag Hydra at seed 11: the `off` arm replays the published 45.3% and the control 525-475 byte-identical, the `on` arm 45.5% → 47.1% at 1,000 games. Against Big Green — a deck with no artifact for the card to point at — the arm does not move at all (11.5% either tree) |

~~Here too **the planner's tie-break** from the third pass — a Factory, a
Library of Alexandria or a Strip Mine worth more untapped than a Forest;
`engine/mana_planner.gd` takes equal sources in battlefield order — an
engine change measured at every rung, not a knob.~~ **DONE 2026-09-11,
and it ships on the human seat rather than on a win rate.** REPRODUCED
three times over with a Forest standing untapped beside the land that got
spent, and the three refusals are the engine's own words: `plan for {1}:
Mishra's Factory` → *"Mishra's Factory can't attack: tapped creatures
can't attack"*; `plan for {1}: Library of Alexandria` → *"Library of
Alexandria is already tapped"*; `plan for {1}: Strip Mine` → *"Strip Mine
is already tapped"*. And at **every rung**, through the real `act` path: a
Grizzly Bears cast with a Factory and two Forests open takes the Forest
for the {G} and the **Factory** for the {1}, Apprentice to Wizard alike.
Built as one reading in the planner, `ManaPlanner.holds_untapped`, read as
a SHAPE and never as a card name: an activated ability whose cost includes
{T} — the one tap a permanent has, and the mana ability wants it too (CR
107.5) — and an ability that ANIMATES the source, because a tapped
creature can neither attack (CR 508.1a) nor block (CR 509.1a) and the
Factory's animation carries no tap at all. **It is the LAST key of
`cheapest_source_first`**, so it decides only what battlefield order was
deciding; the sacrifice, the pain and the basic-before-a-dual orderings
are untouched, and a Library beside a LONE Tundra is still spent first —
that case is named and left (`docs/ai-difficulty.md` §5). **THE WIN RATE
IS A WASH AT EVERY RUNG AND IT SAYS SO**: Dracur (Spells of the Ancients)
vs Big Green 33.5 → 33.5, 25.8 → 26.0, 23.6 → 23.6, 22.3 → 22.2; The Deck
(playable) vs Black-Red Raiders — the pair holding all three cards —
10.0 → 10.0, 2.3 → 2.1, 44.0 → 44.2, 51.8 → 51.7; at 4 000 games a side
52.7% → 52.8% and 22.2% → 22.1%. The paired count is a coin too, which is
the difference from `counts_the_race` and is recorded rather than dressed
up: **20 000 games tree against tree, 3 558 ending differently, 85
flipped to a win against 77 away**, where a fair toss over 162 sits at
81 ± 6.4. **WHAT DOES MOVE IS THE OPTION COUNT, in one direction, at
every rung that can see it**: over 200 games of The Deck vs Black-Red
Raiders the Library's draw is activated 293 → **319** times at Wizard and
246 → **269** at Sorcerer, the Factory animates 1 203 → **1 264** and
attacks 963 → **998**, Strip Mine on Dracur 51 → **54**; not one counter
falls, and the pilot's games come in a turn shorter (36.6 → 35.5 mean
turns). **THE FIVE SHIPPED STARTERS CANNOT SEE IT AT ALL** — not one of
them holds any of the sixteen cards the reading can find, so the whole
ten-matchup matrix is byte-identical between the trees, 0 of 2 000 games,
the report differing only in its timing line. Control Big Green vs White
Knights 0 of 1 000 different at every rung and 0 of 4 000 at the Wizard.
**AND THE SEAT THAT DECIDES IT IS THE HUMAN ONE**: `DuelScreen.
_auto_tap_for_pending` plans through this same file, so a player's
double-click was spending their Library of Alexandria for a generic pip a
basic could have paid — a defect no knob can gate, and 1997's own
auto-tapper would not have touched a nonbasic land at all
(`AUTOTAP_NO_NONBASIC_LANDS`, the flag list already quoted in the
planner's header).

## ~~THE ANGEL~~ — **DONE 2026-09-10: the deck built, one half of the finisher shipped, the other half and the mulligan floor REFUSED. SETTLED 2026-09-11: the variant is a STUDY LIST, and the Angel shape that works already ships**

~~The census (ROADMAP, THE DECK, THIRD PASS §6): The Deck's wins come at
turn 48–58 on the mean, its losses at 16–22, and 35 of the 42 short
losses were keeps of one to three lands.~~ **REPRODUCED on today's tree**
(`the_deck_playable` against the five starters, 150 games a matchup with
the mulligan on, seed 4242): wins at 52.1 / 52.6 / 48.8 / 52.8 / 52.2 on
the mean, 162 of 358 by an empty library, losses at 18.1–24.2, **191 of
392 by turn 16 (48.7%, where the pass read 48.8%) and 161 of those 191
keeps of one to three lands (84.3%, where the pass read 83.3%)**.

~~An Angel shortens the win by ten to twenty turns and changes nothing
about the loss.~~ **HALF TRUE, and the half that is false is the
expensive one.** `decks/variants/the_deck_serra.deck` is built exactly as
described — two Serra Angels for two Mishra's Factories, and the list
holds THREE Factories rather than the four the item names, so one stays —
and on the same census it wins at turn 54.4, **three turns LATER** than
the list it replaces, with 251 of its 353 wins by library-out. The reason
is on our own side of the table: The Deck plays three copies of the
pool's one feeder and a feeder eats at EVERY player's upkeep, so fifty
games against White Knights cast 56 Angels and lost **33 of them at our
own upkeep to our own enchantment**. Take the feeders out for Moats (a
scratch list, not shipped) and the win does arrive **16.6 turns sooner**
— inside the item's own band — for **twelve points of win rate**. The
Angel closes when the Abyss leaves; the Abyss is worth more than the
speed, which is why Weissman's own lists carry Moats where they carry
Angels.

~~a finisher rule on the cast — the closer is held while their board can
still race it … and cast when the board is locked~~ **BUILT WHOLE AND
SPLIT BY THE NUMBERS, both halves inside `checks_before_casting`'s own
sentence rather than as a knob of their own.** THE APPETITE ALREADY IN
PLAY (`AiPlayer._fed_on_arrival`) SHIPS: a printed upkeep trigger that
declares what it eats is the veto's "answer the table is already showing"
written as a trigger, read on both sides because the feeder is symmetric
— +0.8 ±2.9 at 2 000 games an arm on the Serra variant vs White Knights,
**28 games flipped to a win against 12 flipped away**, 56 Angels cast and
33 eaten becoming 38 and 21 for the same 28 attacks, and the starter
matrix byte-identical to the tree before it (0 of 10 000: no deck in
`decks/` holds a feeder). THE RACE IS REFUSED and ships at its null as
the field `AiProfile.holds_the_closer` (`develops_late`'s precedent): the
whole rule is built — a counter in hand, `_is_the_closer`, `_out_raced`
off the crack-back model's own `_could_attack_next_turn`, released by
`_board_is_locked`'s Moat-or-feeder reading and by `_in_danger` — and it
measures **−0.4 ±2.9 on the very pair it was written for, 6 flips for
against 14 away**, and takes about fifty games of four thousand off Blue
Skies, the one starter holding a counterspell beside its creatures. A
flier deck's Mahamoti Djinn is its clock and not its finisher, and the
reading cannot tell them apart from the hand alone. Control `big_green`
vs `white_knights` (no feeder, no counterspell) 1099-901 byte-identical
in every arm of four runs.

~~The short losses are a mulligan question with a deck in it — whether a
control deck's keep should want three — and go with wave 1's row 2,
measured, not assumed.~~ **MEASURED AND REFUSED; `AiMulligan` is
untouched.** At the size wave 1's row asked for —
`the_deck_weissman_1994_95_winter` vs `white_knights`, **4 000 games an
arm**, seed 11, `--mulligan on`, the floor put on seat A alone through a
scratch field the Lab could sweep — **43.4% at the shipped floor against
42.4% at a floor of three (−1.0 ±2.2)**, 1 497 of 4 000 games ending
differently and **565 changing hands, 263 to a win against 302 away**
(a fair toss sits at 282 ± 12); control two all-land decks, 2000-2000
byte-identical in every arm. The hand census says why: a floor of three
nearly TRIPLES the mulligan rate (sevens thrown back 16.6 → 46.0% on the
Winter list, 8.3 → 27.8% on the playable one, 16.6 → 47.3% on Big Green)
and drops the mean kept hand from 6.78 to 6.08 cards, while The Deck's
sevens kept on exactly two mana win 44.6% of 130 games against the 45.5%
of the sixes that would replace them. A point of win rate for seven
tenths of a card is the wrong way round. The scratch field was removed;
nothing in `engine/ai/ai_mulligan.gd` changed.

**AND THE ONE THING LEFT TO A HUMAN IS SETTLED (2026-09-11), BY
RE-RUNNING THE CENSUS ON THE TREE THAT HAS THE FIX.** The row above shipped
a deck that measured worse than the list it varies and slower than it too,
and named three ways out: the census predated `_fed_on_arrival`; the
variant is genuinely worse; or a better Angel list exists inside the band.
The census was re-run at HEAD — the same command, 150 games a matchup
against the five starters, seed 4242, Wizard both seats, `--mulligan on`,
`--no-elo` — with a scratch harness replaying the Lab's own seeds game for
game (win rates identical to the Lab's report, 381-369 and 370-380) so
that the win TURN and the win REASON could be read, which `games.csv` does
not carry.

**THE FIX DID NOT RESCUE IT, AND IT DID NOT HAVE TO.** `the_deck_playable`
**50.8% (381-369)**, wins at turn **50.3**, 161 of 381 by library-out;
`the_deck_serra` **49.3% (370-380)**, wins at turn **52.9**, 244 of 370 by
library-out. Game for game on the same seeds, 173 of the 750 changed hands
— **81 to a win for the Angels against 92 away**, where a fair toss over
173 sits at 86.5 ±6.6 — so the win rate is a WASH and the two and a half
turns are not. The appetite reading is demonstrably live: 533 Angels cast
in the 750 games and **210 still eaten at our own upkeep**, because the
reading refuses a cast into a feeder ALREADY on the table and cannot
refuse one drawn or replayed after the body lands, and `_in_danger` lifts
it when the body has to block. The Angel closes when it lands — the wins
by DAMAGE come at **38.4** against the base list's **46.6** — and lands
too seldom to matter, so the deck decks them instead: two thirds of its
wins by an empty library against two fifths.

**OUTCOME 3 IS THE TRUE ONE, AND IT COSTS NOTHING TO TAKE.** The item asked
for "the Winter list's shape"; the Winter list itself is in the pool, it
loads, and on the same census it measures **48.8% (366-384) with the win
at turn 29.3 — TWENTY-ONE turns sooner than the playable list — 355 of
366 wins by DAMAGE and 11 by library-out**, its losses at 19.8 on the mean
against 19.3. That is the item's original sentence ("ten to twenty turns
sooner and nothing about the loss") delivered in full, by
`decks/community/the_deck_weissman_1994_95_winter.deck`, which already
ships. HALF CONVERSIONS ARE WHAT FAIL: the same shell with the three
feeders out for two Moats and a Factory measures **36.4%** at turn 33.5
and the one-Abyss middle **40.7%** at 47.5 (both scratch, neither shipped)
— so 2026-09-10's "the Abyss is worth twelve points" was pricing a half
conversion, not the Abyss.

**SO NO DECK WAS ADDED AND NONE WAS REMOVED.**
`decks/variants/the_deck_serra.deck` stays, and its header now says what it
is for and what it costs: it is **the only playable deck in the tree that
holds a feeder and a creature at once**, so it is the only list on which
`checks_before_casting`'s appetite and the refused field
`holds_the_closer` can fire at all (`the_deck_playable` has the feeder and
no creature; two lists hold The Abyss in a sideboard a free-play run never
swaps in; the seven others that hold it maindeck name a card the pool does
not implement). Remove it and two rows of this plan become unmeasurable.
The deck-count pins stay at `VARIANT_TOTAL := 2` / `SHIPPED_FILES := 319`.

## ~~The engine pass~~ **DONE 2026-09-10** (`docs/forge/rules.md` §4)

Not Wizard work, but each closes a ledger row: ~~the waiting-trigger queue
with one APNAP flush (row 2679)~~ — `MtgGame._freeze_stack` /
`_unfreeze_stack` / `_waiting_triggers`, CR 603.3b, and Dark Heart of the
Wood into a Dingus Egg at 1 life is the outcome flip; ~~the affected
player's choice among replacements (rows 2672, 2660)~~ — CR 616.1, BUILT
for draws (the row's "no pair in the pool can disagree" was WRONG: Chains
of Mephistopheles and Island Sanctuary both catch a Howling Mine's extra
card) and RULED for damage (nothing in the pool can tell two applicable
shields apart); ~~the case that IS observable — a prevention ordered
against a replacement — **BUILT 2026-09-11**~~, the decision point in
front of every gate of `_land_damage_impl`'s player branch
(`_damage_gates` / `_damage_gate_applies` / `_apply_damage_gate`), a
Circle of Protection: Red against a Nova Pentacle on one Lightning Bolt;
~~timestamp order within a layer with the bounded type-dependency step
(rows 2666, 2680, 2682)~~ — CR 613.7 for layer 6's floating half (Radjan
Spirit then Jump) and CR 613.8 in two waves for layer 4 (Blood Moon then
Conversion); ~~the layer-6 flag on `StaticAbility` the same rows named~~
— **BUILT 2026-09-11**, `changing_abilities()` plus
`CardInstance.layer_timestamp`, so Radjan Spirit then Flight leaves the
Angel flying; ~~`EffectBase.unless_paid(cost, payer)`~~ —
CR 118.12, a static helper rather than the fluent rider the plan imagined,
because most of the pool's "unless" clauses are upkeep TRIGGERS with no
EffectBase in reach.

The "all S" sizing HELD for three of the four and was half right on the
third: layer 6 in timestamp order and the bounded layer-4 dependency are
both S, but the two pieces the same rows also name — a prevention ordered
against a replacement, and a layer-6 flag on `StaticAbility` so a static
grant can carry its own timestamp — were each their own change.
**BOTH BUILT 2026-09-11, and the "not S" sizing was right on both.** The
first is a restructure of a whole branch of `_land_damage_impl` into a
collect / ask / apply loop and costs **+0.5 µs a player-targeted packet**
(+4% of a bare `deal_damage` with nothing applicable, under the Lab's own
noise and byte-identical over 4,000 Lab games, because the hint is the old
order and a heuristic agent follows its hint). The second reached
**twenty-six card files**, because the flag is the LAYER: six statics that
did two things in two layers were split in two (CR 613.1), three ability
REMOVALS needed the flag as much as the grants did, and the pool's six
"bands with other" granters were found by a pre-existing test rather than
by the survey.

Only if wanted, and still not built: a `decider` on `StackItem` for Word
of Command (M); Shahrazad as a second `MtgGame` (S in the engine, L in the
screen).

## What is not in this plan

The Forge study's "not to be copied" list stands (`docs/forge/README.md`):
no random rolls, no card-name hints, no hand reads, no per-turn memory,
no first-playable picker, no CMC buckets, no game-copy simulation, no
string DSL, no modern-only machinery, no Forge resource file. The ledger
rows that are rulings (the text-change prompt, 2026-09-07) stay rulings.

## Gates, as for every pass

`./run_tests.sh` whole after the last item and the AI suites after each;
both soaks; `python3 -m unittest discover -s tools`; the boot smoke; the
counts in `README.md` and `docs/CODE_MAP.md` from the last gate; a dated
ROADMAP section per wave with every number, every cut and what was not
kept. A worktree needs the checkout's `assets/` symlinked and the eight
empty `cards/todo/` set folders before its first suite (the third pass's
lesson).

**AND CHECK THE PAIR LOADS BEFORE YOU SPEND AN HOUR ON IT** — Wave 1's
lesson, learned three times over in one day. Four of the decks this plan
names in its own measurement column CANNOT BE PLAYED, because a proxy in
the list makes the Deck Lab exit 2: `sligh_geeba_1996` (9 proxies),
`necropotence_1996` (6), `wc1994_lestree` (Chaos Orb) and
`the_deck_weissman_1996` (Zuran Orb). The substitutes Wave 1 used are
`black_red_raiders` for the aggro seat, `mountain_artillery` for the burn
seat and `the_deck_weissman_1996_02` for the Deck mirror.
**Wave 2 added a fifth and a whole family: `fork_recursion_chalice_1995`
— the OTHER deck casting P6 names for its own measurement — cannot be
played either (Chaos Orb), and of the ten decks in `decks/` that name
Channel only THREE load at all** (`1997/originals/summoner.deck`,
`1997/duels/summoner.deck`, `community/sargent_2009_summoner.deck`); the
rest are proxy-blocked (`wc1994_symens` and `wc1994_defoucaud` on Chaos
Orb, `wc1995_stern` on twelve, `wc1995_justice` on ten) or, in
`explosion_wright_1994`'s case, name the archetype in a comment and hold
no Channel in the list.

**And check the pair can SEE the knob, which is a different question.**
A knob whose decks never present the choice measures 0 games different,
and that is a POOL FACT to report rather than a null result to hide.
Three of the four pairs named for `ranks_counters` hold either one
counterspell or four of the same one, so there is no order to get wrong;
no deck in `decks/` holds any of the seven rampage cards (all Legends),
so that half of `reads_gaze` is pinned by tests and is honestly
unmeasurable here; Demonic Tutor is restricted, so every deck plays
exactly one and `tutors_for_the_turn`'s answer differs in about one game
in eight; and the sideboard-only sweepers (Flashfires, Tsunami, Acid
Rain) are never seen by a free-play sweep at all. And `reads_pumps`
(2026-09-10) added the sharpest one yet: of the five shipped starters
only Mountain Artillery and Black-Red Raiders hold a creature with an
activated self-pump, so **fourteen of the twenty starter matchups
measure exactly 0 games different** and the whole gauntlet is a pool fact
rather than a measurement. The decks that put the question are the 1997
enemies — Vampire Lord, Ape Lord, Great Hydra, Kzzy'n the Dragon Lord,
eight pumpers each — and `necropotence_1996`, which combat P2 names as
the likely pair, is one of the four this section already says cannot be
played.
And `counters_by_shape` (2026-09-10) added the reverse trap — a pair with
NINE counterspells in it that still measures nothing. **Coral Reef (4
Counterspell, 3 Power Sink, 2 Spell Blast) against White Knights is 0 of
1 000 games different**, because the knob reads what the OPPONENT casts
and White Knights holds none of the shapes: its one Wrath of God already
clears a Wizard's 5.0 bar, and there is no X burn, no extra turn and no
wheel in the list. A counter deck is only half a pair for this knob; the
other half has to hold the spells a printed worth gets wrong, which among
the starters is Mountain Artillery's Fireball and Earthquake. played. And 2026-09-10's two block rows added two more of the same kind.
`reinforces_blocks` needs a body that survives an attacker without
killing it: **no shipped starter holds a wall at all**, four of the
twenty starter matchups measure exactly 0 games different, and the deck
that puts the question is a 1997 enemy (`priestess.deck`, four Wall of
Swords and four Wall of Spears). `crack_back_margin` needs a seat that
declares sub-lethal attacks worth reconsidering, and **The Deck — this
pool's non-aggro deck, which is the very shape Forge's
`notNeededAsBlockers` describes — measures exactly 0 games different in
3 000** against Big Green, White Knights and Mountain Artillery. Both
rows also needed a control neither the starters nor the 1997 lists can
give: a creatureless pair, written beside the run as two forty-land
lists (`DeckLab/README.md`).
And the planner's tie-break (2026-09-11) closed the plan with the same
finding once more, this time about a change that has no knob at all:
**not one of the five shipped starters holds any of the sixteen cards it
can read**, so the whole ten-matchup starter matrix is byte-identical
between the two trees, 0 of 2 000 games, and the standings are not an
instrument for it. The decks that put the question are The Deck's lists
(Library of Alexandria, Mishra's Factory and Strip Mine together) and the
1997 enemies, where a Desert sits in seventeen lists and a Factory in
thirteen; the pair used was `the_deck_playable` against
`black_red_raiders`, with Dracur (Spells of the Ancients) vs Big Green —
the manual's own `pays_sacrifices` pair — as the second.
