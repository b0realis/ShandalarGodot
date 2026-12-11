extends GameTest
## THE fread SWITCHES BY RUNG (AI campaign 2026-12-11; Deck Lab, seed 1211,
## modern rules with mana burn — the numbers are in the switches' own docs
## and docs/ai-difficulty.md). Each is a named knob, so a sweep can still
## turn it on or off at any rung.


func test_the_extra_turn_is_priced_from_the_magician_up() -> void:
	# R3: Walk Skies against the five starters, 400 games a pairing an arm:
	# Magician 8 games flipped to a win against 1, Sorcerer 7 against 3
	# (a second seed below); the Wizard's Time Warp was never cast without it.
	assert_false(AiProfile.apprentice().prices_extra_turns)
	assert_true(AiProfile.magician().prices_extra_turns)
	assert_true(AiProfile.sorcerer().prices_extra_turns)
	assert_true(AiProfile.wizard().prices_extra_turns)


func test_the_doomed_block_ships_off() -> void:
	# R2: a wash at the Wizard (8 flips to a win against 9 over 2000 games).
	for profile in [AiProfile.apprentice(), AiProfile.magician(),
			AiProfile.sorcerer(), AiProfile.wizard()]:
		assert_false(profile.spends_their_mana, profile.profile_name)


func test_the_shown_answer_hedges_ship_off() -> void:
	# R1: a wash at the Sorcerer and the Wizard (reads: 6 flips to a win
	# against 3 over 2400 games).
	for profile in [AiProfile.apprentice(), AiProfile.magician(),
			AiProfile.sorcerer(), AiProfile.wizard()]:
		assert_false(profile.reads_shown_answers, profile.profile_name)
		assert_false(profile.holds_for_shown_answers, profile.profile_name)


func test_a_bare_profile_is_the_null_of_all_four() -> void:
	var bare := AiProfile.new()
	assert_false(bare.prices_extra_turns)
	assert_false(bare.spends_their_mana)
	assert_false(bare.reads_shown_answers)
	assert_false(bare.holds_for_shown_answers)
