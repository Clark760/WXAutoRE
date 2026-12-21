class_name UnitDef
extends GameDef

## 单位定义：侠客、弟子、敌人（mods/*/data/units）。字段的 JSON 写法和说明见 DataRegistry。

const ALLY_KINDS: PackedStringArray = ["hero", "disciple"]
const ENEMY_KINDS: PackedStringArray = ["enemy", "elite", "boss"]
## 棋子画大一圈的种类
const BIG_KINDS: PackedStringArray = ["hero", "elite", "boss"]

const COPY_PROPS: PackedStringArray = [
	"id", "name", "kind", "glyph", "color", "is_hero", "suicider",
	"hp", "atk", "iat", "def_ext", "def_int", "attack_interval", "attack_range",
	"move_interval", "crit", "guard_radius", "alert_radius",
]

var name: String = ""
var kind: String = "disciple"
## 棋子上显示的那个字（设计文档 9.5）
var glyph: String = ""
var color: Color = Color.WHITE
var tags: Array = []
## 死士类：只有被挡住才交战
var suicider: bool = false
## 由 kind 推出来：侠客、精英、首领的棋子画大一圈
var is_hero: bool = false

var hp: float = 100.0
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


func finish(_data: GameData, _ctx: LoadContext) -> void:
	is_hero = BIG_KINDS.has(kind)


func is_ally_side() -> bool:
	return ALLY_KINDS.has(kind)


func is_enemy_side() -> bool:
	return ENEMY_KINDS.has(kind)


## 复制一份（测试里改数值用，不影响原数据）。
func copy() -> UnitDef:
	var d: UnitDef = get_script().new()
	for p in COPY_PROPS:
		d.set(p, get(p))
	d.tags = tags.duplicate()
	return d
