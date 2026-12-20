## Windows 后台任务续做和备用账号额度核验

[下载 Windows x64 免安装版](https://github.com/dfsjiv/CapySwitch-Dev/releases/download/capyswitch-v0.3.6/CapySwitch.exe) · [功能说明](https://github.com/dfsjiv/CapySwitch-Dev/blob/capyswitch-v0.3.6/docs/resume-and-erase.md) · [更新与回退](https://github.com/dfsjiv/CapySwitch-Dev/blob/capyswitch-v0.3.6/docs/soft-update.md)

- 自动切换按实际中断时间选择一条本机任务。后台任务因额度耗尽或登录失效而中断时，即使前台会话排在“最近”第一条，也能找到原会话。手动勾选续做仍只检查第一条未置顶的本机任务。
- 账号按 ID 识别。第一行可以是当前账号或备用账号。优先核验预计有额度的账号，旧的耗尽记录会复查。倒计时显示目标账号及已核实的最低剩余百分比。额度不够、身份变化或无法确认时，继续检查其他账号。
- 其他任务运行中或仍有排队消息时暂缓切换。后台倒计时遇到休眠或加载超时会重新核验并倒计时。点击“取消本次”或按 Esc 仍会停止本次恢复。
- 首次切换前若没有可用账号，自动模式每分钟重新检查。关闭 Codex 前核准原任务，重启后验证新账号的实际额度，只在原会话发送一次继续指令。

![换号前显示备用账号和可用百分比，示例数据](https://raw.githubusercontent.com/dfsjiv/CapySwitch-Dev/capyswitch-v0.3.6/docs/images/resume-recent.png)

已有本 Fork 的 0.3.3 至 0.3.5 版时，退出托盘里的 CapySwitch 再重新打开即可自动检查升级。设置保持不变。请确保备用账号均获准访问原项目和会话。更新清单已签名，EXE 暂无 Windows Authenticode 证书。
