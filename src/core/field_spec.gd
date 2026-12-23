class_name FieldSpec
extends RefCounted

## 一个数据字段的声明：JSON 里的键、写到对象上的属性、类型、是否必填、默认值、取值范围、中文说明。
## 加载校验和自动生成的数据格式文档都只读这里（设计文档 8.3：注册表是唯一的事实来源）。

enum Kind {
	STRING, INT, FLOAT, BOOL, COLOR, CHAR, ENUM, REF, REF_LIST, STRING_LIST, ROWS, OBJECT, LIST,
	ENUM_LIST, VARIANT, VARIANT_LIST, NUMBER_LIST,
}

## 文档里显示的类型名，顺序和 Kind 一致
const KIND_NAMES: PackedStringArray = [
	"文本", "整数", "数字", "true / false", "颜色（#rrggbb）", "单个字", "枚举", "引用", "引用列表",
	"文本列表", "字符画（每行一个字符串）", "对象", "对象列表",
	"枚举列表", "", "", "数字列表",
]

var key: String = ""
var prop: String = ""
var kind: int = Kind.STRING
var description: String = ""
var required: bool = false
var default_value: Variant = null
var min_value: float = -INF
var max_value: float = INF
## ENUM / ENUM_LIST：可选值
var options: PackedStringArray = PackedStringArray()
## REF / REF_LIST：引用的数据类型（如 "units"）
var ref_type: String = ""
## OBJECT：子字段，写到同一个对象上（例如单位的 stats.hp 写到 UnitDef.hp）
var fields: Array = []
## LIST：每一项的结构，每项解析成一个独立对象
var item: DefSchema = null
## VARIANT / VARIANT_LIST：先写类型名、参数随类型变（触发器、选择器、条件、效果）
var variant_set: VariantSet = null
## VARIANT：不为空时，这个键直接写类型名，参数写在旁边的 params_key 里（trigger + trigger_params）
var params_key: String = ""


func _init(p_key: String = "", p_kind: int = Kind.STRING, p_description: String = "", p_prop: String = "") -> void:
	key = p_key
	kind = p_kind
	description = p_description
	prop = p_prop if p_prop != "" else p_key


func req() -> FieldSpec:
	required = true
	return self


func or_default(value: Variant) -> FieldSpec:
	default_value = value
	return self


func between(lo: float, hi: float) -> FieldSpec:
	min_value = lo
	max_value = hi
	return self


func one_of(values: PackedStringArray) -> FieldSpec:
	options = values
	return self


func refs(type_id: String) -> FieldSpec:
	ref_type = type_id
	return self


func with_fields(sub_fields: Array) -> FieldSpec:
	fields = sub_fields
	return self


func items(schema: DefSchema) -> FieldSpec:
	item = schema
	return self


func variants(p_set: VariantSet, p_params_key: String = "") -> FieldSpec:
	variant_set = p_set
	params_key = p_params_key
	return self


## 文档用：类型的中文描述
func kind_text() -> String:
	if kind == Kind.VARIANT:
		return "%s（见下）" % variant_set.title
	if kind == Kind.VARIANT_LIST:
		return "%s列表（见下）" % variant_set.title
	var text: String = KIND_NAMES[kind]
	if kind == Kind.REF or kind == Kind.REF_LIST:
		text += "（%s）" % ref_type
	return text


## 文档用：取值范围或可选值
func range_text() -> String:
	if kind == Kind.ENUM or kind == Kind.ENUM_LIST:
		return " / ".join(options)
	if is_list() and min_value == max_value:
		return "正好 %s 项" % _num(min_value)
	var parts := PackedStringArray()
	if min_value != -INF:
		parts.append("≥ %s" % _num(min_value))
	if max_value != INF:
		parts.append("≤ %s" % _num(max_value))
	var text: String = "，".join(parts)
	return text + " 项" if text != "" and is_list() else text


## 列表类字段：min_value / max_value 限制的是项数
func is_list() -> bool:
	return kind in [Kind.REF_LIST, Kind.STRING_LIST, Kind.ENUM_LIST, Kind.LIST, Kind.VARIANT_LIST, Kind.NUMBER_LIST]


static func _num(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, roundf(v)) else str(v)
