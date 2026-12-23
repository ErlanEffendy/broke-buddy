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
                val safeToday = (args["safeToday"] as? Number)?.toLong()
                val safeDateKey = args["safeDateKey"] as? String
                val templates = mutableListOf<Map<String, Any?>>()
                val rawTemplates = args["templates"] as? List<*>
                if (rawTemplates != null) {
                    for (item in rawTemplates) {
                        val map = item as? Map<*, *> ?: continue
                        val id = map["id"] as? String ?: continue
                        val label = map["label"] as? String ?: continue
                        val kind = map["kind"] as? String ?: continue
                        val amount = (map["amount"] as? Number)?.toLong() ?: continue
                        val groupId = map["groupId"] as? String
                        val note = map["note"] as? String ?: ""
                        templates.add(
                            mapOf<String, Any?>(
                                "id" to id,
                                "label" to label,
                                "kind" to kind,
                                "amount" to amount,
                                "groupId" to groupId,
                                "note" to note,
                            ),
                        )
                    }
                }
                BrokeBuddyWidgetProvider.storeSyncedData(
                    applicationContext,
                    groups,
                    labels,
                    safeToday,
                    safeDateKey,
                    templates,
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
