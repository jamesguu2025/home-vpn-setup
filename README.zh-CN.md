# home-vpn-setup

[English](README.md) | **简体中文**

一个面向零基础用户的 AI Agent Skill：一步步带你自建一条只属于自己和家人的家用线路（海外 VPS + Xray VLESS/REALITY + 免费客户端 Hiddify），并自带全链路网络体检、被墙检测与一键换伪装域名急救能力。

不用懂 Linux、不用记命令——把 Skill 装进你的 AI 工具里，直接说一句 **「帮我搭一个家用 VPN」** 或 **「我的 VPN 连不上了」**，AI 会按步骤手把手带你完成。

---

## 为什么做这个 Skill？

用过成品 VPN 或机场的人，大多踩过同样的坑：
- **大牌商业 VPN 太贵**：比如 Astrill 一年要 1000 多元，高峰期照样抽风。
- **机场风险高、IP 脏**：几百人共用一个出口 IP，打开 Google/ChatGPT 动不动弹验证、封号，还随时可能跑路。
- **想自建，但门槛太高**：其实租一台海外优化线路 VPS 自建，费用只要商业 VPN 的 1/3 左右，速度和 IP 干净度都好得多；但网上的教程动辄贴几十行 Linux 命令、手改 JSON、手配分流和 DNS，普通人根本看不明白。
- **最崩溃的是「突然连不上了」**：不知道是家里 WiFi 抽风、客户端设置错了、伪装域名失效了，还是服务器 IP 被墙了，只能干着急。

我把自己在真实家用环境里长期维护、踩坑、换 IP、排障沉淀下来的整套方案和自动化脚本，打包成了这个 AI Agent Skill——**所有敲命令、配服务器、做体检的活交给 AI，你只需要按提示做选择、点几下鼠标。**

---

## 解决了大家什么问题？

1. **零基础也能 15–20 分钟搭好**：AI 一次只带你走一小步，全程大白话，不用懂 Linux、不用改配置文件。
2. **选机不踩坑、不花冤枉钱**：买服务器前，AI 会先联网查最新价格、库存和折扣码，结合你家宽带（电信 / 联通 / 移动）列出不同价位档位的优缺点，避开晚高峰卡到打不开的普通线路。
3. **把真实踩过的坑一次绕开**：
   - 服务端锁定稳定兼容的 **Xray 25.12.8**，自动开启 **443 主通道 + 8443 备用通道 + BBR 加速 + 本机自测**，并记录 IPv6 应急通道；
   - 客户端统一用开源免费的 **Hiddify**（Mac / Windows / Android / iPhone），把中国区分流、DoH、仅 IPv4 远程 DNS、安卓防杀后台、Mac 断开重开生效等容易踩坑的必改项全部固化进引导。
4. **连不上时 20 秒查清原因，不再盲猜**：内置全链路体检（本机网络与 WiFi 抖动 + 多 VPN 冲突 + 本机 IPv6 能力 + Globalping 国内外多探针 + 服务器健康检查），直接告诉你是不是被墙、该切备用端口、该一键换伪装域名，还是该换 IP。
5. **守住隐私与安全底线**：付款、注册、输服务器 root 密码全部由你亲手完成，绝不经过 AI 对话；私钥和节点链接只留在你本机的 `~/.home-vpn/`（`600` 权限），不会打印到聊天记录里。

---

## 这套自建 VPN 的实际优势

- **网速快、晚高峰不卡**：走国内优化线路（CN2 GIA / 9929 / CMIN2）+ 服务端自动开启 **BBR 加速**，独享线路不和陌生人抢带宽，晚高峰看 **4K 视频**、开跨国会议、刷 AI 工具都很流畅。
- **稳定性强、自带多重兜底**：基于抗识别能力强的 **VLESS + XTLS-Vision + REALITY（纯 TCP）**，默认同时配好 **443 主通道 + 8443 备用通道 + IPv6 应急通道**；主通道波动时一键切换备用，不掉链子。
- **独享干净 IP，少风控**：只供自己和家人使用，告别共享机场几百人共用出口导致的 Google 频繁弹验证码、ChatGPT/Claude 触发风控等问题。
- **国内站直连不减速**：配好中国区分流，看 B 站、刷淘宝、用微信和没开 VPN 一样快。
- **性价比高**：同等稳定度下，费用通常只有大牌商业 VPN 的 **1/3 左右**，还能全家电脑、手机共用。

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
├── README.md                       # 英文版 README（默认）
├── README.zh-CN.md                 # 中文版 README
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
