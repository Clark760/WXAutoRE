class_name LogPanel
extends ReportPanel

## 战斗日志面板（设计文档 4.8）：内容来自 BattleLog，这里只负责上色、筛选和滚动。点一条就在战场上找到那个单位。

signal unit_requested(unit: int)

const WIDTH: float = 460.0
const KINDS: PackedStringArray = ["功法", "连携", "倒下", "城门"]
const COMBO_COLOR: Color = Color("ffc933")

var log: BattleLog

var _body: RichTextLabel
var _filters: Array[Button] = []
var _on: Array[bool] = [true, true, true, true]
## 已经写进面板的条数
var _written: int = 0


func _init() -> void:
	super()
	var v: VBoxContainer = UiKit.vbox(8)
	add_child(v)
	var head: HBoxContainer = UiKit.hbox(6)
	v.add_child(head)
	head.add_child(UiKit.label("战斗日志", 16, UiKit.GOLD))
	head.add_child(UiKit.spacer())
	for k in KINDS.size():
		var b: Button = UiKit.button(KINDS[k], func() -> void: _toggle(k), 13)
		_filters.append(b)
		head.add_child(b)
	_body = RichTextLabel.new()
	_body.bbcode_enabled = true
	_body.scroll_following = true
	_body.meta_underlined = false
	_body.add_theme_font_size_override("normal_font_size", 14)
	_body.meta_clicked.connect(func(meta: Variant) -> void: unit_requested.emit(int(str(meta))))
	v.add_child(_body)
	_paint_filters()


func bind_log(p_log: BattleLog, sim: BattleSim) -> void:
	log = p_log
	bind(sim)
	_rewrite()


func _toggle(k: int) -> void:
	_on[k] = not _on[k]
	_paint_filters()
	_rewrite()


func _paint_filters() -> void:
	for k in _filters.size():
		_filters[k].add_theme_color_override("font_color", UiKit.GOLD if _on[k] else Color("7d7363"))


func _rewrite() -> void:
	_body.clear()
	_written = 0
	_wait = 0.0


func _refresh() -> void:
	_body.custom_minimum_size = Vector2(WIDTH, minf(560.0, _room() - 60.0))
	if log == null:
		return
	while _written < log.entries.size():
		var e: BattleLog.Entry = log.entries[_written]
		_written += 1
		if not _on[e.kind]:
			continue
		var color: Color = UiKit.PAPER
		if e.kind == BattleLog.Kind.COMBO:
			color = COMBO_COLOR
		elif e.mood != 0:
			color = UiKit.GREEN if e.mood > 0 else Color("f0938a")
		var line: String = "[color=#%s]%5.1f[/color]  [color=#%s]%s[/color]\n" % [
			UiKit.DIM.to_html(false), e.time, color.to_html(false), e.text.replace("[", "[lb]")]
		_body.append_text("[url=%d]%s[/url]" % [e.unit, line] if e.unit >= 0 else line)
