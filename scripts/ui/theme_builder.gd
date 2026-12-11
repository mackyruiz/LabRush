class_name ThemeBuilder
extends RefCounted
## Builds the app-wide dark lab Theme in code.

const BG := Color("#0b1220")
const PANEL := Color("#132238")
const BORDER := Color("#2b4a6f")
const FG := Color("#e6f1ff")
const MUTED := Color("#9fb3c8")
const TEAL := Color("#2ec4b6")
const TEAL_SOFT := Color("#5eead4")
const AMBER := Color("#ffb703")
const RED := Color("#ef476f")
const GREEN := Color("#06d6a0")

## Text sizes (px at the 1280x720 design resolution). Nothing in the UI is set below SMALL.
const SIZE_BODY := 20
const SIZE_SMALL := 16
const SIZE_HEADING := 30
const LINE_SPACING := 4


static func _box(fill: Color, border: Color, bw := 2, radius := 6, pad := 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad + 4
	sb.content_margin_right = pad + 4
	sb.content_margin_top = pad - 2
	sb.content_margin_bottom = pad - 2
	return sb


## Button boxes keep content height >= MIN_BUTTON_H via vertical margins.
const MIN_BUTTON_H := 44


static func _bbox(fill: Color, border: Color, bw := 2) -> StyleBoxFlat:
	var sb := _box(fill, border, bw)
	var padding := maxf(0.0, (MIN_BUTTON_H - Fonts.bold().get_height(SIZE_BODY)) * 0.5)
	sb.content_margin_top = padding
	sb.content_margin_bottom = padding
	return sb


static func _button_variant(t: Theme, name: String, fill: Color, border: Color, text: Color) -> void:
	if name != "Button":
		t.set_type_variation(name, &"Button")
	t.set_stylebox("normal", name, _bbox(fill, border))
	t.set_stylebox("hover", name, _bbox(fill.lightened(0.15), border.lightened(0.25)))
	t.set_stylebox("pressed", name, _bbox(fill.darkened(0.2), border))
	t.set_stylebox("disabled", name, _bbox(fill.darkened(0.35), border.darkened(0.4)))
	var focus := _bbox(Color(0, 0, 0, 0), TEAL_SOFT, 3)
	t.set_stylebox("focus", name, focus)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(c, name, text)
	t.set_color("font_disabled_color", name, text.darkened(0.5))


## The theme for the whole game, installed on the window itself so popups (tooltips, menus) get
## it too, and as the engine's last-resort font so no control can fall back to Godot's own.
static func install(window: Window) -> Theme:
	var t := build()
	window.theme = t
	ThemeDB.fallback_font = Fonts.regular()
	ThemeDB.fallback_font_size = SIZE_BODY
	return t


static func build() -> Theme:
	var t := Theme.new()
	var body: Font = Fonts.regular()
	var strong: Font = Fonts.bold()
	t.default_font = body
	t.default_font_size = SIZE_BODY

	# Buttons
	t.set_font("font", "Button", strong)
	t.set_font_size("font_size", "Button", SIZE_BODY)
	_button_variant(t, "Button", PANEL, BORDER, FG)
	_button_variant(t, "BtnPrimary", TEAL, TEAL.darkened(0.2), Color("#04222b"))
	_button_variant(t, "BtnGhost", PANEL, BORDER, FG)
	_button_variant(t, "BtnDanger", Color("#4a1524"), RED, Color("#ffd9e2"))
	_button_variant(t, "BtnAmber", Color("#4a3405"), AMBER, Color("#fff3d1"))
	t.set_constant("h_separation", "Button", 8)

	# Panels
	t.set_stylebox("panel", "PanelContainer", _box(PANEL, BORDER, 2, 6, 12))
	t.set_stylebox("panel", "Panel", _box(PANEL, BORDER, 2, 6, 12))

	# Labels
	t.set_font("font", "Label", body)
	t.set_font_size("font_size", "Label", SIZE_BODY)
	t.set_color("font_color", "Label", FG)
	t.set_constant("line_spacing", "Label", LINE_SPACING)
	t.set_type_variation("Heading", &"Label")
	t.set_font("font", "Heading", strong)
	t.set_font_size("font_size", "Heading", SIZE_HEADING)
	t.set_color("font_color", "Heading", TEAL_SOFT)
	t.set_type_variation("Muted", &"Label")
	t.set_font_size("font_size", "Muted", 17)
	t.set_color("font_color", "Muted", MUTED)
	# Columns of lab results: tabular figures so digits line up.
	t.set_type_variation("Numeric", &"Label")
	t.set_font("font", "Numeric", Fonts.tabular())
	t.set_font("font", "TooltipLabel", body)
	t.set_font_size("font_size", "TooltipLabel", SIZE_SMALL + 2)
	t.set_font("font", "RichTextLabel", body)
	t.set_font("bold_font", "RichTextLabel", strong)
	t.set_font_size("normal_font_size", "RichTextLabel", SIZE_BODY)
	t.set_constant("line_separation", "RichTextLabel", LINE_SPACING)
	t.set_color("default_color", "RichTextLabel", FG)

	# HSlider
	var track := _box(BG, BORDER, 1, 4, 3)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", _box(TEAL, TEAL, 0, 4, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", _box(TEAL_SOFT, TEAL_SOFT, 0, 4, 3))

	# CheckButton
	t.set_color("font_color", "CheckButton", FG)
	t.set_color("font_hover_color", "CheckButton", TEAL_SOFT)
	t.set_color("font_pressed_color", "CheckButton", FG)
	for s in ["normal", "hover", "pressed", "disabled"]:
		t.set_stylebox(s, "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("focus", "CheckButton", _box(Color(0, 0, 0, 0), TEAL_SOFT, 2))

	# LineEdit
	t.set_stylebox("normal", "LineEdit", _box(BG, BORDER))
	t.set_stylebox("focus", "LineEdit", _box(BG, TEAL))
	t.set_stylebox("read_only", "LineEdit", _box(BG.darkened(0.2), BORDER.darkened(0.3)))
	t.set_color("font_color", "LineEdit", FG)
	t.set_color("caret_color", "LineEdit", TEAL_SOFT)
	t.set_color("font_placeholder_color", "LineEdit", MUTED)

	# Metric bars
	t.set_stylebox("background", "ProgressBar", _box(BG, BORDER, 2, 6, 2))
	t.set_stylebox("fill", "ProgressBar", _box(TEAL, TEAL, 0, 6, 2))
	t.set_color("font_color", "ProgressBar", FG)

	# ScrollContainer
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	var grab := _box(BORDER, BORDER, 0, 4, 2)
	t.set_stylebox("scroll", "VScrollBar", _box(BG, BG, 0, 4, 2))
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", _box(TEAL, TEAL, 0, 4, 2))
	t.set_stylebox("grabber_pressed", "VScrollBar", _box(TEAL_SOFT, TEAL_SOFT, 0, 4, 2))

	return t
