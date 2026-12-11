import { describe, expect, test } from "bun:test";
import contract from "../../protocol/contract.json";
import * as sdk from "../src/protocol";

// SDK'nın sözleşme kopyası protocol/contract.json ile aynı kalmalı; contract.json'ı sunucuyla protocol/server.test.ts
// karşılaştırır, gövde tiplerini protocol/server-types.ts.

describe("SDK sözleşmesi", () => {
  test("push verisindeki Kuş alanları", () => {
    expect(contract.dataKeys).toEqual(sdk.KUS_DATA_KEYS);
  });

  test("olay türleri", () => {
    const sdkTypes: Record<sdk.ReportedEventType, true> = { displayed: true, clicked: true, dismissed: true };
    expect(Object.keys(sdkTypes).sort()).toEqual([...contract.reportedEventTypes].sort());
  });

  test("sınırlar", () => {
    expect(contract.limits.tags).toEqual(sdk.TAG_LIMITS);
    expect(contract.limits.eventsPerRequest).toBe(sdk.MAX_EVENTS_PER_REQUEST);
  });

  test("sunucunun Android'e yazdığı veri SDK'da aynı bildirime döner", () => {
    const { message, androidData } = contract.pushDataExample;
    expect(sdk.readKusData(androidData)).toEqual({
      notificationId: message.notificationId,
      url: message.url,
      data: { siparis: "42", adet: "3", ozel: '{"renk":"mavi"}' },
    });
  });

  test("yeniden gösterilen bildirimin verisi aynı bildirime döner", () => {
    const notification = { notificationId: "n1", url: "app://x", data: { a: "1" } };
    expect(sdk.readKusData(sdk.writeKusData(notification))).toEqual(notification);
    expect(sdk.readKusData(sdk.writeKusData({ data: { a: "1" } }))).toEqual({ notificationId: undefined, url: undefined, data: { a: "1" } });
  });
});
