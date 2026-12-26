package io.github.yomitsuapp.yomitsu.core.ui

import dagger.hilt.EntryPoint
import dagger.hilt.InstallIn
import dagger.hilt.components.SingletonComponent
import io.github.yomitsuapp.yomitsu.core.exceptions.resolve.ExceptionResolver
import io.github.yomitsuapp.yomitsu.core.prefs.AppSettings

@EntryPoint
@InstallIn(SingletonComponent::class)
interface BaseActivityEntryPoint {

	val settings: AppSettings

	val exceptionResolverFactory: ExceptionResolver.Factory
}
