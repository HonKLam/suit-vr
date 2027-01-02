class_name WireArcs
extends MeshInstance3D
## Lightning from the ring to the closest wire or obstacle, stronger the closer it gets.
## Direct child of the zone 3 map.

const SEGMENTS: int = 5
## Bends per arc and how fast they change
const ROUGHNESS: float = 9.0
const SPEED: float = 9.0
## An arc keeps its shape this long (s), then jumps
const HOLD_TIME: float = 0.07

@export var max_arcs: int = 4
@export var width: float = 0.034
## How far an arc bends sideways (m)
@export var bend: float = 0.03
## The arcs fan out over this length (m)
@export var spread: float = 0.13
@export var light_energy: float = 0.45

var _map # zone_3_map.gd has no class_name
var _audio: Zone3Audio
var _ring: HotRing
var _wire: PackedVector3Array
var _noise := FastNoiseLite.new()
var _time: float = 0.0
var _warm_up_frames: int = 3

@onready var _light: OmniLight3D = $Light
@onready var _sparks: CPUParticles3D = $Sparks


func _ready() -> void:
	_map = get_parent()
	_audio = _map.get_node("Zone3Audio")
	top_level = true
	global_transform = Transform3D.IDENTITY
	mesh = ImmediateMesh.new()
	_noise.frequency = 1.0
	_noise.fractal_type = FastNoiseLite.FRACTAL_NONE


func _process(delta: float) -> void:
	if _wire.is_empty(): # set in the map's _ready, after this one
		_ring = _map.ring
		_wire = _map.wire.global_transform * _map.wire.curve.get_baked_points()
	_time += delta
	var strength: float = _audio.crackle_strength
	if _warm_up_frames > 0: # drawn once at the start against stutter later
		_warm_up_frames -= 1
		strength = 0.5
	_sparks.emitting = strength > 0.3
	_light.visible = strength > 0.02
	mesh.clear_surfaces()
	if not _light.visible:
		return

	var time: float = snappedf(_time, HOLD_TIME) * SPEED
	var nearest: int = _nearest_wire_index()
	var obstacle: MeshInstance3D = _nearer_obstacle(_wire[nearest].distance_to(_on_ring(_wire[nearest])))
	var center: Vector3 = _on_ring(_wire[nearest] if obstacle == null else obstacle.global_position)
	var around: Vector3 = (center - _ring.global_position).cross(_ring.global_basis.y).normalized()
	var arc_count: int = ceili(strength * max_arcs)
	for i in arc_count:
		var slot: float = (i + 0.5) / arc_count - 0.5
		var from: Vector3 = _on_ring(center + around * (slot + _wobble(i, time) * 0.2) * spread * strength)
		var to: Vector3 = _target(from, nearest, obstacle, (_wobble(i + 0.5, time) * 0.4 - slot) * spread * strength)
		_draw_arc(from, to, i, time, width * lerpf(0.3, 1.0, strength))
	_light.global_position = center
	_light.light_energy = light_energy * strength * randf_range(0.6, 1.0)
	_sparks.global_position = _target(center, nearest, obstacle, 0.0)


## Camera facing band, the shader moves its two sides apart.
func _draw_arc(from: Vector3, to: Vector3, index: int, time: float, arc_width: float) -> void:
	var along: Vector3 = to - from
	var side: Vector3 = along.cross(_ring.global_basis.y).normalized()
	var up: Vector3 = side.cross(along).normalized()
	var max_bend: float = bend * clampf(along.length() / 0.05, 0.4, 1.0)
	var points := PackedVector3Array()
	for i in SEGMENTS + 1:
		var t: float = float(i) / SEGMENTS
		var sideways: Vector3 = side * _wobble(index + t * ROUGHNESS, time) + up * _wobble(index + 50.0 + t * ROUGHNESS, time)
		points.append(from + along * t + sideways * max_bend * sin(PI * t))
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	mesh.surface_set_uv2(Vector2(arc_width, 0.0))
	for i in points.size():
		mesh.surface_set_normal((points[mini(i + 1, SEGMENTS)] - points[maxi(i - 1, 0)]).normalized())
		for edge in 2:
			mesh.surface_set_uv(Vector2(float(i) / SEGMENTS, edge))
			mesh.surface_add_vertex(points[i])
	mesh.surface_end()


## -1..1
func _wobble(at: float, time: float) -> float:
	return _noise.get_noise_2d(at * 7.3, time)


## Wire or obstacle surface opposite of a point on the ring, shifted along the wire.
func _target(from: Vector3, nearest: int, obstacle: MeshInstance3D, shift: float) -> Vector3:
	if obstacle:
		return _on_obstacle(obstacle, from)
	var spacing: float = _wire[0].distance_to(_wire[1])
	var point: Vector3 = _wire[clampi(nearest + roundi(shift / spacing), 0, _wire.size() - 1)]
	return point + (from - point).limit_length(_map.wire_radius)


## Closest point on the center line of the ring's tube.
func _on_ring(point: Vector3) -> Vector3:
	var p: Vector3 = _ring.global_transform.affine_inverse() * point
	return _ring.global_transform * (Vector3(p.x, 0.0, p.z).normalized() * _ring.radius)


## Checks every 4th point (3 cm).
func _nearest_wire_index() -> int:
	var to_ring: Transform3D = _ring.global_transform.affine_inverse()
	var nearest: int = 0
	var nearest_gap: float = INF
	for i in range(0, _wire.size(), 4):
		var p: Vector3 = to_ring * _wire[i]
		var gap: float = Vector2(Vector2(p.x, p.z).length() - _ring.radius, p.y).length()
		if gap < nearest_gap:
			nearest_gap = gap
			nearest = i
	return nearest


## The obstacle that is closer to the ring than the wire, or null.
func _nearer_obstacle(wire_gap: float) -> MeshInstance3D:
	var nearer: MeshInstance3D = null
	var nearest_gap: float = wire_gap - _map.wire_radius
	for obstacle: MeshInstance3D in _map.obstacles.get_children():
		var from: Vector3 = _on_ring(obstacle.global_position)
		var gap: float = from.distance_to(_on_obstacle(obstacle, from))
		if gap < nearest_gap:
			nearest_gap = gap
			nearer = obstacle
	return nearer


## Obstacles are spheres or boxes of size 1, sized by their scale.
func _on_obstacle(obstacle: MeshInstance3D, point: Vector3) -> Vector3:
	var p: Vector3 = obstacle.global_transform.affine_inverse() * point
	p = p.limit_length(0.5) if obstacle.mesh is SphereMesh else p.clamp(Vector3.ONE * -0.5, Vector3.ONE * 0.5)
	return obstacle.global_transform * p
