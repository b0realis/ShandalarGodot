extends GameTest
## THE DOOM ANSWER BY RUNG (AI campaign 2026-12-10, fdoom;
## [member AiProfile.answers_dooms]). Measured in the Deck Lab (seed 1210,
## modern rules with mana burn): on at the Magician, the Sorcerer and the
## Wizard. The Apprentice holds no instants and never responds, so the
## switch would do nothing there and stays off. The Lab knob reads it by
## name, so a sweep can still null it at every rung.


func test_the_presets() -> void:
	assert_false(AiProfile.apprentice().answers_dooms, "the Apprentice never responds")
	assert_true(AiProfile.magician().answers_dooms)
	assert_true(AiProfile.sorcerer().answers_dooms)
	assert_true(AiProfile.wizard().answers_dooms)
	assert_false(AiProfile.new().answers_dooms, "a bare profile is the null")


func test_the_lab_can_null_it() -> void:
	var profile := AiProfile.wizard()
	assert_eq(profile.apply_overrides("answers_dooms=off"), "")
	assert_false(profile.answers_dooms)


func test_the_apprentice_has_no_response_layer() -> void:
	# Why it stays off there: the arm lives in the responder, which a rung
	# that holds no instants never reaches.
	assert_false(AiProfile.apprentice().holds_instants)
