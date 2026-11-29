class_name LanUnsupported
extends RefCounted
## THE CARDS A NETWORK TABLE CANNOT PLAY — one list, read by both the cast
## refusal and the LAN page's `Unsupported cards` tab, so the two can never
## disagree (the owner, 2026-11-29: "For LAN — let's just say Shahrazad not
## supported on LAN play").
##
## A card named here cannot be CAST at a refereed table: its script asks
## [method cast_gate] (a `CardData.castable_only_when` rider, which the
## cast, the playable mark and the computer's own check all read), and the
## referee refuses the play on its own as well ([SgPracticeMatch]). The
## card stays in hand and may be discarded or pitched like any other. At a
## local table nothing here applies.

## Card name -> why, as the sentence after "<name> — " on the LAN page.
const CARDS := {
	"Shahrazad": "it starts a separate sub-battle, which a network table cannot host. It cannot be cast in LAN play.",
}

## The mark a referee puts on the game it runs ([method mark]).
const META := &"lan_table"


## [param game] is a network table's: the referee calls this once.
static func mark(game: MtgGame) -> void:
	if game != null:
		game.set_meta(META, true)


static func is_lan(game: MtgGame) -> bool:
	return game != null and game.has_meta(META)


static func has(card_name: String) -> bool:
	return CARDS.has(card_name)


## The listed names, in alphabetical order.
static func names() -> Array[String]:
	var out: Array[String] = []
	out.assign(CARDS.keys())
	out.sort()
	return out


## "<name> — <why>", the LAN page's line for [param card_name].
static func line(card_name: String) -> String:
	return "%s — %s" % [card_name, String(CARDS.get(card_name, ""))]


## Every line of the LAN page's list, in [method names]' order.
static func lines() -> Array[String]:
	var out: Array[String] = []
	for card_name in names():
		out.append(line(card_name))
	return out


## What a player is told when the cast is refused.
static func sentence(card_name: String) -> String:
	return "%s is not supported in LAN play." % card_name


## Why [param card_name] may not be cast in [param game], "" when it may:
## a listed card at a network table.
static func refusal(game: MtgGame, card_name: String) -> String:
	if is_lan(game) and CARDS.has(card_name):
		return sentence(card_name)
	return ""


## The rider a listed card's script hangs on itself:
## `.castable_only_when(LanUnsupported.cast_gate("Shahrazad"))`.
static func cast_gate(card_name: String) -> Callable:
	return func(game: MtgGame, _pid: int) -> String:
		return refusal(game, card_name)
