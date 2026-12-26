package io.github.yomitsuapp.yomitsu.details.service

import dagger.hilt.EntryPoint
import dagger.hilt.InstallIn
import dagger.hilt.components.SingletonComponent
import io.github.yomitsuapp.yomitsu.core.os.NetworkState
import io.github.yomitsuapp.yomitsu.core.prefs.AppSettings

@EntryPoint
@InstallIn(SingletonComponent::class)
interface PrefetchCompanionEntryPoint {
	val settings: AppSettings
	val networkState: NetworkState
}
