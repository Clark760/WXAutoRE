class_name BattleHud
extends Control

## 战斗时的界面：双方人数、每一路的战况、倍速和暂停、战报（排行、日志、施法诊断）、点中单位的状态、
## 编组条、多路画中画。失败回放时也用它：回放的是重算的那一场，战报还是原来打完的那一场。

const TOP: float = 56.0
const REFRESH_SECONDS: float = 0.2

## 要在战场上找到这些单位（点了编组条、日志里的一条）
signal locate_requested(units: PackedInt32Array)
signal lane_requested(lane: int)

const HINT: String = "点单位看状态 · 拖动平移 · 滚轮缩放 · F 看全图 · 1～9 找编组 · Tab 排行 · L 日志 · F4 诊断 · P 画中画 · N 伤害数字"

var lanes: LaneStatus = LaneStatus.new()
var diagnosis: SkillDiagnosis
var rank: RankPanel
var log_panel: LogPanel
var status: UnitStatus
var windows: LaneWindows
var log: BattleLog

var _sim: BattleSim
var _clock: BattleClock
var _title: Label
var _numbers: Label
var _lane_box: HBoxContainer
var _pause: Button
var _speeds: Array[Button] = []
var _controls: HBoxContainer
var _view: BattleView
var _groups: GroupBar
## 组号 → 这一组在战斗里的单位下标
var _group_units: Dictionary = {}
var _group_modes: Dictionary = {}
## 上一次写在编组条上的人数
var _notes: Array = []
var _hint: Control
## [按钮, 面板]，三块战报同一时刻只开一块
var _reports: Array = []
var _windows_button: Button
var _wait: float = 0.0


func _init(atlas: GlyphAtlas) -> void:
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
	diagnosis = SkillDiagnosis.new()
	rank = RankPanel.new(atlas)
	log_panel = LogPanel.new()
	log_panel.unit_requested.connect(func(unit: int) -> void: locate_requested.emit(PackedInt32Array([unit])))
	for pair in [["排行", rank], ["日志", log_panel], ["施法诊断", diagnosis]]:
		var panel: ReportPanel = pair[1]
		panel.margin_top = TOP + 10.0
		add_child(panel)
		var b: Button = UiKit.button(pair[0], func() -> void: toggle_report(panel), 13)
		row.add_child(b)
		_reports.append([b, panel])
	_windows_button = UiKit.button("画中画", _toggle_windows, 13)
	_windows_button.tooltip_text = "镜头拉近看一路时，别的路在右边各开一个小窗"
	row.add_child(_windows_button)

	windows = LaneWindows.new()
	windows.lane_picked.connect(func(lane: int) -> void: lane_requested.emit(lane))
	add_child(windows)
	status = UnitStatus.new(atlas)
	add_child(status)
	var foot: VBoxContainer = UiKit.vbox(6)
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_top = -80.0
	foot.offset_bottom = -4.0
	add_child(foot)
	_groups = GroupBar.new()
	_groups.picked.connect(_find_group)
	foot.add_child(_groups)
	_hint = PanelContainer.new()
	_hint.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 4, 4))
	_hint.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_child(UiKit.label(HINT, 12, UiKit.DIM))
	foot.add_child(_hint)


## real：真正在打的那一场；false 是失守回放，战报留着原来那一场的
func bind(sim: BattleSim, clock: BattleClock, view: BattleView, title: String, run: RunState, real: bool) -> void:
	_sim = sim
	_clock = clock
	_view = view
	_title.text = title
	_controls.visible = real
	_hint.visible = real
	_windows_button.visible = real
	if real:
		log = BattleLog.new(sim)
		diagnosis.bind(sim)
		rank.bind(sim)
		log_panel.bind_log(log, sim)
	else:
		toggle_report(null)
	# 上阵的人按先后就是战斗里的 0、1、2……
	var group_of := PackedInt32Array()
	_group_units = {}
	_group_modes = {}
	_groups.clear()
	for u: OwnedUnit in run.deployed():
		if u.group > 0:
			_group_units.get_or_add(u.group, PackedInt32Array()).append(group_of.size())
			_group_modes.get_or_add(u.group, []).append(u)
		group_of.append(u.group)
	for n in _group_modes:
		_group_modes[n] = RunState.guard_of(_group_modes[n])
	status.bind(sim, group_of)
	UiKit.clear(_lane_box)
	for lane in sim.map.lane_names.size():
		_lane_box.add_child(UiKit.label("", 14))
	_wait = 0.0
	lanes.update(sim)
	windows.bind(sim, view, lanes)
	_show_controls()


## screen：没被顶栏和结算面板挡住的战场区域；right：右边从哪里开始被结算面板占着，INF = 没有
func refresh(delta: float, screen: Rect2, right: float) -> void:
	if log != null and _controls.visible:
		log.update(lanes)
	windows.right_limit = INF
	for pair in _reports:
		pair[1].right_limit = right
		if pair[1].visible:
			windows.right_limit = pair[1].position.x
	windows.refresh(delta, screen, [status, rank, log_panel, diagnosis], _controls.visible and _sim.is_running())
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = REFRESH_SECONDS
	lanes.update(_sim)
	var st: BattleState = _sim.st
	_numbers.text = "%.0f 秒　我方 %d　敌方 %d" % [_sim.time, st.alive_count[BattleState.TEAM_ALLY], st.alive_count[BattleState.TEAM_ENEMY]]
	_refresh_groups()
	for lane in _lane_box.get_child_count():
		var l: Label = _lane_box.get_child(lane)
		var name_text: String = _sim.map.lane_names[lane]
		if lanes.enemies[lane] == 0:
			l.text = "%s 已清空" % name_text
			l.add_theme_color_override("font_color", UiKit.GREEN)
		else:
			l.text = "%s 敌 %d · 我 %d · 最近 %d 步" % [name_text, lanes.enemies[lane], lanes.allies[lane], lanes.nearest[lane]]
			l.add_theme_color_override("font_color", UiKit.RED if lanes.is_danger(lane) else UiKit.PAPER)


func _refresh_groups() -> void:
	var numbers: Array = _group_units.keys()
	numbers.sort()
	# 人数一变就重建标签；没变时不动，不然按下去还没松开标签就没了
	var notes: Array = numbers.map(func(n: int) -> String:
		return "%d/%d 人" % [_living(_group_units[n]).size(), _group_units[n].size()])
	if _notes == notes and _groups.get_child_count() == notes.size():
		return
	_notes = notes
	_groups.clear()
	for k in numbers.size():
		_groups.add_group(numbers[k], notes[k], _group_modes[numbers[k]], false, false)


func _living(units: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in units:
		if _sim.st.alive[i] == 1:
			out.append(i)
	return out


## 在战场上找到第 n 组；再点一次取消
func _find_group(n: int) -> void:
	if not _group_units.has(n):
		return
	var units: PackedInt32Array = _living(_group_units[n])
	if _view.marks.group == units:
		units = PackedInt32Array()
	_view.marks.group = units
	if not units.is_empty():
		locate_requested.emit(units)


## 开一块战报，别的收起来；已经开着就收起来。null = 全部收起
func toggle_report(panel: ReportPanel) -> void:
	for pair in _reports:
		pair[1].visible = pair[1] == panel and not panel.visible
	_show_controls()


func _toggle_windows() -> void:
	windows.enabled = not windows.enabled
	_show_controls()


func _show_controls() -> void:
	if _clock == null:
		return
	for pair in _reports:
		pair[0].add_theme_color_override("font_color", UiKit.GOLD if pair[1].visible else UiKit.PAPER)
	_windows_button.add_theme_color_override("font_color", UiKit.GOLD if windows.enabled else UiKit.DIM)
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
			toggle_report(diagnosis)
		KEY_TAB:
			toggle_report(rank)
		KEY_L:
			toggle_report(log_panel)
		KEY_P:
			_toggle_windows()
		KEY_N:
			_view.damage_layer.visible = not _view.damage_layer.visible
		_:
			if event.keycode >= KEY_1 and event.keycode <= KEY_9:
				_find_group(event.keycode - KEY_0)
	_show_controls()
