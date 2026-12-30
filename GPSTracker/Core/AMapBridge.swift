import Foundation
import ObjectiveC
import CoreGraphics

/// 通过 Objective-C 运行时访问高德 SDK，**不 import SDK 头文件**。
///
/// 这样做的好处：
/// 1. 即使 CocoaPods 拉取 AMap SDK 失败，整个工程依然能编译出可用的 App
///    （仪表盘 + 地图随时可用，巡航自动降级）。
/// 2. SDK 版本升级、方法改名都不会导致编译失败。
enum AMapBridge {

    static func hasClass(_ name: String) -> Bool {
        NSClassFromString(name) != nil
    }

    /// 取 sharedInstance / sharedServices 之类的单例
    static func sharedInstance(_ className: String, selector: String = "sharedInstance") -> NSObject? {
        guard let cls: AnyClass = NSClassFromString(className) else { return nil }
        let sel = NSSelectorFromString(selector)
        guard let m = class_getClassMethod(cls, sel) else { return nil }
        typealias F = @convention(c) (AnyObject, Selector) -> AnyObject?
        let f = unsafeBitCast(method_getImplementation(m), to: F.self)
        return f(cls as AnyObject, sel) as? NSObject
    }

    /// 通过 KVC 写属性（KVC 能正确处理 NSInteger / BOOL / 对象，perform 不能）
    @discardableResult
    static func setProperty(_ obj: NSObject, _ key: String, _ value: Any?) -> Bool {
        let setter = "set" + key.prefix(1).uppercased() + key.dropFirst() + ":"
        guard obj.responds(to: NSSelectorFromString(setter)) else { return false }
        obj.setValue(value, forKey: key)
        return true
    }

    static func getProperty(_ obj: NSObject, _ key: String) -> Any? {
        guard obj.responds(to: NSSelectorFromString(key)) else { return nil }
        return obj.value(forKey: key)
    }

    static func intProperty(_ obj: NSObject, _ key: String) -> Int? {
        (getProperty(obj, key) as? NSNumber)?.intValue
    }

    static func stringProperty(_ obj: NSObject, _ key: String) -> String? {
        getProperty(obj, key) as? String
    }

    static func doubleProperty(_ obj: NSObject, _ key: String) -> Double? {
        (getProperty(obj, key) as? NSNumber)?.doubleValue
    }

    /// 取单例，依次尝试多个选择器名（高德不同模块分别用 sharedServices / sharedInstance）
    static func sharedInstance(_ className: String, selectors: [String]) -> NSObject? {
        for s in selectors {
            if let o = sharedInstance(className, selector: s) { return o }
        }
        return nil
    }

    /// 没有单例时直接创建实例（AMapNaviManagerConfig 这类配置对象）
    static func makeInstance(_ className: String) -> NSObject? {
        guard let cls: AnyClass = NSClassFromString(className) else { return nil }
        guard let raw = class_createInstance(cls, 0) else { return nil }
        let obj = raw as AnyObject
        let initSel = NSSelectorFromString("init")
        if let m = class_getInstanceMethod(cls, initSel) {
            let imp = method_getImplementation(m)
            typealias FI = @convention(c) (AnyObject, Selector) -> AnyObject?
            if let inited = unsafeBitCast(imp, to: FI.self)(obj, initSel) as? NSObject {
                return inited
            }
        }
        return obj as? NSObject
    }

    /// 调用实例方法，参数为 NSInteger / 枚举
    @discardableResult
    static func callInstance(_ obj: NSObject, _ selName: String, _ ints: [Int] = []) -> Bool {
        let sel = NSSelectorFromString(selName)
        guard obj.responds(to: sel) else { return false }
        guard let cls = object_getClass(obj) else { return false }
        guard let m = class_getInstanceMethod(cls, sel) else { return false }
        let imp = method_getImplementation(m)
        switch ints.count {
        case 0:
            typealias F0 = @convention(c) (AnyObject, Selector) -> Void
            unsafeBitCast(imp, to: F0.self)(obj, sel)
        case 1:
            typealias F1 = @convention(c) (AnyObject, Selector, Int) -> Void
            unsafeBitCast(imp, to: F1.self)(obj, sel, ints[0])
        case 2:
            typealias F2 = @convention(c) (AnyObject, Selector, Int, Int) -> Void
            unsafeBitCast(imp, to: F2.self)(obj, sel, ints[0], ints[1])
        default:
            return false
        }
        return true
    }

    /// 类方法：两个 double 参数 -> 对象（AMapNaviPoint 的坐标构造）
    static func classDouble2(_ className: String, _ selName: String,
                             _ a: Double, _ b: Double) -> NSObject? {
        guard let cls: AnyClass = NSClassFromString(className) else { return nil }
        let sel = NSSelectorFromString(selName)
        guard let m = class_getClassMethod(cls, sel) else { return nil }
        typealias F = @convention(c) (AnyObject, Selector, Double, Double) -> AnyObject?
        return unsafeBitCast(method_getImplementation(m), to: F.self)(cls as AnyObject, sel, a, b) as? NSObject
    }

    /// 实例方法：(对象, 对象, 对象, 整数) -> 布尔（算路方法）
    @discardableResult
    static func callInstanceMix(_ obj: NSObject, _ selName: String,
                                _ a: AnyObject?, _ b: AnyObject?, _ c: AnyObject?, _ d: Int) -> Bool {
        let sel = NSSelectorFromString(selName)
        guard obj.responds(to: sel) else { return false }
        guard let cls = object_getClass(obj), let m = class_getInstanceMethod(cls, sel) else { return false }
        typealias F = @convention(c) (AnyObject, Selector, AnyObject?, AnyObject?, AnyObject?, Int) -> Bool
        return unsafeBitCast(method_getImplementation(m), to: F.self)(obj, sel, a, b, c, d)
    }

    /// 实例方法：单个 NSString 参数
    @discardableResult
    static func callInstanceString(_ obj: NSObject, _ selName: String, _ s: String) -> Bool {
        let sel = NSSelectorFromString(selName)
        guard obj.responds(to: sel) else { return false }
        guard let cls = object_getClass(obj), let m = class_getInstanceMethod(cls, sel) else { return false }
        typealias F = @convention(c) (AnyObject, Selector, NSString) -> Void
        unsafeBitCast(method_getImplementation(m), to: F.self)(obj, sel, s as NSString)
        return true
    }

    /// 实例方法：单个对象参数
    @discardableResult
    static func callInstanceObject(_ obj: NSObject, _ selName: String, _ value: AnyObject?) -> Bool {
        guard let value = value else { return false }
        let sel = NSSelectorFromString(selName)
        guard obj.responds(to: sel) else { return false }
        guard let cls = object_getClass(obj), let m = class_getInstanceMethod(cls, sel) else { return false }
        typealias F = @convention(c) (AnyObject, Selector, AnyObject) -> Void
        unsafeBitCast(method_getImplementation(m), to: F.self)(obj, sel, value)
        return true
    }

    /// 【v2.18.59】实例方法：单个 CGFloat/Double + 布尔参数（如高德 setZoomLevel:animated:）
    /// 64 位下 CGFloat 与 double ABI 一致；调用前先 responds(to:) 校验，缺方法时安全回退。
    @discardableResult
    static func callInstanceDoubleBool(_ obj: NSObject, _ selName: String,
                                       _ d: Double, _ flag: Bool) -> Bool {
        let sel = NSSelectorFromString(selName)
        guard obj.responds(to: sel) else { return false }
        guard let cls = object_getClass(obj), let m = class_getInstanceMethod(cls, sel) else { return false }
        typealias F = @convention(c) (AnyObject, Selector, Double, Bool) -> Void
        unsafeBitCast(method_getImplementation(m), to: F.self)(obj, sel, d, flag)
        return true
    }

    /// 【v2.18.51】实例方法：单个可空对象参数（setCarImage:nil 恢复默认车标）
    @discardableResult
    static func callInstanceObjectOpt(_ obj: NSObject, _ selName: String, _ value: AnyObject?) -> Bool {
        let sel = NSSelectorFromString(selName)
        guard obj.responds(to: sel) else { return false }
        guard let cls = object_getClass(obj), let m = class_getInstanceMethod(cls, sel) else { return false }
        typealias F = @convention(c) (AnyObject, Selector, AnyObject?) -> Void
        unsafeBitCast(method_getImplementation(m), to: F.self)(obj, sel, value)
        return true
    }

    /// 创建视图类实例：alloc + initWithFrame:
    static func makeView(_ className: String, frame: CGRect) -> NSObject? {
        guard let cls: AnyClass = NSClassFromString(className) else { return nil }
        guard let raw = class_createInstance(cls, 0) else { return nil }
        let sel = NSSelectorFromString("initWithFrame:")
        guard let m = class_getInstanceMethod(cls, sel) else { return nil }
        typealias F = @convention(c) (AnyObject, Selector, CGRect) -> AnyObject?
        return unsafeBitCast(method_getImplementation(m), to: F.self)(raw as AnyObject, sel, frame) as? NSObject
    }

    /// 调用带 NSInteger 参数的类方法（perform 无法正确传整数，用 IMP 直接调）
    @discardableResult
    static func callClass(_ className: String, _ selName: String, _ ints: [Int] = []) -> Bool {
        guard let cls: AnyClass = NSClassFromString(className) else { return false }
        let sel = NSSelectorFromString(selName)
        guard let m = class_getClassMethod(cls, sel) else { return false }
        let imp = method_getImplementation(m)
        switch ints.count {
        case 0:
            typealias F0 = @convention(c) (AnyObject, Selector) -> Void
            unsafeBitCast(imp, to: F0.self)(cls as AnyObject, sel)
        case 1:
            typealias F1 = @convention(c) (AnyObject, Selector, Int) -> Void
            unsafeBitCast(imp, to: F1.self)(cls as AnyObject, sel, ints[0])
        case 2:
            typealias F2 = @convention(c) (AnyObject, Selector, Int, Int) -> Void
            unsafeBitCast(imp, to: F2.self)(cls as AnyObject, sel, ints[0], ints[1])
        default:
            return false
        }
        return true
    }
}
