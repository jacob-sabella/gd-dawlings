class_name OutputLatency
extends RefCounted

## How long the sound card still holds what is mixed (AudioServer.get_output_latency), asked of the
## driver at most every REASK_MS, and on a worker thread. Asking is a round trip to the audio server
## that waits for the mixer's lock: a third of a millisecond with a few tracks, up to 7 ms with ninety
## mixing, and it was asked several times a frame for a number that changes only with the device or
## its buffer. The first answer is asked for there and then; after that the last one stands until the
## worker's comes back.

const REASK_MS := 1000

static var _seconds := 0.0
static var _known := false
static var _asked_at := -REASK_MS
static var _task := -1


## The output latency, in seconds, as the driver last said it.
static func seconds() -> float:
	if not _known:
		_known = true
		_asked_at = Time.get_ticks_msec()
		_seconds = AudioServer.get_output_latency()
		return _seconds
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	var now := Time.get_ticks_msec()
	if _task < 0 and now - _asked_at >= REASK_MS:
		_asked_at = now
		_task = WorkerThreadPool.add_task(_ask, false, "dawlings output latency")
	return _seconds


static func _ask() -> void:
	_seconds = AudioServer.get_output_latency()
