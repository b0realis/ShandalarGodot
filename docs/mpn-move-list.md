# The MPN move list — a readable rendering of an MPN record

Status: **draft**, 24 October 2026; revised 17 December 2026 and 22 December
2026. This is the move list of [MPN 0.3](mpn-specification.md): it reads MPN
0.1, MPN 0.2 and MPN 0.3 records alike (`[Notation "MPN/0.1"]`,
`[Notation "MPN/0.2"]`, `[Notation "MPN/0.3"]`), and one record renders to
one text whichever version it is.

**Corrected later on 22 December 2026**, twice. The kinds of a player's
counters one patch changes are told on one line, as a list
([section 8](#8-phasing-and-a-players-counters)); a line a kind let a
record of thousands of kinds make millions of lines. And a card that leaves
play while a stack entry resolves is marked on **that entry's own line** —
the spell's or the ability's — not on whatever line came last
([section 3](#3-reading-the-record), the entry resolving;
[section 6](#6-cards-leaving-play)); damage that names no source is told
there too, and a life never stands above a later one of the same player
([section 7](#7-lives)). `Fireball X=1 → Savannah Lions †` with
`City of Brass deals 1 → A 19` under it, where the Lions' death had stood
on the City's line.

**What changed from the 17 December rules** (MPN 0.3; the comments of
another implementer, issue 1 of MPN's repository). A card named on a line
carries its **handle** when its name alone would not say which card:
`Disintegrate X=5 → Ironroot Treefolk [o24]`
([section 5](#5-which-card-handles)). Every **step** has a label of its own:
combat's six no longer share `combat`, and `end` and `cleanup` are apart
([section 9](#9-turns-steps-and-lines)). A **life payment** reads as one,
`pays 2 → W 18`, by the new `life` event ([section 7](#7-lives)). A
permanent **phasing** out or in and a **player's counters** changing are
told ([section 8](#8-phasing-and-a-players-counters)). A spell aimed at a
spell names it (it was `?`), a card put into play attached tells its host,
a card is marked once however many events tell it gone, a death with no
recorded damage is told under its own step unless the latest line is the
fight that names it, and damage with no source that follows a life line is
told on a line of its own (its life was lost). The symbols table has seven new rows and one changed
(`⇥`); every example move list changed, and five MPN 0.3 pairs are new
([section 11](#11-conformance-the-examples)).

An MPN record is written for programs: numbered events with JSON payloads and
snapshots of the public table. The **move list** is the same game told for
people, as a chess game is told in its move list:

```text
Turn 3 · White Wizard
  main 1   Plains
           Holy Strength → Savannah Lions ×2
  attack   ⚔ Savannah Lions → B 16
```

The move list is a **reading** of a record, not a second file format: it is
made from the record alone, needs no rules engine and no card database, and
adds nothing the record does not say. It names only public information,
since the record holds nothing else. This document fixes the reading
exactly, so that two implementations render one record to the same text,
byte for byte; [the worked examples](#11-conformance-the-examples) are the
acceptance test.

The reference implementation is `engine/records/mpn_move_list.gd`
(`MpnMoveList.text`) in this project.

## Contents

1. [The text](#1-the-text)
2. [The symbols](#2-the-symbols)
3. [Reading the record](#3-reading-the-record)
4. [Actions](#4-actions)
5. [Which card: handles](#5-which-card-handles)
6. [Cards leaving play](#6-cards-leaving-play)
7. [Lives](#7-lives)
8. [Phasing and a player's counters](#8-phasing-and-a-players-counters)
9. [Turns, steps and lines](#9-turns-steps-and-lines)
10. [What is not told](#10-what-is-not-told)
11. [Conformance: the examples](#11-conformance-the-examples)
12. [Notes for implementers](#12-notes-for-implementers)

## 1. The text

UTF-8, LF line ends, a final LF. In order:

1. **The tags**, chess-style, one a line: `[<P1's tag> "<P1's name>"]`,
   `[<P2's tag> "<P2's name>"]`, `[Date "<first 10 characters of Started>"]`
   (left out when `Started`, cleaned, is shorter), `[Result "<result>"]` —
   the result as the result line writes it (`1-0`, `0-1` or `½-½`), or `*`
   when the record has none. In a tag's value `\` is written `\\` and `"` is
   written `\"`. A blank line.
2. **The symbols**: the line `Symbols`, then one line per entry of
   [section 2](#2-the-symbols) — two spaces, the symbol padded with spaces to
   16 characters, its meaning — then two spaces and
   `Taps, untaps, mana and each turn's first draw are not told.`, and a
   blank line.
3. **The turns**, each a heading line then its lines
   ([section 9](#9-turns-steps-and-lines)).
4. A blank line, then the **result** line: `1-0`, `0-1`, `½-½`, or
   `* (unfinished)` when the record has no `result` event.

**Clean text.** Every value written — names, steps, card names, handles,
counter labels, comments, revealed cards — is taken only when it is a JSON
string or a number; anything else counts as missing (empty). A number is
written as its digits (`-` first when negative) when it is a whole number of
at most 15 digits (−999,999,999,999,999 to 999,999,999,999,999): `5.0` is
written `5`. Any other number — a fraction, or a larger one — counts as
missing. Then, in this order:

1. every code point U+0000–U+001F, U+007F–U+009F (the C0 and C1 controls and
   DEL, U+0085 among them), U+2028 and U+2029 becomes a space (U+0020);
2. every code point U+202A–U+202E and U+2066–U+2069 (the bidirectional
   embeddings, overrides and isolates) is removed;
3. spaces (U+0020) are trimmed from both ends. (After step 1 no other code
   point up to U+0020 is left, so this is trimming every code point up to
   U+0020, as Godot's `strip_edges` does.)

A line break in a record can never start a line of the move list, and no
text in it can reverse the order of what follows it on screen.

**Names.** A *name* is a card's name (a row's `name`, a stack entry's
`name`, a revealed card, a handle written in place of a name or in
brackets), a player's name, a counter's label, or a step the reader does not
know ([section 9](#9-turns-steps-and-lines)). A name is clean text, then
**clipped**: one longer than 64 characters is written as its first 63
characters and `…` (U+2026). Comments are not names and are written whole.

**Lists.** A list of names — an attack's attackers, a block's blockers, a
spell's targets, the revealed cards, the cards of one mark, the cards
phasing together, the kinds of a player's counters one patch changed —
writes at most 32 entries. A longer list writes its first
32 entries, then one more entry `… +<n>` (U+2026, a space, a plus sign), `n`
being the number of names left out. In a [counted](#counted-names) list an
entry is a run (`Goblin ×3` is one entry), and a run left out counts all its
names: `⚔ Goblin ×3, …, Elf, … +7`. A card written with its handle
([section 5](#5-which-card-handles)) is an entry as any other: `Goblin [o3]`.
Real names and lists are far below both limits; they keep a hostile record
from multiplying one long name through thousands of handles.

**The whole list.** The action lines' words (a line counted `×n` once) add
up to at most 4,000,000 characters. The line that would pass that is not
written; in its place, with no step, comes
`… the move list stops here: it is longer than 4,000,000 characters.`, and
nothing more is told but the result. A real game's move list is far shorter.

**The players' tags.** For each player's name (`Player.P1` / `Player.P2`, a
name as above): its first letter — the first character with an upper case
and a lower case — upper-cased. When either name has no letter, or the two
letters are the same, the tags are `P1` and `P2`, and every turn heading
then adds the seat: `Turn 3 · Great Druid (P2)`.

Padding, clipping and counting count characters (Unicode code points), not
bytes.

## 2. The symbols

Every move list opens with this table, in this order, word for word:

| Symbol | Meaning |
|---|---|
| `Plains` | a land played |
| `Savannah Lions` | a spell cast (it resolved unless told otherwise) |
| `→` | its targets; after damage, the life the player has left (→ B 12) |
| `uses` | an activated ability (uses Prodigal Sorcerer → B) |
| `X=5` | the X a spell was cast with |
| `[o12]` | which of several cards of one name: its handle, also told where it arrived |
| `⚔` | attacks; "Wall blocks Knight" a block |
| `combat` | the beginning of combat; attack and block are its two declare steps |
| `strike` | the first-strike damage step; damage is the combat damage step |
| `cmbt end` | the end of combat step |
| `Egg deals 2` | damage from a permanent or a trigger, not a spell |
| `†` | died, or went to its owner's graveyard |
| `✕` | exiled (removed from the game) |
| `↩` | returned to its owner's hand |
| `↧` | put into a library |
| `⇥` | left play another way: out of sight (a hand, a library), another zone, a token gone |
| `+Serra Angel` | put into play without being cast or played |
| `phases out` | a permanent phased out; "phases in": it is back |
| `W +4 → 24` | a life change no damage tells (a gain, a loss) |
| `pays 2 → W 18` | life paid as a cost |
| `burns 1 → W 19` | mana burn: life lost for mana left unused |
| `B poison 3` | a player's counters of one kind, after they changed |
| `#` | the life that ended the game, as chess's mate |
| `×2` | two of one name (⚔ Goblin ×2), or the same line twice in a row |
| `[B]` | an action by the player whose turn it is not |
| `{…}` | a comment written in the record |
| `—` | a turn in which nothing public happened |

The symbols are written as shown, whatever the players' tags. The rows new
with MPN 0.3 are `[o12]`, `combat`, `strike`, `cmbt end`, `phases out`,
`pays 2 → W 18` and `B poison 3`; the meaning of `⇥` now names the other
zones (the ante, the command zone) that have no mark of their own.

## 3. Reading the record

Read the records in order. A field of the wrong JSON type reads as missing
(a handle that is not a string is no handle, a count that is not a number
is the default); nothing in a record that parses is an error. The reading
never looks at the record's `Notation`: a field a version does not have is
simply never there.

**Numbers.** A number the reading uses — a `turn`, `active`, `life`,
`count`, `amount`, `change`, a counter's count, a stack entry's `x`, a row's
`controller` — is a JSON number (anything else is missing). It is first
clamped to its range, then its fraction dropped (toward zero): `turn`,
`life` and `change` −1,000,000 to 1,000,000; `active` 0 to 1; `count`,
`amount`, `x` and a counter's count 0 to 1,000,000. A `controller` names a
seat only when it is then 0 or 1.

**A row's zone** is its `zone`, cleaned — but `phased_out` reads as
`battlefield`: MPN 0.1 and 0.2 wrote a phased-out permanent in a zone of
that name, MPN 0.3 writes it on the battlefield with the status
`phased_out: true`, and the two read the same. A row is **phased out** when
its `phased_out` is the boolean `true` or its `zone`, cleaned, is
`phased_out`.

Keep:

- **the table**: the public objects by handle, folded from `state` patches
  as MPN §5 and §7 fold them: `removed` deletes handles, then each row of
  `objects` replaces whole the row with its `id`;
- **a history**: every row a `removed` deleted, by handle, kept for its name
  (MPN §7 allows a reader this "separate historical lookup");
- **which card** ([section 5](#5-which-card-handles)): the number of state
  patches read so far (the **moment**); for every handle its **key** — its
  row's zone and its name as written — and the moment it got that key; for
  every key, how many rows of the table have it; and for every handle a
  `removed` deleted, how many rows had its key just before that patch, and
  that moment (the patch's number less one);
- **the links** (MPN 0.3): for every row with a `was` that is a non-empty
  string, that the handle `was` names became this row's handle (the latest
  row wins);
- **the permanents just removed**: the names of the rows of zone
  `battlefield` the latest non-empty `removed` deleted, in order;
- **the arrivals**: the rows the patch with the latest non-empty `removed`
  added — rows whose handle was not in the table after that patch's
  removals — by name, in the patch's order ([section 6](#6-cards-leaving-play));
- **the stack entries** by their `source` handle (the latest seen wins); an
  entry whose `source` is missing or `""` is not kept so; and by their own
  `id` (the latest seen wins), with the ids of the latest `stack` array —
  **the stack now** — and how many entries of it have each name as written
  (an id that array holds twice counts once);
- **the entry resolving** and **each entry's line** (below);
- **each player's life** as last seen (`players[i].life`, a number);
- **the pending life changes**: per player, `[life before, life after, step]`
  for a change not yet told ([section 7](#7-lives)), in the order they
  became pending;
- **the handles phased out** and **each player's counters** as last seen
  ([section 8](#8-phasing-and-a-players-counters));
- **the active player** (`active`, kept from patch to patch: a patch that
  leaves it out keeps the last one), **the current turn**, **the current
  step** (the last `step`, cleaned) and its label
  ([section 9](#9-turns-steps-and-lines));
- **each card's latest damage**: for every `damage` whose `target` is a
  handle (a string other than `P1` and `P2`), its `source` handle (none when
  missing or `""`), the latest one per target; all forgotten when a turn
  begins or the step changes ([section 6](#6-cards-leaving-play)).

A card's **name** is its row's `name` in the table, else in the history,
else the handle itself — each as a name ([section 1](#1-the-text)) — and
`?` when that leaves nothing, or for no handle. A stack entry's name, by its
`id`, is its `name`, else the id itself, `?` when that leaves nothing.

**A `state` patch**, in this order:

1. `active`, when present, becomes the active player;
2. when `turn` is present (a number) and differs from the current turn's
   number (or no turn has begun): tell the pending life changes ([section 7](#7-lives)),
   then begin that turn with the active player and no lines, forgetting
   every card's latest damage and every entry's line; no entry is
   resolving. When `turn` is absent or the same and `active`
   is present, the current turn's player becomes the active player. (A
   writer may repeat the whole state in every record; only a new number
   begins a turn.)
3. `step`, when present: when it differs from the current step, every
   card's latest damage is forgotten and no entry is resolving (the same
   step repeated keeps both); it
   becomes the current step ([section 9](#9-turns-steps-and-lines));
4. fold `removed` — first note, for every handle it deletes, how many rows
   have its key now and this moment less one; then delete (keeping the
   history and the permanents just removed; when it is not empty, the
   arrivals start over) — then `objects` (each row new to the table an
   arrival, when this patch removed something; each row's key, its link and
   whether it is phased out noted), then tell the phasings
   ([section 8](#8-phasing-and-a-players-counters)); and when `stack` is an
   array, see first whether its top entry left (the entry resolving,
   below), then record its entries by source and by id: they are the stack
   now;
5. for each of the two players, P1 then P2, with a numeric `life`: if a life
   was seen before and this one differs, that player's pending change
   becomes `[the pending "before" if there is one, else the previous life;
   this life; the current step's label]`, keeping its place in the order
   when it was already pending; then remember this life;
6. for each of the two players, P1 then P2, tell the counters that changed
   ([section 8](#8-phasing-and-a-players-counters)).

**Other records**:

- `damage`: to a handle, note its source as that card's latest damage
  (above); to a player, [section 7](#7-lives);
- `mana_burn`, `life`: [section 7](#7-lives);
- `die`, `leave`: [section 6](#6-cards-leaving-play);
- `tap`, `untap`, `mana`, `close`: nothing;
- any other kind: first tell the pending life changes, then
  [section 4](#4-actions); a `land`, `cast`, `activate`, `attack` or `block`
  also ends the resolving (below).

**The entry resolving.** A spell or an ability that resolves leaves the
stack, and what it does — its damage, the cards it removes — follows in the
records after. The reading knows it from the `stack` arrays alone, which
every version has. When a patch's `stack` array holds the ids of the stack
now, in their order, **without the last one** — the top entry left and
nothing else changed — that entry is **resolving**. (Ids as the stack now
keeps them: one the array holds twice counts once, an entry with no `id`
is not counted.) It is resolving until the first of:

- a `stack` array whose ids differ from the stack now in any other way — an
  entry added, two gone at once, one gone from below the top: then no entry
  is resolving (the same ids in the same order change nothing);
- the step changing, or a turn beginning;
- a `land`, `cast`, `activate`, `attack` or `block` event: a player acts,
  so the resolution is over.

**An entry's line** is the item of the current turn that tells that entry:
the `cast` or `activate` item written by it ([section 4](#4-actions): the
entry whose `source` is the event's `object`, when that entry has an `id`;
the latest, should a record have two). An entry with no such item — a
triggered ability — gets its line as it resolves, the first of: a
`… deals` item made while it is resolving whose source is the entry's
`source` ([section 7](#7-lives), rule 3), or the item of marks
[section 6](#6-cards-leaving-play) makes for it. A turn begins with no
entry's line.

Nothing is told before the first turn begins. **The actor** of an event is
its `player` (`"P1"` → 0, `"P2"` → 1, anything else none); every item whose
actor is the player whose turn it is not opens with `[<their tag>] ` —
whatever its event, a `block` too.

## 4. Actions

Each action becomes one **item** in the current step of the current turn.
The items of `land`, `cast`, `activate` and `enter` remember the handle the
event names (its `object`), an `attack`'s item its attackers, and a
`… deals` item ([section 7](#7-lives)) its source: the latest item of the
turn remembering a handle is that handle's **owner** for the turn, which a
player's damage from it is told on ([section 7](#7-lives)). The items of
`discard`, `regenerate` and `block` name cards but remember none: they deal
no damage. A `cast` or an `activate` item is also **the line of its stack
entry** ([section 3](#3-reading-the-record)): what that entry does as it
resolves is marked there.

**Combat lines.** The items of `attack` and `block` are the turn's **combat
lines**. Each names its **fighters**: an attack its attackers; a block its
blocker (a joined block all its blockers) and its attacker, when the event
names one. A card's **combat line** is the latest combat line of the turn
naming its handle: a blocked attacker's is its block, a creature blocking two
attackers has the later block. A card that dies of combat damage is marked
there ([section 6](#6-cards-leaving-play)); a turn begins with none.

Its words — every card they name written as [section 5](#5-which-card-handles)
says, with its handle or without:

| Event | Words |
|---|---|
| `land` | the object, an **arrival** — or, when an item `+<name>` of this turn entered with that object ([`enter`](#4-actions)), that item's words become the land alone (a land seen entering, then played) |
| `cast` | the spell, an **arrival** written by the stack entry's `name` (the entry whose `source` is the event's `object`), else by the object's name; an event with no `object` has no entry, and is `?` |
| `activate` | `uses ` + the event's object as a **card pointed at**, written by the same name (the entry's, else the object's; `?` with no object) |
| … the entry's `x` > 0 | + ` X=<x>`; an absent `x` (MPN 0.2: unreported) or 0 adds nothing, and `mode` is never told |
| … the entry's `targets` | + ` → ` + the targets as a list, joined by `, `. Only the first 32 are read; the rest are counted (`… +<n>`). A target with `player` `P1`/`P2` is that player's tag; else one whose `object` is a non-empty string is that card; else one whose `stack` is a non-empty string is that stack entry, by its name; any other is `?` |
| `attack` | `⚔ ` + the attackers, [counted](#counted-names); none tells nothing |
| `block` | `<blocker> blocks <attacker>` (`?` for no attacker); a block right after a block item of **the same attacker handle** under the same step label, with the same `[<tag>] ` prefix or none, joins it: `<blockers, counted> block <attacker>` (once it has two blockers or more), the attacker read anew at each block that joins; a block with no attacker never joins or is joined; no blocker tells nothing |
| `enter` | a row whose `types` holds `land`: nothing when an item of this turn already names that object (its play), else `+` + the object, an **arrival**, remembered as a land entering. Another row: nothing when it is a spell cast this turn arriving (it crosses that cast off, below), else `+` + the object, an **arrival**, and — when the row's `attached_to` is `P1`/`P2` or another non-empty string — ` → ` + that player's tag or that card |
| `discard` | `discards ` + the object, an **arrival** |
| `draw` | nothing for the turn's first draw — count 1, in the `draw` step, by the active player or no player; else `draws <count>` (default 1) |
| `reveal` | `reveals ` + the strings of `cards`, each a name (`?` when it cleans to nothing), as a list joined by `, `; entries that are not strings are left out (with none, just `reveals`) |
| `regenerate` | `<the object> regenerates` |
| `comment` | `{<text>}` |
| `result` | sets the result: `1-0`, `0-1`, `1/2-1/2` → `½-½` |

**A cast crossed off.** The `enter` of a permanent that is a spell cast this
turn arriving is not told: the permanent's own entry would repeat the cast.
The spell is a `cast` item of this turn, written by a stack entry's name,
that name being the entering row's name, and not yet crossed off:

- when the entering row says a `was` (MPN 0.3: a non-empty string), the one
  whose `object` is that handle — and no other: a card that came from
  somewhere else (a graveyard) is no spell arriving, whatever was cast;
- when the row says none, the latest such item.

With no such item the `enter` is told. The item found is crossed off, and
now also has the permanent's handle ([section 5](#5-which-card-handles),
arrivals).

### Counted names

A list of names is written in order with each run of equal neighbours — equal
as written, handle and all — as `<name> ×<n>`: `["Wall", "Wall", "Ogre"]` →
`Wall ×2, Ogre`. Each run is one entry of the [list](#1-the-text).

## 5. Which card: handles

Two cards of one name read the same. A line that points at one of them
says which by its **handle** — the `id` the record gives the object — in
square brackets after the name, one space before: `Ironroot Treefolk [o24]`.
It does so exactly when the name alone would not say which card: another
card of that name is in the same zone at that moment, and the line does not
name them all. A card alone of its name carries none; so most lines read as
they always did.

```text
Turn 12 · Red Wizard
  main 1   Mountain
           Disintegrate X=5 → Ironroot Treefolk [o24]
           [G] Giant Growth → Ironroot Treefolk [o24]
```

**The handle as written** is the handle as a name ([section 1](#1-the-text):
cleaned, clipped; `?` when that leaves nothing): `[o24]`.

**A card pointed at** is a card that was there before the line: a target,
an attacker, a blocker, the attacker a block names, an ability's source, the
source of a `… deals` line, a card regenerating, the host of a card put into
play attached, a card leaving play ([section 6](#6-cards-leaving-play)), a
card phasing ([section 8](#8-phasing-and-a-players-counters)). Each is read
with:

- its **name** as written, and its **handle** (a card named by no handle —
  an old record's `leave` — has no more than its name and never carries
  one);
- its **key**: the zone and the name of its row. Two cards are *of one name*
  when their keys are equal: the same zone ([section 3](#3-reading-the-record):
  a phased-out permanent is on the battlefield) and the same name as
  written, whoever controls them. A handle the record never showed a row for
  has no key, and so no handle is written after it: its name is the handle
  itself;
- its **moment**: now — the table as the patches before this event left it
  — when the table holds the handle; for a handle the table no longer holds
  (MPN 0.2 and 0.3 name a card that left play by the handle it had there),
  the moment just before the patch that removed it;
- its **count**: how many rows of the table had its key at that moment,
  itself among them; and **since** which moment it has had its key.

A stack entry a spell is aimed at is read the same way by the stack now: its
key is its name as written, its count the entries of the stack now with that
name, its handle its `id` (`s2`); an entry that is not on the stack now has
no key.

**In one list** — an attack's attackers; the blockers of one block item; the
targets read of one spell or ability; the cards of one mark on one item
([section 6](#6-cards-leaving-play)); the cards phasing out, or in, by one
patch; or a card on its own, a list of one — take the cards of each key
together, in the list's order, each handle once (as it is first named).
They are **all of them** when

1. their number is the count of the first of them, and
2. each of them had the key at the first one's moment: it has had it since
   that moment or before, and its own moment is not earlier.

Cards that are all of them are written by their names alone, and so are
counted where the list is counted: `⚔ Goblin ×3` when every Goblin in play
attacks, `† Goblin Balloon Brigade ×2` when both died on that line. In any
other case **each** of them carries its handle: `⚔ Goblin [o1], Goblin [o3]`
when two of three attack, `Gray Ogre blocks Ironroot Treefolk [o24]` when
another Treefolk is in play. One handle named twice is one card: `⚔ Goblin
[o2] ×2`.

A spell's targets are read 32 at most ([section 4](#4-actions)): a card
among the targets left out is not in the list.

**A name that ends with `]`** always carries its handle, whatever its key
and count, when it has one: the last `[…]` after a card's name is then the
card's own handle, never part of a name made to look like one
(`Treefolk [o30] [o24]` is the card `o24`).

**Arrivals.** A card that arrives on its line — a land played, a spell
cast, a card put into play (`+`), a card discarded — is no question of
which: it is the one that came. It is written by its name alone, however
many of its name are there (`Forest`, never `Forest [o17]` for a land
played). But a reader who later meets `Ironroot Treefolk [o24]` must be able
to find that card's line. So a handle is **told** when any card pointed at,
anywhere in the move list, is written with it (within its list's 32
entries; the 4,000,000 characters of [section 1](#1-the-text) do not
matter), and an arrival is followed by each of its handles that is told,
each as ` [<handle>]` and each once, in this order:

1. the event's `object` (the land; the spell on the stack; the card put
   into play; the card discarded);
2. for a `cast`, and after an `activate`'s source: the `id` of its stack
   entry (told when a spell aimed at one of two entries of its name:
   `[B] Lightning Bolt [s2] → W`, then `Counterspell → Lightning Bolt [s2]`);
3. for a `cast` crossed off ([section 4](#4-actions)): the handle of the
   permanent that entered — so a creature spell's line tells the handle the
   creature has in play.

An arrival whose name ends with `]` always carries the first of them.

```text
Turn 7 · Green Wizard
  main 1   Forest
           Ironroot Treefolk [o24]
```

**Following one card.** A handle is one object in one zone: a card gets a
new one with each zone change, and the move list names each card by the
handle the record's event names. Within one line the reading joins two
handles of one card twice: a spell and the permanent it became (above), and
a card leaving play and where it went ([section 6](#6-cards-leaving-play)).
It tells no other link. To follow a card through its whole public life —
stack, battlefield, graveyard, back — follow the `was` of its rows in an MPN
0.3 record: each row names the handle the same card had as its previous
public object. A card that passed through a hand or a library has no link,
by MPN's own rule.

## 6. Cards leaving play

`leave` and `die` mark one item of the current turn, the first of:

1. **Combat damage**: when the current step is a **combat damage step**
   (`first_strike_damage` or `combat_damage`), the card has a handle and a
   combat line ([section 4](#4-actions)), and the card's latest damage
   ([section 3](#3-reading-the-record)) came from a **fighter** (a handle one
   of the turn's combat lines names): the card's combat line. In
   `first_strike_damage` the mark is a **first-strike mark**.
2. **An entry resolving** ([section 3](#3-reading-the-record)): its line —
   and for an entry with no line, a new item with empty words, which the
   mark fills and which becomes that entry's line, so all a trigger removes
   is told together.
3. **The latest item** of the current turn, when it is not a life change of
   its own line, a payment, a phasing or a player's counters, and
   - it is in the current step; or
   - the current step is one of combat's six
     ([section 9](#9-turns-steps-and-lines)) and it is a combat line that
     names the card, whatever step it stands under;

   and, in a combat step, it is not a `comment` item, not a `regenerate`
   item, and not a combat line that does not name the card. (A combat line
   names a card by its handle: a card with none is never named.)
4. Otherwise a new item with empty words, which the mark fills (`† Bog Imp`).

So a card that dies of combat damage is told on the line of its own fight:
a blocker or a blocked attacker on its block, an attacker no block names on
its attack — not on the combat's last line, and not on a pump cast between
the blocks and the damage. A card a spell or an ability removed (its latest
damage came from no fighter: Lightning Bolt in the damage step, Pestilence)
is told on **that spell's or ability's own line**, whatever was told
between its cast and its resolution — a land's trigger, a spell cast in
answer:

```text
  main 1   Fireball X=1 → Savannah Lions †; † Spirit Link
           City of Brass deals 1 → A 19
```

The Aura falling with its creature is told there too: the Fireball is
still the entry resolving. A triggered ability's line is the `… deals` line
its damage to a player made, else a line of its own (`† Grizzly Bears`).
Every mark is treated alike — `†`, `✕`, `↩`, `↧`, `⇥`. With no entry
resolving — after a player acted, in another step, a card no entry removed
— rules 3 and 4 hold as they always did: the line just before it in the
same step, or a line of its own (`† Lure`). The rule reads the stack, not
the damage: an MPN 0.1 or 0.2 record, whose resolving spell's damage names
no source, is marked the same.

- **The card**: the event's `object`, a card pointed at
  ([section 5](#5-which-card-handles)); when it has none, the first of the
  permanents just removed, by its name alone (a `die` without an object
  crosses it off). With neither, nothing is told.
- **Where it went**, for a card with a handle, found once per handle (a
  `leave` and a `die` of one handle find the same):
  - a handle in the table: the zone of its row (an MPN 0.1 record could
    name the handle a card got in its public destination);
  - a handle the table no longer holds (MPN 0.2 and 0.3 always name the
    handle the card had in play, which the state before the event has
    removed; 0.1 named one so for a card gone out of sight): the row the
    links say it became (MPN 0.3's `was`), when the table or the history
    has that row — its zone is where the card went; else, among **the
    arrivals** of its name that say no `was` of their own, the first one no
    other card has had, one off the battlefield before one on it; that
    arrival is the card's, and its row's zone is where the card went. No
    such row: nowhere public. A row found either way is had by that card
    only, as is the row of a handle in the table.
- **The mark** of a `die`: `†`. Of a `leave`, by where it went: `graveyard`
  `†`, `exile` `✕`, `hand` `↩`, `library` `↧`, `battlefield` nothing at all
  (it is back in play — or still there: a permanent phasing out does not
  leave); nowhere public, or any other zone (`ante`, `stack`, `command`, or
  one the reader does not know): `⇥`.
- **A card is marked once.** An item that already marks the event's handle
  is not marked again by another `leave` or `die` of it — but a `die` of a
  card it marks `⇥` takes that mark away and marks the card `†` anew, last.
  For a card named by no handle the 17 December rules hold, by its name
  among the item's marks of cards with no handle: a `die` replaces the
  first `⇥` of that name, and a `die` of a name the item already marks `†`
  is not told twice (a first-strike `†` and another `†` count apart).

**Writing the marks** on an item, by **group** in the order first met — a
group is a mark (`†`), or a mark's first-strike marks (`first strike †`);
its cards are one list ([section 5](#5-which-card-handles)), counted.

**The card the words end with.** An item's words end with a card when the
last thing they write is that card: a land played; a spell cast with no X
and no targets (its handles: all an arrival has,
[section 5](#5-which-card-handles)); the last target written, when it is a card or a stack entry and
no `… +<n>` follows; an ability's source, with no X and no targets; the last
attacker, when it is written alone (no `×<n>`, no `… +<n>` after); the
attacker of a block; a card put into play, or its host; a card discarded.
The first group that is not a first-strike group and holds **that card**
takes it: the mark follows the words after one space (`Lightning Bolt →
White Knight †`) and the card is left out of the group's names, though still
one of the group's list. A card of the group is that card when

- its handle is one of that card's handles; or
- it was named by no handle, or by a handle the table held at its event (an
  MPN 0.1 record's), and its name is that card's name, and the words write
  that card without a handle of [section 5](#5-which-card-handles)'s
  pointing (an arrival's handles do not count).

Only the first such card of the first such group is taken. Every group's
remaining cards then follow, each group as `<mark> <its names>` or
`first strike <mark> <its names>`, after `; ` (`Giant Growth → Timber
Wolves; † Prismatic Dragon`, `Benalish Hero blocks White Knight; first
strike † Benalish Hero`, `Lightning Bolt → Goblin [o3]; † Goblin [o4]`) — or
alone, for an item with no words (`† Island ×2`). A group with no card left
writes nothing more. Marks come after the words and before the lives.
`first strike` is plain words, as `blocks` or `regenerates`: the symbols
table does not list it.

## 7. Lives

Each life change is told once, whatever caused it: on the item that caused
it, or on a line of its own.

**Damage to a player** (`damage` with `target` `P1`/`P2`) takes that
player's pending change, if any, and tells its "after" as the player's life
on an item:

1. **an attacker's combat damage** (the current step is a combat damage
   step, [section 6](#6-cards-leaving-play), and the `source` is an attacker
   of this turn's attacks): on its attack line, the latest `attack` item of
   the turn naming it — unless an item after that line already **tells**
   this player's life (holds a life of theirs, or is their life change of
   its own line: a spell aimed at them, a mana burn, a payment): then on an
   item with empty words at the end of the turn (one already there in the
   same step, with no marks, is used again), so a player's lives read in the
   order they happened. Attackers declared together share their attack
   line, which tells the life they left (`⚔ War Mammoth, Ironroot Treefolk
   [o24] → R 14`); a blocked attacker's damage to a player (trample) is told
   there too;
2. else on the source's owner item for the turn — with rule 1's exception:
   when an item after it already tells this player's life, on an item with
   empty words at the end of the turn instead;
3. else, for a source handle: a new item `<the source> deals <amount>` (the
   source a card pointed at), whose actor is the source row's `controller` —
   a permanent's or a trigger's damage;
4. else — the damage names no source — when an entry is resolving and has a
   line ([section 3](#3-reading-the-record)): on that line, with the same
   exception;
5. else on the latest item — but when that is a life change of its own
   line, a payment, a phasing or a player's counters, on a new item with
   empty words after it (`→ B 17`).

(A spell's damage may name no source: its card has left the stack, and MPN
0.1 and 0.2 records were written so. Rule 4 still tells it on the spell's
own line, by the stack. The reference recorder names the spell as the
source since 22 December 2026, by the handle it had on the stack, and rule
2 tells the same.)

The item keeps `[tag, life]`; a second change for the same tag on that item
replaces the number.

**Mana burn** (`mana_burn`): tell the other player's pending change first,
then make the item `burns <amount> → <tag>` (the actor the burner; just
`burns <amount>` for no player), with the burner's pending change as its
life.

**A `life` event** (MPN 0.3: life gained, lost or paid other than by damage
or mana burn; `player`, `change`, `cause`):

- **a payment** — its `cause`, cleaned, is `payment`, its `player` is
  `P1`/`P2`, a turn has begun and that player has a pending change: tell the
  other player's pending change first, then make the item
  `pays <n> → <tag>`, `n` the `change` without its sign (the actor the
  payer), with the payer's pending change as its life: `pays 2 → W 18`,
  `[B] pays 1 → B 19`;
- **any other** — a gain, a loss, a cause the reader does not know, a
  payment with no pending change of that player: tell the pending life
  changes (below), and nothing more. The line of a gain or a loss is the one
  MPN 0.2 told from the states; the event fixes when.

The life told is always the state's, never the event's sum: a `life` event
that comes before the state that shows it tells nothing, and the change is
told when it is next due, as a gain or a loss.

**Changes no damage told** are told when [section 3](#3-reading-the-record)
says, and at a `life` event: each a line of its own in the step it happened
in, `<tag> +<n> → <after>` or `<tag> −<n> → <after>` (the minus U+2212), in
the order the changes became pending — a change that grows keeps its place,
and two changes of one patch are P1's then P2's. A change whose "after" is
its "before" is not told. A record with no `life` events (MPN 0.1, 0.2)
tells every gain, loss and payment so.

**Writing the lives** on an item: ` → `, then `<tag> <life>` for each, joined
by `, `. When the item has one life, no marks, and its words end with
` → <that tag>` (a spell aimed at the player it hurt), that ending is dropped
first: `Lightning Bolt → G 17`, not `Lightning Bolt → G → G 17`. An item
with empty words is its lives alone: `→ B 5`.

**The mate `#`.** When the record has a result, the losing player — P2 for
`1-0`, P1 for `0-1`, both for a draw — has `#` after the **last** life of
theirs the move list tells (on an item, or a line of its own), if that life
is 0 or less. No other life carries it: a player at 0 may still come back.

## 8. Phasing and a player's counters

Both are told from the states alone; no event says them.

**Phasing.** In step 4 of a patch ([section 3](#3-reading-the-record)), a
row of `objects` whose handle the table already held, and which is phased
out when that handle was not (or the other way round), is a card **phasing
out** (or **in**). After the patch's rows are folded, the cards phasing out
make one item, then the cards phasing in another: the cards as one list
([section 5](#5-which-card-handles): cards pointed at, their moment now,
after the fold), counted, in the patch's order, then ` phases out` (` phases
in`) for one card and ` phase out` (` phase in`) for more: `Sandbar
Crocodile phases out`, `Sandbar Crocodile [o3], Unholy Strength phase in`.
The item has no actor. A row first seen already phased out tells nothing,
and neither does a phased-out row removed.

**A player's counters.** A player's row reports its counters by `counters`
when that is an object (MPN 0.3: label → count; a label whose count is not
a number is left out); otherwise by a numeric `poison` (MPN 0.1, 0.2: the
counter `poison`); a row with neither reports none and changes nothing. A
count of 0 is the same as no such counter. In step 6 of a patch, for P1 then
P2: when the row reports its counters and an earlier row of that player did
too, the labels whose count differs from the last reported make **one
item**: `<tag> `, then a list ([section 1](#1-the-text)) of those labels in
their order by code point, joined by `, `, each entry `<label> <count>` —
the label a name (`?` when it cleans to nothing), the count the new one:
`B poison 3`, `W energy 0`, and `W experience 1, poison 3` when one patch
changed two kinds. Past 32 kinds the list ends `… +<n>`, as every list
does. The item has no actor. No label differing, no item; the first row
that reports a player's counters tells nothing. So a state makes two such
items at most, however many kinds a record gives a player.

Neither item takes a card leaving play ([section 6](#6-cards-leaving-play))
and neither tells a pending life change.

## 9. Turns, steps and lines

**The label** of a line's step, by the record's `step` (cleaned):

| `step` | Label |
|---|---|
| `untap` | `untap` |
| `upkeep` | `upkeep` |
| `draw` | `draw` |
| `main1` | `main 1` |
| `combat_begin` | `combat` |
| `declare_attackers` | `attack` |
| `declare_blockers` | `block` |
| `first_strike_damage` | `strike` |
| `combat_damage` | `damage` |
| `combat_end` | `cmbt end` |
| `main2` | `main 2` |
| `end` | `end` |
| `cleanup` | `cleanup` |
| any other | the step, as a name (clipped) |

Every label is 8 characters at most, so the words stay in their column. The
six from `combat_begin` to `combat_end` are **combat's steps**.

An item stands under the step its event was read in. What a combat line
carries besides — the deaths of its fight, the life its attackers left —
was dealt in a combat damage step (`first strike †`: in the first-strike
one); the line keeps the step that declared it, `attack` or `block`.

**A turn's heading**: `Turn <n> · <player>`, or `Before the game · <player>`
for a turn number of 0 or less; the player is the active player's name (their
tag when the name is empty), with ` (<tag>)` after it when the tags are `P1`
and `P2`.

**A turn's lines.** Its items in order, each written as `[<tag>] ` (when not
the active player's) + its words, marks and lives; an item that writes as
nothing is left out. An item that writes the same as the line before it
under the same label is not a new line: that line's **repeat count** goes up
by one, written ` ×<count>` at its end when above 1
(`Holy Strength → Savannah Lions ×2`). The count is kept apart from the words:
`⚔ Goblin ×2` then `⚔ Goblin ×2` again are one line `⚔ Goblin ×2 ×2`, and
`⚔ Goblin ×2` then `⚔ Goblin [o1]` are two lines.

Each line is two spaces, then the label — only when it differs from the
label of the line before it in the turn (the first line always has it),
nothing otherwise — followed by one space and then more spaces up to 9
characters in all, then the words: `  main 1   Plains`,
`           Savannah Lions`. A label of 9 characters or more (a step the
reader does not know) is followed by exactly one space
(`  beginning_of_combat ⚔ Goblin`). A turn with no lines is the line `  —`.
Only steps in which something is told appear.

## 10. What is not told

Taps, untaps, mana produced, and each turn's first draw: these fill a record
and tell a reader nothing. Counters on cards, damage dealt to a creature
that lives, an attachment that moves, the order of a graveyard, a card's
controller changing: the table's snapshots hold them and are read, never
written out. A link between a card's handles from zone to zone is told only
where [section 5](#5-which-card-handles) says; the record's `was` has the
rest. Hidden cards are never named: the record holds none. The result line
tells the recorded result only; an unfinished record says so.

## 11. Conformance: the examples

Each pair is a record and its move list: the first four recorded games, the
last four short records written by hand for what one game rarely shows. An
implementation conforms when it renders each `.mpn` to its `.txt` byte for
byte.

| Record | Move list | What it shows |
|---|---|---|
| [`knights-and-raiders.mpn`](mpn-examples/knights-and-raiders.mpn) | [`knights-and-raiders.txt`](mpn-examples/knights-and-raiders.txt) | a short game: lands, spells, an aura cast twice (`×2`), attacks under `attack`, a response on the attacker's turn (`[B] … †`) with the combat's damage on the attack line above it (`⚔ Savannah Lions, White Knight → B 8`), an empty turn (`—`), the mate (`→ B 0#`) |
| [`mandurang-and-hydra.mpn`](mpn-examples/mandurang-and-hydra.mpn) | [`mandurang-and-hydra.txt`](mpn-examples/mandurang-and-hydra.txt) | most of the notation: an aura falling with its creature (`†; †`), exile (`✕`), a life gain, a trigger's damage by its controller (`[H] Power Surge deals 1 → M 19`), mana burn, an X spell, a spell at one of two Walls with the Wall's cast telling its handle (`Wall of Fire [o18]`, `Blood Lust → Wall of Fire [o18]`), blocks under `block`, abilities repeated (`uses Shivan Dragon ×6`) with the combat's damage on the attack line above them (`⚔ Shivan Dragon → M 5`), a regeneration under `damage`, extra draws, a spell hitting both players at the end (`→ M -5#, H 7`) |
| [`goblins-and-treefolk.mpn`](mpn-examples/goblins-and-treefolk.mpn) | [`goblins-and-treefolk.txt`](mpn-examples/goblins-and-treefolk.txt) | an MPN 0.2 game between two computer players: double blocks with deaths on both sides (`†; † Goblin Balloon Brigade ×2`), one of two Gray Ogres dying (`† Gray Ogre [o21]`, its cast `Gray Ogre [o21]`), an attacker's damage on the attack line while the other attacker is blocked (`⚔ War Mammoth, Ironroot Treefolk [o24] → R 14`), both Treefolk attacking (`⚔ Ironroot Treefolk ×2`), an X spell at one of them answered by the other player (`Disintegrate X=5 → Ironroot Treefolk [o24]`, then `[G] Giant Growth → Ironroot Treefolk [o24]`), exile (`✕`), the mate (`→ R -2#`) |
| [`treefolk-and-raiders.mpn`](mpn-examples/treefolk-and-raiders.mpn) | [`treefolk-and-raiders.txt`](mpn-examples/treefolk-and-raiders.txt) | an MPN 0.3 game between two computer players, recorded with `was` links and `life` events: two Ironroot Treefolk and two spells at one of them (`Lightning Bolt → Ironroot Treefolk [o29]`, then `Disintegrate X=2 → Ironroot Treefolk [o29] ✕`), each one's cast telling its handle (`Ironroot Treefolk [o24]`, `Ironroot Treefolk [o29]`), one of the two attacking (`⚔ Ironroot Treefolk [o24] → B 17`), both Llanowar Elves attacking with no handle between them, one of two cards of a graveyard (`Regrowth → Grizzly Bears [o11]`), a gain at its `life` event (`G +7 → 25`), a payment (`[B] pays 2 → B 5`) |
| [`phasing.mpn`](mpn-examples/phasing.mpn) | [`phasing.txt`](mpn-examples/phasing.txt) | written by hand: phasing as a status (`Sandbar Crocodile, Holy Strength phase out`, later `… phase in`), a comment under `damage` |
| [`energy-and-experience.mpn`](mpn-examples/energy-and-experience.mpn) | [`energy-and-experience.txt`](mpn-examples/energy-and-experience.txt) | written by hand: a player's counters of any kind (`B experience 1`, `A energy 1`) |
| [`curse-on-a-player.mpn`](mpn-examples/curse-on-a-player.mpn) | [`curse-on-a-player.txt`](mpn-examples/curse-on-a-player.txt) | written by hand: an Aura on a player (`Curse of the Pierced Heart → B`) and its damage by its controller (`[A] Curse of the Pierced Heart deals 1 → B 19`) |
| [`command-zone.mpn`](mpn-examples/command-zone.mpn) | [`command-zone.txt`](mpn-examples/command-zone.txt) | written by hand: a commander cast from the command zone and killed (`Lightning Bolt → Captain Sisay †`); its way back to the command zone is no event, and the record's own comment tells it |

The first two records are MPN 0.1. Written as an MPN 0.2 writer writes them — each
`leave` and `die` naming the handle the card had in play, a stack entry
carrying no `x` or `mode` it did not report — they render to the same move
lists byte for byte.

The MPN 0.1 examples ([`finished-game.mpn`](mpn-examples/finished-game.mpn),
[`stopped-game.mpn`](mpn-examples/stopped-game.mpn)) render too; the first:

```text
Turn 1 · Red Wizard
  main 1   Lightning Bolt → G 17
           {Green Wizard concedes. This annotation explains the outcome; it is not an executable action.}
```

## 12. Notes for implementers

- **Handles change with zones.** A spell is cast as one handle (on the stack)
  and enters play as another; a creature dying gets a new handle in the
  graveyard. Never join handles by name to "track" a card: name what each
  event names. The joins the reading makes are the three it says: a cast
  and its permanent ([section 4](#4-actions): by `was`, else by name within
  the turn), a card leaving play and where it went
  ([section 6](#6-cards-leaving-play): by `was`, else by name within the one
  patch that moved it), and an MPN 0.1 `leave` by a new handle following the
  words by its name.
- **Which card is decided twice over.** A card pointed at is judged where
  its event is read — its key, its count, its moment — but written only at
  the end: a joined block's blockers and the cards of one mark gather over
  several events, and they carry handles or not as one list. Arrivals are
  written last of all, once every handle the move list tells is known. Keep
  each list's cards until then; decide; then write.
- **Counting who shares a name is a counter, not a search.** Keep one number
  per key and change it as rows come, go and change their name or zone; note
  it for a handle just before the patch that removes it. A list then needs
  only its own cards: their number against the first one's count.
- **MPN 0.2 and 0.3 `leave` and `die`** name the handle the card had in
  play, which the state just before has usually removed: its name is in the
  history, where it went in the links or the arrivals. An MPN 0.1 record may
  name the new handle instead; both read to the same text where no handle is
  written.
- **A combat's lines tell how its fights ended.** Its deaths and its damage
  to a player are written on the attack and block lines, above anything cast
  between the blocks and the damage: read a block line as the fight and its
  result. Only the record's steps and `damage` events decide it, never a
  card's rules text: a first strike is known by its step, a trample by an
  attacker's damage to a player. A block event carrying a `player` (MPN 0.2
  allows it) is tagged `[B]` like any other action of that player, and
  reads the same otherwise.
- **Who did it is read from the stack.** A death is marked on the line of
  the entry resolving, known by the `stack` arrays alone: the array before,
  less its top entry. Keep the stack's ids in order, the id resolving and a
  map from an entry's id to its line; three events of a resolution matter —
  the entry leaving, its damage, the patch that removes the cards — and
  none needs a rules engine or a damage source. Do not guess from the
  latest line: a land's trigger or an answering spell stands between a
  spell and what it does more often than not.
- **States come before their events** in the reference recorder (MPN §7
  permits it): the life a damage or a payment caused is usually already in
  the table when the event arrives. That is why changes are held pending and
  handed to the event that explains them, and told on their own line
  otherwise.
- **Records written before 24 October 2026** may have `leave` and `die`
  events without an `object` when the card went out of sight (a token
  ceasing, a card returned to a hand); [section 6](#6-cards-leaving-play)'s
  permanents just removed name them.
- **Keep the reading linear**: a record may hold 100,000 events and a patch
  4,096 rows. Build the text in one pass (a list of lines joined once); make
  each handle's name once, not at every reference; read a spell's first 32
  targets only (any number of events may name one stack entry); tell the
  counters a patch changed for a player as one item, and make its words
  only when the line is written (a player may have 4,096 kinds); know the
  marks an item holds, the spells cast this turn, each fighter's combat
  line, each card's latest damage and each player's latest life line by a
  map rather than a search. The reference implementation reads 150,000
  hostile events in under two seconds.
- **Nothing here changes the record.** The move list is derived; keep the
  MPN record as the file you write and exchange.
