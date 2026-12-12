class_name LabPc
extends Node3D
## A lab workstation: monitor, thin client, keyboard and mouse. The monitor's screen is the
## texture of its own SubViewport, so a station panel can run on it and the monitor keeps the
## last frame once the player steps away.

const SCREEN_SIZE := Vector2(0.47, 0.29375)  # 16:10, metres
const VIEWPORT_SIZE := Vector2i(1152, 720)  # 16:10, pixels
const TASKBAR_HEIGHT := 36
const FILL := 0.94  # share of the view the screen fills when zoomed
const MONITOR_TILT := deg_to_rad(-6.0)  # top leans away from the user

var viewport: SubViewport
var panel_host: Control
var screen: MeshInstance3D

var _title := ""
var _user := ""
var _monitor := Vector3.ZERO
var _keyboard := Vector3.ZERO
var _mouse := Vector3.ZERO
var _client := Vector3.ZERO
var _uses := 0


static func create(title: String, user: String, monitor: Vector3, keyboard: Vector3, mouse: Vector3, client: Vector3) -> LabPc:
	var pc := LabPc.new()
	pc.name = "LabPc"
	pc._title = title
	pc._user = user
	pc._monitor = monitor
	pc._keyboard = keyboard
	pc._mouse = mouse
	pc._client = client
	return pc


func _ready() -> void:
	var dark := MeshKit.material(Color("2b3038"), 0.5)
	var bezel := MeshKit.material(Color("15191e"), 0.45)
	var keycap := MeshKit.material(Color("3a4048"), 0.6)
	var case_mat := MeshKit.material(Color("d5dae0"), 0.5)
	var pad := MeshKit.material(Color("1d2733"), 0.8)
	var led := MeshKit.material(Color("3aa0ff"))
	led.emission_enabled = true
	led.emission = Color("3aa0ff")
	_build_monitor(dark, bezel, led)
	_build_client(dark, bezel, case_mat, led)
	_build_keyboard(dark, keycap)
	_build_mouse(dark, bezel, pad)
	_build_screen()
	Game.shift_reset.connect(show_idle)


func _anchor(pos: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = pos
	add_child(node)
	return node


func _box(parent: Node3D, size: Vector3, radius: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	return MeshKit.part(parent, MeshKit.rounded_box(size, radius), pos, mat)


func _build_monitor(dark: Material, bezel: Material, led: Material) -> void:
	var root := _anchor(_monitor)
	_box(root, Vector3(0.24, 0.012, 0.17), 0.005, Vector3(0, 0.006, 0), dark)
	_box(root, Vector3(0.06, 0.20, 0.025), 0.008, Vector3(0, 0.11, -0.045), dark)
	var head := Node3D.new()
	head.position = Vector3(0, 0.30, -0.02)
	head.rotation.x = MONITOR_TILT
	root.add_child(head)
	_box(head, Vector3(0.50, 0.32, 0.026), 0.006, Vector3.ZERO, bezel)
	_box(head, Vector3(0.28, 0.17, 0.03), 0.01, Vector3(0, -0.01, -0.024), dark)
	_box(head, Vector3(0.006, 0.003, 0.002), 0.0005, Vector3(0.22, -0.150, 0.0135), led)
	screen = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = SCREEN_SIZE
	screen.mesh = quad
	screen.position = Vector3(0, 0.006, 0.0135)
	head.add_child(screen)


func _build_client(dark: Material, bezel: Material, case_mat: Material, led: Material) -> void:
	var root := _anchor(_client)
	_box(root, Vector3(0.08, 0.01, 0.14), 0.004, Vector3(0, 0.005, 0), dark)
	_box(root, Vector3(0.035, 0.20, 0.15), 0.006, Vector3(0, 0.11, 0), case_mat)
	var button := MeshKit.part(root, MeshKit.cylinder(0.006, 0.003), Vector3(0, 0.19, 0.0765), led)
	button.rotation.x = PI / 2
	_box(root, Vector3(0.012, 0.005, 0.002), 0.0005, Vector3(0, 0.16, 0.0755), bezel)
	_box(root, Vector3(0.012, 0.005, 0.002), 0.0005, Vector3(0, 0.15, 0.0755), bezel)


func _build_keyboard(dark: Material, keycap: Material) -> void:
	var root := _anchor(_keyboard)
	_box(root, Vector3(0.44, 0.02, 0.15), 0.006, Vector3(0, 0.01, 0), dark)
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = MeshKit.rounded_box(Vector3(0.0165, 0.008, 0.0165), 0.003)
	multi.instance_count = 5 * 14 + 5 * 4
	var i := 0
	for r in 5:
		for c in 14:
			multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(-0.19 + c * 0.019, 0.024, -0.05 + r * 0.019)))
			i += 1
	for r in 5:
		for c in 4:
			multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0.105 + c * 0.019, 0.024, -0.05 + r * 0.019)))
			i += 1
	var keys := MultiMeshInstance3D.new()
	keys.multimesh = multi
	keys.material_override = keycap
	root.add_child(keys)
	_box(root, Vector3(0.11, 0.008, 0.0165), 0.003, Vector3(-0.067, 0.024, 0.047), keycap)


func _build_mouse(dark: Material, bezel: Material, pad: Material) -> void:
	var root := _anchor(_mouse)
	_box(root, Vector3(0.15, 0.003, 0.18), 0.0015, Vector3(0, 0.0015, 0), pad)
	_box(root, Vector3(0.06, 0.03, 0.10), 0.014, Vector3(0, 0.018, 0), dark)
	var wheel := MeshKit.part(root, MeshKit.cylinder(0.006, 0.006), Vector3(0, 0.033, -0.025), bezel)
	wheel.rotation.z = PI / 2


func _build_screen() -> void:
	viewport = SubViewport.new()
	viewport.size = VIEWPORT_SIZE
	viewport.transparent_bg = false
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)

	var desktop := Control.new()
	desktop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# A theme set on the window does not propagate into a SubViewport.
	var window := get_window()
	desktop.theme = window.theme if window != null and window.theme != null else ThemeBuilder.build()
	viewport.add_child(desktop)

	var wallpaper := ColorRect.new()
	wallpaper.color = Color("0d2436")
	wallpaper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wallpaper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desktop.add_child(wallpaper)

	var taskbar := ColorRect.new()
	taskbar.color = Color("08131f")
	taskbar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	taskbar.offset_bottom = TASKBAR_HEIGHT
	desktop.add_child(taskbar)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	taskbar.add_child(margin)
	var bar := HBoxContainer.new()
	margin.add_child(bar)
	var name_label := _label("Bay 7 LIS", "Heading", 18)
	var title_label := _label("%s workstation" % _title, "Muted", 16)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var user_label := _label(_user, "", 16)
	user_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	user_label.size_flags_horizontal = Control.SIZE_SHRINK_END
	bar.add_child(name_label)
	bar.add_child(title_label)
	bar.add_child(user_label)

	panel_host = Control.new()
	panel_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel_host.offset_top = TASKBAR_HEIGHT
	panel_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desktop.add_child(panel_host)

	var idle := CenterContainer.new()
	idle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	idle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_host.add_child(idle)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	idle.add_child(column)
	var headline := _label("Bay 7 Clinical Laboratory", "Heading", 40)
	headline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sub := _label("%s workstation · ready" % _title, "Muted", 22)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(headline)
	column.add_child(sub)

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = viewport.get_texture()
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	screen.material_override = material


## UiBits.text turns autowrap on, which collapses a label inside a shrinking container.
func _label(text: String, variant: String, size: int) -> Label:
	var label := UiBits.text(text, variant, size)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	return label


func begin_use() -> void:
	_uses += 1
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS


## Called before the panel is hidden and freed, in the same frame, so the texture keeps the
## last rendered frame: the screen the player was just using.
func end_use() -> void:
	_uses = maxi(0, _uses - 1)
	if _uses == 0:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func show_idle() -> void:
	if _uses == 0:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func zoom_transform(camera: Camera3D) -> Transform3D:
	var t := tan(deg_to_rad(camera.fov) * 0.5)
	var size := camera.get_viewport().get_visible_rect().size
	var aspect := size.x / size.y
	var d := maxf(SCREEN_SIZE.y * 0.5 / FILL / t, SCREEN_SIZE.x * 0.5 / FILL / (t * aspect))
	var centre := screen.global_position
	var normal := screen.global_basis.z.normalized()
	return Transform3D(Basis.IDENTITY, centre + normal * d).looking_at(centre, screen.global_basis.y.normalized())


## The viewport pixel under a point of the main view, or null when it is off the screen.
func to_viewport(view_pos: Vector2, camera: Camera3D) -> Variant:
	var plane := Plane(screen.global_basis.z.normalized(), screen.global_position)
	var hit: Variant = plane.intersects_ray(camera.project_ray_origin(view_pos), camera.project_ray_normal(view_pos))
	if hit == null:
		return null
	var local := screen.to_local(hit)
	var uv := Vector2(local.x / SCREEN_SIZE.x + 0.5, 0.5 - local.y / SCREEN_SIZE.y)
	if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
		return null
	return uv * Vector2(VIEWPORT_SIZE)


func project_to_view(viewport_pos: Vector2, camera: Camera3D) -> Vector2:
	var local := Vector3((viewport_pos.x / VIEWPORT_SIZE.x - 0.5) * SCREEN_SIZE.x, (0.5 - viewport_pos.y / VIEWPORT_SIZE.y) * SCREEN_SIZE.y, 0)
	return camera.unproject_position(screen.to_global(local))
