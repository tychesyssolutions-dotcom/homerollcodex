package com.tychesys.homeroll

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Draws the "Homeroll · Today" widget from strings the Dart side saved
 * (lib/widget_sync.dart). No logic lives here: taps go back to Dart.
 */
class TodayWidgetProvider : HomeWidgetProvider() {

    private val buttons = intArrayOf(R.id.btn0, R.id.btn1, R.id.btn2, R.id.btn3)
    private val names = intArrayOf(R.id.name0, R.id.name1, R.id.name2, R.id.name3)
    private val statuses = intArrayOf(R.id.status0, R.id.status1, R.id.status2, R.id.status3)

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        // After midnight (or before the app ever filled it) the saved data is
        // for another day: ask Dart to recompute. It redraws when done.
        val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        if (widgetData.getString("w_date", null) != today) {
            try {
                HomeWidgetBackgroundIntent.getBroadcast(context, Uri.parse("gharhisab://refresh")).send()
            } catch (_: Exception) {
            }
        }

        val count = widgetData.getString("w_count", "0")?.toIntOrNull() ?: 0
        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.today_widget)
            val openApp = HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java)
            views.setOnClickPendingIntent(R.id.header, openApp)
            views.setOnClickPendingIntent(R.id.checkin, HomeWidgetLaunchIntent.getActivity(
                context, MainActivity::class.java, Uri.parse("homeroll://checkin")))
            views.setTextViewText(R.id.title, widgetData.getString("w_title", "Homeroll"))
            views.setTextViewText(R.id.total, widgetData.getString("w_total", ""))

            val empty = widgetData.getString("w_empty", null)
            views.setViewVisibility(R.id.empty, if (count == 0) View.VISIBLE else View.GONE)
            views.setTextViewText(R.id.empty, empty ?: context.getString(R.string.widget_open_app))
            views.setOnClickPendingIntent(R.id.empty, openApp)
            views.setViewVisibility(R.id.row0, if (count > 0) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.row1, if (count > 2) View.VISIBLE else View.GONE)

            for (i in buttons.indices) {
                val id = widgetData.getString("w_id$i", null)
                if (i >= count || id == null) {
                    // Keeps the 2-column grid even; an unused row is hidden above.
                    views.setViewVisibility(buttons[i], View.INVISIBLE)
                    continue
                }
                val done = widgetData.getBoolean("w_done$i", false)
                views.setViewVisibility(buttons[i], View.VISIBLE)
                views.setTextViewText(names[i], widgetData.getString("w_name$i", ""))
                views.setTextViewText(statuses[i], widgetData.getString("w_status$i", ""))
                views.setInt(buttons[i], "setBackgroundResource",
                    if (done) R.drawable.widget_btn_done else R.drawable.widget_btn_todo)
                val color = if (done) R.color.widget_done_text else R.color.widget_muted
                if (Build.VERSION.SDK_INT >= 31) {
                    // Resolved by the launcher, so light/dark follows the home screen.
                    views.setColorStateList(statuses[i], "setTextColor", color)
                } else {
                    views.setTextColor(statuses[i], context.getColor(color))
                }
                // Each URI is different, so each button gets its own PendingIntent.
                views.setOnClickPendingIntent(buttons[i], HomeWidgetBackgroundIntent.getBroadcast(
                    context, Uri.parse("gharhisab://toggle?id=$id")))
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
