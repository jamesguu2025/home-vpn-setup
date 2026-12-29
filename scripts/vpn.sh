#!/usr/bin/env bash
#
# vpn.sh —— 自建 VLESS + REALITY 的部署与维护工具
#
#   init                生成本机专用的 SSH 钥匙
#   authorize <IP>      用服务器 root 密码把钥匙装上去（必须自己在终端跑）
#   deploy <IP> [--new] 首次部署；--new 表示重置全部凭据
#   update <新IP>       服务器没重装、只是换了 IP
#   check | diagnose    全面体检：本机网络 + VPN冲突 + IPv6能力 + 探针 + 服务器健康
#   status              查看服务器运行状态
#   doctor              自动更换失效的伪装域名
#   link [main|backup|ipv6]  取导入链接
#
# 所有凭据只存放在 ~/.home-vpn/（权限 600），不在 skill 目录里。

set -u

STATE_DIR="${HOME_VPN_DIR:-$HOME/.home-vpn}"
KEY="$STATE_DIR/id_ed25519"
ENV_FILE="$STATE_DIR/server.env"
LINK_FILE="$STATE_DIR/links.txt"
KNOWN="$STATE_DIR/known_hosts"
GP_API="https://api.globalping.io/v1/measurements"

# 候选伪装域名。不要加 www.microsoft.com：它的 TLS 行为已与 REALITY 不兼容。
CANDIDATES="www.bing.com www.yahoo.com addons.mozilla.org www.apple.com www.amazon.com www.nvidia.com"

SERVER_IP="" IPV6="" UUID="" PRIV="" PUB="" SID="" SNI="www.bing.com" PORT=443
UUID2="" PRIV2="" PUB2="" SID2="" SNI2="www.apple.com" PORT2=8443

info() { printf '\033[0;32m[完成]\033[0m %s\n' "$1"; }
warn() { printf '\033[1;33m[注意]\033[0m %s\n' "$1"; }
err()  { printf '\033[0;31m[失败]\033[0m %s\n' "$1" >&2; }
die()  { err "$1"; exit 1; }

valid_ipv4() {
    [[ "$1" =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]] || return 1
    local i
    for i in 1 2 3 4; do (( 10#${BASH_REMATCH[i]} <= 255 )) || return 1; done
}

ensure_state_dir() { mkdir -p "$STATE_DIR" && chmod 700 "$STATE_DIR"; }
require_key() { [[ -f "$KEY" ]] || die "还没有 SSH 钥匙，请先运行 init"; chmod 600 "$KEY" 2>/dev/null; }

load_state() {
    [[ -f "$ENV_FILE" ]] || die "没有找到部署记录 $ENV_FILE，请先运行 deploy <服务器IP>"
    # shellcheck disable=SC1090
    . "$ENV_FILE"
}

save_state() {
    ensure_state_dir
    ( umask 077
      { for v in SERVER_IP IPV6 UUID PRIV PUB SID SNI PORT UUID2 PRIV2 PUB2 SID2 SNI2 PORT2; do
            printf "%s='%s'\n" "$v" "${!v}"
        done; } > "$ENV_FILE" )
    chmod 600 "$ENV_FILE"
}

remote() {
    ssh -i "$KEY" -o IdentitiesOnly=yes -o BatchMode=yes \
        -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$KNOWN" \
        -o ConnectTimeout=15 "root@${SERVER_IP}" "$@"
}

make_link() { # $1=main|backup|ipv6
    local host="$SERVER_IP" u="$UUID" p="$PORT" s="$SNI" k="$PUB" i="$SID" name="Home-Main"
    case "$1" in
        backup) u="$UUID2"; p="$PORT2"; s="$SNI2"; k="$PUB2"; i="$SID2"; name="Home-Backup" ;;
        ipv6)   [[ -n "$IPV6" ]] || return 1; host="[$IPV6]"; name="Home-IPv6" ;;
    esac
    printf 'vless://%s@%s:%s?encryption=none&flow=xtls-rprx-vision&security=reality&sni=%s&fp=chrome&pbk=%s&sid=%s&type=tcp#%s\n' \
        "$u" "$host" "$p" "$s" "$k" "$i" "$name"
}

write_links() {
    ( umask 077
      { echo "# 这些链接等于家门钥匙，不要发到聊天工具或公开的地方"
        make_link main; make_link backup; make_link ipv6 || true; } > "$LINK_FILE" )
    chmod 600 "$LINK_FILE"
}

copy_clip() {
    local c
    for c in pbcopy clip.exe wl-copy "xclip -selection clipboard"; do
        if command -v "${c%% *}" >/dev/null 2>&1; then
            printf '%s' "$1" | $c 2>/dev/null && return 0
        fi
    done
    return 1
}

# ---------- 在服务器上执行的公共函数 ----------
remote_lib() {
    cat <<'LIB'
XRAY_VERSION="25.12.8"   # 锁定版本：26.x 的 REALITY 曾与 sing-box/Hiddify 客户端握手失败
CFG_MAIN=/usr/local/etc/xray/config.json
CFG_BACKUP=/usr/local/etc/xray/config-backup.json

write_server_config() { # path port uuid priv sid sni
cat > "$1" <<EOF
{ "log": { "loglevel": "warning" },
  "inbounds": [{ "listen": "0.0.0.0", "port": $2, "protocol": "vless",
    "settings": { "clients": [{ "id": "$3", "flow": "xtls-rprx-vision" }], "decryption": "none" },
    "streamSettings": { "network": "tcp", "security": "reality",
      "realitySettings": { "show": false, "dest": "$6:443", "xver": 0,
        "serverNames": ["$6"], "privateKey": "$4", "shortIds": ["$5"] } },
    "sniffing": { "enabled": true, "destOverride": ["http", "tls"] } }],
  "outbounds": [{ "protocol": "freedom", "tag": "direct" }, { "protocol": "blackhole", "tag": "block" }] }
EOF
}

# 在服务器本机自己连自己，排除线路和客户端因素。输出 5 次里成功的次数。
loopback_test() { # port uuid pub sid sni
    local dir ok=0 i code pid
    dir=$(mktemp -d /tmp/homevpn.XXXXXX)
    cat > "$dir/client.json" <<EOF
{ "log": { "loglevel": "error" },
  "inbounds": [{ "listen": "127.0.0.1", "port": 10808, "protocol": "socks" }],
  "outbounds": [{ "protocol": "vless",
    "settings": { "vnext": [{ "address": "127.0.0.1", "port": $1,
      "users": [{ "id": "$2", "encryption": "none", "flow": "xtls-rprx-vision" }] }] },
    "streamSettings": { "network": "tcp", "security": "reality",
      "realitySettings": { "show": false, "fingerprint": "chrome", "serverName": "$5",
        "publicKey": "$3", "shortId": "$4" } } }] }
EOF
    xray run -config "$dir/client.json" >/dev/null 2>&1 </dev/null &
    pid=$!
    sleep 2
    for i in 1 2 3 4 5; do
        code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 \
            -x socks5h://127.0.0.1:10808 https://www.gstatic.com/generate_204 </dev/null)
        case "$code" in 2*) ok=$((ok+1));; esac
    done
    kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
    rm -rf "$dir"
    echo "$ok"
}
LIB
}

# ---------- init / authorize ----------
cmd_init() {
    ensure_state_dir
    if [[ -f "$KEY" ]]; then
        info "SSH 钥匙已存在，沿用：$KEY"
    else
        command -v ssh-keygen >/dev/null || die "本机没有 ssh-keygen，请先安装 OpenSSH"
        ssh-keygen -t ed25519 -N "" -C "home-vpn" -f "$KEY" -q || die "生成钥匙失败"
        chmod 600 "$KEY"
        info "已生成 SSH 钥匙：$KEY"
    fi
    echo ""
    echo "下面是公钥（可以放心粘贴到服务商后台，私钥不要给任何人）："
    cat "$KEY.pub"
    copy_clip "$(cat "$KEY.pub")" && info "公钥已复制到剪贴板"
}

cmd_authorize() {
    local ip="${1:-}"
    valid_ipv4 "$ip" || die "用法：authorize <服务器IPv4>"
    require_key
    [[ -t 0 ]] || die "这一步要输入服务器密码，请在你自己的终端窗口里运行，不要把密码发到对话里"
    ssh-copy-id -i "$KEY.pub" -o StrictHostKeyChecking=accept-new \
        -o UserKnownHostsFile="$KNOWN" "root@$ip" || die "安装公钥失败，请检查 IP 和 root 密码"
    info "公钥已装好，可以继续 deploy"
}

# ---------- deploy ----------
cmd_deploy() {
    local ip="" force=false a
    for a in "$@"; do
        case "$a" in --new) force=true ;; *) ip="$a" ;; esac
    done
    valid_ipv4 "$ip" || die "用法：deploy <服务器IPv4> [--new]"
    require_key

    if [[ -f "$ENV_FILE" ]] && ! $force; then
        die "已经部署过。再次部署会让所有设备上的旧链接失效。只是换了 IP 请用 update；确定要重置（例如服务器重装）请加 --new"
    fi
    SERVER_IP="$ip"
    if $force; then
        ssh-keygen -f "$KNOWN" -R "$ip" >/dev/null 2>&1
        rm -f "$KNOWN.old"
    fi

    remote "echo ok" >/dev/null 2>&1 || die "SSH 登录 root@$ip 失败。确认公钥已装到服务器（init/authorize），并暂时关掉本机其他 VPN"
    info "SSH 连接正常，开始安装（约 1-2 分钟）"

    local out
    out=$( { remote_lib; cat <<'REMOTE'
set -u
LOG=/var/log/homevpn-install.log
: > "$LOG"
fail() { echo "$1"; tail -n 20 "$LOG"; echo "@@RESULT=FAIL"; exit 0; }

if ! command -v curl >/dev/null || ! command -v openssl >/dev/null; then
    command -v apt-get >/dev/null || fail "只支持 Debian/Ubuntu，请在后台重装成 Debian 12"
    DEBIAN_FRONTEND=noninteractive apt-get update -y >>"$LOG" 2>&1 </dev/null
    DEBIAN_FRONTEND=noninteractive apt-get install -y curl openssl ca-certificates >>"$LOG" 2>&1 </dev/null
fi
command -v systemctl >/dev/null || fail "系统没有 systemd，请重装成 Debian 12"

if ! { command -v xray >/dev/null && xray version 2>/dev/null | head -1 | grep -q " $XRAY_VERSION"; }; then
    INSTALLER=$(curl -fsSL https://github.com/XTLS/Xray-install/raw/main/install-release.sh) || fail "下载 Xray 安装脚本失败"
    bash -c "$INSTALLER" @ install --version "$XRAY_VERSION" >>"$LOG" 2>&1 </dev/null || fail "安装 Xray 失败"
fi
xray version 2>/dev/null | head -1 | grep -q " $XRAY_VERSION" || fail "Xray 版本不对"

gen_keys() {
    local k; k=$(xray x25519 2>&1)
    G_PRIV=$(echo "$k" | awk '/^Private ?[Kk]ey/{print $NF; exit}')
    G_PUB=$(echo "$k" | awk '/^(Password|Public ?[Kk]ey)/{print $NF; exit}')
    [ -n "$G_PRIV" ] && [ -n "$G_PUB" ] || fail "生成 REALITY 密钥失败"
}
SNI1=www.bing.com; SNI2=www.apple.com
UUID1=$(xray uuid); gen_keys; PRIV1=$G_PRIV; PUB1=$G_PUB; SID1=$(openssl rand -hex 8)
UUID2=$(xray uuid); gen_keys; PRIV2=$G_PRIV; PUB2=$G_PUB; SID2=$(openssl rand -hex 8)

write_server_config "$CFG_MAIN"   443  "$UUID1" "$PRIV1" "$SID1" "$SNI1"
write_server_config "$CFG_BACKUP" 8443 "$UUID2" "$PRIV2" "$SID2" "$SNI2"
# 备用服务必须用和主服务相同的账号，否则读不到配置目录（新版安装脚本用 xray 账号）
XUSER=$(awk -F= '/^User=/{print $2; exit}' /etc/systemd/system/xray.service 2>/dev/null)
XUSER=${XUSER:-nobody}
XGROUP=$(id -gn "$XUSER" 2>/dev/null || echo nogroup)
chgrp "$XGROUP" "$CFG_MAIN" "$CFG_BACKUP" 2>/dev/null
chmod 640 "$CFG_MAIN" "$CFG_BACKUP"
xray run -test -config "$CFG_MAIN"   >>"$LOG" 2>&1 </dev/null || fail "主通道配置校验失败"
xray run -test -config "$CFG_BACKUP" >>"$LOG" 2>&1 </dev/null || fail "备用通道配置校验失败"

cat > /etc/systemd/system/xray-backup.service <<EOF
[Unit]
Description=Xray backup channel
After=network-online.target nss-lookup.target
Wants=network-online.target

[Service]
User=$XUSER
Group=$XGROUP
NoNewPrivileges=true
ExecStart=/usr/local/bin/xray run -config $CFG_BACKUP
Restart=on-failure
RestartPreventExitStatus=23
LimitNOFILE=1000000

[Install]
WantedBy=multi-user.target
EOF

if ! sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null | grep -q bbr; then
    printf 'net.core.default_qdisc=fq\nnet.ipv4.tcp_congestion_control=bbr\n' > /etc/sysctl.d/99-home-vpn.conf
    sysctl -p /etc/sysctl.d/99-home-vpn.conf >>"$LOG" 2>&1 </dev/null
fi

if command -v ufw >/dev/null && ufw status 2>/dev/null | grep -q "Status: active"; then
    ufw allow 443/tcp >>"$LOG" 2>&1 </dev/null
    ufw allow 8443/tcp >>"$LOG" 2>&1 </dev/null
fi

systemctl daemon-reload </dev/null
systemctl enable xray xray-backup >>"$LOG" 2>&1 </dev/null
systemctl restart xray xray-backup >>"$LOG" 2>&1 </dev/null
sleep 2
systemctl is-active --quiet xray        || { journalctl -u xray --no-pager -n 10 >>"$LOG" 2>&1; fail "主通道服务没有启动"; }
systemctl is-active --quiet xray-backup || { journalctl -u xray-backup --no-pager -n 10 >>"$LOG" 2>&1; fail "备用通道服务没有启动"; }

V6=$(ip -6 addr show scope global 2>/dev/null | awk '/inet6/{print $2}' | cut -d/ -f1 | grep -vi '^f[cd]' | head -1)
echo "@@UUID=$UUID1"; echo "@@PRIV=$PRIV1"; echo "@@PUB=$PUB1"; echo "@@SID=$SID1"
echo "@@UUID2=$UUID2"; echo "@@PRIV2=$PRIV2"; echo "@@PUB2=$PUB2"; echo "@@SID2=$SID2"
echo "@@IPV6=$V6"
echo "@@LOOP1=$(loopback_test 443 "$UUID1" "$PUB1" "$SID1" "$SNI1")"
echo "@@LOOP2=$(loopback_test 8443 "$UUID2" "$PUB2" "$SID2" "$SNI2")"
echo "@@RESULT=OK"
REMOTE
    } | remote "bash -s" 2>&1 )

    get() { printf '%s\n' "$out" | sed -n "s/^@@$1=//p" | head -1; }
    if [[ "$(get RESULT)" != "OK" ]]; then
        printf '%s\n' "$out" | grep -v '^@@'
        die "部署失败，上面是服务器返回的信息"
    fi

    UUID=$(get UUID); PRIV=$(get PRIV); PUB=$(get PUB); SID=$(get SID)
    UUID2=$(get UUID2); PRIV2=$(get PRIV2); PUB2=$(get PUB2); SID2=$(get SID2)
    IPV6=$(get IPV6)
    SNI="www.bing.com"; SNI2="www.apple.com"; PORT=443; PORT2=8443
    save_state
    write_links

    local l1 l2; l1=$(get LOOP1); l2=$(get LOOP2)
    echo ""
    info "服务器部署完成：主通道 ${PORT}（伪装 ${SNI}）、备用通道 ${PORT2}（伪装 ${SNI2}）"
    echo "  服务器本机自测：主通道 ${l1}/5，备用通道 ${l2}/5"
    [[ -n "$IPV6" ]] && echo "  IPv6 应急地址已记录" || echo "  这台服务器没有 IPv6，少一条应急通道"
    if [[ "$l1" -lt 4 ]]; then
        warn "主通道自测未达标，请运行 doctor 换伪装域名"
    fi
    if [[ "$l2" -lt 4 ]]; then
        warn "备用通道自测未达标，可以先只用主通道"
    fi
    info "链接已保存到 $LINK_FILE，运行 link 获取"
}

# ---------- update ----------
cmd_update() {
    load_state; require_key
    local new="${1:-}" old="$SERVER_IP"
    valid_ipv4 "$new" || die "用法：update <新IPv4>"
    [[ "$new" != "$old" ]] || { warn "新 IP 与记录相同，无需更新"; exit 0; }
    SERVER_IP="$new"
    remote "echo ok" >/dev/null 2>&1 || die "连不上新 IP。刚换完 IP 要先在服务商后台 Reboot 一次；服务器若被重装，请用 deploy <IP> --new"
    remote "systemctl is-active --quiet xray || systemctl restart xray; systemctl is-active --quiet xray-backup || systemctl restart xray-backup; sleep 2; systemctl is-active --quiet xray" \
        || die "Xray 没有运行，服务器可能被重装过，请用 deploy $new --new"
    save_state
    write_links
    info "IP 已更新为 $new，所有设备需要删除旧节点、重新导入链接"
}

# ---------- check ----------
pick_python() {
    PY=""
    local p
    for p in python3 python; do
        if command -v "$p" >/dev/null 2>&1 && "$p" -c 'import json' >/dev/null 2>&1; then PY="$p"; return; fi
    done
}

gp_start() { # target country limit ICMP|TCP port
    local opts='{"packets":3}'
    [[ "$4" == "TCP" ]] && opts="{\"protocol\":\"TCP\",\"port\":$5,\"packets\":3}"
    curl -s -m 15 -X POST "$GP_API" -H 'content-type: application/json' \
        -d "{\"type\":\"ping\",\"target\":\"$1\",\"locations\":[{\"country\":\"$2\",\"limit\":$3}],\"measurementOptions\":$opts}" \
        | "$PY" -c 'import sys,json; print(json.load(sys.stdin).get("id",""))' 2>/dev/null
}

gp_result() { # id -> "通的数 总数 明细"
    local out i
    [[ -z "$1" ]] && { echo "0 0 (测量没有发起成功)"; return; }
    for i in $(seq 1 20); do
        out=$(curl -s -m 10 "$GP_API/$1" | "$PY" -c '
import sys,json
d=json.load(sys.stdin)
if d.get("status")=="in-progress":
    print("WAIT"); sys.exit()
ok=n=0; det=[]
for r in d.get("results",[]):
    s=r["result"].get("stats") or {}
    good=s.get("loss") is not None and s["loss"]<100
    n+=1; ok+=good
    det.append("%s:%s" % (r["probe"].get("city"), "通" if good else "断"))
print(ok, n, " ".join(det))' 2>/dev/null)
        [[ -n "$out" && "$out" != "WAIT" ]] && { echo "$out"; return; }
        sleep 2
    done
    echo "0 0 (等结果超时)"
}

show_probe() { local ok n det; read -r ok n det <<< "$2"; printf '  %-24s %s/%s 通  %s\n' "$1" "$ok" "$n" "$det"; }

parse_ping_stats() {
    local text="$1" loss="" avg="" max="" rtt_line stats
    loss=$(printf '%s\n' "$text" | grep -oE '[0-9]+(\.[0-9]+)?% packet loss' | head -1 | sed 's/% packet loss//')
    rtt_line=$(printf '%s\n' "$text" | grep -E 'round-trip|rtt min/avg/max' | head -1)
    if [[ -n "$rtt_line" ]]; then
        stats=$(printf '%s\n' "$rtt_line" | sed -E 's/.*= *([0-9./]+).*/\1/')
        avg=$(printf '%s\n' "$stats" | cut -d/ -f2)
        max=$(printf '%s\n' "$stats" | cut -d/ -f3)
    fi
    echo "${loss:-100} ${avg:-} ${max:-}"
}

tcp_probe() {
    local host="$1" port="$2" tout="${3:-3}"
    if command -v nc >/dev/null 2>&1; then
        if [[ "$host" == *:* ]]; then
            nc -6 -vz -w "$tout" "$host" "$port" >/dev/null 2>&1
        else
            nc -vz -w "$tout" "$host" "$port" >/dev/null 2>&1
        fi
    else
        if [[ "$host" == *:* ]]; then
            bash -c "exec 3<>/dev/tcp/[$host]/$port" >/dev/null 2>&1
        else
            bash -c "exec 3<>/dev/tcp/$host/$port" >/dev/null 2>&1
        fi
    fi
}

cmd_check_body() {
    local os_name; os_name="$(uname -s)"
    local vpn_running=false vpn_conflict=false local_net_down=false wifi_jitter=false local_v6_ok=false
    local vpn_families=()

    echo "===== 家庭 VPN 全链路体检 ($(date '+%Y-%m-%d %H:%M:%S')) ====="
    echo "  服务器 IPv4: $SERVER_IP | 主端口: $PORT | 备用端口: $PORT2 | SNI: $SNI | IPv6: ${IPV6:-未配置}"
    echo ""

    # 1. 本机网络环境与 VPN 冲突检测
    echo "1/4 本机网络环境、VPN 冲突与 IPv6 能力检测"
    local ps_out; ps_out="$(ps -axo comm,args 2>/dev/null || ps -ef 2>/dev/null)"
    check_fam() {
        if printf '%s\n' "$ps_out" | grep -iE "$2" | grep -vqE 'grep|vpn\.sh'; then
            vpn_families+=("$1")
        fi
    }
    check_fam "Hiddify/sing-box" '(Hiddify|sing-box|libcore)'
    check_fam "Astrill" '(Astrill|asproxy)'
    check_fam "Clash/Mihomo" '(Clash|Mihomo|clash-verge|clashx)'
    check_fam "Surge" '(^|/| )Surge( |$|-)'
    check_fam "xray" '(^|/| )xray( |$)'
    if [[ "${#vpn_families[@]}" -ge 1 ]]; then
        vpn_running=true
        echo "  运行中的 VPN 客户端: ${vpn_families[*]}"
    else
        echo "  运行中的 VPN 客户端: 未检测到"
    fi
    if [[ "${#vpn_families[@]}" -ge 2 ]]; then
        vpn_conflict=true
        warn "检测到多 VPN 冲突：${vpn_families[*]} 同时运行！"
    fi

    local def_gw="" def_if="" route_line="" ping_w=2
    if [[ "$os_name" == "Darwin" ]]; then
        ping_w=2000
        route_line=$(netstat -rn -f inet 2>/dev/null | awk '$1=="default" && $2 ~ /^[0-9.]+$/ {print $2, $4; exit}')
    else
        route_line=$(ip route show default 2>/dev/null | awk '/^default/{print $3, $5; exit}')
    fi
    def_gw=$(awk '{print $1}' <<< "$route_line")
    def_if=$(awk '{print $2}' <<< "$route_line")
    if [[ -n "$def_gw" ]]; then
        local gw_ping gw_loss gw_avg gw_max
        gw_ping=$(ping -c 5 -W "$ping_w" "$def_gw" 2>&1 || true)
        read -r gw_loss gw_avg gw_max <<< "$(parse_ping_stats "$gw_ping")"
        echo "  默认网关 (${def_if:-未知} -> $def_gw): 丢包 ${gw_loss}% | 平均 ${gw_avg:-N/A} ms | 最大 ${gw_max:-N/A} ms"
        if [[ "${gw_loss%%.*}" -ge 100 ]]; then
            local_net_down=true
            err "默认网关不通，请检查 WiFi 或路由器"
        elif [[ -n "$gw_max" ]] && awk -v a="$gw_max" 'BEGIN{exit !(a+0 > 50)}'; then
            wifi_jitter=true
            warn "网关最大延迟 ${gw_max} ms（>50ms，WiFi 存在抖动）"
        fi
    else
        local_net_down=true
        err "未检测到 IPv4 默认网关"
    fi

    local ali_ping ali_loss ali_avg ali_max cn_http
    ali_ping=$(ping -c 3 -W "$ping_w" 223.5.5.5 2>&1 || true)
    read -r ali_loss ali_avg ali_max <<< "$(parse_ping_stats "$ali_ping")"
    cn_http=$(curl -s -o /dev/null -m 5 -w '%{http_code}' https://www.baidu.com 2>/dev/null || true)
    cn_http="${cn_http:-000}"
    echo "  国内网络: 223.5.5.5 丢包 ${ali_loss}% (avg ${ali_avg:-N/A} ms) | baidu HTTP $cn_http"
    if [[ "${ali_loss%%.*}" -ge 100 && "$cn_http" == "000" ]]; then
        local_net_down=true
        err "国内基础网络不通"
    fi

    local v6_addrs="" v6_route=false
    if command -v ifconfig >/dev/null 2>&1; then
        v6_addrs=$(ifconfig 2>/dev/null | awk '/inet6 /{print $2}' | cut -d% -f1 | grep -viE '^(::1|fe80:|fc|fd)' | head -2 || true)
    elif command -v ip >/dev/null 2>&1; then
        v6_addrs=$(ip -6 addr show scope global 2>/dev/null | awk '/inet6 /{print $2}' | cut -d/ -f1 | grep -viE '^(::1|fe80:|fc|fd)' | head -2 || true)
    fi
    if [[ "$os_name" == "Darwin" ]]; then
        route -n get -inet6 2400:3200::1 2>/dev/null | grep -qE 'gateway:|interface:' && v6_route=true
    else
        ip -6 route get 2400:3200::1 >/dev/null 2>&1 && v6_route=true
    fi
    if [[ -n "$v6_addrs" && "$v6_route" == true ]]; then
        local_v6_ok=true
        echo "  本机 IPv6 能力: 可用（可直接走 IPv6 应急通道）"
    else
        echo "  本机 IPv6 能力: 不可用（应急需切手机移动数据）"
    fi

    # 2. 本机直连探测
    echo ""
    echo "2/4 本机到服务器直连探测"
    local srv_ping srv_loss srv_avg srv_max d_main=false d_bak=false
    srv_ping=$(ping -c 3 -W "$ping_w" "$SERVER_IP" 2>&1 || true)
    read -r srv_loss srv_avg srv_max <<< "$(parse_ping_stats "$srv_ping")"
    echo "  直连 Ping $SERVER_IP: 丢包 ${srv_loss}% | 平均 ${srv_avg:-N/A} ms"
    if [[ -n "$srv_avg" ]] && awk -v a="$srv_avg" 'BEGIN{exit !(a+0 < 5)}' && $vpn_running; then
        warn "延迟 <5ms，流量走在本机隧道内，直连数据仅供参考"
    fi
    tcp_probe "$SERVER_IP" "$PORT" 3 && d_main=true
    tcp_probe "$SERVER_IP" "$PORT2" 3 && d_bak=true
    echo "  直连 TCP $PORT: $($d_main && echo 通 || echo 不通) | TCP $PORT2: $($d_bak && echo 通 || echo 不通)"

    # 3. Globalping 外部探针
    echo ""
    echo "3/4 用 Globalping 的国内和美国探针测服务器（约 20 秒，本机开着 VPN 也不影响）"
    local gp_ok=false us_ok=0 us_n=0 icmp_ok=0 cn_ok=0 cn_n=0 bak_ok=0 v6_ok=0
    if ! $local_net_down; then
        local id_us id_icmp id_main id_bak id_v6=""
        id_us=$(gp_start "$SERVER_IP" US 2 TCP "$PORT")
        id_icmp=$(gp_start "$SERVER_IP" CN 5 ICMP)
        id_main=$(gp_start "$SERVER_IP" CN 5 TCP "$PORT")
        id_bak=$(gp_start "$SERVER_IP" CN 5 TCP "$PORT2")
        [[ -n "$IPV6" ]] && id_v6=$(gp_start "$IPV6" CN 5 TCP "$PORT")

        local r_us r_icmp r_main r_bak r_v6="0 0 (没有 IPv6)"
        r_us=$(gp_result "$id_us"); r_icmp=$(gp_result "$id_icmp")
        r_main=$(gp_result "$id_main"); r_bak=$(gp_result "$id_bak")
        [[ -n "$IPV6" ]] && r_v6=$(gp_result "$id_v6")

        show_probe "美国 → TCP $PORT" "$r_us"
        show_probe "国内 → ping" "$r_icmp"
        show_probe "国内 → TCP $PORT（主）" "$r_main"
        show_probe "国内 → TCP $PORT2（备用）" "$r_bak"
        show_probe "国内 → IPv6（应急）" "$r_v6"

        local _rest
        read -r us_ok us_n _rest <<< "$r_us"
        read -r icmp_ok _rest <<< "$r_icmp"
        read -r cn_ok cn_n _rest <<< "$r_main"
        read -r bak_ok _rest <<< "$r_bak"
        read -r v6_ok _rest <<< "$r_v6"
        [[ "${us_n:-0}" -gt 0 && "${cn_n:-0}" -gt 0 ]] && gp_ok=true
    else
        warn "本机网络不通，跳过 Globalping 探针"
    fi

    # 4. 服务器内部状态
    echo ""
    echo "4/4 登录服务器看服务状态"
    local ssh_out ssh_ok=false x1=false x2=false bak_name="none" sni_ok=false g_ok=false
    ssh_out=$(remote "echo SSH_OK; \
        echo MAIN=\$(systemctl is-active xray 2>/dev/null || echo inactive); \
        if systemctl list-unit-files xray-v2.service 2>/dev/null | grep -q xray-v2; then \
            echo BAK_NAME=xray-v2; echo BAK=\$(systemctl is-active xray-v2 2>/dev/null || echo inactive); \
        elif systemctl list-unit-files xray-backup.service 2>/dev/null | grep -q xray-backup; then \
            echo BAK_NAME=xray-backup; echo BAK=\$(systemctl is-active xray-backup 2>/dev/null || echo inactive); \
        else \
            echo BAK_NAME=none; echo BAK=inactive; \
        fi; \
        echo SNI=\$(curl -s -o /dev/null -m 8 -w '%{http_code}' https://$SNI 2>/dev/null || echo 000); \
        echo GOOGLE=\$(curl -s -o /dev/null -m 8 -w '%{http_code}' https://www.google.com/generate_204 2>/dev/null || echo 000)" 2>/dev/null || true)
    if [[ "$ssh_out" == *SSH_OK* ]]; then
        ssh_ok=true
        local main_st bak_st sni_code g_code
        main_st=$(sed -n 's/^MAIN=//p' <<< "$ssh_out" | head -1)
        bak_name=$(sed -n 's/^BAK_NAME=//p' <<< "$ssh_out" | head -1)
        bak_st=$(sed -n 's/^BAK=//p' <<< "$ssh_out" | head -1)
        sni_code=$(sed -n 's/^SNI=//p' <<< "$ssh_out" | head -1)
        g_code=$(sed -n 's/^GOOGLE=//p' <<< "$ssh_out" | head -1)
        [[ "$main_st" == "active" ]] && x1=true
        [[ "$bak_st" == "active" ]] && x2=true
        [[ "$sni_code" =~ ^[23] ]] && sni_ok=true
        [[ "$g_code" == "204" ]] && g_ok=true
        echo "  主通道 xray: ${main_st:-unknown} | 备用 ($bak_name): ${bak_st:-unknown} | 伪装站 $SNI: HTTP ${sni_code:-000} | 服务器出口 Google: HTTP ${g_code:-000}"
    else
        echo "  SSH 连不上（在国内且 IP 被封时，这一项本来就会失败）"
    fi

    echo ""
    echo "========== 结论 =========="
    local v6_line="IPv6 应急通道目前国内也不通，只能等换 IP。"
    if [[ "$v6_ok" -gt 0 ]]; then
        if $local_v6_ok; then
            v6_line="IPv6 应急通道可用，且本机当前网络支持 IPv6（可直接用 link ipv6）。"
        else
            v6_line="IPv6 应急通道可用，但当前网络无 IPv6（请用手机移动数据导入 link ipv6）。"
        fi
    fi

    $local_net_down && err "本机断网 / 网关或国内网络不通 → 先检查 WiFi、光猫、路由器。"
    $vpn_conflict && warn "检测到多款 VPN 同时运行冲突（${vpn_families[*]}）→ 请退出其他 VPN，只保留 Hiddify。"

    if ! $gp_ok; then
        warn "Globalping 不可达或超时，已降级结合本机直连与 SSH 结果判断。"
        if ! $d_main && ! $d_bak; then
            echo "  本机直连 $PORT/$PORT2 均不通 → 可能 IP 被墙或本机网络受限，可切手机移动数据重试。$v6_line"
        elif $ssh_ok && ! $x1; then
            err "主通道 xray 服务未运行 → 需要重启 xray。"
        elif $ssh_ok && ! $sni_ok; then
            err "服务器访问伪装站失败 → 运行 doctor 更换伪装域名。"
        elif $ssh_ok && ! $g_ok; then
            err "服务器出口访问 Google 异常 → 上游网络故障，稍后再试或提工单。"
        else
            echo "  服务器 SSH/直连部分可达，建议稍后重试体检确认是否被墙。"
        fi
    elif [[ "$us_ok" -eq 0 ]]; then
        err "服务器 IPv4 本身不通：连美国都连不上，不是被墙。"
        if [[ "$v6_ok" -gt 0 ]]; then
            echo "  IPv6 通，说明机器在运行、IPv4 没配好，刚换完 IP 时最常见。→ 后台点 Reboot（不要点 Reinstall），2 分钟后再体检。"
        else
            echo "  → 登录服务商后台看机器状态，必要时 Reboot，仍不行就提工单。"
        fi
    elif [[ "$cn_ok" -ge $(( (cn_n + 1) / 2 )) ]]; then
        info "服务器正常，国内能连上主通道，没有被墙。"
        if $ssh_ok && ! $x1; then
            echo "  但主通道服务没运行 → 需要重启 xray。"
        elif $ssh_ok && ! $sni_ok; then
            echo "  但服务器访问伪装站失败，伪装域名可能失效 → 运行 doctor。"
        elif $ssh_ok && ! $g_ok; then
            echo "  但服务器出口访问 Google 异常 → 上游网络故障，稍后再试或提工单。"
        else
            echo "  如果还是上不了网，问题在本机或本地网络，见 references/troubleshooting.md 第 3 节。"
        fi
    elif [[ "$bak_ok" -gt 0 ]]; then
        warn "主通道端口被封，备用通道还通 → 先换用 link backup，过 1-2 天再体检。"
    else
        if [[ "$icmp_ok" -gt 0 ]]; then
            err "IP 被墙：ping 通、TCP 全断。换端口、换伪装都没用，只能换 IP（可能收费）。"
        else
            err "IP 被墙：ping 和 TCP 全断。提工单换 IP，一般更容易免费。"
        fi
        echo "  → 换 IP 引导步骤（完整操作与工单模板见 references/troubleshooting.md）："
        echo "    1. 临时应急：$v6_line"
        echo "    2. 申请换 IP：登录服务商后台查看自助换 IP，或提工单（请对方先报价再操作）。"
        echo "    3. 必做重启：拿到新 IP 后先在后台点 Reboot（千万别点 Reinstall），等 2 分钟。"
        echo "    4. 更新验收：运行 vpn.sh update <新IP>，再运行 vpn.sh check 确认国内已通。"
        echo "    5. 换新链接：运行 vpn.sh link / link backup，所有设备删旧节点、导新链接。"
        return 0
    fi
    $wifi_jitter && echo "  提醒：检测到本机 WiFi 抖动（网关延迟 >50ms），可排查路由器信道/干扰。"
    echo "  $v6_line"
}

cmd_check() {
    load_state; require_key; pick_python
    [[ -n "$PY" ]] || die "体检需要 python3，请先安装"
    ensure_state_dir
    local diag_dir="$STATE_DIR/diagnostics"
    mkdir -p "$diag_dir"
    local report="$diag_dir/diagnose_$(date '+%Y%m%d_%H%M%S').txt"
    local raw_tmp; raw_tmp="$(mktemp "${TMPDIR:-/tmp}/homevpn_diag.XXXXXX")"
    trap 'rm -f "$raw_tmp"' RETURN
    cmd_check_body 2>&1 | tee "$raw_tmp"
    if command -v perl >/dev/null 2>&1; then
        perl -pe 's/\e\[[0-9;]*m//g' "$raw_tmp" > "$report"
    else
        sed $'s/\033\\[[0-9;]*m//g' "$raw_tmp" > "$report"
    fi
    chmod 600 "$report" 2>/dev/null || true
    echo ""
    info "体检报告已保存（不含敏感凭据）: $report"
}

cmd_status() {
    load_state; require_key
    remote "for s in xray xray-backup; do echo \"\$s: \$(systemctl is-active \$s)\"; done; uptime; free -h | head -2; df -h / | tail -1" \
        || die "SSH 连不上服务器"
}

# ---------- doctor ----------
cmd_doctor() {
    load_state; require_key
    remote "echo ok" >/dev/null 2>&1 || die "SSH 连不上。先运行 check 判断是不是 IP 被封"
    info "逐个测试伪装域名（在服务器本机自测，期间主通道会短暂中断）"

    local out chosen
    out=$( { remote_lib; cat <<'REMOTE'
UUID="$1"; PRIV="$2"; PUB="$3"; SID="$4"; PORT="$5"; shift 5
cp "$CFG_MAIN" "$CFG_MAIN.bak"
for D in "$@"; do
    write_server_config "$CFG_MAIN" "$PORT" "$UUID" "$PRIV" "$SID" "$D"
    systemctl restart xray </dev/null; sleep 3
    n=$(loopback_test "$PORT" "$UUID" "$PUB" "$SID" "$D")
    echo "  $D：成功 $n/5"
    if [ "$n" -ge 4 ]; then echo "@@CHOSEN=$D"; exit 0; fi
done
cp "$CFG_MAIN.bak" "$CFG_MAIN"; systemctl restart xray </dev/null
echo "@@CHOSEN="
REMOTE
    } | remote "bash -s -- '$UUID' '$PRIV' '$PUB' '$SID' '$PORT' $CANDIDATES" 2>&1 )

    printf '%s\n' "$out" | grep -v '^@@'
    chosen=$(printf '%s\n' "$out" | sed -n 's/^@@CHOSEN=//p' | head -1)
    [[ -n "$chosen" ]] || die "候选域名全部失败，服务器配置已还原。可以往脚本的 CANDIDATES 加新的大站再试"

    SNI="$chosen"
    save_state
    write_links
    info "已换成 $chosen，所有设备需要删除旧主节点、重新导入主通道链接"
}

# ---------- link ----------
cmd_link() {
    load_state
    write_links
    local which="${1:-main}" l
    case "$which" in main|backup|ipv6) ;; *) die "用法：link [main|backup|ipv6]" ;; esac
    l=$(make_link "$which") || die "这台服务器没有 IPv6，无法生成 ipv6 链接"

    if [[ -t 1 ]]; then
        echo "$l"
        if command -v qrencode >/dev/null 2>&1; then
            qrencode -t ansiutf8 "$l"
        else
            echo "（想用手机扫码：安装 qrencode 后重新运行本命令）"
        fi
    else
        # 输出被程序捕获（比如 AI 助手在运行）时不打印，避免把钥匙带进对话
        if copy_clip "$l"; then info "$which 链接已复制到剪贴板（未显示内容）"; fi
        echo "全部链接保存在：$LINK_FILE"
    fi
}

case "${1:-}" in
    init)      cmd_init ;;
    authorize) cmd_authorize "${2:-}" ;;
    deploy)    shift; cmd_deploy "$@" ;;
    update)    cmd_update "${2:-}" ;;
    check|diagnose) cmd_check ;;
    status)    cmd_status ;;
    doctor)    cmd_doctor ;;
    link)      cmd_link "${2:-main}" ;;
    *) sed -n '3,13p' "$0" | sed 's/^# \{0,1\}//' ;;
esac
