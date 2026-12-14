package com.birebirsoft.kus.reactnative

import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.birebirsoft.kus.Kus
import com.birebirsoft.kus.KusClickListener
import com.birebirsoft.kus.KusForegroundEvent
import com.birebirsoft.kus.KusForegroundListener
import com.birebirsoft.kus.KusNotification
import com.birebirsoft.kus.KusPermissionObserver
import com.birebirsoft.kus.KusSubscriptionObserver
import com.birebirsoft.kus.KusSubscriptionState
import com.facebook.react.bridge.Arguments
import com.facebook.react.bridge.BaseActivityEventListener
import com.facebook.react.bridge.LifecycleEventListener
import com.facebook.react.bridge.Promise
import com.facebook.react.bridge.ReactApplicationContext
import com.facebook.react.bridge.ReadableArray
import com.facebook.react.bridge.ReadableMap
import com.facebook.react.bridge.WritableMap
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

/** JS'ten (src/NativeKusBildirim.ts) Kuş Android SDK'sına köprü. İş SDK'dadır; burası yalnızca tür çevirir. */
class KusBildirimModule(private val context: ReactApplicationContext) : NativeKusBildirimSpec(context), LifecycleEventListener {
    private val main = Handler(Looper.getMainLooper())
    /** JS'in kararını bekleyen ön plan bildirimleri; SDK süre dolunca atar, kopya da o zaman silinir. */
    private val foregroundEvents = ConcurrentHashMap<String, KusForegroundEvent>()

    private val clickListener = KusClickListener { event ->
        emitOnClick(
            Arguments.createMap().apply {
                putMap("notification", event.notification.toMap())
                putString("actionId", event.actionId)
                putString("url", event.url)
            },
        )
    }

    private val foregroundListener = KusForegroundListener { event ->
        event.preventDefault()
        val id = UUID.randomUUID().toString()
        foregroundEvents[id] = event
        main.postDelayed({ foregroundEvents.remove(id) }, KusForegroundEvent.FOREGROUND_DECISION_MS)
        emitOnForegroundWillDisplay(
            Arguments.createMap().apply {
                putString("id", id)
                putMap("notification", event.notification.toMap())
            },
        )
    }

    private val permissionObserver = KusPermissionObserver { granted ->
        emitOnPermissionChange(Arguments.createMap().apply { putBoolean("granted", granted) })
    }

    private val subscriptionObserver = KusSubscriptionObserver { previous, current ->
        emitOnSubscriptionChange(
            Arguments.createMap().apply {
                putMap("previous", previous.toMap())
                putMap("current", current.toMap())
            },
        )
    }

    /** ReactActivity.onNewIntent React örneği varken super'i çağırmaz; SDK'nın kendi dinleyicisine intent gelmez. */
    private val intentListener = object : BaseActivityEventListener() {
        override fun onNewIntent(intent: Intent) {
            main.post { Kus.handleIntent(context, intent) }
        }
    }

    init {
        Kus.addPermissionObserver(permissionObserver)
        Kus.addSubscriptionObserver(subscriptionObserver)
        context.addLifecycleEventListener(this)
        context.addActivityEventListener(intentListener)
        attachActivity()
    }

    /** SDK etkinlikten sonra başladı: bildirime tıklanarak açılışın intent'ini SDK'ya verir. */
    private fun attachActivity() {
        val activity = context.currentActivity ?: return
        main.post { Kus.attachActivity(activity) }
    }

    override fun onHostResume() = attachActivity()

    override fun onHostPause() = Unit

    override fun onHostDestroy() = Unit

    override fun invalidate() {
        // Yeniden yüklemede (geliştirme) eski modülün dinleyicileri kalmasın
        Kus.removeClickListener(clickListener)
        Kus.removeForegroundListener(foregroundListener)
        Kus.removePermissionObserver(permissionObserver)
        Kus.removeSubscriptionObserver(subscriptionObserver)
        context.removeLifecycleEventListener(this)
        context.removeActivityEventListener(intentListener)
        super.invalidate()
    }

    override fun initialize(appId: String, publicKey: String, apiUrl: String) {
        Kus.initialize(context, appId, publicKey, apiUrl)
        attachActivity()
    }

    override fun setConsentRequired(required: Boolean) {
        Kus.consentRequired = required
    }

    override fun setConsentGiven(given: Boolean) {
        Kus.consentGiven = given
    }

    /** Log ölçeği (0 hiçbiri … 6 ayrıntılı) Android günlük seviyesine. */
    override fun setLogLevel(level: Double) {
        Kus.logLevel = when (level.toInt()) {
            0 -> Int.MAX_VALUE
            1, 2 -> Log.ERROR
            3 -> Log.WARN
            4 -> Log.INFO
            5 -> Log.DEBUG
            else -> Log.VERBOSE
        }
    }

    override fun login(externalId: String, authHash: String?) = Kus.login(externalId, authHash)

    override fun logout() = Kus.logout()

    override fun getExternalId(promise: Promise) = promise.resolve(Kus.externalId)

    override fun setLanguage(language: String) = Kus.setLanguage(language)

    override fun addTags(tags: ReadableMap) = Kus.addTags(tags.toHashMap())

    override fun removeTags(keys: ReadableArray) = Kus.removeTags(keys.toArrayList().mapNotNull { it as? String })

    override fun getTags(promise: Promise) {
        promise.resolve(Arguments.createMap().apply { Kus.getTags().forEach { (key, value) -> putString(key, value) } })
    }

    override fun getSubscriptionId(promise: Promise) = promise.resolve(Kus.subscriptionId)

    override fun getPushToken(promise: Promise) = promise.resolve(Kus.pushToken)

    override fun getOptedIn(promise: Promise) = promise.resolve(Kus.optedIn)

    override fun optIn() = Kus.optIn()

    override fun optOut() = Kus.optOut()

    override fun hasPermission(promise: Promise) = promise.resolve(Kus.hasPermission)

    override fun canRequestPermission(promise: Promise) = promise.resolve(Kus.canRequestPermission)

    /** iOS ölçeği: 2 izinli, 0 sorulabilir, 1 reddedildi. */
    override fun permissionNative(promise: Promise) =
        promise.resolve(if (Kus.hasPermission) 2 else if (Kus.canRequestPermission) 0 else 1)

    override fun requestPermission(fallbackToSettings: Boolean, promise: Promise) =
        Kus.requestPermission(fallbackToSettings) { promise.resolve(it) }

    /** Yalnızca iOS'ta var. */
    override fun registerForProvisionalAuthorization(promise: Promise) = promise.resolve(false)

    override fun clearAll() = Kus.clearAll()

    override fun removeNotification(androidNotificationId: Double) = Kus.removeNotification(androidNotificationId.toInt())

    override fun removeGroupedNotifications(group: String) = Kus.removeGroupedNotifications(group)

    // Live Activity yalnızca iOS'ta var; JS tarafı Android'de bunları çağırmaz (src/live-activities.ts)
    override fun liveActivityEnter(activityId: String, token: String) = Unit

    override fun liveActivityExit(activityId: String) = Unit

    override fun liveActivitySetPushToStartToken(activityType: String, token: String) = Unit

    override fun liveActivityRemovePushToStartToken(activityType: String) = Unit

    override fun liveActivitySetupDefault(enablePushToStart: Boolean, enablePushToUpdate: Boolean) = Unit

    override fun liveActivityStartDefault(activityId: String, attributes: ReadableMap, content: ReadableMap) = Unit

    override fun startClickEvents() = Kus.addClickListener(clickListener)

    override fun setForegroundHandling(enabled: Boolean) {
        if (enabled) Kus.addForegroundListener(foregroundListener) else Kus.removeForegroundListener(foregroundListener)
    }

    override fun displayNotification(eventId: String) {
        foregroundEvents.remove(eventId)?.display()
    }

    private fun KusNotification.toMap(): WritableMap = Arguments.createMap().apply {
        putString("notificationId", notificationId)
        putString("title", title)
        putString("subtitle", null)
        putString("body", body)
        putString("url", url)
        putString("imageUrl", imageUrl)
        putMap("data", Arguments.createMap().apply { data.forEach { (key, value) -> putString(key, value) } })
        putMap("rawPayload", Arguments.createMap().apply { rawPayload.forEach { (key, value) -> putString(key, value) } })
        putInt("androidNotificationId", androidNotificationId)
    }

    private fun KusSubscriptionState.toMap(): WritableMap = Arguments.createMap().apply {
        putString("id", id)
        putString("token", token)
        putBoolean("optedIn", optedIn)
    }

    companion object {
        const val NAME = "KusBildirim"
    }
}
