import { MAX_EVENTS_PER_REQUEST, type RecordEventsRequest, type ReportedEventType } from "./protocol";

// Bildirim olaylarının (görüntülendi, tıklandı) kuyruğu. Olaylar bellekte birikir ve tek istekte gönderilir; ağ hatasında
// artan aralıklarla yeniden denenir. Hiçbir yolu host uygulamaya hata fırlatmaz ve bildirim işlemeyi bekletmez.
// react-native'e bağlı değildir: Bun'da doğrudan çalıştırılabilir.

/** Olayları gönderir ve HTTP durum kodunu döner; ağ hatasında fırlatır. */
export type PostEvents = (body: RecordEventsRequest) => Promise<number>;

export interface EventQueueOptions {
  post: PostEvents;
  /** Cihaz kaydında dönen abonelik id'si; kayıt bitmeden olaylar bekler. */
  getSubscriptionId: () => string | undefined;
  log?: (message: string, error?: unknown) => void;
  /** Testler zamanı kendileri ilerletir. */
  setTimer?: (callback: () => void, ms: number) => void;
  random?: () => number;
}

export const EVENT_QUEUE_LIMITS = {
  /** Bellekte bekleyebilecek en fazla olay; aşılınca en eskisi atılır. */
  capacity: 100,
  /** Aynı (bildirim, tür) bu kadar olay boyunca tekrar kuyruğa girmez. Sunucu da tekrarı saymaz; bu yalnızca trafiği azaltır. */
  remembered: 200,
  /** İlk denemeyle birlikte en fazla deneme; sonra olaylar atılır. Aralıklar 2 sn'den 5 dk'ya iki katına çıkar (toplam ~13 dk). */
  attempts: 10,
  baseDelayMs: 2_000,
  maxDelayMs: 5 * 60_000,
} as const;

interface PendingEvent {
  notificationId: string;
  type: ReportedEventType;
}

type Outcome = "sent" | "rejected" | "split" | "retry";

/** HTTP sonucunu karara çevirir. */
function outcomeOf(status: number, size: number): Outcome {
  if (status >= 200 && status < 300) return "sent";
  // Sunucu partideki hangi olayın tutmadığını söylemez; olaylar tek tek denenip yalnızca tutmayan atılır
  if (status === 404 && size > 1) return "split";
  if (status === 408 || status === 429 || status >= 500) return "retry";
  // Geçersiz anahtar, askıdaki organizasyon, bozuk gövde, silinmiş bildirim: tekrar denemek sonucu değiştirmez
  return "rejected";
}

export function createEventQueue(options: EventQueueOptions) {
  const { post, getSubscriptionId } = options;
  const setTimer = options.setTimer ?? ((callback, ms) => void setTimeout(callback, ms));
  const random = options.random ?? Math.random;
  const log = (message: string, error?: unknown) => {
    try {
      options.log?.(message, error);
    } catch {
      // Günlük yazılamazsa da kuyruk çalışmaya devam eder
    }
  };

  const pending: PendingEvent[] = [];
  const seen = new Set<string>();
  let failures = 0;
  let waitingRetry = false;
  /** 404 alan partinin olayları tek tek gönderilirken kalan olay sayısı. */
  let isolate = 0;
  let draining: Promise<void> | undefined;

  function trim() {
    const overflow = pending.length - EVENT_QUEUE_LIMITS.capacity;
    if (overflow > 0) {
      pending.splice(0, overflow);
      log(`Olay kuyruğu dolu; en eski ${overflow} olay atıldı`);
    }
  }

  function scheduleRetry() {
    const exponential = EVENT_QUEUE_LIMITS.baseDelayMs * 2 ** (failures - 1);
    // Aynı anda kopan cihazlar sunucuya aynı anda dönmesin
    const delay = Math.min(exponential, EVENT_QUEUE_LIMITS.maxDelayMs) * (0.5 + random() / 2);
    waitingRetry = true;
    setTimer(() => {
      waitingRetry = false;
      void flush();
    }, delay);
  }

  async function drain(): Promise<void> {
    while (pending.length > 0 && !waitingRetry) {
      const subscriptionId = getSubscriptionId();
      // Kayıt bitince flush yeniden çağrılır
      if (!subscriptionId) return;

      const batch = pending.splice(0, isolate > 0 ? 1 : MAX_EVENTS_PER_REQUEST);
      let outcome: Outcome;
      try {
        const status = await post({ events: batch.map((event) => ({ ...event, subscriptionId })) });
        outcome = outcomeOf(status, batch.length);
        if (outcome === "rejected") log(`Olaylar reddedildi: HTTP ${status}`);
      } catch (error) {
        log("Olaylar gönderilemedi", error);
        outcome = "retry";
      }

      if (outcome === "split") {
        pending.unshift(...batch);
        isolate = batch.length;
        continue;
      }
      if (outcome === "retry") {
        failures++;
        if (failures < EVENT_QUEUE_LIMITS.attempts) {
          pending.unshift(...batch);
          trim();
          scheduleRetry();
          return;
        }
        log(`${batch.length} olay ${failures} denemede gönderilemedi; atıldı`);
      }
      failures = 0;
      if (isolate > 0) isolate--;
    }
  }

  /** Bekleyen olayları gönderir. Dönen söz hiçbir zaman reddedilmez. */
  function flush(): Promise<void> {
    draining ??= drain()
      .catch((error) => log("Olay kuyruğu hatası", error))
      .finally(() => {
        draining = undefined;
      });
    return draining;
  }

  return {
    /** Olayı kuyruğa ekler; hemen döner. Kuş dışından gelen (notificationId'siz) bildirim yok sayılır. */
    add(type: ReportedEventType, notificationId: string | undefined): void {
      try {
        if (!notificationId) return;
        const key = `${notificationId}:${type}`;
        if (seen.has(key)) return;
        seen.add(key);
        if (seen.size > EVENT_QUEUE_LIMITS.remembered) seen.delete(seen.values().next().value!);
        pending.push({ notificationId, type });
        trim();
        // Gönderim bildirim işleyen kodun dışında, sonraki turda başlar
        void Promise.resolve().then(flush);
      } catch (error) {
        log("Olay kuyruğa eklenemedi", error);
      }
    },
    flush,
    /** Bekleyen olay sayısı (gönderilmekte olanlar hariç). */
    get size(): number {
      return pending.length;
    },
  };
}

export type EventQueue = ReturnType<typeof createEventQueue>;
