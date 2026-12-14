import Foundation

struct HttpResult {
    let status: Int
    let body: Data
}

enum Http {
    /// Kuş API'sine JSON gönderir ve yanıtı bekler (SDK'nın kendi sıralı kuyruğunda çağrılır). Ağ hatasında nil.
    static func post(_ url: String, publicKey: String, body: [String: Any]) -> HttpResult? {
        send(url, method: "POST", publicKey: publicKey, body: body)
    }

    static func send(_ url: String, method: String, publicKey: String, body: [String: Any]) -> HttpResult? {
        guard let target = URL(string: url), let data = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        var request = URLRequest(url: target, timeoutInterval: 15)
        request.httpMethod = method
        request.httpBody = data
        request.setValue("Bearer \(publicKey)", forHTTPHeaderField: "authorization")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        let done = DispatchSemaphore(value: 0)
        var result: HttpResult?
        URLSession.shared.dataTask(with: request) { body, response, error in
            if let http = response as? HTTPURLResponse, error == nil {
                result = HttpResult(status: http.statusCode, body: body ?? Data())
            } else if let error {
                Logger.warn("Kuş'a ulaşılamadı: \(error.localizedDescription)")
            }
            done.signal()
        }.resume()
        done.wait()
        return result
    }
}
