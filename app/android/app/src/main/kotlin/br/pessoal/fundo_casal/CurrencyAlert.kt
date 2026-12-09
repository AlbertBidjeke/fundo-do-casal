package br.pessoal.fundo_casal

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.time.ZonedDateTime

/**
 * Aviso de moeda barata: uma vez por dia, às 10h, o celular consulta as cotações no servidor
 * e avisa quando uma moeda escolhida passa a ficar abaixo da média de 1 ano.
 * Avisa uma vez por queda: só volta a avisar depois que a moeda subir acima da média de novo.
 */
object CurrencyAlert {
    const val ACTION = "br.pessoal.fundo_casal.ALERTA_MOEDA"
    private const val CHANNEL = "alerta_moeda"
    private val names = mapOf(
        "USD" to "dólar", "EUR" to "euro", "ARS" to "peso argentino", "CLP" to "peso chileno", "UYU" to "peso uruguaio",
        "PYG" to "guarani", "BOB" to "boliviano", "PEN" to "sol peruano", "COP" to "peso colombiano",
    )

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("alerta_moeda", Context.MODE_PRIVATE)
    fun codes(ctx: Context): Set<String> = prefs(ctx).getStringSet("codes", emptySet()) ?: emptySet()

    fun set(ctx: Context, codes: List<String>, api: String) {
        prefs(ctx).edit().putStringSet("codes", codes.toSet()).putString("api", api).apply()
        if (codes.isEmpty()) cancel(ctx) else schedule(ctx)
    }

    private fun pending(ctx: Context) = PendingIntent.getBroadcast(
        ctx, 3, Intent(ctx, ReminderReceiver::class.java).setAction(ACTION),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    /** Próximas 10h (hoje, se ainda não passou). */
    fun schedule(ctx: Context) {
        val now = ZonedDateTime.now()
        var t = now.withHour(10).withMinute(0).withSecond(0).withNano(0)
        if (!t.isAfter(now)) t = t.plusDays(1)
        ctx.getSystemService(AlarmManager::class.java)
            .setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, t.toInstant().toEpochMilli(), pending(ctx))
    }

    fun cancel(ctx: Context) = ctx.getSystemService(AlarmManager::class.java).cancel(pending(ctx))

    /** Consulta o servidor (rota pública, sem dados de vocês) e avisa as moedas que acabaram de ficar baratas. */
    fun check(ctx: Context) {
        val watch = codes(ctx)
        val api = prefs(ctx).getString("api", null) ?: return
        if (watch.isEmpty()) return
        val c = (URL("$api/cotacoes").openConnection() as HttpURLConnection).apply {
            connectTimeout = 15_000; readTimeout = 30_000
            setRequestProperty("Accept", "application/json")
        }
        val body = try {
            if (c.responseCode != 200) return
            c.inputStream.bufferedReader().use { it.readText() }
        } finally { c.disconnect() }

        val list = JSONObject(body).getJSONArray("moedas")
        val p = prefs(ctx)
        val wasBelow = p.getStringSet("below", emptySet())!!.toMutableSet()
        val newlyBelow = mutableListOf<Pair<String, Double>>()
        for (i in 0 until list.length()) {
            val m = list.getJSONObject(i)
            val code = m.getString("codigo")
            if (code !in watch || m.isNull("media365")) continue
            val diff = m.getDouble("valor") / m.getDouble("media365") - 1
            if (diff < 0) {
                if (code !in wasBelow) newlyBelow.add(code to diff)
                wasBelow.add(code)
            } else {
                wasBelow.remove(code)
            }
        }
        p.edit().putStringSet("below", wasBelow).apply()
        if (newlyBelow.isNotEmpty()) post(ctx, newlyBelow)
    }

    private fun post(ctx: Context, items: List<Pair<String, Double>>) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CHANNEL, "Moeda abaixo da média", NotificationManager.IMPORTANCE_DEFAULT).apply {
            description = "Quando uma moeda da viagem fica mais barata que a média de 1 ano"
        })
        fun pct(d: Double) = String.format(java.util.Locale("pt", "BR"), "%.1f%%", -d * 100)
        val title = if (items.size == 1) "${names[items[0].first] ?: items[0].first} abaixo da média" else "${items.size} moedas abaixo da média"
        val text = items.joinToString(" · ") { "${names[it.first] ?: it.first} ${pct(it.second)} abaixo" } + ". Bom momento para comprar."
        val open = PendingIntent.getActivity(
            ctx, 4,
            Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val n = Notification.Builder(ctx, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_fundo)
            .setColor(0xFF2E7D6B.toInt())
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        nm.notify(12, n)
    }
}
