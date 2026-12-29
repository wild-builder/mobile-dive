"""Weekly upstream PR triage. Read GitHub diffs as data, never check out a PR."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys

from impact import FOLLOW_UP, PASTE, RULES

FORK = "wild-builder/mobile-dive"
SOURCE = "PallavAg/mobile-dive"
REVIEWED_THROUGH = 68
THREAD = 10  # The merged feature/weekly-pr-watch PR in the fork, never an upstream PR.
SHA = r"[0-9a-f]{40}"
MARKER = re.compile(r"<!-- wb-open-v1 ((?:[1-9][0-9]*:[0-9a-f]{40} ?)+) -->")
# Only these trusted labels and checks are passed from the reader to the publisher.
TOPICS = {k: (pattern, FOLLOW_UP[k] + " 확인") for k, pattern in RULES.items() if k != PASTE}
TOPICS.update({
    "메모·카카오톡의 완성형 한글 붙여넣기": (
        RULES[PASTE],
        "메모와 카카오톡에서 한 줄이 한 번만 입력되고 카카오톡 초안이 전송되지 않는지 확인"),
    "터치·스크롤과 화면 갱신": (
        r"tapReceipt|touch|gesture|scroll|swipe|stale|freshFrame|frameAge|탭|터치|스크롤|화면 갱신",
        "앱 전환 직후와 정지 화면에서 후속 명령이 한 번만 실행되는지 확인"),
    "통화 연결·복구": (
        r"reconnect|recover|webRTC|skydive|dataChannel|iceConnection|phoneSession|재연결|복구|통화",
        "끊김 뒤 음성과 조작이 모두 복구되는지 확인"),
    "페어링·네트워크": (
        r"pairing|rePair|tunnel|\bvpn\b|route(?![rR])|cellular|localNetwork|airplane|페어링|셀룰러|터널",
        "기존 페어링 유지와 Wi-Fi·셀룰러 전환 후 재시도를 확인"),
    "음성·화면 공유": (
        r"microphone|audio|voice|speech|transcri|capture|screen.?share|SCStream|음성|마이크|화면 공유",
        "공유 승인과 중지, 긴 음성 명령의 인식 여부를 확인"),
    "사용자 승인·정보 보호": (
        r"consent|privacy|redact|confirmation|approve|refus|denied|backup|diagnostic|sensitive|승인|거절|개인정보",
        "승인 거절 후 동작 중단과 로그·백업에서 원문이 제외되는지 확인"),
    "로그인·계정 유지": (
        r"sign[-_]?in\b|login|oauth|keychain|refreshToken|callbackURL|로그인|키체인",
        "기존 로그인 유지와 인증 취소 후 복귀를 확인"),
    "외부 AI 연결·인증": (
        r"OpenRouter|Router(?:Vault|Call|Page|Setup|Catalog)|api[_ ]?key",
        "외부 AI 선택과 키 저장 시 사용자 동의 및 기존 설정 유지를 확인"),
    "기기 내 AI·화면 판별": (
        r"ScreenRead|Mind(?:List|Log|Download|Step|Files)|PhoneMind|local (?:model|AI)|\bocr\b|기기 내|화면 판독",
        "잘못 인식한 버튼과 로컬 모델 오류에서 안전하게 중단하는지 확인"),
    "한국어 화면·접근성": (
        r"korean|ko[.-]lproj|hangul|voiceover|dynamicType|accessibility|한국어|한글|접근성",
        "한국어 안내와 큰 글씨, VoiceOver에서 조작 가능한지 확인"),
    "앱 안정성·성능": (
        r"crash|deadlock|hang\b|freeze|race condition|memory leak|latency|battery|timeout|out.of.memory|충돌|멈춤|지연|배터리",
        "재현 조건과 수정 전후의 응답 시간·메모리 사용을 비교"),
})
OMIT = re.compile(r"\b(?:iPad\w*|macOS|Catalyst|watchOS|visionOS|MCP|debug.only)\b|아이패드|디버그 전용", re.I)
WIPE = re.compile(r"(?:clear|wipe|delete|purge|reset|remove|초기화|삭제).{0,45}(?:keychain|pairing|키체인|페어링)"
                  r"|(?:keychain|pairing|키체인|페어링).{0,45}(?:fresh install|reinstall|초기화|삭제)", re.I)
SOURCE_FILE = re.compile(r"iOS/(?:App|Controls|Route|Native|Mind/Sources|Vendor/RoamRun)/.+"
                         r"\.(?:swift|m|mm|c|h|rs|strings|xcstrings|json)$")
COSMETIC = re.compile(r"^(?:chore|docs|style|format|rename|lint|reformat)\b", re.I)


def classify(title, files, tree):
    """File hashes refer to the candidate and to the trusted wild checkout, respectively."""
    if OMIT.search(title) or WIPE.search(title) or COSMETIC.search(title):
        return [], "다른 기기·개발 전용, 저장 정보 초기화 또는 단순 정리"
    changes = []
    for file in files:
        path = file["filename"]
        if not SOURCE_FILE.fullmatch(path):
            continue
        if file["status"] == "removed":
            if path not in tree:
                continue
        elif tree.get(path) == file["sha"]:
            continue
        lines = (file.get("patch") or "").splitlines()
        added, removed = [], []
        for line in lines:
            if line[:1] not in ("+", "-"):
                continue
            code = line[1:].strip()
            if code and not code.startswith(("//", "/*", "*", "*/")):
                (added if line[0] == "+" else removed).append(code[:512])
        if added != removed:
            changes.append(path + "\n" + "\n".join(added + removed))
    if not changes:
        return [], "앱 코드 차이 없음 또는 판독 가능한 변경 줄 없음"
    evidence = "\n".join(changes)
    if re.search(r"\bDIVE_MCP\b|UIUserInterfaceIdiom\.pad|userInterfaceIdiom\s*==\s*\.pad", evidence):
        return [], "실험적 제어 또는 iPad 변경"
    if re.search(r"SecItemDelete|clearKeychain", evidence) and re.search(
            r"fresh.?install|reinstall|first.?launch|재설치", title + "\n" + evidence, re.I):
        return [], "기존 키체인 삭제 위험"
    # Favor concrete changed symbols over broad descriptions such as 'Fix Skydive'.
    hits = [key for key, (pattern, _) in TOPICS.items() if re.search(pattern, evidence, re.I)]
    named = [key for key, (pattern, _) in TOPICS.items() if re.search(pattern, title, re.I)]
    shared = [key for key in hits if key in named]
    topics = (shared or hits)[:3]
    return topics, " · ".join(topics) if topics else "현재 iPhone 검토 규칙과 일치하지 않음"


def api(repo, path, *, body=None):
    args = ["gh", "api", f"repos/{repo}/{path}"]
    if body is not None:
        args.extend(["--method", "POST", "--input", "-"])
    data = json.dumps({"body": body}) if body is not None else None
    return json.loads(subprocess.check_output(args, input=data, text=True, timeout=45))


def pages(repo, path):
    sep = "&" if "?" in path else "?"
    for page in range(1, 101):
        rows = api(repo, f"{path}{sep}per_page=100&page={page}")
        if not isinstance(rows, list):
            raise ValueError("Unexpected API page")
        yield from rows
        if len(rows) < 100:
            return
    raise ValueError("Incomplete API listing")


def announced():
    seen = set()
    for comment in pages(FORK, f"issues/{THREAD}/comments"):
        actor = comment["user"]
        if actor["login"] == "github-actions[bot]" and actor["id"] == 41898282:
            found = MARKER.fullmatch(comment["body"].partition("\n")[0])
            if found:
                seen.update(int(pair.split(":")[0]) for pair in found[1].split())
    return seen


def eligible(pr):
    return (type(pr["number"]) is int and pr["number"] > REVIEWED_THROUGH
            and pr["state"] == "open" and pr["draft"] is False and not pr.get("merged_at")
            and pr["base"]["repo"]["full_name"] == SOURCE and pr["base"]["ref"] == "main"
            and re.fullmatch(SHA, pr["head"]["sha"] or "") is not None)


def tree_at_wild():
    raw = subprocess.check_output(["git", "ls-tree", "-rz", "HEAD", "--", "iOS"])
    return {name.decode(errors="replace"): meta.split()[2].decode("ascii")
            for record in raw.split(b"\0") if record for meta, name in [record.split(b"\t", 1)]}


def scan(tree, note):
    seen = announced()
    results = {}
    for pr in pages(SOURCE, "pulls?state=open&base=main&sort=created&direction=desc"):
        if not eligible(pr):
            continue
        number = pr["number"]
        if number in seen:
            continue
        seen.add(number)
        files = list(pages(SOURCE, f"pulls/{number}/files"))
        topics, reason = classify(pr["title"], files, tree)
        note(f"- [원본 {number}](https://github.com/{SOURCE}/pull/{number}) · {reason}")
        if topics:
            results[number] = [number, pr["head"]["sha"], topics]
    note(f"새 알림 후보 {len(results)}건 · 원본 {REVIEWED_THROUGH}번 이후 · 초안과 알림 이력 제외")
    return list(results.values())


def safe_title(value):
    # Never allow upstream Markdown, mentions, links, HTML, control characters or bot markers.
    plain = "".join(c if c.isalnum() or c in " +-(),/" else " " for c in value)
    return " ".join(plain.split())[:110] or "제목 생략"


def publish(rows):
    if not rows:
        return
    thread = api(FORK, f"pulls/{THREAD}")
    if not (thread["merged"] and thread["base"]["ref"] == "wild"
            and thread["base"]["repo"]["full_name"] == FORK
            and thread["head"]["ref"] == "feature/weekly-pr-watch"
            and (thread["head"]["repo"] or {}).get("full_name") == FORK):
        raise ValueError("Wrong notification thread")
    seen = announced()
    ids, sections = [], []
    for number, head, topics in rows:
        if not (type(number) is int and number > REVIEWED_THROUGH and re.fullmatch(SHA, head)
                and 1 <= len(topics) <= 3 and all(k in TOPICS for k in topics)):
            raise ValueError("Invalid candidate")
        if number in seen:
            continue
        pr = api(SOURCE, f"pulls/{number}")
        if not eligible(pr) or pr["number"] != number or pr["head"]["sha"] != head:
            continue
        seen.add(number)
        ids.append(f"{number}:{head}")
        link = f"https://github.com/{SOURCE}/pull/{number}"
        checks = "\n".join(f"- **{topic}** · {TOPICS[topic][1]}" for topic in topics)
        sections.append(f"### [원본 PR {number}]({link}) · {safe_title(pr['title'])}\n"
                        f"[변경 파일]({link}/files) · `{head[:10]}`\n\n{checks}")
    if not ids:
        return
    marker = "<!-- wb-open-v1 " + " ".join(ids) + " -->"
    intro = f"@boom109 소리다이브에서 검토할 원본 미병합 PR이 {len(ids)}건 있습니다."
    body = "\n\n".join([marker, intro, *sections,
                         "변경 줄과 파일을 비교한 자동 선별 결과입니다. 실행·병합·배포는 하지 않았습니다."])
    api(FORK, f"issues/{THREAD}/comments", body=body)
    return len(ids)


def main():
    if (os.environ["GITHUB_REPOSITORY"] != FORK or os.environ["GITHUB_REF"] != "refs/heads/wild"
            or os.environ["GITHUB_EVENT_NAME"] not in ("schedule", "workflow_dispatch")
            or subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip() != os.environ["GITHUB_SHA"]):
        raise ValueError("Run from the trusted wild revision")
    if sys.argv[1:] == ["scan"]:
        with Path(os.environ["GITHUB_STEP_SUMMARY"]).open("a", encoding="utf-8") as summary:
            print("## 소리다이브 · 원본 미병합 PR 검토", file=summary)
            rows = scan(tree_at_wild(), lambda line: print(line, file=summary))
        with Path(os.environ["GITHUB_OUTPUT"]).open("a", encoding="utf-8") as output:
            print("candidates=" + json.dumps(rows, separators=(",", ":")), file=output)
        print(f"New upstream candidates: {len(rows)}")
    elif sys.argv[1:] == ["publish"]:
        posted = publish(json.loads(os.environ["CANDIDATES"]))
        print(f"Upstream candidates included in the notification: {posted or 0}")
    else:
        raise ValueError("Expected scan or publish")


if __name__ == "__main__":
    main()
