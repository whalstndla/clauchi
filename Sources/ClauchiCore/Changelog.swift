import Foundation

// 버전 변경 로그 — 데이터 테이블(로직과 분리). 최신 버전이 맨 앞.
// 새 버전 발행 시 이 배열 맨 앞에 항목만 추가한다.
public struct ChangelogEntry: Equatable, Sendable {
    public let version: String
    public let date: String          // YYYY.MM.DD
    public let changes: [String]
    public init(version: String, date: String, changes: [String]) {
        self.version = version; self.date = date; self.changes = changes
    }
}

public enum Changelog {
    public static let entries: [ChangelogEntry] = [
        ChangelogEntry(version: "0.4.0", date: "2026.12.07", changes: [
            "'오늘' 탭 추가 — Claude 세션 현황(작업 중·허락 대기·완료), 오늘의 미션, 최근 12주 작업 기록",
            "알약 표시등이 Claude 상태를 알려줌 — 허락 대기 '!', 작업 중 깜박임, 완료 '✓'",
            "오늘의 미션 3개 — 달성하면 EXP·기분 보상, 전부 달성 시 보너스",
            "색 변종(벚꽃·한밤·오로라·황금) — 졸업을 거듭할수록 새 색, 황금은 낮은 확률로 등장",
            "새 알은 아직 졸업시키지 못한 종이 먼저 나옴",
            "대사 토스트가 지나치게 크게 뜨던 문제 수정 + 글 길이에 맞춘 크기·표시 시간",
            "패널이 열려 있으면 대사를 패널 안 말풍선으로 표시(겹침 없음)",
            "외장 모니터를 쓰는 중이면 그 화면 상단에 대사 표시",
            "패널: 바깥 클릭·Esc로 닫기, 말걸기 입력을 아래에 고정, 대화 기록 표시",
            "펫이 직전 대화를 기억하고 이어서 대답",
            "말걸기 응답이 수십 초씩 늦어지던 문제 수정 — 응답 길이 상한 + 반복 폭주 걸러내기",
            "패널을 연 직후 첫 클릭으로도 쓰다듬기가 되도록 수정",
            "오래 꺼 두었다 켜도 밀린 작업이 한꺼번에 급식되지 않음(기록만 반영)",
            "이벤트 로그 자동 정리, 설정에 훅 연결 상태·종료 버튼·허락 대기 알림음",
            "업데이트 파일 무결성(SHA-256) 확인",
        ]),
        ChangelogEntry(version: "0.3.15", date: "2026.06.19", changes: [
            "앱 아이콘 배경을 회색으로 다듬음 — 핑크 본체가 더 또렷",
        ]),
        ChangelogEntry(version: "0.3.14", date: "2026.06.19", changes: [
            "앱 아이콘 추가 — 핑크 다마고치(부화 직전 알이 액정에)",
        ]),
        ChangelogEntry(version: "0.3.13", date: "2026.06.19", changes: [
            "짧은 텀에 여러 번 말 걸어도 무시되지 않게 — 말걸기 응답을 순서대로 모두 표시",
            "자동 발화(인사·잡담 등)는 최신 하나만 합치고, 말걸기를 우선 표시",
        ]),
        ChangelogEntry(version: "0.3.12", date: "2026.06.19", changes: [
            "말걸기 AI 응답이 늦어 타임아웃되면 '미안, 너무 어려운 말이라…' 식으로 귀엽게 안내",
        ]),
        ChangelogEntry(version: "0.3.11", date: "2026.06.19", changes: [
            "말걸기는 AI 응답을 더 기다리도록(1.5→4초) 완화 — 말 걸면 AI 대사 체감 ↑",
            "Apple Intelligence를 못 쓰는 경우 설정에 사유 표시(왜 오프라인 대사인지)",
        ]),
        ChangelogEntry(version: "0.3.10", date: "2026.06.19", changes: [
            "말걸기 대화 고도화 — 인사·칭찬·안부 등 말 내용에 맞춰 반응(대화 느낌 ↑)",
            "설정 탭을 카테고리 아코디언으로 정리(프로필·생활 리듬·대사·시스템·펫 관리)",
        ]),
        ChangelogEntry(version: "0.3.9", date: "2026.06.19", changes: [
            "AI 대사 호칭 정리 — 이름이 있으면 이름 하나로만 부르고 '주인님' 등과 섞지 않음",
            "성격이 문장 구성·말투에 더 분명히 드러나도록 AI 톤 지시 강화",
            "한꺼번에 쌓인 대사는 전부 노출하지 않고 최신 한마디만 표시",
        ]),
        ChangelogEntry(version: "0.3.8", date: "2026.06.19", changes: [
            "근무시간(활동 시간대) 설정 — 퇴근 후엔 펫도 같이 취침해 밤사이 굶어 죽지 않음",
            "기본 09~18시, 설정에서 출근·퇴근 시각 변경(야간근무 등 자정 넘김도 지원)",
        ]),
        ChangelogEntry(version: "0.3.7", date: "2026.06.16", changes: [
            "컨디션 좋은데 자는 펫이 슬픈 표정으로 보이던 문제 수정",
        ]),
        ChangelogEntry(version: "0.3.6", date: "2026.06.16", changes: [
            "도감 통계·칭호 뱃지에 마우스 오버 설명(툴팁) 추가",
        ]),
        ChangelogEntry(version: "0.3.5", date: "2026.06.16", changes: [
            "펫 일지 — 부화·성장·졸업·마일스톤을 기록해 모달(📖)로 확인",
            "펫 종합 컨디션 라벨(최상/좋음/보통/시무룩/위급)",
            "연속 중복 대사 방지",
        ]),
        ChangelogEntry(version: "0.3.4", date: "2026.06.16", changes: [
            "연속 사용일(스트릭) + 마일스톤 축하 대사",
            "업적: 누적 작업·급식·쓰다듬기 + 오늘의 작업 수",
            "칭호 시스템(새내기→코딩 마스터)",
            "심야·주말 작업 전용 인사",
            "오프라인 대사가 작업 키워드(버그/테스트/배포 등)에 반응",
            "랜덤 잡담 on/off 설정 + 배고플 때 잡담 억제",
            "AI 대사 출력 검증 강화(한글 무포함·모델 누수 폴백)",
            "변경 로그 보기(이 화면) 추가",
        ]),
        ChangelogEntry(version: "0.3.3", date: "2026.06.16", changes: [
            "설정 탭에 현재 버전 표시",
        ]),
        ChangelogEntry(version: "0.3.2", date: "2026.06.16", changes: [
            "포만감·기분·EXP 실시간 갱신(상호작용 중에도)",
        ]),
        ChangelogEntry(version: "0.3.1", date: "2026.06.16", changes: [
            "자동 업데이트 안정화(App Translocation 대응·교체 실패 시 복원)",
        ]),
        ChangelogEntry(version: "0.3.0", date: "2026.06.16", changes: [
            "도감 상세·통계 화면 + 다회 기록",
            "레벨 10 조기 졸업",
            "휴가 모드·졸업을 설정 탭으로 이동 + 패널 스크롤",
        ]),
        ChangelogEntry(version: "0.2.0", date: "2026.06.12", changes: [
            "초기 공개 빌드 — 노치 다마고치, 밥주기·말걸기·도감·성장 단계",
        ]),
    ]
}
