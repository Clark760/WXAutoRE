extends Node

## 程序入口。平时进正式游戏；命令行带 --scenario 或 --bench 时进演示 / 窗口压测（见 battle_demo.gd），
## 带 --tour=文件夹 时自动把界面走一遍并截图（见 src/dev/ui_tour.gd）。


func _ready() -> void:
	var tour: String = ""
	var part: int = 1
	var demo: bool = false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scenario=") or arg == "--bench":
			demo = true
		elif arg.begins_with("--tour="):
			tour = arg.substr(7)
		elif arg.begins_with("--part="):
			part = int(arg.substr(7))
	if demo:
		add_child(load("res://src/app/battle_demo.gd").new())
		return
	var game := Game.new()
	add_child(game)
	if tour != "":
		var t: Node = load("res://src/dev/ui_tour.gd").new()
		t.set("game", game)
		t.set("folder", tour)
		t.set("part", part)
		add_child(t)
