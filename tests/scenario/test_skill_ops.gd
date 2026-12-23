extends SkillTestCase

## 每个登记过的触发器、选择器、条件、效果各一个行为测试（设计文档 8.3）。
## 命名固定为 test_<类别>_<登记名>，最后一个测试会核对有没有漏掉的。

const HIT: Array = [{"op": "damage", "base": 100}]


func _mp_skill(target: Dictionary, extra: Dictionary = {}) -> SkillDef:
	var raw: Dictionary = {"trigger": "mp_full", "target": target, "effects": HIT}
	raw.merge(extra, true)
	return skill(raw)


## 放一个满蓝的施法者，跑一帧，返回放出来没有
func _cast_once(sim: BattleSim, i: int) -> bool:
	fill_mp(sim, i)
	sim.tick()
	return stat(sim, i, S.DONE) > 0


# ---------- 触发器 ----------

func test_trigger_mp_full() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8, [_mp_skill({"selector": "nearest_enemy"})])
	var e: int = add(sim, ENEMY, 7, 6)
	run(sim, 5)
	check_eq(stat(sim, a, S.TRIGGERED), 0, "内力没满不触发")
	fill_mp(sim, a)
	sim.tick()
	check_near(lost(sim, e), 100.0, "满蓝放出来了")
	check_eq(sim.st.mp[a], 0.0, "放完清空内力")


func test_trigger_combat_start() -> void:
	var sim := new_sim()
	var s := skill({"trigger": "combat_start", "target": {"selector": "nearest_enemy"}, "effects": HIT})
	var a: int = add(sim, ALLY, 7, 8, [s])
	var e: int = add(sim, ENEMY, 7, 6)
	sim.start()
	check_near(lost(sim, e), 0.0, "开战前不放")
	run(sim, 30)
	check_near(lost(sim, e), 100.0, "整场只放一次")
	check_eq(stat(sim, a, S.TRIGGERED), 1, "只触发一次")


func test_trigger_attack_hit() -> void:
	var sim := new_sim()
	var s := skill({"trigger": "attack_hit", "target": {"selector": "event_target"}, "cooldown": 3,
			"effects": [{"op": "apply_buff", "buff": "buff_biaoji"}]})
	var a: int = add(sim, ALLY, 7, 8, [s], {"attack_interval": 1.0})
	var e: int = add(sim, ENEMY, 7, 6)
	run(sim, 10)
	check_eq(stat(sim, a, S.TRIGGERED), 0, "没有普攻就不触发")
	sim.st.attack_cd[a] = 0.0
	sim.tick()
	check(has_buff(sim, e, "buff_biaoji"), "普攻命中后作用在挨打的敌人身上")
	run(sim, 20)
	check_eq(stat(sim, a, S.DONE), 1, "冷却 3 秒内不再放")
	check(stat(sim, a, S.ON_COOLDOWN) >= 1, "记下冷却中的中止")


func test_trigger_attack_hit_chance() -> void:
	var sim := new_sim()
	var s := skill({"trigger": "attack_hit", "trigger_params": {"chance": 0.3}, "target": {"selector": "event_target"}, "effects": HIT})
	var a: int = add(sim, ALLY, 7, 8, [s], {"attack_interval": 0.1})
	add(sim, ENEMY, 7, 6, [], {"hp": 1000000.0})
	sim.st.attack_cd[a] = 0.0
	run(sim, 1000)
	var ratio: float = stat(sim, a, S.TRIGGERED) / 1000.0
	check(ratio > 0.24 and ratio < 0.36, "概率 0.3，实际 %.3f" % ratio)


func test_trigger_hp_below() -> void:
	var sim := new_sim()
	var s := skill({"trigger": "hp_below", "trigger_params": {"ratio": 0.5}, "target": {"selector": "self"},
			"effects": [{"op": "heal", "base": 6000}]})
	var a: int = add(sim, ALLY, 7, 8, [s])
	add(sim, ENEMY, 7, 6)
	sim.st.hp[a] = HP * 0.5
	run(sim, 3)
	check_eq(stat(sim, a, S.TRIGGERED), 0, "正好等于阈值不算跌破")
	sim.st.hp[a] = HP * 0.4
	run(sim, 3)
	check_near(sim.st.hp[a], HP, "跌破阈值时放出来")
	sim.st.hp[a] = HP * 0.3
	run(sim, 30)
	check_eq(stat(sim, a, S.DONE), 1, "一场只放一次")


func test_trigger_ally_died() -> void:
	var sim := new_sim()
	var s := skill({"trigger": "ally_died", "trigger_params": {"radius": 3}, "target": {"selector": "event_target", "range": 6}, "effects": HIT})
	var near: int = add(sim, ALLY, 7, 9, [s])
	var far: int = add(sim, ALLY, 1, 9, [s])
	var victim: int = add(sim, ALLY, 7, 7, [], {"hp": 10.0})
	var killer: int = add(sim, ENEMY, 7, 6)
	add(sim, ENEMY, 8, 6)
	sim.st.attack_cd[killer] = 0.0
	sim.tick()
	check_eq(sim.st.alive[victim], 0, "前提：队友被打死")
	check_near(lost(sim, killer), 0.0, "当帧还没反应")
	freeze(sim, killer)
	sim.tick()
	check_near(lost(sim, killer), 100.0, "下一帧打的是击杀者")
	check_eq(stat(sim, near, S.DONE), 1, "半径内的放")
	check_eq(stat(sim, far, S.TRIGGERED), 0, "半径外的不触发")


func test_trigger_periodic() -> void:
	var sim := new_sim()
	var s := skill({"trigger": "periodic", "trigger_params": {"interval": 2}, "target": {"selector": "nearest_enemy"}, "effects": HIT})
	add(sim, ALLY, 7, 8, [s])
	var e: int = add(sim, ENEMY, 7, 6)
	run(sim, 19)
	check_near(lost(sim, e), 0.0, "1.9 秒时还没到")
	run(sim, 46)
	check_near(lost(sim, e), 300.0, "6.5 秒内放 3 次")


func test_trigger_ally_cast() -> void:
	var sim := new_sim()
	var opener := _mp_skill({"selector": "nearest_enemy"}, {"tags": ["skill_knockback"]})
	var follow := skill({"id": "skill_follow", "trigger": "ally_cast", "trigger_params": {"skill_tags": ["skill_knockback"], "radius": 4},
			"target": {"selector": "event_target", "range": 6}, "effects": [{"op": "damage", "base": 30}], "cooldown": 4})
	var a: int = add(sim, ALLY, 5, 8, [opener])
	var b: int = add(sim, ALLY, 7, 8, [follow])
	var e: int = add(sim, ENEMY, 5, 6)
	add(sim, ENEMY, 8, 7)
	_cast_once(sim, a)
	check_near(lost(sim, e), 100.0, "第一帧只有队友那一招")
	sim.tick()
	check_near(lost(sim, e), 130.0, "下一帧对同一个目标追加一招")
	check_eq(stat(sim, b, S.COMBO), 1, "记为连携")


# ---------- 目标选择器 ----------

func test_selector_self() -> void:
	var sim := new_sim()
	var s := _mp_skill({"selector": "self"}, {"effects": [{"op": "heal", "base": 500}]})
	var a: int = add(sim, ALLY, 7, 8, [s])
	var other: int = add(sim, ALLY, 8, 8)
	add(sim, ENEMY, 7, 2)
	sim.st.hp[a] = 5000.0
	sim.st.hp[other] = 1000.0
	check(_cast_once(sim, a), "放出来了")
	check_near(sim.st.hp[a], 5500.0, "治的是自己")
	check_near(sim.st.hp[other], 1000.0, "没有治别人")


func test_selector_attack_target() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8, [_mp_skill({"selector": "attack_target"})])
	var near: int = add(sim, ENEMY, 7, 7)
	# 远程普攻打离城门最近的；near 离得近，gate 离城门近
	var gate: int = add(sim, ENEMY, 7, 10)
	run(sim, 2)
	check_eq(sim.st.target[a], gate, "前提：普攻目标是离城门近的那个")
	_cast_once(sim, a)
	check_near(lost(sim, gate), 100.0, "打的是普攻目标")
	check_near(lost(sim, near), 0.0, "不是最近的敌人")


func test_selector_event_target() -> void:
	var sim := new_sim()
	var s := skill({"trigger": "hp_below", "trigger_params": {"ratio": 0.9}, "target": {"selector": "event_target", "range": 3}, "effects": HIT})
	var a: int = add(sim, ALLY, 7, 8, [s])
	add(sim, ENEMY, 7, 7)
	var far: int = add(sim, ENEMY, 7, 4, [], {"atk": 2000.0})
	sim.st.attack_cd[far] = 0.0
	run(sim, 3)
	check(lost(sim, a) > 0.0, "前提：被远处的敌人打了")
	check_eq(stat(sim, a, S.DONE), 0, "事件目标在 4 格外，范围 3 够不着，不放")
	sim.relocate(far, at(sim, 7, 5), 0.0)
	run(sim, 2)
	check_near(lost(sim, far), 100.0, "进了范围就放，打的是打过自己的那个")


func test_selector_nearest_enemy() -> void:
	_check_single("nearest_enemy", 0)


func test_selector_farthest_enemy() -> void:
	_check_single("farthest_enemy", 1)


func test_selector_closest_to_gate_enemy() -> void:
	_check_single("closest_to_gate_enemy", 2)


## 三个敌人：0 最近、1 最远、2 离城门最近；范围外还有一个更远的
func _check_single(selector: String, expected: int) -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 4, 7, [_mp_skill({"selector": selector, "range": 5})])
	var es: Array[int] = [add(sim, ENEMY, 4, 6), add(sim, ENEMY, 4, 2), add(sim, ENEMY, 6, 10), add(sim, ENEMY, 12, 7)]
	var ds: Array[int] = []
	for e in es:
		ds.append(sim.map.distance(sim.st.cell[a], sim.st.cell[e]))
	check(ds[0] < ds[2] and ds[2] < ds[1] and ds[1] <= 5 and ds[3] > 5, "前提：距离 %s" % [ds])
	_cast_once(sim, a)
	for k in es.size():
		check_near(lost(sim, es[k]), 100.0 if k == expected else 0.0, "%s：第 %d 个敌人" % [selector, k])


func test_selector_lowest_hp_ally() -> void:
	var sim := new_sim()
	var s := _mp_skill({"selector": "lowest_hp_ally", "range": 3}, {"effects": [{"op": "heal", "base": 100}]})
	var a: int = add(sim, ALLY, 7, 8, [s])
	var hurt: int = add(sim, ALLY, 8, 8)
	var worst: int = add(sim, ALLY, 6, 8)
	var out: int = add(sim, ALLY, 13, 8)
	add(sim, ENEMY, 7, 2)
	sim.st.hp[hurt] = 6000.0
	sim.st.hp[worst] = 5000.0
	sim.st.hp[out] = 100.0
	_cast_once(sim, a)
	check_near(sim.st.hp[worst], 5100.0, "治范围内血量比例最低的")
	check_near(sim.st.hp[hurt], 6000.0, "其他人不动")
	check_near(sim.st.hp[out], 100.0, "范围外的不算")


func test_selector_enemies_around_target() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8, [_mp_skill({"selector": "enemies_around_target", "radius": 1, "min_count": 3})])
	var center: int = add(sim, ENEMY, 7, 6)
	var side: int = add(sim, ENEMY, 8, 6)
	var away: int = add(sim, ENEMY, 10, 6)
	sim.st.target[a] = center
	run(sim, 1)
	check_eq(sim.st.target[a], center, "前提：普攻目标是中间那个")
	check(not _cast_once(sim, a), "只有 2 个，不到 min_count，不放")
	check_eq(sim.st.mp[a], 100.0, "内力保持满")
	var third: int = add(sim, ENEMY, 6, 6)
	sim.tick()
	for e in [center, side, third]:
		check_near(lost(sim, e), 100.0, "半径内的都打到")
	check_near(lost(sim, away), 0.0, "半径外的不打")


func test_selector_densest_enemies() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8, [_mp_skill({"selector": "densest_enemies", "range": 5, "radius": 1})])
	var alone: int = add(sim, ENEMY, 7, 7)
	var crowd: Array[int] = [add(sim, ENEMY, 5, 4), add(sim, ENEMY, 6, 4), add(sim, ENEMY, 4, 4)]
	_cast_once(sim, a)
	for e in crowd:
		check_near(lost(sim, e), 100.0, "打人最多的那一堆")
	check_near(lost(sim, alone), 0.0, "不打落单的")


func test_selector_allies_around_self() -> void:
	var sim := new_sim()
	var s := _mp_skill({"selector": "allies_around_self", "radius": 2}, {"effects": [{"op": "heal", "base": 100}]})
	var a: int = add(sim, ALLY, 7, 8, [s])
	var near: int = add(sim, ALLY, 9, 8)
	var far: int = add(sim, ALLY, 10, 8)
	var full: int = add(sim, ALLY, 6, 8)
	add(sim, ENEMY, 7, 2)
	for u in [a, near, far]:
		sim.st.hp[u] = 5000.0
	_cast_once(sim, a)
	check_near(sim.st.hp[a], 5100.0, "包括自己")
	check_near(sim.st.hp[near], 5100.0, "半径内的友军")
	check_near(sim.st.hp[far], 5000.0, "半径外的不算")
	check_near(sim.st.hp[full], HP, "满血的不算有效目标")


# ---------- 条件 ----------

## 同一个局面只改条件涉及的那一项，看放不放
func _condition_case(condition: Dictionary, setup: Callable) -> bool:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8, [_mp_skill({"selector": "nearest_enemy", "range": 6}, {"conditions": [condition]})])
	add(sim, ENEMY, 7, 6)
	setup.call(sim, a)
	var cast: bool = _cast_once(sim, a)
	if not cast:
		check_eq(sim.st.mp[a], 100.0, "条件不满足时内力保持满")
		check_eq(stat(sim, a, S.CONDITION_FAILED), 1, "记下中止原因")
	return cast


func test_condition_self_hp_below() -> void:
	var c: Dictionary = {"type": "self_hp_below", "ratio": 0.5}
	check(not _condition_case(c, func(_s, _a): pass), "满血时不放")
	check(_condition_case(c, func(s, a): s.st.hp[a] = 4000.0), "四成血时放")


func test_condition_self_hp_above() -> void:
	var c: Dictionary = {"type": "self_hp_above", "ratio": 0.5}
	check(_condition_case(c, func(_s, _a): pass), "满血时放")
	check(not _condition_case(c, func(s, a): s.st.hp[a] = 4000.0), "四成血时不放")


func test_condition_enemies_near() -> void:
	var c: Dictionary = {"type": "enemies_near", "radius": 2, "count": 2}
	check(not _condition_case(c, func(s, _a): add(s, ENEMY, 7, 3)), "2 格内只有 1 个敌人，不放")
	check(_condition_case(c, func(s, _a): add(s, ENEMY, 8, 7)), "2 格内有 2 个敌人，放")


func test_condition_allies_near() -> void:
	var c: Dictionary = {"type": "allies_near", "radius": 2, "count": 1}
	check(not _condition_case(c, func(s, _a): add(s, ALLY, 11, 8)), "自己不算，2 格内没有别的友军，不放")
	check(_condition_case(c, func(s, _a): add(s, ALLY, 9, 8)), "2 格内有友军，放")


func test_condition_self_has_buff() -> void:
	var c: Dictionary = {"type": "self_has_buff", "buff": "buff_kuangbao"}
	check(not _condition_case(c, func(_s, _a): pass), "没有狂暴时不放")
	check(_condition_case(c, func(s, a): s.buffs.apply(a, data.buff("buff_kuangbao"), a, 1, 0.0)), "有狂暴时放")


func test_condition_self_no_buff() -> void:
	var c: Dictionary = {"type": "self_no_buff", "buff": "buff_kuangbao"}
	check(_condition_case(c, func(_s, _a): pass), "没有狂暴时放")
	check(not _condition_case(c, func(s, a): s.buffs.apply(a, data.buff("buff_kuangbao"), a, 1, 0.0)), "有狂暴时不放")


# ---------- 效果 ----------

## 一个施法者对正前方 2 格的敌人放一招，返回 [sim, 施法者, 敌人]
func _effect_on_enemy(effects: Array, enemy: Dictionary = {}, caster: Dictionary = {}) -> Array:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8, [_mp_skill({"selector": "nearest_enemy"}, {"effects": effects})], caster)
	var e: int = add(sim, ENEMY, 7, 6, [], enemy)
	return [sim, a, e]


func test_effect_damage() -> void:
	# 威力 = 50 + 100 × 2 = 250；外功防御 100 → 减半
	var r: Array = _effect_on_enemy([{"op": "damage", "type": "external", "base": 50, "ratio": 2}], {"def_ext": 100.0})
	_cast_once(r[0], r[1])
	check_near(lost(r[0], r[2]), 125.0, "外功：按 atk 算，用外功防御减免")
	# 内功按 iat：50 + 50 × 2 = 150；内功防御 50 → ÷ 1.5
	r = _effect_on_enemy([{"op": "damage", "type": "internal", "base": 50, "ratio": 2}], {"def_ext": 900.0, "def_int": 50.0})
	_cast_once(r[0], r[1])
	check_near(lost(r[0], r[2]), 100.0, "内功：按 iat 算，用内功防御减免")
	r = _effect_on_enemy([{"op": "damage", "type": "internal", "ratio": 1, "scale": "atk"}])
	_cast_once(r[0], r[1])
	check_near(lost(r[0], r[2]), 100.0, "写了 scale 就按写的算")


func test_effect_heal() -> void:
	var sim := new_sim()
	var s := _mp_skill({"selector": "self"}, {"effects": [{"op": "heal", "base": 100, "ratio": 2, "min_missing_ratio": 0.2}]})
	var a: int = add(sim, ALLY, 7, 8, [s])
	add(sim, ENEMY, 7, 2)
	sim.st.hp[a] = HP * 0.85
	check(not _cast_once(sim, a), "只缺 15%，不到 min_missing_ratio，不放")
	sim.st.hp[a] = HP * 0.7
	sim.tick()
	check_near(sim.st.hp[a], 7200.0, "回 100 + 50 × 2 = 200")


func test_effect_shield() -> void:
	var sim := new_sim()
	var s := _mp_skill({"selector": "self"}, {"effects": [{"op": "shield", "base": 300, "duration": 2}]})
	var a: int = add(sim, ALLY, 7, 8, [s])
	var e: int = add(sim, ENEMY, 7, 6)
	check(_cast_once(sim, a), "放出来了")
	sim.hurt(a, 200.0, e, 0)
	check_near(lost(sim, a), 0.0, "先扣护盾")
	sim.hurt(a, 200.0, e, 0)
	check_near(lost(sim, a), 100.0, "护盾扣完再扣气血")
	_cast_once(sim, a)
	fill_mp(sim, a)
	sim.tick()
	check_eq(stat(sim, a, S.DONE), 2, "护盾还是满的，不重复放")
	run(sim, 1)
	freeze(sim, e)
	sim.st.mp[a] = 0.0
	run(sim, 25)
	sim.hurt(a, 50.0, e, 0)
	check_near(lost(sim, a), 150.0, "过期以后护盾不再挡伤害")


func test_effect_apply_buff() -> void:
	var r: Array = _effect_on_enemy([{"op": "apply_buff", "buff": "buff_zhongdu", "stacks": 2}])
	_cast_once(r[0], r[1])
	var sim: BattleSim = r[0]
	var b: int = sim.buffs.find(r[2], data.buff("buff_zhongdu"))
	check(b >= 0 and sim.buffs.stacks[b] == 2, "一次加 2 层")
	for k in 3:
		fill_mp(sim, r[1])
		sim.tick()
	check_eq(sim.buffs.stacks[b], 5, "叠到上限 5 层为止")


func test_effect_remove_buff() -> void:
	var sim := new_sim()
	var cleanse := _mp_skill({"selector": "self"}, {"effects": [{"op": "remove_buff", "kind": "debuff", "count": 1}]})
	var a: int = add(sim, ALLY, 7, 8, [cleanse])
	add(sim, ENEMY, 7, 6)
	check(not _cast_once(sim, a), "身上没有减益时不放")
	sim.buffs.apply(a, data.buff("buff_pofang"), a, 1, sim.time)
	sim.buffs.apply(a, data.buff("buff_biaoji"), a, 1, sim.time)
	sim.buffs.apply(a, data.buff("buff_tongchou"), a, 1, sim.time)
	sim.tick()
	check_eq(int(has_buff(sim, a, "buff_pofang")) + int(has_buff(sim, a, "buff_biaoji")), 1, "只去掉 1 个减益")
	check(has_buff(sim, a, "buff_tongchou"), "增益留着")
	var r: Array = _effect_on_enemy([{"op": "remove_buff", "kind": "buff"}])
	sim = r[0]
	sim.buffs.apply(r[2], data.buff("buff_kuangbao"), r[2], 1, 0.0)
	_cast_once(sim, r[1])
	check(not has_buff(sim, r[2], "buff_kuangbao"), "驱散敌人的增益")


func test_effect_mp_change() -> void:
	var r: Array = _effect_on_enemy([{"op": "mp_change", "amount": -30}])
	check(not _cast_once(r[0], r[1]), "敌人没有内力可削，不放")
	r[0].st.mp[r[2]] = 50.0
	r[0].tick()
	check_near(r[0].st.mp[r[2]], 20.0, "削掉 30 内力")
	var sim := new_sim()
	var s := skill({"trigger": "periodic", "trigger_params": {"interval": 1}, "target": {"selector": "allies_around_self", "radius": 2},
			"effects": [{"op": "mp_change", "amount": 40}]})
	add(sim, ALLY, 7, 8, [s])
	var b: int = add(sim, ALLY, 8, 8)
	add(sim, ENEMY, 7, 6)
	run(sim, 10)
	check_near(sim.st.mp[b], 40.0, "给友军回内力")


func test_effect_knockback() -> void:
	var r: Array = _effect_on_enemy([{"op": "knockback", "distance": 2}])
	var sim: BattleSim = r[0]
	var from: int = sim.st.cell[r[2]]
	var before: int = sim.map.distance(sim.st.cell[r[1]], from)
	_cast_once(sim, r[1])
	check_eq(sim.map.distance(sim.st.cell[r[1]], sim.st.cell[r[2]]), before + 2, "推远 2 格")
	check_eq(sim.st.occupant[from], -1, "原来的格子空出来")
	check_eq(sim.st.occupant[sim.st.cell[r[2]]], r[2], "新格子记上")


func test_effect_dash_to_target() -> void:
	var r: Array = _effect_on_enemy([{"op": "dash_to_target"}, {"op": "damage", "base": 100}])
	var sim: BattleSim = r[0]
	sim.relocate(r[2], at(sim, 7, 4), 0.0)
	_cast_once(sim, r[1])
	check_eq(sim.map.distance(sim.st.cell[r[1]], sim.st.cell[r[2]]), 1, "突进到目标身边")
	check_near(lost(sim, r[2]), 100.0, "然后执行后面的效果")


## 登记了却没有行为测试的，在这里报出来
func test_every_registered_op_has_a_behaviour_test() -> void:
	var prefixes: Array[String] = ["trigger", "selector", "condition", "effect"]
	var sets: Array = SkillRegistry.all()
	for k in sets.size():
		for name in sets[k].names():
			check(has_method("test_%s_%s" % [prefixes[k], name]), "%s %s 没有行为测试" % [sets[k].title, name])
