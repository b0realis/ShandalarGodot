# The MPN move list — a readable rendering of an MPN record

Status: **draft**, 24 October 2026; revised 17 December 2026. This is the move
list of [MPN 0.2](mpn-specification.md): it reads MPN 0.1 and MPN 0.2
records alike (`[Notation "MPN/0.1"]`, `[Notation "MPN/0.2"]`), and one
record renders to one text whichever version it is.

**What changed from the 4 December rules.** A combat's damage is told on
the combat's own lines. A card that died of combat damage is marked on the
line that names it (its block, or the attack of an attacker no block names),
not on the combat's last line; a death in the first-strike damage step reads
`first strike † <name>`. An attacker's combat damage to a player is told on
its attack line, not on the last block after it, and not on a line of its
own after the spells cast in between unless one of them told that player's
life. In combat, a comment or a regeneration no longer takes a card leaving
play. The symbols are unchanged, and nothing outside the combat phase
changed; three of the example move lists changed
([section 9](#9-conformance-the-examples)).

An MPN record is written for programs: numbered events with JSON payloads and
snapshots of the public table. The **move list** is the same game told for
people, as a chess game is told in its move list:

```text
Turn 3 · White Wizard
  main 1   Plains
           Holy Strength → Savannah Lions ×2
  combat   ⚔ Savannah Lions → B 16
```

The move list is a **reading** of a record, not a second file format: it is
made from the record alone, needs no rules engine and no card database, and
adds nothing the record does not say. It names only public information,
since the record holds nothing else. This document fixes the reading
exactly, so that two implementations render one record to the same text,
byte for byte; [two worked examples](#9-conformance-the-examples) are the
acceptance test.

The reference implementation is `engine/records/mpn_move_list.gd`
(`MpnMoveList.text`) in this project.

## Contents

1. [The text](#1-the-text)
2. [The symbols](#2-the-symbols)
3. [Reading the record](#3-reading-the-record)
4. [Actions](#4-actions)
5. [Cards leaving play](#5-cards-leaving-play)
6. [Lives](#6-lives)
7. [Turns, phases and lines](#7-turns-phases-and-lines)
8. [What is not told](#8-what-is-not-told)
9. [Conformance: the examples](#9-conformance-the-examples)
10. [Notes for implementers](#10-notes-for-implementers)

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
   ([section 7](#7-turns-phases-and-lines)).
4. A blank line, then the **result** line: `1-0`, `0-1`, `½-½`, or
   `* (unfinished)` when the record has no `result` event.

**Clean text.** Every value written — names, steps, card names, comments,
revealed cards — is taken only when it is a JSON string or a number;
anything else counts as missing (empty). A number is written as its digits
(`-` first when negative) when it is a whole number of at most 15 digits
(−999,999,999,999,999 to 999,999,999,999,999): `5.0` is written `5`. Any
other number — a fraction, or a larger one — counts as missing. Then, in
this order:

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
`name`, a revealed card, a handle written in place of a name), a player's
name, or a phase the reader does not know ([section 7](#7-turns-phases-and-lines)).
A name is clean text, then **clipped**: one longer than 64 characters is
written as its first 63 characters and `…` (U+2026). Comments are not names
and are written whole.

**Lists.** A list of names — an attack's attackers, a block's blockers, a
spell's targets, the revealed cards, the cards of one mark — writes at most
32 entries. A longer list writes its first 32 entries, then one more entry
`… +<n>` (U+2026, a space, a plus sign), `n` being the number of names left
out. In a [counted](#counted-names) list an entry is a run (`Goblin ×3` is
one entry), and a run left out counts all its names:
`⚔ Goblin ×3, …, Elf, … +7`. Real names and lists are far below both limits;
they keep a hostile record from multiplying one long name through
thousands of handles.

**The whole list.** The action lines' words (a line counted `×n` once) add
up to at most 4,000,000 characters. The line that would pass that is not
written; in its place, with no phase, comes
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
| `⚔` | attacks; "Wall blocks Knight" a block |
| `Egg deals 2` | damage from a permanent or a trigger, not a spell |
| `†` | died, or went to its owner's graveyard |
| `✕` | exiled (removed from the game) |
| `↩` | returned to its owner's hand |
| `↧` | put into a library |
| `⇥` | left play out of sight (to a hand or a library), or a token gone |
| `+Serra Angel` | put into play without being cast or played |
| `W +4 → 24` | a life change no damage tells (a gain, a loss) |
| `burns 1 → W 19` | mana burn: life lost for mana left unused |
| `#` | the life that ended the game, as chess's mate |
| `×2` | two of one name (⚔ Goblin ×2), or the same line twice in a row |
| `[B]` | an action by the player whose turn it is not |
| `{…}` | a comment written in the record |
| `—` | a turn in which nothing public happened |

The symbols are written as shown, whatever the players' tags.

## 3. Reading the record

Read the records in order. A field of the wrong JSON type reads as missing
(a handle that is not a string is no handle, a count that is not a number
is the default); nothing in a record that parses is an error.

**Numbers.** A number the reading uses — a `turn`, `active`, `life`,
`count`, `amount`, a stack entry's `x`, a row's `controller` — is a JSON
number (anything else is missing). It is first clamped to its range, then
its fraction dropped (toward zero): `turn` and `life` −1,000,000 to
1,000,000; `active` 0 to 1; `count`, `amount` and `x` 0 to 1,000,000. A
`controller` names a seat only when it is then 0 or 1.

Keep:

- **the table**: the public objects by handle, folded from `state` patches
  as MPN §5 and §7 fold them: `removed` deletes handles, then each row of
  `objects` replaces whole the row with its `id`;
- **a history**: every row a `removed` deleted, by handle, kept for its name
  (MPN §7 allows a reader this "separate historical lookup");
- **the permanents just removed**: the names of the rows of zone
  `battlefield` the latest non-empty `removed` deleted, in order;
- **the arrivals**: the rows the patch with the latest non-empty `removed`
  added — rows whose handle was not in the table after that patch's
  removals — by name, in the patch's order ([section 5](#5-cards-leaving-play));
- **the stack entries** by their `source` handle (the latest seen wins); an
  entry whose `source` is missing or `""` is not kept;
- **each player's life** as last seen (`players[i].life`, a number);
- **the pending life changes**: per player, `[life before, life after, phase]`
  for a change not yet told ([section 6](#6-lives)), in the order they
  became pending;
- **the active player** (`active`, kept from patch to patch: a patch that
  leaves it out keeps the last one), **the current turn**, **the current
  step** (the last `step`, cleaned) and **the current phase**;
- **each card's latest damage**: for every `damage` whose `target` is a
  handle (a string other than `P1` and `P2`), its `source` handle (none when
  missing or `""`), the latest one per target; all forgotten when a turn
  begins or the step changes ([section 5](#5-cards-leaving-play)).

A card's **name** is its row's `name` in the table, else in the history,
else the handle itself — each as a name ([section 1](#1-the-text)) — and
`?` when that leaves nothing, or for no handle.

**A `state` patch**, in this order:

1. `active`, when present, becomes the active player;
2. when `turn` is present (a number) and differs from the current turn's
   number (or no turn has begun): tell the pending life changes ([section 6](#6-lives)),
   then begin that turn with the active player and no lines, forgetting
   every card's latest damage. When `turn` is absent or the same and `active`
   is present, the current turn's player becomes the active player. (A
   writer may repeat the whole state in every record; only a new number
   begins a turn.)
3. `step`, when present: when it differs from the current step, every
   card's latest damage is forgotten (the same step repeated keeps it); it
   becomes the current step, and the current phase its phase
   ([section 7](#7-turns-phases-and-lines));
4. fold `removed` (keeping the history and the permanents just removed;
   when it is not empty, the arrivals start over), then `objects` (each row
   new to the table an arrival, when this patch removed something), and
   record the `stack` entries by source;
5. for each of the two players, P1 then P2, with a numeric `life`: if a life
   was seen before and this one differs, that player's pending change
   becomes `[the pending "before" if there is one, else the previous life;
   this life; the current phase]`, keeping its place in the order when it
   was already pending; then remember this life.

**Other records**:

- `damage`: to a handle, note its source as that card's latest damage
  (above); to a player, [section 6](#6-lives);
- `mana_burn`: [section 6](#6-lives);
- `die`, `leave`: [section 5](#5-cards-leaving-play);
- `tap`, `untap`, `mana`, `close`: nothing;
- any other kind: first tell the pending life changes, then
  [section 4](#4-actions).

Nothing is told before the first turn begins. **The actor** of an event is
its `player` (`"P1"` → 0, `"P2"` → 1, anything else none); every item whose
actor is the player whose turn it is not opens with `[<their tag>] ` —
whatever its event, a `block` too.

## 4. Actions

Each action becomes one **item** in the current phase of the current turn.
The items of `land`, `cast`, `activate` and `enter` remember the handle the
event names (its `object`), an `attack`'s item its attackers, and a
`… deals` item ([section 6](#6-lives)) its source: the latest item of the
turn remembering a handle is that handle's **owner** for the turn, which a
player's damage from it is told on ([section 6](#6-lives)). The items of
`discard`, `regenerate` and `block` name cards but remember none: they deal
no damage.

**Combat lines.** The items of `attack` and `block` are the turn's **combat
lines**. Each names its **fighters**: an attack its attackers; a block its
blocker (a joined block all its blockers) and its attacker, when the event
names one. A card's **combat line** is the latest combat line of the turn
naming its handle: a blocked attacker's is its block, a creature blocking two
attackers has the later block. A card that dies of combat damage is marked
there ([section 5](#5-cards-leaving-play)); a turn begins with none.

Its words:

| Event | Words |
|---|---|
| `land` | the object's name — or, when an item `+<name>` of this turn entered with that object ([`enter`](#4-actions)), that item's words become the name (a land seen entering, then played) |
| `cast` | the stack entry's `name` (the entry whose `source` is the event's `object`), else the object's name; an event with no `object` has no entry, and is `?` |
| `activate` | `uses ` + the same name |
| … the entry's `x` > 0 | + ` X=<x>`; an absent `x` (MPN 0.2: unreported) or 0 adds nothing, and `mode` is never told |
| … the entry's `targets` | + ` → ` + the targets as a list, joined by `, `: a target with `player` `P1`/`P2` is that player's tag, else the name of its `object` |
| `attack` | `⚔ ` + the attackers' names, [counted](#counted-names); none tells nothing |
| `block` | `<blocker> blocks <attacker>`; a block right after a block of **the same attacker handle** in the same phase, with the same `[<tag>] ` prefix or none, joins it: `<blockers, counted> block <attacker>` (once it has two blockers or more); no blocker tells nothing |
| `enter` | a row whose `types` holds `land`: nothing when an item of this turn already names that object (its play), else `+<name>`, remembered as a land entering. Another row: nothing when its name was cast this turn and not yet crossed off (cross it off once), else `+<name>` |
| `discard` | `discards <name>` |
| `draw` | nothing for the turn's first draw — count 1, in the `draw` phase, by the active player or no player; else `draws <count>` (default 1) |
| `reveal` | `reveals ` + the strings of `cards`, each a name (`?` when it cleans to nothing), as a list joined by `, `; entries that are not strings are left out (with none, just `reveals`) |
| `regenerate` | `<name> regenerates` |
| `comment` | `{<text>}` |
| `result` | sets the result: `1-0`, `0-1`, `1/2-1/2` → `½-½` |

A cast's stack name is crossed off by the `enter` of a permanent of that
name, which is not told; the permanent's own entry would repeat the cast.

### Counted names

A list of names is written in order with each run of equal neighbours as
`<name> ×<n>`: `["Wall", "Wall", "Ogre"]` → `Wall ×2, Ogre`. Each run is one
entry of the [list](#1-the-text).

## 5. Cards leaving play

`leave` and `die` mark one item of the current turn, the first of:

1. **Combat damage**: when the current step is a **combat damage step**
   (`first_strike_damage` or `combat_damage`), the card has a handle and a
   combat line ([section 4](#4-actions)), and the card's latest damage
   ([section 3](#3-reading-the-record)) came from a **fighter** (a handle one
   of the turn's combat lines names): the card's combat line. In
   `first_strike_damage` the mark is a **first-strike mark**.
2. **The latest item** of the current turn, when it is in the current phase
   and is not a life change of its own line; in the `combat` phase also not
   a `comment` item, not a `regenerate` item, and not a combat line that does
   not name the card.
3. Otherwise a new item with empty words, which the mark fills (`† Bog Imp`).

So a card that dies of combat damage is told on the line of its own fight:
a blocker or a blocked attacker on its block, an attacker no block names on
its attack — not on the combat's last line, and not on a pump cast between
the blocks and the damage. A card a spell or an ability killed (its latest
damage came from no fighter: Lightning Bolt in the damage step, Pestilence)
is told on that line as anywhere else, and a card no combat line names (an
aura falling with its creature) on the spell or ability just before it, or
on a line of its own: `† Lure`.

- **The card**: the event's `object`; when it has none, the first of the
  permanents just removed (a `die` without an object crosses it off). With
  neither, nothing is told.
- **Where it went**, for a card with a handle, found once per handle (a
  `leave` and a `die` of one handle find the same):
  - a handle in the table: the zone of its row (an MPN 0.1 record could
    name the handle a card got in its public destination);
  - a handle the table no longer holds (MPN 0.2 always names the handle the
    card had in play, which the state before the event has removed; 0.1
    named one so for a card gone out of sight): among **the arrivals** of
    its name, the first one no other card has had, one off the battlefield
    before one on it; that arrival is the card's, and its row's zone is
    where the card went. No such arrival: nowhere public. A handle in the
    table also has its own arrival, so no other card takes it.
- **The mark** of a `die`: `†`. Of a `leave`, by where it went: `graveyard`
  `†`, `exile` `✕`, `hand` `↩`, `library` `↧`, `battlefield` nothing at all
  (it is back in play); nowhere public, or any other zone (`ante`, `stack`,
  `phased_out`, or one the reader does not know): `⇥`.
- A `die` of a card that item already marks `⇥` replaces the first such mark
  (of that name), and a `die` of a name the item already marks `†` is not
  told twice (a first-strike `†` and another `†` count apart).

**Writing the marks** on an item, by **group** in the order first met — a
group is a mark (`†`), or a mark's first-strike marks (`first strike †`):
the first time a group's cards include the one the item's words end with,
the mark follows the words (`Lightning Bolt → White Knight †`) and that card
is crossed off; a first-strike group never does. Every group's remaining
cards then follow, each as `<mark> <counted names>` or
`first strike <mark> <counted names>`, after `; ` (`Giant Growth → Timber
Wolves; † Prismatic Dragon`, `Benalish Hero blocks White Knight; first
strike † Benalish Hero`) — or alone, for an item with no words
(`† Island ×2`). Marks come after the words and before the lives.
`first strike` is plain words, as `blocks` or `regenerates`: the symbols
table does not list it.

## 6. Lives

Each life change is told once: on the item that caused it, or on a line of
its own.

**Damage to a player** (`damage` with `target` `P1`/`P2`) takes that
player's pending change, if any, and tells its "after" as the player's life
on an item:

1. **an attacker's combat damage** (the current step is a combat damage
   step, [section 5](#5-cards-leaving-play), and the `source` is an attacker
   of this turn's attacks): on its attack line, the latest `attack` item of
   the turn naming it — unless an item after that line already **tells**
   this player's life (holds a life of theirs, or is their life change of
   its own line: a spell aimed at them, a mana burn): then on an item with
   empty words at the end of the turn (one already there in the same phase,
   with no marks, is used again), so a player's lives read in the order they
   happened. Attackers declared together share their attack line, which
   tells the life they left (`⚔ War Mammoth, Ironroot Treefolk → R 14`); a
   blocked attacker's damage to a player (trample) is told there too;
2. else on the source's owner item for the turn;
3. else, for a source handle: a new item `<source's name> deals <amount>`,
   whose actor is the source row's `controller` — a permanent's or a
   trigger's damage;
4. else on the latest item.

The item keeps `[tag, life]`; a second change for the same tag on that item
replaces the number.

**Mana burn** (`mana_burn`): tell the other player's pending change first,
then make the item `burns <amount> → <tag>` (the actor the burner; just
`burns <amount>` for no player), with the burner's pending change as its
life.

**Changes no damage told** are told when [section 3](#3-reading-the-record)
says: each a line of its own in the phase it happened in,
`<tag> +<n> → <after>` or `<tag> −<n> → <after>` (the minus U+2212), in the
order the changes became pending — a change that grows keeps its place, and
two changes of one patch are P1's then P2's. A change whose "after" is its
"before" is not told.

**Writing the lives** on an item: ` → `, then `<tag> <life>` for each, joined
by `, `. When the item has one life, no marks, and its words end with
` → <that tag>` (a spell aimed at the player it hurt), that ending is dropped
first: `Lightning Bolt → G 17`, not `Lightning Bolt → G → G 17`. An item
with empty words is its lives alone: `→ B 5`.

**The mate `#`.** When the record has a result, the losing player — P2 for
`1-0`, P1 for `0-1`, both for a draw — has `#` after the **last** life of
theirs the move list tells (on an item, or a line of its own), if that life
is 0 or less. No other life carries it: a player at 0 may still come back.

## 7. Turns, phases and lines

**Phases**, by the record's `step` (cleaned):

| `step` | Phase |
|---|---|
| `untap` | `untap` |
| `upkeep` | `upkeep` |
| `draw` | `draw` |
| `main1` | `main 1` |
| `combat_begin`, `declare_attackers`, `declare_blockers`, `first_strike_damage`, `combat_damage`, `combat_end` | `combat` |
| `main2` | `main 2` |
| `end`, `cleanup` | `end` |
| any other | the step, as a name (clipped) |

**A turn's heading**: `Turn <n> · <player>`, or `Before the game · <player>`
for a turn number of 0 or less; the player is the active player's name (their
tag when the name is empty), with ` (<tag>)` after it when the tags are `P1`
and `P2`.

**A turn's lines.** Its items in order, each written as `[<tag>] ` (when not
the active player's) + its words, marks and lives; an item that writes as
nothing is left out. An item that writes the same as the line before it in
the same phase is not a new line: that line's **repeat count** goes up by
one, written ` ×<count>` at its end when above 1
(`Holy Strength → Savannah Lions ×2`). The count is kept apart from the words:
`⚔ Goblin ×2` then `⚔ Goblin` are two lines.

Each line is two spaces, then the phase — only on its first line, nothing
after — followed by one space and then more spaces up to 9 characters in
all, then the words: `  main 1   Plains`, `           Savannah Lions`. A phase
of 9 characters or more is followed by exactly one space
(`  beginning_of_combat ⚔ Goblin`). A turn with no lines is the line `  —`.

## 8. What is not told

Taps, untaps, mana produced, and each turn's first draw: these fill a record
and tell a reader nothing. The table's snapshots are read, never written
out. Hidden cards are never named: the record holds none. The result line
tells the recorded result only; an unfinished record says so.

## 9. Conformance: the examples

Each pair is a real recorded game and its move list. An implementation
conforms when it renders each `.mpn` to its `.txt` byte for byte.

| Record | Move list | What it shows |
|---|---|---|
| [`knights-and-raiders.mpn`](mpn-examples/knights-and-raiders.mpn) | [`knights-and-raiders.txt`](mpn-examples/knights-and-raiders.txt) | a short game: lands, spells, an aura cast twice (`×2`), attacks, a response on the attacker's turn (`[B] … †`) with the combat's damage on the attack line above it (`⚔ Savannah Lions, White Knight → B 8`), an empty turn (`—`), the mate (`→ B 0#`) |
| [`mandurang-and-hydra.mpn`](mpn-examples/mandurang-and-hydra.mpn) | [`mandurang-and-hydra.txt`](mpn-examples/mandurang-and-hydra.txt) | most of the notation: an aura falling with its creature (`†; †`), exile (`✕`), a life gain, a trigger's damage by its controller (`[H] Power Surge deals 1 → M 19`), mana burn, an X spell, blocks, abilities repeated (`uses Shivan Dragon ×6`) with the combat's damage on the attack line above them (`⚔ Shivan Dragon → M 5`), regeneration, extra draws, a spell hitting both players at the end (`→ M -5#, H 7`) |
| [`goblins-and-treefolk.mpn`](mpn-examples/goblins-and-treefolk.mpn) | [`goblins-and-treefolk.txt`](mpn-examples/goblins-and-treefolk.txt) | an MPN 0.2 game between two computer players: double blocks with deaths on both sides (`†; † Goblin Balloon Brigade ×2`), an attacker's damage on the attack line while the other attacker is blocked (`⚔ War Mammoth, Ironroot Treefolk → R 14`), an X spell answered by the other player (`Disintegrate X=5 → Ironroot Treefolk`, then `[G] Giant Growth`), exile (`✕`), the mate (`→ R -2#`) |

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

## 10. Notes for implementers

- **Handles change with zones.** A spell is cast as one handle (on the stack)
  and enters play as another; a creature dying gets a new handle in the
  graveyard. Never join handles by name to "track" a card: name what each
  event names. The one join by name, [section 5](#5-cards-leaving-play)'s
  arrivals, only finds which mark a card that left play gets, within the
  one patch that moved it.
- **MPN 0.2 `leave` and `die`** name the handle the card had in play, which
  the state just before has usually removed: its name is in the history,
  where it went in the arrivals. An MPN 0.1 record may name the new handle
  instead; both read to the same text.
- **A combat's lines tell how its fights ended.** Its deaths and its damage
  to a player are written on the attack and block lines, above anything cast
  between the blocks and the damage: read a block line as the fight and its
  result. Only the record's steps and `damage` events decide it, never a
  card's rules text: a first strike is known by its step, a trample by an
  attacker's damage to a player. A block event carrying a `player` (MPN 0.2
  allows it) is tagged `[B]` like any other action of that player, and
  reads the same otherwise.
- **States come before their events** in the reference recorder (MPN §7
  permits it): the life a damage caused is usually already in the table when
  the `damage` event arrives. That is why changes are held pending and handed
  to the damage that explains them, and told on their own line otherwise.
- **Records written before 24 October 2026** may have `leave` and `die`
  events without an `object` when the card went out of sight (a token
  ceasing, a card returned to a hand); [section 5](#5-cards-leaving-play)'s
  permanents just removed name them.
- **Keep the reading linear**: a record may hold 100,000 events and a patch
  4,096 rows. Build the text in one pass (a list of lines joined once); make
  each handle's name once, not at every reference; keep a joined block's
  blockers as runs updated in place; know the marks an item holds, the
  names cast this turn, each fighter's combat line, each card's latest
  damage and each player's latest life line by a map rather than a search.
  The reference implementation reads 150,000 hostile events in about a
  second.
- **Nothing here changes the record.** The move list is derived; keep the
  MPN record as the file you write and exchange.
