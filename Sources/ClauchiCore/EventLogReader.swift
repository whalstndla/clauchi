import Foundation

// events.jsonl 오프셋 기반 tail-reader.
// 부분 줄(쓰는 중인 줄)은 다음 호출로 미루고, 파일이 줄어들면 처음부터 다시 읽는다 (스펙 §10)
public final class EventLogReader {
    public let fileURL: URL
    public private(set) var offset: UInt64

    public init(fileURL: URL, offset: UInt64 = 0) {
        self.fileURL = fileURL
        self.offset = offset
    }

    public func readNewEvents() -> [ClaudeEvent] {
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return [] }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        if size < offset { offset = 0 }   // truncate/교체 감지
        guard size > offset else { return [] }
        try? handle.seek(toOffset: offset)
        guard let data = try? handle.readToEnd(), !data.isEmpty else { return [] }
        guard let lastNewlineIndex = data.lastIndex(of: UInt8(ascii: "\n")) else { return [] }
        let completeChunk = data[data.startIndex...lastNewlineIndex]
        offset += UInt64(completeChunk.count)
        return completeChunk
            .split(separator: UInt8(ascii: "\n"))
            .compactMap { ClaudeEvent.fromJSONLine(Data($0)) }
    }

    // 로그 정리(truncate) 후 호출 — 처음부터 다시 읽게 한다 (스펙 §9)
    public func resetOffset() { offset = 0 }

    // 훅이 기록을 멈추는 파일 크기 상한 — 앱이 꺼진 채 훅만 도는 상황의 무한 증가 방지
    public static let hookWriteLimitBytes: UInt64 = 8_000_000
    // 전부 읽은 로그가 이 크기를 넘으면 비운다
    public static let compactThresholdBytes: UInt64 = 1_000_000

    // 로그를 끝까지 읽었고 크기가 임계값을 넘었으면 파일을 비우고 true.
    // 확인과 비우기 사이에 훅이 한 줄을 쓰면 그 줄은 유실될 수 있다 — 허용 범위(스펙 §9)
    @discardableResult
    public func compactIfFullyRead(thresholdBytes: UInt64 = EventLogReader.compactThresholdBytes) -> Bool {
        guard offset > thresholdBytes,
              let attributes = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
              let size = (attributes[.size] as? NSNumber)?.uint64Value,
              size == offset else { return false }
        guard (try? Data().write(to: fileURL)) != nil else { return false }
        offset = 0
        return true
    }
}
