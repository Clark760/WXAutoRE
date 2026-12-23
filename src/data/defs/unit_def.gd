class_name UnitDef
extends GameDef

## 单位定义：侠客、弟子、敌人（mods/*/data/units）。字段的 JSON 写法和说明见 DataRegistry。

const ALLY_KINDS: PackedStringArray = ["hero", "disciple"]
const ENEMY_KINDS: PackedStringArray = ["enemy", "elite", "boss"]
## 棋子画大一圈的种类
const BIG_KINDS: PackedStringArray = ["hero", "elite", "boss"]

const COPY_PROPS: PackedStringArray = [
	"id", "name", "kind", "glyph", "color", "is_hero", "suicider", "description", "sect", "sect_def", "star", "squad_cost",
	"hp", "atk", "iat", "def_ext", "def_int", "attack_interval", "attack_range",
	"move_interval", "crit", "guard_radius", "alert_radius", "mp_max", "immune_mask", "is_combo_hero",
]

var name: String = ""
var kind: String = "disciple"
## 棋子上显示的那个字（设计文档 9.5）
var glyph: String = ""
var color: Color = Color.WHITE
var description: String = ""
## 门派 id，空 = 江湖散人；加载完成后对应的定义在 sect_def
var sect: String = ""
var sect_def: SectDef = null
## 侠客 1～5 星，其他单位是 0
var star: int = 0
## 弟子招一队的价钱
var squad_cost: int = 2
## 死士类：只有被挡住才交战
var suicider: bool = false
## 由 kind 推出来：侠客、精英、首领的棋子画大一圈
var is_hero: bool = false
## 真正的侠客（kind = hero）：连携只在他们之间发生（设计文档 7.7）
var is_combo_hero: bool = false
## 功法 id；加载完成后对应的定义在 skill_defs
var skills: Array = []
var skill_defs: Array = []
## 学过秘籍的侠客才有（ManualDef.applied）：原来的定义、学了哪本、开战时挂在自己身上的 Buff
var origin: UnitDef = null
var manual_def: ManualDef = null
var start_buffs: Array = []
## 免疫的控制
var immune: Array = []
var immune_mask: int = 0

var hp: float = 100.0
## 内力上限，0 = 没有内力
var mp_max: float = 0.0
var atk: float = 10.0
var iat: float = 0.0
var def_ext: float = 0.0
var def_int: float = 0.0
var attack_interval: float = 1.0
var attack_range: int = 1
var move_interval: float = 0.5
var crit: float = 0.05
## 我方处于驻守模式时，能离开部署格的最大距离（设计文档 6.5）
var guard_radius: int = 3
## 敌方警戒半径；死士类不看它（设计文档 6.4）
var alert_radius: int = 2


func finish(data: GameData, ctx: LoadContext) -> void:
	is_hero = BIG_KINDS.has(kind)
	is_combo_hero = kind == "hero"
	immune_mask = BuffDef.control_bits(immune)
	sect_def = data.sect(sect)
	if kind == "hero" and star < 1:
		ctx.error("star", "侠客必须写星级（1～5）")
	elif kind != "hero" and star > 0:
		ctx.error("star", "只有侠客有星级，这个单位的种类是 %s" % kind)
	for k in skills.size():
		var s: SkillDef = data.skill(skills[k])
		if s == null:
			continue
		var path: String = "skills[%d]" % k
		if skills.find(skills[k]) != k:
			ctx.error(path, "功法「%s」重复了" % skills[k])
			continue
		if s.is_mp_full() and mp_max <= 0.0:
			ctx.error(path, "功法「%s」是满蓝触发，但这个单位没有内力（stats.mp_max 是 0），永远放不出来" % s.id)
		if s.mp_cost > mp_max:
			ctx.error(path, "功法「%s」要消耗 %s 内力，超过了这个单位的内力上限 %s" % [
				s.id, FieldSpec._num(s.mp_cost), FieldSpec._num(mp_max)])
		if s.is_combo() and not is_combo_hero:
			ctx.error(path, "功法「%s」是连携（ally_cast），只能给侠客（hero）用，这个单位的种类是 %s" % [s.id, kind])
		skill_defs.append(s)


func is_ally_side() -> bool:
	return ALLY_KINDS.has(kind)


func is_enemy_side() -> bool:
	return ENEMY_KINDS.has(kind)


## 学过秘籍的侠客返回原来的定义，其他单位就是自己：判断是不是同一个人、找棋子图案时用
func root() -> UnitDef:
	return origin if origin != null else self


## 复制一份，改它不影响原数据（学秘籍、测试里改数值用）。
func copy() -> UnitDef:
	var d: UnitDef = get_script().new()
	for p in COPY_PROPS:
		d.set(p, get(p))
	d.skills = skills.duplicate()
	d.skill_defs = skill_defs.duplicate()
	d.immune = immune.duplicate()
	d.start_buffs = start_buffs.duplicate()
	return d
