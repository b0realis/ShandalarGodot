# Magic Public Notation (MPN) 0.3 — implementer's specification

Status: **draft**, 22 December 2026: the aim of reconstructing the public state, object links (`was`), ordered piles (`order`), phasing as a status, attachments to a player, the command zone, a player's counters and the `life` event. Format identifier: `MPN/0.3`. Readers
of this draft also read `MPN/0.2` (4 December 2026) and `MPN/0.1` (21 October
2026) records, with those versions' meanings ([§11](#11-compatibility-and-extensions)).

MPN is a small, text-based interchange format for the **public history of a
two-player Magic game**. It records what happened, not instructions for making
it happen again. A reader needs a JSON parser and a state-patch applicator;
it does not need Godot, ShandalarGodot, a card database, artwork or a rules engine.
This is a proposed community format, not an official Magic standard.
Its home is <https://github.com/b0realis/MagicPublicNotation-MPN>, where it is
developed with other Magic programs; this copy belongs to the first
implementation. Comments, questions and reports from other implementations
are welcome there: open an issue at <https://github.com/b0realis/MagicPublicNotation-MPN/issues>.

This document defines the portable contract independently of the first
implementation. The [player guide](mpn-v0.1.md) describes that implementation's
menus and storage. [Examples](mpn-examples/) are complete, importable files.

## Contents

1. [Scope and conformance](#1-scope-and-conformance)
2. [Encoding and grammar](#2-encoding-and-grammar)
3. [Headers](#3-headers)
4. [Identity and visibility](#4-identity-and-visibility)
5. [Public state](#5-public-state)
6. [Event vocabulary](#6-event-vocabulary)
7. [Ordering and reconstruction](#7-ordering-and-reconstruction)
8. [Implementing a writer](#8-implementing-a-writer)
9. [Implementing a reader](#9-implementing-a-reader)
10. [Limits, errors and trust](#10-limits-errors-and-trust)
11. [Compatibility and extensions](#11-compatibility-and-extensions)
12. [Conformance checklist](#12-conformance-checklist)
13. [Reference implementation and gaps](#13-reference-implementation-and-gaps)

## 1. Scope and conformance

**MUST / MUST NOT** indicate requirements of this draft. **SHOULD / SHOULD NOT**
indicate recommendations that may have a documented reason for an exception.
**MAY** indicates an option. A *writer* produces files; a *reader* reconstructs
and presents them; a *validator* additionally checks their structure and
cross-record consistency. Passing a parser is not proof of conformance or privacy.

One `.mpn` file contains one game (one duel), not an entire best-of match.
The games of a match are separate files that share match metadata; they can
travel together as one [match bundle](#match-bundles) of unchanged records
([§3](#grouping-the-games-of-a-match)). The supported coverage is
`public-observations`: selected public events and successive public-table
observations. Observations may begin after the game has started. An initial
snapshot is mandatory; reconstructing unrecorded earlier actions is forbidden.

### The aim

**From the headers and the records through serial N alone, with no rules
engine and no card database, a reader reconstructs everything a neutral
observer could see at that point:**

- each player's life, counters, hand and library counts and mana pool;
- every public object: its zone and its place in an ordered zone, its
  controller, its status (tapped, face down, phased out), its counters, its
  marked damage and what it is attached to (an object or a player);
- the stack, bottom to top, with each item's targets;
- the combat: who attacks, who blocks whom;
- the turn, the step and the active player.

That is what the state model of [§5](#5-public-state) holds, and the state at
serial N is the fold of the `state` records through N
([§7](#7-ordering-and-reconstruction)): nothing else is needed, and nothing a
neutral observer could not see is in it. A writer MUST put each of these,
as far as its game has it, into its `state` records: the fold at any serial
it has written equals its own public table at that moment, field for field
([§12](#12-conformance-checklist)). What a writer cannot report — a pile's
order, a kind of counter — it leaves out and says so in its documentation;
it never writes a guess. Unlike a chess position, a Magic table has cards
that come into view and leave it again; [§4](#between-public-and-private)
says how that history is kept without ever tracking a hidden card.

MPN 0.3 does **not** promise every public choice or intermediate rules state.
It cannot resume a live game, reproduce private decisions or random outcomes,
prove legal play, or determine whether two engines implement the same rules.
It has no multiplayer seats, team model or comprehensive modern
card-characteristic schema. Do not force unsupported information into an
incorrect zone or pretend it is covered. A game played inside another game
(a sub-battle, as Shahrazad makes) is not recorded; a writer MAY mark in the
outer game's record, with `comment` events, where one began and ended.
Supporting all Magic formats requires a later revision. A finished result means the outcome was recorded, not that
the history is complete.

## 2. Encoding and grammar

Use UTF-8, without a byte-order mark. Writers MUST terminate each physical
line with LF. Readers MUST also accept CRLF and a final syntactically complete
line without a newline. Invalid UTF-8 is an error, not replacement-character
input. A blank line separates headers and events in writer output.

```text
file         = header-lines, blank-line, record-lines
header-line  = "[", key, SP, json-value, "]", LF
record-line  = serial, SP, kind, SP, json-object, LF
key          = ASCII letter, { ASCII letter | digit | "." | "_" | "-" }
serial       = nonzero decimal digit, { decimal digit }
SP           = one ASCII space
```

This is descriptive grammar: `json-value` and `json-object` use JSON syntax,
and MUST occupy one physical line. Embedded newlines, quotes and backslashes
in names or comments are JSON-escaped, never interpolated into the line.
Writers use canonical decimal serials (`1`, not `01` or `+1`). Records are
numbered consecutively from 1, counting **all** kinds, not turns or actions.
Keywords, header keys, field names and IDs are case-sensitive.

Readers ignore blank lines and lines whose first non-whitespace character is
`#`. Such comments do not consume a serial and are not part of the timeline.
There are no trailing inline comments. Readers MAY accept surrounding spaces
on a line; writers SHOULD NOT emit them. Headers MUST all precede record 1;
header order and JSON object-key order have no meaning. Array order does.

Duplicate header keys and duplicate JSON object keys MUST be rejected by a
strict validator. JSON numbers MUST be finite. Integer fields have mathematical
integer values; readers MAY accept `2.0` as 2, but writers SHOULD emit `2`.
Do not confuse booleans with integers. Strings are Unicode text; preserve
their content, without case-folding or silently normalizing player names.
The size and numeric bounds in section 10 apply throughout.

## 3. Headers

| Header | Type / requirement | Meaning |
|---|---|---|
| `Notation` | Required string: `"MPN/0.3"` for a record written to this draft; readers also accept `"MPN/0.2"` and `"MPN/0.1"` (§11) | Selects this format and its version, not the game's version. |
| `Visibility` | Required string, exactly `"public"` | Neutral-observer disclosure boundary. |
| `Coverage` | Required string, exactly `"public-observations"` | No complete-replay claim. |
| `Started` | Required timestamp string | Start of this game's recording. |
| `Match` | Required nonempty string | Opaque, public identifier grouping games of one match. |
| `Player.P1`, `Player.P2` | Required nonempty strings | Public display names of the two seats. |
| `MatchStarted` | Recommended timestamp string | Match start, when known; do not guess an earlier start. |
| `Game` | Recommended positive integer | Game number within the match, starting at 1. |
| `RulesProfile` | Recommended string | Human-readable rules description, not a universal ruleset ID. A producer may change what a label covers between its releases. |
| `RulesOptions` | Optional object of boolean values | Named rule switches; vocabulary is defined by the producer. When both are present, the switches, not the label, say which rules were played. |
| `CardPool` | Recommended array of strings | Publicly enabled/allowed set identifiers, **not** sets secretly present in decks. |
| `Format` | Optional string | Public format label, such as `"Unrestricted"`. |
| `Mode` | Optional string | Public mode label, such as `"local"` or `"lan-host"`. |
| `Recorder` | Recommended string | Product/version, such as `"ExampleEngine/1.0"`. |
| `Comments` | Optional array of strings | Public, human-authored annotations. |

Timestamps use `YYYY-MM-DDTHH:MM:SSZ` in UTC; fractional seconds before `Z`
are allowed. A reader SHOULD support numeric timezone offsets as well.
Timestamps are descriptive wall-clock information; record serials determine
order. A producer without a reliable clock SHOULD disclose that in `Comments`.
`Started` is not a file modification time. Use `MatchStarted` for a known
earlier match start when recording begins late, and explain late attachment
in a comment. There are no required per-event timestamps.

Generate `Match` independently of game RNG and private identifiers. It is
neither a seed, an authentication token nor a player identity. Preserve seat
assignments across a grouped match, even when the starting player changes.
`Match` plus `Game` groups records; it is not a cryptographic uniqueness proof.
If `Game` is absent, the game number is unknown, not implicitly 1.

`CardPool` lists the public available pool, not a census of cards drawn or
played. Set codes, rule-option names, `Format` and `Mode` are descriptive
vocabularies, not globally registered identifiers. Document your vocabulary;
readers MUST NOT require a particular producer's set catalogue or switches.
Missing optional metadata means unspecified, not an empty pool or default rules.

Unknown header keys MAY carry bounded JSON data. Readers MUST accept them
without interpreting them as executable instructions; preserving them is
recommended. Custom keys SHOULD use `X.ProducerName.Field`. This is the
extension point for public metadata, not a route around privacy requirements.

### Grouping the games of a match

The records that share one `Match` value are the games of one match. `Game`
orders them; a record without `Game` has an unknown number and goes after the
numbered ones. Two records MAY carry the same `Game` (a game begun again, for
example after a saved match was resumed): a reader keeps both, in the order
they started. A match of which only one record is at hand reads like a lone
game. A reader MAY group an archive from each file's headers alone, which come
first, and the last events (the `result`); it MUST still validate a record in
full ([§9](#9-implementing-a-reader)) before presenting it.

### Match bundles

A match bundle carries a whole match in one file. It is an ordinary ZIP
archive (classic ZIP, no ZIP64; each entry stored or deflated), named
`.zip`, holding at its top level:

| Entry | Content |
|---|---|
| `game-1.mpn` … `game-N.mpn` | The match's records, **unchanged, byte for byte**, numbered from 1 in the order the games were played: by `Game`, and in the order given where the number is unknown or repeated. |
| `match.txt` | Optional. For people: the players and the score, then the [move list](mpn-move-list.md) of every game under a `Game N` heading, in UTF-8. A reader derives nothing from it. |

Every `game-N.mpn` is a complete MPN record of its own, and all of them MUST
carry the same `Match`. The bundle adds no header, manifest or syntax: an MPN
reader handed one of its entries reads an ordinary record, and any ZIP tool
unpacks it. `N` is written in decimal digits without a leading zero; entry
names are exact and in lower case. A writer SHOULD name the file
`<date>-<P1> vs <P2>.zip`, from `MatchStarted` (else the first game's
`Started`) and the player names, reduced to characters every file system
accepts.

A reader treats every entry as **untrusted input**, whoever made the bundle:

- know a bundle by its content (the ZIP signature), not by its name;
- read the archive's own central directory before inflating anything, and
  refuse an archive with a second directory or a ZIP64 record;
- refuse more than 16 entries, an entry larger than one record may be
  ([§10](#10-limits-errors-and-trust)), or entries that unpack to more than
  64 MiB together; refuse a name that appears twice;
- pass over entries of any other name unread; never write an entry to disk
  or use its name as a path;
- validate each record exactly as a file of its own ([§9](#9-implementing-a-reader)),
  naming the entry when one is refused, and refuse records that disagree on
  `Match`.

## 4. Identity and visibility

### Seats and public handles

| Representation | Meaning |
|---|---|
| `P1`, `P2` | Seats in event payloads and player-target selectors. |
| `0`, `1` | The same seats in `active`, `owner`, `controller`, and `players` array indexes. |
| `o1`, `o2`, … | Public object handles: cards, permanents, tokens or spell objects. |
| `s1`, `s2`, … | Stack-item handles; distinct from public object handles. |
| `""` | Unavailable/unidentified reference, only where explicitly allowed below. |

Seats never depend on top/bottom screen placement, turn ownership or viewer
perspective. A spell can have both an object handle and a stack-item handle;
several abilities from one permanent have distinct stack-item handles.

Allocate handles from separate, increasing positive counters in each file.
They MUST NOT expose engine instance numbers, memory addresses, hidden-card
positions or RNG-derived identifiers. Do not allocate them for unseen cards.
Suffixes have no leading zeros, signs or separators and MUST fit a positive
signed 64-bit integer. Treat IDs as strings, not JSON floating-point numbers.

An object keeps its handle while it remains the same continuously public
object. Changing controller, tapping, acquiring damage, or turning face up
without becoming a new game object does not allocate another handle.
Phasing preserves the handle: a phased-out permanent has not changed zones
([§5](#object-row)). An ordinary zone change creates a fresh handle,
including a public-to-public move such as stack to graveyard. If an object
ceases to be publicly identifiable, remove it from public state and retire its
handle. Any later public appearance gets a fresh handle. Never reuse retired IDs.
Transient hidden-zone visits MUST also retire handles, even between snapshots.

Historical records retain their old handles and names. This is not permission
to track a presently hidden card. Equal names or adjacent records never prove
the same physical card: only `was`, below, says so.
Since `MPN/0.2`, a `leave` or `die` event names the handle the object had in the
zone it left, even when the same observation already gave it a new public
handle in its destination; a reader names it from its history. An `MPN/0.1`
writer could name the new handle instead (§11).
Stack handles last for one stack entry; leaving and re-entering is a new entry.

### Following a card: `was`

Each zone change makes a new handle, as Magic's own rule makes a new object
(CR 400.7). So that a reader can still follow one card through its public
life, an object row MAY carry `was`: **the handle the same physical card had
as its previous public object.** A creature cast, resolved and killed is
three objects — `o12` in a graveyard `was` `o9` on the battlefield, which
`was` `o7` on the stack — and a reader walks the chain backwards from any of
them. The chain ends where the card came into view.

A writer MUST write `was` only when the move was **public from end to end**:
a neutral observer never lost sight of the card between the two objects
(stack to battlefield, battlefield to graveyard, graveyard to battlefield,
battlefield to exile, command zone to stack, …). It MUST NOT write `was`:

- across a hidden zone: on a row in `hand` or `library`, or naming an object
  that was in one — even a hand or a library top that a rule shows at that
  moment;
- for a token or a copy of a spell, on its row or naming it: there is no
  card behind it to follow;
- on a row that is a masked face-down card when it first appears, or naming
  an object that last was one ([below](#neutral-observer-boundary)): the
  link would tell what the masked card is. A face-down permanent or spell is
  not masked in this sense; what it was is shown when it leaves (CR 708.9).

The handle `was` names MUST have been public earlier in the record and MUST
NOT be in the public state once the patch is applied: it is removed by the
same patch or was removed by an earlier one (a spell that left the stack to
resolve is in no zone a record lists until it lands, and the observer saw it
all along). `was` is never the row's own handle, and no two objects name the
same handle. Because an upsert replaces the whole row, every later upsert of
a row repeats its `was` unchanged, and a row first written without one never
gains one. When a writer is not certain, it omits `was`: an absent link says
nothing, a wrong one tells a secret or a falsehood.

### Between public and private

A card can become public, go back to a hidden zone, and become public again.
The record keeps exactly the public part of that history:

| The card… | The record… |
|---|---|
| comes into view (played, cast, revealed, put into a public zone from a hidden one) | gives it a fresh handle and a row, with no `was`. |
| stays in view and changes zone | removes the old handle and gives it a fresh one, whose row may name the old one with `was`. |
| stays in view in its zone (control change, tapping, turning face up, phasing) | keeps its handle; the row is written again. |
| goes out of view (returned to a hand, shuffled into a library, a reveal ends) | removes its row and retires its handle for good. |
| comes into view again | gives it a fresh handle with **no link** to any earlier one. |

What was recorded stays recorded: an earlier handle keeps its name and its
row in the history after the card is hidden again. That is the whole of what
a reader may know. A writer MUST NOT link, number or order anything so that a
reader could tell which hidden card is which, and a reader MUST NOT join two
public lives of what may be one card: without `was` they are two cards.

### Neutral-observer boundary

The audience is what a neutral observer is entitled to know under the game's
rules, **not** everything visible in an omniscient spectator UI. Writers MUST
exclude hidden hand contents, secret library order, unrevealed decklists and
sideboard choices, private looks, RNG seeds/state, search branches, rejected
actions, unannounced choices, credentials and machine-specific paths.

Hands and libraries normally contribute only counts. A rule-public hand or
top library card may be represented as an object while that disclosure lasts.
A temporary reveal can use `reveal` with card names only; it does not create
persistent hidden-card IDs. A private look by one player is not a public reveal.
Array order MUST NOT disclose secret library/hand ordering. Public hand and
library object rows contain no position field in this version: they never
carry `order`, nor `was`.

Face-down rows use the exact name `"Face-down card"`. They MUST omit
`definition_set`, `printing`, `rules_text`, `types`, `subtypes` and `keywords`.
On the battlefield/stack, record only their publicly defined characteristics,
never the printed card underneath. For a masked face-down card elsewhere,
use zero power/toughness/damage, false `tapped`/`creature`/`token`, and empty
`counters`, rather than leaking hidden characteristics. These placeholders
mean *masked*, not proof that the hidden card is a noncreature with zero power.

Metadata, counters, captions and annotations need the same privacy review as
card rows. A free-text field can leak a secret just as easily as a card ID.
Neither a `Visibility` header nor successful parsing certifies an external
file's privacy. Player names and comments may themselves contain personal data.

## 5. Public state

A `state` record contains a **patch**, not commands. Record 1 MUST be a `state`
containing all seven initial fields: `turn`, `step`, `active`, `players`,
`objects`, `stack`, `combat`. Empty arrays are valid. Initial `removed` MUST
be absent or empty. Subsequent patches contain only sections being updated.

| Field | Type | Meaning / update rule |
|---|---|---|
| `turn` | Nonnegative integer | Global turn number; 0 is pregame. Replaces the previous number. |
| `step` | String | Current step; replaces the previous value. |
| `active` | Integer 0 or 1 | Active seat, **not** priority holder. |
| `players` | Array of exactly two player rows | Complete replacement, P1 then P2. |
| `objects` | Array of complete object rows | Upsert by `id`; does not replace the entire object collection. |
| `removed` | Array of object handles | Remove those handles from the current public collection. |
| `stack` | Array of stack-item rows | Complete replacement, bottom first, top last. |
| `combat` | Combat object | Complete replacement. |

No other top-level patch fields are defined. Missing fields mean unchanged;
`null` never means deletion. `objects: []` does **not** clear the table;
`stack: []` does clear the stack. To clear public objects, list their IDs in
`removed`. Each upsert replaces the **whole row**, so omitted optional fields
from its old version disappear. Never recursively merge an object's fields.
IDs MUST be unique within `objects` and within `removed`; a patch MUST NOT
both remove and upsert the same ID. Repeated stack IDs are invalid.

Step tokens are `pregame`, `untap`, `upkeep`, `draw`, `main1`, `combat_begin`,
`declare_attackers`, `declare_blockers`, `first_strike_damage`, `combat_damage`,
`combat_end`, `main2`, `end`, `cleanup`. Readers SHOULD display unfamiliar step
strings as labels rather than interpreting them as game commands. Step order
is observed, not inferred: extra turns/combat phases and skipped steps exist.
In pregame `active` may be a provisional seat, not the coin-toss winner.

### Player row

Required fields: `life` (signed integer), `hand` and `library` (nonnegative
counts), `mana` (object) and `counters` (object).
No other player-row fields are defined.

`counters` maps each kind of counter the player has to a nonnegative integer
count: `poison`, `energy`, `experience`, and any other kind, under the label
the producer's players know it by (writers SHOULD use lower case). `{}` means
the player has none; a kind that is absent, or at 0, is not there. Readers show an
unfamiliar label as it is written. (`MPN/0.2` and `MPN/0.1` had an optional
`poison` field instead, and no other counter: §11.)

`mana` maps any subset of `W`, `U`, `B`, `R`, `G`, `C` to nonnegative integer
amounts. An omitted color means zero; `{}` means an empty pool. `C` is colorless
mana, not a generic payment requirement. Spending restrictions, snow provenance
and source attribution are not represented. Hand/library counts include their
publicly revealed members; do not add visible objects to those totals again.

### Object row

| Field | Required? / type | Meaning |
|---|---|---|
| `id` | Yes; object handle | Identity for this public lifetime. |
| `name` | Yes; string | Public card/object name; exact face-down label when masked. |
| `zone` | Yes; string | `battlefield`, `graveyard`, `stack`, `exile`, `ante`, `command`, `hand`, `library`. |
| `owner`, `controller` | Yes; 0 or 1 | Owner and attributed controller seat. Outside zones with a controller, writers SHOULD use owner; this field does not grant control there. |
| `power`, `toughness` | Yes; signed integers | Observed effective values; zero placeholders when inapplicable/masked. |
| `damage` | Yes; nonnegative integer | Marked damage, not damage received over the whole game. |
| `tapped`, `face_down`, `creature` | Yes; booleans | Observed public status. `creature` governs whether P/T is applicable. |
| `phased_out` | No; boolean | `true` while the permanent is phased out; absent or `false`, it is in phase. Only on a `battlefield` row. |
| `counters` | Yes; object | Public counter labels mapped to nonnegative integer counts; `{}` for none. |
| `attached_to` | No; object handle, `P1`, `P2` or `""` | Public attachment host: an object, or the player an Aura enchants; empty if none or unavailable. |
| `order` | No; nonnegative integer | The object's place in its pile, bottom to top ([Ordered zones](#ordered-zones)). |
| `was` | No; object handle | The handle this card had as its previous public object ([§4](#following-a-card-was)). |
| `token` | No; boolean | Whether this is a token, when reportable. |
| `definition_set` | No; string | Producer's source set for the card definition; not necessarily the physical printing. |
| `printing` | No; string | Public printing/variant identifier, in the producer's vocabulary; empty when unspecified. |
| `rules_text` | No; string | Public definition text, not a complete encoding of current continuous effects. |
| `types`, `subtypes`, `keywords` | No; arrays of strings | Public descriptive characteristics; not executable rules. |

No other object fields are defined. Optional absent data is unspecified.
Writers SHOULD use recognizable card names and readable characteristic labels.
Readers MUST NOT require globally recognized set/printing/keyword identifiers
or use these fields to load code. A token may have no catalogue entry. Equal
names never collapse distinct IDs. The order of the `objects` array is never
a zone-order contract; a card's place in its zone is `order`, where it has one.

**Phasing is a status, not a zone** (CR 702.26d). A phased-out permanent
stays a `battlefield` row with `phased_out: true`: it keeps its handle, its
controller, its counters and what is attached to it, and it phases in by an
upsert of the row without the field. `phased_out: true` on a row in any other
zone is an error. While it is phased out it is treated as though it did not
exist: it is in no combat (below), and a reader SHOULD show it apart from the
permanents in phase.

**The command zone** (`command`) holds what the rules put there: a
commander, an emblem. Its objects are rows like any other, with the owner as
`controller`. A commander that is cast, enters the battlefield, dies and is
put back was public throughout, and `was` follows it there and back.

**An attachment to a player.** `attached_to` names an object handle, or the
seat `P1` or `P2` of the player an Aura enchants (a Curse). The row stays
with its own `controller`, who need not be the enchanted player.

### Ordered zones

Where the order of a pile is public and matters — a graveyard above all —
its rows carry `order`: within **one owner's pile in one zone**, ascending
`order` runs from the bottom (the oldest card) to the top (the newest).
Values MUST be unique among the live objects of that zone and owner. Gaps are
allowed, so that a card leaving the pile renumbers nothing; a value is free
again once its object has been removed. A writer that reports a pile's order
MUST give `order` to every object in it: a pile whose rows have none is of
unreported order, and a pile with `order` on only some rows is an error.

`order` is written only on rows in `graveyard`, `exile`, `ante` and
`command`. A `battlefield` row has no place in a pile; the stack's order is
its own array ([below](#stack-item-row)); and a `hand` or `library` row never
carries one (§4).

### Stack-item row

Required fields are `id` (stack handle), `name` (string), and `targets` (array).
Recommended optional fields: `kind` (`spell`, `ability`, `trigger`),
`controller` (0 or 1), and `source` (object handle or `""`). Further optional
fields: `x` (nonnegative integer, announced X), `mode` (integer, producer's
announced mode index). Since `MPN/0.2` a writer writes `x` only for a spell or
ability that has an X and `mode` only for a modal one. `ability` means activated ability; `trigger` means
triggered ability. Mode indexes are not a portable rules definition and MUST
NOT be used to execute an ability in another engine. An absent X/mode is
unreported, not necessarily zero. A stack item's `name` is a display label;
it may be the source card's name or `"Ability"`, not complete ability text.

Each target is an object containing **exactly one** selector plus optional
`amount` (nonnegative integer):

```json
{"player":"P2","amount":1}
{"object":"o3","amount":2}
{"stack":"s1","amount":1}
{"damage":"pending","amount":1}
```

Player selectors accept `P1`/`P2`. Object/stack selectors accept their handle
or `""` when unavailable. `damage` accepts only `"pending"`: it identifies
the category, **not** a particular damage packet. `amount` is a publicly
announced divided share when relevant; for a non-divided effect it has no
damage meaning. The prototype commonly emits 1 for such effects. Missing
`amount` is unspecified. Array order is preserved but has no universal
target-slot interpretation. Unannounced choices MUST NOT appear.
`targets: []` can mean no targets or no reportable targets yet; MPN does not
distinguish those cases. Never infer an otherwise hidden target.

### Combat object

Required fields: `attackers` (array of object handles) and `blocks` (array
of pairs `[blocker_handle, attacker_handle]`). No other fields are defined.
Both arrays may be empty. A blocker MUST NOT silently acquire a guessed
attacker; pair order is blocker first. Several pairs may share an attacker.
A creature blocking several attackers (CR 509.1b), or a band blocked through
one member (CR 702.22h), appears in one pair per attacker it blocks.
These pairs do not encode damage-assignment order or which attackers form a
band; a writer may say a band in a `comment` (§11). Defending
planeswalkers/battles and multi-defender combat are outside this draft.

Only objects on the battlefield and in phase are listed. A creature no longer in play
(it died, left the battlefield or phased out; CR 506.4) is neither an
attacker nor at either end of a pair, even before the combat ends. Earlier
records can still list one; a reader SHOULD show only objects on the
battlefield as attacking or blocking.

Current combat and attachment references SHOULD identify current public
objects. Stack targets and historical annotations can reference an earlier
public object that has since left; retain its last recorded description for
display, without restoring it to current state. Writers MUST NOT manufacture
a never-public ID just to fill a reference. Readers should show unavailable
references honestly, never resolve them by looking into a hidden engine zone.

## 6. Event vocabulary

Only `state` changes reconstructed table state. Every other kind is a timeline
annotation or an end marker. Optional common fields on action annotations
are `player` (`P1`/`P2`) and `object` (a known public object handle). Omit these
when unavailable; do not guess an actor or leak a private identity. They are
permitted on `land` through `life` below, including `reveal`.

| Kind | Additional payload | Meaning |
|---|---|---|
| `state` | Patch from section 5 | Public observation. |
| `land` | None | Land played, not merely entering the battlefield. |
| `cast` | None | Spell cast/announced; does not mean it resolved. |
| `activate` | None | Ability activated, not necessarily put on the stack. |
| `draw` | Required `count`: positive integer | Cards drawn. Normally no `object`: the drawn identity is private. |
| `discard` | None | Card discarded; public object reference when available. |
| `enter` | None | Object entered the battlefield. |
| `leave` | None | Object left the battlefield; destination is not encoded here. `object` is the handle it had there (§4). |
| `die` | None | Creature died. Do not infer this solely from a missing object. `object` as for `leave`. |
| `mana` | None | Observed mana-production action; exact pool is in `state`. |
| `attack` | Required `objects`: array of object handles | Declared attackers; may be empty. |
| `block` | Required `attacker`, `blocker`: object handles or `""` | One declared blocking relationship. |
| `damage` | Required `amount`: nonnegative integer; `source`: object handle or `""`; `target`: object handle, `P1`, `P2`, or `""` | Damage actually dealt, not merely assigned. |
| `tap`, `untap` | None | Observed tap/untap. |
| `regenerate` | None | Regeneration replacement applied, not merely a shield created. |
| `reveal` | Required `cards`: array of strings | Card names revealed publicly; no persistent identity/order claim. |
| `mana_burn` | Required `amount`: nonnegative integer | Life lost to mana burn, not damage. |
| `life` | Required `player`: `P1` or `P2`; `change`: nonzero signed integer; optional `cause`: string | Life gained, lost or paid other than by a `damage` or `mana_burn` record; see below. |
| `result` | Required `result`: string; optional `ended`: timestamp | Final game outcome; see below. |
| `close` | Required `reason`: string | Recording stopped; not a result. |
| `comment` | Required `text`: string | Human annotation, not authoritative game state. |

There are no other portable action fields in MPN 0.3. A validator SHOULD flag
unexpected fields; a tolerant reader MAY preserve them as uninterpreted data
with a warning, but MUST NOT give them game-state semantics. Empty basic
annotations such as `cast {}` are permitted when details were not observable.
More informative records are preferred, but no identity is better than a leak.

A single action can produce several annotations (`cast`, `enter`, etc.). These
are not additional copies of the action. Repeated `damage` records may describe
separate damage packets. No simultaneity group, unique packet ID, combat flag,
prevention ordering or causal link is encoded; readers MUST NOT invent one.
Changes in life do not necessarily mean damage, and an empty stack does not
prove resolution rather than countering. Use recorded events, not deductions
from state differences, to label those outcomes.

**Every life change has its record.** The totals are in `state`; a `life`
record says why a total moved when no `damage` or `mana_burn` record does:
`player` is whose, `change` by how much (positive for a gain, negative for a
loss; never 0), and `cause` is `gain`, `loss` or `payment` (life paid as a
cost). Another word is a label a reader shows as it is; a writer that cannot
tell a payment from other loss writes `loss`, and a reader told nothing
reads the sign. `object`, when given, is the public object whose cost or
effect it was. A writer MUST NOT write `life` for a change that a `damage`
or `mana_burn` record tells: no change is told twice. Like every other
event, `life` annotates; it is never applied to the totals (§7). A life total
that moves with none of the three beside it was not explained by its writer:
an `MPN/0.2` or `MPN/0.1` record, which had no `life`, or a writer that could
not tell.

`result.result` is exactly `"1-0"` (P1 won), `"0-1"` (P2 won), or
`"1/2-1/2"` (draw). There is at most one result. It is the game outcome, not
match score; a concession may have a result without a player's life reaching
zero. `ended` is the observed completion time in the header timestamp format.
After `result`, only `comment` and an optional `close` may follow. After `close`,
no further numbered records are permitted. Line comments/blank lines may remain.

Without `result`, the game outcome is **unknown** even if the last state appears
decisive. `close {"reason":"recording-stopped"}` explicitly ends a recording
without claiming a winner. EOF after a complete record is a valid incomplete
history; malformed/truncated JSON is not. There is no `"*"` result token.

## 7. Ordering and reconstruction

The serial is observation order. It does not order simultaneous Magic events
or imply a player had priority. For each record, apply its patch if it is
`state`, then display the timeline at that serial. Never apply action payloads
as additional mutations: subtracting damage after applying the corresponding
life update would count it twice.

Writers SHOULD emit changed public state before its descriptive action event
when the engine's observation boundary permits. Readers MUST NOT require
adjacency or a fixed state/event pairing. A `reveal` may precede the next state,
one state may reflect several events, or intermediate states may exist.
The state at serial N is exactly the fold of `state` records through N.

```text
apply(state, patch):
    out = deep_copy(state)
    if out has no objects: out.objects = {}       # map, unlike wire array
    for each (key, value) in patch:
        if key is neither objects nor removed:
            out[key] = deep_copy(value)          # whole-section replacement
    for id in patch.removed or []:
        delete out.objects[id] if present
    for row in patch.objects or []:
        out.objects[row.id] = deep_copy(row)      # whole-row replacement
    return out
```

The fold needs nothing more in `MPN/0.3`: `was`, `order`, `phased_out` and a
player's `counters` are fields of rows, replaced whole with their rows. From
the folded state a reader sorts a pile by `order`, shows a row with
`phased_out` apart, and draws an attachment to a seat on that player. To
follow a card it walks `was` through the rows it has seen, which is why a
reader that offers this keeps retired rows in a historical lookup. Reading an
`MPN/0.2` or `MPN/0.1` record, it first brings each `state` to this shape
([§11](#11-compatibility-and-extensions)), so that one fold serves every
version.

Removing an already absent ID is a no-op for reconstruction; validators SHOULD
warn. A reader may retain retired rows in a separate historical lookup, but
must not display them as currently visible objects. Seeking backwards requires
folding from the initial state or an immutable checkpoint, not reversing event
captions. Checkpoints are a viewer cache, not another file record kind.

The [finished-game example](mpn-examples/finished-game.mpn) starts at an already
observed main phase: a Mountain produces mana, a spell targets P2, damage is
dealt, and P2 concedes. The [stopped-game example](mpn-examples/stopped-game.mpn)
has a recorded draw and no result. Both are illustrative `MPN/0.1` histories, not
proofs that all earlier play or every intervening priority pass was recorded.

Four more illustrative records, written by hand, show what `MPN/0.3` adds:
[the command zone](mpn-examples/command-zone.mpn) (a commander followed
through five handles by `was`),
[an Aura on a player](mpn-examples/curse-on-a-player.mpn),
[a player's counters](mpn-examples/energy-and-experience.mpn) and
[phasing as a status](mpn-examples/phasing.mpn).
[treefolk-and-raiders](mpn-examples/treefolk-and-raiders.mpn) is a whole duel
recorded by the reference implementation as `MPN/0.3`, with `was`, graveyard
`order` and `life` events throughout.

## 8. Implementing a writer

Attach a recorder to committed engine events and public-state transitions;
do not scrape localized UI text or export a saved-game object. Keep the public
projection separate from either player's private view and from diagnostic logs.

```text
start(public_metadata):
    validate metadata; write headers
    next_serial = 1
    public_handles = empty registries
    previous_projection = none
    observe()                                   # emits complete initial state

observe():
    if engine is speculating or rolling back a rejected action: return
    process committed visibility/object-lifetime transitions
    now = copy_neutral_public_projection(engine, public_handles)
    patch = full_initial_or_difference(previous_projection, now)
    if patch is not empty: append("state", patch)
    previous_projection = deep_copy(now)

on_committed_public_event(event):
    observe()
    annotation = translate_and_redact(event)     # never serialize raw event
    if supported and reportable: append(kind, annotation)

on_game_finished(outcome):
    observe(); append("result", public_outcome_and_time); stop

append(kind, data):
    validate schema, privacy, size and remaining budget
    serialize ONE complete line with the next serial
    write and flush; report any storage failure
    increment next_serial only for a written record
```

Capture private-to-public transitions at the engine boundary so an object
that leaves and returns between snapshots cannot retain a hidden identity
link. Decide `was` there too, where the move itself is known — from a public
zone to a public zone, a card and not a token — never from what two
snapshots look like: the same name appearing as another disappears proves
nothing. Number a pile's `order` from a counter that only grows, not from
positions in a list, so that a card leaving the pile changes no other row.
Tell `life` from the one place the engine changes a life total outside
damage, and pass the cause along from where a cost is paid.
Keep copied values, not live engine objects. The recorder MUST NOT
consume gameplay RNG, change rules state, affect turn decisions or record
speculative search. Recording errors should stop recording visibly, not alter
the duel or manufacture a result. Use independent randomness for archive IDs.

Before recording a reveal, determine its audience explicitly. A boolean
"visible to the local player" is insufficient. Cards that become public
together, such as a revealed hand, are listed and given handles in a public
order (by name), never in the order they reached the hand: that order tells
which card was drawn or searched for when. A library's top card shown face up
gets a new handle after any shuffle or change of the top, even if the same
card comes back. For online play, the referee
can distribute one neutral file to both seats; each may save it independently.
Transport authentication, chunking, storage paths and UI are outside MPN.
Do not merge two seat-private logs and call the union public.

## 9. Implementing a reader

Validate version, required headers, size limits, record numbering and payloads
before presenting an archive as valid. Parse structured data; never use `eval`,
execute replay commands, load script paths from metadata, or fetch resources
automatically from names/printing fields. Escape all displayed text for your
UI toolkit. Do not trust a name/comment as a filename or markup fragment.

```text
read(bytes):
    enforce byte limit; decode UTF-8 strictly
    parse headers and consecutive records with a JSON parser
    validate version, schemas, identities and terminal ordering
    require first record to contain every initial-state section
    state = {}
    for record in order:
        if record.kind == state: state = apply(state, record.payload)
        expose immutable observation and annotation to viewer
    outcome = recorded result, otherwise unknown
```

A reader that also reads older records normalizes them as it reads, in one
place, so that the rest of it handles one state model:

```text
normalize(state_patch) for a record whose Notation is MPN/0.1 or MPN/0.2:
    for each player row:
        row.counters = {"poison": row.poison} if row.poison > 0 else {}
        delete row.poison
    for each object row with zone == "phased_out":
        row.zone = "battlefield"; row.phased_out = true
```

A minimal viewer shows names, life, counters, hand/library counts, public objects,
stack, combat and the chronological captions. It can offer first/previous/next/
last and seek without simulating Magic. Missing artwork or unrecognized card
names are not parse errors. A richer reader may use an optional local database
for pictures, but recorded facts take precedence over current database rules
text or characteristics. Public recording is not a licence to reconstruct
unknown hidden information from a player's later choices.

A graphical reader can reuse its engine's card widgets without executing
game actions. Apply snapshots to detached display values, not live rules
objects. Damage events annotate the history; do not apply them again to life
totals already supplied by a `state` record. Seeking backward must clear
later card previews, attachments and inspection windows. Unknown combat
decisions, prevention effects and other absent details MUST NOT be invented.
Recorded attackers, blocking pairs and marked damage suffice for a useful
combat picture without reconstructing a full damage-assignment interface.

## 10. Limits, errors and trust

These are MPN 0.3's interoperability limits, chosen to match the prototype's
bounded reader; they are 0.2's, which were 0.1's with the live-object limit added. Writers MUST
stay within them or stop with a visible warning.
Readers MAY impose smaller resource budgets if they report the limitation
clearly instead of presenting a silently truncated history.

| Limit | Value |
|---|---|
| Whole file | 33,554,432 UTF-8 bytes (32 MiB), including comments and newlines. |
| Physical line | 1,048,576 UTF-8 bytes (1 MiB), excluding its line terminator. |
| Numbered records | 100,000. |
| Decoded JSON string value | 8,192 Unicode code points. |
| Decoded JSON object key | 128 Unicode code points. |
| Entries per JSON array/object | 4,096; also applies to the collected header object. |
| JSON depth | At most 12 edges from payload/header-map root to any value, including scalar leaves. |
| State integers | Absolute value at most 1,000,000; counts, damage and `order` nonnegative; seats only 0/1. |
| Live public objects | 8,192 at once: the objects in the public state after any patch. |

For portability, writers SHOULD keep event counts/amounts, X/mode and game
numbers within the same million-value numeric bound, with mode allowed to
use an implementation-specific negative sentinel. IDs instead use the signed
64-bit suffix bound in section 4. Unknown metadata numbers must be finite;
large exact identifiers belong in strings, not floating-point JSON numbers.

A file that ends between records can be a valid incomplete history. A
truncated/malformed record must fail validation; do not silently repair JSON
or skip a numbered line. An explicit recovery tool MAY save a valid prefix
to a **different file**, reporting which tail was dropped and preserving the
original. Never invent a result during recovery. Line flushing reduces lost
history but is not a guarantee against disk failure or a cut mid-write.
A recovery tool SHOULD keep only whole lines, up to the last one that
validates and applies, and mark the end it made, so a reader of the copy
sees that it was recovered: a `comment` that says what was left out, then
`close {"reason":"recording-cut-off"}` — or, when the kept prefix already
ends in a `close`, a `#` line comment instead.

Plain text can be edited. No username, result, hash or shared download proves
the host honest, the player authenticated, or the game legal. Checksums can
detect transfer changes only when compared with a trusted expected checksum.
Signatures and tournament attestations need a separately designed trust layer.
There is no canonical byte serialization for signing in MPN; signing raw bytes
means whitespace or newline changes change the signature.

## 11. Compatibility and extensions

**Versions.** The identifier in `Notation` changes whenever a change would
make an existing reader misread a record: a new event kind, field, zone or
seat model, a stronger coverage promise, or a new meaning for something an
older version already had. Headers are the one place a record may carry
something new without a new identifier, because every reader may ignore an
unknown header (§3). Versions numbered `0.x` are drafts.

**Reading older versions.** A reader of this draft MUST read `MPN/0.2` and
`MPN/0.1` records, with each version's meanings for the differences listed
below. A writer writes only the newest version it implements, and never mixes
versions in one file: an `MPN/0.2` record holds nothing that only 0.3
defines, and an `MPN/0.3` record nothing 0.3 gave up. A strict validator
holds each record to its own version and says which version spells it the
other way.

**Unknown versions.** Readers MUST reject a `Notation` they do not implement,
and SHOULD name it in the message ("This record is MPN/0.4; this program
reads MPN/0.1, MPN/0.2 and MPN/0.3"), as well as unsupported `Visibility`, `Coverage`,
unknown record kinds and unknown state/object/player fields, rather than
silently misrepresenting a newer state model. Preserve unfamiliar public
metadata and descriptive labels. No arbitrary executable extension hooks are
allowed. Claiming to support a draft's syntax does not imply support for a
future version or complete Magic rules coverage.

**What changed from 0.2 to 0.3**, and how a 0.3 reader reads an older record:

| | `MPN/0.2` and `MPN/0.1` | `MPN/0.3` | Reading an older record |
|---|---|---|---|
| The aim | Public observations, with no promise of what a reader can rebuild. | The public state at any serial from the record alone (§1). | As far as its states go; nothing is added to them. |
| A card across zones | No link: equal names prove nothing. | `was` on the new object's row (§4). | No links: every object is a card of its own. |
| A pile's order | Not recorded. | `order` on each row of an ordered pile (§5). | Unreported order. |
| Phasing | A zone: `zone: "phased_out"`. | A status: `zone: "battlefield"` with `phased_out: true`. | `zone: "phased_out"` is read as the battlefield, phased out. |
| A player's counters | Optional `poison` (a count); no other kind. | Required `counters` (an object of counts, any kind). | `poison: n` is read as `counters: {"poison": n}`; absent or 0, `{}`. |
| An attachment | `attached_to` an object handle, or `""`. | Also the seat `P1` or `P2`. | No attachment to a player. |
| The command zone | No such zone. | `zone: "command"`. | None. |
| Life outside damage | Told only by the totals in `state`. | A `life` event with its cause (§6). | A life change without `damage` or `mana_burn` is unexplained. |

A zone, a field or an event kind of the other version is an error in a
record: `poison`, or the zone `phased_out`, in an `MPN/0.3` record; `was`,
`order`, `phased_out`, a player's `counters`, the zone `command`, a seat in
`attached_to` or a `life` event in an `MPN/0.2` or `MPN/0.1` record.

**What changed from 0.1 to 0.2:**

| | `MPN/0.1` | `MPN/0.2` |
|---|---|---|
| `leave` / `die` `object` | The object's handle; a writer could give the new handle a public destination had just allocated (stack to graveyard, battlefield to exile). | Always the handle the object had in the zone it left (§4). |
| Stack row `x` / `mode` | Absent means unreported, but a writer could write `0` for "none". | Written only for a spell or ability that has an X, or is modal. |
| Live public objects | No limit beyond the collection limits. | At most 8,192 at once (§10). |
| Handle suffixes | Up to 2^63−1. | The same, stated so that readers accept all 19 digits. |

The rest of the format, the event vocabulary and the state model are the
same. The privacy rules of §8 for revealed hands and a shown library top are
clarifications that apply to every version.

Adding a typed event, required field, zone, seat model, or stronger coverage
promise requires a new version and says, as above, how older records are
read. Do not emit an event under a version that does not define it. A
`comment` may describe an unsupported public action in prose, but it MUST NOT
be presented as a typed, machine-replayable event. Optional metadata must not
change patch semantics.

Useful later work includes explicit targets
and mode descriptions, damage-packet identity/simultaneity, public costs and
resolution choices, replacement/prevention order, complete public effects,
coin-flip outcomes, a typed event for a counter put on or paid by a player,
sub-battles and multiplayer. None requires
publishing private hands or RNG. Even a complete public history would remain
distinct from a private saved-game/resumption format.

## 12. Conformance checklist

Use the supplied examples as positive fixtures and the records in
`mpn-examples/invalid/` as negative ones (each says in its first line what is
wrong with it), then test these boundaries:

| Test | Required behavior |
|---|---|
| Unicode name, quotes and an escaped newline | One intact JSON string, no injected record. |
| CRLF or no final newline after complete JSON | Same parsed history. |
| Duplicate header/JSON key, missing initial section, serial gap | Reject in strict validation. |
| Unknown version/kind/zone, invalid seat or reference syntax | Reject, not guessed compatibility; name an unknown version. |
| An `MPN/0.1` or `MPN/0.2` record read by a 0.3 reader | Read, with its own meanings; its `phased_out` zone and `poison` brought to 0.3's shape (§11). |
| An `MPN/0.3` record with `poison` or the zone `phased_out`; an older record with `was`, `order`, `phased_out`, a player's `counters`, the zone `command`, a seat in `attached_to` or a `life` event | Reject; a strict validator names the other version's spelling. |
| More live public objects than §10 allows | Explicit bounded failure. |
| A hand revealed after draws and searches | Cards listed in a public order (by name), not in hand order. |
| Partial `players` array or partial object upsert | Reject; these are replacement rows/sections. |
| Empty `objects` vs explicit `removed` | First retains objects; second removes specified objects. |
| Same-name cards, control change, phasing, zone change | Distinct handles; keep on control/phasing, renew on zone change. |
| A card cast, resolved and put into a graveyard | Three handles, each `was` the one before; the chain ends at the stack. |
| A permanent phases out and in | The same handle on the `battlefield` throughout; `phased_out` set, then gone; in no combat while out. |
| `phased_out: true` on a row that is not on the battlefield | Reject. |
| `was` naming a live handle, its own row, or a handle never public; two rows naming one handle; a row whose `was` changes | Reject in strict validation (a reader refuses the first two). |
| `was` on a `hand` or `library` row, a token or a masked face-down row, or naming one | Reject in strict validation. |
| Two objects of one owner's pile with the same `order`; a pile with `order` on only some rows; `order` on a `battlefield`, `stack`, `hand` or `library` row | Reject (the first by every reader, the others in strict validation). |
| A graveyard after several cards arrive and one leaves | Sorted by `order`, the pile as it lies; the card that left changed no other row. |
| An Aura on a player | `attached_to` is `P1` or `P2`; any other non-handle value is rejected. |
| A player's counters of several kinds | All in `counters`; a negative or fractional count is rejected. |
| Life gained, lost without damage, and paid | One `life` each, with `gain`, `loss` or `payment`; none for damage or mana burn. |
| `life` with a `change` of 0, or without its `player` | Reject. |
| The fold at serial N against the producer's own public table at that moment | The same in every field §5 defines. |
| Public card enters a hidden zone and later returns | Retire old handle; do not link hidden lifetime: no `was`. |
| Hidden round trip between observations | Still retire the old handle. |
| Change only hidden cards/order/seed/internal IDs | Public output unchanged for the same public facts (excluding independent metadata IDs/times). |
| Private look, omniscient UI, search branch, rejected action | No private/speculative facts recorded. |
| Face-down object | No printed identity, set, text or characteristic leakage. |
| Public reveal ends | Historical reveal remains; current hidden identity disappears. |
| Life state update plus `damage` annotation | Life changes once, not twice. |
| Backwards seek and forward playback | Same states as a fresh fold from record 1. |
| `close` without result or clean EOF without result | Outcome unknown. |
| Records after `close`, or gameplay after `result` | Reject. |
| Cut mid-JSON, excessive line/file/depth/collection | Explicit bounded failure, not partial success. |
| Leading byte-order mark, serial `01` or `+1`, two spaces between a line's parts | Reject in strict validation (a reader MAY take surrounding spaces). |
| Handle upserted after its removal, stack handle that returns, reference to a never-public handle | Reject in strict validation. |
| Last line cut off without its line feed | Explicit failure; recovery only to another file, marked, never a result (§10). |
| Recording enabled vs disabled | Same gameplay and gameplay RNG state. |

Also test historical references after removal, optional-field deletion on
upsert, counter dictionaries, stack order, multiple blockers, missing artwork,
stale target references, and storage failure. Cross-engine testing should
compare the reconstructed public observations and declared coverage, not
require identical event granularity or byte-for-byte files from different
engines.

## 13. Reference implementation and gaps

The ShandalarGodot prototype is a useful interoperability target, not a full
conformance oracle. `engine/records/mpn_codec.gd` parses and applies patches;
`engine/records/mpn_recorder.gd` produces neutral observations;
`game/records/mpn_archive.gd` adds metadata and storage. Its reader uses the
algorithms above without invoking the game engine. The examples alongside
this document are checked against that parser. `engine/records/mpn_move_list.gd`
renders a record as a move list for people, as
[`mpn-move-list.md`](mpn-move-list.md) defines it; a brief for bringing MPN to
another engine is [`mpn-agent-brief.md`](mpn-agent-brief.md). Since 24 October
2026 its writer names a card that left play out of sight (a token ceasing, a
card returned to a hand) in the `leave` and `die` events by the handle the
card had (§4's historical handles); earlier records omit `object` there.
From 4 December 2026 it wrote `MPN/0.2`: `leave` and `die` name the handle
the card had for every destination, `x` and `mode` appear only where a spell
has them, a revealed hand is in name order, a shown library top gets a new
handle after a shuffle, a Shahrazad sub-battle is marked by two `comment`
events in the outer record, and the headers `X.ShandalarGodot.*` name the
opening's rules (§3's custom keys; see the player guide). Since 17 December
2026 its `combat` names only creatures in play and has a pair for every
attacker a creature blocks (§5), a `block` names the blocking player, and a
band is told in a `comment` right after its `attack` ("Benalish Hero and
Grizzly Bears attack as a band.").

Since 22 December 2026 it writes `MPN/0.3`. `was` is on a card that moved
between the battlefield, the stack, a graveyard, exile and the ante in
public, a spell that resolved included — never into or out of a hand or a
library, never for a token, a copy of a spell or a masked face-down card.
Every graveyard card has its `order`: the number it got as it arrived, kept
until it leaves. Phasing is `phased_out` on a battlefield row. A player's
poison is in `counters`. A `life` event tells each gain, loss and payment
outside damage and mana burn; `payment` is said where the engine pays life
as a cost (an ability's or a spell's cost, an alternative cost, a blocking
cost, life turned into mana), and life a card's own effect has a player pay
reads `loss`. A `damage` dealt by a spell as it resolves names, as its
`source`, the handle the spell had on the stack: the state before has
removed that handle (a resolving spell is in no zone a record lists), and
an annotation may name a handle that has left (§5); before, such a `source`
was `""`. The 1997 game has no command zone, no Aura on a player and no
player counter but poison, so its writer never writes `command`, a seat in
`attached_to` or another counter; the four hand-written examples show
those. Its reader reads `MPN/0.1`, `MPN/0.2` and `MPN/0.3`, each by its own
fields, and brings an older record's states to 0.3's shape in one place as
it reads them (`MpnCodec.normalize_patch`: §9), so its table, its player and
its move list see one state model. On its table a phased-out permanent
stands as the duel shows one, and is in no combat whatever a record's
`combat` lists; a pile whose rows all carry `order` lies by it; a player's
counters other than poison and an
Aura on a player are said under the player's name; a command-zone object is
listed with that seat's public cards.

Its reader is lenient where this draft lets a reader be, and on purpose, so
that the game's records of every version keep opening: it does not reject
duplicate object keys or JSON the strict grammar does not have (a comma
before a closing bracket, `01`, a raw control character in a string), takes
a serial with a sign or leading zero and more whitespace/header-key forms,
does not check timestamps, most annotation schemas, every optional
object/stack field, counter values or the lifetimes of handles, takes
negative marked `damage`, measures a line after trimming it and skipping
comments, and passes over a leading byte-order mark. Passing the reader is
therefore weaker than passing this draft's strict checks. Of what 0.3 adds
it keeps what a fold rests on: each version's own fields, zones and event
kinds (and no seat in an older record's `attached_to`), a `phased_out` that
is a boolean on a battlefield row, an `order`
that is a count and is not held twice in one pile, a `was` that is a handle
and names neither its own row nor an object still in the public state, and
a `life` with its player and a change that is not 0.

Since 18 December 2026 the implementation has a **strict validator** beside
it, `engine/records/mpn_validator.gd` (`MpnValidator.validate_bytes`), which
closes those gaps. It rejects duplicate header and JSON object keys and JSON
outside RFC 8259; a serial that is not plain digits; anything but one space
between a line's parts; a header key outside §2's form; timestamps outside
§3's form (`Z` or a numeric offset, on a real date); any annotation field
§6 does not define or types otherwise; optional object and stack fields of
the wrong type; negative or fractional counters and negative marked
`damage`; a handle both removed and upserted in one patch, a `removed`
entry or stack handle given twice, a handle upserted after its removal, a
stack handle that returns, and a reference to a handle never public in the
record; and a leading byte-order mark. For `MPN/0.3` it holds each version
to its own fields and says which version has the other spelling, and checks
all of §4's and §5's rules for `was` (a handle public earlier and no longer
live, named once, kept by its row, never across a hand, a library, a token
or a masked face-down card), for `order` (a count, unique in its pile, the
pile ordered whole or not at all, only in a graveyard, exile, the ante or
the command zone), for `phased_out`, a seat in `attached_to`, a player's
`counters` and the `life` event; it warns when a combat names a phased-out
object, whichever of the two a state wrote last. It also keeps every limit the
game's reader keeps, so a record it calls valid is one the game opens: a
header key, like every decoded JSON object key, is at most 128 characters
(§10), and an `MPN/0.1` record, which set no bound of its own (§11), may
hold at most 8,192 public objects at once, as later versions may. It measures
every physical line, comments included, before anything is trimmed. It returns every problem
with its line, and warns without rejecting where this draft says a
validator SHOULD warn or a writer SHOULD NOT: spaces around a line, the
removal of an absent handle, a current combat or attachment that names an
object no longer in the public state, a new handle not numbered above the
earlier ones, counts past §10's numeric bound. It does not check what only
a rules engine knows (whether a stack item with `x` or `mode` has one,
which handle a `leave` names) or a masked face-down card's placeholders,
and it takes an integer written `2.0` (§2). The game holds a file from
elsewhere to it — Open MPN…, the browser's import, each game of a match
file — and so does `tools/mpn_check.sh`, whose `--repair` writes a cut
recording's valid prefix to a new file as §10 describes; Past Games offers
the same repair for one of the player's own recordings whose last line was
cut. Neither the reader nor the validator certifies privacy or legal play.
Its writer enforces file/record budgets but does not prevalidate every
schema/line/collection bound before writing.

The recorder follows existing coarse state callbacks and selected typed
events. It does not capture every public choice, cost, pass, mana-production
fast path, replacement order or temporary effect. It detects observed hidden
intervals and common zone/lifetime changes, but an unobserved hidden round
trip is not a general guaranteed boundary. Its `was` rests on the same
observations: it links an object only to the handle the card had at the
observation just before, or to a spell it saw leave the stack to resolve
and the engine kept there until it landed. Every engine move into a hand or
a library tells the table as it ends, so the recorder sees the card hidden
before it can come back; and no link is written into or out of those zones
whatever was observed. It does not tell why a player's counters changed. LAN recording starts after the
opening deal; it records counts rather than inventing the missing draws.
`definition_set` identifies the definition source, `rules_text` contains that
definition's text, and keyword/mode values are producer-specific. Tournament
games currently do not carry a shared tournament-series grouping.

These are documented implementation gaps, not permission for new producers
to weaken the public-information boundary or claim complete replay. This
specification does not change the wire version or silently upgrade the
prototype's coverage. An independent implementation should publish its own
coverage limitations and strict-validation behavior just as explicitly.
