package io.github.yomitsuapp.yomitsu.backups.data.model

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import io.github.yomitsuapp.yomitsu.discover.data.DismissedEntry
import io.github.yomitsuapp.yomitsu.discover.data.UploadState

/** One title the reader is not interested in, under the key it is kept by. */
@Serializable
class DismissedBackup(
	@SerialName("key") val key: String,
	@SerialName("entry") val entry: DismissedEntry,
) {

	companion object {

		/** Whether the server was told is about this device and this moment: it is not written, nor trusted when read. */
		fun of(key: String, entry: DismissedEntry) = DismissedBackup(key, entry.copy(upload = UploadState.NONE))
	}
}
