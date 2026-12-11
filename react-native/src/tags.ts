import { TAG_LIMITS } from "./protocol";
import type { TagValue } from "./types";

// Cihaz etiketlerinin SDK'daki kopyası (OneSignal addTags/removeTags). Sunucu gelen etiketleri var olanlarla birleştirdiği
// için yalnızca değişiklikler gönderilir; boş metin o anahtarı siler. Kopya bellekte tutulur, uygulama kapanınca sıfırlanır:
// getTags yalnızca bu oturumda eklenenleri bilir (sunucudakiler, örn. OneSignal'den aktarılanlar, yerinde kalır).
// react-native'e bağlı değildir: Bun'da doğrudan çalıştırılabilir.

export function createTagStore(log: (message: string) => void = () => {}) {
  const tags: Record<string, string> = {};
  /** Henüz sunucuya gitmemiş değişiklikler; "" silme demektir. */
  const pending = new Map<string, string>();

  function change(key: unknown, value: string) {
    if (typeof key !== "string" || key.length === 0 || key.length > TAG_LIMITS.key) {
      log(`Geçersiz etiket anahtarı atlandı (1-${TAG_LIMITS.key} karakter olmalı): ${String(key).slice(0, 40)}`);
      return;
    }
    if (value.length > TAG_LIMITS.value) {
      log(`"${key}" etiketinin değeri ${TAG_LIMITS.value} karakterden uzun; atlandı`);
      return;
    }
    if (value === "") delete tags[key];
    else tags[key] = value;
    pending.set(key, value);
  }

  return {
    /** Etiketleri ekler veya günceller. Boş metin anahtarı siler; geçersiz anahtar ve değerler uyarıyla atlanır. */
    add(values: Record<string, TagValue>): void {
      for (const [key, value] of Object.entries(values ?? {})) {
        if (typeof value !== "string" && typeof value !== "number" && typeof value !== "boolean") {
          log(`"${key}" etiketinin değeri metin, sayı veya mantıksal değer olmalı; atlandı`);
          continue;
        }
        change(key, String(value));
      }
    },

    remove(keys: string[]): void {
      for (const key of keys ?? []) change(key, "");
    },

    /** SDK'nın bildiği etiketler (kopya). */
    get(): Record<string, string> {
      return { ...tags };
    },

    /** Sunucuya gidecek değişiklikleri alır; bir isteğe sığmayanlar sonraki kayda kalır. */
    take(): Record<string, string> | undefined {
      if (pending.size === 0) return undefined;
      const batch: Record<string, string> = {};
      for (const [key, value] of pending) {
        if (Object.keys(batch).length === TAG_LIMITS.perRequest) break;
        batch[key] = value;
        pending.delete(key);
      }
      return batch;
    },

    /** Gönderilemeyen değişiklikleri geri koyar; arada yapılmış daha yeni değişiklikler korunur. */
    restore(sent: Record<string, string>): void {
      for (const [key, value] of Object.entries(sent)) {
        if (!pending.has(key)) pending.set(key, value);
      }
    },

    get hasPending(): boolean {
      return pending.size > 0;
    },
  };
}

export type TagStore = ReturnType<typeof createTagStore>;
