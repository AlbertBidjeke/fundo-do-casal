package br.pessoal.fundo_casal

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/**
 * Widget da tela inicial: a próxima viagem (ou a meta do casal de prazo mais perto), a contagem até a ida e quanto da
 * meta já está guardado, em %. Nenhum valor em dinheiro. O app manda os dados a cada atualização; os dias são
 * contados aqui, então a contagem muda sozinha de um dia para o outro (o Android redesenha a cada 30 minutos).
 */
object HomeWidget {
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("widget", Context.MODE_PRIVATE)

    fun set(ctx: Context, data: Map<String, Any?>) {
        val o = JSONObject()
        (data["nome"] as? String)?.let { o.put("nome", it.take(40)) }
        (data["data"] as? String)?.let { o.put("data", it) }
        (data["quando"] as? String)?.let { o.put("quando", it) }
        (data["pct"] as? Number)?.let { o.put("pct", it.toInt().coerceIn(0, 100)) }
        o.put("viagem", data["viagem"] == true)
        prefs(ctx).edit().putString("dados", o.toString()).apply()
        update(ctx)
    }

    private fun update(ctx: Context) {
        val mgr = AppWidgetManager.getInstance(ctx)
        val ids = mgr.getAppWidgetIds(ComponentName(ctx, HomeWidgetProvider::class.java))
        if (ids.isNotEmpty()) mgr.updateAppWidget(ids, views(ctx))
    }

    fun views(ctx: Context): RemoteViews {
        val v = RemoteViews(ctx.packageName, R.layout.home_widget)
        val o = try {
            JSONObject(prefs(ctx).getString("dados", "{}") ?: "{}")
        } catch (_: Exception) {
            JSONObject()
        }
        val name = o.optString("nome")
        if (name.isBlank()) {
            v.setTextViewText(R.id.widget_title, "Fundo do Casal")
            v.setTextViewText(R.id.widget_when, "Abra o app")
            v.setViewVisibility(R.id.widget_bar, View.GONE)
            v.setTextViewText(R.id.widget_pct, "A próxima viagem ou meta aparece aqui.")
        } else {
            val pct = o.optInt("pct", 0)
            v.setTextViewText(R.id.widget_title, name)
            v.setTextViewText(R.id.widget_when, whenText(o))
            v.setViewVisibility(R.id.widget_bar, View.VISIBLE)
            v.setProgressBar(R.id.widget_bar, 100, pct, false)
            v.setTextViewText(R.id.widget_pct, if (pct >= 100) "meta completa" else "$pct% da meta guardados")
        }
        v.setImageViewResource(R.id.widget_icon, if (o.optBoolean("viagem")) R.drawable.ic_widget_aviao else R.drawable.ic_stat_fundo)
        val open = PendingIntent.getActivity(
            ctx, 10,
            Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        v.setOnClickPendingIntent(R.id.widget_root, open)
        return v
    }

    private fun whenText(o: JSONObject): String {
        val date = o.optString("data")
        if (date.isNotBlank()) {
            val days = try {
                ChronoUnit.DAYS.between(LocalDate.now(), LocalDate.parse(date))
            } catch (_: Exception) {
                return ""
            }
            return when {
                days > 1 -> "faltam $days dias"
                days == 1L -> "é amanhã!"
                days == 0L -> "é hoje!"
                else -> "boa viagem!"
            }
        }
        val quando = o.optString("quando")
        return if (quando.isNotBlank()) "prazo: $quando" else ""
    }
}

/** O Android pede para redesenhar o widget (ao colocar na tela e a cada 30 minutos). */
class HomeWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(ctx: Context, mgr: AppWidgetManager, ids: IntArray) {
        mgr.updateAppWidget(ids, HomeWidget.views(ctx))
    }
}
