# BrotatoOnline - 土豆兄弟 P2P 在线联机 Mod

真正的 P2P 在线多人联机 Mod，基于 UDP/ENet 网络传输，大幅降低延迟。

## 为什么不用 Steam 远程畅玩？

| 方案 | 延迟 | 原因 |
|------|------|------|
| Steam 远程畅玩 | 50-100ms+ | 视频流编码/解码 + 网络传输 |
| **BrotatoOnline** | **5-20ms** (同城) | 只传输游戏状态数据 |

## 特性

- P2P 主机权威模型，主机运行游戏逻辑
- ENet UDP 网络传输，60Hz 同步频率
- 客户端预测 + 实体插值 + 延迟补偿
- 支持最多 4 名玩家
- Steam 好友邀请集成
- 与其他 Mod 兼容（Godot Mod Loader 生态）

## 安装

1. 安装 [Godot Mod Loader](https://github.com/GodotModding/godot-mod-loader)
2. 下载本 Mod 的 `.zip` 包
3. 放入 Brotato 的 `mods/` 目录
4. 启动游戏

## 使用方法

### 主机（房主）
1. 进入游戏主菜单 → 点击 "联机游戏"
2. 点击 "创建主机"
3. 将 IP 地址告诉好友，或通过 Steam 好友直接邀请
4. 等待好友加入后，选择难度，点击 "开始游戏"

### 客户端（加入者）
1. 进入游戏主菜单 → 点击 "联机游戏"
2. 输入主机的 IP 地址和端口
3. 点击 "加入游戏"
4. 等待主机开始游戏

## 端口转发

如果你在路由器后面，需要在路由器上转发端口 `27015` (UDP) 到你的电脑。

## 开发

本 Mod 基于 Godot 3.5.2 和 Godot Mod Loader v6.x 开发。

```
BrotatoOnline/
├── mod_main.gd              # Mod 入口
├── mod_manifest.json        # Mod 元数据
├── network/
│   ├── network_manager.gd   # 网络核心 (ENet UDP)
│   ├── network_sync.gd      # 同步工具 (插值/时钟/统计)
│   ├── player_sync.gd       # 玩家状态同步
│   ├── enemy_sync.gd        # 敌人 AI 同步
│   └── wave_sync.gd         # 波次/道具同步
└── ui/
    ├── lobby.gd / lobby.tscn    # 联机大厅
    └── in_game_hud.gd           # 游戏内网络 HUD
```

## 技术架构

- **网络模型**: P2P 主机权威 (Host-Authoritative)
- **传输协议**: ENet (UDP) via Godot `NetworkedMultiplayerENet`
- **同步频率**: 
  - 玩家: 60Hz (不可靠 RPC)  
  - 敌人: 20Hz (不可靠 RPC)
  - 事件: 即时 (可靠 RPC)
- **延迟补偿**: 客户端预测 + 实体插值 + 输入缓冲

## 许可证

MIT License
