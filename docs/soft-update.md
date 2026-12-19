# Windows x64 自动更新与发版

## 第一次使用

在托盘完全退出原版，在单独、当前用户可写的文件夹里保存 [CapySwitch.exe](https://github.com/dfsjiv/CapySwitch-Dev/releases/latest/download/CapySwitch.exe)。以后固定打开这个文件。原版和此前未内置本更新器的开发版需要手动切换一次。若使用开机启动，请在启动应用设置中核对快捷方式，避免同时运行两个版本。

也可从 [Releases](https://github.com/dfsjiv/CapySwitch-Dev/releases/latest) 下载 [Update-CapySwitch.ps1](https://github.com/dfsjiv/CapySwitch-Dev/releases/latest/download/Update-CapySwitch.ps1)，查看来源和脚本后，在脚本所在目录打开 PowerShell。Windows PowerShell 5.1 和 PowerShell 7 均可使用。若系统限制脚本执行，可直接下载 EXE。

```powershell
# 查看签名清单，无需登录 GitHub
.\Update-CapySwitch.ps1 -CheckOnly

# 在脚本旁的 CapySwitch-Portable 文件夹安装，验证后保持关闭
.\Update-CapySwitch.ps1 -NoLaunch

# 指定一个独立的可写目录，验证后打开程序
.\Update-CapySwitch.ps1 -InstallDir 'D:\Apps\CapySwitch-Dev'
```

脚本会拒绝覆盖其他应用、降级或替换正在运行的本版本。重新下载同版本时，若现有文件与清单不符，改用空目录。正常启动程序会访问本机 Codex 账号库，检查及更新命令不会打开该账号库。程序需要 WebView2 运行时。

## 启动时会发生什么

1. 正常启动时，原生更新器在打开账号库前匿名获取 [签名清单](https://github.com/dfsjiv/CapySwitch-Dev/releases/latest/download/capyswitch-windows-x64.json)。只连接 GitHub 及其发行文件服务。更新请求不携带 GitHub 令牌、Codex 凭据或会话内容。
2. 内置 RSA 3072 位公钥验证签名，限定仓库、Windows x64、清单格式和稳定版本号。只有更高版本才会下载。下载地址由程序按标签推导，清单不接受任意 URL。清单上限 16 KiB，主程序上限 64 MiB。
3. 只下载一个完整 EXE，无需运行安装器或重新编译。前台下载可取消。程序在同目录写临时文件，校验长度和 SHA-256，调用 Windows ReplaceFileW 保存旧程序，再次校验并检查新程序能否启动且返回预期版本。失败时尝试恢复原程序。已在托盘运行时不会为更新强退。
4. 更新成功后以原来的启动选项打开新版本。启动前后只替换程序，更新流程不会迁移或清除账号。旧 EXE 通常保留为 `CapySwitch.exe.capyswitch-previous`。旁边的 `.capyswitch-lock` 文件用于协调多个进程，可以保留。
5. 在「设置 → 关于 CapySwitch」可查看启动结果并手动检查。持续运行时每 24 小时尝试在窗口可见时复查，完全退出后再启动才执行安装。网络不可用时继续使用本机程序，下一次正常启动会再查。

此渠道只发布 Windows x64 免安装版。上游、macOS 和其他架构的发布流程独立。发布清单使用 RSA PKCS#1 v1.5 与 SHA-256。EXE 没有 Windows Authenticode 证书。首次获取时请核对发布者和仓库，公钥只在获得可信客户端或核验脚本后才能发挥作用。

## 临时跳过与回退

- 单次跳过可运行 `.\CapySwitch.exe --skip-update`。需要暂停多次时，在程序旁建空文件 `CapySwitch.exe.no-update`，移走它即可恢复自动更新。
- 若更换后不兼容，先从托盘退出。在同目录建立上述暂停文件，将当前 EXE 改名保留，再把自己确认过来源的 `CapySwitch.exe.capyswitch-previous` 复制成 `CapySwitch.exe`。如果此前使用安装脚本手动升级，可查看脚本输出中的旧文件位置。
- 若目录不可写或发现文件校验异常，先使用旧程序并检查更新源。可将可信版本重新下载到空目录。疑似账号泄露时还需[退出所有设备](https://help.openai.com/en/articles/9243857-how-do-i-log-out-of-all-of-my-devices)。

### 无界面检查

```powershell
$process = Start-Process -FilePath .\CapySwitch.exe -ArgumentList '--check-update' -WindowStyle Hidden -Wait -PassThru
$process.ExitCode
```

| 参数 | 成功返回码 | 作用 |
| --- | --- | --- |
| `--check-update` | 0 当前或更高，10 有新版本 | 仅检查在线清单 |
| `--update-only` | 0 无需更新，11 已更新 | 在程序完全退出时执行，不打开账号面板 |
| `--verify-update` | 0 校验通过 | 校验同目录清单、当前文件和版本，全程离线 |

返回码 2 表示检查或安装失败，3 表示已有实例占用，4 表示当前模式禁止更新。`--smoke-test` 默认隔离且不联网检查更新。只有明确同时指定 `--with-update-check` 才会在隔离界面测试前执行真实更新，请只用于测试副本。

## 从源码构建

使用 Node.js 24、Rust MSVC 工具链（含 rustfmt 和 Clippy）、Visual Studio C++ 构建工具、Windows SDK、PowerShell 7 和 Chrome 或 Playwright Chromium。在仓库根目录执行以下命令。

```powershell
pwsh -NoProfile -File scripts/windows-local.ps1 -Task All
```

`Verify` 运行格式、Clippy、UI 资源、Rust 测试和主面板、浮窗交互测试。`Build` 生成 `release` 下的 EXE 与 NSIS 安装包。`Smoke` 使用隔离配置启动已构建的 EXE。`All` 依次执行三项。临时目录、下载缓存和测试数据位于项目内。脚本找不到编译器时可指定 `-VisualStudioRoot`，也可将 Visual Studio 安装根目录单独写在 `.local-build/visual-studio-root.txt`。

本地 NSIS 安装包沿用上游的安装标识，可能升级已安装的版本。需要保留原版时使用单独的免安装 EXE。自行构建的 Windows x64 正式版沿用本 Fork 的更新源。只进行本地开发时可用 `npm run dev`，或为测试副本添加暂停文件。

## 维护者发布新版本

用户电脑只需下载一次。每次发版由有写权限和本机签名密钥的维护者执行。普通提交和上游 PR 不会触发自动发版。

1. 在 `feature/capyswitch-soft-update` 分支完成改动，运行 `node scripts/set-version.js 0.3.5`（替换为新版本号），同步 npm、Tauri、Cargo 及锁文件。
2. 编写 `docs/releases/capyswitch-v0.3.5.md`，检查实际改动后提交。确保 `fork` 远程指向 `https://github.com/dfsjiv/CapySwitch-Dev.git`，GitHub CLI 已登录。不要将凭据、私钥、构建目录或账号文件加入 Git。
3. 在原发布机、原 Windows 用户下运行以下命令。不带 `-Publish` 时只构建、测试和签名，不推送。

```powershell
pwsh -NoProfile -File scripts/Publish-Update.ps1 -Publish
```

脚本检查干净的工作区、版本和标签，执行完整测试与构建，签名后由新程序离线验证自己。只推送上述分支到 Fork，并在该提交创建 `capyswitch-vX.Y.Z` 正式发布。上传列表只有 `CapySwitch.exe`、`Update-CapySwitch.ps1`、`capyswitch-windows-x64.json` 和 `SHA256SUMS.txt`。已发布的版本不可用此脚本覆盖，修复请发新版本。

4. 用另一份旧测试副本执行 `--check-update` 和 `--update-only`，再次检查应返回 0。核对下载后的版本、哈希和旧版回退文件。

签名私钥以 Windows DPAPI 当前用户范围加密存放在 `.git/capyswitch-signing/release.dpapi`，不参与 Git 同步。请保护原机器、用户配置和加密密钥文件。仅重新克隆公开仓库无法恢复签名能力。丢失密钥后需重新建立信任并手动分发新版，旧客户端不会自动接受新公钥。`Initialize-UpdateKey.ps1` 仅用于建立独立新渠道，已固定公钥时拒绝重建。新渠道还需同步脚本中的公钥和所有仓库地址。

## 代码入口

[更新与回退](../src-tauri/src/soft_update.rs) · [下载进度](../src-tauri/src/soft_update/progress.rs) · [验证测试](../src-tauri/src/soft_update/tests.rs) · [下载脚本](../scripts/Update-CapySwitch.ps1) · [发布脚本](../scripts/Publish-Update.ps1) · [上游发布渠道](releases/channels.md)

相关接口见 [GitHub Release 下载地址规则](https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases)、[Windows 文件替换](https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-replacefilew)、[Windows 用户数据保护](https://learn.microsoft.com/en-us/dotnet/api/system.security.cryptography.protecteddata) 和 [ring 签名验证](https://docs.rs/ring/latest/ring/signature/index.html)。
