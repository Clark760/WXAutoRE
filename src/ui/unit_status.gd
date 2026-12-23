class_name UnitStatus
extends PanelContainer

## 战斗中点中的单位现在怎么样（设计文档 4.8）：气血内力、正在干什么、身上的状态、属性被改了多少、
## 每个功法好了没有、为什么没放、一共打了多少。固定在左上角，隔一小会儿刷新一次。

const WIDTH: float = 330.0
const REFRESH_SECONDS: float = 0.15
const HP_COLOR: Color = Color("3f9e66")
const ENEMY_HP_COLOR: Color = Color("b8463c")
const MP_COLOR: Color = Color("3a86c4")

var unit: int = -1

var _atlas: GlyphAtlas
var _sim: BattleSim
## 每个单位编在第几组，下标同战斗里的单位；超出范围的是敌人
var _group_of: PackedInt32Array = PackedInt32Array()
var _icon: TextureRect
var _title: Label
var _subtitle: Label
var _hp: ProgressBar
var _mp: ProgressBar
var _text: RichTextLabel
var _wait: float = 0.0


func _init(atlas: GlyphAtlas) -> void:
	_atlas = atlas
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(WIDTH, 0)
	position = Vector2(12, BattleHud.TOP + 10.0)
	var v: VBoxContainer = UiKit.vbox(6)
	add_child(v)
	var head: HBoxContainer = UiKit.hbox(10)
	v.add_child(head)
	_icon = UiKit.icon(null, 42)
	head.add_child(_icon)
	var names: VBoxContainer = UiKit.vbox(0)
	_title = UiKit.label("", 19)
	_subtitle = UiKit.label("", 13, UiKit.DIM)
	names.add_child(_title)
	names.add_child(_subtitle)
	head.add_child(names)
	_hp = _bar()
	_mp = _bar()
	_mp.add_theme_stylebox_override("fill", UiKit.box(MP_COLOR, 3, 0))
	v.add_child(_hp)
	v.add_child(_mp)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.custom_minimum_size = Vector2(WIDTH - 24.0, 0)
	_text.add_theme_font_size_override("normal_font_size", 13)
	v.add_child(_text)


static func _bar() -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, 18)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_theme_stylebox_override("background", UiKit.box(Color("1d1915"), 3, 0))
	var l: Label = UiKit.label("", 12)
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.add_child(l)
	return b


static func _set_bar(b: ProgressBar, value: float, top: float, text: String) -> void:
	b.max_value = maxf(1.0, top)
	b.value = value
	(b.get_child(0) as Label).text = text


func bind(sim: BattleSim, group_of: PackedInt32Array) -> void:
	_sim = sim
	_group_of = group_of
	show_unit(-1)


func show_unit(i: int) -> void:
	unit = i
	visible = i >= 0
	_wait = 0.0
	if i < 0:
		return
	var d: UnitDef = _sim.st.unit_def(i)
	_icon.texture = _atlas.texture_for(d)
	_title.text = d.name
	_title.add_theme_color_override("font_color", UiKit.star_color(d.star) if d.star > 0 else UiKit.PAPER)
	var ours: bool = _sim.st.team[i] == BattleState.TEAM_ALLY
	var parts := PackedStringArray([UnitInfo.kind_line(d)])
	if ours:
		if i < _group_of.size() and _group_of[i] > 0:
			parts.append("%d 组" % _group_of[i])
		parts.append("驻守" if _sim.st.mode[i] == BattleState.MODE_GUARD else "迎击")
	_subtitle.text = " · ".join(parts)
	_hp.add_theme_stylebox_override("fill", UiKit.box(HP_COLOR if ours else ENEMY_HP_COLOR, 3, 0))
	_mp.visible = d.mp_max > 0.0


func _process(delta: float) -> void:
	if not visible or _sim == null:
		return
	size = Vector2(WIDTH, 0.0)
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = REFRESH_SECONDS
	var st: BattleState = _sim.st
	var shield: float = st.shield[unit] if st.shield_until[unit] > _sim.time else 0.0
	_set_bar(_hp, st.hp[unit], st.hp_max[unit], "气血 %d / %d%s" % [
		maxi(0, ceili(st.hp[unit])), roundi(st.hp_max[unit]), "　护盾 %d" % roundi(shield) if shield >= 0.5 else ""])
	_set_bar(_mp, st.mp[unit], st.mp_max[unit], "内力 %d / %d" % [roundi(st.mp[unit]), roundi(st.mp_max[unit])])
	_text.text = "\n".join(lines(_sim, unit))


## 面板里的正文，一行一条（BBCode）
static func lines(sim: BattleSim, i: int) -> PackedStringArray:
	var st: BattleState = sim.st
	var out := PackedStringArray([_paint(doing(sim, i), UiKit.GOLD)])
	if st.alive[i] == 1:
		var buffs: PackedStringArray = _buff_lines(sim, i)
		if not buffs.is_empty():
			out.append(" · ".join(buffs))
		out.append(_stat_line(sim, i))
	var s: BattleStats = sim.stats
	var total: String = "打出 %d　挨了 %d" % [roundi(s.dealt[i]), roundi(s.taken[i])]
	if s.healed[i] >= 0.5:
		total += "　治疗 %d" % roundi(s.healed[i])
	if s.kills[i] > 0:
		total += "　打倒 %d" % s.kills[i]
	out.append(total)
	for k in range(st.first_skill[i], st.first_skill[i] + st.skill_count[i]):
		out.append_array(_skill_lines(sim, i, k))
	return out


## 他现在在干什么
static func doing(sim: BattleSim, i: int) -> String:
	var st: BattleState = sim.st
	if st.alive[i] == 0:
		var killer: int = st.hurt_by[i]
		return "%.0f 秒时倒下%s" % [sim.stats.died_at[i], "，最后被%s打中" % st.unit_def(killer).name if killer >= 0 and killer != i else ""]
	if not sim.is_running():
		return "打完了"
	match st.state[i]:
		BattleState.UnitState.CASTING:
			return "正在使「%s」" % sim.skills.defs[st.cast_skill[i]].name if st.cast_skill[i] >= 0 else "正在使功法"
		BattleState.UnitState.CONTROLLED:
			return "被控制，动不了"
		BattleState.UnitState.ATTACKING:
			return "正在打%s" % st.unit_def(st.target[i]).name if st.target[i] >= 0 else "正在打"
		BattleState.UnitState.MOVING:
			return "去找敌人"
		BattleState.UnitState.ADVANCING:
			return "冲向城门"
		BattleState.UnitState.RETURNING:
			return "没有敌人要打，回原位"
		BattleState.UnitState.BLOCKED:
			return "被挡住 %.0f 秒" % st.blocked_time[i] if st.blocked_time[i] >= 1.0 else "被挡住"
	return "守在原位"


static func _buff_lines(sim: BattleSim, i: int) -> PackedStringArray:
	var out := PackedStringArray()
	var b: int = sim.st.buff_head[i]
	while b >= 0:
		var d: BuffDef = sim.buffs.def[b]
		var text: String = d.name
		if sim.buffs.stacks[b] > 1:
			text += " ×%d" % sim.buffs.stacks[b]
		if sim.buffs.until[b] >= 0.0:
			text += " %.0f 秒" % ceilf(sim.buffs.until[b] - sim.time)
		out.append(_paint(text, Color("f0938a") if d.is_debuff else UiKit.GREEN))
		b = sim.buffs.next[b]
	return out


## 属性。被 Buff 改过的上色：变好是绿的，变差是红的
static func _stat_line(sim: BattleSim, i: int) -> String:
	var st: BattleState = sim.st
	var d: UnitDef = st.unit_def(i)
	var out := PackedStringArray()
	if d.atk > 0.0:
		out.append(_stat("外攻 %d", st.atk[i], d.atk))
	if d.iat > 0.0:
		out.append(_stat("内攻 %d", st.iat[i], d.iat))
	out.append(_stat("外防 %d", st.def_ext[i], d.def_ext))
	out.append(_stat("内防 %d", st.def_int[i], d.def_int))
	out.append(_stat("射程 %d", st.attack_range[i], d.attack_range))
	out.append(_stat("%.1f 秒一击", st.attack_interval[i], d.attack_interval, true))
	return " · ".join(out)


static func _stat(format: String, now: float, base: float, less_is_better: bool = false) -> String:
	# 换行时别把数字和单位拆开
	var text: String = (format % now).replace(" ", "\u00a0")
	if absf(now - base) < 0.01:
		return _paint(text, UiKit.DIM)
	return _paint(text, UiKit.GREEN if (now > base) != less_is_better else Color("f0938a"))


static func _skill_lines(sim: BattleSim, i: int, k: int) -> PackedStringArray:
	var d: SkillDef = sim.skills.defs[k]
	var at: int = k * BattleSkills.STAT_COUNT
	var stats: PackedInt32Array = sim.skills.stats
	var note: String = "放了 %d 次" % stats[at + BattleSkills.Stat.CAST]
	if stats[at + BattleSkills.Stat.COMBO] > 0:
		note += "（连携 %d）" % stats[at + BattleSkills.Stat.COMBO]
	if sim.stats.skill_damage[k] >= 0.5:
		note += "　伤害 %d" % roundi(sim.stats.skill_damage[k])
	if sim.stats.skill_heal[k] >= 0.5:
		note += "　治疗 %d" % roundi(sim.stats.skill_heal[k])
	var out := PackedStringArray(["%s　%s" % [_paint("「%s」" % d.name, UiKit.GOLD), note]])
	if sim.st.alive[i] == 1:
		out.append(_paint("　" + _waiting_for(sim, i, k), UiKit.DIM))
	return out


## 这个功法现在差什么
static func _waiting_for(sim: BattleSim, i: int, k: int) -> String:
	var st: BattleState = sim.st
	var d: SkillDef = sim.skills.defs[k]
	if st.cast_skill[i] == k:
		return "正在施放"
	var cooldown: float = sim.skills.ready_at[k] - sim.time
	if cooldown > 0.05:
		return "冷却还有 %.1f 秒" % cooldown
	if d.trigger.code == TriggerDef.Type.MP_FULL and st.mp[i] < st.mp_max[i]:
		return "等内力满"
	if sim.skills.used[k] == 1:
		return "这一场已经用过了"
	var fail: int = sim.skills.last_fail[k]
	return "上次没放：%s" % BattleSkills.STAT_NAMES[fail] if fail >= 0 else "随时可以放：%s" % d.description


static func _paint(text: String, color: Color) -> String:
	return "[color=#%s]%s[/color]" % [color.to_html(false), text]
