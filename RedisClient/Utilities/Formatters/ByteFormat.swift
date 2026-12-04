import Foundation

/// One byte-size format for the whole app: whole bytes below 1 KB, then one
/// decimal ("512 B", "4.2 KB", "1.3 MB"). Binary units (1 KB = 1024 B).
enum ByteFormat {
    static func string(_ bytes: Int64) -> String {
        guard bytes >= 1024 else { return "\(max(bytes, 0)) B" }
        let units = ["KB", "MB", "GB", "TB"]
        var value = Double(bytes) / 1024
        var i = 0
        while value >= 1024 && i < units.count - 1 {
            value /= 1024
            i += 1
        }
        return String(format: "%.1f %@", value, units[i])
    }

    static func string(_ bytes: Int) -> String { string(Int64(bytes)) }
}
