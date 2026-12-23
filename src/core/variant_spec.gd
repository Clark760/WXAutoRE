class_name VariantSpec
extends RefCounted

## 一个触发器 / 选择器 / 条件 / 效果的登记：数据里写的名字、代码里的编号、中文说明、参数、示例。

var name: String = ""
var code: int = 0
var description: String = ""
var fields: Array = []
## 一段能直接用的示例（测试会真的拿去解析，写错了测试不过）
var example: Dictionary = {}
