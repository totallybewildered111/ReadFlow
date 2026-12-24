# ReadFlow 0.5

从书架导入 TXT 或 EPUB 后进入分析页。填写兼容接口地址与密钥，点「读取模型」搜索并选择，也可手填模型 ID。点「保存接口设置」可单独保存。确认发送后分析，成功才展示重点卡。点卡片看 AI 总结的前因、解读与后续，点「原文」核对对应章节和高亮引用。地图、搜索与回看均围绕重点卡。内置两篇样文仍可离线体验。

Android 0.5 调试包使用独立应用 ID，可与 0.4 并存。两版数据独立，需重新导入。使用全新临时签名生成的其他调试包可能无法覆盖安装。

本地阅读原型，含 Android、iOS 工程以及同代码的 Web 预览。打开即读《桃花源记》，左上书架可换《岳阳楼记》。上下滑动或点击进度条两侧的箭头翻页。点正文展开前后文，点原文定位到全篇。收藏、最近阅读、每篇进度和主题保存在本机。清理应用数据会重置记录。

## 从 GitHub 获取项目
请下载或克隆完整仓库，保留根目录的 `fonts`。两份中文字体按原始字节分片，使用 Python 3.9+ 自动还原并校验。Windows 构建脚本、预览启动器和 GitHub Actions 会执行此步骤。手动运行 Flutter 命令前，先在仓库根目录运行 `python3 preview/restore_fonts.py`，Windows 可用 `py -3 preview/restore_fonts.py`。

## 阅读体验
- 顶部 Aa 切换宋体与黑体、16–32 字号、1.3–2.1 倍行高，以及米白、浅绿、亮白和夜间四种背景。偏好与段内位置保存在当前设备。右上角月亮可切回上次浅色背景。
- 阅读页按可用空间测量文字。上下切换卡片或样文段落，遇到段内页码时左右滑动或点击左右箭头翻页，极低高度下段内可滚动。段号保持稳定。读完本段再上滑，以免跳过本段余下文字。
- 放大镜搜索重点卡的解读或样文正文，可跨段。搜索忽略英文大小写，不含导读、标题及排版换行。搜索结果定位到命中首段，橙色显示匹配范围。跳到其他段后点“回到原处”可撤销最近的跳转。历史栈保留本次会话最近 50 次跳转，普通滑动不入栈。
- AI 导读中展开“预估用量与费用”，按同一币种填写每百万输入和输出 tokens 单价。首次全书估算忽略缓存、重试和额外推理费用，不会发起接口请求。单价保存在本机，不与模型绑定，切换服务后请自行调整。
- Windows 源码构建可运行根目录 Build-Android.cmd。先安装 Flutter 3.32.8、Java 17 和配置好的 Android SDK，确认 flutter doctor 可识别工具链。脚本执行依赖安装、静态检查、单元测试、调试 APK 构建。当前包中不含 APK。

## 本地导入
解压整个项目，Windows 在安装 Python 3 后双击 preview/Start.cmd，或运行 python preview/start.py。请在同一浏览器、同一地址使用，避免无痕窗口。左上角书架 → 导入本地书籍 → 选 examples 中的《渡口》或自己的书。两份示例正文相同，格式不同，作为两本书保存。

- TXT 支持 UTF-8、带 BOM 的 UTF-16 LE/BE。用独立行的“第一章”“第3回”“Chapter 1”等标题识别章节。GBK 文本请先转成 UTF-8。
- EPUB 读取未加密的文本型电子书，按 OPF spine 顺序提取 XHTML 正文。忽略图片、排版、脚本和部分注释，图片版、DRM 及复杂固定布局不支持。
- 单文件上限 16 MiB，正文最多 250 万 UTF-16 单位、6 万片段。EPUB 最多 6000 条目，单个读取条目最多 8 MiB，读取内容解压后累计最多 24 MiB。只使用可信来源文件。
- 章节内合并软换行，按完整句组织分析段，不在固定字数截断。超过 8000 字仍无法断开的文本需整理后再分析。
- Hive 保存提取的正文与元数据，SharedPreferences 保存收藏、位置与主题。Web 使用浏览器站点存储。书架垃圾桶移除本地副本及对应记录，不修改源文件。当前全部书目载入内存，超长书在 Web 上可能短暂停顿。移除前自行保留源文件。
- 新增 file_picker、archive、xml、html、Hive 等开源依赖。mobile/lib/importer.dart 负责解析，mobile/lib/session.dart 管理本地存储。

## 运行
Flutter 3.32.8，Dart 3.8.1。在 mobile 目录执行
```sh
flutter pub get
flutter analyze
flutter test
flutter run
```
Android 需配置 Android SDK，调试包可用 flutter build apk --debug。iOS 使用 macOS、Xcode 和 CocoaPods，真机需签名。附 GitHub Actions 配置，可在推送到自己的仓库后运行 Android 调试包与 iOS 模拟器构建。未在此处执行 CI。
Web 预览可在 mobile 内执行 flutter build web --no-web-resources-cdn 后通过 HTTP 访问 build/web。

## 组件
- [Smooth Page Indicator 1.2.1](https://github.com/Milad-Akarie/smooth_page_indicator) 用于联动翻页指示与点击跳转，MIT。
- [Phosphor Flutter 2.1.0](https://github.com/phosphor-icons/flutter) 提供工具栏与收藏图标，MIT。
- Flutter PageView 和 showModalBottomSheet 处理垂直翻页和详情。状态使用 Riverpod 与 SharedPreferences，导航使用 GoRouter。
- assets 下包含 Noto Serif / Sans CJK SC 子集和 Roboto，许可见同目录。已扩充常用汉字、标点和假名字形。

## AI 阅读
详见 preview/README.txt。Start-AI.cmd 或 python start.py --ai 提供可选的本机中转。也可通过 READFLOW_BASE_URL 和 READFLOW_API_KEY 环境变量配置，避免把密钥写入工程。该中转仅适合个人本机试用，绑定回环地址，拒绝跨站浏览器请求与上游重定向。不可作为公网服务。若直接使用移动客户端，请配置自己的 HTTPS 兼容服务与临时访问令牌。Web 直连需服务端允许跨域。

- 勾选同意并开始后才发送书名、章节与正文。每组最多 24 段。短书一次分析，长书先分组梳理，分层合并出全书提要，再结合全书、前后组提要和本组原文生成 0–3 张重点卡。长书原文会发送两轮，可能收费。
- 非流式 Chat Completions，模型需支持 system 消息、中文与 JSON 指令。建议先用短篇验证。单次请求超时 120 秒。失败不会自动重试；暂停不保证服务端已取消计费。重开导读页用同一模型继续，已验证的批次按书籍、接口地址、模型、提示词及输入内容复用。切换本机中转上游但模型同名时，清除该书缓存后重新分析。
- 原文来自本地。卡片引用必须在对应段落唯一匹配。校验可排除部分照抄、碎句和错误引用，无法保证语义正确。清除导入书分析会一起清除该书的卡片收藏与进度。
- 移动版使用 flutter_secure_storage 保存用户填写的密钥并关联接口。修改地址会清空表单中的密钥与模型。网页不保存密钥。地址、模型、原文和分析缓存均为普通本地数据，请勿在地址中包含凭证。
- 在工程根目录运行 python tests/relay_test.py 测试本机中转。Flutter 测试使用模拟接口，未进行付费模型质量评测、移动设备真机或应用商店验证。当前无账号同步，手机竖屏优先，小屏正文可点击展开。
