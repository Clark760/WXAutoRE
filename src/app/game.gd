class_name Game
extends Node2D

## 正式游戏：主界面 → [备战 → 战斗 → 结算] × 若干关 → 通关 / 失败回放 → 主界面（设计文档 4.1）。
## 这里只负责切换画面和推进时间；规则在 RunState，画面在 view/，界面在 ui/。

enum Screen { MENU, PREP, BATTLE, RESULT, REPLAY_LOADING, REPLAY }

## 打完以后停一下再出结算
const END_DELAY: float = 0.9
const REPLAY_SPEED: float = 0.5
## 回放快进时，每个画面帧最多花多少毫秒
const WARM_UP_MS: float = 9.0

var data: GameData
var run: RunState
var screen: int = Screen.MENU

var atlas: GlyphAtlas
var camera: MapCamera
var board: PrepBoard
var view: BattleView
var warning: GateWarning
var menu: MainMenu
var prep: PrepScreen
var hud: BattleHud
var result: ResultPanel

var clock: BattleClock = BattleClock.new()
var sim: BattleSim
var replay: BreachReplay

var _ui: Control
var _info: UnitInfo
var _end_wait: float = 0.0
## 分出胜负以后又过了多久：战斗时间停了，飘字和伤害数字还要接着淡出
var _since_end: float = 0.0
## 战斗时左键按在哪、拖过没有：拖是平移镜头，原地松开是点单位
var _press_at: Vector2 = Vector2.INF
var _panned: bool = false


func _ready() -> void:
	RenderingServer.set_default_clear_color(UiKit.INK)
	data = ModLoader.load_game_data()
	for line in data.problem_lines():
		print(line)
	camera = MapCamera.new()
	add_child(camera)
	camera.make_current()
	atlas = GlyphAtlas.new()
	add_child(atlas)
	board = PrepBoard.new()
	board.atlas = atlas
	add_child(board)
	view = BattleView.new()
	view.atlas = atlas
	add_child(view)
	warning = GateWarning.new()
	add_child(warning)

	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.theme = UiKit.theme()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui)
	# 棋子图案先画好，界面上的图标就不会先闪一下占位圆片
	if not data.fatal and DisplayServer.get_name() != "headless":
		atlas.build(data.table("units").values())
		await atlas.textures_ready
	prep = PrepScreen.new(atlas, board, camera)
	prep.battle_requested.connect(_start_battle)
	prep.quit_requested.connect(show_menu)
	hud = BattleHud.new(atlas)
	hud.locate_requested.connect(_locate)
	hud.lane_requested.connect(func(lane: int) -> void: camera.center_on(hud.windows.spot(lane), _battle_area()))
	result = ResultPanel.new(atlas)
	result.continue_requested.connect(_next_stage)
	result.menu_requested.connect(show_menu)
	result.replay_requested.connect(_start_replay)
	result.report_requested.connect(func(kind: String) -> void:
		hud.toggle_report({"排行": hud.rank, "日志": hud.log_panel, "施法诊断": hud.diagnosis}[kind]))
	_info = UnitInfo.new(atlas)
	result.set_info(_info)
	for c in [prep, hud, result, _info]:
		_ui.add_child(c)
	show_menu()


func _show(s: int) -> void:
	screen = s
	board.visible = s == Screen.PREP
	prep.visible = s == Screen.PREP
	view.visible = not board.visible and s != Screen.MENU
	warning.visible = view.visible
	hud.visible = view.visible
	result.visible = s == Screen.RESULT or s == Screen.REPLAY_LOADING or s == Screen.REPLAY
	camera.enabled_input = s != Screen.MENU
	if menu != null:
		menu.visible = s == Screen.MENU


func show_menu() -> void:
	run = null
	sim = null
	replay = null
	if menu != null:
		menu.queue_free()
	menu = MainMenu.new(data)
	menu.start_requested.connect(start_run)
	_ui.add_child(menu)
	_info.show_unit(null, [])
	_show(Screen.MENU)


func start_run(chapter: ChapterDef, seed_value: int) -> void:
	run = RunState.new(data, chapter, seed_value)
	_show(Screen.PREP)
	prep.open(run)


func _next_stage() -> void:
	if run.next_stage():
		_show(Screen.PREP)
		prep.open(run)


# ---------- 战斗 ----------

func _start_battle() -> void:
	sim = run.start_battle()
	if sim == null:
		return
	_bind_battle("第 %d 关　%s" % [run.stage_index + 1, run.stage().name], true)
	_end_wait = END_DELAY
	_show(Screen.BATTLE)


func _bind_battle(title: String, real: bool) -> void:
	sim.start()
	clock.reset()
	clock.scale = 1.0
	clock.after_tick = Callable()
	view.bind(sim)
	hud.bind(sim, clock, view, title, run, real)
	_press_at = Vector2.INF
	warning.setup(sim.map, MapLayer.cell_pixels(sim.map, BattleView.HEX_SIZE), BattleView.HEX_SIZE, hud.lanes)
	_show_whole_map()


func _show_whole_map() -> void:
	camera.fit(view.map_size(), BattleView.HEX_SIZE, _battle_area())


## 战场能用的屏幕区域：顶栏以下
func _battle_area() -> Rect2:
	var s: Vector2 = get_viewport_rect().size
	return Rect2(0, BattleHud.TOP, s.x, s.y - BattleHud.TOP)


## 让这些单位都出现在画面里：本来就都看得见就不动镜头。只有一个单位时顺便点中它。
func _locate(units: PackedInt32Array) -> void:
	if units.size() == 1:
		_pick(units[0])
	var center := Vector2.ZERO
	var seen: bool = true
	for i in units:
		center += view.unit_position(i) / units.size()
		seen = seen and _battle_area().grow(-30.0).has_point(view.to_screen(view.unit_position(i)))
	if not seen:
		camera.center_on(center, _battle_area())


## 点中一个单位，-1 = 取消
func _pick(unit: int) -> void:
	view.marks.picked = unit
	hud.status.show_unit(unit)


func _process(delta: float) -> void:
	# 棋子图案还没画好，界面还没建
	if hud == null:
		return
	match screen:
		Screen.BATTLE:
			_play(delta)
			if not sim.is_running():
				_end_wait -= delta
				if _end_wait <= 0.0:
					_finish_battle()
		Screen.RESULT:
			_play(delta)
			_place_info()
		Screen.REPLAY_LOADING:
			view.update_frame(clock.render_time(sim))
			if replay.warm_up(WARM_UP_MS):
				_play_replay()
		Screen.REPLAY:
			_play(delta)
			warning.show_route(replay.route, view.unit_position(replay.breacher))
			if not sim.is_running():
				result.replay_done(replay)
				screen = Screen.RESULT


func _play(delta: float) -> void:
	clock.advance(sim, delta)
	_since_end = 0.0 if sim.is_running() else _since_end + delta
	view.update_frame(clock.render_time(sim) + _since_end)
	hud.refresh(delta, _battle_area(), result.position.x if result.visible else INF)
	warning.refresh(_battle_area())


func _finish_battle() -> void:
	run.finish_battle(sim)
	hud.lanes.update(sim)
	_show(Screen.RESULT)
	match run.phase:
		RunState.Phase.SETTLE:
			result.show_settle(run)
		RunState.Phase.WON:
			result.show_victory(run)
		RunState.Phase.LOST:
			result.show_loss(run, hud.lanes)
			if sim.breach_unit >= 0:
				_start_replay()


# ---------- 失败回放 ----------

func _start_replay() -> void:
	# 重看时 sim 是上一次的回放，结局和原来那场一样，照样能用
	replay = BreachReplay.new(run, sim)
	_show(Screen.REPLAY_LOADING)


func _play_replay() -> void:
	# 破门的地方在打完的那一场里才知道
	var gate: Vector2 = _cell_pixel(sim, replay.breacher)
	sim = replay.sim
	_bind_battle("第 %d 关　%s　失守回放" % [run.stage_index + 1, run.stage().name], false)
	# 固定半速，不动玩家选的倍速
	clock.scale = REPLAY_SPEED / BattleClock.SPEEDS[clock.speed_index]
	clock.after_tick = replay.record
	result.replay_playing()
	# 镜头从它现在的位置一直拍到城门，让出右边的面板
	var area: Rect2 = _battle_area()
	area.size.x -= ResultPanel.WIDTH + ResultPanel.MARGIN
	camera.frame(_cell_pixel(sim, replay.breacher), gate, BattleView.HEX_SIZE * 7.0, area, 1.6)
	_show(Screen.REPLAY)


func _cell_pixel(s: BattleSim, unit: int) -> Vector2:
	return s.map.to_pixel(s.st.cell[unit], BattleView.HEX_SIZE)


## 奖励卡片的详情放在结算面板左边
func _place_info() -> void:
	_info.position = Vector2(result.position.x - _info.size.x - 10.0, maxf(BattleHud.TOP + 8.0, result.position.y))


func _unhandled_input(event: InputEvent) -> void:
	if screen == Screen.MENU or screen == Screen.PREP:
		return
	hud.handle(event)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F3:
			view.overlay = not view.overlay
		elif event.keycode == KEY_F:
			_show_whole_map()
		elif event.keycode == KEY_ESCAPE:
			_pick(-1)
	_handle_left(event)
	camera.handle(event)


func _handle_left(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_at = event.position
			_panned = false
		elif _press_at != Vector2.INF:
			_press_at = Vector2.INF
			if not _panned:
				_pick(view.unit_at(view.from_screen(event.position)))
	elif event is InputEventMouseMotion and _press_at != Vector2.INF:
		if _panned or event.position.distance_to(_press_at) > PressTile.DRAG_PIXELS:
			_panned = true
			camera.pan(event.relative)
