import type { KusLiveActivitiesApi } from "./types";

/** Native modülün Live Activity metotları (NativeKusBildirim.ts). */
export interface NativeLiveActivities {
  liveActivityEnter(activityId: string, token: string): void;
  liveActivityExit(activityId: string): void;
  liveActivitySetPushToStartToken(activityType: string, token: string): void;
  liveActivityRemovePushToStartToken(activityType: string): void;
  liveActivitySetupDefault(enablePushToStart: boolean, enablePushToUpdate: boolean): void;
  liveActivityStartDefault(activityId: string, attributes: object, content: object): void;
}

/**
 * Live Activity yalnızca iOS'ta var. Android'de çağrılar hiçbir şey yapmaz (uyarı da yazmaz): aynı JS kodu iki platformda
 * çalışır. Android'de canlı güncellenen bildirim için native bildirim kancası kullanılır (KusNotificationServiceExtension).
 */
export function createLiveActivities(os: string, native: NativeLiveActivities): KusLiveActivitiesApi {
  const ios = os === "ios";
  return {
    enter: (activityId, token) => void (ios && native.liveActivityEnter(activityId, token)),
    exit: (activityId) => void (ios && native.liveActivityExit(activityId)),
    setPushToStartToken: (activityType, token) => void (ios && native.liveActivitySetPushToStartToken(activityType, token)),
    removePushToStartToken: (activityType) => void (ios && native.liveActivityRemovePushToStartToken(activityType)),
    setupDefault: (options) =>
      void (ios && native.liveActivitySetupDefault(options?.enablePushToStart ?? true, options?.enablePushToUpdate ?? true)),
    startDefault: (activityId, attributes, content) => void (ios && native.liveActivityStartDefault(activityId, attributes, content)),
  };
}
