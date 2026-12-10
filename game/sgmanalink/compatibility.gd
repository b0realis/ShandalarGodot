class_name SgCompatibility
extends RefCounted
## Portable compatibility stamp, not authentication or cheat detection.
## Bump RULES_REVISION whenever engine/card behavior changes without a release
## version change. The catalogue digest additionally pins printed definitions.
## The readable stamp travels beside the digest so a mismatch can be named
## ("you run 0.31.0", "the host has Pack 3 enabled") instead of only detected.

const RULES_REVISION := "sgmanalink-rules-engine-campaign-2026-12-10"
const MAX_PACKS := 12
static var _fingerprint := ""
static var _cache_key := ""

static func fingerprint() -> String:
	CardRegistry.ensure_loaded()
	var cache_key := str([CardRegistry.revision, SgProtocol.VERSION, RULES_REVISION,
		ProjectSettings.get_setting("application/config/version", "")])
	if _cache_key == cache_key and not _fingerprint.is_empty(): return _fingerprint
	var names: Array = CardRegistry._cards.keys()
	names.sort()
	var catalogue: Array = []
	for name in names:
		var card := CardRegistry.get_card(name)
		catalogue.append([name, str(card.cost), card.oracle_text, card.types, card.power, card.toughness])
	# A community card is pinned by what plays of it (its spec), not only by
	# its printed lines (two cards may print alike and differ by a subtype).
	_fingerprint = JSON.stringify([SgProtocol.VERSION, RULES_REVISION,
		ProjectSettings.get_setting("application/config/version", ""), catalogue,
		community_mark()]).sha256_text()
	_cache_key = cache_key
	return _fingerprint


static func game_version() -> String:
	return String(ProjectSettings.get_setting("application/config/version", ""))


## Enabled card pack ids, sorted; the packs a duel's catalogue is built from.
static func enabled_packs() -> Array:
	var packs: Array = []
	for id in CardPacks.available_ids():
		if CardPacks.is_enabled(id): packs.append(String(id))
	# By pack number (2026-11-06), so the lobby reads "Packs 2, 9, 10".
	CardPacks.sort_ids(packs)
	return packs


## Readable, bounded facts about this build. Wire-safe: short ASCII only.
## A game that holds community cards adds their mark ([method
## community_mark]); one without them sends the stamp it always did.
static func stamp() -> Dictionary:
	var out := {"game": game_version(), "rules": RULES_REVISION, "packs": enabled_packs()}
	var mark := community_mark()
	if mark != "":
		out["community"] = mark
	return out


## The first words of a community-card difference — the lobby says it in red.
const COMMUNITY_WORDS := "Community cards differ"


## The community cards this game holds, as `count-digest` ("" for none):
## both players need the same ones, and this names the difference the
## catalogue digest only detects.
static func community_mark() -> String:
	# Counted once per card pool (the lobby asks for every table row), from
	# the saved cards — never the one the creator is making.
	if _mark_revision == CardRegistry.revision and _mark_revision >= 0:
		return _mark
	var names := CardRegistry.community_names()
	names.sort()
	var specs: Array = []
	for name in names:
		specs.append(CommunityCards.saved_spec(name))
	_mark = mark_of(specs)
	_mark_revision = CardRegistry.revision
	return _mark


static var _mark := ""
static var _mark_revision := -1


## The mark of [param specs], the cards' specs in the order of their names
## ("" for none) — the same words on both computers for the same cards.
static func mark_of(specs: Array) -> String:
	if specs.is_empty():
		return ""
	var rows: Array = []
	for spec in specs:
		rows.append(_playing_spec(spec if spec is Dictionary else {}))
	return "%d-%s" % [rows.size(), JSON.stringify(rows, "", true).sha256_text().left(12)]


## One community card's digest over what of it plays (64 hex digits): two
## players' cards of one name with the same digest are the same card at a
## table ([SgCardTransfer] compares them card by card).
static func card_digest(spec: Dictionary) -> String:
	return JSON.stringify(_playing_spec(spec), "", true).sha256_text()


## What of a community card plays — all but its look, flavor, artist, set
## name and rarity: two players' cards that differ there may meet; any
## other difference (a subtype, legendary, a rule) is another card.
static func _playing_spec(spec: Dictionary) -> Dictionary:
	var out := spec.duplicate(true)
	for key in ["look", "flavor", "artist", "set_name", "rarity", "format", "version",
			"author", "card_version", "id"]:
		out.erase(key)
	return out


static func community_differs(mine: Dictionary, theirs: Dictionary) -> bool:
	return String(mine.get("community", "")) != String(theirs.get("community", ""))


static func _community_count(mark: String) -> String:
	if mark == "":
		return "no community cards"
	var n := int(mark.get_slice("-", 0))
	return "%d community card%s" % [n, "" if n == 1 else "s"]


static func valid_stamp(value: Variant) -> bool:
	var keys := ["game", "rules", "packs"]
	if value is Dictionary and value.has("community"):
		keys.append("community")
		if not plain(value.community, 24): return false
	if not value is Dictionary or not SgProtocol.exact(value, keys) \
		or not plain(value.game, 24) or not plain(value.rules, 48) \
		or not value.packs is Array or value.packs.size() > MAX_PACKS:
		return false
	for id in value.packs:
		if not plain(id, 12): return false
	return true


## Version-like text: ASCII letters, digits, dots, dashes and underscores.
static func plain(value: Variant, limit: int) -> bool:
	if not value is String or value.is_empty() or value.length() > limit:
		return false
	for c in value:
		if not "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-".contains(c):
			return false
	return true


static func pack_labels(ids: Array) -> String:
	if ids.is_empty(): return "no card packs"
	var numbers: PackedStringArray = []
	for id in ids: numbers.append(String(id).trim_prefix("pack-"))
	return ("Pack " if ids.size() == 1 else "Packs ") + ", ".join(numbers)


## One line for the lobby: what the other computer must match.
static func summary() -> String:
	return "Shandalar %s  ·  %s" % [game_version(), pack_labels(enabled_packs())]


## Name the first difference between the reader's own stamp and another one,
## or "" when they agree. Read from the reader's side: "you" versus `them`.
static func difference(mine: Dictionary, theirs: Dictionary, them := "The host") -> String:
	if not valid_stamp(mine) or not valid_stamp(theirs):
		return "%s runs an unknown game build." % them
	if mine.game != theirs.game:
		return "%s runs Shandalar %s; you run %s. Both players need the same version." % [them, theirs.game, mine.game]
	var missing: Array = []
	for id in theirs.packs:
		if not mine.packs.has(id): missing.append(id)
	var extra: Array = []
	for id in mine.packs:
		if not theirs.packs.has(id): extra.append(id)
	if not missing.is_empty():
		return "%s has %s enabled; you do not. Enable the same packs in Options." % [them, pack_labels(missing)]
	if not extra.is_empty():
		return "You have %s enabled; %s does not. Both players need the same enabled packs." % [pack_labels(extra), them.to_lower()]
	if mine.rules != theirs.rules:
		return "%s runs a different build of Shandalar %s (rules %s; yours is %s). Both players need the same build." \
			% [them, theirs.game, theirs.rules, mine.rules]
	if community_differs(mine, theirs):
		var mine_c := String(mine.get("community", ""))
		var their_c := String(theirs.get("community", ""))
		var counts := "%s has %s; you have %s" % [them, _community_count(their_c), _community_count(mine_c)]
		if mine_c != "" and mine_c.get_slice("-", 0) == their_c.get_slice("-", 0):
			counts = "%s has %s, as you do, but not the same ones" % [them, _community_count(their_c)]
		return "%s: %s. Both players need the same community cards — the same card zips in community_cards." \
			% [COMMUNITY_WORDS, counts]
	return ""


## The same first difference for a table cell: a few words, "" when none.
static func brief(mine: Dictionary, theirs: Dictionary) -> String:
	if not valid_stamp(mine) or not valid_stamp(theirs): return "Unknown build"
	if mine.game != theirs.game: return "Shandalar %s" % theirs.game
	if mine.packs != theirs.packs: return "No card packs" if theirs.packs.is_empty() else pack_labels(theirs.packs)
	if mine.rules != theirs.rules: return "Different build"
	if community_differs(mine, theirs): return "Community cards"
	return ""


## Two SGManalink protocol versions, named from the reader's side
## (2026-10-03). A protocol apart, no other message can be read, so this is
## all either computer can say: each version, and each release when known.
static func protocol_difference(mine: int, theirs: int, my_game := "", their_game := "", them := "The host") -> String:
	# The same release number at two protocols (campaign 2026-12-01): a
	# release re-published with a new protocol and no new number (0.70.18
	# went from 32 to 33). "Both players need the same version" read as
	# nonsense to two players who both run it; the one with the older
	# download gets it again.
	if not their_game.is_empty() and their_game == my_game and theirs != mine:
		var who := "download Shandalar %s again" % my_game if theirs > mine \
			else "%s should download Shandalar %s again" % [them.to_lower(), my_game]
		return "%s runs %s build of Shandalar %s (SGManalink protocol %d; yours uses protocol %d). Both players need the same build: %s." \
			% [them, "a newer" if theirs > mine else "an older", their_game, theirs, mine, who]
	if not their_game.is_empty() and not my_game.is_empty():
		return "%s runs Shandalar %s (SGManalink protocol %d); you run Shandalar %s (protocol %d). Both players need the same version." \
			% [them, their_game, theirs, my_game, mine]
	if not their_game.is_empty():
		return "%s runs Shandalar %s (SGManalink protocol %d); your game uses protocol %d. Both players need the same version." \
			% [them, their_game, theirs, mine]
	# THEIR RELEASE UNKNOWN, OURS KNOWN (campaign 2026-12-02, lan L1): a
	# guest meets the host's other protocol at the handshake, before any
	# hello names a release. It may be the same number (0.70.18 went from
	# 32 to 33), so the words do not end on "the same version" alone.
	if not my_game.is_empty():
		return "%s runs %s build of Shandalar (SGManalink protocol %d; yours uses protocol %d). %s" \
			% [them, "an older" if theirs < mine else "a newer", theirs, mine,
				same_release_advice(mine, theirs, my_game, them)]
	return "%s runs %s version of Shandalar (SGManalink protocol %d; you run %d). Both players need the same version." \
		% [them, "an older" if theirs < mine else "a newer", theirs, mine]


## What to do when the other side's release is unknown but may be this
## game's own [param my_game] at another protocol (campaign 2026-12-02,
## lan L1): the older download is fetched again; any other release needs
## the same version. [param them] names the other side ("The host").
static func same_release_advice(mine: int, theirs: int, my_game: String, them := "The host") -> String:
	var who := "%s should download it again" % them.to_lower() if theirs < mine else "download it again"
	return "If %s also runs Shandalar %s, %s; otherwise both players need the same version." \
		% [them.to_lower(), my_game, who]


## The same for a table cell: the other release when it differs, else the protocol.
static func protocol_brief(theirs: int, their_game := "") -> String:
	if not their_game.is_empty() and their_game != game_version(): return "Shandalar %s" % their_game
	return "Protocol %d" % theirs


## Why two builds with equal stamps still differ: modified files or card data.
static func catalogue_mismatch(them := "The host") -> String:
	return "%s runs Shandalar %s with the same packs, but its card catalogue differs (modified game or card files). Both players need identical, unmodified files." % [them, game_version()]
