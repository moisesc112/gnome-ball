
@tool
extends Path3D

# ========================
# GEOMETRY
# ========================

@export_group("Geometry")

@export_range(0.1, 100.0, 0.1) var river_width: float = 8.0:
	set(value):
		river_width = value
		request_rebuild()

@export_range(0.1, 10.0, 0.1) var segment_length: float = 1.0:
	set(value):
		segment_length = value
		request_rebuild()

@export_range(1, 32, 1) var width_segments: int = 4:
	set(value):
		width_segments = value
		request_rebuild()

@export var flatten_river: bool = true:
	set(value):
		flatten_river = value
		request_rebuild()

@export var water_elevation: float = 0.0:
	set(value):
		water_elevation = value
		request_rebuild()

# ========================
# UV MAPPING
# ========================

@export_group("UV Mapping")

@export_range(0.1, 100.0, 0.1) var uv_tile_length: float = 4.0:
	set(value):
		uv_tile_length = value
		request_rebuild()

@export_range(0.1, 100.0, 0.1) var uv_tile_width: float = 4.0:
	set(value):
		uv_tile_width = value
		request_rebuild()

# ========================
# MATERIAL
# ========================

@export_group("Material")

@export var water_material: Material:
	set(value):
		water_material = value
		request_rebuild()

# ========================
# EDITOR TOOLS
# ========================

@export_group("Tools")

@export_tool_button("Regenerate River")
var regenerate_button = regenerate_river

@export_tool_button("Clear Mesh")
var clear_button = clear_mesh

# ========================
# INTERNAL
# ========================

@onready var mesh_instance: MeshInstance3D = $MeshInstance3D

var rebuild_pending: bool = false


func _ready() -> void:
	if curve == null:
		curve = Curve3D.new()

	if not curve_changed.is_connected(request_rebuild):
		curve_changed.connect(request_rebuild)

	mesh_instance.cast_shadow = \
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	regenerate_river()


func request_rebuild() -> void:
	if not is_node_ready():
		return

	if rebuild_pending:
		return

	rebuild_pending = true
	call_deferred("_rebuild_deferred")


func _rebuild_deferred() -> void:
	rebuild_pending = false
	regenerate_river()


func clear_mesh() -> void:
	if is_instance_valid(mesh_instance):
		mesh_instance.mesh = null


# ========================
# CURVE SAMPLING
# ========================

func sample_position(distance: float) -> Vector3:
	var point := curve.sample_baked(distance, true)

	if flatten_river:
		point.y = water_elevation

	return point


func sample_forward(
	distance: float,
	total_length: float
) -> Vector3:

	var sample_offset := maxf(segment_length * 0.5, 0.01)

	var previous_distance := maxf(
		distance - sample_offset,
		0.0
	)

	var next_distance := minf(
		distance + sample_offset,
		total_length
	)

	var previous_point := sample_position(previous_distance)
	var next_point := sample_position(next_distance)

	var forward := next_point - previous_point

	# Keep the river width horizontal.
	forward.y = 0.0

	if forward.length_squared() < 0.000001:
		return Vector3.FORWARD

	return forward.normalized()


# ========================
# MESH GENERATION
# ========================

func regenerate_river() -> void:
	if not is_instance_valid(mesh_instance):
		return

	if curve == null or curve.point_count < 2:
		clear_mesh()
		return

	var total_length := curve.get_baked_length()

	if total_length < 0.001:
		clear_mesh()
		return

	var segment_count := maxi(
		1,
		ceili(total_length / segment_length)
	)

	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	var half_width := river_width * 0.5
	var vertices_per_row := width_segments + 1

	# ========================
	# GENERATE VERTICES
	# ========================

	for i in range(segment_count + 1):

		var t := float(i) / float(segment_count)
		var distance := t * total_length

		var center := sample_position(distance)
		var forward := sample_forward(distance, total_length)

		var right := forward.cross(Vector3.UP).normalized()

		for j in range(width_segments + 1):

			var width_t := float(j) / float(width_segments)

			var lateral_offset := lerpf(
				-half_width,
				half_width,
				width_t
			)

			var vertex := center + right * lateral_offset

			vertices.append(vertex)

			# U = distance along river.
			# V = distance across river.
			var uv := Vector2(
				distance / uv_tile_length,
				width_t * river_width / uv_tile_width
			)

			uvs.append(uv)

	# ========================
	# GENERATE TRIANGLES
	# ========================

	for i in range(segment_count):
		for j in range(width_segments):

			var a := i * vertices_per_row + j
			var b := a + 1
			var c := a + vertices_per_row
			var d := c + 1

			indices.append(a)
			indices.append(c)
			indices.append(b)

			indices.append(b)
			indices.append(c)
			indices.append(d)

	# ========================
	# BUILD SURFACE
	# ========================

	var st := SurfaceTool.new()

	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in range(vertices.size()):
		st.set_uv(uvs[i])
		st.add_vertex(vertices[i])

	for index in indices:
		st.add_index(index)

	st.generate_normals()
	st.generate_tangents()

	var generated_mesh := st.commit()

	mesh_instance.mesh = generated_mesh
	mesh_instance.material_override = water_material
