import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'wire.dart';

typedef ChunkReader = Future<Uint8List> Function(int from, int to);

class _Fed {
  const _Fed(this.size, this.ext, this.read);

  final int size;
  final String ext;
  final ChunkReader read;
}

class SongFeed {
  static const _ahead = 4;
  static const _types = {
    'flac': 'audio/flac',
    'mp3': 'audio/mpeg',
    'm4a': 'audio/mp4',
    'aac': 'audio/aac',
    'ogg': 'audio/ogg',
    'opus': 'audio/ogg',
    'wav': 'audio/wav',
  };

  final _secret = token(24);
  final _songs = <String, _Fed>{};
  HttpServer? _server;

  Future<Uri> add(String id, String ext, int size, ChunkReader read) async {
    final server = _server ??= await _open();
    _songs
      ..clear()
      ..[id] = _Fed(size, ext, read);
    return Uri(
      scheme: 'http',
      host: InternetAddress.loopbackIPv4.address,
      port: server.port,
      path: '/$_secret/$id.$ext',
    );
  }

  Future<HttpServer> _open() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) => _serve(request).catchError((_) {}));
    return server;
  }

  void close() {
    _songs.clear();
    _server?.close(force: true).ignore();
    _server = null;
  }

  Future<void> _serve(HttpRequest request) async {
    final response = request.response;
    final path = request.uri.pathSegments;
    final song = path.length == 2 && path.first == _secret
        ? _songs[path.last.split('.').first]
        : null;
    if (song == null || (request.method != 'GET' && request.method != 'HEAD')) {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }
    final range = RegExp(
      r'^bytes=(\d{1,15})-(\d{0,15})$',
    ).firstMatch(request.headers.value(HttpHeaders.rangeHeader) ?? '');
    final from = range == null ? 0 : int.parse(range[1]!);
    final last = range == null || range[2]!.isEmpty
        ? song.size
        : math.min(song.size, int.parse(range[2]!) + 1);
    if (from >= song.size || last <= from) {
      response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
      response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes */${song.size}',
      );
      await response.close();
      return;
    }
    response
      ..statusCode = range == null ? HttpStatus.ok : HttpStatus.partialContent
      ..bufferOutput = false
      ..contentLength = last - from;
    response.headers
      ..set(HttpHeaders.acceptRangesHeader, 'bytes')
      ..set(HttpHeaders.contentTypeHeader, _types[song.ext]!);
    if (range != null) {
      response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes $from-${last - 1}/${song.size}',
      );
    }
    if (request.method == 'GET') {
      await response.addStream(pull(song.read, from, last));
    }
    await response.close();
  }

  static Stream<List<int>> pull(ChunkReader read, int from, int to) async* {
    final asked = ListQueue<Future<Uint8List>>();
    var next = from;
    void ask() {
      while (asked.length < _ahead && next < to) {
        final end = math.min(next - next % chunkBytes + chunkBytes, to);
        asked.addLast(read(next, end)..ignore());
        next = end;
      }
    }

    ask();
    while (asked.isNotEmpty) {
      final bytes = await asked.removeFirst();
      ask();
      yield bytes;
    }
  }
}
