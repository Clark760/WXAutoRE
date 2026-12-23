class_name MainMenu
extends Control

## 主界面：选章节开局、看加载了哪些 Mod。数据有错时把错误全部列出来。

signal start_requested(chapter: ChapterDef, seed_value: int)

var _seed: LineEdit


func _init(data: GameData) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = UiKit.INK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var v: VBoxContainer = UiKit.vbox(16)
	v.custom_minimum_size = Vector2(620, 0)
	center.add_child(v)
	var title: Label = UiKit.label("武侠自走棋", 54, UiKit.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var sub: Label = UiKit.label("请侠客、招弟子、排兵布阵，一个敌人也别放进城门", 17, UiKit.DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	if data.fatal:
		v.add_child(UiKit.label("本体数据有错，无法开始游戏。共 %d 处：\n%s" % [
			data.problems.size(), "\n".join(data.problem_lines().slice(0, 25))], 14, UiKit.RED, true))
		return
	for c: ChapterDef in data.sorted("chapters"):
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL_LIGHT, 8, 16, UiKit.LINE))
		var row: HBoxContainer = UiKit.hbox(14)
		var text: VBoxContainer = UiKit.vbox(3)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.add_child(UiKit.label(c.name, 22))
		text.add_child(UiKit.label(c.description, 14, UiKit.DIM, true))
		row.add_child(text)
		var b: Button = UiKit.primary("开始", func() -> void: start_requested.emit(c, _pick_seed()), 20)
		b.custom_minimum_size = Vector2(120, 46)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
		card.add_child(row)
		v.add_child(card)
	var seed_row: HBoxContainer = UiKit.hbox()
	seed_row.add_child(UiKit.label("种子（留空就随机；填同一个数字，商店和战斗都一样）", 13, UiKit.DIM))
	_seed = LineEdit.new()
	_seed.custom_minimum_size = Vector2(130, 0)
	_seed.max_length = 9
	seed_row.add_child(_seed)
	v.add_child(seed_row)
	v.add_child(UiKit.label(_mods_text(data), 13, UiKit.DIM, true))
	v.add_child(UiKit.button("退出", func() -> void: get_tree().quit(), 14))


func _pick_seed() -> int:
	return absi(int(_seed.text)) if _seed.text.is_valid_int() else randi_range(1, 999999)


## 已加载的 Mod，以及被禁用的 Mod 和原因
static func _mods_text(data: GameData) -> String:
	var lines := PackedStringArray()
	for m: ModInfo in data.mods:
		var text: String = ("%s %s" % [m.display_name(), m.manifest.version if m.manifest != null else ""]).strip_edges()
		lines.append("已加载：%s" % text if m.enabled else "%s（%s）" % [text, m.status])
	return "\n".join(lines + data.problem_lines().slice(0, 12))
