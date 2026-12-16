extends Node
## THE SKIN PACKS — the skin as TWO ZIPS mounted into the resource tree,
## so [GameSkin] reads them as `res://skin/...` without a single file
## being unpacked. `[QoL]`. The owner, 2026-09-08: *"a `/skin/` folder
## besides decks, music, portraits etc. where original art lives. In
## here should be the zip with our assets named original_skin along
## with a text file that catalogues all art, music, movies needed"* —
## and, for the browser, *"do 1 + 2"*: a zip DROPPED on the page, and a
## zip FETCHED from beside it. Later the same day: *"the skin assets
## should be a separate zip, card art pack should be separate! … we
## should have a menu options to select asset art skin by file
## choosing."* — so the card pictures moved out into their own zip, and
## Options grew a chooser ([method pick]).
##
## THE TWO ZIPS, one per KIND:
##   * `original_skin.zip` — kind "skin": the 1997 material. Sheets,
##     panels, fonts, sounds, tunes, movies, portraits. 84 MB.
##   * `cardart.zip` — kind "cardart": one picture per card under
##     `skin/cardart/`. 193 MB, from another source (Scryfall, through
##     `tools/fetch_card_art.py`) and on another licence, which is why
##     it travels apart. A skin zip that carries a `cardart/` folder of
##     its own is still a skin, and its pictures are read too.
## The kind of a zip is what it HOLDS ([method inspect]), never its
## name: a player may call the file what they like.
##
## WHY A ZIP, AND WHY MOUNTED. The loose `skin/` folder beside the
## executable ([method GameSkin.portable_dir]) already made a build
## portable on a desktop, but a browser has no folder beside anything:
## `user://` is an IndexedDB and `Image.load_from_file` cannot open an
## URL. What a browser CAN hold is one file — dropped on the canvas,
## chosen in a file box, or downloaded — and what the engine can do with
## one zip is mount it (`ProjectSettings.load_resource_pack`), after
## which `FileAccess`, `DirAccess`, `Image.load_from_file`, `FontFile`
## and `AudioStreamWAV.load_from_file` all read `res://skin/x` straight
## out of it. Nothing is copied, nothing is decoded ahead of need, and
## the SAME mechanism serves the desktop: the two zips sit beside the
## executable where the package used to ship the loose files — the skin
## zip a download of its own, the card art built by the player's own
## scripts, since 2026-09-08 neither in the game's zip (the owner:
## *"Cardart we dont release, only scripts to build it — licence"*) —
## and a player who drops or chooses any skin zip keeps it. One
## contract, every platform.
##
## THE CONTRACT. A zip has a top-level `skin/` folder and everything
## the catalogue (`skin/SKIN.txt`, `docs/skin-catalogue.txt`) lists
## inside it — exactly what `tools/mtg_assets.py` writes from a player's
## own 1997 disc. A zip with an entry outside `skin/` is refused whole
## ([method inspect]): the mount would put its files at `res://`, where
## the game's own scripts live.
##
## WHERE THE ZIPS ARE, in the order they are mounted; on a collision the
## FIRST mount wins (`replace_files = false`), so the order is the
## precedence:
##   1. The player's SKIN ZIP: the one the `skin_zip` key names
##      ([GamePaths]), else `user://skins/original_skin.zip` — chosen,
##      dropped or fetched by the browser. Theirs, so it wins. Left
##      closed when the player set `use_skin_folder`: then the loose
##      skin folder alone dresses the game.
##   2. EVERY ZIP IN THE CARD FOLDER, `user://cardpacks/` unless the
##      `cardpacks_folder` key moved it, by name — `cardart.zip` is what
##      a chosen or fetched one is called, and a player may place more
##      (the owner, 2026-09-08: *"Card folder. Therein cardpacks as zip
##      are placed; support for future card packs"*).
##   3. `<executable>/skin/original_skin.zip`, `<executable>/skin/
##      cardart.zip` — the ones that shipped.
## A zip that arrives while the game runs is mounted with replacement,
## so a second drop supersedes the first.
##
## A TAR AT THE DOOR. The engine mounts zips alone, and a Linux hand
## reaches for tar.gz (the owner: *"Can we use also tar.gz not only
## zip? As an alternative for card packs and original skin file?"*): a
## tar, plain or gzipped, that is chosen, dropped or picked is repacked
## ONCE into a zip of the same name ([TarPack], a chunk a frame so the
## screen stays alive, the transfer line saying "Repacking…") and then
## taken exactly as the zip would have been — by content, so a refusal
## comes in the same words, naming the tar. A tar is known by its BYTES
## (a zip named `.tar.gz` is a zip); one named as a tar whose bytes are
## none is refused ([const NOT_A_TAR]), not ignored. The player's own
## tar is left where it was; one a browser read in is deleted with the
## zip made. Beside the game too: where `skin/original_skin.zip` and
## `skin/cardart.zip` are looked for, a tar under either name (with a
## tar's tail) is taken the same way at boot when no zip of its kind is
## mounted — repacked once into the player's folder of that kind
## ([method repack_beside]), from where every later start mounts it,
## the tar read no more while that zip stands. The shipped packs stay
## zips: the game itself repacks nothing it ships.
##
## THE MOMENT ONE ARRIVES. Mounting is instant, but two dozen classes
## keep textures they derived from the skin they saw at start
## ([MiniCard]'s masks and stripes, [FilterBar]'s cells, [SetBadges]…),
## and a null they cached for "no skin" would stay null. On the title
## screen nothing of that has been built, so the title is simply rebuilt
## on the new art ([method GameSkin.clear_caches] and a scene reload);
## anywhere else the game says the art is in from the next start — and
## offers the restart on the title and in Options, where nothing is left
## unsaved (`OS.set_restart_on_exit`; `location.reload()` in a browser;
## see A SAFE RESTART at [method restart_offered_on]). Honest, and one
## code path instead of twenty-five cache invalidations.
##
## THE BROWSER'S FETCH. With nothing stored, a web build asks for each
## zip it lacks beside its own `index.html` — `skin/original_skin.zip`
## first, `skin/cardart.zip` after it — the folder the Linux package
## uses, served as-is. A host that has no such file answers 404 and the
## game wears its clean skin, exactly as before; a host that has it
## downloads once into `user://` (IndexedDB keeps it across visits) and
## mounts it. Whether to host the 1997 art at all is the owner's call —
## `build_release.sh --web --skin` places both zips, `--web` alone does
## not.

## ONE SKIN (2026-10-17; the owner: *"A skin is a skin and gets
## applied after game reset. No switches."*, *"hires skin zip is hires,
## low res skin zip is low res oroginal - simple"*). Exactly one skin zip
## is worn: the player's own when there is one, else the one beside the
## game — until then both were mounted and the shipped one filled every
## file the player's lacked, which a skin with a catalogue
## ([GameSkin], THE CATALOGUE) cannot survive: the other zip's
## `catalogue.txt` and `2x/` pictures would dress a skin that has
## neither. While a skin zip is worn the loose folders are not read
## either ([member GameSkin.zip_worn]). A skin that arrives while
## another is worn is worn from the next start, the notice offering the
## restart — the engine cannot unmount, so the two would mix until then;
## on the title screen with no skin zip worn yet nothing can mix, and
## the title is simply started again on it. The 2x skin
## (`tools/upscale_skin.py`) is a skin like any other: until 2026-10-17
## its pictures were a zip of `@2x` copies, a kind of its own ("skin2x")
## mounted BESIDE the skin and worn under a switch (`skin_2x`).

## A pack was mounted after boot; the argument is its kind.
signal changed(kind: String)
## A transfer moved — the browser's download, or a chosen file being
## read in: the fraction done, or -1 when the size is unknown or
## nothing is in flight. The title screen and Options show it.
signal fetch_progressed(fraction: float)

## The two kinds of zip, in the order they are mounted and fetched.
const KINDS: Array[String] = ["skin", "cardart"]
## The zips' names, wherever they live.
const FILE_NAME := "original_skin.zip"
const ART_FILE_NAME := "cardart.zip"
## The player's own SKIN zips: dropped, chosen or fetched; the one worn
## is [method own_skin_zip]. Card packs go in the card folder instead
## ([method GamePaths.cardpacks_folder]).
const USER_DIR := "user://skins"
const USER_ZIP := USER_DIR + "/" + FILE_NAME
## Where the first two-zip build (the morning of 2026-09-08) kept both
## zips; [method _migrate] moves them out once.
const OLD_USER_DIR := "user://skin"
## Names in the skins folder that are a transfer, never a skin.
const IN_FLIGHT: Array[String] = ["fetching.zip", "arriving.zip", "repacking.zip"]
## The tail of a zip kept beside one of its name that is mounted this run:
## `original_skin.next-1.zip` (see [method _unmounted_home]).
const SUCCESSOR := ".next-"
## Every entry inside a valid zip starts with this; every entry of a
## card art zip with the second.
const PREFIX := "skin/"
const ART_PREFIX := PREFIX + "cardart/"
## The scene that is rebuilt in place when a pack arrives on it.
const TITLE_SCENE := "res://game/main.tscn"
## The other screen a restart is offered on (h5-1, [method restart_offered_on]).
const OPTIONS_SCENE := "res://game/options_screen.tscn"
## Seconds before the browser's "reload" button arms — the engine
## syncs `user://` to IndexedDB on its own schedule after a file closes,
## and a reload that outruns the sync loses the zip it just saved.
const RELOAD_GUARD := 3.0
## A megabyte per download chunk: the zip is tens of megabytes and a
## 4 KB default chunk is a thousand callbacks a second.
const CHUNK := 1 << 20
## Eight megabytes per frame when a chosen file is read in from the
## page's memory — two hundred megabytes in a second and a half, and no
## single allocation the size of the whole file.
const PICK_CHUNK := 8 << 20
## Where the browser's download is written, and where it is moved to
## while still being written — see [method _process]. A chosen file is
## read into the second name too.
const FETCHING := USER_DIR + "/fetching.zip"
const ARRIVING := USER_DIR + "/arriving.zip"
## Where a tar is written out as a zip while it is read ([TarPack]).
const REPACKING := USER_DIR + "/repacking.zip"
## Said of a file named as a tar whose bytes are none.
const NOT_A_TAR := "is not a tar the game can read"
## The page-side half of the browser's chooser: an `<input type=file>`
## opened for the player, its file read whole into `window.shandalarPick`
## as a Uint8Array, which [method _read_pick] then pulls across a slice
## at a time. The engine can neither open the browser's file box nor
## read a `File` itself; only a script on the page can, and this is it.
## Run again while a box is still waiting ([method _pick_on_page]), it
## takes the earlier input off the page first, and that input's late word,
## if it ever comes, is not heard: only the newest box answers.
const PICK_JS := """
(function () {
	var stale = window.shandalarPickInput;
	if (stale && stale.parentNode) { stale.parentNode.removeChild(stale); }
	window.shandalarPick = {state: "open"};
	var input = document.createElement("input");
	window.shandalarPickInput = input;
	input.type = "file";
	input.accept = ".zip,.tar.gz,.tgz,.tar,application/zip,application/gzip,application/x-tar";
	input.style.display = "none";
	document.body.appendChild(input);
	var done = function (result) {
		if (window.shandalarPickInput !== input) { return; }
		window.shandalarPickInput = null;
		window.shandalarPick = result;
		if (input.parentNode) { input.parentNode.removeChild(input); }
	};
	input.addEventListener("change", function () {
		var file = input.files && input.files[0];
		if (!file) { done({state: "cancelled"}); return; }
		var reader = new FileReader();
		reader.onload = function () {
			done({state: "ready", name: file.name, data: new Uint8Array(reader.result)});
		};
		reader.onerror = function () { done({state: "failed"}); };
		reader.readAsArrayBuffer(file);
	});
	input.addEventListener("cancel", function () { done({state: "cancelled"}); });
	input.click();
})();
"""

## The zips mounted this run, in precedence order (see [method mount]).
var mounted: Array[String] = []
## What [method inspect] said of each mounted zip, by path.
var _reports: Dictionary = {}
## What [method mount] said, zip by zip — the Android start report
## copies it ([AndroidCorner]).
var report_lines: Array[String] = []
## Whether a browser download is in flight, and of which kind.
var fetching := false
var fetching_kind := ""
## The kinds still to fetch, in order.
var _queue: Array[String] = []
var _request: HTTPRequest = null
## The zip's size from the host's own HEAD answer, or -1: the web client
## cannot say how big a body is (`http_client_web.cpp`, always -1).
var _expected := -1
## The browser's chooser: whether one is open or its file being read,
## the file's name and size as the page reported them, how far the read
## is, and the file it is written to.
var picking := false
var _pick_name := ""
var _pick_size := 0
var _pick_offset := 0
var _pick_file: FileAccess = null
## A tar being repacked into a zip, the name the player knows it by,
## and whether the tar itself is the game's to delete afterwards (one
## read in from a browser is; one the player chose or dropped is theirs).
var _repack: TarPack = null
var _repack_shown := ""
var _repack_source := ""
var _repack_disposable := false
## The folder beside the game a boot-time repack came from, so the next
## kind's tar there is taken when this one is done; "" otherwise.
var _beside := ""
## Every tar beside the game a repack was started from this run. Each is
## taken ONCE (bug pass of 2026-10-03): the look that follows a finished
## job found a tar that had failed — cut short, or card art under the
## skin's name, so the skin was still missing — and started it again,
## every frame for as long as the game ran.
var _beside_tried := {}
var _notice: CanvasLayer = null
var _arrived_at := 0.0
## A chosen or dropped zip being copied into the player's folder, a piece a
## frame (h5-4, [method _copy_start]): the copy, the name the player knows
## it by, its kind, and where it is kept once whole.
var _copy: Copy = null
var _copy_shown := ""
var _copy_kind := ""
var _copy_dest := ""
## How much of a copy one frame may take: a block of this many bytes at a
## time, until this many microseconds are spent — and always one block.
## Tests make them small.
var copy_block := CHUNK
var copy_frame_usec := 8000


func _ready() -> void:
	_migrate()
	# Before anything is mounted: the copies retired when the zip beside the
	# game was chosen back go (h5-3, [method settle_retired]) — before a
	# successor of one could take its name — then a zip that replaced a
	# worn one last run takes its own name (h6-8; [method settle_successors]).
	settle_retired()
	settle_successors(USER_DIR)
	settle_successors(GamePaths.cardpacks_folder())
	# Before a repack of this run can begin (campaign 2026-12-02).
	_drop_stale_repack()
	# The skin folder instead of the zip: no skin zip is opened, the
	# player's or the shipped one — [GameSkin] reads the folder.
	var folder_instead := GamePaths.use_skin_folder()
	if not folder_instead:
		_mount_if_present(own_skin_zip(), false)
	_mount_art_cardpacks()
	# ONE SKIN: the one beside the game only when the player wears none.
	if not folder_instead and not has("skin"):
		_mount_if_present(portable_zip("skin"), false)
	_mount_if_present(portable_zip("cardart"), false)
	# A tar beside the game, where a zip was looked for and none found.
	repack_beside(GameSkin.portable_dir())
	get_tree().root.files_dropped.connect(_on_files_dropped)
	if OS.has_feature("web"):
		for kind in KINDS:
			if not has(kind) and not (kind == "skin" and folder_instead):
				_queue.append(kind)
		_fetch_next()
	set_process(fetching or _repack != null)


## The first two-zip build kept `original_skin.zip` and `cardart.zip`
## together in `user://skin/`; a player who ran it finds them where this
## build looks — moved, not copied, and only where nothing newer sits.
func _migrate() -> void:
	for kind in KINDS:
		var old := OLD_USER_DIR.path_join(file_name(kind))
		var now := user_zip(kind)
		if FileAccess.file_exists(old) and not FileAccess.file_exists(now):
			DirAccess.make_dir_recursive_absolute(now.get_base_dir())
			if DirAccess.rename_absolute(old, now) == OK:
				printerr("skin pack: moved %s to %s" % [old, now])


## While a transfer is in flight: report how far it is, and for a
## download MOVE THE FILE OUT FROM UNDER THE REQUEST as soon as the
## request has opened it.
##
## Godot 4.7's `HTTPRequest` deletes its `download_file` in
## `cancel_request()` unless `download_complete` was set, and the branch
## that finishes a body of unknown length (read to EOF) never sets it
## (`scene/main/http_request.cpp`, the `STATUS_DISCONNECTED` branch of
## `STATUS_BODY`). On the web the length is ALWAYS unknown —
## `platform/web/http_client_web.cpp` returns -1 on purpose (GH-47597,
## GH-79327) — so every finished download on the web is deleted the
## moment it completes, and reported a success.
##
## The file is a name; the request writes to an inode. Renaming
## [const FETCHING] to [const ARRIVING] while it is open leaves the
## request writing to the same inode under the new name, and the
## deletion at the end finds nothing at the old one. The chunks go
## through `fwrite` a megabyte at a time, larger than the C buffer, so
## nothing is held back that the rename could lose. Native platforms
## know the length and never hit the branch; the rename is harmless
## there, and [method _on_fetched] accepts either name.
func _process(_delta: float) -> void:
	if _copy != null:
		_copy_step()
		return
	if _repack != null:
		_repack_step()
		return
	if picking:
		_read_pick()
		return
	if not fetching:
		return
	fetch_progressed.emit(fetch_progress())
	if _request != null and _request.download_file == FETCHING \
			and FileAccess.file_exists(FETCHING):
		DirAccess.rename_absolute(FETCHING, ARRIVING)


# ----------------------------------------------------------- the zips --

## The name a zip of [param kind] goes by.
static func file_name(kind: String) -> String:
	return ART_FILE_NAME if kind == "cardart" else FILE_NAME


## Where a zip of [param kind] the player chose, dropped or fetched goes
## by default: the skins folder, or the card folder.
static func user_zip(kind: String) -> String:
	if kind == "cardart":
		return GamePaths.cardpacks_folder().path_join(ART_FILE_NAME)
	return USER_ZIP


## Where a zip of [param kind] arriving under [param name] is kept: in
## the skins folder or the card folder, under its own name — a card
## folder holds many, and a skins folder may too, the `skin_zip` key
## saying which is worn. A name that is not a file name (a browser
## may report anything) falls back to the kind's own.
static func home_for(kind: String, name: String) -> String:
	var file := name.get_file()
	if file.get_extension().to_lower() != "zip" or not file.is_valid_filename():
		file = file_name(kind)
	return user_zip(kind).get_base_dir().path_join(file)


## The skin zip the player wears: the one the `skin_zip` key names, when
## it is there, else their own `skins/original_skin.zip` (which may not
## be there either — then the shipped one is what [method _ready] finds).
static func own_skin_zip() -> String:
	var named := GamePaths.skin_zip()
	if named != "" and FileAccess.file_exists(named):
		return named
	return USER_ZIP


## Every art zip in the card folder, by name — the order they are mounted.
## The exact gameplay archive is owned and validated by CardPacks instead.
static func cardpacks() -> Array[String]:
	return _zips_in(GamePaths.cardpacks_folder())


func _mount_art_cardpacks() -> void:
	for path in cardpacks():
		# Numbered gameplay archives have their own metadata prefix. Only
		# CardPacks validates/mounts them, even when they are disabled.
		if not [CardPacks.FILE_NAME, FallenEmpiresPack.FILE_NAME, IceAgePack.FILE_NAME, HomelandsPack.FILE_NAME, AlliancesPack.FILE_NAME, PortalPack.FILE_NAME, FifthEditionPack.FILE_NAME, MirageBlockPack.FILE_NAME, TempestBlockPack.FILE_NAME, UrzaBlockPack.FILE_NAME].has(path.get_file()):
			_mount_if_present(path, false)


## The instructions the game writes into the card folder, the way
## [PortraitLibrary] and [MusicLibrary] explain theirs.
const CARD_README_NAME := "README.txt"
const CARD_README := """CARD PACKS — pictures and optional gameplay

Ordinary art zips in this folder are worn by the game from its next start,
in name order; where two hold the same picture the first wins. An art zip
has skin/cardart/<card_name>.jpg (or .png) inside it —
"mishra_s_factory.jpg" for Mishra's Factory — and nothing outside skin/.
The one the game fetches or you choose in Options is called cardart.zip;
add other art zips beside it under any name.

Pack-1-DotP-complete.zip is different: it is the exact, validated gameplay
Pack 1. When it is present, the title screen shows a compact 1-tDotP button.
Click it for quick information, or use Options > Card Packs for Open Folder,
Rescan, enabled state, version and any validation failure. Enabling adds 373
named set entries (369 reprints and four digitally adapted cards), so the
title count changes from 897 cards to 1,270 set entries / 901 unique cards.
The exact ZIP is not distributed: Options > Get Card Packs... builds it (and
every other pack, and the 1997 card pictures) here in the game. From the
source repository, tools/pack_1_dotp_complete.py builds it too. Its manifest and artwork are checksummed.

Pack-2-Fallen-Empires.zip independently adds 102 unique Fallen Empires cards
(187 published printings), with badge 2-FEM. Build it with Options > Get
Card Packs... (or tools/pack_2_fallen_empires.py), then enable it in
Options > Card Packs.
Deck Builder > Extras holds its FE filter medallion, separate from the
original eight sets. Both enabled packs give 1,372 set entries / 1,003
unique cards. Pack 2's ZIP and downloaded artwork also stay local-only.

The 1997 card pictures come from Options > Get Card Packs... as well. To
build an ordinary art zip by hand: fetch_card_art.py beside the game downloads the pictures,
then mtg_assets.py --from-cardart <folder> --out cardart.zip packs them.
SKIN.txt beside the game lists every name the game looks for.

This folder can be moved: the cardpacks_folder key in settings.cfg.
"""


## The card folder, created if it is not there, with the README in it.
## Returns the path a human can be told to open, as
## [method PortraitLibrary.ensure_folder] does.
static func ensure_card_folder() -> String:
	var folder := GamePaths.cardpacks_folder()
	var global := ProjectSettings.globalize_path(folder)
	DirAccess.make_dir_recursive_absolute(global)
	var readme := folder.path_join(CARD_README_NAME)
	if not FileAccess.file_exists(readme):
		var file := FileAccess.open(readme, FileAccess.WRITE)
		if file != null:
			file.store_string(CARD_README)
			file.close()
	return global


## The zips in one folder, sorted, a transfer in flight left out.
static func _zips_in(folder: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(folder)
	if dir == null or dir.list_dir_begin() != OK:
		return out
	var file := dir.get_next()
	while file != "":
		if not dir.current_is_dir() and file.get_extension().to_lower() == "zip" \
				and not IN_FLIGHT.has(file):
			out.append(folder.path_join(file))
		file = dir.get_next()
	dir.list_dir_end()
	out.sort()
	return out


## How many files sit at the top of [param folder] — the Options rows
## count a loose skin folder that way (its sheets and sounds lie flat;
## `cardart/` and `portraits/` are folders beside them).
static func files_at(folder: String) -> int:
	var dir := DirAccess.open(folder)
	if dir == null or dir.list_dir_begin() != OK:
		return 0
	var count := 0
	var file := dir.get_next()
	while file != "":
		if not dir.current_is_dir():
			count += 1
		file = dir.get_next()
	dir.list_dir_end()
	return count


## The shipped zip's path beside the executable, or "" where there is no
## executable to be beside (the editor, a browser).
static func portable_zip(kind: String = "skin") -> String:
	var beside := GameSkin.portable_dir()
	if beside == "":
		return ""
	return beside.path_join(file_name(kind))


## A TAR BESIDE THE GAME: the first kind with no zip mounted whose tar
## sits in [param beside] under the zip's name with a tar's tail
## (`original_skin.tar.gz`, `cardart.tgz`…) is repacked into the
## player's folder of that kind — the zip a chosen tar of that name
## would leave there, worn from now on and mounted at every later
## start, so the tar is read once. The kinds go one at a time; the next
## is looked for when the first is done ([method _repack_step]). A tar
## is taken at most once a run, whatever it came to ([member
## _beside_tried]). True when a repack was started.
func repack_beside(beside: String) -> bool:
	_beside = ""
	if beside == "" or _repack != null:
		return false
	for kind in KINDS:
		if has(kind) or (kind == "skin" and GamePaths.use_skin_folder()):
			continue
		var tar := tar_beside(kind, beside)
		if tar == "" or _beside_tried.has(tar):
			continue
		_beside_tried[tar] = true
		if _repack_start(tar, tar.get_file(), false):
			_beside = beside
			return true
	return false


## The tar of [param kind] in [param beside]: the zip's name with each
## tar tail in turn, the first whose bytes are a tar's; "" when none.
static func tar_beside(kind: String, beside: String) -> String:
	if beside == "":
		return ""
	var stem := file_name(kind).get_basename()
	for tail in TarPack.TAILS:
		var path := beside.path_join(stem + tail)
		if TarPack.is_tar(path):
			return path
	return ""


## Whether [param path] is a skin zip: `{ok, kind, files, art, why}`.
## Every entry must sit under `skin/` with no `..` in it — the whole zip
## is refused otherwise, because a mount puts its entries at `res://`.
## `art` counts the entries under `skin/cardart/`; a zip that holds
## nothing else is of kind "cardart", anything else is a "skin".
static func inspect(path: String) -> Dictionary:
	# A file that is there but may not be opened is said so (robustness
	# campaign 2026-10-12): "not a zip file" sent a player to look for
	# damage in a zip whose only fault was its permissions.
	# (The engine reports a refused open as ERR_FILE_CANT_OPEN, not as a
	# permission error; a file that exists and will not open is that.)
	if FileAccess.file_exists(path) and FileAccess.open(path, FileAccess.READ) == null:
		return _refusal("the game may not read it (check its permissions)")
	var reader := ZIPReader.new()
	if reader.open(path) != OK:
		return _refusal("not a zip file")
	var files := 0
	var art := 0
	for name in reader.get_files():
		if name.ends_with("/"):
			continue
		if not name.begins_with(PREFIX) or name.contains("..") \
				or name.contains("\\"):
			reader.close()
			return _refusal("an entry outside skin/: " + name)
		files += 1
		if name.begins_with(ART_PREFIX):
			art += 1
	reader.close()
	if files == 0:
		return _refusal("no skin/ folder inside")
	return {"ok": true, "kind": "cardart" if art == files else "skin",
		"files": files, "art": art, "why": ""}


static func _refusal(why: String) -> Dictionary:
	return {"ok": false, "kind": "", "files": 0, "art": 0, "why": why}


## Mount [param path] at `res://skin`. [param replace] lets its entries
## supersede an earlier mount's; at boot it is false, so the first
## mounted (the player's own) keeps precedence. False when the zip is
## not a skin or the engine refuses it. [member mounted] is kept in
## PRECEDENCE order: a mount that replaces goes to its front, a boot
## mount to its back.
func mount(path: String, replace: bool) -> bool:
	var report := inspect(path)
	if not report["ok"]:
		report_lines.append("skin pack: %s refused — %s" % [path, report["why"]])
		push_warning(report_lines.back())
		refused[path] = String(report["why"])
		return false
	if not ProjectSettings.load_resource_pack(path, replace):
		report_lines.append("skin pack: %s could not be mounted" % path)
		push_warning(report_lines.back())
		refused[path] = "the game could not mount it"
		return false
	refused.erase(path)
	mounted.erase(path)
	if replace:
		mounted.push_front(path)
	else:
		mounted.append(path)
	_reports[path] = report
	GameSkin.pack_mounted = true
	if report["kind"] == "skin":
		GameSkin.zip_worn = true
	# stderr, like the card packs' "found" line: a released binary mounts
	# its skin zip before the Deck Lab prints, and the Lab's stdout is its
	# report (found by the 0.40.28 play copy — the line sat ahead of the JSON).
	report_lines.append("skin pack: mounted %s (%s, %d files)" % [path, report["kind"], report["files"]])
	printerr(report_lines.back())
	return true


func _mount_if_present(path: String, replace: bool) -> void:
	if not FileAccess.file_exists(path):
		return
	if not mount(path, replace) and refused_zip_is_disposable(path, OS.has_feature("web")):
		# A stored zip that is not a skin (a download that was a 404
		# page, say) is never going to be one; clear it so the browser
		# fetches again next time.
		DirAccess.remove_absolute(path)


# --- campaign 2026-10-12 f-packs: a refused zip is kept, and why is said ---

## Every zip [method mount] refused this run, by path: the reason in the
## player's words. A zip worn after all leaves the list.
var refused: Dictionary = {}


## Whether a stored zip that would not mount is the game's to delete: in
## a browser only, and only in the skins folder, where every file is one
## the game fetched or read in itself (a 404 page saved as a zip is never
## going to be a skin, and the page fetches again once it is gone). On a
## desktop, a handheld or a headset the folder is the player's — a zip
## made by hand, a copy cut short, a file with the wrong permissions — and
## it stays where it is, the reason said in Options (robustness campaign
## 2026-10-12: the game deleted the player's own zip at every start).
static func refused_zip_is_disposable(path: String, web: bool) -> bool:
	return web and path.begins_with(USER_DIR + "/")


## One line per zip refused this run that is still there and not worn —
## "Not worn: <the path the player can open> — <why>." — for Options >
## Skin. A zip since deleted or worn after all is not talked about.
func refusal_lines() -> Array[String]:
	var out: Array[String] = []
	for path: String in refused:
		if mounted.has(path) or not FileAccess.file_exists(path):
			continue
		out.append("Not worn: %s — %s." % [GamePaths.shown(path), String(refused[path])])
	return out

# --- end campaign 2026-10-12 f-packs ---


## How many files a mounted [param path] holds of [param kind] — the
## card pictures, or everything else.
func _holds(path: String, kind: String) -> int:
	var report: Dictionary = _reports.get(path, {})
	var art := int(report.get("art", 0))
	return art if kind == "cardart" else int(report.get("files", 0)) - art


## Whether something mounted dresses the game for [param kind].
func has(kind: String) -> bool:
	for path in mounted:
		if _holds(path, kind) > 0:
			return true
	return false


## The zips of the player's own — the ones the browser's "Forget my
## zips" deletes (a desktop names the folder, and the player deletes
## the zip there): every zip in the skins folder, and every zip in the card folder
## while that folder is inside the game's own home. A card folder the
## player pointed elsewhere is theirs to empty ([method GamePaths.is_own]).
static func own_zips() -> Array[String]:
	var out := _zips_in(USER_DIR)
	if GamePaths.is_own(GamePaths.cardpacks_folder()):
		out.append_array(cardpacks())
	return out


## Whether the player keeps a zip of their own, of either kind.
static func has_own() -> bool:
	return not own_zips().is_empty()


## Whose a mounted zip is: "yours" for one in the skins folder, in the
## card folder or named by the `skin_zip` key — "forgotten" when that
## file is gone but the mount remains — "shipped" beside the executable,
## "mounted" for anything else.
static func source_of(path: String) -> String:
	if path.begins_with(USER_DIR + "/") \
			or path.begins_with(GamePaths.cardpacks_folder() + "/") \
			or path == GamePaths.skin_zip():
		# A forgotten zip stays mounted until the restart; the row says
		# so rather than calling it the player's own still.
		return "yours" if FileAccess.file_exists(path) else "forgotten"
	var beside := GameSkin.portable_dir()
	if beside != "" and path.begins_with(beside):
		return "shipped"
	return "mounted"


## What dresses the game for [param kind], for the Options screen:
## `{source, name, files}` — and for the card packs `folder` (the card
## folder, as shown) and `packs`, one `{name, files, source}` per
## mounted zip that holds card pictures, in precedence order. The
## source is "yours" (the player's own zip), "shipped" (the one beside
## the executable), "mounted" (a zip from elsewhere), "forgotten" (the
## player's, deleted, worn until the restart), "folder" (loose files in
## a search folder, the way a checkout or an unzipped skin reads),
## "missing" (the skin folder is to be worn instead of the zip and is
## not there) or "none". Names are as [method GamePaths.shown] has them:
## a path a player can open.
func describe(kind: String) -> Dictionary:
	if kind == "cardart":
		return _describe_packs()
	for path in mounted:
		var count := _holds(path, kind)
		if count > 0:
			return {"source": source_of(path), "name": GamePaths.shown(path),
				"files": count}
	for dir in GameSkin.search_dirs():
		if dir == GameSkin.PACK_DIR:
			continue
		if DirAccess.dir_exists_absolute(GameSkin.locate(dir)):
			return {"source": "folder", "name": GamePaths.shown(dir),
				"files": files_at(dir)}
	if GamePaths.use_skin_folder():
		return {"source": "missing", "name": GamePaths.shown(GamePaths.skin_folder()),
			"files": 0}
	return {"source": "none", "name": "", "files": 0}


func _describe_packs() -> Dictionary:
	var about := {"source": "none", "name": "", "files": 0,
		"folder": GamePaths.shown(GamePaths.cardpacks_folder()), "packs": []}
	for path in mounted:
		var count := _holds(path, "cardart")
		if count > 0:
			about["packs"].append({"name": path.get_file(), "files": count,
				"source": source_of(path)})
	if not about["packs"].is_empty():
		var first: Dictionary = about["packs"][0]
		about["source"] = first["source"]
		about["name"] = first["name"]
		about["files"] = first["files"]
		return about
	for dir in GameSkin.search_dirs():
		if dir == GameSkin.PACK_DIR:
			continue
		var folder: String = dir.path_join("cardart")
		if DirAccess.dir_exists_absolute(GameSkin.locate(folder)):
			about["source"] = "folder"
			about["name"] = GamePaths.shown(folder)
			return about
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("res://assets/cardart")):
		about["source"] = "folder"
		about["name"] = GamePaths.shown("res://assets/cardart")
	return about


## The words for whose a zip is, by [method source_of]'s answer. A zip
## beside the executable is "beside the game", not "shipped with" it:
## since 2026-09-08 the game's zip carries no art, and what sits there
## the player put there.
const WHOSE := {"yours": "your own", "shipped": "beside the game",
	"mounted": "mounted", "forgotten": "forgotten, worn until the restart"}


## The Options screen's line for [param kind], from what [method describe]
## found — a static so the words can be tested against any report. The
## skin row names the zip worn, by its path; the card row names the card
## folder and every pack in it.
static func status_line(kind: String, about: Dictionary) -> String:
	var source := String(about["source"])
	if kind == "cardart":
		var head := "Card folder: %s — " % String(about.get("folder", ""))
		var packs: Array = about.get("packs", [])
		if packs.is_empty():
			if source == "folder":
				return head + "no card pack; a loose folder, %s" % String(about["name"])
			return head + "no card pack yet; cards show a plain art window"
		var named := PackedStringArray()
		for pack in packs:
			named.append("%s (%s, %s)" % [String(pack["name"]),
				_count(int(pack["files"]), "picture"), WHOSE[String(pack["source"])]])
		return head + "; ".join(named)
	if source == "none":
		return "Skin: none — the game draws its own"
	if source == "missing":
		return "Skin: none — %s is not there; the game draws its own" % String(about["name"])
	if source == "folder":
		return "Skin: a loose folder, %s — %s" % [String(about["name"]),
			_count(int(about["files"]), "file")]
	return "Skin: %s — %s, %s" % [String(about["name"]),
		_count(int(about["files"]), "file"), WHOSE[source]]


static func _count(n: int, unit: String) -> String:
	return "%d %s" % [n, unit if n == 1 else unit + "s"]


## Keep [param source] as the player's own zip of whatever kind it is,
## and mount it. The copy is what makes a drop survive: a browser
## deletes the dropped file the moment the signal returns, and `user://`
## is the one place it keeps.
func adopt(source: String) -> bool:
	if TarPack.is_tar(source):
		return _repack_start(source, source.get_file(), false)
	if TarPack.is_tar_name(source.get_file()):
		_complain(source.get_file(), NOT_A_TAR)
		return false
	var report := inspect(source)
	if not report["ok"]:
		_complain(source.get_file(), String(report["why"]))
		return false
	var kind := String(report["kind"])
	if kind == "skin" and is_shipped(source):
		return _wear_shipped(source)
	var dest := home_for(kind, source)
	if ProjectSettings.globalize_path(source) != ProjectSettings.globalize_path(dest):
		# Never over a zip mounted this run (h6-8).
		dest = _unmounted_home(dest)
		DirAccess.make_dir_recursive_absolute(dest.get_base_dir())
		return _copy_start(source, dest, kind)
	return _adopted(dest, kind)


## [param dest], a zip of [param kind] now in the player's folder, mounted
## and worn from now on, and the arrival told.
func _adopted(dest: String, kind: String) -> bool:
	var replaced := kind == "skin" and GameSkin.zip_worn
	if not mount(dest, true):
		return false
	_wear(kind, dest)
	_arrived(kind, replaced)
	return true


# --- 0.50.66 bug campaign, h5-4: a chosen zip copied a piece a frame ---
## A CHOSEN ZIP IS COPIED A PIECE A FRAME (the bug campaign of 0.50.66,
## h5-4), the way a tar is repacked: it used to be copied whole in the
## frame it was chosen — the 230 MB hi-res skin froze the window 464 ms on
## the desk's NVMe, and an SD card at 20-40 MB/s would have frozen it six
## to twelve seconds with nothing said. Now [member copy_block] at a time
## for at most [member copy_frame_usec] a frame, the transfer line saying
## "Copying…" ([method transfer_line]) on the title and in Options; a zip
## small enough for one frame is in at once, as before. The copy keeps its
## whole-or-nothing rule ([method copy_whole]): written to the pending
## name, checked, then renamed over the kept zip. True when it is in or
## under way — what it came to is said through the notice and [signal
## changed], as a repack's is.
func _copy_start(source: String, dest: String, kind: String) -> bool:
	var shown := source.get_file()
	if _copy != null or _repack != null:
		_complain(shown, "arrived while another pack was still being copied")
		return false
	var job := Copy.new()
	if job.open(source, Settings.pending_path(dest)) != OK:
		job.abandon()
		_complain(shown, "could not be copied into the game's folder")
		return false
	_copy = job
	_copy_shown = shown
	_copy_kind = kind
	_copy_dest = dest
	var ok := _copy_step()
	if _copy != null:
		set_process(true)
		fetch_progressed.emit(_copy.progress())
	return ok


## One frame of the copy; the last one puts the zip in its place and takes
## it as [method adopt] would have. False when that failed.
func _copy_step() -> bool:
	if _copy.step(copy_block, copy_frame_usec):
		fetch_progressed.emit(_copy.progress())
		return true
	var job := _copy
	var shown := _copy_shown
	var kind := _copy_kind
	var dest := _copy_dest
	_copy = null
	_copy_shown = ""
	_copy_kind = ""
	_copy_dest = ""
	_keep_stepping()
	fetch_progressed.emit(-1.0)
	var pending := job.to
	var placed := _put_in_place(job.close(), pending, _pending_target(pending))
	_drop_copy_source(job)
	if placed != OK:
		_complain(shown, "could not be copied into the game's folder")
		return false
	return _adopted(dest, kind)


## ONE COPY, A BLOCK AT A TIME (h5-4): [param source]'s bytes into
## [member to], each write checked; [method close] compares the length
## that reached the disk with the source's. Quiet when it fails — the
## caller says what that means to the player.
class Copy extends RefCounted:
	var to := ""
	## The file copied (campaign 2026-12-02: [method SkinPack.remove_after_copy]).
	var from := ""
	var _from: FileAccess = null
	var _into: FileAccess = null
	var _length := 0
	var _err := OK
	## Whether [member to] was opened (made, or emptied) by this copy.
	var _wrote := false

	func open(source: String, to_path: String) -> Error:
		to = to_path
		from = source
		_from = FileAccess.open(source, FileAccess.READ)
		if _from == null:
			_err = ERR_FILE_CANT_OPEN
			return _err
		_into = FileAccess.open(to_path, FileAccess.WRITE)
		if _into == null:
			_err = ERR_FILE_CANT_WRITE
			return _err
		_wrote = true
		_length = _from.get_length()
		return OK

	## Blocks of [param block] bytes until [param usec] microseconds are
	## spent (at least one block; a negative budget: to the end). True
	## while more is left to copy.
	func step(block: int, usec: int) -> bool:
		var started := Time.get_ticks_usec()
		while _err == OK and _from.get_position() < _length:
			var want := mini(block, _length - _from.get_position())
			var bytes := _from.get_buffer(want)
			if bytes.size() != want:
				_err = ERR_FILE_CANT_READ
			elif not _into.store_buffer(bytes):
				_err = ERR_FILE_CANT_WRITE
			if usec >= 0 and Time.get_ticks_usec() - started >= usec:
				break
		return _err == OK and _from.get_position() < _length

	## The fraction copied.
	func progress() -> float:
		return clampf(float(_from.get_position()) / float(_length), 0.0, 1.0) \
			if _from != null and _length > 0 else -1.0

	## Both files closed and what reached the disk checked; OK when [member
	## to] holds the whole source.
	func close() -> Error:
		if _into != null:
			_into.flush()
			if _err == OK and _into.get_error() != OK:
				_err = ERR_FILE_CANT_WRITE
			_into.close()
			_into = null
		if _from != null:
			_from.close()
			_from = null
		if _err == OK:
			var check := FileAccess.open(to, FileAccess.READ)
			if check == null or check.get_length() != _length:
				_err = ERR_FILE_CANT_WRITE
			if check != null:
				check.close()   # closed before the rename: Windows will not move an open file
		return _err

	## Both files closed and the half copy, if this copy began one, deleted.
	func abandon() -> void:
		if _into != null:
			_into.close()
			_into = null
		if _from != null:
			_from.close()
			_from = null
		if _wrote and FileAccess.file_exists(to):
			DirAccess.remove_absolute(to)


## A copy in flight as the game closes: the half copy is not left behind.
## Nor a repack's half zip (campaign 2026-12-02, shell-8): it was left in
## `user://skins/repacking.zip`, up to the size of the pack, which nothing
## lists, mounts or removes ([method _drop_stale_repack] sweeps one an
## older build left).
func _exit_tree() -> void:
	if _copy != null:
		var job := _copy
		_copy = null
		job.abandon()
		_drop_copy_source(job)
	if _repack != null:
		_repack.abandon()
		if _repack_disposable and FileAccess.file_exists(_repack_source):
			DirAccess.remove_absolute(_repack_source)
		_repack = null
# --- end 0.50.66 bug campaign, h5-4 ---


# --- campaign 2026-12-02 (packs): nothing left behind, nothing left still ---

## Whether the source of the copy under way is deleted once it is over
## ([method remove_after_copy]).
var _copy_source_disposable := false


## THE SKIN BUILDER'S SCRATCH ZIP (shell-8): its window hands the zip it
## built to [method adopt], which copies it in a piece a frame; a game
## closed meanwhile took the window first, and the scratch zip — 80 MB in
## `user://skin_builder` — stayed for good (and a file the copy holds
## open cannot be deleted on Windows). Asked by the window as it goes,
## [param source] is deleted once the copy reading it is over, however it
## ends. False when no copy is reading it.
func remove_after_copy(source: String) -> bool:
	if _copy == null or ProjectSettings.globalize_path(_copy.from) != ProjectSettings.globalize_path(source):
		return false
	_copy_source_disposable = true
	return true


func _drop_copy_source(job: Copy) -> void:
	if not _copy_source_disposable:
		return
	_copy_source_disposable = false
	if job.from != "" and FileAccess.file_exists(job.from):
		DirAccess.remove_absolute(job.from)


## A repack's half zip from a run that was closed under it (shell-8): a
## later repack only wrote over it, and none might come.
func _drop_stale_repack() -> void:
	if _repack == null and FileAccess.file_exists(REPACKING):
		DirAccess.remove_absolute(REPACKING)


## STEPPED UNTIL NOTHING IS LEFT TO STEP (shell-7). The copy, the repack,
## the browser's chooser and its download all go on from [method
## _process]; each one's end switched processing off for the others but
## itself — the page's own skin download ending in the browser stopped a
## dropped zip's copy (or a tar's repack) for good: "Copying… n%" stayed,
## [method busy] stayed true and every later drop was refused until a
## reload.
func _keep_stepping() -> void:
	set_process(picking or fetching or _copy != null or _repack != null)

# --- end campaign 2026-12-02 (packs) ---


## COPY [param source] OVER [param dest] WHOLE OR NOT AT ALL (review of
## 2026-10-21, nettools-6). The chosen zip used to go straight onto the
## kept one (`DirAccess.copy_absolute`), which truncates the old file the
## moment it opens it: a full disk or a crash part way through left half
## a zip where a working one had been, and the next start wore the plain
## look. Now the copy goes to the pending name
## [method Settings.write_atomically] writes beside a file
## ([method Settings.pending_path] — a link is followed, as there), every
## write and the length that reached the disk are checked, and only then
## is it renamed over the kept zip. Anything else leaves the kept zip as
## it was and no pending file behind. A zip is too big to hold in memory,
## so this is the copy's half of that pattern rather than a call to it.
##
## Windows will not rename over a file that is open, and a mounted zip
## stays open for the run: choosing a newer zip under the name of the one
## worn (the skin's own `original_skin.zip`) would be refused there. Only
## then, with the whole copy already on the disk, is it copied over the
## kept zip in place, as before. (Since the bug campaign c12, h6-8, a zip
## never arrives over one mounted this run — [method _unmounted_home] —
## so this is the fallback for a file some other program holds open.)
static func copy_whole(source: String, dest: String) -> Error:
	var pending := Settings.pending_path(dest)
	return _put_in_place(_copy_bytes(source, pending), pending, _pending_target(pending))


## The file a rename of [param pending] replaces: the path it was made
## for, or the file that path links to.
static func _pending_target(pending: String) -> String:
	return pending.substr(0, pending.rfind(Settings.PENDING_TAIL))


## A whole copy at [param pending] ([param err] OK) renamed over
## [param target]; the pending file gone whatever came of it.
static func _put_in_place(err: Error, pending: String, target: String) -> Error:
	if err == OK:
		err = DirAccess.rename_absolute(pending, target)
		if err != OK and OS.get_name() == "Windows":
			err = _copy_bytes(pending, target)
	if FileAccess.file_exists(pending):
		DirAccess.remove_absolute(pending)
	return err


## [param source]'s bytes into [param to], [const CHUNK] at a time, each
## write checked and the length that reached the disk compared with the
## source's ([Copy], to its end in one go). Quiet when it fails — the
## caller says what that means to the player — where
## `DirAccess.copy_absolute` prints an engine error.
static func _copy_bytes(source: String, to: String) -> Error:
	var job := Copy.new()
	var err := job.open(source, to)
	if err != OK:
		return err      # nothing was written: the files close with the job
	job.step(CHUNK, -1)
	return job.close()


## A skin zip that arrived is the one worn from now on: the `skin_zip`
## key names it — unless it is the default pick itself, when the key is
## cleared instead, so no default is written into the file and an older
## choice stops winning over it. A card pack needs no key: every zip in
## the card folder is worn. A zip worn is never retired (h5-3).
static func _wear(kind: String, dest: String) -> void:
	if kind != "skin":
		return
	_unretire(dest)
	if dest == USER_ZIP:
		Settings.clear_value(GamePaths.KEY_SKIN_ZIP)
	else:
		Settings.set_value(GamePaths.KEY_SKIN_ZIP, dest)


# --- 0.50.66 bug campaign, h5-3: the zip beside the game, chosen back ---
## THE ZIP BESIDE THE GAME, CHOSEN BACK (the bug campaign of 0.50.66, h5-3;
## the owner's ruling, "Wear the shipped one"): it was copied into the
## skins folder like any chosen zip, and the copy — "your own" in Options —
## was worn at every later start instead of the zip beside the game, which
## an update replaces: the player kept the old skin for good, and the
## copies stayed (337 MB on the desk). Now nothing is copied: the zip
## beside the game is mounted where it is, the `skin_zip` key cleared, and
## the player's own copies that would be worn over it at the next start —
## `skins/original_skin.zip` and the zip the key named, when it is in the
## skins folder, with any successor of either — are RETIRED: deleted now
## when this run does not wear them, else at the next start, before
## anything is mounted ([method settle_retired]) — the engine reads a
## mounted zip by its path for as long as it runs. A zip chosen again
## before that start is kept ([method _wear]).

## The names, in the skins folder, of the zips to delete at the next start.
const RETIRED := USER_DIR + "/retired.txt"


## Tests: the skin zip beside the game, where the editor has none.
static var shipped_for_tests := ""


## Whether [param path] is the skin zip beside the game.
static func is_shipped(path: String) -> bool:
	var shipped := shipped_for_tests if shipped_for_tests != "" else portable_zip("skin")
	return shipped != "" and ProjectSettings.globalize_path(path) == ProjectSettings.globalize_path(shipped)


func _wear_shipped(shipped: String) -> bool:
	var replaced := GameSkin.zip_worn
	var retire := _worn_over_shipped()
	if not mount(shipped, true):
		return false
	Settings.clear_value(GamePaths.KEY_SKIN_ZIP)
	for path in retire:
		if _is_mounted(path):
			_retire(path)
		else:
			DirAccess.remove_absolute(path)
	_arrived("skin", replaced)
	return true


## The player's own skin zips that the next start would wear over the zip
## beside the game: `skins/original_skin.zip`, the zip the `skin_zip` key
## names when it is in the skins folder, and the successors of either
## ([method settle_successors] would give one its name).
static func _worn_over_shipped() -> Array[String]:
	var proper: Array[String] = [ProjectSettings.globalize_path(USER_ZIP)]
	var named := GamePaths.skin_zip()
	if named != "" and ProjectSettings.globalize_path(named).get_base_dir() \
			== ProjectSettings.globalize_path(USER_DIR):
		proper.append(ProjectSettings.globalize_path(proper_name(named)))
	var out: Array[String] = []
	for path in _zips_in(USER_DIR):
		if proper.has(ProjectSettings.globalize_path(proper_name(path))):
			out.append(path)
	return out


## [param path] (in the skins folder) to be deleted at the next start.
static func _retire(path: String) -> void:
	var names := _retired()
	if not names.has(path.get_file()):
		names.append(path.get_file())
	_write_retired(names)


## [param path] and the zip it stands in for no longer to be deleted.
static func _unretire(path: String) -> void:
	if not FileAccess.file_exists(RETIRED):
		return
	var names := _retired()
	var before := names.size()
	names.erase(path.get_file())
	names.erase(proper_name(path).get_file())
	if names.size() != before:
		_write_retired(names)


static func _retired() -> Array[String]:
	var out: Array[String] = []
	for line in FileAccess.get_file_as_string(RETIRED).split("\n", false):
		var name := line.strip_edges()
		# A name, never a path: nothing outside the skins folder is touched.
		if name != "" and name.is_valid_filename() and not out.has(name):
			out.append(name)
	return out


static func _write_retired(names: Array[String]) -> void:
	if names.is_empty():
		DirAccess.remove_absolute(RETIRED)
		return
	DirAccess.make_dir_recursive_absolute(USER_DIR)
	# Whole or not at all (campaign of 2026-11-26): written in place, a
	# kill or a full disk in that moment left the list cut, and the zips
	# whose names were lost were never deleted.
	Settings.write_atomically(RETIRED, ("\n".join(names) + "\n").to_utf8_buffer())


## AT THE NEXT START, before anything is mounted: every retired zip
## deleted — unless the `skin_zip` key names it after all — and the list
## with them.
static func settle_retired() -> void:
	if not FileAccess.file_exists(RETIRED):
		return
	var named := GamePaths.skin_zip()
	var kept := ProjectSettings.globalize_path(named) if named != "" else ""
	for name in _retired():
		var path := USER_DIR.path_join(name)
		if ProjectSettings.globalize_path(path) != kept and FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(RETIRED)
# --- end 0.50.66 bug campaign, h5-3 ---


## A ZIP REPLACED WHILE IT IS WORN (the bug campaign c12, h6-8). The
## engine reads a mounted zip by its path, at the places in the file its
## directory named when it was mounted. A newer zip written under the
## same name left every entry of the old mount pointing into the new
## file: each read printed engine ERRORs and drew a blank picture, until
## the remount fixed the entries both zips hold — and those only the old
## one held stayed broken until the offered restart (a 242-file skin over
## a 575-file one, say). So a zip that arrives for [param dest] while a
## zip of that name is mounted and still there is kept beside it as the
## first free `<name>.next-<n>.zip` ([const SUCCESSOR]), the old file
## left untouched and readable until the restart, and the `skin_zip` key
## names the newcomer ([method _wear]). At the next start
## [method settle_successors] gives it its own name back. [param dest]
## itself otherwise.
func _unmounted_home(dest: String) -> String:
	if not (_is_mounted(dest) and FileAccess.file_exists(dest)):
		return dest
	var proper := proper_name(dest)
	var n := 1
	var next := "%s%s%d.zip" % [proper.get_basename(), SUCCESSOR, n]
	while _is_mounted(next):
		n += 1
		next = "%s%s%d.zip" % [proper.get_basename(), SUCCESSOR, n]
	return next


## Whether [param path] is mounted this run, however the path is spelt.
func _is_mounted(path: String) -> bool:
	var wanted := ProjectSettings.globalize_path(path)
	for each in mounted:
		if ProjectSettings.globalize_path(each) == wanted:
			return true
	return false


## The zip [param path] stands in for: `x.next-2.zip` -> `x.zip` beside
## it; any other path is its own.
static func proper_name(path: String) -> String:
	return path.get_base_dir().path_join(_successor_parts(path.get_file())[0])


## `[proper file name, n]` for a successor's file name, `[name, 0]` for
## any other.
static func _successor_parts(file: String) -> Array:
	var at := file.rfind(SUCCESSOR)
	if at <= 0 or file.get_extension().to_lower() != "zip":
		return [file, 0]
	var digits := file.substr(at + SUCCESSOR.length()).get_basename()
	if digits == "" or not digits.is_valid_int() or int(digits) < 1:
		return [file, 0]
	return [file.left(at) + ".zip", int(digits)]


## AT THE NEXT START (h6-8), before [param folder]'s zips are mounted —
## nothing holds them open then: for each zip that was replaced while it
## was worn, the newest `.next-<n>` zip is renamed over the old one (a
## rename replaces its target), the older ones go, and a `skin_zip` key
## that named the newcomer names its own name again. A rename that fails
## leaves the newcomer under its passing name, still named by the key.
static func settle_successors(folder: String) -> void:
	var newest := {}
	var older: Array[String] = []
	for path in _zips_in(folder):
		var n := int(_successor_parts(path.get_file())[1])
		if n == 0:
			continue
		var proper := proper_name(path)
		if newest.has(proper):
			var other: Array = newest[proper]
			if int(other[0]) > n:
				older.append(path)
				continue
			older.append(String(other[1]))
		newest[proper] = [n, path]
	for path in older:
		DirAccess.remove_absolute(path)
	var named := GamePaths.skin_zip()
	var named_proper := ProjectSettings.globalize_path(proper_name(named)) \
		if named != "" and int(_successor_parts(named.get_file())[1]) > 0 else ""
	for proper: String in newest:
		var path := String(newest[proper][1])
		if DirAccess.rename_absolute(path, proper) != OK:
			push_warning("skin pack: %s could not take the name %s" % [path, proper.get_file()])
			continue
		if named_proper == ProjectSettings.globalize_path(proper):
			_wear("skin", proper)


## The same for a file that is already in `user://` under a passing name
## (a download, a chosen file read in): moved, not copied. [param shown]
## is the name the player knows it by, for the notice; [param named]
## the name the file takes in its folder, when that is not the same
## (a tar's zip: `cards.tar.gz` told of, `cards.zip` kept).
func _take(landed: String, shown: String, named := "") -> bool:
	if named == "":
		# Fresh at the door: a tar goes to the repack first; a name that
		# says tar over bytes that are none is refused.
		if TarPack.is_tar(landed):
			return _repack_start(landed, shown, true)
		if TarPack.is_tar_name(shown):
			_complain(shown, NOT_A_TAR)
			DirAccess.remove_absolute(landed)
			return false
		named = shown
	var report := inspect(landed)
	if not report["ok"]:
		_complain(shown, String(report["why"]))
		DirAccess.remove_absolute(landed)
		return false
	var kind := String(report["kind"])
	# Never over a zip mounted this run (h6-8).
	var dest := _unmounted_home(home_for(kind, named))
	DirAccess.make_dir_recursive_absolute(dest.get_base_dir())
	# The kept zip is NOT deleted first (review of 2026-10-21): a rename
	# replaces the file at its target on every platform the game runs on,
	# and one that was refused after the delete left neither zip.
	var replaced := kind == "skin" and GameSkin.zip_worn
	if DirAccess.rename_absolute(landed, dest) != OK or not mount(dest, true):
		DirAccess.remove_absolute(landed)
		return false
	_wear(kind, dest)
	_arrived(kind, replaced)
	return true


## A tar arrived: start turning it into [const REPACKING], a chunk per
## frame ([method _repack_step]); the zip is then taken by [method
## _take] under the tar's name with `.zip` for its tail. True when the
## repack is under way — what it came to is said later, through the
## notice and [signal changed], as a chosen file's is.
func _repack_start(source: String, shown: String, disposable: bool) -> bool:
	if _repack != null:
		_complain(shown, "arrived while another pack was still being repacked")
		return false
	DirAccess.make_dir_recursive_absolute(USER_DIR)
	var job := TarPack.new()
	if not job.open(source, REPACKING):
		_complain(shown, job.why)
		if disposable:
			DirAccess.remove_absolute(source)
		return false
	_repack = job
	_repack_shown = shown
	_repack_source = source
	_repack_disposable = disposable
	set_process(true)
	fetch_progressed.emit(0.0)
	return true


## One frame of the repack; the last one hands the zip on.
func _repack_step() -> void:
	if _repack.step():
		fetch_progressed.emit(_repack.progress())
		return
	var job := _repack
	var shown := _repack_shown
	var source := _repack_source
	var disposable := _repack_disposable
	_repack = null
	_repack_shown = ""
	_repack_source = ""
	_repack_disposable = false
	_keep_stepping()
	fetch_progressed.emit(-1.0)
	if disposable:
		DirAccess.remove_absolute(source)
	if job.ok:
		_take(REPACKING, shown, TarPack.zip_name(shown))
	else:
		_complain(shown, job.why)
	if _beside != "":
		repack_beside(_beside)


## Options > Skin > "Forget my zips" — built in a browser only, where
## there is no folder to open (the owner: *"Do we need forget my zips
## button?"* — on a desktop the row names the folder, and deleting the
## zip there is the same): the player's own zips are deleted
## ([method own_zips]) and the `skin_zip` key cleared, so the next start
## dresses the game in what shipped. What is mounted stays mounted for
## this run (the engine has no unmount), hence the restart on offer.
func forget() -> void:
	var gone := 0
	for path in own_zips():
		if DirAccess.remove_absolute(path) == OK:
			gone += 1
	var named := Settings.has_value(GamePaths.KEY_SKIN_ZIP)
	Settings.clear_value(GamePaths.KEY_SKIN_ZIP)
	if gone == 0 and not named:
		return
	changed.emit("")
	_show_notice("Your own %s forgotten." % ("zip is" if gone == 1 else "zips are"),
		"The game wears what shipped from the next start.", true)


# --------------------------------------------------------- the arrival --

## What happens the moment a pack is mounted after boot: the title is
## rebuilt on it; any other screen is offered a restart, and so is the
## title when a skin [param replaced] the one worn (ONE SKIN above). See
## the class doc for why the two differ.
func _arrived(kind: String, replaced := false) -> void:
	GameSkin.clear_caches()
	PortraitLibrary.refresh()
	MusicLibrary.refresh()
	_forget_adventure_tables()
	_arrived_at = Time.get_ticks_msec() / 1000.0
	changed.emit(kind)
	if plan_after_arrival(_current_scene_path(), replaced) == "reload":
		get_tree().reload_current_scene.call_deferred()
	elif kind == "cardart":
		_show_notice("The card art is in.",
			"The cards wear it from the next start.", true)
	else:
		_show_notice("The skin is in.",
			"It dresses the game from the next start.", true)


## THE ADVENTURE'S OWN TABLES read from the skin forgotten, so the next
## look reads them from the pack just come (campaign of 2026-10-23: they
## kept what they had read with no skin — no wise words, hints, 1997 card
## values, shop stock, riddles, lair cards or trade catalogue — until the
## game restarted).
##
## BY PATH, AND ONLY WHAT IS LOADED (smoothness campaign 2026-12-16,
## slab-4): named by class here, these tables made every start compile the
## adventure's model — every Deck Lab, AutoDeck and lab_query process too,
## 0.65 s of each for a campaign it never plays. A table whose script was
## never loaded starts empty and has nothing to forget.
static func _forget_adventure_tables() -> void:
	for path in ADVENTURE_TABLES:
		if ResourceLoader.has_cached(path):
			(load(path) as Script).call(&"forget")


## The scripts of [method _forget_adventure_tables], in the order it forgets
## them: WiseMan, CardHints, CardValue, StarterDeck, AdventurePacks,
## CardShop, CardRiddle, CardTrade, LairEvent.
const ADVENTURE_TABLES: Array[String] = [
	"res://game/adventure/wise_man.gd", "res://game/adventure/card_hints.gd",
	"res://game/adventure/card_value.gd", "res://game/adventure/starter_deck.gd",
	"res://game/adventure/adventure_packs.gd", "res://game/adventure/card_shop.gd",
	"res://game/adventure/card_riddle.gd", "res://game/adventure/card_trade.gd",
	"res://game/adventure/lair_event.gd",
]


## "reload" when the pack arrived on the title screen, "restart"
## anywhere else, and after a skin that [param replaced] the one worn —
## kept pure so the choice can be tested without a tree.
static func plan_after_arrival(scene_path: String, replaced := false) -> String:
	return "reload" if scene_path == TITLE_SCENE and not replaced else "restart"


func _current_scene_path() -> String:
	var scene := get_tree().current_scene
	return scene.scene_file_path if scene != null else ""


# --- 0.50.66 bug campaign, h5-1 + h5-2: a safe restart ---
## A SAFE RESTART (the bug campaign of 0.50.66, h5-1 and h5-2; the owner's
## ruling, "Safe restart"). "Restart now" quit the game as it stood —
## `quit()` sends no close request — so the Deck Builder's "Do you wish to
## save?", the world's save on close and a duel in progress were all passed
## by: a deck built and not saved was lost to a card art zip dropped on the
## window. Now the restart is offered ONLY on the title and in Options
## ([method restart_offered_on]), where nothing is left unsaved; anywhere
## else the notice says the pack takes effect at the next start, with a
## plain OK. And the relaunch kept none of the launch's own options
## (`OS.get_cmdline_args` holds neither the engine's options nor what
## follows `--`): the handhelds' launchers start the game with their
## display, renderer, audio and frame-rate options, inside a wrapper that
## ends with the first process. So the relaunch repeats the launch whole
## ([method relaunch_args]) — and on a handheld, which a launcher started,
## the button says "Quit and start again" and quits, for the player to
## start it from the launcher again ([method restart_way]).

## Whether "Restart now" is offered on the screen [param scene_path]: the
## title and Options alone.
static func restart_offered_on(scene_path: String) -> bool:
	return scene_path == TITLE_SCENE or scene_path == OPTIONS_SCENE


## How the game starts again: "reload" a browser's page, "quit" on a
## handheld ([param handheld], [method Settings.handheld]: a launcher
## started it, and starts it again), "relaunch" on a desk.
static func restart_way(web: bool, handheld: String) -> String:
	if web:
		return "reload"
	return "quit" if handheld != "" else "relaunch"


## The notice's restart button, by [method restart_way].
static func restart_label(way: String) -> String:
	match way:
		"reload":
			return "Reload the page"
		"quit":
			return "Quit and start again"
	return "Restart now"


## THE LAUNCH'S OWN ARGUMENTS, every one, the program left out: on Linux
## the process's own command line (`/proc/self/cmdline`), else what the
## engine hands on — its arguments, then `--` and the game's own.
static func relaunch_args() -> PackedStringArray:
	if OS.get_name() == "Linux":
		var raw := _read_whole("/proc/self/cmdline")
		if not raw.is_empty():
			return args_after_program(raw)
	var out := OS.get_cmdline_args()
	var user := OS.get_cmdline_user_args()
	if not user.is_empty():
		out.append("--")
		out.append_array(user)
	return out


## [param raw] — a command line as the kernel keeps it, each argument
## ended by a zero byte — without its first, the program.
static func args_after_program(raw: PackedByteArray) -> PackedStringArray:
	var out := PackedStringArray()
	var start := 0
	var first := true
	while start < raw.size():
		var end := raw.find(0, start)
		if end < 0:
			end = raw.size()
		if not first:
			out.append(raw.slice(start, end).get_string_from_utf8())
		first = false
		start = end + 1
	return out


## Every byte of [param path], for a file whose length the system does not
## say (a `/proc` file reads as empty to a length-first read).
static func _read_whole(path: String) -> PackedByteArray:
	var out := PackedByteArray()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return out
	while true:
		var piece := file.get_buffer(4096)
		out.append_array(piece)
		if piece.size() < 4096:
			break
	file.close()
	return out


## Leave and come back ([method restart_way]): a browser reloads its page;
## a handheld quits; the desktop relaunches the same binary with the same
## arguments, all of them ([method relaunch_args]).
func restart() -> void:
	match restart_way(OS.has_feature("web"), Settings.handheld()):
		"reload":
			JavaScriptBridge.eval("location.reload()")
		"quit":
			get_tree().quit()
		_:
			OS.set_restart_on_exit(true, relaunch_args())
			get_tree().quit()
# --- end 0.50.66 bug campaign, h5-1 + h5-2 ---


# ------------------------------------------------------------- the drop --

func _on_files_dropped(files: PackedStringArray) -> void:
	# A screen that takes its own drops (a card zip is no skin) is open:
	# its layer says so, and nothing dropped then is adopted here.
	if is_inside_tree() and get_tree().root.has_node(^"CardForgeLayer"):
		return
	for path in files:
		if path.get_extension().to_lower() == "zip" or TarPack.is_tar_name(path) \
				or TarPack.is_tar(path):
			adopt(path)
			return


# ----------------------------------------------------------- the picker --

## Options > Skin > "Choose...": a file box for a skin or card art zip,
## which is then kept and mounted exactly as a drop is ([method adopt]):
## in the skins folder or the card folder, by what it HOLDS — [param kind]
## only titles the box.
##
## On a desktop it is the platform's own file box where the engine has
## one (`FileDialog.use_native_dialog`; on Linux through the desktop
## portal) and the engine's own box where it has not — the fallback is
## the engine's, not ours. A browser has neither: its file box is
## `<input type=file>`, which only a script on the page may open, and
## inside the click that the player's press is still part of; so the
## web path runs [const PICK_JS] on the page and the chosen file crosses
## into the engine through `JavaScriptBridge.eval`, which hands a
## Uint8Array back as a PackedByteArray — a [const PICK_CHUNK] slice per
## frame ([method _read_pick]), written to [const ARRIVING] and taken
## from there like a download.
func pick(kind: String) -> void:
	if OS.has_feature("web"):
		_pick_on_page()
		return
	var box := FileDialog.new()
	box.name = "SkinChooser"
	box.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	# After the mode: setting the mode retitles the box ("Open a File").
	box.title = "Choose the card art zip" if kind == "cardart" else "Choose a skin zip"
	box.access = FileDialog.ACCESS_FILESYSTEM
	box.filters = PackedStringArray(["*.zip, *.tar.gz, *.tgz, *.tar ; Skin and card packs",
		"*.zip ; Zip files", "*.tar.gz, *.tgz, *.tar ; Tar archives"])
	box.use_native_dialog = Controls.system_file_box()
	box.size = Vector2i(760, 520)
	box.current_dir = pick_start_dir()
	box.file_selected.connect(func(path: String) -> void:
		adopt(path)
		box.queue_free())
	box.canceled.connect(box.queue_free)
	add_child(box)
	box.popup_centered()


## THE BROWSER'S BOX, OPENED — OR OPENED AGAIN (the bug campaign c12,
## h6-5). A press while a chosen file is being read in, or while the page
## holds one the next frame takes, is not a new pick. A press while the
## box is still waiting with no file read opens it afresh: until then it
## was ignored, and a box that never answers kept the state "open" for
## good — a browser that fires no `cancel` for a box closed with nothing
## chosen (Chrome before 113, Safari before 16.4, Firefox before 91), or
## one that never opened it because it did not count the press as the
## player's (a pad's A). The Skin button was dead for the rest of the
## session, and said nothing.
func _pick_on_page() -> void:
	if fetching or (picking and _pick_file != null):
		return
	if picking and _page_pick_state() == "ready":
		return
	picking = true
	_pick_name = ""
	_pick_size = 0
	_pick_offset = 0
	_page(PICK_JS)
	set_process(true)


## Where the browser's box stands: "open", "ready", "cancelled",
## "failed", or "gone" when there is none.
func _page_pick_state() -> String:
	return String(_page("window.shandalarPick ? window.shandalarPick.state : 'gone'"))


## [param script] run on the page, and what it came to. The one door to
## the page for the chooser, so a test (no browser runs in one) can stand
## in for it.
func _page(script: String) -> Variant:
	return JavaScriptBridge.eval(script, true)


## Where the desktop's file box opens: the player's downloads folder,
## where a zip they fetched is, else their home.
static func pick_start_dir() -> String:
	var downloads := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if downloads != "" and DirAccess.dir_exists_absolute(downloads):
		return downloads
	return OS.get_environment("HOME")


## One frame of the browser's chooser: while the box is open, wait; once
## the page has the file, pull a slice across into [const ARRIVING];
## when the last slice is in, take it like a download.
func _read_pick() -> void:
	if _pick_file == null:
		var state := _page_pick_state()
		if state == "open":
			return
		if state != "ready":
			_pick_over()
			return
		_pick_name = String(_page("window.shandalarPick.name"))
		_pick_size = int(_page("window.shandalarPick.data.length"))
		DirAccess.make_dir_recursive_absolute(USER_DIR)
		_pick_file = FileAccess.open(ARRIVING, FileAccess.WRITE)
		if _pick_file == null:
			_complain(_pick_name, "could not be written into the game's folder")
			_pick_over()
			return
	var stop := mini(_pick_offset + PICK_CHUNK, _pick_size)
	if stop > _pick_offset:
		var slice: Variant = _page(
			"window.shandalarPick.data.subarray(%d, %d)" % [_pick_offset, stop])
		if not (slice is PackedByteArray) or (slice as PackedByteArray).size() != stop - _pick_offset:
			_pick_file.close()
			_pick_file = null
			DirAccess.remove_absolute(ARRIVING)
			_complain(_pick_name, "could not be read from the page")
			_pick_over()
			return
		_pick_file.store_buffer(slice)
		_pick_offset = stop
	fetch_progressed.emit(pick_progress())
	if _pick_offset >= _pick_size:
		_pick_file.close()
		_pick_file = null
		var shown := _pick_name
		_pick_over()
		_take(ARRIVING, shown)


func _pick_over() -> void:
	_page("window.shandalarPick = null")
	picking = false
	_pick_name = ""
	_pick_size = 0
	_pick_offset = 0
	_keep_stepping()
	fetch_progressed.emit(-1.0)


## The fraction of a chosen file read in, or -1 when none is.
func pick_progress() -> float:
	if not picking or _pick_size <= 0 or _pick_file == null:
		return -1.0
	return clampf(float(_pick_offset) / float(_pick_size), 0.0, 1.0)


# ------------------------------------------------------------ the fetch --

## A zip's URL beside the page: [param href] without its query or
## fragment, cut after the last `/`, plus `skin/<the zip's name>`.
static func pack_url(href: String, kind: String = "skin") -> String:
	var base := href
	for stop in ["#", "?"]:
		var at := base.find(stop)
		if at >= 0:
			base = base.left(at)
	return base.left(base.rfind("/") + 1) + PREFIX + file_name(kind)


## The fraction downloaded — or repacked, or copied — or -1 when nothing
## is in flight or the host did not say how big the file is.
func fetch_progress() -> float:
	if _copy != null:
		return _copy.progress()
	if _repack != null:
		return _repack.progress()
	if _request == null:
		return -1.0
	var total := _expected if _expected > 0 else _request.get_body_size()
	if total <= 0:
		return -1.0
	return clampf(float(_request.get_downloaded_bytes()) / float(total), 0.0, 1.0)


## The words for a download of [param kind] that is [param fraction]
## along — a percentage when the host said how big it is, and just the
## fact otherwise.
static func fetch_line(fraction: float, kind: String = "skin") -> String:
	var what := "the card art" if kind == "cardart" else "the 1997 art"
	if fraction < 0.0:
		return "Fetching %s…" % what
	return "Fetching %s… %d%%" % [what, int(round(fraction * 100.0))]


## What is on its way right now, for a label: the download's line, a
## chosen file's, or "" when nothing is.
func transfer_line(fraction: float) -> String:
	if _copy != null:
		if fraction < 0.0:
			return "Copying %s…" % _copy_shown
		return "Copying %s… %d%%" % [_copy_shown, int(round(fraction * 100.0))]
	if _repack != null:
		if fraction < 0.0:
			return "Repacking %s…" % _repack_shown
		return "Repacking %s… %d%%" % [_repack_shown, int(round(fraction * 100.0))]
	if picking:
		if _pick_file == null:
			return ""
		if fraction < 0.0:
			return "Reading %s…" % _pick_name
		return "Reading %s… %d%%" % [_pick_name, int(round(fraction * 100.0))]
	if fetching:
		return fetch_line(fraction, fetching_kind)
	return ""


## Whether a download or a read is in flight — what shows a progress line.
func busy() -> bool:
	return fetching or (picking and _pick_file != null) or _repack != null or _copy != null


## Ask the host how big the next zip is (HEAD), then fetch it. Two
## requests because the web client will not say how big a body is while
## it arrives, and a title line that only says "fetching" for a minute
## is a line the player stops believing.
func _fetch_next() -> void:
	if _queue.is_empty():
		return
	var href := String(JavaScriptBridge.eval("location.href", true))
	if href.is_empty():
		_queue.clear()
		return
	fetching_kind = _queue.pop_front()
	DirAccess.make_dir_recursive_absolute(USER_DIR)
	for stale in [FETCHING, ARRIVING]:
		if FileAccess.file_exists(stale):
			DirAccess.remove_absolute(stale)
	_expected = -1
	_request = HTTPRequest.new()
	_request.request_completed.connect(_on_measured)
	add_child(_request)
	if _request.request(pack_url(href, fetching_kind), PackedStringArray(),
			HTTPClient.METHOD_HEAD) != OK:
		_request.queue_free()
		_request = null
		_queue.clear()
		return
	fetching = true
	set_process(true)


## The `content-length` a host answered with, or -1 when it did not.
static func content_length(headers: PackedStringArray) -> int:
	for header in headers:
		if header.to_lower().begins_with("content-length:"):
			var size := header.get_slice(":", 1).strip_edges().to_int()
			return size if size > 0 else -1
	return -1


func _on_measured(result: int, code: int, headers: PackedStringArray,
		_body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		_expected = content_length(headers)
	_request.request_completed.disconnect(_on_measured)
	_request.request_completed.connect(_on_fetched)
	_request.download_file = FETCHING
	_request.download_chunk_size = CHUNK
	if _request.request(pack_url(String(JavaScriptBridge.eval(
			"location.href", true)), fetching_kind)) != OK:
		_fetch_over()


func _fetch_over() -> void:
	fetching = false
	_keep_stepping()
	_request.queue_free()
	_request = null
	fetch_progressed.emit(-1.0)


func _on_fetched(result: int, code: int, _headers: PackedStringArray,
		_body: PackedByteArray) -> void:
	var kind := fetching_kind
	_fetch_over()
	# Whichever name the download ended under (see _process).
	var landed := ARRIVING if FileAccess.file_exists(ARRIVING) else FETCHING
	if result == HTTPRequest.RESULT_SUCCESS and code == 200 \
			and FileAccess.file_exists(landed):
		var report := inspect(landed)
		if report["ok"]:
			if landed != ARRIVING:
				DirAccess.rename_absolute(landed, ARRIVING)
			_take(ARRIVING, file_name(kind))
		else:
			push_warning("skin pack: the fetched zip was refused — %s" % report["why"])
	else:
		push_warning("skin pack: fetch of %s failed (result %d, HTTP %d)"
			% [file_name(kind), result, code])
	# A 404 page, a cut connection, a file that is not a skin: whatever
	# was written is not a skin and must not be mounted next visit.
	for leftover in [FETCHING, ARRIVING]:
		if FileAccess.file_exists(leftover):
			DirAccess.remove_absolute(leftover)
	fetching_kind = ""
	# The next zip the page lacks, if any.
	_fetch_next()


# ----------------------------------------------------------- the notice --

## A bad zip, in the player's own words: what they dropped or chose, and
## why it was refused.
func _complain(shown: String, why: String) -> void:
	push_warning("skin pack: %s refused — %s" % [shown, why])
	_show_notice("%s is not a skin." % shown,
		why[0].to_upper() + why.substr(1)
		+ ". A skin zip (or tar.gz) has a skin/ folder inside it.", false)


## The overlay over whatever screen is up: a stone panel with a line or
## two and, with [param offer_restart] on the title or in Options (h5-1,
## [method restart_offered_on]), a button that restarts (armed after
## [constant RELOAD_GUARD] in a browser) beside one that does not; a plain
## OK elsewhere — the detail already says "from the next start".
func _show_notice(headline: String, detail: String, offer_restart: bool) -> void:
	_hide_notice()
	offer_restart = offer_restart and restart_offered_on(_current_scene_path())
	var layer := CanvasLayer.new()
	layer.layer = 128
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	var head := UiChrome.body_label(headline, 18)
	column.add_child(head)
	column.add_child(UiChrome.body_label(detail, 14))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_END
	if offer_restart:
		var go := UiChrome.menu_button(
			restart_label(restart_way(OS.has_feature("web"), Settings.handheld())),
			Vector2(170, 34), 16)
		go.name = "Restart"
		go.pressed.connect(restart)
		if OS.has_feature("web"):
			go.disabled = true
			get_tree().create_timer(RELOAD_GUARD).timeout.connect(
				func() -> void:
					if is_instance_valid(go):
						go.disabled = false)
		row.add_child(go)
	var later := UiChrome.menu_button("Later" if offer_restart else "OK",
		Vector2(110, 34), 16)
	later.name = "Later"
	later.pressed.connect(_hide_notice)
	row.add_child(later)
	column.add_child(row)
	var panel := UiChrome.panel_around(column, 14.0)
	panel.name = "Panel"
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.position.y -= 24
	layer.add_child(panel)
	add_child(layer)
	_notice = layer


func _hide_notice() -> void:
	if _notice != null:
		_notice.queue_free()
		_notice = null


## The notice on screen, or null — for the tests.
func notice() -> CanvasLayer:
	return _notice
