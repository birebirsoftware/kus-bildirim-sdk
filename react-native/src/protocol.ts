// SDK'nın Kuş API'siyle ve push verisiyle konuşma biçimi. SDK sunucu paketlerini import etmez; bu dosya react-native'e
// bağlı değildir. test/protocol.test.ts değerleri protocol/contract.json ile, protocol/server-types.ts gövde tiplerini
// sunucunun tanımlarıyla karşılaştırır: biri değişince test veya `bun run check:server` kırılır.

/** Kuş'un push verisine koyduğu alanlar. */
export const KUS_DATA_KEYS = {
  notificationId: "kus_nid",
  url: "kus_url",
  imageUrl: "kus_image",
} as const;

/** `POST /v1/apps/:appId/subscriptions` gövdesi. */
export interface SubscriptionRequest {
  platform: "ios" | "android";
  token: string;
  environment?: "sandbox" | "production";
  /** Verilmezse sunucudaki kullanıcı bağı korunur, `null` verilirse (çıkış) kopar. */
  externalId?: string | null;
  /** Uygulamada kullanıcı doğrulaması açıksa: sunucunuzun ürettiği `HMAC-SHA256(kimlik anahtarı, externalId)`, hex. */
  externalIdAuth?: string;
  language?: string;
  timezone?: string;
  appVersion?: string;
  osVersion?: string;
  /** Cihaz etiketleri. Sunucudakilerle birleştirilir; boş metin o anahtarı siler. */
  tags?: Record<string, string>;
  /** `false`: kullanıcı bildirimleri uygulamadan kapattı. Verilmezse kayıt cihazı yeniden etkinleştirir. */
  subscribed?: boolean;
}

/** Sunucunun etiket sınırları (anahtar ve değer uzunluğu, bir istekteki en fazla etiket). */
export const TAG_LIMITS = {
  key: 128,
  value: 255,
  perRequest: 200,
} as const;

export interface SubscriptionResponse {
  id: string;
}

/** SDK'nın bildirebildiği bildirim olayları. */
export type ReportedEventType = "displayed" | "clicked" | "dismissed";

export interface NotificationEvent {
  notificationId: string;
  subscriptionId: string;
  type: ReportedEventType;
}

/** `POST /v1/apps/:appId/events` gövdesi. */
export interface RecordEventsRequest {
  events: NotificationEvent[];
}

/** Bir istekte gönderilebilecek en fazla olay. */
export const MAX_EVENTS_PER_REQUEST = 100;

function appUrl(apiUrl: string, appId: string): string {
  return `${apiUrl.replace(/\/$/, "")}/v1/apps/${encodeURIComponent(appId)}`;
}

export function subscriptionsUrl(apiUrl: string, appId: string): string {
  return `${appUrl(apiUrl, appId)}/subscriptions`;
}

export function eventsUrl(apiUrl: string, appId: string): string {
  return `${appUrl(apiUrl, appId)}/events`;
}

/** `readKusData`'nın tersi: bildirimi yeniden göstermek için Kuş alanlarını veriye geri yazar. */
export function writeKusData(notification: { notificationId?: string; url?: string; data: Record<string, unknown> }): Record<string, unknown> {
  return {
    ...notification.data,
    ...(notification.notificationId === undefined ? {} : { [KUS_DATA_KEYS.notificationId]: notification.notificationId }),
    ...(notification.url === undefined ? {} : { [KUS_DATA_KEYS.url]: notification.url }),
  };
}

/** Push verisinden Kuş alanlarını ayıklar; kalan alanlar gönderirken verilen `data`dır. */
export function readKusData(raw: Record<string, unknown>): { notificationId?: string; url?: string; data: Record<string, unknown> } {
  const data = { ...raw };
  const take = (key: string) => {
    const value = data[key];
    delete data[key];
    return typeof value === "string" ? value : undefined;
  };
  const notificationId = take(KUS_DATA_KEYS.notificationId);
  const url = take(KUS_DATA_KEYS.url);
  take(KUS_DATA_KEYS.imageUrl);
  return { notificationId, url, data };
}
