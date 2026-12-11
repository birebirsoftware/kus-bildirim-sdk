// SDK'ların gönderdiği gövdelerin sunucunun kabul ettiği gövdeler olduğunu tip düzeyinde denetler: `bun run check:server`.
// Sunucu reposu (private) bu reponun yanında, ../kus-bildirim'de durmalıdır. Çalıştırılmaz, yalnızca typecheck edilir.
import type * as core from "../../kus-bildirim/packages/core/src";
import type * as rn from "../react-native/src/protocol";

// React Native SDK'sının gönderdiği her gövde sunucunun kabul ettiği bir gövdedir.
export const rnSubscription: core.SubscriptionRequest = {} as rn.SubscriptionRequest;
export const rnEvents: core.RecordEventsRequest = {} as rn.RecordEventsRequest;
// Sunucunun yanıtı ve bildirdiği olay türleri SDK'nın beklediği biçimdedir.
export const rnResponse: rn.SubscriptionResponse = {} as core.SubscriptionResponse;
export const rnEventTypes: rn.ReportedEventType = {} as core.ReportedEventType;
