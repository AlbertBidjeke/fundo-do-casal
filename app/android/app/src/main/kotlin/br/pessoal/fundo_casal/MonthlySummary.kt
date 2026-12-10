package br.pessoal.fundo_casal

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import java.time.ZonedDateTime

/**
 * Resumo do mês: no dia 1, às 9h30, avisa que o resumo do mês anterior está pronto.
 * A notificação não mostra valores; tocar nela abre o app direto no resumo.
 */
object MonthlySummary {
    const val ACTION = "br.pessoal.fundo_casal.RESUMO_MES"
    const val EXTRA_OPEN = "abrir_resumo"
    private const val CHANNEL = "resumo_mes"
    private val months = listOf("janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro")

    @Volatile var pendingOpen = false

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("resumo", Context.MODE_PRIVATE)
    fun enabled(ctx: Context) = prefs(ctx).getBoolean("on", false)

    fun set(ctx: Context, on: Boolean) {
        prefs(ctx).edit().putBoolean("on", on).apply()
        if (on) schedule(ctx) else cancel(ctx)
    }

    private fun pending(ctx: Context) = PendingIntent.getBroadcast(
        ctx, 5, Intent(ctx, ReminderReceiver::class.java).setAction(ACTION),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    /** Próximo dia 1 às 9h30. */
    fun schedule(ctx: Context) {
        val now = ZonedDateTime.now()
        var t = now.withDayOfMonth(1).withHour(9).withMinute(30).withSecond(0).withNano(0)
        if (!t.isAfter(now)) t = t.plusMonths(1)
        ctx.getSystemService(AlarmManager::class.java)
            .setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, t.toInstant().toEpochMilli(), pending(ctx))
    }

    fun cancel(ctx: Context) = ctx.getSystemService(AlarmManager::class.java).cancel(pending(ctx))

    fun post(ctx: Context) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CHANNEL, "Resumo do mês", NotificationManager.IMPORTANCE_DEFAULT).apply {
            description = "No dia 1, o resumo do mês que passou"
        })
        val month = months[ZonedDateTime.now().minusMonths(1).monthValue - 1]
        val open = PendingIntent.getActivity(
            ctx, 6,
            Intent(ctx, MainActivity::class.java)
                .putExtra(EXTRA_OPEN, true)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val n = Notification.Builder(ctx, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_fundo)
            .setColor(0xFF2E7D6B.toInt())
            .setContentTitle("Resumo de $month pronto")
            .setContentText("Veja quanto o fundo rendeu e como estão as metas.")
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        nm.notify(13, n)
    }
}