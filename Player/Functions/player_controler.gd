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
## Constant push into the surface so move_and_slide keeps contact.
## NOTE: no longer applied. Contact is now held by Climb_Snap() via the grip ray, so
## the capsule is never wedged into the climbable trimesh. Kept for reference/tuning.
@export var Grip_Stick_Speed: float = 2.0
## Kick away from the surface when jumping off.
@export var Release_Push_Speed: float = 5.0
## Upward boost when jumping off.
@export var Release_Up_Speed: float = 4.0
## Release the grip if the surface normal changes more than this in one frame (slipped).
@export var Max_Grip_Tilt_Degrees: float = 60.0
## Gently swing the camera behind the player while gripping so it faces the surface.
@export var Auto_Orient_Camera: bool = true
## How fast the camera auto-orientation follows (higher = snappier).
@export var Camera_Orient_Speed: float = 4.0
## How strongly movement input must point toward the surface to start a grip (0-1).
@export_range(0.0, 1.0) var Grip_Input_Dot: float = 0.25
## How far beyond the capsule radius the grip snap holds the player from the surface.
@export var Climb_Contact_Gap: float = 0.02
## Max distance (along the grip ray) at which a grip may auto-start. Keeping this close to
## the contact distance means the player walks into the wall first, so the snap only eases
## the last few centimetres instead of teleporting them across the whole gap.
@export var Grip_Start_Reach: float = 0.45
## Seconds over which the grip snap eases the player onto the surface after auto-grip.
@export var Climb_Grip_Transition_Time: float = 0.12
## How fast the eased snap approaches the surface during the transition (higher = snappier).
@export var Climb_Snap_Approach_Speed: float = 4.0

@onready var jump_velocity : float = ((2.0 * jump_height) / jump_time_to_peak) * -1.0
@onready var jump_gravity : float = ((-2.0 * jump_height) / (jump_time_to_peak * jump_time_to_peak)) * -1.0
@onready var fall_gravity : float = ((-2.0 * jump_height) / (jump_time_to_descent * jump_time_to_descent)) * -1.0

@onready var Player_Camera : Camera3D = $"Camera Controler/Camera3D"

const CLIMBABLE_LAYER_INDEX: int = 3
const CLIMBABLE_LAYER_MASK: int = 1 << (CLIMBABLE_LAYER_INDEX - 1)
## The world/ground shares collision bit 1 with the player, so the floor ray uses bit 1.
const WORLD_LAYER_MASK: int = 1

@onready var tree_node: Node = get_node_or_null("../Mesh/ClimbeableTree")
## Primary grip ray (DetectClimbable) — the ONLY ray allowed to start a climb.
@onready var ray: RayCast3D = get_node("Mesh/DetectClimbable") as RayCast3D
## Secondary grip ray (SecondaryDetectClimbable), fired low near the feet. Assists only:
## it can release a grip but never starts one, so it cannot feed back into auto-gripping.
@onready var secondary_ray: RayCast3D = get_node_or_null("Mesh/SecondaryDetectClimbable") as RayCast3D
## Downward floor ray (DetectFloor). Assists only: it releases a grip once the player has
## left the ground and then touches it again. It never starts a climb.
@onready var floor_ray: RayCast3D = get_node_or_null("Mesh/DetectFloor") as RayCast3D
## Two offset aim raycasts that drive the walk-to-face mesh rotation. Averaging their
## collision normals (the bisector) gives a stable facing direction at box corners, where a
## single ray's normal flips between the two faces and causes a rotation feedback loop.
@onready var aim_ray_1: RayCast3D = get_node_or_null("Mesh/AimRay1") as RayCast3D
@onready var aim_ray_2: RayCast3D = get_node_or_null("Mesh/AimRay2") as RayCast3D

var _Jumps_Used: int = 0
var _Coyote_Timer: float = 0.0
var _Jump_Buffer_Timer: float = 0.0

var Is_Gripping: bool = false
var _Prev_Gripping: bool = false
var _Release_Hold: float = 0.0
var _Grip_Normal: Vector3 = Vector3.UP
## Saved collision_mask so it can be restored when the grip ends.
var _Saved_Collision_Mask: int = 0
## Capsule radius, cached in _ready so the grip snap holds the right contact distance.
var _Capsule_Radius: float = 0.3
## Counts down the walk-to-climb transition. While > 0 the snap eases toward the surface
## instead of snapping instantly, so walking into a wall glides onto it (no teleport).
var _Grip_Transition_Timer: float = 0.0
## True once the DetectFloor ray has stopped seeing the ground during this grip. The grip
## only releases on the floor AGAIN after this is set, so starting a climb while already
## standing on the floor does not immediately let go.
var _Floor_Left: bool = false

func _ready() -> void:
	if tree_node == null:
		push_warning("ClimbeableTree not found at ../Mesh/ClimbeableTree — adjust path if needed.")
	if ray == null:
		push_error("RayCast3D not found at Mesh/DetectClimbable — fix path in script.")
		return

	ray.enabled = true
	ray.collision_mask = CLIMBABLE_LAYER_MASK
	ray.force_raycast_update()

	# Secondary climb ray: same climbable mask (bit 3), fired low so it tracks the feet.
	# It never starts a grip (see Climb_Logic); it only helps release one. Bit 3 cannot hit
	# the player (the player sits on bit 1), so no exception is needed here.
	if secondary_ray != null:
		secondary_ray.enabled = true
		secondary_ray.collision_mask = CLIMBABLE_LAYER_MASK
		secondary_ray.force_raycast_update()
	else:
		push_warning("SecondaryDetectClimbable not found under Mesh — secondary grip checks disabled.")

	# Floor ray: world mask (bit 1) so it senses the ground below. The player shares bit 1,
	# so the player's own capsule must be excluded or the ray would hit itself. Its parent is
	# Mesh (a plain Node3D), so exclude_parent cannot help — use add_exception instead.
	if floor_ray != null:
		floor_ray.enabled = true
		floor_ray.collision_mask = WORLD_LAYER_MASK
		floor_ray.add_exception(self)
		floor_ray.force_raycast_update()
	else:
		push_warning("DetectFloor not found under Mesh — floor release checks disabled.")

	# Two aim raycasts: climbable mask, fired forward. Their normals are averaged for a
	# stable facing direction (see _Get_Aim_Normal).
	if aim_ray_1 != null:
		aim_ray_1.enabled = true
		aim_ray_1.collision_mask = CLIMBABLE_LAYER_MASK
	if aim_ray_2 != null:
		aim_ray_2.enabled = true
		aim_ray_2.collision_mask = CLIMBABLE_LAYER_MASK

	# Cache the capsule radius for the grip snap.
	var capsule_radius: float = _Find_Capsule_Radius(self)
	if capsule_radius > 0.0:
		_Capsule_Radius = capsule_radius

	# Set the initial enabled/visible states for every ray (see _Apply_Ray_States).
	_Apply_Ray_States()

## Recursively find a CapsuleShape3D and return its radius (0.0 if none found).
func _Find_Capsule_Radius(node: Node) -> float:
	if node is CollisionShape3D:
		var shape: Shape3D = (node as CollisionShape3D).shape
		if shape is CapsuleShape3D:
			return (shape as CapsuleShape3D).radius
	for child: Node in node.get_children():
		var found: float = _Find_Capsule_Radius(child)
		if found > 0.0:
			return found
	return 0.0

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
	# After the move, hold the capsule at contact distance from the surface using the
	# grip ray. Position-based contact replaces the old velocity stick-push, so the
	# capsule is never swept into the concave trimesh (prevents edge-catching on curves).
	if Is_Gripping:
		Climb_Snap(delta)

## Centralise grip transitions so the collision mask is saved/restored correctly.
func _Set_Gripping(Gripping: bool) -> void:
	if Gripping == Is_Gripping:
		return
	Is_Gripping = Gripping
	if Gripping:
		# Disable collision while climbing. The climbable wall sits on collision bit 1
		# (shared with the world) AND bit 3, so masking out a single bit cannot isolate
		# it. Dropping the mask to 0 stops move_and_slide from ever sweeping the capsule
		# against the concave trimesh; Climb_Snap() keeps contact instead. The grip ray
		# has its own mask (bit 3), so it still detects the surface.
		_Saved_Collision_Mask = collision_mask
		collision_mask = 0
		# Begin the eased walk-to-climb transition, and arm the floor-release edge logic
		# (starting on the floor must not immediately release — see Climb_Logic).
		_Grip_Transition_Timer = Climb_Grip_Transition_Time
		_Floor_Left = false
	else:
		collision_mask = _Saved_Collision_Mask

	# Update ray enabled/visible states for the new grip state (see _Apply_Ray_States).
	_Apply_Ray_States()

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

		var Aim_Normal: Vector3 = _Get_Aim_Normal()
		if Aim_Normal != Vector3.ZERO:
			var surf_basis: Basis = Basis.looking_at(Aim_Normal, Vector3.UP)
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
	# Yaw-only horizontal input, reused for the grip direction tests. Projecting by camera
	# yaw (not the full camera basis) keeps this valid when the camera is pitched fully
	# down/up - the old basis projection collapsed to zero at vertical pitch, which is why
	# climbing stalled until the camera was nudged a few degrees.
	var Movement_Input : Vector2 = Input.get_vector("Left", "Right", "Forward", "Backward").rotated(-Player_Camera.global_rotation.y)
	var World_Horizontal: Vector3 = Vector3(Movement_Input.x, 0.0, Movement_Input.y)
	var Has_Input: bool = World_Horizontal.length_squared() > 0.01
	if Has_Input:
		World_Horizontal = World_Horizontal.normalized()

	if not Is_Gripping:
		# Auto-grip: ONLY the primary DetectClimbable ray may start a climb. The secondary
		# and floor rays never initiate a grip (they only assist/release), so there is no
		# feedback loop between detection and movement.
		if ray.is_colliding() and Has_Input:
			var Surface_Normal: Vector3 = ray.get_collision_normal()
			var Toward_Surface: Vector3 = Vector3(-Surface_Normal.x, 0.0, -Surface_Normal.z)
			if Toward_Surface.length_squared() > 0.01 and World_Horizontal.dot(Toward_Surface.normalized()) >= Grip_Input_Dot:
				# Smooth transition: only start the grip once already near the surface, so the
				# snap eases the last few centimetres instead of teleporting across the gap.
				var Hit_Dist: float = (global_position - ray.get_collision_point()).dot(Surface_Normal)
				if Hit_Dist <= Grip_Start_Reach:
					_Grip_Normal = Surface_Normal
					_Jumps_Used = 0   # grabbing a surface restores your jumps
					_Set_Gripping(true)
					Climb_Move(delta)
		return

	# --- Already gripping: hold, release, or keep climbing ---
	# Refresh the assist rays so this frame's release checks read current results.
	if secondary_ray != null:
		secondary_ray.force_raycast_update()
	if floor_ray != null:
		floor_ray.force_raycast_update()

	# Release if the primary ray loses the surface.
	if not ray.is_colliding():
		_Set_Gripping(false)   # surface ended / walked off an edge
		return
	# Release if the secondary (feet-level) ray no longer sees the climbable surface.
	if secondary_ray != null and not secondary_ray.is_colliding():
		_Set_Gripping(false)   # feet left the climbable surface
		return

	var New_Normal: Vector3 = ray.get_collision_normal()
	var Tilt_Degrees: float = rad_to_deg(acos(clamp(_Grip_Normal.dot(New_Normal), -1.0, 1.0)))
	if Tilt_Degrees > Max_Grip_Tilt_Degrees:
		_Set_Gripping(false)   # surface changed too much - slipped off
		return
	_Grip_Normal = New_Normal   # follow the curve beneath you (and across corner flips)

	# DetectFloor edge logic: at grip start you may already be standing ON the floor, so a
	# colliding floor ray must NOT release immediately. Only after the ray has stopped seeing
	# the ground (you climbed up) AND then sees it again (you climbed back down) does it let go.
	if floor_ray != null:
		if floor_ray.is_colliding():
			if _Floor_Left:
				_Set_Gripping(false)   # returned to the ground after climbing
				return
		else:
			_Floor_Left = true   # left the ground — arm the release

	# Grounded and not pressing toward the surface: let go and walk away
	if is_on_floor():
		var Toward_Surface: Vector3 = Vector3(-_Grip_Normal.x, 0.0, -_Grip_Normal.z)
		var Pressing_Toward_Surface: bool = World_Horizontal.dot(Toward_Surface.normalized()) >= Grip_Input_Dot
		if not Pressing_Toward_Surface:
			_Set_Gripping(false)   # let go and walk away
			return

	Climb_Move(delta)

func Climb_Move(delta: float) -> void:
	# Surface basis: "up" prefers world up projected onto the grip plane, so W
	# always climbs up walls/trunks no matter the camera pitch. Flat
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
	# Tangential travel only — no push into the surface. Contact is held by Climb_Snap()
	# via the ray, so the capsule is never wedged into the climbable trimesh.
	velocity = Climb_Direction * Climb_Speed
	Player_Speed.emit(velocity.length())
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

## Hold the capsule at a fixed contact distance from the gripped surface using the
## grip ray. Corrects ONLY the surface-normal axis, so tangential travel from
## move_and_slide is preserved. During the walk-to-climb transition the correction is
## rate-limited so the player glides onto the wall instead of teleporting; once the
## transition ends the snap is firm, which keeps contact tight on curves.
func Climb_Snap(_delta: float) -> void:
	ray.force_raycast_update()
	if not ray.is_colliding():
		return
	var Hit_Normal: Vector3 = ray.get_collision_normal()
	var Hit_Point: Vector3 = ray.get_collision_point()
	var Desired_Dist: float = _Capsule_Radius + Climb_Contact_Gap
	# Signed distance from the surface to the capsule centre along the normal.
	var Current_Offset: float = (global_position - Hit_Point).dot(Hit_Normal)
	if _Grip_Transition_Timer > 0.0:
		_Grip_Transition_Timer = maxf(_Grip_Transition_Timer - _delta, 0.0)
		# Ease toward the contact distance at a limited approach speed (smooth transition).
		var Target_Offset: float = move_toward(Current_Offset, Desired_Dist, Climb_Snap_Approach_Speed * _delta)
		global_position += Hit_Normal * (Target_Offset - Current_Offset)
	else:
		# Firm snap once transitioned — holds contact on concave/curved surfaces.
		global_position += Hit_Normal * (Desired_Dist - Current_Offset)

func Release_Grip() -> void:
	_Set_Gripping(false)   # restores the collision mask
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


## Stable surface normal for mesh facing. Averages the two aim rays' collision normals (the
## bisector) so the direction does not snap when the player looks across a box corner; falls
## back to a lone ray's normal when only one ray hits.
func _Get_Aim_Normal() -> Vector3:
	if aim_ray_1 != null and aim_ray_1.enabled:
		aim_ray_1.force_raycast_update()
	if aim_ray_2 != null and aim_ray_2.enabled:
		aim_ray_2.force_raycast_update()
	var Normal_Sum: Vector3 = Vector3.ZERO
	var Hit_Count: int = 0
	if aim_ray_1 != null and aim_ray_1.is_colliding():
		Normal_Sum += aim_ray_1.get_collision_normal()
		Hit_Count += 1
	if aim_ray_2 != null and aim_ray_2.is_colliding():
		Normal_Sum += aim_ray_2.get_collision_normal()
		Hit_Count += 1
	if Hit_Count == 0:
		return Vector3.ZERO
	if Hit_Count == 2:
		var Bisector: Vector3 = Normal_Sum / 2.0
		if Bisector.length_squared() > 0.0001:
			return Bisector.normalized()
	# One ray hit (or two opposing normals that cancelled): use the lone hit.
	if aim_ray_1 != null and aim_ray_1.is_colliding():
		return aim_ray_1.get_collision_normal().normalized()
	if aim_ray_2 != null and aim_ray_2.is_colliding():
		return aim_ray_2.get_collision_normal().normalized()
	return Vector3.ZERO

## Enable/disable (and show/hide) each ray for the current state so idle rays cost nothing.
## DetectClimbable stays on (grip detection); the aim rays stay on per the facing spec.
## SecondaryDetectClimbable / DetectFloor only run while gripping (release checks).
func _Apply_Ray_States() -> void:
	_Set_Ray_Alive(ray, true)
	_Set_Ray_Alive(aim_ray_1, true)
	_Set_Ray_Alive(aim_ray_2, true)
	_Set_Ray_Alive(secondary_ray, Is_Gripping)
	_Set_Ray_Alive(floor_ray, Is_Gripping)

func _Set_Ray_Alive(target: RayCast3D, active: bool) -> void:
	if target == null:
		return
	target.enabled = active
	target.visible = active
