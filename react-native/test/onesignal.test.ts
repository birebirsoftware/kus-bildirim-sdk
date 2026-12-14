import { describe, expect, test } from "bun:test";
import { createLiveActivities } from "../src/live-activities";
import { createOneSignal, V4_FOREGROUND_TIMEOUT_MS } from "../src/onesignal";
import type { KusApi, KusClickEvent, KusForegroundEvent, KusNotification, KusSubscriptionState } from "../src/types";

// OneSignal katmanının Kus'a çevirisi: uygulamanın OneSignal kodu Kuş'ta aynı davranmalı.

function fakeKus() {
  const calls: string[] = [];
  const clicks = new Set<(event: KusClickEvent) => void>();
  const foreground = new Set<(event: KusForegroundEvent) => void>();
  const permission = new Set<(granted: boolean) => void>();
  const subscription = new Set<(previous: KusSubscriptionState, current: KusSubscriptionState) => void>();
  const add = <T>(set: Set<T>, value: T) => {
    set.add(value);
    return () => void set.delete(value);
  };
  const kus: KusApi = {
    initialize: (config) => void calls.push(`initialize ${JSON.stringify(config)}`),
    setConsentRequired: (value) => void calls.push(`consentRequired ${value}`),
    setConsentGiven: (value) => void calls.push(`consentGiven ${value}`),
    setLogLevel: (level) => void calls.push(`logLevel ${level}`),
    login: (id, auth) => void calls.push(`login ${id} ${auth}`),
    logout: () => void calls.push("logout"),
    getExternalId: async () => "u1",
    setLanguage: (language) => void calls.push(`language ${language}`),
    addTag: (key, value) => void calls.push(`tag ${key}=${value}`),
    addTags: (values) => void calls.push(`tags ${JSON.stringify(values)}`),
    removeTag: (key) => void calls.push(`untag ${key}`),
    removeTags: (keys) => void calls.push(`untags ${keys}`),
    getTags: async () => ({ a: "1" }),
    getSubscriptionId: async () => "7",
    getPushToken: async () => "tok",
    getOptedIn: async () => true,
    optIn: () => void calls.push("optIn"),
    optOut: () => void calls.push("optOut"),
    hasPermission: async () => true,
    canRequestPermission: async () => false,
    permissionNative: async () => 2,
    requestPermission: async (fallback) => (calls.push(`request ${fallback}`), true),
    registerForProvisionalAuthorization: async () => true,
    addClickListener: (listener) => add(clicks, listener),
    addForegroundListener: (listener) => add(foreground, listener),
    addPermissionObserver: (observer) => add(permission, observer),
    addSubscriptionObserver: (observer) => add(subscription, observer),
    clearAll: () => void calls.push("clearAll"),
    removeNotification: (id) => void calls.push(`remove ${id}`),
    removeGroupedNotifications: (group) => void calls.push(`removeGroup ${group}`),
    liveActivities: {
      enter: (id, token) => void calls.push(`la.enter ${id} ${token}`),
      exit: (id) => void calls.push(`la.exit ${id}`),
      setPushToStartToken: (type, token) => void calls.push(`la.pushToStart ${type} ${token}`),
      removePushToStartToken: (type) => void calls.push(`la.removePushToStart ${type}`),
      setupDefault: (options) => void calls.push(`la.setupDefault ${JSON.stringify(options ?? {})}`),
      startDefault: (id, attributes, content) => void calls.push(`la.startDefault ${id} ${JSON.stringify(attributes)} ${JSON.stringify(content)}`),
    },
  };
  return { kus, calls, clicks, foreground, permission, subscription };
}

const notification: KusNotification = {
  notificationId: "n1",
  title: "Başlık",
  subtitle: null,
  body: null,
  url: "app://siparis/42",
  imageUrl: "https://ornek.com/a.png",
  data: { siparis: "42" },
  androidNotificationId: 12,
  rawPayload: { kus_nid: "n1" },
};

/** Kus'un ön plan olayı: gösterilip gösterilmediğini kaydeder. */
function foregroundEvent() {
  const state = { prevented: false, displayed: 0 };
  const event: KusForegroundEvent = {
    notification,
    preventDefault: () => void (state.prevented = true),
    display: () => void state.displayed++,
  };
  return { event, state };
}

describe("OneSignal katmanı", () => {
  test("initialize ve login Kus'a gider; kullanıcı değişikliği dinleyiciye ulaşır", () => {
    const { kus, calls } = fakeKus();
    const OneSignal = createOneSignal(kus);
    const changes: unknown[] = [];
    OneSignal.User.addEventListener("change", (state) => changes.push(state));

    OneSignal.initialize("app");
    OneSignal.initialize("app", { apiUrl: "https://k", publicKey: "kus_pub_x" });
    OneSignal.login("u1");
    OneSignal.setExternalUserId("u2", "imza");
    OneSignal.logout();

    expect(calls).toEqual([
      'initialize {"appId":"app"}',
      'initialize {"appId":"app","apiUrl":"https://k","publicKey":"kus_pub_x"}',
      "login u1 undefined",
      "login u2 imza",
      "logout",
    ]);
    expect(changes).toEqual([
      { current: { onesignalId: null, externalId: "u1" } },
      { current: { onesignalId: null, externalId: "u2" } },
      { current: { onesignalId: null, externalId: null } },
    ]);
  });

  test("tıklama OneSignal biçiminde gelir; v4 handler da aynı tıklamayı alır", () => {
    const { kus, clicks } = fakeKus();
    const OneSignal = createOneSignal(kus);
    const v5: unknown[] = [];
    const v4: unknown[] = [];
    const listener = (event: unknown) => v5.push(event);
    OneSignal.Notifications.addEventListener("click", listener);
    OneSignal.Notifications.addEventListener("click", listener);
    OneSignal.setNotificationOpenedHandler((event) => v4.push(event.action));

    for (const click of [...clicks]) click({ notification, url: notification.url });

    expect(v5).toHaveLength(1);
    expect(v5[0]).toMatchObject({
      result: { url: "app://siparis/42" },
      notification: {
        notificationId: "n1",
        title: "Başlık",
        body: "",
        additionalData: { siparis: "42" },
        launchURL: "app://siparis/42",
        bigPicture: "https://ornek.com/a.png",
        androidNotificationId: 12,
      },
    });
    expect(v4).toEqual([{ type: 0, actionId: undefined }]);

    OneSignal.Notifications.removeEventListener("click", listener);
    expect(clicks.size).toBe(1);
  });

  test("foregroundWillDisplay: preventDefault gösterimi durdurur, display sonradan gösterir", () => {
    const { kus, foreground } = fakeKus();
    const OneSignal = createOneSignal(kus);
    let later: (() => void) | undefined;
    OneSignal.Notifications.addEventListener("foregroundWillDisplay", (event) => {
      event.preventDefault();
      later = () => event.getNotification().display();
    });

    const { event, state } = foregroundEvent();
    for (const listener of [...foreground]) listener(event);
    expect(state).toEqual({ prevented: true, displayed: 0 });

    later!();
    expect(state.displayed).toBe(1);
  });

  test("v4 foreground handler: complete() göstermez, çağrılmazsa süre sonunda gösterilir", () => {
    const { kus, foreground } = fakeKus();
    const timers: (() => void)[] = [];
    const OneSignal = createOneSignal(kus, { setTimer: (callback, ms) => (expect(ms).toBe(V4_FOREGROUND_TIMEOUT_MS), timers.push(callback)) });

    OneSignal.setNotificationWillShowInForegroundHandler((received) => received.complete());
    const hidden = foregroundEvent();
    for (const listener of [...foreground]) listener(hidden.event);
    timers.forEach((run) => run());
    expect(hidden.state).toEqual({ prevented: true, displayed: 0 });

    OneSignal.setNotificationWillShowInForegroundHandler(() => {});
    expect(foreground.size).toBe(1);
    const late = foregroundEvent();
    for (const listener of [...foreground]) listener(late.event);
    expect(late.state.displayed).toBe(0);
    timers.forEach((run) => run());
    expect(late.state.displayed).toBe(1);
  });

  test("izin ve abonelik değişiklikleri; eski eşzamanlı okumalar son durumu verir", async () => {
    const { kus, permission, subscription } = fakeKus();
    const OneSignal = createOneSignal(kus);
    const seen: unknown[] = [];
    OneSignal.Notifications.addEventListener("permissionChange", (granted) => seen.push(granted));
    OneSignal.User.pushSubscription.addEventListener("change", (state) => seen.push(state.current.id));

    for (const observer of [...permission]) observer(true);
    const current = { id: "9", token: "t", optedIn: true };
    for (const observer of [...subscription]) observer({ id: null, token: null, optedIn: false }, current);

    expect(seen).toEqual([true, "9"]);
    expect(OneSignal.Notifications.hasPermission()).toBe(true);
    expect(OneSignal.User.pushSubscription.getPushSubscriptionId()).toBe("9");
    expect(await OneSignal.getDeviceState()).toMatchObject({ userId: "7", pushToken: "tok", isSubscribed: true, hasNotificationPermission: true });
  });

  test("desteklenmeyen çağrı hata fırlatmaz ve bir kez uyarır", async () => {
    const { kus } = fakeKus();
    const warnings: string[] = [];
    const OneSignal = createOneSignal(kus, { warn: (message) => warnings.push(message) });

    OneSignal.InAppMessages.addTrigger("a", "1");
    OneSignal.InAppMessages.addTrigger("b", "2");
    OneSignal.User.addEmail("a@b.c");
    expect(await OneSignal.Location.isShared()).toBe(false);
    expect(await OneSignal.User.getOnesignalId()).toBeNull();

    expect(warnings).toHaveLength(3);
    expect(warnings[0]).toContain("InAppMessages");
  });
});

describe("Live Activity", () => {
  test("LiveActivities çağrıları Kus'a gider, uyarı yok", () => {
    const { kus, calls } = fakeKus();
    const warnings: string[] = [];
    const OneSignal = createOneSignal(kus, { warn: (message) => warnings.push(message) });
    OneSignal.LiveActivities.enter("a1", "t1");
    OneSignal.LiveActivities.exit("a1");
    OneSignal.LiveActivities.setPushToStartToken("SiparisAttributes", "p1");
    OneSignal.LiveActivities.removePushToStartToken("SiparisAttributes");
    OneSignal.LiveActivities.setupDefault({ enablePushToStart: false });
    OneSignal.LiveActivities.startDefault("a2", { no: "42" }, { message: { en: "Merhaba" } });
    expect(calls).toEqual([
      "la.enter a1 t1",
      "la.exit a1",
      "la.pushToStart SiparisAttributes p1",
      "la.removePushToStart SiparisAttributes",
      'la.setupDefault {"enablePushToStart":false}',
      'la.startDefault a2 {"no":"42"} {"message":{"en":"Merhaba"}}',
    ]);
    expect(warnings).toEqual([]);
  });

  test("v4 enterLiveActivity / exitLiveActivity handler'ı çağırır", () => {
    const { kus, calls } = fakeKus();
    const OneSignal = createOneSignal(kus);
    const results: unknown[] = [];
    OneSignal.enterLiveActivity("a1", "t1", (result: unknown) => results.push(result));
    OneSignal.exitLiveActivity("a1", (result: unknown) => results.push(result));
    expect(calls).toEqual(["la.enter a1 t1", "la.exit a1"]);
    expect(results).toEqual([{ success: true }, { success: true }]);
  });
});

describe("createLiveActivities", () => {
  function fakeNative() {
    const calls: string[] = [];
    return {
      calls,
      native: {
        liveActivityEnter: (id: string, token: string) => void calls.push(`enter ${id} ${token}`),
        liveActivityExit: (id: string) => void calls.push(`exit ${id}`),
        liveActivitySetPushToStartToken: (type: string, token: string) => void calls.push(`pushToStart ${type} ${token}`),
        liveActivityRemovePushToStartToken: (type: string) => void calls.push(`removePushToStart ${type}`),
        liveActivitySetupDefault: (start: boolean, update: boolean) => void calls.push(`setupDefault ${start} ${update}`),
        liveActivityStartDefault: (id: string, attributes: object, content: object) =>
          void calls.push(`startDefault ${id} ${JSON.stringify(attributes)} ${JSON.stringify(content)}`),
      },
    };
  }

  test("iOS'ta native'e gider; setupDefault varsayılanları açık", () => {
    const { native, calls } = fakeNative();
    const live = createLiveActivities("ios", native);
    live.enter("a1", "t1");
    live.setupDefault();
    live.setupDefault({ enablePushToUpdate: false });
    expect(calls).toEqual(["enter a1 t1", "setupDefault true true", "setupDefault true false"]);
  });

  test("Android'de Live Activity çağrıları etkisiz", () => {
    const { native, calls } = fakeNative();
    const live = createLiveActivities("android", native);
    live.enter("a1", "t1");
    live.exit("a1");
    live.setPushToStartToken("T", "p");
    live.removePushToStartToken("T");
    live.setupDefault();
    live.startDefault("a1", {}, {});
    expect(calls).toEqual([]);
  });
});
