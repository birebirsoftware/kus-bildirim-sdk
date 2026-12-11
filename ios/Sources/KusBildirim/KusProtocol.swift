/// Kuş sunucusuyla sözleşme: push verisine Kuş'un koyduğu alanlar, bildirilebilen olay türleri ve sunucunun sınırları.
/// Değerler protocol/contract.json ile aynı kalmalı; KusProtocolTests karşılaştırır.
enum KusProtocol {
    enum DataKey {
        static let notificationId = "kus_nid"
        static let url = "kus_url"
        static let imageUrl = "kus_image"
    }

    static let reportedEventTypes = ["displayed", "clicked", "dismissed"]

    static let tagKeyMax = 128
    static let tagValueMax = 255
    static let tagsPerRequest = 200
    static let eventsPerRequest = 100
}
