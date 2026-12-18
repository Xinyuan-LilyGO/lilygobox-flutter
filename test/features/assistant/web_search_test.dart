import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/features/assistant/data/assistant_tools.dart';
import 'package:lilygobox/features/assistant/data/web_search.dart';
import 'package:lilygobox/features/assistant/domain/permissions.dart';
import 'package:lilygobox/features/assistant/domain/web_failure.dart';

void main() {
  test('WebSearchService validates query and limit', () {
    expect(WebSearchService.validateQuery('  esp32 p4  '), 'esp32 p4');
    expect(() => WebSearchService.validateQuery('   '), throwsFormatException);
    expect(() => WebSearchService.validateQuery(123), throwsFormatException);
    expect(WebSearchService.validateLimit(null), 5);
    expect(WebSearchService.validateLimit(8), 8);
    expect(() => WebSearchService.validateLimit(0), throwsFormatException);
    expect(WebSearchService.validateLimit(30), 30);
    expect(() => WebSearchService.validateLimit(31), throwsFormatException);
  });

  test('WebSearchService parses Bing HTML and unwraps ck/a links', () async {
    final encoded = base64Url
        .encode(utf8.encode('https://docs.espressif.com/esp32p4'))
        .replaceAll('=', '');
    final service = WebSearchService(
      fetchHtml: (uri, {abort}) async {
        expect(uri.host, 'cn.bing.com');
        return '''
        <ol id="b_results">
          <li class="b_algo">
            <h2><a href="https://cn.bing.com/ck/a?!&&u=a1$encoded&ntb=1">ESP32-P4 &amp; Docs</a></h2>
            <div class="b_caption"><p>Official <strong>ESP32-P4</strong> documentation.</p></div>
          </li>
        </ol>
        ''';
      },
    );

    final decoded =
        jsonDecode(await service.search('esp32p4', rawLimit: 3))
            as Map<String, dynamic>;
    expect(decoded['engine'], 'bing');
    expect(decoded['query'], 'esp32p4');
    final results = decoded['results'] as List;
    expect(results, hasLength(1));
    expect(results.first, {
      'title': 'ESP32-P4 & Docs',
      'url': 'https://docs.espressif.com/esp32p4',
      'snippet': 'Official ESP32-P4 documentation.',
    });
  });

  test('WebSearchService falls back to DuckDuckGo when Bing fails', () async {
    final service = WebSearchService(
      fetchHtml: (uri, {abort}) async {
        if (uri.host == 'cn.bing.com') {
          throw const AiWebFailure(AiWebProblem.connection);
        }
        expect(uri.host, 'html.duckduckgo.com');
        return '''
        <div class="result">
          <a class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fflutter.dev%2Fdocs">Flutter Docs</a>
          <a class="result__snippet">Build apps for any screen.</a>
        </div>
        ''';
      },
    );

    final decoded =
        jsonDecode(await service.search('flutter docs')) as Map<String, dynamic>;
    expect(decoded['engine'], 'duckduckgo');
    final results = decoded['results'] as List;
    expect(results, hasLength(1));
    expect(results.first, {
      'title': 'Flutter Docs',
      'url': 'https://flutter.dev/docs',
      'snippet': 'Build apps for any screen.',
    });
  });

  test('AssistantTools prepares web_search and requires network permission', () async {
    final tools = AssistantTools();
    final prepared = await tools.prepare('web_search', {
      'query': 'lilygobox',
      'limit': 3,
    });
    expect(prepared.name, 'web_search');
    expect(
      await tools.requiredApprovals(
        prepared,
        AiPermissions(mode: AiApprovalMode.custom, network: false),
      ),
      [AiPermissionCategory.network],
    );
    expect(
      await tools.requiredApprovals(
        prepared,
        AiPermissions(mode: AiApprovalMode.custom, network: true),
      ),
      isEmpty,
    );
  });
}
