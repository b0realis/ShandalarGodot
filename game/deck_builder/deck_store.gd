class_name DeckStore
extends RefCounted
## `&Load deck` / `&Save deck` — where the Deck Builder's decks live and
## the 1997 words it uses while moving them — plus the two [QoL] doors out
## of and into that world, `Export deck` and `Import deck`.
##
## Two directories, always both listed:
##   res://decks/   the decks the project ships (read-only in an export) —
##                  the five starter decks at the top, and since
##                  2026-09-02 the ported 1997 MicroProse decks and the
##                  tournament / community / extended community decks in
##                  one subfolder per provenance group (`docs/decks-1997.md`)
##   user://decks/  everything the player builds
## `game/setup_screen.gd` scans the same pair, which is what makes
## "a deck you save is a deck you can duel with" true rather than aspirational.
##
## FILE FORMAT. The original wrote `.dck` and the manual is firm about it
## — *"the file must be a legal DOS file name (only eight characters
## before the period, please) and must have a .dck extension to be
## recognized by Magic: The Gathering as a valid deck file."* We write the
## project's own `.deck` text instead: it round-trips losslessly through
## [DeckList], it is readable in a text editor, and it is what the rest of
## the project already reads. `tools/deck_convert.gd` converts either way
## for anyone who wants the 1997 file. The eight-character DOS limit is
## not reimposed.

const SHIPPED_DIR := "res://decks"
const USER_DIR := "user://decks"
const EXTENSION := ".deck"

## Saved-deck formats indexed automatically. Plain .txt is explicitly imported:
## the decks folder also contains non-deck text such as ratings.txt.
const READABLE := [".deck", ".dec", ".dck"]

# The 1997 messages, verbatim but with `.dck` replaced by the actual file
# name so they stay true of what we write. All five are in the GENUINE
# 1997 table, `s30/assets/text/Menus.txt` — `shandalar-src/Program/
# Menus.txt` is the Manalink-updated copy and must not be quoted.
const SAVED := "%s has been saved."                            # @SAVED, :269
const SAVE_ERROR := "There was an error opening %s. The deck has not been saved."
const DECK_EXISTS := "%s already exists. Do you wish to over write?"
const LOAD_ERROR := "%s is not a valid deck file."             # @DECKLOADERROR, :297
const SAVE_QUESTION := "Do you wish to save %s?"               # @SAVE, :265


## Every deck file in both directories, shipped first, each sorted by
## name. Paths, not names — the caller loads them with DeckList.
##
## THE SHIPPED FOLDER HAS SUBFOLDERS since 2026-09-02 — one per provenance
## group, `decks/1997/originals/`, `decks/1997/ancients/`, …,
## `decks/tournament/`, `decks/community/`, `decks/extended_community/`
## (`docs/decks-1997.md`) — and this is the one place
## that walks them. The order is deliberate: the top-level files first
## (the five starter decks, so `all_deck_paths()[0]` is still
## `big_green.deck` and every test that leans on that still holds), then
## the subfolders depth-first, each folder sorted, then the player's own.
## [method deck_paths_in] itself stays ONE folder, no descent — it is what
## the tests use to mean "the starter decks", and `user://decks` is never
## walked below its top level because the Deck Builder saves flat.
static func all_deck_paths() -> Array[String]:
	var out: Array[String] = []
	out.append_array(shipped_paths())
	out.append_array(deck_paths_in(USER_DIR))
	return out


## EVERY DECK THE GAME SHIPS — the five starter decks and the ported 1997,
## tournament, community and extended community decks under them, in
## [method all_deck_paths]'s order and without the player's own. The half
## of that list that is READ-ONLY, which is why it is a function: the
## provenance guard below asks it what the game shipped, and asking the
## whole list and then filtering would have made "shipped" mean two
## different things in one file.
static func shipped_paths() -> Array[String]:
	var out: Array[String] = []
	out.append_array(deck_paths_in(SHIPPED_DIR))
	out.append_array(shipped_subfolder_paths())
	return out


## Every deck file below [constant SHIPPED_DIR]'s subfolders — the ported
## 1997, tournament, community and extended community decks — depth-first,
## folders and files each sorted.
## The top-level starter decks are NOT in this list; see
## [method all_deck_paths] for the whole.
static func shipped_subfolder_paths() -> Array[String]:
	var out: Array[String] = []
	for sub in subfolders_of(SHIPPED_DIR):
		_walk(sub, out)
	return out


static func _walk(dir_path: String, out: Array[String]) -> void:
	out.append_array(deck_paths_in(dir_path))
	for sub in subfolders_of(dir_path):
		_walk(sub, out)


## The subfolders of [param dir_path], sorted, as full paths. Hidden
## folders (a leading dot) are skipped, as [CardRegistry] skips them.
static func subfolders_of(dir_path: String) -> Array[String]:
	var found: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return found
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if dir.current_is_dir() and not entry.begins_with("."):
			found.append(dir_path + "/" + entry)
		entry = dir.get_next()
	dir.list_dir_end()
	found.sort()
	return found


static func deck_paths_in(dir_path: String) -> Array[String]:
	var found: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return found
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir():
			for suffix in READABLE:
				if entry.to_lower().ends_with(suffix):
					found.append(dir_path + "/" + entry)
					break
		entry = dir.get_next()
	dir.list_dir_end()
	found.sort()
	return found


## [QoL] ONE LINE DESCRIBING A DECK FILE, for the `Load Deck` list:
## `Big Green — 40 cards · big_green.deck`. The 1997 list could only show
## the file name, because an eight-character DOS name was all a `.dck`
## carried outside itself; ours carry a title and a card count, and a
## player with a dozen saved decks should not have to LOAD one to find out
## which it is. The file name stays on the line — it is what `@DECKEXISTS`
## and `Delete` talk about.
##
## A file that will not parse still gets a line, naming itself, so the
## list never hides a deck the player can see in the folder.
static func describe(path: String) -> String:
	return describe_list(DeckList.load_file(path, false, true), path)


## [method describe] for a list already read — the Load Deck dialog reads
## every file once and wants the line AND the colours from the same read.
static func describe_list(list: DeckList, path: String) -> String:
	var file := path.get_file()
	if not list.errors.is_empty():
		return "%s  (unreadable)" % file
	var title := list.deck_name if list.deck_name.strip_edges() != "" \
		else file.get_basename()
	# The sideboard is named when there is one: it is fifteen cards the
	# player is choosing between decks with, and until the third audit
	# pass loading a deck in the builder threw it away.
	var size := "%d cards" % list.cards.size() if list.sideboard.is_empty() \
		else "%d + %d cards" % [list.cards.size(), list.sideboard.size()]
	# [QoL] AND HOW MANY OF THEM ARE PROXIES, when any are. A deck that
	# cannot be duelled with should say so on the line you pick it from,
	# not once you have loaded it and gone looking for the Go! button.
	var proxies := "" if list.proxies.is_empty() \
		else "  (%d proxy)" % list.proxies.size()
	return "%s — %s%s · %s" % [title, size, proxies, file]


## The colours a deck's cards are, as an `Mtg.ManaColor` mask — every
## colour with at least one card in the main deck. [QoL] The Load Deck
## list wears it as pips, so *"the blue-white one"* can be found among
## three hundred titles that do not say.
static func colors_of(list: DeckList) -> int:
	var mask := 0
	for card_name in list.cards:
		# `has_card` first: a proxy is not an error here, only a card
		# with no colour to count.
		if CardRegistry.has_card(card_name):
			mask |= CardRegistry.get_card(card_name).color_mask()
	return mask & ~Mtg.ManaColor.C


## True for a deck the player may overwrite or delete — one of their own.
## The manual warns about the other kind: *"If you load and change one of
## the creature decks used in the full game, you must save your version of
## the deck under a new name."*
static func is_user_deck(path: String) -> bool:
	# [QoL] Reproduced 2026-09-12: delete_deck("user://decks_guard_...deck")
	# returned "" and removed a fixture OUTSIDE user://decks. A string
	# prefix also admitted parent escapes. The path is judged as WRITTEN,
	# component by component: it must name a file below `user://decks`, and
	# it may not climb (`..`) at all — a path this store lists never does,
	# and on disk `link/../x` follows the link, which normalising would hide.
	#
	# A LINKED `user://decks` IS STILL THE PLAYER'S (whole-game campaign
	# 2026-10). This used to ask [method GamePaths.is_own], whose rule
	# refuses every linked place for "Forget my zips" — so a player who
	# keeps their decks in a synced folder (`user://decks` a symlink to it)
	# saw every deck they own filed under "Starter decks", with no Delete
	# and "is one of the decks the game ships". The decks folder is where
	# the player's decks live whatever it points at; it is the folder this
	# store saves into and lists. A folder linked in BELOW it still leads
	# elsewhere and is still refused (nothing here lists into one); a
	# linked FILE in it is listed as theirs, and Delete removes the link,
	# never the file it points at.
	var written := path.replace("\\", "/")
	if not written.begins_with("user://"):
		return false
	var parts: Array[String] = []
	for part in written.trim_prefix("user://").split("/", false):
		if part == ".":
			continue
		if part == "..":
			return false
		parts.append(part)
	if parts.size() < 2 or parts[0] != USER_DIR.trim_prefix("user://"):
		return false
	var current := ProjectSettings.globalize_path(USER_DIR)
	for i in range(1, parts.size() - 1):
		var parent := DirAccess.open(current)
		if parent != null and parent.is_link(parts[i]):
			return false
		current = current.path_join(parts[i])
	return true


# ------------------------------------------- provenance: the shipped decks --
#
# THE OWNER'S PLAYTEST, 2026-09-04: *"Default decks of the game should not
# be overwritable by the deck builder! (To keep provenance of deck builds
# from 1997.)"*
#
# THE 1997 GAME SAYS THE SAME THING, which is why this is fidelity and not
# only safety — the printed manual, p.148:
#
#   *"If you load and change one of the creature decks used in the full
#   game, you must save your version of the deck under a new name."*
#
# TWO THINGS HAD TO BE TRUE and only one of them already was.
#
#   1. A SHIPPED FILE IS NEVER WRITTEN. It never could be: [method save]
#      builds its path with [method path_for], which is [constant
#      USER_DIR] and nothing else, and `res://decks` is inside the `.pck`
#      of an exported build anyway. That guarantee is now PINNED rather
#      than incidental (`tests/ui/test_deck_provenance.gd` hashes all
#      shipped files around every write door).
#   2. A SHIPPED DECK IS NEVER SHADOWED, and this is the half that was
#      missing. Save a deck called `Cleric` and the file is
#      `user://decks/cleric.deck`; the Load list and the battle-setup
#      picker then hold TWO decks called Cleric, and which of them is the
#      1997 original is a question the player has no way to answer. The
#      original's own answer to that is the sentence above, so this is
#      it: a save under a shipped deck's name is REFUSED — and refused
#      out loud, with the manual's reason, offering a name that works
#      ([method suggest_name]). The Deck Builder turns it into a save-as
#      rather than a failure.
#
# THE COMPARISON IS BY [method file_stem], on BOTH the shipped file's own
# name and the TITLE inside it, because those are the two names a deck has
# and either one colliding is a muddle:
#
#   * the FILE name, because that is what [method path_for] would collide
#     with and what `@DECKEXISTS` and `Delete` talk about;
#   * the TITLE, because that is what the Load list and the picker
#     actually SHOW ([method describe]) — 233 of the shipped files have a
#     title that does not slugify to their file name (`wc1996_rade.deck`
#     is *"Råde — Worlds 1996 (Erhnamgeddon)"*), so a file-name-only
#     check would have let a second "Råde — Worlds 1996" onto the list.
#
# Running both sides through [method file_stem] is what makes the check
# case- and punctuation-blind: `Cleric`, `cleric` and `Cleric!` are one
# name here, exactly as they are one file there.
#
# WHAT IS NOT GUARDED, deliberately: [method export_deck]. It writes to
# `user://decks/export/`, which [method deck_paths_in] never descends
# into, so an export can shadow nothing — and exporting the game's own
# `Cleric` as a `.dck` for the original program to open is a use of the
# provenance, not a threat to it.

## THE MANUAL'S OWN SENTENCE, p.148, verbatim — the reason shown to the
## player, in 1997's words rather than ours. [DeckGroups] quotes it too,
## for the other half of the same rule (a shipped deck the player edits
## and saves correctly STOPS being a shipped deck).
const NEW_NAME_RULE := "If you load and change one of the creature decks used in the full game, you must save your version of the deck under a new name."
## The refusal, naming the FILE the save would have taken — the way
## `@DECKEXISTS` and [method delete_deck] name theirs.
const SHIPPED_NAME := "%s is one of the decks the game ships — save your version under a new name."
## The whole reason, for the dialog that offers the new name. Plainly, and
## in this order: what happened, why 1997 says so, and what to do now.
const SHIPPED_REASON := "%s\n\n\"%s\"\n— the 1997 manual, p.148\n\nName your version and it saves as your own. The game's copy stays exactly as it shipped."

## Every name `res://decks` has taken, as [method file_stem] keys: one per
## shipped FILE and one per shipped TITLE. A set, so the lookup is O(1).
##
## CACHED, and safe to cache because `res://decks` cannot change while the
## game runs — it is read-only in an exported build and nothing in this
## project writes there. Strings only, so it is not the kind of static
## cache `CONTRIBUTING.md` forbids (no [CardData], no [CardInstance]).
static var _shipped_stems: Dictionary = {}


static func shipped_stems() -> Dictionary:
	if not _shipped_stems.is_empty():
		return _shipped_stems
	for path in shipped_paths():
		_shipped_stems[file_stem(path.get_file().get_basename())] = true
		var title := title_in(read_text(path))
		if title != "":
			_shipped_stems[file_stem(title)] = true
	return _shipped_stems


## Would saving under [param deck_name] take a name the game shipped —
## either a shipped file's name or a shipped deck's title? See the block
## comment above for why both.
static func is_shipped_name(deck_name: String) -> bool:
	return shipped_stems().has(file_stem(deck_name))


## The one-line refusal for [param deck_name], for the status line.
static func shipped_name_refusal(deck_name: String) -> String:
	return SHIPPED_NAME % path_for(deck_name).get_file()


## The whole reason, for the dialog that asks for a new name.
static func shipped_reason(deck_name: String) -> String:
	return SHIPPED_REASON % [shipped_name_refusal(deck_name), NEW_NAME_RULE]


## A NAME THE PLAYER CAN ACTUALLY SAVE UNDER, offered rather than
## demanded. *"My Cleric"* first, because that is what the manual is
## asking for in as many words — YOUR version of the deck — and it reads
## as a person would write it. `Cleric 2` is the fallback for the
## vanishingly unlikely case that `My Cleric` is itself shipped.
##
## It only has to clear the SHIPPED names: a collision with one of the
## player's OWN decks is `@DECKEXISTS`, which already asks before it
## overwrites and is the player's business.
static func suggest_name(deck_name: String) -> String:
	var base := deck_name.strip_edges()
	if base == "":
		base = DeckModel.DEFAULT_NAME
	var mine := "My %s" % base
	if not is_shipped_name(mine):
		return mine
	var n := 2
	while is_shipped_name("%s %d" % [base, n]):
		n += 1
	return "%s %d" % [base, n]


## THE TITLE A DECK FILE DECLARES, or "" when it declares none — the
## `name:` header, or `.dec`'s `// NAME :`. The same two line shapes
## [method DeckList.parse] reads, and the LAST one wins there too, but
## read here without parsing the card list: the guard above asks this of
## every shipped file on every save, and folding 317 decks through
## [DeckList] to learn 317 titles would be a card-name lookup per line.
##
## Tolerant of case (`Name:`) where [method DeckList.parse] is not, which
## is the safe direction for a guard: a file this recognises and the
## parser does not is one more name the player cannot shadow.
static func title_in(text: String) -> String:
	var found := ""
	for raw_line in text.split("\n"):
		var line := raw_line.strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		if line.begins_with("//"):
			var body := line.trim_prefix("//").strip_edges()
			# Match DeckList's exact NAME field, not "Names to try:".
			var colon := body.find(":")
			if colon != -1 and body.substr(0, colon).strip_edges().to_lower() == "name":
				found = body.substr(colon + 1).strip_edges()
			continue
		if line.to_lower().begins_with("name:"):
			found = line.substr(5).strip_edges()
	return found


## Deck title -> the file it saves to. Spaces and punctuation become
## underscores so the name is portable; the TITLE itself is preserved
## inside the file by the `name:` header, so nothing is lost.
##
## The mapping is many-to-one — "Knights!" and "Knights?" both land on
## `knights.deck` — which is exactly the collision the original's
## eight-character DOS names had, and it is caught the same way: `Save
## deck` checks [method exists] and puts `@DECKEXISTS` up naming the FILE
## before it overwrites anything.
##
## A DECK SAVED UNDER THE FOLD BEFORE 2026-10 KEEPS ITS FILE (whole-game
## campaign 2026-10): a title with letters beyond ASCII has a stem of its
## own since then ([method file_stem]), and the file such a deck was saved
## to earlier — `2.deck` for "Красная 2" — is still its file while no
## file under the new stem exists and the title inside it is this title.
## A re-save then writes it in place instead of leaving a second copy
## beside it, and a DIFFERENT title that shared the old fold is not told
## that file is its own.
static func path_for(deck_name: String) -> String:
	var path := "%s/%s%s" % [USER_DIR, file_stem(deck_name), EXTENSION]
	if FileAccess.file_exists(path):
		return path
	# A DECK SAVED UNDER AN OLDER STEM KEEPS ITS FILE: the fold before
	# 2026-10 (above), and a long title's uncapped stem from before the
	# cap of 2026-10-12 ([constant STEM_MAX]).
	for before in [_stem_before_2026_10(deck_name), _stem_before_cap(deck_name)]:
		if before == "":
			continue
		var old := "%s/%s%s" % [USER_DIR, before, EXTENSION]
		# Not [method read_text]: its counter is the setup screen's.
		if FileAccess.file_exists(old) and title_in(FileAccess.get_file_as_string(old)) \
				.strip_edges().to_lower() == deck_name.strip_edges().to_lower():
			return old
	return path


static func file_stem(deck_name: String) -> String:
	var title := deck_name.strip_edges().to_lower()
	var out := _ascii_fold(title)
	# A TITLE WITH LETTERS BEYOND ASCII (whole-game campaign 2026-10): the
	# fold drops them, so `Красная 2` and `Синяя 2` both came to `2`,
	# `白デッキ2` and `黒デッキ2` too, `Ωmega` and `Σmega` to `mega` — one
	# file for two decks, and the second save asked to overwrite a file
	# named for neither. Such a title keeps what folds and adds a digest of
	# the whole title, so it is still recognisable and its own; a title
	# that is ASCII (punctuation from beyond it included — see [method
	# _has_letters_beyond_ascii]) keeps the stem it always had.
	if out != "" and _has_letters_beyond_ascii(title):
		return _capped(out) + "_" + title.md5_text().left(10)
	# A LONG TITLE IS CAPPED (campaign 2026-10-12): the stem had no limit,
	# so a title past ~245 characters — a long name pasted in, a `.dec`
	# import's `// NAME :` — named a file the filesystem refuses, and that
	# deck could never be saved or exported. A stem past [constant
	# STEM_MAX] keeps its first part and adds a digest of the whole title,
	# so two long titles that begin alike are still two files.
	if out.length() > STEM_MAX:
		return _capped(out) + "_" + title.md5_text().left(10)
	# A TITLE WITH NOTHING LATIN IN IT (bug pass of 2026-10-03): `Колода
	# огня` and `龍のデッキ` both folded to "" and so to `new_deck` — the
	# default deck's file, and each other's, so the second save asked to
	# overwrite the first. Such a title gets a stem of its own from its
	# digest.
	if out == "" and title != "":
		return "deck_" + title.md5_text().left(10)
	return _device_safe(out) if out != "" else "new_deck"


## The title (already lower-cased) folded to a-z, 0-9 and single
## underscores, trimmed — every stem's base.
static func _ascii_fold(title: String) -> String:
	var out := ""
	for ch in title:
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	return out.trim_prefix("_").trim_suffix("_")


## [QoL] Portable even when the deck is created on Linux or macOS.
## Reproduced 2026-09-13: path_for("CON") -> user://decks/con.deck.
## Windows reserves these device stems even with an extension:
## https://learn.microsoft.com/en-us/windows/win32/fileio/naming-a-file
static func _device_safe(out: String) -> String:
	var numbered_device := out.length() == 4 and out.left(3) in ["com", "lpt"] \
		and out[3] >= "1" and out[3] <= "9"
	if out in ["con", "prn", "aux", "nul"] or numbered_device:
		return "deck_" + out
	return out


## Does [param title] hold a character the fold would drop that tells two
## titles apart — a letter, digit or mark of any script past ASCII (Latin
## with accents from U+00C0 on, Cyrillic, Greek, CJK, …), or a symbol?
## The punctuation past ASCII is NOT such a character: Latin-1's no-break
## space, quotes and signs (below U+00C0, and × ÷) and the General
## Punctuation block (dashes, curly quotes, the ellipsis) fold exactly as
## their ASCII twins do, so "Red — Deck" stays `red_deck`.
static func _has_letters_beyond_ascii(title: String) -> bool:
	for ch in title:
		var code: int = String(ch).unicode_at(0)
		if code < 0xC0 or code == 0xD7 or code == 0xF7 or code == 0xFEFF:
			continue
		if code >= 0x2000 and code <= 0x206F:
			continue
		return true
	return false


## The stem [param deck_name] had before the campaign of 2026-10 gave
## titles with letters beyond ASCII stems of their own, or "" where that
## stem is today's ([method path_for] finds a deck saved under it).
static func _stem_before_2026_10(deck_name: String) -> String:
	var title := deck_name.strip_edges().to_lower()
	var out := _ascii_fold(title)
	if out == "" or not _has_letters_beyond_ascii(title):
		return ""
	return _device_safe(out)


# --- campaign 2026-10-12 f-deck: a capped stem ---

## The longest folded part of a stem, in bytes (the fold is ASCII). With
## the digest, the extension and a pending-write suffix the file name stays
## far inside the 255 bytes a filesystem allows.
const STEM_MAX := 80


static func _capped(out: String) -> String:
	if out.length() <= STEM_MAX:
		return out
	return out.left(STEM_MAX).trim_suffix("_")


## The stem [param deck_name] had before [constant STEM_MAX] capped it, or
## "" where that stem is today's.
static func _stem_before_cap(deck_name: String) -> String:
	var title := deck_name.strip_edges().to_lower()
	var out := _ascii_fold(title)
	if out.length() <= STEM_MAX:
		return ""
	if _has_letters_beyond_ascii(title):
		return out + "_" + title.md5_text().left(10)
	return _device_safe(out)


static func exists(deck_name: String) -> bool:
	return FileAccess.file_exists(path_for(deck_name))


## Write [param deck] to user://decks/. Returns "" on success or the
## refusal to show — `@NAMEYOURDECK` when it has no title, [constant
## SHIPPED_NAME] when the name is one the game shipped (the manual's own
## rule, p.148 — see the provenance block above), `@DECKSAVEERROR` when
## the file will not open.
##
## THE PATH IS ALWAYS [constant USER_DIR]. There is no branch here that
## can write anywhere else, which is what makes "a shipped deck can never
## be written" a property of the code rather than a promise.
##
## [param path] is the file to write when it is not the one the title names
## — the file the deck was LOADED from (campaign 2026-10-12: Save after
## Load wrote a second same-titled file beside a draft deck's
## `draft-<stamp>.deck`). It must be one of the player's own
## ([method is_user_deck]); anything else is refused, never written.
static func save(deck: DeckModel, path := "") -> String:
	if deck.deck_name.strip_edges() == "":
		return DeckModel.NAME_YOUR_DECK
	# THE LAST DOOR, not the only one. The Deck Builder catches this
	# earlier and turns it into a save-as with the manual's reason
	# ([method DeckBuilderScreen._save_under_a_new_name]); this is the
	# belt under it, so a caller that forgets — a future command, a tool,
	# a test — still cannot put a second `Cleric` in `user://decks`.
	if is_shipped_name(deck.deck_name):
		return shipped_name_refusal(deck.deck_name)
	if path == "":
		path = path_for(deck.deck_name)
	elif not is_user_deck(path):
		return SAVE_ERROR % path.get_file()
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(USER_DIR))
	# WHOLE OR NOT AT ALL (bug pass of 2026-10-03): the deck was written
	# over in place and the write never checked, so a full disk cut the
	# player's deck short and this said it had been saved.
	return _write_refusal(path, Settings.write_atomically(path, deck.to_text().to_utf8_buffer()))


## `%s has been saved.` — the line to show after a successful save, naming
## [param path] when the save was given one ([method save]).
static func saved_message(deck: DeckModel, path := "") -> String:
	return SAVED % (path if path != "" else path_for(deck.deck_name)).get_file()


## Load one deck file into a [DeckModel]. Null means the file is not a
## deck file at all, and `@DECKLOADERROR` — *"%s.dck is not a valid deck
## file."* — is the first line of [param out_report].
##
## A file that IS a deck but names cards we have not built yet LOADS. That
## is the audit pass's correction (2026-08-31): the loader was strict, so
## one unimplemented card refused the whole file and the player got a
## builder that would not open their own deck. The duel's own loader is
## still strict, so an unplayable deck cannot reach a duel by this door.
##
## WHAT HAPPENS TO THOSE NAMES CHANGED ON 2026-09-01: they used to be
## DROPPED, with a line saying which — so a deck opened in the builder and
## saved came back one card short, silently, and the player's own deck was
## edited by opening it. They are now kept as PROXIES ([ProxyCard]): the
## count is right, the file round-trips unchanged, the deck can be looked
## at, and [method DeckModel.proxy_problem] is what says it cannot be
## played. (s30 drops them on the save side —
## `domain/collection.go:258-261` — which is the behaviour this replaces.)
static func load_deck(path: String, out_report: Array) -> DeckModel:
	var lenient := DeckList.load_file(path, false, true)
	if not lenient.errors.is_empty():
		out_report.append(LOAD_ERROR % path.get_file())
		out_report.append_array(lenient.errors)
		return null
	var model := _fold(lenient, out_report)
	var text := read_text(path)
	model.notes = DeckModel.notes_from_text(text)
	model.draft_comments = DeckModel.draft_comments_from_text(text)
	# CARRIED, NOT JUDGED. [method DeckGroups.raw_in] returns whatever the
	# file wrote; the builder never offers a way to type one, and
	# [method DeckGroups.of] still derives `User-created` from the PATH —
	# so keeping the line cannot forge a heading, and dropping it (which
	# is what happened before the third audit pass) silently reclassified
	# every shipped deck a player opened and saved.
	model.group = DeckGroups.raw_in(text)
	return model


## ONE LENIENTLY-PARSED [DeckList] FOLDED INTO A [DeckModel], proxies and
## all. Shared by [method load_deck] and by both halves of Import, which
## is what makes an imported proxy and a loaded one the same object.
##
## Every name goes in verbatim — [method DeckModel.add_proxy] for the ones
## the registry does not know, the plain count for the rest. The names it
## had to proxy are REPORTED in [param out_report] rather than hidden: the
## player is about to be told this deck cannot be duelled with, and the
## first thing they will want is the list.
static func _fold(list: DeckList, out_report: Array) -> DeckModel:
	CardRegistry.ensure_loaded()
	var model := DeckModel.new()
	model.deck_name = list.deck_name if list.deck_name != "" \
		else DeckModel.DEFAULT_NAME
	model.required_packs = list.required_packs.duplicate()
	model.printings = DeckPrintings.keep_present(list.printings, list.cards + list.sideboard)
	for card_name in list.cards:
		model.counts[card_name] = int(model.counts.get(card_name, 0)) + 1
	for card_name in list.sideboard:
		model.sideboard[card_name] = int(model.sideboard.get(card_name, 0)) + 1
	if not list.proxies.is_empty():
		out_report.append(PROXIED % [list.proxies.size(),
			"" if list.proxies.size() == 1 else "s",
			", ".join(PackedStringArray(list.proxies))])
	# A name several cards answer to was not guessed at: say which.
	for written in list.doubtful:
		out_report.append(DOUBTFUL % [written, " or ".join(list.doubtful[written])])
	return model


# ------------------------------------------------------- [QoL] import --
# `&Load deck` reads the decks this project keeps ([constant SHIPPED_DIR]
# and [constant USER_DIR]). IMPORT reads a deck from ANYWHERE — a file the
# player points at, or a decklist they paste — and is the other end of the
# `Export deck` road that already exists.
#
# It is ours. `grep -a` over `Program/UIStrings.txt`, `Program/Text.res`,
# `Program/prompts*.txt` and the genuine 1997 `s30/assets/text/Menus.txt`
# finds no "import" and no "paste": the original moved decks by copying
# `.dck` files in DOS, which is why `@DECKLOADERROR` and `@DECKEXISTS`
# talk about file names and nothing talks about importing. So the command
# is marked `[QoL]` in the mini-menu like every other addition.
#
# WHAT MAKES IT DIFFERENT FROM `Load deck` is one word: LENIENT. Load
# already tolerates an unknown name; import is the door that name is
# EXPECTED to come through, so it says how many it proxied and the screen
# leads with that.

## The line a lenient fold reports when it had to proxy names. Ours, in
## our own voice, and it names them — see [ProxyCard].
const PROXIED := "%d card%s became a proxy: %s"
## A written name that more than one card answers to ([member
## DeckList.doubtful]) — left a proxy, and both cards named.
const DOUBTFUL := "\"%s\" could be %s. Write the name out in full."
## What Import can read. Every format [DeckList] parses, which is every
## format this project writes.
const IMPORT_FILTERS := ["*.deck ; Shandalar deck", "*.dec ; Decklist",
	"*.dck ; MicroProse 1997 deck", "*.txt ; Plain-text decklist"]


## IMPORT A DECK FILE FROM ANYWHERE ON DISK. Returns the model, or null
## with `@DECKLOADERROR` in [param out_report] when the file is not a deck
## at all. Routing is by EXTENSION, exactly as [method DeckList.load_file]
## already routes it — `.dck` to the MicroProse parser, everything else to
## the text one.
static func import_file(path: String, out_report: Array) -> DeckModel:
	# ONE READ serves the cards and the `# note:` / `# group:` lines, and
	# the text is SNIFFED as well as routed by extension (campaign
	# 2026-10-12): Forge writes `.dck` too, and an Arena or Moxfield list
	# saved as `.txt` has its own headers ([method foreign_list]).
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		out_report.append(LOAD_ERROR % path.get_file())
		out_report.append("cannot open '%s'" % path)
		return null
	var text := file.get_as_text()
	file.close()
	var lenient := foreign_list(text, path)
	if not lenient.errors.is_empty():
		out_report.append(LOAD_ERROR % path.get_file())
		out_report.append_array(lenient.errors)
		return null
	var model := _fold(lenient, out_report)
	# A pasted-in or foreign file carries no `# note:` / `# group:` of
	# ours unless it came FROM us.
	model.notes = DeckModel.notes_from_text(text)
	model.draft_comments = DeckModel.draft_comments_from_text(text)
	model.group = DeckGroups.raw_in(text)
	return model


## IMPORT A DECKLIST THE PLAYER PASTED. Same fold, same proxies, no file —
## which is how a decklist actually travels today (a forum post, a Discord
## message, another program's export box).
##
## The FORMAT IS SNIFFED rather than asked for, because a pasted list has
## no extension to route on: [method looks_like_dck] recognises the 1997
## file by its own line shape. [param fallback_name] names a list whose
## text does not name itself.
static func import_text(text: String, fallback_name: String,
		out_report: Array) -> DeckModel:
	var lenient := DeckList.new()
	if looks_like_dck(text):
		lenient.parse_dck(text, fallback_name, false, true)
	else:
		lenient.parse_foreign(text, fallback_name, true)
	if not lenient.errors.is_empty():
		out_report.append(PASTE_ERROR)
		out_report.append_array(lenient.errors)
		return null
	var model := _fold(lenient, out_report)
	model.notes = DeckModel.notes_from_text(text)
	model.draft_comments = DeckModel.draft_comments_from_text(text)
	return model


## [param text] read from [param path] the way Import reads a file: the
## 1997 `.dck` by its card lines (or by its extension when it is not a
## Forge file), everything else LENIENTLY and with other programs' exports
## understood ([method DeckList.parse_foreign]) — a plain `.txt` with its
## blank-line sideboard, a `.dec` or `.deck` without one, as before.
static func foreign_list(text: String, path: String) -> DeckList:
	var list := DeckList.new()
	var base := path.get_file().get_basename()
	var ext := path.get_extension().to_lower()
	if looks_like_dck(text) or (ext == "dck" and not DeckList.looks_like_forge(text)):
		list.parse_dck(text, base, false, true)
	else:
		list.parse_foreign(text, base, ext == "txt")
	return list


## `@DECKLOADERROR` has a file name in it and a pasted list has none, so
## this is the same sentence about the same problem, in our own words.
const PASTE_ERROR := "That is not a decklist we can read."


## IS THIS PASTED TEXT THE 1997 `.dck` FORMAT? Its card lines are
## `.<id> TAB <count> TAB <name>` ([method DeckList.parse_dck]) and no
## other format this project reads has a line beginning with a dot, so one
## such line settles it. The `.v<Colour>` sideboard headers count too — a
## `.dck` whose maindeck is empty is still a `.dck`.
##
## Sniffing rather than asking: a player pasting a decklist should not
## have to know which of three formats they are holding, and getting it
## wrong would be a parse error instead of a deck.
static func looks_like_dck(text: String) -> bool:
	for raw_line in text.split("\n"):
		var line := raw_line.strip_edges()
		if line.begins_with(".v"):
			return true
		if line.begins_with(".") and line.contains("\t"):
			return true
	return false


## THE FILE'S RAW TEXT. [DeckList] is an `engine/` class and stays pure,
## so it neither knows nor needs to know about the two fields that ride as
## `#` comments — `# note:` and `# group:`, both of which [method
## DeckList.parse] simply skips. This is what reads them back, and it is
## ONE read of the file for both: [method load_deck] used to open the file
## a second time just for the notes.
static func read_text(path: String) -> String:
	reads += 1
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var text := file.get_as_text()
	file.close()
	return text


## HOW MANY TIMES [method read_text] HAS OPENED A FILE this process — a
## counter and nothing more, for the test that holds the battle setup
## screen to one read per deck (`tests/ui/test_setup_screen.gd`): the
## picker once read every deck's heading once per heading per seat, and
## nothing but a count can tell that apart from a screen that reads each
## file once, because both show the same rows.
static var reads := 0


# --------------------------------------------------------- [QoL] export --
# Save writes `user://decks/<name>.deck`, which is the format this project
# reads. EXPORT writes the same deck somewhere a DIFFERENT program can
# read it (the reasoning is at DeckModel.to_dec_text): the community
# decklist every modern tool imports, the 1997 file the original game itself
# opens, and since issue #45 (2026-12-31) the plain list a website's paste
# box takes — which Export deck also puts on the clipboard, with no file in
# the story. They land in `user://decks/export/` so an export never shadows
# a save.

const EXPORT_DIR := "user://decks/export"
## Menu label -> extension. The order is the order the mini-menu lists them.
const EXPORT_FORMATS: Array = [
	["Plain text (.txt) — for deck sites and chats", ".txt"],
	["Decklist (.dec) — for other Magic programs", ".dec"],
	["MicroProse 1997 (.dck) — for the original game", ".dck"],
]
const ID_TABLE_PATH := "res://cards/data/dck_ids.txt"
const EXPORTED := "%s has been exported."


## Write [param deck] out in [param extension] (".txt", ".dec" or ".dck").
## Returns "" on success or the refusal to show, and appends the path
## written to [param out_path] so the caller can name it.
static func export_deck(deck: DeckModel, extension: String,
		out_path: Array) -> String:
	if deck.total() == 0:
		return "There is nothing to export."
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(EXPORT_DIR))
	# A `.dck` is named by its title, not the stem (the bug campaign c12,
	# h5-2): the 1997 deck builder lists a deck only when its file is
	# `<the title on its first line>.dck` ([method DeckModel.dck_title]).
	var stem := deck.dck_title() if extension == ".dck" else file_stem(deck.deck_name)
	var path := "%s/%s%s" % [EXPORT_DIR, stem, extension]
	# Whole or not at all, as [method save] writes.
	var text := deck.to_dck_text(dck_ids()) if extension == ".dck" \
		else (deck.to_plain_text() if extension == ".txt" else deck.to_dec_text())
	var refusal := _write_refusal(path, Settings.write_atomically(path, text.to_utf8_buffer()))
	if refusal != "":
		return refusal
	out_path.append(path)
	return ""


## The sentence for a write that did not happen, or "" when it did. A file
## the player made read-only is refused rather than replaced
## ([method Settings.write_atomically], campaign 2026-10-12) and is said
## as such; anything else is `@DECKSAVEERROR`.
static func _write_refusal(path: String, err: Error) -> String:
	if err == OK:
		return ""
	if err == ERR_FILE_NO_PERMISSION:
		return READ_ONLY % path.get_file()
	return SAVE_ERROR % path.get_file()


const READ_ONLY := "%s is read-only. The deck has not been saved."


## card name -> the original's numeric id, from the 371-entry table
## `tools/deck_convert.gd` harvested from a real game copy. Cached: the
## table is only read when a `.dck` is actually written.
static var _ids: Dictionary = {}

static func dck_ids() -> Dictionary:
	if not _ids.is_empty():
		return _ids
	var file := FileAccess.open(ID_TABLE_PATH, FileAccess.READ)
	if file == null:
		return _ids
	while not file.eof_reached():
		var line := file.get_line().strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		# `name|id`, the shape tools/deck_convert.gd harvested it in.
		var bar := line.rfind("|")
		if bar == -1:
			continue
		var card_name := line.substr(0, bar).strip_edges()
		var id := line.substr(bar + 1).strip_edges()
		if id.is_valid_int():
			_ids[card_name] = id.to_int()
	file.close()
	return _ids


## Delete one of the player's own decks. Shipped decks refuse.
static func delete_deck(path: String) -> String:
	if not is_user_deck(path):
		# ONE VOICE with the save guard above — Delete and Save refuse a
		# shipped deck for the same reason and say it in the same words.
		return SHIPPED_NAME % path.get_file()
	var err := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if err != OK:
		# ITS OWN SENTENCE (campaign 2026-10-12): a refused Delete said "The
		# deck has not been saved", which is the save's.
		return DELETE_ERROR % [path.get_file(), error_string(err)]
	return ""


## A Delete the folder refused, and the system's reason.
const DELETE_ERROR := "%s could not be deleted (%s)."
