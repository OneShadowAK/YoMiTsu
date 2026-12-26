package io.github.yomitsuapp.yomitsu.scrobbling

import android.content.Context
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.android.qualifiers.ApplicationContext
import dagger.hilt.components.SingletonComponent
import dagger.multibindings.ElementsIntoSet
import okhttp3.CookieJar
import okhttp3.OkHttpClient
import io.github.yomitsuapp.yomitsu.BuildConfig
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.core.db.MangaDatabase
import io.github.yomitsuapp.yomitsu.core.network.BaseHttpClient
import io.github.yomitsuapp.yomitsu.core.network.CurlLoggingInterceptor
import io.github.yomitsuapp.yomitsu.core.prefs.AppSettings
import io.github.yomitsuapp.yomitsu.scrobbling.anilist.data.AniListAuthenticator
import io.github.yomitsuapp.yomitsu.scrobbling.anilist.data.AniListInterceptor
import io.github.yomitsuapp.yomitsu.scrobbling.anilist.domain.AniListScrobbler
import io.github.yomitsuapp.yomitsu.scrobbling.comick.data.ComickAuthenticator
import io.github.yomitsuapp.yomitsu.scrobbling.comick.data.ComickInterceptor
import io.github.yomitsuapp.yomitsu.scrobbling.comick.domain.ComickScrobbler
import io.github.yomitsuapp.yomitsu.scrobbling.common.data.ScrobblerStorage
import io.github.yomitsuapp.yomitsu.scrobbling.common.domain.Scrobbler
import io.github.yomitsuapp.yomitsu.scrobbling.common.domain.model.ScrobblerService
import io.github.yomitsuapp.yomitsu.scrobbling.common.domain.model.ScrobblerType
import io.github.yomitsuapp.yomitsu.scrobbling.hardcover.data.HardcoverAuthenticator
import io.github.yomitsuapp.yomitsu.scrobbling.hardcover.data.HardcoverInterceptor
import io.github.yomitsuapp.yomitsu.scrobbling.hardcover.domain.HardcoverScrobbler
import io.github.yomitsuapp.yomitsu.scrobbling.kitsu.data.KitsuAuthenticator
import io.github.yomitsuapp.yomitsu.scrobbling.kitsu.data.KitsuInterceptor
import io.github.yomitsuapp.yomitsu.scrobbling.kitsu.data.KitsuRepository
import io.github.yomitsuapp.yomitsu.scrobbling.kitsu.domain.KitsuScrobbler
import io.github.yomitsuapp.yomitsu.scrobbling.mal.data.MALAuthenticator
import io.github.yomitsuapp.yomitsu.scrobbling.mal.data.MALInterceptor
import io.github.yomitsuapp.yomitsu.scrobbling.mal.domain.MALScrobbler
import io.github.yomitsuapp.yomitsu.scrobbling.mangabaka.data.MangaBakaAuthenticator
import io.github.yomitsuapp.yomitsu.scrobbling.mangabaka.data.MangaBakaInterceptor
import io.github.yomitsuapp.yomitsu.scrobbling.mangabaka.domain.MangaBakaScrobbler
import io.github.yomitsuapp.yomitsu.scrobbling.mock.domain.MockScrobbler
import io.github.yomitsuapp.yomitsu.scrobbling.shikimori.data.ShikimoriAuthenticator
import io.github.yomitsuapp.yomitsu.scrobbling.shikimori.data.ShikimoriInterceptor
import io.github.yomitsuapp.yomitsu.scrobbling.shikimori.domain.ShikimoriScrobbler
import javax.inject.Singleton

@Module
@InstallIn(SingletonComponent::class)
object ScrobblingModule {

	@Provides
	@Singleton
	@ScrobblerType(ScrobblerService.SHIKIMORI)
	fun provideShikimoriHttpClient(
		@BaseHttpClient baseHttpClient: OkHttpClient,
		authenticator: ShikimoriAuthenticator,
		@ScrobblerType(ScrobblerService.SHIKIMORI) storage: ScrobblerStorage,
	): OkHttpClient = baseHttpClient.newBuilder().apply {
		authenticator(authenticator)
		addInterceptor(ShikimoriInterceptor(storage))
	}.build()

	@Provides
	@Singleton
	@ScrobblerType(ScrobblerService.MAL)
	fun provideMALHttpClient(
		@ApplicationContext context: Context,
		@BaseHttpClient baseHttpClient: OkHttpClient,
		authenticator: MALAuthenticator,
		@ScrobblerType(ScrobblerService.MAL) storage: ScrobblerStorage,
	): OkHttpClient = baseHttpClient.newBuilder().apply {
		authenticator(authenticator)
		addInterceptor(MALInterceptor(storage, context.getString(R.string.mal_clientId)))
	}.build()

	@Provides
	@Singleton
	@ScrobblerType(ScrobblerService.ANILIST)
	fun provideAniListHttpClient(
		@BaseHttpClient baseHttpClient: OkHttpClient,
		authenticator: AniListAuthenticator,
		@ScrobblerType(ScrobblerService.ANILIST) storage: ScrobblerStorage,
	): OkHttpClient = baseHttpClient.newBuilder().apply {
		authenticator(authenticator)
		addInterceptor(AniListInterceptor(storage))
	}.build()

	@Provides
	@Singleton
	fun provideKitsuRepository(
		@ApplicationContext context: Context,
		@ScrobblerType(ScrobblerService.KITSU) storage: ScrobblerStorage,
		database: MangaDatabase,
		authenticator: KitsuAuthenticator,
		settings: AppSettings,
	): KitsuRepository {
		val okHttp = OkHttpClient.Builder().apply {
			authenticator(authenticator)
			addInterceptor(KitsuInterceptor(storage))
			if (BuildConfig.DEBUG) {
				addInterceptor(CurlLoggingInterceptor())
			}
		}.build()
		return KitsuRepository(context, okHttp, storage, database, settings)
	}

	@Provides
	@Singleton
	@ScrobblerType(ScrobblerService.ANILIST)
	fun provideAniListStorage(
		@ApplicationContext context: Context,
	): ScrobblerStorage = ScrobblerStorage(context, ScrobblerService.ANILIST)

	@Provides
	@Singleton
	@ScrobblerType(ScrobblerService.SHIKIMORI)
	fun provideShikimoriStorage(
		@ApplicationContext context: Context,
	): ScrobblerStorage = ScrobblerStorage(context, ScrobblerService.SHIKIMORI)

	@Provides
	@Singleton
	@ScrobblerType(ScrobblerService.MAL)
	fun provideMALStorage(
		@ApplicationContext context: Context,
	): ScrobblerStorage = ScrobblerStorage(context, ScrobblerService.MAL)

	@Provides
	@Singleton
	@ScrobblerType(ScrobblerService.KITSU)
	fun provideKitsuStorage(
		@ApplicationContext context: Context,
	): ScrobblerStorage = ScrobblerStorage(context, ScrobblerService.KITSU)

	@Provides
	@Singleton
	@ScrobblerType(ScrobblerService.COMICK)
	fun provideComickHttpClient(
		@BaseHttpClient baseHttpClient: OkHttpClient,
		authenticator: ComickAuthenticator,
		@ScrobblerType(ScrobblerService.COMICK) storage: ScrobblerStorage,
	): OkHttpClient = baseHttpClient.newBuilder().apply {
		authenticator(authenticator)
		addInterceptor(ComickInterceptor(storage))
	}.build()

	@Provides
	@Singleton
	@ScrobblerType(ScrobblerService.MANGABAKA)
	fun provideMangaBakaHttpClient(
		@BaseHttpClient baseHttpClient: OkHttpClient,
		authenticator: MangaBakaAuthenticator,
		@ScrobblerType(ScrobblerService.MANGABAKA) storage: ScrobblerStorage,
	): OkHttpClient = baseHttpClient.newBuilder().apply {
		authenticator(authenticator)
		addInterceptor(MangaBakaInterceptor(storage))
	}.build()

	@Provides
	@Singleton
	@ScrobblerType(ScrobblerService.COMICK)
	fun provideComickStorage(
		@ApplicationContext context: Context,
	): ScrobblerStorage = ScrobblerStorage(context, ScrobblerService.COMICK)

	@Provides
	@Singleton
	@ScrobblerType(ScrobblerService.MANGABAKA)
	fun provideMangaBakaStorage(
		@ApplicationContext context: Context,
	): ScrobblerStorage = ScrobblerStorage(context, ScrobblerService.MANGABAKA)

	@Provides
	@Singleton
	@ScrobblerType(ScrobblerService.HARDCOVER)
	fun provideHardcoverHttpClient(
		@BaseHttpClient baseHttpClient: OkHttpClient,
		authenticator: HardcoverAuthenticator,
		@ScrobblerType(ScrobblerService.HARDCOVER) storage: ScrobblerStorage,
	): OkHttpClient = baseHttpClient.newBuilder().apply {
		cookieJar(CookieJar.NO_COOKIES)
		authenticator(authenticator)
		addInterceptor(HardcoverInterceptor(storage))
	}.build()

	@Provides
	@Singleton
	@ScrobblerType(ScrobblerService.HARDCOVER)
	fun provideHardcoverStorage(
		@ApplicationContext context: Context,
	): ScrobblerStorage = ScrobblerStorage(context, ScrobblerService.HARDCOVER)

	@Provides
	@ElementsIntoSet
	fun provideScrobblers(
		shikimoriScrobbler: ShikimoriScrobbler,
		aniListScrobbler: AniListScrobbler,
		malScrobbler: MALScrobbler,
		kitsuScrobbler: KitsuScrobbler,
		comickScrobbler: ComickScrobbler,
		mangaBakaScrobbler: MangaBakaScrobbler,
		hardcoverScrobbler: HardcoverScrobbler,
		mockScrobbler: MockScrobbler,
	): Set<@JvmSuppressWildcards Scrobbler> = setOf(
		shikimoriScrobbler,
		aniListScrobbler,
		malScrobbler,
		kitsuScrobbler,
		comickScrobbler,
		mangaBakaScrobbler,
		hardcoverScrobbler,
		mockScrobbler,
	)
}
