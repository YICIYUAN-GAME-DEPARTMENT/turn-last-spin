# TURN: Last Spin

Godot **4.7.1** / GDScript / Windows / Compatibility。

当前集成版：**PR #2 的完整对局 UI、经典/贪婪模式、货币和特殊牌 + PR #1 的 Dedicated Server / WebSocket / WSS / 60 秒重连**。客户端与专服共用项目；网络协议 **v5**（提交时由专服验证并保存完整行动），客户端和专服须使用同一协议版本。

## 启动方式

### 本地试玩（不联网）

打开工程按 **F5**，在启动菜单选择「本地游戏 → 经典模式/贪婪模式」。也可以用 **F6** 运行 `scenes/local_test.tscn`。本地自动玩家与联网对局共用 `MatchSession`、`GameRules` 和 `Economy`；可以调整玩家人数与初始生命。出牌时采用草图牌桌和扇形手牌，转盘转动时镜头升到正俯视，结束后回到出牌视角。

点击左下角的商店盒子查看三种特殊牌，悬停看说明。可调整每个槽的购买数量，点击对应的购买按钮，右键或左下角按钮返回。筹码是原金币钱包的界面表现，继续使用 r 单位。联网一次购买多张需要支持批量订单的专服。


玩家锁定后，轮盘上的人物旁显示勾号。结算转动前统一公开实际打出的牌。

打开 `scenes/ui/match_view.tscn`，在 MatchView 的检查器展开 `Presentation Timing`，可调整 `Turn Intro Seconds`（开场显示时长，默认 1 秒）与 `Wheel Stop Hold`（停盘时长）。专服也使用同一资源安排开场和发牌。

### 本地专服联机

在一个终端启动服务器：

```powershell
godot --headless --path . -- --turn-server --turn-port=24680
```

不配置证书时仅监听 **127.0.0.1 TCP**，只能本机测试。再启动两份客户端，点击「在线游戏」。客户端会按 `project.godot` 的 `turn/network/server_address` 自动拨号（仓库默认是公网 WSS 地址）；本机测试若连不上会自动回退到地址输入框，填 `127.0.0.1:24680` 后点「连接专服」重试。连接后：

1. 一人点「创建房间」，把显示的 **6 位房间码**发给其他人。
2. 其他人在房间码输入框内填码并点击「加入房间」。
3. 房主设置经典/贪婪模式及经典模式的初始生命；全员点「准备」，房主点「房主开始」。
4. 进入轮盘，点击 +1、−1 或特殊牌出牌，也可以 PASS。15 秒内由专服校验并锁定行动，所有在线玩家提交完即可提前统一结算；未提交者按 PASS 处理。无需玩家再次发送揭晓消息。
5. 结算后自动下一轮；终局由房主请求返回大厅。

### 公网 WSS

专服需配置 TLS 证书与私钥，并将 TCP 24680 开放给客户端：

```bash
godot --headless --path . -- --turn-server --turn-port=24680 --turn-wss-cert=/path/cert.pem --turn-wss-key=/path/key.pem
```

客户端地址与端口由 `project.godot` 的 `turn/network/server_address`、`turn/network/server_port` 配置（地址填 `wss://域名或证书匹配的IP:24680`），并由 Godot/TLS 校验证书。**选择「在线游戏」后会自动连接**，无需手动点连接；连接失败会回退到地址输入框，可改填 `127.0.0.1` 后点「连接专服」重试。

已有的阿里云部署来自 PR #1 的协议 v2。**升级到本集成版之前，须先部署 v5 服务端和游戏逻辑，再使用 v5 客户端；本地验证不代表新版已部署云端。**运维步骤参考 [专服交接](docs/05-engineering/07-dedicated-server-handoff.md)。

## 玩法和资源

- 每名活跃玩家每轮获得一张 +1 和一张 −1。回合结束自动弃置未使用的普通牌，道具继续保留。
- **经典模式**命中扣除生命，归零后淘汰，最后一名存活玩家获胜。
- **贪婪模式**命中清零。每轮未被命中且未用防御卡的玩家都有避险收入。第 1～4、5～8、9 轮及以后分别给 **25/50/75r**，双人局给 **50/75/100r**。符合条件的出牌者额外获得位移奖励。
- 被清零的筹码和每张道具实付价的一半（向下取整）进入公共奖池。奖池优先平分给符合条件的出牌者，无符合条件的出牌者则平分给其他符合条件的玩家，余数按座次分发。当轮无人可领时累计到下一轮。
- 任一玩家结算后达到 **1000r** 即终局，所有人按筹码余额从高到低排名，同额按座次。
- **经济：** 默认初始 **50r**，经典模式的防御/变化/超级卡价格分别为 **100/100/500r**；贪婪模式初始半价 **50/50/250r**。每位玩家每种卡分别累计购买次数，每买一张，下张乘 1.5，计价向上取整。
- **特殊牌：** 防御卡在命中时保护生命或筹码，使用者本轮无筹码收益。变化卡在行动阶段自选位移。有玩家持有超级卡时，基础位移公开后开启 **5 秒**窗口。持卡者可选择 +1、−1 或不动，只有选择移动才消耗卡牌。倒计时结束后自动结算。购买后的库存是服务端私有状态，其他玩家看到暗牌数量和公开余额；余额变动可能暴露购买的卡牌类型，这一点属于当前玩法信息边界。
- **奖励：** 由 `scripts/core/economy.gd` 统一计算，规则参数在 `economy_settings.gd` 中定义。在 Godot 检查器打开 `ui/economy_settings.tres`，展开结算时长可调整 `Settlement Seconds`（默认 7 秒）和 `Super Window Seconds`（默认 5 秒）。两种模式共用该资源，联机由专服计时。
- **断线：** 服务器将玩家身份与 WebSocket 连接分离，保留约 **60 秒**恢复窗口；已收到服务端锁定 ACK 的行动保存在专服，即使玩家断线仍参与本轮结算；未提交的掉线玩家按 PASS 处理。运行中短暂断线可恢复当前玩家 ID、公开状态、私人钱包和锁定状态。尚未实现客户端完全退出再启动的持久凭证恢复。

## 代码职责

| 路径 | 职责 |
| --- | --- |
| `scripts/core/game_rules.gd`, `economy.gd` | 纯规则、发牌、位移、奖励、货币和库存 |
| `scripts/network/net_bridge.gd` | **唯一 WebSocket / WSS RPC 入口**、TLS、连接和消息收发 |
| `scripts/network/action_commit.gd` | SHA-256 行动内容校验（专服接收并保存完整行动后才 ACK） |
| `scripts/server/server_main.gd` | 专服监听、协议版本、接入限制和分发 |
| `scripts/server/player_session_manager.gd` | 会话令牌、身份绑定和过期清理 |
| `scripts/server/room_manager.gd` | 房间码、成员、权限、模式选择、对局生命周期 |
| `scripts/server/match_session.gd` | **唯一权威对局状态**：计时、行动校验与锁定、购买、结算及快照；本地模式复用该实现 |
| `scripts/session/game_session.gd` | 客户端状态、动作提交、重连与本地测试协调 |
| `scripts/ui/main.gd`, `scenes/ui/match_view.tscn` | 启动菜单、联机大厅、共用轮盘 UI |

## 验证

在项目目录执行（`godot` 替换为 Godot 4.7.1 console 程序）：

```powershell
godot --headless --path . --script res://tests/rules_smoke.gd
godot --headless --path . --script res://tests/lives_smoke.gd
godot --headless --path . --script res://tests/economy_smoke.gd
godot --headless --path . --script res://tests/greed_smoke.gd
godot --headless --path . --script res://tests/local_session_smoke.gd
godot --headless --path . --script res://tests/disconnect_settlement_smoke.gd
godot --path . --script res://tests/sketch_match_smoke.gd
```

网络测试先启动上述本地专服，再在两个终端运行：

```powershell
# 房主：会打印 TURN_SMOKE_ROOM=XXXXXX
godot --headless --path . --script res://tests/network_smoke.gd -- --turn-port=24680

# 客人：将房间码替换为第一条命令输出
godot --headless --path . --script res://tests/network_smoke.gd -- --turn-port=24680 --turn-room=XXXXXX
```

贪婪模式购买与使用变化卡的联网回归：房主额外传入 `--turn-mode=2 --turn-rounds=1 --turn-test-special`，客人传入 `--turn-rounds=1`。断线恢复回归改用 `tests/network_upgrade_smoke.gd`，同样以 `--turn-room` 指定客人房间码。测试应显示 `TURN_SMOKE_FINAL`、`TURN_SMOKE_SPECIAL_OK` 或 `TURN_UPGRADE_RESUME_OK`。

## 当前边界

已在同一台 Windows 设备上完成**独立 WS 专服 + 两客户端**的经典整局、贪婪模式特殊牌、承诺锁定、重连恢复与本地经典/贪婪回归。**尚未对本次集成后的 v5 新版本执行阿里云 WSS 双设备异网验收**，也未完成高并发压力测试、正式美术资源及退出客户端后重登恢复。历史 PR #1 的公网验证不可直接代替新协议验收。
