class_name GodotBackend
extends OfflineBackend

## The built-in DAW: Godot's own audio engine standing in for Reaper, for anyone who has no
## DAW of their own.
##
## It is the offline stand-in made audible. Everything the stand-in models -- the session, the
## arrangement, undo, the timeline edits, replication to guests -- is inherited unchanged, and
## this class adds the half that was missing: sound.
##
##   - one AudioServer bus per track, routed through its folder's bus to a master bus of our
##     own, so a fader, a pan, a mute or a solo is a real gain change;
##   - Godot's built-in effects (FXCatalogue) as the FX racks, each knob a real parameter;
##   - sends as a second player of the same part on a send bus into the destination, so the
##     reverb return returns reverb. The send bus holds the track's own pan and effect objects
##     (as a cue does), then the send's pan, and the player plays at the send level times the
##     fader: post-effects, post-fader, as Reaper sends by default;
##   - a track's width (TrackState.width, the stage table's ring) and then its pan in the bus's
##     tail, after every effect: an AudioEffectStereoEnhance whose pan_pullout is the width, then
##     the AudioEffectPanner that is the pan. Width before pan, as Reaper's stereo pan has it: the
##     enhancer folds each side toward the middle, so after the pan it would pull a panned track
##     back to the centre. Slot 0 stays a panner left at the centre, so `1 + fx` is still each
##     effect's slot. Only the track's own bus has the tail; its cue, probe and send copies take
##     the effect slots alone;
##   - a sidechain (a key send, SendState.key; docs/spatial_loop.md slice 20): a send bus like any
##     other, but played into KEYS_BUS, a muted bus that goes nowhere, rather than into its
##     destination's mix. Every compressor on the destination listens to it: its
##     AudioEffectCompressor.sidechain is the key's bus by name (`listen`), and with no key into
##     the track again, its own input;
##   - meters read off the buses' peaks rather than synthesised;
##   - a spectrum per track (`track_spectrum`, the EQ wall's; docs/spatial_loop.md part two, slice
##     36): an AudioEffectSpectrumAnalyzer at the very end of each track bus, after its width and
##     its pan, where no cue, probe or send copy takes it (they copy the effect slots alone);
##   - a cue per track on request (`set_cues`): a third player of the part, through the track's
##     own effects but not its fader, on a bus that plays to this machine's headphones only;
##   - a lean (`set_lean`, Ears.lean; docs/spatial_loop.md slice 19): one track's cue more, kept
##     at the track's own fader plus LEAN_DB, heard with headphones on or off while the mix comes
##     down under it, in this player's ears alone;
##   - a scrub (`scrub`, the DJ platter turned by hand; docs/spatial_loop.md part two slice 27):
##     with the transport stopped, a short window of the mix (SCRUB_WINDOW) wherever the hand has
##     just put the playhead, so the song is heard turning under it;
##   - a demo song (DemoSong), one synthesised part per instrument, played through the
##     timeline's items: an item is a window in which its track's part sounds;
##   - MIDI items played through the built-in instrument (DawKitTine), rendered per item; their
##     drum and pitched-item notes (channels 9 and 10) as drums and bells (ItemVoices).
##
## It is driven from the state's own signals rather than by overriding each command, so undo,
## redo, a guest's intent and a local hand all reach the speakers by the one path. Automation too:
## the stand-in's `follow_automation` moves the controls and this plays them, so a lane held by a
## write bead (`hold_lane`, docs/spatial_loop.md part two slice 22) is not followed and what is
## heard is the control the bead is moving.
##
##   - third-party plugins (CLAP, VST3, LV2: PluginCatalogue, HostedPlugins) beside Godot's
##     effects, with their own windows on the tablet, and instrument plugins playing a track's
##     notes through its lane.
##
## Not done: sample-accurate automation. A send runs the track's effects a
## second time on its own bus rather than tapping the track's output, because Godot routes a bus
## to exactly one place: the same input through the same settings, so the same sound, at the cost
## of the effects' work once per send.

const BUS_PREFIX := "R3D "
const MASTER_BUS := "R3D Master"
const CUE_PREFIX := "R3D Cue "
## Where the key sends play: a bus with nothing after it, muted, so a key is heard only by the
## compressors listening to it. A compressor reads its key bus's own buffer, which the mixer has
## filled (and, for a bus it has already mixed, scaled by that bus's volume and mute) by the time
## the compressor's bus is mixed, so the key buses play at full volume and only this one is muted.
## Before the track buses, so every key bus can send to it (a bus sends only to one before it).
const KEYS_BUS := "R3D Keys"
## How far a player may move from where it started against the song clock before it is put back
## (see `_drift`). Every player and the clock are moved by the same mixer, so this is for a player
## that stalled or was starved, not for steady running; a re-seek is a small click. More than a
## whole mix step: a reading jitters by up to half of one with where in the step it is taken.
const DRIFT_SECONDS := 0.025
## How many MIDI renders are kept before those of items no longer there are let go.
const KEPT_RENDERS := 32
## Where a render of a project never saved goes.
const RENDER_DIR := "user://renders"

## A track's spectrum (`track_spectrum`): the analyzer's FFT, how much it keeps, the gain that
## brings a sine to its own peak (a Hann window halves a bin), and how long it is read for after
## the last ask (ms), so a bus nobody looks at costs nothing.
const SPECTRUM_FFT := AudioEffectSpectrumAnalyzer.FFT_SIZE_4096
const SPECTRUM_BUFFER := 0.5
const SPECTRUM_GAIN := 2.0
const SPECTRUM_KEEP_MSEC := 1500

## The FX chains the demo opens with: track -> [[kind, {param name: normalised value}]].
const DEMO_FX := {
	2: [[&"eq", {"32 Hz": 0.68, "100 Hz": 0.6, "320 Hz": 0.38}], [&"compressor", {"Thresh": 0.62, "Ratio": 0.35, "Makeup": 0.2}]],
	6: [[&"compressor", {"Thresh": 0.55, "Ratio": 0.3, "Makeup": 0.25}]],
	7: [[&"chorus", {"Wet": 0.45, "Rate": 0.3, "Depth": 0.4}]],
	8: [[&"distortion", {"Drive": 0.25}], [&"delay", {"Time": 0.62, "Feedback": 0.55, "Dry": 1.0}]],
	10: [[&"eq", {"320 Hz": 0.42, "3.2 kHz": 0.62}], [&"compressor", {"Thresh": 0.6, "Ratio": 0.3, "Makeup": 0.2}]],
	12: [[&"filter", {"Cutoff": 0.72, "Resonance": 0.15}]],
	13: [[&"reverb", {"Size": 0.8, "Damping": 0.45, "Wet": 1.0, "Dry": 0.0, "Pre-delay": 0.05}]],
}

## Track index -> bus index.
var _bus := {}
## Track index -> its recent spectrum reads, oldest first (each BANDS powers, before the fader),
## Spectra.WINDOW's worth; when reading stops unasked (msec) and when the next read is due.
var _spectra := {}
var _spectra_until := 0
var _spectra_next := 0
## Track index -> [AudioStreamPlayer...]: the track's own player, then one per send.
var _players := {}
## Track index -> the [slot, destination, key] of each send its buses were built for, so a send
## level moving does not rebuild them and a send patched or pulled does.
var _built_sends := {}
## Track index -> fx index -> FX kind: a catalogue kind, or HOSTED + the plugin's key.
var _kinds := {}
## The third-party plugins loaded (host only), by the key their slot carries.
var hosted := HostedPlugins.new()
const HOSTED := "hosted:"
## Role -> finished part.
var _parts := {}
## The tempo and signature `_parts` were rendered at, "<tempo>/<sig>".
var _parts_key := ""
## With tempo or signature changes a part does not loop: it plays windows of itself through the
## map and meter (DemoSong.render_window), `window_key` -> [stream, seconds of its first sample], and
## the tasks of those still rendering, by key.
var _windows := {}
var _windows_pending := {}
var _master_bus := -1
var _capture: AudioEffectCapture
## The tracks being cued, in order.
var _cues: Array[int] = []
## The track leant in to (`set_lean`), 0 for none: cued as well as `_cues`, at its fader plus LEAN_DB.
var _lean := 0
## How much louder than its own fader a track leant in to is (dB).
const LEAN_DB := 6.0
## The points in a chain being probed (`set_taps`): Vector2i(track, slot), in order.
var _taps: Array[Vector2i] = []
## The song clock (`_drive_meters`): a silent loop, how many times it has gone round, where it was
## last read, the song position at its zero, and the playhead as it last set it.
const CLOCK_SECONDS := 8.0
## How many times a playing player has been put back on the clock: each is a small click, so
## this should stay near nothing. For the probe.
var reseeks := 0
var _clock: AudioStreamPlayer
var _clock_turns := 0
var _clock_raw := 0.0
var _clock_origin := 0.0
var _clock_said := -1.0
## Recorded take file name -> its sound, or null when the file is not on this machine.
var _take_streams := {}
## How long a window of clicks is when the tempo changes, and how near its end a new one is made.
const CLICK_WINDOW := 32.0
const CLICK_WINDOW_LEAD := 4.0
## Where the click's window starts in the song, in seconds.
var _click_from := 0.0
## The metronome: one bar of clicks (DawKitMetronome), looping, kept on the bar grid like a part.
var _click: AudioStreamPlayer
var _click_for := ""
## A MIDI item's sound, by what is in it (`midi_key`), rendered through the instrument
## (DawKitTine) on a worker thread; and the renders still running, as [task, [result]].
var _midi_streams := {}
var _midi_tasks := {}


## Players sound from the next mix on, so a count begun on its first click would clip it: begun
## this much before, it is heard whole (measured: 5 ms late without).
const COUNT_IN_LEAD := 0.05


func _init() -> void:
	count_in_lead = COUNT_IN_LEAD


## The song through dawkit's native lanes (LaneEngine), sample-accurate, where the core is built
## and a sound card mixes; null for players started and steered a frame at a time, as before.
var lanes: LaneEngine = null
## Off for the suite's checks of the players themselves.
var lanes_wanted := true


## Tracks' inputs heard through them, live (InputMonitor).
var monitors: InputMonitor


func _start_monitors() -> void:
	if monitors != null or AudioServer.get_driver_name() == "Dummy":
		return
	monitors = InputMonitor.new()
	monitors.name = "Monitors"
	add_child(monitors)


func _drive_monitors() -> void:
	_start_monitors()
	if monitors != null:
		monitors.drive(state, monitor_outlets)


func _start_lanes() -> void:
	if lanes != null:
		lanes.build()
		return
	if not lanes_wanted or not LaneEngine.available() or AudioServer.get_driver_name() == "Dummy":
		return
	lanes = LaneEngine.new()
	lanes.name = "Lanes"
	lanes.backend = self
	add_child(lanes)
	lanes.build()
	hosted.set_transport(lanes.transport)


## Where the first frame mixed after play is pressed now is in the song: with lanes, where the
## playhead stood; with players, wherever the song has got to by the next mix (start_at).
func first_frame_at(expected: float) -> float:
	return expected if lanes != null else start_at(expected)

func summary() -> String:
	var waiting := _waiting_roles().size()
	return "built-in: Godot audio" + (" (rendering %d parts)" % waiting if waiting > 0 else "")


func can(capability: StringName) -> bool:
	if capability == Capability.RENDER or capability == Capability.SCRUB or capability == Capability.SPECTRA:
		return true
	if capability == Capability.PLUGIN_WINDOW and HostedPlugins.available():
		return true
	return super(capability)


## A hosted plugin's own window (HostedPluginWindow); Godot's effects have none, and the stand-in
## picture is the stand-in's.
func open_plugin_window(track_index: int, fx_index: int) -> PluginWindow:
	var p = hosted_plugin(track_index, fx_index)
	if p != null:
		return HostedPluginWindow.opening(p) if p.is_loaded() else null
	return super(track_index, fx_index)


func has_plugin_window(track_index: int, fx_index: int) -> bool:
	var p = hosted_plugin(track_index, fx_index)
	if p != null:
		return p.editor_supported()
	return stand_in_windows


## Plugin windows here are worked by the engine itself, with every click.
func works_own_plugin_windows() -> bool:
	return HostedPlugins.available() or super()


## The render under way, if one is.
var rendering: MixRender
var _looping_before_render := false


## In real time (MixRender): the song plays the range once. A second render while one runs is
## refused, as is one with no project length to it.
func render(stems: bool, bits := 24, normalise := false, rate := 48000, flac := false) -> void:
	if rendering != null:
		render_finished.emit(PackedStringArray(), PackedStringArray(["a render is already running"]))
		return
	var r := MixRender.new()
	r.name = "Render"
	r.backend = self
	var looped := state.looping and state.loop_end - state.loop_start > 0.01
	r.from = state.loop_start if looped else 0.0
	r.to = state.loop_end if looped else state.timeline_length()
	var title := project_title.strip_edges().validate_filename()
	r.name_stem = title if not title.is_empty() else "Untitled"
	r.bits = bits
	r.file_rate = rate
	r.flac = flac
	r.normalise = normalise
	var base := project_path.get_base_dir() if not project_path.is_empty() else ProjectSettings.globalize_path(RENDER_DIR)
	r.folder = base.path_join("%s renders" % r.name_stem)
	if stems:
		r.stems = state.track_indices()
	# Played once through, not round the loop.
	_looping_before_render = state.looping
	state.looping = false
	var problem := r.begin()
	if not problem.is_empty():
		state.looping = _looping_before_render
		render_finished.emit(PackedStringArray(), PackedStringArray([problem]))
		return
	rendering = r
	r.finished.connect(_on_rendered)
	add_child(r)


## The track frozen being rendered: its index, or 0.
var _freezing := 0


## Play the song once through and keep the track's sound, after its plugins and before its fader, as
## a file in the takes folder; then the track is frozen to it. Refused while another render runs, for
## a track already frozen, or for one with nothing on it.
func freeze_track(track_index: int) -> void:
	var t: MixState.TrackState = state.tracks.get(track_index)
	if t == null or t.is_frozen() or t.items.is_empty() or not _bus.has(track_index):
		render_finished.emit(PackedStringArray(), PackedStringArray(["that track cannot be frozen"]))
		return
	if rendering != null:
		render_finished.emit(PackedStringArray(), PackedStringArray(["a render is already running"]))
		return
	var r := MixRender.new()
	r.name = "Freeze"
	r.backend = self
	r.from = 0.0
	r.to = state.timeline_length()
	r.name_stem = "freeze %d %d" % [track_index, Time.get_ticks_msec()]
	r.bits = 32
	r.file_rate = int(AudioServer.get_mix_rate())
	r.pre_fader = true
	r.folder = ProjectSettings.globalize_path(AudioTake.DIR)
	r.stems = [track_index]
	_looping_before_render = state.looping
	state.looping = false
	var problem := r.begin()
	if not problem.is_empty():
		state.looping = _looping_before_render
		render_finished.emit(PackedStringArray(), PackedStringArray([problem]))
		return
	_freezing = track_index
	rendering = r
	r.finished.connect(_on_rendered)
	add_child(r)


func _on_rendered(files: PackedStringArray, problems: PackedStringArray) -> void:
	rendering = null
	if _freezing > 0:
		var index := _freezing
		_freezing = 0
		files = _frozen(index, files, problems)
	state.looping = _looping_before_render
	state.transport_changed.emit()
	render_finished.emit(files, problems)


## The track's stem among a freeze's `files`, put in as the frozen item. The files left, and the
## problems, are for `render_finished`.
func _frozen(index: int, files: PackedStringArray, problems: PackedStringArray) -> PackedStringArray:
	var label := ("%s.wav" % state.track(index).display_name().validate_filename())
	var stem := ""
	for f in files:
		if f.ends_with("- " + label):
			stem = f
	if stem.is_empty():
		if problems.is_empty():
			problems.append("the frozen sound was not written")
		return PackedStringArray()
	var sound := DawKitAudioFile.read(stem)
	if not str(sound["error"]).is_empty():
		problems.append("the frozen sound could not be read: %s" % sound["error"])
		return PackedStringArray()
	var item := MixState.ItemState.new()
	item.start = 0.0
	item.length = float((sound["samples"] as PackedFloat32Array).size()) / float(maxi(int(sound["channels"]), 1)) / float(maxi(int(sound["rate"]), 1))
	item.name = "%s (frozen)" % state.track(index).display_name()
	item.source = stem.get_file()
	item.peaks = AudioTake.overview_of(stem)
	take_peaks[item.source] = item.peaks
	if not _locally_freeze(index, item):
		problems.append("the track could not be frozen")
	return PackedStringArray([stem])


func open(options: Dictionary = {}) -> bool:
	super(options)
	# The stand-in opens rolling, so its photographs show a live desk. An application that
	# starts playing music the moment it opens is a rude one: this one opens at the top,
	# stopped, and waits for play.
	state.playing = false
	state.position_seconds = 0.0
	state.position_string = state.bar_beat(0.0)
	_dress_fx()
	_build_buses()
	_start_lanes()
	_connect_state()
	if HostedPlugins.available():
		# A scan finishing after the engine opened offers what it found.
		var catalogue := PluginCatalogue.shared()
		if not catalogue.changed.is_connected(publish_fx_choices):
			catalogue.changed.connect(publish_fx_choices)
	_render_parts(true)
	_apply_everything()
	connection_changed.emit()
	return true


func close() -> void:
	_finish_renders()
	if monitors != null:
		monitors.stop_all()
	super()
	hosted.clear()
	for list in _players.values():
		for p in list:
			(p as Node).queue_free()
	_players.clear()
	_remove_buses()


func _exit_tree() -> void:
	_finish_renders()
	# Only while it still has buses: closed (DAW.use closes the old engine, then frees it at the
	# frame's end), its buses are gone, and the "R3D" buses there now are the next engine's.
	if not _bus.is_empty() or _master_bus >= 0:
		_remove_buses()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_finish_renders()


## Every render still running, waited for: a task left running when the engine goes away runs on
## into freed memory, and one never waited for aborts the program at exit.
func _finish_renders() -> void:
	for key in _midi_tasks:
		WorkerThreadPool.wait_for_task_completion(_midi_tasks[key][0])
	_midi_tasks.clear()
	for key in _windows_pending:
		WorkerThreadPool.wait_for_task_completion(_windows_pending[key][0])
	_windows_pending.clear()


# --- the mix ------------------------------------------------------------------------------

## The stand-in's FX are names standing for Reaper plugins. Here they become Godot effects,
## with the parameter names, ranges and readings of the effects they are.
func _dress_fx() -> void:
	for index in state.track_indices():
		(state.tracks[index] as MixState.TrackState).fx.clear()
	_kinds.clear()
	for index in DEMO_FX:
		if not state.tracks.has(index):
			continue
		for spec in DEMO_FX[index]:
			add_effect(index, spec[0], spec[1])


func fx_kind(track_index: int, fx_index: int) -> StringName:
	return _kinds.get(track_index, {}).get(fx_index, &"")


## A whole project has been put into the cache: its effects, its buses and its players are made
## again from it, and the song's parts rendered at its tempo.
func _fx_kinds() -> Dictionary:
	return _kinds.duplicate(true)


func project_loaded(kinds: Dictionary) -> void:
	_kinds = kinds.duplicate(true)
	_take_streams.clear()
	for list in _players.values():
		for p in list:
			(p as Node).queue_free()
	_players.clear()
	_build_buses()
	_start_lanes()
	_apply_everything()
	_render_parts(true)


## Puts an effect at the end of a track's chain. `settings` are by parameter name, normalised.
func add_effect(track_index: int, kind: StringName, settings := {}) -> int:
	var t := state.track(track_index)
	var fx_index := t.fx.size()
	var f := state.fx(track_index, fx_index)
	f.name = FXCatalogue.kinds()[kind]["name"]
	var defaults := FXCatalogue.defaults(kind)
	var params := FXCatalogue.params(kind)
	for pi in params.size():
		f.param_names[pi] = params[pi].name
		f.params[pi] = float(settings.get(params[pi].name, defaults[pi]))
	if not _kinds.has(track_index):
		_kinds[track_index] = {}
	_kinds[track_index][fx_index] = kind
	if _bus.has(track_index):
		# Before the tail, so slot 1 + fx_index is still this effect and the width and pan stay last.
		AudioServer.add_bus_effect(_bus[track_index], _make_effect(kind), 1 + fx_index)
		_apply_fx(track_index, fx_index)
		_build_sends(track_index)
		if _cued(track_index):
			_build_cues()
	state.fx_changed.emit(track_index, fx_index)
	return fx_index


## Godot's own effects, by their catalogue kind, then every plugin installed on the host, as
## "plugin:<format>:<id>" with the name the wire gives it ("VST3: Mantra", "CLAPi: Surge XT").
func fx_choices() -> Array:
	var out: Array = []
	for k in FXCatalogue.kinds():
		out.append([String(k), FXCatalogue.kinds()[k]["name"]])
	if HostedPlugins.available():
		for p in PluginCatalogue.shared().plugins():
			out.append([plugin_choice(p), "%s%s: %s" % [p["format"], "i" if p["instrument"] else "", PluginCatalogue.display_name(p)]])
	return out


static func plugin_choice(info: Dictionary) -> String:
	return "plugin:%s:%s" % [info["format"], info["id"]]


## The effect a slot of `kind` puts on its bus. An instrument's slot holds a stand-in that
## changes nothing, so every slot is still at 1 + its index: the instrument itself plays in
## the track's lane, before the bus.
func _make_effect(kind: StringName) -> AudioEffect:
	var k := String(kind)
	if k.begins_with(HOSTED):
		var e = hosted.effect(k.substr(HOSTED.length()))
		return e if e != null else AudioEffectAmplify.new()
	return FXCatalogue.make(kind)


func _new_fx_row(plugin: String) -> Dictionary:
	if plugin.begins_with("plugin:"):
		var rest := plugin.substr(7)
		var colon := rest.find(":")
		var info := PluginCatalogue.shared().find(rest.left(colon), rest.substr(colon + 1)) \
				if colon > 0 and HostedPlugins.available() else {}
		if info.is_empty():
			return {}
		# Threaded, the slot goes in at once, named, and fills in once the plugin has loaded
		# (drive_plugin_loads).
		var key := hosted.host(info)
		if key == "":
			push_warning("%s would not load: %s" % [info["name"], hosted.last_error])
			Session.notice.emit("%s would not load: %s" % [info["name"], hosted.last_error])
			return {}
		return hosted.row(key)
	var kind := StringName(plugin)
	if not FXCatalogue.kinds().has(kind):
		return {}
	var params := FXCatalogue.params(kind)
	var defaults := FXCatalogue.defaults(kind)
	var row := {"name": FXCatalogue.kinds()[kind]["name"], "enabled": true, "wet": 1.0, "preset": "",
			"params": {}, "param_names": {}}
	for pi in params.size():
		row["params"][pi] = float(defaults[pi])
		row["param_names"][pi] = params[pi].name
	return row


## Whenever a chain is laid down -- a plugin moved, added or removed, or any of those undone --
## the effects on the bus follow it, by the name each slot now holds: a copy is a new effect of
## the same kind, not the same one.
func _set_fx_chain(track_index: int, rows: Array) -> void:
	var kept := []
	for row in rows:
		if not _failed_keys.has(row.get("key", "")):
			kept.append(_filled(row))
	super(track_index, kept)
	_restack(track_index)


## Lay a track's bus effects down again in the order its chain now says.
func _restack(track_index: int) -> void:
	var by_name := {}
	for k in FXCatalogue.kinds():
		by_name[FXCatalogue.kinds()[k]["name"]] = k
	var kinds := {}
	var keys := {}
	for fx_index in state.track(track_index).plugins():
		var f := state.fx(track_index, fx_index)
		if f.host_key != "" and hosted.has(f.host_key):
			# A copy of a slot names the same plugin as the slot it was copied from: it gets one of
			# its own, set the same.
			if _key_in_use(f.host_key, track_index, fx_index):
				var copy := hosted.clone(f.host_key)
				if copy == "":
					continue
				f.host_key = copy
			kinds[fx_index] = StringName(HOSTED + f.host_key)
		elif by_name.has(f.name):
			kinds[fx_index] = by_name[f.name]
	_kinds[track_index] = kinds
	_follow_instrument(track_index)
	if not _bus.has(track_index):
		return
	var b: int = _bus[track_index]
	# Every effect slot, between slot 0 and the tail (width, pan), which are the track's own and not
	# plugins; a capture a render has hung on the end stays where it is.
	for i in range(_fx_end(b) - 1, 0, -1):
		AudioServer.remove_bus_effect(b, i)
	var order: Array = kinds.keys()
	order.sort()
	for n in order.size():
		AudioServer.add_bus_effect(b, _make_effect(kinds[order[n]]), 1 + n)
	_build_sends(track_index)
	for fx_index in order:
		_apply_fx(track_index, fx_index)
	if _cued(track_index):
		_build_cues()


## Whether a slot before (track, fx) -- this track's earlier slots, or any other track's --
## already holds plugin `key`.
func _key_in_use(key: String, track_index: int, fx_index: int) -> bool:
	for t in state.track_indices():
		for i in state.track(t).plugins():
			if t == track_index and i >= fx_index:
				continue
			if state.fx(t, i).host_key == key:
				return true
	return false


## What the hosted plugin in a slot reports, in samples.
func fx_latency(track_index: int, fx_index: int) -> int:
	var p := hosted_plugin(track_index, fx_index)
	return int(p.latency()) if p != null else 0


## Whether the slot's plugin is still loading (HostedPlugins.host): named, but with nothing on
## the bus and no parameters yet.
func fx_loading(track_index: int, fx_index: int) -> bool:
	var kind := String(fx_kind(track_index, fx_index))
	return kind.begins_with(HOSTED) and hosted.is_loading(kind.substr(HOSTED.length()))


## The plugin a slot holds, or null. One still loading is here too (it names itself and gives the
## state it is being given, so a project saved meanwhile keeps it), but plays nothing yet.
func hosted_plugin(track_index: int, fx_index: int) -> Object:
	var kind := String(fx_kind(track_index, fx_index))
	return hosted.plugin(kind.substr(HOSTED.length())) if kind.begins_with(HOSTED) else null


## The instrument plugin a track plays its notes through: the first instrument in its chain, or
## null for the built-in one.
func track_instrument(track_index: int) -> Object:
	if not state.tracks.has(track_index):
		return null
	for fx_index in state.track(track_index).plugins():
		var p = hosted_plugin(track_index, fx_index)
		if p != null and p.is_loaded() and p.is_instrument() and state.fx(track_index, fx_index).enabled:
			return p
	return null


## The track's lane plays through its instrument plugin, if it has one now.
func _follow_instrument(track_index: int) -> void:
	if lanes != null:
		lanes.follow_instrument(track_index)


## Which track's bus each track sends into: its folder's, or the master's.
func parent_of(index: int) -> int:
	return state.folder_parent(index)


func _build_buses() -> void:
	_remove_buses()
	# Its master plays into the app's Mix bus, which has to be there first: a bus only sends to
	# one before it.
	AudioPorts.ensure_buses()
	_master_bus = AudioServer.bus_count
	AudioServer.add_bus(_master_bus)
	AudioServer.set_bus_name(_master_bus, MASTER_BUS)
	AudioServer.set_bus_send(_master_bus, AudioPorts.bus(AudioPorts.MIX))
	AudioServer.add_bus_effect(_master_bus, AudioEffectPanner.new())
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -0.3
	AudioServer.add_bus_effect(_master_bus, limiter)
	# What a host hands its guests' ears: this bus and nothing else, so the studio's own clicks
	# and footsteps stay in the room they were made in. See `mix_source`.
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 0.25
	AudioServer.add_bus_effect(_master_bus, _capture)
	# The loudness meter's own tap (`_drive_loudness`): a second capture, so reading it takes
	# nothing from what the guests are sent.
	_loud_capture = AudioEffectCapture.new()
	_loud_capture.buffer_length = LOUDNESS_BUFFER
	AudioServer.add_bus_effect(_master_bus, _loud_capture)
	var keys := AudioServer.bus_count
	AudioServer.add_bus(keys)
	AudioServer.set_bus_name(keys, KEYS_BUS)
	AudioServer.set_bus_send(keys, MASTER_BUS)
	AudioServer.set_bus_mute(keys, true)

	for index in state.track_indices():
		var b := AudioServer.bus_count
		AudioServer.add_bus(b)
		AudioServer.set_bus_name(b, "%s%d" % [BUS_PREFIX, index])
		_bus[index] = b
		AudioServer.add_bus_effect(b, AudioEffectPanner.new())
		var kinds: Dictionary = _kinds.get(index, {})
		for fx_index in kinds.size():
			AudioServer.add_bus_effect(b, _make_effect(kinds[fx_index]))
		AudioServer.add_bus_effect(b, AudioEffectStereoEnhance.new())
		AudioServer.add_bus_effect(b, AudioEffectPanner.new())
		AudioServer.add_bus_effect(b, _new_analyzer())
	for index in _bus:
		var parent := parent_of(index)
		AudioServer.set_bus_send(_bus[index],
				AudioServer.get_bus_name(_bus[parent]) if parent > 0 else MASTER_BUS)

	for index in state.track_indices():
		var list: Array = []
		var own := AudioStreamPlayer.new()
		own.bus = AudioServer.get_bus_name(_bus[index])
		add_child(own)
		list.append(own)
		_players[index] = list
	_built_sends.clear()
	for index in state.track_indices():
		_build_sends(index)
	if not _cued_tracks().is_empty() or not _taps.is_empty():
		_build_cues()


static func send_bus(index: int, dest: int) -> String:
	return "%s%d>%d" % [BUS_PREFIX, index, dest]


func _send_shape(index: int) -> Array:
	var out: Array = []
	var t: MixState.TrackState = state.tracks[index]
	var slots: Array = t.sends.keys()
	slots.sort()
	for slot in slots:
		var sd: MixState.SendState = t.sends[slot]
		out.append([slot, sd.resolve(state), sd.key])
	return out


## A track's send buses and players, made again: one bus per send into its destination, holding
## the track's pan, then the track bus's own effect objects (a knob on the rack turns the send's
## too), then the send's pan. A key send's bus plays into KEYS_BUS instead, where only the
## destination's compressors hear it (`listen`).
func _build_sends(index: int) -> void:
	if not _bus.has(index):
		return
	var list: Array = _players.get(index, [])
	for p in list.filter(func(p: Node) -> bool: return p.has_meta(&"send")):
		list.erase(p)
		(p as AudioStreamPlayer).stop()
		(p as Node).queue_free()
	var prefix := "%s%d>" % [BUS_PREFIX, index]
	for i in range(AudioServer.bus_count - 1, 0, -1):
		if AudioServer.get_bus_name(i).begins_with(prefix):
			AudioServer.remove_bus(i)
	var b: int = _bus[index]
	_built_sends[index] = _send_shape(index)
	for row in _built_sends[index]:
		var dest: int = row[1]
		if not _bus.has(dest):
			continue
		var sb := AudioServer.bus_count
		AudioServer.add_bus(sb)
		AudioServer.set_bus_name(sb, send_bus(index, dest))
		# A key goes to the destination's detectors, never into its mix: that would make a
		# sidechain an ordinary send.
		AudioServer.set_bus_send(sb, KEYS_BUS if row[2] else AudioServer.get_bus_name(_bus[dest]))
		AudioServer.add_bus_effect(sb, AudioEffectPanner.new())
		for slot in range(1, _fx_end(b)):
			AudioServer.add_bus_effect(sb, AudioServer.get_bus_effect(b, slot))
			AudioServer.set_bus_effect_enabled(sb, slot, AudioServer.is_bus_effect_enabled(b, slot))
		AudioServer.add_bus_effect(sb, AudioEffectPanner.new())
		var p := AudioStreamPlayer.new()
		p.bus = AudioServer.get_bus_name(sb)
		p.set_meta(&"send", row[0])
		add_child(p)
		list.append(p)
	_players[index] = list
	_apply_tracks()
	listen()


## The bus of the first key send into track `index` (by `send_bus`), or empty for none.
func key_bus_into(index: int) -> StringName:
	var from: Array = _built_sends.keys()
	from.sort()
	for source in from:
		for row in _built_sends[source]:
			if row[2] and int(row[1]) == index and AudioServer.get_bus_index(send_bus(source, index)) >= 0:
				return StringName(send_bus(source, index))
	return &""


## Every compressor on every track listening to the key sent into that track, or to its own input
## with none: AudioEffectCompressor.sidechain is the key's bus by name. On the effect objects, so
## the track's cue and send copies, which hold the same objects, listen too. After any send or
## chain is made again.
func listen() -> void:
	for index in _bus:
		var key := key_bus_into(index)
		var b: int = _bus[index]
		for slot in range(1, _fx_end(b)):
			var comp := AudioServer.get_bus_effect(b, slot) as AudioEffectCompressor
			if comp != null and comp.sidechain != key:
				comp.sidechain = key


## The bus a track's cue plays on, by name: whatever its level, it is heard only through a pair
## of headphones (Ears).
static func cue_bus(index: int) -> StringName:
	return StringName(CUE_PREFIX + str(index))


## Play a cue of each of `indices` (track indices), and of nothing else: for a personal mix
## (PersonalMix) that has a channel strip's send patched. A cue is the track as it leaves its
## effects, before its fader and pan -- the pre-fader cue send a console gives a musician, so the
## engineer pulling the vocal down in the mix does not pull it out of the singer's ears. It
## follows the track's mute. It plays in time with the track because it is the same part, kept
## to the same clock by `_sync_players`, not a copy of the track's sound taken off its bus.
func set_cues(indices: Array) -> void:
	var want: Array[int] = []
	for i in indices:
		if state.tracks.has(int(i)) and int(i) not in want:
			want.append(int(i))
	want.sort()
	if want == _cues:
		return
	_cues = want
	_build_cues()


func cues() -> Array[int]:
	return _cues.duplicate()


## Lean in to track `index`, or 0 for none: a cue of it as `set_cues` makes one, beside theirs,
## whose bus `_apply_tracks` keeps at the track's own fader (and its VCA) plus LEAN_DB, so the
## track lifts out of the mix by that much over Ears' lowered mix, and follows its fader while it
## is leant in to. Nothing in the state changes.
func set_lean(index: int) -> void:
	var want := index if state.tracks.has(index) else 0
	if want == _lean:
		return
	_lean = want
	_build_cues()


func leaning() -> int:
	return _lean


## The tracks with a cue: the personal mix's and the lean's.
func _cued_tracks() -> Array[int]:
	var out := _cues.duplicate()
	if _lean > 0 and _lean not in out:
		out.append(_lean)
	return out


## The bus a probe at one point in a track's chain plays on: the track as it leaves the plugin in
## `slot`, before the ones after it. Heard only through headphones, as a cue is.
static func tap_bus(index: int, slot: int) -> StringName:
	return StringName("%s%d after %d" % [CUE_PREFIX, index, slot])


## Play a probe at each of `points` (Vector2i(track, slot)), and of nothing else: for a personal
## mix with a plug in a rack unit's OUT. A cue cut short: the same part, through the track's own
## effects up to and including that slot, before its fader.
func set_taps(points: Array) -> void:
	var want: Array[Vector2i] = []
	for p in points:
		var at := p as Vector2i
		if state.tracks.has(at.x) and at.y >= 0 and at not in want:
			want.append(at)
	want.sort()
	if want == _taps:
		return
	_taps = want
	_build_cues()


func taps() -> Array[Vector2i]:
	return _taps.duplicate()


## Whether a track has a cue or a probe on it, which an effect changing must build again.
func _cued(index: int) -> bool:
	return index in _cued_tracks() or _taps.any(func(t: Vector2i) -> bool: return t.x == index)


## The cue buses and their players, made again from `_cues`. Each bus holds the track bus's own
## effect objects, so a knob on the rack turns the cue's too; an effect added, removed or moved
## changes those objects, and comes here again.
func _build_cues() -> void:
	for index in _players:
		var list: Array = _players[index]
		for p in list.filter(func(p: Node) -> bool: return p.has_meta(&"cue")):
			list.erase(p)
			# Stopped now, not when it is freed: for the rest of this frame its bus is gone, and
			# a player whose bus is gone plays to Master.
			(p as AudioStreamPlayer).stop()
			(p as Node).queue_free()
	for i in range(AudioServer.bus_count - 1, 0, -1):
		if AudioServer.get_bus_name(i).begins_with(CUE_PREFIX):
			AudioServer.remove_bus(i)
	for index in _cued_tracks():
		if not _bus.has(index):
			continue
		var b: int = _bus[index]
		var cb := AudioServer.bus_count
		AudioServer.add_bus(cb)
		AudioServer.set_bus_name(cb, cue_bus(index))
		AudioServer.set_bus_send(cb, &"Master")
		# Past slot 0 and short of the tail (the width, then the pan), which are the track's
		# place in the mix and not its sound.
		for slot in range(1, _fx_end(b)):
			AudioServer.add_bus_effect(cb, AudioServer.get_bus_effect(b, slot))
			AudioServer.set_bus_effect_enabled(cb, slot - 1, AudioServer.is_bus_effect_enabled(b, slot))
		var p := AudioStreamPlayer.new()
		p.bus = cue_bus(index)
		p.set_meta(&"cue", true)
		add_child(p)
		_players[index].append(p)
	for at in _taps:
		if not _bus.has(at.x):
			continue
		var b: int = _bus[at.x]
		var tb := AudioServer.bus_count
		AudioServer.add_bus(tb)
		AudioServer.set_bus_name(tb, tap_bus(at.x, at.y))
		AudioServer.set_bus_send(tb, &"Master")
		# Past slot 0, up to and including the probed slot (bus slot 1 + fx slot).
		for slot in range(1, mini(at.y + 2, _fx_end(b))):
			AudioServer.add_bus_effect(tb, AudioServer.get_bus_effect(b, slot))
			AudioServer.set_bus_effect_enabled(tb, slot - 1, AudioServer.is_bus_effect_enabled(b, slot))
		var tp := AudioStreamPlayer.new()
		tp.bus = tap_bus(at.x, at.y)
		tp.set_meta(&"cue", true)
		add_child(tp)
		_players[at.x].append(tp)
	_apply_tracks()


func _remove_buses() -> void:
	if lanes != null:
		lanes.clear()
	_drop_probes()
	for i in range(AudioServer.bus_count - 1, 0, -1):
		if AudioServer.get_bus_name(i).begins_with(BUS_PREFIX):
			AudioServer.remove_bus(i)
	_bus.clear()
	_spectra.clear()
	_master_bus = -1
	_capture = null
	_finish_loudness(false)
	_loud_capture = null


func _connect_state() -> void:
	if not state.track_changed.is_connected(_on_track_changed):
		state.track_changed.connect(_on_track_changed)
		state.master_changed.connect(func(f):
			_apply_master()
			if f == &"vca":
				_apply_tracks())
		state.fx_changed.connect(_apply_fx)
		state.transport_changed.connect(_on_transport_changed)


func _on_track_changed(index: int, field: StringName) -> void:
	if field == &"sends" and _bus.has(index) and _send_shape(index) != _built_sends.get(index, []):
		_build_sends(index)
		return
	_apply_tracks()


func _apply_everything() -> void:
	_apply_master()
	_apply_tracks()
	for index in _kinds:
		for fx_index in _kinds[index]:
			_apply_fx(index, fx_index)


func _apply_master() -> void:
	if _master_bus < 0:
		return
	AudioServer.set_bus_volume_db(_master_bus, taper_to_db(state.master.volume))
	(AudioServer.get_bus_effect(_master_bus, 0) as AudioEffectPanner).pan = (state.master.pan - 0.5) * 2.0


## The soloed tracks, worked out again only when a solo changes or a track comes or goes
## (MixState.TrackState.solo_version, as SignalBeads.any_solo keeps it): `audible` is asked for every
## track (each spectrum read asks it), and filtering every track for each was ninety times ninety looks a frame.
func _soloed() -> Array:
	var key := [state.get_instance_id(), MixState.TrackState.solo_version, state.tracks.size()]
	if key != _soloed_key:
		_soloed_key = key
		_soloed_list = state.track_indices().filter(func(i): return state.tracks[i].solo)
	return _soloed_list


var _soloed_key := []
var _soloed_list: Array = []


## Whether a track can be heard, given every mute and solo on the desk. Solo is solo-in-place:
## a soloed track's folder and the returns it sends to stay up, or soloing a snare would
## take away the drum bus it plays through and the reverb it sits in.
func audible(index: int) -> bool:
	return _audible_among(index, _soloed())


## `audible`, given which tracks are soloed.
func _audible_among(index: int, soloed: Array) -> bool:
	var t: MixState.TrackState = state.tracks[index]
	if t.mute:
		return false
	if soloed.is_empty() or t.solo:
		return true
	for s in soloed:
		# Under a soloed folder, or the folder a soloed track plays through.
		var up := parent_of(index)
		while up > 0:
			if up == s:
				return true
			up = parent_of(up)
		up = parent_of(s)
		while up > 0:
			if up == index:
				return true
			up = parent_of(up)
		for send in (state.tracks[s] as MixState.TrackState).sends.values():
			if (send as MixState.SendState).resolve(state) == index:
				return true
	return false


func _apply_tracks() -> void:
	for index in _bus:
		var t: MixState.TrackState = state.tracks[index]
		var b: int = _bus[index]
		AudioServer.set_bus_volume_db(b, taper_to_db(t.volume) + (state.vca_db(t.group) if t.volume > 0.0 else 0.0))
		AudioServer.set_bus_mute(b, not audible(index))
		# With its master send off (MixState.TrackState.main_send) it plays into the muted keys bus:
		# heard through its sends alone.
		var parent := parent_of(index)
		var to := StringName((AudioServer.get_bus_name(_bus[parent]) if parent > 0 and _bus.has(parent) else MASTER_BUS)
				if t.main_send else KEYS_BUS)
		if AudioServer.get_bus_send(b) != to:
			AudioServer.set_bus_send(b, to)
		# Slot 0 holds the rack's place and is left at the centre; the pan is the tail's, after
		# the width, so narrowing a panned track keeps it where it was put.
		(AudioServer.get_bus_effect(b, 0) as AudioEffectPanner).pan = 0.0
		var wide := width_effect(index)
		if wide != null:
			wide.pan_pullout = clampf(t.width, 0.0, 1.0)
		var panner := pan_effect(index)
		if panner != null:
			panner.pan = (t.pan - 0.5) * 2.0
		for p in _players.get(index, []):
			if p.has_meta(&"cue"):
				var cb := AudioServer.get_bus_index(p.bus)
				AudioServer.set_bus_mute(cb, t.mute)
				# Leant in to: as loud as its fader has it in the mix, and LEAN_DB more.
				if index == _lean and p.bus == cue_bus(index):
					AudioServer.set_bus_volume_db(cb, taper_to_db(t.volume) + LEAN_DB
							+ (state.vca_db(t.group) if t.volume > 0.0 else 0.0))
				elif p.bus == cue_bus(index):
					AudioServer.set_bus_volume_db(cb, 0.0)
			elif p.has_meta(&"send"):
				var send: MixState.SendState = t.sends.get(p.get_meta(&"send"))
				# Post-fader, the way a reverb send usually is: the track's own fader is folded
				# in, so pulling the vocal down pulls its reverb down with it. Pre-fader, it is
				# not, nor the track's pan: the send hears the track as it leaves its effects.
				var pre := send != null and send.pre_fader
				p.volume_db = taper_to_db(send.volume) + (0.0 if pre else taper_to_db(t.volume)) \
						if send != null else -80.0
				# Kept for `_sync_players`, which sets each player's level to its item's a frame.
				p.set_meta(&"gain", p.volume_db)
				var sb := AudioServer.get_bus_index(p.bus)
				# A key follows its track's own mute, not the desk's solos: a soloed bass still ducks
				# under the kick it is keyed by.
				AudioServer.set_bus_mute(sb, t.mute if send != null and send.key else not audible(index))
				# The track's pan first, as the track bus has it, then the send's own.
				var last := AudioServer.get_bus_effect_count(sb) - 1
				(AudioServer.get_bus_effect(sb, 0) as AudioEffectPanner).pan = 0.0 if pre else (t.pan - 0.5) * 2.0
				if send != null and last > 0:
					(AudioServer.get_bus_effect(sb, last) as AudioEffectPanner).pan = (send.pan - 0.5) * 2.0


## Where a track bus's effect slots end: the place of its width (the AudioEffectStereoEnhance that
## starts its tail, the pan after it), or the end of the bus when it has none. Found by kind, not counted, because a
## render's capture may hang after it for a while.
func _fx_end(b: int) -> int:
	for i in range(AudioServer.get_bus_effect_count(b) - 1, 0, -1):
		if AudioServer.get_bus_effect(b, i) is AudioEffectStereoEnhance:
			return i
	return AudioServer.get_bus_effect_count(b)


## The effect that is a track's width on its bus, or null before its bus is built.
func width_effect(track_index: int) -> AudioEffectStereoEnhance:
	if not _bus.has(track_index):
		return null
	var b: int = _bus[track_index]
	var at := _fx_end(b)
	return AudioServer.get_bus_effect(b, at) as AudioEffectStereoEnhance if at < AudioServer.get_bus_effect_count(b) else null


## The effect that is a track's pan on its bus: the panner just after its width, so the width is
## taken before the pan. Null before its bus is built.
func pan_effect(track_index: int) -> AudioEffectPanner:
	if not _bus.has(track_index):
		return null
	var b: int = _bus[track_index]
	var at := _fx_end(b) + 1
	return AudioServer.get_bus_effect(b, at) as AudioEffectPanner if at < AudioServer.get_bus_effect_count(b) else null


func _apply_fx(track_index: int, fx_index: int) -> void:
	if not _bus.has(track_index) or not _kinds.has(track_index) or not _kinds[track_index].has(fx_index):
		return
	var kind: StringName = _kinds[track_index][fx_index]
	var f := state.fx(track_index, fx_index)
	var slot := 1 + fx_index
	if slot >= AudioServer.get_bus_effect_count(_bus[track_index]):
		return
	var effect := AudioServer.get_bus_effect(_bus[track_index], slot)
	var p = hosted_plugin(track_index, fx_index)
	if p != null:
		# Only what moved: a plugin's own window moving one knob is not two hundred changes.
		for pi in f.params:
			var v := float(f.params[pi])
			if absf(p.get_param(pi) - v) > 0.000001:
				p.set_param(pi, v)
		if p.is_instrument():
			_follow_instrument(track_index)
	elif String(kind).begins_with(HOSTED):
		pass
	else:
		var params := FXCatalogue.params(kind)
		for pi in params.size():
			params[pi].set_on(effect, float(f.params.get(pi, 0.5)))
	AudioServer.set_bus_effect_enabled(_bus[track_index], slot, f.enabled)
	var cue := AudioServer.get_bus_index(cue_bus(track_index))
	if cue >= 0 and slot - 1 < AudioServer.get_bus_effect_count(cue):
		AudioServer.set_bus_effect_enabled(cue, slot - 1, f.enabled)
	for row in _built_sends.get(track_index, []):
		var sb := AudioServer.get_bus_index(send_bus(track_index, row[1]))
		if sb >= 0 and slot < AudioServer.get_bus_effect_count(sb) - 1:
			AudioServer.set_bus_effect_enabled(sb, slot, f.enabled)
	# A meter probe past this slot holds it too, at one place lower (a probe has no slot 0).
	for probe in _probes.get(track_index, []):
		var pb := AudioServer.get_bus_index(probe[0])
		if pb >= 0 and slot - 1 < AudioServer.get_bus_effect_count(pb) - 1:
			AudioServer.set_bus_effect_enabled(pb, slot - 1, f.enabled)


## The rack asks what a knob reads in the effect's own units. Answered at once: there is no
## DAW to ask.
func read_fx_param_text(track_index: int, fx_index: int, param: int) -> void:
	if not _kinds.has(track_index) or not _kinds[track_index].has(fx_index):
		return
	var v := float(state.fx(track_index, fx_index).params.get(param, 0.5))
	var text := ""
	var p = hosted_plugin(track_index, fx_index)
	if p != null:
		if param < 0 or param >= p.param_count():
			return
		text = p.param_text(param, v)
	elif String(_kinds[track_index][fx_index]).begins_with(HOSTED):
		return
	else:
		var params := FXCatalogue.params(_kinds[track_index][fx_index])
		if param < 0 or param >= params.size():
			return
		text = params[param].text(v)
	var address := "/track/%d/fx/%d/fxparam/%d/value/str" % [track_index, fx_index, param]
	var args := [text, v]
	MixWire.apply(state, address, args)
	record_for_replication(address, args)


# --- the song -----------------------------------------------------------------------------

func _roles() -> Array:
	var out: Array = []
	for index in state.track_indices():
		var role: String = state.tracks[index].part
		if role != "" and role not in out:
			out.append(role)
		# And the parts items carry of their own (ItemState.part): a demo cassette pasted here.
		for it in state.tracks[index].items:
			var own: String = (it as MixState.ItemState).part
			if own != "" and own not in out and DemoSong.ROLES.values().has(own):
				out.append(own)
	return out


## The demo part `it` plays on track `index`: its own (ItemState.part, docs/spatial_loop.md part
## two, slice 23) where it has one, before its track's. "" for none.
func part_of(index: int, it: MixState.ItemState) -> String:
	if it != null and it.part != "":
		return it.part
	return state.tracks[index].part


func _waiting_roles() -> Array:
	if parts_windowed():
		return _roles().filter(func(r): return _part_window(r, state.position_seconds).is_empty())
	return _roles().filter(func(r): return not _parts.has(r) or _parts_key != _rendering_key)


## Whether every role the current project uses has a rendered part to play. False while a new
## tempo's parts are still on the workers -- Tour's "soundcheck" holds the clock on this.
func parts_ready() -> bool:
	return _waiting_roles().is_empty()


## Whether the parts play windows rendered through the song's tempo and signature changes rather
## than one loop going round: with either kind of change.
func parts_windowed() -> bool:
	return not state.tempo_points.is_empty() or not state.time_signature_points.is_empty()


## The window of `role` that plays at `seconds`, [stream, its first sample's seconds], or empty
## while it renders. Asks for it, and once the playhead is halfway through its first loop, for the
## next one too, so it is there when it is wanted.
func _part_window(role: String, seconds: float) -> Array:
	var map := state.tempo_map()
	var meter := state.meter()
	var bar := meter.bar_at(map.beat_at(seconds))
	var loop := floori(bar / DemoSong.BARS)
	var points := map.to_array()
	var meter_points := meter.to_array()
	var key := window_key(role, loop)
	_ask_window(role, points, meter_points, loop, key)
	if fposmod(bar, DemoSong.BARS) > DemoSong.BARS * 0.5:
		_ask_window(role, points, meter_points, loop + 1, window_key(role, loop + 1))
	return _windows.get(key, [])


## "<role>|<tempo map><meter>|<loop>": a window of a part, for the song's tempo and signature as
## they are now.
func window_key(role: String, loop: int) -> String:
	return "%s|%s%s|%d" % [role, state.tempo_map().to_array(), state.meter().to_array(), loop]


func _ask_window(role: String, points: Array, meter_points: Array, loop: int, key: String) -> void:
	if _windows.has(key):
		return
	if not _windows_pending.has(key):
		var result := [null]
		var task := WorkerThreadPool.add_task(func():
			var made := DemoSong.render_window(role, points, loop, meter_points)
			result[0] = [DemoSong.encode(made[0]), made[1]], false, "render a window of the demo song")
		_windows_pending[key] = [task, result]
		return
	# Collected here, on the main thread, as MIDI renders are (`midi_stream`): every task is
	# waited for, and none outlives the engine.
	var running: Array = _windows_pending[key]
	if not WorkerThreadPool.is_task_completed(running[0]):
		return
	WorkerThreadPool.wait_for_task_completion(running[0])
	_windows_pending.erase(key)
	var made: Array = running[1][0]
	var wav := DemoSong.stream_of(made[0])
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	_windows[key] = [wav, made[1]]
	_prune_windows(points, meter_points, loop)


## Only the windows of the map and meter playing, near where the playhead is.
func _prune_windows(points: Array, meter_points: Array, loop: int) -> void:
	var prefix := "|%s%s|" % [points, meter_points]
	for key in _windows.keys():
		var at := int(String(key).get_slice("|", 2))
		if not String(key).contains(prefix) or at < loop - 1 or at > loop + 2:
			_windows.erase(key)


var _rendering_key := ""


## `at_once` takes what is in the cache now, as opening a project wants its song to be there; a
## tempo's change leaves even the cache to the workers.
func _render_parts(at_once := false) -> void:
	var tempo := state.tempo
	var sig := parts_signature()
	var key := "%s/%s" % [tempo, sig]
	_rendering_key = key
	var roles := _roles()
	var fresh := {}
	# All of a tempo's parts change over together. Swapped in one at a time, the drums would
	# be at the new tempo while the bass was still at the old one.
	# A bound method and not a lambda: a lambda that uses `self` still ran when the backend had been freed
	# while the part rendered (a test's studio, a closed project), and read a freed `self`
	# ("Bad address index"); a method callable on a freed object is invalid, and render_async skips it.
	DemoSong.render_async(roles, tempo, _part_rendered.bind(key, roles, fresh), sig, at_once)


## One demo-song part came back from the workers (`_render_parts`): once every role of the render keyed
## `key` is in `fresh`, the parts change over together. A render a newer tempo has replaced is dropped.
func _part_rendered(role: String, wav: AudioStreamWAV, key: String, roles: Array, fresh: Dictionary) -> void:
	if _rendering_key != key:
		return
	fresh[role] = wav
	if fresh.size() < roles.size():
		return
	_parts = fresh
	_parts_key = key
	for index in _players:
		for p in _players[index]:
			(p as AudioStreamPlayer).stop()
	# NOT connection_changed: that rebuilds every surface in the room, which show nothing of
	# the parts, and was a dropped frame at every tempo the knob passed through. The players
	# pick the new parts up as they are driven, and the lanes by their key.
	# The knob may have gone on turning while this rendered.
	_on_transport_changed()


## A new tempo or signature is a new render. The old parts go on playing until the new ones land,
## so a tempo knob turned mid-song changes the music a moment later rather than stopping it.
## One render at a time: a knob swept across thirty tempos renders the one it stopped on, not
## all thirty, each finished only to be thrown away.
func _on_transport_changed() -> void:
	if "%s/%s" % [state.tempo, parts_signature()] == _rendering_key:
		return
	if _rendering_key != "" and _parts_key != _rendering_key:
		return
	_render_parts()


## The item under the playhead on this track, or null. Muted items are not there. Where items
## overlap, the newest one plays: a take recorded over the song is what you want to hear there.
func item_at(index: int, seconds: float) -> MixState.ItemState:
	var items: Array = (state.tracks[index] as MixState.TrackState).items
	for n in range(items.size() - 1, -1, -1):
		var it := items[n] as MixState.ItemState
		if not it.muted and seconds >= it.start and seconds < it.start + it.length:
			return it
	return null


# --- scrubbing (docs/spatial_loop.md part two, slice 27) -------------------------------------

## How long one scrub plays the mix for (s), from where it put the playhead, and how slowly the hand
## may move the song (song-seconds a second) and still be heard. A hand turning the platter scrubs
## every frame, so the mix is heard as a frame's sliver at each place it passes, a grain of it at
## a time; held still, it is silent once the last window has played.
const SCRUB_WINDOW := 0.08
const SCRUB_STILL := 0.05
var _scrub_left := 0.0
var _scrub_fresh := false


## The playhead put at `seconds` and, with the transport stopped and the hand moving, the mix heard
## there for SCRUB_WINDOW: every player started at that place (or the lanes' transport), as if
## playing, and stopped again once the window is over. Playing, it is a plain seek.
func scrub(seconds: float, speed: float) -> void:
	seek(seconds)
	if state.playing or absf(speed) < SCRUB_STILL:
		return
	_scrub_left = SCRUB_WINDOW
	_scrub_fresh = true


## Whether a scrub's window is sounding now.
func scrubbing() -> bool:
	return _scrub_left > 0.0 and not state.playing


## Whether a scrub has moved the playhead since the mix was last started there: once, for whoever
## starts it again (the players, or the lanes).
func take_fresh_scrub() -> bool:
	var was := _scrub_fresh
	_scrub_fresh = false
	return was


func _spend_scrub(delta: float) -> void:
	if state.playing:
		_scrub_left = 0.0
		_scrub_fresh = false
	elif _scrub_left > 0.0:
		_scrub_left = maxf(0.0, _scrub_left - delta)


## Keeps every track's players where the song clock says they should be: playing inside an
## item, silent outside one, and put back when they have drifted. A demo part is locked to the
## song's bar grid rather than to the item's start, so splitting or moving an item never shifts
## the music inside it off the beat. A recorded take is locked to its item instead: it is that
## item's sound, from where in the file the item begins.
func _sync_players() -> void:
	var pos := state.position_seconds
	var since := AudioServer.get_time_since_last_mix()
	# A scrub's window sounds the song where the hand has it, each move started afresh there.
	var scrub := scrubbing()
	var fresh := take_fresh_scrub() and scrub
	for index in _players:
		# Nothing but the click while counting in to a recording, as in Reaper.
		var it := item_at(index, pos) if (state.playing or scrub) and not state.song_held() else null
		var stream: AudioStreamWAV = null
		var expected := 0.0
		var wraps := false
		var loop_length := 0.0
		if it != null and not it.source.is_empty():
			if it.is_looped():
				stream = looped_stream(it.source, it.loop_start, it.loop_end)
				loop_length = it.loop_end - it.loop_start
			else:
				stream = take_stream(it.source, it.reversed)
			expected = it.file_time(pos)
			if stream != null and not it.is_looped() and expected >= stream.get_length():
				stream = null
		elif it != null and not it.notes.is_empty():
			# Silent for the moment it takes to render, then on the item's own clock: its notes are
			# seconds from its left edge.
			stream = midi_stream(it)
			expected = pos - it.start
			if stream != null and expected >= stream.get_length():
				stream = null
		elif it != null and parts_windowed() and part_of(index, it) != "":
			# Through the tempo's changes: the window holding the playhead, played from its start.
			var window := _part_window(part_of(index, it), pos)
			if not window.is_empty():
				stream = window[0]
				expected = pos - float(window[1])
				if expected < 0.0 or expected >= stream.get_length():
					stream = null
		elif it != null:
			stream = _parts.get(part_of(index, it))
			if stream != null:
				expected = fposmod(pos, stream.get_length())
				wraps = true
		var level := item_level(it, pos) if it != null else 0.0
		for p in _players[index]:
			var player := p as AudioStreamPlayer
			# The item's level, and a send's own on top (the send's and the fader's, `_apply_tracks`).
			player.volume_db = level + float(player.get_meta(&"gain", 0.0))
			if stream == null:
				if player.playing:
					player.stop()
				continue
			if player.stream != stream or not player.playing or fresh:
				player.stream = stream
				_start(player, expected)
				continue
			if scrub:
				# A window plays on from where it began: the playhead stands still under it.
				continue
			var off := _drift(player, player.get_playback_position() + since - expected)
			if wraps:
				var length := stream.get_length()
				off = wrapf(off, -length * 0.5, length * 0.5)
			elif loop_length > 0.0:
				off = wrapf(off, -loop_length * 0.5, loop_length * 0.5)
			if absf(off) > DRIFT_SECONDS:
				reseeks += 1
				_start(player, expected)


## An item's own level at `seconds`, in dB (MixState.ItemState.level_db). Applied a frame at a
## time, which is smooth for a fade of more than a few frames; a shorter one wants the engine
## mixing its own players (see docs/loop_backlog.md, step 7).
static func item_level(it: MixState.ItemState, seconds: float) -> float:
	return it.level_db(seconds)


## The click, while the transport runs with the metronome on: into the master, so it is in what
## the host hears and what guests are sent (they play to it, and time against it), and on the
## bar grid, a click on every beat.
func _sync_click() -> void:
	if _click == null:
		_click = AudioStreamPlayer.new()
		_click.name = "Click"
		add_child(_click)
	if not (state.playing and state.metronome) or _master_bus < 0:
		if _click.playing:
			_click.stop()
		# Made while stopped, so pressing play does not wait for it.
		if state.metronome and _click_windowed() and _master_bus >= 0:
			_click_window_for(state.position_seconds)
		return
	_click.bus = MASTER_BUS
	if _click_windowed():
		_sync_click_window()
		return
	var wanted := "%s/%d" % [state.tempo, state.beats_per_bar]
	if wanted != _click_for:
		_click.stream = DawKitMetronome.bar(state.tempo, state.beats_per_bar, int(AudioServer.get_mix_rate()))
		_click_for = wanted
		_click.stop()
	var length := _click.stream.get_length()
	var expected := fposmod(state.position_seconds, length)
	if not _click.playing:
		_start(_click, expected)
		return
	var off := wrapf(_drift(_click, _click.get_playback_position() + AudioServer.get_time_since_last_mix() - expected),
			-length * 0.5, length * 0.5)
	if absf(off) > DRIFT_SECONDS:
		reseeks += 1
		_start(_click, expected)


## Whether the click is a window of the song's own clicks rather than one bar looping: with tempo
## or signature changes, or a signature not counted in quarters.
func _click_windowed() -> bool:
	return not state.tempo_points.is_empty() or not state.time_signature_points.is_empty() or state.beat_unit != 4


## With tempo changes a bar does not repeat, so the click is a window of the song's own clicks
## (DawKitMetronome.span) from the bar the playhead is in, made again when the playhead nears its
## end or leaves it, or the map changes.
func _sync_click_window() -> void:
	var at := state.position_seconds
	var made := _click_window_for(at)
	var into := at - _click_from
	if made > 0.0:
		# The song went on while the window was made: started where the playhead was before it,
		# the click would be that much behind, and stay there (measured: 4-17 ms late).
		_start(_click, into + made)
		return
	if not _click.playing:
		_start(_click, into)
		return
	if absf(_drift(_click, _click.get_playback_position() + AudioServer.get_time_since_last_mix() - into)) > DRIFT_SECONDS:
		reseeks += 1
		_start(_click, into)


## A window of clicks holding `at`, made unless the one there already does: how long making it
## took, in seconds, or 0 when it was not made.
## One bar of click, looping, for the lanes (LaneEngine.click_clips), made once per tempo and
## signature.
var _lane_click := {}


## The one-bar click for `key` at `rate`; a new tempo or signature (a new key) replaces the cached one.
func lane_click_bar(key: String, rate: int) -> AudioStreamWAV:
	if not _lane_click.has(key):
		_lane_click.clear()
		_lane_click[key] = DawKitMetronome.bar(state.tempo, state.beats_per_bar, rate)
	return _lane_click[key]


func _ensure_click() -> void:
	if _click == null:
		_click = AudioStreamPlayer.new()
		_click.name = "Click"
		add_child(_click)


func _click_window_for(at: float) -> float:
	_ensure_click()
	var key := "%s/%s/%d" % [state.tempo_points, state.time_signature_points, state.beats_per_bar] \
			+ "/%d/%s" % [state.beat_unit, state.tempo]
	var into := at - _click_from
	if key == _click_for and into >= 0.0 and into <= CLICK_WINDOW - CLICK_WINDOW_LEAD:
		return 0.0
	var map := state.tempo_map()
	var meter := state.meter()
	var began := Time.get_ticks_usec()
	_click_from = map.seconds_at(meter.beat_of_bar(floorf(meter.bar_at(map.beat_at(at)) + 0.000001)))
	_click.stream = DawKitMetronome.span(map, meter, _click_from, CLICK_WINDOW,
			int(AudioServer.get_mix_rate()))
	_click_for = key
	return maxf(float(Time.get_ticks_usec() - began) / 1000000.0, 0.000001)


func monitor_bus(track_index: int) -> StringName:
	return AudioServer.get_bus_name(_bus[track_index]) if _bus.has(track_index) else &""


## Every bus a track's own sound plays into, [bus, gain dB] each: its own bus, then each send's and
## cue's, at the level its player there plays at (the send's level, post-fader or not). So a
## monitored input goes where the track's items go -- into its reverb send, its cue -- and not
## only to the track.
func monitor_outlets(track_index: int) -> Array:
	if not _bus.has(track_index):
		return []
	var out: Array = [[monitor_bus(track_index), 0.0]]
	for p in _players.get(track_index, []):
		if p.has_meta(&"send") or p.has_meta(&"cue"):
			out.append([StringName((p as AudioStreamPlayer).bus), float(p.get_meta(&"gain", (p as AudioStreamPlayer).volume_db))])
	return out


## Seconds of sound the card has mixed since the clock started, to the sample, or NAN where
## nothing is mixed (a headless run).
func audio_time() -> float:
	if AudioServer.get_driver_name() == "Dummy":
		return NAN
	if _clock == null:
		var silence := AudioStreamWAV.new()
		silence.format = AudioStreamWAV.FORMAT_8_BITS
		silence.mix_rate = int(AudioServer.get_mix_rate())
		var data := PackedByteArray()
		data.resize(int(CLOCK_SECONDS * silence.mix_rate))
		silence.data = data
		silence.loop_mode = AudioStreamWAV.LOOP_FORWARD
		silence.loop_end = data.size()
		_clock = AudioStreamPlayer.new()
		_clock.name = "Clock"
		_clock.stream = silence
		add_child(_clock)
		_clock.play()
		_clock_turns = 0
		_clock_raw = 0.0
	if not _clock.playing:
		return NAN
	var raw := _clock.get_playback_position()
	if raw < _clock_raw - CLOCK_SECONDS * 0.5:
		_clock_turns += 1
	_clock_raw = raw
	return _clock_turns * CLOCK_SECONDS + raw + AudioServer.get_time_since_last_mix()


## Where a player told to start now should start: a player sounds from the next mix, by which
## time the song has moved on by what is left until it.
static func start_at(expected: float) -> float:
	return expected + AudioServer.get_time_to_next_mix()


func _start(player: AudioStreamPlayer, expected: float) -> void:
	var from := start_at(expected)
	player.play(from)
	player.set_meta(&"bias", NAN)
	player.set_meta(&"from", from)


## How far a player has moved off the clock since it started. What its position reads against
## the clock right after a start is not zero -- the playback position a player reports is a mix
## step out either way, by where in the step the start fell -- but it is the same from then on, as
## the one mixer moves both; so that first reading is the player's own, and only a change from it
## is drift.
func _drift(player: AudioStreamPlayer, off: float) -> float:
	var bias: float = player.get_meta(&"bias", NAN)
	if is_nan(bias):
		# Not until it has been mixed: before that it reads where it was told to start.
		if is_equal_approx(player.get_playback_position(), float(player.get_meta(&"from", -1.0))):
			return 0.0
		player.set_meta(&"bias", off)
		return 0.0
	return off - bias


## What a MIDI item sounds like depends on nothing but its notes, its controller lanes and its length.
static func midi_key(it: MixState.ItemState) -> String:
	return "%d/%d/%s" % [hash(it.notes), hash(it.controls), it.length]


## A MIDI item's sound, or null while it is still being rendered (`wait` waits for it). The render
## is the item's notes through the instrument, each on its own sample, as a 16-bit stereo stream.
func midi_stream(it: MixState.ItemState, wait := false) -> AudioStreamWAV:
	var key := midi_key(it)
	if _midi_streams.has(key):
		return _midi_streams[key]
	if not _midi_tasks.has(key):
		var result := [null]
		var notes := PackedFloat64Array(Array(it.notes))
		var controls := it.controls.duplicate()
		var seconds := it.length
		var rate := int(AudioServer.get_mix_rate())
		var task := WorkerThreadPool.add_task(func(): result[0] = render_midi(notes, seconds, rate, controls),
				false, "render a MIDI item")
		_midi_tasks[key] = [task, result]
	var running: Array = _midi_tasks[key]
	if not wait and not WorkerThreadPool.is_task_completed(running[0]):
		return null
	WorkerThreadPool.wait_for_task_completion(running[0])
	_midi_tasks.erase(key)
	_midi_streams[key] = running[1][0]
	if _midi_streams.size() > KEPT_RENDERS:
		prune_renders()
	return _midi_streams[key]


## Renders of what is no longer on the timeline let go: every edit to a MIDI item is a new one.
func prune_renders() -> void:
	var wanted := {}
	for index in state.track_indices():
		for it in state.track(index).items:
			if not it.notes.is_empty():
				wanted[midi_key(it)] = true
	for key in _midi_streams.keys():
		if not wanted.has(key):
			_midi_streams.erase(key)


## Notes through the instrument, as a stream. Safe off the main thread. Split by channel: the
## drums' (9) and the pitched items' (10) are rung by ItemVoices as drums and bells, the rest
## played by the tine as ever, and the two summed. An item with neither is the tine's alone, to
## the sample.
static func render_midi(notes: PackedFloat64Array, seconds: float, rate: int,
		controls := PackedFloat64Array()) -> AudioStreamWAV:
	return wav_of(render_midi_frames(notes, seconds, rate, controls), rate)


## `render_midi`'s sound as stereo frames, before it is a stream: `seconds` and the tine's tail
## (DawKitTine.TAIL_SECONDS). Safe off the main thread. A cassette held to the ear folds the tail
## round into a loop of the clip (EarCue).
static func render_midi_frames(notes: PackedFloat64Array, seconds: float, rate: int,
		controls := PackedFloat64Array()) -> PackedVector2Array:
	var parts := ItemVoices.split(notes)
	var tine: PackedFloat64Array = parts[0]
	var hits: PackedFloat64Array = parts[1]
	var frames: PackedVector2Array
	if hits.is_empty():
		frames = DawKitTine.render_notes(notes, seconds, float(rate), controls)
	elif tine.is_empty():
		frames = ItemVoices.silence(seconds, rate)
	else:
		frames = DawKitTine.render_notes(tine, seconds, float(rate), controls)
	ItemVoices.add_to(frames, hits, seconds, rate)
	return frames


## Stereo frames as a 16-bit stereo stream at `rate`, not looping.
static func wav_of(frames: PackedVector2Array, rate: int) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(frames.size() * 4)
	for i in frames.size():
		data.encode_s16(i * 4, int(clampf(frames[i].x, -1.0, 1.0) * 32767.0))
		data.encode_s16(i * 4 + 2, int(clampf(frames[i].y, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = true
	wav.mix_rate = rate
	wav.data = data
	return wav


## A recorded take's sound, read from the host's takes folder once and kept.
func take_stream(source: String, reversed := false) -> AudioStreamWAV:
	if reversed:
		var key := "~" + source
		if not _take_streams.has(key):
			_take_streams[key] = reversed_stream(take_stream(source))
		return _take_streams[key]
	if not _take_streams.has(source):
		var path := media_path(source)
		_take_streams[source] = AudioStreamWAV.load_from_file(path) if FileAccess.file_exists(path) else null
	return _take_streams[source]


## The file's own length, to the sample, when the engine has it.
func source_seconds(item: MixState.ItemState) -> float:
	var wav := take_stream(item.source)
	return wav.get_length() if wav != null else super.source_seconds(item)


## `wav` played backwards: its frames in the other order. Godot loads a file as 8- or 16-bit
## PCM; a compressed stream (IMA ADPCM, QOA) cannot be turned round frame by frame, and is null.
## Stereo 16-bit -- what a take is -- is one 32-bit word a frame, and reversed as such at once.
static func reversed_stream(wav: AudioStreamWAV) -> AudioStreamWAV:
	if wav == null or wav.format not in [AudioStreamWAV.FORMAT_8_BITS, AudioStreamWAV.FORMAT_16_BITS]:
		return null
	var width := (1 if wav.format == AudioStreamWAV.FORMAT_8_BITS else 2) * (2 if wav.stereo else 1)
	var data := wav.data
	var out: PackedByteArray
	if width == 4:
		var words := data.slice(0, data.size() - data.size() % 4).to_int32_array()
		words.reverse()
		out = words.to_byte_array()
	elif width == 1:
		out = data.duplicate()
		out.reverse()
	else:
		var frames := data.size() / width
		out = PackedByteArray()
		out.resize(frames * width)
		for f in frames:
			for b in width:
				out[f * width + b] = data[(frames - 1 - f) * width + b]
	var back := wav.duplicate() as AudioStreamWAV
	back.data = out
	back.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return back


## The same sound set to loop between two points in the file, made once per loop asked for:
## the player then goes round on its own, and the clock only has to check it now and then.
func looped_stream(source: String, from: float, to: float) -> AudioStreamWAV:
	var key := "%s@%s-%s" % [source, from, to]
	if not _take_streams.has(key):
		var base := take_stream(source)
		var looped: AudioStreamWAV = null
		if base != null:
			looped = base.duplicate() as AudioStreamWAV
			looped.loop_mode = AudioStreamWAV.LOOP_FORWARD
			looped.loop_begin = int(from * base.mix_rate)
			looped.loop_end = mini(int(to * base.mix_rate), int(base.get_length() * base.mix_rate))
		_take_streams[key] = looped
	return _take_streams[key]


## The song clock. The playhead is moved by the sound card, not by the frame: a silent player
## runs all the time, and while the song plays the playhead is where it was when play (or a
## seek) began plus how far that player has been mixed since, to the sample. Every other player
## is started against this clock and kept to it, so the playhead, the click and every part are
## the same time. Without a sound card to mix (the Dummy driver of a headless run) the frame
## moves it, as it did.
func _drive_meters(delta: float) -> void:
	_drive_plugins()
	_drive_monitors()
	if lanes != null:
		lanes.drive(delta)
		state.position_string = state.bar_beat(state.position_seconds)
		_drive_levels()
		_drive_spectra()
		_spend_scrub(delta)
		return
	if state.playing:
		var now := audio_time()
		if is_nan(now):
			state.position_seconds += delta
		else:
			if state.position_seconds != _clock_said:
				# Play pressed, or the playhead moved by someone: the clock starts from here.
				_clock_origin = state.position_seconds - now
			state.position_seconds = _clock_origin + now
		if state.looping and state.has_loop_range() and state.position_seconds >= state.loop_end:
			state.position_seconds = state.loop_start + fmod(state.position_seconds - state.loop_end,
					state.loop_end - state.loop_start)
			if not is_nan(now):
				_clock_origin = state.position_seconds - now
		_clock_said = state.position_seconds
	else:
		_clock_said = -1.0
	state.position_string = state.bar_beat(state.position_seconds)
	_sync_players()
	_sync_click()
	_drive_levels()
	_drive_spectra()
	_spend_scrub(delta)


## The plugins' own work on the main thread, and any knob a plugin's window moved, to the
## session: as a value, not an edit, as Reaper reports one.
func _drive_plugins() -> void:
	HostedPlugins.pump()
	drive_plugin_loads()
	for title in HostedPlugins.take_desktop_windows():
		Session.notice.emit("A plugin opened \"%s\" on your desktop: it is waiting for you there." % title)
	for t in _kinds:
		for fx_index in _kinds[t]:
			var p = hosted_plugin(t, fx_index)
			if p == null:
				continue
			var f := state.fx(t, fx_index)
			for pi in p.take_changed():
				if not f.param_list.is_empty() and not f.param_list.has(pi):
					continue
				var v: float = p.get_param(pi)
				var at := "/track/%d/fx/%d/fxparam/%d/value" % [t, fx_index, pi]
				record_for_replication(at, [v])
				MixWire.apply(state, at, [v])
				f.param_text.erase(pi)


## Plugins loading on dawkit's thread (HostedPlugins.host), said as they start and once they are
## done: a slot that was waiting for its plugin gets its parameters and its effect on the bus, and
## the slots of one that would not load are taken out. Once a frame; the checks call it directly.
func drive_plugin_loads() -> void:
	for key in hosted.loading_keys():
		if not _announced.has(key):
			_announced[key] = true
			Session.notice.emit("Loading %s…" % hosted.info(key).get("name", "a plugin"))
	for done in hosted.poll():
		_announced.erase(done["key"])
		_plugin_loaded(done)


## Keys of plugins whose loading has been said.
var _announced := {}
## Keys of plugins that would not load: a slot naming one (an undo bringing it back) is left out.
var _failed_keys := {}


func _plugin_loaded(done: Dictionary) -> void:
	var key: String = done["key"]
	var holding := []
	for t in state.track_indices():
		for i in state.track(t).plugins():
			if state.fx(t, i).host_key == key:
				holding.append([t, i])
	if not done["ok"]:
		_failed_keys[key] = true
		push_warning("%s would not load: %s" % [done["name"], done["error"]])
		var state_given: PackedByteArray = done["state"]
		var tracks := {}
		for at in holding:
			tracks[at[0]] = true
			if not state_given.is_empty():
				_keep_unhosted(state.fx(at[0], at[1]), done)
		if state_given.is_empty():
			Session.notice.emit("%s would not load: %s" % [done["name"], done["error"]])
			for t in tracks:
				# Not an edit of anyone's, so not one to undo: the slot never held a plugin.
				_set_fx_chain(t, _fx_chain_of(t))
		else:
			Session.notice.emit("%s would not load (%s): kept as it was, to be saved as it came." % [
					done["name"], done["error"]])
			for t in tracks:
				_restack(t)
		return
	Session.notice.emit("%s is ready." % done["name"])
	var tracks := {}
	for at in holding:
		var f := state.fx(at[0], at[1])
		_write_fx(at[0], at[1], _filled(_fx_row(f)))
		tracks[at[0]] = true
	for t in tracks:
		_restack(t)


## A slot whose plugin came with a state of its own (a project's, a copy's) and would not load is
## kept, named, holding that state, as ProjectBridge keeps a plugin this machine lacks: saving the
## project then loses nothing.
func _keep_unhosted(f: MixState.FXState, done: Dictionary) -> void:
	var e := DawKitEffect.new()
	e.name = f.name
	e.enabled = f.enabled
	e.plugin_format = str(done["info"].get("format", f.type.trim_suffix("i")))
	e.plugin_id = str(done["info"].get("id", ""))
	e.instrument = bool(done["info"].get("instrument", false))
	e.state = done["state"]
	f.host_key = ""
	f.set_meta(&"unhosted", e.to_dict())


## A slot naming a plugin that has since loaded, given the plugin's parameters as they are now,
## as it is set (on or bypassed, its mix) kept: a slot laid down while its plugin loaded -- added,
## or brought back by an undo or a redo remembered then -- has none.
func _filled(row: Dictionary) -> Dictionary:
	var key: String = row.get("key", "")
	if key == "" or not hosted.has(key) or hosted.is_loading(key) or not row.get("param_list", []).is_empty():
		return row
	var fresh := hosted.row(key)
	for kept in ["enabled", "wet", "preset"]:
		fresh[kept] = row[kept]
	return fresh


## Each track's VU keys for replication, by track index (`_drive_levels`).
var _vu_keys := {}


## The meters, and the playhead, to the room.
func _drive_levels() -> void:
	_drive_signal(get_process_delta_time())
	_drive_loudness(get_process_delta_time())
	# Each track's two keys made once, and put straight among the volatile ones (they are /vu keys): a
	# format and a classify for each, twice a track a frame, was half a millisecond at ninety tracks.
	for index in _bus:
		var t: MixState.TrackState = state.tracks[index]
		t.vu_l = meter(AudioServer.get_bus_peak_volume_left_db(_bus[index], 0))
		t.vu_r = meter(AudioServer.get_bus_peak_volume_right_db(_bus[index], 0))
		if is_authority:
			var keys: PackedStringArray = _vu_keys.get(index, PackedStringArray())
			if keys.is_empty():
				keys = PackedStringArray(["/track/%d/vu/L" % index, "/track/%d/vu/R" % index])
				_vu_keys[index] = keys
			_repl_volatile[keys[0]] = [t.vu_l]
			_repl_volatile[keys[1]] = [t.vu_r]
	if _master_bus >= 0:
		var m := state.master
		m.vu_l = meter(AudioServer.get_bus_peak_volume_left_db(_master_bus, 0))
		m.vu_r = meter(AudioServer.get_bus_peak_volume_right_db(_master_bus, 0))
		record_for_replication("/master/vu/L", [m.vu_l])
		record_for_replication("/master/vu/R", [m.vu_r])
	record_for_replication("/beat/str", [state.position_string])
	record_for_replication("/time", [state.position_seconds])
	state.transport_changed.emit()


# --- stage meters (the signal glasses, docs/spatial_loop.md part three) --------------------

## Where a probe plays: the track's sound up to one stage of its chain, into the muted keys bus.
const METER_PREFIX := "R3D Meter "
## How often the probes are read, and how often what they read goes to guests.
const METER_HZ := 30.0
const METER_SEND_HZ := 10.0
## The most frames a probe's RMS is read from at once, every RMS_STEP-th of them, and how quickly
## it follows (its power, per read): about 300 ms to settle at METER_HZ.
const RMS_FRAMES := 1024
## Every 8th frame: 128 samples a read at 30 reads a second, smoothed, is plenty for a level, and the
## GDScript loop over them was 30 us a probe at every 2nd (0.9 ms a frame at 90 tracks).
const RMS_STEP := 8
const RMS_FOLLOW := 0.12
## Under this a bus peak is no signal (the AudioServer says -200 dB for none).
const SILENT_DB := -150.0

## Track index -> its probes in stage order (the input, then after each plugin):
## [bus name, AudioEffectCapture, smoothed power].
var _probes := {}
## The players that play them, kept apart from `_players`' lists, which a rebuild replaces.
var _probe_players: Array[AudioStreamPlayer] = []
## What the probes were built for (`_probe_shape_now`), and the clocks of reading and sending.
var _probe_shape := ""
var _meter_clock := 0.0
var _meter_send_clock := 0.0


static func meter_bus(index: int, stage: int) -> String:
	return "%s%d@%d" % [METER_PREFIX, index, stage]


## The probes, by track: for the suite.
func probes() -> Dictionary:
	return _probes


## Every track bus and the effect objects on it, so a chain changed, a track added or the buses
## made again builds the probes again.
func _probe_shape_now() -> String:
	var parts := PackedStringArray()
	for index in _bus:
		var b: int = _bus[index]
		var ids := PackedStringArray()
		for slot in range(1, _fx_end(b)):
			ids.append(str(AudioServer.get_bus_effect(b, slot).get_instance_id()))
		parts.append("%d:%s:%s" % [index, AudioServer.get_bus_name(b), ".".join(ids)])
	return ",".join(parts)


## A probe a stage of each track: a bus holding the track bus's own effect objects up to that
## stage (none for the input; a knob on the rack turns the probe's too), an AudioEffectCapture at its
## end for the RMS, and one more playback of the track's part on it, as a cue is, sent into the
## muted keys bus so nobody hears it. Each probe runs its effects once more: they stand only while
## stage meters are wanted (`signal_meters_wanted`).
func _build_probes() -> void:
	_drop_probes()
	for index in _bus:
		var b: int = _bus[index]
		var list: Array = []
		for stage in _fx_end(b):
			var pb := AudioServer.bus_count
			AudioServer.add_bus(pb)
			AudioServer.set_bus_name(pb, meter_bus(index, stage))
			AudioServer.set_bus_send(pb, KEYS_BUS)
			for slot in range(1, stage + 1):
				AudioServer.add_bus_effect(pb, AudioServer.get_bus_effect(b, slot))
				AudioServer.set_bus_effect_enabled(pb, slot - 1, AudioServer.is_bus_effect_enabled(b, slot))
			var cap := AudioEffectCapture.new()
			cap.buffer_length = 0.1
			AudioServer.add_bus_effect(pb, cap)
			var p := AudioStreamPlayer.new()
			p.bus = meter_bus(index, stage)
			p.set_meta(&"meter", stage)
			add_child(p)
			_players[index].append(p)
			_probe_players.append(p)
			list.append([meter_bus(index, stage), cap, 0.0])
		_probes[index] = list
	_probe_shape = _probe_shape_now()


func _drop_probes() -> void:
	for p in _probe_players:
		if is_instance_valid(p):
			for index in _players:
				(_players[index] as Array).erase(p)
			p.stop()
			p.queue_free()
	_probe_players.clear()
	for i in range(AudioServer.bus_count - 1, 0, -1):
		if AudioServer.get_bus_name(i).begins_with(METER_PREFIX):
			AudioServer.remove_bus(i)
	_probes.clear()
	_probe_shape = ""


## The probes read into each track's meters (MixState.TrackState.meter_peak and the rest) at
## METER_HZ, and sent to guests at METER_SEND_HZ. A probe's peak is the AudioServer's own peak of
## its bus; its RMS is read from its capture, smoothed. A send's peak is its send bus's. A
## compressor's gain reduction is worked out from the probes either side of it: RMS out, less RMS
## in, less its makeup. Host only; with nobody wanting them, the probes go and the meters empty.
func _drive_signal(delta: float) -> void:
	if not is_authority:
		return
	if not signal_meters_wanted():
		if not _probes.is_empty():
			_drop_probes()
			for index in state.tracks:
				var t: MixState.TrackState = state.tracks[index]
				t.meter_peak = PackedFloat32Array()
				t.meter_rms = PackedFloat32Array()
				t.meter_gr = PackedFloat32Array()
				t.meter_sends = PackedFloat32Array()
				record_for_replication("/track/%d/vu/signal" % index, MixWire.pack_meters(t))
		return
	_meter_clock += delta
	if _meter_clock < 1.0 / METER_HZ and not _probes.is_empty():
		return
	_meter_send_clock += _meter_clock
	_meter_clock = 0.0
	if _probe_shape_now() != _probe_shape:
		_build_probes()
	var sending := _meter_send_clock >= 1.0 / METER_SEND_HZ
	if sending:
		_meter_send_clock = 0.0
	for index in _probes:
		var t: MixState.TrackState = state.tracks.get(index)
		if t == null:
			continue
		var list: Array = _probes[index]
		var n := list.size()
		if t.meter_peak.size() != n:
			t.meter_peak.resize(n)
			t.meter_rms.resize(n)
		for k in n:
			var probe: Array = list[k]
			var pb := AudioServer.get_bus_index(probe[0])
			var peak := maxf(AudioServer.get_bus_peak_volume_left_db(pb, 0), AudioServer.get_bus_peak_volume_right_db(pb, 0)) \
					if pb >= 0 else -INF
			t.meter_peak[k] = peak if peak > SILENT_DB else -INF
			var power := _probe_power(probe[1])
			# A read between the mixer's blocks finds nothing new: the last reading stands.
			if power >= 0.0:
				probe[2] = lerpf(float(probe[2]), power, RMS_FOLLOW) if float(probe[2]) > 0.0 else power
			t.meter_rms[k] = 10.0 * log(float(probe[2])) / log(10.0) if float(probe[2]) > 1e-15 else -INF
		_derive_gr(index, t)
		_read_sends(index, t)
		if sending:
			record_for_replication("/track/%d/vu/signal" % index, MixWire.pack_meters(t))


## The mean power of what a probe's capture holds, every RMS_STEP-th frame of at most RMS_FRAMES,
## and the capture emptied for the next read; -1 when it holds nothing new.
func _probe_power(cap: AudioEffectCapture) -> float:
	var frames := mini(cap.get_frames_available(), RMS_FRAMES)
	if frames <= 0:
		return -1.0
	var buf := cap.get_buffer(frames)
	cap.clear_buffer()
	var sum := 0.0
	var count := 0
	for i in range(0, frames, RMS_STEP):
		var f := buf[i]
		sum += f.x * f.x + f.y * f.y
		count += 2
	return sum / float(count) if count > 0 else 0.0


## Each plugin's gain reduction where it is a compressor: from the probes either side of it.
func _derive_gr(index: int, t: MixState.TrackState) -> void:
	var b: int = _bus[index]
	var plugins := _fx_end(b) - 1
	if t.meter_gr.size() != plugins:
		t.meter_gr.resize(plugins)
	for n in plugins:
		var comp := AudioServer.get_bus_effect(b, n + 1) as AudioEffectCompressor
		if comp == null or not AudioServer.is_bus_effect_enabled(b, n + 1) or n + 1 >= t.meter_rms.size():
			t.meter_gr[n] = NAN
			continue
		var into := t.meter_rms[n]
		var out := t.meter_rms[n + 1]
		t.meter_gr[n] = minf(0.0, out - into - comp.gain) if is_finite(into) and is_finite(out) else 0.0


## Each send's peak, off its send bus, in send-slot order.
func _read_sends(index: int, t: MixState.TrackState) -> void:
	var rows: Array = _built_sends.get(index, [])
	if rows.size() != t.sends.size():
		t.meter_sends = PackedFloat32Array()
		return
	if t.meter_sends.size() != rows.size():
		t.meter_sends.resize(rows.size())
	for n in rows.size():
		var sb := AudioServer.get_bus_index(send_bus(index, rows[n][1]))
		var peak := maxf(AudioServer.get_bus_peak_volume_left_db(sb, 0), AudioServer.get_bus_peak_volume_right_db(sb, 0)) \
				if sb >= 0 else -INF
		t.meter_sends[n] = peak if peak > SILENT_DB else -INF


# --- the master's loudness (the LEVELS wall, docs/spatial_loop.md part three, F) ------------------

## How much of the master the loudness tap holds between reads (s).
const LOUDNESS_BUFFER := 0.5

## The meter (BS.1770, LoudnessMeter) on the master's own tap, fed on a worker thread while anyone
## wants it (`loudness_wanted`): the frames read here each frame and handed over a block at a time,
## the readings copied back into MixState's master when the block is done, and sent at
## METER_SEND_HZ. Started again by RESET (`reset_loudness`) and by the transport starting to play,
## so the integrated figure is the song's from where it was played.
var loudness := LoudnessMeter.new()
var _loud_capture: AudioEffectCapture
var _loud_task := -1
var _loud_pending := PackedVector2Array()
var _loud_reset := false
var _loud_send_clock := 0.0
var _loud_was_playing := false


func measures_loudness() -> bool:
	return true


func reset_loudness() -> void:
	_loud_reset = true


func _drive_loudness(delta: float) -> void:
	if not is_authority or _loud_capture == null:
		return
	if not loudness_wanted():
		if state.master.loudness_measured:
			_finish_loudness(false)
			state.master.loudness_measured = false
			record_for_replication("/master/vu/loudness", [0])
			_loud_capture.clear_buffer()
		return
	if state.playing and not _loud_was_playing:
		_loud_reset = true
	_loud_was_playing = state.playing
	var n := _loud_capture.get_frames_available()
	if n > 0:
		_loud_pending.append_array(_loud_capture.get_buffer(n))
	if _loud_task >= 0 and not WorkerThreadPool.is_task_completed(_loud_task):
		return
	_finish_loudness()
	if _loud_reset:
		_loud_reset = false
		loudness.set_rate(AudioServer.get_mix_rate())
	if not _loud_pending.is_empty():
		var block := _loud_pending
		_loud_pending = PackedVector2Array()
		_loud_task = WorkerThreadPool.add_task(loudness.feed.bind(block), false, "dawlings loudness")
	_loud_send_clock += delta
	if _loud_send_clock >= 1.0 / METER_SEND_HZ:
		_loud_send_clock = 0.0
		record_for_replication("/master/vu/loudness", MixWire.pack_loudness(state.master))


## The block being measured finished, and its readings into the master's state.
func _finish_loudness(publish := true) -> void:
	if _loud_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_loud_task)
		_loud_task = -1
	var m := state.master if state != null else null
	if m == null or not publish:
		return
	m.loudness_measured = true
	m.lufs_m = loudness.momentary
	m.lufs_s = loudness.short_term
	m.lufs_i = loudness.integrated
	m.true_peak_db = loudness.true_peak_db
	m.true_peak_recent_db = loudness.true_peak_recent_db
	m.correlation = loudness.correlation
	m.loudness_seconds = loudness.seconds


# --- spectra (the EQ wall, docs/spatial_loop.md part two, slice 36) -------------------------

func _new_analyzer() -> AudioEffectSpectrumAnalyzer:
	var a := AudioEffectSpectrumAnalyzer.new()
	a.fft_size = SPECTRUM_FFT
	a.buffer_length = SPECTRUM_BUFFER
	return a


## Where on a track's bus the analyzer at its end is: found by kind from the end, because a
## render's capture may hang after it for a while. -1 before the bus is built.
func spectrum_slot(track_index: int) -> int:
	if not _bus.has(track_index):
		return -1
	var b: int = _bus[track_index]
	for i in range(AudioServer.get_bus_effect_count(b) - 1, 0, -1):
		if AudioServer.get_bus_effect(b, i) is AudioEffectSpectrumAnalyzer:
			return i
	return -1


## The analyzer itself, or null before the bus is built.
func spectrum_effect(track_index: int) -> AudioEffectSpectrumAnalyzer:
	var slot := spectrum_slot(track_index)
	return AudioServer.get_bus_effect(_bus[track_index], slot) as AudioEffectSpectrumAnalyzer if slot >= 0 else null


## A track's spectrum as heard: Spectra.BANDS levels in dB of full scale, each band's power
## averaged over Spectra.WINDOW, then the track's fader (and its VCA) added, since Godot runs a
## bus's effects before its volume; Spectra.FLOOR_DB throughout while it cannot be heard (muted,
## or another soloed). Asking keeps it read for SPECTRUM_KEEP_MSEC; the first ask reads at once.
func track_spectrum(track_index: int) -> PackedFloat32Array:
	_spectra_until = Time.get_ticks_msec() + SPECTRUM_KEEP_MSEC
	var out := Spectra.silent()
	if not _bus.has(track_index) or not state.tracks.has(track_index):
		return out
	var reads: Array = _spectra.get(track_index, [])
	if reads.is_empty():
		var now := _read_spectrum(track_index)
		if now.is_empty():
			return out
		reads = [now]
		_spectra[track_index] = reads
	var t: MixState.TrackState = state.tracks[track_index]
	if not _audible_among(track_index, _soloed()) or t.volume <= 0.0:
		return out
	var gain := taper_to_db(t.volume) + state.vca_db(t.group)
	for i in Spectra.BANDS:
		var power := 0.0
		for r: PackedFloat32Array in reads:
			power += r[i]
		power /= float(reads.size())
		if power > 0.0:
			out[i] = clampf(10.0 * log(power) / log(10.0) + gain, Spectra.FLOOR_DB, Spectra.TOP_DB)
	return out


## Each band's power as the analyzer reads it now, before the fader: the louder side's peak bin in
## the band, brought up by SPECTRUM_GAIN, squared. Empty with no analyzer to read.
func _read_spectrum(track_index: int) -> PackedFloat32Array:
	var slot := spectrum_slot(track_index)
	if slot < 0:
		return PackedFloat32Array()
	var inst := AudioServer.get_bus_effect_instance(_bus[track_index], slot) as AudioEffectSpectrumAnalyzerInstance
	if inst == null:
		return PackedFloat32Array()
	if _band_edges.size() != Spectra.BANDS:
		_band_edges.resize(Spectra.BANDS)
		for i in Spectra.BANDS:
			_band_edges[i] = Spectra.edges(i)
	var out := PackedFloat32Array()
	out.resize(Spectra.BANDS)
	for i in Spectra.BANDS:
		var edge := _band_edges[i]
		var m := inst.get_magnitude_for_frequency_range(edge.x, edge.y)
		var peak := maxf(m.x, m.y) * SPECTRUM_GAIN
		out[i] = peak * peak
	return out


## Each band's edges (Spectra.edges), worked out once rather than for every band of every track a read.
static var _band_edges := PackedVector2Array()


## Every track's spectrum read, Spectra.READ_HZ times a second, while anyone has asked lately.
func _drive_spectra() -> void:
	var now := Time.get_ticks_msec()
	if now > _spectra_until or now < _spectra_next:
		return
	_spectra_next = now + int(1000.0 / Spectra.READ_HZ)
	var keep := maxi(1, roundi(Spectra.WINDOW * Spectra.READ_HZ))
	for index in _bus:
		var read := _read_spectrum(index)
		if read.is_empty():
			continue
		var reads: Array = _spectra.get(index, [])
		reads.append(read)
		while reads.size() > keep:
			reads.pop_front()
		_spectra[index] = reads


## A peak in dB as the meters read it: on the fader's own law, the way Reaper's OSC meters are.
func meter(db: float) -> float:
	return clampf(db_to_taper(db), 0.0, 1.0) if db > -90.0 else 0.0


## What a host passes on to guests while this is its DAW: the master bus, captured.
func mix_source() -> MixSource:
	return BusSource.new(self)


class BusSource extends MixSource:
	var _backend: GodotBackend
	var _resampler := Resampler.new()

	func _init(backend: GodotBackend) -> void:
		_backend = backend

	func start() -> bool:
		return _backend._capture != null

	func read() -> PackedVector2Array:
		var c := _backend._capture
		if c == null:
			return PackedVector2Array()
		var n := c.get_frames_available()
		var got := c.get_buffer(n) if n > 0 else PackedVector2Array()
		return resample(got, AudioServer.get_mix_rate())

	func resample(got: PackedVector2Array, from_rate: float) -> PackedVector2Array:
		return _resampler.resample(got, from_rate, MixFeed.RATE)

	func describe() -> String:
		return "The built-in mix"

	func latency_ms() -> float:
		return AudioServer.get_time_to_next_mix() * 1000.0
