# Duola 一键部署

本仓库是 Duola GameBoost 独立安装引导入口，只包含部署脚本和说明。引导脚本不绑定服务端版本；每次运行均在授权后获取私有仓库 `main` 上最近的正式发布提交，并校验发布包。业务源码及真实配置仍保留在私有仓库。

> 当前状态：公开引导脚本已提交，私有正式发布包的兼容升级尚未完成，请在兼容包发布后，先在隔离或测试服务器上安装。

## 在服务器执行

使用交互式 SSH 终端。支持 Ubuntu 22.04、24.04、26.04 和 Debian 12、13，x86_64 或 ARM64，需要运行中的 systemd 247+。先确认来源，下载入口需要 curl 和 CA 证书。精简系统可先用系统包管理器安装 curl、ca-certificates。已有本地文件可直接执行 `sudo bash install.sh`，root 可省略 sudo。

以下命令固定并校验已审核的引导脚本提交（不限制私有业务仓库的服务端版本）。兼容正式包就绪后，在 SSH 终端执行。root 环境可省略 sudo。

```bash
sudo bash -c 'set -eu; f=$(mktemp); trap "rm -f -- $f" EXIT; curl -fsSL --proto "=https" --proto-redir "=https" --retry 2 --max-time 120 https://raw.githubusercontent.com/yanbinlti-glitch/duola-install/66233ea0c9876188fe54b5fe5644eb74f5d421fc/install.sh -o "$f"; echo "222776bceda933aa00f6fb4d4f07838c6e2031b5212afa99cc1da8353f48c16d  $f" | sha256sum -c -; bash "$f"'
```

- 1 主平台。先解析域名，允许 TCP 80 和 443。按提示填写域名、证书邮箱及管理员信息。本机后端和 HTTPS 分别检查，证书签发延迟时稍后重跑。
- 2 子节点。在主平台「节点总览 → 添加节点」取得一次性注册令牌。输入平台 HTTPS 地址和令牌，令牌隐藏输入。新节点沿用自动配置，默认随机 UDP 端口，按实际需要放行并单独验证业务流量。
- 3 国内 NAT 探针。使用节点 Agent 注册，在主平台按原流程启用探针，不要加入加速线路。向导跳过 UDP 入口设置，保留已有配置。心跳不能证明业务转发成功。
- 0 退出。也可直接运行 `sudo bash install.sh main`、`sudo bash install.sh node` 或 `sudo bash install.sh probe`。验收通过后自动进入对应数字面板，探针进入子节点面板。输入 00 退出，之后用 `sudo gameboost main` 或 `sudo gameboost node` 打开。

## 授权和恢复

每台机器使用独立只读 Deploy key。优先复用当前角色更新配置，默认路径为 `/root/.ssh/gameboost_service_deploy`。已使用专用旧密钥时，首次执行可用 `sudo bash install.sh node --key /root/.ssh/id_ed25519`。仅使用 root 独占、无口令的专用密钥，勿使用个人登录密钥。脚本收紧目录和私钥权限到 0700、0600。旧配置冲突、缺失私钥或加密私钥需手动核对，不会自动替换。

授权失败时仅复制显示的 .pub 公钥到脚本指定的 GitHub 仓库 Settings → Deploy keys → Add deploy key，保持 Allow write access 关闭。输入 Y 后重测 main 读取权限。公钥与节点令牌用途不同。验证成功后会将 [GitHub 官方主机公钥](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/githubs-ssh-key-fingerprints) 加入 root 的 known_hosts。指纹变化时停止并核对公告。

连接失败检查 DNS、SSH 22 和 443。缓存位于 `/root/.gameboost-install`，含私有 Git 对象。中断后重跑原命令，复用完整对象，不支持字节级续传。缓存损坏时等向导退出后将对应 .git 子目录移至 root 私有备份处再试。已有部署可按私有文档使用本地离线更新。不要把私有地址交给第三方镜像。

需要支持向导的私有正式包。旧发布会停止，请等兼容包发布后再试。已有绑定不会自动重注册，状态异常请在 gameboost 中检查。安装并非全程原子操作，失败时会保留已安装组件、缓存和身份。服务升级及回退仍通过原管理流程操作。
