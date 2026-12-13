package br.pessoal.fundo_casal

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import java.time.LocalDate
import java.time.ZonedDateTime

/**
 * Lembrete mensal do aporte: uma notificação no dia escolhido (dia fixo ou dia útil), às 9h.
 * Tocar nela abre o app direto nos botões de valor ("Aportei R$ 100").
 * Funciona sem servidor: o Android guarda o alarme e o refaz depois de reiniciar o celular.
 * Quem já aportou no mês (ou registrou que pulou) não recebe: cada celular avisa só o próprio dono.
 */
object Reminder {
    const val ACTION = "br.pessoal.fundo_casal.LEMBRETE_APORTE"
    const val EXTRA_OPEN = "abrir_aporte"
    private const val CHANNEL = "lembrete_aporte"
    private val months = listOf("janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro")

    /** O app foi aberto pela notificação e ainda não mostrou os botões. */
    @Volatile var pendingOpen = false

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("lembrete", Context.MODE_PRIVATE)
    fun enabled(ctx: Context) = prefs(ctx).getBoolean("on", false)
    fun day(ctx: Context) = prefs(ctx).getInt("day", 5)
    fun asked(ctx: Context) = prefs(ctx).getBoolean("asked", false)

    /** Último mês (AAAA-MM) em que a pessoa aportou ou registrou que pulou: nesse mês o lembrete fica quieto. */
    fun setDone(ctx: Context, month: String?) = prefs(ctx).edit().putString("feito", month).apply()
    fun doneThisMonth(ctx: Context): Boolean {
        val now = ZonedDateTime.now()
        val month = "%04d-%02d".format(now.year, now.monthValue)
        return prefs(ctx).getString("feito", null) == month
    }
    fun markAsked(ctx: Context) = prefs(ctx).edit().putBoolean("asked", true).apply()

    /**
     * [day]: 1 a 28 é dia fixo; acima disso é dia útil, e [dates] traz as próximas datas já calculadas pelo app
     * (sem fim de semana e feriado). Se a lista acabar sem o app abrir, vale o dia 5.
     */
    fun set(ctx: Context, on: Boolean, day: Int, dates: List<String> = emptyList()) {
        prefs(ctx).edit().putBoolean("on", on).putInt("day", if (day in 1..28) day else 5)
            .putString("datas", dates.filter { it.length == 10 }.joinToString(",")).apply()
        if (on) schedule(ctx) else cancel(ctx)
    }

    private fun dates(ctx: Context) = (prefs(ctx).getString("datas", null) ?: "").split(",").filter { it.length == 10 }

    private fun pending(ctx: Context) = PendingIntent.getBroadcast(
        ctx, 1, Intent(ctx, ReminderReceiver::class.java).setAction(ACTION),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    /** Próximo dia escolhido às 9h: a próxima data da lista que ainda não passou; sem lista, o dia fixo deste mês ou do próximo. */
    fun schedule(ctx: Context) {
        val now = ZonedDateTime.now()
        val next = dates(ctx).asSequence()
            .mapNotNull { runCatching { LocalDate.parse(it).atTime(9, 0).atZone(now.zone) }.getOrNull() }
            .firstOrNull { it.isAfter(now) }
        var t = next ?: now.withDayOfMonth(day(ctx)).withHour(9).withMinute(0).withSecond(0).withNano(0)
        if (!t.isAfter(now)) t = t.plusMonths(1)
        ctx.getSystemService(AlarmManager::class.java)
            .setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, t.toInstant().toEpochMilli(), pending(ctx))
    }

    fun cancel(ctx: Context) = ctx.getSystemService(AlarmManager::class.java).cancel(pending(ctx))

    fun post(ctx: Context) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CHANNEL, "Lembrete do aporte", NotificationManager.IMPORTANCE_DEFAULT).apply {
            description = "Uma vez por mês, no dia do aporte"
        })
        val month = months[ZonedDateTime.now().monthValue - 1]
        val open = PendingIntent.getActivity(
            ctx, 2,
            Intent(ctx, MainActivity::class.java)
                .putExtra(EXTRA_OPEN, true)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        // Sem valores na notificação: a tela bloqueada não mostra quanto vocês têm.
        val n = Notification.Builder(ctx, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_fundo)
            .setColor(0xFF2E7D6B.toInt())
            .setContentTitle("Hora do aporte de $month")
            .setContentText("Toque para registrar em um segundo.")
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        nm.notify(11, n)
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        when (intent.action) {
            Reminder.ACTION -> if (Reminder.enabled(ctx)) {
                // quem já aportou neste mês não recebe o lembrete (o outro recebe no celular dele)
                if (!Reminder.doneThisMonth(ctx)) Reminder.post(ctx)
                Reminder.schedule(ctx)
            }
            CurrencyAlert.ACTION -> if (CurrencyAlert.codes(ctx).isNotEmpty()) {
                // a consulta usa a internet: roda fora da tela, com o tempo extra que o Android dá ao receiver
                val done = goAsync()
                Thread {
                    try { CurrencyAlert.check(ctx) } catch (_: Exception) { } finally {
                        CurrencyAlert.schedule(ctx)
                        done.finish()
                    }
                }.start()
            }
            PartnerNews.ACTION -> if (PartnerNews.enabled(ctx)) {
                val done = goAsync()
                Thread {
                    try { PartnerNews.check(ctx) } catch (_: Exception) { } finally {
                        if (PartnerNews.enabled(ctx)) PartnerNews.schedule(ctx)
                        done.finish()
                    }
                }.start()
            }
            MonthlySummary.ACTION -> if (MonthlySummary.enabled(ctx)) {
                MonthlySummary.post(ctx)
                MonthlySummary.schedule(ctx)
            }
            Deadlines.ACTION -> Deadlines.check(ctx)
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> {
                if (Deadlines.hasAny(ctx)) Deadlines.schedule(ctx)
                if (Reminder.enabled(ctx)) Reminder.schedule(ctx)
                if (MonthlySummary.enabled(ctx)) MonthlySummary.schedule(ctx)
                if (CurrencyAlert.codes(ctx).isNotEmpty()) CurrencyAlert.schedule(ctx)
                if (PartnerNews.enabled(ctx)) PartnerNews.schedule(ctx)
            }
        }
    }
}
