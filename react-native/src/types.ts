// SDK'nın dışa açık türleri. react-native'e bağlı değildir: uyumluluk katmanı ve testler de kullanır.

export interface KusConfig {
  /** Paneldeki uygulama id'si. */
  appId: string;
  /**
   * kus_pub_ ile başlayan anahtar; uygulamaya gömülmesi güvenlidir (yalnızca cihaz kaydı ve olay bildirimi yapabilir).
   * Verilmezse AndroidManifest'teki `com.birebirsoft.kus.publicKey` meta-data'sından ve Info.plist'teki `KusPublicKey`'den okunur.
   */
  publicKey?: string;
  /** Kuş API adresi, örn. https://push.ornek.com. Verilmezse `com.birebirsoft.kus.apiUrl` / `KusApiUrl`. */
  apiUrl?: string;
}

export interface KusNotification {
  /** Kuş'taki bildirim id'si; Kuş dışından gelen bildirimde yok. */
  notificationId?: string;
  /** Android'de uygulama arka plandayken sistemin gösterdiği bildirime tıklanınca başlık ve metin iletilmez: null. */
  title: string | null;
  /** Yalnızca iOS. */
  subtitle: string | null;
  body: string | null;
  /** Gönderirken verilen url (deep link veya web adresi). Tıklanınca SDK açar (bkz. README, "Adresler"). */
  url?: string;
  imageUrl?: string;
  /** Gönderirken verilen `data`. Android'de değerler metindir (FCM); iOS'ta JSON türleriyle gelir. */
  data: Record<string, unknown>;
  /** Yalnızca Android: bildirimi SDK gösterdiyse `removeNotification` için id, göstermediyse 0. */
  androidNotificationId: number;
  /** Push verisinin tamamı (Kuş alanları dahil). */
  rawPayload: Record<string, unknown>;
}

export interface KusClickEvent {
  notification: KusNotification;
  /** Bildirim butonları için ayrılmıştır; Kuş henüz buton göndermez. */
  actionId?: string;
  url?: string;
}

/**
 * Uygulama açıkken bildirim geldi. Dinleyiciler döndükten sonra bildirim gösterilir; `preventDefault()` gösterimi
 * durdurur, `display()` sonradan gösterir. Karar Android'de 30, iOS'ta 25 sn içinde verilmezse bildirim atılır.
 */
export interface KusForegroundEvent {
  notification: KusNotification;
  preventDefault(): void;
  display(): void;
}

export interface KusSubscriptionState {
  /** Kuş abonelik id'si; cihaz ilk kez kaydolana kadar null. */
  id: string | null;
  token: string | null;
  /** Bildirim izni var ve uygulama içinden kapatılmamış. */
  optedIn: boolean;
}

/** Etiket değerleri sunucuda metin olarak tutulur; sayı ve mantıksal değerler metne çevrilir. */
export type TagValue = string | number | boolean;

/** Log seviyeleri; `setLogLevel` aynı ölçeği kullanır. */
export const LogLevel = { None: 0, Fatal: 1, Error: 2, Warn: 3, Info: 4, Debug: 5, Verbose: 6 } as const;
export type LogLevel = (typeof LogLevel)[keyof typeof LogLevel];

/** Dinlemeyi bırakır. */
export type Unsubscribe = () => void;

/** `Kus.liveActivities.setupDefault` seçenekleri; ikisi de varsayılan açık. */
export interface KusLiveActivitySetupOptions {
  /** Push-to-start token'ı (iOS 17.2+): sunucu aktiviteyi uzaktan başlatabilir. */
  enablePushToStart?: boolean;
  /** Aktivitenin güncelleme token'ı: sunucu aktiviteyi güncelleyip bitirebilir. */
  enablePushToUpdate?: boolean;
}

/** iOS Live Activity. Android'de bütün metotlar etkisizdir. */
export interface KusLiveActivitiesApi {
  /** Aktivite kimliğini güncelleme token'ıyla Kuş'a bağlar. Kimlik `/` içeremez. */
  enter(activityId: string, token: string): void;
  exit(activityId: string): void;
  /** Push-to-start token'ını widget'taki attributes türünün adıyla kaydeder. */
  setPushToStartToken(activityType: string, token: string): void;
  removePushToStartToken(activityType: string): void;
  /** Hazır `DefaultLiveActivityAttributes` türünün aktivitelerini izler ve token'larını kaydeder. */
  setupDefault(options?: KusLiveActivitySetupOptions): void;
  /** Hazır türle uygulama içinden aktivite başlatır (uygulama ön plandayken). */
  startDefault(activityId: string, attributes: Record<string, unknown>, content: Record<string, unknown>): void;
}

/** `Kus` nesnesinin yüzü; uyumluluk katmanı buna bağlıdır, testler sahtesini verir. */
export interface KusApi {
  initialize(config: KusConfig): void;
  setConsentRequired(required: boolean): void;
  setConsentGiven(given: boolean): void;
  setLogLevel(level: LogLevel): void;

  login(externalId: string, authHash?: string): void;
  logout(): void;
  getExternalId(): Promise<string | null>;
  setLanguage(language: string): void;

  addTag(key: string, value: TagValue): void;
  addTags(values: Record<string, TagValue>): void;
  removeTag(key: string): void;
  removeTags(keys: string[]): void;
  getTags(): Promise<Record<string, string>>;

  getSubscriptionId(): Promise<string | null>;
  getPushToken(): Promise<string | null>;
  getOptedIn(): Promise<boolean>;
  optIn(): void;
  optOut(): void;

  hasPermission(): Promise<boolean>;
  canRequestPermission(): Promise<boolean>;
  permissionNative(): Promise<number>;
  requestPermission(fallbackToSettings?: boolean): Promise<boolean>;
  registerForProvisionalAuthorization(): Promise<boolean>;

  addClickListener(listener: (event: KusClickEvent) => void): Unsubscribe;
  addForegroundListener(listener: (event: KusForegroundEvent) => void): Unsubscribe;
  addPermissionObserver(observer: (granted: boolean) => void): Unsubscribe;
  addSubscriptionObserver(observer: (previous: KusSubscriptionState, current: KusSubscriptionState) => void): Unsubscribe;

  clearAll(): void;
  removeNotification(androidNotificationId: number): void;
  removeGroupedNotifications(group: string): void;

  liveActivities: KusLiveActivitiesApi;
}
