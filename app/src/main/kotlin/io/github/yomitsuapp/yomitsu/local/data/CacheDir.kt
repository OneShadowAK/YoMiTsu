package io.github.yomitsuapp.yomitsu.local.data

enum class CacheDir(val dir: String) {

	THUMBS("image_cache"),
	FAVICONS("favicons"),
	PAGES("pages"),
	TEXT("text-chapters");
}
