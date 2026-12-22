# Deck Lab — headless deck testing

## Separate Unfair challenge

`--profile-a unfair` or `--profile-b unfair` selects Wizard plus knowledge
of the opponent's current hand. It is outside the four standard profiles:
no profile overrides, no fair sweeps and **no Elo updates**, even if
`--no-elo` was omitted. Reports identify the challenge; default output uses
`DeckLab/results/unfair_<stamp>`. Other runs retain their usual defaults.

Use it for challenge testing, not evidence that a fair player got stronger.
Library order, future draws, RNG state, hidden face-down identities and rule
exceptions remain off-limits. See [fair play](../docs/fair-play.md).

```
   ___  ___  ___ _  __   _      _   ___
  |   \| __|/ __| |/ /  | |    /_\ | _ )   Shandalar, 1997 - decks measured,
  | |) | _|| (__| ' <   | |__ / _ \| _ \   not argued over: AI vs AI, headless
  |___/|___|\___|_|\_\  |____/_/ \_\___/   W U B R G
```

The Deck Lab plays AI-vs-AI duels **headless** (no graphics, text output)
at arbitrary scale — 10,000-game matchups are its designed workload — and
reports statistically honest results with chart output. It exists for the
community: testing a brew against a known deck, or against a whole
gauntlet of styles, on every CPU core the machine has.

```
DeckLab/deck_lab.sh --deck-a my_brew.deck --deck-b black_red_raiders.deck --games 10000
DeckLab/deck_lab.sh --deck-a my_brew.deck --gauntlet decks/ --games 10000
DeckLab/deck_lab.sh --help
```

`--help` prints the complete switch reference; this page is the long-form
manual behind it.

## Deck formats

Deck files load by extension. `./tools/deck_convert.sh IN OUT` reads the formats
below and writes `.deck`, `.dec` or `.dck`:

**.deck / .dec — the community standard** (The Dojo era's plain-text
lists, standardized by Apprentice and still what Arena/Moxfield exports
descend from):

```
// NAME : My Brew          (.dec header; or our 'name: My Brew')
# or hash comments         (blanks ignored)
4 Lightning Bolt           (count, space, EXACT printed card name)
4x Giant Growth            (Dojo-post style counts work too)
17 Mountain
SB: 3 Shatter              (sideboard — parsed, validated, and SWAPPED by
                            the AI between the duels of a match: see
                            --best-of / --sideboard below)
```

**.txt — plain-text lists** use the same count/name lines. The first blank
line after main-deck cards starts the sideboard; subsequent blank lines never
switch back. Leading blanks and comments are ignored. If the list contains
explicit `SB:` lines, those take precedence and only marked lines are sideboard.
Existing `.deck`/`.dec` files keep ignoring blanks. The Deck Builder also offers
`.txt` in its import browser and applies this convention to pasted lists.

**.dck — the ORIGINAL MicroProse 1997 format**, as shipped in the game's
Decks folder: a header line (`Lord of Fate (Bl/Wh, 4th Edition)`), then
`.<id><TAB><count><TAB><name>` card lines, then per-opponent-color
sideboard sections (`.vNone`, `.vBlack`, ... — the original AI's
color-keyed swaps, folded to max-count-per-name on load). Numeric ids are
ignored on read (names are authoritative); writing `.dck` re-emits
authentic ids from `cards/data/dck_ids.txt` (369 ids harvested from an
original game copy's own deck files — round-trips are byte-faithful on
card lines).

Loading for PLAY validates every line against the card registry and
reports **all** problems at once; only implemented cards are playable.
`tools/deck_convert.sh` is deliberately lenient — historic decks full of
not-yet-implemented cards convert fine. The shipped gauntlet lives in
`decks/` (five 40-card styles) and a CI test keeps every shipped deck
valid as the pool evolves.

## The proxy census — which cards block which decks (2026-09-11)

A **proxy** is an unresolvable card name: a deck file names a card this
pool does not implement. The Lab refuses such a deck by name at parse
time rather than playing a thousand games with a library silently short
of cards (`DeckLab/simulate.gd:_load_deck`, `ProxyCard.refusal_for`).
Three days of AI measurement kept running into the same wall from the
other side — "the pair the note names cannot be played" — so the whole
thing was counted once, deck by deck, instead of a deck at a time.

`docs/decks-1997.md` already carries the per-GROUP tables ("Proxied
cards, per group", pinned by `tests/unit/test_decks_1997.gd`), and they
were re-checked against this run row by row: **263 rows, every one
agrees**, and so do all three "N of M decks affected" headings. What was
missing, and is below, is the INVERSION across all of `decks/` at once —
*which cards block which decks, ordered by decks unlocked* — because that
is the only form of the question that can be answered with a decision.

**Every `.deck`/`.dec`/`.dck` under `decks/` walked through a lenient
`DeckList.load_file`, 2026-09-11:**

| | |
|---|---|
| deck files | **319** |
| load clean (playable) | **218** |
| proxy-blocked | **101** |
| distinct blocking card names | **212** |

**AND THE BLOCKAGE IS ALL IN ONE PLACE.** Broken out by folder, the shape
of it is not a gap in the pool at all — it is the historic lists reaching
past the pool's own era:

| folder | decks | blocked | load |
|---|---|---|---|
| `decks/1997/` — the 1997 game's own | 157 | **0** | **157** |
| the five shipped starters | 5 | 0 | 5 |
| `decks/variants/` | 2 | 0 | 2 |
| `decks/community/` | 64 | 16 | 48 |
| `decks/extended_community/` — Old School | 15 | **14** | 1 |
| `decks/tournament/` — 1994-97 Worlds / PT | 76 | **71** | 5 |

(2026-12-10: `decks/variants/` — the "Playable variants" this project
made — holds five decks now, not two: The Deck's playable and Serra
variants, the two 40-card Portal starters (they need Pack 6) and
`healing_circles.deck`, "Healing Circles", a white-green deck from the
1997 base pool with its Circles of Protection, healing and regeneration in
the maindeck — the deck that makes the 1997 damage prevention step
measurable. Against the five starters, 200 games each, seed 4242: 18.7%
under the default rules, 24.6% under `--rules fifth`, 18.6% under
`--rules fifth --rule damage_prevention_window=off` — ROADMAP, "maindeck
prevention would be a much stronger one". The table above is the
2026-09-11 count.)

**Every one of the 157 decks the 1997 game itself shipped loads and
plays.** The 101 are the Pro Tour and Old School lists, which are 1994-97
tournament decks and therefore full of Ice Age, Fallen Empires, Homelands,
Alliances, Mirage, Visions and Weatherlight — and, in the Old School
folder, of Chaos Orb.

**Blocked by exactly ONE name: 24 decks** — and the whole of that tier is
THREE names:

| blocking card | decks it appears in | decks where it is the ONLY proxy |
|---|---|---|
| Chaos Orb | 23 | **20** |
| Zuran Orb | 52 | 3 |
| Necropotence | 13 | 1 |

Twenty of the twenty-four are one Chaos Orb away. Only one other deck is
within two — `os_the_deck_weissman_2018`, Chaos Orb plus Hymn to Tourach
— and then it stops. Taking the cards greedily, in the order that unlocks
the most decks: **4 cards unlock 25 decks, and the next 28 cards unlock 5
more.** All 101 wants all 212.

| cards implemented | decks unlocked |
|---|---|
| 1 (Chaos Orb) | 20 |
| 4 | 25 |
| 32 | 30 |
| 76 | 50 |
| 133 | 70 |
| 212 | 101 |

### Why every one of them is absent, and the answer is not "nobody wrote it"

**NOT ONE of the 212 is a card this pool is meant to hold**, and the
reason is stronger than it sounds: **there is nothing left to write.**
`cards/data/*.json` is the eight sets whole — 1303 printings, **897
distinct names** once the reprints fold together — and `cards/sets/`
holds **897 files**, with `cards/todo/` empty. The pool is COMPLETE
against its own scope — which `docs/ROADMAP.md` has said since M3 closed,
and which is exactly what settles this question. So "implementable but
nobody wrote it" is not a bucket any card can be in today, and every one
of the 212 was checked against that table and **none is in it**. Their
first printings, read out of the Forge editions tables:

| first printed in | blocking names |
|---|---|
| Ice Age (1995) | 65 |
| Mirage (1996) | 35 |
| Alliances (1996) | 31 |
| Visions (1997) | 26 |
| Fallen Empires (1994) | 19 |
| Weatherlight (1997) | 18 |
| Homelands (1995) | 17 |
| Alpha (1993) — Chaos Orb | 1 |

So 211 of the 212 are **out of scope**: sets this pool does not cover and
was never going to, the line Korath's account of the 1997 data files
draws (`docs/difficult_cards.someday` §2). The 212th, **Chaos Orb**, is
the one name that is in an in-scope set and still absent, and it is
absent on purpose: it is a *dexterity* card — *"if it turns over
completely at least once"* — with no honest software form, excluded by
name in `tools/fetch_cards.py`'s `EXCLUDED_NAMES` alongside Falling Star,
Shahrazad and Word of Command (`docs/difficult_cards.someday` §6). None
of the other three blocks any deck.

**The bucket count is therefore: 211 out of scope, 1 unimplementable, 0
implementable-but-never-written** — and that last zero is structural, not
a coincidence of this table: the in-scope pool has no unwritten card at
all. There is no small piece of work hiding here. The high-leverage tier
— the twenty decks one card away — is barred by a ruling, and the next
tier by the pool's set boundary, neither of which a card file can move.

**The one thing that WOULD unlock them is already invented here**, and it
is not a card: `decks/variants/the_deck_playable.deck` is The Deck with
Nevinyrral's Disk in the Orb's slot, filed under variants precisely
because the historic lists keep their provenance and must never be
edited. Nineteen of the twenty Chaos-Orb decks have no such sibling yet
(the twentieth, `os_the_deck_buehler_2015`, is the one that does). That
is a decks question and an owner's call, not an engine one — and it wants
`VARIANT_TOTAL` in `tests/unit/test_decks_1997.gd` moved deliberately,
which is the guard that caught a variant filed as a port once already.

### What the census confirms about the measurement notes

Run against the claims the last three days of AI work left behind:

- **Millstone** — 5 decks play one in the maindeck, **none load**
  (`ptcs_loconto` 13 proxies, `ptcs_regnier` 9, `wc1995_redi` 10,
  `ptny1996_sclafani` 7, `os_tinker_the_deck_menendian_2014` 1 — Chaos
  Orb). `counts_the_race`'s mill half is unmeasurable here, as it says.
- **The Rack** — 2 decks, **neither loads** (`wc1995_blumke` 9,
  `winds_of_chains_justice` 3). **Storm World** — **no deck in `decks/`
  names it at all.** `minds_the_vise`'s slope stands on `tests/ai/`.
- **Channel** — 9 decks name one in the maindeck, **3 load**. Confirmed.
- **Black Vise** — 31 maindeck decks, **12 load** (this count was eleven
  when `minds_the_vise` shipped; `noobcon2014_stalin` is the twelfth).
- **Moat** — 7 maindeck decks, **3 load**, all three The Deck. Confirmed.

## The Elo ledger

Unless `--no-elo`, every run folds its results into a persistent,
human-readable, commit-friendly text ledger (default `decks/ratings.txt`;
`--elo-file` overrides), so each deck's rating and lifetime record
accumulate ACROSS runs. In the built game the path is beside the
executable — `decks/` is made on the first rated run, every deck starting
at 1500, and the file is read from disk from then on (2026-09-08: before
that the pack's own copy of this checkout's ledger shadowed it and
nothing accumulated):

```
# deck | elo | games | wins | losses | updated
Blue Skies | 1635.2 | 240 | 180 | 60 | 2026-08-30
```

Math: standard Elo, K=8 per game, start 1500, zero-sum, with each
matchup's wins interleaved evenly (order-stable, deterministic). Ratings
converge to the gap the winrate implies (~123 points for a 67% matchup)
rather than growing without bound. **Caveat**: re-running the identical
seed re-counts those games — use `--no-elo` or a scratch `--elo-file` for
experiments and reruns. A ledger that cannot be written is refused BEFORE
the games (2026-12-16; exit 1, `kind: "out"`, `flag: "--elo-file"`): the
run writes the ledger back as it stands first, where it used to find out
after the last game and keep the reports with the Elo lost.

## Matchup matrix mode

`DeckLab/deck_lab.sh --matrix decks/ --games 2000` runs the full round robin —
every deck against every other — and adds `matrix.svg`: an n×n win-rate
heatmap (red = losing, parchment = even, green = winning; row deck's
winrate vs column deck). The first full run of the shipped gauntlet
crowned Blue Skies (1635 Elo) and demoted Mountain Artillery (1403) —
flyers rule the starter meta.

## Tournament mode — one or many decks vs the decks that are known to be good (2026-09-26)

The question this mode answers, in the owner's words: *"what we want is
one deck or list of decks tested on one deck or list of defined good
decks. We want this in a single / tournament or multiple gauntlet
style."* A duel answers it for one deck against one; a gauntlet for one
deck against many; a matrix plays a pool against itself, which is a
different question (and `N(N-1)/2` matchups). `--field` is the fourth
shape: **every deck of the field plays every deck of the gauntlet**, and
the report ranks the field.

```
# one brew vs one known deck             (a duel, ranked and unrated)
DeckLab/deck_lab.sh --field decks/my_brew.deck --deck-b decks/tournament/necro.deck --games 200
# one brew vs the tournament group        (a gauntlet, unrated)
DeckLab/deck_lab.sh --field decks/my_brew.deck --gauntlet decks/ --group tournament --games 100
# a folder of brews vs a list of good decks
DeckLab/deck_lab.sh --field mine/ --gauntlet decks/big_green.deck,decks/tournament/necro.deck
# a thousand mined decks vs the whole library, in two rounds
DeckLab/auto_deck_cli.sh --out mine --count 1000 --colors random --packs all --sets every
DeckLab/deck_lab.sh --field mine/ --gauntlet decks/ --group tournament --games 10 \
                    --packs all --top 30 --out round1
DeckLab/deck_lab.sh --field round1/top.txt --gauntlet decks/ --group all --games 50 \
                    --packs all --top 30 --out round2
```

- **`--field LIST|DIR|FILE.txt`** is the decks under test: one deck, a
  comma-separated list, a folder, or a text file naming one deck per line
  (`#` comments; a relative name is read beside the file). The AutoDeck
  CLI's `decklist.txt` and a previous round's `top.txt` are both such
  files, which is how a funnel is typed. A folder is taken **whole**:
  `--group` narrows the gauntlet and never the field, because a folder of
  mined decks is filed under no group. A deck named twice — a list that
  repeats a file, a folder and one of its files — plays once, with a
  note on stderr (2026-09-26); its record would otherwise have been
  counted twice in the standings.
- **The gauntlet** is `--gauntlet LIST|DIR` and/or `--deck-b DECK`: the
  defined good decks, one or many. `--group all` (new with this mode)
  walks `decks/` into every subfolder and keeps every group — the whole
  library, every deck the Lab can play, 293 of the 330 files with
  `--packs all`.
- **Refused:** `--deck-a` (the field *is* the deck-A side), `random` on
  either side (the opponents are defined decks — that is the point),
  `--deck-pool`, `--matrix` and `--sweep`. A field deck that is also in
  the gauntlet does not play itself.
- **Unrated, always.** A tournament measures the field; the same seed
  replayed into `decks/ratings.txt` would count the same games twice, and
  a thousand mined decks are not decks anybody keeps a rating for. So
  `--no-elo` is implied (typing it is harmless) and the report says so.
- **`--top N`** (default 10) is how many of the field's best the report
  details and `top.txt` lists.

What the report holds, top to bottom: the **TOURNAMENT** line (field
size × gauntlet size = matchups × games); **STANDINGS**, each field deck's
record over the whole gauntlet with its interval, best first — the head
of the table in the report, every deck in `standings.csv`; **THE
GAUNTLET**, each opponent's record against the whole field, hardest
first, which is the good decks ranked by how good they were against this
field; **THE BEST N, opponent by opponent**, the three opponents each did
best and worst against (once the gauntlet has six or more); and the
**reading** — two sizes matter and both are named: a field deck's record
is `gauntlet × games` games, so a 43-deck gauntlet at 10 games a matchup
is a 430-game record with a ±4.7-point interval, while any single
matchup at 10 games is ±31 points and a hint rather than a result. The
per-matchup grid is `matchups.csv` only: a thousand decks against
forty-three is 43,000 lines. `results.json` gains `"standings"` and
`"gauntlet"` (the two tables) and `"rated": false`; `winrates.svg` charts
the best N.

The memory of a run this size (2026-09-26): 430,000 tasks used to ship
both decks and both sideboards in full to every worker — 120 MB of JSON
a slice, six million strings for a child to hold. The payload now
carries one table of the distinct piles and each task four indices into
it; the child puts the arrays back before it plays, and the run is
byte-identical to the in-process one (checked: `matchups.csv` of the
same tournament at `--procs 1` and `--procs 3`).

## Switches

| Switch | Meaning | Default |
|---|---|---|
| `--deck-a DECK` | the deck under test (required) | — |
| `--deck-b DECK` | single opponent → duel mode | — |
| `--gauntlet LIST\|DIR\|FILE.txt` | comma list of .deck files, a directory of them, or a text file naming one per line (deck A excluded from all three, by file name, whichever flag was typed first; `--deck-b` is the way to ask for the mirror) → gauntlet mode, one opponent or forty | — |
| `--games N` | games **per matchup**. A run whose bookkeeping (about 2.1 KB a game — its work order and record, held until the report) would need more than half of the memory the machine has free is refused at once, a plan included (2026-12-16: `--games 99999999999`, one 9 too many, used to build work orders until the memory ran out) | 1000 |
| `--seed N` | base RNG seed — same seed + decks = identical results at ANY `--jobs` | 1 |
| `--jobs N` | worker threads per process (0 = default; over 4 is slower, noted on stderr); a run on threads plays its first game alone on the calling thread, then starts the pool (2026-12-22: a freshly loaded script first run by several threads at once could crash the engine) | min(4, cores) |
| `--procs N` | separate worker **processes**, each a whole engine holding the card pool (about 700 MB at its peak, 2026-12-16; ~235 MB in 2026-09); `1` turns the fan-out off, `0` decides from the size of the run — eight, never more than the cores, and never more than half the free memory holds (2026-12-16). A worker that dies is replaced by a fresh one for the same slice (three in all); a slice no worker can finish stops the run, naming the game the last heartbeat was on (see [Performance](#performance)) | 8 once a run is 32 games or more |
| `--profile-a NAME` / `--profile-b NAME` | pilot skill: `apprentice`, `magician`, `sorcerer`, `wizard` | wizard |
| `--profile-a NAME:knob=value,...` | the same preset with knobs overridden — `wizard:pays_sacrifices=off`, `wizard:minds_pain=off,counter_threshold=4`. Booleans read on/off (true/false, 1/0), numbers as the knob's own type; an unknown knob, or a value the knob cannot take (`counter_threshold=abc`, `chump_threshold=1.5` for a whole-number knob, `mistake_chance=2` for one of the two probabilities, `mistake_chance` and `aggression`, which take 0 to 1), is refused at parse time; `--sweep` and `--null` refuse the same values. How one AI capability is measured against its own null: the candidate on seat A, the knob off on seat B, same seeds | — |
| `--sweep KNOB=V1,V2,...` | the three-pair measurement of one AI knob in ONE run over one seed set: per value the CANDIDATE pair (deck A with the knob at that value vs deck B at the null), once the NULL pair (both seats at the null), and per value the CONTROL pair (below), which must replay its own null run game for game. One report with a row per value: win rate, interval, delta vs null, and the control's PASS/FAIL. Needs `--deck-a`/`--deck-b` or `--gauntlet` plus both control decks; never writes the Elo ledger; refuses `--matrix`, `random`, and a knob also set in `--profile-a/-b`. An unknown knob or a value the knob cannot read is exit 2 (see [the sweep](#the-sweep--one-knob-three-pairs-one-run-2026-09-06)) | — |
| `--null VALUE` | the sweep's null | `off` for a boolean knob, the seat-A preset's own value for a number |
| `--control-deck-a DECK` / `--control-deck-b DECK` | the sweep's control pair — two decks the knob cannot fire on. Required with `--sweep`, meaningless without it | — |
| `--out DIR` | output directory, created and NAMED BEFORE the run starts (one inside the project gets a `.gdignore`, so the editor never imports the run's `matchups.csv` as a translation table). A relative DIR is under the project root, where the shell runs; a DIR that holds an older run is written over; a path that is a FILE is refused before a game is played | `DeckLab/results/run_<stamp>` |
| `--no-svg` | skip chart files | off |
| `--quiet` | no banner and no progress bar; the report still prints — exactly `--no-banner --progress off` | off |
| `--no-banner` | keep the progress bar, drop the artwork (or export `DECK_LAB_NO_BANNER=1`) | off |
| `--progress MODE` | which SHAPE the progress takes: `auto` (a redrawing bar on a terminal, one heartbeat line a minute in a log), `bar` (the bar whatever stderr is), `log` (the lines whatever stderr is — they accumulate, so a long sweep leaves a record of itself), `off` (none, and the banner stays), `json` (for a program: one `{"progress": {done, total, unit, elapsed}}` line a second on stderr — the MCP server's progress notifications). An explicit `--progress` wins over the `off` that `--quiet` implies | `auto` |
| `--dry-run` | every check a run makes — the decks loaded, the packs enabled, the pairs built — and then THE PLAN as JSON on stdout instead of a game: the decks with their files and sizes, the matchups, the games (or matches) in total, seed, jobs and processes, packs, the output folder and a clock estimate labelled as the guess it is (2026-12-16: 4.5 s to start, then 3 games a second a process — measured again; it said 20 a second, a seventh of the time a run took). Exit 0; no folder is made (2026-09-27, [AGENTS.md](../AGENTS.md)) | off |
| `--record FILTER` | write the engine log of every game the filter admits to `OUT/records/`: `losses` (every game deck A lost), `stalls` (every game that hit the turn limit), `all`, `errors` (every game whose play raised an engine error, on whichever thread or worker played it — 2026-12-20, [below](#the-games-that-hit-engine-errors-2026-12-20)). One file a game, `pairP_seedS[_armA][_duelD]_OUTCOME.log`, a `#` header first (`deck_a`, `deck_b`, `pair`, `seed`, `a_on_play`, `outcome`, `turns`, `lines`), then the log the engine kept — what a person reads to see WHY a deck lost, what a program feeds to the next question. The seed in the name replays the game (`--seed S --games 1`). `results.json` / `sweep.json` gain `records{filter,max,written,dir}` (2026-09-27, [what a run leaves](#the-records-and-runjson-2026-09-27)) | off |
| `--export-decisions DIR` | training data for a decision model (2026-12-11): one JSON line per decision a computer seat made — its own view of the table (its hand; the opponent's hand as a count and only the cards it has shown; library sizes; face-down names only where that seat may look), every legal option (pass, a land, a spell in each payment row it can pay, an activated ability; the creatures that may attack; every legal blocker-attacker pair; a question's answers; keep or mulligan), its pick, and how the game ended for it. One `DIR/pairP_seedS[_armA][_duelD].jsonl` file a game; line 1 is a header (`format: shandalar-decisions`, `version: 1`, `doc`: every field in words, `game`: seed, decks, pilots, rules, winner, turns, records). The pilots are the teachers (`--profile-a/-b`, `wizard` by default). Only decisions with two or more options are written. `results.json` gains `decisions{dir,files,bytes,format,version}`. A file is written whole or not at all: a record that cannot be written (a full disk, a locked file) is said on stderr, the run is not a result (exit 1), and `--resume OUT` plays that game again (robustness campaign 2026-12-16). Off, nothing is built and a seeded run is byte-identical; on, the games are the same games (DeckLab/decision_export.gd) | off |
| `--cards` | which cards the won games had (2026-12-15): each seat's kept opening hand, its later draws and what it cast or played, with the game turn of the first time, are counted, and the run writes `cards.csv` — one row per card of each deck of each matchup: `deck, against, card, copies, games, winrate`, then the deck's games and win rate where the card was in the opening hand (`opening_*`), seen at all (`seen_*`, with its Wilson interval), never seen (`unseen_*`, and `seen_minus_unseen`), played (`played_*`), and `first_turn_avg`, `first_turn_median`. The report prints the same table for the deck under test: a duel's deck A, a gauntlet's deck A over all its opponents (also the file's first table, `against` = `all N opponents`), a tournament's best deck over the gauntlet (a tournament's file has one table a deck: `the gauntlet` for a field deck, `the field` for a gauntlet deck); a matrix gets the file and a line naming it. A `--sweep` writes the table per arm (`pair,value,arm` first) and adds six cells a game to `games.csv` — `a_opening,a_drawn,a_played,b_opening,b_drawn,b_played`: `Name*copies`, and `Name*times@first turn` for the plays, cards by name joined by `\|`, a match's duels by `+`, and `\| * @ + %` inside a name as `%7C %2A %40 %2B %25`. A match (`--best-of`) counts its DUELS, each with its own winner, and a card that came in from the sideboard has `copies` 0. Only decided games count. A card that reached the hand without a draw (a tutor, a Regrowth) counts only when it is played; a spell cast by another hand than its owner's is not its deck's play; `random` has no list and no table. Games are added up as they land — threads, `--procs`, `--resume` — so the file is the same at any job or process count and a run of any length holds tables, not games. Off, nothing is counted and a seeded run is byte-identical; on, the games are the same games (DeckLab/card_census.gd) | off |
| `--record-max N` | at most N logs per run; `0` is no cap. Exact per process, "about N" across `--procs` workers, each of which counts the folder before it writes. A thousand logs is a gigabyte | 50 |
| `--bundle` | with `--record`: a **report bundle** beside each game log, `OUT/records/<the log's name>.zip` — the log, both decks' exact lists, the seed, the rules (the preset, the overrides and every fork's value), both pilots' AI profiles knob by knob, the game, commit, Godot and card-pack versions (each pack with a content hash), the stall or failure reason and where the game stood, the game's MPN record and a `README.txt` — for somebody else to play again on their own machine. Each such game is played once more after the run, alone, for its record and to check that it replays. Without `--record`, `--record stalls`. A game in play when a run crashed gets one from `--resume` (2026-12-18, [the report bundle](#the-report-bundle--a-game-somebody-else-can-play-again-2026-12-18)) | off |
| `--replay-bundle PATH` | play the game in a bundle (the `.zip`, or the folder it was unzipped to) again and say whether it went the same way: the same result and the same log, line for line (exit 0), or another way (exit 5, with where the logs part and whether a difference was to be expected — another version, other scripts, other card packs, other rules). A bundle this Lab cannot play is refused (exit 2) with what is wrong. Takes only `--out DIR` (the replay's `replay.json`, `game.log`, `game.mpn`), `--quiet` and `--no-banner`; a wrapper's `--procs`, `--jobs`, `--progress`, `--no-elo` and `--no-svg` are let be | — |
| `--resume OUT` | finish the run in OUT that was interrupted: its `run.json` says `exit: null` (or `exit: 1` with its checkpoint kept: a run that played but could not write its files, 2026-12-16) and its `checkpoint.jsonl` holds the games that landed. The line that started it is read back from `run.json`, those games are kept, the rest are played, and the report is written as if nothing had happened. The whole command — anything typed beside it is refused (2026-09-27, [the resume](#the-resume-2026-09-27)) but for `--quiet`, `--no-banner` and `--progress MODE`, which change only how it prints (2026-10-03) | — |
| `--deck-pool LIST\|DIR` | what `random` draws from (see below) | `decks/` |
| `--packs LIST` | the card packs in force for THIS RUN: `all` (every pack found), `none` (the base cards alone), or ids — `pack-3,pack-7`, or bare `3,7`. In memory only, workers included; the game's own setting is never written. Omitted, the base cards alone, whatever packs the game has switched on — the same games on every machine (2026-12-16; see [the packs](#the-card-packs----packs-2026-09-25)) | none |
| `-h`, `--help` | switch reference | — |
| `-V`, `--version` | the project's version, answered by `deck_lab.sh` without starting the engine | — |

### The card packs — `--packs` (2026-09-25)

Until this switch the Lab played with whatever `settings.cfg` said, which
in a fresh checkout is the base cards alone — so 71 of the 76 tournament
lists were proxy decks to it (the census above), and a run over Ice Age
meant one of the isolated `tools/pack_N_deck_lab.gd` entry points under
the test profile. `--packs LIST` puts packs in force for one run:

```
DeckLab/deck_lab.sh --deck-a decks/tournament/wc1995_blumke.deck \
                    --deck-b decks/tournament/wc1996_hovi.deck --packs all --games 200 --no-elo
DeckLab/deck_lab.sh --matrix mine/ --packs 3 --games 50 --no-elo
```

- `all` is every pack FOUND on this machine (`SHANDALAR_PACK_N`, the
  `cardpacks/` folder beside the executable, `../shandalar-packs/` in a
  checkout), `none` is the base cards, and a list names them — `pack-3`
  or `3`, once each, in the order given. A word that is none of those, a
  pack this build does not know (`pack-10`) and a known pack that was not
  found (the refusal lists every path it was looked for at) are each exit
  2 before a game is played.
- The packs are enabled **in memory alone**: the player's `settings.cfg`
  is never written, and a fanned-out worker enables the same list before
  it plays (its results are byte-identical to the in-process run).
- The report's `settings:` line names them (`packs pack-3, pack-7` —
  `packs none` for the base cards) and `results.json` carries `"packs"`,
  so a run says what it was played with.
- A deck that needs a pack the run does not have is still a proxy deck
  and still skipped by name — the census rule is unchanged, the
  denominator is what moved.
- **Without `--packs`, the base cards alone (2026-12-16).** Whatever
  packs the game has switched on in Options, a run without the switch
  plays the base cards, so the same line plays the same games on every
  machine — from a checkout's `deck_lab.sh` (which never applied the
  game's setting) and from the shipped game's own `deck_lab.sh` (whose
  setting's packs are taken out again, in memory, as `--packs none`
  would). Until that day the help and this page said the game's setting
  decided, and a checkout's `run.json` named the setting's packs in
  `packs_on` while every game was played on the base cards. `packs_on`
  is now read from the card registry — what the games were played with.
- A deck named on the line that needs a pack is refused naming the packs
  its cards come in and the switch that plays it — `These cards come in
  pack-2, pack-3 and pack-4: add --packs 2,3,4 (or --packs all) — without
  --packs the Lab plays the base cards alone.` — on stderr and in the
  refusal's `message`, with `packs_needed` beside it.

What `--packs all` unlocks, the census re-run with all seven packs
(2026-09-25):

| folder | decks | blocked | load | what still blocks |
|---|---|---|---|---|
| `decks/tournament/` | 76 | 33 | **43** (was 5) | Mirage, Visions and Weatherlight names |
| `decks/community/` | 64 | 3 | **61** (was 48) | the same three sets |
| `decks/extended_community/` | 15 | 1 | **14** (was 1) | `reanimator_comer_1997`, four Mirage-era names |

Chaos Orb, the census's twenty-deck card, is in Pack 1 — which is why the
Old School folder opens. The AutoDeck CLI below takes the same switch, so
a field mined from a pack is played with the same word.

### `random` — measuring a deck against the field

Either deck argument may be the literal word `random` instead of a path.
It is the setup screen's own `<random deck>` row in the CLI, and it is
deliberately the same mechanism rather than a second one: the pick runs
through the setup screen's `random_deck_path`, which is static and
RNG-injected precisely so both callers can share it. (The Lab loads the
screen by its path, and only for a `random` run, since 2026-12-16: naming
its class compiled the screen into every run.)

```
DeckLab/deck_lab.sh --deck-a my_brew.deck --deck-b random --games 2000
DeckLab/deck_lab.sh --deck-a my_brew.deck --deck-b random --deck-pool tier1/ --games 2000
```

A real deck is drawn **per game**, so 2000 games is 2000 draws from the
field and not 2000 games against one opponent. `--deck-pool LIST|DIR` says
what the field is (default `decks/`), and `--group` narrows it exactly as
it narrows `--gauntlet` — and, since 2026-09-02, reaches into the group
subfolders the same way (`--deck-pool decks/ --group ancients` is the
field of *Spells of the Ancients* enemy decks; see the switch table).

Four things are worth knowing about what you get back:

- **The pool is loaded and validated before a single game runs.** A deck
  in the field that does not parse, or that `--format` refuses, fails on
  the command line — not 400 games into a run that has already printed a
  header.
- **No deck under test is ever in its own field**, whichever side it sits
  on. A mirror match is a guaranteed 50% that dilutes the very number you
  are trying to read.
- **The draw is seeded from each game's own seed**, not from one RNG
  walked down the list, so game *i* faces the same opponent however many
  games you ask for: `--games 200` and `--games 2000` share their first
  200 pairings, and the longer run is the shorter one plus more evidence.
- **The report always splits the aggregate by opponent.** This is not
  decoration. With a five-deck field the aggregate is a weighted average
  of a handful of matchups, and it hides which of them did the damage —
  White Knights' first measured `45.0% vs the field` was 75% against
  Black-Red Raiders and **0 for 9** against Blue Skies.

`<random deck>` is a label for a row of the report, never a deck: it takes
no Elo rating and gives none. Each game is recorded in the ledger against
the deck that actually played it, so a run against the field rates every
deck in the field as well as the deck under test.

### Matches — `--best-of` and `--sideboard` (2026-09-02)

Both flags were absent until AI sideboarding existed, and the reason was a
missing capability rather than a design choice: without it the duels of a
best-of-N are independent, so a match result carries no information a game
result did not already carry, and `--sideboard on` would have changed
nothing at all. [AiSideboard](../engine/ai/ai_sideboard.gd) is what made
them worth wiring.

```bash
DeckLab/deck_lab.sh --matrix decks/ --games 60 --seed 4242 \
              --best-of 3 --sideboard on --no-elo
```

With `--best-of N` (1, 3 or 5 — the two lengths the 1997 record sentence
can narrate plus the gauntlet's `Best of &One`, see `MatchState`), **one
unit of work is a MATCH, `--games`
counts matches, and every figure in the report is a match figure** — the
header says `matches/matchup` rather than `games/matchup` so it cannot be
misread. Two things then make a match more than N duels: the **loser of a
duel is on the play** in the next one, and — with `--sideboard on` — each
seat **sideboards between duels** on what it saw the opponent play, never
on the opponent's decklist. How many cards a seat may move is its AI
profile's `sideboard_swaps`, so `--profile-a`/`--profile-b` change this
too and `apprentice` never sideboards at all. `--sideboard` without
`--best-of 3` or `5` is refused — with no match, or with `--best-of 1`,
there is nothing for it to be between.

The one figure that is still per-duel is `avg turns`, which is the mean
duel length inside the match — "a match took 34 turns" is not a number
anybody reads.

**THE FIRST EXPERIMENT, run on 2026-09-02** — the one the design named,
`--best-of 3 --sideboard on` against `off` on the same seed
(`--matrix decks/ --games 60 --seed 4242`, 600 matches a side, ~165s
each). **The delta is emphatically not zero**, so the sideboards are real
answers and the heuristic finds them. Every deck's overall match win rate
across the matrix:

| deck | sideboard off | sideboard on | delta |
|---|---|---|---|
| Black-Red Raiders | 49.0% | 62.2% | **+13.2** |
| Mountain Artillery | 17.2% | 24.2% | **+7.0** |
| White Knights | 60.4% | 60.4% | ±0.0 |
| Big Green | 39.5% | 31.6% | **−7.9** |
| Blue Skies | 83.8% | 70.6% | **−13.1** |

Both sides board, so a delta measures whose sideboard is better. The
biggest single move is Black-Red Raiders vs Blue Skies, **18.3% → 53.3%**:
four Red Elemental Blasts against a mono-blue deck is exactly the card the
heuristic is meant to find, and it finds it. Blue Skies, the best deck in
the field, is the one sideboarding costs most — which is what happens to
the best deck when everybody else gets to bring in answers to it.

### The duel settings

Every setting the battle-setup screen can choose is reachable from here.
That is a rule, not a nicety: a setting only the GUI can set is a setting
that can only ever be exercised by a human clicking, and this is the tool
that runs a thousand games.

| Switch | Meaning | Default |
|---|---|---|
| `--lives A,B` | starting life per seat; one number sets both | `20,20` |
| `--ante N` | stake N cards each before the deal (the original's `&Ante`) | 0 |
| `--names A,B` | seat names in the log | `SeatZero,SeatOne` |
| `--format NAME` | require a deck format: `unrestricted`, `wild`, `type1`, `type1.5`, `highlander`. An illegal deck **fails at parse time**, naming the card. Since 2026-09-01 the check counts the deck's `SB:` SIDEBOARD with its maindeck — which is also what keeps a sideboarded deck legal at duel 2, since a one-for-one swap leaves the union of the two piles alone | none |
| `--group NAME` | when a DIR is expanded, keep only one deck group: `originals`, `ancients`, `planeswalkers`, `coyote_tex`, `kevin_bane`, `other`, `starter`, `tournament`, `community`, `extended_community`, `user` — or `all`, every group at once. The Portal 1997 starters, the Portal Second Age decks and the Playable variants have no value of their own; `--group all` includes them. Since 2026-09-02 a DIR given with `--group` is walked **into its subfolders** — that is how the 312 ported decks under `decks/1997/<group>/`, `decks/tournament/`, `decks/community/` and `decks/extended_community/` ([decks-1997.md](../docs/decks-1997.md)) are reached: `--gauntlet decks/ --group originals` is the 55 enemy decks of the 1997 game, `--group community` the 48 proxy-free community decks. Without `--group` a DIR is its own files only, so the default field is still the five starter decks. A DIR deck that holds proxy cards is skipped with a note on stderr (a named file is never skipped; the loader refuses it and says why) | all |
| `--mulligan on\|off` | offer the mulligan before turn 1 — since 2026-09-08 the PARIS one (any hand, one card fewer each redraw, until the seat keeps), each seat judged by its pilot (`AiProfile.mulligans`; the plain rule when that knob is off) | **on** — see below |
| `--rules NAME` | a rules preset: `modern_mana_burn` (the player's default table: modern rules, mana burn on), `modern` (mana burn off) or `fifth` (the 1997 preset: every fork at the 1997 answer except `no_window_after_combat_damage` and `shields_before_damage_effects`, which stay off) | **`modern_mana_burn`** — see below |
| `--rule KEY=on\|off` | override one fork on top of `--rules`; repeatable. Keys: `mana_burn`, `attackers_revocable`, `tapped_artifacts_stop`, `life_checked_at_phase_end`, `pool_empties_on_attack`, `damage_prevention_window`, `free_damage_assignment`, `damage_effects_fixed_order`, `sacrifice_clauses_wait` and `modern_legend_rule` (both off under every preset), `delayed_effects_at_once`, `earthbind_always_grounds`, `potential_draws` (2026-12-10; a person's seat only — the Lab's computer seats draw at once under either answer, so it moves no Lab game) `no_window_after_combat_damage` (2026-12-10; off under every preset, `fifth` included) and `shields_before_damage_effects` (2026-12-11; off under every preset, `fifth` included; it changes a game only beside `damage_effects_fixed_order`, as `--rules fifth --rule shields_before_damage_effects=on`) | — |
| `--best-of N` | play MATCHES of up to N duels (1, 3 or 5) instead of single duels — the original's `&Best of:` | 0 (`&Free play`) |
| `--sideboard on\|off` | let each AI seat swap cards with its own sideboard between the duels of a match; needs `--best-of 3` or `5` | off |

**Every default above is what this tool did before the flag existed — with
two deliberate exceptions, `--rules` and `--mulligan`.** The determinism check — same seed,
same win/loss split, byte-identical `matchups.csv` — is how this project
proves an engine change was safe, and a moved default silently invalidates
it. A run at the defaults prints no `settings:` line and writes the same
report it always has.

**The rules default (owner, 2026-10-07, 0.50.16).** The Lab plays the table
a player's own duel starts at, `RulesOptions.DEFAULT_PRESET` — modern rules
with **mana burn on**. Until 0.50.16 it played plain `modern` (no mana burn),
and the whole-game campaign found Lab measurements blind to the AI's
mana-burn mistakes because of it (392 points of self-inflicted burn in 300
tournament duels that a `modern` Lab run could not see). So:

- **a baseline taken before 0.50.16 was taken under `modern`**: compare it
  with a new run by passing `--rules modern`, or retake it;
- a run interrupted before 0.50.16 resumes (`--resume`) under the `modern`
  it started with — its `run.json` names no rules — and every run since
  records its preset in `run.json`;
- a run at the new default prints no `rules` on its `settings:` line;
  `--rules modern` and `--rules fifth` do.

Since 0.70.20 (GitHub issue #22) the `modern_mana_burn` preset empties the
mana pools at the 1997 phase ends, as Magic did while mana burn was a rule:
mana made during an attack lasts until combat is over. Before, it emptied
them at every step, as plain `modern` still does, so a baseline taken under
the default before 0.70.20 may differ from a new one where mana floats.

**The mulligan default (owner, 2026-10-28).** The Lab offers the mulligan
before turn 1, as every real duel does — `--mulligan off` is now the
switch, not `on`. The same three consequences as for the rules:

- **a baseline taken before 2026-10-28 dealt its sevens as they came**:
  compare it with a new run by passing `--mulligan off`, or retake it;
- a run interrupted before the change resumes with the mulligan off it
  started with — its `run.json` names no `mulligan` — and every run since
  records it there;
- a run at the new default prints no `mulligan` on its `settings:` line;
  `--mulligan off` does.

`--rules fifth` is the one worth reaching for on its own: it replays a whole
pool under the ruleset the 1997 game actually played (mana burn on, attacker
selection committed, and the rest of `RulesOptions.FORKS`), which had never
been measurable at scale.

### The AI's skill and its sideboarding — where the switches are

The two things a player or a tester most often wants to set about the AI
are the same two switches in both places:

| | in the game (battle setup screen) | in the Lab |
|---|---|---|
| AI skill | **`AI difficulty:`** picker on each AI seat — Apprentice, Magician, Sorcerer, Wizard (default Wizard); hover it for what each level does | `--profile-a NAME` / `--profile-b NAME` (default `wizard`) |
| sideboarding | **`Sideboard between duels`** checkbox (greyed in `Free play`); governs the human's between-duels dialog AND whether the AI seats swap | `--sideboard on\|off` (default off; needs `--best-of`) |

They are the same [AiProfile](../engine/ai/ai_profile.gd) presets and the
same `sideboard_between_duels` flag on `DuelConfig`/`MatchState`, so what
the Lab measures is what the game plays. How many cards an AI seat may
move is the profile's `sideboard_swaps` (Apprentice 0 — it never
sideboards; Magician 2, Sorcerer 3, Wizard 4), and `--sideboard off` /
the unticked box stops [AiSideboard](../engine/ai/ai_sideboard.gd) from
running at all (`MatchScreen._ai_sideboards`, pinned by
tests/ui/test_match_screen.gd). Every level runs the same decision code;
the lower ones fumble more of it (`mistake_chance`) and the Apprentice
never holds instants open.

### The 2026-09-02 AI capabilities pass — before and after

The AI was rewritten to use what its cards can do (the class doc of
[ai_player.gd](../engine/ai/ai_player.gd) lists what; one test per item
in tests/ai/test_ai_capabilities.gd). Measured on the shipped decks, same
seeds before and after, wizard vs wizard, modern rules, no mulligan:

`--matrix decks/ --games 100 --seed 1` (row deck's win rate):

| pairing | before | after |
|---|---|---|
| Big Green vs Black-Red Raiders | 43.0% | 50.0% |
| Big Green vs Blue Skies | 30.6% | 47.0% |
| Big Green vs Mountain Artillery | 63.6% | 62.0% |
| Big Green vs White Knights | 49.5% | 65.0% |
| Black-Red Raiders vs Blue Skies | 28.0% | 41.0% |
| Black-Red Raiders vs Mountain Artillery | 66.7% | 40.0% |
| Black-Red Raiders vs White Knights | 40.0% | 47.0% |
| Blue Skies vs Mountain Artillery | 82.0% | 64.0% |
| Blue Skies vs White Knights | 64.0% | 59.0% |
| Mountain Artillery vs White Knights | 30.0% | 47.0% |

Both seats changed, so a matrix cell says how the DECKS fare under the
new pilot, not how much better the pilot is. The pilot's own measure was
a scratch A/B harness (new AI vs the old one, 25 pairings including
mirrors, seats alternating, 1000 games, seed 1): the new AI wins **65.5%**
as Wizard (seed 2: 66.3%), 64.0% as Sorcerer, 63.3% as Magician and
55.9% as Apprentice, with 0 stalls and 0 refused actions. The profiles
stay ORDERED — mirror matches, profile P in seat A vs a Wizard in seat B,
`--games 40 --seed 7`, five decks pooled: Apprentice 19.5% (was 25.8%),
Magician 36.5% (37.0%), Sorcerer 43.5% (41.5%), Wizard 45.5% (43.8%).
The cost is CPU: ~6 games/s on the matrix where it was ~9.

### The sweep — one knob, three pairs, one run (2026-09-06)

Every AI capability this project has measured was measured the same way,
by hand, in three runs: the CANDIDATE pair (deck A piloted with the knob
on, deck B with it off, same seeds), the NULL pair (both seats off), and a
CONTROL pair — two decks the knob cannot fire on — which had to come out
byte-identical to its own null, or the "delta" was the seeding, not the
knob. Three commands, three reports, a spreadsheet, and the control was
checked by eye. `--sweep` is those three runs as one command and one
report:

```
DeckLab/deck_lab.sh --deck-a decks/1997/ancients/dracur.deck --deck-b big_green.deck \
    --sweep pays_sacrifices=on,off \
    --control-deck-a big_green.deck --control-deck-b white_knights.deck \
    --seed 11 --games 1000
```

`KNOB` is any `AiProfile` knob (`pays_sacrifices`, `casts_timed_spells`, `counts_cards`, `levels_boards`,
`paces_draws`, `holds_duplicates`, `animates_to_attack`, `times_sweeps`, `trusts_abyss`, `pumps_to_attack`, `breathes_plainly`, `spends_counters`, `ranks_counters`, `tutors_for_the_turn`, `reads_gaze`, `reads_manlands`, `reads_pumps`, `counters_by_shape`, `reads_lethal_x`, `minds_pain`, `fits_auras`, `holds_repeats`, `feeds_worst`, `spares_own`, `prices_liabilities`, `checks_before_casting`, `reinforces_blocks`, `minds_the_vise`, `runs_loops`, `holds_the_closer`, `counts_the_race`, `reads_race`, `holds_tricks`, `prices_offers`, `pays_the_rent`, `buys_life`, `swaps_life`, `takes_the_turn`, `blocks_several`, `reads_several_blocks`, `wakes_idle_cards`, `weighs_sliver_lords`, `counts_own_x_burn`, `prices_threats`, `casts_keyword_tricks`, `answers_dooms`, `fends_combat_damage`, `blocks_with_companions`, `splits_prevention`, `holds_empty_discards`, `weighs_gifts`, `untaps_lands_for_mana`, `times_sorcery_pumps`, `banks_mana`, `counts_stored_mana`, `counts_their_mana`, `banks_storage`, `activates_north_star`, `prices_extra_turns`, `spends_their_mana`, `reads_shown_answers`, `holds_for_shown_answers`, `shields_heads`, `commands_last_answer`, `pumps_before_spells`, `breaths_in_crack_back`, `wakes_tempest_cards`, `hushes_combat_damage`, `reads_negators`, `holds_negators`, `wakes_urza_engines`, `feeds_extruders`, `reads_formations`, `reads_their_formations`, `picks_outlet_fodder`, `counts_the_gaze`, `turn_search_nodes=0,48`, `counter_threshold=4,5,6`, `holds_x_burn=0,3,5`, `crack_back_margin=0,6,10`, `aggression=0.3,0.7`, `w_hand=1.5,2.0,2.5`, `defender_scale=0,0.4`, `ability_bonus=0,0.5`, `gang_limit=2,4`, `gang_pool=4,8`, `life_by_creatures=0.5,1`, `empty_board_penalty=4,8`, `mana_by_color=1,2`, ...); the values read as
the knob's own type, so `pays_sacrifices=maybe` and `counter_threshold=x`
are refused with exit 2, as is a knob that does not exist. The null is
`off` for a boolean and the seat-A preset's own value for a number unless
`--null` says otherwise. Mind what a knob actually fires on when you pick
its control pair: `pumps_to_attack` grew on 2026-09-09 to cover the BLOCK
declaration as well as the attack (and to read Dragon Whelp's and Nalathni
Dragon's card-local breath), and again the same day to make the breaths
the pilot BUYS match the ones the declaration was priced with — the
trampler's overflow and the one pool split among several bodies — and a
fourth time, when the recovery learned to ask the GANG's question (do
these bodies TOGETHER kill it) and an unblocked attacker's breath began
booking the held instant as well as its own second main phase. So its
control must hold no activated self-pump on EITHER side of the table —
Big Green vs White Knights still replays its null game for game, 1,000 of
1,000, in every arm of six runs, and of ten more on 2026-09-09 (five
pairs on the candidate tree and the same five on its baseline). And a
FOURTH time later the same day, to answer a BURN SPELL ON THE STACK with
the victim's own breath. So its control must hold no activated self-pump
on EITHER side of the table AND nothing that points damage at a creature
— Big Green vs White Knights holds neither, still replays its null game
for game (1,000 of 1,000, in every arm of ten runs). And a FIFTH time on
2026-09-10, when the breaths a block was DECLARED on began to be bought
before the pilot's own pre-emptive regeneration shield could spend them —
so its control must ALSO hold no regenerator beside a firebreather, which
Big Green vs White Knights again does not: 2150-1850 byte-identical to
its own null in every arm of six more runs (525-475 at 1,000). The live
pair for that reading is Vampire Lord vs Big Green at seed 11 — two
firebreathers and a Will-o'-the-Wisp reaching for the same Swamps — and
on the merged tree it reads **20.3% null / 23.4% `on`** at 4,000 games
per arm, **19.7% / 23.3%** at 1,000. (The 19.8% / 23.9% the fourth pass
printed for the same pair is one game and six away from that; it is the
same on both trees of the fifth pass's A/B and the control replays
525-475 exactly, so it is a stale pre-merge number rather than a moved
null. The reading is invariant in `--jobs`, checked at 4 and at all
cores.)
`spends_counters` (2026-09-09) fires wherever a permanent's ability costs
"remove N counters from this permanent" and the counters are on it, so its
control must hold no Osai Vultures, Scavenging Ghoul, Necropolis of Azar,
Triskelion, Rasputin Dreamweaver or Life Matrix — Big Green vs White
Knights holds none of the six, and no counter at all. `prices_liabilities` (2026-09-09) fires
on a permanent of the pilot's OWN that is worth less than nothing to it,
so its control must hold no Lich, no Mana Vault, no permanent that stops
untapping (a Paralyze, a Meekstone, an Arena of the Ancients) and no
creature whose printed upkeep line names a mana price it might not
reach — Big Green vs White Knights again, byte-identical to its own null
in every arm of eight runs. It GREW twice on 2026-09-10 and the control
pair holds against both: the dead-weight reading now follows the untap
price printed on an ATTACHMENT (Paralyze's {4}, the pool's one such aura
— Holy Strength grants and takes nothing back), and the sting a punisher
deals its target's controller is priced on the ENEMY side as well as our
own, so the control must also hold no Detonate. Neither deck does; Big
Green vs White Knights is 525-475 byte-identical to its own null in every
arm of five more runs at 1,000 games and one at 2,000.
`ranks_counters` (2026-09-10) fires only where a COUNTERSPELL is cast, so
its control must hold none on either side of the table — Big Green vs
Mountain Artillery holds none in either main deck (Mountain Artillery's
Red Elemental Blasts are sideboard cards, so keep `--sideboard` off or
pick another pair). Mind also that the knob does nothing in a deck whose
counters are all the same card: with two Counterspells and nothing else,
there is no order to get wrong. `holds_x_burn` (2026-09-10) is a NUMBER
and fires only where a spell whose X IS its damage is pointed at a
creature (`EffectIntent.damage_uses_x` — Fireball, Disintegrate, Drain
Life), so its control must hold none of them — Blue Skies vs White
Knights holds no X burn at all (Psionic Blast's four is printed and
Braingeyser's X is cards, not damage), which is what the HOLD half was
measured against and is no longer enough (below). Its null is 0 and NOT the seat's own preset
value, so a sweep of it wants `--null 0` written out — a wizard seat's
own value is 5, and a sweep that lets the default stand is measuring 3
and 0 against 5 rather than against the shipped tree before the knob
existed.
**AND ITS CONTROL PAIR CHANGED ON 2026-09-10**, when the knob grew its
CHAIN half. Blue Skies vs White Knights was byte-identical to its own
null while the knob was only the hold; it is not any more, and the
reason is one card. The chain's second half releases a held burn
spell that kills a creature ONLY because of the damage already marked on
it (`AiPlayer._finishes_damaged`, marked damage being wiped in the
cleanup step), and **Blue Skies holds three Psionic Blasts** — four
damage, printed, an instant. So the knob now fires on a deck with no X
burn in it at all: seven of two thousand control games differ at both 3
and 5, the first at game 751. A control for `holds_x_burn` must hold no
targeted burn of ANY kind on either side, X or printed — **Big Green vs
White Knights** holds none (Big Green's Hurricane is a sweeper, which
the chain refuses on both sides of the reading, and Giant Growth is a
pump), and it replays its own null game for game.
`times_sweeps` (2026-09-10) grew the same way and its control has to be
picked with the same care: it prices EVERY sweeper — a spell as well as
an activated ability — so a control must hold no `DestroyAll` and no
`DamageAll` on either side. White Knights' one Wrath of God and Big
Green's one Hurricane both disqualify the usual pair; **Blue Skies vs
Black-Red Raiders** holds neither, and is byte-identical to its own null
(1158-842 at 2,000 games). The live pair for its DEFERRAL half is a deck
with an ACTIVATED sweeper in it — `decks/1997/ancients/witch.deck` runs
four Nevinyrral's Disks, `decks/variants/the_deck_playable.deck` two —
against a board that actually attacks.
`reads_gaze` (2026-09-10) fires on three printed shapes and its control
must hold none of them: a trigger that destroys what it blocks
(Cockatrice, Thicket Basilisk), a printed rampage (all seven are Legends
cards — Craw Giant, Frost Giant, Wolverine Pack, Marhault Elsdragon,
Aerathi Berserker, Hunding Gjornersen, Chromium — and NO deck in
`decks/` holds one, which is why the rampage half is pinned by
`tests/ai/` and not measured here), and an activated ability that
destroys a TAPPED creature (Royal Assassin, Tetsuo Umezawa). Big Green
vs White Knights holds none of the three. `reads_manlands` (the same
day) fires wherever a permanent can animate ITSELF — the pool's two are
Mishra's Factory and Jade Statue — on EITHER side of the table, because
the knob is one fact read twice: theirs is a blocker our attack has to
price and ours is a blocker we buy once their attackers are declared.
Its control must hold neither, and Big Green vs White Knights again
does not.
`reads_pumps` (2026-09-10) fires wherever a creature on the side
OPPOSITE the seat being swept carries an activated self-pump with no tap
cost — seventeen cards in this pool, the same shape `pumps_to_attack`
reads on its own side (Frozen Shade, Carrion Ants, Killer Bees, Shivan
Dragon, Granite Gargoyle, Vampire Bats, Fire Drake, the three Walls, and
so on; Atog, Fallen Angel and Osai Vultures pay in a BOARD rather than
in mana and are refused). Its control must hold none of them: Big Green
vs White Knights holds none, and is 1075-925 byte-identical to its own
null in every arm of six runs at 2,000 games and 525-475 in all eleven
at 1,000. **Mind what the pool actually holds when you pick the live
pair.** Of the five shipped starters only Mountain Artillery (3 Granite
Gargoyle, 1 Shivan Dragon) and Black-Red Raiders (1 Shivan Dragon) hold
one at all, so fourteen of the twenty starter matchups measure **exactly
0 games different**; the decks that put the question are the 1997
enemies — `decks/1997/originals/vampire_lord.deck` (4 Carrion Ants, 4
Vampire Bats, 22 Swamps), `ape_lord.deck`, and
`decks/1997/ancients/crag_hydra.deck` (Great Hydra: 4 Granite Gargoyle,
4 Wall of Fire, and 4 Lightning Bolt and 4 Mana Flare beside them, which
is the "pumps AND instants" pair the design note asks for). The
community Necropotence list the note names CANNOT be played: six
proxies, exit 2.
`counters_by_shape` (2026-09-10) is read inside `_try_counter`, which no
seat without a counterspell in hand ever reaches, so its control must
hold none on either side of the table — Big Green vs White Knights holds
none, and is 525-475 byte-identical to its own null in every arm of six
runs at 1,000 games. **Mind what the pool holds when you pick the live
pair, twice over.** The knob needs a counter deck in seat A AND an
opponent that casts one of the shapes it reads, and the shapes are the
ones a printed worth gets wrong: a sweeper, an X burn or a player-hitting
Earthquake, a deck-out draw, an extra turn, a wheel. **Coral Reef vs
White Knights measures exactly 0 games different** — White Knights' one
Wrath of God already clears a Wizard's 5.0 bar, the deck holds no X burn
and no extra turn, and Coral Reef's only creature answer is a Boomerang
that costs the same as its Counterspell — which is a pool fact and not a
null result. The pairs that put the question are The Deck (playable) vs
**Mountain Artillery** (2 Fireball, 1 Earthquake, 4 Lightning Bolt:
40.2% → 51.6%) and vs **Black-Red Raiders** (42.7% → 49.9%). Of the five
shipped starters only Blue Skies holds a counterspell at all, and only
two of them, so the starter matrix moves by at most six games in a
thousand.
`reads_lethal_x` (the same day) fires only where a LIFE-FOR-MANA spell is
in the deck, which in this pool is **Channel and nothing else**, so its
control must hold none — Big Green vs White Knights again, 1075-925
byte-identical to its own null in both arms at 2,000 games. Ten decks
name Channel and **only three of them can be played**: the 1997
`summoner.deck` (originals and duels) and `sargent_2009_summoner.deck`.
The other seven are proxy-blocked — `wc1994_lestree` and
`fork_recursion_chalice_1995`, which `docs/forge/casting.md` P6 names for
its own measurement, are BOTH of them (Chaos Orb), as are
`wc1994_symens`, `wc1994_defoucaud` (Chaos Orb), `wc1995_stern` (12
proxies) and `wc1995_justice` (10); `explosion_wright_1994` loads but its
list holds no Channel, only the archetype's name in a comment. Channel is
restricted, so a deck plays exactly one, and the knob's answer differs in
about one game in five (409 of 2,000 against White Knights, 420 of 2,000
against Big Green).
**Mind also that five of them default ON at Sorcerer and Wizard** — and
that `checks_before_casting` defaults ON at the Wizard — so a sweep of
some OTHER knob taken against a published number must pin all six off on
both seats
(`--profile-a wizard:reads_gaze=off,reads_manlands=off,reads_pumps=off,`
`counters_by_shape=off,reads_lethal_x=off,checks_before_casting=off,`
`reads_race=off,holds_tricks=off`
`reinforces_blocks` (2026-09-10) fires wherever a block is DECLARED at
all, which is every game with a creature in it — so unlike the three
above it has no card list, and **the only control it cannot fire on is a
creatureless pair**. Write two forty-land lists beside the run (forty
Forests against forty Mountains: they deck out at 68 turns and play
1000-1000) and pass them as `--control-deck-a` / `--control-deck-b`; that
pair is byte-identical to its own null in every arm of every run of
2026-09-10. Big Green vs White Knights is NOT a control for it. **Mind
what the pool holds when you pick the live pair**: what the knob needs is
a body that survives an attacker without killing it and a spare body
beside it, so the starters that show it are the ones with a wall or a
fat-bottomed creature. No shipped starter holds a WALL at all — four of
the twenty starter matchups measure exactly 0 games different and the
liveliest six all have Big Green (Ironroot Treefolk, Giant Spider) in
them — and the deck that puts the question is a 1997 enemy:
`decks/1997/originals/priestess.deck`, four Wall of Swords and four Wall
of Spears, which measures **+4.4 ±1.7 against Big Green**.
`crack_back_margin` (2026-09-10) is a NUMBER whose null is the seat's own
value, so **a sweep of it wants the null written out** —
`--sweep crack_back_margin=0,6,10 --null 0` — the lesson `holds_x_burn`
learned the same day. It takes the same creatureless control, for the
same reason: the crack-back search reads THEIR creatures and there are
none. Every preset ships 0, so the `0` arm replays the null game for
game; the sweep of 2026-09-10 is written up in `docs/ai-difficulty.md`
§4 and its answer was no.
`reads_race` (2026-09-10) reads the REACH of both boards and moves rung 2
of the block ladder, so like `reinforces_blocks` it has no card list and
**takes the same creatureless control** — forty Forests against forty
Mountains, where both clocks are NEVER and no margin ever moves. It is
byte-identical to its own null in every arm of every run of that day
(2 000 games an arm on four pairs, 1 000 on five gauntlets). **Mind what
the knob can even see when you pick the live pair**: nothing moves unless
the FASTER of the two clocks is inside four turns
(`AiPlayer.RACE_HORIZON`), so a pair that spends its games on a 20-20
board barely exercises it at all — The Deck (playable) against Mountain
Artillery, which `docs/forge/combat.md` P1 names as the archetypal
control-versus-beatdown race, measures **1 game different in 2 000**,
because a control deck's own reach is usually zero and a clock of never
is not a race. The pairs that move are the ones with a creature deck in
seat A. And mind that the knob's ATTACK half was refused: a sweep of
`reads_race` measures the block trade margin and nothing else.
`holds_tricks` (2026-09-10) fires only where a PUMP INSTANT of the Giant
Growth shape is in the seat's hand — a single non-self `PumpEffect` with
a toughness bonus — and **this pool holds exactly TWO of them, Giant
Growth and Righteousness**. So its control is any pair holding neither,
and White Knights vs Blue Skies is the one used (byte-identical to its
own null, 560-1440, in every arm of four sweeps at 2 000 games and five
gauntlets at 1 000). **Of the five shipped starters only Big Green holds
one** (3 Giant Growth), so **16 of the 20 starter matchups measure
exactly 0 games different** and the whole reading lives in Big Green's
four. The decks that put the question hardest are the 1997 enemies with
four apiece — `decks/1997/originals/beast_master.deck`, `druid.deck`,
`guardian_of_the_tusk.deck`, `decks/1997/ancients/alt_a_kesh.deck` and
`fungus_master.deck`. It also needs a BLOCKER on the other side to have
anything to bait, so a pair whose seat B empties its board is a pair the
knob sleeps through.
`counts_the_race` (2026-09-10) fires on two shapes and its control must
hold neither on EITHER side of the table: a repeatable MILL on a
battlefield (an activated ability with a `MillEffect` and a `{T}` in its
cost — **Millstone and nothing else in this pool**), and a WHEEL with a
fixed count in the swept seat's hand (Timetwister and Wheel of Fortune;
Winds of Change is `EffectIntent.WHEEL_REDRAW` and every reader of the
field already stands down on it). **Big Green vs White Knights holds none
of the three** and is byte-identical to its own null in every arm of
every run of that day — 1058-942 at 2 000 games under `--lives 400,400`,
550-450 at 1 000 at the default life. With no mill on either battlefield
`AiPlayer._mill_rate` is 0 and `_library_slack` is the integer expression
`paces_draws` has answered since 2026-09-07, so a pair with no wheel in
it cannot move at all.
**MIND WHAT THE POOL HOLDS, AND MIND IT TWICE.** Five decks in `decks/`
play a maindeck Millstone — `tournament/ptcs_regnier`, `ptcs_loconto`,
`wc1995_redi`, `ptny1996_sclafani`,
`extended_community/os_tinker_the_deck_menendian_2014` — and **NOT ONE OF
THEM LOADS**; all five are proxy-blocked (exit 2), and three of them are
the decks `docs/forge/casting.md` P3 names for its own measurement.
(`wc1995_hernandez` says "Millstone control" in a COMMENT and plays none;
`ptdallas1996_baca` keeps two in its `SB:` sideboard, which the Lab never
swaps in without `--best-of`.) So the mill half of this knob cannot be
measured here at all and is pinned by `tests/ai/` alone, exactly as The
Rack's slope is for `minds_the_vise`.
**AND THE WHEEL HALF NEEDS A GAME THAT REACHES THE LIBRARIES.** The guard
says nothing unless one of the two decking clocks is inside
`AiPlayer.PACE_HORIZON` (twenty turns), which a duel at twenty life
almost never is — the starter matrix measures **exactly 0 games
different**, on all five pairs, because no shipped starter holds a mill
or a wheel in the first place. The pairs that put the question are two
long control decks with life out of the picture, which is P3's own
prescription: `--lives 400,400`, a Timetwister deck in seat A, e.g.
`decks/community/the_deck_weissman_1996_02.deck` against
`decks/variants/the_deck_playable.deck` (median 67 turns). Twenty-one
loadable decks hold a Timetwister and thirteen a Wheel of Fortune.
**Mind also that six of them default ON at Sorcerer and Wizard and a
seventh at the Wizard** (`counts_the_race` joined them on 2026-09-10), so
a sweep of some OTHER knob taken against a published number must pin them
off on both seats
(`--profile-a wizard:reads_gaze=off,reads_manlands=off,reads_pumps=off,`
`reinforces_blocks=off,reads_race=off,holds_tricks=off,counts_the_race=off`
and the same for `--profile-b`) or it is measuring several changes; that
is how the null was proved for both passes — the `pays_sacrifices` sweep
of the manual, Dracur (Spells of the Ancients) vs Big Green at seed 11,
1,000 games an arm, run on the tree before the first two landed and on
the tree after with both pinned off, is **identical game for game in all
6,000 games**, 24.9% null either way and the control 525-475 replayed to
the game; and run again on 2026-09-10 on HEAD's own files and on the
`reads_pumps` tree with all three pinned off, the two `games.csv` files
are byte for byte the same 6,000 games (22.6% null on both, which is
what the same pair reads under the day's other knobs).
`prices_offers` (2026-09-11) fires only where a "you may pay" question
is put to the swept seat AT A BEAT — an upkeep, a draw step or an end
step — with a MANA price in it and a permanent of that seat's own named
in it whose whole worth is the mana it makes. Two card lists, and a
control must hold neither on the swept side: a permanent whose own
printed trigger offers a mana price to untap it (**Mana Vault and
nothing else** in this pool is both that and a mana-only permanent — the
other twenty-three cards that print such an escape are creatures,
enchantments or lands, and are left to their authors' hints), and a card
that hands an upkeep mana rent to a permanent that only makes mana
(**Energy Flux**, whose {2} lands on every artifact, against the
seventeen mana-only permanents the pool holds — the Moxen, Black Lotus,
Sol Ring, Mana Crypt, the five batteries, Celestial Prism, Fellwar Stone,
Standing Stones). **Big Green vs White Knights holds neither, and holds
no `choose_yes_no` offer of ANY kind on either side**, so the knob's code
is never entered at all: it replays its own null game for game, 3,000 of
3,000 (and 10,000 of 10,000), in every arm of all ten runs of 2026-09-11.
The live pair is the one `b3d3f18` measured its own regression on —
`decks/1997/ancients/elementalist.deck`, four Mana Vault beside a Sol Ring
and two Moxen — and the whole reading is in `docs/ai-difficulty.md` §4.
**MIND THAT THE TWO HALVES WANT DIFFERENT PAIRS, and that they measured
opposite ways.** The RENT half needs an Energy Flux on the swept side and
artifacts to tax on the other: `decks/1997/originals/elementalist.deck`
(2 Energy Flux, 2 Mana Vault) against `decks/1997/ancients/seer.deck`
(3 Fellwar Stone, 3 Mightstone, 3 Mana Vault) is **+4.0 ±2.0**, the
clearest arm of the pass. The UNTAP half is a Mana Vault deck against
anything, and it is NOT one number: Elementalist gains (+0.9 ±1.4 over
10,000 games an arm), Vampire Lord and Shapeshifter and Seer are washes,
and **War Mage (Spells of the Ancients) loses, −2.6 ±1.8 against Big
Green and −1.4 against Centaur Shaman** — a four-Vault list with
twenty-two lands, four Gauntlets of Might and no creature that blocks, so
pick it when you want the reading's worst case. A deck with neither card
cannot move a game, which is why **no shipped starter measures anything
at all** (Big Green against the whole field: 0 of 4,000 different).
`develops_late` (2026-09-10) is a TIMING knob, so it fires on any deck
with a nonland card in hand, a mana sink, or a land drop worth holding —
which is every deck in this repository. **Its control is the forty-FACTORY
pair, not the forty-land one**: write two lists of `40 Mishra's Factory`
beside the run and pass them as `--control-deck-a` / `--control-deck-b`.
No nonland card ever reaches either hand, and Forge's `hasRelevantAbsOTB`
guard sees the Factory's own animation and plays the land in Main 1 every
time, so the knob has nothing to hold; the pair is 500-500 and
byte-identical to its own null in every arm of all eighteen sweeps of
2026-09-10, on both trees. Forty Forests against forty Mountains is NOT a
control for it — the land-drop half fires on that pair (860 of 1,000 end
differently on the land half alone), which is exactly the trap the block
knobs' own control note warns about one paragraph up, with the decks the
other way round. **Every preset ships this knob OFF** (the Lab refused the
rung — `docs/ai-difficulty.md` §4), so `--null off` is both the seat's own
value and the shipped pilot, and an `off` arm that does not replay the
null game for game is a bug in the measurement rather than a finding.
Mind the pool when you pick the live pair: what shows the knob is a deck
whose creatures make mana (Big Green's four Llanowar Elves) or whose
permanents want mana in combat (Mountain Artillery's Rod of Ruin, Icy
Manipulator and Granite Gargoyles), because those are the two readings the
hold collides with.
`tutors_for_the_turn` (2026-09-10) fires wherever a card ask offers cards
out of the SEAT'S OWN LIBRARY, which in this pool is a Demonic Tutor, an
Untamed Wilds, a Land Tax, a Transmute Artifact or an Aladdin's Lamp —
so its control must hold none of the five, and Big Green vs White Knights
does not (Big Green's Regrowth is a GRAVEYARD ask and goes through a
different reader). It is 525-475 byte-identical to its own null in every
arm of four runs at 1,000 games and two at 4,000. Mind the pool when you
pick the live pair: every deck in this repository that plays Demonic
Tutor plays exactly ONE (it is restricted), so the search resolves in
about one game in three and the ANSWER differs in about one in eight —
not enough for any single pair to move a win rate past its own interval.
The census in `docs/ai-difficulty.md` §4 is what the reading is read by.
**THREE OF THE NAMES ABOVE ARE NOT KNOBS AT ALL** — `w_hand`,
`defender_scale` and `ability_bonus` (all 2026-09-10). They are
EVALUATOR CONSTANTS a profile carries for the length of a run, every
preset ships the evaluator's own value (1.5, 0.0, 0.0) and no rung moves
any of them; they exist so that a constant can be MEASURED, which
otherwise takes two builds in two worktrees and can only ever compare
two absolute win rates. Put the candidate on seat A and the incumbent on
seat B and the question becomes one command on one seed set. Their
controls are their own, because they fire on different cards.
`defender_scale` fires only on a creature with DEFENDER — twenty-five
cards in this pool — and **not one of the five starters holds one**, so
the whole twenty-matchup starter gauntlet measures exactly 0 games
different and Big Green vs White Knights is a control for it several
times over; the decks that put the question are the 1997 enemies
(`decks/1997/originals/priestess.deck` fields ten defenders, `alt_a_kesh`
six, `fungus_master` six, `elementalist` four, `conjurer` four). A
MIRROR is the sharpest instrument it has — a symmetric change on one
seat against the same deck on the other — and the Priestess mirror ends
304 of 1,000 games differently. `ability_bonus` fires on any creature
with an activated or a mana ability, 144 of the pool's 387, so three of
the five starters see it and its control has to be **White Knights vs
Blue Skies** — the one starter pair where neither deck holds one
(273-727 byte-identical to its own null in every arm of twelve runs).
`checks_before_casting` (the same day) fires wherever the OPPONENT's
battlefield shows an activated ability they can pay for that would kill
the creature about to be cast, so its control must hold no repeatable
creature-answer on either side — Big Green vs White Knights holds none,
where Conjurer (4 Prodigal Sorcerer, 4 Rod of Ruin) and Mountain
Artillery (2 Rod of Ruin, 2 Orcish Artillery) are the live pairs.
`minds_the_vise` (2026-09-10) fires on two printed shapes on the side of
the table OPPOSITE the seat being swept: a permanent whose upkeep trigger
counts a hand (**the pool holds exactly three — Black Vise, The Rack and
Storm World**, and a census test says so) and a permanent whose static
sets `cur_cant_attack` on a creature of ours (six cards in the pool —
Moat, Island Sanctuary, Arboria, Demonic Torment, Akron Legionnaire and
the Evil Eye of Orms-by-Gore, the last two of which ground their OWN
controller's board and can never be the prison this reads; of the four
that can, only Moat and Island Sanctuary are in a deck at all). Its
control must hold none of them on either side, and **Big Green vs White Knights** holds none — no
Vise, no Rack, no Storm World, no Moat, and no static that grounds
anything (White Knights' Crusade IS a static, which is why the prison
half is asked of ONE named permanent and answers 0 with nothing
grounded). It is 533-467, byte-identical to its own null in every arm of
five runs. And the whole starter meta is a control several times over:
Big Green against the other four at 1 000 games a matchup is 0 of 4 000
games different, which is the no-harm matrix and the control in one. **AND MIND THE POOL BEFORE YOU PICK THE LIVE PAIR,
because every deck `docs/forge/casting.md` P4 names for its own
measurement is unplayable**: `the_deck_weissman_1995_05` (Chaos Orb),
`sligh_geeba_1996` (9 proxies), `necro_montesanti_1996` (Necropotence —
Juzám Djinn was the second name when this was written and ships now,
`cards/sets/arn/juzam_djinn.gd`, so the list is down to one) and
`ptcs_justice` (12, re-counted 2026-09-11). Thirty-one decks in `decks/`
hold a Black Vise and **twelve of them load** (eleven when this was
written); the two that field a PLAYSET are
`decks/community/sargent_2009_astral_visionary.deck` and
`decks/1997/coyote_tex/swamp_thing.deck`, and those are the pairs the
squeeze was measured on. **The Rack has two decks in the whole pool and
NEITHER loads** (`wc1995_blumke`, 9 proxies; `winds_of_chains_justice`,
3), so the Rack half — the slope the note has backwards — is pinned by
`tests/ai/` and cannot be measured here at all. Seven decks hold a Moat
and **three load**, all of them The Deck
(`the_deck_weissman_1994_95_winter`, `_1996_02`, `_1996_summer`), so the
prison half wants a ground creature deck in seat A against one of those.
`runs_loops` (the same day) fires on three shapes: a fixed-count wheel
(`EffectIntent.wheels` — Wheel of Fortune and Timetwister; Winds of
Change is a reroll and is not read), an extra-turn spell (Time Walk; Time
Vault is an activated ability and goes nowhere near this seam), and a
spell that returns a card from our own graveyard — **so its control must
hold no Regrowth, and Big Green's one Regrowth disqualifies the usual
pair.** **White Knights vs Mountain Artillery** holds none of the three
and is the control every sweep of it used, byte-identical to its own null
(469-531) in every arm of five runs. Mind the pool twice over here:
`looping_dolan_1996` and `churning_dolan_1996`, the two decks
`docs/forge/casting.md` P5 names for its own measurement, **both hold a
Zuran Orb and cannot be played**. Twenty-nine decks in `decks/` hold Time
Walk, Regrowth and Timetwister together and **nine of them load** —
`the_deck_weissman_1996_02`, `_1994_95_winter`, `_1994_fall`,
`_1996_summer`, `noobcon2016_berlin`, both `arzakon.deck`s and both
`kiska_ra.deck`s — and every one of them holds exactly ONE of each,
because all three are restricted. So the three-card loop itself is rare
by construction and the win rate is not the instrument for it on its own;
what the knob moves game to game is the three readings underneath it, and
the PAIRED count is what reads them. And note what `games.csv` does NOT
carry: it has pair, decks, value, arm, game, seed, on-the-play, won,
turns, stalled, drawn and a fingerprint, and nothing about which card was
cast when — so "the median turn at which the loop first runs", which both
`docs/AI-next-wave.md` and casting P5 ask for, cannot be read from a
sweep as the Lab stands.
*(2026-12-15: it can now. With `--cards`, `cards.csv` gives each arm the median turn every card is first cast (`first_turn_median`), and each game's `a_played` cell in `games.csv` holds that game's own first turns — the turn the last of the three pieces was first cast is a line of script away.)*
**ITS FOOTPRINT GREW ON 2026-09-10**, when the knob took THE FINISHER
(`docs/ai-difficulty.md` §1, the Angel): it now also fires where a
permanent on EITHER side declares an upkeep appetite the creature about
to be cast would satisfy (The Abyss is the pool's one such card), and
and, behind the FIELD `holds_the_closer`, where a CREATURE is cast from
a hand holding a COUNTERSPELL while the opponent's board could still
out-run it. So a control for either must hold no feeder and no
counterspell — Big Green vs White Knights holds neither, and is
1099-901 byte-identical to its own null in both arms of four runs at
2,000 games, on the tree with the finisher and on the tree without it.
The live pair for both is `decks/variants/the_deck_serra.deck` vs White
Knights: The Deck's own list plays three copies of the feeder and two of
the closer. **It is the ONLY one that can be, and that is why the file
ships** (settled 2026-09-11, and its header carries the numbers): every
other playable deck in `decks/` holds the feeder with no creature
(`the_deck_playable`) or creatures with no feeder, the two lists holding
The Abyss in a SIDEBOARD never see it in a free-play run, and the seven
that hold it maindeck name a card the pool does not implement. As a DECK
it buys nothing — 49.3% against the base list's 50.8% over 150 games
against each of the five starters, the win arriving 2.5 turns LATER and
two thirds of its wins by library-out against two fifths — so measure on
it and play `the_deck_playable.deck`, or, for an Angel that actually
closes, `decks/community/the_deck_weissman_1994_95_winter.deck` (48.8%,
the win at turn 29.3, 97% of them by damage).
**`holds_the_closer` (2026-09-10) IS NOT A DIFFICULTY KNOB**: every
preset ships it OFF — the Lab refused the rung (`docs/ai-difficulty.md`
§4: −0.4 ±2.9 on that pair, 6 games flipped to a win against 14 away,
and about fifty games of four thousand taken off Blue Skies across the
starter matrix) — so `--null off` is both the seat's own value and the
shipped pilot, and an `off` arm that does not replay the null game for
game is a bug in the measurement rather than a finding. Mind the pool
when you pick a live pair for it: what shows the knob is a deck that
holds a COUNTERSPELL beside a creature worth more than anything on its
own table, which in `decks/` is Blue Skies and The Deck's own lists and
nothing else.
`levels_boards` (2026-09-07) GREW on 2026-09-10 to cover the LAND SWEEP —
a sweeper whose every kill is a land — so its control must hold no
Balance AND no Armageddon, Flashfires, Tsunami or Acid Rain. Big Green vs
Mountain Artillery holds none of them in the MAIN deck, which is what a
free-play sweep plays: Mountain Artillery's three Flashfires are
sideboard cards and `--sideboard` is off unless you ask for it. It is
549-451 byte-identical to its own null in every arm of eight runs at
1,000 games and 2177-1823 in all seven at 4,000. Every other switch keeps its meaning: `--games`
is per arm and per pair, the seeds are the ones a plain `--deck-a`/
`--deck-b` run deals (the null arm is `--profile-a wizard:KNOB=null
--profile-b wizard:KNOB=null`, game for game), and `--gauntlet` sweeps
every matchup. The run above is 3 arms x 2 pairs x
1000 games, and its report is:

```
Dracur (Spells of the Ancients) vs Big Green: Dracur (Spells of the Ancients)'s win rate with pays_sacrifices at each value on seat A, off on seat B
  value           games  win rate                     delta vs null
  null (off)       1000   24.6%  CI [22.0%..27.4%]        --
  on               1000   27.0%  CI [24.3%..29.8%]      +2.4 +-3.8
  off              1000   24.6%  CI [22.0%..27.4%]      +0.0 +-3.8

control Big Green vs White Knights: the knob cannot fire here, so every arm must replay the null game for game
  value           games  record     verdict
  null (off)       1000  527-473    the baseline
  on               1000  527-473    PASS  byte-identical to the null, 1000 of 1000 games
  off              1000  527-473    PASS  byte-identical to the null, 1000 of 1000 games

control: PASS -- every arm replays the null game for game; the deltas above are the knob's own.
```

— which is the ROADMAP's own table for `pays_sacrifices` (25.3% / 27.2%
on 2,000 games), read by one command. Mind the deck: there are three
Dracurs under `decks/1997/` and only the Ancients list carries the
sacrifice cards; the originals' reads 10.4% / 10.8% here, and the report
names which one it played by the deck's own title.

The control is read from the games, never assumed: every game is
fingerprinted with the md5 of the engine's own log (`MtgGame.log_lines`,
which under a seed is the whole game, move for move), and a control arm
PASSES only when every one of its games carries the fingerprint of the
null arm's game with the same seed. A FAIL names the first game that
moved and what moved (`game 0 (seed 4242): the game log, a_won false vs
true, turns 12 vs 13`) and the run ends with **exit 4** — the report is
still written, because a moved control is itself a finding (the knob
fired where it cannot, or something in the run is not seeded), but the
deltas above it are not a measurement and a script must not read them as
one. The delta's interval is the two Wilson half-widths in quadrature, so
at 1,000 games per arm a delta under 4.4 points is invisible, and the
reading block at the foot of the report says how many games a `+-3` or
`+-1` delta would need.

`w_hand` (2026-09-10) is the first number here that is not a difficulty
knob at all: `Evaluator.W_HAND`, the weight `position_score` puts on a
card-in-hand lead, exposed on `AiProfile` precisely so the Lab can put
it on a seat. It cannot have a proper control pair — every game is
scored — but it very nearly does: raising it from 1.5 to 2.5 changes 12
games of 2 000 on Big Green vs Mountain Artillery, so the run reports a
control FAIL at 2.0 and 2.5 and a PASS at 1.5, and the PASS at the
shipped value is the determinism check that matters. Read the FAIL lines'
counts, not just the verdict, when the swept number is one every game
touches.

The rules and AI campaign of 2026-12-09 added six switches and five
numbers; the pairs they were measured on say what each can fire on.
`blocks_several` needs a body that may block more than one attacker
(Troll Shaman's four Two-Headed Giants of Foriys, or Wall of Glare,
Foriysian Brigade, Mounted Archers with `--packs 8,9,10`); Big Green vs
White Knights holds none and replays its null; so does `reads_several_blocks` (2026-12-10), which moves only where one side holds such a body and the other attacks into it (Goblin Warlord into the multi-blocker pack deck). `counts_own_x_burn` moves
only a deck whose own list's X burn outnumbers its other creature answers
(Crag Hydra; Mountain Artillery does not lift) and is inert where
`holds_x_burn` is 0, so sweep it with `--profile-a sorcerer` or the
Wizard. `prices_threats` needs a counter deck in seat A (Blue Skies,
Astral Visionary) and does nothing at the Apprentice. `casts_keyword_tricks`
needs a keyword pump or an untap instant in hand (Sea Drake's Jumps,
Elementalist's Twiddles). `wakes_idle_cards` and `weighs_sliver_lords`
fire only on Pack 8–10 cards, so they want `--packs 8,9,10` and a control
pair without them. All six used Big Green vs White Knights (or the plain
pack decks) as the control, and every arm replayed. `gang_limit`,
`gang_pool`, `life_by_creatures`, `empty_board_penalty` and
`mana_by_color` are like `w_hand`: every combat with two or more possible
blockers, or every Sorcerer and Wizard combat, can move, so the control
pair is not a true null — read its counts (Blue Skies vs Mountain
Artillery: 6 of 300 games moved at `gang_limit=2`, 22 to 56 of 300 at the
life and empty-board weights; `mana_by_color` replayed, since neither
deck holds a mana creature), not just its verdict.

The AI campaign of 2026-12-10 added eight switches, each measured on decks
that hold its cards. `answers_dooms` fires only under the modern answer of
`delayed_effects_at_once` (the Lab's default rules) or, through its 1997
shield, under `--rules fifth`, and only for a seat that responds (not the
Apprentice) with a regenerator facing a gaze or an end-step doom — the
1997 Troll Shaman or Witch against Forest Dragon, Enchantress or Centaur
Shaman. `fends_combat_damage`, `blocks_with_companions`,
`splits_prevention` and `weighs_gifts` need Fend Off (or Warning), Okk,
Serra's Hymn or Donate in seat A's deck, so `--packs 10` (with 2 and 3
when the deck holds their cards); `holds_empty_discards` needs Hymn to
Tourach and an Apprentice or Magician seat, since the Sorcerer and the
Wizard already hold it (`counts_cards`). `untaps_lands_for_mana` needs a
free land untapper (Ley Druid in the 1997 Druid; Juniper Order Druid with
`--packs 3`; Argothian Elder with `--packs 10`) or an "untap up to N lands"
card (Snap, Peregrine Drake); `times_sorcery_pumps` needs Angelic Blessing,
Cloak of Feathers or Wind Sail (`--packs 6`) or Fit of Rage (`--packs 8`).
Big Green vs White Knights, or Control Vanilla White vs Control Vanilla
Green with the packs on, holds none of them and replayed its null in every
arm.

The AI campaign of 2026-12-11 added seventeen. `banks_mana` needs a mana
battery and `activates_north_star` North Star in seat A's deck (Battery
Red, Star Green), `banks_storage` a storage land (`--packs 2`); `counts_stored_mana` (the
follow-up round's third pass, 2026-12-15) a charged battery beside a
spell its lands would pay — instants above all, as in Battery Black: a
deck whose only instant costs one mana (Battery Red) changes nothing;
`counts_their_mana` (the fourth pass) soft counters in seat A (Power
Sink, Force Spike) against batteries and storage lands in seat B (a
gauntlet of such decks; `--packs 2` for a storage land).
`shields_heads` needs Rock Hydra, and under `--rules fifth` fires only with
`--rule shields_before_damage_effects=on`; `commands_last_answer` Word of
Command (`--packs 1`) and fires only at a lethal moment, a few games in
hundreds; `pumps_before_spells` and `breaths_in_crack_back` a self-pumping
body beside a spell (Carrion Ants and Blood Lust), and the second also
reads THEIR pumpers, so a breather deck in seat B moves it.
`prices_extra_turns` needs Time Walk or Time Warp (`--packs 9`);
`spends_their_mana` a pumper or a Pestilence in seat B;
`reads_shown_answers` and `holds_for_shown_answers` an opponent that casts
an instant creature answer (Big Green casts none, so it is a control).
`hushes_combat_damage`, `reads_negators`, `holds_negators`,
`wakes_urza_engines`, `wakes_tempest_cards`, `feeds_extruders`,
`reads_formations` and `reads_their_formations` fire only on Pack 8–10
cards: `--packs 8,9,10`, with Control Vanilla White vs Control Vanilla
Green as the control. `turn_search_nodes` is like `w_hand`: any main phase
with two casts on offer can move, so read the control's counts; a 40
Forest v 40 Island pair holds nothing to cast and replayed its null.

A sweep writes `report.txt`, `sweep.json` (everything, including the
control verdict and each arm's profiles), `sweep.csv` (one row per arm
and pair) and `games.csv` (every game's seat, result, turns and
fingerprint, which is what the verdict was read from and what a later run
can be diffed against). It never touches the Elo ledger: a candidate
pilot is not the shipped one, and its games are not rating games.
With `--cards` it also writes `cards.csv`, each arm's table for both decks of every pair, and each row of `games.csv` ends in six more cells (2026-12-15).

**AND `games.csv` IS HOW AN ENGINE CHANGE IS MEASURED, which has no knob
and therefore no arm to switch off** (2026-09-11, the planner's
tie-break). Run the SAME sweep command on the tree before and on the tree
after — any knob will do, the arms are only there to deal the seeds — and
diff the two `games.csv` files row by row on `(pair, value, arm, game,
seed)`: the fingerprint column says how many games ended differently and
the `a_won` column how many flipped each way, which is the paired count a
win rate on its own cannot give. The CONTROL pair is then doing double
duty and is worth choosing for it: a pair the change cannot reach must
come out 0 of N different BETWEEN THE TREES as well as inside each one,
and that is the nearest thing a knobless change has to a null.

### Why `--mulligan` defaulted off until 2026-10-28, and what it cost

**It defaults ON since 2026-10-28** (the owner's ruling; see the defaults
above). What follows is the record of why it started off and what leaving
it off was measured to cost.

Until 2026-09-01 the Lab never mulliganed. `MtgGame.start()` is exactly
`deal_opening_hands()` followed by `start_duel()` — the two openings were
never actually different — but the duel screen runs `OpeningHand` BETWEEN
them, and that is where the Shandalar mulligan is offered. So every Lab
result was measured on unfiltered opening hands while every real duel
filtered the unkeepable ones out.

It is now wired (the AI branch of `OpeningHand.run`, in the same order:
first player first, twice round). It defaults **off** because turning it on
changes every opening hand and therefore invalidates the recorded baseline
wholesale.

Measured, 200 games per pair over the five shipped decks, seed 77 (2000
games each way):

| Deck | mulligan off | on | delta |
|---|---|---|---|
| Blue Skies | 73.5% | 73.8% | +0.3 |
| White Knights | 55.6% | 55.5% | −0.1 |
| Black-Red Raiders | 47.0% | 47.4% | +0.4 |
| Big Green | 45.9% | 45.4% | −0.5 |
| Mountain Artillery | 28.0% | 28.0% | ±0.0 |

No single matchup moved by more than 1.5 points; average game length went
from 17.34 to 17.37 turns. All of that is inside the interval, and the
arithmetic says why: the Shandalar mulligan is a narrow filter — **no land
at all, or nothing but land**, not the modern keep-or-mull decision — and a
40-card deck with 17 lands throws such a hand about 1.4% of the time. So the
answer to "how much has the Lab been lying to us" is: for decks with a sane
mana base, not measurably. It would matter more for a deck with a bad one,
which is the case worth re-measuring if the default ever flips.

**Since 2026-09-08 the rule is the Paris mulligan** (the owner's ruling,
`docs/duel-todo.md` §1.5): any hand may go back, one card fewer each
time, and the pilot judges by `AiMulligan` — no mana, all land, a mana
count outside the keep range for the hand's size, or mana that casts
none of the spells. That is a wider filter than the 1997 one, so the
table above is the old rule's; the default stayed **off** for the same
reason as before (the baseline) until 2026-10-28, and the judgement itself is measured in
`docs/ROADMAP.md`, "THE OPENING HAND (2026-09-08)": `--sweep
mulligans=on --mulligan on`, with two all-land decks as the control —
both rules throw an all-land hand back down to the same floor, so the
control replays the null byte for byte.

**And since 2026-09-10 the band's floor counts MANA, not lands** — the
lands plus every card in hand that costs `{0}` and prints a mana ability
(five Moxen, Black Lotus, Mana Crypt in this pool). It matters to the
Lab's numbers only for a deck that owns one of those seven: the five
shipped decks own none and throw back exactly the share of their sevens
they always did (16.6 / 11.6 / 9.8 / 13.7 / 14.3%, 4 000 hands each,
unchanged to the tenth), while The Deck's lists roughly halve theirs
(20.2 → 8.3%, 22.6 → 9.8%, 36.2 → 16.6%), nineteen 1997 enemy decks do
the same (Dracur 33.6 → 22.2%, Prismat 30.5 → 17.9%) — 69 of the 217
loadable decks hold one of the seven cards — and `twist_of_fire_merritt_1993`
— forty cards, no land at all, twenty-one Black Lotuses — stops
mulliganing to the four-card floor in every game of every run
(100 → 3.1%). **So a recorded baseline that involved `--mulligan on` and
a Power deck is not comparable across that date**; one with `--mulligan
off`, or with none of those seven cards in either list, is.

Deck paths are tried as given, then under `decks/`. **A deck argument is a
PATH, not a deck's name** — `--deck-a decks/big_green.deck`, never
`--deck-a "Big Green"` — and getting that wrong is the single most common
mistake this tool sees, so a path that matches no file is refused with the
deck files it looked most like (matched on the file name, with spaces,
dashes, underscores and case all treated alike, and reaching into the
subfolders), plus what to type instead and what a FOLDER does:

```
deck_lab: deck file not found: 'Big Green'
  looked for: Big Green, decks/Big Green, res://decks/Big Green
  did you mean:
      decks/big_green.deck
  deck arguments are PATHS to a deck file, not deck names:
      --deck-a decks/big_green.deck      yes
      --deck-a "Big Green"               no
  `ls decks/` lists the 5 decks in the folder itself; 312 more are in
  its subfolders, reached with --group (see --help).
```

## What a run produces

Printed to stdout AND written to `--out`:

- **report.txt** — per-matchup: win rate with **Wilson 95% CI**, the raw
  win-loss record, stalled-game count, on-the-play vs on-the-draw split,
  average and median game length. Then, since 2026-09-05, the **reading**
  of those rows: a matrix run's **standings** (every deck's record across
  the whole round robin, best first), a gauntlet run's **aggregate** for
  the deck under test, and a closing paragraph that says how wide the
  interval is at this sample size, how many matchups are DECIDED (their
  interval clear of 50%) and how many are still even. That paragraph
  exists because a percentage gets quoted and an interval gets skipped:
  `44.0%` over 200 games has three times been read as "worse deck" when
  50% sat inside `[37.3%, 50.9%]` all along.
- **results.json** — everything machine-readable, for scripts.
- **matchups.csv** — one row per matchup, for spreadsheets.
  Deck titles containing commas, quotes or line breaks are CSV-quoted,
  preserving the exact title rather than replacing its punctuation.
- **standings.csv** and **top.txt** — tournament mode only: every field
  deck ranked (`rank,deck,file,games,wins,losses,stalled,winrate,ci_low,
  ci_high,avg_turns,median_turns`), and the best `--top N` as a deck
  list `--field` reads back.
- **winrates.svg** — win-rate bars with CI whiskers and a 50% reference
  line (opens in any browser; no plotting software involved anywhere).
- **turns.svg** — game-length histograms per matchup on a shared axis.
- **run.json** — the run about itself, written first with `exit: null`
  and last with the exit (below).
- **records/** — with `--record`, one engine log per admitted game; with
  `--bundle`, a report bundle (`.zip`) beside each (2026-12-18).
- **DIR/*.jsonl** — with `--export-decisions DIR`, one file of decision
  records a game (2026-12-11).
- **cards.csv** — with `--cards` (2026-12-15), in every mode: per card, the
  deck's win rate in the games where it was in the opening hand, seen at
  all, never seen and played, and the turn it was first played. The report
  carries the same table for the deck under test; a sweep's `games.csv`
  gains six cells a game.
- **checkpoint.jsonl** — only while the run is running, or after it was
  killed: one line per game that landed, for `--resume` (below).

`results.json`, `matchups.csv` and the SVGs are read by other tooling and
their shape does not move; `--cards` adds nothing to them, and a sweep's
`games.csv` keeps its thirteen columns first; the reading paragraphs above
are report.txt and stdout only. A `--sweep` writes its own set instead — `report.txt`,
`sweep.json`, `sweep.csv`, `games.csv`, and `run.json` too — described under
[the sweep](#the-sweep--one-knob-three-pairs-one-run-2026-09-06).

### The records, and run.json (2026-09-27)

Two things a program reads after a run that a person did not need
written down, because a person was watching.

**The records.** A report says a deck lost 14 of 20; it does not say
how. `--record losses` keeps the engine's own log of each of those
fourteen games under `OUT/records/`, one file a game, named so a folder
listing is already an index — `pair0_seed17_a_lost.log` — with a `#`
header that repeats the deck names, the pair and seed, who was on the
play, the outcome, the turns and the count of lines that follow. The
log itself is what `game.log_lines` held: every draw, cast, attack and
block, turn by turn. `stalls` keeps the games that hit the turn limit
(the ones worth a look when an AI knob is suspected of stalling),
`all` keeps every game. The cap (`--record-max`, 50) is there because
the switch is easy to leave on a thousand-game run and a game's log is
about a megabyte; it is counted on disk, so with `--procs` the workers
overshoot it by at most a slice each. The file name's seed replays that
one game: `--seed S --games 1` on the same two decks, same settings.

#### The games that hit engine errors (2026-12-20)

`--record errors` keeps the log of every game whose play raised an
engine error — a `SCRIPT ERROR`, a `push_error`, a failed assertion, an
error of the engine's own C++ (warnings are not errors), exactly what a
report bundle's error watch counts — **during the run itself**, on
whichever pool thread or `--procs` worker played it, however the game
ended:

    DeckLab/deck_lab.sh --deck-a my_brew.deck --gauntlet decks/ --games 500 --record errors --no-elo

Such a log's header adds two lines before `# lines:` — `# errors: N`
and `# first_error: ` the first one, quoted on one line (the message, then
`(file:line in function)`); every other log's header is what it always
was. `results.json`'s `records` gains `errors{games, which}`: `games`
counts the games (matches, with `--best-of`) that raised one, `which`
lists the first 100 in the run's order, each `{pair, seed, deck_a, deck_b,
count, first}` (`first`: up to five errors quoted) with `arm` in a sweep
and `duels` (which duels of the match) in a match. The report names them,
the first ten a line each:

    engine errors (--record errors): 2 of 500 games raised one while they were played; their logs are in records/:
      pair 3, seed 1210 (My Brew vs Blue Skies): 1 error — the first: Cannot call method 'get' on a null value. (res://cards/...)
      pair 7, seed 1398 (My Brew vs White Knights): 2 errors — the first: ...

and says `none of the 500 games raised one.` when none did. With
`--bundle`, each such game's bundle says whether the error came back when
it was played again: `bundle.json`'s `errors.run` holds the run's count and
first error, `checked.errors_came_back` the answer, and `what` the sentence.

**How an error finds its game.** Godot's `Logger` hears every error of the
process, on the thread that raised it (measured: a `push_error`, a
`SCRIPT ERROR`, a failed `assert` and a C++ error raised in four pool
threads each arrived with that thread's `OS.get_thread_caller_id()`). So
while the games play, one `Logger` (`LabBundle.GameErrors`) is on, and each
game holds a slot keyed by its thread from before it is set up to the end
of its play: an error is counted to the slot open on the thread that raised
it, under one mutex, and to no other game; an error on a thread playing no
game is no game's. A worker process watches its own games and sends their
errors home with their records, which the checkpoint and `--resume` keep
too. **The cap:** a game keeps its count and its first five errors, each
one line of at most 300 characters; a thread holds at most four slots (a
game cut short before it closed its slot gives way, oldest first);
`results.json` lists 100 games and counts them all. **Off, nothing is
built:** every other filter, and a run without `--record`, has no `Logger`,
no slot, no new header line, key or report line — a seeded run is byte for
byte what it was (proved on `--matrix decks/ --games 6 --seed 4242` under
both rule sets).

**run.json.** Written LAST, into `--out`, at every exit that made the
folder — 0, 1, and the sweep's 4 — so a program that finds the folder
finds the run's own account of itself first: `tool`, `version` and the
checkout's `git` commit (empty in a release; a linked worktree's `.git` file is followed since 2026-12-15), the `argv` as typed,
`mode`, `seed`, `packs` and `packs_on` (the packs the card registry held, what the games were played with; 2026-12-16), `out`, `started` (UTC) and
`elapsed_seconds`, `exit`, the `files` written, a sweep's
`control_pass`, `sources` (the digest of the scripts the run compiled
before its first game) and, only when one of them changed while it
played, `sources_changed` (2026-12-16, see below), `turn_search` when a pilot searched its main phase (`{searched, cut, blown}`: the decisions the turn search searched, the searches its work cap cut off, and any its emergency clock stopped — robustness campaign 2026-12-16; the report says the same in a line `the turn search: N decisions searched, M searches cut off by its work cap.`), and **`next`** — `{why, argv}`, the line that would
settle what this run left open, or `null` when nothing is: a duel or
gauntlet whose matchups still straddle 50% gets four times the games
at `OUT_more`, unrated; a tournament gets its `top.txt` as the field at
five times the games at `OUT_top` against the same gauntlet; a sweep
whose candidate deltas are not clear gets four times the games; a
sweep whose control moved gets `null`, because more of the same would
not settle it. The argv is this run's own with the changing flags
stripped and re-added, so `--packs`, `--profile-a`, `--rules`, `--seed`
ride along unchanged. The AutoDeck CLI writes its own `run.json` with
the same keys and the Lab line as `next.argv`. A loop that runs
`next.argv` until `null` has run the study; cap the loop anyway.

### The resume (2026-09-27)

A thousand-deck tournament is three hours; a machine that goes down in
the third hour used to lose them all, and the only answer was to start
again. Now a run writes `run.json` **first**, with `exit: null`, before
a game is played — so a killed run still names the line that started
it — and appends one JSON line to `OUT/checkpoint.jsonl` as each game
lands: `{arm, pair, seed, record, run}`, from the thread that played it or
from the parent as a `--procs` slice comes back, under a lock and
flushed, so a kill leaves whole lines and at most one torn one. A run
that finishes removes the checkpoint; a run that did not leaves it
beside a `run.json` whose `exit` is null, and that is what an
interrupted run looks like. `run` is the run's own id (`run.json`'s
`run_id`, kept across resumes) and a fresh run truncates any checkpoint
it finds (2026-10-03): a resume used to fold an EARLIER interrupted
run's games, left in the same `--out`, into the new run's figures.

    DeckLab/deck_lab.sh --resume OUT

is the whole command. The switches come back from `run.json` (its
`argv`), the games the checkpoint holds are taken as played — a task is
named by its arm (none outside a sweep), pair and seed, which is unique
across a run — the rest are played, and the report is written exactly
as the unbroken run would have written it: same `results.json`, same
`report.txt`, and a `run.json` with `exit: 0`, the **original** `argv`,
and `resumed {from, reused, played}`. It says `resuming OUT: 640 of
1,000 games already played, 360 to go` on the way in. Anything typed
beside `--resume` is refused rather than merged into the line — the
line is in the folder, and a second opinion on it would be a second
run; a folder without `run.json`, one another tool wrote, or a run that
finished are refused too (`kind: "resume"`), because a finished run has
nothing to resume and running its line again is `deck_lab.sh` with that
line. A run that ended `exit: 1` with its checkpoint still holding games
of its own is not finished (robustness campaign 2026-12-16): it played,
and its report, the Elo ledger or a decision record could not be written
(a full disk, a locked file) or a worker stopped. `--resume` finishes it
as it finishes an interrupted run — the kept games are taken as played, a
game whose decision record was not written is played again, and every
file is written anew. Every mode resumes, the tournament included: its field × gauntlet
is one flat game list, so nothing depends on a result that is not there
yet.

### The sources a run plays, and the games in play (2026-12-16)

**Every script is compiled before the first game.** The engine and the
cards reach some scripts with a plain `load()` inside a function — the
multi-block reading, the card sets' shared `_*.gd` helpers — and those
used to be compiled in the middle of a run, on whichever worker thread
needed one first, from the file as it was on disk at that moment. A
32-game gauntlet of the shipped decks compiled six of them that way. The
one crash the Lab ever had came in a run whose sources were being edited,
and a script compiled late from an edited file trusts what the edited
files say next to scripts compiled from what they said before: an edited
return type was enough for signal 11 in a probe. Now every script that a
script the process has compiled under `engine/` or `cards/` names in a
`load("res://...")` — and in turn every one those name — is compiled on
the main thread before the first game (`DeckLab/lab_sources.gd`), so a
run plays the sources as they were when it started, whatever is saved
while it plays. Read from the scripts themselves, so a late load written
tomorrow is covered without a list to keep, and only what the loaded
scripts name: compiling all of `engine/` and every set's helpers measured
2.9 s a run, this 0.2 s.

**A run says when its sources changed under it.** The files the process
compiled are stamped at the start (their MD5) and checked after the last
game. When one changed, stderr says so, the report ends with a `NOTE:`
line naming the files, and `run.json` gains `sources_changed` (paths from
the project root). Every `run.json` carries `sources`, the digest of
that stamp. The games are still the start's sources, so the exit code
does not change — but the files on disk are no longer what played.

With `--procs`, a worker process compiles the files as they are when it
starts, so it is handed the parent's stamp and refuses to play when a
file differs (it writes nothing and exits 1). A dead worker's slice is
not given to a fresh worker once the sources have changed: the run stops
with the abandon line and the files named, and `--resume OUT` finishes
it.

**A resume names the games that were in play.** A crash in the thread
pool takes the whole process, and Godot's crash report names a function,
not a game. So a run of one process writes a line into its checkpoint as
each game *starts* (`{arm, pair, seed, start: true, run}`), next to the
one it writes as the game lands. `--resume OUT` reads the games that
started and never landed, prints each with its decks and pilots and the
line that plays it alone, and plays them again with the rest:

    deck_lab: the run stopped with 1 game in play; it is played again now. If the run crashed, this is the game to play alone:
      pair 0, seed 6: White Knights (wizard) on the play against Big Green (wizard)
        DeckLab/deck_lab.sh --deck-a decks/white_knights.deck --deck-b decks/big_green.deck --profile-a wizard --profile-b wizard --seed 6 --games 1 --procs 1 --jobs 1 --no-elo

The replay line seats the deck that was on the play as deck A, so its
game 0 is that game, and carries the run's duel settings (`--rules`,
`--rule`, `--lives`, `--ante`, `--names`, `--format`, `--mulligan`,
`--best-of`, `--sideboard`, `--packs`). `run.json`'s `resumed` keeps the
same list as `in_play` (`{arm, pair, seed, what, replay}`), and
`resumed.sources_changed` is `true` when the run is finished on other
sources than it started on (the digest differs): its kept games and the
ones played now are then not one experiment, and stderr says so. With
`--procs`, the parent's abandon line names the game the last heartbeat
was on the same way, with its replay line.

### The report bundle — a game somebody else can play again (2026-12-18)

A game log says what happened; it does not let anybody else see it
happen. `--bundle` writes, beside each log `--record` keeps, one `.zip`
that holds everything a person on another machine needs to play that one
game again:

    DeckLab/deck_lab.sh --deck-a my_brew.deck --gauntlet decks/ --games 500 --bundle --no-elo

keeps the stalled games (`--bundle` alone is `--record stalls`; with
`--record losses`, `all` or `errors` it bundles those) as
`OUT/records/pair2_seed1007_stalled.log` and
`OUT/records/pair2_seed1007_stalled.zip`:

| Member | What it holds |
|---|---|
| `bundle.json` | `format` (`shandalar-deck-lab-bundle`), `format_version` (1), `made`; `outcome` (`a_won`, `a_lost`, `drawn`, `stalled`, `in_play`), `stall` (`steps`: the stall guard ran out; `idle`: neither computer had anything to do) and `what`, the sentence that says it; `game` (`seed`, `pair`, `arm`, `duel`, `a_on_play`, `turns`, `log_lines`, `fingerprint`); `decks.a/b` (`name`, `file`, `from` — the deck's file name, never its folder — `cards`, `sideboard`); `pilots.a/b` (`spec`, e.g. `wizard:pays_sacrifices=off`, and `knobs`, every knob of the AI profile it built); `settings` (`rules`, `rule_overrides`, `forks` — every fork's value — `lives`, `ante`, `names`, `mulligan`, `best_of`, `sideboard`, `format`, `max_steps`); `made_by` (`version`, `git`, `godot`, `packs` — `id`, `name`, `file`, `version` and `content`, the SHA-256 of the checksums the pack's manifest holds for its card data — and `sources`, the MD5 of every script the run compiled); `stood`, where the game stood when it ended (`turn`, `step`, `active`, `priority`, each seat's `life`, `hand`, `library`, `graveyard` and `battlefield`, the `stack` top first, the log's `last_lines`); `errors` (the engine's errors while it was played again: `count`, `warnings`, the `first` five; and, in the bundle of a game `--record errors` kept, `run` — `count` and `first`, the errors the run's own play raised, from its log's header); `checked` (`replayed`, `same_log`, `same_outcome`, `difference` when they part, and `errors_came_back` when the run's play raised one); `replay` (`command`, `plain`, `plain_text`, `note`); `run_argv` (the run's line, a path reduced to its file name); `files` (the SHA-256 of every other member) |
| `deck_a.deck`, `deck_b.deck` | the two lists the game played, as the Deck Builder writes a deck (`# requires-pack:` lines, `name:`, `N Card`, `SB: N Card`), in the exact order of the game's library: consecutive copies are one line, so the list reads back as the same array and the same seed shuffles the same library |
| `game.log` | the `--record` file itself, header and all |
| `game.mpn` | the game's MPN record (MPN/0.2, `Mode` `deck-lab`, the headers a duel's recording carries): Past Games opens it. A game that did not end has no invented result: a `comment` says why and a `close` ends it. Its `Match` is the match's (the task's arm, pair and seed and its two decks), so every duel of one match, and every replay of it, shares it and Past Games groups them; `MatchStarted` is when that play of the match began, its first duel (2026-12-18). A record that reaches MPN's 100,000 events stops two short, so its comment and `close` fit and Past Games still opens it |
| `README.txt` | why the bundle was made, what is in it, the two ways to play it again, what made it |

**A zip, not a folder**: one file to attach to a report or send, and a
replay reads its members in memory — nothing is unpacked, so no name
inside can reach a path outside. An unzipped bundle (a folder holding
`bundle.json`) is read the same way: those fixed names inside it, nothing
else, and never through a link — a member that is a symbolic link,
wherever it points, or that is not a regular file (a FIFO, a device) is
refused by its name before any member is read (exit 2, `kind: "bundle"`;
2026-12-18), so nothing outside the folder is read or quoted.

**A switch of its own, not `--record`'s new default**: `--record` writes
`.log` files, its `written` counts them, and AGENTS.md, this manual and
the MCP server's `record` all promise that folder of logs; and a bundle
costs its game a second play. So `--record` is what it was, and `--bundle`
adds the bundles; `results.json`'s `records` gains `bundles` (their count)
only then, and a `--dry-run` plan says `"bundle": true`.

**Made after the games, each game played once more, alone.** The MPN
recorder registers itself in a static list (`Subgame.watchers`) that the
pool's threads must not share, and only a game played alone can be watched
for the engine's errors. So after the last game the run plays each
recorded game again from its task, on the main thread, watching it; that
second play is also the check — its log is compared with the run's, line
for line. A game that plays another way the second time keeps the run's
log, drops the record, and says so in `what` and `checked.difference`:
a seeded game that does not replay on the machine that played it is the
bug to report. A match's duel is played as that duel of its match (the
match stops there). A crash bundle is not played again (that play may be
the crash).

**A game in play when its run stopped.** A crash takes the process, and no
bundle can be written by a process that is gone. `--resume OUT` of a run
made with `--bundle` writes a bundle for each game that was in play
(`pairP_seedS_in_play.zip`: no log, `checked.replayed` false) before it
plays them again; so does a run whose slice no worker could finish, for the
game its last heartbeat was on. `--replay-bundle` plays such a game to the
end: a crash there is the crash again, and a game that ends says "NOT
REPRODUCED" with how it ended.

**The replay.**

    DeckLab/deck_lab.sh --replay-bundle OUT/records/pair2_seed1007_stalled.zip

reads the bundle within its limits (the zip's own list of files is walked
before a reader opens it — its size at most 64 MiB, at most 64 entries,
one list, no zip64, each known member once and within its own limit:
`bundle.json` 4 MiB, a deck 1 MiB, `game.log` 64 MiB, `game.mpn` 32 MiB,
`README.txt` 256 KiB), checks `bundle.json` field by field, puts the packs
through `--packs`' own reading (a pack this game does not have is a
refusal naming it), the settings through the Lab's own parser (an unknown
knob or rules fork is a refusal), the decks through the strict deck parse
(an unknown card is a refusal; a deck's refusal gives the line number and
what is wrong there, never the line's own text, since a bundle is
untrusted — a card this game does not have is still named), and then plays
the game from a task built from those — never a script, a path or a
command from the bundle. It
prints:

    Deck Lab replay: pair0_seed5_stalled.zip
      the game:   Big Green (wizard) on the play against White Knights (wizard), seed 5
      the bundle: The game did not end: the stall guard stopped it at End of Combat of turn 2, after 30 rounds of the computers' moves. 17 log lines.
      played now: The game did not end: the stall guard stopped it at End of Combat of turn 2, after 30 rounds of the computers' moves. 17 log lines.
      made on: the same version, scripts, card packs and rules as here
    REPRODUCED: the same result, and the same log line for line.

(that bundle is a test's, with the stall guard cut to 30). A bundle made
elsewhere lists what differs instead — another version, another commit,
another Godot, a pack whose card data differ, the scripts that are not the
same files, a rules fork that answers otherwise or is new, a member changed
after the bundle was made — and when the game goes another way, says where
the logs part and whether that was to be expected. Exit 0 the same game,
5 another way, 2 a bundle this Lab cannot play; `--out DIR` keeps the
replay's own `replay.json` (`reproduced`, `comparable`, `differences`,
`was`, `now`, `first_difference`), `game.log` and `game.mpn`.

The README in the bundle also gives the game as a plain line, the decks
under `BUNDLE_DIR` (the folder it was unzipped to): the deck on the play
as deck A, as `--resume`'s replay lines do; a match keeps its sides (which
deck sideboards first is part of the game) and plays from the seed before,
two matches, the second being this one.

## Two channels: the instrument and the human

**stdout is the instrument** — the report, byte for byte the text that
lands in `report.txt`, and nothing else. **stderr is the human** — the
banner, the progress bar, warnings, the "did you mean" behind an error —
and it is decorated only when **stderr is a terminal**. GDScript cannot
ask whether a stream is a tty, so `deck_lab.sh` asks (`[ -t 2 ]`) and
passes the answer (and the terminal's width) in the environment.

The consequence is the one that matters:

```
DeckLab/deck_lab.sh ... > run.log         # banner on screen, clean log
DeckLab/deck_lab.sh ... > run.log 2>&1    # no artwork at all, anywhere
```

so a log a script or a measuring agent parses never contains decoration
and nobody has to remember a flag. `--quiet` and `--no-banner` turn it off
deliberately, `DECK_LAB_NO_BANNER=1` turns the artwork off for good, and
`NO_COLOR` (the convention) drops colour while keeping the words.

A run longer than two seconds draws a **progress bar** with a rate and an
ETA, rewritten in place on a terminal and reduced to one heartbeat line a
minute when stderr is a log — because a tool that prints a header and then
nothing for forty minutes is indistinguishable from a hung one, and this
project has lost hours to exactly that ambiguity.

`--progress auto|bar|log|off` says which of those two shapes a run takes
rather than whether any of it survives, which is what `--quiet` and
`--no-banner` already say between them:

| | banner | progress |
|---|---|---|
| (nothing) | on a terminal | the bar on a terminal, a line a minute in a log |
| `--no-banner` | never | unchanged |
| `--progress off` | on a terminal | none |
| `--quiet` | never | none |
| `--progress bar` | on a terminal | the bar, even when stderr is a log |
| `--progress log` | on a terminal | the lines, even on a terminal |
| `--progress json` | on a terminal | one JSON line a second, for a program (2026-10-03) |

`bar` is for a terminal the shell could not see (Godot run directly rather
than through `deck_lab.sh`, a CI runner that renders ANSI, a pty wrapper);
`log` is for the run somebody wants a *record* of — the bar erases itself,
so a four-hour sweep watched on a terminal leaves nothing behind, while
these lines accumulate and the scrollback is the record. Nothing any of
them can be set to puts a byte on stdout.

**The ETA is the last thirty seconds, not the whole run** (2026-09-11).
The rate on the bar is measured over a sliding 30-second window of
finished games, with the engine boot — the seconds before any game
finishes — left out of it, and the ETA is simply the games left divided by
that rate, so the two numbers on the line always agree with each other.
The old estimate extrapolated the average since the clock started, and on
a fanned-out run its first answer was *twenty hours* for a run of
164 seconds, because at that moment the run had booted eight engines and
finished one game. It is also why a gauntlet whose second pair is four
times slower than its first now recovers: measured three quarters of the
way through, the window was 33% short where the overall average was 68%
short and falling further behind. The evidence — five recorded runs, every
candidate estimator's error at 10, 25, 50 and 75% through — is in
`docs/ROADMAP.md` under "A PROPER ETA"; `DeckLab/lab_eta.gd` holds the
arithmetic and says why it is not something cleverer.

The bar shows no rate and no ETA for the first few seconds of a run
(it needs three seconds of finished games before it will claim one), and
the report's own `(182 games/s)` is still the average over the whole run —
that number is a measurement of the machine, not a prediction.

**Exit codes**: 0 a finished run with every file written; 1 the run broke
(a worker thread stopped, a file could not be written); 2 the command line
was wrong (bad flag, missing or illegal deck, a `--sweep` knob or value the
profile cannot read); 3 no Godot binary (`deck_lab.sh`; set
`GODOT=/path/to/godot`); 4 a `--sweep` ran to the end and wrote its files,
but its control pair did not replay the null game for game — the report
names the first game that moved; 5 `--replay-bundle` played its game and
it went another way than the bundle's (2026-12-18). Whatever the code, a run that made its
`--out` folder leaves `run.json` there with the code in it.

**The refusal as data** (2026-09-27): every refusal *before a game* — every
2, and the two 1s a run can hit before it starts (`--out` names a file, the
folder cannot be made) — also prints ONE line of JSON on stdout, the
channel that on a refusal carries no report:

```
{"error":{"tool":"deck_lab","exit":2,"kind":"option",
  "message":"unknown option '--gmes' — did you mean --games?",
  "flag":"--gmes","suggestions":["--games"]}}
```

`kind` is the thing to branch on — `option` (a flag, a value, a `--sweep`
without its control), `deck` (not found, proxied, illegal for the
format; with `path`, `tried` and `suggestions`), `packs`, `pool` (a field
or matrix with nothing in it), `out`. `flag` is the flag the message
names, when it names one. The prose on stderr is unchanged; a program
reads the line, a person reads the prose. A refusal *during* a run — a
worker that stopped, a file that would not write — keeps its exit code and
its stderr and prints no envelope, because by then stdout is the report.
[AGENTS.md](../AGENTS.md) is the contract as a whole.

A rated run whose Elo ledger cannot be saved exits **1** too. Its matchup
reports are still written, with **Elo NOT SAVED** instead of apparent rating
updates. Experimental runs should continue to use `--no-elo` or a scratch
`--elo-file`; the failure case does not write to a fallback ledger.

## Methodology (why the numbers can be trusted)

- **Wilson intervals**, not naive ±: correct near 0/100% and at small n.
  Rule of thumb: 1,000 games ≈ ±3%, 10,000 games ≈ ±1% at even win rates.
- **Play/draw alternation**: game i has deck A on the play iff i is even,
  and the split is reported — first-player advantage is real and an
  aggregate would hide it.
- **Determinism**: every game seeds as `base_seed + matchup_offset +
  game_index` and each thread writes only its own result slot, so a run
  reproduces bit-for-bit regardless of `--jobs` or `--procs`. Worker
  transport preserves the full signed 64-bit seed, including values above
  JSON's exact-number range. Quote the seed when sharing results.
- **Stalls** (the AI driver bailing out — expected zero, and treated as a
  bug if seen) are counted separately, never attributed to either deck.
- **Pilot skill** is a variable, not noise: `wizard` vs `wizard` (default)
  compares DECKS with mistake-free pilots; weaker profiles inject seeded
  mistakes to model human-ish pilots (see engine/ai/ai_profile.gd).
- **Caveat that belongs in every writeup**: results measure decks *as
  piloted by this AI* (a one-ply heuristic — no search). AI strength
  upgrades (docs/ROADMAP.md M4) shift absolute numbers, and the
  2026-09-02 capabilities pass below did: Mountain Artillery, the deck
  whose cards the old AI could not use, moved most. Comparisons between
  decks under the same AI remain meaningful; comparisons across AI
  versions do not.

## Measuring one tree against another (2026-09-11)

Comparing two checkouts of the game is a different experiment from
comparing two decks, and the bullet above ("comparisons across AI
versions do not [remain meaningful]") is about the naive form of it. The
honest form has three arms and they answer three different questions.

1. **The product.** The same `--matrix` on both trees, same `--games`,
   same `--seed`, both seats at the same rung. This says how much the
   GAME moved. It cannot say the AI got better: the same pilot sits on
   both seats, so a capability that helps every deck equally cancels
   exactly and only one that helps a single archetype can show.
2. **The pilot, head to head.** ONE tree, the same deck on both seats
   (`--deck-a X --deck-b X`, so the deck cancels), the shipped preset on
   seat A and the same preset with every new knob overridden back to the
   older tree's value on seat B — `--profile-b
   "wizard:knob_a=off,knob_b=off,..."`, which `AiProfile.apply_overrides`
   reads as one comma-separated spec. Run the NULL arm too (both seats
   overridden): it carries the seat bias, and the answer is CANDIDATE
   minus NULL. This is the only arm that measures the AI.
3. **The residue.** The arm from (2) with BOTH seats overridden, run as a
   matrix against the older tree's matrix. What is left over is
   everything the overrides cannot reach — the engine, and any AI work
   that widened a knob the older tree already had. A residue near zero is
   the proof that the AI work is gated.

Two practical notes. `--no-elo` on every arm, or a rerun of the same seed
counts the same games into a deck's lifetime record twice. And check
first whether the Lab itself changed between the two trees (`md5sum` the
five files in `DeckLab/`): if it did not, the same Lab may run both and
there is no output format to reconcile; if it did, reconcile by
`matchups.csv` fields and never by report text.

## Performance

Games fan out over separate worker **processes** (`--procs`, eight by
default once a run is 32 games or more — 40 until 2026-12-16), each playing one contiguous
slice of the run's task list with Godot's WorkerThreadPool inside it
(`--jobs`). The slices are decided before any game is played — every
seed is computed by the parent — so a fanned-out run is the same games as
the in-process one, byte for byte in `matchups.csv`.

**A worker that dies is replaced, and a run is never replayed
in-process (2026-09-26).** A child writes its slice's records under a
working name and renames the file whole once it is closed; the parent
lands a slice only under that final name and reads it as it lands. A
child that goes without an answer — killed for memory, crashed on a game
— gets a fresh child for the same slice, three in all, while the others
play on; the slice file is still on disk, so the retried games are the
same games with the same seeds. A slice still missing after the third
child stops the run (exit 1) naming the unplayed games and the one the
last heartbeat was on, by pair and seed — the thing to play alone. And
a child whose PARENT is gone — Ctrl-C on the shell, `kill` on the pid —
stops before its next game and writes nothing (2026-09-26): the
parent's pid rides the slice file and every child looks for it every
two seconds, so a killed run no longer leaves eight engines playing
games nobody will read. The
first thousand-deck tournament (430,000 games, 3 h 21 m) is why: the
parent of that day took a child's file for its landing the instant the
file was *opened*, killed the last child mid-write, read an empty file,
threw all eight slices away and replayed every game in the thread pool,
where it crashed within the minute.

**MORE THREADS IS NOT FASTER, AND PAST FOUR IT IS MUCH SLOWER.** Measured
on an idle 22-core machine, the same 60-game duel:

| `--jobs` | 1 | 2 | 3 | **4** | 5 | 6 | 8 | 22 |
|---|---|---|---|---|---|---|---|---|
| games/s | 12.1 | 18.1 | 18.1 | **18.1** | 15.7 | 12.5 | 8.9 | 4.4 |

Twenty-two threads runs at **a third of the speed of one**. The default
used to be every core, so every long measurement this project has made
was paying that; it is `min(4, cores)` now. `--jobs 0` selects that same
default; a positive `--jobs N` selects an explicit thread cap. Earlier help
text incorrectly described 0 as every core; the implementation already
used the four-thread cap, and this clarification does not change it.

The curve is identical on the pre-2026-09-05 script, so the cause is the
engine or the pool oversubscribing rather than anything in the fan-out —
it is not yet understood, and the numbers above are a measurement, not an
explanation. **Results do not depend on it**: `matchups.csv` is
byte-identical at every job count, which is what made the default safe to
move.

**Measured again on 2026-12-16** (387fcfce, the desk the owner works on —
22 cores, 12.8 GB — with two other Godot processes of the campaign
running beside it, so read the shape rather than the last digit): the
same 48-game duel, Big Green against White Knights, seed 3, wizard
against wizard, in one process.

| `--jobs` | 1 | 2 | 3 | 4 |
|---|---|---|---|---|
| seconds for the 48 games | 23.3 | 16.8 | 14.8 | 13.5 (16.3 in a second run) |
| games/s | 2.1 | 2.9 | 3.2 | 3.6 (2.9) |
| one game's own time on its thread | 0.48 s | 0.68 s | 0.90 s | 1.09 s (1.32) |

A game costs its thread more the more threads play beside it — 2.3 to 2.7
times as much at four — so four threads buy 1.4 to 1.7 times one. The
Lab's own share of a game is small: 3 to 8 ms to set it up (most of it
`MtgGame.setup` and the deal) and 0.05 to 0.1 ms of bookkeeping after it,
out of half a second to a second of play; the rest is the engine and the
computer. Separate processes share no thread pool, which is why `--procs`
is the way to go faster (their scaling was not measured again this time).

**WHY THREADS SLOW EACH OTHER AND PROCESSES DO NOT (2026-12-16).** Godot
looks every object up through one lock for the whole process (its object
table): GDScript takes it on every property read of another object, and
in the debug builds the Lab and every desktop package run, on every method
call, `is` and typed assignment too. The threads of one process queue on
it; nothing in the Lab's code can take it away. Measured with probes (the
smoothness campaign of 2026-12-16): one game beside three threads that only read
a property of their own objects ran 2.7 times as long; beside three doing
plain integer arithmetic, 1.04 to 1.08 times — so it is not the machine,
and the engine's own locks add nothing measurable. One turn search alone
took 0.39 s and eight at once 3.9 to 4.3 s each. The games are the same at
any count (every game played under load replayed its log); only the clock
moves. Processes share no such lock, which is the whole case for
`--procs`: the default fan-out starts at 32 games (it was 40, sized on "a
process costs ~1.5 s to start"), where eight processes — five when the
free memory holds no more — have paid for their starts (4.4 s each,
below; one thread plays 2.1 games a second, four threads in one process
3.55). Eight processes catch four threads at about 21 to 26 games by
those numbers; the fan-out itself could not be timed on the shared desk.

Before the first game a process spends about six seconds: 4.6 to 5.1 s
before the Lab's own code runs — compiling the engine and the computer
(151 scripts, 5.5 MB) and 188 game scripts that the project's autoloads
(the card packs, the skin) and the deck groups reach through the screens
they name (5.0 MB that no Lab game runs) — then 0.9 s building the card pool, 0.25 s compiling the late
scripts and stamping the sources (above), and after the last game 0.1 s
for the autoloads that become ready only as the Lab quits. Three alternating pairs of one-game runs put this pass where the Lab was: 6.87 s in the engine before it, 6.79 s after — the late scripts compile before the first game instead of inside it (a first game of 0.75 s is 0.50 s now, with 0.22 s of compiling before it), and the setup screen is not compiled at all.

**Since 2026-12-16 a start compiles 209 scripts (6.9 MB), not 349
(10.7 MB):** the deck model read a card's colors through the duel's card
widget, which pulled in the duel screen, its widgets and the Help, and
three links pulled in the adventure's model; both are cut. The Lab's own
code now starts 3.1 to 3.4 s into the process (4.4 s before), and a
one-game run is over in 5.0 to 5.2 s (6.4 to 6.5 s). The end is shorter
too: the autoloads that become ready as the Lab quits used to scan the
card folder and build the whole card pool again for nobody — 0.3 s, 3.4 s
with the game's packs on, 11 s while their seals were new — and no longer
do.

Memory: a process peaks at about 700 MB (660 to 705 MB measured, one
thread or four: a game in play is a few MB), and its bookkeeping is about
2.1 KB a game — a work order of 1,325 bytes and a record of 749, held
from before the first game to the report. So a run of a million games
holds some 2 GB besides its engine, and a run the free memory cannot
hold is refused before it starts (`--games` above).

## AutoDeck CLI — making the field the Lab plays (2026-09-25)

`DeckLab/auto_deck_cli.sh` is the Deck Builder's **AutoDeck** tool on the
command line: the same builder, the same wishes, one deck file per deck in
a folder, a manifest that says how each one was made, and a plain list of
the files for the Lab to walk. It exists because the Lab needs a FIELD,
and typing one deck at a time into a window is not how you get ten
thousand of them. In the owner's words (2026-09-25): *"you make 10k random
decks and the general idea is to test them with DeckLab to mine a really
good deck!"*

```
DeckLab/auto_deck_cli.sh --out mine --count 1000 --colors random
DeckLab/deck_lab.sh --matrix mine/ --games 50 --no-elo
DeckLab/auto_deck_cli.sh --help
```

Measured on this desk, one process and one loop: **123 decks a second** —
500 decks of Fourth Edition in 4.1 s (0.40.24's builder did 166; the
colour choice on its own mana and the land fit are the difference), and
the ten-thousand-deck run the tool was written for in about **1m 20s**
after the ten seconds the engine takes to load, ten thousand distinct
seeds and ten thousand distinct deck files. `--distinct` costs what its
second attempts cost — 200 decks of Fourth Edition at `--colors pairs
--distinct 60` took 1,810 of them and 26 s. There is no fan-out and no
thread: a build is milliseconds, and the pool is walked once per set
selection and then cached. Budget the disk rather than the clock —
10,000 decks are about 42 MB.

### The mining workflow

1. **Make the field.** `auto_deck_cli.sh --out mine --count 1000 --colors
   pairs --distinct 60 --packs all --sets every` — 1,000 deck files from
   every card in play, a hundred of each colour pair, every deck at least
   60% different by cards from every other (*A field that varies*, below),
   `mine/decks.csv`, `mine/decklist.txt`. The 2026-09-26 run was `--colors
   random` before those two switches existed: 1,000 decks in 78 s on this
   desk, and — the finding that made the switches — its best thirty were
   thirty Mono-Red Midrange decks a card or two apart.
2. **Round one, cheap and wide.** `deck_lab.sh --field mine/ --gauntlet
   decks/ --group tournament --games 10 --packs all --top 30 --out
   round1` — every mined deck against the 43 tournament decks, 430,000
   games, about five hours at 25 games/s. Ten games a matchup is a hint
   per opponent but a 430-game record per deck (±4.7 points), which is
   enough to find the thirty worth a second look. A round robin of the
   field (`--matrix mine/`) is the wrong tool here: *N(N-1)/2* is half a
   million matchups of decks against decks nobody vouches for.
3. **Round two, the best against everything.** `deck_lab.sh --field
   round1/top.txt --gauntlet decks/ --group all --games 50 --packs all
   --top 30 --out round2` — the thirty against the whole library, 50
   games a matchup: a 14,650-game record per deck. About the same clock.
4. **Read `round2/report.txt`**: the standings are the answer, the
   interval is what decides it (see *Methodology*), and `top.txt` is the
   list to carry into a `--games 2000` duel against the one deck you
   care about. Nothing was rated: a tournament never writes
   `decks/ratings.txt`, the shipped decks' own ledger.
5. **Rebuild the winner in the game.** Open the Deck Builder → AutoDeck,
   set the options from that deck's row of `decks.csv` — the
   `colors_built` letters, not the `colors_asked` word, and the row's
   `variety` — type its seed into the **Seed** field, and the deck that
   comes out is the deck in the file, card for card.
6. **Then improve it.** `auto_deck_cli.sh --out tries --count 100 --keep
   round2/best.deck --vary "Mijae Djinn, 2 Lava Axe" --packs all --sets
   every` holds the winner but for the cards named and fills their slots
   a hundred ways (`--keep` implies `--variety 50`, as `--distinct`
   does, or the hundred fills would be one fill); the Lab plays the
   hundred against the same gauntlet with the winner itself in the
   field as the control (*Varying a deck you have*, below).

### The card pool — `--source`

| `--source` | the pool |
|---|---|
| `sets` (default) | every card of the sets `--sets` names that is in play — the default `--sets 4ed` pool is the 149 Fourth Edition names the base game has (596 copies) unless `--packs 1` puts the pack's completion in. The Extras window's two switches are honored by `--original-cards on\|off` and `--completion-pack on\|off` |
| `list` | the cards of `--list FILE` — `4 Lightning Bolt` lines, the same lines a `.deck` file holds, `SB:` lines counted too. Giving `--list` selects this source on its own |
| `sealed` | a SEALED POOL DEALT PER DECK from that deck's own seed, out of the sets `--sets` names; `--boosters`, `--starters`, `--free-lands` and `--extras` are the Sealed Deck window's four numbers. Every deck opens its own packs, so a field varies without a single wish changing |

`--sets 4ed,drk` is **one** pool of two sets, the way the window ticks two
boxes; **repeat** the flag for alternative pools (`--sets 4ed --sets 2ed`).
`--sets every` is every active set — and it is `every` rather than `all`
because `all` is Alliances' own set code (card pack 5), and a keyword that
shadows a real value is a trap. The tool refuses `--sets all` with that
sentence rather than quietly building from Alliances.

### The two tools and the packs (2026-09-26)

The owner's question, verbatim: *"In the auto deck cli tool it is a bit
confusing the packs switch (what do existing packs have to do with
generation of new 'random' decks? These two tools should be separate,
and their coupling well documented — if you run the tests directly from
auto deck cli then you use packs?"*

**They are separate.** The AutoDeck CLI builds decks and plays no game;
the Deck Lab plays games and builds no deck. Nothing runs a test from
the AutoDeck CLI — its last line is the Lab command to type next, and
that is the whole of the connection. They meet at a folder (this tool
writes it, `--field` or `--matrix` reads it) and at one switch.

**What `--packs` has to do with building a deck.** A set's cards exist
only while its card pack is in play. The base game is `4ed 2ed arn atq
leg drk past phpr`; `fem` arrives with pack 2, `ice` with 3, `hml` with
4, `all` with 5, `por`/`p02` with 6, `5ed` with 7, `mir`/`vis`/`wth`
with 8, `tmp`/`sth`/`exo` with 9 and `usg`/`ulg`/`uds` with 10 (the one
table of this is `CardPacks.pack_of_set`; `--packs 10` is Pack 10, a
whole number, never Packs 1 and 0). So `--sets ice` with no pack in play is
not a typo, and the tool now says what it is — *set 'ice' (Ice Age) is in
card pack 3, which is not in play — add `--packs 3`, or `--packs all` for
every pack found* — and `--sets every` builds from whatever is in play at
the time: 8 sets without the switch, 24 with `--packs all`. `--packs`
puts packs in play for this run alone and never writes the game's own
setting; the CLI reads it with the Lab's own code (`Lab.parse_packs`,
`Lab.enable_packs`) so the two tools cannot drift on it.

**The coupling, in one sentence:** a deck built with `--packs X` is a deck
of proxies to any run without them, so the field is played with the
Lab's same `--packs X`. The Lab skips a folder deck it cannot play (the
census rule) and, when every deck of a field is skipped, says why in the
refusal: *3 deck files skipped for proxy cards; a field mined with
--packs X is played with the same --packs X (or --packs all)*. The
`next:` line the CLI prints carries the packs it was run with, so
copying it is enough (a path with a space in it is quoted there, so the
line pastes). A `--keep` deck whose `# requires-pack:` header names a
pack that is not in play is refused the same way — *needs card pack 3,
which is not in play — add `--packs 3`* — rather than as a list of
cards the game lacks.

```
DeckLab/auto_deck_cli.sh --out ice_mine --count 200 --packs 3 --sets ice --colors random
DeckLab/deck_lab.sh --field ice_mine/ --gauntlet decks/ --group tournament --packs 3 --games 20
```

### Switches

Everything marked **axis** takes a comma-separated list of ALTERNATIVES
and may be repeated; see *Alternatives and the cartesian walk* below.

| Switch | Meaning | Default |
|---|---|---|
| `--out DIR` | where the deck files, `decks.csv` and `decklist.txt` are written (required; a relative DIR is under the project root, where the wrapper runs). A folder that already holds something is refused unless `--force`; a path that is a file is refused outright | — |
| `--count N` | how many decks to make, up to 999999 (the seed range) | 1 |
| `--seed N` | the base seed, 1..999999. Omitted, a fresh one is rolled, printed and written into every row | rolled |
| `--source sets\|list\|sealed` | where the card pool comes from (above) | `sets` |
| `--sets CODE,CODE` | the sets of one pool, or `every` (**axis**, by repetition) | `4ed` |
| `--packs LIST` | the card packs in force for this run — `all`, `none`, or ids like `pack-3,pack-7` (bare `3,7` too); the Lab's switch, the Lab's reading and refusals | the game's own setting |
| `--list FILE` | a card list to build from; selects `--source list` | — |
| `--colors WU` / `=WU` / `none` / `random` / `pairs` … | colors to build in (**axis**): letters from WUBRG for "these, and the builder may add up to `--max-colors`"; `=WU` for "exactly these"; `none` for the builder's own choice; `random` for 1..`--max-colors` drawn from that deck's seed, exactly; or a coverage word — `mono`, `pairs`, `triples`, `quads`, `five`, `every` — which IS every colour set of that size as `=` alternatives, in WUBRG order (*Colours*, below) | `none` |
| `--max-colors 1..5` | how many colors a deck may have (**axis**) | 2 |
| `--gold on\|off` | multicolored cards preferred, two colors at least (**axis**; bare `--gold` means on) | off |
| `--size 40\|60` | cards in the deck (**axis**) | 60 |
| `--lean creatures\|balanced\|spells` | the creature share (**axis**) | balanced |
| `--speed fast\|medium\|slow` | the curve and the land count (**axis**) | medium |
| `--rarity any\|pauper\|no-rares\|uncommon-up\|rares` | the rarity window (**axis**) | any |
| `--lands classic\|non-classic` | basics only, or the pool's own lands first (**axis**) | classic |
| `--tournament on\|off` | no banned cards, restricted cards once (**axis**; `--no-tournament` means off) | on |
| `--power-nine on\|off` | the Lotus, the Moxen and the blue three (**axis**; bare `--power-nine` means on) | off |
| `--variety 0\|25\|50\|100` | how far the seed's taste moves a card's worth — the window's Variety row, Best / A little / Some / Wild (**axis**) | 0 |
| `--distinct PCT` | every deck at least PCT% different by cards from every earlier deck of the run, built again from fresh seeds until it is (implies `--variety 50`, then `100`) | off |
| `--keep FILE` | a deck file whose non-land cards every deck is built around — or, with `--vary`, the deck held but for the cards named. Implies `--variety 50` when none was spoken, as `--distinct` does; a relative FILE is under the project root | — |
| `--vary "Fireball, 2 Lightning Bolt"` | with `--keep`: hold the deck — its size, its lands, its colours, every other card — and fill the named cards' slots from the pool without them; a bare name is every copy | — |
| `--original-cards on\|off` | the Extras window's `Original 1997` switch | on |
| `--completion-pack on\|off` | the Extras window's `tDotP Pack 1` switch | on |
| `--boosters N` / `--starters N` / `--free-lands N` / `--extras N` | the sealed deal's four numbers | 3 / 1 / 0 / 0 |
| `--force` | write into an output folder that already holds files — the previous run's `deck_*.deck`, `decks.csv` and `decklist.txt` go first, so the folder is the new run and nothing else (the Lab's `--field DIR` plays the folder); other files stay | off |
| `--progress auto\|bar\|log\|off\|json` | the shape of the progress, the Lab's own five | auto |
| `--quiet` / `--no-banner` | the Lab's own two (`--quiet` is no banner and no progress bar; the report still prints) | off |
| `--dry-run` | every check, then THE PLAN as JSON on stdout and nothing written: the count and the wish combinations, the seed (and whether the run would roll one), source, sets, packs, the kept deck and its varied cards, whether `--out` exists and how many files it holds (the `--force` question, answered before anything is cleared), the files the run would write and the disk they take (~4.2 KB a deck), and the `next:` line as data. Exit 0 (2026-09-27) | off |
| `-h`, `--help` | switch reference | — |
| `-V`, `--version` | the project's version, answered by the shell | — |

Exit codes: **0** every deck written, **1** the run broke (no output
folder, a folder that is not empty and no `--force`, a pool with nothing
in it), **2** the command line was wrong (a switch, a value, a `--keep`
or `--list` file that is not there, a kept deck that needs a pack not in
play), **3** no Godot to run. Every refusal before a deck is built — every
2, and the 1s — also prints ONE line of JSON on stdout, the Lab's own
envelope with `"tool":"auto_deck"` and its own kinds: `option`, `packs`,
`sets`, `list`, `keep`, `vary`, `out` (see *The refusal as data* above and
[AGENTS.md](../AGENTS.md)). A finished run leaves `run.json` in `--out`
beside the decks — the argv, the seed and whether it was rolled, the
count, the files, and the Lab line as `next.argv` (2026-09-27).

### Alternatives and the cartesian walk

Every **axis** switch takes a comma list of alternatives — `--lean
creatures,spells --speed fast,slow` is four combinations — and may also be
repeated. `--sets` is the one exception to the comma rule, because there a
comma joins sets into one pool.

The decks walk the combinations in a fixed order, the LAST axis moving
fastest, the way a number counts:

```
sets, colors, max-colors, gold, size, lean, speed, rarity, lands,
tournament, power-nine, variety
```

and start again from the first when the list runs out. So `--count N`
spreads N decks **evenly** over however many combinations were asked for —
900 decks over `--lean` x `--speed` x `--size` is 50 of each of the 18 —
and the same command line always deals the same combination to deck K.

### The seeds, and the promise they carry

`--seed N` is the BASE seed. **Deck 1 gets it**; deck K+1 gets the base
stepped K times by **524287** around the 999999 seeds the AutoDeck window
accepts. 524287 is prime and does not divide 999999 (= 3³ × 7 × 11 × 13 ×
37), so a run of up to 999,999 decks cannot deal the same seed twice — a
hash of the index could not promise that (10,000 draws from 999,999 values
collide about fifty times). With no `--seed` a fresh base is rolled,
printed, and written into `decks.csv`, so a run is never lost.

**THE PROMISE: any deck this tool made can be built again in the game.**
Open the Deck Builder → AutoDeck, set the options of that deck's row of
`decks.csv`, type its seed into the Seed field, and the deck that comes out
is the deck in the file, card for card. The seed is also the last of the
deck file's own `# note:` lines, so a deck separated from its manifest
still says how it was made. `tests/tools/test_auto_deck_cli.gd` holds the
tool to it by reading the rows back and rebuilding every deck of a run.
A second attempt under `--distinct` takes the next seed PAST the run's
own `--count`, so the seeds the rows would have had are never touched and
a row's seed is still its own; the `seeds A..B` line the run ends on
names the least and the most seed a row holds, retries included.

### Colours — `none`, letters, `=letters`, `random`, and the coverage words

**`--colors none` — the AutoDeck window's own default — is deterministic.**
`AutoDeck._choose_colors` reads no random number at all: it rates all 31
colour sets by the sum of their best castable cards on the mana each set
would be laid (*What the builder knows*, below) and takes the best. One
pool and one set of wishes therefore land on ONE colour set however many
seeds are thrown at them, and a 10,000-deck mining run with no colours
asked for would be 10,000 decks of the same two colours — the opposite of
mining. That is why the other four kinds of wish exist.

**Letters** (`--colors WU`) are what the window's tick boxes are: these
colours, and the builder may ADD colours up to `--max-colors`. **`=WU`**
is "exactly these": the mask asked for AND `max_colors` set to their
count, which is the window with those boxes ticked and *At most* set to
their number. The manifest's `max_colors` column records the count in
force, so a row still rebuilds.

**`--colors random`** draws 1..`--max-colors` colours per deck from
**that deck's own seed**, exactly, so the draw is part of the deck's
reproducible identity even though the window has no `random` button: the
letters land in `colors_built` and in the file name, and ticking those
in the window replays the deck. Measured over 10,000 decks of Fourth
Edition at `--max-colors 2` before the draw was exact: black-red took a
quarter of them and blue-green a twentieth, because half the draws were a
single colour and the builder completed those with the pool's strongest
partner. The draw is exact now, but it is still a draw, and a draw does
not promise every pair.

**The coverage words promise it.** `--colors pairs` IS the ten
alternatives `=WU,=WB,=WR,=WG,=UB,=UR,=UG,=BR,=BG,=RG`, in the order a
player lists them, and the walk deals them equally: `--count 1000` is a
hundred decks of every pair. `mono` is the five, `triples` the ten,
`quads` the five, `five` the one, and `every` all thirty-one colour sets
mono first. The run's header names the word (`colors pairs`), and each
row's `colors_asked` names its set (`=UG`). A word ADDS to a letter list
like any alternative — `--colors R --colors pairs` is eleven.

### A field that varies — `--variety` and `--distinct` (2026-09-26)

The first mining run's top thirty (*The mining workflow*) were thirty
Mono-Red Midrange decks a card or two apart, and the owner's order was a
switch *"to generate decks that are not too similar and not just
one/couple of card derivatives … decks that must be some percent different
by card lists (60% different)"*.

**`--variety`** is the builder's own dial (`AutoDeck.variety`, and the
AutoDeck window's Variety row — Best, A little, Some, Wild). At 0 the best
card wins every slot and the only randomness in a build is a 0.05 jitter
on the fill's tie-breaks, which moves a card or two and never a colour.
Above it the seed rolls a TASTE for every name in the pool, a number that
moves the card's worth by up to 0.375, 0.75 or 1.5 points in the colour
choice and the fill, so different seeds build genuinely different decks
of the same wish. It is an axis, and the row records it.

**`--distinct PCT`** is the promise on top: every deck of the run differs
from every earlier deck by at least PCT per cent of its builder's cards
(`AutoDeck.difference`: one less the copies two decks share over the
larger of the two — basic lands and the `--keep` cards do not count). A
deck that falls short is built again from a fresh seed, up to twenty
times, and the most distinct attempt is kept when none reaches it; the
summary says how many second attempts the run took and names the decks
that never got there, with how close each came (eight named, then a
count). Every seed a second attempt spends is dealt from the
base seed past the run's own, so the same line still deals the same
field. At variety 0 the promise would fail on the second deck of any one
wish, so `--distinct` implies `--variety 50` when none was spoken, and
after five seeds that fell short, `100` — which is what reaches 60% in
one set of one pair; the row records the variety the kept deck was built
at, so the row still rebuilds it. A small pool cannot always keep the
promise — Fourth Edition's 596 cards hold twenty decks of one colour
pair about 55% apart at the tightest, and the summary says which decks
fell short and by how much; the whole library with the packs holds it
easily.

```
DeckLab/auto_deck_cli.sh --out mine --count 1000 --colors pairs --sets every --packs all --distinct 60
```

### Varying a deck you have — `--keep FILE --vary "…"` (2026-09-26)

The owner's second order: *"an option to be able to permutate only
specific cards from the supplied deck if we want to find better cards for
already built deck."* `--keep FILE` on its own builds every deck around
the file's non-land cards (the window's own Keep). With `--vary`, the deck
is HELD — its size, its lands as they are, its colours (unless the line
says otherwise) and every other card — but for the cards named, which
leave the pool, and the builder fills their slots from what is left:

```
DeckLab/auto_deck_cli.sh --out tries --count 100 --keep decks/big_red.deck --vary "Fireball, 2 Lightning Bolt" --sets every --packs all
DeckLab/deck_lab.sh --field tries --field decks/big_red.deck --gauntlet decks/ --group tournament --games 20 --packs all --no-elo
```

A bare name is every copy the deck holds, `2 Lightning Bolt` two of the
four; a name is found without regard to case; a card the deck has not
got, or has fewer of, is refused on the command line. Every deck of the
field is named after the held deck (`Big Red 00042`) and carries a note
above its seed line — `Varied: 4 Fireball, 2 Lightning Bolt — the rest
of Big Red held.` The `next:` line the run ends on plays the held deck in
the field as the control the tries are measured against, which is the
whole point: a try that beats the original by more than the interval is a
better card for that slot. A row of such a run rebuilds with the same
`--keep` and `--vary`, not in the window, since the window has no slot
for them. `--distinct` works on a varied field too, over the filled
slots alone.

### What the builder knows about deck-building theory (2026-09-26)

The order was also to *"inspect online the MTG deck-building theory and
improve the AutoDeck builder tool"*. What went in, with its source, is
in `game/deck_builder/auto_deck.gd`'s constants; the short of it:

- **The land count is fitted to the curve the fill made** (`lands_for`):
  Frank Karsten's 2022 regression over 95,143 tournament decklists — 19.59
  + 1.90 x the average mana value of the spells, less 0.28 for every cheap
  mana or card-draw spell — for 60 cards, two thirds of it for 40, settled
  within two of the speed's own count (22/24/25). A deck of one-drops
  lands at 22, a deck of five-drops at 26, and the report says which
  (`The curve asks for 25 lands …; the medium speed's 24 settled at 25.`).
- **The basics are split by what the spells need to be cast on time**
  (`sources_for`): Karsten's 2022 source counts by pips and mana value —
  a one-pip one-drop wants 14 of a 60-card deck's lands its colour, a
  double pip of two mana 20, a triple pip 23 — weighted by the demand,
  with a 40-card deck's counts under them.
- **The fill knows what the mana base will bear** (`_source_strain`): a
  card whose pips want more sources of a colour than the deck's lands
  will give — a double pip of the second colour, most of a third — is
  marked down by every source it is short, so a two-colour deck reaches
  for single pips and a mono deck minds nothing.
- **The colours are chosen on the mana they would be laid** (`_mask_worth`,
  `_mana_expected`): each of the 31 sets is rated by its best castable
  cards LESS that strain, one per cent off per extra colour, so a pool
  whose second-best colour is all double pips builds mono rather than a
  splash the lands cannot carry. Before this the choice reached for two
  colours the fill then could not carry.
- **A splash the lands cannot carry leaves the deck** (`_drop_splashes`):
  a colour the fill took fewer than four cards of (three in 40) is no
  colour to build on — its lands would be two or three — so it goes,
  its cards with it, and the slots are picked again from the colours that
  stay. A colour asked for or kept stays however thin, and so does a gold
  deck's second colour; the notes own each case (`Red-Green chosen, but
  the lands could not carry the red the fill took a card or two of; the
  spells are green.` / `Red asked for, and light on the lands: 2 cards of
  it on 5 sources.`).
- **A colour asked for gets its quota of cards**: the fill nudges towards
  at least four cards (three in 40) of every required colour, so `=WUBRG`
  is a five-colour deck and not a green deck with a Plains.
- **An X spell is cast for more than its printed value** (`cast_value`):
  a Fireball counts as a three-mana spell on the curve, and is priced as
  one — priced at its printed one it was the cheapest card in the pool,
  and the first A/B's mono-red deck ran four Meteor Showers as its
  five-drops.
- **A card's strings are read** (`_drawbacks`, `_sacrifice_cost`): a
  creature that enters asking for a card from the hand costs a card on
  top of itself, one asking for a permanent from the table two (a land
  is a turn) — an 8/8 for five that eats three Forests is a 5/5 for five
  — a coin flip to attack loses it half its combats, and a spell that
  asks for a Goblin to be sacrificed is as dead as colour hate in a deck
  with no Goblin. The first A/B built four Goblin Grenades into a
  Goblin-less deck and a black-green deck of Kjeldoran Dead, Plant
  Elementals and Primeval Forces.

What is NOT in: no matchup knowledge, no opponent, no metagame — the
builder is blind to the field by design, and the Lab is the judge. The
2026-09-26 A/B of the builder before and after these changes — the same
45 wishes and seeds through the 0.40.24 builder and this one, both
fields against the tournament gauntlet — is in `docs/ROADMAP.md`.

### What a run leaves in `--out DIR`

```
deck_00001_WU_s004242.deck   index, the colors the builder CHOSE, the seed
decks.csv                    one row per deck
decklist.txt                 the deck files in order, one path a line
```

The deck files are the project's `.deck` format, which the Deck Lab and the
Deck Builder both read; each carries the AutoDeck report as `# note:` lines
and a name of its own (`Red-Green Beatdown 00042`, or the held deck's own
name for a `--vary` run), because a field of forty decks all called
*Blue-Black Midrange* is a matrix nobody can read.
`decklist.txt` is the list to walk, or to paste into a `--gauntlet`. A run
written inside the project gets a `.gdignore`, so the editor never imports
`decks.csv` as a translation table.

`decks.csv` columns, in order:

| Column | What it holds |
|---|---|
| `file` | the deck file's name, inside `--out DIR` |
| `index` | 1-based, the build order |
| `seed` | THIS deck's seed — the number to type into the window |
| `source` | `sets`, `list` or `sealed` |
| `sets` | the set codes of this deck's pool, space-separated (empty for a list) |
| `pool` | the pool's name, the AutoDeck window's own wording |
| `packs` | the packs in play when the deck was built, the way `--packs` takes them — `none`, or `1,3`; the game's own setting when the line said nothing (2026-09-26) |
| `original_cards` / `completion_pack` | the two pool toggles, `on` / `off` |
| `list` | the `--list` file's name (empty unless `--source list`) |
| `boosters` / `starters` / `free_lands` / `extras` | the sealed deal's four numbers (empty unless `--source sealed`) |
| `colors_asked` | the letters asked for, or `none`, or `random` |
| `colors_built` | the colors the builder actually chose — **this is what to tick in the window** |
| `max_colors` | 1..5 |
| `gold` | `on` / `off` |
| `size` | 40 or 60 |
| `lean` | `creatures` / `balanced` / `spells` |
| `speed` | `fast` / `medium` / `slow` |
| `rarity` | `any` / `pauper` / `no-rares` / `uncommon-up` / `rares` |
| `lands` | `classic` / `non-classic` |
| `tournament` | `on` / `off` |
| `power_nine` | `on` / `off` |
| `variety` | `0` / `25` / `50` / `100` — the variety the deck was BUILT at, which with `--distinct` may be higher than the line said |
| `cards` | cards in the deck |
| `land_count` | lands in it |
| `creature_count` | creatures in it |
| `spell_count` | everything else |
| `distinct` | how far, in per cent, this deck is from the nearest EARLIER deck of the run by its builder's cards (`100` for the first; with `--distinct`, the promise kept or the most distinct attempt) |
| `deck_name` | the name in the file, and the name a Lab report prints |

Every option column is spelled the way the switch takes it, so a row can be
pasted back onto a command line. A pool label with a comma in it
(`Fourth Edition, The Dark`) is quoted, the ordinary CSV way. The pool
columns are what make the promise whole: before them, `--packs none` and
`--packs 1` wrote the same row for two decks that shared no card, and a
row rebuilt its deck only from the default pool. A `sets` row rebuilds in
the AutoDeck window (with the packs the row names in play); a `sealed` or
`list` row rebuilds on this command line, which is where those pools
live.

## Lab Query — the questions before a run (2026-09-27)

The Lab and the AutoDeck refuse a deck they cannot play, with reasons;
a program wants the reasons *before* it spends the run, and wants them
as data. `DeckLab/lab_query.sh` (in a release `lab_query.sh`, the game's
`--lab-query`) answers three questions, each as ONE pretty-printed JSON
document on stdout and nothing else there:

```
DeckLab/lab_query.sh check DECK [DECK...] [--packs LIST] [--format NAME]
DeckLab/lab_query.sh packs
DeckLab/lab_query.sh cards NAME [NAME...]
```

**`check`** is the Lab's own deck loader as a report rather than a
refusal: for each deck, where it was found (`path`), its `name`, `cards`
and `sideboard`, the `errors` (lines that are not `COUNT Card Name`),
and `unknown` — every name the card pool does not know, with its
`count`, `where` it sits (`main`, `sideboard`, `both`), the `pack` that
would supply it, and for a name no pack supplies (unimplemented, or
misspelled) the nearest real names as `near`. Then `packs_needed`,
`packs_missing` (needed and not on), `format{name,ok,problem}` when a
format was asked, and `playable` — no errors, no unknown names, the
format met: exactly what the Lab would play. `--packs` is the Lab's own
switch and holds for the one answer, so `check mine.deck --packs 3`
says whether Ice Age would make the deck whole. A deck file that is not
there is the `deck` refusal with `tried` and `suggestions`, exit 2; a
deck that is there and cannot be played is an answer, exit 0.

**`packs`** is every pack this build knows, found or not: `id`,
`label`, `available`, `enabled`, `path`, `rejection` (why a found zip
was not accepted), and for a found pack its `sets` and card count.
**`cards`** is a card's record — cost, mana value, colours, types,
power and toughness, keywords, text, the set and every printing in the
pool as configured, rarity, the pack it comes in — or, for a name the
pool does not know, the pack that would supply it and the nearest
real names.

`./shandalar.sh` at the project root is the one door to all of it:
`lab`, `autodeck`, `check`, `packs`, `cards`, `referee`, `convert`, `mcp`,
each `exec`ing the tool with the rest of the line, `--help` the list; a verb it does
not know is refused as one JSON line, exit 2, the way every tool
refuses. [AGENTS.md](../AGENTS.md) is the contract.

## The referee — a program in a seat (2026-09-27)

The Lab plays computer seats against each other by the thousand; the
referee plays ONE duel with a program in a seat. `DeckLab/referee.sh`
(in a release `referee.sh`, the game's `--referee`, the door's
`referee` verb) writes every decision to stdout as one JSON line —
the seat, its `mode`, its legal `options` and its whole LAN `view` —
and reads the answer from stdin as one JSON line, the wire's own
actions (`{"op": "pass"}`, `{"op": "attack", "cards": ["c7"]}`). A
`refused` line says why an answer could not be applied and the same
decision follows again; twenty in a row concede the seat, as does a
closed pipe; a `result` line ends the duel with its `reason`.

```
DeckLab/referee.sh --deck-a big_green.deck --deck-b white_knights.deck --seat-b wizard --seed 7
DeckLab/referee.sh --deck-a big_green.deck --deck-b big_green.deck --seat-b agent      # self-play
DeckLab/referee.sh --join sglan1:... --deck big_green.deck --name Pilot                # a table
DeckLab/referee.sh --table Kitchen --deck big_green.deck --log kitchen.log              # by name
DeckLab/referee.sh --host Kitchen --deck big_green.deck --access invitation             # hosts one
DeckLab/referee.sh --deck-a ... --deck-b ... --listen g1.keep.json --idle 1800         # kept
DeckLab/referee.sh --deck-a ... --deck-b ... --dry-run                                 # the plan
```

The seats are `agent` (the pipe — both, and it plays itself),
`apprentice`, `magician`, `sorcerer`, `wizard` and `unfair`, the
game's own players at the Lab's own settings; `--turns` (200) calls a
draw, `--log FILE` keeps the engine's log, `--packs` is the Lab's
switch. `--join` seats the same pipe at a table the game hosts — a LAN
invitation or the same-computer access code (`--join env:NAME` reads it from
that environment variable, off the command line) — so a program plays a
person, or another program at another table; `--table NAME` finds an
open LAN table by the name the Game Browser lists (the advert carries
the invitation), and at a table `--log` keeps the journal the seat saw.
`--host NAME` (0.50.6) is the other side of that: the referee runs the
game's LAN host itself, opens one table of that name with the pipe in
seat 0 and writes a `table` line first — `access` (`open`: listed in
every Game Browser on the LAN, joined by name; `invitation`: the
person pastes the `invitation`), `address`, `port`, the `invitation`
— then holds the chair `--wait` seconds (300) for a guest and plays
the duel when they sit; `--address` picks one of this computer's
private IPv4 addresses, `--port 0` any free port. A lobby command the
room moved on under is sent again, as the lobby asks.
`--listen FILE` (2026-10-03) serves the same lines on a loopback socket
instead of the pipe and writes `{port, token, pid}` to FILE, so the
program may go away and come back while the duel waits — a client that
connects with the token is told `hello` again, one `resume` line
(`decisions`, `refusals`, `awaiting`, `n`, `finished`) and the awaited
decision with the whole journal; `--idle SECONDS` (1800) concedes a
decision nobody came back for (`reason: idle`). It is not a `--script`
tool: the lobby classes it drives name the autoloads, so it runs only
through the game's door (`referee.sh` is that line). [AGENTS.md](../AGENTS.md)
has every line and every answer; `tests/tools/test_referee_2026_09_27.gd`
pins them, the coverage pilot in the agent's seat.

## The MCP server — every tool for a program that speaks the protocol (2026-09-27)

Windows releases work without Bash: install Python 3.10 or newer and run
`python tools/shandalar_mcp.py` (or `py -3 tools/shandalar_mcp.py`). The
server finds `Shandalar.console.exe` in the extracted release and calls it
directly, including the persistent referee pipe. Keep `VERSION.txt` with
the game; it records the game's version, not Godot's. Use a full script
path in clients launched from elsewhere. The deck converter remains a
source-checkout tool; the other desktop MCP tools are packaged.

The extracted release includes the public `decks/` library for MCP browsing,
not just the copy inside the game's PCK. `list_decks` accepts `folder`,
case-insensitive `search`, and optional `offset`/`limit` paging; use its
`next_offset` until null. A returned `file` can be read, checked and played
unchanged. Check historical lists for missing cards or required packs before
starting a duel. New decks belong in the workspace, not over the originals.
After a slow referee answer returns `pending: true`, use `referee_wait`;
the answer has already been sent and must not be repeated.

The door's verbs are still command lines: a program that wants to build
a deck, measure it and play it has to spawn processes, parse stdout and
keep the referee's pipe open itself. `tools/shandalar_mcp.py` does that
once, for everyone: ONE MCP SERVER on stdio (`./shandalar.sh mcp`, in a
release `python3 tools/shandalar_mcp.py`) whose `tools/list` is the
catalogue an MCP client reads before it acts — `status`, `contract`, `play_guide`,
`manual`, `packs`, `cards`, `check_deck`, `list_decks`, `read_deck`,
`write_deck`, `convert_deck`, `autodeck`, `lab`, `lab_resume`,
`read_run`, `lab_next`, `referee_start`, `referee_join`, `referee_host`,
`referee_act`, `referee_cast`, `referee_play_land`, `referee_view`,
`referee_menu`, `referee_pick`, `referee_autoplay`, `referee_wait`,
`referee_stop`, `referee_resume` —
each with a description a program can act on and a schema with every
argument described. Dependency-free: the Python that runs the other tools runs
this one. Every tool is thin: the door runs as a subprocess, its JSON is
the answer's `structuredContent`, its refusal envelope comes back as an
`isError` answer untouched. What the server adds is what a process
cannot: **the game as a session** (`referee_start` opens the pipe,
`referee_act` answers one decision and returns the next — nothing is
played between calls, so a client may think as long as it likes; the
decision's board rendered `brief`, a tenth of the wire's view; the
referee's own dumb pilot as `"default"` and `referee_autoplay`, so a
client can skip to the part it cares about and still reach a
`result`; since 0.50.5 `referee_act`'s `until` passes priority to the
next point a player would act and STOPS where a real player reacts —
the opponent's spell on the stack, their declared attackers, their
blocks and end step, the seat's own decisions — `view: "delta"` shows
only what moved, `referee_join` takes an open table's name, a game
started or joined with `keep` outlives the server: `referee_resume`
lists it and takes it up; since 0.50.6 `referee_host` hosts the table
itself and answers with how a person finds it — the name their Game
Browser lists, or the invitation to paste — then `referee_wait` reads
on until they sit down), the deck file written from rows and checked by the engine
as it is written, and the path rule (whatever a tool writes lies in
the workspace, `workspace/` beside the door by default, a bare name put
there, `--elo-file` also allowed the Lab's `decks/ratings.txt`; raw deck
switches are fenced like a named deck, `--export-decisions` like `--out`
(2026-12-11), `--cards` needs no fence (it names no file: `cards.csv` goes
into the run's own `--out`; the `lab` tool takes `cards: true`), `user://`
paths and `--worker` refused; since 2026-11-10 — and a deck in the workspace is named to every tool by its
bare file name, `write_deck {file: "mine.deck"}` then `lab {deck_a:
"mine.deck"}`, the server handing the door the absolute path the door
would not find on its own; since 0.40.35).
[AGENTS.md](../AGENTS.md) has the tool list and the session;
`tools/test_shandalar_mcp.py` pins it against a fake door (no engine)
and, behind `SHANDALAR_MCP_LIVE=1`, against the real one —
`tests/tools/test_mcp_2026_09_27.gd` runs that live half inside the
gate.

For learning the game rather than the interface, `play_guide` serves the
[MTG play guide](../tools/agentic-playgude-mtg.md), optionally one chapter (1–16).
`shandalar://play-guide` exposes the full document as a read-only resource.
The guide also ships with the release's tools; reading it starts no engine.

## Files

| File | Role |
|---|---|
| `../shandalar.sh` | the one door: `lab`, `autodeck`, `check`, `packs`, `cards`, `referee`, `convert`, `mcp` |
| `deck_lab.sh` | entry point (wraps the headless Godot invocation) |
| `auto_deck_cli.sh` / `DeckLab/auto_deck_cli.gd` | the AutoDeck CLI: the deck builder's AutoDeck by the thousand, with a manifest — the field this Lab plays (see above) |
| `lab_query.sh` / `DeckLab/lab_query.gd` | the Lab Query: `check`, `packs`, `cards` as one JSON document each (see above) |
| `referee.sh` / `DeckLab/referee.gd` | the referee: one duel through a pipe — or a loopback socket (`--listen`, the kept game) — a program in a seat, JSON lines both ways, a LAN table by invitation or by name (see above) |
| `tools/shandalar_mcp.py` | the MCP server: every tool above for a program that speaks the Model Context Protocol, the referee's pipe kept as a game across calls, pass-`until` to the next point a player acts, the `delta` view, kept games taken up by `referee_resume` (see above) |
| `tools/deck_convert.sh` / `tools/deck_convert.gd` | format converter (.deck/.dec ↔ .dck) |
| `DeckLab/simulate.gd` | the tool: CLI parsing, thread fan-out, reporting |
| `DeckLab/decision_export.gd` | class DecisionExport: `--export-decisions DIR`, one JSON line per computer decision (the seat's view, every legal option, its pick, the outcome), one `.jsonl` file a game; reads only (2026-12-11) |
| `DeckLab/lab_bundle.gd` | the report bundle behind `--bundle` and `--replay-bundle` (preloaded as `LabBundle`, no `class_name`): the deck text, the copy of `AiPlayer.play_out` that says why a game did not end, where a game stood, the MPN headers and the watch (the MPN recorder and the engine's errors) of a game played again, the zip written whole or not at all and read within its limits, `bundle.json`'s checks, the README (2026-12-18); `GameErrors`, the `Logger` behind `--record errors` that ties each engine error to the game its thread was playing (2026-12-20) |
| `DeckLab/card_census.gd` | the card census behind `--cards`: the listener (a duel's kept hands, draws and plays; reads only), the tables games are folded into as they land, `cards.csv`, the report's block and a sweep's six `games.csv` cells (2026-12-15) |
| `DeckLab/sim_stats.gd` | Wilson intervals, matchup summaries (unit-tested) |
| `DeckLab/svg_charts.gd` | dependency-free SVG charts (bars, histograms, matrix heatmap) |
| `DeckLab/lab_console.gd` | the terminal side: banner, progress bar, colour, "did you mean" |
| `DeckLab/lab_eta.gd` | how much longer: the rate over the last thirty seconds, which is what the bar's ETA divides into the work left |
| `DeckLab/elo_ledger.gd` | the persistent Elo ledger |
| `engine/deck_list.gd` | multi-format deck parser/validator (strict & lenient modes) |
| `cards/data/dck_ids.txt` | authentic MicroProse card-id table (harvested) |
| `decks/*.deck` | the shipped five-style gauntlet |
| `decks/ratings.txt` | the default Elo ledger (created on first rated run) |
| `tests/tools/test_deck_lab.gd` | component tests |
| `tests/tools/test_c1211a_fextra_decision_export.gd` | `--export-decisions`: the games unchanged with and without it, every record's fields, a question's record, fair play (the opponent's hand and both libraries changed: the same view and options), the engine's options, the flag, a Lab run's files and `results.json` count |
| `tests/tools/test_c1215_plab_cards.gd` | `--cards`: what the listener counts, the tables' arithmetic and CSV, off = the run it was and on = the same games, a sweep's six cells and per-arm tables, a match's duels, a gauntlet, a tournament, a matrix and `random`, a census leaving its record once it is added up, worker processes (a slice in-process and two real children), a resume |
| `tests/tools/test_c1215_plab_git_sha.gd` | `LabConsole.git_sha` in a plain checkout and in a linked worktree: a detached HEAD, a loose and a packed branch, a relative pointer, what is not a checkout |
| `tests/tools/test_deck_lab_sweep.gd` | the sweep: its flags, the three arms, the control verdict read from the games, a small run end to end (exit 0 and exit 4) |
| `tests/tools/test_auto_deck_cli.gd` | the AutoDeck CLI: every switch and refusal, the cartesian walk, the seeds, and the promise that a row of `decks.csv` rebuilds its deck |
| `tests/tools/test_lab_for_machines_2026_09_27.gd` | the two tools as a program drives them: the refusal envelope's shape and kinds, `--dry-run`'s plans (duel, tournament, sweep, AutoDeck) and that a dry run makes no folder |
| `tests/tools/test_lab_records_and_queries_2026_09_27.gd` | `--record` and its cap, `run.json` and `next` for a duel, a tournament, a sweep and the AutoDeck, the Lab Query's three answers and its refusals, the one door |
| `tests/tools/test_c1218o_olab_bundle.gd` | `--bundle` and `--replay-bundle`: the switches, a deck written in its exact order, a two-game run's bundles member by member, the MPN record and its headers, the copy of `play_out`, a replay from the zip and from a folder, a bundle from another version, a changed log (exit 5) |
| `tests/tools/test_c1218o_olab_bundle_trust.gd` | a stalled game's bundle and its replay to the same stall, a match's second duel, the bundle `--resume` writes for a game in play and the one an abandoned slice gets, and every untrusted bundle refused by what is wrong: not there, not a zip, no `bundle.json`, a member that lies about its size or comes twice, a wrong field, a profile knob or rules fork this Lab does not know, a missing pack, a deck that does not load |
| `tests/tools/test_c1220_flab_errors.gd` | `--record errors`: the filter, its help and hint; a game made to raise an engine error recorded (its header, `results.json`'s `records.errors`, the report's lines) and a clean one not; sixteen games on four threads, each error counted to its own game; the old filters, logs and keys untouched by an erring game; the cap (five quotes of 300 characters a game, four slots a thread, 100 games listed); threads writing at once; a match's duel; a worker's slice; a bundle that says the error did not come back |
| `tests/tools/test_c1220_flab_errors_child.gd` | `--record errors` with the engine's own errors: a child Godot plays eight games on four threads, four of them raising a real `push_error` or a failed assertion; those four recorded and bundled, the four clean ones not, each error tied to its game, each bundle saying it came back |
| `tools/test_c1220_flab_mcp_record.py` | the MCP server's `lab` tool: `record` is an enum, the Lab's own `RECORD_FILTERS` in order, `errors` passed as `--record errors`, a word it does not know refused with the one it was near |
| `tests/tools/test_lab_resume_2026_09_27.gd` | `--resume`: the checkpoint, the line read back from `run.json`, the games kept and the games played, what is refused beside it |
| `tests/tools/test_c1216r_yai_lab_files.gd` | the robustness campaign of 2026-12-16: a run whose report could not be written resumed from its kept games, a failed run that kept none refused, a decision record written whole or not at all and a run whose record failed (exit 1) finished by `--resume`, the turn search's line in the report and `run.json` |
| `tests/tools/test_referee_2026_09_27.gd` | the referee: hello, decision, refused and result lines, the options per mode, a refused answer asked again, the pipe's ends (EOF, twenty refusals, the turn limit, the decision cap), self-play, a joined table through the client's face, a table by name, the kept game's socket (handshake, token, resume, idle), the doors |
| `tests/tools/test_mcp_2026_09_27.gd` | the MCP server against the real engine: `tools/test_shandalar_mcp.py`'s live half (a deck written and checked, a duel to its end through the pilot, the Lab's plan), and the pins of the door, the release and the pages |
| `tools/test_shandalar_mcp.py` | the MCP server against a fake door: the protocol, the self-describing catalogue, the quoted refusals, the deck files, the path rule, the game session, the pilot, the pins |
| `tools/test_c1218o_olab_mcp_bundle.py` | the MCP server's fence on `--replay-bundle`: a bundle outside the checkout and the workspace, a `user://` path or a climb out refused, a file that is not a bundle refused, a bundle or an unzipped bundle's folder inside passed (a bare name is the workspace's), a deck still a deck; the `lab` tool's `bundle` and `replay_bundle` (its `verdict`, `replay` and exit 0 or 5 read from `replay.json`, the Lab's refusal as the answer, nothing else beside it) and a raw `--replay-bundle` line read as a replay, never as a run |
| `tools/test_auto_deck_cli_sh.py` | the AutoDeck CLI's shell wrapper: `-V` without an engine, exit 3 with no Godot, the exec line |
