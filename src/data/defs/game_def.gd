class_name GameDef
extends RefCounted

## 所有数据对象的基类：记下它来自哪个 Mod、哪个文件、第几条，报错和覆盖说明要用。
## 字段由 DataRegistry 里的声明解析填好，子类只负责 finish() 里的跨字段、跨数据检查和连接。

var id: String = ""
var source_mod: String = ""
var source_file: String = ""
var source_index: int = -1
## 被哪个 Mod 的同 id 记录覆盖掉了旧版本（没被覆盖为空）
var overrode_mod: String = ""


## 所有记录都解析完、引用都检查过以后，按 DataRegistry 的顺序依次调用：
## 做跨字段、跨数据的检查，并把引用的 id 换成对象。报错用 ctx.error(字段路径, 说明)。
func finish(_data: GameData, _ctx: LoadContext) -> void:
	pass
