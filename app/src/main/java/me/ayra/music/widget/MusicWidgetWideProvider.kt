package me.ayra.music.widget

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Bundle

/** 2x4 widget: wide card with the artwork on the left and the full button row underneath. */
class MusicWidgetWideProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        appWidgetIds.forEach { appWidgetId ->
            appWidgetManager.updateAppWidget(
                appWidgetId,
                WidgetRenderer.build(context, appWidgetId, appWidgetManager, wide = true),
            )
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        appWidgetManager.updateAppWidget(
            appWidgetId,
            WidgetRenderer.build(context, appWidgetId, appWidgetManager, wide = true),
        )
    }

    companion object {
        fun refreshAll(context: Context) {
            WidgetRenderer.refreshAll(context)
        }
    }
}
