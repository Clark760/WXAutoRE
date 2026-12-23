class_name ResultPanel
extends PanelContainer

## 打完一关以后的面板：过关结算（收入、三选一）、城门失守（破门的是谁、怎么漏的）、通关总结。
## 固定在屏幕右侧，左边留给战场和失败回放。

signal continue_requested
signal replay_requested
signal report_requested(kind: String)
signal menu_requested

const WIDTH: float = 430.0
const MARGIN: float = 24.0

var _atlas: GlyphAtlas
var _body: VBoxContainer
var _info: UnitInfo
var _run: RunState
var _passed: Label
var _replay: Button


func _init(atlas: GlyphAtlas) -> void:
	_atlas = atlas
	custom_minimum_size = Vector2(WIDTH, 0)
	add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 8, 20, UiKit.LINE))
	_body = UiKit.vbox(9)
	add_child(_body)


## 详情浮层由外面放进场景，奖励卡片悬停时显示
func set_info(info: UnitInfo) -> void:
	_info = info


func show_settle(run: RunState) -> void:
	_run = run
	_open()
	var h: Dictionary = run.history[-1]
	_body.add_child(UiKit.label("守住了", 30, UiKit.GOLD))
	_body.add_child(UiKit.label("第 %d 关　%s" % [run.stage_index + 1, run.stage().name], 16, UiKit.DIM))
	_body.add_child(UiKit.label(_battle_line(h), 15, UiKit.PAPER, true))
	_add_reports()
	_body.add_child(UiKit.label("过关收入 %d 两%s　现有 %d 两" % [h.income,
		" + 利息 %d 两" % h.interest if h.interest > 0 else "", run.silver], 16, UiKit.GOLD, true))
	if h.xp > 0:
		_body.add_child(UiKit.label("门派经验 +%d　现在 %d 级，可以带 %d 人" % [h.xp, run.level, run.unit_cap()], 15, UiKit.PAPER, true))
	if not run.manual_reward.is_empty():
		_body.add_child(HSeparator.new())
		_body.add_child(UiKit.label("从战场上捡到几本秘籍，留一本（不要钱）", 16, UiKit.GOLD))
		for k in run.manual_reward.size():
			var m: ManualDef = run.manual_reward[k]
			var t := ManualTile.new(m, "%s\n%s" % [m.kind_name(), ManualTile.advice(m, run.heroes())], 46)
			t.hovered.connect(func(shown: ManualDef) -> void: _info.show_manual(shown, run.heroes()))
			t.clicked.connect(func() -> void: _choose(run.choose_manual.bind(k)))
			_body.add_child(t)
	if not run.reward.is_empty():
		_body.add_child(HSeparator.new())
		_body.add_child(UiKit.label("有侠客慕名来投，选一位（不要钱）", 16, UiKit.GOLD))
		var owned: Array = run.heroes().map(func(u: OwnedUnit) -> UnitDef: return u.learned)
		for k in run.reward.size():
			var d: UnitDef = run.reward[k]
			var pairs: int = UnitInfo.pair_lines(d, owned).size()
			var t := UnitTile.new(d, _atlas.texture_for(d), "%s %s\n%s" % [UiKit.stars(d.star),
				d.sect_def.name if d.sect_def != null else "江湖散人", "和手上的侠客有 %d 组搭配" % pairs if pairs > 0 else "暂时没有搭配"], 46)
			t.hovered.connect(func(shown: UnitDef) -> void: _info.show_unit(shown, owned))
			t.clicked.connect(func() -> void: _choose(run.choose_reward.bind(k)))
			_body.add_child(t)
	if not run.has_reward():
		_body.add_child(UiKit.primary("去第 %d 关" % (run.stage_index + 2), func() -> void: continue_requested.emit()))


## 挑完一样；这一关送两样的话，接着挑下一样，都挑完才走
func _choose(pick: Callable) -> void:
	pick.call()
	_info.show_unit(null, [])
	if _run.has_reward():
		show_settle(_run)
	else:
		continue_requested.emit()


func show_loss(run: RunState, lanes: LaneStatus) -> void:
	_open()
	var h: Dictionary = run.history[-1]
	_body.add_child(UiKit.label("城门失守", 30, UiKit.RED))
	_body.add_child(UiKit.label("第 %d 关　%s" % [run.stage_index + 1, run.stage().name], 16, UiKit.DIM))
	if h.breacher != null:
		var row: HBoxContainer = UiKit.hbox(10)
		row.add_child(UiKit.icon(_atlas.texture_for(h.breacher), 44))
		row.add_child(UiKit.label("%s从%s踏上了城门" % [h.breacher.name, h.lane], 18, UiKit.PAPER, true))
		_body.add_child(row)
	_body.add_child(UiKit.label(_battle_line(h), 15, UiKit.PAPER, true))
	var parts := PackedStringArray()
	for lane in lanes.enemies.size():
		parts.append("%s：我方 %d 人，敌人 %d 人" % [run.map().lane_names[lane], lanes.allies[lane], lanes.enemies[lane]])
	_body.add_child(UiKit.label("失守那一刻\n" + "\n".join(parts), 14, UiKit.DIM, true))
	_body.add_child(HSeparator.new())
	_passed = UiKit.label("正在整理最后 5 秒……", 15, UiKit.GOLD, true)
	_body.add_child(_passed)
	_replay = UiKit.button("再看一遍", func() -> void: replay_requested.emit())
	_replay.disabled = true
	_add_reports([_replay])
	_body.add_child(UiKit.primary("回主界面", func() -> void: menu_requested.emit()))


func replay_playing() -> void:
	_passed.text = "正在回放最后 5 秒（半速），红线是它一路走过来的脚印"
	_replay.disabled = true


func replay_done(replay: BreachReplay) -> void:
	var n: int = replay.passed_count()
	_passed.text = "它一路从 %d 个我方单位身边经过（%d 格以内），没有被拦下来" % [n, BreachReplay.PASS_RADIUS] if n > 0 \
			else "它一路上没有遇到任何我方单位：这条路没人守"
	_replay.disabled = false


func show_victory(run: RunState) -> void:
	_open()
	_body.add_child(UiKit.label("通关", 34, UiKit.GOLD))
	_body.add_child(UiKit.label(run.chapter.name, 17, UiKit.DIM))
	var total: float = 0.0
	for k in run.history.size():
		var h: Dictionary = run.history[k]
		total += h.seconds
		_body.add_child(UiKit.label("第 %d 关　%s　%.0f 秒　上阵 %d 剩 %d　连携 %d 次" % [
			k + 1, h.stage.name, h.seconds, h.allies, h.allies_left, h.combos], 14, UiKit.PAPER, true))
	_add_reports()
	_body.add_child(UiKit.label("战斗一共 %.0f 秒，请到 %d 位侠客，得了 %d 本秘籍" % [
			total, run.heroes().size(), run.manuals.size()], 15, UiKit.GOLD, true))
	var flow := HFlowContainer.new()
	for u: OwnedUnit in run.heroes():
		var i: TextureRect = UiKit.icon(_atlas.texture_for(u.def), 38)
		i.tooltip_text = u.def.name
		flow.add_child(i)
	_body.add_child(flow)
	_body.add_child(UiKit.primary("回主界面", func() -> void: menu_requested.emit()))


## 一排看战报的按钮：排行、日志、施法诊断
func _add_reports(before: Array = []) -> void:
	var row: HBoxContainer = UiKit.hbox()
	for b: Button in before:
		row.add_child(b)
	for kind in ["排行", "日志", "施法诊断"]:
		row.add_child(UiKit.button(kind, func() -> void: report_requested.emit(kind), 14))
	_body.add_child(row)


func _open() -> void:
	UiKit.clear(_body)


## 靠右、上下居中，高度贴着内容（会换行的文字要等排版完才知道多高，所以每帧收一次）
func _process(_delta: float) -> void:
	if not visible:
		return
	size = Vector2(WIDTH, 0.0)
	var screen: Vector2 = get_viewport_rect().size
	position = Vector2(screen.x - size.x - MARGIN, maxf(BattleHud.TOP + 8.0, (screen.y - size.y) * 0.5))


static func _battle_line(h: Dictionary) -> String:
	return "打了 %.0f 秒，上阵 %d 人剩 %d 人，敌人 %d 个剩 %d 个；放了 %d 次功法，接上 %d 次连携" % [
		h.seconds, h.allies, h.allies_left, h.enemies, h.enemies_left, h.casts, h.combos]
