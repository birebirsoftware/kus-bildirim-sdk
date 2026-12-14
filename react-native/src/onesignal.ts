import type { KusApi, KusConfig, KusLiveActivitySetupOptions, KusNotification, KusSubscriptionState, LogLevel, TagValue } from "./types";

// Uyumluluk katmanı: v5 yüzeyi (Notifications, User...) ve v4 çağrıları (setAppId, sendTag...) Kus'un üzerine kuruludur.
// Kuş'ta karşılığı olmayan çağrılar hata fırlatmaz: bir kez uyarı yazar ve yok sayılır.
// react-native'e bağlı değildir: Kus dışarıdan verilir, testler sahte bir Kus ile çalıştırır.

/**
 * Uygulama id'sine ek olarak Kuş'ta adres ve public key de gerekir; ikinci argümanla ya da native
 * yapılandırmayla (AndroidManifest meta-data, Info.plist) verilir. Native yapılandırmayla `initialize(appId)` aynen kalır.
 */
export type OneSignalOptions = Omit<KusConfig, "appId">;

/** Uyumluluk katmanındaki bildirim biçimi. */
export interface OSNotification {
  /** Kuş'taki bildirim id'si; Kuş dışından gelen bildirimde boş metin. */
  notificationId: string;
  title?: string;
  /** Yalnızca iOS. */
  subtitle?: string;
  body: string;
  /** Gönderirken verilen `data`. */
  additionalData?: object;
  /** Gönderirken verilen `url`. */
  launchURL?: string;
  /** Gönderirken verilen görsel. */
  bigPicture?: string;
  /** Yalnızca Android: `Notifications.removeNotification` için. */
  androidNotificationId?: number;
  /** Push verisinin tamamı. */
  rawPayload: object | string;
  /** Yalnızca `foregroundWillDisplay`'de anlamlıdır: preventDefault edilen bildirimi gösterir. */
  display(): void;
}

export interface NotificationClickResult {
  /** Butona tıklanınca butonun id'si; gövdeye tıklanınca boş. */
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

export interface PushSubscriptionChangedState {
  previous: KusSubscriptionState;
  current: KusSubscriptionState;
}

export interface UserChangedState {
  current: { onesignalId: string | null; externalId: string | null };
}

/** v4 `setNotificationOpenedHandler` olayı. `type`: 0 bildirime, 1 butona tıklandı (Kuş'ta hep 0). */
export interface OpenedEvent {
  action: { type: 0 | 1; actionId?: string };
  notification: OSNotification;
}

/** v4 `setNotificationWillShowInForegroundHandler` olayı: `complete(notification)` gösterir, `complete()` göstermez. */
export interface NotificationReceivedEvent {
  getNotification(): OSNotification;
  complete(notification?: OSNotification): void;
}

/** v4 `getDeviceState` sonucu. `userId` Kuş abonelik id'sidir (gönderimde `include_player_ids` ile hedeflenir). */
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
  hasNotificationPermission: boolean;
}

interface NotificationEventMap {
  click: NotificationClickEvent;
  foregroundWillDisplay: NotificationWillDisplayEvent;
  permissionChange: boolean;
}

/**
 * v4 handler `complete()` çağırmazsa bildirim bu süre sonunda gösterilir (v4 davranışı). Native taraf iOS'ta 25,
 * Android'de 30 sn sonra kararı bekleyen bildirimi atar; süre ondan kısadır.
 */
export const V4_FOREGROUND_TIMEOUT_MS = 20_000;

export interface OneSignalFacadeOptions {
  /** Desteklenmeyen çağrılar ve hatalar için (uygulamada yalnızca __DEV__'de yazılır). */
  warn?: (message: string) => void;
  /** Testler zamanı kendileri ilerletir. */
  setTimer?: (callback: () => void, ms: number) => void;
}

type Callback<T> = (value: T) => void;

export function createOneSignal(kus: KusApi, options: OneSignalFacadeOptions = {}) {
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

  // --- Eşzamanlı (eskimiş) okumalar için son bilinen durum ---

  let permission = false;
  let subscription: KusSubscriptionState = { id: null, token: null, optedIn: false };
  let externalId: string | null = null;

  function refresh() {
    void kus.hasPermission().then((granted) => (permission = granted), () => {});
    void Promise.all([kus.getSubscriptionId(), kus.getPushToken(), kus.getOptedIn()]).then(
      ([id, token, optedIn]) => (subscription = { id, token, optedIn }),
      () => {},
    );
    void kus.getExternalId().then((id) => (externalId = id), () => {});
  }

  kus.addPermissionObserver((granted) => (permission = granted));
  kus.addSubscriptionObserver((_previous, current) => (subscription = current));

  // --- Başlatma ---

  function initialize(appId: string, connection?: OneSignalOptions): void {
    if (!appId) {
      warn("OneSignal.initialize: uygulama id'si gerekli");
      return;
    }
    kus.initialize({ appId, ...connection });
    refresh();
  }

  // --- Kullanıcı ---

  const userListeners = new Set<Callback<UserChangedState>>();

  function userChanged() {
    const state: UserChangedState = { current: { onesignalId: null, externalId } };
    for (const listener of [...userListeners]) safely("User change dinleyicisi", () => listener(state));
  }

  /** `authHash`: Kuş'a özel ikinci argüman, kullanıcı doğrulaması açık uygulamada (v4'te setExternalUserId'nin auth kodu). */
  function login(id: string, authHash?: string): void {
    externalId = id;
    kus.login(id, authHash);
    userChanged();
  }

  function logout(): void {
    externalId = null;
    kus.logout();
    userChanged();
  }

  // --- Bildirim izni ---

  async function getPermissionAsync(): Promise<boolean> {
    permission = await kus.hasPermission();
    return permission;
  }

  async function requestPermission(fallbackToSettings = false): Promise<boolean> {
    permission = await kus.requestPermission(fallbackToSettings);
    return permission;
  }

  // --- Bildirimler ---

  function toOSNotification(notification: KusNotification, display: () => void = () => {}): OSNotification {
    return {
      notificationId: notification.notificationId ?? "",
      title: notification.title ?? undefined,
      subtitle: notification.subtitle ?? undefined,
      body: notification.body ?? "",
      additionalData: notification.data,
      launchURL: notification.url,
      bigPicture: notification.imageUrl,
      androidNotificationId: notification.androidNotificationId || undefined,
      rawPayload: notification.rawPayload,
      display,
    };
  }

  const clickListeners = new Map<Callback<NotificationClickEvent>, () => void>();
  const willDisplayListeners = new Map<Callback<NotificationWillDisplayEvent>, () => void>();
  const permissionListeners = new Map<Callback<boolean>, () => void>();

  function addEventListener<K extends keyof NotificationEventMap>(event: K, listener: (event: NotificationEventMap[K]) => void): void {
    if (typeof listener !== "function") return;
    if (event === "click") {
      const click = listener as Callback<NotificationClickEvent>;
      if (clickListeners.has(click)) return;
      clickListeners.set(
        click,
        kus.addClickListener(({ notification, actionId, url }) =>
          safely("click dinleyicisi", () => click({ notification: toOSNotification(notification), result: { actionId, url } })),
        ),
      );
    } else if (event === "foregroundWillDisplay") {
      const willDisplay = listener as Callback<NotificationWillDisplayEvent>;
      if (willDisplayListeners.has(willDisplay)) return;
      willDisplayListeners.set(
        willDisplay,
        kus.addForegroundListener((event) => {
          const notification = toOSNotification(event.notification, event.display);
          safely("foregroundWillDisplay dinleyicisi", () =>
            willDisplay({ notification, preventDefault: event.preventDefault, getNotification: () => notification }),
          );
        }),
      );
    } else if (event === "permissionChange") {
      const change = listener as Callback<boolean>;
      if (permissionListeners.has(change)) return;
      permissionListeners.set(change, kus.addPermissionObserver((granted) => safely("permissionChange dinleyicisi", () => change(granted))));
    } else {
      unsupported(`Notifications.addEventListener("${String(event)}")`);
    }
  }

  function removeEventListener<K extends keyof NotificationEventMap>(event: K, listener: (event: NotificationEventMap[K]) => void): void {
    const map = { click: clickListeners, foregroundWillDisplay: willDisplayListeners, permissionChange: permissionListeners }[event] as
      | Map<unknown, () => void>
      | undefined;
    map?.get(listener)?.();
    map?.delete(listener);
  }

  const subscriptionListeners = new Map<Callback<PushSubscriptionChangedState>, () => void>();

  // --- v4 ---

  let v4Opened: (() => void) | undefined;
  let v4Foreground: (() => void) | undefined;
  const v4PermissionObservers: (() => void)[] = [];
  const v4SubscriptionObservers: (() => void)[] = [];

  function setNotificationOpenedHandler(handler?: Callback<OpenedEvent>): void {
    v4Opened?.();
    v4Opened = undefined;
    if (typeof handler !== "function") return;
    v4Opened = kus.addClickListener(({ notification, actionId }) =>
      safely("setNotificationOpenedHandler", () =>
        handler({ action: { type: actionId ? 1 : 0, actionId }, notification: toOSNotification(notification) }),
      ),
    );
  }

  function setNotificationWillShowInForegroundHandler(handler?: Callback<NotificationReceivedEvent>): void {
    v4Foreground?.();
    v4Foreground = undefined;
    if (typeof handler !== "function") return;
    v4Foreground = kus.addForegroundListener((event) => {
      // v4: handler complete() çağırana kadar bekler; çağırmazsa bildirim gösterilir
      event.preventDefault();
      const notification = toOSNotification(event.notification, event.display);
      let completed = false;
      const complete = (shown?: OSNotification) => {
        if (completed) return;
        completed = true;
        if (shown) event.display();
      };
      safely("setNotificationWillShowInForegroundHandler", () => handler({ getNotification: () => notification, complete }));
      setTimer(() => complete(notification), V4_FOREGROUND_TIMEOUT_MS);
    });
  }

  function afterward(name: string, handler: unknown) {
    if (typeof handler === "function") safely(name, () => handler({ push: { success: true } }));
  }

  async function getDeviceState(): Promise<DeviceState> {
    const [granted, userId, pushToken, optedIn] = await Promise.all([
      getPermissionAsync(),
      kus.getSubscriptionId(),
      kus.getPushToken(),
      kus.getOptedIn(),
    ]);
    return {
      userId: userId ?? "",
      pushToken: pushToken ?? "",
      emailUserId: "",
      emailAddress: "",
      smsUserId: "",
      smsNumber: "",
      isSubscribed: optedIn && userId !== null,
      isPushDisabled: granted && !optedIn,
      isEmailSubscribed: false,
      isSMSSubscribed: false,
      hasNotificationPermission: granted,
    };
  }

  const tags = {
    addTag: (key: string, value: TagValue) => kus.addTag(key, value),
    addTags: (values: Record<string, TagValue>) => kus.addTags(values),
    removeTag: (key: string) => kus.removeTag(key),
    removeTags: (keys: string[]) => kus.removeTags(keys),
  };

  const noInAppMessages = "uygulama içi mesaj yok";
  /** v4 okumaları için bu oturumda verilen değerler; asıl karar native tarafta saklanır. */
  const consent = { required: false, given: false };
  const setConsentRequired = (required: boolean) => {
    consent.required = required;
    kus.setConsentRequired(required);
  };
  const setConsentGiven = (granted: boolean) => {
    consent.given = granted;
    kus.setConsentGiven(granted);
  };

  return {
    // --- v5 ---
    initialize,
    login,
    logout,
    setConsentRequired,
    setConsentGiven,

    Debug: {
      setLogLevel: (level: LogLevel): void => kus.setLogLevel(level),
      /** Etkisiz: Kuş ekranda uyarı penceresi göstermez. */
      setAlertLevel: (_level: LogLevel): void => {},
    },

    User: {
      ...tags,
      /** Cihazın etiketleri: son kayıt yanıtındaki sunucu etiketleri ve henüz gönderilmemiş değişiklikler. */
      getTags: () => kus.getTags(),
      setLanguage: (language: string) => kus.setLanguage(language),
      getExternalId: async (): Promise<string | null> => (externalId = await kus.getExternalId()),
      getOnesignalId: async (): Promise<string | null> => null,
      addEventListener: (_event: "change", listener: Callback<UserChangedState>) => {
        if (typeof listener === "function") userListeners.add(listener);
      },
      removeEventListener: (_event: "change", listener: Callback<UserChangedState>) => {
        userListeners.delete(listener);
      },
      addAlias: ignored("User.addAlias", "yalnızca login ile verilen external id desteklenir"),
      addAliases: ignored("User.addAliases", "yalnızca login ile verilen external id desteklenir"),
      removeAlias: ignored("User.removeAlias"),
      removeAliases: ignored("User.removeAliases"),
      addEmail: ignored("User.addEmail", "e-posta kanalı yok"),
      removeEmail: ignored("User.removeEmail", "e-posta kanalı yok"),
      addSms: ignored("User.addSms", "SMS kanalı yok"),
      removeSms: ignored("User.removeSms", "SMS kanalı yok"),
      trackEvent: ignored("User.trackEvent", "özel olay takibi yok"),

      pushSubscription: {
        /** Kuş abonelik id'si; cihaz kaydı bitene kadar null. */
        getIdAsync: () => kus.getSubscriptionId(),
        getTokenAsync: () => kus.getPushToken(),
        getOptedInAsync: () => kus.getOptedIn(),
        /** @deprecated getIdAsync kullanın. Son bilinen değer. */
        getPushSubscriptionId: (): string => subscription.id ?? "",
        /** @deprecated getTokenAsync kullanın. Son bilinen değer. */
        getPushSubscriptionToken: (): string => subscription.token ?? "",
        /** @deprecated getOptedInAsync kullanın. Son bilinen değer. */
        getOptedIn: (): boolean => subscription.optedIn,
        /** Bildirimleri uygulama içinden açar; izin yoksa ister. */
        optIn: () => kus.optIn(),
        optOut: () => kus.optOut(),
        addEventListener: (_event: "change", listener: Callback<PushSubscriptionChangedState>) => {
          if (typeof listener !== "function" || subscriptionListeners.has(listener)) return;
          subscriptionListeners.set(
            listener,
            kus.addSubscriptionObserver((previous, current) => safely("pushSubscription change dinleyicisi", () => listener({ previous, current }))),
          );
        },
        removeEventListener: (_event: "change", listener: Callback<PushSubscriptionChangedState>) => {
          subscriptionListeners.get(listener)?.();
          subscriptionListeners.delete(listener);
        },
      },
    },

    Notifications: {
      /** @deprecated getPermissionAsync kullanın. Son bilinen durum. */
      hasPermission: (): boolean => permission,
      getPermissionAsync,
      requestPermission,
      canRequestPermission: () => kus.canRequestPermission(),
      permissionNative: () => kus.permissionNative(),
      /** Yalnızca iOS: kullanıcıya sormadan geçici izin. */
      registerForProvisionalAuthorization: (handler?: Callback<boolean>): void => {
        void kus.registerForProvisionalAuthorization().then((granted) => {
          if (typeof handler === "function") safely("registerForProvisionalAuthorization", () => handler(granted));
        });
      },
      addEventListener,
      removeEventListener,
      clearAll: () => kus.clearAll(),
      /** Yalnızca Android: `OSNotification.androidNotificationId` ile. */
      removeNotification: (id: number) => kus.removeNotification(id),
      /** Yalnızca Android. */
      removeGroupedNotifications: (group: string) => kus.removeGroupedNotifications(group),
    },

    InAppMessages: {
      addEventListener: ignored("InAppMessages", noInAppMessages),
      removeEventListener: ignored("InAppMessages", noInAppMessages),
      addTrigger: ignored("InAppMessages", noInAppMessages),
      addTriggers: ignored("InAppMessages", noInAppMessages),
      removeTrigger: ignored("InAppMessages", noInAppMessages),
      removeTriggers: ignored("InAppMessages", noInAppMessages),
      clearTriggers: ignored("InAppMessages", noInAppMessages),
      setPaused: ignored("InAppMessages", noInAppMessages),
      getPaused: ignoredAsync("InAppMessages", true, noInAppMessages),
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

    // OneSignal'in Live Activity metotları; Android'de Kus tarafı etkisizdir (OneSignal'de de yalnızca iOS)
    LiveActivities: {
      enter: (activityId: string, token: string, handler?: Callback<{ success: boolean }>) => {
        kus.liveActivities.enter(activityId, token);
        if (handler) safely("LiveActivities.enter handler", () => handler({ success: true }));
      },
      exit: (activityId: string, handler?: Callback<{ success: boolean }>) => {
        kus.liveActivities.exit(activityId);
        if (handler) safely("LiveActivities.exit handler", () => handler({ success: true }));
      },
      setPushToStartToken: (activityType: string, token: string) => kus.liveActivities.setPushToStartToken(activityType, token),
      removePushToStartToken: (activityType: string) => kus.liveActivities.removePushToStartToken(activityType),
      setupDefault: (options?: KusLiveActivitySetupOptions) => kus.liveActivities.setupDefault(options),
      startDefault: (activityId: string, attributes: Record<string, unknown>, content: Record<string, unknown>) =>
        kus.liveActivities.startDefault(activityId, attributes, content),
    },

    // --- v4 (eski uygulamalar için) ---

    /** v4: `setAppId(appId)`; adres ve anahtar native yapılandırmadan ya da ikinci argümandan. */
    setAppId: initialize,
    setLogLevel: (nsLogLevel: number, _visualLogLevel?: number): void => kus.setLogLevel(nsLogLevel as LogLevel),
    /**
     * İkinci argüman v4'teki gibi auth kodu veya geri çağırma olabilir. Auth kodu eski Identity Verification'daki
     * `authHash`'tir; Kuş'ta kullanıcı doğrulamasının imzası olarak gider (anahtar panelin kimlik anahtarıdır).
     */
    setExternalUserId(id: string, authCodeOrHandler?: string | Callback<object>, handler?: Callback<object>): void {
      login(id, typeof authCodeOrHandler === "string" ? authCodeOrHandler : undefined);
      afterward("setExternalUserId", typeof authCodeOrHandler === "function" ? authCodeOrHandler : handler);
    },
    removeExternalUserId(handler?: Callback<object>): void {
      logout();
      afterward("removeExternalUserId", handler);
    },
    sendTag: tags.addTag,
    sendTags: tags.addTags,
    deleteTag: tags.removeTag,
    deleteTags: tags.removeTags,
    getTags(handler: Callback<Record<string, string> | null>): void {
      void kus.getTags().then(
        (values) => typeof handler === "function" && safely("getTags", () => handler(values)),
        () => typeof handler === "function" && safely("getTags", () => handler(null)),
      );
    },
    setLanguage: (language: string) => kus.setLanguage(language),
    setNotificationOpenedHandler,
    setNotificationWillShowInForegroundHandler,
    promptForPushNotificationsWithUserResponse(fallbackToSettingsOrHandler?: boolean | Callback<boolean>, handler?: Callback<boolean>): void {
      const fallback = fallbackToSettingsOrHandler === true;
      const callback = typeof fallbackToSettingsOrHandler === "function" ? fallbackToSettingsOrHandler : handler;
      void requestPermission(fallback).then((granted) => {
        if (callback) safely("promptForPushNotificationsWithUserResponse", () => callback(granted));
      });
    },
    getDeviceState,
    /** v4 opt-out: true bildirimleri kapatır, false açar. */
    disablePush: (disable: boolean) => (disable ? kus.optOut() : kus.optIn()),
    clearOneSignalNotifications: () => kus.clearAll(),
    removeNotification: (id: number) => kus.removeNotification(id),
    removeGroupedNotifications: (group: string) => kus.removeGroupedNotifications(group),
    setRequiresUserPrivacyConsent: setConsentRequired,
    provideUserConsent: setConsentGiven,
    requiresUserPrivacyConsent: async (): Promise<boolean> => consent.required,
    userProvidedPrivacyConsent: async (): Promise<boolean> => consent.given,
    clearHandlers(): void {
      setNotificationOpenedHandler();
      setNotificationWillShowInForegroundHandler();
    },
    /** v4 izin gözlemcisi; değişiklik `{ from, to }` olarak, Android ve iOS alanlarıyla gelir. */
    addPermissionObserver(observer: Callback<{ from: object; to: object }>): void {
      if (typeof observer !== "function") return;
      const state = (granted: boolean) => ({ areNotificationsEnabled: granted, hasPrompted: true, provisional: false, status: granted ? 2 : 1 });
      v4PermissionObservers.push(
        kus.addPermissionObserver((granted) => safely("addPermissionObserver", () => observer({ from: state(!granted), to: state(granted) }))),
      );
    },
    clearPermissionObservers: () => v4PermissionObservers.splice(0).forEach((stop) => stop()),
    /** v4 abonelik gözlemcisi: `{ from, to }`, alanları getDeviceState'teki gibi. */
    addSubscriptionObserver(observer: Callback<{ from: object; to: object }>): void {
      if (typeof observer !== "function") return;
      const state = (s: KusSubscriptionState) => ({ userId: s.id ?? "", pushToken: s.token ?? "", isSubscribed: s.optedIn, isPushDisabled: !s.optedIn });
      v4SubscriptionObservers.push(
        kus.addSubscriptionObserver((previous, current) =>
          safely("addSubscriptionObserver", () => observer({ from: state(previous), to: state(current) })),
        ),
      );
    },
    clearSubscriptionObservers: () => v4SubscriptionObservers.splice(0).forEach((stop) => stop()),
    setEmail: ignored("setEmail", "e-posta kanalı yok"),
    logoutEmail: ignored("logoutEmail", "e-posta kanalı yok"),
    setSMSNumber: ignored("setSMSNumber", "SMS kanalı yok"),
    logoutSMSNumber: ignored("logoutSMSNumber", "SMS kanalı yok"),
    addEmailSubscriptionObserver: ignored("addEmailSubscriptionObserver", "e-posta kanalı yok"),
    addSMSSubscriptionObserver: ignored("addSMSSubscriptionObserver", "SMS kanalı yok"),
    postNotification: ignored("postNotification", "bildirim sunucudan, kus_sk_ anahtarıyla gönderilir"),
    setInAppMessageClickHandler: ignored("setInAppMessageClickHandler", noInAppMessages),
    setInAppMessageLifecycleHandler: ignored("setInAppMessageLifecycleHandler", noInAppMessages),
    addTrigger: ignored("addTrigger", noInAppMessages),
    addTriggers: ignored("addTriggers", noInAppMessages),
    removeTriggerForKey: ignored("removeTriggerForKey", noInAppMessages),
    removeTriggersForKeys: ignored("removeTriggersForKeys", noInAppMessages),
    pauseInAppMessages: ignored("pauseInAppMessages", noInAppMessages),
    sendOutcome: ignored("sendOutcome", "outcome takibi yok"),
    sendUniqueOutcome: ignored("sendUniqueOutcome", "outcome takibi yok"),
    sendOutcomeWithValue: ignored("sendOutcomeWithValue", "outcome takibi yok"),
    setLocationShared: ignored("setLocationShared", "konum toplanmaz"),
    isLocationShared: ignoredAsync("isLocationShared", false, "konum toplanmaz"),
    promptLocation: ignored("promptLocation", "konum toplanmaz"),
    enterLiveActivity: (activityId: string, token: string, handler?: Callback<{ success: boolean }>) => {
      kus.liveActivities.enter(activityId, token);
      if (handler) safely("enterLiveActivity handler", () => handler({ success: true }));
    },
    exitLiveActivity: (activityId: string, handler?: Callback<{ success: boolean }>) => {
      kus.liveActivities.exit(activityId);
      if (handler) safely("exitLiveActivity handler", () => handler({ success: true }));
    },
    setLaunchURLsInApp: ignored("setLaunchURLsInApp", "adresler sistem tarayıcısında açılır"),
    unsubscribeWhenNotificationsAreDisabled: ignored("unsubscribeWhenNotificationsAreDisabled", "izin kalkınca cihaz zaten kapalı bildirilir"),
  };
}

export type OneSignalFacade = ReturnType<typeof createOneSignal>;
