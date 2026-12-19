## Windows x64 免安装版

[直接下载 CapySwitch.exe](https://github.com/dfsjiv/CapySwitch-Dev/releases/download/capyswitch-v0.3.3/CapySwitch.exe) · [功能与安全说明](https://github.com/dfsjiv/CapySwitch-Dev/blob/capyswitch-v0.3.3/docs/resume-and-erase.md) · [更新与回退](https://github.com/dfsjiv/CapySwitch-Dev/blob/capyswitch-v0.3.3/docs/soft-update.md)

基于 [GboyCode/CodexAuth 0.3.2](https://github.com/GboyCode/CodexAuth/tree/0.3.2) 的独立社区版本。首次使用时，请先在托盘退出原版。将 EXE 放到单独、可写的文件夹，今后直接打开它。原版和此版共用同一 Windows 用户的本机账号库。

- **手动换号续任务**。切换前可单次勾选。仅处理最近 30 分钟内因额度耗尽或登录失效中断的任务。核对目标账号和任务数后才重启。结果不确定时不重复发送。
- **清除本机账号**。在账号的更多菜单中核对范围并手输“确认清除”。清除当前账号会关闭 Codex，删除匹配的 `auth.json` 及可识别的本机凭据和备份。清除备用账号保留当前登录。操作无法撤销，请先保存工作。
- **自动更新**。每次正常启动检查本 Fork 的正式发布。验证签名、版本、文件大小和 SHA-256，替换后执行版本探测。离线时继续使用当前程序。无需 GitHub 登录，无需每次运行脚本。

`Update-CapySwitch.ps1` 可选，用于首次下载时验证文件。`capyswitch-windows-x64.json` 是签名清单，`SHA256SUMS.txt` 用于手动校验。本版未使用 Windows Authenticode 代码签名，系统可能显示未知发布者。

**如怀疑凭证泄露，请立即[退出所有设备](https://help.openai.com/en/articles/9243857-how-do-i-log-out-of-all-of-my-devices)。** 本机清除无法撤销远程会话，也不会删除云端账号、项目或会话记录。
