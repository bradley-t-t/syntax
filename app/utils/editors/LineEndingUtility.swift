enum LineEndingUtility {
    static func convert(_ text: String, to ending: LineEnding) -> String {
        guard text.utf8.contains(where: { $0 == 0x0A || $0 == 0x0D }) else { return text }
        var result: [UInt8] = []
        result.reserveCapacity(text.utf8.count)
        var followsReturn = false
        for byte in text.utf8 {
            if byte == 0x0D || (byte == 0x0A && !followsReturn) {
                result.append(contentsOf: ending.rawValue.utf8)
            } else if byte != 0x0A {
                result.append(byte)
            }
            followsReturn = byte == 0x0D
        }
        return String(decoding: result, as: UTF8.self)
    }
}
