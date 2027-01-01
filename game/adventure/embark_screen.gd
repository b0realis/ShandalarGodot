class_name EmbarkScreen
extends Control
## EMBARK TO THE WORLD OF SHANDALAR — the new adventure's one screen
## (owner design, 2026-10-22): the hero's face, their name, the figure
## that walks the map, the colour of their magic, their playmat, the card
## packs that join and the difficulty — 1997's own choices — and the
## CAMPAIGN SETTINGS, the modern rules, behind one button (the owner,
## 2026-10-29: *"we just make a button called 'campaign settings' with a
## popup and all modern settings with short explanations there"*; [method
## open_settings]), then `Adventure` or `Leave`. The ADVENTURE PLUGINS are
## behind one button at the foot of the card packs, in a window of their own
## (the owner, 2026-11-10; [PluginsWindow], [method open_plugins]).
##
## THE 1997 GAME ASKED ON THREE SCREENS and 1.3 on five (difficulty,
## colour, the face designer, the name; `RunAdventureSession`); here it is
## one, so every choice is in view while the others are made, and a
## second adventure opens on the first one's hero ([AdventureSetup],
## which holds every choice and turns them into the world's record).
##
## THE GROUND IS THE 1997 PORTRAIT SCREEN'S: `Menu4.pic`, the dark
## scratched field with its dark red veins the faces stood on (imported as
## `adventure_hero_background`), so the panels are dark and the lettering
## light, and the face is chosen with red arrows ([RedArrow]). Without the
## picture the field is the same dark red-brown, flat.
##
## WHAT `Adventure` DOES TODAY: it checks the hero, remembers every choice
## and makes the record the world will be built from — and says so,
## because the world itself is the next piece of M5
## (`docs/adventure-implementation-notes.md`).

signal embarked(record: Dictionary)

const TITLE := "Embark to the world of Shandalar…"
const BACKGROUND_KEY := "adventure_hero_background"
const FLAT := Color8(34, 20, 18)

const PARCHMENT := Color8(236, 222, 196)
const DIM := Color8(176, 160, 136)
const GOLD := Color8(232, 190, 110)
const GARNET := Color8(112, 34, 26)

## The face at twice its 1997 size (137 × 169), the size 1.3 showed the
## finished face on its pedestal (`RunFacemakerFlow`).
const PORTRAIT_SIZE := Vector2(250, 308)
const SYMBOL_CELL := 48
const SYMBOL_SIZE := Vector2(60, 60)
## The board half's own proportions (914 × 400), as the battle-setup
## screen's preview keeps them, so a picture is cropped here as there — at
## its size again since the rules moved into the Campaign Settings
## (2026-10-29; three quarters of it, 240 × 105, while four rules stood
## under it in the column, 2026-10-28).
const PLAYMAT_PREVIEW := Vector2(320, 140)
## The narrowest the three windows go; on the 1280-wide layout each is a
## third of the row.
const PANEL_WIDTH := 370.0

## Each level's plain word in its own ink, from green for a training game
## to red for a hard one ([constant AdventureSetup.DIFFICULTY_WORDS]).
const DIFFICULTY_INKS: Array[Color] = [Color8(150, 214, 126), Color8(222, 208, 118),
	Color8(238, 164, 78), Color8(238, 92, 62)]

## A colour's name in letters that read on the dark field — black's own
## would not, so it is the pale violet of its mana.
const COLOR_INKS := {
	"white": Color8(244, 238, 222), "blue": Color8(120, 168, 238),
	"black": Color8(184, 160, 204), "red": Color8(238, 96, 64),
	"green": Color8(120, 204, 112),
}

var setup := AdventureSetup.new()
## The faces in the order the chooser walks them ([method faces]).
var _faces: Array[Dictionary] = []
## Whether the name follows the face: true while the field holds the
## face's own suggestion or nothing, false once the player types a name.
var _name_follows := true
var _leaving := false
## Whether the player set Ironman on this visit — its button, or a challenge
## code — rather than a difficulty bringing its default ([method
## choose_difficulty], Randomize): kept when the screen is left ([method
## leave]); a default that came with a level is not kept without the level.
var _ironman_chosen := false
## The thread making the world behind the veil ([method _make_world_aside]).
var _worker: Thread
## Whether packs to switch on are built behind the hourglass, on a thread
## ([method embark]; 0.60.15): where the hourglass and the world are made,
## windowed — headless (the tests) on the spot, unless a test says so.
var packs_aside := DisplayServer.get_name() != "headless"
var _popup: Control = null

var _portrait: TextureRect
var _portrait_caption: Label
var _arrows: Array[RedArrow] = []
var _name_edit: LineEdit
var _walker_buttons: Array[Button] = []
var _color_buttons: Array[Button] = []
var _color_name: Label
var _color_flavor: Label
var _color_gifts: Label
var _playmat_color: OptionButton
var _card_rule: OptionButton
## The copy limit's words, on and off, and its tooltip.
## THE CARD RULES, named as the owner named them (2026-10-24), by
## [constant AdventurePlayer.CARD_RULES]; what each does is its tooltip.
const RULE_NAMES := {
	AdventurePlayer.RULE_MEANT: "Adventure limit of cards (as intended in 1997)",
	AdventurePlayer.RULE_SHIPPED: "No limit (as shipped in 1997)",
	AdventurePlayer.RULE_CLASSIC: "Classic MTG rules",
}
const RULE_1997_DECK_TIP := "Deck Builder: three copies per nonbasic card below 59 cards, four from 59. With Tome of Enlightenment: four below 59, unlimited from 59. Both original modes use this check."
const RULE_SMALL_DECK_TIP := "Small decks can play. For a duel only, random basic lands fill a short deck to 30/35/40/40 cards at Apprentice/Magician/Sorcerer/Wizard, counting the ante. Offers still use your saved deck's size."
const RULE_COMMON_TIP := "Basic lands have no copy cap. Card hold, selected packs and regional unlocks still apply."
const RULE_TIPS := {
	AdventurePlayer.RULE_MEANT: "AS INTENDED\nNew shop stock counts active-deck copies only; spare copies do not count. Allowance: one under 40 cards, two at 40–59, three at 60+. Tome of Enlightenment adds one. Existing shelf stock stays.\n\nOrdinary duel rewards use that allowance; non-base cards (pack cards) halve it, rounded down. A 36-card deck gets no random pack card without the Tome; a 40-card deck allows one, minus copies in use. Won ante bypasses this; special treasures and lairs keep their own rules. Paid trades still allow dimmed cards.\n\n" + RULE_1997_DECK_TIP + "\n\n" + RULE_SMALL_DECK_TIP + "\n" + RULE_COMMON_TIP,
	AdventurePlayer.RULE_SHIPPED: "AS SHIPPED\nOwned copies do not block new shop stock or ordinary duel rewards. Paid trades also permit duplicates. This disables offer-copy counting, not every card rule.\n\nNon-base random duel rewards (pack cards) still need at least 40 active-deck cards, or Tome of Enlightenment. Thus a 36-card deck can buy or trade for pack cards, but needs the Tome to win them at random. Won ante bypasses this; special treasures and lairs keep their own rules.\n\n" + RULE_1997_DECK_TIP + "\n\n" + RULE_SMALL_DECK_TIP + "\n" + RULE_COMMON_TIP,
	AdventurePlayer.RULE_CLASSIC: "CLASSIC MTG\nDeck Builder checks four copies per nonbasic card; one for restricted cards, none for banned cards, using the Ban list below. Tome of Enlightenment raises restricted cards to four; banned cards stay banned.\n\nShops, traders and generated rewards count ALL owned copies, including spare cards and other decks. At the limit, no further copy is offered. Won ante is kept even above the limit; owning a card does not make it legal in the deck.\n\nA 36-card deck and a 40-card deck have the same copy allowance. There is no non-base halving or 40-card acquisition gate.\n\n" + RULE_SMALL_DECK_TIP + "\n" + RULE_COMMON_TIP,
}
## THE FINAL BATTLE'S RULE (the owner, 2026-10-27: "A setting at Embark"),
## by [constant AdventurePlayer.LIFE_RULES], named as the owner named them;
## what each does is its tooltip.
var _life_rule: OptionButton
const LIFE_NAMES := {
	AdventurePlayer.LIFE_RELOAD: "Reload allowed",
	AdventurePlayer.LIFE_ONE: "One life",
}
const LIFE_TIPS := {
	AdventurePlayer.LIFE_RELOAD: "Your adventure is saved at Arzakon's door as the final battle begins. Lose it, and loading the adventure puts you back at his door to face him again; every battle lost is written in your record.",
	AdventurePlayer.LIFE_ONE: "One final battle: lose it, or leave or close the game during it, and the adventure is over for good, its save marked failed. No save of it can fight the battle again.",
}
## THE CARD HOLD (the owner, 2026-10-28: "A new Embark setting: card hold —
## '1997 card hold limit' / 'unlimited card hold'"), by [constant
## AdventurePlayer.CARD_HOLDS], named as the owner named them; what each
## does is its tooltip, and the arrival says the one chosen.
var _card_hold: OptionButton
const HOLD_NAMES := {
	AdventurePlayer.HOLD_1997: "1997 card hold limit",
	AdventurePlayer.HOLD_UNLIMITED: "Unlimited card hold",
}
const HOLD_TIPS := {
	AdventurePlayer.HOLD_1997: "Your magic bag holds 500 cards, as in 1997. With it full, a card you win or find is lost, the shops, traders and the wise man give you nothing more, and a dungeon's treasure asks you to leave one of your cards in its place.",
	AdventurePlayer.HOLD_UNLIMITED: "Your magic bag holds any number of cards: no card is ever lost or refused for a full bag. Card-copy rules and pack unlocks still apply.",
}
const HOLD_SUMMARY := {
	AdventurePlayer.HOLD_1997: "Card hold: 500 cards, as in 1997.",
	AdventurePlayer.HOLD_UNLIMITED: "Card hold: unlimited, your magic bag holds any number of cards.",
}
## THE BAN LIST of the Classic MTG rules (the owner, 2026-10-28: "an Embark
## setting (Embark only) with three lists"), by [constant ClassicBans.LISTS],
## named as the owner named them; greyed, its tooltip saying why, unless the
## card rule is the Classic MTG rules, the one rule that reads it.
var _ban_list: OptionButton
var _ban_words: Label
const BAN_NAMES := {
	ClassicBans.OLD: "1998 (the original game's)",
	ClassicBans.BOTH: "1998 + modern",
	ClassicBans.MODERN: "Modern",
}
const BAN_TIPS := {
	ClassicBans.OLD: "The lists of the original game's day: the Classic (Type 1) banned and restricted lists of January 1998, as The Duelist #22 printed them. Banned: Channel, Divine Intervention, Mind Twist and the ante cards. Restricted: Black Lotus, the Moxen, Sol Ring, Black Vise, Berserk, Regrowth, Strip Mine and others; Mana Crypt, Mana Vault and Time Vault are not.",
	ClassicBans.BOTH: "Never looser than either list: a card banned by either the 1998 or included Vintage list is banned, one restricted by either is restricted. Channel, Divine Intervention and Mind Twist are banned; Mana Crypt, Mana Vault, Time Vault and Black Vise are restricted.",
	ClassicBans.MODERN: "The included Vintage lists, for this game's cards; not the Modern format. These lists do not update automatically. Restricted: Black Lotus, the Moxen, Sol Ring, Mana Crypt, Mana Vault, Time Vault, Channel, Demonic Tutor, Strip Mine and others. Banned: the ante cards and seven cards with offensive art or text. Mind Twist, Black Vise and Berserk are free.",
}
const BAN_GREYED := "Only the Classic MTG rules read a ban list: choose them as your card rule to use one."
## [QoL] Broader paid-trader selections, chosen per campaign; off by default.
var _all_trader_cards: CheckBox
const TRADER_BOX := "All cards offered by traders"
const TRADER_TIP := "Town traders, the Nomad's Bazaar and the Diamond Mine can offer the original special cards and dungeon treasures normally withheld from trades. Town categories, Classic bans and copy limits still apply. Selected packs and adventure unlocks still govern regional cards. Shops and free rewards are unchanged."
const TRADER_ON_LINE := "Special cards and treasures can be traded."
const TRADER_OFF_LINE := "Traders keep their original selection."
## THE SIEGES' PACE [ours, the owner's ruling of 2026-10-28 on 1997's
## complaint: "creatures siege towns too much and they cannot explore"], by
## [constant AdventurePlayer.SIEGE_PACES] ([Sieges]); what each does is its
## tooltip, and the arrival says the one chosen. A row of the Campaign
## Settings (it stood under the difficulty until they were made).
var _sieges: OptionButton
const SIEGE_NAMES := {
	AdventurePlayer.SIEGES_1997: "As 1997",
	AdventurePlayer.SIEGES_STEADY: "Steady",
	AdventurePlayer.SIEGES_RARE: "Rare",
	AdventurePlayer.SIEGES_NONE: "None",
}
const SIEGE_TIPS := {
	AdventurePlayer.SIEGES_1997: "The wizards' sieges as in 1997: each comes sooner than the last. Late in the game a town is besieged about every half minute of walking, with a quarter of a minute to lift the siege.",
	AdventurePlayer.SIEGES_STEADY: "A siege about every two minutes of walking, never faster, with about 45 seconds to lift it. 1997's sieges came faster with every one.",
	AdventurePlayer.SIEGES_RARE: "A siege about every four minutes of walking, never faster, with about a minute and a half to lift it.",
	AdventurePlayer.SIEGES_NONE: "The wizards never besiege a town: no town is lost to them and no wizard casts the Spell of Dominion. Your quest is still the five castles and Arzakon.",
}
const SIEGE_SUMMARY := {
	AdventurePlayer.SIEGES_1997: "Sieges: as in 1997, each sooner than the last.",
	AdventurePlayer.SIEGES_STEADY: "Sieges: steady, about one every two minutes of walking.",
	AdventurePlayer.SIEGES_RARE: "Sieges: rare, about one every four minutes of walking.",
	AdventurePlayer.SIEGES_NONE: "Sieges: none, no town is ever besieged.",
}
## THE CREATURES' WAY [ours, the owner's ruling of 2026-10-29], by
## [constant AdventurePlayer.CREATURE_WAYS] ([WorldCreatures]). Notice's
## ranges are the nearest creature's; every other notices the hero at half
## of its own ([method WorldCreatures.notice_range], slots.c 706–708) — the
## tip says so (the 0.50.66 bug campaign, h3-3).
var _creatures: OptionButton
const CREATURE_NAMES := {
	AdventurePlayer.CREATURES_HUNT: "Hunt",
	AdventurePlayer.CREATURES_NOTICE: "Notice",
}
const CREATURE_TIPS := {
	AdventurePlayer.CREATURES_HUNT: "As the 1997 game played: every creature on the map comes at you, every moment, from wherever it is. Only a road outruns the slower ones.",
	AdventurePlayer.CREATURES_NOTICE: "The 1997 game's own design, which it never switched on: a creature wanders its own lands until you come within its range (a tile and a half for a wizard, up to four and a half for a troll or a wyrm, twice that for a few wide-ranging ones; that is for the creature nearest you, the others notice you at half that), then hurries at you. Some are slowed on certain lands: a Merfolk Shaman in black swamps, a Sedge Beast in green forests.",
}
const CREATURE_SUMMARY := {
	AdventurePlayer.CREATURES_HUNT: "Creatures: they hunt you from anywhere, as in 1997.",
	AdventurePlayer.CREATURES_NOTICE: "Creatures: they notice you as you come near.",
}
## THE NOTICE DISTANCE [ours, the owner's ruling of 2026-12-20: *"when
## notice is on lets have additional setting for notice distance so the
## player can decide to use modern or shorter 1997 set distance"*], by
## [constant AdventurePlayer.NOTICE_DISTANCES] ([member
## AdventureSetup.notice_distance], [method WorldCreatures.notice_scale]): a
## list on the Creatures row's own line, beside the Creatures list and shown
## only while it says Notice ([method _show_notice_distance]) — so the window,
## already as tall as a 1280 × 800 screen allows, keeps its height. Its
## tooltip tells both in tiles; the row's line says the one chosen.
var _notice_distance: OptionButton
var _notice_words: Label
const NOTICE_DISTANCE_WORDS := "Notice distance"
const NOTICE_DISTANCE_NAMES := {
	AdventurePlayer.NOTICE_MODERN: "Modern",
	AdventurePlayer.NOTICE_1997: "1997",
}
const NOTICE_DISTANCE_TIPS := {
	AdventurePlayer.NOTICE_MODERN: "Modern (the default): the creature nearest you notices you from a tile and a half away (a wizard) up to four and a half tiles (a troll or a wyrm), twice that for a few wide-ranging ones; the others notice you at half that.",
	AdventurePlayer.NOTICE_1997: "1997: the 1997 game's own reckoning, half the modern reach: the creature nearest you notices you from three quarters of a tile away (a wizard, a step before it meets you) up to two and a quarter tiles (a troll or a wyrm), twice that for a few wide-ranging ones; the others notice you at half that.",
}
## Under Notice at the 1997 distance: the Creatures list's tooltip says the
## ranges are halved, the row's line, the line under the button and the
## arrival say the shorter reach. Modern says what Notice always said.
const NOTICE_1997_TIP := "At the 1997 notice distance every range is half that: three quarters of a tile for a wizard, up to two and a quarter for a troll or a wyrm."
const NOTICE_1997_LINE := "Creatures wander until you are close (1997's reach), then hurry at you."
const NOTICE_1997_SHORT := "Creatures notice at 1997 distance"
const NOTICE_1997_SUMMARY := "Creatures: they notice you only as you come close, at 1997's shorter distance."
## THE DUELS' STARTING LIFE [ours, the owner's ruling of 2026-10-29], by
## [constant AdventurePlayer.LIFE_STARTS].
var _life_start: OptionButton
const START_NAMES := {
	AdventurePlayer.START_LINKS: "Links only",
	AdventurePlayer.START_BASE: "Base 10 + links",
}
const START_TIPS := {
	AdventurePlayer.START_LINKS: "As the 1997 game played: every adventure duel starts with a life for each town or city whose mana you have linked (ten to begin with), and any bonus for the next duel.",
	AdventurePlayer.START_BASE: "The 1997 game's own design, which it never switched on: every adventure duel starts at 10 life, 2 more with Haggler's Coin, 3 with Ring of the Guardian, 5 with Fruit of Sustenance, then a life for each mana link and any bonus for the next duel. A new hero starts duels at 20.",
}
const START_SUMMARY := {
	AdventurePlayer.START_LINKS: "Starting life: a life for each mana link, as in 1997.",
	AdventurePlayer.START_BASE: "Starting life: 10, and the World Magics' bonuses, before your mana links.",
}
## NEGATIVE LIFE IS SURVIVABLE [ours, the owner's ruling of 2026-11-13 on
## issue #13: "Add this setting to campaign settings and explain it!"]: a box
## ([member AdventurePlayer.life_checked_at_phase_end]), the 1997 rule of
## Options → Rules ([RulesOptions], `life_checked_at_phase_end`) for every
## duel of the adventure.
var _negative_life: CheckBox
## THE LINES NAME THE DUNGEONS (the owner, 2027-01-01, after GitHub issue
## #47): a player whose Spirit Link creature ends a duel finds the life
## missing in the next room, and the setting that decides it says so where
## it is read, not only when it is hovered.
const NEGATIVE_LIFE_BOX := "Negative life is survivable"
const NEGATIVE_LIFE_TIP := "The 1997 rule, in every duel of this adventure: a duelist at 0 life or less loses only when the phase ends, and lives on if they gain life back before then. It matters most in dungeons, where your life goes on from room to room: life gained from the blow that ends a duel, such as Spirit Link's, is kept for the next room only with this rule. Unticked, the Rules in Options decide, as for every other duel; by default 0 life loses at once, and the duel is over before such a gain. Poison counters are not affected."
const NEGATIVE_LIFE_ON_LINE := "Life is checked as a phase ends. In dungeons a last blow's Spirit Link counts."
const NEGATIVE_LIFE_OFF_LINE := "Rules in Options decide. In dungeons a last blow's Spirit Link may not count."
const NEGATIVE_LIFE_SUMMARY := "Negative life is survivable: life at 0 or less loses only as the phase ends, as in 1997, and life gained from a duel's last blow is kept for the next dungeon room."
const NEGATIVE_LIFE_SHORT := "Negative life survivable"
## MULLIGAN ANY HAND [ours, the owner's ruling of 2026-12-02 on issue #18]: a
## box ([member AdventurePlayer.mulligan_any_hand]), Magic Battle's opening
## in every duel of the adventure instead of 1997's mulligan.
var _mulligan: CheckBox
const MULLIGAN_BOX := "Mulligan any hand"
const MULLIGAN_TIP := "Ticked, every duel of this adventure opens as a Magic Battle does: you and your opponent may each throw back any opening hand and draw again, one card fewer each time, as often as you like. Unticked, the 1997 rule: one free redraw of seven cards, for a hand with no land or nothing but land, or for any hand once your opponent throws back such a hand of its own; your opponent redraws on its own."
const MULLIGAN_ON_LINE := "Any opening hand may be redrawn, one card fewer each time."
const MULLIGAN_OFF_LINE := "One free redraw if either hand has no land or all land, as in 1997."
const MULLIGAN_SUMMARY := "Mulligan any hand: an opening hand may be redrawn, one card fewer each time."
const MULLIGAN_BARRED_SUMMARY := "Mulligan any hand: the creatures may redraw any opening hand; you keep yours (your handicap: no mulligans)."
const MULLIGAN_SHORT := "Mulligan any hand"
## SEE A BORROWED DECK [ours, the owner's ruling of 2027-01-01 on GitHub
## issue #59]: a box beside the mulligan's, the other question of a duel's
## opening; ticked for a new adventure, unticked by As 1997 ([member
## AdventurePlayer.borrowed_deck_hidden]). The row's line says it too when
## it is off.
var _borrowed: CheckBox
const BORROWED_BOX := "See a borrowed deck"
const BORROWED_TIP := "Some creatures say \"Why don't you try this deck!\" and have you play a deck of theirs instead of your own. Ticked, you may look through it as through your own: Your deck in the opening window, or a right click on your library. Unticked, you play it unseen, as in 1997. Your own decks can always be looked through."
const MULLIGAN_ON_UNSEEN_LINE := "Any hand may be redrawn. A borrowed deck is played unseen."
const MULLIGAN_OFF_UNSEEN_LINE := "The 1997 mulligan. A borrowed deck is played unseen."
const BORROWED_SUMMARY := "A borrowed deck is played unseen, as in 1997."
const BORROWED_SHORT := "Borrowed decks unseen"
## RANDOM QUEST SPELL [ours, the owner's word of 2026-12-04: *"keep random
## quest spell picker on/off (with off default)"*]: a box ([member
## AdventurePlayer.random_quest_spell]); ticked, a card quest's card is
## drawn at random ([method Quests.draw_card_for_quest]) instead of picked
## ([QuestCardPane]). As 1997 ticks it: 1997 chose the card itself, unasked
## (the first that fit in its own order, `FindDeckSlotForQuestColorAndType`,
## adventureWorldUi.c 428–451) — the hero had no say, as here.
var _quest_spell: CheckBox
const QUEST_SPELL_BOX := "Random quest spell"
const QUEST_SPELL_TIP := "Ticked, when a quest asks you to bring a card of a color and kind, the keeper's town offers Give a random spell: one of your cards that fit is drawn at random, in a deck or not, each copy as likely as any other, and given at once; a short reel of the cards shows which. As in 1997, you do not choose; the 1997 game took such a card itself as you arrived. Unticked, you choose the card to give from a list, or keep them all for now."
const QUEST_SPELL_ON_LINE := "A card quest's card is drawn at random from all that fit."
const QUEST_SPELL_OFF_LINE := "You choose which card a card quest takes."
const QUEST_SPELL_SUMMARY := "Random quest spell: a card quest's card is drawn at random from all that fit."
const QUEST_SPELL_SHORT := "Random quest spell"
## FOOD ON OR OFF [ours, the owner's word of 2026-12-24: *"food mechanic
## on/off … on default … because some players perceive this food of 1997
## game as grind"*]: a box, ticked for a new adventure and by As 1997;
## unticked, [member AdventureSetup.food_off].
var _food: CheckBox
const FOOD_BOX := "Your hero needs food"
const FOOD_TIP := "Ticked, food works as in 1997: your hero eats on the march, and with none left walks slower. Unticked, your hero never eats: the food you set out with stays, and you never walk slower for want of it. Towns still sell food, and you may still be given some, but you need none."
const FOOD_ON_LINE := "Your hero eats on the march and walks slower with no food left, as in 1997."
const FOOD_OFF_LINE := "Your hero never eats: food is never used up and never slows you."
const FOOD_OFF_SUMMARY := "No food needed: your hero never eats and never walks slower for want of food."
const FOOD_OFF_SHORT := "No food needed"
## THE ASCETIC HERO [ours, the owner's ruling of 2026-10-29]: a box beside
## the food's, on its row (the window holds no row more at 1280 × 800), read
## only while the hero needs food — greyed else, its tick kept.
var _ascetic: CheckBox
const ASCETIC_BOX := "Ascetic hero: eats half as much"
const ASCETIC_TIP := "Your hero eats half as much: food lasts twice as long. Fruit of Sustenance still gives its food in the forests; with none left you still walk slower."
const ASCETIC_ON_LINE := "Your hero eats half as much: food lasts twice as long."
const ASCETIC_SUMMARY := "Ascetic hero: your food lasts twice as long."
const ASCETIC_GREYED := "Used only while your hero needs food: there is nothing to halve."
## THE ROWS' PLAIN LINES, always shown under each choice in the Campaign
## Settings (the owner, 2026-10-29: "all modern settings with short
## explanations there") — what the one chosen does, in a line; the
## tooltips say it whole.
const LIFE_LINES := {
	AdventurePlayer.LIFE_RELOAD: "Lose to Arzakon and you face him again from his door.",
	AdventurePlayer.LIFE_ONE: "Lose the final battle and the adventure is over for good.",
}
const RULE_LINES := {
	AdventurePlayer.RULE_MEANT: "Shops count active-deck copies; duel rewards also keep original set restrictions.",
	AdventurePlayer.RULE_SHIPPED: "Copies owned do not block offers; original reward restrictions remain.",
	AdventurePlayer.RULE_CLASSIC: "Four copies owned, one restricted, none banned; basic lands unlimited.",
}
const BAN_LINES := {
	ClassicBans.OLD: "The Classic lists of January 1998, the original game's day.",
	ClassicBans.BOTH: "Uses the stricter of the 1998 and included Vintage lists.",
	ClassicBans.MODERN: "The included Vintage lists, for this game's cards; not the Modern format. These lists do not update automatically.",
}
const BAN_GREYED_LINE := "Read only under the Classic MTG rules."
const HOLD_LINES := {
	AdventurePlayer.HOLD_1997: "Your magic bag holds 500 cards; a card won with it full is lost.",
	AdventurePlayer.HOLD_UNLIMITED: "Your magic bag holds any number of cards.",
}
const SIEGE_LINES := {
	AdventurePlayer.SIEGES_1997: "Each siege comes sooner than the last, as in 1997.",
	AdventurePlayer.SIEGES_STEADY: "A siege about every two minutes of walking, never faster.",
	AdventurePlayer.SIEGES_RARE: "A siege about every four minutes of walking.",
	AdventurePlayer.SIEGES_NONE: "No town is ever besieged and no wizard casts Dominion.",
}
const CREATURE_LINES := {
	AdventurePlayer.CREATURES_HUNT: "Every creature comes at you from wherever it is, as in 1997.",
	AdventurePlayer.CREATURES_NOTICE: "Creatures wander until you come near, then hurry at you.",
}
const START_LINES := {
	AdventurePlayer.START_LINKS: "Each duel starts with a life for each of your mana links.",
	AdventurePlayer.START_BASE: "Each duel starts at 10, more with three World Magics, plus links.",
}
## THE LINE UNDER THE BUTTON's words ([method settings_line]).
const SIEGE_SHORT := {
	AdventurePlayer.SIEGES_1997: "Sieges as 1997",
	AdventurePlayer.SIEGES_STEADY: "Steady sieges",
	AdventurePlayer.SIEGES_RARE: "Rare sieges",
	AdventurePlayer.SIEGES_NONE: "No sieges",
}
const CREATURE_SHORT := {
	AdventurePlayer.CREATURES_HUNT: "Creatures hunt",
	AdventurePlayer.CREATURES_NOTICE: "Creatures notice",
}
const LIFE_SHORT := {
	AdventurePlayer.LIFE_RELOAD: "Reload allowed",
	AdventurePlayer.LIFE_ONE: "One life",
}
const RULE_SHORT := {
	AdventurePlayer.RULE_SHIPPED: "Copies not counted",
	AdventurePlayer.RULE_CLASSIC: "Classic MTG rules",
}
const START_SHORT := "Base 10 life"
const ASCETIC_SHORT := "Ascetic hero"
const HOLD_SHORT := "Unlimited card hold"
const SETTINGS_TIP := "The campaign's modern settings: open them to read and change each."
## The Campaign Settings: the veil, its window, the button that opens it,
## the line under it, each row's plain line (by its choice's name) and the
## window's two buttons.
var _settings: Control
var _settings_dialog: OriginalDialog
var settings_button: Button
var _settings_summary: Label
## THE LINE'S ROW: the red "Ironman" word ([member _ironman_tag], while
## Ironman is chosen) and the line after it, centred as one ([method
## _fit_summary]). A plain Control, so the line's length never widens the
## column.
var _summary_row: Control
var _ironman_tag: Label
## THE HANDICAP BUTTON (the owner, 2026-12-06: "another button below
## campaign setting called "Handicap" - player side only!") — beside
## Campaign Settings on its row, the column holding no row more without
## the skin —, its line of what is chosen under the settings' line, and its
## window ([HandicapWindow], made with the screen, hidden).
var handicap_button: Button
var _handicap_line: Label
var _handicaps: HandicapWindow
const HANDICAP_BUTTON := "Handicap..."
const HANDICAP_TIP := "Rules you set on yourself for this adventure: they bind only your deck, your opening hand and your own trade at a Nomad's Bazaar, never the wizards' and creatures' decks. A challenge code there shares them with your world seed."
var _lines := {}
var _as_1997: Button
var _done: Button
var _playmat_type: OptionButton
var _playmat_preview: Control
var _difficulty_buttons: Array[Button] = []
var _difficulty_word: Label
var _difficulty_note: Label
## THE CARD PACKS' BOXES, one for each pack the adventure offers
## ([method AdventureSetup.offered_packs]: every installed pack, Pack 1
## never). Every one can be ticked, all at once (0.60.14, the owner's pack
## rulings of 2026-11-03: "All of 2–9 at once"; before it, Pack 2 alone).
var _pack_checks: Dictionary = {}
var _packs_about: Label
## THE ADVENTURE PLUGINS (2026-11-10): the one button under the packs, the
## words naming the plugins a pack unticked took with it, the frame they
## were said in ([method _say_plugins]) and the window (made when first
## opened).
var plugins_button: Button
var _plugins_words := ""
var _plugins_window: PluginsWindow
var _plugins_note_frame := -1
var _seed_edit: LineEdit
## The walking figure: its preview on the portrait, the six part swatches
## and the popup a swatch opens ([HeroColors]).
var _figure_preview: FigurePreview
var _figure_swatches: Array[Button] = []
var _figure_popup: PopupPanel
var _seed_row: Control
## The bottom strip: `Leave`, the seed and `Adventure`.
var _bar: HBoxContainer
## While the world is made: the strip's hourglass and words, the stars, and
## how long they have shown ([method show_generating]).
var _wait: HBoxContainer
var _wait_stars: Label
var _wait_time := 0.0
var _note: Label
var adventure_button: Button
var leave_button: Button
var randomize_button: Button
## IRONMAN'S TOGGLE, between Randomize and Adventure (the owner, 2026-12-05:
## "a small ironman option toggle button besides the Adventure button";
## then "Lets go with small red ironman logo anyway - it is the narrowest
## option"): a square stone button wearing a small red figure, drawn here
## ([method ironman_icon]) — ours, a plain pictogram, not a trademark's
## mark; bright while on, faint while off. [method choose_ironman].
var ironman_button: Button
const IRONMAN_RED := Color8(212, 24, 24)
## The figure while Ironman is off.
const IRONMAN_FAINT := Color(1, 1, 1, 0.38)
const IRONMAN_SIZE := Vector2(46, 46)
const IRONMAN_ICON := 30
static var _ironman_icon: ImageTexture
const IRONMAN_TIP_ON := "Ironman is ON: one save, written as you go — no save slots, no Quickslot. Leave or close the game during a duel and that duel is lost. Lose the adventure and its save is deleted, and your hero goes to the Hall of Fame's fallen list. The final battle is One life. Click to turn it off."
## The word "Ironman" at the head of the line under Campaign Settings while it
## is chosen (the owner, 2026-12-06: "Yes go"), a red that reads on the dark.
const IRONMAN_WORD := "Ironman"
const IRONMAN_INK := Color8(236, 70, 56)
const IRONMAN_TIP_OFF := "Ironman is off: save where you like, load any save. Click to play Ironman: one save, a duel cannot be fought again, and losing the adventure deletes its save. On by default at Wizard."


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	setup = AdventureSetup.restore(_installed_packs())
	_faces = faces()
	if PortraitLibrary.texture(setup.portrait) == null:
		setup.portrait = String(_faces[0]["id"]) if not _faces.is_empty() else ""
	if setup.player_name == "":
		setup.player_name = AdventureSetup.suggested_name(setup.portrait)
	_name_follows = setup.player_name == AdventureSetup.suggested_name(setup.portrait)
	# A NEW WORLD'S SEED FROM THE CLOCK, as the 1997 game seeded its dice,
	# written as the time of day (the owner, 2026-10-22): filled in each time
	# the screen opens, never remembered.
	if setup.seed_text == "":
		setup.seed_text = AdventureSetup.time_seed_text()
	_build()
	_show_all()
	var music := get_node_or_null(^"/root/ShellMusic")
	if music != null:
		music.call(&"play")
	if _arrows.size() == 2 and not _arrows[1].disabled:
		_arrows[1].grab_focus()
	else:
		adventure_button.grab_focus()


## THE FACES IN CHOOSER ORDER: the fourteen 1997 heroes first, in the
## order the original stood them on their pedestals, then every other
## face the game has — the rogues, a face made in 1.3's designer, the
## player's own, ours — as the battle-setup screen lists them.
static func faces() -> Array[Dictionary]:
	var all := PortraitLibrary.all()
	var out: Array[Dictionary] = []
	for row in AdventureSetup.HEROES:
		for face in all:
			if face["id"] == row["id"]:
				out.append(face)
	for face in all:
		if AdventureSetup.hero(String(face["id"])).is_empty():
			out.append(face)
	return out


func _card_packs() -> Node:
	return get_node_or_null(^"/root/CardPacks")


func _installed_packs() -> Array[String]:
	var packs := _card_packs()
	return packs.available_ids() if packs != null else ([] as Array[String])


# ---------------------------------------------------------------- build --

func _build() -> void:
	var art := GameSkin.texture(BACKGROUND_KEY)
	if art != null:
		var ground := TextureRect.new()
		ground.name = "Ground"
		ground.texture = art
		ground.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ground.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		ground.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(ground)
	else:
		var flat := ColorRect.new()
		flat.name = "Ground"
		flat.color = FLAT
		flat.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(flat)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	margin.add_child(page)

	var title := _heading(TITLE, 40)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(title)

	# THE COLUMNS SCROLL, THE BUTTONS DO NOT — the battle-setup screen's
	# rule: a short window loses neither `Leave` nor `Adventure`.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = true
	page.add_child(scroll)
	# THREE WINDOWS OF ONE SIZE, LINED UP (the owner, 2026-10-22: *"these
	# sub windows should be the same size! And aligned."*): each takes an
	# equal share of the width and the whole height down to the buttons,
	# so their headings sit on one line and their edges meet the edges of
	# `Leave` and `Adventure`. In a window too small for them they keep
	# one width each and the row scrolls.
	var columns := HBoxContainer.new()
	columns.name = "Columns"
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 16)
	scroll.add_child(columns)
	var panels: Array[Control] = [_panel(_build_hero(), "HeroPanel"),
		_panel(_build_magic(), "MagicPanel"), _panel(_build_journey(), "JourneyPanel")]
	# One floor for all three: the widest one's own, so a window whose
	# contents want more than a third never ends up wider than the others.
	# Measured once they are in the tree, in the fonts they wear there (an
	# Export MPN button measured outside it came out 4 px short on CI).
	for panel in panels:
		columns.add_child(panel)
	var widest := PANEL_WIDTH
	for panel in panels:
		widest = maxf(widest, panel.get_combined_minimum_size().x)
	for panel in panels:
		panel.custom_minimum_size.x = widest

	page.add_child(_build_buttons())
	# The Campaign Settings' window, over everything, shown by its button;
	# the Handicap window beside it, hidden too.
	add_child(_build_settings())
	_handicaps = HandicapWindow.create(setup, [])
	_handicaps.changed.connect(_show_handicaps)
	# A challenge code used: its seed, color, difficulty and Ironman shown too.
	_handicaps.challenge_taken.connect(func() -> void:
		_show_all()
		_show_handicaps())
	_handicaps.code_taken.connect(func() -> void: _ironman_chosen = true)
	_handicaps.closed.connect(func() -> void:
		if handicap_button != null and handicap_button.is_inside_tree():
			handicap_button.grab_focus())
	add_child(_handicaps)


func _build_hero() -> Control:
	var box := _column("Your hero")
	var frame := PanelContainer.new()
	var well := StyleBoxFlat.new()
	well.bg_color = Color(0, 0, 0, 0.45)
	well.border_color = GOLD.darkened(0.35)
	well.set_border_width_all(2)
	well.set_corner_radius_all(4)
	well.set_content_margin_all(4)
	frame.add_theme_stylebox_override("panel", well)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_portrait = TextureRect.new()
	_portrait.name = "Portrait"
	_portrait.custom_minimum_size = PORTRAIT_SIZE
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.tooltip_text = "Your face in every adventure duel. Your own pictures go in %s" \
		% PortraitLibrary.ensure_folder()
	frame.add_child(_portrait)
	# The face's name on a band across its foot.
	_portrait_caption = _text("", 15)
	_portrait_caption.name = "FaceName"
	_portrait_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_portrait_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_portrait_caption.clip_text = true
	var band := StyleBoxFlat.new()
	band.bg_color = Color(0.04, 0.02, 0.02, 0.72)
	band.set_content_margin_all(2)
	_portrait_caption.add_theme_stylebox_override("normal", band)
	_portrait.add_child(_portrait_caption)
	_portrait_caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_portrait_caption.offset_top = -24

	# THE RED ARROWS BESIDE THE FACE (the owner, 2026-10-22: *"move the red
	# arrows to each side of portrait. And you gain vertical space"*).
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	var back := RedArrow.new(-1, 38.0)
	back.name = "PreviousFace"
	back.tooltip_text = "The face before."
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(step_face.bind(-1))
	row.add_child(back)
	row.add_child(frame)
	var forward := RedArrow.new(1, 38.0)
	forward.name = "NextFace"
	forward.tooltip_text = "The face after."
	forward.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	forward.pressed.connect(step_face.bind(1))
	row.add_child(forward)
	_arrows = [back, forward]
	box.add_child(row)

	box.add_child(_label("Name"))
	_name_edit = LineEdit.new()
	_name_edit.name = "HeroName"
	_name_edit.max_length = AdventureSetup.NAME_MAX
	_name_edit.placeholder_text = "Your hero's name"
	_name_edit.tooltip_text = "Up to %d characters. A 1997 hero comes with their own name; type yours over it." \
		% AdventureSetup.NAME_MAX
	_name_edit.text_changed.connect(_on_name_changed)
	_name_edit.text_submitted.connect(func(_text: String) -> void: embark())
	box.add_child(_name_edit)
	_note = _text("", 14)
	_note.name = "Note"
	_note.add_theme_color_override("font_color", Color8(240, 120, 96))
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.visible = false
	box.add_child(_note)

	box.add_child(_label("On the map"))
	var walkers := HBoxContainer.new()
	walkers.alignment = BoxContainer.ALIGNMENT_CENTER
	walkers.add_theme_constant_override("separation", 6)
	var group := ButtonGroup.new()
	for i in AdventureSetup.WALKERS.size():
		var button := _toggle(AdventureSetup.WALKER_LABELS[i], Vector2(96, 34), 16, group)
		button.name = "Walker" + AdventureSetup.WALKER_LABELS[i]
		button.tooltip_text = [
			"The man who walks the world map.",
			"The woman who walks the world map.",
			"One of the two, drawn when the world is made."][i]
		button.pressed.connect(choose_walker.bind(AdventureSetup.WALKERS[i]))
		walkers.add_child(button)
		_walker_buttons.append(button)
	box.add_child(walkers)
	# THE FIGURE'S COLOURS (the owner, 2026-10-22): a swatch a part, each
	# opening the part's colours, and 1997 for the old game's own figure.
	var dress := HBoxContainer.new()
	dress.name = "FigureColors"
	dress.alignment = BoxContainer.ALIGNMENT_CENTER
	dress.add_theme_constant_override("separation", 4)
	for i in HeroColors.PARTS.size():
		var swatch := Button.new()
		swatch.name = "Figure" + HeroColors.PART_NAMES[i]
		swatch.text = HeroColors.PART_NAMES[i]
		swatch.custom_minimum_size = Vector2(46, 28)
		swatch.add_theme_font_size_override("font_size", 11)
		swatch.focus_mode = Control.FOCUS_ALL
		swatch.pressed.connect(open_figure_colors.bind(i))
		dress.add_child(swatch)
		_figure_swatches.append(swatch)
	var original := UiChrome.menu_button("1997", Vector2(62, 28), 13)
	original.name = "FigureOriginal"
	original.tooltip_text = "The figure in the 1997 game's own colors."
	original.pressed.connect(reset_figure_colors)
	dress.add_child(original)
	box.add_child(dress)
	# The hero as they will walk the map, under their colours (the owner,
	# 2026-10-22: *"move mini figurine preview below the color choices"*).
	_figure_preview = FigurePreview.new()
	_figure_preview.name = "FigurePreview"
	_figure_preview.custom_minimum_size = Vector2(96, 74)
	_figure_preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_figure_preview)
	return box


func _build_magic() -> Control:
	var box := _column("Your magic")
	var symbols := HBoxContainer.new()
	symbols.alignment = BoxContainer.ALIGNMENT_CENTER
	symbols.add_theme_constant_override("separation", 4)
	var group := ButtonGroup.new()
	for row in AdventureSetup.COLORS:
		var button := _symbol_button(row, group)
		symbols.add_child(button)
		_color_buttons.append(button)
	box.add_child(symbols)
	_color_name = _heading("", 34)
	_color_name.name = "ColorName"
	_color_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_color_name)
	_color_flavor = _text("", 16)
	_color_flavor.name = "ColorFlavor"
	_color_flavor.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_color_flavor.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_color_flavor.custom_minimum_size.y = 46
	box.add_child(_color_flavor)
	_color_gifts = _text("", 14)
	_color_gifts.name = "ColorGifts"
	_color_gifts.add_theme_color_override("font_color", GOLD)
	_color_gifts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_color_gifts.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_color_gifts)

	box.add_child(HSeparator.new())
	box.add_child(_heading("Your playmat", 22))
	var pickers := HBoxContainer.new()
	pickers.add_theme_constant_override("separation", 8)
	_playmat_color = OptionButton.new()
	_playmat_color.name = "PlaymatColor"
	_playmat_color.add_item("Your color")
	_playmat_color.set_item_metadata(0, "")
	for row in AdventureSetup.COLORS:
		_playmat_color.add_item(String(row["name"]))
		_playmat_color.set_item_metadata(_playmat_color.item_count - 1, String(row["key"]))
	_playmat_color.tooltip_text = "The color of your half of the table in adventure duels."
	_playmat_color.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_playmat_color.item_selected.connect(func(index: int) -> void:
		setup.playmat_color = String(_playmat_color.get_item_metadata(index))
		_show_playmat())
	pickers.add_child(_playmat_color)
	_playmat_type = OptionButton.new()
	_playmat_type.name = "PlaymatStyle"
	_playmat_type.add_item(AdventureSetup.RANDOM_TYPE)
	for entry in DuelOptions.TERRITORY_TYPES:
		_playmat_type.add_item(String(entry["label"]))
	_playmat_type.tooltip_text = "Which of the color's three grounds. Random: one of them, drawn when the world is made, as in 1997 (the picture shows one of the three)."
	_playmat_type.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_playmat_type.item_selected.connect(func(index: int) -> void:
		setup.playmat_type = _playmat_type.get_item_text(index)
		_show_playmat())
	pickers.add_child(_playmat_type)
	box.add_child(pickers)
	var well := PanelContainer.new()
	var edge := StyleBoxFlat.new()
	edge.bg_color = Color(0, 0, 0, 0.5)
	edge.border_color = GOLD.darkened(0.35)
	edge.set_border_width_all(2)
	edge.set_content_margin_all(2)
	well.add_theme_stylebox_override("panel", edge)
	well.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_playmat_preview = Control.new()
	_playmat_preview.name = "PlaymatPreview"
	_playmat_preview.custom_minimum_size = PLAYMAT_PREVIEW
	_playmat_preview.clip_contents = true
	well.add_child(_playmat_preview)
	box.add_child(well)
	# THE CAMPAIGN SETTINGS, under the playmat (the owner's ruling of
	# 2026-10-29): the modern rules — the four that stood here under "Your
	# rules", the sieges' pace, the creatures' way, the starting life, the
	# ascetic hero — behind one button, the Embark's own, and under it a
	# line of what is chosen (the whole in its tooltip).
	box.add_child(HSeparator.new())
	# The Handicap button beside it, on the same row (the column has no room
	# for a row more without the 1997 skin's lettering — its fall-back face
	# is taller), its own line under the settings' line.
	var buttons := HBoxContainer.new()
	buttons.name = "SettingsButtons"
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 10)
	settings_button = UiChrome.menu_button(SETTINGS_BUTTON, Vector2(206, 40), 17)
	settings_button.name = "CampaignSettings"
	settings_button.pressed.connect(open_settings)
	buttons.add_child(settings_button)
	handicap_button = UiChrome.menu_button(HANDICAP_BUTTON, Vector2(124, 40), 17)
	handicap_button.name = "Handicap"
	handicap_button.pressed.connect(open_handicaps)
	buttons.add_child(handicap_button)
	box.add_child(buttons)
	_settings_summary = _text("", 14)
	_settings_summary.name = "CampaignSummary"
	_settings_summary.add_theme_color_override("font_color", DIM)
	_settings_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_settings_summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_settings_summary.clip_text = true
	_settings_summary.mouse_filter = Control.MOUSE_FILTER_PASS
	_ironman_tag = _text(IRONMAN_WORD, 14)
	_ironman_tag.name = "IronmanTag"
	_ironman_tag.add_theme_color_override("font_color", IRONMAN_INK)
	_ironman_tag.mouse_filter = Control.MOUSE_FILTER_PASS
	_ironman_tag.visible = false
	_summary_row = Control.new()
	_summary_row.name = "CampaignSummaryRow"
	_summary_row.mouse_filter = Control.MOUSE_FILTER_PASS
	_summary_row.custom_minimum_size.y = _settings_summary.get_minimum_size().y
	_summary_row.add_child(_ironman_tag)
	_summary_row.add_child(_settings_summary)
	_summary_row.resized.connect(_fit_summary)
	box.add_child(_summary_row)
	_handicap_line = _text("", 14)
	_handicap_line.name = "HandicapSummary"
	_handicap_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_handicap_line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_handicap_line.clip_text = true
	_handicap_line.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(_handicap_line)
	_show_handicaps()
	return box


func _build_journey() -> Control:
	var box := _column("Difficulty")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	var group := ButtonGroup.new()
	for i in AdventureSetup.DIFFICULTIES.size():
		var button := _toggle(AdventureSetup.DIFFICULTIES[i], Vector2(170, 36), 17, group)
		button.name = "Difficulty" + AdventureSetup.DIFFICULTIES[i]
		button.tooltip_text = "%s: %s." % [AdventureSetup.DIFFICULTIES[i],
			AdventureSetup.difficulty_phrase(i)]
		button.pressed.connect(choose_difficulty.bind(i))
		grid.add_child(button)
		_difficulty_buttons.append(button)
	box.add_child(grid)
	_difficulty_word = _heading("", 22)
	_difficulty_word.name = "DifficultyWord"
	box.add_child(_difficulty_word)
	_difficulty_note = _text("", 14)
	_difficulty_note.name = "DifficultyNote"
	_difficulty_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_difficulty_note)

	box.add_child(HSeparator.new())
	var installed := AdventureSetup.offered_packs(_installed_packs())
	# The heading with All and None beside it, a row saved for the list: it
	# keeps the column within the screen's height without the skin's
	# smaller lettering too (eight packs, 1280 × 800).
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	var heading := _heading("Card packs", 22)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	if not installed.is_empty():
		for label in ["All", "None"]:
			var button := UiChrome.menu_button(label, Vector2(72, 28), 14)
			button.name = "Packs" + label
			button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			button.pressed.connect(choose_all_packs.bind(label == "All"))
			header.add_child(button)
	box.add_child(header)
	_packs_about = _text("", 13)
	_packs_about.name = "PacksAbout"
	_packs_about.add_theme_color_override("font_color", DIM)
	_packs_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_packs_about)
	if installed.is_empty():
		var none := _text(no_packs_words(not _installed_packs().is_empty()), 14)
		none.name = "NoPacks"
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(none)
	else:
		var list := VBoxContainer.new()
		list.name = "Packs"
		list.add_theme_constant_override("separation", 0)
		var packs := _card_packs()
		# A row a pack, three pixels closer than the theme's own (the adventure
		# plugins' button under them, 2026-11-10): nine packs and the button
		# keep the column within 1280 × 800 without the skin's lettering too.
		var row_face := StyleBoxEmpty.new()
		row_face.set_content_margin_all(4)
		row_face.content_margin_top = PACK_ROW_MARGIN
		row_face.content_margin_bottom = PACK_ROW_MARGIN
		for id in installed:
			var info: Dictionary = packs.info(id)
			var check := CheckBox.new()
			for state in ["normal", "pressed", "hover", "hover_pressed", "disabled"]:
				check.add_theme_stylebox_override(state, row_face)
			check.name = "Pack_" + id
			check.text = "%s · %s" % [packs.label_for(id), String(info.get("name", id))]
			check.tooltip_text = "%s\nVersion %s" % [String(info.get("description", "")),
				String(info.get("version", "?"))]
			check.add_theme_color_override("font_color", PARCHMENT)
			check.add_theme_color_override("font_hover_color", GOLD)
			check.add_theme_color_override("font_pressed_color", PARCHMENT)
			check.add_theme_color_override("font_hover_pressed_color", GOLD)
			check.add_theme_font_size_override("font_size", 15)
			check.add_theme_icon_override("checked", UiChrome.check_icon(true))
			check.add_theme_icon_override("unchecked", UiChrome.check_icon(false))
			check.button_pressed = id in setup.packs
			check.toggled.connect(choose_pack.bind(id))
			list.add_child(check)
			_pack_checks[id] = check
		box.add_child(list)
	_show_pack_mode()
	box.add_child(_build_plugins_button())
	return box


## THE ADVENTURE PLUGINS' BUTTON, at the foot of the card packs and alone
## there (the owner, 2026-11-10: *"Plugins should get their own popup window
## for ticking them as not to clutter the main embark screen. Only button to
## reach them at the bottom of pack selections."*): it opens their window
## ([PluginsWindow], [method open_plugins]); its tooltip counts the ticked.
## The plugins a card pack unticked took with it are named in the words
## over the packs, for as long as they have it to say ([method _say_plugins]).
func _build_plugins_button() -> Control:
	plugins_button = UiChrome.menu_button(PLUGINS_BUTTON, Vector2(300, 30), 17)
	plugins_button.name = "AdventurePlugins"
	plugins_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	plugins_button.pressed.connect(open_plugins)
	_show_plugins_button()
	return plugins_button


# ------------------------------------------------------ campaign settings --

## THE CAMPAIGN SETTINGS' WINDOW (the owner, 2026-10-29: *"we just make a
## button called 'campaign settings' with a popup and all modern settings
## with short explanations there"*): the 1997 dark stone of the game's
## dialogs ([OriginalDialog], its own fallback without the skin) over a veil
## that keeps the screen under it from the pointer; a row a setting — its
## name, its choice (a list, or a box) and under it one
## plain line of what the choice does, always shown (the whole in the
## choice's tooltip) — in the owner's order: [constant SETTING_ROWS]. Its
## buttons: `As 1997` ([method as_1997]: every row the 1997 game's choice,
## [constant AS_1997]) and `Done`; Escape is Done. A choice takes effect as
## it is made; Done only closes. Built once, hidden: the rows' lists are
## the screen's own ([member setup] behind them), there to be read whether
## the window shows or not ([method open_settings], [method close_settings]).
func _build_settings() -> Control:
	_settings = Control.new()
	_settings.name = "CampaignSettingsVeil"
	_settings.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings.mouse_filter = Control.MOUSE_FILTER_STOP
	_settings.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings.add_child(dim)
	_settings_dialog = OriginalDialog.create(SETTINGS_TITLE, SETTINGS_SIZE, "panel_dark_stone")
	_settings_dialog.name = "CampaignSettingsWindow"
	var body := _settings_dialog.body()
	body.add_theme_constant_override("separation", SETTINGS_GAP)
	body.add_child(_build_life_rule())
	body.add_child(_build_card_rule())
	body.add_child(_build_ban_list())
	body.add_child(_build_all_trader_cards())
	body.add_child(_build_card_hold())
	body.add_child(_build_sieges())
	body.add_child(_build_creatures())
	body.add_child(_build_life_start())
	body.add_child(_build_negative_life())
	body.add_child(_build_mulligan())
	body.add_child(_build_food())
	body.add_child(_build_quest_spell())
	_as_1997 = _settings_dialog.add_button(AS_1997_WORDS)
	_as_1997.name = "As1997"
	_as_1997.custom_minimum_size.x = 120
	_as_1997.tooltip_text = AS_1997_TIP
	_as_1997.pressed.connect(as_1997)
	_done = _settings_dialog.add_button("Done")
	_done.name = "Done"
	_done.custom_minimum_size.x = 120
	_done.pressed.connect(close_settings)
	_settings.add_child(_settings_dialog)
	_show_settings()
	return _settings


## The window's size as made; it grows to what its rows hold ([method
## OriginalDialog.fit_height]) as it opens.
const SETTINGS_SIZE := Vector2(700, 300)
## The rows' spacing — its twelve rows whole at 1280 × 800, nothing to
## scroll (2026-12-24; 8 was 17 units too tall) — and the width of the
## names' column.
const SETTINGS_GAP := 6
const SETTING_NAME_WIDTH := 132
const SETTINGS_TITLE := "Campaign Settings"
const SETTINGS_BUTTON := "Campaign Settings..."
## The rows, in the owner's order (2026-10-29), by the names of their
## choices' nodes; Negative life is survivable (2026-11-13) under the
## starting life, the other row of the duels' life; Random quest spell
## (2026-12-04) last, a row of the world's. Food (2026-12-24) holds the
## ascetic hero's box beside its own.
const SETTING_ROWS: Array[String] = ["LifeRule", "CardRule", "BanList", "AllTraderCards", "CardHold", "Sieges",
	"Creatures", "LifeStart", "NegativeLife", "Mulligan", "Food", "QuestSpell"]
const AS_1997_WORDS := "As 1997"
const AS_1997_TIP := "Reset these campaign settings to their 1997 choices: reload allowed, copies not counted, the 1998 ban list, original traders, a 500-card bag, accelerating sieges, hunting creatures (with the 1997 notice distance, should you choose Notice), links-only life, negative life survivable, the 1997 mulligan, a borrowed deck played unseen, normal food use and a random quest spell. The ban list is inactive under this card rule. Selected card packs are unchanged."
## WHAT "AS 1997" CHOOSES, each row the 1997 game's own: the card rule as
## it shipped (no copy limit), the 500-card bag, the sieges' 1997 clock, the
## creatures hunting (and the notice distance 1997's own, moot under Hunt:
## what Notice reads should the player choose it after — 1997's designed
## range on 1997's own arithmetic), a life for each link, the food as
## eaten, and life checked as each phase ends (the 1997 rules' own, manual
## p.174: Negative life is survivable), and a card quest's card not the
## hero's to pick
## (Random quest spell: 1997 took the first that fit, unasked —
## adventureWorldUi.c 428–451, visitLocation.c 4463–4487). Two rows had
## no choice in 1997 and take the nearest: the final battle "Reload
## allowed" (1997 ended the program after the battle and its Resume took up
## the last save, from before the fifth castle — a retry from further back,
## never a lost adventure), and the ban list "1998" (read only under the
## Classic MTG rules, which 1997 did not have; the lists of its day).
const AS_1997 := {"life_rule": AdventurePlayer.LIFE_RELOAD, "card_rule": AdventurePlayer.RULE_SHIPPED,
	"ban_list": ClassicBans.OLD, "all_trader_cards": false, "card_hold": AdventurePlayer.HOLD_1997,
	"sieges": AdventurePlayer.SIEGES_1997, "creatures": AdventurePlayer.CREATURES_HUNT,
	"notice_distance": AdventurePlayer.NOTICE_1997,
	"life_start": AdventurePlayer.START_LINKS, "life_checked_at_phase_end": true,
	"mulligan_any_hand": false, "borrowed_deck_hidden": true, "food_off": false, "ascetic": false, "random_quest_spell": true}


## A SETTING'S ROW: its name, dim, in a column of its own and beside it
## [param choice] (named [param base]; the row `<base>Row`, the name
## `<base>Words`), and under the choice its plain line (`<base>Line`,
## [method _explain_line]).
func _setting_row(base: String, words_text: String, choice: Control) -> VBoxContainer:
	var row := VBoxContainer.new()
	row.name = base + "Row"
	row.add_theme_constant_override("separation", 2)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	var words := OriginalDialog.label(words_text, 15, true)
	words.name = base + "Words"
	words.custom_minimum_size.x = SETTING_NAME_WIDTH
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(words)
	choice.name = base
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(choice)
	row.add_child(line)
	var under := HBoxContainer.new()
	under.add_theme_constant_override("separation", 10)
	var indent := Control.new()
	indent.custom_minimum_size.x = SETTING_NAME_WIDTH
	under.add_child(indent)
	var said := OriginalDialog.label("", 14)
	said.name = base + "Line"
	said.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	said.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	said.clip_text = true
	under.add_child(said)
	row.add_child(under)
	_lines[base] = said
	return row


## A list of [param keys] by their [param names], for a row.
func _list_of(option: OptionButton, keys: Array[String], names: Dictionary) -> OptionButton:
	for key in keys:
		option.add_item(String(names[key]))
		option.set_item_metadata(option.item_count - 1, key)
	option.fit_to_longest_item = false
	option.clip_text = true
	option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	option.add_theme_font_size_override("font_size", 15)
	return option


## Row [param base]'s plain line: [param text], its tooltip [param tip].
func _explain_line(base: String, text: String, tip := "") -> void:
	var said: Label = _lines.get(base)
	if said == null:
		return
	said.text = text
	said.tooltip_text = tip
	said.mouse_filter = Control.MOUSE_FILTER_PASS if tip != "" else Control.MOUSE_FILTER_IGNORE


## THE CARD RULE OF THE ADVENTURE (the owner, 2026-10-24: "This should be an
## on off setting during shandalar embark construction!", then "one more
## rule … also classic MTG rules", "name the rules as i named them!"): one
## choice of three ([constant RULE_NAMES], [member AdventureSetup.card_rule],
## [member AdventurePlayer.card_rule]); the tooltip says what the one
## chosen does, the row's line in short.
func _build_card_rule() -> Control:
	_card_rule = _list_of(OptionButton.new(), AdventurePlayer.CARD_RULES, RULE_NAMES)
	for index in _card_rule.item_count:
		_card_rule.set_item_tooltip(index, RULE_TIPS[_card_rule.get_item_metadata(index)])
	var row := _setting_row("CardRule", "Card rule", _card_rule)
	# This reference is longer than an ordinary hint. Keep its body at the
	# settings' reading size so all thresholds fit even in a small window;
	# the row's controls and the dropdown choices inherit the same tooltip.
	row.theme = Theme.new()
	row.theme.set_font_size("font_size", "TooltipLabel", 14)
	row.theme.set_constant("line_spacing", "TooltipLabel", 1)
	row.theme.set_stylebox("panel", "TooltipPanel", UiChrome.tooltip_paper())
	_card_rule.item_selected.connect(func(index: int) -> void:
		choose_card_rule(String(_card_rule.get_item_metadata(index))))
	_show_card_rule()
	return row


## The card rule [param rule] chosen ([constant AdventurePlayer.CARD_RULES]).
func choose_card_rule(rule: String) -> void:
	if rule in AdventurePlayer.CARD_RULES:
		setup.card_rule = rule
	_show_card_rule()
	_show_ban_list()


func _show_card_rule() -> void:
	if _card_rule == null:
		return
	_card_rule.select(AdventurePlayer.CARD_RULES.find(setup.card_rule))
	_card_rule.tooltip_text = String(RULE_TIPS.get(setup.card_rule, ""))
	_explain_line("CardRule", String(RULE_LINES.get(setup.card_rule, "")), _card_rule.tooltip_text)
	_show_settings_summary()


## THE FINAL BATTLE'S RULE (the owner, 2026-10-27, round P3: "A setting at
## Embark" — "Reload allowed" or "One life"; [constant LIFE_NAMES], [member
## AdventureSetup.life_rule], [member AdventurePlayer.life_rule]): the
## Campaign Settings' first row. Not drawn by Randomize, as no setting is.
func _build_life_rule() -> Control:
	_life_rule = _list_of(OptionButton.new(), AdventurePlayer.LIFE_RULES, LIFE_NAMES)
	var row := _setting_row("LifeRule", "Final battle", _life_rule)
	_life_rule.item_selected.connect(func(index: int) -> void:
		choose_life_rule(String(_life_rule.get_item_metadata(index))))
	_show_life_rule()
	return row


## The final battle's rule [param rule] chosen ([constant
## AdventurePlayer.LIFE_RULES]).
func choose_life_rule(rule: String) -> void:
	if rule in AdventurePlayer.LIFE_RULES:
		setup.life_rule = rule
	_show_life_rule()


func _show_life_rule() -> void:
	if _life_rule == null:
		return
	# Ironman plays the final battle under One life, whatever was chosen.
	var shown := AdventurePlayer.LIFE_ONE if setup.ironman else setup.life_rule
	_life_rule.select(maxi(AdventurePlayer.LIFE_RULES.find(shown), 0))
	_life_rule.disabled = setup.ironman
	_life_rule.tooltip_text = String(LIFE_TIPS.get(shown, "")) + \
		(" Ironman plays it so." if setup.ironman else "")
	_explain_line("LifeRule", String(LIFE_LINES.get(shown, "")), _life_rule.tooltip_text)
	_show_settings_summary()


## THE BAN LIST (the owner, 2026-10-28: "Ban list: an Embark setting
## (Embark only)"; [constant BAN_NAMES], [member AdventureSetup.ban_list],
## [member AdventurePlayer.ban_list], [ClassicBans]): the row under the card
## rule it serves, greyed unless that rule is the Classic MTG rules
## ([method _show_ban_list]).
func _build_ban_list() -> Control:
	_ban_list = _list_of(OptionButton.new(), ClassicBans.LISTS, BAN_NAMES)
	var row := _setting_row("BanList", "Ban list", _ban_list)
	_ban_words = row.find_child("BanListWords", true, false) as Label
	_ban_list.item_selected.connect(func(index: int) -> void:
		choose_ban_list(String(_ban_list.get_item_metadata(index))))
	_show_ban_list()
	return row


## The ban list [param list] chosen ([constant ClassicBans.LISTS]).
func choose_ban_list(list: String) -> void:
	if list in ClassicBans.LISTS:
		setup.ban_list = list
	_show_ban_list()


func _show_ban_list() -> void:
	if _ban_list == null:
		return
	var read := setup.card_rule == AdventurePlayer.RULE_CLASSIC
	_ban_list.select(maxi(ClassicBans.LISTS.find(setup.ban_list), 0))
	_ban_list.disabled = not read
	_ban_list.focus_mode = Control.FOCUS_ALL if read else Control.FOCUS_NONE
	_ban_words.modulate = Color.WHITE if read else Color(1, 1, 1, 0.45)
	var tip := String(BAN_TIPS.get(setup.ban_list, ""))
	_ban_list.tooltip_text = tip if read else "%s\n\n%s" % [BAN_GREYED, tip]
	_explain_line("BanList", String(BAN_LINES.get(setup.ban_list, "")) if read else BAN_GREYED_LINE,
		_ban_list.tooltip_text)
	var said: Label = _lines.get("BanList")
	if said != null:
		said.modulate = Color.WHITE if read else Color(1, 1, 1, 0.6)
	_fence_settings()
	_show_settings_summary()


## THE CARD HOLD (the owner, 2026-10-28; [constant HOLD_NAMES], [member
## AdventureSetup.card_hold], [member AdventurePlayer.card_hold]).
func _build_card_hold() -> Control:
	_card_hold = _list_of(OptionButton.new(), AdventurePlayer.CARD_HOLDS, HOLD_NAMES)
	var row := _setting_row("CardHold", "Card hold", _card_hold)
	_card_hold.item_selected.connect(func(index: int) -> void:
		choose_card_hold(String(_card_hold.get_item_metadata(index))))
	_show_card_hold()
	return row


## The card hold [param hold] chosen ([constant AdventurePlayer.CARD_HOLDS]).
func choose_card_hold(hold: String) -> void:
	if hold in AdventurePlayer.CARD_HOLDS:
		setup.card_hold = hold
	_show_card_hold()


func _show_card_hold() -> void:
	if _card_hold == null:
		return
	_card_hold.select(maxi(AdventurePlayer.CARD_HOLDS.find(setup.card_hold), 0))
	_card_hold.tooltip_text = String(HOLD_TIPS.get(setup.card_hold, ""))
	_explain_line("CardHold", String(HOLD_LINES.get(setup.card_hold, "")), _card_hold.tooltip_text)
	_show_settings_summary()


## THE SIEGES' PACE ([constant SIEGE_NAMES], [member AdventureSetup.sieges],
## [member AdventurePlayer.sieges]).
func _build_sieges() -> Control:
	_sieges = _list_of(OptionButton.new(), AdventurePlayer.SIEGE_PACES, SIEGE_NAMES)
	var row := _setting_row("Sieges", "Sieges", _sieges)
	_sieges.item_selected.connect(func(index: int) -> void:
		choose_sieges(String(_sieges.get_item_metadata(index))))
	_show_sieges()
	return row


## The sieges' pace [param pace] chosen ([constant AdventurePlayer.SIEGE_PACES]).
func choose_sieges(pace: String) -> void:
	if pace in AdventurePlayer.SIEGE_PACES:
		setup.sieges = pace
	_show_sieges()


func _show_sieges() -> void:
	if _sieges == null:
		return
	_sieges.select(maxi(AdventurePlayer.SIEGE_PACES.find(setup.sieges), 0))
	_sieges.tooltip_text = String(SIEGE_TIPS.get(setup.sieges, ""))
	_explain_line("Sieges", String(SIEGE_LINES.get(setup.sieges, "")), _sieges.tooltip_text)
	_show_settings_summary()


## THE CREATURES' WAY [ours, the owner's ruling of 2026-10-29: "Add, default
## Notice (Recommended)"; [constant CREATURE_NAMES], [member
## AdventureSetup.creatures], [member AdventurePlayer.creatures],
## [WorldCreatures]].
func _build_creatures() -> Control:
	_creatures = _list_of(OptionButton.new(), AdventurePlayer.CREATURE_WAYS, CREATURE_NAMES)
	var row := _setting_row("Creatures", "Creatures", _creatures)
	_creatures.item_selected.connect(func(index: int) -> void:
		choose_creatures(String(_creatures.get_item_metadata(index))))
	# THE NOTICE DISTANCE beside it, on the row's own line ([constant
	# NOTICE_DISTANCE_NAMES]): its name dim as the rows' names are.
	var line := _creatures.get_parent()
	_notice_words = OriginalDialog.label(NOTICE_DISTANCE_WORDS, 15, true)
	_notice_words.name = "NoticeDistanceWords"
	_notice_words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_notice_words.mouse_filter = Control.MOUSE_FILTER_PASS
	line.add_child(_notice_words)
	_notice_distance = _list_of(OptionButton.new(), AdventurePlayer.NOTICE_DISTANCES, NOTICE_DISTANCE_NAMES)
	_notice_distance.name = "NoticeDistance"
	_notice_distance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for index in _notice_distance.item_count:
		_notice_distance.set_item_tooltip(index, NOTICE_DISTANCE_TIPS[_notice_distance.get_item_metadata(index)])
	_notice_distance.item_selected.connect(func(index: int) -> void:
		choose_notice_distance(String(_notice_distance.get_item_metadata(index))))
	line.add_child(_notice_distance)
	_show_creatures()
	return row


## The creatures' way [param way] chosen ([constant
## AdventurePlayer.CREATURE_WAYS]).
func choose_creatures(way: String) -> void:
	if way in AdventurePlayer.CREATURE_WAYS:
		setup.creatures = way
	_show_creatures()


func _show_creatures() -> void:
	if _creatures == null:
		return
	_creatures.select(maxi(AdventurePlayer.CREATURE_WAYS.find(setup.creatures), 0))
	var shorter := _notices_at_1997(setup)
	_creatures.tooltip_text = String(CREATURE_TIPS.get(setup.creatures, "")) + \
		(" " + NOTICE_1997_TIP if shorter else "")
	_explain_line("Creatures", NOTICE_1997_LINE if shorter else String(CREATURE_LINES.get(setup.creatures, "")),
		_creatures.tooltip_text)
	_show_notice_distance()
	_fence_settings()
	_show_settings_summary()


## The notice distance [param distance] chosen ([constant
## AdventurePlayer.NOTICE_DISTANCES]).
func choose_notice_distance(distance: String) -> void:
	if distance in AdventurePlayer.NOTICE_DISTANCES:
		setup.notice_distance = distance
	_show_creatures()


## The distance's list and name: shown, and a stop for the keys, only under
## Notice; the tooltip tells both distances, the chosen one first.
func _show_notice_distance() -> void:
	if _notice_distance == null:
		return
	var notice := setup.creatures == AdventurePlayer.CREATURES_NOTICE
	var chosen := AdventurePlayer.notice_distance_of(setup.notice_distance)
	_notice_distance.select(maxi(AdventurePlayer.NOTICE_DISTANCES.find(chosen), 0))
	_notice_distance.visible = notice
	_notice_words.visible = notice
	_notice_distance.focus_mode = Control.FOCUS_ALL if notice else Control.FOCUS_NONE
	var tips: Array[String] = [String(NOTICE_DISTANCE_TIPS[chosen])]
	for other in AdventurePlayer.NOTICE_DISTANCES:
		if other != chosen:
			tips.append(String(NOTICE_DISTANCE_TIPS[other]))
	_notice_distance.tooltip_text = "\n\n".join(tips)
	_notice_words.tooltip_text = _notice_distance.tooltip_text


## Whether [param chosen] has the creatures notice at the 1997 distance.
static func _notices_at_1997(chosen: AdventureSetup) -> bool:
	return AdventurePlayer.creatures_of(chosen.creatures) == AdventurePlayer.CREATURES_NOTICE \
		and AdventurePlayer.notice_distance_of(chosen.notice_distance) == AdventurePlayer.NOTICE_1997


## THE DUELS' STARTING LIFE [ours, the owner's ruling of 2026-10-29: "Add,
## default off (Recommended)"; [constant START_NAMES], [member
## AdventureSetup.life_start], [member AdventurePlayer.life_start]].
func _build_life_start() -> Control:
	_life_start = _list_of(OptionButton.new(), AdventurePlayer.LIFE_STARTS, START_NAMES)
	var row := _setting_row("LifeStart", "Starting life", _life_start)
	_life_start.item_selected.connect(func(index: int) -> void:
		choose_life_start(String(_life_start.get_item_metadata(index))))
	_show_life_start()
	return row


## The duels' starting life [param start] chosen ([constant
## AdventurePlayer.LIFE_STARTS]).
func choose_life_start(start: String) -> void:
	if start in AdventurePlayer.LIFE_STARTS:
		setup.life_start = start
	_show_life_start()


func _show_life_start() -> void:
	if _life_start == null:
		return
	_life_start.select(maxi(AdventurePlayer.LIFE_STARTS.find(setup.life_start), 0))
	_life_start.tooltip_text = String(START_TIPS.get(setup.life_start, ""))
	_explain_line("LifeStart", String(START_LINES.get(setup.life_start, "")), _life_start.tooltip_text)
	_show_settings_summary()


## [QoL] Paid traders may include cards withheld by the original game.
func _build_all_trader_cards() -> Control:
	_all_trader_cards = CheckBox.new()
	_all_trader_cards.text = TRADER_BOX
	_all_trader_cards.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	_all_trader_cards.add_theme_color_override("font_hover_color", OriginalDialog.CHOICE_LIT)
	_all_trader_cards.add_theme_color_override("font_pressed_color", OriginalDialog.CHOICE_LIT)
	_all_trader_cards.add_theme_color_override("font_hover_pressed_color", OriginalDialog.CHOICE_LIT)
	_all_trader_cards.add_theme_color_override("font_focus_color", OriginalDialog.CHOICE_LIT)
	_all_trader_cards.add_theme_font_size_override("font_size", 15)
	_all_trader_cards.add_theme_icon_override("checked", UiChrome.check_icon(true))
	_all_trader_cards.add_theme_icon_override("unchecked", UiChrome.check_icon(false))
	_all_trader_cards.tooltip_text = TRADER_TIP
	var row := _setting_row("AllTraderCards", "Traders", _all_trader_cards)
	_all_trader_cards.toggled.connect(choose_all_trader_cards)
	_show_all_trader_cards()
	return row


func choose_all_trader_cards(on: bool) -> void:
	setup.all_trader_cards = on
	_show_all_trader_cards()


func _show_all_trader_cards() -> void:
	if _all_trader_cards == null:
		return
	_all_trader_cards.set_pressed_no_signal(setup.all_trader_cards)
	_explain_line("AllTraderCards", TRADER_ON_LINE if setup.all_trader_cards else TRADER_OFF_LINE, TRADER_TIP)
	_show_settings_summary()


## NEGATIVE LIFE IS SURVIVABLE [ours, the owner's ruling of 2026-11-13;
## [member AdventureSetup.life_checked_at_phase_end], [member
## AdventurePlayer.life_checked_at_phase_end], [method
## CreatureMeeting.campaign_rules]]: a box, off by default (Options → Rules
## decides), ticked by As 1997.
func _build_negative_life() -> Control:
	_negative_life = CheckBox.new()
	_negative_life.text = NEGATIVE_LIFE_BOX
	_negative_life.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	_negative_life.add_theme_color_override("font_hover_color", OriginalDialog.CHOICE_LIT)
	_negative_life.add_theme_color_override("font_pressed_color", OriginalDialog.CHOICE_LIT)
	_negative_life.add_theme_color_override("font_hover_pressed_color", OriginalDialog.CHOICE_LIT)
	_negative_life.add_theme_color_override("font_focus_color", OriginalDialog.CHOICE_LIT)
	_negative_life.add_theme_font_size_override("font_size", 15)
	_negative_life.add_theme_icon_override("checked", UiChrome.check_icon(true))
	_negative_life.add_theme_icon_override("unchecked", UiChrome.check_icon(false))
	_negative_life.tooltip_text = NEGATIVE_LIFE_TIP
	var row := _setting_row("NegativeLife", "Life at 0", _negative_life)
	_negative_life.toggled.connect(choose_negative_life)
	_show_negative_life()
	return row


## Negative life is survivable chosen ([param on]) or not.
func choose_negative_life(on: bool) -> void:
	setup.life_checked_at_phase_end = on
	_show_negative_life()


func _show_negative_life() -> void:
	if _negative_life == null:
		return
	_negative_life.set_pressed_no_signal(setup.life_checked_at_phase_end)
	_explain_line("NegativeLife", NEGATIVE_LIFE_ON_LINE if setup.life_checked_at_phase_end
		else NEGATIVE_LIFE_OFF_LINE, NEGATIVE_LIFE_TIP)
	_show_settings_summary()


## MULLIGAN ANY HAND [ours, the owner's ruling of 2026-12-02 on issue #18]:
## a box, off by default ([member AdventureSetup.mulligan_any_hand]).
func _build_mulligan() -> Control:
	_mulligan = CheckBox.new()
	_mulligan.text = MULLIGAN_BOX
	_mulligan.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	_mulligan.add_theme_color_override("font_hover_color", OriginalDialog.CHOICE_LIT)
	_mulligan.add_theme_color_override("font_pressed_color", OriginalDialog.CHOICE_LIT)
	_mulligan.add_theme_color_override("font_hover_pressed_color", OriginalDialog.CHOICE_LIT)
	_mulligan.add_theme_color_override("font_focus_color", OriginalDialog.CHOICE_LIT)
	_mulligan.add_theme_font_size_override("font_size", 15)
	_mulligan.add_theme_icon_override("checked", UiChrome.check_icon(true))
	_mulligan.add_theme_icon_override("unchecked", UiChrome.check_icon(false))
	_mulligan.tooltip_text = MULLIGAN_TIP
	var row := _setting_row("Mulligan", "Mulligan", _mulligan)
	_borrowed = _food_box(BORROWED_BOX)
	_borrowed.name = "Borrowed"
	_borrowed.tooltip_text = BORROWED_TIP
	_borrowed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mulligan.get_parent().add_child(_borrowed)
	_borrowed.toggled.connect(choose_borrowed)
	_mulligan.toggled.connect(choose_mulligan)
	_show_mulligan()
	return row


## Mulligan any hand chosen ([param on]) or not.
func choose_mulligan(on: bool) -> void:
	setup.mulligan_any_hand = on
	_show_mulligan()


## A borrowed deck may be seen ([param on]) or is played unseen, 1997's.
func choose_borrowed(on: bool) -> void:
	setup.borrowed_deck_hidden = not on
	_show_mulligan()


func _show_mulligan() -> void:
	if _mulligan == null or _borrowed == null:
		return
	_mulligan.set_pressed_no_signal(setup.mulligan_any_hand)
	_borrowed.set_pressed_no_signal(not setup.borrowed_deck_hidden)
	if setup.borrowed_deck_hidden:
		_explain_line("Mulligan", MULLIGAN_ON_UNSEEN_LINE if setup.mulligan_any_hand
			else MULLIGAN_OFF_UNSEEN_LINE, "%s\n\n%s" % [MULLIGAN_TIP, BORROWED_TIP])
	else:
		_explain_line("Mulligan", MULLIGAN_ON_LINE if setup.mulligan_any_hand
			else MULLIGAN_OFF_LINE, MULLIGAN_TIP)
	_show_settings_summary()


## THE FOOD'S ROW: food on or off [ours, the owner's word of 2026-12-24;
## [constant FOOD_BOX], [member AdventureSetup.food_off], [member
## AdventurePlayer.food_off]], a box ticked by default, and beside it the
## ascetic hero's [ours, the owner's ruling of 2026-10-29: "The option
## halves food consumption by the hero"; [member AdventureSetup.ascetic],
## [member AdventurePlayer.ascetic]], a box off by default. One line under
## both says what they come to.
func _build_food() -> Control:
	_food = _food_box(FOOD_BOX)
	_food.tooltip_text = FOOD_TIP
	var row := _setting_row("Food", "Food", _food)
	_ascetic = _food_box(ASCETIC_BOX)
	_ascetic.name = "Ascetic"
	_ascetic.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_food.get_parent().add_child(_ascetic)
	_food.toggled.connect(choose_food)
	_ascetic.toggled.connect(choose_ascetic)
	_show_food()
	return row


## A box of the food's row, saying [param words].
func _food_box(words: String) -> CheckBox:
	var box := CheckBox.new()
	box.text = words
	box.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	box.add_theme_color_override("font_hover_color", OriginalDialog.CHOICE_LIT)
	box.add_theme_color_override("font_pressed_color", OriginalDialog.CHOICE_LIT)
	box.add_theme_color_override("font_hover_pressed_color", OriginalDialog.CHOICE_LIT)
	box.add_theme_color_override("font_focus_color", OriginalDialog.CHOICE_LIT)
	box.add_theme_color_override("font_disabled_color", OriginalDialog.CHOICE)
	box.add_theme_font_size_override("font_size", 15)
	for state in ["checked", "checked_disabled"]:
		box.add_theme_icon_override(state, UiChrome.check_icon(true))
	for state in ["unchecked", "unchecked_disabled"]:
		box.add_theme_icon_override(state, UiChrome.check_icon(false))
	return box


## Food needed ([param on], 1997's) or not.
func choose_food(on: bool) -> void:
	setup.food_off = not on
	_show_food()


## The ascetic hero chosen ([param on]) or not.
func choose_ascetic(on: bool) -> void:
	setup.ascetic = on
	_show_food()


func _show_food() -> void:
	if _food == null or _ascetic == null:
		return
	var eats := not setup.food_off
	_food.set_pressed_no_signal(eats)
	_ascetic.set_pressed_no_signal(setup.ascetic)
	_ascetic.disabled = not eats
	_ascetic.focus_mode = Control.FOCUS_ALL if eats else Control.FOCUS_NONE
	_ascetic.modulate = Color.WHITE if eats else Color(1, 1, 1, 0.45)
	_ascetic.tooltip_text = ASCETIC_TIP if eats else "%s\n\n%s" % [ASCETIC_GREYED, ASCETIC_TIP]
	if not eats:
		_explain_line("Food", FOOD_OFF_LINE, FOOD_TIP)
	elif setup.ascetic:
		_explain_line("Food", ASCETIC_ON_LINE, ASCETIC_TIP)
	else:
		_explain_line("Food", FOOD_ON_LINE, FOOD_TIP)
	_fence_settings()
	_show_settings_summary()


## RANDOM QUEST SPELL [ours, the owner's word of 2026-12-04]: a box, off
## for a new adventure, ticked by As 1997 ([member
## AdventureSetup.random_quest_spell]).
func _build_quest_spell() -> Control:
	_quest_spell = CheckBox.new()
	_quest_spell.text = QUEST_SPELL_BOX
	_quest_spell.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	_quest_spell.add_theme_color_override("font_hover_color", OriginalDialog.CHOICE_LIT)
	_quest_spell.add_theme_color_override("font_pressed_color", OriginalDialog.CHOICE_LIT)
	_quest_spell.add_theme_color_override("font_hover_pressed_color", OriginalDialog.CHOICE_LIT)
	_quest_spell.add_theme_color_override("font_focus_color", OriginalDialog.CHOICE_LIT)
	_quest_spell.add_theme_font_size_override("font_size", 15)
	_quest_spell.add_theme_icon_override("checked", UiChrome.check_icon(true))
	_quest_spell.add_theme_icon_override("unchecked", UiChrome.check_icon(false))
	_quest_spell.tooltip_text = QUEST_SPELL_TIP
	var row := _setting_row("QuestSpell", "Quest spell", _quest_spell)
	_quest_spell.toggled.connect(choose_random_quest_spell)
	_show_quest_spell()
	return row


## Random quest spell chosen ([param on]) or not.
func choose_random_quest_spell(on: bool) -> void:
	setup.random_quest_spell = on
	_show_quest_spell()


func _show_quest_spell() -> void:
	if _quest_spell == null:
		return
	_quest_spell.set_pressed_no_signal(setup.random_quest_spell)
	_explain_line("QuestSpell", QUEST_SPELL_ON_LINE if setup.random_quest_spell
		else QUEST_SPELL_OFF_LINE, QUEST_SPELL_TIP)
	_show_settings_summary()


## Every row shown as [member setup] holds it.
func _show_settings() -> void:
	_show_life_rule()
	_show_card_rule()
	_show_ban_list()
	_show_all_trader_cards()
	_show_card_hold()
	_show_sieges()
	_show_creatures()
	_show_life_start()
	_show_negative_life()
	_show_mulligan()
	_show_food()
	_show_quest_spell()


## "AS 1997": every row the 1997 game's choice ([constant AS_1997]), at once.
func as_1997() -> void:
	setup.life_rule = String(AS_1997["life_rule"])
	setup.card_rule = String(AS_1997["card_rule"])
	setup.ban_list = String(AS_1997["ban_list"])
	setup.all_trader_cards = bool(AS_1997["all_trader_cards"])
	setup.card_hold = String(AS_1997["card_hold"])
	setup.sieges = String(AS_1997["sieges"])
	setup.creatures = String(AS_1997["creatures"])
	setup.notice_distance = String(AS_1997["notice_distance"])
	setup.life_start = String(AS_1997["life_start"])
	setup.life_checked_at_phase_end = bool(AS_1997["life_checked_at_phase_end"])
	setup.mulligan_any_hand = bool(AS_1997["mulligan_any_hand"])
	setup.borrowed_deck_hidden = bool(AS_1997["borrowed_deck_hidden"])
	setup.food_off = bool(AS_1997["food_off"])
	setup.ascetic = bool(AS_1997["ascetic"])
	setup.random_quest_spell = bool(AS_1997["random_quest_spell"])
	_show_settings()


## THE WINDOW OPENS: over the screen, grown to its rows, the keyboard (and
## a pad's D-pad) on its first row and kept inside it ([method
## _fence_settings]).
func open_settings() -> void:
	if _settings == null or _leaving:
		return
	_show_settings()
	_settings.visible = true
	_settings_dialog.fit_height()
	_settings_dialog.keep_on_screen()
	_fence_settings()
	_life_rule.grab_focus()
	_settings_dialog.scroll_to_top()


## Done (or Escape): the window closes, the keyboard back on its button.
func close_settings() -> void:
	if _settings == null or not _settings.visible:
		return
	_settings.visible = false
	if settings_button != null and settings_button.is_inside_tree():
		settings_button.grab_focus()


## Whether the Campaign Settings' window is up.
func settings_shown() -> bool:
	return _settings != null and _settings.visible


## THE RING STAYS IN THE WINDOW: Up and Down (and Tab) walk its rows, the
## greyed ban list and the greyed ascetic hero passed over, round to the
## buttons and back; Left and Right walk the buttons (UiChrome's fence, a
## column of it) and the two boxes or lists that share a row.
func _fence_settings() -> void:
	if _settings_dialog == null or _done == null:
		return
	var ring: Array[Control] = []
	for base in SETTING_ROWS:
		var choice := _settings_dialog.find_child(base, true, false) as Control
		if choice != null and choice.focus_mode != Control.FOCUS_NONE:
			ring.append(choice)
		# The notice distance after the Creatures list beside it, under Notice.
		if base == "Creatures" and _notice_distance != null and _notice_distance.focus_mode != Control.FOCUS_NONE:
			ring.append(_notice_distance)
		# The borrowed deck's box after the mulligan's beside it.
		if base == "Mulligan" and _borrowed != null:
			ring.append(_borrowed)
		# The ascetic hero after the food's box beside it, while it is read.
		if base == "Food" and _ascetic != null and _ascetic.focus_mode != Control.FOCUS_NONE:
			ring.append(_ascetic)
	var last_row := ring.size()
	ring.append(_as_1997)
	ring.append(_done)
	var count := ring.size()
	for i in count:
		var here := ring[i]
		var up := ring[(i - 1 + count) % count]
		var down := ring[(i + 1) % count]
		here.focus_neighbor_top = here.get_path_to(up)
		here.focus_neighbor_bottom = here.get_path_to(down)
		here.focus_previous = here.get_path_to(up)
		here.focus_next = here.get_path_to(down)
		if i < last_row:
			here.focus_neighbor_left = here.get_path_to(here)
			here.focus_neighbor_right = here.get_path_to(here)
	# Left and Right walk the Creatures line: its list and the distance.
	if _notice_distance in ring and _creatures in ring:
		_creatures.focus_neighbor_right = _creatures.get_path_to(_notice_distance)
		_notice_distance.focus_neighbor_left = _notice_distance.get_path_to(_creatures)
	# The mulligan's line: its box and the borrowed deck's.
	if _borrowed in ring and _mulligan in ring:
		_mulligan.focus_neighbor_right = _mulligan.get_path_to(_borrowed)
		_borrowed.focus_neighbor_left = _borrowed.get_path_to(_mulligan)
	# And the food's line: its box and the ascetic hero's.
	if _ascetic in ring and _food in ring:
		_food.focus_neighbor_right = _food.get_path_to(_ascetic)
		_ascetic.focus_neighbor_left = _ascetic.get_path_to(_food)
	_as_1997.focus_neighbor_left = _as_1997.get_path_to(_done)
	_as_1997.focus_neighbor_right = _as_1997.get_path_to(_done)
	_done.focus_neighbor_left = _done.get_path_to(_as_1997)
	_done.focus_neighbor_right = _done.get_path_to(_as_1997)


## THE LINE UNDER THE BUTTON ([constant SETTING_SHORT]): the sieges, the
## creatures and the final battle, then whatever else is not the default
## — "Steady sieges · Creatures notice · Reload allowed"; one line, cut
## short with "…" when it cannot hold them all ([method settings_words]
## names every one, its tooltip).
static func settings_line(chosen: AdventureSetup) -> String:
	var parts: Array[String] = [String(SIEGE_SHORT[AdventurePlayer.sieges_of(chosen.sieges)]),
		NOTICE_1997_SHORT if _notices_at_1997(chosen) else String(CREATURE_SHORT[AdventurePlayer.creatures_of(chosen.creatures)]),
		String(LIFE_SHORT[(AdventurePlayer.LIFE_ONE if chosen.ironman else AdventurePlayer.life_rule_of(chosen.life_rule))])]
	if RULE_SHORT.has(chosen.card_rule):
		parts.append(String(RULE_SHORT[chosen.card_rule]))
	if chosen.life_start == AdventurePlayer.START_BASE:
		parts.append(START_SHORT)
	if chosen.life_checked_at_phase_end:
		parts.append(NEGATIVE_LIFE_SHORT)
	if chosen.mulligan_any_hand:
		parts.append(MULLIGAN_SHORT)
	if chosen.borrowed_deck_hidden:
		parts.append(BORROWED_SHORT)
	if chosen.food_off:
		parts.append(FOOD_OFF_SHORT)
	elif chosen.ascetic:
		parts.append(ASCETIC_SHORT)
	if chosen.random_quest_spell:
		parts.append(QUEST_SPELL_SHORT)
	if chosen.card_hold == AdventurePlayer.HOLD_UNLIMITED:
		parts.append(HOLD_SHORT)
	if chosen.all_trader_cards:
		parts.append("All trader cards")
	return " · ".join(parts)


## Every setting in full words, a line each (the button's and the line's
## tooltip).
static func settings_words(chosen: AdventureSetup) -> String:
	var lines: Array[String] = [
		"Ironman: %s" % ("on" if chosen.ironman else "off"),
		"Final battle: %s" % LIFE_NAMES[(AdventurePlayer.LIFE_ONE if chosen.ironman else AdventurePlayer.life_rule_of(chosen.life_rule))],
		"Card rule: %s" % RULE_NAMES.get(chosen.card_rule, ""),
		"Ban list: %s%s" % [BAN_NAMES[ClassicBans.key_of(chosen.ban_list)],
			"" if chosen.card_rule == AdventurePlayer.RULE_CLASSIC else " (read only by the Classic MTG rules)"],
		"All cards offered by traders: %s" % ("on" if chosen.all_trader_cards else "off"),
		"Card hold: %s" % HOLD_NAMES[AdventurePlayer.card_hold_of(chosen.card_hold)],
		"Sieges: %s" % SIEGE_NAMES[AdventurePlayer.sieges_of(chosen.sieges)],
		"Creatures: %s" % CREATURE_NAMES[AdventurePlayer.creatures_of(chosen.creatures)],
		"Notice distance: %s%s" % [NOTICE_DISTANCE_NAMES[AdventurePlayer.notice_distance_of(chosen.notice_distance)],
			"" if AdventurePlayer.creatures_of(chosen.creatures) == AdventurePlayer.CREATURES_NOTICE else " (read only under Notice)"],
		"Starting life: %s" % START_NAMES[AdventurePlayer.life_start_of(chosen.life_start)],
		"Negative life is survivable: %s" % ("on" if chosen.life_checked_at_phase_end else "off"),
		"Mulligan any hand: %s" % ("on" if chosen.mulligan_any_hand else "off"),
		"See a borrowed deck: %s" % ("off" if chosen.borrowed_deck_hidden else "on"),
		"Your hero needs food: %s" % ("off" if chosen.food_off else "on"),
		"Ascetic hero: %s%s" % ["on" if chosen.ascetic else "off",
			" (used only while your hero needs food)" if chosen.food_off else ""],
		"Random quest spell: %s" % ("on" if chosen.random_quest_spell else "off")]
	return "\n".join(lines)


func _show_settings_summary() -> void:
	if _settings_summary == null:
		return
	_settings_summary.text = (" · " if setup.ironman else "") + settings_line(setup)
	var words := "%s\n\n%s" % [SETTINGS_TIP, settings_words(setup)]
	_settings_summary.tooltip_text = words
	if settings_button != null:
		settings_button.tooltip_text = words
	if _ironman_tag != null:
		_ironman_tag.visible = setup.ironman
		_ironman_tag.tooltip_text = words
	_fit_summary()


## THE LINE UNDER CAMPAIGN SETTINGS LAID OUT in its row: the red word (while
## Ironman is chosen) and the line as wide as its words, centred together;
## a line too long for the row is cut short with "…".
func _fit_summary() -> void:
	if _summary_row == null or _settings_summary == null:
		return
	var height := _settings_summary.get_minimum_size().y
	if _summary_row.custom_minimum_size.y != height:
		_summary_row.custom_minimum_size.y = height
	var room := _summary_row.size.x
	var tag := _ironman_tag.get_minimum_size().x if _ironman_tag != null and _ironman_tag.visible else 0.0
	var font := _settings_summary.get_theme_font(&"font")
	var size := _settings_summary.get_theme_font_size(&"font_size")
	var want := ceilf(font.get_string_size(_settings_summary.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x) + 2.0 \
		if font != null else room
	var line := minf(want, maxf(room - tag, 0.0))
	var left := floorf(maxf(room - tag - line, 0.0) / 2.0)
	if _ironman_tag != null and _ironman_tag.visible:
		_ironman_tag.position = Vector2(left, 0)
		_ironman_tag.size = Vector2(tag, height)
	_settings_summary.position = Vector2(left + tag, 0)
	_settings_summary.size = Vector2(line, height)


func _build_buttons() -> Control:
	var row := HBoxContainer.new()
	_bar = row
	row.add_theme_constant_override("separation", 16)
	leave_button = UiChrome.menu_button("Leave", Vector2(180, 46))
	leave_button.name = "Leave"
	leave_button.tooltip_text = "Back to the main menu. Your handicaps and Ironman are kept; your other choices are kept for next time only when you embark."
	leave_button.pressed.connect(leave)
	row.add_child(leave_button)
	# THE WORLD'S SEED, beside the button that makes the world. The 1997
	# game seeded its dice from the clock as it started
	# (`srand(GetTickCount())`) and made every world from them; the field
	# comes filled in from the clock the same way, and showing the seed and
	# taking one is ours [QoL]: a number makes the same world again.
	var seed_row := HBoxContainer.new()
	_seed_row = seed_row
	seed_row.alignment = BoxContainer.ALIGNMENT_CENTER
	seed_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seed_row.add_theme_constant_override("separation", 8)
	var seed_label := _label("World seed")
	seed_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	seed_row.add_child(seed_label)
	_seed_edit = LineEdit.new()
	_seed_edit.name = "WorldSeed"
	_seed_edit.placeholder_text = "a new world"
	_seed_edit.max_length = AdventureSetup.SEED_LENGTH
	_seed_edit.custom_minimum_size = Vector2(300, 0)
	_seed_edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_seed_edit.tooltip_text = "Every world is made at random from a seed, as in 1997, and the seed comes from the clock as the screen opens: the time of day, 14:35:07 making 143507. Keep it for a new world; type a number or a word to make that world again: the seed of a world you liked, or a friend's."
	_seed_edit.text_changed.connect(_on_seed_changed)
	seed_row.add_child(_seed_edit)
	row.add_child(seed_row)
	randomize_button = UiChrome.menu_button("Randomize", Vector2(180, 46))
	randomize_button.name = "Randomize"
	randomize_button.tooltip_text = "Draw every choice on this screen at random, then change any of them before you set out."
	randomize_button.pressed.connect(randomize_all)
	row.add_child(randomize_button)
	ironman_button = UiChrome.menu_button("", IRONMAN_SIZE)
	ironman_button.name = "Ironman"
	ironman_button.toggle_mode = true
	ironman_button.icon = ironman_icon()
	ironman_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ironman_button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	# The figure bright while on, faint while off: the face says the state.
	for state in ["icon_pressed_color", "icon_hover_pressed_color"]:
		ironman_button.add_theme_color_override(state, Color.WHITE)
	for state in ["icon_normal_color", "icon_hover_color"]:
		ironman_button.add_theme_color_override(state, IRONMAN_FAINT)
	ironman_button.add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.2))
	ironman_button.toggled.connect(choose_ironman)
	row.add_child(ironman_button)
	_show_ironman()
	adventure_button = UiChrome.menu_button("Adventure", Vector2(220, 46), 24, 0.6)
	adventure_button.name = "Adventure"
	adventure_button.tooltip_text = "Make the world and set out."
	adventure_button.pressed.connect(embark)
	row.add_child(adventure_button)
	return row


# ------------------------------------------------------------- choices --

## One face along, wrapping; the name comes along while it is the face's.
func step_face(step: int) -> void:
	if _faces.is_empty():
		return
	var index := 0
	for i in _faces.size():
		if _faces[i]["id"] == setup.portrait:
			index = i
			break
	setup.portrait = String(_faces[wrapi(index + step, 0, _faces.size())]["id"])
	if _name_follows:
		setup.player_name = AdventureSetup.suggested_name(setup.portrait)
		_name_edit.text = setup.player_name
	_show_face()
	_show_walker()


func choose_walker(figure: String) -> void:
	setup.walker = figure
	_show_walker()
	_show_figure()


## Dress the figure's [param part] in [param key] ([HeroColors]); the 1997
## colour for [constant HeroColors.ORIGINAL] or a key not offered.
func choose_figure_color(part: String, key: String) -> void:
	if HeroColors.choice(part, key).is_empty():
		setup.figure_colors.erase(part)
	else:
		setup.figure_colors[part] = key
	_show_figure()


## Every part back in the 1997 colours (the owner, 2026-10-22: *"a default
## button that reuses the OG old game figures"*).
func reset_figure_colors() -> void:
	setup.figure_colors.clear()
	_show_figure()


## The colours of the part behind swatch [param index], in a popup by it:
## the 1997 colour first, then the part's own.
func open_figure_colors(index: int) -> void:
	var part := HeroColors.PARTS[index]
	if _figure_popup != null:
		_figure_popup.queue_free()
	_figure_popup = PopupPanel.new()
	_figure_popup.name = "FigureColorsPopup"
	var face := StyleBoxFlat.new()
	face.bg_color = Color(0.08, 0.04, 0.035, 0.97)
	face.border_color = GOLD.darkened(0.25)
	face.set_border_width_all(2)
	face.set_corner_radius_all(6)
	face.set_content_margin_all(8)
	_figure_popup.add_theme_stylebox_override("panel", face)
	var column := VBoxContainer.new()
	column.add_child(_label(HeroColors.PART_NAMES[index]))
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	var female := setup.walker_shown() == "female"
	var keys: Array[String] = [HeroColors.ORIGINAL]
	for row in HeroColors.choices(part):
		keys.append(String(row[0]))
	for key in keys:
		var pick := Button.new()
		pick.name = "Pick_" + key
		pick.custom_minimum_size = Vector2(34, 26)
		pick.tooltip_text = HeroColors.choice_name(part, key)
		_paint_swatch(pick, HeroColors.swatch(part, key, female), "97" if key == HeroColors.ORIGINAL else "")
		pick.pressed.connect(func() -> void:
			choose_figure_color(part, key)
			_figure_popup.hide())
		grid.add_child(pick)
	column.add_child(grid)
	_figure_popup.add_child(column)
	add_child(_figure_popup)
	var swatch := _figure_swatches[index]
	_figure_popup.popup(Rect2i(Vector2i(swatch.get_screen_position() + Vector2(0, swatch.size.y + 4)), Vector2i.ZERO))


func choose_color(key: String) -> void:
	setup.color = key
	_show_color()
	_show_playmat()


func choose_difficulty(level: int) -> void:
	setup.difficulty = level
	# Each difficulty brings Ironman's default with it (on at Wizard); the
	# IM button changes it after.
	setup.ironman = AdventureSetup.ironman_default(level)
	_ironman_chosen = false
	_show_difficulty()
	_show_ironman()


## THE IRONMAN FIGURE, [constant IRONMAN_ICON] pixels square: a round head
## over a body whose legs a straight cut parts, in [constant IRONMAN_RED] —
## drawn four times as large and shrunk, so its edges are smooth. Made once.
static func ironman_icon() -> ImageTexture:
	if _ironman_icon != null:
		return _ironman_icon
	var big := IRONMAN_ICON * 4
	var img := Image.create(big, big, false, Image.FORMAT_RGBA8)
	var head := Vector2(0.5, 0.2) * big
	var radius := 0.15 * big
	var body := Rect2(Vector2(0.25, 0.39) * big, Vector2(0.5, 0.56) * big)
	var round := 0.1 * big
	var cut := Rect2(Vector2(0.455, 0.7) * big, Vector2(0.09, 0.26) * big)
	for y in big:
		for x in big:
			var p := Vector2(x + 0.5, y + 0.5)
			var inside := p.distance_to(head) <= radius
			if not inside and body.has_point(p) and not cut.has_point(p):
				# The body's corners rounded.
				var corner := p.clamp(body.position + Vector2(round, round), body.end - Vector2(round, round))
				inside = p.distance_to(corner) <= round
			if inside:
				img.set_pixel(x, y, IRONMAN_RED)
	img.resize(IRONMAN_ICON, IRONMAN_ICON, Image.INTERPOLATE_LANCZOS)
	_ironman_icon = ImageTexture.create_from_image(img)
	return _ironman_icon


## THE HANDICAP WINDOW OPENS ([HandicapWindow]) on this screen's choices:
## the cards of the installed packs may be barred.
func open_handicaps() -> void:
	if _leaving or _handicaps == null:
		return
	_handicaps.setup = setup
	_handicaps.packs = _installed_packs()
	_handicaps.open()


## Done (or Escape): the cards' page back to the handicaps, the window shut,
## the keyboard back on the button.
func close_handicaps() -> void:
	if not handicaps_shown():
		return
	_handicaps.close()


## Whether the Handicap window is up.
func handicaps_shown() -> bool:
	return _handicaps != null and _handicaps.shown()


## The line under the Handicap button: what is chosen in short ([method
## Handicaps.summary]), dim with none; every handicap in words on the line's
## and the button's tooltip.
func _show_handicaps() -> void:
	if _handicap_line == null:
		return
	var chosen := setup.handicaps
	_handicap_line.text = Handicaps.summary(chosen)
	_handicap_line.add_theme_color_override("font_color", DIM if chosen.is_empty() else GOLD)
	var words := "%s\n\n%s" % [HANDICAP_TIP, Handicaps.words(chosen)]
	_handicap_line.tooltip_text = words
	if handicap_button != null:
		handicap_button.tooltip_text = words
	if _difficulty_note != null:
		_show_difficulty()


## Ironman chosen ([param on]) or not ([member AdventureSetup.ironman]).
func choose_ironman(on: bool) -> void:
	setup.ironman = on
	_ironman_chosen = true
	_show_ironman()


func _show_ironman() -> void:
	if ironman_button != null:
		ironman_button.set_pressed_no_signal(setup.ironman)
		ironman_button.tooltip_text = IRONMAN_TIP_ON if setup.ironman else IRONMAN_TIP_OFF
		# Focused, the button keeps its state's face (a focus colour would
		# light the figure of a button that is off; the ring says the focus).
		ironman_button.add_theme_color_override("icon_focus_color", Color.WHITE if setup.ironman else IRONMAN_FAINT)
	_show_life_rule()
	_show_settings_summary()


## A pack's box ticked or unticked. Unticked, the plugins that need it go
## with it ([method AdventureSetup.untick_pack]), and the words over the
## packs say which.
func choose_pack(on: bool, id: String) -> void:
	if not _pack_checks.has(id): return
	if on and not id in setup.packs:
		setup.packs.append(id)
		if Engine.get_process_frames() != _plugins_note_frame:
			_say_plugins("")
	elif not on:
		var gone := setup.untick_pack(id)
		if not gone.is_empty():
			_say_plugins(PluginsWindow.unticked_words(gone, id))
			_show_plugins_button()


func choose_all_packs(on: bool) -> void:
	for id in _pack_checks:
		(_pack_checks[id] as CheckBox).button_pressed = on


## The words over the list: what a ticked pack brings (0.60.14, the owner's
## pack rulings of 2026-11-03) — its own cards, as a share of the random
## cards of shops, duel spoils and lairs: 20% for each pack, 60% at most
## for them all; the rest stay base cards.
## The packs only (the owner, 2026-11-10: the adventure plugins have
## their own window, reached by one button under the packs) — but for the
## moment after a pack unticked a plugin: then, in gold, which ([method
## _say_plugins]). In their place, so the column never grows past the
## screen (eight packs and the button, 1280 × 800).
func _show_pack_mode() -> void:
	if _packs_about == null:
		return
	if _plugins_words != "":
		_packs_about.add_theme_color_override("font_color", GOLD)
		_packs_about.text = _plugins_words
		return
	_packs_about.add_theme_color_override("font_color", DIM)
	_packs_about.text = PACKS_ABOUT


## THE LIST WITH NO PACK ON IT says which of two things it is (a player on
## Android, 2026-12-24: Pack 1 installed and enabled, and the Embark said "No
## card packs are installed"): nothing installed, or [param pack_1] alone,
## which no adventure offers ([constant AdventureSetup.IGNORED_PACKS]).
## [param web]: the browser version has no `Get Card Packs...`.
static func no_packs_words(pack_1: bool, web := OS.has_feature("web")) -> String:
	if not pack_1:
		return "No card packs are installed. Options › Card Packs... adds them."
	return "Pack 1 (DotP Complete) is for Magic Battle and the Deck Builder; adventures don't use it. Packs 2 to 10 can join: Options › %s adds them." \
		% ("Card Packs..." if web else "Get Card Packs...")


const PACKS_ABOUT := "Each ticked pack adds its own cards to shops and rewards on Shandalar: 20% of random cards per pack, 60% at most in all. Your first deck uses base cards."


# ------------------------------------------------- the adventure plugins --

const PLUGINS_BUTTON := "Expanded adventure plugins..."
## A pack row's margin over and under its words (the theme's is 4).
const PACK_ROW_MARGIN := 2.5


## THE PLUGINS' WINDOW OPENS over the screen ([PluginsWindow]): made the
## first time, then shown again with the registry and the ticks as they
## stand; the keyboard in it.
func open_plugins() -> void:
	if _leaving:
		return
	if _plugins_window == null:
		_plugins_window = PluginsWindow.new()
		_plugins_window.name = "AdventurePluginsWindow"
		_plugins_window.packs_ticked.connect(_on_plugin_packs)
		_plugins_window.changed.connect(_show_plugins_button)
		_plugins_window.closed.connect(_on_plugins_closed)
		add_child(_plugins_window)
	_plugins_window.setup = setup
	_plugins_window.installed = _installed_packs()
	_say_plugins("")
	_plugins_window.open()


## OK, Escape or a pad's B: the window closes, the keyboard back on its
## button.
func close_plugins() -> void:
	if plugins_shown():
		_plugins_window.close()


## Whether the plugins' window is up.
func plugins_shown() -> bool:
	return _plugins_window != null and _plugins_window.shown()


## The packs the window ticked for a plugin, ticked here too (their boxes;
## [member setup] holds them already).
func _on_plugin_packs(ids: Array[String]) -> void:
	for id in ids:
		if _pack_checks.has(id):
			(_pack_checks[id] as CheckBox).set_pressed_no_signal(true)
	_show_plugins_button()


func _on_plugins_closed() -> void:
	_show_plugins_button()
	if plugins_button != null and plugins_button.is_inside_tree():
		plugins_button.grab_focus()


## The button's tooltip: what the plugins are and how many are ticked.
func _show_plugins_button() -> void:
	if plugins_button == null:
		return
	plugins_button.tooltip_text = PluginsWindow.button_tip(setup.adventures.size(), AdventurePlugins.all())


## THE PLUGINS A PACK TOOK WITH IT, said over the packs in gold ([method
## _show_pack_mode]) until the plugins' window opens or a pack is ticked
## later; "" puts the packs' own words back. Words said in one frame (All,
## None, Randomize untick many packs at once) are kept together.
func _say_plugins(text: String) -> void:
	var frame := Engine.get_process_frames()
	if text == "":
		_plugins_words = ""
	elif _plugins_words != "" and frame == _plugins_note_frame:
		_plugins_words += " " + text
	else:
		_plugins_words = text
	_plugins_note_frame = frame
	_show_pack_mode()


## What [method _say_plugins] says now ("" for nothing).
func plugins_note() -> String:
	return _plugins_words


func _on_name_changed(text: String) -> void:
	setup.player_name = text
	_name_follows = text.strip_edges() == "" \
		or text == AdventureSetup.suggested_name(setup.portrait)
	_say("")


## RANDOMIZE (the owner, 2026-10-22): every choice on the screen drawn at
## random — the face, a name ([method AdventureSetup.random_name]: a first
## name and a surname of our own, magical and sometimes funny), the figure
## on the map and its colours, the colour,
## the playmat's colour and style, the card packs, the difficulty and a new
## seed (a time of day, as the clock gives) — for the player to enjoy and
## change before setting out. The Campaign Settings are not drawn: they
## stay as the player set them. [param rng] is for tests.
func randomize_all(rng: RandomNumberGenerator = null) -> void:
	if _leaving:
		return
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	if not _faces.is_empty():
		setup.portrait = String(_faces[rng.randi_range(0, _faces.size() - 1)]["id"])
	setup.player_name = AdventureSetup.random_name(rng)
	_name_follows = false
	setup.walker = AdventureSetup.WALKERS[rng.randi_range(0, AdventureSetup.WALKERS.size() - 1)]
	setup.color = String(AdventureSetup.COLORS[rng.randi_range(0, AdventureSetup.COLORS.size() - 1)]["key"])
	setup.playmat_color = String(_playmat_color.get_item_metadata(
		rng.randi_range(0, _playmat_color.item_count - 1)))
	setup.playmat_type = _playmat_type.get_item_text(rng.randi_range(0, _playmat_type.item_count - 1))
	setup.difficulty = rng.randi_range(0, AdventureSetup.DIFFICULTIES.size() - 1)
	setup.ironman = AdventureSetup.ironman_default(setup.difficulty)
	_ironman_chosen = false
	setup.figure_colors = HeroColors.random(rng)
	var time := "%02d%02d%02d" % [rng.randi_range(0, 23), rng.randi_range(0, 59), rng.randi_range(0, 59)]
	setup.seed_text = "240000" if time == "000000" else time
	for id in _pack_checks:
		(_pack_checks[id] as CheckBox).button_pressed = rng.randi_range(0, 1) == 1
	_show_all()
	_say("")


## Any number or word is a seed ([method AdventureSetup.parse_seed]).
func _on_seed_changed(text: String) -> void:
	setup.seed_text = text


# ---------------------------------------------------------------- show --

func _show_all() -> void:
	_name_edit.text = setup.player_name
	_seed_edit.text = setup.seed_text
	for i in _playmat_color.item_count:
		if String(_playmat_color.get_item_metadata(i)) == setup.playmat_color:
			_playmat_color.select(i)
	for i in _playmat_type.item_count:
		if _playmat_type.get_item_text(i) == setup.playmat_type:
			_playmat_type.select(i)
	_show_face()
	_show_walker()
	_show_figure()
	_show_color()
	_show_playmat()
	_show_difficulty()
	_show_ironman()
	_show_pack_mode()
	_show_plugins_button()


func _show_face() -> void:
	var live := not _faces.is_empty()
	for arrow in _arrows:
		arrow.disabled = not live
	if not live:
		_portrait.texture = null
		_portrait_caption.text = "(no faces yet)"
		return
	_portrait.texture = PortraitLibrary.texture(setup.portrait)
	var row := AdventureSetup.hero(setup.portrait)
	_portrait_caption.text = String(row["name"]) if not row.is_empty() \
		else PortraitLibrary.title_of(setup.portrait)
	_portrait_caption.tooltip_text = _portrait_caption.text


func _show_figure() -> void:
	var female := setup.walker_shown() == "female"
	for i in _figure_swatches.size():
		var part := HeroColors.PARTS[i]
		var key := String(setup.figure_colors.get(part, HeroColors.ORIGINAL))
		_paint_swatch(_figure_swatches[i], HeroColors.swatch(part, key, female), HeroColors.PART_NAMES[i])
		_figure_swatches[i].tooltip_text = "%s on the map: %s. Click for its colors." \
			% [HeroColors.PART_NAMES[i], HeroColors.choice_name(part, key)]
	if _figure_preview != null:
		_figure_preview.show_figure(setup.walker_shown(), setup.figure_colors)


## A colour square with [param text] on it in ink or chalk, whichever reads.
func _paint_swatch(button: Button, color: Color, text: String) -> void:
	button.text = text
	var ink := Color(0.05, 0.03, 0.02) if color.get_luminance() > 0.5 else Color(0.96, 0.93, 0.86)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, ink)
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		var face := StyleBoxFlat.new()
		face.bg_color = color.lightened(0.12) if state == "hover" else color
		face.border_color = GOLD if state in ["hover", "focus"] else Color(0, 0, 0, 0.8)
		face.set_border_width_all(2)
		face.set_corner_radius_all(3)
		button.add_theme_stylebox_override(state, face)


func _show_walker() -> void:
	var shown := setup.walker_shown()
	for i in _walker_buttons.size():
		_walker_buttons[i].set_pressed_no_signal(AdventureSetup.WALKERS[i] == shown)


func _show_color() -> void:
	var row := AdventureSetup.color_row(setup.color)
	for i in _color_buttons.size():
		var chosen: bool = AdventureSetup.COLORS[i]["key"] == setup.color
		_color_buttons[i].set_pressed_no_signal(chosen)
		_color_buttons[i].modulate = Color.WHITE if chosen else Color(0.62, 0.58, 0.56)
	_color_name.text = String(row["name"])
	_color_name.add_theme_color_override("font_color", COLOR_INKS[setup.color])
	_color_flavor.text = String(row["flavor"])
	_color_gifts.text = "You begin with an amulet of %s and the world magic %s." % [
		String(row["name"]).to_lower(), String(row["world_magic"])]
	if _playmat_color != null and _playmat_color.item_count > 0:
		_playmat_color.set_item_text(0, "Your color (%s)" % String(row["name"]).to_lower())


func _show_playmat() -> void:
	for child in _playmat_preview.get_children():
		_playmat_preview.remove_child(child)
		child.queue_free()
	var style := setup.playmat_type
	if style == AdventureSetup.RANDOM_TYPE:
		style = String(DuelOptions.TERRITORY_TYPES[1]["label"])
	var ground := TerritoryGround.node(setup.playmat_color_shown(), style)
	_playmat_preview.add_child(ground)


const IRONMAN_SUMMARY := "Ironman: one save; a duel left is lost; the final battle is One life; the adventure lost, its save is deleted."
const DECK_COLOR_NOTE := "A %d-card first deck in %s and artifacts (your handicap)."
const DECK_COLORLESS_NOTE := "A %d-card first deck of artifacts and basic lands (your handicap)."


func _show_difficulty() -> void:
	for i in _difficulty_buttons.size():
		_difficulty_buttons[i].set_pressed_no_signal(i == setup.difficulty)
	_difficulty_word.text = AdventureSetup.DIFFICULTY_WORDS[setup.difficulty]
	_difficulty_word.add_theme_color_override("font_color", DIFFICULTY_INKS[setup.difficulty])
	var start := AdventureSetup.starting_resources(setup.difficulty)
	var colors: int = start["deck_colors"]
	_difficulty_note.text = "%d gold · %d food · %d %s\nA %d-card first deck in %s." % [
		start["gold"], start["food"], start["amulets"],
		"amulet" if int(start["amulets"]) == 1 else "amulets",
		start["deck_cards"],
		"your color" if colors == 1 else ("all five colors" if colors == 5
			else "your color and %d more" % (colors - 1))]
	# A deck color among the handicaps deals the first deck in it.
	var hue := Handicaps.deck_color(setup.handicaps)
	if hue != "":
		_difficulty_note.text = _difficulty_note.text.get_slice("\n", 0) + "\n" + (DECK_COLORLESS_NOTE % start["deck_cards"]
			if hue == Handicaps.COLORLESS else DECK_COLOR_NOTE % [start["deck_cards"], hue])


# ------------------------------------------------------------ leaving --

## CHECK, REMEMBER, RECORD. A refusal stays on the screen, under the
## buttons and in a window; a hero who passes is remembered and their
## world's record made ([method AdventureSetup.resolve]).
func embark() -> void:
	if _leaving:
		return
	setup.player_name = _name_edit.text
	var refusal := setup.name_refusal()
	if refusal != "":
		_say(refusal)
		_name_edit.grab_focus()
		return
	refusal = AdventurePacks.activate_refusal(setup.packs)
	if refusal != "":
		_say(refusal)
		return
	_say("")
	# PACKS TO SWITCH ON, BEHIND THE HOURGLASS (0.60.15, the owner's ruling
	# of 2026-11-03: "Embark: no frozen window"). Switching Packs 2–9 on
	# rebuilt the card pool eight times on this thread before the hourglass
	# came: a window frozen 3.3–5.3 s. Now the hourglass shows first, the
	# packs go on in one rebuild compiled on a thread ([method
	# AdventurePacks.activate]), the world is made meanwhile, and the hero
	# sets out when the pool is ready ([method _materialize]). A start-up
	# pool still building (a quick player) is waited out under the glass
	# first, so switching never waits for it here.
	var aside := packs_aside and not AdventurePacks.to_enable(setup.packs).is_empty()
	if aside:
		_leaving = true
		show_generating()
		await get_tree().process_frame
		while CardRegistry.is_loading() and not CardRegistry.poll():
			await get_tree().process_frame
		if not is_inside_tree():
			return
	refusal = AdventurePacks.activate(setup.packs, aside)
	if refusal != "":
		_stop_generating()
		_say(refusal)
		return
	var versions := {}
	var packs := _card_packs()
	if packs != null:
		for id in setup.packs:
			var info: Dictionary = packs.info(id)
			if not info.is_empty():
				versions[id] = String(info.get("version", ""))
	setup.remember()
	var record := setup.resolve(versions)
	print("Adventure record: %s" % JSON.stringify(record))
	embarked.emit(record)
	if DisplayServer.get_name() == "headless":
		return
	_materialize(record)


## The world is made while the hourglass runs ([method show_generating]),
## then the world screen takes over. (The original said "Shandalar
## Materializing..." over the whole screen, `@STARTUP`.)
func _materialize(record: Dictionary) -> void:
	_leaving = true
	show_generating()
	await get_tree().process_frame
	var world := await _make_world_aside(record)
	if not is_inside_tree() or world == null:
		return
	# The card pool the campaign's packs went on in, built on its thread
	# meanwhile ([method embark]): waited for frame by frame, the hourglass
	# running — the hero's first deck and the world read cards. A pool
	# dropped meanwhile is built where it is next asked for, as always.
	while not CardRegistry.poll() and CardRegistry.is_loading():
		await get_tree().process_frame
		if not is_inside_tree():
			return
	var screen := set_out(record, world)
	var tree := get_tree()
	tree.root.add_child(screen)
	tree.current_scene = screen
	queue_free()


## CONJURATION OF SHANDALAR WORLD (the owner, 2026-10-22): the bottom
## strip gives `Leave`, the seed and `Adventure` up to an [Hourglass] left of
## its middle and, right of it, the words with a row of one to five stars
## and back ([method stars]), so the player sees the work going on. The
## strip keeps its height; the choices are held still until the world
## screen takes over.
func show_generating() -> void:
	if _wait != null:
		return
	var hold := Control.new()
	hold.name = "HoldStill"
	hold.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hold.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(hold)
	var strip_height := maxf(_bar.size.y, 46.0)
	for item in [leave_button, _seed_row, randomize_button, ironman_button, adventure_button]:
		(item as Control).visible = false
	leave_button.disabled = true
	randomize_button.disabled = true
	ironman_button.disabled = true
	adventure_button.disabled = true
	_wait = HBoxContainer.new()
	_wait.name = "Conjuration"
	_wait.alignment = BoxContainer.ALIGNMENT_CENTER
	_wait.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wait.custom_minimum_size.y = strip_height
	_wait.add_theme_constant_override("separation", 18)
	# The glass stands a little taller than the strip, into the space above
	# and below it, so its gems and sand can be seen.
	var glass := Hourglass.new()
	glass.name = "Hourglass"
	glass.custom_minimum_size = Vector2(strip_height, strip_height)
	glass.reach = 1.4
	glass.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_wait.add_child(glass)
	var words := _heading(CONJURATION, 26)
	words.name = "Words"
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_wait.add_child(words)
	_wait_stars = _heading(stars(0), 26)
	_wait_stars.name = "Stars"
	_wait_stars.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# As wide as five stars, so the words never move as the stars count.
	var font := _wait_stars.get_theme_font("font")
	_wait_stars.custom_minimum_size.x = font.get_string_size(stars(4),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x + 6.0
	_wait.add_child(_wait_stars)
	_bar.add_child(_wait)
	_wait_time = 0.0
	get_viewport().gui_release_focus()


## The hourglass put away and the choices given back: the packs were
## refused after it showed ([method embark]).
func _stop_generating() -> void:
	if _wait == null:
		return
	_wait.queue_free()
	_wait = null
	_wait_stars = null
	var hold := get_node_or_null(^"HoldStill")
	if hold != null:
		hold.queue_free()
	for item in [leave_button, _seed_row, randomize_button, ironman_button, adventure_button]:
		(item as Control).visible = true
	leave_button.disabled = false
	randomize_button.disabled = false
	ironman_button.disabled = false
	adventure_button.disabled = false
	_leaving = false


## How long each row of stars shows.
const STAR_STEP := 0.28
## The words beside the hourglass (the owner's, 2026-10-22).
const CONJURATION := "Conjuration of Shandalar World"


## The stars for [param step]: one to five and back to one, over and over.
static func stars(step: int) -> String:
	var turn := posmod(step, 8)
	return "*".repeat(turn + 1 if turn < 5 else 9 - turn)


func _process(delta: float) -> void:
	if _wait == null:
		return
	_wait_time += delta
	_wait_stars.text = stars(int(_wait_time / STAR_STEP))


## Makes [param record]'s world on a thread of its own, so the window stays
## alive while the original's generator retries: most worlds take under a
## second, about one in a hundred several (`world-builder-adventure-notes.md`,
## "Never stuck").
##
## WHERE THE ENGINE HAS NO THREADS (the plain Web package) the world is made
## in place, the hourglass already drawn a frame before ([method
## _materialize]): the single-threaded template's `Thread` is a stub whose
## `start` answers OK and runs nothing, so the wait below never ended and
## no adventure could begin there (0.70.11 campaign, robust2 R2-1; the same
## trap as [method CardRegistry.begin_load]'s).
func _make_world_aside(record: Dictionary) -> ShandalarWorld:
	if not world_threads_here():
		return AdventureSetup.make_world(record)
	_worker = Thread.new()
	if _worker.start(func() -> ShandalarWorld: return AdventureSetup.make_world(record)) != OK:
		_worker = null
		return AdventureSetup.make_world(record)
	while _worker != null and _worker.is_alive() and is_inside_tree():
		await get_tree().process_frame
	if _worker == null:
		return null
	var made: ShandalarWorld = _worker.wait_to_finish()
	_worker = null
	return made


## Tests: 1 a thread, 0 none, -1 by the rule ([method world_threads_here]).
static var world_threads_forced := -1


## Whether the world may be made on a thread: an engine with threads.
static func world_threads_here() -> bool:
	if world_threads_forced >= 0:
		return world_threads_forced == 1
	return OS.has_feature("threads")


## A world still being made is waited for when the screen goes: the thread
## must not outlive it, nor run on while the game quits.
func _exit_tree() -> void:
	if _worker != null and _worker.is_started():
		_worker.wait_to_finish()
	_worker = null


## Told on arrival when the adventure's first save could not be written
## (campaign of 2026-10-23: it was only printed to the log).
const NOT_SAVED := "The adventure could not be saved: its folder cannot be written. Play goes on, and every later save tries again."


## THE ADVENTURE BEGINS (the owner, 2026-10-22: *"when game starts lets
## make an autosave with initial AdventurePlayer stats (by player name and
## time hash)"*): the hero ([AdventurePlayer]) made from [param record] in
## [param world], saved at once, and the world screen that shows them —
## not yet in the tree. A first save that fails is told with the arrival
## ([constant NOT_SAVED]).
func set_out(record: Dictionary, world: ShandalarWorld) -> WorldScreen:
	var adventure := AdventurePlayer.begin(record, world)
	var path := adventure.autosave()
	var screen := open_world(record, world)
	screen.player = adventure
	if path != "":
		print("Adventure saved: %s" % path)
	else:
		screen.arrival += "\n\n" + NOT_SAVED
	return screen


## The world screen for [param record], its arrival note set — not yet in
## the tree. Its world is [param world], or made here when none is given.
func open_world(record: Dictionary, world: ShandalarWorld = null) -> WorldScreen:
	var screen: WorldScreen = load("res://game/adventure/world/world_screen.tscn").instantiate()
	screen.record = record
	screen.world = world if world != null else AdventureSetup.make_world(record)
	screen.arrival = summary(record)
	return screen


## The arrival's line for an adventure of one life [ours]; "Reload allowed",
## the default, needs none.
const ONE_LIFE_SUMMARY := "One life: lose or leave the final battle, and the adventure is over."


## The record in a few sentences, for the window `Adventure` opens.
func summary(record: Dictionary) -> String:
	var hero: Dictionary = record["hero"]
	var start: Dictionary = record["start"]
	var color := AdventureSetup.color_row(String(record["color"]))
	var lines: Array[String] = []
	lines.append("%s sets out as a %s mage, at %s level: %s." % [String(hero["name"]),
		String(color["name"]).to_lower(),
		AdventureSetup.DIFFICULTIES[int(record["difficulty"])],
		AdventureSetup.difficulty_phrase(int(record["difficulty"]))])
	lines.append("%d gold, %d food, %d %s and the world magic %s." % [
		start["gold"], start["food"], start["amulets"],
		"amulet" if int(start["amulets"]) == 1 else "amulets",
		String(start["world_magic"])])
	var packs: Array = record["packs"]
	if not packs.is_empty():
		var names: Array[String] = []
		var catalogue := _card_packs()
		for pack in packs:
			var id := String(pack["id"])
			var info: Dictionary = catalogue.info(id) if catalogue != null else {}
			names.append(String(info.get("name", id)))
		lines.append("Card packs: %s." % ", ".join(names))
	var lands: Array[String] = []
	for row: Variant in record.get("adventures", []):
		if row is Dictionary and String(row.get("name", "")) != "":
			lands.append(String(row["name"]))
	if not lands.is_empty():
		lines.append("Adventure plugins: %s." % ", ".join(lands))
	if record.get("ironman") is bool and bool(record.get("ironman")):
		lines.append(IRONMAN_SUMMARY)
	elif AdventurePlayer.life_rule_of(record.get("life_rule")) == AdventurePlayer.LIFE_ONE:
		lines.append(ONE_LIFE_SUMMARY)
	var handicaps := Handicaps.cleaned(record.get("handicaps"))
	if not handicaps.is_empty():
		lines.append("Handicaps: %s." % Handicaps.summary(handicaps))
	lines.append(String(HOLD_SUMMARY[AdventurePlayer.card_hold_of(record.get("card_hold"))]))
	lines.append(String(SIEGE_SUMMARY[AdventurePlayer.sieges_of(record.get("sieges"))]))
	var way := AdventurePlayer.creatures_of(record.get("creatures"))
	lines.append(NOTICE_1997_SUMMARY if way == AdventurePlayer.CREATURES_NOTICE
		and AdventurePlayer.notice_distance_of(record.get("notice_distance")) == AdventurePlayer.NOTICE_1997
		else String(CREATURE_SUMMARY[way]))
	lines.append(String(START_SUMMARY[AdventurePlayer.life_start_of(record.get("life_start"))]))
	if record.get("life_checked_at_phase_end") is bool and bool(record.get("life_checked_at_phase_end")):
		lines.append(NEGATIVE_LIFE_SUMMARY)
	if record.get("mulligan_any_hand") is bool and bool(record.get("mulligan_any_hand")):
		# Under the No mulligans handicap the hero redraws none: said so.
		lines.append(MULLIGAN_SUMMARY if not Handicaps.on(handicaps, Handicaps.NO_MULLIGANS)
			else MULLIGAN_BARRED_SUMMARY)
	if record.get("borrowed_deck_hidden") is bool and bool(record.get("borrowed_deck_hidden")):
		lines.append(BORROWED_SUMMARY)
	if record.get("food_off") is bool and bool(record.get("food_off")):
		lines.append(FOOD_OFF_SUMMARY)
	elif record.get("ascetic") is bool and bool(record.get("ascetic")):
		lines.append(ASCETIC_SUMMARY)
	if record.get("random_quest_spell") is bool and bool(record.get("random_quest_spell")):
		lines.append(QUEST_SPELL_SUMMARY)
	if record.get("all_trader_cards") is bool and bool(record.get("all_trader_cards")):
		lines.append(TRADER_ON_LINE)
	lines.append("World seed %s." % String(record.get("seed_text", str(record["seed"]))))
	return "\n".join(lines)


## The note under the name: shown while it has something to say.
func _say(text: String) -> void:
	_note.text = text
	_note.visible = text != ""


func leave() -> void:
	if _leaving:
		return
	_leaving = true
	# The handicaps (the player's list with them) and the Ironman the player
	# set are kept for the next visit (the smoothness campaign of 2026-12-07,
	# F9); every other choice is kept as the hero sets out, as before.
	setup.remember_handicaps(_ironman_chosen)
	if is_inside_tree() and get_tree().current_scene == self:
		get_tree().change_scene_to_file("res://game/main.tscn")


## THE GAME CLOSED ON THE EMBARK — the window's X, Alt+F4, Cmd+Q, a
## handheld's Exit, a phone's Home (the app paused, which the system may end
## with no further word): the handicaps and the Ironman set are kept as
## [method leave] keeps them (the robustness campaign of 2026-12-07, RS-6).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		setup.remember_handicaps(_ironman_chosen)


## ESCAPE IS `Leave`, as `Back` is on the battle-setup screen — after a
## window that is up, which it closes first.
func _unhandled_input(event: InputEvent) -> void:
	if _leaving or not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if plugins_shown():
		# Escape (a pad's B) is the plugins' window's OK.
		close_plugins()
		return
	if handicaps_shown():
		# Escape is the Handicap window's Done (the cards' page first).
		close_handicaps()
		return
	if settings_shown():
		# Escape is the Campaign Settings' Done.
		close_settings()
		return
	if is_instance_valid(_popup) and not _popup.is_queued_for_deletion():
		UiChrome.dismiss_popup(_popup)
		_popup = null
		return
	leave()


# ------------------------------------------------------------- pieces --

func _panel(inner: Control, panel_name: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = panel_name
	var face := StyleBoxFlat.new()
	face.bg_color = Color(0.09, 0.045, 0.04, 0.82)
	face.border_color = GARNET
	face.set_border_width_all(2)
	face.set_corner_radius_all(6)
	face.set_content_margin_all(12)
	face.shadow_color = Color(0, 0, 0, 0.5)
	face.shadow_size = 6
	panel.add_theme_stylebox_override("panel", face)
	panel.custom_minimum_size.x = PANEL_WIDTH
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = 1.0
	panel.size_flags_vertical = Control.SIZE_FILL
	panel.add_child(inner)
	return panel


## The windows' lines' spacing: 7 since the four rules (2026-10-28; 8
## before), the Magic window's last pixels at 1280 × 800 without the skin.
const COLUMN_GAP := 7


func _column(heading: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", COLUMN_GAP)
	box.add_child(_heading(heading, 24))
	return box


## Lettering in the title face, gold on the dark field.
func _heading(text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	var face := GameSkin.font("font_title")
	if face != null:
		label.add_theme_font_override("font", face)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", GOLD)
	label.add_theme_color_override("font_outline_color", Color8(40, 8, 6))
	label.add_theme_constant_override("outline_size", 4 if size >= 30 else 2)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	return label


## Body lettering, light on the dark field (the menus elsewhere are dark
## on sandstone; this screen is the 1997 portrait screen's dark).
func _text(text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	var face := GameSkin.font("font_body")
	if face != null:
		label.add_theme_font_override("font", face)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", PARCHMENT)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	return label


func _label(text: String) -> Label:
	var label := _text(text, 15)
	label.add_theme_color_override("font_color", DIM)
	return label


func _toggle(text: String, size: Vector2, font_size: int, group: ButtonGroup) -> Button:
	var button := UiChrome.menu_button(text, size, font_size)
	button.toggle_mode = true
	button.button_group = group
	UiChrome.gold_when_chosen(button)
	return button


## One colour's button: its 1997 symbol from `stat_buttons`, or without
## the skin a disc of the colour with its initial, in a gold ring when
## chosen.
func _symbol_button(row: Dictionary, group: ButtonGroup) -> Button:
	var button := Button.new()
	button.name = "Color" + String(row["name"])
	button.toggle_mode = true
	button.button_group = group
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = SYMBOL_SIZE + Vector2(10, 10)
	button.tooltip_text = "%s: %s" % [String(row["name"]), String(row["flavor"])]
	var none := StyleBoxEmpty.new()
	for state in ["normal", "hover", "disabled"]:
		button.add_theme_stylebox_override(state, none)
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color(1, 0.85, 0.5, 0.12)
	ring.border_color = GOLD
	ring.set_border_width_all(3)
	ring.set_corner_radius_all(40)
	button.add_theme_stylebox_override("pressed", ring)
	button.add_theme_stylebox_override("hover_pressed", ring)
	button.add_theme_stylebox_override("focus", OriginalDialog.focus_ring())
	var sheet := GameSkin.texture("stat_buttons")
	var picture: Control
	if sheet != null:
		var symbol := TextureRect.new()
		symbol.texture = ImageTexture.create_from_image(GameSkin.cut(sheet,
			Rect2i(int(row["symbol"]) * SYMBOL_CELL, 0, SYMBOL_CELL, SYMBOL_CELL)))
		symbol.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		symbol.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture = symbol
	else:
		var disc := Panel.new()
		var fill := StyleBoxFlat.new()
		fill.bg_color = COLOR_INKS[String(row["key"])].darkened(0.25)
		fill.set_corner_radius_all(32)
		disc.add_theme_stylebox_override("panel", fill)
		var letter := Label.new()
		letter.text = String(row["name"]).left(1) if row["key"] != "blue" else "U"
		letter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		letter.add_theme_font_size_override("font_size", 28)
		letter.add_theme_color_override("font_color", Color8(20, 14, 12))
		disc.add_child(letter)
		picture = disc
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 5)
	button.add_child(picture)
	button.pressed.connect(choose_color.bind(String(row["key"])))
	return button
