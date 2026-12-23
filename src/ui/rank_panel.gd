class_name RankPanel
extends ReportPanel

## 伤害、治疗、承伤排行（设计文档 4.8）。一种单位一行：棋子、名字、横条、数值、占比；侠客下面写明靠什么打出来的。

const WIDTH: float = 430.0
const TABS: PackedStringArray = ["伤害", "治疗", "承伤"]
const BAR_COLORS: Array[Color] = [Color("a8522d"), Color("3d8a5f"), Color("55708f")]

var _atlas: GlyphAtlas
var _by: int = BattleRank.By.DAMAGE
var _team: int = BattleState.TEAM_ALLY
var _tabs: Array[Button] = []
var _team_button: Button
var _scroll: ScrollContainer
var _list: Control
var _rows: Array = []


func _init(atlas: GlyphAtlas) -> void:
	super()
	_atlas = atlas
	var v: VBoxContainer = UiKit.vbox(8)
	add_child(v)
	var head: HBoxContainer = UiKit.hbox(6)
	v.add_child(head)
	for k in TABS.size():
		var b: Button = UiKit.button(TABS[k], func() -> void: _by = k; _wait = 0.0, 14)
		_tabs.append(b)
		head.add_child(b)
	head.add_child(UiKit.spacer())
	_team_button = UiKit.button("", func() -> void: _team = 1 - _team; _wait = 0.0, 14)
	head.add_child(_team_button)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(_scroll)
	_list = Control.new()
	_list.mouse_filter = Control.MOUSE_FILTER_PASS
	_list.draw.connect(_draw_rows)
	_scroll.add_child(_list)


func _refresh() -> void:
	for k in _tabs.size():
		_tabs[k].add_theme_color_override("font_color", UiKit.GOLD if k == _by else UiKit.DIM)
	_team_button.text = "看我方" if _team == BattleState.TEAM_ENEMY else "看敌方"
	_rows = BattleRank.rows(_sim, _team, _by)
	var height: float = 26.0
	for r: BattleRank.Row in _rows:
		height += _row_height(r)
	_list.custom_minimum_size = Vector2(WIDTH, height)
	_scroll.custom_minimum_size = Vector2(WIDTH, minf(height, _room() - 60.0))
	_list.queue_redraw()


## 会放功法的单位多一行写来源
static func _row_height(r: BattleRank.Row) -> float:
	return 47.0 if _has_note(r) else 33.0


static func _has_note(r: BattleRank.Row) -> bool:
	return r.parts.size() > 1 or (r.parts.size() == 1 and r.parts[0][0] != "普攻")


func _draw_rows() -> void:
	var font: Font = get_theme_default_font()
	var total: float = 0.0
	for r: BattleRank.Row in _rows:
		total += r.value
	_list.draw_string(font, Vector2(0, 15), "%s　合计 %d" % ["敌方" if _team == BattleState.TEAM_ENEMY else "我方", roundi(total)],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiKit.DIM)
	if _rows.is_empty():
		return
	var y: float = 24.0
	for r: BattleRank.Row in _rows:
		var bar := Rect2(32, y, WIDTH - 36, 27)
		_list.draw_rect(bar, Color(1, 1, 1, 0.05))
		_list.draw_rect(Rect2(bar.position, Vector2(bar.size.x * r.value / _rows[0].value, bar.size.y)), Color(BAR_COLORS[_by], 0.75))
		_list.draw_texture_rect(_atlas.texture_for(r.def), Rect2(0, y, 27, 27), false, Color.WHITE if r.alive > 0 else Color(1, 1, 1, 0.4))
		var title: String = r.def.name
		if r.count > 1:
			title += " ×%d" % r.count
		if r.alive == 0:
			title += "（倒下）" if r.count == 1 else "（全倒下）"
		_list.draw_string(font, Vector2(39, y + 19), title, HORIZONTAL_ALIGNMENT_LEFT, 210, 14,
				UiKit.star_color(r.def.star) if r.def.star > 0 else UiKit.PAPER)
		var note: String = "%d　%d%%" % [roundi(r.value), roundi(r.share * 100.0)]
		if _by == BattleRank.By.DAMAGE and r.kills > 0:
			note = "打倒 %d　%s" % [r.kills, note]
		_list.draw_string(font, Vector2(bar.end.x - 206, y + 19), note, HORIZONTAL_ALIGNMENT_RIGHT, 200, 14, UiKit.PAPER)
		if _has_note(r):
			var parts := PackedStringArray()
			for p in r.parts:
				parts.append("%s %d%%" % [p[0], roundi(p[1] / r.value * 100.0)])
			_list.draw_string(font, Vector2(39, y + 41), " · ".join(parts), HORIZONTAL_ALIGNMENT_LEFT, WIDTH - 44, 12, UiKit.DIM)
		y += _row_height(r)
