class_name PrepScreen
extends Control

## 备战界面（设计文档 4.7）：左边敌情、门派联动，右边商店和招募，下面名册，中间是战场。
## 所有规则都在 RunState：这里只把鼠标操作翻译成它的方法，再按它的字段整个刷新一遍。
## 拖放：名册卡片或场上棋子按住拖到部署区；拖到界面上任何一块面板 = 下阵。
## 弟子从名册里一拖就是一队；场上的弟子单独拖，按住 Shift 拖整队。右键 = 下阵。
## 秘籍按住拖到侠客身上（名册卡片、场上棋子都行）就学会，拖着停在谁身上就能预览他学了以后；拖到别处或右键 = 取下。
## 选人：点一个人、在空地上拉框、双击选同一种人；按住 Shift 再点或再框是加选。选中一群人后拖其中一个，整群保持队形一起走。
## 编组：Ctrl+数字 把选中的人编成一组，Shift+数字 加进去，按数字选中整组；按组或按选中的人设迎击 / 驻守（G 切换）。

signal battle_requested
signal quit_requested

const TOP: float = 56.0
const SIDE: float = 292.0
const BOTTOM: float = 198.0
## 名册上面编组条占的高度
const GROUPS: float = 46.0
## 名册右边秘籍那一栏的宽度，放得下两列
const MANUALS: float = 252.0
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
## 选中的人；棋盘上画圈用的是同一个数组
var _selected: Array = []
## 在战场上按下了左键、还没松开：按在哪、按着谁（null = 空地）、按没按 Shift
var _press_at: Vector2 = Vector2.INF
var _press_unit: OwnedUnit
var _press_shift: bool = false
var _boxing: bool = false
## 整群一起拖时抓着的那个人，null = 拖的是一个人或者名册里的一队
var _drag_anchor: OwnedUnit
var _groups: GroupBar
var _picks: HBoxContainer
var _manuals: HFlowContainer
var _manual_title: Label
## 名册里侠客的卡片 → 是谁：拖秘籍时找鼠标底下的人
var _hero_tiles: Dictionary = {}
## 正拖着的秘籍、跟着鼠标的图标、鼠标停在谁身上
var _drag_manual: ManualDef
var _ghost: Control
var _learner: OwnedUnit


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
	_build_groups()
	_info = UnitInfo.new(atlas)
	add_child(_info)
	_toast = UiKit.label("", 17, UiKit.GOLD)
	_toast.add_theme_color_override("font_outline_color", UiKit.INK)
	_toast.add_theme_constant_override("outline_size", 8)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.offset_top = -BOTTOM - GROUPS - 40.0
	add_child(_toast)


func open(p_run: RunState) -> void:
	run = p_run
	board.bind(run)
	_info.show_unit(null, [])
	_info.forget()
	_say("")
	_select([])
	_stop_press()
	_stop_drag()
	_stop_manual_drag()
	refresh()
	fit_camera()


func fit_camera() -> void:
	var area := Rect2(SIDE, TOP, size.x - SIDE * 2.0, size.y - TOP - BOTTOM - GROUPS)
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
	var halves: HBoxContainer = UiKit.hbox(12)
	p.add_child(halves)
	var v: VBoxContainer = UiKit.vbox(5)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	halves.add_child(v)
	var head: HBoxContainer = UiKit.hbox(6)
	head.custom_minimum_size = Vector2(0, 30)
	v.add_child(head)
	_roster_title = UiKit.label("", 13, UiKit.DIM)
	head.add_child(_roster_title)
	head.add_child(UiKit.spacer())
	_picks = UiKit.hbox(6)
	head.add_child(_picks)
	_roster = _flow(v)
	# 右边一栏是手上的秘籍
	halves.add_child(VSeparator.new())
	var bag: VBoxContainer = UiKit.vbox(5)
	bag.custom_minimum_size = Vector2(MANUALS, 0)
	halves.add_child(bag)
	_manual_title = UiKit.label("", 13, UiKit.DIM)
	_manual_title.custom_minimum_size = Vector2(0, 30)
	_manual_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bag.add_child(_manual_title)
	_manuals = _flow(bag)


## 能上下滚的一片卡片，放满一行自动换行
func _flow(parent: Control) -> HFlowContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(s)
	var f := HFlowContainer.new()
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f.add_theme_constant_override("h_separation", 6)
	f.add_theme_constant_override("v_separation", 6)
	s.add_child(f)
	return f


## 编组条，浮在名册上面、战场下边
func _build_groups() -> void:
	_groups = GroupBar.new()
	_groups.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_groups.offset_left = SIDE
	_groups.offset_right = -SIDE
	_groups.offset_top = -BOTTOM - GROUPS + 4.0
	_groups.offset_bottom = -BOTTOM - 6.0
	add_child(_groups)
	_groups.picked.connect(_pick_group)
	_groups.drag_started.connect(func(n: int) -> void: _start_drag(run.group(n), Formation.center_unit(run, run.group(n))))
	_groups.guard_toggled.connect(func(n: int) -> void: _toggle_guard(run.group(n)))
	_groups.bench_requested.connect(func(n: int) -> void: _bench(run.group(n)))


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
	# 解散的队伍不能还留在选中里
	_selected = _selected.filter(func(u: OwnedUnit) -> bool: return run.units.has(u))
	board.selected = _selected
	_refresh_left()
	_refresh_right()
	_refresh_roster()
	_refresh_manuals()
	_refresh_groups()
	board.queue_redraw()


func _refresh_groups() -> void:
	_groups.clear()
	var numbers: Array = run.group_numbers()
	for n in numbers:
		var members: Array = run.group(n)
		var on: int = members.filter(func(u: OwnedUnit) -> bool: return u.is_deployed()).size()
		_groups.add_group(n, "%d/%d 人" % [on, members.size()], RunState.guard_of(members),
				members.all(func(u: OwnedUnit) -> bool: return _selected.has(u)), true)
	if numbers.is_empty() and run.deployed_count() > 0:
		var tip: Label = UiKit.label("在空地上拖出一个框选中一群人，拖其中一个就一起走；Ctrl+1～9 编组，按 1～9 选中整组", 14, UiKit.DIM)
		_groups.add_child(tip)
	UiKit.clear(_picks)
	if _selected.is_empty():
		return
	_picks.add_child(UiKit.label("选中 %d 人" % _selected.size(), 14, PrepBoard.SELECT_COLOR))
	var mode: int = RunState.guard_of(_selected)
	for k in 2:
		var b: Button = UiKit.button(GroupBar.MODE_NAMES[k], func() -> void: _set_guard(_selected, k == RunState.Guard.GUARD), 13)
		b.add_theme_color_override("font_color", GroupBar.MODE_COLORS[k] if mode == k else UiKit.DIM)
		_picks.add_child(b)
	_picks.add_child(UiKit.button("编组", func() -> void: _make_group(run.free_group(), false), 13))
	if _selected.any(func(u: OwnedUnit) -> bool: return u.group > 0):
		_picks.add_child(UiKit.button("移出编组", func() -> void: _make_group(0, false), 13))
	if _selected.any(func(u: OwnedUnit) -> bool: return u.is_deployed()):
		_picks.add_child(UiKit.button("下阵", func() -> void: _bench(_selected), 13))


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
			_shop.add_child(_sold("已经请走"))
			continue
		var pairs: int = UnitInfo.pair_lines(d, owned).size()
		var t := UnitTile.new(d, _atlas.texture_for(d), "%s %s\n%s" % [UiKit.stars(d.star),
			d.sect_def.name if d.sect_def != null else "江湖散人", "和手上的侠客有 %d 组搭配" % pairs if pairs > 0 else "暂时没有搭配"], 44)
		t.add_extra(UiKit.label("%d 两" % run.economy.cost_of(d), 16, UiKit.GOLD))
		t.set_enabled(run.buy_problem(k) == "")
		t.hovered.connect(_show_info)
		t.clicked.connect(func() -> void: _do(run.buy_problem(k), func() -> void: run.buy(k)))
		_shop.add_child(t)
	for k in run.manual_shop.size():
		var m: ManualDef = run.manual_shop[k]
		if m == null:
			_shop.add_child(_sold("已经买走"))
			continue
		var t := ManualTile.new(m, "秘籍 · %s\n%s" % [m.kind_name(), ManualTile.advice(m, run.heroes())], 44)
		t.add_extra(UiKit.label("%d 两" % m.cost, 16, UiKit.GOLD))
		t.set_enabled(run.manual_problem(k) == "")
		t.hovered.connect(_show_manual)
		t.clicked.connect(func() -> void: _do(run.manual_problem(k), func() -> void: run.buy_manual(k)))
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


## 商店里买空的位置
func _sold(text: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.box(Color("2c2722"), 5, 16, UiKit.LINE))
	p.add_child(UiKit.label(text, 13, UiKit.DIM))
	return p


func _refresh_manuals() -> void:
	UiKit.clear(_manuals)
	_manual_title.text = "秘籍　拖到侠客身上就学会" if not run.manuals.is_empty() else "秘籍　还没有"
	if run.manuals.is_empty():
		var tip: Label = UiKit.label("右边商店每次刷一本，第 2、4 关打完三选一。每位侠客能学一本，备战时随便换。", 13, UiKit.DIM, true)
		tip.custom_minimum_size = Vector2(MANUALS - 12.0, 0)
		_manuals.add_child(tip)
	for m: ManualDef in run.manuals:
		var u: OwnedUnit = run.learner_of(m)
		var t := ManualTile.new(m, "→ %s" % u.def.name if u != null else "还没人学", 28, 118)
		t.set_enabled(u == null)
		t.hovered.connect(_show_manual)
		t.hovered.connect(func(shown: ManualDef) -> void: _focus(u if shown != null else null))
		t.clicked.connect(func() -> void:
			if u != null:
				_pick([u], false)
			else:
				_say("按住「%s」拖到侠客身上就学会" % m.name))
		t.drag_started.connect(_start_manual_drag.bind(m))
		t.right_clicked.connect(_unlearn.bind(m))
		_manuals.add_child(t)


func _refresh_roster() -> void:
	UiKit.clear(_roster)
	_hero_tiles.clear()
	_roster_title.text = "名册　拖到绿色的部署区上阵，拖回来或者右键下阵；弟子一拖就是一队，场上的弟子按住 Shift 拖整队" \
			if not run.units.is_empty() else "名册是空的：先在右边买侠客、招弟子"
	var heroes: Array = run.heroes()
	heroes.sort_custom(func(a: OwnedUnit, b: OwnedUnit) -> bool:
		return a.def.star > b.def.star if a.def.star != b.def.star else a.def.id < b.def.id)
	for u: OwnedUnit in heroes:
		_hero_tiles[_add_roster_tile([u], "%s　%s" % [UiKit.stars(u.def.star), "上阵" if u.is_deployed() else "待命"],
				u.is_deployed())] = u
	for squad: Array in run.squads():
		var on: int = squad.filter(func(u: OwnedUnit) -> bool: return u.is_deployed()).size()
		var t: UnitTile = _add_roster_tile(squad, "上阵 %d/%d" % [on, squad.size()], on == squad.size())
		var id: int = squad[0].squad
		var b: Button = UiKit.button("散", func() -> void: _do("", func() -> void: run.disband(id)), 12)
		b.tooltip_text = "解散这一队，返还 %d 两" % run.economy.squad_refund
		t.add_extra(b)


func _add_roster_tile(members: Array, note: String, deployed: bool) -> UnitTile:
	var d: UnitDef = members[0].learned
	var group: int = members[0].group
	if group > 0 and members.all(func(u: OwnedUnit) -> bool: return u.group == group):
		note += " · %d 组" % group
	var t := UnitTile.new(d, _atlas.texture_for(d), note, 30, 152)
	t.set_enabled(not deployed)
	t.set_selected(members.all(func(u: OwnedUnit) -> bool: return _selected.has(u)))
	t.hovered.connect(func(shown: UnitDef) -> void:
		_show_info(shown)
		_focus(members[0] if shown != null and members.size() == 1 else null))
	t.clicked.connect(func() -> void: _pick(members, t.shift_held))
	# 选中了好几张卡片时，拖其中一张就是全部一起上
	t.drag_started.connect(func() -> void:
		if _selected.has(members[0]) and _selected.size() > members.size():
			_start_drag(_selected, Formation.center_unit(run, _selected))
		else:
			_start_drag(members))
	t.right_clicked.connect(func() -> void: _bench(members))
	_roster.add_child(t)
	return t


func _owned_heroes() -> Array:
	return run.heroes().map(func(u: OwnedUnit) -> UnitDef: return u.learned)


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


# ---------- 选人、编组、行为模式 ----------

func _select(members: Array) -> void:
	_selected = members.duplicate()
	board.selected = _selected


## 点了一个人或一张卡片。按着 Shift 是加选；已经全在里面就去掉
func _pick(members: Array, add: bool) -> void:
	if not add:
		_select(members)
	elif members.all(func(u: OwnedUnit) -> bool: return _selected.has(u)):
		_select(_selected.filter(func(u: OwnedUnit) -> bool: return not members.has(u)))
	else:
		_select(_selected + members.filter(func(u: OwnedUnit) -> bool: return not _selected.has(u)))
	refresh()


func _pick_group(n: int) -> void:
	if run.group(n).is_empty():
		_say("%d 组还没有人：先选中人，再按 Ctrl+%d" % [n, n])
		return
	_pick(run.group(n), false)


func _make_group(n: int, add: bool) -> void:
	if _selected.is_empty():
		_say("先选中人，再编组")
		return
	run.set_group(_selected, n, add)
	refresh()


func _set_guard(members: Array, on: bool) -> void:
	run.set_guard(members, on)
	refresh()


func _toggle_guard(members: Array) -> void:
	if not members.is_empty():
		_set_guard(members, RunState.guard_of(members) != RunState.Guard.GUARD)


func _handle_key(event: InputEventKey) -> void:
	# 按住 Shift 时 keycode 会变成符号，所以看物理键位
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if key >= KEY_1 and key <= KEY_9:
		var n: int = key - KEY_0
		if event.ctrl_pressed or event.shift_pressed:
			_make_group(n, event.shift_pressed)
		else:
			_pick_group(n)
	elif key == KEY_G:
		_toggle_guard(_selected)
	elif key == KEY_A and event.ctrl_pressed:
		_pick(run.deployed(), false)
	elif key == KEY_ESCAPE:
		_pick([], false)


func _say(text: String) -> void:
	_toast.text = text
	_toast_left = TOAST_SECONDS


func _show_info(d: UnitDef) -> void:
	if board.drag_units.is_empty() and _drag_manual == null:
		_info.show_unit(d, _owned_heroes())


func _show_manual(m: ManualDef) -> void:
	if board.drag_units.is_empty() and _drag_manual == null:
		_info.show_manual(m, run.heroes())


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

## anchor 不是 null 时，这群人保持队形，跟着 anchor 走
func _start_drag(members: Array, anchor: OwnedUnit = null) -> void:
	board.drag_units = members.duplicate()
	_drag_anchor = anchor
	_info.show_unit(null, [])
	_focus(members[0] if members.size() == 1 else null)
	_update_drag()


func _stop_drag() -> void:
	board.drag_units = []
	board.drag_cells = PackedInt32Array()
	_drag_anchor = null
	board.queue_redraw()


func _stop_press() -> void:
	_press_at = Vector2.INF
	_press_unit = null
	_boxing = false
	board.box = Rect2()
	board.queue_redraw()


# ---------- 拖秘籍 ----------

func _start_manual_drag(m: ManualDef) -> void:
	_drag_manual = m
	_learner = null
	_info.show_unit(null, [])
	_ghost = ManualTile.seal(m, 38.0)
	add_child(_ghost)
	# 学不了的卡片灰掉，场上能学的描金圈
	board.learners = run.heroes().filter(func(u: OwnedUnit) -> bool: return m.learn_problem(u.def) == "")
	for t: UnitTile in _hero_tiles:
		t.modulate.a = 1.0 if board.learners.has(_hero_tiles[t]) else 0.3
	board.queue_redraw()
	_update_manual_drag()


func _stop_manual_drag() -> void:
	_drag_manual = null
	_learner = null
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null
	for t: UnitTile in _hero_tiles:
		t.restore()
	board.learners = []
	board.trial_unit = null
	board.trial_defs = {}
	_info.show_unit(null, [])
	_focus(null)
	board.queue_redraw()


## 鼠标底下的侠客：名册里的卡片，或者场上的棋子
func _hero_at_mouse() -> OwnedUnit:
	if _over_panel(_mouse):
		if (_roster.get_parent() as Control).get_global_rect().has_point(_mouse):
			for t: UnitTile in _hero_tiles:
				if t.get_global_rect().has_point(_mouse):
					return _hero_tiles[t]
		return null
	var u: OwnedUnit = run.unit_at(board.cell_at_screen(_mouse))
	return u if u != null and u.def.kind == "hero" else null


func _update_manual_drag() -> void:
	_ghost.position = _mouse - _ghost.size * 0.5
	var u: OwnedUnit = _hero_at_mouse()
	if u == _learner:
		return
	_learner = u
	var why: String = run.learn_problem(u, _drag_manual) if u != null else ""
	var can: bool = u != null and why == ""
	board.trial_unit = u if can else null
	board.trial_defs = SkillPairs.trial(u, _drag_manual, run.heroes()) if can else {}
	if can:
		# 详情和连线都按他学了以后显示，松手之前就看得到差别
		_info.show_unit(board.trial_defs[u], board.trial_defs.values())
	else:
		_info.show_unit(null, [])
		_say(why)
	_focus(u)
	board.queue_redraw()


func _drop_manual() -> void:
	var m: ManualDef = _drag_manual
	var u: OwnedUnit = _hero_at_mouse()
	_stop_manual_drag()
	if u == null:
		_unlearn(m)
	else:
		_do(run.learn_problem(u, m), func() -> void: run.learn(u, m))


func _unlearn(m: ManualDef) -> void:
	run.unlearn(m)
	_info.forget()
	refresh()


func _over_panel(at: Vector2) -> bool:
	return _panels.any(func(p: Control) -> bool: return p.get_global_rect().has_point(at))


func _update_drag() -> void:
	board.drag_at = board.from_screen(_mouse)
	var cell: int = -1 if _over_panel(_mouse) else board.cell_at_screen(_mouse)
	if _drag_anchor != null:
		board.drag_cells = Formation.plan(run, board.drag_units, _drag_anchor, cell)
	elif cell >= 0 and board.drag_units.size() == 1:
		board.drag_cells = PackedInt32Array([cell] if run.place_problem(board.drag_units[0], cell) == "" else [])
	elif cell >= 0:
		var others: int = run.deployed().filter(func(u: OwnedUnit) -> bool: return not board.drag_units.has(u)).size()
		board.drag_cells = run.squad_cells(cell, mini(board.drag_units.size(), run.unit_cap() - others), board.drag_units)
	else:
		board.drag_cells = PackedInt32Array()
	board.queue_redraw()


func _drop() -> void:
	var members: Array = board.drag_units
	var anchor: OwnedUnit = _drag_anchor
	_stop_drag()
	if _over_panel(_mouse):
		_bench(members)
		return
	var cell: int = board.cell_at_screen(_mouse)
	var problem: String = run.place_problem(members[0], cell)
	if members.size() == 1:
		run.place(members[0], cell)
	elif cell < 0 or run.map().cell_type[cell] != BattleMap.CellType.DEPLOY:
		problem = "只能放在部署区"
	elif anchor != null:
		problem = _partial(run.place_formation(members, anchor, cell), members.size())
	else:
		problem = _partial(run.place_squad(members, cell), members.size())
	if problem != "":
		_say(problem)
	refresh()


## 一群人没能全放下时怎么说
func _partial(placed: int, wanted: int) -> String:
	if placed == wanted:
		return ""
	if run.deployed_count() >= run.unit_cap():
		return "上阵人数已满（%d 人），这 %d 人只上了 %d 人" % [run.unit_cap(), wanted, placed]
	return "这块部署区放不下 %d 人，没有动" % wanted if placed == 0 else "这块部署区放不下了，这 %d 人只上了 %d 人" % [wanted, placed]


## 拖着人、拉着框的时候，先于所有控件处理鼠标
func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse = event.position
	if not visible or run == null:
		return
	if _drag_manual != null:
		if event is InputEventMouseMotion:
			_update_manual_drag()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_drop_manual()
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_stop_manual_drag()
			refresh()
			get_viewport().set_input_as_handled()
	elif not board.drag_units.is_empty():
		if event is InputEventMouseMotion:
			_update_drag()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_drop()
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_stop_drag()
			get_viewport().set_input_as_handled()
	elif _press_at != Vector2.INF:
		_handle_press(event)


## 左键按在战场上以后：挪远了就是拖人或者拉框，原地松开就是点了一下
func _handle_press(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _boxing:
			_update_box()
		elif event.position.distance_to(_press_at) > PressTile.DRAG_PIXELS:
			if _press_unit == null:
				_boxing = true
				_update_box()
			else:
				var u: OwnedUnit = _press_unit
				var shift: bool = _press_shift
				_stop_press()
				if shift:
					_start_drag(run.squad_of(u), u)
				elif _selected.has(u) and _selected.size() > 1:
					_start_drag(_selected, u)
				else:
					_start_drag([u])
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		var picked: Array = [_press_unit] if _press_unit != null else []
		if _boxing:
			picked = run.deployed().filter(func(u: OwnedUnit) -> bool: return board.box.has_point(board.cell_center(u.cell)))
		var shift: bool = _press_shift
		var boxed: bool = _boxing
		_stop_press()
		if boxed and shift:
			_select(_selected + picked.filter(func(u: OwnedUnit) -> bool: return not _selected.has(u)))
			refresh()
		else:
			_pick(picked, shift)
	else:
		return
	get_viewport().set_input_as_handled()


func _update_box() -> void:
	var a: Vector2 = board.from_screen(_press_at)
	board.box = Rect2(a, board.from_screen(_mouse) - a).abs()
	board.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or run == null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		_handle_key(event)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var u: OwnedUnit = run.unit_at(board.cell_at_screen(_mouse))
		if u != null and event.double_click:
			_pick(run.deployed().filter(func(v: OwnedUnit) -> bool: return v.def == u.def), event.shift_pressed)
		else:
			_press_at = event.position
			_press_unit = u
			_press_shift = event.shift_pressed
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		var u: OwnedUnit = run.unit_at(board.cell_at_screen(_mouse))
		if u == null:
			_pick([], false)
		elif event.shift_pressed:
			_bench(run.squad_of(u))
		else:
			_bench(_selected if _selected.has(u) else [u])
	elif event is InputEventMouseMotion:
		var cell: int = board.cell_at_screen(_mouse)
		var u: OwnedUnit = run.unit_at(cell)
		_focus(u if u != null and (u.def.kind == "hero" or u.guard) else null)
		_show_info(u.learned if u != null else board.enemy_at(cell))
	_camera.handle(event)
