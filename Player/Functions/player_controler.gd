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
<<<<<<< HEAD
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
## Corner turns require a deliberate lateral key press: the raw Left/Right key axis must
## match the side the corner is on (camera-space). Threshold on the key axis (digital keys
## give +/-1.0); diagonal input counts, Forward/Backward alone never initiate a turn.
@export var Corner_Turn_Key_Threshold: float = 0.3

@export_group("Corner Contact Hold")
## While a corner probe sees the gripped collider during a grip, contact counts as valid even
## if the main/secondary rays miss at the corner edge - the surface continues around the corner.
## Bounded: if no corner turn has begun within this window (e.g. cresting a box top while the
## probe still catches the surface), the strict two-ray rule decides again, so the crest
## release (lip-hang fix) keeps working. The probes never start a grip - they only extend one.
@export var Corner_Contact_Hold_Time: float = 0.35
## After a corner completes the arc endpoint parks the capsule exactly on the shared edge,
## where every ray is degenerate (main grazes the edge, secondary/probes miss by inches).
## The controller owns that position, so it owns contact briefly too: for this long after
## completion the grip holds regardless of ray state, giving time to climb away into
## sensor-valid space. Expired -> the strict/probe rules decide again.
@export var Post_Corner_Contact_Grace: float = 0.35

@export_group("Grip Shape Casts")
## The grip/support cones themselves are owned by the ClimbConeShape @tool script attached to
## the GripShapeCast / SecondaryDetectClimbable ShapeCast3D nodes: height, radius, segments,
## collision mask, sweep reach and max results are edited on those nodes (in the editor or at
## runtime). The player only owns parking behaviour:
## How far the grip cone wide base pokes PAST the surface (guarantees volume overlap so
## is_colliding() reads true without relying on a razor-thin touch).
@export var Grip_Shape_Penetration: float = 0.03
=======
>>>>>>> parent of b138dcc (Player climbing adjustments)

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
## Grip shape cast (GripShapeCast): the ClimbConeShape tool script on the node owns the cone
## (plus its mask/sweep config). Parks with its wide base at the surface and holds contact
## during a grip. Never starts one. Only runs while gripping.
@onready var grip_shape: ClimbConeShape = get_node_or_null("ClimbProbe/GripShapeCast") as ClimbConeShape
## Low support shape cast (SecondaryDetectClimbable), fired low near the feet. Assists only:
## it can contribute contact evidence but never starts one, so it cannot feed back into
## auto-gripping. A single miss is no longer an instant release (grace period instead).
@onready var secondary_shape: ClimbConeShape = get_node_or_null("ClimbProbe/SecondaryDetectClimbable") as ClimbConeShape
## Downward floor ray (DetectFloor). Assists only: it releases a grip once the player has
## left the ground and then touches it again. It never starts a climb and is never a
## corner detector.
@onready var floor_ray: RayCast3D = get_node_or_null("ClimbProbe/DetectFloor") as RayCast3D
## Leading corner probes: offset to the sides and aimed ~35 degrees INWARD (toward the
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
## Counts up while a corner probe sees the gripped collider during a grip. Extends contact
## validity only while <= Corner_Contact_Hold_Time; resets whenever the probes lose the
## surface, at grip start, and when a corner transition begins.
var _Corner_Probe_Hold_Timer: float = 0.0

## Seconds-since the last corner completed; >= 0 means the post-corner contact grace is
## active (the controller placed the player on the new face, so rays may be ignored
## briefly). Negative = inactive. See Post_Corner_Contact_Grace.
var _Post_Corner_Grace_Timer: float = -1.0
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

	ray.enabled = true
	ray.collision_mask = CLIMBABLE_LAYER_MASK
	ray.force_raycast_update()

	# Grip/support shape casts: each node owns a ClimbConeShape @tool script - cone geometry,
	# climbable mask (bit 3), sweep reach and max results live on the node and are stored in the
	# scene. The player no longer builds or configures them; enabled state is toggled by
	# _Apply_Ray_States (shape casts never start a grip; bit 3 cannot hit the player, which sits
	# on bit 1, so no exception is needed here).
	if grip_shape == null:
		push_warning(_Dev_Time_Prefix() + "GripShapeCast (ClimbConeShape) not found under ClimbProbe - grip shape contact disabled (ray fallback only).")
	if secondary_shape == null:
		push_warning(_Dev_Time_Prefix() + "SecondaryDetectClimbable (ClimbConeShape) not found under ClimbProbe - secondary grip checks disabled.")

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
		_Ignore_Active_Climb_Body()
	else:
		_Restore_Active_Climb_Body()
		_Corner_Phase = CornerPhase.NONE
		_Corner_Progress = 0.0
		_Contact_Lost_Timer = 0.0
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
					_Corner_Probe_Hold_Timer = 0.0
					_Post_Corner_Grace_Timer = -1.0
					_Set_Gripping(true)
					Climb_Move(delta)
		return

	# --- Already gripping ---
	# While a virtual corner transition is active, the corner updater owns position and
	# normal; skip all surface/contact processing this tick.
	if _Corner_Phase != CornerPhase.NONE:
		return

	# Keep the cached contact point glued to the spot on the surface DIRECTLY IN FRONT
	# of the capsule: preserve the normal-axis offset but slide the point along the surface
	# plane toward the player's current position. Without this, tangential climbing leaves
	# _Grip_Point stranded at the original grab spot (the grip cone's own hits keep re-pinning
	# it to that same spot on flat faces), so the parked grip cone visually detaches from the
	# player and corner validation measures distances from a stale point - real corners get
	# rejected as "active hit X from edge" long after the player has reached them.
	var Surface_Offset: float = (global_position - _Grip_Point).dot(_Grip_Normal)
	_Grip_Point = global_position - _Grip_Normal * Surface_Offset

	# Refresh the grip cone and assist queries so this frame reads current results.
	# The grip cone parks so its WIDE BASE sits just past the surface (tracks _Grip_Point).
	if grip_shape != null and grip_shape.enabled:
		grip_shape.global_position = _Grip_Point + _Grip_Normal * (grip_shape.cone_height - Grip_Shape_Penetration)
		grip_shape.force_shapecast_update()
	if secondary_shape != null and secondary_shape.enabled:
		secondary_shape.force_shapecast_update()
	if floor_ray != null:
		floor_ray.force_raycast_update()

	# 1. Accept only a smooth continuation of the active face (small normal step on the
	#    same collider). A large change is NOT accepted here — corner validation gets a chance.
	var Surface_Updated: bool = _Try_Update_Active_Surface_From_Grip_Shape()

	# 2. Look for the adjacent face with the leading corner probes (leading side first based on
	#    steering direction). Runs on EVERY gripping frame with steering input - even while the main
	#    ray still smoothly hits the current face - so a corner turn can begin BEFORE contact decays
	#    at the corner edge (the old "only when the main ray failed" gate starved the probes exactly
	#    when contact was dying). Validation still rejects false candidates on curved surfaces.
	var Corner_Started: bool = false
	if Has_Input:
		Corner_Started = _Try_Find_Corner_Candidate()

<<<<<<< HEAD
	# 3. Fallback: the grip cone already sees a face on the same collider. Offer it as a corner
	#    candidate; if corner validation fails but the change is within the legacy tilt cap,
	#    accept it as an immediate surface update (prevents the stored normal from going stale on
	#    faceted geometry where no corner exists).
	if not Surface_Updated and not Corner_Started:
		if grip_shape != null and grip_shape.is_colliding():
			for i in grip_shape.get_collision_count():
				if grip_shape.get_collider(i) != _Grip_Collider:
					continue
				var Hit_Point: Vector3 = grip_shape.get_collision_point(i)
				if _Distance_To_Last_Corner_Edge(Hit_Point, _Grip_Collider) <= Corner_Edge_Graze_Epsilon:
					_Dev_Throttled("edge_graze_fb", "fallback skipped: grip cone hit grazes the recent corner edge")
					break
				var Hit_Normal: Vector3 = grip_shape.get_collision_normal(i).normalized()
				var Angle_Degrees: float = rad_to_deg(acos(clamp(_Grip_Normal.dot(Hit_Normal), -1.0, 1.0)))
				if Angle_Degrees <= Max_Grip_Tilt_Degrees:
					_Grip_Point = Hit_Point
					_Grip_Normal = Hit_Normal
					_Dev_Throttled("fallback_ok", "fallback update accepted: step " + str(snappedf(Angle_Degrees, 0.1)) + " deg (cap " + str(Max_Grip_Tilt_Degrees) + ") on " + _Collider_Name(_Grip_Collider))
				else:
					_Dev_Throttled("fallback_no", "fallback rejected: step " + str(snappedf(Angle_Degrees, 0.1)) + " deg > cap " + str(Max_Grip_Tilt_Degrees) + " - contact-loss path decides release")
				break

	# 4. Contact evidence: STRICT two-shape rule - the grip survives only while BOTH the grip
	#    cone AND the low support cone see the gripped collider. A miss on either stops the climb
	#    once the grace period expires. This kills the lip-hang: past a box top edge the feet-level
	#    support cone misses, so the grip releases instead of being held alive by the grip cone alone.
	#    Corner transitions are unaffected (the corner phase resets the contact timer itself). If a
	#    shape cast is absent, fall back so climbing still works.
	#
	# Corner-probe extension (see below): a corner probe seeing the gripped collider also counts as
	#    contact, bounded by Corner_Contact_Hold_Time, so the corner edge crossing survives transient
	#    shape misses without reopening the lip-hang.
	var Main_Contact: bool = false
	if grip_shape != null and grip_shape.enabled:
		for i in grip_shape.get_collision_count():
			if grip_shape.get_collider(i) == _Grip_Collider:
				Main_Contact = true
				break
	else:
		# Defensive fallback: cone missing -> legacy main-ray contact.
		Main_Contact = ray.is_colliding() and ray.get_collider() == _Grip_Collider
	var Support_Hit: bool = true
	if secondary_shape != null and secondary_shape.enabled:
		Support_Hit = false
		for i in secondary_shape.get_collision_count():
			if secondary_shape.get_collider(i) == _Grip_Collider:
				Support_Hit = true
				break
	# Corner-probe contact extension: at a corner edge either cone can transiently miss while the
	#    surface continues around the corner. While a corner probe sees the gripped collider,
	#    contact counts as valid - but only for up to Corner_Contact_Hold_Time seconds. If no turn
	#    begins inside that window the strict two-shape rule decides again, so cresting a box top
	#    still releases (lip-hang fix preserved). The probes never start a grip - they only extend one.
	var Left_Contact: bool = corner_left != null and corner_left.is_colliding() and corner_left.get_collider() == _Grip_Collider
	var Right_Contact: bool = corner_right != null and corner_right.is_colliding() and corner_right.get_collider() == _Grip_Collider
	var Probe_Contact: bool = Left_Contact or Right_Contact
	# The hold window only counts while the STRICT two-shape rule is FAILING: during healthy
	#    climbing the probes see the wall constantly, and that must not consume the window
	#    before a corner arrives. Strict contact resets the timer to zero every frame.
	if Probe_Contact and not (Main_Contact and Support_Hit):
		_Corner_Probe_Hold_Timer += delta
	else:
		_Corner_Probe_Hold_Timer = 0.0
	var Strict_Contact: bool = Main_Contact and Support_Hit
	# Post-corner grace: the arc endpoint parks the capsule exactly on the shared edge where
	# every ray is degenerate. The controller placed the player there, so it owns contact for
	# Post_Corner_Contact_Grace seconds after completion. Climbing away within the window
	# restores ray-valid contact; staying parked on the edge releases when it expires.
	if _Post_Corner_Grace_Timer >= 0.0:
		_Post_Corner_Grace_Timer += delta
		if _Post_Corner_Grace_Timer > Post_Corner_Contact_Grace:
			_Post_Corner_Grace_Timer = -1.0
	var Post_Corner_Grace_Active: bool = _Post_Corner_Grace_Timer >= 0.0
	var Contact_Valid: bool = Strict_Contact or Post_Corner_Grace_Active or (Probe_Contact and _Corner_Probe_Hold_Timer <= Corner_Contact_Hold_Time)
	_Update_Contact_Loss(delta, Contact_Valid)
=======
	# 3. Fallback: the main ray itself already sees a face on the same collider. Offer it as
	#    a corner candidate; if corner validation fails but the change is within the legacy
	#    tilt cap, accept it as an immediate surface update (prevents the stored normal from
	#    going stale on faceted geometry where no corner exists).
	var Fallback_Updated: bool = false
	if not Surface_Updated and not Corner_Started:
		if ray.is_colliding() and ray.get_collider() == _Grip_Collider:
			var Hit_Normal: Vector3 = ray.get_collision_normal().normalized()
			var Hit_Point: Vector3 = ray.get_collision_point()
			var Angle_Degrees: float = rad_to_deg(acos(clamp(_Grip_Normal.dot(Hit_Normal), -1.0, 1.0)))
			if Angle_Degrees <= Max_Grip_Tilt_Degrees:
				_Grip_Point = Hit_Point
				_Grip_Normal = Hit_Normal
				Fallback_Updated = true
				_Dev_Throttled("fallback_ok", "fallback update accepted: step " + str(snappedf(Angle_Degrees, 0.1)) + " deg (cap " + str(Max_Grip_Tilt_Degrees) + ") on " + _Collider_Name(_Grip_Collider))
			else:
				_Dev_Throttled("fallback_no", "fallback rejected: step " + str(snappedf(Angle_Degrees, 0.1)) + " deg > cap " + str(Max_Grip_Tilt_Degrees) + " - contact-loss path decides release")

	# 4. Contact evidence: only stable/current support or a valid corner counts. A hit on a
	#    different body does not keep the old grip alive.
	var Support_Hit: bool = false
	if secondary_ray != null and secondary_ray.is_colliding():
		Support_Hit = secondary_ray.get_collider() == _Grip_Collider
	_Update_Contact_Loss(delta, Surface_Updated or Corner_Started or Fallback_Updated or Support_Hit)
>>>>>>> parent of b138dcc (Player climbing adjustments)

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

## Read the grip cone (already refreshed this tick) and accept its hit ONLY as a smooth
## continuation of the active surface (small normal step, same collider). Returns false for a
## miss, a different collider, or a large change - the latter must go through corner validation.
func _Try_Update_Active_Surface_From_Grip_Shape() -> bool:
	if grip_shape == null or not grip_shape.is_colliding():
		return false

	for i in grip_shape.get_collision_count():
		if grip_shape.get_collider(i) != _Grip_Collider:
			continue
		var Hit_Point: Vector3 = grip_shape.get_collision_point(i)
		if _Distance_To_Last_Corner_Edge(Hit_Point, _Grip_Collider) <= Corner_Edge_Graze_Epsilon:
			# Degenerate hit exactly on the recent corner shared edge: the reported normal flips
			# between the two faces frame to frame, so ignore it entirely.
			_Dev_Throttled("edge_graze", "grip cone hit grazes the recent corner edge - surface update ignored")
			return false
		var Hit_Normal: Vector3 = grip_shape.get_collision_normal(i).normalized()
		var Dot_Value: float = clampf(_Grip_Normal.dot(Hit_Normal), -1.0, 1.0)
		var Angle_Degrees: float = rad_to_deg(acos(Dot_Value))
		if Angle_Degrees <= Smooth_Surface_Max_Normal_Step_Degrees:
			# Small, plausible change along a curved or faceted surface.
			_Grip_Point = Hit_Point
			_Grip_Normal = Hit_Normal
			return true
		_Dev_Throttled("shape_step", "grip cone step " + str(snappedf(Angle_Degrees, 0.1)) + " deg > smooth cap " + str(Smooth_Surface_Max_Normal_Step_Degrees) + " deg on same collider - corner/fallback path decides")
		return false
<<<<<<< HEAD
=======

	var Hit_Point: Vector3 = ray.get_collision_point()
	var Hit_Normal: Vector3 = ray.get_collision_normal().normalized()
	var Dot_Value: float = clampf(_Grip_Normal.dot(Hit_Normal), -1.0, 1.0)
	var Angle_Degrees: float = rad_to_deg(acos(Dot_Value))

	if Angle_Degrees <= Smooth_Surface_Max_Normal_Step_Degrees:
		# Small, plausible change along a curved or faceted surface.
		_Grip_Point = Hit_Point
		_Grip_Normal = Hit_Normal
		return true
	_Dev_Throttled("main_step", "main ray step " + str(snappedf(Angle_Degrees, 0.1)) + " deg > smooth cap " + str(Smooth_Surface_Max_Normal_Step_Degrees) + " deg on same collider - corner/fallback path decides")
>>>>>>> parent of b138dcc (Player climbing adjustments)
	return false

## Run one corner probe as an independent candidate detector.
func _Try_Corner_Probe(probe: RayCast3D) -> bool:
	if probe == null or not probe.enabled:
		return false

	probe.force_raycast_update()
	if not probe.is_colliding():
		# Diagnostic (throttled per probe): why can't this probe see the adjacent face?
		_Dev_Throttled(
			"probe_miss_" + str(probe.name),
			"corner probe miss: " + str(probe.name)
				+ " origin=" + str(snappedf(probe.global_position.x, 0.01)) + ","
				+ str(snappedf(probe.global_position.y, 0.01)) + ","
				+ str(snappedf(probe.global_position.z, 0.01))
				+ " dir=" + str((probe.global_basis * probe.target_position).normalized())
				+ " dist_to_grip_point=" + str(snappedf(probe.global_position.distance_to(_Grip_Point), 0.01))
		)
		return false

	var Candidate_Collider: Object = probe.get_collider()
	if Candidate_Collider != _Grip_Collider:
		# Diagnostic (throttled): the probe saw a DIFFERENT body - not the gripped one.
		_Dev_Throttled(
			"probe_other_" + str(probe.name),
			"corner probe hit a different collider: " + str(probe.name) + " hit=" + _Collider_Name(Candidate_Collider)
		)
		return false

	return _Try_Begin_Virtual_Corner(
		probe.get_collision_point(),
		probe.get_collision_normal().normalized(),
		Candidate_Collider
	)

## Try the leading corner probe first, then the opposite one. The side selector uses the
## camera-yaw-rotated input so "leading side" matches where the player is steering.
func _Try_Find_Corner_Candidate() -> bool:
	var Movement_Input: Vector2 = Input.get_vector("Left", "Right", "Forward", "Backward").rotated(-Player_Camera.global_rotation.y)
	if Movement_Input.x >= 0.0:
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
func _Try_Begin_Virtual_Corner(Candidate_Point: Vector3, Candidate_Normal: Vector3, Candidate_Collider: Object) -> bool:
	if _Corner_Phase != CornerPhase.NONE:
		return false
	if Candidate_Collider != _Grip_Collider:
		return false

<<<<<<< HEAD
	# Corner re-entry guard: within Corner_Reentry_Guard_Time after a corner completes, a new
	# candidate on that same edge is suppressed while the player still hugs it. This blocks the
	# frame-immediate reversal (the old ping-pong flicker); deliberate re-entry after the player
	# has left and come back is allowed once the window expires.
	var Guard_Armed: bool = (Time.get_ticks_msec() / 1000.0 - _Last_Corner_Time_Sec) < Corner_Reentry_Guard_Time
	if Guard_Armed and _Distance_To_Last_Corner_Edge(Candidate_Point, Candidate_Collider) <= Corner_Reentry_Suppress_Distance:
		_Dev_Throttled("corner_reentry", "corner suppressed: recent corner edge inside guard window - move away to re-arm")
		return false

	# Deliberate-turn gate: a corner only starts when the player presses the lateral key
	# matching the side the corner is on. The raw Left/Right axis is matched against the
	# candidate's camera-space side (the camera's basis.x stays horizontal at any pitch),
	# so Forward or Backward alone - or the key on the opposite side - never initiate a
	# turn. Diagonal input counts.
	var Lateral_Key: float = Input.get_axis("Left", "Right")
	var Side_Value: float = (Candidate_Point - global_position).dot(Player_Camera.global_basis.x)
	var Key_Right: bool = Lateral_Key > Corner_Turn_Key_Threshold
	var Key_Left: bool = Lateral_Key < -Corner_Turn_Key_Threshold
	var Side_Match: bool = (Key_Right and Side_Value > 0.0) or (Key_Left and Side_Value < 0.0)
	if not Side_Match:
		_Dev_Throttled(
			"corner_key",
			"corner turn refused: no matching lateral key - side=" + str(snappedf(Side_Value, 0.01))
				+ " key=" + str(snappedf(Lateral_Key, 0.01))
		)
		return false

=======
>>>>>>> parent of b138dcc (Player climbing adjustments)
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
	_Corner_Probe_Hold_Timer = 0.0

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

## Adopt the candidate face after the transition completes. _Grip_Point is temporarily the
## shared edge point because the virtual arc is not a real collision face; the next physics
## tick's main probe reacquires the actual point on the new face and replaces it.
func _Finish_Virtual_Corner() -> void:
	_Grip_Normal = _Corner_To_Normal.normalized()
	_Grip_Point = _Corner_Edge_Point
	_Contact_Lost_Timer = 0.0
	# The arc endpoint parks the capsule exactly on the shared edge where every ray is
	# degenerate - arm the post-corner contact grace so the grip survives the blind spot.
	_Post_Corner_Grace_Timer = 0.0
	_Corner_Phase = CornerPhase.NONE
	_Corner_Progress = 0.0
	# Re-aim the probe into the new face.
	_Set_Probe_Facing(-_Grip_Normal)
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

## Contact-loss grace period. A single ray miss is not proof the climbable surface is gone;
## only sustained loss (or no corner candidate) releases the grip.
func _Update_Contact_Loss(delta: float, Has_Valid_Contact: bool) -> void:
	if _Corner_Phase != CornerPhase.NONE:
		_Contact_Lost_Timer = 0.0
		return
	if Has_Valid_Contact:
		_Contact_Lost_Timer = 0.0
	else:
		_Contact_Lost_Timer += delta
	if _Contact_Lost_Timer >= Corner_Contact_Grace_Time:
		_Set_Gripping(false, "contact lost beyond grace (" + str(snappedf(_Contact_Lost_Timer, 0.01)) + "s)")

## Orthogonal tangent basis for climbing input: build "up" first, derive "right" from the
## cross product so the two axes are exactly perpendicular, and keep right aligned with
## camera-right so left/right never unexpectedly flip.
func _Get_Climb_Tangent_Basis() -> Dictionary:
	var Normal: Vector3 = _Grip_Normal.normalized()
	var Grip_Up: Vector3 = Vector3.UP.slide(Normal)
	if Grip_Up.length_squared() < 0.001:
		# Flat surfaces (floor/ceiling): fall back to camera-forward projected.
		var Camera_Forward: Vector3 = -Player_Camera.global_basis.z
		Grip_Up = Camera_Forward.slide(Normal)
	if Grip_Up.length_squared() < 0.001:
		return {}
	Grip_Up = Grip_Up.normalized()
	var Grip_Right: Vector3 = Grip_Up.cross(Normal).normalized()
	if Grip_Right.dot(Player_Camera.global_basis.x) < 0.0:
		Grip_Right = -Grip_Right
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
	# DetectClimbable owns grip START only: alive when NOT gripping, off while gripping.
	_Set_Ray_Alive(ray, not Is_Gripping)
	_Set_Ray_Alive(aim_ray_1, true)
	_Set_Ray_Alive(aim_ray_2, true)
	_Set_Ray_Alive(floor_ray, Is_Gripping)
	_Set_Ray_Alive(corner_left, Is_Gripping)
	_Set_Ray_Alive(corner_right, Is_Gripping)
	# Shape casts own contact DURING the grip: off when not gripping, on while gripping.
	_Set_Shape_Alive(grip_shape, Is_Gripping)
	_Set_Shape_Alive(secondary_shape, Is_Gripping)

func _Set_Ray_Alive(target: RayCast3D, active: bool) -> void:
	if target == null:
		return
	target.enabled = active
	target.visible = active

## Enable/disable (and show/hide) a shape cast. Shape casts have no shared typed base with
## RayCast3D, so they get their own helper (GDScript has no overloads).
func _Set_Shape_Alive(target: ShapeCast3D, active: bool) -> void:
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

## Compact shape-cast state for the status line: off, miss, or hit with the collider name.
func _Dev_Shape_Text(target: ShapeCast3D) -> String:
	if target == null or not target.enabled:
		return "off"
	if not target.is_colliding():
		return "miss"
	return "hit " + _Collider_Name(target.get_collider(0))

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
		" | main=", _Dev_Shape_Text(grip_shape),
		" sec=", _Dev_Shape_Text(secondary_shape),
		" floor=", _Dev_Ray_Text(floor_ray),
		" L=", _Dev_Ray_Text(corner_left),
		" R=", _Dev_Ray_Text(corner_right)
	)
