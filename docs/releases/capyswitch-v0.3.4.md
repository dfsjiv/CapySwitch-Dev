## 新账号也没有额度时，继续换号

[下载 Windows x64 免安装版](https://github.com/dfsjiv/CapySwitch-Dev/releases/download/capyswitch-v0.3.4/CapySwitch.exe) · [续任务与清除说明](https://github.com/dfsjiv/CapySwitch-Dev/blob/capyswitch-v0.3.4/docs/resume-and-erase.md) · [自动更新与回退](https://github.com/dfsjiv/CapySwitch-Dev/blob/capyswitch-v0.3.4/docs/soft-update.md)

已使用本 Fork 的 0.3.3 版时，从托盘完全退出后重新打开即可自动检查并升级。首次使用请退出原版，把本版放在独立、可写的文件夹内。两个版本共用本机账号库。

- 在面板勾选「本次换号后续任务」或在浮窗勾选「续任务」。只处理最近 30 分钟内符合条件的额度耗尽或登录失效中断。请确认所选账号和备用账号可以访问原会话内容。
- 切换后再次核对额度。若仍不足，查找下一个可用账号。每次再换号前都显示目标账号和任务数，点「取消本次」或按 Esc 可停止。倒计时期间用光额度的候选账号会被跳过。
- 本次手动续做不会重复选择已切过的账号，不消耗额度重置卡。找不到可用账号时停止并提醒。普通手动切换不受影响。
- 刚发出的续做指令若因额度不足被明确拒绝，只有在核实原指令、失败时间和当前额度后才继续换号。手动停止、普通错误或发送结果不确定时不会自动重发。

![继续换号的倒计时示例](https://raw.githubusercontent.com/dfsjiv/CapySwitch-Dev/capyswitch-v0.3.4/docs/images/resume-countdown.png)

本版保留输入「确认清除」的两步提醒。清除活动账号会关闭 Codex，删除匹配的本机登录文件与可识别的账号副本。**此操作不可撤销，疑似泄露时还应[退出所有设备](https://help.openai.com/en/articles/9243857-how-do-i-log-out-of-all-of-my-devices)。**

发布清单使用 RSA 签名，软件更新会核验版本、长度与 SHA-256。EXE 无 Windows Authenticode 证书。可选的 PowerShell 脚本用于首次验证和下载，日常使用无需执行脚本或登录 GitHub。
