extends Node
# PlayerSync.gd - 玩家位置/状态/输入同步
# 挂载到游戏中的每个玩家节点上
# 策略：不可靠 RPC 高频发送位置 (60Hz) + 插值平滑

class_name PlayerSyncNode

const SYNC_INTERVAL = 1.0 / 60.0  # 60Hz 同步
const INPUT_BUFFER_SIZE = 3        # 输入缓冲帧数

var network_id = 0
var peer_id = 0
var is_local = false
var is_authority = false

# 位置插值
var position_interpolator = preload("res://mods-unpacked/YourName-BrotatoOnline/network/network_sync.gd").new().Interpolator.new()
var velocity_interpolator = preload("res://mods-unpacked/YourName-BrotatoOnline/network/network_sync.gd").new().Interpolator.new()

# 输入缓冲（用于延迟补偿）
var input_buffer = []

# 上次同步的位置（减少冗余数据）
var last_synced_position = Vector2.ZERO
var last_synced_velocity = Vector2.ZERO
var position_threshold = 1.0  # 移动超过 1 像素才发送

# 玩家状态
var hp = 100
var max_hp = 100
var alive = true

var sync_timer = 0.0

func setup(p_peer_id: int, p_is_local: bool):
	peer_id = p_peer_id
	is_local = p_is_local
	is_authority = (p_peer_id == 1)  # 主机为权威方

func _process(delta: float):
	if not NetworkManager or not NetworkManager.is_network_game():
		return

	# 本地玩家：发送输入/位置
	if is_local:
		_process_local(delta)
	# 远程玩家：应用插值
	else:
		_process_remote(delta)

func _process_local(delta: float):
	sync_timer += delta
	if sync_timer >= SYNC_INTERVAL:
		sync_timer = 0.0
		_send_player_state()

func _process_remote(delta: float):
	# 应用平滑插值
	var parent_node = get_parent()
	if parent_node and position_interpolator.target_value != null:
		parent_node.position = position_interpolator.update(delta)

func _send_player_state():
	var parent = get_parent()
	if not parent:
		return

	var pos = parent.position
	var vel = _get_velocity(parent)

	# 只有变化超过阈值才发送（按需发送减少流量）
	if pos.distance_to(last_synced_position) < position_threshold and vel == last_synced_velocity:
		return

	last_synced_position = pos
	last_synced_velocity = vel

	# 不可靠 RPC：高频位置更新
	var data = {
		"pos_x": pos.x, "pos_y": pos.y,
		"vel_x": vel.x, "vel_y": vel.y,
		"tick": NetworkSync.get_tick(),
		"hp": hp,
		"alive": alive
	}
	rpc_unreliable("_rpc_player_state", data)

func _get_velocity(parent: Node) -> Vector2:
	if parent.has_method("get_velocity"):
		return parent.get_velocity()
	if parent.get("velocity") != null:
		return parent.velocity
	return Vector2.ZERO

# ---- 远程 RPC ----
puppet func _rpc_player_state(data: Dictionary):
	if is_local:
		return  # 不处理自己的状态
	var pos = Vector2(data["pos_x"], data["pos_y"])
	var vel = Vector2(data["vel_x"], data["vel_y"])
	position_interpolator.set_target(pos)
	velocity_interpolator.set_target(vel)

	var parent = get_parent()
	if parent:
		parent.position = pos
		if parent.get("velocity") != null:
			parent.velocity = vel

	# 同步血量
	if "hp" in data:
		hp = data["hp"]
	if "alive" in data:
		alive = data["alive"]

# ---- 伤害同步 (主机权威) ----
func take_damage(amount: int, source_peer_id: int = 0):
	if not is_authority:
		rpc_id(1, "_rpc_request_damage", peer_id, amount, source_peer_id)
		return
	_apply_damage(amount)
	rpc("_rpc_damage_dealt", peer_id, amount, hp)

func _apply_damage(amount: int):
	hp = max(0, hp - amount)
	if hp <= 0:
		alive = false

master func _rpc_request_damage(target_id: int, amount: int, source_id: int):
	# 主机验证并广播
	var target = NetworkSync.get_object(target_id)
	if target:
		target.take_damage(amount, source_id)

puppet func _rpc_damage_dealt(target_id: int, amount: int, new_hp: int):
	if peer_id == target_id:
		hp = new_hp
		if hp <= 0:
			alive = false

# ---- 复活同步 ----
func revive():
	if not is_authority:
		rpc_id(1, "_rpc_request_revive", peer_id)
		return
	alive = true
	hp = max_hp
	rpc("_rpc_player_revived", peer_id, hp)

puppet func _rpc_player_revived(target_id: int, new_hp: int):
	if peer_id == target_id:
		alive = true
		hp = new_hp
