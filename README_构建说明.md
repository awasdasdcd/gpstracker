# 车速表复刻版 · 从零构建说明

一个**全新的、干净的** iOS 车速表 App：

- 完整仪表盘（圆形表盘 / 最高·平均速度 / 里程·用时 / 电量）
- 指南针（方向 / 海拔 / 经纬度 / 定位精度）
- 地图页：系统地图**原生蓝点 + 跟随**，进入即开启**高德智能巡航（电子狗）**
- 设置（速度单位 km/h ↔ mph、屏幕常亮、巡航开关、重置行程）
- 横屏，深色，无广告、无导航、**不含任何破解代码**

> 关键点：不碰之前那个"破解版高德 SDK"，所以不会再黑屏、不会闪退。
> 巡航数据用的是**高德官方导航 SDK** 的智能巡航接口。

---

## 一、你需要什么

| 需要 | 说明 |
|---|---|
| 一个 GitHub 账号 | 免费注册 github.com，用来跑云端 macOS 编译 |
| 你的 iPhone（已装巨魔） | 装 IPA 用 |
| 不需要 Mac | 编译在 GitHub 的云端 Mac 上跑 |

---

## 二、把工程传上 GitHub（约 5 分钟）

### 1. 新建仓库

打开 https://github.com/new

- Repository name 填：`gpstracker`
- 选 **Private**（私有，别人看不到你的 Key）
- 点 **Create repository**

### 2. 上传文件

进入新仓库，点 **Add file → Upload files**，把下面这些**拖进去**：

```
project.yml
Podfile
GPSTracker/          ← 整个文件夹（里面有 App、Core、UI、Views、Assets.xcassets）
Support/             ← 整个文件夹（里面有 Info.plist）
```

> 拖文件夹时，浏览器会把里面的文件一起传上去。

点 **Commit changes**。

### 3. 手动创建编译流水线（重要）

`.github` 这种点开头的文件夹**拖不上去**，必须手动建：

1. 在仓库页点 **Add file → Create new file**
2. 文件名那里输入（斜杠会自动建文件夹）：

   ```
   .github/workflows/build.yml
   ```

3. 打开本工程里的 `build-workflow-copy.txt`（跟 project.yml 在同一个目录），
   **全选复制**里面的内容，粘贴到编辑框
4. 点 **Commit changes**

---

## 三、编译出 IPA（约 10~15 分钟）

1. 仓库顶部点 **Actions** 标签
2. 左边列表点 **Build IPA**
3. 右边点 **Run workflow** → 再点绿色 **Run workflow**
4. 等几十秒刷新页面，会出现一条黄色（运行中）的记录，点进去可以看实时日志
5. 等它变成 **绿色勾** 就成功了

### 下载 IPA

1. 点开那次成功的运行记录
2. 页面拉到最底部，找到 **Artifacts**
3. 点 **GPSTracker-ipa** 下载，得到一个 zip
4. 解压，里面是 `GPSTracker-unsigned.ipa`

---

## 四、装到手机（巨魔）

1. 把 IPA 传到手机（微信文件传输 / AirDrop / 数据线都行）
2. 打开 **TrollStore（巨魔）** → 右上角 **+** → 选择这个 IPA
3. 安装完成后桌面出现 **车速表** 图标
4. 打开 → 允许定位

> ⚠️ **会和原来的"GPS车速表"冲突**：两者用的是同一个 Bundle ID（`luo.gpstracker`），
> 装新的一定会覆盖/替换原来那个。如果你要保留原版，先去高德控制台用自己的 Key
> 为新 Bundle ID 生成安全码，再改 `project.yml` 和 `Support/Info.plist` 里的标识。

---

## 五、编译失败了怎么办

**情况 A：日志里出现 `pod install` 报红，但后面编译成功了**
这是**正常的降级**。说明高德 SDK 没拉下来，App 依然能装、能用：
仪表盘、指南针、地图（原生蓝点+跟随）全部正常，只有"巡航电子狗"会显示"未加载高德SDK"。

**情况 B：编译直接报红退出**
把报错那段日志（红色 `error:` 开头的行）发我，我改代码。
第一次编译出错很常见，通常是某个 API 版本差异，改一两行就好。

**情况 C：装上去闪退**
把手机的 设置 → 隐私与安全性 → 分析与改进 → 分析数据 里最新的
`GPSTracker-*.ips` 发我。

---

## 六、这个版本和原版的差别

| | 原破解版 | 本复刻版 |
|---|---|---|
| 仪表盘 | 有 | 有（重新绘制，风格接近） |
| 地图 | 黑屏/错乱 | 系统地图，正常 |
| 车辆图标 + 跟随 | 时有时无 | 原生蓝点 + 自动跟随 |
| 巡航电子狗 | 有 | 有（官方 SDK） |
| 音乐卡片 | 有 | **没有**（不接系统播放器） |
| 导航 | 有 | **没有**（按你要求不做） |
| 闪退 | 有 | 无破解代码，风险极低 |

---

## 七、想调什么告诉我

这些都是改几行代码的事：

- 表盘配色 / 渐变颜色 / 指针样式
- 表盘量程（现在自动：40→80→120→160→200→240→300）
- 圆盘改成半圆、加转速条
- 地图页浮层位置、限速牌样式
- 加"巡航里程/时长"显示（数据已经在拿了，只是没展示）
- 开机自启到车速表页 / 记忆上次页面

---

## 八、工程结构

```
project.yml                     XcodeGen 工程描述（生成 .xcodeproj）
Podfile                         高德 SDK 依赖
Support/Info.plist              横屏、定位权限、Bundle ID
.github/workflows/build.yml     云端编译流水线
build-workflow-copy.txt         流水线内容副本（方便复制粘贴）
GPSTracker/
  App/
    GPSTrackerApp.swift         入口
    RootView.swift              自定义底部标签栏
  Core/
    LocationService.swift       定位：速度/航向/海拔/坐标（含平滑）
    MotionStats.swift           最高/平均速度、里程、用时、电量
    AppSettings.swift           单位、屏幕常亮
    CruiseService.swift         高德智能巡航（电子眼/限速/拥堵）
    AMapBridge.swift            ObjC 运行时桥（SDK 缺失也不崩）
  UI/
    Theme.swift                 配色与面板样式
  Views/
    SpeedGauge.swift            表盘绘制（Canvas）
    SpeedometerView.swift       车速表页
    CompassView.swift           指南针页
    MapRepresentable.swift      MKMapView 封装
    MapPageView.swift           地图 + 巡航浮层
    SettingsView.swift          设置页
  Assets.xcassets/              图标
```

---

## 实测记录（2026-12-07 已走通）

- **运行器**：必须用 `runs-on: macos-15`。`macos-14` 与 `macos-latest` 在免费账号上会命中
  `The configuration 'macos-14-arm64-us-default' is not supported`，任务被秒取消、不产生任何日志。
  `macos-15`、`macos-15-intel` 均可用。
- **依赖**：`pod install` 成功拉取 `AMapNavi`，SDK 以**静态库**方式链入主程序（产物里没有
  `Frameworks/*.framework`，但二进制含 `AMapNaviDriveManager`、`setDetectedMode`、
  `updateTrafficFacilities`，资源包 `AMap.bundle`、`AMapNavi.bundle` 在 .app 根目录）。
- **产出**：`GPSTracker-unsigned.ipa` 约 70.8 MB，主程序 arm64、151 MB。
- **已修**：`SpeedGauge.swift` 里 `cos/sin` 的 CGFloat/Double 重载歧义（编译报
  `ambiguous use of 'cos'`）→ 显式 `CGFloat(cos(rad))`。

## v1.1 修复（实测）
- `AMapServices` 单例选择器是 **`sharedServices`**；写成 `sharedInstance` 会导致 apiKey 永远设不上。
- 隐私合规在 **`AMapNaviManagerConfig` 的实例方法**上（`updatePrivacyShow:privacyInfo:` / `updatePrivacyAgree:`），
  不是 `AMapServices` 的类方法；放到错误的类上会静默失败，表现为"巡航初始化失败"。
- `setUserTrackingMode(.follow)` 在地图还没有定位时**不生效**，必须等
  `mapView(_:didUpdate:)` 第一帧有效定位后，先 `setRegion(600m)` 再切 `followWithHeading`。
