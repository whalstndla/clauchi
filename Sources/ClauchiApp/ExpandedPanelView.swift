import SwiftUI
import ClauchiCore

// 알약 클릭 시 노치 아래로 열리는 패널 — 다마고치풍 (스펙 §7)
struct ExpandedPanelView: View {
    @Bindable var model: AppModel
    @State private var showPetLog = false        // 펫 일지 모달

    private let tabs = ["🐾 펫", "🎯 오늘", "📒 도감", "⚙️ 설정"]

    var body: some View {
        Group {
            if showPetLog {
                ScrollView { PetLogView(model: model) { showPetLog = false } }
            } else {
                VStack(spacing: 10) {
                    tabBar
                    tabContent
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            UnevenRoundedRectangle(bottomLeadingRadius: 22, bottomTrailingRadius: 22)
                .fill(CuteTheme.panelBackground))
        .overlay(
            UnevenRoundedRectangle(bottomLeadingRadius: 22, bottomTrailingRadius: 22)
                .strokeBorder(CuteTheme.border, lineWidth: 1))
        .preferredColorScheme(.dark)
    }

    // 탭 — 비활성 창에서도 색이 살아있는 커스텀 칩. 오늘 탭엔 미완료 미션·대기 세션 배지
    private var tabBar: some View {
        HStack(spacing: 6) {
            ForEach(tabs.indices, id: \.self) { index in
                let isSelected = model.selectedTab == index
                Button {
                    model.selectedTab = index
                } label: {
                    Text(tabs[index])
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(isSelected ? .black : .white)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(
                            Capsule().fill(isSelected ? CuteTheme.yellow : CuteTheme.slot))
                        .overlay(alignment: .topTrailing) {
                            if index == 1, todayNeedsAttention, !isSelected {
                                Circle().fill(CuteTheme.pink).frame(width: 7, height: 7)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    // 오늘 탭에 볼 게 있는가 — Claude가 허락을 기다리는 세션이 있을 때
    private var todayNeedsAttention: Bool {
        model.sessions.contains { $0.status == .waiting }
    }

    // 탭마다 스크롤을 따로 가진다 — 펫 탭은 말걸기 입력을 아래에 고정해야 해서 직접 구성한다
    @ViewBuilder
    private var tabContent: some View {
        switch model.selectedTab {
        case 0: PetTabView(model: model) { showPetLog = true }
        case 1: ScrollView { TodayView(model: model) }
        case 2: ScrollView { CollectionView(model: model) }
        default: ScrollView { SettingsView(model: model) }
        }
    }
}

// MARK: - 펫 탭

private struct PetTabView: View {
    @Bindable var model: AppModel
    let onOpenLog: () -> Void
    @State private var isEditingName = false
    @State private var nameInput = ""
    @FocusState private var isNameFieldFocused: Bool
    @State private var chatInput = ""
    @FocusState private var isChatFieldFocused: Bool

    var body: some View {
        // 엔진 상태는 관찰 대상이 아니다 — 0.5초 틱 신호를 body에서 직접 읽어야 수치가 갱신된다.
        // (ScrollViewReader 클로저 안에서만 읽으면 바깥에서 잡은 pet이 옛 값으로 남는다)
        let _ = model.frameIndex
        let pet = model.engine.state.pet
        let config = model.engine.config

        VStack(spacing: 10) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 10) {
                        petScreen(pet: pet, config: config)
                        nameRow(pet: pet)
                        if pet.stage != .egg { traitChips(pet: pet) }
                        stats(pet: pet, config: config)
                        if pet.stage == .egg {
                            // 알 단계엔 밥·말걸기가 없다 — 무엇을 하면 부화하는지 알려준다
                            Text("Claude Code로 작업하면 알이 따뜻해져요.\n작업이 쌓이면 곧 부화해요 🐣")
                                .font(.system(size: 10, design: .rounded))
                                .foregroundStyle(.white.opacity(0.6))
                                .multilineTextAlignment(.center)
                                .padding(.top, 6)
                        }
                        conversationList
                    }
                }
                // 새 대화가 오면 맨 아래(최신)로 내려 보여준다
                .onChange(of: model.conversation.last?.id) {
                    if let lastId = model.conversation.last?.id {
                        withAnimation { proxy.scrollTo(lastId, anchor: .bottom) }
                    }
                }
            }
            if pet.stage != .egg { actionBar }
        }
        // 패널 열린 채 리세마라/부화로 펫이 바뀌면 이전 펫 기준 편집 상태를 정리한다
        // (bornAt이 펫 개체 식별자 역할 — 새 알마다 갱신됨)
        .onChange(of: pet.bornAt) {
            isEditingName = false
            nameInput = ""
            isNameFieldFocused = false
        }
    }

    // 다마고치 "화면" — 밤하늘 스크린 안에 펫. 클릭하면 쓰다듬기. 펫이 말하면 말풍선이 뜬다
    private func petScreen(pet: PetState, config: GameConfig) -> some View {
        let expression = ClauchiCore.Expression.forState(
            model.visualState, mood: pet.mood, sadThreshold: config.moodSadThreshold)
        // onTapGesture 대신 Button — 패널을 연 직후(키 창이 되기 전)의 첫 클릭도 받는다.
        // 탭 제스처는 그 첫 클릭을 놓쳐 쓰다듬기가 한 번 씹혔다(실측).
        return Button { model.petPet() } label: { ZStack {
            RoundedRectangle(cornerRadius: 14)
                .fill(LinearGradient(colors: [CuteTheme.screenTop, CuteTheme.screenBottom],
                                     startPoint: .top, endPoint: .bottom))
            VStack(spacing: 4) {
                Spacer(minLength: 0)
                if let grid = SpriteLibrary.spriteSet(for: pet.species, stage: pet.stage)
                    .large[expression] {
                    Image(nsImage: SpriteImageFactory.image(
                        for: grid,
                        cacheKey: "L-\(pet.species.rawValue)-\(pet.stage.rawValue)-\(expression.rawValue)",
                        variant: pet.visibleVariant))
                        .resizable()
                        .interpolation(.none)
                        .frame(width: 80, height: 80)
                }
                Text(pet.stage == .egg ? "...무언가 꿈틀거린다" : "콕 눌러서 쓰다듬기 💕")
                    .font(.system(size: 9, design: .rounded))
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.bottom, 6)
            }
            if let speech = model.toastPresenter.current {
                speechBubble(speech.text)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(6)
                    .transition(.opacity)
            }
            HeartBurst(trigger: model.heartBurst)
            HeartBurst(trigger: model.missionBurst, symbol: "⭐")
        }
        .frame(height: 132)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(CuteTheme.cream.opacity(0.25),
                              style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
        .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(pet.stage == .egg ? "부화를 기다리는 알" : "\(pet.displayName) 쓰다듬기")
        .accessibilityAddTraits(.isButton)
    }

    private func speechBubble(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(.black)
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 9).fill(CuteTheme.cream))
            .onTapGesture { model.toastPresenter.dismiss() }
    }

    private func nameRow(pet: PetState) -> some View {
        HStack(spacing: 6) {
            if isEditingName {
                TextField("이름 (최대 12자)", text: $nameInput)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 7).fill(CuteTheme.slot))
                    .frame(width: 150)
                    .focused($isNameFieldFocused)
                    .onSubmit { commitName() }
                Button("저장") { commitName() }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(CuteTheme.yellow)
                Button("취소") {
                    isEditingName = false
                    isNameFieldFocused = false
                }
                .buttonStyle(.plain)
                .font(.system(size: 10, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
            } else {
                Text(pet.stage == .egg
                     ? "부화를 기다리는 알"
                     : "\(pet.displayName) Lv.\(pet.level)")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(CuteTheme.cream)
                    .lineLimit(1)
                if pet.stage != .egg {
                    IconButton(symbol: "✏️", label: "이름 바꾸기") {
                        nameInput = pet.customName ?? ""
                        isEditingName = true
                        isNameFieldFocused = true
                    }
                }
                IconButton(symbol: "📖", label: "펫 일지 보기", action: onOpenLog)
            }
        }
    }

    private func commitName() {
        model.renamePet(nameInput)
        isEditingName = false
        isNameFieldFocused = false
    }

    // 성격·컨디션·색 변종을 한 줄 칩으로 (스펙 §7.1 — 알 단계에선 숨김)
    private func traitChips(pet: PetState) -> some View {
        HStack(spacing: 5) {
            if pet.variant != .normal {
                InfoChip(text: "\(pet.variant.badge) \(pet.variant.koreanName)",
                         color: CuteTheme.yellow)
                    .help("색 변종 — 같은 종을 다시 키우거나 낮은 확률로 나오는 특별한 색")
            }
            InfoChip(text: "성격 · \(pet.personality.koreanName)")
            InfoChip(text: PetCondition.label(satiety: pet.satiety, mood: pet.mood))
        }
    }

    private func stats(pet: PetState, config: GameConfig) -> some View {
        VStack(spacing: 6) {
            statRow(icon: "🍚", label: "포만감", value: pet.satiety, total: 100,
                    color: CuteTheme.green)
            statRow(icon: "💖", label: "기분", value: pet.mood, total: 100,
                    color: CuteTheme.pink)
            statRow(icon: "⭐", label: pet.stage == .egg ? "부화" : "EXP", value: Double(pet.exp),
                    total: Double(pet.stage == .egg
                                  ? config.hatchExp
                                  : config.expToNextLevel(from: pet.level)),
                    color: CuteTheme.yellow)
        }
    }

    private func statRow(icon: String, label: String, value: Double,
                         total: Double, color: Color) -> some View {
        HStack(spacing: 6) {
            Text(icon).font(.system(size: 11)).accessibilityHidden(true)
            Text(label)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 40, alignment: .leading)
            PixelBar(value: min(value, total), total: total, color: color)
            Text("\(Int(value))/\(Int(total))")
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.white.opacity(0.7))
                .frame(width: 44, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(Int(value)) / \(Int(total))")
    }

    // 최근 대화 — 말을 걸면 주고받은 내용이 남는다 (앱을 끄면 사라지는 임시 기록)
    @ViewBuilder
    private var conversationList: some View {
        if !model.conversation.isEmpty {
            VStack(spacing: 4) {
                ForEach(model.conversation) { line in
                    HStack {
                        if line.isOwner { Spacer(minLength: 30) }
                        Text(line.text)
                            .font(.system(size: 10, design: .rounded))
                            .foregroundStyle(line.isOwner ? .black : CuteTheme.cream)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(RoundedRectangle(cornerRadius: 8)
                                .fill(line.isOwner ? CuteTheme.yellow : CuteTheme.slot))
                            .fixedSize(horizontal: false, vertical: true)
                        if !line.isOwner { Spacer(minLength: 30) }
                    }
                    .id(line.id)
                }
            }
        }
    }

    // 하단 고정 — 밥 주기 + 말걸기. 스크롤하지 않아도 항상 보인다
    private var actionBar: some View {
        // 쿨다운은 frameIndex(0.5초)마다 자동 갱신
        let cooldown = model.manualFeedCooldownRemaining
        let canSend = !chatInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: 6) {
            Button { model.manualFeed() } label: {
                Text(cooldown > 0 ? "🍚 \(Self.cooldownText(cooldown))" : "🍚 밥")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: 58, height: 28)
                    .background(RoundedRectangle(cornerRadius: 8).fill(CuteTheme.slot))
            }
            .buttonStyle(.plain)
            .disabled(cooldown > 0)
            .opacity(cooldown > 0 ? 0.55 : 1)
            .help(cooldown > 0 ? "조금 뒤에 다시 줄 수 있어요" : "직접 밥 주기 (5분에 한 번)")
            .accessibilityLabel(cooldown > 0 ? "밥 주기, \(Int(cooldown))초 뒤 가능" : "밥 주기")

            TextField("펫에게 말 걸기...", text: $chatInput)
                .textFieldStyle(.plain)
                .font(.system(size: 11, design: .rounded))
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 8).fill(CuteTheme.slot))
                .focused($isChatFieldFocused)
                .onSubmit { sendChat() }

            Button { sendChat() } label: {
                Text("전송")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(canSend ? .black : .white.opacity(0.5))
                    .frame(width: 40, height: 28)
                    .background(RoundedRectangle(cornerRadius: 8)
                        .fill(canSend ? CuteTheme.yellow : CuteTheme.slot))
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
        }
    }

    // 입력창 포커스는 유지한다 — 이어서 바로 또 말을 걸 수 있게
    private func sendChat() {
        model.talkToPet(message: chatInput)
        chatInput = ""
    }

    private static func cooldownText(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.up))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
