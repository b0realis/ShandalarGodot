class_name RegisterCues
extends RefCounted
## THE CUE CARDS OF THE LIFE REGISTERS AND THE MANA POOLS — the 1997 hover
## hints (`docs/duel-todo.md` §6.15; built 2026-12-15).
##
## `@CUECARD_LIFE` and `@CUECARD_MANAPOOL`, `Uistrings.txt:678` and `:689`
## (the clean 1997 copy; `%s` is the other duelist's name). The 1997 life
## window picks one of eight lines by whose register it is, whether the
## player is Lich'd and whether there are poison counters; the pool window
## one of seven per seat by the row under the pointer (the life window's
## hover, 0x49731a in the `Magic.exe` the Manalink sources patch). They are
## cue cards, so `Show cue cards` (Dueling Options) switches them like the
## others.
##
## THE NAME. 1997 fills `%s` with the opponent's bare name. Ours wears its
## possessive (`Cromer's life points`), as the graveyard's hint already
## does — the owner's pick, 2026-12-15 — so the caller passes it so.

## `@CUECARD_LIFE`, verbatim and in the table's order.
const LIFE: Array[String] = [
	"%s life points",
	"%s life points and poison counters",
	"Your life points",
	"Your life points and poison counters",
	"%s life points (opponent is Lich'd)",
	"%s life points and poison counters (opponent is Lich'd)",
	"Your life points (you are Lich'd)",
	"Your life points and poison counters (you are Lich'd)",
]

## `@CUECARD_MANAPOOL`'s two shapes; the seven kinds follow.
const POOL_THEIRS := "%s mana pool: amount of %s"
const POOL_YOURS := "Your mana pool: amount of %s"

## OURS, where 1997 has no table to speak for: at a private hotseat table
## nobody is "you" and nobody is "the opponent" — both registers are named
## — so a named Lich'd register says only that ([method life]).
const LICHD_NAMED := "(Lich'd)"
const LICHD_OPPONENT := "(opponent is Lich'd)"

## OUR OWN LINES under a Lich'd register's hint, which 1997 does not have:
## what the Lich Register counts, and the life total it hides from a
## player who took the Lich without paying its price.
const CARDS_IN_PLAY := "Cards in play: %d"
const LIFE_UNDER_A_LICH := "Life: %d"

## The seven kinds of `@CUECARD_MANAPOOL`, in the table's order. Our panel
## has six rows: `Artifact` (mana only artifacts may be paid with) is
## counted on the Colorless row.
const POOL_KINDS: Array[String] = [
	"Colorless", "Black", "Blue", "Green", "Red", "White", "Artifact",
]


## The life register's cue card. [param whose] is "" for the viewer's own
## register, else the name that fills `%s`. [param both_named]: a private
## hotseat table, where the named register may be the reader's own
## ([constant LICHD_NAMED]).
static func life(whose: String, poisoned: bool, liched: bool, both_named := false) -> String:
	var index := (4 if liched else 0) + (0 if whose != "" else 2) + (1 if poisoned else 0)
	var line := LIFE[index]
	if both_named:
		line = line.replace(LICHD_OPPONENT, LICHD_NAMED)
	return line % whose if line.contains("%s") else line


## The mana pool's cue card for one row's [param color] (an
## [enum Mtg.ManaColor]).
static func pool(whose: String, color: int) -> String:
	var kind := kind_name(color)
	if whose == "":
		return POOL_YOURS % kind
	return POOL_THEIRS % [whose, kind]


## 1997's word for one pool row.
static func kind_name(color: int) -> String:
	match color:
		Mtg.ManaColor.B: return POOL_KINDS[1]
		Mtg.ManaColor.U: return POOL_KINDS[2]
		Mtg.ManaColor.G: return POOL_KINDS[3]
		Mtg.ManaColor.R: return POOL_KINDS[4]
		Mtg.ManaColor.W: return POOL_KINDS[5]
	return POOL_KINDS[0]
