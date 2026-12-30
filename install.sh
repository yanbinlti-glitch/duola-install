#!/usr/bin/env bash
set +x
set -Eeuo pipefail
umask 077
fail() { echo "停止：$*" >&2; exit 1; }
[[ -t 0 && -t 1 ]] || fail '需要交互终端，请下载后用 sudo bash install.sh 执行'
(( EUID == 0 )) || fail '请使用 sudo bash install.sh 或登录 root'
# Drop inherited Git overrides, agent sockets, shell functions and install flags.
if [[ ${GB_CLEAN:-} != 1 ]]; then
  exec env -i HOME=/root PATH=/usr/sbin:/usr/bin:/sbin:/bin LANG=C.UTF-8 TERM="${TERM:-dumb}" GB_CLEAN=1 bash "$0" "$@"
fi
cd /
unset GB_GUIDED_INSTALL GB_PROBE_ONLY
role='' requested=''
while (( $# )); do
  case $1 in
    main|node|probe) role=$1;;
    --key) shift; requested=${1:?需要私钥绝对路径};;
    *) fail '用法：bash install.sh [main|node|probe] [--key /root/.ssh/id_ed25519]';;
  esac
  shift
done
if [[ -z $role ]]; then
  printf '%s\n' '========== 小哆啦 · 一键部署 ==========' \
    '01 │ 安装主平台' \
    '02 │ 安装子节点' \
    '03 │ 安装国内 NAT 探针' \
    '00 │ 退出' ''
  read -rp '请输入选项：' choice
  case $choice in 1|01) role=main;; 2|02) role=node;; 3|03) role=probe;; 0|00) exit;; *) fail '选择无效';; esac
fi
if [[ $role == probe ]]; then role=node; export GB_PROBE_ONLY=1; fi
stage=系统预检
tmp=''
finish() {
  local rc=$?
  if [[ -n $tmp ]]; then rm -rf -- "$tmp"; fi
  if (( rc )); then echo "[$stage] 未完成。排除上方错误后重跑原命令；已有安装可用 sudo gameboost 检查。" >&2; fi
}
trap finish EXIT
. /etc/os-release
case "$ID:$VERSION_ID" in ubuntu:22.04|ubuntu:24.04|ubuntu:26.04|debian:12|debian:13) ;; *) fail '系统版本未适配';; esac
case $(uname -m) in x86_64|aarch64) ;; *) fail '需要 x86_64 或 ARM64';; esac
[[ -d /run/systemd/system && $(systemctl --version | awk 'NR==1{print $2}') -ge 247 ]] || fail '需要运行中的 systemd 247+'
missing=()
for pkg in git openssh-client ca-certificates python3 curl iproute2 util-linux; do
  [[ $(dpkg-query -W -f='${db:Status-Status}' "$pkg" 2>/dev/null) == installed ]] || missing+=("$pkg")
done
if (( ${#missing[@]} )); then
  stage=依赖安装
  apt-get -o Acquire::Retries=2 update
  apt-get -o Acquire::Retries=2 install -y --no-install-recommends "${missing[@]}"
fi
protect() {
  [[ ! -L $1 ]] || fail '目录不能是符号链接'
  [[ -e $1 ]] || mkdir -m700 "$1"
  [[ -d $1 && $(stat -c %u "$1") == 0 ]] || fail '需要 root 自有目录'
  chmod 700 "$1"
}
work=/root/.gameboost-install
protect "$work"
exec 8<"$work"
flock -n 8 || fail '已有部署向导运行中'
tmp=$(mktemp -d "$work/run.XXXXXXXX")
stage=部署密钥
protect /root/.ssh
repo=git@github.com:yanbinlti-glitch/gameboost-service.git
default=/root/.ssh/gameboost_service_deploy
key=$default
config=/etc/gameboost/$role
field() {
  [[ -f $1 && ! -L $1 && $(stat -c %u "$1") == 0 ]] || fail '配置异常'
  python3 -I -c 'import json,sys
v=json.load(open(sys.argv[1]))[sys.argv[2]]
if not isinstance(v,str) or not v or not v.isprintable(): sys.exit("配置字段异常")
print(v)' "$1" "$2"
}
if [[ -e $config-deploy.json || -L $config-deploy.json ]]; then repo=$(field "$config-deploy.json" repository); fi
case $repo in git@github.com:yanbinlti-glitch/gameboost-service.git|git@github.com:yanbinlti-glitch/gameboost.git) ;; *) fail '安装来源不兼容';; esac
if [[ -e $config-updater.json || -L $config-updater.json ]]; then
  key=$(field "$config-updater.json" ssh_key)
  [[ $(field "$config-updater.json" repository) == "$repo" && ( -z $requested || $key == "$requested" ) && -f $key ]] || fail '已有更新配置冲突或密钥丢失，请先修复，未替换'
elif [[ -n $requested ]]; then
  key=$requested
  [[ -f $key ]] || fail '指定私钥不存在'
elif [[ ! -e $default && ! -L $default ]]; then
  [[ ! -e $default.pub && ! -L $default.pub ]] || fail '仅剩公钥，请恢复原私钥'
  if [[ -e /root/.ssh/id_ed25519 || -e /root/.ssh/gameboost_deploy ]]; then
    echo '检测到旧密钥。若为本项目专用，可退出并用 --key 指定绝对路径；其他情况使用新密钥。'
  fi
  ssh-keygen -q -t ed25519 -N '' -C gameboost-readonly -f "$tmp/new"
  ln "$tmp/new" "$default"
  unlink "$tmp/new"
fi
[[ $key =~ ^/root/\.ssh/[A-Za-z0-9_][A-Za-z0-9_.-]*$ && -f $key && ! -L $key && $(stat -c %u:%h "$key") == 0:1 ]] || fail '私钥必须是 /root/.ssh 下 root 独有的普通文件'
chmod 600 "$key"
public=$(ssh-keygen -y -P '' -f "$key" 2>/dev/null) || fail '私钥损坏或有口令，无人值守更新需要独立无口令只读密钥'
public=$(awk 'NR==1{print $1,$2}' <<< "$public")
if [[ -e $key.pub || -L $key.pub ]]; then
  [[ -f $key.pub && ! -L $key.pub && $(awk 'NR==1{print $1,$2}' "$key.pub") == "$public" ]] || fail '已有公钥异常或不匹配'
else
  (set -C; echo "$public" > "$key.pub")
fi
# https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/githubs-ssh-key-fingerprints
pin='github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl'
echo "$pin" > "$tmp/hosts"
export GB_INSTALL_KEY="$key" GIT_TERMINAL_PROMPT=0 GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
export GIT_SSH_COMMAND="ssh -F /dev/null -o IdentityAgent=none -o IdentitiesOnly=yes -i $key -o BatchMode=yes -o StrictHostKeyChecking=yes -o HostKeyAlgorithms=ssh-ed25519 -o GlobalKnownHostsFile=/dev/null -o UserKnownHostsFile=$tmp/hosts -o ConnectTimeout=12 -o ServerAliveInterval=15 -o ServerAliveCountMax=3"
stage=验证仓库读取权限
for attempt in 1 2 3; do
  echo "[$stage] $attempt/3"
  if LC_ALL=C git ls-remote --exit-code "$repo" refs/heads/main >"$tmp/ref" 2>"$tmp/error"; then break; fi
  if grep -Eqi 'host key|host identification' "$tmp/error"; then fail 'GitHub 主机指纹不匹配，请核对官方公告'; fi
  if grep -qi 'Permission denied' "$tmp/error"; then echo 'GitHub 拒绝此密钥'
  elif grep -qi 'Repository not found' "$tmp/error"; then echo '仓库不存在或没有读取权限'
  elif [[ ! -s $tmp/error ]]; then fail '缺少 main 分支'
  else
    echo '连接异常，请检查 DNS 和出站 SSH 22/443'
    if (( attempt == 1 )); then
      GIT_SSH_COMMAND+=" -o Hostname=ssh.github.com -o Port=443 -o HostKeyAlias=github.com"
    fi
    (( attempt < 3 )) || fail '网络重试耗尽'
    sleep 3
    continue
  fi
  (( attempt < 3 )) || fail '未获得读取权限'
  slug=${repo#*:}
  echo "只复制以下 .pub 公钥到 https://github.com/${slug%.git}/settings/keys"
  echo '选择 Add deploy key，填写机器名，保持 Allow write access 关闭。不要上传私钥。这不是节点注册令牌。'
  echo "$public"
  read -rp '已添加或修正后输入 Y 重试，其他退出：' answer
  [[ $answer == [Yy] ]] || fail '已取消'
done
# Existing strict updater uses OpenSSH's standard trust store.
hosts=/root/.ssh/known_hosts
[[ ! -L $hosts && ( ! -e $hosts || ( -f $hosts && $(stat -c %u:%h "$hosts") == 0:1 ) ) ]] || fail 'known_hosts 异常'
grep -Fqx "$pin" "$hosts" 2>/dev/null || printf '\n%s\n' "$pin" >> "$hosts"
stage=下载正式发布
cache=$work/${repo##*/}
if [[ ! -e $cache ]]; then git init -q --bare "$cache"; fi
[[ ! -L $cache && $(git -C "$cache" rev-parse --is-bare-repository) == true ]] || fail '缓存损坏，请移走缓存目录后重试'
for attempt in 1 2 3; do
  echo "[$stage] $attempt/3，复用已完成的 Git 对象"
  if git -C "$cache" fetch --progress --no-tags "$repo" '+refs/heads/main:refs/heads/main'; then break; fi
  (( attempt < 3 )) || fail '下载中断，请重跑；已有安装可用本地离线更新'
  sleep 4
done
stage=发布校验
src=$tmp/source
git clone -q --no-checkout -b main "$cache" "$src"
git -C "$src" remote set-url origin "$repo"
ref=$(git -C "$src" log --first-parent -1 --format=%H origin/main -- deploy/release.json)
[[ $ref =~ ^[0-9a-f]{40}$ ]] || fail '未找到正式发布'
git -C "$src" checkout -q --detach "$ref"
python3 -B "$src/deploy/release_tools.py" --root "$src"
entry=$src/deploy/bootstrap.sh
[[ -f $entry && ! -L $entry ]] || fail '正式包缺少有效部署入口'
if grep -Fqx 'if [[ ${GB_GUIDED_INSTALL:-} == 1 ]]; then' "$entry"; then
  stage=初始化与服务验收
  export GB_GUIDED_INSTALL=1
else
  # Fingerprint the reviewed legacy interface only, never select a release by version.
  legacy=$(cd "$src/deploy" && sha256sum -b bootstrap.sh install-main.sh install-node.sh install-updater.sh lib.sh menu.sh repository.py | sha256sum)
  [[ ${legacy%% *} == 9d1c27d286cdfa6b2a22b0d203bff1643e675cda70acc600b1badc207a67564b ]] ||
    fail '最新正式包的部署接口未经确认，停止安装，不回选旧包'
  [[ ${GB_PROBE_ONLY:-} != 1 ]] ||
    fail '此正式包不支持探针快捷安装。普通节点注册会配置 UDP 转发，已停止。已有 Agent 可由主平台启用探针，不要加入加速线路。'
  stage=兼容模式安装与菜单
  echo '兼容模式：准备组件后打开管理面板。进入面板不代表已初始化、绑定或上线。'
  if [[ $role == main ]]; then
    echo '新装请选 02 初始化主平台，准备域名、证书邮箱和管理员信息。'
  else
    echo '新装请选 02 → 1 连接主平台，准备 HTTPS 地址和一次性节点令牌。普通节点会配置 UDP 转发。'
  fi
  echo '已有环境请先选 08 核对状态，勿重复注册。输入 00 退出。'
fi
bash "$entry" "$role"
