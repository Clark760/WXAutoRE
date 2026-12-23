extends SkillTestCase

## 战报（设计文档 4.8）：记账、排行、日志，以及备战时设的驻守会带进战斗。


func _sum(values: PackedFloat32Array, st: BattleState, team: int) -> float:
	var out: float = 0.0
	for i in st.unit_count:
		if st.team[i] == team:
			out += values[i]
	return out


func _stage_sim(stage_id: String) -> BattleSim:
	var stage: StageDef = data.stage(stage_id)
	return BattleSetup.build_lineup(data, stage, stage.reference_def, 1)


## 整场打完：一边打出的等于另一边挨的，打倒的人数对得上，侠客的来源加起来等于总数
func test_totals_balance() -> void:
	var sim: BattleSim = _stage_sim("stage_01")
	while sim.is_running():
		sim.tick()
	var st: BattleState = sim.st
	var out: float = _sum(sim.stats.dealt, st, ALLY)
	check_near(out, _sum(sim.stats.taken, st, ENEMY), "我方打出的 = 敌人挨的", out * 0.001)
	check_near(_sum(sim.stats.dealt, st, ENEMY), _sum(sim.stats.taken, st, ALLY), "敌人打出的 = 我方挨的", out * 0.001)
	var hp: float = 0.0
	var kills: int = 0
	for i in st.unit_count:
		if st.team[i] == ENEMY:
			hp += st.hp_max[i]
		else:
			kills += sim.stats.kills[i]
	check_eq(sim.outcome, BattleSim.Outcome.WIN, "前提：参考解能赢")
	check_near(out, hp, "敌人全灭，打掉的正好是全部气血（溢出的不算）", hp * 0.001)
	check_eq(kills, st.unit_count - _allies(st), "每个敌人都算在一个人头上")
	var share: float = 0.0
	for r: BattleRank.Row in BattleRank.rows(sim, ALLY, BattleRank.By.DAMAGE):
		share += r.share
		var parts: float = 0.0
		for p in r.parts:
			parts += p[1]
		check_near(parts, r.value, "%s的伤害来源加起来等于总数" % r.def.name, maxf(1.0, r.value * 0.002))
	check_near(share, 1.0, "占比加起来是 100%", 0.001)


func _allies(st: BattleState) -> int:
	var n: int = 0
	for i in st.unit_count:
		n += 1 if st.team[i] == ALLY else 0
	return n


func test_overkill_and_shield() -> void:
	var sim := new_sim()
	var s := skill({"trigger": "mp_full", "target": {"selector": "self"},
			"effects": [{"op": "shield", "base": 300, "duration": 5}]})
	var a: int = add(sim, ALLY, 7, 8, [s])
	var e: int = add(sim, ENEMY, 7, 6, [], {"hp": 50.0})
	sim.start()
	fill_mp(sim, a)
	sim.tick()
	sim.hurt(a, 500.0, e, 0)
	check_near(sim.stats.taken[a], 500.0, "护盾挡掉的也算挨打")
	check_near(sim.stats.healed[a], 300.0, "护盾挡掉的算给盾的人头上")
	check_near(sim.stats.skill_heal[0], 300.0, "也算在那个功法上")
	sim.hurt(e, 80.0, a, 0)
	check_near(sim.stats.dealt[a], 50.0, "只算真正打掉的 50，溢出的 30 不算")
	sim.tick()
	check_eq(sim.stats.kills[a], 1, "打倒 1 个")


## 持续伤害记在施加者和那个功法上
func test_dot_credits_the_skill() -> void:
	var sim := new_sim()
	var s := skill({"trigger": "mp_full", "target": {"selector": "nearest_enemy", "range": 6},
			"effects": [{"op": "apply_buff", "buff": "buff_zhongdu"}]})
	var a: int = add(sim, ALLY, 7, 8, [s])
	var e: int = add(sim, ENEMY, 7, 6)
	fill_mp(sim, a)
	run(sim, 25)
	check(sim.stats.dealt[a] > 0.0, "毒伤算在施毒的人头上")
	check_near(sim.stats.skill_damage[0], sim.stats.dealt[a], "也算在那个功法上")
	check_near(sim.stats.taken[e], lost(sim, e), "挨打的一方对得上")


func test_self_harm_is_not_damage_dealt() -> void:
	var sim := new_sim()
	var e: int = add(sim, ENEMY, 7, 6)
	add(sim, ALLY, 7, 8)
	sim.start()
	sim.dot_damage(e, 100.0, true, e)
	check_near(sim.stats.dealt[e], 0.0, "自损不算打出的伤害")
	check_near(sim.stats.taken[e], 100.0, "但算扛的")


## 日志：功法带数字，侠客倒下单独一条，普通单位倒下按路合并，人数一个不少
func test_battle_log() -> void:
	var sim: BattleSim = _stage_sim("stage_03")
	sim.start()
	var log := BattleLog.new(sim)
	var lanes := LaneStatus.new()
	var steps: int = 0
	while sim.is_running():
		sim.tick()
		steps += 1
		# 界面一帧最多补 3 个逻辑帧，这里也这样隔着读
		if steps % 3 == 0 or not sim.is_running():
			lanes.update(sim)
			log.update(lanes)
	var st: BattleState = sim.st
	var fallen: int = 0
	var heroes: int = 0
	var last: float = 0.0
	var number := RegEx.create_from_string("(打倒|倒下) (\\d+) 个")
	for entry: BattleLog.Entry in log.entries:
		var m: RegExMatch = number.search(entry.text)
		if m != null:
			fallen += int(m.get_string(2))
		elif entry.kind == BattleLog.Kind.FALL:
			heroes += 1
		check(entry.time <= sim.time + 0.01 and entry.text != "", "每条都有时间和内容")
		last = entry.time
	var dead_small: int = 0
	var dead_big: int = 0
	for i in st.unit_count:
		if st.alive[i] == 0:
			if (st.flags[i] & BattleState.FLAG_HERO) != 0:
				dead_big += 1
			else:
				dead_small += 1
	check_eq(fallen, dead_small, "普通单位倒下的人数一个不少")
	check_eq(heroes, dead_big, "侠客、精英、首领倒下各有一条")
	check_near(last, sim.time, "最后一条是战斗结果")
	check(log.entries[-1].text.contains("守住了"), "前提：参考解能赢")
	check(log.entries.any(func(e: BattleLog.Entry) -> bool: return e.kind == BattleLog.Kind.SKILL and e.text.contains("伤害")), "功法写明打了多少")
	var count: int = log.entries.size()
	log.update(lanes)
	check_eq(log.entries.size(), count, "打完以后不再重复写")


## 备战时设的驻守带进战斗；没设的还是迎击
func test_guard_mode_reaches_battle() -> void:
	var r := RunState.new(data, data.chapter("chapter_01"), 1)
	r.level = 6
	for k in 2:
		r.place(r._gain(data.unit("disciple_free_xiangyong"), 0), r.map().deploy_cells[k])
	r.set_guard([r.units[1]], true)
	var sim: BattleSim = r.build_battle()
	check_eq([sim.st.mode[0], sim.st.mode[1]], [BattleState.MODE_INTERCEPT, BattleState.MODE_GUARD], "按备战时设的来")
	sim.start()
	var far: int = 0
	for k in 300:
		if not sim.is_running():
			break
		sim.tick()
		if sim.st.alive[1] == 1:
			far = maxi(far, sim.map.distance(sim.st.home[1], sim.st.cell[1]))
	check(far <= sim.st.guard_radius[1], "驻守的人不离开防区：最远 %d 格" % far)
