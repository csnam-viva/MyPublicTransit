package io.github.csnamviva.my_public_transit

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * 홈 화면 위젯. 내용(제목, 줄 6개)은 앱의 Dart 코드가 HomeWidget.saveWidgetData로 저장하고,
 * 여기서는 그 값을 화면에 옮기기만 합니다.
 * - 위젯을 누르면 앱이 열립니다.
 * - 새로고침 버튼을 누르면 앱이 꺼져 있어도 Dart 백그라운드 함수가 서버에서 새로 받아 옵니다.
 */
class TransitWidgetProvider : HomeWidgetProvider() {

  private val lineIds = intArrayOf(
      R.id.widget_line0, R.id.widget_line1, R.id.widget_line2,
      R.id.widget_line3, R.id.widget_line4, R.id.widget_line5,
  )

  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    appWidgetIds.forEach { widgetId ->
      val views = RemoteViews(context.packageName, R.layout.transit_widget).apply {
        setTextViewText(
            R.id.widget_title,
            widgetData.getString("title", null) ?: "출퇴근 도착",
        )

        var shown = 0
        lineIds.forEachIndexed { i, id ->
          val text = widgetData.getString("line$i", null).orEmpty()
          if (text.isEmpty()) {
            setViewVisibility(id, View.GONE)
          } else {
            setTextViewText(id, text)
            setViewVisibility(id, View.VISIBLE)
            shown++
          }
        }
        if (shown == 0) {
          setTextViewText(R.id.widget_line0, "앱을 한 번 열거나 새로고침을 누르세요")
          setViewVisibility(R.id.widget_line0, View.VISIBLE)
        }

        setOnClickPendingIntent(
            R.id.widget_container,
            HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
        )
        setOnClickPendingIntent(
            R.id.widget_refresh,
            HomeWidgetBackgroundIntent.getBroadcast(context, Uri.parse("mypublictransit://refresh")),
        )
      }
      appWidgetManager.updateAppWidget(widgetId, views)
    }
  }
}
