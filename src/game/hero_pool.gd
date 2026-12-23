class_name HeroPool
extends RefCounted

## 侠客卡池（设计文档 4.6）：全局唯一，拿到手的不再出现；商店和关卡奖励都从这里抽。
## 抽出来还没买的由 RunState 暂时拿着，刷新时用 put_back 放回来。

const MAX_STAR: int = EconomyDef.MAX_STAR

## Array of UnitDef，顺序固定（星级、id），同一个种子抽出来的结果一样
var heroes: Array = []

var _rng: RandomNumberGenerator


func _init(all_heroes: Array, rng: RandomNumberGenerator) -> void:
	heroes = all_heroes.duplicate()
	_rng = rng


func put_back(list: Array) -> void:
	for d: UnitDef in list:
		if d != null and not heroes.has(d):
			heroes.append(d)
	heroes.sort_custom(func(a: UnitDef, b: UnitDef) -> bool: return a.star < b.star if a.star != b.star else a.id < b.id)


## 按星级概率抽 count 个（不重复），抽到的移出卡池。卡池空了就抽不满。
func draw_shop(count: int, star_odds: PackedFloat64Array) -> Array:
	var out: Array = []
	while out.size() < count and not heroes.is_empty():
		var star: int = _available_star(_roll_star(star_odds))
		out.append(_take(heroes.filter(func(d: UnitDef) -> bool: return d.star == star)))
	return out


## 关卡奖励：星级在 min_star～max_star 之间抽 count 个。不够就有几个给几个；一个都没有就降一星补，
## 更低的也没有（低星早被买光），就给剩下的里面星级最低的。
func draw_reward(count: int, min_star: int, max_star: int) -> Array:
	var candidates: Array = []
	for low in range(min_star, 0, -1):
		candidates = heroes.filter(func(d: UnitDef) -> bool: return d.star >= low and d.star <= max_star)
		if not candidates.is_empty():
			break
	if candidates.is_empty() and not heroes.is_empty():
		var lowest: int = heroes.map(func(d: UnitDef) -> int: return d.star).min()
		candidates = heroes.filter(func(d: UnitDef) -> bool: return d.star == lowest)
	var out: Array = []
	while out.size() < count and not candidates.is_empty():
		var d: UnitDef = _take(candidates)
		candidates.erase(d)
		out.append(d)
	return out


func _take(candidates: Array) -> UnitDef:
	var d: UnitDef = candidates[_rng.randi_range(0, candidates.size() - 1)]
	heroes.erase(d)
	return d


func _roll_star(star_odds: PackedFloat64Array) -> int:
	var total: float = 0.0
	for p in star_odds:
		total += p
	var roll: float = _rng.randf() * total
	for k in star_odds.size():
		roll -= star_odds[k]
		if roll < 0.0:
			return k + 1
	return star_odds.size()


## 这个星级已经抽空时，概率顺延给高一星；往上都空了，就顺延给低一星。卡池不能是空的。
func _available_star(star: int) -> int:
	var left := PackedInt32Array()
	left.resize(MAX_STAR + 1)
	for d: UnitDef in heroes:
		left[d.star] += 1
	for s in range(star, MAX_STAR + 1):
		if left[s] > 0:
			return s
	for s in range(star - 1, 0, -1):
		if left[s] > 0:
			return s
	return star
