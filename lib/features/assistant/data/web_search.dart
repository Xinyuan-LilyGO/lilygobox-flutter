/*
 * @Description: 免 API Key 的网页搜索服务，优先使用 Bing，失败或无结果时回退 DuckDuckGo。
 */
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../domain/web_failure.dart';

typedef WebSearchFetcher = Future<String> Function(
  Uri uri, {
  Future<void>? abort,
});

class WebSearchResult {
  const WebSearchResult({
    required this.title,
    required this.url,
    required this.snippet,
  });

  final String title;
  final String url;
  final String snippet;

  Map<String, String> toJson() => {
    'title': title,
    'url': url,
    'snippet': snippet,
  };
}

class WebSearchService {
  WebSearchService({
    this.fetchHtml,
    this.timeout = const Duration(seconds: 15),
    this.maxBytes = 4 * 1024 * 1024,
  });

  final WebSearchFetcher? fetchHtml;
  final Duration timeout;
  final int maxBytes;

  static const int defaultLimit = 5;
  static const int maxLimit = 30;
  static const int maxQueryLength = 256;

  static String validateQuery(Object? value) {
    if (value is! String) {
      throw const FormatException('Invalid search query');
    }
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed.length > maxQueryLength) {
      throw const FormatException('Invalid search query');
    }
    return trimmed;
  }

  static int validateLimit(Object? value) {
    final limit = value ?? defaultLimit;
    if (limit is! int || limit < 1 || limit > maxLimit) {
      throw const FormatException('Invalid search limit');
    }
    return limit;
  }

  Future<String> search(
    Object? rawQuery, {
    Object? rawLimit,
    Future<void>? abort,
  }) async {
    final query = validateQuery(rawQuery);
    final limit = validateLimit(rawLimit);
    final bingUri = Uri.https('cn.bing.com', '/search', {
      'q': query,
      'count': '$limit',
    });
    final ddgUri = Uri.https('html.duckduckgo.com', '/html/', {'q': query});

    Object? firstError;
    try {
      final html = await _fetch(bingUri, abort: abort);
      final results = parseBingHtml(html, limit: limit);
      if (results.isNotEmpty) {
        return jsonEncode({
          'query': query,
          'engine': 'bing',
          'results': [for (final r in results) r.toJson()],
        });
      }
    } on AiWebFailure catch (error) {
      if (error.problem == AiWebProblem.cancelled) rethrow;
      firstError = error;
    } catch (error) {
      firstError = error;
    }

    try {
      final html = await _fetch(ddgUri, abort: abort);
      final results = parseDuckDuckGoHtml(html, limit: limit);
      return jsonEncode({
        'query': query,
        'engine': 'duckduckgo',
        'results': [for (final r in results) r.toJson()],
      });
    } on AiWebFailure {
      rethrow;
    } catch (_) {
      if (firstError is AiWebFailure) rethrow;
      throw const AiWebFailure(AiWebProblem.connection);
    }
  }

  Future<String> _fetch(Uri uri, {Future<void>? abort}) {
    final custom = fetchHtml;
    if (custom != null) return custom(uri, abort: abort);
    return _defaultFetch(uri, abort: abort);
  }

  Future<String> _defaultFetch(Uri uri, {Future<void>? abort}) async {
    final client = HttpClient()..connectionTimeout = timeout;
    var cancelled = false;
    StreamSubscription<void>? abortSub;
    if (abort != null) {
      abortSub = abort.asStream().listen((_) {
        cancelled = true;
        client.close(force: true);
      });
    }
    try {
      final request = await client.getUrl(uri).timeout(timeout);
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
        'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
      );
      request.headers.set(
        HttpHeaders.acceptLanguageHeader,
        'zh-CN,zh;q=0.9,en;q=0.8',
      );
      final response = await request.close().timeout(timeout);
      if (response.statusCode >= 400) {
        throw AiWebFailure(
          AiWebProblem.httpStatus,
          statusCode: response.statusCode,
        );
      }
      final bytes = <int>[];
      await for (final chunk in response.timeout(timeout)) {
        if (cancelled) throw const AiWebFailure(AiWebProblem.cancelled);
        final remaining = maxBytes - bytes.length;
        if (remaining <= 0) break;
        bytes.addAll(
          chunk.length <= remaining ? chunk : chunk.sublist(0, remaining),
        );
      }
      return utf8.decode(bytes, allowMalformed: true);
    } on TimeoutException {
      throw const AiWebFailure(AiWebProblem.timeout);
    } on SocketException {
      if (cancelled) throw const AiWebFailure(AiWebProblem.cancelled);
      throw const AiWebFailure(AiWebProblem.connection);
    } finally {
      await abortSub?.cancel();
      client.close(force: true);
    }
  }

  static List<WebSearchResult> parseBingHtml(
    String html, {
    int limit = defaultLimit,
  }) {
    final results = <WebSearchResult>[];
    final seenUrls = <String>{};
    final blockPattern = RegExp(
      r'<li\b[^>]*class="[^"]*\bb_algo\b[^"]*"[^>]*>(.*?)</li>',
      caseSensitive: false,
      dotAll: true,
    );
    final linkPattern = RegExp(
      r'<h2[^>]*>.*?<a\b[^>]*href="([^"]+)"[^>]*>(.*?)</a>',
      caseSensitive: false,
      dotAll: true,
    );
    final snippetPattern = RegExp(
      r'<p\b[^>]*>(.*?)</p>',
      caseSensitive: false,
      dotAll: true,
    );
    for (final block in blockPattern.allMatches(html)) {
      if (results.length >= limit) break;
      final body = block.group(1) ?? '';
      final link = linkPattern.firstMatch(body);
      if (link == null) continue;
      final rawUrl = _decodeHtml(link.group(1) ?? '');
      final url = _unwrapBingUrl(rawUrl);
      final title = _cleanText(link.group(2) ?? '');
      if (url == null || title.isEmpty || !seenUrls.add(url)) continue;
      final snippetMatch = snippetPattern.firstMatch(body);
      final snippet = _cleanText(snippetMatch?.group(1) ?? '');
      results.add(WebSearchResult(title: title, url: url, snippet: snippet));
    }
    return results;
  }

  static List<WebSearchResult> parseDuckDuckGoHtml(
    String html, {
    int limit = defaultLimit,
  }) {
    final results = <WebSearchResult>[];
    final seenUrls = <String>{};
    final linkPattern = RegExp(
      r'<a\b[^>]*class="[^"]*\bresult__a\b[^"]*"[^>]*href="([^"]+)"[^>]*>(.*?)</a>',
      caseSensitive: false,
      dotAll: true,
    );
    final snippetPattern = RegExp(
      r'<(?:a|div|span)\b[^>]*class="[^"]*\bresult__snippet\b[^"]*"[^>]*>(.*?)</(?:a|div|span)>',
      caseSensitive: false,
      dotAll: true,
    );
    final links = linkPattern.allMatches(html).toList();
    final snippets = snippetPattern.allMatches(html).toList();
    for (var i = 0; i < links.length && results.length < limit; i++) {
      final link = links[i];
      final rawUrl = _decodeHtml(link.group(1) ?? '');
      final url = _unwrapDuckDuckGoUrl(rawUrl);
      final title = _cleanText(link.group(2) ?? '');
      if (url == null || title.isEmpty || !seenUrls.add(url)) continue;
      final snippet = i < snippets.length
          ? _cleanText(snippets[i].group(1) ?? '')
          : '';
      results.add(WebSearchResult(title: title, url: url, snippet: snippet));
    }
    return results;
  }

  static String? _unwrapBingUrl(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri == null) return null;
    if (uri.host.endsWith('bing.com') && uri.path.startsWith('/ck/a')) {
      final encoded = uri.queryParameters['u'];
      if (encoded != null && encoded.startsWith('a1') && encoded.length > 2) {
        final payload = encoded.substring(2);
        final padded = payload.padRight((payload.length + 3) ~/ 4 * 4, '=');
        try {
          final decoded = utf8.decode(base64Url.decode(padded));
          final target = Uri.tryParse(decoded);
          if (target != null &&
              (target.scheme == 'https' || target.scheme == 'http')) {
            return target.toString();
          }
        } catch (_) {
          // 回退原始链接检查。
        }
      }
    }
    return (uri.scheme == 'https' || uri.scheme == 'http') ? raw : null;
  }

  static String? _unwrapDuckDuckGoUrl(String raw) {
    final normalized = raw.startsWith('//') ? 'https:$raw' : raw;
    final uri = Uri.tryParse(normalized);
    if (uri == null) return null;
    final uddg = uri.queryParameters['uddg'];
    if (uddg != null) {
      final target = Uri.tryParse(uddg);
      if (target != null &&
          (target.scheme == 'https' || target.scheme == 'http')) {
        return target.toString();
      }
    }
    return (uri.scheme == 'https' || uri.scheme == 'http')
        ? uri.toString()
        : null;
  }

  static String _cleanText(String html) =>
      _decodeHtml(html.replaceAll(RegExp(r'<[^>]+>', dotAll: true), ' '))
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

  static String _decodeHtml(String text) => text
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&#x27;', "'")
      .replaceAll('&apos;', "'")
      .replaceAllMapped(RegExp(r'&#(\d+);'), (match) {
        final code = int.tryParse(match.group(1) ?? '');
        return code != null ? String.fromCharCode(code) : match.group(0)!;
      })
      .replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (match) {
        final code = int.tryParse(match.group(1) ?? '', radix: 16);
        return code != null ? String.fromCharCode(code) : match.group(0)!;
      });
}
