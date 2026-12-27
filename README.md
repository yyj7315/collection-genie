# 收藏夹精灵

面向 HarmonyOS 的本地收藏内容管理 MVP。通过系统分享把抖音精选、哔哩哔哩、小红书、快手、微博、知乎等内容链接收进统一内容库，并完成自动分类、重复分享合并、搜索、状态管理和使用统计。

![收藏夹精灵应用图标](AppScope/resources/base/media/collection_icon.png)

当前版本：`0.4.10`
0.4.10 按华为审核反馈统一安装后桌面图标与商店图标，并修复内容库时间排序按钮无响应。华为应用市场在架版本为 0.4.8，0.4.9 审核未通过；0.4.10 已重新提交审核，当前预审中。

## 已实现功能

- 抖音精选、哔哩哔哩、小红书、快手、微博、知乎、视频平台和常用内容网站的“系统分享”入口
- 根据分享链接域名识别已知平台；未知 HTTPS 域名保留实际域名，不再统一归为“其他来源”
- 启动时自动修正历史错误来源
- 分享后自动保存标题、链接、来源平台或域名和收藏时间
- 基于规则的内容自动分类
- 同一内容重复分享时合并为一条记录并累计分享次数
- 分类筛选、标题/作者/标签/笔记搜索
- 内容库可新增自定义归类，归类持久化到本地数据库，并同步用于筛选、统计和详情页
- 内容详情、打开原视频、复制链接
- 手动修改分类、状态和笔记
- 首页剪贴板快捷收录：通过系统 `PasteButton` 临时授权，只在用户点击时读取
- 截图二维码识别：从相册选择截图，识别二维码中的 HTTPS/HTTP 链接并收录
- 文本选择扩展：在支持划词扩展的电脑/二合一设备上，通过系统划词面板收藏选中的文字
- 首页指标、最近收录、今日回看
- 分类分布、打开数、完成数和待清理统计
- 本地关系型数据库持久化
- 数据库 schema v2 与增量迁移机制，新增 `categories` 表并保留既有收藏
- 优先通过 AppGallery Kit 检查应用市场更新，并保留自定义 HTTPS 清单作为发布渠道不可用时的备用方式
- 默认不联网、不登录抖音、不读取抖音私有收藏

## 真机验证结果

已在华为 `PLA-AL10`、HarmonyOS `7.0.0.111`、API 26、抖音精选 `41.3.0` 上验证：

- 分享面板中可找到“收藏夹精灵”
- 可从“系统分享”成功传回抖音分享链接
- 首次分享自动收录并分类
- 重复分享同一链接不会产生重复记录
- 分享次数能够累计
- 分类、完成状态可即时修改
- 统计页与详情页可以正常使用
- 0.4.10 覆盖安装后保留原有收藏；桌面图标与商店图标一致，内容库时间排序可双向切换并更新列表

详细记录见 [TEST_RESULT.md](TEST_RESULT.md)。

## 关键截图

![系统分享面板](artifacts/v0.3.2-share-panel.jpeg)

![收藏首页与快捷收录](artifacts/v0.4.0-home.jpeg)

![内容库与自定义归类](artifacts/v0.4.0-library.jpeg)

![剪贴板收录结果](artifacts/v0.4.0-paste-result.jpeg)

![截图二维码收录结果](artifacts/v0.4.0-qr-result.jpeg)

![内容详情](artifacts/v0.4.0-detail.jpeg)

![自定义归类](artifacts/v0.4.0-category-assigned.jpeg)

![统计页面](artifacts/v0.4.0-stats.jpeg)

![版本升级](artifacts/v0.4.0-settings.jpeg)

![在线更新检查](artifacts/v0.4.0-update-check.jpeg)

## 技术方案

- ArkTS / ArkUI
- HarmonyOS API 26
- `@kit.ShareKit` 接收系统分享
- `@kit.ArkData` 关系型数据库持久化
- `@kit.BasicServicesKit` 剪贴板
- 本地规则分类与规范化链接去重

核心文件：

- `entry/src/main/ets/entryability/EntryAbility.ets`：接收和分析系统分享数据。
- `entry/src/main/ets/data/CollectionRepository.ets`：收藏数据模型、分类、去重和数据库操作。
- `entry/src/main/ets/pages/Index.ets`：首页、内容库、统计、详情和设置界面。
- `entry/src/main/ets/selectionextability/SelectionExtAbility.ets`：系统文本选择扩展。
- `entry/src/main/ets/pages/SelectionMenuPanel.ets`：划词后的快捷收藏面板。
- `entry/src/main/module.json5`：注册系统分享目标。

## 安装包

可安装的 HAP 包：

[artifacts/collection-genie-0.4.10.hap](artifacts/collection-genie-0.4.10.hap)

SHA-256：

```text
8012239633f3fd4f9085a8fa9d97e0fbfda627f40696f652c59b1c5ccdebe56b
```

华为应用市场使用正式签名的 App Pack：

[artifacts/collection-genie-0.4.10.app](artifacts/collection-genie-0.4.10.app)

SHA-256：

```text
cdffdfa89a0bbdc891e11042bd6cd2d86e610517fe4aec6c8c496a64568a37ad
```

该 HAP 使用正式发布证书和发布 Profile 签名，与调试签名版本不能直接覆盖安装。

## 使用方式

1. 打开抖音精选视频详情页。
2. 点击右下角“分享”。
3. 在抖音分享面板的底部横向滑动，选择“系统分享”。
4. 在系统分享面板中向左滑动，选择“收藏夹精灵”。
5. 回到收藏夹精灵后，内容会进入内容库并自动分类。

哔哩哔哩、小红书、快手、微博、知乎等应用同样通过“分享 → 系统分享 → 收藏夹精灵”收录。

其他收录方式：

1. 复制视频分享文字或链接，在首页点击系统“粘贴”按钮，完成后自动收录。
2. 保存包含二维码的截图，在首页点击“识别截图二维码”，选择图片后自动提取链接。
3. 在电脑/二合一设备的支持应用中选中文字，通过系统划词菜单选择“收藏夹精灵”。

自定义归类：进入“内容库”，在搜索框下方输入归类名称并点击“新增归类”。该归类会立即出现在分类筛选、统计分布和内容详情中。

隐私政策：[PRIVACY.md](PRIVACY.md)

华为应用市场上架资料：[STORE_LISTING.md](STORE_LISTING.md)

## 版本升级

“我的”页面可以：

1. 优先调用 AppGallery Kit 检查应用市场更新。
2. 应用市场检查成功时直接给出结果，不再额外请求 CDN 清单。
3. 仅在应用市场检查不可用时，从可配置的 HTTPS 清单读取版本信息。
4. 备用渠道下载 HAP 并校验 SHA-256，校验通过后由用户通过系统文件选择器保存 HAP。

仓库内的 [update-manifest.json](update-manifest.json) 是清单模板和字段示例。仓库已经公开，默认通过 jsDelivr 的 `latest` 标签读取清单，发布新版本标签即可自动更新；也可以在“我的”页面替换为其他可匿名访问的 HTTPS 地址。

应用市场发布的版本通过应用市场更新。用于开发调试的 HAP 可保存后在电脑上使用 DevEco Studio 或 `hdc install` 安装，覆盖安装要求签名兼容。参见[应用市场更新](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/store-update/)和[华为设备连接器](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/hdc/)。

## 开发与构建

建议使用 DevEco Studio 6.0 或更高版本，并安装 HarmonyOS API 26 Release SDK。

1. 用 DevEco Studio 打开项目根目录。
2. 在 `Project Structure > Signing Configs` 中配置自动调试签名。
3. 连接真机并运行 `entry` 模块。

注意：当前工程实际目录包含中文字符。本项目验证时发现 Hvigor 命令行不接受中文项目路径，因此命令行构建使用了 ASCII 临时目录。后续持续开发建议将工程放到例如 `D:\collection-genie` 的纯英文路径。

## 当前限制

- 不自动读取抖音账号下的既有收藏。
- 只处理用户主动分享到应用的内容。
- HarmonyOS 的文本选择扩展目前只支持 PC/二合一设备，Android 风格手机不显示该划词入口；手机请使用分享、剪贴板和截图二维码方式。
- 平台来源依赖分享链接中的域名；无法识别的链接显示为“其他来源”。
- 抖音短链接暂不保证能解析封面、作者、时长等完整元数据。
- 由于系统内存在两个抖音应用，点击“打开原视频”时可能显示应用选择器。
- 自动分类当前为本地关键词规则，后续可接入端侧或云端模型提高准确率。
- 归类当前支持新增与使用，暂不支持删除或重命名。
- 尚未实现账号同步、多设备同步、文件导入导出和批量清理。

## 验证命令

本机测试环境曾使用：

```powershell
hdc list targets -v
```

设备应显示为 `Connected`。完整签名、安装和界面验证过程见 [TEST_RESULT.md](TEST_RESULT.md)。
