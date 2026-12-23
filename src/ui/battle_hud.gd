class_name BattleHud
extends Control

## 战斗时的界面：双方人数、每一路的战况、倍速和暂停、施法诊断。失败回放时也用它。

const TOP: float = 56.0
const REFRESH_SECONDS: float = 0.2

signal quit_requested

var lanes: LaneStatus = LaneStatus.new()
var diagnosis: SkillDiagnosis

var _sim: BattleSim
var _clock: BattleClock
var _title: Label
var _numbers: Label
var _lane_box: HBoxContainer
var _pause: Button
var _speeds: Array[Button] = []
var _controls: HBoxContainer
var _wait: float = 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 0, 8))
	p.anchor_right = 1.0
	p.offset_bottom = TOP
	add_child(p)
	var row: HBoxContainer = UiKit.hbox(16)
	p.add_child(row)
	_title = UiKit.label("", 20, UiKit.GOLD)
	row.add_child(_title)
	_numbers = UiKit.label("", 15)
	row.add_child(_numbers)
	row.add_child(UiKit.spacer())
	_lane_box = UiKit.hbox(10)
	row.add_child(_lane_box)
	row.add_child(UiKit.spacer())
	_controls = UiKit.hbox(5)
	row.add_child(_controls)
	_pause = UiKit.button("暂停", func() -> void: _clock.paused = not _clock.paused; _show_controls(), 14)
	_pause.custom_minimum_size = Vector2(58, 0)
	_controls.add_child(_pause)
	for k in BattleClock.SPEEDS.size():
		var b: Button = UiKit.button("%d×" % BattleClock.SPEEDS[k], func() -> void: _clock.speed_index = k; _show_controls(), 14)
		_speeds.append(b)
		_controls.add_child(b)
	row.add_child(UiKit.button("施法诊断", func() -> void: diagnosis.visible = not diagnosis.visible, 13))
	diagnosis = SkillDiagnosis.new()
	diagnosis.margin_top = TOP + 10.0
	add_child(diagnosis)


func bind(sim: BattleSim, clock: BattleClock, title: String, with_controls: bool) -> void:
	_sim = sim
	_clock = clock
	_title.text = title
	_controls.visible = with_controls
	diagnosis.bind(sim)
	diagnosis.visible = false
	UiKit.clear(_lane_box)
	for lane in sim.map.lane_names.size():
		_lane_box.add_child(UiKit.label("", 14))
	_wait = 0.0
	lanes.update(sim)
	_show_controls()


func refresh(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = REFRESH_SECONDS
	lanes.update(_sim)
	var st: BattleState = _sim.st
	_numbers.text = "%.0f 秒　我方 %d　敌方 %d" % [_sim.time, st.alive_count[BattleState.TEAM_ALLY], st.alive_count[BattleState.TEAM_ENEMY]]
	for lane in _lane_box.get_child_count():
		var l: Label = _lane_box.get_child(lane)
		var name_text: String = _sim.map.lane_names[lane]
		if lanes.enemies[lane] == 0:
			l.text = "%s 已清空" % name_text
			l.add_theme_color_override("font_color", UiKit.GREEN)
		else:
			l.text = "%s 敌 %d · 我 %d · 最近 %d 步" % [name_text, lanes.enemies[lane], lanes.allies[lane], lanes.nearest[lane]]
			l.add_theme_color_override("font_color", UiKit.RED if lanes.is_danger(lane) else UiKit.PAPER)


func _show_controls() -> void:
	_pause.text = "继续" if _clock.paused else "暂停"
	for k in _speeds.size():
		_speeds[k].add_theme_color_override("font_color", UiKit.GOLD if k == _clock.speed_index else UiKit.DIM)


func handle(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_SPACE:
			_clock.paused = not _clock.paused
		KEY_Q:
			_clock.faster(-1)
		KEY_E:
			_clock.faster(1)
		KEY_F4:
			diagnosis.visible = not diagnosis.visible
	_show_controls()
