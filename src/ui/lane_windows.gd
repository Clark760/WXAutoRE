class_name LaneWindows
extends VBoxContainer

## 多路画中画（设计文档 4.8）：镜头拉近看一路时，别的路在右边各开一个小窗，一直跟着那一路最靠前的敌人。
## 那一路的战况本来就在画面里时，小窗自动收起来；点小窗，主镜头就跳过去。
## 小窗和主画面共用同一个 2D 世界，单位不用再算一遍；字号按主镜头算的几层（飘字、数字、标记）小窗里不画。

signal lane_picked(lane: int)

const WINDOW_SIZE: Vector2 = Vector2(270, 158)
const ZOOM: float = 0.85
## 出现、收起以后至少保持这么久，免得在边上来回闪
const HOLD_SECONDS: float = 0.6
const FOLLOW_SPEED: float = 4.0
## 离画面边上不到这么远，也算看不清那一路
const EDGE: float = 70.0

## 玩家开没开
var enabled: bool = true
## 小窗右边不能超过这里（开着战报时排在战报左边），INF 表示贴着屏幕右边。
## 只能小窗让面板：要是面板让小窗，面板一挪开，被它挡住的那一路又露出来，两边就来回跳。
var right_limit: float = INF

var _sim: BattleSim
var _view: BattleView
var _lanes: LaneStatus
var _windows: Array = []


class LaneWindow:
	extends PanelContainer
	signal picked
	var camera: Camera2D
	var viewport: SubViewport
	var title: Label
	## 正在看战场上的哪一点
	var at: Vector2 = Vector2.INF
	var hold: float = 0.0
	var danger: bool = false

	func _init(world: World2D) -> void:
		var stack := Control.new()
		stack.custom_minimum_size = WINDOW_SIZE
		stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(stack)
		var box := SubViewportContainer.new()
		box.stretch = true
		box.size = WINDOW_SIZE
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_child(box)
		viewport = SubViewport.new()
		viewport.disable_3d = true
		viewport.world_2d = world
		viewport.canvas_cull_mask = 0xFFFFFFFF & ~BattleView.MAIN_ONLY_LAYER
		viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
		box.add_child(viewport)
		camera = Camera2D.new()
		camera.zoom = Vector2(ZOOM, ZOOM)
		viewport.add_child(camera)
		var strip := ColorRect.new()
		strip.color = Color(0.08, 0.07, 0.06, 0.72)
		strip.size = Vector2(WINDOW_SIZE.x, 22)
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_child(strip)
		title = UiKit.label("", 13)
		title.position = Vector2(7, 1)
		stack.add_child(title)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		visible = false
		show_danger(false)

	func show_danger(value: bool) -> void:
		danger = value
		var frame: StyleBoxFlat = UiKit.box(UiKit.INK, 4, 2, UiKit.RED if value else UiKit.LINE)
		frame.set_border_width_all(2)
		add_theme_stylebox_override("panel", frame)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			picked.emit()
			accept_event()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 8)


func bind(sim: BattleSim, view: BattleView, lanes: LaneStatus) -> void:
	_sim = sim
	_view = view
	_lanes = lanes
	UiKit.clear(self)
	_windows = []
	if sim.map.lane_names.size() < 2:
		return
	for lane in sim.map.lane_names.size():
		var w := LaneWindow.new(view.get_viewport().world_2d)
		w.picked.connect(func() -> void: lane_picked.emit(lane))
		_windows.append(w)
		add_child(w)


## screen：主画面里没被顶栏挡住的区域；covers：盖在战场上的面板；active：现在是不是在打
func refresh(delta: float, screen: Rect2, covers: Array, active: bool) -> void:
	for lane in _windows.size():
		var w: LaneWindow = _windows[lane]
		var front: int = _lanes.front[lane]
		w.hold -= delta
		if front >= 0:
			var goal: Vector2 = _view.unit_position(front)
			w.at = goal if w.at == Vector2.INF else w.at.lerp(goal, 1.0 - exp(-FOLLOW_SPEED * delta))
			w.camera.position = w.at
		var want: bool = enabled and active and front >= 0 and not _is_seen(_view.to_screen(w.at), screen, covers, w.visible)
		if want != w.visible and (w.hold <= 0.0 or not active or not enabled):
			w.visible = want
			w.hold = HOLD_SECONDS
		if w.visible:
			if w.danger != _lanes.is_danger(lane):
				w.show_danger(not w.danger)
			w.title.text = "%s　敌 %d · 我 %d · 最近 %d 步" % [_sim.map.lane_names[lane], _lanes.enemies[lane], _lanes.allies[lane], _lanes.nearest[lane]]
			w.title.add_theme_color_override("font_color", UiKit.RED if w.danger else UiKit.PAPER)
	reset_size()
	position = Vector2(minf(get_viewport_rect().size.x, right_limit) - size.x - 12.0, BattleHud.TOP + 10.0)


## 屏幕上这一点看不看得清。已经开着小窗时要再往里一点才算，免得来回跳
static func _is_seen(at: Vector2, screen: Rect2, covers: Array, opened: bool) -> bool:
	return screen.grow(-EDGE - (25.0 if opened else 0.0)).has_point(at) \
			and not covers.any(func(c: Control) -> bool: return c.visible and c.get_global_rect().has_point(at))


## 那一路正在看的地方（战场坐标）
func spot(lane: int) -> Vector2:
	return (_windows[lane] as LaneWindow).at
