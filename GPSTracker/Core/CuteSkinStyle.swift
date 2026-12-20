//
//  CuteSkinStyle.swift
//  GPSTracker
//
//  【v2.18.50】原创卡通可爱皮肤·3 套主题：
//  橘猫奶油 / 水豚青草 / 兔子蜜桃。每套含独立配色、天空色调、车标图。
//  全部为原创视觉（系统色 + emoji 渲染 + 内置抠图），非官方 IP。
//

import SwiftUI
import UIKit

enum CuteSkinStyle: String, CaseIterable, Identifiable {
    case catCream    // 橘猫奶油：奶油橘 + 薄荷绿
    case capyGrass   // 水豚青草：青草绿 + 奶油黄
    case bunnyPeach  // 兔子蜜桃：蜜桃粉 + 奶油白

    var id: String { rawValue }

    var name: String {
        switch self {
        case .catCream:   return "橘猫奶油"
        case .capyGrass:  return "水豚青草"
        case .bunnyPeach: return "兔子蜜桃"
        }
    }

    var emoji: String {
        switch self {
        case .catCream:   return "🐱"
        case .capyGrass:  return "🐹"
        case .bunnyPeach: return "🐰"
        }
    }

    var desc: String {
        switch self {
        case .catCream:   return "奶油橘盘面 · 薄荷绿电量 · 蓝天橘猫"
        case .capyGrass:  return "青草绿盘面 · 奶油黄电量 · 暖阳水豚"
        case .bunnyPeach: return "蜜桃粉盘面 · 奶油白电量 · 粉霞兔子"
        }
    }

    /// 天空图染色（colorMultiply）：white 表示原色不染
    var skyTint: Color {
        switch self {
        case .catCream:   return Color.white
        case .capyGrass:  return Color(red: 0.93, green: 1.0, blue: 0.80)
        case .bunnyPeach: return Color(red: 1.0, green: 0.83, blue: 0.90)
        }
    }

    /// 该主题的仪表盘配色
    var palette: SkinPalette {
        switch self {
        case .catCream:
            return DialSkin.cutePalette
        case .capyGrass:
            return SkinPalette(
                bezel: Color(red: 0.94, green: 0.98, blue: 0.86),
                bezelGlow: Color(red: 0.52, green: 0.78, blue: 0.34).opacity(0.45),
                rim: Color.white.opacity(0.92),
                tick: Color(red: 0.30, green: 0.45, blue: 0.20),
                bigNum: Color(red: 0.20, green: 0.34, blue: 0.14),
                unit: Color(red: 0.42, green: 0.54, blue: 0.28),
                needle: Color(red: 0.42, green: 0.72, blue: 0.28),
                battery: Color(red: 0.95, green: 0.78, blue: 0.26),
                cardBg: Color(red: 0.93, green: 0.97, blue: 0.84),
                accent: Color(red: 0.48, green: 0.74, blue: 0.30)
            )
        case .bunnyPeach:
            return SkinPalette(
                bezel: Color(red: 1.0, green: 0.93, blue: 0.94),
                bezelGlow: Color(red: 1.0, green: 0.55, blue: 0.68).opacity(0.42),
                rim: Color.white.opacity(0.95),
                tick: Color(red: 0.58, green: 0.30, blue: 0.40),
                bigNum: Color(red: 0.46, green: 0.20, blue: 0.30),
                unit: Color(red: 0.68, green: 0.44, blue: 0.54),
                needle: Color(red: 0.98, green: 0.48, blue: 0.62),
                battery: Color(red: 0.55, green: 0.80, blue: 0.92),
                cardBg: Color(red: 1.0, green: 0.94, blue: 0.95),
                accent: Color(red: 0.98, green: 0.52, blue: 0.66)
            )
        }
    }

    /// 该主题车标：橘猫用内置原创抠图 PNG，其余用 emoji 渲染成透明圆图
    var puckImage: UIImage? {
        switch self {
        case .catCream:
            return PuckIconManager.builtinCuteCat ?? Self.emojiPuck(emoji)
        case .capyGrass, .bunnyPeach:
            return Self.emojiPuck(emoji)
        }
    }

    /// 用 emoji 渲染透明背景车标（系统色，零素材依赖）
    static func emojiPuck(_ s: String, size: CGFloat = 180) -> UIImage? {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        return renderer.image { _ in
            let font = UIFont.systemFont(ofSize: size * 0.72)
            let text = s as NSString
            let attrs: [NSAttributedString.Key: Any] = [.font: font]
            let ts = text.size(withAttributes: attrs)
            text.draw(at: CGPoint(x: (size - ts.width) / 2, y: (size - ts.height) / 2),
                      withAttributes: attrs)
        }
    }
}
