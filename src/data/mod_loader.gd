class_name ModLoader
extends RefCounted

## Mod 加载（设计文档 8.2）：
## 1. 扫描本体目录（res://mods）和玩家目录（user://mods）下的每个文件夹，读取 mod.json。
## 2. 按 load_order（相同按 id）排序；id 重复、依赖没加载的 Mod 不加载。
## 3. 依次读取每个 Mod 的 data/<类型>/*.json，同 id 整条覆盖；单个对象类型（formulas.json）按字段合并。
## 4. 按 DataRegistry 解析成有类型的对象，检查引用，再按类型顺序做跨数据检查。
## 报错策略：本体有任何错误 → fatal（游戏进不去）；第三方 Mod 有错 → 只禁用它自己，其余照常。
## 第三方 Mod 本身没错、但改坏了本体数据（比如把地图改小了，本体关卡放不下）→ 从最后加载的第三方 Mod 开始逐个禁用。

const BUILTIN_ROOT: String = "res://mods"
const USER_ROOT: String = "user://mods"

static var _default_data: GameData = null


## 只加载本体（res://mods），结果缓存起来。测试和压测用。
static func default_data() -> GameData:
	if _default_data == null:
		_default_data = load_game_data(PackedStringArray([BUILTIN_ROOT]), PackedStringArray())
	return _default_data


static func load_game_data(builtin_roots: PackedStringArray = PackedStringArray([BUILTIN_ROOT]),
		user_roots: PackedStringArray = PackedStringArray([USER_ROOT])) -> GameData:
	var mods: Array = []
	for r in builtin_roots:
		mods.append_array(_discover(r, true))
	for r in user_roots:
		mods.append_array(_discover(r, false))
	mods.sort_custom(_mod_order)
	_check_duplicates(mods)
	_check_depends(mods)

	# 先只加载本体：本体自己有错就是致命错误
	var base_mods: Array = mods.filter(func(m: ModInfo) -> bool: return m.builtin and m.enabled)
	var base_broken: bool = mods.any(func(m: ModInfo) -> bool: return m.builtin and not m.enabled)
	var report := LoadReport.new()
	var data: GameData = _build(base_mods, report)
	if base_broken or not report.is_empty():
		data.fatal = true
		for m in mods:
			if not m.builtin and m.enabled:
				m.disable("未加载：本体数据有错")
		data.mods = mods
		for m in mods:
			if m.builtin:
				data.problems.append_array(m.problems)
		data.problems.append_array(report.problems)
		return data

	# 再加上第三方 Mod：有错的逐个禁用，直到没有错误
	var active: Array = mods.filter(func(m: ModInfo) -> bool: return m.enabled)
	while true:
		report = LoadReport.new()
		var candidate: GameData = _build(active, report)
		if report.is_empty():
			data = candidate
			break
		var bad_ids: PackedStringArray = report.mods_with_problems()
		var bad_user: Array = active.filter(func(m: ModInfo) -> bool: return not m.builtin and bad_ids.has(m.id()))
		if not bad_user.is_empty():
			for m in bad_user:
				m.disable("已禁用：数据有错", report.for_mod(m.id()))
				active.erase(m)
		else:
			var last: ModInfo = null
			for m in active:
				if not m.builtin:
					last = m
			if last == null:
				# 理论上不会发生（只剩本体时第一轮已经验证过），保险起见按本体出错处理
				candidate.fatal = true
				data = candidate
				data.problems.append_array(report.problems)
				break
			last.disable("已禁用：它改动的数据导致本体数据出错", report.problems.duplicate())
			active.erase(last)
		_check_depends(mods)
		active = active.filter(func(m: ModInfo) -> bool: return m.enabled)

	data.mods = mods
	for m in mods:
		data.problems.append_array(m.problems)
	return data


# ---------- 发现与排序 ----------

static func _discover(root: String, builtin: bool) -> Array:
	var out: Array = []
	if not DirAccess.dir_exists_absolute(root):
		return out
	var dirs: PackedStringArray = DirAccess.get_directories_at(root)
	dirs.sort()
	for d in dirs:
		var m := ModInfo.new()
		m.root = root.path_join(d)
		m.builtin = builtin
		out.append(m)
		var path: String = m.root.path_join("mod.json")
		var label: String = _display(path)
		var ctx := LoadContext.new().at(d, label)
		if not FileAccess.file_exists(path):
			ctx.error("", "Mod 文件夹里没有 mod.json")
			m.disable("缺少 mod.json", ctx.report.problems)
			continue
		var read: Array = _read_json(path, ctx)
		if read[0]:
			m.manifest = SchemaParser.parse(DataRegistry.manifest(), read[1], ctx) as ModManifest
		if not ctx.report.is_empty() or m.manifest == null:
			m.manifest = null
			m.disable("mod.json 有错", ctx.report.problems)
	return out


static func _mod_order(a: ModInfo, b: ModInfo) -> bool:
	# 没有可用 mod.json 的排在最后
	if (a.manifest == null) != (b.manifest == null):
		return a.manifest != null
	if a.manifest == null:
		return a.root < b.root
	if a.manifest.load_order != b.manifest.load_order:
		return a.manifest.load_order < b.manifest.load_order
	return a.manifest.id < b.manifest.id


static func _check_duplicates(mods: Array) -> void:
	var seen: Dictionary = {}
	for m in mods:
		if not m.enabled:
			continue
		var id: String = m.id()
		if seen.has(id):
			var label: String = _display(m.root.path_join("mod.json"))
			m.disable("已禁用：id 重复", [LoadProblem.new(id, label, -1, "", "id",
					"和 %s 的 id 重复，只加载先加载的那个" % _display(seen[id]))])
		else:
			seen[id] = m.root


## 依赖没有加载的 Mod 也不加载；反复检查直到稳定（A 依赖 B、B 被禁用时 A 也禁用）。
static func _check_depends(mods: Array) -> void:
	var changed: bool = true
	while changed:
		changed = false
		var ids: PackedStringArray = PackedStringArray()
		for m in mods:
			if m.enabled:
				ids.append(m.id())
		for m in mods:
			if not m.enabled:
				continue
			for dep in m.manifest.depends:
				if not ids.has(dep):
					var label: String = _display(m.root.path_join("mod.json"))
					m.disable("未加载：依赖的 Mod 没有加载", [LoadProblem.new(m.id(), label, -1, "", "depends",
							"依赖的 Mod「%s」没有加载" % dep)])
					changed = true
					break


# ---------- 读取、合并、解析 ----------

static func _build(mods: Array, report: LoadReport) -> GameData:
	var data := GameData.new()
	var types: Array = DataRegistry.types()
	var raw_tables: Dictionary = {}
	var raw_singles: Dictionary = {}
	for schema in types:
		raw_tables[schema.type_id] = {}
		raw_singles[schema.type_id] = {"data": {}, "sources": {}, "last_mod": "", "last_file": ""}

	for m in mods:
		var seen_in_mod: Dictionary = {}
		for schema in types:
			if schema.single:
				_read_single(m, schema, raw_singles[schema.type_id], report)
			else:
				_read_list(m, schema, raw_tables[schema.type_id], seen_in_mod, report)

	# 解析
	for schema in types:
		var ctx := LoadContext.new(report)
		if schema.single:
			var merged: Dictionary = raw_singles[schema.type_id]
			ctx.at(merged["last_mod"], merged["last_file"])
			ctx.key_sources = merged["sources"]
			var obj: GameDef = SchemaParser.parse(schema, merged["data"], ctx) as GameDef
			obj.source_mod = merged["last_mod"]
			obj.source_file = merged["last_file"]
			data.singles[schema.type_id] = obj
			continue
		var table: Dictionary = {}
		var entries: Dictionary = raw_tables[schema.type_id]
		for id in entries:
			var e: Dictionary = entries[id]
			ctx.at(e["mod"], e["file"], e["index"], id)
			var obj: GameDef = SchemaParser.parse(schema, e["raw"], ctx) as GameDef
			if obj == null:
				continue
			obj.id = id
			obj.source_mod = e["mod"]
			obj.source_file = e["file"]
			obj.source_index = e["index"]
			obj.overrode_mod = e["overrode"]
			table[id] = obj
		data.tables[schema.type_id] = table

	# 引用检查，再按类型顺序做跨数据检查和连接
	for pass_index in 2:
		for schema in types:
			var ctx := LoadContext.new(report)
			for obj in _objects(data, schema):
				ctx.at(obj.source_mod, obj.source_file, obj.source_index, obj.id)
				if schema.single:
					ctx.key_sources = raw_singles[schema.type_id]["sources"]
				if pass_index == 0:
					SchemaParser.check_refs(schema, obj, data, ctx)
				else:
					obj.finish(data, ctx)
	return data


static func _objects(data: GameData, schema: DefSchema) -> Array:
	if schema.single:
		return [data.singles[schema.type_id]]
	return data.table(schema.type_id).values()


static func _read_single(m: ModInfo, schema: DefSchema, merged: Dictionary, report: LoadReport) -> void:
	var path: String = m.root.path_join("data").path_join(schema.type_id + ".json")
	if not FileAccess.file_exists(path):
		return
	var label: String = _display(path)
	var ctx := LoadContext.new(report).at(m.id(), label)
	var read: Array = _read_json(path, ctx)
	if not read[0]:
		return
	if typeof(read[1]) != TYPE_DICTIONARY:
		ctx.error("", "文件内容应当是一个对象 { … }，实际是%s" % SchemaParser.describe(read[1]))
		return
	for key in read[1]:
		merged["data"][key] = read[1][key]
		merged["sources"][key] = [m.id(), label]
	merged["last_mod"] = m.id()
	merged["last_file"] = label


static func _read_list(m: ModInfo, schema: DefSchema, entries: Dictionary, seen_in_mod: Dictionary,
		report: LoadReport) -> void:
	var dir: String = m.root.path_join("data").path_join(schema.type_id)
	if not DirAccess.dir_exists_absolute(dir):
		return
	var files: PackedStringArray = DirAccess.get_files_at(dir)
	files.sort()
	for fname in files:
		if fname.get_extension().to_lower() != "json":
			continue
		var path: String = dir.path_join(fname)
		var label: String = _display(path)
		var ctx := LoadContext.new(report).at(m.id(), label)
		var read: Array = _read_json(path, ctx)
		if not read[0]:
			continue
		if typeof(read[1]) != TYPE_ARRAY:
			ctx.error("", "文件内容应当是一个列表 [ {…}, {…} ]，实际是%s" % SchemaParser.describe(read[1]))
			continue
		var records: Array = read[1]
		for k in records.size():
			var rec: Variant = records[k]
			ctx.at(m.id(), label, k)
			if typeof(rec) != TYPE_DICTIONARY:
				ctx.error("", "每条记录应当是一个对象 { … }，实际是%s" % SchemaParser.describe(rec))
				continue
			var id: Variant = rec.get("id")
			if not SchemaParser.is_valid_id(id):
				ctx.error("id", "缺少 id，或 id 不合规（要以小写字母开头，只能有小写字母、数字、下划线），实际是%s" \
						% SchemaParser.describe(id))
				continue
			ctx.record_id = id
			var key: String = schema.type_id + "/" + id
			if seen_in_mod.has(key):
				ctx.error("id", "和 %s 重复：同一个 Mod 里 id 不能重复" % seen_in_mod[key])
				continue
			seen_in_mod[key] = "%s 第 %d 条" % [label, k + 1]
			var overrode: String = ""
			if entries.has(id):
				overrode = entries[id]["mod"]
			entries[id] = {"raw": rec, "mod": m.id(), "file": label, "index": k, "overrode": overrode}


## 返回 [成功与否, 解析出的值]
static func _read_json(path: String, ctx: LoadContext) -> Array:
	var text: String = FileAccess.get_file_as_string(path)
	if text == "" and FileAccess.get_open_error() != OK:
		ctx.error("", "读不了文件：%s" % error_string(FileAccess.get_open_error()))
		return [false, null]
	if text.begins_with("\ufeff"):
		text = text.substr(1)
	var json := JSON.new()
	if json.parse(text) != OK:
		ctx.error("", "JSON 格式错误（第 %d 行）：%s" % [json.get_error_line(), json.get_error_message()])
		return [false, null]
	return [true, json.data]


## 报错里显示的路径：res://mods/... 显示成 mods/...
static func _display(path: String) -> String:
	return path.substr(6) if path.begins_with("res://") else path
