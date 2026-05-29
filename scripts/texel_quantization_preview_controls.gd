@tool
extends SpotLight3D

const DEFAULT_ATTENUATION_POWER := 0.35
const DEFAULT_BAND_CONTRAST := 2.5
const DEFAULT_NORMAL_WRAP := 0.55
const TEST_TEXEL_SHADER_PATH := "res://shaders/texel_space_quantization_test.gdshader"
const TEXTURED_TEXEL_SHADER_PATH := "res://shaders/texel_space_quantization_textured.gdshader"

var _apply_scheduled := false

@export var receiver_root_path: NodePath = NodePath(".."):
	set(value):
		receiver_root_path = value
		_queue_apply()
@export var extra_receiver_root_path: NodePath = NodePath(""):
	set(value):
		extra_receiver_root_path = value
		_queue_apply()

@export_group("Overall")
@export_range(0.25, 12.0, 0.05, "or_greater") var overall_texel_detail := 1.8:
	set(value):
		overall_texel_detail = value
		_queue_apply()

@export_group("Stepped Bands")
@export_range(2.0, 8.0, 1.0) var light_bands := 3.0:
	set(value):
		light_bands = value
		_queue_apply()
@export_range(0.35, 3.0, 0.05) var attenuation_power := DEFAULT_ATTENUATION_POWER:
	set(value):
		attenuation_power = value
		_queue_apply()
@export_range(-0.35, 0.35, 0.01) var band_bias := 0.04:
	set(value):
		band_bias = value
		_queue_apply()
@export_range(0.25, 2.5, 0.05) var band_contrast := DEFAULT_BAND_CONTRAST:
	set(value):
		band_contrast = value
		_queue_apply()
@export_range(0.0, 1.0, 0.01) var normal_wrap := DEFAULT_NORMAL_WRAP:
	set(value):
		normal_wrap = value
		_queue_apply()

@export_group("Texel Grid")
@export var enable_block_noise := true:
	set(value):
		enable_block_noise = value
		_queue_apply()
@export var texel_grid_size := Vector2(30.0, 20.0):
	set(value):
		texel_grid_size = _sanitize_grid(value)
		_queue_apply()
@export_range(0.0, 1.0, 0.01) var pixel_block_strength := 0.35:
	set(value):
		pixel_block_strength = value
		_queue_apply()


func _ready() -> void:
	_apply_controls()


func _queue_apply() -> void:
	if !is_inside_tree() or _apply_scheduled:
		return
	_apply_scheduled = true
	call_deferred("_apply_controls")


func _apply_controls() -> void:
	_apply_scheduled = false
	_apply_scene_texel_shader_receivers()


func _apply_all_texel_shader_receivers() -> void:
	var receiver_root := _get_receiver_root()
	if receiver_root == null:
		return

	var resolved_grid_size := _sanitize_grid(texel_grid_size * overall_texel_detail)
	_apply_texel_shader_materials_recursive(receiver_root, resolved_grid_size, pixel_block_strength)


func _apply_scene_texel_shader_receivers() -> void:
	var scene_root := _get_scene_scan_root()
	if scene_root == null:
		return

	var resolved_grid_size := _sanitize_grid(texel_grid_size * overall_texel_detail)
	var skipped_root: Node = null
	if !extra_receiver_root_path.is_empty():
		var receiver_root := _get_receiver_root()
		if receiver_root != scene_root:
			skipped_root = receiver_root
	_apply_texel_shader_materials_recursive(scene_root, resolved_grid_size, pixel_block_strength, skipped_root)


func _apply_texel_shader_materials_recursive(
	node: Node,
	grid_size: Vector2,
	pixel_blocks: float,
	skip_root: Node = null
) -> void:
	if node == skip_root:
		return

	if node is MeshInstance3D:
		_apply_texel_shader_materials_to_mesh(node, grid_size, pixel_blocks)

	for child in node.get_children():
		_apply_texel_shader_materials_recursive(child, grid_size, pixel_blocks, skip_root)


func _apply_texel_shader_materials_to_mesh(mesh_instance: MeshInstance3D, grid_size: Vector2, pixel_blocks: float) -> void:
	var seen_materials := {}
	_apply_texel_shader_material(mesh_instance.material_override as ShaderMaterial, grid_size, pixel_blocks, seen_materials)

	if mesh_instance.mesh == null:
		return
	for surface_index in mesh_instance.mesh.get_surface_count():
		_apply_texel_shader_material(
			mesh_instance.get_surface_override_material(surface_index) as ShaderMaterial,
			grid_size,
			pixel_blocks,
			seen_materials
		)
		_apply_texel_shader_material(
			mesh_instance.get_active_material(surface_index) as ShaderMaterial,
			grid_size,
			pixel_blocks,
			seen_materials
		)
		_apply_texel_shader_material(
			mesh_instance.mesh.surface_get_material(surface_index) as ShaderMaterial,
			grid_size,
			pixel_blocks,
			seen_materials
		)


func _apply_texel_shader_material(
	material: ShaderMaterial,
	grid_size: Vector2,
	pixel_blocks: float,
	seen_materials: Dictionary
) -> void:
	if material == null:
		return
	var material_id := material.get_instance_id()
	if seen_materials.has(material_id):
		return
	seen_materials[material_id] = true
	if !_is_texel_shader_material(material):
		return

	material.set_shader_parameter("texel_grid_size", grid_size)
	material.set_shader_parameter("enable_block_noise", enable_block_noise)
	material.set_shader_parameter("pixel_block_strength", pixel_blocks)
	material.set_shader_parameter("light_bands", light_bands)
	material.set_shader_parameter("attenuation_power", attenuation_power)
	material.set_shader_parameter("band_bias", band_bias)
	material.set_shader_parameter("band_contrast", band_contrast)
	material.set_shader_parameter("normal_wrap", normal_wrap)


func _is_texel_shader_material(material: ShaderMaterial) -> bool:
	if material.shader == null:
		return false
	var shader_path := material.shader.resource_path
	return (
		shader_path == TEST_TEXEL_SHADER_PATH
		or shader_path == TEXTURED_TEXEL_SHADER_PATH
		or shader_path.ends_with("/texel_space_quantization_test.gdshader")
		or shader_path.ends_with("/texel_space_quantization_textured.gdshader")
	)


func _get_receiver_root() -> Node:
	if receiver_root_path.is_empty():
		return get_parent()
	return get_node_or_null(receiver_root_path)


func _get_scene_scan_root() -> Node:
	if !extra_receiver_root_path.is_empty():
		return get_node_or_null(extra_receiver_root_path)
	return _get_receiver_root()


func _sanitize_grid(value: Vector2) -> Vector2:
	return Vector2(maxf(value.x, 1.0), maxf(value.y, 1.0))
