class_name Ironman
extends RefCounted
## IRONMAN — the owner, 2026-12-05: *"Yes build it: 1. Delete save 2. Fallen
## list 3. Allow export for keepsake and guard import. 4. Only the hardest
## difficulty at default. 5. Implement a small ironman option toggle button
## besides the Adventure button"* ([member AdventurePlayer.ironman], chosen
## at the Embark). [ours] — 1997 was never Ironman: its end left every
## manual save to be loaded again ([AdventureEndScreen]).
##
##  - ONE SAVE, the running one (the autosave), written as the adventure
##    goes — at every point the world already saves. No slots, no
##    Quickslot, no quickload ([WorldScreen], [SaveSlotsPane]).
##  - A DUEL CANNOT BE LEFT TO BE FOUGHT AGAIN: as one begins, the save is
##    written with the duel marked ([method begin_duel]); the mark goes as
##    its result is applied ([method end_duel]). A save that opens with
##    the mark — the game left, closed or crashed during the duel —
##    settles the duel as LOST ([IronmanDuels]).
##  - THE ADVENTURE'S LOSS (no card to stake, the Spell of Dominion, the
##    final battle) DELETES ITS SAVE and puts the hero first in the Hall of
##    Fame's fallen list ([method fall]).
##  - NO OLDER COPY OPENS: each save is counted ([member
##    AdventurePlayer.save_count]) and the Hall of Fame keeps the last count
##    written ([method HallOfFame.set_ironman_count]); a save with a lower
##    count — a `.bak`, a copy kept aside, an old export — or of a fallen
##    adventure is refused ([method refusal]). The file can be copied with
##    the Hall's own; nothing on a player's own computer can stop that.
##    One `.bak` opens all the same: the one a crash or a power cut leaves
##    when the newest save file is there but cannot be read, one save
##    behind the register (the robustness campaign of 2026-12-07, R3;
##    [member AdventurePlayer.read_past_damage]).
##  - The final battle is "One life" ([member AdventurePlayer.life_rule]).

## Why an Ironman save does not open ([method refusal]).
const FELL := "%s's adventure was Ironman and has fallen: it is in the Hall of Fame's fallen list, and no save of it opens."
const STALE := "This is an older copy of %s's Ironman adventure: only its newest save opens."
## The words said when a duel left unfinished is settled as lost on load.
const DUEL_LOST := "Ironman: the duel you left was lost."
## Said when a duel already decided as the game ended is finished on load.
const DUEL_KEPT := "Ironman: the game ended after your duel; its result stands."
## The same for a creature's riddle (campaign 2026-12-07, ironman 3): left
## unanswered, it counts as answered wrong; answered, the answer stands.
const RIDDLE_LOST := "Ironman: the riddle you left counts as answered wrong."
const RIDDLE_KEPT := "Ironman: the game ended after your riddle; your answer stands."


## WHETHER AN IRONMAN DUEL IS UNDER WAY ([method begin_duel], [method
## end_duel]; the world opened clears it): no shortcut of the duel screen
## may decide it.
static var duel_held := false


## Whether [param player] plays Ironman.
static func on(player: AdventurePlayer) -> bool:
	return player != null and player.ironman


## THE SAVE COUNTED, just before an Ironman save is put into words ([method
## AdventurePlayer.save], [method AdventurePlayer.save_later]).
static func count(player: AdventurePlayer) -> void:
	if on(player):
		player.save_count += 1


## AN IRONMAN SAVE WRITTEN — [param data] as written ([method
## AdventurePlayer.to_dict]): the Hall's register takes its count, so no
## older copy opens. Only after the file is safely written: a write that
## failed leaves the register at the save that is there. A save handed to
## the worker writes it there, right after the save ([method
## AdventurePlayer.save_later]): [param waits] false, for the worker never
## waits for the saves, itself among them ([method
## HallOfFame.set_ironman_count]).
static func written(data: Dictionary, hall_path := "", waits := true) -> void:
	var hero: Variant = data.get("hero")
	var adventure: Variant = data.get("adventure")
	if not hero is Dictionary or not bool((hero as Dictionary).get("ironman", false)):
		return
	var id := String((adventure as Dictionary).get("id", "")) if adventure is Dictionary else ""
	var counted := int((hero as Dictionary).get("save_count", 0))
	if id != "" and counted > 0:
		HallOfFame.set_ironman_count(id, counted, hall_path, waits)


## WHY [param player], just read from a save, may not be played — "" when
## it may: an Ironman adventure fallen, or a copy older than its newest
## save ([method HallOfFame.ironman_count]). THE NEWEST SAVE DAMAGED (the
## robustness campaign of 2026-12-07, R3: a power cut or a battery run out
## soon after a save can leave the renamed file empty or zeroed while the
## Hall's register, written a moment later, holds): its `.bak`, read in its
## place ([member AdventurePlayer.read_past_damage]), opens when it is
## exactly one save behind the register — the save before the damaged one;
## anything older is refused as before.
static func refusal(player: AdventurePlayer, hall_path := "") -> String:
	if not on(player):
		return ""
	var hero := player.name if player.name != "" else "the hero"
	if HallOfFame.fallen_id(player.adventure_id, hall_path):
		return FELL % hero
	var register := HallOfFame.ironman_count(player.adventure_id, hall_path)
	if player.save_count < register and not (player.read_past_damage and player.save_count == register - 1):
		return STALE % hero
	return ""


## A DUEL BEGINS ([param record]: `{kind, …}`, what [IronmanDuels] needs
## to settle it as lost): marked in the player, and the save written
## through [param save] (the world's own, [method IronmanDuels.save_of]) ON
## DISK BEFORE THE DUEL CAN BE PLAYED, so no crash comes between the duel
## and the mark — handed to the save's worker (the smoothness campaign of
## 2026-12-07) and, with [param wait], waited for here ([method
## mark_written]); a riddle's mark is waited for as its answer is taken
## instead ([method EncounterPane.answer]), the riddle read meanwhile.
##
## A MARK NOT WRITTEN DEALS NO DUEL (the robustness campaign of 2026-12-07,
## R1: a full disk, a read-only folder or a file another program held, and
## the duel was dealt all the same, its loss undone by the next start):
## false — the mark cleared, the duel no longer held — and the holder deals
## nothing, stays at the choices the duel came from and says [constant
## WorldScreen.UNSAVED] there. Waiting costs the Duel click the save's time
## on the worker (a few tens of milliseconds with a big hero): the duel is
## dealt as the duel screen is built, too late to take it back unseen. True
## for an adventure not Ironman, and without [param wait].
static func begin_duel(player: AdventurePlayer, record: Dictionary, save: Callable, wait := true) -> bool:
	if not on(player):
		return true
	player.duel_under_way = record.duplicate(true)
	duel_held = true
	# The saves handed over before written first: only the mark's own
	# failure counts ([method mark_written]).
	if AdventurePlayer.saves_pending():
		AdventurePlayer.finish_saves()
	_failed_before_mark = AdventurePlayer.saves_failed
	if save.is_valid():
		save.call()
	return mark_written(player) if wait else true


## How many saves had failed as the last mark was handed over ([method
## begin_duel]); -1 before any.
static var _failed_before_mark := -1


## WHETHER THE MARK [method begin_duel] HANDED OVER IS ON DISK, once the
## save's worker has written it (waited for here): true when no save failed
## since; false — the mark cleared, the duel no longer held — when it could
## not be written. True for an adventure not Ironman.
static func mark_written(player: AdventurePlayer) -> bool:
	if not on(player) or _failed_before_mark < 0:
		return true
	AdventurePlayer.finish_saves()
	if AdventurePlayer.saves_failed == _failed_before_mark:
		return true
	player.duel_under_way = {}
	duel_held = false
	return false


## THE DUEL'S RESULT APPLIED: the mark goes; the holder's own save after
## the result keeps it gone. Given its [param outcome] (the place's own
## word for it, after the place applied it) and [param save], the save is
## written now with the outcome in the mark, before the mark goes (handed
## to the save's worker, [method IronmanDuels.save_of]: a crash inside its
## few milliseconds leaves the save before it, taken up as that one says —
## [method decide]'s report applied once, [method IronmanDuels.settle]): a
## game that ends before the place's own save — the result's pages, the
## rest of a dungeon's board, a castle's picks, a crash — is taken up with
## the duel AS IT WENT ([method IronmanDuels.settle] finishes the place with
## that result), never as a loss (the bug pass of 2026-12-06). [param open]:
## what of the result still waits for the player (a meeting's win: the cards
## or the clue, a card to pick — [method EncounterPane.open_now]), kept in
## the mark as `open` so the load asks it again ([method
## IronmanDuels._finish]; the owner, 2026-12-06: "Ironman - yes reopen
## fix!").
static func end_duel(player: AdventurePlayer, outcome := "", save := Callable(), open := {}) -> void:
	duel_held = false
	if player == null:
		return
	if on(player) and outcome != "" and save.is_valid() and not player.duel_under_way.is_empty():
		# Applied now: what [method decide] kept for a game ending before
		# goes, never to be applied again.
		player.duel_under_way.erase("decided")
		player.duel_under_way["outcome"] = outcome
		if not open.is_empty():
			player.duel_under_way["open"] = open.duplicate(true)
		save.call()
	player.duel_under_way = {}


## THE DUEL DECIDED, ITS END OF DUEL WINDOW UP (campaign 2026-12-07,
## ironman 4; the owner: "a duel already decided keeps its result"):
## [param report] (the duel's [DuelReport], [method
## IronmanDuels.report_record]) written into the mark as `decided`, and the
## save written now through [param save] (handed to the save's worker: a
## crash inside its few milliseconds leaves the begin mark, the duel then
## settled as before this report was kept). Nothing of the result is
## applied here: the holder applies it as the window closes ([method
## end_duel] drops `decided` as it writes the `outcome`); a game that ends
## before that — a crash, a kill, a power cut — is taken up with the result
## applied then, once ([method IronmanDuels.settle]), not settled as a loss.
## Nothing without a mark (an adventure not Ironman; the final battle, whose
## "One life" is its own), over a result already applied, or twice. True
## when it was written (handed over).
static func decide(player: AdventurePlayer, report: Dictionary, save: Callable) -> bool:
	if not on(player) or report.is_empty() or not save.is_valid() or player.duel_under_way.is_empty() \
			or player.duel_under_way.has("outcome") or player.duel_under_way.has("decided"):
		return false
	player.duel_under_way["decided"] = report.duplicate(true)
	save.call()
	return true


## A RESULT CHANGED AFTER ITS DUEL — a meeting's question answered, a card
## picked: written now with [param record] (the mark: the place's kind,
## its `outcome`, and `open` while something still waits) as the mark, which
## then goes again. A game that ends before the place's own save is taken up
## with the result as it now stands — what was chosen kept, what still waits
## asked again (handed to the save's worker: a crash inside its few
## milliseconds asks the question again). Nothing for an adventure not
## Ironman.
static func keep_result(player: AdventurePlayer, record: Dictionary, save: Callable) -> void:
	if player == null or not on(player) or not save.is_valid():
		return
	player.duel_under_way = record.duplicate(true)
	save.call()
	player.duel_under_way = {}


## THE IRONMAN ADVENTURE LOST, for [param cause] (one of [constant
## HallOfFame.FALLEN_CAUSES]): the saves waiting written first (so none
## comes back after), the hero first in the fallen list and the adventure
## marked fallen, then every file of it deleted — the saves, their `.bak`,
## in every saves folder, and a copy renamed. Once: a second call finds it
## marked and deletes what is left. Nothing for an adventure not Ironman.
static func fall(player: AdventurePlayer, cause: String, hall_path := "") -> void:
	# An adventure already won does not fall (the bug campaign of 2026-12-06:
	# no card to stake while roaming after Return to Shandalar deleted the
	# won adventure's one save and named its hero among the Fallen).
	if not on(player) or player.ended == AdventurePlayer.ENDED_WON:
		return
	AdventurePlayer.finish_saves()
	HallOfFame.mark_fallen(player, cause, hall_path)
	delete_saves(player.adventure_id)


## THE NEWEST IRONMAN SAVE COUNT among a package's [param files] (`{name:
## bytes}`, [method AdventureTransfer.read_package]); 0 when none of them
## is an Ironman save.
static func newest_count(files: Dictionary) -> int:
	var newest := 0
	for name in files:
		# A `.bak` is what opens when its own save is not in the package (the
		# bug pass of 2026-12-06): then it counts.
		if String(name).ends_with(".bak") and files.has(String(name).trim_suffix(".bak")):
			continue
		var bytes: Variant = files[name]
		if not bytes is PackedByteArray:
			continue
		var data: Variant = JSON.parse_string((bytes as PackedByteArray).get_string_from_utf8())
		var hero: Variant = (data as Dictionary).get("hero") if data is Dictionary else null
		if hero is Dictionary and bool((hero as Dictionary).get("ironman", false)):
			newest = maxi(newest, int((hero as Dictionary).get("save_count", 0)))
	return newest


## WHY A PACKAGE OF ADVENTURE [param id] may not be imported — "" when it
## may: an Ironman adventure fallen here, or a copy older than the newest
## save this computer has seen of it. On another computer, whose Hall has
## never heard of it, it goes in: a keepsake moved.
static func import_refusal(id: String, files: Dictionary, hero := "", hall_path := "") -> String:
	var counted := newest_count(files)
	if counted <= 0:
		return ""
	var who := hero if hero != "" else "the hero"
	if HallOfFame.fallen_id(id, hall_path):
		return FELL % who
	if counted < HallOfFame.ironman_count(id, hall_path):
		return STALE % who
	return ""


## How many times [method delete_saves] looks again for renamed copies.
const RENAMED_LOOKS := 64


## EVERY FILE OF ADVENTURE [param id] deleted, in every saves folder,
## copies kept under another name too. The count of files deleted.
static func delete_saves(id: String, folders: Array[String] = []) -> int:
	if not AdventureTransfer.plain_id(id):
		return 0
	AdventurePlayer.finish_saves()
	if folders.is_empty():
		folders = AdventurePlayer.saves_folders()
	var gone := 0
	var paths: Array[String] = []
	for folder in folders:
		for name in AdventureTransfer.names_of(id):
			paths.append(folder.path_join(name))
	for path in paths:
		if FileAccess.file_exists(path) and DirAccess.remove_absolute(path) == OK:
			gone += 1
	# Copies kept under other names: one of a kind is found a look, so look
	# again until none is left (the bug pass of 2026-12-06: a second copy
	# was missed).
	for look in RENAMED_LOOKS:
		var found := AdventureTransfer.renamed_of(id, folders, {}).values()
		if found.is_empty():
			break
		var removed := 0
		for path in found:
			for each in [String(path), AdventurePlayer.backup_path(String(path))]:
				if FileAccess.file_exists(each) and DirAccess.remove_absolute(each) == OK:
					gone += 1
					removed += 1
		if removed == 0:
			break
	# (The list of saves drops a file that is gone as it next looks.)
	return gone
