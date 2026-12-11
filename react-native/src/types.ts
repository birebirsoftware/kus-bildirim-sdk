// SDK'nın dışa açık tipleri. react-native'e bağlı değildir: OneSignal uyumluluk katmanı (onesignal.ts) ve testler de kullanır.

export interface KusConfig {
  /** Paneldeki uygulama id'si. */
  appId: string;
  /** kus_pub_ ile başlayan anahtar. Uygulamaya gömülmesi güvenlidir: yalnızca cihaz kaydı ve olay bildirimi yapabilir. */
  publicKey: string;
  /** Kuş API adresi, örn. https://push.birebirsoft.com */
  apiUrl: string;
  /** Uygulama açıkken gelen bildirim de banner olarak gösterilsin mi. Varsayılan: evet. */
  showInForeground?: boolean;
}

export interface KusNotification {
  /** Kuş'taki bildirim id'si; Kuş dışından gelen bildirimlerde yoktur. */
  notificationId?: string;
  /**
   * Android'de uygulama kapalıyken sistem çubuğundan açılan bildirimde null gelir (FCM yalnızca veri alanını iletir).
   * Tıklamada ne yapılacağına url ve data ile karar verin.
   */
  title: string | null;
  body: string | null;
  /** Gönderirken verilen url (deep link). */
  url?: string;
  /** Gönderirken verilen ek veriler. */
  data: Record<string, unknown>;
}

/**
 * Uygulama açıkken gelen bildirimin gösterilip gösterilmeyeceğine karar verir. 3 sn içinde karar verilmezse
 * expo-notifications bildirimi gösterir.
 */
export type ForegroundHandler = (notification: KusNotification) => boolean | Promise<boolean>;

/** Etiket değerleri sunucuda metin olarak tutulur; sayı ve mantıksal değerler metne çevrilir. */
export type TagValue = string | number | boolean;
