class_name HelpPages
extends RefCounted
## THE CONTENT OF THE HELP SCREEN — every word and every icon, as pure
## data, so it can be tested without a scene and so [HelpScreen] stays a
## renderer. Read that file's header for how the screen works; read this
## one for what may go on a page.
##
## ================================ THE RULES OF THIS FILE ================
##
## **1. Nothing here is written from memory.** Magic's rules are easy to
## half-remember and get subtly wrong. Every claim traces to one of:
##
##   * the **1997 MicroProse manual** — the primary authority. Its teaching
##     chapters are ch.8 "The Duel" (pp.59-106) and ch.9 "Dueling in
##     Shandalar" (pp.107-132); the Glossary is pp.159-186 and the
##     "Appendix: Sequence of Play" pp.187-194. Page numbers are PRINTED
##     pages, the convention `docs/glossary-1997.md` uses, and that file is
##     where many of these quotations were already collected and checked.
##   * **`shandalar-src/Duel.hlp`** — the game's OWN shipped help file, the
##     "Dueling Help" the manual points at. Its rules topics ("Mana",
##     "Phases", "Combat Bar", "Stop"…) are cited by topic name.
##   * the **string tables** — `@CUECARD_*` in
##     `shandalar-src/Program/UIStrings.txt` carries the one-line
##     explanation the original itself showed for each icon, and those are
##     reproduced verbatim rather than reworded. Deck-builder cue cards
##     come from `s30/assets/text/Cuecards.txt`, the genuine 1997 copy.
##   * **`docs/mechanics.md`** — for what OUR engine actually does. A page
##     may not promise a rule we have not built, and the page on damage
##     says outright which 1997 structure we lack.
##
## Legacy QUOTE blocks retain source metadata for maintenance, but the
## player sees facts only. Source references belong in developer material.
##
## **2. The icon inventory comes from the CODE, not from guesswork.** Every
## entry's texture is fetched through the very accessor the duel screen or
## the deck builder uses to draw it — [method MiniCard.badge_from_slot],
## [method ManaIcons.symbol], [method FilterBar.sheet_cell] and the rest —
## so a cell index that drifts breaks the help screen's test at the same
## moment it breaks the screen it documents. Nothing is reproduced by eye,
## and no icon appears here that the player cannot actually meet: the
## ability sheet has eighteen cells and our mini card draws twelve of them,
## so twelve are explained. **Cell 17 is BLANK** — 484/484 px of solid
## black — so nothing is ever explained from it (s30 maps Menace there;
## see [constant MiniCard.BADGE_SLOT]).
##
## The ability sheet's own reading was CONFIRMED against the 1997 word
## list `@ABILITYWORDS` (`UIStrings.txt`), whose seventeen entries —
## Flying, Reach, Banding, Trample, First strike, Regenerates, the five
## landwalks, the five colour protections, protection from artifacts — are
## exactly the sheet's seventeen drawn cells. The names on the badge page
## are that table's, verbatim.
##
## **3. The word "interrupt" is banned here**, as `docs/glossary-1997.md`
## §5 bans it everywhere: the 1997 rules had a timing tier faster than an
## instant, it was abolished in 1999, our engine has no such tier, and no
## card in our pool prints the word (our type lines are Scryfall's modern
## ones). Using it in the HELP would promise timing we do not implement,
## which is the one thing a help screen must never do. Where a source
## sentence opens with it, the quotation is elided and marked.
##
## **4. Where 1997 and modern Magic genuinely differ**, the page says what
## the Options switch does rather than picking a side —
## [constant RulesOptions.FORKS] is the list.
##
## **5. Teach only verified, playable behavior.** Do not display development
## archaeology, source citations or speculation in the player's reference.

# ------------------------------------------------------------ the shape --

## Block kinds a page may contain.
const HEADING := "heading"     ## A section title inside a page.
const TEXT := "text"           ## Our own prose.
const QUOTE := "quote"         ## A sourced quotation: `text` + `cite`.
const ICONS := "icons"         ## A list of `entries` (see below).
const CARDS := "cards"         ## Live in-game card examples with captions.
const LINKS := "links"         ## Contents entries: title + generated page index.
const KINDS: Array[String] = [HEADING, TEXT, QUOTE, ICONS, CARDS, LINKS]

## Icon sources. Each names the accessor that the SCREEN ITSELF draws the
## icon with — see [method icon_texture].
const SRC_MANA := "mana"       ## `sym` — the 1997 mana-symbol sheet.
const SRC_BADGE := "badge"     ## `slot` — the ability/protection sheet.
const SRC_STRIPE := "stripe"   ## `color` — the mana stripes on a title bar.
const SRC_SPRITE := "sprite"   ## `key` — an image+mask sprite.
const SRC_TEXTURE := "texture" ## `key` — a whole skin texture.
const SRC_PHASE := "phase"     ## `slot` — one Phase Bar icon.
const SRC_COMBAT := "combat"   ## `slot` — one Combat Bar icon.
const SRC_FILTER := "filter"   ## `row`/`col` — a deck-builder medallion.
const SRC_SET := "set"         ## `code`, optional `rarity`/`legendary` — a set symbol.
const SRC_CURSOR := "cursor"   ## the targeting cursor.
const SRC_COUNTER := "counter" ## `row` — one counter stone off the 1997 strip.
const SRC_DRAWN := "drawn"     ## no texture: the game draws this in code.
const SRC_SHADOW := "shadow"   ## the shadow badge, which [MiniCard] paints itself.
const SRC_NO_AUTO_TAP := "no_auto_tap"   ## the Don't auto tap mark ([NoAutoTapMark]).
const SRC_EFFECT_CARD := "effect_card"   ## the effect cards' button picture ([EffectCards]).


## The reference, in reading order: the newcomer's primer first, then the
## icon reference — the duel's icons, then the deck builder's.
static func pages() -> Array:
	var chapters := [
	["Learning to play", [
		_page_duel(),
		_page_table(),
		_page_mana(),
		_page_colors(),
		_page_card(),
		_page_card_kinds(),
		_page_turn(),
		_page_casting(),
		_page_combat(),
		_page_damage(),
		_page_start_finish(),
		_page_test_hands(),
		_page_ruleset(),
		_page_formats(),
		_page_format_lists(),
	]],
	["Portal starter decks", [preload("res://game/help/ability_glossary.gd").portal_intro(), _page_portal_a(), _page_portal_b()]],
	["Portal Second Age", [_page_second_age(), _page_second_age_themes(), _page_second_age_starters()]],
	["Reading the dueling table", [
		_page_icons_mana(),
		_page_icons_abilities(),
		_page_icons_protection(),
		_page_icons_small_card(),
		_page_icons_counters(),
		_page_icons_counters_more(),
		_page_icons_stripes(),
		_page_icons_phase_bar(),
		_page_icons_phase_marks(),
		_page_icons_combat_bar(),
		_page_icons_table(),
	]],
	["Building your deck", [
		_page_builder(),
		_page_icons_builder_colors(),
		_page_icons_builder_sets(),
		_page_icons_builder_types(),
	]],
	["The adventure", _adventure_pages() + [_page_adventure_plugins()]],
	["Game records", [_page_past_games(), _page_players()]],
	["Abilities and card effects", preload("res://game/help/ability_glossary.gd").pages()],
	]
	var contents := {"title": "Help · Contents", "blocks": [
		_text("Choose a topic below, or type a word in Search the Help at the top (Ctrl+F) to list every page that says it. New to Magic? Start with The Duel, or try the Portal starter guides. Underlined words lead to the page that explains them, and a page that leads elsewhere ends with See also. Use Contents or the Home key to return here; Back and Next turn individual pages."),
	]}
	var result: Array = [contents]
	for chapter in chapters:
		contents.blocks.append(_heading(chapter[0]))
		var entries: Array = []
		for page in chapter[1]:
			entries.append({"title": page.title, "page": result.size()})
			result.append(page)
		contents.blocks.append({"kind": LINKS, "entries": entries})
	return result


## Original teaching prose, not excerpts from the 1997 guide. Decklist
## provenance and exact five-card additions: docs/portal-starters.md.
static func _page_portal_a() -> Dictionary:
	return {"title": "Portal · Starter A", "blocks": [
		_heading("White · Red · Green — creatures and fire"),
		_text("Enable Pack 6: Portal & Second Age in Options → Card Packs. In Magic Battle, look under Playable variants for Portal Starter A (40-card play version). Pair it with Starter B for a gentle first matchup."),
		_heading("Your game plan"),
		_text("Play inexpensive creatures, keep enough defenders to survive, and attack where your opponent cannot trade profitably. Plains and Mountains cast most of your spells; a Forest unlocks your green creatures."),
		_cards([
			["Armored Pegasus", "1 · Take to the skies", "Flying creatures can get past ground blockers. Armored Pegasus is a small early threat; Spotted Griffin gives you a larger one later."],
			["Volcanic Hammer", "2 · Clear the way", "Three damage can remove a blocker so your creatures keep attacking. This is a sorcery: cast it in your main phase with an empty stack, usually before combat."],
			["Blaze", "3 · Plan the finish", "Blaze needs one red mana plus X more mana to deal X damage. Lava Axe deals five damage to a player, not a creature. Count the opponent's life before spending your finishing spell."],
		], "por"),
		_heading("Watch the timing"),
		_text("Defiant Stand is a defensive trick: after your opponent declares attackers, but before blockers, it untaps your creature and gives it +1/+3 for the turn. Keep the right mana available. Tap lands when you need their mana; unused mana can hurt you if mana burn is enabled."),
		_heading("Original or play version?"),
		_text("You can also play the unchanged 35-card Starter A: choose Portal 1997 starters in Magic Battle. The 40-card play version adds one Plains, Mountain, Armored Pegasus, Grizzly Bears and Volcanic Hammer. These guides describe the card rules used in this game."),
	]}


static func _page_portal_b() -> Dictionary:
	return {"title": "Portal · Starter B", "blocks": [
		_heading("Blue · Black · Green — delay and outlast"),
		_text("Enable Pack 6: Portal & Second Age in Options → Card Packs. In Magic Battle, choose Portal Starter B (40-card play version) under Playable variants. Try it against Starter A, then swap decks to learn the other side."),
		_heading("Your game plan"),
		_text("Use creatures to hold the ground while your flyers attack. Removal and return-to-hand effects buy time; drawing cards helps you keep playing threats. Look for Islands and Swamps early, with a Forest for your green creatures."),
		_cards([
			["Snapping Drake", "1 · Win in the air", "Snapping Drake attacks over creatures without flying or reach. Do not leave yourself defenseless: your opponent has flyers too, and some of your creatures cannot block."],
			["Hand of Death", "2 · Choose your answer", "Destroy a nonblack creature during your main phase. Time Ebb instead puts a creature on top of its owner's library, delaying its return and using up the next normal draw."],
			["Gravedigger", "3 · Get a creature back", "When Gravedigger enters, you may return a creature card from your graveyard to your hand. Cast that creature again when you have the mana; it does not go straight onto the battlefield."],
		], "por"),
		_heading("Watch the timing"),
		_text("Command of Unsummoning can return one or two attacking creatures, but only after attackers are declared and before blockers. Monstrous Growth is a sorcery: use its +4/+4 before combat, not as a surprise after blocking. Touch of Brilliance draws two cards, so check how many remain in your library."),
		_heading("Original or play version?"),
		_text("You can also play the unchanged 35-card Starter B: choose Portal 1997 starters in Magic Battle. The 40-card play version adds one Island, Swamp, Coral Eel, Snapping Drake and Hand of Death. Keep a useful opening hand with lands and affordable spells; mulligans give you one fewer card each time."),
	]}


# ---------------------------------------------------------- the primer --
static func _page_second_age() -> Dictionary:
	return {"title": "Second Age · Explore the set", "blocks": [
		_heading("A second doorway into Magic"),
		_text("Enable Pack 6: Portal & Second Age in Options → Card Packs. Deck Builder → Extras has separate Portal and Second Age switches. Second Age has 155 different cards and 165 original English printings, including three illustrations for each basic land. Use the floating Card variant medallion to choose your artwork."),
		_cards([
			["Forest", "Keep the original land design", "The large mana symbol remains visible on the original basic-land face. Your saved deck remembers one printing for each card name."],
			["Lone Wolf", "A choice, not trample", "When blocked, you may put all its combat damage on the opponent instead of its blockers. The blockers still deal their damage to the Wolf. Cunning Giant has a different choice: when unblocked, it can deal all its damage to one of the defending player's creatures."],
			["Relentless Assault", "Attack again", "Untap every creature that attacked this turn. If cast during a main phase, this adds a combat and another main phase immediately after that main phase. Lands do not untap."],
			["Piracy", "Borrow mana, not ownership", "For this turn, you may tap opponents' lands for mana to cast spells. Click an eligible land or use automatic payment. The mana cannot pay activated abilities, and the opponent keeps control of the land."],
		], "p02"),
		_heading("Read the timing"),
		_text("Several tap abilities work only on your turn before attackers are declared. Just Fate, Rally the Troops, Remove and Warrior's Stand instead need an opponent to have attacked you during Declare Attackers. Use that response window before choosing blockers. Current card rules apply even when an old scan uses different wording."),
	]}

static func _page_second_age_themes() -> Dictionary:
	return {"title": "Second Age · Five theme decks", "blocks": [
		_heading("Pick a color and learn its plan"),
		_text("Magic Battle → Portal Second Age decks includes the five original 40-card theme decks. These are unchanged lists. Try them against one another, then edit a copy in the Deck Builder."),
		_cards([
			["Alaborn Cavalier", "Martial Law · White", "Build a small army, attack with flyers, and use the Cavalier to tap a defender. Righteous Charge rewards a wide battlefield. Armageddon destroys your lands too: save it for a strong board, not an empty one."],
			["Talas Researcher", "Spellweaver · Blue", "Fly over ground defenses, delay a creature with Time Ebb, and counter an important spell while it is on the Spell Chain. Tap the Researcher before attackers are declared to draw an extra card."],
			["Predatory Nightstalker", "The Nightstalkers · Black", "Use discard and creature removal to wear down the opponent. Return of the Nightstalkers can rebuild your army from the graveyard, but then destroys your Swamps. Count what you gain before committing."],
			["Goblin General", "Goblin Fire · Red", "Develop Goblins early. The attacking General strengthens your Goblins for the turn; burn removes blockers or finishes the opponent. Wildfire sacrifices four lands per player and hits every creature for four, including your own."],
			["Sylvan Basilisk", "Nature's Assault · Green", "Play sturdy creatures and choose good attacks. Landwalk can make River Bear or Wild Ox unblockable. A creature blocking Sylvan Basilisk is destroyed by its trigger before ordinary combat damage. Hurricane hits both players as well as flyers."],
		], "p02"),
	]}

static func _page_second_age_starters() -> Dictionary:
	return {"title": "Second Age · Two-player starters", "blocks": [
		_heading("Two unchanged 30-card teaching decks"),
		_text("In Magic Battle → Portal Second Age decks, choose Starter 1 and Starter 2. Both work in casual duels, including hotseat and LAN casual play. The Deck Builder warns that they are below 40 cards; tournaments and gauntlets still require at least 40. Games use normal shuffling and rules, not a scripted teaching order."),
		_cards([
			["Prowling Nightstalker", "Starter 1 · Black, red and green", "Put creatures on the board, use discard to limit replies, and clear a blocker with Hand of Death or Volcanic Hammer. Prowling Nightstalker can be blocked only by black creatures. Ogre Berserker can attack immediately thanks to haste."],
			["Angel of Mercy", "Starter 2 · White, blue and green", "Defend the ground and attack with flyers. Temple Acolyte and Angel of Mercy give you life when they enter. Time Ebb delays a creature; Theft of Dreams draws one card for each tapped creature the opponent controls."],
		], "p02"),
		_heading("Swap sides after a game"),
		_text("Look for lands in your main colors and creatures you can cast early. A smaller library runs out sooner: having no cards left is not itself a loss, but trying to draw from an empty library is. For a one-color introduction with fewer mana-color problems, try the five 40-card theme decks."),
	]}


## Player primer, revised after the 2026-09-13 playtest. Rules provenance
## remains in the engine and repository documentation; pages teach play.
static func _page_duel() -> Dictionary:
	return {"title": "The Duel", "blocks": [
		_heading("Build your mana. Play your cards. Defeat the other wizard."),
		_text("Both players normally start at 20 life. Use creatures, spells and abilities to bring your opponent to 0 while protecting yourself."),
		_cards([
			["Forest", "1 · Make mana", "Play a land during your main phase. Tap it to produce mana for your spells."],
			["Grizzly Bears", "2 · Build your battlefield", "Spend mana to cast creatures. They can block immediately, but usually must wait until your next turn to attack."],
			["Lightning Bolt", "3 · Choose your moment", "Attack with creatures or cast spells. An instant can answer a threat on either player's turn when you have priority."],
		]),
		_heading("Three ways to lose"),
		_text("Life reaches 0 or less · You must draw from an empty library · You have ten poison counters. The negative-life option changes when life is checked. Each poison counter shows as a black widow on the life register, the count beside it."),
		_heading("Read the card"),
		_text("A card's instructions can override the usual rules. Hover over it to read the enlarged card and its current state."),
	]}


static func _page_table() -> Dictionary:
	return {"title": "The Dueling Table", "blocks": [
		_heading("Your opponent above · Your cards below"),
		_text("The upper territory belongs to your opponent; the lower territory is yours. Attacking and blocking creatures move into the combat window."),
		_cards([["Serra Angel", "Showcase", "Hover over a face-up card to enlarge it. The Showcase displays the printed card; the small battlefield card shows current stats."]]),
		{"kind": ICONS, "entries": [
			_icon("Mana pool", "Mana produced but not spent appears beside your life register. Click a player's life register when a spell asks you to target that player.", {"src": SRC_MANA, "sym": "G"}, "{G}"),
			_icon("Phase Bar", "The highlighted icon shows the current phase. Add a red Stop where you want the duel to wait for you.", {"src": SRC_PHASE, "slot": 3}, "Phase"),
		]},
		# THE REGISTERS' CUE CARDS AND THE LICH REGISTER (campaign 2026-12-15:
		# RegisterCues, ManaPoolCue, LichRegister).
		_text("Rest the pointer on a life register or on a row of a mana pool for its cue card: whose life points or mana pool it is, and which mana the row counts. With Lich in play the register shows the Lich and the number of cards you have in play; poison counters still show, and you can still flip the register over to the face. Show cue cards, in the Duel Options, turns these hints off."),
		_heading("The prompt tells you what to do next"),
		_text("The Situation Bar asks for attackers, blockers, targets or mana. Done completes the current choice. Cancel abandons a choice when that is still allowed."),
		# THE TERRITORY MENU'S DONE AND CANCEL, THE DOUBLE-CLICK THAT ARRANGES
		# (campaign 2026-12-15: DuelScreen._add_bar_entries, _territory_left_press).
		_text("Right-click the empty ground of a territory for its menu. Done and Cancel head the menu while the Situation Bar offers them; they are the bar's own buttons. Double-click the empty ground of a territory to arrange its cards, and again to let them go; your next duels begin the way you left it, yours and your opponent's half each."),
		_text("When your opponent ends a phase, the bar asks Fast Effects?...end main (end draw or end discard at the end of those phases). A fast effect you use then keeps the phase going, and your opponent may act again before it ends."),
		_text("A question that takes a color or colors (Dream Coat, Prismatic Lace, Shyft) ticks each color you click; Done. answers with all you ticked."),
		_text("In a window that lists choices (a question, a tutor's list of your library, a spell's modes), Up and Down walk the lines and Enter takes the one that is lit. The large card on the window's left shows the card of the name under the pointer, or of the line you are on; before that, the card that asks. Click or tap that large card to read it full-size, or press the key that does it for the Showcase. A list of creatures gives each one's power and toughness, the damage on it, the ID tag (Ctrl+T) where two share a name, and yours or theirs where both sides are listed. The arrow in the window's corner puts the question aside so you can look at the table, the hands and the graveyards; nothing can be played meanwhile, and Answer on the Situation Bar (or Space, Return or Esc) brings the question back. A list of more than 40 lines has a search line on top: type part of a name, and only the lines that hold it stay; Enter takes the first of them."),
		_text("Ring of Ma'rûf works as in 1997: when you would draw a card during your turn and the Ring is untapped with {5} to pay, the duel asks whether to use it. Yes pays {5}, and you pick any card of the 1997 game to put into your hand instead of the draw; the Ring is exiled. The computer uses its Ring too, and wishes for the card its moment needs: burn that wins, an answer to an attack that would kill it, a Mox for a card it cannot pay for, or the biggest creature it can cast."),
		_text("Some payments belong to no card's ability: Channel's life for colorless mana, Guardian Angel's extra points of prevention, the mana that pays off Sabertooth Cobra's or Nafs Asp's later effect, a licid's cost to end its effect, and the permanent sacrificed to ignore Volrath's Curse or Damping Engine. Right-click your territory, or the card concerned, to make them. The Situation Bar reminds you of a payment that is due."),
		_heading("Keep these keys handy"),
		_text("%s: Done · %s: Cancel · %s: press the sole available action button. On a controller %s is that button, %s is Done and %s the button beside it (Skip or Cancel), wherever the pointer is; %s is Cancel, %s shows or hides the hand and %s opens the pause menu. %s brings the Showcase card up full-size to read, and closes it again; a click on the card does the same unless Options, Display turns that off. Change any of them under Options, Controls. Right-click cards and table areas for their menus. The controller's D-pad jumps to the next card, button or list row that way, and keeps going while held; Right from the sidebar stops at the Phase Bar, whose right-click menu sets a Stop. When the duel asks you for something, the pointer goes there by itself: to the opponent or their creatures for a spell that harms, to your own for one that helps, to the first creature that can attack or block, to a land that pays, to the first answer of a window. While you choose a target, a discard or where damage goes, the D-pad stops only at what you may choose and at the Situation Bar's buttons. Afterwards the pointer is back where it was. Options, Display, Pad pointer goes to the choice turns this off." % [
			Controls.key_text("duel_done"), Controls.key_text("duel_cancel"), Controls.key_text("duel_space"),
			Controls.pad_text("duel_space"), Controls.pad_text("duel_done"), Controls.pad_text("duel_second"),
			Controls.pad_text("duel_cancel"), Controls.pad_text("duel_hand"),
			Controls.pad_text("duel_pause"), Controls.text("duel_read")]),
		# THE ESCAPE LADDER (DuelScreen._on_escape; a LAN table's own window,
		# SgDuelView): the window on top first, the Pause window last.
		_text("Cancel takes back one thing at a time: with windows up it closes the one on top, a LAN table's own window included, and with nothing left to cancel it opens the Pause window, as at the duel's opening."),
		_text("The Pause window offers three buttons: Return to game, Concede duel (it asks first, and a conceded duel counts as a loss), and one way out named for where it goes: Quit to battle menu in Magic Battle, and Quit to main menu in a Gauntlet, an adventure or at a LAN table. Over a test it offers Return to game, Restart test and Quit and edit."),
		_heading("Hand, library and graveyard"),
		_text("Your hand holds cards you can play. The face-down library supplies draws. Click either graveyard to inspect discarded cards; the menu also opens the exiled cards, which the 1997 rules call the out-of-play cards (View the out-of-play cards)."),
		# THE HAND WINDOW'S SCROLLBAR (2026-12-15: StackHand.scroll, lit_arrows;
		# the list stops at its two ends).
		_text("A hand window that would run past the foot of the screen lists what fits, ending with your newest card, and has a slim scrollbar on its right edge. Its two arrows, the mouse wheel over it and the bar scroll the list, and an arrow lights up while cards lie off the list that way. The title bar still counts every card."),
		# THE HAND WINDOW'S HOME (2026-12-15: DuelScreen.hand_home,
		# _seat_hand_windows): against the right edge, the rows beside it.
		_text("Your hand window opens against the right edge of the screen and your lands and artifacts gather beside it. Drag it by its title bar wherever you like: it opens there next time, and no card on the table moves with it."),
		# THE 1997 POTENTIAL DRAWS (RulesOptions.potential_draws,
		# PotentialDrawCards): the fork's own Options text, said for the hand.
		_text("Under the 1997 rules (Potential draws, in Options, under Rules), the cards you draw in your draw phase wait in your hand face down, titled Draw a card. Click one to draw it: both players may use fast effects before and after each draw, and any you leave are drawn before the phase ends. Your opponent sees how many wait."),
		# AN OPEN PILE AND THE SITUATION BAR (GitHub issue #20,
		# DuelScreen._layer_graveyard): over the bar while looked at, the bar
		# over it on its own row while a target is chosen in it.
		_text("An open graveyard, with the exiled cards and the ante beside it, lies over the Situation Bar while you look through it: its Done, or a click outside it, closes it and brings the bar back. When you choose a target in it, as for Raise Dead, the Situation Bar stands over it on a row of its own above its Done, so you can still read what is asked and Cancel the spell."),
		# PLAYING FROM THE HAND, THE GRAVEYARD AND THE LIBRARY'S TOP (Pack 10:
		# cycling's hand menu, DuelScreen._open_hand_action_menu; Yawgmoth's
		# Will's ringed graveyard cards and Temporal Aperture's library click,
		# DuelScreen._on_graveyard_card / _click_library_top).
		_text("A card with an ability that works from your hand, such as cycling, asks what you want when you click it: Cast it (Play, for a land) or use the ability, such as Cycling {2}; its right-click menu offers the ability too. When you may play cards from your graveyard, as Yawgmoth's Will allows, click your graveyard: the cards you may play now are ringed, their names yellow, and a click on one plays the land or casts the spell. When you may play the top card of your library, as Temporal Aperture allows, a click on your library shows that card and plays it; a spell then offers to be cast without paying its mana cost."),
		_heading("Hotseat · Take turns privately"),
		_text("Player 1 uses the lower playfield; Player 2 uses the upper one. Names carry (below) or (above). Drag either hand stack by its title bar; both buttons move with it. Press Show hand when the other player looks away. Hide hand%s conceals it again. The other hand shows only its card count. Opening hands and mulligans use the same Show/Hide button. The opening screen gives one privacy reminder; during the duel, the Situation Bar names the player who must act and keeps the phase or choice instruction visible." % _or_key("duel_hand")),
		_heading("Hotseat · Let your opponent respond"),
		_text("The turn player keeps control through routine phases. Before pressing Done, give your opponent time to say they want to respond. Press Opponent below Show/Hide to hand over; the other player reveals their hand and can cast an instant or use an ability. Their Done returns control. This shortcut assumes the silent opponent passes: it cannot rewind an action already resolved. Blockers, combat-damage assignments and required card choices still hand over automatically. Every handover and new turn hides both hands."),
		_heading("Demo · Watch both players"),
		_text("In AI-versus-AI games, both players have matching draggable hand stacks. Both hands stay openly visible throughout the duel, including responses and turn changes. Watching a hand does not let you play its cards."),
		_heading("Duel Screen Options"),
		_text("The button with three sliders under the large card opens Duel Screen Options: Name targets and X in the duel log; Colorblind-safe mana colors (a mana symbol for each color on the small cards in place of the stripes); UI scale (the Situation Bar, the dialogs and questions, the Pause window, the menus and the duel log at 100%%, 115%%, 130%% or 150%%; the cards keep their size, and so do the coin toss and the opening hand's window); and the Attack-all key: while you choose attackers, %s puts every creature that can attack into the attack, and Done sends it — where attackers are final (the 1997 rule), the first press asks on the Situation Bar and a second press commits them. Its Duel Options... button opens the 1997 Duel Options." % Controls.key_text("duel_attack_all")),
		# THE THREE CHOICES OF 2026-12-15 (DuelScreenOptions.HOVER_PAUSE_LABEL,
		# ManaBurnWindow.LABEL, CoinFlipShow.LABEL), in the window's own words.
		_text("Five more rows are choices (Big hand and Upright table, below). Showcase on hover: At once, After a short pause or After half a second (1997). When the pointer comes onto a card, the Showcase shows it at once, or only when the pointer has rested there; a click, a right-click look and the keys show a card at once either way. At once unless you choose otherwise."),
		_text("Mana Burn! window: Off, Window (1997) or Short notice. When unspent mana burns, the window stands in the burned player's territory for three seconds, or until any key, click or pad button; the short notice is one line over the Situation Bar. Off unless you choose it."),
		_text("Coin flips from cards: Log only, Window (1997) or Short notice. The window names the card and whose flip it is, turns the coin and keeps a tally of a run; one press ends the turning, a second closes it. With Show coin flip animations off the coin is shown already down. Log only unless you choose it."),
		# THE TRY OUT MENU (the follow-up round of 2026-12-15: DuelTryMenu,
		# DuelScreenOptions.TRY_OUT_LABEL), off by default.
		_text("Try out menu, off unless you tick it, adds Try out as the last line of the menu a right-click on a territory opens, in a Free play duel against the computer; a Test hands duel always has that line, and its page says what the line does. The first use shows Try out used. This duel is not recorded. and the duel keeps no game record. It is never offered at a LAN table, a hotseat, a match, the Gauntlet or in the adventure."),
		# BIG HAND (2026-12-18, the owner's pick: a Duel Screen Options choice; FanHand's sliding row).
		_text("Big hand: with the hand shown as a fan of cards, a row holds up to seven cards. Two rows (the default) puts the rest in a second row behind it, and both rows slide past fourteen; Sliding row keeps one row that you slide with a finger, the mouse wheel or the arrows at its ends, which glow when a card you can play now lies that way. On the upright table the fan always slides."),
		_text("The fan of cards shows at most seven cards a row. Drag the small grip at its top left to move the whole fan anywhere on the table (sideways it keeps clear of the Situation Bar); the place is remembered, sideways and upright apart. Double-click (or double-tap) the grip to put it back."),
		_text("With a controller the D-pad walks the fan card by card, Up and Down between its two rows, and on past the arrow at a row's end, which slides the next cards into view; A on the grip picks the fan up, the D-pad or the left stick moves it and A or B puts it down, and holding A on the grip (or pressing A twice) puts it back."),
		# THE UPRIGHT TABLE (campaign 2026-12-18: UprightMode.LABEL, WORDS), off by default.
		_text("Upright table, Off unless you choose When the screen is upright, lays out the title menu, Magic Battle and the duel upright on a phone or tablet held upright, with Done and Cancel under your thumb; every other screen stays sideways."),
		# THE EFFECT CARDS (campaign 2026-12-15: EffectCards, EffectCardLayer).
		_heading("Show invisible effects"),
		_text("Show invisible effects, on the table's and a card's right-click menu, shows the effect cards: each lasting effect a spell or ability left on a card stands behind that card as a yellow card, titled by its kind and wearing the picture of the card it came from. Rest the pointer on one to read it on the large card. A delayed effect with no card under it stands at the top of its player's territory."),
		_text("Effect cards are for information only. They are off until you turn them on: the menu entry%s, or the button with the small yellow card under the large card." % _or_key("duel_invisible")),
		# THE EIGHT SOUNDS AND THE THREE PICTURES OF 2026-12-15 (DuelAudio.cue_for;
		# the skin keys life_liched, card_frame_special, mana_burn_panel).
		_heading("Sounds and pictures from your 1997 game"),
		_text("Eight more moments of a duel have their 1997 sounds: a creature regenerating, control of a card taken, an ability used that is not a mana tap, a counter put on a card, a creature exiled from play or a card exiled from a graveyard, a color changed, a card's text changed, and a library shuffled. Six of those sounds, the Lich picture, the effect cards' yellow frame and the Mana Burn! picture come from your copy of the 1997 game: a skin built before they were added plays without them, so build your skin again to bring them in."),
	]}


static func _page_mana() -> Dictionary:
	return {"title": "Mana — the fuel of every spell", "blocks": [
		_heading("Lands make mana; mana pays costs"),
		_cards([["Forest", "Tap a land", "Click an untapped Forest to add one green mana. The land turns sideways and normally untaps at the start of your next turn."],
			["Llanowar Elves", "Other cards make mana too", "These Elves can tap for green mana. Unlike an ordinary land, a creature with a tap ability must wait until it is no longer summoning-sick, unless it has haste."]]),
		_heading("Reading the symbols"),
		{"kind": ICONS, "entries": [
			_icon("A colored symbol", "Each {G} requires one green mana. The other four colors work the same way.", {"src": SRC_MANA, "sym": "G"}, "{G}"),
			_icon("A number", "A generic cost can be paid with any type of mana. {2}{W}{W} needs two white mana and two more mana of any type.", {"src": SRC_MANA, "sym": "2"}, "{2}"),
		]},
		_text("{X} is an amount you choose while casting. {T} is a tap cost: turn that permanent sideways to pay it."),
		_heading("Lands that ask for a land"),
		_text("Some lands ask for others as they come into play: Lotus Vale wants two untapped lands sacrificed, Jungle Basin an untapped Forest returned to your hand. When you don't have them, the game says so before the land is lost: put it into the graveyard, or Cancel and keep it. A list names a land as the table shows it: an Island under a Phantasmal Terrain reads Forest (was Island)."),
		_heading("Spend it before it empties"),
		_text("Under plain Modern rules, mana does not carry into the next step. The 1997 timing option empties pools at phase boundaries instead: the upkeep and the draw are a phase each, and combat is one, so mana made during an attack lasts until combat is over. Mana burn is on by default, with the 1997 timing: lose 1 life for each unspent mana when the pool empties. You can change either option in Options, under Rules."),
		_text("Tapped a land by mistake? With Take back mana switched on in Options, click it again to untap it and take its mana back (see Paying manually, under Casting spells and the Spell Chain)."),
	]}


static func _page_colors() -> Dictionary:
	return {"title": "The five colors of magic", "blocks": [
		_heading("Five lands · Five colors"),
		{"kind": ICONS, "entries": [
			_icon("White · Plains", "Healing, protection and organized armies.", {"src": SRC_MANA, "sym": "W"}, "{W}"),
			_icon("Blue · Island", "Card drawing, countermagic and flying creatures.", {"src": SRC_MANA, "sym": "U"}, "{U}"),
			_icon("Black · Swamp", "Destruction, discard and power bought at a price.", {"src": SRC_MANA, "sym": "B"}, "{B}"),
			_icon("Red · Mountain", "Direct damage, aggressive creatures and destruction.", {"src": SRC_MANA, "sym": "R"}, "{R}"),
			_icon("Green · Forest", "Large creatures, mana growth and combat boosts.", {"src": SRC_MANA, "sym": "G"}, "{G}"),
		]},
		_heading("Color is not the same as mana production"),
		_text("Most lands are colorless even when they make colored mana. A color-changing spell changes an object's color, not its land types or the mana it produces. Colorless is not a sixth color."),
		_text("A card can have more than one color. Colored symbols in its mana cost normally determine those colors; effects can change them during a duel."),
	]}


static func _page_card() -> Dictionary:
	return {"title": "The parts of a card", "blocks": [
		_cards([["Serra Angel", "Name → cost → type → rules → power/toughness", "The name is at the top, the mana cost at top right, and the type line below the art. Read the rules box for abilities. The bottom-right 4/4 means 4 power and 4 toughness."]]),
		_heading("Printed card and current creature"),
		_text("The Showcase shows the printed card; on a copy, such as a Clone, it shows the card copied, and Original type on the card's menu shows the copy's own card. The small battlefield card shows its current power/toughness: green when boosted, red when weakened, and cyan when a non-creature card has become a creature. Damage is a separate dagger and number; it does not subtract from the displayed toughness."),
		_heading("Cost : effect"),
		_text("An activated ability has a colon. Pay everything before it to get the effect after it. A yellow card name indicates an available action; click a permanent to choose an ability."),
		_heading("Art is not a rule"),
		_text("A creature flies only if its rules give it flying. Its illustration, flavor text and artist credit do not change what it can do."),
	]}


static func _page_card_kinds() -> Dictionary:
	return {"title": "The kinds of card", "blocks": [
		_cards([["Swamp", "Land", "Usually one land play per turn, in your main phase with an empty Spell Chain. Playing a land does not use the chain."],
			["Grizzly Bears", "Creature", "A permanent that can attack and block. Summoning sickness prevents attacking and paying tap costs until your next turn, unless it has haste."],
			["Sol Ring", "Artifact", "A permanent with its own abilities. Some artifacts are also creatures; they follow both sets of rules."],
			["Unholy Strength", "Enchantment / Aura", "An enchantment stays on the battlefield. An Aura is attached to the object it enchants."],
			["Fireball", "Sorcery", "Cast during your main phase, with an empty chain. It resolves, then goes to the graveyard."],
			["Lightning Bolt", "Instant", "Cast on either player's turn whenever you have priority, including the fast-effects windows in combat."]]),
		_heading("Where a finished card goes"),
		_text("Used spells, discarded cards and destroyed permanents normally go to their owner's graveyard. Exile is a separate zone; moving a creature there is not destroying it."),
		_heading("One legend of a name"),
		_text("When two legends of the same name are in play, whoever controls them, the one that became that legend last goes to the graveyard — the 1997 rule, first in time, first in right. A Clone or a Vesuvan Doppelganger that turns into a legend already in play is the one that goes. When a Clone or Vesuvan Doppelganger arrives, a legend already in play is offered last and the question says the copy would be buried; the computer never chooses it. Options › Rules also has a Modern legend rule switch, off unless you turn it on: then each player may keep one legend of a name of their own, and a player who has two or more chooses which one to keep — the rest go to the graveyard. A copy of your opponent's legend is then no duplicate at all."),
	]}


static func _page_turn() -> Dictionary:
	var entries: Array = []
	var names := ["Untap", "Upkeep", "Draw", "Main Pre-Combat", "Combat", "Main Post-Combat", "Discard", "Cleanup"]
	var hints := ["Untap your permanents and begin your turn.", "Resolve upkeep effects and payments; the first chance to use fast effects.", "Draw a card, then use fast effects if you wish.", "Play a land and cast spells while the chain is empty.", "Declare attackers, declare blockers, use combat tricks, then deal damage.", "Another chance to play your land or cast spells before ending the turn.", "Discard down to your maximum hand size, normally seven.", "Remove marked damage and end until-end-of-turn effects."]
	for i in names.size():
		entries.append(_icon("%d · %s" % [i + 1, names[i]], hints[i], {"src": SRC_PHASE, "slot": i}, str(i + 1)))
	return {"title": "The turn and its phases", "blocks": [
		{"kind": ICONS, "entries": entries},
		_heading("Stops keep a window open"),
		_text("Mark a phase with a red Stop to wait there. Required choices always stop play. A payable fast effect holds the combat windows after attackers and blockers are declared."),
		_text("An ability you may use in one step only holds that step by itself when you can pay for it and it would do something: Rock Hydra's new head and Colossus of Sardia in your upkeep, a Hammer of Bogardan in your graveyard, Festival in your opponent's upkeep."),
	]}


static func _page_casting() -> Dictionary:
	return {"title": "Casting spells and the Spell Chain", "blocks": [
		_cards([["Lightning Bolt", "1 · Choose a spell", "Click the spell in your hand. Double-click to use automatic mana payment; you still choose its targets."],
			["Grizzly Bears", "2 · Choose a legal target", "For a card target, click the card. To target a player, click their life register. A spell without a legal required target cannot be cast."],
			["Counterspell", "3 · Give both players a chance to respond", "Spells and abilities wait on the Spell Chain. When both players pass, the newest item resolves first. Then both players get another chance to act."]]),
		# THE CHAIN AS A PILE (GitHub issue #23, DuelScreen.ChainColumn and
		# _dress_chain_runs): the newest whole, the older by their name bars.
		_heading("Reading the Spell Chain"),
		_text("The Spell Chain hangs down the left of the battlefield under its title, which counts the objects on it. The newest, which resolves first, shows whole, its tan band saying who put it there; the older ones lie under it showing only their names, as a pile of lands does. Rest the pointer on a name, or reach it with the keys, to lift that card whole and see what it aims at. The same ability of the same card used again and again in a row, aimed alike, stands as one card marked ×2, ×3 and so on, the mark counting down as they resolve."),
		_heading("Paying manually"),
		_text("When the prompt asks for mana, click your mana sources to pay: the ones you can use now have a yellow frame. A source whose own mana ability costs mana, such as Apprentice Wizard, taps a land for it. A tap ability cannot use an already-tapped permanent. Cancel before submitting if you want to abandon the spell."),
		# THE BAR NAMES THE COLORS OF A SHARE ONLY CERTAIN COLORS MAY PAY
		# (2026-12-16: DuelScreen._paying_prompt, SHARE_NOTE).
		_text("The Situation Bar counts down the mana still owed as you pay. When only some colors may pay part of it, as with Soul Burn's X, it names them: Tap {6}{B} ({4} of it black or red)."),
		# TAKING A MANA TAP BACK (campaign 2026-12-15: Settings.TAKE_BACK_MANA,
		# ManaTakeback; the Options screen's last row, off by default).
		_text("Take back mana, in Options (its last row, off unless you turn it on), lets you take a mana tap back: click a land you just tapped to untap it and take its mana back, and Cancel also untaps the lands you tapped for the spell you cancel. It works only while that mana is still in your pool and nothing else has happened, and only for a tap that did nothing but add mana, or changed nothing else than the tapped card itself: the depletion counter Timberline Ridge puts on itself goes back with its tap, but City of Brass, whose tap also deals damage to you, stays tapped. Your opponent passing in the meantime does not count: the duel waits for you, and if you take the mana back your opponent is asked again. A card with an ability you could use now, such as Mishra's Factory, opens its menu on a click; Take back its mana is the last line there. With it off, as in 1997, a tapped land stays tapped and a canceled spell's mana stays in your pool. It works at your own table only: a LAN table plays as with it off."),
		_text("Choose mana by hand, in Options, makes a single click on a spell or ability wait for the mana you choose, as in 1997, even when your mana pool could pay: tap lands, or click a color in your mana pool to pay with one of its mana (double-click the color for all of it, or right-click the pool for Spend 1 mana). When one tap makes more red than the red in the cost, as a Dwarven Hold can, the rest of it waits in your pool if another color there could pay too, and you click the one you want to give. A double-click on the card still pays automatically, first with the mana your other cards don't need: with red cards in your hand, a {1} takes your green mana, or your Forest, before the red. Without the switch, mana already in your pool pays first, and a click waits only where the pool leaves you a choice: with a green and a red mana in it and {1} to pay, the colors you can give are framed in yellow, and you click the one you want to spend. Shift+click a spell or ability to choose its mana once, whatever the switch says. Both work at a LAN table too."),
		_text("While a spell waits for its mana, clicking a dual land, Birds of Paradise or City of Brass taps it for the color the cost still needs; you are asked only when the choice is really yours. Fellwar Stone and Reflecting Pool make the color the cost still needs too, and so does automatic mana payment; a Stone or Pool you marked Don't auto tap this card asks for its color whenever you tap it. Where the color is yours to choose, the click opens a menu with a line for each color, for a Stone or a Pool as for a dual land."),
		_text("Don't auto tap this card, on a card's right-click menu, keeps that mana source out of automatic mana payment until you choose it again; you can still tap the card yourself. The button with a struck-through tap arrow under the large card shows which of your cards wear the mark."),
		_heading("Pay for attacker, Pay for blocker"),
		_text("When a card such as Propaganda, Elephant Grass or Koskun Falls makes a creature's attack or block cost something, the game asks about each such creature, in the 1997 words: \"Grizzly Bears can't attack unless its controller pays {3}. Pay for attacker?\" No leaves that creature out and the rest of your attack (or blocks) stands; Yes pays. You choose the mana yourself when Choose mana by hand is on, when you hold Shift as you press Done, or when the card asking for it wears Choose the mana for its payments; with Choose mana by hand on, mana in your pool waits too, and each step offers Spend 1 mana with its color, Tap a card for mana or Tap the rest for me, at a LAN table as well; otherwise the game pays as it does for a spell. A creature whose cost can no longer be paid stays out without a question."),
		_text("Choose the mana for its payments, on the right-click menu of a card that asks for mana while it resolves (Mana Vault's upkeep, echo, cumulative upkeep, an opponent's Nether Void), lets you pick which of your cards pay it, one at a time, with Tap the rest for me as the last choice. Without the mark the game pays automatically, unless Choose mana by hand is on, or you answer the question with its third line, Yes, choose the mana (Pay, and choose the mana in your upkeep), which is there whenever the mana could come from more than one place and holds for that one payment; the question then says what a plain yes would tap (Paying taps Forest and Taiga, unless you choose the mana). The same button under the large card shows it as a tap arrow on a pale blue disc. It works at a LAN table too."),
		_text("Choose mana by hand also has you choose the mana for every payment a card asks of you as it resolves, such as Mana Vault's {4} or a Nether Void's toll, whether or not the card wears the mark, at a LAN table too: mana in your pool waits, and each step offers Spend 1 mana with its color, Tap a card for mana or Tap the rest for me. A Fellwar Stone or a charged mana battery can pay those payments too; paying by hand, you name its color when the choice is yours, or how many counters to spend."),
		_heading("Targets are checked again"),
		_text("A spell or ability with no legal targets left does not resolve. A creature with protection can make a matching colored target illegal. Not all effects target: an effect that affects all creatures can still affect protected ones."),
		_text("A spell that divides its damage, such as Fireball, splits it among all the targets chosen when it is cast. A target gone when it resolves loses its share; the others take no more."),
	]}


static func _page_combat() -> Dictionary:
	return {"title": "Combat", "blocks": [
		_cards([["Hill Giant", "1 · Choose attackers", "Click the creatures you want to attack with, then Done. Attacking usually taps them. You attack the other player, not their creatures. A creature that can band with an attacker already chosen is asked \"Band with which attacker?\" — click that attacker to form the band, or click the creature again to attack alone. A band stands in one blue frame in the Combat window. If Done is refused, your attackers stay chosen and the Situation Bar says why; where attackers are final (the 1997 rule), a refused attack may be taken back. When none of your creatures can attack, Begin declares no attack for you and the Situation Bar says No creature can attack."],
			["Grizzly Bears", "2 · Choose blockers", "Click your blocker, then the attacker it should block. Repeat, then Done. Several creatures can block the same attacker."],
			["Will-o'-the-Wisp", "3 · Use fast effects before damage", "After blocks are declared, use instants and activated abilities. With modern damage timing, buy regeneration now: click the creature, select its regeneration ability, and pay the cost."],
		]),
		# THE BLOCK CHECK BEFORE DONE (campaign 2026-12-15: BlockNeedMarks,
		# DuelScreen._block_check_stops_done).
		_text("An attacker that can't be blocked except by two or more creatures wears a count while you choose blockers: needs 2, then 1 of 2, and nothing once it has enough. The Situation Bar keeps the count, and Done over a block that is still short answers in red and keeps your blocks, so you can add the missing blocker or take the block away."),
		_heading("4 · Assign and deal damage"),
		_text("When asked to divide damage, each click assigns one point. Cyan (ice-blue) dagger counts show the points assigned so far, including earlier groups. This is a damage preview, not a counter. Once all assignments are complete, damage is dealt; red damage counts show the damage actually marked on surviving creatures."),
		_text("The division is free: put each point on whichever blocker you like, in any order. With Free combat damage division switched off in Options, the 2009-2024 order applies: give the first blocker lethal damage before the next. Trample carries over by itself: each blocker is given lethal damage, the rest hits the defending player, and there is nothing to click. You divide a trampler's damage only when it can't destroy all its blockers."),
		_heading("First strike and blocked attackers"),
		_text("First strike deals damage in an earlier step. A blocked attacker stays blocked even if its blockers leave combat; without trample it does not hit the player."),
		# TWO RULESETS, TWO ANSWERS (the owner, 2026-12-23): the sources are at
		# RulesOptions.tapped_blockers_deal_nothing.
		_heading("A blocker that is tapped: 1997 rules and modern rules differ"),
		_text("Modern rules (what the game plays unless you change it): a blocker that is tapped still deals its combat damage. Block with a Samite Healer or a Prodigal Sorcerer, use its ability before the damage, and it does both."),
		_text("1997 rules (Fifth Edition; Damage prevention step on, in Options, under Rules): a blocker that is tapped before combat damage deals none. It still takes damage, and the attacker stays blocked. So a Prodigal Sorcerer that blocks either uses its ability or fights, and an Icy Manipulator used on a blocker saves your attacker from it. A Samite Healer used in the damage prevention step, after the damage, has already dealt its own."),
		_text("Example: a Prodigal Sorcerer blocks a Grizzly Bears and deals it 1 damage with its ability. Modern rules: the Sorcerer's combat damage makes it 2, and the Bears die. 1997 rules: the Bears take only the 1 and live. Under both, attackers deal their damage tapped, and the damage step looks at the blocker as it is then: one untapped again in time deals its damage."),
		_heading("How the computer blocks"),
		_text("The computer blocks to stay alive. When the life it would have after your attack is no more than the power of all the creatures you could attack with next turn, it blocks even with a creature it will lose. A Sorcerer or a Wizard also uses its cards that shrink an attacker, such as Sorceress Queen, Singing Tree, Island of Wak-Wak or Shrink: before blocks, so that its blocker survives and kills your creature, or once blocks are known, to take the damage out of an attacker."),
	]}


static func _page_damage() -> Dictionary:
	return {"title": "Damage, death and regeneration", "blocks": [
		_cards([["Will-o'-the-Wisp", "Regeneration costs {B}", "Pay one black mana for a shield. The next time this creature would be destroyed this turn, it taps, clears its damage and leaves combat instead. Paying alone does not tap it or remove it from combat."],
			["Kormus Bell", "Animated lands are creatures too", "While the Bell's effect applies, Swamps are 1/1 black creatures as well as lands. Their cyan power/toughness shows the live size, including other bonuses. This is a continuous effect, not an activation."]]),
		_heading("Modern damage timing: act before the hit"),
		_text("After choosing blockers, press Done to enter the fast-effects window. Activate regeneration and let it resolve before you pass into combat damage. You cannot regenerate a creature that is already in the graveyard."),
		_heading("1997 damage prevention step: wait for the prompt"),
		_text("With Damage prevention step enabled, damage waits for prevention, healing and redirection. A regeneration window follows for creatures that would still be destroyed. Use regeneration there when the prompt asks for it. Under these rules a blocker you tap before the damage deals none, so keep a blocking Samite Healer for this step (see Combat)."),
		_text("Reverse Damage protects you, not a creature. Jade Monolith can save a creature by redirecting its damage to you. In the classic window, Simulacrum and Reverse Polarity also recover damage from that window as it actually reaches you; prevented or redirected-away damage earns no life. In modern rules they count only damage already dealt when they resolve."),
		_heading("When two effects change the same damage"),
		_text("A Lightning Bolt aimed at you with your Forethought Amulet and an opponent's Furnace of Rath on the table: the Amulet first makes it 2 and the Furnace doubles that to 4; the Furnace first makes it 6 and the Amulet brings it down to 2. Under modern rules, when a spell, an ability or combat would deal such damage to you or your creature, you choose which applies first and the rest apply to the result; in combat the damage waits for your answer. With Fixed order for damage effects on (the 1997 rules), nobody is asked, and whatever increases the damage applies after everything else."),
		_text("What costs you nothing applies first, then the shields you have already paid for, then what makes you pay: counters, your life, a creature of yours. A Rock Hydra whose {R} shield is up keeps its heads while the shield lasts, and a Circle of Protection is spent before Veteran Bodyguard takes the blow. When you are asked, the effects are listed in this order and the first one is suggested; the others say what you would lose."),
		# TWO REPLACEMENTS FOR ONE DEATH (CR 616.1, DyingReplacements):
		# asked under every rule set.
		_text("A creature that would die can have two effects that change where it goes: its own, such as Firestorm Phoenix returning to its owner's hand, and an exile, such as Disintegrate's or Forbidden Crypt's. Its controller is asked \"Which replacement applies to Firestorm Phoenix first?\", and the one chosen decides where the card goes."),
		_heading("Read your active protection"),
		_text("A small shield on a player's portrait shows active damage effects. Click it for the source, what the effect does and its duration. The list updates as shields are used or expire, including online. Eye for an Eye mirrors damage; it does not prevent your damage."),
		_heading("What regeneration cannot save"),
		_text("Sacrifice, exile, toughness of 0 or less, and destruction that says it cannot be regenerated. Ordinary damage remains marked until cleanup and adds up across hits; reducing toughness is not damage."),
	]}


static func _page_start_finish() -> Dictionary:
	# What ends the shuffle's row: the bar's two confirm keys as bound NOW,
	# a click or a tap (DuelScreen._on_control, ShuffleFan.hurry).
	var presses := PackedStringArray()
	for action in ["duel_space", "duel_done"]:
		if Controls.text(action) != Controls.UNBOUND:
			presses.append(Controls.text(action))
	presses.append("a click")
	return {"title": "Starting and finishing a duel", "blocks": [
		_cards([["Forest", "Keep or redraw?", "Look for enough mana to cast your early spells. You may keep your opening hand or mulligan: redraw one fewer card each time. Your deck, beside the answers, lists the deck you play."]]),
		_heading("Play or draw"),
		_text("The toss winner chooses who plays first. The first player skips their first draw step; the other player draws on their first turn."),
		_text("Both decks are shuffled as the duel opens, and you hear it. Shuffle animation in Options also shows it, as the 1997 game did: each library lays a row of its card backs out and gathers them back, for about a second. A press ends it at once (%s or a tap), and the Pause window holds it, the coin toss waiting until you return. It is on unless you switch it off." % ", ".join(presses)),
		_heading("Winning, losing and drawing"),
		_text("A player loses through life, poison, or an impossible required draw. If both players lose at the same time, the duel is a draw. Concede ends your duel after confirmation."),
		_heading("Magic Battle's dice"),
		_text("In Magic Battle, the die beside each seat's heading rolls that seat alone: a deck the chosen format allows, a name and a look, all at random, ready to change before Go!. The first seat's die also sets your territory background (your play-mat) to follow the deck's color, in one of its three arts; against the computer, the opponent's half always follows its own deck. In Hotseat each seat chooses its own territory background, and each seat's die sets its own."),
		_heading("Ante and matches"),
		_text("Ante puts the chosen cards at stake for the duel. Review the ante setting before starting. Nine cards are made for ante games only — Contract from Below, Darkpact, Demonic Attorney, Jeweled Bird, Bronze Tablet, Rebirth, Tempest Efreet, Timmerian Fiends and Amulet of Quoz: with Ante off they can't be cast or used, and the duel says \"Ante must be on\" for them. In a match, the sideboard lets you change your deck between games while keeping the selected format legal. A best-of match and a Gauntlet run are saved after every duel, never in the middle of one. A duel's result is saved the moment the duel ends, before its End of Duel window is closed. An AI Demo match is not saved. A run whose coming opponents need a card pack that is switched off cannot be resumed until the pack is enabled again. Inside a match or a Gauntlet, the Pause window's way out (Quit to battle menu in a match, Quit to main menu in a Gauntlet) and the button on the duel's opening screen (Reconfigure duel, or Quit Gauntlet) ask first. Once a duel has been played, the match or run stays saved as it stood before the duel in play, which is not kept; before that, leaving ends it. Resume match on Magic Battle takes a saved match up again. The Gauntlet offers a saved run when you enter it: Resume run, or New run, which replaces it once the new run has been saved. A resumed duel is dealt afresh. Leaving a Gauntlet goes to the main menu."),
	]}


## Magic Battle's `Test hands` (2026-10-19): the bench for trying a combo.
static func _page_test_hands() -> Dictionary:
	# The Pause window's key as bound NOW (the bug campaign of 2026-10-12).
	var key := Controls.key_text("duel_pause")
	var pause := "the Pause window" if key == Controls.UNBOUND \
		else "the Pause window (%s)" % key
	return {"title": "Test hands — try a combo at once", "blocks": [
		_text("Test hands starts a duel from a position you build, straight into the turn you choose: no coin toss, no opening hand, no mulligan. Use it to try a combo, a trick or a hard board without playing up to it."),
		_heading("Opening it"),
		_text("In Magic Battle, choose who plays (Duel the AI, Hotseat or AI Demo), the two decks, the names and the AI difficulty as for any duel, then press Test hands: the last row of the settings, under Ante and the match settings (scroll down to it). A deck Go! would refuse is refused here too."),
		_heading("Building the position"),
		_text("Each seat has four places, each with + Add, Clear and a × on every card. Hand: the cards you choose, plus Random cards in hand dealt from the rest of the deck. On the table: permanents already in play (never an instant or a sorcery), each Tapped or not, and a creature Sick (it came in this turn) or not; not sick by default, so it can attack and tap at once. Graveyard: the last card added is on top, which is the card Corpse Dance returns. Top of the library: the first card is the next draw. Set each life total too."),
		_cards([["Llanowar Elves", "On the table, ready", "A creature you put on the table can tap for mana or attack at once. Tick Sick if it should have come in this turn."],
			["Grizzly Bears", "Top of the graveyard", "The last card you add to a graveyard is its top card: the creature Corpse Dance returns."]]),
		_text("+ Add opens a list of the seat's deck with the copies left; type part of a name to narrow it, and Enter or a double click adds the card. Tick Any card in the pool to choose from every card your enabled packs hold: a card the deck has no copy of left is added to it for the test and marked (not in deck). The rest of the library is the rest of the deck, shuffled."),
		_text("Cards on the table are already there when the test begins: nothing enters, so no enters-the-battlefield ability triggers and no entry cost or choice is made. A card that enters with counters has them. Cast a Clone or an Aura from the hand rather than putting it on the table."),
		_heading("The turn"),
		_text("Choose whose turn it is and the step it begins in: the upkeep, the draw step, the first main phase (the default), the beginning of combat, the second main phase or the end step. Nothing before that step happens: tapped permanents stay tapped. Show both hands lays both hands open on the table."),
		_heading("Go test! and after"),
		_text("Go test! starts the duel. A test is one duel, never for ante, and nothing about it is recorded: no match, no duel log file. Restart test, on the table under the large card and in %s, starts the same test again with the same shuffle; in the Pause window, Quit and edit goes back to the bench. When a test ends, its window offers Restart test, and OK goes back to the bench. Each Go test! deals a fresh shuffle." % pause),
		_text("The bench opens on your last test. Type a name and press Save to keep a test; choose a saved one and press Load or Delete. Test hands is for this computer only: it is not offered at a SGManalink table."),
		# THE TRY OUT MENU (the follow-up round of 2026-12-15: DuelTryMenu,
		# MtgGame.try_out_*): a running test changed by hand.
		_heading("Changing a running test"),
		_text("While a test runs, right-click a territory and point at Try out, the last line of the menu, to change it: put a card into play or into the hand, draw a card, set life, add mana, untap everything, show the opponent's hand, or end the duel with Win, Lose or Tie (draw). Each acts on the side whose territory you clicked; Show opponent's hand, Win, Lose and Tie (draw) are yours whichever you clicked. A card put into play arrives as a card does; an Aura, or a card that chooses as it enters, is greyed: put it into the hand and cast it."),
	]}


## THE ADVENTURE (2026-10-22; a page per system since 0.50.60): the Embark
## screen (`game/adventure/embark_screen.gd`, [AdventureSetup] for every
## number on it), then the world, its keys and every system the hero meets,
## each on its own page in the order a new player meets them.
static func _adventure_pages() -> Array:
	return [_page_embark(), _page_adventure_world(), _page_adventure_map(), _page_adventure_deck(),
		_page_adventure_towns(), _page_adventure_magics(), _page_adventure_creatures(),
		_page_adventure_castles(), _page_adventure_saves()]


static func _page_embark() -> Dictionary:
	return {"title": "Shandalar — a new adventure", "blocks": [
		_text("Shandalar on the main menu opens Embark to the world of Shandalar, where your hero is made. Every choice is on the one screen, the campaign's modern settings behind one button. The pages after this one tell the world and each of its parts."),
		_heading("Your hero"),
		_text("The red arrows beside the face walk the faces: the fourteen heroes of the 1997 game first, then every other face the game has. A hero comes with their own name; type yours over it, up to 25 characters. On the map chooses the figure that walks the world map: Male, Female, or Other, one of the two drawn when the world is made. Until you choose, a 1997 hero walks as themselves. Under it, Hair, Skin, Body, Arms, Pants and Boots each open their colors for the figure, and 1997 puts it back in the old game's own; the figure walks under them as you choose."),
		_heading("Your magic"),
		_text("The color of your magic. You begin with an amulet of it and its world magic: Sword of Resistance for white, Leap of Fate for blue, Conjurer's Will for black, Staff of Thunder for red, Quickening for green. Your playmat is your half of the table in adventure duels: your color or any other, in any of its three styles, or Random for one of the three."),
		_heading("Difficulty"),
		_text("Apprentice is a training game, Magician an easy one, Sorcerer a normal one and Wizard a hard one. The easier the level, the more you start with: 250, 200, 150 or 100 gold, 50 food, four amulets down to one, and a first deck of 36, 40, 46 or 46 cards in one, two, three or all five colors."),
		_heading("Card packs"),
		# THE CARD PACKS IN AN ADVENTURE (0.60.14, the owner's pack rulings of
		# 2026-11-03): any of Packs 2–10, each with its own cards, as a share of
		# the random cards; strong cards special, ante cards off the shelves.
		_text("Card packs lists the numbered card packs you have installed (Options › Card Packs). Any of Packs 2 to 10 can join an adventure, one, several or all of them: tick a pack, and the cards it brought to the game join the shops, the traders, the lairs and the duels' rewards on Shandalar. Its reprints of another pack's cards come only when that pack joins too — except Fifth Edition's: it brings its Ice Age, Homelands and Fallen Empires cards as well, at their Fifth Edition rarity unless their own pack joins too. Your first deck and the creatures' decks stay base cards. Of the cards a shop, a duel's spoils or a lair draws at random, pack cards are a share: 20% for each pack, 60% at most shared among them (one pack 20%, two 40%, three or more 60%); the rest are base cards, and with no pack ticked they all are, as before. A trader's list, and a reward where you choose the card, is not shared out: it lists base and pack cards alike. Strong pack cards, such as Necropotence, Force of Will and the Tutors, are special, as the base game's strongest cards are: never sold in a shop, four amulets at a trader. Cards made for ante, such as Amulet of Quoz and Timmerian Fiends, are never on a shop's shelves. With Ice Age, its Snow-Covered basics are basic lands: a shop's land place may hold one, a trader gives four for one amulet, and a deck under 40 cards may win one in place of a basic land. Setting out with a pack enables it in Options › Card Packs, for duels and deck building too. All ticks every pack, None unticks them. An adventure begun with a pack is taken up again only with that pack installed (see Saved adventures)."),
		_text("Pack 1 (DotP Complete) is not on the list: it is for Magic Battle and the Deck Builder, and no adventure uses it. An adventure keeps the packs it set out with. Enabling another pack later, in Options or on the title screen, does not add it to an adventure under way, and disabling one does not take it out: the save enables it again as you resume."),
		_text("No card packs yet? Options › Get Card Packs... downloads the card pictures and builds the packs you tick, here in the game (not in the browser version). On a computer, Options can also build the classic 1997 skin from your own copy of the 1997 game: Build from a 1997 install..., under Skin."),
		_text("Expanded adventure plugins..., at the foot of the card packs, opens the adventure plugins in a window of their own; its tooltip says how many are ticked. A plugin ticks the card packs it needs, and unticking one of those packs unticks the plugins that need it, the line under the button saying which. See Adventure plugins."),
		_heading("Campaign Settings"),
		_text("Campaign Settings..., under your playmat, opens the campaign's modern settings in a window of their own, one row each with a line under it saying what the choice does; the line under the button names the main ones. A choice takes effect as you make it; Done (or Escape) closes the window, and As 1997 sets every row as the 1997 game played. Randomize leaves them as you set them, and the next adventure opens on them."),
		_text("Final battle: Reload allowed (the default): your adventure is saved at Arzakon's door as the final battle begins; lose it, and loading puts you back at his door, every battle lost written in your record. One life: lose the final battle, or leave or close the game during it, and the adventure is over for good; no save of it can fight the battle again. Under Ironman this row shows One life, greyed: Ironman holds it (see Ironman below). Randomize leaves your rules as you set them."),
		_text("Card rule: Adventure limit of cards (as intended in 1997): the shops and the creatures' rewards offer no card your deck already holds as many copies of as its size allows (one under 40 cards, two from 40, three from 60, one more with Tome of Enlightenment). No limit (as shipped in 1997): they offer any number of copies, as the 1997 game really played. Under both, your decks follow the 1997 deck builder's own limit, and a duel's random reward of a pack's card (one not among the base cards) is harder to come by: under the adventure limit its allowance is halved, rounded down, so a deck under 40 cards wins none without Tome of Enlightenment; under No limit it comes only to a deck of 40 cards or more, or with the Tome. The shops and the traders are not halved, and a creature's ante you win is yours either way. Classic MTG rules: a deck holds at most four copies of a card, basic lands aside, one of a restricted card (four with Tome of Enlightenment) and none of a banned one; a banned card won straight into your deck (a freed town's prize) waits in your bag instead; no shop, trader, reward or lair offers you a card you already own as many copies of as a deck may hold, a pack's card the same as a base card. Cards won as a creature's ante are never limited."),
		_text("Ban list, under the card rule, chooses the banned and restricted cards of the Classic MTG rules; under the other two card rules it is greyed and changes nothing. 1998 (the original game's): the Classic lists of January 1998, as The Duelist printed them: Channel, Divine Intervention and Mind Twist banned, Black Vise, Berserk and Regrowth among the restricted, while Mana Crypt, Mana Vault and Time Vault are not. Modern: today's Vintage lists for this game's cards: Mana Crypt, Mana Vault, Time Vault, Channel and Demonic Tutor among the restricted, the ante cards and seven cards with offensive art or text banned, Mind Twist and Black Vise free. 1998 + modern, the one set to begin with: never looser than either, a card banned by either list banned and one restricted by either restricted. The deck builder's extra cards, the shops, the traders, the rewards, the lairs and your first deck all follow the list you choose. Magic Battle's deck formats keep their own lists."),
		# THE TRADERS' ROW (EmbarkScreen.TRADER_BOX, AdventureSetup.all_trader_cards).
		_text("Traders: All cards offered by traders (off to begin with, and under As 1997): ticked, the town traders, the Nomad's Bazaar and the Diamond Mine may offer the 1997 special cards and the dungeon treasures they otherwise hold back. A town still trades its own kind of card, and the ban list and the copy limits still hold. The shops and the free rewards are unchanged."),
		_text("Card hold sets how many cards your magic bag holds. 1997 card hold limit: 500, as in 1997; with the bag full, a card you win or find is lost, the shops, traders and the wise man give you nothing more, and a dungeon's treasure asks you to leave one of your cards in its place. Unlimited card hold: any number, and nothing is ever lost or refused for a full bag. When you set out, the arrival says which you chose."),
		_text("Sieges sets how often the wizards besiege towns: As 1997 (each siege sooner than the last), Steady (the default: about one every two minutes of walking, never faster), Rare (about one every four minutes) or None (no town is ever besieged; the quest is still the five castles and Arzakon). Under Steady, Rare and None a town a siege took gives its mana link back when you free it."),
		_text("Creatures: Notice (the default) is the 1997 game's own design, which it never switched on: a creature wanders its own lands until you come within its range — a tile and a half for a wizard, up to four and a half for a troll or a wyrm, twice that for a few wide-ranging ones, for the creature nearest you (the others notice you at half that) — then hurries at you, and some are slowed on certain lands (a Merfolk Shaman in black swamps, a Sedge Beast in green forests). Hunt is the 1997 game as it played: every creature comes at you from wherever it is."),
		_text("Notice distance, beside Creatures while Notice is chosen: Modern (the default) is the reach above; 1997 reads each range as the 1997 game reckoned it, half as far — three quarters of a tile for a wizard, a step before it meets you, up to two and a quarter for a troll or a wyrm. As 1997 sets it to 1997 along with Hunt; an adventure from before this setting plays Modern."),
		_text("Starting life: Links only (the default) starts every adventure duel with a life for each mana link, as in 1997. Base 10 + links, the 1997 game's own design, starts every duel at 10, 2 more with Haggler's Coin, 3 with Ring of the Guardian and 5 with Fruit of Sustenance, then a life for each mana link: a new hero's duels start at 20."),
		_text("Life at 0: Negative life is survivable (off to begin with, ticked by As 1997) plays the 1997 rule in every duel of the adventure, whatever the Rules in Options say: a duelist at 0 life or less loses only when the phase ends, and lives on if they gain life back before then. It matters most in dungeons, where your life goes on from room to room: the life gained from the blow that ends a duel, such as Spirit Link's, is kept for the next room only with this rule. Unticked, the Rules in Options decide, as for every other duel; by default 0 life loses at once, before any such gain. Poison counters are not affected."),
		_text("Mulligan: Mulligan any hand (off to begin with and under As 1997) opens every duel of the adventure as a Magic Battle does: you and your opponent may each throw back any opening hand and draw again, one card fewer each time. Unticked, the 1997 rule: one free redraw of seven cards, for a hand with no land or nothing but land, or for any hand once your opponent throws back such a hand of its own."),
		# SEE A BORROWED DECK (issue #59, 2027-01-01; EmbarkScreen.BORROWED_BOX).
		_text("See a borrowed deck, beside it (ticked to begin with, unticked by As 1997): some creatures say \"Why don't you try this deck!\" and have you play a deck of theirs instead of your own. Ticked, you may look through it as through your own: Your deck in the opening window, or a right click on your library. Unticked, you play it unseen, as in 1997. Your own decks can always be looked through."),
		# FOOD ON OR OFF (the owner, 2026-12-24; EmbarkScreen.FOOD_BOX).
		_text("Food: Your hero needs food (ticked to begin with, and by As 1997) is the 1997 rule: your hero eats on the march, and with no food left walks slower. Untick it and your hero never eats: the food you set out with stays, and you never walk slower for want of it, not even with none at all. Towns still sell food, creatures and wise men still give it, and a place of an adventure plugin may still ask for some; you need none for the road. It is chosen as you set out, like every setting here; an adventure from before this setting needs food as it did."),
		_text("Ascetic hero, beside it (off to begin with): your hero eats half as much, so food lasts twice as long; Fruit of Sustenance still gives its food in the forests. It is greyed while your hero needs no food."),
		# RANDOM QUEST SPELL (the owner, 2026-12-04): the card quest's card
		# drawn at random instead of picked.
		_text("Quest spell: Random quest spell (off to begin with, ticked by As 1997) is for the quests that ask you to bring a card of a color and kind. Ticked, the keeper's town offers Give a random spell: one of your cards that fit is drawn at random, in a deck or not, each copy as likely as any other, and given at once; a short reel of the cards shows which (a click or a key skips it, and with Transitions off in Options there is none). As in 1997, you do not choose: the 1997 game took such a card itself as you arrived. Unticked, a list of your cards that fit opens, and you choose the one to give, or keep them all for now."),
		_heading("Ironman"),
		_text("The small button with the red figure, between Randomize and Adventure, plays the adventure Ironman. It is on by default at Wizard and off at the other levels: choosing a difficulty, or Randomize drawing one, sets it to that level's default, and a click on it after changes it. While it is on, the line under Campaign Settings begins with Ironman in red. An Ironman adventure keeps one save, written as you go, and no other: no named slots, no Quickslot, no Ctrl+L; Ctrl+S writes that one save. Leave a duel for the main menu, or close the game during one, and that duel is lost when you take the adventure up again; Quit to main menu in the duel's Pause window says so and asks first, and so does closing the game's window on a computer. A creature's riddle left unanswered counts as answered wrong. A duel already decided keeps its result, even if the game ends while its End of Duel window is up; and if the game ends while a win still asks you something — the cards or the dungeon clue, a card of your choice, a beaten wizard's three cards — you are asked again when you take the adventure up. If a duel's start cannot be saved (a full disk, say), the duel is not dealt: you are back at your choices, told the adventure could not be saved. If the newest save was damaged after it was written, as by a power cut, the adventure opens from the one before it. Lose the adventure (no card left to stake, a wizard's Spell of Dominion, or the final battle, which is One life) and its save is deleted, and your hero joins the Fallen in the Hall of Fame. You may still export it as a keepsake, but an older copy, or one of a fallen hero, does not open again."),
		_text("Ironman or One life? One life, the Final battle row of Campaign Settings, makes only the final battle final: lose it, or leave or close the game during it, and the adventure is over, its saves kept and marked failed; every other duel can still be left, and the save slots, the Quickslot and Ctrl+L work as usual. Ironman covers the whole adventure and holds One life within it: one save, no duel can be left to be fought again, and losing the adventure in any way deletes its saves and puts your hero among the Fallen. So choosing One life changes nothing while Ironman is on; turn Ironman off and the Final battle row gives back the rule you had chosen."),
		# HANDICAPS (the owner, 2026-12-06: "player side only! (This player
		# side should be explained)").
		_heading("Handicaps"),
		_text("Handicap..., beside Campaign Settings, opens the rules you may set on yourself for the adventure, to make it harder your own way; the line under the Campaign Settings' line says what you chose. They are player side only: they bind your deck, your own opening hand and your own trade at a Nomad's Bazaar, never the world. The wizards and the creatures keep their decks as they were built, and the shops, traders, lairs and rewards offer what they always do. You may still find, buy, win, trade and sell any card: a card your handicaps bar from your deck waits in your bag, and a trader shows it dimmed."),
		_text("The window has two columns. The cards kept out of your deck: No Power Nine (Black Lotus, the five Moxen, Ancestral Recall, Time Walk and Timetwister), No Hypnotic Specter, No Dark Ritual, No ante cards (Contract from Below, Darkpact, Jeweled Bird and every card that plays for ante), and Your list: Bar cards... opens every card of the base cards and your installed packs but the lands, a tick each; a ticked card is barred. Your deck and your duels: Deck colors — One color keeps your deck to that color's cards, gold cards with that color among theirs, artifacts and colorless cards, and the lands that make that color or no colored mana; Colorless only keeps it to colorless cards and artifacts, with any land. At most 60 cards. One copy of each card, basic lands aside. Rarity — Peasant: commons and uncommons only, Pauper: commons only (a card printed so in some set; basic lands always). No mulligans: you keep the hand you are dealt in every duel, whatever the Campaign Settings' mulligan. One card at a Nomad's Bazaar (one trade there, a card or four basic lands). A line under the columns counts the cards your handicaps leave for your deck, and says when they leave few: Colorless only, Pauper and One copy together leave a thin first deck, its lands many."),
		_text("Challenge code, at the foot of the window, holds your world seed, color, difficulty, Ironman and handicaps in one line of letters: Copy puts it on the clipboard to share; Paste puts a friend's code from the clipboard in the box, where it stays until you use it or change it; anything else on the clipboard is refused and the box keeps what it held, while a code pasted from a chat with long dashes or odd spaces reads as it should. Press Use (or Enter) to take it, and Adventure sets you out on the same world under the same rules; if you have barred cards of your own and the code bars others or none, Use asks first, as it would replace your list. Your hero, your Campaign Settings and your packs stay your own. A code copied wrong, or made by a newer version of the game, is refused and changes nothing."),
		_text("Your first deck is dealt within your handicaps: under one color it is that color's cards, artifacts and its basic lands, under Colorless only artifacts and basic lands. The deck builder will not take a card they bar, and if a deck on show breaks them (after Undo, say) it asks before you leave: Remove These Cards, which names the copies it takes out, or Edit Deck. A card won straight into your deck that they bar goes to your bag instead, said so, and a short deck is filled with the basic lands they allow. What the world itself puts into a duel for you — a creature's Try this deck, a card in play from a gift — is the world's, not your deck's. Only a card your handicaps allow can be staked in a duel, so with none left the next duel ends your quest, however many barred cards your bag holds: when they leave you three or fewer, the world and the deck builder say so, so you can buy cards they allow in a town. The handicaps are kept for the whole adventure. A hero who wins under them is acknowledged: the record after the win says which, and the Hall of Fame counts them in a column of their own (their names on its tooltip) and, among equal years, ranks the more handicaps first. None turns them all off; Randomize leaves them as you set them."),
		_heading("Randomize, Adventure and Leave"),
		_text("Randomize draws every choice on the screen at random: a face, a name made of a magical first name and surname, the figure on the map, the color, the playmat, the difficulty (with Ironman as that level's default) and a seed, and ticks each card pack on the list, or not, at random; the Campaign Settings and the handicaps stay as you set them. Change any of them before you set out. Every world is made at random from a seed, as in 1997, when the game seeded its dice from the clock: World seed comes filled in with the time each time the screen opens, hours, minutes and seconds (14:35:07 makes 143507). Keep it for a new world, or type a number or a word (capitals make no difference) to make the same world again. Adventure checks your hero, keeps every choice for your next visit, makes the world and sets you down in it; while the world is conjured, an hourglass runs in the bottom strip. Leave, or Escape, goes back to the main menu; your handicaps, and the Ironman you set, are kept for your next visit, as they are when you close the game there."),
	]}


## The world screen, its panel, its options and its keys ([WorldHud.KEYS],
## read as the page is made: a static reference would make every script that
## knows the Help — the duel screen, the Deck Lab's workers — compile the
## whole world screen, touch layer and all).
static func _page_adventure_world() -> Dictionary:
	var keys := []
	var hud: GDScript = load("res://game/adventure/world/world_hud.gd")
	for entry in hud.get_script_constant_map()["KEYS"]:
		keys.append("%s: %s" % [entry[0], entry[1]])
	return {"title": "The world, its panel and its keys", "blocks": [
		_heading("The world"),
		_text("The world of Shandalar fills the screen, drawn as the 1997 game drew it: its colors of land, the towns, villages and cities, the roads between them and the five wizards' castles. Only the land your hero has seen is shown; the rest stays dark, as in 1997. The view starts at twice the 1997 size. Look around with W A S D, by dragging, or by resting the mouse at the screen's edge (Edge scrolling in the options turns that off), zoom with the mouse wheel or + and -, and press Space to stop your hero's walk and bring the view back to them. When your hero sets out, by a click or the arrows, the view glides back to them. M or F2 opens the map, F3 the city list, F6 the wizards, L the saved adventures. Escape or Q asks Ready to Quit? — Yes. saves the adventure and leaves for the main menu, No. stays; Save and Load are there too (S, L), for the ten slots and the saved adventures. The world sounds as it did in 1997: your footsteps on the color of the land, its birds and beasts calling, and each town and castle with its own tune, louder as you come near, with the title's tune soft beneath. The wizards' creatures roam the land: see Creatures and their duels."),
		_heading("Walking"),
		_text("Click where your hero should go: the pointer is a small walking man, and over a place you can see and visit it is the place: a little house for a village, two houses for a town, a towered gate for a city, a castle for a wizard's castle, a broken tower for a beaten one, a wizard's dome over a town a wizard rules, a skull over a dungeon you have clues to, a cave over a lair; over a creature you can see it is a sword, and a click goes after it. Over the panel and the panes it is a gold arrow. The way there is found around the water, and your hero walks it at the 1997 pace: plain land at an even step, forest, swamp and mountains slower, a road quicker. The way is drawn on the land you have explored, an arrow on each tile still to walk and an X where it ends: orange where your food lasts, red where your hero will walk it hungry, and slower. Rest the pointer on a tile and its way shows faintly before you click; a click walks at once. A click during a walk goes on from where your hero stands, never back to the tile just left unless the new way begins there. A walk with the arrow keys draws no way. Every so often on the march a food is eaten; with none left the pace slows. An ascetic hero (Campaign Settings) eats half as much, and with Your hero needs food unticked there your hero never eats and every arrow is orange. The land your hero passes is seen and shown, and the view goes along with them. The arrow keys walk your hero too, as in 1997: hold one and your hero walks a tile at a time that way, with no way found, and two held at once walk the diagonal between them; Home, PgUp, PgDn and End walk the diagonals, and the keypad walks all eight ways. Let go and your hero stops on the next tile. An arrow gives up a walk you clicked, the sea stops you, and walking onto a town, a castle or a dungeon you know enters it."),
		_heading("With a controller"),
		_text("The D-pad walks your hero as the arrow keys do: hold a direction and your hero walks a tile at a time, two directions walk the diagonal, and letting go stops on the next tile. The left stick moves the pointer and A clicks, so point at a place and press A to walk there, the way found around the water; LB is the right click and the right stick the wheel, which zooms. %s opens the map, %s your hero's pane with the journal and the tasks, and %s the options (save, load, the main menu); %s stops the walk and brings the view back to your hero; B closes what is open, and with nothing open asks Ready to Quit? In a town, a menu or any other pane the D-pad jumps from button to button instead, and A presses the one under the pointer; %s puts the pointer on the pane's first choice and, pressed again, takes it — in the field for a save's name it takes the name as it stands. In a dungeon the D-pad steps your hero as the arrow keys do there. Options lists these buttons under Controls, World map, and changes them." % [
			Controls.pad_text("world_map"), Controls.pad_text("world_hero"), Controls.pad_text("world_menu"),
			Controls.pad_text("world_stop"), Controls.pad_text("world_confirm")]),
		_heading("Gold, food and the round buttons"),
		_text("What the 1997 game's frame held floats on one panel as wide as the screen: your gold, your food, your mana links (the ankh) and your deck (the book, cards in it of cards owned) with your five amulets by color; the twelve World Magics, lit when they are yours; then the spellbook for your deck (F1), the scroll for the map (M), the gate for the dungeon clues (F4), the faces for your hero's journal and stats (F5), the painted book for the options and ? for the keys (H). Your name and difficulty stand by the panel in your color of magic. Rest the pointer on an icon and its name and what it does float beside the panel. Escape closes what is open; with nothing open it asks Ready to Quit? before leaving."),
		_text("The options — the painted book, or a right click on the land, which opens them where you click — save the adventure into one of ten named slots (Ctrl+S saves to the Quickslot at once, Ctrl+L loads it again at once), open the city list or the wizards, load another over the world (L too; Back comes back to it), move the panel to the bottom of the screen or back to the top, switch the small map, the quest pane, the guide arrows, the path arrows (on to begin with) and the place names (the name by a place under the pointer) on or off, the creature names (off to begin with: a small name over each creature roaming near you, each in its turn, as the 1997 game meant to show them; the Necromancer, the Shapeshifter and the Summoner give false names), the large card on right-click (on to begin with) and the big buttons, set the pace (as in 1997, brisk or swift: the whole world keeps pace with your hero, so a day's march costs the same food), switch the transitions, the music and the sound, return to the main menu and exit the game; both save first."),
		_heading("Panes you can move"),
		_text("The small map, the quest pane, the clues, your hero's journal and the keys float in panes with round corners. Drag a pane anywhere on the screen; it stays where you leave it, next time too. With your hero's journal or the keys open, a click or a tap on the land beside them only closes them; the next one walks. The small map (N) shows the land round your hero: click on it to walk there. The quest pane shows what calls you, in the 1997 words: the quest, where to go and the days left (a day is sixteen steps of the quest clock), a town under siege, a bonus for your next duel, and how many cities each wizard has tapped (three taps cast the Spell of Dominion, five with Ring of the Guardian). Guide arrows at the screen's edge point to the quest's town and to a town under siege, a ring and its name on the place itself when it is in view. The clues (F4) list the castles and dungeons you have learned of: their treasure, their creatures, their rules and where they lie. The wise men, the ruined towers, the lairs and the creatures you defeat tell you the clues."),
		_heading("Touch, a touchpad and big buttons"),
		_text("A finger scrolls any list by sliding over it, and a flick lets it run on until you touch it. A thin scroll bar is yours when the finger lands beside it."),
		_text("On a touchscreen a tap walks your hero there, a finger dragged across the land looks around, a pinch zooms, and a finger held still on the land opens the options; on a laptop's touchpad a pinch zooms and two fingers slid together look around. Big buttons make the panel and its options large enough for a finger: the panel's row then scrolls with a swipe or with the red arrows at its two ends, and in a village, town or city, where the panel rests, the arrows still bring in the map's scroll and the faces. They come on by themselves where the game's touch controls are on, and Big buttons in the world's options switches them on or off. The journal scrolls with the wheel, a finger or its gold bar."),
		_heading("The keys"),
		_text("The keys of the world, as ? (H) lists them: " + "; ".join(keys) + "."),
	]}


static func _page_adventure_map() -> Dictionary:
	return {"title": "The map and the city list", "blocks": [
		_text("The map (M or F2) shows the land you have explored on the 1997 map's stone, with three maps: the Main Map names the towns, cities and castles — white where you have a mana link, yellow where you have none, red for a town under siege, a wizard's color for his towns; the Info Map shows each one's colors of land, the cards it trades and the World Magic it sells; the Plain Map shows the places alone. M, P and I switch them (M on the Main Map closes it), City Info (C) opens the city list, and Done (Space, Enter, D or Escape) closes it; while it is open only its own keys, Escape, Ctrl+S and Ctrl+L work. The city list (F3, or the options) lists every town and city you have visited: its colors of land, the cards it trades, its World Magic and an X where you have a mana link; and every wizard's castle you have stood before, with its wizard, beaten or not, and your attempts there. Scroll it with the arrows, the keys or the wheel. Your hero's journal can be walked on the map too: On the map, in the journal, shows each line where it was written; Previous and Next, the arrow keys or the wheel step through them."),
	]}


static func _page_adventure_deck() -> Dictionary:
	return {"title": "Your deck and your hero's record", "blocks": [
		_heading("Your deck"),
		_text("You set out with a first deck dealt as the 1997 game dealt it: your color's basic lands, enchantments, artifacts and creatures and one rare, and on the harder levels more colors: 36, 40, 46 or 46 cards from Apprentice to Wizard. The spellbook (F1) opens the deck builder over the world. The cards along the bottom are your own, the ones not yet in the deck on show: click one to put it in, and click a card in the deck to take it out; no deck holds more copies than you own. Deck1, Deck2 and Deck3 are your three decks (a card you own may be in more than one), and the one on show when you press Done is the deck you duel with. Under handicaps the builder will not take a card they bar (see Handicaps on the page Shandalar — a new adventure), and a Handicap button stands beside Cost: press it and every card they bar is drawn in black and white, in the deck and among your cards; it stays as you left it. The deck's name pane shows your gold; click the name to rename the deck, and it keeps the name. There are no outside cards here: no proxies, no sideboard. For more ideas than three decks, the builder's menu (Esc, or Deck) has Save as template, which keeps the list of the deck on show with your saved decks, under a name you give it, and Load template (Ctrl+O), which builds a saved deck, one of the game's own, a file you exported (From disk…) or a pasted list (Paste…) in the slot on show, from the cards you own: what your bag does not hold is named, no card is added to it, and Undo brings the old deck back. A template can be kept out in the wilds; loading one needs a town or Conjurer's Will. Extras shows your own cards by set: the 1997 cards and each pack's sets you hold cards from, each switched on or off, or one alone with its Only; it never adds a card. A deck may hold three copies of a card, four from 59 cards, basic lands aside; Tome of Enlightenment allows one more, and any number from 59 cards. Leaving the builder with too many copies asks first: remove the extras, or go on editing. As in 1997, out in the wilds the spellbook only shows your decks: change them in a town's Edit deck/Sell cards, or out here with Conjurer's Will (1). Where other decks keep a sideboard, the strip under the deck tells what the card under the mouse is worth: in a town what that place pays for one, out in the wilds the least and the most the places pay, the best price among the places you have been to, and how many you own, in this deck and, in a town, to sell. At the foot of that strip stand your cards against the magic bag's 500 (under the 1997 card hold; the count alone under an unlimited one) and the copy rule your decks answer to — or the Classic MTG rules with the ban list chosen in its Campaign Settings. When your handicaps leave you three or fewer cards to stake, the strip says so above that line for as long as it holds. In the same place it names the cards this deck has lost to an ante or a duel, \"Lost from this deck: Shapeshifter\", so you know what to put back; point at the line to read which creature took each, and on which day. A name goes when the deck holds as many copies again, and Forget beside the line takes them all away. A right-click on one of your cards opens its menu: Add 1, Add 4, Take 1 out and Take all out while the deck holds it, in a town Sell Card for the town's price, and View large; where the spellbook only shows your decks, View large alone. Move by color into deck and out of deck move every card of the colors you tick, their basic lands with them, as in 1997; Undo and Redo walk back and forth through your changes. Each slot's tooltip says which deck you duel with."),
		_heading("Your hero's stats"),
		_text("The faces (F5) open your hero's stats in a pane you can move, with four tabs: the three of the 1997 stats screen, and Tasks. Hero shows your face, name and difficulty, what you carry, your World Magics, the wizards' castles you have conquered, the cities saved and recovered, your quest record, your duels won and lost and your days on the road; your attempts at each castle, a beaten wizard's room (click the castle), the dungeon treasures you have found, the years Arzakon would be banished so far and the Final Battles lost. Your record against the creatures of Shandalar shows each creature you have met with its 1997 picture and your wins and losses against it; the All creatures switch on the page shows the whole list, the ones you have never fought as blank cells. Journal lists what has happened, newest first; the line of a duel you lost names the cards it cost you. Tasks (T) lists what calls you — quests, sieges, the wizards, the dungeons you know, Arzakon's portal — newest first, and the clues you have learned. Click tasks to add or remove their guide arrows: you can follow several at once. Automatic guidance, with no task chosen, points to what calls you first. Arzakon's portal has its own violet arrow, drawn over the others whenever it calls you; the Portal arrow switch hides it."),
		_heading("The wizards"),
		_text("Wizards (F6, or the options' Wizards) is the 1997 wizards' window: the hall of the five wizards, each wizard's staff draining as you beat that wizard's creatures, the gems lit for the towns the wizard rules, and the skulls of your wins; under them each wizard's life in the stronghold, the mana domes toward the Spell of Dominion and your wins against them, or Beaten. The pictures come from your copy of the 1997 game: build your skin again to bring them in; without them the window is its table. While the hero's pane is open, W turns it to the wizards, J to the journal, T to the tasks, and D closes it."),
	]}


static func _page_adventure_towns() -> Dictionary:
	return {"title": "Towns, quests and trade", "blocks": [
		_heading("Visiting a place"),
		_text("Walk to a village, town or city, a wizard's castle, a lair or a dungeon you have clues to, and the place opens in a pane in the middle of the screen with the 1997 game's own picture of it, its name and its words. A village, town or city offers the 1997 choices: Buy Cards (Buy Cards/Card Hints when the seller has a hint), Edit deck/Sell cards (your deck builder, with Sell), Speak to Wise Man — or Begin a Quest when the town has one for you, or, in a town or city, the town's trade when it is offered — Buy 10 food (15 gold in a village, 20 in a town, 25 in a city) and Leave the village (the town, the city). As you leave a town or city, the nearest World Magic you do not own is offered: where it is sold, or, in its own town, for its price. A wizard's castle asks whether you dare to enter, and a dungeon you know offers Enter the dungeon (see Castles and dungeons). Passing through a place on the way somewhere else does not stop you; click the place you stand on to visit it again. Escape leaves. While a place is open the panel still shows your gold, food and amulets, but its buttons wait until you leave — in a village, town or city the map's scroll, M or F2 opens the map, the faces or F5 your hero's stats over the town, and closing them brings you back to it, as in 1997, while Ctrl+S saves to the Quickslot and Ctrl+L loads it, and Save, in the corner of the place's pane, opens the ten named slots; Done in Edit deck/Sell cards brings you back to the town. A town a wizard rules offers only its creature's duel (see Sieges and ruled towns). The pictures come from your copy of the 1997 game: build your skin again to bring them in."),
		_text("A place comes in as in 1997: a town's picture zooms in, a castle's and a lair's come tile by tile, a creature's face tiles in. Any click or key skips it, and Transitions, in Options or in the world's options, switches it off. A question's choices answer to their first letter: the letter lights the choice that begins with it, and Enter or Space takes it."),
		# THE CHOICES UNDER THEIR 1997 PICTURES (TownMedallion, 2026-12-04):
		# a town's as 1997 drew them, the other places' with the Icons.spr
		# scenes 1997 never showed; plain buttons without the skin's sheets.
		_text("A village's, town's or city's choices stand under their 1997 pictures: the tent for Buy Cards, the arch of light for Edit deck/Sell cards, the door for the wise man, a quest or a trade, the stall for food and the forest path for Leave. The other places wear pictures the 1997 game drew but never showed: a castle's doorway in its own color, the cave mouth into a dungeon, the iron gate for a duel, the open land to leave, and others over most choices of the lairs, the wise man, a creature you meet on the road and the rooms of a dungeon; a plain Continue has none. The ring lights while the pointer or the keys are on a choice and the picture sinks as you press it; a choice you cannot take, such as food you cannot pay for, wears a grey ring. A click on the picture takes the choice, as its button does. A pane too small for the pictures on your screen keeps its plain buttons. The pictures come from your copy of the 1997 game: a skin built before they were added shows plain buttons, so build your skin again to bring them in."),
		_heading("Quests and the wise man"),
		_text("A village's wise man may give you a quest: Begin a Quest. Take a letter to the keeper of a town or city some way off — for a mana link, or for an amulet — or bring a card of a color and kind (a land, a creature, an enchantment, a sorcery) for a mana link and an amulet: at that town you choose which of your cards to give, or under Random quest spell one is drawn at random (see Campaign Settings). A letter gives you four days, a card five; the quest pane says where to go and how long is left, with the 1997 clock, and the map and the guide arrows show the way. Arrive in time and the reward is yours at once; run out of time and that town's wise man turns you away (you can still buy, sell and trade cards there, and every other town still gives you quests). A town or a city forgives you when you free it from a siege or from a wizard; a village never does. A day is about half a minute of walking, sixteen tiles of plain land: more on a road, fewer over slow land or hungry; standing still, in a town or in a duel no time passes. The quest pane says how far the place is as the crow flies, such as 3 days left (about 1 day's walk west), and you are told when it is time to head there and when the last day begins. Towns and cities, and some villages, ask you to defeat a creature: it roams near you on the lands of its color. Defeat it and return to the one who sent you within three days of taking the quest (a beaten creature not reported in time fails the quest too), for amulets in a village or a card of your choice from the town's wares in a town or city. Each mana link is a life in your duels: you begin with ten (and under Base 10 + links your duels start 10 higher). Speak to Wise Man and he tells a tale of long ago, news of the wizards and the World Magics, reminds you of your quest, or gives a gift — by where his town stands, one of six: a tale, a clue to a castle or dungeon, two extra lives in your next duel (food when a gift already waits), a look at the deck of a creature of the town's color, a companion card in play in your next duel, or a copy of any card you own for three amulets. The tales and the news come from your copy of the 1997 game."),
		_heading("World Magics for sale"),
		_text("Each World Magic is sold in one town or city. As you leave a town or city, the nearest one you do not own is offered: elsewhere, the way to its town; in its own town, for its price — Amulet of Swampwalk 100 gold, Dwarven Pick 150, Quickening 200, Fruit of Sustenance 250, Staff of Thunder and Sword of Resistance 300, Conjurer's Will 350, Sleight of Hand and Leap of Fate 400, Haggler's Coin 500, Ring of the Guardian 600 and Tome of Enlightenment 750. Pay the gold and it is yours."),
		_heading("The card shop"),
		_text("Buy Cards opens the town's shop, as the 1997 game kept it: a village sells four cards, a town five, a city six, one more with Haggler's Coin. They are drawn on your first visit and stay; a card you buy leaves its place empty until, some days on, a new one comes — not while you step straight back into the town you just left. One place holds a basic land; a shop may sell Mishra's Factory or Strip Mine too, as the 1997 shops did. A shop sells the colors of the land the town stands on — a black, green or white town its own color, a blue town black and white too, a red town green and black too — and colorless cards; its places take turns at common, uncommon and rare, and never more copies than your deck in use may hold. Rest the pointer on a card to see it large, with how many you own and how many of them are in your deck under it; click it and Buy. Prices are the 1997 game's: a village asks three times a card's worth, a town four, a city five, more for a card of another color. In the town's Edit deck/Sell cards, Sell sells one copy of the card you rest the pointer on, or stop on with the arrow keys, and names it on the button with its price (Sell Aladdin for 120) — never one the deck on the surface holds — for what the town pays: on its own color the price it would ask. A right-click on one of your cards sells it from its menu too, Sell Card for the price, and asks how many to sell when you have more than one to spare. Right-click a card — in a shop, the card trader or a lair (on a touch screen, press and hold it) — to read it full screen, as in a duel; click or Escape closes it, and the options switch it off (Large card on right-click). Sometimes the card seller has a hint: a card on offer that works with one you own, and what the two do together, shown under the cards (✦ marks its price). The hints come from your copy of the 1997 game."),
		_heading("Trading for cards"),
		_text("Every town and city trades one kind of card — a color's, or a type's, such as any creatures — for amulets. On each visit it wants amulets of one color of its land; while you hold one, \"Trade red amulet for Any creatures\" stands where the wise man is. The trader lists every card of that kind with how many you own (dimmed when your deck in use can take no more); the color and type chips and a name narrow the list, and the card under the pointer shows large. The trader's window is as large as your screen has room for, its letters and buttons with it. The cards are listed by name; Sort, beside the name, lists them by mana value, color, type, power, toughness, set or rarity instead (click for the next order, right-click for the one before), and every trader keeps that order until you quit. Your five amulets stand under the title with their counts, the colors this trader does not take dimmed, and Affordable, beside the sort, lists only the cards your amulets pay for now (the Diamond Mine has it too; the Nomad's Bazaar, which asks gold and names its price card by card, does not). A card costs its rarity in amulets — one for a common (two for the few commons the 1997 game favored), two for an uncommon, three for a rare, four for a special card — and basic lands come four for one amulet. Trade as often as you like, then Done: the town will not trade again for some days. Where you pick one card from a long list, such as the duplicate a beaten creature leaves you or the wise man's copy, the same chips, name box and Sort are there; when the cards are your own, In a deck lists only the ones your decks hold, and Deck1, Deck2 and Deck3 those of one deck."),
	]}


static func _page_adventure_magics() -> Dictionary:
	return {"title": "Casting the World Magics", "blocks": [
		_text("Five World Magics are cast on the map, each risking an amulet of its color: click its icon, or press its number on the top row, 1 to 5 (the keypad's digits walk), shown on the icon while it can be cast. Conjurer's Will (1, black) lets you change your deck out in the wilds; Leap of Fate (2, blue) sets you down at once somewhere else in Shandalar, wherever the dice say; Quickening (3, green) gives a short burst of speed, its icon lit while it lasts; Staff of Thunder (4, red) strikes the nearest roaming creature from the land; Sword of Resistance (5, white) takes you to a town under siege. As in 1997, the amulet is risked, not always spent: an Apprentice loses it one time in four, a Magician one in three, a Sorcerer one in two, a Wizard every time. A World Magic with nothing to work on says so and risks nothing. With no amulet of its color left, its icon is pressed and it cannot be cast."),
	]}


static func _page_adventure_creatures() -> Dictionary:
	return {"title": "Lairs, creatures and sieges", "blocks": [
		_heading("Lairs"),
		_text("Lairs lie hidden about the land and show only when you come beside one: a graveyard, a sunken ship, a glade, a volcano or ruins, by the color of the land. Walk onto it and it opens. Two times in three it holds a card — the land of its color or a card of its color — and otherwise one of fourteen places: the Ruined Tower tells a clue to a castle or dungeon, Loremaster's Tower and the Pyramids of Aska-tet ask a riddle on a card for a rare, the Thieves Hideout and the Lost City of El'Akram bring gold or amulets (later in your journey thieves may take half instead), the Gemcutter's Guild sells amulets for 200 gold, the Nomad's Bazaar trades any card for gold and the Diamond Mine any card for amulets, and the Oasis of Muldoon takes one of your cards for five extra life in your next duel. The Guardian's Ghost shows you, for an amulet, the deck of any creature of the lair's color. In the Abandoned Shrine, the Dragon's Lair, the Hall of the Sultan and the Spectral Arena a creature guards a hoard of rare cards: leave quietly, or duel it. You stake nothing; a win takes the hoard. In the Hall of the Sultan, King Suleiman starts your next duel in play on your side. Sometimes a rare waits as well, given as you leave. A lair is spent the moment you enter it and the game is saved then and as you leave, so quitting in the middle of a lair loses the card still waiting there; the nearby town's tune falls silent inside."),
		_heading("Creatures and their duels"),
		_text("The five wizards' creatures roam the land around you, each on lands of its own colors. Under Notice, the Campaign Settings' default, a creature wanders until you come near, then hurries at you, and some are slowed on certain lands; under Hunt every one comes after you from wherever it is; a few are fast, and a kind you have beaten often flees from you. When one reaches you it stops you. You can go for one yourself: over a creature you can see the pointer is a sword, and a click sends your hero after it; walking straight into one meets it too. Both antes are shown, and you may duel it, pay it gold to let you pass, answer its riddle (on the easier levels, once you have beaten its kind a few times), or, with Sleight of Hand, change your ante card, free, once a meeting. A kind you have beaten five times offers tribute instead: a spell from its deck, where a World Magic is sold, or a secret of its wizard's castle; or gold, food or amulets. Some meetings bring a surprise: the creature summons a stronger one, has First Strike, starts with a card in play, makes you play another deck, or plays a copy of yours (Mind Control). Your life in the duel is your mana links plus any bonus waiting for the next duel (under Base 10 + links, 10 and the World Magics' bonuses more); the creature's grows with its strength and the difficulty. Win and you take every card in the creature's ante as it stands when the duel ends (its ante card and any card the duel put there: Contract from Below, Demonic Attorney, Rebirth), then cards worth the creature's strength, perhaps an amulet, and sometimes a reward; you may take a clue to a dungeon instead of those cards, and the ante is still yours. Lose and every card in your ante is gone; a card that left your ante (Jeweled Bird) stays yours, and the Bird goes in its place. A draw changes no stake: each takes back their own ante. A card that changes owner during a duel (Bronze Tablet, Tempest Efreet, Timmerian Fiends, Darkpact) does so for good, whatever the result: what you take joins your cards, what you give leaves your deck. The creatures learn: once a color of creature has seen your deck, it brings cards against your colors. If your deck holds nothing but basic lands, you have nothing to stake and your quest is over. The game is saved as you meet a creature, so if you quit during the duel you meet it again."),
		_heading("Sieges and ruled towns"),
		_text("As you travel, the wizards attack the towns and cities: a news flash tells you which wizard sends which creature against which town, and says so when you have a mana link there. Reach the creature and beat it to save the town; if you lose to it, or the siege runs its course, the town falls to the wizard, and its mana link, if you have one there, is lost: only a town you have a link with costs you a life in your duels. The ten links you begin with stand in towns and cities across the land, white on the map. Under the Steady, Rare and None paces a town taken while linked gets its link back when you free it, by beating its creature or its wizard; under As 1997 it stays lost. A ruled town offers only a duel with its wizard's creature, which starts with one of the wizard's creatures in play. Win and the town is free again, and every card in the creature's ante joins your cards, in no deck; a town you free, or save from a siege, also forgives a quest you failed there; lose and every card in your ante is gone. When one wizard rules three towns, five if you own Ring of the Guardian, that wizard casts the Spell of Dominion and your quest has failed. How often the sieges come is chosen in the Campaign Settings: under Steady you have about 45 seconds of walking to lift a siege, under Rare about a minute and a half; under As 1997 each siege comes sooner than the last; under None no wizard besieges a town or casts the Spell of Dominion."),
	]}


static func _page_adventure_castles() -> Dictionary:
	return {"title": "Castles and dungeons", "blocks": [
		_heading("The wizards' castles"),
		_text("Each of the five wizards keeps a castle on the land. Walk to one and the wizard asks whether you dare to enter: Yes, enter the castle. takes you inside, Well... No. leaves; your adventure is saved at the door. Inside you walk the castle's halls as the 1997 game drew them, seeing each corridor as you reach it; his creatures wait in its rooms, the wizard in the farthest. Each duel inside starts fresh, and before each you see the creature, what starts in play and the card you stake: there is no way back but the duel. Win and the room is yours; lose and you are thrown out of the castle, the card you staked lost; a draw changes nothing, and the creature waits. Beat the wizard to free the towns he holds and send his creatures away, then pick three cards of his color, listed by name; his castle stands in ruins, and on the Hero page a click on it shows his room. The city list (F3) shows the castles you have stood before, with their wizard, beaten or not."),
		_heading("The dungeons"),
		_text("Dungeons lie hidden about Shandalar. Once you hold a clue to one, from a wise man, a Ruined Tower or a creature you defeat, it shows on the land with the 1997 game's own picture, even where you have not explored yet, and as a dot on the small map; rest the pointer on it to read its name. Walk onto a dungeon you know: its door shows, at random, the cave's rock lit up or its stalagmites, and Enter the dungeon takes you in: a new maze each time, with creatures, dice, scrolls and treasure. A dungeon's rules may bar cards from your deck in its duels — the cards of a color (a dual land of that color too), artifacts, or instants — and your deck is then made up with allowed basic lands; the life you lose carries from room to room, and the life you gain with it (the gain of a duel's last blow, such as Spirit Link's, only under Negative life is survivable, in the Campaign Settings). A die gives you lives or a card in play for the next duel (lives add up, and a later card takes the place of an earlier one); a scroll asks a riddle, and a wrong answer wakes a creature; a dead end holds a treasure card, or gold and jewels. With a full bag (under the 1997 card hold limit) you may swap one of your cards for the treasure: the card you leave stays in that dungeon, to be found again on a later visit. Under the Classic MTG rules a dungeon never holds a treasure your ban list bans (Mind Twist under 1998 and 1998 + modern); it holds another of the 28 instead. A dungeon lasts while it holds a card."),
		_heading("Moving inside"),
		_text("Home, PgUp, PgDn, End, the arrows, W A S D or the keypad (7, 9, 3, 1) move you, and of two held directions the newer turns you after the step; click a room next to you, or along a corridor you can see. Rest the pointer on a creature for its name. The board's foot shows the life you start the next duel with and the rooms left. Escape, the Exit or Leave asks before you go: a dungeon with no card left is gone once you leave it."),
		_heading("The clues"),
		_text("The clues (F4) list every castle and dungeon you know something of, with the 1997 icons. Pick one for its page: what you know, its treasure cards, its creatures' faces once you know them, a castle's wizard; Show on map opens the map with the place ringed. Left and Right step from place to place; Escape goes back."),
		_heading("Arzakon"),
		_text("When the fifth wizard falls, Arzakon appears: face him at once, or return to Shandalar first — his portal then stands near the middle of the map, and the guide arrows, the quest pane and your journal point to it; walk onto it when you are ready. Before the Final Battle your deck builder opens, and your adventure is saved at Arzakon's door as the battle begins. Lose, draw or concede it and your quest fails: with Reload allowed, load the adventure to stand at his door again, and face him or return to Shandalar first; with One life it is over, and leaving the battle counts as a loss. Your battles banish him for years: the creatures you beat add years, each castle wizard 50 more, every siege and every town a wizard rules takes some away, and each life he loses in the Final Battle adds 10. Win, and the 1997 ending plays: the movie (when your copy of the game provides it), the people's thanks, the years he is banished, your record and the Hall of Fame. Then choose End, or Return to Shandalar to roam a land at peace — no sieges, its creatures hunting, wandering or standing still — where his portal stays as a stone monument."),
	]}


static func _page_adventure_saves() -> Dictionary:
	return {"title": "Saved adventures", "blocks": [
		_text("An adventure is saved the moment its world is made, under the hero's name — gold, food, amulets, World Magics, the clocks and the world as it stands — and again on its own (the autosave) as you leave a town or a lair, as you meet a creature and when the meeting is over, as a ruled town's duel begins, at a castle's or a dungeon's door and as you come out, at Arzakon's door, and as you quit. Save in the options offers ten slots for each adventure: click one, give it a name and press Enter or Save (Done saves a name you typed, then closes); a blank name becomes the day and the place. Ctrl+S saves at once to the adventure's own Quickslot and leaves the named saves as they are; Ctrl+L takes the Quickslot up again at once, on the road, on the map or in a town, and what was done since that save is gone. Save / Load on the main menu lists each adventure with its Quickslot, its autosave and its named slots, with the days on the road; the arrow keys walk the list as soon as it opens, and Resume, Enter or a double-click takes the save you choose back into its world, the newest autosave whose quest has not failed chosen to begin with. Delete, or the Delete key, asks first, then deletes the save you chose, or every save of its adventure; the Hall of Fame keeps its lines. An adventure begun with a card pack needs that pack: a pack that is not installed is named, and the save waits until you add it in Options › Card Packs; a pack switched off is enabled again, and the adventure says so as it comes back. An adventure plugin that has gone missing is no bar: the save opens, and its land waits (see Adventure plugins). A save is written whole or not at all: if it cannot be written the game says so and keeps your last good save, and Exit game asks before leaving without saving. Each save keeps its previous version beside it, taken up if the save itself is damaged, and the Hall of Fame keeps a copy of itself the same way; a save that cannot be read is counted on the list, never hiding the others. Times are shown on your own clock. The list marks an adventure won, with the years Arzakon is banished, and a quest that failed — under One life every save of it, from before the battle too; the Hall of Fame button there, and beside the save slots, shows the hundred best adventures won, best first: the most years, then the more handicaps, then the harder level, then the fewer days (the arrows, Page Up, Page Down, Home and End scroll a long list); its last column counts the handicaps each was won under. Once an Ironman hero has fallen, The Fallen, a button beside the Hall's Done, lists the Ironman adventures lost, newest first."),
		_text("Export, or Ctrl+E, saves the highlighted save's whole adventure — every save of it — as one file, wherever you choose: on a phone or a headset the system's file box opens, so the Downloads folder will do; in a browser it is downloaded. Import, or Ctrl+I, takes such a file from this device or another, checks all of it before anything is written, asks before it replaces an adventure that is here already (and says so when the saves here are newer), and highlights the adventure on the list. A file that is damaged, holds anything but one adventure's saves, or was saved by a newer version of the game is refused, and the line under the list says why. On Android the saves are in the game's folder on the shared storage, Android/data/com.b0realis.shandalar.android/files/adventures (on the Meta Quest Android/data/com.b0realis.shandalar/files/adventures), beside the card packs, where adb pull can copy them."),
		_text("A portable game keeps everything with it. On a computer, Options › Portable game shows where the game keeps your settings, decks and adventures, and Make this game portable... copies all of it — the Hall of Fame, the game records and the skins and card packs you added too — into a folder named portable inside the game folder, then starts the game again from there. From then on the whole game folder can be copied to a USB stick or another computer and played there as it is. Stop being portable... copies everything back to the computer and renames the folder portable-off; nothing is deleted. A folder named portable that you make yourself works the same way, starting empty: Copy this computer's games in... fills it. On Windows, Shandalar-portable.bat starts the game portable too."),
	]}


## ADVENTURE PLUGINS (2026-11-10; the owner: *"a small package players can
## download and plugin to the vanilla shandalar adventure game"*): what one
## is, where it goes, the Embark's window ([PluginsWindow]), a plugin gone
## missing, the learning demo that comes with the game and the authors'
## guide. After the adventure's own pages: a land beside the game's.
static func _page_adventure_plugins() -> Dictionary:
	return {"title": "Adventure plugins", "blocks": [
		_text("An adventure plugin adds a land to the Shandalar adventure: an island with its own places, quests, foes and rewards, reached by ship from the mainland's coast. A places plugin (a sites plugin) adds places instead, such as a hut or a guild's tower, that stand on the mainland and on the islands you sail to. Plugins are made by players, for players. A plugin is data only, its text, pictures, music and the files that describe its land: the game reads them and never runs anything from a plugin."),
		_heading("Where plugins go"),
		_text("Put a plugin's .zip, or its unpacked folder, in an expanded_adventure folder: the one in your game's data folder, which Options names on its Adventure plugins folder line (the expanded_adventure_folder key in settings.cfg moves it), or the expanded_adventure folder beside the game. Add plugin... in the plugins window puts it there for you, the way to do it on a phone or a headset. The game looks in both, in that order; when the same plugin is in both, the first copy found is used, and the plugins window says which."),
		_heading("Ticking a plugin"),
		_text("At the Embark, Expanded adventure plugins..., at the foot of the card packs, opens the plugins in a window of their own, one row each: a tick with its name, its version and authors, a line of what it is, a dimmer line about it, and each card pack it needs, ticked, not ticked or not installed. Tick a plugin and its land joins the adventure you set out on; the card packs it needs are ticked with it, and the window says so. Untick one of those packs on the Embark and the plugins that need it are unticked too, the line under the button saying which. A plugin that needs a card pack you have not installed cannot be ticked: add the pack in Options › Card Packs first. Add plugin... brings a plugin in: choose its .zip, or the adventure-plugins .zip of the game's download page, which holds all of the game's own, and each plugin is checked and copied into the plugins folder, a newer copy in place of the older one. Rescan looks in the folders again, for a plugin added or taken away while the game runs; Open folder opens the plugins folder; OK, Escape or a pad's B closes the window. A tick takes effect as you make it, and the ticks are kept for your next adventure."),
		_text("A plugin with a problem is listed greyed, with every problem it has, and cannot be ticked: one that holds anything but data (a script or a program), that is too large, whose files are damaged or changed, that names a card it may not, or that was made for a newer game is refused."),
		_heading("A plugin's land"),
		_text("With a plugin ticked, its ship waits on the mainland's coast, on the map and in your tasks: sail to the land, and its port's ship brings you home. A plugin's card packs work as in any adventure, bringing their cards to the shops, the traders and the rewards: a plugin never holds back a pack's cards, and the cards its own rewards give are the base game's and its packs'."),
		_heading("A plugin's places"),
		_text("A places plugin's places stand on the lands its own files name: on the mainland, near a road, and on each island you sail to, each on its own tile, the same for the same world. Walk onto one and its pane opens, with its words and its services. A service may cost gold, its price shown on its button; some can be bought only so many times, their prices rising, and are then gone. A place may also talk with you over several pages, throw dice with you, ask for a card, amulets or food as its price, give you a card, amulets or a gift for your next duel, duel you for a wager of gold, buy and sell cards, and add a row to your Tasks with an arrow on the map. It says why before it takes anything; a wagered duel left unfinished is lost with the wager paid. A place may also carry you to the nearest town or city, to where your journey on that land began, to another of its places or to its dungeon; teach you a World Magic; link the mana of a town; or raise the life your duels start at, by up to 10 in all. A place may tell you of a dungeon nobody else knows of: it rises on that land, marked on your map with everything about it known, its treasure the cards the plugin names, and from then on it is a dungeon like any other."),
		_heading("When a plugin is missing"),
		_text("An adventure begun with a plugin opens even when the plugin has been taken away or can no longer be read. Its land and your progress there are kept as they were: put the plugin back and it all goes on. Meanwhile its ship does not sail, and the adventure says why as it comes back; a hero on its island finds a ship home at its port and a way out at its castle. A missing places plugin's places are not shown until it is back; a dungeon one of them told you of stays where it is, with its treasure. A card pack the adventure began with is still needed (see Saved adventures)."),
		_heading("The plugins that come with the game"),
		_text("The Windows, Linux, macOS, Raspberry Pi, Steam Deck and ArkOS packages of the game come with seven plugins in the expanded_adventure folder beside the game; for Android and the Meta Quest they are one download beside the game, Shandalar-<version>-adventure-plugins.zip, which Add plugin... takes as it is. The Last Refuge (Fallen Empires prototype) is an island. Sail to an island of Sarpadian refugees, win five communities' pledges and challenge the Ebon Crown. It needs Pack 2 · Fallen Empires. It is a game-design and learning demo: original fiction, not official Magic canon and not new official content, made to show every part of a plugin in one finished, playable island. The lands to come are the players' to make."),
		_text("An Old Adventurer's Hut is a place in the mainland's woods: the old man inside, once a planeswalker of another world, tells you for 1000 gold where a dungeon lies that nobody else knows of, and once you have cleared it, where the next lies: five in all. The Conjuration Wizard Guild has a tower on the mainland and on every island: its conjurers copy a card you carry for 2000 gold, then 4000, 8000 and 12000, and after that never again. Neither needs a card pack. Each is a finished place, and a study for the places players wish for."),
		_text("Four small study places come with them, each a plugin of its own: in The Gambler's Den, Odo Three-Fingers throws bone dice for 50 gold a throw; The Riddle Stone asks one riddle and pays 100 gold for the right answer; The Wandering Collector pays 150 gold for each Ornithopter you hand over; in The Duelist's Ring, Marda Ironhand duels for a wager of 50 gold. None needs a card pack. Left unticked, they change nothing."),
		_heading("Making your own"),
		_text("The authors' guide comes in the expanded_adventure folder beside the game in the Windows, Linux, macOS, Raspberry Pi, Steam Deck and ArkOS packages: open GUIDE/index.html in any web browser; it needs no internet. It tells how a plugin is made, checked and packed, with every file of The Last Refuge explained, and how a places plugin is made, with a cheat sheet of every word a place can use. The Meta Quest, Android and browser packages carry no guide; the adventure-plugins .zip of the download page holds it, in its GUIDE folder."),
	]}


## PAST GAMES (the owner, 2026-12-17: "Yes do it"): the game records and
## their player — `game/records/past_games.gd` for the list and its
## buttons, `mpn_player.gd` for the playback row, its keys and the speeds,
## `docs/mpn-v0.1.md` for the player's guide these words agree with.
static func _page_past_games() -> Dictionary:
	# The duel log's key as bound NOW (MpnPlayer reads the same action).
	var log_key := Controls.key_text("duel_log")
	var log_words := "its Log button" if log_key == Controls.UNBOUND \
		else "its Log button or %s" % log_key
	var speeds := PackedStringArray()
	for value in MpnPlayer.SPEEDS:
		speeds.append(MpnPlayer.speed_text(value))
	return {"title": "Past Games — watching a duel again", "blocks": [
		_text("Every duel you play on this computer is recorded as it goes, and Past Games plays it back. Open it from Options › View past-played games, under Game records. A recording keeps what both players could see: hidden cards stay hidden, and nothing is played out again."),
		_heading("The list and the table"),
		_text("Your recordings are listed on the left, newest first. Choose one and the duel appears beside the list on the dueling table, with the real cards, each hand's window, the Situation Bar, and the large card showing the card that acted. Click a card to read its text in the large card. Info lists what the recording says about the duel, such as the players, when it was played and its rules."),
		_text("The list at the head of your recordings shows everyone's games or one player's (see Players and your record). Delete all works while it shows everyone's."),
		_heading("Playing it back"),
		_text("Play (Space) runs the duel and Pause stops it. < and > (Left and Right) go one step, < Turn and Turn > a whole turn, |< and >| (Home and End) to the first and the last step, and the bar under the table goes anywhere at once."),
		_text("While it plays you see what happened: a cast card flies to the Spell Chain, a land to its place, and a dying creature to its graveyard. The card that acted glows, damage floats over what it hit, and a life total that changed flashes. During an attack the Combat window shows the attackers and their blockers, with the Combat Bar in place of the Phase Bar; it only shows, and asks nothing."),
		_text("The speed box offers %s. The minus key (-) slows it down and the plus key (+) speeds it up, and the game remembers your speed. By event, on unless you turn it off, keeps a cast or combat damage on the table longer than a tap. The duel's log opens with %s." % [", ".join(speeds), log_words]),
		_text("Watch duel shows the same table full screen, with Info, Export and History. History or Escape goes back to Past Games at the same point."),
		_heading("The move list"),
		_text("Move list reads the duel as chess games are read: each turn under its player, one action a line under its step, and a table at the top of every mark it uses. When two cards of one name are in play, a line says which by the card's handle in square brackets. A death is marked on the line that names the card that died, first strike damage has a line of its own, and an attacker nobody blocked has its damage on its attack line. Copy puts the list on the clipboard, and Save text… writes it as a text file."),
		_heading("A whole match"),
		_text("The games of a match share one row, with the match's score, and each game is listed beneath it. Choose the match's row and the table shows its first game, with a numbered button for each game beside the word Game to jump between them. Watch match plays the games one after another, with a card between them saying who won each game. Export match… saves the whole match as one .zip file, and Open MPN… opens it again."),
		_heading("Saving, opening and deleting"),
		_text("Export… saves a copy of the chosen recording as an .mpn file, as Export MPN does on a duel's result window. Open MPN… opens an .mpn file or a match file kept anywhere. Delete removes the chosen recording and Delete all removes every one, each after asking."),
		_text("A record made by another program can hold things this game has no place for: a player's other counters and a card attached to a player are said when you rest the pointer on that player's life total, and a command-zone card is listed with the public cards when you click the library."),
		_text("Open MPN… checks a file from elsewhere against the MPN rules before anything shows: a file that does not follow them is refused, and the game names the line and the reason. A large file is checked in the background behind Checking the file…, which Cancel stops."),
		_text("A recording cut off when the game stopped while writing it says so when you choose it, and offers Repair. Repair asks first, keeps every whole line, marks where the recording was cut off and keeps the cut file beside it; it never makes up a result."),
		_text("The game keeps the newest 500 recordings, up to 64 MB: an older one is removed whole when a new recording starts. A match file and a recording you named yourself are never removed to make room."),
		_text("At a LAN table either player can export the same recording from the result window, before leaving the table. A Test hands duel is not recorded, and neither is a duel in which the Try out menu was used."),
	]}


static func _page_players() -> Dictionary:
	return {"title": "Players and your record", "blocks": [
		_heading("Players"),
		_text("Player profiles, the top row of Options, is off unless you switch it on. Off, the game is as it was before players: no Player button on the title screen and none beside the names in Magic Battle, nothing is counted and no ink is earned, and everyone plays as a guest. Nothing is deleted: switch it on again and every player is back with their record, inks and collection."),
		_text("Each person who plays on this computer can be a player with a record of their own. The Player button on the title screen, just above the set symbols, shows who is playing now and opens the Players window."),
		_text("Choose a row there to play as that player, or Play as Guest to play without being counted. Add player… asks for a name and an emblem: a mana symbol for its color and, if you like, one of 100 glyphs in that color (‹ and ›, or Left and Right). Rename… changes the chosen player's name or emblem. Delete… asks first, then removes the player with their record and their list of games. The recordings in Past Games are kept."),
		_text("When a player is added, the game looks for older recordings with a seat of that name and offers once to count them. A seat's own name, such as Player 1 or Guest, cannot be a player's name."),
		_heading("Playing as a player"),
		_text("In Magic Battle the button beside each name lists the players. Pick one and the seat plays as that player, counted in their record; their emblem shows on the button. Type any other name and the seat is a guest, not counted. The player playing now sits in Seat 1, unless Seat 2 already holds them. Two players can share a hotseat duel and it counts for both, but one player cannot sit in both seats."),
		_text("The Gauntlet plays as the player playing now, whom its options window names at the top. In Shandalar every duel counts for the player playing now. LAN duels are never counted, and a LAN table has no player button."),
		_heading("The player record"),
		_text("Player record… in the Players window opens a player's page. It shows wins, losses and draws with the share won, the current and longest streaks, and the last ten duels. Tables count by opponent (the computer by level, people, Shandalar's creatures), by way of playing, by rules and by deck, with the matches won and lost. A duel left before its end counts as left unfinished, never as a loss. LAN duels, Test hands duels, duels in which the Try out menu was used and AI Demo duels are never counted."),
		_text("The page lists the player's recorded games; a click opens one in Past Games, which then shows that player's games. Under the inks it says how much ink your duels have earned in all. Clear record asks first and starts the counts again from nothing; the list of games and the recordings are kept."),
		_heading("Arcane Ink"),
		_text("A player's duels earn Arcane Ink in the colors of their deck: 10 for a win, 4 for a loss or a draw that is played out, shared among the deck's colors. A duel a player concedes earns nothing for either side (when the computer concedes, your win stands), and the same deck against the same deck earns less each time, never under 1; a matchup left alone for a day earns more again. Magic Battle, its matches, the Gauntlet and hotseat earn; the adventure, LAN, Test hands and Try out do not. The End of Duel window says what was earned, and when your ink is enough for a card or a booster; until you spend it, a small ink bottle stands on the title screen's Player button."),
		_text("Choose a player and press Inkwells…: 15 ink of one color reveals a card of that color, a land, an artifact or a card of several colors; 60 in any mix opens a booster of 15 cards, the rare last. Every card of the installed sets can be found, rare ones less often. Click, tap or Space plays on; Escape or Show all shows everything at once. When all the cards are face up, click or tap one, or press Left or Right, to see it large; the arrows go on to the next, and a click or Space goes back. The − and + of a booster's ink keep going while you hold them down. Collection by set shows how many of each set's different cards you have. Each full day away gives 3 ink, up to three days, and three days bring a card. Ink never expires."),
		_text("Collection… opens the Deck Builder on the cards you have discovered: its list holds only the cards you own, and a deck takes no more copies than you have. Basic lands are free. Cards new since you last opened it come first and wear a red New seal, until you open it again. The collection you build with the ink you are awarded is a personal collection, and only that. You can play a game of your own with it, building your decks only from it for fun, but a duel never holds you to it: you can, and should, play any card and any deck you like. Think of your collection as a memory book of your duels. Decks you build from it are saved with all the others. Cards whose card pack is not installed stay in your collection by name; they come back when the pack does. A new player starts with a starter deck dealt as the adventure deals one."),
	]}


static func _page_ruleset() -> Dictionary:
	var blocks: Array = [
		_heading("Choose the rules before the duel"),
		_text("Options offers Modern rules, Modern rules with mana burn on (the default, which empties the pool at phase ends, as Magic did while mana burn was a rule), 1997 — Fifth Edition, or your own Custom combination of the switches below; a saved choice is remembered."),
		{"kind": ICONS, "entries": [_icon("Mana burn", "Lose 1 life per unspent mana when your pool empties. Turn this off for the modern no-burn rule.", {"src": SRC_MANA, "sym": "B"}, "{B}")]},
	]
	for fork in RulesOptions.FORKS:
		blocks.append(_heading(String(fork["label"])))
		blocks.append(_text("1997: " + String(fork["fifth"])))
		blocks.append(_text("Modern: " + String(fork["modern"])))
	# THE 1997 MANA SOURCES (GitHub issue #29): no switch of their own — they
	# follow the damage prevention step ([method RulesOptions.mana_sources_while_paying]).
	blocks.append(_heading("Mana sources while paying"))
	blocks.append(_text("1997: When a card asks you to pay while it resolves, such as Paralyze's {4} at your upkeep, a Dark Ritual in your hand counts. You are asked whenever your lands, your other mana sources and the Ritual together can pay, and the Ritual is cast as part of the payment, only if your lands alone cannot pay. This follows the Damage prevention step switch."))
	blocks.append(_text("Modern: Cast the Ritual while the card waits on the Spell Chain; its mana stays in your pool and pays when you are asked."))
	# THE LOOP LIMIT (2026-10-19, MtgGame.LOOP_LIMIT), under every rule set.
	blocks.append(_heading("Endless loops"))
	blocks.append(_text("A loop that would never end is stopped at %d steps. Once %d spells, abilities and triggered abilities have been played in one step, nothing more can be cast or activated and nothing more triggers until the next step; what is already on the Spell Chain resolves, and the duel goes on. The Situation Bar says who created the loop: You created an infinite loop — stopping at %d steps." % [MtgGame.LOOP_LIMIT, MtgGame.LOOP_LIMIT, MtgGame.LOOP_LIMIT]))
	return {"title": "Which rules this game plays by", "blocks": blocks}


static func _page_formats() -> Dictionary:
	var blocks: Array = [
		_text("Choose a format on the battle setup screen. All five formats are enforced: both the main deck and sideboard are checked before the duel starts."),
		_cards([["Plains", "Basic lands are exempt", "Basic lands do not count toward copy limits, including Highlander's one-copy limit."]]),
	]
	for format in DeckFormat.ORDER:
		blocks.append(_heading(format))
		blocks.append(_text(DeckFormat.SUMMARY[format]))
	return {"title": "Deck formats — the five", "blocks": blocks}


static func _page_format_lists() -> Dictionary:
	CardRegistry.ensure_loaded()
	var restricted := PackedStringArray()
	var banned := PackedStringArray()
	for name in DeckFormat.RESTRICTED:
		if CardRegistry.has_card(name) and not restricted.has(name):
			restricted.append(name)
	for name in DeckFormat.BANNED:
		if CardRegistry.has_card(name) and not banned.has(name):
			banned.append(name)
	restricted.sort()
	banned.sort()
	return {"title": "Deck formats — the lists", "blocks": [
		_cards([["Black Lotus", "Restricted in Type 1", "At most one copy across your main deck and sideboard. Type 1.5 excludes restricted cards entirely."]]),
		_heading("Restricted cards in the card pool"),
		_text(", ".join(restricted)),
		_heading("Banned cards in the card pool"),
		_text(", ".join(banned)),
		_heading("Limits count both piles"),
		_text("Four Lightning Bolts in the main deck plus one in the sideboard is five copies. Unrestricted has no copy or list limits. Highlander permits one of each non-basic card without applying these lists."),
		_heading("Finding them in the Deck Builder"),
		_text("The Deck Builder's rarity filter shows them: Restricted lists the restricted cards above, Banned the banned ones."),
	]}

static func _page_icons_mana() -> Dictionary:
	var entries: Array = [
		_icon("{W} — white mana", "One white mana, from a Plains or another "
			+ "white source. Only it can pay a {W} in a casting cost.",
			{"src": SRC_MANA, "sym": "W"}, "{W}"),
		_icon("{U} — blue mana", "One blue mana, from an Island. Blue's "
			+ "letter is U because B was already taken by black.",
			{"src": SRC_MANA, "sym": "U"}, "{U}"),
		_icon("{B} — black mana", "One black mana, from a Swamp.",
			{"src": SRC_MANA, "sym": "B"}, "{B}"),
		_icon("{R} — red mana", "One red mana, from a Mountain.",
			{"src": SRC_MANA, "sym": "R"}, "{R}"),
		_icon("{G} — green mana", "One green mana, from a Forest.",
			{"src": SRC_MANA, "sym": "G"}, "{G}"),
		_icon("{0} — free", "Costs no mana at all. You must still be "
			+ "allowed to cast or activate it.",
			{"src": SRC_MANA, "sym": "0"}, "{0}"),
		_icon("{1} to {10} — generic mana", "A plain number is GENERIC: pay "
			+ "it with any mana, of any color, or with colorless. So {3}{R} "
			+ "is one red mana plus three of anything.",
			{"src": SRC_MANA, "sym": "3"}, "{3}"),
		_icon("{X} — you choose", "You decide the number as you cast the "
			+ "spell and pay that much extra; the card's text then uses X. "
			+ "The game asks you for it, and the choice is final.",
			{"src": SRC_MANA, "sym": "X"}, "{X}"),
		_icon("{T} — tap this card", "A cost, not an effect: turn this card "
			+ "sideways to pay it. Whatever the card does is written after "
			+ "the symbol. A creature cannot pay {T} on the turn it "
			+ "arrived.", {"src": SRC_MANA, "sym": "T"}, "{T}"),
	]
	return {"title": "Icons — the mana symbols", "blocks": [
		_text("The original's mana sheet draws eighteen symbols: {X}, the "
			+ "numbers {0} through {10}, the five colors, and the tap "
			+ "symbol. You meet them on the enlarged card in the Showcase, "
			+ "and at a small card's bottom-left corner, where they show an "
			+ "ability you can pay to use."),
		{"kind": ICONS, "entries": entries},
		_text("Colorless mana has no symbol of its own — a card that makes "
			+ "it shows the amount as a plain number, the way the original "
			+ "wrote Sol Ring's 'Add {2}' and Apprentice Wizard's 'Add {3}'. "
			+ "It pays generic costs like any other mana, and nothing else. "
			+ "Your mana pool shows it in its own row, which the original's "
			+ "cue card names 'Your mana pool: amount of Colorless'."),
	]}


static func _page_icons_abilities() -> Dictionary:
	# Names are `@ABILITYWORDS` (UIStrings.txt) verbatim; the explanations
	# are condensed from `Duel.hlp`'s topic for each ability.
	var entries: Array = [
		_badge_icon(Mtg.Keyword.FLYING, "Flying — a wing",
			"Only creatures with flying or with Reach can block it. It can "
			+ "block anything, flying or not. You cannot switch flying off "
			+ "to invite a block."),
		_badge_icon(Mtg.Keyword.REACH, "Reach — a spider's web",
			"The 1997 game called this Web: a creature that does not fly "
			+ "itself but can block creatures that do."),
		_badge_icon(Mtg.Keyword.TRAMPLE, "Trample — a footprint",
			"When this attacker is blocked, give each blocker lethal damage "
			+ "and the excess spills over onto the defending player. It "
			+ "does nothing while the creature is blocking."),
		_badge_icon(Mtg.Keyword.FIRST_STRIKE, "First strike — a striking sword",
			"It deals its combat damage in a wave of its own, before "
			+ "creatures without first strike. Anything it kills never "
			+ "strikes back — but a survivor still hits it."),
		_icon("Regenerates — a green trident",
			"The creature can be saved from destruction, but not for "
			+ "free: pay the cost written on the card and it gets a "
			+ "shield. The next time it would be destroyed the shield is "
			+ "spent instead — the creature taps, its damage is wiped and "
			+ "it is removed from combat. Unlike the abilities above this "
			+ "one has an ACTIVATION COST, so the card wears its mana "
			+ "symbol too.",
			{"src": SRC_BADGE, "slot": MiniCard.REGENERATION_SLOT}, "R", 32.0),
		_badge_icon(Mtg.Keyword.BANDING, "Banding — a cross",
			"An old and unusual ability. Creatures with banding may attack "
			+ "together as one group, which must be blocked as one, and "
			+ "their controller divides the blockers' damage among them. "
			+ "A band may also carry one creature without banding. "
			+ "The band is formed while choosing attackers: when a creature "
			+ "that can band with an attacker already chosen is added, the "
			+ "Situation Bar asks \"Band with which attacker?\" — click that "
			+ "attacker, or click the creature again to attack alone. "
			+ "A blocker with banding lets its controller divide the "
			+ "attacker's damage among that attacker's blockers."),
		# Pack 9's shadow has no cell on the 1997 sheet; the small card
		# paints its own disc ([method MiniCard.shadow_badge]), and the
		# entry fetches it through that same accessor.
		_icon("Shadow — a pale crescent on a violet disc",
			"It can block or be blocked only by creatures with shadow. "
			+ "The Tempest block's keyword has no picture on the original "
			+ "sheet, so the game paints this one. A creature that can "
			+ "block creatures with shadow without having shadow, or one "
			+ "that must block, wears no badge: hold the pointer over it "
			+ "to read so.",
			{"src": SRC_SHADOW}, "S", 32.0),
	]
	return {"title": "Icons — abilities on a card in play", "blocks": [
		_quote("Many creatures have one of the following abilities. "
			+ "Abilities are the first thing listed in the text box of a "
			+ "summon (creature) card. Abilities have no activation cost; "
			+ "they're a built-in characteristic of the creature, and thus "
			+ "are always in effect.", "Duel.hlp, topic \"Abilities\""),
		_text("They are drawn as badges along a small card's bottom edge, "
			+ "left to right, and only for cards IN PLAY — the original "
			+ "badges the table, not your hand. The names below are the "
			+ "game's own ability words, with shadow added for the "
			+ "Tempest block."),
		{"kind": ICONS, "entries": entries},
		_text("Other keywords in this game's card pool carry no badge and "
			+ "are simply written on the card: vigilance (attacking does "
			+ "not tap it), haste (it can attack and pay {T} the turn it "
			+ "arrives — the original called that Quick Draw), defender "
			+ "(it cannot attack, which is what makes a Wall a Wall), fear "
			+ "and unblockable. The Showcase shows you the text."),
	]}


static func _page_icons_protection() -> Dictionary:
	var names := {
		Mtg.ManaColor.W: "white", Mtg.ManaColor.U: "blue",
		Mtg.ManaColor.B: "black", Mtg.ManaColor.R: "red",
		Mtg.ManaColor.G: "green",
	}
	var entries: Array = []
	for color in Mtg.WUBRG:
		var name_of: String = names[color]
		entries.append(_icon(
			"Protection from " + name_of,
			"A shield in " + name_of + ". It cannot be blocked by "
			+ name_of + " creatures; all damage dealt to it by a "
			+ name_of + " source is reduced to 0; and it cannot be the "
			+ "target of " + name_of + " spells or effects.",
			{"src": SRC_BADGE, "slot": MiniCard.PROTECTION_SLOT[color]},
			name_of.substr(0, 1).to_upper(), 32.0))
	entries.append(_icon("Protection from artifacts",
		"A BROWN shield — the sixth one on the 1997 sheet, and the only "
		+ "protection that is not from a color. Artifact creatures cannot "
		+ "block it, damage from an artifact source is prevented, and no "
		+ "artifact can target it. Artifact Ward is the card that grants "
		+ "it.",
		{"src": SRC_BADGE, "slot": MiniCard.ARTIFACT_PROTECTION_SLOT},
		"A", 32.0))
	return {"title": "Icons — protection", "blocks": [
		_text("A shield badge means PROTECTION from a color. Each of the "
			+ "five is drawn in its own color, and one creature can wear "
			+ "several at once. A sixth shield, in brown, means protection "
			+ "from ARTIFACTS."),
		{"kind": ICONS, "entries": entries},
		_heading("What protection does not do"),
		_quote("Protection is not immunity; the creature is still "
			+ "vulnerable to non-targeted, non-damage-dealing effects. For "
			+ "example, Wrath of God (a white spell that buries all "
			+ "creatures) will bury a creature with protection from white. "
			+ "Protection cannot prevent a creature from being sacrificed.",
			"manual p.179, Glossary"),
		_text("One more consequence worth knowing: giving a creature "
			+ "protection from a color destroys any enchantment of that "
			+ "color already on it, because the creature has stopped being "
			+ "a legal thing for that enchantment to be attached to."),
	]}


static func _page_icons_small_card() -> Dictionary:
	return {"title": "Icons — the small card", "blocks": [
		_text("Cards in play are drawn as SMALL CARDS — the original's own "
			+ "word for them. These are the marks you can meet on one. The "
			+ "quoted names are the game's own cue cards, from the table "
			+ "`@CUECARD_SMALLCARD`, which lists ten states a card on the "
			+ "table can be in. Rest the pointer on a card to read the ones "
			+ "it is wearing."),
		{"kind": ICONS, "entries": [
			_icon("Summoning sickness — a spiral",
				"Cue card: \"Summoning sickness\". Drawn over the art of a "
				+ "creature that has not been under your control since the "
				+ "start of your turn. It cannot attack and cannot pay a "
				+ "{T} cost. It CAN block, and it can use abilities that do "
				+ "not need {T}.",
				{"src": SRC_SPRITE, "key": "summon_sick"}, "spiral", 46.0),
			_icon("Damage marker — a dagger and a number",
				"Cue card: \"Damage: %d\". How much damage is marked on "
				+ "this creature. When it reaches the creature's toughness "
				+ "the creature is destroyed. It is wiped in the cleanup "
				+ "step, so a creature soaks up its toughness again every "
				+ "turn it survives.",
				{"src": SRC_SPRITE, "key": "damage_marker"}, "dagger", 44.0),
			_icon("Dying — silver cracks across the card",
				"Cue card: \"Dying\". The card is about to go to the "
				+ "graveyard — the one moment a regeneration effect can "
				+ "still answer for it. You see it on a creature holding "
				+ "lethal damage while the damage step is open, and again "
				+ "for a moment over the square a destroyed card is swept "
				+ "from. A creature that regenerates never wears it.",
				{"src": SRC_SPRITE, "key": "state_dying"}, "cracks", 46.0),
			_icon("A crosshair — the card is a target",
				"Cue card: \"Is a target\". Something on the spell chain "
				+ "is aimed at this card. While you are choosing targets "
				+ "yourself, the same crosshair marks a card you have "
				+ "already picked, whose cue card reads \"Is a target, "
				+ "can't target again\".",
				{"src": SRC_SPRITE, "key": "target_cursor"}, "target", 40.0),
			_icon("An orange circle-slash — you cannot aim at this",
				"Cue card: \"Can't target this\". Shown while you are "
				+ "choosing targets, on a card the spell or ability in "
				+ "hand refuses — the wrong color, the wrong type, "
				+ "protection, or a card that simply cannot be targeted at "
				+ "all.",
				{"src": SRC_SPRITE, "key": "state_cant_target"}, "no", 40.0),
			_icon("A blue arrow — the card will untap",
				"Cue card: \"This card will untap\". It is tapped and "
				+ "nothing is holding it down, so it comes back at its "
				+ "controller's next untap step. Its absence on a tapped "
				+ "card is the news: something — a Meekstone, a Paralyze — "
				+ "is keeping it that way.",
				{"src": SRC_SPRITE, "key": "state_will_untap"}, "untap", 34.0),
			_icon("'stolen' — the card is not controlled by its owner",
				"Cue card: \"Card is not controlled by owner\". Somebody "
				+ "has taken it — Control Magic, Steal Artifact — so it "
				+ "sits in a territory that is not its owner's. It is one "
				+ "of the two states on the original's list with no picture "
				+ "of its own, so it is lettered rather than drawn.",
				{"src": SRC_DRAWN}, MiniCard.NOT_OWNED_MARK),
			# PHASED (MiniCard.PHASED_MARK, Pack 8): the other lettered state.
			_icon("'Phased out' — the card a pale ghost",
				"Cue card: \"Phased\". The permanent has phased out, the "
				+ "Mirage block's phasing: until it phases in again it is "
				+ "treated as though it does not exist. The whole card fades "
				+ "to a pale ghost with Phased out lettered across its art, "
				+ "the other state with no picture of its own; rest the "
				+ "pointer on it to read when it comes back.",
				{"src": SRC_DRAWN}, MiniCard.PHASED_MARK),
			_icon("Activation cost — a mana symbol at the bottom-left",
				"This card has an ability you can pay to use, and this is "
				+ "the cost. The Showcase lists every ability in full; the "
				+ "badge is the reminder that there is one.",
				{"src": SRC_MANA, "sym": "2"}, "{2}"),
			_icon("Tapped — the card lies sideways",
				"It has been used this turn and carries a small (T). It "
				+ "untaps at the start of its controller's next turn. A "
				+ "tapped creature can neither attack nor block. Under the "
				+ "1997 rule Tapped artifacts stop working (Options, Rules), "
				+ "a tapped non-creature artifact's continuous effects stop "
				+ "as well. A face-down card that is tapped lies sideways "
				+ "and carries the (T) too. When a face-down card leaves "
				+ "play it is turned up for both players to see.",
				{"src": SRC_DRAWN}, MiniCard.TAPPED_MARK),
			_icon("An aura steps out from behind the card",
				"Every enchantment attached to a card is drawn as a WHOLE "
				+ "card behind it, stepped up and to the right so its "
				+ "title bar shows — the furthest one first, the card "
				+ "itself on top. Each one is separately hoverable and "
				+ "clickable, so you can read any of them in the Showcase.",
				{"src": SRC_DRAWN}, "aura"),
			_icon("A yellow card behind the card — an effect card",
				"With Show invisible effects on, each lasting effect a "
				+ "spell or ability left on a card stands behind it as a "
				+ "yellow card, titled by its kind, such as PowerUp Effect, "
				+ "and wearing the picture of the card it came from. Rest "
				+ "the pointer on it to read it on the large card. It is for "
				+ "information only. The button with this picture, under the "
				+ "large card, turns the effect cards on and off.",
				{"src": SRC_EFFECT_CARD}, "effect", 34.0),
			_icon("A yellow name",
				"The card's name is drawn YELLOW when you could cast or use "
				+ "it right now, and WHITE when you could not. It also "
				+ "turns yellow under the pointer.",
				{"src": SRC_DRAWN}, "Aa"),
			_icon("A tap arrow struck through in red — Don't auto tap",
				"You marked this card Don't auto tap this card: right-click "
				+ "a card on your table and choose it, and choose it again "
				+ "to clear the mark. Automatic mana payment leaves the card "
				+ "alone; you can still tap it yourself. The mark shows at "
				+ "the card's right edge while the button with this picture, "
				+ "under the large card, is pressed, and a marked land then "
				+ "stands on its own instead of in its pile.",
				{"src": SRC_NO_AUTO_TAP}, "no auto tap", 34.0),
		]},
	]}


## THE COUNTER STONES, the owner's ask of 2026-09-09: *"Can you show me
## what individual counter stones mean? Also document this in help with
## pictures!"* Every stone is fetched BY CARD NAME out of
## [constant CounterMarks.TILE_BY_CARD] and by kind out of
## [constant CounterMarks.TILE_BY_KIND] — the very tables the small card
## picks its stone from — so a row that drifts breaks this page and the
## duel screen together, and no index is typed here at all. The wording
## quoted for each stone is its `@CUECARD_COUNTERS_*` line, [1997].
##
## It is TWO PAGES of its own rather than a block on the small-card page:
## that page already carries eleven marks, and this material is sixteen
## rows. One page held them all at 2174 px against a 618 px viewport —
## three and a half screens, half again as tall as the longest page the
## reference had (the Deck Builder's filters, 1567). Split at the
## headings, both halves land where the rest of the book already is.
##
## THE FAMILIES — the five Mana Batteries and the five lucky charms —
## are ONE ENTRY EACH, a strip of five stones ([method _icon_family]),
## because five rows differing only in color teach nothing five times.
## A family entry lives in a BLOCK OF ITS OWN; see that method. The strip
## is ours, [QoL] 2026-09-09; so is the note that the ankh stones can
## never appear in play, our lucky charms banking no `life` counters.
static func _page_icons_counters() -> Dictionary:
	return {"title": "Icons — the counter stones", "blocks": [
		_text("Some cards keep a running number on themselves: the +1/+1 a "
			+ "Fungusaur grows when something hurts it, the charge a Mana "
			+ "Battery stores, the corpses a Scavenging Ghoul eats. Those "
			+ "numbers are COUNTERS, and a card in play wears one small "
			+ "oval STONE for each KIND of counter on it, in a row just "
			+ "under its title bar, with the count in white beside it."),
		_text("The stone says WHICH counter, the number says HOW MANY, and "
			+ "resting the pointer on the card spells both out in the "
			+ "game's own words — \"Carrion counters: 2\". A stone belongs "
			+ "to the CARD rather than to the counter, which is why a "
			+ "Sengir Vampire's +1/+1 and a Rock Hydra's are not the same "
			+ "picture: the original handed out twenty-four stones by "
			+ "name, and those twenty-four are all there are."),
		_text("The original put down one stone for every single counter and "
			+ "let them overlap when the row ran out of room. Our cards on "
			+ "the table are smaller, and a Rock Hydra's six heads would "
			+ "be six smudges, so we draw ONE stone per kind and let the "
			+ "number do the counting."),
		_heading("Counters that change a creature"),
		_text("A yin-yang is a counter that changes a creature's power and "
			+ "toughness. A card that grows its own wears one in its own "
			+ "color; a counter put on a creature by something ELSE wears "
			+ "the color of whatever put it there."),
		{"kind": ICONS, "entries": [
			_icon("A green yin-yang — +1/+1",
				"Cue card: \"+1/+1 counters: 1\". Each one makes the "
				+ "creature one bigger in both directions for as long as it "
				+ "stays there. Fungusaur takes one every time it is dealt "
				+ "damage and lives; Citanul Druid takes one whenever an "
				+ "opponent casts an artifact; Whirling Dervish takes one "
				+ "at the end of any turn in which it hurt an opponent.",
				{"src": SRC_COUNTER,
					"row": CounterMarks.TILE_BY_CARD["Fungusaur"]},
				"+1/+1", 44.0),
			_icon("A black yin-yang — +1/+1",
				"The same counter, on a black creature. Sengir Vampire "
				+ "takes one whenever a creature it damaged this turn "
				+ "dies; Khabál Ghoul takes one for every creature that "
				+ "died this turn, at the end of both players' turns.",
				{"src": SRC_COUNTER,
					"row": CounterMarks.TILE_BY_CARD["Sengir Vampire"]},
				"+1/+1", 44.0),
			_icon("An olive yin-yang — +1/+1",
				"The artifact one, a dull olive rather than the Fungusaur "
				+ "stone's vivid green. Triskelion enters play with three "
				+ "of them, and each one you take off is a point of damage "
				+ "it shoots at anything you choose.",
				{"src": SRC_COUNTER,
					"row": CounterMarks.TILE_BY_CARD["Triskelion"]},
				"+1/+1", 44.0),
			_icon("A red yin-yang — +1/+1, and -0/-1",
				"Rock Hydra's heads: it enters with X of them, and each 1 "
				+ "damage it would take pulls one off instead. It is also "
				+ "the stone EVERY OTHER +1/+1 wears here, because the "
				+ "engine does not remember which card put a counter down "
				+ "— Dwarven Weaponsmith's upkeep gift is this stone. So "
				+ "is the counter Orcish Catapult scatters, whose cue card "
				+ "reads \"Damage (-0/-1) counters\" and which takes a "
				+ "point of toughness rather than giving one.",
				{"src": SRC_COUNTER,
					"row": CounterMarks.TILE_BY_CARD["Rock Hydra"]},
				"+1/+1", 44.0),
			_icon("The Tetravus — drones",
				"Cue card: \"Drone (+1/+1) counters\", and the stone is a "
				+ "picture of the machine itself. Tetravus enters with "
				+ "three; at your upkeep you may turn any number of them "
				+ "into 1/1 flying Tetravite tokens, and turn the tokens "
				+ "back into counters the same way.",
				{"src": SRC_COUNTER,
					"row": CounterMarks.TILE_BY_CARD["Tetravus"]},
				"drone", 44.0),
			_icon("A gear — +1/+0",
				"Cue card: \"Clockwork (+1/+0) counters\". Clockwork Beast "
				+ "enters with seven and Clockwork Avian with four; each "
				+ "one is a point of power, and one comes off at the end "
				+ "of any combat the machine took part in. You can wind "
				+ "them back up during your upkeep. Time Vault does not "
				+ "use \"Turn counters\"; it untaps by skipping a turn.",
				{"src": SRC_COUNTER,
					"row": CounterMarks.TILE_BY_CARD["Clockwork Beast"]},
				"+1/+0", 44.0),
			_icon("A pale yin-yang — -0/-2",
				"Cue card: \"Shackle (-0/-2) counters\", and it is Spirit "
				+ "Shackle's. The creature it enchants takes one every "
				+ "time it becomes tapped, and each one is two toughness "
				+ "gone: a 2/2 with one of these counters has 0 toughness "
				+ "and dies.",
				{"src": SRC_COUNTER,
					"row": CounterMarks.TILE_BY_KIND["-0/-2"]},
				"-0/-2", 44.0),
			_icon("A blue yin-yang — -1/-1",
				"Cue card: \"Mutation (-1/-1) counters\", and it is "
				+ "Unstable Mutation's. The aura hands the creature +3/+3 "
				+ "at once, then puts one of these on it at the start of "
				+ "every one of its controller's upkeeps until the bargain "
				+ "comes due.",
				{"src": SRC_COUNTER,
					"row": CounterMarks.TILE_BY_KIND["-1/-1"]},
				"-1/-1", 44.0),
		]},
		_text("The rest of the stones — the ones a permanent keeps count "
			+ "with, and the two families of five — are on the next page."),
	]}


## The second half; see [method _page_icons_counters] for why there are
## two. The families' strips are built here, where they are shown.
static func _page_icons_counters_more() -> Dictionary:
	# The two families, in the strip's own order, taken by card name.
	var batteries: Array = []
	for card_name in ["Black Mana Battery", "Blue Mana Battery",
			"Green Mana Battery", "Red Mana Battery", "White Mana Battery"]:
		batteries.append({"src": SRC_COUNTER,
			"row": CounterMarks.TILE_BY_CARD[card_name]})
	var charms: Array = []
	for card_name in ["Throne of Bone", "Crystal Rod", "Wooden Sphere",
			"Iron Star", "Ivory Cup"]:
		charms.append({"src": SRC_COUNTER,
			"row": CounterMarks.TILE_BY_CARD[card_name]})
	return {"title": "Icons — the counter stones, continued", "blocks": [
		_heading("Counters a permanent keeps for itself"),
		_text("These are tallies rather than sizes: the card counts "
			+ "something up and then spends it, and the number beside the "
			+ "stone is the whole of the information."),
		{"kind": ICONS, "entries": [
			_icon("A scythe — doom",
				"Cue card: \"Doom counters: 1\". Armageddon Clock puts one "
				+ "on itself at each of your upkeeps, and at your draw "
				+ "step it deals that much damage to BOTH players. Any "
				+ "player may pay {4} during any upkeep to take one back "
				+ "off, which is the only brake there is.",
				{"src": SRC_COUNTER,
					"row": CounterMarks.TILE_BY_CARD["Armageddon Clock"]},
				"doom", 44.0),
			_icon("Grapes — vitality",
				"Cue card: \"Vitality counters: 1\". Living Artifact is an "
				+ "aura on an artifact: whenever YOU are dealt damage it "
				+ "takes that many counters, and at your upkeep you may "
				+ "spend one of them to gain a life back.",
				{"src": SRC_COUNTER,
					"row": CounterMarks.TILE_BY_CARD["Living Artifact"]},
				"vitality", 44.0),
			_icon("A bird — carrion",
				"Cue card: \"Carrion counters: 1\". Osai Vultures takes one "
				+ "at the end of any turn a creature died in, and two of "
				+ "them, removed, pump it +1/+1 until end of turn.",
				{"src": SRC_COUNTER,
					"row": CounterMarks.TILE_BY_CARD["Osai Vultures"]},
				"carrion", 44.0),
			_icon("A tombstone — corpse",
				"Cue card: \"Corpse counters: 1\". Scavenging Ghoul takes "
				+ "one at the end of every turn for each creature that "
				+ "died in it, and spends one to regenerate itself.",
				{"src": SRC_COUNTER,
					"row": CounterMarks.TILE_BY_CARD["Scavenging Ghoul"]},
				"corpse", 44.0),
			_icon("The same tombstone — husk",
				"Cue card: \"Husk counters: 1\". Necropolis of Azar takes "
				+ "one whenever a non-black creature reaches a graveyard, "
				+ "and {5} plus one of them makes a Spawn of Azar. Corpse "
				+ "and husk counters share a picture; the cue card tells "
				+ "you which counter you are reading.",
				{"src": SRC_COUNTER,
					"row": CounterMarks.TILE_BY_CARD["Necropolis of Azar"]},
				"husk", 44.0),
			_icon("A whirlwind — wind",
				"Cue card: \"Wind counters: 1\". Cyclone takes one at each "
				+ "of your upkeeps and then charges you {G} for every "
				+ "counter on it or it is sacrificed. Pay, and it deals "
				+ "that much damage to every creature and every player, "
				+ "yours and you included.",
				{"src": SRC_COUNTER,
					"row": CounterMarks.TILE_BY_CARD["Cyclone"]},
				"wind", 44.0),
		]},
		_heading("Two families of five"),
		_text("Two cycles of five cards share one counter between them, and "
			+ "the strip gives every member its own stone in its own "
			+ "color. The order below is the strip's: black, blue, green, "
			+ "red, white."),
		{"kind": ICONS, "entries": [
			_icon_family("Lightning bolts — charge",
				"Cue card: \"Charge counters: 1\". One bolt for each of "
				+ "the five batteries — Black Mana Battery, Blue Mana "
				+ "Battery, Green Mana Battery, Red Mana Battery, White "
				+ "Mana Battery — in that battery's own color. {2} and a "
				+ "tap stores a counter; tapping the "
				+ "battery and taking any number of them off pours that "
				+ "much mana of its own color into your pool at once, "
				+ "which is how a four-mana artifact pays for a spell it "
				+ "could never have paid for in one turn.",
				batteries, "charge", 44.0),
			_icon_family("Ankhs — life",
				"Cue card: \"Life counters: 1\". The five lucky charms — "
				+ "Throne of Bone, Crystal Rod, Wooden Sphere, Iron Star "
				+ "and Ivory Cup — one ankh each, in the color of the "
				+ "spells that charm watches for. These cards grant life "
				+ "immediately when their paid ability resolves; they do "
				+ "not store life counters, so these five icons do not "
				+ "appear on them during a duel.",
				charms, "life", 44.0),
		]},
		_heading("When a counter has no stone"),
		_text("Pupa, glyph, sleep, mire, hatchling and +0/+1 counters use "
			+ "a plain dark chip with their count inside it, and so do the "
			+ "Urza block's verse, page, petal, fuse, soot, arrow, growth "
			+ "and infection counters. Read the cue card for the counter's "
			+ "name and effect."),
		_text("The same dark chip stands in for every stone if you are "
			+ "playing without the 1997 graphics. The count is always "
			+ "there either way; it is only the picture that needs the "
			+ "original files."),
		_heading("One thing that is not a counter"),
		_text("While you are dividing combat damage, every creature you "
			+ "have put points on shows an ICE-BLUE dagger with a running "
			+ "number beside it. That is not a counter and it is not "
			+ "damage yet. It stays visible across assignment groups and "
			+ "clears when the entire damage wave is dealt. The Combat "
			+ "page says more about it."),
	]}


static func _page_icons_stripes() -> Dictionary:
	var stripe_names := {
		Mtg.ManaColor.W: "white", Mtg.ManaColor.U: "blue",
		Mtg.ManaColor.B: "black", Mtg.ManaColor.R: "red",
		Mtg.ManaColor.G: "green", Mtg.ManaColor.C: "colorless",
	}
	var stripes: Array = []
	for color in [Mtg.ManaColor.W, Mtg.ManaColor.U, Mtg.ManaColor.B,
			Mtg.ManaColor.R, Mtg.ManaColor.G, Mtg.ManaColor.C]:
		var name_of: String = stripe_names[color]
		stripes.append(_icon("Mana stripe — " + name_of,
			"A slash in this place on the title bar means the card can be "
			+ "tapped for " + name_of + " mana.",
			{"src": SRC_STRIPE, "color": color},
			name_of.substr(0, 1).to_upper(), 30.0))
	return {"title": "Icons — the mana stripes", "blocks": [
		_text("A diagonal slash across a card's title bar means the card "
			+ "produces mana of that color. It is the fastest way to read "
			+ "your own lands at a glance without enlarging any of them."),
		_text("Every color owns a FIXED PLACE along the bar, left to right "
			+ "in the order below, so a card that makes several colors "
			+ "shows several slashes at once, each in its own slot — Black "
			+ "Lotus wears all five."),
		{"kind": ICONS, "entries": stripes},
		_text("A card with no stripe at all produces no mana. That includes "
			+ "the handful of lands that do something else entirely, which "
			+ "is worth remembering when you count your mana."),
		_text("On the table, Gem Bazaar, Fellwar Stone, Reflecting Pool and "
			+ "the other cards that choose their color show the colors they "
			+ "would make right now; in a hand they show none. With "
			+ "Colorblind-safe mana colors on (Duel Screen Options), each "
			+ "color is a symbol at the bar's right end."),
	]}


static func _page_icons_phase_bar() -> Dictionary:
	var meaning: Array[String] = [
		"Everything of yours untaps, all at the same moment, and "
			+ "summoning sickness wears off. Neither player can act.",
		"Anything that happens 'during upkeep', including costs a card "
			+ "demands of you. The phase will not end until they are done.",
		"You draw your card for the turn. Both players may act before "
			+ "and after it.",
		"The first part of your main phase: play your land, cast what "
			+ "you like, and decide whether to attack.",
		"Combat. Clicking here runs the duel on to the start of combat; "
			+ "the Combat Bar replaces this bar once attackers are being "
			+ "declared, and stays until the attack is over.",
		"The rest of your main phase, after combat. If you have not "
			+ "played a land yet, you still can.",
		"If you hold more than seven cards you discard down to seven. "
			+ "Fast effects are allowed before the discard, not after.",
		"Damage is wiped and until-end-of-turn effects expire, together. "
			+ "The manual notes the curiosity that there is an icon here "
			+ "even though nobody can act during it (p.117).",
	]
	var entries: Array = []
	for slot in PhaseBar.SLOTS:
		entries.append(_icon(PhaseBar.CUE_YOURS[slot], meaning[slot],
			{"src": SRC_PHASE, "slot": slot}, str(slot + 1), 40.0))
	return {"title": "Icons — the Phase Bar", "blocks": [
		_quote("The Phase Bar, which runs from top to bottom of the screen "
			+ "just to the left of the territories, is the central control "
			+ "for the progress of the duel… First and foremost, the "
			+ "current phase is always highlighted. The top half of the bar "
			+ "represents the phases in your opponent's turn, while the "
			+ "lower half represents your turn.",
			"Duel.hlp, topic \"Phase Bar\""),
		_text("Sixteen icons in all, eight per player. The names below are "
			+ "the original's own cue cards — what pops up when you rest "
			+ "the pointer on an icon — for the lower, your-turn half."),
		{"kind": ICONS, "entries": entries},
	]}


static func _page_icons_phase_marks() -> Dictionary:
	return {"title": "The Phase Bar — running and stopping", "blocks": [
		_heading("The two marks on the bar"),
		{"kind": ICONS, "entries": [
			_icon("The lit icon — the current phase",
				"The phase you are in is drawn on a pale ground while the "
				+ "rest of the column stays dark. That highlight is the "
				+ "only thing marking the current phase.",
				{"src": SRC_PHASE, "slot": 3}, "▣", 40.0),
			_icon("A red dot — a Stop marker",
				"You have marked that phase to always stop. Right-click any "
				+ "icon and choose 'Mark this phase to always stop'; "
				+ "choosing it again takes the mark off. Stops are "
				+ "remembered between duels, and you can set them on either "
				+ "half of the bar — yours and your opponent's.",
				{"src": SRC_DRAWN}, "●"),
		]},
		_heading("Running to a phase"),
		_text("Left-clicking an icon RUNS to that phase: the duel skips "
			+ "forward without pausing on the way. It pauses anyway if "
			+ "something needs doing, if your opponent does something you "
			+ "could answer, or if it meets a Stop — and then your original "
			+ "destination is forgotten, because the situation has "
			+ "changed."),
		_text("Done" + _or_key("duel_done") + " passes on until a Stop, until something needs "
			+ "doing, until you have mana floating for an instant, or until "
			+ "your opponent casts a spell or uses an ability you could "
			+ "answer with the lands you have untapped, those marked Don't "
			+ "Auto Tap included: tap them by hand."),
		_heading("Why Stops exist"),
		_quote("Stop is another function of the Phase Bar. You can "
			+ "right-click on any phase and select Mark from the mini-menu "
			+ "to put a Stop marker on that phase. This is a lasting "
			+ "instruction that you do not want the duel to pass that phase "
			+ "until you have had a chance to do something.",
			"Duel.hlp, topic \"Stop\""),
		_quote("In Shandalar, there is no way to \"back up\" a phase. Thus, "
			+ "if a situation arises in which you would normally say to "
			+ "your opponent, \"Wait a minute. Before the end of that "
			+ "phase, I want to use a fast effect,\" you must prepare for "
			+ "that ahead of time. This is what Stops are designed for.",
			"Duel.hlp, topic \"Stop\""),
		_quote("Stops are especially necessary for those fast effects that "
			+ "must be used before combat begins. Once the Combat "
			+ "sub-phase begins, it is too late to use these effects. A "
			+ "Stop on your opponent's Main Pre-Combat sub-phase is always "
			+ "a good idea.", "Duel.hlp, topic \"Stop\""),
		_text("Use a pre-combat Stop if you want to tap or remove a creature "
			+ "before it can attack."),
	]}


static func _page_icons_combat_bar() -> Dictionary:
	# `Duel.hlp`, topic "Combat Bar", names the seven sub-phases; the
	# entry NAMES here are `@CUECARD_PHASEBAR`'s last seven strings.
	var meaning: Array[String] = [
		"Declare Attackers. Choose which of your creatures attack — "
			+ "click each one. Your opponent can do nothing while you "
			+ "choose, and neither can you.",
		"Fast Effects. The attack is declared and your creatures are "
			+ "officially attacking creatures, so spells can target them. "
			+ "This is the last chance to make an attacker unblockable.",
		"Declare Blockers. The defending player puts blockers in front "
			+ "of attackers. The attacking player can do nothing here.",
		"Fast Effects (2). Blocks are in and the blockers can be "
			+ "targeted. This is where a combat trick belongs — it is the "
			+ "last chance before damage.",
		"Damage Dealing, Part 1: First Strike Damage Dealing. Skipped "
			+ "entirely when nobody in the combat has first strike.",
		"Damage Dealing, Part 2: Normal Damage Dealing. Everything else "
			+ "deals its damage, all at exactly the same time.",
		"Damage Dealing, Part 3: End of Combat. Anything that happens "
			+ "'at end of combat' takes place, the survivors go home, and "
			+ "your Main Post-Combat sub-phase begins. Under modern rules "
			+ "each such effect waits on the Spell Chain first, and either "
			+ "player may answer it (End-of-turn effects happen at once, in "
			+ "the rules options).",
	]
	var entries: Array = []
	for slot in CombatBar.TOOLTIPS.size():
		entries.append(_icon(CombatBar.TOOLTIPS[slot], meaning[slot],
			{"src": SRC_COMBAT, "slot": slot}, str(slot + 1), 40.0))
	return {"title": "Icons — the Combat Bar", "blocks": [
		_quote("The Combat Bar is a miniature Phase Bar that appears during "
			+ "an attack. It functions in exactly the same way as the "
			+ "larger bar; you can even use Stops. This bar has seven "
			+ "icons, representing the sub-phases of combat.",
			"Duel.hlp, topic \"Combat Bar\""),
		_text("It takes the Phase Bar's place for as long as the attack "
			+ "lasts, and it wears the attacking side's color — BLUE when "
			+ "you are attacking, GOLD when your opponent is. Each icon "
			+ "below explains what happens at that point in combat."),
		{"kind": ICONS, "entries": entries},
		_text("The lit icon and the red Stop dots mean here exactly what "
			+ "they mean on the Phase Bar. While you are choosing attackers "
			+ "or blockers, clicking a sub-phase icon is another way to say "
			+ "Done, beside the Done button."),
	]}


static func _page_icons_table() -> Dictionary:
	var sets: Array = [
		_icon("Arabian Nights — a scimitar", "The first expansion of all, "
			+ "the tales of the Thousand and One Nights.",
			{"src": SRC_SET, "code": "arn"}, "ARN"),
		_icon("Antiquities — an anvil", "The artifact set.",
			{"src": SRC_SET, "code": "atq"}, "ATQ"),
		_icon("Legends — a monument", "Legendary creatures, the banding "
			+ "cycles and the Elder Dragons.",
			{"src": SRC_SET, "code": "leg"}, "LEG"),
		_icon("The Dark — a crescent moon", "A small, grim expansion.",
			{"src": SRC_SET, "code": "drk"}, "DRK"),
		_icon("Unlimited — II", "The base set the game's own cards come "
			+ "from: the printed card has no symbol, so this numeral is "
			+ "this game's own mark for it.",
			{"src": SRC_SET, "code": "2ed"}, "2ED"),
		_icon("Fourth Edition — IV", "An all-reprint base set. Blank on the "
			+ "printed card as well; the IV is this game's.",
			{"src": SRC_SET, "code": "4ed"}, "4ED"),
		_icon("Astral — a shooting star", "This game's OWN cards, made for "
			+ "it and found nowhere in paper Magic: Aswan Jaguar, Faerie "
			+ "Dragon, Gem Bazaar, Whimsy and the rest.",
			{"src": SRC_SET, "code": "past"}, "AST"),
	]
	# The key bound to Cancel NOW (repository check 2026-10-13), as the
	# other pages read theirs; the Situation Bar's button when none is.
	var cancel := Controls.key_text("duel_cancel")
	var cancels := "The Cancel button on the Situation Bar cancels." \
		if cancel == Controls.UNBOUND else "%s cancels." % cancel
	return {"title": "Icons — around the table", "blocks": [
		{"kind": ICONS, "entries": [
			_icon("The targeting cursor",
				"The pointer becomes this while a spell or effect is asking "
				+ "what to aim at. Click a card — or a life register, to "
				+ "target that player. " + cancels,
				{"src": SRC_CURSOR}, "✛", 48.0),
			_icon("The window icon",
				"Cue card: \"Minimized attack window\". It appears on the "
				+ "bar just under the Combat Bar's icons once you have "
				+ "minimised the Combat window from its top-right corner. "
				+ "Click it to bring the window back.",
				{"src": SRC_TEXTURE, "key": "attack_min"}, "▭", 28.0),
			_icon("A count on an attacker",
				"An attacker that can't be blocked except by two or more "
				+ "creatures wears a count while you choose blockers: needs "
				+ "2, then 1 of 2, and nothing once it has enough.",
				{"src": SRC_DRAWN}, "needs 2"),
		]},
		_heading("Card set icons"),
		_text("Every card shows which set it came from, at the right-hand "
			+ "end of its type line. The five expansions wear their printed "
			+ "symbol; Unlimited and Fourth Edition never had one printed, "
			+ "so they wear the Roman numerals this game drew for them; the "
			+ "promotional cards are lettered PR. With the card packs, the "
			+ "sets they bring wear symbols of their own as well, from "
			+ "Fallen Empires to Urza's Destiny."),
		{"kind": ICONS, "entries": sets},
	]}


# --------------------------------------------------- the deck builder --

## The Deck Builder's own page: the surfaces, the bar under the deck, the
## box at the end of the filter strip, and the keys. The 1997 sentences
## are Duel.hlp's; everything the original did not have is marked [QoL]
## here as it is on the screen, so the two never disagree about which is
## which. The command names are the screen's own constants — a test holds
## this page to [constant DeckBuilderScreen.COMMANDS] and its two
## companions, and to [constant DeckBuilderScreen.SHORTCUTS].
static func _page_builder() -> Dictionary:
	return {"title": "The Deck Builder", "blocks": [
		_heading("Deck size: casual or tournament?"),
		_text("Casual duels, including hotseat, demos and friendly LAN games, allow decks below 40 cards. The Deck Builder warns you: smaller decks draw their key cards more often but run out sooner. At least 8 cards are needed for an opening hand and possible ante. Gauntlets and LAN tournaments still require at least 40. Format and card-copy restrictions remain separate."),
		_quote("Along the bottom of the Deck Builder screen is the "
			+ "Inventory area. Here, every card you can put into a deck is "
			+ "available…", "Duel.hlp, topic \"All Cards Inventory\""),
		_text("What the Inventory shows at any moment is what the filter "
			+ "strip above it lets through — the three icon pages after "
			+ "this one explain every medallion on that strip."),
		_quote("To move a card from the inventory into your deck, simply "
			+ "double-click on it or drag it there with the mouse, then "
			+ "release.", "Duel.hlp, topic \"All Cards Inventory\""),
		_text("A single click does the same, in both directions; a "
			+ "right-click on a card in the deck takes its whole stack of "
			+ "copies out at once, and a right-click on an Inventory card "
			+ "opens that card's menu: Add 1, Add 4, Take 1 out and Take "
			+ "all out while the deck holds it, and View large, the card "
			+ "full screen. Shift-click sends one copy to the other pile — from "
			+ "the Inventory or the deck to the sideboard, from the "
			+ "sideboard to the deck. The number on an Inventory card is "
			+ "how many copies the deck and its sideboard hold together. "
			+ "The Showcase on the left enlarges "
			+ "whatever the pointer rests on, exactly as it does at the "
			+ "dueling table."),
		_text("With the game's touch controls on, the scroll bars are "
			+ "wide enough for a finger, and the Inventory's stands above "
			+ "its cards, away from the edge of the screen. A tap then only "
			+ "shows a card, and dragging it is what moves it. Slide along "
			+ "the cards to scroll them, sideways in the Inventory, up and "
			+ "down in the deck; to take a card, pull it across, or hold it "
			+ "a moment and then drag. Holding a finger on a card of the "
			+ "deck and letting go opens its menu. Drag to move "
			+ "cards, in the menu below, switches this on or off, for the "
			+ "mouse as well."),
		_text("The builder remembers your filters and both sort orders, the "
			+ "Inventory's and the deck's, and says so when it opens with "
			+ "filters still on; the adventure's builder remembers filters of "
			+ "its own. The typed name is not kept, and a draft or a dealt "
			+ "pool opens with every card shown."),
		_heading("The bar under the deck"),
		_text("STATS opens the statistics window — six pages: Deck, "
			+ "Draws, Mana, Speed, Matchups and Hand. MANA is the mana "
			+ "base audited: what each color asks for in pips against "
			+ "the sources that answer them, how many sources a 90% cast "
			+ "on curve actually needs and whether the deck has them, "
			+ "the land count the curve wants, and the cards still stuck "
			+ "on color. HAND is a sample opening hand dealt from the "
			+ "deck, with the duel's own mulligan and a card a turn; "
			+ "its 1000 hands button deals a thousand opening hands and "
			+ "counts what they held — the lands, which ones, the colors "
			+ "the hand could make, whether there was a play — "
			+ "and the window carries the deck's card count on its "
			+ "face. RARITY letters every card on "
			+ "the deck surface C, U, R or L for common, uncommon, rare or "
			+ "legendary; COST lays every card's mana cost on its "
			+ "bottom left corner, off the art. Both are switches: they stay down while their marks "
			+ "are up, and they remember."),
		_text("DECK opens the menu, also available by right-clicking "
			+ "over the deck: AutoDeck at the top, in gold, then New deck, Load deck, Save "
			+ "deck, Consolidate duplicate cards, Clear deck, Sort deck, "
			+ "Stats, Music, Sound Effects, Exit deck builder, Extra "
			+ "Cards, Move by color into deck, Move by color out of deck, Undo, Redo, Big cards, Drag to move cards, Filters, "
			+ "Add basic land, Add proxy card, "
			+ "Copy deck to, Deck notes, Sideboard, Import deck and Export "
			+ "deck, plus Booster Draft. Sort deck offers five orders: by "
			+ "type and then cost, the one it starts with, by casting cost, "
			+ "by color as in 1997, by name, or as added; lands come first "
			+ "except by name. Deck notes keep what you type as "
			+ "you typed it, blank lines and indents included. A text "
			+ "pasted here, or in any box of the game, goes in as it is, "
			+ "unless it would leave more than " + str(TextGuard.EMOJI_MOST)
			+ " emoji in the box (in a line of the notes): then its emoji "
			+ "are left out. Move by "
			+ "color into deck and out of deck move every card of the "
			+ "colors you tick, and out of the deck each color's basic "
			+ "land goes with it, as in 1997; into the deck they put one "
			+ "copy of each card of those colors that the Inventory shows "
			+ "and the deck lacks — from a dealt pool, every copy left — "
			+ "basic lands aside. Undo walks back through your changes, "
			+ "up to a hundred of them, and Redo walks forward again. "
			+ "Restore deck is a change of its own: Undo after it puts "
			+ "back the deck it replaced. Export deck copies the deck as "
			+ "text, ready to paste on a deck site or in a chat, or saves "
			+ "it as a file: plain text, a .dec decklist or the 1997 "
			+ "game's .dck. The adventure's deck builder has it too."),
		_text("AutoDeck builds a deck for you from a card pool: "
			+ "the cards of the sets you tick, the cards dealt to you by "
			+ "the Sealed Deck window, or a list of cards from a file or "
			+ "a paste — decklist lines, `4 Lightning Bolt` a line, main "
			+ "and sideboard both counted. Say which colors you like, or "
			+ "none and it picks the strongest in the pool; how many "
			+ "colors at most, up to five; a gold deck, which prefers "
			+ "multicolored cards; 40 or 60 cards; more creatures or more "
			+ "spells; fast, medium or slow; the rarity — anything, "
			+ "common-pauper, no rares, uncommon up or only rares and "
			+ "legends; classic lands, the five basics alone, or "
			+ "non-classic, which lays the pool's dual lands, City of Brass "
			+ "and the lands with abilities first; whether the "
			+ "tournament rules hold; whether to use the Power Nine — off "
			+ "unless you switch it on, and then Black Lotus and the five "
			+ "Moxen go into every deck and Ancestral Recall, Time Walk "
			+ "and Timetwister into a blue deck, when the pool holds them; "
			+ "whether to build around the "
			+ "cards already on the surface; and a seed — the builder is "
			+ "seeded, the deck notes give the roll back, and the same "
			+ "pool, wishes and seed build the same deck again, so leave "
			+ "it blank for a fresh deck every time or type a number to "
			+ "share a build. Build me a deck puts the deck "
			+ "on the surface — Undo brings the old one back — with its "
			+ "reasoning in Deck notes, and puts the pool it built from "
			+ "under the pool medallion beside the dice, so the Inventory "
			+ "shows what is left of it to swap in by hand. Basic lands "
			+ "are always free."),
		_text("Booster Draft opens a timed, sealed-style challenge. Choose "
			+ "eligible sets and cards, pack counts, extra lands, random extras, "
			+ "a time limit and a save folder, then Launch draft. It is also in "
			+ "Options. The top-right countdown starts after the opening animation. "
			+ "Done or time up saves the deck and dealt pool, even if your deck "
			+ "is unfinished. Menus do not pause the timer; only dealt cards can "
			+ "be added. On web, use the results screen's download buttons for "
			+ "external copies. Verify saved deck compares main deck and sideboard "
			+ "with a saved pool. For fair play, the organiser should keep the original "
			+ "pool before building; local files can be edited. Escape, or a "
			+ "controller's back button, closes the open window, then leaves "
			+ "Booster Draft."),
		_text("New draft decks also save a seed, pack counts and a complete replay "
			+ "recipe as comments. In Verify saved deck, choose the deck and Reconstruct "
			+ "deck to recreate every pack. A judge can paste the fingerprint retained "
			+ "before building. Without that independent reference, reconstruction "
			+ "checks consistency, not whether the player changed the deal."),
		_text("Big cards switches the Showcase to the dueling "
			+ "table's full card size and widens the left column. Its "
			+ "checkmark is remembered for the next startup; untick it to "
			+ "restore the classic layout. Big cards is on by default, "
			+ "but an explicitly saved classic choice is kept. The "
			+ "Inventory keeps its size. If the window is short, scroll "
			+ "the information below the card to read it all. This is "
			+ "separate from the Text switch that expands a card's rules box."),
		_text("Card view, in Options, is for the large card everywhere: here, "
			+ "in a duel, and in the adventure's shops, trades and card "
			+ "lists. One size is the big card, the same on every screen. "
			+ "Dynamic lets it grow where the screen has room to spare, most "
			+ "on a squarish one such as a tablet or a fold phone. With Big "
			+ "cards unticked the Deck Builder keeps the small card."),
		_text("The Card variant stone medallion just below the large preview's lower-right corner "
			+ "chooses artwork from your enabled sets. "
			+ "Select a printing, preview it and press Use variant. Automatic follows the set filter. "
			+ "Your saved deck remembers one printing for every copy of that card name, including the sideboard. "
			+ "Rules, copy limits and draft pools stay the same. Missing artwork falls back to the normal face. "
			+ "Portal, Fifth Edition, Mirage, Tempest and Urza's Saga include four illustrations for each basic land. Legacy .dck exports do not retain artwork choices."),
		_text("Pack 8: The Mirage Block brings Mirage, Visions and Weatherlight: 669 different cards "
			+ "and 684 original English printings. Enable it in Options → Card Packs; Deck Builder → Extras "
			+ "then has a separate switch for each of the three sets. Cards the game already has keep their "
			+ "usual rules, and a card whose rules script lives in Ice Age, Homelands, Portal or Portal Second Age "
			+ "can be played with either that pack or Pack 8 installed."),
		_text("Pack 9: The Tempest Block brings Tempest, Stronghold and Exodus: 621 different cards "
			+ "and 636 original English printings. Enable it in Options → Card Packs; Deck Builder → Extras "
			+ "then has a separate switch for each of the three sets. Cards the game already has keep their "
			+ "usual rules, and a card whose rules script lives in Ice Age, Portal, Portal Second Age or Mirage "
			+ "can be played with any pack that provides it installed, Pack 9 included. The Abilities pages "
			+ "at the end of this Help explain shadow, buyback, licids, Slivers, Spikes and the block's "
			+ "other new rules."),
		_text("Pack 10: The Urza Block brings Urza's Saga, Urza's Legacy and Urza's Destiny: 621 different cards "
			+ "and 636 original English printings. Enable it in Options → Card Packs; Deck Builder → Extras "
			+ "then has a separate switch for each of the three sets. Cards the game already has keep their "
			+ "usual rules, and a card whose rules script lives in Ice Age, Portal, Portal Second Age or Mirage "
			+ "can be played with any pack that provides it installed, Pack 10 included. The Abilities pages "
			+ "at the end of this Help explain echo, cycling, the enchantments that become creatures, "
			+ "untapping lands, verse counters and the block's other new rules."),
		_text("LOAD is a door to the Load Deck dialog from the bar: "
			+ "your own decks head the list, a finder above it keeps the "
			+ "rows whose title or file name contains what you type, "
			+ "Enter loads the first one left, and every row wears the "
			+ "deck's colors as mana symbols. DECK1, DECK2 and DECK3 "
			+ "are three decks in hand at once; the starred one is "
			+ "the deck on the surface. DONE leaves."),
		_heading("The dice at the left of the bar"),
		_quote("Sealed Deck: Compete in the most popular form of Magic "
			+ "Tournament.", "Uistrings.txt, @SHELLSCREEN_DUEL"),
		_text("The dice medallion opens the Sealed Deck Tournament Simulation "
			+ "window: choose how many booster packs (15 cards — one rare, "
			+ "three uncommons, a land, ten commons), starter "
			+ "packs (the tournament pack of 60 — three rares, nine "
			+ "uncommons, twenty-six commons, twenty-two lands), free "
			+ "lands of each type and random cards you are dealt, then "
			+ "press the dice. A pack deals each card at the rarity it "
			+ "was printed at, so a legend printed uncommon comes as an "
			+ "uncommon. Every press deals afresh; the packs are "
			+ "listed on the left and the selected pack's cards on the "
			+ "right, lettered R, U or C by rarity, L for a rare legend "
			+ "and a dot for a basic land. DONE puts the deal in force: "
			+ "the medallion stays pressed, the Inventory offers only the "
			+ "cards you were dealt, as many copies as you hold, and a "
			+ "card leaves the Inventory when its last copy is in the "
			+ "deck or the sideboard. Make yourself a deck of at least "
			+ "40 cards from it. Pressing the medallion again brings the "
			+ "whole library back."),
		_heading("The box at the end of the filter strip"),
		_quote("At the bottom of the Inventory area is a scroll bar you "
			+ "can use to move through the inventory… or you can type in "
			+ "the first few letters of the name of any card you want to "
			+ "see.", "Duel.hlp, topic \"All Cards Inventory\""),
		_text("The box reading 'type a name' is that field. It matches "
			+ "the start of a name first, then anywhere in it, so 'bolt' "
			+ "still finds Lightning Bolt. The box IS the filter: empty "
			+ "shows everything, text narrows the Inventory as you type, "
			+ "and there is no button to switch it on or off. To clear it, "
			+ "press the small cross at its right edge, or Escape. Enter adds the "
			+ "first card shown to your deck — press it four times for "
			+ "four Lightning Bolts."),
		_text("A right-click on the box, or on any medallion that has no "
			+ "menu of its own, opens the strip's mini-menu: SELECT ALL "
			+ "puts every filter back to where the builder opened, CLEAR "
			+ "ALL puts every color and type medallion up so you can pick "
			+ "a few, and 'Search card text too' makes the box search "
			+ "a card's rules text as well as its name — 'gain life' finds "
			+ "the cards that do."),
		_text("SORT lists the Inventory by Name, Casting cost, Card Type, "
			+ "Color, Set or Rarity. TEXT is the Showcase's Expand toggle — 1997 "
			+ "keeps a card's text box at its printed size, full grows it "
			+ "to fit."),
		_heading("The keys"),
		_text("Left and Right always walk the yellow selection ring along "
			+ "the bottom Inventory, even after clicking elsewhere in the "
			+ "builder; the row scrolls to keep the selected card in view. "
			+ "Enter adds that card to the deck, or the first card shown if "
			+ "none is selected. Backspace removes one main-deck copy of the "
			+ "selected Inventory card if present; it does not remove from "
			+ "the sideboard. Shift+Enter keeps its transfer action on the "
			+ "focused card surface. Up, Down, PageUp, PageDown, Home and End "
			+ "navigate the focused surface. Text fields keep Enter submission "
			+ "and Backspace editing; open menus and dialogs keep their keys. "
			+ "These shortcuts work in both classic and Big cards layouts."),
		_text("Ctrl+S saves the deck, Ctrl+O loads one, Ctrl+N starts a "
			+ "new one, Ctrl+Z undoes the last change, Ctrl+Y or "
			+ "Ctrl+Shift+Z redoes it, Ctrl+L adds a basic "
			+ "land, Ctrl+E exports the deck, and Ctrl+F puts the cursor in "
			+ "the type-ahead box with its text selected."),
		_text("Q opens the deck builder's menu — return to the builder, "
			+ "save the current deck, open an existing one, return to the "
			+ "main menu or exit the game, with the music and sound "
			+ "switches under a rule. Escape closes whatever is in the "
			+ "way, in order: that menu, then an open dialog, then a "
			+ "type-ahead holding the keyboard or its text; with nothing "
			+ "in the way it opens the menu."),
	]}


static func _page_icons_builder_colors() -> Dictionary:
	var glyphs := {
		Mtg.ManaColor.W: "a burst of light", Mtg.ManaColor.U: "a water drop",
		Mtg.ManaColor.B: "a skull", Mtg.ManaColor.R: "a dragon",
		Mtg.ManaColor.G: "a tree",
	}
	var colors: Array = []
	for color in DeckFilter.COLOR_ORDER:
		var label: String = DeckFilter.COLOR_LABELS[color]
		colors.append(_icon(label + " — " + String(glyphs[color]),
			"Cue card: \"" + DeckFilter.cue_card(label, true) + "\".",
			{"src": SRC_FILTER, "row": FilterBar.COLOR_CELL[color][0],
				"col": FilterBar.COLOR_CELL[color][1]}, label.substr(0, 1)))
	colors.append(_icon("Gold — five dots in a ring",
		"Cue card: \"Gold cards are in the list\". The sixth Color Filter: "
		+ "cards that need more than one color to cast. Right-click it for "
		+ "its own mini-menu — all gold cards, or only those matching all, "
		+ "or any, of the colors you have left on.",
		{"src": SRC_FILTER, "row": FilterBar.GOLD_CELL[0],
			"col": FilterBar.GOLD_CELL[1]}, "Au"))
	return {"title": "Icons — the Deck Builder: the filter strip", "blocks": [
		_quote("Between the Inventory and Deck areas are four sets of "
			+ "Filter buttons. These determine which cards are displayed in "
			+ "the inventory. Every one of these buttons is a toggle "
			+ "switch; when the button is depressed, it is on, and the "
			+ "cards that correspond to that filter are displayed.",
			"Duel.hlp, topic \"Filters\""),
		_text("So the builder opens with everything ON and you narrow it "
			+ "down by switching things off. A medallion that is ON is the "
			+ "plain one; one that is OFF is drawn dark and sunken. All of "
			+ "them live on a single row — Color, Set, Type and Other "
			+ "Filters in that order, told apart only by a wider gap."),
		_text("THE GOLD RING is the thing to learn: every SET medallion "
			+ "wears one and no other button does. That is what tells The "
			+ "Dark's crescent moon (ringed) from the Enchantments type "
			+ "filter's crescent moon (not ringed)."),
		_heading("Color Filters"),
		_text("The five colors are the only medallions drawn as a colored "
			+ "glyph on a BLACK disc, which is how you pick them out of the "
			+ "row. There is no filter for colorless cards: lands and "
			+ "artifacts have no color, so reach those through the Type "
			+ "Filters instead."),
		{"kind": ICONS, "entries": colors},
	]}


static func _page_icons_builder_sets() -> Dictionary:
	var set_glyphs := {
		"arn": "a scimitar", "atq": "an anvil", "leg": "a monument",
		"drk": "a crescent moon", "4ed": "IV", "past": "a shooting star",
	}
	var set_entries: Array = []
	for code in ["arn", "atq", "leg", "drk", "4ed", "past"]:
		var label: String = DeckFilter.SET_LABELS[code]
		set_entries.append(_icon(label + " — " + String(set_glyphs[code]),
			"Cue card: \"" + DeckFilter.cue_card(label, true) + "\".",
			{"src": SRC_FILTER, "row": FilterBar.SET_CELL[code][0],
				"col": FilterBar.SET_CELL[code][1]},
			GameSkin.set_label(code)))
	return {"title": "Icons — the Deck Builder: the sets", "blocks": [
		_quote("The leftmost set of filter buttons correspond to the sets "
			+ "of cards available. These are based on the various basic and "
			+ "expansion card sets released by Wizards of the Coast over "
			+ "time.", "Duel.hlp, topic \"Set Filters\""),
		_text("Eight buttons, one per set of the original card pool. Six "
			+ "wear the gold ring that marks a set medallion; Unlimited and "
			+ "the promotional cards, which have no set symbol, are plain "
			+ "stones lettered 2 and PR. The cards themselves carry "
			+ "a plainer drawing of the same symbol at the end of their "
			+ "type line — those are on the 'around the table' page."),
		_heading("Set-symbol colors on cards"),
		{"kind": ICONS, "entries": [
			_icon("White — Common", "The displayed printing is common.",
				{"src": SRC_SET, "code": "4ed", "rarity": "common"}, "C"),
			_icon("Silver — Uncommon", "The displayed printing is uncommon.",
				{"src": SRC_SET, "code": "4ed", "rarity": "uncommon"}, "U"),
			_icon("Gold — Rare", "The displayed printing is rare.",
				{"src": SRC_SET, "code": "4ed", "rarity": "rare"}, "R"),
			_icon("Purple — Legendary or mythic", "Legendary cards use purple regardless of printed rarity; mythic cards also use purple.",
				{"src": SRC_SET, "code": "4ed", "rarity": "mythic"}, "L/M"),
		]},
		_text("Legendary is a supertype, not a rarity. Reprints use the rarity "
			+ "of the displayed set; set-filter medallions keep their usual colors."),
		{"kind": ICONS, "entries": set_entries},
		_text("On the cards, Unlimited and the promotional cards use the labels 2nd and PR."),
		_quote("Astral, a card set created specifically for the MicroProse "
			+ "version of Magic: The Gathering, reflects the unusual nature "
			+ "of the plane of Shandalar.",
			"Duel.hlp, topic \"Set Filters\""),
		_heading("One more mark, in the Deck area"),
		{"kind": ICONS, "entries": [
			_icon("A number on a dark disc",
				"How many copies of that card your deck holds. It appears "
				+ "from the second copy onwards, on the card itself.",
				{"src": SRC_DRAWN}, "3"),
		]},
	]}


static func _page_icons_builder_types() -> Dictionary:
	var type_help := {
		Mtg.CardType.LAND: "A range of hills. Right-click for its three "
			+ "exclusive options — Land only (the default), Land and Mana, "
			+ "or Mana only: the last two reach every mana source, "
			+ "Llanowar Elves and Sol Ring included, not only lands.",
		Mtg.CardType.ARTIFACT: "A chalice. Up, it hides every artifact — "
			+ "artifact creatures and artifact lands too; keep it down with "
			+ "Creatures to see the artifact creatures. Right-click to tick "
			+ "All Creatures and All Non-Creatures, which are independent "
			+ "of each other.",
		Mtg.CardType.CREATURE: "A bat. Anything with a power and a "
			+ "toughness. Right-click for its page of the Filters window: "
			+ "Non-artifact creatures, Artifact creatures, and a list "
			+ "that narrows them to the selected creature types.",
		Mtg.CardType.ENCHANTMENT: "A crescent moon with NO gold ring — the "
			+ "ringed crescent two places along is The Dark. Lasting magic, "
			+ "local or global. Right-click for its page of the Filters "
			+ "window: Enchantments, World, and the Enchant kinds — Land, "
			+ "Creature, Artifact, Enchant.",
		Mtg.CardType.INSTANT: "A lightning bolt. Castable at almost any "
			+ "time, including on your opponent's turn.",
		Mtg.CardType.SORCERY: "A hooded sorcerer. Castable only in your "
			+ "own main phase.",
	}
	var types: Array = []
	for type_flag in DeckFilter.TYPE_ORDER:
		var label: String = DeckFilter.TYPE_LABELS[type_flag]
		types.append(_icon(label,
			"Cue card: \"" + DeckFilter.cue_card(label, true) + "\". "
			+ String(type_help[type_flag]),
			{"src": SRC_FILTER, "row": FilterBar.TYPE_CELL[type_flag][0],
				"col": FilterBar.TYPE_CELL[type_flag][1]},
			label.substr(0, 2)))
	var other: Array = [
		_icon("Casting cost — an X",
			"Cue card: \"" + DeckFilter.filtered_by_cue_card("cast cost", true)
			+ "\". Right-click to choose the comparison and the number: "
			+ "greater than or equal to, less than or equal to, equal to, "
			+ "or X cost. It treats a mana cost as one simple total, "
			+ "whatever the colors.",
			{"src": SRC_FILTER, "row": FilterBar.COST_CELL[0],
				"col": FilterBar.COST_CELL[1]}, "X"),
		_icon("Power — a sword",
			"Cue card: \"" + DeckFilter.filtered_by_cue_card("power", true)
			+ "\". Ranks creatures by attack strength. Right-click for the "
			+ "comparison and the number.",
			{"src": SRC_FILTER, "row": FilterBar.POWER_CELL[0],
				"col": FilterBar.POWER_CELL[1]}, "P"),
		_icon("Toughness — a quartered shield",
			"Cue card: \"" + DeckFilter.filtered_by_cue_card("toughness", true)
			+ "\". The same, for how much damage a creature can absorb.",
			{"src": SRC_FILTER, "row": FilterBar.TOUGHNESS_CELL[0],
				"col": FilterBar.TOUGHNESS_CELL[1]}, "T"),
		_icon("Ability — an eye",
			"Cue card: \"" + DeckFilter.filtered_by_cue_card("ability", true)
			+ "\". Back on the strip, as the 1997 game had it: a click "
			+ "turns the ability filter on or off — with no ability "
			+ "unticked it keeps every card that has one — and a "
			+ "right-click opens its page of the Filters window.",
			{"src": SRC_FILTER, "row": FilterBar.ABILITY_CELL[0],
				"col": FilterBar.ABILITY_CELL[1]}, "Ab"),
		_icon("The Filters window — a funnel",
			"Opens five filter pages: Creatures, Enchantments, Abilities, "
			+ "Rarity and Artists. The funnel is lit while any page narrows "
			+ "the Inventory.",
			{"src": SRC_FILTER, "row": FilterBar.FUNNEL_CELL[0],
				"col": FilterBar.FUNNEL_CELL[1]}, "F"),
		_icon("Sealed Deck — a pair of dice",
			"Not a filter and not on the strip: it sits at the left end "
			+ "of the command bar above, before the card pool medallion "
			+ "and EXTRAS. Up, the whole library "
			+ "is in the Inventory; press it to open the Sealed Deck "
			+ "Tournament Simulation window and be dealt packs. Down, the "
			+ "Inventory is only what was dealt, and pressing it again "
			+ "brings the whole library back.",
			{"src": SRC_FILTER, "row": FilterBar.DICE_CELL[0],
				"col": FilterBar.DICE_CELL[1]}, "D"),
		_icon("Card pool — three cards",
			"Beside the dice on the command bar: the card pool the AI "
			+ "deck builder last built from. Down, the Inventory shows "
			+ "that pool less what the deck took, so the deck can be "
			+ "modified from what it was built from; press it to bring "
			+ "the whole library back, and again to have the pool back. "
			+ "With no pool built yet, pressing it opens the AI deck "
			+ "builder.",
			{"src": SRC_FILTER, "row": FilterBar.POOL_CELL[0],
				"col": FilterBar.POOL_CELL[1]}, "P"),
	]
	var pages: Array = [
		_icon("Abilities — an eye",
			"Cue card: \"" + DeckFilter.filtered_by_cue_card("ability", true)
			+ "\". Enable Filter turns the page on, and so does unticking "
			+ "an ability. Native keeps cards that simply have an "
			+ "ability, Gives keeps cards that can bestow one; then the "
			+ "thirteen, by their 1997 names with today's in brackets — "
			+ "Ward is protection, Walk is landwalk, Web is reach, Stoning "
			+ "is deathtouch, Free Action is vigilance, Quick draw is "
			+ "haste.",
			{"src": SRC_FILTER, "row": FilterBar.ABILITY_CELL[0],
				"col": FilterBar.ABILITY_CELL[1]}, "Ab"),
		_icon("Rarity — a gem",
			"Cue card: \"" + DeckFilter.filtered_by_cue_card("rarity", true)
			+ "\". The 1997 Rarity medallion. Common, Uncommon and Rare "
			+ "are the printed tiers; Restricted and Banned are the era's "
			+ "tournament lists — in an adventure under the Classic MTG "
			+ "rules, the ban list of its Campaign Settings — so a card can be "
			+ "Rare and Restricted at "
			+ "once — Black Lotus is.",
			{"src": SRC_FILTER, "row": FilterBar.RARITY_CELL[0],
				"col": FilterBar.RARITY_CELL[1]}, "Ra"),
		_icon("Artists — a palette",
			"Cue card: \"" + DeckFilter.filtered_by_cue_card("artist", true)
			+ "\". The 1997 Artist medallion. Every painter in the card "
			+ "pool, listed from the cards themselves; the finder above "
			+ "the list narrows it, and Select All and Clear All act on "
			+ "the names in view.",
			{"src": SRC_FILTER, "row": FilterBar.ARTIST_CELL[0],
				"col": FilterBar.ARTIST_CELL[1]}, "Ar"),
	]
	return {"title": "Icons — the Deck Builder: types and other filters",
		"blocks": [
		_heading("Type Filters"),
		{"kind": ICONS, "entries": types},
		_quote("You can also right-click on some of the filter buttons to "
			+ "open a mini-menu of options. These represent sub-groups of "
			+ "that filter.", "Duel.hlp, topic \"Filters\""),
		_heading("Other Filters"),
		{"kind": ICONS, "entries": other},
		_heading("The Filters window"),
		_text("Five pages behind the funnel — Creatures, Enchantments, "
			+ "Abilities, Rarity, Artists — each tab wearing the medallion "
			+ "the original gave that filter. A page's ticks change the "
			+ "Inventory as you make them; OK keeps them, Cancel puts the "
			+ "page back as it was. On the long pages a finder narrows the "
			+ "list, and Select All and Clear All act on the rows in view, "
			+ "so 'all the Elves and Elementals' is a finder reading 'el' "
			+ "and one click."),
		_text("Abilities, Rarity and Artists each have an Enable Filter "
			+ "switch at the head of the page. Unticking anything in the list "
			+ "presses that switch for you, so 'only the first strikers' "
			+ "is Clear All and one tick; Select All never presses it, "
			+ "because a list that excludes nothing is not a filter. The "
			+ "well below the Showcase says so when it happens."),
		_quote("Initially, all the artists are selected. You can use the "
			+ "Clear All button to de-select everyone and start from "
			+ "scratch. If you change your mind, you can use Select All to "
			+ "return the list to its original, fully selected state. To "
			+ "switch an artist's name from selected to de-selected or "
			+ "vice versa, click on it.",
			"Duel.hlp, topic \"Other Filters\""),
		_text("On the Creatures page, Non-artifact creatures and Artifact "
			+ "creatures choose the two groups. Enable Filter narrows the "
			+ "Inventory to selected creature types. Clear All, then tick "
			+ "Elf to see only Elves immediately. The type list switches "
			+ "on when you narrow it; no OK click is needed. The Artifact "
			+ "medallion must also be on to include artifact creatures."),
		{"kind": ICONS, "entries": pages},
		_quote("Note that the first two filters modify the effects of the "
			+ "others. Native means that the ability is an integral part "
			+ "of the card's makeup; it simply has the ability… Gives "
			+ "refers to those cards which can bestow an ability as an "
			+ "effect, regardless of whether it can be bestowed on the "
			+ "card itself, on another card, or both.",
			"Duel.hlp, topic \"Other Filters\""),
	]}


# ------------------------------------------------------------ the icons --

## The texture for one icon spec, fetched through THE SAME accessor the
## screen being documented draws it with — so an index that drifts breaks
## this and the screen together. Null when the 1997 skin is absent, when
## the spec is code-drawn, or when the source is unknown; the screen falls
## back to the entry's `alt` string in every one of those cases.
static func icon_texture(spec: Dictionary) -> Texture2D:
	match String(spec.get("src", "")):
		SRC_MANA:
			return ManaIcons.symbol(String(spec.get("sym", "")))
		SRC_BADGE:
			return MiniCard.badge_from_slot(int(spec.get("slot", -1)))
		SRC_SHADOW:
			return MiniCard.shadow_badge()
		SRC_NO_AUTO_TAP:
			return NoAutoTapMark.texture()
		SRC_EFFECT_CARD:
			return EffectCards.glyph()
		SRC_STRIPE:
			return MiniCard.stripe_texture(int(spec.get("color", 0)))
		SRC_SPRITE:
			return MiniCard.masked_sprite(String(spec.get("key", "")))
		SRC_COUNTER:
			# One oval off `Cardcounters.pic`, cut and masked by the same
			# accessor the small card's counter row draws with.
			return CounterMarks.tile(int(spec.get("row", -1)))
		SRC_TEXTURE:
			return GameSkin.texture(String(spec.get("key", "")))
		SRC_PHASE:
			# The HIGHLIGHTED cell. The sheet draws it on a pale ground,
			# which is the legible one to show at rest on a stone page —
			# and it is what the bar itself shows for the current phase.
			return GameSkin.region("phase_bar", Rect2i(PhaseBar.active_region(
				PhaseStops.Half.YOURS, int(spec.get("slot", 0)))))
		SRC_COMBAT:
			return GameSkin.region("combat_bar", Rect2i(
				CombatBar.active_region(true, int(spec.get("slot", 0)))))
		SRC_FILTER:
			# The PLAIN sheet — which, since the 2026-08-31 screenshot pass
			# re-read the original, is the ON state: a filter that is on is
			# the plain medallion and one that is off is the dark sunken
			# one. That is how the builder opens and how the player first
			# meets each button (`FilterBar._paint_icon`).
			return FilterBar.sheet_cell("filter_icons",
				int(spec.get("row", -1)), int(spec.get("col", -1)))
		SRC_SET:
			return GameSkin.set_icon(String(spec.get("code", "")),
				String(spec.get("rarity", "")), bool(spec.get("legendary", false)))
		SRC_CURSOR:
			# Target.pic is a strip of square frames; the duel screen shows
			# the first one as the cursor, and so does this.
			var sheet := GameSkin.texture("target_cursor")
			if sheet == null:
				return null
			var side := sheet.get_height()
			return GameSkin.region("target_cursor", Rect2i(0, 0, side, side))
	return null


## Every icon spec ONE ENTRY draws: one for an ordinary entry, several
## for a family entry ([method _icon_family]). The screen and the tests
## both walk this rather than reaching for `icon` themselves, so a family
## row is never half-drawn or half-checked.
static func icon_specs(entry: Dictionary) -> Array:
	if entry.has("icons"):
		return entry["icons"]
	return [entry.get("icon", {})]


## Every icon entry on every page, flat — the inventory the tests walk.
static func icon_entries() -> Array:
	var out: Array = []
	for page in pages():
		for block in page["blocks"]:
			if String(block.get("kind", "")) == ICONS:
				out.append_array(block["entries"])
	return out


## Every word the reference shows, as one string. Tests search it; nothing
## in the game reads it.
static func all_text() -> String:
	var parts := PackedStringArray()
	for page in pages():
		parts.append(String(page.get("title", "")))
		for block in page["blocks"]:
			parts.append(String(block.get("text", "")))
			for example in block.get("examples", []):
				parts.append(" ".join(example))
			for entry in block.get("entries", []):
				parts.append(String(entry.get("name", "")))
				parts.append(String(entry.get("text", "")))
	return "\n".join(parts)


# --------------------------------------------------------- the builders --

static func _heading(text: String) -> Dictionary:
	return {"kind": HEADING, "text": text}


static func _text(text: String) -> Dictionary:
	return {"kind": TEXT, "text": text}


## " (or H)" — the key bound to [param action] NOW, read when the page is
## built, so a key moved under Options → Controls is the key the page
## names (bug campaign 2026-10-12); nothing when the action has no key.
static func _or_key(action: String) -> String:
	var key := Controls.key_text(action)
	return "" if key == Controls.UNBOUND else " (or %s)" % key


static func _cards(examples: Array, printing := "") -> Dictionary:
	return {"kind": CARDS, "examples": examples, "printing": printing}


static func _quote(text: String, cite: String) -> Dictionary:
	return {"kind": QUOTE, "text": text, "cite": cite}


## One icon entry. [param alt] is what stands in for the picture when the
## 1997 skin is not imported, so the reference still reads without it.
static func _icon(name: String, text: String, icon: Dictionary, alt: String,
		size := 34.0) -> Dictionary:
	return {"name": name, "text": text, "icon": icon, "alt": alt, "size": size}


## A FAMILY of icons on ONE entry — a set that differs only in color,
## shown as a strip so that five near-identical rows become one row.
##
## A family entry LIVES IN A BLOCK OF ITS OWN, and the test says so: the
## screen sizes an icon row's picture column to the widest picture in it,
## so a block holding both one-icon and five-icon entries would step its
## names in and out. [param size] is each icon's width, as for
## [method _icon].
static func _icon_family(name: String, text: String, icons: Array, alt: String,
		size := 34.0) -> Dictionary:
	return {"name": name, "text": text, "icons": icons, "alt": alt, "size": size}


## An ability badge, addressed by the KEYWORD the mini card draws it for —
## so the entry cannot drift from [constant MiniCard.BADGE_SLOT].
static func _badge_icon(keyword: int, name: String, text: String) -> Dictionary:
	return _icon(name, text,
		{"src": SRC_BADGE, "slot": MiniCard.BADGE_SLOT[keyword]},
		name.substr(0, 1), 32.0)


# --- 2026-10-13 f-minihelp: the duel's mini help ---
## THE DUEL'S MINI HELP — the words a duel menu's `Help...` shows, in a
## small panel over the table ([DuelMiniHelp]). The full Help screen stays
## the main menu's: it closes to the title, so a duel cannot open it (the
## owner, 2026-10-13: *"here we only keep focused mini help hover over and
## leave the main help as is reachable from the main menu"*).
##
## ONE SOURCE. Every entry is a few sentences DERIVED from the page it
## names in `page` — the panel's "More in Help" line, which a test holds
## to a real page title — and where a page already says the thing in so
## many words (the Spell Chain's three sentences, each Phase Bar and
## Combat Bar icon, the ability glossary) the entry READS that page rather
## than repeating it, so the two can never drift. The same rules as the
## rest of this file apply: player-facing facts, our own behaviour, no
## sources on the screen.

## One subject per duel mini-menu that carries `Help...`.
const MINI_TERRITORY := "territory"
const MINI_CARD := "card"
const MINI_LIBRARY := "library"
const MINI_HAND := "hand"
const MINI_MANA_POOL := "mana_pool"
const MINI_SHOWCASE := "showcase"
const MINI_COMBAT_WINDOW := "combat_window"
const MINI_SPELL_CHAIN := "spell_chain"
const MINI_PHASE_BAR := "phase_bar"
const MINI_COMBAT_BAR := "combat_bar"
const MINI_LIFE := "life"
const MINI_GRAVEYARD := "graveyard"
const MINI_SUBJECTS: Array[String] = [
	MINI_TERRITORY, MINI_CARD, MINI_LIBRARY, MINI_HAND, MINI_MANA_POOL,
	MINI_SHOWCASE, MINI_COMBAT_WINDOW, MINI_SPELL_CHAIN, MINI_PHASE_BAR,
	MINI_COMBAT_BAR, MINI_LIFE, MINI_GRAVEYARD,
]

## The words of a rules text that the ability glossary explains, and the
## glossary entry for each — what `Help for this card...` looks for
## ([method mini_card]). Matched as whole words in the card's own rules
## text, lower-cased.
const MINI_CARD_TERMS: Array = [
	["flying", "Flying and reach"], ["reach", "Flying and reach"],
	["first strike", "First strike"], ["trample", "Trample"],
	["vigilance", "Vigilance, haste and defender"],
	["haste", "Vigilance, haste and defender"],
	["defender", "Vigilance, haste and defender"],
	["landwalk", "Landwalk and menace"], ["islandwalk", "Landwalk and menace"],
	["swampwalk", "Landwalk and menace"], ["forestwalk", "Landwalk and menace"],
	["mountainwalk", "Landwalk and menace"], ["plainswalk", "Landwalk and menace"],
	["menace", "Landwalk and menace"],
	["banding", "Banding when attacking"], ["bands with other", "Banding when attacking"],
	["protection from", "Protection"], ["shroud", "Shroud"],
	["regenerate", "Regeneration"], ["cumulative upkeep", "Cumulative upkeep"],
	["phasing", "Phasing"], ["flanking", "Flanking"], ["flash", "Flash"],
	["shadow", "Shadow"], ["buyback", "Buyback"], ["snow", "Snow lands"],
	["spore counter", "Spore counters"], ["spore counters", "Spore counters"],
	["storage counter", "Storage lands"], ["storage counters", "Storage lands"],
	["licid", "Licids"], ["sliver", "Slivers"], ["slivers", "Slivers"],
	["spike", "Spikes"],
	# Pack 10, the Urza block.
	["echo", "Echo"], ["cycling", "Cycling"],
	["verse counter", "Verse counters"], ["verse counters", "Verse counters"],
	["untap up to", "Untap up to N lands"],
	["reveal any number", "Revealing cards from your hand"],
	["graveyard from anywhere", "Put into a graveyard from anywhere"],
]
## At most this many glossary entries under `Help for this card...`.
const MINI_CARD_MAX := 4


## The short help for [param subject] (one of [constant MINI_SUBJECTS]):
## `{"title", "text", "page"}`, `page` being the Help page it comes from.
## Empty for a subject this file does not know. Keys are read when it is
## asked, so a key moved under Options → Controls is the key it names.
static func mini(subject: String) -> Dictionary:
	match subject:
		MINI_TERRITORY:
			return _mini("Territory", "The lower territory is yours and the "
				+ "upper one is your opponent's. On this menu, Done and "
				+ "Cancel are the Situation Bar's own buttons, listed while "
				+ "it offers them; the Go to entries run the duel forward to "
				+ "the phase they name, stopping early if something needs "
				+ "you; Arrange sorts that territory's cards, as a "
				+ "double-click on its empty ground does; Duel Options "
				+ "changes how the table looks; Concede gives up the duel "
				+ "once you confirm. Payments that belong to no card's "
				+ "ability are listed when you can make one.",
				"The Dueling Table")
		MINI_CARD:
			return _mini("The small card", "Hover over a card to read it in "
				+ "the Showcase, or choose Show full card. Hold the right "
				+ "button on a card to lift it above the cards around it. "
				+ "Don't auto tap this card keeps a mana source out of "
				+ "automatic mana payment until you clear the mark; you can "
				+ "still tap it yourself, and the button with a struck-through "
				+ "tap arrow under the large card shows the marked cards. On a "
				+ "copy, such as a Clone, "
				+ "Original type shows the copy's own card. The marks a "
				+ "small card can wear are explained in Help under Icons — "
				+ "the small card.",
				"Icons — the small card")
		MINI_LIBRARY:
			return _mini("Library", "Your library is the face-down pile you "
				+ "draw from. The number on it is how many cards are left, and "
				+ "Count library cards writes it on the Situation Bar. On your "
				+ "own library, Your deck lists the whole deck as the duel "
				+ "began, by name; what is left of it is not shown. A "
				+ "player who has to draw from an empty library loses. When "
				+ "you may play its top card, as Temporal Aperture allows, "
				+ "click the pile to play it.",
				"The Dueling Table")
		MINI_HAND:
			var fold := Controls.text("duel_hand")
			return _mini("Your hand", "Your hand holds the cards you can "
				+ "play. Click a card to cast it, or double-click to have its "
				+ "mana paid automatically; you still choose its targets. "
				+ "Right-click a card for its own menu, or hold the right "
				+ "button to lift it to the front. A card with cycling asks "
				+ "whether to cast it or to cycle it."
				+ ("" if fold == Controls.UNBOUND else
					" %s folds a stacked hand window away and back; in a "
					% fold + "private hotseat duel it shows or hides the hand."),
				"Casting spells and the Spell Chain")
		MINI_MANA_POOL:
			return _mini("Mana pool", "Mana you have made but not spent waits "
				+ "here, beside your life register, and pays your costs as you "
				+ "cast. While a spell waits for mana you choose (Choose mana by "
				+ "hand in Options, Shift+click, or a pool whose colors leave "
				+ "you a choice), click a color here or use this "
				+ "menu's Spend 1 mana to pay with it. "
				+ "The pool empties as each step ends, or each phase with the "
				+ "1997 timing option, which mana burn's preset uses. With mana "
				+ "burn on, you lose 1 life for "
				+ "each mana still in it.", "Mana — the fuel of every spell")
		MINI_SHOWCASE:
			var read := Controls.text("duel_read")
			return _mini("Showcase", "The Showcase shows the card you last "
				+ "hovered over, as printed; the small card on the table shows "
				+ "its current power and toughness. Expand text box lets the "
				+ "text area grow over the art when a card's text does not "
				+ "fit. Help for this card... tells what the Help says about "
				+ "the card's abilities. Click the card to read it full "
				+ "screen; Options, Display turns this off."
				+ ("" if read == Controls.UNBOUND else
					" %s brings the card up full-size to read." % read),
				"The Dueling Table")
		MINI_COMBAT_WINDOW:
			return _mini("Combat window", "During combat the attacking "
				+ "creatures, and the creatures blocking them, line up in this "
				+ "window. Minimize shrinks it to an icon just under the "
				+ "Combat Bar so you can see the board underneath; Restore, or a "
				+ "click on that icon, brings it back. An attacker that can't "
				+ "be blocked except by two or more creatures wears a count: "
				+ "needs 2, then 1 of 2.", "Icons — around the table")
		MINI_SPELL_CHAIN:
			# The casting page's own three sentences, read rather than copied.
			return _mini("Spell Chain", _example_text(_page_casting(),
				"Counterspell") + " The newest shows whole, its band saying who "
				+ "put it there; older ones lie under it by name: point at one to "
				+ "lift it and see what it aims at. Repeats show as ×2, ×3."
				+ " Minimize (this menu or the title's ▼) shrinks the chain to "
				+ "its title; click the title or Restore to bring it back. A very "
				+ "long chain tucks its oldest under the title, which counts them.",
				"Casting spells and the Spell Chain")
		MINI_PHASE_BAR:
			return _mini("Phase Bar", "The lower half of the bar is your turn "
				+ "and the upper half your opponent's; the lit icon is the "
				+ "current phase. Click an icon to run to that phase. "
				+ "Right-click it and choose Mark this phase to always stop to "
				+ "put a red Stop there: the duel waits for you at that phase. "
				+ "Help for this phase... explains the one icon.",
				"The Phase Bar — running and stopping")
		MINI_COMBAT_BAR:
			return _mini("Combat Bar", "During an attack the Combat Bar takes "
				+ "the Phase Bar's place: seven icons for the steps of combat, "
				+ "blue when you attack and gold when your opponent does. "
				+ "Running to a step and Stops work on it just as on the Phase "
				+ "Bar. Help for this phase... explains the one icon.",
				"Icons — the Combat Bar")
		MINI_LIFE:
			return _mini("Life register", "Both players normally start at 20 "
				+ "life, and a player whose life reaches 0 or less loses. When "
				+ "a spell asks you to target a player, click that player's "
				+ "life register or use the Target entries on this menu. Flip "
				+ "over to face turns the register round to show the duelist; "
				+ "Flip back to lifepoints turns it back. With Lich in play "
				+ "the register shows the Lich and the number of cards you "
				+ "have in play.", "The Dueling Table")
		MINI_GRAVEYARD:
			return _mini("Graveyard", "Used spells, discarded cards and "
				+ "destroyed permanents go to their owner's graveyard; exile, "
				+ "beside it, is a separate zone. Click either pile, or choose "
				+ "a View entry on this menu, to lay out both players' "
				+ "graveyards, exiled cards and ante. Hover over a card there "
				+ "to read it. While you look, the view lies over the "
				+ "Situation Bar; Done or a click outside closes it and "
				+ "brings the bar back. Cards "
				+ "you may play from there, as Yawgmoth's Will allows, are "
				+ "ringed: click one to play it.",
				"The kinds of card")
	return {}


## `Help for this phase...` on the Phase Bar's (or the Combat Bar's) menu:
## the icon's own line from the Help page that explains it, titled with
## [param title] (the icon's cue card). Those lines are written for the
## player's own turn — the opponent's half of the bar, and the steps of
## the opponent's attack, say so first.
static func mini_phase(bar: int, slot: int, yours: bool, title: String) -> Dictionary:
	var combat := bar == PhaseStops.Bar.COMBAT
	var page := _page_icons_combat_bar() if combat else _page_icons_phase_bar()
	var meaning := ""
	for block in page["blocks"]:
		if String(block.get("kind", "")) == ICONS:
			var entries: Array = block["entries"]
			if slot >= 0 and slot < entries.size():
				meaning = String(entries[slot]["text"])
	if meaning == "":
		return {}
	if not yours:
		meaning = ("The same step in your opponent's attack works the same way "
			+ "for them. In your own attack: " if combat else
			"The same phase in your opponent's turn works the same way for "
			+ "them. In your own turn: ") + meaning
	return _mini(title, meaning, String(page["title"]))


## `Help for this card...` on the Showcase's menu: what the Help says about
## the card shown there — the ability glossary's entries that name the
## card itself (not for a basic land, whose name is a land type every
## page uses), then the ones for the abilities its rules text names
## ([constant MINI_CARD_TERMS]), at most [constant MINI_CARD_MAX] of them.
static func mini_card(card_name: String, rules_text: String, basic := false) -> Dictionary:
	var pairs: Array = []   # [heading, text, page title]
	for page in preload("res://game/help/ability_glossary.gd").pages():
		var blocks: Array = page["blocks"]
		for i in range(0, blocks.size() - 1):
			if String(blocks[i].get("kind", "")) == HEADING \
					and String(blocks[i + 1].get("kind", "")) == TEXT:
				pairs.append([String(blocks[i]["text"]), String(blocks[i + 1]["text"]),
					String(page["title"])])
	var found: Array = []
	if not basic and card_name != "":
		for pair in pairs:
			if _mini_names(pair[0] + "\n" + pair[1], card_name):
				found.append(pair)
	var words := rules_text.to_lower()
	for term in MINI_CARD_TERMS:
		if not _mini_names(words, String(term[0])):
			continue
		for pair in pairs:
			if pair[0] == String(term[1]) and not found.has(pair):
				found.append(pair)
	found = found.slice(0, MINI_CARD_MAX)
	if found.is_empty():
		return _mini(card_name, "The Help has nothing about this card in "
			+ "particular. Its text, in the Showcase, says everything it does.",
			"The parts of a card")
	var lines := PackedStringArray()
	for pair in found:
		lines.append("%s — %s" % [pair[0], pair[1]])
	return _mini(card_name, "\n\n".join(lines), String(found[0][2]))


static func _mini(title: String, text: String, page: String) -> Dictionary:
	return {"title": title, "text": text, "page": page}


## The caption text of the example card [param card_name] on [param page].
static func _example_text(page: Dictionary, card_name: String) -> String:
	for block in page["blocks"]:
		if String(block.get("kind", "")) == CARDS:
			for example in block["examples"]:
				if String(example[0]) == card_name:
					return String(example[2])
	return ""


## Whether [param text] holds [param word] as a whole word (or phrase).
static func _mini_names(text: String, word: String) -> bool:
	var from := 0
	while true:
		var at := text.find(word, from)
		if at < 0:
			return false
		var end := at + word.length()
		if (at == 0 or not _mini_word_char(text[at - 1])) \
				and (end >= text.length() or not _mini_word_char(text[end])):
			return true
		from = at + 1
	return false


static func _mini_word_char(c: String) -> bool:
	return c.to_lower() != c.to_upper() or (c >= "0" and c <= "9")
# --- end 2026-10-13 f-minihelp ---


# --- 2026-12-09: the Help's links and search ---
#
# The owner, 2026-12-09: *"Update the Help pages: also has no search or
# links between pages. Implement."* [QoL] Pure data and pure functions, so
# both are tested without a scene; [HelpScreen] draws them.

## THE LINKS BETWEEN PAGES. Besides every page's own title, and every
## "see <name>" where the name is a page's title or one of its headings,
## these words link where they stand: [phrase, page title or heading].
## A phrase that starts with a small letter links at a sentence's start
## too. Only the first mention of a place on a page links, and a page never
## links to itself ([method link_targets]).
const LINK_PHRASES := [
	["Spell Chain", "Casting spells and the Spell Chain"],
	["Phase Bar", "The Phase Bar — running and stopping"],
	["Combat Bar", "Icons — the Combat Bar"],
	["Deck Builder", "The Deck Builder"],
	["World Magics", "Casting the World Magics"],
	["World Magic", "Casting the World Magics"],
	["Test hands", "Test hands — try a combo at once"],
	["Past Games", "Past Games — watching a duel again"],
	["game records", "Past Games — watching a duel again"],
	["Players window", "Players and your record"],
	["Player record", "Players and your record"],
	["Arcane Ink", "Arcane Ink"],
	["Inkwells", "Arcane Ink"],
	["city list", "The map and the city list"],
	["Campaign Settings", "Campaign Settings"],
	["Ironman", "Ironman"],
	["Handicap", "Handicaps"],
	["deck formats", "Deck formats — the five"],
	["flying", "Flying and reach"],
	["first strike", "First strike"],
	["trample", "Trample"],
	["vigilance", "Vigilance, haste and defender"],
	["haste", "Vigilance, haste and defender"],
	["landwalk", "Landwalk and menace"],
	["menace", "Landwalk and menace"],
	["banding", "Banding when attacking"],
	["protection from", "Protection"],
	["shroud", "Shroud"],
	["regenerate", "Regeneration"],
	["cumulative upkeep", "Cumulative upkeep"],
	["phasing", "Phasing"],
	["phases out", "Phasing"],
	["flanking", "Flanking"],
	["buyback", "Buyback"],
	["echo", "Echo"],
	["cycling", "Cycling"],
	["licid", "Licids"],
	["Sliver", "Slivers"],
	["snow-covered", "Snow lands"],
]


## Where [param name] is in [param pages]: the page with that title, else
## the first page with a heading of that name (the heading its anchor).
## `{}` for none.
static func find_target(pages: Array, name: String) -> Dictionary:
	for i in pages.size():
		if String(pages[i].get("title", "")) == name:
			return {"page": i, "anchor": ""}
	for i in pages.size():
		for block: Dictionary in pages[i].get("blocks", []):
			if String(block.get("kind", "")) == HEADING and String(block.get("text", "")) == name:
				return {"page": i, "anchor": name}
	return {}


## Every phrase that links in [param pages], longest first so a longer
## phrase wins over one inside it: `{phrase, page, anchor, at}`, `at`
## where the link starts inside the phrase (after "see ").
static func link_targets(pages: Array) -> Array:
	var links: Array = []
	var seen := {}
	var add := func(phrase: String, target: Dictionary, at: int) -> void:
		if target.is_empty() or seen.has(phrase):
			return
		seen[phrase] = true
		links.append({"phrase": phrase, "page": int(target["page"]),
			"anchor": String(target["anchor"]), "at": at})
	# [method find_target]'s answers from one walk over the pages (smoothness
	# campaign 2026-12-16, sshell-3): asked for each of some 300 headings, it
	# walked every block of every page each time — 34 ms of every Help
	# opening. The same rows, in the same order.
	var places := _link_places(pages)
	for i in range(1, pages.size()):
		var title := String(pages[i].get("title", ""))
		add.call(title, {"page": i, "anchor": ""}, 0)
		add.call("see " + title, {"page": i, "anchor": ""}, 4)
	for i in range(1, pages.size()):
		for block: Dictionary in pages[i].get("blocks", []):
			if String(block.get("kind", "")) == HEADING:
				var heading := String(block.get("text", ""))
				add.call("see " + heading, _place_of(places, heading), 4)
	for pair in LINK_PHRASES:
		add.call(String(pair[0]), _place_of(places, String(pair[1])), 0)
	links.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a["phrase"]).length() > String(b["phrase"]).length())
	return links


## Every name [method find_target] can answer in [param pages], from one
## walk: `[title -> its first page, heading -> the first page with it]`.
static func _link_places(pages: Array) -> Array:
	var titles := {}
	var headings := {}
	for i in pages.size():
		var title := String(pages[i].get("title", ""))
		if not titles.has(title):
			titles[title] = i
		for block: Dictionary in pages[i].get("blocks", []):
			if String(block.get("kind", "")) == HEADING:
				var text := String(block.get("text", ""))
				if not headings.has(text):
					headings[text] = i
	return [titles, headings]


## [method find_target]'s answer for [param name], read off [param places]
## ([method _link_places]).
static func _place_of(places: Array, name: String) -> Dictionary:
	var titles: Dictionary = places[0]
	var headings: Dictionary = places[1]
	if titles.has(name):
		return {"page": int(titles[name]), "anchor": ""}
	if headings.has(name):
		return {"page": int(headings[name]), "anchor": name}
	return {}


## Where [param phrase] first stands in [param text] as whole words (a
## small first letter matching a capital too); -1 for nowhere.
static func find_phrase(text: String, phrase: String) -> int:
	var best := -1
	var forms := [phrase]
	var first := phrase.substr(0, 1)
	if first != first.to_upper():
		forms.append(first.to_upper() + phrase.substr(1))
	for form: String in forms:
		var from := 0
		while true:
			var at := text.find(form, from)
			if at < 0:
				break
			var end := at + form.length()
			if (at == 0 or not _mini_word_char(text[at - 1])) \
					and (end >= text.length() or not _mini_word_char(text[end])):
				if best < 0 or at < best:
					best = at
				break
			from = at + 1
	return best


## A block's words, as the page shows them: a heading's, a paragraph's, a
## quote's, an icon's name and text, a card example's caption.
static func block_words(block: Dictionary) -> Array[String]:
	var words: Array[String] = []
	match String(block.get("kind", "")):
		HEADING, TEXT, QUOTE:
			words.append(String(block.get("text", "")))
		ICONS:
			for entry: Dictionary in block.get("entries", []):
				words.append(String(entry.get("name", "")))
				words.append(String(entry.get("text", "")))
		CARDS:
			for example: Array in block.get("examples", []):
				for part in example:
					words.append(String(part))
	return words


## The search's fold: small letters without accents, every other sign a
## space, single spaces; an apostrophe joins (Ma'rûf is "maruf").
static func fold(text: String) -> String:
	var out := " " + text.to_lower() + " "
	for accented: String in _FOLD:
		out = out.replace(accented, String(_FOLD[accented]))
	out = out.replace("'", "").replace("’", "")
	for sign: String in _SIGNS:
		out = out.replace(sign, " ")
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out

const _FOLD := {"á": "a", "à": "a", "â": "a", "ä": "a", "ã": "a", "å": "a", "é": "e", "è": "e",
	"ê": "e", "ë": "e", "í": "i", "ì": "i", "î": "i", "ï": "i", "ó": "o", "ò": "o", "ô": "o",
	"ö": "o", "õ": "o", "ú": "u", "ù": "u", "û": "u", "ü": "u", "ç": "c", "ñ": "n", "æ": "ae",
	"œ": "oe", "ß": "ss"}
const _SIGNS := [".", ",", ";", ":", "!", "?", "(", ")", "[", "]", "{", "}", "\"", "“", "”",
	"—", "–", "-", "/", "\\", "…", "·", "+", "=", "*", "&", "%", "#", "|", "<", ">", "\n", "\t"]


## THE SEARCH'S INDEX of [param pages], made once a Help screen: per page
## its title and its words folded, and its words as written (for the
## lines a result shows). The Contents is left out.
static func search_index(pages: Array) -> Array:
	var index: Array = []
	for i in range(1, pages.size()):
		var written: Array[String] = []
		var headings: Array[String] = []
		for block: Dictionary in pages[i].get("blocks", []):
			written.append_array(block_words(block))
			if String(block.get("kind", "")) == HEADING:
				headings.append(String(block.get("text", "")))
		var title := String(pages[i].get("title", ""))
		# Each text's own fold beside it, for the line a result shows
		# ([method _search_line]; bug campaign 2026-12-16, hshell-1); the
		# page's words are those folds run together (the fold of the texts
		# joined: each starts and ends with one space).
		var keys: Array[String] = []
		var key := " "
		for text in written:
			keys.append(fold(text))
			key += keys[-1].substr(1)
		index.append({"page": i, "title": title, "title_key": fold(title),
			"heads_key": fold(" | ".join(headings)), "key": key, "written": written,
			"keys": keys})
	return index


## THE PAGES THAT SAY [param query]: every word of it in the page's title
## or words (a word may be the start of a longer one), best first — the
## page whose title it is, then the title before a heading before the
## words, the whole query before its words, more mentions before fewer,
## then the reading order. Each `{page, title, line}`, the line a short
## piece of the page around the first word.
static func search(index: Array, query: String) -> Array:
	var words := fold(query).strip_edges().split(" ", false)
	if words.is_empty():
		return []
	var whole := " " + " ".join(words)
	# EACH WORD ONCE, its repeats counted (robustness campaign 2026-12-16,
	# rshell-4): a paste repeating a word every page holds walked every
	# page once a repeat — 32,000 letters of "the the …" 4.6 s at each key.
	# A repeat adds its word's score again, as before, so nothing found or
	# its order changes.
	var repeats := _word_repeats(words)
	var distinct := PackedStringArray(repeats.keys())
	var found: Array = []
	for entry: Dictionary in index:
		var title_key := String(entry["title_key"])
		var heads_key := String(entry.get("heads_key", ""))
		var key := String(entry["key"])
		var score := 0
		var all := true
		for word in distinct:
			var in_title := title_key.contains(" " + word)
			var count := mini(key.count(" " + word), 10)
			if not in_title and count == 0:
				all = false
				break
			score += ((20 if in_title else (12 if heads_key.contains(" " + word) else 0)) + count) \
				* int(repeats[word])
		if not all:
			continue
		if title_key.contains(whole):
			score += 100
			# A page's own title typed whole opens that page with Enter, before
			# a title that only holds it ("Combat", not "Icons — the Combat
			# Bar"; bug campaign 2026-12-16, hshell-2).
			if title_key == whole + " ":
				score += 100
		elif key.contains(whole):
			score += 10
		found.append({"page": int(entry["page"]), "title": String(entry["title"]),
			"line": _search_line(entry["written"], distinct, entry.get("keys", []), whole), "score": score})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["score"] > b["score"] if a["score"] != b["score"] else a["page"] < b["page"])
	return found


## [param words] -> how often each is among them, in the order each first
## comes ([method search]).
static func _word_repeats(words: PackedStringArray) -> Dictionary:
	var repeats := {}
	for word in words:
		repeats[word] = int(repeats.get(word, 0)) + 1
	return repeats


## A short piece of [param written] round the first of [param words],
## cut at spaces: from the first text that says them all together, else
## all of them, else any. A word is found as the search finds it, at the
## start of a word of the text's [method fold] ([param keys], each text's
## fold, when the index has them), and the cut is made on the text as
## written ([method _fold_mapped]): "maruf" shows "Ring of Ma'rûf" (bug
## campaign 2026-12-16, hshell-1).
static func _search_line(written: Array, words: PackedStringArray, keys: Array = [], whole := "") -> String:
	# [param whole]: the whole query when [param words] are its distinct
	# words ([method search]); else they are the whole query.
	if whole == "":
		whole = " " + " ".join(words)
	var best := ""
	var best_key := ""
	var rank := 0
	for i in written.size():
		var text := String(written[i])
		var key := String(keys[i]) if i < keys.size() else fold(text)
		var all_words := true
		var any_word := false
		for word in words:
			var has := key.contains(" " + word)
			all_words = all_words and has
			any_word = any_word or has
		# The whole query, then every word, then any; a paragraph before a
		# short heading.
		var here := (6 if key.contains(whole) else (4 if all_words else (2 if any_word else 0)))
		if here > 0 and text.length() >= 60:
			here += 1
		if here > rank:
			best = text
			best_key = key
			rank = here
			if rank == 7:
				break
	if not best.is_empty():
		for word in [whole] + Array(words):
			var found := best_key.find(" " + String(word).strip_edges())
			if found < 0:
				continue
			var written_at: PackedInt32Array = _fold_mapped(best, found + 1)[1]
			var at := written_at[found + 1]
			var text := best
			var from := maxi(0, at - 60)
			var to := mini(text.length(), at + 110)
			if from > 0:
				var space := text.find(" ", from)
				from = space + 1 if space >= 0 and space < at else from
			if to < text.length():
				var space := text.rfind(" ", to)
				to = space if space > at else to
			return ("…" if from > 0 else "") + text.substr(from, to - from).strip_edges() \
				+ ("…" if to < text.length() else "")
	for text: String in written:
		if not text.is_empty():
			return text.substr(0, 140) + ("…" if text.length() > 140 else "")
	return ""


## [method fold] of [param text], and where each of its letters stands in
## [param text]: `[folded, at]`, `at[i]` the written place of the folded
## string's letter `i` (a widened letter's two at the one place). The
## line's cut is made on the written text with it. With [param upto], only
## as far as that folded letter (a line is cut once a keystroke).
static func _fold_mapped(text: String, upto := -1) -> Array:
	var folded := " "
	var at := PackedInt32Array([0])
	for i in text.length():
		if upto >= 0 and at.size() > upto:
			return [folded, at]
		var letter := text[i].to_lower()
		var piece := String(_FOLD.get(letter, letter))
		if letter == "'" or letter == "’":
			piece = ""
		elif letter == " " or _SIGNS.has(letter):
			piece = " "
		for part in piece:
			if part == " " and folded.ends_with(" "):
				continue
			folded += part
			at.append(i)
	if not folded.ends_with(" "):
		folded += " "
		at.append(text.length())
	return [folded, at]
# --- end 2026-12-09 ---
