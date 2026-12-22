# Magic Public Notation — MPN 0.3 prototype

**A record of what happened, not a recipe for making it happen again.**

MPN is a proposed, implementation-independent, UTF-8 text notation for the
public history of a Magic game. It is not an official Magic standard. The
first ShandalarGodot implementation records public observations and selected
events, and includes a read-only viewer. It deliberately does **not** claim
complete rules coverage or deterministic game resumption.

Implementing MPN in another engine? See the standalone
[MPN 0.3 implementer's specification](mpn-specification.md) for the grammar,
field schemas, public-information boundary, reconstruction algorithms and
conformance checklist, with [importable examples](mpn-examples/). This page
remains the player guide and overview of the ShandalarGodot prototype.

## Using the prototype

At the end of a duel, choose **Export MPN** on the left of the
win/loss popup's bottom row and save the `.mpn` file. **OK** is on the right and
remains the main action. **Options → View past-played games** opens the
history viewer on your newest recording; **Open MPN…** there opens a file kept
elsewhere, and Escape (or B) closes the viewer back to Options. The viewer
lists your recordings on the left and shows the chosen game on the familiar
duel table on the right, with your installed skin and card art. Click a card
for its recorded rules text in the Showcase; **Info** shows the metadata. No
card pack, card-art download or simulation is required to read an archive.

The table shows recorded life, mana, public cards, tapped states, counters,
damage, the spell chain and recorded block/target arrows, and it looks like
the duel. A phased-out permanent stands on its controller's side as the duel
shows one, and poison counters are the duel's poison mark. What the 1997
game has no place for is said rather than drawn, for records made by other
programs: a player's other counters and an Aura on a player under the
player's name (rest the pointer on the life total), a command-zone card
among that seat's public cards (click the library). The table looks like
the duel: each hand is the duel's hand window ("Bob (4)"), with any card the
record shows in it face up beneath; the Situation Bar names the step or what
happened; the Showcase shows the card that acted. While it plays, a cast card
flies to the spell chain, a land to its place and a dying creature to its
graveyard, the card that acted glows, damage floats over what it hit and a
life total that changed flashes. During an attack the 1997 Combat window
shows the attackers and blockers (read-only), with the Combat Bar in place of
the Phase Bar. The duel's log opens with its Log button or the L key.
Choose **Watch duel** to watch the same table full screen. There are
previous/next-turn buttons, a seek bar and a speed box from .25× to 8× (the
− and + keys slow down and speed up; the game remembers the speed). **By
event**, on unless you turn it off, keeps a cast or combat damage on the
table longer than a tap. Left/Right step, Space plays/pauses, Home/End jump,
and **History** or Escape returns to Past Games at the same point.
Inspecting a pile pauses progress.

Choose **Move list** to read the game as a move list, as chess games are
read: each turn under its player, one action a line under its step (untap,
upkeep, draw, main 1, combat, attack, block, strike, damage, cmbt end,
main 2, end, cleanup), the steps where nothing happened left out, and a
table of every symbol it uses at the top — `⚔` attacks, `†` died, `✕`
exiled, `→` a target or the life left after damage, `[o24]` which of two
cards of one name, `#` the life that ended the game, and the rest. **Copy** puts its text on the clipboard,
**Save text…** writes it as a `.txt`; Escape or **Close** returns. The file
stays MPN: the move list is read from it, word for word as
[`mpn-move-list.md`](mpn-move-list.md) sets out.

This is a read-only reconstruction, **not a playable resumed duel**. Detailed
damage assignment, prevention shields, choices, effects and timing that were
not recorded are omitted. The Combat window shows only the recorded
attackers and blocks; it asks nothing. Artwork and printed
mana costs may come from your current local catalogue, but recorded public
state and rules text take precedence. Missing art/cards still have text.
Unknown information is not filled in from a later observation.

Local duels also keep their recordings under `user://records`. The optional
`records_folder` key in the `[options]` section of `settings.cfg` can point to
another folder. Each duel has its own file; games in a local best-of match
(and in a Gauntlet round) share a `Match` identifier and have separate `Game`
numbers.

**A whole match.** Past Games lists a match as one row ("Alice vs Bob ·
match 2–1") with its games beneath it. With the match row chosen, **Watch
match** plays the games one after another, with a card between them ("Game 1
to Alice · 1–0") and Game 1 2 3 buttons to jump between them, and **Export
match…** saves the whole match as one **match file**: an ordinary `.zip` named for the
day and the players (`2026-12-17-Alice vs Bob.zip`) that holds each game's
record unchanged (`game-1.mpn`, `game-2.mpn`, …) and `match.txt`, every
game's move list with the score at the top. Any zip tool opens it, and each
`.mpn` inside is an ordinary record. **Open MPN…** opens a match file too
(in the browser it is kept with your recordings as `import-….zip`). The game
checks every file inside before showing anything and refuses a match file
that holds anything unexpected: more than 16 files, a damaged game, or games
of two different matches. A match file is never removed to make room; Delete
and Delete all remove it. The [specification](mpn-specification.md#match-bundles)
describes the layout for other programs.
Test hands and automated test/lab runs do not create player archives.
A duel in which the Try out menu was used keeps none either: its recording is
closed and removed at the first use, and its result window offers no Export MPN.
The game keeps the newest 500 recordings, up to 64 MB: older ones are removed
when a new recording starts, whole, never cut short; a file you imported or
named yourself is never removed, and Past Games has **Delete** and **Delete all**.

Recordings are written as `MPN/0.3` (as `MPN/0.2` from 0.70.20 until then);
the game still opens the `MPN/0.2` and `MPN/0.1` records written before, with
their own meanings, and says which version a file is when it cannot open it.
`MPN/0.3` records say more than the older ones: each card is followed from
the stack into play and to its graveyard, each graveyard keeps its order,
and life gained, lost or paid is told with its cause, not only damage.

**Online/LAN:** either player can use Export MPN at the result screen, before
leaving the table. The host supplies the **same neutral record** to both
seats, in bounded chunks. It does not export either player's private view.
Save before closing the host or advancing away from the finished table. A
lost transfer can be retried after reconnecting. Both players need the same
version of the game, as for any LAN table. If the host's recording stops (a
full disk, a folder it cannot write), the host's duel bar says so, as a
local duel's does, and Export MPN is not offered for that duel. The host retains a local archive too. Tournament duels are
exported separately; cross-round tournament grouping is not implemented.

In the Web build, export uses the browser's download action; opening a file
reads it locally, without uploading it. Browser storage is not a backup:
save the downloaded file somewhere durable. The desktop file dialogs and
Web picker have separate paths; device testing remains necessary on mobile.

The older `duel_log.txt`, per-seat LAN journal and DeckLab diagnostic logs
remain unchanged. They can contain private information and must **not** be
renamed to `.mpn` or presented as neutral archives. Missing history cannot be
recovered from those logs reliably.

## The audience boundary

Public means what a neutral observer is entitled to know under the game
rules, not everything a spectator UI happens to display. Thus demo mode,
hotseat Show Hand, and the optional Unfair opponent do not open hidden hands
to this recorder.

Record public player names, life/counter/mana totals, hand/library counts,
public objects, declared targets, combat, damage, life changes and public
reveals.
Never record private hand contents, library order, unrevealed decklists or
sideboard swaps, shuffle seeds/RNG state, speculative search branches,
private choice candidates, connection credentials, machine paths, or
engine instance IDs. Names and comments supplied by people are public
metadata: review them before sharing if they contain personal information.

A private look by one player is **not** a public reveal. Face-down cards
have the label `Face-down card`, no printed identity, printing or rules text.
Face-down exile does not disclose the underlying card's type or stats. A
rule-revealed hand or top library card may be shown while that revelation
applies. A one-off reveal records names without inventing persistent hidden
identities. Previously revealed names remain in history; they are not
retroactively erased when the cards become hidden.

The recorder observes signals and reads allowlisted values only. It never
serializes an engine object, raw log line, agent, memory dictionary, or
seat-specific network projection. Archive identifiers use independent
entropy and do not consume or reveal the game's RNG.

## Text structure

One game per file. UTF-8, LF recommended; CRLF is accepted. Blank lines and
lines beginning with `#` are ignored. Metadata precedes every event:

```text
[Notation "MPN/0.3"]
[Visibility "public"]
[Coverage "public-observations"]
[Started "2026-10-21T18:30:00Z"]
[MatchStarted "2026-10-21T18:30:00Z"]
[Match "friendly-series-01"]
[Game 1]
[Player.P1 "Green Wizard"]
[Player.P2 "Red Wizard"]
[RulesProfile "Modern rules, mana burn on"]
[RulesOptions {"mana_burn":true,"pool_empties_on_attack":true}]
[CardPool ["2ed","arn","atq","leg","drk","4ed","past","phpr"]]
[Format "Unrestricted"]
[Comments ["A friendly game."]]

1 state {"turn":0,"step":"pregame","active":0,"players":[{"life":20,"hand":0,"library":60,"mana":{},"counters":{}},{"life":20,"hand":0,"library":60,"mana":{},"counters":{}}],"objects":[],"stack":[],"combat":{"attackers":[],"blocks":[]}}
2 state {"players":[{"life":20,"hand":1,"library":59,"mana":{},"counters":{}},{"life":20,"hand":0,"library":60,"mana":{},"counters":{}}]}
3 draw {"player":"P1","count":1}
4 close {"reason":"recording-stopped"}
```

That short example is intentionally an **unfinished** record, not a played
game. A real writer emits every implemented rules fork in `RulesOptions`;
the label alone is not a rules specification (see the table below). `CardPool` describes the
enabled public set catalogue, not the unseen sets in someone's deck.
`definition_set` on a visible card identifies its rules definition;
`printing` identifies a selected printing when supplied. They are different.

### The rules switches in `RulesOptions`

This game writes all twelve of its rules switches, each `true` or `false`. The
Options screen names them (Options › Rules); `true` is the answer named here.

| Key | Options row | `true` means |
|---|---|---|
| `mana_burn` | Mana burn | Each unspent mana costs 1 life when the pool empties. |
| `pool_empties_on_attack` | 1997 mana-pool timing | The pool empties at the end of each phase (the upkeep and the draw are a phase each, combat is one), not at every step. |
| `life_checked_at_phase_end` | Negative life is survivable | Life at 0 or less loses only as the phase ends. |
| `attackers_revocable` | Attacker selection revocable | A declared attacker can be taken back until Done. |
| `tapped_artifacts_stop` | Tapped artifacts stop working | A tapped artifact's continuous effects stop (artifact creatures excepted). |
| `damage_prevention_window` | Damage prevention step | Damage waits for prevention and regeneration before it takes effect. |
| `free_damage_assignment` | Free combat damage division | An attacker's damage is divided among its blockers in any way. |
| `damage_effects_fixed_order` | Fixed order for damage effects | Several effects on the same damage apply in a fixed order; nobody is asked. |
| `sacrifice_clauses_wait` | Forced sacrifices wait on the chain | A card that must go when its condition is met waits until the chain resolves. |
| `modern_legend_rule` | Modern legend rule | A player with two legends of a name chooses which to keep. |
| `delayed_effects_at_once` | End-of-turn effects happen at once | A card's "at end of combat" or "at the beginning of the end step" destruction, sacrifice, token or return happens as that step begins; nobody can answer it (false: a delayed trigger on the Spell Chain). |
| `earthbind_always_grounds` | Earthbind always grounds its creature | Earthbind's creature loses flying for as long as it is enchanted, even flying it gains later. |

`RulesProfile` is the Options preset's name, or `Custom`. A preset's
switches can change between releases: since 0.70.20, "Modern rules, mana
burn on" has `pool_empties_on_attack` on, and records made before it carry
the same label with it off. Records made before 2026-12-09 carry neither of
the last two switches. Read the switches, not the label.

### The opening's rules

Three headers of this game's own (the specification's `X.ProducerName.Field`
form) say how the duel opened; records before 0.70.20 do not have them:

| Header | Value |
|---|---|
| `X.ShandalarGodot.Mulligan` | `"paris"`: any hand may go back, one card fewer each time; `"1997"`: the adventure's free redraw of seven. |
| `X.ShandalarGodot.StartingLife` | The two seats' starting life, `[20, 20]` for example; written only when the recording began before turn 1. |
| `X.ShandalarGodot.Ante` | `true` when the duel was played for ante. |

A Shahrazad sub-battle is not recorded. Its outer game's record says where it
began and ended with two `comment` events, the second naming the winner.
`Recorder` and `Mode` are optional provenance labels, never dependencies.
`Started` is the game recording's start; `MatchStarted` groups the series.
Timestamps should be RFC 3339 with a timezone; this writer uses UTC `Z`.

The grammar is deliberately small:

```text
header = "[" key " " JSON-value "]"
record = positive-sequence-number " " verb " " JSON-object
```

The JSON value occupies one physical line. Quotes, backslashes and embedded
newlines use JSON escaping, including in names and comments. Metadata keys
are unique. Event numbers begin at 1 and increase by exactly 1. No embedded
scripts, resource paths, serialized objects or executable commands exist.
An interleaved `comment {"text":"..."}` is annotation, not a game event.

Required headers are `Notation`, `Visibility`, `Coverage`, `Started`, `Match`
and both player names. Unknown metadata can be retained. Unknown versions
or event verbs are refused by this viewer rather than silently skipped;
future extensions must negotiate another version/coverage profile.

## Public state and identities

`P1` and `P2` are seats in the record, independent of which client was below
or above on screen. Player arrays and `owner`, `controller`, `active` values
use zero-based indexes: 0 is P1, 1 is P2. Result `1-0` means P1 won, `0-1`
means P2 won, and `1/2-1/2` means a drawn game.

Public objects get sequential handles `o1`, `o2`, …; stack items get `s1`,
`s2`, …. Two copies of the same card must have different handles. An object
returning from a hidden zone gets a fresh handle, even if the engine knows
which physical card it was. Public zone changes likewise allocate a new
object handle, and since `MPN/0.3` the new object's row says which one it was
(`was`: the handle the same card had before) when the move was in full view
— stack to battlefield, battlefield to graveyard — and never through a hand
or a library, for a token, or for a face-down card in exile.
Phasing keeps the handle and the zone: the row is marked `phased_out`.

The first record is a complete `state` observation containing `turn`,
`step`, `active`, `players`, `objects`, `stack` and `combat`. Later `state`
records are patches: absent fields are unchanged; `players`, `stack` and
`combat` replace those whole sections. `objects` upserts complete public
object rows by handle; `removed` deletes handles from the *current* view.
Nothing removes earlier history. Every event after a patch sees that patch.

Player rows carry life, counters (`counters`: poison, and any other kind
another game has), hand count, library count and available mana
counts under `W`, `U`, `B`, `R`, `G`, `C`. Object rows carry name, zone,
owner/controller, public P/T, marked damage, tapped/face-down/creature flags,
the phased-out status, counters and public attachment links (to a card, or
to a player). A graveyard card also carries its place in the pile (`order`,
bottom to top). Face-up rows may also carry rules
text, types, subtypes, keywords and printing metadata. Current supported
zones are battlefield, graveyard, exile, ante, stack, command, revealed hand
and revealed library top; this game writes all but the command zone. Hidden
hand/library cards have counts,
not numbered placeholders that can be tracked through a shuffle.

Stack rows, in bottom-to-top order, carry kind, controller, source handle,
name and targets. Announced X and mode are included when not provisional.
Targets reference a player, public object or stack handle, with `amount`
for divided assignments. A target without a public handle stays anonymous.
Damage-window targets currently say `pending` rather than identifying a
specific damage packet. Combat contains attacker handles and pairs in
`[blocker, attacker]` order.

## Event vocabulary and coverage

| Verb | Public fact |
| --- | --- |
| `state` | Initial observation or public-state patch |
| `land`, `cast`, `activate` | The observed public play/announcement |
| `draw` | Player and count, never a hidden card's identity |
| `discard`, `enter`, `leave`, `die` | Observed zone/lifetime event |
| `tap`, `untap`, `mana`, `regenerate` | Observed permanent event |
| `attack`, `block` | Declared combat participants |
| `damage` | Applied amount, public source and recipient |
| `mana_burn` | Player and life lost to mana burn, not damage |
| `life` | Player, the change and its cause (`gain`, `loss`, `payment`): life gained, lost or paid other than by damage or mana burn |
| `reveal` | Explicitly public card names |
| `result` | Final result; never inferred from a stopped recording |
| `close` | Recording stopped without necessarily finishing the game |
| `comment` | Human annotation, not authoritative state |

Object events use `object`; acting seats use `player`. `attack` carries
`objects`; `block` carries `attacker`, `blocker` and the blocking `player`; a band is told in a `comment`. `damage` carries
`amount`, `source` and `target`. Source handles may be empty if no longer
publicly identifiable. Exact payload fields are documented in the
[implementer's specification](mpn-specification.md#6-event-vocabulary);
this remains a draft vocabulary.
The archive writer adds the UTC `ended` timestamp to the final result.

**Coverage is explicitly `public-observations`, not full replay.** The
prototype follows existing typed engine events and coarse state signals.
It captures many intermediate public transitions, but it does not encode
every pass, complete ability text, resolution choice, cost component,
replacement/prevention ordering, coin flip, revealed-card relationship or
temporary effect. Mana restrictions and some derived characteristics are
not yet represented. A final result does not upgrade coverage to complete.
The LAN writer attaches after the initial deal, so its first observation
shows opening hand counts rather than inventing missing draw events.

The viewer applies recorded state patches and presents event captions. Its
graphical adapter supplies detached display values to existing duel widgets;
it never starts or advances the rules engine. It does not infer a hidden card, validate historical legality,
resume a duel or regenerate random outcomes. Since `MPN/0.3` the states are
meant to hold the whole public table, and a test compares them with the
game's own table through whole duels. Future versions should add
typed public events at the missing engine boundaries and full public
effects/choices before promising a complete public history. Even then, private
state resumption and proof of private legality require a different format.

## Reliability and trust

The writer flushes each line; to make room it removes whole old recordings,
never part of one. A complete prefix without a `result` is visibly incomplete.
A malformed/truncated line is refused; the viewer never guesses missing
JSON or a winner. A recording cut off in the middle of its last line, as
when the game stops while writing it, is said as such when you choose it in
Past Games, which asks whether to **Repair** it. Repair keeps every whole
line, marks the end with a comment and a `close` (never a result) and keeps
the cut file beside the repaired one as `….mpn.cut`, removed with it.
Nothing is repaired without asking.

Prototype limits are 32 MiB per file, 100,000 records, 1 MiB per physical
line, bounded JSON nesting and collection sizes. Reaching a write limit
keeps the already written prefix. Native write failures are reported.
**Open MPN…** holds a file from elsewhere (and every game in a match file)
strictly to the [specification](mpn-specification.md#13-reference-implementation-and-gaps)
and refuses it, with the line and the reason, before anything shows; your
own recordings in the list are read as before, so the records of older
versions keep opening. A large file is checked in the background behind a
short "Checking the file…" note, which Cancel stops; the screen keeps
drawing meanwhile. `tools/mpn_check.sh FILE.mpn` runs the same check on
the command line, and `tools/mpn_check.sh --repair FILE.mpn` writes a cut
recording's repaired copy to a new file. Neither is a privacy certificate
for files authored elsewhere.
The graphical table limits an observation to 512 public objects and 512
stack items; larger observations remain available in the history view with
an explicit explanation rather than a silently incomplete table.

LAN downloads are limited to authenticated, current participants in their
own finished table. Requests contain no filesystem paths. Each 16 KiB chunk
is checked against its offset, total size and record identity. A timeout,
disconnect, malformed chunk or changed game aborts the transfer; it cannot
silently join parts from different matches. Normal game commands and their
acknowledgements are independent of the read-only download channel.

Plain text can be edited. Neither identical downloads nor a checksum proves
that the host was honest, a named player authenticated, or an event legal.
Signing and tournament attestation would be separate optional layers.
