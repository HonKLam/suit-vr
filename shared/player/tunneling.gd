class_name Tunneling
extends XRToolsVignette
## Against motion sickness: darkens the edge of the view while the game moves or turns the player.
## Direct child of the XRCamera3D. The choice is saved and applies to every zone.

const SHADER := preload("res://shared/player/tunneling.gdshader")
const SETTINGS_PATH: String = "user://settings.cfg"
## Speed (m/s) and turn speed (rad/s) from which the view is narrowest
const FULL_SPEED: float = 1.0
const FULL_TURN_SPEED: float = 1.0
## Narrowest view: clear up to 20 degrees, black from 27
const MIN_RADIUS: float = 0.26
## Shown this long (s) when switched on in the menu
const PREVIEW_TIME: float = 1.0
## How fast the view narrows / opens again (per second)
const CLOSE_RATE: float = 8.0
const OPEN_RATE: float = 3.0

var is_on: bool = false
var _amount: float = 0.0 # 0 = open, 1 = narrowest
var _preview_left: float = 0.0
var _last_origin: Transform3D


func _ready() -> void:
	material = ShaderMaterial.new()
	material.shader = SHADER
	material.render_priority = 99 # above everything
	super()
	var settings := ConfigFile.new()
	settings.load(SETTINGS_PATH)
	is_on = settings.get_value("comfort", "tunneling", false)
	_last_origin = origin_node.global_transform


func set_on(on: bool) -> void:
	is_on = on
	_preview_left = PREVIEW_TIME
	var settings := ConfigFile.new()
	settings.load(SETTINGS_PATH)
	settings.set_value("comfort", "tunneling", on)
	settings.save(SETTINGS_PATH)


func _process(delta: float) -> void:
	delta = maxf(delta, 0.001)
	# the game moves the origin, the real player only the head
	var origin: Transform3D = origin_node.global_transform
	var head: Vector3 = origin.affine_inverse() * global_position
	var speed: float = (origin * head).distance_to(_last_origin * head) / delta
	var turn_speed: float = origin.basis.get_rotation_quaternion().angle_to(_last_origin.basis.get_rotation_quaternion()) / delta
	_last_origin = origin

	var target: float = clampf(maxf(speed / FULL_SPEED, turn_speed / FULL_TURN_SPEED), 0.0, 1.0)
	if _preview_left > 0.0:
		_preview_left -= delta
		target = 1.0
	if not is_on:
		target = 0.0
	_amount = lerpf(_amount, target, 1.0 - exp(-(CLOSE_RATE if target > _amount else OPEN_RATE) * delta))
	radius = lerpf(1.0, MIN_RADIUS, _amount) if _amount > 0.01 else 1.0
