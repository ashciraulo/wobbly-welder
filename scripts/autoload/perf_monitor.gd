extends Node
## Debug performance readout. Enabled on the web with ?perf in the URL,
## or anywhere with the --perf command-line argument. Prints a summary to
## the console every two seconds and shows a small on-screen label.

var enabled := false
## Debug: endless mode steers and dabs by itself (?autopilot), for screenshots and benchmarks.
var autopilot := false
var _acc := 0.0
var _frames := 0
var _proc_sum := 0.0
var _proc_max := 0.0
var _label: Label

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if "--perf" in OS.get_cmdline_user_args() or "--perf" in OS.get_cmdline_args():
		enabled = true
	if OS.has_feature("web"):
		var q = JavaScriptBridge.eval("window.location.search", true)
		if typeof(q) == TYPE_STRING and "perf" in q:
			enabled = true
		if typeof(q) == TYPE_STRING and "autopilot" in q:
			autopilot = true
	if not enabled:
		set_process(false)
		return
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(8, 8)
	_label.add_theme_color_override("font_color", Color.YELLOW)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	layer.add_child(_label)

func _process(delta: float) -> void:
	_acc += delta
	_frames += 1
	var p := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_proc_sum += p
	_proc_max = maxf(_proc_max, p)
	if _acc >= 2.0:
		var scene: String = str(get_tree().current_scene.name) if get_tree().current_scene else "?"
		var line: String = "PERF %s fps=%.1f proc_avg=%.2fms proc_max=%.2fms draws=%d objs=%d" % [
			scene, _frames / _acc, _proc_sum / _frames, _proc_max,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)]
		print(line)
		_label.text = line
		_acc = 0.0
		_frames = 0
		_proc_sum = 0.0
		_proc_max = 0.0
