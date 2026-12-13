package br.pessoal.fundo_casal

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Parcelable
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Ponte entre o app (Flutter) e o Android: lembrete mensal e atualização do APK.
 * FlutterFragmentActivity é exigida pelo desbloqueio com a senha do celular (local_auth).
 */
class MainActivity : FlutterFragmentActivity() {
    private val notifReq = 5021
    private var notifThen: (() -> Unit)? = null
    private var notifResult: MethodChannel.Result? = null
    /** Atalho do ícone que abriu o app ("aporte", "moeda" ou "conversor"), até o app mostrar a tela dele. */
    @Volatile private var pendingShortcut: String? = null
    /** Extrato compartilhado com o app, até o app (já desbloqueado) abrir a importação. */
    @Volatile private var pendingFile: Uri? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        consumeIntent(intent)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fundo/native").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    // --- lembrete mensal ---
                    "setReminder" -> {
                        val on = call.argument<Boolean>("on") == true
                        val day = call.argument<Int>("day") ?: 5
                        val dates = call.argument<List<String>>("datas") ?: emptyList()
                        Reminder.setDone(this, call.argument<String>("feito"))
                        when {
                            !on -> { Reminder.set(this, false, day, dates); result.success(false) }
                            notifGranted() -> { Reminder.set(this, true, day, dates); result.success(true) }
                            Reminder.asked(this) -> { Reminder.set(this, true, day, dates); result.success(false) }
                            else -> askNotif(result) { Reminder.set(this, true, day, dates) }
                        }
                    }
                    // --- resumo do mês (dia 1) ---
                    "setSummary" -> {
                        val on = call.argument<Boolean>("on") == true
                        when {
                            !on -> { MonthlySummary.set(this, false); result.success(false) }
                            notifGranted() || Reminder.asked(this) -> { MonthlySummary.set(this, true); result.success(notifGranted()) }
                            else -> askNotif(result) { MonthlySummary.set(this, true) }
                        }
                    }
                    "openedFromSummary" -> {
                        val v = MonthlySummary.pendingOpen
                        MonthlySummary.pendingOpen = false
                        result.success(v)
                    }
                    // --- aviso de moeda abaixo da média ---
                    "setCurrencyAlerts" -> {
                        val codes = call.argument<List<String>>("codes") ?: emptyList()
                        val api = call.argument<String>("api")!!
                        when {
                            codes.isEmpty() || notifGranted() || Reminder.asked(this) -> { CurrencyAlert.set(this, codes, api); result.success(notifGranted()) }
                            else -> askNotif(result) { CurrencyAlert.set(this, codes, api) }
                        }
                    }
                    // --- prazos de cancelamento grátis (compras da viagem) ---
                    "setDeadlines" -> {
                        val list = call.argument<List<Map<String, Any?>>>("lista") ?: emptyList()
                        Deadlines.set(this, list)
                        result.success(notifGranted())
                    }
                    // --- widget da tela inicial: nome, data da ida e % da meta (sem valores) ---
                    "setWidget" -> {
                        @Suppress("UNCHECKED_CAST")
                        HomeWidget.set(this, (call.arguments as? Map<String, Any?>) ?: emptyMap())
                        result.success(true)
                    }
                    "openedFromShortcut" -> {
                        val v = pendingShortcut
                        pendingShortcut = null
                        result.success(v)
                    }
                    "openedWithFile" -> {
                        val uri = pendingFile
                        pendingFile = null
                        if (uri == null) result.success(null) else background(result) { readShared(uri) }
                    }
                    "openedFromReminder" -> {
                        val v = Reminder.pendingOpen
                        Reminder.pendingOpen = false
                        result.success(v)
                    }

                    // --- atualizações (GitHub) ---
                    "appInfo" -> result.success(mapOf("version" to Updater.versionName(this), "abi" to Updater.abi()))
                    "checkUpdate" -> {
                        val repo = call.argument<String>("repo")!!
                        background(result) { Updater.latest(repo) }
                    }
                    "downloadUpdate" -> {
                        val url = call.argument<String>("url")!!
                        background(result) { Updater.download(this, url) }
                    }
                    "installUpdate" -> {
                        val path = call.argument<String>("path")!!
                        if (!Updater.canInstall(this)) result.success("needPermission")
                        else { Updater.install(this, path); result.success("installing") }
                    }
                    "openInstallPermission" -> { Updater.openInstallPermission(this); result.success(true) }
                    // --- avisos do casal: aportes da outra pessoa e carinhos (sem valores) ---
                    "setPartnerNews" -> {
                        val url = call.argument<String>("url")
                        when {
                            url == null || notifGranted() || Reminder.asked(this) -> { PartnerNews.set(this, url); result.success(notifGranted()) }
                            else -> askNotif(result) { PartnerNews.set(this, url) }
                        }
                    }
                    // --- link de um desejo da lista: abre no navegador (só http/https) ---
                    "openUrl" -> {
                        val uri = Uri.parse(call.argument<String>("url") ?: "")
                        if (uri.scheme == "https" || uri.scheme == "http") {
                            startActivity(Intent(Intent.ACTION_VIEW, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                            result.success(true)
                        } else result.success(false)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("erro", e.message, null)
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        consumeIntent(intent)
    }

    private fun consumeIntent(i: Intent?) {
        if (i?.getBooleanExtra(MonthlySummary.EXTRA_OPEN, false) == true) {
            MonthlySummary.pendingOpen = true
            i.removeExtra(MonthlySummary.EXTRA_OPEN)
        }
        if (i?.getBooleanExtra(Reminder.EXTRA_OPEN, false) == true) {
            Reminder.pendingOpen = true
            i.removeExtra(Reminder.EXTRA_OPEN)
        }
        val shortcut = i?.getStringExtra("atalho")
        if (shortcut == "aporte" || shortcut == "moeda" || shortcut == "conversor") {
            pendingShortcut = shortcut
            i?.removeExtra("atalho")
        }
        // arquivo compartilhado (Compartilhar) ou aberto pelos arquivos do celular (Abrir com)
        val uri = when {
            i == null -> null
            i.action == Intent.ACTION_SEND -> streamOf(i)
            i.action == Intent.ACTION_VIEW -> i.data
            else -> null
        }
        if (uri != null) {
            pendingFile = uri
            i?.action = Intent.ACTION_MAIN // não abre de novo se a tela for recriada
        }
    }

    @Suppress("DEPRECATION")
    private fun streamOf(i: Intent): Uri? =
        (if (Build.VERSION.SDK_INT >= 33) i.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java) else i.getParcelableExtra<Parcelable>(Intent.EXTRA_STREAM) as? Uri)
            ?: i.clipData?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.uri

    /** Nome e conteúdo do arquivo compartilhado (até 10 MB; um extrato tem bem menos). */
    private fun readShared(uri: Uri): Map<String, Any> {
        var name = uri.lastPathSegment ?: "extrato"
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst() && !c.isNull(0)) name = c.getString(0)
        }
        val bytes = contentResolver.openInputStream(uri)?.use { input ->
            val out = java.io.ByteArrayOutputStream()
            val buf = ByteArray(64 * 1024)
            while (true) {
                val n = input.read(buf)
                if (n < 0) break
                out.write(buf, 0, n)
                if (out.size() > 10 * 1024 * 1024) throw IllegalStateException("Arquivo grande demais para um extrato")
            }
            out.toByteArray()
        } ?: throw IllegalStateException("Não consegui abrir o arquivo")
        return mapOf("nome" to name, "bytes" to bytes)
    }

    /** Roda fora da tela principal (internet) e devolve o resultado ao app. */
    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        Thread {
            try {
                val r = work()
                runOnUiThread { result.success(r) }
            } catch (e: Exception) {
                runOnUiThread { result.error("rede", e.message, null) }
            }
        }.start()
    }

    private fun notifGranted() = Build.VERSION.SDK_INT < 33 ||
        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    private fun askNotif(result: MethodChannel.Result, then: () -> Unit) {
        Reminder.markAsked(this)
        notifResult = result
        notifThen = then
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), notifReq)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == notifReq) {
            val ok = notifGranted()
            notifThen?.invoke()
            notifThen = null
            notifResult?.success(ok); notifResult = null
        }
    }
}
