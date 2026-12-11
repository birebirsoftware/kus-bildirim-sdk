import { Platform } from "react-native";
import * as Application from "expo-application";
import * as Notifications from "expo-notifications";
import { createEventQueue } from "./events";
import { createOneSignal } from "./onesignal";
import {
  eventsUrl,
  readKusData,
  subscriptionsUrl,
  writeKusData,
  type RecordEventsRequest,
  type ReportedEventType,
  type SubscriptionRequest,
  type SubscriptionResponse,
} from "./protocol";
import { createTagStore } from "./tags";
import type { ForegroundHandler, KusConfig, KusNotification, TagValue } from "./types";

export type { ForegroundHandler, KusConfig, KusNotification, TagValue } from "./types";
export { LogLevel } from "./onesignal";
export type {
  DeviceState,
  NotificationClickEvent,
  NotificationClickResult,
  NotificationReceivedEvent,
  NotificationWillDisplayEvent,
  OneSignalOptions,
  OpenedEvent,
  OSNotification,
} from "./onesignal";

// Kuş React Native SDK'sı.
// İşi: bildirim izni istemek, cihazın push adresini (token) almak ve Kuş'a kaydetmek,
// bildirime tıklanınca uygulamaya haber vermek, görüntülenme ve tıklamayı Kuş'a bildirmek.
//
// Token'ı expo-notifications alır: Android'de FCM token'ı, iOS'ta APNs token'ı (Firebase iOS SDK'sı gerekmez).
// Kuş, Android'e FCM üzerinden, iOS'a doğrudan Apple üzerinden gönderir.

type OpenedListener = (notification: KusNotification) => void;

let config: KusConfig | undefined;
let token: { platform: SubscriptionRequest["platform"]; value: string } | undefined;
/** undefined: bu oturumda değişmedi (sunucudaki eşleşme korunur), null: çıkış yapıldı. */
let externalId: string | null | undefined;
/** login'e verilen imza (kullanıcı doğrulaması açık uygulamada); externalId ile birlikte gönderilir. */
let externalIdAuth: string | undefined;
let subscriptionId: string | undefined;
/** Dinleyici eklenmeden önce (uygulama bildirime tıklanarak açılırken) gelen tıklama. */
let pendingOpened: KusNotification | undefined;
const openedListeners = new Set<OpenedListener>();
let started = false;
/**
 * Bu oturumda verilen açma/kapama kararı (OneSignal optIn/optOut). Karar verilmediyse undefined: sunucu cihazın son
 * durumunu korur, yani önceki oturumda kapatılmış cihaz kapalı kalır. README "Bildirimleri kapatma".
 */
let subscribedChoice: boolean | undefined;
/** setLanguage ile verilen dil; yoksa cihazın dili gönderilir. */
let language: string | undefined;
let foregroundHandler: ForegroundHandler | undefined;
/** presentNotification'ın gösterdiği yerel kopyalar; yeniden sorulmadan gösterilir. */
const presented = new Set<string>();

function log(message: string, error?: unknown) {
  if (__DEV__) console.warn(`[Kuş] ${message}`, error ?? "");
}

const tags = createTagStore(log);

const EVENT_REQUEST_TIMEOUT_MS = 15_000;

/** Görüntülenme ve tıklama olayları; panelde "gönderildi → görüntülendi → tıklandı" sayıları buradan gelir. */
const events = createEventQueue({ post: postEvents, getSubscriptionId: () => subscriptionId, log });

async function postEvents(body: RecordEventsRequest): Promise<number> {
  if (!config) throw new Error("Kus.initialize çağrılmadı");
  // Yanıt gelmeyen istek kuyruğu kilitlemesin
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), EVENT_REQUEST_TIMEOUT_MS);
  try {
    const response = await fetch(eventsUrl(config.apiUrl, config.appId), {
      method: "POST",
      headers: { authorization: `Bearer ${config.publicKey}`, "content-type": "application/json" },
      body: JSON.stringify(body),
      signal: controller.signal,
    });
    return response.status;
  } finally {
    clearTimeout(timeout);
  }
}

function track(type: ReportedEventType, notification: Notifications.Notification) {
  try {
    events.add(type, toKusNotification(notification).notificationId);
  } catch (error) {
    log("Olay okunamadı", error);
  }
}

/** Kuş ve sağlayıcıların koyduğu alanları ayıklayıp bildirimi tek biçime getirir. */
function toKusNotification(notification: Notifications.Notification): KusNotification {
  const { content, trigger } = notification.request;
  const push = trigger && "type" in trigger && trigger.type === "push" ? (trigger as Notifications.PushNotificationTrigger) : undefined;
  const { aps: _aps, ...raw }: Record<string, unknown> = {
    ...(push?.payload ?? {}), // iOS: APNs payload'unun tamamı
    ...(push?.remoteMessage?.data ?? {}), // Android: FCM data alanı
    ...(content.data ?? {}),
  };
  const { notificationId, url, data } = readKusData(raw);
  // Android'de uygulama kapalıyken sistem gösterdiği bildirimde başlık yalnızca FCM mesajında kalır
  const fcm = push?.remoteMessage?.notification;
  return { notificationId, title: content.title ?? fcm?.title ?? null, body: content.body ?? fcm?.body ?? null, url, data };
}

/** Uygulama açıkken gelen bildirim gösterilsin mi. */
async function shouldShow(notification: Notifications.Notification): Promise<boolean> {
  if (presented.delete(notification.request.identifier)) return true;
  const fallback = config?.showInForeground !== false;
  if (!foregroundHandler) return fallback;
  try {
    return await foregroundHandler(toKusNotification(notification));
  } catch (error) {
    log("Ön plan karar fonksiyonu hata verdi; varsayılan uygulandı", error);
    return fallback;
  }
}

function handleResponse(response: Notifications.NotificationResponse | null) {
  if (!response || response.actionIdentifier !== Notifications.DEFAULT_ACTION_IDENTIFIER) return;
  track("clicked", response.notification);
  const notification = toKusNotification(response.notification);
  if (openedListeners.size === 0) pendingOpened = notification;
  for (const listener of openedListeners) listener(notification);
}

async function apnsEnvironment(): Promise<NonNullable<SubscriptionRequest["environment"]>> {
  try {
    const environment = await Application.getIosPushNotificationServiceEnvironmentAsync();
    if (environment) return environment === "development" ? "sandbox" : "production";
  } catch (error) {
    log("APNs ortamı okunamadı", error);
  }
  // Simülatörde ve bazı geliştirme kurulumlarında bilgi gelmez
  return __DEV__ ? "sandbox" : "production";
}

function deviceInfo() {
  let locale: string | undefined;
  let timezone: string | undefined;
  try {
    const options = Intl.DateTimeFormat().resolvedOptions();
    locale = options.locale;
    timezone = options.timeZone;
  } catch {
    // Intl olmayan ortamlarda boş kalır
  }
  return {
    language: language ?? locale,
    timezone,
    appVersion: Application.nativeApplicationVersion ?? undefined,
    osVersion: String(Platform.Version),
  };
}

/**
 * Cihazı Kuş'a kaydeder. Aynı token ikinci kez gelirse sunucu kaydı günceller.
 * Kayıtlar sırayla gider: login ardından logout, sunucuya ters sırada ulaşıp kullanıcıyı bağlı bırakmasın.
 */
let registration = Promise.resolve();
function register(): Promise<void> {
  registration = registration.then(sendRegistration);
  return registration;
}

async function sendRegistration(): Promise<void> {
  if (!config || !token) return;
  const environment = token.platform === "ios" ? await apnsEnvironment() : undefined;
  const sentTags = tags.take();
  const body: SubscriptionRequest = {
    platform: token.platform,
    token: token.value,
    environment,
    ...(externalId === undefined ? {} : { externalId }),
    ...(externalId && externalIdAuth ? { externalIdAuth } : {}),
    ...(sentTags ? { tags: sentTags } : {}),
    // Verilmezse sunucu cihazın son durumunu korur (kapatılmışsa kapalı kalır); optIn açıkça true gönderir
    ...(subscribedChoice === undefined ? {} : { subscribed: subscribedChoice }),
    ...deviceInfo(),
  };
  try {
    const response = await fetch(subscriptionsUrl(config.apiUrl, config.appId), {
      method: "POST",
      headers: { authorization: `Bearer ${config.publicKey}`, "content-type": "application/json" },
      body: JSON.stringify(body),
    });
    if (!response.ok) {
      // Sunucu hatasında etiketler sonraki kayıtta tekrar gider; reddedilenler (4xx) her kaydı düşürmesin diye atılır
      if (sentTags && response.status >= 500) tags.restore(sentTags);
      log(`Kayıt başarısız: HTTP ${response.status}`, await response.text().catch(() => ""));
      return;
    }
    subscriptionId = ((await response.json()) as SubscriptionResponse).id;
    // Kayıt bitmeden gelen olaylar (bildirime tıklanarak açılış gibi) şimdi gönderilebilir
    void events.flush();
    // Bir isteğe sığmayan etiketler
    if (tags.hasPending) void register();
  } catch (error) {
    if (sentTags) tags.restore(sentTags);
    log("Kuş'a ulaşılamadı", error);
  }
}

async function refreshToken(): Promise<void> {
  const permission = await Notifications.getPermissionsAsync();
  if (!permission.granted) return;
  try {
    const device = await Notifications.getDevicePushTokenAsync();
    if (device.type !== "ios" && device.type !== "android") return;
    token = { platform: device.type, value: String(device.data) };
  } catch (error) {
    log("Push token alınamadı (iOS simülatörü/Android emülatörü Google Play'siz olabilir)", error);
    return;
  }
  await register();
}

export const Kus = {
  /** Uygulama açılışında bir kez çağrılır. İzin daha önce verildiyse cihazı sessizce kaydeder. */
  initialize(options: KusConfig): void {
    config = options;
    if (started) return;
    started = true;

    // Uygulama açıkken gelen bildirim; gösterilmeyen görüntülenmiş sayılmaz.
    // Arka planda gösterileni sistem gösterir ve JS çalışmaz (README: "Olay takibi").
    Notifications.setNotificationHandler({
      handleNotification: async (notification) => {
        const show = await shouldShow(notification);
        if (show) track("displayed", notification);
        return { shouldShowBanner: show, shouldShowList: show, shouldPlaySound: show, shouldSetBadge: false };
      },
    });
    if (Platform.OS === "android") {
      // Android 13+'ta izin penceresi, en az bir kanal varken açılabiliyor
      void Notifications.setNotificationChannelAsync("default", {
        name: "Bildirimler",
        importance: Notifications.AndroidImportance.HIGH,
      });
    }

    Notifications.addPushTokenListener((device) => {
      if (device.type !== "ios" && device.type !== "android") return;
      token = { platform: device.type, value: String(device.data) };
      void register();
    });
    Notifications.addNotificationResponseReceivedListener(handleResponse);
    // Uygulama kapalıyken bildirime tıklanıp açıldıysa
    handleResponse(Notifications.getLastNotificationResponse());

    void refreshToken();
  },

  /** Bildirim izninin durumu; `canAskAgain` false ise izin penceresi artık açılmaz (kullanıcı Ayarlar'dan açar). */
  async getPermission(): Promise<{ granted: boolean; canAskAgain: boolean }> {
    const { granted, canAskAgain } = await Notifications.getPermissionsAsync();
    return { granted, canAskAgain };
  },

  /** İzin penceresini gösterir. Kullanıcı izin verirse cihazı kaydeder ve true döner. */
  async requestPermission(): Promise<boolean> {
    const current = await Notifications.getPermissionsAsync();
    const result = current.granted || !current.canAskAgain ? current : await Notifications.requestPermissionsAsync();
    if (result.granted) await refreshToken();
    return result.granted;
  },

  /**
   * Cihazı kendi sisteminizdeki kullanıcıya bağlar; o kullanıcıya externalIds ile bildirim gönderilir. Panelde kullanıcı
   * doğrulaması açıksa `authHash` zorunludur: sunucunuzun ürettiği `HMAC-SHA256(kimlik anahtarı, id)` (hex). Verilmezse
   * cihaz kaydolur ama kullanıcıya bağlanmaz.
   */
  async login(id: string, authHash?: string): Promise<void> {
    externalId = id;
    externalIdAuth = authHash;
    await register();
  },

  /** Kullanıcı çıkış yaptığında cihazın kullanıcıyla bağını koparır. */
  async logout(): Promise<void> {
    externalId = null;
    externalIdAuth = undefined;
    await register();
  },

  /** Bildirime tıklanınca çağrılır. Dönen fonksiyon dinlemeyi bırakır. */
  addOpenedListener(listener: OpenedListener): () => void {
    openedListeners.add(listener);
    if (pendingOpened) {
      listener(pendingOpened);
      pendingOpened = undefined;
    }
    return () => openedListeners.delete(listener);
  },

  /**
   * Uygulama açıkken gelen her bildirim için gösterilip gösterilmeyeceğini sorar (3 sn içinde karar verilmezse gösterilir).
   * `undefined` varsayılana (`showInForeground`) döner.
   */
  setForegroundHandler(handler: ForegroundHandler | undefined): void {
    foregroundHandler = handler;
  },

  /** Bildirimi şimdi gösterir (ön planda gizlenen bildirimi sonradan göstermek için). Tıklanınca aynı bildirim gibi işlenir. */
  async presentNotification(notification: KusNotification): Promise<void> {
    const identifier = `kus-${Date.now()}-${Math.random().toString(36).slice(2)}`;
    presented.add(identifier);
    try {
      await Notifications.scheduleNotificationAsync({
        identifier,
        content: { title: notification.title, body: notification.body, data: writeKusData(notification) },
        trigger: null,
      });
    } catch (error) {
      presented.delete(identifier);
      log("Bildirim gösterilemedi", error);
    }
  },

  /** Bildirim merkezindeki bildirimleri siler ve uygulama simgesindeki sayıyı sıfırlar. */
  async clearNotifications(): Promise<void> {
    try {
      await Notifications.dismissAllNotificationsAsync();
      await Notifications.setBadgeCountAsync(0);
    } catch (error) {
      log("Bildirimler temizlenemedi", error);
    }
  },

  /** Cihaza etiket ekler (OneSignal addTag); bildirimler etikete göre hedeflenebilir. */
  async addTag(key: string, value: TagValue): Promise<void> {
    tags.add({ [key]: value });
    await register();
  },

  /** Birden çok etiket ekler veya günceller; boş metin anahtarı siler. */
  async addTags(values: Record<string, TagValue>): Promise<void> {
    tags.add(values);
    await register();
  },

  async removeTag(key: string): Promise<void> {
    tags.remove([key]);
    await register();
  },

  async removeTags(keys: string[]): Promise<void> {
    tags.remove(keys);
    await register();
  },

  /** Bu oturumda SDK ile eklenen etiketler. Kalıcı değildir; sunucudaki etiketleri okumaz. */
  getTags(): Record<string, string> {
    return tags.get();
  },

  /** Kullanıcı bildirimleri uygulama içinden kapatır: cihaz kayıtlı kalır ama bildirim gönderilmez. */
  async optOut(): Promise<void> {
    subscribedChoice = false;
    await register();
  },

  /** optOut'u geri alır. İzin yoksa izin istemez; bunun için requestPermission çağrılır. */
  async optIn(): Promise<void> {
    subscribedChoice = true;
    await register();
  },

  /** Bu oturumda optOut çağrıldıysa true. Önceki oturumların kararı sunucudadır, burada görünmez. */
  isOptedOut(): boolean {
    return subscribedChoice === false;
  },

  /** Cihazın dili yerine kullanılacak dil (ISO 639-1, örn. "tr"); çok dilli bildirimlerde içerik buna göre seçilir. */
  async setLanguage(code: string): Promise<void> {
    language = code;
    await register();
  },

  /** Kuş'taki abonelik id'si; panelde veya API'de tek cihaza göndermek için. */
  getSubscriptionId(): string | undefined {
    return subscriptionId;
  },

  getPushToken(): string | undefined {
    return token?.value;
  },
};

/**
 * react-native-onesignal (v5; v4'ün sık kullanılan çağrılarıyla) yerine geçen katman: `import { OneSignal } from "@birebirsoft/kus-react-native"`.
 * README: "OneSignal'dan geçiş".
 */
export const OneSignal = createOneSignal(Kus, { warn: (message) => log(message) });

export default Kus;
