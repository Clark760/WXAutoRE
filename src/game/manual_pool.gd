class_name ManualPool
extends RefCounted

## 还没拿到手的秘籍（设计文档 5.5）：全局唯一，拿到的不再出现；商店和关卡奖励都从这里抽。
## 用自己的随机数，多一本少一本秘籍不会影响同一个种子刷出哪些侠客。

const SEED_OFFSET: int = 7001

## Array of ManualDef，按 id 排序，同一个种子抽出来的结果一样
var manuals: Array = []

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(all_manuals: Array, seed_value: int) -> void:
	manuals = all_manuals.duplicate()
	_rng.seed = seed_value + SEED_OFFSET


func put_back(list: Array) -> void:
	for m: ManualDef in list:
		if m != null and not manuals.has(m):
			manuals.append(m)
	manuals.sort_custom(func(a: ManualDef, b: ManualDef) -> bool: return a.id < b.id)


## 抽 count 本不重复的，移出池子。不够就有几本给几本
func draw(count: int) -> Array:
	var out: Array = []
	while out.size() < count and not manuals.is_empty():
		out.append(manuals.pop_at(_rng.randi_range(0, manuals.size() - 1)))
	return out
