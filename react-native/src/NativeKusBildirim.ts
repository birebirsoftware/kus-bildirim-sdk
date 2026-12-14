import type { CodegenTypes, TurboModule } from "react-native";
import { TurboModuleRegistry } from "react-native";

// CodegenTypes ad alanını codegen React Native 0.80'den beri tanır: paketin en düşük sürümü bu yüzden 0.80.

// Native modülün (android/, ios/) codegen sözleşmesi. Bu dosya değişince iki taraf da derlemede yeniden üretilir.

export type NativeNotification = {
  notificationId: string | null;
  title: string | null;
  subtitle: string | null;
  body: string | null;
  url: string | null;
  imageUrl: string | null;
  data: CodegenTypes.UnsafeObject;
  rawPayload: CodegenTypes.UnsafeObject;
  /** Yalnızca Android; bildirimi SDK göstermediyse 0. */
  androidNotificationId: number;
};

export type NativeClickEvent = {
  notification: NativeNotification;
  actionId: string | null;
  url: string | null;
};

export type NativeForegroundEvent = {
  /** `displayNotification` ile gösterilir; native taraf süre dolunca atar. */
  id: string;
  notification: NativeNotification;
};

export type NativeSubscriptionState = {
  id: string | null;
  token: string | null;
  optedIn: boolean;
};

export type NativeSubscriptionChange = {
  previous: NativeSubscriptionState;
  current: NativeSubscriptionState;
};

export type NativePermissionChange = {
  granted: boolean;
};

export interface Spec extends TurboModule {
  /** `publicKey` ve `apiUrl` boşsa native yapılandırmadan (AndroidManifest meta-data, Info.plist) okunur. */
  initialize(appId: string, publicKey: string, apiUrl: string): void;
  setConsentRequired(required: boolean): void;
  setConsentGiven(given: boolean): void;
  /** Log ölçeği: 0 hiçbiri … 6 ayrıntılı. */
  setLogLevel(level: number): void;

  login(externalId: string, authHash: string | null): void;
  logout(): void;
  getExternalId(): Promise<string | null>;
  setLanguage(language: string): void;

  addTags(tags: CodegenTypes.UnsafeObject): void;
  removeTags(keys: string[]): void;
  getTags(): Promise<CodegenTypes.UnsafeObject>;

  getSubscriptionId(): Promise<string | null>;
  getPushToken(): Promise<string | null>;
  getOptedIn(): Promise<boolean>;
  optIn(): void;
  optOut(): void;

  hasPermission(): Promise<boolean>;
  canRequestPermission(): Promise<boolean>;
  /** iOS `UNAuthorizationStatus` (0 belirsiz, 1 reddedildi, 2 izinli, 3 geçici, 4 süreli); Android 2 veya 1. */
  permissionNative(): Promise<number>;
  requestPermission(fallbackToSettings: boolean): Promise<boolean>;
  registerForProvisionalAuthorization(): Promise<boolean>;

  clearAll(): void;
  removeNotification(androidNotificationId: number): void;
  removeGroupedNotifications(group: string): void;

  // Live Activity (yalnızca iOS; Android'de boş)
  liveActivityEnter(activityId: string, token: string): void;
  liveActivityExit(activityId: string): void;
  liveActivitySetPushToStartToken(activityType: string, token: string): void;
  liveActivityRemovePushToStartToken(activityType: string): void;
  liveActivitySetupDefault(enablePushToStart: boolean, enablePushToUpdate: boolean): void;
  liveActivityStartDefault(activityId: string, attributes: CodegenTypes.UnsafeObject, content: CodegenTypes.UnsafeObject): void;

  /** Tıklamaları `onClick`'e göndermeye başlar; uygulama tıklamayla açıldıysa o tıklama da gelir. */
  startClickEvents(): void;
  /** true: uygulama açıkken gelen bildirim gösterilmeden `onForegroundWillDisplay`'e gelir ve JS'in kararını bekler. */
  setForegroundHandling(enabled: boolean): void;
  displayNotification(eventId: string): void;

  readonly onClick: CodegenTypes.EventEmitter<NativeClickEvent>;
  readonly onForegroundWillDisplay: CodegenTypes.EventEmitter<NativeForegroundEvent>;
  readonly onPermissionChange: CodegenTypes.EventEmitter<NativePermissionChange>;
  readonly onSubscriptionChange: CodegenTypes.EventEmitter<NativeSubscriptionChange>;
}

export default TurboModuleRegistry.getEnforcing<Spec>("KusBildirim");
