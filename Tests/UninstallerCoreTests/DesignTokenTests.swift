import Foundation
import Testing

/// Views take every size, font and color from DesignTokens.swift.
@Suite struct DesignTokenTests {
    private static let banned: [(pattern: String, advice: String)] = [
        (#"\.padding\([^)]*\d"#, "use Space"),
        (#"spacing:\s*([1-9]|0?\.\d)"#, "use Space"),
        (#"minLength:\s*[1-9]"#, "use Space"),
        (#"\b(min|ideal|max|width|height|minWidth|maxWidth|minHeight|maxHeight|size|cornerRadius|radius):\s*[1-9]"#, "use Size"),
        (#"\.(font|foregroundStyle|foregroundColor|tint|bold|fontWeight)\("#, "use .text(role, ink)"),
        (#"\b(Color|NSColor|Font)\b"#, "use Ink or TextRole"),
        (#"\.opacity\(\s*0?\.\d"#, "use a named opacity"),
        (#"duration:\s*[0-9.]|\.(animation|spring|easeIn|easeOut|easeInOut|linear|snappy|bouncy)\b"#, "use Motion"),
        (#"\.(red|orange|yellow|green|mint|teal|cyan|blue|indigo|purple|pink|brown|gray|black|white)\b"#, "use Ink"),
        (#"\.offset\([^)]*\d|\.cornerRadius\(|cornerSize:"#, "use Size"),
        (#"\.(shadow|fixedSize)\("#, "not used: shadows add chrome, and fixedSize can push the window's content out of view"),
    ]

    private static func violations(in source: String) -> [String] {
        banned.compactMap { rule in
            source.range(of: rule.pattern, options: .regularExpression).map { "\(rule.advice): \(source[$0])" }
        }
    }

    @Test func viewsUseOnlyTokens() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Sources/AppUninstaller").standardizedFileURL
        let files = try FileManager.default.subpathsOfDirectory(atPath: sources.path)
            .filter { $0.hasSuffix(".swift") && $0 != "DesignTokens.swift" }
        #expect(files.count > 5)
        for file in files {
            let found = Self.violations(in: try String(contentsOf: sources.appendingPathComponent(file), encoding: .utf8))
            #expect(found.isEmpty, "\(file): \(found.joined(separator: "; "))")
        }
    }

    @Test(arguments: [
        ".padding(12)", ".padding(.horizontal, 16)", "HStack(spacing: 6)", ".font(.title)", ".foregroundStyle(.red)",
        ".frame(width: 20)", "Color(red: 1, green: 0, blue: 0)", ".fixedSize(horizontal: false, vertical: true)", ".opacity(0.3)",
        ".padding(\n    12\n)", ".background(.red)", ".cornerRadius(8)", ".offset(x: 4)", ".animation(.default)", "VStack(spacing: 0.5)",
    ])
    func oneOffValuesAreCaught(line: String) {
        #expect(!Self.violations(in: line).isEmpty)
    }
}
