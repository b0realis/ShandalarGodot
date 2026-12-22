# Bringing MPN to another Magic game — a brief for an implementing agent

This brief can be handed as it is to a person or a coding agent working in
another Magic: The Gathering engine (an open-source client, a simulator, a
tournament tool). It asks for three things — record games as MPN, read them,
and show them as a move list — and says how the work is accepted.

MPN (Magic Public Notation) is a proposed open format for the **public
history of a two-player Magic game**: what both players and any onlooker at
the table could see, never a hidden card. It is independent of any engine.
Questions and reports: an issue at
<https://github.com/b0realis/MagicPublicNotation-MPN/issues>, MPN's own home.

## What to read

1. [`mpn-specification.md`](mpn-specification.md) — MPN 0.3, the file
   format: its aim (§1: the public table at any point, from the record
   alone), headers, the public state, handles and `was`, the events,
   ordering, limits and the conformance checklist (§12).
2. [`mpn-move-list.md`](mpn-move-list.md) — the move list: how a record is
   told for people, exactly.
3. [`mpn-examples/`](mpn-examples/) — ten records (four `MPN/0.1`, one
   `MPN/0.2`, five `MPN/0.3`), the expected move lists beside them, and in
   `invalid/` broken records a reader must refuse: the acceptance tests.

The reference implementation is this project (GDScript, Godot 4):
`engine/records/mpn_codec.gd` (read and validate), `engine/records/mpn_recorder.gd`
(write), `engine/records/mpn_move_list.gd` (the move list). Read them for
orientation; write your own in your engine's language and idiom.

## The task

### 1. Record a game as MPN 0.3 (the writer)

Observe the game as a **third party at the table** and write one `.mpn` file
per game:

- the headers (`Notation "MPN/0.3"`, `Visibility "public"`,
  `Coverage "public-observations"`, `Started`, `Match`, `Game`, the two
  players' names, and the recommended ones);
- an initial `state` with every required section, then a `state` patch
  whenever the public table changes and an event for each public action
  (`land`, `cast`, `activate`, `attack`, `block`, `damage`, `enter`,
  `leave`, `die`, `discard`, `draw` with a count, `reveal`, `regenerate`,
  `mana_burn`, `life`, `result`, and the rest the spec lists);
- **the whole public table in the states** (§1, §5): each player's life,
  counters (`counters`: poison, energy, experience, any kind), hand and
  library counts and mana; every public object with its zone, controller,
  status (`tapped`, `face_down`, `phased_out` — phasing is a status of a
  battlefield row, not a zone), counters, damage and attachment (to an
  object, or to a player: `P1`/`P2`); each graveyard in its `order`; the
  stack; the combat; the turn and the step. The command zone is the zone
  `command`;
- **public handles** (`o1`, `o2`, …) for public objects only: a new handle at
  every zone change, retired when a card leaves public view, never reused;
  stack handles (`s1`, …) for stack entries;
- **`was`** on the new object's row when a card changed zone in full view
  (stack to battlefield, battlefield to graveyard, …): the handle it had
  before. Never through a hand or a library, never for a token or a copy,
  never to or from a masked face-down card; when in doubt, leave it out;
- **a `life` event** for every life change that is not damage or mana burn:
  `gain`, `loss`, or `payment` for life paid as a cost;
- **never** a hidden card: no hand contents, no library order, no face-down
  identity, no RNG state, no private choice. Revealed cards are public only
  as long as the rules say so.

Six lessons from the reference implementation:

- Write a `state` patch **before** the event that describes it, where your
  engine lets you; readers must not depend on it, but the move list reads
  best that way.
- When a card leaves play, the `leave` and `die` events name it **by the
  handle it had on the battlefield** (§4, since MPN 0.2), whether it went to a
  graveyard (where it already has a new handle) or to a place no one sees (a
  token ceasing, a card returned to a hand or a library, where its handle is
  retired). A reader names it from its history.
- List cards that become public together (a revealed hand) **by name**, never
  in the order they reached the hand.
- Decide `was` where your engine moves the card, not by comparing two
  snapshots, and number a pile's `order` from a counter that only grows, so
  a card that leaves changes no other row (§8).
- Tell `life` from the one place your engine changes a life total outside
  damage, with the cause passed along from where a cost is paid.
- Name a spell as the `source` of the damage it deals as it resolves, by
  the handle it had on the stack: the move list then tells that damage on
  the spell's own line, whatever was cast or triggered in between.

### 2. Read MPN 0.3, 0.2 and 0.1 (the reader)

Parse and validate as §9–§10 require (fail closed: a malformed record is an
error, not a partial game), fold `state` patches into the public table at any
serial, and never execute anything a record says. Read `MPN/0.2` and
`MPN/0.1` records as well, each with its own meanings (the specification's
§11 lists the differences): bring their states to 0.3's shape as you read
them, in one place — the zone `phased_out` is the battlefield with
`phased_out: true`, `poison: n` is `counters: {"poison": n}` (§9) — and hold
each record to its own version's fields. Refuse a version you do not
implement, naming it. Hold a file from
elsewhere to the specification strictly (§12, §13): report every problem
with its line, as the reference's strict validator
`engine/records/mpn_validator.gd` does. Repair a recording cut off by a
crash only as an explicit step that writes another file and marks its end
(§10).

### 3. Show the move list

Implement [`mpn-move-list.md`](mpn-move-list.md) exactly — the tags, the
symbols block, each turn under its player, one action a line under its step,
a card of several of one name told by its handle (`Ironroot Treefolk [o24]`),
the result — and offer it where your players look at past games, with a way
to copy it and save it as text.

## Acceptance

Your implementation is accepted when:

1. **The move lists match byte for byte**: your renderer turns
   `mpn-examples/knights-and-raiders.mpn` into exactly
   `mpn-examples/knights-and-raiders.txt`, and
   `mpn-examples/mandurang-and-hydra.mpn` into exactly
   `mpn-examples/mandurang-and-hydra.txt`, the MPN 0.2 game
   `mpn-examples/goblins-and-treefolk.mpn` into exactly
   `mpn-examples/goblins-and-treefolk.txt`, and the MPN 0.3 records
   `treefolk-and-raiders`, `command-zone`, `curse-on-a-player`,
   `energy-and-experience` and `phasing` each into its `.txt` twin
   (UTF-8, LF, a final LF).
2. **Your reader accepts all the example records**, the `MPN/0.1` and
   `MPN/0.2` ones included, and rejects broken ones (a truncated line, a wrong
   serial, an unknown event kind, an event other than `comment` or `close`
   after the result, a version it does not implement, a field of another
   version, a `was` that names an object still in play, an `order` held
   twice in one pile, a `life` without a change): every record in
   `mpn-examples/invalid/` is one, and each says in its first line what is
   wrong with it.
3. **Your writer's records pass your reader**, and a game you record renders
   to a move list in which every land, spell, ability and attack of the game
   appears in its turn, and each player's last life in a turn equals the
   life the record shows at that turn's end.
4. **The fold is your table** (§1): at any serial of a game you record, the
   state folded from the record alone equals your engine's own public table
   at that moment — lives, counters, counts, every public object with its
   zone, status and attachment, each graveyard in its order, the stack, the
   combat. Compare them in a test, at many serials of whole games.
5. **Privacy**: two games identical in public play but different in hidden
   cards (hands, library order) produce identical records apart from the
   headers' times and IDs and the result's `ended` time. No `was` joins a
   card's life before a hand or a library to its life after.

## Pitfalls

- **One card, many handles.** A spell is one handle on the stack and another
  once it resolves into play; never join handles by name. Follow `was`
  where the record gives it, and nothing else.
- **A resolving spell is in no zone.** It left the stack and has not landed:
  its handle is removed, and the object it lands as names that handle as
  its `was`, a few records later.
- **Phasing changes no zone and no handle**: the row stays on the
  battlefield with `phased_out: true`, and is in no combat meanwhile.
- **Lives arrive before the event that explains them**, in the reference
  recorder. Hold a life change pending until a `damage`, a `mana_burn` or a
  `life` payment claims it; tell it on its own line otherwise.
- **Which card is judged when its event is read and written at the end.**
  A card carries its handle (`Goblin [o3]`) when another card of its name was
  in its zone at that moment and the same list does not name them all; a
  joined block and the cards of one mark gather over several events, and
  the line a card arrived on tells its handle only when a later line does
  (the move list's §5 and §12).
- **Combat damage belongs to the combat's own lines**, not to the combat's
  last line or a pump cast between the blocks and the damage: a death from
  combat damage is marked on the block (or attack) line that names the dead
  card, a first-strike death as `first strike †`, and an attacker's damage
  to a player on its attack line. The record's steps and `damage` events
  decide it (the move list's §6 and §7), never a card's rules text.
- **What a spell or an ability removes is marked on its own line**, not on
  the latest one: the entry resolving is the one the `stack` array has just
  lost from its top, and it stays so until the stack changes again, the
  step changes or a player acts (the move list's §3 and §6). A land's
  trigger or an answering spell between a spell and its kill changes
  nothing; a trigger's kills have its `… deals` line or one of their own.
- **Characters, not bytes**, when padding the step and symbol columns —
  `⚔`, `†`, `→` are one character each.
- **The minus in a life loss line is U+2212** (`W −2 → 18`), the plus ASCII.
