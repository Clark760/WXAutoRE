extends SkillTestCase

## 直接连携的护栏（设计文档 7.7、10.2）。

## 起手：对最近的敌人放一招带"击退"标签的功法
func _opener(extra: Dictionary = {}) -> SkillDef:
	var raw: Dictionary = {"id": "skill_opener", "tags": ["skill_knockback"], "trigger": "mp_full",
			"target": {"selector": "nearest_enemy", "range": 6}, "effects": [{"op": "damage", "base": 100}]}
	raw.merge(extra, true)
	return skill(raw)


## 接招：监听"击退"，对同一个目标追加伤害
func _follow(extra: Dictionary = {}) -> SkillDef:
	var raw: Dictionary = {"id": "skill_follow", "trigger": "ally_cast",
			"trigger_params": {"skill_tags": ["skill_knockback"], "radius": 3},
			"target": {"selector": "event_target", "range": 6}, "effects": [{"op": "damage", "base": 10}], "cooldown": 3}
	raw.merge(extra, true)
	return skill(raw)


func _open(sim: BattleSim, a: int) -> void:
	fill_mp(sim, a)
	run(sim, 2)


func test_out_of_radius_does_not_respond() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 4, 8, [_opener()])
	var near: int = add(sim, ALLY, 7, 8, [_follow()])
	var far: int = add(sim, ALLY, 8, 8, [_follow()])
	add(sim, ENEMY, 5, 5)
	_open(sim, a)
	check_eq(stat(sim, near, S.COMBO), 1, "3 格的接上")
	check_eq(stat(sim, far, S.TRIGGERED), 0, "4 格的不触发")


func test_cooldown() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 4, 8, [_opener()])
	var b: int = add(sim, ALLY, 5, 8, [_follow()])
	add(sim, ENEMY, 5, 5)
	_open(sim, a)
	_open(sim, a)
	check_eq(stat(sim, a, S.DONE), 2, "前提：队友放了两次")
	check_eq(stat(sim, b, S.COMBO), 1, "冷却中只接一次")
	check_eq(stat(sim, b, S.ON_COOLDOWN), 1, "记下冷却中")
	run(sim, 30)
	_open(sim, a)
	check_eq(stat(sim, b, S.COMBO), 2, "冷却好了再接")


func test_combo_does_not_chain() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 4, 8, [_opener()])
	# 两个人的连携技自己也带"击退"标签，如果不拦就会互相引发
	var b: int = add(sim, ALLY, 5, 8, [_follow({"tags": ["skill_knockback"]})])
	var e: int = add(sim, ENEMY, 5, 5)
	var c: int = add(sim, ALLY, 7, 8, [_follow({"tags": ["skill_knockback"], "trigger_params": {"skill_tags": ["skill_knockback"], "radius": 2}})])
	fill_mp(sim, a)
	run(sim, 20)
	check_eq(stat(sim, b, S.COMBO), 1, "b 接队友的起手")
	check(sim.map.distance(sim.st.cell[b], sim.st.cell[c]) <= 2 and sim.map.distance(sim.st.cell[a], sim.st.cell[c]) > 2, "前提：c 只够得着 b")
	check_eq(stat(sim, c, S.TRIGGERED), 0, "连携技不再引出连携")
	check_near(lost(sim, e), 110.0, "一共只有两招")


func test_at_most_two_responses_nearest_first() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 4, 8, [_opener()])
	var third: int = add(sim, ALLY, 7, 8, [_follow()])
	var first: int = add(sim, ALLY, 5, 8, [_follow()])
	var second: int = add(sim, ALLY, 6, 8, [_follow()])
	var e: int = add(sim, ENEMY, 5, 5)
	_open(sim, a)
	check_eq(stat(sim, first, S.COMBO) + stat(sim, second, S.COMBO), 2, "近的两个接上")
	check_eq(stat(sim, third, S.COMBO), 0, "第三个不接")
	check_near(lost(sim, e), 120.0, "起手 + 两次追加")


## 近的接不了（冷却中、放不出来），名额让给后面的
func test_failed_response_does_not_use_a_slot() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 4, 8, [_opener()])
	var blocked: int = add(sim, ALLY, 5, 8, [_follow()])
	var second: int = add(sim, ALLY, 6, 8, [_follow()])
	var third: int = add(sim, ALLY, 7, 8, [_follow()])
	add(sim, ENEMY, 5, 5)
	sim.buffs.apply(blocked, data.buff("buff_fengmai"), a, 1, 0.0)
	_open(sim, a)
	check_eq(stat(sim, blocked, S.COMBO), 0, "被封脉的接不了")
	check_eq(stat(sim, second, S.COMBO) + stat(sim, third, S.COMBO), 2, "后面两个补上")


func test_dead_target_is_not_hit() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 4, 8, [_opener()])
	var b: int = add(sim, ALLY, 5, 8, [_follow()])
	add(sim, ENEMY, 5, 5, [], {"hp": 50.0})
	var other: int = add(sim, ENEMY, 8, 5)
	_open(sim, a)
	check_eq(stat(sim, b, S.TRIGGERED), 1, "前提：触发了")
	check_eq(stat(sim, b, S.CAST), 0, "目标已经被打死，不放")
	check_eq(stat(sim, b, S.NO_TARGET), 1, "记下没有有效目标")
	check_near(lost(sim, other), 0.0, "也不会换人打")


func test_target_out_of_range_is_not_hit() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 4, 8, [_opener()])
	var b: int = add(sim, ALLY, 5, 9, [_follow({"target": {"selector": "event_target", "range": 2}})])
	add(sim, ENEMY, 4, 4)
	_open(sim, a)
	check_eq(stat(sim, b, S.TRIGGERED), 1, "前提：触发了")
	check_eq(stat(sim, b, S.CAST), 0, "接招的人够不着目标，不放")


## 弟子放带标签的功法，不引出连携
func test_disciple_does_not_start_combo() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 4, 8, [_opener()], {"kind": "disciple", "is_combo_hero": false})
	var b: int = add(sim, ALLY, 5, 8, [_follow()])
	add(sim, ENEMY, 5, 5)
	_open(sim, a)
	check_eq(stat(sim, a, S.DONE), 1, "前提：弟子放出来了")
	check_eq(stat(sim, b, S.TRIGGERED), 0, "侠客不接弟子的招")


## 敌人放的功法不会引出我方连携
func test_enemy_cast_is_ignored() -> void:
	var sim := new_sim()
	var b: int = add(sim, ALLY, 5, 8, [_follow()])
	var e: int = add(sim, ENEMY, 5, 7, [_opener()], {"is_combo_hero": true})
	_open(sim, e)
	check_eq(stat(sim, e, S.DONE), 1, "前提：敌人放出来了")
	check_eq(stat(sim, b, S.TRIGGERED), 0, "不接敌人的招")


## 只写 JSON 的 Mod：新侠客带新功法、新状态，还把本体"剑气追击"改成接掌法，两边能直接连上
func test_mod_hero_combos_with_base_hero() -> void:
	var modded: GameData = ModLoader.load_game_data(PackedStringArray(["res://mods"]),
			PackedStringArray(["res://tests/fixtures/mod_roots/new_skills"]))
	check_eq(modded.problem_lines().size(), 0, "Mod 数据没有问题：%s" % "；".join(modded.problem_lines()))
	if modded.unit("hero_new_fire") == null:
		return
	var sim := new_sim()
	var fire: int = sim.add_unit(modded.unit("hero_new_fire"), ALLY, at(sim, 7, 8))
	var shouzuo: int = sim.add_unit(modded.unit("hero_wudang_shouzuo"), ALLY, at(sim, 8, 9))
	for u in [fire, shouzuo]:
		freeze(sim, u)
	var e: int = add(sim, ENEMY, 7, 6, [], {"hp": 100000.0})
	for u in [fire, shouzuo]:
		sim.st.crit[u] = 0.0
	fill_mp(sim, fire)
	run(sim, 45)
	check_eq(stat(sim, fire, S.DONE), 1, "新功法放出来")
	check_eq(stat(sim, shouzuo, S.COMBO, 1), 1, "被改过的剑气追击接上新侠客的掌法")
	check_near(lost(sim, e), 200.0 + 300.0 + 4 * 50.0, "新功法 + 改过的追击 + 4 跳灼烧")


## 本体数据里的搭配：罗汉僧一掌打退并定身 → 剑童首座追击、独行刀客跟上，暗器师的破穴钉也有了目标
func test_base_heroes_combo() -> void:
	var sim := new_sim()
	var luohan: int = sim.add_unit(data.unit("hero_shaolin_luohan"), ALLY, at(sim, 7, 8))
	var shouzuo: int = sim.add_unit(data.unit("hero_wudang_shouzuo"), ALLY, at(sim, 8, 8))
	var daoke: int = sim.add_unit(data.unit("hero_free_daoke"), ALLY, at(sim, 6, 8))
	var anqi: int = sim.add_unit(data.unit("hero_tangmen_anqi"), ALLY, at(sim, 7, 10))
	for u in [luohan, shouzuo, daoke, anqi]:
		freeze(sim, u)
	var e: int = add(sim, ENEMY, 7, 7, [], {"hp": 100000.0})
	fill_mp(sim, luohan)
	fill_mp(sim, anqi)
	run(sim, 3)
	check_eq(stat(sim, luohan, S.DONE), 1, "伏魔掌放出来")
	check(has_buff(sim, e, "buff_dingshen"), "目标被定身")
	check_eq(stat(sim, shouzuo, S.COMBO, 1), 1, "剑气追击接上")
	check_eq(stat(sim, daoke, S.COMBO, 1), 1, "乘势斩接上")
	check(has_buff(sim, e, "buff_pofang"), "乘势斩破开防御")
	check_eq(stat(sim, anqi, S.DONE), 1, "破穴钉等到了被定身的目标")
