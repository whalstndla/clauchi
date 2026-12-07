import AppKit
import Observation
import ClauchiCore

extension Notification.Name {
    static let clauchiHoverChanged = Notification.Name("clauchiHoverChanged")
    static let clauchiPanelToggled = Notification.Name("clauchiPanelToggled")
}

// 패널에 남기는 최근 대화 한 줄
struct ConversationLine: Identifiable, Equatable {
    let id = UUID()
    let isOwner: Bool
    let text: String
}

@MainActor
@Observable
final class AppModel {
    let clock = AppClock()
    let engine: PetEngine
    let store: PersistenceStore
    let reader: EventLogReader
    let toastPresenter = ToastPresenter()
    let updateService = UpdateService()
    private var updateTimer: Timer?
    var dialogueProvider: any DialogueProviding

    private(set) var visualState: VisualState = .idle
    private(set) var frameIndex = 0
    // PetEngine은 @Observable이 아니라서 설정 변경이 SwiftUI에 전파되지 않는다 —
    // 뷰가 읽을 관찰용 스냅샷을 둔다
    private(set) var settings: GameSettings = .default
    private(set) var heartBurst = 0     // 쓰다듬기 하트 이펙트 트리거
    private(set) var missionBurst = 0   // 미션 달성 별 이펙트 트리거
    // Claude Code 세션 현황 — 알약 상태 표시와 '오늘' 탭이 읽는다 (저장하지 않는 런타임 상태)
    private(set) var sessions: [SessionInfo] = []
    private(set) var conversation: [ConversationLine] = []
    var selectedTab = 0                 // 패널을 닫았다 열어도 보던 탭을 유지
    var isHovering = false {
        didSet { NotificationCenter.default.post(name: .clauchiHoverChanged, object: nil) }
    }
    var isPanelOpen = false {
        didSet { NotificationCenter.default.post(name: .clauchiPanelToggled, object: nil) }
    }

    private var sessionTracker = SessionTracker()
    private var timer: Timer?
    private var autosaveCounter = 0
    private(set) var startedFreshAfterCorruption = false   // 스펙 §10: 손상 복구 실패 알림용

    static let conversationMaxLines = 12
    static let conversationContextLines = 4   // AI에 넘기는 직전 대화 줄 수
    static let waitingSoundFreshnessSeconds: TimeInterval = 30

    var pillIndicator: PillIndicator {
        PillIndicator.resolve(visualState: visualState, sessions: sessions)
    }

    init() {
        let directory = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".clauchi")
        store = PersistenceStore(directory: directory)
        let loaded = store.load()
        if loaded == nil, FileManager.default.fileExists(atPath: store.stateURL.path) {
            startedFreshAfterCorruption = true   // 파일은 있는데 백업까지 못 읽음 (스펙 §10)
        }
        let loadedState = loaded
            ?? PetEngine.newGameState(now: Date(), hatchPool: SpriteLibrary.implementedSpecies)
        engine = PetEngine(state: loadedState, hatchPool: SpriteLibrary.implementedSpecies)

        let logURL = directory.appendingPathComponent("events.jsonl")
        reader = EventLogReader(fileURL: logURL, offset: loadedState.eventLogOffset)
        // 로그 비대 방지 — 전부 처리된 큰 로그는 비운다 (스펙 §9). 실행 중에도 30초마다 확인한다
        if reader.compactIfFullyRead() { engine.setEventLogOffset(0) }

        dialogueProvider = TemplateDialogueProvider()

        // 손상 복구 실패 → 새 게임 사과 토스트 (스펙 §10)
        if startedFreshAfterCorruption {
            let pet = engine.state.pet
            toastPresenter.enqueue(ToastPresenter.Toast(
                text: "이전 기록을 읽지 못해서 새로 시작했어... 미안!",
                expression: .sad, species: pet.species, stage: pet.stage))
        }
        settings = engine.state.settings
        refreshDialogueProvider()
        updateService.onReadyToApply = { [weak self] in self?.notifyUpdateReady() }
        updateService.check()                 // 실행 시 1회
        startUpdateTimer()                     // 이후 6시간마다
        startTimer()
    }

    // 설정에 따라 AI/템플릿 프로바이더 선택 (스펙 §6)
    func refreshDialogueProvider() {
        if engine.state.settings.dialogueAIEnabled {
            dialogueProvider = FoundationModelsDialogueProvider(fallback: TemplateDialogueProvider())
            FoundationModelsDialogueProvider.warmUp()
        } else {
            dialogueProvider = TemplateDialogueProvider()
        }
    }

    private func startTimer() {
        // .common 모드로 등록 — 패널 스크롤/클릭 추적(eventTracking) 중에도 0.5초 틱이
        // 멈추지 않게 한다. scheduledTimer(.default)는 상호작용 중 갱신이 멈춰 stat이 늦게 뜬다.
        let tickTimer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tickNow() }
        }
        RunLoop.main.add(tickTimer, forMode: .common)
        timer = tickTimer
    }

    // 액션 직후 즉시 UI 갱신 — visualState/frameIndex는 관찰 대상이라 재렌더를 강제한다.
    // 엔진 상태(포만감/기분/EXP)는 @Observable이 아니라 이 신호 없이는 다음 틱(최대 0.5초)까지 안 뜬다.
    private func refreshUI() {
        visualState = engine.visualState(now: clock.now())
        frameIndex += 1
    }

    // 6시간마다 업데이트 확인 (스펙 §4.4)
    private func startUpdateTimer() {
        updateTimer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) {
            [weak self] _ in
            Task { @MainActor in self?.updateService.check() }
        }
    }

    // 업데이트 준비됨 → 펫 말풍선 토스트 (스펙 §4.5)
    private func notifyUpdateReady() {
        let pet = engine.state.pet
        toastPresenter.enqueue(ToastPresenter.Toast(
            text: "새 버전 준비됐어! 재시작하면 적용돼 🔄",
            expression: .happy, species: pet.species, stage: pet.stage,
            variant: pet.visibleVariant))
    }

    private func tickNow() {
        let now = clock.now()
        var outputs: [EngineOutput] = []
        let waitingBefore = sessionTracker.count(of: .waiting, now: now)
        var freshWaitingArrived = false
        for event in reader.readNewEvents() {
            sessionTracker.handle(event)
            if event.event == .notification,
               now.timeIntervalSince(event.ts) <= Self.waitingSoundFreshnessSeconds {
                freshWaitingArrived = true
            }
            // 오래된 이벤트(앱이 꺼져 있던 동안의 기록)는 엔진이 통계에만 반영한다
            outputs += engine.handle(event, receivedAt: now)
        }
        engine.setEventLogOffset(reader.offset)
        outputs += engine.tick(now: now)
        visualState = engine.visualState(now: now)
        if settings != engine.state.settings { settings = engine.state.settings }
        let activeSessions = sessionTracker.active(now: now)
        if sessions != activeSessions { sessions = activeSessions }
        if freshWaitingArrived, settings.waitingSoundEnabled,
           sessionTracker.count(of: .waiting, now: now) > waitingBefore {
            NSSound(named: "Glass")?.play()
        }
        frameIndex += 1
        process(outputs)
        autosaveCounter += 1
        if autosaveCounter >= 60 {   // 0.5초 틱 × 60 = 30초마다 자동 저장 + 정리
            autosaveCounter = 0
            sessionTracker.prune(now: now)
            if reader.compactIfFullyRead() { engine.setEventLogOffset(0) }
            saveNow()
        }
    }

    // 엔진 출력 → 토스트.
    // 주의: died/graduated 시점엔 엔진의 pet이 이미 새 알로 교체돼 있다 —
    // 반드시 record 기반으로 토스트를 만든다 (speak(.died/.graduated)는 여기서 무시)
    private func process(_ outputs: [EngineOutput]) {
        for output in outputs {
            switch output {
            case .speak(let situation):
                if situation == .died || situation == .graduated { break }
                speakToast(situation: situation)
            case .petDied(let record):
                recordToast(record: record, situation: .died, expression: .critical)
            case .petGraduated(let record):
                recordToast(record: record, situation: .graduated, expression: .happy)
            case .hatched, .leveledUp:
                break   // 동반되는 speak 출력이 토스트를 담당
            case .petted:
                heartBurst += 1   // 하트 이펙트 트리거
            case .missionCompleted:
                missionBurst += 1 // 별 이펙트 트리거
            case .reactToPrompt(let promptText, let at):
                // 오프라인 백로그 리플레이 — 오래된 프롬프트엔 반응하지 않는다
                if clock.now().timeIntervalSince(at) <= engine.config.promptReactionFreshnessSeconds {
                    promptReactionToast(promptText: promptText)
                }
            }
        }
    }

    // 쓰다듬기 — 패널의 펫 클릭 (스펙 §5)
    func petPet() {
        process(engine.petPet(now: clock.now()))
        refreshUI()
    }

    // 수동 밥주기 — 패널의 밥 주기 버튼
    func manualFeed() {
        process(engine.manualFeed(now: clock.now()))
        refreshUI()
        saveNow()
    }

    var manualFeedCooldownRemaining: TimeInterval {
        engine.manualFeedCooldownRemaining(now: clock.now())
    }

    // 말걸기 — 펫과 대화. 채팅 내용을 userPrompt로 담아 AI가 맥락 있게 반응.
    // 직전 대화 몇 줄을 함께 넘겨 앞 내용을 이어받게 한다.
    func talkToPet(message: String) {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, engine.state.pet.stage != .egg else { return }
        let pet = engine.state.pet
        let history = conversation.suffix(Self.conversationContextLines)
            .map { ($0.isOwner ? "주인: " : "펫: ") + $0.text }
        appendConversation(isOwner: true, text: trimmed)
        process(engine.recordTalk(now: clock.now()))
        var context = makeContext(situation: .talked, pet: pet)
        context.userPrompt = trimmed
        context.recentExchanges = history
        enqueueDialogueToast(context: context, expression: .happy, pet: pet)
        refreshUI()
    }

    private func appendConversation(isOwner: Bool, text: String) {
        conversation.append(ConversationLine(isOwner: isOwner, text: text))
        if conversation.count > Self.conversationMaxLines {
            conversation.removeFirst(conversation.count - Self.conversationMaxLines)
        }
    }

    // 현재 펫 기준 대사 컨텍스트 — 상황별 추가 값은 호출부가 덧붙인다
    private func makeContext(situation: DialogueSituation, pet: PetState) -> DialogueContext {
        DialogueContext(
            situation: situation, petName: pet.displayName,
            stage: pet.stage, level: pet.level, satiety: Int(pet.satiety),
            mood: Int(pet.mood),
            species: pet.species, personality: pet.personality,
            ownerName: engine.state.settings.ownerName,
            ownerGender: engine.state.settings.ownerGender,
            streakDays: engine.state.streakDays,
            variantName: pet.visibleVariant == .normal ? "" : pet.visibleVariant.koreanName)
    }

    private func speakToast(situation: DialogueSituation) {
        let pet = engine.state.pet
        let expression: ClauchiCore.Expression = switch situation {
        case .criticalWarning: .critical
        case .hungryWarning, .longWorkBreak: .sad
        default: .happy
        }
        enqueueDialogueToast(context: makeContext(situation: situation, pet: pet),
                             expression: expression, pet: pet)
    }

    // 주인의 프롬프트에 펫이 한마디 (스펙 §3)
    private func promptReactionToast(promptText: String) {
        let pet = engine.state.pet
        var context = makeContext(situation: .promptReaction, pet: pet)
        context.userPrompt = promptText
        enqueueDialogueToast(context: context, expression: .happy, pet: pet)
    }

    private func recordToast(record: CollectionRecord, situation: DialogueSituation,
                             expression: ClauchiCore.Expression) {
        let context = DialogueContext(
            situation: situation, petName: record.customName ?? record.species.koreanName,
            stage: .adult, level: record.finalLevel,
            satiety: situation == .died ? 0 : 100,
            species: record.species, personality: record.personality ?? .cheerful,
            ownerName: engine.state.settings.ownerName,
            ownerGender: engine.state.settings.ownerGender)
        enqueueDialogueToast(context: context, expression: expression,
                             species: record.species, stage: .adult,
                             variant: record.resolvedVariant)
    }

    private var lastDialogueText: String?   // 직전 토스트 대사 — 연속 중복 방지용

    private func enqueueDialogueToast(context: DialogueContext,
                                      expression: ClauchiCore.Expression, pet: PetState) {
        enqueueDialogueToast(context: context, expression: expression,
                             species: pet.species, stage: pet.stage,
                             variant: pet.visibleVariant)
    }

    private func enqueueDialogueToast(context: DialogueContext, expression: ClauchiCore.Expression,
                                      species: Species, stage: Stage, variant: PetVariant) {
        let provider = dialogueProvider
        Task { @MainActor in
            var text = await provider.line(for: context)
            // 직전과 같은 대사면 한 번 더 뽑아 연속 중복을 줄인다
            if text == lastDialogueText {
                let retry = await provider.line(for: context)
                if !retry.isEmpty { text = retry }
            }
            lastDialogueText = text
            let isUserTalk = context.situation == .talked
            if isUserTalk { appendConversation(isOwner: false, text: text) }
            // 말걸기 응답은 큐에 쌓아 모두 보여준다(여러 번 말걸어도 무시되지 않게)
            toastPresenter.enqueue(
                ToastPresenter.Toast(text: text, expression: expression,
                                     species: species, stage: stage, variant: variant),
                isUserTalk: isUserTalk)
        }
    }

    func saveNow() {
        try? store.save(engine.state)
    }

    // 설정/디버그 진입점
    func applySettings(_ newSettings: GameSettings) {
        engine.updateSettings(newSettings)
        settings = engine.state.settings
        saveNow()
    }
    func toggleVacation(_ on: Bool) {
        process(engine.setVacation(on))
        settings = engine.state.settings
        saveNow()
    }
    // 리세마라 — 알/아기 단계에서 새 알 다시 뽑기 (스펙 §5)
    func reroll() {
        process(engine.reroll(now: clock.now()))
        refreshUI()
        saveNow()
    }

    // 조기 졸업 — Lv.rerollLockLevel 이상에서 도감에 졸업 기록을 남기고 새 알 (스펙 2026-06-16)
    func graduateEarly() {
        process(engine.graduateEarly(now: clock.now()))
        refreshUI()
        saveNow()
    }

    // 이름 변경 — 엔진 검증(트림·12자) 후 즉시 저장
    func renamePet(_ name: String) {
        engine.renamePet(name)
        refreshUI()
        saveNow()
    }
}
