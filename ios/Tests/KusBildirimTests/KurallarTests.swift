import XCTest
@testable import KusBildirim

/// Denetimde bulunan hataların kuralları; Android'deki KurallarTest ile aynı durumlar.
final class KurallarTests: XCTestCase {
    func testAyniKayitBirGunIcindeTekrarGitmez() {
        let body: [String: Any] = ["token": "t", "platform": "ios", "language": "tr"]
        let signature = Registration.signature(body)
        XCTAssertEqual(signature, Registration.signature(["language": "tr", "platform": "ios", "token": "t"]))
        let stamp = Registration.stamp(signature, now: 1_000)
        XCTAssertTrue(Registration.isRecent(signature, stamp: stamp, now: 1_000 + Registration.refreshSeconds - 1))
        XCTAssertFalse(Registration.isRecent(signature, stamp: stamp, now: 1_000 + Registration.refreshSeconds))
        XCTAssertFalse(Registration.isRecent(Registration.signature(["token": "u"]), stamp: stamp, now: 2_000))
        XCTAssertFalse(Registration.isRecent(signature, stamp: stamp, now: 500))
        XCTAssertFalse(Registration.isRecent(signature, stamp: nil, now: 1_000))
    }

    func testKayitYanitiEtiketleriVeDurumuEsitler() throws {
        let tags = TagStore(storage: MemoryStorage(), log: { _ in })
        tags.add(["a": "1"])
        _ = tags.take()
        // Gönderilmemiş değişiklikler sunucunun halinin üstüne uygulanır
        tags.add(["b": "yeni", "eski": ""])
        let response = try XCTUnwrap(try KusProtocolTests.contract()["registrationResponseExample"] as? [String: Any])
        tags.sync(try XCTUnwrap(response["tags"] as? [String: String]).merging(["a": "1", "b": "2", "eski": "x"]) { $1 })
        XCTAssertEqual(tags.get(), ["seviye": "gold", "sehir": "Ankara", "a": "1", "b": "yeni"])

        XCTAssertFalse(Registration.optedIn(permission: true, choice: nil, serverSubscribed: response["subscribed"] as? Bool))
        XCTAssertTrue(Registration.optedIn(permission: true, choice: true, serverSubscribed: false))
        XCTAssertTrue(Registration.optedIn(permission: true, choice: nil, serverSubscribed: nil))
        XCTAssertFalse(Registration.optedIn(permission: false, choice: true, serverSubscribed: true))
    }

    func testAboneligiTanimayanSunucuYenidenKaydettirir() {
        var reRegister = 0
        let queue = EventQueue(
            storage: MemoryStorage(), post: { _ in 410 }, subscriptionId: { "7" }, canSend: { true }, schedule: { _, _ in }, log: { _ in },
            onUnknownSubscription: { reRegister += 1 }
        )
        queue.add(KusProtocol.Event.displayed, notificationId: "n1")
        XCTAssertEqual(reRegister, 1)
        XCTAssertEqual(queue.size, 0)
    }

    func testAgYokkenOlayAtilmaz() {
        var timers: [() -> Void] = []
        var online = false
        var sent = 0
        var statuses = [503]
        let queue = EventQueue(
            storage: MemoryStorage(),
            post: { _ in
                guard online else { return nil }
                if !statuses.isEmpty { return statuses.removeFirst() }
                sent += 1
                return 202
            },
            subscriptionId: { "7" },
            canSend: { true },
            schedule: { _, task in timers.append(task) },
            log: { _ in },
            random: { 1 }
        )
        queue.add(KusProtocol.Event.clicked, notificationId: "n1")
        for _ in 0..<(EventQueue.attempts * 2) { timers.removeFirst()() }
        XCTAssertEqual(queue.size, 1)
        online = true
        // Uzun kesintiden sonraki ilk sunucu hatası olayı atmaz
        timers.removeFirst()()
        XCTAssertEqual(queue.size, 1)
        timers.removeFirst()()
        XCTAssertEqual(sent, 1)
        XCTAssertEqual(queue.size, 0)
    }

    func testOnPlanKarariBirKezUygulanir() {
        let notification = Payload.parse([KusProtocol.DataKey.notificationId: "n1"], requestIdentifier: "r")
        var shown: [Bool] = []

        var event = KusForegroundEvent(notification: notification) { shown.append($0) }
        event.afterListeners()
        event.display()
        XCTAssertEqual(shown, [true], "engellenmeyen bildirim bir kez gösterilir")

        event = KusForegroundEvent(notification: notification) { shown.append($0) }
        event.preventDefault()
        event.afterListeners()
        event.display()
        event.display()
        XCTAssertEqual(shown, [true, true], "engellenip sonradan gösterilen bir kez")

        event = KusForegroundEvent(notification: notification) { shown.append($0) }
        event.preventDefault()
        event.afterListeners()
        event.expire()
        event.display()
        XCTAssertEqual(shown, [true, true, false], "süresi geçen bildirim atılır")
    }
}
