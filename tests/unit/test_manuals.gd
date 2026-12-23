extends SkillTestCase

## 秘籍（设计文档 5.5）：谁能学、学了以后变成什么样、怎么拿到手、怎么换人。


func _run_state(seed_value: int = 1) -> RunState:
	return RunState.new(data, data.chapter("chapter_01"), seed_value)


func _names(d: UnitDef) -> Array:
	return d.skill_defs.map(func(s: SkillDef) -> String: return s.name)


func test_base_content() -> void:
	var manuals: Array = data.sorted("manuals")
	check_eq(manuals.size(), 12, "12 本秘籍")
	check_eq(manuals.filter(func(m: ManualDef) -> bool: return m.kind_name() == "招式").size(), 6, "招式、心法各一半")
	var glyphs: Dictionary = {}
	for m: ManualDef in manuals:
		glyphs[m.glyph] = true
		var who: Array = data.heroes().filter(func(d: UnitDef) -> bool: return m.learn_problem(d) == "")
		check(who.size() >= 12, "%s 大多数侠客都能学：%d 个" % [m.name, who.size()])
	check_eq(glyphs.size(), 12, "代表字不重复")


## 每本秘籍都至少能让一个侠客多出搭配，或者本来就是不看搭配的护体、回内力、破防
func test_every_manual_is_useful() -> void:
	var heroes: Array = data.heroes()
	for m: ManualDef in data.sorted("manuals"):
		if ["manual_guixi", "manual_ningqi", "manual_pojia"].has(m.id):
			continue
		var best: int = 0
		for d: UnitDef in heroes:
			if m.learn_problem(d) == "":
				best = maxi(best, SkillPairs.all_with(m.applied(d), heroes).size() - SkillPairs.all_with(d, heroes).size())
		check(best >= 1, "%s 能给人多接上搭配" % m.name)


func test_who_cannot_learn() -> void:
	var zhenshan: ManualDef = data.manual("manual_zhenshan")
	check(zhenshan.learn_problem(data.unit("hero_wudang_qingfeng")).contains("不是打敌人的"), "大招是治疗，推不了敌人")
	check_eq(zhenshan.learn_problem(data.unit("disciple_shaolin_wuseng")), "只有侠客能学秘籍", "弟子不能学")
	check_eq(zhenshan.learn_problem(data.unit("hero_shaolin_luohan")), "", "大招本来就有击退：再推 1 格仍然有用")
	check(data.manual("manual_pojia").learn_problem(data.unit("hero_shaolin_bore")).contains("本来就有这个效果"), "般若掌本来就破防")
	check_eq(data.manual("manual_ningqi").learn_problem(data.unit("hero_wudang_qingfeng")), "", "常驻加成谁都能学")


## 学招式：多一个功法，原来的定义不动
func test_apply_skill() -> void:
	var d: UnitDef = data.unit("hero_tangmen_feidao")
	var learned: UnitDef = data.manual("manual_chansi").applied(d)
	check_eq(_names(learned), ["追魂飞刀", "补刀", "缠丝手"], "多一个功法")
	check_eq(_names(d), ["追魂飞刀", "补刀"], "原来的定义没变")
	check(learned.root() == d and learned.name == d.name and learned.sect_def == d.sect_def, "还是同一个人")
	var anqi: UnitDef = data.unit("hero_tangmen_anqi")
	check_eq(SkillPairs.mediums(d, anqi).size(), 0, "飞刀手本来不能给暗器师铺路")
	check_eq(SkillPairs.mediums(learned, anqi).size(), 1, "学了缠丝手就能")
	check_eq(SkillPairs.all_with(learned, [d]).size(), 0, "不和没学过的自己搭配")


## 学心法：大招多了标签和效果，只改他自己的
func test_apply_ultimate() -> void:
	var d: UnitDef = data.unit("hero_wudang_xuanzhen")
	var learned: UnitDef = data.manual("manual_zhenshan").applied(d)
	check_eq(_names(learned), ["真武剑阵·震山劲", "剑气共鸣"], "大招改名，另一个功法不变")
	var before: SkillDef = d.skill_defs[0]
	var after: SkillDef = learned.skill_defs[0]
	check_eq(after.effects.size(), before.effects.size() + 1, "多一个效果")
	check_eq(Array(after.tag_names), ["剑气", "击退"], "多一个标签")
	check_eq(Array(before.tag_names), ["剑气"], "原来的大招没变")
	var shouzuo: UnitDef = data.unit("hero_wudang_shouzuo")
	check_eq(SkillPairs.combos(d, shouzuo).size(), 0, "剑童首座本来接不上玄真子")
	check_eq(SkillPairs.combos(learned, shouzuo).size(), 1, "算作击退以后就能接")


## 秘籍从别人身上拿过来：原来的人就没有了，不能把他算进搭配里
func test_trial_takes_from_former_learner() -> void:
	var run: RunState = _run_state()
	var feidao: OwnedUnit = run._gain(data.unit("hero_tangmen_feidao"))
	var luohan: OwnedUnit = run._gain(data.unit("hero_shaolin_luohan"))
	var anqi: OwnedUnit = run._gain(data.unit("hero_tangmen_anqi"))
	var chansi: ManualDef = data.manual("manual_chansi")
	var fresh: int = SkillPairs.gained(luohan, chansi, run.heroes())
	run.manuals.append(chansi)
	run.learn(feidao, chansi)
	check_eq(SkillPairs.gained(luohan, chansi, run.heroes()), fresh, "先给谁学过都不影响结果")
	var trial: Dictionary = SkillPairs.trial(luohan, chansi, run.heroes())
	check_eq([_names(trial[feidao]).has("缠丝手"), _names(trial[luohan]).has("缠丝手"), trial[anqi] == anqi.def],
			[false, true, true], "原来的人没了，新的人有了，别人不变")
	check(feidao.manual == chansi and luohan.manual == null, "只是试算，手上没动")


func test_shop_and_uniqueness() -> void:
	var run: RunState = _run_state()
	check_eq(run.manual_shop.size(), 1, "商店每次多刷一本")
	var m: ManualDef = run.manual_shop[0]
	check_eq(run.buy_manual(0), m, "买到的就是那本")
	check_eq(run.silver, 7, "3 两")
	check(run.manual_shop[0] == null and run.buy_manual(0) == null, "买走以后位置空着")
	run.silver = 1000
	for k in 60:
		run.refresh_shop()
		check(not run.manual_shop.has(m), "买下的不再出现")
	check_eq(run.manual_pool.manuals.size() + run.manual_shop.size(), 11, "其余的都还在")
	for k in 60:
		run.buy_manual(0)
		run.refresh_shop()
	check_eq([run.manuals.size(), run.manual_shop.size()], [12, 0], "全买完，商店没有秘籍")
	run.silver = 0
	check_eq(_run_state().manual_problem(0), "", "前提：开局买得起")


## 秘籍用自己的随机数：同一个种子刷出来的侠客不受影响
func test_manuals_do_not_change_heroes() -> void:
	var a: RunState = _run_state(9)
	var b: RunState = _run_state(9)
	b.manual_pool.manuals.clear()
	b.manual_shop.clear()
	for k in 5:
		check_eq(a.shop, b.shop, "侠客一样")
		for r: RunState in [a, b]:
			r.silver = 10
			r.refresh_shop()


func test_learn_and_swap() -> void:
	var run: RunState = _run_state()
	var luohan: OwnedUnit = run._gain(data.unit("hero_shaolin_luohan"))
	var feidao: OwnedUnit = run._gain(data.unit("hero_tangmen_feidao"))
	var chansi: ManualDef = data.manual("manual_chansi")
	var guixi: ManualDef = data.manual("manual_guixi")
	check_eq(run.learn_problem(luohan, chansi), "现在不能装秘籍", "手上没有的不能装")
	run.manuals.append_array([chansi, guixi])
	check(run.learn(luohan, chansi) and run.learner_of(chansi) == luohan, "装上")
	check(run.learn(luohan, guixi) and run.learner_of(chansi) == null, "每人一本：换一本，原来的回到手上")
	check(run.learn(feidao, guixi) and luohan.manual == null and luohan.learned == luohan.def, "直接拖给别人，原来的人就没了")
	run.unlearn(guixi)
	check(feidao.manual == null and run.manuals.size() == 2, "取下以后还在手上")
	run.learn(feidao, chansi)
	run.place(feidao, run.map().deploy_cells[0])
	var sim: BattleSim = run.start_battle()
	check_eq(_names(sim.st.unit_def(0)), ["追魂飞刀", "补刀", "缠丝手"], "带进战斗")
	check(not run.learn(luohan, guixi), "开战以后不能换")


func test_reward_pick() -> void:
	var run: RunState = _run_state()
	run.phase = RunState.Phase.SETTLE
	run.manual_reward = run.manual_pool.draw(3)
	var want: ManualDef = run.manual_reward[1]
	check(run.has_reward() and not run.next_stage(), "没挑不能走")
	check_eq(run.choose_manual(1), want, "挑中的")
	check(run.manuals == [want] and run.manual_reward.is_empty(), "进手里")
	check(run.next_stage(), "可以走了")
	check_eq(run.manual_pool.manuals.size() + run.manual_shop.size(), 11, "没挑的放回去")


## 龟息功：被围住才放，身边没人就不放
func test_guixi_needs_enemies() -> void:
	for crowded in [false, true]:
		var sim: BattleSim = new_sim()
		var a: int = sim.add_unit(data.manual("manual_guixi").applied(data.unit("hero_free_daoke")), ALLY, at(sim, 7, 8))
		freeze(sim, a)
		for col in [6, 8]:
			freeze(sim, add(sim, ENEMY, col, 8 if crowded else 1))
		run(sim, 90)
		check_eq(sim.st.shield[a] > 0.0 and sim.st.shield_until[a] > sim.time, crowded, "身边两个敌人才起护盾")


## 凝气诀：开战就有，内力涨得更快
func test_start_buff_in_battle() -> void:
	var run: RunState = _run_state()
	var u: OwnedUnit = run._gain(data.unit("hero_shaolin_luohan"))
	run.manuals.append(data.manual("manual_ningqi"))
	run.learn(u, run.manuals[0])
	run.place(u, run.map().deploy_cells[0])
	var sim: BattleSim = run.start_battle()
	check(sim.buffs.find(0, data.buff("buff_manual_ningqi")) >= 0, "开战就挂上")
	sim.gain_mp(0, 10.0)
	check(absf(sim.st.mp[0] - 14.0) < 0.01, "10 点变 14 点：%s" % sim.st.mp[0])


## 震山劲改过的大招：真的把人推开，队友真的接得上
func test_ultimate_in_battle() -> void:
	for with_manual in [false, true]:
		var sim: BattleSim = new_sim()
		var opener: UnitDef = data.unit("hero_wudang_xuanzhen")
		if with_manual:
			opener = data.manual("manual_zhenshan").applied(opener)
		var a: int = sim.add_unit(opener, ALLY, at(sim, 7, 8))
		var b: int = sim.add_unit(data.unit("hero_wudang_shouzuo"), ALLY, at(sim, 8, 8))
		var targets: Array = []
		for col in [6, 7, 8]:
			targets.append(add(sim, ENEMY, col, 5))
		for i in [a, b]:
			freeze(sim, i)
		var cells: Array = targets.map(func(t: int) -> int: return sim.st.cell[t])
		fill_mp(sim, a)
		run(sim, 12)
		check_eq(sim.st.mp[a], 0.0, "大招放出来了")
		var moved: bool = targets.any(func(t: int) -> bool: return sim.st.cell[t] != cells[targets.find(t)])
		check_eq(moved, with_manual, "学了震山劲才推得动人")
		check_eq(sim.skills.total(S.COMBO, ALLY), 1 if with_manual else 0, "学了震山劲，剑童首座才接得上")
