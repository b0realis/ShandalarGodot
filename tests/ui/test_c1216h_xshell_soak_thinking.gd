extends GameTest
## THE SOAK KEEPS ITS HANDS OFF WHILE THE COMPUTER THINKS (bug campaign
## 2026-12-16, hshell-4; tools/duel_soak.gd).
##
## Under Xvfb, where `tools/duel_soak.sh` runs, the computer decides on a
## thread of its own ([ThinkGate]) and the duel screen fences the input
## while it does. The soak's [code]HumanClicker[/code] goes round the input:
## every tick it read the game and called the screen's handlers, so while
## the decision's thread owned the game the soak read and changed it from
## the main thread too (a hunt probe saw five actions in one duel). Now the
## clicker and the soak's stall reading both wait while
## [method DuelScreen.thinking]; the stall clock runs on.

const SOAK := preload("res://tools/duel_soak.gd")

var screen: DuelScreen
var _settings_before: Variant = null


func before_each() -> void:
	_settings_before = SOAK.snapshot_settings()


## Seat 0's own first main phase with priority and a Forest in hand,
## against the computer, which does not move on its own in a test.
func _open() -> void:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 1000.0
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	screen.stops.clear_all()
	g = screen.game
	g._probing = true
	for p in g.players:
		p.hand.clear()
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.priority_player = 0
	g._probing = false
	screen._toss_active = false


func after_each() -> void:
	if screen != null and is_instance_valid(screen):
		screen._thinking = false
	g = null
	await get_tree().process_frame
	SOAK.restore_settings(_settings_before)


func test_the_clicker_does_nothing_while_the_computer_thinks() -> void:
	await _open()
	var forest := give_hand(0, "Forest")
	var clicker = SOAK.HumanClicker.new(screen, 7)
	# The screen's own reading of a decision running on its thread.
	screen._thinking = true
	assert_true(screen.thinking())
	for _i in 30:
		clicker.tick()
	assert_eq(clicker.clicks, 0, "not one click while the game is the computer's")
	assert_true(clicker.doors.is_empty(), "no door taken")
	assert_eq(forest.zone, Mtg.Zone.HAND, "nothing played")
	assert_eq(g.priority_player, 0, "nothing passed")
	screen._thinking = false
	for _i in 30:
		if forest.zone != Mtg.Zone.HAND:
			break
		clicker.tick()
	assert_gt(clicker.clicks, 0, "control: the thought over, it plays on")
	assert_eq(forest.zone, Mtg.Zone.BATTLEFIELD, "control: the land it would have played")


## [code]computer_thinking[/code] called by name: the soak is a script
## without a class name.
func _soak_thinking(node: Node) -> bool:
	var soak: Script = SOAK
	return soak.call("computer_thinking", node) == true


func test_the_soak_reads_the_screens_thinking() -> void:
	await _open()
	assert_false(_soak_thinking(screen), "no decision running")
	screen._thinking = true
	assert_true(_soak_thinking(screen), "a decision on its own thread")
	screen._thinking = false
	assert_false(_soak_thinking(null))
	var plain := Node.new()
	assert_false(_soak_thinking(plain), "a screen without threads never thinks")
	plain.free()


## The soak's per-frame step is a SceneTree's own `_process`, which a test
## cannot run without starting a second tree; so its order is read: the
## thinking check comes before the game is read for the stall signature
## and before the clicker's tick.
func test_the_soaks_frame_asks_before_it_reads_the_game() -> void:
	var source := FileAccess.get_file_as_string("res://tools/duel_soak.gd")
	var start := source.find("func _process(")
	var end := source.find("\nfunc ", start + 1)
	assert_gt(start, -1)
	var body := source.substr(start, end - start)
	var asked := body.find("computer_thinking(")
	assert_gt(asked, -1, "the frame asks whether the computer thinks")
	assert_lt(asked, body.find("_signature()"), "before it reads the game")
	assert_lt(asked, body.find("_clicker.tick()"), "before it clicks")
