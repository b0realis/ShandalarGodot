class_name EffectCards
extends RefCounted
## THE 1997 EFFECT CARD on the duel screen — `Show invisible effects`
## (Ctrl+I), campaign 2026-12-15.
##
## A small card in the original's own yellow frame (`Cardbk_Special.pic`,
## the skin's `card_frame_special`), wearing the picture of the card the
## effect came from and titled with the effect's 1997 family (`PowerUp
## Effect`), standing behind the permanent it affects exactly as an Aura
## does. That is the owner's own 1997 reference — Urza's Avenger with the
## yellow `Ability Effect` card behind it (docs/duel-screen-design.md,
## forty-first pass), the picture the Aura fan was measured off. [1997]
## `Duel.hlp`, **Effect Card**: *"It is for information only; neither
## player can interact with an Effect Card."*
##
## What is on the table comes from [EffectNotes] (through [method
## MtgGame.effect_notes_on] and [method MtgGame.effect_notes_loose], which
## a LAN table's projection answers from its view): it reads the engine and
## writes nothing. This file turns a note into the reminder card the fan
## already knows how to draw ([method DuelScreen._ghost_card]) and holds
## the switch's button under the large card.
##
## THE SWITCH is the 1997 one, under the 1997 executable's own registry
## name ([constant TOGGLE], [DuelOptions.MENU_TOGGLES]): off by default,
## flipped by the Territory menu's and the small card's menu entry, by
## Ctrl+I, and by [method button]. Off, the table is exactly what it was
## before effect cards were built.
##
## WHAT 1997 DID AND WE DO NOT, said once: in 1997 these cards were ALWAYS
## on the table and the switch only added a second family, the bookkeeping
## cards of a permanent's own standing rules (titled `Invisible Effect` in
## the 1997 card data: Nightmare's power and toughness, Kormus Bell's
## swamps). Here the switch shows the first family (the owner's rule: a new
## thing is a switch whose default is the game as it was) and the second is
## not built — each card would only repeat a visible permanent's text.
##
## SIMPLIFIED (docs/ROADMAP.md, "Show invisible effects"): the first slice
## only — pumps and weakenings, abilities granted until end of turn,
## regeneration shields, destruction at end of turn, delayed triggers. The
## kinds left for later are listed in [EffectNotes]'s header; a player's
## damage shields stay with the portrait's shield chip.

## The setting — the 1997 executable's own registry name.
const TOGGLE := "ShowInvisibleEffectCards"
## The key that flips it ([Controls]).
const ACTION := "duel_invisible"
## A reminder card's set code: what tells the frame code this is an effect
## card ([method MiniCard.frame_skin_key]).
const SET_CODE := "fx"
## The skin's key for the 1997 frame (`Cardbk_Special.pic`).
const FRAME_KEY := "card_frame_special"
## The frame's color where a skin has no such picture — the damage
## marker's own yellow, the manual's *"yellow 'card'"* (p.119).
const YELLOW := Color(0.95, 0.80, 0.25)
## On an effect card's definition: the name of the card whose picture it
## wears, "" for none.
const SOURCE_META := &"effect_source"
## The node names of an effect card behind a permanent and of one with no
## permanent under it.
const FAN_NAME := "EffectCard%d"
const LOOSE_NAME := "LooseEffectCard"
## The big card's type line: `Effect — Giant Growth`, `Effect` alone when
## the source may not be named.
const TYPE_WORD := "Effect"


## Are effect cards shown — is the player's `Show invisible effects` on?
static func shown() -> bool:
	return DuelOptions.toggle(TOGGLE)


## [param notes] as the CARDS they make: the notes one named source left
## on one permanent are one card, as one resolution made one effect card
## in 1997 (Stone Giant's `Ability Effect`: *"Target creature gains flying
## until end of turn. At end of turn, target creature is destroyed."*).
## The card keeps its first note's title. Each is
## `{title, text, source, host, player}`.
static func cards(notes: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for note in notes:
		var joined := false
		if String(note["source"]) != "":
			for card in out:
				if String(card["source"]) == String(note["source"]) \
						and int(card["host"]) == int(note["host"]) \
						and int(card["player"]) == int(note["player"]):
					if not String(card["text"]).contains(String(note["text"])):
						card["text"] = "%s %s" % [card["text"], note["text"]]
					joined = true
					break
		if not joined:
			out.append(note.duplicate())
	return out


## The reminder card's definition for [param card]: built here, KEPT BY THE
## SCREEN ([member DuelScreen._effect_ghosts]) so a redraw hands the same
## object back and the slot it stands in is kept too
## ([method DuelScreen._slot_key]) — never in a static (CONTRIBUTING.md:
## no static holds a CardData).
static func build_data(card: Dictionary) -> CardData:
	var data := CardData.new(String(card["title"]), "", 0)
	data.set_code = SET_CODE
	data.oracle(String(card["text"]))
	data.set_meta(SOURCE_META, String(card["source"]))
	return data


## The name [method build_data]'s definitions are kept under.
static func key_of(card: Dictionary) -> String:
	return "%s|%s|%s" % [card["title"], card["source"], card["text"]]


static func is_effect(data: CardData) -> bool:
	return data != null and data.set_code == SET_CODE


## The card an effect card's picture is of, "" for none.
static func source_of(data: CardData) -> String:
	return String(data.get_meta(SOURCE_META, "")) if is_effect(data) else ""


## The big card's type line for an effect card.
static func type_line(data: CardData) -> String:
	var source := source_of(data)
	return TYPE_WORD if source == "" else "%s — %s" % [TYPE_WORD, source]


## The picture of the card named [param source] as the table draws it, or
## null (no such card here, or no art on this machine).
static func art_for(source: String) -> Texture2D:
	if source == "" or not CardRegistry.has_card(source):
		return null
	var probe := CardInstance.new(CardRegistry.get_card(source), -1, 0)
	return MiniCard.table_art(probe, MiniCard._card_packs())


# ------------------------------------------ the button under the large card --
#
# The owner, 2026-12-15: *"For the effect cards lets also have a button for
# them in the layout under the big card."* The reserve strip's sixth tenant
# ([member DuelScreen._qol_reserve]): the same stone face as its five
# neighbours, a glyph of a small yellow card, pressed while the effect
# cards are shown. One state with Ctrl+I and the menus' tick — all four
# doors read and write [constant TOGGLE].

## The button face, matching [constant ArrangeButton.FACE].
const FACE := Vector2(38, 30)
## The glyph, the size of the log's and the options' ([DuelLog.GLYPH]).
const GLYPH := Vector2i(24, 18)
## The little card in it: its outline, and inside it the title band's and
## the picture window's rows.
const GLYPH_CARD := Rect2i(3, 1, 18, 16)
const GLYPH_BAND_ROWS := Vector2i(3, 5)
const GLYPH_ART := Rect2i(6, 7, 12, 7)
const GLYPH_INK := Color8(28, 24, 26)
## The 1997 frame's own orange-yellow, its paler band and a dark window.
const GLYPH_FRAME := Color8(235, 160, 52)
const GLYPH_BAND := Color8(250, 214, 120)
const GLYPH_WINDOW := Color8(74, 58, 46)
## The button's words; the key the player has bound follows in brackets.
const BUTTON_WORDS := "Show invisible effects"
const BUTTON_NAME := "EffectCardsButton"

static var _glyph: ImageTexture = null


## The strip's switch. [param on_toggled] takes one bool; the button
## writes the setting itself, so the caller only redraws.
static func button(on_toggled: Callable) -> Button:
	var btn := Button.new()
	btn.name = BUTTON_NAME
	btn.toggle_mode = true
	btn.custom_minimum_size = FACE
	btn.focus_mode = Control.FOCUS_NONE
	OriginalDialog.dress_bar_button(btn)
	btn.icon = glyph()
	btn.tooltip_text = button_tip()
	btn.set_pressed_no_signal(shown())
	btn.toggled.connect(func(pressed: bool) -> void:
		DuelOptions.set_toggle(TOGGLE, pressed))
	btn.toggled.connect(on_toggled)
	return btn


## `Show invisible effects (Ctrl+I)` — the menu entry's own words and the
## key bound to it now; no brackets when no key is.
static func button_tip() -> String:
	var key := Controls.key_text(ACTION)
	return BUTTON_WORDS if key == Controls.UNBOUND else "%s (%s)" % [BUTTON_WORDS, key]


## A small yellow card — an ink outline, the frame's yellow, a paler title
## band and a dark picture window — drawn here for the reason Arrange's
## cards and the log's page are: the 1997 art has no icon for a button the
## original did not have.
static func glyph() -> ImageTexture:
	if _glyph != null:
		return _glyph
	var image := Image.create_empty(GLYPH.x, GLYPH.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for y in range(GLYPH_CARD.position.y, GLYPH_CARD.end.y):
		for x in range(GLYPH_CARD.position.x, GLYPH_CARD.end.x):
			var edge := y == GLYPH_CARD.position.y or y == GLYPH_CARD.end.y - 1 \
				or x == GLYPH_CARD.position.x or x == GLYPH_CARD.end.x - 1
			var ink := GLYPH_FRAME
			if edge:
				ink = GLYPH_INK
			elif y >= GLYPH_BAND_ROWS.x and y < GLYPH_BAND_ROWS.y:
				ink = GLYPH_BAND
			elif GLYPH_ART.has_point(Vector2i(x, y)):
				ink = GLYPH_WINDOW
			image.set_pixel(x, y, ink)
	_glyph = ImageTexture.create_from_image(image)
	return _glyph
