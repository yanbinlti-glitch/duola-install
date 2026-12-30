# Duola 一键部署

在目标服务器的交互式 SSH 终端执行下方一行。命令固定引导脚本提交并校验 SHA-256。每次运行都从私有仓库 main 的第一父链定位最近一次正式清单提交，检出并校验完整发布包。无需填写服务端版本。未知安装接口或校验失败会停止，不会改装更早版本。

支持 Ubuntu 22.04、24.04、26.04 和 Debian 12、13，x86_64 或 ARM64，运行中的 systemd 247+。下载需要 curl 和 CA 证书。root 登录时可去掉 sudo。

```bash
sudo bash -c 'set -eu; f=$(mktemp /tmp/duola.XXXXXXXX); trap "rm -f -- $f" EXIT; curl -qfsSL --proto "=https" --proto-redir "=https" --retry 2 --max-time 120 https://raw.githubusercontent.com/yanbinlti-glitch/duola-install/726da16583ae968eb29c6c7346c11b562bf2d54c/install.sh -o "$f"; echo "efd8a9b7a26061b4b0269535b8991c6c4727838ee2938eeb6c36c372eee04107  $f" | sha256sum -c -; bash "$f"'
```

## 选择角色

安装菜单按行显示，兼容输入 01、02、03、00，也支持原来的 1、2、3、0。

- **01 安装主平台**。先解析域名，放行 TCP 80、443，准备证书邮箱和管理员信息。
- **02 安装子节点**。在主平台添加节点，准备 HTTPS 地址和对应的一次性注册令牌。普通节点会配置 UDP 转发，按线路需要放行实际端口。
- **03 安装国内 NAT 探针**。仅支持具备探针模式的向导包。旧包会在调用安装器前停止，勿为绕过限制改选 02。已有节点 Agent 可在主平台启用探针，不加入加速线路。心跳不能证明 UDP 业务可用。
- **00 退出**。已下载脚本也可运行 `sudo bash install.sh`，或追加 `main`、`node`、`probe`。

**兼容模式**会准备程序和更新组件，自动打开数字面板。新主平台选 **02** 初始化，新子节点选 **02 → 1** 连接。进入面板不代表服务已上线。已有环境先选 **08** 查看状态，勿重复注册。

**向导模式**会继续初始化或绑定，通过服务检查后进入面板。输入 **00** 退出，以后运行 `sudo gameboost main` 或 `sudo gameboost node`。

## 授权与恢复

每台机器只使用独立、无口令的只读部署密钥。优先复用已有更新配置，默认路径为 `/root/.ssh/gameboost_service_deploy`。首次使用专用旧密钥时可运行 `sudo bash install.sh node --key /root/.ssh/id_ed25519`。不要使用个人登录密钥。已有配置冲突时先核对，脚本不会覆盖已有私钥。

若提示授权，只复制显示的公钥到指定私库 Settings → Deploy keys → Add deploy key，保持 Allow write access 关闭，输入 Y 重新验证。不要上传私钥。节点注册令牌仅用于连接主平台。

连接异常检查 DNS 和出站 SSH 22、443。脚本核对 [GitHub 官方主机公钥](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/githubs-ssh-key-fingerprints)，验证成功后加入 root 的 known_hosts。指纹异常请停止并核对。网络恢复后重跑原命令可复用已完成的 Git 对象，不支持字节级续传。缓存位于 `/root/.gameboost-install`，含私有数据，不要公开。

## 核验

下载到本地后可执行 `bash -n install.sh` 和 `sha256sum install.sh`，核对上方摘要。部署后分别验证主平台本机及公网 HTTPS 的 /healthz，或核对节点绑定、最新心跳和业务实测结果。升级与回退使用原管理流程。
