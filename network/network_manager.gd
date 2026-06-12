extends Node
# NetworkManager.gd - 核心网络管理器 Autoload
# 基于 Godot 3.5 NetworkedMultiplayerENet (UDP)
# P2P 主机权威模型

const DEFAULT_PORT = 27015
const MAX_PLAYERS = 4
const NETWORK_TICK_RATE = 60

# 信号
signal server_created(port)
signal connected_to_server()
signal connection_failed(reason)
signal player_connected(peer_id, player_info)
signal player_disconnected(peer_id)
signal player_list_updated(players)
signal game_started()
signal game_ended()

# 玩家信息
var players = {}           # {peer_id: {name, character, ready}}
var local_player_id = 0
var is_host = false
var game_in_progress = false

func _ready():
	set_process(false)

# ---- 服务器（主机）----
func create_server(port: int = DEFAULT_PORT) -> int:
	var peer = NetworkedMultiplayerENet.new()
	peer.set_compression_mode(NetworkedMultiplayerENet.COMPRESS_ZSTD)
	var err = peer.create_server(port, MAX_PLAYERS)
	if err != OK:
		emit_signal("connection_failed", "无法创建服务器: 错误码 %d" % err)
		return err

	get_tree().network_peer = peer
	get_tree().connect("network_peer_connected", self, "_on_peer_connected")
	get_tree().connect("network_peer_disconnected", self, "_on_peer_disconnected")

	is_host = true
	local_player_id = get_tree().get_network_unique_id()
	players[local_player_id] = {"name": _get_steam_name(), "character": -1, "ready": false}

	emit_signal("server_created", port)
	emit_signal("player_list_updated", players)
	print("[NetworkManager] Server created on port %d, peer_id=%d" % [port, local_player_id])
	return OK

# ---- 客户端（加入）----
func join_game(address: String, port: int = DEFAULT_PORT) -> int:
	var peer = NetworkedMultiplayerENet.new()
	peer.set_compression_mode(NetworkedMultiplayerENet.COMPRESS_ZSTD)
	var err = peer.create_client(address, port)
	if err != OK:
		emit_signal("connection_failed", "无法连接到 %s:%d - 错误码 %d" % [address, port, err])
		return err

	get_tree().network_peer = peer
	get_tree().connect("network_peer_connected", self, "_on_peer_connected")
	get_tree().connect("network_peer_disconnected", self, "_on_peer_disconnected")
	get_tree().connect("connected_to_server", self, "_on_connected_ok")
	get_tree().connect("connection_failed", self, "_on_connection_failed")

	is_host = false
	print("[NetworkManager] Connecting to %s:%d ..." % [address, port])
	return OK

# ---- 断开连接 ----
func disconnect_from_game():
	if get_tree().has_network_peer():
		_rpc_end_game()
		get_tree().network_peer.close_connection()
		get_tree().network_peer = null

	for id in players.keys():
		if id != local_player_id:
			emit_signal("player_disconnected", id)

	players.clear()
	is_host = false
	game_in_progress = false
	emit_signal("game_ended")

# ---- 主机触发开始游戏 ----
func start_game():
	if not is_host:
		return
	game_in_progress = true
	rpc("_rpc_start_game")

# ---- RPC 回调 ----
func _on_peer_connected(peer_id: int):
	if not is_host:
		return
	print("[NetworkManager] Peer %d connected" % peer_id)
	players[peer_id] = {"name": "Player %d" % peer_id, "character": -1, "ready": false}
	emit_signal("player_connected", peer_id, players[peer_id])
	emit_signal("player_list_updated", players)

func _on_peer_disconnected(peer_id: int):
	print("[NetworkManager] Peer %d disconnected" % peer_id)
	players.erase(peer_id)
	emit_signal("player_disconnected", peer_id)
	emit_signal("player_list_updated", players)
	if game_in_progress:
		rpc("_rpc_player_left", peer_id)

func _on_connected_ok():
	local_player_id = get_tree().get_network_unique_id()
	emit_signal("connected_to_server")
	print("[NetworkManager] Connected, peer_id=%d" % local_player_id)
	rpc_id(1, "_rpc_register_player", _get_steam_name())

func _on_connection_failed():
	emit_signal("connection_failed", "连接服务器超时")
	get_tree().network_peer = null

# ---- 远程 RPC (主机接收) ----
remote func _rpc_register_player(player_name: String):
	var sender_id = get_tree().get_rpc_sender_id()
	if sender_id in players:
		players[sender_id]["name"] = player_name
		emit_signal("player_list_updated", players)
	rpc("_rpc_sync_players", players)

remote func _rpc_sync_players(player_data: Dictionary):
	players = player_data
	emit_signal("player_list_updated", players)

remote func _rpc_start_game():
	game_in_progress = true
	emit_signal("game_started")

remote func _rpc_end_game():
	game_in_progress = false
	emit_signal("game_ended")

remote func _rpc_player_left(peer_id: int):
	players.erase(peer_id)
	emit_signal("player_disconnected", peer_id)
	emit_signal("player_list_updated", players)

# ---- 辅助函数 ----
func _get_steam_name() -> String:
	# 尝试获取 Steam 昵称，失败则返回系统用户名
	if SteamGlobal and SteamGlobal.is_initialized():
		return Steam.getPersonaName()
	return OS.get_environment("USERNAME") if OS.get_name() == "Windows" else OS.get_environment("USER")

func get_player_count() -> int:
	return players.size()

func is_network_game() -> bool:
	return get_tree() != null and get_tree().has_network_peer()
