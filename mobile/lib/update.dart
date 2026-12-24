import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

class UpdateButton extends StatefulWidget {
  const UpdateButton({super.key});
  @override
  State<UpdateButton> createState() => _UpdateState();
}

class _UpdateState extends State<UpdateButton> {
  static const channel = MethodChannel('readflow/update');
  bool busy = false;
  String message = '';
  Future<void> check() async {
    setState(() {
      busy = true;
      message = '正在检查更新…';
    });
    try {
      final from = await channel.invokeMethod<int>('version');
      final r = await http
          .get(
            Uri.https(
              'raw.githubusercontent.com',
              '/totallybewildered111/ReadFlow/main/updates/$from.json',
            ),
          )
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) throw const FormatException();
      final info = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      final to = info['to'] as int;
      if (info['from'] != from || from == null || to < from) {
        throw const FormatException();
      }
      if (to == from) {
        message = '当前已是最新版本';
        return;
      }
      if (!mounted) return;
      final size = ((info['bytes'] as int) / 1048576).toStringAsFixed(2);
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('发现新版本'),
          content: Text('下载 $size MiB 增量包并打开安装器？安装会重启应用，请先暂停分析。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('稍后'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('下载更新'),
            ),
          ],
        ),
      );
      if (!mounted || ok != true) {
        message = '';
        return;
      }
      setState(() => message = '正在下载并校验增量包…');
      final ready = await channel.invokeMethod<bool>('apply', info);
      message = ready == true ? '请在系统安装器中确认更新' : '允许安装后，返回再点检查更新即可复用下载。';
    } on PlatformException {
      message = '更新失败，请核对网络、存储空间和安装来源。';
    } catch (_) {
      message = '更新渠道暂时无法连接，请稍后再试。';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TextButton.icon(
        onPressed: busy ? null : check,
        icon: const Icon(Icons.system_update),
        label: const Text('检查更新'),
      ),
      if (message.isNotEmpty) Text(message),
    ],
  );
}
