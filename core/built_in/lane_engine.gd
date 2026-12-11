class_name LaneEngine
extends Node

## The built-in engine's sound, through dawkit's native lanes (DawKitTransport, DawKitLane):
## every track's items played sample for sample against one song clock, rather than by players
## started and steered a frame at a time.
##
## Each track has one lane, played by every player the track has -- its own on its bus, one per
## send into the send's bus, one per cue -- each player a playback of the same lane on the same
## clock, so the bus's fader, pan, effects and sends work on it as before; the click has one on
## the master. Every frame the lanes are given
## their clips -- what each item sounds like, where, from where in its sound, at what gain, with
## what fades -- when anything about them changed, and the transport is told where the song is
## when play is pressed or the playhead moved. The playhead is then the transport's: where the
## lanes have mixed the song to. See dawkit's README, "The native core".
##
## Where items overlap, the newest is heard, as before: each item is cut where a later one lies
## over it, so a take recorded over the song replaces it there.

const MIX_SECONDS_AHEAD := 0.0

var backend: GodotBackend
## DawKitTransport. Untyped: the class is the extension's, absent where it is not built.
var transport: Object = null
## Track index -> DawKitLane (untyped, as the transport).
var _lanes := {}
## [DawKitLane, its player on the master].
var _click: Array = []
## What each lane was last given, to give it again only when it changed.
var _given := {}
## Track index -> [the instrument plugin its lane plays through, the notes it was last given].
var _played := {}
## Sound keys -> the ids lanes know them by.
var _ids := {}
var _next_id := 1
## The playhead as last said, so a move by anyone else is seen as one.
var _said := NAN


## Whether dawkit's native core is here: built for this platform and loaded.
static func available() -> bool:
	return ClassDB.class_exists(&"DawKitLane") and ClassDB.class_exists(&"DawKitTransport")


## Lanes for every track bus, and the click's on the master. Again after the buses are rebuilt.
func build() -> void:
	clear()
	transport = ClassDB.instantiate(&"DawKitTransport")
	_told = []
	transport.set_rate(int(AudioServer.get_mix_rate()))
	for index in backend._bus:
		_lanes[index] = _lane(true)
	var click := AudioStreamPlayer.new()
	click.name = "ClickLane"
	click.bus = GodotBackend.MASTER_BUS
	add_child(click)
	_click = [_lane(false), click]
	_said = NAN


func _lane(held: bool) -> Object:
	var lane = ClassDB.instantiate(&"DawKitLane")
	lane.set_transport(transport)
	lane.set_held(held)
	return lane


## Every player a track has plays its lane, from the moment it exists: a send or a cue added
## later is one more playback of it, on the same clock.
func _keep_playing(player: AudioStreamPlayer, lane: Object) -> void:
	if player.stream != lane:
		player.stream = lane
		# A send's player keeps the level GodotBackend._apply_tracks gave it (the send's, and the
		# fader's after it): set to 0 here, a send played at full level until the mix next changed.
		if not player.has_meta(&"send"):
			player.volume_db = 0.0
	if not player.playing:
		player.play()


func clear() -> void:
	for index in backend._players:
		for p in backend._players[index]:
			(p as AudioStreamPlayer).stop()
			(p as AudioStreamPlayer).stream = null
	if not _click.is_empty():
		(_click[1] as AudioStreamPlayer).queue_free()
	_lanes.clear()
	_click = []
	_given.clear()
	_played.clear()
	if transport != null:
		transport.stop()


## Every frame, from GodotBackend._drive_meters: the transport kept where the song is, the playhead
## moved on by it, and each lane given its clips if they changed.
## Lanes worked out again per call: a third of them (see `drive`), so each at 20 Hz when the meters
## run at 60.
const SHARES := 3
## What the transport was last told (tempo, signature, loop, hold), so it is told again only on a change.
var _told: Array = []
var _turn := 0


func drive(delta: float) -> void:
	var s := backend.state
	var bpm := s.tempo
	if not s.tempo_points.is_empty():
		var map := s.tempo_map()
		bpm = map.bpm_at(map.beat_at(s.position_seconds))
	# For plugins that keep time with the song (a synced delay, an arpeggiator).
	# Told only on a change: each is a call into the mixer, which waits on the audio thread while it mixes
	# (at ninety tracks, up to two milliseconds of a frame, to say what it already knew).
	var told := [bpm, s.beats_per_bar, s.beat_unit, s.loop_start, s.loop_end, s.looping and s.has_loop_range(),
			s.count_in_to if s.count_in_to >= 0.0 and s.playing and not s.pre_roll else -1.0]
	if told != _told:
		_told = told
		transport.set_tempo(bpm, s.beats_per_bar, s.beat_unit)
		transport.set_loop(s.loop_start, s.loop_end, s.looping and s.has_loop_range())
		# Nothing but the click before a count-in's end, as in Reaper; the song too with pre-roll.
		transport.set_hold(told[6])
	var headless := AudioServer.get_driver_name() == "Dummy"
	var all_now := false
	if s.playing:
		if not transport.is_playing() or s.position_seconds != _said:
			# Play pressed, or the playhead moved: the song from here, from the next block mixed.
			transport.play_from(s.position_seconds, MIX_SECONDS_AHEAD)
			all_now = true
		elif headless:
			# The dummy driver mixes in lumps too coarse to read a playhead from.
			s.position_seconds += delta
		else:
			s.position_seconds = _follow(_reading_now() + minf(_since_reading(), OutputLatency.seconds()), delta)
			if s.looping and s.has_loop_range() and s.position_seconds >= s.loop_end:
				s.position_seconds = s.loop_start + fmod(s.position_seconds - s.loop_end, s.loop_end - s.loop_start)
		_said = s.position_seconds
	elif backend.scrubbing():
		# A scrub's window: the song from where the hand has it, each move afresh, the playhead
		# standing where the scrub put it (GodotBackend.scrub).
		if backend.take_fresh_scrub() or not transport.is_playing():
			transport.play_from(s.position_seconds, MIX_SECONDS_AHEAD)
			all_now = true
		_said = NAN
	else:
		if transport.is_playing():
			transport.stop()
		_said = NAN
	# What each lane plays is worked out again for a share of the lanes a call (SHARES of them), so each
	# lane is looked at SHARES times less often: every lane every call was 1.4 ms a call at 90 tracks,
	# for lists that had almost never changed. All of them at once when the song starts or jumps.
	var share := 0
	for index in _lanes:
		for p in backend._players.get(index, []):
			_keep_playing(p, _lanes[index])
		if all_now or share % SHARES == _turn:
			_give(_lanes[index], index, clips_for(index))
			_play_through(_lanes[index], index)
		share += 1
	_turn = (_turn + 1) % SHARES
	_keep_playing(_click[1], _click[0])
	_give(_click[0], 0, click_clips())


## The playhead from the transport's reading: on by the frame's time and eased toward the reading,
## never back. The reading moves in blocks and is read between them, so it wobbles by a fraction
## of a block either way; a playhead that went back with it would take a punch's edge twice.
## A real jump (the loop going round, a seek) is followed at once.
const SNAP_SECONDS := 0.05
const EASE := 0.1


## The transport's song position, and how long ago (s) it last moved. It moves once a mixed block, so the
## time since is the time since the last mix, read on this thread: AudioServer.get_time_since_last_mix
## waits for the mixer's lock, and at ninety tracks that wait was nearly two milliseconds a frame.
func _reading_now() -> float:
	var reading: float = transport.song_seconds()
	if reading != _reading:
		_reading = reading
		_reading_at = Time.get_ticks_usec()
	return reading


func _since_reading() -> float:
	return (Time.get_ticks_usec() - _reading_at) / 1000000.0


var _reading := NAN
var _reading_at := 0


func _follow(reading: float, delta: float) -> float:
	var next := _said + delta
	var off := reading - next
	if absf(off) > SNAP_SECONDS:
		return reading
	return maxf(next + off * EASE, _said)


func _give(lane: Object, key: int, clips: Array) -> void:
	# Compared without the sounds themselves: their ids say which they are. Field by field rather
	# than through copies with the sound taken out, which cost a copy of every clip every call.
	if _same_clips(_given.get(key), clips):
		return
	_given[key] = clips.map(func(c: Dictionary) -> Dictionary:
		var d := c.duplicate()
		d.erase("wav")
		return d)
	lane.set_clips(clips)


## Whether `plain` (clips as last given, without their sounds) is `clips` but for the sounds.
static func _same_clips(plain, clips: Array) -> bool:
	if not plain is Array or (plain as Array).size() != clips.size():
		return false
	for i in clips.size():
		var a: Dictionary = plain[i]
		var b: Dictionary = clips[i]
		if a.size() != b.size() - (1 if b.has("wav") else 0):
			return false
		for k in b:
			if k != "wav" and (not a.has(k) or a[k] != b[k]):
				return false
	return true


## A track with an instrument plugin plays its notes through it, in its lane: the plugin and the
## notes given again when either changed.
func _play_through(lane: Object, index: int) -> void:
	var plugin = backend.track_instrument(index)
	var had: Array = _played.get(index, [null, null])
	if plugin != had[0]:
		lane.set_instrument(plugin)
		had = [plugin, null]
	if plugin != null:
		var notes := notes_for(index)
		if notes != had[1]:
			lane.set_notes(notes)
			had[1] = notes
	_played[index] = had


## Called when a track's chain changed: its instrument is looked at again on the next frame.
func follow_instrument(index: int) -> void:
	_played.erase(index)
	if _lanes.has(index) and backend.track_instrument(index) == null:
		_lanes[index].set_instrument(null)


## Every note of a track's MIDI items that sounds, in song seconds: flat [start, end, key,
## velocity, channel] repeating, as DawKitLane.set_notes takes them. An item's notes are cut to
## where it is not covered by a newer item, as its sound would be.
func notes_for(index: int) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var t: MixState.TrackState = backend.state.tracks.get(index)
	if t == null:
		return out
	var items: Array = t.items
	for n in items.size():
		var it := items[n] as MixState.ItemState
		if it.muted or it.length <= 0.0 or it.notes.is_empty():
			continue
		var later: Array = []
		for m in range(n + 1, items.size()):
			var o := items[m] as MixState.ItemState
			if not o.muted:
				later.append([o.start, o.end()])
		for seg in visible(it.start, it.end(), later):
			var notes := it.notes
			for i in range(0, notes.size() - 4, 5):
				var on := it.start + notes[i]
				if on < seg[0] or on >= seg[1]:
					continue
				out.append_array([on, minf(it.start + notes[i + 1], seg[1]), notes[i + 2], notes[i + 3], notes[i + 4]])
	return out


func _id_of(key: String) -> int:
	if not _ids.has(key):
		_ids[key] = _next_id
		_next_id += 1
	return _ids[key]


## The clips a track's lane plays now: each item that is not muted, cut where a newer one lies over
## it, as what it sounds like. A sound still being made (a MIDI render, a window of a demo part)
## is left out until it is there.
func clips_for(index: int) -> Array:
	var s := backend.state
	var t: MixState.TrackState = s.tracks.get(index)
	if t == null:
		return []
	var out: Array = []
	var items: Array = t.items
	for n in items.size():
		var it := items[n] as MixState.ItemState
		if it.muted or it.length <= 0.0:
			continue
		# With a comp, an item sounds only where the comp names its lane, and only an item of the
		# same lane lies over it; without one, as the items lie.
		var spans: Array = [[it.start, it.end()]]
		if not t.comp.is_empty():
			spans = comp_spans(t.comp, it.lane, it.start, it.end())
		var later: Array = []
		for m in range(n + 1, items.size()):
			var o := items[m] as MixState.ItemState
			if not o.muted and (t.comp.is_empty() or o.lane == it.lane):
				later.append([o.start, o.end()])
		for span in spans:
			for seg in visible(span[0], span[1], later):
				out.append_array(_item_clips(t, it, seg[0], seg[1]))
	return out


## The parts of [a, b) where `comp` ([start, end, lane] stretches) names `lane`, in order.
static func comp_spans(comp: Array, lane: int, a: float, b: float) -> Array:
	var out: Array = []
	for s in comp:
		if s[2] != lane:
			continue
		var from := maxf(a, s[0])
		var to := minf(b, s[1])
		if to - from > 0.000001:
			out.append([from, to])
	return out


## What is left of [a, b) once every span in `covers` is taken out of it, in order.
static func visible(a: float, b: float, covers: Array) -> Array:
	var spans: Array = [[a, b]]
	for c in covers:
		var next: Array = []
		for sp in spans:
			if c[1] <= sp[0] or c[0] >= sp[1]:
				next.append(sp)
				continue
			if c[0] > sp[0]:
				next.append([sp[0], c[0]])
			if c[1] < sp[1]:
				next.append([c[1], sp[1]])
		spans = next
	return spans.filter(func(sp): return sp[1] - sp[0] > 0.000001)


func _item_clips(t: MixState.TrackState, it: MixState.ItemState, a: float, b: float) -> Array:
	var base := {"gain": db_to_linear(it.gain_db),
			"fade_in": it.fade_in if is_equal_approx(a, it.start) else 0.0,
			"fade_out": it.fade_out if is_equal_approx(b, it.end()) else 0.0,
			"fade_shape": it.fade_shape, "fade_out_shape": it.fade_out_shape}
	if not it.source.is_empty():
		var wav := backend.take_stream(it.source, it.reversed)
		if wav == null:
			return []
		var c := _clip(base, ("rtake:" if it.reversed else "take:") + it.source, wav, a, b,
				it.source_offset + a - it.start)
		if it.is_looped():
			c["loop_start"] = it.loop_start
			c["loop_end"] = it.loop_end
		return [c]
	if not it.notes.is_empty():
		if backend.track_instrument(t.index) != null:
			# Played through the track's instrument plugin, note by note (`notes_for`).
			return []
		var midi := backend.midi_stream(it)
		if midi == null:
			return []
		return [_clip(base, "midi:" + GodotBackend.midi_key(it), midi, a, b, a - it.start)]
	if t.part == "":
		return []
	var s := backend.state
	if not backend.parts_windowed():
		# On the song's bar grid, not the item's start: a split or a move keeps the music on the beat.
		# One signature throughout, so the loop is BARS of its bars.
		var part: AudioStreamWAV = backend._parts.get(t.part)
		if part == null:
			return []
		var length := part.get_length()
		var c := _clip(base, "part:%s@%s" % [t.part, backend._parts_key], part, a, b, fposmod(a, length))
		c["loop_start"] = 0.0
		c["loop_end"] = length
		return [c]
	# Through the tempo's and signature's changes, a window of the part at a time: the one the
	# playhead is in and the next, as they are rendered.
	var map := s.tempo_map()
	var meter := s.meter()
	var here := floori(meter.bar_at(map.beat_at(clampf(s.position_seconds, a, b))) / DemoSong.BARS)
	var out: Array = []
	for loop in [here, here + 1]:
		var from := maxf(a, map.seconds_at(meter.beat_of_bar(loop * DemoSong.BARS)))
		var to := minf(b, map.seconds_at(meter.beat_of_bar((loop + 1) * DemoSong.BARS)))
		if to <= from:
			continue
		var window := backend._part_window(t.part, from)
		if window.is_empty():
			continue
		out.append(_clip(base, "win:" + backend.window_key(t.part, loop), window[0], from, to,
				from - float(window[1])))
	return out


func _clip(base: Dictionary, key: String, wav: AudioStreamWAV, a: float, b: float, offset: float) -> Dictionary:
	var c := base.duplicate()
	c["id"] = _id_of(key)
	c["wav"] = wav
	c["start"] = a
	c["length"] = b - a
	c["offset"] = offset
	return c


## The click's clips: none with the metronome off; one bar going round from before the song's
## start with one tempo and signature, else the window of the song's own clicks the playhead is in.
func click_clips() -> Array:
	var s := backend.state
	if not s.metronome:
		return []
	var rate := int(AudioServer.get_mix_rate())
	if not backend._click_windowed():
		var key := "click:%s/%d" % [s.tempo, s.beats_per_bar]
		var bar: AudioStreamWAV = backend.lane_click_bar(key, rate)
		var length := bar.get_length()
		# From far enough before the song's top for the longest count-in to land on it.
		var from := -length * float(MixState.COUNT_IN_MAX + 1)
		return [{"id": _id_of(key), "wav": bar, "start": from, "length": maxf(s.timeline_length(), 1.0) - from + 3600.0,
				"offset": fposmod(from, length), "loop_start": 0.0, "loop_end": length}]
	backend._click_window_for(s.position_seconds)
	# The window is the click player's stream, which with lanes is never played: it holds it.
	var wav: AudioStreamWAV = backend._click.stream if backend._click != null else null
	if wav == null:
		return []
	var key := "clickwin:%s@%s" % [backend._click_for, backend._click_from]
	return [{"id": _id_of(key), "wav": wav, "start": backend._click_from, "length": wav.get_length(), "offset": 0.0}]
