package app.videotogif

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Rect
import android.media.MediaMetadataRetriever
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var retriever: MediaMetadataRetriever? = null
    private var openPath: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.videotogif/frames")
            .setMethodCallHandler { call, result ->
                worker.execute {
                    try {
                        val value = handle(call)
                        main.post { result.success(value) }
                    } catch (error: Throwable) {
                        main.post { result.error("video", error.message, null) }
                    }
                }
            }
    }

    override fun onDestroy() {
        worker.execute { retriever?.release() }
        worker.shutdown()
        super.onDestroy()
    }

    private fun open(path: String): MediaMetadataRetriever {
        retriever?.let { if (openPath == path) return it }
        retriever?.release()
        retriever = null
        val next = MediaMetadataRetriever()
        next.setDataSource(path)
        retriever = next
        openPath = path
        return next
    }

    private fun frameAt(path: String, timeMs: Int): Bitmap =
        open(path).getFrameAtTime(timeMs * 1000L, MediaMetadataRetriever.OPTION_CLOSEST)
            ?: throw IllegalStateException("No frame at $timeMs ms")

    private fun handle(call: MethodCall): Any {
        val path = call.argument<String>("path")!!
        return when (call.method) {
            "probe" -> {
                // Measure a decoded frame so that rotation is already applied.
                val first = frameAt(path, 0)
                val duration = open(path)
                    .extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)!!
                    .toInt()
                val info = mapOf(
                    "width" to first.width,
                    "height" to first.height,
                    "durationMs" to duration,
                )
                first.recycle()
                info
            }
            "frame" -> {
                val left = call.argument<Int>("left")!!
                val top = call.argument<Int>("top")!!
                val width = call.argument<Int>("width")!!
                val height = call.argument<Int>("height")!!
                val outWidth = call.argument<Int>("outWidth")!!
                val outHeight = call.argument<Int>("outHeight")!!
                val source = frameAt(path, call.argument<Int>("timeMs")!!)
                val target = Bitmap.createBitmap(outWidth, outHeight, Bitmap.Config.ARGB_8888)
                Canvas(target).drawBitmap(
                    source,
                    Rect(left, top, left + width, top + height),
                    Rect(0, 0, outWidth, outHeight),
                    Paint(Paint.FILTER_BITMAP_FLAG),
                )
                source.recycle()
                // ARGB_8888 is stored as R, G, B, A in memory.
                val buffer = ByteBuffer.allocate(outWidth * outHeight * 4)
                target.copyPixelsToBuffer(buffer)
                target.recycle()
                buffer.array()
            }
            else -> throw UnsupportedOperationException(call.method)
        }
    }
}
