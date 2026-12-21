import SwiftUI

nonisolated enum BinColour: String, CaseIterable {
    case black, blue, brown, unknown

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

nonisolated extension CollectionDay {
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

    var compactBinName: String {
        let bins = colours
        guard let first = bins.first, first != .unknown else { return "Bins" }
        let name = first.rawValue.capitalized
        return bins.count == 1 ? name : "\(name) +\(bins.count - 1)"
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
