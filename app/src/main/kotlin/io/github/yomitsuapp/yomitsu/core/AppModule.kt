package io.github.yomitsuapp.yomitsu.core

import android.app.Application
import android.content.Context
import android.os.Build
import android.provider.SearchRecentSuggestions
import android.text.Html
import androidx.collection.arraySetOf
import androidx.core.content.ContextCompat
import androidx.room.InvalidationTracker
import androidx.work.WorkManager
import coil3.ImageLoader
import coil3.disk.DiskCache
import coil3.disk.directory
import coil3.gif.AnimatedImageDecoder
import coil3.gif.GifDecoder
import coil3.network.okhttp.OkHttpNetworkFetcherFactory
import coil3.request.allowRgb565
import coil3.svg.SvgDecoder
import coil3.util.DebugLogger
import dagger.Binds
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.android.qualifiers.ApplicationContext
import dagger.hilt.components.SingletonComponent
import dagger.multibindings.ElementsIntoSet
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.asSharedFlow
import okhttp3.OkHttpClient
import io.github.yomitsuapp.yomitsu.BuildConfig
import io.github.yomitsuapp.yomitsu.backups.domain.BackupObserver
import io.github.yomitsuapp.yomitsu.core.db.MangaDatabase
import io.github.yomitsuapp.yomitsu.core.exceptions.resolve.CaptchaAutoResolveCoordinator
import io.github.yomitsuapp.yomitsu.core.exceptions.resolve.CaptchaHandler
import io.github.yomitsuapp.yomitsu.core.image.AvifImageDecoder
import io.github.yomitsuapp.yomitsu.core.image.CbzFetcher
import io.github.yomitsuapp.yomitsu.core.image.PdfPageFetcher
import io.github.yomitsuapp.yomitsu.core.image.JxlImageDecoder
import io.github.yomitsuapp.yomitsu.core.image.MangaSourceHeaderInterceptor
import io.github.yomitsuapp.yomitsu.core.network.MangaHttpClient
import io.github.yomitsuapp.yomitsu.core.network.imageproxy.ImageProxyInterceptor
import io.github.yomitsuapp.yomitsu.core.os.AppShortcutManager
import io.github.yomitsuapp.yomitsu.core.os.NetworkState
import io.github.yomitsuapp.yomitsu.core.parser.MangaLoaderContextImpl
import io.github.yomitsuapp.yomitsu.core.parser.favicon.FaviconFetcher
import io.github.yomitsuapp.yomitsu.core.prefs.AppSettings
import io.github.yomitsuapp.yomitsu.core.ui.image.CoilImageGetter
import io.github.yomitsuapp.yomitsu.core.ui.util.ActivityRecreationHandle
import io.github.yomitsuapp.yomitsu.core.ui.util.ForegroundActivityHolder
import io.github.yomitsuapp.yomitsu.core.util.AcraScreenLogger
import io.github.yomitsuapp.yomitsu.core.util.FileSize
import io.github.yomitsuapp.yomitsu.core.util.ext.connectivityManager
import io.github.yomitsuapp.yomitsu.core.util.ext.isLowRamDevice
import io.github.yomitsuapp.yomitsu.details.ui.pager.pages.MangaPageFetcher
import io.github.yomitsuapp.yomitsu.details.ui.pager.pages.MangaPageKeyer
import io.github.yomitsuapp.yomitsu.local.data.CacheDir
import io.github.yomitsuapp.yomitsu.local.data.FaviconCache
import io.github.yomitsuapp.yomitsu.local.data.LocalStorageCache
import io.github.yomitsuapp.yomitsu.local.data.LocalStorageChanges
import io.github.yomitsuapp.yomitsu.local.data.PageCache
import io.github.yomitsuapp.yomitsu.local.domain.model.LocalManga
import io.github.yomitsuapp.yomitsu.main.domain.CoverRestoreInterceptor
import io.github.yomitsuapp.yomitsu.main.ui.protect.AppProtectHelper
import io.github.yomitsuapp.yomitsu.main.ui.protect.ScreenshotPolicyHelper
import io.github.yomitsuapp.parsers.MangaLoaderContext
import io.github.yomitsuapp.yomitsu.reader.text.RemoteChapterCache
import io.github.yomitsuapp.yomitsu.reader.text.RemoteText
import io.github.yomitsuapp.yomitsu.scrobbling.discord.ui.DiscordAppStatus
import io.github.yomitsuapp.yomitsu.search.ui.MangaSuggestionsProvider
import io.github.yomitsuapp.yomitsu.sync.domain.SyncController
import io.github.yomitsuapp.yomitsu.widget.WidgetUpdater
import javax.inject.Provider
import javax.inject.Singleton

@Module
@InstallIn(SingletonComponent::class)
interface AppModule {

	@Binds
	fun bindMangaLoaderContext(mangaLoaderContextImpl: MangaLoaderContextImpl): MangaLoaderContext

	@Binds
	fun bindImageGetter(coilImageGetter: CoilImageGetter): Html.ImageGetter

	companion object {

		@Provides
		@LocalizedAppContext
		fun provideLocalizedContext(
			@ApplicationContext context: Context,
		): Context = ContextCompat.getContextForLanguage(context)

		@Provides
		@Singleton
		fun provideNetworkState(
			@ApplicationContext context: Context,
			settings: AppSettings,
		) = NetworkState(context.connectivityManager, settings)

		@Provides
		@Singleton
		fun provideMangaDatabase(
			@ApplicationContext context: Context,
		): MangaDatabase = MangaDatabase(context)

		@Provides
		@Singleton
		fun provideCoil(
			@LocalizedAppContext context: Context,
			@MangaHttpClient okHttpClientProvider: Provider<OkHttpClient>,
			faviconFetcherFactory: FaviconFetcher.Factory,
			imageProxyInterceptor: ImageProxyInterceptor,
			pageFetcherFactory: MangaPageFetcher.Factory,
			pdfPageFetcherFactory: PdfPageFetcher.Factory,
			coverRestoreInterceptor: CoverRestoreInterceptor,
			networkStateProvider: Provider<NetworkState>,
			captchaHandler: CaptchaHandler,
		): ImageLoader {
			val diskCacheFactory = {
				val rootDir = context.externalCacheDir ?: context.cacheDir
				DiskCache.Builder()
					.directory(rootDir.resolve(CacheDir.THUMBS.dir))
					.build()
			}
			val okHttpClientLazy = lazy {
				okHttpClientProvider.get().newBuilder().cache(null).build()
			}
			return ImageLoader.Builder(context)
				.interceptorCoroutineContext(Dispatchers.Default)
				.diskCache(diskCacheFactory)
				.logger(if (BuildConfig.DEBUG) DebugLogger() else null)
				.allowRgb565(context.isLowRamDevice())
				.eventListener(captchaHandler)
				.components {
					add(
						OkHttpNetworkFetcherFactory(
							callFactory = okHttpClientLazy::value,
							connectivityChecker = { networkStateProvider.get() },
						),
					)
					if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
						add(AnimatedImageDecoder.Factory())
					} else {
						add(GifDecoder.Factory())
					}
					add(SvgDecoder.Factory())
					add(CbzFetcher.Factory())
					add(pdfPageFetcherFactory)
					add(AvifImageDecoder.Factory())
					add(JxlImageDecoder.Factory())
					add(faviconFetcherFactory)
					add(MangaPageKeyer())
					add(pageFetcherFactory)
					add(imageProxyInterceptor)
					add(coverRestoreInterceptor)
					add(MangaSourceHeaderInterceptor())
				}.build()
		}

		@Provides
		fun provideSearchSuggestions(
			@ApplicationContext context: Context,
		): SearchRecentSuggestions = MangaSuggestionsProvider.createSuggestions(context)

		@Provides
		@ElementsIntoSet
		fun provideDatabaseObservers(
			widgetUpdater: WidgetUpdater,
			appShortcutManager: AppShortcutManager,
			backupObserver: BackupObserver,
			syncController: SyncController,
		): Set<@JvmSuppressWildcards InvalidationTracker.Observer> = arraySetOf(
			widgetUpdater,
			appShortcutManager,
			backupObserver,
			syncController,
		)

		@Provides
		@ElementsIntoSet
		fun provideActivityLifecycleCallbacks(
			appProtectHelper: AppProtectHelper,
			activityRecreationHandle: ActivityRecreationHandle,
			acraScreenLogger: AcraScreenLogger,
			screenshotPolicyHelper: ScreenshotPolicyHelper,
			foregroundActivityHolder: ForegroundActivityHolder,
			captchaAutoResolveCoordinator: CaptchaAutoResolveCoordinator,
			discordAppStatus: DiscordAppStatus,
		): Set<@JvmSuppressWildcards Application.ActivityLifecycleCallbacks> = arraySetOf(
			appProtectHelper,
			activityRecreationHandle,
			acraScreenLogger,
			screenshotPolicyHelper,
			foregroundActivityHolder,
			captchaAutoResolveCoordinator,
			discordAppStatus,
		)

		@Provides
		@Singleton
		@LocalStorageChanges
		fun provideMutableLocalStorageChangesFlow(): MutableSharedFlow<LocalManga?> = MutableSharedFlow()

		@Provides
		@LocalStorageChanges
		fun provideLocalStorageChangesFlow(
			@LocalStorageChanges flow: MutableSharedFlow<LocalManga?>,
		): SharedFlow<LocalManga?> = flow.asSharedFlow()

		@Provides
		fun provideWorkManager(
			@ApplicationContext context: Context,
		): WorkManager = WorkManager.getInstance(context)

		@Provides
		@Singleton
		@PageCache
		fun providePageCache(
			@ApplicationContext context: Context,
		) = LocalStorageCache(
			context = context,
			dir = CacheDir.PAGES,
			defaultSize = FileSize.MEGABYTES.convert(200, FileSize.BYTES),
			minSize = FileSize.MEGABYTES.convert(20, FileSize.BYTES),
		)

		@Provides
		@Singleton
		@FaviconCache
		fun provideFaviconCache(
			@ApplicationContext context: Context,
		) = LocalStorageCache(
			context = context,
			dir = CacheDir.FAVICONS,
			defaultSize = FileSize.MEGABYTES.convert(8, FileSize.BYTES),
			minSize = FileSize.MEGABYTES.convert(2, FileSize.BYTES),
		)

		@Provides
		@Singleton
		fun provideRemoteChapterCache(
			@ApplicationContext context: Context,
			settings: AppSettings,
		): RemoteChapterCache {
			val dir = java.io.File(context.cacheDir, CacheDir.TEXT.dir)
			return RemoteChapterCache(dir) { currentBytes ->
				val probe = if (dir.exists()) dir else context.cacheDir
				RemoteText.storagePercentBudget(
					freeBytes = probe.usableSpace,
					currentCacheBytes = currentBytes,
					percent = settings.textCachePercent,
				)
			}
		}
	}
}
