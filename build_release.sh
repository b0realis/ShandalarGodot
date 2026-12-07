#!/usr/bin/env bash
# Release build — exports the "Linux 64" preset (export_presets.cfg) with
# the project-pinned Godot, then smoke-boots what it produced; or, with
# `--web`, the "Web" preset, which a browser boots instead.
#
#   ./build_release.sh              # -> ../shandalar-build/linux64/
#   ./build_release.sh --macos      # native Shandalar.app -> ../shandalar-build/macos/
#   ./build_release.sh --quest      # the "Android Quest" preset: one signed
#                                   #    arm64 APK for a Meta Quest headset
#                                   #    -> ../shandalar-build/quest/Shandalar.apk
#                                   #    (the release key comes from
#                                   #    ../shandalar-build/keys/release.env,
#                                   #    never from the repo; see
#                                   #    docs/handhelds.md)
#   ./build_release.sh --out DIR    # somewhere else
#   ./build_release.sh --skin       # also (re)link the original graphics
#                                   #    into user://original_skin, so the
#                                   #    exported build looks like the dev
#                                   #    one (see below)
#   ./build_release.sh --package    # + the zip a player unpacks and runs
#                                   #    (the game, the catalogue, icon.png,
#                                   #    shortcut.sh, the tools — NO art),
#                                   #    the same again with the skin zip
#                                   #    in its skin/ ("-with-skin"), the
#                                   #    skin zip beside them as its own
#                                   #    download, the card art zip in
#                                   #    ../shandalar-build/local/ (never
#                                   #    released), and the unzipped folder
#                                   #    left with both packs in its skin/
#                                   #    as the owner's play copy
#   ./build_release.sh --web        # the "Web" preset instead ->
#                                   #    ../shandalar-build/web/index.html
#                                   #    and its .wasm/.pck/.js beside it;
#                                   #    serve the folder over http (a
#                                   #    file:// page cannot fetch the
#                                   #    .wasm). No threads, so any static
#                                   #    host will do — see the preset's
#                                   #    note in export_presets.cfg.example
#   ./build_release.sh --web --skin # + skin/original_skin.zip beside the
#                                   #    page, which the game fetches once
#   ./build_release.sh --web-threaded
#                                   # the "Web Threaded" preset -> web-threaded/
#                                   # HTTPS + COOP/COEP headers required;
#                                   # local test: tools/serve_web.py --directory DIR
#   ./build_release.sh --web --skin --cardart
#                                   # + skin/cardart.zip beside it too, for
#                                   #    PLAYING THE PAGE LOCALLY — the card
#                                   #    art is never hosted (see below)
#   ./build_release.sh --web --package
#                                   # + the web folder as a zip to unpack
#                                   #    on any static server (the page,
#                                   #    the catalogue, the tools, a
#                                   #    README — NO art) and the same
#                                   #    with the skin zip in ("-with-skin")
#   LINUX_TEMPLATE=release ./build_release.sh …
#                                   # the Linux export on the optimized
#                                   #    template again — with Godot
#                                   #    #87626's error lines in the
#                                   #    terminal (see the export below);
#                                   #    the default is `debug`
#   ./build_release.sh -h           # this block
#   ./build_release.sh -V           # the one version string, from
#                                   #    project.godot — the same one the
#                                   #    zips name themselves with
#
# WHAT SHIPS, AND WHAT DOES NOT. The .pck carries game/, engine/, cards/
# (scripts + cards/data/) and every deck under decks/ — about 5 MB. It
# carries NO art: `game/skin.gd` loads the original 1997 graphics and the
# card art with Image.load_from_file from `user://original_skin` (or
# `res://assets/original` in a dev checkout), never through Godot's import
# pipeline, and this project never redistributes the player's copy of the
# original game. An exported build with no skin runs fine and draws the
# clean built-in one. `--skin` symlinks this checkout's assets/ into
# user://original_skin for local testing; `tools/import_original.py
# --dest "$HOME/.local/share/godot/app_userdata/Shandalar/original_skin"`
# is how a player fills it from their own 1997 CD.
#
# THE SKIN PACKS (2026-09-08). The art travels as TWO ZIPS the game
# mounts in place at boot (`game/skin_pack.gd`): `skin/original_skin.zip`
# (the 1997 material, 84 MB) and `skin/cardart.zip` (one picture per
# card, 193 MB, from Scryfall and so on another licence) — beside the
# executable, beside `index.html` for the web build, or chosen in
# Options > Skin / dropped on the running game's window on either (a
# skin zip lands in `user://skins/`, a card pack in `user://cardpacks/`
# where every zip is worn — the places and their settings.cfg keys are
# `game/paths.gd`). With them goes `skin/SKIN.txt`, the catalogue of
# everything the zips hold (docs/skin-catalogue.txt), so a player can
# draw a skin of their own, and `skin/SKIN.csv`, the same catalogue as a
# table of every file in the skin zip (docs/skin-catalogue.csv).
#
# WHAT IS RELEASED, AND WHAT IS NOT (the owner, 2026-09-08: "separately
# … Cardart we dont release, only scripts to build it — licence"). The
# package zip carries the game and NO art: it is a 33 MB download (the
# engine deflates well), and the two packs are not folded into it — a
# zip inside a zip does not. The skin zip is its own
# download beside the package (`pkg/original_skin.zip`), dropped into
# the game's `skin/` folder or chosen in Options; and for the player
# who wants one download, the package is written a second time with
# the skin zip already in its `skin/` (`-with-skin.zip`, 117 MB — the
# owner: "a file bundle with release + skin so only cards are needed
# to play"). The web build is zipped the same two ways
# (`-web.zip`, `-web-with-skin.zip`). The card art zip is
# NEVER released: `--package` writes it to `../shandalar-build/local/`
# for the owner's own play, and `tools/fetch_card_art.py` +
# `tools/mtg_assets.py --from-cardart` are how a player builds their
# own. Whether even the skin zip is hosted is the owner's call: `--web
# --skin` places it beside the page, plain `--web` removes it, and
# `--cardart` (with `--web --skin`) adds the card art beside the page
# for a LOCAL serve only — a web folder with `skin/cardart.zip` in it
# is not one to upload.
#
# THE ICON (2026-09-08). The package carries `icon.png` and a
# `shortcut.sh` that writes a desktop entry pointing at the binary and
# the icon — for the player who wants the game in their menu, and only
# then; nothing is installed by unpacking.
#
# Uses the project-pinned Godot (../tools/godot), falling back to PATH.
set -euo pipefail
cd "$(dirname "$0")"

# THE FAMILY BANNER (tools/banner.sh). IT CHANGES NOTHING THIS SCRIPT
# WRITES: it goes to stderr and only when stderr is a terminal, while
# every line a build is judged by — "exporting …", "ok: …", "package: …",
# "release files: …", and every BUILD FAILED — is exactly where it was.
# A redirected or logged build (`./build_release.sh > build.log 2>&1`) is
# byte for byte the build it was before 2026-09-11.
. tools/banner.sh
BANNER_ROW_0='┬─┐┌─┐┬  ┌─┐┌─┐┌─┐┌─┐'
BANNER_ROW_1='├┬┘├┤ │  ├┤ ├─┤└─┐├┤ '
BANNER_ROW_2='┴└─└─┘┴─┘└─┘┴ ┴└─┘└─┘'
BANNER_CAP_0='Shandalar 1997 · the build'
BANNER_CAP_1='export, smoke-boot, package'
# THE MINI-HELP, for a bare `./build_release.sh` and no other. TAKEN
# HERE, ABOVE THE PARSE LOOP, because that loop shifts the arguments
# away: by the time the banner is drawn there is no $# left to ask. The
# three lines are the top of this file's own invocation block, and they
# change nothing the build writes — like the banner, they are stderr on a
# terminal and nothing anywhere else.
shandalar_banner_hint "$#" \
	'./build_release.sh            # export Linux 64, then smoke-boot it' \
	'./build_release.sh --package  # + the zips a player unpacks and runs' \
	'./build_release.sh -h         # --web, --skin, --cardart, --out'

# THE USAGE BLOCK IS THE TOP OF THIS FILE, read down to the first prose
# heading instead of to a fixed line number. What this replaced was
# `sed -n '2,50p'`, and the header had long since grown past line 50: by
# 2026-09-11 `--help` stopped mid-sentence, in the middle of "WHAT SHIPS,
# AND WHAT DOES NOT" (found by running it). Every prose section under the
# invocations opens with an ALL-CAPS heading, so that is the delimiter —
# the help now grows and shrinks with the block it quotes.
usage() {
	awk 'NR < 2 { next }
	     !/^#/ { exit }
	     /^# [A-Z][A-Z]/ { exit }
	     { sub(/^# ?/, ""); print }' "${0##*/}"  # the cd above made a relative $0 point nowhere
	shandalar_banner_help
}

OUT="../shandalar-build/linux64"
PRESET="Linux 64"
LINK_SKIN=0
PACKAGE=0
WEB=0
WEB_THREADED=0
WEB_PLATFORM=web
MACOS=0
QUEST=0
CARDART=0
while [ $# -gt 0 ]; do
	case "$1" in
		--out | --preset)
			[ $# -ge 2 ] || { echo "build_release: $1 needs a value" >&2; exit 3; }
			if [ "$1" = --out ]; then OUT="$2"; else PRESET="$2"; fi
			shift 2 ;;
		--skin) LINK_SKIN=1; shift ;;
		--package) PACKAGE=1; shift ;;
		--cardart) CARDART=1; shift ;;
		--web|--web-threaded)
			[ "$WEB" = 0 ] || { echo "build_release: choose only one Web variant" >&2; exit 3; }
			WEB=1; PRESET="Web"
			if [ "$1" = --web-threaded ]; then
				WEB_THREADED=1; WEB_PLATFORM=web-threaded; PRESET="Web Threaded"
			fi
			[ "$OUT" = "../shandalar-build/linux64" ] && OUT="../shandalar-build/$WEB_PLATFORM"
			shift ;;
		--macos) MACOS=1; PRESET="macOS"; [ "$OUT" = "../shandalar-build/linux64" ] && OUT="../shandalar-build/macos"; shift ;;
		--quest) QUEST=1; PRESET="Android Quest"; [ "$OUT" = "../shandalar-build/linux64" ] && OUT="../shandalar-build/quest"; shift ;;
		-h|--help) usage; exit 0 ;;
		-V|--version) shandalar_version_line "build_release.sh" .; exit 0 ;;
		*) echo "build_release: unknown argument '$1'" >&2; exit 3 ;;
	esac
done
if [ "$WEB_THREADED" = 1 ] && [ "$PRESET" != "Web Threaded" ]; then
	echo "build_release: use --web OR --web-threaded, not both or a different preset" >&2
	exit 3
fi
if [ "$MACOS" = 1 ] && { [ "$WEB" = 1 ] || [ "$PACKAGE" = 1 ] || [ "$LINK_SKIN" = 1 ]; }; then
	echo "build_release: --macos builds the local app; --web, --package and --skin are separate workflows. Import local art through Options > Skin." >&2
	exit 3
fi
if [ "$QUEST" = 1 ] && { [ "$WEB" = 1 ] || [ "$MACOS" = 1 ] || [ "$PACKAGE" = 1 ] || [ "$LINK_SKIN" = 1 ]; }; then
	echo "build_release: --quest exports the APK alone; package it with tools/package_release.py --platform meta-quest" >&2
	exit 3
fi
if [ "$CARDART" = 1 ] && { [ "$WEB" != 1 ] || [ "$LINK_SKIN" != 1 ]; }; then
	echo "build_release: --cardart goes with --web --skin (the Linux play copy gets the card art on its own)" >&2
	exit 3
fi
shandalar_banner .

. tools/runtime.sh
shandalar_find_godot
shandalar_find_timeout

mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
BIN="$OUT/Shandalar.x86_64"
[ "$WEB" = 1 ] && BIN="$OUT/index.html"
[ "$MACOS" = 1 ] && BIN="$OUT/Shandalar.app"
[ "$QUEST" = 1 ] && BIN="$OUT/Shandalar.apk"
VERSION="$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)"
LOG="${TMPDIR:-/tmp}/shandalar-export.log"

# THE SKIN ZIPS, `original_skin.zip` and `cardart.zip`: this checkout's
# assets/original (the imported 1997 skin, whatever the owner has) with
# its portraits, as real files under one `skin/` folder; and the card
# art apart from it, as `skin/cardart/` — the owner, 2026-09-08: "the
# skin assets should be a separate zip, card art pack should be
# separate!" Both written by the same tools/mtg_assets.py a player uses
# on their own disc, so a player's zips and the shipped ones are the
# same shape. Symlinks are DEREFERENCED (`cp -RL`) on the way: the dev
# skin can be a tree of links into this checkout, and a zip of links is
# a zip of nothing. Each is written ONCE per build, to its own place —
# the skin zip beside the package as a download of its own, the card
# art zip under ../shandalar-build/local/ where nothing is uploaded
# from — and copied to where a build wants it.
# THE STAGE IS ON DISK, AND A SHORT COPY FAILS THE BUILD (2026-09-08).
# The packs were staged under $TMPDIR — a tmpfs here — with the copy's
# errors dropped (`2>/dev/null || true`); the evening /tmp was nearly
# full, `cp` stopped at "No space left on device" unheard, and the
# card art zip shipped 897 pictures of 0 bytes (91 MB where 184 MB was
# due). Now the stage is a folder beside the build output, on the same
# disk as everything else, the copy's error is the build's, and a
# 0-byte file in the stage is one too — a picture is never empty.
stage_copy() {  # stage_copy SRC_DIR STAGE_DIR — copy SRC_DIR/. into STAGE_DIR, whole or not at all
	local src="$1" stage="$2" short
	if ! cp -RLp "$src/." "$stage/" 2> "$stage.cp.log"; then
		echo "BUILD FAILED: could not stage $src (disk full?):" >&2
		tail -5 "$stage.cp.log" >&2
		rm -rf "$stage" "$stage.cp.log"; exit 1
	fi
	rm -f "$stage.cp.log"
	find "$stage" -name '.gdignore' -delete
	# sed, not head: head stops reading after three lines, and with more
	# than a pipe's worth of names find dies of SIGPIPE — under pipefail
	# that was exit 141 and no BUILD FAILED line (2026-10-13).
	short="$(find "$stage" -type f -size 0 | sed -n '1,3p')"
	if [ -n "$short" ]; then
		echo "BUILD FAILED: empty files in the staged copy of $src (disk full?):" >&2
		echo "$short" >&2
		rm -rf "$stage"; exit 1
	fi
}

skin_zip() {  # skin_zip DEST_FILE — the 1997 material, or nothing without assets/original
	local out="$1" stage log
	log="$WORK_DIR/shandalar-skin-zip.log"
	rm -f "$out"
	[ -d assets/original ] || return 0
	# NEVER A MANALINK SKIN IN A RELEASE (the owner, 2026-10-17: "we will
	# never generate or include manalink only skin in releases"). A folder
	# `import_original.py --manalink` wrote into carries the label
	# (tools/import_manalink.py, THE LABEL); package_release refuses it
	# again inside the zip.
	if [ -e assets/original/from_manalink.txt ]; then
		echo "BUILD FAILED: assets/original holds files from a Manalink install" >&2
		echo "(assets/original/from_manalink.txt). A release ships the 1997 skin only:" >&2
		echo "import into an empty folder from the 1997 game alone, without --manalink." >&2
		exit 1
	fi
	mkdir -p "$(dirname "$out")" "$WORK_DIR"
	stage="$(mktemp -d "$WORK_DIR/shandalar-skin.XXXXXX")"
	stage_copy assets/original "$stage"
	# .import sidecars and the checkout's .gdignore are the editor's, not
	# the skin's; any pictures in the dev skin folder belong to the
	# second zip.
	find "$stage" -name '*.import' -delete
	rm -rf "$stage/cardart"
	python3 tools/mtg_assets.py --from-skin "$stage" --out "$out" > "$log" 2>&1 \
		|| { echo "BUILD FAILED: the skin zip was not written" >&2; cat "$log" >&2; rm -rf "$stage"; exit 1; }
	rm -rf "$stage"
	echo "skin zip: $out ($(du -h "$out" | cut -f1))"
}

cardart_zip() {  # cardart_zip DEST_FILE — the card pictures, or nothing without assets/cardart
	local out="$1" stage log
	log="$WORK_DIR/shandalar-cardart-zip.log"
	rm -f "$out"
	[ -d assets/cardart ] || return 0
	mkdir -p "$(dirname "$out")" "$WORK_DIR"
	stage="$(mktemp -d "$WORK_DIR/shandalar-cardart.XXXXXX")"
	stage_copy assets/cardart "$stage"
	find "$stage" -name '*.import' -delete
	python3 tools/mtg_assets.py --from-cardart "$stage" --out "$out" > "$log" 2>&1 \
		|| { echo "BUILD FAILED: the card art zip was not written" >&2; cat "$log" >&2; rm -rf "$stage"; exit 1; }
	rm -rf "$stage"
	echo "card art zip: $out ($(du -h "$out" | cut -f1)) — NOT a release file"
}

# Where the packs are built: the skin zip with the package, the card art
# zip apart from everything that is uploaded, and the staging folder
# beside them on disk (stage_copy above; each stage removed once zipped).
PKG_DIR="$(cd "$(dirname "$OUT")" && pwd)/pkg"
LOCAL_DIR="$(cd "$(dirname "$OUT")" && pwd)/local"
WORK_DIR="$(cd "$(dirname "$OUT")" && pwd)/tmp"

# NOTHING OF THIS MACHINE IN A PACKAGE. A staged folder is searched for
# the builder's home path before it is zipped — a text file written
# from a checkout path once carried one into a package — and the build
# fails rather than ship it.
# THE .pck IS SEARCHED TOO, AND A LINK IS REFUSED (2026-10-03). The
# presets pack every `*.txt`/`*.deck` they are not told to skip, so a
# Deck Lab report under DeckLab/results/ rode inside the .pck with its
# "next:" line naming a deck under the home folder — and the .pck was
# the one file this grep left out (`-a`: it is binary, its packed text
# files are stored as they are). A symlink in a stage is refused: `zip
# -r` follows one and packs what it points at, which `grep -r` never
# reads. An unreadable file is refused rather than skipped (grep's
# exit 2), and a home of "/" or "" — which every file "names" — is not
# a home to search for.
guard_stage() {  # guard_stage STAGE_DIR
	local hit pack_zip link status
	pack_zip="$(find "$1" -type f -name 'Pack-[0-9]*.zip' -print -quit)"
	if [ -n "$pack_zip" ]; then
		echo "BUILD FAILED: numbered card-pack ZIPs are local artifacts, not release files:" >&2
		echo "$pack_zip" >&2
		exit 1
	fi
	link="$(find "$1" -type l | sed -n '1,5p')"  # sed, not head: see stage_copy
	if [ -n "$link" ]; then
		echo "BUILD FAILED: a symlink in the package (zip would pack whatever it points at):" >&2
		echo "$link" >&2
		exit 1
	fi
	[ -n "${HOME:-}" ] && [ "$HOME" != / ] || return 0
	# ONE GUARD (2026-10-03, the review of 0.50.9): the stage is read by
	# package_release's own guard, the one the packager and the Quest APK
	# go through — every spelling of the home (UTF-8 and both UTF-16s,
	# forward, back and JSON-escaped slashes, /home/<login> and
	# /Users/<login>), a longer user name not mistaken for it, and the
	# deflated members of every zip in the stage read one by one. It used
	# to grep for the literal $HOME bytes and skip every zip.
	status=0
	hit="$(python3 tools/package_release.py --guard "$1" 2>&1)" || status=$?
	if [ "$status" -eq 2 ]; then
		echo "BUILD FAILED: could not search every file in the package for the home folder:" >&2
		echo "$hit" >&2
		exit 1
	fi
	if [ "$status" -ne 0 ]; then
		echo "BUILD FAILED: a file in the package names this machine's home folder:" >&2
		echo "$hit" >&2
		exit 1
	fi
}

# THE TWO ZIPS OF A STAGE: the folder as it is (no art), then again
# with the skin zip in its skin/ — one download for the player who
# wants the 1997 look without assembling it. The stage is left with
# the skin zip in; the caller adds the card art for the play copy.
zip_stage() {  # zip_stage STAGE_DIR NAME — writes PKG_DIR/NAME.zip and NAME-with-skin.zip
	local stage="$1" name="$2" zip
	guard_stage "$stage"
	zip="$PKG_DIR/$name.zip"
	rm -f "$zip" "$PKG_DIR/$name-with-skin.zip"
	(cd "$PKG_DIR" && zip -qr "$zip" "$(basename "$stage")")
	echo "package: $zip ($(du -h "$zip" | cut -f1)) — the game, no art"
	skin_zip "$PKG_DIR/original_skin.zip"
	if [ -f "$PKG_DIR/original_skin.zip" ]; then
		cp -p "$PKG_DIR/original_skin.zip" "$stage/skin/"
		guard_stage "$stage"  # again, with the skin zip in it (2026-10-13)
		zip="$PKG_DIR/$name-with-skin.zip"
		(cd "$PKG_DIR" && zip -qr "$zip" "$(basename "$stage")")
		echo "package: $zip ($(du -h "$zip" | cut -f1)) — the game with the skin zip in skin/"
	fi
}

# Warm the import cache quietly (a cold checkout has no .godot/).
"$SHANDALAR_TIMEOUT" -k 5 900 "$GODOT" --headless --import . >/dev/null 2>&1 </dev/null || true

# THE DESKTOP BUILD USES THE DEBUG TEMPLATE (2026-09-08), ON PURPOSE.
# Godot's optimized (release) templates carry a bug in embedded popups
# — godotengine/godot #87626 (open since 4.2; the fix in PR #95100 is
# unmerged as of 4.7.2): `Popup::_initialize_visible_parents` connects
# two signals on the parent window, and in the release template the
# disconnect on close no longer matches them, so EVERY tooltip, menu
# and dropdown prints two "Attempt to disconnect a nonexistent
# connection … Signal: 'focus_entered' / 'tree_exited', callable: ''"
# lines on close, two "already connected" on reopen, and at quit the
# whole pile again as the root's tree_exited fires the stale ones —
# the owner's terminal after a game of 0.19.0 (2026-09-08). Nothing
# in the game misbehaves; the connections are no-ops. Reproduced with
# a two-widget project (an OptionButton and a tooltip) exported with
# the 4.7.stable templates: release 14 + 6 lines, debug 0. The debug
# template is the same engine with DEBUG_ENABLED — the build the gate
# tests (the editor binary is one), the same look and the same
# behaviour, 0.2 MB larger, and the headless Deck Lab ~13% slower
# (600 games: 6.4 s -> 7.3 s here). The other cure, native popups
# (`display/window/subwindows/embed_subwindows=false`, 0 lines with
# the release template), makes every tooltip an OS window — a look to
# check on each desktop, not a change to make blind. The web build
# keeps the release template: it never leaves embedding and never
# prints the lines. Needs `custom_template/debug` set in the preset
# (export_presets.cfg.example has both paths).
#
# WHY THE DEBUG TEMPLATE IS QUIET is not pinned, here or upstream — the
# issue's thread reproduces the same split (editor, debug export and
# web clean; release export and every desktop loud) without naming a
# cause, and this repository has not read the optimized binary's
# behaviour, only observed it. What differs between the two templates
# on this path is DEBUG_ENABLED: a `callable_mp` callable is built with
# its method's text only under it (hence the empty `callable: ''` in
# the release lines), and the two callables are matched by a byte
# comparison of {instance, object id, method pointer}. Which of those
# the optimized build gets wrong, and how, is upstream's to find; the
# game just chooses the template that matches.
#
# THE REVERT (2026-09-08). The owner tests 0.20.0-dev on the debug
# template; should a later Godot fix the bug — or the 13% matter more
# than the lines — `LINUX_TEMPLATE=release ./build_release.sh …`
# exports the optimized binary again with nothing else changed (the
# preset keeps both template paths), and the default below is one
# word to edit. Native popups are ruled out (2026-09-08): the owner
# likes the game's windows as they are.
LINUX_TEMPLATE="${LINUX_TEMPLATE:-debug}"
case "$LINUX_TEMPLATE" in
	debug|release) ;;
	*) echo "LINUX_TEMPLATE must be 'debug' or 'release', not '$LINUX_TEMPLATE'" >&2; exit 2 ;;
esac
MODE="--export-$LINUX_TEMPLATE"
[ "$WEB" = 1 ] && MODE=--export-release
[ "$MACOS" = 1 ] && MODE=--export-debug
# THE QUEST APK IS SIGNED WITH A KEY THAT IS NOT IN THE REPO. The preset
# leaves keystore/release empty and Godot reads the three
# GODOT_ANDROID_KEYSTORE_RELEASE_* variables instead; they live in an
# env file beside the build tree (chmod 600). apksigner wants a JDK: the
# editor setting that names one becomes JAVA_HOME when nothing set it.
if [ "$QUEST" = 1 ]; then
	MODE=--export-release
	QUEST_KEY_ENV="${QUEST_KEY_ENV:-../shandalar-build/keys/release.env}"
	if [ -z "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-}" ]; then
		[ -r "$QUEST_KEY_ENV" ] || { echo "build_release: no release key — put GODOT_ANDROID_KEYSTORE_RELEASE_PATH/_USER/_PASSWORD in $QUEST_KEY_ENV (see docs/handhelds.md)" >&2; exit 3; }
		set -a; . "$QUEST_KEY_ENV"; set +a
	fi
	if [ -z "${JAVA_HOME:-}" ]; then
		# `|| …=""`: with no editor settings file sed exits 2, and under
		# pipefail that ended the build without a word (2026-10-13).
		JAVA_FROM_EDITOR="$(sed -n 's/^export\/android\/java_sdk_path = "\(.*\)"$/\1/p' "$HOME/.config/godot/editor_settings-4.7.tres" 2>/dev/null | head -1)" || JAVA_FROM_EDITOR=""
		[ -n "$JAVA_FROM_EDITOR" ] && export JAVA_HOME="$JAVA_FROM_EDITOR"
	fi
fi
echo "exporting '$PRESET' ($MODE) -> $BIN"
if ! "$SHANDALAR_TIMEOUT" -k 5 1200 "$GODOT" --headless --path . \
		"$MODE" "$PRESET" "$BIN" > "$LOG" 2>&1 </dev/null; then
	echo "BUILD FAILED: the export did not finish (log: $LOG)" >&2
	tail -20 "$LOG" >&2
	exit 1
fi
if grep -qiE '^(ERROR|SCRIPT ERROR)|Cannot export project|export template' "$LOG"; then
	echo "BUILD FAILED: the export reported errors (log: $LOG)" >&2
	grep -inE '^(ERROR|SCRIPT ERROR)|Cannot export project|export template' "$LOG" | head -5 >&2
	if grep -q 'Failed to copy export template' "$LOG"; then
		echo "hint: the preset must name BOTH templates by path (custom_template/debug and" >&2
		echo "      custom_template/release) — see export_presets.cfg.example" >&2
	fi
	exit 1
fi

# THE WEB BUILD ENDS HERE: nothing to smoke-boot without a browser (the
# template is JavaScript around a .wasm), so the check is that the three
# files a page needs came out, and the sizes are printed for the hosting
# question — the .wasm is the engine and gzips to a quarter. With
# `--skin` the skin zip goes beside the page as `skin/original_skin.zip`
# with its catalogue (the game fetches it once if it lacks a skin);
# `--cardart` adds `skin/cardart.zip` the same way, for a page served on
# this machine only; without `--skin`, any earlier ones are removed so a
# build without it never hosts the art by accident.
if [ "$WEB" = 1 ]; then
	for f in index.html index.js index.wasm index.pck; do
		[ -s "$OUT/$f" ] || { echo "BUILD FAILED: no $f in $OUT" >&2; exit 1; }
	done
	rm -rf "$OUT/skin"
	if [ "$LINK_SKIN" = 1 ]; then
		mkdir -p "$OUT/skin"
		skin_zip "$PKG_DIR/original_skin.zip"
		[ -f "$PKG_DIR/original_skin.zip" ] && cp -p "$PKG_DIR/original_skin.zip" "$OUT/skin/"
		cp -p docs/skin-catalogue.txt "$OUT/skin/SKIN.txt"
		cp -p docs/skin-catalogue.csv "$OUT/skin/SKIN.csv"
		if [ "$CARDART" = 1 ]; then
			cardart_zip "$LOCAL_DIR/cardart.zip"
			[ -f "$LOCAL_DIR/cardart.zip" ] && cp -p "$LOCAL_DIR/cardart.zip" "$OUT/skin/"
			echo "web: skin/cardart.zip is beside the page for a LOCAL serve — do not upload $OUT with it in"
		fi
	fi
	echo "ok: $(du -sh "$OUT/index.wasm" | cut -f1) engine + $(du -sh "$OUT/index.pck" | cut -f1) pack in $OUT"
	if [ "$WEB_THREADED" = 1 ]; then
		echo "threaded Web needs HTTPS + COOP/COEP headers (see docs/setup-web.txt)"
		echo "local test: python3 tools/serve_web.py --directory $OUT --port 8000"
	else
		echo "serve it with: python3 -m http.server --directory $OUT 8000   # then open http://localhost:8000/"
	fi
	# THE WEB PACKAGE: the page's files, the catalogue, the tools and
	# docs/setup-web.txt as README.txt, zipped twice (zip_stage) — never
	# the card art, whatever `--cardart` put beside the page here.
	if [ "$PACKAGE" = 1 ]; then
		STAGE="$PKG_DIR/Shandalar-$VERSION-$WEB_PLATFORM"
		rm -rf "$STAGE"
		mkdir -p "$STAGE/skin" "$STAGE/tools"
		cp -p "$OUT"/index.* "$STAGE/"
		cp -p docs/skin-catalogue.txt "$STAGE/skin/SKIN.txt"
		cp -p docs/skin-catalogue.csv "$STAGE/skin/SKIN.csv"
		cp -p docs/setup-web.txt "$STAGE/README.txt"
		# tool_banner.py is NOT optional here: the four scripts above
		# import it for their banner and their --version, and the stage
		# is flat, so leaving it behind ships four tools that cannot
		# start. import_manalink.py is the same for import_original.py,
		# which loads it at start (2026-10-17), and tls_trust.py for
		# fetch_card_art.py's downloads (2026-11-05). tools/test_tool_banner.py
		# pins this list to that fact.
		cp -p tools/mtg_assets.py tools/import_original.py \
		      tools/import_manalink.py \
		      tools/fetch_card_art.py tools/skin_catalogue.py \
		      tools/tool_banner.py tools/tls_trust.py "$STAGE/tools/"
		# Share the complete builder dependency/data list with every other platform.
		python3 -c 'import sys; from pathlib import Path; sys.path.insert(0, "tools"); from package_release import stage_player_tools; stage_player_tools(Path(sys.argv[1]))' "$STAGE"
		zip_stage "$STAGE" "Shandalar-$VERSION-$WEB_PLATFORM"
		if [ -f "$PKG_DIR/original_skin.zip" ]; then
			echo "release files: $PKG_DIR/Shandalar-$VERSION-$WEB_PLATFORM.zip + $PKG_DIR/Shandalar-$VERSION-$WEB_PLATFORM-with-skin.zip"
		else  # no skin here: no with-skin zip was written (2026-10-13)
			echo "release files: $PKG_DIR/Shandalar-$VERSION-$WEB_PLATFORM.zip"
		fi
	fi
	exit 0
fi
# THE QUEST BUILD ENDS HERE: an APK cannot boot on this desk. The checks
# are that a signed package came out — apksigner's word on the
# signature and the package name where the SDK is at hand, its size
# otherwise — and the adb lines a headset needs are printed.
if [ "$QUEST" = 1 ]; then
	[ -s "$BIN" ] || { echo "BUILD FAILED: no APK at $BIN" >&2; exit 1; }
	# THE HOME FOLDER, READ INSIDE THE APK (2026-10-03): its members are
	# deflated, so a grep of its bytes cannot see a path written in one —
	# package_release's guard opens every member. An APK it cannot read
	# (a full disk, an interrupted export) is said to be unreadable, not
	# taken for a leak (the review of 0.50.9).
	status=0
	found="$(python3 tools/package_release.py --guard "$BIN" 2>&1)" || status=$?
	if [ "$status" -eq 2 ]; then
		echo "BUILD FAILED: the APK could not be read through (a damaged export?):" >&2
		echo "$found" >&2
		exit 1
	elif [ "$status" -ne 0 ]; then
		echo "BUILD FAILED: the APK names this machine's home folder:" >&2
		echo "$found" >&2
		exit 1
	fi
	# THE MANIFEST ASKS FOR THE NETWORK (2026-10-03). SGManalink's LAN play
	# opens sockets, which Android refuses an app without INTERNET, and its
	# discovery hears broadcasts only under the Wi-Fi multicast lock Godot
	# takes when CHANGE_WIFI_MULTICAST_STATE is declared — neither can be
	# given after a sideload. The preset in export_presets.cfg.example asks
	# for both; a machine's own export_presets.cfg may be an older copy.
	# `|| …=""`, here and for apksigner: with no SDK `ls` exits 2, and
	# under pipefail that ended the build before the note (2026-10-13).
	AAPT="$(ls "${ANDROID_HOME:-$HOME/.local/opt/android-sdk}"/build-tools/*/aapt 2>/dev/null | sort -V | tail -1)" || AAPT=""
	if [ -n "$AAPT" ]; then
		perms="$("$AAPT" dump permissions "$BIN" 2>&1)" || { echo "BUILD FAILED: aapt could not read the APK's manifest:" >&2; echo "$perms" >&2; exit 1; }
		# THE PACKAGE NAME the comment above promised and nothing read
		# (hunt 2026-10-21): a machine's own preset under another name — the
		# plain Android one — built "ok", and both Quest scripts, wired to
		# this name, then found no game folders on the headset.
		package="$(printf '%s\n' "$perms" | sed -n 's/^package: //p' | head -1)"
		if [ "$package" != "com.b0realis.shandalar" ]; then
			echo "BUILD FAILED: the APK's package is '${package:-unknown}', not com.b0realis.shandalar — push_to_quest.sh and quest_fresh_install.sh look for that one. Export with the Android Quest preset of export_presets.cfg.example" >&2
			exit 1
		fi
		for need in INTERNET ACCESS_NETWORK_STATE ACCESS_WIFI_STATE CHANGE_WIFI_MULTICAST_STATE; do
			case "$perms" in
				*"android.permission.$need'"*) ;;
				*) echo "BUILD FAILED: the APK does not ask for $need — LAN play needs it on the headset. Copy the Android Quest preset's permissions/ lines from export_presets.cfg.example into your export_presets.cfg" >&2; exit 1 ;;
			esac
		done
	else
		echo "note: no aapt in the Android SDK's build-tools — the APK's permissions were not checked" >&2
	fi
	APKSIGNER="$(ls "${ANDROID_HOME:-$HOME/.local/opt/android-sdk}"/build-tools/*/apksigner 2>/dev/null | sort -V | tail -1)" || APKSIGNER=""
	if [ -n "$APKSIGNER" ]; then
		"$APKSIGNER" verify --print-certs "$BIN" > "$OUT/apksigner.log" 2>&1 || { echo "BUILD FAILED: the APK is not signed (log: $OUT/apksigner.log)" >&2; exit 1; }
		grep -q "CN=b0realis" "$OUT/apksigner.log" || { echo "BUILD FAILED: the APK is signed with the wrong key (log: $OUT/apksigner.log)" >&2; exit 1; }
	else
		echo "note: no apksigner in the Android SDK's build-tools — the APK's signature was not checked" >&2
	fi
	echo "ok: $(du -sh "$BIN" | cut -f1) Meta Quest APK (release template, arm64, signed)"
	echo "install it with: adb install -r \"$BIN\""
	echo "or package it (tools/package_release.py --platform meta-quest) and run the"
	echo "package's ./push_to_quest.sh: it installs, starts the game once so the game"
	echo "makes its own folders, and pushes the zips into them (docs/handhelds.md)"
	exit 0
fi
if [ "$MACOS" = 1 ]; then
	APP="$BIN"
	BIN="$APP/Contents/MacOS/Shandalar"
	PACK="$APP/Contents/Resources/Shandalar.pck"
	[ -x "$BIN" ] && [ -s "$PACK" ] || { echo "BUILD FAILED: incomplete macOS app at $APP" >&2; exit 1; }
	# Temporary profile override beside the exported pack; removed even
	# on failure, leaving the signed bundle's contents exactly as exported.
	# Official macOS templates disable --main-pack path overrides.
	SMOKE_OVERRIDE="$APP/Contents/Resources/override.cfg"
	[ ! -e "$SMOKE_OVERRIDE" ] || { echo "BUILD FAILED: unexpected override.cfg in exported app" >&2; exit 1; }
	trap 'rm -f "$SMOKE_OVERRIDE"' EXIT
	printf '%s\n' '[application]' 'config/name="Shandalar Build Smoke"' > "$SMOKE_OVERRIDE"
	SMOKE="$OUT/smoke.log"
	# Said as the Linux branch says it (hunt 2026-10-21): an app that died
	# without a word ended the build with exit 1 and nothing on the screen.
	if ! "$SHANDALAR_TIMEOUT" -k 5 120 "$BIN" --headless \
		--quit-after 120 --log-file "$OUT/smoke-engine.log" > "$SMOKE" 2>&1 </dev/null; then
		echo "BUILD FAILED: the exported macOS app did not boot (log: $SMOKE)" >&2
		tail -20 "$SMOKE" >&2
		exit 1
	fi
	# "1 ObjectDB instance WAS leaked" for one object, "N instances WERE"
	# for more — the gate read only the plural until 2026-10-03.
	if grep -qE '^(ERROR|SCRIPT ERROR)|ObjectDB instances? (was|were) leaked at exit' "$SMOKE"; then
		echo "BUILD FAILED: the exported macOS app booted with errors (log: $SMOKE)" >&2
		tail -20 "$SMOKE" >&2
		exit 1
	fi
	echo "ok: $(du -sh "$APP" | cut -f1) macOS app (debug template, local ad-hoc signature)"
	echo "run it with: open \"$APP\""
	exit 0
fi
[ -x "$BIN" ] || { echo "BUILD FAILED: no executable at $BIN" >&2; exit 1; }

if [ "$LINK_SKIN" = 1 ]; then
	SKIN="$HOME/.local/share/godot/app_userdata/Shandalar/original_skin"
	mkdir -p "$SKIN"
	# PRUNE BEFORE LINKING. `cp -rsn` only ever ADDS, so anything renamed
	# or deleted in assets/original leaves a DANGLING symlink here — and a
	# dangling link is not nothing: PortraitLibrary lists it as a portrait
	# whose texture is null, so renaming the nine faces to their fourteen
	# 1997 names produced a chooser with nine ghosts in it (2026-09-03).
	find "$SKIN" -xtype l -delete 2>/dev/null || true
	cp -rsn "$PWD/assets/original/." "$SKIN/" 2>/dev/null || true
	[ -e "$SKIN/cardart" ] || ln -s "$PWD/assets/cardart" "$SKIN/cardart"
	echo "linked the original skin + card art into $SKIN"
fi

# Smoke-boot it: a release build that cannot reach its main scene is not a
# build. --quit-after counts FRAMES, so this is a second or two.
# IN A PROFILE OF ITS OWN (2026-10-03). The boot used to run on the
# owner's real `user://` — writing it, and pushing one of their play
# logs out of the five Godot keeps in `user://logs/` on every build.
# Now it gets a fresh XDG_DATA_HOME beside the build and its own
# --log-file (CONTRIBUTING.md, "Scratch files"), so it boots what a new
# player boots: no skin, no settings, no packs.
SMOKE="${TMPDIR:-/tmp}/shandalar-smoke.log"
SMOKE_HOME="$WORK_DIR/smoke-home"
rm -rf "$SMOKE_HOME"
mkdir -p "$SMOKE_HOME"
if ! XDG_DATA_HOME="$SMOKE_HOME" "$SHANDALAR_TIMEOUT" -k 5 120 "$BIN" --headless --quit-after 120 \
		--log-file "$WORK_DIR/smoke-engine.log" > "$SMOKE" 2>&1 </dev/null; then
	echo "BUILD FAILED: the exported game did not boot (log: $SMOKE)" >&2
	tail -20 "$SMOKE" >&2
	exit 1
fi
# The exit-time leak line too (2026-10-03), as the macOS smoke and the
# gate read it: an object alive after the tree is gone is a bug the
# release would ship. Godot words one object in the singular.
if grep -qE '^(ERROR|SCRIPT ERROR)|ObjectDB instances? (was|were) leaked at exit' "$SMOKE"; then
	echo "BUILD FAILED: the exported game booted with errors (log: $SMOKE)" >&2
	grep -nE '^(ERROR|SCRIPT ERROR)|ObjectDB instances? (was|were) leaked at exit' "$SMOKE" | head -5 >&2
	exit 1
fi

echo "ok: $(du -sh "$BIN" | cut -f1) binary + $(du -sh "$OUT/Shandalar.pck" | cut -f1) pack"
echo "run it with: $BIN"

# ---------------------------------------------------------------- package --
#
# THE GAME IN ONE ZIP, for a machine that has none of this — and the art
# apart from it. The .pck carries the game and the decks but no art
# (docs/player-files.md); the package carries the `skin/` folder with
# only the catalogue in it, which is the door: `skin/original_skin.zip`
# dropped there (its own download, written beside the package) is
# mounted at the next start, and a card pack built with the tools goes
# beside it as `skin/cardart.zip`. The staged folder the zip was made
# from is then given both packs, so the owner has a copy to play
# without assembling one; the zip has neither.
if [ "$PACKAGE" = 1 ]; then
	STAGE="$PKG_DIR/Shandalar-$VERSION-linux64"
	rm -rf "$STAGE"
	mkdir -p "$STAGE/skin"
	cp -p "$BIN" "$OUT/Shandalar.pck" "$STAGE/"
	# THE ICON, and the shortcut that uses it — opt-in, run by hand.
	cp -p game/icon.png "$STAGE/icon.png"
	cat > "$STAGE/shortcut.sh" <<'SHORTCUT'
#!/usr/bin/env bash
# Put Shandalar in your application menu, with its icon — or take it out.
#
#   ./shortcut.sh            # write ~/.local/share/applications/shandalar.desktop
#   ./shortcut.sh --remove   # delete it again
#
# The entry points at THIS folder, so move the folder and run it again.
# Nothing else is touched: no files are copied anywhere, and unpacking
# the game never runs this.
set -euo pipefail
HERE="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
ENTRY="${XDG_DATA_HOME:-$HOME/.local/share}/applications/shandalar.desktop"
if [ "${1:-}" = "--remove" ]; then
	rm -f "$ENTRY"
	echo "removed $ENTRY"
	exit 0
fi
mkdir -p "$(dirname "$ENTRY")"
# Exec= is a COMMAND LINE, not a path (Desktop Entry Specification,
# "The Exec key"): a folder such as "My Games" split it in two. The
# program goes in double quotes, inside which " ` $ and \ take a
# backslash, and % is written %%; then the file's own string escaping
# doubles every backslash again. Path= and Icon= are plain strings:
# only their backslashes are doubled.
desktop_string() { local s="${1//\\/\\\\}"; printf '%s' "${s//$'\n'/\\n}"; }
exec_arg="$HERE/Shandalar.x86_64"
exec_arg="${exec_arg//\\/\\\\}"
exec_arg="${exec_arg//\"/\\\"}"
exec_arg="${exec_arg//\`/\\\`}"
exec_arg="${exec_arg//\$/\\\$}"
exec_arg="${exec_arg//%/%%}"
EXEC_LINE="\"$(desktop_string "$exec_arg")\""
# GLib (GNOME's launcher) looks the PROGRAM up before it turns %% back
# into %, so a folder whose path holds a % cannot be the program: there,
# sh is, and the game is its argument — where %% IS read back as %
# (both spellings tried with `gio launch`, 2026-10-03).
case "$HERE" in *%*) EXEC_LINE="$(desktop_string 'sh -c "exec \"\$0\""') $EXEC_LINE" ;; esac
PATH_LINE="$(desktop_string "$HERE")"
ICON_LINE="$(desktop_string "$HERE/icon.png")"
cat > "$ENTRY" <<ENTRY
[Desktop Entry]
Type=Application
Name=Shandalar
Comment=A remake of the 1997 Magic: The Gathering
Exec=$EXEC_LINE
Path=$PATH_LINE
Icon=$ICON_LINE
Terminal=false
Categories=Game;CardGame;
ENTRY
chmod +x "$ENTRY"
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$(dirname "$ENTRY")" 2>/dev/null || true
echo "wrote $ENTRY — Shandalar is in your menu (./shortcut.sh --remove undoes it)"
SHORTCUT
	chmod +x "$STAGE/shortcut.sh"
	# THE PLAYER'S THREE FILES. setup.txt is the map of every path the
	# built game reads or writes; the two scripts are the only way a
	# player fills those paths, so they travel WITH it rather than being
	# a link in it. All three are read-only text next to the binary.
	cp -p docs/setup.txt "$STAGE/setup.txt"
	# THE DECK LAB, SHIPPED. The scripts ride inside the .pck (the export
	# preset no longer excludes DeckLab/), and the game binary hosts them
	# through its own `--deck-lab` flag — an export template ignores
	# `--script`, so that is the only way in. This launcher is the same
	# one-liner the repo's DeckLab/deck_lab.sh wraps, minus everything
	# that only makes sense in a checkout.
	cp -p DeckLab/README.md "$STAGE/DECKLAB.md"
	cat > "$STAGE/deck_lab.sh" <<'LAB'
#!/usr/bin/env bash
# Deck Lab — headless AI-vs-AI deck testing, run by the game itself.
#
#   ./deck_lab.sh --help
#   ./deck_lab.sh --deck-a res://decks/big_green.deck \
#                 --deck-b res://decks/blue_skies.deck --games 200
#
# The 330 shipped decks live inside the game and are addressed as
# `res://decks/...`; your own are ordinary paths. DECKLAB.md is the manual.
set -euo pipefail
cd "$(dirname "$0")"
[ -t 2 ] && export DECK_LAB_TTY=1 || export DECK_LAB_TTY=0
exec ./Shandalar.x86_64 --headless --no-header ${SHANDALAR_LOG_FILE:+--log-file "$SHANDALAR_LOG_FILE"} -- --deck-lab "$@"
LAB
	chmod +x "$STAGE/deck_lab.sh"
	# THE AUTODECK CLI beside it (2026-09-25), by the game's `--auto-deck`.
	cat > "$STAGE/auto_deck.sh" <<'AUTO'
#!/usr/bin/env bash
# AutoDeck — the Deck Builder's AutoDeck as a command line, run by the
# game itself: a folder of seeded decks for the Deck Lab to play.
#
#   ./auto_deck.sh --help
#   ./auto_deck.sh --out mine --count 1000 --colors random
#   ./deck_lab.sh --field mine --gauntlet decks/ --group tournament --games 20 --no-elo
#
# DECKLAB.md is the manual.
set -euo pipefail
cd "$(dirname "$0")"
[ -t 2 ] && export DECK_LAB_TTY=1 || export DECK_LAB_TTY=0
exec ./Shandalar.x86_64 --headless --no-header ${SHANDALAR_LOG_FILE:+--log-file "$SHANDALAR_LOG_FILE"} -- --auto-deck "$@"
AUTO
	chmod +x "$STAGE/auto_deck.sh"
	# THE LAB QUERY beside them (2026-09-27), by the game's `--lab-query`:
	# `check`, `packs`, `cards`, one JSON document each.
	cat > "$STAGE/lab_query.sh" <<'QUERY'
#!/usr/bin/env bash
# Lab Query — the questions a program asks before it spends a run, run
# by the game itself; one JSON document on stdout per answer.
#
#   ./lab_query.sh --help
#   ./lab_query.sh check mine/deck_0001.deck --packs all
#   ./lab_query.sh packs
#   ./lab_query.sh cards "Serra Angel"
#
# DECKLAB.md is the manual, AGENTS.md the contract.
set -euo pipefail
cd "$(dirname "$0")"
export DECK_LAB_TTY=0
exec ./Shandalar.x86_64 --headless --no-header ${SHANDALAR_LOG_FILE:+--log-file "$SHANDALAR_LOG_FILE"} -- --lab-query "$@"
QUERY
	chmod +x "$STAGE/lab_query.sh"
	# THE REFEREE (2026-09-27), by the game's `--referee`: one duel played
	# through a pipe, a program in a seat, JSON lines both ways.
	cat > "$STAGE/referee.sh" <<'REFEREE'
#!/usr/bin/env bash
# Referee — one duel through a pipe, a program in a seat, run by the
# game itself; decisions as JSON lines on stdout, answers on stdin.
#
#   ./referee.sh --help
#   ./referee.sh --deck-a decks/big_green.deck --deck-b decks/white_knights.deck --seat-b wizard
#   ./referee.sh --join sglan1:... --deck decks/big_green.deck --name Pilot
#
# DECKLAB.md is the manual, AGENTS.md the contract.
set -euo pipefail
cd "$(dirname "$0")"
export DECK_LAB_TTY=0
exec ./Shandalar.x86_64 --headless --no-header ${SHANDALAR_LOG_FILE:+--log-file "$SHANDALAR_LOG_FILE"} -- --referee "$@"
REFEREE
	chmod +x "$STAGE/referee.sh"
	# AND THE ONE DOOR (2026-09-27): the repo's shandalar.sh with the
	# release's own targets — the launchers above and the game.
	cat > "$STAGE/shandalar.sh" <<'DOOR'
#!/usr/bin/env bash
# Shandalar — one door to the command-line tools:
#
#   ./shandalar.sh lab ARGS...        the Deck Lab        (deck_lab.sh)
#   ./shandalar.sh autodeck ARGS...   the AutoDeck CLI    (auto_deck.sh)
#   ./shandalar.sh check DECK...      is this deck playable, and why not
#   ./shandalar.sh packs              every card pack: found, on, why not
#   ./shandalar.sh cards NAME...      a card's record     (lab_query.sh)
#   ./shandalar.sh referee ARGS...    one duel through a pipe, a program
#                                     in a seat            (referee.sh)
#   ./shandalar.sh play ARGS...       the game itself     (run.sh)
#   ./shandalar.sh mcp                the tools as an MCP server on stdio
#                                                          (tools/shandalar_mcp.py)
#   ./shandalar.sh VERB --help        that tool's own manual
#   ./shandalar.sh -h | --help        this list, on stdout;  -V the version
#
# Every tool keeps its own exit codes (0 done, 1 broke, 2 the line was
# wrong, 4 the Lab's control moved) and its own stdout contract; a
# refusal is one JSON line on stdout, `{"error": {...}}`, and so is a
# verb this door does not know, exit 2. AGENTS.md is the contract page.
set -euo pipefail
cd "$(dirname "$0")"
verb="${1:-}"
case "$verb" in
	"" | -h | --help) sed -n '2,20p' "${0##*/}" | sed 's/^# \{0,1\}//'; exit 0 ;;
	-V | --version) echo "shandalar.sh — Shandalar @VERSION@"; exit 0 ;;
esac
shift
case "$verb" in
	lab) exec ./deck_lab.sh "$@" ;;
	autodeck) exec ./auto_deck.sh "$@" ;;
	check | packs | cards) exec ./lab_query.sh "$verb" "$@" ;;
	query) exec ./lab_query.sh "$@" ;;
	referee) exec ./referee.sh "$@" ;;
	play) exec ./run.sh "$@" ;;
	mcp) exec python3 tools/shandalar_mcp.py "$@" ;;
esac
# The verb goes into the line with what JSON cannot carry raw removed —
# quotes, backslashes, EVERY control byte, and every non-ASCII byte
# unless the whole verb is valid UTF-8 — so the line is always one
# valid document (an ESC or a Latin-1 byte broke it until 2026-10-03).
safe="$(printf '%s' "$verb" | LC_ALL=C tr -d '\000-\037\177"\\')"
printf '%s' "$safe" | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1 \
	|| safe="$(printf '%s' "$safe" | LC_ALL=C tr -d '\200-\377')"
printf '{"error":{"tool":"shandalar","exit":2,"kind":"option","message":"unknown verb %s — the verbs are lab, autodeck, check, packs, cards, referee, play, mcp","verb":"%s"}}\n' \
	"'$safe'" "$safe"
echo "shandalar.sh: unknown verb '$verb' — try ./shandalar.sh --help" >&2
exit 2
DOOR
	sed -i "s/@VERSION@/$VERSION/" "$STAGE/shandalar.sh"
	chmod +x "$STAGE/shandalar.sh"
	cp -p AGENTS.md "$STAGE/AGENTS.md"
	# tool_banner.py rides with them — see the web stage above.
	cp -p tools/mtg_assets.py tools/import_original.py \
	      tools/import_manalink.py \
	      tools/fetch_card_art.py tools/skin_catalogue.py \
	      tools/tool_banner.py tools/tls_trust.py "$STAGE/"
	# Keep the historical flat helpers, and add the common tools/ layout plus
	# numbered-pack metadata and player README used by all current platforms.
	python3 -c 'import sys; from pathlib import Path; sys.path.insert(0, "tools"); from package_release import stage_player_tools; stage_player_tools(Path(sys.argv[1]))' "$STAGE"
	cp -p docs/skin-catalogue.txt "$STAGE/skin/SKIN.txt"
	cp -p docs/skin-catalogue.csv "$STAGE/skin/SKIN.csv"
	cat > "$STAGE/run.sh" <<'RUNNER'
#!/usr/bin/env bash
# Run the game from wherever this folder happens to be.
cd "$(dirname "$(readlink -f "$0")")"
exec ./Shandalar.x86_64 "$@"
RUNNER
	chmod +x "$STAGE/run.sh"
	# The two zips, then the card art — where nothing is released from,
	# and into the play copy.
	echo "packaging art..."
	zip_stage "$STAGE" "Shandalar-$VERSION-linux64"
	cardart_zip "$LOCAL_DIR/cardart.zip"
	[ -f "$LOCAL_DIR/cardart.zip" ] && cp -p "$LOCAL_DIR/cardart.zip" "$STAGE/skin/"
	if [ -f "$PKG_DIR/original_skin.zip" ]; then
		echo "release files: $PKG_DIR/Shandalar-$VERSION-linux64.zip + $PKG_DIR/Shandalar-$VERSION-linux64-with-skin.zip + $PKG_DIR/original_skin.zip"
	else  # no skin here: neither skin zip was written (2026-10-13)
		echo "release files: $PKG_DIR/Shandalar-$VERSION-linux64.zip"
	fi
	echo "play copy (both packs in skin/, not for release): $STAGE/"
fi
