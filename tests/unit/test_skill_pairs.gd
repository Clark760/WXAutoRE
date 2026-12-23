extends SkillTestCase

## 搭配关系（设计文档 7.7）：布阵连线和详情里的搭配说明都靠它。


func test_base_combo() -> void:
	var luohan: UnitDef = data.unit("hero_shaolin_luohan")
	var shouzuo: UnitDef = data.unit("hero_wudang_shouzuo")
	var found: Array = SkillPairs.combos(luohan, shouzuo)
	check_eq(found.size(), 1, "罗汉僧起手、剑童首座接")
	if found.size() == 1:
		check_eq(found[0].opener_skill.name, "伏魔掌", "起手的功法")
		check_eq(found[0].follower_skill.name, "剑气追击", "接招的功法")
		check(found[0].radius > 0, "带上连携半径")
	check_eq(SkillPairs.combos(shouzuo, luohan).size(), 0, "反过来接不上")
	check_eq(SkillPairs.combos(luohan, luohan).size(), 0, "自己不和自己连携")


func test_base_medium() -> void:
	var luohan: UnitDef = data.unit("hero_shaolin_luohan")
	var anqi: UnitDef = data.unit("hero_tangmen_anqi")
	var found: Array = SkillPairs.mediums(luohan, anqi)
	check_eq(found.size(), 1, "罗汉僧定身，暗器师专打被定身的")
	if found.size() == 1:
		check_eq(found[0].follower_skill.name, "破穴钉", "受益的功法")
		check_eq(found[0].radius, -1, "状态媒介不看两人的距离")


## 对某种状态增伤的被动，也算搭配
func test_damage_bonus_counts_as_medium() -> void:
	var found: Array = SkillPairs.mediums(data.unit("hero_tangmen_menzhu"), data.unit("hero_tangmen_dushi"))
	check(found.any(func(p) -> bool: return p.follower_skill.name == "毒经"), "门主下毒，毒师的毒经对中毒的敌人增伤")


func test_combo_skill_never_opens() -> void:
	for a: UnitDef in data.heroes():
		for b: UnitDef in data.heroes():
			for p in SkillPairs.combos(a, b):
				check(not p.opener_skill.is_combo(), "%s 的 %s 是连携，不能再引出连携" % [a.name, p.opener_skill.name])
