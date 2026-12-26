    -optimizationpasses 8
-dontobfuscate
-assumenosideeffects class kotlin.jvm.internal.Intrinsics {
	public static void checkExpressionValueIsNotNull(...);
	public static void checkNotNullExpressionValue(...);
	public static void checkReturnedValueIsNotNull(...);
	public static void checkFieldIsNotNull(...);
	public static void checkParameterIsNotNull(...);
	public static void checkNotNullParameter(...);
}

-dontwarn okhttp3.internal.platform.**
-dontwarn org.conscrypt.**
-dontwarn org.bouncycastle.**
-dontwarn org.openjsse.**
-dontwarn com.google.j2objc.annotations.**
-dontwarn coil3.PlatformContext

-keep class io.github.yomitsuapp.yomitsu.settings.NotificationSettingsLegacyFragment
-keep class io.github.yomitsuapp.yomitsu.settings.about.changelog.ChangelogFragment { *; }
-keep class io.github.yomitsuapp.yomitsu.settings.appearance.AppIconPickerFragment { *; }
-keep class io.github.yomitsuapp.yomitsu.settings.appearance.StartupAnimationPickerFragment { *; }
-keep class io.github.yomitsuapp.yomitsu.main.ui.hub.YoMiTsuHubFragment { *; }
-keep class io.github.yomitsuapp.yomitsu.main.ui.portal.PortalSwitcherSheet { *; }
-keep class io.github.yomitsuapp.yomitsu.settings.panel.** { *; }
-keep class io.github.yomitsuapp.yomitsu.discussion.** { *; }
-keep class io.github.yomitsuapp.yomitsu.core.icons.** { *; }
-keep class io.github.yomitsuapp.yomitsu.core.startup.** { *; }

-keep class io.github.yomitsuapp.yomitsu.core.exceptions.* { *; }
-keep class io.github.yomitsuapp.yomitsu.core.prefs.ScreenshotsPolicy { *; }
-keep class io.github.yomitsuapp.yomitsu.backups.ui.periodical.PeriodicalBackupSettingsFragment { *; }
-keep class org.jsoup.parser.Tag
-keep class org.jsoup.internal.StringUtil

-keep class org.acra.security.NoKeyStoreFactory { *; }
-keep class org.acra.config.DefaultRetryPolicy { *; }
-keep class org.acra.attachment.DefaultAttachmentProvider { *; }
-keep class org.acra.sender.JobSenderService
# Loaded by ACRA through ServiceLoader (META-INF/services), so nothing references it directly.
-keep class io.github.yomitsuapp.yomitsu.core.util.SentryReportSenderFactory { *; }

# Native JNI bindings used by ONNX Runtime Android (Supertonic 3 offline neural TTS)
-keep class ai.onnxruntime.** { *; }
-dontwarn ai.onnxruntime.**
-dontwarn org.apache.commons.compress.**
