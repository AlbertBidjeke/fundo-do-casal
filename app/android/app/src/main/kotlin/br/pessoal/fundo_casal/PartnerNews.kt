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
 * Avisos do casal (ideia 132): algumas vezes por dia, das 8h às 22h, o celular consulta um link secreto do servidor
 * que só diz quem guardou dinheiro e quem mandou carinho (emoji), nunca valores. Avisa cada novidade uma vez.
 * A tela bloqueada só mostra "Novidade do casal".
 */
object PartnerNews {
    const val ACTION = "br.pessoal.fundo_casal.AVISOS_CASAL"
    private const val CHANNEL = "avisos_casal"
    private const val EVERY_HOURS = 3L

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("avisos_casal", Context.MODE_PRIVATE)
    fun enabled(ctx: Context) = prefs(ctx).getString("url", null) != null

    /** Liga com o link (o app cria no servidor) ou desliga (null). */
    fun set(ctx: Context, url: String?) {
        val p = prefs(ctx)
        if (url == null) {
            p.edit().clear().apply()
            cancel(ctx)
            return
        }
        // link novo: a primeira consulta só anota o que já existe, sem avisar o passado
        if (p.getString("url", null) != url) p.edit().putString("url", url).putBoolean("primed", false).apply()
        schedule(ctx)
    }

    private fun pending(ctx: Context) = PendingIntent.getBroadcast(
        ctx, 13, Intent(ctx, ReminderReceiver::class.java).setAction(ACTION),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    /** Daqui a 3 horas; à noite, às 8h do dia seguinte. */
    fun schedule(ctx: Context) {
        val now = ZonedDateTime.now()
        var t = now.plusHours(EVERY_HOURS)
        if (t.hour >= 22 || t.hour < 8) {
            t = t.withHour(8).withMinute(5).withSecond(0).withNano(0)
            if (!t.isAfter(now)) t = t.plusDays(1)
        }
        ctx.getSystemService(AlarmManager::class.java)
            .setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, t.toInstant().toEpochMilli(), pending(ctx))
    }

    fun cancel(ctx: Context) = ctx.getSystemService(AlarmManager::class.java).cancel(pending(ctx))

    fun check(ctx: Context) {
        val p = prefs(ctx)
        val url = p.getString("url", null) ?: return
        val c = (URL(url).openConnection() as HttpURLConnection).apply {
            connectTimeout = 15_000; readTimeout = 30_000
            setRequestProperty("Accept", "application/json")
        }
        val body = try {
            if (c.responseCode == 404) { set(ctx, null); return } // link desligado (saiu do app ou trocou de celular)
            if (c.responseCode != 200) return
            c.inputStream.bufferedReader().use { it.readText() }
        } finally { c.disconnect() }

        val j = JSONObject(body)
        val names = j.optJSONObject("pessoas") ?: JSONObject()
        fun name(id: Int) = names.optString("$id").ifBlank { "Seu amor" }.replaceFirstChar { it.uppercase() }
        val done = p.getStringSet("avisados", emptySet())!!.toMutableSet()
        val seen = mutableSetOf<String>()
        val saved = mutableMapOf<Int, Int>() // pessoa -> aportes novos
        val hearts = mutableListOf<Pair<Int, String>>() // (pessoa, emoji)
        val aportes = j.optJSONArray("aportes")
        for (i in 0 until (aportes?.length() ?: 0)) {
            val a = aportes!!.getJSONObject(i)
            val key = "a:${a.getInt("id")}"
            seen.add(key)
            if (key !in done) saved[a.getInt("pessoa_id")] = (saved[a.getInt("pessoa_id")] ?: 0) + 1
        }
        val reacoes = j.optJSONArray("reacoes")
        for (i in 0 until (reacoes?.length() ?: 0)) {
            val r = reacoes!!.getJSONObject(i)
            val key = "r:${r.getInt("movimento_id")}:${r.getInt("pessoa_id")}:${r.getString("emoji")}"
            seen.add(key)
            if (key !in done) hearts.add(r.getInt("pessoa_id") to r.getString("emoji"))
        }
        val primed = p.getBoolean("primed", false)
        p.edit().putStringSet("avisados", seen).putBoolean("primed", true).apply()
        if (!primed) return

        val lines = mutableListOf<String>()
        for ((who, n) in saved) lines.add(if (n == 1) "${name(who)} guardou dinheiro para vocês 💜" else "${name(who)} registrou $n aportes 💜")
        for ((who, emoji) in hearts.groupBy({ it.first }, { it.second })) {
            lines.add("${name(who)} mandou ${emoji.distinct().joinToString("")} no seu aporte")
        }
        if (lines.isEmpty()) return
        val text = if (saved.isNotEmpty()) "Abra o app e mande um carinho." else "Abra o app para ver."
        post(ctx, lines.joinToString(" · "), text)
    }

    private fun post(ctx: Context, title: String, text: String) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CHANNEL, "Novidades do casal", NotificationManager.IMPORTANCE_DEFAULT).apply {
            description = "Quando a outra pessoa guarda dinheiro ou manda um carinho (sem valores)"
        })
        val open = PendingIntent.getActivity(
            ctx, 14,
            Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        fun builder() = Notification.Builder(ctx, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_fundo)
            .setColor(0xFF2E7D6B.toInt())
            .setContentIntent(open)
            .setAutoCancel(true)
        val public = builder().setContentTitle("Novidade do casal").setContentText("Abra o app para ver.").build()
        val n = builder()
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText("$title\n$text"))
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(public)
            .build()
        nm.notify(15, n)
    }
}
