extends GutTest
## ISSUE #25, "Backtrack on every click on map" (2026-12-08): *"Each time I
## click on the map, even if on a location that is in my currently
## calculated path, my avatar walks backwards to the previous node before
## taking the new path. Instead it should continue on the same path with no
## backtracking."* A click mid-step found the way again from the tile the
## hero had just left; when the way-finder chose another way as short that
## did not pass the tile ahead, the hero walked back to the middle left
## behind first. Now a tile of the way under way ends the same way there,
## and another way is walked on from the tile ahead unless it really begins
## at the tile just left ([method HeroWalk.walk_to], [method
## HeroWalk._on_or_back]). The pace, the clock and the walk tile middle to
## tile middle stay as they were.


## A world of plain land everywhere, and a walker standing in tile
## [param at]'s middle.
func _plain(at: Vector2i) -> HeroWalk:
	var world := ShandalarWorld.new()
	world.page.resize(ShandalarWorld.PAGE_WIDTH * ShandalarWorld.PAGE_HEIGHT)
	for y in ShandalarWorld.TILES:
		for x in ShandalarWorld.TILES:
			world.page[y * ShandalarWorld.PAGE_WIDTH + x] = 6
	var player := AdventurePlayer.new()
	player.world = world
	player.food = 50
	player.position = _middle(at)
	return HeroWalk.new(player)


## A seeded adventure's hero.
func _adventure(seed_text := "12345") -> AdventurePlayer:
	var setup := AdventureSetup.new()
	setup.player_name = "Goya"
	setup.color = "red"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = seed_text
	var record := setup.resolve({})
	return AdventurePlayer.begin(record, AdventureSetup.make_world(record))


static func _middle(tile: Vector2i) -> Vector2i:
	return tile * 32 + Vector2i(16, 16)


## How far [param at] is from [param tile]'s middle (world units; a
## diagonal no further, as the hero walks).
static func _off(at: Vector2i, tile: Vector2i) -> int:
	var middle := _middle(tile)
	return maxi(absi(at.x - middle.x), absi(at.y - middle.y))


## Whether, over the next [param ticks] ticks, [param walk]'s hero ever
## comes nearer the middle of [param left] (the tile just left).
func _steps_back(walk: HeroWalk, left: Vector2i, ticks := 8) -> bool:
	var off := _off(walk.player.position, left)
	for i in ticks:
		walk.tick()
		var now := _off(walk.player.position, left)
		if now < off:
			return true
		off = now
	return false


## Ticks until the walk ends (at most [param most]).
func _ticks(walk: HeroWalk, most := 2000) -> int:
	var count := 0
	while walk.is_walking() and count < most:
		walk.tick()
		count += 1
	return count


## A walk on plain land from (10, 10) toward [param far], [param ticks]
## ticks under way on its first step.
func _under_way(far: Vector2i, ticks := 10) -> HeroWalk:
	var walk := _plain(Vector2i(10, 10))
	walk.walk_to(far)
	for i in ticks:
		walk.tick()
	return walk


## The reporter's case, on a real world's roads, forests and hills: walks
## from the start in many ways, a few ticks into a step, a tile further on
## the same way clicked — the hero never steps back (before the fix 93 of
## 3,123 such clicks on this world did).
func test_a_tile_further_on_the_same_way_walks_on() -> void:
	var player := _adventure()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var home := player.tile()
	var tries := 0
	var back: Array = []
	for walk_i in 24:
		var far := home + Vector2i(rng.randi_range(-12, 12), rng.randi_range(-12, 12))
		if not player.world.is_land(far.x, far.y):
			continue
		player.position = _middle(home)
		var walk := HeroWalk.new(player)
		if not walk.walk_to(far):
			continue
		var way: Array[Vector2i] = walk.path.duplicate()
		for s in range(0, mini(way.size() - 2, 5)):
			for k in range(s + 2, way.size()):
				for ticks_in in [3, 8, 13]:
					player.position = _middle(way[s])
					player.food = 500
					walk = HeroWalk.new(player)
					walk.path = way.slice(s + 1)
					for t in ticks_in:
						walk.tick()
					if player.tile() != way[s] or _off(player.position, way[s]) <= HeroWalk.TURN_SLACK:
						continue
					tries += 1
					assert_true(walk.walk_to(way[k]), "a way to %s" % str(way[k]))
					assert_eq(walk.path[0], way[s + 1], "the step under way goes on")
					if _steps_back(walk, way[s]):
						back.append([way[s], way[s + 1], way[k]])
	assert_gt(tries, 400, "control: many clicks mid-step")
	assert_eq(back, [], "no step back to the tile just left (left, ahead, clicked)")


## The same way clicked again: cut at the tile clicked, not found anew —
## the arrows' tiles the same, to it.
func test_the_same_way_is_cut_at_the_tile_clicked() -> void:
	var walk := _under_way(Vector2i(20, 14))
	var way: Array[Vector2i] = walk.path.duplicate()
	var plans := walk.plans
	assert_true(walk.walk_to(way[3]))
	assert_eq(walk.path, way.slice(0, 4), "the way under way, to the tile clicked")
	assert_eq(walk.destination, way[3])
	assert_eq(walk.plans, plans + 1, "a new way for the arrows")
	assert_false(walk.by_keys)


## Another way, as short from the tile ahead as from the tile just left
## (every target of a field on plain land, where the way-finder's distance
## is the number of steps): the hero walks on. Where it is a step shorter
## from the tile left — the new way really begins there — the hero turns at
## once instead of walking on to the tile ahead and back.
func test_another_way_walks_on_unless_it_begins_behind() -> void:
	var left := Vector2i(10, 10)
	var probe := _under_way(Vector2i(20, 14))
	var ahead: Vector2i = probe.path[0]
	assert_ne(ahead, left, "control: a step under way")
	var walked_on := 0
	var turned := 0
	var wrong: Array = []
	for y in range(1, 20):
		for x in range(2, 24):
			var target := Vector2i(x, y)
			var walk := _under_way(Vector2i(20, 14))
			var from_left := maxi(absi(target.x - left.x), absi(target.y - left.y))
			var from_ahead := maxi(absi(target.x - ahead.x), absi(target.y - ahead.y))
			walk.walk_to(target)
			var back := _steps_back(walk, left, 2)
			if from_ahead <= from_left:
				walked_on += 1
				if back:
					wrong.append([target, "stepped back"])
			else:
				turned += 1
				if not back:
					wrong.append([target, "walked on"])
	assert_gt(walked_on, 200, "control: places as near from the tile ahead")
	assert_gt(turned, 50, "control: places behind")
	assert_eq(wrong, [], "on when as short from the tile ahead, back only when the way begins behind")


## The walk on keeps the pace and the walk from middle to middle: the rest
## of the step, then a tile's 32 ticks a tile.
func test_the_walk_on_keeps_the_pace() -> void:
	var walk := _under_way(Vector2i(20, 10))
	var ahead: Vector2i = walk.path[0]
	assert_eq(ahead, Vector2i(11, 10), "control: east first")
	var timer := walk.player.monster_timer
	assert_true(walk.walk_to(Vector2i(12, 2)))
	assert_eq(walk.path[0], ahead, "on to the tile ahead")
	var ticks := _ticks(walk)
	assert_eq(ticks, 22 + 8 * 32, "the rest of the step, then eight tiles")
	assert_eq(walk.player.position, _middle(Vector2i(12, 2)), "arrived")
	assert_eq(walk.player.monster_timer, timer + ticks, "the clock a tick each")


## A place behind the hero: back at once, no detour.
func test_a_place_behind_turns_at_once() -> void:
	var walk := _under_way(Vector2i(20, 10))
	assert_true(walk.walk_to(Vector2i(5, 10)))
	assert_eq(walk.path[0], Vector2i(10, 10), "back through the tile just left")
	assert_eq(_ticks(walk), 10 + 5 * 32, "the step back, then five tiles")
	walk = _under_way(Vector2i(20, 10))
	assert_true(walk.walk_to(Vector2i(10, 10)))
	assert_eq(_ticks(walk), 10, "the tile just left clicked: back to its middle")


## Hardly left (within [constant HeroWalk.TURN_SLACK]): the hero still
## stands on the tile, and the way is found from it as before.
func test_hardly_left_the_way_starts_from_the_tile_stood_on() -> void:
	var walk := _under_way(Vector2i(20, 10), 1)
	assert_true(walk.walk_to(Vector2i(12, 2)))
	assert_eq(walk.path[0], Vector2i(10, 10), "from the middle a unit away")
	assert_eq(_ticks(walk), 1 + 8 * 32)


## A click during the keys' walk: the same rule.
func test_a_click_during_the_keys_walk_walks_on() -> void:
	var walk := _plain(Vector2i(10, 10))
	walk.key_toward(3)
	for i in 10:
		walk.tick()
	assert_eq(walk.path, [Vector2i(11, 10)] as Array[Vector2i], "control: the keys' step east under way")
	assert_true(walk.walk_to(Vector2i(12, 2)))
	assert_false(walk.by_keys)
	assert_false(_steps_back(walk, Vector2i(10, 10)), "on to the tile ahead")
