"""Report changes to Korean input from Git objects, without running PR code."""

import os
from pathlib import PurePosixPath
import re
import subprocess
import sys


PASTE = "메모·카카오톡·ChatGPT의 완성형 한글 붙여넣기"
KEYS = "쇼핑 검색어의 두벌식 자판 입력"
TEXT = "한국어 명령과 문장 분할·길이 제한"
GUARD = "대상 앱 확인과 중복 입력 방지"
RULES = {
    PASTE: r"paste|clipboard|mobilenotes|kakaotalk|com\.openai\.chat|chatDraft|draftTest|붙여넣기|카카오톡",
    KEYS: r"keyboard|Korean(Keys|Grid|Latin|Typing)|typeKorean|Coupang|NaverSearch|쿠팡|네이버|두벌식",
    TEXT: r"computer\.text|Korean(Line|Entry)|Hangul|한글|phoneGesture|FlightPolicy\.steps|"
          r"precomposed|utf8\.count|line\.count|keys\.count|LaunchName\.reserved",
    GUARD: r"frontPID|foreground|input_bundle|driver\.(current|resolve|name|bundle|issue)|revision\s*[!=]=|lastKoreanLine|"
           r"replay|command_id|deadline|stopAt|\.uncertain|flight_front|TapReceipt|func (deliver|issue)\(",
}
FOLLOW_UP = {
    PASTE: "메모·카카오톡·공식 ChatGPT에서만 한 번 붙여넣고, 불확실한 입력을 재시도하지 않으며 ChatGPT 전송 전에 새 화면을 확인하는지",
    KEYS: "영문 대소문자, 숫자판·기호판 전환과 32자·80키 제한이 유지되는지",
    TEXT: "완성형 한 줄과 4,096바이트 한도를 지키는지",
    GUARD: "앱 전환·시간 초과·명령 재수신 시 중복 입력을 막는지",
}
# Never include arbitrary PR paths in a comment.
EVIDENCE = {"iOS/App/" + name for name in (
    "KoreanEntry.swift", "KoreanKeys.swift", "KoreanGrid.swift", "KoreanLatin.swift", "KoreanTyping.swift", "KeyboardLayouts.json",
    "TypingLayout.swift", "LaunchName.swift", "PhoneSession.swift", "FlightLive.swift",
    "FlightDriver.swift", "FlightPolicy.swift", "TapReceipt.swift", "PilotAction.swift", "Bridge.h",
)} | {
    "iOS/Native/Names.rs", "iOS/Native/Context.h",
    "iOS/Vendor/RoamRun/RoamRunDevice/src/lib.rs",
    "iOS/Vendor/RoamRun/RoamRunDevice/include/roamrun_device.h",
}
TEST_STATUS = {
    "passed": "통과",
    "failed": "실패",
    "unavailable": "결과 미확인",
}


def _diff(base, head, options, limit, *paths):
    """Bound output even for a single huge line. Never interpolate a path into Markdown."""
    command = ["git", "--no-replace-objects", "--literal-pathspecs", "diff", "--no-ext-diff",
               "--no-textconv", "--no-renames", "--no-color", *options, base, head, "--", *paths]
    with subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as proc:
        data = proc.stdout.read(limit + 1)
        if len(data) > limit:
            proc.kill()
            return None
        if proc.wait():
            raise RuntimeError("커밋 차이를 읽을 수 없습니다.")
        return data


def render(base: str, head: str, tests: str) -> str:
    if tests not in TEST_STATUS or not all(re.fullmatch("[0-9a-f]{40}", rev) for rev in (base, head)):
        raise ValueError("전체 커밋 SHA와 검사 상태가 필요합니다.")
    names = _diff(base, head, ["--name-only", "-z"], 1024 * 1024)
    impacts = {}
    limited = names is None
    docs_only = bool(names)
    checks_changed = False
    sources = []
    paths = (names or b"").split(b"\0")[:-1]
    for raw in paths:
        path = os.fsdecode(raw)
        file = PurePosixPath(path)
        if file.suffix.lower() in (".md", ".rst") or path in ("LICENSE", "NOTICE"):
            continue
        docs_only = False
        if path.startswith("Tests/"):
            checks_changed = True
        if not path.startswith("iOS/"):
            continue
        if file.name in ("KoreanGrid.swift", "KoreanKeys.swift", "KoreanLatin.swift", "KoreanTyping.swift", "KeyboardLayouts.json", "TypingLayout.swift"):
            impacts[path] = {KEYS}
        elif file.name == "KoreanEntry.swift":
            impacts[path] = {TEXT, PASTE, KEYS}
        elif file.match("Korean*.swift") or file.name == "LaunchName.swift":
            impacts[path] = {TEXT}
        elif file.suffix in (".swift", ".h", ".m", ".rs"):
            sources.append(path)

    # Look at changed lines in shared files, not at all the input code around them.
    sources.sort(key=lambda path: path not in EVIDENCE)
    limited |= len(sources) > 24
    for path in sources[:24]:
        patch = _diff(base, head, ["--unified=0"], 128 * 1024, path)
        if patch is None or b"Binary files " in patch:
            limited = True
            continue
        changed = "\n".join(line[1:] for line in patch.decode(errors="replace").splitlines()
                            if line.startswith(("+", "-")) and not line.startswith(("+++", "---")))
        matches = {label for label, pattern in RULES.items() if re.search(pattern, changed, re.I)}
        if matches:
            impacts[path] = matches

    findings = [label for label in RULES if any(label in hits for hits in impacts.values())]
    if findings:
        assessment = "높음 · " + ", ".join(findings) + "."
    elif docs_only:
        assessment = "낮음 · 문서만 변경됐습니다."
    else:
        assessment = "검토 필요 · 한글 입력에 직접 영향을 주는 변경을 규칙으로 식별하지 못했습니다."
    if limited:
        assessment += " 일부 변경은 분석 범위를 넘어 직접 확인해야 합니다."
    if checks_changed:
        assessment += " 테스트 변경이 있어 기존 검증 범위가 유지되는지 확인하세요."

    if tests == "failed":
        decision = "병합 보류 · 검사 실패 원인을 확인하고 재실행하세요."
    elif tests == "unavailable":
        decision = "병합 보류 · 누락된 검사를 실행하세요."
    elif docs_only:
        decision = "문서 변경을 확인한 뒤 병합할 수 있습니다."
    elif findings or limited:
        decision = "병합 보류 · 변경된 입력 경로를 검토하고 Mac과 실기기에서 검증하세요."
    else:
        decision = "코드와 관련 회귀 테스트를 검토한 뒤 수동으로 병합하세요."
    count = f" · 변경 경로 {len(paths)}개" if names is not None else ""
    lines = [f"### 한글 입력 영향{count}", f"- **규칙 기반 분석** {assessment}"]
    evidence = sorted(EVIDENCE.intersection(impacts))[:4]
    if evidence:
        lines.append("- **관련 파일** " + ", ".join(f"`{path}`" for path in evidence))
    if findings:
        lines.append("- **검토 항목** " + ", ".join(FOLLOW_UP[label] for label in findings) + " 확인하세요.")
    lines += [
        f"- **두벌식 키 변환·앱별 입력 방식 모의 검사** {TEST_STATUS[tests]}",
        f"- **병합 권고** {decision}",
    ]
    if not docs_only:
        lines.append("- **아이폰 확인 필요** 실제 통화에서 메모, 카카오톡 나와의 채팅, ChatGPT 기존 대화에 긴 문장이 한 번만 입력되는지 확인하세요. 카카오톡과 ChatGPT는 전송 없이 초안까지만, 쿠팡·네이버는 붙여넣기 요청 없이 검색어 입력까지만 확인하세요.")
    lines.append("\nCodex 코드 검토는 별도입니다. 이 보고서는 자동 병합이나 배포를 실행하지 않습니다.")
    return "\n".join(lines)


if __name__ == "__main__":
    print(render(*sys.argv[1:]))
