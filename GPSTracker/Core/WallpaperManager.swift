import SwiftUI
import PhotosUI

/// 壁纸管理器：用户上传的自定义图片，只用于背景遮罩层。
/// 图片存到 App Documents 目录，文件名记在 UserDefaults，避免 UserDefaults 直接塞大图。
final class WallpaperManager: ObservableObject {
    static let shared = WallpaperManager()

    @Published var image: UIImage?

    private let fileName = "gpstracker_wallpaper.jpg"
    private let key = "gpstracker.wallpaper"
    private var fileURL: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent(fileName)
    }

    init() { load() }

    /// 是否有可用壁纸
    var hasImage: Bool { image != nil }

    func save(_ img: UIImage) {
        guard let data = img.jpegData(compressionQuality: 0.86), let url = fileURL else { return }
        try? data.write(to: url, options: .atomic)
        UserDefaults.standard.set(fileName, forKey: key)
        DispatchQueue.main.async { self.image = img }
    }

    func clear() {
        if let url = fileURL { try? FileManager.default.removeItem(at: url) }
        UserDefaults.standard.removeObject(forKey: key)
        DispatchQueue.main.async { self.image = nil }
    }

    private func load() {
        guard UserDefaults.standard.string(forKey: key) != nil,
              let url = fileURL,
              let data = try? Data(contentsOf: url),
              let img = UIImage(data: data) else { return }
        image = img
    }
}

/// PHPicker 图片选择器（iOS 14+，无需相册权限）
struct WallpaperPicker: UIViewControllerRepresentable {
    @Binding var pickedImage: UIImage?
    /// 【v2.11.2】选完图的回调：立即落盘 + 生效，不依赖 onChange（UIImage 不 Equatable）。
    var onPick: ((UIImage) -> Void)? = nil

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var cfg = PHPickerConfiguration()
        cfg.filter = .images
        cfg.selectionLimit = 1
        let vc = PHPickerViewController(configuration: cfg)
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: WallpaperPicker
        init(_ parent: WallpaperPicker) { self.parent = parent }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard let provider = results.first?.itemProvider,
                  provider.canLoadObject(ofClass: UIImage.self) else { return }
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                guard let img = object as? UIImage else { return }
                DispatchQueue.main.async {
                    self.parent.pickedImage = img
                    self.parent.onPick?(img)
                }
            }
        }
    }
}
