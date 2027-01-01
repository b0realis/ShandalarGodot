class_name AdventurePlayer
extends RefCounted
## THE ADVENTURER AND THEIR WORLD — everything one game of Shandalar keeps,
## in one place (the owner, 2026-10-22: *"a structured commented and human
## readable AdventurePlayer class where all current player data is recorded
## along with all items and stats and current world state"*).
##
## WHAT IS KEPT is what the 1997 game keeps in its save (`magicN.SVE`; the
## layout is in the 1.3 decompilation's `docs/shandalar_save_files.txt`,
## and each field below names its offset there), held our own way and
## saved as JSON a person can read. The duels' own record (the victories,
## what each colour's creatures have learned of the hero's deck, the
## carried lives) is filled by the meetings and their spoils
## ([CreatureMeeting], [DuelSpoils]) through its helpers ([method
## log_victory], [method wins_against], [method learn_deck_colors],
## [method add_card]); the sieges' by [Sieges]; the end's (part C: how the
## adventure ended, the end's record, Arzakon's door and portal, the final
## battle's rule chosen at the Embark) by [FinalBattle].
##
## ONE GAME, ONE FILE NAME: an adventure is named by its hero and a hash of
## the moment it began ([member adventure_id]), and its first save is
## written the moment its world is made ([method autosave]).
##
## SAVED WHOLE, READ SAFELY (campaign of 2026-10-23): a save is written
## whole or not at all, with the last good one kept beside it ([method
## save]); a save is read field by field, so one wrong field costs that
## field and not the adventure ([method from_dict]); and the lists read a
## file only when its bytes changed ([method scan_saves]).

## The save's own name and version, first in every file. VERSION 2 (part C
## stage C3, h5-5): part C's end — the end's marks, "One life" — rides in
## every save, and a build that reads only version 1 kept a save of 2 as
## unreadable ("saved by a newer version") rather than taking it up and
## writing it back without them (a failed One-life adventure alive again,
## a won one's end lost). VERSION 3 (the 0.50.65 bug campaign, k6-3): the
## Embark's card hold, ban list and sieges' pace ([member card_hold],
## [member ban_list], [member sieges]) ride in the hero's record; 0.50.64
## read version 2 and wrote it back without them — an unlimited bag past
## 500 cards came back to the 1997 limit, every card source then refusing.
## Version 3 carries the rules of 2026-10-29 too — the creatures' way, the
## duels' starting life and the ascetic hero ([member creatures], [member
## life_start], [member ascetic]) in the hero's record, the ascetic's half
## meal ([member meal_half]) with the food and the links a siege took
## ([member links_taken]) in the record (0.50.65 is the version that
## brings 3, so one number covers them all).
## Version 5 stores independent regions and expansion progress, with a lifetime
## adventure clock. Version 6 retains task selection and known clues independently
## of journal history. Version 7 separates campaign card packs from optional
## expanded adventures. Older saves preserve evidenced expeditions and visited maps.
## Version 8 (adventure plugins, 2026-11-10) names the lands a campaign ticked,
## `hero.adventures` `[{id, version, name}]` ([member adventures]); a land's
## progress and map whose plugin is missing, or which its installed version
## cannot read, are carried as they are ([AdventureRegions],
## [ExpansionContract]); the mainland's anchorages are `entries` alone. The
## built-in Last Refuge of versions 5–7 was never shipped (the owner,
## 2026-11-10: *"saves with it do not exist in the wild"*): its shapes are
## not read, and a vanilla save of any version loads as it always did.
## Version 8 carries Negative life is survivable too (2026-11-13, before 8
## shipped), `hero.life_checked_at_phase_end` ([member
## life_checked_at_phase_end]); absent, off.
## Version 9 (adventure plugin API 2, 2026-11-21; the owner: *"Yes saves
## work!"*) carries the sites plugins' progress, `sites` ([member sites]), and
## a ticked plugin's kind in its row of `hero.adventures`; a save from before
## reads none and every row an island's. Version 9 also carries Mulligan any
## hand (issue #18, 2026-12-02), `hero.mulligan_any_hand` ([member
## mulligan_any_hand]); absent, off — the version is unchanged. And Random
## quest spell (2026-12-04), `hero.random_quest_spell` ([member
## random_quest_spell]); absent, off — the version unchanged again. And the
## notice distance (2026-12-20), `hero.notice_distance` ([member
## notice_distance]: "modern" or "1997"); absent or another value, Modern —
## the version unchanged. And Food off (2026-12-24), `hero.food_off` ([member
## food_off]); absent, false: the hero eats — the version unchanged. And See a
## borrowed deck (2027-01-01), `hero.borrowed_deck_hidden` ([member
## borrowed_deck_hidden]); absent, false: it may be seen — the version
## unchanged. And the cards lost from a deck (2027-01-01), `carried.lost_cards`
## ([member lost_cards]); absent, none — the version unchanged.
const FORMAT := "shandalar-adventure"
const FORMAT_VERSION := 9
## Where the adventures are saved (tests point it elsewhere): this folder
## — on Android `<files>/adventures/` instead, in the app's corner of the
## shared storage ([method saves_place]).
const SAVES_FOLDER := "user://adventures"
## The app's corner of the shared storage on Android ([method
## GamePaths.android_files_dir]), "" everywhere else; a test stands in for
## the platform through it, as through [member CardPacksScreen.on_android].
static var android_dir := GamePaths.android_files_dir()
static var saves_folder := saves_place(android_dir)
## A folder read beside [member saves_folder] while saves are left in it:
## on Android `user://adventures`, until every save there has moved
## ([method move_saves]); "" when there is none.
static var saves_left := ""
## Whether this run has looked for saves to move ([method settle_saves]).
static var _settled := false
const AUTOSAVE := "autosave"
## The tail of the copy kept of a save's last good version ([method save]).
const BACKUP_TAIL := ".bak"
## The five parts every save must hold as records to be read at all
## ([method readable]); the others may be missing.
const MAIN_PARTS: Array[String] = ["adventure", "hero", "carried", "clocks", "world"]
## The largest count a save is read with (gold, food, the clocks): the
## 1997 game kept them in 32-bit numbers.
const MOST := 0x7FFFFFFF
## THE JOURNAL'S LIMIT: 1997's `AddJournalEntry` (adventure_new_game.c,
## 0x004290e2) writes a line only while fewer than 2,000 are kept. [Ours,
## the owner 2026-10-23: "extend that".] Five times that here: every
## autosave writes the whole journal, measured at about 4 ms a thousand
## lines to save and 8 ms to load, so 10,000 lines cost ~42 ms on leaving a
## place, ~83 ms to load and a ~2 MB file; with no limit at all the saves
## would only ever grow. A full journal keeps its lines and writes no more —
## the record is counted from them ([method duel_record],
## [method HeroStats.record]), so dropping the oldest would take wins away.
const JOURNAL_MOST := 10000

## The five colours in the 1997 game's order (1 black … 5 white, as the
## amulets are kept, `g_amulet_inventory`).
const COLORS: Array[String] = ["black", "blue", "green", "red", "white"]

## THE VICTORY LOG'S LIMIT: 1997 keeps a win only while fewer than 1,000 are
## logged (`AppendDuelVictoryLogEntry`, world_lair_monster_encounter.c
## 326–338) — [method log_victory].
const VICTORIES_MOST := 1000
## THE MAGIC BAG: 1997 keeps at most 500 cards (`deck[500]`); a card won
## with the bag full is lost (`AddCardToDeckSorted`, duel.c 1859–1867) —
## [method add_card]. From 450 the spoils warn ("Your magic bag only holds
## 500 spells…", `@ENCOUNTER_POSTDUEL` 31; the pane's).
const BAG_MOST := 500
## Said when a card is refused for a full bag.
const BAG_FULL := "Your magic bag holds no more spells."
const BAG_WARN := 450
## THE CARD HOLD, chosen at the Embark (the owner, 2026-10-28: "A new
## Embark setting: card hold — '1997 card hold limit' / 'unlimited card
## hold'"; [member card_hold]): [constant HOLD_1997] keeps the bag at
## [constant BAG_MOST] as above — every place a card comes from refuses or
## loses it past that, the spoils warn from [constant BAG_WARN] and a
## dungeon's treasure offers the full bag's swap; [constant HOLD_UNLIMITED]
## takes the limit away everywhere ([method bag_room]), so no full-bag
## word, warning or swap ever comes. An adventure from before the choice:
## the 1997 limit. [ours]
const HOLD_1997 := "1997 limit"
const HOLD_UNLIMITED := "unlimited"
const CARD_HOLDS: Array[String] = [HOLD_1997, HOLD_UNLIMITED]
## THE SIEGES' PACE, chosen at the Embark [ours, the owner's ruling of
## 2026-10-28 on 1997's complaint, "creatures siege towns too much and they
## cannot explore": 1.3's clock came faster with every siege, to one every
## ~30 s of walking with ~15 s to lift it; [member sieges], [Sieges]):
## [constant SIEGES_1997] the clock exactly as 1997's; [constant
## SIEGES_STEADY] (a new adventure's default) the first siege's pace all
## game — the clock's jumps by the difficulty only; [constant SIEGES_RARE]
## the same jumps and the clock stepping half as often (every 64 walking
## ticks, not 32); [constant SIEGES_NONE] no siege ever begins — no town
## lost, no Dominion; the quest still the five castles and Arzakon. An
## adventure from before the choice: as 1997, as it was played.
const SIEGES_1997 := "as 1997"
const SIEGES_STEADY := "steady"
const SIEGES_RARE := "rare"
const SIEGES_NONE := "none"
const SIEGE_PACES: Array[String] = [SIEGES_1997, SIEGES_STEADY, SIEGES_RARE, SIEGES_NONE]
## THE CREATURES' WAY, chosen at the Embark [ours, the owner's ruling of
## 2026-10-29 on the choke points: "Add, default Notice (Recommended)";
## [member creatures], [WorldCreatures]): [constant CREATURES_HUNT] 1997 as
## shipped — every creature steers at the hero from anywhere, every tick;
## [constant CREATURES_NOTICE] (a new adventure's default) 1997's designed,
## never used range and speed switched on (docs/adventure-unused-1997-
## features.md §6–§7): a creature wanders its own lands until the hero
## comes within its range, then hurries at them; some are slowed on certain
## lands. An adventure from before the choice: Hunt, as it was played.
const CREATURES_HUNT := "hunt"
const CREATURES_NOTICE := "notice"
const CREATURE_WAYS: Array[String] = [CREATURES_HUNT, CREATURES_NOTICE]
## THE NOTICE DISTANCE, chosen at the Embark beside "Creatures: Notice"
## [ours, the owner's ruling of 2026-12-20: *"when notice is on lets have
## additional setting for notice distance so the player can decide to use
## modern or shorter 1997 set distance"*; [member notice_distance], [method
## WorldCreatures.notice_scale]]: [constant NOTICE_MODERN] (a new
## adventure's default, and every adventure from before the choice) reads a
## creature's range in world units — twice 1997's own arithmetic, a tile and
## a half for a wizard up to four and a half for a troll or a wyrm;
## [constant NOTICE_1997] reads it as 1997 wrote it, on its own distance —
## half that, three quarters of a tile up to two and a quarter. Read only
## under Notice; kept under Hunt.
const NOTICE_MODERN := "modern"
const NOTICE_1997 := "1997"
const NOTICE_DISTANCES: Array[String] = [NOTICE_MODERN, NOTICE_1997]
## THE DUELS' STARTING LIFE, chosen at the Embark [ours, the owner's ruling
## of 2026-10-29: "Add, default off (Recommended)"; [member life_start],
## [method duel_start_life]): [constant START_LINKS] 1997 as shipped — a
## life for each mana link; [constant START_BASE] 1997's design (§1 of the
## unused features, duel.c 2205–2226, retail Kimpic.c 19685–19697, where
## the links' count then overwrote it): [constant LIFE_BASE], and [constant
## LIFE_BONUSES] for the three World Magics owned, then the links — every
## adventure duel 10 or more higher. An adventure from before the choice:
## links only, as it was played.
const START_LINKS := "links only"
const START_BASE := "base 10 + links"
const LIFE_STARTS: Array[String] = [START_LINKS, START_BASE]
## The base and the World Magics' bonuses `play_duel` set before the links
## overwrote them (duel.c 2209–2217: bits 0x002, 0x800 and 0x080).
const LIFE_BASE := 10
const LIFE_BONUSES := {"Haggler's Coin": 2, "Ring of the Guardian": 3, "Fruit of Sustenance": 5}
## THE MANA LINKS A SIEGE TOOK COME BACK when the town is freed — under the
## sieges' paces that are ours ([constant SIEGES_STEADY], [constant
## SIEGES_RARE], [constant SIEGES_NONE]); under [constant SIEGES_1997] they
## stay lost, as played [ours, the owner's ruling of 2026-10-29: "With
## Steady/Rare (Recommended)"; [member links_taken], [method restore_link]].
const LINKS_RETURN: Array[String] = [SIEGES_STEADY, SIEGES_RARE, SIEGES_NONE]
## "Your mana link here is restored." — said as a freed town's link comes
## back, in 1997's words for the loss ("Your mana tap here is lost.",
## `@NEWSFLASH` 10) turned round [ours].
const LINK_RESTORED := "Your mana link here is restored."

## THE TWELVE WORLD MAGICS, by their bit in the original's bitmap
## (0x22110–0x22111). Each colour's pair is bits 2c and 2c + 1 for colour c
## (1 black … 5 white): the first of the pair is the hero's from the start.
const WORLD_MAGICS: Array[String] = ["Sleight of Hand", "Haggler's Coin",
	"Conjurer's Will", "Amulet of Swampwalk", "Leap of Fate",
	"Tome of Enlightenment", "Quickening", "Fruit of Sustenance",
	"Staff of Thunder", "Dwarven Pick", "Sword of Resistance",
	"Ring of the Guardian"]

## The site types by name ([ShandalarWorld]).
const SITE_KINDS: Array[String] = ["none", "village", "town", "city", "castle", "ruined castle"]


# ------------------------------------------------------------ the game --

## `<name>-<hash>`: the hero's name made safe for a file, and eight hex
## digits of a hash of the name and the moment the adventure began.
var adventure_id := ""
## When the adventure began and when it was last saved (ISO, UTC).
var created := ""
var saved := ""
## The name of the save slot this was last saved into or taken up from
## ([SaveSlots]). Only a slot's own file carries it: the autosave is
## written with none ([method save]), as the load screen shows it as the
## autosave.
var slot_name := ""
## The game version that saved it.
var game_version := ""


# -------------------------------------------------------- who the hero is --

var name := ""
## The face (a PortraitLibrary id) — ours; the 1997 hero was a face set.
var portrait := ""
## The figure on the map, `male` or `female` (gender, 0x224B4).
var walker := "male"
## The figure's colours, `{part: key}` ([HeroColors]) — ours.
var figure_colors := {}
## The hero's colour (starting colour, 0x224B8).
var color := "white"
## 0 Apprentice … 3 Wizard (0x1EA24).
var difficulty := 0
## The three card rules ([member card_rule]).
const RULE_MEANT := "as intended"
const RULE_SHIPPED := "as shipped"
const RULE_CLASSIC := "classic"
const CARD_RULES: Array[String] = [RULE_MEANT, RULE_SHIPPED, RULE_CLASSIC]
## THE CARD RULE, chosen at the Embark (the owner, 2026-10-24: "an on off
## setting during shandalar embark construction", then "one more rule …
## classic MTG rules"; the names are the owner's):
##  - [constant RULE_MEANT] "Adventure limit of cards (as intended in 1997)":
##    the shops and the duel rewards offer no card the deck in use already
##    holds as many copies of as its size allows (1997's
##    `GetRemainingAllowedCardCopies`, [method CardShop.counted_copies]);
##  - [constant RULE_SHIPPED] "No limit (as shipped in 1997)": that rule's
##    count of copies matched no card the hero owned, so it refused none for
##    its copies (only its special and outside-the-base-sets cases stayed);
##  - [constant RULE_CLASSIC] "Classic MTG rules" [ours]: a deck holds four
##    of a card, one of a restricted card (four with Tome of Enlightenment),
##    none of a banned one, basic lands without end ([method
##    DeckModel.classic_allowance]); no one offers a card the hero already
##    owns as many copies of as that allows ([method CardShop.classic_allows]).
## The 1997 deck builder's rule judges the decks under the first two.
var card_rule := RULE_MEANT
## The card rule as the on/off copy limit it began as: on for "as intended",
## off for "as shipped" (setting it chooses one of those two).
var copy_limit: bool:
	get:
		return card_rule == RULE_MEANT
	set(on):
		card_rule = RULE_MEANT if on else RULE_SHIPPED
## The playmat of the hero's duels, `{color, type}` — ours.
var playmat := {}
## The card packs that join this adventure, `[{id, version}]` — ours.
var packs: Array = []
## THE ADVENTURE PLUGINS TICKED AT THE EMBARK (adventure plugins,
## 2026-11-10), `[{id, version, name, title}]`: the version, name and land's
## title the plugin had when it last read the land, the name and title kept
## for the words when it is missing ([method AdventureExpansions.label]). A land is on for the campaign while its
## plugin is installed and valid and its card packs are among [member packs]
## ([method AdventureExpansions.enabled_for]).
var adventures: Array = []
## THE LANDS HELD THIS SESSION (adventure plugins, 2026-11-10): those whose
## saved map or progress the installed version of their plugin cannot read,
## found as the save is read ([method AdventureRegions.read]), id → true —
## carried as they were saved, their ships not sailing, as a missing
## plugin's land ([method AdventureExpansions.held]). Never saved: the next
## load with the old version back reads them again.
var held_lands := {}
## THE SITES PLUGINS' PROGRESS (adventure plugin API 2, 2026-11-21), by
## plugin id: `{uses: {"<site>.<action>": n}, flags: [names], dungeons:
## {"<land>:<dungeon>": slot}}` ([DataSites]). Kept as it is when its plugin
## is missing, so putting it back goes on where it was.
var sites := {}
## The most sites plugins' records a save keeps, and their parts' sizes.
const MOST_SITES := 32
const MOST_SITE_KEYS := 256
## THE FINAL BATTLE'S RULE, chosen at the Embark (the owner, 2026-10-27,
## round P3: "A setting at Embark"; the names are the owner's) — what a lost
## battle against Arzakon leaves ([FinalBattle]):
##  - [constant LIFE_RELOAD] "Reload allowed": the adventure is saved at
##    Arzakon's door as the battle begins ([member at_door]); after the
##    quest-failed end, loading it puts the hero back at the door, the
##    attempt lost written in the record ([member final_attempts], the
##    journal);
##  - [constant LIFE_ONE] "One life": the loss closes the adventure for
##    good, its save marked failed ([member ended]) — and so does leaving
##    or closing the game during the battle (the owner's ruling of
##    2026-10-27: *"True ironman: closing mid-battle ends the adventure as a
##    lost final battle; no way to retry."*; [method FinalBattle.on_load]).
## A win is the same under both. An adventure from before the choice:
## reload allowed. [ours]
const LIFE_RELOAD := "reload allowed"
const LIFE_ONE := "one life"
const LIFE_RULES: Array[String] = [LIFE_RELOAD, LIFE_ONE]
var life_rule := LIFE_RELOAD
## IRONMAN (the owner, 2026-12-05; chosen at the Embark, [member
## AdventureSetup.ironman]; [Ironman]): ONE SAVE, the running one, written
## as the adventure goes — no slots, no Quickslot, no quickload; A DUEL
## CANNOT BE LEFT TO BE FOUGHT AGAIN — leaving or closing the game during
## one, or a crash, counts as its loss when the save is next opened
## ([member duel_under_way]); THE ADVENTURE'S LOSS DELETES ITS SAVE and
## writes a line in the Hall of Fame's fallen list. The final battle is
## "One life". A save from before: off.
var ironman := false
## THE DUEL UNDER WAY of an Ironman adventure: `{kind, ...}` saved as a
## duel begins ([method Ironman.begin_duel]) and cleared as its result is
## applied — a save that opens with it set settles the duel as lost
## ([method Ironman.on_load]). `{}` when none.
var duel_under_way := {}
## AN IRONMAN SAVE'S COUNT, one up at every save: the Hall of Fame keeps the
## adventure's last ([method HallOfFame.ironman_count]), and a copy older
## than it does not open ([method Ironman.stale]).
var save_count := 0
## NOT SAVED: whether [method load_from] read this adventure from its `.bak`
## because the save file itself is there but cannot be read — what a crash
## or a power cut soon after a save can leave; Ironman then opens a `.bak`
## one save behind the Hall's register (the robustness campaign of
## 2026-12-07, R3; [method Ironman.refusal]).
var read_past_damage := false
## The card hold ([constant CARD_HOLDS]; [method bag_room]).
var card_hold := HOLD_1997
## THE BAN LIST the Classic MTG rules read ([constant RULE_CLASSIC];
## [ClassicBans], chosen at the Embark, the owner 2026-10-28): "1998 (the
## original game's)", "1998 + modern" or "modern" — kept under every card
## rule, read only under the Classic one ([method CardShop.classic_rule],
## [method AdventureBuilder._copy_rule], [method StarterDeck.deal]). An
## adventure from before the choice: "1998 + modern", the default.
var ban_list := ClassicBans.DEFAULT
## [QoL] Paid traders include special cards and dungeon treasures from the
## adventure's pool. Town categories and Classic rules still apply. Off
## for new campaigns and older saves unless chosen at the Embark.
var all_trader_cards := false
## The sieges' pace ([constant SIEGE_PACES]; [Sieges]).
var sieges := SIEGES_1997
## The creatures' way ([constant CREATURE_WAYS]; [WorldCreatures]).
var creatures := CREATURES_HUNT
## The notice distance under Notice ([constant NOTICE_DISTANCES];
## [method WorldCreatures.notice_scale]).
var notice_distance := NOTICE_MODERN
## The duels' starting life ([constant LIFE_STARTS]; [method
## duel_start_life]).
var life_start := START_LINKS
## THE ASCETIC HERO, chosen at the Embark [ours, the owner's ruling of
## 2026-10-29: "The option halves food consumption by the hero or other
## words lengthens the time hero can live with food by 2"; [method
## eats_this_step], [HeroWalk]]: off (1997 as shipped) a walking hero eats a
## food every clock step; on, every other step — the half step kept in
## [member meal_half] and saved, so a save and a load never skip or double
## a meal. Fruit of Sustenance's gift in the forests is as it was. An
## adventure from before the choice: off.
var ascetic := false
## FOOD OFF, chosen at the Embark [ours, the owner's word of 2026-12-24:
## *"if off the hero has starting food and it does not deplete whatsoever.
## You can buy still food but it has no mechanic - this is because some
## players perceive this food of 1997 game as grind"*]: true, a walking hero
## never eats ([method eats_this_step]) and never walks hungry, even with no
## food at all ([method hungry_with]) — the ascetic's half meal has nothing
## to halve. Everything that sells, gives or asks for food does as before.
## False, 1997's food. An adventure from before the choice: false.
var food_off := false
## NEGATIVE LIFE IS SURVIVABLE in every duel of the adventure, chosen at the
## Embark [ours, the owner's ruling of 2026-11-13 on issue #13: "Add this
## setting to campaign settings and explain it!"]: on, the 1997 rule (the
## rules fork `life_checked_at_phase_end`, [RulesOptions]) plays whatever
## Options → Rules says — a duelist at 0 life or less loses only as the phase
## ends, so the life gained from a duel's last blow (Spirit Link's) still
## counts, and a dungeon carries it ([method CreatureMeeting.campaign_rules]).
## Off, the Options decide, as before. An adventure from before the choice:
## off.
var life_checked_at_phase_end := false
## MULLIGAN ANY HAND in every duel of the adventure, chosen at the Embark
## [ours, the owner's ruling of 2026-12-02 on issue #18, option A]: on, the
## opening is Magic Battle's — either duelist may throw back any opening
## hand, one card fewer each time ([member MtgGame.mulligan_rule] ""); off,
## 1997's ([constant MtgGame.MULLIGAN_1997]: one free redraw, of a hand
## with no land or nothing but land, or of any hand once the creature's
## such hand went back). Applied by [method
## CreatureMeeting.campaign_rules]. An adventure from before the choice: off.
var mulligan_any_hand := false
## A BORROWED DECK PLAYED UNSEEN, chosen at the Embark [ours, the owner's
## ruling of 2027-01-01 on GitHub issue #59: "maybe via a campaign option
## on/off"]: a creature that says "Why don't you try this deck!" ([constant
## CreatureMeeting.TRY_DECK]) has the hero play a deck of its own. False, the
## hero looks through it as through any deck of theirs ([DuelDeckList]); true,
## 1997's, only the cards drawn say what is in it. The hero's own decks are
## always theirs to read. An adventure from before the choice: false.
var borrowed_deck_hidden := false
## RANDOM QUEST SPELL, chosen at the Embark [ours, the owner's word of
## 2026-12-04: *"keep random quest spell picker on/off (with off
## default)"*]: on, a card quest's town draws the card it takes at random
## among all the hero's cards that fit, on the adventure's dice ([method
## Quests.draw_card_for_quest]), the town's choice "Give a random spell"
## ([method WorldScreen.give_random_quest_card]); off, the hero picks it
## ([QuestCardPane]). An adventure from before the choice: off.
var random_quest_spell := false
## HANDICAPS ([Handicaps]; the owner, 2026-12-06: "player side only!"): the
## rules the player set on themself at the Embark, `{key: value}`, none
## when empty — what the hero's deck may hold, and the Nomad's Bazaar's one
## trade. In the save as `hero.handicaps` (absent: none; the format
## unchanged), read through [method Handicaps.cleaned].
var handicaps := {}


# --------------------------------------------------------------- where --

## The hero's place in world units, 32 to a tile (0x1EAEC, 0x1EAF0).
var position := Vector2i.ZERO
## The way the hero last walked, 1–8 (`g_neighbor_dx/dy`: 1 north … 8
## north-west), 0 before the first step.
var facing := 0
## The walking figure's step, 0 standing, 1–4 walking.
var step := 0
## THE ENTRY LATCH KEPT (the world screen's, [method WorldScreen.walk_to_tile]):
## the tile of the place the hero arrived at and still stands on, (−1, −1)
## for none — saved, so after a Resume or a Load a click on the town just
## left, or the one stood in as the window closed, opens it again and is no
## new arrival: no second "Visited", no quest, trade, hint or shop drawn
## again, no creature pushed back again (the bug campaign c12, h1-1, h1-2).
## Read only for the tile the hero stands on. [ours]
var entered_tile := Vector2i(-1, -1)


# ------------------------------------------------- what the hero carries --

var gold := 0                                   # 0x21D20
var food := 0                                   # 0x21D24
## The ascetic hero's half meal: 1 when the last clock step's food was
## skipped and the next eats ([member ascetic]); 0 otherwise — ours.
var meal_half := 0
## Amulets of each colour (0x21D0C, five counts).
var amulets := {"black": 0, "blue": 0, "green": 0, "red": 0, "white": 0}
## The World Magics owned, by name ([constant WORLD_MAGICS]).
var world_magics: Array[String] = []
## Every card owned, `{card, decks}` — the card's name and which of the
## three decks it is in (0x1420); the first deck dealt by [StarterDeck].
var cards: Array = []
## The deck in use, 0–2 (0x224C4), and the colours it was last played in
## (0x1EA20).
var current_deck := 0
## What [DeckRescue] did to keep the deck in use playable, for the world to
## say once ("" nothing); never saved.
var deck_note := ""
var deck_colors: Array[String] = []
## The three decks' names, "" for `Deck N`, and their notes — ours.
var deck_names: Array[String] = ["", "", ""]
var deck_notes: Array[String] = ["", "", ""]


# ------------------------------------------------------------ the duels --

## THE NEXT DUEL'S LIVES, kept as 1997 keeps them, in two fields that add
## up ([method next_duel_lives]): the extra lives a gift gives — 1997's 1–5
## in `g_next_duel_card_id` (0x224C0): a creature's reward 0x800, the wise
## man's, the Oasis's — …
var next_duel_life := 0
## … and the lives CARRIED from the last duel won with reward 0x1, the life
## the hero ended it with less what they began with — negative when they
## lost life (`g_next_duel_life_delta`, 0x224BC; `@ENCOUNTER_POSTDUEL` 16).
var next_duel_life_carried := 0
## A card the next duel starts with in play, "" for none (0x224C0 above 5).
var next_duel_card := ""
## [Ours] THE LIFE THE PLACES HAVE ADDED for good (a sites plugin's
## `life_bonus` effect, 2026-11-22): 0 to [constant LIFE_BONUS_MOST] from
## all plugins together, counted in [method duel_start_life]. Paid for, so
## it stays when its plugin is gone. Saved only when above 0 (`duels`'
## `life_bonus`; an older game drops it).
var life_bonus := 0
const LIFE_BONUS_MOST := 10
## The first move in the next duel (0x224C0 = 0).
var next_duel_first_move := false
## THE VICTORY LOG (0x21D28): each duel won against a roaming creature,
## `{color, kind, creature}` — the slot's colour (1 black … 5 white, 0 for
## none), the creature's kind ([method CreatureBook.kind]: −1 for an old
## record that named no creature) and its name. 1997 logs a byte `colour·16
## + kind`; the wins against a kind and colour make its creatures flee, stop
## coming, offer riddles and tribute ([method wins_against]), the wins
## against a colour weaken its castle wizard ([method wins_over_color]), and
## all of them the meeting's hand modifier ([method total_wins]).
var duel_victories: Array = []
## WHAT EACH COLOUR'S CREATURES HAVE LEARNED of the hero's deck: by colour
## (index colour − 1, 1 black … 5 white), the colour bits (0x02 black …
## 0x20 white) of the colour sections its creatures add to their decks
## ([CreatureDeck]); 0 until they learn, after a win, the hero's deck
## colours (`g_opponent_deck_color_filter_by_color`, saved, 0 at a new game).
var creature_deck_colors: Array[int] = [0, 0, 0, 0, 0]
## The main colours of the last duel, the hero's and the enemy's (0x2A1D4).
var last_duel_colors := {}


# ---------------------------------------------------------- the record --

## What has happened, `{event, what, x, y, time}` (the journal, 0x224C8);
## the win and loss record is read from it.
var journal: Array = []
## The wizards beaten, by colour (0x221D4).
var defeated_wizards: Array[String] = []
## Lairs explored (0x224AC): the more, the fewer and the stronger the
## creatures met.
var lairs_explored := 0
## The quest under way, `{}` for none (0x21CF8; its fields in [Quests]).
var quest := {}
## The quest the last town visited offers, `{type, destination, color,
## at}` or `{}` (1997's pending offer, unsaved there) ([Quests]).
var quest_offer := {}
## The last town whose services the hero used: a town's quest and its wise
## man's first words are drawn only on a visit to another (1997's
## `g_last_town_services_town_index`, unsaved there).
var last_town := -1
## When each town last gave a quest, on the quest clock, by site slot
## (`"<slot>"`; the town's `quest_restock_timer`).
var town_quests := {}
## What the wise men last said: `{stage, tale, block, …}` ([WiseMan];
## 1997's globals, unsaved there).
var wise_man := {}
## THE LINKS A SIEGE TOOK: the site slots of the towns that were linked
## when a siege took them ([method Sieges.resolve]), until each is freed —
## then, under the paces of [constant LINKS_RETURN], the link comes back
## ([method restore_link]). Saved; a save from before it remembers none,
## so no link returns there. [ours]
var links_taken: Array[int] = []


# ------------------------------------------------------------- the end --
# Part C (the owner's rulings of 2026-10-27, "The end"): 1997 saved nothing
# from the fifth castle on and ended the program after the final battle,
# whatever its result. Ours keeps the end in the save, written by
# [FinalBattle].

## HOW THE ADVENTURE ENDED: "" while it goes on; [constant ENDED_WON] once
## Arzakon is beaten — the world is then at peace ([method at_peace]) and
## the hero may walk on in it (the owner's Q-SAVE: "Saved as won + walk
## on"); [constant ENDED_FAILED] once a final battle is lost under "One
## life" — such a save opens on its end, never the world. The load list
## shows it ([method save_at]).
const ENDED_WON := "won"
const ENDED_FAILED := "failed"
const ENDINGS: Array[String] = [ENDED_WON, ENDED_FAILED]
var ended := ""
## THE END'S RECORD, `{}` until the adventure ends ([method
## FinalBattle.settle]): `{result, score, base, years, lives_start,
## lives_end, difficulty, days, wins, date, attempts, life_rule}` — `result`
## "won" or "failed"; `score` the years Arzakon is banished, for a win
## only; `base` the battles' share before the final one ([method
## FinalBattle.score]); `years` the final battle's; the lives the battle
## began and ended with, `[hero, Arzakon]` (as [DuelReport] keeps them);
## the days on the road and the duels won; when (ISO, UTC); the final
## battles lost before it; the final battle's rule; `left` true when the
## battle was lost by leaving it under "One life" ([method
## FinalBattle.on_load]); `roamed` true once the hero chose to walk on
## after the win ([method FinalBattle.roam]).
var final := {}
## THE FINAL BATTLES LOST AND TAKEN UP AGAIN at Arzakon's door under
## "Reload allowed" — each also a journal line, "Lost to an Arzakon".
var final_attempts := 0
## THE HERO STANDS AT ARZAKON'S DOOR: set as the final battle begins
## ([method FinalBattle.door], the adventure saved then); cleared by a win
## and by the loss under "One life". Under "Reload allowed" a save that
## holds it opens at the door, the battle to fight again (part C's
## finale); under "One life" it means THE BATTLE HAS BEGUN — a save that
## holds it, taken up again, is a lost final battle ([method
## FinalBattle.on_load]).
var at_door := false
## ARZAKON'S PORTAL on the world (the owner's Q-PORTAL: "Return to
## Shandalar first" — "a portal stands on the world"; after the win "The
## Arzakon portal is shown as petrified monument!"; near the map's middle,
## [method FinalBattle.portal_tile]): `{x, y, state}` — the tile it stands
## on, [constant FinalBattle.PORTAL_OPEN] or [constant
## FinalBattle.PORTAL_PETRIFIED]; `{}` for none. Data only: the world
## screen draws it. [ours]
var portal := {}


# ------------------------------------------------------------ the clocks --

## The world's clock: one tick per 60 ms of the world screen (0x1EAF4).
var monster_timer := 0
## The quest and restocking clock (0x224B0), and the siege clock
## (0x224A8): both a step for every 32 ticks the hero walks.
var quest_timer := 0
var siege_timer := 0
var siege_active := false                       # 0x2A220
## Sieges begun and towns fallen, one each (`g_siege_count`): the end's
## score takes it off (dungeonEncounter.c 1856; [method FinalBattle.score]).
## [Ours: 1997 never saved it, so a game loaded counted from 0 again — the
## owner's "sieges counted all game", 2026-10-27.]
var siege_count := 0
## Quickening's ticks left (`Scards[6].worldmagic_duration`): while it
## runs, every step goes a unit further ([WorldMagic]).
var quickening := 0


# ------------------------------------------------------------- the world --

## The world itself: terrain, sites, roads, encounters, what is explored.
var world: ShandalarWorld
## Inactive worlds are snapshots, never live maps or scene trees.
var regions: Dictionary = {}
var expansions: Dictionary = {}
## Lifetime quest-clock steps; -1 supports old in-memory fixtures until first use.
var journey_time := -1
## Current guidance and learned facts survive a full historical journal.
var tracked_task := ""
var known_clues: Array = []
var task_history: Dictionary = {}
var task_sequence := 0
## The seed as the player typed or was given it.
var world_seed_text := ""
## The world's fingerprint when it was made, before a tile was explored
## ([method ShandalarWorld.fingerprint]): the world can be checked against
## its recipe.
var made_fingerprint := ""
## The adventure's dice: they go on from where the world left them
## ([member ShandalarWorld.rand_state]).
var dice := 0
## The towns' card shops, by site slot (`"<slot>"`): `{cards, restock}` —
## the cards on offer ("" for a place sold), and when each sold place may
## be filled again on the quest clock ([CardShop]; 1997 kept them per
## town, `card_slots`, `card_restock_timers`).
var shops := {}
## The roaming creatures and lairs (0x1EA2C, `ShandalarMonsterSlot`: six
## roaming slots and the besieger's), none until they are made — slots 0–5
## roaming ([WorldLairs], [WorldCreatures]), 7 the creature besieging a city
## ([WorldMagic]):
##  - a lair `{slot, kind: "lair", x, y, color}`;
##  - a creature `{slot, kind: "creature", creature, x, y, color, heading,
##    frame}` — its row of the creature book (1–54), its place in world
##    units, its slot's colour (1 black … 5 white), the way it last went
##    (0–8, 0 just come) and its walk's frame (0 standing, 1–4); the
##    besieger also `town`, the site it besieges.
var monsters: Array = []


# ------------------------------------------------------ a new adventure --

## A NEW ADVENTURE from the Embark screen's [param record]
## ([method AdventureSetup.resolve]) and the [param world] made from it:
## what the 1997 game gives a new hero (`InitializeNewGameState`, 1.3) —
## gold, food, an amulet of their colour and (3 − difficulty) more of
## colours drawn by the dice, their first deck ([StarterDeck]) and their
## colour's first World Magic — standing where the world puts them.
static func begin(record: Dictionary, made: ShandalarWorld) -> AdventurePlayer:
	var player := AdventurePlayer.new()
	var hero: Dictionary = record.get("hero", {})
	var start: Dictionary = record.get("start", {})
	player.name = String(hero.get("name", ""))
	player.portrait = String(hero.get("portrait", ""))
	player.walker = String(hero.get("walker", "male"))
	player.figure_colors = HeroColors.cleaned(hero.get("figure_colors", {}))
	player.color = String(record.get("color", "white"))
	player.difficulty = int(record.get("difficulty", 0))
	player.card_rule = card_rule_of(record.get("card_rule"), record.get("copy_limit", true))
	player.life_rule = life_rule_of(record.get("life_rule"))
	player.ironman = _flag(record.get("ironman"))
	if player.ironman:
		player.life_rule = LIFE_ONE
	player.card_hold = card_hold_of(record.get("card_hold"))
	player.ban_list = ClassicBans.key_of(record.get("ban_list"))
	player.all_trader_cards = _flag(record.get("all_trader_cards"))
	player.sieges = sieges_of(record.get("sieges"))
	player.creatures = creatures_of(record.get("creatures"))
	player.notice_distance = notice_distance_of(record.get("notice_distance"))
	player.life_start = life_start_of(record.get("life_start"))
	player.ascetic = record.get("ascetic") is bool and bool(record.get("ascetic"))
	player.food_off = _flag(record.get("food_off"))
	player.life_checked_at_phase_end = _flag(record.get("life_checked_at_phase_end"))
	player.mulligan_any_hand = _flag(record.get("mulligan_any_hand"))
	player.borrowed_deck_hidden = _flag(record.get("borrowed_deck_hidden"))
	player.random_quest_spell = _flag(record.get("random_quest_spell"))
	player.handicaps = Handicaps.cleaned(record.get("handicaps"))
	player.playmat = (record.get("playmat", {}) as Dictionary).duplicate(true)
	player.packs = (record.get("packs", []) as Array).duplicate(true)
	player.adventures = _cleaned_adventures(record.get("adventures"))
	player.world_seed_text = String(record.get("seed_text", str(record.get("seed", 0))))
	player.game_version = String(ProjectSettings.get_setting("application/config/version", ""))
	var now := Time.get_unix_time_from_system()
	player.created = Time.get_datetime_string_from_unix_time(int(now), false) + "Z"
	player.adventure_id = make_id(player.name, int(now * 1000.0))
	player.world = made
	player.made_fingerprint = made.fingerprint()
	player.position = made.start
	player.gold = int(start.get("gold", 0))
	player.food = int(start.get("food", 0))
	# The amulets: one of the hero's colour, then the rest of colours drawn
	# with the original's `internal_rand(5) + 1`, on the adventure's dice.
	var rolls := MsvcRandom.new(made.rand_state)
	player.amulets[player.color] = 1
	for extra in maxi(int(start.get("amulets", 1)) - 1, 0):
		var drawn: String = COLORS[rolls.below(5)]
		player.amulets[drawn] = int(player.amulets[drawn]) + 1
	# The first deck (ours after the amulets; 1997 dealt it first), every
	# card in Deck 1 as `InitializeNewGameState` marks them.
	# Under handicaps, dealt within them ([method StarterDeck.deal]).
	for card_name in StarterDeck.deal(player.color, player.difficulty, rolls,
			player.card_rule == RULE_CLASSIC, player.ban_list, player.handicaps):
		player.cards.append({"card": card_name, "decks": [0]})
	player.dice = rolls.state
	var own := AdventureSetup.color_number(player.color)
	player.world_magics.append(WORLD_MAGICS[own * 2])
	made.explore_around(made.start_tile())
	player.treasures_by_the_ban_list()
	return player


## THE DUNGEONS' TREASURES UNDER THE BAN LIST [ours, the owner's ruling of
## 2026-10-28, "Skip it" — the 0.50.65 bug campaign]: under the Classic MTG
## rules ([constant RULE_CLASSIC]) a treasure of the 28 ([constant
## ShandalarWorld.DUNGEON_CARDS]) the adventure's list bans ([member
## ban_list], [method ClassicBans.is_banned] — Mind Twist under "1998" and
## "1998 + modern") is never placed in a dungeon: the dungeon holds another
## of the 28 instead — one the list allows and the dungeon does not hold
## yet — as every other card source gives another card. Drawn on the
## world's own generator (at [member ShandalarWorld.seed], dungeon by
## dungeon), never on the adventure's dice: the same world and list give
## the same dungeons, at the Embark ([method begin]) and on loading a save
## from before ([method from_dict]). Nothing changes when the list bans none
## of the 28 — under the other card rules, and under "Modern", which frees
## Mind Twist: 1997's placement.
func treasures_by_the_ban_list() -> void:
	if card_rule != RULE_CLASSIC or world == null:
		return
	var allowed: Array[int] = []
	for k in ShandalarWorld.DUNGEON_CARDS.size():
		if not ClassicBans.is_banned(String(ShandalarWorld.DUNGEON_CARDS[k][1]), ban_list):
			allowed.append(k)
	if allowed.size() == ShandalarWorld.DUNGEON_CARDS.size():
		return
	var dice := MsvcRandom.new(world.seed)
	for slot in world.encounters:
		var held: Array = (slot as Dictionary).get("cards", [])
		for i in held.size():
			if int(held[i]) in allowed:
				continue
			var choices: Array[int] = []
			for k in allowed:
				if not k in held:
					choices.append(k)
			held[i] = choices[dice.below(choices.size())] if not choices.is_empty() else -1
		while -1 in held:
			held.erase(-1)
	# The dungeons' records written in place ([method ShandalarWorld.touch]).
	world.touch()


## `<name>-<hash>` for [param hero_name] at [param unix_ms]: letters and
## digits of the name (others as `-`), and the 32-bit FNV-1a hash of the
## name and the moment, in hex.
static func make_id(hero_name: String, unix_ms: int) -> String:
	var slug := ""
	for i in hero_name.length():
		var c := hero_name.unicode_at(i)
		var plain := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122)
		slug += hero_name[i] if plain else "-"
	while slug.contains("--"):
		slug = slug.replace("--", "-")
	slug = slug.strip_edges().trim_prefix("-").trim_suffix("-")
	if slug == "":
		slug = "hero"
	var value := 2166136261
	for byte in ("%s|%d" % [hero_name, unix_ms]).to_utf8_buffer():
		value = ((value ^ byte) * 16777619) & 0xFFFFFFFF
	return "%s-%08x" % [slug, value]


# ------------------------------------------------------------ the stats --

## The difficulty by name.
func difficulty_name() -> String:
	return AdventureSetup.DIFFICULTIES[clampi(difficulty, 0, 3)]


## Whether the hero owns the World Magic [param magic_name].
func owns(magic_name: String) -> bool:
	return magic_name in world_magics


## Whether a gift for the next duel already waits — extra lives, the
## first move or a card in play (1997's one `g_next_duel_card_id`): a new
## gift of that kind is not given while one waits. (The lives carried are
## another field of 1997's, and no gift.)
func duel_gift_waiting() -> bool:
	return next_duel_life != 0 or next_duel_first_move or next_duel_card != ""


## THE LIVES THE NEXT DUEL ADDS to the hero's (or takes): the gift's and the
## ones carried (`play_duel`, duel.c 2213–2221, adds both).
func next_duel_lives() -> int:
	return next_duel_life + next_duel_life_carried


## EVERY NEXT-DUEL BONUS SPENT, as 1997 clears them after any duel, won,
## lost or drawn (visitLocation.c 2196–2231; the carried lives already as
## the duel begins, duel.c 2223).
func clear_duel_gifts() -> void:
	next_duel_life = 0
	next_duel_life_carried = 0
	next_duel_card = ""
	next_duel_first_move = false


# ------------------------------------------------------------- the end --

## THE WORLD AT PEACE: Arzakon beaten and the hero walking on (the owner,
## 2026-10-27: *"If you return to roam you can still explore only other
## cretures do not hunt you always, some do not or are passive and do not
## cocer towns etc - the game is passive just letting you battle creatires
## or explore the unexplored."*): no siege begins or falls ([Sieges]), and
## the creatures of every colour walk again, each of its own temper — some
## hunt the hero, some wander, some stand ([WorldCreatures]). [ours]
func at_peace() -> bool:
	return ended == ENDED_WON


## THE SCORE SO FAR — the years the battles fought so far would banish
## Arzakon for, computed as the end computes it ([method FinalBattle.score];
## 1997 computed it only after the fifth wizard): for the hero's record
## page (the owner's Q-RANK, "the score so far shown on the hero's record
## page"). It may be below zero; the end shows no less than 0 ([method
## FinalBattle.shown]). [ours]
func score_so_far() -> int:
	return FinalBattle.score(self)


## The final battle's rule [param value] names ([constant LIFE_RULES]), else
## "Reload allowed" (an adventure from before the choice).
static func life_rule_of(value: Variant) -> String:
	return String(value) if value is String and String(value) in LIFE_RULES else LIFE_RELOAD


## The card hold [param value] names ([constant CARD_HOLDS]), else the 1997
## limit (an adventure from before the choice).
static func card_hold_of(value: Variant) -> String:
	return String(value) if value is String and String(value) in CARD_HOLDS else HOLD_1997


## The sieges' pace [param value] names ([constant SIEGE_PACES]), else as
## 1997 (an adventure from before the choice, or a value no pace has).
static func sieges_of(value: Variant) -> String:
	return String(value) if value is String and String(value) in SIEGE_PACES else SIEGES_1997


## The creatures' way [param value] names ([constant CREATURE_WAYS]), else
## Hunt (an adventure from before the choice, or a value no way has).
static func creatures_of(value: Variant) -> String:
	return String(value) if value is String and String(value) in CREATURE_WAYS else CREATURES_HUNT


## The notice distance [param value] names ([constant NOTICE_DISTANCES]),
## else Modern (an adventure from before the choice, or a value no distance
## has).
static func notice_distance_of(value: Variant) -> String:
	return String(value) if value is String and String(value) in NOTICE_DISTANCES else NOTICE_MODERN


## The duels' starting life [param value] names ([constant LIFE_STARTS]),
## else links only (an adventure from before the choice).
static func life_start_of(value: Variant) -> String:
	return String(value) if value is String and String(value) in LIFE_STARTS else START_LINKS


# ------------------------------------------- the Embark's rules, applied --

## THE LIFE BEFORE THE LINKS: 0 under "Links only"; under "Base 10 + links"
## [constant LIFE_BASE] and each [constant LIFE_BONUSES] World Magic owned
## (duel.c 2209–2217).
func life_base() -> int:
	if life_start != START_BASE:
		return 0
	var base := LIFE_BASE
	for magic in LIFE_BONUSES:
		if owns(String(magic)):
			base += int(LIFE_BONUSES[magic])
	return base


## THE LIFE EVERY ADVENTURE DUEL STARTS FROM, before the next duel's lives:
## [method life_base], the mana links ([method mana_links]) and what the
## places added for good ([member life_bonus], ours) — 1997's
## `CountDuelPoolEligibleTowns` under "Links only". THE ONE READER: a
## meeting's, a lair's, a ruled town's, a dungeon room's (its life pool
## counts from it), a castle's and the final battle's life
## ([method CreatureMeeting.hero_life], [method DungeonDuels.life_parts]),
## the carried lives' start ([DuelSpoils]) and the purse's life on the
## pre-duel screens ([method EncounterStage.purse]).
func duel_start_life() -> int:
	return life_base() + mana_links() + clampi(life_bonus, 0, LIFE_BONUS_MOST)


## Whether a link a siege took comes back with its town ([constant
## LINKS_RETURN]).
func links_return() -> bool:
	return sieges in LINKS_RETURN


## A SIEGE TOOK TOWN [param slot] while it was linked ([method
## Sieges.resolve]): remembered in [member links_taken].
func note_link_taken(slot: int) -> void:
	if slot >= 0 and not slot in links_taken:
		links_taken.append(slot)


## TOWN [param slot] FREED (its guard beaten, [method RuledTowns.settle];
## its wizard beaten, [method Sieges.free_all]): forgotten from [member
## links_taken], and its link set again when [method links_return]. True
## when the link came back.
func restore_link(slot: int) -> bool:
	if not slot in links_taken:
		return false
	links_taken.erase(slot)
	if not links_return() or world == null:
		return false
	TownStatus.put(world, slot, TownStatus.LINKED)
	return true


## WHETHER THIS CLOCK STEP'S FOOD IS EATEN ([HeroWalk], every 32nd tick a
## hero walks with food): always, unless the hero is ascetic ([member
## ascetic]) — then every other step, the half kept in [member meal_half] —
## and never with food off ([member food_off]), the half left as it is.
func eats_this_step() -> bool:
	if food_off:
		return false
	if not ascetic:
		return true
	meal_half = 1 - clampi(meal_half, 0, 1)
	return meal_half == 0


## WHETHER THE HERO WALKS HUNGRY, slower ([method HeroWalk.pace]), with
## [param left] food: with none, as in 1997 — never with food off ([member
## food_off]).
func hungry_with(left: int) -> bool:
	return left == 0 and not food_off


# ------------------------------------------------------- the duels' record --

## A WIN LOGGED over creature [param row] met as colour [param hue] (the
## slot's: 1 black … 5 white): its kind and name with it. False when the
## log is full ([constant VICTORIES_MOST]) — 1997 then logs no more.
func log_victory(row: int, hue: int) -> bool:
	if duel_victories.size() >= VICTORIES_MOST:
		return false
	duel_victories.append({"color": hue, "kind": CreatureBook.kind(row), "creature": CreatureBook.name_of(row)})
	return true


## The wins logged against creatures of kind [param creature_kind] met as
## colour [param hue] — 1997's count of the log's `colour·16 + kind`
## (world_lair_monster_encounter.c 1742–1752): kinds are shared across rows
## (beating Centaur Shamans on black land counts against black Mandurangs).
func wins_against(creature_kind: int, hue: int) -> int:
	var count := 0
	for win in duel_victories:
		if int(win.get("kind", -1)) == creature_kind and int(win.get("color", 0)) == hue:
			count += 1
	return count


## The wins logged against creatures met as colour [param hue], of any kind
## (a castle wizard's life, duel.c 2245–2256).
func wins_over_color(hue: int) -> int:
	var count := 0
	for win in duel_victories:
		if int(win.get("color", 0)) == hue:
			count += 1
	return count


## Every win logged (the meeting's hand modifier,
## world_lair_monster_encounter.c 2114–2121).
func total_wins() -> int:
	return duel_victories.size()


## The colour bits colour [param hue]'s creatures have learned of the hero's
## deck ([member creature_deck_colors]), 0 for none or no colour.
func learned_deck_colors(hue: int) -> int:
	return creature_deck_colors[hue - 1] if hue >= 1 and hue <= 5 else 0


## Colour [param hue]'s creatures learn [param bits], the hero's deck colours
## (0x02 black … 0x20 white; `.vNone`'s 0x01 is never learned).
func learn_deck_colors(hue: int, bits: int) -> void:
	if hue >= 1 and hue <= 5:
		creature_deck_colors[hue - 1] = bits & CreatureDeck.PLAYED_BITS


# --------------------------------------------------------------- the cards --

## The cards of the deck in use ([member current_deck]), by name — only
## those the game knows (0.60.13 bug campaign, h3-1: a card of a pack
## switched off or gone went into every duel's deck and dropped out of it
## with an error; no duel counts it now, as the adventure's deck builder
## already left it off its surface, [method AdventureBuilder.write_back]).
## [param with_unknown] keeps them, for a check that must refuse such a deck.
func deck_cards(with_unknown := false) -> Array[String]:
	var out: Array[String] = []
	for card in cards:
		if (card.get("decks", []) as Array).has(current_deck) \
				and (with_unknown or CardRegistry.has_card(String(card["card"]))):
			out.append(String(card["card"]))
	return out


## Whether the bag has a limit: the 1997 card hold ([member card_hold]).
func bag_limited() -> bool:
	return card_hold != HOLD_UNLIMITED


## The cards the bag still holds room for ([constant BAG_MOST]) — without
## end ([constant MOST]) under "Unlimited card hold". Every place that gives
## a card asks here or through [method add_card].
func bag_room() -> int:
	if not bag_limited():
		return MOST
	return maxi(BAG_MOST - cards.size(), 0)


## A CARD WON OR FOUND joins the hero's cards, in no deck, as 1997's
## `AddCardToDeckSorted` (duel.c 1837–1867) adds it: false, and the card
## lost, when the bag already holds [constant BAG_MOST] (under the 1997 card
## hold; never under "Unlimited card hold", [method bag_room]). A rare or special
## card (rarity 3 or more, `GetCardRarity`) is written in the journal,
## "Acquired spell: %s" (`@LOGSTRINGS` 11). [Ours: 1997 slip — it wrote the
## line before it found the bag full, for a card then lost; written here
## only for a card kept.]
func add_card(card_name: String) -> bool:
	if card_name == "" or bag_room() < 1:
		return false
	cards.append({"card": card_name, "decks": []})
	if _rarity(card_name) >= 3:
		log_event("card", "Acquired spell: %s" % card_name, {"card": card_name})
	return true


# --- the cards lost from a deck (GitHub issue #60, 2027-01-01) ---
## THE CARDS A DUEL TOOK OUT OF THE HERO'S DECKS [ours; a player: *"is there
## any way that the game saves the previous lost ante in the deck, in case we
## go to town and try to replace it"*]: a record for each card and deck,
## `{card, deck, had, foe, day}` — `had` the copies deck `deck` held with it —
## oldest first, at most [constant LOST_MOST]. Written where a card is taken
## for good: a stake ([method CreatureMeeting.lose_stake]), an ante or an
## owner change settled ([method DuelSpoils.settle_exchanges]). The Deck
## Builder says them ([method AdventureBuilder.lost_line]) until the deck
## holds as many copies again ([method settle_lost]) or the player lets them
## go ([method forget_lost]).
var lost_cards: Array = []
const LOST_MOST := 60
## "Lost to a Witch: Shapeshifter" ([method _log_lost]).
const LOST_LINE := "%s: %s"


## The cards at [param places] of [member cards] are about to be lost to
## [param foe] ("the Witch"): noted for every deck each was in.
func note_lost(places: Array[int], foe: String) -> void:
	var holds := {}
	for at in places:
		if at < 0 or at >= cards.size():
			continue
		var card_name := String((cards[at] as Dictionary).get("card", ""))
		for deck: Variant in (cards[at] as Dictionary).get("decks", []):
			var key := [card_name, int(deck)]
			if not holds.has(key):
				holds[key] = copies_in(card_name, int(deck))
			lost_cards.append({"card": card_name, "deck": int(deck), "had": int(holds[key]), "foe": foe,
				"day": journey_steps() / WorldStatus.DAY})
			holds[key] = int(holds[key]) - 1
	while lost_cards.size() > LOST_MOST:
		lost_cards.pop_front()
	_log_lost(places, foe)


## THE JOURNAL NAMES THE CARDS: in the line the lost duel has just written
## ("Lost to a Witch: Shapeshifter"), else in one of its own — a riddle
## missed, a ruled town's duel, an owner change in a duel won.
func _log_lost(places: Array[int], foe: String) -> void:
	var names := PackedStringArray()
	for at in places:
		if at >= 0 and at < cards.size():
			names.append(String((cards[at] as Dictionary).get("card", "")))
	if names.is_empty():
		return
	var last: Dictionary = journal.back() if not journal.is_empty() and journal.back() is Dictionary else {}
	if last.get("event", "") == "duel" and last.get("won") == false and not last.has("ironman") \
			and not last.has("lost") and int(last.get("time", -1)) == monster_timer:
		last["text"] = LOST_LINE % [last["text"], ", ".join(names)]
		last["lost"] = Array(names)
	else:
		log_event("card", LOST_LINE % ["Lost to %s" % foe if foe != "" else "Lost", ", ".join(names)],
			{"lost": Array(names)})


## The copies of [param card_name] in deck [param deck].
func copies_in(card_name: String, deck: int) -> int:
	var count := 0
	for entry in cards:
		if String((entry as Dictionary).get("card", "")) == card_name \
				and ((entry as Dictionary).get("decks", []) as Array).has(deck):
			count += 1
	return count


## The decks changed: a card lost that its deck holds again is no longer
## said, whatever becomes of it later.
func settle_lost() -> void:
	lost_cards = lost_cards.filter(func(row: Dictionary) -> bool:
		return copies_in(String(row["card"]), int(row["deck"])) < int(row["had"]))


## The cards deck [param deck] lost are let go.
func forget_lost(deck: int) -> void:
	lost_cards = lost_cards.filter(func(row: Dictionary) -> bool: return int(row["deck"]) != deck)


## [param value] of a save as [member lost_cards]: only whole records.
static func _lost_of(value: Variant) -> Array:
	var out: Array = []
	for row: Variant in (value if value is Array else []):
		if not row is Dictionary or not row.get("card") is String or not row.get("foe", "") is String:
			continue
		var numbers := {}
		for key in ["deck", "had", "day"]:
			var number: Variant = row.get(key)
			if (number is int or number is float) and absf(float(number)) < 1000000.0:
				numbers[key] = int(number)
		if numbers.size() < 3 or int(numbers["deck"]) < 0 or int(numbers["had"]) < 1:
			continue
		out.append({"card": row["card"], "deck": numbers["deck"], "had": numbers["had"],
			"foe": row.get("foe", ""), "day": numbers["day"]})
		if out.size() >= LOST_MOST:
			break
	return out
# --- end the cards lost ---


## A card's 1997 rarity (`GetCardRarity`: special 4 for the Astral cards and
## those made for ante, else the program's own; [method
## CardShop.shop_rarity]), 0 for a card the game does not know.
static func _rarity(card_name: String) -> int:
	if not CardRegistry.has_card(card_name):
		return 0
	return CardShop.shop_rarity(CardValue.facts(CardRegistry.get_card(card_name)))


## THE HERO'S MANA LINKS: the linked towns and cities no wizard holds, each
## a life in a duel ([method TownStatus.mana_links]; the sites keep them —
## a save's `mana_links` is that count, for a reader of the file).
func mana_links() -> int:
	return TownStatus.mana_links(world) + AdventureRegions.extra_links(self)


## Wins and losses, read from the journal (event 2, `won` true or false).
func duel_record() -> Dictionary:
	var won := 0
	var lost := 0
	for entry in journal:
		if String(entry.get("event", "")) == "duel":
			if bool(entry.get("won", false)):
				won += 1
			else:
				lost += 1
	return {"won": won, "lost": lost}


## A line for the journal: [param event] (`duel`, `magic`, `quest`,
## `saved`, `freed`, `treasure`, …), what happened in the 1997 game's
## words ([param text], `@LOGSTRINGS`), where and when (the world's clock
## and the day on the road), and [param more] ([HeroStats.record]). Not
## written when the journal is full ([constant JOURNAL_MOST]).
func journey_steps() -> int:
	return quest_timer if journey_time < 0 else journey_time


func log_clue(text: String, kind := "clue") -> void:
	var region := AdventureRegions.id(world)
	text = text.replace("\n", " ").strip_edges()
	if text.is_empty(): return
	AdventureTasks.remember(self, text, kind)
	for entry in journal:
		if entry.get("event", "") == kind and entry.get("region", "mainland") == region and entry.get("text", "") == text: return
	log_event(kind, text, {"highlight": true})


func log_event(event: String, text: String, more := {}) -> void:
	if journal.size() >= JOURNAL_MOST:
		return
	var entry :={"event": event, "text": text, "x": position.x, "y": position.y, "time": monster_timer,
		"day": journey_steps() / WorldStatus.DAY, "region": AdventureRegions.id(world)}
	entry.merge(more)
	journal.append(entry)


## The amulets in all.
func amulet_count() -> int:
	var count := 0
	for key in amulets:
		count += int(amulets[key])
	return count


## The hero's tile.
func tile() -> Vector2i:
	return Vector2i(position.x / 32, position.y / 32)


# ---------------------------------------------------------- the save --

## The adventure as a dictionary, every part named, for JSON.
func to_dict(include_regions := true) -> Dictionary:
	var grid: Array[String] = []
	for y in ShandalarWorld.TILES * 2:
		grid.append(world.page.slice(y * ShandalarWorld.PAGE_WIDTH,
			y * ShandalarWorld.PAGE_WIDTH + ShandalarWorld.TILES).hex_encode())
	var sites: Array = []
	for slot in world.sites.size():
		var site: Dictionary = world.sites[slot]
		sites.append({"slot": slot, "kind": SITE_KINDS[clampi(int(site["type"]), 0, 5)],
			"type": int(site["type"]), "x": int(site["x"]), "y": int(site["y"]),
			"trade": int(site["trade"]), "status": int(site["status"])})
	var out := {
		"format": FORMAT,
		"version": FORMAT_VERSION,
		"regions": regions if include_regions else {},
		"expansions": expansions if include_regions else {},
		"sites": self.sites,
		"journey": {"time": journey_steps()},
		"tasks": {"selected": tracked_task, "clues": known_clues, "history": task_history, "sequence": task_sequence},
		"about": "One adventure in the world of Shandalar: the hero, what they carry, their record, the clocks, and the world as it now stands. The world's grid is 128 rows of 64 tile bytes in hex: rows 0-63 the tiles (terrain in the low four bits; 0x10 a site, 0x20 a road, 0x40 a dungeon, 0x80 explored), rows 64-127 the roads leaving each tile, a bit per direction.",
		"adventure": {"id": adventure_id, "created": created, "saved": saved, "game_version": game_version,
			"slot_name": slot_name},
		"hero": {"name": name, "portrait": portrait, "figure": walker,
			"figure_colors": figure_colors, "color": color,
			"difficulty": difficulty, "difficulty_name": difficulty_name(),
			"card_rule": card_rule, "copy_limit": card_rule != RULE_SHIPPED, "life_rule": life_rule,
			"ironman": ironman, "duel_under_way": duel_under_way, "save_count": save_count,
			"card_hold": card_hold, "ban_list": ban_list, "all_trader_cards": all_trader_cards,
			"sieges": sieges,
			"creatures": creatures, "notice_distance": notice_distance,
			"life_start": life_start, "ascetic": ascetic, "food_off": food_off,
			"life_checked_at_phase_end": life_checked_at_phase_end,
			"mulligan_any_hand": mulligan_any_hand, "borrowed_deck_hidden": borrowed_deck_hidden,
			"random_quest_spell": random_quest_spell, "handicaps": handicaps,
			"playmat": playmat, "packs": packs, "adventures": adventures},
		"where": {"x": position.x, "y": position.y, "tile": [tile().x, tile().y],
			"facing": facing, "entered": [entered_tile.x, entered_tile.y]},
		"carried": {"gold": gold, "food": food, "meal_half": meal_half, "amulets": amulets,
			"world_magics": world_magics, "cards": cards, "current_deck": current_deck,
			"deck_names": deck_names, "deck_notes": deck_notes, "deck_colors": deck_colors,
			"lost_cards": lost_cards},
		"duels": {"next_duel_life": next_duel_life, "next_duel_life_carried": next_duel_life_carried,
			"next_duel_card": next_duel_card,
			"next_duel_first_move": next_duel_first_move,
			"victories": duel_victories, "creature_deck_colors": _by_color(creature_deck_colors),
			"last_duel_colors": last_duel_colors,
			"mana_links": mana_links(), "record": duel_record()},
		"record": {"journal": journal, "defeated_wizards": defeated_wizards,
			"lairs_explored": lairs_explored, "quest": quest, "quest_offer": quest_offer,
			"last_town": last_town, "town_quests": town_quests, "wise_man": wise_man,
			"links_taken": links_taken},
		"clocks": {"monster_timer": monster_timer, "quest_timer": quest_timer,
			"siege_timer": siege_timer, "siege_active": siege_active,
			"siege_count": siege_count, "quickening": quickening},
		"end": {"ended": ended, "final": final, "final_attempts": final_attempts,
			"at_door": at_door, "portal": portal, "score_so_far": score_so_far()},
		"world": {
			"expansion": world.expansion,
			"seed": world.seed, "seed_text": world_seed_text, "slot_start": world.slot_start,
			"color": world.color, "difficulty": world.difficulty,
			"generator": "1997 (1.3)" if AdventureRegions.id(world) == AdventureRegions.MAINLAND \
				else String(AdventureExpansions.definition(AdventureRegions.id(world)).get("generator", "plugin " + AdventureRegions.id(world))),
			"made_fingerprint": made_fingerprint, "dice": dice,
			"start": [world.start.x, world.start.y],
			"grid": grid,
			"sites": sites,
			"world_magic_sites": world.world_magic_sites,
			"encounters": world.encounters,
			"lair_respawn": world.lair_respawn,
			"monsters": monsters,
			"shops": shops,
		},
	}
	# Only when a place added any: a save without it is the save it was.
	if life_bonus > 0:
		out["duels"]["life_bonus"] = clampi(life_bonus, 0, LIFE_BONUS_MOST)
	return out


## THE ADVENTURE FROM A SAVE, or null when [param data] is not one this
## game can read ([method readable]).
##
## READ FIELD BY FIELD (campaign of 2026-10-23): one wrongly typed field —
## a deck's names written as a word, the amulets as a list — made the
## whole save unreadable, while broken records (a creature that is not a
## record, a card without its name) loaded and then flooded the world with
## errors. Now each field is taken only when it is of its kind, its
## default otherwise; a record the world reads is kept only when it is
## whole; places and indices are held to the world; and the rest of the
## save is kept. A save from before a newer field reads that field's
## default, as it always did. [ours]
static func from_dict(data: Dictionary) -> AdventurePlayer:
	if not readable(data):
		return null
	var where := _object(data.get("where"))
	var saved_world: Dictionary = data["world"]
	var made := _world_from(saved_world, Vector2i(_number(where.get("x")), _number(where.get("y"))))
	var player := AdventurePlayer.new()
	player.world = made

	_read_game(player, data["adventure"])
	_read_hero(player, data["hero"])
	_read_where(player, where)
	_read_carried(player, data["carried"])
	_read_duels(player, _object(data.get("duels")))
	_read_record(player, _object(data.get("record")))
	_read_clocks(player, data["clocks"])
	_read_end(player, _object(data.get("end")))
	player.world_seed_text = _text(saved_world.get("seed_text"), str(made.seed))
	player.made_fingerprint = _text(saved_world.get("made_fingerprint"))
	player.dice = _number(saved_world.get("dice"), made.rand_state)
	player.monsters = _cleaned_monsters(saved_world.get("monsters"), made)
	player.shops = _cleaned_shops(saved_world.get("shops"), made)
	# A Classic adventure from before the ruling: a banned treasure still
	# in a dungeon replaced as the Embark now replaces it.
	player.treasures_by_the_ban_list()
	player.sites = _cleaned_sites(data.get("sites"))
	AdventureRegions.read(player, data)
	AdventureExpansions.note_versions(player)
	AdventureExpansions.sync_choices(player)
	AdventureTasks.read(player, data.get("tasks"))
	# A save whose deck in use holds no card to stake while the hero owns
	# one (0.70.11 campaign, bugs3 #1): rescued as it is read ([DeckRescue]).
	DeckRescue.rescue(player)
	return player


## Whether [param data] is a save this game reads: its [constant FORMAT],
## a version from 1 to [constant FORMAT_VERSION], its [constant
## MAIN_PARTS] each a record, and its world's grid whole — 128 rows of 64
## bytes in hex. Anything else a save lacks or holds wrongly is read with
## its default ([method from_dict]).
static func readable(data: Variant) -> bool:
	if not data is Dictionary or _text(data.get("format")) != FORMAT:
		return false
	var version := _number(data.get("version"))
	if version < 1 or version > FORMAT_VERSION:
		return false
	for part in MAIN_PARTS:
		if not data.get(part) is Dictionary:
			return false
	return _grid_whole((data["world"] as Dictionary).get("grid")) and AdventureRegions.valid_saved(data)


## Whether [param grid] is the world's grid: 128 rows of 128 hex digits.
static func _grid_whole(grid: Variant) -> bool:
	if not grid is Array or (grid as Array).size() != ShandalarWorld.TILES * 2:
		return false
	for row in grid:
		if not row is String or (row as String).length() != ShandalarWorld.TILES * 2 \
				or not (row as String).is_valid_hex_number() or (row as String)[0] in ["+", "-"]:
			return false
	return true


## THE ID OF A SAVE, SAFE AS A FILE NAME (whole-project review of
## 2026-11-21): the saves' files are named by it ([method save_path]) and
## the deletes follow it, so a save whose id held a path (`../../x`) wrote
## and deleted outside the saves' folder. An id the game made ([method
## make_id]: letters, digits, `-`) is kept as it is — so is `_` and none at
## all (""); any other is made one of that shape, the same one each time,
## so the save still loads, lists and saves — in the saves' folder.
static func saved_id(value: Variant) -> String:
	var id := _text(value)
	if id == "" or AdventureTransfer.plain_id(id):
		return id
	return make_id(id.left(40), 0)


static func _read_game(player: AdventurePlayer, game: Dictionary) -> void:
	player.adventure_id = saved_id(game.get("id"))
	player.created = _text(game.get("created"))
	player.saved = _text(game.get("saved"))
	player.game_version = _text(game.get("game_version"))
	player.slot_name = _slot_name_of(game.get("slot_name"))


static func _read_hero(player: AdventurePlayer, hero: Dictionary) -> void:
	player.name = _name_of(hero.get("name"))
	player.portrait = _text(hero.get("portrait"))
	player.walker = _text(hero.get("figure"), "male")
	player.figure_colors = HeroColors.cleaned(_object(hero.get("figure_colors")))
	var color := _text(hero.get("color"), "white")
	player.color = color if color in COLORS else "white"
	player.difficulty = clampi(_number(hero.get("difficulty")), 0, 3)
	# A save from before the choice was made at the Embark: the limit as
	# 1997 meant it, which those adventures played by; one from before the
	# third rule: the on/off copy limit it kept.
	player.card_rule = card_rule_of(hero.get("card_rule"), hero.get("copy_limit", true))
	player.life_rule = life_rule_of(hero.get("life_rule"))
	# Ironman (2026-12-05): absent, off.
	player.ironman = _flag(hero.get("ironman"))
	if player.ironman:
		player.life_rule = LIFE_ONE
	player.duel_under_way = _mark_of(hero.get("duel_under_way"))
	player.save_count = maxi(_number(hero.get("save_count")), 0)
	# A save from before the Embark's card hold and ban list (2026-10-28):
	# the 1997 limit it played by, and the default list.
	player.card_hold = card_hold_of(hero.get("card_hold"))
	player.ban_list = ClassicBans.key_of(hero.get("ban_list"))
	player.all_trader_cards = _flag(hero.get("all_trader_cards"))
	# A save from before the sieges' pace: as 1997, as it was played.
	player.sieges = sieges_of(hero.get("sieges"))
	# A save from before the creatures' way, the starting life and the
	# ascetic hero (2026-10-29): Hunt, links only, off — as it was played.
	player.creatures = creatures_of(hero.get("creatures"))
	# A save from before the notice distance (2026-12-20; an optional key,
	# the format stays 9): Modern, the reach it played by.
	player.notice_distance = notice_distance_of(hero.get("notice_distance"))
	player.life_start = life_start_of(hero.get("life_start"))
	player.ascetic = _flag(hero.get("ascetic"))
	# A save from before Food off (2026-12-24): the hero eats, as it did.
	player.food_off = _flag(hero.get("food_off"))
	# A save from before Negative life is survivable (2026-11-13): off.
	player.life_checked_at_phase_end = _flag(hero.get("life_checked_at_phase_end"))
	# A save from before Mulligan any hand (2026-12-02): off, 1997's.
	player.mulligan_any_hand = _flag(hero.get("mulligan_any_hand"))
	# A save from before See a borrowed deck (2027-01-01): it may be seen.
	player.borrowed_deck_hidden = _flag(hero.get("borrowed_deck_hidden"))
	# A save from before Random quest spell (2026-12-04): off, the picker.
	player.random_quest_spell = _flag(hero.get("random_quest_spell"))
	# A save from before the handicaps (2026-12-06): none.
	player.handicaps = Handicaps.cleaned(hero.get("handicaps"))
	player.playmat = _whole(_object(hero.get("playmat")))
	player.packs = _whole(_list(hero.get("packs")))
	player.adventures = _cleaned_adventures(hero.get("adventures"))


## THE TICKED PLUGINS of a save or an Embark record, `[{id, version,
## name, title}]`: each row a record with a plugin's id ([method
## AdventurePlugins.valid_id]), its version, name and title as text, an id once,
## at most [constant MOST_ADVENTURES] — anything else dropped, not the save.
const MOST_ADVENTURES := 32
static func _cleaned_adventures(value: Variant) -> Array:
	var out: Array = []
	var seen := {}
	for row: Variant in _list(value):
		if not row is Dictionary or not row.get("id") is String:
			continue
		var id := String(row["id"])
		if not AdventurePlugins.valid_id(id) or seen.has(id) or out.size() >= MOST_ADVENTURES:
			continue
		seen[id] = true
		var cleaned := {"id": id, "version": _text(row.get("version")).left(24), "name": _text(row.get("name")).left(AdventurePlugins.MAX_NAME),
			"title": _text(row.get("title")).left(AdventurePlugins.MAX_NAME)}
		# The kind (API 2) only for a sites plugin: an island's row reads
		# as every row always did.
		if row.get("kind") is String and String(row["kind"]) == AdventurePlugins.KIND_SITES:
			cleaned["kind"] = AdventurePlugins.KIND_SITES
		out.append(cleaned)
	return out


## THE SITES PLUGINS' PROGRESS of a save ([member sites]): by plugin id
## ([method AdventurePlugins.valid_id]), each `{uses, flags, dungeons}` and,
## when it counted anything, `counters` (whole counts from 0 by name) —
## the uses whole counts from 0 under keys of text, the flags names, the
## dungeons slots of the dungeon slots — anything else dropped, not the
## save; at most [constant MOST_SITES] plugins and [constant MOST_SITE_KEYS]
## of each part.
static func _cleaned_sites(value: Variant) -> Dictionary:
	var out := {}
	var saved := _object(value)
	for id: Variant in saved:
		if not id is String or not AdventurePlugins.valid_id(String(id)) or out.size() >= MOST_SITES:
			continue
		var record := _object(saved[id])
		var uses := {}
		var counted := _object(record.get("uses"))
		for key: Variant in counted:
			# 120: a use counted for one land is "<site>.<action>@<land>" (API 3).
			if key is String and String(key).length() <= 120 and _is_number(counted[key]) and uses.size() < MOST_SITE_KEYS:
				uses[key] = clampi(_number(counted[key]), 0, DataSites.MOST_USES)
		var flags: Array = []
		for flag: Variant in _list(record.get("flags")):
			if flag is String and String(flag).length() <= 40 and not flag in flags and flags.size() < MOST_SITE_KEYS:
				flags.append(flag)
		var dungeons := {}
		var raised := _object(record.get("dungeons"))
		for key: Variant in raised:
			if key is String and String(key).length() <= 90 and _is_number(raised[key]) and dungeons.size() < MOST_SITE_KEYS:
				var slot := _number(raised[key])
				# Never a castle's slot (0–4): no dungeon is raised there. Whether
				# the slot is the plugin's own its mark says ([constant
				# WorldClues.RAISED], [method DataSites.dungeon_index]).
				if slot >= DungeonDoors.CASTLES and slot < WorldClues.MOST_SLOTS:
					dungeons[key] = slot
		out[id] = {"uses": uses, "flags": flags, "dungeons": dungeons}
		# The counters (API 3), written only when the plugin counted anything:
		# a record without them is the same save it was before.
		var counters := {}
		var kept := _object(record.get("counters"))
		for key: Variant in kept:
			if key is String and String(key).length() <= 40 and _is_number(kept[key]) and counters.size() < MOST_SITE_KEYS:
				counters[key] = clampi(_number(kept[key]), 0, DataSites.MOST_USES)
		if not counters.is_empty():
			out[id]["counters"] = counters
	return out


## The rows of [member adventures] for lands [param ids] as this game knows
## them now: each plugin's version and name ([AdventurePlugins]; a
## development fixture's title).
static func ticked_rows(ids: Array) -> Array:
	var out: Array = []
	for id: Variant in ids:
		var key := String(id)
		var row := AdventurePlugins.row(key)
		var found := String(row.get("id", "")) == key
		var name := String(row.get("name", "")) if found else ""
		var title := AdventureExpansions.label(key) if AdventureExpansions.known(key) else ""
		if name == "":
			name = title if title != "" else AdventureExpansions.label(key)
		var made := {"id": key, "version": String(row.get("version", "")) if found else "", "name": name, "title": title}
		if found and AdventurePlugins.kind(key) == AdventurePlugins.KIND_SITES:
			made["kind"] = AdventurePlugins.KIND_SITES
			made["title"] = ""
		out.append(made)
	return _cleaned_adventures(out)


## The hero's place, on the map: where the world starts them when the save
## has none.
static func _read_where(player: AdventurePlayer, where: Dictionary) -> void:
	var start := player.world.start
	player.position = Vector2i(_on_map(_number(where.get("x"), start.x)), _on_map(_number(where.get("y"), start.y)))
	player.facing = clampi(_number(where.get("facing")), 0, 8)
	# The entry latch (c12, h1-1): kept only for the tile the hero stands
	# on; a save from before it, or one naming another tile, has none.
	var entered := _list(where.get("entered"))
	if entered.size() == 2 and _is_number(entered[0]) and _is_number(entered[1]) \
			and Vector2i(_number(entered[0]), _number(entered[1])) == player.tile():
		player.entered_tile = player.tile()


static func _read_carried(player: AdventurePlayer, carried: Dictionary) -> void:
	player.gold = _count(carried.get("gold"))
	player.food = _count(carried.get("food"))
	player.meal_half = clampi(_number(carried.get("meal_half")), 0, 1)
	var amulets_saved := _object(carried.get("amulets"))
	for key in COLORS:
		player.amulets[key] = _count(amulets_saved.get(key))
	player.world_magics = _texts(carried.get("world_magics"), WORLD_MAGICS)
	player.cards = _cleaned_cards(carried.get("cards"))
	player.current_deck = clampi(_number(carried.get("current_deck")), 0, 2)
	_read_three(player.deck_names, carried.get("deck_names"))
	_read_three(player.deck_notes, carried.get("deck_notes"))
	player.deck_colors = _texts(carried.get("deck_colors"))
	player.lost_cards = _lost_of(carried.get("lost_cards"))


static func _read_duels(player: AdventurePlayer, duels: Dictionary) -> void:
	player.next_duel_life = _number(duels.get("next_duel_life"))
	player.next_duel_life_carried = _number(duels.get("next_duel_life_carried"))
	player.next_duel_card = _text(duels.get("next_duel_card"))
	player.next_duel_first_move = _flag(duels.get("next_duel_first_move"))
	player.life_bonus = clampi(_number(duels.get("life_bonus")), 0, LIFE_BONUS_MOST)
	player.duel_victories = _victories(duels.get("victories"))
	var learned := _object(duels.get("creature_deck_colors"))
	for i in COLORS.size():
		player.creature_deck_colors[i] = _number(learned.get(COLORS[i])) & CreatureDeck.PLAYED_BITS
	player.last_duel_colors = _whole(_object(duels.get("last_duel_colors")))


static func _read_record(player: AdventurePlayer, kept: Dictionary) -> void:
	player.journal = _cleaned_journal(kept.get("journal"))
	for key in _texts(kept.get("defeated_wizards"), COLORS):
		if not key in player.defeated_wizards:
			player.defeated_wizards.append(key)
	player.lairs_explored = _count(kept.get("lairs_explored"))
	# A quest or an offer without its kind or its destination is none (the
	# review of 2026-11-21: [Quests] reads both by name, so a record cut
	# short was a script error at every town).
	player.quest = _quest_record(kept.get("quest"))
	player.quest_offer = _quest_record(kept.get("quest_offer"))
	var town := _number(kept.get("last_town"), -1)
	player.last_town = town if _is_site(town, player.world) else -1
	player.town_quests = {}
	var given := _object(kept.get("town_quests"))
	for key in given:
		if _is_number(given[key]):
			player.town_quests[String(key)] = _number(given[key])
	player.wise_man = _wise_man_record(kept.get("wise_man"))
	# The links a siege took (2026-10-29): the towns of this world, each
	# once; a save from before remembers none.
	player.links_taken = [] as Array[int]
	for slot in _list(kept.get("links_taken")):
		if _is_number(slot) and _is_site(_number(slot), player.world) and not _number(slot) in player.links_taken:
			player.links_taken.append(_number(slot))


static func _read_clocks(player: AdventurePlayer, clocks: Dictionary) -> void:
	player.monster_timer = _count(clocks.get("monster_timer"))
	player.quest_timer = _count(clocks.get("quest_timer"))
	player.siege_timer = _count(clocks.get("siege_timer"))
	player.siege_active = _flag(clocks.get("siege_active"))
	player.siege_count = _count(clocks.get("siege_count"))
	player.quickening = _count(clocks.get("quickening"))


## THE END'S MARKS (part C): each kept only when it is of its kind — an
## ending one of [constant ENDINGS], the end's record by its fields
## ([method _final_record]), the portal a tile of the map in a state it
## can be in ([method _portal_record]). A save from before part C has
## none: the adventure goes on.
## MARKS THAT CONTRADICT ONE ANOTHER (a damaged save; part C stage C3,
## h5-6) are made to agree: a won adventure's portal is the petrified
## monument, any other's stands open (a petrified portal with the
## adventure not won could never be entered — the end out of reach); the
## hero stands at Arzakon's door only in an adventure going on with all
## five wizards beaten ([method door_mark]; under "One life" a false door
## would be a lost final battle). The wizards are read first.
static func _read_end(player: AdventurePlayer, end: Dictionary) -> void:
	var how := _text(end.get("ended"))
	player.ended = how if how in ENDINGS else ""
	player.final = _final_record(end.get("final"))
	player.final_attempts = _count(end.get("final_attempts"))
	player.at_door = door_mark(end.get("at_door"), player.ended, player.defeated_wizards.size())
	player.portal = _portal_record(end.get("portal"))
	if not player.portal.is_empty():
		player.portal["state"] = FinalBattle.PORTAL_PETRIFIED if player.ended == ENDED_WON \
			else FinalBattle.PORTAL_OPEN


## Whether a save's door mark [param saved] stands ([member at_door]): set,
## the adventure going on ([param how] ""), all five wizards beaten
## ([param beaten] of them).
static func door_mark(saved: Variant, how: String, beaten: int) -> bool:
	return _flag(saved) and how == "" and beaten >= FinalBattle.ALL_FIVE


## The end's record ([member final]): its numbers numbers, its words
## words, its two pairs of lives two numbers each; anything else let go.
static func _final_record(value: Variant) -> Dictionary:
	var saved := _object(value)
	var out := {}
	for key in ["score", "base", "years", "difficulty", "days", "wins", "attempts"]:
		if _is_number(saved.get(key)):
			out[key] = _number(saved[key])
	for key in ["result", "date", "life_rule"]:
		if saved.get(key) is String:
			out[key] = saved[key]
	for key in ["left", "roamed"]:
		if saved.get(key) is bool:
			out[key] = saved[key]
	for key in ["lives_start", "lives_end"]:
		var pair := _list(saved.get(key))
		if pair.size() == 2 and _is_number(pair[0]) and _is_number(pair[1]):
			out[key] = [_number(pair[0]), _number(pair[1])]
	return out


## Arzakon's portal ([member portal]): a tile of the map and a state of
## [constant FinalBattle.PORTAL_STATES]; `{}` otherwise. (A save from
## before the map's middle — its portal on the fifth castle's ruins, a
## `castle` beside — keeps its tile.)
static func _portal_record(value: Variant) -> Dictionary:
	var saved := _object(value)
	if not (_is_number(saved.get("x")) and _is_number(saved.get("y"))) \
			or not _text(saved.get("state")) in FinalBattle.PORTAL_STATES:
		return {}
	var x := _number(saved["x"])
	var y := _number(saved["y"])
	if x < 0 or y < 0 or x >= ShandalarWorld.TILES or y >= ShandalarWorld.TILES:
		return {}
	return {"x": x, "y": y, "state": String(saved["state"])}


## THE WORLD FROM ITS SAVE (whose grid [method readable] has checked):
## the sites and dungeons by slot — a misshapen one an empty one, so no
## other moves — and the World Magics' towns sites of this world, or none.
## [param fallback_start] is where the hero starts when the save does not
## say.
static func _world_from(saved_world: Dictionary, fallback_start: Vector2i) -> ShandalarWorld:
	var made := ShandalarWorld.new()
	made.expansion = _whole(_object(saved_world.get("expansion")))
	made.seed = _number(saved_world.get("seed"))
	made.slot_start = _number(saved_world.get("slot_start"))
	made.color = clampi(_number(saved_world.get("color"), 1), 1, 5)
	made.difficulty = clampi(_number(saved_world.get("difficulty")), 0, 3)
	made.page.resize(ShandalarWorld.PAGE_WIDTH * ShandalarWorld.PAGE_HEIGHT)
	var grid: Array = saved_world["grid"]
	for y in grid.size():
		var row := String(grid[y]).hex_decode()
		for x in ShandalarWorld.TILES:
			made.page[y * ShandalarWorld.PAGE_WIDTH + x] = row[x]
	# The 128 places every world is made with ([constant
	# AdventureRegions.SITE_SLOTS]; the review of 2026-11-21): a list cut
	# short is filled with empty places, so a slot the game reads is there.
	for site in _list(saved_world.get("sites")).slice(0, AdventureRegions.SITE_SLOTS):
		made.sites.append(_cleaned_site(site))
	while made.sites.size() < AdventureRegions.SITE_SLOTS:
		made.sites.append(_cleaned_site(null))
	for slot in _list(saved_world.get("world_magic_sites")):
		var town := _number(slot)
		made.world_magic_sites.append(town if _is_site(town, made) else 0)
	for slot in _list(saved_world.get("encounters")):
		made.encounters.append(_cleaned_encounter(slot, made))
	for when in _list(saved_world.get("lair_respawn")):
		made.lair_respawn.append(_number(when))
	var start := _list(saved_world.get("start"))
	made.start = Vector2i(_on_map(_number(start[0])), _on_map(_number(start[1]))) \
		if start.size() == 2 and _is_number(start[0]) and _is_number(start[1]) \
		else Vector2i(_on_map(fallback_start.x), _on_map(fallback_start.y))
	made.rand_state = _number(saved_world.get("dice"))
	return made


## A site as the world keeps it, `{x, y, type, trade, status}`: a tile of
## the map and a type of [constant SITE_KINDS]; anything not a record an
## empty place (type 0, which nothing visits).
static func _cleaned_site(value: Variant) -> Dictionary:
	var site := _object(value)
	return {"x": clampi(_number(site.get("x")), 0, ShandalarWorld.TILES - 1),
		"y": clampi(_number(site.get("y")), 0, ShandalarWorld.TILES - 1),
		"type": clampi(_number(site.get("type")), 0, SITE_KINDS.size() - 1),
		"trade": _number(site.get("trade")), "status": _number(site.get("status"))}


## An encounter slot ([member ShandalarWorld.encounters]): its numbers
## numbers, its place a tile of the map, its town a site of the world, its
## cards dungeon cards of the table ([constant ShandalarWorld.DUNGEON_CARDS]),
## its attempts (`entered`, [DungeonDoors]; absent in a save from before
## them, which reads 0) a count, its cards put back in a full-bag swap
## ([constant WorldClues.LEFT_CARDS]) names.
static func _cleaned_encounter(value: Variant, made: ShandalarWorld) -> Dictionary:
	var encounter: Dictionary = _whole(_object(value))
	for key in ["town", "color", "monster_flags", "rules", "card_in_effect", "clues"]:
		if encounter.has(key):
			encounter[key] = _number(encounter[key])
	if encounter.has("entered"):
		encounter["entered"] = _count(encounter["entered"])
	for key in ["x", "y"]:
		encounter[key] = clampi(_number(encounter.get(key)), 0, ShandalarWorld.TILES - 1)
	if encounter.has("town") and not _is_site(int(encounter["town"]), made):
		encounter["town"] = 0
	var held: Array[int] = []
	for card in _list(encounter.get("cards")):
		var index := _number(card, -1)
		if index >= 0 and index < ShandalarWorld.DUNGEON_CARDS.size():
			held.append(index)
	encounter["cards"] = held
	if encounter.has(WorldClues.LEFT_CARDS):
		encounter[WorldClues.LEFT_CARDS] = WorldClues.left_cards(encounter)
	return encounter


## The roaming creatures and lairs worth keeping ([member monsters]):
## records with a slot (0–5 roaming, [constant WorldMagic.SIEGE_SLOT] the
## besieger), one to a slot, with their place in the world (x and y in world
## units, on the map); the besieger with a town of the world. A lair keeps
## its colour; a creature its row (1–54), colour, heading (0–8) and frame
## (0–4) as numbers. Any other is dropped and the world fills its slot again
## ([WorldLairs]) — so is a creature with no row of the map, which drops an
## older save's unseen "waiting" creature (part B: until the duels came, a
## creature's draw held its slot unpicked) — and a besieger with no row
## whose save names one (part B, the besieger is a creature like the rest).
static func _cleaned_monsters(value: Variant, made: ShandalarWorld) -> Array:
	var kept: Array = []
	var taken := {}
	for entry in _list(value):
		if not entry is Dictionary:
			continue
		var creature: Dictionary = _whole(entry)
		var slot := _number(creature.get("slot"), -1)
		var roaming := slot >= 0 and slot < WorldLairs.SLOTS
		if taken.has(slot) or not (roaming or slot == WorldMagic.SIEGE_SLOT):
			continue
		if not (_is_number(creature.get("x")) and _is_number(creature.get("y"))
				and _on_map(_number(creature["x"])) == _number(creature["x"])
				and _on_map(_number(creature["y"])) == _number(creature["y"])):
			continue
		if creature.has("town") and not _is_site(_number(creature["town"], -1), made):
			continue
		if not roaming and not creature.has("town"):
			continue
		var kind := _text(creature.get("kind"))
		if kind == "lair" and not roaming:
			continue
		if kind == "creature" or creature.has("creature"):
			var row := _number(creature.get("creature"), -1)
			if row < WorldCreatures.FIRST_ROW or row > WorldCreatures.LAST_ROW:
				continue
			creature["kind"] = "creature"
			creature["creature"] = row
			creature["heading"] = clampi(_number(creature.get("heading")), 0, 8)
			creature["frame"] = clampi(_number(creature.get("frame")), 0, 4)
			creature.erase("waiting")
			creature.erase("tier")
			# Its temper in a world at peace (part C, [WorldCreatures]): one of
			# the three, else none (drawn again on the next tick); a
			# wanderer's way 0–8.
			if creature.has("temper") and not _text(creature["temper"]) in WorldCreatures.TEMPERS:
				creature.erase("temper")
			if creature.has("wander"):
				creature["wander"] = clampi(_number(creature["wander"]), 0, 8)
		elif kind != "lair":
			continue
		for key in ["slot", "x", "y", "town", "color"]:
			if creature.has(key):
				creature[key] = _number(creature[key])
		creature["color"] = clampi(_number(creature.get("color")), 0, 5)
		taken[slot] = true
		kept.append(creature)
	return kept


## The towns' shops worth keeping ([CardShop]): by a site slot of the
## world, each a record whose `cards` are names ("" a place sold) with a
## `restock` time for each; a hint that is not `{card, text}` and a trade
## time that is not a number are let go (a new visit draws them again).
static func _cleaned_shops(value: Variant, made: ShandalarWorld) -> Dictionary:
	var kept := {}
	var saved := _object(value)
	for key in saved:
		var slot := String(key).to_int() if String(key).is_valid_int() else -1
		if not _is_site(slot, made) or not saved[key] is Dictionary:
			continue
		var shop: Dictionary = _whole(saved[key])
		var cards: Array = []
		for card in _list(shop.get("cards")):
			cards.append(_text(card))
		var restock: Array = []
		for at in _list(shop.get("restock")):
			restock.append(_number(at, CardShop.NEVER_FILLED))
		while restock.size() < cards.size():
			restock.append(CardShop.NEVER_FILLED)
		restock.resize(cards.size())
		shop["cards"] = cards
		shop["restock"] = restock
		if shop.has("hint"):
			var hint := _object(shop["hint"])
			if _text(hint.get("card")) == "":
				shop.erase("hint")
			else:
				hint["card"] = _text(hint["card"])
				hint["text"] = _text(hint.get("text"))
				shop["hint"] = hint
		if shop.has("traded"):
			if _is_number(shop["traded"]):
				shop["traded"] = _number(shop["traded"])
			else:
				shop.erase("traded")
		kept[str(slot)] = shop
	return kept


## The cards owned worth keeping: records with a card's name (one not in
## the packs worn is still the hero's), each in the decks 0–2 it names.
static func _cleaned_cards(value: Variant) -> Array:
	var kept: Array = []
	for entry in _list(value):
		if not entry is Dictionary or _text((entry as Dictionary).get("card")) == "":
			continue
		var card: Dictionary = _whole(entry)
		var decks: Array = []
		for deck in _list(card.get("decks")):
			var at := _number(deck, -1)
			if at >= 0 and at <= 2 and not at in decks:
				decks.append(at)
		card["decks"] = decks
		kept.append(card)
	return kept


## The journal's lines worth keeping: records, their words words, their
## place and times numbers, a duel's `won` and a quest's `done` yes or no.
static func _cleaned_journal(value: Variant) -> Array:
	var kept: Array = []
	for entry in _list(value):
		if not entry is Dictionary:
			continue
		var line: Dictionary = _whole(entry)
		for key in ["event", "text", "region"]:
			if line.has(key):
				line[key] = _text(line[key])
		for key in ["x", "y", "time", "day"]:
			if line.has(key):
				line[key] = _number(line[key])
		for key in ["won", "done", "highlight", "regional_day"]:
			if line.has(key):
				line[key] = _flag(line[key])
		kept.append(line)
	return kept


# ------------------------------------------------- a field of its kind --
# What [method from_dict] reads a field with: the field when it is of its
# kind, the default otherwise.

static func _object(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _list(value: Variant) -> Array:
	return value if value is Array else []


static func _is_number(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value))


## A whole number, or [param fallback]; one too large for a number of the
## game is held at the largest.
static func _number(value: Variant, fallback := 0) -> int:
	if value is int:
		return value
	if value is float and is_finite(value):
		return int(clampf(roundf(value), -9.0e15, 9.0e15))
	return fallback


## A count: a whole number from 0 to [constant MOST].
static func _count(value: Variant) -> int:
	return clampi(_number(value), 0, MOST)


static func _text(value: Variant, fallback := "") -> String:
	return value if value is String else fallback


## THE HERO'S NAME AND A SLOT'S NAME AS A SAVE GIVES THEM (the robustness
## campaign of 2026-12-07, RS-8: a save brought in from elsewhere named its
## hero with kilobytes of mixed-script text, and every opening of Save /
## Load froze for seconds as its line was laid out): through the cleaners
## the game's own names pass — the Embark's ([method
## AdventureSetup.clean_name], at most [constant AdventureSetup.NAME_MAX])
## and a slot's limit ([constant SLOT_NAME_MOST], the Save pane's).
## Every name this game writes is within them already.
static func _name_of(value: Variant) -> String:
	return AdventureSetup.clean_name(_text(value).left(NAME_LOOKED_AT))


static func _slot_name_of(value: Variant) -> String:
	return _text(value).left(SLOT_NAME_MOST)


## The most of a saved hero's name looked at before it is cleaned.
const NAME_LOOKED_AT := 256
## The longest slot name read ([constant SaveSlotsPane.LONGEST], what its
## box takes).
const SLOT_NAME_MOST := 40


## THE DUEL'S MARK AS A SAVE GIVES IT ([member duel_under_way]): a copy no
## deeper than [constant MARK_DEPTH] — what lies deeper read as nothing
## (the robustness campaign of 2026-12-07, R4: a mark nested hundreds deep
## printed the engine's "Max recursion reached" as it was copied); `{}`
## for anything not a record. The marks the game writes are a few deep.
static func _mark_of(value: Variant) -> Dictionary:
	var copied: Variant = _bounded(value, MARK_DEPTH) if value is Dictionary else null
	return copied if copied is Dictionary else {}


## The deepest a duel's mark is read ([method _mark_of]).
const MARK_DEPTH := 32


## [param value] copied down to [param depth] levels of lists and records;
## a list or a record deeper is null.
static func _bounded(value: Variant, depth: int) -> Variant:
	if value is Dictionary:
		if depth <= 0:
			return null
		var record := {}
		for key: Variant in value:
			record[key] = _bounded(value[key], depth - 1)
		return record
	if value is Array:
		if depth <= 0:
			return null
		var list: Array = []
		for item: Variant in value:
			list.append(_bounded(item, depth - 1))
		return list
	return value


## The card rule [param value] names ([constant CARD_RULES]), else the one
## the on/off [param copy_limit] of a record or a save from before the third
## rule meant (on, or missing: "as intended"; off: "as shipped"). The copy
## limit a save writes beside the rule keeps an older game's reading close:
## on for the classic rules too.
static func card_rule_of(value: Variant, copy_limit: Variant) -> String:
	if value is String and String(value) in CARD_RULES:
		return String(value)
	return RULE_MEANT if copy_limit == null or _flag(copy_limit) else RULE_SHIPPED


static func _flag(value: Variant) -> bool:
	if value is bool:
		return value
	return _is_number(value) and _number(value) != 0


## The words of [param value], those of [param allowed] only when it is
## given.
static func _texts(value: Variant, allowed: Array[String] = []) -> Array[String]:
	var out: Array[String] = []
	for item in _list(value):
		if item is String and (allowed.is_empty() or item in allowed):
			out.append(item)
	return out


## The records of [param value], whole.
## A record of numbers alone — a quest, a quest offered —, or empty when
## any field is not a number (the bug pass after the campaign, r3-4: a
## quest's colour saved as a word or a list made every tick's deadline
## check an error).
static func _quest_record(value: Variant) -> Dictionary:
	var record := _numbers_record(value)
	return record if record.has("type") and record.has("destination") else {}


static func _numbers_record(value: Variant) -> Dictionary:
	var record := _object(value)
	for key in record:
		if not _is_number(record[key]):
			return {}
	return _whole(record)


## The wise man's word ([WiseMan]): its stage and tale as numbers, its
## news as words, its reminder as a yes or no — each kept only when it is
## of its kind (r3-4).
static func _wise_man_record(value: Variant) -> Dictionary:
	var saved := _object(value)
	var out := {}
	for key in ["stage", "tale"]:
		if _is_number(saved.get(key)):
			out[key] = _whole(saved[key])
	if saved.get("news") is String:
		out["news"] = saved["news"]
	if saved.get("remind") is bool:
		out["remind"] = saved["remind"]
	return out


## THE DUELS WON, each read as `{color, kind, creature}` ([member
## duel_victories]) — kept only when its colour is a number or a word (one
## with none, nothing, a list or a record there is dropped, r3-4). A
## colour as a word ("red", an older shape) is its number, an unknown word
## or a number outside 0–5 no colour (0); the creature a name (or a row, as
## a number); the kind a number, or — in a save from before part B,
## `{color, creature}` — the named creature's kind, −1 when it names none.
static func _victories(value: Variant) -> Array:
	var out: Array = []
	for win in _records(value):
		var hue: Variant = (win as Dictionary).get("color")
		if not (_is_number(hue) or hue is String):
			continue
		var hue_number := _number(hue) if _is_number(hue) else COLORS.find(String(hue)) + 1
		var named: Variant = (win as Dictionary).get("creature", "")
		var row := -1
		var creature := ""
		if _is_number(named) and CreatureBook.is_row(_number(named)):
			row = _number(named)
			creature = CreatureBook.name_of(row)
		elif named is String:
			creature = named
			row = CreatureBook.row_named(creature)
		var kind_saved: Variant = (win as Dictionary).get("kind")
		out.append({"color": hue_number if hue_number >= 0 and hue_number <= 5 else 0,
			"kind": _number(kind_saved) if _is_number(kind_saved) else CreatureBook.kind(row),
			"creature": creature})
	return out


## Five numbers by colour (index colour − 1) as a record by the colours'
## words, `{black, blue, green, red, white}`, for the save.
static func _by_color(values: Array[int]) -> Dictionary:
	var out := {}
	for i in COLORS.size():
		out[COLORS[i]] = values[i]
	return out


static func _records(value: Variant) -> Array:
	var out: Array = []
	for item in _list(value):
		if item is Dictionary:
			out.append(_whole(item))
	return out


## The first three words of [param value] into [param into] (a deck's
## names or notes), the rest left as they are.
static func _read_three(into: Array[String], value: Variant) -> void:
	var saved := _list(value)
	for slot in mini(saved.size(), 3):
		into[slot] = _text(saved[slot])


## [param units] (world units, 32 to a tile) held to the map.
static func _on_map(units: int) -> int:
	return clampi(units, 0, ShandalarWorld.TILES * 32 - 1)


static func _is_site(slot: int, made: ShandalarWorld) -> bool:
	return slot >= 0 and slot < made.sites.size()


## [param value] with every whole number JSON read back as a float made an
## integer again, all the way down.
static func _whole(value: Variant) -> Variant:
	if value is float and is_equal_approx(value, roundf(value)) and absf(value) < 9.0e15:
		return int(value)
	if value is Array:
		var out: Array = []
		for item in value:
			out.append(_whole(item))
		return out
	if value is Dictionary:
		var out := {}
		for key in value:
			out[key] = _whole(value[key])
		return out
	return value


## Whether the world still answers to its recipe: its fingerprint, with the
## explored marks taken off, is the one it was made with.
func world_intact() -> bool:
	var plain := ShandalarWorld.new()
	plain.page = world.page.duplicate()
	for y in ShandalarWorld.TILES:
		for x in ShandalarWorld.TILES:
			var at := y * ShandalarWorld.PAGE_WIDTH + x
			plain.page[at] = plain.page[at] & ~ShandalarWorld.EXPLORED & 0xFF
	return plain.fingerprint() == made_fingerprint


# ----------------------------------------------------- the save's file --

## The file [param kind] of this adventure is saved in.
func save_path(kind := AUTOSAVE) -> String:
	return saves_folder.path_join("%s.%s.json" % [adventure_id, kind])


## THE SAVES' FOLDER WITH [param files_dir], the app's corner of the shared
## storage on Android ("" elsewhere): `user://adventures` on a desktop and
## in a browser, `<files_dir>/adventures` on Android.
##
## [QoL] WHERE A PLAYER CAN REACH THEM (a player on Android, and the owner,
## 2026-11-06: *"Yes implement both point 1. And 2.!"*): on Android
## `user://` is the app's private folder, which no file manager, no
## `adb run-as` (a release build) and no `adb backup` (the export allows
## none) can open — only root. The card packs, portraits and music live in
## the corner already ([GamePaths]); the saves join them, so `adb pull`
## or a file manager given the access copies them.
static func saves_place(files_dir: String) -> String:
	return GamePaths.player_place(SAVES_FOLDER, files_dir)


## Every folder the saves are read from: [member saves_folder], and while a
## save is left in it the folder they came from ([member saves_left]). The
## first time a run asks, any saves still in `user://adventures` on Android
## are moved ([method settle_saves]).
static func saves_folders() -> Array[String]:
	settle_saves()
	var out: Array[String] = [saves_folder]
	if saves_left != "" and saves_left != saves_folder:
		out.append(saves_left)
	return out


## ONCE A RUN, ON ANDROID: the saves in [param from] (`user://adventures`)
## moved into the shared corner ([method move_saves]). Nothing anywhere
## else, nor when a test pointed [member saves_folder] at a folder of its
## own; the fallback-only rule — a working setup stays exactly as it was.
static func settle_saves(from := SAVES_FOLDER) -> void:
	if _settled:
		return
	_settled = true
	var shared := saves_place(android_dir)
	if android_dir == "" or shared == from or saves_folder != shared:
		return
	move_saves(from, shared)


## THE SAVES IN [param from] MOVED INTO [param to], file by file: each one
## (a save, a slot, an older `save.json`, their `.bak` copies) read whole,
## written whole into [param to] ([method Settings.write_atomically]),
## read back byte for byte, and only then removed from [param from].
## `{moved, left}`.
##
## NEVER A SAVE LOST: a file that cannot be read, written or checked is
## left where it is; so is one whose name is taken in [param to] by other
## bytes (a save the game wrote there meanwhile — it is never written
## over) unless that file or its `.bak` holds the same bytes. While any
## is left, [member saves_left] names [param from] and the lists read
## both folders — the newer of two saves of one slot shown ([method
## scan_saves]) — and the next run tries again.
static func move_saves(from: String, to: String) -> Dictionary:
	var moved := 0
	var left := 0
	var names := DirAccess.get_files_at(from) if DirAccess.dir_exists_absolute(from) else PackedStringArray()
	for file_name in names:
		if not file_name.trim_suffix(BACKUP_TAIL).ends_with(".json"):
			continue
		var old := from.path_join(file_name)
		var dest := to.path_join(file_name)
		var bytes: Variant = whole_bytes(old)
		var safe := false
		if bytes is PackedByteArray and _folder_ready(to):
			if FileAccess.file_exists(dest):
				safe = _bytes_at(dest) == bytes or (not file_name.ends_with(BACKUP_TAIL)
					and _bytes_at(backup_path(dest)) == bytes)
			else:
				safe = Settings.write_atomically(dest, bytes) == OK and whole_bytes(dest) == bytes
		if safe:
			DirAccess.remove_absolute(old)
		if safe and not FileAccess.file_exists(old):
			moved += 1
		else:
			left += 1
	saves_left = from if left > 0 else ""
	return {"moved": moved, "left": left}


## The bytes of the file at [param path] when all of them could be read,
## else null — an empty buffer is not mistaken for a file read in full.
static func whole_bytes(path: String) -> Variant:
	if not _later.is_empty() and OS.get_thread_caller_id() == OS.get_main_thread_id():
		finish_saves()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var length := file.get_length()
	var bytes := file.get_buffer(length)
	file.close()
	return bytes if bytes.size() == length else null


## The kind of save the file at [param path] is, from its name:
## `autosave`, `slot01` … `slot10` ([SaveSlots]).
static func kind_of(path: String) -> String:
	return path.get_file().get_basename().get_extension()


## The copy of the save at [param path] kept from before it was last
## written ([method save]).
static func backup_path(path: String) -> String:
	return path + BACKUP_TAIL


## WRITE THE ADVENTURE to [param path] (the autosave by default): the path
## written, or "" when it could not be — and then the last good save is
## still there, whole (the file itself, or its `.bak`).
##
## WHOLE OR NOT AT ALL (campaign of 2026-10-23): the save was written over
## in place and the write never checked, so a disk that filled, or a limit
## on a file's size, left a cut-off file that no longer loaded — and the
## game said it had saved. Now
## - the save there now, when it is one this game reads, is first kept as
##   `<path>.bak` ([method _keep_backup]) — a damaged one is not, so it
##   never takes the place of an older good copy;
## - the new save goes through [method Settings.write_atomically]: written
##   aside, checked, and only then renamed over the old one (where a
##   platform will not rename over a file, it takes the old one away first
##   — the `.bak` is the good copy in that moment);
## - and it is read back: unless the file holds exactly what was written,
##   the save failed.
## Loading and the lists fall back to the `.bak` when the file itself
## cannot be read ([method load_from], [method save_at]). Only a slot's
## own file carries the slot's name ([member slot_name]).
func save(path := "") -> String:
	# In order: what was handed to the worker before this is written first
	# ([method save_later]).
	finish_saves()
	if path == "":
		path = save_path()
	if not _folder_ready(path.get_base_dir()):
		push_warning("AdventurePlayer: cannot make the folder of %s" % path)
		saves_failed += 1
		return ""
	var before := saved
	saved = Time.get_datetime_string_from_system(true) + "Z"
	Ironman.count(self)
	var data := to_dict()
	if SaveSlots.slot_of(kind_of(path)) <= 0:
		(data["adventure"] as Dictionary)["slot_name"] = ""
	var bytes := JSON.stringify(data, "\t").to_utf8_buffer()
	_keep_backup(path)
	if Settings.write_atomically(path, bytes) != OK or _bytes_at(path) != bytes:
		saved = before
		push_warning("AdventurePlayer: cannot write %s" % path)
		saves_failed += 1
		return ""
	_remember(path, bytes, data)
	Ironman.written(data)
	return path


## THE AUTOSAVE, written when the adventure begins.
func autosave() -> String:
	return save(save_path(AUTOSAVE))


# ------------------------------------------- written off the frame --

## Tests: 1 writes [method save_later]'s saves on a worker headless too, 0
## never, -1 by the rule ([method saves_off_frame]).
static var later_forced := -1
## The saves handed over and not yet finished, the oldest first; the first
## is the one at work (its `task` set). Main thread only.
static var _later: Array[SaveJob] = []
## How many saves were written on a worker (the tests).
static var saves_later := 0
## HOW MANY SAVES COULD NOT BE WRITTEN this session — at once ([method
## save]) or on the worker ([method _save_finished]): Ironman's duel mark is
## known to be on disk when none failed since it was handed over ([method
## Ironman.mark_written]; the robustness campaign of 2026-12-07, R1).
static var saves_failed := 0


## One save being written on a worker ([method save_later]). The worker
## reads only what is its own: [member data] (a deep copy made for it), the
## paths, [member known]; it writes [member bytes] and [member ok], which
## the main thread reads once the task has been waited for.
class SaveJob extends RefCounted:
	var path := ""
	var backup := ""
	var data := {}
	## `[size, hash]` of the file now at [member path] when it is known to
	## be a save this game reads (what [method _entry_of] remembers), else [].
	var known: Array = []
	var bytes := PackedByteArray()
	var ok := false
	var task := -1
	var stamp := ""
	var before := ""
	var player: WeakRef
	var then := Callable()
	## The Hall's file, for an Ironman save ([method Ironman.written]); ""
	## for a save not Ironman.
	var hall := ""

	## [method AdventurePlayer.save]'s writing, byte for byte: the text, the
	## save there before kept as the `.bak` when it is one this game reads,
	## the file written whole or not at all, and read back — and an Ironman
	## save's count then written into the Hall's register, as [method
	## AdventurePlayer.save] writes it (the smoothness campaign of
	## 2026-12-07: on the frame that heard the save finished, the whole Hall
	## was read and written again, 5–14 ms with a full Hall).
	func run() -> void:
		bytes = JSON.stringify(data, "\t").to_utf8_buffer()
		var old := AdventurePlayer._file_bytes(path)
		if not old.is_empty():
			var same := known.size() == 2 and int(known[0]) == old.size() and int(known[1]) == hash(old)
			if same or not AdventurePlayer._data_of(old).is_empty():
				Settings.write_atomically(backup, old)
		ok = Settings.write_atomically(path, bytes) == OK and AdventurePlayer._file_bytes(path) == bytes
		if ok and hall != "":
			Ironman.written(data, hall, false)


## Whether [method save_later] writes on a worker here: where threads run
## and frames are drawn — not headless (the tests write at once, as
## [method save] does) and not in a browser.
static func saves_off_frame() -> bool:
	if later_forced >= 0:
		return later_forced == 1
	return OS.has_feature("threads") and not OS.has_feature("web") and DisplayServer.get_name() != "headless"


## THE ADVENTURE WRITTEN TO [param path] (the autosave by default) OFF THE
## FRAME (the review of 2026-11-21: every meeting begun, lair entered and
## place left wrote the save on the thread that draws — the text made, the
## old file read and copied to its `.bak`, the new one written and read
## back: a freeze of a tenth of a second and more on a handheld's card).
## What is written is this moment's adventure — taken here, a copy of its
## own — and the same bytes [method save] would write, the `.bak` kept the
## same way. The saves are written ONE AT A TIME, IN THE ORDER ASKED;
## [method save] and [method finish_saves] wait for all of them first, so a
## later save never lands under an earlier one, and whoever reads a save,
## leaves the screen or ends the game calls [method finish_saves] before.
## An Ironman save's count goes into the Hall's register on the worker too,
## right after the save ([member SaveJob.hall]); whatever reads or writes
## the Hall waits for the saves first ([method HallOfFame._bytes_at]).
## [param then] hears the path written, or "" when it could not be (said as
## [method save] says it) — after the frame it was asked in, or inside
## [method finish_saves]. Where no worker writes ([method saves_off_frame])
## the save is written here and now, and [param then] called at once.
func save_later(path := "", then := Callable()) -> void:
	if path == "":
		path = save_path()
	if not saves_off_frame():
		var written := save(path)
		if then.is_valid():
			then.call(written)
		return
	if not _folder_ready(path.get_base_dir()):
		push_warning("AdventurePlayer: cannot make the folder of %s" % path)
		saves_failed += 1
		if then.is_valid():
			then.call("")
		return
	var job := SaveJob.new()
	job.path = path
	job.backup = backup_path(path)
	job.before = saved
	saved = Time.get_datetime_string_from_system(true) + "Z"
	job.stamp = saved
	Ironman.count(self)
	var data := to_dict()
	if SaveSlots.slot_of(kind_of(path)) <= 0:
		(data["adventure"] as Dictionary)["slot_name"] = ""
	job.data = data.duplicate(true)
	if Ironman.on(self):
		job.hall = HallOfFame.file
	var remembered: Dictionary = _read.get(path, {})
	if not (remembered.get("entry", {}) as Dictionary).is_empty():
		job.known = (remembered.get("stamp", []) as Array).duplicate()
	job.player = weakref(self)
	job.then = then
	_later.append(job)
	saves_later += 1
	_pump_saves()


## The autosave written off the frame ([method save_later]).
func autosave_later(then := Callable()) -> void:
	save_later(save_path(AUTOSAVE), then)


## Whether a save handed to [method save_later] is not yet finished.
static func saves_pending() -> bool:
	return not _later.is_empty()


## EVERY SAVE HANDED OVER WRITTEN AND FINISHED, NOW, in order: before a
## save is read, listed, deleted or written at once, before the screen is
## left and before the game ends. Nothing to do — and nothing waited for —
## when none is pending.
static func finish_saves() -> void:
	while not _later.is_empty():
		var job := _later[0]
		if job.task != -1:
			WorkerThreadPool.wait_for_task_completion(job.task)
		else:
			# Not begun yet: written here rather than queued and waited for.
			job.run()
		_later.pop_front()
		_save_finished(job)
	_unhook_saves()


## Once a frame while a save is pending: the one at work finished when its
## task has ended, the next begun.
static func _pump_saves() -> void:
	while not _later.is_empty():
		var job := _later[0]
		if job.task == -1:
			job.task = WorkerThreadPool.add_task(job.run, true, "Adventure save")
			var tree := Engine.get_main_loop() as SceneTree
			if tree != null:
				if not tree.process_frame.is_connected(_pump_saves):
					tree.process_frame.connect(_pump_saves)
				if tree.root != null and not tree.root.tree_exiting.is_connected(finish_saves):
					tree.root.tree_exiting.connect(finish_saves)
			return
		if not WorkerThreadPool.is_task_completed(job.task):
			return
		WorkerThreadPool.wait_for_task_completion(job.task)
		_later.pop_front()
		_save_finished(job)
	_unhook_saves()


static func _unhook_saves() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.process_frame.is_connected(_pump_saves):
		tree.process_frame.disconnect(_pump_saves)


## A worker's save finished, on the main thread: remembered as [method
## save] remembers it, or said as [method save] says a failure — the
## adventure's `saved` put back when no later save has moved it on.
static func _save_finished(job: SaveJob) -> void:
	if job.ok:
		# (An Ironman save's count is in the Hall already: [method SaveJob.run].)
		_remember(job.path, job.bytes, job.data)
	else:
		var hero: Variant = job.player.get_ref() if job.player != null else null
		if hero is AdventurePlayer and (hero as AdventurePlayer).saved == job.stamp:
			(hero as AdventurePlayer).saved = job.before
		push_warning("AdventurePlayer: cannot write %s" % job.path)
		saves_failed += 1
	if job.then.is_valid():
		job.then.call(job.path if job.ok else "")


## The bytes of the file at [param path], empty for none: [method
## _bytes_at]'s reading, for the save's worker — which must never wait for
## the saves, itself among them.
static func _file_bytes(path: String) -> PackedByteArray:
	if not FileAccess.file_exists(path):
		return PackedByteArray()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return PackedByteArray()
	var bytes := file.get_buffer(file.get_length())
	file.close()
	return bytes


## Whether [param folder] is there, or is made now. A file standing where
## a folder of the way should be fails it quietly (the engine prints an
## error for a folder it cannot make).
static func _folder_ready(folder: String) -> bool:
	var at := folder
	while not DirAccess.dir_exists_absolute(at):
		if FileAccess.file_exists(at):
			return false
		var up := at.get_base_dir()
		if up == at or up == "":
			break
		at = up
	return DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_recursive_absolute(folder) == OK


## The save at [param path] copied whole to its `.bak` ([method
## backup_path]) — when it is a save this game reads.
static func _keep_backup(path: String) -> void:
	var bytes := _bytes_at(path)
	if not _entry_of(path, bytes).is_empty():
		Settings.write_atomically(backup_path(path), bytes)


# ------------------------------------------------------ reading saves --

## How many save files have been parsed this session — for the tests that
## hold the lists to reading a file once ([method scan_saves]).
static var files_parsed := 0
## How many save files have been read whole this session ([method
## _bytes_at]) — for the tests that hold the lists to leaving a file that
## stands as it was unread ([method _entry_at]).
static var files_read := 0
## WHAT EACH SAVE FILE HOLDS, by path, with the bytes it was read from:
## `{stamp: [size, hash of the bytes], entry}` — its line in the lists
## ([method _summary]), `{}` when it could not be read — and `time` once
## the file's modified time stands for those bytes ([constant LIST_CACHE]).
## A file is parsed again only when its bytes changed (campaign of
## 2026-10-23: the lists parsed every save in full each time — the save
## list on opening, on picking a slot and on saving; 34 long saves, a tenth
## of a second a click). Reading and hashing a file costs a hundredth of
## parsing it.
static var _read := {}

## [QoL] THE LISTS' LINES KEPT FROM ONE RUN TO THE NEXT (smoothness
## campaign of 2026-12-01, sa-5): the first Load of a run still parsed every
## save whole for the few words of its line — 38 long saves, 0.2 s with the
## window frozen on the click, most of a second on a Quest 3. Each line
## [member _read] knows is kept in this small file with the stamp of the
## bytes it came from; the next run reads it once ([method _read_list_cache])
## and a save whose bytes still match, size and hash, is not parsed again.
## The saves and their format are untouched: the file is a shortcut only —
## written whole or not at all, from another version of the game or odd in
## any way it is not used, a line in it is rebuilt with the checks a save's
## own line passes ([method _cached_line]), and a save it does not know is
## parsed as before.
## [QoL] THROUGH AN UPDATE, AND NO FILE READ THAT STANDS AS IT WAS
## (smoothness campaign of 2026-12-16, sadv-1): the file was thrown away
## whole at every new version of the game, so the first Load after each
## update parsed every save again — 0.5 s with 37 long saves, 1–1.5 s with
## 71, the window frozen on the click —, and every Load, and the Save pane
## after each save into a slot, still read and hashed every save file
## whole (16–47 ms). Now the lines are kept by their form and the saves'
## format ([constant LIST_CACHE_FORM], [constant FORMAT_VERSION]), whatever
## the version — only a line of a file that could not be read is dropped by
## another version (a newer game may read it). And a line keeps its file's
## modified time as it stood when its bytes were last read and found the
## same — when the file was then [constant STAMP_MARGIN] seconds old or
## more —, `time: [modified, read at]`: while the file's size and time are
## still those, its line is known without reading the file ([method
## _entry_at]). Any write since — the game's own, which forgets the mark
## ([method _remember]), or another's — gives the file a later time, so it
## is read and checked as before.
const LIST_CACHE := "user://save_list_cache.json"
## The kept lines' form — ONE MORE WHENEVER [method _summary] CHANGES WHAT A
## LINE SAYS (a field, or how one is read off a save) OR [method readable]
## WHAT IT READS: the lines outlive an update, so a line in the old words
## would stay until its save is written again (form 2: kept by the form and
## the saves' format, no longer the version; a line keeps its file's time)
## —, the most lines kept and the largest such file read.
const LIST_CACHE_FORM := 2
const LIST_CACHE_MOST := 4000
const LIST_CACHE_BYTES := 4 << 20
## The seconds a file must be old, as its bytes are read, for its modified
## time to stand for them ([constant LIST_CACHE]): a file written again in
## the same second — or in the two seconds of a FAT disk's clock — keeps its
## time.
const STAMP_MARGIN := 2
## The fields of a save's line ([method _summary]).
const LINE_FIELDS: Array[String] = ["slot_name", "days", "gold", "id", "name", "color", "difficulty",
	"saved", "seed_text", "ended", "score", "life_rule", "at_door", "ironman"]
## Whether this run has read [constant LIST_CACHE], and whether [member
## _read] knows what that file does not.
static var _list_cache_read := false
static var _list_cache_dirty := false


## Forget what the save files held (a test; they are read again — the
## lines kept from the last run too).
static func forget_saves() -> void:
	_read.clear()
	_list_cache_read = true
	_list_cache_dirty = true


## THE LINES KEPT BY THE LAST RUN ([constant LIST_CACHE]) into [member
## _read], once a run; what this run knows already stays. Nothing when the
## file is not there, too large, of another form or saves' format, or not
## whole.
static func _read_list_cache() -> void:
	if _list_cache_read:
		return
	_list_cache_read = true
	if not FileAccess.file_exists(LIST_CACHE):
		return
	var file := FileAccess.open(LIST_CACHE, FileAccess.READ)
	if file == null:
		return
	if file.get_length() > LIST_CACHE_BYTES:
		file.close()
		return
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return
	var kept: Dictionary = json.data
	if _number(kept.get("form"), -1) != LIST_CACHE_FORM or _number(kept.get("saves"), -1) != FORMAT_VERSION:
		return
	# Kept by another version of the game: the line of a file it could not
	# read is not used — this one may read it (sadv-1).
	var same_game := _text(kept.get("version")) == _list_cache_version()
	var lines := _object(kept.get("lines"))
	var taken := 0
	for path: Variant in lines:
		if taken >= LIST_CACHE_MOST:
			break
		if not path is String or _read.has(path):
			continue
		var row := _object(lines[path])
		var stamp := _list(row.get("stamp"))
		var line: Variant = _cached_line(row.get("entry"))
		if stamp.size() != 2 or not _is_number(stamp[0]) or not _is_number(stamp[1]) or line == null:
			continue
		if not same_game and (line as Dictionary).is_empty():
			continue
		var known := {"stamp": [_number(stamp[0]), _number(stamp[1])], "entry": line}
		var time := _kept_time(row.get("time"))
		if not time.is_empty():
			known["time"] = time
		_read[path] = known
		taken += 1


## A line kept in [constant LIST_CACHE], [param value], as [method _summary]
## gives one — the same fields, each of its kind and checked as a save's own
## are; `{}` for a file that could not be read; null for anything else.
static func _cached_line(value: Variant) -> Variant:
	if not value is Dictionary:
		return null
	var row := value as Dictionary
	if row.is_empty():
		return {}
	if row.size() != LINE_FIELDS.size():
		return null
	for field in LINE_FIELDS:
		if not row.has(field):
			return null
	var how := _text(row["ended"])
	how = how if how in ENDINGS else ""
	return {"slot_name": _slot_name_of(row["slot_name"]), "days": _count(row["days"]), "gold": _count(row["gold"]),
		"id": saved_id(row["id"]), "name": _name_of(row["name"]), "color": _text(row["color"]),
		"difficulty": clampi(_number(row["difficulty"]), 0, 3), "saved": _text(row["saved"]),
		"seed_text": _text(row["seed_text"]), "ended": how,
		"score": _number(row["score"]) if how == ENDED_WON else 0,
		"life_rule": life_rule_of(row["life_rule"]), "at_door": row["at_door"] is bool and bool(row["at_door"]),
		"ironman": row["ironman"] is bool and bool(row["ironman"])}


## THE LINES THIS RUN KNOWS written to [constant LIST_CACHE] — whole or not
## at all — when it knows what the file does not; a file gone since is left
## out.
static func _write_list_cache() -> void:
	if not _list_cache_dirty:
		return
	_list_cache_dirty = false
	var lines := {}
	for path: String in _read:
		if lines.size() >= LIST_CACHE_MOST:
			break
		if FileAccess.file_exists(path):
			lines[path] = _read[path]
	var text := JSON.stringify({"form": LIST_CACHE_FORM, "saves": FORMAT_VERSION, "version": _list_cache_version(),
		"lines": lines})
	if Settings.write_atomically(LIST_CACHE, text.to_utf8_buffer()) != OK:
		_list_cache_dirty = true


## A line's kept time ([constant LIST_CACHE]): `[modified, read at]` when
## [param value] is two whole numbers and the file was then [constant
## STAMP_MARGIN] seconds old or more; else `[]` (the file is read and
## checked).
static func _kept_time(value: Variant) -> Array:
	var time := _list(value)
	if time.size() != 2 or not _is_number(time[0]) or not _is_number(time[1]):
		return []
	var modified := _number(time[0])
	var at := _number(time[1])
	return [modified, at] if modified > 0 and modified + STAMP_MARGIN <= at else []


## The game's version, which the kept lines were made by.
static func _list_cache_version() -> String:
	return String(ProjectSettings.get_setting("application/config/version", ""))


## The adventure saved at [param path] — or, when that file cannot be read,
## at its `.bak` ([method save]) — or null.
static func load_from(path: String) -> AdventurePlayer:
	for candidate in [path, backup_path(path)]:
		var bytes := _bytes_at(candidate)
		var data := _data_of(bytes)
		if not data.is_empty():
			_remember(candidate, bytes, data)
			var player := from_dict(data)
			# The `.bak` read because the file itself is there, damaged (R3).
			if player != null:
				player.read_past_damage = candidate != path and FileAccess.file_exists(path)
			return player
	return null


## THE SAVE AT [param path] as the lists show it: `{path, kind, slot,
## slot_name, days, gold, id, name, color, difficulty, saved, seed_text,
## ended, score, life_rule, at_door}`
## — from its `.bak` when the file itself cannot be read; `{path,
## unreadable: true}` when neither can; `{}` when there is no save there.
static func save_at(path: String) -> Dictionary:
	var entry := _entry_at(path)
	if entry.is_empty():
		entry = _entry_at(backup_path(path))
	if entry.is_empty():
		if FileAccess.file_exists(path) or FileAccess.file_exists(backup_path(path)):
			return {"path": path, "unreadable": true}
		return {}
	var out := entry.duplicate()
	out.merge({"path": path, "kind": kind_of(path), "slot": SaveSlots.slot_of(kind_of(path))}, true)
	return out


## THE SAVES IN [param folder] ([member saves_folder] by default):
## `{saves, unreadable}` — the saves this game reads, newest first, as
## [method save_at] gives them, and how many save files could not be read
## (damaged, or from a newer version of the game).
##
## ONE ODD FILE HIDES NOTHING ELSE (campaign of 2026-10-23: a save whose
## hero was a word stopped the list with a script error, and every
## adventure vanished from the load screen). A save is `<id>.autosave.json`
## or `<id>.slot01.json` … `<id>.slot10.json` (with its `.bak`); any other
## file is not looked at. When two files claim one adventure's slot (a
## copy kept in the folder), the one by the adventure's own name is shown.
## By default every folder of [method saves_folders] is read — on Android
## the one the saves came from too, while a save is left in it.
static func scan_saves(folder := "") -> Dictionary:
	# The saves handed to the worker written first: a save whose file is not
	# there yet (an adventure's first) is listed too, not only read
	# ([method _bytes_at]).
	if not _later.is_empty() and OS.get_thread_caller_id() == OS.get_main_thread_id():
		finish_saves()
	# Not one conditional: its `[folder]` is an untyped Array there, which
	# this typed one refuses at run time (the 0.60.19 bug pass, h9-7).
	var folders: Array[String] = [folder]
	if folder == "":
		folders = saves_folders()
	var saves: Array[Dictionary] = []
	var unreadable := 0
	var files := {}
	for place in folders:
		var dir := DirAccess.open(place)
		if dir == null:
			continue
		for file_name in dir.get_files():
			var main := file_name.trim_suffix(BACKUP_TAIL)
			if main.ends_with(".json") and (_kept_kind(kind_of(main)) or kind_of(main) == SaveSlots.LEGACY):
				files[place.path_join(main)] = true
	var by_slot := {}
	for path: String in files:
		var save := save_at(path)
		if save.get("unreadable", false):
			unreadable += 1
		elif not save.is_empty() and _kept_kind(String(save["kind"])):
			var key := "%s|%s" % [save["id"], save["kind"]]
			if not by_slot.has(key) or _shown_before(save, by_slot[key]):
				by_slot[key] = save
	for key in by_slot:
		saves.append(by_slot[key])
	saves.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a["saved"]) > String(b["saved"]))
	# The lines kept for the next run's first look ([constant LIST_CACHE]).
	_write_list_cache()
	return {"saves": saves, "unreadable": unreadable}


## The saved adventures, newest first ([method scan_saves]).
static func list_saves(folder := "") -> Array[Dictionary]:
	return scan_saves(folder)["saves"]


## Whether a file of kind [param file_kind] is a save the lists show: the
## quickslot, autosave and the ten slots. (An older `save` waits for [method
## SaveSlots.migrate]; it is counted when it cannot be read.)
static func _kept_kind(file_kind: String) -> bool:
	return file_kind in [AUTOSAVE, SaveSlots.QUICK_KIND] or (file_kind.begins_with("slot")
		and SaveSlots.kind(SaveSlots.slot_of(file_kind)) == file_kind)


## Whether [param save] is shown rather than [param other], which claims
## the same adventure's slot: the file by the adventure's own name first,
## then the newer.
static func _shown_before(save: Dictionary, other: Dictionary) -> bool:
	var own := func(s: Dictionary) -> bool:
		return String(s["path"]).get_file() == "%s.%s.json" % [s["id"], s["kind"]]
	if own.call(save) != own.call(other):
		return own.call(save)
	return String(save["saved"]) > String(other["saved"])


## The line in the lists for [param bytes], the file at [param path] —
## known when its bytes are those last read, else parsed and kept.
static func _entry_of(path: String, bytes: PackedByteArray) -> Dictionary:
	_read_list_cache()
	if bytes.is_empty():
		if _read.erase(path):
			_list_cache_dirty = true
		return {}
	var known: Dictionary = _read.get(path, {})
	if known.get("stamp", []) == [bytes.size(), hash(bytes)]:
		return known["entry"]
	return _remember(path, bytes, _data_of(bytes))


## THE LINE IN THE LISTS OF THE FILE AT [param path] ([method _entry_of]),
## known without reading the file while its size and modified time are
## those its line was last checked with (`time`, [constant LIST_CACHE]);
## else the file read and checked, and its time kept with the line.
static func _entry_at(path: String) -> Dictionary:
	# A save handed to a worker is written first (as [method _bytes_at] does).
	if not _later.is_empty() and OS.get_thread_caller_id() == OS.get_main_thread_id():
		finish_saves()
	_read_list_cache()
	var seen := _file_stamp(path)
	var known: Dictionary = _read.get(path, {})
	var time: Array = known.get("time", [])
	if not seen.is_empty() and time.size() == 2 and int((known["stamp"] as Array)[0]) == int(seen[0]) \
			and int(time[0]) == int(seen[1]):
		return known["entry"]
	# The second it is read in, taken before its bytes: any write after it
	# gives the file a later time.
	var now := int(Time.get_unix_time_from_system())
	var bytes := _bytes_at(path)
	var entry := _entry_of(path, bytes)
	_mark_time(path, seen, bytes.size(), now)
	return entry


## The file at [param path] just read whole ([param size] bytes; [param
## seen] its size and time just before, [param now] the second it was read
## in) and its line known: its time kept with the line when the file was
## then [constant STAMP_MARGIN] seconds old or more, else none.
static func _mark_time(path: String, seen: Array, size: int, now: int) -> void:
	var row: Dictionary = _read.get(path, {})
	if row.is_empty():
		return
	var time := []
	if not seen.is_empty() and int(seen[0]) == size and int(seen[1]) + STAMP_MARGIN <= now:
		time = [int(seen[1]), now]
	if time.is_empty():
		if row.erase("time"):
			_list_cache_dirty = true
	elif row.get("time") != time:
		row["time"] = time
		_list_cache_dirty = true


## The size and modified time of the file at [param path], `[size, time]`
## — `[]` when there is none, or no time is known for it.
static func _file_stamp(path: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var time := FileAccess.get_modified_time(path)
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return []
	var size := file.get_length()
	file.close()
	return [size, time] if time > 0 and size > 0 else []


## Keep what the file at [param path] holds — [param data], read from
## [param bytes] — and give its line in the lists: a line of its own, no
## time kept with it yet ([method _mark_time]).
static func _remember(path: String, bytes: PackedByteArray, data: Dictionary) -> Dictionary:
	var entry := _summary(data) if not data.is_empty() else {}
	_read[path] = {"stamp": [bytes.size(), hash(bytes)], "entry": entry}
	_list_cache_dirty = true
	return entry


## A save's line in the lists, from [param data] (a [method readable]
## save): `{slot_name, days, gold, id, name, color, difficulty, saved,
## seed_text, ended, score, life_rule, at_door}` — `ended` "" while the
## adventure goes on, "won" or "failed" ([member ended]); `score` a won
## adventure's years, else 0 (part C: the load list shows a won adventure
## with its score, a failed one as failed); `at_door` the door mark as the
## load reads it ([method door_mark]) — under "One life" a battle begun,
## which the load settles as lost (part C stage C3, h3-2). Its fields are
## [constant LINE_FIELDS]; a change to them or to what one means is a new
## [constant LIST_CACHE_FORM] (the lines kept by the last run).
static func _summary(data: Dictionary) -> Dictionary:
	var game: Dictionary = data["adventure"]
	var hero: Dictionary = data["hero"]
	var end := _object(data.get("end"))
	var how := _text(end.get("ended"))
	how = how if how in ENDINGS else ""
	var final_saved := _final_record(end.get("final"))
	var beaten := _texts(_object(data.get("record")).get("defeated_wizards"), COLORS)
	var wizards := {}
	for key in beaten:
		wizards[key] = true
	return {"slot_name": _slot_name_of(game.get("slot_name")),
		"days": _journey_days(data),
		"gold": _count((data["carried"] as Dictionary).get("gold")),
		"id": saved_id(game.get("id")), "name": _name_of(hero.get("name")),
		"color": _text(hero.get("color")), "difficulty": clampi(_number(hero.get("difficulty")), 0, 3),
		"saved": _text(game.get("saved")),
		# An old island save's from its mainland (0.60.13 bug campaign, h1-3).
		"seed_text": AdventureRegions.seed_text(data),
		"ended": how, "score": int(final_saved.get("score", 0)) if how == ENDED_WON else 0,
		"life_rule": life_rule_of(hero.get("life_rule")),
		"at_door": door_mark(end.get("at_door"), how, wizards.size()),
		"ironman": _flag(hero.get("ironman"))}


## The days on the road of a save's line: the whole journey's clock, as
## the hero pane counts them ([method journey_steps]) — not the clock of the
## region the save stands in (0.60.13 bug campaign, h1-2: saved on the
## island after 40 days on the mainland and 2 there, the list said "day 2").
## A save from before the journey's clock (version 4 and older): its one
## world's clock, as the load reads it ([method AdventureRegions.read]).
static func _journey_days(data: Dictionary) -> int:
	var steps := _count(_object(data.get("clocks")).get("quest_timer"))
	var journey := _object(data.get("journey"))
	if journey.has("time"):
		steps = _count(journey["time"])
	return steps / WorldStatus.DAY


## The bytes of the file at [param path], empty when there is none.
static func _bytes_at(path: String) -> PackedByteArray:
	# A save handed to a worker is written before any save is read ([method
	# save_later]; the worker itself reads with [method _file_bytes]).
	if not _later.is_empty() and OS.get_thread_caller_id() == OS.get_main_thread_id():
		finish_saves()
	if not FileAccess.file_exists(path):
		return PackedByteArray()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return PackedByteArray()
	var bytes := file.get_buffer(file.get_length())
	file.close()
	files_read += 1
	return bytes


## The save [param bytes] hold, `{}` when they are not one this game reads
## ([method readable]). Quietly: a damaged file is an answer here, not an
## error line.
static func _data_of(bytes: PackedByteArray) -> Dictionary:
	if bytes.is_empty():
		return {}
	files_parsed += 1
	var json := JSON.new()
	if json.parse(bytes.get_string_from_utf8()) != OK:
		return {}
	return json.data if readable(json.data) else {}


# ------------------------------------------------------- the save's time --

## [param utc] — a save's time as it is kept, `2026-10-23T09:07:00Z` — as
## the player's clock shows it, `2026-10-23 11:07` (campaign of
## 2026-10-23: the lists showed the UTC time as if it were the local one).
## Godot reads the zone's offset only as it stands now, so a save from the
## other side of a summer-time change shows an hour off.
static func local_time(utc: String) -> String:
	return time_at(utc, int(Time.get_time_zone_from_system().get("bias", 0)))


## [param utc] on a clock [param bias_minutes] ahead of UTC; a time not in
## the save's form as it is written, "" for "".
static func time_at(utc: String, bias_minutes: int) -> String:
	var plain := utc.trim_suffix("Z")
	if not _iso_time(plain):
		return plain.replace("T", " ").left(16)
	var unix := Time.get_unix_time_from_datetime_string(plain)
	return Time.get_datetime_string_from_unix_time(unix + bias_minutes * 60, true).left(16)


## Whether [param text] is `YYYY-MM-DDTHH:MM:SS`.
static func _iso_time(text: String) -> bool:
	if text.length() != 19 or text[4] != "-" or text[7] != "-" or text[10] != "T" \
			or text[13] != ":" or text[16] != ":":
		return false
	for at in [0, 5, 8, 11, 14, 17]:
		var digits := text.substr(at, 4 if at == 0 else 2)
		if not digits.is_valid_int() or digits.begins_with("-") or digits.begins_with("+"):
			return false
	return true
