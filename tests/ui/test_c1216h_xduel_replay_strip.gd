extends GutTest
## A REPLAY'S STRIP UNDER THE LARGE CARD (the bug campaign of 2026-12-16,
## hshell-5; [MpnDuelTable]).
##
## A replay's table hides the strip's buttons, whose actions it strips — but
## the Don't auto tap marks button stood there alone, did nothing on the
## replay's table, and flipped the player's saved `Don't auto tap` marks
## switch (its own toggle writes the setting). Pinned here: it is hidden
## with the others, and every strip button of a replay is.


func test_the_replay_table_hides_the_dont_auto_tap_button() -> void:
	var before := NoAutoTapMark.shown()
	var table: MpnDuelTable = MpnDuelTable.new()
	add_child_autofree(table)
	await get_tree().process_frame
	assert_not_null(table._no_auto_tap_button, "control: the strip was built")
	assert_false(table._no_auto_tap_button.visible, "hidden like Arrange, the log and the effect cards")
	assert_eq(NoAutoTapMark.shown(), before, "and the player's switch is as it was")


## The Log button excepted (campaign 2026-12-17, the owner's pick): it
## opens the duel's log window over the replay, a way of looking that
## writes nothing.
func test_no_strip_button_but_the_log_stands_on_a_replays_table() -> void:
	var table: MpnDuelTable = MpnDuelTable.new()
	add_child_autofree(table)
	await get_tree().process_frame
	for button: Control in [table._arrange_button, table._expand_button,
			table._screen_options_button, table._no_auto_tap_button, table._effect_cards_button]:
		if button != null:
			assert_false(button.visible, "%s is hidden in a replay" % button.name)
	assert_true(table._log_button.visible, "the duel's Log button")
