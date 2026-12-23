class_name UnitTile
extends CardTile

## 一个单位的小卡片：棋子图案 + 名字 + 一行小字。商店、奖励、名册、敌情都用它。
## 鼠标停在上面发 hovered（离开时发 null），点和拖见 PressTile。

signal hovered(d: UnitDef)

var def: UnitDef


func _init(d: UnitDef, texture: Texture2D, note: String, icon_size: float = 34.0, min_width: float = 0.0) -> void:
	def = d
	super(UiKit.icon(texture, icon_size), d.name, UiKit.star_color(d.star) if d.star > 0 else UiKit.PAPER, note, min_width)
	mouse_entered.connect(func() -> void: hovered.emit(def))
	mouse_exited.connect(func() -> void: hovered.emit(null))
	# 学了秘籍的侠客，图标右下角压一个秘籍的字
	if d.manual_def != null:
		var badge: Control = ManualTile.seal(d.manual_def, 17.0)
		badge.position = Vector2(icon_size - 13.0, icon_size - 13.0)
		_icon.add_child(badge)
