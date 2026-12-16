@tool
extends MeshInstance3D
## Attach to the black hole MeshInstance3D.
##
## Scene layout (SubViewport and Camera3D are real child nodes of this mesh):
##   BlackHole (MeshInstance3D)   <- this script
##   └── SubViewport
##       └── Camera3D
##
## The script feeds the SubViewport's texture to the shader's scene_texture
## parameter itself, so do NOT assign a ViewportTexture in the Inspector.
## Works in the editor (Godot 4.2+) and in game.
##
## PORTAL CAMERA (optional): to show the view from another camera inside the black circle, add a
## second SubViewport with a Camera3D (anywhere), assign them to Portal Viewport / Portal Camera
## below, and set the material's Portal Mode to one of the "Camera view" options. If you also set
## Portal Target, the portal camera follows your camera so the portal works like a real window
## into that place (use "Camera view (window)"). Without a target the camera stays where you put
## it (use "Camera view (fits the circle)" for a small screen). The picture, 360 image and
## Black modes need no script setup: just assign the textures on the material.

## Visual layer (1-20) the black hole mesh is moved to. The sub camera ignores it.
@export_range(1, 20) var hole_layer: int = 20
## 1.0 = full resolution. Lower values are cheaper but blurrier.
@export_range(0.25, 1.0, 0.05) var resolution_scale: float = 1.0
## Optional. If empty, children named "SubViewport" / "Camera3D" are used.
@export var sub_viewport: SubViewport
@export var sub_camera: Camera3D
## The sub viewport tonemaps its image, then the main view tonemaps the black hole's
## output a second time, which makes the lensed area look brighter than the rest.
## With this on, the sub camera renders linear (no tonemap, glow or color adjustments)
## and the main view applies those once, so the two match.
@export var match_main_tonemap: bool = true

@export_group("Portal Camera")
## SubViewport that renders what the portal shows (a "Camera view" Portal Mode).
@export var portal_viewport: SubViewport
## The Camera3D inside the portal viewport.
@export var portal_camera: Camera3D
## Optional. Where the portal leads. When set, the portal camera copies your camera's position
## and angle relative to this black hole, but placed relative to this node, so you can look
## through the portal into that place with correct perspective. Leave empty to control the
## portal camera yourself.
@export var portal_target: Node3D

var _warned_no_camera: bool = false
var _warned_no_material: bool = false
var _src_env: Environment
var _linear_env: Environment
var _env_dirty: bool = true

var _portal_user_env: Environment
var _portal_src_env: Environment
var _portal_linear_env: Environment
var _portal_env_dirty: bool = true


func _ready() -> void:
	# Run after camera movers so the sub camera never lags a frame behind.
	process_priority = 1000

	if sub_viewport == null:
		sub_viewport = get_node_or_null("SubViewport") as SubViewport
	if sub_camera == null and sub_viewport != null:
		sub_camera = sub_viewport.get_node_or_null("Camera3D") as Camera3D

	if sub_viewport == null or sub_camera == null:
		push_warning("black_hole_viewport.gd: add a SubViewport child with a Camera3D inside it.")
		set_process(false)
		return

	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sub_viewport.transparent_bg = false
	sub_camera.current = true

	if portal_viewport != null and portal_camera != null:
		portal_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		portal_camera.current = true
		_portal_user_env = portal_camera.environment

	_assign_texture()


func _process(_delta: float) -> void:
	# Keep the texture assigned (cheap check, only writes if it changed)
	_assign_texture()

	var cam: Camera3D = _get_main_camera()
	if cam == null:
		if not _warned_no_camera:
			_warned_no_camera = true
			push_warning("black_hole_viewport.gd: no camera found to mirror (editor: %s)." % Engine.is_editor_hint())
		return

	var wanted_layers: int = 1 << (hole_layer - 1)
	if layers != wanted_layers:
		layers = wanted_layers

	# Match the main viewport size
	var main_vp: Viewport = cam.get_viewport()
	var target_size: Vector2i = Vector2i(main_vp.get_visible_rect().size * resolution_scale)
	target_size = target_size.max(Vector2i(2, 2))
	if sub_viewport.size != target_size:
		sub_viewport.size = target_size

	# Mirror the main camera
	sub_camera.global_transform = cam.global_transform
	sub_camera.projection = cam.projection
	sub_camera.fov = cam.fov
	sub_camera.size = cam.size
	sub_camera.near = cam.near
	sub_camera.far = cam.far
	sub_camera.keep_aspect = cam.keep_aspect
	sub_camera.h_offset = cam.h_offset
	sub_camera.v_offset = cam.v_offset
	if match_main_tonemap:
		sub_camera.environment = _get_linear_environment(cam)
		sub_camera.attributes = null
	else:
		sub_camera.environment = cam.environment
		sub_camera.attributes = cam.attributes

	# Everything the main camera sees, except the black hole itself
	sub_camera.cull_mask = cam.cull_mask & ~layers

	_update_portal(cam)


# Keeps the portal camera (if any) in step and gives its picture to the shader
func _update_portal(cam: Camera3D) -> void:
	if portal_viewport == null or portal_camera == null:
		return

	var mat: ShaderMaterial = _find_material()
	if mat != null:
		var tex: ViewportTexture = portal_viewport.get_texture()
		if mat.get_shader_parameter("portal_view") != tex:
			mat.set_shader_parameter("portal_view", tex)

	# The portal camera must not see the black hole itself if it shares the world
	portal_camera.cull_mask = portal_camera.cull_mask & ~layers

	if portal_target != null:
		# Window mode: same size and lens as your camera, placed relative to the target
		var main_vp: Viewport = cam.get_viewport()
		var target_size: Vector2i = Vector2i(main_vp.get_visible_rect().size * resolution_scale)
		target_size = target_size.max(Vector2i(2, 2))
		if portal_viewport.size != target_size:
			portal_viewport.size = target_size

		# Scale is ignored so a big or squashed black hole doesn't distort the view
		var hole_xf: Transform3D = global_transform.orthonormalized()
		var target_xf: Transform3D = portal_target.global_transform.orthonormalized()
		portal_camera.global_transform = target_xf * hole_xf.affine_inverse() * cam.global_transform
		portal_camera.projection = cam.projection
		portal_camera.fov = cam.fov
		portal_camera.size = cam.size
		portal_camera.near = cam.near
		portal_camera.far = cam.far
		portal_camera.keep_aspect = cam.keep_aspect
		portal_camera.h_offset = cam.h_offset
		portal_camera.v_offset = cam.v_offset

	# Same fix as for the main picture: render linear so tonemapping is only applied once
	if match_main_tonemap:
		portal_camera.environment = _get_portal_linear_environment()
		portal_camera.attributes = null


func _get_portal_linear_environment() -> Environment:
	var src: Environment = _portal_user_env
	if src == null:
		var world: World3D = portal_viewport.find_world_3d()
		if world != null:
			src = world.environment
			if src == null:
				src = world.fallback_environment
	if src == null:
		return null

	if src != _portal_src_env:
		if _portal_src_env != null and _portal_src_env.changed.is_connected(_mark_portal_env_dirty):
			_portal_src_env.changed.disconnect(_mark_portal_env_dirty)
		_portal_src_env = src
		_portal_src_env.changed.connect(_mark_portal_env_dirty)
		_portal_env_dirty = true

	if _portal_env_dirty or _portal_linear_env == null:
		_portal_env_dirty = false
		_portal_linear_env = _portal_src_env.duplicate() as Environment
		_portal_linear_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		_portal_linear_env.tonemap_exposure = 1.0
		_portal_linear_env.glow_enabled = false
		_portal_linear_env.adjustment_enabled = false
	return _portal_linear_env


func _mark_portal_env_dirty() -> void:
	_portal_env_dirty = true


func _get_linear_environment(cam: Camera3D) -> Environment:
	var src: Environment = cam.environment
	if src == null:
		var world: World3D = cam.get_world_3d()
		if world != null:
			src = world.environment
			if src == null:
				src = world.fallback_environment
	if src == null:
		return null

	if src != _src_env:
		if _src_env != null and _src_env.changed.is_connected(_mark_env_dirty):
			_src_env.changed.disconnect(_mark_env_dirty)
		_src_env = src
		_src_env.changed.connect(_mark_env_dirty)
		_env_dirty = true

	if _env_dirty or _linear_env == null:
		_env_dirty = false
		_linear_env = _src_env.duplicate() as Environment
		_linear_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		_linear_env.tonemap_exposure = 1.0
		_linear_env.glow_enabled = false
		_linear_env.adjustment_enabled = false
	return _linear_env


func _mark_env_dirty() -> void:
	_env_dirty = true


func _find_material() -> ShaderMaterial:
	if material_override is ShaderMaterial:
		return material_override as ShaderMaterial
	return get_active_material(0) as ShaderMaterial


func _assign_texture() -> void:
	var mat: ShaderMaterial = _find_material()
	if mat == null:
		if not _warned_no_material:
			_warned_no_material = true
			push_warning("black_hole_viewport.gd: no ShaderMaterial found on this mesh.")
		return
	var tex: ViewportTexture = sub_viewport.get_texture()
	if mat.get_shader_parameter("scene_texture") != tex:
		mat.set_shader_parameter("scene_texture", tex)


func _get_main_camera() -> Camera3D:
	if Engine.is_editor_hint():
		# Looked up by name so exported games don't fail to parse.
		if not Engine.has_singleton(&"EditorInterface"):
			return null
		var editor_interface: Object = Engine.get_singleton(&"EditorInterface")
		var editor_vp: SubViewport = editor_interface.call("get_editor_viewport_3d", 0)
		if editor_vp == null:
			return null
		var editor_cam: Camera3D = editor_vp.get_camera_3d()
		if editor_cam != null:
			return editor_cam
		for child: Node in editor_vp.get_children():
			if child is Camera3D:
				return child as Camera3D
		return null
	return get_viewport().get_camera_3d()
