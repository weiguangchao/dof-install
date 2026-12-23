# 客户端验证

先按[服务端验证](server.md)确认 `df_game_r` 启动成功，再用 Windows 客户端完成以下步骤，每一步截图确认。通过 SSH 远程验证时，用计划任务在 PC 已登录的桌面会话中操作和截图。

1. 启动登录器，使用测试账号登录，进入选区界面，确认已部署的大区可以选择。
2. 选择大区，点击“开始游戏”，确认频道列表中出现已启动的频道。
3. 进入频道，确认停留在选角色界面且连接不中断。
4. 创建测试角色，确认提示“新建角色成功”。
5. 选择该角色开始游戏，跳过开场漫画，确认角色出现在游戏场景中。
6. 在服务器上检查频道日志，确认有测试账号的 `Inter_MonitorLoginOK`，且没有该账号的 `DisConnSig` 或任何 `SIGSEGV`：

```bash
grep -aE 'MonitorLoginOK|DisConnSig|SIGSEGV' /home/neople/game/log/<频道目录>/Log*.log | tail
```

7. 查询该频道使用的角色库（例如 `taiwan_cain`），确认测试角色已写入。部署了多个大区时，还需确认其他大区的角色库中没有该角色：

```bash
mysql -uroot -p -e "select charac_no, charac_name, m_id from <角色库>.charac_info"
```

8. 关闭游戏；远程验证时，删除创建的计划任务和临时文件。

以上步骤全部通过即说明客户端验证成功。
