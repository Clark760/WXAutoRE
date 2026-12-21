class_name LoadReport
extends RefCounted

## 一次加载过程中收集到的全部问题。

var problems: Array = []


func add(p: LoadProblem) -> void:
	problems.append(p)


func is_empty() -> bool:
	return problems.is_empty()


func for_mod(mod_id: String) -> Array:
	var out: Array = []
	for p in problems:
		if p.mod_id == mod_id:
			out.append(p)
	return out


func mods_with_problems() -> PackedStringArray:
	var ids := PackedStringArray()
	for p in problems:
		if not ids.has(p.mod_id):
			ids.append(p.mod_id)
	return ids


func lines() -> PackedStringArray:
	var out := PackedStringArray()
	for p in problems:
		out.append(p.format())
	return out
