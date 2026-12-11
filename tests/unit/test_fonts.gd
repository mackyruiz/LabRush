extends GutTest

## The UI is set in Inter (body, bold, tabular) with a tiny symbol fallback. Every character the
## game can print must exist in those fonts, so nothing falls back to a system font (absent on
## the web build) or draws as an empty box, and no control may resolve to Godot's own font.

const QaScript = preload("res://scripts/app/qa.gd")
const MIN_FONT_SIZE := 16
## Dev tooling that deliberately prints look-alike characters to inspect them.
const EXCLUDED_SCRIPTS := ["res://scripts/app/qa.gd"]
## Every UI class the game or a player can bring on screen, probed for its effective font.
const PROBED_CONTROLS := ["Label", "Button", "LinkButton", "CheckButton", "CheckBox", "LineEdit", "TextEdit", "RichTextLabel", "OptionButton", "MenuButton", "PopupMenu", "ItemList", "TabBar", "ProgressBar", "SpinBox", "ColorPickerButton", "Tree"]

func _script_files(dir: String = "res://scripts") -> Array[String]:
	var found: Array[String] = []
	for file in DirAccess.get_files_at(dir):
		var path := dir.path_join(file)
		if file.ends_with(".gd") and not path in EXCLUDED_SCRIPTS:
			found.append(path)
	for sub in DirAccess.get_directories_at(dir):
		found.append_array(_script_files(dir.path_join(sub)))
	return found

## Collects every character of every String inside a constant (nested arrays and dictionaries too).
func _collect(value: Variant, into: Dictionary, origin: String) -> void:
	if value is String or value is StringName:
		for ch in String(value):
			into[ch] = into.get(ch, origin)
	elif value is Array or value is PackedStringArray:
		for item in value:
			_collect(item, into, origin)
	elif value is Dictionary:
		for key in value:
			_collect(key, into, origin)
			_collect(value[key], into, origin)

func _missing(chars: Dictionary, fonts: Array) -> Dictionary:
	var missing := {}
	for ch in chars:
		var code: int = ch.unicode_at(0)
		if code <= 0x20 or code == 0x7f or code == 0xa0:
			continue
		for font in fonts:
			if not font.has_char(code):
				missing["%s U+%04X" % [ch, code]] = chars[ch]
	return missing

func test_every_character_in_the_scripts_exists_in_the_fonts() -> void:
	var chars := {}
	for path in _script_files():
		for ch in FileAccess.get_file_as_string(path):
			chars[ch] = chars.get(ch, path)
	assert_eq(_missing(chars, [Fonts.regular(), Fonts.bold(), Fonts.tabular()]), {}, "characters the fonts cannot draw (character: first script)")

func test_every_string_in_the_content_classes_exists_in_the_fonts() -> void:
	var chars := {}
	for script in [Copy, Quiz, LawCards, Shift01, TestDefs, Rules, Scoring, PlacementRules]:
		var constants: Dictionary = script.get_script_constant_map()
		for name in constants:
			_collect(constants[name], chars, "%s.%s" % [script.get_global_name(), name])
	assert_gt(chars.size(), 60, "the content really was collected")
	assert_eq(_missing(chars, [Fonts.regular(), Fonts.bold(), Fonts.tabular()]), {}, "content characters the fonts cannot draw (character: where)")

func test_the_unicode_characters_in_use_are_the_ones_the_fonts_were_checked_for() -> void:
	# The characters that actually reach the screen and must be right in every font and style.
	var needed := "µ±×°·–—•…→≤≥§²¹⁹✓✕⟳★☆"
	for font in [Fonts.regular(), Fonts.bold(), Fonts.tabular()]:
		for ch in needed:
			assert_true(font.has_char(ch.unicode_at(0)), "%s U+%04X in %s" % [ch, ch.unicode_at(0), font.get_font_name()])
	# The micro sign (U+00B5) is what the lab text uses; Greek mu (U+03BC) must not slip in.
	for path in _script_files():
		assert_false(FileAccess.get_file_as_string(path).contains("\u03bc"), "%s uses Greek mu instead of the micro sign" % path)

func test_every_text_that_reaches_the_screen_can_be_drawn() -> void:
	var game = get_tree().root.get_node("Game")
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	add_child_autofree(main)
	await get_tree().process_frame
	game.ui.enter_lab()
	var driver = QaScript.Driver.new(game)
	var seen := {}
	var scan := func(origin: String) -> void:
		await get_tree().process_frame
		_scan_texts(get_tree().root, seen, origin)
	for tab in Copy.JOURNAL_TABS:
		game.ui.open_journal(tab["id"])
		await scan.call("journal " + tab["id"])
		game.ui.close_all()
	game.ui.open_pause()
	await scan.call("pause")
	game.ui.close_all()
	game.ui.open_settings()
	await scan.call("settings")
	game.ui.close_all()
	for id in Copy.HELP:
		game.ui.toast(Copy.HELP[id], "info", 100)
	await scan.call("help toasts")
	await driver.use_station("qc")
	await scan.call("qc panel")
	game.ui.close_all()
	await driver.complete_qc()
	await driver.receive()
	await driver.place_rack()
	await driver.scan("SPC-1001A")
	await scan.call("accession panel")
	game.ui.close_all()
	game.ui.show_title()
	await scan.call("title")
	game.ui.show_intro()
	await scan.call("intro")
	assert_gt(seen.size(), 80, "a good variety of characters was on screen")
	assert_eq(seen.get("_missing", {}), {}, "on-screen characters with no glyph (character: where)")

## Walks the tree for every control and label, checking each character against the font that
## control or Label3D really draws with.
func _scan_texts(node: Node, seen: Dictionary, origin: String) -> void:
	var texts: Array[String] = []
	var font: Font = null
	if node is Label3D:
		texts.append(node.text)
		font = node.font
	elif node is RichTextLabel:
		texts.append(node.get_parsed_text())
		font = node.get_theme_font("normal_font")
	elif node is LineEdit:
		texts.append_array([node.text, node.placeholder_text])
		font = node.get_theme_font("font")
	elif node is Label or node is Button:
		texts.append(node.text)
		font = node.get_theme_font("font")
	if node is Control:
		texts.append(node.tooltip_text)
	if font != null:
		for text in texts:
			var chars := {}
			for ch in text:
				chars[ch] = "%s: %s" % [origin, node.get_path()]
				seen[ch] = true
			var missing := _missing(chars, [font])
			if not missing.is_empty():
				seen["_missing"] = seen.get("_missing", {})
				seen["_missing"].merge(missing)
	for child in node.get_children():
		_scan_texts(child, seen, origin)

func test_the_ui_theme_uses_the_bundled_fonts_at_readable_sizes() -> void:
	var theme := ThemeBuilder.build()
	assert_eq(theme.default_font, Fonts.regular())
	assert_eq(theme.get_font("font", "Button"), Fonts.bold())
	assert_eq(theme.get_font("font", "Heading"), Fonts.bold())
	assert_eq(theme.get_font("font", "Label"), Fonts.regular())
	assert_eq(theme.get_font("font", "Numeric"), Fonts.tabular())
	assert_gte(theme.default_font_size, 18, "body text is at least 18 px")
	for type_name in ["Label", "Button", "Heading", "Muted", "RichTextLabel", "TooltipLabel"]:
		var key := "normal_font_size" if type_name == "RichTextLabel" else "font_size"
		assert_gte(theme.get_font_size(key, type_name), MIN_FONT_SIZE, "%s font size" % type_name)
	assert_gt(theme.get_constant("line_spacing", "Label"), 0, "labels have extra line spacing")

func _is_inter(font: Font) -> bool:
	if font is FontVariation:
		return _is_inter(font.base_font)
	return font != null and font.get_font_name() == "Inter"

func test_no_control_can_resolve_to_a_font_other_than_inter() -> void:
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	add_child_autofree(main)
	await get_tree().process_frame
	var host: Control = get_tree().root.get_node("Game").ui.root
	assert_not_null(get_tree().root.theme, "the theme is installed on the window, so popups get it")
	assert_true(_is_inter(ThemeDB.fallback_font), "the engine's last-resort font is Inter")
	for type_name in PROBED_CONTROLS:
		var probe = ClassDB.instantiate(type_name)
		host.add_child(probe)
		assert_true(_is_inter(probe.get_theme_font("font")), "%s resolves to Inter" % type_name)
		if type_name == "RichTextLabel":
			assert_true(_is_inter(probe.get_theme_font("normal_font")), "RichTextLabel normal font")
			assert_true(_is_inter(probe.get_theme_font("bold_font")), "RichTextLabel bold font")
		probe.queue_free()
	# Tooltips are popups: they take their font from the theme of the window.
	assert_true(_is_inter(get_tree().root.get_theme_font("font", "TooltipLabel")), "tooltip text is Inter")
	assert_true(_is_inter(get_tree().root.get_theme_font("title_font", "Window")), "window titles are Inter")
	# Everything actually on screen, in the UI and the world.
	var stray: Array[String] = []
	for node in host.find_children("*", "", true, false) + main.find_children("*", "", true, false):
		var font: Font = null
		if node is Label3D:
			font = node.font
		elif node is Label or node is Button or node is LineEdit:
			font = node.get_theme_font("font")
		if font != null and not _is_inter(font):
			stray.append(str(node.get_path()))
	assert_eq(stray, [], "nodes drawing with a font other than Inter")

func test_the_fonts_are_the_bundled_files_not_the_system_font() -> void:
	assert_eq(Fonts.regular().get_font_name(), "Inter")
	assert_eq(Fonts.bold().get_font_name(), "Inter")
	assert_false(Fonts.REGULAR_FILE.allow_system_fallback, "no system font substitution")
	assert_false(Fonts.BOLD_FILE.allow_system_fallback, "no system font substitution")
	assert_false(Fonts.SYMBOLS_FILE.allow_system_fallback, "no system font substitution")
	assert_eq(ProjectSettings.get_setting("gui/theme/custom_font"), "res://assets/fonts/Inter-Regular.ttf", "the project default font is Inter")

func test_every_ui_text_size_override_in_the_scripts_is_readable() -> void:
	var pattern := RegEx.create_from_string("(?:UiBits\\.text\\([^\\n]*,\\s*|font_size\", )(\\d+)\\)")
	var too_small: Array[String] = []
	for path in _script_files("res://scripts/ui"):
		var source := FileAccess.get_file_as_string(path)
		for match in pattern.search_all(source):
			if int(match.get_string(1)) < MIN_FONT_SIZE:
				too_small.append("%s: %s" % [path, match.get_string()])
	assert_eq(too_small, [], "no UI text below %d px" % MIN_FONT_SIZE)

func test_text_in_the_world_is_drawn_with_the_bundled_font_and_mipmaps() -> void:
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	add_child_autofree(main)
	await get_tree().process_frame
	var labels := main.find_children("*", "Label3D", true, false)
	assert_gt(labels.size(), 20, "the lab has signs, screens and slot numbers")
	for label in labels:
		assert_eq(label.font, Fonts.bold(), "%s uses the bundled font" % label.text.left(20))
		assert_eq(label.texture_filter, BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC)
		assert_lte(label.font_size, Fonts.LABEL3D_MAX_FONT_SIZE)
		assert_gte(label.font_size, 48, "%s is rasterised at least 48 px tall, so it stays sharp up close" % label.text.left(20))

func test_station_signs_are_large_and_outlined_for_reading_at_a_distance() -> void:
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	add_child_autofree(main)
	await get_tree().process_frame
	var world = get_tree().root.get_node("Game").world
	for id in ["centrifuge", "qc", "report"]:
		var sign_label: Label3D = world.stations[id].sign_label
		var glyph_height := sign_label.font_size * sign_label.pixel_size
		assert_gte(glyph_height, 0.15, "%s sign letters are at least 15 cm tall" % id)
		assert_gt(sign_label.outline_size, 0)

func test_label3d_rasterisation_is_scaled_up_within_the_engine_limit() -> void:
	var label := Label3D.new()
	autofree(label)
	Fonts.style_label3d(label, 28, 0.0014)
	assert_eq(label.font_size, 28 * Fonts.WORLD_SCALE, "small text is rasterised WORLD_SCALE times larger")
	assert_almost_eq(label.font_size * label.pixel_size, 28 * 0.0014, 0.00001, "and keeps its on-screen size")
	Fonts.style_label3d(label, 48, 0.004)
	assert_lte(label.font_size, Fonts.LABEL3D_MAX_FONT_SIZE, "large text stops at the engine's limit")
	assert_almost_eq(label.font_size * label.pixel_size, 48 * 0.004, 0.00001)
	Fonts.set_label3d_outline(label, 10)
	assert_eq(label.outline_size, 10 * int(label.get_meta("raster_scale")), "outlines scale with the raster size")

func test_display_settings_keep_text_and_3d_sharp_on_high_resolution_screens() -> void:
	assert_true(ProjectSettings.get_setting("display/window/dpi/allow_hidpi"), "HiDPI on: no browser or compositor upscaling")
	assert_eq(ProjectSettings.get_setting("display/window/stretch/mode"), "canvas_items", "text is re-rasterised at the window's scale")
	assert_ne(ProjectSettings.get_setting("display/window/stretch/scale_mode"), "integer", "no integer snapping of the scale")
	assert_eq(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter"), 1, "linear, never nearest")
	assert_gte(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d"), 2, "3D edges are anti-aliased (4x MSAA)")
	assert_gte(ProjectSettings.get_setting("rendering/textures/default_filters/anisotropic_filtering_level"), 3, "anisotropic filtering for oblique text")
	assert_eq(ProjectSettings.get_setting("rendering/scaling_3d/scale", 1.0), 1.0, "the 3D view is rendered at full resolution")
	for key in ["gui/theme/default_font_antialiasing", "gui/theme/default_font_subpixel_positioning"]:
		assert_ne(ProjectSettings.get_setting(key), 0, "%s is not disabled" % key)
