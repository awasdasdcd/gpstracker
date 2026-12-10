//
//  DecorFromJS.swift
//  换肤台文字数据通用转换器（v2.13.0 永久根治方案）
//
//  背景：换肤台网页的文字/动效主视觉藏在三种 JS 数据里，而不是统一的 decor 字段：
//    1) MASK_SKINS[mask].decor        —— 标准声明式 JSON（paper 等）
//    2) POEM_DATA[mask].l/.r          —— 竖排两列古诗词（qinglv/shuimo/yulin...）
//    3) FLOAT_DATA[mask].ring/hero/items —— 环形歌词 / 中央大字+悬浮歌词（yanyu/xingshi/hulve）
//  旧版 App 只认第 1 种，导致每来一套新皮肤都要手写 BuiltInDecor 再重新打包。
//
//  本文件把三种格式统一转换成 GenericDecorLayer 能渲染的 DecorDoc JSON，
//  在 CustomSkin.parse() 里对任意链接/源码自动生效 —— 以后新皮肤只要网页带这些数据，
//  粘贴链接即自动带字带动效，无需再发版打包。
//
//  画布：852×393（与网页 poemContentRect / GenericDecorLayer 一致）。
//

import Foundation

// MARK: - JS 对象字面量 → 合法 JSON 的宽松清洗

enum DecorFromJS {

    /// 从 HTML 里提取 `const NAME = {...}` 的大括号配平原文（忽略字符串内括号）。
    static func objectLiteral(_ src: String, named name: String) -> String? {
        guard let range = src.range(of: "const \(name)") ?? src.range(of: "let \(name)") ?? src.range(of: "var \(name)"),
              let eq = src[range.upperBound...].firstIndex(of: "=") else { return nil }
        var i = eq
        while i < src.endIndex, src[i] != "{" { i = src.index(after: i) }
        guard i < src.endIndex else { return nil }
        return balanced(src, from: i)
    }

    /// 从 `key:` 之后（或任意位置）取第一个 { 或 [ 开始的配平片段。
    static func literalAfter(_ text: String, _ from: String.Index) -> String? {
        var i = from
        while i < text.endIndex, text[i] != "{", text[i] != "[" {
            if text[i] == "," || text[i] == "}" { return nil }
            i = text.index(after: i)
        }
        guard i < text.endIndex else { return nil }
        return balanced(text, from: i)
    }

    /// 大/中括号配平扫描（处理字符串、转义、单双引号）。
    private static func balanced(_ s: String, from start: String.Index) -> String? {
        let open = s[start]
        let close: Character = (open == "{") ? "}" : "]"
        var depth = 0, inStr = false, esc = false, quote: Character = "\""
        var i = start
        while i < s.endIndex {
            let c = s[i]
            if inStr {
                if esc { esc = false }
                else if c == "\\" { esc = true }
                else if c == quote { inStr = false }
            } else {
                if c == "\"" || c == "'" { inStr = true; quote = c }
                else if c == open { depth += 1 }
                else if c == close {
                    depth -= 1
                    if depth == 0 { return String(s[start...i]) }
                }
            }
            i = s.index(after: i)
        }
        return nil
    }

    /// JS 对象字面量 → 合法 JSON：去注释、给 key 加引号、单引号转双引号、
    /// `.95 → 0.95`、去尾逗号。网页这三张表都很规整，转换可靠。
    static func jsToJSON(_ raw: String) -> String {
        var s = raw
        s = replaceRegex(s, #"/\*.*?\*/"#, with: "", opts: [.dotMatchesLineSeparators])
        s = replaceRegex(s, #"//[^\n]*"#, with: "")
        s = replaceRegex(s, #"([{,]\s*)([A-Za-z_$][\w$]*)\s*:"#, with: #"$1\"$2\":"#)
        s = replaceRegex(s, #"'([^'\\]*(?:\\.[^'\\]*)*)'"#, with: #"\"$1\""#)
        s = replaceRegex(s, #"(?<![\w.])(\.\d+)"#, with: "0$1")
        s = replaceRegex(s, #"([-])\.(\d)"#, with: "$10.$2")
        s = replaceRegex(s, #",\s*([}\]])"#, with: "$1")
        return s
    }

    private static func replaceRegex(_ s: String, _ pattern: String, with templ: String,
                                     opts: NSRegularExpression.Options = []) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern, options: opts) else { return s }
        let ns = s as NSString
        return re.stringByReplacingMatches(in: s, options: [],
                                           range: NSRange(location: 0, length: ns.length),
                                           withTemplate: templ)
    }

    static func dict(_ raw: String?) -> [String: Any]? {
        guard let raw = raw else { return nil }
        let json = jsToJSON(raw)
        guard let data = json.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data),
              let d = obj as? [String: Any] else { return nil }
        return d
    }

    // MARK: - 小工具

    private static func num(_ v: Any?, _ def: Double = 0) -> Double {
        if let n = v as? NSNumber { return n.doubleValue }
        if let s = v as? String { return Double(s) ?? def }
        return def
    }
    private static func str(_ v: Any?, _ def: String = "") -> String { v as? String ?? def }
    private static func arr(_ v: Any?) -> [Any] { v as? [Any] ?? [] }
    private static func obj(_ v: Any?) -> [String: Any]? { v as? [String: Any] }
    private static func r2(_ x: Double) -> Double { (x * 100).rounded() / 100 }

    private static let W = 852.0
    private static let H = 393.0

    /// 动画元素字典
    private static func anim(_ type: String, _ dur: Double, _ amp: Double = 0,
                             _ phase: Double = 0, _ values: [Double]? = nil) -> [String: Any] {
        var a: [String: Any] = ["type": type]
        if dur > 0 { a["dur"] = r2(dur) }
        if amp != 0 { a["amp"] = r2(amp) }
        if phase != 0 { a["phase"] = r2(phase) }
        if let values = values { a["values"] = values.map { r2($0) } }
        return a
    }

    private static func doc(_ elements: [[String: Any]]) -> String? {
        let d: [String: Any] = ["canvas": ["w": 852, "h": 393], "elements": elements]
        guard let data = try? JSONSerialization.data(withJSONObject: d, options: []),
              let s = String(data: data, encoding: .utf8) else { return nil }
        return s
    }

    // MARK: - 主入口：按 mask 把三种数据源合成 DecorDoc JSON

    /// 优先级：标准 decor > FLOAT_DATA > POEM_DATA。
    /// 返回 nil 表示该 mask 没有可用文字数据。
    static func synthesize(forHTML html: String, mask rawMask: String) -> String? {
        var mask = rawMask
        if mask.hasPrefix("set_") { mask = String(mask.dropFirst(4)) }

        // 1) 标准 decor（MASK_SKINS[mask].decor）——最精确，直接用
        if let maskBody = objectLiteral(html, named: "MASK_SKINS"),
           let entry = entryBody(maskBody, key: mask),
           let decorRange = entry.range(of: "decor"),
           let lit = literalAfter(entry, decorRange.upperBound),
           let d = dict(lit), d["elements"] != nil {
            guard let data = try? JSONSerialization.data(withJSONObject: d, options: []),
                  let out = String(data: data, encoding: .utf8) else { return nil }
            return out
        }

        let floats = dict(objectLiteral(html, named: "FLOAT_DATA")) ?? [:]
        let poems = dict(objectLiteral(html, named: "POEM_DATA")) ?? [:]

        // 2) FLOAT_DATA（ring / hero+items）
        if let f = obj(floats[mask]), let s = fromFloat(f) { return s }
        // 3) POEM_DATA（竖排两列）
        if let p = obj(poems[mask]), let s = fromPoem(p) { return s }
        return nil
    }

    /// 从 MASK_SKINS 对象体里取某个 key 的完整条目 `{...}`。
    private static func entryBody(_ body: String, key: String) -> String? {
        let pat = "(?:^|[\\s,])\(NSRegularExpression.escapedPattern(for: key))\\s*:\\s*\\{"
        guard let re = try? NSRegularExpression(pattern: pat),
              let m = re.firstMatch(in: body, options: [],
                                    range: NSRange(location: 0, length: (body as NSString).length)) else { return nil }
        // 从匹配处往后找第一个 {，用 UTF-16 偏移定位再转 String.Index，避免中文错位
        let ns = body as NSString
        let loc = m.range.location
        var openUTF16 = loc
        let utf16 = Array(body.utf16)
        while openUTF16 < utf16.count, utf16[openUTF16] != UInt16(123) { openUTF16 += 1 } // 123 = '{'
        guard openUTF16 < utf16.count else { return nil }
        let idx = body.utf16.index(body.startIndex, offsetBy: openUTF16)
        return balanced(body, from: idx)
    }

    // MARK: - FLOAT_DATA → DecorDoc

    private static func fromFloat(_ data: [String: Any]) -> String? {
        var els: [[String: Any]] = []
        let color = str(data["color"], "#eef4e6")
        let stroke = str(data["stroke"], "#06120d")

        // 环形歌词 ring
        if let ring = obj(data["ring"]) {
            let chars = Array(str(ring["chars"]))
            let n = chars.count
            if n > 0 {
                let cx = num(ring["cx"], 50), cy = num(ring["cy"], 51)
                let rx = num(ring["rx"], 45.5), ry = num(ring["ry"], 37)
                let sd = num(ring["startDeg"], -90)
                let emin = num(ring["emMin"], 1), emax = num(ring["emMax"], 2.2)
                let opmin = num(ring["opMin"], 0.42), opmax = num(ring["opMax"], 0.96)
                for (i, ch) in chars.enumerated() {
                    let th = (sd + Double(i) * (360.0 / Double(n))) * .pi / 180
                    let x = (cx + rx * cos(th)) / 100 * W
                    let y = (cy + ry * sin(th)) / 100 * H
                    let depth = (sin(th) + 1) / 2
                    let size = 15.5 * (emin + depth * (emax - emin))
                    let op = opmin + depth * (opmax - opmin)
                    els.append([
                        "t": "text", "text": String(ch), "x": r2(x), "y": r2(y),
                        "size": r2(size), "color": color, "stroke": stroke, "sw": 1.1,
                        "weight": 600, "op": r2(min(1, max(0.2, op))), "anchor": "middle",
                        "anim": anim("opacity", r2(6.5 + Double(i % 5) * 1.1), 0, 0,
                                     [r2(max(0.2, op - 0.18)), r2(min(1, op + 0.04))])
                    ])
                }
            }
        }

        // 中央大字 hero（网页用 PNG 主标题，App 用文字还原）
        if let hero = obj(data["hero"]) {
            let hx = num(hero["x"], 50) / 100 * W
            let hy = num(hero["y"], 20) / 100 * H
            let fs = num(hero["fs"], 60)
            let title = str(hero["text"])
            if !title.isEmpty {
                els.append([
                    "t": "text", "text": title, "x": r2(hx), "y": r2(hy), "size": r2(fs),
                    "color": str(hero["color"], color), "stroke": stroke, "sw": 1.6,
                    "weight": 700, "op": 1.0, "anchor": "middle",
                    "anim": anim("opacity", 7, 0, 0, [0.92, 1.0])
                ])
            }
            let seal = str(hero["seal"])
            if !seal.isEmpty {
                els.append(["t": "seal", "text": seal,
                            "x": r2(hx + fs * 1.5), "y": r2(hy + fs * 0.6), "size": r2(fs * 0.28)])
            }
        }

        // 悬浮歌词 items
        for (i, raw) in arr(data["items"]).enumerated() {
            guard let it = obj(raw) else { continue }
            let txt = str(it["text"])
            if txt.isEmpty { continue }
            let x = num(it["x"], 50) / 100 * W
            let y = num(it["y"], 50) / 100 * H
            let size = 15.5 * num(it["em"], 1)
            let op = num(it["op"], 0.8)
            let fx = abs(num(it["fx"], 5)), fy = abs(num(it["fy"], -7))
            els.append([
                "t": "text", "text": txt, "x": r2(x), "y": r2(y), "size": r2(size),
                "color": str(it["color"], color), "stroke": str(it["stroke"], stroke),
                "sw": 1.0, "weight": 600, "op": r2(min(1, max(0.15, op))),
                "anchor": it["v"] != nil ? "start" : "middle",
                "anim": anim("float", r2(num(it["dur"], 7)), r2(max(fx, fy)), r2(Double(i) * 0.4))
            ])
        }
        return els.isEmpty ? nil : doc(els)
    }

    // MARK: - POEM_DATA → DecorDoc（竖排两列）

    private static func fromPoem(_ data: [String: Any]) -> String? {
        var els: [[String: Any]] = []
        for side in ["l", "r"] {
            guard let d = obj(data[side]) else { continue }
            let chars = Array(str(d["chars"]))
            if chars.isEmpty { continue }
            let color = str(d["color"], "#eaf6f0")
            let stroke = str(d["stroke"], "#081614")
            let rule = str(d["rule"], "#e3c074")
            let x = side == "l" ? 34.0 : W - 34.0
            let y0 = 74.0, base = 20.0, gap = 25.0
            for (i, ch) in chars.enumerated() {
                var mult = 1 + 0.10 * sin(Double(i) * 1.63 + 0.6)
                if i % 5 == 0 { mult += 0.17 }
                if i == 2 || i == 7 { mult += 0.07 }
                mult = max(0.84, min(1.27, mult))
                els.append([
                    "t": "text", "text": String(ch), "x": r2(x), "y": r2(y0 + Double(i) * gap),
                    "size": r2(base * mult), "color": color, "stroke": stroke, "sw": 1.4,
                    "weight": 600, "op": 0.95, "anchor": "middle",
                    "anim": anim("float", r2(6.5 + Double(i) * 0.2), 2.2, r2(Double(i) * 0.4))
                ])
            }
            els.append(["t": "rect", "x": r2(x - 15), "y": y0 - 12, "w": 30,
                        "h": r2(Double(chars.count) * gap + 16), "fill": color, "op": 0.055])
            let lx = side == "l" ? x - 22 : x + 22
            els.append(["t": "line", "x1": r2(lx), "y1": y0 - 16, "x2": r2(lx),
                        "y2": r2(y0 + Double(chars.count) * gap + 6),
                        "stroke": rule, "sw": 0.8, "op": 0.3])
            let seal = str(d["seal"])
            if !seal.isEmpty {
                els.append(["t": "seal", "text": seal, "x": r2(x),
                            "y": r2(y0 + Double(chars.count) * gap + 10), "size": 12])
            }
        }
        return els.isEmpty ? nil : doc(els)
    }
}
