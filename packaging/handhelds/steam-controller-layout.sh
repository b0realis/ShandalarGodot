#!/bin/sh
# Adds the Shandalar controller layout to Steam's own list of templates on
# this Steam Deck, or takes it out again with --remove. It copies one file,
# controller_neptune_shandalar.vdf, into Steam's templates folder and
# changes nothing else: the layouts of your games stay as they are, and
# this one is used only for a game you choose it for.
set -eu
cd -- "$(dirname -- "$0")"
LAYOUT=controller_neptune_shandalar.vdf

say() {  # in the terminal, or in a window when started by a double-click
	printf '%s\n' "$1"
	if [ ! -t 1 ] && command -v kdialog > /dev/null 2>&1 && [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then
		kdialog --title Shandalar --msgbox "$1" > /dev/null 2>&1 || true
	fi
}

case "${1:-}" in
	"" | --remove) ;;
	*) echo "Usage: ./steam-controller-layout.sh [--remove]"; exit 2 ;;
esac

found=""
for steam in "$HOME/.local/share/Steam" "$HOME/.steam/steam" \
		"$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam"; do
	if [ -d "$steam/controller_base" ]; then found="$steam/controller_base/templates"; break; fi
done
if [ -z "$found" ]; then
	say "Steam's folder was not found. Start Steam once, then run this again."
	exit 1
fi

if [ "${1:-}" = --remove ]; then
	rm -f -- "$found/$LAYOUT"
	say "The Shandalar layout is out of Steam's templates. A game that uses it keeps its own copy."
	exit 0
fi
if [ ! -f "$LAYOUT" ]; then
	say "$LAYOUT is missing. Keep it beside this script."
	exit 1
fi
mkdir -p -- "$found"
cp -- "$LAYOUT" "$found/$LAYOUT"
say "The Shandalar layout is in Steam's templates.
Restart Steam (or go back to Gaming Mode), open the game's page, press the controller button, then the name of the current layout, and choose Shandalar under Templates."
