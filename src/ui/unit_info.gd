class_name UnitInfo
extends PanelContainer

## 详情浮层：单位的属性、功法说明、和手上侠客的搭配；秘籍的说明和适合给谁学。鼠标停在单位或秘籍上时显示。

const WIDTH: float = 330.0

var _atlas: GlyphAtlas
var _body: VBoxContainer
var _shown: GameDef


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
	_head(UiKit.icon(_atlas.texture_for(d), 44), d.name, UiKit.star_color(d.star) if d.star > 0 else UiKit.PAPER, kind_line(d))
	if d.description != "":
		_body.add_child(UiKit.label(d.description, 14, UiKit.PAPER, true))
	_body.add_child(UiKit.label(_stats(d), 13, UiKit.DIM, true))
	var m: ManualDef = d.manual_def
	for s: SkillDef in d.skill_defs:
		_body.add_child(HSeparator.new())
		var from_manual: bool = not d.root().skill_defs.has(s)
		_skill(s, d, "秘籍" if from_manual else "")
		if from_manual and s != m.skill_def:
			_body.add_child(UiKit.label(m.description, 13, UiKit.GREEN, true))
	if m != null and m.buff_def != null:
		_body.add_child(HSeparator.new())
		_body.add_child(UiKit.label("%s　秘籍" % m.name, 15, UiKit.GOLD))
		_body.add_child(UiKit.label(m.description, 13, UiKit.GREEN, true))
	var pairs: PackedStringArray = pair_lines(d, owned)
	if not pairs.is_empty():
		_body.add_child(HSeparator.new())
		_body.add_child(UiKit.label("和你手上的侠客搭配", 13, UiKit.DIM))
		_body.add_child(UiKit.label("\n".join(pairs.slice(0, 8)), 13, UiKit.GREEN, true))


## m：null = 收起来。heroes：手上的侠客（OwnedUnit），用来算给谁学最合适
func show_manual(m: ManualDef, heroes: Array) -> void:
	visible = m != null
	if m == null or m == _shown:
		return
	_shown = m
	_head(ManualTile.seal(m, 40.0), m.name, UiKit.PAPER, "秘籍 · %s" % (
			"招式，多会一个功法" if m.skill != "" else ("心法，改满蓝大招" if m.changes_ultimate() else "心法，开战就生效")))
	_body.add_child(UiKit.label(m.description, 14, UiKit.PAPER, true))
	if m.skill_def != null:
		_body.add_child(HSeparator.new())
		_skill(m.skill_def, null)
	if not m.ultimate_tag_names.is_empty():
		_body.add_child(UiKit.label("大招多带标签：%s" % " ".join(m.ultimate_tag_names), 13, UiKit.DIM))
	var lines := PackedStringArray()
	for row in SkillPairs.learners(m, heroes):
		lines.append("%s　%s" % [row[1].def.name, "多 %d 组搭配" % row[0] if row[0] > 0 else "能学，没有新的搭配"])
	_body.add_child(HSeparator.new())
	_body.add_child(UiKit.label("给手上的谁学" if not lines.is_empty() else "手上还没有能学的侠客", 13, UiKit.DIM))
	if not lines.is_empty():
		_body.add_child(UiKit.label("\n".join(lines.slice(0, 6)), 13, UiKit.GREEN, true))


## 浮层顶上：图标、名字、一行小字
func _head(icon: Control, title: String, color: Color, note: String) -> void:
	UiKit.clear(_body)
	var head: HBoxContainer = UiKit.hbox(10)
	head.add_child(icon)
	var text: VBoxContainer = UiKit.vbox(0)
	text.add_child(UiKit.label(title, 20, color))
	text.add_child(UiKit.label(note, 13, UiKit.DIM))
	head.add_child(text)
	_body.add_child(head)


## 一个功法：名字和标签、说明、在 d 身上的威力（d 是 null 时不写）
func _skill(s: SkillDef, d: UnitDef, mark: String = "") -> void:
	var row: HBoxContainer = UiKit.hbox(6)
	row.add_child(UiKit.label(s.name, 15, UiKit.GOLD))
	row.add_child(UiKit.label(" ".join(PackedStringArray([mark]) + s.tag_names if mark != "" else s.tag_names), 12, UiKit.DIM))
	_body.add_child(row)
	_body.add_child(UiKit.label(s.description, 13, UiKit.PAPER, true))
	var power: String = power_line(s, d) if d != null else ""
	if power != "":
		_body.add_child(UiKit.label(power, 13, UiKit.DIM))


## 这一招在 d 身上的威力，按面板属性算，没算对方的防御："外功伤害 214 · 护盾 300"
static func power_line(s: SkillDef, d: UnitDef) -> String:
	var parts := PackedStringArray()
	for e: EffectDef in s.effects:
		var power: float = e.base + (d.iat if e.scale_internal else d.atk) * e.ratio
		match e.code:
			EffectDef.Type.DAMAGE:
				parts.append("%s伤害 %d" % ["内功" if e.is_internal else "外功", roundi(power)])
			EffectDef.Type.HEAL:
				parts.append("治疗 %d" % roundi(power))
			EffectDef.Type.SHIELD:
				parts.append("护盾 %d" % roundi(power))
	return " · ".join(parts)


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
	if d.manual_def != null:
		parts.append("学了「%s」" % d.manual_def.name)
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


## 和 owned（UnitDef 列表，学过秘籍的用学过以后的）里每个侠客的搭配，一条一行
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
