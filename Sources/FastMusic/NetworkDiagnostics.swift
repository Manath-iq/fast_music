import Foundation
import AVFoundation

/// Explicit, read-only check. Never prints credentials, account IDs or signed audio URLs.
enum NetworkDiagnostics {
    @MainActor static func run() async {
        let api = YandexAPI()
        var stage = "Связка ключей"
        do {
            guard try await api.restore() else {
                print("Нет сохранённого входа в Яндекс.")
                return
            }
            stage = "Аккаунт"
            let account = try await api.account()
            print("Аккаунт: OK")
            stage = "Любимые треки"
            let ids = try await api.likedIDs(user: account.id)
            print("Любимые треки: OK")
            stage = "Данные трека"
            let tracks = try await api.tracks(ids: Array(ids.prefix(10)))
            guard let track = tracks.first(where: \.available) else {
                print("Нет доступного любимого трека для проверки аудио.")
                return
            }
            stage = "Адрес аудио"
            let url = try await api.streamURL(track)
            print("Адрес аудио: OK")
            stage = "Аудиосервер"
            var request = URLRequest(url: url)
            request.setValue("bytes=0-1023", forHTTPHeaderField: "Range")
            request.timeoutInterval = 20
            let session = URLSession(configuration: .ephemeral, delegate: DiagnosticRedirectPolicy(), delegateQueue: nil)
            defer { session.invalidateAndCancel() }
            let (bytes, response) = try await session.bytes(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            var count = 0
            for try await _ in bytes {
                count += 1
                if count == 1024 { break }
            }
            print("Аудиосервер: HTTP \(status), получено \(count) байт")
            stage = "Воспроизведение"
            let player = AVPlayer(url: url)
            player.isMuted = true
            let started = Date()
            player.play()
            defer { player.pause(); player.replaceCurrentItem(with: nil) }
            for _ in 0..<40 {
                try await Task.sleep(for: .milliseconds(500))
                if let error = player.currentItem?.error { throw error }
                if player.currentTime().seconds > 0 {
                    print(String(format: "AVPlayer: OK (без звука), старт за %.2f с", Date().timeIntervalSince(started)))
                    break
                }
            }
            if player.currentTime().seconds <= 0 { print("AVPlayer: не начал воспроизведение за 20 секунд") }
            if let next = tracks.dropFirst().first(where: \.available) {
                stage = "Буферизация следующего трека"
                let buffer = NextTrackBuffer()
                buffer.prepare(next) { track in
                    let url = try await api.streamURL(track)
                    let item = AVPlayerItem(url: url)
                    item.preferredForwardBufferDuration = 5
                    return AVPlayer(playerItem: item)
                }
                for _ in 0..<40 {
                    try await Task.sleep(for: .milliseconds(500))
                    if buffer.bufferedSeconds >= 3 { break }
                }
                print(String(format: "Следующий трек: буфер %.2f с", buffer.bufferedSeconds))
                if let prepared = buffer.take(next) {
                    player.pause()
                    prepared.isMuted = true
                    let switchStarted = Date()
                    prepared.play()
                    defer { prepared.pause(); prepared.replaceCurrentItem(with: nil) }
                    for _ in 0..<100 {
                        try await Task.sleep(for: .milliseconds(50))
                        if let error = prepared.currentItem?.error { throw error }
                        if prepared.currentTime().seconds > 0 {
                            print(String(format: "Переключение на подготовленный трек: %.2f с", Date().timeIntervalSince(switchStarted)))
                            break
                        }
                    }
                    if prepared.currentTime().seconds <= 0 { print("Подготовленный трек не начал играть за 5 секунд") }
                } else { print("Следующий трек не успел подготовиться") }
                buffer.clear()
            }
            stage = "Моя волна"
            let wave = try await api.wave()
            print("Моя волна: OK")
            stage = "Адрес аудио волны"
            _ = try await api.streamURL(wave.tracks[0])
            print("Адрес аудио волны: OK")
        } catch {
            // localized descriptions of URL errors can contain signed URLs; report only domain/code.
            if let error = error as? MusicError { print("\(stage): \(error.localizedDescription)") }
            else { let error = error as NSError; print("\(stage): \(error.domain) (\(error.code))") }
        }
    }
}

private final class DiagnosticRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        guard let url = request.url else { completionHandler(nil); return }
        print("Аудиосервер: редирект HTTP \(response.statusCode) → \(url.host ?? "—") (\(url.scheme ?? "—"))")
        completionHandler(NetworkPolicy.yandex(url) ? request : nil)
    }
}
