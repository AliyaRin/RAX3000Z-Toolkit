# RAX3000Z Toolkit

> 中国移动 RAX3000Z（中兴 ZXW 固件）一键脚本：开启 FTP、关闭省平台云控插件、禁用 OTA。  
> 仅用于你拥有或获授权管理的设备。操作有风险，请先阅读全文。

## 适用设备

- 设备：中国移动 **RAX3000Z**（ZTE/中兴 ZXW 平台）
- 固件：`RAX3000-ZXW.ZD.xx`
- 脚本会检查 `/etc/device_info` 里的 `CMS_SOFT_VERSION` 是否以 `RAX3000-ZXW.` 开头
- **不适用**：RAX3000M、RAX3000Z 增强版、MTK 平台机型、其他运营商版本
- 实测环境：`RAX3000-ZXW.ZD.03`，硬件 `HV4.0.0`，插件目录 `/bin/network_212`
- 参考也适用于 `/bin/network_151` 等旧版插件目录（脚本会自动识别）

> 本脚本运行在路由器内部（Telnet 的 root shell），不是电脑端安装器。  
> 需要你先手动打开 Telnet。

## 功能

- [x] 开启 FTP 文件服务器（默认 `root/root`，可自定义；位置 `/`）
- [x] 运行时禁用省平台云控插件：
  - 用 `mount --bind` 把空文件覆盖到插件二进制上
  - 杀掉 `managePlugin`、`dpiPlugin`、`vasdocker` 等进程
- [x] 清空 AHSAP 里的云端设备令牌（`ifa_deviceToken`、`if5_token`、`if5_workkey`）
- [x] 清空省平台地址（`NetWorkingDevInfo` 的 `PlatIP` / `TcpPlatIP`）
- [x] 创建 `/versionbackup/fota_close`，重启后仍禁用 OTA
- [x] 备份首次运行时的原始配置，支持 `--restore` 回滚
- [x] 生成 `/userconfig/rax3000z_reapply.sh`，重启后可重新封杀云控进程
- [x] 可选 `--reboot` 自动重启

## 重要警告

1. **FTP 默认是 `root/root`，且根目录为 `/`**。  
   这等于把整个根文件系统交给能访问 21 端口的设备。能改强密码就改：
   ```sh
   FTP_PASS='YourStrongPassword' sh /tmp/install.sh
   ```
   只允许 LAN 访问：
   ```sh
   FTP_WAN=0 FTP_PASS='YourStrongPassword' sh /tmp/install.sh
   ```
2. **禁用云控/OTA 会影响**：移动爱家 App、Andlink/Mesh、远程管理、自动配置、自动升级。  
   清空 AHSAP 令牌可能让 App 绑定失效。请确认你不需要这些功能。
3. 修改系统配置有风险，可能导致功能异常或失去保修。请先备份。  
   本脚本不会刷机、不会改地区码、不会自动重置路由器。
4. 原帖第 4 节是回复可见；本脚本基于原帖可见的回帖方法，并额外加入 AHSAP 令牌清理和 `fota_close`。  
   如果原帖隐藏部分有更完整的持久化方案，欢迎补充 PR。

## 准备工作

### 1. 打开 Telnet

浏览器访问：

```text
http://192.168.10.1/ch/telnet.html
```

打开 Telnet 开关。然后登录路由器：

```text
telnet 192.168.10.1
```

常见账号（ZD.03/ZD.06）：

```text
CMCCAdmin / wE%AnmFq
```

> ZD.02 等旧版本的默认密码可能不同  
> 如果你改过 Telnet 密码，请使用你自己的。

登录后确认是 root：

```sh
id
```

应显示 `uid=0(root)`。

> 如果设备接在上级路由下面，Telnet 可能只在路由器的 WAN IP 上监听（例如 `192.168.1.2`），而不是 `192.168.10.1`。用实际能访问到的管理 IP。

### 2. 上传 `install.sh`

**方法 A：路由器能联网**

```sh
curl -fsSL https://raw.githubusercontent.com/AliyaRin/RAX3000Z-Toolkit/main/install.sh -o /tmp/install.sh
```

如果 HTTPS 证书报错，可临时改用 `curl -k -fsSL ...`，或使用方法 B。

**方法 B：电脑起临时 HTTP 服务**

电脑和路由器同一网络。电脑上：

```sh
python3 -m http.server 8000
```

路由器 Telnet 里（把 `192.168.1.100` 换成电脑 IP）：

```sh
curl -o /tmp/install.sh http://192.168.1.100:8000/install.sh
```

确保电脑防火墙放行 8000 端口，且路由器能访问电脑 IP。

### 3. 运行

先看帮助：

```sh
sh /tmp/install.sh --help
```

直接执行（推荐先设置强 FTP 密码）：

```sh
FTP_PASS='YourStrongPassword' sh /tmp/install.sh
```

执行后自动重启：

```sh
FTP_PASS='YourStrongPassword' sh /tmp/install.sh --reboot
```

默认行为：
- FTP 开启，账号 `root`，密码 `root`
- FTP 同时允许 WAN / LAN
- 清空 AHSAP 云端令牌
- 清空省平台 IP
- 禁用 OTA
- 不自动重启（除非加 `--reboot`）

## 参数

| 环境变量 | 默认 | 说明 |
|---|---|---|
| `FTP_USER` | `root` | FTP 用户名 |
| `FTP_PASS` | `root` | FTP 密码，**强烈建议修改** |
| `FTP_WAN` | `1` | `1` 允许 WAN 访问 FTP；`0` 仅 LAN |
| `FTP_LAN` | `1` | `1` 允许 LAN 访问 FTP |
| `CLEAR_CREDENTIALS` | `1` | `1` 清空 AHSAP 云端令牌和插件列表；`0` 保留（可能让 App/Mesh 恢复，但云控也可能重连） |
| `FORCE` | `0` | `1` 跳过固件型号检查（危险，不建议） |
| `BACKUP_DIR` | `/userconfig/rax3000z_backup` | 首次运行备份目录 |

命令行选项：

| 选项 | 说明 |
|---|---|
| `--reboot` | 完成（或恢复）后自动重启 |
| `--restore` | 从备份恢复用户配置并删除 `fota_close` |
| `--help` | 显示帮助 |

## 重启后必须做的事

重启后：

- FTP 配置仍然有效
- `/versionbackup/fota_close` 仍然存在，OTA 仍禁用
- AHSAP 云端令牌仍然为空

但：

1. **Telnet 会被关闭**（非地区码 0 的固件行为）。重新打开：
   - 浏览器再次访问 `http://192.168.10.1/ch/telnet.html`；或
   - 电脑执行 RPC（无需登录）：
     ```sh
     curl -s -X POST http://192.168.10.1/rpc \
       -H 'Content-Type: application/json' \
       -d '{"jsonrpc":"2.0","id":1,"method":"telnet_setting","params":{"src_type":1,"TS_Enable":1}}'
     ```
2. **重新封杀云控进程**（bind-mount 不会跨重启保留）：
   ```sh
   sh /userconfig/rax3000z_reapply.sh
   ```

> 不运行 `reapply` 也可以：云控进程会回来，但设备令牌已清空，通常无法重新建立控制连接。  
> 这里的“通常”取决于运营商平台是否会重新下发凭据；要保证进程被杀掉，重启后请运行 `reapply`。

## FTP 连接

- 路由器 LAN：`192.168.10.1:21`（或你修改后的 LAN IP）
- 从 WAN/上级网络：`<路由器 WAN IP>:21`，例如 `192.168.1.2:21`
- 账号：你设置的 `FTP_USER` / `FTP_PASS`
- 根目录：`/`
- WinSCP 中选择协议 **FTP**（不是 SFTP），端口 21

如果连不上：
1. 确认已重启（FTP 服务在重启后监听）
2. 确认 `FTP_WAN=1`（从 WAN 侧连接时）
3. 确认用户名密码
4. 在 Telnet 里检查：
   ```sh
   netstat -ltnp | grep 21
   sidbg 1 DB p FTPServerCfg | grep FtpEnable
   ```

## 回滚

### 一键恢复

```sh
sh /tmp/install.sh --restore --reboot
```

脚本会恢复：

```text
/userconfig/rax3000z_backup/db_user_cfg.xml
/userconfig/rax3000z_backup/ahsap_cfg
```

并删除：

```text
/versionbackup/fota_close
```

重启后 bind-mount 自动消失，FTP 配置、云控令牌、省平台地址、OTA 状态回到首次运行前的备份状态。

### 手动恢复

```sh
cp /userconfig/rax3000z_backup/db_user_cfg.xml /userconfig/cfg/db_user_cfg.xml
cp /userconfig/rax3000z_backup/ahsap_cfg /userconfig/ahsap_cfg
rm -f /versionbackup/fota_close
reboot
```

注意：备份是**首次运行**时的状态，后续再次运行脚本不会覆盖它。  
如果首次运行前没有备份（例如手动改过配置后又运行了本脚本），`--restore` 只能恢复到你第一次运行本脚本时的状态。

## 常见问题

**Q：脚本报 `unsupported firmware`？**  
A：它只支持 `RAX3000-ZXW.*`。如果你的固件不是这个前缀，先不要运行。`FORCE=1` 会跳过检查，但风险自负。

**Q：`sidbg: not found`？**  
A：你没有登录到路由器的 root shell，或者 PATH 不完整。确认 `id` 是 `uid=0(root)`。

**Q：脚本运行到 `Disabling cloud plugin` 后失败？**  
A：检查 `/bin/network_*` 是否存在对应插件目录。可以手动执行：
```sh
ls -l /bin/network_*/
```

**Q：重启后云控又回来了？**  
A：是的，bind-mount 不会持久化。请重新打开 Telnet 后运行：
```sh
sh /userconfig/rax3000z_reapply.sh
```

**Q：为什么 `ps` 里还有 `start.sh`、`pluginDaemon`？**  
A：这两个是本地插件框架，不负责云端连接。真正建立云控连接的是 `managePlugin`，脚本会把它和 `dpiPlugin`、`vasdocker` 一起停掉。

**Q：清空 AHSAP 令牌会影响什么？**  
A：可能影响移动爱家 App 绑定、Andlink/Mesh 等云功能。如果只想临时禁用云控、保留 App/Mesh，可设置 `CLEAR_CREDENTIALS=0`；但这样重启后云控可能重新连上，需要用 `reapply` 再杀进程。

**Q：重启后 FTP 不监听？**  
A：确认已经重启；确认 `FTP_WAN` 设置；用 `netstat -ltnp | grep 21` 检查。首次启用 FTP 需要重启。

**Q：我想要 Telnet 重启后自动保持？**  
A：原帖的做法是把地区码改为 0 或 999，但这会**重置路由器**。本脚本没有修改地区码，所以没有自动做这件事。

## 文件

- `install.sh` — 路由器端一键脚本
- `README.md` — 本教程

脚本运行后会在路由器上额外生成：

- `/userconfig/rax3000z_reapply.sh` — 重启后再次禁用云控
- `/userconfig/rax3000z_backup/` — 首次运行时的备份

## 参考与致谢

- 恩山无线论坛原帖：[移动RAX3000Z 开启Telnet 开启FTP服务器 禁用省平台云控插件 禁用OTA升级 修改地区](https://www.right.com.cn/forum/thread-8482641-1-1.html)
- 帖子中可见的回帖方法（`mount --bind` + kill）以及 `passwd`、`sudadou` 等用户的分享
- RAX3000Z 默认 Telnet 密码的公开记录：[RAX3000Z路由器开启telnet功能并在互联网侧实现持久化控制](https://www.cnblogs.com/0day-li/p/19818768)
- `/versionbackup/fota_close`、`/userconfig/ahsap_cfg` 云令牌位置来自对 ZXW 固件的检查

## 免责声明

本脚本仅供研究与个人设备维护使用，严禁用于任何违法违规用途。  
修改系统配置存在风险，可能导致设备损坏、功能异常、失去官方保修或无法接收更新。  
作者不对使用本脚本造成的任何直接或间接损失负责。使用前请确认风险并备份。
