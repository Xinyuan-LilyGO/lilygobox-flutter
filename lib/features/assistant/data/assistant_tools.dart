/*
 * @Description: 校验并执行 AI 的时间、网页与本地文件工具。
 */

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../domain/command_policy.dart';
import '../domain/permissions.dart';
import 'command_policy_store.dart';
import 'local_process_runner.dart';
import 'web_search.dart';
import 'webpage_reader.dart';

/// 固化待批准参数，执行前再次校验实际路径，防止批准期间目标发生变化。
class AiPreparedTool {
  const AiPreparedTool(
    this.name,
    this.arguments, {
    this.target,
    this.commandAssessment,
  });
  final String name;
  final Map<String, Object?> arguments;
  final String? target;
  final AiCommandAssessment? commandAssessment;
  bool get writesFile => name == 'write_file' || name == 'edit_file';
}

class AssistantTools {
  AssistantTools({
    AiCommandPolicyStore? commandPolicy,
    WebpageReader? webpageReader,
  }) : _commandPolicy = commandPolicy ?? AiCommandPolicyStore(),
       _webpageReader = webpageReader ?? WebpageReader();

  final AiCommandPolicyStore _commandPolicy;
  final WebpageReader _webpageReader;
  // Bound model payloads independently of the size of an existing file.
  static const maxFileBytes = 1024 * 1024;
  static const maxWriteBytes = 8 * 1024 * 1024;
  static const _fileChunkBytes = 64 * 1024;
  final LocalProcessRunner _processes = LocalProcessRunner();
  int _generation = 0;
  bool _disposed = false;
  Future<void> _processCleanup = Future<void>.value();

  Map<String, Object?>? processSnapshot(String id, int cursor) =>
      _processes.processSnapshot(id, cursor);

  set onRunningProcessesChanged(void Function()? callback) {
    _processes.onRunningChanged = callback;
  }

  List<LocalRunningProcess> runningProcesses() => _processes.runningProcesses();

  String? processStoppedBy(String id) => _processes.processStoppedBy(id);

  Future<void> stopFlowProcess(String id, {String? stoppedBy}) async {
    await _processes.stop(id, stoppedBy: stoppedBy);
  }

  Future<void> waitForProcessExit(String id) =>
      _processes.waitForProcessExit(id);

  Future<void> cancelProcesses({bool forget = false}) {
    _generation++;
    return _processCleanup = _processes.cancelAll(forget: forget);
  }

  Future<void> dispose() {
    _disposed = true;
    return cancelProcesses(forget: true);
  }

  Future<List<AiPermissionCategory>> requiredApprovals(
    AiPreparedTool tool,
    AiPermissions permissions,
  ) async {
    if (tool.name == 'run_command') {
      // 命令统一检查执行权限；不按模型自报用途重复申请设备、安装等权限。
      final assessment = tool.commandAssessment!;
      _checkForbidden(assessment, allowAllPermissions: permissions.allowsAll);
      if (permissions.allowsAll) return const [];
      return [
        if (!permissions.allowsCategory(AiPermissionCategory.execution) ||
            (assessment.needsApproval && !permissions.skipsCommandApproval))
          AiPermissionCategory.execution,
      ];
    }
    if (await isAllowed(tool, permissions)) return const [];
    return [
      tool.name == 'read_webpage' || tool.name == 'web_search'
          ? AiPermissionCategory.network
          : AiPermissionCategory.fullFiles,
    ];
  }

  void _checkForbidden(
    AiCommandAssessment assessment, {
    bool allowAllPermissions = false,
  }) {
    final hardRisks = assessment.risks
        .where((risk) => risk != AiCommandRisk.opaqueScript)
        .toList();
    if (assessment.decision == AiCommandDecision.forbidden ||
        (allowAllPermissions && hardRisks.isNotEmpty)) {
      throw AiCommandPolicyFailure(
        AiCommandPolicyProblem.forbidden,
        rules: assessment.rules,
        risks: allowAllPermissions ? hardRisks : const [],
      );
    }
  }

  static int _integer(
    Map<String, Object?> args,
    String key,
    int fallback,
    int min,
    int max,
  ) {
    final value = args[key] ?? fallback;
    if (value is! int || value < min || value > max) {
      throw FormatException('Invalid $key');
    }
    return value;
  }

  Future<AiPreparedTool> prepare(
    String name,
    Map<String, Object?> arguments,
  ) async {
    final args = Map<String, Object?>.unmodifiable(arguments);
    if (name == 'run_command') {
      final executable = args['executable'];
      final inputArgs = args['arguments'];
      final directory = args['working_directory'];
      final reason = args['reason'];
      final waitForExit = args['wait_for_exit'];
      if (executable is! String ||
          executable.trim().isEmpty ||
          executable.contains('\u0000') ||
          executable.length > 32768 ||
          inputArgs is! List ||
          inputArgs.length > 1024 ||
          inputArgs.any(
            (item) =>
                item is! String ||
                item.contains('\u0000') ||
                item.length > 32768,
          ) ||
          directory is! String ||
          reason is! String ||
          reason.trim().isEmpty ||
          reason.length > 1000 ||
          (args.containsKey('wait_for_exit') && waitForExit is! bool)) {
        throw const FormatException('Invalid command arguments');
      }
      if (inputArgs.fold<int>(
            executable.length,
            (total, item) => total + (item as String).length,
          ) >
          65536) {
        throw const FormatException('Command arguments exceed the limit');
      }
      final target = await canonicalAiPath(directory);
      if (!await Directory(target).exists()) {
        throw const FileSystemException('Working directory does not exist');
      }
      final commandArgs = Map<String, Object?>.unmodifiable({
        'executable': executable,
        'arguments': List<String>.unmodifiable(inputArgs.cast<String>()),
        'working_directory': directory,
        'reason': reason,
        'timeout_seconds': _integer(args, 'timeout_seconds', 600, 1, 3600),
        'yield_ms': _integer(args, 'yield_ms', 1000, 0, 5000),
        'wait_for_exit': ?waitForExit,
      });
      final assessment = await _commandPolicy.assess(
        commandArgs,
        resolvedDirectory: target,
      );
      _checkForbidden(assessment);
      return AiPreparedTool(
        name,
        commandArgs,
        target: target,
        commandAssessment: assessment,
      );
    }
    if (const {
      'read_process',
      'write_process_input',
      'stop_process',
    }.contains(name)) {
      final id = args['process_id'];
      if (id is! String || id.isEmpty) {
        throw const FormatException('Missing process id');
      }
      if (name == 'read_process' &&
          args.containsKey('wait_for_exit') &&
          args['wait_for_exit'] is! bool) {
        throw const FormatException('Invalid wait_for_exit');
      }
      if (name == 'write_process_input' &&
          (args['input'] is! String ||
              (args['input'] as String).length > 65536)) {
        throw const FormatException('Invalid process input');
      }
      return AiPreparedTool(
        name,
        Map.unmodifiable({
          ...args,
          'cursor': _integer(args, 'cursor', 0, 0, 1 << 53),
          'wait_ms': _integer(args, 'wait_ms', 1000, 0, 5000),
        }),
      );
    }
    if (const {
      'read_file',
      'list_directory',
      'write_file',
      'edit_file',
      'glob',
      'grep',
    }.contains(name)) {
      final path = args['path'];
      if (path is! String) throw const FormatException('Missing path');
      final target = await canonicalAiPath(path);
      if (const {'list_directory', 'glob', 'grep'}.contains(name)) {
        _integer(args, 'offset', 0, 0, 1 << 53);
        _integer(args, 'limit', name == 'grep' ? 100 : 200, 1, 1000);
      }
      if (name == 'read_file') {
        _integer(args, 'byte_offset', 0, 0, 0x7fffffffffffffff);
        final start = args['start_line'];
        final end = args['end_line'];
        if (start != null && (start is! int || start < 1)) {
          throw const FormatException('Invalid start_line');
        }
        if (end != null &&
            (end is! int || end < 1 || (start is int && end < start))) {
          throw const FormatException('Invalid end_line');
        }
      }
      if (name == 'write_file' || name == 'edit_file') {
        final policyPath = await canonicalAiPath(_commandPolicy.file.path);
        bool samePath(String a, String b) =>
            Platform.isWindows ? a.toLowerCase() == b.toLowerCase() : a == b;
        if (isProtectedAiWritePath(path) ||
            isProtectedAiWritePath(target) ||
            samePath(target, policyPath)) {
          throw const FileSystemException(
            'Protected application or repository metadata',
          );
        }
      }
      if (name == 'write_file') {
        if (!args.containsKey('expected_content') ||
            args['content'] is! String ||
            utf8.encode(args['content'] as String).length > maxWriteBytes ||
            (args['expected_content'] != null &&
                (args['expected_content'] is! String ||
                    utf8.encode(args['expected_content'] as String).length >
                        maxWriteBytes))) {
          throw const FormatException('Invalid file content');
        }
      } else if (name == 'edit_file') {
        final oldStr = args['old_string'];
        final newStr = args['new_string'];
        final replaceAll = args['replace_all'];
        if (oldStr is! String ||
            oldStr.isEmpty ||
            newStr is! String ||
            utf8.encode(oldStr).length > maxFileBytes ||
            utf8.encode(newStr).length > maxFileBytes ||
            (args.containsKey('replace_all') && replaceAll is! bool)) {
          throw const FormatException('Invalid edit arguments');
        }
      } else if (name == 'glob' || name == 'grep') {
        final pattern = args['pattern'];
        if (pattern is! String || pattern.isEmpty || pattern.length > 4096) {
          throw const FormatException('Invalid pattern');
        }
        if (name == 'grep') {
          _integer(args, 'max_line_chars', 240, 1, 4096);
        }
        if (name == 'grep' &&
            args.containsKey('case_sensitive') &&
            args['case_sensitive'] is! bool) {
          throw const FormatException('Invalid case_sensitive');
        }
      }
      return AiPreparedTool(name, args, target: target);
    }
    if (name == 'read_webpage') {
      WebpageReader.validateUri(args['url']);
      _integer(args, 'offset', 0, 0, 1 << 53);
      _integer(
        args,
        'limit',
        WebpageReader.defaultPageCharacters,
        1,
        WebpageReader.maxPageCharacters,
      );
    }
    if (name == 'web_search') {
      WebSearchService.validateQuery(args['query']);
      WebSearchService.validateLimit(args['limit']);
    }
    if (!const {
      'read_webpage',
      'web_search',
      'get_current_time',
      'get_execution_environment',
    }.contains(name)) {
      throw const FormatException('Unsupported tool');
    }
    return AiPreparedTool(name, args);
  }

  Future<bool> isAllowed(AiPreparedTool tool, AiPermissions permissions) async {
    if (tool.name == 'run_command') {
      return (await requiredApprovals(tool, permissions)).isEmpty;
    }
    if (tool.target != null) {
      return permissions.allowsFile(
        tool.arguments['path'] as String,
        write: tool.writesFile,
      );
    }
    return (tool.name != 'read_webpage' && tool.name != 'web_search') ||
        permissions.allowsNetwork();
  }

  Future<String> execute(
    AiPreparedTool tool, {
    Future<void>? abort,
    bool Function()? isCancelled,
    bool commandSafetyApproved = false,
    bool allowAllPermissions = false,
  }) async {
    final generation = _generation;
    void checkCancelled() {
      if (_disposed ||
          generation != _generation ||
          isCancelled?.call() == true) {
        throw StateError('Cancelled before execution');
      }
    }

    checkCancelled();
    if (tool.target != null &&
        await canonicalAiPath(
              (tool.arguments['path'] ?? tool.arguments['working_directory'])
                  as String,
            ) !=
            tool.target) {
      throw const FileSystemException('Target changed after approval');
    }
    switch (tool.name) {
      case 'get_execution_environment':
        return jsonEncode({
          'operating_system': Platform.operatingSystem,
          'working_directory': Directory.current.path,
          'shell': Platform.isWindows ? 'powershell.exe' : '/bin/sh',
          'command_execution':
              'unsandboxed; all capability categories require authorization',
        });
      case 'run_command':
        _checkForbidden(
          tool.commandAssessment!,
          allowAllPermissions: allowAllPermissions,
        );
        await _processCleanup;
        checkCancelled();
        return jsonEncode(
          await _processes.start(
            {...tool.arguments, 'working_directory': tool.target!},
            isCancelled: isCancelled,
            abort: abort,
            beforeStart: () async {
              checkCancelled();
              if (await canonicalAiPath(
                    tool.arguments['working_directory'] as String,
                  ) !=
                  tool.target) {
                throw const FileSystemException(
                  'Target changed while waiting to launch',
                );
              }
              final assessment = await _commandPolicy.assess(
                tool.arguments,
                resolvedDirectory: tool.target!,
              );
              _checkForbidden(
                assessment,
                allowAllPermissions: allowAllPermissions,
              );
              if (assessment.revision != tool.commandAssessment?.revision) {
                throw const AiCommandPolicyFailure(
                  AiCommandPolicyProblem.changed,
                );
              }
              if (assessment.needsApproval &&
                  !commandSafetyApproved &&
                  !allowAllPermissions) {
                throw const AiCommandPolicyFailure(
                  AiCommandPolicyProblem.approvalRequired,
                );
              }
              checkCancelled();
            },
          ),
        );
      case 'read_process':
        return jsonEncode(await _processes.read(tool.arguments));
      case 'write_process_input':
        return jsonEncode(await _processes.input(tool.arguments));
      case 'stop_process':
        return jsonEncode(
          await _processes.stop(tool.arguments['process_id'] as String),
        );
      case 'get_current_time':
        final now = DateTime.now();
        return jsonEncode({
          'local_time': now.toIso8601String(),
          'timezone': now.timeZoneName,
          'utc_offset_minutes': now.timeZoneOffset.inMinutes,
        });
      case 'list_directory':
        return _pageResults(
          _directoryEntries(Directory(tool.target!), checkCancelled),
          tool.arguments,
          'entries',
          200,
          checkCancelled,
        );
      case 'read_file':
        return _readFile(tool, checkCancelled);
      case 'edit_file':
        final file = File(tool.target!);
        final snapshot = await file.stat();
        if (snapshot.type != FileSystemEntityType.file) {
          throw const FileSystemException('File does not exist');
        }
        var matches = 0;
        await _atomicWriteFile(
          file,
          tool.arguments,
          tool.target!,
          snapshot,
          checkCancelled,
          (temporary) async {
            matches = await _editToTemporary(
              file,
              temporary,
              tool.arguments,
              checkCancelled,
            );
          },
        );
        return jsonEncode({'edited': tool.target, 'replacements': matches});
      case 'glob':
        return _runGlob(
          tool.target!,
          tool.arguments['pattern'] as String,
          tool.arguments,
          checkCancelled,
        );
      case 'grep':
        return _runGrep(
          tool.target!,
          tool.arguments['pattern'] as String,
          arguments: tool.arguments,
          caseSensitive: tool.arguments['case_sensitive'] == true,
          checkCancelled: checkCancelled,
        );
      case 'write_file':
        final file = File(tool.target!);
        final expected = tool.arguments['expected_content'];
        final snapshot = await file.stat();
        if (snapshot.type != FileSystemEntityType.notFound) {
          if (snapshot.size > maxWriteBytes ||
              expected == null ||
              await file.readAsString() != expected) {
            throw const FileSystemException(
              'File changed; read it again before writing',
            );
          }
        } else if (expected != null) {
          throw const FileSystemException('File no longer exists');
        }
        checkCancelled();
        await _atomicWriteFile(
          file,
          tool.arguments,
          tool.target!,
          snapshot,
          checkCancelled,
          (temporary) => temporary.writeAsString(
            tool.arguments['content'] as String,
            flush: true,
          ),
        );
        return jsonEncode({'written': tool.target});
      case 'read_webpage':
        return _webpageReader.read(
          tool.arguments['url'],
          abort: abort,
          offset: tool.arguments['offset'] as int? ?? 0,
          limit:
              tool.arguments['limit'] as int? ??
              WebpageReader.defaultPageCharacters,
        );
      case 'web_search':
        return WebSearchService().search(
          tool.arguments['query'],
          rawLimit: tool.arguments['limit'],
          abort: abort,
        );
      default:
        throw const FormatException('Unsupported tool');
    }
  }

  static const _ignoredSearchDirs = {
    '.git',
    'build',
    '.dart_tool',
    'node_modules',
    '.venv',
    '__pycache__',
  };

  Future<String> _readFile(
    AiPreparedTool tool,
    void Function() checkCancelled,
  ) async {
    final file = File(tool.target!);
    final args = tool.arguments;
    final startLine = args['start_line'] as int?;
    final endLine = args['end_line'] as int?;
    final offset = args['byte_offset'] as int? ?? 0;
    final handle = await file.open();
    try {
      final length = await handle.length();
      var start = 0;
      var end = length;
      if (startLine != null || endLine != null) {
        final first = startLine ?? 1;
        if (first > 1) start = length;
        var line = 1;
        var previousCr = false;
        var position = 0;
        // Find byte boundaries without loading a potentially enormous line.
        scan:
        while (position < length && (first > 1 || endLine != null)) {
          checkCancelled();
          final bytes = await handle.read(_fileChunkBytes);
          if (bytes.isEmpty) break;
          for (final byte in bytes) {
            if (previousCr && byte == 10) {
              if (line == first) start = position + 1;
              if (endLine != null && line == endLine + 1) {
                end = position + 1;
                break scan;
              }
              previousCr = false;
              if (endLine == null && line == first) break scan;
              position++;
              continue;
            }
            if (endLine == null && line == first) break scan;
            if (endLine != null && line > endLine) {
              end = position;
              break scan;
            }
            previousCr = byte == 13;
            if (previousCr || byte == 10) {
              line++;
              if (line == first) start = position + 1;
            }
            position++;
          }
          if (endLine != null && line > endLine && !previousCr) {
            end = position;
            break;
          }
        }
      }
      start = offset > start ? offset : start;
      if (start >= end) return '';
      await handle.setPosition(start);
      final remaining = end - start;
      final bytes = await handle.read(
        remaining > maxFileBytes ? maxFileBytes + 1 : remaining,
      );
      checkCancelled();
      var count = bytes.length;
      if (count > maxFileBytes) {
        count = maxFileBytes;
        // Keep UTF-8 code points intact across pages.
        while (count > 0 && (bytes[count] & 0xc0) == 0x80) {
          count--;
        }
      }
      final text = utf8.decode(bytes.sublist(0, count));
      if (start + count < end) {
        if (count == 0) {
          throw const FormatException('Invalid UTF-8 page boundary');
        }
        return jsonEncode({
          'content': text,
          'truncated': true,
          'next_byte_offset': start + count,
          'file_size': length,
        });
      }
      // Preserve the original return format for complete reads and line slices.
      if (offset == 0 && (startLine != null || endLine != null)) {
        return const LineSplitter().convert(text).join('\n');
      }
      return text;
    } finally {
      await handle.close();
    }
  }

  Future<int> _editToTemporary(
    File file,
    File temporary,
    Map<String, Object?> arguments,
    void Function() checkCancelled,
  ) async {
    final old = arguments['old_string'] as String;
    final replacement = arguments['new_string'] as String;
    final replaceAll = arguments['replace_all'] == true;
    final output = await temporary.open(mode: FileMode.write);
    var pending = '';
    var matches = 0;
    Future<void> consume(String chunk, {bool last = false}) async {
      checkCancelled();
      final text = pending + chunk;
      var from = 0;
      final written = StringBuffer();
      while (true) {
        final index = text.indexOf(old, from);
        if (index < 0) break;
        matches++;
        if (matches > 1 && !replaceAll) {
          throw const FormatException(
            'old_string matched multiple locations; provide more context or set replace_all: true',
          );
        }
        written.write(text.substring(from, index));
        written.write(replacement);
        from = index + old.length;
        // Flush incrementally when a replacement is much larger than the source.
        if (written.length >= _fileChunkBytes) {
          await output.writeString(written.toString());
          written.clear();
          checkCancelled();
        }
      }
      var boundary = last ? text.length : text.length - old.length + 1;
      if (boundary < from) boundary = from;
      if (boundary > from &&
          boundary < text.length &&
          (text.codeUnitAt(boundary) & 0xfc00) == 0xdc00) {
        boundary--;
      }
      written.write(text.substring(from, boundary));
      await output.writeString(written.toString());
      pending = text.substring(boundary);
    }

    try {
      await for (final chunk in file.openRead().transform(utf8.decoder)) {
        await consume(chunk);
      }
      await consume('', last: true);
      if (matches == 0) {
        throw const FormatException('old_string not found in file');
      }
      await output.flush();
      return matches;
    } finally {
      await output.close();
    }
  }

  Future<void> _atomicWriteFile(
    File file,
    Map<String, Object?> arguments,
    String expectedTarget,
    FileStat snapshot,
    void Function() checkCancelled,
    Future<void> Function(File) write,
  ) async {
    // 使用同目录临时文件替换，避免原地写入通过硬链接修改其他目录中的文件。
    final staging = await file.parent.createTemp('.lilygobox-write-');
    try {
      final temporary = File('${staging.path}${Platform.pathSeparator}content');
      await write(temporary);
      checkCancelled();
      if (await canonicalAiPath(
            (arguments['path'] ?? arguments['working_directory']) as String,
          ) !=
          expectedTarget) {
        throw const FileSystemException('Target changed before writing');
      }
      checkCancelled();
      final current = file.statSync();
      if (current.type != snapshot.type ||
          current.size != snapshot.size ||
          current.modified != snapshot.modified ||
          current.changed != snapshot.changed) {
        throw const FileSystemException(
          'File changed; read it again before writing',
        );
      }
      checkCancelled();
      // No asynchronous gap between the final comparison and replacement.
      temporary.renameSync(file.path);
    } finally {
      await staging.delete(recursive: true);
    }
  }

  static RegExp _globToRegExp(String pattern) {
    final normalized = pattern
        .replaceAll('\\', '/')
        .replaceFirst(RegExp(r'^(?:\./|/)+'), '');
    final buf = StringBuffer();
    for (var i = 0; i < normalized.length; i++) {
      final c = normalized[i];
      if (c == '*') {
        if (i + 1 < normalized.length && normalized[i + 1] == '*') {
          buf.write('.*');
          i++;
          if (i + 1 < normalized.length && normalized[i + 1] == '/') i++;
        } else {
          buf.write('[^/]*');
        }
      } else if (c == '?') {
        buf.write('[^/]');
      } else {
        buf.write(RegExp.escape(c));
      }
    }
    final expr = normalized.contains('/') ? '(?:^|/)$buf\$' : '(?:^|/)$buf\$';
    return RegExp(expr, caseSensitive: !Platform.isWindows);
  }

  // Stable ordering makes offset-based continuation repeatable while the
  // directory contents remain unchanged. Only the current directory is sorted.
  Future<List<FileSystemEntity>> _sortedEntries(Directory directory) async {
    final entries = await directory.list(followLinks: false).toList();
    entries.sort((a, b) => a.path.compareTo(b.path));
    return entries;
  }

  Stream<Map<String, String>> _directoryEntries(
    Directory directory,
    void Function() checkCancelled,
  ) async* {
    for (final entry in await _sortedEntries(directory)) {
      checkCancelled();
      yield {
        'path': entry.path,
        'type': entry is Directory
            ? 'directory'
            : entry is Link
            ? 'link'
            : 'file',
      };
    }
  }

  Stream<File> _searchFiles(
    Directory directory,
    void Function() checkCancelled,
  ) async* {
    for (final entry in await _sortedEntries(directory)) {
      checkCancelled();
      final name = entry.path.replaceAll('\\', '/').split('/').last;
      if (_ignoredSearchDirs.contains(name)) continue;
      if (entry is File) {
        yield entry;
      } else if (entry is Directory) {
        yield* _searchFiles(entry, checkCancelled);
      }
    }
  }

  Future<String> _pageResults<T>(
    Stream<T> results,
    Map<String, Object?> arguments,
    String key,
    int defaultLimit,
    void Function() checkCancelled,
  ) async {
    final offset = arguments['offset'] as int? ?? 0;
    final limit = arguments['limit'] as int? ?? defaultLimit;
    final page = <T>[];
    var skipped = 0;
    var truncated = false;
    var bytes = 0;
    await for (final result in results) {
      checkCancelled();
      if (skipped < offset) {
        skipped++;
        continue;
      }
      final size = utf8.encode(jsonEncode(result)).length + 1;
      if (page.length >= limit ||
          (page.isNotEmpty && bytes + size > maxFileBytes)) {
        truncated = true;
        break;
      }
      page.add(result);
      bytes += size;
    }
    return jsonEncode({
      key: page,
      'count': page.length,
      'limit': limit,
      'truncated': truncated,
      if (truncated) 'next_offset': offset + page.length,
    });
  }

  Future<String> _runGlob(
    String rootPath,
    String pattern,
    Map<String, Object?> arguments,
    void Function() checkCancelled,
  ) async {
    final root = Directory(rootPath);
    if (!await root.exists()) {
      throw const FileSystemException('Directory does not exist');
    }
    final matcher = _globToRegExp(pattern);
    final matches = _searchFiles(root, checkCancelled)
        .where((file) {
          final rel = file.path
              .substring(rootPath.length)
              .replaceAll('\\', '/')
              .replaceFirst(RegExp(r'^/+'), '');
          return matcher.hasMatch(rel);
        })
        .map((file) => file.path);
    return _pageResults(matches, arguments, 'matches', 200, checkCancelled);
  }

  Future<String> _runGrep(
    String targetPath,
    String pattern, {
    required Map<String, Object?> arguments,
    required bool caseSensitive,
    required void Function() checkCancelled,
  }) async {
    final maxLineChars = arguments['max_line_chars'] as int? ?? 240;
    try {
      return await _pageResults(
        _grepWithRg(
          targetPath,
          pattern,
          caseSensitive,
          maxLineChars,
          checkCancelled,
        ),
        arguments,
        'matches',
        100,
        checkCancelled,
      );
    } on ProcessException {
      checkCancelled();
      // The portable implementation also handles missing rg and unsupported regexes.
    }
    late final RegExp regex;
    try {
      regex = RegExp(pattern, caseSensitive: caseSensitive);
    } on FormatException {
      regex = RegExp(RegExp.escape(pattern), caseSensitive: caseSensitive);
    }
    final file = File(targetPath);
    final Stream<File> files;
    if (await file.exists()) {
      files = Stream.value(file);
    } else {
      final directory = Directory(targetPath);
      if (!await directory.exists()) {
        throw const FileSystemException('Path does not exist');
      }
      files = _searchFiles(directory, checkCancelled);
    }
    Stream<String> matches() async* {
      await for (final file in files) {
        checkCancelled();
        try {
          // Reject binary files before yielding any matches, using bounded chunks.
          var binary = false;
          await for (final chunk in file.openRead()) {
            checkCancelled();
            if (chunk.contains(0)) {
              binary = true;
              break;
            }
          }
          if (binary) continue;
          var number = 0;
          await for (final line
              in file
                  .openRead()
                  .transform(const Utf8Decoder(allowMalformed: true))
                  .transform(const LineSplitter())) {
            checkCancelled();
            number++;
            final match = regex.firstMatch(line);
            if (match != null) {
              final start = match.start > maxLineChars ? match.start : 0;
              final end = (start + maxLineChars).clamp(start, line.length);
              final text =
                  '${start > 0 ? '…' : ''}${line.substring(start, end)}${end < line.length ? '…' : ''}';
              yield '${file.path}:$number:$text';
            }
          }
        } on FileSystemException {
          // A file may become inaccessible during a directory search.
          checkCancelled();
        }
      }
    }

    return _pageResults(matches(), arguments, 'matches', 100, checkCancelled);
  }

  Stream<String> _grepWithRg(
    String targetPath,
    String pattern,
    bool caseSensitive,
    int maxLineChars,
    void Function() checkCancelled,
  ) async* {
    final args = <String>[
      '--line-number',
      '--with-filename',
      '--no-heading',
      '--color=never',
      '--sort',
      'path',
      '--max-columns=$maxLineChars',
      '--max-columns-preview',
      if (!caseSensitive) '-i',
      for (final dir in _ignoredSearchDirs) ...['--glob', '!$dir/**'],
      '--',
      pattern,
      targetPath,
    ];
    final process = await Process.start('rg', args);
    final stderr = process.stderr.drain<void>();
    // Cancellation must also interrupt searches which have yet to emit a match.
    final timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      try {
        checkCancelled();
      } on StateError {
        process.kill();
      }
    });
    try {
      await for (final line
          in process.stdout
              .transform(const Utf8Decoder(allowMalformed: true))
              .transform(const LineSplitter())) {
        checkCancelled();
        if (line.isNotEmpty) yield line;
      }
      final code = await process.exitCode;
      checkCancelled();
      if (code != 0 && code != 1) {
        throw ProcessException('rg', args, 'Search failed', code);
      }
    } finally {
      timer.cancel();
      process.kill();
      await process.exitCode;
      await stderr;
    }
  }
}
