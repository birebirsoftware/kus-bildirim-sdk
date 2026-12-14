// SDK'ların gönderdiği gövdeler sunucunun kabul ettiği gövdeler mi: `bun run check:server` ile typecheck edilir, çalıştırılmaz.
// Native SDK'ların testleri ürettikleri gövdeyi contract.json'daki örneklerle karşılaştırır; burası örnekleri sunucunun
// tipleriyle. Sunucu reposu (private) bu reponun yanında, ../kus-bildirim'de durmalıdır.
import type * as core from "../../kus-bildirim/packages/core/src";
import contract from "./contract.json";

// JSON içe aktarımında sabit değerler (platform: "ios") metin türüne genişler; sunucunun birleşim türleri de genişletilir.
type Loose<T> = { [K in keyof T]: T[K] extends string | undefined ? string | Extract<T[K], undefined> : T[K] };
// Örnekte sunucunun tanımadığı alan yok
type NoExtraKeys<A, B> = [Exclude<keyof A, keyof B>] extends [never] ? true : never;

const { android, ios } = contract.registrationExample;
export const androidBody: Loose<core.SubscriptionRequest> = android;
export const iosBody: Loose<core.SubscriptionRequest> = ios;
export const androidKeys: NoExtraKeys<typeof android, core.SubscriptionRequest> = true;
export const iosKeys: NoExtraKeys<typeof ios, core.SubscriptionRequest> = true;
export const registrationResponse: core.SubscriptionResponse = contract.registrationResponseExample;

const { tokenExample, startTokenExample } = contract.liveActivity;
export const liveActivityToken: Loose<core.LiveActivityTokenRequest> = tokenExample;
export const liveActivityStartToken: Loose<core.LiveActivityTokenRequest> = startTokenExample;
export const liveActivityTokenKeys: NoExtraKeys<typeof tokenExample, core.LiveActivityTokenRequest> = true;
export const liveActivityStartTokenKeys: NoExtraKeys<typeof startTokenExample, core.LiveActivityTokenRequest> = true;

export const events: { events: Loose<core.NotificationEvent>[] } = contract.eventsExample;
export const eventKeys: NoExtraKeys<(typeof contract.eventsExample.events)[number], core.NotificationEvent> = true;
