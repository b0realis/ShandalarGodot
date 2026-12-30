class_name PadFocus
extends RefCounted
## A WINDOW TELLS THE PAD THAT IT OPENED. `[QoL]`, campaign 2026-12-30 (a
## player: *"improve auto-focus tied to pop-up events so that you
## automatically are focused on answering the current option"*).
##
## The pad's pointer followed only a window that took the keyboard's focus,
## and most of the duel's do not: a focused button answers Space, which is
## the Situation Bar's there. So every window says it opened — [OriginalDialog]
## for all that are made of it, [UiChrome]'s popups, the graveyard view, the
## adventure's panes — and the pad layer ([PadControls]) puts the pointer on
## the first answer, and back where it was once the window is gone.
##
## The layer is looked up by its place in the tree: a tool that parses these
## windows has no autoloads. Nothing happens while the mouse has the pointer.

## The control a window wants the pointer on first (a [Control]), when that
## is not the first one in it.
const FIRST := &"pad_first"
## The same question drawn anew (a discard's tick redraws its window) says
## the same thing here, and the pointer stays on its line.
const SAME := &"pad_same"


## [param window] is on the screen now. [param renewed]: it was before, and
## what it holds has changed.
static func opened(window: Control, renewed := false) -> void:
	if window == null or not window.is_inside_tree():
		return
	var layer := window.get_node_or_null(^"/root/PadControls")
	if layer != null:
		layer.call(&"opened", window, renewed)
