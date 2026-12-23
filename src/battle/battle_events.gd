class_name BattleEvents
extends RefCounted

## 给表现层看的战斗事件（设计文档 9.3）：环形缓冲，战斗只管写，表现层记住读到哪一条（seq）自己追。
## 没人读也不会越积越多，压测时可以不管它。

enum Type {
	CAST,   ## a 放出功法 skill，主要目标 b
	COMBO,  ## a 接了 b 的连携，开始放功法 skill（真正放出来时另有一条 CAST，两条的先后看有没有施法时间）
	HIT,    ## 功法 skill 作用到目标 b（每个目标一条，施法者是 a）
	FAIL,   ## a 的施法被打断或者目标没了
}

const CAPACITY: int = 512

## 到目前为止一共写了多少条；第 n 条在下标 n % CAPACITY
var seq: int = 0
var type: PackedByteArray = PackedByteArray()
var a: PackedInt32Array = PackedInt32Array()
var b: PackedInt32Array = PackedInt32Array()
## BattleSkills.defs 的下标
var skill: PackedInt32Array = PackedInt32Array()
var time: PackedFloat32Array = PackedFloat32Array()


func _init() -> void:
	type.resize(CAPACITY)
	a.resize(CAPACITY)
	b.resize(CAPACITY)
	skill.resize(CAPACITY)
	time.resize(CAPACITY)


func push(p_type: int, p_a: int, p_b: int, p_skill: int, now: float) -> void:
	var k: int = seq % CAPACITY
	type[k] = p_type
	a[k] = p_a
	b[k] = p_b
	skill[k] = p_skill
	time[k] = now
	seq += 1
