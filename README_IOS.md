# LivePhotoImporter — 最小化 iOS PhotoKit 导入伴侣（支持纯 Windows 零 Mac 构建安装）

本目录是一个**完全独立、不含任何视频/图片素材**的极简 SwiftUI 工程，只包含 3 个 Swift 源码文件与自动构建配置，专门用来在 iPhone 上调用苹果官方 PhotoKit `PHAssetCreationRequest`（`.photo` + `.pairedVideo`），将 Windows 本地生成的 `.HEIC` + `.MOV` 真正写入 iPhone「照片」图库。

---

## 纯 Windows（无 Mac）安装步骤：GitHub Actions + Sideloadly

> **隐私说明**：推送到 GitHub 的**仅仅是本目录（`ios-importer/`）里的空白源码**，`.gitignore` 已屏蔽所有视频/图片文件；你的 Firefly 视频与生成的 HEIC/MOV **全程留在本地局域网，绝不上传外网**。
>
> **关于 7 天签名**：7 天到期的是本导入工具 App 本身；**已经写入 iPhone「照片」图库的 Live Photo 与锁屏壁纸永久有效**，7 天后卸载本 App 也完全不受影响。以后若要导入新壁纸，用**同一个免费 Apple ID** 重签一次即可，没有次数上限。

### 第 1 步：把 `ios-importer/` 推到你的免费 GitHub 仓库（自动编 `.ipa`）

1. 在 GitHub 网页新建一个空仓库（Public 或 Private 均可，例如 `livephoto-importer-ios`，**不要**勾选 Add README）。
2. 在 Windows PowerShell 里**只进入 `ios-importer` 子目录**并推送（绝不推送外层素材目录）：
   ```powershell
   cd "c:\Users\Ayaka\Documents\Antigravity\Antigravity-project\live wallpaper\livephoto-builder\ios-importer"
   git init -b main
   git add .
   git status   # 确认列表里只有 .swift / Info.plist / project.yml / build-ipa.yml / README / .gitignore
   git commit -m "Initial LivePhotoImporter SwiftUI source"
   git remote add origin https://github.com/<你的用户名>/<仓库名>.git
   git push -u origin main
   ```
3. 打开 GitHub 仓库顶部的 **Actions** 页面，等待 **Build Unsigned iOS IPA** 运行完成（约 2–3 分钟，官方免费 macOS 节点自动编译）。
4. 点进这次成功的运行记录，在底部 **Artifacts** 处下载 **`LivePhotoImporter-unsigned-ipa`**，解压得到 **`LivePhotoImporter-unsigned.ipa`**。

### 第 2 步：在 Windows（幻 16）上用 Sideloadly 免费装到 iPhone

1. 在电脑安装 Apple 官方桌面版（**非微软商店版**）的 iTunes / iCloud 驱动（按 Sideloadly 官网指引）。
2. 从官网 `https://sideloadly.io` 下载并安装免费 Windows 版 **Sideloadly**。
3. 用数据线把 iPhone 17 连到幻 16，解锁手机并点「信任此电脑」；在 iPhone「设置 > 隐私与安全性 > **开发者模式**」开启开发者模式并按提示重启。
4. 打开 Sideloadly：
   - 把刚解压的 **`LivePhotoImporter-unsigned.ipa`** 拖进 IPA 图标框；
   - 填入你的免费 Apple ID 邮箱，点击 **Start**，按提示输入密码和二次验证码，等待提示 `Done.`。
5. 在 iPhone 打开「设置 > 通用 > **VPN 与设备管理**」，点击你的 Apple ID 开发者证书并选择「**信任**」。

### 第 3 步：局域网一键导入 Firefly Live Photo 到相册（全程本地 Wi-Fi）

1. 确认 iPhone 和幻 16 连在同一个 Wi-Fi 下。
2. 在幻 16 打开 PowerShell，启动本地局域网传输服务：
   ```powershell
   cd "c:\Users\Ayaka\Documents\Antigravity\Antigravity-project\live wallpaper\livephoto-builder"
   python src\livephoto_cli.py serve --dir output\IMG_FIREFLY_V1_BASELINE
   ```
   终端会打印类似：`LAN URL : http://192.168.x.x:8765/`。
   > 若手机访问超时，请临时放行 Windows 防火墙对 Python 的「专用网络」入站连接。
3. 在 iPhone 打开 **LivePhoto Importer**：
   - 在 **Mode 1** 输入框填入终端打印的 `http://192.168.x.x:8765`；
   - 点击 **Pull Pair & Import to Photos**，弹出「本地网络」和「照片」权限时点**允许**；
   - 查看下方日志：出现 `SUCCESS!` 且 `Verified PHAsset.mediaSubtypes.contains(.photoLive) = true` 即表示 iOS 已原生入库为 Live Photo！
4. 打开 iPhone 原生「照片」App，按 [compatibility_matrix.md](../docs/compatibility_matrix.md) 的 4 项真机清单测试（图库单一项目、LIVE 标识、长按播放、锁屏动态壁纸）。

---

## 如果以后有 Mac + Xcode

也可以直接在 Mac 上运行 `xcodegen generate` 打开工程，在 Signing & Capabilities 选自己的 Apple ID Team，点击 Run (⌘R) 直接装机。
