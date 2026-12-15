class_name LichRegister
extends RefCounted
## THE LICH REGISTER — the life register of a player who has Lich in play
## (`docs/duel-todo.md` §6.5; built 2026-12-15).
##
## `Duel.hlp`, topic **Lich Register**: *"When a player has the enchantment
## Lich in play, the Life Register becomes superfluous. In its place, we
## substitute the Lich Register. This notes how many cards you have in
## play, including the Lich card itself. ... Poison counters, if the player
## has accumulated any, are still displayed (and they can still end the
## duel). You can still right-click on this alternate register and select
## Flip to Face to see the player's face."*
##
## THE TWO 1997 SOURCES DISAGREE ABOUT THE NUMBER, AND THE OWNER CHOSE THE
## HELP'S (2026-12-15). The MicroProse `Magic.exe` the Manalink sources
## patch paints the register's own ground, then `Duelart/LIFE_liched.pic`
## over the whole window, then the poison counters — and skips both draws
## of the number while the player is Lich'd (its life window's WM_PAINT,
## 0x4977ec; the skip at 0x497aeb). That is the last MicroProse build, not
## Shandalar 1.3's; which build the help describes is not known. Shown both
## — the picture alone, and the picture with the cards in play — the owner
## took the second: under a Lich the life total means nothing and the count
## is the number that ends the duel.
##
## THE PICTURE is `Life_Liched.pic`, 120x88 like the other register
## grounds, imported as `life_liched` (`tools/import_original.py`). A skin
## without it — no 1997 skin at all, or one made before 2026-12-15 — leaves
## the register the life register it was ([method DuelScreen.
## _lich_register_up]); the picture is fitted by the rule every register
## ground follows ([method DuelistFace.shown_region]).

## The card that makes its controller Lich'd.
const CARD_NAME := "Lich"

## The skin key of the picture.
const SKIN_KEY := "life_liched"


## Does [param pid] have Lich in play? Read off the battlefield, which
## every seat sees — a LAN guest's projected table answers it as the
## referee's does — not off the engine's player flags.
static func is_liched(game: MtgGame, pid: int) -> bool:
	if game == null or pid < 0 or pid >= game.players.size():
		return false
	for inst in game.players[pid].battlefield:
		if inst != null and inst.data != null and inst.data.card_name == CARD_NAME:
			return true
	return false


## *"How many cards you have in play, including the Lich card itself"* —
## the cards a point of damage can take: tokens are not cards, and the
## Lich's own clause sacrifices nontoken permanents only
## (`cards/sets/2ed/lich.gd`).
static func cards_in_play(game: MtgGame, pid: int) -> int:
	var count := 0
	for inst in game.players[pid].battlefield:
		if inst != null and not inst.is_token:
			count += 1
	return count


## The Lich picture, or null while the skin has none.
static func picture() -> Texture2D:
	return GameSkin.texture(SKIN_KEY)
