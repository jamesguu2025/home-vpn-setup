# home-vpn-setup

**English** | [简体中文](README.zh-CN.md)

A beginner-friendly AI Agent Skill that walks you step by step through self-hosting a private home VPN (overseas VPS + Xray VLESS/REALITY + free Hiddify client), complete with full-stack network diagnostics, GFW block detection, and one-click recovery.

No Linux experience or command memorization required—install the skill into your AI assistant and simply say **"Help me set up a home VPN"** or **"My VPN stopped working"**.

---

## Why I Built This Skill

Anyone who has used commercial VPNs or shared proxy providers runs into the same pain points:
- **Commercial VPNs are expensive**: Services like Astrill cost \$150–\$180/year and still struggle during evening peak hours.
- **Shared proxy services ("airports") have dirty IPs and shutdown risk**: Hundreds of users share the same exit IP, triggering constant CAPTCHAs or account bans on Google/ChatGPT, and providers can disappear overnight.
- **Self-hosting is cheaper and cleaner, but intimidating**: Renting an optimized-route VPS costs roughly 1/3 of a commercial VPN with a dedicated IP, yet online tutorials throw dozens of Linux commands, raw Xray JSON configs, and DNS/routing tweaks at you.
- **Troubleshooting is a black box**: When a connection suddenly drops, it's hard to tell whether it's local WiFi jitter, a client misconfiguration, a broken REALITY masquerade domain, or a blocked server IP.

I packaged my real-world setup, hard-won troubleshooting lessons, and automation scripts into this AI Agent Skill—**your AI handles all the terminal work and diagnostics while you only make simple choices and clicks.**

---

## What Problems It Solves

1. **Zero-code setup in 15–20 minutes**: Your AI guides you one small step at a time in plain language—no Linux or manual JSON editing required.
2. **Smarter VPS selection**: Before you buy, the AI checks live stock, real-time pricing, and active promo codes across three vetted China-optimized VPS tiers (DMIT, SaltyFish, BandwagonHost) and compares pros and cons based on your home ISP.
3. **Avoids real-world pitfalls out of the box**:
   - Pins **Xray 25.12.8** (avoiding known client handshake regressions), automatically configures **dual TCP channels (443 primary + 8443 backup) + BBR + loopback self-test**, and records an **IPv6 emergency channel**.
   - Uses the free, open-source **Hiddify** client (macOS / Windows / Android / iOS) with battle-tested routing, DoH, IPv4-only remote DNS, Android battery optimization, and macOS restart steps built right in.
4. **20-second full-stack diagnostics when the VPN breaks**: Built-in `vpn.sh check` / `vpn.sh diagnose` tests local WiFi/gateway jitter, multi-VPN conflicts, local IPv6 capability, Globalping multi-region probes (US vs. CN ICMP/TCP 443/TCP 8443/IPv6), and SSH server health—separating observed facts from actionable next steps.
5. **Strict privacy & security boundaries**: Payments, account sign-up, and server root passwords are handled exclusively by you outside the chat. SSH private keys and node links stay locally in `~/.home-vpn/` (`chmod 600`) and are never printed into AI chat logs.

---

## Key Advantages of This Self-Hosted Setup

- **Fast speeds even at peak hours**: China-optimized routes (CN2 GIA / 9929 / CMIN2) paired with **TCP BBR** enabled automatically—no fighting strangers for bandwidth, smooth **4K streaming**, video calls, and AI tools even during evening peak hours.
- **High stability with built-in redundancy**: Uses **VLESS + XTLS-Vision + REALITY (TCP)** with **443 primary + 8443 backup + IPv6 emergency** channels configured out of the box—switch to backup in one click if a port ever gets interfered with.
- **Dedicated clean IP**: Shared only with your household, drastically cutting down Google CAPTCHAs and ChatGPT/Claude risk flags caused by crowded shared proxies.
- **Zero slowdown on domestic sites**: Smart split-tunneling sends local traffic directly without detouring overseas.
- **Cost-effective**: Typically ~1/3 the annual cost of major commercial VPNs while covering all your family's computers and phones.

---

## Quick Install

Works with any desktop AI tool that supports `SKILL.md` and local command execution (e.g., **Claude Code**, **Claude Desktop (Code tab)**, **Antigravity**, **Cursor**).

### Option 1: Download the `.skill` Package (Easiest)

Download the latest `home-vpn-setup.skill` from **[Releases](https://github.com/jamesguu2025/home-vpn-setup/releases)** (or [`dist/home-vpn-setup.skill`](dist/home-vpn-setup.skill)) and import it into your AI tool.

### Option 2: Install via Git

```bash
# For Antigravity / general ~/.agents/skills
git clone https://github.com/jamesguu2025/home-vpn-setup.git ~/.agents/skills/home-vpn-setup

# Or for Claude Code
git clone https://github.com/jamesguu2025/home-vpn-setup.git ~/.claude/skills/home-vpn-setup
```

---

## How to Use

Once installed, trigger it naturally in chat:

- **First-time setup**: `Help me set up a private home VPN from scratch`
- **Diagnostics / block check**: `My VPN isn't working—check if the IP is blocked`
- **Add a new device**: `Help me import my VPN node onto my new phone`
- **After changing server IP**: `My server IP changed, please update it`

### Built-in CLI Reference (`scripts/vpn.sh`)

| Command | Description |
|---|---|
| `vpn.sh init` | Generate a dedicated SSH keypair and copy the public key to clipboard |
| `vpn.sh authorize <IP>` | Install the public key via root password in your own terminal |
| `vpn.sh deploy <IP> [--new]` | Deploy 443 primary + 8443 backup channels + BBR + loopback self-test |
| `vpn.sh check` / `vpn.sh diagnose` | Full-stack diagnostics (local net + Globalping US/CN probes + server health) |
| `vpn.sh doctor` | Automatically test and swap a broken REALITY masquerade domain |
| `vpn.sh update <NewIP>` | Update local config and node links after a VPS IP change |
| `vpn.sh link [main\|backup\|ipv6]` | Get node links (QR code in terminal; silent clipboard copy in AI sessions) |
| `vpn.sh status` | Check remote Xray service status and server load |

---

## Repository Structure

```text
.
├── README.md                       # English README (default)
├── README.zh-CN.md                 # Chinese README
├── SKILL.md                        # Main skill workflow & beginner guidance
├── references/
│   ├── buy-vps.md                  # VPS selection guide (live pricing & 3 tiers)
│   ├── clients.md                  # Hiddify setup & required settings
│   └── troubleshooting.md          # Diagnostic verdict troubleshooting guide
├── scripts/
│   └── vpn.sh                      # All-in-one deployment & diagnostic script
└── dist/
    └── home-vpn-setup.skill        # Packaged .skill archive
```

---

## Disclaimer

- For personal and family technical study and self-hosted maintenance only. Please comply with local laws and your VPS provider's Terms of Service.
- Some VPS links in `references/buy-vps.md` include author affiliate parameters at no extra cost to you. If this skill saved you time, feel free to leave a **Star**!

## License

[MIT](LICENSE)
