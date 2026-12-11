import { writeKusData } from "./protocol";
import type { ForegroundHandler, KusConfig, KusNotification, TagValue } from "./types";

// react-native-onesignal yerine geçen katman: uygulama kodunda import satırı ve initialize değişir, gerisi aynı kalır.
// v5 yüzeyi (OneSignal.Notifications, OneSignal.User...) ve v4'ün sık kullanılan çağrıları (setAppId, sendTag...)
// Kus'un üzerine kuruludur. Kuş'ta karşılığı olmayan çağrılar hata fırlatmaz: bir kez uyarı yazar ve yok sayılır.
// Adlar ve olay biçimleri react-native-onesignal 5.2.x ve 4.5.x'in tip tanımlarıyla aynıdır.
// react-native'e bağlı değildir: Kus dışarıdan verilir, sahte bir Kus ile Bun'da çalıştırılabilir.

/** Katmanın Kus'tan kullandıkları (src/index.ts'deki Kus bunu karşılar). */
export interface KusBridge {
  initialize(config: KusConfig): void;
  getPermission(): Promise<{ granted: boolean; canAskAgain: boolean }>;
  requestPermission(): Promise<boolean>;
  login(externalId: string, authHash?: string): Promise<void>;
  logout(): Promise<void>;
  addOpenedListener(listener: (notification: KusNotification) => void): () => void;
  setForegroundHandler(handler: ForegroundHandler | undefined): void;
  presentNotification(notification: KusNotification): Promise<void>;
  clearNotifications(): Promise<void>;
  addTag(key: string, value: TagValue): Promise<void>;
  addTags(values: Record<string, TagValue>): Promise<void>;
  removeTag(key: string): Promise<void>;
  removeTags(keys: string[]): Promise<void>;
  getTags(): Record<string, string>;
  optIn(): Promise<void>;
  optOut(): Promise<void>;
  isOptedOut(): boolean;
  setLanguage(language: string): Promise<void>;
  getSubscriptionId(): string | undefined;
  getPushToken(): string | undefined;
}

/** OneSignal'de yalnızca App ID verilir; Kuş'ta adres ve public key de gerekir: `OneSignal.initialize(appId, { apiUrl, publicKey })`. */
export type OneSignalOptions = Omit<KusConfig, "appId">;

/** OneSignal'in log seviyeleri; Kuş'ta Debug.setLogLevel etkisizdir (uyarılar yalnızca __DEV__'de yazılır). */
export const LogLevel = { None: 0, Fatal: 1, Error: 2, Warn: 3, Info: 4, Debug: 5, Verbose: 6 } as const;
export type LogLevel = (typeof LogLevel)[keyof typeof LogLevel];

/** react-native-onesignal'in OSNotification'ı; Kuş'ta platforma özel alanlar (groupKey, badge...) yoktur. */
export interface OSNotification {
  /** Kuş'taki bildirim id'si; Kuş dışından gelen bildirimde boş metin. */
  notificationId: string;
  title?: string;
  body: string;
  /** Gönderirken verilen `data` (OneSignal'de `data`/`additionalData`). */
  additionalData?: object;
  /** Gönderirken verilen `url`. */
  launchURL?: string;
  /** Push verisi (Kuş alanlarıyla birlikte). */
  rawPayload: object | string;
  /** Yalnızca `foregroundWillDisplay`'de anlamlıdır: preventDefault edilen bildirimi gösterir. */
  display(): void;
}

export interface NotificationClickResult {
  /** Kuş bildirimlerinde buton yoktur; her zaman boş. */
  actionId?: string;
  url?: string;
}

export interface NotificationClickEvent {
  result: NotificationClickResult;
  notification: OSNotification;
}

export interface NotificationWillDisplayEvent {
  notification: OSNotification;
  /** Bildirimi göstermez; `getNotification().display()` ile sonradan gösterilebilir. */
  preventDefault(): void;
  getNotification(): OSNotification;
}

/** v4 `setNotificationOpenedHandler` olayı. `type`: 0 bildirime, 1 butona tıklandı (Kuş'ta hep 0). */
export interface OpenedEvent {
  action: { type: 0 | 1 };
  notification: OSNotification;
}

/** v4 `setNotificationWillShowInForegroundHandler` olayı: `complete(notification)` gösterir, `complete()` göstermez. */
export interface NotificationReceivedEvent {
  getNotification(): OSNotification;
  complete(notification?: OSNotification): void;
}

/** v4 `getDeviceState` sonucu. `userId` Kuş abonelik id'sidir (OneSignal API'sinde `include_player_ids` ile hedeflenir). */
export interface DeviceState {
  userId: string;
  pushToken: string;
  emailUserId: string;
  emailAddress: string;
  smsUserId: string;
  smsNumber: string;
  isSubscribed: boolean;
  isPushDisabled: boolean;
  isEmailSubscribed: boolean;
  isSMSSubscribed: boolean;
  hasNotificationPermission?: boolean;
}

interface NotificationEventMap {
  click: NotificationClickEvent;
  foregroundWillDisplay: NotificationWillDisplayEvent;
  permissionChange: boolean;
}

/**
 * preventDefault edilen bildirim için display() bu kadar beklenir. expo-notifications 3 sn içinde karar alamazsa bildirimi
 * kendisi gösterir; o yüzden süre daha kısadır. Sonra gelen display() bildirimi yerel bildirim olarak yeniden gösterir.
 */
export const FOREGROUND_DECISION_MS = 2_000;

export interface OneSignalFacadeOptions {
  /** Desteklenmeyen çağrılar ve hatalar için (uygulamada yalnızca __DEV__'de yazılır). */
  warn?: (message: string) => void;
  /** Testler zamanı kendileri ilerletir. */
  setTimer?: (callback: () => void, ms: number) => void;
}

type Callback<T> = (value: T) => void;

export function createOneSignal(kus: KusBridge, options: OneSignalFacadeOptions = {}) {
  const setTimer = options.setTimer ?? ((callback, ms) => void setTimeout(callback, ms));
  const warn = (message: string) => {
    try {
      options.warn?.(message);
    } catch {
      // Uyarı yazılamasa da çağrı sürer
    }
  };
  /** Uygulamanın verdiği fonksiyon hata fırlatsa da SDK akışı bozulmaz. */
  const safely = (name: string, run: () => void) => {
    try {
      run();
    } catch (error) {
      warn(`${name} hata fırlattı: ${error instanceof Error ? error.message : String(error)}`);
    }
  };

  const warned = new Set<string>();
  function unsupported(name: string, hint = "Kuş'ta karşılığı yok") {
    if (warned.has(name)) return;
    warned.add(name);
    warn(`OneSignal.${name} desteklenmiyor (${hint}); çağrı yok sayıldı`);
  }
  const ignored =
    (name: string, hint?: string) =>
    (..._args: unknown[]): void =>
      unsupported(name, hint);
  const ignoredAsync =
    <T>(name: string, value: T, hint?: string) =>
    async (..._args: unknown[]): Promise<T> => {
      unsupported(name, hint);
      return value;
    };

  // --- Başlatma ve izin (consent) ---

  let config: KusConfig | undefined;
  let consentRequired = false;
  let consentGiven = false;

  /** Consent gerekiyorsa verilene kadar Kus başlatılmaz: cihaz kaydedilmez, istek gitmez. */
  function start() {
    if (!config || (consentRequired && !consentGiven)) return;
    kus.initialize(config);
  }

  function initialize(appId: string, connection?: OneSignalOptions): void {
    if (!appId || !connection?.apiUrl || !connection.publicKey) {
      warn("OneSignal.initialize: Kuş için uygulama id'si, apiUrl ve publicKey gerekli: OneSignal.initialize(appId, { apiUrl, publicKey })");
      return;
    }
    config = { ...connection, appId };
    start();
  }

  function setConsentRequired(required: boolean): void {
    consentRequired = required;
    start();
  }

  function setConsentGiven(granted: boolean): void {
    if (!granted && consentGiven && config) warn("OneSignal.setConsentGiven(false): Kuş başlatıldıktan sonra izin geri alınamaz; cihaz kayıtlı kalır");
    consentGiven = granted;
    start();
  }

  // --- Kullanıcı ---

  let externalId: string | null = null;

  /** `authHash`: Kuş'a özel ikinci argüman, kullanıcı doğrulaması açık uygulamada (v4'te setExternalUserId'nin auth kodu). */
  function login(id: string, authHash?: string): Promise<void> {
    externalId = id;
    return kus.login(id, authHash);
  }

  function logout(): Promise<void> {
    externalId = null;
    return kus.logout();
  }

  // --- Bildirim izni ---

  /** hasPermission ve getOptedIn eşzamanlı döner; son bilinen durum. */
  let permission = false;

  async function getPermissionAsync(): Promise<boolean> {
    try {
      permission = (await kus.getPermission()).granted;
    } catch (error) {
      warn(`Bildirim izni okunamadı: ${String(error)}`);
    }
    return permission;
  }

  /** `fallbackToSettings` yok sayılır: izin kalıcı reddedildiyse Ayarlar'ı uygulama açar (Linking.openSettings). */
  async function requestPermission(_fallbackToSettings?: boolean): Promise<boolean> {
    try {
      permission = await kus.requestPermission();
    } catch (error) {
      warn(`Bildirim izni istenemedi: ${String(error)}`);
    }
    return permission;
  }

  async function canRequestPermission(): Promise<boolean> {
    try {
      const status = await kus.getPermission();
      permission = status.granted;
      return !status.granted && status.canAskAgain;
    } catch {
      return false;
    }
  }

  /** iOS OSNotificationPermission: 0 belirsiz, 1 reddedildi, 2 izinli. */
  async function permissionNative(): Promise<0 | 1 | 2> {
    try {
      const status = await kus.getPermission();
      permission = status.granted;
      return status.granted ? 2 : status.canAskAgain ? 0 : 1;
    } catch {
      return 0;
    }
  }

  async function optIn(): Promise<void> {
    await kus.optIn();
    // OneSignal optIn izin yoksa izin ister
    if (!(await getPermissionAsync())) await requestPermission(true);
  }

  // --- Tıklama ---

  function toOSNotification(notification: KusNotification, display: () => void = () => {}): OSNotification {
    return {
      notificationId: notification.notificationId ?? "",
      title: notification.title ?? undefined,
      body: notification.body ?? "",
      additionalData: notification.data,
      launchURL: notification.url,
      rawPayload: writeKusData(notification),
      display,
    };
  }

  const clickListeners = new Set<Callback<KusNotification>>();
  /** Dinleyici yokken gelen tıklama (uygulama bildirime tıklanarak açılırken); ilk dinleyiciye verilir. */
  let pendingClick: KusNotification | undefined;
  let listeningKus = false;

  function dispatchClick(notification: KusNotification) {
    if (clickListeners.size === 0) {
      pendingClick = notification;
      return;
    }
    for (const listener of [...clickListeners]) listener(notification);
  }

  function addClickListener(listener: Callback<KusNotification>) {
    clickListeners.add(listener);
    // Kus da açılıştaki tıklamayı ilk dinleyicisine verir; Kus'u ilk dinleyici gelince dinlemek onu kaçırmaz
    if (!listeningKus) {
      listeningKus = true;
      kus.addOpenedListener(dispatchClick);
    }
    if (pendingClick) {
      const notification = pendingClick;
      pendingClick = undefined;
      listener(notification);
    }
  }

  const v5ClickListeners = new Map<Callback<NotificationClickEvent>, Callback<KusNotification>>();
  let v4OpenedListener: Callback<KusNotification> | undefined;

  // --- Uygulama açıkken gelen bildirim ---

  const willDisplayListeners = new Set<Callback<NotificationWillDisplayEvent>>();
  let v4ForegroundHandler: Callback<NotificationReceivedEvent> | undefined;

  /** Dinleyici yoksa karar Kus'ta kalır (showInForeground). */
  function syncForegroundHandler() {
    kus.setForegroundHandler(willDisplayListeners.size > 0 || v4ForegroundHandler ? decideForeground : undefined);
  }

  function decideForeground(kusNotification: KusNotification): Promise<boolean> {
    return new Promise((resolve) => {
      let state: "waiting" | "shown" | "hidden" = "waiting";
      let prevented = false;
      let showOnTimeout = false;
      const show = () => {
        if (state === "waiting") {
          state = "shown";
          resolve(true);
        } else if (state === "hidden") {
          // Karar süresi geçtikten sonra gelen display(): bildirim yeniden gösterilir
          state = "shown";
          void kus.presentNotification(kusNotification);
        }
      };
      const hide = () => {
        if (state !== "waiting") return;
        state = "hidden";
        resolve(false);
      };

      const notification = toOSNotification(kusNotification, show);
      const event: NotificationWillDisplayEvent = {
        notification,
        preventDefault: () => {
          prevented = true;
        },
        getNotification: () => notification,
      };
      for (const listener of [...willDisplayListeners]) safely("foregroundWillDisplay dinleyicisi", () => listener(event));

      if (v4ForegroundHandler) {
        // v4: handler complete() çağırana kadar bekler; çağırmazsa OneSignal gibi bildirim gösterilir
        prevented = true;
        showOnTimeout = true;
        const handler = v4ForegroundHandler;
        safely("setNotificationWillShowInForegroundHandler", () =>
          handler({ getNotification: () => notification, complete: (shown) => (shown ? show() : hide()) }),
        );
      }

      if (!prevented) show();
      else setTimer(() => (showOnTimeout ? show() : hide()), FOREGROUND_DECISION_MS);
    });
  }

  // --- Olay dinleyicileri ---

  function addEventListener<K extends keyof NotificationEventMap>(event: K, listener: (event: NotificationEventMap[K]) => void): void {
    if (typeof listener !== "function") return;
    if (event === "click") {
      const click = listener as Callback<NotificationClickEvent>;
      if (v5ClickListeners.has(click)) return;
      const internal = (notification: KusNotification) =>
        safely("click dinleyicisi", () => click({ notification: toOSNotification(notification), result: { url: notification.url } }));
      v5ClickListeners.set(click, internal);
      addClickListener(internal);
    } else if (event === "foregroundWillDisplay") {
      willDisplayListeners.add(listener as Callback<NotificationWillDisplayEvent>);
      syncForegroundHandler();
    } else {
      unsupported(`Notifications.addEventListener("${event}")`, "izin değişikliği izlenmiyor; getPermissionAsync kullanın");
    }
  }

  function removeEventListener<K extends keyof NotificationEventMap>(event: K, listener: (event: NotificationEventMap[K]) => void): void {
    if (event === "click") {
      const internal = v5ClickListeners.get(listener as Callback<NotificationClickEvent>);
      if (internal) clickListeners.delete(internal);
      v5ClickListeners.delete(listener as Callback<NotificationClickEvent>);
    } else if (event === "foregroundWillDisplay") {
      willDisplayListeners.delete(listener as Callback<NotificationWillDisplayEvent>);
      syncForegroundHandler();
    }
  }

  // --- v4 ---

  function setNotificationOpenedHandler(handler?: Callback<OpenedEvent>): void {
    if (v4OpenedListener) clickListeners.delete(v4OpenedListener);
    v4OpenedListener = undefined;
    if (typeof handler !== "function") return;
    v4OpenedListener = (notification) =>
      safely("setNotificationOpenedHandler", () => handler({ action: { type: 0 }, notification: toOSNotification(notification) }));
    addClickListener(v4OpenedListener);
  }

  function setNotificationWillShowInForegroundHandler(handler?: Callback<NotificationReceivedEvent>): void {
    v4ForegroundHandler = typeof handler === "function" ? handler : undefined;
    syncForegroundHandler();
  }

  function promptForPushNotificationsWithUserResponse(
    fallbackToSettingsOrHandler?: boolean | Callback<boolean>,
    handler?: Callback<boolean>,
  ): void {
    const callback = typeof fallbackToSettingsOrHandler === "function" ? fallbackToSettingsOrHandler : handler;
    void requestPermission().then((granted) => {
      if (callback) safely("promptForPushNotificationsWithUserResponse", () => callback(granted));
    });
  }

  function afterward(promise: Promise<void>, name: string, handler: unknown) {
    void promise.then(() => {
      if (typeof handler === "function") safely(name, () => handler({ push: { success: true } }));
    });
  }

  async function getDeviceState(): Promise<DeviceState> {
    const granted = await getPermissionAsync();
    const subscriptionId = kus.getSubscriptionId();
    return {
      userId: subscriptionId ?? "",
      pushToken: kus.getPushToken() ?? "",
      emailUserId: "",
      emailAddress: "",
      smsUserId: "",
      smsNumber: "",
      isSubscribed: granted && !kus.isOptedOut() && subscriptionId !== undefined,
      isPushDisabled: kus.isOptedOut(),
      isEmailSubscribed: false,
      isSMSSubscribed: false,
      hasNotificationPermission: granted,
    };
  }

  function clearHandlers(): void {
    setNotificationOpenedHandler();
    setNotificationWillShowInForegroundHandler();
  }

  const tags = {
    addTag: (key: string, value: TagValue) => kus.addTag(key, value),
    addTags: (values: Record<string, TagValue>) => kus.addTags(values),
    removeTag: (key: string) => kus.removeTag(key),
    removeTags: (keys: string[]) => kus.removeTags(keys),
  };

  return {
    // --- v5 ---
    initialize,
    login,
    logout,
    setConsentRequired,
    setConsentGiven,

    /** Etkisiz: Kuş uyarıları yalnızca __DEV__'de console.warn ile yazar. */
    Debug: {
      setLogLevel: (_level: LogLevel): void => {},
      setAlertLevel: (_level: LogLevel): void => {},
    },

    User: {
      ...tags,
      /** Bu oturumda eklenen etiketler; sunucudaki (ör. OneSignal'den aktarılan) etiketleri okumaz. */
      getTags: async (): Promise<Record<string, string>> => kus.getTags(),
      setLanguage: (language: string) => kus.setLanguage(language),
      getExternalId: async (): Promise<string | null> => externalId,
      getOnesignalId: ignoredAsync<string | null>("User.getOnesignalId", null, "Kuş'ta kullanıcı id'si yok; getExternalId veya pushSubscription.getIdAsync kullanın"),
      addAlias: ignored("User.addAlias", "yalnızca login ile verilen external id desteklenir"),
      addAliases: ignored("User.addAliases", "yalnızca login ile verilen external id desteklenir"),
      removeAlias: ignored("User.removeAlias"),
      removeAliases: ignored("User.removeAliases"),
      addEmail: ignored("User.addEmail", "e-posta kanalı yok"),
      removeEmail: ignored("User.removeEmail", "e-posta kanalı yok"),
      addSms: ignored("User.addSms", "SMS kanalı yok"),
      removeSms: ignored("User.removeSms", "SMS kanalı yok"),
      addEventListener: ignored("User.addEventListener"),
      removeEventListener: ignored("User.removeEventListener"),

      pushSubscription: {
        /** Kuş abonelik id'si; cihaz kaydı bitene kadar null. */
        getIdAsync: async (): Promise<string | null> => kus.getSubscriptionId() ?? null,
        getTokenAsync: async (): Promise<string | null> => kus.getPushToken() ?? null,
        getOptedInAsync: async (): Promise<boolean> => (await getPermissionAsync()) && !kus.isOptedOut(),
        /** @deprecated OneSignal'de de eskidi; getIdAsync kullanın. */
        getPushSubscriptionId: (): string => kus.getSubscriptionId() ?? "",
        /** @deprecated getTokenAsync kullanın. */
        getPushSubscriptionToken: (): string => kus.getPushToken() ?? "",
        /** @deprecated getOptedInAsync kullanın. Son bilinen izin durumuna bakar. */
        getOptedIn: (): boolean => permission && !kus.isOptedOut(),
        optIn,
        optOut: () => kus.optOut(),
        addEventListener: ignored("User.pushSubscription.addEventListener", "abonelik değişikliği izlenmiyor; getIdAsync kullanın"),
        removeEventListener: ignored("User.pushSubscription.removeEventListener"),
      },
    },

    Notifications: {
      /** @deprecated OneSignal'de de eskidi; getPermissionAsync kullanın. Son bilinen durumu döner. */
      hasPermission: (): boolean => {
        void getPermissionAsync();
        return permission;
      },
      getPermissionAsync,
      requestPermission,
      canRequestPermission,
      permissionNative,
      registerForProvisionalAuthorization: (handler?: Callback<boolean>): void => {
        unsupported("Notifications.registerForProvisionalAuthorization");
        if (typeof handler === "function") safely("registerForProvisionalAuthorization", () => handler(false));
      },
      addEventListener,
      removeEventListener,
      clearAll: () => kus.clearNotifications(),
      removeNotification: ignored("Notifications.removeNotification", "tek bildirim silinemez; clearAll kullanın"),
      removeGroupedNotifications: ignored("Notifications.removeGroupedNotifications", "tek grup silinemez; clearAll kullanın"),
    },

    InAppMessages: {
      addEventListener: ignored("InAppMessages", "uygulama içi mesaj yok"),
      removeEventListener: ignored("InAppMessages", "uygulama içi mesaj yok"),
      addTrigger: ignored("InAppMessages", "uygulama içi mesaj yok"),
      addTriggers: ignored("InAppMessages", "uygulama içi mesaj yok"),
      removeTrigger: ignored("InAppMessages", "uygulama içi mesaj yok"),
      removeTriggers: ignored("InAppMessages", "uygulama içi mesaj yok"),
      clearTriggers: ignored("InAppMessages", "uygulama içi mesaj yok"),
      setPaused: ignored("InAppMessages", "uygulama içi mesaj yok"),
      getPaused: ignoredAsync("InAppMessages", true, "uygulama içi mesaj yok"),
    },

    Location: {
      requestPermission: ignored("Location", "konum toplanmaz"),
      setShared: ignored("Location", "konum toplanmaz"),
      isShared: ignoredAsync("Location", false, "konum toplanmaz"),
    },

    Session: {
      addOutcome: ignored("Session", "outcome takibi yok"),
      addUniqueOutcome: ignored("Session", "outcome takibi yok"),
      addOutcomeWithValue: ignored("Session", "outcome takibi yok"),
    },

    LiveActivities: {
      enter: ignored("LiveActivities", "Live Activity yok"),
      exit: ignored("LiveActivities", "Live Activity yok"),
      setPushToStartToken: ignored("LiveActivities", "Live Activity yok"),
      removePushToStartToken: ignored("LiveActivities", "Live Activity yok"),
      setupDefault: ignored("LiveActivities", "Live Activity yok"),
      startDefault: ignored("LiveActivities", "Live Activity yok"),
    },

    // --- v4 (eski uygulamalar için ince karşılıklar) ---

    /** v4: `OneSignal.setAppId(appId, { apiUrl, publicKey })`. */
    setAppId: initialize,
    setLogLevel: (_nsLogLevel: number, _visualLogLevel: number): void => {},
    /**
     * İkinci argüman v4'teki gibi auth kodu veya geri çağırma olabilir. Auth kodu OneSignal Identity Verification'daki
     * `authHash`'tir; Kuş'ta kullanıcı doğrulamasının imzası olarak gider (anahtar panelin kimlik anahtarıdır).
     */
    setExternalUserId(id: string, authCodeOrHandler?: string | Callback<object>, handler?: Callback<object>): void {
      const authHash = typeof authCodeOrHandler === "string" ? authCodeOrHandler : undefined;
      afterward(login(id, authHash), "setExternalUserId", typeof authCodeOrHandler === "function" ? authCodeOrHandler : handler);
    },
    removeExternalUserId(handler?: Callback<object>): void {
      afterward(logout(), "removeExternalUserId", handler);
    },
    sendTag: (key: string, value: TagValue) => kus.addTag(key, value),
    sendTags: (values: Record<string, TagValue>) => kus.addTags(values),
    deleteTag: (key: string) => kus.removeTag(key),
    deleteTags: (keys: string[]) => kus.removeTags(keys),
    getTags(handler: Callback<Record<string, string> | null>): void {
      if (typeof handler === "function") safely("getTags", () => handler(kus.getTags()));
    },
    setLanguage: (language: string) => kus.setLanguage(language),
    setNotificationOpenedHandler,
    setNotificationWillShowInForegroundHandler,
    promptForPushNotificationsWithUserResponse,
    getDeviceState,
    /** v4 opt-out: true bildirimleri kapatır, false açar (izin istemez). */
    disablePush: (disable: boolean) => (disable ? kus.optOut() : kus.optIn()),
    clearOneSignalNotifications: () => kus.clearNotifications(),
    setRequiresUserPrivacyConsent: setConsentRequired,
    provideUserConsent: setConsentGiven,
    requiresUserPrivacyConsent: async (): Promise<boolean> => consentRequired,
    userProvidedPrivacyConsent: async (): Promise<boolean> => consentGiven,
    clearHandlers,
    addPermissionObserver: ignored("addPermissionObserver", "izin değişikliği izlenmiyor"),
    clearPermissionObservers: (): void => {},
    addSubscriptionObserver: ignored("addSubscriptionObserver", "abonelik değişikliği izlenmiyor"),
    clearSubscriptionObservers: (): void => {},
    setEmail: ignored("setEmail", "e-posta kanalı yok"),
    logoutEmail: ignored("logoutEmail", "e-posta kanalı yok"),
    setSMSNumber: ignored("setSMSNumber", "SMS kanalı yok"),
    logoutSMSNumber: ignored("logoutSMSNumber", "SMS kanalı yok"),
    postNotification: ignored("postNotification", "bildirim sunucudan, kus_sk_ anahtarıyla gönderilir"),
    setInAppMessageClickHandler: ignored("setInAppMessageClickHandler", "uygulama içi mesaj yok"),
    setInAppMessageLifecycleHandler: ignored("setInAppMessageLifecycleHandler", "uygulama içi mesaj yok"),
    addTrigger: ignored("addTrigger", "uygulama içi mesaj yok"),
    addTriggers: ignored("addTriggers", "uygulama içi mesaj yok"),
    removeTriggerForKey: ignored("removeTriggerForKey", "uygulama içi mesaj yok"),
    removeTriggersForKeys: ignored("removeTriggersForKeys", "uygulama içi mesaj yok"),
    pauseInAppMessages: ignored("pauseInAppMessages", "uygulama içi mesaj yok"),
    sendOutcome: ignored("sendOutcome", "outcome takibi yok"),
    sendUniqueOutcome: ignored("sendUniqueOutcome", "outcome takibi yok"),
    sendOutcomeWithValue: ignored("sendOutcomeWithValue", "outcome takibi yok"),
    setLocationShared: ignored("setLocationShared", "konum toplanmaz"),
    isLocationShared: ignoredAsync("isLocationShared", false, "konum toplanmaz"),
    promptLocation: ignored("promptLocation", "konum toplanmaz"),
    removeNotification: ignored("removeNotification", "tek bildirim silinemez; clearOneSignalNotifications kullanın"),
    removeGroupedNotifications: ignored("removeGroupedNotifications", "tek grup silinemez; clearOneSignalNotifications kullanın"),
  };
}

export type OneSignalFacade = ReturnType<typeof createOneSignal>;
