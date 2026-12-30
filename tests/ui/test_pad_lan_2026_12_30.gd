extends GameTest
## THE CONTROLLER AT AN SGMANALINK TABLE (campaign 2026-12-30): the seat's own
## screen ([SgDuelView]) asks the referee for everything and knows no spell's
## effects by its slots; the pointer goes to the answers there all the same
## ([PadTable]).

const Fixture := preload("res://tests/support/c1218o_oport_fixture.gd")

var fx: Fixture
var layer: Node
var referee: SgPracticeMatch
var revision := 1
var refusals: Array = []
var _saved := {}


func before_each() -> void:
	super.before_each()
	fx = Fixture.new(self)
	fx.save()
	layer = get_tree().root.get_node_or_null("PadControls")
	layer._mouse_at = Vector2.INF
	for key in [PadControls.KEY, PadControls.JUMP_KEY]:
		_saved[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
	Settings.clear_value(PadControls.JUMP_KEY)
	Settings.set_value("hand_style", "fan")
	layer.choose(PadControls.ON)
	referee = SgPracticeMatch.new(42)
	referee.game = g
	revision = 1
	refusals.clear()
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())


func after_each() -> void:
	layer._last_click_ms = -1000000
	layer.flush()
	for key: String in _saved:
		if _saved[key] == null: Settings.clear_value(key)
		else: Settings.set_value(key, _saved[key])
	layer.set_active(false)
	layer.apply_settings()
	referee = null
	g = null
	await fx.restore()


func _room() -> Dictionary:
	return {"id": "r1", "name": "Pad", "seat": 0, "names": ["Azure Fox", "Amber Owl"],
		"revision": revision, "ready": [true, true], "connected": [true, true],
		"game": referee.view(0), "deck_names": referee.deck_names.duplicate(), "deck": {}}


func _act(action: Dictionary, screen: SgDuelView) -> void:
	var error := referee.act(0, action)
	if error.is_empty(): revision += 1
	else: refusals.append(error)
	screen.present.call_deferred(_room(), true, false)


func _press_a() -> void:
	for pressed in [true, false]:
		var jb := InputEventJoypadButton.new()
		jb.button_index = JOY_BUTTON_A
		jb.pressed = pressed
		Input.parse_input_event(jb)
		Input.flush_buffered_events()
		layer.flush()
	await wait_seconds(0.5)


func _at(screen: SgDuelView) -> String:
	var here: Control = layer._listener(layer._hovered())
	var face: MiniCard = PadTable._face(here)
	if face != null: return face.instance.data.card_name
	for pid in 2:
		if here == screen._life_buttons[pid]: return ["me", "them"][pid]
	return (here as Button).text if here is Button else str(here)


func test_a_bolt_and_a_growth_across_the_network() -> void:
	put_battlefield(0, "Mountain")
	put_battlefield(0, "Forest")
	put_battlefield(0, "Grizzly Bears")
	put_battlefield(1, "Hill Giant")
	give_hand(0, "Lightning Bolt")
	give_hand(0, "Giant Growth")
	give_hand(0, "Terror")
	advance_to_step(Mtg.Step.MAIN1)
	var screen := SgDuelView.new()
	screen.stops.from_masks(PackedInt32Array([255, 255, 255, 255]))
	fx.host(screen)
	screen.action_requested.connect(_act.bind(screen))
	screen.present(_room(), true, false)
	await wait_process_frames(4)
	for case: Array in [["Lightning Bolt", "them"], ["Giant Growth", "Grizzly Bears"], ["Terror", "Hill Giant"]]:
		var card: MiniCard = null
		for node in screen.find_children("*", "", true, false):
			if node is MiniCard and (node as MiniCard).instance != null and node.is_visible_in_tree() \
					and (node as MiniCard).instance.data.card_name == case[0]:
				card = node
		assert_not_null(card, case[0])
		assert_true(layer.point_at(card))
		layer.flush()
		await wait_process_frames(2)
		await _press_a()
		assert_eq(screen.mode, DuelScreen.Mode.TARGETING, "control: %s asks" % case[0])
		assert_eq(_at(screen), case[1], case[0])
		screen._on_escape()
		await wait_seconds(0.2)
		assert_eq(_at(screen), case[0], "back on it")
	assert_eq(refusals, [])
