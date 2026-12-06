import Foundation
import ObjectiveC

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

    static func doubleProperty(_ obj: NSObject, _ key: String) -> Double? {
        (getProperty(obj, key) as? NSNumber)?.doubleValue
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
