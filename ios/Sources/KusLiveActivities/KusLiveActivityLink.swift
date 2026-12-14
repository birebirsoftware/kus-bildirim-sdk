import Foundation

/// Live Activity'ye dokunulunca açılan adres. Widget adrese gönderimin Kuş id'sini ekler, uygulama açılınca SDK
/// (`Kus.LiveActivities.trackClick`) tıklamayı o gönderime yazar ve adresi temizlenmiş haliyle verir.
///
/// ```swift
/// .widgetURL(KusLiveActivityLink.url(URL(string: "uygulama://siparis/42")!, state: context.state.kus))
/// ```
public enum KusLiveActivityLink {
    /// Push verisindeki bildirim id'siyle aynı ad (`kus_nid`).
    public static let queryKey = "kus_nid"

    public static func url(_ url: URL, state: KusLiveActivityContentStateData?) -> URL {
        guard let nid = state?.nid, !nid.isEmpty,
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        // percentEncoded: mevcut parametreler çözülüp yeniden kodlanmaz (%2B, + olarak bozulmaz)
        let value = nid.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? nid
        components.percentEncodedQueryItems = (components.percentEncodedQueryItems ?? []) + [URLQueryItem(name: queryKey, value: value)]
        return components.url ?? url
    }

    public static func notificationId(in url: URL) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == queryKey }?.value
    }

    /// Kuş parametresi silinmiş adres.
    public static func stripped(_ url: URL) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.percentEncodedQueryItems, items.contains(where: { $0.name == queryKey }) else { return url }
        let rest = items.filter { $0.name != queryKey }
        components.percentEncodedQueryItems = rest.isEmpty ? nil : rest
        return components.url ?? url
    }
}
