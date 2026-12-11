import Foundation

/// Bildirim olaylarının (görüntülendi, tıklandı, kapatıldı) kuyruğu. Olaylar kalıcı biriktirilir ve abonelik id'si
/// bilinince tek istekte gönderilir; ağ ve sunucu hatasında artan aralıklarla yeniden denenir. Bütün çağrılar SDK'nın
/// sıralı kuyruğundan yapılır.
final class EventQueue {
    static let capacity = 100
    static let remembered = 200
    /// İlk denemeyle birlikte; aralıklar 2 sn'den 5 dk'ya iki katına çıkar (toplam ~13 dk), sonra olaylar atılır.
    static let attempts = 10
    static let baseDelay: TimeInterval = 2
    static let maxDelay: TimeInterval = 300

    private struct Event: Codable {
        let notificationId: String
        let type: String
    }

    private enum Outcome { case sent, rejected, split, retry, offline }

    private let storage: KusStorage
    /// Olayları gönderir ve HTTP durum kodunu döner; ağ hatasında nil.
    private let post: ([String: Any]) -> Int?
    private let subscriptionId: () -> String?
    /// Gönderim izni (consent) ve yapılandırma hazır mı.
    private let canSend: () -> Bool
    private let schedule: (TimeInterval, @escaping () -> Void) -> Void
    private let log: (String) -> Void
    private let random: () -> Double

    private var pending: [Event] = []
    /// Aynı (bildirim, tür) bir kez kuyruğa girer. Sunucu da tekrarı saymaz; bu yalnızca trafiği azaltır.
    private var seen: [String] = []
    /// Art arda başarısız gönderimler: bekleme süresini büyütür.
    private var failures = 0
    /// Bunların sunucu hatası olanları: olay yalnızca bunlar `attempts`'e ulaşınca atılır, ağ yokken hiç atılmaz.
    private var serverFailures = 0
    private var waitingRetry = false
    /// 404 alan partinin olayları tek tek gönderilirken kalan olay sayısı.
    private var isolate = 0
    /// Sunucu partideki aboneliği tanımıyor (410): olaylar atılır, cihaz yeniden kaydolmalı.
    private let onUnknownSubscription: () -> Void

    init(
        storage: KusStorage,
        post: @escaping ([String: Any]) -> Int?,
        subscriptionId: @escaping () -> String?,
        canSend: @escaping () -> Bool,
        schedule: @escaping (TimeInterval, @escaping () -> Void) -> Void,
        log: @escaping (String) -> Void,
        random: @escaping () -> Double = { Double.random(in: 0...1) },
        onUnknownSubscription: @escaping () -> Void = {}
    ) {
        self.onUnknownSubscription = onUnknownSubscription
        self.storage = storage
        self.post = post
        self.subscriptionId = subscriptionId
        self.canSend = canSend
        self.schedule = schedule
        self.log = log
        self.random = random
        if let data = storage.get(Keys.events)?.data(using: .utf8) { pending = (try? JSONDecoder().decode([Event].self, from: data)) ?? [] }
        if let data = storage.get(Keys.eventsSeen)?.data(using: .utf8) { seen = (try? JSONDecoder().decode([String].self, from: data)) ?? [] }
    }

    /// Bekleyen olayları yazar; görülenler listesi yalnızca `add`'de değişir ve orada yazılır.
    private func save() {
        storage.put(Keys.events, (try? JSONEncoder().encode(pending)).flatMap { String(data: $0, encoding: .utf8) })
    }

    /// Artan bekleme: 2, 4, 8... sn, en çok `maxDelay`. Aynı anda kopan cihazlar sunucuya aynı anda dönmesin.
    static func backoff(failures: Int, random: Double) -> TimeInterval {
        min(baseDelay * pow(2, Double(failures - 1)), maxDelay) * (0.5 + random / 2)
    }

    /// `POST /events` gövdesi; uygulama ve Notification Service Extension aynısını gönderir.
    static func body(_ events: [(notificationId: String, type: String)], subscriptionId: String) -> [String: Any] {
        ["events": events.map { ["notificationId": $0.notificationId, "subscriptionId": subscriptionId, "type": $0.type] }]
    }

    private func trim() {
        let overflow = pending.count - Self.capacity
        if overflow > 0 {
            pending.removeFirst(overflow)
            log("Olay kuyruğu dolu; en eski \(overflow) olay atıldı")
        }
    }

    var size: Int { pending.count }

    /// Olayı kuyruğa ekler ve göndermeyi dener. Kuş dışından gelen (notificationId'siz) bildirim yok sayılır.
    func add(_ type: String, notificationId: String?) {
        guard let notificationId, !notificationId.isEmpty else { return }
        let key = "\(notificationId):\(type)"
        guard !seen.contains(key) else { return }
        seen.append(key)
        if seen.count > Self.remembered { seen.removeFirst() }
        pending.append(Event(notificationId: notificationId, type: type))
        trim()
        save()
        storage.put(Keys.eventsSeen, (try? JSONEncoder().encode(seen)).flatMap { String(data: $0, encoding: .utf8) })
        flush()
    }

    /// Bekleyen olayları gönderir; abonelik id'si yoksa kayıttan sonra yeniden çağrılır.
    func flush() {
        while !pending.isEmpty && !waitingRetry {
            guard let subscription = subscriptionId(), canSend() else { return }
            let count = min(isolate > 0 ? 1 : KusProtocol.eventsPerRequest, pending.count)
            let batch = Array(pending.prefix(count))
            pending.removeFirst(count)
            let body = Self.body(batch.map { ($0.notificationId, $0.type) }, subscriptionId: subscription)
            let outcome: Outcome
            if let status = post(body) {
                if status == 410 { onUnknownSubscription() }
                outcome = Self.outcome(status, size: batch.count)
                if outcome == .rejected { log("Olaylar reddedildi: HTTP \(status)") }
            } else {
                log("Olaylar gönderilemedi")
                outcome = .offline
            }

            switch outcome {
            case .split:
                pending.insert(contentsOf: batch, at: 0)
                isolate = batch.count
                continue
            // Ağ yokken olay atılmaz (kuyruk zaten capacity ile sınırlı); yalnızca sunucu hataları sayılır
            case .offline:
                return retryLater(batch)
            case .retry:
                serverFailures += 1
                if serverFailures < Self.attempts { return retryLater(batch) }
                log("\(batch.count) olay \(serverFailures) denemede gönderilemedi; atıldı")
            case .sent, .rejected:
                break
            }
            failures = 0
            serverFailures = 0
            if isolate > 0 { isolate -= 1 }
            save()
        }
    }

    private func retryLater(_ batch: [Event]) {
        pending.insert(contentsOf: batch, at: 0)
        trim()
        save()
        failures += 1
        scheduleRetry()
    }

    private func scheduleRetry() {
        let delay = Self.backoff(failures: failures, random: random())
        waitingRetry = true
        schedule(delay) { [weak self] in
            self?.waitingRetry = false
            self?.flush()
        }
    }

    private static func outcome(_ status: Int, size: Int) -> Outcome {
        switch status {
        case 200...299: return .sent
        // Sunucu partideki hangi olayın tutmadığını söylemez; olaylar tek tek denenip yalnızca tutmayan atılır
        case 404 where size > 1: return .split
        case 408, 429, 500...: return .retry
        // Geçersiz anahtar, askıdaki organizasyon, bozuk gövde, silinmiş bildirim: tekrar denemek sonucu değiştirmez
        default: return .rejected
        }
    }
}
