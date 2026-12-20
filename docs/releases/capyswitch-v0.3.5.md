## Windows 跨盘安装修复与最近任务续做

[下载 Windows x64 免安装版](https://github.com/dfsjiv/CapySwitch-Dev/releases/download/capyswitch-v0.3.5/CapySwitch.exe) · [换号与续任务说明](https://github.com/dfsjiv/CapySwitch-Dev/blob/capyswitch-v0.3.5/docs/resume-and-erase.md) · [自动更新与回退](https://github.com/dfsjiv/CapySwitch-Dev/blob/capyswitch-v0.3.5/docs/soft-update.md)

**开启方式**。在「设置 → 账号切换」中打开「额度用尽时自动切换」。默认关闭，升级会保留原设置。手动勾选「本次换号后续任务」可处理最近 30 分钟内符合条件的中断。

1. 修复 Windows 商店将安装目录映射到其他磁盘时，把 Codex 桌面进程误报为外部占用的问题。支持主程序名为 ChatGPT.exe 的 Codex 包。
2. 锁定换号前「最近」中的第一条未置顶本机 Codex 任务。只响应明确的额度耗尽或登录失效中断。任务已完成、手动停止或普通网络错误时不发送指令，也不会跳到更早的任务。
3. 倒计时可取消。确认其他任务已停止后，程序关闭已核实的桌面端及所属服务，等待退出，切换账号并重启。独立命令行进程仍会阻止自动关闭，解除占用后重新核对。
4. 重启后先检查账号与额度，再打开原会话并核对失败轮次。新账号仍无额度会继续找下一个。已送达的续做指令不会重复发送，长任务运行中即可确认恢复。

![换号后续做最近任务](https://raw.githubusercontent.com/dfsjiv/CapySwitch-Dev/capyswitch-v0.3.5/docs/images/resume-recent.png)

已有本 Fork 的 0.3.3 或 0.3.4 版时，从托盘退出 CapySwitch 后重新打开同一个文件即可检查升级。首次使用请把程序放在独立、可写的文件夹。签名清单会校验更新，EXE 暂无 Windows Authenticode 证书。请确认所有候选账号都有权访问任务上下文。
