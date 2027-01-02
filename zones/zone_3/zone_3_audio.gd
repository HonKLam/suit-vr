class_name Zone3Audio
extends Node
## Hot wire sounds. Add as a direct child of the zone 3 map.
## Hum loop in the background, ring sounds, crackle near the wire, ignite + explosion when lost,
## defuse when won.

## The ignite sound plays for this long (s)
signal ignited(duration: float)

const SILENT_DB: float = -60.0
const RING_VOICES: int = 6
const VOICES: int = 3
const UNIT_SIZE: float = 2.0
## Resize speed (m/s): quietest / loudest
const RESIZE_SPEED := Vector2(0.02, 0.25)
const RESIZE_PITCH := Vector2(0.75, 1.3)
## How fast the volumes follow (per second)
const CRACKLE_FOLLOW: float = 20.0
const RESIZE_FOLLOW: float = 12.0
const HUM_FOLLOW: float = 0.4
const IGNITE_FADE_TIME: float = 0.25
## Seconds until the hum picks a new level
const HUM_CHANGE_TIME := Vector2(6.0, 18.0)

@export_group("Sounds")
@export var hum: AudioStream
@export var crackle: AudioStream
@export var ring_start: AudioStream
@export var ring_start_mechanical: AudioStream
@export var ring_collect: AudioStream
@export var ring_drops: Array[AudioStream] = []
@export var ring_resizes: Array[AudioStream] = []
@export var ring_max_size: AudioStream
@export var cable_ignites: Array[AudioStream] = []
@export var explosion: AudioStream
@export var defuse: AudioStream
@export var defuse_mechanical: AudioStream

@export_group("Volume")
@export_range(-40.0, 12.0, 0.5) var hum_volume_db: float = -14.0
@export_range(-40.0, 12.0, 0.5) var crackle_volume_db: float = -12.0
@export_range(-40.0, 12.0, 0.5) var ring_start_volume_db: float = -6.0
@export_range(-40.0, 12.0, 0.5) var ring_collect_volume_db: float = -8.0
@export_range(-40.0, 12.0, 0.5) var ring_drop_volume_db: float = -8.0
@export_range(-40.0, 12.0, 0.5) var ring_resize_volume_db: float = -8.0
@export_range(-40.0, 12.0, 0.5) var ring_max_size_volume_db: float = -6.0
@export_range(-40.0, 12.0, 0.5) var cable_volume_db: float = -4.0
@export_range(-40.0, 12.0, 0.5) var explosion_volume_db: float = -4.5
@export_range(-40.0, 12.0, 0.5) var defuse_volume_db: float = -4.0

@export_group("Hum")
## How far the hum gets quieter than its volume (dB)
@export_range(0.0, 30.0, 0.5) var hum_swell_db: float = 10.0
## Chance (0..1) that the hum goes silent for a while
@export_range(0.0, 1.0, 0.05) var hum_silent_chance: float = 0.2

## Loudness of the crackle near the wire, 0..1
var crackle_strength: float = 0.0
var _map # zone_3_map.gd has no class_name
var _ring: HotRing
var _game: GameScene
var _hum_player: AudioStreamPlayer
var _crackle_player: AudioStreamPlayer3D
var _resize_player: AudioStreamPlayer3D
var _ignite_voice: AudioStreamPlayer3D
var _ring_voices: Array[AudioStreamPlayer3D] = []
var _voices: Array[AudioStreamPlayer] = []
var _next_ring_voice: int = 0
var _next_voice: int = 0
var _last_sound_index: Dictionary = {} # sound kind -> last index
var _was_held: bool = false
var _is_armed: bool = false
var _last_radius: float = 0.0
var _was_at_max: bool = false
var _resize_strength: float = 0.0 # 0..1
var _hum_level_db: float = -40.0 # fades in at the start
var _hum_target_db: float = 0.0
var _time_to_hum_change: float = 0.0


func _ready() -> void:
	_map = get_parent()
	assert(_map is ZoneMap and "ring" in _map, "Zone3Audio must be a direct child of the zone 3 map.")
	_game = _map.get_parent() as GameScene
	_map.armed.connect(_on_armed)
	_map.lost.connect(_on_lost)
	_map.won.connect(_on_won)
	_hum_player = AudioStreamPlayer.new()
	add_child(_hum_player)
	_crackle_player = _make_ring_voice()
	_resize_player = _make_ring_voice()
	for i in RING_VOICES:
		_ring_voices.append(_make_ring_voice())
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	_start_loop(_hum_player, hum)
	_start_loop(_crackle_player, crackle)


func _process(delta: float) -> void:
	if _ring == null:
		_ring = _map.ring # set in the map's _ready, after this one
		_last_radius = _ring.radius
	for voice in [_crackle_player, _resize_player] + _ring_voices:
		voice.global_position = _ring.global_position
	_update_hum(delta)
	_update_held()
	_update_crackle(delta)
	_update_resize(delta)


func _update_hum(delta: float) -> void:
	_time_to_hum_change -= delta
	if _time_to_hum_change <= 0.0:
		_time_to_hum_change = randf_range(HUM_CHANGE_TIME.x, HUM_CHANGE_TIME.y)
		_hum_target_db = SILENT_DB if randf() < hum_silent_chance else -randf_range(0.0, hum_swell_db)
	_hum_level_db = lerpf(_hum_level_db, _hum_target_db, 1.0 - exp(-HUM_FOLLOW * delta))
	_hum_player.volume_db = maxf(hum_volume_db + _hum_level_db, SILENT_DB)


func _update_held() -> void:
	var is_held: bool = _ring.held
	if is_held == _was_held:
		return
	_was_held = is_held
	if not _is_playing():
		return # let go by the round end or the pause
	if is_held:
		_play_at_ring(ring_collect, ring_collect_volume_db)
	else:
		_play_at_ring(_pick("drop", ring_drops), ring_drop_volume_db)


## Silent from the map's warn_distance on (where the vibration starts).
func _update_crackle(delta: float) -> void:
	var target: float = 0.0
	if _is_armed and _ring.held and _is_playing():
		target = clampf(1.0 - _map.wire_gap / _map.warn_distance, 0.0, 1.0)
	crackle_strength = lerpf(crackle_strength, target, 1.0 - exp(-CRACKLE_FOLLOW * delta))
	_crackle_player.volume_db = crackle_volume_db + linear_to_db(maxf(crackle_strength, 0.001))


## Faster = louder and higher. The max size sound uses the same speed.
func _update_resize(delta: float) -> void:
	var speed: float = absf(_ring.radius - _last_radius) / maxf(delta, 0.001)
	_last_radius = _ring.radius
	var target: float = 0.0
	if _is_playing() and speed > RESIZE_SPEED.x:
		target = clampf(inverse_lerp(RESIZE_SPEED.x, RESIZE_SPEED.y, speed), 0.05, 1.0)
	_resize_strength = lerpf(_resize_strength, target, 1.0 - exp(-RESIZE_FOLLOW * delta))
	var is_at_max: bool = _ring.radius >= _ring.max_radius
	if is_at_max and not _was_at_max and _is_playing():
		_play_at_ring(ring_max_size, ring_max_size_volume_db + linear_to_db(maxf(_resize_strength, 0.05)))
	_was_at_max = is_at_max
	if _resize_strength < 0.02:
		_resize_player.stop()
		return
	if not _resize_player.playing:
		_resize_player.stream = _pick("resize", ring_resizes)
		if _resize_player.stream:
			_resize_player.play()
	_resize_player.volume_db = ring_resize_volume_db + linear_to_db(_resize_strength)
	_resize_player.pitch_scale = lerpf(RESIZE_PITCH.x, RESIZE_PITCH.y, _resize_strength)


func _on_armed() -> void:
	_is_armed = true
	_play_at_ring(ring_start, ring_start_volume_db)
	_play_at_ring(ring_start_mechanical, ring_start_volume_db)


func _on_lost() -> void:
	_end_round()
	_ignite_voice = _play_at_ring(_pick("ignite", cable_ignites), cable_volume_db)
	ignited.emit(_ignite_voice.stream.get_length())


## The fuse has burned down.
func explode() -> void:
	create_tween().tween_property(_ignite_voice, "volume_db", SILENT_DB, IGNITE_FADE_TIME)
	_play(explosion, explosion_volume_db)


func _on_won() -> void:
	_end_round()
	_play(defuse, defuse_volume_db)
	_play(defuse_mechanical, defuse_volume_db)


func _end_round() -> void:
	crackle_strength = 0.0
	_crackle_player.volume_db = SILENT_DB
	_resize_player.stop()


func _is_playing() -> bool:
	return _game == null or _game.state == GameScene.State.PLAYING


func _start_loop(player: Node, sound: AudioStream) -> void:
	if sound == null:
		return
	player.stream = sound
	player.volume_db = SILENT_DB
	player.play()


## Returns the voice, null without a sound.
func _play_at_ring(sound: AudioStream, volume_db: float) -> AudioStreamPlayer3D:
	if sound == null:
		return null
	var voice: AudioStreamPlayer3D = _ring_voices[_next_ring_voice]
	_next_ring_voice = (_next_ring_voice + 1) % _ring_voices.size()
	voice.stream = sound
	voice.volume_db = volume_db
	voice.play()
	return voice


func _play(sound: AudioStream, volume_db: float) -> void:
	if sound == null:
		return
	var voice: AudioStreamPlayer = _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = sound
	voice.volume_db = volume_db
	voice.play()


## Random sound, never the same one twice in a row.
func _pick(sound_kind: String, sounds: Array[AudioStream]) -> AudioStream:
	if sounds.is_empty():
		return null
	var sound_index: int = randi() % sounds.size()
	if sounds.size() > 1 and sound_index == _last_sound_index.get(sound_kind, -1):
		sound_index = (sound_index + 1) % sounds.size()
	_last_sound_index[sound_kind] = sound_index
	return sounds[sound_index]


func _make_ring_voice() -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	voice.top_level = true
	voice.unit_size = UNIT_SIZE
	add_child(voice)
	return voice
