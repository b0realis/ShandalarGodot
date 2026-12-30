extends SceneTree
## THE DECK LAB — headless AI-vs-AI deck testing. Run via DeckLab/deck_lab.sh
## (which forwards everything after itself to this script); full manual in
## DeckLab/README.md. Text output only; charts land as SVG files.
##
## Three modes:
##   duel      --deck-a X --deck-b Y           one matchup, N games
##   gauntlet  --deck-a X --gauntlet LIST|DIR  A vs each opponent, N each
##   matrix    --matrix LIST|DIR               round-robin: every pair, N each
##
## Parallelism: games fan out over WorkerThreadPool across all CPU cores
## (cap with --jobs). Each game is an independent MtgGame + two AiPlayers
## seeded as base_seed + game_index, and each thread writes only its own
## slot of a preallocated results array — no locks needed, and a given
## --seed reproduces every game bit-for-bit at any job count.
##
## Elo: unless --no-elo, every run folds its results into the persistent
## text ledger (default decks/ratings.txt — see EloLedger), so a deck's
## rating accumulates across runs.
##
## EVERY DUEL SETTING THE BATTLE-SETUP SCREEN CAN CHOOSE IS REACHABLE FROM
## HERE. That is a rule, not a nicety: a setting only the GUI can set is a
## setting that can only ever be exercised by a human clicking, and this is
## the tool that runs a thousand games. `--lives`, `--ante`, `--names`,
## `--format`, `--group`, `--mulligan`, `--rules` and `--rule` were added
## for that reason; `--seed` was already the same knob as
## `DuelConfig.rng_seed`.
##
## ONE OF THE SETUP SCREEN'S CHOICES IS DELIBERATELY NOT HERE:
##   * `<random deck>` — the Lab is told which decks to compare; picking
##     one at random is the opposite of the question it answers.
##
## `&Best of:` and `Side&board between duels` used to be on that list, with
## the reason that a best-of-N between two FIXED decks is N independent
## duels whose match win rate is a closed-form function of the duel win
## rate this already reports. [AiSideboard] is what made them worth
## wiring: with it the decks are no longer fixed — duel 2 is played with a
## deck chosen against what duel 1 showed — and `--best-of 3 --sideboard
## on` against `--sideboard off` on the same seed is the experiment that
## says whether the heuristic (or the sideboard) is any good.
##
## `--sweep` IS THIS PROJECT'S OWN MEASUREMENT, AS ONE COMMAND. Every AI
## capability docs/ROADMAP.md has measured was measured the same way and
## by hand: the CANDIDATE pair (the knob on seat A, off on seat B), the
## NULL pair (off on both), and a CONTROL pair the knob cannot fire on —
## which has to replay its own null byte for byte, or the delta is not
## the knob's — three runs, one seed, and a table typed up afterwards.
## The sweep runs the three pairs over one seed set, fingerprints every
## game from the engine's own log, prints the table, and exits 4 when the
## control moved. THE SWEEP, before THE TERMINAL at the foot of this
## file, holds it.
##
## DEFAULTS NEVER MOVE. Every flag above defaults to what this script did
## before it existed, because the determinism check — same seed, same
## win/loss split, byte-identical matchups.csv — is how this project proves
## an engine change was safe, and a moved default silently invalidates it.
##
## AND THE OUTPUT HAS TWO CHANNELS, for the same reason. stdout is the
## INSTRUMENT: the report, and byte for byte the text that lands in
## report.txt. stderr is the HUMAN: the banner, the progress bar, warnings
## and hints, decorated only when stderr is a terminal (deck_lab.sh finds
## out and passes DECK_LAB_TTY; see [LabConsole]). So `deck_lab.sh ... >
## run.log 2>&1` — what a script or a measuring agent writes — contains no
## artwork, no bar and no escape code, and nobody has to remember a flag
## for that to be true. The section at the foot of this file holds it.

## `--format` values -> [DeckFormat]'s own names. Short spellings because
## `--format "Tournament (Type 1.5)"` on a command line is a punishment;
## `@DECKTYPES` (`Program/Text.res:890`) spells the same five without the
## parentheses, which is where `type1` / `type1.5` come from.
const FORMAT_FLAGS := {
	"unrestricted": DeckFormat.UNRESTRICTED,
	"wild": DeckFormat.WILD,
	"type1": DeckFormat.RESTRICTED_T1,
	"restricted": DeckFormat.RESTRICTED_T1,
	"type1.5": DeckFormat.TOURNAMENT_T15,
	"tournament": DeckFormat.TOURNAMENT_T15,
	"highlander": DeckFormat.HIGHLANDER,
}

## `--group` values -> [DeckGroups]' headings. One flag per heading, in
## the headings' own order; the five after `planeswalkers` arrived with
## the 2026-09-02 port of every deck group the mtg.wiki page lists
## (`docs/decks-1997.md`, `decks/1997/<group>/`), and `tournament` /
## `extended_community` the same day, when the non-MicroProse decks were
## split three ways (`decks/tournament/`, `decks/community/`,
## `decks/extended_community/`).
const GROUP_FLAGS := {
	"originals": DeckGroups.ORIGINALS,
	"ancients": DeckGroups.ANCIENTS,
	"planeswalkers": DeckGroups.PLANESWALKERS,
	"coyote_tex": DeckGroups.COYOTE_TEX,
	"kevin_bane": DeckGroups.KEVIN_BANE,
	"other": DeckGroups.OTHER,
	"starter": DeckGroups.STARTER,
	"tournament": DeckGroups.TOURNAMENT,
	"community": DeckGroups.COMMUNITY,
	"extended_community": DeckGroups.EXTENDED_COMMUNITY,
	"user": DeckGroups.USER,
}

const HELP := """Deck Lab — headless AI-vs-AI deck testing for Shandalar
========================================================
Plays whole duels with no graphics, on every core the machine has, and
reports each win rate with the interval that says how much of it to
believe. The long-form manual is DeckLab/README.md.

USAGE
  DeckLab/deck_lab.sh --deck-a DECK --deck-b DECK       [options]  (duel)
  DeckLab/deck_lab.sh --deck-a DECK --deck-b random     [options]  (vs the field)
  DeckLab/deck_lab.sh --deck-a DECK --gauntlet LIST|DIR [options]  (gauntlet)
  DeckLab/deck_lab.sh --matrix LIST|DIR                 [options]  (matrix)
  DeckLab/deck_lab.sh --field LIST|DIR|FILE.txt --gauntlet LIST|DIR
                                                        [options]  (tournament)
  DeckLab/deck_lab.sh --deck-a DECK --deck-b DECK --sweep KNOB=V1,V2
                      --control-deck-a DECK --control-deck-b DECK  (sweep)
  DeckLab/deck_lab.sh --resume OUT                                (resume)
  DeckLab/deck_lab.sh -h | --help
  DeckLab/deck_lab.sh -V | --version

QUICK START — copy one of these
  # my brew against one known deck, two minutes, nothing recorded
  DeckLab/deck_lab.sh --deck-a decks/my_brew.deck \\
                      --deck-b decks/big_green.deck --games 200 --no-elo

  # my brew against the five shipped styles, one number per opponent
  DeckLab/deck_lab.sh --deck-a decks/my_brew.deck --gauntlet decks/ --games 1000

  # the whole shipped gauntlet against itself, with a heatmap
  DeckLab/deck_lab.sh --matrix decks/ --games 2000

  # a folder of brews, each against the 43 tournament decks, ranked
  DeckLab/deck_lab.sh --field mine/ --gauntlet decks/ --group tournament \\
                      --games 20 --no-elo

DECK ARGUMENTS ARE PATHS, NOT DECK NAMES
  `--deck-a decks/big_green.deck`, not `--deck-a "Big Green"`. A path is
  tried as typed and then under decks/, so `--deck-a big_green.deck`
  works too; a name that matches no file is refused with a list of the
  decks it looked most like. `ls decks/` is the shipped five.

  DECK is a .deck/.dec file — the community (Dojo/Apprentice) format:
  '4 Lightning Bolt' lines, '//' comments, '4x' counts, 'SB:' sideboard
  lines — or an ORIGINAL MicroProse .dck file (used interchangeably;
  convert between them with ./tools/deck_convert.sh). Sideboards parse and
  validate; the AI only SWAPS with them in a best-of-N match with
  `--sideboard on` (see DUEL SETTINGS). LIST is comma-separated deck
  files; DIR is a directory whose *.deck/*.dec/*.dck files become the
  pool (see --group for the 300+ decks filed in its subfolders).

  The literal word `random` may be given instead of a path, for either
  side. It is the setup screen's own `<random deck>` entry: a REAL deck
  drawn from the pool, freshly per game, so `--deck-b random --games 500`
  is 500 games against the field rather than 500 against one opponent.
  `--deck-pool` says what the field is; the draw is seeded, so a run
  replays which decks it was dealt. Only one side may be random.

MODES
  duel      A vs B, --games N.
  gauntlet  A vs each opponent deck, --games N per matchup, plus A's
            record across the whole gauntlet.
  matrix    every deck vs every other deck (round robin), --games N per
            pair, plus a standings table and a win-rate heatmap
            (matrix.svg).
  tournament  ONE OR MANY decks under test (--field) against ONE OR MANY
            defined opponents (--gauntlet or --deck-b): every field deck
            plays every gauntlet deck, --games N per matchup, and the
            report RANKS THE FIELD by its record over the whole gauntlet
            — a gauntlet run for each field deck, in one run, with one
            standings table. This is how a folder of brews (or the
            AutoDeck CLI's thousand mined decks) is measured against the
            decks that are known to be good. It writes standings.csv
            (every field deck, ranked) and top.txt (the best N, one path
            per line — a FILE.txt that --field takes for the next round),
            and never touches the Elo ledger. See TOURNAMENTS below.

OPTIONS
  --deck-a DECK       The deck under test (duel/gauntlet modes).
  --deck-b DECK       Single opponent (duel mode).
  --gauntlet LIST|DIR Opponent pool (gauntlet mode).
  --deck-pool LIST|DIR What `random` draws from (default: decks/). The
                      deck under test is excluded, and --group narrows it
                      the same way it narrows --gauntlet.
  --matrix LIST|DIR   Round-robin pool of >= 2 decks (matrix mode).
  --field LIST|DIR|FILE.txt
                      The decks under test, in tournament mode: one deck,
                      a comma-separated list, a folder, or a text file
                      naming one deck per line (`#` comments; a relative
                      name is read beside the file — the AutoDeck CLI's
                      decklist.txt and a previous run's top.txt both
                      qualify). A folder is taken WHOLE: --group narrows
                      the gauntlet, never the field. Replaces --deck-a;
                      needs --gauntlet or --deck-b; `random` is refused
                      on either side.
  --top N             Tournament mode: how many of the field's best the
                      report details and top.txt lists (default 10).
  --games N           Games per matchup (default 1000). See HOW MANY
                      GAMES DO I NEED below — it is the flag that decides
                      whether the answer means anything.
  --seed N            Base RNG seed (default 1, 0 or more). Same seed +
                      same decks = identical results, regardless of
                      --jobs. Quote it whenever you quote a number.
  --jobs N            Worker threads INSIDE one process (default 4).
                      More is not faster: a game costs its thread more
                      the more threads play beside it, so four threads
                      play 1.4 to 1.7 times as many games as one
                      (2026-12-16: 2.1 games/s on 1, 3.2 to 3.6 on 3 or
                      4), and past four it gets slower: Godot looks
                      every object up through one lock for the whole
                      process, and the threads queue on it. --jobs 0
                      uses the default min(4, cores).
  --procs N           Separate worker PROCESSES (default 8 once a run is
                      32 games or more, big enough to pay for starting
                      them; 1 turns it off). This is where the speed is:
                      processes share no lock and do not slow each other
                      down the way threads do, and a fanned-out run
                      writes the same matchups.csv byte for byte. Each
                      process is a whole engine holding
                      the card pool, about 700 MB at its peak
                      (2026-12-16), so the default stops at eight, at
                      the cores, and at what half the free memory
                      holds; a number is taken at its word. A worker
                      that dies is replaced by a fresh one for the same
                      slice (three in all); a slice no worker can finish
                      stops the run, naming the game and the line that
                      plays it alone.
  --profile-a NAME    AI skill piloting deck A / the row deck:
  --profile-b NAME    apprentice|magician|sorcerer|wizard (default wizard
                      both — skill-neutral deck comparison). A preset may
                      carry knob overrides, `wizard:pays_sacrifices=off`,
                      which is how one capability is measured against its
                      own null: the candidate on seat A, the same preset
                      with the knob off on seat B, same seeds.
                      Separate challenge: `unfair` = Wizard + current-hand
                      knowledge. Always unrated; excluded from fair sweeps.
  --packs LIST        The card packs the engine loads for this run: `all`
                      for every pack it finds, `none` for the base cards
                      alone, or pack ids, `pack-3,pack-7` (`3,7` works).
                      Default: none — the base cards alone, whatever
                      packs the game has switched on, so a run plays the
                      same games on every machine; a deck that needs a
                      pack is refused with the --packs that plays it.
                      The switch never writes the game's settings; it
                      holds for the one run, workers included. A pack
                      that is not found is refused with where it was
                      looked for. The report's settings line names the
                      packs in force, since a deck of Ice Age cards is
                      not the same experiment as one without them.
  --out DIR           Output directory (default DeckLab/results/run_<stamp>,
                      printed before the run starts; a relative DIR is
                      under the project root, where the shell runs; a
                      DIR that holds an older run is written over).
  --no-svg            Skip chart generation.
  --no-elo            Do NOT update the Elo ledger. Use it for every rerun
                      and experiment: a repeated seed re-counts the same
                      games into a deck's lifetime record.
  --elo-file PATH     Ledger location (default decks/ratings.txt).
  --quiet             No banner, no progress bar; the report still prints.
                      (Both are already silent when stderr is not a
                      terminal.)
  --no-banner         Keep the progress bar, drop the artwork. Or export
                      DECK_LAB_NO_BANNER=1 once and forget it.
  --dry-run           Load the decks, run every check the run would, then
                      print THE PLAN as JSON on stdout and stop: mode,
                      decks, matchups, games, seed, threads, processes,
                      packs, pilots, where the files would go, and a
                      clock estimate labelled as the guess it is. No
                      folder is made and no game played. Exit 0.
  --progress MODE     Where the progress goes, and in what shape:
                        auto  the default — a bar that redraws itself
                              when stderr is a terminal, one heartbeat
                              line a minute when stderr is a log
                        bar   the redrawing bar, whatever stderr is
                        log   the heartbeat lines, whatever stderr is:
                              they ACCUMULATE, so a long sweep leaves a
                              record of itself instead of one line that
                              erases itself 14,000 times
                        off   no progress at all; the banner stays
                        json  for a program: one JSON line a second on
                              stderr, {"progress": {done, total, unit,
                              elapsed}} (the MCP server's progress)
                      --quiet is exactly --no-banner --progress off, and
                      an explicit --progress wins over it.
  --record FILTER     Keep THE ENGINE'S OWN LOG of some games, one text
                      file each under OUT/records/: `losses` for every
                      game deck A (the row deck) lost, `stalls` for every
                      game nobody finished, `all` for every game,
                      `errors` for every game whose play raised an engine
                      error (a SCRIPT ERROR, a push_error, a failed
                      assertion) on whichever thread or worker played it:
                      its header adds `# errors: N` and the first error,
                      and the report and results.json name those games
                      (with --bundle, each bundle's second play says
                      whether the error came back). The file is named
                      for the matchup, the seed and the outcome
                      (pair0_seed7_a_lost.log) and opens with `#` lines
                      naming the decks, who played first and how it
                      ended; the rest is what the game did, turn by
                      turn — the thing to read when a deck loses and the
                      win rate cannot say why.
  --record-max N      At most N such files per run (default 50; 0 = no
                      cap). Which games land under the cap is whichever
                      finished first — the seed in the name says which
                      game each one was, so `--deck-a A --deck-b B --seed
                      S --games 1` replays it.
  --bundle            With --record: beside each game log, a REPORT
                      BUNDLE that somebody else can play again on their
                      own machine — OUT/records/<the log's name>.zip:
                      the log, both decks' exact lists, the seed, the
                      rules (every switch), both pilots' AI settings,
                      the game, Godot and card-pack versions, the stall
                      or failure and where the game stood, its MPN
                      record and a README.txt that says how to replay
                      it. After the run each such game is played once
                      more, alone, for its record and to check that it
                      replays. Without --record it records the stalls
                      (--record stalls). A game that was in play when a
                      run crashed gets a bundle from --resume.
  --replay-bundle PATH
                      Play the game in a bundle (the .zip, or the folder
                      it was unzipped to) again and say whether it went
                      the same way: the same result and the same log,
                      line for line. A bundle from another version, other
                      sources or other card packs says so. Takes only
                      --out DIR (the replay's replay.json, game.log and
                      game.mpn), --quiet and --no-banner; a wrapper's
                      --procs, --jobs, --no-elo are let be.
  --export-decisions DIR
                      Training data for a decision model: one JSON line
                      per decision a computer seat made — its own view of
                      the table (never the other hand), every legal option
                      it had, what it picked and how the game ended for
                      it — one DIR/pair0_seed7.jsonl file a game, opening
                      with a header line that documents every field
                      (DeckLab/decision_export.gd). The pilots are the
                      teachers: --profile-a/-b, wizard unless told. Off,
                      nothing is built and a seeded run is what it was.
  --cards             WHICH CARDS THE WON GAMES HAD. Each seat's kept
                      opening hand, its later draws and what it cast or
                      played (with the turn of the first time) are
                      counted, and the run writes cards.csv: one row per
                      card of each deck of each matchup, with the deck's
                      win rate in the games where the card was in the
                      opening hand, seen at all, never seen and played,
                      and the median turn it was first played. The
                      report gains the same table for the deck under
                      test; a --sweep's cards.csv has it per arm, and its
                      games.csv gains six cells a game (a_opening,
                      a_drawn, a_played and the same for b: Name*copies,
                      Name*times@turn, joined by |). A gauntlet adds the
                      deck's table over all its opponents, a tournament
                      writes one table per deck over everybody it played,
                      a match (--best-of) counts its duels. The games are
                      the same games; off, nothing is counted and every
                      file is what it was.
  --resume OUT        Finish a run that was interrupted. OUT is the
                      folder of a run whose run.json says `exit: null`
                      (a run writes it before its first game); the line
                      that started the run is read back from there, the
                      games its checkpoint.jsonl already holds are kept,
                      the rest are played, and the report is written as
                      if nothing had happened. Takes no other switch
                      but --quiet, --no-banner, --progress, --procs and
                      --jobs, which say how it prints and where it
                      plays, never which games. If the run stopped with
                      games in play, it names them and the line that
                      plays each alone.
  -h, --help          This text.
  -V, --version       The project's version, one line on stdout. Answered
                      by deck_lab.sh itself; no engine is started.

DUEL SETTINGS (everything the battle-setup screen can choose)
  --lives A,B         Starting life per seat (default 20,20). One number
                      sets both.
  --ante N            Stake N cards each before the deal — the original's
                      `&Ante` (default 0, i.e. not for ante, so nothing
                      programmatic loses a card it did not ask to).
  --names A,B         Seat names in the log (default SeatZero,SeatOne).
  --format NAME       Require a deck format: unrestricted | wild |
                      type1 | type1.5 | highlander. A deck that does not
                      meet it FAILS AT PARSE TIME, naming the card.
  --group NAME        Keep only decks of one group when a DIR is expanded:
                      originals | ancients | planeswalkers | coyote_tex |
                      kevin_bane | other | starter | tournament |
                      community | extended_community | user — or `all`,
                      every group at once.
                      With --group set, a DIR is walked INTO its
                      subfolders (decks/1997/<group>/, decks/tournament/,
                      decks/community/, decks/extended_community/);
                      without it a DIR is its own files only, so the
                      default field stays the five starter decks. So
                      `--gauntlet decks/ --group all` is the whole
                      library, every deck the Lab can play. A DIR deck
                      that holds proxies is skipped with a note on stderr
                      (a named file is never skipped); with --packs all
                      the pack decks stop being proxies.
  --mulligan on|off   Offer the mulligan before turn 1 — the Paris one,
                      each seat keeping or redrawing one card fewer until
                      it keeps, judged by its pilot (AiProfile.mulligans)
                      (default ON since 2026-10-28, as every real duel
                      offers it; `off` plays the sevens as dealt, which
                      is what a run before that date did — see
                      DeckLab/README.md).
  --best-of N         The original's `&Best of:` — play MATCHES of up to N
                      duels instead of single duels, N = 1, 3 or 5
                      (default 0 = `&Free play`, one duel; 1 is the
                      gauntlet's `Best of &One`, a match that keeps a
                      record where free play keeps none). --games counts
                      matches, and every reported figure is a MATCH
                      figure. The loser of a duel is on the play in the
                      next one.
  --sideboard on|off  `Side&board between duels`: let each AI seat swap
                      cards with its own sideboard between the duels of a
                      match, judged only on what it SAW the opponent play
                      (engine/ai/ai_sideboard.gd). Needs --best-of 3 or 5;
                      default off. How many cards a seat may move is the
                      AI profile's own `sideboard_swaps`, so
                      --profile-a/--profile-b change this too, and
                      apprentice never sideboards at all.
  --rules NAME        modern_mana_burn | modern | fifth (default
                      modern_mana_burn: the table a player's own duel
                      starts at — modern rules, mana burn on). `modern`
                      turns mana burn off; `fifth` turns every rules fork
                      to the 1997 answer, so a whole pool can be replayed
                      under the ruleset the original played.
  --rule KEY=on|off   Override one fork on top of --rules. Repeatable.
                      Keys: mana_burn, attackers_revocable,
                      tapped_artifacts_stop, life_checked_at_phase_end,
                      pool_empties_on_attack, damage_prevention_window,
                      free_damage_assignment, damage_effects_fixed_order,
                      sacrifice_clauses_wait, modern_legend_rule (both
                      off under every preset), delayed_effects_at_once,
                      earthbind_always_grounds, potential_draws (a
                      person's seat only: the Lab's computer seats
                      draw at once under either answer),
                      no_window_after_combat_damage (off under every
                      preset) and shields_before_damage_effects (on
                      under every preset).

THE SWEEP (measuring one AI knob the way this project measures every one)
  --sweep KNOB=V1,V2,.. Play the three-pair measurement for one AI profile
                      knob (engine/ai/ai_profile.gd) in one run, over one
                      seed set. For each value: the CANDIDATE pair, deck A
                      piloted with the knob at that value against deck B
                      with it at the null. Once: the NULL pair, both seats
                      at the null. And for each value the CONTROL pair —
                      two decks the knob cannot fire on — candidate against
                      null, which must replay the control's own null run
                      GAME FOR GAME: every game is fingerprinted from the
                      engine's log, and a control that moved means the
                      knob fired where it cannot or the run is not seeded,
                      so the deltas are not a measurement. One report:
                      per matchup, a row per value with the win rate, its
                      interval and the delta against the null; then the
                      control's verdict per value, PASS or FAIL with the
                      first game that differed. Needs --deck-a/--deck-b or
                      --gauntlet, never writes the Elo ledger, and does
                      not combine with --matrix or `random`.
  --null VALUE        The knob's null. Default: off for a boolean knob, the
                      preset's own value for a number.
  --control-deck-a DECK  The control pair. Both are required with --sweep,
  --control-deck-b DECK  and mean nothing without it.

TOURNAMENTS (one or many decks vs the decks that are known to be good)
  The question "is this deck any good?" is answered by playing it
  against defined good decks, and the question "which of THESE decks is
  any good?" is the same question asked of a list. Both are --field:

    # one deck vs one known deck (a duel, but ranked and unrated)
    --field decks/my_brew.deck --deck-b decks/tournament/necro.deck
    # one deck vs the tournament group (a gauntlet, unrated)
    --field decks/my_brew.deck --gauntlet decks/ --group tournament
    # a folder of decks vs a list of good decks
    --field mine/ --gauntlet decks/big_green.deck,decks/tournament/necro.deck
    # a thousand mined decks vs the whole library, in two rounds
    DeckLab/auto_deck_cli.sh --out mine --count 1000 --colors random \\
                             --packs all --sets every
    DeckLab/deck_lab.sh --field mine/ --gauntlet decks/ --group tournament \\
                        --games 10 --packs all --no-elo --top 30 --out round1
    DeckLab/deck_lab.sh --field round1/top.txt --gauntlet decks/ --group all \\
                        --games 50 --packs all --no-elo --top 30 --out round2

  The report has one line per FIELD deck (its record over the whole
  gauntlet, with the interval), one per GAUNTLET deck (its record
  against the whole field — the good decks, ranked by how hard they
  were), and for the best --top N field decks the opponents they beat
  and lost to most. The per-matchup figures are in matchups.csv, not
  in the report: a thousand decks against forty-three is 43,000 lines.
  A field deck that is also in the gauntlet does not play itself.
  Nothing is rated: a tournament is a measurement of the field, and a
  seed replayed into the ledger would count the same games twice — so
  --no-elo is implied, and the report says so.

HOW MANY GAMES DO I NEED
  Every win rate is printed with its Wilson 95% interval, and THE
  INTERVAL, NOT THE PERCENTAGE, is what you may quote. At an even win
  rate, per matchup:

       games      95% interval     the smallest edge it can see
         100        +-9.6 points     60/40
         200        +-6.9 points     57/43
         500        +-4.4 points     54/46
       1,000        +-3.1 points     53/47
      10,000        +-1.0 point      51/49

  So a 200-game run reading 44.0% has NOT found a worse deck: 50% is
  inside [37.3%, 50.9%]. Each run says in words how many of its matchups
  are DECIDED (interval clear of 50%) and how many are still even —
  believe that line rather than the headline percentage. Comparing two
  runs means the same --seed, decks, profiles, duel settings and engine;
  anything else is a different experiment.

WHAT GOES WHERE
  stdout   the run's plan, the report (byte for byte the text that lands
           in report.txt) and the line naming the files written. Never
           anything decorative, and never an escape code.
  stderr   the banner, the progress bar, warnings, errors and hints —
           and the first two not at all when stderr is not a terminal.
           So `deck_lab.sh ... > run.log` keeps the log clean with the
           banner still on screen, and `... > run.log 2>&1`, which is
           what a script writes, gets no decoration anywhere.
  --out    report.txt, results.json, matchups.csv — always.
           winrates.svg, turns.svg — duel/gauntlet (unless --no-svg).
           matrix.svg             — matrix mode (unless --no-svg).
           report.txt, sweep.json, sweep.csv, games.csv — a --sweep
                                  (the last is every game's fingerprint).
           cards.csv              — with --cards, in every mode.
           records/               — with --record, a log a game; with
                                  --bundle, a .zip bundle beside each.
           The Elo ledger lives at --elo-file and persists across runs.

EXIT CODES
  0  the run finished and every output file was written
  1  the run broke (a worker thread stopped, a file could not be written)
  2  the command line was wrong (bad flag, missing or illegal deck)
  3  no Godot binary (deck_lab.sh; set GODOT=/path/to/godot)
  4  a --sweep ran to the end, but its control pair did not replay the
     null game for game — the report says which game moved first
  5  --replay-bundle played the game, and it went another way than the
     bundle's — the report says where, and whether that was to be
     expected (0 is the same result and the same log)
  A refusal before any game (every 2, and the 1 of an --out that cannot
  be written) also prints ONE line of JSON on stdout — {"error": {"exit",
  "kind", "message", "flag", "suggestions", ...}} — so a program driving
  the tool reads that and the exit code, not the prose (AGENTS.md).

ENVIRONMENT
  GODOT               Which Godot to run (default ../tools/godot, then PATH).
  SHANDALAR_PACK_N    Where Pack N's ZIP is, when it is not in the game's
                      card-pack folder or beside the checkout.
  NO_COLOR            Set to anything: never colour the output.
  DECK_LAB_NO_BANNER  Set to 1: never print the banner.
  SHANDALAR_NO_BANNER Set to 1: the same for every tool of the project.
  SHANDALAR_LOG_FILE  Where the engine writes its own log (Godot's
                      --log-file), instead of the game's user://logs/.

EXAMPLES
  DeckLab/deck_lab.sh --deck-a white_knights.deck --deck-b big_green.deck --games 10000
  DeckLab/deck_lab.sh --deck-a my_brew.deck --gauntlet decks/ --games 10000
  DeckLab/deck_lab.sh --deck-a my_brew.deck --gauntlet decks/ --group originals --games 1000
  DeckLab/deck_lab.sh --matrix decks/ --games 2000
  DeckLab/deck_lab.sh --deck-a a.deck --deck-b b.deck --profile-b apprentice --no-elo
  DeckLab/deck_lab.sh --deck-a my_brew.deck --deck-b random --games 2000
  DeckLab/deck_lab.sh --deck-a my_brew.deck --deck-b random --deck-pool tier1/ --games 2000
  DeckLab/deck_lab.sh --field mined/ --gauntlet decks/ --group tournament --packs all --games 10 --no-elo
  DeckLab/deck_lab.sh --deck-a a.deck --deck-b b.deck --best-of 3 --sideboard on --no-elo
  DeckLab/deck_lab.sh --deck-a decks/1997/ancients/dracur.deck --deck-b big_green.deck \\
                      --sweep pays_sacrifices=on --control-deck-a big_green.deck \\
                      --control-deck-b white_knights.deck --seed 11 --games 2000
"""

const PROFILES := ["apprentice", "magician", "sorcerer", "wizard"]
## Challenge token is deliberately outside the four fair profiles.
const UNFAIR := "unfair"

## THE FIELD — `--deck-b random` (DeckLab/README.md). The setup screen's
## `<random deck>` row is the same idea in the GUI, and this is
## deliberately the same MECHANISM and not a second one: the pick runs
## through the setup screen's `random_deck_path`, which is static and
## RNG-injected precisely so both callers share it. A CLI value cannot be
## the GUI's own `<random deck>` string (a shell eats the angle brackets),
## so the TOKEN is the bare word and the REPORTS use the GUI's label.
##
## THE SCREEN BY PATH, NOT BY CLASS (campaign 2026-12-16): naming the
## setup screen's class compiled it — a Control, and seven game scripts
## no other part of a run compiles — into every Lab process before
## `_main`, for the one static function a `random` run asks ([method
## setup_screen]). The label is its constant's text, pinned equal by
## tests/tools/test_lab_sources_2026_12_16.gd.
const RANDOM_TOKEN := "random"
const RANDOM_LABEL := "<random deck>"
const SETUP_SCREEN := "res://game/setup_screen.gd"


## The setup screen's script, loaded when a `random` run deals its field
## (on the main thread, before the games) and never otherwise.
static func setup_screen() -> GDScript:
	return load(SETUP_SCREEN)
## Where the field comes from when `--deck-pool` is not given.
const DEFAULT_POOL := "res://decks/"


## Is this deck argument the field rather than a path? Case-insensitive,
## because `--deck-b Random` is obviously the same request.
static func is_random(deck_arg: String) -> bool:
	return deck_arg.to_lower() == RANDOM_TOKEN


## The file names of every deck named on the command line — the decks
## under test, which the field must not contain.
static func decks_under_test(opts: Dictionary) -> PackedStringArray:
	var named := PackedStringArray()
	if not is_random(opts.deck_a):
		named.append(String(opts.deck_a).get_file())
	for opponent in opts.opponents:
		if not is_random(opponent):
			named.append(String(opponent).get_file())
	return named


## WHAT A TOURNAMENT REFUSES, in one place so the parser and the tests
## read the same list. "" when `--field` is well formed. A tournament is
## the decks under test (--field) against the defined opponents
## (--gauntlet or --deck-b) and nothing else: no --deck-a (the field IS
## the deck-a side), no `random` (the opponents are DEFINED good decks,
## that is the point), no --deck-pool, no --sweep.
static func tournament_options_error(opts: Dictionary) -> String:
	if opts.deck_a != "":
		return "--field replaces --deck-a: the field is the decks under test, and every one of them is deck A"
	if opts.opponents.is_empty():
		return "--field needs the decks to play against: --gauntlet LIST|DIR or --deck-b DECK"
	for spec in opts.field_specs:
		if is_random(spec):
			return "--field does not take `%s`: name the decks under test" % RANDOM_TOKEN
	for opponent in opts.opponents:
		if is_random(opponent):
			return "a tournament's opponents are DEFINED decks, so `%s` is refused; name them with --gauntlet or --deck-b" % RANDOM_TOKEN
	if opts.deck_pool != "":
		return "--deck-pool only means something with a `%s` deck, which a tournament refuses" % RANDOM_TOKEN
	# (`--sweep` is refused by [method sweep_options_error], which the
	# parser asks first.)
	return ""


## NO DECK UNDER TEST IS IN ITS OWN FIELD, whichever side it sits on.
## `_expand_pool` can only drop one name (that is `--gauntlet`'s own
## exclusion, and it drops `--deck-a`), so with `--deck-a random` the deck
## to drop is on the OTHER side — which is how `Blue Skies vs the field`
## first measured Blue Skies against a field containing Blue Skies.
## Filtering by file name here holds in both directions, and for a
## `--gauntlet` list too.
static func without_decks_under_test(paths: Array,
		named: PackedStringArray) -> Array:
	var out: Array = []
	for path in paths:
		if not named.has(String(path).get_file()):
			out.append(path)
	return out


## WHOSE WIN RATE the per-deck breakdown's column is.
## [method SimStats.summarize] always reports the pair's ROW deck, so when
## the field is the row the number belongs to the deck on the line, and
## when it is the column it belongs to the deck under test. Saying
## "<A>'s win rate against each" in both cases printed every figure
## inverted for `--deck-a random`.
static func field_caption(field_is_row: bool, against: String) -> String:
	if field_is_row:
		return "each deck's win rate against %s" % against
	return "%s's win rate against each" % against

var _tasks: Array = []      # per-game work orders
var _results: Array = []    # per-game records, index-matched to _tasks
## Games finished, for the progress bar. Written by every worker thread
## under [member _progress_lock] and read by the main thread — the run's
## only shared mutable state besides the results array, and deliberately
## something no result is computed from.
var _games_done := 0
var _progress_lock := Mutex.new()
## Terminal chrome (see the section at the foot of this file).
var _quiet := false
var _banner_wanted := true
var _progress_open := false
var _last_logged := 0.0
## Resolved once in [method _main] from `--progress`, `--quiet` and
## whether stderr is a terminal; one of [constant PROGRESS_MODES].
var _progress_mode := PROGRESS_AUTO
## How much longer this run has — a measured rate rather than the run's
## average so far. Fed one sample per progress tick; see [LabEta].
var _eta := LabEta.new()
## The duel settings, resolved once and READ ONLY by the worker threads
## (which write nothing but their own results slot, so this stays as
## lock-free as the rest of the run).
var _duel_opts: Dictionary = {}
## THE REFUSAL AND THE PLAN AS DATA (2026-09-27): what the one JSON line
## on stdout said, kept for a test to read where a shell reads the line
## — `last_error` after a run that stopped before it played, `last_plan`
## after a `--dry-run` ([method _refuse], [method _plan]).
var last_error: Dictionary = {}
var last_plan: Dictionary = {}
## Which file each loaded deck came from (a [DeckList] keeps its name,
## not its path), for the plan's `file` column.
var _deck_files: Dictionary = {}


func _initialize() -> void:
	var code := exit_code_of(_main(OS.get_cmdline_user_args()))
	# THE RUN IS OVER BEFORE THE AUTOLOADS ARE READY (smoothness campaign
	# 2026-12-16, slab-2): Godot calls their `_ready` after this returns, on
	# the way out, and CardPacks then scanned the card folder and built the
	# whole card pool again for nobody — 0.3 s at the end of every Lab
	# process and worker, 3.4 s with the packs on, 11 s while their seals
	# were new. Told the run is done, it does neither.
	set_meta(PacksScript.TOOL_DONE_META, true)
	quit(code)


## `_main` is typed `-> int`, but a runtime error inside it (a nil in
## the aggregation, a record a worker never wrote) unwinds it to NULL,
## and `var code := _main()` then held a 0 — a crashed run that exited 0
## and looked like a clean one. Null is exit 1.
static func exit_code_of(main_result: Variant) -> int:
	if main_result == null:
		printerr("deck_lab: the run stopped on an error (see above); no result")
		return 1
	return int(main_result)


## How many of the per-game slots a worker thread never filled. An error
## on a worker aborts `_run_one_game` before it writes `_results[index]`,
## and `SimStats.summarize` then threw on the null — which is one way
## `_main` unwound to a null exit code.
static func missing_records(results: Array) -> int:
	var missing := 0
	for record in results:
		if record == null:
			missing += 1
	return missing


## A run that stops before it plays says why twice: in prose on stderr
## (here, unless the caller [param said] it already, with more lines
## than one) and as ONE line of JSON on stdout, so a program driving the
## tool has the exit code and the reason without parsing the prose. See
## [method LabConsole.error_line] for the line's keys. Returns
## [param exit] so a site reads `return _refuse(2, ...)`.
func _refuse(exit: int, message: String, detail: Dictionary = {}, said := false) -> int:
	if not said:
		printerr("deck_lab: %s" % message)
	last_error = LabConsole.error_record("deck_lab", exit, message, detail)
	print(JSON.stringify({"error": last_error}))
	return exit


## `--dry-run`: the plan on stdout as JSON and nothing played, nothing
## made — see [method LabConsole.plan_line].
func _plan(plan: Dictionary) -> int:
	last_plan = plan
	last_plan["dry_run"] = true
	print(LabConsole.plan_line(plan))
	return 0


func _main(argv: PackedStringArray) -> int:
	# THE WORKER ENTRY, first and silent. A fanned-out run re-invokes this
	# same script once per slice; the child reads a task list, plays it,
	# writes the records back and exits. It never parses the real options,
	# never prints and never writes a report — the PARENT still does all
	# of the aggregation, which is what keeps a fanned-out run identical
	# to an in-process one.
	if argv.size() >= 3 and argv[0] == WORKER_FLAG:
		# The fourth argument (the heartbeat file) is OPTIONAL, so a
		# parent from an older tree — or the shipped game's own
		# `--deck-lab` route, which passes the arguments through — still
		# starts a worker that plays its slice and says nothing.
		return _run_worker(argv[1], argv[2],
			argv[3] if argv.size() >= 4 else "")
	# THE RESUME (2026-09-27), before anything else is read: the folder's
	# own run.json holds the line that started the run, so `--resume OUT`
	# is the whole command — anything typed beside it would be a second
	# opinion on that line, which is refused rather than merged.
	# THE CHROME RIDES ALONG (2026-10-03): `--quiet`, `--no-banner` and
	# `--progress MODE` say how a run PRINTS, not which games it plays, so
	# they are taken beside `--resume` (before or after it) and applied to
	# the resumed run without entering its recorded line. The MCP server's
	# `lab_resume` sends --quiet, and was refused every time.
	var resume_at := argv.find("--resume")
	if resume_at >= 0:
		var line := PackedStringArray()
		var chrome := PackedStringArray()
		var i := 0
		while i < argv.size():
			var word := String(argv[i])
			if word in ["--quiet", "--no-banner"]:
				chrome.append(word)
			# `--procs` and `--jobs` too (campaign 2026-12-16): they say
			# WHERE a run plays — the games are the same at any count — and
			# a run interrupted on one machine may be finished on a smaller
			# one (or through a wrapper that always passes them).
			elif word in ["--progress", "--procs", "--jobs"] and i + 1 < argv.size():
				chrome.append_array(PackedStringArray([word, argv[i + 1]]))
				i += 1
			else:
				line.append(word)
			i += 1
		if line.size() == 1:
			return _refuse(2, "--resume needs a value  (%s)" % FLAG_HINTS["--resume"],
				{"kind": "option", "flag": "--resume"})
		if line.size() != 2 or line[0] != "--resume":
			return _refuse(2, "--resume takes only the run's folder (and --quiet, --no-banner, --progress, --procs or --jobs) — the line that started it is in its %s" % RUN_JSON,
				{"kind": "option", "flag": "--resume"})
		_resume_chrome = chrome
		return _resume(line[1])
	# THE REPORT BUNDLE'S REPLAY (2026-12-18), before anything else is
	# read, like the resume: the bundle holds the line, the packs and the
	# decks, and anything typed beside it but --out and the chrome would
	# be a second opinion on the game.
	if argv.has("--replay-bundle"):
		return _replay_bundle_line(argv)
	# THE CARD PACKS GO ON BEFORE THE PARSER RUNS (2026-09-25), the way
	# `--group` is read first: a folder given to --gauntlet or --matrix is
	# expanded as it is parsed, and a deck of Ice Age cards is a deck of
	# proxies until the pack is in the registry. A bad value is left for
	# the parser to refuse, with its own wording; the last of two is the
	# one the parser keeps, so it is the one that goes on.
	_argv = argv
	_run_started = int(Time.get_unix_time_from_system())
	if _resume_dir == "" or _run_id == "":
		_run_id = "%d-%d-%d" % [_run_started, OS.get_process_id(), Time.get_ticks_usec()]
	var packs_at := argv.rfind("--packs")
	if packs_at >= 0 and packs_at + 1 < argv.size():
		var chosen := parse_packs(argv[packs_at + 1], available_packs())
		if not chosen.has("error"):
			var refusal := enable_packs(chosen.ids)
			if refusal != "":
				return _refuse(2, refusal, {"kind": "packs"})
			_packs_in_force = chosen.ids
	if _packs_in_force == null:
		var refusal := base_cards_by_default()
		if refusal != "":
			return _refuse(2, refusal, {"kind": "packs"})
	var opts := _parse_args(argv + _resume_chrome)
	_rules_in_force = String(opts.get("rules", RulesOptions.DEFAULT_PRESET))
	_mulligan_in_force = bool(opts.get("mulligan", true))
	_quiet = bool(opts.get("quiet", false))
	_banner_wanted = not bool(opts.get("no_banner", false)) \
		and OS.get_environment(LabConsole.NO_BANNER_ENV) != "1"
	_progress_mode = progress_mode(opts)
	if opts.has("help"):
		_banner()
		# THE HELP GOES TO stdout, the banner to stderr: `deck_lab.sh
		# --help | less` is then the switch reference and nothing else.
		print(HELP)
		return 0
	if opts.has("error"):
		# NO ARTWORK ON A FAILURE. Somebody who mistyped a flag wants the
		# refusal and the way out of it, on the first line, not a logo.
		printerr("deck_lab: %s" % opts.error)
		_usage_hint(argv.is_empty())
		var detail := {"kind": "option"}
		if not (opts.get("suggestions", []) as Array).is_empty():
			detail["suggestions"] = opts.suggestions
		return _refuse(2, opts.error, detail, true)
	_banner()

	CardRegistry.ensure_loaded()
	# ---- load the deck pool and build the pair list per mode ----
	var decks: Array[DeckList] = []
	var pairs: Array = []   # [row_deck_index, col_deck_index]
	# THE FIELD: which slot of `decks` is the `<random deck>` placeholder
	# (-1 for none), and the real decks it draws from.
	var random_index := -1
	var field: Array[DeckList] = []
	## Index-matched to [code]field[/code]. The pick is made on the PATHS
	## because they are unique by construction and two deck FILES may
	## carry the same `name:`.
	var field_paths: Array[String] = []
	## THE TOURNAMENT'S TWO SIDES, as counts into `decks`: the first
	## `contestants` entries are the field, the rest the gauntlet.
	var contestants := 0
	if not opts.field.is_empty():
		# THE FIELD FIRST, THEN THE GAUNTLET, every deck loaded before a
		# game is played; a pair for every field deck against every
		# gauntlet deck, except a deck against its own file.
		for deck_path in opts.field:
			var deck := _load_deck(deck_path, opts.format)
			if deck == null:
				return 2
			decks.append(deck)
			# RESOLVED, not as typed: top.txt names these decks for the
			# next round, and `big_green.deck` beside a top.txt in an
			# output folder is not a deck.
			field_paths.append(resolved_deck_path(deck_path))
		contestants = decks.size()
		var opponent_paths: Array[String] = []
		for deck_path in opts.opponents:
			var deck := _load_deck(deck_path, opts.format)
			if deck == null:
				return 2
			decks.append(deck)
			opponent_paths.append(deck_path)
		for i in contestants:
			for j in opponent_paths.size():
				if field_paths[i].get_file() != opponent_paths[j].get_file():
					pairs.append([i, contestants + j])
		if pairs.is_empty():
			return _refuse(2, "the field and the gauntlet are the same deck(s); nothing to play",
				{"kind": "pool"})
	elif opts.matrix_pool.is_empty():
		var deck_a: DeckList = null
		if is_random(opts.deck_a):
			deck_a = _field_placeholder()
			random_index = 0
		else:
			deck_a = _load_deck(opts.deck_a, opts.format)
		if deck_a == null:
			return 2
		decks.append(deck_a)
		for deck_path in opts.opponents:
			var deck: DeckList = null
			if is_random(deck_path):
				deck = _field_placeholder()
				random_index = decks.size()
			else:
				deck = _load_deck(deck_path, opts.format)
			if deck == null:
				return 2
			decks.append(deck)
			pairs.append([0, decks.size() - 1])
		if random_index >= 0:
			# LOADED AND VALIDATED UP FRONT, all of it, before a single
			# game runs — a pool deck that does not parse, or that the
			# `--format` refuses, must fail on the command line and not
			# 400 games into a run that has already printed a header.
			var source: String = opts.deck_pool if opts.deck_pool != "" \
				else DEFAULT_POOL
			# NO DECK UNDER TEST IS IN ITS OWN FIELD, whichever side it
			# sits on. `_expand_pool` can only drop one name (it is
			# `--gauntlet`'s own exclusion), and with `--deck-a random`
			# the deck to drop is on the OTHER side — which is how
			# `Blue Skies vs the field` first measured Blue Skies against
			# a field containing Blue Skies. Every named deck is filtered
			# out here instead, so the rule holds in both directions and
			# for a `--gauntlet` list too.
			var paths := without_decks_under_test(
				_expand_pool(source, ""), decks_under_test(opts))
			if paths.is_empty():
				return _refuse(2, "no decks in the field '%s'%s%s" % [source,
					"" if _group_filter == "" else " for --group " + _group_filter,
					_subfolders_note(source)], {"kind": "pool", "path": source})
			for path in paths:
				var deck := _load_deck(path, opts.format)
				if deck == null:
					return 2
				field.append(deck)
				field_paths.append(path)
	else:
		for deck_path in opts.matrix_pool:
			var deck := _load_deck(deck_path, opts.format)
			if deck == null:
				return 2
			decks.append(deck)
		if decks.size() < 2:
			return _refuse(2, "matrix mode needs at least 2 decks", {"kind": "pool"})
		for i in decks.size():
			for j in range(i + 1, decks.size()):
				pairs.append([i, j])

	# THE DEFAULT IS NOT EVERY CORE, and that is a measurement rather than
	# a preference. On a 22-core idle machine (load 0.52), the same 40-game
	# duel runs at 12.1 games/s on ONE job, peaks at 18.1 from two to four,
	# and collapses to 4.4 at twenty-two — a third of the speed of a single
	# thread (2026-09-05). Every long measurement this project has made was
	# paying that, because `--jobs 0` meant `get_processor_count()`.
	#
	# The cause is not this loop: the curve is identical on the unmodified
	# script, so it is the engine or the pool oversubscribing. Until that is
	# understood, the default (also `--jobs 0`) is the measured plateau.
	# An explicit positive N selects another cap. Determinism is unaffected —
	# `matchups.csv` is byte-identical at every job count, which is what
	# made it safe to move.
	var jobs: int = opts.jobs if opts.jobs > 0 else mini(4, OS.get_processor_count())
	# SAID WHERE IT IS ASKED (smoothness campaign 2026-12-07): an explicit
	# --jobs over 4 plays as asked — the games are the same at any count —
	# with a note on stderr ([method jobs_note]).
	var slower := jobs_note(int(opts.jobs))
	if slower != "":
		printerr(slower)
	# A `--gauntlet` of one deck is a gauntlet (2026-09-26): the mode
	# names what was asked, not how many pairs it came to, so a
	# `--gauntlet decks/` folder holding one deck writes the gauntlet's
	# report and results.json says what the line said.
	var mode := "matrix" if not opts.matrix_pool.is_empty() \
		else ("tournament" if contestants > 0 \
		else ("gauntlet" if not opts.gauntlets.is_empty() or pairs.size() > 1 else "duel"))
	# A TOURNAMENT RATES NOTHING (see TOURNAMENTS in HELP): the same
	# field replayed into the ledger would count the same games twice,
	# and a thousand mined decks are not decks anybody keeps a rating
	# for. Implied rather than required, so the command line stays short.
	if mode == "tournament":
		opts.no_elo = true
	# EVERY SEED THE RUN DEALS FITS, checked once the pairs are counted
	# (2026-10-03): the last game's seed is `seed + pairs * games - 1`,
	# and past [constant SEED_CEILING] the checkpoint's JSON gives a seed
	# back rounded, so a resume would not find its own games. (A negative
	# seed is the parser's refusal: MtgGame rolls its own for one.)
	if int(opts.seed) > SEED_CEILING - pairs.size() * int(opts.games):
		return _refuse(2, "--seed %d is too large: this run deals %s seeds from it, and the last must stay <= %s"
			% [int(opts.seed), LabConsole.commas(pairs.size() * int(opts.games)),
				LabConsole.commas(SEED_CEILING)], {"kind": "option", "flag": "--seed"})
	# THE BOOKKEEPING FITS (campaign 2026-12-16): see [constant
	# BYTES_PER_GAME]. Refused before anything is built, a plan included.
	var too_big := memory_refusal(games_held(opts, pairs.size()),
		free_memory())
	if too_big != "":
		return _refuse(2, too_big, {"kind": "option", "flag": "--games"})
	# A SWEEP'S CONTROL DECKS ARE DECKS OF THE RUN, loaded with the rest
	# before the folder is made (2026-10-03): loaded after it, a refused
	# control deck left a run.json saying `exit: null` — which is what an
	# interrupted run looks like, and `--resume` then offered to finish it.
	var controls: Array[DeckList] = []
	if not opts.sweep.is_empty():
		for control_path in [opts.control_a, opts.control_b]:
			var control := _load_deck(control_path, opts.format)
			if control == null:
				return 2
			controls.append(control)
	# WHERE THE RUN IS WRITING, DECIDED BEFORE IT STARTS — printed with
	# the plan, so a sweep interrupted after forty minutes still says
	# where its half of a result was going, and a bad --out fails now
	# rather than after the games.
	var out_dir: String = opts.out
	var default_out := out_dir == "" and _resume_dir == ""
	if out_dir == "":
		out_dir = "DeckLab/results/%s_%d" % ["unfair" if _is_unfair_run(opts) else "run",
			int(Time.get_unix_time_from_system())]
	# A resumed run IS its folder, whatever its line said or did not
	# say about --out.
	if _resume_dir != "":
		out_dir = _resume_dir
	elif default_out:
		# TWO RUNS OF ONE SECOND ARE TWO FOLDERS (2026-10-03): the stamp
		# is whole seconds, and two runs started together wrote into one
		# folder. The run claims its own (a dry run only names one).
		out_dir = fresh_out_dir(out_dir, not bool(opts.dry_run))
	if _is_unfair_run(opts):
		opts.no_elo = true
		# ON stderr FOR A PLAN: a dry run's stdout is ONE JSON document,
		# and this line ahead of it made it none (2026-10-03).
		var warning := "UNFAIR CHALLENGE: sees the current opposing hand. Unrated; not a fair benchmark."
		if bool(opts.dry_run):
			printerr(warning)
		else:
			print(warning)
	var out_absolute := ProjectSettings.globalize_path(out_dir)
	if FileAccess.file_exists(out_absolute) and not DirAccess.dir_exists_absolute(out_absolute):
		# `make_dir_recursive` on a path that is a FILE says OK, and the
		# run's first write failed after the games (2026-09-26).
		return _refuse(1, "--out '%s' is a file, not a directory" % out_dir,
			{"kind": "out", "path": out_dir})
	# WHOSE FOLDER IT IS, read before anything is written into it — see
	# [method out_is_ours] (2026-10-03).
	var ours := out_is_ours(out_absolute)
	var unit := "games" if opts.best_of == MatchState.FREE_PLAY else "matches"
	# THE PLAN AND NOTHING ELSE (`--dry-run`, 2026-09-27): every deck
	# loaded and every refusal above still refuses, the pairs counted,
	# and then the plan on stdout — no folder made, no game played. A
	# sweep's plan is its own ([method _run_sweep]).
	if bool(opts.dry_run) and opts.sweep.is_empty():
		return _plan(_plan_of(mode, opts, decks, pairs, contestants, field,
			random_index, out_dir, jobs, unit))
	# THE LEDGER IS WRITABLE BEFORE THE GAMES (campaign 2026-12-16): a
	# ledger that could not be written was found only after the last game
	# — reports kept, Elo lost, exit 1, the run's hours spent for nothing a
	# rerun could add up again. It is written back now, as it is, before
	# anything is played (a sweep and an unrated run never write it).
	if not bool(opts.dry_run) and not bool(opts.no_elo) and opts.sweep.is_empty():
		if not EloLedger.load_from(opts.elo_file).save():
			return _refuse(1, "cannot write the Elo ledger '%s'; --elo-file takes a file this user may write, or --no-elo plays the run unrated"
				% opts.elo_file, {"kind": "out", "path": opts.elo_file, "flag": "--elo-file"})
	# THE SOURCES THIS RUN PLAYS (campaign 2026-12-16): every script a
	# game can reach compiled here, on this thread, before the first game,
	# and stamped — [method _take_sources]. A plan plays nothing.
	if not bool(opts.dry_run):
		_take_sources()
	if not bool(opts.dry_run):
		var made := DirAccess.make_dir_recursive_absolute(out_absolute)
		if made != OK and not DirAccess.dir_exists_absolute(out_absolute):
			printerr("deck_lab: cannot create the output directory '%s' (error %d)"
				% [out_dir, made])
			printerr("  --out takes a directory this user may write to.")
			return _refuse(1, "cannot create the output directory '%s' (error %d)"
				% [out_dir, made], {"kind": "out", "path": out_dir, "flag": "--out"}, true)
		if ours:
			_keep_the_importer_out(out_dir)
		_out_absolute = out_absolute
		# THE RUN'S FIRST WORD (--resume, 2026-09-27): run.json with
		# `exit: null` before a game is played, so a run that is killed
		# still names the line that started it and `--resume OUT` can
		# read it back. The last write, after the report, replaces it.
		if not _run_json(out_dir, null, {"mode": "sweep" if not opts.sweep.is_empty() else mode,
				"seed": int(opts.seed), "elapsed_seconds": null, "files": [], "next": null}):
			return _refuse(1, "cannot write %s in '%s'" % [RUN_JSON, out_dir],
				{"kind": "out", "path": out_dir, "flag": "--out"}, true)
	_duel_opts = _duel_options(opts)
	if String(opts.record) != "":
		_duel_opts["record_dir"] = out_absolute.path_join(RECORDS_DIR)
		# A RUN'S records/ IS ITS OWN GAMES (2026-10-03): a reused --out
		# kept an older run's logs, which the cap counted against this
		# run and results.json reported as written. A resume keeps the
		# games its first half recorded.
		if _resume_dir == "" and not bool(opts.dry_run):
			clear_records(String(_duel_opts["record_dir"]))
	# THE REPORT BUNDLES (--bundle, 2026-12-18): made by THIS process after
	# the games ([method _bundle_records]), so nothing of them rides to a
	# worker; the stall guard does, for the test that shortens it.
	_bundling = bool(opts.get("bundle", false)) and String(opts.record) != "" \
		and not bool(opts.dry_run)
	if stall_steps > 0:
		_duel_opts["max_steps"] = stall_steps
	# THE DECISION RECORDS (--export-decisions, 2026-12-11): the folder is
	# made and emptied of an older run's record files (a resume keeps its
	# first half's), and rides in the duel options so a worker process
	# writes exactly as a thread does. Absent, nothing below builds one.
	if String(opts.get("export_decisions", "")) != "" and not bool(opts.dry_run):
		var export_dir := ProjectSettings.globalize_path(String(opts.export_decisions))
		DirAccess.make_dir_recursive_absolute(export_dir)
		if not DirAccess.dir_exists_absolute(export_dir):
			return _refuse(1, "cannot create the --export-decisions folder '%s'" % opts.export_decisions,
				{"kind": "out", "path": opts.export_decisions, "flag": "--export-decisions"})
		_keep_the_importer_out(export_dir)
		if _resume_dir == "":
			DecisionExport.clear(export_dir)
		_duel_opts["export_dir"] = export_dir
	# THE CARD CENSUS (--cards, 2026-12-15): rides in the duel options so
	# a worker process counts exactly as a thread does; the tables are
	# this process's ([method _land_cards]). Absent, nothing is counted.
	if bool(opts.get("cards", false)):
		_duel_opts["cards"] = true
		_cards_on = true
		_cards_by_deck = mode == "tournament"
		_cards_pairs = pairs
		_cards_cells = not opts.sweep.is_empty()
		_cards_book = {}
	# A SWEEP IS ITS OWN RUN FROM HERE: the same decks, loader, fan-out
	# and per-game records, but three pairs and a verdict where a plain
	# run has one report (THE SWEEP, towards the foot of this file).
	if not opts.sweep.is_empty():
		return _run_sweep(opts, decks, pairs, controls, out_dir, jobs, unit)
	print("Deck Lab (%s): %d deck(s), %d matchup(s) x %d %s, seed %d, %d thread(s)"
		% [mode, decks.size(), pairs.size(), opts.games, unit, opts.seed, jobs])
	# WHICH DECKS, BY NAME. "5 deck(s)" is not enough to know that the
	# folder expanded to what was meant — a --group typo that finds four
	# decks instead of forty-eight looks identical otherwise.
	if mode == "tournament":
		print("field: %d deck(s) — %s" % [contestants,
			_deck_summary(decks.slice(0, contestants))])
		print("gauntlet: %d deck(s) — %s" % [decks.size() - contestants,
			_deck_summary(decks.slice(contestants))])
	else:
		print("decks: %s" % _deck_summary(decks))
	if random_index >= 0:
		print("field: %d deck(s) — %s" % [field.size(),
			", ".join(_deck_names(field))])
	print("total: %s %s   out: %s" % [
		LabConsole.commas(pairs.size() * opts.games), unit, out_dir])
	var settings_line := _settings_line(opts)
	if settings_line != "":
		print(settings_line)

	# ---- work list: alternate play/draw within each matchup ----
	for pair_index in pairs.size():
		for game_index in opts.games:
			var task_seed: int = opts.seed + pair_index * opts.games + game_index
			var row: DeckList = decks[pairs[pair_index][0]]
			var col: DeckList = decks[pairs[pair_index][1]]
			# WHICH DECK THE FIELD DEALT THIS GAME, "" when no side is the
			# field. Seeded from the GAME's own seed rather than from one
			# RNG walked down the list, so game i faces the same opponent
			# however many games the run asks for: --games 200 and
			# --games 2000 share their first 200 pairings, and the longer
			# run is the shorter one plus more evidence. (True of the
			# FIRST matchup only — the seed carries `pair_index *
			# opts.games`, so a later pair's seeds move when --games
			# does. `random` is a duel-mode argument, so its pair is
			# always the first one.)
			var dealt := ""
			if random_index >= 0 and pairs[pair_index].has(random_index):
				var pick := RandomNumberGenerator.new()
				pick.seed = task_seed
				var chosen: DeckList = field[
					field_paths.find(setup_screen().random_deck_path(field_paths, pick))]
				dealt = chosen.deck_name
				if pairs[pair_index][0] == random_index:
					row = chosen
				else:
					col = chosen
			_tasks.append({
				"pair": pair_index,
				"seed": task_seed,
				"a_on_play": game_index % 2 == 0,
				"deck_a": row.cards,
				"deck_b": col.cards,
				# READ-ONLY HERE, like the decks: a match DUPLICATES both
				# piles before it starts, because the sideboard step edits
				# them and these arrays belong to the shared DeckList that
				# every other task of this pairing is reading.
				"sb_a": row.sideboard,
				"sb_b": col.sideboard,
				"dealt": dealt,
				"profile_a": opts.profile_a, "profile_b": opts.profile_b,
				# BY NAME, for a game log's header (--record).
				"name_a": row.deck_name, "name_b": col.deck_name,
			})
	_results.resize(_tasks.size())

	# ---- run, in parallel ----
	var elapsed := _play_tasks(opts, jobs, unit)
	if elapsed < 0.0:
		_run_json(out_dir, 1, {"mode": mode, "seed": int(opts.seed),
			"elapsed_seconds": null, "files": [], "next": null})
		return 1

	# ---- aggregate ----
	# ONE PASS OVER THE TASKS (2026-09-26). This used to scan the whole
	# task list once per pair, which is nothing for a duel and 18.5
	# billion dictionary reads for a thousand-deck tournament — the
	# first one's parent sat at 100% for twenty-two minutes after the
	# last game, with three and a half hours of records in memory and
	# no way to tell it from a hang. Records land in task order, as they
	# always did, so the report is byte for byte the one the scan wrote.
	var per_pair_records := _records_by_pair(pairs.size())
	var per_pair_stats: Array = []
	for pair_index in pairs.size():
		per_pair_stats.append(SimStats.summarize(per_pair_records[pair_index]))

	# ---- the field, deck by deck ----
	# An aggregate `58.2% vs the field` is the number that was asked for,
	# but on its own it hides WHICH decks the field is made of and which
	# of them did the damage — and with a small field the aggregate is
	# just a weighted average of a handful of matchups. So the run also
	# reports the split, which costs nothing: every game already knows
	# the deck it was dealt.
	#
	# BY PAIR AND DEALT DECK (2026-10-03): `--deck-a random` against a
	# gauntlet of several decks is one field pair per opponent, and
	# pooling the dealt decks across them booked every game in the Elo
	# ledger against the FIRST opponent (twelve games to Big Green, none
	# to White Knights) and captioned them all with its name. Each row
	# now carries its pair and the deck it really played.
	var field_rows: Array = []
	if random_index >= 0:
		var by_pair := {}
		for i in _tasks.size():
			var dealt: String = _tasks[i].dealt
			if dealt == "":
				continue
			var pair_index := int(_tasks[i].pair)
			if not by_pair.has(pair_index):
				by_pair[pair_index] = {}
			var by_deck: Dictionary = by_pair[pair_index]
			if not by_deck.has(dealt):
				by_deck[dealt] = []
			by_deck[dealt].append(_results[i])
		for pair_index in pairs.size():
			if not by_pair.has(pair_index):
				continue
			var pair: Array = pairs[pair_index]
			var against: String = decks[pair[1] if pair[0] == random_index
				else pair[0]].deck_name
			var by_deck: Dictionary = by_pair[pair_index]
			var dealt_names: Array = by_deck.keys()
			dealt_names.sort()
			for dealt_name in dealt_names:
				field_rows.append({"name": dealt_name, "pair": pair_index,
					"against": against, "stats": SimStats.summarize(by_deck[dealt_name])})
	var field_pairs := {}
	for row in field_rows:
		field_pairs[row["pair"]] = true

	# ---- Elo ledger ----
	var elo_lines := PackedStringArray()
	var elo_saved := true
	if not opts.no_elo:
		var ledger := EloLedger.load_from(opts.elo_file)
		# THE PLACEHOLDER IS NOT A DECK, so it neither takes a rating nor
		# gives one: a `<random deck>` row in the ledger would be an Elo
		# for "the field", which changes meaning every time the field
		# does. Its games are recorded against the deck that really
		# played them, which is both true and more useful — a run against
		# the field rates every deck in the field.
		var rated: Array[DeckList] = []
		for deck in decks:
			if deck.deck_name != RANDOM_LABEL:
				rated.append(deck)
		if random_index >= 0:
			rated.append_array(field)
		var before := {}
		for deck in rated:
			before[deck.deck_name] = ledger.rating(deck.deck_name)
		for pair_index in pairs.size():
			var stats: Dictionary = per_pair_stats[pair_index]
			var row_deck: DeckList = decks[pairs[pair_index][0]]
			var col_deck: DeckList = decks[pairs[pair_index][1]]
			if row_deck.deck_name == RANDOM_LABEL \
					or col_deck.deck_name == RANDOM_LABEL:
				continue
			ledger.record_matchup(row_deck.deck_name, col_deck.deck_name,
				stats.a_wins, stats.b_wins)
		for row in field_rows:
			var stats: Dictionary = row["stats"]
			if random_index == 0:
				# The FIELD is deck A, so the dealt deck is the row and
				# the winrate already belongs to it.
				ledger.record_matchup(row["name"], row["against"],
					stats.a_wins, stats.b_wins)
			else:
				ledger.record_matchup(row["against"], row["name"],
					stats.a_wins, stats.b_wins)
		elo_saved = ledger.save()
		if elo_saved:
			elo_lines.append("Elo (%s):" % opts.elo_file)
			for deck in rated:
				var old: float = before[deck.deck_name]
				var new := ledger.rating(deck.deck_name)
				elo_lines.append("  %-24s %7.1f -> %7.1f  (%+.1f)" % [
					deck.deck_name, old, new, new - old])
		else:
			elo_lines.append("Elo NOT SAVED (%s); matchup reports are retained." % opts.elo_file)

	# ---- report ---- (out_dir was resolved and created with the plan)
	var report := PackedStringArray()
	report.append("Deck Lab report (%s mode)" % mode)
	# THE NOUN FOLLOWS `--best-of`: with a match length set, every figure
	# in this report is a MATCH figure and calling them games would be a
	# lie. The default spelling is untouched, which is what keeps a
	# default run's report.txt reading as it always has.
	report.append("%s/matchup: %d   seed: %d   pilots: %s vs %s   %.1fs (%.0f %s/s)"
		% [unit, opts.games, opts.seed, opts.profile_a, opts.profile_b,
			elapsed, _tasks.size() / maxf(elapsed, 0.001), unit])
	# ONLY THE NON-DEFAULT SETTINGS, and only when there are any — so a
	# report from a default run reads exactly as the reports this tool
	# has always written. (The byte-for-byte determinism check is
	# matchups.csv alone: this file's second line carries the elapsed
	# time and results.json its "elapsed_seconds", so neither is
	# byte-stable between two runs of the same seed.)
	var settings_report := _settings_line(opts)
	if settings_report != "":
		report.append(settings_report)
	report.append("")
	var csv := PackedStringArray()
	csv.append("deck_a,deck_b,games,a_wins,b_wins,stalled,winrate,ci_low,ci_high,winrate_on_play,winrate_on_draw,avg_turns,median_turns")
	var json_matchups: Array = []
	for pair_index in pairs.size():
		var stats: Dictionary = per_pair_stats[pair_index]
		var row_name := decks[pairs[pair_index][0]].deck_name
		var col_name := decks[pairs[pair_index][1]].deck_name
		# THE DRAW COUNT ONLY APPEARS WHEN THERE IS ONE, for the same
		# reason results.json's "field" key does: a draw-free run must
		# still write the report this tool has always written, so that
		# a diff against a baseline report shows only the timing line.
		var drawn_note := "" if stats.draws == 0 else ", %d drawn" % stats.draws
		# A TOURNAMENT'S MATCHUPS GO TO matchups.csv ONLY: a thousand
		# decks against forty-three is 43,000 pairs, and the report is
		# the ranking (below), not the pairs.
		if mode != "tournament":
			report.append("%-24s vs %-24s %s  CI [%s..%s]  (%d-%d, %d stalled%s)" % [
				_fit(row_name, NAME_WIDTH_MAX), _fit(col_name, NAME_WIDTH_MAX),
				SimStats.percent(stats.winrate.mid),
				SimStats.percent(stats.winrate.low).strip_edges(),
				SimStats.percent(stats.winrate.high).strip_edges(),
				stats.a_wins, stats.b_wins, stats.stalled, drawn_note])
			report.append("   on the play %s   on the draw %s   avg %.1f turns (median %d)" % [
				SimStats.percent(stats.winrate_on_play.mid),
				SimStats.percent(stats.winrate_on_draw.mid),
				stats.avg_turns, stats.median_turns])
		csv.append("%s,%s,%d,%d,%d,%d,%.4f,%.4f,%.4f,%.4f,%.4f,%.2f,%d" % [
			csv_cell(row_name), csv_cell(col_name),
			stats.games, stats.a_wins, stats.b_wins, stats.stalled,
			stats.winrate.mid, stats.winrate.low, stats.winrate.high,
			stats.winrate_on_play.mid, stats.winrate_on_draw.mid,
			stats.avg_turns, stats.median_turns])
		var json_stats := stats.duplicate()
		json_stats.erase("turns")
		# Same rule as the report line and as the "field" key below: a
		# `"draws": 0` on every matchup would rewrite every results.json
		# this tool has ever produced. matchups.csv keeps its columns for
		# the same reason — `games - a_wins - b_wins - stalled` is the
		# draw count there.
		if int(json_stats["draws"]) == 0:
			json_stats.erase("draws")
		json_stats["deck_a"] = row_name
		json_stats["deck_b"] = col_name
		json_matchups.append(json_stats)
	# THE READING OF THE MATCHUPS, not more matchups: the standings or
	# the gauntlet aggregate, and what a sample this size can see.
	# report.txt only — results.json and matchups.csv are read by other
	# tooling and their shape does not move.
	var tournament := {}
	if mode == "tournament":
		tournament = _tournament_tables(decks, contestants, field_paths,
			pairs, per_pair_records, per_pair_stats, opts.top)
		report.append_array(_tournament_block(opts, tournament, decks,
			contestants, pairs, per_pair_stats, unit))
	else:
		report.append_array(_reading_block(mode, opts, decks, pairs,
			per_pair_stats, unit))
	# One block per field pair, each captioned with the deck it played —
	# a single pair reads exactly as it always has.
	var block_pair := -1
	for row in field_rows:
		if int(row["pair"]) != block_pair:
			block_pair = int(row["pair"])
			report.append("")
			report.append("the field, deck by deck (%s):"
				% field_caption(random_index == 0, row["against"]))
		var stats: Dictionary = row["stats"]
		report.append("  %-24s %s  CI [%s..%s]  (n=%d)" % [
			row["name"], SimStats.percent(stats.winrate.mid),
			SimStats.percent(stats.winrate.low).strip_edges(),
			SimStats.percent(stats.winrate.high).strip_edges(),
			stats.games])
	# THE CARDS (--cards): the block for the deck under test; cards.csv
	# holds every table ([method _cards_outputs]).
	var cards_out := {}
	if _cards_on:
		var best_deck := -1
		if mode == "tournament":
			for row in tournament.standings:
				if int(row.stats.games) > 0:
					best_deck = field_paths.find(String(row.file))
					break
		cards_out = _cards_outputs(mode, decks, pairs, contestants, best_deck,
			"games" if opts.best_of == MatchState.FREE_PLAY else "duels")
		report.append_array(cards_out.report)
	if not elo_lines.is_empty():
		report.append("")
		report.append_array(elo_lines)
	report.append_array(_search_report())
	report.append_array(_errors_report(unit))
	report.append_array(_sources_report())
	var report_text := "\n".join(report)
	print("\n" + report_text)
	_stall_warning(per_pair_stats, opts, unit)

	# ---- files ----
	var wrote_all := true
	wrote_all = _write(out_dir + "/report.txt", report_text + "\n") and wrote_all
	var results_json := {
		"mode": mode, "games_per_matchup": opts.games, "seed": opts.seed,
		"profile_a": opts.profile_a, "profile_b": opts.profile_b,
		"lives": opts.lives, "ante": opts.ante, "mulligan": opts.mulligan,
		"rules": opts.rules, "rule_overrides": opts.rule_overrides,
		"format": opts.format,
		# The packs `--packs` put on, or null without the switch (the base
		# cards alone) — a deck of Ice Age cards is a different experiment.
		"packs": _packs_in_force,
		"elapsed_seconds": elapsed, "matchups": json_matchups,
	}
	if _is_unfair_run(opts):
		results_json["challenge"] = "unfair-current-hand"
		results_json["rated"] = false
	# SAME RULE AS THE "field" AND "draws" KEYS: present only when the run
	# actually used them, so a default run's results.json has exactly the
	# keys it has always had.
	if opts.best_of != MatchState.FREE_PLAY:
		results_json["best_of"] = opts.best_of
		results_json["sideboard"] = opts.sideboard
	# THE KEY ONLY EXISTS WHEN THERE IS A FIELD. An always-present
	# `"field": []` would change every results.json this tool has ever
	# written. (Only matchups.csv is compared byte for byte — see the
	# report header above for why this file and report.txt cannot be.)
	if not field_rows.is_empty():
		results_json["field"] = _field_json(field_rows, field_pairs.size() > 1)
	if mode == "tournament":
		results_json["standings"] = tournament.standings_json
		results_json["gauntlet"] = tournament.gauntlet_json
		results_json["rated"] = false
	# THE GAME LOGS, counted (--record): how many landed under the cap.
	var records := _records_json(opts)
	if not records.is_empty():
		results_json["records"] = records
	# THE DECISION RECORDS, counted on disk (--export-decisions).
	if _duel_opts.has("export_dir"):
		var census := DecisionExport.census(String(_duel_opts["export_dir"]))
		results_json["decisions"] = {"dir": String(opts.export_decisions),
			"files": census["files"], "bytes": census["bytes"], "format": DecisionExport.FORMAT,
			"version": DecisionExport.VERSION}
		wrote_all = _exports_written(out_dir) and wrote_all
	wrote_all = _write(out_dir + "/results.json",
		JSON.stringify(results_json, "  ") + "\n") and wrote_all
	wrote_all = _write(out_dir + "/matchups.csv", "\n".join(csv) + "\n") and wrote_all
	var chart_names := PackedStringArray(["report.txt", "results.json", "matchups.csv"])
	if not cards_out.is_empty():
		wrote_all = _write(out_dir + "/" + CardCensus.CSV_FILE, String(cards_out.csv)) and wrote_all
		chart_names.append(CardCensus.CSV_FILE)
	if mode == "tournament":
		wrote_all = _write(out_dir + "/standings.csv",
			tournament.standings_csv) and wrote_all
		wrote_all = _write(out_dir + "/top.txt", tournament.top_txt) and wrote_all
		chart_names.append_array(["standings.csv", "top.txt"])
	if not opts.no_svg:
		if mode == "tournament":
			# THE BEST N AS A CHART, the gauntlet chart's own shape: one
			# bar per field deck, its record over the whole gauntlet.
			var chart_rows: Array = []
			for row in tournament.standings.slice(0, tournament.shown):
				chart_rows.append({"label": row.name, "stats": row.stats})
			wrote_all = _write(out_dir + "/winrates.svg",
				SvgCharts.winrate_chart("the field's best %d" % tournament.shown,
					chart_rows)) and wrote_all
			chart_names.append("winrates.svg")
		elif mode == "matrix":
			var names: Array = []
			for deck in decks:
				names.append(deck.deck_name)
			var grid := {}
			for pair_index in pairs.size():
				var stats: Dictionary = per_pair_stats[pair_index]
				var decided: int = stats.a_wins + stats.b_wins
				if decided > 0:
					var winrate: float = float(stats.a_wins) / decided
					grid["%d,%d" % [pairs[pair_index][0], pairs[pair_index][1]]] = winrate
					grid["%d,%d" % [pairs[pair_index][1], pairs[pair_index][0]]] = 1.0 - winrate
			wrote_all = _write(out_dir + "/matrix.svg",
				SvgCharts.matrix_chart(names, grid)) and wrote_all
			chart_names.append("matrix.svg")
		else:
			var chart_rows: Array = []
			var histogram_rows: Array = []
			for pair_index in pairs.size():
				var label := decks[pairs[pair_index][1]].deck_name
				chart_rows.append({"label": label, "stats": per_pair_stats[pair_index]})
				histogram_rows.append({"label": label,
					"histogram": SimStats.turn_histogram(per_pair_records[pair_index])})
			wrote_all = _write(out_dir + "/winrates.svg",
				SvgCharts.winrate_chart(decks[0].deck_name, chart_rows)) and wrote_all
			wrote_all = _write(out_dir + "/turns.svg",
				SvgCharts.turns_chart(decks[0].deck_name, histogram_rows)) and wrote_all
			chart_names.append_array(["winrates.svg", "turns.svg"])
	if int(records.get("written", 0)) > 0:
		chart_names.append(RECORDS_DIR + "/")
	# THE RUN AS DATA (run.json, 2026-09-27) — last, because it says how
	# the run ended and what it wrote, and it names the next line.
	var run := {"mode": mode, "seed": int(opts.seed), "elapsed_seconds": elapsed,
		"files": Array(chart_names),
		"next": _next_step(mode, opts, out_dir, per_pair_stats)}
	_note_search(run)
	if not wrote_all:
		printerr("deck_lab: not every file of %s was written (see above); the run is not a result" % out_dir)
		_run_json(out_dir, 1, run)
		return 1
	if not elo_saved:
		printerr("deck_lab: reports written, but Elo was not saved; the run is incomplete")
		_run_json(out_dir, 1, run)
		return 1
	if not _run_json(out_dir, 0, run):
		return 1
	chart_names.append(RUN_JSON)
	print("\nwrote %s/{%s}" % [out_dir, ", ".join(chart_names)])
	return 0


## THE RUN AS DATA (2026-09-27): `run.json` in every output folder,
## written last — the command line as given, the tool's version and the
## checkout's commit (or "" outside a checkout), the packs, when the run
## started and how long it took, how it ended (`exit`, the process's
## own code), the files it wrote, and `next`: the line a program would
## run next, as an argv array, with the reason — or null when the run
## suggests nothing. A driving program reads this file and not the
## terminal; it is the one file that says whether the folder is a
## result.
const RUN_JSON := "run.json"
var _argv := PackedStringArray()
var _run_started := 0
## The rules preset the run plays under, written into every run.json so a
## `--resume` reads it back (see [method resume_rules]).
var _rules_in_force := RulesOptions.DEFAULT_PRESET
## Whether the run offers the mulligan, written into every run.json for
## the same reason (see [method resume_mulligan]).
var _mulligan_in_force := true


func _run_json(out_dir: String, exit: Variant, run: Dictionary) -> bool:
	var record := {
		"tool": "deck_lab", "version": LabConsole.version(),
		"git": LabConsole.git_sha(),
		"argv": Array(_argv), "rules": _rules_in_force,
		"mulligan": _mulligan_in_force,
		"packs": _packs_in_force, "packs_on": packs_on(),
		"out": out_dir,
		"started": Time.get_datetime_string_from_unix_time(_run_started) + "Z",
		"exit": exit,
	}
	if _run_id != "":
		record["run_id"] = _run_id
	if _resume_dir != "":
		record["resumed"] = {"from": _resume_dir}.merged(_resumed).merged(_resume_notes)
	# THE SOURCES (campaign 2026-12-16): the digest of what the run
	# compiled before its first game, which a `--resume` compares; and,
	# only when it happened, the files that changed while it played.
	if not _sources_stamp.is_empty():
		record["sources"] = LabSources.digest(_sources_stamp)
	if not _sources_moved.is_empty():
		var moved: Array = []
		for path in _sources_moved:
			moved.append(path.trim_prefix("res://"))
		record["sources_changed"] = moved
	for key in run:
		record[key] = run[key]
	var written := _write(out_dir + "/" + RUN_JSON, JSON.stringify(record, "  ") + "\n")
	# A finished run has its answer in the report; the checkpoint was
	# for the run that did not get there.
	if exit is int and int(exit) in [0, EXIT_CONTROL_MOVED]:
		var checkpoint := ProjectSettings.globalize_path(out_dir).path_join(CHECKPOINT)
		if FileAccess.file_exists(checkpoint):
			DirAccess.remove_absolute(checkpoint)
	return written


# ---------------------------------------------------------- the resume --

## THE CHECKPOINT (--resume, 2026-09-27). A thousand-deck tournament is
## three hours; a machine that goes down in the third loses them, and
## before this the only answer was to start again. Now every record
## lands in OUT/checkpoint.jsonl as its game is played — one JSON line,
## the task's identity (arm, pair, seed) and its record — from the
## worker thread that made it or from the parent as a fanned-out slice
## lands, under a lock and flushed, so a kill leaves whole lines and at
## most one torn one. A run that finishes removes the file: a
## checkpoint beside a run.json whose `exit` is null is what an
## interrupted run looks like.
const CHECKPOINT := "checkpoint.jsonl"
var _checkpoint: FileAccess = null
var _checkpoint_lock := Mutex.new()
## The output folder, absolute, once it exists — where the checkpoint is.
var _out_absolute := ""
## `--resume OUT`: the folder being finished, "" for a run of its own;
## the records its checkpoint held, by [method task_key]; and what the
## resumed run reused and played, for run.json.
var _resume_dir := ""
var _reused: Dictionary = {}
var _resumed: Dictionary = {}
## WHICH RUN A CHECKPOINT LINE BELONGS TO (2026-10-03). A fresh run used
## to open an existing checkpoint.jsonl for appending, so a folder reused
## after an interrupted run held two runs' lines, and a `--resume` of the
## second took the first one's games as its own (a 999-turn stale record
## sat in its average). A fresh run now truncates the file, and every
## line carries this name — made when a run starts, written to run.json,
## and read back by `--resume`, which keeps it — so a resume reads only
## its own run's lines. A line without one (an older build's) is read as
## before.
var _run_id := ""
## The chrome flags typed beside `--resume` — applied to the resumed run's
## options, never written into its recorded line ([member _argv]).
var _resume_chrome := PackedStringArray()
## THE SOURCES THIS RUN PLAYS (campaign 2026-12-16, [LabSources]): what the
## process compiled before its first game, file by file ([method
## _take_sources]), and which of those files changed while it played
## ([method _check_sources]). Empty for a dry run and a refused line.
var _sources_stamp: Dictionary = {}
var _sources_moved := PackedStringArray()
## A RESUME'S OWN WORD on what it finishes (campaign 2026-12-16): the
## digest of the sources the run started on (its run.json's `sources`),
## the checkpoint's games that were started and never recorded — in play
## when the run stopped ([method checkpoint_in_play]) — and what run.json's
## `resumed` says of both.
var _resume_sources := ""
var _resume_in_play_keys := PackedStringArray()
var _resume_notes: Dictionary = {}


## `--resume OUT`: the run's own line, read back from its run.json, and
## the games its checkpoint holds taken as played. Refused when there is
## no run there, or the run there finished — a finished run has nothing
## to resume, and running its line again would be a second run.
func _resume(dir: String) -> int:
	var absolute := ProjectSettings.globalize_path(dir)
	var run_path := absolute.path_join(RUN_JSON)
	if not FileAccess.file_exists(run_path):
		return _refuse(2, "nothing to resume: no %s in '%s'" % [RUN_JSON, dir],
			{"kind": "resume", "path": dir, "flag": "--resume"})
	var run: Variant = JSON.parse_string(FileAccess.get_file_as_string(run_path))
	if not (run is Dictionary) or not ((run as Dictionary).get("argv") is Array) \
			or String((run as Dictionary).get("tool", "")) != "deck_lab":
		return _refuse(2, "'%s' is not a %s the Deck Lab wrote" % [run_path, RUN_JSON],
			{"kind": "resume", "path": dir, "flag": "--resume"})
	if run.get("exit") != null and not resumable_failure(run, absolute.path_join(CHECKPOINT)):
		return _refuse(2, "the run in '%s' finished (exit %d) — nothing to resume; its line is in %s"
			% [dir, int(run.exit), RUN_JSON],
			{"kind": "resume", "path": dir, "flag": "--resume", "run_exit": int(run.exit)})
	var argv := PackedStringArray()
	for word in run.argv:
		argv.append(String(word))
	if argv.has("--resume"):
		return _refuse(2, "the run in '%s' was itself a --resume line; nothing to read back" % dir,
			{"kind": "resume", "path": dir, "flag": "--resume"})
	argv = resume_mulligan(resume_rules(argv, run), run)
	_resume_dir = dir
	_run_id = String(run.get("run_id", ""))
	_reused = checkpoint_records(absolute.path_join(CHECKPOINT), _run_id)
	_resume_sources = String(run.get("sources", ""))
	_resume_in_play_keys = checkpoint_in_play(absolute.path_join(CHECKPOINT), _run_id)
	return _main(argv)


## A RUN THAT PLAYED AND COULD NOT WRITE ITS FILES (robustness campaign
## 2026-12-16, rsave-2): it ended exit 1 — a report, the Elo ledger or a
## decision record the disk refused, a worker that stopped — and its
## checkpoint still holds games of its own run, because only exit 0 and
## [constant EXIT_CONTROL_MOVED] remove it. A resume finishes it as it
## finishes an interrupted run: the kept games are taken as played, the
## rest are played, and every file is written again. A run that finished
## has no checkpoint left, and one that kept none has nothing to resume.
static func resumable_failure(run: Dictionary, checkpoint: String) -> bool:
	var exit: Variant = run.get("exit")
	if not (exit is int or exit is float) or int(exit) != 1:
		return false
	return not checkpoint_records(checkpoint, String(run.get("run_id", ""))).is_empty()


## A run started before the default became modern_mana_burn (0.50.16,
## the owner's ruling of 2026-10-07) wrote no `rules` into its run.json and
## played plain modern unless its line said otherwise: a resume finishes it
## under the rules it started with, not under today's default.
static func resume_rules(argv: PackedStringArray, run: Dictionary) -> PackedStringArray:
	if argv.has("--rules") or run.has("rules"):
		return argv
	var out := argv.duplicate()
	out.append_array(PackedStringArray(["--rules", "modern"]))
	return out


## A run started before the mulligan became the default (the owner's
## ruling of 2026-10-28) wrote no `mulligan` into its run.json and played
## the sevens as dealt unless its line said `--mulligan on`: a resume
## finishes it the way it started, not under today's default.
static func resume_mulligan(argv: PackedStringArray, run: Dictionary) -> PackedStringArray:
	if argv.has("--mulligan") or run.has("mulligan"):
		return argv
	var out := argv.duplicate()
	out.append_array(PackedStringArray(["--mulligan", "off"]))
	return out


## The rules forks a Lab duel plays under: the `--rules` preset (default
## RulesOptions.DEFAULT_PRESET, the player's own table), then each
## `--rule` override on top.
static func apply_rules(rules: RulesOptions, duel_opts: Dictionary) -> void:
	rules.set_preset(String(duel_opts.get("rules", RulesOptions.DEFAULT_PRESET)))
	for key in duel_opts.get("rule_overrides", {}):
		rules.set_fork(String(key), bool(duel_opts["rule_overrides"][key]))


## What names a task across two runs of one line: its arm (-1 outside a
## sweep), its pair and its seed. Seeds are unique within a pair, and a
## sweep's control pair shares pair 0's seeds under its own pair number.
static func task_key(task: Dictionary) -> String:
	return "%d/%d/%d" % [int(task.get("arm", -1)), int(task.get("pair", 0)), int(task.get("seed", 0))]


## A checkpoint's records by [method task_key]. A line that does not
## parse, or is not a record, is skipped — the torn last line of a kill,
## which is exactly what the file is for. With [param run_id], so is a
## line another run stamped (see [member _run_id]).
static func checkpoint_records(path: String, run_id := "") -> Dictionary:
	var out := {}
	if not FileAccess.file_exists(path):
		return out
	var parser := JSON.new()
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		if parser.parse(line) != OK or not (parser.data is Dictionary):
			continue
		var entry: Dictionary = parser.data
		if not (entry.get("record") is Dictionary) or not entry.has("seed"):
			continue
		if run_id != "" and entry.has("run") and String(entry.run) != run_id:
			continue
		# A kept game's card census (--cards) waits here until the run
		# knows its tasks; packed, it waits small ([method CardCensus.pack]).
		CardCensus.pack(entry.record)
		out[task_key(entry)] = entry.record
	return out


## The tasks a resume still has to play, in order; the others take their
## record from the checkpoint. Every task on a run of its own.
func _pending() -> PackedInt32Array:
	var pending := PackedInt32Array()
	for i in _tasks.size():
		var key := task_key(_tasks[i])
		if _reused.has(key) and not export_failed(_reused[key]):
			_results[i] = _reused[key]
			_land_cards(i)
		else:
			pending.append(i)
	return pending


func _checkpoint_open() -> void:
	if _out_absolute == "":
		return
	var path := _out_absolute.path_join(CHECKPOINT)
	# APPENDED TO ONLY BY THE RUN IT BELONGS TO: a resume adds to its
	# own run's lines; a run of its own starts the file again, whatever
	# an older run in the same folder left there (2026-10-03).
	if FileAccess.file_exists(path) and _resume_dir != "":
		_checkpoint = FileAccess.open(path, FileAccess.READ_WRITE)
		if _checkpoint != null:
			# A kill mid-line left a torn line; start the next one clean.
			var length := _checkpoint.get_length()
			if length > 0:
				_checkpoint.seek(length - 1)
				var last := _checkpoint.get_buffer(1)
				_checkpoint.seek_end()
				if last.size() == 1 and last[0] != 10:
					_checkpoint.store_string("\n")
			else:
				_checkpoint.seek_end()
	else:
		_checkpoint = FileAccess.open(path, FileAccess.WRITE)
	if _checkpoint == null:
		printerr("deck_lab: cannot write %s — an interrupted run could not be resumed" % path)


func _checkpoint_close() -> void:
	if _checkpoint != null:
		_checkpoint.close()
		_checkpoint = null


## One record into the checkpoint, from whichever thread made it.
func _checkpoint_record(index: int) -> void:
	if _checkpoint == null:
		return
	var task: Dictionary = _tasks[index]
	var entry := {"arm": int(task.get("arm", -1)), "pair": int(task.get("pair", 0)),
		"seed": int(task.get("seed", 0)), "record": _results[index]}
	if _run_id != "":
		entry["run"] = _run_id
	var line := JSON.stringify(entry)
	_checkpoint_lock.lock()
	_checkpoint.store_line(line)
	_checkpoint.flush()
	_checkpoint_lock.unlock()


## THE GAME IN PLAY (campaign 2026-12-16): one line into the checkpoint as
## a game STARTS — its arm, pair and seed and `"start": true`, no record —
## from the worker thread about to play it. A run that is killed or
## crashes leaves these lines for the games it was playing, and a resume
## names them ([method checkpoint_in_play]): a crash in the thread pool
## takes the whole process, so this is the only place that can still say
## which game it was. [method checkpoint_records] skips the line (it holds
## no record), so an older build's resume reads the file as before.
func _checkpoint_start(index: int) -> void:
	if _checkpoint == null:
		return
	var task: Dictionary = _tasks[index]
	var entry := {"arm": int(task.get("arm", -1)), "pair": int(task.get("pair", 0)),
		"seed": int(task.get("seed", 0)), "start": true}
	if _run_id != "":
		entry["run"] = _run_id
	var line := JSON.stringify(entry)
	_checkpoint_lock.lock()
	_checkpoint.store_line(line)
	_checkpoint.flush()
	_checkpoint_lock.unlock()


## The games a checkpoint says were STARTED and never recorded, by [method
## task_key], in the order they started: the games in play when the run
## stopped. Lines of another run ([param run_id]) and torn lines are
## skipped, as [method checkpoint_records] skips them.
static func checkpoint_in_play(path: String, run_id := "") -> PackedStringArray:
	var started := PackedStringArray()
	var seen := {}
	var recorded := {}
	if not FileAccess.file_exists(path):
		return started
	var parser := JSON.new()
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		if parser.parse(line) != OK or not (parser.data is Dictionary):
			continue
		var entry: Dictionary = parser.data
		if not entry.has("seed"):
			continue
		if run_id != "" and entry.has("run") and String(entry.run) != run_id:
			continue
		var key := task_key(entry)
		if entry.get("record") is Dictionary:
			recorded[key] = true
		elif bool(entry.get("start", false)) and not seen.has(key):
			seen[key] = true
			started.append(key)
	var out := PackedStringArray()
	for key in started:
		if not recorded.has(key):
			out.append(key)
	return out


## The run's own line's duel settings, carried into a replay line: a game
## is the same game only under the same rules, lives, ante, names,
## mulligan, match length, sideboarding, format and packs.
const REPLAY_FLAGS := ["--rules", "--rule", "--lives", "--ante", "--names", "--format",
	"--mulligan", "--best-of", "--sideboard", "--packs"]


## The command that plays ONE game of this run again, alone: its two decks
## in the seats the game had (deck A is the deck on the play, so game 0 of
## the replay is the game), its pilots, its seed, and the run's duel
## settings. In one process and one thread, unrated. As an argv.
func _replay_line(task: Dictionary) -> PackedStringArray:
	var on_play := bool(task.get("a_on_play", true))
	var names := [String(task.get("name_a", "")), String(task.get("name_b", ""))]
	var pilots := [String(task.get("profile_a", "wizard")), String(task.get("profile_b", "wizard"))]
	if not on_play:
		names.reverse()
		pilots.reverse()
	var line := PackedStringArray(["DeckLab/deck_lab.sh", "--deck-a", _deck_file_of(names[0]),
		"--deck-b", _deck_file_of(names[1]), "--profile-a", pilots[0], "--profile-b", pilots[1],
		"--seed", str(int(task.get("seed", 0))), "--games", "1"])
	var i := 0
	while i < _argv.size():
		if REPLAY_FLAGS.has(_argv[i]) and i + 1 < _argv.size():
			line.append_array(PackedStringArray([_argv[i], _argv[i + 1]]))
			i += 2
			continue
		i += 1
	line.append_array(PackedStringArray(["--procs", "1", "--jobs", "1", "--no-elo"]))
	return line


## "White Knights (wizard) on the play against Big Green (wizard)".
static func game_words(task: Dictionary) -> String:
	var on_play := bool(task.get("a_on_play", true))
	var first := ["name_a", "profile_a"] if on_play else ["name_b", "profile_b"]
	var second := ["name_b", "profile_b"] if on_play else ["name_a", "profile_a"]
	return "%s (%s) on the play against %s (%s)" % [String(task.get(first[0], "deck A")),
		String(task.get(first[1], "wizard")), String(task.get(second[0], "deck B")),
		String(task.get(second[1], "wizard"))]


## The file a deck of this run was loaded from, as a path from the project
## root — or its name, when no deck of that name was loaded from a file.
func _deck_file_of(deck_name: String) -> String:
	for deck in _deck_files:
		if (deck as DeckList).deck_name == deck_name:
			return String(_deck_files[deck]).trim_prefix("res://")
	return deck_name


## An argv as one line a shell takes back: a word with a space or a
## shell character is single-quoted.
static func shell_line(argv: PackedStringArray) -> String:
	var words := PackedStringArray()
	for word in argv:
		var plain := not word.is_empty()
		for c in word:
			if not (c.is_valid_identifier() or c.is_valid_int() or c in "-_./:=,+@%"):
				plain = false
				break
		words.append(word if plain else "'%s'" % word.replace("'", "'\\''"))
	return " ".join(words)


## A resume's word on the games that were in play when the run stopped
## (campaign 2026-12-16): each named, with the line that plays it alone,
## on stderr and into run.json's `resumed.in_play`. They are played again
## with the rest; if the run had crashed, the crash is in one of them.
func _note_in_play(tasks: Array) -> void:
	if _resume_in_play_keys.is_empty():
		return
	var wanted := {}
	for key in _resume_in_play_keys:
		wanted[key] = true
	var games: Array = []
	for task in tasks:
		if not wanted.has(task_key(task)):
			continue
		games.append({"arm": int(task.get("arm", -1)), "pair": int(task.get("pair", 0)),
			"seed": int(task.get("seed", 0)), "what": game_words(task),
			"replay": Array(_replay_line(task))})
	if games.is_empty():
		return
	_resume_notes["in_play"] = games
	if games.size() == 1:
		printerr("deck_lab: the run stopped with 1 game in play; it is played again now. If the run crashed, this is the game to play alone:")
	else:
		printerr("deck_lab: the run stopped with %d games in play; they are played again now. If the run crashed, one of them is the game to play alone:"
			% games.size())
	for game in games:
		printerr("  pair %d, seed %d: %s" % [int(game.pair), int(game.seed), String(game.what)])
		printerr("    " + shell_line(PackedStringArray(game.replay)))
	# THE REPORT BUNDLE of each (--bundle, 2026-12-18), written before they
	# are played again — that play may be the crash again.
	if _bundling:
		for task in tasks:
			if wanted.has(task_key(task)):
				_bundle_crash(task, "This game was in play when its run stopped (a crash, a kill or a power cut); if the run crashed, it is one of the games to play alone. Played again, a crash is the crash again.")


# --------------------------------------------- the sources a run plays --

## THE SOURCES THIS RUN PLAYS (campaign 2026-12-16; [LabSources] has the
## why). Every script a game can reach is compiled here, on the main
## thread, before the first game — none in the middle of one, on a worker
## thread, from a file that may have been saved since — and what the
## process compiled is stamped. A resume whose run started on other
## sources says so: its kept games and the ones it plays now are not one
## experiment.
func _take_sources() -> void:
	LabSources.warm_up()
	_sources_stamp = LabSources.stamp()
	_sources_moved = PackedStringArray()
	if _resume_dir != "" and _resume_sources != "" \
			and _resume_sources != LabSources.digest(_sources_stamp):
		_resume_notes["sources_changed"] = true
		printerr("deck_lab: the sources are not the ones this run started on (its %s keeps another digest): the games kept from the checkpoint were played on those, the games still to play are played on these"
			% RUN_JSON)


## After the games: which of the files the run compiled are not what they
## were at its start. The games themselves were played on the start's
## sources (compiled before them), so this is a note, not a failure — but
## the files on disk are no longer what played, and the report says so.
func _check_sources() -> void:
	if _sources_stamp.is_empty():
		return
	_sources_moved = LabSources.changed(_sources_stamp)
	if not _sources_moved.is_empty():
		printerr("deck_lab: " + _sources_sentence())


func _sources_sentence() -> String:
	return "%d source file%s changed while the run played (%s); every game was played on the sources as they were when the run started" % [
		_sources_moved.size(), "" if _sources_moved.size() == 1 else "s",
		LabSources.named(_sources_moved)]


## The report's line about it — nothing when nothing changed, so a report
## reads as it always has.
func _sources_report() -> PackedStringArray:
	if _sources_moved.is_empty():
		return PackedStringArray()
	return PackedStringArray(["", "NOTE: " + _sources_sentence() + "."])


## Why a dead worker's slice may NOT be played by a fresh worker: the
## sources changed since the run started, and a fresh process would
## compile them — its games would be other code than the rest of the
## run's. "" when a fresh worker may play it.
func _relaunch_refusal() -> String:
	if _sources_stamp.is_empty():
		return ""
	var moved := LabSources.changed(_sources_stamp)
	if moved.is_empty():
		return ""
	return ("deck_lab: %d source file%s changed since the run started (%s), so no worker is started again: "
		+ "it would compile them and play other code than the rest of the run.%s") % [moved.size(),
		"" if moved.size() == 1 else "s", LabSources.named(moved),
		"" if _out_absolute == "" else " `DeckLab/deck_lab.sh --resume %s` finishes the run on the sources as they are now." % _out_absolute]


## What --record left in OUT/records/ — `{}` when the switch was not
## given, so results.json keeps its keys otherwise.
func _records_json(opts: Dictionary) -> Dictionary:
	if String(opts.record) == "":
		return {}
	var out := {"filter": opts.record, "max": int(opts.record_max),
		"written": records_in(String(_duel_opts.get("record_dir", ""))),
		"dir": RECORDS_DIR}
	# THE REPORT BUNDLES (--bundle, 2026-12-18): a key only when asked for.
	if bool(opts.get("bundle", false)):
		out["bundles"] = bundles_in(String(_duel_opts.get("record_dir", "")))
	# THE GAMES THAT RAISED ENGINE ERRORS (--record errors, 2026-12-20).
	if String(opts.record) == "errors":
		out["errors"] = errors_json(_results, _tasks)
	return out


## THE NEXT LINE, or null. A tournament's is its own best N at five
## times the games (`--field OUT/top.txt`); a run with a matchup whose
## interval still straddles even is the same run at four times the
## games; a decided run suggests nothing. The argv is this run's own
## line with the flags that change taken out and put back — so
## every other switch (packs, pilots, rules, format) carries over
## unchanged, which is the point of a next line a program can run.
func _next_step(mode: String, opts: Dictionary, out_dir: String,
		per_pair_stats: Array) -> Variant:
	if mode == "tournament":
		var again := argv_without(_argv, ["--field", "--games", "--out"], ["--dry-run"])
		again.append_array(["--field", out_dir.path_join("top.txt"),
			"--games", str(int(opts.games) * 5), "--out", out_dir + "_top"])
		return {"why": "the field's best %d at five times the games, against the same gauntlet"
			% int(opts.top), "argv": again}
	var undecided := 0
	for stats in per_pair_stats:
		var winrate: Dictionary = stats.winrate
		if float(winrate.low) < 0.5 and float(winrate.high) > 0.5:
			undecided += 1
	if undecided == 0:
		return null
	var again := argv_without(_argv, ["--games", "--out"], ["--dry-run", "--no-elo"])
	again.append_array(["--games", str(int(opts.games) * 4),
		"--out", out_dir + "_more", "--no-elo"])
	return {"why": "%d of %d matchup(s) still straddle even at %d %s: four times the games, unrated"
		% [undecided, per_pair_stats.size(), int(opts.games),
			"matches" if opts.best_of != MatchState.FREE_PLAY else "games"],
		"argv": again}


## [param argv] without every `FLAG VALUE` pair whose flag is in
## [param value_flags] and every bare flag in [param toggles].
static func argv_without(argv: PackedStringArray, value_flags: Array,
		toggles: Array) -> Array:
	var kept: Array = []
	var skip := false
	for arg in argv:
		if skip:
			skip = false
			continue
		if value_flags.has(arg):
			skip = true
			continue
		if toggles.has(arg):
			continue
		kept.append(arg)
	return kept


## What every game of a run plays under, from the parsed flags — the
## duel settings the class doc lists, and the match parameters. Read by
## the worker threads (and shipped to the worker processes) through
## [member _duel_opts]; built here so a plain run and a sweep cannot
## drift apart on it.
## The plan a `--dry-run` prints, from the same decks and pairs the run
## would play. Games are counted the way the work list counts them —
## pairs × --games — and the estimate is in games even for a best-of
## match, at the fewest games a match can take.
func _plan_of(mode: String, opts: Dictionary, decks: Array[DeckList], pairs: Array,
		contestants: int, field: Array[DeckList], random_index: int,
		out_dir: String, jobs: int, unit: String) -> Dictionary:
	var deck_rows: Array = []
	for deck in decks:
		deck_rows.append(_deck_plan_row(deck))
	var total: int = pairs.size() * int(opts.games)
	var games_at_least := total
	if unit == "matches":
		games_at_least = total * int(ceil(float(opts.best_of) / 2.0))
	var plan := {
		"tool": "deck_lab", "mode": mode,
		"decks": deck_rows, "matchups": pairs.size(),
		"games_per_matchup": int(opts.games), "unit": unit, "total": total,
		"seed": int(opts.seed), "jobs": jobs,
		"procs": _process_count(opts, total),
		"profile_a": opts.profile_a, "profile_b": opts.profile_b,
		"packs": _packs_in_force, "packs_on": packs_on(),
		"rated": not bool(opts.no_elo),
		"format": opts.format, "rules": opts.rules,
		"out": out_dir,
		"estimate": LabConsole.estimate(games_at_least, _process_count(opts, total)),
	}
	if mode == "tournament":
		plan["field"] = deck_rows.slice(0, contestants)
		plan["gauntlet"] = deck_rows.slice(contestants)
		plan["top"] = int(opts.top)
	if random_index >= 0:
		var field_rows: Array = []
		for deck in field:
			field_rows.append(_deck_plan_row(deck))
		plan["field"] = field_rows
	if opts.best_of != MatchState.FREE_PLAY:
		plan["best_of"] = opts.best_of
		plan["sideboard"] = opts.sideboard
	if _is_unfair_run(opts):
		plan["challenge"] = "unfair-current-hand"
	# Present only when asked for, like the keys above.
	if bool(opts.get("cards", false)):
		plan["cards"] = true
	if String(opts.record) != "":
		plan["record"] = opts.record
	if bool(opts.get("bundle", false)):
		plan["bundle"] = true
	return plan


func _deck_plan_row(deck: DeckList) -> Dictionary:
	return {"name": deck.deck_name, "file": String(_deck_files.get(deck, "")),
		"cards": deck.cards.size(), "sideboard": deck.sideboard.size()}


func _duel_options(opts: Dictionary) -> Dictionary:
	return {
		"lives": opts.lives, "ante": opts.ante, "names": opts.names,
		"mulligan": opts.mulligan, "rules": opts.rules,
		"rule_overrides": opts.rule_overrides,
		# THE MATCH PARAMETERS. `format` rides along because the sideboard
		# step has to keep a deck legal in the format the run required.
		"best_of": opts.best_of, "sideboard": opts.sideboard,
		"format": opts.format,
		# THE GAME LOGS (--record): the filter and the cap ride along so a
		# worker process records exactly as a thread would; `record_dir`
		# is set by the caller once the output folder is known.
		"record": opts.record, "record_max": opts.record_max,
	}


## The run's records grouped by the pair that played them, one Array
## per pair in pair order, each in task order: one pass over the tasks,
## however many pairs there are. A task's `pair` is its index into the
## caller's pair list.
func _records_by_pair(pair_count: int) -> Array:
	var by_pair: Array = []
	by_pair.resize(pair_count)
	for pair_index in pair_count:
		by_pair[pair_index] = []
	for i in _tasks.size():
		(by_pair[int(_tasks[i].pair)] as Array).append(_results[i])
	return by_pair


## Play every work order in [member _tasks] into [member _results], in
## parallel, and return the seconds it took — or a negative number when a
## record is missing, which is a worker that stopped on an error: the
## message is printed here and the caller exits 1.
##
## FANS OUT ACROSS PROCESSES when that is faster, which is nearly always.
## Measured on an idle 22-core machine, 240 games: the thread pool peaks
## at 18.1 games/s (four threads) and falls to 4.4 at twenty-two, while
## four separate single-threaded PROCESSES do 61.3 and twenty do 155.5 —
## 8.6x the pool, still climbing. Whatever serialises the work (the VM,
## the allocator, the pool itself) is inside one process, and separate
## processes step around it.
##
## SAFE BECAUSE THE TASK LIST IS ALREADY DECIDED. Every seed is computed
## by the caller, before any game runs, so a slice played in another
## process is the same game with the same rolls — proven rather than
## assumed: a matchup run on its own writes a byte-identical
## `matchups.csv` row to the same matchup inside a `--matrix` sweep.
##
## FALLS BACK RATHER THAN FAILING. If a child cannot be spawned (a
## sandbox, no executable path, a full disk for the slice files), the
## in-process pool runs the same work and the only cost is time. That is
## the fallback for a fan-out that could not START; a child that dies
## once it is running is replaced by another for the same slice (see
## THE RETRY under [method _gather]), never by the pool.
func _play_tasks(opts: Dictionary, jobs: int, unit: String) -> float:
	# THE CHECKPOINT AND THE RESUME (2026-09-27) wrap the play: a record
	# the checkpoint already holds is taken as played, the rest are the
	# run, and every record lands in the checkpoint as it is made. The
	# pool and the fan-out see only the tasks left to play, so a resumed
	# run's progress counts what it has to do.
	var all_tasks := _tasks
	var all_results := _results
	var pending := _pending()
	var reused := all_tasks.size() - pending.size()
	_resumed = {"reused": reused, "played": pending.size()}
	if reused > 0:
		print("resuming %s: %s of %s %s already played, %s to go"
			% [_resume_dir, LabConsole.commas(reused), LabConsole.commas(all_tasks.size()),
				unit, LabConsole.commas(pending.size())])
		_tasks = []
		for i in pending:
			_tasks.append(all_tasks[i])
		_results = []
		_results.resize(_tasks.size())
	_note_in_play(all_tasks)
	var elapsed := 0.0
	if not _tasks.is_empty():
		_checkpoint_open()
		_errors_watch()
		elapsed = _play_pending(opts, jobs, unit)
		_errors_unwatch()
		_checkpoint_close()
	if reused > 0:
		for k in pending.size():
			all_results[pending[k]] = _results[k]
		_tasks = all_tasks
		_results = all_results
	_check_sources()
	# THE REPORT BUNDLES (--bundle, 2026-12-18): after every game, on this
	# thread, while nothing else plays ([method _bundle_records]).
	if _bundling:
		_bundle_records()
	return elapsed


func _play_pending(opts: Dictionary, jobs: int, unit: String) -> float:
	var started_at := Time.get_ticks_msec()
	var procs := _process_count(opts, _tasks.size())
	var fanned := procs > 1 and _fan_out(procs, unit, started_at)
	if not fanned:
		# THE FIRST GAME ALONE, ON THIS THREAD (campaign 2026-12-22, bduel-1).
		# One run in five died at its start with signal 11 and a backtrace
		# of one libc frame, on a line that does nothing (`if not
		# pilot.profile.forecasts_tactics:`). No static of ours. MEASURED:
		# twelve threads on a freshly compiled script of operators whose
		# operand types the compiler does not know kill the engine in the
		# first round; run once by one thread first, or with typed
		# operands, they never do
		# (tests/tools/test_c1222b_bduel_lab_first_game.gd). THE READING
		# (Godot's gdscript_vm.cpp, OPCODE_OPERATOR): the VM writes such an
		# operator's own function into the SHARED bytecode the first time
		# the instruction runs — the signature, then the pointer, and a
		# reader takes no lock — so a second thread running the same
		# never-run instruction in between calls a null pointer. The pool's
		# threads start their first games in lockstep on bytecode nobody
		# has run. So the run's
		# first game is played here before the pool starts: the hot path
		# has run once on one thread, and what is still cold is met by one
		# thread at a time. The same task, seed and record slot: the games
		# are the ones they were; one thread (`--jobs 1`) has nobody to
		# race and keeps its pool.
		var first := 1 if jobs != 1 and not _tasks.is_empty() else 0
		if first > 0:
			_run_one_game(0)
			_progress(_done_so_far(), _tasks.size(),
				(Time.get_ticks_msec() - started_at) / 1000.0, unit, _tasks.size() == 1)
		if _tasks.size() > first:
			var group := WorkerThreadPool.add_group_task(
				_run_from.bind(first), _tasks.size() - first, jobs, true, "deck_lab")
			# WAITED ON IN A POLLING LOOP RATHER THAN ONE BLOCKING CALL, so the
			# run can say how far along it is. A 10,000-game matchup is ten
			# minutes and a matrix sweep an hour; before this the tool printed a
			# header and then nothing at all, which is indistinguishable from a
			# hang — and this project has lost hours to exactly that ambiguity.
			# The wait itself is unchanged (the pool's own threads do the work,
			# and `wait_for_group_task_completion` still frees the group).
			_watch(group, _tasks.size(), unit, started_at)
	var elapsed := (Time.get_ticks_msec() - started_at) / 1000.0
	var missing := missing_records(_results)
	if missing > 0:
		printerr("deck_lab: %d of %d games produced no record — a worker stopped on an error (see above)"
			% [missing, _results.size()])
		return -1.0
	return elapsed


## One work order, run on a worker thread. Writes ONLY _results[index] and
## the shared finished-game counter (one lock, for the progress bar — see
## THE TERMINAL at the foot of this file). In free play the order is one
## duel; with `--best-of` it is a whole MATCH, and every figure in the
## record is then a match figure.
func _run_one_game(index: int) -> void:
	_checkpoint_start(index)
	_results[index] = _play_task(_tasks[index])
	_checkpoint_record(index)
	_land_cards(index)
	# THE ONLY LOCK IN THE RUN, held for one increment per game — and a
	# game is a tenth of a second of work, so the contention is nil. It
	# exists so the main thread can draw a progress bar; it touches
	# nothing any result is computed from, which is why a seeded run is
	# byte-for-byte what it was before the bar existed.
	_progress_lock.lock()
	_games_done += 1
	_progress_lock.unlock()


## The pool's work order [param index], counted past the [param first]
## games this thread played alone before the pool started ([method
## _play_pending]).
func _run_from(index: int, first: int) -> void:
	_run_one_game(index + first)



# ------------------------------------------------- the process fan-out --

## The hidden flag that turns this script into a worker. Not in `--help`
## and not in the flag tables: it is an implementation detail of a run,
## not something to type.
const WORKER_FLAG := "--worker"

## How many processes to fan out over when nobody says.
##
## EIGHT, and both halves of that are measured. Throughput keeps climbing
## past it (16 processes 145 games/s, 20 gives 155), but each process is
## a whole Godot holding the card pool — 235 MB, measured — so eight is
## about 1.9 GB, which fits on a machine that also has a browser open.
## Somebody with the RAM and the cores should pass `--procs 16`; that is
## what the flag is for. (2026-12-16: a process is about 700 MB now, so
## the default also stops at what half the free memory holds — [method
## auto_procs].)
const AUTO_PROCS := 8

## Below this there is nothing to gain: a short run finishes in-process
## before a fan-out has even begun playing.
##
## RETUNED 2026-12-16 (smoothness campaign, slab-1), from 40, sized on "a
## process costs ~1.5 s to start". Measured that day: a process spends
## about 4.4 s before its first game and after its last (5.8 s before the
## same campaign cut what every start compiles), and plays 2.1 games a
## second on one thread; in one process four threads play only 3.55,
## because every thread queues on Godot's one object lock — each game
## costs 2 to 2.3 times as much beside three others (DeckLab/README.md,
## "Performance"). Processes share no lock: eight of them (five where the
## free memory holds no more) catch the four threads at about 21 to 26
## games — estimated from those numbers, the fan-out itself could not be
## timed on the shared desk. 32, four games a process, is where the starts
## have paid for themselves either way (about a quarter faster with eight,
## a tenth with five).
const FAN_OUT_FLOOR := 32


## How many worker processes this run should use. `--procs 1` turns the
## fan-out off; `--procs 0` (the default) decides from the size of the run.
func _process_count(opts: Dictionary, task_count: int) -> int:
	var asked := int(opts.get("procs", 0))
	if asked > 0:
		return asked
	if task_count < FAN_OUT_FLOOR:
		return 1
	return auto_procs(OS.get_processor_count(), free_memory())


## WHAT ONE WORKER PROCESS HOLDS (campaign 2026-12-16): about 700 MB at its
## peak, measured on 387fcfce (the engine and the AI compiled, the game
## scripts the project's autoloads compile, the 897-card pool and a game in
## play) — three times the 235 MB of 2026-09-25 that [constant AUTO_PROCS]
## was sized on. Eight of them are 5.6 GB, which on the desk this was
## measured on (12.8 GB, 7 GB free) sends everything else to swap.
const BYTES_PER_PROCESS := 700_000_000


## How many worker processes a run uses when nobody says: [constant
## AUTO_PROCS], never more than the cores, and never more than half of the
## memory the machine has free holds ([constant BYTES_PER_PROCESS] each; a
## machine that cannot say, [param available] -1, is taken at the cores).
## The games are the same at any count — only the clock moves.
static func auto_procs(cores: int, available: int) -> int:
	var procs := mini(AUTO_PROCS, maxi(1, cores))
	if available > 0:
		procs = mini(procs, maxi(1, int(available / 2 / BYTES_PER_PROCESS)))
	return procs


## A slice is asked of a child this many times before the run is given
## up — the first child and two more. See THE RETRY under [method _gather].
const FAN_ATTEMPTS := 3

## The name a child writes its answer under until the answer is whole.
const SLICE_PART := ".part"

## Where a slice stands, from [method _slice_status].
const SLICE_RUNNING := 0
const SLICE_LANDED := 1
const SLICE_DEAD := 2


## Play [member _tasks] in [param procs] child processes. Returns false
## only if the fan-out could not START — no executable path, a slice file
## that cannot be written, a child that cannot be spawned — in which case
## the caller runs the work in-process and nothing is lost but time.
##
## Once the children are running the answer is true whatever becomes of
## them. A child that dies is replaced by another for the same slice
## ([method _gather]); a slice no child can finish leaves its records
## missing, which the caller reports. It is NEVER replayed in-process:
## that was the rule until 2026-09-26, and the first thousand-deck
## tournament (430,000 games, 3 h 21 m) ended with one slice's file empty,
## all eight slices thrown away, and every game started again in the
## thread pool — which crashed within the minute. A game that kills
## three children would kill the parent too, and with it the slices that
## did come back.
func _fan_out(procs: int, unit: String, started_at: int) -> bool:
	var exe := OS.get_executable_path()
	if exe == "":
		return false
	var root := ProjectSettings.globalize_path("res://")
	sweep_stale_fans(OS.get_user_data_dir())
	var dir := OS.get_user_data_dir().path_join("deck_lab_fan_%d" % Time.get_ticks_usec())
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		return false
	# Contiguous slices, so a child's own indices are its slice offset plus
	# its position — the parent puts each record back exactly where the
	# in-process run would have.
	var per := int(ceil(float(_tasks.size()) / float(procs)))
	var slices: Array = []
	for p in procs:
		var lo := p * per
		if lo >= _tasks.size():
			break
		var slice := {"lo": lo, "hi": mini(lo + per, _tasks.size()),
			"in": dir.path_join("slice_%d.json" % p),
			"out": dir.path_join("done_%d.json" % p),
			"beat": dir.path_join("beat_%d.txt" % p),
			"pid": 0, "attempts": 0, "landed": false}
		var f := FileAccess.open(String(slice["in"]), FileAccess.WRITE)
		if f == null:
			_clean_fan(dir, _slice_pids(slices))
			return false
		f.store_string(JSON.stringify(_worker_payload(lo, int(slice["hi"]))))
		f.close()
		if not _launch(exe, root, slice):
			_clean_fan(dir, _slice_pids(slices))
			return false
		slices.append(slice)
	_gather(slices, exe, root, unit, started_at)
	_clean_fan(dir, _slice_pids(slices))
	return true


## Start — or start again — the child for one slice. The slice's own
## file is already on disk; whatever an earlier child left behind (a
## heartbeat, an answer that was not one) goes first, so the parent
## cannot take the old attempt's leavings for the new one's.
func _launch(exe: String, root: String, slice: Dictionary) -> bool:
	if int(slice["pid"]) > 0 and OS.is_process_running(int(slice["pid"])):
		OS.kill(int(slice["pid"]))
	# EACH CHILD LOGS BESIDE ITS HEARTBEAT (campaign 2026-12-07): without
	# `--log-file` every worker wrote the player's own user://logs/godot.log,
	# and eight of them rotated the player's last game log away. The log goes
	# with the folder ([method _clean_fan], [method _stale_fan_files]); a
	# relaunch removes the old one, so Godot never rotates it under a name
	# the sweep does not know.
	var log_path := String(slice["beat"]).get_basename() + ".log"
	for stale in [String(slice["out"]), String(slice["out"]) + SLICE_PART,
			String(slice["beat"]), log_path]:
		if FileAccess.file_exists(stale):
			DirAccess.remove_absolute(stale)
	# `--no-header` on every child: without it each one greets the
	# terminal with Godot's version line and a fanned-out run opens
	# with eight identical banners (caught by running it, 2026-09-05).
	# The shell already passes it for the parent.
	# TWO WAYS IN, because there are two kinds of binary. From a
	# checkout the child is `--script simulate.gd`, the route the
	# shell uses. From the SHIPPED GAME that flag does nothing: a
	# release export template ignores `--script` and launches the
	# title screen instead (measured 2026-09-05 — the children ran
	# the game, never wrote a slice, and the parent polled until the
	# run was killed). There the way in is the game's own
	# `--deck-lab`, which `MainScreen._ready` intercepts.
	var child_args := PackedStringArray(["--headless", "--no-header", "--log-file", log_path])
	if OS.has_feature("template"):
		child_args.append_array(PackedStringArray(["--", "--deck-lab",
			WORKER_FLAG, String(slice["in"]), String(slice["out"]), String(slice["beat"])]))
	else:
		child_args.append_array(PackedStringArray(["--path", root,
			"--script", "res://DeckLab/simulate.gd", "--",
			WORKER_FLAG, String(slice["in"]), String(slice["out"]), String(slice["beat"])]))
	var pid := OS.create_process(exe, child_args)
	if pid <= 0:
		return false
	slice["pid"] = pid
	slice["attempts"] = int(slice["attempts"]) + 1
	return true


## Wait for the slices, reporting as the games land, and put each child's
## records back into the places its tasks came from. Returns false when a
## slice could not be had; its records are then missing and the caller
## says so.
##
## PER GAME, NOT PER SLICE (2026-09-11). A child writes its records
## once, at the very end, so the only thing the parent could count was
## slices — and with eight of them a 3,000-game run sat at 0% for
## nineteen seconds and then finished. (It was worse than that: the
## call below passed `procs` where the signature takes `finished`, a
## non-zero int is `true`, and so every fanned-out run — which is every
## run of 40 games or more, i.e. the default — drew NO progress at all.
## Found by running one and reading the terminal, 2026-09-11.) Each
## child now rewrites a four-byte file with its count four times a
## second and the parent sums them, so the bar and the estimate see
## games finishing the way the in-process pool does.
##
## THE RETRY (2026-09-26). A child that goes without an answer — killed
## for memory, crashed on a game, or (the case that taught this) killed
## by the parent itself mid-write — is replaced by a fresh child for the
## same slice, FAN_ATTEMPTS children in all, while the others play on.
## The slice's file is still on disk, so nothing is re-decided: the
## retried games are the same games with the same seeds. A slice that
## is still not there after the last child stops the run, saying which
## games are unplayed and which one the last heartbeat was on — the one
## to play alone to see what kills a worker.
func _gather(slices: Array, exe: String, root: String, unit: String,
		started_at: int) -> bool:
	var played := PackedInt32Array()
	played.resize(slices.size())
	while true:
		var games := 0
		var waiting := 0
		for s in slices.size():
			var slice: Dictionary = slices[s]
			if not bool(slice["landed"]):
				var status := _slice_status(slice)
				if status == SLICE_LANDED and not _take_slice(slice):
					status = SLICE_DEAD
				if status == SLICE_DEAD:
					# The heartbeat before `_launch` clears it, so the
					# abandon line names the game the last child was on
					# and not "game 1" (2026-09-26).
					var last_beat := _slice_beat(String(slice["beat"]))
					var refusal := _relaunch_refusal()
					if int(slice["attempts"]) >= FAN_ATTEMPTS or refusal != "" \
							or not _launch(exe, root, slice):
						printerr(_abandon_message(s, slice, last_beat))
						_bundle_abandoned(slice, last_beat)
						if refusal != "":
							printerr(refusal)
						return false
					printerr("deck_lab: slice %d of %d came back without its records — a fresh worker is playing it (attempt %d of %d)"
						% [s + 1, slices.size(), int(slice["attempts"]), FAN_ATTEMPTS])
			if bool(slice["landed"]):
				played[s] = int(slice["hi"]) - int(slice["lo"])
			else:
				waiting += 1
				# NEVER BACKWARDS: a read that lands mid-write sees a
				# shorter number, and a bar that goes down is a bug report.
				# (A retried slice's bar waits where the first child left
				# it until the second one has caught up, for the same
				# reason.)
				played[s] = maxi(played[s], _slice_beat(String(slice["beat"])))
			games += played[s]
		if waiting == 0:
			break
		_progress(games, _tasks.size(),
			(Time.get_ticks_msec() - started_at) / 1000.0, unit, false)
		OS.delay_msec(200)
	_progress(_tasks.size(), _tasks.size(),
		(Time.get_ticks_msec() - started_at) / 1000.0, unit, true)
	return true


## Where one slice stands. Its answer exists only whole — the child
## writes under another name and renames when it has closed the file
## (see [method _run_worker]) — so a file is a landing, and no file from
## a process that is gone is a death. The file is looked at again after
## the process because a child that renamed and exited between the two
## looks has landed, not died.
func _slice_status(slice: Dictionary) -> int:
	if FileAccess.file_exists(String(slice["out"])):
		return SLICE_LANDED
	if int(slice["pid"]) > 0 and OS.is_process_running(int(slice["pid"])):
		return SLICE_RUNNING
	return SLICE_LANDED if FileAccess.file_exists(String(slice["out"])) else SLICE_DEAD


## A landed slice's records, into the places its tasks came from. False
## when the file is not a whole slice — one record per task — which the
## retry treats as no file at all.
func _take_slice(slice: Dictionary) -> bool:
	var records: Variant = slice_records(String(slice["out"]))
	var lo := int(slice["lo"])
	if not (records is Array) or (records as Array).size() != int(slice["hi"]) - lo:
		return false
	for i in (records as Array).size():
		_results[lo + i] = (records as Array)[i]
		_checkpoint_record(lo + i)
		_land_cards(lo + i)
	slice["landed"] = true
	return true


## What a child wrote, or null when that is not a slice: nothing, part of
## one, or not an array. Parsed through an instance so that a bad file is
## a quiet null for the retry to act on rather than an engine error in
## the log — the static `JSON.parse_string` prints one, and the first
## thousand-deck tournament's log ends with it.
static func slice_records(path: String) -> Variant:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return null
	var json := JSON.new()
	if json.parse(text) != OK:
		return null
	return json.data if json.data is Array else null


## The last word on a slice no child could finish: which games of the
## run are unplayed, and the one the last heartbeat was on, by its pair
## and seed — the thing to play alone. [param last_beat] is the count
## the heartbeat held before a relaunch cleared the file (see
## [method _gather]); the file itself when not given.
func _abandon_message(index: int, slice: Dictionary, last_beat := -1) -> String:
	var lo := int(slice["lo"])
	var hi := int(slice["hi"])
	if last_beat < 0:
		last_beat = _slice_beat(String(slice["beat"]))
	var at := mini(lo + last_beat, hi - 1)
	var task: Dictionary = _tasks[at]
	var message := ("deck_lab: slice %d died %d times — games %d to %d are unplayed and the run is not a result. "
		+ "The last heartbeat was on game %d (pair %s, seed %s).") % [index + 1,
		int(slice["attempts"]), lo + 1, hi, at + 1, str(task.get("pair", "?")),
		str(task.get("seed", "?"))]
	# WHICH GAME, IN WORDS AND AS A LINE (campaign 2026-12-16): the decks
	# and pilots of that game, and the command that plays it alone.
	if task.has("name_a") and task.has("name_b"):
		message += "\n  %s\n    %s" % [game_words(task), shell_line(_replay_line(task))]
	return message


func _slice_pids(slices: Array) -> Array:
	var pids: Array = []
	for slice in slices:
		if int(slice["pid"]) > 0:
			pids.append(int(slice["pid"]))
	return pids


## JSON numbers are doubles when read back. A seed above 2^53 used to
## change the game just by enabling --procs: 9007199254740993 became
## 9007199254740992, 17 turns became 38 (2026-09-13). Carry seeds as
## decimal strings on this private wire, then restore ints before play.
## A shallow copy keeps the parent's task and report seed untouched.
##
## THE PILES GO ONCE (2026-09-26). A task used to carry both decks and
## both sideboards in full, so a slice of 54,000 tasks — a thousand-deck
## tournament's eighth — was 120 MB of JSON for a child to parse into
## six million strings. The payload now carries a table of the distinct
## piles and each task the four indices into it; [method _run_worker]
## puts the arrays back before a game is played, so the child plays the
## same task it always did.
func _worker_payload(lo: int, hi: int) -> Dictionary:
	var piles: Array = []
	var pile_index := {}
	var tasks: Array = []
	for i in range(lo, hi):
		var task: Dictionary = _tasks[i].duplicate()
		task["seed"] = str(task["seed"])
		for key in PILE_KEYS:
			if task.has(key):
				task[key] = _pile_slot(task[key], piles, pile_index)
		tasks.append(task)
	var payload := {"offset": lo, "duel": _duel_opts, "tasks": tasks,
		"piles": piles, "parent": OS.get_process_id()}
	# THE PACKS RIDE THE PAYLOAD, not the command line: a child is a
	# fresh engine reading the player's own settings, and `--packs all`
	# in the parent would otherwise be a child that plays proxies
	# (2026-09-25). Absent when the switch was not given: a child then
	# plays the base cards, as the parent does ([method base_cards_by_default]).
	if _packs_in_force != null:
		payload["packs"] = _packs_in_force
	# THE SOURCES THE PARENT PLAYS (campaign 2026-12-16): a child compiles
	# the files as they are when it starts, so it is told what they were
	# when the run did, and refuses other ones ([method _run_worker]).
	if not _sources_stamp.is_empty():
		payload["sources"] = _sources_stamp
	return payload


## The task keys that hold a pile of card names — the two decks and the
## two sideboards — and travel to a child as indices into the payload's
## pile table.
const PILE_KEYS := ["deck_a", "deck_b", "sb_a", "sb_b"]


## The slot of [param pile] in the payload's table, adding it on first
## sight. Keyed by content: two tasks of the same deck share one entry,
## and two decks that happen to hold the same sixty cards are the same
## pile to a game.
static func _pile_slot(pile: Array, piles: Array, pile_index: Dictionary) -> int:
	var key := ",".join(PackedStringArray(pile))
	if not pile_index.has(key):
		pile_index[key] = piles.size()
		piles.append(pile)
	return int(pile_index[key])


## How many games a child has finished, from the little file it rewrites
## as it plays. Nothing here may fail a run: a heartbeat that is missing,
## empty or half-written reads as 0, the caller keeps the largest count it
## has seen, and the worst case is the slice-sized bar this replaced.
func _slice_beat(path: String) -> int:
	if not FileAccess.file_exists(path):
		return 0
	var text := FileAccess.get_file_as_string(path).strip_edges()
	return text.to_int() if text.is_valid_int() else 0


## Stop any children still running and remove the slice directory.
func _clean_fan(dir: String, pids: Array) -> void:
	for pid in pids:
		if OS.is_process_running(int(pid)):
			OS.kill(int(pid))
	var d := DirAccess.open(dir)
	if d != null:
		for file_name in d.get_files():
			d.remove(file_name)
	DirAccess.remove_absolute(dir)


## THE LEAVINGS OF A RUN THAT WAS KILLED (2026-12-07). A fanned-out run
## removes its folder when it ends ([method _clean_fan]); one killed before
## that — the MCP server's cancel and timeout stop the whole process group
## with SIGKILL, and so does the out-of-memory killer — left the folder and
## its slices in the player's profile for good, one more each time. So a
## run about to fan out first sweeps [param base] (the user folder) of the
## folders whose run is gone, and ONLY those: a folder named exactly as
## [method _fan_out] names one, holding nothing but the Lab's own files
## (slices, answers, heartbeats — no subfolder, nothing else), whose every
## slice names its parent's pid (the payload's `parent`) and no such
## process runs, and in which nothing changed for [param min_age] seconds.
## Anything else is left as it is. Where a pid cannot be asked (Windows)
## nothing is swept. Returns how many folders went.
static func sweep_stale_fans(base: String, min_age := FAN_STALE_SECONDS) -> int:
	var top := DirAccess.open(base)
	if top == null:
		return 0
	var named := RegEx.create_from_string("^deck_lab_fan_[0-9]+$")
	var swept := 0
	for folder in top.get_directories():
		if named.search(folder) == null:
			continue
		var path := base.path_join(folder)
		var files := _stale_fan_files(path, min_age)
		if files.is_empty():
			continue
		for file_name in files:
			DirAccess.remove_absolute(path.path_join(file_name))
		if DirAccess.remove_absolute(path) == OK:
			swept += 1
	return swept


## Nothing changed in a dead run's folder for this long before it is swept
## — a second guard beside the parent's pid.
const FAN_STALE_SECONDS := 600

## How much of a slice is read for its parent's pid: the payload's keys are
## written sorted (`duel`, `offset`, `packs`, `parent`, ...), so the pid
## sits ahead of the piles and the tasks, which may be megabytes.
const FAN_HEAD_BYTES := 65536


## The files of [param path] when it is a dead run's fan-out folder
## ([method sweep_stale_fans]'s every rule), or none.
static func _stale_fan_files(path: String, min_age: int) -> PackedStringArray:
	var none := PackedStringArray()
	var d := DirAccess.open(path)
	if d == null:
		return none
	d.include_hidden = true
	if not d.get_directories().is_empty():
		return none
	var own := RegEx.create_from_string("^(slice_[0-9]+\\.json|done_[0-9]+\\.json(\\.part)?|beat_[0-9]+\\.(txt|log))$")
	var slice := RegEx.create_from_string("^slice_[0-9]+\\.json$")
	var files := d.get_files()
	var now := int(Time.get_unix_time_from_system())
	var slices := 0
	for file_name in files:
		if own.search(file_name) == null:
			return none
		var file_path := path.path_join(file_name)
		if now - int(FileAccess.get_modified_time(file_path)) < min_age:
			return none
		if slice.search(file_name) != null:
			var parent := _slice_parent(file_path)
			if parent <= 0 or _parent_alive(parent):
				return none
			slices += 1
	return files if slices > 0 else none


## The parent's pid a slice file records, or 0 when it is not a slice the
## Lab wrote ([method _worker_payload], stringified with its keys sorted).
static func _slice_parent(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var head := f.get_buffer(mini(f.get_length(), FAN_HEAD_BYTES)).get_string_from_ascii()
	f.close()
	if not head.begins_with("{\"duel\":"):
		return 0
	var found := RegEx.create_from_string("\"parent\":([0-9]+)[,}]").search(head)
	return found.get_string(1).to_int() if found != null else 0


## How often a child says how far it has got — the same quarter-second
## the parent's own bar redraws at, so the bar moves as smoothly in a
## fanned-out run as in an in-process one.
##
## AND IT IS FREE, measured rather than assumed (2026-09-11): the same
## 3,000-game fanned duel, three runs each way, took 21.0 / 21.2 / 20.6 s
## with the heartbeat and 20.8 / 21.4 / 19.8 s with it raised out of
## reach. The difference between the means is 0.26 s and the spread
## inside either group is bigger than that — the write is four bytes into
## a file the OS never has to put on a disk.
const WORKER_BEAT_MS := 250


## THE CHILD. Plays a slice and writes its records; says nothing, decides
## nothing, and never touches the report. [param beat_path], when the
## parent names one, is the one thing it does say: the count of games it
## has finished, rewritten as it plays, which is where the parent's
## progress bar and its estimate come from.
func _run_worker(in_path: String, out_path: String, beat_path := "") -> int:
	var text := FileAccess.get_file_as_string(in_path)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		printerr("deck_lab worker: cannot read %s" % in_path)
		return 1
	var payload: Dictionary = parsed
	if payload.has("packs"):
		var refusal := enable_packs(Array(payload["packs"]))
		if refusal != "":
			printerr("deck_lab worker: %s" % refusal)
			return 1
	else:
		var refusal := base_cards_by_default()
		if refusal != "":
			printerr("deck_lab worker: %s" % refusal)
			return 1
	# THE SOURCES (campaign 2026-12-16): compiled up front like the
	# parent's, then held against the parent's stamp — a file saved since
	# the run started is other code, and its games would not be the run's.
	LabSources.warm_up()
	var parent_sources: Variant = payload.get("sources", {})
	if parent_sources is Dictionary:
		var moved := LabSources.changed(parent_sources)
		if not moved.is_empty():
			printerr("deck_lab worker: %d source file%s changed since the run started (%s); this worker would play other code than the rest of the run, so it plays nothing"
				% [moved.size(), "" if moved.size() == 1 else "s", LabSources.named(moved)])
			return 1
	_duel_opts = payload.get("duel", {})
	_tasks = payload.get("tasks", [])
	var piles: Array = payload.get("piles", [])
	_results.resize(_tasks.size())
	var last_beat := Time.get_ticks_msec()
	var parent := int(payload.get("parent", 0))
	var last_look := 0   # the first look is before the first game
	# A worker watches its own games' errors (--record errors): they ride
	# its records home ([method _errors_watch]).
	_errors_watch()
	for i in _tasks.size():
		# AN ORPHAN STOPS (2026-09-26). A parent killed with the driver
		# — Ctrl-C on the shell, `kill` on the pid — took its children's
		# answers with it but not the children: eight engines went on
		# playing a run nobody would read, for hours. The parent's pid
		# rides the payload; every couple of seconds the child looks,
		# and when it is gone the child leaves without writing.
		if parent > 0 and Time.get_ticks_msec() - last_look >= PARENT_LOOK_MS:
			last_look = Time.get_ticks_msec()
			if not _parent_alive(parent):
				printerr("deck_lab worker: the run that started this worker is gone; stopping")
				_errors_unwatch()
				return 1
		_tasks[i]["seed"] = int(_tasks[i]["seed"])
		# The piles back from the table (see `_worker_payload`); a
		# payload without one carries the arrays in place.
		if not piles.is_empty():
			for key in PILE_KEYS:
				if _tasks[i].has(key) and not (_tasks[i][key] is Array):
					_tasks[i][key] = piles[int(_tasks[i][key])]
		var record := _play_task(_tasks[i])
		# `rng` is a RandomNumberGenerator — used inside a MATCH and never
		# read again afterwards, and not a thing JSON can carry.
		record.erase("rng")
		_results[i] = record
		if beat_path != "" \
				and Time.get_ticks_msec() - last_beat >= WORKER_BEAT_MS:
			last_beat = Time.get_ticks_msec()
			_beat(beat_path, i + 1)
	_errors_unwatch()
	# WHOLE OR NOT AT ALL (2026-09-26). The answer is written under
	# another name and renamed once the file is closed, because the
	# parent takes the file's existence for the slice's landing. It used
	# to see the file the instant it was opened, take the run for
	# finished when the last one appeared, and kill every child still
	# running — this one, mid-write: a slice of 54,000 records is seconds
	# of stringify and the parent looks five times a second, so the last
	# slice of the first thousand-deck tournament came back as an empty
	# file and three hours of games went with it.
	var part := out_path + SLICE_PART
	var f := FileAccess.open(part, FileAccess.WRITE)
	if f == null:
		printerr("deck_lab worker: cannot write %s" % part)
		return 1
	f.store_string(JSON.stringify(_results))
	f.close()
	if DirAccess.rename_absolute(part, out_path) != OK:
		printerr("deck_lab worker: cannot write %s" % out_path)
		return 1
	return 0


## How often a worker looks for its parent, in milliseconds.
const PARENT_LOOK_MS := 2000


## Whether the process [param pid] is still running, asked in the ways a
## CHILD may ask about a process that is not its own: `OS.is_process_running`
## is for children only (on a stranger's pid it is an engine error) —
## so `/proc/<pid>` where there is a `/proc` (Linux), `kill -0`
## elsewhere but Windows, and "yes" where nothing can be asked.
static func _parent_alive(pid: int) -> bool:
	if pid <= 0:
		return true
	if DirAccess.dir_exists_absolute("/proc/self"):
		return DirAccess.dir_exists_absolute("/proc/%d" % pid)
	if OS.get_name() == "Windows":
		return true
	return OS.execute("kill", ["-0", str(pid)]) == 0


## A child's count of finished games, into the file the parent polls. A
## write that fails is a bar that stops moving for that slice, never a run
## that stops: the slice's own records are what the run is made of, and
## they go through [param out_path] above.
func _beat(path: String, games: int) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(str(games))
	f.close()


## The work order itself: one duel in free play, one whole MATCH with
## `--best-of`. Split out of [method _run_one_game] so that counting a
## finished game has exactly one place to happen.
func _play_task(task: Dictionary) -> Dictionary:
	if int(_duel_opts.get("best_of", MatchState.FREE_PLAY)) \
			!= MatchState.FREE_PLAY:
		return _run_one_match(task)
	# Seat 0 always starts; alternate which DECK sits there for play/draw
	# fairness, then map the winner back to deck A (the pair's row deck).
	var a_seat: int = 0 if task.a_on_play else 1
	var seat_decks := [task.deck_a, task.deck_b] if a_seat == 0 \
		else [task.deck_b, task.deck_a]
	var seat_profiles := [task.profile_a, task.profile_b] if a_seat == 0 \
		else [task.profile_b, task.profile_a]
	var duel := _play_duel(seat_decks, seat_profiles, int(task.seed),
		[null, null], _record_context(task, a_seat, 0))
	# `drawn` IS NOT DERIVABLE FROM `a_won`. A draw (CR 104.4b — both
	# duelists losing at once) leaves `winner` at -1, so before this key
	# existed SimStats read the game as a win for deck B and the Elo
	# ledger charged deck A a loss for it. Rare but real: 1 game in 600 of
	# the shipped gauntlet, measured 2026-09-01.
	var record := {
		"a_won": duel["finished"] and int(duel["winner"]) == a_seat,
		"a_on_play": task.a_on_play,
		"turns": duel["turns"],
		"stalled": not duel["finished"],
		"drawn": duel["drawn"],
	}
	if duel.has("fingerprint"):
		record["fingerprint"] = duel["fingerprint"]
	if duel.has("cards"):
		var won := -1
		if not record["stalled"] and not record["drawn"]:
			won = 1 if record["a_won"] else 0
		record["cards"] = [CardCensus.entry(won, duel["cards"], a_seat)]
	note_duel(record, duel)
	return record


## ONE DUEL, start to finish, on this thread. [param seat_decks] and
## [param seat_profiles] are index-matched to the SEATS (seat 0 starts);
## [param watchers] holds an [AiMatchMemory] per seat, or nulls in free
## play, and each is re-pointed at its seat before the duel because a
## match moves a deck between seats.
##
## Returns `{winner, turns, finished, drawn, rng}` — `rng` is the duel's
## own [RandomNumberGenerator], which is what the sideboard step between
## two duels of a match rolls on (CONTRIBUTING.md rule 7: no other source).
func _play_duel(seat_decks: Array, seat_profiles: Array, duel_seed: int,
		watchers: Array, context: Dictionary = {}) -> Dictionary:
	# THE ENGINE'S ERRORS, THIS GAME'S (--record errors, 2026-12-20): a slot
	# on this thread from before the game is set up to the end of its play
	# ([method _errors_watch]); null in every other run, and in a game played
	# again for its bundle (watched by the bundle's own ErrorWatch).
	var errors_slot := -1
	if _game_errors != null and _capture.is_empty():
		errors_slot = _game_errors.open()
	var game := MtgGame.new()
	var names: Array = _duel_opts.get("names", ["SeatZero", "SeatOne"])
	var lives: Array = _duel_opts.get("lives", [20, 20])
	game.setup(seat_decks[0], seat_decks[1], String(names[0]), String(names[1]),
		int(lives[0]), int(lives[1]), duel_seed)
	var ai0 := _pilot(0, String(seat_profiles[0]))
	var ai1 := _pilot(1, String(seat_profiles[1]))
	game.set_agent(0, ai0)
	game.set_agent(1, ai1)
	for pid in 2:
		var memory: AiMatchMemory = watchers[pid]
		if memory != null:
			memory.pid = pid
			memory.watch(game)
			# ...and the seat reads it for the answers the opponent showed in
			# the match's earlier duels (fread R1, AiProfile.reads_shown_answers).
			(ai0 if pid == 0 else ai1).match_memory = memory
	# THE RULES FORKS — the duel screen applies these from Settings; here
	# they come from --rules / --rule, so a whole pool can be replayed
	# under the 1997 ruleset instead of the modern one.
	apply_rules(game.rules, _duel_opts)
	# THE ANTE, staked between the shuffle and the deal — the duel screen's
	# own order (`DuelScreen._new_game`). Neither seat is human here, so
	# neither gets the player's basic-land exemption.
	var ante := int(_duel_opts.get("ante", 0))
	if ante > 0:
		for pid in 2:
			game.stake_ante(pid, ante, false)
	# A GAME PLAYED AGAIN FOR ITS REPORT BUNDLE (2026-12-18, [member
	# _capture]): alone, on the main thread, after the run or by
	# `--replay-bundle`. It writes nothing of the run's own (no game log,
	# no decision record, no census) and is watched — its MPN record and
	# the engine's errors — from where a duel screen starts recording.
	# Otherwise `_capture` is empty and everything below is as it was.
	var capturing := not _capture.is_empty()
	var watch: LabBundle.Watch = null
	# When this play of the match began — its first duel, which is the
	# first played (the bug-fix campaign 2026-12-18, hrec-6): the record's
	# `MatchStarted`, never a later duel's own start.
	if capturing and not _capture.has("match_started"):
		_capture["match_started"] = Time.get_datetime_string_from_system(true) + "Z"
	# (Duel 0 of a match is the whole match: each duel is watched, and the
	# last one played is what is kept.)
	if capturing and (int(_capture.get("duel", 0)) == 0
			or int(context.get("duel", 0)) == int(_capture.get("duel", 0))):
		watch = LabBundle.Watch.new(game, LabBundle.mpn_headers(game,
			String(_capture.get("key", "")), maxi(1, int(context.get("duel", 0))),
			String(_duel_opts.get("format", "")), String(_capture.get("match_started", ""))))
	# THE OPENING. `game.start()` is exactly `deal_opening_hands()` then
	# `start_duel()`, so the two paths were never actually different — what
	# the Lab lacked was the MULLIGAN OFFER the duel screen makes between
	# them (`OpeningHand.run`). With --mulligan on, the AI branch of that
	# loop is reproduced here, in its order: the toss winner (seat 0, who
	# plays first here) keeps or redraws until it keeps — the Paris
	# mulligan since 2026-09-08, one card fewer each time — then seat 1.
	# THE DECISION RECORDS (--export-decisions): built only when asked,
	# listening from before the first decision; otherwise null and the
	# duel is played exactly as before.
	var exporter: DecisionExport = null
	if String(_duel_opts.get("export_dir", "")) != "" and not context.is_empty() \
			and not capturing:
		exporter = DecisionExport.new(game, _export_meta(context, seat_profiles))
	game.deal_opening_hands(7)
	if bool(_duel_opts.get("mulligan", false)):
		for pid in 2:
			while game.may_mulligan(pid):
				var redraw: bool = game.agents[pid].choose_mulligan(game, pid)
				if exporter != null:
					exporter.note_mulligan(pid, redraw)
				if redraw:
					game.take_mulligan(pid)
				else:
					game.decline_mulligan(pid)
	# THE CARD CENSUS (--cards): from the kept hands on, so the opening
	# hand is the one that was kept; null and unbuilt otherwise.
	var card_census: CardCensus = CardCensus.new(game) \
		if bool(_duel_opts.get("cards", false)) and not capturing else null
	game.start_duel(0)
	if game_hook.is_valid():
		game_hook.call(game, context)
	# THE STALL GUARD is AiPlayer.play_out's own unless the run was given
	# another ([member stall_steps], for a test that needs a stall).
	var finished := false
	var stall := ""
	if capturing:
		var played := LabBundle.play_out(game, ai0, ai1,
			int(_duel_opts.get("max_steps", LabBundle.MAX_STEPS)))
		finished = bool(played["finished"])
		stall = String(played["stall"])
	elif _duel_opts.has("max_steps"):
		finished = AiPlayer.play_out(game, ai0, ai1, int(_duel_opts["max_steps"])) \
			if exporter == null else exporter.play_out(ai0, ai1, int(_duel_opts["max_steps"]))
	else:
		finished = AiPlayer.play_out(game, ai0, ai1) if exporter == null \
			else exporter.play_out(ai0, ai1)
	var out := {
		"winner": game.winner,
		"turns": game.turn_number,
		"finished": finished,
		"drawn": finished and game.is_draw,
		"rng": game.rng,
	}
	if card_census != null:
		out["cards"] = card_census.finish()
	# THE FINGERPRINT OF A GAME, for a sweep's control: the engine's own
	# audit trail — every mutation helper writes a `log_line`, none of
	# them a timestamp or an instance id — hashed. Two seeded games whose
	# logs hash the same are the same game move for move, which is a
	# stronger statement than "the same winner in the same turn" and the
	# one the control has to make. Only a sweep asks; a plain run's
	# records keep the shape they have always had.
	if bool(_duel_opts.get("fingerprint", false)):
		out["fingerprint"] = "\n".join(game.log_lines).md5_text()
	if errors_slot >= 0:
		var raised := _game_errors.close(errors_slot)
		if int(raised.get("count", 0)) > 0:
			if int(context.get("duel", 0)) > 0:
				raised["duels"] = [int(context.duel)]
			out["errors"] = raised
	if watch != null:
		_capture_game(game, out, stall, watch, [ai0, ai1], context)
	if String(_duel_opts.get("record", "")) != "" and not context.is_empty() \
			and not capturing:
		_record_game(game, out, context)
	if exporter != null \
			and exporter.finish(out, String(_duel_opts["export_dir"]), DecisionExport.file_stem(context)) < 0:
		out["export_failed"] = true
	var search := search_counts([ai0, ai1])
	if not search.is_empty():
		out["search"] = search
	return out


## WHAT A DUEL ADDS TO ITS TASK'S RECORD beside the result (robustness
## campaign 2026-12-16): the turn search's own count (`search`: decisions
## searched, searches cut off by its work cap, emergency fuses blown —
## summed over the seats and a match's duels; rthreads-1) and whether its
## decision record could not be written (`export_failed`, rsave-3). A key
## only when there is something to say, so a run without them keeps its
## records' shape.
static func note_duel(record: Dictionary, duel: Dictionary) -> void:
	if bool(duel.get("export_failed", false)):
		record["export_failed"] = true
	# The engine's errors the duel raised (`errors`, --record errors only):
	# counted over a match's duels, the first few quoted, the duels named.
	var raised: Dictionary = duel.get("errors", {})
	if not raised.is_empty():
		var errors: Dictionary = record.get("errors", {"count": 0, "first": []})
		errors["count"] = int(errors.get("count", 0)) + int(raised.get("count", 0))
		for line in raised.get("first", []):
			if (errors["first"] as Array).size() < LabBundle.ERRORS_QUOTED:
				(errors["first"] as Array).append(String(line))
		if raised.has("duels"):
			errors["duels"] = Array(errors.get("duels", [])) + Array(raised["duels"])
		record["errors"] = errors
	var search: Dictionary = duel.get("search", {})
	if search.is_empty():
		return
	var into: Dictionary = record.get("search", {"searched": 0, "cut": 0, "blown": 0})
	for key in into:
		into[key] = int(into[key]) + int(search.get(key, 0))
	record["search"] = into


## Was this record's decision record (--export-decisions) left unwritten?
## A resume plays such a game again ([method _pending]).
static func export_failed(record: Variant) -> bool:
	return record is Dictionary and bool((record as Dictionary).get("export_failed", false))


## The turn search's count on [param seats] (their [AiPlayer] metadata,
## engine/ai/turn_search.gd `_count`), or `{}` when no seat searches.
static func search_counts(seats: Array) -> Dictionary:
	var out := {}
	for seat in seats:
		var ai: AiPlayer = seat
		if ai == null or not ai.has_meta(AiPlayer.TURN_SEARCH.STATS):
			continue
		var stats: Dictionary = ai.get_meta(AiPlayer.TURN_SEARCH.STATS)
		if out.is_empty():
			out = {"searched": 0, "cut": 0, "blown": 0}
		for key in out:
			out[key] = int(out[key]) + int(stats.get(key, 0))
	return out


## The run's turn search, summed over its records — `{}` when no pilot
## searched.
func _search_totals() -> Dictionary:
	var out := {}
	for record in _results:
		var search: Dictionary = record.get("search", {}) if record is Dictionary else {}
		if search.is_empty():
			continue
		if out.is_empty():
			out = {"searched": 0, "cut": 0, "blown": 0}
		for key in out:
			out[key] = int(out[key]) + int(search.get(key, 0))
	return out


## The turn search's count into run.json (`turn_search`), when a pilot
## searched: the run about itself, beside its sources.
func _note_search(run: Dictionary) -> void:
	var search := _search_totals()
	if not search.is_empty():
		run["turn_search"] = search


## THE TURN SEARCH IN THE REPORT (robustness campaign 2026-12-16,
## rthreads-1): how many decisions it searched and how many searches its
## work cap cut off (the heuristic played those) — so a sweep's moved
## control or a changed result can be traced to it. Nothing when no pilot
## searched.
func _search_report() -> PackedStringArray:
	var search := _search_totals()
	if search.is_empty():
		return PackedStringArray()
	var line := "the turn search: %s decisions searched, %s searches cut off by its work cap" % [
		LabConsole.commas(int(search.searched)), LabConsole.commas(int(search.cut))]
	if int(search.blown) > 0:
		line += ", %s stopped by its emergency clock" % LabConsole.commas(int(search.blown))
	return PackedStringArray(["", line + "."])


## THE DECISION RECORDS, CHECKED (robustness campaign 2026-12-16, rsave-3):
## false, and said, when a game's record could not be written — the run is
## then not a result (exit 1), and a `--resume` plays those games again.
func _exports_written(out_dir: String) -> bool:
	var failed := 0
	for record in _results:
		if export_failed(record):
			failed += 1
	if failed == 0:
		return true
	printerr("deck_lab: the decision records of %s game%s could not be written to %s; `DeckLab/deck_lab.sh --resume %s` plays %s again"
		% [LabConsole.commas(failed), "" if failed == 1 else "s", String(_duel_opts.get("export_dir", "")),
			out_dir, "it" if failed == 1 else "them"])
	return false


## What a game's decision records say of it ([DecisionExport]): the
## game's names from [param context] ([method _record_context]) turned to
## SEATS — the decks and the pilots — and the rules it was played under.
func _export_meta(context: Dictionary, seat_profiles: Array) -> Dictionary:
	var a_seat := int(context.get("a_seat", 0))
	var decks := [String(context.get("name_a", "")), String(context.get("name_b", ""))]
	if a_seat == 1:
		decks.reverse()
	var rules := String(_duel_opts.get("rules", ""))
	var overrides: Dictionary = _duel_opts.get("rule_overrides", {})
	return {"seed": int(context.get("seed", 0)), "pair": int(context.get("pair", 0)),
		"duel": int(context.get("duel", 0)), "arm": int(context.get("arm", -1)),
		"decks": decks, "profiles": [String(seat_profiles[0]), String(seat_profiles[1])],
		"rules": rules if overrides.is_empty() else "%s %s" % [rules, JSON.stringify(overrides, "", true)]}


## What a game log's header needs to say which game it was: the pair,
## the seed, which seat deck A sat in, both decks by name, the sweep's
## arm when there is one, and the duel's number inside a match (0 for
## a single duel).
static func _record_context(task: Dictionary, a_seat: int, duel: int) -> Dictionary:
	return {"pair": int(task.get("pair", 0)), "seed": int(task.get("seed", 0)),
		"a_seat": a_seat,
		"name_a": String(task.get("name_a", "deck A")),
		"name_b": String(task.get("name_b", "deck B")),
		"arm": int(task.get("arm", -1)), "duel": duel}


# ------------------------------------------------- the card census --

## THE CARD CENSUS (`--cards`, 2026-12-15) — [CardCensus] in
## DeckLab/card_census.gd listens to each duel; this is the run's half.
##
## ADDED UP AS THE GAMES LAND. A game record carries its duels' entries
## (`cards`) only as far as the place it lands in the process that writes
## the report: a thread's own game ([method _run_one_game]), a worker's
## slice ([method _take_slice]) and a checkpointed game a resume takes
## as played ([method _pending]) — each AFTER the checkpoint has the
## record whole, so a resume can add the same games up again. There
## [method _land_cards] folds the entries into the run's tables and
## takes them off the record, so a run of any length holds tables and
## not games. A sweep keeps each game's six games.csv cells instead, as
## UTF-8 bytes. A worker process folds nothing: its records go home whole.
##
## THE TABLES are keyed `arm/pair/side` (arm -1 outside a sweep; side 0
## is deck A) — or, in a tournament, by DECK (`d<index>`): a thousand
## decks against forty-three are 43,000 pairs but 1,043 decks, and a
## field deck's cards are read over the whole gauntlet anyway.
const CardCensus := preload("res://DeckLab/card_census.gd")
## What a tournament's cards.csv says a field deck, and a gauntlet deck,
## played against.
const CARDS_VS_GAUNTLET := "the gauntlet"
const CARDS_VS_FIELD := "the field"
var _cards_on := false
var _cards_cells := false
var _cards_by_deck := false
var _cards_pairs: Array = []
var _cards_book: Dictionary = {}
var _cards_lock := Mutex.new()


static func _cards_key_of(arm: int, pair: int, side: int) -> String:
	return "%d/%d/%d" % [arm, pair, side]


## The table under [param key], empty when no game reached it.
func _cards_table(key: String) -> Dictionary:
	return _cards_book.get(key, CardCensus.new_table())


## Fold the record at [param index] into the run's tables and take its
## entries off it (see THE CARD CENSUS above). From any thread.
func _land_cards(index: int) -> void:
	if not _cards_on:
		return
	var record: Variant = _results[index]
	if not (record is Dictionary) or not (record as Dictionary).has("cards"):
		return
	var task: Dictionary = _tasks[index]
	var entries: Variant = record["cards"]
	var keys: Array = []
	for side in 2:
		if _cards_by_deck:
			keys.append("d%d" % int(_cards_pairs[int(task.get("pair", 0))][side]))
		else:
			keys.append(_cards_key_of(int(task.get("arm", -1)), int(task.get("pair", 0)), side))
	var cells := PackedByteArray()
	if _cards_cells:
		cells = CardCensus.game_cells(entries).to_utf8_buffer()
	_cards_lock.lock()
	if entries is Array:
		for side in 2:
			if not _cards_book.has(keys[side]):
				_cards_book[keys[side]] = CardCensus.new_table()
			for duel in entries:
				CardCensus.fold(_cards_book[keys[side]], duel, side)
	_cards_lock.unlock()
	(record as Dictionary).erase("cards")
	if _cards_cells:
		record["card_cells"] = cells


## A sweep game's six games.csv cells, commas and all; "" without --cards,
## and six empty cells for a game that carried no census.
func _card_cells_of(record: Dictionary) -> String:
	if not _cards_on:
		return ""
	var cells: Variant = record.get("card_cells")
	if cells is PackedByteArray:
		return (cells as PackedByteArray).get_string_from_utf8()
	return CardCensus.game_cells(null)


## A plain run's card tables as `{report, csv}`: cards.csv whole, and the
## report's block for the deck under test — the duel's deck A, a
## gauntlet's deck A over all its opponents, a tournament's best deck
## ([param best_deck], its index) over the gauntlet; a matrix has no deck
## under test and gets a line naming the file. [param duel_unit] is what
## a row counts, `games` or `duels`. A side that is the `random` field
## has no list of its own and no table.
func _cards_outputs(mode: String, decks: Array[DeckList], pairs: Array,
		contestants: int, best_deck: int, duel_unit: String) -> Dictionary:
	var lines := PackedStringArray([CardCensus.CSV_COLUMNS])
	var report := PackedStringArray()
	if mode == "tournament":
		for i in decks.size():
			var table := _cards_table("d%d" % i)
			if int(table.games) == 0:
				continue
			var against := CARDS_VS_GAUNTLET if i < contestants else CARDS_VS_FIELD
			var table_rows := CardCensus.rows(table, decks[i].cards)
			lines.append_array(CardCensus.csv_lines(table_rows, "", decks[i].deck_name, against))
			if i == best_deck:
				report = CardCensus.reading(decks[i].deck_name, against, table_rows, duel_unit)
	else:
		if mode == "gauntlet" and pairs.size() > 1 and not decks[0].cards.is_empty():
			var all := CardCensus.new_table()
			for pair_index in pairs.size():
				CardCensus.merge(all, _cards_table(_cards_key_of(-1, pair_index, 0)))
			var against_all := "all %d opponents" % pairs.size()
			var all_rows := CardCensus.rows(all, decks[0].cards)
			lines.append_array(CardCensus.csv_lines(all_rows, "", decks[0].deck_name, against_all))
			report = CardCensus.reading(decks[0].deck_name, against_all, all_rows, duel_unit)
		for pair_index in pairs.size():
			for side in 2:
				var deck: DeckList = decks[pairs[pair_index][side]]
				if deck.cards.is_empty():
					continue
				var other: DeckList = decks[pairs[pair_index][1 - side]]
				var table_rows := CardCensus.rows(
					_cards_table(_cards_key_of(-1, pair_index, side)), deck.cards)
				lines.append_array(CardCensus.csv_lines(table_rows, "", deck.deck_name, other.deck_name))
				if mode != "matrix" and pair_index == 0 and side == 0 and report.is_empty():
					report = CardCensus.reading(deck.deck_name, other.deck_name, table_rows, duel_unit)
	if report.is_empty():
		report.append("")
		report.append("the cards (--cards): %s holds the table of every deck." % CardCensus.CSV_FILE)
	return {"report": report, "csv": "\n".join(lines) + "\n"}


## The folder under --out that game logs are written to.
const RECORDS_DIR := "records"
## A game log's extension.
const RECORD_EXTENSION := ".log"
var _record_lock := Mutex.new()


## ONE GAME'S LOG ON DISK (`--record`, 2026-09-27), when the filter
## admits its outcome and the cap has room: OUT/records/pair{P}_seed{S}
## [_arm{A}][_duel{N}]_{a_won|a_lost|drawn|stalled}.log — `#` header
## lines a program can read without parsing the game, then the engine's
## own `log_lines`, the same lines a sweep's fingerprint hashes.
##
## THE CAP IS COUNTED ON DISK, under a lock: threads of one process
## cannot pass it; two worker PROCESSES that look at the same instant
## can each write one more, so the cap is "about N" across processes
## and exact within one. Which games land under it is whichever
## finished first — the name says which game each was.
func _record_game(game: MtgGame, out: Dictionary, context: Dictionary) -> void:
	var outcome := "stalled"
	if bool(out["finished"]):
		if bool(out["drawn"]):
			outcome = "drawn"
		elif int(out["winner"]) == int(context.a_seat):
			outcome = "a_won"
		else:
			outcome = "a_lost"
	var raised: Dictionary = out.get("errors", {})
	if not record_admits(String(_duel_opts.get("record", "")), outcome, int(raised.get("count", 0))):
		return
	var dir := String(_duel_opts.get("record_dir", ""))
	if dir == "":
		return
	var file_name := record_file_name(context, outcome)
	var header := PackedStringArray([
		"# deck_a: %s" % context.name_a,
		"# deck_b: %s" % context.name_b,
		"# pair: %d" % int(context.pair),
		"# seed: %d" % int(context.seed),
		"# a_on_play: %s" % ("true" if int(context.a_seat) == 0 else "false"),
		"# outcome: %s" % outcome,
		"# turns: %d" % int(out["turns"]),
	])
	if int(context.arm) >= 0:
		header.append("# arm: %d" % int(context.arm))
	if int(context.duel) > 0:
		header.append("# duel: %d" % int(context.duel))
	# THE ERRORS IT RAISED (--record errors, 2026-12-20): two lines only in a
	# game that raised one, and only that filter watches — every other log's
	# header is what it always was.
	if int(raised.get("count", 0)) > 0:
		header.append("# errors: %d" % int(raised.count))
		var first: Array = raised.get("first", [])
		if not first.is_empty():
			header.append("# first_error: %s" % String(first[0]))
	header.append("# lines: %d" % game.log_lines.size())
	_record_lock.lock()
	var cap := int(_duel_opts.get("record_max", RECORD_MAX_DEFAULT))
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	if cap > 0 and records_in(dir) >= cap:
		_record_lock.unlock()
		return
	var file := FileAccess.open(dir.path_join(file_name), FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(header) + "\n" + "\n".join(game.log_lines) + "\n")
		file.close()
	_record_lock.unlock()


## Whether [param filter] (`--record`) keeps a game that ended in
## [param outcome] — `losses` keeps deck A's losses, `stalls` the
## games nobody finished, `all` every game, `errors` every game whose play
## raised an engine error ([param errors] of them, however it ended); ""
## keeps none.
static func record_admits(filter: String, outcome: String, errors := 0) -> bool:
	match filter:
		"all": return true
		"losses": return outcome == "a_lost"
		"stalls": return outcome == "stalled"
		"errors": return errors > 0
	return false


## The file a recorded game is written as — see [method _record_game].
static func record_file_name(context: Dictionary, outcome: String) -> String:
	var name := "pair%d_seed%d" % [int(context.pair), int(context.seed)]
	if int(context.get("arm", -1)) >= 0:
		name += "_arm%d" % int(context.arm)
	if int(context.get("duel", 0)) > 0:
		name += "_duel%d" % int(context.duel)
	return name + "_" + outcome + RECORD_EXTENSION


## How many game logs [param dir] holds — the cap's own count, and the
## report's.
static func records_in(dir: String) -> int:
	var found := DirAccess.open(dir)
	if found == null:
		return 0
	var n := 0
	for file_name in found.get_files():
		if file_name.ends_with(RECORD_EXTENSION):
			n += 1
	return n


# ----------------------------------- the games that raised engine errors --

## THE GAMES THAT HIT ENGINE ERRORS (`--record errors`, campaign 2026-12-20;
## the owner, on "The Deck Lab bundle has no filter for games that hit engine
## errors during the run itself": "yes we should have this!"). The bundle's
## ErrorWatch sees a game's SECOND play, alone on the main thread; this sees
## the run's own play, on whichever pool thread or worker process played it.
## [LabBundle.GameErrors] is a [Logger] — process-wide, called on the thread
## that raised the error — and each game holds a slot on its own thread for
## the length of its play ([method _play_duel]), so an error is tied to the
## game that thread was playing and to no other. Installed for this filter
## alone and only while the games play ([method _play_tasks],
## [method _run_worker]): every other run has no Logger, no slot and no new
## key, byte for byte what it was. A game's errors ride its record
## (`errors{count, first[, duels]}`) wherever the record goes — the
## checkpoint, a worker's slice file, a resume — and admit its log
## ([method record_admits]); results.json's `records.errors` and the report
## name the games ([method errors_json], [method _errors_report]).
var _game_errors: LabBundle.GameErrors = null
## FOR A TEST: called with the game and its record context on the thread
## that plays each game, once it is dealt and before the first move, so a
## test can make a game raise an engine error during the run. No switch
## sets it; unset, it costs one check a game.
var game_hook := Callable()
## The most games results.json's `records.errors.which` lists (`games`
## counts them all), and the most the report names one by one.
const ERRORS_LISTED := 100
const ERRORS_NAMED := 10


## The run's error watch on, when its filter is `errors` — and only then.
func _errors_watch() -> void:
	if _game_errors != null or String(_duel_opts.get("record", "")) != "errors":
		return
	_game_errors = LabBundle.GameErrors.new()
	OS.add_logger(_game_errors)


## ...and off once the games are played, before any bundle's second play
## (which its own ErrorWatch watches).
func _errors_unwatch() -> void:
	if _game_errors == null:
		return
	OS.remove_logger(_game_errors)
	_game_errors = null


## The games of [param results] (index-matched to [param tasks]) whose play
## raised an engine error: `{games, which}` — `games` counts them all,
## `which` lists the first [param cap] in the run's order, each `{pair,
## seed, deck_a, deck_b, count, first}`, with `arm` in a sweep and `duels`
## in a match.
static func errors_json(results: Array, tasks: Array, cap := ERRORS_LISTED) -> Dictionary:
	var games := 0
	var which: Array = []
	for i in mini(results.size(), tasks.size()):
		var record: Variant = results[i]
		if not (record is Dictionary):
			continue
		var raised: Dictionary = (record as Dictionary).get("errors", {})
		if int(raised.get("count", 0)) <= 0:
			continue
		games += 1
		if which.size() >= cap:
			continue
		var task: Dictionary = tasks[i]
		var game := {"pair": int(task.get("pair", 0)), "seed": int(task.get("seed", 0)),
			"deck_a": String(task.get("name_a", "deck A")), "deck_b": String(task.get("name_b", "deck B")),
			"count": int(raised.count), "first": Array(raised.get("first", [])).duplicate()}
		if int(task.get("arm", -1)) >= 0:
			game["arm"] = int(task.arm)
		if raised.has("duels"):
			game["duels"] = Array(raised.duels).map(func(duel: Variant) -> int: return int(duel))
		which.append(game)
	return {"games": games, "which": which}


## THE REPORT'S LINES ON IT (`--record errors` only): how many of the run's
## [param unit] raised an engine error, each named — the first
## [constant ERRORS_NAMED] — with its count and its first error; one line
## when none did.
func _errors_report(unit: String) -> PackedStringArray:
	if String(_duel_opts.get("record", "")) != "errors":
		return PackedStringArray()
	var listed := errors_json(_results, _tasks)
	var games := int(listed.games)
	var lines := PackedStringArray([""])
	if games == 0:
		lines.append("engine errors (--record errors): none of the %s %s raised one." % [
			LabConsole.commas(_results.size()), unit])
		return lines
	var line := "engine errors (--record errors): %s of %s %s raised one while they were played; their logs are in %s/" % [
		LabConsole.commas(games), LabConsole.commas(_results.size()), unit, RECORDS_DIR]
	var written := records_in(String(_duel_opts.get("record_dir", "")))
	if written < games:
		line += " (%s of them: --record-max)" % LabConsole.commas(written)
	lines.append(line + ":")
	var which: Array = listed.which
	for game in which.slice(0, ERRORS_NAMED):
		var where := "pair %d, seed %d" % [int(game.pair), int(game.seed)]
		if game.has("arm"):
			where = "arm %d, %s" % [int(game.arm), where]
		if game.has("duels"):
			where += ", duel " + ", ".join(PackedStringArray(Array(game.duels).map(
				func(duel: Variant) -> String: return str(int(duel)))))
		var first: Array = game.first
		lines.append("  %s (%s vs %s): %d error%s%s" % [where, String(game.deck_a), String(game.deck_b),
			int(game.count), "" if int(game.count) == 1 else "s",
			"" if first.is_empty() else " — the first: " + String(first[0])])
	var more := games - mini(ERRORS_NAMED, which.size())
	if more > 0:
		lines.append("  and %s more (results.json lists the first %d)." % [LabConsole.commas(more), ERRORS_LISTED])
	return lines


## Empty [param dir] of game logs before a run records into it — the
## `*.log` files alone, so nothing else a folder holds is touched.
static func clear_records(dir: String) -> void:
	var found := DirAccess.open(dir)
	if found == null:
		return
	for file_name in found.get_files():
		if file_name.ends_with(RECORD_EXTENSION):
			found.remove(file_name)
		# And an older run's report bundles (--bundle, 2026-12-18) — the
		# Lab's own names only, finished or cut off.
		elif not record_stem_parts(file_name.trim_suffix(LabBundle.PART)
				.trim_suffix(LabBundle.EXTENSION)).is_empty() \
				and (file_name.ends_with(LabBundle.EXTENSION)
					or file_name.ends_with(LabBundle.EXTENSION + LabBundle.PART)):
			found.remove(file_name)


# ------------------------------------------------- THE REPORT BUNDLE --

## THE REPORT BUNDLE (2026-12-18, Feature Ledger builder-073; the owner:
## "a fuller stall/bug report bundle in the Deck Lab"). A game log says
## what happened; it does not let somebody else see it happen. With
## `--bundle`, every game `--record` keeps gets a `.zip` beside its log —
## the log, both decks' exact lists, every setting, both pilots, the
## versions and packs, the stall or failure and where the game stood, its
## MPN record and a README — and `--replay-bundle PATH` plays it again on
## any machine and says whether it went the same way. DeckLab/lab_bundle.gd
## holds the bundle itself; this is the run's half.
##
## A SEPARATE SWITCH, NOT A NEW --record DEFAULT: `--record` writes `.log`
## files, its `written` counts them, and AGENTS.md, this README and the MCP
## server's `record` all promise that folder of logs; a bundle costs a
## second play of its game. So `--record` is what it was, and `--bundle`
## adds the bundles (alone, `--record stalls`, the games a report is for).
##
## MADE AFTER THE GAMES, ON THE MAIN THREAD ([method _bundle_records]):
## each recorded game is played once more, alone, from its task — the MPN
## recorder registers itself in a static list (`Subgame.watchers`) the
## pool's threads must not share, and only a game played alone can be
## watched for the engine's errors. That second play is also the check: its
## log is compared with the run's, line for line, and the bundle says so.
const LabBundle := preload("res://DeckLab/lab_bundle.gd")
## `--replay-bundle` played the game and it went another way.
const EXIT_NOT_REPRODUCED := 5
## Whether this run makes bundles (the parent only; set in [method _main]).
var _bundling := false
## THE GAME BEING PLAYED AGAIN FOR A BUNDLE — `{duel, key}`, read by
## [method _play_duel] — and, once it is over, what it was. Empty in every
## ordinary game: only the main thread sets it, and only while no other
## game plays (after the pool, or in `--replay-bundle`).
var _capture: Dictionary = {}
## FOR A TEST: the stall guard's length (AiPlayer.play_out's `max_steps`)
## for every game of the run, 0 for the engine's own — so a test can make a
## stalled game in a second. No switch sets it.
var stall_steps := 0


## A record file's stem — `pair3_seed41_arm2_duel3_stalled` — as
## `{pair, seed, arm, duel, outcome}`, or `{}` for any other name.
static func record_stem_parts(stem: String) -> Dictionary:
	var pattern := RegEx.create_from_string(
		"^pair(\\d{1,9})_seed(\\d{1,16})(?:_arm(\\d{1,9}))?(?:_duel(\\d{1,2}))?_(a_won|a_lost|drawn|stalled|in_play)$")
	var found := pattern.search(stem)
	if found == null:
		return {}
	return {"pair": int(found.get_string(1)), "seed": int(found.get_string(2)),
		"arm": int(found.get_string(3)) if found.get_string(3) != "" else -1,
		"duel": int(found.get_string(4)) if found.get_string(4) != "" else 0,
		"outcome": found.get_string(5)}


## How many report bundles [param dir] holds.
static func bundles_in(dir: String) -> int:
	var found := DirAccess.open(dir)
	if found == null:
		return 0
	var n := 0
	for file_name in found.get_files():
		if file_name.ends_with(LabBundle.EXTENSION) \
				and not record_stem_parts(file_name.trim_suffix(LabBundle.EXTENSION)).is_empty():
			n += 1
	return n


## AFTER THE GAMES: a bundle for every game log of the run's records/ that
## has none yet (a resume makes the ones its first half did not), from the
## task the log names. Each game is played once more, alone, for its MPN
## record and its check. A game that cannot be bundled is said and skipped
## — the run's result never depends on it.
func _bundle_records() -> void:
	var dir := String(_duel_opts.get("record_dir", ""))
	var found := DirAccess.open(dir) if dir != "" else null
	if found == null:
		return
	var stems := PackedStringArray()
	for file_name in found.get_files():
		if file_name.ends_with(RECORD_EXTENSION) and not FileAccess.file_exists(
				dir.path_join(file_name.get_basename() + LabBundle.EXTENSION)):
			stems.append(file_name.get_basename())
	if stems.is_empty():
		return
	stems.sort()
	var by_key := {}
	for i in _tasks.size():
		by_key[task_key(_tasks[i])] = i
	printerr("deck_lab: making %d report bundle%s in %s (each game is played once more, alone)"
		% [stems.size(), "" if stems.size() == 1 else "s", dir])
	for stem in stems:
		var parts := record_stem_parts(stem)
		var key := "%d/%d/%d" % [int(parts.get("arm", -1)), int(parts.get("pair", 0)), int(parts.get("seed", 0))]
		if parts.is_empty() or not by_key.has(key):
			continue
		var why := _bundle_game(_tasks[by_key[key]], parts, dir, stem)
		if why != "":
			printerr("deck_lab: no report bundle for %s: %s" % [stem, why])


## One recorded game's bundle: its log as the run wrote it, and the game
## played again alone for the rest. "" when the bundle was written.
func _bundle_game(task: Dictionary, parts: Dictionary, dir: String, stem: String) -> String:
	var log_text := FileAccess.get_file_as_string(dir.path_join(stem + RECORD_EXTENSION))
	if log_text == "":
		return "its log cannot be read"
	var logged := LabBundle.log_parts(log_text)
	var captured := _play_again(task, int(parts.duel), bundle_match_key(task))
	if not bool(captured.get("done", false)):
		return "the game could not be played again"
	var manifest := _bundle_manifest(task, int(parts.duel))
	var outcome := String(parts.outcome)
	var original: PackedStringArray = PackedStringArray(logged.lines)
	var difference := LabBundle.first_difference(original, captured.lines)
	var stood: Dictionary = captured.stood
	var deck_a := String(task.get("name_a", "deck A"))
	manifest["outcome"] = outcome
	manifest["stall"] = String(captured.stall) if outcome == "stalled" else ""
	manifest["what"] = LabBundle.reason_text(outcome, String(manifest.stall), stood, deck_a,
		int(_duel_opts.get("max_steps", LabBundle.MAX_STEPS)))
	manifest["game"]["turns"] = int(String(logged.header.get("turns", str(captured.turns))))
	manifest["game"]["log_lines"] = original.size()
	manifest["game"]["fingerprint"] = "\n".join(original).md5_text()
	manifest["stood"] = stood
	manifest["errors"] = captured.errors
	var again := int(captured.errors.get("count", 0))
	var first_again := String((captured.errors.first as Array)[0]) \
		if not (captured.errors.first as Array).is_empty() else "?"
	# THE RUN'S OWN ERRORS (--record errors, 2026-12-20): the log's header
	# says how many the run's play raised; the second play says whether they
	# came back (`errors.run`, `checked.errors_came_back`). Any other log has
	# no such line, and its bundle says what it always said.
	var in_run := String(logged.header.get("errors", "0")).to_int()
	if in_run > 0:
		var first_in_run := String(logged.header.get("first_error", ""))
		manifest["errors"]["run"] = {"count": in_run, "first": first_in_run}
		manifest["what"] = String(manifest.what) + " The run's play of this game raised %d engine error%s (the first: %s); %s." % [
			in_run, "" if in_run == 1 else "s", first_in_run if first_in_run != "" else "?",
			"played again, no engine error came back" if again == 0
				else "played again, it came back: the engine reported %d error%s (the first: %s)" % [
					again, "" if again == 1 else "s", first_again]]
	elif again > 0:
		manifest["what"] = String(manifest.what) + " The engine reported %d error%s while it was played again; the first: %s" % [
			again, "" if again == 1 else "s", first_again]
	manifest["checked"] = {"replayed": true, "same_log": difference.is_empty(),
		"same_outcome": String(captured.outcome) == outcome}
	if in_run > 0:
		manifest["checked"]["errors_came_back"] = again > 0
	var members := {LabBundle.LOG: log_text}
	if difference.is_empty():
		members[LabBundle.MPN] = String(captured.mpn)
	else:
		manifest["checked"]["difference"] = difference
		manifest["what"] = String(manifest.what) + " Played again on the machine that made this bundle, it went another way (from log line %d): the game is not reproducible here, which is itself the bug to report." % int(difference.line)
	return _write_bundle(dir, stem, manifest, task, members)


## A game that was in play when its process stopped — named by `--resume`
## (THE RESUME) or by the abandon line of a slice no worker could finish —
## gets a bundle BEFORE anything plays it again: there is no log to keep
## and no second play (the second play may be the crash). Its replay plays
## it to the end; a crash there is the crash again.
func _bundle_crash(task: Dictionary, why: String) -> void:
	var dir := String(_duel_opts.get("record_dir", ""))
	if not _bundling or dir == "":
		return
	DirAccess.make_dir_recursive_absolute(dir)
	var context := _record_context(task, 0 if bool(task.get("a_on_play", true)) else 1, 0)
	var stem := record_file_name(context, "in_play").get_basename()
	var manifest := _bundle_manifest(task, 0)
	manifest["outcome"] = "in_play"
	manifest["stall"] = ""
	manifest["what"] = why
	manifest["checked"] = {"replayed": false,
		"why": "a game in play when its process stopped is not played again by the run that names it"}
	var refused := _write_bundle(dir, stem, manifest, task, {})
	if refused != "":
		printerr("deck_lab: no report bundle for %s: %s" % [stem, refused])
	else:
		printerr("  its report bundle: %s" % dir.path_join(stem + LabBundle.EXTENSION))


## The slice no worker could finish: the game its last heartbeat was on
## ([method _abandon_message] names the same one).
func _bundle_abandoned(slice: Dictionary, last_beat: int) -> void:
	if not _bundling:
		return
	var at := mini(int(slice["lo"]) + maxi(last_beat, 0), int(slice["hi"]) - 1)
	if at < 0 or at >= _tasks.size():
		return
	_bundle_crash(_tasks[at], ("A worker process died %d times on the slice of the run that held this game, and its last heartbeat was on this game: it is most likely the game that crashed. "
		+ "Played again, a crash is the crash again.") % int(slice.get("attempts", 0)))


## PLAY [param task] AGAIN, alone, on this thread, watching duel
## [param duel] (0: a free-play game, or the last duel of a match) — what
## the bundle and the replay know of the game: its log, how it ended, where
## it stood, its MPN record, the engine's errors. `{}` (no `done`) when it
## could not be played. [param key] names the match in the record
## ([method bundle_match_key]).
func _play_again(task: Dictionary, duel: int, key: String) -> Dictionary:
	_capture = {"duel": duel, "key": key}
	_play_task(task)
	var captured := _capture
	_capture = {}
	return captured


## [method _play_duel]'s half of a game played again: what it was, into
## [member _capture].
func _capture_game(game: MtgGame, out: Dictionary, stall: String, watch: LabBundle.Watch,
		seats: Array, context: Dictionary) -> void:
	var stood := LabBundle.where_it_stood(game)
	var ended := bool(out["finished"])
	watch.finish(ended, "" if ended else LabBundle.reason_text("stalled", stall, stood, "",
		int(_duel_opts.get("max_steps", LabBundle.MAX_STEPS))))
	var a_seat := int(context.get("a_seat", 0))
	var outcome := "stalled"
	if ended:
		if bool(out["drawn"]):
			outcome = "drawn"
		elif int(out["winner"]) == a_seat:
			outcome = "a_won"
		else:
			outcome = "a_lost"
	_capture["done"] = true
	_capture["lines"] = game.log_lines.duplicate()
	_capture["outcome"] = outcome
	_capture["turns"] = int(out["turns"])
	_capture["stall"] = stall
	_capture["stood"] = stood
	_capture["mpn"] = watch.text()
	_capture["errors"] = watch.errors.summary()
	_capture["forks"] = LabBundle.forks_of(game.rules)
	_capture["a_seat"] = a_seat
	_capture["knobs"] = [LabBundle.knobs_of((seats[0] as AiPlayer).profile),
		LabBundle.knobs_of((seats[1] as AiPlayer).profile)]


## THE MATCH A BUNDLED GAME BELONGS TO, as its MPN record's `Match` is made
## from it (the bug-fix campaign 2026-12-18, hrec-6: it was each duel's
## file name, so games 2 and 3 of a match never grouped in Past Games):
## the task — arm, pair and seed ([method task_key]) — and its two decks'
## names. Every duel of one match shares it, a replay of any of them has
## it again (bundle.json carries all five, whatever the zip is renamed
## to), and another match of the run, or a game of other decks, has
## another.
static func bundle_match_key(task: Dictionary) -> String:
	return "%s %s | %s" % [task_key(task), String(task.get("name_a", "deck A")), String(task.get("name_b", "deck B"))]


## A deck's load error as a replay's refusal says it (the bug-fix campaign
## 2026-12-18, hrec-3): its line and what is wrong there, never the line's
## own text — a bundle is untrusted, and a refusal does not quote a file
## it refuses. A card this game does not have is still named (the README:
## "it says which"), on one line and clipped.
static func bundle_deck_error(error: String) -> String:
	var got := error.find(", got '")
	if got >= 0:
		return error.substr(0, got)
	var said := ""
	for i in mini(error.length(), 120):
		said += " " if error.unicode_at(i) < 32 else error[i]
	return said + ("…" if error.length() > 120 else "")


## bundle.json without the game's outcome: who played whom with what,
## under which settings, made by what.
func _bundle_manifest(task: Dictionary, duel: int) -> Dictionary:
	var specs := [String(task.get("profile_a", "wizard")), String(task.get("profile_b", "wizard"))]
	var rules := RulesOptions.new()
	apply_rules(rules, _duel_opts)
	var settings := {"rules": String(_duel_opts.get("rules", RulesOptions.DEFAULT_PRESET)),
		"rule_overrides": (_duel_opts.get("rule_overrides", {}) as Dictionary).duplicate(),
		"forks": LabBundle.forks_of(rules),
		"lives": Array(_duel_opts.get("lives", [20, 20])).duplicate(),
		"ante": int(_duel_opts.get("ante", 0)),
		"names": Array(_duel_opts.get("names", ["SeatZero", "SeatOne"])).duplicate(),
		"mulligan": bool(_duel_opts.get("mulligan", true)),
		"best_of": int(_duel_opts.get("best_of", MatchState.FREE_PLAY)),
		"sideboard": bool(_duel_opts.get("sideboard", false)),
		"format": String(_duel_opts.get("format", "")),
		"max_steps": int(_duel_opts.get("max_steps", LabBundle.MAX_STEPS))}
	var decks := {}
	var pilots := {}
	for side in 2:
		var letter := "a" if side == 0 else "b"
		var deck_name := String(task.get("name_" + letter, "deck " + letter.to_upper()))
		decks[letter] = {"name": deck_name,
			"file": LabBundle.DECK_A if side == 0 else LabBundle.DECK_B,
			"from": _deck_file_of(deck_name).get_file(),
			"cards": (task.get("deck_" + letter, []) as Array).size(),
			"sideboard": (task.get("sb_" + letter, []) as Array).size()}
		pilots[letter] = {"spec": specs[side], "knobs": LabBundle.knobs_of(_pilot(side, specs[side]).profile)}
	var stamp := {}
	for path in _sources_stamp:
		stamp[String(path)] = String(_sources_stamp[path])
	return {
		"format": LabBundle.FORMAT, "format_version": LabBundle.FORMAT_VERSION,
		"made": Time.get_datetime_string_from_system(true) + "Z",
		"game": {"seed": int(task.get("seed", 0)), "pair": int(task.get("pair", 0)),
			"arm": int(task.get("arm", -1)), "duel": duel,
			"a_on_play": bool(task.get("a_on_play", true))},
		"decks": decks, "pilots": pilots, "settings": settings,
		"made_by": {"version": LabConsole.version(), "git": LabConsole.git_sha(),
			"godot": String(Engine.get_version_info().get("string", "")),
			"packs": bundle_packs(), "sources": stamp},
		"run_argv": LabBundle.shareable_argv(_argv),
	}


## The packs in force, each with what names its cards: the pack's id, its
## label, its file, its version and a content hash — the SHA-256 of the
## checksums its manifest holds for its card data (catalog and cards), so
## two copies of a pack whose cards differ never pass for one.
static func bundle_packs() -> Array:
	var out: Array = []
	var packs := card_packs()
	for id in packs_on():
		var entry := {"id": String(id), "name": PacksScript.label_for(String(id)),
			"file": PacksScript.file_name_for(String(id)), "version": "", "content": ""}
		if packs != null:
			var info: Dictionary = packs.info(String(id))
			entry["version"] = str(info.get("version", ""))
			var sums: Variant = info.get("checksums", {})
			if sums is Dictionary and (sums as Dictionary).get("metadata") is Dictionary:
				entry["content"] = LabBundle.sha256(JSON.stringify(sums["metadata"], "", true).to_utf8_buffer())
		out.append(entry)
	return out


## Write one bundle into [param dir] as `<stem>.zip`: the decks from the
## task, the README, the command lines, and every member's hash in
## bundle.json. "" when it was written.
func _write_bundle(dir: String, stem: String, manifest: Dictionary, task: Dictionary,
		members: Dictionary) -> String:
	var packs_needed := []
	var packs := card_packs()
	for side in 2:
		var letter := "a" if side == 0 else "b"
		var names: Array[String] = []
		for card_name in task.get("deck_" + letter, []):
			names.append(String(card_name))
		for card_name in task.get("sb_" + letter, []):
			names.append(String(card_name))
		packs_needed = packs.packs_required_by(names) if packs != null else []
		members[LabBundle.DECK_A if side == 0 else LabBundle.DECK_B] = LabBundle.deck_text(
			String(task.get("name_" + letter, "")), task.get("deck_" + letter, []),
			task.get("sb_" + letter, []), packs_needed)
	var file_name := stem + LabBundle.EXTENSION
	var plain := bundle_plain_line(manifest)
	manifest["replay"] = {"command": ["DeckLab/deck_lab.sh", "--replay-bundle", file_name],
		"plain": Array(plain), "plain_text": shell_line(plain),
		"note": bundle_plain_note(manifest)}
	manifest["has_log"] = members.has(LabBundle.LOG)
	manifest["has_mpn"] = members.has(LabBundle.MPN)
	var sums := {}
	for member in members:
		sums[member] = LabBundle.sha256(LabBundle._bytes_of(members[member]))
	manifest["files"] = sums
	members[LabBundle.README] = LabBundle.readme(manifest, file_name)
	members[LabBundle.MANIFEST] = JSON.stringify(manifest, "  ") + "\n"
	return LabBundle.write(dir.path_join(file_name), members)


## The `--format` word for a [DeckFormat] value ("" for none).
static func format_flag(format: String) -> String:
	if format == "":
		return ""
	for word in FORMAT_FLAGS:
		if String(FORMAT_FLAGS[word]) == format:
			return String(word)
	return ""


## A bundle's settings as this Lab's own switches — what `--replay-bundle`
## hands the parser, so a bundle's values are checked by the rules every
## command line is checked by. The pilots go in deck order (deck A's on
## `--profile-a`), and `--deck-a/-b` are the bundle's member names, which
## the parser only notes.
static func bundle_settings_argv(m: Dictionary) -> PackedStringArray:
	var s: Dictionary = m.get("settings", {})
	var line := PackedStringArray(["--deck-a", LabBundle.DECK_A, "--deck-b", LabBundle.DECK_B,
		"--profile-a", String(m.get("pilots", {}).get("a", {}).get("spec", "")),
		"--profile-b", String(m.get("pilots", {}).get("b", {}).get("spec", ""))])
	line.append_array(_bundle_duel_flags(s))
	return line


static func _bundle_duel_flags(s: Dictionary) -> PackedStringArray:
	var line := PackedStringArray(["--rules", String(s.get("rules", RulesOptions.DEFAULT_PRESET))])
	var overrides: Dictionary = s.get("rule_overrides", {})
	var keys := overrides.keys()
	keys.sort()
	for key in keys:
		line.append_array(PackedStringArray(["--rule", "%s=%s" % [key, "on" if bool(overrides[key]) else "off"]]))
	var lives: Array = s.get("lives", [20, 20])
	var names: Array = s.get("names", ["SeatZero", "SeatOne"])
	line.append_array(PackedStringArray(["--lives", "%d,%d" % [int(lives[0]), int(lives[1])],
		"--ante", str(int(s.get("ante", 0))),
		"--names", "%s,%s" % [String(names[0]), String(names[1])],
		"--mulligan", "on" if bool(s.get("mulligan", true)) else "off"]))
	if int(s.get("best_of", MatchState.FREE_PLAY)) != MatchState.FREE_PLAY:
		line.append_array(PackedStringArray(["--best-of", str(int(s.best_of))]))
		if bool(s.get("sideboard", false)):
			line.append_array(PackedStringArray(["--sideboard", "on"]))
	var format := format_flag(String(s.get("format", "")))
	if format != "":
		line.append_array(PackedStringArray(["--format", format]))
	return line


## THE GAME AS A PLAIN COMMAND LINE, for the README: the bundle's two decks
## under BUNDLE_DIR, the seed, the pilots and every setting. Deck A plays
## first in game 0 of a run, so a game deck A played on the draw seats the
## other deck as deck A (the same seats, the same game: [method
## _replay_line]); in a match the two decks keep their sides — which deck
## sideboards first is part of the game — and the line plays two matches
## from the seed before, the second being this one.
static func bundle_plain_line(m: Dictionary) -> PackedStringArray:
	var game: Dictionary = m.get("game", {})
	var s: Dictionary = m.get("settings", {})
	var decks := ["BUNDLE_DIR/" + LabBundle.DECK_A, "BUNDLE_DIR/" + LabBundle.DECK_B]
	var pilots := [String(m.get("pilots", {}).get("a", {}).get("spec", "wizard")),
		String(m.get("pilots", {}).get("b", {}).get("spec", "wizard"))]
	var seed := int(game.get("seed", 0))
	var games := 1
	if not bool(game.get("a_on_play", true)):
		if int(s.get("best_of", MatchState.FREE_PLAY)) != MatchState.FREE_PLAY and seed > 0:
			seed -= 1
			games = 2
		else:
			decks.reverse()
			pilots.reverse()
	var line := PackedStringArray(["DeckLab/deck_lab.sh", "--deck-a", decks[0], "--deck-b", decks[1],
		"--profile-a", pilots[0], "--profile-b", pilots[1],
		"--seed", str(seed), "--games", str(games)])
	line.append_array(_bundle_duel_flags(s))
	var ids := PackedStringArray()
	for pack in m.get("made_by", {}).get("packs", []):
		ids.append(String(pack.get("id", "")))
	line.append_array(PackedStringArray(["--packs", ",".join(ids) if not ids.is_empty() else "none",
		"--record", "all", "--procs", "1", "--jobs", "1", "--no-elo"]))
	return line


## What the README says under the plain line, when there is more to say.
static func bundle_plain_note(m: Dictionary) -> String:
	var game: Dictionary = m.get("game", {})
	var s: Dictionary = m.get("settings", {})
	var notes := PackedStringArray()
	if int(s.get("best_of", MatchState.FREE_PLAY)) != MatchState.FREE_PLAY \
			and not bool(game.get("a_on_play", true)):
		notes.append("It plays two matches; the second is this one.")
	if int(game.get("duel", 0)) > 0:
		notes.append("This game is duel %d of its match." % int(game.duel))
	if int(s.get("max_steps", LabBundle.MAX_STEPS)) != LabBundle.MAX_STEPS:
		notes.append("This game was played with a stall guard of %d steps, which only --replay-bundle sets." % int(s.max_steps))
	return " ".join(notes)


# ------------------------------------------------- --replay-bundle --

## `--replay-bundle PATH` and what may stand beside it: `--out DIR`, and the
## chrome (`--quiet`, `--no-banner`). What a wrapper always adds — `--procs
## N`, `--jobs N`, `--progress MODE`, `--no-elo`, `--no-svg` (the MCP server
## adds `--no-elo`; a run wrapper, `--procs`/`--jobs`, as `--resume` takes
## them) — is read and let be: one game, on this thread, rates nothing and
## draws nothing.
const REPLAY_IGNORES := ["--no-elo", "--no-svg"]
const REPLAY_IGNORES_VALUE := ["--procs", "--jobs", "--progress"]


func _replay_bundle_line(argv: PackedStringArray) -> int:
	var path := ""
	var out_dir := ""
	var i := 0
	while i < argv.size():
		var word := String(argv[i])
		if word == "--quiet" or word == "--no-banner":
			_quiet = _quiet or word == "--quiet"
			_banner_wanted = false
			i += 1
			continue
		if word in REPLAY_IGNORES:
			i += 1
			continue
		if word in ["--replay-bundle", "--out"] or word in REPLAY_IGNORES_VALUE:
			if i + 1 >= argv.size():
				return _refuse(2, "%s needs a value  (%s)" % [word, FLAG_HINTS[word]],
					{"kind": "option", "flag": word})
			if word == "--replay-bundle":
				if path != "":
					return _refuse(2, "--replay-bundle takes one bundle", {"kind": "option", "flag": word})
				path = String(argv[i + 1])
			elif word == "--out":
				out_dir = String(argv[i + 1])
			i += 2
			continue
		return _refuse(2, "--replay-bundle takes only --out DIR, --quiet and --no-banner beside it — the game's settings are in the bundle (not '%s')" % word,
			{"kind": "option", "flag": "--replay-bundle"})
	_argv = argv
	return _replay_bundle(path, out_dir)


## The last replay's account, for a test to read where a shell reads
## stdout and the exit code (like [member last_error]).
var last_replay: Dictionary = {}


## PLAY A BUNDLE'S GAME AGAIN and say whether it went the same way. The
## bundle is untrusted: read within its limits ([method LabBundle.read]),
## bundle.json checked ([method LabBundle.manifest_error]), the packs read
## as `--packs` reads them, the settings put through [method _parse_args],
## the decks through [DeckList]'s strict parse — and only then a game is
## played, from a task built here. Exit 0 the same result and log, 5
## another way, 2 a bundle this Lab cannot play, 1 an `--out` it cannot
## write.
func _replay_bundle(path: String, out_dir: String) -> int:
	var shown := path.get_file() if path.get_file() != "" else path
	var refused := {"kind": "bundle", "path": path, "flag": "--replay-bundle"}
	var read := LabBundle.read(ProjectSettings.globalize_path(path))
	if read.has("error"):
		return _refuse(2, "cannot replay: %s" % read.error, refused)
	var files: Dictionary = read.files
	var json := JSON.new()
	if json.parse(PackedByteArray(files[LabBundle.MANIFEST]).get_string_from_utf8()) != OK:
		return _refuse(2, "cannot replay %s: its %s is not JSON" % [shown, LabBundle.MANIFEST], refused)
	var bad := LabBundle.manifest_error(json.data)
	if bad != "":
		return _refuse(2, "cannot replay %s: %s" % [shown, bad], refused)
	var m: Dictionary = json.data
	# THE PACKS, as `--packs` reads them: a pack this game does not have is
	# a refusal that names it, never a game of proxies.
	var ids := PackedStringArray()
	for pack in m.made_by.get("packs", []):
		ids.append(String(pack.id))
	var chosen := parse_packs(",".join(ids) if not ids.is_empty() else "none", available_packs())
	if chosen.has("error"):
		return _refuse(2, "cannot replay %s: it was played with %s, and %s" % [shown,
			", ".join(ids), String(chosen.error)], refused)
	var refusal := enable_packs(chosen.ids)
	if refusal != "":
		return _refuse(2, "cannot replay %s: %s" % [shown, refusal], refused)
	_packs_in_force = chosen.ids
	# THE SETTINGS, through the parser every command line goes through.
	var opts := _parse_args(bundle_settings_argv(m))
	if opts.has("error") or opts.has("help"):
		return _refuse(2, "cannot replay %s: its settings are not ones this Lab plays (%s)"
			% [shown, String(opts.get("error", "help"))], refused)
	# THE DECKS, strictly: a card this game does not know refuses the replay.
	var lists: Array[DeckList] = []
	for member in [LabBundle.DECK_A, LabBundle.DECK_B]:
		if not files.has(member):
			return _refuse(2, "cannot replay %s: it holds no %s" % [shown, member], refused)
		var deck := DeckList.from_text(PackedByteArray(files[member]).get_string_from_utf8(), member)
		if not deck.errors.is_empty() or deck.cards.is_empty():
			var errors := PackedStringArray()
			for error in deck.errors.slice(0, 3):
				errors.append(bundle_deck_error(String(error)))
			return _refuse(2, "cannot replay %s: its %s does not load here (%s)" % [shown, member,
				"; ".join(errors) if not errors.is_empty() else "no cards"], refused)
		lists.append(deck)
	if not bool(opts.quiet) and not _quiet:
		_banner()
	_duel_opts = _duel_options(opts)
	_duel_opts["record"] = ""
	_duel_opts["max_steps"] = int(m.settings.get("max_steps", LabBundle.MAX_STEPS))
	LabSources.warm_up()
	var game: Dictionary = m.game
	var task := {"pair": int(game.get("pair", 0)), "arm": int(game.get("arm", -1)),
		"seed": int(game.seed), "a_on_play": bool(game.a_on_play),
		"deck_a": lists[0].cards, "deck_b": lists[1].cards,
		"sb_a": lists[0].sideboard, "sb_b": lists[1].sideboard, "dealt": "",
		"profile_a": String(opts.profile_a), "profile_b": String(opts.profile_b),
		"name_a": String(m.decks.a.name), "name_b": String(m.decks.b.name)}
	var started := Time.get_ticks_msec()
	var captured := _play_again(task, int(game.get("duel", 0)), bundle_match_key(task))
	if not bool(captured.get("done", false)):
		return _refuse(1, "the game in %s could not be played" % shown, refused)
	last_replay = _replay_verdict(m, files, captured, (Time.get_ticks_msec() - started) / 1000.0)
	last_replay["bundle"] = shown
	print("\n".join(replay_report(last_replay)))
	if out_dir != "":
		var out_absolute := ProjectSettings.globalize_path(out_dir)
		DirAccess.make_dir_recursive_absolute(out_absolute)
		if not DirAccess.dir_exists_absolute(out_absolute) \
				or not _write(out_absolute.path_join("replay.json"), JSON.stringify(last_replay, "  ") + "\n") \
				or not _write(out_absolute.path_join(LabBundle.LOG), "\n".join(captured.lines) + "\n") \
				or not _write(out_absolute.path_join(LabBundle.MPN), String(captured.mpn)):
			return _refuse(1, "cannot write the replay into '%s'" % out_dir,
				{"kind": "out", "path": out_dir, "flag": "--out"})
	return 0 if bool(last_replay.reproduced) else EXIT_NOT_REPRODUCED


## The replay's account: what the bundle said, what the game did now,
## whether they are the same, and everything that differs between the
## machine that made the bundle and this one — which is what says whether a
## difference was to be expected.
func _replay_verdict(m: Dictionary, files: Dictionary, captured: Dictionary, seconds: float) -> Dictionary:
	var was := String(m.outcome)
	var now := String(captured.outcome)
	var bundle_lines := PackedStringArray()
	var has_log := files.has(LabBundle.LOG)
	if has_log:
		bundle_lines = PackedStringArray(LabBundle.log_parts(
			PackedByteArray(files[LabBundle.LOG]).get_string_from_utf8()).lines)
	var difference := LabBundle.first_difference(bundle_lines, captured.lines) if has_log else {}
	var same := was == now and (not has_log or difference.is_empty())
	var notes := PackedStringArray()
	var made: Dictionary = m.made_by
	if String(made.get("version", "")) != LabConsole.version():
		notes.append("it was made by Shandalar %s; this is %s" % [String(made.get("version", "?")), LabConsole.version()])
	var commit := LabConsole.git_sha()
	if String(made.get("git", "")) != "" and commit != "" and String(made.git) != commit:
		notes.append("it was made at commit %s; this checkout is at %s" % [String(made.git).substr(0, 12), commit.substr(0, 12)])
	var godot := String(Engine.get_version_info().get("string", ""))
	if String(made.get("godot", "")) != godot:
		notes.append("it was played on Godot %s; this is Godot %s" % [String(made.get("godot", "?")), godot])
	var here := {}
	for pack in bundle_packs():
		here[String(pack.id)] = String(pack.content)
	for pack in made.get("packs", []):
		var content := String((pack as Dictionary).get("content", ""))
		if content != "" and String(here.get(String(pack.id), "")) != content:
			notes.append("%s here is not the bundle's: its card data differ" % String(pack.id))
	var moved := bundle_sources_changed(made.get("sources", {}))
	if not moved.is_empty():
		notes.append("%d of the scripts it was played with differ here (%s)" % [moved.size(), LabSources.named(moved)])
	var forks: Dictionary = m.settings.get("forks", {})
	var forks_here: Dictionary = captured.get("forks", {})
	var rule_notes := PackedStringArray()
	for key in forks:
		if not forks_here.has(String(key)):
			rule_notes.append("%s (unknown here)" % key)
		elif bool(forks[key]) != bool(forks_here[String(key)]):
			rule_notes.append("%s is %s here" % [key, "on" if bool(forks_here[String(key)]) else "off"])
	for key in forks_here:
		if not forks.has(String(key)):
			rule_notes.append("%s (new here)" % key)
	if not rule_notes.is_empty():
		notes.append("the rules differ: " + ", ".join(rule_notes))
	var changed := LabBundle.changed_members(m, files)
	if not changed.is_empty():
		notes.append("its files changed after it was made: " + ", ".join(changed))
	var stood: Dictionary = captured.stood
	return {"reproduced": same, "comparable": notes.is_empty(), "differences": Array(notes),
		"was": {"outcome": was, "turns": int(m.game.get("turns", 0)), "log_lines": bundle_lines.size(),
			"stall": String(m.get("stall", "")), "what": String(m.get("what", "")), "has_log": has_log},
		"now": {"outcome": now, "turns": int(captured.turns), "log_lines": (captured.lines as PackedStringArray).size(),
			"stall": String(captured.stall),
			"what": LabBundle.reason_text(now, String(captured.stall), stood, String(m.decks.a.name),
				int(m.settings.get("max_steps", LabBundle.MAX_STEPS))),
			"errors": captured.errors, "stood": stood},
		"first_difference": difference, "seconds": snappedf(seconds, 0.01),
		"game": "%s on the play against %s, seed %d" % _seats_words(m)}


static func _seats_words(m: Dictionary) -> Array:
	var a := "%s (%s)" % [String(m.decks.a.name), String(m.pilots.a.spec)]
	var b := "%s (%s)" % [String(m.decks.b.name), String(m.pilots.b.spec)]
	return [a, b, int(m.game.seed)] if bool(m.game.a_on_play) else [b, a, int(m.game.seed)]


## The scripts a bundle was played with whose files here are not the same
## (their MD5): project paths only (`res://`, no `..`), at most a few
## thousand — a bundle cannot make this look anywhere else.
static func bundle_sources_changed(sources: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	if not (sources is Dictionary):
		return out
	var seen := 0
	for path in sources:
		seen += 1
		if seen > 5000:
			break
		var file := String(path)
		if not file.begins_with("res://") or file.contains("..") or not file.ends_with(".gd"):
			continue
		if LabSources.file_stamp(file) != String(sources[path]):
			out.append(file)
	out.sort()
	return out


## The replay's report, for stdout.
static func replay_report(verdict: Dictionary) -> PackedStringArray:
	var was: Dictionary = verdict.get("was", {})
	var now: Dictionary = verdict.get("now", {})
	var lines := PackedStringArray([
		"Deck Lab replay: %s" % String(verdict.get("bundle", "")),
		"  the game:   %s" % String(verdict.get("game", "")),
		"  the bundle: %s" % _replay_said(was),
		"  played now: %s" % _replay_said(now),
	])
	var errors: Dictionary = now.get("errors", {})
	if int(errors.get("count", 0)) > 0:
		lines.append("  the engine reported %d error%s; the first: %s" % [int(errors.count),
			"" if int(errors.count) == 1 else "s", String((errors.get("first", ["?"]) as Array)[0])])
	var differences: Array = verdict.get("differences", [])
	if differences.is_empty():
		lines.append("  made on: the same version, scripts, card packs and rules as here")
	else:
		lines.append("  made on another setup than this one:")
		for note in differences:
			lines.append("    - " + String(note))
	var first: Dictionary = verdict.get("first_difference", {})
	if bool(verdict.get("reproduced", false)):
		lines.append("REPRODUCED: the same result%s." % (", and the same log line for line" if bool(was.get("has_log", false)) else ""))
	else:
		lines.append("NOT REPRODUCED: the game went another way.")
		if not first.is_empty():
			lines.append("  the logs part at line %d:" % int(first.line))
			lines.append("    bundle: %s" % String(first.bundle))
			lines.append("    now:    %s" % String(first.replay))
		if not bool(was.get("has_log", false)):
			lines.append("  The bundle's game was in play when its run stopped, and it holds no log; played now it ended as above.")
		elif differences.is_empty():
			lines.append("  The same version, scripts, packs and rules played it another way: that is a bug to report, with this bundle.")
		else:
			lines.append("  This setup differs from the one that made the bundle (above), so a different game is to be expected.")
	return lines


static func _replay_said(side: Dictionary) -> String:
	var what := String(side.get("what", ""))
	if what == "":
		what = String(side.get("outcome", ""))
	var lines := int(side.get("log_lines", 0))
	if String(side.get("outcome", "")) == "in_play":
		return what.get_slice(".", 0) + "."
	return "%s %s log line%s." % [what, LabConsole.commas(lines), "" if lines == 1 else "s"]


## ONE MATCH — the original's `&Best of:` (`Program/Text.res:2862`), which
## [MatchState] owns the rule for, played out headless.
##
## THREE THINGS MAKE A MATCH MORE THAN N DUELS, and all three are here:
##
##  * THE DECKS ARE COPIED. `task.deck_a` is the shared [DeckList]'s own
##    array, read right now by every other task of this pairing on other
##    threads; the sideboard step edits its deck, so a match works on
##    duplicates and nothing it does escapes this call.
##  * THE LOSER IS ON THE PLAY in the next duel — the tournament
##    convention, and the only reason a best-of-3 is not three
##    independent duels even without sideboarding. A drawn duel leaves it
##    where it was.
##  * BETWEEN DUELS, each seat SIDEBOARDS (with `--sideboard on`), on what
##    it saw and on nothing else. Rolls come from the finished duel's own
##    RNG, so a seeded match still replays line for line.
##
## Everything below indexes by DECK (0 = deck A, the pair's row deck), and
## converts to seats only where the engine needs one — a match moves a
## deck between seats and mixing the two indexes is the bug this note
## exists to prevent.
func _run_one_match(task: Dictionary) -> Dictionary:
	var sideboarding := bool(_duel_opts.get("sideboard", false))
	var format := String(_duel_opts.get("format", ""))
	if format == "":
		format = DeckFormat.UNRESTRICTED
	var deck_cards := [(task.deck_a as Array).duplicate(),
		(task.deck_b as Array).duplicate()]
	var boards := [(task.sb_a as Array).duplicate(),
		(task.sb_b as Array).duplicate()]
	var profiles := [String(task.profile_a), String(task.profile_b)]
	var memories := [AiMatchMemory.new(0), AiMatchMemory.new(1)]
	var state := MatchState.new()
	state.best_of = int(_duel_opts.best_of)
	# The match carries ONE seed and each duel draws its own from it, in
	# order — [MatchScreen]'s own rule, so a duel in the middle of a match
	# is reproducible as that duel of that match.
	var seeder := RandomNumberGenerator.new()
	seeder.seed = task.seed
	var a_on_play := bool(task.a_on_play)
	var turns_total := 0
	var duels := 0
	var stalled := false
	var fingerprints := PackedStringArray()
	var card_entries: Array = []
	var notes := {}
	while not state.is_over():
		var a_seat := 0 if a_on_play else 1
		var seat_decks := [deck_cards[0], deck_cards[1]] if a_seat == 0 \
			else [deck_cards[1], deck_cards[0]]
		var seat_profiles := [profiles[0], profiles[1]] if a_seat == 0 \
			else [profiles[1], profiles[0]]
		var watchers := [null, null]
		watchers[a_seat] = memories[0]
		watchers[1 - a_seat] = memories[1]
		var duel := _play_duel(seat_decks, seat_profiles, seeder.randi() | 1,
			watchers, _record_context(task, a_seat, duels + 1))
		# A MATCH PLAYED AGAIN FOR ONE OF ITS DUELS (THE REPORT BUNDLE) stops
		# once that duel is watched: what came after it is not the question.
		if bool(_capture.get("done", false)) and int(_capture.get("duel", 0)) > 0:
			break
		note_duel(notes, duel)
		duels += 1
		turns_total += int(duel["turns"])
		if duel.has("fingerprint"):
			fingerprints.append(duel["fingerprint"])
		if not duel["finished"]:
			# A stalled duel cannot be scored, so neither can the match.
			stalled = true
			if duel.has("cards"):
				card_entries.append(CardCensus.entry(-1, duel["cards"], a_seat))
			break
		var deck_winner := -1
		if not duel["drawn"] and int(duel["winner"]) >= 0:
			deck_winner = 0 if int(duel["winner"]) == a_seat else 1
		# The card census counts DUELS: each with its own winner.
		if duel.has("cards"):
			card_entries.append(CardCensus.entry(
				-1 if deck_winner < 0 else 1 - deck_winner, duel["cards"], a_seat))
		state.record(deck_winner)
		if deck_winner >= 0:
			a_on_play = deck_winner == 1
		for d in 2:
			(memories[d] as AiMatchMemory).end_duel()
		if sideboarding and not state.is_over():
			for d in 2:
				AiSideboard.sideboard(memories[d], deck_cards[d], boards[d],
					_profile(profiles[d]), duel["rng"], format)
	var record := {
		"a_won": not stalled and state.winner() == 0,
		"a_on_play": task.a_on_play,
		# The match's own length, in turns per duel — the figure the turn
		# histogram is drawn from, and the only one of these that is not a
		# match figure, because "a match took 34 turns" is not a number
		# anybody reads.
		"turns": int(round(float(turns_total) / maxi(duels, 1))),
		"stalled": stalled,
		"drawn": not stalled and state.winner() == -1,
	}
	# A match's fingerprint is its duels', in order — the sideboard step
	# between them shows in the next duel's log, so nothing is lost.
	if not fingerprints.is_empty():
		record["fingerprint"] = "+".join(fingerprints)
	record.merge(notes)
	if not card_entries.is_empty():
		record["cards"] = card_entries
	return record


## `wizard`, or `wizard:pays_sacrifices=off,counter_threshold=4` — a
## preset with knobs overridden ([method AiProfile.apply_overrides]),
## which is how a capability is measured against its own null without a
## scratch patch on the tree: the candidate on one seat, the same preset
## with the knob off on the other, same seeds. An unknown knob is a
## refusal at parse time, not a silent wizard.
static func _pilot(seat: int, spec: String) -> AiPlayer:
	return UnfairPlayer.new(seat) if spec == UNFAIR else AiPlayer.new(seat, _profile(spec))


static func _is_unfair_run(opts: Dictionary) -> bool:
	return opts.get("profile_a", "wizard") == UNFAIR or opts.get("profile_b", "wizard") == UNFAIR


static func _profile(spec: String) -> AiProfile:
	var profile_name := spec
	var overrides := ""
	var colon := spec.find(":")
	if colon >= 0:
		profile_name = spec.substr(0, colon)
		overrides = spec.substr(colon + 1)
	var profile: AiProfile
	match profile_name:
		"apprentice": profile = AiProfile.apprentice()
		"magician": profile = AiProfile.magician()
		"sorcerer": profile = AiProfile.sorcerer()
		_: profile = AiProfile.wizard()
	if overrides != "":
		var bad := profile.apply_overrides(overrides)
		if bad != "":
			push_error("--profile: unknown knob '%s' in '%s'" % [bad, spec])
	return profile


## Load one deck, and — when [param format] is set — REFUSE it here rather
## than playing a thousand games with an illegal deck. Parse time is the
## only place a format refusal is any use.
##
## A DECK HOLDING PROXIES IS REFUSED HERE TOO, and by name, exactly as
## `--format` refuses. The Lab is a door into a duel like any other
## ([ProxyCard]'s class doc lists them), and it is the door where getting
## it wrong is worst: a strict load already drops an unresolvable name, so
## without this the Lab would happily play a thousand games with a deck
## silently short of cards and report the win rate as if it meant
## something. The strict load below is what stops that; this is what
## EXPLAINS it, because "unknown/unimplemented card" is a parse complaint
## and "this deck is proxies, you cannot duel with it" is the answer.
# ------------------------------------------------------------ the packs --

## The packs `--packs` put in force for this process, `null` without the
## switch: the run then plays the base cards alone
## ([method base_cards_by_default]).
var _packs_in_force: Variant = null

## The CardPacks autoload's script, for its static tables: a `--script`
## run cannot name the autoload ([method card_packs]).
const PacksScript := preload("res://game/card_packs.gd")


## The CardPacks autoload, reached through the tree: a `--script` run
## compiles before the autoloads are named, so `CardPacks` is not an
## identifier here (the isolated `tools/pack_N_deck_lab.gd` entry points
## go through `root.get_node` for the same reason), but the node is in
## the tree by the time `_initialize` runs — and under a test or the
## shipped build's `--deck-lab` route alike. `null` without it.
static func card_packs() -> Node:
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		return (loop as SceneTree).root.get_node_or_null("CardPacks")
	return null


## The pack ids the CardPacks autoload found, or none without it. The
## Lab runs inside `_initialize`, which Godot calls BEFORE any autoload's
## `_ready` — the node is in the tree, its scan has not happened — so
## the scan is asked for here when it has not been (`_ready` repeated it
## on the way out until 2026-12-16, which is why an older Lab log lists
## the packs it found twice; [method _initialize]).
static func available_packs() -> Array:
	var packs := card_packs()
	if packs == null:
		return []
	if packs.available_ids().is_empty():
		packs.discover()
	return packs.available_ids()


## `--packs` read: `all` is every id in [param available] (the packs the
## CardPacks autoload found), `none` is the base cards alone, and a list
## is ids — `pack-3` or the bare `3` — each of which must be found.
## Returns `{"ids": Array[String]}` or `{"error": String}`.
static func parse_packs(value: String, available: Array) -> Dictionary:
	var word := value.strip_edges().to_lower()
	var ids: Array[String] = []
	if word == "all":
		for id in available:
			ids.append(String(id))
		return {"ids": ids}
	if word == "none":
		return {"ids": ids}
	for piece in word.split(",", false):
		var id := piece.strip_edges()
		if id.is_valid_int():
			id = "pack-" + id
		if not id.begins_with("pack-") or not id.trim_prefix("pack-").is_valid_int() \
				or int(id.trim_prefix("pack-")) < 1:
			return {"error": "--packs takes all, none or pack ids like pack-3,pack-7 — not '%s'" % piece.strip_edges()}
		if not available.has(id):
			var packs := card_packs()
			if packs == null:
				return {"error": "%s was not found — the card packs are not loaded in this run" % id}
			var known: Array = packs.known_ids()
			if not known.has(id):
				return {"error": "%s is not a pack this build knows — its packs are %s"
					% [id, ", ".join(PackedStringArray(known))]}
			var looked := PackedStringArray()
			for path in packs.candidate_paths(id):
				looked.append(ProjectSettings.globalize_path(String(path)))
			return {"error": "%s was not found — looked for %s at: %s"
				% [id, packs.file_name_for(id), ", ".join(looked)]}
		if not ids.has(id):
			ids.append(id)
	return {"ids": ids}


## Put [param ids] and no other pack in force for this process: the
## setting is changed IN MEMORY and never saved — the player's own
## choice in the game is untouched — and the CardPacks autoload
## re-reads it the way the Extras window's switch makes it, so the
## registry reloads with those packs' sets. The three isolated
## `tools/pack_N_deck_lab.gd` entry points did this by hand for one
## pack each under the test profile; this is the ordinary route
## (2026-09-25). Empty is the base cards alone. Returns a refusal, or
## "" when every pack is on.
static func enable_packs(ids: Array) -> String:
	var packs := card_packs()
	if packs == null:
		return "the card packs are not loaded in this run"
	# A worker comes here straight from its payload, before any scan
	# (`_initialize` runs before the autoload's `_ready`) — a pack no scan
	# has found is a pack that cannot be enabled.
	available_packs()
	var wanted: Array[String] = []
	for id in ids:
		wanted.append(String(id))
	Settings.set_value("enabled_card_packs", wanted, false)
	packs._configure_registry()
	CardRegistry.ensure_loaded()
	var missing: Array = packs.missing_requirements(wanted)
	if not missing.is_empty():
		return "could not enable %s" % ", ".join(PackedStringArray(missing))
	return ""


## The threads past which one process plays slower, not faster ([method jobs_note]).
const JOBS_PLATEAU := 4


## The note for `--jobs` [param asked] ("" at [constant JOBS_PLATEAU] or
## fewer, and for 0, the default). Measured 2026-12-07: a 240-game matrix
## (five decks, `--procs 1`) took 111 s on one thread, 64 s on four and
## 196 s on eight — every plain GDScript call costing ~25 times as much on
## each of eight threads — and wrote the same matchups.csv each time. Not
## clamped: the line is played as it was asked.
static func jobs_note(asked: int) -> String:
	if asked <= JOBS_PLATEAU:
		return ""
	return ("deck_lab: --jobs %d: more than %d threads in one process plays slower, not faster "
		+ "(a 240-game run took 64 s on 4 threads and 196 s on 8); the results are the same at any "
		+ "count — --procs N is where the speed is") % [asked, JOBS_PLATEAU]


## The packs actually on for this process, for a plan and a record to
## name (`packs` stays the switch's own value, `null` without it, as
## results.json has always had it): READ FROM THE CARD REGISTRY, which is
## what the games are played with (smoothness campaign 2026-12-16, slab-2).
## It used to be the game's own setting, and a `--script` run — which
## never applies that setting — recorded nine packs on while every game
## was played on the base cards.
static func packs_on() -> Array:
	var ids: Array[String] = []
	if CardRegistry.optional_pack_enabled():
		ids.append(PacksScript.ID)
	for code in CardRegistry.extra_set_order():
		var id := PacksScript.pack_of_set(code)
		if id != "" and not ids.has(id):
			ids.append(id)
	PacksScript.sort_ids(ids)
	return Array(ids)


## WITHOUT `--packs`, THE BASE CARDS ALONE (smoothness campaign 2026-12-16,
## slab-2, the lead's ruling): a run then plays the same games on every
## machine, whatever packs its game has switched on. A `--script` run never
## applied the game's setting and needs nothing here; the shipped game's
## `--deck-lab` route (and a test) runs after the CardPacks autoload put the
## setting's packs in the registry, and those are taken out again, in memory
## only, as `--packs none` would. Returns a refusal, or "".
static func base_cards_by_default() -> String:
	if packs_on().is_empty():
		return ""
	return enable_packs([])


## What a deck refused for proxies needs, when packs would play it: the
## packs [param names] come in that this run does not have, and the line
## that says which `--packs` puts them in — `{"ids": [], "text": ""}` when
## no pack holds any of them (smoothness campaign 2026-12-16, slab-2).
static func packs_hint(names: Array) -> Dictionary:
	var packs := card_packs()
	var ids: Array[String] = []
	var held := 0
	if packs != null:
		var on := packs_on()
		for name in names:
			var wanted: Array[String] = []
			wanted.assign(packs.packs_required_by([String(name)] as Array[String]))
			if wanted.is_empty():
				continue
			held += 1
			for id in wanted:
				if not on.has(id) and not ids.has(id):
					ids.append(id)
	if ids.is_empty():
		return {"ids": ids, "text": ""}
	PacksScript.sort_ids(ids)
	var numbers := PackedStringArray()
	for id in ids:
		numbers.append(id.trim_prefix("pack-"))
	var listed: String = ids[0] if ids.size() == 1 else "%s and %s" % [
		", ".join(PackedStringArray(ids.slice(0, ids.size() - 1))), ids[ids.size() - 1]]
	var who := ("This card comes" if held == 1 else "These cards come") if held == names.size() \
		else ("One of them comes" if held == 1 else "%d of them come" % held)
	return {"ids": ids, "text": "%s in %s: add --packs %s (or --packs all) — without --packs the Lab plays the base cards alone."
		% [who, listed, ",".join(numbers)]}


## The path [method _load_deck] would read `path` from, spelled so that
## it reads the same from any folder: a library deck named bare or as
## `decks/NAME` becomes its `res://decks/NAME`; an absolute or scheme
## path is already that.
static func resolved_deck_path(path: String) -> String:
	if path.is_absolute_path() or path.contains("://"):
		return path
	for candidate in ["res://" + path, "res://decks/" + path]:
		if FileAccess.file_exists(candidate):
			return candidate
	return path


func _load_deck(path: String, format := "") -> DeckList:
	var tries := [path, "decks/" + path, "res://decks/" + path]
	for candidate in tries:
		if FileAccess.file_exists(candidate):
			var deck := DeckList.load_file(candidate)
			if not deck.errors.is_empty():
				var lenient := DeckList.load_file(candidate, false)
				var proxied := ProxyCard.refusal_for(lenient.cards,
					lenient.sideboard)
				if proxied != "":
					printerr("deck_lab: %s cannot be played:" % candidate)
					printerr("  " + proxied)
					var message := "%s cannot be played: %s" % [candidate, proxied]
					var detail := {"kind": "deck", "path": candidate, "problems": [proxied]}
					var hint := packs_hint(lenient.proxies)
					if String(hint["text"]) != "":
						printerr("  " + String(hint["text"]))
						message += " " + String(hint["text"])
						detail["packs_needed"] = hint["ids"]
						# The deck is at fault, not a switch: the hint's
						# `--packs` is the way out, not the flag to blame.
						detail["flag"] = ""
					_refuse(2, message, detail, true)
					return null
			if deck.errors.is_empty():
				if format != "":
					# Sideboard included: it is part of the deck for
					# legality even though the Lab never swaps it in.
					var refusal := DeckFormat.legal(deck.cards, format,
						deck.sideboard)
					if refusal != "":
						printerr("deck_lab: %s does not meet the format:" % candidate)
						printerr("  " + refusal)
						_refuse(2, "%s does not meet the format: %s" % [candidate, refusal],
							{"kind": "deck", "path": candidate, "format": format,
							"problems": [refusal]}, true)
						return null
				_deck_files[deck] = candidate
				return deck
			printerr("deck_lab: problems in '%s':" % candidate)
			for problem in deck.errors:
				printerr("  " + problem)
			# WHAT TO DO ABOUT IT. A card the pool does not implement yet
			# is the usual cause, and it is not the same complaint as a
			# typo — one is fixed by editing the list, the other by
			# waiting for the card. Neither is obvious from "unknown
			# card", and the converter is deliberately lenient.
			printerr("  the Lab plays IMPLEMENTED cards only, so a deck may parse")
			printerr("  everywhere else and still be refused here. ./tools/deck_convert.sh")
			printerr("  converts such a deck without complaint; editing the list is")
			printerr("  the fix for a misspelling (names must be exact and printed).")
			_refuse(2, "problems in '%s': %s" % [candidate, "; ".join(
				PackedStringArray(deck.errors))],
				{"kind": "deck", "path": candidate, "problems": deck.errors}, true)
			return null
	_deck_not_found(path, tries)
	return null


## THE SINGLE MOST COMMON MISTAKE THIS TOOL SEES, and until now it was
## answered with a list of three paths that did not exist. A deck
## argument is a PATH (`decks/big_green.deck`), not a deck's name, and the
## three things a reader needs are: that fact, the nearest real files, and
## what a folder does instead. All three are here.
func _deck_not_found(path: String, tried: Array) -> void:
	printerr("deck_lab: deck file not found: '%s'" % path)
	printerr("  looked for: %s" % ", ".join(PackedStringArray(tried)))
	var pool := _every_shipped_deck()
	var near := suggest_decks(path, pool)
	if not near.is_empty():
		printerr("  did you mean:")
		for candidate in near:
			printerr("      %s" % candidate)
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
		printerr("  '%s' is a FOLDER: a folder is a pool, not a deck —" % path)
		printerr("      --gauntlet %s   (deck A against each of them)" % path)
		printerr("      --matrix %s     (every deck against every other)" % path)
		_not_found_line(path, tried, near, true)
		return
	printerr("  deck arguments are PATHS to a deck file, not deck names:")
	printerr("      --deck-a decks/big_green.deck      yes")
	printerr("      --deck-a \"Big Green\"               no")
	var shipped := 0
	for candidate in pool:
		if not candidate.trim_prefix("decks/").contains("/"):
			shipped += 1
	printerr("  `ls decks/` lists the %d decks in the folder itself; %d more are in"
		% [shipped, pool.size() - shipped])
	printerr("  its subfolders, reached with --group (see --help).")
	_not_found_line(path, tried, near, false)


## The JSON line behind [method _deck_not_found] — `kind` deck, the path
## as typed, the paths tried, the nearest real files, and whether the
## path is a folder (a pool, not a deck).
func _not_found_line(path: String, tried: Array, near: PackedStringArray,
		folder: bool) -> void:
	var detail := {"kind": "deck", "path": path, "tried": tried, "folder": folder}
	if not near.is_empty():
		detail["suggestions"] = Array(near)
	_refuse(2, "deck file not found: '%s'" % path, detail, true)


## THE "DID YOU MEAN" behind a bad deck path, as a pure function of what
## was typed and what exists — so a test can pin it.
##
## Matching is on the FILE NAME without its extension, with spaces,
## dashes and underscores treated alike: `"Big Green"`, `big-green`,
## `big_green` and `BIG_GREEN.DECK` all find `decks/big_green.deck`.
## That is not indulgence — the name a person has to type is the one they
## last saw in a REPORT, where it is spelled `Big Green`.
static func suggest_decks(typed: String, pool: PackedStringArray,
		limit := 3) -> PackedStringArray:
	var by_key := {}
	var keys := PackedStringArray()
	for candidate in pool:
		var key := deck_key(String(candidate))
		if not by_key.has(key):
			by_key[key] = []
			keys.append(key)
		(by_key[key] as Array).append(String(candidate))
	var out := PackedStringArray()
	for key in LabConsole.closest(deck_key(typed), keys, limit):
		for candidate in by_key[key]:
			if out.size() < limit:
				out.append(String(candidate))
	return out


## A deck path reduced to the thing worth comparing: its file name, no
## extension, no case, and no difference between a space, a dash and an
## underscore.
static func deck_key(path: String) -> String:
	return path.get_file().get_basename().to_lower() \
		.replace("_", " ").replace("-", " ").strip_edges()


## Every deck file the project ships, for the "did you mean" above. Read
## from disk rather than a list, so a deck added tomorrow is suggested
## tomorrow. Sorted, so the suggestion order is stable.
func _every_shipped_deck() -> PackedStringArray:
	var found: Array = []
	# The subfolders too: `decks/1997/<group>/` and the community folders
	# hold 300+ decks, and a name typed from one of those is exactly the
	# case where a suggestion earns its keep.
	_collect_deck_paths("res://decks", found)
	found.sort()
	var out := PackedStringArray()
	for entry in found:
		out.append(String(entry).replace("res://", ""))
	return out


func _collect_deck_paths(dir_path: String, found: Array) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		var full := dir_path.path_join(entry)
		if dir.current_is_dir():
			if not entry.begins_with("."):
				_collect_deck_paths(full, found)
		elif entry.ends_with(".deck") or entry.ends_with(".dec") \
				or entry.ends_with(".dck"):
			found.append(full)
		entry = dir.get_next()


## EVERY FLAG THAT TAKES A VALUE, and one line each saying what the value
## is. This table IS the parser's list — an argument that is not a key
## here is an unknown option — and it is what a refusal quotes, so
## `--games` with nothing after it answers its own question instead of
## sending the reader to --help:
##
##     deck_lab: --games needs a value  (--games N: games per matchup,
##     default 1000)
##
## `test_every_flag_is_documented` pins every key to a line in HELP, so a
## flag cannot be added quietly.
const FLAG_HINTS := {
	"--deck-a": "--deck-a PATH: the deck under test, e.g. decks/big_green.deck",
	"--deck-b": "--deck-b PATH: one opponent deck, or the word `random`",
	"--gauntlet": "--gauntlet LIST|DIR: opponents, comma-separated or a folder",
	"--matrix": "--matrix LIST|DIR: >= 2 decks to play a round robin",
	"--field": "--field LIST|DIR|FILE.txt: the decks under test in tournament mode, each played against every --gauntlet/--deck-b deck",
	"--top": "--top N: tournament mode — how many of the field's best the report details and top.txt lists, default 10",
	"--deck-pool": "--deck-pool LIST|DIR: what `random` draws from (default decks/)",
	"--games": "--games N: games per matchup, default 1000",
	"--seed": "--seed N: base RNG seed, 0 or more, default 1 — the same seed replays a run",
	"--jobs": "--jobs N: worker threads INSIDE one process, default min(4, cores) (0 = default — see --procs)",
	"--procs": "--procs N: separate worker processes, default 8 when the run is big enough and the free memory holds them (1 = none). Each is ~700 MB",
	"--profile-a": "--profile-a NAME[:knob=value,...]: apprentice|magician|sorcerer|wizard; separate unrated challenge: unfair",
	"--profile-b": "--profile-b NAME[:knob=value,...]: apprentice|magician|sorcerer|wizard; separate unrated challenge: unfair",
	"--out": "--out DIR: where report.txt/results.json/matchups.csv are written (a relative DIR is under the project root)",
	"--packs": "--packs all|none|LIST: the card packs loaded for this run, e.g. pack-3,pack-7 (default: none, the base cards alone)",
	"--elo-file": "--elo-file PATH: the Elo ledger, default " + EloLedger.DEFAULT_PATH,
	"--lives": "--lives N or A,B: starting life per seat, default 20,20",
	"--ante": "--ante N: cards staked per seat before the deal, default 0",
	"--names": "--names A,B: the two seat names, default SeatZero,SeatOne",
	"--format": "--format NAME: unrestricted|wild|type1|type1.5|highlander",
	"--group": "--group NAME: keep one deck group when a folder is expanded, or `all` for every group",
	"--mulligan": "--mulligan on|off: offer the mulligan before turn 1, default on",
	"--rules": "--rules modern_mana_burn|modern|fifth: which ruleset, default modern_mana_burn (the player's default table)",
	"--rule": "--rule KEY=on|off: override one rules fork; repeatable",
	"--best-of": "--best-of N: play matches of 1, 3 or 5 duels instead of single duels",
	"--sideboard": "--sideboard on|off: AI sideboards between duels; needs --best-of 3 or 5",
	"--sweep": "--sweep KNOB=V1,V2,...: measure one AI knob at each value against its null, with a control pair (see --help, THE SWEEP)",
	"--null": "--null VALUE: the swept knob's null — off for a boolean knob, the preset's own value for a number",
	"--control-deck-a": "--control-deck-a PATH: the sweep's control pair, deck A — a deck the knob cannot fire on",
	"--control-deck-b": "--control-deck-b PATH: the sweep's control pair, deck B",
	"--progress": "--progress auto|bar|log|off|json: auto is a redrawing bar on a terminal and a heartbeat line a minute in a log; bar and log force one shape either way; off keeps the banner; json is one JSON line a second for a program",
	"--record": "--record losses|stalls|all|errors: write the engine log of every game deck A lost, of every stalled game, of every game, or of every game whose play raised an engine error, to OUT/records/ (see --record-max)",
	"--record-max": "--record-max N: at most N game logs per run, default 50 (0 = no cap; a thousand logs is a gigabyte)",
	"--export-decisions": "--export-decisions DIR: one JSON line per decision (the deciding seat's view, its legal options, its pick, the outcome), one DIR/<game>.jsonl file a game",
	"--resume": "--resume OUT: finish the interrupted run in OUT from its run.json and checkpoint.jsonl; takes no other switch but --quiet, --no-banner, --progress, --procs and --jobs",
	"--replay-bundle": "--replay-bundle PATH: play the game in a report bundle (--bundle) again and say whether it went the same way (exit 0) or another way (exit 5); takes only --out DIR, --quiet and --no-banner",
}

## The flags that take no value. Same contract as [constant FLAG_HINTS]:
## the parser reads this table, --help must name each key, and a refusal
## can quote the line.
const TOGGLE_HINTS := {
	"-h": "-h: this help",
	"--help": "--help: this help",
	"--no-svg": "--no-svg: skip the SVG charts",
	"--no-elo": "--no-elo: do not touch the Elo ledger (use it for reruns)",
	"--quiet": "--quiet: no banner and no progress bar — the report still prints",
	"--no-banner": "--no-banner: keep the progress bar, drop the artwork",
	"--dry-run": "--dry-run: print the plan as JSON on stdout and play nothing",
	"--cards": "--cards: count the cards each seat saw and played, and write cards.csv (a sweep's games.csv gains six columns)",
	"--bundle": "--bundle: with --record, a report bundle beside each game log (OUT/records/<name>.zip) that plays the game again anywhere; alone it records the stalls",
}


## "unknown option '--gmaes'" is true but unhelpful when the shell has
## already eaten the typo. The refusal names the nearest flags instead —
## one mistyped letter is a bigram score around 0.8, so the suggestion is
## almost always the flag that was meant.
static func unknown_option(arg: String) -> String:
	var flags := PackedStringArray()
	for flag in FLAG_HINTS:
		flags.append(String(flag))
	for flag in TOGGLE_HINTS:
		flags.append(String(flag))
	# MEASURED, not guessed (Godot's `String.similarity` is a bigram
	# score): `--gamez` is 0.83 against `--games`, `--rulz` 0.80 against
	# `--rule`, `--gmaes` 0.50 against `--games`, `--jbos` 0.40 against
	# `--jobs` — and `--wat`, which means nothing, is 0.36 against its
	# nearest flag. So the floor sits at 0.40, and the 0.05 spread keeps
	# the answer to the flags actually in contention (a tie like
	# `--deck_a` between `--deck-a` and `--deck-b` shows both).
	var near := flags_near(arg)
	if near.is_empty():
		return "unknown option '%s'" % arg
	return "unknown option '%s' — did you mean %s?" % [arg, " or ".join(near)]


## The flags [method unknown_option] would name, as a list — the
## refusal's `suggestions` (2026-09-27).
static func flags_near(arg: String) -> PackedStringArray:
	var flags := PackedStringArray()
	for flag in FLAG_HINTS:
		flags.append(String(flag))
	for flag in TOGGLE_HINTS:
		if not flags.has(String(flag)):
			flags.append(String(flag))
	return LabConsole.closest(arg, flags, 2, 0.40, 0.05)


## The flags whose value must be a whole number. `String.to_int()` is
## silent about "abc" (it is 0), so `_parse_args` refuses these up front.
## THE HIGHEST SEED A GAME MAY CARRY, 2^53 (2026-10-03): the checkpoint
## and results.json are JSON, which Godot parses into doubles, and past
## 2^53 a double no longer holds every whole number — a resumed run's
## seeds came back rounded and named games nobody played.
const SEED_CEILING := 1 << 53

## THE BOOKKEEPING A RUN HOLDS (campaign 2026-12-16). Every game of a run
## is a work order and, once played, a record, both in memory from before
## the first game until the report: measured on 387fcfce at 1,325 bytes a
## work order and 749 a record (200,000 of each, `OS.get_static_memory_usage`).
## `--games 99999999999` — one 9 too many — started building them and took
## the machine's memory with it; a run whose bookkeeping would need more
## than half of what the machine has free is refused before anything is
## built ([method memory_refusal]).
const BYTES_PER_GAME := 2100


## How many games a run's work list holds: pairs × games, and for a sweep
## every arm (the null and each value) on every pair and the control pair.
static func games_held(opts: Dictionary, pair_count: int) -> float:
	var games := float(int(opts.get("games", 0)))
	var sweep: Dictionary = opts.get("sweep", {})
	if sweep.is_empty():
		return float(pair_count) * games
	var values: Variant = sweep.get("values", [])
	var arms := 1 + (int(values.size()) if (values is Array or values is PackedStringArray) else 0)
	return float(pair_count + 1) * games * float(arms)


## Why a run of [param games] games is refused for the memory its
## bookkeeping takes, "" when it fits in half of [param available] bytes
## (a machine that cannot say what it has free, -1, is not refused).
static func memory_refusal(games: float, available: int) -> String:
	if available <= 0 or games * BYTES_PER_GAME <= available / 2.0:
		return ""
	return ("this run holds every game's work order and record in memory until its report: %s games is about %s, "
		+ "and this machine has %s free — play it as smaller runs (fewer --games, or several runs, each with its own --seed)") % [
		LabConsole.commas(int(minf(games, 9.0e18))), _bytes_words(games * BYTES_PER_GAME),
		_bytes_words(float(available))]


## THE MEMORY THE MACHINE HAS FREE, in bytes, or -1 when it cannot say.
## On Linux the kernel's own MemAvailable — what a process can have without
## swapping, the page cache it gives back included. Godot's `available` is
## the free pages and little more there: 1.9 GB on the desk where
## MemAvailable said 7.5 (measured 2026-12-16), which would refuse runs and
## processes the machine holds easily. Elsewhere, Godot's answer.
static func free_memory() -> int:
	var meminfo := FileAccess.open("/proc/meminfo", FileAccess.READ)
	if meminfo != null:
		for _line in 64:
			var line := meminfo.get_line()
			if line.begins_with("MemAvailable:"):
				var kb := line.trim_prefix("MemAvailable:").strip_edges().trim_suffix("kB").strip_edges()
				if kb.is_valid_int():
					return int(kb) * 1024
			if meminfo.eof_reached():
				break
	return int(OS.get_memory_info().get("available", -1))


static func _bytes_words(bytes: float) -> String:
	if bytes >= 1.0e12:
		return "%.1f TB" % (bytes / 1.0e12)
	if bytes >= 1.0e9:
		return "%.1f GB" % (bytes / 1.0e9)
	return "%d MB" % int(bytes / 1.0e6)
const WHOLE_NUMBER_FLAGS := ["--games", "--seed", "--jobs", "--procs", "--ante", "--best-of", "--top", "--record-max"]

## What `--record` may ask for: the games deck A (the row deck) lost,
## the games nobody finished, every game, or the games whose play raised an
## engine error (campaign 2026-12-20, [method _errors_watch]).
const RECORD_FILTERS := ["losses", "stalls", "all", "errors"]
const RECORD_MAX_DEFAULT := 50


func _parse_args(argv: PackedStringArray) -> Dictionary:
	var opts := {
		"deck_a": "", "opponents": [], "gauntlets": [], "matrix_pool": [],
		"deck_pool": "",
		# THE TOURNAMENT (2026-09-26): `field_specs` is what --field was
		# given, `field` the deck paths it expanded to after the loop —
		# like the gauntlet, so a folder or a FILE.txt may be typed
		# before or after anything else. `top` is how much of the
		# ranking the report details.
		"field_specs": [], "field": [], "top": 10,
		"games": 1000,
		"seed": 1, "jobs": 0, "procs": 0,
		"profile_a": "wizard", "profile_b": "wizard",
		"out": "", "no_svg": false, "no_elo": false,
		"elo_file": EloLedger.DEFAULT_PATH,
		# TERMINAL CHROME, not a duel setting: none of it reaches a game,
		# and all of it is already off when stderr is not a terminal.
		# `progress` is "" for "nobody said", which is how an explicit
		# --progress can win over the one --quiet implies.
		"quiet": false, "no_banner": false, "progress": "",
		# THE PLAN ALONE (2026-09-27): every check runs, no game does.
		"dry_run": false,
		# THE GAME LOGS (2026-09-27): "" records nothing; a filter of
		# RECORD_FILTERS writes the engine's own log of each game the
		# filter admits, up to `record_max` files (0 = every one).
		"record": "", "record_max": RECORD_MAX_DEFAULT,
		# THE REPORT BUNDLES (2026-12-18): a .zip beside each game log
		# --record keeps; alone, --record stalls. `replay_bundle` is read
		# by `_main` before this parser runs, like `resume`.
		"bundle": false, "replay_bundle": "",
		# THE DECISION RECORDS (2026-12-11): "" writes none; a folder
		# gets one .jsonl file a game ([DecisionExport]).
		"export_decisions": "",
		# THE CARD CENSUS (2026-12-15): off counts nothing ([CardCensus]).
		"cards": false,
		# THE RESUME (2026-09-27): the folder of an interrupted run, ""
		# for a run of its own. `_main` acts on it before parsing.
		"resume": "",
		# The duel settings. Every default here is what this script did
		# before the flag existed — see the class doc — but two: the rules
		# below, and the mulligan.
		"lives": [20, 20], "ante": 0, "names": ["SeatZero", "SeatOne"],
		"format": "", "group": "",
		# THE MULLIGAN (owner, 2026-10-28): ON, because every real duel
		# offers it (`OpeningHand.run`) and a Lab hand nobody would keep
		# measures a game nobody plays. Runs before that date played the
		# sevens as dealt (a resumed one still does: `resume_mulligan`).
		"mulligan": true,
		# THE RULES (owner, 2026-10-07): the player's own default table,
		# RulesOptions.DEFAULT_PRESET — modern rules with mana burn on —
		# not plain modern, so a Lab measurement sees the mana burn a
		# player's duel would punish. Runs before 0.50.16 played `modern`
		# (a resumed one still does: `_resume`).
		"rules": RulesOptions.DEFAULT_PRESET, "rule_overrides": {},
		# THE MATCH PARAMETERS. Both default to `&Free play` — one duel,
		# no sideboarding — which is exactly what this script did before
		# they existed, so the determinism baseline is untouched.
		"best_of": MatchState.FREE_PLAY, "sideboard": false,
		# THE SWEEP (see that section): {} for a plain run. `sweep_null`
		# is "" until `sweep_options_error` has filled it in, because the
		# default depends on the knob and on `--profile-a`.
		"sweep": {}, "sweep_null": "", "control_a": "", "control_b": "",
		# THE CARD PACKS in force, `null` for the game's own choice — see
		# `packs_in_force`; `_main` applies them before this parser runs.
		"packs": null,
	}
	# `--group` IS READ FIRST, before the loop, because `--gauntlet DIR`
	# and `--matrix DIR` expand their pools as they are parsed — so a
	# filter parsed afterwards would silently do nothing on half the
	# command lines people will actually type.
	_group_filter = ""
	_walk_every_group = false
	_proxy_decks_skipped = 0
	for scan in argv.size() - 1:
		if argv[scan] == "--group":
			_group_filter = GROUP_FLAGS.get(argv[scan + 1].to_lower(), "")
			_walk_every_group = argv[scan + 1].to_lower() == EVERY_GROUP
	var i := 0
	while i < argv.size():
		var arg := argv[i]
		# THE TWO FLAG TABLES ARE THE PARSER'S OWN LIST, so a flag cannot
		# exist without a one-line explanation for --help to check and for
		# an error message to quote (test_every_flag_is_documented).
		if TOGGLE_HINTS.has(arg):
			match arg:
				"-h", "--help":
					return {"help": true}
				"--no-svg":
					opts.no_svg = true
				"--no-elo":
					opts.no_elo = true
				"--quiet":
					opts.quiet = true
					opts.no_banner = true
				"--no-banner":
					opts.no_banner = true
				"--dry-run":
					opts.dry_run = true
				"--cards":
					opts.cards = true
				"--bundle":
					opts.bundle = true
			i += 1
			continue
		if not FLAG_HINTS.has(arg):
			return {"error": unknown_option(arg), "suggestions": Array(flags_near(arg))}
		i += 1
		# A FLAG WITH NO VALUE SAYS WHAT THE VALUE WOULD HAVE BEEN. "--games
		# needs a value" leaves the reader to go and look it up; the hint
		# table already holds the sentence, so it is quoted here.
		if i >= argv.size():
			return {"error": "%s needs a value  (%s)" % [arg, FLAG_HINTS[arg]]}
		var value := argv[i]
		# `to_int()` READS "abc" AS 0 — so `--seed abc` used to run
		# seed 0, `--jobs abc` every core and `--best-of abc` free
		# play, all silently. (`--lives` checks its own N or A,B.)
		if WHOLE_NUMBER_FLAGS.has(arg) and not value.is_valid_int():
			return {"error": "%s takes a whole number, not '%s'  (%s)"
				% [arg, value, FLAG_HINTS[arg]]}
		match arg:
			"--deck-a": opts.deck_a = value
			"--deck-b": opts.opponents.append(value)
			# EXPANDED AFTER THE LOOP, not here: a DIR excludes the
			# deck under test, and `--gauntlet` may be typed before
			# `--deck-a` — expanded inline, that order put the deck
			# under test in its own gauntlet (until 2026-09-02).
			"--gauntlet": opts.gauntlets.append(value)
			# Likewise, and for the same reason.
			"--deck-pool": opts.deck_pool = value
			# And the field: expanded after the loop, unfiltered — see
			# `_expand_pool`'s `filtered` and the tournament checks.
			"--field": opts.field_specs.append(value)
			"--top":
				opts.top = value.to_int()
				opts.top_given = true
				if opts.top < 1:
					return {"error": "--top must be >= 1"}
			"--matrix":
				var pool := _expand_pool(value, "")
				if pool.size() < 2:
					return {"error": "--matrix needs at least 2 decks in '%s'%s"
						% [value, _subfolders_note(value)]}
				opts.matrix_pool = pool
			"--games":
				opts.games = value.to_int()
				if opts.games < 1:
					return {"error": "--games must be >= 1"}
			"--seed":
				opts.seed = value.to_int()
				# MtgGame.setup rolls its own seed for a negative one, so
				# every game of the run would be unrepeatable (2026-10-03).
				if opts.seed < 0:
					return {"error": "--seed must be >= 0 — a negative seed makes every game roll its own, and the run could not be repeated"}
			"--procs":
					if value.to_int() < 0:
						return {"error": "--procs must be >= 0 (0 = decide from the size of the run)"}
					opts.procs = value.to_int()
			"--jobs":
				opts.jobs = value.to_int()
				if opts.jobs < 0:
					return {"error": "--jobs must be >= 0 (0 = default min(4, cores))"}
			"--profile-a", "--profile-b":
				# `wizard` or `wizard:knob=value,...` (see _profile): the
				# preset is checked by name, the knobs by trying them on.
				var spec := value.to_lower()
				var colon := spec.find(":")
				var preset := spec if colon < 0 else spec.substr(0, colon)
				if not PROFILES.has(preset) and preset != UNFAIR:
					return {"error": "unknown profile '%s'" % value}
				if preset == UNFAIR and colon >= 0:
					return {"error": "unfair is a separate Wizard challenge; profile overrides are not supported"}
				if colon >= 0:
					var check := profile_overrides_error(preset, spec.substr(colon + 1), value)
					if check != "":
						return {"error": check}
				opts["profile_a" if arg == "--profile-a" else "profile_b"] = spec
			"--out":
				# `results/` and `results` are the same folder; the
				# slash used to reach the "wrote results//{...}" line.
				opts.out = value.rstrip("/") if value.length() > 1 else value
			"--elo-file": opts.elo_file = value
			"--lives":
				var parts := value.split(",", false)
				if parts.size() == 1:
					opts.lives = [parts[0].to_int(), parts[0].to_int()]
				elif parts.size() == 2:
					opts.lives = [parts[0].to_int(), parts[1].to_int()]
				else:
					return {"error": "--lives takes N or A,B"}
				for part in parts:
					if not part.is_valid_int():
						return {"error": "--lives takes whole numbers, not '%s'" % part}
				for life in opts.lives:
					if life < 1:
						return {"error": "--lives must be >= 1"}
			"--ante":
				opts.ante = value.to_int()
				if opts.ante < 0:
					return {"error": "--ante must be >= 0"}
			"--names":
				var who := value.split(",", false)
				if who.size() != 2:
					return {"error": "--names takes A,B"}
				opts.names = [who[0], who[1]]
			"--format":
				var format: String = FORMAT_FLAGS.get(value.to_lower(), "")
				if format == "":
					return {"error": "unknown format '%s' (try %s)" % [
						value, ", ".join(FORMAT_FLAGS.keys())]}
				opts.format = format
			"--group":
				var group: String = GROUP_FLAGS.get(value.to_lower(), "")
				if value.to_lower() == EVERY_GROUP:
					group = EVERY_GROUP
				if group == "":
					return {"error": "unknown deck group '%s' (try %s, or all)" % [
						value, ", ".join(GROUP_FLAGS.keys())]}
				opts.group = group
			"--mulligan":
				if not ["on", "off"].has(value.to_lower()):
					return {"error": "--mulligan takes on or off"}
				opts.mulligan = value.to_lower() == "on"
			"--progress":
				if not PROGRESS_MODES.has(value.to_lower()):
					return {"error": "--progress takes one of %s, not '%s'"
						% [", ".join(PROGRESS_MODES), value]}
				opts.progress = value.to_lower()
			"--record":
				if not RECORD_FILTERS.has(value.to_lower()):
					return {"error": "--record takes one of %s, not '%s'"
						% [", ".join(RECORD_FILTERS), value]}
				opts.record = value.to_lower()
			"--record-max":
				opts.record_max = value.to_int()
				if opts.record_max < 0:
					return {"error": "--record-max must be >= 0 (0 = no cap)"}
			"--export-decisions":
				if value.strip_edges() == "":
					return {"error": "--export-decisions needs a folder  (%s)" % FLAG_HINTS[arg]}
				opts.export_decisions = value
			# Read by `_main` before this parser runs (THE RESUME); it is
			# in the table so that the parser is total over it.
			"--resume": opts.resume = value
			# Likewise (THE REPORT BUNDLE): `_main` takes the line first.
			"--replay-bundle": opts.replay_bundle = value
			# [MatchState.LENGTHS] AND NOTHING ELSE — 1, 3
			# or 5, for that class's own reasons:
			# `@DIALOG_ENDEXP1DUEL_MATCHPROGRESS` ships exactly
			# two record sentences, one per length, with the
			# number written into the sentence (so 3 and 5 and
			# never 7), and `@DIALOG_GAUNTLETOPTIONS` adds the
			# gauntlet's `Best of &One`.
			"--best-of":
				opts.best_of = value.to_int()
				if not MatchState.LENGTHS.has(opts.best_of):
					return {"error": "--best-of takes one of %s"
						% str(MatchState.LENGTHS)}
			"--sideboard":
				if not ["on", "off"].has(value.to_lower()):
					return {"error": "--sideboard takes on or off"}
				opts.sideboard = value.to_lower() == "on"
			"--rules":
				var ids: Array = RulesOptions.PRESETS.map(func(p: Dictionary) -> String: return String(p["id"]))
				if not ids.has(value.to_lower()):
					return {"error": "--rules takes %s" % " or ".join(PackedStringArray(ids))}
				opts.rules = value.to_lower()
			"--rule":
				var split := value.split("=", false)
				if split.size() != 2 or not ["on", "off"].has(
						split[1].to_lower()):
					return {"error": "--rule takes KEY=on or KEY=off"}
				var known := false
				for fork in RulesOptions.FORKS:
					if fork["key"] == split[0]:
						known = true
						break
				if not known:
					return {"error": "unknown rules fork '%s'" % split[0]}
				opts.rule_overrides[split[0]] = split[1].to_lower() == "on"
			"--sweep":
				var sweep := parse_sweep(value)
				if sweep.has("error"):
					return {"error": sweep.error}
				opts.sweep = sweep
			# Checked against the knob's type once the knob is known, in
			# `sweep_options_error` — `--null` may be typed first.
			"--null": opts.sweep_null = value.to_lower()
			"--packs":
				var chosen := parse_packs(value, available_packs())
				if chosen.has("error"):
					return {"error": chosen.error}
				opts.packs = chosen.ids
			"--control-deck-a": opts.control_a = value
			"--control-deck-b": opts.control_b = value
		i += 1
	# A BUNDLE IS OF A RECORDED GAME (2026-12-18): `--bundle` alone keeps
	# the games it was made for, the stalls; with a filter, that filter's.
	if bool(opts.bundle) and String(opts.record) == "":
		opts.record = "stalls"
	if _is_unfair_run(opts):
		opts.no_elo = true
		if not opts.sweep.is_empty():
			return {"error": "unfair challenges cannot be mixed with fair profile sweeps"}
	# `--gauntlet`, now that `--deck-a` is known whichever side it was on.
	for value in opts.gauntlets:
		var pool := _expand_pool(value, opts.deck_a)
		if pool.is_empty():
			if not _expand_pool(value, "").is_empty():
				return {"error": "no opponent decks in '%s' but deck A itself (a gauntlet excludes deck A; --deck-b plays the mirror)" % value}
			return {"error": "no opponent decks found in '%s'%s%s"
				% [value, _subfolders_note(value), _proxies_note()]}
		opts.opponents.append_array(pool)
	# `Side&board between duels` HAS NO MOMENT IN FREE PLAY — nor in a
	# best-of-ONE match, which is a single duel with a scoreboard: the
	# swap happens between two duels, and there is no second duel.
	if opts.sideboard and opts.best_of < 3:
		return {"error": "--sideboard needs --best-of 3 or 5 (there is nothing between one duel and no other)"}
	# THE SWEEP'S OWN CHECKS, here because the matrix branch below returns
	# early and a sweep with --matrix is one of the things it refuses.
	var sweep_error := sweep_options_error(opts)
	if sweep_error != "":
		return {"error": sweep_error}
	if not opts.matrix_pool.is_empty():
		if opts.deck_a != "" or not opts.opponents.is_empty():
			return {"error": "--matrix does not combine with --deck-a/--deck-b/--gauntlet"}
		if not opts.field_specs.is_empty():
			return {"error": "--matrix does not combine with --field (a tournament is --field against --gauntlet)"}
		if opts.deck_pool != "":
			return {"error": "--deck-pool has nothing to draw for in --matrix mode"}
		return opts
	if not opts.field_specs.is_empty():
		var field_error := tournament_options_error(opts)
		if field_error != "":
			return {"error": field_error}
		var seen := {}
		var repeated := 0
		for value in opts.field_specs:
			var pool := _expand_pool(value, "", false)
			if pool.is_empty():
				return {"error": "no decks found in the field '%s'%s%s"
					% [value, _subfolders_note(value), _proxies_note()]}
			# ONCE EACH (2026-09-26): `--field a/ --field a/top.txt` named
			# the same deck twice and ranked it twice — against itself
			# too, in matchups.csv. The same file by its resolved path
			# is one contestant.
			for path in pool:
				var key := resolved_deck_path(String(path))
				if seen.has(key):
					repeated += 1
					continue
				seen[key] = true
				opts.field.append(path)
		if repeated > 0:
			printerr("deck_lab: %d deck(s) named more than once by --field play once" % repeated)
		return opts
	if bool(opts.get("top_given", false)):
		return {"error": "--top only means something in tournament mode (--field)"}
	if opts.deck_a == "":
		return {"error": "--deck-a is required (or use --matrix, or --field for a tournament)"}
	if opts.opponents.is_empty():
		return {"error": "need --deck-b, --gauntlet, or --matrix"}
	# `random` on both sides would make the per-opponent breakdown
	# two-dimensional and the Elo attribution ambiguous. One side.
	var random_sides := 1 if is_random(opts.deck_a) else 0
	for opponent in opts.opponents:
		if is_random(opponent):
			random_sides += 1
	if random_sides > 1:
		return {"error": "only one side may be `%s`" % RANDOM_TOKEN}
	if opts.deck_pool != "" and random_sides == 0:
		return {"error": "--deck-pool only means something with a `%s` deck"
			% RANDOM_TOKEN}
	return opts


## The `<random deck>` stand-in that sits in the deck list where a real
## deck would. It never plays: every task swaps it for the deck the field
## actually dealt, and it is kept out of the Elo ledger — it is a label
## for a row of the report, not a deck.
func _field_placeholder() -> DeckList:
	var placeholder := DeckList.new()
	placeholder.deck_name = RANDOM_LABEL
	return placeholder


## The field breakdown as plain data for results.json — [] when no side
## was the field, so a run without one writes the same key it always did
## not write anything else into.
## [param several]: the field played more than one deck (`--deck-a
## random` against a gauntlet), so each row also names the one it played
## — `against` — and a run of one field pair writes what it always did.
func _field_json(field_rows: Array, several := false) -> Array:
	var out: Array = []
	for row in field_rows:
		var stats: Dictionary = (row["stats"] as Dictionary).duplicate()
		stats.erase("turns")
		stats["deck"] = row["name"]
		if several:
			stats["against"] = row["against"]
		out.append(stats)
	return out


func _deck_names(list: Array[DeckList]) -> PackedStringArray:
	var names := PackedStringArray()
	for deck in list:
		names.append(deck.deck_name)
	return names


## WHETHER A FOLDER IS THE LAB'S TO MARK (2026-10-03): one that is not
## there yet, holds nothing (a `.gdignore` aside), or holds a run of the
## Lab's own (its run.json, or the results.json of a run from before
## run.json existed) — AutoDeck's own rule for `--force`. `--out decks`
## used to drop a `.gdignore` into the project's deck folder, and a
## folder the importer skips is a folder the export leaves out.
static func out_is_ours(absolute: String) -> bool:
	if not DirAccess.dir_exists_absolute(absolute):
		return true
	var dir := DirAccess.open(absolute)
	if dir == null:
		return false
	if FileAccess.file_exists(absolute.path_join(RUN_JSON)) \
			or FileAccess.file_exists(absolute.path_join("results.json")):
		return true
	dir.include_hidden = true
	var held := Array(dir.get_files()) + Array(dir.get_directories())
	held.erase(".gdignore")
	return held.is_empty()


## THE DEFAULT FOLDER'S OWN NAME (2026-10-03): [param base] when no
## folder holds it, else `base_2`, `base_3`, ... — and with [param claim]
## the folder is made here, one `mkdir` each, so two runs started in the
## same second cannot both take one name. A plan claims nothing.
static func fresh_out_dir(base: String, claim: bool) -> String:
	var parent := ProjectSettings.globalize_path(base).get_base_dir()
	if claim:
		DirAccess.make_dir_recursive_absolute(parent)
	for n in range(1, 100_000):
		var candidate := base if n == 1 else "%s_%d" % [base, n]
		var absolute := ProjectSettings.globalize_path(candidate)
		if claim:
			var made := DirAccess.make_dir_absolute(absolute)
			if made != ERR_ALREADY_EXISTS:
				# OK, or a failure the creation in `_main` reports in its
				# own words.
				return candidate
		elif not DirAccess.dir_exists_absolute(absolute) \
				and not FileAccess.file_exists(absolute):
			return candidate
	return base


## A run directory INSIDE THE PROJECT is otherwise imported: Godot reads
## every `.csv` under `res://` as a translation table and writes one
## `.translation` resource per column beside it — 333 of them across 37
## runs by the time the review of 2026-09-02 looked. A `.gdignore` in the
## directory makes the importer skip it (the same file assets/cardart/
## carries). Directories outside the project are left alone.
static func _keep_the_importer_out(out_dir: String) -> void:
	var dir := DirAccess.open(out_dir)
	if dir == null:
		return
	var project_root := ProjectSettings.globalize_path("res://")
	# Globalized, because `DirAccess.open("res://x")` says `res://x` and
	# the comparison missed every `res://` output directory (2026-09-26).
	var here := ProjectSettings.globalize_path(dir.get_current_dir())
	if not here.path_join("").begins_with(project_root):
		return
	var marker := FileAccess.open(out_dir.path_join(".gdignore"), FileAccess.WRITE)
	if marker != null:
		marker.close()


## A comma list of files, or a directory of *.deck/*.dec (minus exclude).
##
## A DIR IS ITS OWN FILES ONLY unless `--group` is set — the default
## field (`decks/`) is the five starter decks and DEFAULTS NEVER MOVE
## (class doc), so the decks the 2026-09-02 port filed UNDER `decks/`
## (`decks/1997/<group>/`, `decks/tournament/`, `decks/community/`,
## `decks/extended_community/`) are reached by naming their group, which
## walks the subfolders, or by naming their folder.
## A DIR deck that holds proxies (most of `decks/tournament/` and
## `decks/extended_community/`, whose cards this pool does not all hold
## yet) is SKIPPED with a note on stderr rather than failing the whole
## pool: `--gauntlet decks/ --group extended_community` then honestly
## finds only the proxy-free few. A single named file is never skipped —
## if you named it, you meant it, and [method _load_deck] says why not.
func _expand_pool(value: String, exclude_path: String, filtered := true) -> Array:
	# A LISTED GAUNTLET DROPS DECK A TOO (2026-09-26): "deck A excluded"
	# is what `--gauntlet` promises, and a comma list or a deck-list
	# file that named it was a mirror match diluting the record — the
	# thing the manual warns about — while `--gauntlet decks/` kept the
	# promise. Excluded by file name, as the directory walk does.
	if value.contains(","):
		return _without_deck(Array(value.split(",", false)), exclude_path)
	if value.to_lower().ends_with(".txt"):
		return _without_deck(deck_list_file(value), exclude_path)
	var dir_path := value
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir_path)):
		# THE SHIPPED LIBRARY IS INSIDE THE .pck: on a play copy there is
		# no `decks/` on disk, and `res://decks/` is a folder only to
		# DirAccess itself, never to the globalized path (2026-09-26 —
		# `--gauntlet decks/` refused on the 0.40.20 play copy).
		if DirAccess.dir_exists_absolute("res://" + dir_path):
			dir_path = "res://" + dir_path
		else:
			# maybe a single file; deck loading will judge
			return _without_deck([value], exclude_path)
	var found: Array = []
	_collect_decks(dir_path, exclude_path,
		_group_filter != "" or _walk_every_group, found, filtered)
	found.sort()
	return found


## [param paths] less the entries that name [param exclude_path]'s file
## (none when it is "" or `random`).
static func _without_deck(paths: Array, exclude_path: String) -> Array:
	if exclude_path == "" or is_random(exclude_path):
		return paths
	var kept: Array = []
	for path in paths:
		if String(path).get_file() != exclude_path.get_file():
			kept.append(path)
	return kept


## A DECK LIST AS A TEXT FILE (2026-09-26): one deck path per line, blank
## lines and `#` comments skipped, a relative name read beside the file
## itself — which is exactly what the AutoDeck CLI's decklist.txt and a
## tournament's top.txt are, so either names the field of the next run.
## [] when the file cannot be read, which the caller refuses as an empty
## pool. Absolute paths and `res://`/`user://` paths are taken as typed.
static func deck_list_file(path: String) -> Array:
	var tries := [path, "res://" + path]
	var text := ""
	var home := ""
	for candidate in tries:
		if FileAccess.file_exists(candidate):
			text = FileAccess.get_file_as_string(candidate)
			home = candidate.get_base_dir()
			break
	if text == "":
		return []
	var out: Array = []
	for raw_line in text.split("\n"):
		var line := raw_line.strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		if line.is_absolute_path() or line.contains("://") \
				or FileAccess.file_exists(line):
			out.append(line)
		else:
			out.append(home.path_join(line))
	return out


## Why a DIR came up empty when it did not look empty: the deck files
## its subfolders hold, which a DIR is walked into only with `--group`
## (2026-09-25: `--gauntlet decks/1997/` found nothing and said so
## without a word about the 157 decks one folder down). "" when there
## are none, or when the value was no folder at all.
func _subfolders_note(value: String) -> String:
	if _group_filter != "" or _walk_every_group:
		return ""
	var dir_path := value
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir_path)):
		dir_path = "res://" + value
		if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir_path)):
			return ""
	var below := 0
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return ""
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if dir.current_is_dir() and not entry.begins_with("."):
			below += _deck_files_under(dir_path.path_join(entry))
		entry = dir.get_next()
	if below == 0:
		return ""
	return " — its subfolders hold %d deck file%s, and a DIR is walked into them with --group NAME" \
		% [below, "" if below == 1 else "s"]


## How many deck files are under [param dir_path], subfolders included.
func _deck_files_under(dir_path: String) -> int:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return 0
	var count := 0
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if dir.current_is_dir():
			if not entry.begins_with("."):
				count += _deck_files_under(dir_path.path_join(entry))
		elif entry.ends_with(".deck") or entry.ends_with(".dec") or entry.ends_with(".dck"):
			count += 1
		entry = dir.get_next()
	return count


## The deck files of one directory into [param found] — and, when
## [param recurse] is set, of every subfolder under it, depth-first.
func _collect_decks(dir_path: String, exclude_path: String, recurse: bool,
		found: Array, filtered := true) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		var full := dir_path.path_join(entry)
		if dir.current_is_dir():
			if recurse and not entry.begins_with("."):
				_collect_decks(full, exclude_path, recurse, found, filtered)
		elif (entry.ends_with(".deck") or entry.ends_with(".dec") or entry.ends_with(".dck")) \
				and entry != exclude_path.get_file():
			# `--group`: a DIR expands to one group's decks only. A single
			# named file is never filtered — if you named it, you meant it.
			# Nor is the FIELD of a tournament (`filtered` off): a folder
			# of mined decks is not filed under any group, and --group
			# is there to choose the gauntlet.
			if not filtered or _group_filter == "" or DeckGroups.of(full) == _group_filter:
				var lenient := DeckList.load_file(full, false)
				if lenient.proxies.is_empty():
					found.append(full)
				else:
					_proxy_decks_skipped += 1
					printerr("deck_lab: skipping %s (%d proxy card%s — see docs/decks-1997.md)"
						% [full, lenient.proxies.size(),
							"" if lenient.proxies.size() == 1 else "s"])
		entry = dir.get_next()


## Set from `--group` before the pools are expanded; "" means every group.
var _group_filter := ""
## How many DIR decks this run's expansions skipped for proxy cards —
## so an empty pool can say that the folder was not empty, it was
## unplayable without a pack (see [method _proxies_note]).
var _proxy_decks_skipped := 0


## Why a pool came up empty when its folder held deck files: they were
## skipped as proxies, which with a mined field means the packs it was
## built from are not in play. "" when nothing was skipped.
func _proxies_note() -> String:
	if _proxy_decks_skipped == 0:
		return ""
	return " — %d deck file%s skipped for proxy cards; a field mined with --packs X is played with the same --packs X (or --packs all)" \
		% [_proxy_decks_skipped, "" if _proxy_decks_skipped == 1 else "s"]
## `--group all` (2026-09-26): walk a DIR into its subfolders the way a
## group does, and keep every deck found — the whole library in one word.
var _walk_every_group := false
## The `--group` value that means every group.
const EVERY_GROUP := "all"


## The non-default duel settings, one line, or "" when everything is at
## its default. Kept out of a default run's output on purpose — see the
## class doc's note about the determinism check.
func _settings_line(opts: Dictionary) -> String:
	var parts := PackedStringArray()
	if _is_unfair_run(opts): parts.append("UNFAIR current-hand challenge; unrated; not a fair benchmark")
	if opts.lives != [20, 20]:
		parts.append("life %d/%d" % [opts.lives[0], opts.lives[1]])
	if opts.ante > 0:
		parts.append("ante %d" % opts.ante)
	if opts.format != "":
		parts.append("format %s" % opts.format)
	if opts.group != "":
		parts.append("group %s" % opts.group)
	if not opts.get("field", []).is_empty() and int(opts.get("top", 10)) != 10:
		parts.append("top %d" % opts.top)
	if not opts.mulligan:
		parts.append("mulligan off")
	if opts.best_of != MatchState.FREE_PLAY:
		parts.append("best of %d" % opts.best_of)
	if opts.sideboard:
		parts.append("sideboard on")
	if opts.rules != RulesOptions.DEFAULT_PRESET:
		parts.append("rules %s" % opts.rules)
	for key in opts.rule_overrides:
		parts.append("%s=%s" % [key, "on" if opts.rule_overrides[key] else "off"])
	if opts.get("packs") != null:
		var ids: Array = opts.packs
		parts.append("packs %s" % ("none" if ids.is_empty() else ", ".join(PackedStringArray(ids))))
	return "settings: " + "   ".join(parts) if not parts.is_empty() else ""


## CSV text is data, not a label to sanitize. A real run with the title
## `Audit, "Burn"` wrote `Audit  "Burn"` before this fix (2026-09-13).
## Quote only when needed, so ordinary names keep byte-identical CSVs.
static func csv_cell(value: String) -> String:
	if value.contains(",") or value.contains('"') \
			or value.contains("\n") or value.contains("\r"):
		return '"' + value.replace('"', '""') + '"'
	return value


## False when the file could not be opened — and `_main` then exits 1,
## because a run whose report.txt never landed is not a result, however
## green the console looked.
func _write(path: String, content: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("deck_lab: cannot write %s" % path)
		return false
	# A FILE THAT OPENED IS NOT A FILE THAT WAS WRITTEN (2026-10-03): a
	# full disk takes the open and refuses the bytes, and the run said
	# exit 0 over a truncated results.json.
	var stored := file.store_string(content)
	file.flush()
	var err := file.get_error()
	file.close()
	if not stored or err != OK:
		printerr("deck_lab: cannot finish writing %s (%s)" % [path, error_string(err)])
		return false
	return true


# ============================================================== THE SWEEP ==
#
# THE METHOD, which is older than this section. Every AI capability
# docs/ROADMAP.md has measured (the engine room, the trade, the life a
# tap costs — "THE 2026-09-06 PASS") was measured the same way:
#
#   the CANDIDATE pair   deck A piloted with the knob at the value under
#                        test, deck B with it at the null, same seeds;
#   the NULL pair        both seats at the null — the baseline the
#                        candidate's win rate is a delta from;
#   the CONTROL pair     two decks the knob CANNOT fire on, candidate
#                        against null. It has to replay the control's own
#                        null run game for game, and until it does the
#                        delta on the candidate pair is not the knob's —
#                        it is the knob plus whatever else moved.
#
# By hand that was three `--profile-a wizard:knob=...` runs per value, a
# `matchups.csv` diff for the control, and a table typed up afterwards;
# `--sweep` is the three pairs over one seed set, in one work list, with
# one report — and a control judged on the ENGINE LOG of every game
# rather than on a row of summary numbers, because two games can share a
# winner and a turn count and still not be the same game.
#
# EXIT 4 IS THE VERDICT. A sweep whose control moved prints its report
# in full (the failure is IN the report, naming the first game that
# differed and how) and then refuses to exit 0, so a script that runs a
# sweep and reads the deltas cannot mistake a broken measurement for a
# finding.

## The exit code of a sweep whose control pair did not replay its null
## game for game. Distinct from 1 (the run broke) because the run did not
## break: it finished, wrote every file, and the measurement failed.
const EXIT_CONTROL_MOVED := 4

## The record fields the control's verdict names when they differ, after
## the fingerprint. A fingerprint already implies every one of them; they
## are compared so the FAIL line can say "turns 12 vs 15" rather than
## only "the log differs".
const VERDICT_FIELDS := ["a_won", "turns", "stalled", "drawn"]

## The result of a `--sweep KNOB=V1,V2,...` value: `{knob, type, values}`
## with the values normalised (booleans to on/off, whole numbers to their
## digits) — or `{error}`. The knob is checked against a real profile, so
## an unknown one is refused at parse time exactly as `--profile-a`
## refuses it; a value is checked against the knob's TYPE, because
## `AiProfile.apply_overrides` reads `counter_threshold=abc` as 0 and
## `pays_sacrifices=maybe` as off, silently, and a sweep over a typo is
## a sweep over the wrong thing.
static func parse_sweep(value: String) -> Dictionary:
	var eq := value.find("=")
	if eq < 0:
		return {"error": "--sweep takes KNOB=V1,V2,... (%s)" % FLAG_HINTS["--sweep"]}
	var knob := value.substr(0, eq).strip_edges().to_lower()
	var probe := AiProfile.wizard()
	var knob_type := TYPE_NIL if knob.is_empty() or knob == "profile_name" \
		else typeof(probe.get(knob))
	if not [TYPE_BOOL, TYPE_INT, TYPE_FLOAT].has(knob_type):
		return {"error": "unknown knob '%s' in --sweep '%s'" % [knob, value]}
	var values := PackedStringArray()
	for raw in value.substr(eq + 1).split(",", false):
		var normalised := knob_value(knob_type, raw)
		if normalised == "":
			return {"error": "--sweep %s: '%s' is not a %s" % [knob,
				raw.strip_edges(), knob_type_name(knob_type)]}
		var outside := knob_range_error(knob, normalised)
		if outside != "":
			return {"error": "--sweep %s" % outside}
		if values.has(normalised):
			return {"error": "--sweep %s: '%s' is listed twice" % [knob, normalised]}
		values.append(normalised)
	if values.is_empty():
		return {"error": "--sweep %s: no values (KNOB=V1,V2,...)" % knob}
	return {"knob": knob, "type": knob_type, "values": values}


## What is wrong with the `knob=value,...` tail of a `--profile-a
## PRESET:...` spec, or "". The knob's NAME is checked by trying it on
## (the profile knows its own knobs); the VALUE is checked against the
## knob's type the way `--sweep` checks its values (2026-09-26 — until
## then `wizard:counter_threshold=abc` read 0 and `pays_sacrifices=maybe`
## read off, silently, and the report's settings line printed the typo
## as if it were the knob's value).
static func profile_overrides_error(preset: String, tail: String, spec: String) -> String:
	var probe := _profile(preset)
	for part in tail.split(",", false):
		var eq := part.find("=")
		if eq < 0:
			return "unknown knob '%s' in profile '%s' (knobs are KNOB=VALUE)" % [part, spec]
		var knob := part.substr(0, eq).strip_edges()
		var raw := part.substr(eq + 1).strip_edges()
		if knob == "profile_name" or knob.is_empty() or probe.get(knob) == null:
			return "unknown knob '%s' in profile '%s'" % [knob, spec]
		var knob_type := typeof(probe.get(knob))
		var normalised := knob_value(knob_type, raw)
		if normalised == "":
			return "profile '%s': '%s' is not a %s (the knob %s takes one)" \
				% [spec, raw, knob_type_name(knob_type), knob]
		var outside := knob_range_error(knob, normalised)
		if outside != "":
			return "profile '%s': %s" % [spec, outside]
	return probe.apply_overrides(tail)


## THE KNOBS WITH A RANGE (bug hunt 2026-10-21): the two probabilities
## [AiProfile] documents as "in [0, 1]". The name and the type were checked
## (2026-09-26) and the range was not, so `wizard:mistake_chance=2` played a
## pilot that fumbles every action and the settings line printed the 2 as
## a setting.
const KNOB_RANGES := {"mistake_chance": [0.0, 1.0], "aggression": [0.0, 1.0]}


## What is wrong with [param normalised] (a [method knob_value]) as a value
## of [param knob] — "" when it is in [constant KNOB_RANGES]' range or the
## knob has none.
static func knob_range_error(knob: String, normalised: String) -> String:
	if not KNOB_RANGES.has(knob):
		return ""
	var bounds: Array = KNOB_RANGES[knob]
	var value := normalised.to_float()
	if value < float(bounds[0]) or value > float(bounds[1]):
		return "%s takes a value from %s to %s, not %s" % [knob,
			str(bounds[0]), str(bounds[1]), normalised]
	return ""


## [param raw] as a value of a knob of [param knob_type], normalised —
## "" when it is not one. The spellings are [method
## AiProfile.apply_overrides]'s own, so what the sweep accepts is what the
## profile will read.
static func knob_value(knob_type: int, raw: String) -> String:
	var text := raw.strip_edges().to_lower()
	match knob_type:
		TYPE_BOOL:
			if text in ["on", "true", "1", "yes"]:
				return "on"
			if text in ["off", "false", "0", "no"]:
				return "off"
			return ""
		TYPE_INT:
			return str(text.to_int()) if text.is_valid_int() else ""
		TYPE_FLOAT:
			return text if text.is_valid_float() else ""
	return ""


static func knob_type_name(knob_type: int) -> String:
	match knob_type:
		TYPE_BOOL: return "boolean (on/off)"
		TYPE_INT: return "whole number"
		TYPE_FLOAT: return "number"
	return "knob value"


## What is wrong with the sweep flags as parsed, or "" — and, on the way,
## the null's default: off for a boolean knob, and for a number the value
## the seat-A preset (with its own `--profile-a` overrides applied) already
## carries, so that "candidate against the null" means "against the
## shipped pilot" unless `--null` says otherwise.
##
## A SWEEP REFUSES WHAT IT WOULD OTHERWISE IGNORE. `--matrix` has no seat
## A to put a candidate on; `random` on a seat is a different opponent per
## game on each arm, which the control's game-for-game comparison cannot
## read; a `--profile-a` that already names the knob would be overridden
## by every arm; and the Elo ledger is never written by an experiment, so
## an `--elo-file` here is a flag that lies about the run.
static func sweep_options_error(opts: Dictionary) -> String:
	var sweep: Dictionary = opts.sweep
	if sweep.is_empty():
		if opts.control_a != "" or opts.control_b != "":
			return "--control-deck-a/--control-deck-b only mean something with --sweep"
		if opts.sweep_null != "":
			return "--null only means something with --sweep"
		return ""
	if not opts.matrix_pool.is_empty():
		return "--sweep does not combine with --matrix (the candidate sits on seat A, and a matrix has no seat A)"
	if not opts.field_specs.is_empty():
		return "--sweep does not combine with --field (a sweep measures one deck A; a field is many)"
	if is_random(opts.deck_a):
		return "--sweep needs a named deck on seat A, not `%s`" % RANDOM_TOKEN
	for opponent in opts.opponents:
		if is_random(opponent):
			return "--sweep needs named opponents, not `%s` (the control compares game for game)" % RANDOM_TOKEN
	if opts.control_a == "" or opts.control_b == "":
		return "--sweep needs its control pair: --control-deck-a DECK --control-deck-b DECK, two decks the knob cannot fire on"
	if opts.elo_file != EloLedger.DEFAULT_PATH:
		return "--elo-file: a sweep is an experiment and never writes the Elo ledger"
	var knob: String = sweep.knob
	for spec in [opts.profile_a, opts.profile_b]:
		var colon := String(spec).find(":")
		if colon < 0:
			continue
		for part in String(spec).substr(colon + 1).split(",", false):
			if part.substr(0, part.find("=")).strip_edges() == knob:
				return "--sweep %s: the knob is also set in --profile '%s'; the sweep sets it on every arm" % [knob, spec]
	if opts.sweep_null == "":
		var preset := _profile(opts.profile_a)
		opts.sweep_null = "off" if int(sweep.type) == TYPE_BOOL \
			else knob_value(int(sweep.type), str(preset.get(knob)))
	else:
		var normalised := knob_value(int(sweep.type), opts.sweep_null)
		if normalised == "":
			return "--null: '%s' is not a %s" % [opts.sweep_null,
				knob_type_name(int(sweep.type))]
		var outside := knob_range_error(knob, normalised)
		if outside != "":
			return "--null: %s" % outside
		opts.sweep_null = normalised
	# AN EXPERIMENT NEVER RATES. `--no-elo` is accepted as well because it
	# agrees; it is set here so the rest of the run needs no second rule.
	opts.no_elo = true
	return ""


## [param spec] (`wizard`, or `wizard:aggression=0.7`) with one more knob
## set — the profile spec a sweep arm hands the seat.
static func with_knob(spec: String, knob: String, value: String) -> String:
	return "%s%s%s=%s" % [spec, "," if spec.contains(":") else ":", knob, value]


## The arms of a sweep, in the order they are played and reported: the
## NULL first (index 0, both seats at the null), then one CANDIDATE per
## value (seat A at the value, seat B at the null). Each arm is
## `{value, is_null, profile_a, profile_b}`; the same arms are played on
## every test pair and on the control pair.
static func sweep_arms(knob: String, values: PackedStringArray, null_value: String,
		profile_a: String, profile_b: String) -> Array:
	var arms: Array = [{
		"value": null_value, "is_null": true,
		"profile_a": with_knob(profile_a, knob, null_value),
		"profile_b": with_knob(profile_b, knob, null_value),
	}]
	for value in values:
		arms.append({
			"value": value, "is_null": false,
			"profile_a": with_knob(profile_a, knob, value),
			"profile_b": with_knob(profile_b, knob, null_value),
		})
	return arms


## THE CONTROL'S VERDICT — a pure function of two record lists, index-
## matched game for game: [param arm] is the control pair with the knob
## at a value on seat A, [param null_arm] the same pair, same seeds, with
## the knob at the null on both. [param seeds] is index-matched too, so
## the FAIL line can name the seed that reproduces the game.
##
## It reads the RECORDS and nothing else: the fingerprint each game
## carries (the engine's log, hashed — [method _play_duel]), then the
## [constant VERDICT_FIELDS], which a fingerprint already implies but a
## reader wants named. A record WITHOUT a fingerprint is a difference,
## never a pass: the verdict is only worth anything when it was reached
## through the games' own artefacts.
##
## Returns `{pass, games, differing, first}` — `first` is "" on a pass,
## and otherwise names the first game that differed and every way it did.
static func control_verdict(arm: Array, null_arm: Array, seeds: Array) -> Dictionary:
	var verdict := {"pass": false, "games": arm.size(), "differing": 0, "first": ""}
	if arm.size() != null_arm.size():
		verdict.differing = absi(arm.size() - null_arm.size())
		verdict.first = "%d games against the null's %d" % [arm.size(), null_arm.size()]
		return verdict
	for i in arm.size():
		var a: Dictionary = arm[i]
		var n: Dictionary = null_arm[i]
		var differences := PackedStringArray()
		var print_a := String(a.get("fingerprint", ""))
		var print_n := String(n.get("fingerprint", ""))
		if print_a == "" or print_n == "":
			differences.append("no fingerprint on the game")
		elif print_a != print_n:
			differences.append("the game log")
		for field in VERDICT_FIELDS:
			var value_a: Variant = a.get(field)
			var value_n: Variant = n.get(field)
			# Through a worker process every number is a JSON float, so
			# the fields are compared as what they are, not as typed.
			var same: bool = int(value_a) == int(value_n) if field == "turns" \
				else bool(value_a) == bool(value_n)
			if not same:
				differences.append("%s %s vs %s" % [field, str(value_a), str(value_n)])
		if differences.is_empty():
			continue
		verdict.differing += 1
		if verdict.first == "":
			var seed_note := "" if i >= seeds.size() else " (seed %d)" % int(seeds[i])
			verdict.first = "game %d%s: %s" % [i, seed_note, ", ".join(differences)]
	verdict.pass = verdict.differing == 0
	return verdict


## The row label of an arm in the report and in sweep.csv — the null
## says which value it is, because "null" alone leaves the reader to look
## it up.
static func arm_label(arm: Dictionary) -> String:
	return "null (%s)" % arm.value if arm.is_null else String(arm.value)


## `+1.5 +-9.6`: a candidate's win rate less the null's, in points, with
## the half-width the two Wilson intervals give the difference (their
## half-widths in quadrature — the arms are independent games). A delta
## that clears its own half-width is the only kind the sweep may call
## found, and the reading block counts those.
static func delta_of(candidate: Dictionary, baseline: Dictionary) -> Dictionary:
	var c: Dictionary = candidate.winrate
	var b: Dictionary = baseline.winrate
	var half_c := (float(c.high) - float(c.low)) / 2.0
	var half_b := (float(b.high) - float(b.low)) / 2.0
	var delta := (float(c.mid) - float(b.mid)) * 100.0
	var margin := sqrt(half_c * half_c + half_b * half_b) * 100.0
	return {"points": delta, "margin": margin, "clear": absf(delta) > margin}


## The three pairs, one work list, one report. [param decks] and
## [param pairs] are the plain run's own, loaded by `_main`, as are the
## two [param controls]; the control pair is appended here, so the work list, the fan-out and
## the aggregation are the plain run's code paths and not a second set.
func _run_sweep(opts: Dictionary, decks: Array[DeckList], pairs: Array,
		controls: Array[DeckList], out_dir: String, jobs: int, unit: String) -> int:
	var sweep: Dictionary = opts.sweep
	var control_a: DeckList = controls[0]
	var control_b: DeckList = controls[1]
	var control_pair := pairs.size()
	decks.append(control_a)
	decks.append(control_b)
	pairs.append([decks.size() - 2, decks.size() - 1])
	var arms := sweep_arms(sweep.knob, sweep.values, opts.sweep_null,
		opts.profile_a, opts.profile_b)
	_duel_opts["fingerprint"] = true

	# ---- the plan, on stdout like a plain run's ----
	var pair_names := PackedStringArray()
	for pair_index in control_pair:
		pair_names.append("%s vs %s" % [decks[pairs[pair_index][0]].deck_name,
			decks[pairs[pair_index][1]].deck_name])
	if bool(opts.dry_run):
		var arm_rows: Array = []
		for arm in arms:
			arm_rows.append({"label": arm_label(arm),
				"profile_a": arm.profile_a, "profile_b": arm.profile_b})
		var total: int = arms.size() * pairs.size() * int(opts.games)
		var sweep_plan := {
			"tool": "deck_lab", "mode": "sweep",
			"knob": sweep.knob, "values": Array(sweep.values), "null": opts.sweep_null,
			"arms": arm_rows, "pairs": Array(pair_names),
			"control": "%s vs %s" % [control_a.deck_name, control_b.deck_name],
			"decks": decks.map(_deck_plan_row),
			"matchups": pairs.size(), "games_per_matchup": int(opts.games),
			"unit": unit, "total": total,
			"seed": int(opts.seed), "jobs": jobs, "procs": _process_count(opts, total),
			"profile_a": opts.profile_a, "profile_b": opts.profile_b,
			"packs": _packs_in_force, "packs_on": packs_on(),
			"rated": false, "format": opts.format,
			"rules": opts.rules, "out": out_dir,
			"estimate": LabConsole.estimate(total, _process_count(opts, total)),
		}
		if bool(opts.get("cards", false)):
			sweep_plan["cards"] = true
		return _plan(sweep_plan)
	print("Deck Lab (sweep): %s = %s   null: %s   pilots: %s vs %s" % [
		sweep.knob, ", ".join(sweep.values), opts.sweep_null,
		opts.profile_a, opts.profile_b])
	print("pair%s: %s   control: %s vs %s" % ["" if pair_names.size() == 1 else "s",
		", ".join(pair_names), control_a.deck_name, control_b.deck_name])
	print("total: %s %s — %d arms x %d pairs x %d %s, seed %d, %d thread(s)   out: %s" % [
		LabConsole.commas(arms.size() * pairs.size() * opts.games), unit,
		arms.size(), pairs.size(), opts.games, unit, opts.seed, jobs, out_dir])
	var settings_line := _settings_line(opts)
	if settings_line != "":
		print(settings_line)

	# ---- work list: every arm on every pair, over ONE seed set ----
	# A test pair's seeds are the plain run's (`seed + pair * games +
	# game`), so a matchup here replays the same games a `--deck-a/-b`
	# run of it plays. The control pair takes the FIRST pair's seeds
	# rather than the next slot's, so that in duel mode — the way every
	# measurement so far was run — the whole sweep is one seed set, and
	# "seed 11" in the report means seed 11 on every arm of every pair.
	for arm_index in arms.size():
		var arm: Dictionary = arms[arm_index]
		for pair_index in pairs.size():
			var seed_pair := 0 if pair_index == control_pair else pair_index
			var row: DeckList = decks[pairs[pair_index][0]]
			var col: DeckList = decks[pairs[pair_index][1]]
			for game_index in opts.games:
				_tasks.append({
					"arm": arm_index,
					"pair": pair_index,
					"game": game_index,
					"seed": opts.seed + seed_pair * opts.games + game_index,
					"a_on_play": game_index % 2 == 0,
					"deck_a": row.cards, "deck_b": col.cards,
					"sb_a": row.sideboard, "sb_b": col.sideboard,
					"dealt": "",
					"profile_a": arm.profile_a, "profile_b": arm.profile_b,
					"name_a": row.deck_name, "name_b": col.deck_name,
				})
	_results.resize(_tasks.size())
	var elapsed := _play_tasks(opts, jobs, unit)
	if elapsed < 0.0:
		_run_json(out_dir, 1, {"mode": "sweep", "seed": int(opts.seed),
			"elapsed_seconds": null, "files": [], "next": null})
		return 1

	# ---- aggregate: records and stats per [arm][pair] ----
	var records: Array = []
	var stats: Array = []
	for arm_index in arms.size():
		records.append([])
		stats.append([])
		for pair_index in pairs.size():
			records[arm_index].append([])
	for i in _tasks.size():
		records[_tasks[i].arm][_tasks[i].pair].append(_results[i])
	var every_stats: Array = []
	for arm_index in arms.size():
		for pair_index in pairs.size():
			var summary := SimStats.summarize(records[arm_index][pair_index])
			stats[arm_index].append(summary)
			every_stats.append(summary)
	# ---- the verdict, per candidate arm, on the control pair ----
	var seeds: Array = []
	for game_index in opts.games:
		seeds.append(opts.seed + game_index)
	var verdicts: Array = [{}]
	var control_pass := true
	for arm_index in range(1, arms.size()):
		var verdict := control_verdict(records[arm_index][control_pair],
			records[0][control_pair], seeds)
		verdicts.append(verdict)
		control_pass = control_pass and bool(verdict.pass)

	# ---- report ----
	var report := _sweep_report(opts, sweep, arms, decks, pairs, control_pair,
		stats, verdicts, elapsed, unit)
	if _cards_on:
		report.append("")
		report.append("the cards (--cards): %s holds each arm's table for both decks of every pair; games.csv holds each game's six cells."
			% CardCensus.CSV_FILE)
	report.append_array(_search_report())
	report.append_array(_errors_report(unit))
	report.append_array(_sources_report())
	var report_text := "\n".join(report)
	print("\n" + report_text)
	_stall_warning(every_stats, opts, unit)

	# ---- files ----
	var wrote_all := true
	wrote_all = _write(out_dir + "/report.txt", report_text + "\n") and wrote_all
	var csv := PackedStringArray()
	csv.append("pair,deck_a,deck_b,value,arm,games,a_wins,b_wins,stalled,winrate,ci_low,ci_high,delta,delta_margin,verdict")
	var json_matchups: Array = []
	var json_control := {}
	for pair_index in pairs.size():
		var is_control := pair_index == control_pair
		var row_name := decks[pairs[pair_index][0]].deck_name
		var col_name := decks[pairs[pair_index][1]].deck_name
		var json_arms: Array = []
		for arm_index in arms.size():
			var arm: Dictionary = arms[arm_index]
			var summary: Dictionary = stats[arm_index][pair_index]
			var delta := {} if arm.is_null else delta_of(summary, stats[0][pair_index])
			var verdict: Dictionary = verdicts[arm_index] if is_control else {}
			csv.append("%s,%s,%s,%s,%s,%d,%d,%d,%d,%.4f,%.4f,%.4f,%s,%s,%s" % [
				"control" if is_control else "test",
				csv_cell(row_name), csv_cell(col_name),
				arm.value, "null" if arm.is_null else "candidate",
				summary.games, summary.a_wins, summary.b_wins, summary.stalled,
				summary.winrate.mid, summary.winrate.low, summary.winrate.high,
				"" if delta.is_empty() else "%+.4f" % (float(delta.points) / 100.0),
				"" if delta.is_empty() else "%.4f" % (float(delta.margin) / 100.0),
				"" if verdict.is_empty() else ("PASS" if verdict.pass else "FAIL")])
			var json_stats := summary.duplicate()
			json_stats.erase("turns")
			json_stats["value"] = arm.value
			json_stats["null"] = arm.is_null
			json_stats["profile_a"] = arm.profile_a
			json_stats["profile_b"] = arm.profile_b
			if not delta.is_empty():
				json_stats["delta"] = delta
			if not verdict.is_empty():
				json_stats["verdict"] = verdict
			json_arms.append(json_stats)
		var matchup := {"deck_a": row_name, "deck_b": col_name, "arms": json_arms}
		if is_control:
			json_control = matchup
		else:
			json_matchups.append(matchup)
	var sweep_json := {
		"mode": "sweep", "knob": sweep.knob, "values": Array(sweep.values),
		"null": opts.sweep_null,
		"games_per_arm": opts.games, "seed": opts.seed,
		"profile_a": opts.profile_a, "profile_b": opts.profile_b,
		"lives": opts.lives, "ante": opts.ante, "mulligan": opts.mulligan,
		"rules": opts.rules, "rule_overrides": opts.rule_overrides,
		"format": opts.format, "best_of": opts.best_of, "sideboard": opts.sideboard,
		"packs": _packs_in_force,
		"elapsed_seconds": elapsed,
		"matchups": json_matchups, "control": json_control,
		"control_pass": control_pass,
	}
	var sweep_records := _records_json(opts)
	if not sweep_records.is_empty():
		sweep_json["records"] = sweep_records
	if _duel_opts.has("export_dir"):
		wrote_all = _exports_written(out_dir) and wrote_all
	wrote_all = _write(out_dir + "/sweep.json",
		JSON.stringify(sweep_json, "  ") + "\n") and wrote_all
	wrote_all = _write(out_dir + "/sweep.csv", "\n".join(csv) + "\n") and wrote_all
	# THE ARTEFACTS THE VERDICT WAS REACHED FROM, one row per game of
	# every arm and pair, so the verdict is checkable from outside: the
	# control's rows for a value and for the null, sorted, must be the
	# same file but for the value column.
	var games := PackedStringArray()
	games.append("pair,deck_a,deck_b,value,arm,game,seed,a_on_play,a_won,turns,stalled,drawn,fingerprint"
		+ (CardCensus.GAME_COLUMNS if _cards_on else ""))
	for i in _tasks.size():
		var task: Dictionary = _tasks[i]
		var arm: Dictionary = arms[task.arm]
		var record: Dictionary = _results[i]
		games.append("%s,%s,%s,%s,%s,%d,%d,%s,%s,%d,%s,%s,%s" % [
			"control" if int(task.pair) == control_pair else "test",
			csv_cell(decks[pairs[task.pair][0]].deck_name),
			csv_cell(decks[pairs[task.pair][1]].deck_name),
			arm.value, "null" if arm.is_null else "candidate",
			task.game, task.seed, task.a_on_play, record.a_won, int(record.turns),
			record.stalled, record.get("drawn", false),
			record.get("fingerprint", "")] + _card_cells_of(record))
	wrote_all = _write(out_dir + "/games.csv", "\n".join(games) + "\n") and wrote_all
	var written := PackedStringArray(["report.txt", "sweep.json", "sweep.csv", "games.csv"])
	if _cards_on:
		var card_lines := PackedStringArray(["pair,value,arm," + CardCensus.CSV_COLUMNS])
		for pair_index in pairs.size():
			for arm_index in arms.size():
				var lead := "%s,%s,%s," % ["control" if pair_index == control_pair else "test",
					arms[arm_index].value, "null" if arms[arm_index].is_null else "candidate"]
				for side in 2:
					var deck: DeckList = decks[pairs[pair_index][side]]
					card_lines.append_array(CardCensus.csv_lines(
						CardCensus.rows(_cards_table(_cards_key_of(arm_index, pair_index, side)), deck.cards),
						lead, deck.deck_name, decks[pairs[pair_index][1 - side]].deck_name))
		wrote_all = _write(out_dir + "/" + CardCensus.CSV_FILE, "\n".join(card_lines) + "\n") and wrote_all
		written.append(CardCensus.CSV_FILE)
	if int(sweep_records.get("written", 0)) > 0:
		written.append(RECORDS_DIR + "/")
	var run := {"mode": "sweep", "seed": int(opts.seed), "elapsed_seconds": elapsed,
		"control_pass": control_pass, "files": Array(written),
		"next": _sweep_next_step(opts, out_dir, control_pass, arms, pairs,
			control_pair, stats)}
	_note_search(run)
	if not wrote_all:
		printerr("deck_lab: not every file of %s was written (see above); the run is not a result" % out_dir)
		_run_json(out_dir, 1, run)
		return 1
	if not control_pass:
		printerr("deck_lab: the control pair did not replay its null game for game (see the report); exit %d"
			% EXIT_CONTROL_MOVED)
		_run_json(out_dir, EXIT_CONTROL_MOVED, run)
		return EXIT_CONTROL_MOVED
	if not _run_json(out_dir, 0, run):
		return 1
	written.append(RUN_JSON)
	print("\nwrote %s/{%s}" % [out_dir, ", ".join(written)])
	return 0


## A sweep's next line: nothing when the control moved (a rerun of the
## same line moves it again — that is a tree to fix, not a run to
## repeat), the same sweep at four times the games when a candidate's
## delta on a test pair is still inside its margin, null when every
## delta is clear.
func _sweep_next_step(opts: Dictionary, out_dir: String, control_pass: bool,
		arms: Array, pairs: Array, control_pair: int, stats: Array) -> Variant:
	if not control_pass:
		return null
	var unclear := 0
	for arm_index in range(1, arms.size()):
		for pair_index in pairs.size():
			if pair_index == control_pair:
				continue
			if not bool(delta_of(stats[arm_index][pair_index], stats[0][pair_index]).clear):
				unclear += 1
	if unclear == 0:
		return null
	var again := argv_without(_argv, ["--games", "--out"], ["--dry-run"])
	again.append_array(["--games", str(int(opts.games) * 4), "--out", out_dir + "_more"])
	return {"why": "%d candidate delta(s) still inside the margin at %d games: four times the games"
		% [unclear, int(opts.games)], "argv": again}


## The sweep's report.txt — and, byte for byte, its stdout. One table per
## test pair (the null row first, then a row per value with its delta),
## one for the control with the verdict per value, the verdict in a
## sentence, and what a sample this size can see. ASCII throughout, like
## the plain report's reading block, so it pastes anywhere.
func _sweep_report(opts: Dictionary, sweep: Dictionary, arms: Array,
		decks: Array[DeckList], pairs: Array, control_pair: int,
		stats: Array, verdicts: Array, elapsed: float, unit: String) -> PackedStringArray:
	var out := PackedStringArray()
	var total: int = arms.size() * pairs.size() * opts.games
	out.append("Deck Lab sweep: %s = %s   null: %s   pilots: %s vs %s" % [
		sweep.knob, ", ".join(sweep.values), opts.sweep_null,
		opts.profile_a, opts.profile_b])
	out.append("%s/arm: %d   seed: %d   %d arms x %d pairs   %.1fs (%.0f %s/s)" % [
		unit, opts.games, opts.seed, arms.size(), pairs.size(), elapsed,
		total / maxf(elapsed, 0.001), unit])
	var settings_report := _settings_line(opts)
	if settings_report != "":
		out.append(settings_report)
	var clear := 0
	var deltas := 0
	for pair_index in control_pair:
		var row_name := decks[pairs[pair_index][0]].deck_name
		var col_name := decks[pairs[pair_index][1]].deck_name
		out.append("")
		out.append("%s vs %s: %s's win rate with %s at each value on seat A, %s on seat B"
			% [row_name, col_name, row_name, sweep.knob, opts.sweep_null])
		out.append("  %-14s %6s  %-28s %s" % ["value", unit, "win rate", "delta vs null"])
		for arm_index in arms.size():
			var arm: Dictionary = arms[arm_index]
			var summary: Dictionary = stats[arm_index][pair_index]
			var rate := "%s  CI [%s..%s]" % [SimStats.percent(summary.winrate.mid),
				SimStats.percent(summary.winrate.low).strip_edges(),
				SimStats.percent(summary.winrate.high).strip_edges()]
			var delta_text := "    --"
			if not arm.is_null:
				var delta := delta_of(summary, stats[0][pair_index])
				delta_text = "%+6.1f +-%.1f" % [delta.points, delta.margin]
				deltas += 1
				if delta.clear:
					clear += 1
			out.append("  %-14s %6d  %-28s %s" % [arm_label(arm), summary.games,
				rate, delta_text])
	# ---- the control ----
	var control_a := decks[pairs[control_pair][0]].deck_name
	var control_b := decks[pairs[control_pair][1]].deck_name
	out.append("")
	out.append("control %s vs %s: the knob cannot fire here, so every arm must replay the null game for game"
		% [control_a, control_b])
	out.append("  %-14s %6s  %-10s %s" % ["value", unit, "record", "verdict"])
	var failed := PackedStringArray()
	for arm_index in arms.size():
		var arm: Dictionary = arms[arm_index]
		var summary: Dictionary = stats[arm_index][control_pair]
		var record := "%d-%d" % [summary.a_wins, summary.b_wins]
		if int(summary.stalled) > 0:
			record += " (%d stalled)" % summary.stalled
		var verdict_text := "the baseline"
		if not arm.is_null:
			var verdict: Dictionary = verdicts[arm_index]
			if verdict.pass:
				verdict_text = "PASS  byte-identical to the null, %d of %d %s" % [
					verdict.games, verdict.games, unit]
			else:
				verdict_text = "FAIL  %d of %d %s differ; first: %s" % [
					verdict.differing, verdict.games, unit, verdict.first]
				failed.append(String(arm.value))
		out.append("  %-14s %6d  %-10s %s" % [arm_label(arm), summary.games,
			record, verdict_text])
	out.append("")
	if failed.is_empty():
		out.append("control: PASS -- every arm replays the null game for game; the deltas above are the knob's own.")
	else:
		out.append("control: FAIL -- %s moved the control (exit %d). The knob fired on a pair it cannot fire on, or"
			% [", ".join(failed), EXIT_CONTROL_MOVED])
		out.append("  something else in the run is not seeded; the deltas above are not a measurement until that is found.")
	# ---- what this many games can see, on a DELTA ----
	# The plain report's reading block speaks of one win rate; a sweep is
	# read for the difference between two, whose interval is wider by
	# root two (two independent arms of the same size).
	var margin := SimStats.margin_at(opts.games)
	var delta_margin := margin * sqrt(2.0)
	out.append("")
	out.append("reading these numbers:")
	out.append("  %s %s per arm: the 95%% interval is +-%.1f points on a win rate and +-%.1f on a"
		% [LabConsole.commas(opts.games), unit, margin * 100.0, delta_margin * 100.0])
	out.append("  delta between two arms, so no delta smaller than %.1f points is visible at this size."
		% (delta_margin * 100.0))
	out.append("  deltas clear of zero: %d of %d." % [clear, deltas])
	if clear < deltas:
		out.append("  a +-3.0 point interval on a delta needs %s %s per arm; +-1.0 needs %s."
			% [LabConsole.commas(SimStats.games_for_margin(0.03 / sqrt(2.0))), unit,
				LabConsole.commas(SimStats.games_for_margin(0.01 / sqrt(2.0)))])
	return out


# ============================================================ THE TERMINAL ==
#
# THE RULE, AND IT IS THE ONE THIS SECTION EXISTS TO KEEP: stdout is the
# INSTRUMENT — the report, and byte for byte the text that lands in
# report.txt. stderr is the HUMAN — banner, progress, warnings, hints —
# and it is decorated only when stderr is a terminal, which
# `DeckLab/deck_lab.sh` finds out (`[ -t 2 ]`) and passes in
# DECK_LAB_TTY. So a run redirected into a log a script parses
# (`... > run.log 2>&1`) carries no artwork, no bar and no escape codes,
# without anyone having to remember a flag. See [LabConsole].
#
# `--progress auto|bar|log|off` (2026-09-11) says which SHAPE the
# progress takes rather than whether it survives — the bar that redraws
# itself, or the heartbeat lines that accumulate — and `auto`, the
# default, is the rule above. Nothing it can be set to moves a byte onto
# stdout. See [constant PROGRESS_MODES] for the four answers and why
# there are four of them rather than a third flag beside `--quiet` and
# `--no-banner`.

## How often the main thread looks at the counter while the pool works.
const PROGRESS_TICK_MS := 250
## A run shorter than this never says anything: a 20-game smoke should
## print its report and nothing else.
const PROGRESS_QUIET_SECONDS := 2.0
## The heartbeat between log lines — a log file wants to show that a long
## run is alive, not to be filled with bars.
const PROGRESS_LOG_SECONDS := 60.0


## WHERE THE PROGRESS GOES — the four answers `--progress` takes.
##
## ONE FLAG WITH FOUR VALUES, NOT A THIRD SWITCH (2026-09-11). `--quiet`
## and `--no-banner` already overlap (`--quiet` implies `--no-banner`),
## and a `--force-progress` beside them would have been a third thing
## that half-means both. What was actually missing was a way to say which
## SHAPE the progress takes rather than whether some of it survives, so
## the two existing flags keep their meanings — `--no-banner` drops the
## artwork and leaves the progress alone, `--quiet` is the pair of them —
## and this one names the shape:
##   auto  what the Lab has always done: the bar when stderr is a
##         terminal, one heartbeat line a minute when it is not.
##   bar   the redrawing bar even when stderr is not a terminal. For the
##         caller that HAS a terminal the shell could not see: Godot run
##         directly rather than through deck_lab.sh, a CI runner that
##         renders ANSI, a pty wrapper.
##   log   the heartbeat lines even when stderr IS a terminal. The bar
##         erases itself, so a four-hour sweep watched on a terminal
##         leaves nothing behind; these lines accumulate, and the
##         scrollback (or `2>&1 | tee`) is then the record of the run.
##   off   no progress, banner untouched — which `--quiet` could not say,
##         because it takes the banner with it.
const PROGRESS_MODES := ["auto", "bar", "log", "off", "json"]
const PROGRESS_AUTO := "auto"
const PROGRESS_BAR := "bar"
const PROGRESS_LOG := "log"
const PROGRESS_OFF := "off"
## The heartbeat for a PROGRAM (2026-10-03): one JSON object a line on
## stderr, [method progress_json], every [constant PROGRESS_JSON_SECONDS]
## and once more as the games end — what the MCP server reads to send
## `notifications/progress`. stdout stays the report.
const PROGRESS_JSON := "json"
const PROGRESS_JSON_SECONDS := 1.0


## WHICH OF THE THREE CHROME FLAGS WINS, in one place so that the answer
## can be tested rather than read. `--quiet` still means "errors only" —
## it says so by setting this mode — and an explicit `--progress` beats
## the `off` that `--quiet` implies, so `--quiet --progress log` is a run
## with no artwork, no report chatter and a trail in the log it writes.
static func progress_mode(opts: Dictionary) -> String:
	var asked := String(opts.get("progress", ""))
	if asked != "":
		return asked
	return PROGRESS_OFF if bool(opts.get("quiet", false)) else PROGRESS_AUTO


## The banner, once, on stderr. Off for `--quiet` / `--no-banner` /
## DECK_LAB_NO_BANNER=1, and off by itself when stderr is not a terminal.
func _banner() -> void:
	if _quiet or not _banner_wanted or not LabConsole.is_terminal():
		return
	printerr(LabConsole.banner(LabConsole.use_colour()))
	printerr("")


## WHAT TO TYPE INSTEAD, after a refusal. A message that only says what
## was wrong leaves the reader to go and find the manual; two copyable
## command lines are usually the whole fix. Printed after the error, so
## the error is still the first line.
func _usage_hint(no_arguments: bool) -> void:
	if no_arguments:
		printerr("")
		printerr("The Deck Lab plays AI-vs-AI duels headless and reports honest win rates.")
	printerr("")
	printerr("  DeckLab/deck_lab.sh --deck-a decks/big_green.deck \\")
	printerr("                      --deck-b decks/blue_skies.deck --games 200")
	printerr("  DeckLab/deck_lab.sh --matrix decks/ --games 200")
	printerr("  DeckLab/deck_lab.sh --help      # every switch, with examples")


## Wait for the pool, saying how far along it is. Polling rather than one
## blocking call is the whole difference between "this is working" and
## "this might be hung" on a run that takes an hour; the pool's own
## threads do the games either way, and the group is still freed by
## `wait_for_group_task_completion`.
func _watch(group: int, total: int, unit: String, started_at: int) -> void:
	while not WorkerThreadPool.is_group_task_completed(group):
		OS.delay_msec(PROGRESS_TICK_MS)
		_progress(_done_so_far(), total,
			(Time.get_ticks_msec() - started_at) / 1000.0, unit, false)
	WorkerThreadPool.wait_for_group_task_completion(group)
	_progress(total, total, (Time.get_ticks_msec() - started_at) / 1000.0,
		unit, true)


func _done_so_far() -> int:
	_progress_lock.lock()
	var done := _games_done
	_progress_lock.unlock()
	return done


## Whether this run draws the bar rather than the heartbeat lines. `auto`
## asks the terminal; `bar` and `log` have already answered.
func _drawing_bar() -> bool:
	if _progress_mode == PROGRESS_BAR:
		return true
	if _progress_mode == PROGRESS_LOG or _progress_mode == PROGRESS_JSON:
		return false
	return LabConsole.is_terminal()


## One progress update. As a bar it rewrites its own line (and is erased
## when the run finishes, so the report starts on a clean screen); as a
## log it is a heartbeat once a minute, and those lines stay.
##
## EVERY TICK IS OBSERVED, whatever is drawn from it: the estimate is
## measured over the last thirty seconds of completions (see [LabEta]),
## so it wants the 250 ms ticks even in a mode that prints once a minute.
func _progress(done: int, total: int, elapsed: float, unit: String,
		finished: bool) -> void:
	if _progress_mode == PROGRESS_OFF:
		return
	if _progress_mode == PROGRESS_JSON:
		if finished or elapsed - _last_logged >= PROGRESS_JSON_SECONDS:
			_last_logged = elapsed
			printerr(progress_json(done, total, elapsed, unit))
		return
	_eta.observe(elapsed, done)
	if finished:
		if _progress_open:
			printerr(LabConsole.LINE_UP)
			_progress_open = false
		elif not _drawing_bar() and _last_logged > 0.0:
			# A TRAIL THAT ENDS AT 87% IS NOT A RECORD OF THE RUN. If this
			# one has been logging, it says so when it finishes — but only
			# then, so a short run still prints nothing at all.
			_log_progress(total, total, elapsed, unit)
		return
	if elapsed < PROGRESS_QUIET_SECONDS:
		return
	if _drawing_bar():
		# One column short of the width: a line that WRAPS cannot be
		# redrawn, because the cursor can only be sent up one row.
		var line := LabConsole.progress_line(done, total, elapsed, unit,
			LabConsole.width() - 1, _eta.rate())
		printerr((LabConsole.LINE_UP if _progress_open else "")
			+ LabConsole.paint(line, LabConsole.DIM, LabConsole.use_colour()))
		_progress_open = true
		return
	if elapsed - _last_logged < PROGRESS_LOG_SECONDS:
		return
	_log_progress(done, total, elapsed, unit)


## One heartbeat line, prefixed like every other thing the Lab says on
## stderr. Drawn to a fixed 78 columns and stripped: these lines are read
## in a log file, which has no width.
##
## THE CLOSING LINE QUOTES THE RUN'S AVERAGE, not the last thirty
## seconds. While a run is going, the rate is there to be divided into
## the work left, so it has to be the recent one; when it is over there
## is nothing left to predict and the honest number is the one the report
## prints — the whole run over the whole clock.
## One `--progress json` line: {"progress": {done, total, unit, elapsed}}
## — elapsed in seconds to a tenth.
static func progress_json(done: int, total: int, elapsed: float, unit: String) -> String:
	return JSON.stringify({"progress": {"done": done, "total": total, "unit": unit,
		"elapsed": snappedf(elapsed, 0.1)}})


func _log_progress(done: int, total: int, elapsed: float,
		unit: String) -> void:
	_last_logged = elapsed
	printerr("deck_lab: %s" % LabConsole.progress_line(done, total, elapsed,
		unit, 78, _eta.rate() if done < total else -1.0).strip_edges())


## The decks by name, capped so a 48-deck group does not fill the screen.
func _deck_summary(decks: Array[DeckList]) -> String:
	var names := _deck_names(decks)
	if names.size() <= 6:
		return ", ".join(names)
	var head := PackedStringArray()
	for i in 5:
		head.append(names[i])
	return "%s, ... (%d more)" % [", ".join(head), names.size() - 5]


## WHAT THE RUN IS ENTITLED TO CLAIM — the standings (matrix) or deck A's
## record across the whole gauntlet, and then, for every mode, the
## sentence that says how much of the headline percentage is real.
##
## THE LESSON THIS BLOCK EXISTS FOR: a win rate over a couple of hundred
## games is read as a fact, and "44.0%" has three times been taken for
## "this change made the deck worse" when 50% sat inside the interval all
## along. The interval was already printed; nobody compared it to 0.5 by
## eye. So the report now does that comparison itself, in words, and says
## what a sample this size can and cannot see.
func _reading_block(mode: String, opts: Dictionary, decks: Array[DeckList],
		pairs: Array, per_pair_stats: Array, unit: String) -> PackedStringArray:
	var out := PackedStringArray()
	if mode == "matrix":
		var names: Array = []
		for deck in decks:
			names.append(deck.deck_name)
		out.append("")
		out.append("standings: win rate across the whole matrix, best first")
		for row in SimStats.standings(names, pairs, per_pair_stats):
			var wr: Dictionary = row["winrate"]
			out.append("  %-24s %s  CI [%s..%s]  (%d-%d)" % [
				row["name"], SimStats.percent(wr.mid),
				SimStats.percent(wr.low).strip_edges(),
				SimStats.percent(wr.high).strip_edges(),
				row["wins"], row["losses"]])
	elif pairs.size() > 1:
		# THE GAUNTLET'S OWN NUMBER. Five per-opponent rows do not add up
		# to "how did the deck do" in anybody's head, and the aggregate
		# is the question the mode was run to answer — with its own
		# interval, which is tighter than any single row's.
		var wins := 0
		var losses := 0
		for stats in per_pair_stats:
			wins += int(stats["a_wins"])
			losses += int(stats["b_wins"])
		var overall := SimStats.wilson_interval(wins, wins + losses)
		out.append("")
		# Padded exactly as the matchup rows above are, so the aggregate
		# lines up under the column it aggregates.
		out.append("%-24s vs %-24s %s  CI [%s..%s]  (%d-%d)" % [
			decks[0].deck_name, "the gauntlet", SimStats.percent(overall.mid),
			SimStats.percent(overall.low).strip_edges(),
			SimStats.percent(overall.high).strip_edges(), wins, losses])
	var decided := 0
	for stats in per_pair_stats:
		if SimStats.is_decided(stats["winrate"]):
			decided += 1
	var margin := SimStats.margin_at(opts.games)
	var matchups := pairs.size()
	out.append("")
	out.append("reading these numbers:")
	out.append("  %s %s per matchup: the 95%% interval is +-%.1f points at an even"
		% [LabConsole.commas(opts.games), unit, margin * 100.0])
	out.append("  win rate, so no edge smaller than %.0f/%.0f is visible at this size."
		% [50.0 + margin * 100.0, 50.0 - margin * 100.0])
	out.append("  decided: %d of %d matchup%s (interval clear of 50%%); %d still even."
		% [decided, matchups, "" if matchups == 1 else "s", matchups - decided])
	if decided < matchups:
		out.append("  a +-3.0 point interval needs %s %s per matchup; +-1.0 needs %s."
			% [LabConsole.commas(SimStats.games_for_margin(0.03)), unit,
				LabConsole.commas(SimStats.games_for_margin(0.01))])
	return out


## THE TOURNAMENT'S TABLES (2026-09-26), computed once and read by the
## report, the CSV, top.txt, the chart and results.json. The field is the
## first [param contestants] entries of [param decks]; every field deck's
## record is the sum of its records against every gauntlet deck, and
## every gauntlet deck's record is the same games seen from its side.
## Rows are sorted best first: win rate, then wins, then name — the
## matrix standings' own order, so two runs of a tie read the same.
func _tournament_tables(decks: Array[DeckList], contestants: int,
		field_paths: Array[String], pairs: Array, per_pair_records: Array,
		per_pair_stats: Array, top: int) -> Dictionary:
	# The pairs each side played, in pair order, from one pass over the
	# pair list rather than one per deck (a thousand decks against
	# forty-three is 43,000 pairs; see the aggregate in `_main`).
	var pairs_of_row: Array = []
	pairs_of_row.resize(contestants)
	for i in contestants:
		pairs_of_row[i] = []
	var pairs_of_col := {}
	for pair_index in pairs.size():
		(pairs_of_row[int(pairs[pair_index][0])] as Array).append(pair_index)
		var col: int = pairs[pair_index][1]
		if not pairs_of_col.has(col):
			pairs_of_col[col] = []
		(pairs_of_col[col] as Array).append(pair_index)
	var standings: Array = []
	for i in contestants:
		var records: Array = []
		var opponents: Array = []
		for pair_index in pairs_of_row[i]:
			records.append_array(per_pair_records[pair_index])
			opponents.append({"name": decks[pairs[pair_index][1]].deck_name,
				"stats": per_pair_stats[pair_index]})
		standings.append({"name": decks[i].deck_name, "file": field_paths[i],
			"stats": SimStats.summarize(records), "opponents": opponents})
	var gauntlet: Array = []
	for j in range(contestants, decks.size()):
		var records: Array = []
		for pair_index in pairs_of_col.get(j, []):
			for record in per_pair_records[pair_index]:
				records.append(flipped_record(record))
		# A gauntlet deck that is also the whole field played nobody:
		# no row, rather than a 50% row over no games (2026-09-26).
		if records.is_empty():
			continue
		gauntlet.append({"name": decks[j].deck_name,
			"stats": SimStats.summarize(records)})
	# A FIELD DECK THAT PLAYED NOBODY RANKS LAST (2026-10-03): a field
	# deck whose only gauntlet deck was its own file has no games, and
	# SimStats reads no games as 50% — which ranked it above every deck
	# that lost more than it won and sent it into top.txt's next round.
	# It keeps its row (standings.csv says it played 0) but is never
	# one of the best.
	standings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_played := int(a.stats.games) > 0
		var b_played := int(b.stats.games) > 0
		if a_played != b_played:
			return a_played
		return best_first(a, b))
	gauntlet.sort_custom(best_first)
	var played := 0
	for rank in standings.size():
		standings[rank]["rank"] = rank + 1
		if int(standings[rank].stats.games) > 0:
			played += 1
	for rank in gauntlet.size():
		gauntlet[rank]["rank"] = rank + 1
	var shown := mini(top, played)
	# standings.csv: every field deck, ranked — the table the report
	# only shows the head of.
	var csv := PackedStringArray()
	csv.append("rank,deck,file,games,wins,losses,stalled,winrate,ci_low,ci_high,avg_turns,median_turns")
	for row in standings:
		var st: Dictionary = row.stats
		csv.append("%d,%s,%s,%d,%d,%d,%d,%.4f,%.4f,%.4f,%.2f,%d" % [
			row.rank, csv_cell(row.name), csv_cell(row.file), st.games,
			st.a_wins, st.b_wins, st.stalled, st.winrate.mid, st.winrate.low,
			st.winrate.high, st.avg_turns, st.median_turns])
	# top.txt: the best N as a deck list `--field` reads back.
	var top_txt := PackedStringArray()
	top_txt.append("# Deck Lab tournament: the field's best %d of %d, best first."
		% [shown, standings.size()])
	top_txt.append("# One deck path per line; `--field %s` plays them in the next round." % "top.txt")
	for row in standings.slice(0, shown):
		top_txt.append("# %d. %s  %s  (%d-%d)" % [row.rank, row.name,
			SimStats.percent(row.stats.winrate.mid).strip_edges(),
			row.stats.a_wins, row.stats.b_wins])
		top_txt.append(String(row.file))
	var standings_json: Array = []
	for row in standings:
		standings_json.append(_standing_json(row, true))
	var gauntlet_json: Array = []
	for row in gauntlet:
		gauntlet_json.append(_standing_json(row, false))
	return {"standings": standings, "gauntlet": gauntlet, "shown": shown,
		"standings_csv": "\n".join(csv) + "\n",
		"top_txt": "\n".join(top_txt) + "\n",
		"standings_json": standings_json, "gauntlet_json": gauntlet_json}


## One standings row as plain data for results.json — the aggregate
## without its turn list, plus the rank and (for the field) the file.
static func _standing_json(row: Dictionary, with_file: bool) -> Dictionary:
	var st: Dictionary = row.stats
	var out := {"rank": row.rank, "deck": row.name, "games": st.games,
		"wins": st.a_wins, "losses": st.b_wins, "stalled": st.stalled,
		"winrate": st.winrate, "winrate_on_play": st.winrate_on_play,
		"winrate_on_draw": st.winrate_on_draw,
		"avg_turns": st.avg_turns, "median_turns": st.median_turns}
	if int(st.draws) > 0:
		out["draws"] = st.draws
	if with_file:
		out["file"] = row.file
	return out


## The same game from the other seat: a win for A is a loss for B, and
## A on the play is B on the draw. Stalls and draws stay what they are.
static func flipped_record(record: Dictionary) -> Dictionary:
	var out := record.duplicate()
	out["a_on_play"] = not bool(record.get("a_on_play", true))
	if bool(record.get("stalled", false)) or bool(record.get("drawn", false)):
		return out
	out["a_won"] = not bool(record.get("a_won", false))
	return out


## Best first: win rate, then wins (more games decided the same way), then
## the name — so a tie reads the same in every run.
static func best_first(a: Dictionary, b: Dictionary) -> bool:
	var wa: float = a.stats.winrate.mid
	var wb: float = b.stats.winrate.mid
	if wa != wb:
		return wa > wb
	if a.stats.a_wins != b.stats.a_wins:
		return a.stats.a_wins > b.stats.a_wins
	return String(a.name) < String(b.name)


## One standings line, the same shape in every table of the report; the
## name column is [param width] wide (see [method _name_width]).
static func _standing_line(row: Dictionary, width: int) -> String:
	var st: Dictionary = row.stats
	return "  %4d  %-*s %9s  %s  %-16s %9.1f" % [
		row.rank, width, _fit(row.name, width), "%d-%d" % [st.a_wins, st.b_wins],
		SimStats.percent(st.winrate.mid),
		"[%s..%s]" % [SimStats.percent(st.winrate.low).strip_edges(),
			SimStats.percent(st.winrate.high).strip_edges()], st.avg_turns]


## The table's header, over the same columns.
static func _standing_header(width: int) -> String:
	return "  %4s  %-*s %9s  %6s  %-16s %9s" % [
		"rank", width, "deck", "record", "win%", "95% interval", "avg turns"]


## How wide a table's name column is: the longest name it prints, within
## bounds — a field of mined decks keeps a narrow table, and the
## library's longest titles (71 characters) are cut to fit rather than
## pushing every other column off the right edge. standings.csv and
## matchups.csv hold every name whole.
const NAME_WIDTH_MIN := 24
const NAME_WIDTH_MAX := 42
static func _name_width(rows: Array) -> int:
	var longest := 0
	for row in rows:
		longest = maxi(longest, String(row.name).length())
	return clampi(longest, NAME_WIDTH_MIN, NAME_WIDTH_MAX)


## [param name] cut to [param width] characters, the cut marked.
static func _fit(name: String, width: int) -> String:
	if name.length() <= width:
		return name
	return name.substr(0, width - 2) + ".."


## The tournament's report (2026-09-26): the ranking of the field, the
## gauntlet ranked by how hard it was, the best decks' easiest and
## hardest opponents, and the reading — what a record over the whole
## gauntlet can see, which is much more than one matchup of the same
## games can, and what a single matchup at this size cannot.
func _tournament_block(opts: Dictionary, t: Dictionary, decks: Array[DeckList],
		contestants: int, pairs: Array, per_pair_stats: Array,
		unit: String) -> PackedStringArray:
	var out := PackedStringArray()
	var gauntlet_size := decks.size() - contestants
	var standings: Array = t.standings
	var shown: int = t.shown
	out.append("TOURNAMENT: %s field deck%s vs %s gauntlet deck%s — %s matchups x %s %s = %s %s"
		% [LabConsole.commas(contestants), "" if contestants == 1 else "s",
			LabConsole.commas(gauntlet_size), "" if gauntlet_size == 1 else "s",
			LabConsole.commas(pairs.size()), LabConsole.commas(opts.games), unit,
			LabConsole.commas(pairs.size() * opts.games), unit])
	out.append("")
	out.append("STANDINGS — each field deck's record over the whole gauntlet, best first")
	if shown < standings.size():
		out.append("  (the best %d of %s; every deck is in standings.csv, and top.txt names these %d)"
			% [shown, LabConsole.commas(standings.size()), shown])
	var width := _name_width(standings.slice(0, shown))
	out.append(_standing_header(width))
	for row in standings.slice(0, shown):
		out.append(_standing_line(row, width))
	out.append("")
	out.append("THE GAUNTLET — each opponent's record against the whole field, hardest first")
	width = _name_width(t.gauntlet)
	out.append(_standing_header(width))
	for row in t.gauntlet:
		out.append(_standing_line(row, width))
	# THE BEST DECKS' OPPONENTS: the three each did best against and the
	# three it did worst against, from the per-matchup figures that
	# matchups.csv holds in full. Only once a gauntlet is big enough for
	# "best" and "worst" to name different decks.
	if gauntlet_size >= OPPONENTS_NAMED * 2:
		out.append("")
		out.append("THE BEST %d, opponent by opponent (the whole grid is matchups.csv)" % shown)
		for row in standings.slice(0, shown):
			var opponents: Array = row.opponents
			opponents.sort_custom(best_first)
			out.append("  %d. %s" % [row.rank, row.name])
			out.append("     best against:  " + _opponent_list(opponents.slice(0, OPPONENTS_NAMED)))
			var hardest: Array = opponents.slice(opponents.size() - OPPONENTS_NAMED)
			hardest.reverse()
			out.append("     worst against: " + _opponent_list(hardest))
	# THE READING. Two sizes matter here and the report names both: the
	# record over the gauntlet, which is what the ranking is made of, and
	# the single matchup, which at ten games is a hint and not a result.
	# The games a field deck's record is over: the most any row played,
	# which is `gauntlet_size * games` less the mirror a field deck that
	# is also in the gauntlet did not play (2026-09-26).
	var per_deck: int = gauntlet_size * opts.games
	var opponents_of := {}
	for pair in pairs:
		opponents_of[pair[0]] = int(opponents_of.get(pair[0], 0)) + 1
	var most_opponents := 0
	for i in opponents_of:
		most_opponents = maxi(most_opponents, int(opponents_of[i]))
	if most_opponents > 0:
		per_deck = most_opponents * opts.games
	var deck_margin := SimStats.margin_at(per_deck)
	var pair_margin := SimStats.margin_at(opts.games)
	var decided := 0
	for row in standings:
		if SimStats.is_decided(row.stats.winrate):
			decided += 1
	var pairs_decided := 0
	for stats in per_pair_stats:
		if SimStats.is_decided(stats["winrate"]):
			pairs_decided += 1
	out.append("")
	out.append("reading these numbers:")
	out.append("  a field deck's record is %s %s (%s opponent%s x %s %s%s): its 95%% interval"
		% [LabConsole.commas(per_deck), unit, LabConsole.commas(gauntlet_size),
			"" if gauntlet_size == 1 else "s", LabConsole.commas(opts.games), unit,
			"" if per_deck == gauntlet_size * opts.games else ", less the mirror"])
	out.append("  is +-%.1f points at an even win rate, so no edge smaller than %.0f/%.0f is"
		% [deck_margin * 100.0, 50.0 + deck_margin * 100.0, 50.0 - deck_margin * 100.0])
	out.append("  visible in the standings. decided: %s of %s field deck%s (interval clear of"
		% [LabConsole.commas(decided), LabConsole.commas(standings.size()),
			"" if standings.size() == 1 else "s"])
	out.append("  50%%); %s still even." % LabConsole.commas(standings.size() - decided))
	out.append("  one matchup is %s %s, +-%.1f points: a per-opponent figure is a hint, not"
		% [LabConsole.commas(opts.games), unit, pair_margin * 100.0])
	out.append("  a result, until it is replayed with more. decided: %s of %s matchups."
		% [LabConsole.commas(pairs_decided), LabConsole.commas(pairs.size())])
	if decided < standings.size():
		var per_opponent := int(ceil(float(SimStats.games_for_margin(0.03)) / gauntlet_size))
		out.append("  a +-3.0 point interval on a field deck needs %s %s over its gauntlet"
			% [LabConsole.commas(SimStats.games_for_margin(0.03)), unit])
		out.append("  (--games %s against these %s); +-1.0 needs %s."
			% [LabConsole.commas(per_opponent), LabConsole.commas(gauntlet_size),
				LabConsole.commas(SimStats.games_for_margin(0.01))])
	out.append("")
	out.append("Elo: not written — a tournament measures the field and rates nothing")
	out.append("  (a deck earns its rating in a duel or gauntlet run without --no-elo).")
	return out


## How many opponents the "best against" and "worst against" lines name.
const OPPONENTS_NAMED := 3


## "Necropotence (9-1), Sligh (8-2), Stasis (8-2)" — a field deck's
## record against each of a few opponents, from its own side.
static func _opponent_list(rows: Array) -> String:
	var parts := PackedStringArray()
	for row in rows:
		var st: Dictionary = row.stats
		parts.append("%s (%d-%d)" % [row.name, st.a_wins, st.b_wins])
	return ", ".join(parts)


## A STALL IS A BUG, NOT A STATISTIC — the AI driver gave up on a game
## that never ended. The count has always been in the report; what was
## missing is that it is nobody's win rate, that it is reproducible, and
## that it should be reported rather than averaged over.
func _stall_warning(per_pair_stats: Array, opts: Dictionary,
		unit: String) -> void:
	var stalled := 0
	for stats in per_pair_stats:
		stalled += int(stats["stalled"])
	if stalled == 0:
		return
	printerr("")
	printerr("deck_lab: WARNING — %d %s stalled (the AI driver bailed out of them)."
		% [stalled, unit])
	printerr("  A stall is a bug in the engine or the AI, not a property of the decks;")
	printerr("  those games are excluded from every win rate above rather than given")
	printerr("  to either side. Please report it — `--seed %d` with these decks and"
		% int(opts.seed))
	printerr("  these settings reproduces it exactly.")
	# THE REPORT TO SEND (--bundle, 2026-12-18).
	if _bundling and String(opts.record) in ["stalls", "all"]:
		printerr("  OUT/records/ holds a report bundle of each (up to --record-max): send")
		printerr("  one with the report; `--replay-bundle PATH` plays it again.")
	else:
		printerr("  `--bundle` keeps a report bundle of each stalled game to send with it.")
