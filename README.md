# 净潮天气 · CleanTide

一个**不联网、本地完成抠图**的天气 / 潮汐 Android App，基于 Flutter + MNN 本地推理。

核心特点：把手机相册里的图片（人、猫、物件）**在本地抠成透明贴图**，贴到天气桌面小组件上；天气、潮汐、皮肤换图全在 App 里，不上传任何图片。

> 本项目以 MIT 协议开源，免费使用、修改、商用，只需保留版权声明。

---

## 效果预览

**桌面小组件实拍**（透明猫咪贴图 + 天安门插画皮肤）：

![桌面小组件实拍](screenshots/01-widget-home.jpg)

**App 内页面**：

| 天气首页 | 潮汐曲线 |
| :---: | :---: |
| ![天气首页](screenshots/02-weather.jpg) | ![潮汐曲线](screenshots/03-tide.jpg) |

| 卡片插图（贴图微调） | 外观中心 |
| :---: | :---: |
| ![卡片插图](screenshots/04-sticker.jpg) | ![外观中心](screenshots/05-appearance.jpg) |

**外观自定义**：17 套整体底色 + 24 套天气图标，各自独立、互不干扰。

| 整体底色（17 套） | 天气图标（24 套） |
| :---: | :---: |
| ![整体底色](screenshots/06-colors.jpg) | ![天气图标](screenshots/07-icons.jpg) |

---

## 功能

- **本地抠图**：MNN 引擎 + u2netp 模型，完全离线，图片不联网上传
- **修图编辑器**：裁剪、撤销 / 重做、放大镜、缩放 / 拖动 / 翻转
- **天气**：实时天气、7 天预报、天气图标与胶囊卡片
- **潮汐**：48 小时潮位曲线、高低潮时间（沿海城市有数据）
- **皮肤换图**：背景图 + 透明贴图，贴图可调大小与位置
- **桌面小组件**：2×2 / 4×2 等多种尺寸，支持插图、动图轮播、透明底、点按刷新

## 技术栈

- Flutter（Dart）+ Android 原生 Kotlin / C++
- MNN 本地推理（`u2netp.mnn`，arm64-v8a / armeabi-v7a）
- 桌面组件用 `RemoteViews` + Canvas 自绘（`WidgetArt.kt`）
- 天气 / 潮汐数据：Open-Meteo（无需 API Key）

## 构建

需要 Flutter SDK、Android SDK（API 36）、JDK 17、NDK。

```bash
flutter pub get
flutter build apk --release
```

APK 输出在 `build/app/outputs/flutter-apk/app-release.apk`。

### 字体说明（重要）

`assets/fonts/msyh.ttf`（微软雅黑）是**微软专有字体，不能随源码分发**，所以仓库里**没有放字体文件**。

自行构建前，请把你合法持有的 `msyh.ttf` 放到 `assets/fonts/` 目录，否则 `flutter build` 会报字体资源缺失。想完全避开版权问题，也可以改用开源字体（如思源黑体 / Noto Sans SC），同时修改 `pubspec.yaml` 里的字体声明。

## 目录结构

```
lib/                      Flutter 页面、组件、服务
  screens/                各页面（天气、潮汐、贴图、设置等）
  widgets/                天气卡、潮汐卡、桌面组件预览
  services/               MNN 抠图服务、数据服务
android/app/src/main/
  kotlin/.../WidgetArt.kt  桌面小组件 Canvas 绘制
  cpp/                      MNN JNI 桥接
  assets/u2netp.mnn        本地抠图模型
assets/                   贴图素材、城市数据、字体（需自行放入）
screenshots/              效果预览截图
```

## 许可证

MIT © 2026 yeting52000。详见 [LICENSE](LICENSE)。

第三方组件：MNN（Apache-2.0）、u2netp 模型（原 U^2-Net 项目，MIT），各自的版权归原作者所有。
