extends GutTest
## ONE "UNLESS THEY PAY" (CR 118.12; ledger duel-014; rules-engine campaign
## 2026-12-10). Every card whose payment is an "unless [a player] pays …" /
## "you may pay … If you do" shape asks, pays and is answered through the
## helpers beside [method EffectBase.unless_paid] — the yes/no chain,
## `most_payable` + `paid_amount` ("any amount of mana") and `paid_way`
## ("{1} or 1 life"). Until then 46 card files wrote the chain by hand and
## a few wrote it differently (Errant Minion's ceiling, Erosion's life).
##
## This pins the card files that still call [method MtgGame.try_pay]
## themselves, each with the reason it is not an unless-shape. A new card
## that calls it directly fails here: use the helper, or add it below with
## its reason.
const DIRECT_PAYERS := {
	# ATTACK COSTS (CR 508.1g, `cur_attack_costs`): paid by the engine as
	# attackers are declared; the entry's `pay` callable is the fallback
	# for an entry without `generic_mana`.
	"res://cards/sets/4ed/brainwash.gd": 1,
	"res://cards/sets/hml/_worlds.gd": 1,      # Koskun Falls
	"res://cards/sets/tmp/_combat.gd": 1,      # Propaganda
	"res://cards/sets/vis/_combat.gd": 1,      # Elephant Grass
	# Dream Tides: the question is WHICH creatures (afford-checked before
	# each pick), then one all-or-nothing payment of {2} per creature.
	"res://cards/sets/vis/_triggers.gd": 1,
}


func _gd_files(dir: String, out: Array[String]) -> void:
	var listing := DirAccess.open(dir)
	assert_not_null(listing, dir)
	if listing == null:
		return
	listing.list_dir_begin()
	var entry := listing.get_next()
	while entry != "":
		var path := dir.path_join(entry)
		if listing.current_is_dir():
			if not entry.begins_with("."):
				_gd_files(path, out)
		elif entry.ends_with(".gd"):
			out.append(path)
		entry = listing.get_next()
	listing.list_dir_end()


## Calls in code, not in comments.
func _calls(path: String) -> int:
	var count := 0
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var code := line.strip_edges()
		if code.begins_with("#"):
			continue
		count += code.count("try_pay(")
	return count


func test_only_the_listed_card_files_pay_directly() -> void:
	var files: Array[String] = []
	_gd_files("res://cards", files)
	assert_gt(files.size(), 500, "the card scripts were found")
	var found := {}
	for path in files:
		var n := _calls(path)
		if n > 0:
			found[path] = n
	for path in found:
		assert_true(DIRECT_PAYERS.has(path),
			"%s calls try_pay itself: an unless-shape goes through EffectBase.unless_paid / paid_amount / paid_way" % path)
	for path in DIRECT_PAYERS:
		assert_eq(int(found.get(path, 0)), int(DIRECT_PAYERS[path]),
			"%s: its direct payments are the listed ones" % path)
