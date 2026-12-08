import Foundation
import ClauchiCore
#if canImport(FoundationModels)
import FoundationModels
#endif

// AI 응답이 제한 시간을 넘겼음을 검증 실패·모델 오류와 구분하기 위한 전용 에러
struct DialogueTimeout: Error {}

// 온디바이스 AI 대사 — 제한 시간 내 응답 없거나 실패하면 템플릿 폴백 (스펙 §6).
// 단, '타임아웃'은 말걸기에 한해 전용 안내 대사로 알려준다(조용한 폴백 대신).
struct FoundationModelsDialogueProvider: DialogueProviding {
    let fallback: any DialogueProviding

    // 첫 호출이 모델 로드 때문에 ~4초 걸림 (실측) — 앱 시작 시 미리 예열해
    // 이후 호출을 0.5초 수준으로 만든다
    static func warmUp() {
        #if canImport(FoundationModels)
        guard case .available = SystemLanguageModel.default.availability else { return }
        Task.detached(priority: .utility) {
            let session = LanguageModelSession(instructions: instructions)
            session.prewarm()
        }
        #endif
    }

    func line(for context: DialogueContext) async -> String {
        #if canImport(FoundationModels)
        guard case .available = SystemLanguageModel.default.availability else {
            return await fallback.line(for: context)
        }
        do {
            return try await withThrowingTaskGroup(of: String.self) { group in
                group.addTask {
                    let session = LanguageModelSession(instructions: Self.instructions)
                    // 응답 길이 상한 — 모델이 같은 말을 되풀이하며 30초 넘게 폭주하던 것을 막는다(실측)
                    let response = try await session.respond(
                        to: Self.prompt(for: context),
                        options: GenerationOptions(maximumResponseTokens: Self.maximumResponseTokens))
                    // 한글 무포함·모델 누수·과길이 출력은 nil → 폴백으로 넘김
                    guard let cleaned = AIDialogueValidator.cleanLine(response.content) else {
                        throw CancellationError()
                    }
                    return cleaned
                }
                group.addTask {
                    // 말걸기처럼 사용자가 기다리는 상황은 더 길게, 자동 발화는 짧게(스펙 §6)
                    try await Task.sleep(for: .seconds(context.situation.aiResponseTimeoutSeconds))
                    throw DialogueTimeout()   // 타임아웃은 검증 실패와 구분
                }
                guard let first = try await group.next(), !first.isEmpty else {
                    throw CancellationError()
                }
                group.cancelAll()
                return first
            }
        } catch is DialogueTimeout {
            // 타임아웃: 말걸기엔 "너무 어려웠어" 식 안내, 그 외 상황은 일반 폴백
            if let timeoutLine = fallback.timeoutLine(for: context) { return timeoutLine }
            return await fallback.line(for: context)
        } catch {
            return await fallback.line(for: context)
        }
        #else
        return await fallback.line(for: context)
        #endif
    }

    // AI 대사 가용성 사유 — 사용 가능하면 nil, 아니면 설정에 보여줄 사용자용 사유.
    // 정확한 unavailable 케이스 이름에 의존하지 않도록 available 여부만 본다(빌드 안정성).
    static func availabilityNote() -> String? {
        #if canImport(FoundationModels)
        if case .available = SystemLanguageModel.default.availability { return nil }
        return "Apple Intelligence를 쓸 수 없어 오프라인 대사로 동작 중 (설정 > Apple Intelligence 확인)"
        #else
        return "이 빌드에선 AI 대사를 쓸 수 없어 오프라인 대사로 동작 중"
        #endif
    }

    // 한 문장(최대 40자)에 넉넉한 토큰 수. 넘치는 부분은 AIDialogueValidator가 문장 단위로 잘라낸다
    static let maximumResponseTokens = 80

    static let instructions = """
        너는 맥북 노치에 사는 픽셀 다마고치 펫이다. 주인은 개발자다. \
        반말로, 한국어 한 문장(최대 40자)으로만 답한다. 이모지는 최대 1개. \
        주인을 부를 땐 주어진 호칭 하나만 쓰고, 여러 호칭을 섞지 않는다. \
        성격이 문장의 어조와 구성에 분명히 드러나게 한다. \
        따옴표나 설명 없이 대사만 출력한다.
        """

    static func prompt(for context: DialogueContext) -> String {
        let speech = SpeciesSpeech.style(for: context.species)
        // AI 경로는 죽음/졸업 상황에도 성격 힌트를 그대로 주입한다(오프라인 decorate는
        // 슬픈 상황에 데코를 생략 — 의도된 비대칭). 상황 설명이 톤을 지배하므로 충돌 없음.
        // 호칭은 해결된 단일 호칭만 지침으로 주입한다(이름+일반호칭 혼용 버그 방지).
        // 스트릭 마일스톤 상황에선 연속 일수를 프롬프트에 넣어 AI가 숫자를 언급하게 한다
        let streakInfo = context.situation == .streakMilestone && context.streakDays > 0
            ? "연속 사용 \(context.streakDays)일째. " : ""
        let variantInfo = context.variantName.isEmpty ? "" : "몸 색은 희귀한 \(context.variantName) 빛깔. "
        // 직전 대화를 넣어 말걸기가 앞 내용을 이어받게 한다 (세션을 매번 새로 만들기 때문)
        let history = context.recentExchanges.isEmpty ? ""
            : "직전 대화: " + context.recentExchanges
                .map { Self.sanitizeInput($0) }.joined(separator: " / ") + ". "
        let base = "너는 \(speech.aiHint) 말투의 \(context.petName)(Lv.\(context.level), " +
                   "포만감 \(context.satiety)/100, 기분 \(context.mood)/100). " +
                   "성격은 \(context.personality.aiHint) 말하고, 그 성격이 문장 구성에 분명히 드러나게. " +
                   context.ownerAddressHint + streakInfo + variantInfo
        if let userPrompt = context.userPrompt {
            if context.situation == .talked {
                return base + history + "주인이 너에게 건넨 말: \"\(Self.sanitizeInput(userPrompt))\". " +
                              "그 말의 내용에 구체적으로 반응하고, 자연스럽게 되묻거나 맞장구치며 " +
                              "대화를 이어가는 펫다운 한마디:"
            }
            return base + "주인이 방금 Claude에게 시킨 작업: \"\(Self.sanitizeInput(userPrompt))\". " +
                          "이 작업에 대해 펫답게 응원/반응 한마디:"
        }
        return base + "상황: \(situationDescription(context.situation)). 지금 주인에게 할 한마디:"
    }

    // 사용자 프롬프트를 모델 프롬프트에 끼우기 전 정제 — 따옴표 프레임 깨짐/줄바꿈 방지
    static func sanitizeInput(_ raw: String) -> String {
        let cleaned = raw
            .replacingOccurrences(of: "\"", with: "'")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.count > 120 ? String(cleaned.prefix(120)) : cleaned
    }

    static func situationDescription(_ situation: DialogueSituation) -> String {
        switch situation {
        case .greeting: "주인이 Claude Code 세션을 시작했다"
        case .returnGreeting: "주인이 오랜만에 돌아왔다"
        case .levelUp: "방금 레벨업했다"
        case .hatched: "방금 알에서 태어났다"
        case .evolvedToAdult: "방금 성체로 진화했다"
        case .graduated: "최종 성장을 마치고 졸업한다. 작별과 감사"
        case .died: "굶어서 죽는다. 짧은 작별 인사"
        case .hungryWarning: "배가 고프다. Claude 작업(=밥)을 부탁"
        case .criticalWarning: "굶어 죽기 직전. 긴급 호소"
        case .permissionWaiting: "Claude가 터미널에서 주인의 허락을 기다리는 중"
        case .longWorkBreak: "주인이 1시간 넘게 연속 작업 중. 휴식 권유"
        case .randomChatter: "심심해서 거는 잡담"
        case .vacationReturn: "휴가에서 막 복귀했다"
        case .petted: "주인이 쓰다듬어줘서 기분이 좋다"
        case .rerolled: "주인이 새 알을 뽑았다. 새 알의 설렘을 전한다"
        case .promptReaction: "주인이 방금 Claude에게 새 작업을 시켰다"
        case .manualFed: "주인이 직접 밥을 줬다. 기쁘고 감사하다"
        case .talked: "주인이 펫에게 말을 걸어왔다. 대화에 즐겁게 반응"
        case .streakMilestone: "주인이 여러 날 연속으로 Claude를 써서 함께한 기념일이다. 꾸준함을 축하"
        case .lateNightWork: "주인이 한밤중(새벽)에 작업을 시작했다. 밤샘을 걱정하며 건강을 챙기라고"
        case .weekendWork: "주인이 주말에 작업을 시작했다. 주말에도 일하는 걸 보고 한마디(응원 또는 쉬라고)"
        case .workMilestone: "주인과 함께한 누적 작업이 큰 숫자에 도달했다. 그동안의 노고를 축하·자랑"
        case .missionComplete: "오늘의 미션 하나를 달성해 보상을 받았다. 신나서 자랑"
        case .allMissionsComplete: "오늘의 미션을 전부 달성했다. 주인과 함께 크게 기뻐한다"
        case .rareHatched: "방금 알에서 태어났는데 몸 색이 남다른 희귀 변종이다. 자기 색을 자랑하며 첫인사"
        }
    }

}
