# Handheld test packages

These packages contain the same game as the corresponding desktop release,
with handheld launchers and instructions. They do not alter rules, decks,
the card pool or the existing desktop layout. Both plain and original-skin
variants are available. Card pictures and card packs remain separate: put
your own `cardart.zip` in `skin/` and the `Pack-*.zip` files in
`cardpacks/`, both beside the executable (see
[card-art-and-packs.md](card-art-and-packs.md)); Options → Skin can import
the card pictures too. Since 0.70.9 the game also builds them itself:
**Options → Get Card Packs...** downloads the pictures and makes each pack
into the card folder, on every package here (not in the browser).

The Steam Deck package has been played on a Steam Deck but is not yet
validated; the ArkOS package has been run by a tester on an R36 Ultra
(2026-10-02, 2026-10-08) but is not validated either, and the Meta Quest APK has been tried on the owner's
Quest 3. This is not a claim of Steam Deck Verified status, membership of the
PortMaster catalogue or a Horizon Store review. The controller pointer
described below is verified by the test suite's synthetic pad events and,
on the Deck, by a pad in a hand.

## Handheld defaults

Both launchers export `SHANDALAR_HANDHELD` (`steam-deck` or `arkos`) before
starting the game; an Android build has no launcher and is the handheld
itself, so its word is `android` unless the variable says otherwise. Under
that word, three settings that you have **never changed** open on a
handheld's defaults instead of the desktop's: **Full screen** on,
**Full-screen card on click** on (the desktop's default too, since 0.50.26),
and **Power saver** on. A choice you make
in Options is written and always wins — a handheld that you set to windowed
stays windowed — and nothing is written until you choose. Starting the
executable directly, without the launcher, gives the desktop's defaults.

**Full-screen card on click** (on by default; Options → Display switches it
off): click or tap the large preview in a duel or Deck Builder to fit the
card to the screen; click again, Escape or controller Cancel closes it. Local computer play waits while reading; a network opponent
and host keep playing. The normal sidebar layout is unchanged.

**Power saver** (Options → Display) puts the engine into its low-processor
mode: the screen is redrawn only when something changes and the process rests
between frames. A card table is still most of the time, so this is the
battery's biggest saving; it costs a still screen nothing and takes effect at
once. Off by default on a desktop.

**Computer thinks in the background** (Options → Display, on by default) runs
the computer opponent's decisions on a second thread where the machine has two
cores or more and the build has threads (`ThinkGate`), so the table keeps
drawing while it decides. Measured on the desk in an AI Demo: no frame over
50 ms against a few without it, and the 99th-percentile frame from 40 ms to
25 ms. The same switch moves a LAN host's computer seats onto threads of their
own. On one core, or in the browser build without threads, it thinks on the
drawing thread as before. Off: always the drawing thread.

**Upright table** (in a duel: Duel Screen Options, the button with three
sliders under the large card; off by default). A handheld held sideways
never meets it. On a phone or tablet held upright, or in a window clearly
taller than it is wide, **When the screen is upright** lays the title menu, Magic
Battle and the duel out upright, with Done and Cancel under your thumb;
every other screen stays sideways. An Android build follows the way the
device is held only while the switch is on and one of those screens
shows.

## Controller pointer

The game's own pad pointer (**Options → Display → Pad pointer**) turns a
controller into the mouse the 1997 screens were written for. `Auto`, the
default, is on whenever a controller is connected and off otherwise; a real
mouse motion always takes the pointer back, so a trackpad and a stick can be
used in turn without a switch.

| Control | Action |
| --- | --- |
| Left stick | Pointer (fine near the centre, fast at full tilt) |
| D-pad | Hop to the nearest card, button, pile, text field or row of a list in that direction; held, it keeps hopping. A list scrolls along with it; on a slider or a number, left and right change it. While the duel asks for a target, a discard or a division of damage it stops only at what may be chosen and at the Situation Bar's buttons |
| A | Left click; hold and move for a drag; two quick presses to auto-cast |
| LB | Right click: the card, territory and life-box mini-menus |
| RT | Left click too, pulled past half way — for a trackpad under the same hand |
| LT | Right click too, the same way |
| Right stick | Scrolls the list under the pointer, or the window's own when the pointer is beside it; elsewhere the scroll wheel |
| RB | The one button: advances the duel (Space) |
| X | Done (Enter), wherever the pointer is: passes priority, confirms the attack or the block, ends a damage prevention window |
| B | Cancel (Escape); closes a mini-menu |
| Y | The button beside Done on the Situation Bar, wherever the pointer is: **Skip** when the bar asks *Begin Combat or skip?*, **Cancel** when there is something to cancel; with Done alone there it does nothing |
| Left stick press (L3) | Fold the hand to name bands and unfold it (the hand's title shows `[+]` while folded) |
| Start | Pause menu |
| Back | Duel log |
| Right stick press (R3) | Read the card: the sidebar's card full-size; the same press closes it |

**The pointer goes to the choice.** When something is asked, the pointer goes
to the answer by itself, and back where it was afterwards: to the opponent or
their creatures for a spell that harms, to you or yours for one that helps;
to the first creature that can attack or block, and then to the next; to a
land that pays; to the first button of a window that opens. It never moves
within a double-click, nor while a button is held or a stick is tilted, and
never while the mouse has the pointer. **Options → Display → Pad pointer goes
to the choice** turns it off; the D-pad then goes to the nearest card or
button, whatever is asked.

On the adventure's world map the same pointer plays the whole adventure,
and the D-pad walks:

| Control | On the world map and in its panes |
| --- | --- |
| D-pad | Walks the hero as the arrow keys do: held, a tile at a time; two directions a diagonal; let go, the hero stops on the next tile. In a dungeon it steps as the arrow keys do there |
| D-pad, with a town, pane, menu, question or the map open | Hops from button to button, as everywhere else |
| Left stick, then A | Point at a place and walk there; the way is found around water. A presses any button or icon of the panel |
| LB | Right click: the options where the pointer is; a card full-size where a card shows |
| Right stick | Scroll wheel: zooms the world, scrolls a list |
| Y | The map (M); closes it too, and opens it over a town |
| Back | Your hero's pane: stats, journal, tasks (F5) |
| Start | The options menu: save, load, the panes, the main menu |
| RB | Stops the walk and brings the view back to the hero (Space) |
| X | First choice: puts the pointer on the open pane's first choice; pressed again there, takes it. In the field for a save's name it takes the name as it stands |
| B | Closes what is open (Escape); with nothing open asks Ready to Quit?, with Save and Load |
| Right stick press (R3) | Reads the card under the pointer in a pane, as LB does |

The D-pad walks only on the free world — no pane, menu, question, map or
text field open — and on a dungeon's board while the hero is free to step;
everywhere else it hops. Nothing needs typing: a hero's name is prefilled,
a save's name is taken as it stands with X (the Quickslot row saves with one
click), and the search fields are optional. Exporting and importing a saved
adventure open the game's own file window when the pad asks for them (see
below).
With the pad pointer switched off the D-pad moves the focus ring and walks
no one.

On every other screen — the title, Options, Help, the Deck Builder, the
setup screens, the lobby — the pointer does what a mouse does, and:

| Control | On the menus and screens |
| --- | --- |
| B | Closes or cancels, on every screen (Escape) |
| Start | The screen's menu where it has one: the Deck Builder's menu (Q), a duel's pause menu, the world's options |
| LB, RB | In Help: the page before and the next page (LB is no right click there) |
| D-pad on a page of text | Hops onto a summary or a long explanation that scrolls, then scrolls it up and down; at its end it hops on. The right stick scrolls it too |
| A on a text field | Brings up the on-screen keyboard where the system has none of its own (Options → Display → On-screen keyboard on `Auto`); a field clicked with the mouse never shows it |
| D-pad on a list, a table or tabs | Walks it row by row (tabs sideways), scrolling as it goes; at its end it hops on |
| D-pad on the Deck Builder's cards | Walks them card by card, the strip and the deck scrolling along; A puts a copy in or out, LB all of them |
| A file window | Opened by the pad it is the game's own, inside the window, and the pointer, the D-pad, A and the triggers work in it as everywhere: A picks a file, two quick presses open a folder, B cancels. Opened by the mouse it is the system's, as before (and always on Android) |

Options → Controls says the same in three groups: *Controls* (the duel),
*World map* and *Menus and screens*.

While a mini-menu is open the D-pad walks its entries and A picks one. RB,
X, B, Y, Start, Back, L3 and R3 can be rebound in Options → Controls — the
duel's under *Controls*, the adventure's under *World map* (Y, Back, Start,
RB, X, and a Quicksave button of your choice); a button may serve both, as
the two are pressed on different screens. A, LB, the
triggers, the D-pad and the sticks belong to the pointer while it is on.
With the pointer off, the D-pad and the left stick move the engine's focus
ring over the menus' buttons and A presses the focused one; the shell,
Options, the battle setup and the gauntlet's startup window each start the
ring on their first button, for the keyboard too. In a duel a question, a
tutor's list of the library or a spell's modes start the ring on the first
D-pad press (Down the first line, Up the last), as the arrow keys do.

A pad click lands where the pointer is: on the button that has the focus
when the pad alone is in use, or wherever a mouse or trackpad last put the
pointer — so on a Deck the right trackpad can point and RT click, like a
mouse with its button under the other finger. A layout that sends real mouse
clicks from the triggers instead (the Shandalar layout for the Steam Deck)
clicks in the same place: on the arrow while the stick or the D-pad has the
pointer, under the trackpad's pointer otherwise. A window taller than the
screen (a pool with many sets in AutoDeck) keeps its buttons on the screen
and scrolls its body: the right stick, or a hop, reaches every line.

A hop lands on the part of a card that is actually showing. In the hand
window the cards stand in a stack, each showing a band of its top edge
under the next: up and down walk the stack one card at a time, landing on
each card's band, and left and right leave the stack for whatever stands
beside it — a card on the table, a button in the Situation Bar, the
graveyard and exile plates, which are hop targets like any button. A hop
never lands on what is already under the pointer, so pressing the same
direction again always moves on. It finds everything that can be seen: cards
hidden under a window, however many, and a tooltip over the next button never
stop it, and from an empty place, with nothing that way, it goes to the
nearest thing there is. When a window or a question opens and the pointer
rests on nothing, the pointer goes to the button the window highlights. On a
duel's table, Right from the sidebar stops at the Phase Bar, where A runs the
turn to that phase and LB opens its menu, which sets a Stop; Left from the
table passes it by. An open graveyard or exile view stays
over every duel window; while you only look through it, it lies over the
Situation Bar too, and its **Done** button under the shelves (or B) closes
it and brings the bar back (since 0.70.20). While you choose a
target in it, the Situation Bar stands over it on a row of its own above
that **Done**, and its Cancel still works. Its cards are hop targets, and a
double click on the plate leaves it open.

## Reading a card

**Read the card** (`R` on a keyboard, the right stick's press on a pad,
R2 on ArkOS; Options → Controls) brings the sidebar's card — the one the
duel or the Deck Builder is showing large — up full-size to read, whether
or not *Full-screen card on click* is on, and the same key closes it
again; so does Escape, controller Cancel, or a click, right click or tap
on the card. Nothing else happens while the card is up: Space does not
pass the turn and Enter does not press Done. With the pad pointer on, the
stick and the D-pad still move the pointer over the card and A is still
its click — on the Text button it switches the box, anywhere else it
closes the card. The key waits under a pause menu, a
dialog or the Deck Builder's menu. It was asked for by a tester on a
3.5-inch screen, where the sidebar card is too small to read and the
table at a glance is still fine.

The full-size card opens with its text in the 1997 box, so the art is
clear. **Text: 1997 / Text: full**, beside the card's bottom right, grows
the box up over the art for a card whose text does not fit, and back;
Enter or the keypad's Enter does the same (X on ArkOS; a pad's A while the
pad pointer is off), Space does not. The choice is kept for the next card and
the next launch, and it is the reader's own: the Deck Builder's *Text*
button, for the sidebar card, is a separate switch.

A duel menu's **Help...** opens a small help panel over the table, and the
duel waits while it is up; on a 640x480 screen its letters are drawn up to
1.75× larger. B or a click outside closes it. The full Help stays on the
main menu.

## On-screen keyboard

A handheld with a pointer and no keys cannot name a deck, a table or a
seed, or type into the Deck Builder's search. **Options → Display →
On-screen keyboard** puts a board of keys across the window whenever a
text field takes the focus: point and click to type, `Shift` holds for
one key, `Enter` submits a one-line field and puts the board away (it is
a new line in a notes box), `Done` puts it away without submitting, and
a click on the field brings it back. The keys never take the focus, so a
physical keyboard beside the board still works. `Auto`, the default,
shows the board on a handheld the launcher named — ArkOS, or a Steam
Deck, where Steam's own keyboard is not always within reach of a game
started outside Steam — and never at a desk; an Android build has the
system's keyboard and never sees this one. `On` shows it wherever a
field takes the focus, `Off` never. The board docks at the
bottom, or at the top when the field is down there, and takes at most
two fifths of the window.

## Steam Deck

1. In Desktop Mode, extract the whole Steam Deck ZIP into a writable folder.
2. Add `run.sh` as a Non-Steam Game in Steam. Keep `Shandalar.x86_64` and
   `Shandalar.pck` beside it. If permissions were lost, run
   `chmod +x run.sh Shandalar.x86_64` from that folder.
3. Leave forced Proton compatibility off: this is a native Linux executable.
4. Choose a Steam Input layout, then launch from Gaming Mode. Any of these
   works; do not give one button two of them.
   - **The Shandalar layout**, in this package — run
     `./steam-controller-layout.sh` once in Desktop Mode (it copies
     `controller_neptune_shandalar.vdf` into Steam's templates folder,
     `~/.local/share/Steam/controller_base/templates/`, and changes nothing
     else; `--remove` takes it out), go back to Gaming Mode, open the game's
     page, press the controller button, then the name of the current layout,
     and choose **Shandalar** under **Templates**. Right trackpad: mouse; its
     click and R2: left click; L2: right click; hold R2 and move on the
     trackpad to drag. Everything else is the gamepad, with the buttons
     listed under *Controller pointer* above; Steam's layout screen names
     what each does. In a duel X is Done and Y the button beside it, so the
     pointer can stay on the cards. The file works for any copy of
     the game: pass it on.
   - **Gamepad with Mouse Trackpad**, Steam's own template — the game sees
     the controller and its pad pointer plays the table with the buttons
     listed under *Controller pointer* above, the right trackpad is the mouse and takes the pointer whenever it is
     touched, and RT and LT click where it points. Leave the triggers as
     the gamepad's own triggers in that layout; the game makes them the
     mouse buttons itself. (The plain *Gamepad* template works too, with
     the left stick as the pointer and no trackpad.)
   - **Keyboard and mouse layout**: the game sees no controller and Steam
     Input is the pointer. Right trackpad: mouse; R2: left click; L2: right
     click; A: Space; X: Enter; B: Escape; Y: H; D-pad: arrow keys. Map a
     rear button to Backspace for removing a selected card in Deck Builder.
     Drag with the trackpad while holding R2.

   Use Steam's on-screen keyboard for names/searches, or connect a keyboard.

Use only one keyboard/mouse binding per button, without an additional gamepad
output on that same button, to avoid duplicate actions: a button that sends
both the pad's B and an Escape key would open the Pause menu and close it
again in the same instant, and one that sends both the pad's A and a mouse
click would open a graveyard with one and close it with the other. The game
guards against both — the duel drops the second of two identical actions
from different devices within a tenth of a second, the pad pointer treats a
mouse click within that of its own click (either order) as the same press,
a second controller reporting a button already down is not a second press,
and a graveyard or exile view ignores a click on its dim for a quarter of a
second after opening — but a layout should not rely on that. The launcher requests
1280x800, caps rendering at 60 FPS and names the device (`SHANDALAR_HANDHELD`,
see *Handheld defaults*). It does not overwrite your Options or controller
bindings. Gaming Mode also controls the outer game window.

Saves/settings use the normal Linux `~/.local/share/godot/app_userdata/Shandalar`
location (or the `XDG_DATA_HOME` location if you deliberately set one). A
`portable` folder in the game folder keeps them there instead, to carry the
whole game folder to another machine (Options › Portable game makes it;
after it, start the game from Steam again — the launcher points the game
into the folder). No Steam account integration or cloud saves are installed
by this package.

## RK3326 / R36 Ultra on ArkOS — experimental

Use an already working, **64-bit ArkOS installation** with a current PortMaster.
R36 Ultra-labelled devices and firmware forks vary; this package does not
flash firmware or promise compatibility with every board sold under that name.
Do not substitute the Raspberry Pi desktop launcher or a Godot 3 FRT runtime.

1. Extract the ZIP on your computer. Inside the versioned folder are
   `Shandalar.sh`, `shandalar/` and `SHA256SUMS`.
2. Copy the script and game folder together to the SD card's active `ports/`
   directory (usually `/roms/ports` or `/roms2/ports` on the running device).
3. Launch Shandalar from Ports. The launcher uses PortMaster's runtime manager
   to request `weston_pkg_0.2.squashfs` if absent; first setup needs connectivity.
   WestonPack 0.2.6 or newer is required. Its dependencies are not bundled here.
   Once installed, ordinary local duels do not need an Internet connection.
4. Keep existing `shandalar/conf/` when updating: it contains your profile at
   `conf/godot/app_userdata/Shandalar/`. Keep your added card packs too.

The launcher supplies the matching Godot 4 ARM64 executable, selects OpenGL ES
3 through WestonPack, requests PortMaster's reported display size and limits
rendering to 30 FPS. Missing display metadata falls back to 720x720, so update
PortMaster/device metadata if your screen is different. That cap is not a
performance guarantee. No CPU governor, overclock, swap or firmware change is
made. On a four-inch square screen, the desktop card table may be too small to
read comfortably; there is no dedicated small-screen reflow in this package.

| Control | Action |
| --- | --- |
| Left stick | Mouse pointer |
| Hold L1 | Slow pointer for precise selections |
| A / B | Left / right mouse click |
| X | Enter: Done in duel; add selected card in Deck Builder |
| R1 | Space: situation-bar action |
| Y | Fold/unfold the hand in duel |
| D-pad | Arrow keys; left/right browse cards in Deck Builder |
| L2 | Duel log |
| R2 | Read the card: the sidebar's card full-size; the same button, A, B or Start closes it |
| Right stick up / down | Page Up / Page Down where supported |
| L3 | Backspace: remove selected card in Deck Builder |
| R3 | Mute for this session |
| Start | Escape: cancel one layer; with nothing to cancel, the pause menu |
| Select | F10, the game's menu key: the pause menu in a duel whatever else is going on — under a question, over the full-size card (which it closes), during the coin toss and the opening hand (Concede waits until the duel begins) — and the menu in the Deck Builder, which holds **Exit game** (the duel's pause menu leaves for Magic Battle or the main menu); it types nothing into a text field |
| Select + Start | PortMaster's emergency exit; may interrupt unsaved work |

**Leaving the game.** Select opens the menu that holds **Exit game** in
the Deck Builder; in a duel it opens the pause menu, whose way out is
**Quit to battle menu** or **Quit to main menu** (no Exit game there since
2026-12-08). On the title screen, **Exit** is the bottom
button, and Start (Escape) steps back from any other screen — Magic
Battle, Options and Card Packs included, each closing an open popup first
(2026-10-12). (Asked for by
the R36 Ultra tester, 2026-10-08, who had to use the power button: Select
was unmapped, and Start opens the pause menu only when there is nothing
left to cancel.)

Text entry uses the game's own **on-screen keyboard** (see above): a board
of keys appears whenever a deck name, a table name or the Deck Builder's
search takes the focus, and the pointer presses them; the launcher's
`SHANDALAR_HANDHELD=arkos` turns it on for an unwritten settings file.
A USB keyboard works too. The mapping is editable in
`shandalar/shandalar.gptk`; logical A/B positions depend on PortMaster's device
mapping. Physical-pad actions are suppressed in the game process so a mapped
mouse click cannot also pass the turn — the game sees no controller here, so
its own pad pointer stays off and gptokeyb is the pointer. Other applications
are unaffected. The launcher names the device (`SHANDALAR_HANDHELD=arkos`), so
an unwritten settings file opens full screen with the card reader and the
power saver on; its own `--fullscreen` is respected by the game's boot.

The launcher keeps every temporary file **beside the game**, under
`shandalar/tmp/` (removed on exit) and the cache under `shandalar/conf/cache/`,
and only ever reads the system drive. A tester's R36 Ultra (2026-10-02) had
its 11 GB system partition completely full: the shell could not write the
temporary files PortMaster's own scripts need, `control.txt` came up
half-read and the launcher blamed a missing controller mapper
(`controller mapper unavailable`) although `gptokeyb` was installed. The
launcher now word-splits PortMaster's commands without temporary files,
runs an installed `gptokeyb` even when `control.txt` could not export it,
and writes a line to `portmaster.log` when `/tmp` has under a megabyte
free. The game then runs — but free the system drive anyway: PortMaster's
own dialogs and device detection fail the same way while it is full.

**If the game stutters: the timing log.** Off unless you ask for it, one
launch at a time. Put an **empty file named `perf-log`** (or `perf-log.txt`)
in the `shandalar/` folder beside `Shandalar.arm64`, start the game, play
until it stutters — a duel against the computer is the useful test — and
leave through the menu's Exit game. Every line lands in
`shandalar/portmaster.log` (marked `[perf]`), and also in
`shandalar/conf/godot/app_userdata/Shandalar/logs/perf.log`. Send
`portmaster.log`, say what you were doing when it stuttered, and **delete
`perf-log`** again: the next launch is back to normal. The log says how long
the start took, every second that had a slow frame (twice the screen's
refresh period or more: 33 ms on a 60 Hz screen), each frame of four
refresh periods or more (67 ms at 60 Hz; never more than a tenth of a
second) with what ran inside it (the computer's decision, the screen's
refresh — or nothing labelled, which points at the drawing or a file being
read), and a summary every minute. Each job counts its own time: a refresh that ran
inside the computer's decision is its own row, `screen refresh (inside
computer decision)`, and the decision's time leaves it out. On a Steam Deck
or a desktop the same file beside the executable works (on a Mac beside
`Shandalar.app`, where `skin/` and `cardpacks/` go), or the launch option
`SHANDALAR_PERF_LOG=1 %command%`, or `-- --perf-log` on the command line;
the log is then at
`~/.local/share/godot/app_userdata/Shandalar/logs/perf.log`, and its lines
are also on the game's stderr (never stdout). On the Meta Quest the file
goes in the game's own folder and the log comes back from there:
`adb shell touch /sdcard/Android/data/com.b0realis.shandalar/files/perf-log`,
play, then
`adb pull /sdcard/Android/data/com.b0realis.shandalar/files/perf.log` (and
`adb shell rm` the `perf-log` file afterwards). The tools that ship beside
the game — the Deck Lab, `lab_query`, the referee, the pack checks — never
start the log, whatever file or variable is there: their output is a report
a program reads.

If launch fails, keep `shandalar/portmaster.log` and
`shandalar/portmaster.previous.log`; every way the launcher stops writes a
`Shandalar:` line there saying why, PortMaster's own `control.txt`, the
firmware's `mod_<name>.txt` and its controller set-up included. Report the
exact device/board, ArkOS build, PortMaster version and screen size. A launch test must check pointer movement,
dragging, no double actions, text readability, a complete duel, save/restart
and returning to Ports. Until those pass, treat this as a porting test build.

## Meta Quest 3

The Quest package is one Android APK: the same game as a **flat 2D panel**
in the headset's home, the way a browser or a 2D store app opens — not a
VR scene, no XR mode, no hand tracking. The headset's controller casts a
laser that the game sees as the mouse: point to hover, pull the trigger
to click, hold it to drag. The touch controls made for the Deck's screen
work the same on the panel. Quest 2 and Quest Pro take the same APK, but only a Quest 3 has tried it.

*Tip:* if the laser vanishes while you think, the headset has put the
idle controllers to sleep (often "Auto switch from controllers to hands"
under Movement tracking). The game cannot change that; a native VR mode
could, and is a future idea.

It is **sideloaded**, never installed from the Horizon Store. Tested on
a Quest 3 (2026-09-29): the panel, the skin, the card packs, the music
and the laser's hover all work once the files are in the right folders,
and the folders are the whole story (below). The third report — the
Magic Battle deck list's menu opening and closing under one click — was
the touch layer's own release landing in a menu taller than the panel,
fixed in 0.40.51 inside the layer (`TouchControls`), nothing on the
headset's side.

**LAN play on the headset (0.50.9).** Until 0.50.9 the APK asked for no
permissions at all, so Android refused SGManalink every socket: hosting,
joining, the Game Browser's discovery and tournaments were offered and
could not work. The preset now asks for INTERNET and the network and
Wi-Fi state reads (normal permissions — nothing to approve on the
headset; reinstall the APK, a sideload cannot be given them afterwards).
Joining by an invitation and hosting are plain sockets. The Game
Browser's LAN discovery rides on broadcasts, which Android's Wi-Fi drops
for an app holding no multicast lock: Godot's Android runtime takes that
lock (`GodotMulticastLock`) for a socket with broadcast enabled, but only
when the manifest declares CHANGE_WIFI_MULTICAST_STATE. Since 0.50.10 the
preset declares it and both ends of discovery enable broadcast (the
host's socket, which receives the browsers' queries, never did), and
`build_release.sh --quest` refuses an APK whose manifest lacks any of the
four. **Not yet tried on the headset**; if a table does not appear,
paste its invitation.

**adb on a Linux machine.** `adb` is the Android debug bridge, one small
program; the Meta Quest Developer Hub that wraps it is Windows/macOS
only, and it is not needed.

```sh
sudo apt install adb                 # Debian, Ubuntu, Mint
sudo dnf install android-tools       # Fedora
sudo pacman -S android-tools         # Arch
```

The headset must be allowed to talk to a non-root user. Most
distributions' `android-tools` packages ship the udev rule; if
`adb devices` prints the headset as `no permissions`, write one:

```sh
printf 'SUBSYSTEM=="usb", ATTR{idVendor}=="2833", MODE="0660", GROUP="plugdev", TAG+="uaccess"\n' \
  | sudo tee /etc/udev/rules.d/51-oculus.rules
sudo udevadm control --reload-rules && sudo udevadm trigger
sudo usermod -aG plugdev "$USER"     # then log out and in once
adb kill-server
```

(`2833` is the Oculus/Meta USB vendor id.) `unauthorized` is another thing: the headset has not yet been
told to trust this computer — put it on and answer the prompt.

**Install and push.**

1. Turn on **Developer Mode** for the headset in the Meta Horizon phone
   app (this needs a developer account, which Meta grants on request).
2. Connect the headset over USB, put it on and **Allow USB debugging**
   when it asks. `adb devices` on the computer then lists it as
   `device`.
3. Put your own `cardart.zip` — the card pictures, which no package
   carries ([card-art-and-packs.md](card-art-and-packs.md)) — in the
   extracted package's `skin/` beside `original_skin.zip`, and the card
   packs (`Pack-1-DotP-complete.zip` and the others) in a `cardpacks/`
   folder beside it. Then, from the extracted package:

   ```sh
   ./push_to_quest.sh
   ```

   It installs or updates the APK (the game's settings and decks are
   kept), starts the game once when its folders are not there yet so
   that **the game makes them**, then copies `skin/original_skin.zip`,
   `skin/cardart.zip` and the card packs in `cardpacks/` into them
   **through the headset's Download folder**, one zip at a time with
   its size checked, and skips any zip the
   headset already holds byte for byte. For a clean install from
   nothing — the game, its settings, its decks, its saved adventures
   and its zips deleted first, then every step one at a time, with the
   start recorded at the end — run `./quest_fresh_install.sh` instead.
   When the headset holds saved adventures it offers to copy them to
   `adventures-<stamp>` on the computer first, each file's size checked;
   a copy that fails deletes nothing.

   Both scripts read the headset's free space before each zip (it
   needs twice the zip while it is copied, and 100 MB to spare) and
   stop with "out of space" rather than start a copy that cannot
   finish; the headset copies each zip to `<name>.part` and moves it
   over the old one only when it is whole, so a zip that worked is
   never replaced by half a zip. They talk to the one headset `adb
   devices` lists as ready even with a phone or an emulator plugged
   in beside it. They copy the card packs only under the names the
   game reads (`Pack-1-DotP-complete.zip` … `Pack-10-Urza-Block.zip`);
   a browser's second download, `Pack-9-Tempest-Block (1).zip`, is
   named on screen with the name to give it.

   **Why the Download folder** (2026-10-11, the owner's Quest 3): an
   `adb push` straight into the game's folder now fails with *"remote
   fchown failed: Operation not permitted"* — the bytes go over, then
   adb's last step, setting the file's owner, is refused, for a new
   file as much as for one already there. It worked at 0.50.0, so a
   headset update most likely changed it. A copy made on the headset
   (`adb shell cp`) sets no owner and is not refused. Your own faces go
   in `portraits/` and your own tunes in `music/` the same way:

   ```sh
   adb push my_face.png /sdcard/Download/
   adb shell cp /sdcard/Download/my_face.png /sdcard/Android/data/com.b0realis.shandalar/files/portraits/
   ```

   A card back of your own goes the same way into the files folder
   itself, named `card_back.png` (a PNG, JPG or WEBP, upright, 456 x 646
   pixels is best; `docs/player-files.md`, "Your card back"):

   ```sh
   adb push my_back.png /sdcard/Download/
   adb shell cp /sdcard/Download/my_back.png /sdcard/Android/data/com.b0realis.shandalar/files/card_back.png
   ```

   The sixteen faces the game ships are in the APK already and need no
   copy.
4. In the headset, the game is under **Library > Unknown Sources**. The
   first start after a pack is added or changed reads every card picture
   in it once and checks it against the pack's manifest, on a screen
   that says which pack and how far — **minutes on the headset** for
   all nine packs (six on the owner's Quest 3 at 0.50.18, which showed
   only the splash screen meanwhile). Since 0.50.19 the pictures are
   read in one pass through each zip — on a desk Pack 9's check went
   from 9.9 s to 2.4 s; the headset's new figure is still to be
   measured, and its start report has a line per pack with the
   milliseconds. Every later start is quick: the packs are
   sealed — the zip's table and the file itself, where it is and when
   it was written — and the pictures are not read again until the file
   changes; a damaged copy refused after its pictures were read is
   remembered the same way and not read again either (`PackSeal`).

By hand, the same three steps in the same order — install, start the
game once, copy into the folders it made through the Download folder,
one zip at a time (a zip you do not have, such as `cardart.zip`, is
simply passed over; the headset copies each to a `.part` file first, so
a copy cut short never replaces a zip that worked):

```sh
adb install -r Shandalar.apk
adb shell monkey -p com.b0realis.shandalar -c android.intent.category.LAUNCHER 1
adb shell am force-stop com.b0realis.shandalar
F=/sdcard/Android/data/com.b0realis.shandalar/files
T=/sdcard/Download/shandalar-push
adb shell mkdir -p $T
for f in skin/original_skin.zip skin/cardart.zip cardpacks/Pack-*.zip; do
  [ -f "$f" ] || continue
  n=$(basename "$f"); case "$f" in skin/*) d=$F/skin ;; *) d=$F/cardpacks ;; esac
  adb push "$f" "$T/$n" &&
    adb shell "cp '$T/$n' '$d/$n.part' && mv '$d/$n.part' '$d/$n' && rm '$T/$n'"
done
adb shell rm -r $T
```

**The folders must be the game's own.** This is what the first headset
test found: `adb push` into a folder that does not exist makes it, and
`adb shell mkdir` makes one too — as the **shell's** folder,
`drwxrws--- shell ext_data_rw`, and the game (its own Android user,
not of that group) may not enter it. The game then sees an empty corner
— no skin, no cards, no music — and logs one engine error from the
listing that would not open, while the files inside are readable all
along. A folder the game made is `drwxrws--- u0_a21 ext_data_rw` (the
user number varies) and works. So the game makes its four folders at
every start (`AndroidCorner`, from `Lifecycle`, before the autoloads
that read them), with a README in each, and the script starts it once
before pushing. If you made a folder from the shell, either open it up
(`adb shell chmod 775 <folder>`) or delete it (`adb shell rm -rf
<folder>`), start the game once, and push again. Never `adb shell
mkdir` in the corner.

**What the game says.** At every start the game writes its report of
the start into its corner, line by line as it goes, and the file is
the last start's:

```sh
adb pull /sdcard/Android/data/com.b0realis.shandalar/files/start_report.txt
```

```
android: Shandalar 0.40.50, started 2026-09-29 18:10:52
android: corner /storage/emulated/0/Android/data/com.b0realis.shandalar/files
android: skin /storage/.../files/skin: ok, 3 entries (README.txt, cardart.zip, original_skin.zip)
android: cardpacks /storage/.../files/cardpacks: ok, 8 entries (...)
android: portraits /storage/.../files/portraits: ok, 1 entries (README.txt)
android: music /storage/.../files/music: ok, 1 entries (README.txt)
android: tree ready after 4210 ms
android: window <w>x<h>, touchscreen yes, handheld android, pads []
skin pack: mounted /storage/.../files/skin/original_skin.zip (skin, 312 files)
card pack: found /storage/.../cardpacks/Pack-1-DotP-complete.zip (sealed, 40 ms)
android: first InputEventScreenTouch: device 0, finger 1 down at 907,456
android: first InputEventMouseButton: device -1 (mouse emulated from a touch), button 1 down at 907,456
```

`missing` and `NOT LISTABLE` on a folder line name the cure; `sealed`
after a pack is a start that did not read its pictures, `hashed` one
that did, and the milliseconds are what it cost. `card pool: N cards
in M ms (background)` (0.40.53) is the thread that compiled every card
script while the title stood — the title no longer waits for it, nor
for the SGManalink scripts its own script used to pull in; the 0.40.52
report's 9,071 ms to the tree were 3.2 s of engine boot, 1.2 s of
folders and seals and 4.6 s of those two compiles. A press on Magic
Battle, Gauntlet or the Deck Builder made before that line waits on
the title (0.40.54): the button reads `Loading cards…` until the pool
is in and the screen opens that frame — the title keeps drawing, the
press never freezes it. Options and Help open at once. The `first <event
class>` lines say, once per class, how the headset's laser reaches the
game — a touch, a mouse, a pad — which is what the pointer work turns
on; they stop after ten classes. (On the Quest 3 the laser's click is a
touch: `InputEventScreenTouch` from device 0, and the engine's mouse
button emulated from it.)

The same lines go to Android's log, but read that live: `adb logcat -c`,
then `adb logcat -v time -s godot Godot > quest.log` *before* the game
starts, and stop it after. `adb logcat -d` after the fact shows only
what is still in the main log buffer, a ring the headset's shell fills
in minutes — the second headset report lost the whole start that way
and kept the first click. `adb logcat | grep -iE "godot|shandalar"`
shows the shell's side of the app too (the panel, the window's size,
the focus), which the file does not.

**Where the files live.** On Android the game's private `user://` folder
(`/data/data/com.b0realis.shandalar/files`) holds `settings.cfg`, the
decks and the tournament checkpoints — the files the game writes — and
nothing outside the app can write into it. The four folders **you** fill
therefore sit in the app's own corner of the shared storage,
`/sdcard/Android/data/com.b0realis.shandalar/files/`, where a copy
made on the headset (`adb shell cp`, see above) writes and the app reads
without any permission: `cardpacks/`,
`portraits/`, `music/` and `skin/` under it, the desktop play copy's
layout one level down. The `cardpacks_folder`, `portraits_folder` and
`music_folder` keys in `settings.cfg` still move them (`GamePaths`).
Your adventures are saved there too, in `adventures/` — a save an older
version kept in the private folder moves over by itself once, copied
whole and read back before the old one goes — so a computer copies them:

```sh
adb pull /sdcard/Android/data/com.b0realis.shandalar/files/adventures/ quest-adventures
```

(`com.b0realis.shandalar.android` on an Android phone or tablet.) One
adventure travels more simply as one file: **Save / Load → Export** on
the headset writes it to Downloads, and **Import** on the other device,
or on the headset, takes it in.

Options has no "Forget my zips" on the headset (that button is the browser
build's): what you pushed is yours to remove with `adb shell rm`.
Uninstalling the app removes both folders, the adventures with them:
export the ones you want to keep first.

The on-screen keyboard opens for a name or a search field. The headset's
Android back gesture is Escape. The three handheld defaults above apply
(the word is `android`). Not hardware-validated: this is a local test
package, built and signed on the developer's machine (the signing key is
never in the repository) and not reviewed by any store.

## Build and validation

Package verified Linux x86-64 exports with `--platform steam-deck`, Linux
ARM64 exports with `--platform arkos-rk3326-experimental`, and the signed
APK of `./build_release.sh --quest` with `--platform meta-quest`, using
`tools/package_release.py` as described in [release-builds.md](release-builds.md).
The existing Linux and Raspberry Pi export presets supply the first two
payloads; the `Android Quest` preset (one arm64 APK on the prebuilt
template, no gradle build, `package/unique_name` `com.b0realis.shandalar`)
the third — the release keystore and its password live in
`../shandalar-build/keys/release.env` as `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`,
`_USER` and `_PASSWORD`, outside the repository, and the editor settings
name a JDK 17 and an Android SDK with build-tools. No different engine
version or separate game fork is needed. Run the package and
handheld-launcher tests before distributing them. Verify ZIP checksums,
then from the extracted versioned directory run `sha256sum -c SHA256SUMS`.
Launcher simulation tests are not substitutes for target-hardware testing.

Integration references:

- [PortMaster porting guide](https://portmaster.games/porting.html)
- [WestonPack Godot 4 integration](https://github.com/binarycounter/Westonpack/wiki/Godot-4-Example)
- [PortMaster input mapping](https://portmaster.games/gptokeyb-documentation.html)
- [SDL controller allowlist](https://wiki.libsdl.org/SDL3/SDL_HINT_GAMECONTROLLER_IGNORE_DEVICES_EXCEPT)
- [Steam Deck development](https://partner.steamgames.com/doc/steamdeck)
