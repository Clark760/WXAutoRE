class_name GroupBar
extends HBoxContainer

## 编组条：每组一个小标签，写着组号、人数和行为模式。
## 备战时：点 = 选中整组，拖到战场 = 整组上场，点"迎击 / 驻守"切换，右键 = 整组下阵。
## 战斗时：点 = 在战场上找到这一组。

signal picked(n: int)
signal drag_started(n: int)
signal guard_toggled(n: int)
signal bench_requested(n: int)

const MODE_NAMES: PackedStringArray = ["迎击", "驻守", "混合"]
const MODE_COLORS: Array[Color] = [Color("f0c75a"), Color("8fb8ff"), Color("b3a68e")]


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 6)


func clear() -> void:
	UiKit.clear(self)


## note：人数那一格写什么；mode 见 RunState.Guard；editable：行为模式能不能点
func add_group(n: int, note: String, mode: int, picked_now: bool, editable: bool) -> void:
	var t := PressTile.new()
	t.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 5, 5, PrepBoard.SELECT_COLOR if picked_now else UiKit.LINE))
	t.tooltip_text = "点 = 选中这一组；拖到战场 = 整组上场；右键 = 整组下阵" if editable else "点 = 在战场上找到这一组"
	var row: HBoxContainer = UiKit.hbox(7)
	row.add_child(UiKit.label(str(n), 16, UiKit.GOLD))
	row.add_child(UiKit.label(note, 13))
	if editable:
		var b: Button = UiKit.button(MODE_NAMES[mode], func() -> void: guard_toggled.emit(n), 12)
		b.add_theme_color_override("font_color", MODE_COLORS[mode])
		b.tooltip_text = "迎击：主动找敌人，支援别路；驻守：只在部署格周围迎敌"
		row.add_child(b)
	else:
		row.add_child(UiKit.label(MODE_NAMES[mode], 12, MODE_COLORS[mode]))
	t.add_child(row)
	t.clicked.connect(func() -> void: picked.emit(n))
	t.drag_started.connect(func() -> void: drag_started.emit(n))
	t.right_clicked.connect(func() -> void: bench_requested.emit(n))
	add_child(t)
