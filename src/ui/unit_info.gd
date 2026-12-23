class_name UnitInfo
extends PanelContainer

## 单位详情：属性、功法说明，以及和手上侠客的搭配。鼠标停在任何一个单位上时显示。

const WIDTH: float = 330.0

var _atlas: GlyphAtlas
var _body: VBoxContainer
var _shown: UnitDef


func _init(atlas: GlyphAtlas) -> void:
	_atlas = atlas
	custom_minimum_size = Vector2(WIDTH, 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_body = UiKit.vbox(5)
	add_child(_body)


func show_unit(d: UnitDef, owned: Array) -> void:
	visible = d != null
	if d == null or d == _shown:
		return
	_shown = d
	UiKit.clear(_body)
	var head: HBoxContainer = UiKit.hbox(10)
	head.add_child(UiKit.icon(_atlas.texture_for(d), 44))
	var title: VBoxContainer = UiKit.vbox(0)
	title.add_child(UiKit.label(d.name, 20, UiKit.star_color(d.star) if d.star > 0 else UiKit.PAPER))
	title.add_child(UiKit.label(kind_line(d), 13, UiKit.DIM))
	head.add_child(title)
	_body.add_child(head)
	if d.description != "":
		_body.add_child(UiKit.label(d.description, 14, UiKit.PAPER, true))
	_body.add_child(UiKit.label(_stats(d), 13, UiKit.DIM, true))
	for s: SkillDef in d.skill_defs:
		_body.add_child(HSeparator.new())
		var row: HBoxContainer = UiKit.hbox(6)
		row.add_child(UiKit.label(s.name, 15, UiKit.GOLD))
		row.add_child(UiKit.label(" ".join(s.tag_names), 12, UiKit.DIM))
		_body.add_child(row)
		_body.add_child(UiKit.label(s.description, 13, UiKit.PAPER, true))
	var pairs: PackedStringArray = pair_lines(d, owned)
	if not pairs.is_empty():
		_body.add_child(HSeparator.new())
		_body.add_child(UiKit.label("和你手上的侠客搭配", 13, UiKit.DIM))
		_body.add_child(UiKit.label("\n".join(pairs.slice(0, 8)), 13, UiKit.GREEN, true))


## 贴着内容收紧。会换行的文字要等排版完才知道多高，所以每帧收一次，不能只在换内容时收
func _process(_delta: float) -> void:
	if visible:
		size = Vector2(WIDTH, 0.0)


## 手上的侠客变了，下次显示时重新算搭配
func forget() -> void:
	_shown = null


## 一行说明是什么人：星级、门派、种类
static func kind_line(d: UnitDef) -> String:
	var parts := PackedStringArray()
	if d.star > 0:
		parts.append(UiKit.stars(d.star))
	if d.kind == "hero" or d.kind == "disciple":
		parts.append(d.sect_def.name if d.sect_def != null else "江湖散人")
	parts.append({"hero": "侠客", "disciple": "弟子", "enemy": "敌人", "elite": "精英", "boss": "首领"}[d.kind])
	if d.suicider:
		parts.append("直冲城门，只有挡住才停")
	return " · ".join(parts)


static func _stats(d: UnitDef) -> String:
	var parts := PackedStringArray(["气血 %d" % d.hp])
	if d.atk > 0.0:
		parts.append("外攻 %d" % d.atk)
	if d.iat > 0.0:
		parts.append("内攻 %d" % d.iat)
	parts.append("外防 %d" % d.def_ext)
	parts.append("内防 %d" % d.def_int)
	parts.append("射程 %d" % d.attack_range)
	parts.append("%.1f 秒一击" % d.attack_interval)
	parts.append("每秒走 %.1f 格" % (1.0 / d.move_interval))
	if d.mp_max > 0.0:
		parts.append("内力 %d" % d.mp_max)
	return " · ".join(parts)


## 和 owned（UnitDef 列表）里每个侠客的搭配，一条一行
static func pair_lines(d: UnitDef, owned: Array) -> PackedStringArray:
	var out := PackedStringArray()
	if d.kind != "hero":
		return out
	for o: UnitDef in owned:
		for p in SkillPairs.combos(d, o):
			out.append("%s接「%s」→ %s" % [o.name, p.opener_skill.name, p.follower_skill.name])
		for p in SkillPairs.combos(o, d):
			out.append("接%s的「%s」→ %s" % [o.name, p.opener_skill.name, p.follower_skill.name])
		for p in SkillPairs.mediums(d, o):
			out.append("「%s」的状态给%s的「%s」用" % [p.opener_skill.name, o.name, p.follower_skill.name])
		for p in SkillPairs.mediums(o, d):
			out.append("%s的「%s」给「%s」铺路" % [o.name, p.opener_skill.name, p.follower_skill.name])
	return out
