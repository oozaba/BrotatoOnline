extends Node
# EnemySync.gd - 敌人 AI/位置/生命同步
# 策略：主机权威 + 波次种子确定模拟
# 主机全权运行敌人 AI，客户端收到同步数据后插值渲染

class_name EnemySyncManager

const SYNC_INTERVAL = 1.0 / 20.0  # 20Hz 敌人同步（比玩家低，因为敌人数量多）
const FULL_STATE_SYNC_INTERVAL = 1.0  # 每 1 秒全量同步一次

var sync_timer = 0.0
var full_state_timer = 0.0

# 待同步的敌人生成/销毁事件队列
var spawn_queue = []
var despawn_queue = []

func _process(delta: float):
	if not NetworkManager or not NetworkManager.is_network_game():
		return
	if not NetworkManager.is_host:
		return  # 只有主机运行 AI 和同步

	sync_timer += delta
	if sync_timer >= SYNC_INTERVAL:
		sync_timer = 0.0
		_sync_enemy_states()

	full_state_timer += delta
	if full_state_timer >= FULL_STATE_SYNC_INTERVAL:
		full_state_timer = 0.0
		_sync_full_state()

	_process_events()

# ---- 波次种子同步 ----
func start_wave_with_seed(wave_number: int, seed_value: int, enemy_types: Array):
	"""
	主机调用：以确定性种子开始一波
	客户端收到后可以本地模拟敌人 AI
	"""
	if not NetworkManager.is_host:
		return
	rpc("_rpc_wave_seed", wave_number, seed_value, enemy_types)

puppet func _rpc_wave_seed(wave_number: int, seed_value: int, enemy_types: Array):
	# 客户端设置随机种子，本地模拟
	NetworkSync.seeded_random(seed_value)
	_get_enemy_spawner().start_wave(wave_number, enemy_types, seed_value)

# ---- 敌人状态增量同步 ----
func _sync_enemy_states():
	var enemies = _get_all_enemies()
	var state_data = []

	for enemy in enemies:
		if not is_instance_valid(enemy):
			continue
		var data = {
			"net_id": enemy.get_meta("net_id") if enemy.has_meta("net_id") else -1,
			"x": enemy.position.x, "y": enemy.position.y,
			"hp": enemy.get("hp") if enemy.get("hp") != null else -1,
			"target_x": enemy.get("target_position").x if enemy.get("target_position") != null else 0,
			"target_y": enemy.get("target_position").y if enemy.get("target_position") != null else 0
		}
		state_data.append(data)

	if state_data.size() > 0:
		rpc_unreliable("_rpc_enemy_states", state_data)

puppet func _rpc_enemy_states(state_data: Array):
	if NetworkManager.is_host:
		return  # 主机不需要处理自己的同步数据

	for data in state_data:
		var enemy = NetworkSync.get_object(data["net_id"])
		if not enemy or not is_instance_valid(enemy):
			continue
		var target_pos = Vector2(data["x"], data["y"])
		enemy.position = enemy.position.linear_interpolate(target_pos, 0.3)
		if data["hp"] >= 0:
			enemy.hp = data["hp"]

# ---- 全量状态同步（容错） ----
func _sync_full_state():
	var enemies = _get_all_enemies()
	var full_data = {
		"count": enemies.size(),
		"tick": NetworkSync.get_tick()
	}
	for i in range(enemies.size()):
		var enemy = enemies[i]
		if not is_instance_valid(enemy):
			continue
		full_data["e%d_p" % i] = [enemy.position.x, enemy.position.y]
		full_data["e%d_h" % i] = enemy.get("hp") if enemy.get("hp") != null else -1

	rpc_unreliable("_rpc_enemy_full_state", full_data)

puppet func _rpc_enemy_full_state(data: Dictionary):
	pass  # 客户端可选择使用全量数据做硬校验

# ---- 事件驱动：敌人生成/销毁 ----
func spawn_enemy(enemy_type: String, position: Vector2, seed_variant: int = 0):
	if not NetworkManager.is_host:
		return
	rpc("_rpc_spawn_enemy", enemy_type, position.x, position.y, seed_variant)

remotesync func _rpc_spawn_enemy(enemy_type: String, pos_x: float, pos_y: float, seed_variant: int):
	# remotesync：主机和客户端都执行
	var spawner = _get_enemy_spawner()
	if spawner:
		spawner.spawn_networked(enemy_type, Vector2(pos_x, pos_y), seed_variant)

func despawn_enemy(net_id: int):
	if not NetworkManager.is_host:
		return
	rpc("_rpc_despawn_enemy", net_id)

puppet func _rpc_despawn_enemy(net_id: int):
	var enemy = NetworkSync.get_object(net_id)
	if enemy and is_instance_valid(enemy):
		enemy.queue_free()
	NetworkSync.unregister_object(net_id)

func _process_events():
	# 处理积压的生成/销毁事件
	for evt in spawn_queue:
		_rpc_spawn_enemy(evt["type"], evt["x"], evt["y"], evt.get("seed", 0))
	spawn_queue.clear()

	for net_id in despawn_queue:
		_rpc_despawn_enemy(net_id)
	despawn_queue.clear()

# ---- 辅助：获取敌人管理器 ----
func _get_all_enemies() -> Array:
	var enemies = []
	var root = get_tree().get_root()
	_find_enemies_recursive(root, enemies)
	return enemies

func _find_enemies_recursive(node: Node, result: Array):
	for child in node.get_children():
		if "enemy" in child.name.to_lower() or child.is_in_group("enemies"):
			result.append(child)
		_find_enemies_recursive(child, result)

func _get_enemy_spawner():
	# 找到游戏的敌人生成器
	var tree = get_tree()
	for node in tree.get_nodes_in_group("enemy_spawner"):
		return node
	return null
