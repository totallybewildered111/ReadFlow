# ReadFlow
在 mobile 目录运行 dart format lib test、flutter analyze、flutter test。
lib/books.dart 存放本地样文。原文、标注和解释分开，新增段落必须通过唯一匹配测试。
lib/session.dart 管理本地状态。变更书目顺序前先为收藏及进度迁移稳定 ID。
lib/main.dart 为阅读入口，lib/library.dart 为辅助页面。优先复用 Phosphor 与 Smooth Page Indicator。
新增样文时检查字体回退。不要在客户端写入服务密钥。
