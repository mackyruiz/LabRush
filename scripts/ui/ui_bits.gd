class_name UiBits extends RefCounted

static func text(value: String, variant := "", size := 0) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.theme_type_variation = variant
	if size > 0:
		label.add_theme_font_size_override("font_size", size)
	return label

static func button(value: String, action: Callable, variant := "BtnGhost") -> Button:
	var b := Button.new()
	b.text = value
	b.theme_type_variation = variant
	var state: Array = [b, action]
	b.pressed.connect(func():
		if is_instance_valid(state[0]) and state[1] is Callable and state[1].is_valid():
			Game.sfx("click")
			state[1].call())
	return b

static func column() -> VBoxContainer:
	var c := VBoxContainer.new()
	c.add_theme_constant_override("separation", 12)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c

static func row() -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 10)
	return r

static func card(title: String, value: String) -> PanelContainer:
	var p := PanelContainer.new()
	var c := column()
	p.add_child(c)
	c.add_child(text(title, "Heading"))
	c.add_child(text(value))
	return p

static func clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

static func link(url: String) -> LinkButton:
	var b := LinkButton.new()
	b.text = url.trim_prefix("https://").trim_prefix("http://").get_slice("/", 0)
	b.tooltip_text = url
	b.pressed.connect(func(): OS.shell_open(url))
	return b