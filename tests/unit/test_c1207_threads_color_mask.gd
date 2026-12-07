extends GutTest
## THE COLOR MEMO OF A SHARED COST (threads hunt T2, campaign 2026-12-07).
## A card's [ManaCost] is its [CardData]'s, one object for every game and
## thread of the process, and [method ManaCost.color_mask] memoises into
## it. The memo was filled in place — 0 first, the colors OR-ed in after —
## so the Deck Lab's threads, building the same decks at once, read 0 or
## part of the colors (a Lightning Bolt born colorless keeps that color off
## the battlefield), and two threads OR-ing at once could leave the memo
## short for good: 5,726 wrong reads of 24,000 and 3 memos left wrong in
## 3,000 rounds on the old code. Now the mask is built in a local and
## published whole: a thread reads -1 and builds its own, or the whole mask.

const THREADS := 8
const ROUNDS := 600
const GOLD := Mtg.ManaColor.W | Mtg.ManaColor.U | Mtg.ManaColor.B | Mtg.ManaColor.R | Mtg.ManaColor.G


## One thread: spin to the shared start time, then read the mask.
func _read(start_at: int, cost: ManaCost) -> int:
	while Time.get_ticks_usec() < start_at:
		pass
	return cost.color_mask()


func test_eight_threads_read_one_cold_gold_cost() -> void:
	var cost := ManaCost.parse("{W}{U}{B}{R}{G}")
	assert_eq(cost.color_mask(), GOLD, "all five colors")
	var wrong := 0
	var answers := {}
	var kept_wrong := 0
	for r in ROUNDS:
		cost._color_mask = -1   # cold again: the first read of a fresh pool
		var start_at := Time.get_ticks_usec() + 2000
		var threads: Array[Thread] = []
		for t in THREADS:
			var thread := Thread.new()
			thread.start(_read.bind(start_at, cost))
			threads.append(thread)
		for thread in threads:
			var got := int(thread.wait_to_finish())
			if got != GOLD:
				wrong += 1
				answers[got] = int(answers.get(got, 0)) + 1
		if cost._color_mask != GOLD:
			kept_wrong += 1
	assert_eq(wrong, 0, "no thread reads 0 or part of the colors (%s)" % [answers])
	assert_eq(kept_wrong, 0, "and the memo is the whole mask after every round")


func test_the_memo_is_the_mask_of_every_kind_of_cost() -> void:
	for pair: Array in [["", 0], ["{3}", 0], ["{C}", 0], ["{X}{R}", Mtg.ManaColor.R],
			["{2}{C}{U}", Mtg.ManaColor.U], ["{W}{W}{B}", Mtg.ManaColor.W | Mtg.ManaColor.B]]:
		var cost := ManaCost.parse(String(pair[0]))
		assert_eq(cost._color_mask, -1, "%s: cold as parsed" % pair[0])
		assert_eq(cost.color_mask(), int(pair[1]), String(pair[0]))
		assert_eq(cost._color_mask, int(pair[1]), "%s: kept" % pair[0])
		assert_eq(cost.color_mask(), int(pair[1]), "%s: read again" % pair[0])
