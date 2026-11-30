import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import '../models/file_item.dart';
import 'native_channel.dart';

class WifiServerService {
  HttpServer? _server;
  String? _url;

  bool get isRunning => _server != null;
  String? get url => _url;

  Future<String> start(String rootPath, {int port = 8899}) async {
    if (_server != null && _url != null) return _url!;
    final ip = await NativeChannel.getLocalIpAddress();
    _server = await HttpServer.bind(InternetAddress.anyIPv4, port);
    _url = 'http://$ip:$port';

    _server!.listen((HttpRequest req) async {
      try {
        final rawPath = Uri.decodeComponent(req.uri.path);
        final relative = rawPath.startsWith('/') ? rawPath.substring(1) : rawPath;
        final fullPath = p.normalize(p.join(rootPath, relative));

        if (!fullPath.startsWith(rootPath)) {
          req.response.statusCode = HttpStatus.forbidden;
          await req.response.close();
          return;
        }

        final type = FileSystemEntity.typeSync(fullPath);
        if (type == FileSystemEntityType.file) {
          final file = File(fullPath);
          req.response.headers.contentType = ContentType.binary;
          req.response.headers.set(
            'Content-Disposition',
            'attachment; filename="${Uri.encodeComponent(p.basename(fullPath))}"',
          );
          await req.response.addStream(file.openRead());
          await req.response.close();
          return;
        }

        if (type == FileSystemEntityType.directory) {
          final entries = Directory(fullPath).listSync(followLinks: false);
          entries.sort((a, b) {
            final aDir = a is Directory;
            final bDir = b is Directory;
            if (aDir != bDir) return aDir ? -1 : 1;
            return p.basename(a.path).compareTo(p.basename(b.path));
          });

          final buf = StringBuffer();
          buf.writeln('<!DOCTYPE html><html dir="rtl" lang="ar"><head>');
          buf.writeln('<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">');
          buf.writeln('<title>مدير الملفات - مشاركة Wi-Fi</title>');
          buf.writeln('<style>body{font-family:sans-serif;background:#f2f4f8;margin:0;padding:16px}h2{color:#3385ff}a{text-decoration:none;color:#222;display:flex;justify-content:space-between;background:#fff;padding:12px 16px;margin:6px 0;border-radius:10px;box-shadow:0 1px 3px rgba(0,0,0,.06)}a:hover{background:#eef4ff}</style>');
          buf.writeln('</head><body>');
          buf.writeln('<h2>📁 مدير الملفات (${relative.isEmpty ? "التخزين الداخلي" : relative})</h2>');
          if (relative.isNotEmpty) {
            final parentRel = p.dirname(relative);
            final parentHref = parentRel == '.' ? '/' : '/$parentRel';
            buf.writeln('<a href="$parentHref"><span>⬆️ رجوع للأعلى</span><span></span></a>');
          }
          for (final e in entries) {
            final name = p.basename(e.path);
            if (name.startsWith('.')) continue;
            final rel = p.relative(e.path, from: rootPath);
            final href = '/${rel.split(Platform.pathSeparator).map(Uri.encodeComponent).join('/')}';
            final isDir = e is Directory;
            final size = isDir ? 'مجلد' : FormatUtils.formatSize(File(e.path).lengthSync());
            final icon = isDir ? '📁' : '📄';
            buf.writeln('<a href="$href"><span>$icon ${htmlEscape.convert(name)}</span><span style="color:#666">$size</span></a>');
          }
          buf.writeln('</body></html>');
          req.response.headers.contentType = ContentType.html;
          req.response.write(buf.toString());
          await req.response.close();
          return;
        }

        req.response.statusCode = HttpStatus.notFound;
        req.response.write('Not Found');
        await req.response.close();
      } catch (_) {
        try {
          req.response.statusCode = HttpStatus.internalServerError;
          await req.response.close();
        } catch (_) {}
      }
    });

    return _url!;
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
    _url = null;
  }
}
