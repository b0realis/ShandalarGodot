extends GutTest
## THE DECK LAB AND THE CARD PACKS (smoothness campaign 2026-12-16, slab-2).
## Without `--packs` a Lab run plays the base cards alone — on every
## machine, whatever packs its game has switched on (the lead's ruling) —
## and its plan and run.json say so: `packs_on` is what the card registry
## holds, no longer the game's setting, which a `--script` run never
## applied (a run recorded nine packs on and played every game on the base
## cards). A deck that needs a pack is refused naming the `--packs` that
## plays it. And a finished run no longer scans the card folder and builds
## the whole pool again on its way out (3.4 s with the packs on).

const ICE_AGE := "pack-3"
const ICE_AGE_CARD := "Zuran Orb"
const NECRO := "decks/community/necropotence_1996.deck"

var _before: Array[String] = []
var _had_value := false


func before_each() -> void:
	_had_value = Settings.has_value("enabled_card_packs")
	_before = Settings.enabled_card_packs()


func after_each() -> void:
	if _had_value:
		Settings.set_value("enabled_card_packs", _before, false)
	elif Settings.has_value("enabled_card_packs"):
		Settings.set_value("enabled_card_packs", [] as Array[String], false)
	if not _lab_script().packs_on().is_empty() or not _before.is_empty():
		CardPacks._configure_registry()
		CardRegistry.ensure_loaded()


func _lab_script() -> Script:
	return load("res://DeckLab/simulate.gd")


func _lab():
	return autofree(_lab_script().new())


func _out(tag: String) -> String:
	return "user://c1216s_zlab_%s_%d" % [tag, Time.get_ticks_usec()]


func test_packs_on_is_what_the_registry_holds_not_the_setting() -> void:
	# The `--script` run's state: the setting names a pack the registry was
	# never configured with. The record follows the registry.
	var held: Array = _lab_script().packs_on()
	var other: Array[String] = []
	if held.is_empty():
		other.append(ICE_AGE)
	Settings.set_value("enabled_card_packs", other, false)
	assert_eq(_lab_script().packs_on(), held, "a setting the registry never applied changes nothing")


func test_without_packs_a_run_plays_the_base_cards_and_says_so() -> void:
	if not CardPacks.has_pack(ICE_AGE):
		pass_test("no %s here" % ICE_AGE)
		return
	var lab = _lab()
	# The shipped game's `--deck-lab` route: the CardPacks autoload put the
	# game's packs in the registry before the Lab's first line.
	assert_eq(lab.enable_packs([ICE_AGE]), "")
	assert_true(CardRegistry.has_card(ICE_AGE_CARD))
	assert_eq(_lab_script().packs_on(), [ICE_AGE], "the registry's packs are named")
	var on_disk := FileAccess.get_file_as_string(Settings.PATH)
	assert_eq(lab._main(PackedStringArray(["--deck-a", "white_knights.deck", "--deck-b", "big_green.deck",
		"--dry-run", "--quiet", "--out", _out("base")])), 0, str(lab.last_error))
	assert_eq(lab.last_plan.packs, null, "no switch")
	assert_eq(lab.last_plan.packs_on, [], "the base cards alone")
	assert_false(CardRegistry.has_card(ICE_AGE_CARD), "and the games would be played without the pack")
	assert_eq(FileAccess.get_file_as_string(Settings.PATH), on_disk, "the game's settings file is untouched")


func test_a_worker_without_the_switch_plays_the_base_cards_too() -> void:
	if not CardPacks.has_pack(ICE_AGE):
		pass_test("no %s here" % ICE_AGE)
		return
	var lab = _lab()
	assert_false(lab._worker_payload(0, 0).has("packs"), "no switch: nothing on the wire")
	var payload: Dictionary = JSON.parse_string(JSON.stringify(lab._worker_payload(0, 0)))
	assert_eq(lab.enable_packs([ICE_AGE]), "")
	var in_path := _out("slice") + ".json"
	assert_true(lab._write(in_path, JSON.stringify(payload)))
	assert_eq(lab._run_worker(in_path, in_path + ".out"), 0)
	assert_false(CardRegistry.has_card(ICE_AGE_CARD), "the child plays what its parent plays")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(in_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(in_path + ".out"))


func test_a_deck_that_needs_packs_is_refused_naming_the_packs_that_play_it() -> void:
	var lab = _lab()
	var out := _out("necro")
	assert_eq(lab._main(PackedStringArray(["--deck-a", NECRO, "--deck-b", "big_green.deck",
		"--dry-run", "--quiet", "--out", out])), 2)
	assert_eq(lab.last_error.kind, "deck", str(lab.last_error))
	var hint := "These cards come in pack-2, pack-3 and pack-4: add --packs 2,3,4 (or --packs all) — without --packs the Lab plays the base cards alone."
	assert_string_contains(String(lab.last_error.message), "6 of its cards are proxies")
	assert_true(String(lab.last_error.message).ends_with(" " + hint), String(lab.last_error.message))
	assert_eq(Array(lab.last_error.packs_needed), ["pack-2", "pack-3", "pack-4"])
	assert_false(lab.last_error.has("flag"), "the deck is at fault, not a switch")


func test_the_hint_counts_only_cards_a_pack_holds() -> void:
	assert_eq(_lab_script().packs_hint(["No Such Card"]).text, "", "no pack plays a card nobody made")
	assert_eq(_lab_script().packs_hint([ICE_AGE_CARD]).text,
		"This card comes in pack-3: add --packs 3 (or --packs all) — without --packs the Lab plays the base cards alone.")
	assert_eq(_lab_script().packs_hint([ICE_AGE_CARD, "No Such Card"]).text,
		"One of them comes in pack-3: add --packs 3 (or --packs all) — without --packs the Lab plays the base cards alone.")


func test_a_finished_run_builds_no_pool_on_its_way_out() -> void:
	# The real `--script` process: its autoloads become ready only after the
	# run, as it quits. The CardPacks scan ("card pack: found") and the
	# pool's background build ("card pool: … (background)") were the end of
	# every Lab process and worker.
	var log := _out("child") + ".log"
	var output: Array = []
	var status := OS.execute(OS.get_executable_path(), ["--headless", "--no-header",
		"--path", ProjectSettings.globalize_path("res://"),
		"--log-file", ProjectSettings.globalize_path(log),
		"--script", "res://DeckLab/simulate.gd", "--",
		"--deck-a", "big_green.deck", "--deck-b", "blue_skies.deck", "--dry-run",
		"--out", _out("child_out")], output, true)
	var said := "".join(PackedStringArray(output))
	assert_eq(status, 0, said)
	assert_string_contains(said, '"dry_run": true', "the plan is on stdout")
	assert_false(said.contains("(background)"), "no card pool built after the run:\n" + said)
	assert_false(said.contains("card pack: found"), "no card folder scanned after the run:\n" + said)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(log))
