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
## Upper bound for trusting the main grip ray when NO corner transition was found.
## Normal changes up to this many degrees are accepted as an immediate surface update
## (legacy behaviour). It no longer releases the grip by itself — a 90-degree change may
## be a valid corner and is handled by the virtual-corner system instead.
@export var Max_Grip_Tilt_Degrees: float = 105.0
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

@export_group("Virtual Corners")
## Speed at which the controller walks the player to the arc start during a corner transition.
@export var Corner_Approach_Speed: float = 5.0
## Reject the corner candidate if the player is farther than this from the arc start point.
@export var Corner_Approach_Max_Distance: float = 0.9
## Duration of the circular turn around the shared edge (eased with smoothstep).
@export var Corner_Transition_Duration: float = 0.20
## How long a contact loss (ray miss with no corner found) may persist before releasing.
@export var Corner_Contact_Grace_Time: float = 0.12
## Reject corner candidates whose face angle is below this (too shallow to be a corner).
@export var Min_Corner_Angle_Degrees: float = 25.0
## Reject corner candidates whose face angle is above this (too flat / opposing faces).
@export var Max_Corner_Angle_Degrees: float = 145.0
## Per-frame normal changes up to this count as smooth surface following (not a corner).
## Curved geometry updates gradually; larger changes trigger corner validation instead.
@export var Smooth_Surface_Max_Normal_Step_Degrees: float = 20.0
## Reject the corner if either detected hit point is farther than this from the calculated
## shared edge (the two planes must describe faces that actually meet near the player).
@export var Max_Hit_Distance_From_Edge: float = 0.9
## While the player is within this distance of a recently completed corner's shared edge,
## a new corner candidate on that same edge is suppressed. After a turn the player hugs the
## edge and the main ray grazes it, flipping normals between the two faces - without this
## guard the corner system re-triggers a turn back around the same edge every frame.
@export var Corner_Reentry_Suppress_Distance: float = 0.5
## How long after a corner completes the re-entry guard stays armed. The flicker loop the
## guard was built for was frame-immediate, and the edge-graze ignore already kills the
## degenerate normals, so a deliberate re-entry (fall off, come back, steer into the edge)
## always takes longer than this window and stays allowed once it expires.
@export var Corner_Reentry_Guard_Time: float = 0.35
## Main-ray hits landing within this distance of a recent corner edge are treated as
## degenerate edge grazes (the reported normal is untrustworthy) and ignored for surface
## updates, in both the smooth-update path and the fallback path.
@export var Corner_Edge_Graze_Epsilon: float = 0.15
## Corner turns require the matching lateral key: A for left, D for right.
## Diagonal input counts; Forward/Backward alone cannot initiate a turn.
@export var Corner_Turn_Key_Threshold: float = 0.3
## Temporary distance to inset the main/secondary grip-ray origins into the destination
## face after a virtual corner. The player itself is NOT moved by this offset.
@export_range(0.0, 0.25, 0.005) var Corner_Grip_Ray_Inset: float = 0.08
## Diagnostic watchdog time for how long the temporary ray inset has been active while
## waiting for the original ray positions to reacquire the destination face. When this time
## expires, a warning is logged ONCE; the inset remains active while its live rays maintain
## valid contact. The normal grip-contact grace timer still controls genuine contact loss.
@export_range(0.1, 30.0, 0.1) var Corner_Grip_Ray_Reacquire_Timeout: float = 5.0
## Original-position checks must hit a face whose normal is within this angle of the new
## grip normal; hitting the same collider's old face or a seam is not sufficient.
@export_range(1.0, 90.0, 1.0) var Corner_Grip_Ray_Reacquire_Normal_Tolerance_Degrees: float = 25.0

@onready var jump_velocity : float = ((2.0 * jump_height) / jump_time_to_peak) * -1.0
@onready var jump_gravity : float = ((-2.0 * jump_height) / (jump_time_to_peak * jump_time_to_peak)) * -1.0
@onready var fall_gravity : float = ((-2.0 * jump_height) / (jump_time_to_descent * jump_time_to_descent)) * -1.0

@onready var Player_Camera : Camera3D = $"Camera Controler/Camera3D"

const CLIMBABLE_LAYER_INDEX: int = 3
const CLIMBABLE_LAYER_MASK: int = 1 << (CLIMBABLE_LAYER_INDEX - 1)
## The world/ground shares collision bit 1 with the player, so the floor ray uses bit 1.
const WORLD_LAYER_MASK: int = 1

@onready var tree_node: Node = get_node_or_null("../Mesh/ClimbeableTree")
## Controller-owned probe frame. All climb rays live under this node so their query
## directions are set by the controller, never by the rotating visual Mesh.
@onready var climb_probe: Node3D = get_node_or_null("ClimbProbe")
## Primary grip ray (DetectClimbable) — the ONLY ray allowed to start a climb.
@onready var ray: RayCast3D = get_node_or_null("ClimbProbe/DetectClimbable") as RayCast3D
## Secondary grip ray (SecondaryDetectClimbable), fired low near the feet. Assists only:
## it can contribute contact evidence but never starts one, so it cannot feed back into
## auto-gripping. A single miss is no longer an instant release (grace period instead).
@onready var secondary_ray: RayCast3D = get_node_or_null("ClimbProbe/SecondaryDetectClimbable") as RayCast3D
## Downward floor ray (DetectFloor). Assists only: it releases a grip once the player has
## left the ground and then touches it again. It never starts a climb and is never a
## corner detector.
@onready var floor_ray: RayCast3D = get_node_or_null("ClimbProbe/DetectFloor") as RayCast3D
## Leading corner probes: offset to the sides and aimed ~30 degrees INWARD (toward the
## opposite side). The adjacent face of a convex corner is occluded from the current face's
## side, so the probes rely on their lateral offset: once the player is within ~0.3 of the
## edge, the side probe is already past the corner plane and its inward-aimed ray sees the
## adjacent face's front. They detect candidates; they never set _Grip_Normal directly.
@onready var corner_left: RayCast3D = get_node_or_null("ClimbProbe/CornerProbeLeft") as RayCast3D
@onready var corner_right: RayCast3D = get_node_or_null("ClimbProbe/CornerProbeRight") as RayCast3D
## Two offset aim raycasts that drive the walk-to-face mesh rotation. Averaging their
## collision normals (the bisector) gives a stable facing direction at box corners, where a
## single ray's normal flips between the two faces and causes a rotation feedback loop.
## They are NOT used to select the active climbing surface.
@onready var aim_ray_1: RayCast3D = get_node_or_null("ClimbProbe/AimRay1") as RayCast3D
@onready var aim_ray_2: RayCast3D = get_node_or_null("ClimbProbe/AimRay2") as RayCast3D

var _Jumps_Used: int = 0
var _Coyote_Timer: float = 0.0
var _Jump_Buffer_Timer: float = 0.0

var Is_Gripping: bool = false
var _Prev_Gripping: bool = false
var _Release_Hold: float = 0.0
## The surface currently controlling climbing: point on the face, outward normal, and the
## physics body it belongs to. All three are captured together at grip start and only
## change through deliberate surface updates or completed corner transitions.
var _Grip_Point: Vector3 = Vector3.ZERO
var _Grip_Normal: Vector3 = Vector3.UP
var _Grip_Collider: Object = null
## Temporary contact-loss timer. A single ray miss is not an immediate release.
var _Contact_Lost_Timer: float = 0.0
## Debug history for the current contact-loss grace window. Captures the first failing
## frame and every ray source that failed at least once before grip release/recovery.
var _Contact_Loss_Initial_Details: String = ""
var _Contact_Loss_Failed_Sources: Array[String] = []
## Virtual corner transition state. The active surface changes ONLY when a corner
## transition is deliberately begun and completed — a ray changing its hit is not, by
## itself, permission to switch surfaces.
var _Corner_Phase: CornerPhase = CornerPhase.NONE
var _Corner_Edge_Point: Vector3 = Vector3.ZERO
var _Corner_Edge_Axis: Vector3 = Vector3.UP
var _Corner_From_Normal: Vector3 = Vector3.UP
var _Corner_To_Normal: Vector3 = Vector3.UP
var _Corner_Angle: float = 0.0
var _Corner_Radius: float = 0.0
var _Corner_Progress: float = 0.0
## Direction from the shared edge into the destination face, captured from the successful
## corner probe's hit point. Used only to position the grip-ray origins temporarily.
var _Corner_Grip_Ray_Inset_Direction: Vector3 = Vector3.ZERO
## Original local transforms of the two grip rays, cached once so offsets never accumulate.
var _Main_Grip_Ray_Original_Transform: Transform3D = Transform3D.IDENTITY
var _Secondary_Grip_Ray_Original_Transform: Transform3D = Transform3D.IDENTITY
var _Grip_Ray_Original_Transforms_Cached: bool = false
## Temporary post-corner ray offset state. A direct physics query checks whether the saved
## original ray paths now hit the destination face before the original transforms are restored.
var _Corner_Grip_Ray_Offset_Active: bool = false
var _Corner_Grip_Ray_Offset_Local: Vector3 = Vector3.ZERO
var _Corner_Grip_Ray_Reacquire_Timer: float = 0.0
## Prevent the reacquisition watchdog from printing the same warning every physics frame.
var _Corner_Grip_Ray_Timeout_Warned: bool = false
## Corner re-entry guard: the shared edge of the most recently completed corner transition.
## A new corner candidate lying near this edge is suppressed while the player still hugs it,
## so a degenerate main-ray hit on the edge cannot immediately re-trigger a turn back.
var _Last_Corner_Collider: Object = null
var _Last_Corner_Edge_Point: Vector3 = Vector3.ZERO
var _Last_Corner_Edge_Axis: Vector3 = Vector3.UP
## Seconds-timestamp the most recent corner completed; opens the re-entry guard window.
var _Last_Corner_Time_Sec: float = -10.0
## Capsule radius, cached in _ready so the grip snap holds the right contact distance.
var _Capsule_Radius: float = 0.3
## The climbable body currently ignored via collision exception while gripping.
var _Grip_Physics_Body: PhysicsBody3D = null
## Counts down the walk-to-climb transition. While > 0 the snap eases toward the surface
## instead of snapping instantly, so walking into a wall glides onto it (no teleport).
var _Grip_Transition_Timer: float = 0.0
## True once the DetectFloor ray has stopped seeing the ground during this grip. The grip
## only releases on the floor AGAIN after this is set, so starting a climb while already
## standing on the floor does not immediately let go.
var _Floor_Left: bool = false
## Dev diagnostics: throttled message timestamps and the 1 Hz status-line accumulator.
var _Dev_Throttle_Times: Dictionary = {}
var _Dev_Heartbeat_Timer: float = 0.0

enum CornerPhase {
	NONE,
	APPROACH_EDGE,
	TURN_AROUND_EDGE
}
## Dev diagnostics: phase names indexed by CornerPhase value (GDScript 4 enums have no .keys member).
const _Dev_Phase_Names: Array[String] = ["NONE", "APPROACH_EDGE", "TURN_AROUND_EDGE"]

func _ready() -> void:
	if tree_node == null:
		push_warning(_Dev_Time_Prefix() + "ClimbeableTree not found at ../Mesh/ClimbeableTree — adjust path if needed.")
	if climb_probe == null:
		push_error(_Dev_Time_Prefix() + "ClimbProbe node not found under PlayerControler — the climb rays must live under it.")
		return
	if ray == null:
		push_error(_Dev_Time_Prefix() + "RayCast3D not found at ClimbProbe/DetectClimbable — fix path in script/scene.")
		return

	# Cache the complete local transforms once. Later corner offsets are always applied
	# relative to these originals and restored from them, so no positional drift can build up.
	_Main_Grip_Ray_Original_Transform = ray.transform
	if secondary_ray != null:
		_Secondary_Grip_Ray_Original_Transform = secondary_ray.transform
	_Grip_Ray_Original_Transforms_Cached = true

	ray.enabled = true
	ray.collision_mask = CLIMBABLE_LAYER_MASK
	ray.force_raycast_update()

	# Secondary climb ray: same climbable mask (bit 3), fired low so it tracks the feet.
	# It never starts a grip (see Climb_Logic); it only contributes contact evidence.
	# Bit 3 cannot hit the player (the player sits on bit 1), so no exception is needed here.
	if secondary_ray != null:
		secondary_ray.enabled = true
		secondary_ray.collision_mask = CLIMBABLE_LAYER_MASK
		secondary_ray.force_raycast_update()
	else:
		push_warning(_Dev_Time_Prefix() + "SecondaryDetectClimbable not found under ClimbProbe — secondary grip checks disabled.")

	# Floor ray: world mask (bit 1) so it senses the ground below. The player shares bit 1,
	# so the player's own capsule must be excluded or the ray would hit itself — use add_exception.
	if floor_ray != null:
		floor_ray.enabled = true
		floor_ray.collision_mask = WORLD_LAYER_MASK
		floor_ray.add_exception(self)
		floor_ray.force_raycast_update()
	else:
		push_warning(_Dev_Time_Prefix() + "DetectFloor not found under ClimbProbe — floor release checks disabled.")

	# Corner probes: climbable mask (bit 3), offset to the sides, aimed inward. Enabled state
	# is managed by _Apply_Ray_States (they only run while gripping).
	if corner_left != null:
		corner_left.enabled = true
		corner_left.collision_mask = CLIMBABLE_LAYER_MASK
		corner_left.force_raycast_update()
	else:
		push_warning(_Dev_Time_Prefix() + "CornerProbeLeft not found under ClimbProbe — left corner detection disabled.")
	if corner_right != null:
		corner_right.enabled = true
		corner_right.collision_mask = CLIMBABLE_LAYER_MASK
		corner_right.force_raycast_update()
	else:
		push_warning(_Dev_Time_Prefix() + "CornerProbeRight not found under ClimbProbe — right corner detection disabled.")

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
	# 1 Hz diagnostic status line while Dev_Print is on (see _Dev_Status_Line).
	if Dev_Print:
		_Dev_Heartbeat_Timer += delta
		if _Dev_Heartbeat_Timer >= 1.0:
			_Dev_Heartbeat_Timer = 0.0
			_Dev_Status_Line()
	# Point the probe frame BEFORE any ray logic runs this tick: toward the active surface
	# while gripping, toward camera-relative movement intent otherwise. The mesh may rotate
	# freely for visuals without changing query directions.
	_Update_Probe_Frame()

	Climb_Logic(delta)
	# Detect a grip release this frame; hold the mesh facing briefly so the
	# climb-to-ground transition eases out instead of snapping to a new target.
	if _Prev_Gripping and not Is_Gripping:
		_Release_Hold = 0.05
	_Prev_Gripping = Is_Gripping
	_Release_Hold = maxf(0.0, _Release_Hold - delta)
	if not Is_Gripping:
		Movement_Logic(delta)
	Jump_Logic(delta)

	if _Corner_Phase != CornerPhase.NONE:
		# The virtual path owns the player's position this tick. Run a no-input physics step
		# (ordinary world geometry still collides; the gripped body is excluded), then advance
		# the corner. Climb_Snap() is skipped so nothing fights the arc.
		velocity = Vector3.ZERO
		move_and_slide()
		_Update_Virtual_Corner(delta)
		return

	move_and_slide()
	# After the move, hold the capsule at contact distance from the surface using the
	# CACHED grip sample chosen earlier this tick (no second uncontrolled ray refresh).
	if Is_Gripping:
		Climb_Snap(delta)

## Centralise grip transitions so the collision exception and ray states are handled correctly.
func _Set_Gripping(Gripping: bool, Reason: String = "") -> void:
	if Gripping == Is_Gripping:
		return
	Is_Gripping = Gripping
	if Gripping:
		# Ignore ONLY the gripped physics body via a collision exception instead of dropping
		# collision_mask to 0. The player keeps colliding with ordinary world geometry (floor,
		# other bodies), so test_move() during corner transitions can still block the path, and
		# the grounded walk-away rule below can actually fire. The climb rays have their own
		# masks and are unaffected by body exceptions.
		_Grip_Transition_Timer = Climb_Grip_Transition_Time
		_Floor_Left = false
		_Contact_Lost_Timer = 0.0
		_Contact_Loss_Initial_Details = ""
		_Contact_Loss_Failed_Sources.clear()
		_Ignore_Active_Climb_Body()
	else:
		_Restore_Corner_Grip_Ray_Offset("grip ended")
		_Restore_Active_Climb_Body()
		_Corner_Phase = CornerPhase.NONE
		_Corner_Progress = 0.0
		_Contact_Lost_Timer = 0.0
		_Contact_Loss_Initial_Details = ""
		_Contact_Loss_Failed_Sources.clear()
		_Grip_Collider = null

	# Update ray enabled/visible states for the new grip state (see _Apply_Ray_States).
	_Apply_Ray_States()
	if Gripping:
		_Dev("GRIP START  collider=" + _Collider_Name(_Grip_Collider) + " normal=" + str(_Grip_Normal) + " point=" + str(_Grip_Point))
	else:
		_Dev("GRIP END    reason=" + (Reason if Reason != "" else "unspecified"))

## Add a collision exception for the body currently gripped so move_and_slide/test_move
## never sweep the capsule against it (prevents edge-catching on concave trimeshes).
func _Ignore_Active_Climb_Body() -> void:
	_Grip_Physics_Body = _Grip_Collider as PhysicsBody3D
	if _Grip_Physics_Body != null and is_instance_valid(_Grip_Physics_Body):
		add_collision_exception_with(_Grip_Physics_Body)

## Remove the collision exception when the grip ends.
func _Restore_Active_Climb_Body() -> void:
	if is_instance_valid(_Grip_Physics_Body):
		remove_collision_exception_with(_Grip_Physics_Body)
	_Grip_Physics_Body = null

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
		# Auto-grip: ONLY the primary DetectClimbable ray may start a climb. The secondary,
		# floor and corner rays never initiate a grip, so there is no feedback loop between
		# detection and movement. Capture the whole active surface (point, normal, collider)
		# together before the grip starts.
		if ray.is_colliding() and Has_Input:
			var Surface_Normal: Vector3 = ray.get_collision_normal()
			var Toward_Surface: Vector3 = Vector3(-Surface_Normal.x, 0.0, -Surface_Normal.z)
			if Toward_Surface.length_squared() > 0.01 and World_Horizontal.dot(Toward_Surface.normalized()) >= Grip_Input_Dot:
				# Smooth transition: only start the grip once already near the surface, so the
				# snap eases the last few centimetres instead of teleporting across the gap.
				var Hit_Dist: float = (global_position - ray.get_collision_point()).dot(Surface_Normal)
				if Hit_Dist <= Grip_Start_Reach:
					_Grip_Point = ray.get_collision_point()
					_Grip_Normal = Surface_Normal.normalized()
					_Grip_Collider = ray.get_collider()
					_Set_Probe_Facing(-_Grip_Normal)
					_Jumps_Used = 0   # grabbing a surface restores your jumps
					_Set_Gripping(true)
					Climb_Move(delta)
		return

	# --- Already gripping ---
	# While a virtual corner transition is active, the corner updater owns position and
	# normal; skip all surface/contact processing this tick.
	if _Corner_Phase != CornerPhase.NONE:
		return

	# Refresh the assist rays so this frame's checks read current results.
	if secondary_ray != null:
		secondary_ray.force_raycast_update()
	if floor_ray != null:
		floor_ray.force_raycast_update()

	# 1. Accept only a smooth continuation of the active face (small normal step on the
	#    same collider). A large change is NOT accepted here — corner validation gets a chance.
	var Surface_Updated: bool = _Try_Update_Active_Surface_From_Main_Ray()

	# If a corner recently offset the grip-ray origins, test their SAVED original paths.
	# Restore the exact original transforms only after those paths both see the destination
	# collider/face. The helper also force-refreshes the real rays after any restoration.
	_Update_Corner_Grip_Ray_Reacquisition(delta)

	# 2. The main ray did not smoothly continue → look for the adjacent face with the
	#    leading corner probes (leading side first based on steering direction).
	var Corner_Started: bool = false
	if not Surface_Updated:
		Corner_Started = _Try_Find_Corner_Candidate()

	# 3. Fallback: the main ray itself already sees a face on the same collider. Offer it as
	#    a corner candidate; if corner validation fails but the change is within the legacy
	#    tilt cap, accept it as an immediate surface update (prevents the stored normal from
	#    going stale on faceted geometry where no corner exists).
	if not Surface_Updated and not Corner_Started:
		if ray.is_colliding() and ray.get_collider() == _Grip_Collider:
			var Hit_Point: Vector3 = ray.get_collision_point()
			if _Distance_To_Last_Corner_Edge(Hit_Point, _Grip_Collider) <= Corner_Edge_Graze_Epsilon:
				# Degenerate hit exactly on the recent corner's shared edge: the reported
				# normal flips between the two faces, so do not trust it for a surface update.
				_Dev_Throttled("edge_graze_fb", "fallback skipped: main ray hit grazes the recent corner edge")
			else:
				var Hit_Normal: Vector3 = ray.get_collision_normal().normalized()
				var Angle_Degrees: float = rad_to_deg(acos(clamp(_Grip_Normal.dot(Hit_Normal), -1.0, 1.0)))
				if Angle_Degrees <= Max_Grip_Tilt_Degrees:
					_Grip_Point = Hit_Point
					_Grip_Normal = Hit_Normal
					_Dev_Throttled("fallback_ok", "fallback update accepted: step " + str(snappedf(Angle_Degrees, 0.1)) + " deg (cap " + str(Max_Grip_Tilt_Degrees) + ") on " + _Collider_Name(_Grip_Collider))
				else:
					_Dev_Throttled("fallback_no", "fallback rejected: step " + str(snappedf(Angle_Degrees, 0.1)) + " deg > cap " + str(Max_Grip_Tilt_Degrees) + " - contact-loss path decides release")

	# 4. Contact evidence: STRICT two-ray rule - the grip survives only while BOTH the main
	#    DetectClimbable ray AND the SecondaryDetectClimbable ray see the gripped collider. A
	#    miss on either ray stops the climb once the grace period expires. This kills the
	#    lip-hang: past a box's top edge the main ray misses, so the grip releases instead of
	#    being held alive by the secondary ray alone. Corner transitions are unaffected (the
	#    corner phase resets the contact timer itself). If the secondary ray is absent from the
	#    scene, fall back to main-ray-only contact so climbing still works.
	var Main_Contact: bool = ray.is_colliding() and ray.get_collider() == _Grip_Collider
	var Support_Hit: bool = true
	if secondary_ray != null:
		Support_Hit = secondary_ray.is_colliding() and secondary_ray.get_collider() == _Grip_Collider
	_Update_Contact_Loss(delta, Main_Contact and Support_Hit)

	if not Is_Gripping or _Corner_Phase != CornerPhase.NONE:
		return

	# DetectFloor edge logic: at grip start you may already be standing ON the floor, so a
	# colliding floor ray must NOT release immediately. Only after the ray has stopped seeing
	# the ground (you climbed up) AND then sees it again (you climbed back down) does it let go.
	if floor_ray != null:
		if floor_ray.is_colliding():
			if _Floor_Left:
				_Set_Gripping(false, "returned to the ground after climbing")
				return
		else:
			_Floor_Left = true   # left the ground — arm the release

	# Grounded and not pressing toward the surface: let go and walk away
	if is_on_floor():
		var Toward_Surface: Vector3 = Vector3(-_Grip_Normal.x, 0.0, -_Grip_Normal.z)
		var Pressing_Toward_Surface: bool = World_Horizontal.dot(Toward_Surface.normalized()) >= Grip_Input_Dot
		if not Pressing_Toward_Surface:
			_Set_Gripping(false, "walked away (grounded, not pressing toward surface)")
			return

	Climb_Move(delta)

## Refresh the main ray once and accept its hit ONLY as a smooth continuation of the
## active surface (small normal step, same collider). Returns false for a miss, a different
## collider, or a large change — the latter must go through corner validation instead.
func _Try_Update_Active_Surface_From_Main_Ray() -> bool:
	ray.force_raycast_update()
	if not ray.is_colliding():
		return false

	var Hit_Collider: Object = ray.get_collider()
	if Hit_Collider != _Grip_Collider:
		return false

	var Hit_Point: Vector3 = ray.get_collision_point()
	if _Distance_To_Last_Corner_Edge(Hit_Point, Hit_Collider) <= Corner_Edge_Graze_Epsilon:
		# Degenerate hit exactly on a recent corner's shared edge: the reported normal
		# flips between the two faces frame to frame, so ignore it entirely.
		_Dev_Throttled("edge_graze", "main ray hit grazes the recent corner edge - surface update ignored")
		return false

	var Hit_Normal: Vector3 = ray.get_collision_normal().normalized()
	var Dot_Value: float = clampf(_Grip_Normal.dot(Hit_Normal), -1.0, 1.0)
	var Angle_Degrees: float = rad_to_deg(acos(Dot_Value))

	if Angle_Degrees <= Smooth_Surface_Max_Normal_Step_Degrees:
		# Small, plausible change along a curved or faceted surface.
		_Grip_Point = Hit_Point
		_Grip_Normal = Hit_Normal
		return true
	_Dev_Throttled("main_step", "main ray step " + str(snappedf(Angle_Degrees, 0.1)) + " deg > smooth cap " + str(Smooth_Surface_Max_Normal_Step_Degrees) + " deg on same collider - corner/fallback path decides")
	return false

## Run one corner probe as an independent candidate detector.
func _Try_Corner_Probe(probe: RayCast3D) -> bool:
	if probe == null or not probe.enabled:
		return false

	probe.force_raycast_update()
	if not probe.is_colliding():
		return false

	var Candidate_Collider: Object = probe.get_collider()
	if Candidate_Collider != _Grip_Collider:
		return false

	# Use the actual probe identity to determine which side detected the corner.
	# The candidate hit point can project across the player's center at angled corners,
	# so it is not a reliable left/right indicator.
	var Probe_Side: float = 0.0
	if probe == corner_right:
		Probe_Side = 1.0
	elif probe == corner_left:
		Probe_Side = -1.0
	else:
		return false

	return _Try_Begin_Virtual_Corner(
		probe.get_collision_point(),
		probe.get_collision_normal().normalized(),
		Candidate_Collider,
		Probe_Side
	)

## Try the leading corner probe first, then the opposite one.
## Corner selection uses the raw A/D axis, so rotating the camera cannot swap the leading side.
func _Try_Find_Corner_Candidate() -> bool:
	var Lateral_Input: float = Input.get_axis("Left", "Right")
	# Only A/D steering checks corner probes. Forward/backward and camera rotation cannot
	# choose a left/right corner or cause a parked player to auto-trigger a turn.
	if absf(Lateral_Input) < Corner_Turn_Key_Threshold:
		return false
	if Lateral_Input > 0.0:
		if corner_right != null and _Try_Corner_Probe(corner_right):
			return true
		if corner_left != null and _Try_Corner_Probe(corner_left):
			return true
	else:
		if corner_left != null and _Try_Corner_Probe(corner_left):
			return true
		if corner_right != null and _Try_Corner_Probe(corner_right):
			return true
	return false

## Intersection line of two planes, each given by a normal and a point on the face.
## Returns an empty dictionary for parallel/nearly-parallel planes (no stable edge).
func _Get_Plane_Intersection_Line(normal_a: Vector3, point_a: Vector3, normal_b: Vector3, point_b: Vector3) -> Dictionary:
	var Cross_Value: Vector3 = normal_a.cross(normal_b)
	var Cross_Length_Squared: float = Cross_Value.length_squared()
	if Cross_Length_Squared < 0.0001:
		return {}

	# Plane equations: normal_a.dot(position) = d_a, normal_b.dot(position) = d_b.
	# The point on the intersection line is:
	#   (d_a * (normal_b x cross) + d_b * (cross x normal_a)) / |cross|^2
	var d_a: float = normal_a.dot(point_a)
	var d_b: float = normal_b.dot(point_b)
	var Line_Origin: Vector3 = (
		d_a * normal_b.cross(Cross_Value)
		+ d_b * Cross_Value.cross(normal_a)
	) / Cross_Length_Squared

	return {
		"origin": Line_Origin,
		"direction": Cross_Value.normalized()
	}

## Point on the given line closest to `position` (selects the relevant location along the
## shared edge, including the player's height along a vertical box edge).
func _Closest_Point_On_Line(Line_Origin: Vector3, Line_Direction: Vector3, _position: Vector3) -> Vector3:
	var Along: float = (position - Line_Origin).dot(Line_Direction)
	return Line_Origin + Line_Direction * Along

## Validate a candidate adjacent face and begin the virtual corner transition. All checks
## are deliberately conservative: better to reject a false candidate than to rotate the
## player around an unrelated edge.
func _Try_Begin_Virtual_Corner(Candidate_Point: Vector3, Candidate_Normal: Vector3, Candidate_Collider: Object, Candidate_Side: float) -> bool:
	if _Corner_Phase != CornerPhase.NONE:
		return false
	if Candidate_Collider != _Grip_Collider:
		return false

	# Corner re-entry guard: within Corner_Reentry_Guard_Time after a corner completes, a new
	# candidate on that same edge is suppressed while the player still hugs it. This blocks the
	# frame-immediate reversal (the old ping-pong flicker); deliberate re-entry after the player
	# has left and come back is allowed once the window expires.
	var Guard_Armed: bool = (Time.get_ticks_msec() / 1000.0 - _Last_Corner_Time_Sec) < Corner_Reentry_Guard_Time
	if Guard_Armed and _Distance_To_Last_Corner_Edge(Candidate_Point, Candidate_Collider) <= Corner_Reentry_Suppress_Distance:
		_Dev_Throttled("corner_reentry", "corner suppressed: recent corner edge inside guard window - move away to re-arm")
		return false

	# Only allow a corner when the pressed A/D key matches the probe that found it.
	# CornerProbeLeft/Right are oriented by ClimbProbe's surface-facing basis, so this
	# remains camera-independent and does not rely on the candidate hit-point position.
	var Lateral_Key: float = Input.get_axis("Left", "Right")
	var Key_Matches_Candidate: bool = (
		(Candidate_Side > 0.0 and Lateral_Key > Corner_Turn_Key_Threshold)
		or (Candidate_Side < 0.0 and Lateral_Key < -Corner_Turn_Key_Threshold)
	)
	if not Key_Matches_Candidate:
		_Dev_Throttled(
			"corner_key",
			"corner turn refused: A/D does not match probe side - probe_side="
				+ str(Candidate_Side) + " key=" + str(snappedf(Lateral_Key, 0.01))
		)
		return false

	var Normal_A: Vector3 = _Grip_Normal.normalized()
	var Normal_B: Vector3 = Candidate_Normal.normalized()
	var Dot_Value: float = clampf(Normal_A.dot(Normal_B), -1.0, 1.0)
	var Corner_Angle: float = acos(Dot_Value)
	var Corner_Angle_Degrees: float = rad_to_deg(Corner_Angle)
	if Corner_Angle_Degrees < Min_Corner_Angle_Degrees:
		_Dev_Throttled("c_low", "corner rejected: face angle " + str(snappedf(Corner_Angle_Degrees, 0.1)) + " deg < min " + str(Min_Corner_Angle_Degrees) + " deg")
		return false
	if Corner_Angle_Degrees > Max_Corner_Angle_Degrees:
		_Dev_Throttled("c_high", "corner rejected: face angle " + str(snappedf(Corner_Angle_Degrees, 0.1)) + " deg > max " + str(Max_Corner_Angle_Degrees) + " deg")
		return false

	var Line_Data: Dictionary = _Get_Plane_Intersection_Line(Normal_A, _Grip_Point, Normal_B, Candidate_Point)
	if Line_Data.is_empty():
		_Dev_Throttled("c_par", "corner rejected: faces parallel (no stable shared edge)")
		return false

	var Line_Origin: Vector3 = Line_Data["origin"]
	var Edge_Axis: Vector3 = Line_Data["direction"]
	var Edge_Point: Vector3 = _Closest_Point_On_Line(Line_Origin, Edge_Axis, global_position)

	# The candidate probe's hit lies on the destination face. Project the vector from the
	# shared edge toward that hit onto the destination face, then remove any edge-axis
	# component. This gives a stable direction INTO the new face, independent of camera yaw
	# and without assuming that world-left/world-right matches the corner being traversed.
	var Inset_Direction: Vector3 = (Candidate_Point - Edge_Point).slide(Normal_B).slide(Edge_Axis)
	if Inset_Direction.length_squared() > 0.0001:
		_Corner_Grip_Ray_Inset_Direction = Inset_Direction.normalized()
	else:
		_Corner_Grip_Ray_Inset_Direction = Vector3.ZERO
		_Dev_Throttled("corner_inset_direction", "corner candidate has no usable edge-to-face inset direction; post-corner ray offset will be skipped")

	# Both detected hit points must lie near this same edge.
	var Active_Hit_Edge_Point: Vector3 = _Closest_Point_On_Line(Line_Origin, Edge_Axis, _Grip_Point)
	var Candidate_Hit_Edge_Point: Vector3 = _Closest_Point_On_Line(Line_Origin, Edge_Axis, Candidate_Point)
	if _Grip_Point.distance_to(Active_Hit_Edge_Point) > Max_Hit_Distance_From_Edge:
		_Dev_Throttled("c_edge_a", "corner rejected: active hit " + str(snappedf(_Grip_Point.distance_to(Active_Hit_Edge_Point), 0.01)) + " from edge > " + str(Max_Hit_Distance_From_Edge))
		return false
	if Candidate_Point.distance_to(Candidate_Hit_Edge_Point) > Max_Hit_Distance_From_Edge:
		_Dev_Throttled("c_edge_b", "corner rejected: candidate hit " + str(snappedf(Candidate_Point.distance_to(Candidate_Hit_Edge_Point), 0.01)) + " from edge > " + str(Max_Hit_Distance_From_Edge))
		return false

	# Arc radius: capsule support distance from the edge for a mostly-vertical edge.
	var Radius: float = _Capsule_Radius + Climb_Contact_Gap
	var Arc_Start: Vector3 = Edge_Point + Normal_A * Radius
	var Approach_Distance: float = global_position.distance_to(Arc_Start)
	if Approach_Distance > Corner_Approach_Max_Distance:
		_Dev_Throttled("c_app", "corner rejected: approach distance " + str(snappedf(Approach_Distance, 0.01)) + " > " + str(Corner_Approach_Max_Distance))
		return false

	_Corner_Edge_Point = Edge_Point
	_Corner_Edge_Axis = Edge_Axis
	_Corner_From_Normal = Normal_A
	_Corner_To_Normal = Normal_B
	_Corner_Angle = Corner_Angle
	_Corner_Radius = Radius
	_Corner_Progress = 0.0
	_Corner_Phase = CornerPhase.APPROACH_EDGE

	if Dev_Print:
		print(
			_Dev_Time_Prefix(),
			"Corner start: angle=", snappedf(Corner_Angle_Degrees, 0.1),
			" edge=", Edge_Point, " axis=", Edge_Axis,
			" radius=", snappedf(Radius, 0.01), " approach=", snappedf(Approach_Distance, 0.01)
		)
	return true

## Advance the virtual corner: APPROACH_EDGE walks the player to the arc start on the
## current face; TURN_AROUND_EDGE rotates the offset vector around the shared edge from the
## old normal to the new one (smoothstep easing). The controller owns position and normal
## during both phases. If ordinary world geometry blocks the path, the corner is abandoned
## (grip kept) so normal surface logic resumes instead of stalling mid-arc.
func _Update_Virtual_Corner(delta: float) -> void:
	if _Corner_Phase == CornerPhase.NONE:
		return

	if _Corner_Phase == CornerPhase.APPROACH_EDGE:
		var Approach_Target: Vector3 = _Corner_Edge_Point + _Corner_From_Normal * _Corner_Radius
		var Next_Position: Vector3 = global_position.move_toward(Approach_Target, Corner_Approach_Speed * delta)
		var Approach_Motion: Vector3 = Next_Position - global_position
		if test_move(global_transform, Approach_Motion):
			# Another world object blocks the approach — abandon the corner, keep the grip.
			_Corner_Phase = CornerPhase.NONE
			_Corner_Progress = 0.0
			_Dev("corner abandoned: world geometry blocks the approach (grip kept)")
			return
		global_position = Next_Position
		if global_position.distance_to(Approach_Target) <= 0.015:
			_Corner_Phase = CornerPhase.TURN_AROUND_EDGE
			_Corner_Progress = 0.0
		return

	if _Corner_Phase == CornerPhase.TURN_AROUND_EDGE:
		var Duration: float = maxf(Corner_Transition_Duration, 0.001)
		var Next_Progress: float = minf(_Corner_Progress + delta / Duration, 1.0)
		# Smoothstep easing: slow at the beginning and end, faster in the middle.
		var Eased: float = Next_Progress * Next_Progress * (3.0 - 2.0 * Next_Progress)
		# Rotating around the edge axis by the corner angle maps the from-normal exactly
		# onto the to-normal, so the player's center follows a circular path around the edge.
		var Rotation: Quaternion = Quaternion(_Corner_Edge_Axis, _Corner_Angle * Eased)
		var Next_Normal: Vector3 = (Rotation * _Corner_From_Normal).normalized()
		var Next_Position: Vector3 = _Corner_Edge_Point + Rotation * (_Corner_From_Normal * _Corner_Radius)
		var Turn_Motion: Vector3 = Next_Position - global_position
		if test_move(global_transform, Turn_Motion):
			# Do not advance the transition through a blocked path — abandon the corner.
			_Corner_Phase = CornerPhase.NONE
			_Corner_Progress = 0.0
			_Dev("corner abandoned: world geometry blocks the turn (grip kept)")
			return
		global_position = Next_Position
		_Grip_Normal = Next_Normal
		_Corner_Progress = Next_Progress
		_Update_Climb_Mesh_Facing(delta)

		if Dev_Print:
			print(
				_Dev_Time_Prefix(),
				"Corner turn: progress=", snappedf(_Corner_Progress, 0.01),
				" normal=", _Grip_Normal
			)

		if _Corner_Progress >= 1.0:
			_Finish_Virtual_Corner()

## Distance from a point to the last completed corner's shared edge line. Returns INF when
## there is no recent corner or the collider differs, so all guards are inert until the
## first corner transition completes.
func _Distance_To_Last_Corner_Edge(Point: Vector3, Collider: Object) -> float:
	if _Last_Corner_Collider == null or not is_instance_valid(_Last_Corner_Collider):
		return INF
	if Collider != _Last_Corner_Collider:
		return INF
	var Offset: Vector3 = Point - _Last_Corner_Edge_Point
	return (Offset - _Last_Corner_Edge_Axis * Offset.dot(_Last_Corner_Edge_Axis)).length()


## Adopt the candidate face after the transition completes. _Grip_Point is temporarily the
## shared edge point because the virtual arc is not a real collision face. The main probe
## reacquires the destination face, while its origin is temporarily inset away from the seam.
func _Finish_Virtual_Corner() -> void:
	# Record the completed corner's shared edge so the re-entry guard can suppress an
	# immediate turn back around the same edge while the player is still hugging it.
	_Last_Corner_Collider = _Grip_Collider
	_Last_Corner_Edge_Point = _Corner_Edge_Point
	_Last_Corner_Edge_Axis = _Corner_Edge_Axis
	_Last_Corner_Time_Sec = Time.get_ticks_msec() / 1000.0
	_Grip_Normal = _Corner_To_Normal.normalized()
	_Grip_Point = _Corner_Edge_Point
	_Contact_Lost_Timer = 0.0
	_Corner_Phase = CornerPhase.NONE
	_Corner_Progress = 0.0
	# Re-aim the probe into the new face, then temporarily inset both grip-ray origins
	# toward the interior of that face. This moves only the query origins, never the player.
	_Set_Probe_Facing(-_Grip_Normal)
	_Apply_Corner_Grip_Ray_Offset(_Corner_Grip_Ray_Inset_Direction)
	if Dev_Print:
		print(_Dev_Time_Prefix(), "Corner done: new normal=", _Grip_Normal)

## Yaw-only mesh facing during the corner transition (adequate for mostly-vertical edges;
## matches Climb_Move's facing speed). Full 3D visual basis is a later pass.
func _Update_Climb_Mesh_Facing(delta: float) -> void:
	var Horizontal_Normal: Vector3 = Vector3(_Grip_Normal.x, 0.0, _Grip_Normal.z)
	if Horizontal_Normal.length_squared() < 0.001:
		return
	Horizontal_Normal = Horizontal_Normal.normalized()
	var Target_Yaw: float = atan2(Horizontal_Normal.x, Horizontal_Normal.z)
	$Mesh.rotation.y = lerp_angle($Mesh.rotation.y, Target_Yaw, clampf(16.0 * delta, 0.0, 1.0))

## Apply a temporary offset to the main and secondary grip-ray origins. World_Direction
## points from the shared edge into the destination face; converting it through the current
## ClimbProbe basis keeps the offset surface-relative even after the probe frame rotates.
func _Apply_Corner_Grip_Ray_Offset(World_Direction: Vector3) -> void:
	if not _Grip_Ray_Original_Transforms_Cached or climb_probe == null or ray == null:
		return
	if Corner_Grip_Ray_Inset <= 0.0:
		return
	if World_Direction.length_squared() < 0.0001:
		_Dev("corner grip-ray inset skipped: destination-face inset direction is unavailable")
		return

	var Stable_Direction: Vector3 = World_Direction.slide(_Grip_Normal).normalized()
	if Stable_Direction.length_squared() < 0.0001:
		_Dev("corner grip-ray inset skipped: direction collapsed against the destination normal")
		return

	var World_Offset: Vector3 = Stable_Direction * Corner_Grip_Ray_Inset
	_Corner_Grip_Ray_Offset_Local = climb_probe.global_basis.inverse() * World_Offset

	# Always rebuild from the cached transforms. This also safely replaces an older inset if
	# another corner is completed before the previous offset has been reacquired.
	ray.transform = _Main_Grip_Ray_Original_Transform
	ray.position = _Main_Grip_Ray_Original_Transform.origin + _Corner_Grip_Ray_Offset_Local
	if secondary_ray != null:
		secondary_ray.transform = _Secondary_Grip_Ray_Original_Transform
		secondary_ray.position = _Secondary_Grip_Ray_Original_Transform.origin + _Corner_Grip_Ray_Offset_Local

	_Corner_Grip_Ray_Offset_Active = true
	_Corner_Grip_Ray_Reacquire_Timer = 0.0
	_Corner_Grip_Ray_Timeout_Warned = false
	ray.force_raycast_update()
	if secondary_ray != null:
		secondary_ray.force_raycast_update()
	_Dev(
		"corner grip-ray inset applied: distance=" + str(snappedf(Corner_Grip_Ray_Inset, 0.001))
		+ " world_direction=" + str(Stable_Direction)
		+ " local_offset=" + str(_Corner_Grip_Ray_Offset_Local)
	)

## Check whether a ray, using its SAVED original transform instead of its temporary inset,
## would hit the expected destination collider and face. This uses a one-off physics query;
## it does not add RayCast3D nodes or change the live ray transforms.
func _Original_Grip_Ray_Reacquired(Target: RayCast3D, Original_Local_Transform: Transform3D) -> bool:
	if Target == null or climb_probe == null or _Grip_Collider == null:
		return false

	var Original_World_Transform: Transform3D = climb_probe.global_transform * Original_Local_Transform
	var Ray_From: Vector3 = Original_World_Transform.origin
	var Ray_To: Vector3 = Original_World_Transform * Target.target_position
	var Query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		Ray_From,
		Ray_To,
		Target.collision_mask
	)
	Query.collide_with_bodies = Target.collide_with_bodies
	Query.collide_with_areas = Target.collide_with_areas
	Query.hit_from_inside = Target.hit_from_inside
	Query.hit_back_faces = Target.hit_back_faces
	var Excluded_Rids: Array[RID] = [get_rid()]
	Query.exclude = Excluded_Rids

	var Hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(Query)
	if Hit.is_empty():
		return false
	if Hit.get("collider") != _Grip_Collider:
		return false

	var Hit_Normal: Vector3 = Hit["normal"]
	Hit_Normal = Hit_Normal.normalized()
	if Hit_Normal.length_squared() < 0.0001:
		return false
	var Normal_Dot: float = clampf(_Grip_Normal.normalized().dot(Hit_Normal), -1.0, 1.0)
	var Normal_Angle: float = rad_to_deg(acos(Normal_Dot))
	return Normal_Angle <= Corner_Grip_Ray_Reacquire_Normal_Tolerance_Degrees

## Keep the temporary inset until BOTH saved original ray paths can see the destination
## face. The timeout is diagnostic only: it prints a single watchdog warning, but NEVER
## forces restoration. The live inset rays continue to provide the normal two-ray contact
## evidence; if they genuinely lose contact, _Update_Contact_Loss releases grip as usual.
func _Update_Corner_Grip_Ray_Reacquisition(delta: float) -> void:
	if not _Corner_Grip_Ray_Offset_Active:
		return

	_Corner_Grip_Ray_Reacquire_Timer += delta
	var Main_Original_Hit: bool = _Original_Grip_Ray_Reacquired(ray, _Main_Grip_Ray_Original_Transform)
	var Secondary_Original_Hit: bool = true
	if secondary_ray != null:
		Secondary_Original_Hit = _Original_Grip_Ray_Reacquired(
			secondary_ray,
			_Secondary_Grip_Ray_Original_Transform
		)

	if Main_Original_Hit and Secondary_Original_Hit:
		var Elapsed: float = _Corner_Grip_Ray_Reacquire_Timer
		_Restore_Corner_Grip_Ray_Offset("original rays reacquired")
		_Dev(
			"corner grip-ray inset restored: both original ray paths reacquired destination face after "
			+ str(snappedf(Elapsed, 0.001)) + "s"
		)
		return

	# The watchdog is informational only. Keep the working inset in place instead of
	# restoring rays to positions that have already been proven unable to see the new face.
	if _Corner_Grip_Ray_Reacquire_Timer >= Corner_Grip_Ray_Reacquire_Timeout and not _Corner_Grip_Ray_Timeout_Warned:
		_Corner_Grip_Ray_Timeout_Warned = true
		var Main_Original_Status: String = "destination_face" if Main_Original_Hit else "miss_or_wrong_face"
		var Secondary_Original_Status: String = "destination_face" if Secondary_Original_Hit else "miss_or_wrong_face"
		var Main_Offset_Details: String = _Dev_Ray_Contact_Detail(ray, "main_offset")
		var Secondary_Offset_Details: String = _Dev_Ray_Contact_Detail(secondary_ray, "secondary_offset")
		_Dev(
			"WARNING: corner grip-ray reacquisition watchdog reached "
			+ str(snappedf(Corner_Grip_Ray_Reacquire_Timeout, 0.01)) + "s; keeping inset active"
			+ " | original_main=" + Main_Original_Status
			+ " original_secondary=" + Secondary_Original_Status
			+ " | live_" + Main_Offset_Details
			+ " | live_" + Secondary_Offset_Details
			+ " | will_restore_only_after_both_original_paths_reacquire_or_grip_ends"
		)

## Restore the exact transforms cached in _ready. Called after both original paths reacquire
## the destination face or when grip ends; watchdog expiry alone never calls this function.
## It never subtracts an offset and therefore cannot accumulate floating-point drift.
func _Restore_Corner_Grip_Ray_Offset(Reason: String = "") -> void:
	if not _Corner_Grip_Ray_Offset_Active:
		return
	if _Grip_Ray_Original_Transforms_Cached:
		if ray != null:
			ray.transform = _Main_Grip_Ray_Original_Transform
		if secondary_ray != null:
			secondary_ray.transform = _Secondary_Grip_Ray_Original_Transform
	_Corner_Grip_Ray_Offset_Active = false
	_Corner_Grip_Ray_Offset_Local = Vector3.ZERO
	_Corner_Grip_Ray_Reacquire_Timer = 0.0
	_Corner_Grip_Ray_Timeout_Warned = false
	if ray != null and ray.enabled:
		ray.force_raycast_update()
	if secondary_ray != null and secondary_ray.enabled:
		secondary_ray.force_raycast_update()
	if Reason != "":
		_Dev("corner grip-ray origins restored: " + Reason)

## Contact-loss grace period. A single ray miss is not proof the climbable surface is gone;
## only sustained loss (or no corner candidate) releases the grip. On release, report exactly
## which required ray failed, whether it missed/was disabled/hit another collider, and include
## the other probes as context (corner/floor probes do not count as grip-contact evidence).
func _Update_Contact_Loss(delta: float, Has_Valid_Contact: bool) -> void:
	if _Corner_Phase != CornerPhase.NONE:
		_Contact_Lost_Timer = 0.0
		_Contact_Loss_Initial_Details = ""
		_Contact_Loss_Failed_Sources.clear()
		return

	if Has_Valid_Contact:
		_Contact_Lost_Timer = 0.0
		_Contact_Loss_Initial_Details = ""
		_Contact_Loss_Failed_Sources.clear()
		return

	var Current_Failures: Array[String] = _Get_Contact_Loss_Failures()
	if _Contact_Lost_Timer <= 0.0:
		_Contact_Loss_Initial_Details = _Build_Contact_Loss_Diagnostic()
		_Contact_Loss_Failed_Sources.clear()
		for Failure: String in Current_Failures:
			if not _Contact_Loss_Failed_Sources.has(Failure):
				_Contact_Loss_Failed_Sources.append(Failure)
		_Dev("GRIP CONTACT LOST start: failed=" + str(Current_Failures) + " | " + _Contact_Loss_Initial_Details)
	else:
		for Failure: String in Current_Failures:
			if not _Contact_Loss_Failed_Sources.has(Failure):
				_Contact_Loss_Failed_Sources.append(Failure)

	_Contact_Lost_Timer += delta
	if _Contact_Lost_Timer >= Corner_Contact_Grace_Time:
		var Elapsed: String = str(snappedf(_Contact_Lost_Timer, 0.001))
		var Grace: String = str(snappedf(Corner_Contact_Grace_Time, 0.001))
		var Final_Details: String = _Build_Contact_Loss_Diagnostic()
		var Failed_Text: String = ", ".join(_Contact_Loss_Failed_Sources)
		var Reason: String = (
			"contact lost beyond grace (" + Elapsed + "s / " + Grace + "s); "
			+ "failed_sources=[" + Failed_Text + "]; first_failure={" + _Contact_Loss_Initial_Details
			+ "}; release_frame={" + Final_Details + "}"
		)
		_Set_Gripping(false, Reason)

## Identify only the rays that actually decide whether grip contact is valid.
## The main ray is mandatory; the secondary ray is mandatory only when it exists.
func _Get_Contact_Loss_Failures() -> Array[String]:
	var Failures: Array[String] = []
	if ray == null:
		Failures.append("main_ray_node_missing")
	elif not ray.enabled:
		Failures.append("main_ray_disabled")
	elif not ray.is_colliding():
		Failures.append("main_ray_miss")
	elif ray.get_collider() != _Grip_Collider:
		Failures.append("main_ray_hit_different_collider")

	if secondary_ray != null:
		if not secondary_ray.enabled:
			Failures.append("secondary_ray_disabled")
		elif not secondary_ray.is_colliding():
			Failures.append("secondary_ray_miss")
		elif secondary_ray.get_collider() != _Grip_Collider:
			Failures.append("secondary_ray_hit_different_collider")
	return Failures

## Full snapshot for a grip-loss event. Corner and floor rays are included for context,
## but only main/secondary are listed in failed_sources because those are the contact gates.
func _Build_Contact_Loss_Diagnostic() -> String:
	var Phase_Name: String = _Dev_Phase_Names[_Corner_Phase]
	return (
		"expected_collider=" + _Collider_Debug_Name(_Grip_Collider)
		+ " player_pos=" + str(global_position)
		+ " grip_point=" + str(_Grip_Point)
		+ " grip_normal=" + str(_Grip_Normal)
		+ " phase=" + Phase_Name
		+ " grounded=" + str(is_on_floor())
		+ " floor_left=" + str(_Floor_Left)
		+ " corner_ray_offset_active=" + str(_Corner_Grip_Ray_Offset_Active)
		+ " corner_ray_offset_local=" + str(_Corner_Grip_Ray_Offset_Local)
		+ " corner_ray_reacquire_elapsed=" + str(snappedf(_Corner_Grip_Ray_Reacquire_Timer, 0.001))
		+ " corner_ray_watchdog_warned=" + str(_Corner_Grip_Ray_Timeout_Warned)
		+ " main{" + _Dev_Ray_Contact_Detail(ray, "main") + "}"
		+ " secondary{" + _Dev_Ray_Contact_Detail(secondary_ray, "secondary") + "}"
		+ " corner_left_context{" + _Dev_Ray_Contact_Detail(corner_left, "corner_left") + "}"
		+ " corner_right_context{" + _Dev_Ray_Contact_Detail(corner_right, "corner_right") + "}"
		+ " floor_context{" + _Dev_Ray_Contact_Detail(floor_ray, "floor") + "}"
	)

## Describe a ray's state and, for hits, the collider identity, hit point, normal, and distance.
## For misses, print the ray's world-space start/end so its aim and reach can be inspected.
func _Dev_Ray_Contact_Detail(target: RayCast3D, Label: String) -> String:
	if target == null:
		return Label + "=MISSING_NODE"

	var Ray_Start: Vector3 = target.global_position
	var Ray_End: Vector3 = target.to_global(target.target_position)
	var Ray_Info: String = (
		"origin=" + str(Ray_Start)
		+ " end=" + str(Ray_End)
		+ " mask=" + str(target.collision_mask)
	)
	if not target.enabled:
		return Label + "=DISABLED(" + Ray_Info + ")"
	if not target.is_colliding():
		return Label + "=MISS(" + Ray_Info + ")"

	var Hit_Collider: Object = target.get_collider()
	var Hit_Status: String = "HIT_EXPECTED" if Hit_Collider == _Grip_Collider else "HIT_OTHER"
	var Hit_Point: Vector3 = target.get_collision_point()
	var Hit_Normal: Vector3 = target.get_collision_normal()
	var Hit_Distance: float = Ray_Start.distance_to(Hit_Point)
	return (
		Label + "=" + Hit_Status
		+ "(collider=" + _Collider_Debug_Name(Hit_Collider)
		+ " point=" + str(Hit_Point)
		+ " normal=" + str(Hit_Normal)
		+ " hit_distance=" + str(snappedf(Hit_Distance, 0.001))
		+ " " + Ray_Info + ")"
	)

## Collider name plus instance ID/path, so similarly named colliders can be distinguished.
func _Collider_Debug_Name(Collider: Object) -> String:
	if Collider == null or not is_instance_valid(Collider):
		return "none"
	if Collider is Node:
		var Collider_Node: Node = Collider as Node
		return str(Collider_Node.get_path()) + "#" + str(Collider_Node.get_instance_id())
	return str(Collider.get_class()) + "#" + str(Collider.get_instance_id())

## Stable surface-relative tangent basis for climbing input.
## Left/right is derived from the world-up reference and the active surface normal, NOT
## from the camera. This prevents camera yaw/auto-orientation from reversing A/D movement.
func _Get_Climb_Tangent_Basis() -> Dictionary:
	var Normal: Vector3 = _Grip_Normal.normalized()
	var Grip_Up: Vector3 = Vector3.UP.slide(Normal)
	if Grip_Up.length_squared() < 0.001:
		# On floors/ceilings, world UP is parallel to the normal. Use fixed world FORWARD
		# as the fallback reference so the climbing frame remains camera-independent.
		Grip_Up = Vector3.FORWARD.slide(Normal)
	if Grip_Up.length_squared() < 0.001:
		return {}
	Grip_Up = Grip_Up.normalized()
	var Grip_Right: Vector3 = Grip_Up.cross(Normal).normalized()
	return {
		"up": Grip_Up,
		"right": Grip_Right
	}

func Climb_Move(delta: float) -> void:
	# Surface basis: orthogonal tangent frame from the active normal (see _Get_Climb_Tangent_Basis).
	var Tangent_Basis: Dictionary = _Get_Climb_Tangent_Basis()
	if Tangent_Basis.is_empty():
		velocity = Vector3.ZERO
		return
	var Grip_Up: Vector3 = Tangent_Basis["up"]
	var Grip_Right: Vector3 = Tangent_Basis["right"]
	var Movement_Input: Vector2 = Input.get_vector("Left", "Right", "Forward", "Backward")
	var Climb_Direction: Vector3 = Grip_Right * Movement_Input.x - Grip_Up * Movement_Input.y   # screen-style Y: Forward = -1
	if Climb_Direction.length_squared() > 0.0001:
		Climb_Direction = Climb_Direction.normalized()
	# Tangential travel only — no push into the surface. Contact is held by Climb_Snap()
	# via the cached grip sample, so the capsule is never wedged into the climbable trimesh.
	velocity = Climb_Direction * Climb_Speed
	Player_Speed.emit(velocity.length())
	# Face the surface so the DetectClimbable ray (under ClimbProbe, aimed by the controller)
	# stays on it. Mesh forward is -Z; the yaw aiming -Z at the surface is atan2(n.x, n.z).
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

## Hold the capsule at a fixed contact distance from the gripped surface using the CACHED
## active-surface sample chosen earlier this tick. Corrects ONLY the surface-normal axis, so
## tangential travel from move_and_slide is preserved. No second ray refresh here — that was
## a source of face-switching jitter (snapping against a different face than the one used
## by Climb_Logic). Skipped entirely during a virtual corner transition.
func Climb_Snap(delta: float) -> void:
	if _Corner_Phase != CornerPhase.NONE:
		return
	var Desired_Dist: float = _Capsule_Radius + Climb_Contact_Gap
	# Signed distance from the surface to the capsule centre along the normal.
	var Current_Offset: float = (global_position - _Grip_Point).dot(_Grip_Normal)
	var Correction: float = Desired_Dist - Current_Offset
	if _Grip_Transition_Timer > 0.0:
		_Grip_Transition_Timer = maxf(_Grip_Transition_Timer - delta, 0.0)
		# Ease toward the contact distance at a limited approach speed (smooth transition).
		Correction = clampf(Correction, -Climb_Snap_Approach_Speed * delta, Climb_Snap_Approach_Speed * delta)
	global_position += _Grip_Normal * Correction

func Release_Grip() -> void:
	# Cancel any virtual corner transition before applying the jump impulse.
	_Corner_Phase = CornerPhase.NONE
	_Corner_Progress = 0.0
	_Set_Gripping(false, "jump release")   # removes the collision exception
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
## back to a lone ray's normal when only one ray hits. NOT used for corner selection — the
## bisector is not a real face normal and does not locate the shared edge.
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

## Point the probe frame so local -Z faces `direction`. Used with -_Grip_Normal while
## gripping (main probe aims back at the active surface) and with the camera-relative
## movement intent before gripping. Never set from the mesh's rotation after reading a ray —
## that would recreate the visual/collision feedback loop.
func _Set_Probe_Facing(Direction: Vector3) -> void:
	if climb_probe == null:
		return
	if Direction.length_squared() < 0.0001:
		return
	var Forward: Vector3 = Direction.normalized()
	var Up_Hint: Vector3 = Vector3.UP
	# Avoid an unstable look-at basis when forward is almost parallel to UP.
	if absf(Forward.dot(Up_Hint)) > 0.98:
		Up_Hint = Vector3.FORWARD
	# Basis.looking_at() points local -Z toward the target (verified in-engine).
	climb_probe.global_basis = Basis.looking_at(Forward, Up_Hint).orthonormalized()

## Update the probe frame for this tick: toward the active surface while gripping, toward
## camera-relative movement intent (or camera forward when there is no input) otherwise.
func _Update_Probe_Frame() -> void:
	if Is_Gripping:
		_Set_Probe_Facing(-_Grip_Normal)
		return
	var Input_Vector: Vector2 = Input.get_vector("Left", "Right", "Forward", "Backward").rotated(-Player_Camera.global_rotation.y)
	var Intended_Direction: Vector3 = Vector3(Input_Vector.x, 0.0, Input_Vector.y)
	if Intended_Direction.length_squared() < 0.001:
		Intended_Direction = -Player_Camera.global_basis.z
		Intended_Direction.y = 0.0
	_Set_Probe_Facing(Intended_Direction)

## Enable/disable (and show/hide) each ray for the current state so idle rays cost nothing.
## DetectClimbable and the aim rays stay on; the secondary, floor and corner rays only run
## while gripping.
func _Apply_Ray_States() -> void:
	_Set_Ray_Alive(ray, true)
	_Set_Ray_Alive(aim_ray_1, true)
	_Set_Ray_Alive(aim_ray_2, true)
	_Set_Ray_Alive(secondary_ray, Is_Gripping)
	_Set_Ray_Alive(floor_ray, Is_Gripping)
	_Set_Ray_Alive(corner_left, Is_Gripping)
	_Set_Ray_Alive(corner_right, Is_Gripping)

func _Set_Ray_Alive(target: RayCast3D, active: bool) -> void:
	if target == null:
		return
	target.enabled = active
	target.visible = active

## Elapsed game-engine runtime as HH:MM:SS.mmm (not wall-clock time).
func _Dev_Time_Prefix() -> String:
	var Total_MSec: int = Time.get_ticks_msec()
	var Hours: int = int(Total_MSec / 3600000)
	var Minutes: int = int(Total_MSec / 60000) % 60
	var Seconds: int = int(Total_MSec / 1000) % 60
	var Milliseconds: int = Total_MSec % 1000
	return "[" + "%02d:%02d:%02d.%03d" % [Hours, Minutes, Seconds, Milliseconds] + "] "

## Dev diagnostics: print a one-off message when Dev_Print is enabled.
func _Dev(Message: String) -> void:
	if Dev_Print:
		print(_Dev_Time_Prefix() + "[Player] " + Message)

## Dev diagnostics: print a message at most once per Interval_MS per key.
## Used on per-frame rejection paths so a persistently failing candidate cannot flood the console.
func _Dev_Throttled(Key: String, Message: String, Interval_MS: int = 500) -> void:
	if not Dev_Print:
		return
	var Now_MS: int = Time.get_ticks_msec()
	var Last_MS: int = int(_Dev_Throttle_Times.get(Key, -1000000))
	if Now_MS - Last_MS < Interval_MS:
		return
	_Dev_Throttle_Times[Key] = Now_MS
	print(_Dev_Time_Prefix() + "[Player] " + Message)

## Node name of a collider (or ? for non-node objects), for readable diagnostics.
func _Collider_Name(Collider: Object) -> String:
	if Collider is Node:
		return String((Collider as Node).name)
	return "?"

## Compact ray state for the status line: off, miss, or hit with the collider name.
func _Dev_Ray_Text(target: RayCast3D) -> String:
	if target == null or not target.enabled:
		return "off"
	if not target.is_colliding():
		return "miss"
	return "hit " + _Collider_Name(target.get_collider())

## One-line periodic status while Dev_Print is on (fired from _physics_process at 1 Hz).
func _Dev_Status_Line() -> void:
	print(
		_Dev_Time_Prefix(),
		"[Status] grip=", Is_Gripping,
		" phase=", _Dev_Phase_Names[_Corner_Phase],
		" contact_lost=", snappedf(_Contact_Lost_Timer, 0.01),
		" floor_left=", _Floor_Left,
		" grounded=", is_on_floor(),
		" speed=", snappedf(velocity.length(), 0.1),
		" | main=", _Dev_Ray_Text(ray),
		" sec=", _Dev_Ray_Text(secondary_ray),
		" floor=", _Dev_Ray_Text(floor_ray),
		" L=", _Dev_Ray_Text(corner_left),
		" R=", _Dev_Ray_Text(corner_right)
	)
