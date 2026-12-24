# ReadFlow 0.4
本地阅读原型，含 Android、iOS 工程以及同代码的 Web 预览。打开即读《桃花源记》，左上书架可换《岳阳楼记》。上下滑动或点击进度条两侧的箭头翻页。点正文展开前后文，点原文定位到全篇。收藏、最近阅读、每篇进度和主题保存在本机。清理应用数据会重置记录。

## 从 GitHub 获取项目
请下载或克隆完整仓库，保留根目录的 `fonts`。两份中文字体按原始字节分片，使用 Python 3.9+ 自动还原并校验。Windows 构建脚本、预览启动器和 GitHub Actions 会执行此步骤。手动运行 Flutter 命令前，先在仓库根目录运行 `python3 preview/restore_fonts.py`，Windows 可用 `py -3 preview/restore_fonts.py`。

## 0.4 阅读体验
- 顶部 Aa 切换宋体与黑体、16–32 字号、1.3–2.1 倍行高，以及米白、浅绿、亮白和夜间四种背景。偏好与段内位置保存在当前设备。右上角月亮可切回上次浅色背景。
- 阅读页按可用空间测量文字。上下切换原文段落，遇到段内页码时左右滑动或点击左右箭头翻页，极低高度下段内可滚动。段号保持稳定。读完本段再上滑，以免跳过本段余下文字。
- 放大镜搜索当前书籍的连续正文，可跨段。搜索忽略英文大小写，不含导读、标题及排版换行。搜索结果定位到命中首段，橙色显示匹配范围。跳到其他段后点“回到原处”可撤销最近的跳转。历史栈保留本次会话最近 50 次跳转，普通滑动不入栈。
- AI 导读中展开“预估用量与费用”，按同一币种填写每百万输入和输出 tokens 单价。首次全书估算忽略缓存、重试和额外推理费用，不会发起接口请求。单价保存在本机，不与模型绑定，切换服务后请自行调整。
- Windows 源码构建可运行根目录 Build-Android.cmd。先安装 Flutter 3.32.8、Java 17 和配置好的 Android SDK，确认 flutter doctor 可识别工具链。脚本执行依赖安装、静态检查、单元测试、调试 APK 构建。当前包中不含 APK。

## 本地导入
解压整个项目，Windows 在安装 Python 3 后双击 preview/Start.cmd，或运行 python preview/start.py。请在同一浏览器、同一地址使用，避免无痕窗口。左上角书架 → 导入本地书籍 → 选 examples 中的《渡口》或自己的书。两份示例正文相同，格式不同，作为两本书保存。一本书有两章、六段，第二章从第 4 段开始。

- TXT 支持 UTF-8、带 BOM 的 UTF-16 LE/BE。用独立行的“第一章”“第3回”“Chapter 1”等标题识别章节。GBK 文本请先转成 UTF-8。
- EPUB 读取未加密的文本型电子书，按 OPF spine 顺序提取 XHTML 正文。忽略图片、排版、脚本和部分注释，图片版、DRM 及复杂固定布局不支持。
- 单文件上限 16 MiB，正文最多 250 万 UTF-16 单位、6 万片段。EPUB 最多 6000 条目，单个读取条目最多 8 MiB，读取内容解压后累计最多 24 MiB。只使用可信来源文件。
- 章节内按行、标点和长度切分。上下文显示相邻片段，阅读地图可跳到任意段，回看中的本书章节可跳到章首。长书使用滑杆。重复导入字节相同的文件会恢复原有位置。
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

- 默认不发送书籍。勾选同意并启动后，标题、章节名和原文（每批最多 24 段，附左右各一个相邻片段）会提交给配置的服务。远程处理及留存由服务方决定。单批提要直接用作短书提要，长书将每 24 份提要合并，逐层汇总。每段的等级和导读基于局部批次，全书提要不会再次修订段落判断。
- 非流式 Chat Completions，模型需支持 system 消息、中文与 JSON 指令。建议先用短篇验证。单次请求超时 120 秒。失败不会自动重试；暂停不保证服务端已取消计费。重开导读页用同一模型继续，已验证的批次按书籍、接口地址、模型、提示词及输入内容复用。切换本机中转上游但模型同名时，清除该书缓存后重新分析。
- 原文来自本地。模型只给出选段、等级和解释，精读标记必须能唯一匹配原文。逐字匹配不保证解释正确。回看、地图与收藏使用原始段号，精读模式不会删除其他段落。可随时清除分析恢复原始状态。
- 本机保存地址、模型名、批次与分析结果，不保存访问令牌。请勿将凭证放入地址。缓存为普通本地数据，非加密保险库。令牌不会写入工程，关闭页面或退出中转后重新输入。
- 在工程根目录运行 python tests/relay_test.py 测试本机中转。Flutter 测试使用模拟接口，未进行付费模型质量评测、移动设备真机或应用商店验证。当前无账号同步，手机竖屏优先，小屏正文可点击展开。
