extends GameTest
## THE DUEL LOG WINDOW AND duel_log.txt NAME A CARD AS THE VIEWER MAY SEE IT
## (bug campaign 2026-12-16, xface) — at a table against the computer and at
## a private hotseat. The engine words each line for its audiences by the
## object (`MtgGame.log_name`); the screen shows each viewer its line
## (`DuelScreen._log_shown`, the window and the running file alike). The
## computer's masked Craw Wurm is `a face-down creature` to the player; the
## player's own open Craw Wurm beside it keeps its name — the text redaction
## renamed it (`A face-down creature gets 1 +1/+1 counter(s)` about the
## player's own card). A masked creature that leaves the battlefield is
## revealed to both (CR 708.9).

var screen: DuelScreen


func after_each() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _open(config: DuelConfig) -> void:
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	g = screen.game


func _vs_ai() -> DuelConfig:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 1000.0
	config.rng_seed = 121604
	return config


func _hotseat() -> DuelConfig:
	var config := DuelConfig.hotseat_default()
	config.rng_seed = 121605
	config.hotseat_privacy = true
	return config


func _mask(pid: int, card_name: String) -> CardInstance:
	var card := give_hand(pid, card_name)
	g.put_from_hand_face_down(card, pid)
	assert_true(card.face_down and card.zone == Mtg.Zone.BATTLEFIELD, "control: it lies face down")
	return card


## Every line from [param from] as the screen shows it.
func _shown(from: int) -> String:
	var out := PackedStringArray()
	for i in range(from, g.log_lines.size()):
		out.append(String(screen._log_shown(i, g.log_lines[i], g.log_meta[i])[0]))
	return "\n".join(out)


func _check_table() -> void:
	var masked := _mask(1, "Craw Wurm")
	var open := put_battlefield(0, "Craw Wurm")
	var at := g.log_lines.size()
	g.add_counters(open, "+1/+1", 1)
	g.add_counters(masked, "+1/+1", 1)
	var said := _shown(at)
	assert_true(said.contains("Craw Wurm gets 1 +1/+1 counter(s) (now 1)"), "the open card keeps its name: %s" % said)
	assert_true(said.contains("A face-down creature gets 1 +1/+1 counter(s) (now 1)"), "the mask has none: %s" % said)
	at = g.log_lines.size()
	g.return_to_hand(masked)
	said = _shown(at)
	assert_true(said.contains("A face-down creature is revealed: Craw Wurm"), "revealed as it leaves (CR 708.9): %s" % said)


func test_against_the_computer() -> void:
	await _open(_vs_ai())
	assert_false(screen._sees_private_log(1), "control: the computer's secrets are hidden")
	_check_table()


func test_at_a_private_hotseat() -> void:
	await _open(_hotseat())
	assert_true(screen.config.private_hotseat(), "control: a private hotseat")
	_check_table()


func test_the_window_and_the_file_read_alike() -> void:
	await _open(_vs_ai())
	screen._open_duel_log()
	var masked := _mask(1, "Craw Wurm")
	var open := put_battlefield(0, "Craw Wurm")
	g.add_counters(open, "+1/+1", 1)
	g.add_counters(masked, "+1/+1", 1)
	var body := screen._duel_log.text()
	assert_true(body.contains("Craw Wurm gets 1 +1/+1 counter(s) (now 1)"), body)
	assert_true(body.contains("A face-down creature gets 1 +1/+1 counter(s) (now 1)"), body)
