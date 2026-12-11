extends CharacterBody3D
## Third-person grey-box player: WASD to move, Shift to sprint, Space to jump,
## mouse to look, Esc to free the mouse.

@export var walk_speed := 4.5
@export var sprint_speed := 8.0
@export var jump_velocity := 5.0
@export var mouse_sensitivity := 0.003

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _pivot: Node3D
var _arm: SpringArm3D
var _body: MeshInstance3D
var _carry_mesh: MeshInstance3D
var _model: Node3D
var _nearby: Array = []

var carrying := ""
var _steps: AudioStreamPlayer
var frozen := false

func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)

	_body = MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.35
	mesh.height = 1.8
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.45, 0.2)
	mesh.material = mat
	_body.mesh = mesh
	_body.position.y = 0.9
	add_child(_body)
	_model = Art.person({"Azul": Color(0.42, 0.38, 0.3), "Blanco": Color(0.85, 0.45, 0.12), "Negro": Color(0.1, 0.1, 0.11)})
	if _model:
		add_child(_model)
		_body.visible = false

	_pivot = Node3D.new()
	_pivot.position.y = 1.6
	add_child(_pivot)
	_arm = SpringArm3D.new()
	_arm.spring_length = 4.5
	_arm.margin = 0.3
	_arm.rotation.x = -0.25
	_arm.add_excluded_object(get_rid())
	_pivot.add_child(_arm)
	var cam := Camera3D.new()
	cam.fov = 70
	cam.far = 1500
	_arm.add_child(cam)
	cam.current = true

	_carry_mesh = MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(0.5, 0.35, 0.4)
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.9, 0.85, 0.3)
	cb.material = cm
	_carry_mesh.mesh = cb
	_carry_mesh.position.y = 2.1
	_carry_mesh.visible = false
	add_child(_carry_mesh)
	add_to_group("player")

	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _footsteps(hs: float) -> void:
	if _steps == null:
		var s: AudioStream = Art.res(Art.SFX + "walking.ogg")
		if s == null:
			return
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		_steps = AudioStreamPlayer.new()
		_steps.stream = s
		_steps.volume_db = -10.0
		add_child(_steps)
	var moving := hs > 0.5 and is_on_floor() and not frozen
	if moving:
		_steps.pitch_scale = clamp(hs / walk_speed, 0.9, 1.5)
		if not _steps.playing:
			_steps.play()
	elif _steps.playing:
		_steps.stop()

func set_nearby(thing, inside: bool) -> void:
	if inside and not _nearby.has(thing):
		_nearby.append(thing)
	elif not inside:
		_nearby.erase(thing)

func carry(item: String) -> void:
	carrying = item
	_carry_mesh.visible = item != ""

func nearest_interactable():
	var best = null
	var best_d := INF
	for t in _nearby:
		if not is_instance_valid(t) or t.prompt(self) == "":
			continue
		var d := global_position.distance_to(t.global_position)
		if d < best_d:
			best_d = d
			best = t
	return best

func _process(_delta: float) -> void:
	var hud = get_tree().get_first_node_in_group("hud")
	if hud:
		var t = nearest_interactable()
		hud.set_prompt("" if frozen or t == null else t.prompt(self))

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and not frozen:
		var t = nearest_interactable()
		if t:
			t.use(self)
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_pivot.rotation.y -= event.relative.x * mouse_sensitivity
		_arm.rotation.x = clamp(_arm.rotation.x - event.relative.y * mouse_sensitivity, -1.2, 0.4)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif Input.is_action_just_pressed("jump") and not frozen:
		velocity.y = jump_velocity

	if frozen:
		velocity.x = 0
		velocity.z = 0
		move_and_slide()
		_footsteps(0.0)
		return
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (_pivot.global_transform.basis * Vector3(input.x, 0, input.y))
	dir.y = 0
	dir = dir.normalized()
	var speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed
	if dir != Vector3.ZERO:
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		_body.rotation.y = lerp_angle(_body.rotation.y, atan2(dir.x, dir.z), 12.0 * delta)
		if _model:
			_model.rotation.y = _body.rotation.y
	else:
		velocity.x = move_toward(velocity.x, 0, speed * 10 * delta)
		velocity.z = move_toward(velocity.z, 0, speed * 10 * delta)
	move_and_slide()
	var hs := Vector2(velocity.x, velocity.z).length()
	if _model:
		Art.animate(_model, hs > 0.5, clamp(hs / 6.0, 0.7, 1.4) if hs > 0.5 else 1.0)
	_footsteps(hs)

	if global_position.y < -20:
		global_position = Vector3(0, 3, 0)
		velocity = Vector3.ZERO
