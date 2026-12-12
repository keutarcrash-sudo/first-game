## Online co-op lobby screen. Views: choice (create / join) -> waiting (connecting)
## -> lobby (players, heroes, ready, host options) -> launched. Owns the
## [CoopSession] and [SignalingClient] of one attempt, and the [LobbySync] child,
## which must sit at the same node path on every peer (RPCs resolve by path):
## give this node the same name and parent on every peer.
class_name LobbyScreen
extends CanvasLayer

## The player left the lobby screen: back to the start menu.
signal closed

enum View { CHOICE, WAITING, LOBBY, LAUNCHED }

const SCREEN_LAYER := 10
const DIM_COLOR := Color(0.0, 0.0, 0.05, 0.92)
const TITLE_FONT_SIZE := 44
const CODE_FONT_SIZE := 72
const TEXT_FONT_SIZE := 22
const BUTTON_FONT_SIZE := 24
const BUTTON_SIZE := Vector2(220.0, 48.0)
const COLUMN_SPACING := 16
const TEXT_COLOR := Color(0.9, 0.95, 1.0)
const CODE_COLOR := Color(1.0, 0.9, 0.35)
const ERROR_COLOR := Color(1.0, 0.45, 0.45)
const NOTE_COLOR := Color(0.6, 0.63, 0.72)
const WAITING_TEXT := "Connexion au serveur… (jusqu'à une minute au premier lancement)"
const GUEST_WAITING_TEXT := "Connexion à l'hôte…"
const MSG_INVALID_CODE := "Code invalide"
const NAME_MAX_LENGTH := 16
const CODE_MAX_LENGTH := 8

var _config: NetConfig
var _specs: Array[SpecializationDef] = []
var _unlocked: PackedStringArray = PackedStringArray()
var _prefs: CoopPrefs
var _sync: LobbySync
var _session: CoopSession = null
var _signaling: SignalingClient = null
var _is_host: bool = false
var _code: String = ""
var _view: View = View.CHOICE
var _awaiting_first_state: bool = false

var _content: VBoxContainer
var _message_label: Label
var _code_edit: LineEdit
var _waiting_label: Label
# Lobby view widgets (built once, refreshed on every state change).
var _code_label: Label
var _name_edit: LineEdit
var _hero_row: HBoxContainer
var _ready_button: Button
var _players_box: VBoxContainer
var _mode_option: OptionButton
var _mode_label: Label
var _countdown_check: CheckBox
var _launch_button: Button
# Launched view widgets.
var _launched_box: VBoxContainer

var _choice_box: VBoxContainer
var _waiting_box: VBoxContainer
var _lobby_box: VBoxContainer


func _init() -> void:
	layer = SCREEN_LAYER
	visible = false


func _ready() -> void:
	_sync = LobbySync.new()
	_sync.name = &"LobbySync"
	add_child(_sync)
	_sync.state_changed.connect(_on_state_changed)
	_sync.launched.connect(_on_launched)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = DIM_COLOR
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override(&"separation", COLUMN_SPACING)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_content)
	_message_label = _make_label("", TEXT_FONT_SIZE, ERROR_COLOR)
	_build_choice()
	_build_waiting()
	_build_lobby()
	_build_launched()
	_content.add_child(_message_label)


## Opens the lobby screen on the choice view. [param specs] is the full hero
## catalog, [param unlocked] the ids this player may pick, [param prefs] the
## saved player name.
func open(config: NetConfig, specs: Array[SpecializationDef], unlocked: PackedStringArray, prefs: CoopPrefs) -> void:
	_config = config
	_specs = specs
	_unlocked = unlocked
	_prefs = prefs
	_name_edit.text = prefs.name
	_message_label.text = ""
	_rebuild_hero_buttons()
	_show_view(View.CHOICE)
	visible = true


# --- view building -------------------------------------------------------------------------

func _build_choice() -> void:
	_choice_box = VBoxContainer.new()
	_choice_box.add_theme_constant_override(&"separation", COLUMN_SPACING)
	_content.add_child(_choice_box)
	_choice_box.add_child(_make_title("Coop en ligne"))
	_choice_box.add_child(_make_button("Créer une partie", _on_create_pressed))
	var join_row := HBoxContainer.new()
	join_row.alignment = BoxContainer.ALIGNMENT_CENTER
	join_row.add_theme_constant_override(&"separation", 12)
	_choice_box.add_child(join_row)
	_code_edit = LineEdit.new()
	_code_edit.placeholder_text = "Code"
	_code_edit.max_length = CODE_MAX_LENGTH
	_code_edit.custom_minimum_size = Vector2(140.0, BUTTON_SIZE.y)
	_code_edit.add_theme_font_size_override(&"font_size", BUTTON_FONT_SIZE)
	_code_edit.text_submitted.connect(func(_t: String) -> void: _on_join_pressed())
	join_row.add_child(_code_edit)
	join_row.add_child(_make_button("Rejoindre", _on_join_pressed))
	_choice_box.add_child(_make_button("Retour", _on_back_pressed))


func _build_waiting() -> void:
	_waiting_box = VBoxContainer.new()
	_waiting_box.add_theme_constant_override(&"separation", COLUMN_SPACING)
	_content.add_child(_waiting_box)
	_waiting_label = _make_label(WAITING_TEXT, TEXT_FONT_SIZE, TEXT_COLOR)
	_waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waiting_box.add_child(_waiting_label)
	_waiting_box.add_child(_make_button("Annuler", _on_cancel_pressed))


func _build_lobby() -> void:
	_lobby_box = VBoxContainer.new()
	_lobby_box.add_theme_constant_override(&"separation", COLUMN_SPACING)
	_content.add_child(_lobby_box)
	_lobby_box.add_child(_make_label("Code de la partie", TEXT_FONT_SIZE, NOTE_COLOR))
	_code_label = _make_label("", CODE_FONT_SIZE, CODE_COLOR)
	NeonFonts.style_label(_code_label, NeonFonts.title())
	_code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lobby_box.add_child(_code_label)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override(&"separation", 12)
	_lobby_box.add_child(name_row)
	name_row.add_child(_make_label("Ton pseudo :", TEXT_FONT_SIZE, TEXT_COLOR))
	_name_edit = LineEdit.new()
	_name_edit.max_length = NAME_MAX_LENGTH
	_name_edit.custom_minimum_size = Vector2(220.0, 40.0)
	_name_edit.add_theme_font_size_override(&"font_size", TEXT_FONT_SIZE)
	_name_edit.text_submitted.connect(_on_name_committed)
	_name_edit.focus_exited.connect(func() -> void: _on_name_committed(_name_edit.text))
	name_row.add_child(_name_edit)
	_lobby_box.add_child(_make_label("Ton héros :", TEXT_FONT_SIZE, TEXT_COLOR))
	_hero_row = HBoxContainer.new()
	_hero_row.add_theme_constant_override(&"separation", 10)
	_lobby_box.add_child(_hero_row)
	_ready_button = _make_button("Prêt", _on_ready_toggled)
	_ready_button.toggle_mode = true
	_lobby_box.add_child(_ready_button)
	_players_box = VBoxContainer.new()
	_lobby_box.add_child(_players_box)
	_mode_option = OptionButton.new()
	_mode_option.focus_mode = Control.FOCUS_NONE
	_mode_option.add_theme_font_size_override(&"font_size", TEXT_FONT_SIZE)
	_mode_option.item_selected.connect(_on_mode_selected)
	_lobby_box.add_child(_mode_option)
	_mode_label = _make_label("", TEXT_FONT_SIZE, TEXT_COLOR)
	_lobby_box.add_child(_mode_label)
	_countdown_check = CheckBox.new()
	_countdown_check.text = "Compte à rebours"
	_countdown_check.focus_mode = Control.FOCUS_NONE
	_countdown_check.add_theme_font_size_override(&"font_size", TEXT_FONT_SIZE)
	_countdown_check.toggled.connect(_on_countdown_toggled)
	_lobby_box.add_child(_countdown_check)
	_launch_button = _make_button("Lancer", _on_launch_pressed)
	_lobby_box.add_child(_launch_button)
	_lobby_box.add_child(_make_button("Quitter le salon", _on_cancel_pressed))


func _build_launched() -> void:
	_launched_box = VBoxContainer.new()
	_launched_box.add_theme_constant_override(&"separation", COLUMN_SPACING)
	_content.add_child(_launched_box)


func _rebuild_hero_buttons() -> void:
	for child: Node in _hero_row.get_children():
		_hero_row.remove_child(child)
		child.queue_free()
	for spec: SpecializationDef in _specs:
		if not _unlocked.has(spec.id):
			continue
		var button := _make_button(spec.display_name, _on_hero_pressed.bind(spec.id))
		button.toggle_mode = true
		button.name = "Hero_" + spec.id
		_hero_row.add_child(button)


# --- views ---------------------------------------------------------------------------------

func _show_view(view: View) -> void:
	_view = view
	_choice_box.visible = view == View.CHOICE
	_waiting_box.visible = view == View.WAITING
	_lobby_box.visible = view == View.LOBBY
	_launched_box.visible = view == View.LAUNCHED
	var count: int = _sync.state.players().size() if _sync.state != null and view >= View.LOBBY else 0
	print("[coop] view=%s code=%s players=%d" % [View.keys()[view].to_lower(), _code, count])


func _show_error(message: String) -> void:
	_message_label.text = message
	print("[coop] error=%s" % message)


func _refresh_lobby(state: LobbyState) -> void:
	_code_label.text = _code
	var ready_count: int = 0
	for entry: Dictionary in state.players():
		if entry["ready"]:
			ready_count += 1
	print("[coop] state players=%d mode=%s ready=%d" % [state.players().size(), state.mode_id, ready_count])
	var me: int = multiplayer.get_unique_id()
	var my_spec: String = ""
	var my_ready: bool = false
	for child: Node in _players_box.get_children():
		_players_box.remove_child(child)
		child.queue_free()
	for entry: Dictionary in state.players():
		var peer_id: int = entry["peer_id"]
		if peer_id == me:
			my_spec = entry["spec_id"]
			my_ready = entry["ready"]
		var hero: String = _spec_name(entry["spec_id"])
		var line: String = "%s%s — %s — %s" % [entry["name"], " (hôte)" if peer_id == 1 else "", hero if not hero.is_empty() else "pas de héros", "Prêt" if entry["ready"] else "pas prêt"]
		_players_box.add_child(_make_label(line, TEXT_FONT_SIZE, TEXT_COLOR))
	for button: Node in _hero_row.get_children():
		(button as Button).set_pressed_no_signal(button.name == "Hero_" + my_spec)
	_ready_button.set_pressed_no_signal(my_ready)
	_ready_button.disabled = my_spec.is_empty()
	_mode_option.visible = _is_host
	_countdown_check.disabled = not _is_host
	_launch_button.visible = _is_host
	_launch_button.disabled = not state.can_start()
	_mode_label.visible = not _is_host
	_mode_label.text = "Mode : %s" % _mode_name(state.mode_id)
	_countdown_check.set_pressed_no_signal(state.countdown_enabled)
	if _mode_option.item_count == 0 and _config != null:
		for mode: Dictionary in _config.modes:
			_mode_option.add_item(str(mode["name"]))
			_mode_option.set_item_metadata(_mode_option.item_count - 1, str(mode["id"]))
	for i: int in _mode_option.item_count:
		if str(_mode_option.get_item_metadata(i)) == state.mode_id:
			_mode_option.select(i)


func _refresh_launched(state: LobbyState) -> void:
	for child: Node in _launched_box.get_children():
		_launched_box.remove_child(child)
		child.queue_free()
	_launched_box.add_child(_make_title("Partie lancée ! La suite arrive à l'étape 2"))
	_launched_box.add_child(_make_label("Mode : %s" % _mode_name(state.mode_id), TEXT_FONT_SIZE, TEXT_COLOR))
	for entry: Dictionary in state.players():
		_launched_box.add_child(_make_label("%s — %s" % [entry["name"], _spec_name(entry["spec_id"])], TEXT_FONT_SIZE, TEXT_COLOR))
	_launched_box.add_child(_make_button("Retour au menu", _on_back_to_menu_pressed))


func _spec_name(spec_id: String) -> String:
	for spec: SpecializationDef in _specs:
		if spec.id == spec_id:
			return spec.display_name
	return ""


func _mode_name(mode_id: String) -> String:
	if _config != null:
		for mode: Dictionary in _config.modes:
			if str(mode["id"]) == mode_id:
				return str(mode["name"])
	return mode_id


# --- session -------------------------------------------------------------------------------

func _start_session() -> void:
	_stop_session()
	_signaling = SignalingClient.new()
	add_child(_signaling)
	_session = CoopSession.new()
	add_child(_session)
	_session.setup(_config, _signaling, func() -> WebRTCPeerConnection: return WebRTCPeerConnection.new())
	_session.hosting.connect(_on_hosting)
	_session.room_joined.connect(_on_room_joined)
	_session.joined.connect(_on_joined)
	_session.player_connected.connect(_on_player_connected)
	_session.player_disconnected.connect(_on_player_disconnected)
	_session.ended.connect(_on_ended)


func _stop_session() -> void:
	if _session != null:
		_session.leave()
		_session.queue_free()
		_session = null
	if _signaling != null:
		_signaling.queue_free()
		_signaling = null
	multiplayer.multiplayer_peer = null
	_awaiting_first_state = false
	_code = ""


func _on_create_pressed() -> void:
	_message_label.text = ""
	_is_host = true
	_start_session()
	_waiting_label.text = WAITING_TEXT
	_show_view(View.WAITING)
	_session.host()


func _on_join_pressed() -> void:
	var code: String = RoomCode.normalize(_code_edit.text)
	if not RoomCode.is_valid(code, _config):
		_show_error(MSG_INVALID_CODE)
		return
	_message_label.text = ""
	_is_host = false
	_code = code
	_start_session()
	_waiting_label.text = WAITING_TEXT
	_show_view(View.WAITING)
	_session.join(code)


func _on_hosting(code: String) -> void:
	_code = code
	var mode_ids := PackedStringArray()
	for mode: Dictionary in _config.modes:
		mode_ids.append(str(mode["id"]))
	var spec_ids := PackedStringArray()
	for spec: SpecializationDef in _specs:
		spec_ids.append(spec.id)
	_sync.setup(LobbyState.new(_config.max_players, mode_ids), spec_ids)
	_sync.host_add_peer(1, _prefs.name)
	_show_view(View.LOBBY)
	_refresh_lobby(_sync.state)


func _on_room_joined(_code_joined: String) -> void:
	_waiting_label.text = GUEST_WAITING_TEXT


func _on_joined(code: String) -> void:
	_code = code
	_awaiting_first_state = true
	_show_view(View.WAITING)


func _on_player_connected(peer_id: int) -> void:
	if _is_host:
		_sync.host_add_peer(peer_id, "Joueur")


func _on_player_disconnected(peer_id: int) -> void:
	if _is_host:
		_sync.host_remove_peer(peer_id)


func _on_state_changed(state: LobbyState) -> void:
	if _awaiting_first_state:
		_awaiting_first_state = false
		_show_view(View.LOBBY)
		_sync.request_name(_prefs.name)
	if _view == View.LOBBY:
		_refresh_lobby(state)


func _on_launched(state: LobbyState) -> void:
	_refresh_launched(state)
	_show_view(View.LAUNCHED)


func _on_ended(message: String) -> void:
	_stop_session()
	_show_view(View.CHOICE)
	_show_error(message)


# --- player actions ------------------------------------------------------------------------

func _on_name_committed(text: String) -> void:
	var clean: String = LobbyState.clean_name(text)
	_name_edit.text = clean
	if clean == _prefs.name:
		return
	_prefs.name = clean
	_prefs.save()
	if _view == View.LOBBY:
		_sync.request_name(clean)


func _on_hero_pressed(spec_id: String) -> void:
	_sync.request_spec(spec_id)


func _on_ready_toggled() -> void:
	_sync.request_ready_flag(_ready_button.button_pressed)


func _on_mode_selected(index: int) -> void:
	_sync.host_set_mode(str(_mode_option.get_item_metadata(index)))


func _on_countdown_toggled(enabled: bool) -> void:
	_sync.host_set_countdown(enabled)


func _on_launch_pressed() -> void:
	if _sync.host_launch() and _signaling != null:
		_signaling.lock_room()


func _on_cancel_pressed() -> void:
	_stop_session()
	_message_label.text = ""
	_show_view(View.CHOICE)


func _on_back_pressed() -> void:
	visible = false
	closed.emit()


func _on_back_to_menu_pressed() -> void:
	_stop_session()
	_on_back_pressed()


# --- widgets -------------------------------------------------------------------------------

func _make_title(text: String) -> Label:
	var label: Label = _make_label(text, TITLE_FONT_SIZE, TEXT_COLOR)
	NeonFonts.style_label(label, NeonFonts.title())
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	return label


func _make_button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE  # Space starts waves: a focused button must not react to it.
	button.custom_minimum_size = BUTTON_SIZE
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override(&"font_size", BUTTON_FONT_SIZE)
	if on_pressed.is_valid():
		button.pressed.connect(on_pressed)
	return button
