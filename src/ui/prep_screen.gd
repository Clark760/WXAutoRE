class_name PrepScreen
extends Control

## 备战界面（设计文档 4.7）：左边敌情、门派联动，右边商店和招募，下面名册，中间是战场。
## 所有规则都在 RunState：这里只把鼠标操作翻译成它的方法，再按它的字段整个刷新一遍。
## 拖放：名册卡片或场上棋子按住拖到部署区；拖到界面上任何一块面板 = 下阵。
## 弟子从名册里一拖就是一队；场上的弟子单独拖，按住 Shift 拖整队。右键 = 下阵。

signal battle_requested
signal quit_requested

const TOP: float = 56.0
const SIDE: float = 292.0
const BOTTOM: float = 198.0
const DRAG_PIXELS: float = 6.0
const TOAST_SECONDS: float = 2.2

var run: RunState
var board: PrepBoard

var _atlas: GlyphAtlas
var _camera: MapCamera
var _title: Label
var _silver: Label
var _level: Label
var _xp_button: Button
var _count: Label
var _start: Button
var _left: VBoxContainer
var _shop: VBoxContainer
var _refresh: Button
var _recruits: VBoxContainer
var _roster: HFlowContainer
var _roster_title: Label
var _info: UnitInfo
var _toast: Label
var _toast_left: float = 0.0
## 挡住战场的几块面板：拖到上面算下阵
var _panels: Array[Control] = []

## 鼠标在屏幕上的位置，跟着输入事件走
var _mouse: Vector2 = Vector2.ZERO
## 场上棋子被按下、还没开始拖
var _press_unit: OwnedUnit
var _press_at: Vector2 = Vector2.ZERO
var _press_squad: bool = false


func _init(atlas: GlyphAtlas, p_board: PrepBoard, camera: MapCamera) -> void:
	_atlas = atlas
	board = p_board
	_camera = camera
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_top()
	_build_left()
	_build_right()
	_build_bottom()
	_info = UnitInfo.new(atlas)
	add_child(_info)
	_toast = UiKit.label("", 17, UiKit.GOLD)
	_toast.add_theme_color_override("font_outline_color", UiKit.INK)
	_toast.add_theme_constant_override("outline_size", 8)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.offset_top = -BOTTOM - 44.0
	add_child(_toast)


func open(p_run: RunState) -> void:
	run = p_run
	board.bind(run)
	_info.show_unit(null, [])
	_info.forget()
	_say("")
	_stop_drag()
	refresh()
	fit_camera()


func fit_camera() -> void:
	var area := Rect2(SIDE, TOP, size.x - SIDE * 2.0, size.y - TOP - BOTTOM)
	_camera.fit(board.map_size(), BattleView.HEX_SIZE, area)


# ---------- 搭界面 ----------

func _panel(left: float, top: float, right: float, bottom: float, rect: Rect2) -> PanelContainer:
	var p := PanelContainer.new()
	p.anchor_left = left
	p.anchor_top = top
	p.anchor_right = right
	p.anchor_bottom = bottom
	p.offset_left = rect.position.x
	p.offset_top = rect.position.y
	p.offset_right = rect.end.x
	p.offset_bottom = rect.end.y
	add_child(p)
	_panels.append(p)
	return p


func _scroll(parent: Control) -> VBoxContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(s)
	var v: VBoxContainer = UiKit.vbox(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(v)
	return v


func _build_top() -> void:
	var p: PanelContainer = _panel(0, 0, 1, 0, Rect2(0, 0, 0, TOP))
	p.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 0, 8))
	var row: HBoxContainer = UiKit.hbox(16)
	p.add_child(row)
	_title = UiKit.label("", 20, UiKit.GOLD)
	row.add_child(_title)
	row.add_child(UiKit.spacer())
	_silver = UiKit.label("", 18)
	row.add_child(_silver)
	_level = UiKit.label("", 15)
	row.add_child(_level)
	_xp_button = UiKit.button("", func() -> void: _do(run.xp_problem(), run.buy_xp))
	row.add_child(_xp_button)
	_count = UiKit.label("", 16)
	row.add_child(_count)
	_start = UiKit.primary("开战", _on_start)
	_start.custom_minimum_size = Vector2(110, 0)
	row.add_child(_start)
	row.add_child(UiKit.button("放弃这一局", func() -> void: quit_requested.emit(), 13))


func _build_left() -> void:
	var p: PanelContainer = _panel(0, 0, 0, 1, Rect2(0, TOP + 4, SIDE - 6, -TOP - 4 - BOTTOM - 4))
	_left = _scroll(p)


func _build_right() -> void:
	var p: PanelContainer = _panel(1, 0, 1, 1, Rect2(-SIDE + 6, TOP + 4, SIDE - 6, -TOP - 4 - BOTTOM - 4))
	var v: VBoxContainer = _scroll(p)
	var head: HBoxContainer = UiKit.hbox()
	head.add_child(UiKit.label("商店", 17, UiKit.GOLD))
	head.add_child(UiKit.spacer())
	_refresh = UiKit.button("", func() -> void: _do(run.refresh_problem(), run.refresh_shop), 13)
	head.add_child(_refresh)
	v.add_child(head)
	_shop = UiKit.vbox(6)
	v.add_child(_shop)
	v.add_child(HSeparator.new())
	v.add_child(UiKit.label("招弟子　一次来一队", 15, UiKit.GOLD))
	_recruits = UiKit.vbox(5)
	v.add_child(_recruits)


func _build_bottom() -> void:
	var p: PanelContainer = _panel(0, 1, 1, 1, Rect2(0, -BOTTOM, 0, BOTTOM))
	p.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 0, 8))
	var v: VBoxContainer = UiKit.vbox(5)
	p.add_child(v)
	_roster_title = UiKit.label("", 13, UiKit.DIM)
	v.add_child(_roster_title)
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(s)
	_roster = HFlowContainer.new()
	_roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster.add_theme_constant_override("h_separation", 6)
	_roster.add_theme_constant_override("v_separation", 6)
	s.add_child(_roster)


# ---------- 刷新 ----------

func refresh() -> void:
	var s: StageDef = run.stage()
	_title.text = "第 %d / %d 关　%s" % [run.stage_index + 1, run.chapter.stage_defs.size(), s.name]
	_silver.text = "银两 %d" % run.silver
	_silver.add_theme_color_override("font_color", UiKit.GOLD)
	_level.text = "门派 %d 级（满级）" % run.level if run.is_max_level() else "门派 %d 级　经验 %d / %d" % [
		run.level, run.xp, run.economy.levels[run.level].xp]
	_xp_button.text = "历练 +%d 经验　%d 两" % [run.economy.xp_amount, run.economy.xp_cost]
	_xp_button.disabled = run.xp_problem() != ""
	_xp_button.visible = not run.is_max_level()
	_count.text = "上阵 %d / %d" % [run.deployed_count(), run.unit_cap()]
	_count.add_theme_color_override("font_color", UiKit.GREEN if run.deployed_count() == run.unit_cap() else UiKit.PAPER)
	_start.disabled = run.start_problem() != ""
	_refresh_left()
	_refresh_right()
	_refresh_roster()
	board.queue_redraw()


func _refresh_left() -> void:
	UiKit.clear(_left)
	_left.add_child(UiKit.label("敌情　共 %d 人" % run.enemies.size(), 17, UiKit.GOLD))
	_left.add_child(UiKit.label(run.stage().description, 13, UiKit.DIM, true))
	var map: BattleMap = run.map()
	for lane in map.lane_names.size():
		var kinds: Dictionary = {}
		for p in run.enemies:
			if map.lane_of[p[1]] == lane:
				kinds[p[0]] = int(kinds.get(p[0], 0)) + 1
		var total: int = 0
		for n in kinds.values():
			total += n
		_left.add_child(UiKit.label("%s　%d 人" % [map.lane_names[lane], total], 14))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 4)
		flow.add_theme_constant_override("v_separation", 4)
		for d: UnitDef in kinds:
			var t := UnitTile.new(d, _atlas.texture_for(d), "×%d" % kinds[d], 26, 121)
			t.hovered.connect(_show_info)
			flow.add_child(t)
		_left.add_child(flow)
	_left.add_child(HSeparator.new())
	_left.add_child(UiKit.label("门派联动　看上阵的侠客数，不分路", 14, UiKit.GOLD))
	var counts: Dictionary = run.sect_counts()
	for sect: SectDef in run.data.sorted("sects"):
		var n: int = counts.get(sect, 0)
		_left.add_child(UiKit.label("%s　%d 位侠客上阵" % [sect.name, n], 14, UiKit.PAPER if n > 0 else UiKit.DIM))
		for b: SectBonusDef in sect.bonuses:
			_left.add_child(UiKit.label("%s %d 位：%s" % ["●" if n >= b.heroes else "○", b.heroes, b.description], 13,
					UiKit.GREEN if n >= b.heroes else UiKit.DIM, true))


func _refresh_right() -> void:
	UiKit.clear(_shop)
	var owned: Array = _owned_heroes()
	for k in run.shop.size():
		var d: UnitDef = run.shop[k]
		if d == null:
			var empty := PanelContainer.new()
			empty.add_theme_stylebox_override("panel", UiKit.box(Color("2c2722"), 5, 16, UiKit.LINE))
			empty.add_child(UiKit.label("已经请走", 13, UiKit.DIM))
			_shop.add_child(empty)
			continue
		var pairs: int = UnitInfo.pair_lines(d, owned).size()
		var t := UnitTile.new(d, _atlas.texture_for(d), "%s %s\n%s" % [UiKit.stars(d.star),
			d.sect_def.name if d.sect_def != null else "江湖散人", "和手上的侠客有 %d 组搭配" % pairs if pairs > 0 else "暂时没有搭配"], 44)
		t.add_extra(UiKit.label("%d 两" % run.economy.cost_of(d), 16, UiKit.GOLD))
		t.set_enabled(run.buy_problem(k) == "")
		t.hovered.connect(_show_info)
		t.clicked.connect(func() -> void: _do(run.buy_problem(k), func() -> void: run.buy(k)))
		_shop.add_child(t)
	_refresh.text = "换一批　%d 两" % run.economy.refresh_cost
	_refresh.disabled = run.refresh_problem() != ""
	UiKit.clear(_recruits)
	for d: UnitDef in run.data.disciples():
		var why: String = run.recruit_problem(d)
		var t := UnitTile.new(d, _atlas.texture_for(d), d.description if why == "" else why, 32)
		t.set_title("%s ×%d" % [d.name, run.economy.squad_size])
		t.add_extra(UiKit.label("%d 两" % d.squad_cost, 15, UiKit.GOLD))
		t.set_enabled(why == "")
		t.hovered.connect(_show_info)
		t.clicked.connect(func() -> void: _do(run.recruit_problem(d), func() -> void: run.recruit(d)))
		_recruits.add_child(t)


func _refresh_roster() -> void:
	UiKit.clear(_roster)
	_roster_title.text = "名册　拖到绿色的部署区上阵，拖回来或者右键下阵；弟子一拖就是一队，场上的弟子按住 Shift 拖整队" \
			if not run.units.is_empty() else "名册是空的：先在右边买侠客、招弟子"
	var heroes: Array = run.heroes()
	heroes.sort_custom(func(a: OwnedUnit, b: OwnedUnit) -> bool:
		return a.def.star > b.def.star if a.def.star != b.def.star else a.def.id < b.def.id)
	for u: OwnedUnit in heroes:
		_add_roster_tile([u], "%s　%s" % [UiKit.stars(u.def.star), "上阵" if u.is_deployed() else "待命"], u.is_deployed())
	for squad: Array in run.squads():
		var on: int = squad.filter(func(u: OwnedUnit) -> bool: return u.is_deployed()).size()
		var t: UnitTile = _add_roster_tile(squad, "上阵 %d / %d" % [on, squad.size()], on == squad.size())
		var id: int = squad[0].squad
		var b: Button = UiKit.button("散", func() -> void: _do("", func() -> void: run.disband(id)), 12)
		b.tooltip_text = "解散这一队，返还 %d 两" % run.economy.squad_refund
		t.add_extra(b)


func _add_roster_tile(members: Array, note: String, deployed: bool) -> UnitTile:
	var d: UnitDef = members[0].def
	var t := UnitTile.new(d, _atlas.texture_for(d), note, 30, 152)
	t.set_enabled(not deployed)
	t.hovered.connect(func(shown: UnitDef) -> void:
		_show_info(shown)
		_focus(members[0] if shown != null and members.size() == 1 else null))
	t.drag_started.connect(func() -> void: _start_drag(members))
	t.right_clicked.connect(func() -> void: _bench(members))
	_roster.add_child(t)
	return t


func _owned_heroes() -> Array:
	return run.heroes().map(func(u: OwnedUnit) -> UnitDef: return u.def)


# ---------- 操作 ----------

## problem 不为空就提示原因，否则执行并刷新
func _do(problem: String, action: Callable) -> void:
	if problem != "":
		_say(problem)
		return
	action.call()
	_info.forget()
	refresh()


func _on_start() -> void:
	if run.start_problem() != "":
		_say(run.start_problem())
		return
	battle_requested.emit()


func _bench(members: Array) -> void:
	for u: OwnedUnit in members:
		run.bench(u)
	refresh()


func _say(text: String) -> void:
	_toast.text = text
	_toast_left = TOAST_SECONDS


func _show_info(d: UnitDef) -> void:
	if board.drag_units.is_empty():
		_info.show_unit(d, _owned_heroes())


func _focus(u: OwnedUnit) -> void:
	if board.focus != u:
		board.focus = u
		board.queue_redraw()


func _process(delta: float) -> void:
	if not visible or run == null:
		return
	_toast_left -= delta
	_toast.modulate.a = clampf(_toast_left / 0.4, 0.0, 1.0)
	# 详情放在鼠标对面那一侧，不挡住正在看的东西
	var x: float = size.x - SIDE - _info.size.x - 8.0 if _mouse.x < size.x * 0.5 else SIDE + 8.0
	_info.position = Vector2(x, clampf(TOP + 8.0, 0.0, maxf(0.0, size.y - _info.size.y - 8.0)))


# ---------- 拖放 ----------

func _start_drag(members: Array) -> void:
	board.drag_units = members.duplicate()
	_info.show_unit(null, [])
	_focus(members[0] if members.size() == 1 else null)
	_update_drag()


func _stop_drag() -> void:
	board.drag_units = []
	board.drag_cells = PackedInt32Array()
	_press_unit = null
	board.queue_redraw()


func _over_panel(at: Vector2) -> bool:
	return _panels.any(func(p: Control) -> bool: return p.get_global_rect().has_point(at))


func _update_drag() -> void:
	board.drag_at = board.from_screen(_mouse)
	var cell: int = -1 if _over_panel(_mouse) else board.cell_at_screen(_mouse)
	if cell >= 0 and board.drag_units.size() == 1:
		board.drag_cells = PackedInt32Array([cell] if run.place_problem(board.drag_units[0], cell) == "" else [])
	elif cell >= 0:
		var others: int = run.deployed().filter(func(u: OwnedUnit) -> bool: return not board.drag_units.has(u)).size()
		board.drag_cells = run.squad_cells(cell, mini(board.drag_units.size(), run.unit_cap() - others), board.drag_units)
	else:
		board.drag_cells = PackedInt32Array()
	board.queue_redraw()


func _drop() -> void:
	var members: Array = board.drag_units
	if _over_panel(_mouse):
		_stop_drag()
		_bench(members)
		return
	var cell: int = board.cell_at_screen(_mouse)
	_stop_drag()
	var problem: String = run.place_problem(members[0], cell)
	if members.size() == 1:
		run.place(members[0], cell)
	elif problem == "" or run.squad_cells(cell, 1, members).size() > 0:
		var placed: int = run.place_squad(members, cell)
		problem = "" if placed == members.size() else (
			"上阵人数已满（%d 人），这一队只上了 %d 人" % [run.unit_cap(), placed] if run.deployed_count() == run.unit_cap()
			else "这块部署区放不下了，这一队只上了 %d 人" % placed)
	if problem != "":
		_say(problem)
	refresh()


## 拖动期间先于所有控件处理鼠标
func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse = event.position
	if not visible or board.drag_units.is_empty():
		return
	if event is InputEventMouseMotion:
		_update_drag()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_drop()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		_stop_drag()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or run == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_unit = run.unit_at(board.cell_at_screen(_mouse))
			_press_at = event.position
			_press_squad = event.shift_pressed
		else:
			_press_unit = null
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		var u: OwnedUnit = run.unit_at(board.cell_at_screen(_mouse))
		if u != null:
			_bench(run.squad_of(u) if event.shift_pressed else [u])
	elif event is InputEventMouseMotion:
		if _press_unit != null:
			if event.position.distance_to(_press_at) > DRAG_PIXELS:
				_start_drag(run.squad_of(_press_unit) if _press_squad else [_press_unit])
		else:
			var cell: int = board.cell_at_screen(_mouse)
			var u: OwnedUnit = run.unit_at(cell)
			_focus(u if u != null and u.def.kind == "hero" else null)
			_show_info(u.def if u != null else board.enemy_at(cell))
	_camera.handle(event)
