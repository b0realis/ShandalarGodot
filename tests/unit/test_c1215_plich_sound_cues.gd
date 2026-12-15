extends GameTest
## THE EIGHT SOUND CUES OF 2026-12-15 (the duel-screen campaign, the owner's
## pick: all eight) — each from the engine event at the moment the 1997
## program plays it, and not otherwise. [DuelAudio]'s class doc has the
## program's call sites; the cue map is a pure function of one event, so
## nothing here needs a screen or an audio device.
##
##   Regen.wav    a creature is actually regenerated (never the shield bought)
##   Control.wav  control is taken (never when it goes back)
##   Fastfx.wav   every activated ability that is not a mana tap
##   Counter.wav  a counter put on a card (never one taken off)
##   Destroy.wav  a creature removed from the game; a graveyard emptied
##   Changec.wav  a color changed
##   Changet.wav  a text changed
##   Shuffle.wav  every shuffle of the duel (the opening one is the screen's)

const B := Mtg.ManaColor.B
const U := Mtg.ManaColor.U
const R := Mtg.ManaColor.R
const W := Mtg.ManaColor.W
const G := Mtg.ManaColor.G
const C := Mtg.ManaColor.C

## Every event the game announced, and the cue each one is worth.
var events: Array[GameEvent] = []
var heard: Array[String] = []


func before_each() -> void:
	super.before_each()
	events.clear()
	heard.clear()
	g.event_occurred.connect(_hear)


func _hear(event: GameEvent) -> void:
	events.append(event)
	var cue := DuelAudio.cue_for(event)
	if cue != "":
		heard.append(cue)


func _count(cue: String) -> int:
	return heard.count(cue)


func _of(type: int) -> Array[GameEvent]:
	var out: Array[GameEvent] = []
	for event in events:
		if event.type == type:
			out.append(event)
	return out


func _cue(type: int, data: Dictionary = {}) -> String:
	return DuelAudio.cue_for(GameEvent.new(type, data))


# ===================================================== 1. regenerate ==

func test_a_regeneration_sounds_as_the_creature_is_saved_not_as_the_shield_is_bought() -> void:
	var skeletons := put_battlefield(0, "Drudge Skeletons")
	add_mana(0, B)
	assert_ok(g.activate_ability(0, skeletons, 0, []))
	resolve_stack()
	assert_eq(skeletons.regeneration_shields, 1, "the shield is bought")
	assert_eq(_count("sfx_regen"), 0, "buying the shield is not regenerating")
	g.destroy(skeletons)
	assert_eq(skeletons.zone, Mtg.Zone.BATTLEFIELD, "saved")
	assert_eq(_count("sfx_regen"), 1, "Regen.wav, the instant it is saved")
	assert_eq(_of(Mtg.EventType.REGENERATED).size(), 1)


func test_a_shield_never_used_and_a_creature_never_saved_are_silent() -> void:
	var skeletons := put_battlefield(0, "Drudge Skeletons")
	add_mana(0, B)
	assert_ok(g.activate_ability(0, skeletons, 0, []))
	resolve_stack()
	# "It can't be regenerated": the shield does nothing, and neither does
	# the sound.
	g.destroy(skeletons, false)
	assert_eq(skeletons.zone, Mtg.Zone.GRAVEYARD)
	# No shield at all.
	g.destroy(put_battlefield(1, "Grizzly Bears"))
	assert_eq(_count("sfx_regen"), 0)


# ================================================= 2. control change ==

func test_control_taken_sounds_and_control_going_home_does_not() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	var magic := give_hand(0, "Control Magic")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, U, 2)
	add_mana(0, C, 2)
	assert_ok(g.cast_spell(0, magic, [TargetRef.card(bears)]))
	resolve_stack()
	assert_eq(bears.controller_id, 0, "taken")
	assert_eq(_count("sfx_control"), 1, "Control.wav as the permanent changes sides")
	var taken := _of(Mtg.EventType.CONTROL_CHANGED)
	assert_eq(taken.size(), 1)
	assert_false(bool(taken[0].data["reverted"]), "an effect holds it")
	# The enchantment goes: the Bears go home, and the program is silent.
	g.destroy(magic)
	assert_eq(bears.controller_id, 1, "home again")
	var all := _of(Mtg.EventType.CONTROL_CHANGED)
	assert_eq(all.size(), 2, "the engine still says control changed")
	assert_true(bool(all[1].data["reverted"]), "no effect holds it any more")
	assert_eq(_count("sfx_control"), 1, "going home makes no sound")


func test_the_owner_taking_their_own_creature_back_with_an_effect_is_a_taking() -> void:
	# Not "the new controller is the owner": an EFFECT moved it, which is
	# what the program sounds.
	var bears := put_battlefield(1, "Grizzly Bears")
	g.change_control(bears, 0)
	assert_eq(_count("sfx_control"), 1)
	g.change_control(bears, 1)
	assert_eq(bears.controller_id, 1)
	assert_eq(_count("sfx_control"), 2, "taken back by an effect of its owner's")


# =================================================== 3. fast effect ==

func test_an_ability_with_a_tap_in_its_cost_is_a_fast_effect_not_the_mana_tap() -> void:
	var tim := put_battlefield(0, "Prodigal Sorcerer")
	assert_ok(g.activate_ability(0, tim, 0, [TargetRef.player(1)]))
	assert_eq(_count("sfx_fast_effect_tap"), 1, "Fastfx.wav as it goes on the chain")
	assert_eq(_count("sfx_tap"), 0, "Tap.wav is the mana sound")
	resolve_stack()
	assert_eq(_count("sfx_fast_effect_tap"), 1, "once: not again as it resolves")


func test_an_ability_paid_with_mana_alone_is_a_fast_effect_too() -> void:
	var dragon := put_battlefield(0, "Shivan Dragon")
	add_mana(0, R, 2)
	assert_ok(g.activate_ability(0, dragon, 0, []))
	assert_ok(g.activate_ability(0, dragon, 0, []))
	assert_eq(_count("sfx_fast_effect"), 2, "each activation")
	assert_eq(_count("sfx_fast_effect_tap"), 0)


func test_tapping_for_mana_is_never_a_fast_effect() -> void:
	var forest := put_battlefield(0, "Forest")
	var elves := put_battlefield(0, "Llanowar Elves")
	assert_ok(g.tap_for_mana(0, forest))
	assert_ok(g.tap_for_mana(0, elves))
	assert_eq(_count("sfx_tap"), 1, "the land's Tap.wav, as before")
	assert_eq(_count("sfx_fast_effect"), 0)
	assert_eq(_count("sfx_fast_effect_tap"), 0)


func test_a_mana_ability_that_is_announced_keeps_the_tap() -> void:
	# A mana ability is announced as an activation only when a trigger
	# listens (MtgGame.tap_for_mana); when it is, it is still the mana tap.
	var mana: ManaAbility = CardRegistry.get_card("Forest").mana_abilities[0]
	assert_eq(_cue(Mtg.EventType.ABILITY_ACTIVATED, {"ability": mana, "taps": true}), "sfx_tap")
	assert_eq(_cue(Mtg.EventType.ABILITY_ACTIVATED, {"ability": mana, "taps": false}), "")


func test_the_two_fast_effect_cues_are_one_file_and_an_older_skin_keeps_its_tap() -> void:
	# One 1997 sound under two keys, so that a skin made before
	# `Fastfx.wav` was imported sounds exactly as it did: the tap on an
	# ability with a tap in its cost, nothing on any other.
	assert_eq(DuelAudio.SAME_FILE.get("sfx_fast_effect_tap"), "sfx_fast_effect")
	assert_eq(DuelAudio.FALLBACK.get("sfx_fast_effect_tap"), "sfx_tap")
	assert_false(DuelAudio.FALLBACK.has("sfx_fast_effect"), "no borrowed sound where there was none")
	if GameSkin.sound("sfx_tap") == null:
		assert_null(DuelAudio.stream_for("sfx_fast_effect_tap"), "no skin: silence")
		assert_null(DuelAudio.stream_for("sfx_fast_effect"), "no skin: silence")
	elif GameSkin.sound("sfx_fast_effect") == null:
		assert_eq(DuelAudio.stream_for("sfx_fast_effect_tap"), GameSkin.sound("sfx_tap"))
		assert_null(DuelAudio.stream_for("sfx_fast_effect"))
	else:
		assert_eq(DuelAudio.stream_for("sfx_fast_effect_tap"), GameSkin.sound("sfx_fast_effect"))
		assert_eq(DuelAudio.stream_for("sfx_fast_effect"), GameSkin.sound("sfx_fast_effect"))


# ================================================ 4. a counter put on ==

func test_a_counter_put_on_a_card_sounds_and_one_taken_off_does_not() -> void:
	var bears := put_battlefield(0, "Grizzly Bears")
	g.add_counters(bears, "+1/+1", 2)
	var put := _of(Mtg.EventType.COUNTERS_ADDED)
	assert_eq(put.size(), 1, "one event for the two counters")
	assert_eq(put[0].data["instance"], bears)
	assert_eq(String(put[0].data["kind"]), "+1/+1")
	assert_eq(int(put[0].data["added"]), 2)
	assert_eq(int(put[0].data["total"]), 2)
	assert_eq(_count("sfx_counter"), 1, "Counter.wav")
	g.remove_counters(bears, "+1/+1", 1)
	assert_eq(_count("sfx_counter"), 1, "taking one off is silent")
	assert_eq(_cue(Mtg.EventType.COUNTERS_REMOVED, {"instance": bears}), "")


func test_no_counter_put_no_sound() -> void:
	var bears := put_battlefield(0, "Grizzly Bears")
	g.add_counters(bears, "+1/+1", 0)
	g.exile_permanent(bears)
	g.add_counters(bears, "+1/+1", 1)   # not on the battlefield any more
	assert_eq(_count("sfx_counter"), 0)


func test_a_card_that_puts_counters_on_itself_sounds() -> void:
	# Fungusaur: "Whenever this creature is dealt damage, put a +1/+1
	# counter on it."
	var fungusaur := put_battlefield(0, "Fungusaur")
	g.deal_damage(put_battlefield(1, "Prodigal Sorcerer"), TargetRef.card(fungusaur), 1)
	resolve_stack()
	assert_eq(int(fungusaur.counters.get("+1/+1", 0)), 1)
	assert_eq(_count("sfx_counter"), 1)


# =============================================== 5. removed from game ==

func test_a_creature_exiled_from_play_sounds() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	var swords := give_hand(0, "Swords to Plowshares")
	add_mana(0, W)
	assert_ok(g.cast_spell(0, swords, [TargetRef.card(bears)]))
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.EXILE)
	var gone := _of(Mtg.EventType.CARD_EXILED)
	assert_eq(gone.size(), 1)
	assert_eq(gone[0].data["instance"], bears)
	assert_eq(int(gone[0].data["from_zone"]), Mtg.Zone.BATTLEFIELD)
	assert_eq(int(gone[0].data["owner"]), 1)
	assert_false(bool(gone[0].data["token"]))
	assert_eq(_count("sfx_exile"), 1, "Destroy.wav — the removed-from-game sound")


func test_a_permanent_that_is_no_creature_card_leaves_play_silently() -> void:
	g.exile_permanent(put_battlefield(0, "Sol Ring"))
	assert_eq(_of(Mtg.EventType.CARD_EXILED).size(), 1, "the engine says so")
	assert_eq(_count("sfx_exile"), 0, "the program sounds a creature card only")


func test_a_creature_token_exiled_from_play_sounds_too() -> void:
	# The program tests the type before it asks whether it is a token.
	var token: CardInstance = g.create_token(0, CardRegistry.get_card("Grizzly Bears"))[0]
	g.exile_permanent(token)
	var gone := _of(Mtg.EventType.CARD_EXILED)
	assert_eq(gone.size(), 1)
	assert_true(bool(gone[0].data["token"]))
	assert_eq(_count("sfx_exile"), 1)


func test_a_graveyard_emptied_sounds_whatever_was_in_it() -> void:
	# Tormod's Crypt is the program's other call site.
	var ring := put_battlefield(1, "Sol Ring")
	g.destroy(ring)
	assert_eq(ring.zone, Mtg.Zone.GRAVEYARD)
	var crypt := put_battlefield(0, "Tormod's Crypt")
	assert_ok(g.activate_ability(0, crypt, 0, [TargetRef.player(1)]))
	resolve_stack()
	assert_eq(ring.zone, Mtg.Zone.EXILE)
	assert_eq(_count("sfx_exile"), 1)


func test_a_card_exiled_from_a_hand_or_a_library_is_silent() -> void:
	g.exile_from_hand(give_hand(0, "Grizzly Bears"))
	assert_not_null(g.exile_top_of_library(0))
	var gone := _of(Mtg.EventType.CARD_EXILED)
	assert_eq(gone.size(), 2, "both are announced")
	assert_eq(int(gone[0].data["from_zone"]), Mtg.Zone.HAND)
	assert_eq(int(gone[1].data["from_zone"]), Mtg.Zone.LIBRARY)
	assert_eq(_count("sfx_exile"), 0, "nothing a face-down card could be told by")
	assert_eq(_cue(Mtg.EventType.CARD_EXILED, {"from_zone": Mtg.Zone.STACK}), "")
	assert_eq(_cue(Mtg.EventType.CARD_EXILED, {"from_zone": Mtg.Zone.BATTLEFIELD}), "",
		"an event that names no card names no creature")


# ==================================================== 6. color change ==

func test_a_lace_sounds_the_color_change() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	var lace := give_hand(0, "Thoughtlace")
	add_mana(0, U)
	assert_ok(g.cast_spell(0, lace, [TargetRef.card(bears)]))
	resolve_stack()
	assert_true(bears.has_color(U), "the Bears are blue")
	var painted := _of(Mtg.EventType.COLOR_CHANGED)
	assert_eq(painted.size(), 1)
	assert_eq(painted[0].data["instance"], bears)
	assert_eq(int(painted[0].data["colors"]), U)
	assert_false(bool(painted[0].data["until_eot"]))
	assert_eq(_count("sfx_color_change"), 1, "Changec.wav")


func test_a_color_changed_until_end_of_turn_sounds_too() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	ChangeColorEffect.new(R).until_end_of_turn().resolve(g, null, 0, TargetRef.card(bears))
	var painted := _of(Mtg.EventType.COLOR_CHANGED)
	assert_eq(painted.size(), 1)
	assert_true(bool(painted[0].data["until_eot"]))
	assert_eq(_count("sfx_color_change"), 1)


func test_a_copy_on_the_chain_made_red_by_fork_is_silent() -> void:
	var copy := CardInstance.new(CardRegistry.get_card("Lightning Bolt"), 9001, 0)
	copy.is_copy = true
	assert_eq(_cue(Mtg.EventType.COLOR_CHANGED, {"instance": copy, "colors": R}), "")
	copy.is_copy = false
	assert_eq(_cue(Mtg.EventType.COLOR_CHANGED, {"instance": copy, "colors": R}), "sfx_color_change")


# ===================================================== 7. text change ==

func test_a_text_changed_sounds() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	g.change_text(bears, "color_word", G, U)
	var changed := _of(Mtg.EventType.TEXT_CHANGED)
	assert_eq(changed.size(), 1)
	assert_eq(changed[0].data["instance"], bears)
	assert_eq(String(changed[0].data["kind"]), "color_word")
	assert_eq(_count("sfx_text_change"), 1, "Changet.wav")


# ========================================================= 8. shuffle ==

func test_every_shuffle_of_the_duel_sounds() -> void:
	g.shuffle_library(0)
	assert_eq(_count("sfx_shuffle"), 1, "a library shuffled where it stands")
	g.search_library(1, func(_card: CardInstance) -> bool: return true, "Search")
	assert_eq(_count("sfx_shuffle"), 2, "a search shuffles")
	g.shuffle_hand_and_graveyard_into_library(0)
	assert_eq(_count("sfx_shuffle"), 3, "Timetwister's half")
	g.shuffle_graveyard_into_library(1)
	g.shuffle_hand_into_library(1)
	assert_eq(_count("sfx_shuffle"), 5)
	var shuffled := _of(Mtg.EventType.LIBRARY_SHUFFLED)
	assert_eq(shuffled.size(), 5)
	assert_eq(int(shuffled[0].data["player"]), 0)
	assert_eq(int(shuffled[1].data["player"]), 1)


func test_a_search_that_does_not_shuffle_is_silent() -> void:
	g.search_library(0, func(_card: CardInstance) -> bool: return true, "Search", false, false)
	assert_eq(_count("sfx_shuffle"), 0)


func test_the_opening_shuffle_is_not_announced_and_a_mulligan_is() -> void:
	# The opening shuffle is before anyone sits down (the screen plays its
	# own `Shuffle.wav` then); the program's mulligan dialog has the sound.
	var game := MtgGame.new()
	var shuffles: Array[int] = []
	game.event_occurred.connect(func(event: GameEvent) -> void:
		if event.type == Mtg.EventType.LIBRARY_SHUFFLED:
			shuffles.append(int(event.data["player"])))
	var deck: Array = []
	for i in 40:
		deck.append("Forest")
	game.setup(deck, deck, "P0", "P1", 20, 20, 77)
	game.deal_opening_hands()
	assert_eq(shuffles.size(), 0, "setting the duel up announces no shuffle")
	assert_true(game.may_mulligan(1), "a mulligan is open")
	assert_eq(game.take_mulligan(1), "")
	assert_eq(shuffles, [1] as Array[int], "the mulligan's shuffle")


# ================================================= what stays silent ==

func test_a_countered_spell_has_no_sound_of_its_own() -> void:
	# The program removes a countered spell silently; `Counter.wav` is a
	# counter put on a card. The counterspell's own `Interupt.wav` is the
	# sound of that moment.
	var bolt := give_hand(1, "Lightning Bolt")
	assert_eq(_cue(Mtg.EventType.SPELL_COUNTERED, {"instance": bolt, "controller": 1}), "")
	assert_eq(DuelAudio.cast_sound_key(give_hand(0, "Counterspell")), "sfx_cast_interrupt")


func test_a_probe_announces_nothing_and_leaves_nothing_behind() -> void:
	# The table's events are not built inside a search: nobody listens
	# there, and `add_counters` runs thousands of times in one.
	var bears := put_battlefield(0, "Grizzly Bears")
	var before := events.size()
	var mark := g.make_mark()
	g.add_counters(bears, "+1/+1", 1)
	g.shuffle_library(0)
	g.exile_permanent(bears)
	g.unmake_to(mark)
	g.end_search()
	assert_eq(events.size(), before, "nothing was announced")
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD, "the search was rewound")
	assert_eq(int(bears.counters.get("+1/+1", 0)), 0)


# ========================================== the cue map, row by row ==

func test_the_eight_rows_of_the_cue_map() -> void:
	var bears := put_battlefield(0, "Grizzly Bears")
	assert_eq(_cue(Mtg.EventType.REGENERATED, {"instance": bears}), "sfx_regen")
	assert_eq(_cue(Mtg.EventType.CONTROL_CHANGED, {"instance": bears, "reverted": false}), "sfx_control")
	assert_eq(_cue(Mtg.EventType.CONTROL_CHANGED, {"instance": bears, "reverted": true}), "")
	assert_eq(_cue(Mtg.EventType.CONTROL_CHANGED, {"instance": bears}), "sfx_control",
		"an event that does not say it reverted was a taking")
	assert_eq(_cue(Mtg.EventType.ABILITY_ACTIVATED, {"taps": true}), "sfx_fast_effect_tap")
	assert_eq(_cue(Mtg.EventType.ABILITY_ACTIVATED, {"taps": false}), "sfx_fast_effect")
	assert_eq(_cue(Mtg.EventType.COUNTERS_ADDED, {"instance": bears}), "sfx_counter")
	assert_eq(_cue(Mtg.EventType.CARD_EXILED,
		{"instance": bears, "from_zone": Mtg.Zone.BATTLEFIELD}), "sfx_exile")
	assert_eq(_cue(Mtg.EventType.CARD_EXILED,
		{"instance": bears, "from_zone": Mtg.Zone.GRAVEYARD}), "sfx_exile")
	assert_eq(_cue(Mtg.EventType.COLOR_CHANGED, {"instance": bears}), "sfx_color_change")
	assert_eq(_cue(Mtg.EventType.TEXT_CHANGED, {"instance": bears}), "sfx_text_change")
	assert_eq(_cue(Mtg.EventType.LIBRARY_SHUFFLED, {"player": 0}), "sfx_shuffle")


func test_every_new_cue_may_cross_a_lan_table() -> void:
	# A seat refuses a whole view over a cue it does not know, so every key
	# the map can answer is on the list a view is checked against.
	for cue in ["sfx_regen", "sfx_control", "sfx_fast_effect", "sfx_fast_effect_tap",
			"sfx_counter", "sfx_exile", "sfx_color_change", "sfx_text_change", "sfx_shuffle"]:
		assert_true(SgDuelPresentation.CUES.has(cue), cue)


func test_a_skin_made_since_carries_all_six_new_files() -> void:
	# Only meaningful with a skin imported since 2026-12-15: an older one
	# (or none) is silent at these moments, which is the supported state.
	if GameSkin.sound("sfx_regen") == null:
		pass_test("no skin, or one made before these sounds were imported")
		return
	for key in ["sfx_regen", "sfx_control", "sfx_fast_effect", "sfx_exile",
			"sfx_color_change", "sfx_text_change", "sfx_counter", "sfx_shuffle"]:
		assert_not_null(GameSkin.sound(key), "%s.wav is missing" % key)
		assert_not_null(DuelAudio.stream_for(key), key)
