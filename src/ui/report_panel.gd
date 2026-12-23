class_name ReportPanel
extends PanelContainer

## 看战报的几块面板（排行、日志、施法诊断）的公共部分：靠右边放、不超过屏幕、隔一小会儿刷新一次。
## 子类只管 _refresh() 里填内容。

const REFRESH_SECONDS: float = 0.25

## 离屏幕上边多远
var margin_top: float = 14.0
## 面板右边不能超过这里（结算面板占着右边时用），INF 表示贴着屏幕右边
var right_limit: float = INF

var _sim: BattleSim
var _wait: float = 0.0


func _init() -> void:
	visible = false
	add_theme_stylebox_override("panel", UiKit.box(Color(0.10, 0.09, 0.08, 0.96), 6, 12))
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
	_refresh()
	reset_size()
	_place()


func _refresh() -> void:
	pass


## 内容最高能有多高
func _room() -> float:
	return get_viewport_rect().size.y - margin_top - 60.0


func _place() -> void:
	position = Vector2(minf(get_viewport_rect().size.x, right_limit) - size.x - 14.0, margin_top)
