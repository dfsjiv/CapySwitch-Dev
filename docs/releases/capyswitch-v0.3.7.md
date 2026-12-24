## Windows 实时额度换号与续做偏好

[下载 Windows x64 免安装版](https://github.com/dfsjiv/CapySwitch-Dev/releases/download/capyswitch-v0.3.7/CapySwitch.exe) · [功能说明](https://github.com/dfsjiv/CapySwitch-Dev/blob/capyswitch-v0.3.7/docs/resume-and-erase.md) · [自动更新与回退](https://github.com/dfsjiv/CapySwitch-Dev/blob/capyswitch-v0.3.7/docs/soft-update.md)

在「设置 → 账号切换」打开「额度用尽时自动切换」，再打开 **额度耗尽即换号**。确认当前账号的普通额度已用尽后立即倒计时。核实有可用备用账号才关闭 Codex、换号并重启。没有可用账号时保留登录，1 分钟后复查。

**这个选项不等待其他任务结束，运行中的工作可能中断。** 默认关闭，开启后暂停自动使用重置卡。独立命令行和无法确认来源的进程仍会阻止自动关闭。

![确认耗尽后显示的 5 秒提示，示例数据](https://raw.githubusercontent.com/dfsjiv/CapySwitch-Dev/capyswitch-v0.3.7/docs/images/resume-quota.png)

- 倒计时可设为 0–300 秒，点击「确定」或按 Enter 保存。新安装默认 5 秒，旧版升级保留已保存的时长。0 秒时普通 Codex 换号无法取消。用卡或切换 Antigravity 时，0 按 5 秒处理。
- 点击「取消本次」或按 Esc 可停止当前切换。同一轮耗尽不会重复弹窗。
- 换号后再核实实际额度。若新账号仍然耗尽，继续查找其他账号。只续做换号前最近一次因额度或登录失效中断的本机任务，包含后台任务。没有符合条件的中断就只换号。
- 「手动换号后自动续做」在主窗口、浮窗和托盘之间同步，重启后保留勾选。每次换号单独核实原会话，不重放上次的续做请求。

本 Fork 的 0.3.3–0.3.6 版可从托盘退出后再次启动，程序会自动检查本次更新。发布清单已签名，EXE 暂无 Windows Authenticode 证书。
