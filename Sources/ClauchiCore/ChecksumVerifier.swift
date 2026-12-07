import Foundation
import CryptoKit

// 업데이트 파일 무결성 확인 — 릴리스에 함께 올린 SHA-256 값과 대조 (순수 계산)
public enum ChecksumVerifier {
    public static func sha256Hex(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    // `shasum -a 256` 출력("<hex>  <파일명>") 또는 hex만 있는 텍스트에서 해시를 꺼낸다
    public static func parseChecksumFile(_ text: String) -> String? {
        guard let token = text.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" })
            .first.map({ $0.lowercased() }) else { return nil }
        let isHex = token.count == 64 && token.allSatisfy { $0.isHexDigit }
        return isHex ? token : nil
    }

    public static func matches(data: Data, checksumFileText: String) -> Bool {
        guard let expected = parseChecksumFile(checksumFileText) else { return false }
        return sha256Hex(of: data) == expected
    }
}
