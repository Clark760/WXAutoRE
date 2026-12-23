class_name SchemaParser
extends RefCounted

## 按 DataRegistry 的字段声明，把一条原始 JSON 记录（Dictionary）解析成有类型的对象。
## 缺必填、类型不对、超出范围、未知字段都报错（报错位置由 LoadContext 给出），不会静默回退。

const ID_PATTERN: String = "^[a-z][a-z0-9_]*$"
const K := FieldSpec.Kind

static var _id_regex: RegEx = null


## raw 解析成 schema.def_script 的一个实例；raw 不是对象时返回 null。path：报错用的前缀，如 "enemies[2]"。
static func parse(schema: DefSchema, raw: Variant, ctx: LoadContext, path: String = "") -> Object:
	if typeof(raw) != TYPE_DICTIONARY:
		ctx.error(path, "应当是一个对象 { … }，实际是%s" % describe(raw))
		return null
	var obj: Object = schema.def_script.new()
	_parse_fields(schema.fields, raw, obj, _prefix(path), ctx)
	return obj


## 记录里的 id 是否合规
static func is_valid_id(id: Variant) -> bool:
	if typeof(id) != TYPE_STRING:
		return false
	if _id_regex == null:
		_id_regex = RegEx.new()
		_id_regex.compile(ID_PATTERN)
	return _id_regex.search(id) != null


## 检查对象里所有引用（REF / REF_LIST）指向的数据都存在。
static func check_refs(schema: DefSchema, obj: Object, data: GameData, ctx: LoadContext, path: String = "") -> void:
	_check_refs(schema.fields, obj, data, ctx, _prefix(path))


## 报错里描述一个值："文本 \"abc\""、"数字 1.5"、"列表"……
static func describe(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "空值"
		TYPE_BOOL:
			return "布尔值 %s" % ("true" if v else "false")
		TYPE_INT, TYPE_FLOAT:
			return "数字 %s" % FieldSpec._num(float(v))
		TYPE_STRING:
			return "文本 \"%s\"" % v
		TYPE_ARRAY:
			return "列表"
		TYPE_DICTIONARY:
			return "对象"
	return type_string(typeof(v))


static func _prefix(path: String) -> String:
	return path + "." if path != "" else ""


static func _parse_fields(fields: Array, raw: Dictionary, obj: Object, prefix: String, ctx: LoadContext) -> void:
	var known: Dictionary = {}
	for f in fields:
		known[f.key] = f
		if f.params_key != "":
			known[f.params_key] = f
	for key in raw.keys():
		if not known.has(key):
			ctx.error(prefix + str(key), _unknown_field_message(str(key), known.keys()))

	for f in fields:
		var path: String = prefix + f.key
		if not raw.has(f.key) or raw[f.key] == null:
			if f.required:
				ctx.error(path, "缺少必填字段")
			else:
				_apply_default(f, obj)
			continue
		var value: Variant = raw[f.key]
		if f.is_list() and typeof(value) == TYPE_ARRAY \
				and ((value as Array).size() < f.min_value or (value as Array).size() > f.max_value):
			ctx.error(path, "项数不对（要求 %s），实际是 %d 项" % [f.range_text(), (value as Array).size()])
			continue
		if f.kind == K.OBJECT:
			if typeof(value) != TYPE_DICTIONARY:
				ctx.error(path, "应当是一个对象 { … }，实际是%s" % describe(value))
				continue
			_parse_fields(f.fields, value, obj, path + ".", ctx)
			continue
		if f.kind == K.LIST:
			if typeof(value) != TYPE_ARRAY:
				ctx.error(path, "应当是一个列表 [ … ]，实际是%s" % describe(value))
				continue
			var items: Array = []
			for k in (value as Array).size():
				var item: Object = parse(f.item, value[k], ctx, "%s[%d]" % [path, k])
				if item != null:
					items.append(item)
			obj.set(f.prop, items)
			continue
		if f.kind == K.VARIANT:
			var parsed: Object = _parse_variant_field(f, value, raw, prefix, ctx)
			if parsed != null:
				obj.set(f.prop, parsed)
			continue
		if f.kind == K.VARIANT_LIST:
			if typeof(value) != TYPE_ARRAY:
				ctx.error(path, "应当是一个列表 [ … ]，实际是%s" % describe(value))
				continue
			var list: Array = []
			for k in (value as Array).size():
				var entry: Object = _parse_variant(f.variant_set, value[k], ctx, "%s[%d]" % [path, k])
				if entry != null:
					list.append(entry)
			obj.set(f.prop, list)
			continue
		var converted: Array = _convert(f, value, path, ctx)
		if converted[0]:
			if f.key == "id" and not is_valid_id(converted[1]):
				ctx.error(path, "id \"%s\" 不合规：要以小写字母开头，只能有小写字母、数字、下划线" % converted[1])
				continue
			obj.set(f.prop, converted[1])


static func _parse_variant_field(f: FieldSpec, value: Variant, raw: Dictionary, prefix: String,
		ctx: LoadContext) -> Object:
	if f.params_key == "":
		return _parse_variant(f.variant_set, value, ctx, prefix + f.key)
	# 类型名和参数分开写：trigger + trigger_params
	var params: Variant = raw.get(f.params_key)
	if params == null:
		params = {}
	if typeof(params) != TYPE_DICTIONARY:
		ctx.error(prefix + f.params_key, "应当是一个对象 { … }，实际是%s" % describe(params))
		return null
	var spec: VariantSpec = _find_variant(f.variant_set, value, ctx, prefix + f.key)
	if spec == null:
		return null
	return _build_variant(f.variant_set, spec, params, ctx, prefix + f.params_key)


## { "<type_key>": 类型名, 参数… } → 对应的 Def 对象
static func _parse_variant(variant_set: VariantSet, raw: Variant, ctx: LoadContext, path: String) -> Object:
	if typeof(raw) != TYPE_DICTIONARY:
		ctx.error(path, "应当是一个对象 { … }，实际是%s" % describe(raw))
		return null
	var name_path: String = path + "." + variant_set.type_key
	if not raw.has(variant_set.type_key):
		ctx.error(name_path, "缺少必填字段（%s的类型，可选值：%s）" % [
			variant_set.title, "、".join(variant_set.names())])
		return null
	var spec: VariantSpec = _find_variant(variant_set, raw[variant_set.type_key], ctx, name_path)
	if spec == null:
		return null
	var params: Dictionary = (raw as Dictionary).duplicate()
	params.erase(variant_set.type_key)
	return _build_variant(variant_set, spec, params, ctx, path)


static func _find_variant(variant_set: VariantSet, value: Variant, ctx: LoadContext, path: String) -> VariantSpec:
	if typeof(value) != TYPE_STRING:
		ctx.error(path, "应当是文本，实际是%s" % describe(value))
		return null
	var spec: VariantSpec = variant_set.find(value)
	if spec == null:
		var best: String = _closest(value, variant_set.names())
		ctx.error(path, "未知%s \"%s\"%s（可选值：%s）" % [variant_set.title, value,
			"，是不是想写 \"%s\"？" % best if best != "" else "", "、".join(variant_set.names())])
	return spec


static func _build_variant(variant_set: VariantSet, spec: VariantSpec, params: Dictionary, ctx: LoadContext,
		path: String) -> Object:
	var obj: Object = variant_set.def_script.new()
	obj.set("code", spec.code)
	obj.set("type_name", spec.name)
	_parse_fields(spec.fields, params, obj, path + ".", ctx)
	return obj


## 返回 [成功与否, 转换后的值]
static func _convert(f: FieldSpec, v: Variant, path: String, ctx: LoadContext) -> Array:
	var t: int = typeof(v)
	match f.kind:
		K.STRING, K.REF:
			if t != TYPE_STRING:
				ctx.error(path, "应当是文本，实际是%s" % describe(v))
				return [false, null]
			return [true, v]
		K.CHAR:
			if t != TYPE_STRING or (v as String).length() != 1:
				ctx.error(path, "应当是一个字，实际是%s" % describe(v))
				return [false, null]
			return [true, v]
		K.ENUM:
			if t != TYPE_STRING or not f.options.has(v):
				ctx.error(path, "应当是 %s 之一，实际是%s" % [" / ".join(f.options), describe(v)])
				return [false, null]
			return [true, v]
		K.BOOL:
			if t != TYPE_BOOL:
				ctx.error(path, "应当是 true 或 false，实际是%s" % describe(v))
				return [false, null]
			return [true, v]
		K.COLOR:
			if t != TYPE_STRING or not Color.html_is_valid(v):
				ctx.error(path, "颜色格式不对，应当像 \"#c8a040\"，实际是%s" % describe(v))
				return [false, null]
			return [true, Color.html(v)]
		K.INT, K.FLOAT:
			if t != TYPE_INT and t != TYPE_FLOAT:
				ctx.error(path, "应当是%s，实际是%s" % ["整数" if f.kind == K.INT else "数字", describe(v)])
				return [false, null]
			var n: float = float(v)
			if f.kind == K.INT and not is_equal_approx(n, roundf(n)):
				ctx.error(path, "应当是整数，实际是%s" % describe(v))
				return [false, null]
			if n < f.min_value or n > f.max_value:
				ctx.error(path, "超出范围（%s），实际是 %s" % [f.range_text(), FieldSpec._num(n)])
				return [false, null]
			return [true, int(roundf(n)) if f.kind == K.INT else n]
		K.REF_LIST, K.STRING_LIST:
			if t != TYPE_ARRAY:
				ctx.error(path, "应当是一个列表 [ … ]，实际是%s" % describe(v))
				return [false, null]
			for k in (v as Array).size():
				if typeof(v[k]) != TYPE_STRING:
					ctx.error("%s[%d]" % [path, k], "应当是文本，实际是%s" % describe(v[k]))
					return [false, null]
			return [true, (v as Array).duplicate()]
		K.ENUM_LIST:
			if t != TYPE_ARRAY:
				ctx.error(path, "应当是一个列表 [ … ]，实际是%s" % describe(v))
				return [false, null]
			for k in (v as Array).size():
				if typeof(v[k]) != TYPE_STRING or not f.options.has(v[k]):
					ctx.error("%s[%d]" % [path, k], "应当是 %s 之一，实际是%s" % [" / ".join(f.options), describe(v[k])])
					return [false, null]
			return [true, (v as Array).duplicate()]
		K.NUMBER_LIST:
			if t != TYPE_ARRAY:
				ctx.error(path, "应当是一个数字列表 [ … ]，实际是%s" % describe(v))
				return [false, null]
			var numbers := PackedFloat64Array()
			for k in (v as Array).size():
				if typeof(v[k]) != TYPE_INT and typeof(v[k]) != TYPE_FLOAT:
					ctx.error("%s[%d]" % [path, k], "应当是数字，实际是%s" % describe(v[k]))
					return [false, null]
				if float(v[k]) < 0.0:
					ctx.error("%s[%d]" % [path, k], "不能是负数，实际是 %s" % FieldSpec._num(float(v[k])))
					return [false, null]
				numbers.append(float(v[k]))
			return [true, numbers]
		K.ROWS:
			if t != TYPE_ARRAY:
				ctx.error(path, "应当是字符串列表 [ \"...\", \"...\" ]，实际是%s" % describe(v))
				return [false, null]
			var rows := PackedStringArray()
			for k in (v as Array).size():
				if typeof(v[k]) != TYPE_STRING:
					ctx.error("%s[%d]" % [path, k], "应当是文本，实际是%s" % describe(v[k]))
					return [false, null]
				rows.append(v[k])
			return [true, rows]
	ctx.error(path, "注册表里的字段类型不认识（这是代码问题）")
	return [false, null]


static func _apply_default(f: FieldSpec, obj: Object) -> void:
	if f.kind == K.OBJECT:
		for sub in f.fields:
			_apply_default(sub, obj)
		return
	if f.default_value == null:
		return
	var v: Variant = f.default_value
	if typeof(v) == TYPE_ARRAY or typeof(v) == TYPE_DICTIONARY:
		v = v.duplicate(true)
	if f.kind == K.INT:
		v = int(v)
	elif f.kind == K.FLOAT:
		v = float(v)
	elif f.kind == K.NUMBER_LIST:
		v = PackedFloat64Array(v)
	obj.set(f.prop, v)


static func _unknown_field_message(key: String, known: Array) -> String:
	if known.is_empty():
		return "未知字段（这里没有任何参数可写）"
	var best: String = _closest(key, PackedStringArray(known))
	var msg: String = "未知字段"
	if best != "":
		msg += "，是不是想写 \"%s\"？" % best
	return msg + "（可用字段：%s）" % "、".join(PackedStringArray(known))


## 最接近的名字；都不像时返回空文本
static func _closest(key: String, known: PackedStringArray) -> String:
	var best: String = ""
	var best_score: float = 0.0
	for k in known:
		var score: float = key.similarity(k)
		if score > best_score:
			best_score = score
			best = k
	return best if best_score >= 0.5 else ""


static func _check_refs(fields: Array, obj: Object, data: GameData, ctx: LoadContext, prefix: String) -> void:
	for f in fields:
		var path: String = prefix + f.key
		match f.kind:
			K.REF:
				var id: String = obj.get(f.prop)
				if id != "" and not data.table(f.ref_type).has(id):
					ctx.error(path, _missing_ref(f.ref_type, id))
			K.REF_LIST:
				var ids: Array = obj.get(f.prop)
				for k in ids.size():
					if not data.table(f.ref_type).has(ids[k]):
						ctx.error("%s[%d]" % [path, k], _missing_ref(f.ref_type, ids[k]))
			K.OBJECT:
				_check_refs(f.fields, obj, data, ctx, path + ".")
			K.LIST:
				var items: Array = obj.get(f.prop)
				for k in items.size():
					_check_refs(f.item.fields, items[k], data, ctx, "%s[%d]." % [path, k])
			K.VARIANT:
				var one: Object = obj.get(f.prop)
				if one != null:
					var one_path: String = prefix + (f.params_key if f.params_key != "" else f.key)
					_check_refs(f.variant_set.find(one.get("type_name")).fields, one, data, ctx, one_path + ".")
			K.VARIANT_LIST:
				var entries: Array = obj.get(f.prop)
				for k in entries.size():
					_check_refs(f.variant_set.find(entries[k].get("type_name")).fields, entries[k], data, ctx,
							"%s[%d]." % [path, k])


static func _missing_ref(type_id: String, id: String) -> String:
	var schema: DefSchema = DataRegistry.get_type(type_id)
	var title: String = schema.title if schema != null else type_id
	return "找不到%s「%s」" % [title, id]
