class_name ModManifest
extends GameDef

## 每个 Mod 文件夹里的 mod.json。

var name: String = ""
var version: String = "0.0.0"
## 越小越先加载；同 id 的数据后加载的覆盖先加载的
var load_order: int = 100
var depends: Array = []
var description: String = ""
var author: String = ""
