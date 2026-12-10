package br.pessoal.fundo_casal

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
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
    /** Atalho do ícone que abriu o app ("aporte" ou "moeda"), até o app mostrar a tela dele. */
    @Volatile private var pendingShortcut: String? = null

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
                        Reminder.setDone(this, call.argument<String>("feito"))
                        when {
                            !on -> { Reminder.set(this, false, day); result.success(false) }
                            notifGranted() -> { Reminder.set(this, true, day); result.success(true) }
                            Reminder.asked(this) -> { Reminder.set(this, true, day); result.success(false) }
                            else -> askNotif(result) { Reminder.set(this, true, day) }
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
                    "openedFromShortcut" -> {
                        val v = pendingShortcut
                        pendingShortcut = null
                        result.success(v)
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
        if (shortcut == "aporte" || shortcut == "moeda") {
            pendingShortcut = shortcut
            i?.removeExtra("atalho")
        }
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
