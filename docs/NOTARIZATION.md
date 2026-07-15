# 签名、公证与分发完全指南（面向新人）

这份文档从零讲清楚：怎样把 AutoClipType 打包成一个「同事双击就能用、不被 macOS 拦」的 app。既包含**在你自己电脑上手动做**，也包含**用 GitHub Actions 自动做**。即使你从没接触过 Apple 签名体系，跟着做也能成。

---

## 0. 先搞懂：为什么要签名和公证？

macOS 有个把关机制叫 **Gatekeeper**。别人从网上/聊天工具/AirDrop 收到一个 app 时，Gatekeeper 会检查它：

- 没签名 / 来路不明 → 直接拦下，提示「无法打开，因为无法验证开发者」，普通用户基本就放弃了。
- 有 **Developer ID 签名** + **通过 Apple 公证** → 放行，双击即可用。

所以「签名 + 公证」是把 app 分发给别人的标准姿势。两件事：

- **签名（codesign）**：用你的证书给 app 盖章，证明「这是我做的，且之后没被篡改」。
- **公证（notarization）**：把 app 上传给 Apple 扫一遍恶意代码，通过后 Apple 发一张「票据」。再用 `stapler` 把票据**订到** app 上，这样对方即使离线也能通过检查。

> ⚠️ AutoClipType 因为要模拟全局键盘输入，**不能启用 App Sandbox**，因此也**无法上架 Mac App Store**。原因见 [README 的「为什么无法启用 App Sandbox」](../README.md)。走 Developer ID + 公证是这类工具的唯一正规分发路径。

---

## 1. 名词速查（看不懂时回来查）

| 名词 | 一句话解释 |
| --- | --- |
| **Apple Developer Program** | Apple 的付费开发者计划，99 美元/年。签名 + 公证都需要它。 |
| **Team ID** | 你开发者账号的团队编号，形如 `4M56H5UB5R`。本项目就是这个。 |
| **Developer ID Application 证书** | 用来给「分发到 Mac App Store 之外」的 app 签名的证书。**本指南全程用它。**（注意别和 `Developer ID Installer`、`Apple Development` 等混淆。） |
| **私钥（private key）** | 证书配套的密钥，藏在你的钥匙串里。**证书 + 私钥缺一不可**，导出时要一起导出。 |
| **`.p12`** | 把「证书 + 私钥」打包成的一个文件，方便搬到别的机器（比如 CI）。导出时会让你设一个密码保护它。 |
| **app 专用密码（app-specific password）** | 为「公证」这类自动化场景单独生成的密码，**不是**你的 Apple ID 登录密码。可随时撤销。 |
| **公证（notarization）** | 把 app 交给 Apple 扫描并盖章的过程。工具是 `notarytool`。 |
| **stapler** | 把公证票据「订」到 app 上的命令，让离线也能验证。 |
| **Gatekeeper** | macOS 的放行/拦截机制。`spctl` 命令可以本地模拟它的判定。 |
| **钥匙串（Keychain）** | macOS 存密码、证书、私钥的地方。「钥匙串访问.app」是它的图形界面。 |
| **GitHub Secret** | GitHub 仓库里加密存放敏感值的地方，CI 运行时才解密注入，别人看不到明文。 |

---

## 2. 你总共要准备这些东西

| 要准备的 | 从哪来（见下文章节） | 保密级别 |
| --- | --- | --- |
| Apple Developer Program 会员资格 | 付费加入，见 §3.1 | — |
| Developer ID Application 证书（含私钥） | Xcode 或开发者网站创建，见 §3.2 | 🔴 私钥极敏感 |
| Team ID | 开发者网站，见 §3.4 | 🟢 不敏感（会出现在签名里） |
| app 专用密码 | account.apple.com，见 §3.3 | 🔴 敏感 |
| Apple ID 邮箱 | 你自己的账号 | 🟡 半敏感 |

---

## 3. 一次性准备（每台机器/每个账号只需做一次）

### 3.1 加入 Apple Developer Program

打开 <https://developer.apple.com/programs/> → Enroll → 用你的 Apple ID 加入，付 99 美元/年。个人或公司都行。加入后才能创建 Developer ID 证书和做公证。

### 3.2 创建 Developer ID Application 证书

**方式 A：用 Xcode（最简单，推荐新人）**

1. 打开 Xcode → 菜单 **Settings…（设置）** → **Accounts** 标签。
2. 左下 `+` 登录你的 Apple ID（如果还没登录）。
3. 选中你的团队 → 右下 **Manage Certificates…**。
4. 左下 `+` → 选 **Developer ID Application**。
5. 稍等，列表里出现一条 Developer ID Application 就好了。它和配套私钥会自动存进你的「登录」钥匙串。

**方式 B：开发者网站手动创建**

1. 先在「钥匙串访问.app」→ 菜单 **证书助理** → **从证书颁发机构请求证书…**，生成一个 CSR 文件（会用到你的邮箱，选「存储到磁盘」）。
2. 打开 <https://developer.apple.com/account/resources/certificates/list> → `+` → 选 **Developer ID Application** → 上传刚才的 CSR → 下载生成的 `.cer`。
3. 双击 `.cer` 导入钥匙串。

**验证证书是否就位**（终端里运行）：

```sh
security find-identity -v -p codesigning
```

看到类似这一行就对了（括号里是 Team ID）：

```
Developer ID Application: 你的名字 (4M56H5UB5R)
```

### 3.3 生成 app 专用密码（公证要用）

1. 打开 <https://account.apple.com> → 用 Apple ID 登录。
2. 进入 **登录与安全** → **App 专用密码** → **生成 App 专用密码**。
3. 起个名字（如 `AutoClipType-notary`），生成后会显示形如 `abcd-efgh-ijkl-mnop` 的密码。
4. **马上复制保存**——这个密码只显示这一次。它就是后面要用的 `NOTARY_PASSWORD` / 公证密码。

> 忘了也没关系：随时可以撤销旧的、再生成一个新的。

### 3.4 找到你的 Team ID

- 网站方式：<https://developer.apple.com/account> → **Membership** 里的 Team ID。
- 或者看 §3.2 验证证书时括号里那串（本项目是 `4M56H5UB5R`）。

---

## 4. 手动公证（在你自己的 Mac 上）

适合第一次上手、调试、或偶尔手动出一版。

### 4.1 一次性：把公证凭据存进钥匙串

这样后面就不用每次都敲 Apple ID 和密码了。**密码用 §3.3 的 app 专用密码，不是登录密码。**

```sh
xcrun notarytool store-credentials "AutoClipType-notary" \
  --apple-id "你的 Apple ID 邮箱" \
  --team-id "4M56H5UB5R"
```

回车后它会提示你粘贴 app 专用密码（隐藏输入，不留在命令历史里，更安全）。存好后，`AutoClipType-notary` 这个「profile 名」就代表这套凭据了。

验证能用：

```sh
xcrun notarytool history --keychain-profile "AutoClipType-notary"
```

### 4.2 一条龙脚本：归档 → 导出 → 公证 → stapler → 打包

从仓库根目录执行下面这段脚本。它会从编译归档开始，导出 Developer ID 版本、提交公证、把票据 stapler 到 `.app`，最后生成可发给别人的 zip。它用的是 §4.1 存好的钥匙串 profile `AutoClipType-notary`。

```sh
zsh <<'EOF'
set -euo pipefail

# 工程和签名配置；TEAM_ID 来自 Xcode 工程里的 DEVELOPMENT_TEAM。
PROJECT="AutoClipType.xcodeproj"
SCHEME="AutoClipType"
TEAM_ID="4M56H5UB5R"
NOTARY_PROFILE="AutoClipType-notary"

# 所有中间产物都放在 build/developer-id，方便反复测试时清理。
BUILD_ROOT="$PWD/build/developer-id"
ARCHIVE_PATH="$BUILD_ROOT/AutoClipType.xcarchive"
EXPORT_DIR="$BUILD_ROOT/export"
EXPORT_OPTIONS_PLIST="$BUILD_ROOT/ExportOptions.plist"
APP_PATH="$EXPORT_DIR/AutoClipType.app"
NOTARY_ZIP="$BUILD_ROOT/AutoClipType-for-notary.zip"
FINAL_ZIP="$BUILD_ROOT/AutoClipType-notarized.zip"

rm -rf "$BUILD_ROOT"
mkdir -p "$BUILD_ROOT" "$EXPORT_DIR"

# 1. 从源码编译 Release，并生成 Xcode archive。
xcodebuild archive \
	-project "$PROJECT" \
	-scheme "$SCHEME" \
	-configuration Release \
	-destination 'generic/platform=macOS' \
	-archivePath "$ARCHIVE_PATH" \
	-allowProvisioningUpdates

# 2. 生成导出配置：method=developer-id 会让 Xcode 导出 Developer ID 分发版本。
cat > "$EXPORT_OPTIONS_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>destination</key>
	<string>export</string>
	<key>method</key>
	<string>developer-id</string>
	<key>signingStyle</key>
	<string>automatic</string>
	<key>teamID</key>
	<string>$TEAM_ID</string>
	<key>stripSwiftSymbols</key>
	<true/>
</dict>
</plist>
PLIST

# 3. 从 archive 导出真正要分发的 .app。
xcodebuild -exportArchive \
	-archivePath "$ARCHIVE_PATH" \
	-exportPath "$EXPORT_DIR" \
	-exportOptionsPlist "$EXPORT_OPTIONS_PLIST" \
	-allowProvisioningUpdates

# 4. 本地先检查签名；这里通过后再提交公证，失败时更容易定位问题。
codesign --verify --deep --strict --verbose=2 "$APP_PATH"
codesign -dv --verbose=4 "$APP_PATH"

# 5. 公证只能提交 zip、dmg 或 pkg，不能直接提交 .app；ditto 会保留 macOS bundle 需要的元数据。
ditto -c -k --keepParent "$APP_PATH" "$NOTARY_ZIP"

# 6. 提交 Apple 公证并等待结果。Accepted 后才继续；失败时按输出里的 submission id 查看日志。
xcrun notarytool submit "$NOTARY_ZIP" \
	--keychain-profile "$NOTARY_PROFILE" \
	--wait

# 7. 把公证票据 stapler 到 .app，这样离线打开也能通过 Gatekeeper 检查。
xcrun stapler staple "$APP_PATH"
xcrun stapler validate "$APP_PATH"

# 8. 用 Gatekeeper 规则做一次本机验证；理想输出包含 accepted 和 Notarized Developer ID。
spctl -a -vv --type execute "$APP_PATH"

# 9. stapler 之后重新打包，发给别人的是这个最终 zip。
ditto -c -k --keepParent "$APP_PATH" "$FINAL_ZIP"

echo "完成：$FINAL_ZIP"
EOF
```

> 上面 `signingStyle` 用的是 `automatic`，依赖你本机已登录的 Xcode 账号。CI 里没有登录账号，所以 workflow 改用 `manual`（见 §5.5 与附录）。

### 4.3 公证失败怎么排查

`notarytool submit` 如果不是 `Accepted`，用它给出的 submission id 看日志：

```sh
xcrun notarytool log "submission-id" --keychain-profile "AutoClipType-notary"
```

常见原因：没启用 Hardened Runtime、签名证书不是 Developer ID、有没签名的嵌套二进制等（见 §7）。

### 4.4 打包为 DMG（可选）

如果你想把 `.dmg` 作为最终分发物（带拖拽安装界面），建议也对 DMG 提交公证并 stapler。下面的命令会把 §4.2 导出的 `build/developer-id/export/AutoClipType.app` 打包成 DMG，窗口里包含 app、Applications 快捷方式，以及一张指引拖拽的背景图。

先安装 `create-dmg`：

```sh
brew install create-dmg
```

然后执行：

```sh
zsh <<'EOF'
set -euo pipefail

# 这里使用前面 Developer ID 流程导出的 app；它应该已经完成签名、公证和 stapler。
APP="build/developer-id/export/AutoClipType.app"
NOTARY_PROFILE="AutoClipType-notary"

DMG_ROOT="$PWD/build/developer-id/dmg"
SOURCE_DIR="$DMG_ROOT/source"
BACKGROUND="$DMG_ROOT/background.png"
FINAL_DMG="$PWD/build/developer-id/AutoClipType-notarized.dmg"

if [ ! -d "$APP" ]; then
	echo "找不到 app：$APP" >&2
	echo "请先执行 §4.2 的 Developer ID 签名与公证流程。" >&2
	exit 1
fi

# 1. 先确认 app 本身已经通过签名、公证和 Gatekeeper 检查。
xcrun stapler validate "$APP"
spctl -a -vv --type execute "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

# 2. 准备 DMG 源目录。只放 app，Applications 快捷方式由 create-dmg 生成。
rm -rf "$DMG_ROOT"
mkdir -p "$SOURCE_DIR"
ditto "$APP" "$SOURCE_DIR/AutoClipType.app"

# 3. 生成 DMG 背景图。背景图只是临时产物，不需要提交到仓库。
swift -e 'import AppKit; let output = CommandLine.arguments[1]; let size = NSSize(width: 640, height: 400); let image = NSImage(size: size); image.lockFocus(); NSColor(calibratedRed: 0.965, green: 0.976, blue: 0.992, alpha: 1).setFill(); NSBezierPath(rect: NSRect(origin: .zero, size: size)).fill(); let title = "Install AutoClipType" as NSString; let subtitle = "Drag the app into Applications" as NSString; let titleAttrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 30, weight: .semibold), .foregroundColor: NSColor(calibratedRed: 0.07, green: 0.11, blue: 0.18, alpha: 1)]; let subtitleAttrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 17, weight: .regular), .foregroundColor: NSColor(calibratedRed: 0.24, green: 0.30, blue: 0.40, alpha: 1)]; title.draw(at: NSPoint(x: 42, y: 323), withAttributes: titleAttrs); subtitle.draw(at: NSPoint(x: 42, y: 294), withAttributes: subtitleAttrs); let path = NSBezierPath(); path.move(to: NSPoint(x: 265, y: 190)); path.line(to: NSPoint(x: 374, y: 190)); path.lineWidth = 7; NSColor(calibratedRed: 0.14, green: 0.45, blue: 0.86, alpha: 1).setStroke(); path.stroke(); let arrow = NSBezierPath(); arrow.move(to: NSPoint(x: 374, y: 190)); arrow.line(to: NSPoint(x: 348, y: 207)); arrow.move(to: NSPoint(x: 374, y: 190)); arrow.line(to: NSPoint(x: 348, y: 173)); arrow.lineWidth = 7; arrow.stroke(); let left = "AutoClipType" as NSString; let right = "Applications" as NSString; let labelAttrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 15, weight: .medium), .foregroundColor: NSColor(calibratedRed: 0.13, green: 0.18, blue: 0.27, alpha: 1)]; left.draw(at: NSPoint(x: 104, y: 77), withAttributes: labelAttrs); right.draw(at: NSPoint(x: 439, y: 77), withAttributes: labelAttrs); image.unlockFocus(); guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff), let data = bitmap.representation(using: .png, properties: [:]) else { fatalError("failed to render background") }; try data.write(to: URL(fileURLWithPath: output))' "$BACKGROUND"

# 4. 生成带背景、app 图标和 Applications 快捷方式的 DMG。
# 如果本机钥匙串里有 Developer ID Application 证书，也可以额外给 create-dmg 加：
#   --codesign "Developer ID Application: 你的名字 (TEAMID)" \
rm -f "$FINAL_DMG"
create-dmg \
	--volname "AutoClipType" \
	--background "$BACKGROUND" \
	--window-size 640 400 \
	--text-size 12 \
	--icon-size 96 \
	--icon "AutoClipType.app" 155 205 \
	--hide-extension "AutoClipType.app" \
	--app-drop-link 485 205 \
	--no-internet-enable \
	"$FINAL_DMG" \
	"$SOURCE_DIR"

# 5. 把 DMG 作为最终分发物提交公证，并把票据 stapler 到 DMG。
xcrun notarytool submit "$FINAL_DMG" \
	--keychain-profile "$NOTARY_PROFILE" \
	--wait
xcrun stapler staple "$FINAL_DMG"
xcrun stapler validate "$FINAL_DMG"

# 6. 验证 DMG 完整性，再挂载检查里面是否包含 app 和 Applications 快捷方式。
hdiutil verify "$FINAL_DMG"
MOUNT_INFO="$(mktemp)"
hdiutil attach "$FINAL_DMG" -nobrowse -readonly > "$MOUNT_INFO"
VOLUME="$(awk '/\/Volumes\// {print $3; exit}' "$MOUNT_INFO")"
find "$VOLUME" -maxdepth 2 -print
hdiutil detach "$VOLUME"
rm -f "$MOUNT_INFO"

echo "完成：$FINAL_DMG"
EOF
```

### 4.5 打包为 PKG（可选）

如果某些分发渠道会把 `.zip` 或 `.dmg` 标记为由沙盒 App 创建，导致最终 `.app` 无法打开，可以改用 `.pkg` 安装包。PKG 会通过 macOS Installer 把 app 安装到 `/Applications`，更接近企业内部分发的安装流程。

正式分发的 PKG 需要 **`Developer ID Installer`** 证书（注意：不是 `Developer ID Application`）。先在 Xcode 的 `Settings > Accounts > Manage Certificates...` 里新建 `Developer ID Installer`，再确认：

```sh
security find-identity -v | grep "Developer ID Installer"
```

生成、签名、公证并验证 PKG：

```sh
zsh <<'EOF'
set -euo pipefail

APP="build/developer-id/export/AutoClipType.app"
INSTALLER_SIGN_ID="Developer ID Installer: 你的名字 (TEAMID)"
NOTARY_PROFILE="AutoClipType-notary"

PKG_ROOT="$PWD/build/developer-id/pkg"
INSTALL_ROOT="$PKG_ROOT/root"
COMPONENT_PKG="$PKG_ROOT/AutoClipType-component.pkg"
FINAL_PKG="$PWD/build/developer-id/AutoClipType.pkg"

if [ ! -d "$APP" ]; then
	echo "找不到 app：$APP" >&2
	echo "请先执行 §4.2 的 Developer ID 签名与公证流程。" >&2
	exit 1
fi

# 1. 确认要安装进 PKG 的 app 本身已经通过签名、公证和 Gatekeeper 检查。
xcrun stapler validate "$APP"
spctl -a -vv --type execute "$APP"

# 2. 构造安装根目录。安装时会把 AutoClipType.app 放到 /Applications。
rm -rf "$PKG_ROOT"
mkdir -p "$INSTALL_ROOT/Applications"
ditto "$APP" "$INSTALL_ROOT/Applications/AutoClipType.app"

# 3. 生成组件包。
pkgbuild \
	--root "$INSTALL_ROOT" \
	--identifier com.akagiyui.AutoClipType.pkg \
	--version 1.0 \
	--install-location / \
	"$COMPONENT_PKG"

# 4. 生成最终产品包，并使用 Developer ID Installer 证书签名。
productbuild \
	--package "$COMPONENT_PKG" \
	--sign "$INSTALLER_SIGN_ID" \
	"$FINAL_PKG"

# 5. 公证 PKG，并把公证票据 stapler 到 PKG。
xcrun notarytool submit "$FINAL_PKG" \
	--keychain-profile "$NOTARY_PROFILE" \
	--wait
xcrun stapler staple "$FINAL_PKG"
xcrun stapler validate "$FINAL_PKG"

# 6. 验证 PKG 签名和 Gatekeeper 安装判定。
pkgutil --check-signature "$FINAL_PKG"
spctl -a -vv --type install "$FINAL_PKG"

echo "完成：$FINAL_PKG"
EOF
```

---

## 5. CI 公证（GitHub Actions 自动化）

配好一次，以后**打个 tag 就自动出公证包并挂到 Release**，不用再手动操作。

### 5.1 原理

CI 的机器是一台干净的云端 Mac，**没有你的钥匙串、也没有你的 Apple 账号**。所以要把「证书」和「密码」通过 **GitHub Secrets** 安全地注入进去：

- 证书 → 导出成 `.p12` → 转成 base64 文本 → 存进 Secret，CI 里再导回钥匙串。
- 公证密码 → 直接存进 Secret，CI 里当参数传给 `notarytool`。

### 5.2 导出 `.p12` 并转成 base64

1. 打开**钥匙串访问.app** → 左侧「**登录**」钥匙串 → 顶部分类点「**我的证书**」。
2. 找到 `Developer ID Application: 你的名字 (4M56H5UB5R)`，**点开左边三角**，确认它下面挂着一个**私钥**（没有私钥就导不出，回 §3.2 重建证书）。
3. **右键这个证书 → 导出**（注意是导出证书那一项，会连带私钥一起导出）→ 存成 `cert.p12`。
4. 弹窗让你**设一个密码**——这个密码你自己定，记住它，它就是 Secret `DEVELOPER_ID_APP_CERT_PASSWORD`。
5. 把 `.p12` 转成 base64 文本并复制到剪贴板：

   ```sh
   base64 -i cert.p12 | pbcopy
   ```

   剪贴板里这一大串就是 Secret `DEVELOPER_ID_APP_CERT_P12` 的值。

6. 用完记得把本地的 `cert.p12` 删掉或妥善保管，**绝不要提交进 git**。

### 5.3 需要配置的 5 个 Secret

| Secret 名 | 值是什么 | 怎么拿 |
| --- | --- | --- |
| `DEVELOPER_ID_APP_CERT_P12` | `.p12` 证书的 base64 文本 | §5.2 第 5 步 |
| `DEVELOPER_ID_APP_CERT_PASSWORD` | 导出 `.p12` 时你自己设的密码 | §5.2 第 4 步 |
| `NOTARY_APPLE_ID` | 你的 Apple ID 邮箱 | 你自己的账号邮箱 |
| `NOTARY_PASSWORD` | app 专用密码 | §3.3 |
| `NOTARY_TEAM_ID` | `4M56H5UB5R` | §3.4 |

### 5.4 在 GitHub 里添加这些 Secret

1. 打开仓库页面 → **Settings** → 左侧 **Secrets and variables** → **Actions**。
2. 点 **New repository secret**。
3. **Name** 填上表里的名字，**Secret** 填对应的值，保存。
4. 5 个都加完。加完后只能覆盖、看不到明文（这是正常且安全的）。

### 5.5 workflow 做了什么

文件是 [`.github/workflows/release.yml`](../.github/workflows/release.yml)，步骤对应手动流程：

1. **Import Developer ID certificate** — 用 `apple-actions/import-codesign-certs` 把 base64 证书导回 CI 的临时钥匙串。
2. **Archive / Export** — `xcodebuild` 归档并导出 `.app`（CI 里用**手动签名**，因为云端没有登录的 Apple 账号，不能用自动签名）。
3. **Verify signature** — 本地验签。
4. **Notarize** — 打 zip，`notarytool submit --wait`，凭据从 Secret 传入。
5. **Staple & verify** — 订票据 + Gatekeeper 校验。
6. **Package / Upload** — 打最终 zip；每次都上传为可下载 artifact，打 tag 时额外挂到 Release。

### 5.6 怎么触发

**正式发布（打 tag）：**

```sh
git tag v0.1.0
git push origin v0.1.0
```

推上去后，Actions 自动跑，完成后在仓库 **Releases** 里就能看到 `v0.1.0` 及其附带的 `AutoClipType-v0.1.0.zip`。

**只想测试不发布：** 打开仓库 **Actions** 标签 → 选 **Release** 工作流 → **Run workflow**（手动触发）。它会构建 + 公证，但不发布，产物在这次运行的 **Artifacts** 里下载。

---

## 6. 安全须知：什么保密、什么能公开

**🔴 绝对不能提交进 git、不能发群里、不能截图外传：**

- `cert.p12` 文件本身，以及它的 base64 文本
- 导出 `.p12` 时设的密码
- app 专用密码

这些只应存在于：你本地安全的地方 + GitHub Secrets 里。建议在 `.gitignore` 里堵住证书文件：

```gitignore
*.p12
*.cer
*.certSigningRequest
```

**🟡 半敏感：** Apple ID 邮箱——存 Secret 更稳妥，但它本质是个邮箱，泄露风险低。

**🟢 不敏感（会公开出现在签名/公证信息里，无需隐藏）：** Team ID（`4M56H5UB5R`）、证书里的名字、bundle id。

**⚠️ 特别提醒：base64 不是加密！** `base64` 只是编码，任何人拿到都能一键还原成 `.p12`。所以 base64 后的文本和原文件一样敏感，只能进 Secret。

**万一泄露了怎么办：**

- 证书/私钥泄露 → 去 <https://developer.apple.com/account/resources/certificates/list> **吊销（Revoke）** 那张证书，重新创建一张，并更新 Secret。
- app 专用密码泄露 → 去 account.apple.com **撤销**它，重新生成一个，更新 `NOTARY_PASSWORD`。

---

## 7. 常见问题排查

| 现象 | 原因 / 解决 |
| --- | --- |
| `notarytool` 一直不是 `Accepted` | 用 `xcrun notarytool log "<id>" …` 看详细日志（本地用 `--keychain-profile`，CI 里用 `--apple-id/--team-id/--password`）。 |
| 日志里 `The binary is not signed with a valid Developer ID` | 签名用的不是 Developer ID Application 证书。检查 `security find-identity -v -p codesigning` 是否有这张证书。 |
| 日志里 `The executable does not have the hardened runtime enabled` | 没启用 Hardened Runtime。本项目已在工程里开启；若自建工程需打开 `ENABLE_HARDENED_RUNTIME=YES`。 |
| 钥匙串里导出证书时**没有「私钥」子项**，导不成带私钥的 `.p12` | 这台机器只有证书没有私钥。回 §3.2 用 Xcode 在**同一台机器**重建证书，或从当初创建证书的机器导出。 |
| 公证 `Accepted` 了，但别人打开还是报「已损坏/无法验证」 | 多半是**忘了 `stapler staple`** 或没发那个 stapler 之后重新打的 zip。务必发**订好票据后**的包。 |
| CI 报找不到签名身份 / provisioning | 确认 5 个 Secret 都配了，且 `.p12` 里**含私钥**；本项目 workflow 用手动签名，Developer ID 不需要 provisioning profile。 |
| app 打开后无法输入 | 多半是**辅助功能权限**没授予，或误开了 App Sandbox。参见 [README「为什么无法启用 App Sandbox」](../README.md)。 |

---

## 8. 附录：workflow 模板

仓库里已经放好 [`.github/workflows/release.yml`](../.github/workflows/release.yml)。如果你要在别的项目复用，把下面模板里的 `AutoClipType`、`AutoClipType.xcodeproj`、`4M56H5UB5R` 换成你自己的工程名 / 项目文件 / Team ID 即可，Secret 名保持一致或一并替换。

```yaml
name: Release

# 打一个以 v 开头的 tag（如 v0.1.0）就会自动：
#   导入证书 → 归档 → 导出 → 公证 → stapler → 打包 zip → 作为 Release 附件上传。
# 也可以在 Actions 页面手动运行（workflow_dispatch）做一次不发布的构建测试。
#
# 需要在仓库 Settings > Secrets and variables > Actions 里配置这些 Secret：
#   DEVELOPER_ID_APP_CERT_P12       Developer ID Application 证书导出的 .p12，经 base64 后的文本
#   DEVELOPER_ID_APP_CERT_PASSWORD  导出 .p12 时你自己设置的密码
#   NOTARY_APPLE_ID                 你的 Apple ID 邮箱
#   NOTARY_PASSWORD                 该 Apple ID 的 app 专用密码（不是登录密码）
#   NOTARY_TEAM_ID                  Apple Team ID（本项目为 4M56H5UB5R）

on:
  push:
    tags:
      - 'v*'
  workflow_dispatch:

permissions:
  contents: write  # 需要写权限才能把产物挂到 GitHub Release

jobs:
  release:
    runs-on: macos-15
    steps:
      - name: Checkout
        uses: actions/checkout@v7

      # 把 base64 的 .p12 证书导入到 CI 上的临时钥匙串。
      # CI 机器没有你本地的钥匙串，所以证书必须通过 Secret 注入。
      - name: Import Developer ID certificate
        uses: apple-actions/import-codesign-certs@v7
        with:
          p12-file-base64: ${{ secrets.DEVELOPER_ID_APP_CERT_P12 }}
          p12-password: ${{ secrets.DEVELOPER_ID_APP_CERT_PASSWORD }}

      # 用手动签名归档。CI 里没有登录的 Apple 账号，所以不能用自动签名。
      - name: Archive
        run: |
          xcodebuild archive \
            -project AutoClipType.xcodeproj \
            -scheme AutoClipType \
            -configuration Release \
            -destination 'generic/platform=macOS' \
            -archivePath "$RUNNER_TEMP/AutoClipType.xcarchive" \
            CODE_SIGN_STYLE=Manual \
            CODE_SIGN_IDENTITY="Developer ID Application" \
            DEVELOPMENT_TEAM=4M56H5UB5R

      - name: Export .app
        run: |
          cat > "$RUNNER_TEMP/ExportOptions.plist" <<'PLIST'
          <?xml version="1.0" encoding="UTF-8"?>
          <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
          <plist version="1.0">
          <dict>
            <key>destination</key><string>export</string>
            <key>method</key><string>developer-id</string>
            <key>signingStyle</key><string>manual</string>
            <key>teamID</key><string>4M56H5UB5R</string>
            <key>signingCertificate</key><string>Developer ID Application</string>
            <key>stripSwiftSymbols</key><true/>
          </dict>
          </plist>
          PLIST
          xcodebuild -exportArchive \
            -archivePath "$RUNNER_TEMP/AutoClipType.xcarchive" \
            -exportPath "$RUNNER_TEMP/export" \
            -exportOptionsPlist "$RUNNER_TEMP/ExportOptions.plist"

      - name: Verify signature
        run: |
          APP="$RUNNER_TEMP/export/AutoClipType.app"
          codesign --verify --deep --strict --verbose=2 "$APP"
          codesign -dv --verbose=4 "$APP"

      # 公证在 CI 里直接把凭据当参数传给 notarytool，不用钥匙串 profile。
      - name: Notarize
        env:
          NOTARY_APPLE_ID: ${{ secrets.NOTARY_APPLE_ID }}
          NOTARY_PASSWORD: ${{ secrets.NOTARY_PASSWORD }}
          NOTARY_TEAM_ID: ${{ secrets.NOTARY_TEAM_ID }}
        run: |
          APP="$RUNNER_TEMP/export/AutoClipType.app"
          ditto -c -k --keepParent "$APP" "$RUNNER_TEMP/notary.zip"
          xcrun notarytool submit "$RUNNER_TEMP/notary.zip" \
            --apple-id "$NOTARY_APPLE_ID" \
            --team-id "$NOTARY_TEAM_ID" \
            --password "$NOTARY_PASSWORD" \
            --wait

      - name: Staple & verify
        run: |
          APP="$RUNNER_TEMP/export/AutoClipType.app"
          xcrun stapler staple "$APP"
          xcrun stapler validate "$APP"
          spctl -a -vv --type execute "$APP"

      - name: Package
        run: |
          APP="$RUNNER_TEMP/export/AutoClipType.app"
          ditto -c -k --keepParent "$APP" "$RUNNER_TEMP/AutoClipType-${{ github.ref_name }}.zip"

      # 每次运行都上传一份可下载的构建产物（手动触发时用它取包测试）。
      - name: Upload build artifact
        uses: actions/upload-artifact@v7
        with:
          name: AutoClipType-${{ github.ref_name }}
          path: ${{ runner.temp }}/AutoClipType-${{ github.ref_name }}.zip

      # 只有打 tag 时才发布到 GitHub Release。
      - name: Attach to GitHub Release
        if: startsWith(github.ref, 'refs/tags/')
        uses: softprops/action-gh-release@v3
        with:
          files: ${{ runner.temp }}/AutoClipType-${{ github.ref_name }}.zip
```

---

## 相关文件

- 仓库内的工作流：[`.github/workflows/release.yml`](../.github/workflows/release.yml)
- 项目说明：[README](../README.md)
