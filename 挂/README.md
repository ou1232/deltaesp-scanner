# DeltaScanner — 三角洲内存扫描器

一个 TrollStore 能直接装的 iOS app，用来在 iPad 上**对着运行中的三角洲游戏扫内存**，
找出血量、坐标等数值的真实地址。

## 它干什么

1. 找到三角洲进程（com.tencent.tmgp.dfm）
2. `task_for_pid` + `mach_vm_read` 读它的内存
3. 你在游戏里看到血量 100，就输入 100 点「首次扫描」
4. 掉血到 75，再输入 75 点「再次过滤」
5. 剩下的地址就是血量真正所在的位置

## 已验证的权限设计

`entitlements.plist` 里带的是老米饭 MobileStore 同款通行证：

- `com.apple.private.task_for_pid-allow` — 允许拿别的进程的任务端口
- `com.apple.private.security.no-sandbox` — 不沙盒
- `platform-application` — 平台应用权限

## 编译（WSL + Theos）

```bash
make package          # 出 .deb
make                  # 出 .app，在 .theos/_/Applications/
```

打 IPA（TrollStore 要这个）：

```bash
bash pack_ipa.sh
```

产物：`DeltaScanner.ipa`，丢进 TrollStore 安装。

## 已知限制

- 游戏若有反调试（PT_DENY_ATTACH），`task_for_pid` 会失败，界面会提示
- 首次扫描要遍历几 GB 内存，慢是正常的（30 秒~几分钟）
- 扫出来的是**绝对地址**，不是偏移。要填进 DeltaESP 还得减去 actor 基址，
  或者继续用「过滤」把地址逼到唯一一个，再看它相对什么结构
