// 排版语义探针：用 CoreText + SwiftUI(ImageRenderer) 量出 iOS 侧渲染
// 「中国电建」水印卡片时的真实文本语义，供 Android→iOS 移植对照。
//
// 为什么要这个：Android 侧行高来自 StaticLayout 的 font metrics，我们在
// Windows 上用 Skia 测到 msyh 行盒 1.32em、CJK 步进 1.00em；iOS 侧到底
// 是 1.00em 步进、行盒多少、断行差几个字，只能在这边量出来。
//
// 输出：stdout 的 METRIC/WRAP 行（CI 日志）+ out/card_macos_2x.png（视觉稿）。

import AppKit
import CoreText
import SwiftUI

// MARK: - 版式常数（逐条对应 Kotlin WatermarkRenderer.renderPowerChina）

let cardW: CGFloat = 993
let cardPad: CGFloat = cardW * 0.035          // 0.035w
let bannerH: CGFloat = cardW * 0.185          // 0.185w
let logoAreaW: CGFloat = cardW * 0.44         // 白色铭牌
let logoH: CGFloat = bannerH * 0.58
let logoLeft: CGFloat = bannerH * 0.14
let logoGap: CGFloat = cardW * 0.035
let bodyTop: CGFloat = bannerH + cardW * 0.041
let bodySize: CGFloat = cardW * 0.042         // 41.71
let bodyExtra: CGFloat = cardW * 0.028        // lineSpacingExtra
let labelCells: CGFloat = 5                   // 标签列 5 个全角
let textW: CGFloat = cardW - cardPad * 2
let radius: CGFloat = cardW * 0.035
let titleSize: CGFloat = cardW * 0.052

let brandBlue = NSColor(srgbRed: 0.098, green: 0.427, blue: 0.690, alpha: 1)   // #196DB0
let brandRed = NSColor(srgbRed: 0.788, green: 0.118, blue: 0.227, alpha: 1)    // #C91E3A
let brandBlueUI = Color(nsColor: brandBlue)
let brandRedUI = Color(nsColor: brandRed)

// MARK: - 字体

func pfFont(_ size: CGFloat, bold: Bool = false) -> CTFont {
    let candidates = bold
        ? ["PingFangSC-Semibold", "PingFangSC-Medium", "PingFangSC-Regular"]
        : ["PingFangSC-Regular", "PingFangSC-Light", "Helvetica"]
    for name in candidates {
        let f = CTFontCreateWithName(name as CFString, size, nil)
        let actual = CTFontCopyPostScriptName(f) as String
        if actual.lowercased().hasPrefix("pingfang") || actual == name {
            return f
        }
    }
    return CTFontCreateWithName("Helvetica" as CFString, size, nil)
}

func advance(_ s: String, _ f: CTFont) -> CGFloat {
    let attr = NSAttributedString(string: s, attributes: [.font: f as Any])
    let line = CTLineCreateWithAttributedString(attr)
    return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
}

/// 用 CTFramesetter 按宽度折行，返回每行文本（iOS 的真实断行）
func wrapLines(_ s: String, _ f: CTFont, width: CGFloat) -> [String] {
    let attr = NSAttributedString(string: s, attributes: [.font: f as Any])
    let fs = CTFramesetterCreateWithAttributedString(attr)
    let path = CGPath(rect: CGRect(x: 0, y: 0, width: width, height: 100_000), transform: nil)
    let frame = CTFramesetterCreateFrame(fs, CFRangeMake(0, 0), path, nil)
    guard let lines = CTFrameGetLines(frame) as? [CTLine] else { return [] }
    return lines.map { line in
        let r = CTLineGetStringRange(line)
        let start = s.index(s.startIndex, offsetBy: r.location)
        let end = s.index(s.startIndex, offsetBy: r.location + r.length)
        return String(s[start..<end])
    }
}

// MARK: - 量测

func fmt(_ v: CGFloat) -> String { String(format: "%.3f", Double(v)) }

let bodyFont = pfFont(bodySize)
let boldFont = pfFont(bodySize, bold: true)
let titleFont = pfFont(titleSize, bold: true)

let ascent = CTFontGetAscent(bodyFont)
let descent = CTFontGetDescent(bodyFont)
let leading = CTFontGetLeading(bodyFont)
let lineBox = ascent + descent + leading
let cjk = advance("国", bodyFont)
let latin = advance("2026.11.04", bodyFont)

print("METRIC font=\(CTFontCopyPostScriptName(bodyFont) as String) size=\(fmt(bodySize))")
print("METRIC cjk_advance=\(fmt(cjk)) ratio=\(fmt(cjk / bodySize))")
print("METRIC latin10_advance=\(fmt(latin)) per_char=\(fmt(latin / 10))")
print("METRIC ascent=\(fmt(ascent)) descent=\(fmt(descent)) leading=\(fmt(leading))")
print("METRIC lineBox=\(fmt(lineBox)) ratio=\(fmt(lineBox / bodySize))")
print("METRIC body_extra=\(fmt(bodyExtra)) pitch=\(fmt(lineBox + bodyExtra))")
print("METRIC text_w=\(fmt(textW)) label_w=\(fmt(bodySize * labelCells))")

// 样例行（与 Android 侧黄金图一致）
let rows: [(String, String)] = [
    ("工程部位", "西藏怒江俄米水电站可行性研究阶段物探测试"),
    ("工程内容", "ZKK36 钻孔全景数字成象"),
    ("拍摄时间", "2026.11.04 12:06"),
    ("天　　气", "晴，少云 8.7℃"),
    ("地　　址", "林芝市察瓦龙乡219国道怒江大峡谷"),
]

var totalRowsH: CGFloat = 0
for (label, value) in rows {
    let valueW = textW - bodySize * labelCells
    let lines = wrapLines(value, bodyFont, width: valueW)
    let h = CGFloat(lines.count) * lineBox + CGFloat(max(lines.count - 1, 0)) * bodyExtra
    totalRowsH += h
    print("WRAP label=\(label) lines=\(lines.count) widths=\(lines.map { fmt(advance($0, bodyFont)) })")
    for (i, l) in lines.enumerated() {
        print("WRAPLINE label=\(label) i=\(i) chars=\(l.count) text=\(l)")
    }
}

let cardH = bodyTop + totalRowsH + cardPad
print("METRIC card_h=\(fmt(cardH)) ratio=\(fmt(cardH / cardW))")

// MARK: - 视觉稿（SwiftUI 复刻，ImageRenderer 出图）

struct CardView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 顶栏：白色铭牌 + 蓝底标题
            HStack(spacing: 0) {
                ZStack(alignment: .leading) {
                    Color.white
                    // 真实工程里这里放 powerchina_logo_color.png，探针先占位
                    Rectangle()
                        .fill(brandRedUI)
                        .frame(width: logoH * 1.6, height: logoH)
                        .padding(.leading, logoLeft)
                }
                .frame(width: logoAreaW, height: bannerH)

                ZStack(alignment: .leading) {
                    brandBlueUI
                    Text("中国电建西北院")
                        .font(.custom("PingFangSC-Semibold", size: titleSize))
                        .foregroundStyle(.white)
                        .padding(.leading, logoGap)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: bannerH)
            }

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows_swift.enumerated()), id: \.offset) { _, row in
                    HStack(alignment: .top, spacing: 0) {
                        Text(row.0)
                            .font(.custom("PingFangSC-Regular", size: bodySize))
                            .foregroundStyle(Color(white: 0.10))
                            .frame(width: bodySize * labelCells, alignment: .leading)
                        Text(row.1)
                            .font(.custom("PingFangSC-Regular", size: bodySize))
                            .foregroundStyle(Color(white: 0.10))
                            .lineSpacing(bodyExtra)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.top, row.0 == rows[0].0 ? 0 : bodyExtra)
                }
            }
            .padding(.top, cardW * 0.041)
        }
        .frame(width: cardW, alignment: .leading)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    var rows_swift: [(String, String)] { rows.map { ($0.0, $0.1) } }
}

let outDir = ProcessInfo.processInfo.environment["OUT_DIR"] ?? "out"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

let renderer = ImageRenderer(content: CardView())
renderer.scale = 2
if let nsImage = renderer.nsImage,
   let tiff = nsImage.tiffRepresentation,
   let rep = NSBitmapImageRep(data: tiff),
   let png = rep.representation(using: .png, properties: [:]) {
    let url = URL(fileURLWithPath: outDir).appendingPathComponent("card_macos_2x.png")
    try? png.write(to: url)
    print("IMAGE \(url.path) size=\(rep.pixelsWide)x\(rep.pixelsHigh)")
} else {
    print("IMAGE_FAILED")
}
