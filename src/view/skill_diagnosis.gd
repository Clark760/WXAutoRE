class_name SkillDiagnosis
extends PanelContainer

## 施法诊断面板（F4，设计文档 7.5）：每个功法触发、施放了几次，没放出来是因为什么。
## 数字来自 BattleSkills.summary()，每 0.25 秒刷新一次。

const REFRESH_SECONDS: float = 0.25
## 功法超过这么多行就用小字，不然一屏放不下
const DENSE_ROWS: int = 34

## 离屏幕上边多远
var margin_top: float = 14.0
## 面板右边不能超过这里（结算面板占着右边时用），INF 表示贴着屏幕右边
var right_limit: float = INF

var _sim: BattleSim
var _table: GridContainer
var _wait: float = 0.0


func _ready() -> void:
	visible = false
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.10, 0.09, 0.08, 0.88)
	box.set_corner_radius_all(6)
	box.set_content_margin_all(12)
	add_theme_stylebox_override("panel", box)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_table = GridContainer.new()
	_table.columns = 4
	_table.add_theme_constant_override("h_separation", 18)
	_table.add_theme_constant_override("v_separation", 2)
	add_child(_table)
	visibility_changed.connect(func() -> void: _wait = 0.0)


func bind(sim: BattleSim) -> void:
	_sim = sim
	_wait = 0.0


func _process(delta: float) -> void:
	if not visible or _sim == null:
		return
	_place()
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = REFRESH_SECONDS
	var cells: Array = [["功法", 0], ["触发", 0], ["施放", 0], ["没放出来的原因", 0]]
	for row in _sim.skills.summary():
		var counts: PackedInt32Array = row[1]
		var why := PackedStringArray()
		for s in range(BattleSkills.Stat.NO_TARGET, BattleSkills.STAT_COUNT):
			if counts[s] > 0:
				why.append("%s %d" % [BattleSkills.STAT_NAMES[s], counts[s]])
		if counts[BattleSkills.Stat.INVALID] > 0:
			why.append("无效施放 %d" % counts[BattleSkills.Stat.INVALID])
		var cast: String = str(counts[BattleSkills.Stat.CAST])
		if counts[BattleSkills.Stat.COMBO] > 0:
			cast += "（连携 %d）" % counts[BattleSkills.Stat.COMBO]
		cells.append_array([[row[0].name, 1], [str(counts[BattleSkills.Stat.TRIGGERED]), 1], [cast, 1], [" · ".join(why), 2]])
	if cells.size() == 4:
		cells = [["这一局没有会放功法的单位", 0], ["", 0], ["", 0], ["", 0]]
	_fill(cells)
	reset_size()
	_place()


func _place() -> void:
	position = Vector2(minf(get_viewport_rect().size.x, right_limit) - size.x - 14.0, margin_top)


## cells：[文字, 样式]，样式 0 表头、1 正文、2 次要
func _fill(cells: Array) -> void:
	var dense: bool = cells.size() / _table.columns > DENSE_ROWS
	_table.add_theme_constant_override("v_separation", -2 if dense else 2)
	while _table.get_child_count() < cells.size():
		_table.add_child(Label.new())
	for k in _table.get_child_count():
		var label: Label = _table.get_child(k)
		label.visible = k < cells.size()
		if label.visible:
			label.text = cells[k][0]
			label.add_theme_font_size_override("font_size", 12 if dense else 14)
			label.add_theme_color_override("font_color", [Color("cbbf9f"), Color("f3ead8"), Color("a89f8d")][cells[k][1]])
