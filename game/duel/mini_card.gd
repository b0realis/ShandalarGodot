class_name MiniCard
extends Button
## THE SMALL CARD — every large CardPreview has this counterpart, and it
## is the single generator for every card on the table: the battlefield,
## the piles, and the hand stack all render MiniCards, so a played card
## is never a different size or style from one in hand.
##
## What it draws (the owner's specification, matching the original):
## - a border of the card's own frame texture, with its TOP BORDER as the
##   title bar,
## - the card's art, smaller,
## - the name on that top bar — YELLOW when the card can be cast right
##   now, WHITE when it can't,
## - diagonal mana stripes for every colour the card can produce,
## - the SUMMONING-SICKNESS SPIRAL (the original's Summon.pic) over the
##   art of a creature that can't act yet,
## - power/toughness at the art's bottom-right corner,
## - the 1997 SMALL-CARD STATE overlays (see [enum State]),
## - the COUNTER STONES (the original's `Cardcounters.pic`) in a row just
##   under the title bar, one stone per KIND of counter with the count
##   beside it, and the `@CUECARD_COUNTERS_*` line on the cue card —
##   [CounterMarks], [method _rebuild_counter_chips]; 2026-09-08 [1997],
## - while combat damage is being divided, the points ASSIGNED SO FAR to
##   this card, in the damage marker's place and its own colour — [member
##   pending_damage]; 2026-09-08 [QoL], the 1997 game showed nothing,
## - and, when the card it draws is DESTROYED, the `Dying` cracks over the
##   square it is swept from — [DeathMark], raised from this widget's own
##   [method _on_game_event] because by the next frame there is no widget
##   left to raise it.
##
## Deliberately a Button: free hover/focus/press behavior and gamepad
## focus navigation for the console/TV target.

## What the frame says about this card RIGHT NOW. The colour code is the
## MANUAL's, not s30's — p.128: *"Mandatory effects are highlighted in
## orange, while optional effects are in yellow."* p.115/p.120/p.126 use
## one word, *highlighted*, for every "you may act on this" cue (a
## castable hand card, an attack-eligible creature, an eligible blocker, a
## legal target, an activatable permanent), which is why they all collapse
## into one OPTIONAL state instead of s30's four separate yellows and
## oranges (`duel.go:3302-3377`). GREEN for "committed" is [s30]'s hue —
## the original leaves no evidence either way, and green-means-locked-in
## is what our old SELECTED already meant.
##
## CASTABLE / TARGET / SELECTED are kept as ALIASES of the states that
## replaced them so in-flight callers keep compiling.
enum Highlight {
	NONE,
	OPTIONAL,        ## you MAY act on this (manual p.115/p.120/p.126)
	MANDATORY,       ## you MUST act on this (manual p.128)
	COMMITTED,       ## already chosen: a pending attacker, an assigned blocker
	TARGET_LEGAL,    ## a legal target for the spell being aimed
	TARGET_CHOSEN,   ## a target you have already picked for it
	CASTABLE = OPTIONAL,
	TARGET = TARGET_LEGAL,
	SELECTED = COMMITTED,
}

## NINE of the ten states `@CUECARD_SMALLCARD` (`UIStrings.txt:732`) says
## a card on the table can be in — the original's own vocabulary, and the
## reason this widget draws overlays at all. [constant STATE_CUE] carries
## the verbatim strings; [constant STATE_SPRITE] the skin key of the art
## that ships for each. The tenth, `Damage to player`, is the damage
## marker's ([DamageMarker]); [method active_states] says why. `Phased`
## joined on 2026-10-03 (Pack 8), when the board began drawing phased-out
## permanents — see [method _refresh_phased].
enum State {
	SUMMONING_SICK,   ## "Summoning sickness"           — Summon.pic spiral
	DAMAGE,           ## "Damage: %d"                   — Damage.pic dagger
	DYING,            ## "Dying"                        — Dying.pic cracks
	WILL_UNTAP,       ## "This card will untap"         — WillUntap.pic arrow
	NOT_OWNED,        ## "Card is not controlled by owner" — no art shipped
	IS_TARGET,        ## "Is a target"                  — Target.pic crosshair
	CANT_TARGET,      ## "Can't target this"            — CantTarget.pic slash
	TARGET_AGAIN,     ## "Is a target, can't target again"
	PHASED,           ## "Phased"                       — no art shipped
}

## The engine card this widget shows. The widget never mutates it.
var instance: CardInstance

## Optional presentation-only crop used by the Deck Builder when a set
## filter selects a particular reprint. It never changes CardData or the
## name-based deck identity.
var art_override: Texture2D = null

## Where pack art comes from — the `CardPacks` autoload unless something
## else is set ([method table_art]). Tests hand in a stand-in, because the
## suite's packs are metadata-only and carry no pictures.
var packs_service: Object = null

## OPTIONAL game reference, set by whoever builds the widget when it has
## one (the duel screen does; the deck builder, the help screen and the
## pile views do not). Two of the 1997 card states — "Is a target" and the
## Winter-Orb caveat on "This card will untap" — are questions about the
## GAME, not about the card, and they simply do not draw without it. The
## widget still never mutates anything.
var game: MtgGame = null:
	set(value):
		if game == value:
			return
		# THE CARD HEARS ITS OWN DEATH. `MtgGame.event_occurred` is the one
		# thing on the engine side a widget may listen to (the class docs
		# on [signal MtgGame.event_occurred] say so: *"the UI layer
		# receives the same events ... so animations can mirror exactly
		# what the rules saw"*), and it is what raises the 1997 `Dying`
		# mark — see [method _on_game_event]. Probes never reach here:
		# `dispatch_event` emits the signal only `if not _probing`, so the
		# AI's search cannot leave marks on the table.
		# The widget listens through its game's [DeathRelay], never on the
		# signal itself: see that class for why.
		if game != null:
			DeathRelay.of(game).cards.erase(get_instance_id())
		game = value
		if game != null:
			DeathRelay.of(game).cards[get_instance_id()] = true
		if _name_label != null:
			refresh()


## THE DEATHS REACH THE WIDGETS ON THE MAIN THREAD ONLY (2026-12-10, the duel
## soak under the 1997 rules: "Error calling from signal 'event_occurred' to
## callable: 'Button::_on_game_event': Method not found"). Each widget used
## to connect itself to [signal MtgGame.event_occurred]. When the computer
## thinks on a thread of its own ([ThinkGate]) that signal is raised on its
## thread, while the main thread goes on drawing and frees the widgets an
## earlier redraw let go; a widget caught between losing its script and
## losing its connection was called with neither. Now one relay per game, a
## [RefCounted] the screen never frees, is the only listener: on the
## computer's thread it only keeps itself for the main thread ([method
## ThinkGate.hold]); on the main thread it walks the widgets by instance id,
## so a widget already freed is passed over, not called.
class DeathRelay extends RefCounted:
	const META := &"mini_card_death_relay"
	## The listening widgets' instance ids; read and written on the main
	## thread only.
	var cards := {}

	## The game's relay, made and connected with its first widget.
	static func of(g: MtgGame) -> DeathRelay:
		if g.has_meta(META):
			return g.get_meta(META)
		var relay := DeathRelay.new()
		g.set_meta(META, relay)
		g.event_occurred.connect(relay.heard)
		return relay

	func heard(event: GameEvent) -> void:
		if event == null or event.type != Mtg.EventType.DIES:
			return
		if ThinkGate.hold(heard.bind(event)):
			return
		for id: int in cards.keys():
			var card := instance_from_id(id) as MiniCard
			if card == null:
				cards.erase(id)
				continue
			card._on_game_event(event)

## Face-down rendering: the original card back when the 1997 skin is
## imported, a plain dark frame otherwise. A face-down widget shows no
## name, no art, no mana stripes, no tooltip and no state overlay — and,
## being a fact about the permanent and not about the card, that it is
## TAPPED: the turn, the dark bar and the mark ([method wants_rotation]).
##
## TWO DIFFERENT QUESTIONS REACH THIS ONE FLAG, and the builder answers
## both before it sets it:
##
## * **The card is face down IN THE GAME** — [member
##   CardInstance.face_down], an Illusionary Mask creature. Until
##   2026-09-04 nothing carried that onto the widget, so a masked creature
##   was drawn with its NAME, its ART, its oracle text and its printed
##   mana stripes on show: precisely what the card exists to hide
##   (`docs/card-states.md` §5.1). [method DuelScreen._make_card] and
##   [method CardPile._make_card] copy it now.
## * **This VIEWER may not see the card** — the hidden-hand rule. That is
##   why the flag lives on the WIDGET and not on the instance: the same
##   card is open to one seat and shut to the other.
##
## **WHO MAY LOOK IS NOT A QUESTION THIS ENGINE ANSWERS.** There is no
## per-seat visibility model in `engine/` — no `may_look_at(pid, inst)`,
## no viewer on [MtgGame] — and [member CardInstance.face_down] is a
## single global bool that `recalculate()` uses to blank the card's
## characteristics for EVERYBODY (CR 708.2: a 2/2 colourless creature with
## no name and no abilities). So a face-down permanent is drawn as a card
## back **to every seat, its controller's included** — the one reading
## that cannot leak. CR 708.2 would let a controller look at their own;
## the day the engine grows a viewer that can be relaxed here, and until
## then the ID tag (`Show ID tags`, which a face-down card still draws on
## purpose) is what tells two masked creatures apart.
var face_down := false:
	set(value):
		if face_down == value:
			return
		face_down = value
		# Same guard as [member castable]: during `_init` the face does
		# not exist yet and the constructor's own `refresh()` is coming.
		if _name_label != null:
			refresh()

## Wear [constant State.DYING] regardless of what the instance says.
##
## Set on ONE widget only — the ghost inside a [DeathMark], the card that
## has just been destroyed, held over its square for a beat. The state it
## forces is a fact about a permanent that is no longer on the battlefield
## at all, so no predicate here could derive it; the alternative was to
## make [method _state_active] read the graveyard, which would put the
## cracks on every card in it.
var force_dying := false

## COMBAT DAMAGE ASSIGNED TO THIS CARD SO FAR, while the player is still
## dividing it — the running count [DuelScreen] keeps in `_damage_picks`
## (and, for a *"divided as you choose"* spell, the dialled amount on the
## slot's [TargetRef]). Drawn in the damage marker's place, dagger and
## number both in [constant PENDING_COLOR], so the eye that knows the
## salmon "2" beside the dagger means *wounded* reads the ice-blue "2" as
## *about to be*. Zero draws nothing; the screen sets it on every rebuild
## ([method DuelScreen._make_card]) and it goes back to zero with the
## rebuild that follows the submit. [QoL], 2026-09-08 — the owner's
## note: *"during combat and I have to distribute combat damage amongst
## creatures I cannot see which point went where"*. The 1997 game did
## not show it either; nothing here is a port.
var pending_damage := 0:
	set(value):
		if pending_damage == value:
			return
		pending_damage = value
		if _pending_count != null:
			_refresh_pending()

## THE `Don't auto tap this card` MARK ON THE CARD ITSELF (the owner,
## 2026-11-11): the tap arrow struck through in red at the card's middle
## right ([NoAutoTapMark]). The screen sets it on a rebuild ([method
## DuelScreen._make_card]) for a marked card of a seat at the screen while
## the reserve strip's switch shows the marks; built the first time it is
## wanted, and drawn UNDER the damage marker, which it would otherwise
## cover on a wounded Llanowar Elves.
var no_auto_tap := false:
	set(value):
		if no_auto_tap == value:
			return
		no_auto_tap = value
		if value and _no_auto_tap_mark == null:
			_no_auto_tap_mark = NoAutoTapMark.for_card()
			add_child(_no_auto_tap_mark)
			if _damage_icon != null:
				move_child(_no_auto_tap_mark, _damage_icon.get_index())
		if _no_auto_tap_mark != null:
			_no_auto_tap_mark.visible = value
var _no_auto_tap_mark: TextureRect = null

## THE `Choose the mana for its payments` MARK (2026-11-30): the same tap
## arrow, not struck through, on a pale blue disc just under the middle
## right ([method NoAutoTapMark.for_card] with `struck` false). Set by the
## screen beside [member no_auto_tap] ([method DuelScreen._shows_choose_mana]),
## built the first time it is wanted, under the damage marker too.
var chooses_mana := false:
	set(value):
		if chooses_mana == value:
			return
		chooses_mana = value
		if value and _choose_mana_mark == null:
			_choose_mana_mark = NoAutoTapMark.for_card(false)
			add_child(_choose_mana_mark)
			if _damage_icon != null:
				move_child(_choose_mana_mark, _damage_icon.get_index())
		if _choose_mana_mark != null:
			_choose_mana_mark.visible = value
var _choose_mana_mark: TextureRect = null

## The colour of the damage still to come — cool where marked damage is
## warm ([member _damage_count]'s salmon), and not the yellow of the
## OPTIONAL ring the same card is wearing while it is a candidate.
const PENDING_COLOR := Color(0.45, 0.88, 1.0)

## The damage marker's dagger RE-INKED in [constant PENDING_COLOR]:
## each opaque pixel's brightness kept, its hue replaced. A `modulate`
## over the pink blade came out grey and read as the ordinary dagger at
## a glance, which is the one thing this mark must not do. One texture
## for every card, cut once.
static var _pending_dagger: Texture2D = null

static func pending_dagger() -> Texture2D:
	if _pending_dagger != null:
		return _pending_dagger
	var plain := masked_sprite(STATE_SPRITE[State.DAMAGE])
	if plain == null:
		return null
	var img := plain.get_image()
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var px := img.get_pixel(x, y)
			if px.a <= 0.0:
				continue
			# 0.25..1.0 of the colour, so the dark edges of the blade stay
			# an outline and never vanish into the art.
			var lum := 0.25 + 0.75 * px.get_luminance()
			img.set_pixel(x, y, Color(PENDING_COLOR.r * lum,
				PENDING_COLOR.g * lum, PENDING_COLOR.b * lum, px.a))
	_pending_dagger = GameSkin.texture_of(img, Vector2i(plain.get_size()))
	return _pending_dagger

var _highlight: int = Highlight.NONE

# Child controls of the mini-card face (built once in _init): the original
# renders every battlefield permanent as a REAL little card — name strip,
# ART, P/T — so we do too (art via GameSkin.card_art, fetched by
# tools/fetch_card_art.py; a quiet identity color when absent).
var _name_label: Label = null
var _name_band: ColorRect = null
var _band_texture: TextureRect = null
var _art: TextureRect = null
var _art_frame: Panel = null
var _art_placeholder: ColorRect = null
var _pt_label: Label = null
var _status_label: Label = null
var _sick_spiral: TextureRect = null
var _damage_icon: TextureRect = null
var _damage_count: Label = null
## THE COUNTER ROW under the title bar — see [method _rebuild_counter_chips].
var _counter_row: Control = null
## The damage-division preview, dagger and number — see [member pending_damage].
var _pending_icon: TextureRect = null
var _pending_count: Label = null
## "prevent 3" over the art while the card carries a prevention pool —
## see [method _refresh_shield]. Built on first need.
var _shield_words: Label = null
## The `Show ID tags` overlay — see [constant DuelOptions.MENU_TOGGLES].
var _id_tag: Label = null
var _badges: HBoxContainer = null
var _stripes: Control = null
## THE TWO LETTERED HALVES OF THE TAP CUE — the dark title bar and the
## [constant TAPPED_MARK] on it. See [method shows_tap_mark].
var _tap_wash: ColorRect = null
var _tap_mark: Label = null
## The PHASED cue's two halves ([method _refresh_phased]), built the first
## time a card phases out — nearly no card ever does.
var _phase_wash: ColorRect = null
var _phase_mark: Label = null
## State overlay -> its TextureRect (see [enum State]). Built once.
var _overlays: Dictionary = {}
## The targeting states the DUEL SCREEN pushes down (they are questions
## about the prompt in progress, not about the card): one of
## [constant State.CANT_TARGET], [constant State.TARGET_AGAIN] or -1.
var _target_state: int = -1

## Can its controller cast this right now? Drives the name colour
## (yellow vs white) exactly as the original's hand list does.
var castable := false:
	set(value):
		castable = value
		if _name_label != null:
			_name_label.add_theme_color_override("font_color", name_color())

## Is the pointer on this card's ROW? In a pile the widget is
## mouse-transparent (the row's holder Button takes the click), so the
## pile pushes the state here. Hover LIGHTENS the face. [QoL] In hand,
## the name stays tied to castability: a yellow hover on an unaffordable
## card looked like a promise it could be cast (issue #3). Other zones keep
## their yellow hover, where there is no hand-castability promise.
var hovered := false:
	set(value):
		if hovered == value:
			return
		hovered = value
		if _name_label != null:
			_name_label.add_theme_color_override("font_color", name_color())
		_apply_modulate()

## Card frame tints per color mask (single colors; gold for multicolor,
## grey for colorless, brown for lands) — evoking the original's frames.
const FRAME_COLORS := {
	Mtg.ManaColor.W: Color(0.85, 0.82, 0.68),
	Mtg.ManaColor.U: Color(0.35, 0.50, 0.78),
	Mtg.ManaColor.B: Color(0.30, 0.26, 0.32),
	Mtg.ManaColor.R: Color(0.72, 0.32, 0.22),
	Mtg.ManaColor.G: Color(0.30, 0.52, 0.34),
}
const FRAME_GOLD := Color(0.78, 0.65, 0.25)
## The rule around a card's art window — the frames' own gold/tan bevel.
const ART_BEVEL := Color8(198, 170, 116)
const FRAME_ARTIFACT := Color(0.55, 0.55, 0.58)
const FRAME_LAND := Color(0.52, 0.42, 0.30)

const HIGHLIGHT_COLORS := {
	Highlight.NONE: Color(0.10, 0.09, 0.08),
	Highlight.OPTIONAL: Color(0.95, 0.80, 0.25),        # yellow — you MAY
	Highlight.MANDATORY: Color(0.95, 0.55, 0.10),       # orange — you MUST
	Highlight.COMMITTED: Color(0.35, 0.85, 0.35),       # green — locked in
	Highlight.TARGET_LEGAL: Color(0.95, 0.80, 0.25),
	Highlight.TARGET_CHOSEN: Color(0.35, 0.85, 0.35),
}
## Border width per state. s30 makes exactly one width distinction and it
## is worth keeping: a CHOSEN target draws thicker than a legal one
## (`duel.go:3302-3377`, block 5 — w3 selected, w2 legal).
const HIGHLIGHT_WIDTH := {
	Highlight.NONE: 1,
	Highlight.OPTIONAL: 2,
	Highlight.MANDATORY: 2,
	Highlight.COMMITTED: 2,
	Highlight.TARGET_LEGAL: 2,
	Highlight.TARGET_CHOSEN: 3,
}

## `@CUECARD_SMALLCARD` VERBATIM (`UIStrings.txt:732`, latin-1 — GNU grep
## prints nothing without `-a`). These are the words the original used, and
## they are what this widget's tooltip says. Do not paraphrase them.
const STATE_CUE := {
	State.SUMMONING_SICK: "Summoning sickness",
	State.DAMAGE: "Damage: %d",
	State.DYING: "Dying",
	State.WILL_UNTAP: "This card will untap",
	State.NOT_OWNED: "Card is not controlled by owner",
	State.IS_TARGET: "Is a target",
	State.CANT_TARGET: "Can't target this",
	State.TARGET_AGAIN: "Is a target, can't target again",
	State.PHASED: "Phased",
}
## Skin key of the 1997 art for each state that ships one. "Card is not
## controlled by owner" has NO art in the original's set — it is drawn as a
## mark on the status line instead, so nothing here is invented.
## `Target.pic` serves two masters and is imported ONCE, under
## `target_cursor`: the duel screen's targeting cursor takes its raw image
## half, this takes the decoded sprite.
const STATE_SPRITE := {
	State.SUMMONING_SICK: "summon_sick",
	State.DAMAGE: "damage_marker",
	State.DYING: "state_dying",
	State.WILL_UNTAP: "state_will_untap",
	State.IS_TARGET: "target_cursor",
	State.CANT_TARGET: "state_cant_target",
	State.TARGET_AGAIN: "target_cursor",
}
## The status line's two lettered marks. **THEY ARE ASCII ON PURPOSE**, and
## the reason was measured in the thirty-eighth pass rather than guessed:
## `Font.get_glyph_index` was asked for every symbol this widget might
## want, in all three fonts it can end up with, and
##   * U+27F3 ⟳ (the tap glyph this line used to carry) is **glyph 0 —
##     missing — in ALL THREE**, including `ThemeDB.fallback_font`. It has
##     been drawing a tofu box on every tapped card since it landed;
##   * U+21C4 ⇄, U+2194 ↔, U+25CF ● and U+25B2 ▲ are missing from the
##     fallback font too, so a no-skin build boxes them as well;
##   * `font_title` (MagicMedieval) carries LETTERS AND LITTLE ELSE — even
##     `«` and `*` come back as glyph 0.
## The intersection that renders everywhere is plain ASCII, so plain ASCII
## is what the small card letters. The 1997 cue card carries the full
## sentence one hover away, which is where the vocabulary belongs.
const TAPPED_MARK := "(T)"
## **THE DARK TITLE BAR OF A TAPPED CARD** — one of the three cues every
## tapped permanent now wears, alongside the 90° turn and [constant
## TAPPED_MARK]. It began (2026-09-03) as a SUBSTITUTE for a turn a
## clipped `CardPile` row could not perform; the pile turns its rows now,
## and the owner kept the bar anyway: *"Cards should tap even in the stack
## — and show tapped symbol along with being darker."* See
## [method shows_tap_mark] for what each of the three is for.
##
## A wash rather than a heavier `modulate`: the bar's background is the
## card's own frame TEXTURE (tan marble, and light), so what the eye picks
## out down a stack of five overlapping cards is the two dark bars among
## the pale ones. Dimming the whole widget by another quarter cannot do
## that — it was already dimming by a quarter when the owner reported the
## cards "do not tap visually".
const TAPPED_WASH := Color(0.02, 0.02, 0.04, 0.55)
## Room [constant TAPPED_MARK] takes at the left end of the title bar. The
## name gives way by exactly this much while the mark is up, so every
## name in a pile still starts on the same left rule and the marked rows
## line up as a COLUMN — which is what makes them readable as a group.
## (On a TURNED card the same column runs down the card's right edge; the
## mark rotates with everything else it rides on.)
const TAP_MARK_W := 17.0
## "Card is not controlled by owner" — one of the two states on the
## original's list with no art of its own (Phased is the other), so it is
## lettered rather than invented.
const NOT_OWNED_MARK := "stolen"
## The three CENTRE stamps are mutually exclusive: the original draws ONE
## over a card's art, and this is the order it wins in (a refusal beats a
## re-pick beats a plain target).
const CENTRE_STAMPS: Array[int] = [State.CANT_TARGET, State.TARGET_AGAIN,
	State.IS_TARGET]


## Battlefield mini-card size — measured off the owner's reference
## screenshot: ~11.6% x 14.6% of the screen (nearly square, art-dominant).
##
## **THIS IS THE ONLY CARD SIZE IN THE GAME.** Table, hand, piles,
## graveyard, exile, ante, the deck builder's grid: one dimension
## everywhere, never rescaled, and the only transform a card may wear is
## the 90° TAP ROTATION (which keeps the size and merely swaps the
## FOOTPRINT its holder reserves). `tests/ui/test_card_dimensions.gd`
## measures that on real widgets after a real layout pass.
const SIZE := Vector2(132, 106)

## One font size for EVERY card name (table cards and hand rows alike);
## names that don't fit are ellipsized, never scaled down.
const NAME_FONT_SIZE := 11

## Width the title bar has for letters: [constant SIZE].x less the name
## label's own insets (6 left, 4 right; see [method _build_face]).
const NAME_ROOM := SIZE.x - 10.0


## [QoL] THE NAME AS THE BAR CAN CARRY IT. A long name is trimmed with an
## ellipsis and the font never shrinks — right for the twenty-odd names
## in the pool that overrun the bar on their own, and useless for a
## FAMILY: every Circle of Protection trimmed to *"Circle of Protection:
## …"* and the 2026-09-06 playtest could not tell the six apart on the
## Inventory row. A family name ("Circle of Protection: Red") that will
## not fit keeps its distinguishing half whole and shortens the family to
## its initials — *CoP: Red*, which is what the era's players wrote
## anyway. A name that fits, or has no family, is untouched.
static func bar_title(card_name: String, font: Font,
		room := NAME_ROOM) -> String:
	var colon := card_name.find(": ")
	if colon <= 0 or font == null:
		return card_name
	if font.get_string_size(card_name, HORIZONTAL_ALIGNMENT_LEFT, -1,
			NAME_FONT_SIZE).x <= room:
		return card_name
	var initials := ""
	for word in card_name.left(colon).split(" ", false):
		initials += word[0]
	return "%s:%s" % [initials, card_name.substr(colon + 1)]

## SIZE OF THE POWER/TOUGHNESS PAIR, and it is a MEASURED RATIO rather
## than a taste. The owner, 2026-09-03: *"The power and defense numbers on
## mini cards should be a bit more prominent (mini card builder) — like
## original"*, with a photograph of the 1997 table where a tapped Avenging
## Ghoul's **6/4** reads across the room from the card's bottom-right
## corner. Ours was 14 on a 106px card and did not.
##
## **[s30]** for the number, because it is the only source that states one:
## its battlefield card is 100x83 and it letters the pair at **20**
## (`duel.go:1360-1364`, `battlefieldCreatureStatsSize`), right-padded 3
## and standing 2 clear of the bottom edge. That is **0.241 of the card's
## HEIGHT**; on our [constant SIZE] of 132x106 the same share is 25, and
## the padding and clearance scale to 4 and 2. The eighth pass (owner's
## table-card reference) had already put the pair *"white-on-art at the
## bottom-right corner"* — this pass only makes it the size the corner was
## always meant to carry.
##
## The 1997 exe gives the shape of the card rather than the type on it:
## `set_smallcard_size` is `mainwindow_width / 8`
## (`shandalar-src/src/functions/windows.c:1088`, and the original code it
## replaces is a literal `sar eax, 3` at `Magic.exe:494d3c`), so a small
## card is an eighth of the window wide however big the window is — which
## is why a RATIO, not a pixel count, is the thing to port.
const PT_FONT_SIZE := 25

## The pair is OUTLINED, not shadowed — the zone column's finding of the
## same day, arrived at on the same evidence: the numbers sit on whatever
## art the card happens to carry, and a 1px shadow disappears on a pale
## one (`DuelScreen.PILE_COUNT_OUTLINE_SIZE`, also 4). The 1997 renderer
## backs its card text the same way in spirit — `draw_text_with_shadow`
## paints a dark copy of the glyphs before the light ones
## (`shandalar-src/src/drawcardlib/drawcardlib.c:1280-1332`) — and an
## outline is that idea made symmetric, which is what a number standing on
## four different card arts needs.
const PT_OUTLINE_SIZE := 4

## The box the pair is right-aligned inside, and it is sized for the
## WIDEST pair the pool can print (`12/12` on a pumped Craw Wurm) plus its
## outline, so the numbers never overflow the card they belong to. The
## badge row stops here — see `_build_face`.
const PT_BOX := Vector2(70, 32)
## How far the box stands off the card's right and bottom edges — s30's
## own 3 and 2 on its 100x83 card, scaled to ours.
const PT_INSET := Vector2(4, 2)

## THE SHIELD WORDS — *"prevent 3"* in red over the art of a creature
## carrying a damage-prevention pool ([member CardInstance.prevention]),
## following the pool as damage drains it and gone with it at cleanup.
## `[QoL]`, 2026-09-07: *"mini card should have some symbol like "prevent
## 3" red letter in center of the card so player knows."* ON THE
## CREATURE, not on the card drawn behind it (`DuelScreen._shield_ghost`):
## a card in the aura fan shows its title band and a sliver of its right
## edge, and its centre is exactly the part the host covers. Outlined
## like the P/T, for the same reason — red on any art.
const SHIELD_INK := Color(0.93, 0.13, 0.10)
const SHIELD_FONT_SIZE := 15
## A pool this deep is "prevent all" (Indestructible Aura writes 9999).
const SHIELD_ALL := 9999


## [param p_game] is optional and is the SAME reference [member game]
## takes — but handing it in here saves a whole extra [method refresh].
## The setter refreshes when the game changes, and the duel screen used to
## assign it one line after construction, so every card on the board was
## re-derived from scratch twice before it was ever shown (measured on the
## fortieth pass: 49µs of the 254µs a card cost to build). Set before
## [method _build_face], the setter sees `_name_label == null` and stays
## quiet; the single `refresh()` at the end then does the work once.
func _init(p_instance: CardInstance, p_game: MtgGame = null) -> void:
	instance = p_instance
	game = p_game
	custom_minimum_size = SIZE
	# SHRINK_CENTER ON BOTH AXES, AND IT IS NOT COSMETIC — it is what keeps
	# the one-size rule true inside a CONTAINER.
	#
	# Godot's `FlowContainer` and `BoxContainer` STRETCH a child carrying
	# the default `SIZE_FILL` to the height of its line
	# (`flow_container.cpp`: `if (child->get_v_size_flags() & SIZE_FILL)
	# child_size.height = line_height`). The battlefield rows are
	# `HFlowContainer`s that also hold things TALLER than a card — a tapped
	# card's holder (`SIZE.y + 8` = 140) and a five-card `CardPile` (174) —
	# so every plain card beside one of those was being stretched to 140 or
	# 174 pixels tall. (An enchanted card used to be a third such offender,
	# 106 + 16 per aura; since the forty-first pass its attachments overflow
	# UPWARD out of a wrap the size of a plain card, so it no longer makes a
	# line taller at all — see `DuelScreen.AURA_PEEK`.) Nothing
	# in this file said so and no constant carried the wrong number: the
	# card simply came out the wrong shape, with the name band, the mana
	# stripes, the badges and the P/T (all anchored as FRACTIONS of the
	# face) dragged out of place with it. That is the "the Crusade card on
	# the table looks a different height" the owner reported, measured at
	# 140 vs 106 in `test_the_whole_table_is_one_card_size`.
	#
	# Shrinking also gives a row ONE CENTRE LINE: a card pivots in place
	# when it taps instead of jumping as its holder changes shape.
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text = ""
	clip_text = false
	focus_mode = Control.FOCUS_ALL
	_apply_style()   # while there are no children to notify — see _apply_style
	_build_face()
	_tint_face()     # ...and now the face parts that call could not reach
	refresh()


## WHICH CARD'S ART THIS PERMANENT SHOWS (§2.12).
##
## Normally its own. But a land whose live basic subtype no longer matches
## the printed one — Evil Presence on a Tundra, Blood Moon over a Strip
## Mine, Magical Hack rewriting "Forest" — is, in play, that other land,
## and the picture should say so. s30 does this in `permanentArtName`
## (`duel.go:337-371`, pinned by `duel_land_art_test.go`): collect the live
## basic land subtypes, compare them with the printed set, and on any
## difference draw the first live subtype the printed card did not have.
##
## The ORIGINAL supports it from the other end. `Duel.hlp`, topic
## **Territory**, lists a card mini-menu entry for exactly this situation:
## *"**Original Type** shows you what this card was when it was cast,
## before any spells and effects changed it."* An entry that shows you what
## a card USED to be only earns its place on a table where the card in play
## already shows what it has BECOME.
##
## [QoL, issue #4] The name band identifies the current land types. The
## printed name remains in the tooltip and Showcase. CR 305.7 changes
## land types and mana abilities, NOT the card's name (CR 201); this label
## is presentation only, never an input to name-based rules.
static func art_name(inst: CardInstance) -> String:
	if inst == null:
		return ""
	var live := retuned_land_types(inst)
	# Preserve the art selection: prefer a newly gained basic type.
	for subtype in live:
		if not inst.data.subtypes.has(subtype):
			return subtype.capitalize()
	return live[0].capitalize() if not live.is_empty() else inst.data.card_name


## Live basic land types only when they differ from the printed set. Shared
## by the art, title and tooltip so they cannot disagree about a changed land.
## Keep every live type: gaining Swamp does not erase an existing Forest.
static func retuned_land_types(inst: CardInstance) -> Array[String]:
	if inst == null or not inst.is_land():
		return []
	var live: Array[String] = []
	for subtype in inst.cur_subtypes:
		if Mtg.BASIC_LAND_COLORS.has(subtype) and not live.has(subtype):
			live.append(subtype)
	if live.is_empty():
		return []
	var printed: Array[String] = []
	for subtype in inst.data.subtypes:
		if Mtg.BASIC_LAND_COLORS.has(subtype):
			printed.append(subtype)
	# The sets match: nothing has retuned this land, so it is itself.
	var changed := live.size() != printed.size()
	if not changed:
		for subtype in live:
			if not printed.has(subtype):
				changed = true
				break
	if changed:
		return live
	return []


## [QoL, issue #9] The tooltip's heading over the rules a text change
## (Magical Hack, Sleight of Mind, Quarum Trench Gnomes) rewrote; the
## printed rules follow under "Printed rules:".
const CHANGED_RULES := "Rules (changed by a text change):"


## Keep the type label short: the mana stripes share this narrow title band,
## so an appended printed name would be cut in half. The tooltip carries it.
## Outside the battlefield only the card name is shown.
static func table_title(inst: CardInstance) -> String:
	if inst == null: return ""
	var types := retuned_land_types(inst) if inst.zone == Mtg.Zone.BATTLEFIELD else ([] as Array[String])
	if types.is_empty(): return inst.data.card_name
	return _land_type_words(types)


static func _land_type_words(types: Array[String]) -> String:
	return "/".join(types.map(func(subtype: String) -> String: return subtype.capitalize()))


## The mini-card face, built once: name strip (top), art window (middle),
## status line (bottom-left) and P/T (bottom-right).
func _build_face() -> void:
	# TITLE BAR in the card's OWN colour across the top (the reference:
	# King Suleiman on blue, Dwarven Warriors on red, Savannah Lions on
	# tan) — never black. The name reads light or dark to suit the bar.
	_name_band = ColorRect.new()
	_name_band.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_name_band.offset_left = 3
	_name_band.offset_right = -3
	_name_band.offset_top = 2
	_name_band.offset_bottom = 18
	_name_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name_band)
	# With the 1997 skin the bar IS the card's own top-border texture;
	# the ColorRect underneath stays as the no-skin fallback.
	_band_texture = TextureRect.new()
	_band_texture.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_band_texture.offset_left = 3
	_band_texture.offset_right = -3
	_band_texture.offset_top = 2
	_band_texture.offset_bottom = 18
	_band_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_band_texture.stretch_mode = TextureRect.STRETCH_SCALE
	_band_texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_band_texture)
	# The NAME that stands on the bar is the last thing the face builds —
	# see the end of this function.
	_art_placeholder = ColorRect.new()
	_art_placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_art_region(_art_placeholder)
	add_child(_art_placeholder)
	_art = TextureRect.new()
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	# THE ART IS ALWAYS MINIFIED — a ~582x467 Scryfall crop into a ~110px
	# window, better than 5:1 — and a plain LINEAR filter samples one
	# source pixel per screen pixel at that ratio, which lays a regular
	# diamond lattice over fur, chainmail, foliage and lettering
	# (`docs/card-states.md` §5.6). `GameSkin.card_art` builds the chain;
	# this is what asks for it. It is the small card's own filter and
	# nothing else's: the [CardPreview] draws the same texture near its
	# native size and wants mip 0.
	_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_art_region(_art)
	add_child(_art)
	# The art window's own BEVEL — the 1997 frames draw a light rule round
	# the picture, and at mini-card size the stretched frame art loses it.
	# Redrawn here so the inset reads as a frame on all four sides.
	_art_frame = Panel.new()
	_set_art_region(_art_frame)
	_art_frame.offset_left = -1
	_art_frame.offset_top = -1
	_art_frame.offset_right = 1
	_art_frame.offset_bottom = 1
	var bevel := StyleBoxFlat.new()
	bevel.bg_color = Color(0, 0, 0, 0)
	bevel.border_color = ART_BEVEL
	bevel.set_border_width_all(2)
	_art_frame.add_theme_stylebox_override("panel", bevel)
	_art_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_art_frame)
	# KEYWORD BADGES along the card's bottom edge, left to right — s30
	# draws them at exactly this spot (pos.Y + cardH - iconSize).
	_badges = HBoxContainer.new()
	# BOTTOM_WIDE with a RIGHT LIMIT, not BOTTOM_LEFT: the row shares the
	# card's bottom edge with the P/T, and once the pair letters at
	# [constant PT_FONT_SIZE] the two really can meet on a card wearing
	# four badges. The precedence is stated rather than hoped for — the
	# NUMBERS own the corner, because they are the thing the owner asked
	# to be able to read across the table, and the row is CLIPPED at their
	# edge rather than drawn under them. A clipped fifth badge is a cost;
	# an unreadable 6/4 is the defect.
	_badges.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_badges.offset_left = 4
	_badges.offset_right = -(PT_BOX.x + PT_INSET.x)
	_badges.offset_top = -(BADGE + 3)
	_badges.offset_bottom = -3
	_badges.clip_contents = true
	_badges.add_theme_constant_override("separation", 1)
	_badges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_badges)

	# Status text ("stolen") rides just under the title bar so it never
	# collides with the badges — and to the RIGHT of the counter stones
	# when there are any ([method _rebuild_counter_chips] moves it).
	_status_label = Label.new()
	_status_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_status_label.offset_left = 5
	_status_label.offset_top = 21
	_status_label.add_theme_font_size_override("font_size", 9)
	_status_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_status_label.add_theme_constant_override("shadow_offset_x", 1)
	_status_label.add_theme_constant_override("shadow_offset_y", 1)
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_status_label)
	# DAMAGE MARKER (original: Damage.pic) at the art's bottom-right,
	# above the P/T, with the amount beside it.
	_damage_icon = TextureRect.new()
	_damage_icon.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_damage_icon.offset_left = -58
	_damage_icon.offset_top = -(PT_BOX.y + PT_INSET.y + 18)
	_damage_icon.offset_right = -30
	# THE STACK IN THIS CORNER IS DECIDED, not accidental: the dagger and
	# its number ride directly ABOVE the P/T box, so growing the pair
	# (2026-09-03) pushed them up rather than letting them cross it.
	_damage_icon.offset_bottom = -(PT_BOX.y + PT_INSET.y)
	_damage_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_damage_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_damage_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_icon.visible = false
	add_child(_damage_icon)
	_damage_count = Label.new()
	_damage_count.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_damage_count.offset_left = -30
	_damage_count.offset_top = -(PT_BOX.y + PT_INSET.y + 20)
	_damage_count.offset_right = -6
	_damage_count.offset_bottom = -(PT_BOX.y + PT_INSET.y)
	_damage_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_damage_count.add_theme_font_size_override("font_size", 12)
	_damage_count.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))
	_damage_count.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_damage_count.add_theme_constant_override("shadow_offset_x", 1)
	_damage_count.add_theme_constant_override("shadow_offset_y", 1)
	_damage_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_damage_count)

	# THE ID TAG — `Show ID tags\tCtrl+T` (`@MENU_TERRITORY` entry 18 and
	# `@MENU_SMALLCARD` entry 5, `docs/duel-todo.md` §6.3/§6.12), off by
	# default. `Duel.hlp`, **Territory**: *"toggles the display of each
	# card's unique ID code. This can be useful when you need to determine
	# exactly which of several otherwise identical cards is the target of
	# a specific spell or effect."* The 1997 executable calls it an
	# `IDTag`; the code it shows is our [member CardInstance.id], which is
	# unique for the whole duel and is what a bug report needs to quote.
	# TOP-RIGHT OF THE ART, just under the title bar — the mirror of
	# [member _status_label] and the one corner of the card nothing else
	# claims (badges bottom-left, damage marker and P/T bottom-right, the
	# mana stripes along the title bar itself). It was over the title bar's
	# left end first, and there it crowded the card's NAME, which is the
	# one thing a player must always be able to read.
	_id_tag = Label.new()
	_id_tag.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_id_tag.offset_left = -40
	_id_tag.offset_top = 20
	_id_tag.offset_right = -4
	_id_tag.offset_bottom = 34
	_id_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_id_tag.add_theme_font_size_override("font_size", 10)
	_id_tag.add_theme_color_override("font_color", Color(1.0, 0.95, 0.6))
	_id_tag.add_theme_color_override("font_shadow_color", Color(0, 0, 0))
	_id_tag.add_theme_constant_override("shadow_offset_x", 1)
	_id_tag.add_theme_constant_override("shadow_offset_y", 1)
	_id_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_id_tag.visible = false
	add_child(_id_tag)

	# SUMMONING-SICKNESS SPIRAL over the art (original: Summon.pic).
	_sick_spiral = TextureRect.new()
	_set_art_region(_sick_spiral)
	_sick_spiral.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sick_spiral.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	# The reference draws the effect at FULL strength over the art, not
	# faded — it should read at a glance across the table.
	_sick_spiral.modulate = Color.WHITE
	_sick_spiral.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sick_spiral.visible = false
	add_child(_sick_spiral)
	# The two overlays that were here before the state machine existed join
	# it as first-class members, cue cards and all.
	_sick_spiral.tooltip_text = STATE_CUE[State.SUMMONING_SICK]
	_damage_icon.tooltip_text = STATE_CUE[State.DAMAGE]
	_overlays[State.SUMMONING_SICK] = _sick_spiral
	_overlays[State.DAMAGE] = _damage_icon
	# The other five overlays are NOT built here — see _ensure_overlay.

	# EVERYTHING FROM HERE DOWN IS READ, and is drawn OVER the art and
	# every cue that lies on it — by the child list, never by a z of its
	# own. A card's parts used to carry z 1 and 2 to sort themselves, and
	# z is relative but SORTED GLOBALLY: a name at 2 inside the card
	# underneath stood above the whole face of the card the player had
	# just put on top of it (the owner's playtest, 2026-09-27 — *"the
	# title text and power and toughness and other is seen on the top
	# card"*). Now nothing inside a card carries a z, so the card sorts
	# as ONE thing against its neighbours and whatever is drawn after it
	# covers every pixel of it. `tests/ui/test_card_over_card_2026_09_27.gd`
	# pins both the rule and the order below.

	# THE COUNTER ROW — the stones a permanent's counters wear, just under
	# the title bar where the 1997 renderer put them (`Magic.exe`
	# 0x4d3a00 draws its ovals in a band starting 20/256 of the card down,
	# 27% of the card tall — at our 106 px that is the stone's own 28 px,
	# so the stones are blitted at their native size, never scaled).
	# LEFT-aligned where the original right-aligned: the right end of that
	# band is the WILL_UNTAP arrow's ([method _ensure_overlay]) and the ID
	# tag's, and the left end was only ever the status text's, which now
	# follows the stones. Built empty; [method _rebuild_counter_chips]
	# fills it on every refresh. AFTER the spiral and the lazily added
	# overlays in the child list, like the P/T: readable over the DYING
	# cracks and the summoning spiral. `_add_overlay` puts each overlay
	# it builds right BEFORE this row, so the row is the line between the
	# art with its cues and the marks a player reads.
	_counter_row = Control.new()
	_counter_row.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_counter_row.offset_left = COUNTER_ROW_LEFT
	_counter_row.offset_top = COUNTER_ROW_TOP
	_counter_row.offset_right = SIZE.x - (CORNER_MARK + 8)
	_counter_row.offset_bottom = COUNTER_ROW_TOP + CounterMarks.STONE.size.y
	_counter_row.clip_contents = true
	_counter_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_counter_row)
	# PENDING DAMAGE [QoL] — the same dagger and the same box, in
	# [constant PENDING_COLOR]. Placed by [method _refresh_pending]: in the
	# marker's own place while the card is unwounded, one row above it
	# when a real "2" is already there (first-strike damage marked before
	# the regular step's division), so the two numbers never overprint.
	_pending_icon = TextureRect.new()
	_pending_icon.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_pending_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pending_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_pending_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pending_icon.visible = false
	add_child(_pending_icon)
	_pending_count = Label.new()
	_pending_count.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_pending_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pending_count.add_theme_font_size_override("font_size", 16)
	_pending_count.add_theme_color_override("font_color", PENDING_COLOR)
	_pending_count.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_pending_count.add_theme_constant_override("outline_size", 3)
	_pending_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pending_count.visible = false
	add_child(_pending_count)
	_refresh_pending()

	# MANA STRIPES: each colour owns a FIXED SLOT along the title bar, so
	# a card that makes several colours shows several slashes at once,
	# each in its own place (Black Lotus wears all five).
	_stripes = Control.new()
	_stripes.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_stripes.offset_top = 2
	_stripes.offset_bottom = 2 + STRIPE_H
	_stripes.offset_left = 3
	_stripes.offset_right = -3
	_stripes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stripes)
	# THE TAP WASH goes over the bar AND over the mana stripes — added
	# after them, so it wins — while the name, added after IT, stays
	# bright and readable. Dimming the slashes is the point rather
	# than an accident: `Duel.hlp`, topic **Tap**, calls a tapped card one
	# whose *"effects have been temporarily used up"*, and the slashes are
	# exactly the effect a land has spent. An untapped Mountain shows a
	# bright red slash and a tapped one a dull one, which is a colour
	# difference the eye finds without being asked.
	_tap_wash = ColorRect.new()
	_tap_wash.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_tap_wash.offset_left = 3
	_tap_wash.offset_right = -3
	_tap_wash.offset_top = 2
	_tap_wash.offset_bottom = 18
	_tap_wash.color = TAPPED_WASH
	_tap_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tap_wash.visible = false
	add_child(_tap_wash)

	# P/T as the original draws it: WHITE with a black shadow, overlapping
	# the art's bottom-right corner ("2/2" on Onulet in the reference).
	_pt_label = Label.new()
	_pt_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_pt_label.offset_left = -(PT_BOX.x + PT_INSET.x)
	_pt_label.offset_top = -(PT_BOX.y + PT_INSET.y)
	_pt_label.offset_right = -PT_INSET.x
	_pt_label.offset_bottom = -PT_INSET.y
	_pt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# BOTTOM, not the default TOP: the pair is anchored to the card's
	# bottom edge and grows UPWARD as the type grows, so the corner it
	# stands in is fixed and the box above it is what gives way.
	_pt_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_pt_label.add_theme_font_size_override("font_size", PT_FONT_SIZE)
	_pt_label.add_theme_color_override("font_color", Color.WHITE)
	# OUTLINED rather than shadowed — see [constant PT_OUTLINE_SIZE]. The
	# 1px shadow this used to carry is gone with it: an outline already
	# backs the glyph on all four sides, and the two together only muddy
	# the numbers they are there to make legible.
	_pt_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_pt_label.add_theme_constant_override("outline_size", PT_OUTLINE_SIZE)
	_pt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pt_label)   # over the DYING cracks, as it always was

	# THE NAME, LAST — with the `(T)` that shares its bar: over the wash,
	# over the stripes, over everything the face draws. The one thing a
	# player must always be able to read is the one thing nothing on the
	# card is allowed to cover; only the highlight ring
	# ([method _refresh_highlight_ring]) comes after, and it paints the
	# card's outermost three pixels and nothing else. A shield's words
	# ([method _refresh_shield]) are slotted in just BEFORE the name.
	_name_label = Label.new()
	_name_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_name_label.offset_left = 6
	_name_label.offset_right = -4
	_name_label.offset_top = 2
	_name_label.offset_bottom = 18
	_name_label.add_theme_font_size_override("font_size", NAME_FONT_SIZE)
	_name_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	_name_label.add_theme_constant_override("shadow_offset_x", 1)
	_name_label.add_theme_constant_override("shadow_offset_y", 1)
	_name_label.add_theme_constant_override("shadow_outline_size", 3)
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Never shrink the font — a long name is TRIMMED with an ellipsis so
	# every card name on screen reads at the same size.
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name_label)
	# THE LETTERED HALF of the flat tap cue, in the name's own ink and
	# wearing the name's outline so it reads on a pale marble bar as well
	# as on a dark one. After the name, over the wash like it.
	_tap_mark = Label.new()
	_tap_mark.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_tap_mark.offset_left = 6
	_tap_mark.offset_top = 2
	_tap_mark.offset_right = 6 + TAP_MARK_W
	_tap_mark.offset_bottom = 18
	_tap_mark.text = TAPPED_MARK
	_tap_mark.add_theme_font_size_override("font_size", NAME_FONT_SIZE)
	_tap_mark.add_theme_color_override("font_color", Color(0.95, 0.95, 0.92))
	_tap_mark.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	_tap_mark.add_theme_constant_override("shadow_offset_x", 1)
	_tap_mark.add_theme_constant_override("shadow_offset_y", 1)
	_tap_mark.add_theme_constant_override("shadow_outline_size", 3)
	_tap_mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tap_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tap_mark.visible = false
	add_child(_tap_mark)


## Size of a CENTRE stamp (crosshair / circle-slash) over the art, and of
## the WILL UNTAP arrow in the art's top-right corner. Both are read off
## the 1997 sprites' own proportion to a card: `Target.pic`'s 61px image
## against the original's ~100px field card is 0.6 of the card's width, so
## a 132px card takes ~40; the arrow is a corner mark and takes half that.
const STAMP := 40
const CORNER_MARK := 22


## THE FIVE RARE OVERLAYS ARE BUILT ON DEMAND — and this is a MEASURED
## decision, not a style one. `_build_face` used to make nineteen child
## nodes for every card; five of them (the DYING cracks, the WILL UNTAP
## arrow and the three CENTRE stamps) are invisible on a card that is not
## dying and not being targeted, which is nearly every card nearly all of
## the time. The board is immediate-mode and rebuilds every `_refresh`, so
## those five were being made and thrown away by the thousand. Building
## them the first time a card actually enters one of those states took a
## card from 222 to 173 microseconds (fortieth pass).
##
## THE ORDER STILL MATTERS AND IS STILL DECIDED HERE, not by accident of
## creation order: a creature can legitimately be sick AND dying AND
## targeted at once. Bottom to top: spiral, cracks (the whole art), the
## corner arrow, then the centre stamp — the transient targeting news, on
## top; that is this list's order. A lazily added child lands at the END
## of the child list, which is where the name is, so [method _add_overlay]
## MOVES each one back to just before the counter row — after the spiral
## and after any overlay this list ranks below it, before every part the
## player reads (the stones, the stripes, the P/T, the name). No part of
## a card carries a `z_index` for this any more (see `_build_face`).
##
## THE THREE CENTRE STAMPS COME AS A SET. They share one spot and are
## mutually exclusive, so any one of them means the card is in a targeting
## moment and the other two are one frame away.
const LAZY_OVERLAYS: Array[int] = [State.DYING, State.WILL_UNTAP,
	State.CANT_TARGET, State.TARGET_AGAIN, State.IS_TARGET]


func _ensure_overlay(state: int) -> void:
	if _overlays.has(state):
		return
	if CENTRE_STAMPS.has(state):
		for stamp_state in CENTRE_STAMPS:
			var stamp := TextureRect.new()
			stamp.set_anchors_preset(Control.PRESET_CENTER)
			stamp.offset_left = -STAMP / 2.0
			stamp.offset_top = -STAMP / 2.0
			stamp.offset_right = STAMP / 2.0
			stamp.offset_bottom = STAMP / 2.0
			stamp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			stamp.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_add_overlay(stamp_state, stamp)
		return
	if state == State.DYING:
		var cracks := TextureRect.new()
		_set_art_region(cracks)
		cracks.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cracks.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_add_overlay(state, cracks)
		return
	if state == State.WILL_UNTAP:
		var arrow := TextureRect.new()
		arrow.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		arrow.offset_left = -(CORNER_MARK + 8)
		arrow.offset_top = 22
		arrow.offset_right = -8
		arrow.offset_bottom = 22 + CORNER_MARK
		arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_add_overlay(state, arrow)


func _add_overlay(state: int, rect: TextureRect) -> void:
	# MOUSE_FILTER_IGNORE on purpose: this is a Button and the whole card
	# has to stay clickable and hoverable (the sidebar preview rides on
	# `mouse_entered`). The cue-card string still lives on each overlay's
	# own `tooltip_text` so it can be read back one by one, AND is folded
	# into the card's tooltip, which is what the player actually sees.
	rect.tooltip_text = STATE_CUE[state]
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.visible = false
	add_child(rect)
	# ITS PLACE IN THE CHILD LIST IS ITS PLACE IN THE STACK: just before
	# the counter row, and before any overlay LAZY_OVERLAYS ranks above
	# it that is already built — so the cracks go under a stamp that was
	# built first, and the order the class note states holds whichever
	# state the card entered first.
	var at := _counter_row.get_index()
	var rank := LAZY_OVERLAYS.find(state)
	for other in LAZY_OVERLAYS:
		if LAZY_OVERLAYS.find(other) > rank and _overlays.has(other):
			at = mini(at, _overlays[other].get_index())
	move_child(rect, at)
	_overlays[state] = rect


## The art WINDOW, as a fraction of the card — measured on the 1997 frame
## art (Cardbk_*.pic, 228x325): the stone surround runs 7.5% in from each
## side and the bottom border starts at 91.7% (docs/duel-screen-design.md,
## seventh and eleventh passes; CardPreview insets its art to the same
## 0.075/0.925). The art used to run to 0.03/0.965, i.e. straight over
## those borders, so a table card looked like a picture with a hairline
## round it instead of a picture INSIDE a frame.
const ART_LEFT := 0.075
const ART_TOP := 0.19
const ART_RIGHT := 0.925
const ART_BOTTOM := 0.917


static func _set_art_region(c: Control) -> void:
	# Art fills everything below the title bar, INSET so the card's own
	# frame shows all the way round it (the reference's field cards are
	# title bar + framed art, with P/T overlaid at the corner).
	c.anchor_left = ART_LEFT
	c.anchor_top = ART_TOP
	c.anchor_right = ART_RIGHT
	c.anchor_bottom = ART_BOTTOM
	c.offset_left = 0
	c.offset_top = 0
	c.offset_right = 0
	c.offset_bottom = 0


## Re-derive the whole visual from engine state. Cheap; called on every
## board refresh.
## The words for a pool of [param pool]: "prevent 3", or "prevent all"
## from [constant SHIELD_ALL] up.
static func shield_words(pool: int) -> String:
	if pool >= SHIELD_ALL:
		return "prevent all"
	return "prevent %d" % pool


## Show the shield words when the instance carries a pool, and yield the
## centre to a targeting stamp ([constant CENTRE_STAMPS]) while a prompt
## has one up — the prompt is the more urgent of the two, and it is
## over in a click.
func _refresh_shield(centre_stamp: bool) -> void:
	var pool := instance.prevention if instance != null else 0
	if pool <= 0:
		if _shield_words != null:
			_shield_words.visible = false
		return
	if _shield_words == null:
		_shield_words = Label.new()
		# Over the ART WINDOW, centred in it — the frame's stone surround
		# is not where a stamp goes.
		_shield_words.anchor_left = ART_LEFT
		_shield_words.anchor_top = ART_TOP
		_shield_words.anchor_right = ART_RIGHT
		_shield_words.anchor_bottom = ART_BOTTOM
		_shield_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_shield_words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_shield_words.add_theme_font_size_override("font_size", SHIELD_FONT_SIZE)
		_shield_words.add_theme_color_override("font_color", SHIELD_INK)
		_shield_words.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
		_shield_words.add_theme_constant_override("outline_size", PT_OUTLINE_SIZE)
		_shield_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_shield_words)
		# Over the DYING cracks like the P/T, under the name like everything.
		move_child(_shield_words, _name_label.get_index())
	_shield_words.text = shield_words(pool)
	_shield_words.visible = not centre_stamp


func refresh() -> void:
	# `Show ID tags` — off by default, and shown even on a face-down card:
	# the ID is what tells two identical face-down cards apart, which is
	# the whole reason the original offers it.
	if _id_tag != null:
		_id_tag.visible = DuelOptions.toggle("ShowIDTagsOnCards") \
			and instance != null
		if _id_tag.visible:
			_id_tag.text = str(instance.id)
	if face_down:
		tooltip_text = ""
		# **A FACE-DOWN PERMANENT IS STILL A PERMANENT.** It attacks, it
		# blocks, it is a legal target and it can be given damage — and
		# every one of those is a CLICK on this widget. Only a card back
		# the player cannot act on at all — a hidden hand row, a card
		# exiled face down — takes no clicks. This branch disabled every
		# face-down card flatly while nothing in the shipped game ever set
		# the flag; the moment §5.1's fix set it, a masked creature would
		# have become undeclarable as an attacker.
		disabled = instance == null or instance.zone != Mtg.Zone.BATTLEFIELD
		# `_stripes` IS IN THIS LIST. A card built face-down never gets
		# stripes (`_rebuild_stripes` runs only on the face-up path below),
		# but a widget FLIPPED face-down keeps the ones it already had —
		# and the mana a card taps for is exactly the information a card
		# back exists to withhold. Same reason the state overlays are
		# hidden two lines down.
		for child in [_name_label, _name_band, _band_texture, _art, _art_frame, _art_placeholder, _pt_label, _status_label, _badges, _damage_count, _stripes, _tap_wash, _tap_mark, _shield_words, _counter_row, _pending_icon, _pending_count, _phase_wash, _phase_mark]:
			if child != null:
				child.visible = false
		# EVERY state overlay too (the dagger and the spiral included): a
		# face-down card tells the table nothing about itself.
		for state in _overlays:
			(_overlays[state] as TextureRect).visible = false
		# ...EXCEPT THAT IT IS TAPPED, which is public (campaign 2026-12-15,
		# X3): a tapped face-down permanent wears the dark bar and the mark
		# every other tapped card wears, and turns ([method wants_rotation]).
		if _tap_wash != null and instance != null and wants_rotation():
			_tap_wash.visible = true
			_tap_mark.visible = true
		# ...through [method _apply_style], which is the one door: it
		# routes a face-down card to the back for itself, so the frame
		# cannot be re-derived face-up by a later `set_highlight`.
		_apply_style()
		return
	var d := instance.data
	# ...and the face-down branch's `disabled = true` is undone here. It
	# was not, so a widget flipped back face up stayed permanently
	# unclickable — the one piece of face-down state that was set and
	# never restored.
	disabled = false
	for child in [_name_label, _name_band, _art_frame, _art_placeholder,
			_pt_label, _status_label, _stripes]:
		child.visible = true
	_name_label.text = bar_title(table_title(instance), _name_label.get_theme_font("font"))
	# NO mana cost on cards in play or in hand — the reference shows the
	# cost only on the enlarged card in the sidebar. (Three branches that
	# tore down a `_cost_row` stood here and on the face-down path; nothing
	# had built one since that rule landed, so `refresh` was testing a
	# member that could not be non-null. Removed in the fortieth pass.)
	# The ART window — real art when fetched, identity color otherwise.
	# art_name, not card_name: a land whose SUBTYPE has been changed wears
	# the new basic land's art (§2.12).
	var art := art_override if art_override != null \
		else table_art(instance, packs_service if packs_service != null else _card_packs())
	_art.texture = art
	_art.visible = art != null
	_art_placeholder.color = frame_color(d).darkened(0.35)
	# `Show power/toughness on small cards` (§6.4) — *"determines whether
	# or not the current power and toughness of each creature is displayed
	# on the card in play. (The Showcase always shows the original power
	# and toughness.)"* (`Duel.hlp`, **Dueling Options**), which is why the
	# switch lives here and not on [CardPreview].
	# Live type includes animated lands/artifacts (Kormus Bell, Living Lands).
	# LIVE ON THE BATTLEFIELD ONLY (issue #41): a card anywhere else is what
	# is printed on it, whatever it was when it was last on the table.
	var live := instance.zone == Mtg.Zone.BATTLEFIELD
	if (instance.is_creature() if live else d.is_creature()) \
			and DuelOptions.toggle("ShowPowerToughnessOnCards"):
		_pt_label.text = "%d/%d" % ([instance.cur_power, instance.cur_toughness] if live \
			else [d.power, d.toughness])
		_pt_label.add_theme_color_override("font_color", pt_color())
	else:
		_pt_label.text = ""
	_rebuild_stripes(d)
	_rebuild_badges()
	# The DAMAGE state's number rides beside its dagger.
	var wounded := _state_active(State.DAMAGE)
	_damage_count.text = str(instance.damage) if wounded else ""
	_damage_count.visible = wounded
	var states := active_states()
	_apply_states(states)
	_refresh_shield(_centre_stamp(states) != -1)
	_refresh_status(states)
	_rebuild_counter_chips()
	_refresh_pending()
	_refresh_tap_mark()
	_refresh_phased(states)
	# The card's tooltip is name + rules + THE 1997 CUE CARDS for whatever
	# it is currently wearing. The overlays are mouse-transparent so the
	# card stays clickable, which makes this the only place the player
	# actually reads them.
	# [QoL, issue #9] A text change's rules first, the printed ones under
	# them ([method CardPreview.changed_text]) — plain words: a tooltip
	# sets no italics, so the heading says what changed them.
	var changed := CardPreview.changed_text(instance)
	var rules := d.oracle_text
	if changed.get("rules_changed", false):
		rules = "%s\n%s\nPrinted rules:\n%s" % [CHANGED_RULES, changed["rules"], d.oracle_text]
	tooltip_text = "%s\n%s%s" % [d.card_name, rules, CommunityCards.tooltip_extra(d)]
	var land_types := retuned_land_types(instance) if instance.zone == Mtg.Zone.BATTLEFIELD else ([] as Array[String])
	if not land_types.is_empty():
		tooltip_text = "%s\nCurrent land %s: %s\n%s" % [d.card_name,
			"type" if land_types.size() == 1 else "types", _land_type_words(land_types),
			rules if changed.get("rules_changed", false) else "Printed rules:\n" + d.oracle_text]
	if instance.prevention > 0:
		tooltip_text += "\n" + shield_cue()
	if instance.zone == Mtg.Zone.BATTLEFIELD and instance.cur_cant_phase_out \
			and not states.has(State.PHASED):
		tooltip_text += "\n" + CANT_PHASE_OUT_NOTE
	# Pack 9's combat states, in words (rules information, not a cue card).
	for line in combat_notes():
		tooltip_text += "\n" + line
	# `Show cue cards` (§6.4) — *"controls the appearance of the tiny hints
	# that pop up when you position the mouse cursor over an active
	# location. If you don't like the little tips, toggle the cue cards
	# off."* (`Duel.hlp`, **Dueling Options**.) The card's own NAME and
	# rules text are not a cue card and stay.
	if DuelOptions.toggle("ShowCueCards"):
		for line in state_cues(states):
			tooltip_text += "\n" + line
		# ...and the `@CUECARD_COUNTERS_<Card>` line per kind of counter,
		# which is a cue card too and goes with the same switch.
		for line in counter_cues():
			tooltip_text += "\n" + line
	# WHEN IT COMES BACK, under the `Phased` cue: rules information rather
	# than a cue card, so it is said whether cue cards are on or not.
	if states.has(State.PHASED):
		tooltip_text += "\n" + phase_note(game, instance)
	_apply_modulate()
	_apply_style()


## THE PICTURE IN [param inst]'s ART WINDOW: its pinned printing's art,
## else — a card with no pinned printing — its PACK's own art for its set
## (`CardPacks.art_texture`, through [param packs]), else the skin's art
## folder (`GameSkin.card_art`). A land whose subtype was changed wears the
## new basic land's art from the skin (§2.12).
##
## THE PACK STEP WAS MISSING until 2026-10-03 (found staging the Pack 8
## phasing board): the big card already fell back to the pack's art
## (CardPreview.show_card) and the small one went straight to the skin,
## which holds only what the art tool fetched — so a Merfolk Raiders was a
## blank blue frame on the table, phased in or out, beside its own
## illustrated Showcase. Same order as the preview's now, and the ONE path
## every small card takes, a phased-out ghost included.
##
## A 1997 POTENTIAL DRAW ([PotentialDrawCards]) wears the card back: the
## card itself is still face down in the library.
static func table_art(inst: CardInstance, packs: Object) -> Texture2D:
	if PotentialDrawCards.is_potential_draw(inst):
		return GameSkin.texture("card_back")
	var art: Texture2D = null
	if art_name(inst) == inst.data.card_name:
		art = CardPrintings.texture(art_name(inst), CardPrintings.of(inst))
		if art == null and packs != null and packs.has_method("art_texture"):
			art = packs.art_texture(inst.data.card_name, inst.data.set_code)
	if art == null:
		art = GameSkin.card_art(art_name(inst))
	return art


## The `CardPacks` autoload, through the tree rather than by its name:
## standalone SceneTree tools compile this class before the autoloads exist.
static func _card_packs() -> Object:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("CardPacks")


## The 1997 cue-card line for each state, in [enum State] order, with
## `Damage: %d` filled in. Exact `@CUECARD_SMALLCARD` wording.
func state_cues(states: Array[int]) -> PackedStringArray:
	var out := PackedStringArray()
	for state in states:
		var cue: String = STATE_CUE[state]
		out.append(cue % instance.damage if cue.contains("%d") else cue)
	return out


## The 1997 cue-card line for each kind of counter on the card, in the
## order the kinds were put there ([member CardInstance.counters] keeps
## insertion order): `Carrion counters: 2`, `+1/+1 counters: 1`.
## [method CounterMarks.cue] has the wording and the citations.
func counter_cues() -> PackedStringArray:
	var out := PackedStringArray()
	if instance == null:
		return out
	for kind in instance.counters:
		var count := int(instance.counters[kind])
		if count > 0:
			out.append(CounterMarks.cue(instance.data.card_name, str(kind), count))
	return out


## What the counter row is showing, one entry per chip in row order:
## `{kind, count, stone}` — `stone` true when the 1997 oval is on it,
## false for the lettered chip of the clean skin (or of a kind the 1997
## game never had). For tests; the row itself is the picture.
func counter_chips() -> Array:
	var out: Array = []
	if _counter_row == null:
		return out
	for chip in _counter_row.get_children():
		out.append(chip.get_meta("chip"))
	return out


## Where the counter row starts: the same 5 px in from the frame as the
## status text, and the same 20 px down — the art's top edge, so the
## stones stand on the art as the 1997 ones did and stay clear of the
## title bar's name.
const COUNTER_ROW_LEFT := 5
const COUNTER_ROW_TOP := 20
## Between one chip and the next, and between a stone and its count.
const COUNTER_GAP := 3
const COUNTER_COUNT_FONT := 13

## ONE CHIP PER KIND OF COUNTER, count beside it — rebuilt whole on every
## refresh like the badges, because the row is small and a counter comes
## and goes with the turn. [1997], 2026-09-08.
##
## With the skin: the card's stone ([method CounterMarks.tile_for],
## which is the executable's own table) at its native 22x28 and the
## count to its right in white with a black outline, the P/T's dress at
## half the size, because the count stands on the art like the P/T does.
## Without the skin, or for a kind the 1997 game never drew (a Pupa's
## pupae, Glyph of Delusion's glyphs): the SAME 22x28 footprint as a
## rounded chip in the clean skin's own colours — the frame's bevel gold
## on a dark fill — with the count INSIDE it. Same size, same place, so
## a skin arriving changes the picture and not the layout.
##
## ONE stone per kind, not one per counter: the 1997 renderer put down
## one oval per counter and spaced them to fit (`Magic.exe` 0x4d3a00),
## which on a 132 px card would stack a Rock Hydra's six heads eleven
## pixels apart. The count is the thing a player needs to read.
##
## The status text ("stolen") is moved to the right of the last chip, so
## the two never overprint; with no chips it stays at its old place. A
## third kind on one card (a Sengir Vampire under both Unstable Mutation
## and Spirit Shackle) runs past the row's right edge, which is where the
## WILL_UNTAP arrow lives, and is CLIPPED there rather than drawn over
## the arrow — the cue card still names every kind.
func _rebuild_counter_chips() -> void:
	if _counter_row == null:
		return
	for child in _counter_row.get_children():
		_counter_row.remove_child(child)
		child.queue_free()
	var x := 0
	if instance != null:
		var stone_h: int = CounterMarks.STONE.size.y
		var stone_w: int = CounterMarks.STONE.size.x
		for kind in instance.counters:
			var count := int(instance.counters[kind])
			if count <= 0:
				continue
			var name := instance.data.card_name
			var tile := CounterMarks.tile(CounterMarks.tile_for(name, str(kind)))
			var chip := Control.new()
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			chip.position = Vector2(x, 0)
			var count_label := Label.new()
			count_label.text = str(count)
			count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			count_label.add_theme_color_override("font_color", Color.WHITE)
			count_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
			count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var width := stone_w
			if tile != null:
				var stone := TextureRect.new()
				stone.texture = tile
				stone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				stone.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				stone.position = Vector2.ZERO
				stone.size = Vector2(stone_w, stone_h)
				stone.mouse_filter = Control.MOUSE_FILTER_IGNORE
				chip.add_child(stone)
				# A digit is 8 px wide at this size; the box is sized to the
				# number so the next chip follows close behind.
				var count_w := 4 + 8 * str(count).length()
				count_label.add_theme_font_size_override("font_size", COUNTER_COUNT_FONT)
				count_label.add_theme_constant_override("outline_size", 3)
				count_label.position = Vector2(stone_w + 1, 0)
				count_label.size = Vector2(count_w, stone_h)
				width = stone_w + 1 + count_w
			else:
				var pill := Panel.new()
				var style := StyleBoxFlat.new()
				style.bg_color = Color(0.10, 0.08, 0.12, 0.92)
				style.border_color = ART_BEVEL
				style.set_border_width_all(1)
				style.set_corner_radius_all(stone_w / 2)
				pill.add_theme_stylebox_override("panel", style)
				pill.position = Vector2.ZERO
				pill.size = Vector2(stone_w, stone_h)
				pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
				chip.add_child(pill)
				count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				count_label.add_theme_font_size_override("font_size",
					COUNTER_COUNT_FONT if count < 10 else COUNTER_COUNT_FONT - 4)
				count_label.add_theme_constant_override("outline_size", 2)
				count_label.position = Vector2.ZERO
				count_label.size = Vector2(stone_w, stone_h)
			chip.add_child(count_label)
			chip.size = Vector2(width, stone_h)
			chip.set_meta("chip", {"kind": str(kind), "count": count, "stone": tile != null})
			_counter_row.add_child(chip)
			x += width + COUNTER_GAP
	_counter_row.visible = x > 0
	_status_label.offset_left = COUNTER_ROW_LEFT + x


## Show or hide [member pending_damage] — see the member's note for what
## it means and where it goes.
func _refresh_pending() -> void:
	if _pending_icon == null or _pending_count == null:
		return
	var showing := pending_damage > 0 and not face_down
	_pending_icon.visible = showing and _pending_icon.texture != null
	_pending_count.visible = showing
	if not showing:
		return
	_pending_count.text = str(pending_damage)
	# The dagger is the DAMAGE overlay's own sprite in the pending colour
	# — fetched on first need, since a card never in a division never
	# pays for the decode.
	if _pending_icon.texture == null:
		_pending_icon.texture = pending_dagger()
		_pending_icon.visible = _pending_icon.texture != null
	# One row (20 px) above the marker when a real count is already
	# showing there; the marker's own place otherwise.
	var lift := 20 if _damage_count.visible else 0
	_pending_icon.offset_left = -58
	_pending_icon.offset_top = -(PT_BOX.y + PT_INSET.y + 18 + lift)
	_pending_icon.offset_right = -30
	_pending_icon.offset_bottom = -(PT_BOX.y + PT_INSET.y + lift)
	_pending_count.offset_left = -30
	_pending_count.offset_top = -(PT_BOX.y + PT_INSET.y + 20 + lift)
	_pending_count.offset_right = -6
	_pending_count.offset_bottom = -(PT_BOX.y + PT_INSET.y + lift)


## The one centre stamp [param states] earns, in [constant CENTRE_STAMPS]
## order — or -1.
func _centre_stamp(states: Array[int]) -> int:
	for state in CENTRE_STAMPS:
		if states.has(state):
			return state
	return -1


## The shield's line in the tooltip: how much, and from what.
func shield_cue() -> String:
	var how := "all damage" if instance.prevention >= SHIELD_ALL \
		else "the next %d damage" % instance.prevention
	var from := "" if instance.prevention_source == null \
		else " (%s)" % instance.prevention_source.card_name
	return "Prevents %s to this creature this turn%s" % [how, from]


## Show/hide every overlay for the states this card is in. The three
## CENTRE stamps share one spot, so only the first of them wins.
func _apply_states(states: Array[int]) -> void:
	var centre := _centre_stamp(states)
	# Whatever this card is actually in, make sure it HAS an overlay for it
	# (see _ensure_overlay); a state it is not in never costs a node.
	for state in states:
		if LAZY_OVERLAYS.has(state):
			_ensure_overlay(state)
	for state in _overlays:
		var rect: TextureRect = _overlays[state]
		var on: bool = states.has(state)
		if CENTRE_STAMPS.has(state):
			on = state == centre
		if on and STATE_SPRITE.has(state) and rect.texture == null:
			rect.texture = masked_sprite(STATE_SPRITE[state])
		rect.visible = on and rect.texture != null


## Every `@CUECARD_SMALLCARD` state this card is in right now, in
## [enum State] order.
##
## ONE OF THE ORIGINAL'S TEN IS ABSENT FROM THIS WIDGET:
##
## * **`Damage to player`** is not a state of a CARD — but it is a state of
##   a small card, and that card is the DAMAGE MARKER: manual p.119's
##   *"yellow 'card' on or near the target of that damage"*, aimed at a
##   player rather than at a permanent. [DamageMarker] carries it, with
##   `Damage: %d` for the other direction.
##   CORRECTION (2026-09-01) of what stood here — *"it is the LIFE
##   REGISTER's, `@CUECARD_LIFE`"*. That table (`UIStrings.txt:678`)
##   declares eight entries and this is not among them; the state was in
##   `@CUECARD_SMALLCARD` all along because the object it describes is a
##   small card (docs/duel-todo.md §2.10, §6.20b).
## * **`Phased`** WAS absent until 2026-10-03, and for a reason that was
##   true then: `MtgGame.phase_out` moves the instance OUT of
##   `players[pid].battlefield` into `MtgPlayer.phased_out` while leaving
##   `zone == BATTLEFIELD` (there is no `Mtg.Zone.PHASED_OUT`), so the board
##   never built a card for one. Pack 8 made phasing real, and a phased-out
##   permanent is PUBLIC — it lies face up on the table (CR 702.26b treats
##   it as though it does not exist, not as hidden) — so
##   `DuelScreen._rebuild_field` now draws both seats' `phased_out` too and
##   this widget answers the state off [member CardInstance.phased_out].
##   The original asked the same flag (`STATE_OUBLIETTED`) for the same
##   cue card (`shandalar-src/src/functions/windows.c:730`).
func active_states() -> Array[int]:
	var out: Array[int] = []
	for state in State.values():
		if _state_active(state):
			out.append(state)
	return out


## A partial, read-only observation can withhold cues it cannot establish.
## Empty for live duels: their existing state derivation is unchanged.
var omitted_states: Array[int] = []

func _state_active(state: int) -> bool:
	if state in omitted_states: return false
	if face_down or instance == null:
		return false
	var on_table: bool = instance.zone == Mtg.Zone.BATTLEFIELD
	match state:
		State.SUMMONING_SICK:
			# Instill Energy lifts only the ATTACK gate, not {T} costs, so
			# it sets cur_attacks_as_if_hasty rather than granting HASTE —
			# a creature that can legally swing must not be drawn as sick
			# either way.
			#
			# `Show all cards' summoning sickness` (`@MENU_TERRITORY` entry
			# 20, `ShowAllCardsSummonSickness` in the 1997 exe) is what the
			# creature test is: sickness reaches EVERY permanent in this
			# engine (CR 302.6 — and the original played under the
			# pre-Sixth rule where an artifact's {T} ability was sick too),
			# so the mark is filtered to creatures unless the player asks
			# for all cards. §6.3 read the entry as an on/off switch for
			# the spiral; the key says otherwise.
			if not on_table or not instance.summoning_sick:
				return false
			if not instance.is_creature() \
					and not DuelOptions.toggle("ShowAllCardsSummonSickness"):
				return false
			return not instance.has_keyword(Mtg.Keyword.HASTE) \
				and not instance.cur_attacks_as_if_hasty
		State.DAMAGE:
			return on_table and instance.damage > 0
		State.DYING:
			# THE ORIGINAL'S OWN PREDICATE IS `kill_code == KILL_DESTROY`
			# — a permanent marked to be destroyed and not reaped yet
			# (`shandalar-src/src/functions/windows.c:724`, the small
			# card's tooltip handler; `Duel.hlp`, **Regeneration**: *"You
			# can use regeneration ONLY at the time when a creature is
			# about to go to the graveyard."*). This engine has no such
			# flag: `MtgGame.destroy` decides and moves in one call. So the
			# state is answered from BOTH ends of that call.
			#
			# BEFORE: lethal damage marked, i.e. this goes at the next
			# state-based check. Real and visible whenever the engine holds
			# the moment open — `MtgGame.awaiting_regeneration`, the 1997
			# regeneration step, keeps exactly these creatures on the
			# battlefield with the sweep deferred. Indestructible is
			# excluded: it is not dying, and saying so would be a lie.
			#
			# AFTER: [member force_dying], set by the [DeathMark] raised
			# over a permanent that HAS been destroyed. Under the default
			# modern ruleset that is the only one of the two a player ever
			# sees, because the step above has no duration there.
			if force_dying:
				return true
			return on_table and instance.is_creature() \
				and instance.damage > 0 \
				and instance.damage >= instance.cur_toughness \
				and not instance.cur_indestructible
		State.WILL_UNTAP:
			# The INVERSE of a Meekstone lock: a tapped permanent that
			# nothing is holding down. Three instance-level locks
			# (`MtgGame._enter_step`'s untap branch) plus, when we have a
			# game to ask, the global throttles — Winter Orb and Smoke cap
			# how many untap at all, and while one is out this widget
			# cannot promise anything, so it stays quiet. So does a kind
			# chosen in the untap step (Pack 10 — Storage Matrix's
			# "artifact, creature, or land": MtgGame.untap_kind_choices).
			if not on_table or not instance.tapped:
				return false
			if instance.skip_next_untap or instance.skip_untaps > 0 \
					or instance.cur_skips_untap:
				return false
			return game == null or (game.untap_caps.is_empty() and game.untap_kind_choices.is_empty())
		State.NOT_OWNED:
			return on_table and instance.controller_id != instance.owner_id
		State.IS_TARGET:
			return on_table and _is_on_the_stacks_targets()
		State.CANT_TARGET, State.TARGET_AGAIN:
			return _target_state == state
		State.PHASED:
			return on_table and instance.phased_out
	return false


## Is this permanent named by any live stack item? `TargetRef` holds an
## ID, never a pointer (`engine/core/target_ref.gd`), so the comparison is
## by id — the same walk `target_arrows.gd` does to draw the arrows.
func _is_on_the_stacks_targets() -> bool:
	if game == null:
		return false
	for item in game.stack:
		if item.target_held:
			continue   # still being asked for: a stand-in (issue #67)
		for ref in item.targets:
			if not ref.is_player and ref.instance_id == instance.id:
				return true
	return false


## The duel screen's own targeting news, pushed down: one of
## [constant State.CANT_TARGET] (the current spec refuses this card),
## [constant State.TARGET_AGAIN] (already picked for this slot) or -1.
## Both are questions about the PROMPT IN PROGRESS, which lives in the
## screen, not in the engine — so they cannot be derived here.
func set_target_state(state: int) -> void:
	if _target_state == state:
		return
	_target_state = state
	refresh()


## THE CARD HEARS ITS OWN DEATH — and raises the 1997 `Dying` mark over the
## square it is about to be swept from. See [DeathMark] for what the
## original's `Dying` state is and for the three readings this takes from
## it; the short version is that the mark hangs off the DEATH rather than
## off the damage, so a creature that regenerated can never wear it.
##
## Hung on [constant Mtg.EventType.DIES] rather than derived in
## [method _state_active] because by the time a widget could ask, there is
## nothing left to ask: the permanent is out of `players[pid].battlefield`
## and the very next `state_changed` frees this widget
## (`DuelScreen._rebuild_field`). The event fires one step earlier, while
## the card is still laid out where the player is looking, which is the
## only moment a mark can be placed on the right square.
##
## SACRIFICE IS NOT DESTRUCTION and gets no mark: 1997 keeps them as
## separate kill codes and only `KILL_DESTROY` reads `Dying`, which is the
## same line `MtgGame.sacrifice_permanent` draws by never entering
## `MtgGame.destroy`. The event carries the flag; this is what reads it.
func _on_game_event(event: GameEvent) -> void:
	if event == null or event.type != Mtg.EventType.DIES:
		return
	# A death raised on the computer's own thread is marked on the main one
	# once its decision is over ([ThinkGate]).
	if ThinkGate.hold(_on_game_event.bind(event)):
		return
	if instance == null or force_dying or face_down:
		return
	if event.data.get("instance") != instance:
		return
	if bool(event.data.get("sacrificed", false)):
		return
	DeathMark.raise_over(self)


## P/T ink. **[s30]**, `duel.go:3402-3416` / `3780-3786`: compare the LIVE
## stats against the PRINTED ones and letter the pair green when pumped,
## red when weakened, white otherwise. Note it is an OR across both stats
## and PUMPED IS TESTED FIRST, so a +2/-2 reads as pumped — that is s30's
## rule, kept deliberately.
##
## Comparing against `data.power` is right by construction for a token or
## a copy: `become_copy` repoints `CardInstance.data` (CR 707), so `data`
## IS the printed card afterwards. Never cache the printed values.
func pt_color() -> Color:
	if instance.zone != Mtg.Zone.BATTLEFIELD:
		return Color.WHITE      # a card in hand has no live values to differ
	var d := instance.data
	if instance.is_creature() and not d.is_creature():
		return Color8(110, 220, 255)  # animation, distinct from an ordinary pump
	if instance.cur_power > d.power or instance.cur_toughness > d.toughness:
		return Color8(100, 255, 100)
	if instance.cur_power < d.power or instance.cur_toughness < d.toughness:
		return Color8(255, 100, 100)
	return Color.WHITE


## Tapped cards dim; the row under the pointer lifts (see [member hovered]).
## A PHASED-OUT card is a GHOST of itself ([constant PHASED_GHOST]).
func _apply_modulate() -> void:
	if instance == null:
		return
	var base := Color(0.75, 0.75, 0.8) if instance.tapped else Color.WHITE
	if instance.phased_out and instance.zone == Mtg.Zone.BATTLEFIELD and not face_down:
		base = PHASED_GHOST
	# A MULTIPLY, not lightened(): the resting modulate is already white,
	# and lightening white leaves it exactly where it was.
	modulate = base * 1.25 if hovered else base


## THE PHASED CUE (Pack 8, 2026-10-03). `@CUECARD_SMALLCARD`'s tenth entry
## is the single word `Phased` (`UIStrings.txt:743`) and, like `Card is
## not controlled by owner`, it ships with NO art — so it is LETTERED
## rather than invented, and the card itself turns into a ghost of itself:
##
##  * [constant PHASED_GHOST] — the whole card faded and cooled, so a
##    phased-out permanent reads as "not really there" across the table
##    (CR 702.26b: it is treated as though it does not exist) while its
##    name, art and P/T stay legible: it is PUBLIC, it lies face up;
##  * a dark wash over the art and [constant PHASED_MARK] across it, the
##    lettered half, which is what tells a phased card from a tapped one
##    when only the picture is showing.
##
## The tooltip carries the 1997 cue (`Phased`, under `Show cue cards`) and,
## always, [method phase_note] — WHEN it comes back, which is the one
## thing about a phased card a player has to plan around.
const PHASED_GHOST := Color(0.78, 0.84, 1.0, 0.62)
const PHASED_WASH := Color(0.04, 0.06, 0.16, 0.55)
const PHASED_INK := Color(0.80, 0.90, 1.0)
const PHASED_MARK := "Phased out"
## The tooltip line of a permanent that may not phase out right now
## (Spatial Binding, Ertai's Familiar — MtgGame.forbid_phasing_out).
const CANT_PHASE_OUT_NOTE := "Can't phase out"


## WHEN A PHASED-OUT [param inst] COMES BACK, in a line for its tooltip —
## the three ways the engine brings one back (`MtgGame.phase_simultaneously`):
##  * an Aura or other attachment that rode out with its host comes back
##    only WITH that host (CR 702.26g);
##  * one HELD by an "until" (Oubliette, CR 610.4a) comes back when the
##    holder lets go, never at an untap step;
##  * anything else phases in during the untap step of the player it
##    phased out under (CR 502.1) — the seat whose
##    [member MtgPlayer.phased_out] holds it, which is not always today's
##    controller.
## [param game] may be null (a widget built without one); the line then
## names no player. "" for a card that is not phased out.
static func phase_note(game: MtgGame, inst: CardInstance) -> String:
	if inst == null or not inst.phased_out:
		return ""
	if inst.phased_indirectly:
		var host: CardInstance = game.find_instance(inst.attached_to) \
			if game != null and inst.attached_to != -1 else null
		return "Phases in with %s" % (host.data.card_name if host != null
			else "the permanent it is attached to")
	if inst.phase_hold >= 0:
		var holder: CardInstance = game.find_instance(inst.phase_hold) \
			if game != null else null
		var holder_name := holder.data.card_name if holder != null else "another card"
		return "Held by %s: phases in when %s leaves the battlefield" % [
			holder_name, holder_name]
	if game != null:
		for p in game.players:
			if p.phased_out.has(inst):
				return "Phases in at %s's next untap step" % p.player_name
	return "Phases in at its controller's next untap step"


## Put the lettered half of the phased cue up or take it down (see
## [constant PHASED_MARK]). Built on first use, like the rare overlays —
## and over the art only, under the name and the P/T, so the card's own
## lettering still reads through it.
func _refresh_phased(states: Array[int]) -> void:
	var on := states.has(State.PHASED)
	if not on and _phase_wash == null:
		return
	if _phase_wash == null:
		_phase_wash = ColorRect.new()
		_phase_wash.name = "PhasedWash"
		_phase_wash.color = PHASED_WASH
		_phase_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_set_art_region(_phase_wash)
		add_child(_phase_wash)
		_phase_mark = Label.new()
		_phase_mark.name = "PhasedMark"
		_phase_mark.text = PHASED_MARK
		_set_art_region(_phase_mark)
		_phase_mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_phase_mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_phase_mark.add_theme_font_size_override("font_size", 15)
		_phase_mark.add_theme_color_override("font_color", PHASED_INK)
		_phase_mark.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
		_phase_mark.add_theme_constant_override("outline_size", 4)
		_phase_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_phase_mark)
		# Under every part the player reads: just before the counter row,
		# the same slot the lazy overlays take ([method _add_overlay]).
		if _counter_row != null and _counter_row.get_parent() == self:
			move_child(_phase_wash, _counter_row.get_index())
			move_child(_phase_mark, _counter_row.get_index())
	_phase_wash.visible = on
	_phase_mark.visible = on


## Should this widget render sideways (1997 tapped rotation)? The parent
## decides WHERE — see the block below — but WHETHER is the card's own
## question, and so is the turn itself ([method tap_turn]).
##
## A FACE-DOWN PERMANENT TURNS TOO (campaign 2026-12-15, X3). This refused a
## face-down widget, written that way when nothing could set the flag, and
## a tapped masked creature looked exactly like an untapped one. Being
## tapped is public about a face-down permanent — CR 708.2 hides its
## characteristics, not its status — so the card back turns like any other
## card and wears the dark bar and [constant TAPPED_MARK] with it ([method
## refresh]; the owner's pick). It is rare: the engine turns an Illusionary
## Mask creature face up the moment it would BECOME tapped, so the case
## left is one that ENTERS tapped (the opponent's Kismet, Root Maze). A
## hidden hand's card and a card exiled face down are backs too, and no
## permanent: the zone answers for them.
func wants_rotation() -> bool:
	return instance.zone == Mtg.Zone.BATTLEFIELD and instance.tapped


## Is this widget the one that TURNS when its card taps? The parent
## declares it by giving the card a CENTRE PIVOT — see the block below
## [method wants_rotation], and [method turn_holder], which is the only
## thing in the game that gives one.
func turns_when_tapped() -> bool:
	return pivot_offset == SIZE / 2.0


## Does this card wear the DARK BAR and the [constant TAPPED_MARK] letters?
## **Every tapped permanent does, turned or not.**
##
## This used to read `wants_rotation() and not turns_when_tapped()` — the
## letters were a SUBSTITUTE for a turn that a clipped [CardPile] row could
## not perform, and a card that turned was deliberately left unlettered.
## Two things retired that rule on 2026-09-04. A pile row can turn now
## ([CardPile] gives its tapped rows a centre pivot like any other parent),
## so there is no longer a placement the substitute exists for; and the
## owner, shown the turn, asked for all three at once: *"Cards should tap
## even in the stack — and show tapped symbol along with being darker."*
##
## They do different work at different distances, which is why asking for
## all three is not belt-and-braces: the 90° turn reads across the table,
## the wash reads down a column of overlapping rows (a dull mana slash
## against five bright ones), and the letters read when a card is
## half-covered and only its title bar is showing. All three rotate WITH
## the card, so a turned card carries its bar down its right-hand edge.
func shows_tap_mark() -> bool:
	return wants_rotation()


## THE STATUS LINE under the title bar. [param states] is the caller's
## already-computed [method active_states] — this runs on every board
## refresh and the walk is not worth doing twice.
func _refresh_status(states: Array[int]) -> void:
	var status := PackedStringArray()
	if instance.zone == Mtg.Zone.BATTLEFIELD:
		# NO TAPPED MARK ON THIS LINE, and there is no branch left that
		# could put one here. It sat at `offset_top = 21` until 2026-09-03,
		# which is off the bottom of a card covered to its top [constant
		# CardPile.OVERLAP] pixels, so it moved into the TITLE BAR
		# ([method shows_tap_mark]) where a covered card still shows it.
		# Every tapped permanent wears it there now — turned or flat,
		# piled or loose, and a FACE-DOWN one too since 2026-12-15 (being
		# tapped is public; [method wants_rotation]). A face-down card
		# draws no status line ([method refresh] hides the rest of the
		# face). One mark, one place, never two.
		#
		# "Card is not controlled by owner" is the one state in
		# `@CUECARD_SMALLCARD` with no art in the original's set, so it is
		# lettered rather than drawn — a Control Magic'd creature used to
		# look exactly like one of your own.
		if states.has(State.NOT_OWNED):
			status.append(NOT_OWNED_MARK)
		# NO "+N aura" CHIP HERE ANY MORE — the forty-first pass. It was
		# written across the host's ART, which the reference leaves clear,
		# and it only ever existed because the attachments themselves were
		# drawn as an unrecognisable grey band. Now that
		# `DuelScreen._make_widget` peeks a WHOLE CARD out from behind the
		# host per attachment, the picture says it better than the chip did
		# and says WHICH card, hoverable and clickable
		# (`DuelScreen.AURA_PEEK`).
	_status_label.text = "  ".join(status)


## Put the flat cue up or take it down. Called from [method refresh] and
## again from [method _ready], because a parent sets the pivot AFTER the
## constructor — at `_init` time every card still looks flat.
func _refresh_tap_mark() -> void:
	if _tap_wash == null or face_down:
		return
	var flat := shows_tap_mark()
	_tap_wash.visible = flat
	_tap_mark.visible = flat
	# The name gives way to the mark, and takes the room straight back
	# when the card untaps.
	_name_label.offset_left = 6.0 + (TAP_MARK_W if flat else 0.0)


# ------------------------------------------------------- THE TAP TURN --
#
# **THE ANGLE LIVES HERE.** A tapped permanent is drawn sideways.
# `Duel.hlp`, topic **Tap**, says it in as many words: *"Tapping a card
# means turning it sideways. This indicates to you and your opponent that
# the card effects have been temporarily used up."* Both RESTING looks are
# 1997's; the sweep between them is `[QoL]`, because no source we hold
# shows an in-between frame. The card is the thing that knows whether it
# is tapped, so the card owns the angle, the timing and the tween.
#
# **The parent still decides WHERE, and it has to.** `Container` zeroes a
# child's transform on every sort — `fit_child_in_rect` calls
# `set_rotation(0)` and `set_scale(1, 1)` outright — so a turning card
# needs a plain holder of [constant TURN_HOLDER_SIZE] between it and the
# battlefield row, which is what [method turn_holder] builds.
#
# **A parent says "you are the thing that turns" by giving the card a
# CENTRE PIVOT**, and [method aim_turn] is the only thing in the game that
# gives one. Two parents call it: [method turn_holder], for a lone card in
# a battlefield row or on the free layer, and [CardPile], which since
# 2026-09-04 turns its tapped rows in place inside the box the cascade
# reserved for them. [FanHand] does NOT — it tilts about a card's
# bottom-middle, which is a different transform — so a fanned card stays
# flat however tapped its instance claims to be. A card whose pivot is not
# its centre is drawn where it is drawn and left alone. See the `[QoL]`
# sections on the tap turn and on the pile cascade in `docs/ROADMAP.md`.

## How long the turn takes, and this number is the whole of its taste.
## 0.22s is the shortest span in which a 90° sweep still reads AS a sweep
## on a 60Hz screen (13 frames of it); much shorter and the eye takes it
## for a jump, much longer and tapping five lands for one spell becomes a
## wait. `EASE_OUT` puts most of the travel in the first third, so the
## card LEAVES its resting angle the instant it is clicked — the click
## feels answered — and settles into the stop instead of arriving at it.
##
## `TRANS_QUAD` is the mildest curve that does that, and, unlike the
## `TRANS_BACK` this used to use, it is MONOTONE. That matters more than
## the look: the board is immediate-mode and rebuilds its widgets under
## the animation, so a turn has to be RESUMED from a part-turned angle,
## and an overshoot resumed from inside its own overshoot wobbles.
const TAP_TURN_SECONDS := 0.22

## Clockwise. `rotation_degrees` is positive-clockwise in Godot's y-down
## screen space, so this turns the card to the RIGHT — the way a
## right-handed player taps one, and the way the 1997 sprite is drawn.
const TAP_TURN_DEGREES := 90.0

## The footprint a turning card sweeps out: its own [constant SIZE] with
## the axes swapped, plus 4px of slack on every side. The holder reserves
## this from the start, so a row makes room for the turn BEFORE it begins
## and nothing shuffles sideways halfway through.
const TURN_HOLDER_SIZE := Vector2(SIZE.y + 8.0, SIZE.x + 8.0)

## Sweep [member _turn_book] once it is bigger than any real board.
const TURN_BOOK_SWEEP := 32

## WHEN EACH CARD'S TURN BEGAN — `CardInstance` object id -> the
## `Time.get_ticks_msec()` at the tap.
##
## The widget cannot remember this itself, because the widget does not
## survive: the board is immediate-mode, and tapping a land for mana fires
## several rebuilds inside the 0.22s the turn takes (the tap, the mana
## pool, the spell that spent it). Each one FREES the turning card and
## builds another. Reading the start time here is what lets the
## replacement pick the animation up at the angle its predecessor had
## reached — the difference between a turn and a jump — and what stops a
## card that has been tapped for a minute from turning again on every
## refresh.
##
## **This `static` is safe because it holds nothing but ints** (CONTRIBUTING.md:
## no `static var` may hold a `CardData`/`CardInstance` — that rule was
## paid for twice). The key is the instance's OBJECT id rather than its
## game id, so a second duel that reuses game id 7 cannot inherit the
## first duel's turn, and entries whose object is gone are swept.
static var _turn_book: Dictionary = {}

## The turn this widget is running, if any. Killed before another starts.
var _turn: Tween = null

## Does the turn animate, or land at once? **A headless run draws no
## frames**, and a tween there is state half-applied: the angle becomes
## whatever the first frame's delta happens to land on. Measured
## 2026-09-03 on the live screen — 0° immediately after the refresh, 79.9°
## one frame later, 87.5° after two, and 90° only once a frame longer than
## the turn had gone by. The suite has been reading that lottery and
## passing on luck. Off headless, the FINAL angle is applied at once and
## is true whether or not anything is ever drawn.
##
## Tests turn it back on to exercise the tween itself.
var animate_turn := DisplayServer.get_name() != "headless"


## The angle a turn that began [param elapsed] seconds ago stands at.
## PURE — the resume is arithmetic, testable without a frame.
static func turn_angle(elapsed: float) -> float:
	if elapsed >= TAP_TURN_SECONDS:
		return TAP_TURN_DEGREES
	return Tween.interpolate_value(0.0, TAP_TURN_DEGREES, maxf(elapsed, 0.0),
		TAP_TURN_SECONDS, Tween.TRANS_QUAD, Tween.EASE_OUT)


## **THE ONE PLACE A CARD IS GIVEN ITS CENTRE PIVOT**, which is the whole
## of the contract in the block above: [param card] keeps [constant SIZE]
## (a tapped card is TURNED, never resized), turns about its own middle,
## and is centred in the [param box] its parent has reserved for the
## sweep. Every parent that wants a card to turn goes through here —
## [method turn_holder] with [constant TURN_HOLDER_SIZE], and [CardPile]
## with the swapped-axis box its cascade laid out — so there is exactly
## one definition of "this is the widget that turns" to keep true.
##
## The card is placed on its box's CENTRE rather than its corner, so its
## turned silhouette lands exactly on the box whatever the box's shape.
## For a box narrower than the card that means a NEGATIVE x offset, which
## is correct and is why nothing in the chain may clip: the card is 132
## wide flat and 106 wide square, and it is only ever square once the
## sweep has finished.
static func aim_turn(card: MiniCard, box: Vector2) -> void:
	card.size = SIZE
	card.pivot_offset = SIZE / 2.0
	card.position = (box - SIZE) / 2.0


## The plain holder a turning card needs, with [param card] centred inside
## it and pivoting on its own middle.
##
## SHRINK on both axes, like the card itself ([method _init]): the holder
## is the tallest thing in a creatures row, and a container STRETCHES a
## `SIZE_FILL` child to the line height — a stretched holder would slide
## the turning card off the row's centre line.
##
## **IGNORE, and deliberately.** A bare `Control` defaults to
## `MOUSE_FILTER_STOP`, so this spacer used to eat every press that landed
## in the 4px of slack around the card — a ring of dead pixels round every
## tapped permanent on the board, and the same default that killed the
## lettered set badges. The holder is geometry and nothing else; the card
## inside it is a `Button` and takes the mouse itself, and a press that
## misses the card belongs to the board underneath.
static func turn_holder(card: MiniCard) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = TURN_HOLDER_SIZE
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aim_turn(card, TURN_HOLDER_SIZE)
	holder.add_child(card)
	return holder


## Take up the turn. Called from [method _ready] — the moment the card
## reaches the tree, which is after whatever built it has finished
## placing it — and safe to call again at any time.
func tap_turn() -> void:
	if not wants_rotation():
		# Untapped, or gone from the table. The guard is `wants_rotation`
		# and NOT `zone == BATTLEFIELD`, because a creature bounced to
		# hand while tapped and recast must animate again rather than
		# arrive at 90° with no turn at all. The angle itself is left
		# alone: a card that does not TURN may still be TILTED by
		# something else (the fan), and this is not that transform.
		_turn_book.erase(instance.get_instance_id())
		_kill_turn()
		return
	if pivot_offset != SIZE / 2.0:
		# Drawn here, but not the thing that turns: a [FanHand] card, a
		# [DeathMark] ghost, a combat lineup. See the block above.
		return
	if _turn_book.size() > TURN_BOOK_SWEEP:
		_sweep_turn_book()
	var key := instance.get_instance_id()
	# `has`, not a sentinel: the book's values are clock readings, and a
	# clock reading is not a value a sentinel can be carved out of.
	var began: int = Time.get_ticks_msec()
	if _turn_book.has(key):
		began = _turn_book[key]
	else:
		_turn_book[key] = began
	var elapsed := float(Time.get_ticks_msec() - began) / 1000.0
	# INTERRUPTIBLE, AND NEVER TWO TWEENS ON ONE ANGLE. Whatever this
	# widget was running stops here and the new turn starts from where the
	# card actually stands, so a card tapped and untapped inside the 0.22s
	# — or a board that re-flows mid-turn — retargets instead of stacking,
	# and cannot be left sitting at 47°.
	_kill_turn()
	rotation_degrees = turn_angle(elapsed)
	if not animate_turn or elapsed >= TAP_TURN_SECONDS or not is_inside_tree():
		# Nothing left to travel, or nothing to travel it in: land it. A
		# card that has been tapped since before this widget existed
		# appears already turned, which is what stops the table spinning
		# on every state change.
		rotation_degrees = TAP_TURN_DEGREES
		return
	_turn = create_tween()
	_turn.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_turn.tween_property(self, "rotation_degrees", TAP_TURN_DEGREES,
		TAP_TURN_SECONDS - elapsed)


## Stop the turn this widget is running. A tween bound to a freed node is
## killed by Godot itself, so this is about the LIVE widget: it is what
## makes a second [method tap_turn] a retarget rather than a second hand
## on the same dial.
func _kill_turn() -> void:
	if _turn != null and _turn.is_valid():
		_turn.kill()
	_turn = null


## A KEPT CARD THAT UNTAPS WHERE IT STANDS (campaign 2026-12-01,
## smoothness: [method DuelScreen._turn_slot], [method CardPile.redress])
## lets go of the "This card will untap" arrow, which only a tapped card
## wears and [method _ensure_overlay] made when it tapped, so it holds what
## a card built flat holds. Built again, as ever, the next time it taps.
func drop_untap_arrow() -> void:
	if not _overlays.has(State.WILL_UNTAP):
		return
	var arrow: Control = _overlays[State.WILL_UNTAP]
	_overlays.erase(State.WILL_UNTAP)
	remove_child(arrow)
	arrow.queue_free()


## Drop turns whose card object is gone. The book outlives a duel, so
## without this a finished game's entries are dead weight — and, worse, a
## later card landing on a recycled object id would arrive already turned.
static func _sweep_turn_book() -> void:
	for key in _turn_book.keys():
		if not is_instance_id_valid(key):
			_turn_book.erase(key)


func _ready() -> void:
	# NOTHING ELSE TO DO HERE ANY MORE. This used to re-derive the tap cue
	# as well, because [method shows_tap_mark] asked whether the parent had
	# given the card a centre pivot and the parent sets that BETWEEN the
	# constructor and here — so a card built flat and turned a moment later
	# came out lettered. The cue no longer depends on the pivot (every
	# tapped permanent wears it, turned or not), so `_init`'s own `refresh`
	# already got it right and a second pass over the face would be work
	# for nothing on every card the board builds.
	tap_turn()


func set_highlight(mode: int) -> void:
	if _highlight != mode:
		_highlight = mode
		_apply_style()


func _frame_color() -> Color:
	return frame_color(instance.data)


## Frame tint for a card (STATIC — StackHand strips and the CardPreview
## reuse the same identity colors).
static func frame_color(d: CardData) -> Color:
	if EffectCards.is_effect(d):
		return EffectCards.YELLOW   # an effect card: the manual's "yellow 'card'"
	match _chosen_frame(d):
		"white": return FRAME_COLORS[Mtg.ManaColor.W]
		"blue": return FRAME_COLORS[Mtg.ManaColor.U]
		"black": return FRAME_COLORS[Mtg.ManaColor.B]
		"red": return FRAME_COLORS[Mtg.ManaColor.R]
		"green": return FRAME_COLORS[Mtg.ManaColor.G]
		"gold": return FRAME_GOLD
		"artifact": return FRAME_ARTIFACT
		"land": return FRAME_LAND
	if d.is_land():
		return FRAME_LAND
	var mask := d.color_mask()
	if mask == 0:
		return FRAME_ARTIFACT
	var colors: Array = []
	for c in Mtg.WUBRG:
		if mask & c:
			colors.append(c)
	if colors.size() > 1:
		return FRAME_GOLD
	return FRAME_COLORS[colors[0]]


func _frame_skin_key() -> String:
	return frame_skin_key(instance.data)


## The card frame's TOP BORDER as a texture — the strip the original uses
## as the background of a card's title bar and of its row in a hand pile
## ("each card represented by its top border"). Null without the skin.
static var _strip_cache: Dictionary = {}

static func frame_strip(d: CardData) -> Texture2D:
	var key := frame_skin_key(d)
	var frame := GameSkin.texture(key)
	if frame == null:
		return null
	var kept := _made_of(_strip_cache, key, frame)
	if not kept.is_empty():
		return kept[1]
	# Top border of Cardbk_*.pic: the first 5.5% of the card's height.
	var strip := AtlasTexture.new()
	strip.atlas = frame
	strip.region = Rect2(0, 0, frame.get_width(),
		maxf(6.0, frame.get_height() * 0.055))
	_strip_cache[key] = [frame.get_instance_id(), strip]
	return strip


## THE PICTURES MADE OF THE SKIN'S ARE KEPT WITH THE PICTURE THEY WERE MADE
## OF (0.50.66 bug campaign, h4-1) — [member _strip_cache], [member
## _masked_cache] and the sheet's cells in [member _badge_cache] hold
## [that picture's instance id (0 for none), what was made of it], as
## [method OriginalDialog.stone_job]'s stones do. They used to keep what
## they made — a null too — for the session: a Deck Builder browsed, or a
## duel played, before the skin was dropped on the title left every duel
## after it with flat title strips, and a zip that replaced a zip kept the
## old one's. A skin that arrives is a new picture ([method
## GameSkin.clear_caches]), and so made again. The pair kept under
## [param key] when it was made of [param source], else `[]`.
static func _made_of(cache: Dictionary, key: Variant, source: Texture2D) -> Array:
	var kept: Variant = cache.get(key)
	if kept is Array and (kept as Array).size() == 2 \
			and int(kept[0]) == (source.get_instance_id() if source != null else 0):
		return kept
	return []


## Which original-skin frame key fits this card (see the importer
## MANIFEST). STATIC so the CardPreview shares the mapping.
## The frame a community card asked for ([CommunityCards.frame_of]),
## "auto" for every other card.
static func _chosen_frame(d: CardData) -> String:
	return CommunityCards.frame_of(d.card_name) if d.set_code == CommunityCard.SET_CODE else "auto"


## THE SET LAND FRAMES (player report, 2026-11-26: *"Non basic lands like
## Mishra's Factory, Strip Mine, etc, incorrectly use the Artifact
## frame"*). The 1997 art has five land frames by the color of the mana
## and six by EXPANSION (`Cardbk_Antiquitiesland.pic` and its fellows, the
## same land stone around a text box of the set's own color), and its
## `Info.csv` names each card's set in those files' words while coloring
## every land `Grey` [1997]. So a land that makes colorless mana, none, or
## any color wears the frame of the set that first printed it, under
## `card_frame_land_<set code>`. The codes that have one:
const SET_LAND_FRAMES: Array[String] = ["arn", "atq", "leg", "drk", "fem", "ice"]
## What such a land wears when its set has no frame of its own (Homelands
## and every later set), or the skin was built before the six were
## imported: the land stone around the GREY box, the nearest the 1997 art
## has to a colorless land. Never the artifact frame. `[QoL]`: the 1997
## game had no such land to dress.
const NEUTRAL_LAND_FRAME := "card_frame_land_black"
const LAND_COLOR_NAMES := {Mtg.ManaColor.W: "white", Mtg.ManaColor.U: "blue",
	Mtg.ManaColor.B: "black", Mtg.ManaColor.R: "red", Mtg.ManaColor.G: "green"}


## The expansion whose land frame [param d] would wear — one of [constant
## SET_LAND_FRAMES] — or "" for a land of any other set. The card NAME's
## first printing decides ([method CardRegistry.originally_printed_in]:
## Strip Mine is an Antiquities card kept in cards/sets/4ed/), then the
## folder its script lives in (a pack's later printing of an Ice Age
## land), then the set it is shown as.
static func land_frame_set(d: CardData) -> String:
	for code in SET_LAND_FRAMES:
		if CardRegistry.originally_printed_in(d.card_name, code):
			return code
	if d.script_set in SET_LAND_FRAMES:
		return d.script_set
	return d.set_code if d.set_code in SET_LAND_FRAMES else ""


## The colors of mana [param d] can make, in the order its abilities name
## them (colorless left out), and whether the FIRST thing it makes is a
## color: `[colors, first_is_color]`.
static func _land_mana(d: CardData) -> Array:
	var colors: Array[int] = []
	var first_is_color := false
	var first := true
	for ability: ManaAbility in d.mana_abilities:
		for pair: Array in ability.produces:
			var color := int(pair[0])
			if LAND_COLOR_NAMES.has(color):
				if first:
					first_is_color = true
				if not colors.has(color):
					colors.append(color)
			first = false
	return [colors, first_is_color]


## A land's frame key. One or two colors of mana, a color first: that
## color's land frame, as ever (a dual shows its first). Colorless mana,
## no mana at all, or every color (City of Brass): the set's own land
## frame when the skin has it, else the neutral one. Colorless first and a
## color after it (a pain land, a Karoo): the set's frame when the skin
## has it, else the color's.
static func _land_frame_key(d: CardData) -> String:
	var mana := _land_mana(d)
	var colors: Array[int] = mana[0]
	var any_color := colors.size() >= 3
	if bool(mana[1]) and not any_color:
		return "card_frame_land_" + LAND_COLOR_NAMES[colors[0]]
	var origin := land_frame_set(d)
	if origin != "" and GameSkin.texture("card_frame_land_" + origin) != null:
		return "card_frame_land_" + origin
	if not colors.is_empty() and not any_color:
		return "card_frame_land_" + LAND_COLOR_NAMES[colors[0]]
	return NEUTRAL_LAND_FRAME


static func frame_skin_key(d: CardData) -> String:
	if EffectCards.is_effect(d):
		return EffectCards.FRAME_KEY   # the 1997 effect card's own frame
	var chosen := _chosen_frame(d)
	if chosen in ["white", "blue", "black", "red", "green", "gold", "artifact"]:
		return "card_frame_" + chosen
	if chosen == "land" or d.is_land():
		return _land_frame_key(d)
	var mask := d.color_mask()
	if mask == 0:
		return "card_frame_artifact"
	var single := {Mtg.ManaColor.W: "card_frame_white", Mtg.ManaColor.U: "card_frame_blue",
		Mtg.ManaColor.B: "card_frame_black", Mtg.ManaColor.R: "card_frame_red",
		Mtg.ManaColor.G: "card_frame_green"}
	return single.get(mask, "card_frame_gold")


## THE FRAME STYLES ARE SHARED, NOT REBUILT PER CARD.
##
## `_apply_style` used to allocate two to four `StyleBox` resources on
## every call, and `refresh()` calls it — so a twenty-card board rebuild
## (which happens several times per click, the board being immediate-mode)
## threw away sixty-odd resources it had just made. There are only ever
## `frames x highlights` distinct looks, none of them mutated after
## construction, so they are built once and handed out by reference.
## Measured on the fortieth pass: `_apply_style` fell from 14.6 to 1.6
## microseconds per card.
##
## Keyed by the same string `_style_key` compares against, so a cache hit
## and a no-op re-apply are the same test.
static var _box_cache: Dictionary = {}
## The look currently applied to THIS widget, so a `refresh()` that changes
## nothing about the frame does not re-push four theme overrides.
var _style_key := ""


## [member _style_key] while the card back is on. Any face-up look is
## `"<frame>|<highlight>"` and so can never collide with it, which is what
## makes a card turning over re-derive its frame by itself.
const FACE_DOWN_KEY := "down"


## The face-down look's key for [param back]: [constant FACE_DOWN_KEY],
## and the picture's id with it — a card back chosen in Options
## ([CardBack]) is a new picture, and the shared box built for the old
## one must not be handed out for it.
static func face_down_key(back: Texture2D) -> String:
	return FACE_DOWN_KEY if back == null else "%s#%d" % [FACE_DOWN_KEY, back.get_instance_id()]


func _apply_face_down_style() -> void:
	var back := GameSkin.texture("card_back")
	# THE RING STILL GOES ON. It is a question about the PROMPT — "you may
	# act on this", "this is a legal target" — not about the card, so a
	# masked creature that is a legal target is ringed like any other and
	# says nothing about what it is.
	_refresh_highlight_ring(back != null)
	var key := face_down_key(back)
	if _style_key == key:
		return
	_style_key = key
	var pair := _boxes_for(key, back != null)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, pair[0])


func _apply_style() -> void:
	# A FACE-DOWN CARD WEARS THE BACK, whatever else it is asked for, and
	# this guard is what makes the widget order-independent. The duel
	# screen sets `face_down` and THEN pushes the highlight down; without
	# it that second call re-derived the face-UP frame and put the card's
	# own 1997 border back over the card back it had just been given.
	if face_down:
		_apply_face_down_style()
		return
	# Original-skin frame when the player has imported the 1997 art
	# (tools/import_original.py); clean flat frame otherwise.
	var skin_key := _frame_skin_key()
	var skinned := GameSkin.texture(skin_key) != null
	var key := "%s|%d" % [skin_key if skinned
		else _frame_color().to_html(false), _highlight]
	if key == _style_key:
		return   # nothing about the frame changed; the overrides still hold
	# THE STYLE OVERRIDES ARE THE EXPENSIVE PART, and not because of the
	# StyleBoxes (those are cached above): `add_theme_stylebox_override`
	# raises NOTIFICATION_THEME_CHANGED and Godot propagates it to every
	# descendant, so each override walks the finished card's children.
	# `_init` therefore calls this ONCE
	# before `_build_face`, while the card is still childless.
	_style_key = key
	var pair := _boxes_for(key, skinned)
	add_theme_stylebox_override("normal", pair[0])
	# CardArea disables a face when its holder handles clicks. Keep the
	# card's frame in that state too, rather than the theme's disabled
	# button background. Also replaces a previously face-down card's back.
	add_theme_stylebox_override("disabled", pair[0])
	add_theme_stylebox_override("hover", pair[1])
	add_theme_stylebox_override("pressed", pair[1])
	add_theme_stylebox_override("focus", pair[1])
	# The width half of the highlight, which a textured frame cannot carry
	# in a border of its own — see [member _highlight_ring].
	_refresh_highlight_ring(skinned)
	_tint_face()


## The `[normal, hover]` pair for the look [param key] names, built on first
## request and shared by every card that wears it. Everything the look
## depends on is already in the key, so a cache hit is exactly the test
## [method _apply_style] makes before deciding it has nothing to do.
func _boxes_for(key: String, skinned: bool) -> Array:
	if _box_cache.has(key):
		return _box_cache[key]
	var pair: Array = []
	if key.begins_with(FACE_DOWN_KEY):
		if skinned:
			var tex := StyleBoxTexture.new()
			tex.texture = GameSkin.texture("card_back")
			pair = [tex, tex]
		else:
			var flat := StyleBoxFlat.new()
			flat.bg_color = Color(0.16, 0.10, 0.22)   # deep purple — a card back
			flat.border_color = Color(0.35, 0.28, 0.15)
			flat.set_border_width_all(2)
			flat.set_corner_radius_all(6)
			pair = [flat, flat]
	elif skinned:
		var tex_box := StyleBoxTexture.new()
		tex_box.texture = GameSkin.texture(_frame_skin_key())
		tex_box.set_content_margin_all(6)
		tex_box.modulate_color = Color.WHITE if _highlight == Highlight.NONE \
			else HIGHLIGHT_COLORS[_highlight].lightened(0.5)
		var tex_hover: StyleBoxTexture = tex_box.duplicate()
		tex_hover.modulate_color = tex_box.modulate_color.lightened(0.15)
		pair = [tex_box, tex_hover]
	else:
		var box := StyleBoxFlat.new()
		box.bg_color = _frame_color().darkened(0.45)
		box.border_color = HIGHLIGHT_COLORS[_highlight]
		box.set_border_width_all(HIGHLIGHT_WIDTH[_highlight])
		box.set_corner_radius_all(6)
		box.set_content_margin_all(4)
		var hover: StyleBoxFlat = box.duplicate()
		hover.bg_color = _frame_color().darkened(0.25)
		pair = [box, hover]
	_box_cache[key] = pair
	return pair


## **THE HIGHLIGHT RING — how [constant HIGHLIGHT_WIDTH] survives a
## TEXTURED frame.**
##
## The highlight is a colour AND a width, and the unskinned frame carries
## both: a `StyleBoxFlat` has `border_color` and `set_border_width_all`.
## The skinned frame is a `StyleBoxTexture` — the card's own 1997
## `Cardbk_*.pic` — and **a `StyleBoxTexture` has no border width at all**.
## [method _boxes_for] could therefore apply only the colour, as
## `modulate_color`, and with the original art imported the one width
## distinction the code went out of its way to keep — s30's *w3 selected,
## w2 legal* (`duel.go:3302-3377`, block 5) — vanished. The catalogue
## proved it by rendering: `22_highlight_committed.png` and
## `24_highlight_target_chosen.png` came out as BYTE-IDENTICAL files, two
## states of the board that no longer looked different
## (`docs/card-states.md` §5.2).
##
## So the width is drawn as a RING OVER the frame instead — the same
## device [CardPile] already rings a piled card with (`glow_actionable`),
## at the state's own [constant HIGHLIGHT_WIDTH] and in its own
## [constant HIGHLIGHT_COLORS]. Three properties of it are load-bearing:
##
## * **A resting card is untouched.** The node is built the first time a
##   highlight actually asks for one, so `Highlight.NONE` — which is
##   nearly every card nearly all of the time — costs no node, no draw and
##   no theme propagation, and renders exactly the pixels it always did.
## * **It never eats a click.** A [Panel] is a [Control] and a [Control]
##   defaults to `MOUSE_FILTER_STOP`; a ring across the whole card at STOP
##   would swallow the press that taps the land underneath it.
## * **Only the TEXTURED frame gets one.** The flat frame already draws
##   its widths, and doubling them would move the unskinned look that
##   `37`/`38`/`39` pin.
var _highlight_ring: Panel = null
## The highlight the ring currently draws, so a `refresh()` that changes
## nothing about it does not re-push a theme override (and NONE means
## there is nothing to draw).
var _ring_mode: int = Highlight.NONE
## Shared like [member _box_cache], and for the same reason: there are six
## possible rings in the whole game and the board rebuilds constantly.
static var _ring_cache: Dictionary = {}


static func _ring_box(mode: int) -> StyleBoxFlat:
	if _ring_cache.has(mode):
		return _ring_cache[mode]
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0)
	box.border_color = HIGHLIGHT_COLORS[mode]
	box.set_border_width_all(HIGHLIGHT_WIDTH[mode])
	# SQUARE, like [CardPile]'s ring and unlike the flat frame's rounded
	# corners: this one traces a 1997 card frame, which has none.
	_ring_cache[mode] = box
	return box


## Put the width ring up, take it down, or leave it exactly where it is.
## [param textured] is whether the frame under it is a `StyleBoxTexture` —
## the only frame that cannot draw the width itself.
func _refresh_highlight_ring(textured: bool) -> void:
	var mode: int = _highlight if textured else Highlight.NONE
	if mode == _ring_mode:
		return
	_ring_mode = mode
	if mode == Highlight.NONE:
		if _highlight_ring != null:
			_highlight_ring.visible = false
		return
	if _highlight_ring == null:
		_highlight_ring = Panel.new()
		_highlight_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
		# See the class note above: a Panel defaults to STOP.
		_highlight_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Over everything the face draws, by being the LAST child: the
		# lazy overlays and the shield's words are slotted in earlier when
		# they come later, so this stays last — and it only ever paints
		# the card's outermost three pixels, which nothing else claims.
		add_child(_highlight_ring)
	_highlight_ring.add_theme_stylebox_override("panel", _ring_box(mode))
	_highlight_ring.visible = true


func _tint_face() -> void:
	# The title bar wears the card's colour, and TWO DIFFERENT RULES letter
	# what stands on it. This comment used to state only the second one and
	# attach it to the first, which is the drift `docs/card-states.md` §5.4
	# caught (that section quotes the old sentence in full): it hung the
	# light-bar/dark-bar contrast rule on the NAME, which the code has
	# never done and must not do.
	#
	# * **The name follows the CASTABLE rule and nothing else** — yellow
	#   when you can cast or use the card right now (or the pointer is on
	#   its row OUTSIDE THE HAND), white when you cannot: [method name_color],
	#   unconditionally. That rule is the original's own hand list and it
	#   outranks contrast, because it is INFORMATION rather than styling —
	#   a name that went dark on a marble bar would be saying "not
	#   castable" in the one place the player reads castability. What keeps
	#   it legible on a pale bar instead is its 3px shadow OUTLINE
	#   (`_build_face`), which backs the glyphs on all four sides.
	# * **The status line takes the bar's ink** — dark on a light bar,
	#   gold on a dark one. It is the contrast rule, it applies to
	#   [member _status_label], and `light_bar` below is where it lives.
	#
	# P/T stays white-on-art, outlined for the same reason.
	var bar := frame_color(instance.data)
	if _name_band != null:
		_name_band.color = bar
	var strip := MiniCard.frame_strip(instance.data)
	if _band_texture != null:
		_band_texture.texture = strip
		_band_texture.visible = strip != null
	# The imported marble strips are light; the flat bars follow identity.
	if _name_label != null:
		_name_label.add_theme_color_override("font_color", name_color())
	var light_bar := true if strip != null else bar.get_luminance() > 0.52
	if _status_label != null:
		_status_label.add_theme_color_override("font_color",
			Color(0.12, 0.09, 0.06) if light_bar else Color(0.97, 0.87, 0.45))


# ---------------------------------------------------- mana stripes & sick --

## One diagonal mana stripe, drawn at the sheet's NATIVE size.
## Sized so the band runs CORNER TO CORNER: traced in the sheet, it goes
## from (21,0) to (1,20), i.e. ~1:1, so a 17x16 window has its cut edges
## meeting the top and bottom of the card's title bar. The sheet's own
## orientation is the right one — the band leans bottom-left to
## top-right; mirroring it turned the slash the wrong way.
const STRIPE_W := 17.0
const STRIPE_H := 16.0
## Row order in Manastripes.pic: W U B R G, colourless last.
const STRIPE_SLOT := {
	Mtg.ManaColor.W: 0, Mtg.ManaColor.U: 1, Mtg.ManaColor.B: 2,
	Mtg.ManaColor.R: 3, Mtg.ManaColor.G: 4, Mtg.ManaColor.C: 5,
}
const STRIPE_SLOT_COUNT := 6
## Distance between neighbouring colour slots. Smaller than a stripe, so
## the slashes interleave the way the original's do.
const STRIPE_PITCH := 9.0
static var _stripe_cache: Dictionary = {}


## Every colour this card can produce, in the stripe sheet's order.
static func mana_colors(d: CardData) -> Array[int]:
	return DeckModel.mana_colors(d)   # one home, model-side (smoothness campaign 2026-12-16: the deck model no longer names the duel's card)


## Pixel width the stripes occupy on this card's title bar.
## How wide the slot strip is from its leftmost used slot to the bar end.
static func stripes_width(d: CardData) -> float:
	var colors := mana_colors(d)
	if colors.is_empty():
		return 0.0
	var leftmost := STRIPE_SLOT_COUNT
	for color in colors:
		leftmost = mini(leftmost, int(STRIPE_SLOT.get(color, 5)))
	return STRIPE_W + (STRIPE_SLOT_COUNT - 1 - leftmost) * STRIPE_PITCH


## THE COLOURS ON THE TABLE (the polish pass, 2026-10-28; ledger
## duel-047's probe). [method mana_colors] reads the PRINTED abilities,
## and three cards print a colour they do not make: Gem Bazaar's dynamic
## colour reads white until a colour is chosen (white is its stand-in),
## Fellwar Stone and Reflecting Pool print colourless and choose among
## what other lands could make. On the table — a game to ask, the card on
## the battlefield — each mana ability's first entry is what it would
## make NOW: a colour choice's census, a dynamic colour's reading, nothing
## while its dynamic amount is zero (the reading Fellwar Stone's own
## `_could_produce` takes, CR 106.7); the live abilities, so a Blood Moon's
## Mountain says red. Off the table such an entry says nothing — it
## promises no colour until it is read. Every other entry is the printed
## colour, as before. Queries only: none of these readers chooses.
static func live_mana_colors(inst: CardInstance, g: MtgGame) -> Array[int]:
	if inst == null:
		return []
	var on_table := g != null and inst.zone == Mtg.Zone.BATTLEFIELD
	var abilities: Array = inst.cur_mana_abilities if on_table else inst.data.mana_abilities
	var out: Array[int] = []
	for ability: ManaAbility in abilities:
		for i in ability.produces.size():
			var made: Array = []
			if i == 0 and (ability.color_options.is_valid() or ability.dynamic_color.is_valid()):
				if not on_table:
					continue
				if ability.dynamic_amount.is_valid() and ability.amount_for(g, inst) <= 0:
					continue
				if ability.color_options.is_valid():
					made.append_array(ability.color_options.call(g, inst))
				else:
					made.append(int(ability.dynamic_color.call(g, inst)))
			else:
				made.append(int(ability.produces[i][0]))
			for color in made:
				if not out.has(int(color)):
					out.append(int(color))
	return out


func _rebuild_stripes(d: CardData) -> void:
	for child in _stripes.get_children():   # detach first — see _rebuild_badges
		_stripes.remove_child(child)
		child.queue_free()
	var colors := live_mana_colors(instance, game) if instance != null else mana_colors(d)
	if colors.is_empty():
		_name_label.offset_right = -4
		return
	if DuelScreenOptions.colorblind_mana():
		_rebuild_pips(colors)
		return
	# Slots run W U B R G C from left to right, each PITCH apart, the
	# last one flush with the bar's right end. Every colour therefore
	# lands in the SAME place on every card, and five of them coexist.
	var leftmost := STRIPE_SLOT_COUNT
	for color in colors:
		var slot: int = STRIPE_SLOT.get(color, 5)
		leftmost = mini(leftmost, slot)
		var stripe := TextureRect.new()
		stripe.texture = stripe_texture(color)
		stripe.stretch_mode = TextureRect.STRETCH_KEEP   # native size, no blur
		stripe.size = Vector2(STRIPE_W, STRIPE_H)
		stripe.position = Vector2(_stripe_x(slot), 0)
		stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stripes.add_child(stripe)
	# The name stops short of the LEFTMOST slot actually used, so a
	# single-colour card keeps its room.
	_name_label.offset_right = _stripe_x(leftmost) - (SIZE.x - 6.0) - 4.0


# --- the polish pass 2026-10-28 (P3): colorblind-safe mana ---
## THE SYMBOL IN PLACE OF THE STRIPE ([constant
## DuelScreenOptions.COLORBLIND_KEY]). A stripe says its colour by hue
## alone — a red and a green slash differ in nothing else, which is the
## pair the commonest colour blindness loses. Switched on, each colour is
## a symbol: the 1997 mana symbol where the skin is imported (sun, drop,
## skull, fire, tree — a SHAPE each, `Manasymbols.pic`, [ManaIcons]), and
## a lettered disc where it is not, or for colourless, which the 1997
## sheet has no symbol for. The discs wear the Okabe–Ito inks, chosen to
## stay apart under every common colour blindness; the letter says it
## anyway. The symbols stand side by side at the bar's right end in the
## stripes' W U B R G C order — not in fixed slots: a symbol says WHICH,
## so it need not say it by where.
const PIP_SIZE := 13.0
const PIP_GAP := 1.0
## The colour a symbol says, on the node — what a test reads.
const PIP_META := &"pip_color"
const PIP_INK := {
	Mtg.ManaColor.W: Color8(240, 228, 200), Mtg.ManaColor.U: Color8(0, 114, 178),
	Mtg.ManaColor.B: Color8(64, 60, 66), Mtg.ManaColor.R: Color8(213, 94, 0),
	Mtg.ManaColor.G: Color8(0, 158, 115), Mtg.ManaColor.C: Color8(170, 170, 170),
}
const PIP_LETTER := {
	Mtg.ManaColor.W: "W", Mtg.ManaColor.U: "U", Mtg.ManaColor.B: "B",
	Mtg.ManaColor.R: "R", Mtg.ManaColor.G: "G", Mtg.ManaColor.C: "C",
}


func _rebuild_pips(colors: Array[int]) -> void:
	var ordered := colors.duplicate()
	ordered.sort_custom(func(a: int, b: int) -> bool:
		return int(STRIPE_SLOT.get(a, 5)) < int(STRIPE_SLOT.get(b, 5)))
	var strip_w := SIZE.x - 6.0
	var left := strip_w - ordered.size() * PIP_SIZE - (ordered.size() - 1) * PIP_GAP
	for i in ordered.size():
		var one := pip(int(ordered[i]))
		one.position = Vector2(left + i * (PIP_SIZE + PIP_GAP), (STRIPE_H - PIP_SIZE) * 0.5)
		_stripes.add_child(one)
	_name_label.offset_right = left - strip_w - 4.0


## One colour's symbol, [constant PIP_SIZE] square.
static func pip(color: int) -> Control:
	var letter: String = PIP_LETTER.get(color, "C")
	var sym: Texture2D = ManaIcons.symbol(letter) if color != Mtg.ManaColor.C else null
	if sym != null:
		var rect := TextureRect.new()
		rect.texture = sym
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.size = Vector2(PIP_SIZE, PIP_SIZE)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.set_meta(PIP_META, color)
		return rect
	var disc := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PIP_INK.get(color, PIP_INK[Mtg.ManaColor.C])
	style.border_color = Color(0, 0, 0, 0.85)
	style.set_border_width_all(1)
	style.set_corner_radius_all(int(PIP_SIZE / 2.0) + 1)
	disc.add_theme_stylebox_override("panel", style)
	disc.size = Vector2(PIP_SIZE, PIP_SIZE)
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var text := Label.new()
	text.name = "Letter"
	text.text = letter
	text.set_anchors_preset(Control.PRESET_FULL_RECT)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.add_theme_font_size_override("font_size", 10)
	var dark_letter := color == Mtg.ManaColor.W or color == Mtg.ManaColor.C
	text.add_theme_color_override("font_color",
		Color8(28, 24, 26) if dark_letter else Color(1, 1, 1))
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.add_child(text)
	disc.set_meta(PIP_META, color)
	return disc
# --- end the polish pass (P3): colorblind-safe mana ---


## X of a colour slot inside the stripe strip (slot 5 sits flush right).
static func _stripe_x(slot: int) -> float:
	var strip_w := SIZE.x - 6.0
	return strip_w - STRIPE_W - (STRIPE_SLOT_COUNT - 1 - slot) * STRIPE_PITCH


## One cell of Manastripes.pic (6 cells of 54x21: W U B R G C), cropped
## 1:1 — NOT scaled. The band is a 2px diagonal, so squeezing the cell
## into a 14px stripe dissolved it into a smudge; the original drew these
## at native size onto rows about as tall as ours, so a native-size
## window centred on the band keeps it bold. The backdrop is KEYED OUT:
## the reference draws a bare diagonal slash straight onto the card's own
## top-border texture, with no block behind it. The key threshold is
## below the BLACK-mana band's own grey (0.18) so that band survives.
static func stripe_texture(color: int) -> Texture2D:
	if _stripe_cache.has(color):
		return _stripe_cache[color]
	var result: Texture2D = null
	var sheet := GameSkin.texture("mana_stripes")
	var slot: int = STRIPE_SLOT.get(color, 5)
	if sheet != null:
		var cell_h := sheet.get_height() / 6
		var rect := Rect2i(4, slot * cell_h + 2, int(STRIPE_W), int(STRIPE_H))
		# The key is decided on the 1997 pixels and carried up to a 2x
		# sheet's (GameSkin, THE 2x PICTURES): an upscaler's blend at the
		# band's edge is neither backdrop nor band.
		var img := GameSkin.original(sheet).get_region(rect)
		img.convert(Image.FORMAT_RGBA8)
		for y in img.get_height():
			for x in img.get_width():
				var px := img.get_pixel(x, y)
				if px.r < 0.10 and px.g < 0.10 and px.b < 0.10:
					px.a = 0.0
					img.set_pixel(x, y, px)
		if GameSkin.scale_of(sheet) > 1:
			var big := GameSkin.cut(sheet, rect)
			big.convert(Image.FORMAT_RGBA8)
			img = GameSkin.lift_alpha(img, big)
		result = GameSkin.texture_of(img, rect.size)
	_stripe_cache[color] = result
	return result


## The original's summoning-sickness spiral (Summon.pic): 254x127, the
## left half the image and the right half its MASK, where black marks
## the opaque pixels. Built once, cached.
static func sick_spiral_texture() -> Texture2D:
	return masked_sprite("summon_sick")


## The damage marker drawn on a wounded creature — OURS (`game/art/
## damage_marker.png`, drawn by `tools/draw_our_art.gd`) for every player,
## whatever skin is imported ([constant ALWAYS_OURS]). Until 2026-09-09 an
## unskinned board had no dagger at all and the number stood alone.
static func damage_marker_texture() -> Texture2D:
	return masked_sprite("damage_marker")


## Decode one of the original's IMAGE+MASK sprites: half the file is the
## picture and the other half its mask. The split is normally LEFT/RIGHT;
## pass [param vertical] for the files that stack TOP image over BOTTOM
## mask (`Winbk_Attackbones`).
##
## Three variants exist in the shipped art and all three are handled:
##   * the converted files carry real ALPHA in the mask half (`Summon.pic`);
##   * the raw 1997 files store a two-tone silhouette, and the POLARITY is
##     not constant — `Damage.pic` masks its background WHITE while the
##     Combat window's sword, shield and bone strip mask theirs BLACK. The
##     mask's own top-left pixel is by construction part of the
##     background, so it tells us which tone means "transparent" without
##     a per-file table.
## Cached per key and axis.
static var _masked_cache: Dictionary = {}

## THE SPRITES THAT NEVER TAKE A SKIN — answered by [method
## GameSkin.our_art] alone, the way [method GameSkin.set_icon] is. The
## dagger (the owner, 2026-10-15: *"we build our own damage dagger just
## to be independent"*): Manalink's `Damage.pic` was preferred over the
## 1997 one for legibility, and the skin is now built from the original
## CD alone, which would have handed every player the 1997 needle — a
## scratch at a small card's size. Ours is the same for everybody and
## no part of it is anybody else's drawing.
const ALWAYS_OURS := ["damage_marker"]

static func masked_sprite(key: String, vertical := false) -> Texture2D:
	var cache_key := key + ("|v" if vertical else "")
	var sheet: Texture2D = null if key in ALWAYS_OURS else GameSkin.texture(key)
	# Kept with the sheet it was cut from — ours, or nothing, with none
	# (h4-1, [method _made_of]).
	var kept := _made_of(_masked_cache, cache_key, sheet)
	if not kept.is_empty():
		return kept[1]
	var result: Texture2D = null
	if sheet != null:
		# The mask half is read at 1997 size, where it is two-tone, and the
		# alpha it gives is carried up to a 2x picture (GameSkin, THE 2x
		# PICTURES); the colour comes from the picture itself.
		var full := GameSkin.original(sheet)
		var w: int = full.get_width()
		var h: int = full.get_height()
		var img: Image
		var mask: Image
		if vertical:
			var half_h: int = h / 2
			img = full.get_region(Rect2i(0, 0, w, half_h))
			mask = full.get_region(Rect2i(0, half_h, w, half_h))
		else:
			var half_w: int = w / 2
			img = full.get_region(Rect2i(0, 0, half_w, h))
			mask = full.get_region(Rect2i(half_w, 0, half_w, h))
		img.convert(Image.FORMAT_RGBA8)
		mask.convert(Image.FORMAT_RGBA8)
		var mask_has_alpha := false
		for y in range(0, mask.get_height(), 4):
			for x in range(0, mask.get_width(), 4):
				if mask.get_pixel(x, y).a < 0.5:
					mask_has_alpha = true
					break
			if mask_has_alpha:
				break
		# The corner is background: whichever tone it wears is the one that
		# must come out transparent.
		var clear_is_bright := mask.get_pixel(0, 0).r > 0.5
		for y in img.get_height():
			for x in img.get_width():
				var px := img.get_pixel(x, y)
				var m := mask.get_pixel(x, y)
				if mask_has_alpha:
					px.a = m.a
				else:
					px.a = (1.0 - m.r) if clear_is_bright else m.r
				img.set_pixel(x, y, px)
		if GameSkin.scale_of(sheet) > 1:
			var picture := Rect2i(Vector2i.ZERO, img.get_size())
			var big := GameSkin.cut(sheet, picture)
			big.convert(Image.FORMAT_RGBA8)
			img = GameSkin.lift_alpha(img, big)
			result = GameSkin.texture_of(img, picture.size)
		else:
			result = ImageTexture.create_from_image(img)
	else:
		# NO SKIN SUPPLIES THIS SPRITE, or it is one of [constant
		# ALWAYS_OURS] — so ours does, if we drew one. `GameSkin.our_art`
		# hands back a picture that already carries its own alpha, which is
		# why it goes straight through and never past the image+mask split
		# above: there is no mask half to find. Today `damage_marker` is the
		# only key with a drawn version (`game/art/`, `tools/draw_our_art.gd`,
		# 2026-09-09) and every other key falls through as null exactly as
		# before.
		result = GameSkin.our_art(key)
	_masked_cache[cache_key] = [sheet.get_instance_id() if sheet != null else 0, result]
	return result


## [QoL] A hand's yellow name means playable, even under the pointer.
## Other zones retain the original yellow hover; every hovered face lifts.
func name_color() -> Color:
	var hover_name := hovered and instance.zone != Mtg.Zone.HAND
	return Color(1.0, 0.90, 0.30) if castable or hover_name \
		else Color(0.95, 0.95, 0.92)


# ------------------------------------------------------- keyword badges --

## Badge size on a table card.
const BADGE := 17
## Ability-sheet cell per keyword — s30's keywordIconIndex, verified
## against the imported sheet at 4x (11 wing/flying, 12 red foot/trample,
## 13 blue cross/banding, 14 sword-and-shield/first strike, 16 pale
## star/reach).
##
## **CELL 17 IS BLANK — 484/484 px of solid black, one unique colour**, on
## both the s30 conversion and our own import. s30 maps Menace there
## (`duel.go:1047-1121`); the 1997 game had no menace keyword and no icon
## for it, so that mapping blits a black square. `duel-todo.md` §3.4
## records that no card in this pool needs menace. Do not "complete" the
## map — `test_menace_is_not_badged` pins it.
const BADGE_SLOT := {
	Mtg.Keyword.FLYING: 11,
	Mtg.Keyword.TRAMPLE: 12,
	Mtg.Keyword.BANDING: 13,
	Mtg.Keyword.FIRST_STRIKE: 14,
	Mtg.Keyword.REACH: 16,
}
## PROTECTION badges, also from s30 (protectionColorIconIndex): the
## shield for each colour a permanent is protected from.
const PROTECTION_SLOT := {
	Mtg.ManaColor.G: 5, Mtg.ManaColor.R: 6, Mtg.ManaColor.U: 7,
	Mtg.ManaColor.B: 8, Mtg.ManaColor.W: 9,
}
## Cell 15, the GREEN TRIDENT — REGENERATION. It is not in
## [constant BADGE_SLOT] because **there is no `Mtg.Keyword.REGENERATION`**:
## regeneration in this pool is an ACTIVATED ABILITY ({B}: Regenerate) whose
## effect is a `RegenerateEffect` shield builder, never a keyword. The
## predicate is [method regenerates_itself].
const REGENERATION_SLOT := 15
## Cell 10, the BROWN SHIELD — PROTECTION FROM ARTIFACTS. Also outside
## [constant PROTECTION_SLOT], because `CardInstance.cur_protection` is a
## `Mtg.ManaColor` bitmask with no room for a non-colour entry. The
## predicate is [method warded_from_artifacts].
const ARTIFACT_PROTECTION_SLOT := 10
## SHADOW (CR 702.28, Pack 9 — the Tempest block) has NO CELL on the 1997
## ability sheet: the keyword was printed a year after the game shipped,
## and none of the sheet's eighteen pictures means it. So its badge is
## drawn here ([method shadow_badge]) — the same 22px disc the sheet's
## cells are, a dark violet ground with a pale crescent, the shade
## Tempest's Dauthi and Soltari are named for. It is not in
## [constant BADGE_SLOT] because that table addresses the sheet (Help's
## icon pages explain every cell of it), and it is keyed apart in the
## badge cache below so no sheet slot can collide with it.
const SHADOW_BADGE_KEY := -14
static var _badge_cache: Dictionary = {}


## One cell of the ability sheet (22px squares, already transparent).
static func badge_texture(keyword: int) -> Texture2D:
	return badge_from_slot(BADGE_SLOT.get(keyword, -1))


## One cell of the ability sheet by slot index (s30's icon numbering),
## MASKED TO ITS INSCRIBED CIRCLE.
##
## The sheet stores every icon as a disc on an OPAQUE NEAR-BLACK SQUARE, so
## the old bare `AtlasTexture` drew a dark 22px block behind every badge —
## the same class of bug the eleventh pass hit on the set symbols and
## `ManaIcons.symbol` hit on the mana sheet. Keying every achromatic pixel
## (the set-symbol fix) is NOT available here: the protection-white shield
## and the reach star are achromatic themselves.
##
## So the cells were MEASURED rather than assumed. Across all 18, the
## furthest non-black pixel from the centre sits at r = 11.068 and the
## nearest black one at r = 11.34, in a 22px cell — the backdrop is
## exactly the four corners outside the disc and nothing else. A cut at
## `cell * 0.51` (11.22) therefore separates icon from backdrop with no
## judgement call, and black pixels INSIDE the disc (the skull, every
## icon's outline) survive untouched. The last pixel of the rim is
## feathered so it does not alias, as `ManaIcons.symbol` does.
static func badge_from_slot(slot: int) -> Texture2D:
	var sheet := GameSkin.texture("ability_icons")
	if sheet == null or slot < 0:
		return null
	# Kept with the sheet it was cut from (h4-1, [method _made_of]).
	var kept := _made_of(_badge_cache, slot, sheet)
	if not kept.is_empty():
		return kept[1]
	var result: Texture2D = null
	var cell := sheet.get_width()   # the sheet is one column wide
	if (slot + 1) * cell <= sheet.get_height():
		# At the sheet's own resolution (GameSkin, THE 2x PICTURES): the
		# cut at 0.51 of the cell and the feather in its pixels.
		var img := GameSkin.cut(sheet, Rect2i(0, slot * cell, cell, cell))
		img.convert(Image.FORMAT_RGBA8)
		var pixels := img.get_width()
		var centre := (pixels - 1) / 2.0
		var radius := pixels * 0.51
		for y in pixels:
			for x in pixels:
				var dist := Vector2(x - centre, y - centre).length()
				if dist <= radius - 1.0:
					continue
				var px := img.get_pixel(x, y)
				px.a = maxf(0.0, radius - dist) if dist < radius else 0.0
				img.set_pixel(x, y, px)
		result = GameSkin.texture_of(img, Vector2i(cell, cell))
	_badge_cache[slot] = [sheet.get_instance_id(), result]
	return result


## THE SHADOW BADGE ([constant SHADOW_BADGE_KEY]): a disc the size of a
## sheet cell, drawn once and cached — a violet-black ground, a pale
## violet crescent on its left rim, the corners clear (the same inscribed
## circle and one-pixel feather [method badge_from_slot] cuts the sheet's
## cells to). It needs no imported skin: there is nothing of 1997 to read.
static func shadow_badge() -> Texture2D:
	if _badge_cache.has(SHADOW_BADGE_KEY):
		return _badge_cache[SHADOW_BADGE_KEY]
	const CELL := 22
	var img := Image.create(CELL, CELL, false, Image.FORMAT_RGBA8)
	var centre := (CELL - 1) / 2.0
	var radius := CELL * 0.51
	var ground := Color(0.13, 0.09, 0.19)
	var rim := Color(0.86, 0.80, 0.98)
	var outline := Color(0.03, 0.02, 0.05)
	for y in CELL:
		for x in CELL:
			var dist := Vector2(x - centre, y - centre).length()
			var px := ground
			# The crescent: inside the disc, outside a second disc shifted
			# right — a thin moon on the left rim.
			var inner := Vector2(x - centre - 3.5, y - centre).length()
			if dist <= radius - 3.0 and inner > radius - 3.5:
				px = rim
			elif dist > radius - 2.0:
				px = outline
			px.a = 1.0 if dist <= radius - 1.0 else \
				(maxf(0.0, radius - dist) if dist < radius else 0.0)
			img.set_pixel(x, y, px)
	var tex := ImageTexture.create_from_image(img)
	_badge_cache[SHADOW_BADGE_KEY] = tex
	return tex


## The RULES LINES a permanent's tooltip adds for the combat states Pack 9
## brought, which neither the 1997 sheet nor its cue cards have a word
## for: shadow (printed or granted, CR 702.28b), "can block creatures with
## shadow as though it had shadow", and a block REQUIREMENT — "blocks each
## combat if able" (Watchdog, Invasion Plans) or "blocks this turn if
## able" (Provoke), CR 509.1c. Read off the live values, so a grant or a
## loss until end of turn is what the line says. Empty off the battlefield.
## And the blocker count a creature asks for (CR 509.1b; 2026-12-15).
func combat_notes() -> Array[String]:
	var out: Array[String] = []
	if instance == null or instance.zone != Mtg.Zone.BATTLEFIELD or instance.face_down:
		return out
	if instance.has_keyword(Mtg.Keyword.SHADOW):
		out.append(SHADOW_NOTE)
	elif instance.cur_blocks_shadow:
		out.append(BLOCKS_SHADOW_NOTE)
	if instance.cur_must_block:
		out.append(MUST_BLOCK_NOTE)
	elif instance.must_block_this_turn_any:
		out.append(MUST_BLOCK_TURN_NOTE)
	# The blocker COUNT a creature asks for (campaign 2026-12-15, pblock B1;
	# Goblin War Drums and kin, CR 509.1b) — granted by another card as a
	# rule, so the creature's own text does not say it.
	if instance.is_creature() and instance.cur_min_blockers > 1:
		out.append(MIN_BLOCKERS_NOTE % instance.cur_min_blockers)
	return out


const SHADOW_NOTE := "Shadow: it can block or be blocked by only creatures with shadow."
const BLOCKS_SHADOW_NOTE := "It can block creatures with shadow as though it had shadow."
const MUST_BLOCK_NOTE := "It blocks each combat if able."
const MUST_BLOCK_TURN_NOTE := "It blocks this turn if able."
const MIN_BLOCKERS_NOTE := "It can't be blocked except by %d or more creatures."


## Does this permanent regenerate ITSELF? There is no regeneration
## keyword in this engine, so the honest question is "has it an activated
## ability whose effect is a `RegenerateEffect` with no target spec" — a
## spec would mean it regenerates something ELSE (Ragnar, Elephant
## Graveyard), which is not a badge about this card.
##
## Reads `cur_activated_abilities`, never `data.activated_abilities`:
## Zombie Master GRANTS regeneration at runtime, and Titania's Song takes
## every activated ability away.
func regenerates_itself() -> bool:
	if instance.zone != Mtg.Zone.BATTLEFIELD:
		return false
	for ability in instance.cur_activated_abilities:
		for effect in ability.effects:
			if effect is RegenerateEffect and effect.target_spec == null:
				return true
	return false


## Does this permanent have PROTECTION FROM ARTIFACTS?
##
## The engine has no typed answer: `cur_protection` is a colour bitmask and
## `CardData.protection_from` is the same bitmask, so the one card in the
## pool that grants it — Artifact Ward (`cards/sets/atq/artifact_ward.gd`)
## — expresses it as the three CLAUSES protection is made of, on the live
## lists that already existed for them. We ask for the two that define
## protection as the badge means it: damage from artifact sources is
## prevented AND artifact sources may not target it.
##
## Matching on the engine's own human-readable `desc` is the coupling this
## costs, and it is deliberate: the day `cur_protection` grows a non-colour
## entry, this becomes one lookup in [constant PROTECTION_SLOT].
func warded_from_artifacts() -> bool:
	if instance.zone != Mtg.Zone.BATTLEFIELD:
		return false
	return _names_artifacts(instance.cur_damage_immunity) \
		and _names_artifacts(instance.cur_target_bans)


static func _names_artifacts(entries: Array) -> bool:
	for entry in entries:
		if String(entry.get("desc", "")).contains("artifact"):
			return true
	return false


## How many of [param slots] are KEYWORD cells (they come first), so the
## shadow disc sits with the keywords rather than after the shields.
static func _keyword_badge_count(slots: Array[int]) -> int:
	var n := 0
	for slot in slots:
		if BADGE_SLOT.values().has(slot):
			n += 1
	return n


func _rebuild_badges() -> void:
	# remove_child BEFORE queue_free: a freed-but-not-yet-collected child is
	# still in get_children() for the rest of the frame, so two refreshes in
	# one frame (the duel screen sets `game` after building) used to leave
	# every badge on the card twice.
	for child in _badges.get_children():
		_badges.remove_child(child)
		child.queue_free()
	if instance.zone != Mtg.Zone.BATTLEFIELD:
		return   # the original badges what is IN PLAY
	# `Show abilities on small cards` (§6.4) — *"determines whether each
	# creature's abilities (flying and such) are marked on the card by
	# ability icons."* (`Duel.hlp`, **Dueling Options**.) In Manalink the
	# same switch also gates their tooltips (`windows.c:353,491`); ours are
	# on the icons themselves, so removing the icons removes those too.
	if not DuelOptions.toggle("ShowAbilitiesOnCards"):
		return
	# ACTIVATION COST first — the reference puts a small mana symbol at a
	# permanent's bottom-left for the ability you can use (Urza's Avenger
	# wears the "0" of its "{0}:" ability there).
	for ability in instance.cur_activated_abilities if \
			"cur_activated_abilities" in instance else instance.data.activated_abilities:
		var cost_text: String = ability.cost.text
		var row := ManaIcons.cost_row(cost_text if cost_text != "" else "{0}", BADGE - 3)
		if row != null:
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			for icon in row.get_children():
				icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_badges.add_child(row)
		break   # one cost badge is enough; the big card lists them all
	var slots: Array[int] = []
	for keyword in instance.cur_keywords:
		if BADGE_SLOT.has(keyword) and not slots.has(BADGE_SLOT[keyword]):
			slots.append(BADGE_SLOT[keyword])
	if regenerates_itself() and not slots.has(REGENERATION_SLOT):
		slots.append(REGENERATION_SLOT)
	for color in PROTECTION_SLOT:
		if (instance.cur_protection & color) != 0 \
				and not slots.has(PROTECTION_SLOT[color]):
			slots.append(PROTECTION_SLOT[color])
	if warded_from_artifacts() and not slots.has(ARTIFACT_PROTECTION_SLOT):
		slots.append(ARTIFACT_PROTECTION_SLOT)
	# SHADOW (Pack 9): our own drawn disc, after the sheet's keywords and
	# before nothing else — one badge however many instances it has
	# (CR 702.28c), live, so a Shadow Rift grant shows and Reality Anchor's
	# loss takes it off.
	if instance.has_keyword(Mtg.Keyword.SHADOW):
		slots.insert(_keyword_badge_count(slots), SHADOW_BADGE_KEY)
	for slot in slots:
		var tex := shadow_badge() if slot == SHADOW_BADGE_KEY else badge_from_slot(slot)
		if tex == null:
			continue
		var badge := TextureRect.new()
		badge.texture = tex
		badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		badge.custom_minimum_size = Vector2(BADGE, BADGE)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_badges.add_child(badge)
