extends GutTest
## THE NOTICE DISTANCE (campaign 2026-12-20, builder fnotice; the owner,
## 2026-12-20: *"when notice is on lets have additional setting for notice
## distance so the player can decide to use modern or shorter 1997 set
## distance"*): under Creatures: Notice a creature's range is read either as
## today ("Modern", the default — the range in world units, twice 1997's own
## arithmetic, [constant WorldCreatures.NOTICE_SCALE]) or as the 1997 game
## wrote it ("1997" — on its own distance, half the reach,
## [constant WorldCreatures.NOTICE_SCALE_1997]). The range at both, for the
## creature nearest the hero and the others; a new adventure's default and an
## old save's; the save's round trip; the Embark's record and its memory.

const HERO := Vector2i(20, 20)
const WHITE := 6
## Rows (test_c19_A1_creatures' own).
const CLERIC := 8            # a male wizard: 32 → 48
const TROLL_SHAMAN := 31     # a troll: 96 → 144
const SEA_DRAGON := 18       # a wyrm with 0x200: 96 → 144 → 288


func after_each() -> void:
	AdventureSetup.forget()


## A world of one land, the hero standing in its middle, every respawn long
## past (test_c19_A1_creatures' world), under Notice at [param distance].
func _player(distance: String) -> AdventurePlayer:
	var world := ShandalarWorld.new()
	world.page.resize(ShandalarWorld.PAGE_WIDTH * ShandalarWorld.PAGE_HEIGHT)
	for y in ShandalarWorld.TILES:
		for x in ShandalarWorld.TILES:
			world.page[y * ShandalarWorld.PAGE_WIDTH + x] = WHITE
	for i in 7:
		world.lair_respawn.append(-1000000)
	var player := AdventurePlayer.new()
	player.world = world
	player.difficulty = 1
	player.creatures = AdventurePlayer.CREATURES_NOTICE
	player.notice_distance = distance
	player.position = HERO * 32 + Vector2i(16, 16)
	player.monster_timer = 1000
	player.dice = 4242
	return player


func _creature(player: AdventurePlayer, slot: int, row: int, offset: Vector2i) -> Dictionary:
	var at := player.position + offset
	var creature := {"slot": slot, "kind": "creature", "creature": row, "x": at.x, "y": at.y,
		"color": 5, "heading": 0, "frame": 0}
	player.monsters.append(creature)
	return creature


## Every roaming slot but [param busy] a lair four tiles west.
func _park(player: AdventurePlayer, busy: Array) -> void:
	for slot in WorldLairs.SLOTS:
		if slot in busy:
			continue
		var tile := HERO + Vector2i(-4, -3 + slot)
		player.monsters.append({"slot": slot, "kind": "lair", "x": tile.x * 32 + 16, "y": tile.y * 32 + 16,
			"color": 5})


func _round_trip(hero: AdventurePlayer) -> AdventurePlayer:
	return AdventurePlayer.from_dict(JSON.parse_string(JSON.stringify(hero.to_dict())))


func _new_hero(setup: AdventureSetup) -> AdventurePlayer:
	setup.player_name = "Distant Walker"
	setup.seed_text = "1220"
	setup.walker = "male"
	var record := setup.resolve({})
	return AdventurePlayer.begin(record, AdventureSetup.make_world(record))


# ------------------------------------------------------------ the range --

func test_the_two_distances_and_their_scales() -> void:
	assert_eq(AdventurePlayer.NOTICE_DISTANCES, [AdventurePlayer.NOTICE_MODERN, AdventurePlayer.NOTICE_1997] as Array[String])
	assert_eq(WorldCreatures.NOTICE_SCALE, 2, "Modern: today's, the range in world units")
	assert_eq(WorldCreatures.NOTICE_SCALE_1997, 1, "1997: 1997's own arithmetic")
	assert_eq(WorldCreatures.notice_scale(_player(AdventurePlayer.NOTICE_MODERN)), WorldCreatures.NOTICE_SCALE)
	assert_eq(WorldCreatures.notice_scale(_player(AdventurePlayer.NOTICE_1997)), WorldCreatures.NOTICE_SCALE_1997)
	assert_eq(WorldCreatures.notice_scale(null), WorldCreatures.NOTICE_SCALE, "no hero: Modern")


func test_the_range_at_both_distances_nearest_and_others() -> void:
	# Modern, as it always was (the two-argument call reads Modern).
	assert_eq(WorldCreatures.notice_range(CLERIC, true), 96, "Modern nearest: 48 world units on 1997's distance")
	assert_eq(WorldCreatures.notice_range(CLERIC, false), 48, "Modern others: half")
	assert_eq(WorldCreatures.notice_range(CLERIC, true, WorldCreatures.NOTICE_SCALE), 96)
	assert_eq(WorldCreatures.notice_range(CLERIC, false, WorldCreatures.NOTICE_SCALE), 48)
	# 1997: half of it, as written.
	var old := WorldCreatures.NOTICE_SCALE_1997
	assert_eq(WorldCreatures.notice_range(CLERIC, true, old), 48, "1997 nearest: the wizard's 48 as written")
	assert_eq(WorldCreatures.notice_range(CLERIC, false, old), 24, "1997 others: half that")
	assert_eq(WorldCreatures.notice_range(TROLL_SHAMAN, true, old), 144)
	assert_eq(WorldCreatures.notice_range(TROLL_SHAMAN, false, old), 72)
	assert_eq(WorldCreatures.notice_range(SEA_DRAGON, true, old), 288, "a wide wyrm")
	# In tiles, straight across (1997's distance about twice a straight one;
	# a tile is 32 world units): what the tip says.
	assert_eq(WorldGenerator.distance(48, 0), WorldCreatures.notice_range(CLERIC, true), "Modern: a tile and a half")
	assert_eq(WorldGenerator.distance(24, 0), WorldCreatures.notice_range(CLERIC, true, old),
		"1997: three quarters of a tile")
	assert_eq(WorldGenerator.distance(144, 0), WorldCreatures.notice_range(TROLL_SHAMAN, true),
		"Modern: four and a half tiles for a troll")
	assert_eq(WorldGenerator.distance(72, 0), WorldCreatures.notice_range(TROLL_SHAMAN, true, old),
		"1997: two and a quarter")
	for row in range(1, CreatureBook.ROWS.size()):
		for nearest in [true, false]:
			assert_eq(WorldCreatures.notice_range(row, nearest, old) * 2, WorldCreatures.notice_range(row, nearest),
				"%s: 1997's reach is half the modern" % CreatureBook.name_of(row))


func test_the_creature_goes_by_the_adventures_distance() -> void:
	for distance in AdventurePlayer.NOTICE_DISTANCES:
		var player := _player(distance)
		var cleric := _creature(player, 1, CLERIC, Vector2i(30, 0))
		var reach := 96 if distance == AdventurePlayer.NOTICE_MODERN else 48
		assert_eq(WorldCreatures.goes(player, 1, cleric, reach, 1), WorldCreatures.HUNTS, "%s: at its range" % distance)
		assert_eq(WorldCreatures.goes(player, 1, cleric, reach + 1, 1), WorldCreatures.WANDERS,
			"%s: just out of it" % distance)
		assert_eq(WorldCreatures.goes(player, 1, cleric, reach / 2, 2), WorldCreatures.HUNTS,
			"%s: not the nearest, at half" % distance)
		assert_eq(WorldCreatures.goes(player, 1, cleric, reach / 2 + 1, 2), WorldCreatures.WANDERS,
			"%s: not the nearest, just out of half" % distance)
	# 60 on 1997's distance (30 world units straight): the nearest wizard
	# notices the hero under Modern, not under 1997.
	var modern := _player(AdventurePlayer.NOTICE_MODERN)
	var near_modern := _creature(modern, 1, CLERIC, Vector2i(30, 0))
	var shorter := _player(AdventurePlayer.NOTICE_1997)
	var near_shorter := _creature(shorter, 1, CLERIC, Vector2i(30, 0))
	assert_eq(WorldCreatures.goes(modern, 1, near_modern, 60, 1), WorldCreatures.HUNTS, "Modern: noticed")
	assert_eq(WorldCreatures.goes(shorter, 1, near_shorter, 60, 1), WorldCreatures.WANDERS, "1997: not yet")
	# Under Hunt the distance is moot: from anywhere.
	shorter.creatures = AdventurePlayer.CREATURES_HUNT
	assert_eq(WorldCreatures.goes(shorter, 1, near_shorter, 900, 1), WorldCreatures.HUNTS, "Hunt: from anywhere")


func test_the_world_s_tick_reads_it() -> void:
	# One wizard 40 units east (80 on 1997's distance), the only creature:
	# within Modern's 96, outside 1997's 48. Under Modern it hurries at the
	# hero; under 1997 it ambles its own way, north.
	var closed := {}
	for distance in AdventurePlayer.NOTICE_DISTANCES:
		var player := _player(distance)
		_park(player, [1])
		var cleric := _creature(player, 1, CLERIC, Vector2i(40, 0))
		cleric["wander"] = 1
		var before := absi(int(cleric["x"]) - player.position.x)
		for i in 12:
			WorldCreatures.tick(player)
			player.monster_timer += 1
		closed[distance] = before - absi(int(cleric["x"]) - player.position.x)
	gut.p("closed in 12 ticks: %s" % closed)
	assert_gte(int(closed[AdventurePlayer.NOTICE_MODERN]), 5, "Modern: it noticed the hero and came")
	assert_lte(int(closed[AdventurePlayer.NOTICE_1997]), 1, "1997: it did not notice them yet")


# ---------------------------------------------------- new and old games --

func test_a_new_adventure_is_modern() -> void:
	var setup := AdventureSetup.new()
	assert_eq(setup.notice_distance, AdventurePlayer.NOTICE_MODERN, "the Embark's default")
	assert_eq(setup.resolve({})["notice_distance"], AdventurePlayer.NOTICE_MODERN, "the record carries it")
	assert_eq(_new_hero(setup).notice_distance, AdventurePlayer.NOTICE_MODERN, "the adventure plays it")
	assert_eq(AdventurePlayer.new().notice_distance, AdventurePlayer.NOTICE_MODERN)
	var shorter := AdventureSetup.new()
	shorter.notice_distance = AdventurePlayer.NOTICE_1997
	var hero := _new_hero(shorter)
	assert_eq(hero.notice_distance, AdventurePlayer.NOTICE_1997, "chosen: the adventure plays 1997")
	assert_eq(WorldCreatures.notice_scale(hero), WorldCreatures.NOTICE_SCALE_1997)
	# A record without the key (an Embark of before), or with an odd value.
	var record := AdventureSetup.new().resolve({})
	record.erase("notice_distance")
	assert_eq(AdventurePlayer.begin(record, AdventureSetup.make_world(record)).notice_distance,
		AdventurePlayer.NOTICE_MODERN, "no key: Modern")


func test_the_save_round_trip_and_an_old_save() -> void:
	var hero := _new_hero(AdventureSetup.new())
	hero.notice_distance = AdventurePlayer.NOTICE_1997
	var saved := hero.to_dict()
	assert_eq(int(saved["version"]), 9, "saves stay version 9")
	assert_eq(String((saved["hero"] as Dictionary)["notice_distance"]), AdventurePlayer.NOTICE_1997,
		"in the hero's record")
	assert_eq(_round_trip(hero).notice_distance, AdventurePlayer.NOTICE_1997, "the round trip keeps 1997")
	hero.notice_distance = AdventurePlayer.NOTICE_MODERN
	assert_eq(_round_trip(hero).notice_distance, AdventurePlayer.NOTICE_MODERN, "and Modern")
	var old: Dictionary = JSON.parse_string(JSON.stringify(saved))
	(old["hero"] as Dictionary).erase("notice_distance")
	assert_eq(AdventurePlayer.from_dict(old).notice_distance, AdventurePlayer.NOTICE_MODERN,
		"a save from before the setting reads as Modern")
	for odd: Variant in [3, "far", null, true, "MODERN"]:
		(old["hero"] as Dictionary)["notice_distance"] = odd
		assert_eq(AdventurePlayer.from_dict(old).notice_distance, AdventurePlayer.NOTICE_MODERN,
			"an odd value: Modern (%s)" % str(odd))
	# Kept under Hunt, for the day the creatures notice again.
	hero.creatures = AdventurePlayer.CREATURES_HUNT
	hero.notice_distance = AdventurePlayer.NOTICE_1997
	assert_eq(_round_trip(hero).notice_distance, AdventurePlayer.NOTICE_1997, "kept under Hunt")


func test_the_embark_remembers_it_for_the_next_visit() -> void:
	var setup := AdventureSetup.new()
	setup.notice_distance = AdventurePlayer.NOTICE_1997
	setup.remember()
	assert_eq(AdventureSetup.restore([] as Array[String]).notice_distance, AdventurePlayer.NOTICE_1997,
		"remembered")
	assert_has(AdventureSetup.REMEMBERED, "notice_distance")
	AdventureSetup.forget()
	assert_eq(AdventureSetup.restore([] as Array[String]).notice_distance, AdventurePlayer.NOTICE_MODERN,
		"forgotten: Modern")
	Settings.set_value(AdventureSetup.KEY_PREFIX + "notice_distance", "nearby", false)
	assert_eq(AdventureSetup.restore([] as Array[String]).notice_distance, AdventurePlayer.NOTICE_MODERN,
		"an odd one remembered: Modern")
	assert_eq(AdventurePlayer.notice_distance_of(AdventurePlayer.NOTICE_1997), AdventurePlayer.NOTICE_1997)
	assert_eq(AdventurePlayer.notice_distance_of(1997), AdventurePlayer.NOTICE_MODERN, "a number is no word")
