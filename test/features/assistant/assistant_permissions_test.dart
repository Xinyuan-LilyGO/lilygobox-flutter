import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/features/assistant/data/assistant_tools.dart';
import 'package:lilygobox/features/assistant/domain/permissions.dart';
import 'package:lilygobox/features/assistant/domain/web_failure.dart';

void main() {
  late Directory root;
  late Directory outside;
  late AssistantTools tools;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('lilygobox-permissions-');
    outside = await Directory.systemTemp.createTemp('lilygobox-outside-');
    tools = AssistantTools();
  });
  tearDown(() async {
    await root.delete(recursive: true);
    await outside.delete(recursive: true);
  });
  String path(String name) => '${root.path}${Platform.pathSeparator}$name';
  AiPermissions custom(AiFileAccess access) => AiPermissions(
    mode: AiApprovalMode.custom,
    files: access,
    folders: [root.path],
  );

  test(
    'default permits web and time but requests approval for files',
    () async {
      final file = await tools.prepare('read_file', {'path': path('a.txt')});
      expect(await tools.isAllowed(file, AiPermissions()), isFalse);
      final web = await tools.prepare('read_webpage', {
        'url': 'https://example.com',
      });
      expect(await tools.isAllowed(web, AiPermissions()), isTrue);
      expect(
        await tools.isAllowed(
          web,
          AiPermissions(mode: AiApprovalMode.custom, network: false),
        ),
        isFalse,
      );
      final time = await tools.prepare('get_current_time', {});
      expect(jsonDecode(await tools.execute(time))['local_time'], isNotEmpty);
    },
  );

  test('write path protection covers configured sensitive directories', () {
    expect(isProtectedAiWritePath('/work/.other-app/config'), isFalse);
    for (final name in ['.git', '.ssh']) {
      expect(isProtectedAiWritePath('/work/$name/config'), isTrue);
    }
  });

  test('command bypass resets when local commands are disabled', () {
    final enabled = AiPermissions(
      mode: AiApprovalMode.custom,
      execution: true,
      commandNoApproval: true,
    );
    expect(enabled.skipsCommandApproval, isTrue);
    final disabled = enabled.copyWith(execution: false);
    expect(disabled.commandNoApproval, isFalse);
    expect(disabled.copyWith(execution: true).skipsCommandApproval, isFalse);
    expect(
      enabled.copyWith(mode: AiApprovalMode.onRequest).skipsCommandApproval,
      isFalse,
    );
    expect(AiPermissions(commandNoApproval: true).commandNoApproval, isFalse);
  });

  test('the master switch round-trips and defaults off for older packages', () {
    final permissions = custom(AiFileAccess.none)
        .copyWith(allowAllPermissions: true, network: false);
    final json = permissions.toJson();
    final restored = AiPermissions.fromJson(json);
    expect(restored.toJson(), json);
    expect(restored.allowsAll, isTrue);
    expect(
      restored.copyWith(mode: AiApprovalMode.automatic).allowsAll,
      isFalse,
    );
    final legacy = AiPermissions.fromJson(json..remove('allowAllPermissions'));
    expect(legacy.allowAllPermissions, isFalse);
    expect(legacy.mode, AiApprovalMode.custom);
    expect(legacy.accessForFolder(root.path), AiFileAccess.none);
  });

  test(
    'read only grants reads in selected directory and rejects writes',
    () async {
      expect(
        await custom(AiFileAccess.readOnly)
            .allowsFile(path('a.txt'), write: false),
        isTrue,
      );
      expect(
        await custom(AiFileAccess.readOnly)
            .allowsFile(path('a.txt'), write: true),
        isFalse,
      );
      expect(
        await custom(AiFileAccess.readWrite)
            .allowsFile('${outside.path}/a.txt', write: true),
        isFalse,
      );
      expect(
        await custom(AiFileAccess.readWrite)
            .allowsFile('${root.path}/../outside.txt', write: true),
        isFalse,
      );
      expect(
        await custom(AiFileAccess.none).allowsFile(path('a.txt'), write: false),
        isFalse,
      );
    },
  );

  test('each folder keeps its permission when the default changes', () async {
    final initial = AiPermissions(
      mode: AiApprovalMode.custom,
      files: AiFileAccess.readOnly,
      folders: [root.path],
    );
    final changed = AiPermissions(
      mode: initial.mode,
      files: AiFileAccess.readWrite,
      folders: [root.path, outside.path],
      folderAccess: initial.folderAccess,
    );
    expect(changed.accessForFolder(root.path), AiFileAccess.readOnly);
    expect(changed.accessForFolder(outside.path), AiFileAccess.readWrite);
    expect(await changed.allowsFile(path('a.txt'), write: true), isFalse);
    expect(
      await changed.allowsFile('${outside.path}/a.txt', write: true),
      isTrue,
    );
    final removed = AiPermissions(
      files: changed.files,
      folders: [outside.path],
      folderAccess: changed.folderAccess,
    );
    expect(removed.folderAccess.containsKey(root.path), isFalse);
  });

  test('the most specific folder overrides parent permissions', () async {
    final child = await Directory(path('child')).create();
    for (final access in AiFileAccess.values) {
      for (final folders in [
        [root.path, child.path],
        [child.path, root.path],
      ]) {
        final permissions = AiPermissions(
          mode: AiApprovalMode.custom,
          files: AiFileAccess.readWrite,
          folders: folders,
          folderAccess: {child.path: access},
        );
        expect(
          await permissions.allowsFile(path('a.txt'), write: true),
          isTrue,
        );
        expect(
          await permissions.allowsFile('${child.path}/a.txt', write: false),
          access != AiFileAccess.none,
        );
        expect(
          await permissions.allowsFile('${child.path}/a.txt', write: true),
          access == AiFileAccess.readWrite,
        );
      }
    }
  });

  test('new file write and exact replacement preserve UTF-8 content', () async {
    var prepared = await tools.prepare('write_file', {
      'path': path('a.txt'),
      'content': '你好\n',
      'expected_content': null,
    });
    await tools.execute(prepared);
    prepared = await tools.prepare('write_file', {
      'path': path('a.txt'),
      'content': '更新\n',
      'expected_content': '你好\n',
    });
    await tools.execute(prepared);
    final read = await tools.prepare('read_file', {'path': path('a.txt')});
    expect(await tools.execute(read), '更新\n');
    expect(root.listSync().length, 1);
  });

  test(
    'stale or absent expected content cannot overwrite existing file',
    () async {
      await File(path('a.txt')).writeAsString('changed');
      for (final expected in [null, 'old']) {
        final tool = await tools.prepare('write_file', {
          'path': path('a.txt'),
          'content': 'replace',
          'expected_content': expected,
        });
        await expectLater(
          tools.execute(tool),
          throwsA(isA<FileSystemException>()),
        );
      }
      expect(await File(path('a.txt')).readAsString(), 'changed');
    },
  );

  test('cancelled writes have no side effects', () async {
    final tool = await tools.prepare('write_file', {
      'path': path('a.txt'),
      'content': 'new',
      'expected_content': null,
    });
    await expectLater(
      tools.execute(tool, isCancelled: () => true),
      throwsStateError,
    );
    expect(await File(path('a.txt')).exists(), isFalse);
  });

  test('repository metadata is protected even inside write scope', () async {
    await Directory(path('.git')).create();
    await expectLater(
      tools.prepare('write_file', {
        'path': path('.git/config'),
        'content': 'new',
        'expected_content': null,
      }),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('relative and unsupported tool requests are rejected', () async {
    await expectLater(
      tools.prepare('read_file', {'path': '../test.txt'}),
      throwsFormatException,
    );
    await expectLater(
      tools.prepare('run_command', {'command': 'anything'}),
      throwsFormatException,
    );
    await expectLater(
      tools.prepare('write_file', {'path': path('a.txt'), 'content': 'new'}),
      throwsFormatException,
    );
  });

  test('web tools reject insecure protocols and credentials', () async {
    for (final url in [
      'file:///etc/passwd',
      'http://example.com',
      'https://user:secret@example.com',
      'https://example.com:1234',
    ]) {
      await expectLater(
        tools.prepare('read_webpage', {'url': url}),
        throwsFormatException,
      );
    }
    final local = await tools.prepare('read_webpage', {
      'url': 'https://127.0.0.1',
    });
    await expectLater(
      tools.execute(local),
      throwsA(
        isA<AiWebFailure>().having(
          (error) => error.problem,
          'problem',
          AiWebProblem.blockedAddress,
        ),
      ),
    );
  });

  test('listing is bounded and returns direct entries', () async {
    await Directory(path('sub')).create();
    await File(path('a.txt')).writeAsString('data');
    final tool = await tools.prepare('list_directory', {'path': root.path});
    final result = jsonDecode(await tools.execute(tool));
    expect(result['entries'], hasLength(2));
  });

  test('directory and glob pages include all matching paths once', () async {
    for (final name in ['c.txt', 'a.txt', 'b.txt']) {
      await File(path(name)).writeAsString('test');
    }
    await Directory(path('build')).create();
    await File(path('build/ignored.txt')).writeAsString('test');
    Future<Map> page(String name, int offset) async => jsonDecode(
      await tools.execute(
        await tools.prepare(name, {
          'path': root.path,
          'limit': 2,
          'offset': offset,
          if (name == 'glob') 'pattern': '*.txt',
        }),
      ),
    ) as Map;
    final first = await page('list_directory', 0);
    final second = await page('list_directory', first['next_offset'] as int);
    expect(first['truncated'], isTrue);
    expect(second['truncated'], isFalse);
    expect(
      [...first['entries'], ...second['entries']].map((entry) => entry['path']),
      [path('a.txt'), path('b.txt'), path('build'), path('c.txt')],
    );
    final glob = await page('glob', 0);
    final tail = await page('glob', glob['next_offset'] as int);
    expect(
      [...glob['matches'], ...tail['matches']],
      [path('a.txt'), path('b.txt'), path('c.txt')],
    );
    expect(tail['truncated'], isFalse);
  });

  test('grep searches beyond 1 MiB and returns subsequent matches', () async {
    final file = File(path('big.txt'));
    await file.writeAsString(
      '${'padding line\n' * 100000}needle first\nneedle second\nneedle third\n',
    );
    Future<Map> page(int offset) async => jsonDecode(
      await tools.execute(
        await tools.prepare('grep', {
          'path': file.path,
          'pattern': 'needle',
          'limit': 2,
          'offset': offset,
          'max_line_chars': 400,
        }),
      ),
    ) as Map;
    final first = await page(0);
    expect(first['matches'], hasLength(2));
    expect(first['matches'][0], contains('100001:needle first'));
    expect(first['matches'][1], contains('100002:needle second'));
    final tail = await page(first['next_offset'] as int);
    expect(tail['matches'], hasLength(1));
    expect(tail['matches'][0], contains('100003:needle third'));
    expect(tail['truncated'], isFalse);
  });

  test('whole-file writes compare expected content above 1 MiB', () async {
    final file = File(path('large-write.txt'));
    final original = 'x' * (AssistantTools.maxFileBytes + 1);
    final updated = '${original}y';
    await file.writeAsString(original);
    final tool = await tools.prepare('write_file', {
      'path': file.path,
      'expected_content': original,
      'content': updated,
    });
    await tools.execute(tool);
    expect(await file.readAsString(), updated);
    await expectLater(tools.execute(tool), throwsA(isA<FileSystemException>()));
    expect(await file.readAsString(), updated);
  });

  test('large files support line slices and UTF-8 continuation', () async {
    final file = File(path('a.txt'));
    final prefix = 'a' * (AssistantTools.maxFileBytes - 1);
    await file.writeAsString('$prefix中文\r\nsecond\r\nthird');
    Future<String> read(Map<String, Object?> args) async => tools.execute(
      await tools.prepare('read_file', {'path': file.path, ...args}),
    );
    expect(await read({'start_line': 2, 'end_line': 2}), 'second');
    expect(await read({'start_line': 2}), 'second\nthird');
    final page = jsonDecode(await read({})) as Map;
    expect(page['content'], prefix);
    expect(page['truncated'], isTrue);
    expect(
      await read({'byte_offset': page['next_byte_offset']}),
      '中文\r\nsecond\r\nthird',
    );
  });

  test(
    'large file edits preserve exact text and reject ambiguous matches',
    () async {
      final file = File(path('a.txt'));
      final prefix = 'a' * (AssistantTools.maxFileBytes - 1);
      final original = '$prefix中文\r\nneedle\r\nneedle';
      await file.writeAsString(original);
      Future<String> edit(
        String old,
        String replacement, {
        bool all = false,
      }) async => tools.execute(
        await tools.prepare('edit_file', {
          'path': file.path,
          'old_string': old,
          'new_string': replacement,
          'replace_all': all,
        }),
      );
      await expectLater(edit('needle', 'new'), throwsFormatException);
      expect(await file.readAsString(), original);
      await edit('a中文', '界');
      await edit('needle', 'new', all: true);
      expect(
        await file.readAsString(),
        '${prefix.substring(1)}界\r\nnew\r\nnew',
      );
    },
  );

  test('Windows device paths and alternate streams are rejected', () async {
    if (!Platform.isWindows) return;
    for (final value in [
      r'\\server\share\file',
      path('NUL'),
      '${path('a.txt')}:stream',
      path('a.txt.'),
    ]) {
      await expectLater(
        tools.prepare('read_file', {'path': value}),
        throwsFormatException,
      );
    }
  });
  test('directory links cannot escape authorized roots and retargeting invalidates approval', () async {
    final link = Link(path('linked'));
    await link.create(outside.path);
    await File('${outside.path}/a.txt').writeAsString('outside');
    expect(
      await custom(AiFileAccess.readWrite)
          .allowsFile(path('linked/a.txt'), write: false),
      isFalse,
    );
    final prepared = await tools.prepare('read_file', {
      'path': path('linked/a.txt'),
    });
    await link.delete();
    await Directory(path('replacement')).create();
    await File(path('replacement/a.txt')).writeAsString('different');
    await link.create(path('replacement'));
    await expectLater(
      tools.execute(prepared),
      throwsA(isA<FileSystemException>()),
    );
    await link.delete();
  });
}
