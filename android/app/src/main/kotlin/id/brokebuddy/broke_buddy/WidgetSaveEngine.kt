package id.brokebuddy.broke_buddy

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Lazily runs a small headless Flutter engine that calls the app's existing
 * Dart LedgerService to save entries created from the home-screen widget.
 * The engine is cached briefly so consecutive widget taps stay fast.
 */
object WidgetSaveEngine {
    private const val CHANNEL = "broke_buddy/widget_bg"
    private const val IDLE_DESTROY_MS = 60_000L

    private data class PendingRequest(
        val payload: Map<String, Any?>,
        val callback: (Map<String, Any?>?) -> Unit,
    )

    private val mainHandler = Handler(Looper.getMainLooper())
    private val pending = mutableListOf<PendingRequest>()
    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null
    private var ready = false

    private val destroyRunnable = Runnable { destroy() }

    fun save(
        context: Context,
        payload: Map<String, Any?>,
        callback: (Map<String, Any?>?) -> Unit,
    ) {
        mainHandler.post {
            try {
                ensureEngine(context.applicationContext)
                if (ready) {
                    invokeSave(payload, callback)
                } else {
                    pending.add(PendingRequest(payload, callback))
                }
            } catch (_: Throwable) {
                callback(mapOf("ok" to false, "error" to "engine"))
            }
        }
    }

    private fun ensureEngine(context: Context) {
        if (engine != null) {
            scheduleDestroy()
            return
        }
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(context)
        loader.ensureInitializationComplete(context, null)

        val newEngine = FlutterEngine(context)
        val newChannel = MethodChannel(newEngine.dartExecutor.binaryMessenger, CHANNEL)
        newChannel.setMethodCallHandler { call, result ->
            if (call.method == "ready") {
                ready = true
                result.success(null)
                flushPending()
                scheduleDestroy()
            } else {
                result.notImplemented()
            }
        }
        val entrypoint = DartExecutor.DartEntrypoint(
            loader.findAppBundlePath(),
            "widgetQuickAddMain",
        )
        newEngine.dartExecutor.executeDartEntrypoint(entrypoint)
        engine = newEngine
        channel = newChannel
        ready = false
        scheduleDestroy()
    }

    private fun invokeSave(
        payload: Map<String, Any?>,
        callback: (Map<String, Any?>?) -> Unit,
    ) {
        val activeChannel = channel
        if (activeChannel == null) {
            callback(mapOf("ok" to false, "error" to "engine"))
            return
        }
        activeChannel.invokeMethod(
            "saveQuickAdd",
            payload,
            object : MethodChannel.Result {
                override fun success(result: Any?) {
                    scheduleDestroy()
                    val map = mutableMapOf<String, Any?>()
                    (result as? Map<*, *>)?.forEach { (key, value) ->
                        map[key.toString()] = value
                    }
                    callback(map)
                }

                override fun error(code: String, message: String?, details: Any?) {
                    scheduleDestroy()
                    callback(mapOf("ok" to false, "error" to code))
                }

                override fun notImplemented() {
                    scheduleDestroy()
                    callback(mapOf("ok" to false, "error" to "notImplemented"))
                }
            },
        )
    }

    private fun flushPending() {
        val items = pending.toList()
        pending.clear()
        for (item in items) {
            invokeSave(item.payload, item.callback)
        }
    }

    private fun scheduleDestroy() {
        mainHandler.removeCallbacks(destroyRunnable)
        mainHandler.postDelayed(destroyRunnable, IDLE_DESTROY_MS)
    }

    private fun destroy() {
        val items = pending.toList()
        pending.clear()
        for (item in items) {
            item.callback(mapOf("ok" to false, "error" to "engine"))
        }
        try {
            engine?.destroy()
        } catch (_: Throwable) {
            // Best-effort cleanup.
        }
        engine = null
        channel = null
        ready = false
    }
}
