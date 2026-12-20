import SwiftUI
import PhotosUI

/// 【v2.15.0】导航定位点图标管理器。
/// 开窗中心的自绘定位点（LocalHeadingPuck）默认显示内置火箭图标，
/// 玩家可从相册上传自己的图片作为定位点贴图。
/// 图片落盘到 App Documents，UserDefaults 只存"是否用自定义"标记，避免直接塞大图。
final class PuckIconManager: ObservableObject {
    static let shared = PuckIconManager()

    /// 0=内置火箭 1=玩家自定义图片
    @Published var useCustom: Bool {
        didSet { UserDefaults.standard.set(useCustom, forKey: useCustomKey) }
    }
    /// 玩家上传的自定义图片（内存缓存，持久化在文件里）
    @Published var customImage: UIImage?
    /// 图标是否随手机朝向旋转：火箭默认转（指向行进方向），自定义头像默认不转
    @Published var rotateWithHeading: Bool {
        didSet { UserDefaults.standard.set(rotateWithHeading, forKey: rotateKey) }
    }

    private let fileName = "gpstracker_puck.png"
    private let useCustomKey = "gpstracker.puck.useCustom"
    private let rotateKey = "gpstracker.puck.rotate"
    private var fileURL: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent(fileName)
    }

    init() {
        useCustom = UserDefaults.standard.bool(forKey: useCustomKey)
        // 首次升级默认旋转（火箭指向行进方向）；用 object(forKey:) 区分"没设过"
        if let r = UserDefaults.standard.object(forKey: rotateKey) as? Bool {
            rotateWithHeading = r
        } else {
            rotateWithHeading = true
        }
        load()
    }

    /// 内置火箭图标（多路径回退，兼容 folder reference / asset catalog 两种打包方式）
    static var builtinRocket: UIImage? {
        if let img = UIImage(named: "puck_rocket") { return img }
        if let url = Bundle.main.url(forResource: "puck_rocket", withExtension: "png"),
           let img = UIImage(contentsOfFile: url.path) { return img }
        return nil
    }

    /// 【v2.18.46】原创卡通橘猫车标（卡通皮肤开启时使用）
    static var builtinCuteCat: UIImage? {
        if let img = UIImage(named: "puck_cat") { return img }
        if let url = Bundle.main.url(forResource: "puck_cat", withExtension: "png"),
           let img = UIImage(contentsOfFile: url.path) { return img }
        return nil
    }

    /// 当前应显示的定位点图标：
    /// 玩家自定义图优先；否则卡通皮肤开启时用当前主题车标（橘猫/水豚/兔子）；再否则内置火箭。
    var currentImage: UIImage? {
        if useCustom, let img = customImage { return img }
        if AppSettings.shared.cuteSkinEnabled, let img = AppSettings.shared.cuteSkinStyle.puckImage { return img }
        return Self.builtinRocket
    }

    var hasCustom: Bool { customImage != nil }

    /// 保存玩家上传的图片并立即切换到自定义
    func save(_ img: UIImage) {
        guard let data = img.pngData(), let url = fileURL else { return }
        try? data.write(to: url, options: .atomic)
        useCustom = true
        UserDefaults.standard.set(true, forKey: useCustomKey)
        // 自定义图多为头像/图案，默认不随方向旋转，避免头像乱转；设置里可手动打开
        rotateWithHeading = false
        UserDefaults.standard.set(false, forKey: rotateKey)
        DispatchQueue.main.async { self.customImage = img }
    }

    /// 切回内置火箭（保留已上传的图，方便再切回来）
    func useBuiltin() {
        useCustom = false
        UserDefaults.standard.set(false, forKey: useCustomKey)
        rotateWithHeading = true
        UserDefaults.standard.set(true, forKey: rotateKey)
    }

    /// 删除自定义图片并回到内置火箭
    func clear() {
        if let url = fileURL { try? FileManager.default.removeItem(at: url) }
        useCustom = false
        UserDefaults.standard.set(false, forKey: useCustomKey)
        DispatchQueue.main.async { self.customImage = nil }
    }

    private func load() {
        guard let url = fileURL,
              let data = try? Data(contentsOf: url),
              let img = UIImage(data: data) else { return }
        customImage = img
    }
}

/// 定位点图标图片选择器（PHPicker，iOS 14+ 无需相册权限）
struct PuckImagePicker: UIViewControllerRepresentable {
    @Binding var pickedImage: UIImage?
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
        let parent: PuckImagePicker
        init(_ parent: PuckImagePicker) { self.parent = parent }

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
