import 'dart:isolate';

/// Runs heavy HTML/JSON parsing work off the main UI isolate when payloads are
/// large so 1,000–3,000+ chapter novels and big catalogs never trigger UI jank
/// or ANR dialogs on mobile devices.
///
/// Small payloads (< [isolateThresholdBytes]) execute synchronously to avoid
/// unnecessary isolate spawn overhead and keep unit tests snappy.
class IsolateParserRunner {
  IsolateParserRunner._();

  static const int isolateThresholdBytes = 24 * 1024; // 24 KB

  /// Parses [input] with top-level/static function [parser]. Uses `Isolate.run`
  /// when the payload exceeds [isolateThresholdBytes] (or when [forceIsolate] is true).
  static Future<R> parse<R>(
    String input,
    R Function(String raw) parser, {
    bool forceIsolate = false,
  }) async {
    if (!forceIsolate && input.length < isolateThresholdBytes) {
      return parser(input);
    }
    try {
      return await Isolate.run<R>(() => parser(input));
    } catch (_) {
      // Fallback cleanly if an isolate cannot be spawned or closure captures state.
      return parser(input);
    }
  }

  /// Parses a two-argument payload `(raw, context)` off the main UI thread.
  static Future<R> parseWithArg<A, R>(
    String input,
    A arg,
    R Function(String raw, A arg) parser, {
    bool forceIsolate = false,
  }) async {
    if (!forceIsolate && input.length < isolateThresholdBytes) {
      return parser(input, arg);
    }
    try {
      return await Isolate.run<R>(() => parser(input, arg));
    } catch (_) {
      return parser(input, arg);
    }
  }
}
