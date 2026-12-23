extends SceneTree

## 按注册表（src/data/data_registry.gd）生成 doc/mod数据格式.md（设计文档 8.3：注册表是唯一的事实来源）。
## 用法：godot --headless --path . --script res://tools/gen_mod_doc.gd
##       加 -- --check 只检查文档是不是最新的（不一致时退出码为 1），一键检查脚本用它。

const OUT: String = "res://doc/mod数据格式.md"


func _initialize() -> void:
	var text: String = build()
	if OS.get_cmdline_user_args().has("--check"):
		var current: String = FileAccess.get_file_as_string(OUT)
		if current == text:
			print("数据格式文档是最新的")
			quit(0)
		else:
			print("数据格式文档不是最新的：请运行 godot --headless --path . --script res://tools/gen_mod_doc.gd")
			quit(1)
		return
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	print("已生成 %s" % OUT)
	quit(0)


func build() -> String:
	var lines := PackedStringArray()
	lines.append("# Mod 数据格式")
	lines.append("")
	lines.append("> 这份文档由 `tools/gen_mod_doc.gd` 按代码里的注册表（`src/data/data_registry.gd`）自动生成，不要手改。")
	lines.append("> 改了数据结构以后运行 `godot --headless --path . --script res://tools/gen_mod_doc.gd` 重新生成；一键检查会核对它是不是最新的。")
	lines.append("")
	lines.append("## Mod 放在哪")
	lines.append("")
	lines.append("| 位置 | 说明 |")
	lines.append("|---|---|")
	lines.append("| `res://mods/<文件夹>/` | 本体内容，随游戏发布。目前只有 `base` |")
	lines.append("| `user://mods/<文件夹>/` | 玩家 Mod。Windows 上是 `%APPDATA%\\Godot\\app_userdata\\WXAutoRE 武侠自走棋\\mods\\<文件夹>\\` |")
	lines.append("")
	lines.append("每个 Mod 文件夹的结构：")
	lines.append("")
	var entries: Array = [["mod.json", "Mod 信息"]]
	for t in DataRegistry.types():
		if t.single:
			entries.append(["data/%s.json" % t.type_id, "单个对象：" + t.title])
		else:
			entries.append(["data/%s/*.json" % t.type_id, "每个文件是一个记录数组：" + t.title])
	var width: int = 0
	for e in entries:
		width = maxi(width, (e[0] as String).length())
	lines.append("```")
	lines.append("<文件夹>/")
	for e in entries:
		lines.append("  %s%s%s" % [e[0], " ".repeat(width - (e[0] as String).length() + 3), e[1]])
	lines.append("```")
	lines.append("")
	lines.append("一个类型的记录可以分散在任意多个文件里，文件名随意（只认 `.json`）。")
	lines.append("")
	lines.append("## 加载规则")
	lines.append("")
	lines.append("1. 按 `load_order` 从小到大加载，相同的按 `id`。")
	lines.append("2. 同 `id` 的记录：后加载的**整条覆盖**先加载的；新 `id` 直接追加。同一个 Mod 里 `id` 不能重复。")
	lines.append("3. 单个对象（`formulas.json`）：**按字段合并**，后加载的 Mod 只改它写了的字段。")
	lines.append("4. `depends` 里的 Mod 没有加载时，这个 Mod 也不加载。")
	lines.append("5. 本体（`res://mods` 下的 Mod）有任何错误：游戏进不去，界面列出全部错误。")
	lines.append("6. 玩家 Mod 有错：只禁用这一个 Mod，其余照常加载。它本身没错、但改动导致本体数据出错（比如把地图改小了，本体关卡放不下）时，也会被禁用。")
	lines.append("7. 写了文档里没有的字段算错误（防止拼错字段名后被悄悄忽略），报错里会给出最接近的字段名。")
	lines.append("")
	lines.append("报错格式：`[文件] 第 n 条（id）字段路径：原因`，例如：")
	lines.append("")
	lines.append("```")
	lines.append("[user://mods/my_mod/data/units/新单位.json] 第 2 条（disciple_x）stats.hpp：未知字段，是不是想写 \"hp\"？（可用字段：hp、atk、……）")
	lines.append("```")
	lines.append("")
	lines.append("## %s" % DataRegistry.manifest().title)
	lines.append("")
	lines.append(DataRegistry.manifest().description)
	lines.append("")
	_table(DataRegistry.manifest(), lines)
	for t in DataRegistry.types():
		lines.append("")
		var where: String = "data/%s.json" % t.type_id if t.single else "data/%s/*.json" % t.type_id
		lines.append("## %s（`%s`）%s" % [t.title, where, "——仅开发和压测用" if t.dev_only else ""])
		lines.append("")
		lines.append(t.description)
		lines.append("")
		_table(t, lines)
		for v in _variant_sets(t.fields):
			_variant_section(v, lines)
		var sample: String = _sample_file(t)
		if sample != "":
			lines.append("")
			lines.append("完整例子见 `%s`。" % sample)
	lines.append("")
	return "\n".join(lines)


func _table(schema: DefSchema, lines: PackedStringArray) -> void:
	lines.append("| 字段 | 类型 | 必填 | 默认值 | 取值范围 | 说明 |")
	lines.append("|---|---|---|---|---|---|")
	_rows(schema.fields, "", lines)


func _rows(fields: Array, prefix: String, lines: PackedStringArray) -> void:
	for f in fields:
		var key: String = prefix + f.key
		lines.append("| `%s` | %s | %s | %s | %s | %s |" % [
			key, f.kind_text(), "是" if f.required else "", _default_text(f), f.range_text(), f.description])
		if f.params_key != "":
			lines.append("| `%s` | 对象 |  |  |  | %s的参数，有哪些键看上面选了哪一种（见下） |" % [
				prefix + f.params_key, f.variant_set.title])
		if f.kind == FieldSpec.Kind.OBJECT:
			_rows(f.fields, key + ".", lines)
		elif f.kind == FieldSpec.Kind.LIST:
			_rows(f.item.fields, key + "[].", lines)


## 这些字段里用到的"先写类型名、参数随类型变"的声明：触发器、目标选择器、条件、效果
func _variant_sets(fields: Array) -> Array:
	var out: Array = []
	for f in fields:
		if f.variant_set != null and not out.has(f.variant_set):
			out.append(f.variant_set)
	return out


func _variant_section(v: VariantSet, lines: PackedStringArray) -> void:
	lines.append("")
	lines.append("### %s（%d 种，类型名写在 `%s`）" % [v.title, v.variants.size(), v.type_key])
	lines.append("")
	lines.append(v.description)
	lines.append("")
	lines.append("| 类型名 | 说明 | 示例 |")
	lines.append("|---|---|---|")
	for spec in v.variants:
		lines.append("| `%s` | %s | `%s` |" % [spec.name, spec.description, JSON.stringify(spec.example, "", false)])
	# 参数：完全一样的（比如选择器的过滤参数）合成一行，写明哪些类型能用
	var rows: Array[String] = []
	var users: Dictionary = {}
	for spec in v.variants:
		for f in spec.fields:
			var row: String = "%s | %s | %s | %s | %s | %s" % [
				"`%s`" % f.key, f.kind_text(), "是" if f.required else "", _default_text(f), f.range_text(), f.description]
			if not users.has(row):
				users[row] = PackedStringArray()
				rows.append(row)
			users[row].append("`%s`" % spec.name)
	if rows.is_empty():
		return
	lines.append("")
	lines.append("| 参数 | 类型 | 必填 | 默认值 | 取值范围 | 说明 | 哪些能用 |")
	lines.append("|---|---|---|---|---|---|---|")
	for row in rows:
		var names: PackedStringArray = users[row]
		lines.append("| %s | %s |" % [row, "全部" if names.size() == v.variants.size() else "、".join(names)])


func _default_text(f: FieldSpec) -> String:
	if f.required or f.default_value == null:
		return ""
	var v: Variant = f.default_value
	match typeof(v):
		TYPE_STRING:
			return "`\"%s\"`" % v if v != "" else "`\"\"`"
		TYPE_BOOL:
			return "`%s`" % ("true" if v else "false")
		TYPE_ARRAY:
			return "`[]`"
		TYPE_INT, TYPE_FLOAT:
			return "`%s`" % FieldSpec._num(float(v))
	return "`%s`" % str(v)


## 本体里这个类型的第一个文件，当作例子
func _sample_file(t: DefSchema) -> String:
	if t.single:
		var p: String = "res://mods/base/data/%s.json" % t.type_id
		return p.substr(6) if FileAccess.file_exists(p) else ""
	var dir: String = "res://mods/base/data/%s" % t.type_id
	if not DirAccess.dir_exists_absolute(dir):
		return ""
	var files: PackedStringArray = DirAccess.get_files_at(dir)
	files.sort()
	for f in files:
		if f.get_extension() == "json":
			return dir.path_join(f).substr(6)
	return ""
