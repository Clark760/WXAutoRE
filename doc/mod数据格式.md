# Mod 数据格式

> 这份文档由 `tools/gen_mod_doc.gd` 按代码里的注册表（`src/data/data_registry.gd`）自动生成，不要手改。
> 改了数据结构以后运行 `godot --headless --path . --script res://tools/gen_mod_doc.gd` 重新生成；一键检查会核对它是不是最新的。

## Mod 放在哪

| 位置 | 说明 |
|---|---|
| `res://mods/<文件夹>/` | 本体内容，随游戏发布。目前只有 `base` |
| `user://mods/<文件夹>/` | 玩家 Mod。Windows 上是 `%APPDATA%\Godot\app_userdata\WXAutoRE 武侠自走棋\mods\<文件夹>\` |

每个 Mod 文件夹的结构：

```
<文件夹>/
  mod.json                Mod 信息
  data/tags/*.json        每个文件是一个记录数组：标签
  data/buffs/*.json       每个文件是一个记录数组：Buff
  data/skills/*.json      每个文件是一个记录数组：功法
  data/sects/*.json       每个文件是一个记录数组：门派
  data/units/*.json       每个文件是一个记录数组：单位
  data/manuals/*.json     每个文件是一个记录数组：秘籍
  data/maps/*.json        每个文件是一个记录数组：地图
  data/lineups/*.json     每个文件是一个记录数组：阵容
  data/stages/*.json      每个文件是一个记录数组：关卡
  data/chapters/*.json    每个文件是一个记录数组：章节
  data/scenarios/*.json   每个文件是一个记录数组：调试场景
  data/formulas.json      单个对象：公式常数
  data/economy.json       单个对象：局内经济
```

一个类型的记录可以分散在任意多个文件里，文件名随意（只认 `.json`）。

## 加载规则

1. 按 `load_order` 从小到大加载，相同的按 `id`。
2. 同 `id` 的记录：后加载的**整条覆盖**先加载的；新 `id` 直接追加。同一个 Mod 里 `id` 不能重复。
3. 单个对象（`formulas.json`）：**按字段合并**，后加载的 Mod 只改它写了的字段。
4. `depends` 里的 Mod 没有加载时，这个 Mod 也不加载。
5. 本体（`res://mods` 下的 Mod）有任何错误：游戏进不去，界面列出全部错误。
6. 玩家 Mod 有错：只禁用这一个 Mod，其余照常加载。它本身没错、但改动导致本体数据出错（比如把地图改小了，本体关卡放不下）时，也会被禁用。
7. 写了文档里没有的字段算错误（防止拼错字段名后被悄悄忽略），报错里会给出最接近的字段名。

报错格式：`[文件] 第 n 条（id）字段路径：原因`，例如：

```
[user://mods/my_mod/data/units/新单位.json] 第 2 条（disciple_x）stats.hpp：未知字段，是不是想写 "hp"？（可用字段：hp、atk、……）
```

## Mod 信息（mod.json）

每个 Mod 文件夹根目录下的 mod.json。

| 字段 | 类型 | 必填 | 默认值 | 取值范围 | 说明 |
|---|---|---|---|---|---|
| `id` | 文本 | 是 |  |  | 唯一标识：小写字母开头，只能有小写字母、数字、下划线 |
| `name` | 文本 | 是 |  |  | 显示名称 |
| `version` | 文本 |  | `"0.0.0"` |  | 版本号 |
| `load_order` | 整数 |  | `100` | ≥ -100000，≤ 100000 | 加载顺序：越小越先加载；同 id 的数据，后加载的整条覆盖先加载的 |
| `depends` | 文本列表 |  | `[]` |  | 依赖的其他 Mod 的 id；依赖没有加载时，这个 Mod 也不加载 |
| `description` | 文本 |  | `""` |  | 说明 |
| `author` | 文本 |  | `""` |  | 作者 |

## 标签（`data/tags/*.json`）

状态、技能类别等标签。Buff 带 status 类标签，功法带 skill 类标签，状态媒介和直接连携都靠它们。门派不是标签，见 sects。

| 字段 | 类型 | 必填 | 默认值 | 取值范围 | 说明 |
|---|---|---|---|---|---|
| `id` | 文本 | 是 |  |  | 唯一标识：小写字母开头，只能有小写字母、数字、下划线 |
| `name` | 文本 | 是 |  |  | 显示名称 |
| `kind` | 枚举 |  | `"misc"` | status / skill / misc | 类别：status 状态、skill 技能类别、misc 其他 |
| `description` | 文本 |  | `""` |  | 说明 |

完整例子见 `mods/base/data/tags/基础.json`。

## Buff（`data/buffs/*.json`）

状态：属性修正、持续伤害 / 治疗、控制、状态标签。一个单位身上同一个 Buff 只有一份，再次施加就叠层并刷新时间。

| 字段 | 类型 | 必填 | 默认值 | 取值范围 | 说明 |
|---|---|---|---|---|---|
| `id` | 文本 | 是 |  |  | 唯一标识：小写字母开头，只能有小写字母、数字、下划线 |
| `name` | 文本 | 是 |  |  | 显示名称 |
| `description` | 文本 |  | `""` |  | 说明 |
| `kind` | 枚举 | 是 |  | buff / debuff | buff 增益（只能给友军）、debuff 减益（只能给敌人） |
| `tags` | 引用列表（tags） |  | `[]` |  | 状态标签（kind 是 status 的标签） |
| `duration` | 数字 | 是 |  | ≥ -1，≤ 600 | 持续时间（秒），-1 = 持续到战斗结束 |
| `max_stacks` | 整数 |  | `1` | ≥ 1，≤ 99 | 最多叠几层；属性修正和持续效果按层数翻倍 |
| `control` | 枚举列表 |  | `[]` | stun / root / silence / taunt | 控制：stun 眩晕（什么都不能做）、root 定身（不能移动）、silence 封脉（不能放功法）、taunt 嘲讽（只能打施加者） |
| `modifiers` | 对象列表 |  | `[]` |  | 属性修正：最终值 = (基础值 + add 之和) × (1 + mult 之和) |
| `modifiers[].stat` | 枚举 | 是 |  | atk / iat / def / idr / crit / range / attack_speed / move_speed / damage_dealt / damage_taken / heal_taken / mp_gain | 改哪个属性。attack_speed 攻速、move_speed 移速、damage_dealt 造成的伤害、damage_taken 受到的伤害、heal_taken 受到的治疗、mp_gain 获得的内力，这几个是倍率，只能写 mult；crit 和 range 只能写 add |
| `modifiers[].add` | 数字 |  | `0` | ≥ -100000，≤ 100000 | 加上固定值 |
| `modifiers[].mult` | 数字 |  | `0` | ≥ -1，≤ 20 | 按比例加减，0.2 = +20%，-0.3 = -30% |
| `modifiers[].vs_buff_tag` | 引用（tags） |  |  |  | 只对身上带这个状态标签的目标生效，只有 damage_dealt 能写 |
| `tick` | 对象 |  |  |  | 持续伤害 / 持续治疗，不写就没有 |
| `tick.interval` | 数字 | 是 |  | ≥ 0.5，≤ 60 | 间隔（秒） |
| `tick.effect` | 枚举 |  | `"damage"` | damage / heal | damage 掉血、heal 回血 |
| `tick.type` | 枚举 |  | `"internal"` | external / internal | 伤害类型：external 外功、internal 内功 |
| `tick.base` | 数字 |  | `0` | ≥ 0，≤ 100000 | 每跳的固定部分 |
| `tick.scale` | 枚举 |  | `"iat"` | atk / iat | 按施加者的哪种攻击算 |
| `tick.ratio` | 数字 |  | `0` | ≥ 0，≤ 100 | 倍率：每跳 = base + 施加者的 scale × ratio，施加时就定下来 |
| `glyph` | 单个字 |  |  |  | 显示在单位头上的字，不写就不显示 |
| `color` | 颜色（#rrggbb） |  |  |  | 头上那个字的颜色 |

完整例子见 `mods/base/data/buffs/侠客与敌人.json`。

## 功法（`data/skills/*.json`）

触发器命中 → 能行动、冷却好、内力够 → 条件全部满足 → 选出有效目标 → 施法 → 执行效果。没有有效目标就不放，不扣内力、不进冷却。

| 字段 | 类型 | 必填 | 默认值 | 取值范围 | 说明 |
|---|---|---|---|---|---|
| `id` | 文本 | 是 |  |  | 唯一标识：小写字母开头，只能有小写字母、数字、下划线 |
| `name` | 文本 | 是 |  |  | 显示名称 |
| `description` | 文本 |  | `""` |  | 说明 |
| `tags` | 引用列表（tags） |  | `[]` |  | 技能标签（kind 是 skill 的标签），给连携用 |
| `trigger` | 触发器（见下） | 是 |  |  | 什么时候检查要不要放 |
| `trigger_params` | 对象 |  |  |  | 触发器的参数，有哪些键看上面选了哪一种（见下） |
| `target` | 目标选择器（见下） | 是 |  |  | 对谁放，必填，没有默认值 |
| `conditions` | 条件列表（见下） |  | `[]` |  | 额外条件，全部满足才放 |
| `effects` | 效果列表（见下） | 是 |  | ≥ 1，≤ 20 项 | 效果，按顺序执行 |
| `cooldown` | 数字 |  | `0` | ≥ 0，≤ 600 | 冷却（秒） |
| `cast_time` | 数字 |  | `0` | ≥ 0，≤ 5 | 施法时间（秒）：期间不动也不普攻，被眩晕或封脉会打断，内力不退 |
| `mp_cost` | 数字 |  | `0` | ≥ 0，≤ 100000 | 消耗内力；满蓝触发（mp_full）固定清空，不能写 |
| `quiet` | true / false |  | `false` |  | 不飘功法名、不画连线：给一直在触发的被动功法用，免得刷屏 |

### 触发器（7 种，类型名写在 `trigger`）

什么时候检查要不要放。类型写在 `trigger`，参数写在旁边的 `trigger_params`。

| 类型名 | 说明 | 示例 |
|---|---|---|
| `mp_full` | 内力满时每帧检查。放出来才清空内力；条件不满足或没有有效目标就保持满蓝，照常普攻，下一帧再试 | `{"trigger":"mp_full"}` |
| `combat_start` | 开战第一帧检查一次，每场一次。适合开局挂永久增益 | `{"trigger":"combat_start"}` |
| `attack_hit` | 普攻命中后检查。必须写 `chance`（小于 1）或者 `cooldown`。事件目标是挨打的敌人 | `{"trigger":"attack_hit","trigger_params":{"chance":0.3}}` |
| `hp_below` | 自身气血比例首次跌破阈值。每场只放一次；当时放不出来（被控制、没有目标）就等到能放为止，只要气血还在阈值以下。事件目标是最后打中自己的敌人 | `{"trigger":"hp_below","trigger_params":{"ratio":0.5}}` |
| `ally_died` | 半径内有友军阵亡，下一帧检查。事件目标是击杀者 | `{"trigger":"ally_died","trigger_params":{"radius":4}}` |
| `periodic` | 每隔一段时间检查一次，从开战起算；当时放不出来就等下一次 | `{"trigger":"periodic","trigger_params":{"interval":6}}` |
| `ally_cast` | **直接连携**：半径内的友方侠客放出带指定标签的功法，下一帧检查。只有侠客能触发、能接；必须写 `cooldown`（≥ 2 秒）；一次施放最多引出 2 次连携，离得近的优先；连携放出的功法不会再引出连携。事件目标是队友那一招打的目标 | `{"trigger":"ally_cast","trigger_params":{"skill_tags":["skill_knockback"],"radius":4}}` |

| 参数 | 类型 | 必填 | 默认值 | 取值范围 | 说明 | 哪些能用 |
|---|---|---|---|---|---|---|
| `chance` | 数字 |  | `1` | ≥ 0.01，≤ 1 | 触发概率 | `attack_hit` |
| `ratio` | 数字 | 是 |  | ≥ 0.01，≤ 0.99 | 气血比例阈值 | `hp_below` |
| `radius` | 整数 | 是 |  | ≥ 1，≤ 6 | 半径（格），以自己为中心 | `ally_died`、`ally_cast` |
| `interval` | 数字 | 是 |  | ≥ 1，≤ 600 | 间隔（秒） | `periodic` |
| `skill_tags` | 引用列表（tags） | 是 |  | ≥ 1，≤ 8 项 | 监听的技能标签，对上任意一个就算 | `ally_cast` |

### 目标选择器（10 种，类型名写在 `selector`）

对谁放。和普攻用同一个距离函数。选中的目标还要过一遍"有效目标"规则：对它放这一招要真的有作用，否则不算数。

| 类型名 | 说明 | 示例 |
|---|---|---|
| `self` | 自己 | `{"selector":"self"}` |
| `attack_target` | 当前普攻目标 | `{"selector":"attack_target"}` |
| `event_target` | 触发事件里的那个目标（各触发器的说明里写了是谁），要在范围内；只能配 attack_hit、hp_below、ally_died、ally_cast | `{"selector":"event_target","range":5}` |
| `nearest_enemy` | 范围内最近的敌人 | `{"selector":"nearest_enemy"}` |
| `farthest_enemy` | 范围内最远的敌人 | `{"selector":"farthest_enemy","range":4}` |
| `closest_to_gate_enemy` | 范围内离城门最近的敌人 | `{"selector":"closest_to_gate_enemy","range":6,"with_buff_tag":"status_root"}` |
| `lowest_hp_ally` | 范围内气血比例最低的友军，包括自己 | `{"selector":"lowest_hp_ally","range":4,"max_hp_ratio":0.7}` |
| `enemies_around_target` | 当前普攻目标和它周围半径内的敌人 | `{"selector":"enemies_around_target","radius":1,"min_count":2}` |
| `densest_enemies` | 范围内周围敌人最多的那个敌人，和它半径内的敌人 | `{"selector":"densest_enemies","range":5,"radius":2,"min_count":3}` |
| `allies_around_self` | 自己和周围半径内的友军 | `{"selector":"allies_around_self","radius":3}` |

| 参数 | 类型 | 必填 | 默认值 | 取值范围 | 说明 | 哪些能用 |
|---|---|---|---|---|---|---|
| `max_hp_ratio` | 数字 |  | `1` | ≥ 0.01，≤ 1 | 只选气血比例低于它的 | 全部 |
| `with_buff_tag` | 引用（tags） |  |  |  | 只选身上有这个状态标签的（**状态媒介**靠它） | 全部 |
| `without_buff_tag` | 引用（tags） |  |  |  | 只选身上没有这个状态标签的 | 全部 |
| `range` | 整数 |  |  | ≥ 1，≤ 12 | 范围（格）；不写就用施法者自己的射程 | `event_target`、`nearest_enemy`、`farthest_enemy`、`closest_to_gate_enemy`、`lowest_hp_ally`、`densest_enemies` |
| `radius` | 整数 | 是 |  | ≥ 1，≤ 6 | 半径（格），以普攻目标为中心 | `enemies_around_target` |
| `min_count` | 整数 |  | `1` | ≥ 1，≤ 50 | 有效目标少于这么多个就不放 | `enemies_around_target`、`densest_enemies`、`allies_around_self` |
| `radius` | 整数 | 是 |  | ≥ 1，≤ 6 | 半径（格），以选中的那个敌人为中心 | `densest_enemies` |
| `radius` | 整数 | 是 |  | ≥ 1，≤ 6 | 半径（格），以自己为中心 | `allies_around_self` |

### 条件（6 种，类型名写在 `type`）

只看施法者自身和周围局势，写了多条就要全部满足。目标身上的要求写在 `target` 里。

| 类型名 | 说明 | 示例 |
|---|---|---|
| `self_hp_below` | 自己的气血比例低于 | `{"type":"self_hp_below","ratio":0.5}` |
| `self_hp_above` | 自己的气血比例不低于 | `{"type":"self_hp_above","ratio":0.3}` |
| `enemies_near` | 自己周围半径内至少有几个敌人 | `{"type":"enemies_near","radius":2,"count":3}` |
| `allies_near` | 自己周围半径内至少有几个友军，不算自己 | `{"type":"allies_near","radius":3,"count":2}` |
| `self_has_buff` | 自己身上有某个 Buff | `{"type":"self_has_buff","buff":"buff_kuangbao"}` |
| `self_no_buff` | 自己身上没有某个 Buff | `{"type":"self_no_buff","buff":"buff_kuangbao"}` |

| 参数 | 类型 | 必填 | 默认值 | 取值范围 | 说明 | 哪些能用 |
|---|---|---|---|---|---|---|
| `ratio` | 数字 | 是 |  | ≥ 0.01，≤ 1 | 气血比例 | `self_hp_below`、`self_hp_above` |
| `radius` | 整数 | 是 |  | ≥ 1，≤ 12 | 半径（格） | `enemies_near`、`allies_near` |
| `count` | 整数 |  | `1` | ≥ 1，≤ 50 | 人数 | `enemies_near`、`allies_near` |
| `buff` | 引用（buffs） | 是 |  |  | Buff | `self_has_buff`、`self_no_buff` |

### 效果（8 种，类型名写在 `op`）

按顺序对每个选中的目标执行。范围伤害不是单独的效果，用能选出多个目标的选择器就行。效果作用的一方要和选择器选的一方一致。

| 类型名 | 说明 | 示例 |
|---|---|---|
| `damage` | 造成伤害，走普攻同一个公式：减防、随机浮动、暴击、增伤减伤都算。`scale` 不写时，外功按 atk、内功按 iat | `{"op":"damage","type":"external","base":100,"ratio":2.0}` |
| `heal` | 治疗友军。目标缺的气血太少时视为无效目标。`scale` 不写时按 iat | `{"op":"heal","base":120,"ratio":1.0}` |
| `shield` | 给友军加护盾，先扣护盾再扣气血。一个单位只有一层护盾，新的替换旧的；旧护盾还剩一半以上时视为无效目标。`scale` 不写时按 iat | `{"op":"shield","base":200,"ratio":1.5,"scale":"atk","duration":6}` |
| `apply_buff` | 加 Buff：debuff 只能给敌人，buff 只能给友军。目标已有同一个 Buff 时叠层并刷新时间；不能再叠、剩余时间又超过一半时视为无效目标；目标免疫或已被同类控制时，纯控制的 Buff 也视为无效 | `{"op":"apply_buff","buff":"buff_dingshen"}` |
| `remove_buff` | 驱散 / 净化：`kind` 写 buff 是驱散敌人的增益，写 debuff 是净化友军的减益 | `{"op":"remove_buff","kind":"debuff","count":1}` |
| `mp_change` | 增减内力：正数给友军，负数削敌人 | `{"op":"mp_change","amount":20}` |
| `knockback` | 把敌人从施法者身边推开；撞到墙、别的单位或城门就停下，不会把敌人推上城门 | `{"op":"knockback","distance":2}` |
| `dash_to_target` | 突进到第一个目标旁边的空格。中间隔着墙、目标身边没有空位、自己被定身时放不出来 | `{"op":"dash_to_target"}` |

| 参数 | 类型 | 必填 | 默认值 | 取值范围 | 说明 | 哪些能用 |
|---|---|---|---|---|---|---|
| `type` | 枚举 |  | `"external"` | external / internal | external 外功、internal 内功 | `damage` |
| `base` | 数字 |  | `0` | ≥ 0，≤ 1000000 | 固定部分 | `damage`、`heal`、`shield` |
| `ratio` | 数字 |  | `0` | ≥ 0，≤ 100 | 倍率：威力 = base + 施法者的 scale × ratio | `damage` |
| `scale` | 枚举 |  |  | atk / iat | 按施法者的哪种攻击算 | `damage`、`heal`、`shield` |
| `ratio` | 数字 |  | `0` | ≥ 0，≤ 100 | 倍率：治疗量 = base + 施法者的 scale × ratio | `heal` |
| `min_missing_ratio` | 数字 |  | `0.1` | ≥ 0，≤ 1 | 至少缺这么多比例的气血才治 | `heal` |
| `ratio` | 数字 |  | `0` | ≥ 0，≤ 100 | 倍率：护盾值 = base + 施法者的 scale × ratio | `shield` |
| `duration` | 数字 |  | `5` | ≥ 0.5，≤ 600 | 持续时间（秒） | `shield` |
| `buff` | 引用（buffs） | 是 |  |  | Buff | `apply_buff` |
| `stacks` | 整数 |  | `1` | ≥ 1，≤ 20 | 一次加几层 | `apply_buff` |
| `kind` | 枚举 | 是 |  | buff / debuff | 去掉哪一类 | `remove_buff` |
| `buff_tag` | 引用（tags） |  |  |  | 只去掉带这个状态标签的 | `remove_buff` |
| `count` | 整数 |  | `99` | ≥ 1，≤ 99 | 最多去掉几个 | `remove_buff` |
| `amount` | 数字 | 是 |  | ≥ -1000，≤ 1000 | 变化量 | `mp_change` |
| `distance` | 整数 |  | `1` | ≥ 1，≤ 5 | 最多推几格 | `knockback` |

完整例子见 `mods/base/data/skills/唐门.json`。

## 门派（`data/sects/*.json`）

门派和它的联动。单位用 sect 字段加入门派；上阵的本门侠客数达到某一档，本门全员就得到那一档的加成，各档可以同时生效。

| 字段 | 类型 | 必填 | 默认值 | 取值范围 | 说明 |
|---|---|---|---|---|---|
| `id` | 文本 | 是 |  |  | 唯一标识：小写字母开头，只能有小写字母、数字、下划线 |
| `name` | 文本 | 是 |  |  | 显示名称 |
| `glyph` | 单个字 | 是 |  |  | 代表这个门派的一个字 |
| `color` | 颜色（#rrggbb） | 是 |  |  | 门派颜色 |
| `description` | 文本 |  | `""` |  | 说明 |
| `bonuses` | 对象列表 |  | `[]` |  | 各档联动 |
| `bonuses[].heroes` | 整数 | 是 |  | ≥ 1，≤ 50 | 上阵几个本门侠客时生效（全局计数，不分路） |
| `bonuses[].description` | 文本 | 是 |  |  | 说明，显示在联动面板上 |
| `bonuses[].buff` | 引用（buffs） |  |  |  | 开战时给本门全员（侠客和弟子）加的 Buff |
| `bonuses[].skill` | 引用（skills） |  |  |  | 开战时教给本门全员的功法，不能是连携（ally_cast） |

完整例子见 `mods/base/data/sects/基础.json`。

## 单位（`data/units/*.json`）

侠客、弟子和敌人。

| 字段 | 类型 | 必填 | 默认值 | 取值范围 | 说明 |
|---|---|---|---|---|---|
| `id` | 文本 | 是 |  |  | 唯一标识：小写字母开头，只能有小写字母、数字、下划线 |
| `name` | 文本 | 是 |  |  | 显示名称 |
| `kind` | 枚举 | 是 |  | hero / disciple / enemy / elite / boss | 种类：hero 侠客、disciple 弟子、enemy 普通敌人、elite 精英、boss 首领。前两种是我方，后三种是敌方；侠客、精英、首领的棋子画大一圈 |
| `glyph` | 单个字 | 是 |  |  | 棋子上显示的一个字 |
| `color` | 颜色（#rrggbb） | 是 |  |  | 棋子颜色 |
| `description` | 文本 |  | `""` |  | 一句话说明，显示在商店和详情里 |
| `sect` | 引用（sects） |  |  |  | 门派；不写就是没有门派（江湖散人） |
| `star` | 整数 |  | `0` | ≥ 0，≤ 5 | 星级，侠客必填（1～5）：决定价格和在商店里出现的概率 |
| `squad_cost` | 整数 |  | `2` | ≥ 0，≤ 1000 | 弟子招一队要多少银两；一队几个人见 economy.json 的 squad_size。有门派的弟子，至少拥有一个本门侠客才能招 |
| `skills` | 引用列表（skills） |  | `[]` |  | 功法，按顺序检查，排在前面的先放。连携（ally_cast）只能给侠客 |
| `immune` | 枚举列表 |  | `[]` | stun / root / silence / taunt / knockback | 免疫的控制 |
| `suicider` | true / false |  | `false` |  | 死士：挨打不反击，只有被挡住才交战，其余时间直冲城门 |
| `stats` | 对象 | 是 |  |  | 属性 |
| `stats.hp` | 数字 | 是 |  | ≥ 1，≤ 1000000 | 气血上限 |
| `stats.mp_max` | 数字 |  | `0` | ≥ 0，≤ 100000 | 内力上限，满了才放满蓝功法；0 = 没有内力 |
| `stats.atk` | 数字 | 是 |  | ≥ 0，≤ 100000 | 外功攻击 |
| `stats.iat` | 数字 |  | `0` | ≥ 0，≤ 100000 | 内功攻击；普攻用 atk 和 iat 里较高的一种 |
| `stats.def` | 数字 | 是 |  | ≥ 0，≤ 100000 | 外功防御，减免外功伤害 |
| `stats.idr` | 数字 | 是 |  | ≥ 0，≤ 100000 | 内功防御，减免内功伤害 |
| `stats.attack_interval` | 数字 | 是 |  | ≥ 0.1，≤ 60 | 攻击间隔（秒） |
| `stats.range` | 整数 | 是 |  | ≥ 1，≤ 12 | 射程（格），近战为 1 |
| `stats.move_interval` | 数字 | 是 |  | ≥ 0.05，≤ 60 | 移动间隔（秒/格） |
| `stats.crit` | 数字 |  | `0.05` | ≥ 0，≤ 1 | 暴击率 |
| `stats.guard_radius` | 整数 |  | `3` | ≥ 0，≤ 20 | 驻守半径（格）：我方处于驻守模式时，能离开部署格的最大距离 |
| `stats.alert_radius` | 整数 |  | `2` | ≥ 0，≤ 20 | 警戒半径（格）：敌方在这个范围内发现我方单位就交战 |

完整例子见 `mods/base/data/units/侠客.json`。

## 秘籍（`data/manuals/*.json`）

装在侠客身上，每人一本。skill 教一个功法（招式），ultimate 改他的满蓝大招、buff 给常驻加成（心法）；三样至少写一样。

| 字段 | 类型 | 必填 | 默认值 | 取值范围 | 说明 |
|---|---|---|---|---|---|
| `id` | 文本 | 是 |  |  | 唯一标识：小写字母开头，只能有小写字母、数字、下划线 |
| `name` | 文本 | 是 |  |  | 显示名称 |
| `glyph` | 单个字 | 是 |  |  | 代表这本秘籍的一个字，标在图标和棋子上 |
| `description` | 文本 | 是 |  |  | 说明，显示在商店和详情里 |
| `cost` | 整数 |  | `3` | ≥ 0，≤ 1000 | 在商店里卖多少银两 |
| `skill` | 引用（skills） |  |  |  | 教给他的功法。不能是满蓝触发（mp_full），会和他自己的大招抢内力 |
| `buff` | 引用（buffs） |  |  |  | 开战时挂在他身上的 Buff，只能是增益 |
| `ultimate` | 对象 |  |  |  | 改他的满蓝大招 |
| `ultimate.tags` | 引用列表（tags） |  | `[]` |  | 大招多带几个技能标签，队友就能接这一招 |
| `ultimate.effects` | 效果列表（见下） |  | `[]` |  | 大招多几个效果，写法和功法的 effects 完全一样。作用的一方和大招不一致的侠客学不了 |

完整例子见 `mods/base/data/manuals/秘籍.json`。

## 地图（`data/maps/*.json`）

字符画地图，加载时检查：每行等长、只用规定的字符、每个出生区格子都能走到城门。

| 字段 | 类型 | 必填 | 默认值 | 取值范围 | 说明 |
|---|---|---|---|---|---|
| `id` | 文本 | 是 |  |  | 唯一标识：小写字母开头，只能有小写字母、数字、下划线 |
| `name` | 文本 | 是 |  |  | 显示名称 |
| `rows` | 字符画（每行一个字符串） | 是 |  |  | 字符画，每行一个字符串，按奇行偏移排成六边形：. 空地  # 墙  E 敌方出生区  A 我方部署区  G 城门 |
| `lanes` | 文本列表 |  | `[]` |  | 每一路的名字，从左到右。一路对应一片连着的城门格，数量要对得上；不写就叫 左路、右路 / 左路、中路、右路 / 第 n 路 |

完整例子见 `mods/base/data/maps/压测.json`。

## 阵容（`data/lineups/*.json`）

我方的一套阵容：关卡的参考解、压测场景用。只能放 hero / disciple。

| 字段 | 类型 | 必填 | 默认值 | 取值范围 | 说明 |
|---|---|---|---|---|---|
| `id` | 文本 | 是 |  |  | 唯一标识：小写字母开头，只能有小写字母、数字、下划线 |
| `name` | 文本 | 是 |  |  | 显示名称 |
| `units` | 对象列表 | 是 |  |  | 我方单位，放在部署区（A） |
| `units[].unit` | 引用（units） | 是 |  |  | 单位 |
| `units[].count` | 整数 | 是 |  | ≥ 1，≤ 1000 | 数量 |
| `units[].area` | 整数 |  | `-1` | ≥ -1，≤ 99 | 区域编号（从左到右 0、1、2…）；-1 表示在所有区域里平均分 |
| `units[].manual` | 引用（manuals） |  |  |  | 侠客学的秘籍，只有阵容里能写 |
| `placement` | 枚举 |  | `"auto"` | auto | 摆法：auto = 近战在前、远程在后，每行从中间往两边排 |

完整例子见 `mods/base/data/lineups/压测.json`。

## 关卡（`data/stages/*.json`）

用哪张地图、开局有哪些敌人。敌人只能是 enemy / elite / boss，出生区要放得下。

| 字段 | 类型 | 必填 | 默认值 | 取值范围 | 说明 |
|---|---|---|---|---|---|
| `id` | 文本 | 是 |  |  | 唯一标识：小写字母开头，只能有小写字母、数字、下划线 |
| `name` | 文本 | 是 |  |  | 显示名称 |
| `description` | 文本 |  | `""` |  | 说明：这一关考验什么 |
| `map` | 引用（maps） | 是 |  |  | 地图 |
| `enemies` | 对象列表 | 是 |  |  | 开局的敌人，放在出生区（E） |
| `enemies[].unit` | 引用（units） | 是 |  |  | 单位 |
| `enemies[].count` | 整数 | 是 |  | ≥ 1，≤ 1000 | 数量 |
| `enemies[].area` | 整数 |  | `-1` | ≥ -1，≤ 99 | 区域编号（从左到右 0、1、2…）；-1 表示在所有区域里平均分 |
| `enemies[].manual` | 引用（manuals） |  |  |  | 侠客学的秘籍，只有阵容里能写 |
| `reward` | 对象 |  |  |  | 打赢以后侠客三选一的星级范围；不写就没有 |
| `reward.min_star` | 整数 |  | `0` | ≥ 0，≤ 5 | 最低星级，0 = 没有奖励 |
| `reward.max_star` | 整数 |  | `5` | ≥ 1，≤ 5 | 最高星级 |
| `manual_reward` | true / false |  | `false` |  | 打赢以后秘籍三选一 |
| `reference_solution` | 引用（lineups） |  |  |  | 参考解：一套能稳定通关的阵容，压测 B5 用它验收这一关 |

完整例子见 `mods/base/data/stages/压测.json`。

## 章节（`data/chapters/*.json`）

一局由哪几关组成，按顺序打。主界面上每个章节一个入口。

| 字段 | 类型 | 必填 | 默认值 | 取值范围 | 说明 |
|---|---|---|---|---|---|
| `id` | 文本 | 是 |  |  | 唯一标识：小写字母开头，只能有小写字母、数字、下划线 |
| `name` | 文本 | 是 |  |  | 显示名称 |
| `description` | 文本 |  | `""` |  | 说明 |
| `stages` | 引用列表（stages） | 是 |  | ≥ 1，≤ 50 项 | 关卡，按顺序 |

完整例子见 `mods/base/data/chapters/第一章.json`。

## 调试场景（`data/scenarios/*.json`）——仅开发和压测用

一个关卡 + 一套阵容 + 随机种子，压测和演示用。

| 字段 | 类型 | 必填 | 默认值 | 取值范围 | 说明 |
|---|---|---|---|---|---|
| `id` | 文本 | 是 |  |  | 唯一标识：小写字母开头，只能有小写字母、数字、下划线 |
| `name` | 文本 | 是 |  |  | 显示名称，压测命令行可以直接用它（如 B2） |
| `description` | 文本 |  | `""` |  | 说明 |
| `stage` | 引用（stages） | 是 |  |  | 关卡 |
| `lineup` | 引用（lineups） | 是 |  |  | 我方阵容，要放得进关卡地图的部署区 |
| `seed` | 整数 |  | `1` | ≥ 0，≤ 2147483647 | 随机种子；同一个种子结果完全一样 |

完整例子见 `mods/base/data/scenarios/压测.json`。

## 公式常数（`data/formulas.json`）

单个对象，放在 data/formulas.json。各 Mod 按字段合并：后加载的 Mod 只改它写了的字段。

| 字段 | 类型 | 必填 | 默认值 | 取值范围 | 说明 |
|---|---|---|---|---|---|
| `damage_base` | 数字 |  | `100` | ≥ 1，≤ 100000 | 伤害公式里的常数：伤害 = 攻击 × damage_base / (damage_base + 防御) |
| `damage_random_min` | 数字 |  | `0.95` | ≥ 0，≤ 10 | 伤害随机浮动的下限 |
| `damage_random_max` | 数字 |  | `1.05` | ≥ 0，≤ 10 | 伤害随机浮动的上限，不能小于下限 |
| `crit_multiplier` | 数字 |  | `1.5` | ≥ 1，≤ 100 | 暴击伤害倍率 |
| `mp_per_attack` | 数字 |  | `10` | ≥ 0，≤ 10000 | 普攻命中一次获得的内力 |
| `mp_per_hit` | 数字 |  | `5` | ≥ 0，≤ 10000 | 挨打一次获得的内力，持续伤害不算 |
| `support_enemy_radius` | 整数 |  | `6` | ≥ 1，≤ 30 | 增益类功法（护盾、增益 Buff、回内力）：施法者周围这么多格以内没有敌人就不放 |

完整例子见 `mods/base/data/formulas.json`。

## 局内经济（`data/economy.json`）

单个对象，放在 data/economy.json：银两、商店、弟子队、门派等级。各 Mod 按字段合并。

| 字段 | 类型 | 必填 | 默认值 | 取值范围 | 说明 |
|---|---|---|---|---|---|
| `start_silver` | 整数 |  | `10` | ≥ 0，≤ 100000 | 开局银两 |
| `income_base` | 整数 |  | `10` | ≥ 0，≤ 100000 | 每通过一关的收入 = income_base + income_per_stage × 第几关 |
| `income_per_stage` | 整数 |  | `1` | ≥ 0，≤ 100000 | 见 income_base |
| `interest_step` | 整数 |  | `10` | ≥ 1，≤ 100000 | 利息：过关时每持有这么多银两 +1 |
| `interest_max` | 整数 |  | `3` | ≥ 0，≤ 100000 | 利息上限 |
| `shop_slots` | 整数 |  | `3` | ≥ 1，≤ 10 | 商店一次刷出几个侠客 |
| `manual_slots` | 整数 |  | `1` | ≥ 0，≤ 10 | 商店一次刷出几本秘籍 |
| `refresh_cost` | 整数 |  | `2` | ≥ 0，≤ 1000 | 刷新商店的价钱；每关开始自动免费刷新一次 |
| `hero_cost` | 数字列表 |  | `[]` | 正好 5 项 | 1～5 星侠客的价钱 |
| `reward_choices` | 整数 |  | `3` | ≥ 1，≤ 10 | 关卡奖励几选一 |
| `xp_cost` | 整数 |  | `4` | ≥ 0，≤ 1000 | 买一次门派经验的价钱 |
| `xp_amount` | 整数 |  | `4` | ≥ 1，≤ 1000 | 买一次得多少经验 |
| `xp_per_stage` | 整数 |  | `2` | ≥ 0，≤ 1000 | 每通过一关自动得多少经验 |
| `squad_size` | 整数 |  | `5` | ≥ 1，≤ 50 | 弟子一队几个人 |
| `squad_refund` | 整数 |  | `1` | ≥ 0，≤ 1000 | 解散一队弟子返还的银两 |
| `levels` | 对象列表 | 是 |  | ≥ 1，≤ 50 项 | 门派等级，从 1 级开始 |
| `levels[].unit_cap` | 整数 | 是 |  | ≥ 1，≤ 1000 | 上阵上限（侠客 + 弟子） |
| `levels[].xp` | 整数 | 是 |  | ≥ 0，≤ 100000 | 升到这一级需要的累计经验，第 1 级写 0 |
| `levels[].star_odds` | 数字列表 | 是 |  | 正好 5 项 | 商店刷出 1～5 星侠客的概率（按比例算，不要求加起来是 100） |

完整例子见 `mods/base/data/economy.json`。
