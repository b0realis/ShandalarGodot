extends GutHookScript
## The suite's calendar: a day in no season, so a card back is the skin's
## (or the plain one) on whatever day the suite runs. A test about the
## seasons sets [member GameSkin.season_date] itself and puts this back.

const NEUTRAL_DAY := {"month": 6, "day": 15}


func run() -> void:
	GameSkin.season_date = NEUTRAL_DAY.duplicate()
	# THE SUITE'S CLOCK IS UTC, as CI's is: a duel's day and hour are shown
	# on the player's own clock ([LocalClock]), and a test that reads them
	# off a screen says the same on a desk east or west of Greenwich. A
	# test about the clock sets [member LocalClock.fixed_bias] itself and
	# puts this back.
	LocalClock.fixed_bias = 0
	# FRAME TIME IS REAL TIME in a test run (0.60.0): headless Godot
	# smooths the frame delta, and after a stretch of slow frames — a
	# loaded shard — fast frames count longer than they took, so a 0.4 s
	# timer could fire after 0.18 s and a test racing a wall-clock guard
	# lost (test_c13_G1_board, once in a gate).
	OS.delta_smoothing = false
	# The suite runs with no 1997 skin where CI runs it: the title's
	# notice of that stays out of every other test's way (the test of the
	# notice switches it on for itself).
	MainScreen.skin_warning = false
	# NO DOWNLOADS IN TESTS, EVER (the owner, 2026-11-23): the card pack
	# builder's real transport refuses to open anything in the suite; its
	# tests use a stand-in, and one that reached for the real one by
	# mistake fails at once instead of asking Scryfall.
	PackTransport.network_allowed = false
	# Every Deck Builder of the suite opens with nothing filtered, whatever
	# the one before it was left at (issue #32's memory; its own tests
	# switch it on).
	DeckBuilderScreen.remembers_filters = false
