extends RefCounted
## THE UPRIGHT TABLE'S TEST FIXTURE (campaign 2026-12-18, oport): a duel
## screen in the test window, the window turned to a phone's or a tablet's
## shape, the switch set, and the measures the upright tests share. The
## screen sits on a full-rect table over the runner's own panel, so it
## takes the window's canvas exactly as a duel opened by the game does.

## The shapes the brief names: two phones, a large phone, an upright tablet.
const SIZES: Array[Vector2i] = [Vector2i(720, 1280), Vector2i(720, 1560),
	Vector2i(1080, 1920), Vector2i(1200, 1920)]
const SIDEWAYS := Vector2i(1280, 800)

## The board the 2026-12-15 pictures used: six lands and three creatures a
## side (your Craw Wurm tapped), a hand of six, the opponent's of five.
const MINE := ["Forest", "Forest", "Forest", "Mountain", "Mountain", "Mountain",
	"Grizzly Bears", "Craw Wurm", "Llanowar Elves"]
const HAND := ["Lightning Bolt", "Giant Growth", "Fireball", "Shivan Dragon", "Forest", "Kird Ape"]
const THEIRS := ["Swamp", "Swamp", "Swamp", "Island", "Island", "Island",
	"Scathe Zombies", "Air Elemental", "Sengir Vampire"]
const THEIR_HAND := ["Terror", "Counterspell", "Swamp", "Unsummon", "Island"]

## The keys a test may write, restored after it.
const KEYS := [UprightMode.KEY, "hand_style", "hand_stack_pos", "hand_stack_pos_upright",
	"opp_hand_stack_pos", "opp_hand_stack_pos_upright", CombatWindow.POS_SETTING,
	CombatWindow.POS_SETTING + "_upright", DuelLog.POS_SETTING, DuelLog.POS_SETTING + "_upright",
	DuelScreenOptions.UI_SCALE_KEY]

var test: GutTest
var screen: DuelScreen = null
var stage: CanvasLayer = null
var _saved := {}
var _window_size := Vector2i.ZERO


func _init(owner: GutTest) -> void:
	test = owner


func save() -> void:
	for key in KEYS:
		_saved[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
		Settings.clear_value(key)
	_window_size = test.get_window().size


func restore() -> void:
	if screen != null and is_instance_valid(screen):
		screen.queue_free()
		screen = null
	if stage != null and is_instance_valid(stage):
		stage.queue_free()
		stage = null
	for key in KEYS:
		if _saved.get(key) == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _saved[key])
	# A duel that leaves lets the canvas go after UprightMode.RELEASE_WAIT
	# (2026-12-18, hfan): wait that out here, so the release lands in this
	# test and never resets the canvas of the next file's test.
	await test.get_tree().create_timer(UprightMode.RELEASE_WAIT + 0.05).timeout
	var window := test.get_window()
	window.size = _window_size
	window.content_scale_size = UprightMode.LANDSCAPE
	await test.wait_process_frames(2)


## Switch the upright table on (or off).
func switch(on: bool) -> void:
	UprightMode.set_mode(UprightMode.WHEN_UPRIGHT if on else UprightMode.OFF)


## Hold the device so the window is [param size].
func turn(size: Vector2i) -> void:
	test.get_window().size = size
	await test.wait_process_frames(3)


## The board of the 2026-12-15 pictures.
static func board() -> DuelPosition:
	var p := DuelPosition.new()
	for n in MINE:
		p.add(0, DuelPosition.TABLE, n)
	for n in HAND:
		p.add(0, DuelPosition.HAND, n)
	for n in THEIRS:
		p.add(1, DuelPosition.TABLE, n)
	for n in THEIR_HAND:
		p.add(1, DuelPosition.HAND, n)
	p.set_tapped(0, 7, true)   # the Craw Wurm
	p.active_player = 0
	p.step = Mtg.Step.MAIN1
	return p


## A duel against the computer on [param position] (the pictures' board
## without one), opened in the window as it now is.
func open(position: DuelPosition = null, config: DuelConfig = null, private_hotseat := false) -> DuelScreen:
	if position == null:
		position = board()
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	var base := config if config != null else DuelConfig.vs_ai_default(AiProfile.wizard())
	screen.config = base.for_test(position, 6060)
	screen.config.pace = 1000.0
	screen.config.hotseat_privacy = private_hotseat
	stage = CanvasLayer.new()
	stage.layer = 200
	test.add_child(stage)
	var table := Control.new()
	table.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(table)
	table.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await test.wait_process_frames(3)
	for pid in 2:
		for inst in screen.game.players[pid].battlefield:
			inst.summoning_sick = false
	screen._refresh()
	await test.wait_process_frames(2)
	return screen


## The canvas the screen lays out on, in its own units.
func canvas() -> Vector2:
	return screen.size


## How many screen pixels one canvas unit is drawn at.
func pixels_per_unit() -> float:
	return float(test.get_window().size.x) / maxf(screen.size.x, 1.0)


## The rect of [param node] as drawn (its scale and turn taken in), in
## canvas units: the box round its four corners.
static func drawn(node: Control) -> Rect2:
	var xf := node.get_global_transform()
	var box := Rect2(xf * Vector2.ZERO, Vector2.ZERO)
	for corner in [Vector2(node.size.x, 0), node.size, Vector2(0, node.size.y)]:
		box = box.expand(xf * corner)
	return box


## The pieces of the upright table that must neither leave the canvas nor
## lie over one another: name -> drawn rect.
func pieces() -> Dictionary:
	var s := screen
	var out := {}
	out["their life"] = drawn(s._life_buttons[1])
	out["their piles"] = drawn(s._deck_stacks[1].get_parent())
	out["their territory"] = drawn(s._half_rows[1].get_parent())
	out["your territory"] = drawn(s._half_rows[0].get_parent())
	if s._hand_rows[1] is FanHand:
		out["your hand"] = drawn(s._hand_rows[1])
	out["Situation Bar"] = drawn(s._situation_bar)
	out["your life"] = drawn(s._life_buttons[0])
	out["your piles"] = drawn(s._deck_stacks[0].get_parent())
	if s._upright != null and s._upright._pools[0] != null:
		out["your mana pool"] = drawn(s._upright._pools[0])
	var i := 0
	for b in [s._arrange_button, s._expand_button, s._log_button, s._screen_options_button,
			s._no_auto_tap_button, s._effect_cards_button]:
		if b != null:
			out["option %d" % i] = drawn(b)
		i += 1
	return out


## Every pair of [method pieces] that overlap, and every piece outside the
## canvas, as words (empty: none).
func faults() -> PackedStringArray:
	var out := PackedStringArray()
	var all := pieces()
	var area := Rect2(Vector2.ZERO, canvas()).grow(0.5)
	var names := all.keys()
	for name in names:
		var r: Rect2 = all[name]
		if not area.encloses(r):
			out.append("%s %s leaves the canvas %s" % [name, r, canvas()])
	for a in names.size():
		for b in range(a + 1, names.size()):
			var ra: Rect2 = all[names[a]]
			var rb: Rect2 = all[names[b]]
			if ra.grow(-0.5).intersects(rb.grow(-0.5)):
				out.append("%s %s lies over %s %s" % [names[a], ra, names[b], rb])
	return out


## Point at [param at] (canvas units) and press there with the left button.
func click(at: Vector2) -> void:
	point(at)
	for down in [true, false]:
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = down
		press.position = at
		press.global_position = at
		test.get_viewport().push_input(press, true)
	await test.get_tree().process_frame


func point(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	test.get_viewport().push_input(motion, true)


## Is [param control] the one a finger at its centre lands on?
func reachable(control: Control) -> bool:
	var at := drawn(control).get_center()
	point(at)
	var hovered := test.get_viewport().gui_get_hovered_control()
	return hovered == control or (hovered != null and control.is_ancestor_of(hovered))


## The small card that shows [param inst] on the table, in a hand or in a
## window, or null.
func widget(inst: CardInstance) -> MiniCard:
	for node in screen.find_children("*", "", true, false):
		var card := node as MiniCard
		if card != null and card.instance == inst and card.is_visible_in_tree():
			return card
	return null


## A finger on [param control]'s centre, as drawn.
func tap(control: Control) -> void:
	await click(drawn(control).get_center())
	await test.wait_process_frames(1)


## The computer takes its turns until [param done] says so, or a bound.
func drive(done: Callable, bound := 60) -> void:
	for _i in bound:
		if bool(done.call()):
			return
		screen._ai_step()
		screen._refresh()
		await test.get_tree().process_frame



## Host an already built screen (a LAN seat's) on the test's table, as
## [method open] hosts a duel.
func host(view: DuelScreen) -> void:
	screen = view
	stage = CanvasLayer.new()
	stage.layer = 200
	test.add_child(stage)
	var table := Control.new()
	table.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(table)
	table.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
