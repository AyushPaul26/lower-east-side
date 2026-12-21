extends RefCounted
## --bench: let the city settle for 200 frames, then average 300 frames and print them.

var _frames := 0
var _usec := 0
var _gpu := 0.0
var _draws := 0
var _last := 0

## Called from debug_tools.gd's _process once per frame while --bench is on.
func frame(dt: Node) -> void:
	_frames += 1
	var now := Time.get_ticks_usec()
	if _frames == 1:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(dt.get_viewport().get_viewport_rid(), true)
	elif _frames > 200:
		_usec += now - _last
		_gpu += RenderingServer.viewport_get_measured_render_time_gpu(dt.get_viewport().get_viewport_rid())
		_draws += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_last = now
	if _frames == 500:
		print("BENCH frame %.2f ms, gpu %.2f ms, draw calls %d" % [_usec / 300000.0, _gpu / 300.0, _draws / 300])
		dt.get_tree().quit()
