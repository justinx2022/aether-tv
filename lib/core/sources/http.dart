import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

const kUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

final Dio http = Dio(BaseOptions(
  connectTimeout: const Duration(seconds: 8),
  receiveTimeout: const Duration(seconds: 12),
  sendTimeout: const Duration(seconds: 8),
  followRedirects: true,
  validateStatus: (s) => s != null && s < 400,
))
  ..options.headers['User-Agent'] = kUserAgent
  ..options.headers['Accept'] = '*/*';

/// GET JSON with headers; returns null on any failure.
Future<dynamic> getJson(String url, {Map<String, String>? headers}) async {
  try {
    final res = await http.get(url,
        options: Options(headers: headers, responseType: ResponseType.json));
    return res.data;
  } catch (_) {
    return null;
  }
}

/// GET text with headers; returns null on any failure.
Future<String?> getText(String url, {Map<String, String>? headers}) async {
  try {
    final res = await http.get(url,
        options: Options(headers: headers, responseType: ResponseType.plain));
    return res.data as String?;
  } catch (_) {
    return null;
  }
}

/// Runs [fn] with a hard timeout; returns null when it times out or throws.
Future<T?> withTimeout<T>(Future<T> fn, Duration d) {
  return fn.timeout(d, onTimeout: () => throw TimeoutException('t')).catchError((_) => null as T?);
}

/// Lightweight quality parser shared by extractors.
int parseQuality(String s) {
  final l = s.toLowerCase();
  if (l.contains('2160') || l.contains('4k') || l.contains('uhd')) return 2160;
  if (l.contains('1080') || l.contains('fhd') || l.contains('bluray')) return 1080;
  if (l.contains('720') || l.contains('hd')) return 720;
  if (l.contains('480')) return 480;
  return 0;
}

String jsonEncodePretty(Object o) => const JsonEncoder.withIndent('  ').convert(o);
