package id.brokebuddy.broke_buddy

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.util.Locale

/**
 * Home-screen quick add widget. Keeps pending state (kind/group/amount) in
 * SharedPreferences, updates all RemoteViews immediately on tap, and saves
 * through the cached headless Flutter engine (LedgerService) on "Catat".
 */
class BrokeBuddyWidgetProvider : AppWidgetProvider() {

    companion object {
        private const val PREFS = "broke_buddy_widget"
        private const val KEY_KIND = "kind"
        private const val KEY_GROUP_ID = "group_id"
        private const val KEY_AMOUNT = "amount"
        private const val KEY_STATUS = "status"
        private const val KEY_GROUPS = "groups"
        private const val KEY_LABELS = "labels"
        private const val KEY_PENDING_CHANGES = "pending_changes"

        private const val ACTION_PREFIX = "id.brokebuddy.broke_buddy.widget."
        private const val ACTION_TOGGLE_TYPE = "${ACTION_PREFIX}TOGGLE_TYPE"
        private const val ACTION_GROUP_PREV = "${ACTION_PREFIX}GROUP_PREV"
        private const val ACTION_GROUP_NEXT = "${ACTION_PREFIX}GROUP_NEXT"
        private const val ACTION_ADD = "${ACTION_PREFIX}ADD"
        private const val ACTION_RESET = "${ACTION_PREFIX}RESET"
        private const val ACTION_SAVE = "${ACTION_PREFIX}SAVE"
        private const val EXTRA_AMOUNT = "amount"

        private const val MAX_AMOUNT = 999_999_999_999L
        private val INCREMENTS = intArrayOf(1000, 5000, 10000, 50000)
        private val INCREMENT_IDS = intArrayOf(
            R.id.widget_add_1k,
            R.id.widget_add_5k,
            R.id.widget_add_10k,
            R.id.widget_add_50k,
        )

        private const val REQ_TOGGLE = 1
        private const val REQ_PREV = 2
        private const val REQ_NEXT = 3
        private const val REQ_RESET = 4
        private const val REQ_SAVE = 5
        private const val REQ_ADD_BASE = 10
        private const val REQ_OPEN_APP = 20

        /** Called from MainActivity's Flutter method channel. */
        fun storeSyncedData(
            context: Context,
            groups: List<Map<String, String>>,
            labels: Map<String, String>,
        ) {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val groupsJson = JSONArray()
            for (group in groups) {
                val obj = JSONObject()
                obj.put("id", group["id"] ?: "")
                obj.put("name", group["name"] ?: "")
                groupsJson.put(obj)
            }
            val labelsJson = JSONObject()
            for ((key, value) in labels) {
                labelsJson.put(key, value)
            }
            val editor = prefs.edit()
            editor.putString(KEY_GROUPS, groupsJson.toString())
            editor.putString(KEY_LABELS, labelsJson.toString())
            val selected = prefs.getString(KEY_GROUP_ID, null)
            val stillExists = groups.any { it["id"] == selected }
            if (!stillExists) {
                val firstId = groups.firstOrNull()?.get("id")
                if (firstId.isNullOrEmpty()) {
                    editor.remove(KEY_GROUP_ID)
                } else {
                    editor.putString(KEY_GROUP_ID, firstId)
                }
            }
            if (!prefs.contains(KEY_KIND)) {
                editor.putString(KEY_KIND, "expense")
            }
            editor.apply()
            updateAll(context)
        }

        fun updateAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, BrokeBuddyWidgetProvider::class.java),
            )
            for (id in ids) {
                manager.updateAppWidget(id, buildViews(context))
            }
        }

        /** Returns true once if the widget saved data since the app last asked. */
        fun consumePendingChanges(context: Context): Boolean {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val pending = prefs.getBoolean(KEY_PENDING_CHANGES, false)
            if (pending) {
                prefs.edit().putBoolean(KEY_PENDING_CHANGES, false).apply()
            }
            return pending
        }

        private fun buildViews(context: Context): RemoteViews {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val groups = readGroups(prefs)
            val kind = prefs.getString(KEY_KIND, "expense") ?: "expense"
            val isExpense = kind != "income"
            val amount = prefs.getLong(KEY_AMOUNT, 0L)
            val status = prefs.getString(KEY_STATUS, "") ?: ""

            val views = RemoteViews(context.packageName, R.layout.widget_broke_buddy)
            val typeLabel = if (isExpense) {
                label(prefs, "expense", "Pengeluaran")
            } else {
                label(prefs, "income", "Pemasukan")
            }
            views.setTextViewText(R.id.widget_type, "$typeLabel  \u25B8")
            views.setInt(
                R.id.widget_type,
                "setBackgroundResource",
                if (isExpense) R.drawable.widget_button_selected else R.drawable.widget_button_mint,
            )
            views.setOnClickPendingIntent(
                R.id.widget_type,
                actionIntent(context, ACTION_TOGGLE_TYPE, REQ_TOGGLE, 0),
            )
            views.setOnClickPendingIntent(R.id.widget_header, openAppIntent(context))

            if (isExpense) {
                views.setViewVisibility(R.id.widget_group_row, View.VISIBLE)
                val selected = selectedGroup(prefs, groups)
                views.setTextViewText(
                    R.id.widget_group_name,
                    selected?.optString("name")?.takeIf { it.isNotEmpty() }
                        ?: label(prefs, "noGroups", "Belum ada grup"),
                )
                views.setOnClickPendingIntent(
                    R.id.widget_group_prev,
                    actionIntent(context, ACTION_GROUP_PREV, REQ_PREV, 0),
                )
                views.setOnClickPendingIntent(
                    R.id.widget_group_next,
                    actionIntent(context, ACTION_GROUP_NEXT, REQ_NEXT, 0),
                )
            } else {
                views.setViewVisibility(R.id.widget_group_row, View.GONE)
            }

            views.setTextViewText(R.id.widget_amount, "Rp" + formatNumber(amount))
            for (index in INCREMENTS.indices) {
                views.setOnClickPendingIntent(
                    INCREMENT_IDS[index],
                    actionIntent(
                        context,
                        ACTION_ADD,
                        REQ_ADD_BASE + index,
                        INCREMENTS[index],
                    ),
                )
            }
            views.setOnClickPendingIntent(
                R.id.widget_reset,
                actionIntent(context, ACTION_RESET, REQ_RESET, 0),
            )
            views.setOnClickPendingIntent(
                R.id.widget_save,
                actionIntent(context, ACTION_SAVE, REQ_SAVE, 0),
            )
            if (status.isEmpty()) {
                views.setViewVisibility(R.id.widget_status, View.GONE)
            } else {
                views.setViewVisibility(R.id.widget_status, View.VISIBLE)
                views.setTextViewText(R.id.widget_status, status)
            }
            return views
        }

        private fun actionIntent(
            context: Context,
            action: String,
            requestCode: Int,
            amount: Int,
        ): PendingIntent {
            val intent = Intent(context, BrokeBuddyWidgetProvider::class.java).apply {
                this.action = action
                data = Uri.parse("broke-buddy://widget/action/$requestCode")
                putExtra(EXTRA_AMOUNT, amount)
            }
            var flags = PendingIntent.FLAG_UPDATE_CURRENT
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                flags = flags or PendingIntent.FLAG_IMMUTABLE
            }
            return PendingIntent.getBroadcast(context, requestCode, intent, flags)
        }

        private fun openAppIntent(context: Context): PendingIntent {
            val intent = Intent(context, MainActivity::class.java).apply {
                action = Intent.ACTION_MAIN
                addCategory(Intent.CATEGORY_LAUNCHER)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            var flags = PendingIntent.FLAG_UPDATE_CURRENT
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                flags = flags or PendingIntent.FLAG_IMMUTABLE
            }
            return PendingIntent.getActivity(context, REQ_OPEN_APP, intent, flags)
        }

        private fun readGroups(prefs: SharedPreferences): List<JSONObject> {
            val raw = prefs.getString(KEY_GROUPS, "[]") ?: "[]"
            val result = mutableListOf<JSONObject>()
            try {
                val array = JSONArray(raw)
                for (i in 0 until array.length()) {
                    val obj = array.optJSONObject(i) ?: continue
                    val id = obj.optString("id")
                    val name = obj.optString("name")
                    if (id.isNotEmpty() && name.isNotEmpty()) result.add(obj)
                }
            } catch (_: Throwable) {
                // Ignore malformed cached data.
            }
            return result
        }

        private fun selectedGroup(
            prefs: SharedPreferences,
            groups: List<JSONObject>,
        ): JSONObject? {
            if (groups.isEmpty()) return null
            val selectedId = prefs.getString(KEY_GROUP_ID, null)
            return groups.firstOrNull { it.optString("id") == selectedId } ?: groups.first()
        }

        private fun label(
            prefs: SharedPreferences,
            key: String,
            fallback: String,
        ): String {
            val raw = prefs.getString(KEY_LABELS, null) ?: return fallback
            return try {
                val json = JSONObject(raw)
                json.optString(key).takeIf { it.isNotEmpty() } ?: fallback
            } catch (_: Throwable) {
                fallback
            }
        }

        private fun formatNumber(amount: Long): String {
            return String.format(Locale.US, "%,d", amount).replace(',', '.')
        }

        private fun setStatusAndUpdate(context: Context, status: String) {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            prefs.edit().putString(KEY_STATUS, status).apply()
            updateAll(context)
        }

        private fun clearStatusAndUpdate(context: Context, editor: SharedPreferences.Editor) {
            editor.putString(KEY_STATUS, "")
            editor.apply()
            updateAll(context)
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, buildViews(context))
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val action = intent.action ?: return
        if (!action.startsWith(ACTION_PREFIX)) return
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        when (action) {
            ACTION_TOGGLE_TYPE -> {
                val kind = prefs.getString(KEY_KIND, "expense") ?: "expense"
                val nextKind = if (kind == "income") "expense" else "income"
                val editor = prefs.edit().putString(KEY_KIND, nextKind)
                clearStatusAndUpdate(context, editor)
            }
            ACTION_GROUP_PREV -> cycleGroup(context, -1)
            ACTION_GROUP_NEXT -> cycleGroup(context, 1)
            ACTION_ADD -> {
                val extra = intent.getIntExtra(EXTRA_AMOUNT, 0).toLong()
                val current = prefs.getLong(KEY_AMOUNT, 0L)
                val next = (current + extra).coerceAtMost(MAX_AMOUNT)
                val editor = prefs.edit().putLong(KEY_AMOUNT, next)
                clearStatusAndUpdate(context, editor)
            }
            ACTION_RESET -> {
                val editor = prefs.edit().putLong(KEY_AMOUNT, 0L)
                clearStatusAndUpdate(context, editor)
            }
            ACTION_SAVE -> saveFromWidget(context, goAsync())
        }
    }

    private fun cycleGroup(context: Context, delta: Int) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val groups = readGroups(prefs)
        if (groups.isEmpty()) {
            setStatusAndUpdate(context, label(prefs, "noGroups", "Belum ada grup"))
            return
        }
        val currentId = prefs.getString(KEY_GROUP_ID, null)
        var index = groups.indexOfFirst { it.optString("id") == currentId }
        if (index < 0) index = 0
        val nextIndex = (index + delta + groups.size) % groups.size
        val nextId = groups[nextIndex].optString("id")
        val editor = prefs.edit().putString(KEY_GROUP_ID, nextId)
        clearStatusAndUpdate(context, editor)
    }

    private fun saveFromWidget(
        context: Context,
        pendingResult: BroadcastReceiver.PendingResult,
    ) {
        val appContext = context.applicationContext
        val prefs = appContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val groups = readGroups(prefs)
        val kind = prefs.getString(KEY_KIND, "expense") ?: "expense"
        val amount = prefs.getLong(KEY_AMOUNT, 0L)
        val selected = selectedGroup(prefs, groups)
        val selectedId = selected?.optString("id")

        if (amount <= 0L) {
            setStatusAndUpdate(appContext, label(prefs, "noAmount", "Isi nominal dulu"))
            pendingResult.finish()
            return
        }
        if (kind != "income" && (groups.isEmpty() || selectedId.isNullOrEmpty())) {
            val message = if (groups.isEmpty()) {
                label(prefs, "openApp", "Buka aplikasi dulu")
            } else {
                label(prefs, "noGroups", "Belum ada grup")
            }
            setStatusAndUpdate(appContext, message)
            pendingResult.finish()
            return
        }

        setStatusAndUpdate(appContext, label(prefs, "saving", "Menyimpan…"))
        val payload = mapOf<String, Any?>(
            "dir" to appContext.filesDir.absolutePath,
            "kind" to kind,
            "groupId" to if (kind == "income") null else selectedId,
            "amount" to amount,
        )
        WidgetSaveEngine.save(appContext, payload) { result ->
            val ok = result?.get("ok") == true
            val latestPrefs = appContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val editor = latestPrefs.edit()
            if (ok) {
                editor.putLong(KEY_AMOUNT, 0L)
                editor.putString(KEY_STATUS, label(latestPrefs, "saved", "Tersimpan"))
                editor.putBoolean(KEY_PENDING_CHANGES, true)
            } else {
                editor.putString(KEY_STATUS, label(latestPrefs, "failed", "Gagal"))
            }
            editor.apply()
            updateAll(appContext)
            pendingResult.finish()
        }
    }
}
