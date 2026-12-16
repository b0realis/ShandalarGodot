class_name RefusalText
extends RefCounted
## A REFUSAL AS A PERSON READS IT (the follow-up round of 2026-12-15). The
## owner: *"The engine's refusals start with a lowercase letter on the bar.
## - correct"* — `no more than 2 creatures can attack each combat`, `not
## enough mana for Soul Burn ({X}{2}{B})`.
##
## The engine's strings are not rewritten: they travel in the duel log (as
## the tail of a line that begins with a name), the game record, the LAN
## wire and many tests. The capital is put on at each DOOR that shows a
## refusal as a sentence of its own, by [method said]: the Situation Bar's
## refusal door ([method DuelScreen._report] — a LAN seat's `show_notice`
## and the Try out menu say theirs through it), the reason the bar puts
## after `Illegal attacker.` / `Illegal band.` / `Illegal block.`, the hint
## of a greyed menu entry, and the Test hands screen's own lines.


## [param text] with its first letter a capital. ONLY a first lowercase
## LETTER is raised: a sentence that begins with a card's name, a digit, a
## bracket or `{` is returned as it is, and nothing after the first
## character is touched.
static func said(text: String) -> String:
	if text.is_empty():
		return text
	var first := text.substr(0, 1)
	var raised := first.to_upper()
	return text if raised == first else raised + text.substr(1)
