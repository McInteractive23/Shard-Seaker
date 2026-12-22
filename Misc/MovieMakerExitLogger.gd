extends Node

## Global Movie Maker exit handler and in-memory session log.
## Add this script as an Autoload named "MovieMakerExitLogger".
## Put it near the top of the Autoload list so it registers before other autoloads run.

@export var Exit_Action: StringName = &"ui_cancel"

## Godot 4.5+ custom logger. Godot 4.8 supports this API.
## The callbacks can run on different threads, so the log buffer is mutex-protected.
class SessionCaptureLogger extends Logger:
	var _Mutex: Mutex = Mutex.new()
	var _Entries: PackedStringArray = PackedStringArray()

	func _log_message(Message: String, Is_Error: bool) -> void:
		var Prefix: String = "[stderr] " if Is_Error else ""
		_Mutex.lock()
		_Entries.append(Prefix + Message)
		_Mutex.unlock()

	func _log_error(
		Function: String,
		File: String,
		Line: int,
		Code: String,
		Rationale: String,
		Editor_Notify: bool,
		Error_Type: int,
		Script_Backtraces: Array[ScriptBacktrace]
	) -> void:
		var Error_Label: String = "ERROR"
		match Error_Type:
			1:
				Error_Label = "WARNING"
			2:
				Error_Label = "SCRIPT ERROR"
			3:
				Error_Label = "SHADER ERROR"

		var Entry: String = (
			"[Godot " + Error_Label + "] " + Rationale
			+ " | function=" + Function
			+ " | file=" + File
			+ ":" + str(Line)
			+ " | code=" + Code
			+ " | type=" + str(Error_Type)
			+ " | editor_notify=" + str(Editor_Notify)
		)
		_Mutex.lock()
		_Entries.append(Entry)
		_Mutex.unlock()

	func Add_Entry(Entry: String) -> void:
		_Mutex.lock()
		_Entries.append(Entry)
		_Mutex.unlock()

	func Get_Entries() -> PackedStringArray:
		_Mutex.lock()
		var Copy: PackedStringArray = _Entries.duplicate()
		_Mutex.unlock()
		return Copy

@export var Capture_Input_Actions: bool = true

var _Exit_Started: bool = false
var _Capture_Logger: SessionCaptureLogger
## Tracks action state so held keys and repeated key events do not flood the log.
var _Held_Actions: Dictionary = {}


func _init() -> void:
	# Only record logs for Movie Maker sessions. Register as early as possible so
	# game/script print output and runtime errors are captured without changing
	# every print call.
	if Engine.get_write_movie_path().is_empty():
		return

	_Capture_Logger = SessionCaptureLogger.new()
	OS.add_logger(_Capture_Logger)


func _input(Event: InputEvent) -> void:
	# Record action transitions before handling the Movie Maker exit action, so
	# the Escape/exit press itself is included in the saved log.
	_Capture_Action_Transitions(Event)

	if _Exit_Started:
		return
	if Event.is_echo() or not Event.is_action_pressed(Exit_Action):
		return

	# An empty path means this game instance was not started in Movie Maker mode.
	# In normal gameplay, leave the key alone for the rest of the game to handle.
	var Movie_Path: String = Engine.get_write_movie_path()
	if Movie_Path.is_empty():
		return

	get_viewport().set_input_as_handled()
	_Finish_Movie_And_Quit(Movie_Path)




## Record mapped Input Map actions only when they change state.
## This logs action names (for example, "Jump PRESSED"), not every frame an
## action remains held. Multiple actions may be logged for one physical input.
func _Capture_Action_Transitions(Event: InputEvent) -> void:
	if not Capture_Input_Actions or _Capture_Logger == null:
		return
	if Event.is_echo():
		return

	for Action: StringName in InputMap.get_actions():
		if Event.is_action_pressed(Action, false):
			if not _Held_Actions.has(Action):
				_Held_Actions[Action] = true
				_Capture_Logger.Add_Entry(
					_Runtime_Prefix() + "[Input] " + String(Action) + " PRESSED"
				)
		elif Event.is_action_released(Action) and not Input.is_action_pressed(Action):
			# If another bound key/button is still holding this action, it has not
			# actually transitioned to the unpressed state yet.
			if _Held_Actions.has(Action):
				_Held_Actions.erase(Action)
				_Capture_Logger.Add_Entry(
					_Runtime_Prefix() + "[Input] " + String(Action) + " UNPRESSED"
				)


## Elapsed engine runtime in the same HH:MM:SS.mmm format used by the player diagnostics.
func _Runtime_Prefix() -> String:
	var Total_MSec: int = Time.get_ticks_msec()
	var Hours: int = int(Total_MSec / 3600000)
	var Minutes: int = int(Total_MSec / 60000) % 60
	var Seconds: int = int(Total_MSec / 1000) % 60
	var Milliseconds: int = Total_MSec % 1000
	return "[" + "%02d:%02d:%02d.%03d" % [Hours, Minutes, Seconds, Milliseconds] + "] "


func _Finish_Movie_And_Quit(Movie_Path: String) -> void:
	if _Exit_Started:
		return
	_Exit_Started = true

	print("[MovieMaker] Exit requested. Preparing the session log...")
	# Let the logger receive the exit message before taking a snapshot of its buffer.
	await get_tree().process_frame

	var Save_Error: Error = _Save_Session_Log(Movie_Path)
	if Save_Error != OK:
		push_error("[MovieMaker] Could not save the session log. Error code: " + str(Save_Error))
		# Still quit so Movie Maker can finalize the video.
		get_tree().quit()
		return

	get_tree().quit()


func _Save_Session_Log(Movie_Path: String) -> Error:
	var Movie_Absolute_Path: String = _Resolve_Path(Movie_Path)
	if Movie_Absolute_Path.is_empty():
		return ERR_INVALID_PARAMETER

	# Example: recording.avi becomes recording_log.txt in the same directory.
	var Output_Log_Path: String = Movie_Absolute_Path.get_basename() + "_log.txt"
	var Output_Directory: String = Output_Log_Path.get_base_dir()

	var Directory_Error: Error = DirAccess.make_dir_recursive_absolute(Output_Directory)
	if Directory_Error != OK and not DirAccess.dir_exists_absolute(Output_Directory):
		return Directory_Error

	if _Capture_Logger == null:
		return ERR_UNCONFIGURED

	var Entries: PackedStringArray = _Capture_Logger.Get_Entries()
	var Log_Text: String = "\n".join(Entries)
	Log_Text += "\n\n[MovieMaker] Exit action: " + String(Exit_Action) + "\n"
	Log_Text += "[MovieMaker] Movie output: " + Movie_Absolute_Path + "\n"

	var Output_File: FileAccess = FileAccess.open(Output_Log_Path, FileAccess.WRITE)
	if Output_File == null:
		return FileAccess.get_open_error()

	Output_File.store_string(Log_Text)
	Output_File.flush()
	Output_File.close()
	return OK


func _Resolve_Path(Path: String) -> String:
	if Path.is_empty():
		return ""

	if Path.begins_with("res://") or Path.begins_with("user://"):
		return ProjectSettings.globalize_path(Path)

	if Path.is_absolute_path():
		return Path

	# Godot Movie Maker treats relative movie paths as relative to the project folder.
	return ProjectSettings.globalize_path("res://" + Path.trim_prefix("./"))
