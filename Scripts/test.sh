#!/bin/bash
# 테스트 실행 래퍼. 사용법: Scripts/test.sh [--filter SomeTests]
#
# - Xcode가 선택된 환경: 그냥 `swift test` (Swift Testing이 툴체인에 들어 있다)
# - Command Line Tools 전용 환경: Swift Testing 모듈 경로를 못 찾으므로 CLT 프레임워크 경로를 넘긴다
#
# 주의: Xcode 환경에서 CLT 프레임워크 경로를 강제하면 툴체인과 Testing 버전이 어긋나
# `__SourceBounds` 컴파일 에러가 난다 — 그래서 환경을 먼저 가린다.
set -euo pipefail
cd "$(dirname "$0")/.."

DEVELOPER_DIR_PATH="$(xcode-select -p 2>/dev/null || true)"
if [[ "$DEVELOPER_DIR_PATH" != *CommandLineTools* ]]; then
  exec swift test "$@"
fi

FRAMEWORKS=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
# -disable-cross-import-overlays: CLT에 _Testing_Foundation 인터페이스가 없어서
# Testing + Foundation 동시 임포트 시 빌드가 깨지는 문제 우회
exec swift test \
  -Xswiftc -F -Xswiftc "$FRAMEWORKS" \
  -Xswiftc -Xfrontend -Xswiftc -disable-cross-import-overlays \
  -Xlinker -F"$FRAMEWORKS" \
  -Xlinker -rpath -Xlinker "$FRAMEWORKS" \
  "$@"
