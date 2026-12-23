class_name BattleView
extends Node2D

## 战场表现层（设计文档 9.5）：只读 BattleSim 的状态，不改任何数据。
## - 地图：所有格子画成六边形，画一次。
## - 单位：每种单位一个 MultiMeshInstance2D，每帧用 multimesh_set_buffer 一次提交。
## - 插值：按"从哪格到哪格、什么时候开始、走多久"线性插值，移动是连续的。
## - 血条只画受过伤的；会放功法的单位血条下面多一条内力条。
## - 施法飘字、连线、状态字在 CastLayer，伤害数字在 DamageLayer，点中和编组的标记在 UnitMarks。
##   这几层字号按主镜头算，画中画的小窗不画它们（见 LaneWindows）。
## - 调试叠加（F3）：单位按状态上色，被堵超过 2 秒标红，我方防区画圈。

const HEX_SIZE: float = 16.0
const UNIT_SCALE: float = 1.55
const HERO_SCALE: float = 2.1
const HIT_FLASH_SECONDS: float = 0.15
## 只在主画面里画的几层放在这个可见层上
const MAIN_ONLY_LAYER: int = 2
## 点单位时，离棋子中心多远以内算点中（格子半径的倍数）
const PICK_RADIUS: float = 1.25
## 每个实例 12 个浮点：Transform2D 8 个（x.x, y.x, 0, origin.x, x.y, y.y, 0, origin.y）+ 颜色 4 个
const FLOATS_PER_INSTANCE: int = 12

const STATE_COLORS: Array[Color] = [
	Color("9a9a9a"),  # 驻守
	Color("4f86d6"),  # 移动
	Color("3bb273"),  # 攻击
	Color("e39b2d"),  # 被堵
	Color("57c4d8"),  # 回位
	Color("5a4a3a"),  # 推进
	Color(0, 0, 0, 0),
	Color("a05fd0"),  # 施法
	Color("d85a9a"),  # 被控制
]
const IDLE_COLOR: Color = Color("e0403a")
const MP_COLOR: Color = Color("4aa3e8")
const MP_FULL_COLOR: Color = Color("8fe0ff")

var sim: BattleSim
var overlay: bool = false:
	set(value):
		overlay = value
		if _map_layer != null:
			_map_layer.overlay = value
			_map_layer.queue_redraw()

var _map_layer: MapLayer
var _cast_layer: CastLayer
var damage_layer: DamageLayer
var marks: UnitMarks
## 棋子贴图；外面可以在加进场景树之前换成共用的一份
var atlas: GlyphAtlas
var _pixel: PackedVector2Array = PackedVector2Array()
## 每个单位当前画在哪，CastLayer 也用它（同一个数组，不能换掉）
var _unit_pos: PackedVector2Array = PackedVector2Array()
var _groups: Array[Dictionary] = []
## 前 unit_count 个是血条，后 unit_count 个是内力条
var _hp_node: MultiMeshInstance2D
var _hp_mm: MultiMesh
var _hp_buffer: PackedFloat32Array = PackedFloat32Array()


func _ready() -> void:
	_map_layer = MapLayer.new()
	add_child(_map_layer)
	if atlas == null:
		atlas = GlyphAtlas.new()
		add_child(atlas)
	atlas.textures_ready.connect(_apply_textures)
	marks = UnitMarks.new()
	_cast_layer = CastLayer.new()
	damage_layer = DamageLayer.new()
	for layer: Node2D in [marks, _cast_layer, damage_layer]:
		layer.z_index = 10
		layer.visibility_layer = MAIN_ONLY_LAYER
		add_child(layer)


func bind(p_sim: BattleSim) -> void:
	# 切换场景时旧的绘制节点要立刻摘掉：queue_free 要到帧末才生效，期间旧血条还会画出来
	for g in _groups:
		_discard(g["node"])
	_groups.clear()
	if _hp_node != null:
		_discard(_hp_node)
		_hp_node = null
		_hp_mm = null
	sim = p_sim
	var map: BattleMap = sim.map
	_pixel = MapLayer.cell_pixels(map, HEX_SIZE)
	_map_layer.setup(map, _pixel, HEX_SIZE, sim)

	var st: BattleState = sim.st
	for d in st.defs.size():
		var indices := PackedInt32Array()
		for i in st.unit_count:
			if st.def_index[i] == d:
				indices.append(i)
		var node := MultiMeshInstance2D.new()
		node.multimesh = _make_multimesh(indices.size())
		node.texture = atlas.texture_for(st.defs[d])
		add_child(node)
		var buffer := PackedFloat32Array()
		buffer.resize(indices.size() * FLOATS_PER_INSTANCE)
		_groups.append({"def": st.defs[d], "node": node, "indices": indices, "buffer": buffer})

	_hp_node = MultiMeshInstance2D.new()
	_hp_mm = _make_multimesh(st.unit_count * 2)
	_hp_node.multimesh = _hp_mm
	add_child(_hp_node)
	_hp_buffer.resize(st.unit_count * 2 * FLOATS_PER_INSTANCE)
	_hp_buffer.fill(0.0)
	_unit_pos = PackedVector2Array()
	_unit_pos.resize(st.unit_count)
	_cast_layer.setup(sim, _unit_pos, HEX_SIZE * UNIT_SCALE)
	damage_layer.setup(sim, _unit_pos, HEX_SIZE * UNIT_SCALE)
	marks.setup(sim, _unit_pos, _pixel, HEX_SIZE)
	atlas.build(st.defs)


func _discard(node: Node) -> void:
	remove_child(node)
	node.queue_free()


## 单位这一帧画在哪
func unit_position(unit: int) -> Vector2:
	return _unit_pos[unit]


## 战场上这一点是哪个活着的单位，没有是 -1
func unit_at(at: Vector2) -> int:
	var best: int = -1
	var best_d: float = HEX_SIZE * PICK_RADIUS
	for i in _unit_pos.size():
		if sim.st.alive[i] == 1 and _unit_pos[i].distance_to(at) < best_d:
			best = i
			best_d = _unit_pos[i].distance_to(at)
	return best


## 屏幕坐标 → 战场坐标
func from_screen(at: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * at


func to_screen(at: Vector2) -> Vector2:
	return get_global_transform_with_canvas() * at


func map_size() -> Vector2:
	return MapLayer.pixel_size(_pixel, HEX_SIZE)


## render_time：逻辑时间 + 累加器里还没走完的那一截。
func update_frame(render_time: float) -> void:
	if sim == null:
		return
	var st: BattleState = sim.st
	var alive: PackedByteArray = st.alive
	var cell: PackedInt32Array = st.cell
	var move_from: PackedInt32Array = st.move_from
	var move_start: PackedFloat32Array = st.move_start
	var move_dur: PackedFloat32Array = st.move_dur
	var hit_time: PackedFloat32Array = st.hit_time
	var state: PackedByteArray = st.state
	var blocked_time: PackedFloat32Array = st.blocked_time
	var hp: PackedFloat32Array = st.hp
	var hp_max: PackedFloat32Array = st.hp_max
	var team: PackedByteArray = st.team
	var mp: PackedFloat32Array = st.mp
	var mp_max: PackedFloat32Array = st.mp_max
	var skill_count: PackedByteArray = st.skill_count
	var unit_pos: PackedVector2Array = _unit_pos
	var px: PackedVector2Array = _pixel
	var hb: PackedFloat32Array = _hp_buffer

	for g in _groups:
		var d: UnitDef = g["def"]
		var indices: PackedInt32Array = g["indices"]
		var buf: PackedFloat32Array = g["buffer"]
		var size: float = HEX_SIZE * (HERO_SCALE if d.is_hero else UNIT_SCALE)
		for k in indices.size():
			var i: int = indices[k]
			var o: int = k * FLOATS_PER_INSTANCE
			if alive[i] == 0:
				_write(buf, o, Vector2.ZERO, 0.0, Color(0, 0, 0, 0))
				_write(hb, i * FLOATS_PER_INSTANCE, Vector2.ZERO, 0.0, Color(0, 0, 0, 0))
				_write(hb, (st.unit_count + i) * FLOATS_PER_INSTANCE, Vector2.ZERO, 0.0, Color(0, 0, 0, 0))
				continue
			var t: float = clampf((render_time - move_start[i]) / maxf(move_dur[i], 0.001), 0.0, 1.0)
			var pos: Vector2 = px[move_from[i]].lerp(px[cell[i]], t)
			unit_pos[i] = pos
			var color := Color.WHITE
			if overlay:
				color = STATE_COLORS[state[i]]
				if state[i] == BattleState.UnitState.BLOCKED and blocked_time[i] >= 2.0:
					color = IDLE_COLOR
			elif render_time - hit_time[i] < HIT_FLASH_SECONDS:
				color = Color(1.6, 1.4, 1.4)
			_write(buf, o, pos, size, color)
			# 血条：只画受过伤的
			var ratio: float = hp[i] / hp_max[i]
			if ratio < 0.999:
				_write_bar(hb, i * FLOATS_PER_INSTANCE, pos - Vector2(0.0, size * 0.62), size * 0.9, 3.0, ratio,
						Color("3bb273") if team[i] == BattleState.TEAM_ALLY else Color("d0453c"))
			else:
				_write(hb, i * FLOATS_PER_INSTANCE, Vector2.ZERO, 0.0, Color(0, 0, 0, 0))
			if skill_count[i] > 0 and mp_max[i] > 0.0:
				var filled: float = mp[i] / mp_max[i]
				_write_bar(hb, (st.unit_count + i) * FLOATS_PER_INSTANCE, pos - Vector2(0.0, size * 0.62 - 3.0),
						size * 0.9, 2.0, filled, MP_FULL_COLOR if filled >= 1.0 else MP_COLOR)
		RenderingServer.multimesh_set_buffer((g["node"] as MultiMeshInstance2D).multimesh.get_rid(), buf)
	RenderingServer.multimesh_set_buffer(_hp_mm.get_rid(), hb)
	_cast_layer.refresh(render_time)
	damage_layer.refresh(render_time)
	marks.queue_redraw()
	if overlay and Engine.get_process_frames() % 15 == 0:
		_map_layer.queue_redraw()


static func _write(buf: PackedFloat32Array, o: int, pos: Vector2, size: float, color: Color) -> void:
	buf[o] = size
	buf[o + 1] = 0.0
	buf[o + 2] = 0.0
	buf[o + 3] = pos.x
	buf[o + 4] = 0.0
	# QuadMesh 的 y 轴朝上，2D 里要翻一下贴图才是正的
	buf[o + 5] = -size
	buf[o + 6] = 0.0
	buf[o + 7] = pos.y
	buf[o + 8] = color.r
	buf[o + 9] = color.g
	buf[o + 10] = color.b
	buf[o + 11] = color.a


## 横条：center 是整条的中心，按 ratio 从左往右填
static func _write_bar(buf: PackedFloat32Array, o: int, center: Vector2, width: float, height: float,
		ratio: float, color: Color) -> void:
	buf[o] = width * ratio
	buf[o + 1] = 0.0
	buf[o + 2] = 0.0
	buf[o + 3] = center.x - width * (1.0 - ratio) * 0.5
	buf[o + 4] = 0.0
	buf[o + 5] = height
	buf[o + 6] = 0.0
	buf[o + 7] = center.y
	buf[o + 8] = color.r
	buf[o + 9] = color.g
	buf[o + 10] = color.b
	buf[o + 11] = color.a


func _make_multimesh(count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	mm.mesh = quad
	mm.instance_count = count
	# 2D 里画布只在节点刚画时算一次范围，之后单位走远了也不更新：
	# 不写死成整张地图的话，镜头一拉近，整批单位都会被当成"在画面外"而不画
	var area := Rect2(Vector2.ZERO, map_size()).grow(HEX_SIZE * 2.0)
	mm.custom_aabb = AABB(Vector3(area.position.x, area.position.y, -1.0), Vector3(area.size.x, area.size.y, 2.0))
	return mm


func _apply_textures() -> void:
	for g in _groups:
		(g["node"] as MultiMeshInstance2D).texture = atlas.texture_for(g["def"])
