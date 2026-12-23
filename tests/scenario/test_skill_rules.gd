extends SkillTestCase

## 功法不乱放（设计文档 7.5、7.6、10.2），以及 Buff、控制、护盾的规则。

const HIT: Array = [{"op": "damage", "base": 100}]


func _mp_skill(target: Dictionary, effects: Array = HIT, extra: Dictionary = {}) -> SkillDef:
	var raw: Dictionary = {"trigger": "mp_full", "target": target, "effects": effects}
	raw.merge(extra, true)
	return skill(raw)


# ---------- 不乱放 ----------

func test_heal_is_held_when_everyone_is_healthy() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8, [data.skill("skill_wudang_huichun")])
	add(sim, ALLY, 8, 8)
	add(sim, ENEMY, 7, 2)
	fill_mp(sim, a)
	run(sim, 100)
	check_eq(stat(sim, a, S.CAST), 0, "全员满血，10 秒里一次都不放")
	check_eq(sim.st.mp[a], 100.0, "内力保持满")
	check_eq(stat(sim, a, S.NO_TARGET), 1, "连续等待只记一次原因，不会每帧刷")


func test_area_damage_needs_enemies_in_range() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 9, [_mp_skill({"selector": "densest_enemies", "range": 4, "radius": 2})])
	add(sim, ENEMY, 7, 2)
	fill_mp(sim, a)
	run(sim, 50)
	check_eq(stat(sim, a, S.CAST), 0, "范围内没有敌人，不放")
	check_eq(sim.st.mp[a], 100.0, "内力保持满")


func test_unstackable_buff_is_not_repeated() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8, [_mp_skill({"selector": "nearest_enemy"}, [{"op": "apply_buff", "buff": "buff_pofang"}])])
	add(sim, ENEMY, 7, 6)
	fill_mp(sim, a)
	sim.tick()
	check_eq(stat(sim, a, S.DONE), 1, "第一次放出来")
	fill_mp(sim, a)
	run(sim, 24)
	check_eq(stat(sim, a, S.DONE), 1, "破防 5 秒，还剩一半以上时不重复上")
	run(sim, 3)
	check_eq(stat(sim, a, S.DONE), 2, "剩不到一半时可以续上")


## 状态媒介：射程内没有带指定状态的敌人就不放，出现了马上放，而且只打带状态的那个。
func test_status_medium() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8, [data.skill("skill_tangmen_poxue")])
	var near: int = add(sim, ENEMY, 7, 7)
	var rooted: int = add(sim, ENEMY, 7, 4)
	fill_mp(sim, a)
	run(sim, 20)
	check_eq(stat(sim, a, S.CAST), 0, "没有被定身的敌人，攥着不放")
	sim.buffs.apply(rooted, data.buff("buff_dingshen"), a, 1, sim.time)
	sim.tick()
	check(lost(sim, rooted) > 0.0, "有人被定身，马上放")
	check_near(lost(sim, near), 0.0, "不打没被定身的")


func test_silence_blocks_then_releases() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8, [_mp_skill({"selector": "nearest_enemy"})])
	add(sim, ENEMY, 7, 6)
	sim.tick()
	sim.buffs.apply(a, data.buff("buff_fengmai"), a, 1, sim.time)
	fill_mp(sim, a)
	run(sim, 29)
	check_eq(stat(sim, a, S.CAST), 0, "封脉 3 秒内不放")
	check_eq(stat(sim, a, S.CONTROLLED), 1, "记下被控制")
	sim.tick()
	check_eq(stat(sim, a, S.CAST), 1, "封脉一结束就放")


func test_nothing_fires_before_start_or_after_end() -> void:
	var sim := new_sim()
	var opener := skill({"trigger": "combat_start", "target": {"selector": "nearest_enemy"}, "effects": HIT})
	var a: int = add(sim, ALLY, 7, 8, [opener, _mp_skill({"selector": "nearest_enemy"})])
	var e: int = add(sim, ENEMY, 7, 6)
	fill_mp(sim, a)
	sim.start()
	check_eq(sim.skills.total(S.TRIGGERED), 0, "开战前不触发")
	sim.outcome = BattleSim.Outcome.WIN
	run(sim, 10)
	check_eq(sim.skills.total(S.TRIGGERED), 0, "结算后不触发")
	check_near(lost(sim, e), 0.0, "敌人没掉血")


## 选择器和普攻在射程边界上的判断完全一致
func test_selector_range_matches_attack_range() -> void:
	for col in 15:
		for row in [2, 5, 8]:
			var sim := new_sim()
			var a: int = add(sim, ALLY, 7, 5, [_mp_skill({"selector": "nearest_enemy"})], {"attack_range": 3})
			if col == 7 and row == 5:
				continue
			var e: int = add(sim, ENEMY, col, row)
			fill_mp(sim, a)
			sim.tick()
			check_eq(stat(sim, a, S.DONE) > 0, sim.st.target[a] == e,
					"第 %d 列第 %d 行（距离 %d）" % [col, row, sim.map.distance(sim.st.cell[a], sim.st.cell[e])])


## 7.6 第 7 条：增益类功法附近没有敌人时不放；开战触发的除外。
func test_support_skill_waits_for_enemies() -> void:
	var shield: Array = [{"op": "shield", "base": 100}]
	var sim := new_sim()
	var opener := skill({"id": "skill_opener", "trigger": "combat_start", "target": {"selector": "self"},
			"effects": [{"op": "apply_buff", "buff": "buff_dujing"}]})
	var a: int = add(sim, ALLY, 7, 10, [_mp_skill({"selector": "self"}, shield), opener])
	var e: int = add(sim, ENEMY, 7, 1)
	fill_mp(sim, a)
	run(sim, 20)
	check_eq(stat(sim, a, S.CAST), 0, "敌人在 9 格外，护盾不放")
	check_eq(stat(sim, a, S.CAST, 1), 1, "开战触发的增益照常放")
	sim.relocate(e, at(sim, 7, 5), 0.0)
	run(sim, 2)
	check_eq(stat(sim, a, S.CAST), 1, "敌人进了 6 格，马上放")


func test_interrupted_cast_wastes_mp() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8, [_mp_skill({"selector": "nearest_enemy"}, HIT, {"cast_time": 0.5})])
	var e: int = add(sim, ENEMY, 7, 6)
	fill_mp(sim, a)
	run(sim, 3)
	check_eq(sim.st.state[a], BattleState.UnitState.CASTING, "正在施法")
	check_eq(sim.st.mp[a], 0.0, "开始施法就扣内力")
	sim.buffs.apply(a, data.buff("buff_xuanyun"), a, 1, sim.time)
	run(sim, 10)
	check_near(lost(sim, e), 0.0, "被眩晕打断，没打出来")
	check_eq(stat(sim, a, S.INTERRUPTED), 1, "记下被打断")
	check_eq(sim.st.mp[a], 0.0, "内力不退")


func test_cast_time_then_effect() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8, [_mp_skill({"selector": "nearest_enemy"}, HIT, {"cast_time": 0.5})])
	var e: int = add(sim, ENEMY, 7, 6)
	fill_mp(sim, a)
	run(sim, 5)
	check_near(lost(sim, e), 0.0, "施法 0.5 秒，还没到")
	sim.tick()
	check_near(lost(sim, e), 100.0, "到点生效")


func test_target_lost_during_cast() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8, [_mp_skill({"selector": "nearest_enemy"}, HIT, {"cast_time": 0.5})])
	var e: int = add(sim, ENEMY, 7, 6)
	var other: int = add(sim, ENEMY, 8, 5)
	fill_mp(sim, a)
	run(sim, 2)
	sim.st.hp[e] = 0.0
	run(sim, 8)
	check_eq(stat(sim, a, S.TARGET_LOST), 1, "施法期间目标死了，作废")
	check_near(lost(sim, other), 0.0, "不会临时换人")


func test_mp_cost_and_cooldown() -> void:
	var sim := new_sim()
	var s := skill({"trigger": "periodic", "trigger_params": {"interval": 1}, "target": {"selector": "nearest_enemy"},
			"effects": HIT, "mp_cost": 40, "cooldown": 2.5})
	var a: int = add(sim, ALLY, 7, 8, [s])
	add(sim, ENEMY, 7, 6)
	sim.st.mp[a] = 90.0
	run(sim, 85)
	check_eq(stat(sim, a, S.DONE), 2, "90 点内力够放 2 次，每次 40")
	check_near(sim.st.mp[a], 10.0, "扣了 80")
	check(stat(sim, a, S.ON_COOLDOWN) >= 2, "冷却中的记下来")
	check(stat(sim, a, S.NOT_ENOUGH_MP) >= 1, "内力不够的记下来")


func test_one_cast_per_tick() -> void:
	var sim := new_sim()
	var second := skill({"id": "skill_second", "trigger": "periodic", "trigger_params": {"interval": 1},
			"target": {"selector": "nearest_enemy"}, "effects": HIT})
	var a: int = add(sim, ALLY, 7, 8, [_mp_skill({"selector": "nearest_enemy"}), second])
	var e: int = add(sim, ENEMY, 7, 6)
	run(sim, 9)
	fill_mp(sim, a)
	sim.tick()
	check_near(lost(sim, e), 100.0, "同一帧两个都能放，只放一个")
	sim.tick()
	check_near(lost(sim, e), 200.0, "另一个下一帧补上，不会丢")


func test_mp_gain_from_attack_and_hit() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8)
	var e: int = add(sim, ENEMY, 7, 6)
	sim.st.attack_cd[a] = 0.0
	sim.tick()
	check_near(sim.st.mp[a], 10.0, "普攻命中 +10")
	check_near(sim.st.mp[e], 5.0, "挨打 +5")
	sim.dot_damage(e, 10.0, true, a)
	check_near(sim.st.mp[e], 5.0, "持续伤害不给内力")


# ---------- 控制 ----------

func test_stun_stops_everything() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8, [_mp_skill({"selector": "nearest_enemy"})])
	var e: int = add(sim, ENEMY, 7, 6)
	sim.st.attack_cd[a] = 0.0
	fill_mp(sim, a)
	sim.buffs.apply(a, data.buff("buff_xuanyun"), e, 1, 0.0)
	run(sim, 14)
	check_near(lost(sim, e), 0.0, "眩晕 1.5 秒内不攻击、不放招")
	check_eq(sim.st.state[a], BattleState.UnitState.CONTROLLED, "状态是被控制")
	run(sim, 2)
	check(lost(sim, e) > 0.0, "结束后恢复")


func test_root_stops_moving_but_not_attacking() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8, [], {"attack_range": 1, "move_interval": 0.3})
	var e: int = add(sim, ENEMY, 7, 4)
	sim.st.move_cd[a] = 0.0
	sim.buffs.apply(a, data.buff("buff_dingshen"), e, 1, 0.0)
	var from: int = sim.st.cell[a]
	run(sim, 24)
	check_eq(sim.st.cell[a], from, "定身 2.5 秒内不移动")
	run(sim, 6)
	check(sim.st.cell[a] != from, "结束后继续走")
	var f: int = add(sim, ENEMY, 1, 8)
	var b: int = add(sim, ALLY, 1, 9, [], {"attack_range": 1})
	sim.st.attack_cd[b] = 0.0
	sim.buffs.apply(b, data.buff("buff_dingshen"), f, 1, sim.time)
	run(sim, 2)
	check(lost(sim, f) > 0.0, "定身时照常普攻身边的敌人")


## 嘲讽能把冲城门的死士引开
func test_taunt_pulls_suicider() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 2, 6)
	var e: int = add(sim, ENEMY, 7, 6, [], {"suicider": true, "attack_range": 1, "move_interval": 0.2, "attack_interval": 0.5})
	sim.st.move_cd[e] = 0.0
	sim.st.attack_cd[e] = 0.0
	sim.buffs.apply(e, data.buff("buff_chaofeng"), a, 1, 0.0)
	run(sim, 25)
	check_eq(sim.map.distance(sim.st.cell[a], sim.st.cell[e]), 1, "走到嘲讽它的人身边")
	check(lost(sim, a) > 0.0, "并且打他")
	run(sim, 60)
	check_eq(sim.breach_count, 1, "嘲讽结束后继续冲城门")


func test_immune_unit_ignores_control() -> void:
	var sim := new_sim()
	var stun := with_buff(_mp_skill({"selector": "nearest_enemy"}, [{"op": "apply_buff", "buff": "buff_xuanyun"}]), data.buff("buff_xuanyun"))
	var push := _mp_skill({"selector": "nearest_enemy"}, [{"op": "knockback", "distance": 2}], {"id": "skill_push"})
	var a: int = add(sim, ALLY, 7, 8, [stun, push])
	add(sim, ENEMY, 7, 6, [], {"immune_mask": BuffDef.control_bits(["stun", "knockback"])})
	fill_mp(sim, a)
	run(sim, 10)
	check_eq(sim.skills.total(S.CAST), 0, "对免疫的目标放控制、击退没有意义，不放")


func test_control_is_not_stacked_on_controlled_target() -> void:
	var sim := new_sim()
	var root := _mp_skill({"selector": "nearest_enemy"}, [{"op": "apply_buff", "buff": "buff_dingshen"}])
	var a: int = add(sim, ALLY, 7, 8, [root])
	var near: int = add(sim, ENEMY, 7, 6)
	var next: int = add(sim, ENEMY, 7, 5)
	sim.buffs.apply(near, buff({"id": "buff_other_root", "control": ["root"]}), a, 1, 0.0)
	fill_mp(sim, a)
	sim.tick()
	check(not has_buff(sim, near, "buff_dingshen"), "已经被定住的跳过")
	check(has_buff(sim, next, "buff_dingshen"), "换下一个没被定住的")


# ---------- 击退、突进的边界 ----------

func test_knockback_never_pushes_onto_gate() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8, [_mp_skill({"selector": "nearest_enemy"}, [{"op": "knockback", "distance": 5}])])
	var e: int = add(sim, ENEMY, 7, 9)
	fill_mp(sim, a)
	run(sim, 3)
	check_eq(sim.breach_count, 0, "不会把敌人推上城门")
	check(sim.map.cell_type[sim.st.cell[e]] != BattleMap.CellType.GATE, "停在城门前")


func test_knockback_stops_at_wall_and_units() -> void:
	var rows := PackedStringArray(["E.......#", ".......##", "AAAAAAAA#", "GGG######"])
	var sim := new_sim(rows)
	var a: int = add(sim, ALLY, 3, 2)
	var e: int = add(sim, ENEMY, 5, 2)
	var landed: int = sim.push_cell(sim.st.cell[a], e, 5)
	check_eq(sim.map.cell_type[landed] != BattleMap.CellType.WALL, true, "停在墙前")
	check(sim.map.distance(sim.st.cell[a], landed) < 7, "没有推满 5 格")
	for c in [[6, 2], [6, 1], [5, 1]]:
		if sim.st.occupant[at(sim, c[0], c[1])] < 0:
			add(sim, ENEMY, c[0], c[1])
	check_eq(sim.push_cell(sim.st.cell[a], e, 5), sim.st.cell[e], "后面站满了人，推不动")


func test_dash_does_not_cross_walls() -> void:
	var rows := PackedStringArray(["E...#...E", "....#....", "....#....", "A...#...A", ".........", "GGG######"])
	var sim := new_sim(rows)
	var s := _mp_skill({"selector": "nearest_enemy", "range": 6}, [{"op": "dash_to_target"}, {"op": "damage", "base": 100}])
	var a: int = add(sim, ALLY, 2, 1, [s])
	var e: int = add(sim, ENEMY, 6, 1)
	fill_mp(sim, a)
	run(sim, 10)
	check_eq(stat(sim, a, S.CAST), 0, "隔着墙突不过去，整招不放")
	check_near(lost(sim, e), 0.0, "也不会隔空打")


# ---------- Buff 数值 ----------

func test_buff_modifies_stats_and_expires() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8, [], {"def_ext": 100.0})
	add(sim, ENEMY, 7, 2)
	var b := buff({"duration": 2, "max_stacks": 3, "modifiers": [
		{"stat": "atk", "add": 20, "mult": 0.1}, {"stat": "def", "mult": -0.3}, {"stat": "range", "add": 1},
		{"stat": "attack_speed", "mult": 0.25}, {"stat": "damage_taken", "mult": 0.2}]})
	sim.buffs.apply(a, b, a, 2, sim.time)
	check_near(sim.st.atk[a], (100.0 + 40.0) * 1.2, "2 层：(100 + 20×2) × (1 + 0.1×2)")
	check_near(sim.st.offense[a], sim.st.atk[a], "普攻用新的攻击")
	check_near(sim.st.def_ext[a], 40.0, "防御 -60%")
	check_eq(sim.st.attack_range[a], 6, "射程 +2")
	check_near(sim.st.attack_interval[a], 1.0 / 1.5, "攻速 +50%", 0.001)
	check_near(sim.st.damage_taken[a], 1.4, "受到伤害 +40%", 0.001)
	run(sim, 21)
	check_near(sim.st.atk[a], 100.0, "到期后恢复")
	check_eq(sim.st.attack_range[a], 4, "到期后恢复射程")
	check_eq(sim.st.buff_head[a], -1, "Buff 链清空")


func test_bonus_vs_status() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8)
	var poisoned: int = add(sim, ENEMY, 7, 6)
	var clean: int = add(sim, ENEMY, 8, 6)
	sim.buffs.apply(a, data.buff("buff_dujing"), a, 1, 0.0)
	sim.buffs.apply(poisoned, data.buff("buff_zhongdu"), a, 1, 0.0)
	sim.skill_damage(a, poisoned, 100.0, false, 0)
	sim.skill_damage(a, clean, 100.0, false, 0)
	check_near(lost(sim, poisoned), 140.0, "对中毒的目标 +40%")
	check_near(lost(sim, clean), 100.0, "对别的目标不变")


func test_damage_over_time() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8)
	var e: int = add(sim, ENEMY, 7, 2)
	var b := buff({"duration": 5, "max_stacks": 3, "tick": {"interval": 1, "type": "external", "base": 10, "scale": "atk", "ratio": 0.1}})
	sim.buffs.apply(e, b, a, 2, 0.0)
	run(sim, 45)
	check_near(lost(sim, e), 160.0, "4 跳 × 2 层 ×（10 + 100×0.1）")
	run(sim, 20)
	check_near(lost(sim, e), 200.0, "一共 5 跳，然后结束")


func test_buff_pool_is_reused() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8)
	add(sim, ENEMY, 7, 2)
	for k in 50:
		sim.buffs.apply(a, data.buff("buff_tongchou"), a, 1, sim.time)
		sim.buffs.apply(a, data.buff("buff_dujing"), a, 1, sim.time)
		sim.buffs.clear(a)
	check_eq(sim.buffs.def.size(), 2, "用完的位置重复利用")


func test_death_clears_buffs_and_cast() -> void:
	var sim := new_sim()
	var a: int = add(sim, ALLY, 7, 8, [_mp_skill({"selector": "nearest_enemy"}, HIT, {"cast_time": 1.0})])
	var e: int = add(sim, ENEMY, 7, 6)
	add(sim, ALLY, 1, 8)
	fill_mp(sim, a)
	sim.tick()
	sim.buffs.apply(a, data.buff("buff_tongchou"), a, 1, sim.time)
	sim.st.hp[a] = 0.0
	run(sim, 15)
	check_eq(sim.st.alive[a], 0, "前提：施法者阵亡")
	check_near(lost(sim, e), 0.0, "死了就放不出来")
	check_eq(stat(sim, a, S.INTERRUPTED), 1, "记为被打断")
	check_eq(sim.st.buff_head[a], -1, "Buff 清掉")


## 带功法的场景同一个种子跑 3 次，结果完全一致
func test_determinism_with_skills() -> void:
	var hashes: Array[int] = []
	var casts: Array[int] = []
	for k in 3:
		var sim: BattleSim = ScenarioBuilder.build(data, ScenarioBuilder.find(data, "demo_skills"), 7)
		sim.end_on_breach = false
		sim.start()
		while sim.is_running():
			sim.tick()
		hashes.append(sim.state_hash())
		casts.append(sim.skills.total(S.DONE))
	check(hashes[0] == hashes[1] and hashes[1] == hashes[2], "三次哈希一致：%s" % [hashes])
	check(casts[0] > 10 and casts[0] == casts[1] and casts[1] == casts[2], "施放次数一致：%s" % [casts])


## 本体功法在演示场景里跑 5 个种子，都不能有无效施放
func test_base_skills_never_waste() -> void:
	for seed_value in range(1, 6):
		var sim: BattleSim = ScenarioBuilder.build(data, ScenarioBuilder.find(data, "demo_skills"), seed_value)
		sim.end_on_breach = false
		sim.start()
		while sim.is_running():
			sim.tick()
		check_eq(sim.skills.total(S.INVALID), 0, "种子 %d 的无效施放次数" % seed_value)
