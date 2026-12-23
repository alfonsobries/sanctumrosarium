package app.sanctamaria.audio

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.util.Log
import androidx.annotation.OptIn
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.ForwardingPlayer
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.util.UnstableApi
import androidx.media3.common.util.Util
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.ConcatenatingMediaSource2
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.exoplayer.source.SilenceMediaSource
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import com.google.common.util.concurrent.ListenableFuture
import androidx.media3.common.Player as MediaPlayer

/** @property uri Null is silence. */
data class PlayerPart(val uri: Uri?, val gapAfterMs: Int, val durationMs: Int)

/** @property artwork The cover shown during this step, such as its mystery's image. */
data class PlayerStep(
    val id: String,
    val title: String,
    val subtitle: String?,
    val parts: List<PlayerPart>,
    val artwork: Uri?,
)

/**
 * Plays a queue in which each step of the prayer is one item: its recordings and the silences
 * between them, joined, so skipping always moves a whole step. Use it from the main thread.
 */
@OptIn(UnstableApi::class)
class Player(private val context: Context) {
    enum class Availability { UNAVAILABLE, LOADING, READY }

    /** [INTERRUPTED] is a pause another app caused, such as a call. */
    enum class Status { IDLE, LOADING, PLAYING, PAUSED, INTERRUPTED, ENDED }

    var availability by mutableStateOf(Availability.UNAVAILABLE)
        private set
    var status by mutableStateOf(Status.IDLE)
        private set
    var index by mutableIntStateOf(0)
        private set

    /** Which queue is loaded. Whoever started it compares, to know the voice is still theirs. */
    var queue: Any? by mutableStateOf(null)
        private set

    /** Called when the voice moves on by itself, from the lock screen or from headphones. */
    var onStep: ((Int) -> Unit)? = null
    var onEnd: (() -> Unit)? = null

    val isPlaying: Boolean get() = status == Status.PLAYING

    private var controller: ListenableFuture<MediaController>? = null

    private val player: ExoPlayer by lazy {
        val speech = AudioAttributes.Builder()
            .setUsage(C.USAGE_MEDIA)
            .setContentType(C.AUDIO_CONTENT_TYPE_SPEECH)
            .build()
        ExoPlayer.Builder(context)
            .setAudioAttributes(speech, true)
            .setHandleAudioBecomingNoisy(true)
            .setWakeMode(C.WAKE_MODE_LOCAL)
            .build()
            .apply { addListener(Listener()) }
    }

    /** What the lock screen and headphones command: the same actions as the screen's buttons. */
    val remote: MediaPlayer by lazy {
        object : ForwardingPlayer(player) {
            override fun play() = this@Player.play()

            /** Dismissing the notification only pauses: the screen can still go on from here. */
            override fun stop() = player.pause()
            override fun seekToNext() = skip(1)
            override fun seekToNextMediaItem() = skip(1)
            override fun seekToPrevious() = skip(-1)
            override fun seekToPreviousMediaItem() = skip(-1)

            private fun skip(delta: Int) = skipTo(player.currentMediaItemIndex + delta)
        }
    }

    fun start(steps: List<PlayerStep>, at: Int, rate: Double, album: String, artist: String): Any {
        // A bound controller creates the service; Media3 then keeps it in the foreground while it plays.
        if (controller == null) {
            val token = SessionToken(context, ComponentName(context, PlaybackService::class.java))
            controller = MediaController.Builder(context, token).buildAsync()
        }
        val files = ProgressiveMediaSource.Factory(DefaultDataSource.Factory(context))
        availability = Availability.LOADING
        index = at
        player.setMediaSources(steps.map { source(it, album, artist, files) }, at, 0)
        setRate(rate)
        player.prepare()
        player.play()
        return Any().also { queue = it }
    }

    fun stop() {
        if (availability == Availability.UNAVAILABLE) {
            return
        }
        availability = Availability.UNAVAILABLE
        player.stop()
        player.clearMediaItems()
        status = Status.IDLE
        queue = null
        controller?.let(MediaController::releaseFuture)
        controller = null
        context.stopService(Intent(context, PlaybackService::class.java))
    }

    fun toggle() {
        if (player.playWhenReady && player.playbackSuppressionReason == MediaPlayer.PLAYBACK_SUPPRESSION_REASON_NONE) {
            player.pause()
        } else {
            play()
        }
    }

    fun skipTo(target: Int) {
        if (target in 0 until player.mediaItemCount) {
            player.seekTo(target, 0)
        }
    }

    fun setRate(rate: Double) {
        player.playbackParameters = PlaybackParameters(rate.toFloat().coerceIn(0.5f, 2f))
    }

    private fun play() {
        // Meant to play but silenced by another app: only asking again takes the audio back.
        if (player.playbackSuppressionReason != MediaPlayer.PLAYBACK_SUPPRESSION_REASON_NONE) {
            player.pause()
        }
        if (player.playbackState == MediaPlayer.STATE_IDLE) {
            player.prepare()
        }
        player.play()
    }

    private fun source(
        step: PlayerStep,
        album: String,
        artist: String,
        files: ProgressiveMediaSource.Factory,
    ): MediaSource {
        val metadata = MediaMetadata.Builder()
            .setTitle(step.title)
            .setSubtitle(step.subtitle)
            .setArtist(step.subtitle ?: artist)
            .setAlbumTitle(album)
            .setArtworkUri(step.artwork)
            .setMediaType(MediaMetadata.MEDIA_TYPE_MUSIC)
            .build()
        val whole = ConcatenatingMediaSource2.Builder()
            .setMediaItem(MediaItem.Builder().setMediaId(step.id).setMediaMetadata(metadata).build())
        for (part in step.parts) {
            // The length is wanted before the file is read; the manifest's is exact.
            part.uri?.let { whole.add(files.createMediaSource(MediaItem.fromUri(it)), part.durationMs.toLong()) }
            if (part.gapAfterMs > 0) {
                val gap = part.gapAfterMs.toLong()
                whole.add(SilenceMediaSource(Util.msToUs(gap)), gap)
            }
        }
        return whole.build()
    }

    private inner class Listener : MediaPlayer.Listener {
        override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) {
            if (mediaItem == null) {
                return
            }
            index = player.currentMediaItemIndex
            onStep?.invoke(index)
        }

        override fun onPlayerError(error: PlaybackException) {
            Log.e("Player", "A recording could not be played", error)
            // Without audio the person keeps praying by tapping instead of facing an error.
            stop()
        }

        override fun onEvents(source: MediaPlayer, events: MediaPlayer.Events) {
            if (availability == Availability.UNAVAILABLE) {
                return
            }
            if (player.playbackState == MediaPlayer.STATE_READY) {
                availability = Availability.READY
            }
            val previous = status
            status = when {
                player.playbackState == MediaPlayer.STATE_ENDED -> Status.ENDED
                player.isPlaying -> Status.PLAYING
                player.playbackSuppressionReason != MediaPlayer.PLAYBACK_SUPPRESSION_REASON_NONE -> Status.INTERRUPTED
                player.playbackState == MediaPlayer.STATE_BUFFERING && player.playWhenReady -> Status.LOADING
                else -> Status.PAUSED
            }
            if (status == Status.ENDED && previous != Status.ENDED) {
                onEnd?.invoke()
            }
        }
    }
}
