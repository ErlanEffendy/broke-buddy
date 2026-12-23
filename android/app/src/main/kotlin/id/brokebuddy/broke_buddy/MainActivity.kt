package id.brokebuddy.broke_buddy

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "broke_buddy/widget",
        ).setMethodCallHandler { call, result ->
            if (call.method == "syncWidgetData") {
                val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                val groups = mutableListOf<Map<String, String>>()
                val rawGroups = args["groups"] as? List<*>
                if (rawGroups != null) {
                    for (item in rawGroups) {
                        val map = item as? Map<*, *> ?: continue
                        val id = map["id"] as? String ?: continue
                        val name = map["name"] as? String ?: continue
                        groups.add(mapOf("id" to id, "name" to name))
                    }
                }
                val labels = mutableMapOf<String, String>()
                val rawLabels = args["labels"] as? Map<*, *>
                if (rawLabels != null) {
                    for ((key, value) in rawLabels) {
                        if (key is String && value is String) {
                            labels[key] = value
                        }
                    }
                }
                BrokeBuddyWidgetProvider.storeSyncedData(
                    applicationContext,
                    groups,
                    labels,
                )
                result.success(null)
            } else if (call.method == "consumeWidgetChanges") {
                result.success(
                    BrokeBuddyWidgetProvider.consumePendingChanges(
                        applicationContext,
                    ),
                )
            } else {
                result.notImplemented()
            }
        }
    }
}
