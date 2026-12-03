import Foundation
import AppKit

/// Check GitHub Releases mới nhất khi app khởi động.
/// Nếu có bản mới hơn -> hiện dialog cho user tải về.
/// (Chưa auto-download — app unsigned nên auto-update phức tạp; xem README.)
enum UpdateChecker {

    static func check() {
        // chỉ check khi chạy dưới dạng .app bundle (tránh prompt khi dev)
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }

        guard let url = URL(string: "https://api.github.com/repos/mquand/Recess/releases/latest")
        else { return }
        var req = URLRequest(url: url)
        req.setValue("Recess-App", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 10

        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = json["tag_name"] as? String,
                  let page = json["html_url"] as? String,
                  let link = URL(string: page)
            else { return }

            let latest = tag.replacingOccurrences(of: "v", with: "")
            let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
            guard isNewer(latest, than: current) else { return }

            DispatchQueue.main.async {
                let alert = NSAlert()
                alert.messageText = "Recess \(latest) đã phát hành"
                alert.informativeText = "Bạn đang dùng bản \(current). Mở trang Releases để tải bản mới?"
                alert.alertStyle = .informational
                alert.addButton(withTitle: "Tải về")
                alert.addButton(withTitle: "Để sau")
                if alert.runModal() == .alertFirstButtonReturn {
                    NSWorkspace.shared.open(link)
                }
            }
        }.resume()
    }

    /// so sánh version "x.y.z" đơn giản
    static func isNewer(_ a: String, than b: String) -> Bool {
        func parts(_ s: String) -> [Int] {
            s.split(separator: ".").map { Int($0) ?? 0 }
        }
        let pa = parts(a), pb = parts(b)
        for i in 0..<max(pa.count, pb.count) {
            let va = i < pa.count ? pa[i] : 0
            let vb = i < pb.count ? pb[i] : 0
            if va != vb { return va > vb }
        }
        return false
    }
}
