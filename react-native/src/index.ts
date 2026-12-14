import { Platform, type EventSubscription } from "react-native";
import NativeKus, { type NativeNotification } from "./NativeKusBildirim";
import { createLiveActivities } from "./live-activities";
import { createOneSignal } from "./onesignal";
import type { KusApi, KusClickEvent, KusForegroundEvent, KusNotification, TagValue } from "./types";

export { LogLevel } from "./types";
export type {
  KusApi,
  KusClickEvent,
  KusConfig,
  KusForegroundEvent,
  KusLiveActivitiesApi,
  KusLiveActivitySetupOptions,
  KusNotification,
  KusSubscriptionState,
  TagValue,
  Unsubscribe,
} from "./types";
export type {
  DeviceState,
  NotificationClickEvent,
  NotificationClickResult,
  NotificationReceivedEvent,
  NotificationWillDisplayEvent,
  OneSignalOptions,
  OpenedEvent,
  OSNotification,
  PushSubscriptionChangedState,
  UserChangedState,
} from "./onesignal";

// Kuş React Native SDK'sı: Kuş'un Android ve iOS SDK'larının üzerinde ince bir katman. Cihaz kaydı, bildirim gösterimi,
// olaylar ve etiketler native taraftadır; uygulama kapalıyken de çalışır.

function toNotification(native: NativeNotification): KusNotification {
  return {
    notificationId: native.notificationId ?? undefined,
    title: native.title,
    subtitle: native.subtitle,
    body: native.body,
    url: native.url ?? undefined,
    imageUrl: native.imageUrl ?? undefined,
    data: native.data as Record<string, unknown>,
    androidNotificationId: native.androidNotificationId,
    rawPayload: native.rawPayload as Record<string, unknown>,
  };
}

/** Uygulamanın verdiği fonksiyon hata fırlatsa da diğer dinleyiciler çalışır. */
function safely(run: () => void) {
  try {
    run();
  } catch (error) {
    if (__DEV__) console.warn("[Kuş] Dinleyici hata fırlattı", error);
  }
}

const clickListeners = new Set<(event: KusClickEvent) => void>();
let clickSubscription: EventSubscription | undefined;
/** Native taraf ilk dinleyiciden sonra hep iletir; o sırada dinleyen yoksa (ekran değişirken) sonraki dinleyiciye verilir. */
let pendingClick: KusClickEvent | undefined;

const foregroundListeners = new Set<(event: KusForegroundEvent) => void>();
let foregroundSubscription: EventSubscription | undefined;

function listen<T>(listeners: Set<T>, listener: T, start: () => void, stop?: () => void) {
  listeners.add(listener);
  if (listeners.size === 1) start();
  return () => {
    if (listeners.delete(listener) && listeners.size === 0) stop?.();
  };
}

export const Kus: KusApi = {
  /** Uygulama açılışında bir kez çağrılır. */
  initialize: ({ appId, publicKey, apiUrl }) => NativeKus.initialize(appId, publicKey ?? "", apiUrl ?? ""),
  setConsentRequired: (required) => NativeKus.setConsentRequired(required),
  setConsentGiven: (given) => NativeKus.setConsentGiven(given),
  setLogLevel: (level) => NativeKus.setLogLevel(level),

  login: (externalId, authHash) => NativeKus.login(externalId, authHash ?? null),
  logout: () => NativeKus.logout(),
  getExternalId: () => NativeKus.getExternalId(),
  setLanguage: (language) => NativeKus.setLanguage(language),

  addTag: (key: string, value: TagValue) => NativeKus.addTags({ [key]: value }),
  addTags: (values) => NativeKus.addTags(values),
  removeTag: (key) => NativeKus.removeTags([key]),
  removeTags: (keys) => NativeKus.removeTags(keys),
  getTags: async () => (await NativeKus.getTags()) as Record<string, string>,

  getSubscriptionId: () => NativeKus.getSubscriptionId(),
  getPushToken: () => NativeKus.getPushToken(),
  getOptedIn: () => NativeKus.getOptedIn(),
  optIn: () => NativeKus.optIn(),
  optOut: () => NativeKus.optOut(),

  hasPermission: () => NativeKus.hasPermission(),
  canRequestPermission: () => NativeKus.canRequestPermission(),
  permissionNative: () => NativeKus.permissionNative(),
  requestPermission: (fallbackToSettings = false) => NativeKus.requestPermission(fallbackToSettings),
  registerForProvisionalAuthorization: () => NativeKus.registerForProvisionalAuthorization(),

  /** Bildirime tıklanınca çağrılır. Uygulama tıklamayla açıldıysa tıklama ilk dinleyiciye verilir. */
  addClickListener: (listener) =>
    listen(clickListeners, listener, () => {
      clickSubscription ??= NativeKus.onClick((native) => {
        const event: KusClickEvent = {
          notification: toNotification(native.notification),
          actionId: native.actionId ?? undefined,
          url: native.url ?? undefined,
        };
        if (clickListeners.size === 0) pendingClick = event;
        for (const each of [...clickListeners]) safely(() => each(event));
      });
      NativeKus.startClickEvents();
      if (pendingClick) {
        const event = pendingClick;
        pendingClick = undefined;
        safely(() => listener(event));
      }
    }),

  /** Uygulama açıkken gelen bildirim; bkz. `KusForegroundEvent`. Dinleyici yokken bildirim hemen gösterilir. */
  addForegroundListener: (listener) =>
    listen(
      foregroundListeners,
      listener,
      () => {
        foregroundSubscription ??= NativeKus.onForegroundWillDisplay((native) => {
          let prevented = false;
          let shown = false;
          const event: KusForegroundEvent = {
            notification: toNotification(native.notification),
            preventDefault: () => {
              prevented = true;
            },
            display: () => {
              if (shown) return;
              shown = true;
              NativeKus.displayNotification(native.id);
            },
          };
          for (const each of [...foregroundListeners]) safely(() => each(event));
          if (!prevented) event.display();
        });
        NativeKus.setForegroundHandling(true);
      },
      () => NativeKus.setForegroundHandling(false),
    ),

  addPermissionObserver: (observer) => {
    const subscription = NativeKus.onPermissionChange(({ granted }) => safely(() => observer(granted)));
    return () => subscription.remove();
  },

  addSubscriptionObserver: (observer) => {
    const subscription = NativeKus.onSubscriptionChange(({ previous, current }) => safely(() => observer(previous, current)));
    return () => subscription.remove();
  },

  clearAll: () => NativeKus.clearAll(),
  removeNotification: (id) => NativeKus.removeNotification(id),
  removeGroupedNotifications: (group) => NativeKus.removeGroupedNotifications(group),
  liveActivities: createLiveActivities(Platform.OS, NativeKus),
};

/** Uyumluluk katmanı. */
export const OneSignal = createOneSignal(Kus, { warn: (message) => __DEV__ && console.warn(`[Kuş] ${message}`) });

export default Kus;
