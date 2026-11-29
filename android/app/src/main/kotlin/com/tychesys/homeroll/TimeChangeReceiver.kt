package com.tychesys.homeroll

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import es.antonborri.home_widget.HomeWidgetBackgroundIntent

/**
 * The phone restarted, or its clock or timezone changed. The daily reminder
 * is stored as an absolute time (and the notification plugin restores it on
 * boot in the timezone it was created in), so Dart re-arms it for the chosen
 * time in the current timezone and refreshes the widget. See widgetCallback.
 */
class TimeChangeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        try {
            HomeWidgetBackgroundIntent.getBroadcast(context, Uri.parse("gharhisab://timechanged")).send()
        } catch (_: Exception) {
        }
    }
}
