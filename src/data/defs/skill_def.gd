class_name SkillDef
extends GameDef

## 功法（mods/*/data/skills，设计文档第 7 节）：触发器 → 条件 → 选目标 → 效果。
## 加载时就把"写了也放不出来"或"会乱放"的组合拦下来（7.9），运行时不再检查数据对不对。

const COMBO_MIN_COOLDOWN: float = 2.0
## extended 照抄的字段：标签和效果另外合并
const COPY_PROPS: PackedStringArray = [
	"id", "description", "trigger", "target", "conditions", "cooldown", "cast_time", "mp_cost", "quiet",
]

var name: String = ""
var description: String = ""
var tags: Array = []
var trigger: TriggerDef = null
var target: TargetDef = null
var conditions: Array = []
var effects: Array = []
var cooldown: float = 0.0
var cast_time: float = 0.0
var mp_cost: float = 0.0
## 表现层不飘字、不画线（一直在触发的被动）
var quiet: bool = false

var tag_mask: int = 0
## 标签的显示名，界面用
var tag_names: PackedStringArray = PackedStringArray()
var has_dash: bool = false
## 只有增益类效果（护盾、增益 Buff、回内力）：附近没有敌人时不放（7.6 第 7 条）。开战触发的除外。
var needs_enemy_nearby: bool = false


func finish(data: GameData, ctx: LoadContext) -> void:
	tag_mask = TagDef.mask_of(tags, "skill", data, ctx, "tags")
	tag_names = TagDef.names_of(tags, data)
	for k in conditions.size():
		var c: ConditionDef = conditions[k]
		if c.buff != "":
			c.buff_def = data.buff(c.buff)
	for k in effects.size():
		effects[k].finish(data, ctx, "effects[%d]" % k)
	if trigger != null:
		_check_trigger(data, ctx)
	if target != null:
		_check_target(data, ctx)
	_sum_up()


## 由全部效果推出来的两个标记
func _sum_up() -> void:
	var support_only: bool = true
	for e: EffectDef in effects:
		if e.code == EffectDef.Type.DASH_TO_TARGET:
			has_dash = true
		var positive_buff: bool = e.code == EffectDef.Type.APPLY_BUFF and e.buff_def != null and not e.buff_def.is_debuff
		if not (e.code == EffectDef.Type.SHIELD or positive_buff \
				or (e.code == EffectDef.Type.MP_CHANGE and e.amount > 0.0)):
			support_only = false
	needs_enemy_nearby = support_only and trigger != null and trigger.code != TriggerDef.Type.COMBAT_START


func _check_trigger(data: GameData, ctx: LoadContext) -> void:
	match trigger.code:
		TriggerDef.Type.MP_FULL:
			if mp_cost > 0.0:
				ctx.error("mp_cost", "满蓝触发的功法固定清空内力，不能再写 mp_cost")
		TriggerDef.Type.ATTACK_HIT:
			if trigger.chance >= 1.0 and cooldown <= 0.0:
				ctx.error("trigger_params", "attack_hit 必须写 chance（小于 1）或者 cooldown，否则每次普攻都会放")
		TriggerDef.Type.ALLY_CAST:
			trigger.tag_mask = TagDef.mask_of(trigger.skill_tags, "skill", data, ctx, "trigger_params.skill_tags")
			if cooldown < COMBO_MIN_COOLDOWN:
				ctx.error("cooldown", "ally_cast（连携）必须写冷却，而且 ≥ %s 秒" % FieldSpec._num(COMBO_MIN_COOLDOWN))


func _check_target(data: GameData, ctx: LoadContext) -> void:
	if target.with_buff_tag != "":
		target.with_mask = TagDef.mask_of([target.with_buff_tag], "status", data, ctx, "target.with_buff_tag")
	if target.without_buff_tag != "":
		target.without_mask = TagDef.mask_of([target.without_buff_tag], "status", data, ctx, "target.without_buff_tag")
	if target.code == TargetDef.Type.EVENT_TARGET and trigger != null and not trigger.has_event_target():
		ctx.error("target.selector", "触发器 %s 没有事件目标，不能用 event_target" % trigger.type_name)
	var side: int = target.side()
	for k in effects.size():
		var e: EffectDef = effects[k]
		if not accepts(e):
			ctx.error("effects[%d]" % k, "效果 %s 只能作用在%s身上，但选择器 %s 选的是%s" % [e.type_name,
				"敌人" if e.side() == TargetDef.SIDE_ENEMY else "友军", target.type_name,
				"敌人" if side == TargetDef.SIDE_ENEMY else "友军"])


## 效果 e 作用的一方，和这一招选的一方是不是同一边
func accepts(e: EffectDef) -> bool:
	return target.side() == TargetDef.SIDE_ANY or e.side() == TargetDef.SIDE_ANY or e.side() == target.side()


## 这一招会不会给目标加这个 Buff
func applies(b: BuffDef) -> bool:
	return effects.any(func(e: EffectDef) -> bool: return e.code == EffectDef.Type.APPLY_BUFF and e.buff_def == b)


## 被心法改过的这一招：多几个标签、多几个效果，其余照旧
func extended(manual: ManualDef) -> SkillDef:
	var s := SkillDef.new()
	for p in COPY_PROPS:
		s.set(p, get(p))
	s.name = "%s·%s" % [name, manual.name]
	s.tag_mask = tag_mask | manual.ultimate_mask
	s.tags = tags.duplicate()
	s.tag_names = tag_names.duplicate()
	for k in manual.ultimate_tags.size():
		if not s.tags.has(manual.ultimate_tags[k]):
			s.tags.append(manual.ultimate_tags[k])
			s.tag_names.append(manual.ultimate_tag_names[k])
	s.effects = effects + manual.ultimate_effects
	s._sum_up()
	return s


## 满蓝触发、连携触发：单位数据检查时要用
func is_mp_full() -> bool:
	return trigger != null and trigger.code == TriggerDef.Type.MP_FULL


func is_combo() -> bool:
	return trigger != null and trigger.code == TriggerDef.Type.ALLY_CAST
