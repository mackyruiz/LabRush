class_name Fonts
extends RefCounted
## The game's typefaces. Inter (SIL OFL) for every piece of text, drawn by the engine as a normal
## anti-aliased, lightly hinted vector font. A tiny DejaVu Sans subset supplies the few symbols
## Inter lacks, so they look the same on every platform, the web build included.

const REGULAR_FILE: FontFile = preload("res://assets/fonts/Inter-Regular.ttf")
const BOLD_FILE: FontFile = preload("res://assets/fonts/Inter-Bold.ttf")
const SYMBOLS_FILE: FontFile = preload("res://assets/fonts/dejavu-sans-symbols-subset.ttf")

## Label3D text is a texture, rasterised at a fixed pixel size. It is made this many times larger
## than its design size so that it stays sharp when a label fills many screen pixels (close up,
## or on a 1440p / 4K display); the GPU's mipmaps and anisotropic filter smooth it back down far
## away and at oblique angles.
const WORLD_SCALE := 4
## Label3D accepts glyph sizes only up to this many pixels.
const LABEL3D_MAX_FONT_SIZE := 127

static var _cache := {}

## Body text: UI labels, panels, prompts.
static func regular() -> Font:
	return _font("regular", REGULAR_FILE)

## Headings, buttons, emphasis, and text on signs, screens and labels in the 3D world.
static func bold() -> Font:
	return _font("bold", BOLD_FILE)

## Body text with tabular figures (every digit the same width), for columns of lab results.
static func tabular() -> Font:
	if not _cache.has("tabular"):
		var font := FontVariation.new()
		font.base_font = regular()
		font.opentype_features = {"tnum": 1}
		_cache["tabular"] = font
	return _cache["tabular"]

static func _font(key: String, source: FontFile) -> Font:
	if _cache.has(key):
		return _cache[key]
	var font: FontFile = source.duplicate()
	font.fallbacks = [SYMBOLS_FILE]
	_cache[key] = font
	return font

## Sets up a Label3D whose text is `font_size` px tall by design and `pixel_size` metres per design
## pixel (so a glyph is about font_size * pixel_size metres), rasterised WORLD_SCALE times larger
## where Label3D's size limit allows. `outline` is in design pixels; the default is 25% of the text
## size: enough dark edge for white text to read on any background, thin enough to leave the gaps
## between letters open (35% and more clots small text into a blur).
static func style_label3d(label: Label3D, font_size: int, pixel_size: float, outline := -1) -> void:
	var scale := clampi(LABEL3D_MAX_FONT_SIZE / maxi(font_size, 1), 1, WORLD_SCALE)
	if outline < 0:
		outline = maxi(1, roundi(font_size * 0.25))
	label.set_meta("raster_scale", scale)
	label.font = bold()
	label.font_size = font_size * scale
	label.pixel_size = pixel_size / scale
	label.outline_size = outline * scale
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

## Changes a styled Label3D's outline, in design pixels.
static func set_label3d_outline(label: Label3D, outline: int) -> void:
	label.outline_size = outline * int(label.get_meta("raster_scale", 1))
