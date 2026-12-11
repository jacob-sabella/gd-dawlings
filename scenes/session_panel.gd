class_name SessionPanel
extends CanvasLayer

## The way into a session from inside the app: host one, find one on the LAN, join it, see who
## is here. M opens it.
##
## The command line could already do all of this, and that was the problem with it. A session is
## something you start when the second person walks in, not something you decide on before you
## launch -- and the person walking in has no terminal and has not been told an IP address.
## So: one key, a list of the sessions the network can see, and a button with a name on it.
##
## Also the room's noticeboard. Who arrived, who left, who already has that fader, and the host
## going away all reach here as Session.notice and are shown for a few seconds where the eye
## already is, rather than in a log nobody at a mixing desk is reading.

## "Tilt bends"'s hover card (docs/spatial_loop.md part two, slice 15).
const TILT_BENDS_TIP := ("Tip the hand that plays from where its note began to bend it, up to two semitones, and shake it to wobble it: the fingertips' hand. "
		+ "At a desk the mouse's wiggle is the tilt. Off, for a steady pitch from a hand that moves; Alt with the mouse moving up or down still bends.")
## "Snap hand percussion"'s hover card (slice 17): HitRecorder.SNAP_WINDOW and SNAP_PULL, in words.
const SNAP_HITS_TIP := ("Hand percussion's hits (the cowbell's, the claves'...) are recorded a little nearer the beat: one within 35 ms of a sixteenth is moved half way to it. "
		+ "You hear every hit where you played it; only the recorded note moves. Yours alone: it goes with each hit you play.")
## COMFORT's hover cards (docs/spatial_loop.md part two, slice 21).
const MOTION_TIP := ("How much the room moves for you. Full glides the gear to you and runs the signal beads along the cables; Gentle does both at under half the pace; Still cuts every move and holds the beads still, their brightness alone saying how loud each cable is. "
		+ "--no-motion at launch starts Still whatever was kept.")
const VISUALS_TIP := ("The screens and simulations that move with the music: the visualizer TV, the fluid tank, the slime-mould ceiling, the particle pane. "
		+ "High runs up to three at once at full size; Low one at a time, smaller; Off none. Lower takes effect at once, higher when the venue is next built. --visuals=off|low|high at launch.")
const ROOM_REACTS_TIP := ("The venue's lights breathe with the master, its sparks rise with the beat, and a clip lifts the lamps. "
		+ "Off, the room holds its own look however loud the mix is.")
const LIFT_TIP := ("A track or the master over 0 dBFS lifts the room's lamps by a third for a moment, at most once every two seconds, and lights the OVER readout on its strip. "
		+ "Off, only the OVER readout says so. Needs Room reacts.")
const WIDTH := 360.0
## How a guest by code hears the mix (Session.mix_route), after its latency.
const MIX_ROUTE_WORDS := {"direct": "direct", "relayed": "relayed",
		"carried": "carried by the session (late: noray could not reach your sound socket)"}
const TOAST_SECONDS := 4.5
## How wide a toast's line runs before it wraps: the toasts' column, less the card's margins. A
## station's desk line or a cassette's is longer than a 1600-wide window has room for on one line.
const TOAST_WIDTH := 500
## A beacon is heard once a second. Three missed and the session is taken to be gone.
const NEARBY_FORGET_MSEC := 3500


const INK := Color(0.86, 0.89, 0.93)
const DIM := Color(0.56, 0.60, 0.67)
const CARD := Color(0.055, 0.062, 0.078, 0.95)
const WELL := Color(0.10, 0.11, 0.135)
const EDGE := Color(1, 1, 1, 0.07)

var _root: PanelContainer
## In a headset, the glass in the room the panel is drawn on (`in_room`), where there is no screen
## to lay it over; null on a screen.
var glass: FlatPanel
## The glass's width in metres, and how many pixels tall it is: as tall as a long panel scrolls.
const GLASS_WIDE := 0.45
const GLASS_PIXELS_TALL := 620
var _scroll: ScrollContainer
## Room for the scroll bar, only while there is one.
var _gutter: MarginContainer
var _pill: Label
var _status: Label
var _name_edit: LineEdit
var _swatch: Panel
var _roster: VBoxContainer
## REALMS: your realm, friends, the lobby, going home and copying (RealmBox).
var realms: RealmBox
## A guest's accept / decline cards for the mods the host offers.
var _mod_offers: ModOfferPrompt
var _solo_box: VBoxContainer
var _host_box: VBoxContainer
var _internet_button: Button
var _internet: Label
var _guest_box: VBoxContainer
## ONLINE (Session.online, NorayLink): a host's join code and the way to it; a guest's way in by one.
var _online_button: Button
var _online_code: Label
var _online_said: Label
var _online_copy: Button
var _join_code_edit: LineEdit
var _server_edit: LineEdit
var _finding: Label
## Where a headset's typing pad goes, for the join code: a 3D node, or null at a desk. Set by
## scenes/bootstrap.gd from the studio's note pad.
var pad_parent: Callable = Callable()
var _address_edit: LineEdit
var _nearby: VBoxContainer
var _nearby_empty: Label
var _addresses: Label
var _ask_code: CheckBox
var _code_edit: LineEdit
var _code_shown: Label
var _code_box: VBoxContainer
var _hear: CheckButton
var _volume: HSlider
var _hearing: Label
var _sharing: Label
var _audio_clock := 0.0
var _toasts: VBoxContainer
var _midi_status: Label
var _midi_button: Button
var _play_into: OptionButton
var _monitor: CheckButton
var _monitor_volume: HSlider
## How late the hand percussion is, beside how late the keys are: they sound
## through Godot's mixer, not the keys' own node (InstrumentItem).
var _item_latency: Label
## A host's: its keys heard through their track, or straight out (GuestMidi.through_track).
var _through_track: CheckButton
var _record_with: CheckButton
var _computer_keys: CheckButton
## "Lock my keys to the song's key" (GuestMidi.scale_lock).
var _fit: OptionButton
## SONG KEY: the song's key from bar 1, its root and its mode (FifthsWheel.set_song_key).
var _key_root: OptionButton
var _key_mode: OptionButton
## Whether a playing hand's tilt bends and its shake wobbles (GuestMidi.tilt_bends).
var _tilt_bends: CheckButton
## Whether this player's hand percussion is snapped gently to the beat as it is recorded
## (GuestMidi.snap_hits, HitRecorder.snapped_at).
var _snap_hits: CheckButton
var _take_status: Label
var _mic_into: OptionButton
var _mic_input: OptionButton
var _mic_inputs: PackedStringArray = []
var _mic_meter: ProgressBar
var _mic_record: CheckButton
var _mic_status: Label
## The microphone's controls: a guest's (in the guest's section) or, on a DAW that does not record
## its own inputs, the host's (above the project). See `_recorder`.
var _mic_box: VBoxContainer
var _mic_hear: CheckButton
var _share_box: VBoxContainer
var _share_audio: CheckButton
var _share_midi: CheckButton
var _share_said: Label
## The host's list of what guests offer and have been allowed.
var _devices_box: VBoxContainer
## The keys' controls, placed the same way as the microphone's.
var _keys_box: VBoxContainer
## Hand percussion's own setting ("Snap hand percussion"), just after the keys and always shown:
## a solo player or host on Reaper, whose keys box is hidden, still records hand percussion's
## hits (HitRecorder), and the setting is each player's own.
var _hits_box: VBoxContainer
var _column: VBoxContainer
var _keys: KeyCatcher
var _keys_hint: Label
var _strip: HBoxContainer
var _project_name: Label
var _project_caption: Label
var _project_where: Label
## The host's project buttons, flowed onto as many lines as the panel's width needs: in one line
## they were wider than the panel, and pushed every switch in it off the screen's edge.
var _project_host_row: HFlowContainer
var _project_save: Button
var _files: FileDialog
var _confirm_new: ConfirmationDialog
var _template_files: FileDialog
var _import_box: VBoxContainer
var _import_into: OptionButton
var _import_caption: Label
var _imports: FileDialog
## LYRICS (docs/spatial_loop.md part two, slice 56): the song's lyrics as LRC, set whole, and what
## is said about them.
var _lyrics_edit: TextEdit
var _lyrics_said: Label
## Whether the box holds typing not yet set: the song's lyrics arriving then do not overwrite it.
var _lyrics_typed := false

## COMFORT: where it is kept (the body's file, beside the height; the suite points it elsewhere),
## and its three controls, which set Ergonomics.current at once.
var comfort_path := Ergonomics.HEIGHT_PATH
var _motion: OptionButton
var _room_reacts: CheckButton
var _lift_on_clip: CheckButton
## Visuals: the heavy visuals' quality (VisualBudget), off, low or high.
var _visuals: OptionButton

var _listener: PacketPeerUDP = null
var _found: Dictionary = {}


func _ready() -> void:
	add_to_group(KeyChord.PANEL)
	layer = 20
	_build_panel()
	_build_toasts()
	_build_strip()
	_build_keys()
	_root.visible = false
	Session.notice.connect(toast)
	Session.roster_changed.connect(_refresh)
	Session.role_changed.connect(_refresh)
	Session.holds_changed.connect(_refresh)
	Session.link_changed.connect(_refresh)
	DAW.project_saved.connect(func(_said): _refresh_project())
	DAW.project_replaced.connect(_refresh_project)
	DAW.project_named.connect(_refresh_project)
	DAW.timeline_changed.connect(_refresh_project)
	get_window().files_dropped.connect(_on_files_dropped)
	DAW.audio_imported.connect(_on_audio_imported)
	DAW.audio_import_done.connect(_on_audio_import_done)
	Session.mod_share.changed.connect(_on_mod_offers)
	Session.mod_share.installed.connect(func(id: String) -> void: toast("Installed the mod %s. Its plates are live." % id))
	_refresh()


func is_open() -> bool:
	return _root.visible


## A mod offer came, was answered or moved on: the cards are drawn again, and the panel opens for one waiting for an answer.
func _on_mod_offers() -> void:
	_mod_offers.refresh()
	if _mod_offers.has_pending() and not is_open():
		open()


## In a headset: the panel drawn on glass in `room` instead of over the screen, which nobody in it
## sees. Put up in front of the eyes when it opens (the wrist's MENU key, XRRig.session_requested),
## pressed with the pinch's ray or a fingertip as the 2D view's panel is, and away when it closes.
func in_room(room: Node3D) -> void:
	if glass != null:
		return
	var px := Vector2i(int(WIDTH) + 36, GLASS_PIXELS_TALL)
	remove_child(_root)
	glass = FlatPanel.new(null, _root, Vector2(GLASS_WIDE, GLASS_WIDE * px.y / px.x), px)
	glass.name = "SessionGlass"
	glass.called = "SESSION"
	_root.offset_top = 18
	room.add_child(glass)
	glass.set_shown(_root.visible)


## Show the panel, facing the player, and fill in the current name.
func open() -> void:
	_root.visible = true
	if glass != null:
		var eyes := glass.get_viewport().get_camera_3d()
		if eyes != null:
			glass.face(eyes.global_transform, 0.7)
		glass.set_shown(true)
	_name_edit.text = Session.local_name
	_refresh()
	refresh_comfort()


# --- comfort --------------------------------------------------------------------------------

## COMFORT: Motion (full, gentle, still), Room reacts, Lift on clip. Each is this person's, set
## on Ergonomics.current at once and kept at `comfort_path` beside the height; `--no-motion` at
## launch still wins over what was kept (Ergonomics.take_comfort).
func _build_comfort(column: VBoxContainer) -> void:
	var box := VBoxContainer.new()
	box.name = "Comfort"
	box.add_theme_constant_override("separation", 8)
	column.add_child(box)
	box.add_child(_caption("COMFORT"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	row.add_child(_label("Motion", 14, INK))
	_motion = _choice()
	_motion.name = "Motion"
	for word in Ergonomics.MOTION_NAMES:
		_motion.add_item(word)
	_motion.tooltip_text = MOTION_TIP
	_motion.item_selected.connect(set_motion)
	row.add_child(_motion)
	_room_reacts = _toggle("Room reacts")
	_room_reacts.name = "RoomReacts"
	_room_reacts.tooltip_text = ROOM_REACTS_TIP
	_room_reacts.toggled.connect(set_room_reacts)
	box.add_child(_room_reacts)
	_lift_on_clip = _toggle("Lift on clip")
	_lift_on_clip.name = "LiftOnClip"
	_lift_on_clip.tooltip_text = LIFT_TIP
	_lift_on_clip.toggled.connect(set_lift_on_clip)
	box.add_child(_lift_on_clip)
	var vrow := HBoxContainer.new()
	vrow.add_theme_constant_override("separation", 10)
	box.add_child(vrow)
	vrow.add_child(_label("Visuals", 14, INK))
	_visuals = _choice()
	_visuals.name = "Visuals"
	for word in ["Off", "Low", "High"]:
		_visuals.add_item(word)
	_visuals.tooltip_text = VISUALS_TIP
	_visuals.item_selected.connect(set_visuals)
	vrow.add_child(_visuals)
	refresh_comfort()


## Motion to MOTION_STEPS[`step`]: 0 full, 1 gentle, 2 still.
func set_motion(step: int) -> void:
	Ergonomics.current.motion_scale = Ergonomics.MOTION_STEPS[clampi(step, 0, Ergonomics.MOTION_STEPS.size() - 1)]
	Ergonomics.save_comfort(comfort_path, {"motion": Ergonomics.current.motion_scale})
	refresh_comfort()


## Set and save the comfort setting that the room reacts to the music.
func set_room_reacts(on: bool) -> void:
	Ergonomics.current.room_reacts = on
	Ergonomics.save_comfort(comfort_path, {"room_reacts": on})
	refresh_comfort()


## Set and save the comfort setting that the room lifts on a clip.
func set_lift_on_clip(on: bool) -> void:
	Ergonomics.current.lift_on_clip = on
	Ergonomics.save_comfort(comfort_path, {"lift_on_clip": on})
	refresh_comfort()


## Visuals to VisualBudget.Tier `t` (0 off, 1 low, 2 high), kept for next time; the music's ears follow.
func set_visuals(t: int) -> void:
	VisualBudget.set_tier(t)
	AudioFeatures.now().listen(t != VisualBudget.Tier.OFF)
	refresh_comfort()


## The box as Ergonomics.current has it. Lift on clip is greyed while the room does not react,
## since then nothing lifts.
func refresh_comfort() -> void:
	if _motion == null:
		return
	var e := Ergonomics.current
	_motion.select(Ergonomics.motion_step(e.motion_scale))
	_room_reacts.set_pressed_no_signal(e.room_reacts)
	_lift_on_clip.set_pressed_no_signal(e.lift_on_clip)
	_lift_on_clip.disabled = not e.room_reacts
	if _visuals != null:
		_visuals.select(VisualBudget.tier())


## Hide the panel and let go of keyboard focus it holds.
func close() -> void:
	_root.visible = false
	if glass != null:
		glass.set_shown(false)
	_stop_listening()
	var focused := _root.get_viewport().gui_get_focus_owner()
	if focused != null and _root.is_ancestor_of(focused):
		focused.release_focus()


## Open the panel if closed, else close it.
func toggle() -> void:
	if is_open():
		close()
	else:
		open()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_S and key.ctrl_pressed and not key.shift_pressed and not key.alt_pressed:
		DAW.save_project()
		get_viewport().set_input_as_handled()
	elif key.keycode == KEY_M and not KeyChord.commanded(key) and not KeyChord.room_keys_blocked(get_viewport()):
		toggle()
		get_viewport().set_input_as_handled()
	elif key.keycode == KEY_ESCAPE and is_open():
		close()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	# Below a Tour run's card, not on it: the card sits where the notices do, and three
	# instruments falling out of the case at once covered the brief they were for. Every
	# frame, since the card is laid out a frame after it is shown and grows with its lines.
	_toasts.offset_top = maxf(72.0, Tour.hud_bottom + 12.0)
	if not is_open():
		return
	_fit_height()
	_audio_clock += delta
	if _audio_clock > 0.5:
		_audio_clock = 0.0
		_refresh_sound()
		_refresh_midi()
	_refresh_mic_level()
	if _discord_meter != null and Session.discord != null:
		_discord_meter.value = Session.discord.meter
	if Session.role == Session.Role.SOLO:
		_listen()
	else:
		_stop_listening()


# --- the panel ----------------------------------------------------------------------------

## As tall as what is in it, unless that is taller than the window, which then scrolls.
func _fit_height() -> void:
	var room := _root.get_viewport().get_visible_rect().size.y - _root.offset_top - 18.0 - 36.0
	var need := _gutter.get_combined_minimum_size().y
	var want := minf(need, maxf(room, 120.0))
	if not is_equal_approx(_scroll.custom_minimum_size.y, want):
		_scroll.custom_minimum_size.y = want
		# The bar takes its room from the card's own padding, so the panel keeps its width.
		var scrolling := need > want
		var card := _box(CARD, 14, 18, EDGE)
		card.content_margin_right = 6 if scrolling else 18
		_root.add_theme_stylebox_override("panel", card)
		_gutter.add_theme_constant_override("margin_right", 12 if scrolling else 0)
		_root.reset_size()

func _build_panel() -> void:
	_root = PanelContainer.new()
	_root.name = "SessionPanel"
	_root.add_theme_stylebox_override("panel", _box(CARD, 14, 18, EDGE))
	_root.anchor_left = 1.0
	_root.anchor_right = 1.0
	_root.offset_left = -WIDTH - 18
	_root.offset_right = -18
	_root.offset_top = 70
	_root.custom_minimum_size = Vector2(WIDTH, 0)
	# Wider than WIDTH when a line in it will not wrap: grown leftward, into the screen, since it
	# is pinned to the right edge and grew past it otherwise.
	_root.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(_root)

	# Its own height up to the window's, then it scrolls: a guest with keys and a microphone
	# is taller than a small window.
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_root.add_child(_scroll)
	_gutter = MarginContainer.new()
	_gutter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_gutter)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_gutter.add_child(column)

	var head := HBoxContainer.new()
	column.add_child(head)
	var title := _label("SESSION", 15, INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_pill = _label("SOLO", 11, Color.BLACK)
	_pill.add_theme_stylebox_override("normal", _box(DIM, 9, 0))
	_pill.add_theme_constant_override("line_spacing", 0)
	_pill.custom_minimum_size = Vector2(74, 20)
	_pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pill.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(_pill)

	_status = _label("", 13, DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)
	# Mods the host offers (ModSend): the prompt sits at the top, where a guest looks first.
	_mod_offers = ModOfferPrompt.new(Session.mod_share)
	column.add_child(_mod_offers)

	column.add_child(_caption("YOUR NAME"))
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	column.add_child(name_row)
	_swatch = Panel.new()
	_swatch.custom_minimum_size = Vector2(12, 34)
	name_row.add_child(_swatch)
	_name_edit = _edit("Your name")
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.text_submitted.connect(func(t: String): _rename(t))
	_name_edit.focus_exited.connect(func(): _rename(_name_edit.text))
	name_row.add_child(_name_edit)

	column.add_child(_caption("IN THE ROOM"))
	_roster = VBoxContainer.new()
	_roster.add_theme_constant_override("separation", 4)
	column.add_child(_roster)

	# Realms (docs/realms.md): yours, your friends, the lobby, and while visiting, home and what to take.
	realms = RealmBox.new(self)
	column.add_child(realms)

	# Solo: start one, or find one.
	_solo_box = VBoxContainer.new()
	_solo_box.add_theme_constant_override("separation", 8)
	column.add_child(_solo_box)
	var host_row := HBoxContainer.new()
	host_row.add_theme_constant_override("separation", 10)
	_solo_box.add_child(host_row)
	var host_button := _button("Host a session", true)
	host_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_button.pressed.connect(_host)
	host_row.add_child(host_button)
	# A code is for the room with a neighbour on the same wifi. Off by default: four people in
	# one studio should not have to read each other numbers to get started.
	_ask_code = CheckBox.new()
	_ask_code.text = "Ask for a code"
	_ask_code.add_theme_font_size_override("font_size", 13)
	_ask_code.add_theme_color_override("font_color", DIM)
	host_row.add_child(_ask_code)
	# Online by a code is "Open my realm", in the realms part below (RealmBox, docs/realms.md).
	_solo_box.add_child(_caption("JOIN BY CODE  ·  FROM ANYWHERE"))
	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 8)
	_solo_box.add_child(code_row)
	_join_code_edit = _edit("N6U U9K")
	_join_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_join_code_edit.text_submitted.connect(func(t: String): _join_by_code(t))
	code_row.add_child(_join_code_edit)
	var code_button := _button("Join by code", false)
	code_button.pressed.connect(func(): _join_by_code(_join_code_edit.text))
	code_row.add_child(code_button)
	_finding = _label("", 13, DIM)
	_finding.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_solo_box.add_child(_finding)
	_solo_box.add_child(_caption("NORAY SERVER  ·  WHERE CODES ARE GIVEN OUT"))
	_server_edit = _edit(NorayLink.DEFAULT_SERVER)
	_server_edit.text = NorayLink.server_setting()
	_server_edit.tooltip_text = "The noray server codes come from. Empty for dawlings' own. host or host:port."
	_server_edit.text_submitted.connect(func(t: String): _keep_server(t))
	_server_edit.focus_exited.connect(func(): _keep_server(_server_edit.text))
	_solo_box.add_child(_server_edit)
	_solo_box.add_child(_caption("ON THIS NETWORK"))
	_nearby = VBoxContainer.new()
	_nearby.add_theme_constant_override("separation", 6)
	_solo_box.add_child(_nearby)
	_nearby_empty = _label("Looking for sessions…", 13, DIM)
	_solo_box.add_child(_nearby_empty)
	_solo_box.add_child(_caption("SESSION CODE  ·  IF THE HOST GAVE YOU ONE"))
	_code_edit = _edit("AB12")
	_code_edit.max_length = 12
	_solo_box.add_child(_code_edit)
	_solo_box.add_child(_caption("JOIN BY ADDRESS"))
	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 8)
	_solo_box.add_child(join_row)
	_address_edit = _edit("192.168.1.40")
	_address_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address_edit.text_submitted.connect(func(t: String): _join(t, Session.DEFAULT_PORT))
	join_row.add_child(_address_edit)
	var join_button := _button("Join", false)
	join_button.pressed.connect(func(): _join(_address_edit.text, Session.DEFAULT_PORT))
	join_row.add_child(join_button)

	# Hosting: who can reach you, and the way out.
	_host_box = VBoxContainer.new()
	_host_box.add_theme_constant_override("separation", 8)
	column.add_child(_host_box)
	_code_box = VBoxContainer.new()
	_code_box.add_theme_constant_override("separation", 2)
	_host_box.add_child(_code_box)
	_code_box.add_child(_caption("SESSION CODE"))
	_code_shown = _label("", 30, INK)
	_code_shown.add_theme_constant_override("outline_size", 0)
	_code_box.add_child(_code_shown)
	_host_box.add_child(_caption("OTHERS JOIN AT"))
	_addresses = _label("", 14, INK)
	_host_box.add_child(_addresses)
	# Beyond the room, by a code (Session.online): what to read out, and a copy of it.
	_host_box.add_child(_caption("JOIN CODE  ·  FROM ANYWHERE"))
	var online_row := HBoxContainer.new()
	online_row.add_theme_constant_override("separation", 10)
	_host_box.add_child(online_row)
	_online_code = _label("", 30, INK)
	_online_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	online_row.add_child(_online_code)
	_online_copy = _button("Copy", false)
	_online_copy.tooltip_text = "Put the join code on the clipboard, to paste into a message."
	_online_copy.pressed.connect(func():
		DisplayServer.clipboard_set(NorayLink.spoken(Session.online.oid))
		toast("Join code copied: %s" % NorayLink.spoken(Session.online.oid)))
	online_row.add_child(_online_copy)
	_online_said = _label("", 13, DIM)
	_online_said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_host_box.add_child(_online_said)
	_online_button = _button("Go online", false)
	_online_button.pressed.connect(func():
		if Session.online.state == NorayLink.State.CLOSED or Session.online.state == NorayLink.State.FAILED:
			Session.host_online(Session.port)
		else:
			Session.go_offline())
	_host_box.add_child(_online_button)
	# Beyond the room: the router asked to let people in from the internet (InternetDoor).
	_internet_button = _button("Open to internet", false)
	_internet_button.pressed.connect(func():
		if Session.internet.state in [InternetDoor.State.OPEN, InternetDoor.State.OPENING]:
			Session.close_to_internet()
		else:
			Session.open_to_internet())
	_host_box.add_child(_internet_button)
	_internet = _label("", 13, DIM)
	_internet.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_host_box.add_child(_internet)
	Session.internet.changed.connect(_refresh_internet)
	var end_button := _button("End session", false)
	end_button.pressed.connect(func(): Session.leave())
	_host_box.add_child(end_button)

	_host_box.add_child(_caption("SOUND"))
	_sharing = _label("", 13, DIM)
	_sharing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_host_box.add_child(_sharing)
	_devices_box = VBoxContainer.new()
	_devices_box.name = "GuestDevices"
	_devices_box.add_theme_constant_override("separation", 6)
	_host_box.add_child(_devices_box)
	Session.shares_changed.connect(_refresh_devices)
	# The way out stays last.
	_host_box.move_child(end_button, -1)

	_guest_box = VBoxContainer.new()
	_guest_box.add_theme_constant_override("separation", 8)
	column.add_child(_guest_box)
	_guest_box.add_child(_caption("SOUND"))
	var hear_row := HBoxContainer.new()
	hear_row.add_theme_constant_override("separation", 10)
	_guest_box.add_child(hear_row)
	_hear = CheckButton.new()
	_hear.text = "Hear the mix"
	_hear.add_theme_font_size_override("font_size", 14)
	_hear.add_theme_color_override("font_color", INK)
	_hear.toggled.connect(func(on: bool): Session.hear_mix = on)
	hear_row.add_child(_hear)
	_volume = HSlider.new()
	_volume.min_value = -30.0
	_volume.max_value = 6.0
	_volume.step = 0.5
	_volume.value = 0.0
	_volume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_volume.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_volume.tooltip_text = "Your level for the host's mix. Changes nothing for anyone else."
	_volume.value_changed.connect(func(v: float): Session.mix_feed.volume_db = v if v > -29.9 else -80.0)
	hear_row.add_child(_volume)
	_hearing = _label("", 13, DIM)
	_hearing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_guest_box.add_child(_hearing)
	_share_box = VBoxContainer.new()
	_share_box.name = "Share"
	_share_box.add_theme_constant_override("separation", 8)
	_build_share(_share_box)
	_guest_box.add_child(_share_box)
	_keys_box = VBoxContainer.new()
	_keys_box.name = "Keys"
	_keys_box.add_theme_constant_override("separation", 8)
	_build_midi(_keys_box)
	_guest_box.add_child(_keys_box)
	_hits_box = VBoxContainer.new()
	_hits_box.name = "Hits"
	_hits_box.add_theme_constant_override("separation", 8)
	_build_hits(_hits_box)
	_guest_box.add_child(_hits_box)
	_mic_box = VBoxContainer.new()
	_mic_box.name = "Mic"
	_mic_box.add_theme_constant_override("separation", 8)
	_build_mic(_mic_box)
	_guest_box.add_child(_mic_box)
	var leave_button := _button("Leave session", false)
	leave_button.pressed.connect(func(): Session.leave())
	_guest_box.add_child(leave_button)

	_column = column
	_build_project(column)
	_build_discord(column)
	_build_lyrics(column)
	_build_comfort(column)

	var foot := _label("M  close   ·   the mix is the host's; your view is your own", 11, DIM)
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(foot)


func _refresh() -> void:
	if _root == null:
		return
	var me = Session.local_participant()
	var colour: Color = me.colour if me != null else Session.PALETTE[0]
	_swatch.add_theme_stylebox_override("panel", _box(colour, 4, 0))
	var people := Session.participants.size()
	match Session.role:
		Session.Role.SOLO:
			_set_pill("SOLO", DIM)
			_status.text = "Just you. Host a session and anyone on this network can join your mix."
		Session.Role.HOST:
			_set_pill("HOSTING", colour)
			_status.text = "Your mix, shared. %d %s in the room." % [people, "person" if people == 1 else "people"]
		Session.Role.GUEST:
			var host = Session.participants.get(1)
			_set_pill("JOINED", host.colour if host != null else colour)
			if Session.link_kind.is_empty() and Session.link_phase.is_empty():
				_status.text = "In %s's session at %s. Their Reaper, your view." % [
						Session.name_of(1), Session.joined_address]
			else:
				_status.text = "In %s's session by code %s, %s. Their Reaper, your view." % [
						Session.name_of(1), NorayLink.spoken(Session.joined_code), link_words()]
	_refresh_sound()
	_place_mic()
	_refresh_midi()
	_refresh_mic()
	_refresh_share()
	_refresh_devices()
	_refresh_project()
	_solo_box.visible = Session.role == Session.Role.SOLO
	_host_box.visible = Session.role == Session.Role.HOST
	_guest_box.visible = Session.role == Session.Role.GUEST
	_code_box.visible = not Session.code.is_empty()
	var spaced := PackedStringArray()
	for c in Session.code:
		spaced.append(c)
	_code_shown.text = " ".join(spaced)
	_addresses.text = "\n".join(_lan_addresses().map(
			func(a): return "%s : %d" % [a, Session.port]))
	_refresh_internet()
	_refresh_online()

	for child in _roster.get_children():
		child.queue_free()
	var ids := Session.participants.keys()
	ids.sort()
	for id in ids:
		_roster.add_child(_roster_row(Session.participants[id]))
	_refresh_strip()


## What this person hears, and how late. The number is the point: "the mix" is useless to play
## along to at 120ms and fine at 40, and nobody can tell which they have by listening while
## they are also trying to play.
func _refresh_sound() -> void:
	var feed := Session.mix_feed
	if feed == null:
		return
	var s := feed.stats()
	if Session.role == Session.Role.HOST:
		var n := int(s.get("listeners", 0))
		var source: String = s.get("source", "")
		_sharing.text = "%s\n%s" % [source if source != "" else "No mix audio to share.",
				"Nobody listening yet." if n == 0 else "%d listening." % n]
	elif Session.role == Session.Role.GUEST:
		if _hear.button_pressed != Session.hear_mix:
			_hear.set_pressed_no_signal(Session.hear_mix)
		_volume.editable = Session.hear_mix
		if not Session.hear_mix:
			_hearing.text = "Off. Turn it on unless you can already hear %s's speakers." % Session.name_of(1)
		elif not s.get("listening", false):
			_hearing.text = "%s is not sharing sound." % Session.name_of(1)
		elif not s.get("hearing", false):
			_hearing.text = "Waiting for sound…"
		else:
			var drops := int(s.get("underruns", 0)) + int(s.get("lost", 0))
			_hearing.text = "%d ms behind %s's speakers%s%s" % [roundi(s.get("latency_ms", 0.0)),
					Session.name_of(1), "" if drops == 0 else "  ·  %d dropouts" % drops,
					"" if Session.mix_route.is_empty() else "  ·  %s" % MIX_ROUTE_WORDS.get(Session.mix_route, "")]


# --- a guest's keys -----------------------------------------------------------------------

## Playing into the host's project: which keyboard, which track, whether to hear it, and whether
## to record. See core/session/guest_midi.gd.
func _build_midi(box: VBoxContainer) -> void:
	box.add_child(_caption("YOUR KEYS"))
	var device_row := HBoxContainer.new()
	device_row.add_theme_constant_override("separation", 10)
	box.add_child(device_row)
	_midi_status = _label("", 13, DIM)
	_midi_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_midi_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	device_row.add_child(_midi_status)
	_midi_button = _button("Open MIDI", false)
	_midi_button.tooltip_text = ("Listen to every MIDI keyboard this computer can see: its keys, its pitch wheel, "
			+ "its mod wheel and expression, all played, heard by the band and kept in your takes.")
	_midi_button.pressed.connect(func():
		# Looking for devices can hold the game up for a few seconds: say so first, and let it be drawn.
		_midi_button.disabled = true
		_midi_status.text = "Looking for MIDI keyboards…  (the game may pause for a moment)"
		await get_tree().process_frame
		await get_tree().process_frame
		Session.guest_midi.open_midi()
		_midi_button.disabled = false
		_refresh_midi())
	device_row.add_child(_midi_button)

	var into_row := HBoxContainer.new()
	into_row.add_theme_constant_override("separation", 10)
	box.add_child(into_row)
	into_row.add_child(_label("Play into", 14, INK))
	_play_into = _choice()
	_play_into.item_selected.connect(func(i: int):
		Session.guest_midi.target_track = int(_play_into.get_item_id(i)))
	into_row.add_child(_play_into)

	var monitor_row := HBoxContainer.new()
	monitor_row.add_theme_constant_override("separation", 10)
	box.add_child(monitor_row)
	_monitor = _toggle("Hear my keys")
	_monitor.tooltip_text = "A piano here, so you hear your keys at once. Off if your keyboard makes its own sound."
	_monitor.toggled.connect(func(on: bool): Session.guest_midi.monitor = on)
	monitor_row.add_child(_monitor)
	_monitor_volume = HSlider.new()
	_monitor_volume.min_value = -30.0
	_monitor_volume.max_value = 6.0
	_monitor_volume.step = 0.5
	_monitor_volume.value = Session.guest_midi.monitor_db if Session.guest_midi != null else -6.0
	_monitor_volume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_monitor_volume.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_monitor_volume.tooltip_text = "How loud your own keys are. Only you hear this."
	_monitor_volume.value_changed.connect(func(v: float):
		Session.guest_midi.monitor_db = v if v > -29.9 else -80.0)
	monitor_row.add_child(_monitor_volume)
	_item_latency = _label("", 12, DIM)
	_item_latency.mouse_filter = Control.MOUSE_FILTER_PASS
	_item_latency.tooltip_text = ("The hand percussion you play sound through the app's mixer, not your keys' own node, so they are this late.\n"
			+ "Over %d ms, the items are to get a voice of their own, as your keys have." % roundi(InstrumentItem.LATENCY_MOST * 1000.0))
	monitor_row.add_child(_item_latency)

	_through_track = _toggle("Hear my keys through the track")
	_through_track.tooltip_text = "With the track's fader and effects, and recorded exactly where you heard them. Off, they play straight out, sooner, but notes you record can land tens of milliseconds late."
	_through_track.toggled.connect(func(on: bool): Session.guest_midi.through_track = on)
	box.add_child(_through_track)
	_record_with = _toggle("Record when the host records")
	_record_with.toggled.connect(func(on: bool): Session.guest_midi.record_with_host = on)
	box.add_child(_record_with)
	_computer_keys = _toggle("Play with the computer keys")
	_computer_keys.tooltip_text = "A to ' play from C, the row above plays the black keys, Z and X change octave. Esc gives the keys back."
	_computer_keys.toggled.connect(func(on: bool): _keys.set_active(on))
	box.add_child(_computer_keys)
	var fit_row := HBoxContainer.new()
	fit_row.add_theme_constant_override("separation", 10)
	box.add_child(fit_row)
	fit_row.add_child(_label("Keys follow the song", 14, INK))
	_fit = _choice()
	_fit.name = "KeysFollow"
	for word in ["Off", "Snap to the key", "Only the key's notes", "Snap to the chord"]:
		_fit.add_item(word)
	_fit.tooltip_text = ("Your MIDI keyboard and the computer keys. Snap: a key out of the song's key plays the nearest note in it. "
			+ "Only the key's notes: keys out of it are dropped. Snap to the chord: the nearest chord tone. "
			+ "Heard, sent and recorded so. The key is set under PROJECT, and follows key changes on the timeline.")
	_fit.item_selected.connect(func(i: int): Session.guest_midi.fit = i)
	fit_row.add_child(_fit)
	_tilt_bends = _toggle("Tilt bends")
	_tilt_bends.tooltip_text = TILT_BENDS_TIP
	_tilt_bends.toggled.connect(func(on: bool): Session.guest_midi.tilt_bends = on)
	box.add_child(_tilt_bends)

	_take_status = _label("", 13, DIM)
	_take_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_take_status)


## Hand percussion's recorded hits: whether they are snapped gently to the beat
## (GuestMidi.snap_hits, HitRecorder.snapped_at). Shown to every player, whatever their DAW.
func _build_hits(box: VBoxContainer) -> void:
	box.add_child(_caption("YOUR HAND PERCUSSION"))
	_snap_hits = _toggle("Snap hand percussion")
	_snap_hits.tooltip_text = SNAP_HITS_TIP
	_snap_hits.set_pressed_no_signal(Session.guest_midi == null or Session.guest_midi.snap_hits)
	_snap_hits.toggled.connect(func(on: bool): Session.guest_midi.snap_hits = on)
	box.add_child(_snap_hits)
	if Session.guest_midi != null:
		Session.guest_midi.changed.connect(_refresh_take)
		# An instrument picked up (the fingertips) makes this machine's keys play (GuestMidi.plays) even on a host
		# whose Reaper records its own MIDI input, where the panel is otherwise hidden on the
		# assumption that Reaper's own input needs no "Play into" choice from here. It is
		# not that MIDI input: it is this panel's own `target_track`, same as a guest's, so a
		# host (or someone alone) holding one needs the panel back for exactly as long as they
		# hold it.
		Session.guest_midi.changed.connect(_place_mic)


func _choice() -> OptionButton:
	var o := OptionButton.new()
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.custom_minimum_size = Vector2(0, 34)
	o.clip_text = true
	o.fit_to_longest_item = false
	o.add_theme_font_size_override("font_size", 14)
	o.add_theme_stylebox_override("normal", _box(WELL, 8, 10, EDGE))
	o.add_theme_stylebox_override("hover", _box(WELL.lightened(0.06), 8, 10, EDGE))
	o.add_theme_stylebox_override("pressed", _box(WELL, 8, 10, EDGE))
	o.add_theme_stylebox_override("focus", _box(Color(0, 0, 0, 0), 8, 10, Color(1, 1, 1, 0.25)))
	return o


# --- a guest's microphone -----------------------------------------------------------------

## Singing or playing into the host's project: which input, which track, how loud it is, and
## whether to record. Off until both a track is chosen and recording is asked for: the
## microphone is not even opened before then. See core/session/guest_audio.gd.
func _build_mic(box: VBoxContainer) -> void:
	box.add_child(_caption("YOUR MIC"))
	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 10)
	box.add_child(input_row)
	input_row.add_child(_label("Input", 14, INK))
	_mic_input = _choice()
	_mic_input.tooltip_text = "Which of this computer's inputs to record."
	_mic_input.item_selected.connect(func(i: int):
		_recorder().input_device = "" if i == 0 else _mic_inputs[i])
	input_row.add_child(_mic_input)

	var into_row := HBoxContainer.new()
	into_row.add_theme_constant_override("separation", 10)
	box.add_child(into_row)
	into_row.add_child(_label("Record into", 14, INK))
	_mic_into = _choice()
	_mic_into.item_selected.connect(func(i: int):
		_recorder().target_track = int(_mic_into.get_item_id(i)))
	into_row.add_child(_mic_into)

	var level_row := HBoxContainer.new()
	level_row.add_theme_constant_override("separation", 10)
	box.add_child(level_row)
	level_row.add_child(_label("Level", 14, INK))
	_mic_meter = ProgressBar.new()
	_mic_meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mic_meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mic_meter.show_percentage = false
	_mic_meter.min_value = 0.0
	_mic_meter.max_value = 1.0
	_mic_meter.custom_minimum_size = Vector2(0, 10)
	_mic_meter.tooltip_text = "How loud your microphone is. Keep the loudest parts out of the red."
	_mic_meter.add_theme_stylebox_override("background", _box(WELL, 4, 0, EDGE))
	_mic_meter.add_theme_stylebox_override("fill", _box(Color(0.38, 0.82, 0.55), 4, 0))
	level_row.add_child(_mic_meter)

	_mic_record = _toggle("Record when the host records")
	_mic_record.tooltip_text = "Your microphone opens now, so you can see your level, and records whenever the host does."
	_mic_record.toggled.connect(func(on: bool): _recorder().record_with_host = on)
	box.add_child(_mic_record)

	_mic_hear = _toggle("Hear myself")
	_mic_hear.tooltip_text = "Your input through this computer's headphones as you play. Off by default: through speakers it feeds back. An interface's own direct monitoring is quicker still."
	_mic_hear.toggled.connect(func(on: bool):
		var ga := _recorder()
		if ga != null:
			ga.monitor_self = on)
	box.add_child(_mic_hear)
	_mic_status = _label("", 13, DIM)
	_mic_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_mic_status)
	if Session.guest_audio != null:
		Session.guest_audio.changed.connect(_refresh_mic)
	if Session.host_audio != null:
		Session.host_audio.changed.connect(_refresh_mic)


## What a guest may offer the host: their audio input, live, and their keys and MIDI. Nothing is
## used until the host says so; the host can take it back, and so can they.
func _build_share(box: VBoxContainer) -> void:
	box.add_child(_caption("SHARE WITH THE HOST"))
	_share_audio = _toggle("My audio input, live")
	_share_audio.tooltip_text = "Offer the input chosen under YOUR MIC (a guitar, a voice). The host decides, and puts it on a track, where it is heard through the track's chain as you play."
	_share_audio.toggled.connect(func(on: bool): _offer_share(&"audio", on))
	box.add_child(_share_audio)
	_share_midi = _toggle("My keys and MIDI")
	_share_midi.tooltip_text = "Offer your MIDI keyboard and this keyboard's piano keys. The host decides; allowed, they play the instrument on the track you choose under YOUR KEYS, live."
	_share_midi.toggled.connect(func(on: bool): _offer_share(&"midi", on))
	box.add_child(_share_midi)
	_share_said = _label("", 13, DIM)
	_share_said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_share_said)
	Session.shares_changed.connect(_refresh_share)


func _offer_share(kind: StringName, on: bool) -> void:
	if on:
		var label := ""
		if kind == &"audio":
			label = Session.guest_audio.input_device if Session.guest_audio != null else ""
			if label == "":
				label = "the default input"
		else:
			label = "keys"
		Session.offer_share(kind, label)
	else:
		Session.withdraw_share(kind)


func _share_line(kind: StringName, what: String) -> String:
	match String(Session.my_shares.get(kind, "")):
		"offered":
			return "%s: waiting for %s to allow it." % [what, Session.name_of(1)]
		"allowed":
			if kind == &"audio" and Session.my_share_track > 0:
				return "%s: live on %s." % [what, _track_name(Session.my_share_track)]
			return "%s: allowed." % what
		"declined":
			return "%s: %s said no." % [what, Session.name_of(1)]
	return ""


func _refresh_share() -> void:
	if _share_box == null or Session.role != Session.Role.GUEST:
		return
	for pair in [[_share_audio, &"audio"], [_share_midi, &"midi"]]:
		var b: CheckButton = pair[0]
		var on: bool = Session.my_shares.get(pair[1], "") in ["offered", "allowed"]
		if b.button_pressed != on:
			b.set_pressed_no_signal(on)
	var lines := PackedStringArray()
	for pair in [[&"audio", "Audio"], [&"midi", "Keys"]]:
		var line := _share_line(pair[0], pair[1])
		if line != "":
			lines.append(line)
	_share_said.text = "\n".join(lines) if not lines.is_empty() \
			else "Nothing is shared. Each one waits for the host to say yes."


## The host's say over what guests offer: each pending offer to allow or decline, each allowed
## device to end.
func _refresh_devices() -> void:
	if _devices_box == null or Session.role != Session.Role.HOST:
		if _devices_box != null:
			_devices_box.visible = false
		return
	var rows: Array = []
	for peer: int in Session.share_offers:
		for kind: StringName in Session.share_offers[peer]:
			rows.append([peer, kind, true, Session.share_offers[peer][kind]])
	for peer: int in Session.shares:
		for kind: StringName in Session.shares[peer]:
			rows.append([peer, kind, false, ""])
	var signature := str(rows) + str(DAW.state.track_indices() if DAW.state != null else [])
	_devices_box.visible = not rows.is_empty()
	if _devices_box.get_meta(&"signature", "") == signature:
		return
	_devices_box.set_meta(&"signature", signature)
	for c in _devices_box.get_children():
		c.queue_free()
	if rows.is_empty():
		return
	_devices_box.add_child(_caption("GUEST DEVICES"))
	for row in rows:
		_add_device_row(row[0], row[1], row[2], row[3])


func _add_device_row(peer: int, kind: StringName, pending: bool, label: String) -> void:
	var who := Session.name_of(peer)
	var what := "audio input" if kind == &"audio" else "keys and MIDI"
	var line := _label("", 13, INK)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_devices_box.add_child(line)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_devices_box.add_child(row)
	if pending:
		line.text = "%s offers their %s%s." % [who, what, " (%s)" % label if kind == &"audio" and label != "" else ""]
		var into: OptionButton = null
		if kind == &"audio":
			into = _choice()
			_fill_tracks(into, int(Session.play_tracks.get(peer, 0)), "Choose a track")
			row.add_child(into)
		var allow := _button("Allow", true)
		allow.pressed.connect(func():
			var track := int(into.get_selected_id()) if into != null else 0
			if kind == &"audio" and track <= 0:
				Session.notice.emit("Choose the track %s's audio goes on first." % who)
				return
			Session.answer_share(peer, kind, true, track))
		row.add_child(allow)
		var decline := _button("Decline", false)
		decline.pressed.connect(func(): Session.answer_share(peer, kind, false))
		row.add_child(decline)
	else:
		var where := ""
		if kind == &"audio":
			where = ", live on %s" % _track_name(Session.share_track(peer))
		line.text = "%s's %s: allowed%s." % [who, what, where]
		var end := _button("End", false)
		end.pressed.connect(func(): Session.answer_share(peer, kind, false))
		row.add_child(end)


func _refresh_mic() -> void:
	var ga := _recorder()
	if ga == null or _mic_status == null or not _mic_box.visible:
		return
	var inputs := PackedStringArray(["Default"])
	for d in AudioServer.get_input_device_list():
		if d != "Default":
			inputs.append(d)
	if inputs != _mic_inputs:
		_mic_inputs = inputs
		_mic_input.clear()
		for d in inputs:
			_mic_input.add_item(d)
	var chosen := maxi(_mic_inputs.find(ga.input_device), 0)
	if _mic_input.selected != chosen:
		_mic_input.select(chosen)
	_fill_tracks(_mic_into, ga.target_track, "The armed track" if ga.for_host else "Nowhere")
	if _mic_hear != null:
		_mic_hear.visible = not ga.for_host
		if _mic_hear.button_pressed != ga.monitor_self:
			_mic_hear.set_pressed_no_signal(ga.monitor_self)
	_mic_record.text = "Record my mic when I record" if ga.for_host \
			else "Record my mic when %s records" % Session.name_of(1)
	if _mic_record.button_pressed != ga.record_with_host:
		_mic_record.set_pressed_no_signal(ga.record_with_host)

	if ga.is_recording():
		_mic_status.text = "●  Recording onto %s  ·  %.1fs" % [_track_name(ga.take_track()), ga.take_seconds()]
		var ppm := ga.drift_ppm()
		if absf(ppm) >= 1.0:
			_mic_status.text += "  ·  clock %+d ppm" % roundi(ppm)
		_mic_status.add_theme_color_override("font_color", Color(0.95, 0.42, 0.38))
		return
	_mic_status.add_theme_color_override("font_color", DIM)
	if ga.take_track() <= 0:
		_mic_status.text = "Arm a track, or choose one, to record your microphone onto." if ga.for_host \
				else "Choose a track to record your microphone onto."
	elif not ga.record_with_host:
		_mic_status.text = "Your microphone is off."
	elif not ga.mic_open():
		_mic_status.text = "No microphone. Check the input above, and that this app may use it."
	elif not ga.last_take.is_empty():
		var t: Dictionary = ga.last_take
		_mic_status.text = "Last take: %.1fs onto %s at %s." % [t["seconds"], _track_name(t["track"]),
				DAW.state.bar_beat(t["start"]) if DAW.state != null else ""]
	else:
		_mic_status.text = "Ready. Your microphone goes onto %s when %s." % [
				_track_name(ga.take_track()), "you record" if ga.for_host else Session.name_of(1) + " records"]


## The meter and the running take length, which move faster than anything else here.
func _refresh_mic_level() -> void:
	var ga := _recorder()
	if ga == null or _mic_meter == null or not _mic_box.visible:
		return
	_mic_meter.value = sqrt(ga.level)
	var hot := ga.level > 0.9
	_mic_meter.add_theme_stylebox_override("fill", _box(
			Color(0.95, 0.42, 0.38) if hot else Color(0.38, 0.82, 0.55), 4, 0))
	if ga.is_recording():
		_refresh_mic()


## Whose microphone the panel is showing: this guest's, or this host's own.
func _recorder() -> GuestAudio:
	return Session.guest_audio if Session.role == Session.Role.GUEST else Session.host_audio


## A guest's microphone sits in the guest's section; the host's, where the DAW does not record
## its own inputs, above the project. Nowhere when neither.
func _place_mic() -> void:
	# The glass the rows hang from can be freed (leaving the room, or a headset's session ending) while the
	# panel itself waits to be: GuestMidi's `changed` still reaches it, with nothing left to place.
	if not is_instance_valid(_mic_box) or not is_instance_valid(_keys_box) or not is_instance_valid(_hits_box):
		return
	var guest := Session.role == Session.Role.GUEST
	var host_records := not guest and DAW.backend != null \
			and not DAW.can(DAWBackend.Capability.RECORDS_OWN_INPUTS)
	var home: Control = _guest_box if guest else _column
	if _mic_box.get_parent() != home:
		_mic_box.reparent(home, false)
		if guest:
			home.move_child(_mic_box, home.get_child_count() - 2)
		else:
			home.move_child(_mic_box, home.get_children().find(_project_caption))
	_mic_box.visible = guest or host_records
	if _keys_box.get_parent() != home:
		_keys_box.reparent(home, false)
	# Just before the microphone, wherever it was: move_child's index is the child's own afterwards.
	var before := _mic_box.get_index()
	if _keys_box.get_index() < before:
		before -= 1
	home.move_child(_keys_box, before)
	if _hits_box.get_parent() != home:
		_hits_box.reparent(home, false)
	var after := _keys_box.get_index()
	if _hits_box.get_index() > after:
		after += 1
	home.move_child(_hits_box, after)
	# An instrument in reach (the fingertips on...) plays through GuestMidi regardless of
	# whether Reaper records its own MIDI input (GuestMidi.plays): "anyone's with an instrument".
	# Without this, a host or solo player on Reaper had no way back into "Play into" to choose
	# where their instrument's notes land, and fell through to take_track()'s own guess (the
	# first armed, non-microphone track).
	_keys_box.visible = guest or host_records or Session.guest_midi.has_instruments()


## A dropdown of the project's tracks, rebuilt only when they changed: rebuilding closes it
## if it is open.
func _fill_tracks(choice: OptionButton, selected: int, none := "Nowhere") -> void:
	var tracks: Array = []
	if DAW.state != null:
		for i in DAW.state.track_indices():
			if DAW.state.in_project(i):
				tracks.append([i, DAW.state.track(i).display_name()])
	if choice.item_count == 0 or tracks != choice.get_meta(&"tracks", []):
		choice.set_meta(&"tracks", tracks)
		choice.clear()
		choice.add_item(none, 0)
		for t in tracks:
			choice.add_item("%d  %s" % [t[0], t[1]], t[0])
	var at := maxi(choice.get_item_index(selected), 0)
	if choice.selected != at:
		choice.select(at)


func _toggle(text: String) -> CheckButton:
	var b := CheckButton.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_pressed_color", INK)
	b.add_theme_color_override("font_hover_pressed_color", INK)
	b.add_theme_color_override("font_focus_color", INK)
	return b


## The computer-keyboard piano, outside the panel so it keeps playing with the panel closed,
## and its reminder at the foot of the screen while it has the keys.
func _build_keys() -> void:
	_keys = KeyCatcher.new()
	_keys.name = "KeyCatcher"
	add_child(_keys)
	_keys.note_on.connect(func(pitch: int, velocity: int):
		if Session.guest_midi != null:
			Session.guest_midi.note_on(pitch, velocity))
	_keys.note_off.connect(func(pitch: int):
		if Session.guest_midi != null:
			Session.guest_midi.note_off(pitch))
	_keys_hint = _label("", 13, INK)
	_keys_hint.add_theme_stylebox_override("normal", _box(CARD, 10, 14, EDGE))
	_keys_hint.anchor_left = 0.5
	_keys_hint.anchor_right = 0.5
	_keys_hint.anchor_top = 1.0
	_keys_hint.anchor_bottom = 1.0
	_keys_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_keys_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_keys_hint.offset_bottom = -70
	_keys_hint.visible = false
	add_child(_keys_hint)
	_keys.active_changed.connect(func(_on: bool): _refresh_keys())
	Session.role_changed.connect(func():
		if Session.role != Session.Role.GUEST and not Session.guest_midi.host_records():
			_keys.set_active(false))


## The computer keyboard as a piano, on or off. See KeyCatcher.
func play_with_computer_keys(on: bool) -> void:
	_keys.set_active(on)


func toggle_computer_keys() -> void:
	_keys.set_active(not _keys.is_active())


func _refresh_keys() -> void:
	var on := _keys.is_active()
	if _computer_keys != null and _computer_keys.button_pressed != on:
		_computer_keys.set_pressed_no_signal(on)
	_keys_hint.visible = on
	_keys_hint.text = "Keys play  ·  A–' from %s  ·  Z X octave  ·  Esc stops" % _keys.octave_name()


func _refresh_midi() -> void:
	var gm := Session.guest_midi
	if gm != null and _snap_hits != null and _snap_hits.button_pressed != gm.snap_hits:
		_snap_hits.set_pressed_no_signal(gm.snap_hits)
	if gm == null or _midi_status == null or not _keys_box.visible:
		return
	if not gm.midi_open:
		_midi_status.text = "No MIDI keyboard open."
		_midi_button.text = "Open MIDI"
	elif gm.devices.is_empty():
		_midi_status.text = "No MIDI keyboard found. Plug one in and look again."
		_midi_button.text = "Rescan"
	else:
		_midi_status.text = "Listening to %s: keys, pitch wheel, mod wheel." % ", ".join(gm.devices)
		_midi_button.text = "Rescan"
	# Matches take_track()'s own fallback: unset, an instrument in reach (or a host whose DAW does
	# not record its own input) still lands on the first armed track, never nowhere.
	_fill_tracks(_play_into, gm.target_track, "The armed track" if gm.host_records() or gm.has_instruments() else "Nowhere")
	if _monitor.button_pressed != gm.monitor:
		_monitor.set_pressed_no_signal(gm.monitor)
	_monitor.disabled = not MonitorSynth.available()
	# How late your own keys are, said where you choose to hear them: a few milliseconds through
	# the keys' own node, tens through the app's mixer.
	var late := gm.synth.latency_seconds() * 1000.0 if gm.synth.is_running() and gm.monitor else 0.0
	_monitor.text = "Hear my keys  ·  %.1f ms" % late if late > 0.0 else "Hear my keys"
	_monitor.tooltip_text = ("A piano here, so you hear your keys at once. Off if your keyboard makes its own sound."
			+ ("\nPlayed by its own audio node, %.1f ms from key to output, before your sound card's own." % late
					if gm.synth.native != null else ""))
	_monitor_volume.editable = gm.monitor and MonitorSynth.available()
	_item_latency.text = item_latency_text(OutputLatency.seconds())
	_through_track.visible = gm.host_records()
	if _through_track.button_pressed != gm.through_track:
		_through_track.set_pressed_no_signal(gm.through_track)
	_through_track.disabled = not gm.monitor
	_record_with.text = "Record my keys when I record" if gm.host_records() \
			else "Record my keys when %s records" % Session.name_of(1)
	if _record_with.button_pressed != gm.record_with_host:
		_record_with.set_pressed_no_signal(gm.record_with_host)
	if _tilt_bends.button_pressed != gm.tilt_bends:
		_tilt_bends.set_pressed_no_signal(gm.tilt_bends)
	if _fit.selected != gm.fit:
		_fit.select(gm.fit)
	_refresh_keys()
	_refresh_take()
	_refresh_mic()


## Whether a take is running, and what the last one did. Driven by GuestMidi.changed, so the
## count moves with the notes.
func _refresh_take() -> void:
	var gm := Session.guest_midi
	if gm == null or _take_status == null:
		return
	if gm.is_recording():
		var notes := gm.take_note_count()
		_take_status.text = "●  Recording onto %s  ·  %d %s" % [_track_name(gm.take_track()), notes,
				"note" if notes == 1 else "notes"]
		_take_status.add_theme_color_override("font_color", Color(0.95, 0.42, 0.38))
		return
	_take_status.add_theme_color_override("font_color", DIM)
	var when := "you record" if gm.host_records() else Session.name_of(1) + " records"
	if gm.take_track() <= 0:
		_take_status.text = ("Arm a track, or choose one, and your keys are recorded when you record."
				if gm.host_records() else "Choose a track and your keys are recorded when %s records." % Session.name_of(1))
	elif not gm.record_with_host:
		_take_status.text = "Playing for yourself. Nothing is recorded."
	elif not gm.last_take.is_empty():
		var t: Dictionary = gm.last_take
		_take_status.text = "Last take: %d notes onto %s at %s." % [t["notes"],
				_track_name(t["track"]), DAW.state.bar_beat(t["start"]) if DAW.state != null else ""]
	else:
		_take_status.text = "Ready. Your keys go onto %s when %s." % [_track_name(gm.take_track()), when]


## The item path's lateness, said beside the keys': "Hand percussion  ·  12 ms", and over
## InstrumentItem.LATENCY_MOST, that it is (in words, not only by colour).
static func item_latency_text(seconds: float) -> String:
	var ms := seconds * 1000.0
	if seconds > InstrumentItem.LATENCY_MOST:
		return "Hand percussion  ·  %.0f ms, over %d" % [ms, roundi(InstrumentItem.LATENCY_MOST * 1000.0)]
	return "Hand percussion  ·  %.0f ms" % ms


static func _track_name(index: int) -> String:
	if DAW.state == null or not DAW.state.tracks.has(index):
		return "track %d" % index
	return DAW.state.track(index).display_name()


func _roster_row(p) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var dot := Panel.new()
	dot.custom_minimum_size = Vector2(10, 10)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.add_theme_stylebox_override("panel", _box(p.colour, 5, 0))
	row.add_child(dot)
	var who := _label(p.display_name + ("  (you)" if p.peer_id == Session.local_peer_id else ""), 14, INK)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.clip_text = true
	row.add_child(who)
	var held := ""
	for key in Session.holds:
		if Session.holds[key] == p.peer_id:
			held = key
	var what: String = ("on " + held.to_lower()) if not held.is_empty() else \
			"%s · %s" % [_role_word(p.peer_id), ["screen", "ar", "vr"][clampi(p.medium, 0, 2)]]
	var route := Session.route_of(p.peer_id)
	if held.is_empty() and not route.is_empty():
		what += " · " + route
	row.add_child(_label(what, 12, p.colour if not held.is_empty() else DIM))
	return row


static func _role_word(peer_id: int) -> String:
	if Session.role == Session.Role.SOLO:
		return "solo"
	return "host" if peer_id == 1 else "guest"


func _set_pill(text: String, colour: Color) -> void:
	_pill.text = text
	_pill.add_theme_stylebox_override("normal", _box(colour, 9, 0))


func _rename(text: String) -> void:
	if text.strip_edges() != Session.local_name:
		Session.set_local_name(text)


func _host() -> void:
	_rename(_name_edit.text)
	Session.code = make_code() if _ask_code.button_pressed else ""
	Session.host()


func _host_online() -> void:
	_rename(_name_edit.text)
	Session.code = make_code() if _ask_code.button_pressed else ""
	Session.host_online()


## Join by the code a host read out. Empty in a headset: the keys in the room ask for it.
func _join_by_code(typed: String) -> void:
	if typed.strip_edges().is_empty():
		var parent = pad_parent.call() if pad_parent.is_valid() else null
		if get_viewport().use_xr and parent is Node3D and is_instance_valid(parent):
			var pad := TypingPad.ask(parent, "The host's join code", "",
					Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(0, 0.16, 0.06)))
			pad.answered.connect(func(text: String):
				_join_code_edit.text = text
				_join_by_code(text))
		else:
			_join_code_edit.grab_focus()
		return
	_rename(_name_edit.text)
	_keep_server(_server_edit.text)
	var door := _code_edit.text
	# Leaving home: unsaved changes are asked about first (RealmLeavePrompt, docs/realms.md).
	RealmLeavePrompt.leave_home(self, "the session %s" % NorayLink.spoken(NorayLink.clean_code(typed)),
			func() -> void: Session.join_by_code(typed, door))


func _keep_server(text: String) -> void:
	text = text.strip_edges()
	if text == NorayLink.server_setting():
		return
	NorayLink.keep_server(text)
	_server_edit.text = NorayLink.server_setting()


## How a guest by code is in: "direct" or "relayed", and through whom.
static func link_words() -> String:
	match Session.link_kind:
		"direct": return "direct (punched through by noray)"
		"relayed": return "relayed through %s" % Session.online.where()
	match Session.link_phase:
		"punching": return "punching through"
		"relaying": return "trying the relay"
	return "finding it"


## The host's join code, or what is happening on the way to one; a guest's search for a host.
func _refresh_online() -> void:
	if _online_code == null:
		return
	var o := Session.online
	_finding.visible = Session.role == Session.Role.SOLO and not Session.link_phase.is_empty()
	if _finding.visible:
		_finding.text = "Finding the session %s through %s…" % [NorayLink.spoken(Session.joined_code), o.where()]
	_online_copy.visible = o.is_online()
	_online_code.visible = o.is_online()
	_online_code.text = NorayLink.spoken(o.oid)
	match o.state:
		NorayLink.State.CLOSED:
			_online_button.text = "Go online"
			_online_said.text = "Online gives a join code anyone can use from anywhere, through %s. No port forwarding." % o.where() \
					if not o.server_host.is_empty() else "Online gives a join code anyone can use from anywhere, through a noray server. No port forwarding."
		NorayLink.State.REACHING, NorayLink.State.REGISTERING:
			_online_button.text = "Cancel"
			_online_said.text = "Asking %s for a code…" % o.where()
		NorayLink.State.ONLINE:
			_online_button.text = "Go offline"
			_online_said.text = "Read it out a letter at a time, %s, or copy it into a message. They type it under JOIN BY CODE. Each guest's row says whether it came in direct or relayed." % \
					NorayLink.letters(o.oid)
		NorayLink.State.FAILED:
			_online_button.text = "Try again"
			_online_said.text = o.why_not


## Four characters, from an alphabet with nothing in it that can be misread across a room or
## misheard when spoken: no 0/O, 1/I/L, 5/S, 2/Z, 8/B.
static func make_code() -> String:
	const ALPHABET := "ACDEFGHJKMNPQRTUVWXY34679"
	var out := ""
	for i in 4:
		out += ALPHABET[randi() % ALPHABET.length()]
	return out


func _join(address: String, port: int) -> void:
	address = address.strip_edges()
	if address.is_empty():
		_address_edit.grab_focus()
		return
	_rename(_name_edit.text)
	var door := _code_edit.text
	RealmLeavePrompt.leave_home(self, "the session at %s" % address, func() -> void:
		if Session.join(address, port, door):
			toast("Joining %s…" % address))


## Whether the session can be reached from the internet, and at what: the router's public address
## once it has forwarded the ports, or what to do by hand when it would not.
func _refresh_internet() -> void:
	if _internet == null:
		return
	var door := Session.internet
	var lan: Array = _lan_addresses()
	match door.state:
		InternetDoor.State.CLOSED:
			_internet_button.text = "Open to internet"
			_internet.text = "Only people on this network can join. Open to internet asks your router (UPnP) to let people in from outside."
		InternetDoor.State.OPENING:
			_internet_button.text = "Cancel"
			_internet.text = "Asking the router…"
		InternetDoor.State.OPEN:
			_internet_button.text = "Close to internet"
			_internet.text = "From anywhere:  %s : %d" % [door.public_address, Session.port] \
					if door.public_address != "" else "Open, but the router did not say its public address."
			_internet.add_theme_color_override("font_color", INK)
			return
		InternetDoor.State.FAILED:
			_internet_button.text = "Try again"
			_internet.text = "%s Forward UDP %d and %d to %s in the router yourself, then give people your public address." % [
					door.why_not, Session.port, Session.port + Session.AUDIO_PORT_OFFSET, lan[0]]
	_internet.add_theme_color_override("font_color", DIM)


## This machine's addresses a person across the room could type. Loopback is useless to them,
## link-local means the network has not handed out an address at all, and a container or VM
## bridge (docker0, br-…, virbr0, veth…) is a network that exists only inside this machine.
static func _lan_addresses() -> Array:
	var out: Array = []
	for iface in IP.get_local_interfaces():
		var named: String = iface.get("name", "")
		if ["docker", "br-", "virbr", "veth", "lo"].any(
				func(p): return named.begins_with(p)):
			continue
		for a in iface.get("addresses", []):
			if a.contains(":") or a.begins_with("127.") or a.begins_with("169.254."):
				continue
			out.append(a)
	if out.is_empty():
		out.append("127.0.0.1")
	return out


# --- finding sessions ---------------------------------------------------------------------

func _listen() -> void:
	if _listener == null:
		_listener = PacketPeerUDP.new()
		if _listener.bind(Session.DISCOVERY_PORT) != OK:
			_listener = null
			_nearby_empty.text = "Cannot listen for sessions here (port %d busy)." % Session.DISCOVERY_PORT
			return
	var changed := false
	while _listener.get_available_packet_count() > 0:
		var packet := _listener.get_packet()
		var from := _listener.get_packet_ip()
		var said = JSON.parse_string(packet.get_string_from_utf8())
		if typeof(said) != TYPE_DICTIONARY or said.get("app") != "dawlings":
			continue
		var port := int(said.get("port", Session.DEFAULT_PORT))
		# The same host heard on loopback and over the LAN is one session, listed under the
		# address someone on another machine would use.
		var key := "%s:%d:%s" % [said.get("name", "?"), port, said.get("tracks", 0)]
		var known: Dictionary = _found.get(key, {})
		if known.is_empty() or (String(known["ip"]).begins_with("127.") and not from.begins_with("127.")):
			changed = true
		_found[key] = {"ip": from if known.is_empty() or not from.begins_with("127.") else known["ip"],
				"port": port, "said": said, "heard": Time.get_ticks_msec()}
	for key in _found.keys():
		if Time.get_ticks_msec() - int(_found[key]["heard"]) > NEARBY_FORGET_MSEC:
			_found.erase(key)
			changed = true
	if changed or _nearby.get_child_count() != _found.size():
		_draw_nearby()


func _stop_listening() -> void:
	if _listener != null:
		_listener.close()
	_listener = null
	_found.clear()


func _draw_nearby() -> void:
	for child in _nearby.get_children():
		child.queue_free()
	_nearby_empty.visible = _found.is_empty()
	_nearby_empty.text = "Looking for sessions…"
	for key in _found:
		var entry: Dictionary = _found[key]
		var said: Dictionary = entry["said"]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.add_theme_constant_override("separation", 0)
		words.add_child(_label("%s's session" % said.get("name", "?"), 14, INK))
		var people := int(said.get("people", 1))
		words.add_child(_label("%d tracks · %d %s · %s%s" % [int(said.get("tracks", 0)), people,
				"person" if people == 1 else "people", entry["ip"],
				"  ·  code needed" if said.get("locked", false) else ""], 12, DIM))
		row.add_child(words)
		var join := _button("Join", true)
		var ip: String = entry["ip"]
		var port: int = entry["port"]
		join.pressed.connect(func(): _join(ip, port))
		row.add_child(join)
		_nearby.add_child(row)


# --- the noticeboard ----------------------------------------------------------------------

func _build_toasts() -> void:
	_toasts = VBoxContainer.new()
	_toasts.name = "Toasts"
	_toasts.anchor_left = 0.5
	_toasts.anchor_right = 0.5
	_toasts.offset_left = -260
	_toasts.offset_right = 260
	_toasts.offset_top = 72
	_toasts.alignment = BoxContainer.ALIGNMENT_BEGIN
	_toasts.add_theme_constant_override("separation", 6)
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toasts)


## Show `text` as a short-lived card.
func toast(text: String) -> void:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", _box(Color(CARD, 0.9), 10, 10, EDGE))
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var line := _label(text, 14, INK)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if line.get_minimum_size().x > TOAST_WIDTH:
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.custom_minimum_size.x = TOAST_WIDTH
	card.add_child(line)
	_toasts.add_child(card)
	# Five at most: a room filling up all at once should not bury the desk in cards.
	while _toasts.get_child_count() > 5:
		_toasts.get_child(0).free()
	var fade := card.create_tween()
	fade.tween_interval(TOAST_SECONDS)
	fade.tween_property(card, "modulate:a", 0.0, 0.6)
	fade.tween_callback(card.queue_free)


## The project: its name and file, and what may be done with it. Anyone may save it where it
## is; only the host names a file, and only where the DAW keeps its projects as files here.
# --- discord ----------------------------------------------------------------------------------

var _discord_on: CheckButton
var _discord_status: Label
var _discord_meter: ProgressBar
var _discord_level: HSlider
var _discord_sources: VBoxContainer
## The track keys the sources were last listed for, so the list is made again only when they change.
var _discord_listed := []


## DISCORD: this player's own sound into the Discord voice channel they are in (DiscordFeed): on and
## off, what goes (the master, the room, the inputs being monitored, any tracks), its level, and
## what the bot is doing.
func _build_discord(column: VBoxContainer) -> void:
	column.add_child(_caption("DISCORD"))
	_discord_on = _toggle("Send to my Discord voice channel")
	_discord_on.tooltip_text = "A bot follows you into whatever voice channel you are in and plays what is ticked below. Set it up once: docs/discord.md."
	_discord_on.toggled.connect(func(on: bool):
		if Session.discord == null or on == Session.discord.on:
			return
		if on:
			Session.discord.start()
		else:
			Session.discord.stop())
	column.add_child(_discord_on)
	_discord_status = _label("", 12, DIM)
	_discord_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_discord_status)
	var level_row := HBoxContainer.new()
	level_row.add_theme_constant_override("separation", 10)
	column.add_child(level_row)
	level_row.add_child(_label("Level", 14, INK))
	_discord_level = HSlider.new()
	_discord_level.min_value = -40.0
	_discord_level.max_value = 12.0
	_discord_level.step = 0.5
	_discord_level.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_discord_level.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_discord_level.tooltip_text = "How loud what you send is, for everyone in the channel. Each of them can still turn the bot down."
	_discord_level.value_changed.connect(func(v: float):
		if Session.discord != null:
			Session.discord.set_level(v))
	level_row.add_child(_discord_level)
	_discord_meter = ProgressBar.new()
	_discord_meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_discord_meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_discord_meter.show_percentage = false
	_discord_meter.min_value = 0.0
	_discord_meter.max_value = 1.0
	_discord_meter.custom_minimum_size = Vector2(0, 10)
	_discord_meter.tooltip_text = "What is going to Discord now. Full is clipping."
	_discord_meter.add_theme_stylebox_override("background", _box(WELL, 4, 0, EDGE))
	_discord_meter.add_theme_stylebox_override("fill", _box(Color(0.45, 0.5, 0.95), 4, 0))
	column.add_child(_discord_meter)
	_discord_sources = VBoxContainer.new()
	_discord_sources.name = "DiscordSources"
	_discord_sources.add_theme_constant_override("separation", 2)
	column.add_child(_discord_sources)
	if Session.discord != null:
		Session.discord.changed.connect(_refresh_discord)
	DAW.timeline_changed.connect(_refresh_discord_soon)
	DAW.track_changed.connect(func(_index: int, field: StringName):
		if field == &"name":
			_refresh_discord_soon())
	_refresh_discord()


## Every source a tick of its own: the master, the inputs being monitored, the room, then each track.
func _discord_choices() -> Array:
	var out: Array = [[DiscordFeed.MASTER, "Master out (the whole mix)"],
			[DiscordFeed.MONITORED, "Whatever I am monitoring (live inputs)"],
			[DiscordFeed.GEAR, "The room (gear clicks and knocks)"]]
	if DAW.state != null:
		for index in DAW.state.track_indices():
			out.append(["track:%d" % index, "Track %d  %s" % [index, DAW.state.track(index).name]])
	return out


## `_refresh_discord` once, at the end of this frame: the DAW says a timeline or a name changed once a
## message, and a Reaper project arriving is hundreds of them a frame for seconds (2 ms a frame here).
func _refresh_discord_soon() -> void:
	if _discord_due:
		return
	_discord_due = true
	(func() -> void:
		_discord_due = false
		_refresh_discord()).call_deferred()


var _discord_due := false


func _refresh_discord() -> void:
	if _discord_on == null or Session.discord == null:
		return
	var feed := Session.discord
	_discord_on.set_pressed_no_signal(feed.on)
	_discord_status.text = feed.status()
	if not is_equal_approx(_discord_level.value, feed.level_db):
		_discord_level.set_value_no_signal(feed.level_db)
	var choices := _discord_choices()
	var keys := choices.map(func(c): return [c[0], c[1]])
	if keys != _discord_listed:
		_discord_listed = keys
		for c in _discord_sources.get_children():
			c.queue_free()
		for choice in choices:
			var tick := CheckBox.new()
			tick.text = choice[1]
			tick.add_theme_font_size_override("font_size", 13)
			tick.add_theme_color_override("font_color", INK)
			tick.set_meta(&"source", choice[0])
			var id: String = choice[0]
			tick.toggled.connect(func(_on: bool): Session.discord.toggle_source(id))
			_discord_sources.add_child(tick)
	for tick in _discord_sources.get_children():
		if tick.is_queued_for_deletion():
			continue
		(tick as CheckBox).set_pressed_no_signal(String(tick.get_meta(&"source")) in feed.sources)
	var engine_ok := DAW.backend is GodotBackend
	_discord_sources.modulate.a = 1.0 if engine_ok else 0.5
	if not engine_ok and feed.on:
		_discord_status.text += "  Only the built-in engine's sound can be sent (launch with --built-in)."


func _build_project(column: VBoxContainer) -> void:
	_project_caption = _caption("PROJECT")
	column.add_child(_project_caption)
	_project_name = _label("", 14, INK)
	_project_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_project_name)
	_project_where = _label("", 12, DIM)
	_project_where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_project_where)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	var save := _button("Save", true)
	save.name = "SaveProject"
	save.tooltip_text = "Ctrl+S"
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	save.pressed.connect(func(): DAW.save_project())
	row.add_child(save)
	_project_save = save
	_build_song_key(column)
	_project_host_row = HFlowContainer.new()
	_project_host_row.add_theme_constant_override("h_separation", 8)
	_project_host_row.add_theme_constant_override("v_separation", 8)
	_project_host_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_project_host_row)
	for spec in [["Save As…", "SaveProjectAs", _ask_save_as], ["Open…", "OpenProject", _ask_open],
			["New", "NewProject", _ask_new], ["Keep as template", "KeepTemplate", keep_as_template],
			["From template…", "NewFromTemplate", _ask_template]]:
		var b := _button(spec[0], false)
		b.name = spec[1]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(spec[2])
		_project_host_row.add_child(b)

	_template_files = FileDialog.new()
	_template_files.name = "TemplateFiles"
	_template_files.access = FileDialog.ACCESS_FILESYSTEM
	_template_files.filters = PackedStringArray(["*.dawproject ; Project template"])
	_template_files.use_native_dialog = _native_dialogs()
	_template_files.title = "Start from a template"
	_template_files.file_selected.connect(func(path: String): start_from_template(path.get_file().get_basename()))
	add_child(_template_files)

	_files = FileDialog.new()
	_files.name = "ProjectFiles"
	_files.access = FileDialog.ACCESS_FILESYSTEM
	_files.filters = PackedStringArray(["*.dawproject ; DAWproject"])
	_files.use_native_dialog = _native_dialogs()
	_files.file_selected.connect(_on_file_chosen)
	add_child(_files)
	_confirm_new = ConfirmationDialog.new()
	_confirm_new.name = "ConfirmNew"
	_confirm_new.title = "New project"
	_confirm_new.dialog_text = "Start an empty project? Anything not saved in this one is lost."
	_confirm_new.ok_button_text = "Start empty"
	_confirm_new.confirmed.connect(start_new_project)
	add_child(_confirm_new)

	# Sound files, onto a track at the playhead: from a dialog, or dropped on the window.
	_import_box = VBoxContainer.new()
	_import_box.add_theme_constant_override("separation", 8)
	column.add_child(_import_box)
	_import_caption = _caption("BRING IN AUDIO  ·  OR DROP FILES ON THE WINDOW")
	_import_box.add_child(_import_caption)
	var import_row := HBoxContainer.new()
	import_row.add_theme_constant_override("separation", 8)
	_import_box.add_child(import_row)
	_import_into = _choice()
	_import_into.name = "ImportInto"
	_import_into.tooltip_text = "The track the files go onto, at the playhead"
	import_row.add_child(_import_into)
	var import_button := _button("Import audio…", false)
	import_button.name = "ImportAudio"
	import_button.pressed.connect(_ask_import)
	import_row.add_child(import_button)
	_imports = FileDialog.new()
	_imports.name = "ImportFiles"
	_imports.access = FileDialog.ACCESS_FILESYSTEM
	_imports.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	_imports.title = "Bring in audio"
	_imports.filters = PackedStringArray(["%s ; Sound files" % ", ".join(AudioImport.EXTENSIONS.map(func(e): return "*." + e))])
	_imports.use_native_dialog = _native_dialogs()
	_imports.files_selected.connect(func(paths: PackedStringArray): bring_in_files(paths))
	add_child(_imports)


# --- lyrics (docs/spatial_loop.md part two, slice 56) -----------------------------------------

## LYRICS: the song's lyrics whole, as LRC, in a box; SET LYRICS writes them (DAW.set_lyrics, one
## undo step), UNTIME takes every line's time off so the lyric board's TAP can time them again. The
## box follows the song's lyrics while it holds nothing typed.
func _build_lyrics(column: VBoxContainer) -> void:
	column.add_child(_caption("LYRICS  ·  [01:23.40] BEFORE A LINE TIMES IT; THE BOOTH'S BOARD TAPS THE REST"))
	_lyrics_edit = TextEdit.new()
	_lyrics_edit.name = "Lyrics"
	_lyrics_edit.custom_minimum_size = Vector2(0, 150)
	_lyrics_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_lyrics_edit.placeholder_text = "The song's words, a line each. A line with no time in front of it is timed at the vocal booth's lyric board: play the song and TAP as it starts."
	_lyrics_edit.add_theme_font_size_override("font_size", 13)
	_lyrics_edit.add_theme_color_override("font_color", INK)
	_lyrics_edit.add_theme_color_override("font_placeholder_color", Color(DIM, 0.6))
	_lyrics_edit.add_theme_stylebox_override("normal", _box(WELL, 8, 10, EDGE))
	_lyrics_edit.add_theme_stylebox_override("focus", _box(WELL, 8, 10, Color(0.45, 0.65, 0.95, 0.7)))
	_lyrics_edit.text_changed.connect(func() -> void: _lyrics_typed = _lyrics_edit.text != DAW.state.lyrics)
	column.add_child(_lyrics_edit)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	var set_button := _button("Set lyrics", true)
	set_button.name = "SetLyrics"
	set_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	set_button.tooltip_text = "Writes the box into the song: one undo step"
	set_button.pressed.connect(func() -> void: set_lyrics(_lyrics_edit.text))
	row.add_child(set_button)
	var untime := _button("Untime", false)
	untime.name = "UntimeLyrics"
	untime.tooltip_text = "Takes every line's time off, so TAP at the lyric board times them again"
	untime.pressed.connect(untime_lyrics)
	row.add_child(untime)
	_lyrics_said = _label("", 12, DIM)
	_lyrics_said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_lyrics_said)
	DAW.lyrics_changed.connect(_refresh_lyrics)
	DAW.project_replaced.connect(func() -> void:
		_lyrics_typed = false
		_refresh_lyrics())
	_refresh_lyrics()


## The box made the song's lyrics, unless it holds typing not yet set; and what is said under it.
func _refresh_lyrics() -> void:
	if _lyrics_edit == null or DAW.state == null:
		return
	if not _lyrics_typed and _lyrics_edit.text != DAW.state.lyrics:
		_lyrics_edit.text = DAW.state.lyrics
	var lyr := Lyrics.parse(DAW.state.lyrics)
	var lines := lyr.sequence().size()
	var why := DAW.lyrics_refusal()
	if not why.is_empty():
		_lyrics_said.text = why
	elif lines == 0:
		_lyrics_said.text = "No lyrics yet. They show on the lyric board in the vocal booth."
	else:
		var left := lyr.untimed_count()
		_lyrics_said.text = "%d line%s%s. They show on the lyric board in the vocal booth%s." % [lines, "" if lines == 1 else "s",
				", all timed" if left == 0 else ", %d to TAP" % left,
				"" if left == 0 else "; click it and press Enter, the song playing, as each line starts"]


## `text` made the song's lyrics; what is said if it cannot be.
func set_lyrics(text: String) -> void:
	var why := DAW.set_lyrics(text)
	if not why.is_empty():
		toast(why)
		return
	_lyrics_typed = false
	_refresh_lyrics()


## Every line's time taken off the box's lyrics, and those set.
func untime_lyrics() -> void:
	var lyr := Lyrics.parse(_lyrics_edit.text)
	lyr.untime()
	_lyrics_edit.text = lyr.write()
	set_lyrics(_lyrics_edit.text)


## The panel open at LYRICS, the box focused and in view: EDIT on the lyric board at a desk.
func edit_lyrics() -> void:
	open()
	_lyrics_edit.grab_focus()
	_scroll.ensure_control_visible.call_deferred(_lyrics_edit)


## SONG KEY: the song's key from its first bar, a root and a mode, which every instrument that
## plays to the song's key follows (FifthsWheel.set_song_key); a key change later on the timeline
## still changes it from there.
func _build_song_key(column: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.name = "SongKey"
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	var said := _label("Song key", 14, INK)
	said.mouse_filter = Control.MOUSE_FILTER_PASS
	said.tooltip_text = ("The key the room plays in: the strings, "
			+ "the pads in scale mode, and your keys when they are locked. From bar 1; a key change on the timeline changes it from there.")
	row.add_child(said)
	_key_root = _choice()
	_key_root.name = "SongKeyRoot"
	for i in 12:
		_key_root.add_item(RigRoll.KEY_NAMES[i], i)
	row.add_child(_key_root)
	_key_mode = _choice()
	_key_mode.name = "SongKeyMode"
	for i in RigRoll.MODES.size():
		_key_mode.add_item(RigRoll.MODES[i], i)
	row.add_child(_key_mode)
	var chosen := func(_i: int) -> void:
		FifthsWheel.set_song_key(_key_root.get_selected_id(), RigRoll.MODES[_key_mode.get_selected_id()])
	_key_root.item_selected.connect(chosen)
	_key_mode.item_selected.connect(chosen)
	_refresh_song_key()


## The song key's choices as the song has it at its start: C major until something sets it.
func _refresh_song_key() -> void:
	if _key_root == null:
		return
	var h := Harmony.at(DAW.state, 0.0)
	_key_root.select(_key_root.get_item_index(h.root))
	_key_mode.select(maxi(RigRoll.MODES.find(h.mode), 0))


func _refresh_project() -> void:
	if _project_name == null:
		return
	_refresh_song_key()
	var file := DAW.project_file()
	_project_name.text = DAW.project_title()
	if not Session.is_authority():
		var host := Session.name_of(1)
		var title := DAW.project_title()
		_project_name.text = title if not title.is_empty() else "%s's project" % host
		var where := DAW.project_file_name()
		_project_where.text = ("%s, on %s's machine; Save saves it there." % [where, host]) if not where.is_empty() \
				else "Not saved yet; Save saves it on %s's machine." % host
	elif file.is_empty():
		var own := DAW.project_file_name()
		_project_where.text = "Not saved yet." if DAW.can(DAWBackend.Capability.PROJECT_FILES) \
				else ("%s, saved by the DAW." % own if not own.is_empty() else "Saved by the DAW, in its own file.")
	else:
		_project_where.text = file.get_file()
		_project_where.tooltip_text = file
	_project_save.disabled = not DAW.can(DAWBackend.Capability.PROJECT_SAVE)
	_project_host_row.visible = Session.is_authority() and DAW.can(DAWBackend.Capability.PROJECT_FILES)
	# A guest sends files to the host, which brings them in (FileSend).
	var guest := Session.role == Session.Role.GUEST
	_import_box.visible = guest or (Session.is_authority() and DAW.can(DAWBackend.Capability.AUDIO_TAKES))
	_import_caption.text = "SEND AUDIO TO %s  ·  OR DROP FILES ON THE WINDOW" % Session.name_of(1).to_upper() if guest \
			else "BRING IN AUDIO  ·  OR DROP FILES ON THE WINDOW"
	if _import_box.visible:
		_fill_tracks(_import_into, _import_into.get_selected_id() if _import_into.item_count > 0 else 0,
				"Where the selection is")


func _ask_save_as() -> void:
	_files.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_files.title = "Save the project as"
	_files.current_dir = _project_dir()
	_files.current_file = DAW.project_title().validate_filename() + ".dawproject"
	_files.popup_centered_ratio(0.6)


func _ask_open() -> void:
	_files.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_files.title = "Open a project"
	_files.current_dir = _project_dir()
	_files.current_file = ""
	_files.popup_centered_ratio(0.6)


func _ask_import() -> void:
	_imports.current_dir = _imports.current_dir if not _imports.current_dir.is_empty() \
			else OS.get_system_dir(OS.SYSTEM_DIR_MUSIC)
	_imports.popup_centered_ratio(0.6)


## Each file onto the chosen track (or the selection's), one after another from the playhead.
## The room hears what came in; a file that cannot come in is told to the host alone.
## Files let go over the window: onto the lane under the cursor, at the time under it (snapped
## to the beat unless shift is held), if the cursor is over the timeline's lanes; else as the
## import box would bring them in.
func _on_files_dropped(paths: PackedStringArray) -> void:
	var spot := drop_spot()
	if spot.is_empty():
		bring_in_files(paths)
	else:
		bring_in_files(paths, spot[0], spot[1])


## [track, seconds] for a drop where the mouse is now, or [] when it is not over a lane.
func drop_spot() -> Array:
	for hand in get_tree().get_nodes_in_group(Interactor.GROUP):
		if hand is MouseInteractor and (hand as MouseInteractor).camera != null:
			var under: Dictionary = (hand as MouseInteractor).under_cursor()
			if under["control"] is TimelineLanes:
				return (under["control"] as TimelineLanes).drop_spot(under["point"], Input.is_key_pressed(KEY_SHIFT))
	return []


## Sound files onto `track` (0: the import box's choice, else where the selection is) from `at`
## (below 0: the playhead), one after another. They are read in the background (see
## DAW.import_audio_files): each that fails says why when it does, and the room hears what came
## in once the last is done. Answers the files turned away at once.
func bring_in_files(paths: PackedStringArray, track := 0, at := -1.0) -> PackedStringArray:
	if paths.is_empty():
		return PackedStringArray()
	if track <= 0 and _import_into.item_count > 0:
		track = _import_into.get_selected_id()
	if track <= 0:
		track = AudioImport.target_track(DAW.state)
	if at < 0.0:
		at = DAW.state.position_seconds
	if Session.role == Session.Role.GUEST:
		# The project is on the host's machine: the files go there, and the host brings them in.
		var why := Session.files.send(paths, track, at)
		if not why.is_empty():
			toast("Could not send %s: %s." % [", ".join(Array(paths).map(func(p): return p.get_file())), why])
			return paths
		toast("Sending %s to %s…" % [paths[0].get_file() if paths.size() == 1 else "%d files" % paths.size(),
				Session.name_of(1)])
		return PackedStringArray()
	if not Session.is_authority():
		toast("Only the host can bring in files: the project is on their machine.")
		return paths
	var refused := DAW.import_audio_files(paths, track, at)
	if not refused.is_empty():
		toast("Could not bring in %s: %s." % [", ".join(Array(paths).map(func(p): return p.get_file())), refused])
		return paths
	toast("Bringing in %s…" % (paths[0].get_file() if paths.size() == 1 else "%d files" % paths.size()))
	return PackedStringArray()


func _on_audio_imported(path: String, result: Dictionary) -> void:
	if not str(result["error"]).is_empty():
		toast("Could not bring in %s: %s." % [FileSend._shown_name(path) if path.contains("/incoming/") else path.get_file(),
				result["error"]])


func _on_audio_import_done(brought: PackedStringArray, _failed: PackedStringArray, track: int, who: String) -> void:
	# A guest's files are announced by FileSend, under their name.
	if brought.is_empty() or not who.is_empty():
		return
	var where = DAW.state.track(track)
	Session.tell_room("%s brought in %s on %s." % [Session.local_name,
			", ".join(Array(brought).map(func(p): return p.get_file())),
			where.display_name() if where != null else "track %d" % track])


func _ask_template() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectFiles.TEMPLATE_DIR)
	_template_files.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_template_files.current_dir = ProjectSettings.globalize_path(ProjectFiles.TEMPLATE_DIR)
	_template_files.popup_centered_ratio(0.6)


## The project's layout (tracks, routing, plugins, groups) kept under its title, without its sound.
func keep_as_template() -> PackedStringArray:
	var title := DAW.project_title()
	var said := DAW.save_template(title if not title.is_empty() else "Template")
	_report(said, "kept the layout as a template", "could not keep the template", said.is_empty())
	return said


## Start a project from the template `template_name`; returns what the DAW said.
func start_from_template(template_name: String) -> PackedStringArray:
	var said := DAW.new_project_from_template(template_name)
	_report(said, "started a project from the %s template" % template_name, "could not start from the template",
			DAW.project_file().is_empty())
	return said


## Whether the file dialogs are the system's. On Linux that goes through the desktop portal over D-Bus, and when no
## portal backend can start the main thread waits out a 25 s timeout and the game looks frozen, so there they are
## the game's own unless DAWLINGS_NATIVE_DIALOGS=1 asks for the system's.
static func _native_dialogs() -> bool:
	return OS.get_name() != "Linux" or OS.get_environment("DAWLINGS_NATIVE_DIALOGS") == "1"


func _ask_new() -> void:
	_confirm_new.popup_centered()


func _project_dir() -> String:
	var file := DAW.project_file()
	if not file.is_empty():
		return file.get_base_dir()
	DirAccess.make_dir_recursive_absolute(ProjectFiles.DEFAULT_DIR)
	return ProjectSettings.globalize_path(ProjectFiles.DEFAULT_DIR)


func _on_file_chosen(path: String) -> void:
	if _files.file_mode == FileDialog.FILE_MODE_SAVE_FILE:
		save_project_as(path)
	else:
		# Reading a project can hold the game up for a while: say so first, and let it be drawn.
		toast("Opening %s…  (the game may pause until it is loaded)" % path.get_file())
		await get_tree().process_frame
		await get_tree().process_frame
		open_project(path)


## What the dialogs end in, callable without them. Each tells the room how it went.
func save_project_as(path: String) -> PackedStringArray:
	if not path.get_extension().to_lower() == "dawproject":
		path += ".dawproject"
	var said := DAW.save_project_as(path)
	_report(said, "saved the project as %s" % path.get_file(), "could not save the project",
			DAW.project_file() == path and FileAccess.file_exists(ProjectSettings.globalize_path(path)))
	return said


## Open the project at `path`; returns what the DAW said.
func open_project(path: String) -> PackedStringArray:
	var said := DAW.open_project(path)
	_report(said, "opened %s" % path.get_file(), "could not open %s" % path.get_file(), DAW.project_file() == path)
	return said


## Start an empty project; returns what the DAW said.
func start_new_project() -> PackedStringArray:
	var said := DAW.new_project()
	_report(said, "started an empty project", "could not start a project", said.is_empty())
	return said


## `worked` is whether it was done at all: a file opened from another DAW may open with things
## left out, which the room hears about along with the opening.
func _report(said: PackedStringArray, done: String, failed: String, worked: bool) -> void:
	_refresh_project()
	if not worked:
		toast("You %s: %s" % [failed, "; ".join(said)])
	elif said.is_empty():
		Session.tell_room("%s %s." % [Session.local_name, done])
	else:
		Session.tell_room("%s %s, but: %s" % [Session.local_name, done, "; ".join(said)])


## Who is here, at a glance, without opening anything: a dot and a name each, top right.
func _build_strip() -> void:
	_strip = HBoxContainer.new()
	_strip.name = "Roster"
	_strip.anchor_left = 1.0
	_strip.anchor_right = 1.0
	_strip.offset_left = -WIDTH - 18
	_strip.offset_right = -18
	_strip.offset_top = 40
	_strip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_strip.alignment = BoxContainer.ALIGNMENT_END
	_strip.add_theme_constant_override("separation", 14)
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_strip)


func _refresh_strip() -> void:
	for child in _strip.get_children():
		child.queue_free()
	_strip.visible = Session.role != Session.Role.SOLO and not is_open()
	var ids := Session.participants.keys()
	ids.sort()
	for id in ids:
		var p = Session.participants[id]
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 6)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(9, 9)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.add_theme_stylebox_override("panel", _box(p.colour, 5, 0))
		chip.add_child(dot)
		var label := _label(p.display_name, 13, INK)
		label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		label.add_theme_constant_override("outline_size", 5)
		chip.add_child(label)
		_strip.add_child(chip)
	if Session.role == Session.Role.HOST and Session.online.is_online():
		var code := _label("CODE  " + NorayLink.spoken(Session.online.oid), 13, INK)
		code.name = "OnlineCode"
		code.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		code.add_theme_constant_override("outline_size", 5)
		_strip.add_child(code)


# --- parts --------------------------------------------------------------------------------

func _box(colour: Color, radius: int, pad: int, edge := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_corner_radius_all(radius)
	box.content_margin_left = pad
	box.content_margin_right = pad
	box.content_margin_top = pad * 0.6 if pad > 0 else 0
	box.content_margin_bottom = pad * 0.6 if pad > 0 else 0
	if edge.a > 0.0:
		box.set_border_width_all(1)
		box.border_color = edge
	box.anti_aliasing = true
	return box


func _label(text: String, size: int, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _caption(text: String) -> Label:
	var l := _label(text, 11, DIM)
	l.add_theme_constant_override("line_spacing", 0)
	return l


func _edit(placeholder: String) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.custom_minimum_size = Vector2(0, 34)
	e.add_theme_font_size_override("font_size", 14)
	e.add_theme_color_override("font_color", INK)
	e.add_theme_color_override("font_placeholder_color", Color(DIM, 0.6))
	var normal := _box(WELL, 8, 10, EDGE)
	var focus := _box(WELL, 8, 10, Color(0.45, 0.65, 0.95, 0.7))
	e.add_theme_stylebox_override("normal", normal)
	e.add_theme_stylebox_override("focus", focus)
	return e


## The field being typed in, finished as a click elsewhere would finish it.
func _let_go_of_field() -> void:
	if TextFocus.held(get_viewport()):
		get_viewport().gui_release_focus()


func _button(text: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = text
	# Clicked, it must not keep the keyboard: Space and Tab belong to the room.
	b.focus_mode = Control.FOCUS_NONE
	# Nor leave a field half typed: taking no focus, it would not end the edit that saves the field,
	# and would act on the old value. On the way down, so the field is saved before `pressed`.
	b.button_down.connect(_let_go_of_field)
	b.custom_minimum_size = Vector2(0, 34)
	b.add_theme_font_size_override("font_size", 14)
	var base := Color(0.92, 0.6, 0.25) if primary else Color(0.15, 0.16, 0.19)
	var ink := Color(0.08, 0.06, 0.04) if primary else INK
	b.add_theme_color_override("font_color", ink)
	b.add_theme_color_override("font_hover_color", ink)
	b.add_theme_color_override("font_pressed_color", ink)
	b.add_theme_color_override("font_focus_color", ink)
	b.add_theme_stylebox_override("normal", _box(base, 8, 14))
	b.add_theme_stylebox_override("hover", _box(base.lightened(0.12), 8, 14))
	b.add_theme_stylebox_override("pressed", _box(base.darkened(0.15), 8, 14))
	b.add_theme_stylebox_override("focus", _box(Color(0, 0, 0, 0), 8, 14, Color(1, 1, 1, 0.25)))
	return b
