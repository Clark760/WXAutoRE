extends TestCase

## 侠客卡池（设计文档 4.6）：全局唯一、星级概率、抽空顺延、关卡奖励保底。


func _pool(seed_value: int = 1) -> HeroPool:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return HeroPool.new(ModLoader.default_data().heroes(), rng)


func _odds(star: int) -> PackedFloat64Array:
	var out := PackedFloat64Array([0, 0, 0, 0, 0])
	out[star - 1] = 100.0
	return out


func _stars(list: Array) -> Array:
	return list.map(func(d: UnitDef) -> int: return d.star)


func test_shop_takes_from_pool_without_repeats() -> void:
	var pool: HeroPool = _pool()
	var seen: Dictionary = {}
	for k in 6:
		for d: UnitDef in pool.draw_shop(3, PackedFloat64Array([20, 20, 20, 20, 20])):
			check(not seen.has(d), "%s 出现了两次" % d.name)
			seen[d] = true
	check_eq(seen.size(), 18, "18 个侠客各出现一次")
	check_eq(pool.draw_shop(3, _odds(1)).size(), 0, "卡池空了就抽不到")
	pool.put_back(seen.keys())
	check_eq(pool.heroes.size(), 18, "放回来以后又是 18 个")
	pool.put_back([null, pool.heroes[0]])
	check_eq(pool.heroes.size(), 18, "空位和已经在池里的不会重复放")


func test_star_odds() -> void:
	var counts := PackedInt32Array([0, 0, 0, 0, 0, 0])
	var pool: HeroPool = _pool(7)
	for k in 4000:
		var got: Array = pool.draw_shop(1, PackedFloat64Array([50, 40, 10, 0, 0]))
		counts[got[0].star] += 1
		pool.put_back(got)
	check(absf(counts[1] / 4000.0 - 0.5) < 0.03, "1 星约 50%%：%d" % counts[1])
	check(absf(counts[2] / 4000.0 - 0.4) < 0.03, "2 星约 40%%：%d" % counts[2])
	check(absf(counts[3] / 4000.0 - 0.1) < 0.02, "3 星约 10%%：%d" % counts[3])
	check_eq(counts[4] + counts[5], 0, "概率为 0 的不出现")


func test_empty_star_falls_to_higher_then_lower() -> void:
	var pool: HeroPool = _pool()
	check_eq(_stars(pool.draw_shop(4, _odds(1))), [1, 1, 1, 2], "1 星只有 3 个，抽空后给 2 星")
	pool = _pool()
	check_eq(_stars(pool.draw_shop(4, _odds(5))), [5, 5, 5, 4], "5 星抽空后没有更高的，给 4 星")


func test_reward_floor() -> void:
	var pool: HeroPool = _pool()
	var got: Array = pool.draw_reward(3, 4, 5)
	check(got.size() == 3 and _stars(got).min() >= 4, "4 星及以上三选一：%s" % [_stars(got)])
	got = pool.draw_reward(3, 1, 2)
	check(got.size() == 3 and _stars(got).max() <= 2, "1～2 星三选一：%s" % [_stars(got)])


func test_reward_when_pool_is_short() -> void:
	var pool: HeroPool = _pool()
	pool.heroes = pool.heroes.filter(func(d: UnitDef) -> bool: return d.star <= 3 or d.id == "hero_shaolin_fangzhang")
	check_eq(_stars(pool.draw_reward(3, 4, 5)), [5], "只有 1 个符合就给 1 个")
	check_eq(_stars(pool.draw_reward(3, 4, 5)), [3, 3, 3], "一个都没有就降一星")
	pool = _pool()
	pool.heroes = pool.heroes.filter(func(d: UnitDef) -> bool: return d.star >= 3)
	check_eq(_stars(pool.draw_reward(3, 1, 2)), [3, 3, 3], "低星早被买光，就给剩下的里面最低的")
	pool.heroes = []
	check_eq(pool.draw_reward(3, 1, 2), [], "卡池全空就没有奖励")
