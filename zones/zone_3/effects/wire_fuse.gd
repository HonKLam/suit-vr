class_name WireFuse
extends Node3D
## When lost, sparks race along the wire from the touched spot to the start and explode there.
## Direct child of the zone 3 map.

## Shortest burn (s)
const MIN_TIME: float = 0.5
## After the explosion the glow catches up in this time (s)
const COOL_TIME: float = 0.35

## Speed along the wire (m/s), faster if the ignite sound would end before
@export var speed: float = 2.5
@export var light_energy: float = 0.9
## Lies over the wire that has burned
@export var burn_material: ShaderMaterial

var _map # zone_3_map.gd has no class_name
var _audio: Zone3Audio
var _head: float = 0.0 # meters along the wire
var _goal: float = 0.0
var _burn_speed: float = 0.0

@onready var _light: OmniLight3D = $Light
@onready var _sparks: Node3D = $Sparks
@onready var _explosion: Node3D = $Explosion


func _ready() -> void:
	_map = get_parent()
	_audio = _map.get_node("Zone3Audio")
	_audio.ignited.connect(_on_ignited)
	set_process(false)
	await get_tree().process_frame # the map's _ready runs after this one
	# shown once at the start against stutter later
	global_position = _map.get_node("StartMarker").global_position
	_start(0.0)
	for i in 3:
		await get_tree().process_frame
	_stop()
	_sparks.visible = false


func _on_ignited(duration: float) -> void:
	_head = _map.wire.curve.get_closest_offset(_map.wire.to_local(_map.ring.global_position))
	_goal = minf(_map.safe_length / 2.0, _head) # green start marker
	var way: float = _head - _goal
	_burn_speed = clampf(speed, way / duration, way / MIN_TIME)
	_place()
	_start(_head)
	set_process(true)


func _process(delta: float) -> void:
	_head = move_toward(_head, _goal, _burn_speed * delta)
	_place()
	burn_material.set_shader_parameter("head", _head)
	_light.light_energy = light_energy * randf_range(0.6, 1.0)
	if is_equal_approx(_head, _goal):
		_explode()


func _explode() -> void:
	set_process(false)
	_stop()
	_audio.explode()
	for particles: CPUParticles3D in _explosion.get_children():
		particles.restart()
	_light.visible = true
	var tween := create_tween().set_parallel()
	tween.tween_property(_light, "light_energy", 0.0, 0.5).from(light_energy * 3.0)
	tween.tween_property(burn_material, "shader_parameter/cooled", 1.0, COOL_TIME)


## At the head of the fuse, looking along its way.
func _place() -> void:
	var curve: Curve3D = _map.wire.curve
	var at: Vector3 = _map.wire.to_global(curve.sample_baked(_head))
	var direction: Vector3 = _map.wire.global_basis * (curve.sample_baked(_head - 0.02) - curve.sample_baked(_head + 0.02))
	look_at_from_position(at, at + direction, Vector3.UP if absf(direction.normalized().y) < 0.99 else Vector3.RIGHT)


func _start(touched: float) -> void:
	burn_material.set_shader_parameter("touched", touched)
	burn_material.set_shader_parameter("head", touched)
	burn_material.set_shader_parameter("cooled", 0.0)
	_map.wire.get_node("Mesh").material_overlay = burn_material
	_light.visible = true
	_sparks.visible = true
	for particles: CPUParticles3D in _sparks.get_children():
		particles.restart()


func _stop() -> void:
	_light.visible = false
	for particles: CPUParticles3D in _sparks.get_children():
		particles.emitting = false
