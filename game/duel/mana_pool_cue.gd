class_name ManaPoolCue
extends Control
## The mana pool panel's holder, with a hover hint PER ROW (2026-12-15):
## `@CUECARD_MANAPOOL` names the kind of mana under the pointer
## ([RegisterCues]), and one Control has one `tooltip_text`. A line set on
## `tooltip_text` — the pay-by-hand hint — still wins over the rows'.

## `func(at: Vector2) -> String`: the cue card for the point under the
## pointer, in this control's own coordinates.
var cue := Callable()


func _get_tooltip(at_position: Vector2) -> String:
	if tooltip_text != "":
		return tooltip_text
	if cue.is_valid():
		return String(cue.call(at_position))
	return ""
