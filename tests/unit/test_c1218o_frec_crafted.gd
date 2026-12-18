extends GutTest
## A CRAFTED RECORD COSTS THE VALIDATOR WHAT ITS SIZE COSTS (the bug-fix
## campaign 2026-12-18, hrec-5). Open MPN… checks a file from anywhere
## strictly ([method MpnValidator.validate_bytes]); its stack check looked
## every handle up in a list, so each line of a 4,096-item stack cost
## 4,096 × 4,096 steps (109 ms a line, about 24 s for a 32 MiB file), and a
## combat of 4,096 attackers was looked through again on every later state
## that removed a handle. Both are measured against the game's own reader
## on the same bytes ([method MpnCodec.parse_bytes], linear): the
## validator does more per line, but never by a factor that grows with the
## stack or the combat. Each figure is the best of three runs, so a busy
## machine slows both sides alike.

const Limits := preload("res://tests/unit/test_c1218o_frec_limits.gd")
const PLAYER := '{"life":20,"poison":0,"hand":7,"library":53,"mana":{}}'


## Milliseconds (best of three) for the reader and the validator on
## [param bytes]; the validator must find nothing wrong.
func _costs(bytes: PackedByteArray) -> Array:
	var reader := 1 << 30
	var strict := 1 << 30
	for attempt in 3:
		var t0 := Time.get_ticks_usec()
		var read := MpnCodec.parse_bytes(bytes)
		var t1 := Time.get_ticks_usec()
		var checked := MpnValidator.validate_bytes(bytes)
		var t2 := Time.get_ticks_usec()
		assert_eq(String(read.error), "")
		assert_true(bool(checked.ok), MpnValidator.describe(checked))
		reader = mini(reader, t1 - t0)
		strict = mini(strict, t2 - t1)
	return [reader / 1000.0, strict / 1000.0]


func test_a_stack_of_4096_items_a_line_is_checked_in_linear_time() -> void:
	var items := PackedStringArray()
	for n in range(1, 4097):
		items.append('{"id":"s%d","name":"Shock","targets":[{"player":"P2"}]}' % n)
	var events: Array = []
	for line in 10:
		events.append('state {"stack":[%s]}' % ",".join(items))
	var costs := _costs(Limits.record([], events).to_utf8_buffer())
	gut.p("4,096-item stacks, 10 lines: reader %.0f ms, validator %.0f ms" % costs)
	# Measured on the desk before the fix: 174 ms against 1,003 ms (5.8×);
	# a realistic 17.8 MB record: 2,118 ms against 3,741 ms (1.8×).
	assert_lt(costs[1], costs[0] * 4.0, "the validator within a few times the reader")


func test_a_long_combat_is_not_looked_through_on_every_removal() -> void:
	var rows := PackedStringArray()
	var attackers := PackedStringArray()
	for n in range(2, 4098):
		rows.append(Limits.BEAR.replace('"o1"', '"o%d"' % n))
		attackers.append('"o%d"' % n)
	var events: Array = ['state {"objects":[%s],"combat":{"attackers":[%s],"blocks":[]}}' % [",".join(rows), ",".join(attackers)]]
	# Two thousand small states that each remove one handle (a handle
	# that is not on the table: a warning, which does not fail a file).
	for n in 2000:
		events.append('state {"removed":["o%d"]}' % (100000 + n))
	var costs := _costs(Limits.record([], events).to_utf8_buffer())
	gut.p("a 4,096-attacker combat and 2,000 removals: reader %.0f ms, validator %.0f ms" % costs)
	assert_lt(costs[1], costs[0] * 4.0, "the validator within a few times the reader")
