extends Node

## 界面走查：用真实的鼠标事件把正式游戏走一遍，边走边核对结果、截图（开发用）。
## 用法：godot --path . -- --tour=存截图的文件夹 --part=1（或 2）。两段互不相干，可以同时跑。任何一处对不上，退出码为 1。
## 第 1 段：主界面、买侠客、招弟子、拖单人 / 拖整队 / 换位 / 下阵、开战、结算三选一、下一关、失守回放、施法诊断。
## 第 2 段：从头打到通关。

var game: Game
var folder: String = ""
var part: int = 1

var _failed: int = 0
var _shots: int = 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	await _wait(0.6)
	if part == 1:
		await _tour_ops()
	else:
		await _tour_win()
	print("界面走查第 %d 段：%s（截图 %d 张，%.0f 秒）" % [part, "有 %d 处不对" % _failed if _failed > 0 else "全部对得上", _shots,
		Time.get_ticks_msec() / 1000.0])
	get_tree().quit(1 if _failed > 0 else 0)


func _tour_ops() -> void:
	await _shot("主界面")
	game.menu._seed.text = "3"
	await _click(_button(game.menu, "开始"))
	var run: RunState = game.run
	_check(run != null and game.prep.visible, "点开始进入备战")
	if run == null:
		return

	# 买侠客：悬停看详情，再点
	var card: Control = _tiles(game.prep._shop)[0]
	await _move(_center(card))
	await _wait(0.2)
	_check(game.prep._info.visible, "悬停商店卡片显示详情")
	await _shot("备战_悬停商店")
	for k in 3:
		var list: Array = _tiles(game.prep._shop)
		if not list.is_empty():
			await _click(list[0])
	_check(run.heroes().size() >= 2, "点卡片买到侠客：%d 个" % run.heroes().size())
	run.silver += 4
	game.prep.refresh()
	var before: int = run.squads().size()
	await _click(_tiles(game.prep._recruits)[-1])
	_check(run.squads().size() == before + 1, "点一下招一队弟子")

	# 拖单个侠客上阵
	var hero: OwnedUnit = run.heroes()[0]
	var tile: Control = _roster_tile(hero.def)
	var target: int = run.map().deploy_areas[0][20]
	await _press(_center(tile))
	await _move(_screen_of(target), 6)
	await _shot("备战_拖侠客")
	await _release(_screen_of(target))
	_check(hero.cell == target, "拖侠客到部署区")
	# 拖整队
	var squad: Array = run.squads()[0]
	tile = _roster_tile(squad[0].def)
	var spot: int = run.map().deploy_areas[0][38]
	await _press(_center(tile))
	await _move(_screen_of(spot), 6)
	await _shot("备战_拖整队")
	await _release(_screen_of(spot))
	_check(squad.all(func(u: OwnedUnit) -> bool: return u.is_deployed()), "从名册一拖就是一队")
	# 场上单个弟子和侠客换位
	var one: OwnedUnit = squad[0]
	var from: int = one.cell
	await _press(_screen_of(from))
	await _move(_screen_of(hero.cell), 4)
	await _release(_screen_of(target))
	_check(one.cell == target and hero.cell == from, "场上两个人互换位置")
	# 拖到墙上不行，留在原位
	await _press(_screen_of(hero.cell))
	await _move(_screen_of(run.map().spawn_cells[0]), 4)
	await _release(_screen_of(run.map().spawn_cells[0]))
	_check(hero.cell == from and game.prep._toast.text == "只能放在部署区", "放到部署区外不行，并说明原因")
	# Shift 拖整队回名册 = 下阵
	await _press(_screen_of(one.cell), true)
	await _move(_center(game.prep._panels[3]), 5)
	await _release(_center(game.prep._panels[3]))
	_check(squad.all(func(u: OwnedUnit) -> bool: return not u.is_deployed()), "Shift 拖整队回名册下阵")
	# 右键下阵
	await _click_at(_screen_of(hero.cell), MOUSE_BUTTON_RIGHT)
	_check(not hero.is_deployed(), "右键下阵")

	# 剩下的让自动玩家布置
	var player := AutoPlayer.new(run)
	player.prepare()
	game.prep.refresh()
	await _shot("备战_布置好")
	await _click(game.prep._start)
	_check(game.screen == Game.Screen.BATTLE, "点开战")
	await _wait(3.0)
	await _shot("战斗_第1关")
	await _click(_button(game.hud, "4×"))
	_check(game.clock.speed_index == 2, "点 4 倍速")
	await _until(func() -> bool: return game.screen == Game.Screen.RESULT, 20.0)
	await _wait(0.2)
	_check(run.phase == RunState.Phase.SETTLE and not run.reward.is_empty(), "第 1 关过关，可以挑侠客")
	if run.phase != RunState.Phase.SETTLE:
		print("  实际：画面 %d 阶段 %d 战斗 %.1f 秒 结局 %d" % [game.screen, run.phase, game.sim.time, game.sim.outcome])
		return
	await _move(_center(_tiles(game.result)[-1]))
	await _wait(0.2)
	await _shot("结算_三选一")
	var want: UnitDef = run.reward[-1]
	await _click(_tiles(game.result)[-1])
	_check(run.stage_index == 1 and game.prep.visible, "挑完进入第 2 关")
	_check(run.heroes().any(func(u: OwnedUnit) -> bool: return u.def == want), "挑中的进了名册")

	# 第 2 关按正常打法；第 3 关故意只放两个人，看失守回放
	await _play_stage(player)
	await _click(_button(game.result, "去第 3 关"))
	_check(run.stage_index == 2, "进入第 3 关")
	player.prepare()
	for u: OwnedUnit in run.deployed():
		if run.map().lane_of[u.cell] == 2:
			run.bench(u)
	game.prep.refresh()
	await _shot("备战_第3关")
	await _click(game.prep._start)
	await _until(func() -> bool: return game.hud.lanes.any_danger(), 20.0)
	await _wait(0.1)
	await _shot("战斗_城门预警")
	await _until(func() -> bool: return game.screen == Game.Screen.REPLAY, 30.0)
	_check(run.phase == RunState.Phase.LOST, "小道没人守，城门失守")
	await _wait(3.0)
	await _shot("失守_回放中")
	_check(await _is_drawn(game.replay.breacher), "镜头拉近后棋子还画着")
	game.clock.scale *= 6.0
	await _until(func() -> bool: return game.screen == Game.Screen.RESULT, 20.0)
	await _wait(0.2)
	await _shot("失守_回放完")
	_check(game.sim.breach_unit == game.replay.breacher, "回放里破门的是同一个敌人")
	await _click(_button(game.result, "再看一遍"))
	await _until(func() -> bool: return game.screen == Game.Screen.REPLAY, 20.0)
	_check(game.screen == Game.Screen.REPLAY, "可以再看一遍")
	await _click(_button(game.result, "施法诊断"))
	await _wait(0.4)
	await _shot("失守_施法诊断")
	await _click(_button(game.result, "回主界面"))
	_check(game.screen == Game.Screen.MENU, "回到主界面")

	_check(game.clock.speed_index == 2, "看完回放，选的倍速还在")


func _tour_win() -> void:
	game.start_run(game.data.sorted("chapters")[0], 1)
	var run: RunState = game.run
	var player := AutoPlayer.new(run)
	game.clock.speed_index = 2
	while run.phase == RunState.Phase.PREP:
		player.prepare()
		game.prep.refresh()
		# 等排完版再点，不然按钮还不在它该在的地方
		await _wait(0.2)
		if run.stage_index == 5:
			await _shot("备战_第6关")
		await _click(game.prep._start)
		if game.screen != Game.Screen.BATTLE:
			_check(false, "第 %d 关没能开战" % (run.stage_index + 1))
			break
		if run.stage_index == 5:
			await _until(func() -> bool: return game.sim.time > 14.0, 20.0)
			await _shot("战斗_第6关")
		# 走查不用看过程，再快 4 倍
		game.clock.scale = 4.0
		await _until(func() -> bool: return game.screen == Game.Screen.RESULT, 60.0)
		if run.phase == RunState.Phase.SETTLE:
			player.settle()
			game._show(Game.Screen.PREP)
			game.prep.open(run)
	await _wait(0.3)
	_check(run.phase == RunState.Phase.WON, "通关")
	await _shot("通关")


func _play_stage(player: AutoPlayer) -> void:
	player.prepare()
	game.prep.refresh()
	await _click(game.prep._start)
	await _until(func() -> bool: return game.screen == Game.Screen.RESULT, 40.0)
	await _wait(0.2)
	await _shot("结算_第%d关" % (game.run.stage_index + 1))


# ---------- 找控件 ----------

func _button(root: Node, text: String) -> Control:
	for b in root.find_children("*", "Button", true, false):
		if (b as Button).text == text and b.is_visible_in_tree():
			return b
	_check(false, "找不到按钮「%s」" % text)
	return null


func _tiles(root: Node) -> Array:
	return root.find_children("*", "PanelContainer", true, false).filter(func(n: Node) -> bool: return n is UnitTile)


func _roster_tile(d: UnitDef) -> Control:
	for t: UnitTile in _tiles(game.prep._roster):
		if t.def == d:
			return t
	return null


func _center(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _screen_of(cell: int) -> Vector2:
	return game.board.get_global_transform_with_canvas() * game.run.map().to_pixel(cell, BattleView.HEX_SIZE)


# ---------- 真实输入 ----------

var _at: Vector2 = Vector2.ZERO
var _held: int = 0


func _send_motion(to: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = to
	e.global_position = to
	e.relative = to - _at
	e.button_mask = _held
	Input.parse_input_event(e)
	_at = to
	await get_tree().process_frame


func _move(to: Vector2, steps: int = 1) -> void:
	var from: Vector2 = _at
	for k in range(1, steps + 1):
		await _send_motion(from.lerp(to, float(k) / steps))
	await get_tree().process_frame


func _button_event(at: Vector2, pressed: bool, index: int = MOUSE_BUTTON_LEFT, shift: bool = false) -> void:
	var e := InputEventMouseButton.new()
	e.position = at
	e.global_position = at
	e.button_index = index
	e.pressed = pressed
	e.shift_pressed = shift
	_held = MOUSE_BUTTON_MASK_LEFT if pressed and index == MOUSE_BUTTON_LEFT else 0
	e.button_mask = _held
	Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().process_frame


func _press(at: Vector2, shift: bool = false) -> void:
	await _move(at)
	await _button_event(at, true, MOUSE_BUTTON_LEFT, shift)


func _release(at: Vector2) -> void:
	await _move(at)
	await _button_event(at, false)


func _click_at(at: Vector2, index: int = MOUSE_BUTTON_LEFT) -> void:
	await _move(at)
	await _button_event(at, true, index)
	await _button_event(at, false, index)


func _click(c: Control) -> void:
	if c != null:
		await _click_at(_center(c))


# ---------- 其他 ----------

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(condition: Callable, timeout: float) -> void:
	var end: int = Time.get_ticks_msec() + int(timeout * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame


func _check(ok: bool, what: String) -> void:
	print("%s %s" % ["✓" if ok else "✗", what])
	if not ok:
		_failed += 1


## 屏幕上单位所在的位置，是不是真有它那种颜色的棋子
func _is_drawn(unit: int) -> bool:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var want: Color = game.sim.st.defs[game.sim.st.def_index[unit]].color
	var xf: Transform2D = game.view.get_global_transform_with_canvas()
	var at: Vector2 = xf * game.view.unit_position(unit)
	var r: int = int(BattleView.HEX_SIZE * 0.6 * xf.get_scale().x)
	var same: int = 0
	var total: int = 0
	for y in range(-r, r + 1, 2):
		for x in range(-r, r + 1, 2):
			var p := Vector2i(at) + Vector2i(x, y)
			if not Rect2i(Vector2i.ZERO, img.get_size()).has_point(p):
				continue
			var c: Color = img.get_pixelv(p)
			total += 1
			if absf(c.r - want.r) + absf(c.g - want.g) + absf(c.b - want.b) < 0.3:
				same += 1
	return total > 0 and same * 4 > total


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	_shots += 1
	get_viewport().get_texture().get_image().save_png("%s/%d_%02d_%s.png" % [folder, part, _shots, shot_name])
