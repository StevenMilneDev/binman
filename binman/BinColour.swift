import SwiftUI
import UserNotifications

enum BinColour: String, CaseIterable {
    case black, blue, brown, unknown

    var marker: String {
        switch self {
        case .black: "⚫"
        case .blue: "🔵"
        case .brown: "🟤"
        case .unknown: "🗑️"
        }
    }

    var label: String {
        self == .unknown ? "Bin" : "\(rawValue.capitalized) bin"
    }

    var tint: UIColor {
        switch self {
        case .black: .black
        case .blue: UIColor(red: 0.02, green: 0.35, blue: 0.85, alpha: 1)
        case .brown: UIColor(red: 0.52, green: 0.27, blue: 0.12, alpha: 1)
        case .unknown: .darkGray
        }
    }

    var material: String {
        switch self {
        case .black: "household waste"
        case .blue: "glass, cans, plastic and cartons"
        case .brown: "paper, card and cardboard"
        case .unknown: ""
        }
    }
}

extension CollectionDay {
    var colours: [BinColour] {
        // Council descriptions can themselves contain commas.
        let matches = BinColour.allCases.filter {
            $0 != .unknown && bins.localizedCaseInsensitiveContains($0.material)
        }
        return matches.isEmpty ? [.unknown] : matches
    }

    var binNames: String {
        colours.map(\.label).joined(separator: ", ")
    }

    func binAttachment() throws -> UNNotificationAttachment {
        let colours = colours
        let symbol = UIImage(systemName: "trash.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 180))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let png = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 300), format: format).pngData { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 300, height: 300))
            let slot = 270 / CGFloat(colours.count)
            for (index, colour) in colours.enumerated() {
                guard let icon = symbol?.withTintColor(colour.tint, renderingMode: .alwaysOriginal) else { continue }
                let scale = min(slot * 0.9 / icon.size.width, 226 / icon.size.height)
                let width = icon.size.width * scale
                let height = icon.size.height * scale
                let centre = 15 + slot * (CGFloat(index) + 0.5)
                icon.draw(in: CGRect(x: centre - width / 2, y: 150 - height / 2, width: width, height: height))
            }
        }
        // iOS takes ownership of each attachment when the request is added.
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).png")
        try png.write(to: file)
        return try UNNotificationAttachment(identifier: "bins", url: file)
    }
}

struct BinLabel: View {
    let day: CollectionDay
    @ScaledMetric private var size: CGFloat = 32

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(day.colours, id: \.self) { colour in
                Image(systemName: "trash.fill")
                    .font(.system(size: size * 0.68))
                    .foregroundStyle(Color(uiColor: colour.tint))
                    .frame(width: size, height: size)
                    .background(.white, in: RoundedRectangle(cornerRadius: 7))
            }
            Text(day.bins)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(day.binNames), \(day.bins)")
    }
}
