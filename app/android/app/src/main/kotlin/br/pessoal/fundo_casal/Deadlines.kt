package br.pessoal.fundo_casal

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.ZonedDateTime
import java.time.temporal.ChronoUnit

/**
 * Prazos da viagem, avisados às 10h:
 *  - cancelamento grátis de uma compra (3 dias antes);
 *  - tarefa do checklist (3 dias antes);
 *  - dia de comprar moeda do plano de câmbio (no próprio dia);
 *  - vencimento de um investimento meu, como CDB ou LCI (7 dias antes);
 *  - datas do casal: aniversário da outra pessoa e de namoro (3 semanas antes, para dar tempo de guardar).
 * O app manda a lista (tipo, id, data, descrição) sempre que os dados mudam. Nenhum valor vai para a notificação,
 * e a tela bloqueada só mostra o tipo do aviso (a descrição aparece com o celular desbloqueado).
 */
object Deadlines {
    const val ACTION = "br.pessoal.fundo_casal.PRAZO_CANCELAMENTO"
    private const val CHANNEL = "prazo_cancelamento"

    /** Quantos dias antes avisar, a faixa de ids da notificação e o título da tela bloqueada. */
    private enum class Kind(val daysBefore: Long, val idBase: Int, val publicTitle: String) {
        CANCELAR(3, 100, "Prazo de cancelamento"),
        TAREFA(3, 20000, "Checklist da viagem"),
        CAMBIO(0, 30000, "Plano de câmbio"),
        VENCIMENTO(7, 40000, "Vencimento de investimento"),
        DATA(21, 50000, "Data do casal");

        companion object {
            fun of(s: String?) = when (s) {
                "tarefa" -> TAREFA
                "cambio" -> CAMBIO
                "vencimento" -> VENCIMENTO
                "data" -> DATA
                else -> CANCELAR
            }
        }
    }

    private data class Item(val kind: Kind, val id: Int, val date: LocalDate, val label: String) {
        // o cancelamento mantém a chave antiga, para não repetir avisos já dados antes desta versão
        val key get() = if (kind == Kind.CANCELAR) "$id:$date" else "${kind.name.lowercase()}:$id:$date"
    }

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("prazos", Context.MODE_PRIVATE)

    private fun items(ctx: Context): List<Item> = try {
        val a = JSONArray(prefs(ctx).getString("lista", "[]"))
        (0 until a.length()).map { a.getJSONObject(it) }.map {
            val kind = Kind.of(it.optString("tipo"))
            Item(kind, it.getInt("id"), LocalDate.parse(it.getString("data")), it.optString("nome").ifBlank { kind.publicTitle })
        }
    } catch (_: Exception) {
        emptyList()
    }

    fun hasAny(ctx: Context) = items(ctx).isNotEmpty()

    fun set(ctx: Context, list: List<Map<String, Any?>>) {
        val a = JSONArray()
        for (m in list) {
            val id = (m["id"] as? Number)?.toInt() ?: continue
            val date = m["data"] as? String ?: continue
            a.put(
                JSONObject().put("id", id).put("data", date)
                    .put("nome", ((m["nome"] as? String) ?: "").take(80))
                    .put("tipo", (m["tipo"] as? String) ?: "cancelar"),
            )
        }
        prefs(ctx).edit().putString("lista", a.toString()).apply()
        schedule(ctx)
    }

    private fun notified(ctx: Context): MutableSet<String> = prefs(ctx).getStringSet("avisados", emptySet())!!.toMutableSet()

    /** Quando avisar: N dias antes às 10h, ou o próximo 10h se isso já passou. Null se o prazo já acabou. */
    private fun whenToNotify(it: Item, now: ZonedDateTime): ZonedDateTime? {
        var t = it.date.minusDays(it.kind.daysBefore).atTime(10, 0).atZone(now.zone)
        if (t.isBefore(now)) {
            t = now.toLocalDate().atTime(10, 0).atZone(now.zone)
            if (!t.isAfter(now)) t = t.plusDays(1)
        }
        return if (t.toLocalDate().isAfter(it.date)) null else t
    }

    private fun pending(ctx: Context) = PendingIntent.getBroadcast(
        ctx, 7, Intent(ctx, ReminderReceiver::class.java).setAction(ACTION),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    fun schedule(ctx: Context) {
        val now = ZonedDateTime.now()
        val done = notified(ctx)
        val next = items(ctx).filter { it.key !in done }.mapNotNull { whenToNotify(it, now) }.minOrNull()
        val am = ctx.getSystemService(AlarmManager::class.java)
        if (next == null) am.cancel(pending(ctx))
        else am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.toInstant().toEpochMilli(), pending(ctx))
    }

    /** O alarme tocou: avisa cada prazo que entrou na janela dele (uma vez só) e agenda o próximo. */
    fun check(ctx: Context) {
        val today = LocalDate.now()
        val done = notified(ctx)
        val list = items(ctx)
        for (it in list) {
            if (it.key in done) continue
            val days = ChronoUnit.DAYS.between(today, it.date)
            if (days in 0..it.kind.daysBefore) {
                post(ctx, it, days)
                done.add(it.key)
            }
        }
        val keys = list.map { it.key }.toSet()
        prefs(ctx).edit().putStringSet("avisados", done.filter { it in keys }.toSet()).apply()
        schedule(ctx)
    }

    private fun post(ctx: Context, it: Item, days: Long) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CHANNEL, "Prazos e vencimentos", NotificationManager.IMPORTANCE_DEFAULT).apply {
            description = "Cancelamento grátis, tarefas do checklist, o dia de comprar moeda, o vencimento dos investimentos e as datas do casal"
        })
        val open = PendingIntent.getActivity(
            ctx, 8,
            Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val whenText = when (days) {
            0L -> "hoje"
            1L -> "amanhã"
            else -> "em $days dias"
        }
        val (title, text) = when (it.kind) {
            Kind.CANCELAR -> "Cancelamento grátis termina $whenText" to "${it.label}: decidam se vão manter."
            Kind.TAREFA -> "Checklist da viagem: prazo $whenText" to it.label
            Kind.CAMBIO -> "Dia de comprar moeda" to "${it.label}. Abra o app para ver quanto."
            Kind.VENCIMENTO -> "Investimento vence $whenText" to "${it.label}: o dinheiro volta para a conta. Decidam para onde ele vai."
            Kind.DATA -> "${it.label} $whenText" to "Que tal já ir guardando para comemorar? O app ajuda com uma meta."
        }
        fun builder() = Notification.Builder(ctx, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_fundo)
            .setColor(0xFF2E7D6B.toInt())
            .setContentIntent(open)
            .setAutoCancel(true)
        val public = builder().setContentTitle(it.kind.publicTitle).setContentText("Abra o app para ver.").build()
        val n = builder()
            .setContentTitle(title)
            .setContentText(text)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(public)
            .build()
        val id = when (it.kind) {
            Kind.CAMBIO -> it.kind.idBase + ((it.id % 500) * 12 + it.date.monthValue - 1) % 10000
            else -> it.kind.idBase + it.id % 10000
        }
        nm.notify(id, n)
    }
}
