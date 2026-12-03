import CoreGraphics

/// A piece of text Vision recognized, before it is grouped into lines.
public struct RecognizedFragment: Equatable, Sendable {
    public var text: String
    public var confidence: Float
    /// Normalized coordinates, origin at the bottom left (Vision's convention).
    public var boundingBox: CGRect

    public init(text: String, confidence: Float, boundingBox: CGRect) {
        self.text = text
        self.confidence = confidence
        self.boundingBox = boundingBox
    }
}

/// Groups Vision fragments into printed lines.
///
/// Receipts often leave a wide gap between an item and its price
/// ("BANANAS          1.47"), and Vision may return the two as separate
/// fragments in any order. The parsers need them on one line, so fragments
/// whose vertical centres line up are joined left to right.
public enum OCRLineAssembler {

    public static func assemble(_ fragments: [RecognizedFragment], pageIndex: Int) -> [OCRLine] {
        let fragments = fragments.filter {
            !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        // Top of the page first. Vision's y axis points up, so larger midY = higher.
        let sorted = fragments.sorted { $0.boundingBox.midY > $1.boundingBox.midY }

        var rows: [[RecognizedFragment]] = []
        for fragment in sorted {
            if let last = rows.last, belongsToRow(fragment, row: last) {
                rows[rows.count - 1].append(fragment)
            } else {
                rows.append([fragment])
            }
        }

        return rows.map { row in
            let ordered = row.sorted { $0.boundingBox.minX < $1.boundingBox.minX }
            let box = ordered.dropFirst().reduce(ordered[0].boundingBox) { $0.union($1.boundingBox) }
            return OCRLine(
                text: ordered.map { $0.text.trimmingCharacters(in: .whitespaces) }.joined(separator: " "),
                confidence: ordered.map(\.confidence).min() ?? 0,
                boundingBox: box,
                pageIndex: pageIndex
            )
        }
    }

    /// Same row if the fragment's centre is within half a line height of the
    /// row's centre. Half the smaller height is tight enough that neighbouring
    /// lines never merge, but loose enough for slightly tilted photos.
    private static func belongsToRow(_ fragment: RecognizedFragment, row: [RecognizedFragment]) -> Bool {
        let rowMidY = row.map(\.boundingBox.midY).reduce(0, +) / CGFloat(row.count)
        let rowHeight = row.map(\.boundingBox.height).reduce(0, +) / CGFloat(row.count)
        let tolerance = min(fragment.boundingBox.height, rowHeight) / 2
        return abs(fragment.boundingBox.midY - rowMidY) <= tolerance
    }
}
