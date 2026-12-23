/// No-op Linux stub library. YoMiTsu guards embedded WebView widgets behind
/// `Platform.isAndroid || Platform.isIOS || Platform.isMacOS || Platform.isWindows`
/// so Linux desktop builds remain lightweight without requiring WPE WebKit.
library;
