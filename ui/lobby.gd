extends Control
# Lobby.gd - 联机大厅界面逻辑
# 负责：创建/加入游戏、显示玩家列表、角色选择、开始游戏

var network_manager_ref = null
var wave_sync_ref = null

onready var host_button = $VBoxContainer/HostButton
onready var join_button = $VBoxContainer/JoinButton
onready var ip_input = $VBoxContainer/IPInput
onready var port_input = $VBoxContainer/PortInput
onready var player_list = $VBoxContainer/PlayerList
onready var start_button = $VBoxContainer/StartButton
onready var status_label = $VBoxContainer/StatusLabel
onready var character_selector = $VBoxContainer/CharacterSelector
onready var difficulty_selector = $VBoxContainer/DifficultySelector
onready var chat_input = $VBoxContainer/ChatInput
onready var chat_log = $VBoxContainer/ChatLog

func _ready():
	_connect_signals()
	_update_ui_state()
	port_input.text = "27015"

	if SteamGlobal and SteamGlobal.is_initialized():
		_setup_steam_lobby()

func _connect_signals():
	if NetworkManager:
		NetworkManager.connect("server_created", self, "_on_server_created")
		NetworkManager.connect("connected_to_server", self, "_on_connected")
		NetworkManager.connect("connection_failed", self, "_on_connection_failed")
		NetworkManager.connect("player_list_updated", self, "_on_player_list_updated")
		NetworkManager.connect("game_started", self, "_on_game_started")

	host_button.connect("pressed", self, "_on_host_pressed")
	join_button.connect("pressed", self, "_on_join_pressed")
	start_button.connect("pressed", self, "_on_start_pressed")

func _setup_steam_lobby():
	# 初始化 Steam 大厅（好友邀请）
	Steam.connect("lobby_created", self, "_on_steam_lobby_created")
	Steam.connect("lobby_joined", self, "_on_steam_lobby_joined")
	Steam.connect("lobby_invite", self, "_on_steam_lobby_invite")

func _on_host_pressed():
	var port = int(port_input.text) if port_input.text.is_valid_integer() else 27015
	if NetworkManager:
		NetworkManager.create_server(port)
	status_label.text = "正在创建服务器..."

func _on_join_pressed():
	var ip = ip_input.text.strip_edges()
	var port = int(port_input.text) if port_input.text.is_valid_integer() else 27015

	if ip.empty():
		status_label.text = "请输入主机 IP 地址"
		return

	if NetworkManager:
		NetworkManager.join_game(ip, port)
	status_label.text = "正在连接 %s:%d ..." % [ip, port]

func _on_start_pressed():
	if NetworkManager and NetworkManager.is_host:
		# 同步难度和设置
		var difficulty = difficulty_selector.get_selected_id() if difficulty_selector else 0
		rpc("_rpc_game_settings", difficulty)
		NetworkManager.start_game()

remotesync func _rpc_game_settings(difficulty: int):
	# 应用主机选择的难度
	var game_data = _get_game_data()
	if game_data:
		game_data.difficulty = difficulty

func _on_server_created(port):
	status_label.text = "服务器已创建！端口: %d\n等待玩家加入..." % port
	_update_ui_state()

func _on_connected():
	status_label.text = "已连接到主机！"
	_update_ui_state()

func _on_connection_failed(reason):
	status_label.text = "连接失败: %s" % reason

func _on_player_list_updated(players: Dictionary):
	var text = "玩家列表 (%d/%d):\n" % [players.size(), 4]
	for id in players:
		var p = players[id]
		var marker = " [主机]" if id == 1 else ""
		var ready_mark = " ✓" if p.get("ready", false) else ""
		text += "  %s%s%s\n" % [p.get("name", "Unknown"), marker, ready_mark]
	player_list.text = text
	start_button.disabled = not (NetworkManager and NetworkManager.is_host and players.size() >= 1)

func _on_game_started():
	# 切换到游戏场景
	status_label.text = "游戏开始！"
	_transition_to_game()

func _update_ui_state():
	var is_hosting = NetworkManager and NetworkManager.is_host
	var is_client = NetworkManager and not NetworkManager.is_host

	host_button.visible = not is_hosting and not is_client
	join_button.visible = not is_hosting and not is_client
	ip_input.visible = not is_hosting and not is_client
	port_input.visible = not is_hosting and not is_client
	start_button.visible = is_hosting
	difficulty_selector.visible = is_hosting

# ---- Steam 大厅 ----
func _on_steam_lobby_created(lobby_id: int):
	status_label.text += "\nSteam 大厅已创建 (ID: %d)" % lobby_id
	# 可邀请好友
	if SteamFriends:
		SteamFriends.activateGameOverlayInviteDialog(lobby_id)

func _on_steam_lobby_joined(lobby_id: int):
	status_label.text += "\n已加入 Steam 大厅"

func _on_steam_lobby_invite(inviter_id: int, lobby_id: int):
	status_label.text += "\n收到来自 %d 的邀请" % inviter_id

# ---- 聊天 ----
func _on_chat_submitted(text: String):
	if text.strip_edges().empty():
		return
	rpc("_rpc_chat_message", NetworkManager.local_player_id, text)

remotesync func _rpc_chat_message(sender_id: int, message: String):
	var sender_name = "Unknown"
	if sender_id in NetworkManager.players:
		sender_name = NetworkManager.players[sender_id].get("name", "Player %d" % sender_id)
	chat_log.text += "[%s]: %s\n" % [sender_name, message]

# ---- 场景过度 ----
func _transition_to_game():
	# 隐藏大厅，开始游戏
	# 实际会 hook 原游戏的场景切换逻辑
	visible = false

func _get_game_data():
	for node in get_tree().get_nodes_in_group("game_data"):
		return node
	return null
