package io.github.yomitsuapp.yomitsu.scrobbling.mangabaka.data

import okhttp3.Interceptor
import okhttp3.Response
import io.github.yomitsuapp.yomitsu.core.network.CommonHeaders
import io.github.yomitsuapp.yomitsu.scrobbling.common.data.ScrobblerStorage
import io.github.yomitsuapp.yomitsu.scrobbling.common.domain.ScrobblerAuthRequiredException
import io.github.yomitsuapp.yomitsu.scrobbling.common.domain.model.ScrobblerService
import java.net.HttpURLConnection

private const val USER_AGENT_MANGABAKA = "YoMiTsu/1.0 (Android; https://github.com/YoMitsuApp/YoMiTsu)"
private const val JSON = "application/json"

class MangaBakaInterceptor(private val storage: ScrobblerStorage) : Interceptor {

	override fun intercept(chain: Interceptor.Chain): Response {
		val sourceRequest = chain.request()
		val request = sourceRequest.newBuilder()
			.header(CommonHeaders.USER_AGENT, USER_AGENT_MANGABAKA)
			.header(CommonHeaders.ACCEPT, JSON)
		val isTokenRequest = sourceRequest.url.pathSegments.contains("oauth2") &&
			sourceRequest.url.pathSegments.lastOrNull() != "userinfo"
		if (!isTokenRequest) {
			storage.accessToken?.let { token ->
				request.header(CommonHeaders.AUTHORIZATION, "Bearer $token")
			}
		}
		val response = chain.proceed(request.build())
		if (!isTokenRequest && response.code == HttpURLConnection.HTTP_UNAUTHORIZED && storage.accessToken != null) {
			throw ScrobblerAuthRequiredException(ScrobblerService.MANGABAKA)
		}
		return response
	}
}
