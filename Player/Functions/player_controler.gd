extends CharacterBody3D

@export var Dev_Print: bool = false



signal Player_Speed(Speed : float)
var Speed: float = 0

signal Running(Is_Sprinting : bool)
var Is_Sprinting: bool = false

## This is a Description
@export var Current_Speed : float = 0.0
var Transition_Speed : float = 16.0
@export var Base_Speed : float = 3.0
@export var Sprint_Speed : float = 5.0
@export var Movement_Acceleration : float = 4.0
@export var Movement_Deceleration : float = 8.0

@export var jump_height : float = 1.25
@export var jump_time_to_peak : float = 0.4
@export var jump_time_to_descent : float = 0.4

@export_group("Double Jump")
## Total jumps available before you must land (or grab a surface) again.
@export var Max_Jumps: int = 2
## Multiplier on jump height for the mid-air jump.
@export var Double_Jump_Strength: float = 0.85
## Grace period after leaving a ledge where the first jump still works.
@export var Coyote_Time: float = 0.12
## A press made slightly before landing is remembered and fires on contact.
@export var Jump_Buffer_Time: float = 0.12

@export_group("Climbing")
## Speed of travel along a gripped surface.
@export var Climb_Speed: float = 4.0
## Reach of the DetectClimbable ray used for auto-gripping.
@export var Climb_Ray_Length: float = 0.8
## Constant push into the surface so move_and_slide keeps contact.
@export var Grip_Stick_Speed: float = 2.0
## Kick away from the surface when jumping off.
@export var Release_Push_Speed: float = 5.0
## Upward boost when jumping off.
@export var Release_Up_Speed: float = 4.0
## Release the grip if the surface normal changes more than this in one frame (slid off an edge).
@export var Max_Grip_Tilt_Degrees: float = 60.0
## Gently swing the camera behind the player while gripping so it faces the surface.
@export var Auto_Orient_Camera: bool = true
## How fast the camera auto-orientation follows (higher = snappier).
@export var Camera_Orient_Speed: float = 4.0
## How strongly movement input must point toward the surface to start a grip (0-1).
@export_range(0.0, 1.0) var Grip_Input_Dot: float = 0.25

@onready var jump_velocity : float = ((2.0 * jump_height) / jump_time_to_peak) * -1.0
@onready var jump_gravity : float = ((-2.0 * jump_height) / (jump_time_to_peak * jump_time_to_peak)) * -1.0
@onready var fall_gravity : float = ((-2.0 * jump_height) / (jump_time_to_descent * jump_time_to_descent)) * -1.0

@onready var Player_Camera : Camera3D = $"Camera Controler/Camera3D"

const CLIMBABLE_LAYER_INDEX: int = 3
const CLIMBABLE_LAYER_MASK: int = 1 << (CLIMBABLE_LAYER_INDEX - 1)

@onready var tree_node: Node = get_node_or_null("../Mesh/ClimbeableTree")
@onready var ray: RayCast3D = get_node("Mesh/DetectClimbable") as RayCast3D

var _Jumps_Used: int = 0
var _Coyote_Timer: float = 0.0
var _Jump_Buffer_Timer: float = 0.0

var Is_Gripping: bool = false
var _Prev_Gripping: bool = false
var _Release_Hold: float = 0.0
var _Grip_Normal: Vector3 = Vector3.UP

func _ready() -> void:
	if tree_node == null:
		push_warning("ClimbeableTree not found at ../Mesh/ClimbeableTree — adjust path if needed.")
	if ray == null:
		push_error("RayCast3D not found at Mesh/RayCast3D — fix path in script.")
		return

	ray.enabled = true
	ray.collision_mask = CLIMBABLE_LAYER_MASK
	ray.target_position = Vector3(0.0, 0.0, -Climb_Ray_Length)
	ray.force_raycast_update()

func _physics_process(delta: float) -> void:
	
	Climb_Logic(delta)
	# Detect a grip release this frame; hold the mesh facing briefly so the
	# climb-to-ground transition eases out instead of snapping to a new target.
	if _Prev_Gripping and not Is_Gripping:
		_Release_Hold = 0.05
	_Prev_Gripping = Is_Gripping
	_Release_Hold = max(0.0, _Release_Hold - delta)
	if not Is_Gripping:
		Movement_Logic(delta)
	Jump_Logic(delta)
	
	move_and_slide()

func Movement_Logic(delta: float) -> void:
	# read input and rotate by camera yaw (assumes camera.global_rotation.y is in radians)
	var Movement_Input : Vector2 = Input.get_vector("Left", "Right", "Forward", "Backward").rotated(-Player_Camera.global_rotation.y)

	# --- DEADZONE + NORMALIZE ---
	const INPUT_DEADZONE : float = 0.15
	var Input_Length : float = Movement_Input.length()
	if Input_Length < INPUT_DEADZONE:
		Movement_Input = Vector2.ZERO
	elif Input_Length > 1.0:
		# clamp diagonal vectors so magnitude never exceeds 1
		Movement_Input = Movement_Input.normalized()
	# ---------------------------

	var Horizontal_Movement : Vector2 = Vector2(velocity.x, velocity.z)
	Is_Sprinting = Input.is_action_pressed("Sprint")
	emit_signal("Running", Is_Sprinting)
	
	var Target_Speed : float = Sprint_Speed if Is_Sprinting else Base_Speed
	var t : float = clamp(Transition_Speed * delta, 0.0, 1.0)
	Current_Speed = lerp(Current_Speed , Target_Speed, t)
	
	
	
	# use length() for a physically-meaningful speed value
	Speed = Horizontal_Movement.length()
	emit_signal("Player_Speed", Speed)

	if Movement_Input != Vector2.ZERO and _Release_Hold <= 0.0:
		var Max_Speed : float = Current_Speed
		# Movement is your current velocity scaled to base speed (used for rotation)
		var Movement : Vector2 = Horizontal_Movement / Base_Speed
		const ROT_SPEED : float = 16.0  # tweak: higher = faster turn
		var move_dir : Vector2 = Movement

		if ray.is_colliding():
			var normal: Vector3 = ray.get_collision_normal()
			var surf_basis: Basis = Basis.looking_at(normal, Vector3.UP)
			var euler: Vector3 = surf_basis.get_euler() * 180.0 / PI
			
			$Mesh.rotation.y = lerp_angle($Mesh.rotation.y, deg_to_rad(euler.y + 180), clamp(ROT_SPEED * delta, 0.0, 1.0))
			
		elif move_dir.length() > 0.001:
			var target: float = wrapf(-move_dir.angle() + deg_to_rad(-90.0), 0.0, TAU)
			$Mesh.rotation.y = lerp_angle($Mesh.rotation.y, target, clamp(ROT_SPEED * delta, 0.0, 1.0))

		# apply acceleration using normalized/clamped Movement_Input
		Horizontal_Movement += Movement_Input * Max_Speed * Movement_Acceleration * delta
		Horizontal_Movement = Horizontal_Movement.limit_length(Max_Speed)

		velocity.x = Horizontal_Movement.x
		velocity.z = Horizontal_Movement.y

	else:
		if is_on_floor():
			Horizontal_Movement = Horizontal_Movement.move_toward(Vector2.ZERO, Base_Speed * Movement_Deceleration * delta)
			velocity.x = Horizontal_Movement.x
			velocity.z = Horizontal_Movement.y

func Climb_Logic(delta: float) -> void:
	# Camera-relative horizontal input, reused for the grip direction tests
	var Movement_Input : Vector2 = Input.get_vector("Left", "Right", "Forward", "Backward")
	var Cam_Basis: Basis = Player_Camera.global_basis
	var World_Move_Direction: Vector3 = Cam_Basis.x * Movement_Input.x + Cam_Basis.z * Movement_Input.y   # screen-style Y: W = -1, so basis.z * -1 = camera forward
	var World_Horizontal: Vector3 = Vector3(World_Move_Direction.x, 0.0, World_Move_Direction.z)
	var Has_Input: bool = World_Horizontal.length_squared() > 0.01
	if Has_Input:
		World_Horizontal = World_Horizontal.normalized()

	if not Is_Gripping:
		# Auto-grip: walking into, or jumping into, a climbable surface
		if ray.is_colliding() and Has_Input:
			var Surface_Normal: Vector3 = ray.get_collision_normal()
			var Toward_Surface: Vector3 = Vector3(-Surface_Normal.x, 0.0, -Surface_Normal.z)
			if Toward_Surface.length_squared() > 0.01 and World_Horizontal.dot(Toward_Surface.normalized()) >= Grip_Input_Dot:
				_Grip_Normal = Surface_Normal
				Is_Gripping = true
				_Jumps_Used = 0   # grabbing a surface restores your jumps
				Climb_Move(delta)
		return

	# --- Already gripping: hold, release, or keep climbing ---
	if not ray.is_colliding():
		Is_Gripping = false   # surface ended / walked off an edge
		return

	var New_Normal: Vector3 = ray.get_collision_normal()
	var Tilt_Degrees: float = rad_to_deg(acos(clamp(_Grip_Normal.dot(New_Normal), -1.0, 1.0)))
	if Tilt_Degrees > Max_Grip_Tilt_Degrees:
		Is_Gripping = false   # surface changed too much — slipped off
		return
	_Grip_Normal = New_Normal   # follow the curve beneath you

	# Grounded and not pressing toward the surface: let go and walk away
	if is_on_floor():
		var Toward_Surface: Vector3 = Vector3(-_Grip_Normal.x, 0.0, -_Grip_Normal.z)
		var Pressing_Toward_Surface: bool = World_Horizontal.dot(Toward_Surface.normalized()) >= Grip_Input_Dot
		if not Pressing_Toward_Surface:
			Is_Gripping = false   # let go and walk away
			return

	Climb_Move(delta)

func Climb_Move(delta: float) -> void:
	# Surface basis: "up" prefers world up projected onto the grip plane, so W
	# always climbs up walls and trunks no matter the camera pitch. Flat
	# surfaces (floor/ceiling) fall back to camera-forward projected.
	var Cam_Forward: Vector3 = -Player_Camera.global_basis.z
	var World_Up_Projected: Vector3 = Vector3.UP - _Grip_Normal * Vector3.UP.dot(_Grip_Normal)
	var Cam_Fwd_Projected: Vector3 = Cam_Forward - _Grip_Normal * Cam_Forward.dot(_Grip_Normal)
	var Grip_Up: Vector3
	if World_Up_Projected.length_squared() > 0.001:
		Grip_Up = World_Up_Projected.normalized()
	elif Cam_Fwd_Projected.length_squared() > 0.001:
		Grip_Up = Cam_Fwd_Projected.normalized()
	else:
		Grip_Up = Vector3.UP
	# "Right" = camera right projected onto the plane, so A/D steer relative to
	# where the camera faces instead of a world-fixed axis.
	var Cam_Right: Vector3 = Player_Camera.global_basis.x
	var Grip_Right: Vector3 = Cam_Right - _Grip_Normal * Cam_Right.dot(_Grip_Normal)
	if Grip_Right.length_squared() < 0.001:
		Grip_Right = Grip_Up.cross(_Grip_Normal)
	Grip_Right = Grip_Right.normalized()
	var Movement_Input: Vector2 = Input.get_vector("Left", "Right", "Forward", "Backward")
	var Climb_Direction: Vector3 = Grip_Right * Movement_Input.x - Grip_Up * Movement_Input.y   # screen-style Y: Forward = -1
	if Climb_Direction.length_squared() > 0.0001:
		Climb_Direction = Climb_Direction.normalized()
	# Tangential travel plus a constant push into the surface to keep contact.
	velocity = Climb_Direction * Climb_Speed - _Grip_Normal * Grip_Stick_Speed
	var Tangential: Vector3 = velocity + _Grip_Normal * Grip_Stick_Speed
	Player_Speed.emit(Tangential.length())
	# Face the surface so the DetectClimbable ray (child of $Mesh) stays on it.
	# Mesh forward is -Z; the yaw aiming -Z at the surface is atan2(n.x, n.z).
	const GRIP_ROT_SPEED: float = 16.0
	var Surface_Horizontal_Length_Squared: float = _Grip_Normal.x * _Grip_Normal.x + _Grip_Normal.z * _Grip_Normal.z
	if Surface_Horizontal_Length_Squared > 0.01:
		var Target_Yaw: float = atan2(_Grip_Normal.x, _Grip_Normal.z)
		$Mesh.rotation.y = lerp_angle($Mesh.rotation.y, Target_Yaw, clamp(GRIP_ROT_SPEED * delta, 0.0, 1.0))
		# Optional: gently swing the camera behind the player so it also faces the
		# surface. camera_controler.gd rotates this same parent node for mouse look.
		if Auto_Orient_Camera and Movement_Input.length_squared() > 0.01:
			var spring_arm: Node3D = Player_Camera.get_parent() as Node3D
			if spring_arm != null:
				spring_arm.rotation.y = lerp_angle(spring_arm.rotation.y, Target_Yaw, clamp(Camera_Orient_Speed * delta, 0.0, 1.0))

func Release_Grip() -> void:
	Is_Gripping = false
	# Squirrel leap: kick away from the surface and up
	velocity = _Grip_Normal * Release_Push_Speed + Vector3.UP * Release_Up_Speed
	_Jump_Buffer_Timer = 0.0
	_Jumps_Used = 1   # the leap spent one jump — the air jump is still available

func Jump_Logic(delta: float) -> void:
	# --- Grounded / coyote bookkeeping ---
	if is_on_floor():
		_Jumps_Used = 0
		_Coyote_Timer = Coyote_Time
	else:
		_Coyote_Timer = maxf(_Coyote_Timer - delta, 0.0)

	# --- Buffer the press, then try to spend it ---
	if Input.is_action_just_pressed("Jump"):
		_Jump_Buffer_Timer = Jump_Buffer_Time
	else:
		_Jump_Buffer_Timer = maxf(_Jump_Buffer_Timer - delta, 0.0)

	if _Jump_Buffer_Timer > 0.0:
		if Is_Gripping:
			Release_Grip()   # jump off the surface; the buffer is consumed inside
		elif is_on_floor() or _Coyote_Timer > 0.0:
			velocity.y = -jump_velocity
			_Jumps_Used = 1  # first jump spent
			_Coyote_Timer = 0.0
			_Jump_Buffer_Timer = 0.0
		elif _Jumps_Used < Max_Jumps:
			velocity.y = -jump_velocity * Double_Jump_Strength
			_Jumps_Used += 1
			_Jump_Buffer_Timer = 0.0

	# --- Gravity (skipped while gripping a surface) ---
	if not Is_Gripping:
		var Gravity : float = jump_gravity if velocity.y > 0.0 else fall_gravity
		velocity.y -= Gravity * delta
