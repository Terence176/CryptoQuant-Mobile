# Flutter 手机监控端与 iOS TestFlight 发布指南（Windows 无 Mac 可用）

本目录 `mobile/` 是 CryptoQuant 云端 24h 量化服务器的 Flutter 手机监控 App（支持 iOS 与 Android）。

## 1. 功能清单
- **总览看板**：WebSocket 实时净值/当日盈亏/浮动盈亏/回撤、交互式净值曲线、当前持仓、一键暂停新开仓、带 PIN 码二次确认的紧急急停（可选平仓）。
- **策略与 AI 模型中心**：按「规则 / 机器学习 ML / 强化学习 RL」分类管理、在线启停、查看最新信号、**在线热更新调参优化**（无需重启服务），并支持从服务器模型库一键部署新模型。
- **成交与告警日志**：成交记录、委托单、风控与系统告警。
- **风控与设置**：查看全局风控上限、输入 PIN 码解锁/锁定币安实盘写权限（ARM LIVE）、解除急停。

## 2. 在 Windows 上无 Mac 打包并发布到 iOS TestFlight（推荐 Codemagic）
由于你在 Windows 上开发，推荐用 **Codemagic**（免费额度够个人开发测试用）云端 macOS 自动签名并上传 TestFlight：

1. **准备 Apple 开发者账号**（\$99/年）：
   - 在 [App Store Connect](https://appstoreconnect.apple.com) 新建一个 App，Bundle ID 填写 `com.cryptoquant.mobile`（可改成你自己的唯一 ID，并同步改 `codemagic.yaml`）。
   - 在 App Store Connect → 用户和访问 → 密钥 → 生成一个 **App Store Connect API Key（.p8）**（权限选 App Manager）。
2. **连接 Codemagic**：
   - 将本仓库推送到你的私有 GitHub / Gitee / GitLab 仓库。
   - 登录 [codemagic.io](https://codemagic.io)，导入仓库，在 **Integrations → App Store Connect** 填入刚才的 `.p8` 密钥，名称填 `codemagic_asc_key`。
   - Codemagic 会自动读取 `mobile/codemagic.yaml`，点击 **Start new build**。
3. **手机安装测试**：
   - 构建完成后会自动上传到你的 App Store Connect → **TestFlight**。
   - 在 iPhone 上安装 Apple 官方 **TestFlight** App，即可安装并体验 CryptoQuant 手机监控端。

> **iOS 网络提醒**：苹果 iOS 默认强制 HTTPS（ATS），所以腾讯云新加坡服务器建议绑定域名，Caddy 会自动申请免费 HTTPS 证书，手机登录地址填 `https://你的域名`。

## 3. 本地 Android / 模拟器调试
```powershell
cd D:\CryptoQuant\mobile
flutter pub get
flutter run
```
