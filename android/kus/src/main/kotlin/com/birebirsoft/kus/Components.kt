package com.birebirsoft.kus

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

// Manifest'te tanımlı Android bileşenleri. İşi Core yapar; bunlar yalnızca sistemin giriş noktalarıdır.

/** FCM token'ı ve mesajları. Uygulamanın kendi servisi varsa o, `Kus.handleMessage` / `Kus.handleNewToken` çağırır. */
class KusMessagingService : FirebaseMessagingService() {
    override fun onNewToken(token: String) = Kus.handleNewToken(applicationContext, token)

    override fun onMessageReceived(message: RemoteMessage) {
        Kus.handleMessage(applicationContext, message)
    }
}

/**
 * SDK'nın gösterdiği bildirime tıklama. Görünmez etkinlik: tıklamayı işler, adresi veya uygulamayı açar, kapanır.
 * Android 12+ bildirimden servis/alıcı üzerinden etkinlik açmayı yasakladığı için tıklama bir etkinliğe gelir.
 */
class KusOpenActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) handle(intent)
        finish()
    }

    private fun handle(intent: Intent?) {
        val notification = Display.fromExtras(intent?.extras) ?: return
        Kus.core(this).onOpened(this, notification, intent?.getStringExtra(Display.EXTRA_ACTION_ID))
    }
}

/** Kullanıcı SDK'nın gösterdiği bildirimi kaydırıp sildi. */
class KusDismissReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // Soğuk başlatılan süreç olay kaydedilmeden kapanmasın
        val pending = goAsync()
        Kus.core(context).onDismissed(intent.getStringExtra(Display.EXTRA_NOTIFICATION_ID)) { pending.finish() }
    }
}

/** Android 13+ bildirim izni penceresi. İzin bir etkinlik ister; SDK'yı çağıran kodun etkinliği olmayabilir. */
class KusPermissionActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT < 33) return finishWithResult()
        // Döndürmede yeniden sorulmaz; sonuç onRequestPermissionsResult'a gelir
        if (savedInstanceState == null) requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), REQUEST)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        finishWithResult()
    }

    private fun finishWithResult() {
        Kus.core(this).onPermissionResult()
        finish()
    }

    private companion object {
        const val REQUEST = 4201
    }
}
