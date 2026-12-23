class_name TagDef
extends GameDef

## 标签（mods/*/data/tags）：门派、状态、技能类别等。状态媒介和连携都靠它（设计文档 7.7）。
## 状态标签和技能标签在加载时编成位，战斗里只比较整数，不比较字符串。

const MAX_BITS: int = 62

var name: String = ""
var kind: String = "misc"
var description: String = ""
## 同类标签里的位编号；状态标签和技能标签各自从 0 开始
var bit: int = -1


func finish(data: GameData, ctx: LoadContext) -> void:
	if kind != "status" and kind != "skill":
		return
	bit = data.next_tag_bit(kind)
	if bit >= MAX_BITS:
		ctx.error("kind", "%s 类标签太多了，最多 %d 个" % [kind, MAX_BITS])
		bit = 0


func mask() -> int:
	return 1 << bit if bit >= 0 else 0


## 把一组标签 id 合成位掩码，并检查类别。不存在的标签在引用检查里已经报过错，这里跳过。
static func mask_of(ids: Array, wanted_kind: String, data: GameData, ctx: LoadContext, path: String) -> int:
	var out: int = 0
	for k in ids.size():
		var t: TagDef = data.tag(ids[k])
		if t == null:
			continue
		if t.kind != wanted_kind:
			ctx.error("%s[%d]" % [path, k] if ids.size() > 1 else path,
					"标签「%s」的类别是 %s，这里只能用 %s 类的标签" % [ids[k], t.kind, wanted_kind])
			continue
		out |= t.mask()
	return out


## 一组标签的显示名，界面用
static func names_of(ids: Array, data: GameData) -> PackedStringArray:
	var out := PackedStringArray()
	for id in ids:
		if data.tag(id) != null:
			out.append(data.tag(id).name)
	return out
