import { describe, expect, test } from "bun:test";
import { existsSync } from "node:fs";
import { join } from "node:path";
import contract from "./contract.json";

// contract.json'ı sunucunun kendi tanımlarıyla (kus-bildirim/packages/core) karşılaştırır. Sunucu reposu private olduğu
// için yalnızca yerelde, bu reponun yanında (../kus-bildirim) ya da KUS_SERVER_REPO'da duruyorsa çalışır; yoksa atlanır.
// Tip uyumu (SDK'nın gönderdiği gövde sunucunun kabul ettiği gövde mi) `bun run check:server` ile denetlenir.

const serverRepo = process.env.KUS_SERVER_REPO ?? join(import.meta.dir, "../../kus-bildirim");
const coreEntry = join(serverRepo, "packages/core/src/index.ts");
const available = existsSync(coreEntry);
if (!available) console.warn(`[sözleşme] Sunucu reposu bulunamadı (${serverRepo}); sunucu karşılaştırması atlandı`);

describe.skipIf(!available)("contract.json sunucuyla aynı", async () => {
  const core = available ? await import(coreEntry) : undefined;

  test("push verisindeki Kuş alanları", () => {
    expect(contract.dataKeys).toEqual(core.KUS_DATA_KEYS);
    expect(contract.silentSound).toBe(core.KUS_SILENT_SOUND);
    expect(contract.iosCategory).toBe(core.KUS_IOS_CATEGORY);
  });

  test("platformlar ve olay türleri", () => {
    expect(contract.platforms).toEqual([...core.PLATFORMS]);
    expect(contract.reportedEventTypes).toEqual([...core.REPORTED_EVENT_TYPES]);
  });

  test("sınırlar", () => {
    expect(contract.limits.subscription).toEqual(core.LIMITS.subscription);
    expect(contract.limits.tags).toEqual({
      key: core.AUDIENCE_LIMITS.tagKey,
      value: core.AUDIENCE_LIMITS.tagValue,
      perRequest: core.AUDIENCE_LIMITS.filters,
    });
    expect(contract.limits.eventsPerRequest).toBe(core.LIMITS.events.batch);
  });

  test("Live Activity alanı ve sınırları", () => {
    expect(contract.liveActivity.key).toBe(core.KUS_LIVE_ACTIVITY_KEY);
    const { activityId, activityType, token } = core.LIMITS.liveActivity;
    expect(contract.liveActivity.limits).toEqual({ activityId, activityType, token });
  });

  test("Android push verisi örneği sunucunun ürettiğiyle aynı", () => {
    expect(core.kusData(contract.pushDataExample.message)).toEqual(contract.pushDataExample.androidData);
  });

  test("SDK'lı Android cihazın veri mesajı örneği sunucunun ürettiğiyle aynı", () => {
    expect(core.kusNativeData(contract.nativeDataExample.message)).toEqual(contract.nativeDataExample.androidData);
  });
});
