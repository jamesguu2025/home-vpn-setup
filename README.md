# home-vpn-setup

一个面向零基础用户的 AI Agent Skill：一步步带你自建一条只属于自己和家人的家用线路（海外 VPS + Xray VLESS/REALITY + 免费客户端 Hiddify），并自带全链路网络体检、被墙检测与一键换伪装域名急救能力。

不用懂 Linux、不用记命令——把 Skill 装进你的 AI 工具里，直接说一句 **「帮我搭一个家用 VPN」** 或 **「我的 VPN 连不上了」**，AI 会按步骤手把手带你完成。

---

## 为什么用这个 Skill？

- **零基础友好**：一次只走一小步，少用技术黑话，包含买服务器、装客户端、避坑设置和手机扫码的完整引导。
- **自带选机对比**：支持联网实时查询多档价位（DMIT / 咸鱼云 / 搬瓦工）的库存、最新价格与折扣码，结合你的宽带运营商给出推荐。
- **开箱即用的双通道架构**：自动部署 **Xray 25.12.8**（避开已知客户端握手不兼容版本），同时开启 **443 主通道 + 8443 备用通道 + BBR 加速 + 本机 loopback 自测**，并自动记录 IPv6 应急通道。
- **全链路一键体检与被墙诊断**：`vpn.sh check` / `vpn.sh diagnose` 自动检查本机网络与 WiFi 抖动、多 VPN 冲突、本机 IPv6 能力、Globalping 国内外多探针（判断单端口被封 / TCP 被墙 / IP 全断 / 服务器本身故障）、SSH 服务状态与服务器出口，给出明确的【观测事实】与【操作建议】。
- **免费全平台客户端**：统一引导使用开源免费的 **Hiddify**（Mac / Windows / Android / iPhone），并把真实踩坑总结成的必改设置（中国区路由、DoH、仅 IPv4 远程 DNS、安卓电池优化、Mac 断开重开等）固化到流程里。
- **安全边界清晰**：
  - 付款、注册账号、输入服务器 root 密码均由你本人完成，绝不经过 AI 对话。
  - SSH 私钥、节点链接只保存在你本机的 `~/.home-vpn/`（`600` 权限），`vpn.sh link` 在 AI 调用时只会静默复制到剪贴板，不会打印到聊天记录里。

---

## 快速安装

支持所有兼容 `SKILL.md` 的桌面端 AI 工具（如 **Claude Code**、**Claude Desktop（Code 标签页）**、**Antigravity**、**Cursor** 等，需具备本地命令行执行能力）。

### 方式一：下载 `.skill` 安装包（最适合新手）

直接前往右侧 **[Releases](https://github.com/jamesguu2025/home-vpn-setup/releases)** 页面下载最新的 `home-vpn-setup.skill`（或本仓库 [`dist/home-vpn-setup.skill`](dist/home-vpn-setup.skill)），在支持的 AI 工具中直接导入即可。

### 方式二：命令行一键安装

```bash
# 安装到 ~/.agents/skills/（Antigravity / 通用）
git clone https://github.com/jamesguu2025/home-vpn-setup.git ~/.agents/skills/home-vpn-setup

# 或安装到 Claude Code
git clone https://github.com/jamesguu2025/home-vpn-setup.git ~/.claude/skills/home-vpn-setup
```

---

## 使用方式

装好之后，直接在对话里用大白话触发即可：

- **首次搭建**：`帮我从头搭一条自己的家用 VPN`
- **故障排查 / 被墙检测**：`我的 VPN 连不上了，帮我测一下是不是被墙了`
- **给新设备导节点**：`帮我给新手机导入 VPN 节点`
- **换 IP 后更新**：`服务器换了新 IP，帮我更新一下`

### 内置脚本命令速查（`scripts/vpn.sh`）

| 命令 | 作用 |
|---|---|
| `vpn.sh init` | 生成本机专用 SSH 钥匙并复制公钥到剪贴板 |
| `vpn.sh authorize <IP>` | 在你自己的终端里用 root 密码安装公钥 |
| `vpn.sh deploy <IP> [--new]` | 一键部署 443 主通道 + 8443 备用通道 + BBR + 本机自测 |
| `vpn.sh check` / `vpn.sh diagnose` | 全链路体检（本机网络 + Globalping 国内外探针 + 服务器健康检查 + 结论建议） |
| `vpn.sh doctor` | 伪装域名失效时自动测速并更换可用域名 |
| `vpn.sh update <新IP>` | 服务器未重装、仅更换 IP 时同步更新配置和链接 |
| `vpn.sh link [main\|backup\|ipv6]` | 获取节点链接（终端内显示二维码，AI 环境下静默复制到剪贴板） |
| `vpn.sh status` | 查看服务器 Xray 运行状态与负载 |

---

## 仓库结构

```text
.
├── SKILL.md                        # Skill 主流程与零基础引导规范
├── references/
│   ├── buy-vps.md                  # 买服务器指南（实时查价、三档对比与下单步骤）
│   ├── clients.md                  # Hiddify 全平台安装、导入与必改设置
│   └── troubleshooting.md          # 按体检结论对号入座的排障手册
├── scripts/
│   └── vpn.sh                      # 部署、体检、急救一体化脚本
└── dist/
    └── home-vpn-setup.skill        # 打包好的 .skill 文件
```

---

## 说明与免责声明

- 本项目仅供个人及家庭合法合规学习、技术研究与自用维护，请勿用于公开分享、转卖或违反当地法律法规及服务商条款的用途。
- `references/buy-vps.md` 中的部分 VPS 服务商链接包含作者的推荐返佣参数（Affiliate），不会增加你的任何购买费用；如果你觉得这个 Skill 帮到了你，欢迎点个 **Star** 或通过推荐链接支持维护。

## License

[MIT](LICENSE)
