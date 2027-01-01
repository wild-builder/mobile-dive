#!/usr/bin/env python3
"""Read just a copied SoriDive typing summary from stdin. Never echo or save user input."""
from collections import Counter
import re
import sys

HEADER = re.compile(r"SoriDive KR v1 build=([0-9]{1,10}) requests=([0-9]{1,10}) shown=([0-9]{1,2})")
ISSUES = {"noKeyboard": "자판 미감지", "wrongLayout": "자판 불일치", "interrupted": "입력 중단",
          "length": "길이 제한", "characters": "지원하지 않는 문자", "destination": "입력 대상 변경",
          "duplicate": "중복 차단", "singleLine": "여러 줄 차단", "unconfirmed": "확인 불가"}
BASE = {"route", "result", "chars"}
KEYS = {"taps", "ms", "wait0", "wait25", "wait45", "wait85", "slowdowns",
        "boundary", "verify", "ack", "nextKey", "recoveries", "maxFastRun"}
DECIMALS = {"cps", "fastPct", "avgAckMS"}


def require(ok):
    if not ok:
        raise ValueError()


def parse(raw, index):
    parts = raw.split()
    require(parts and parts[0] == f"#{index}")
    row = {}
    for item in parts[1:]:
        name, sep, value = item.partition("=")
        require(sep and name not in row)
        if name in ("route", "result"):
            row[name] = value
        elif name in DECIMALS:
            require(re.fullmatch(r"[0-9]{1,10}\.[0-9]{2}", value))
            row[name] = float(value)
        else:
            require(re.fullmatch(r"[0-9]{1,10}", value))
            row[name] = int(value)
    require(BASE <= row.keys() and row["result"] in {*ISSUES, "sent"})
    if row["route"] != "keyboard":
        require(row.keys() == BASE and row["route"] in ("paste", "blocked"))
        require(row["route"] != "blocked" or row["result"] != "sent")
        return row
    require(KEYS <= row.keys())
    taps = row["taps"]
    delays = row["verify"] + row["ack"] + row["nextKey"]
    require(sum(row[k] for k in ("wait0", "wait25", "wait45", "wait85")) == taps)
    require(row["boundary"] + delays == row["wait85"])
    require(row["recoveries"] <= row["slowdowns"] <= delays and row["maxFastRun"] <= row["wait0"])
    rate = row["result"] == "sent" and taps and row["ms"] and row["chars"]
    extra = {"avgAckMS", "maxAckMS", "fastPct"} if taps else set()
    require(row.keys() == BASE | KEYS | extra | ({"cps"} if rate else set()))
    if taps:
        require(row["avgAckMS"] <= row["maxAckMS"])
        require(abs(row["fastPct"] - 100 * row["wait0"] / taps) <= .005001)
    if rate:
        require(abs(row["cps"] - 1000 * row["chars"] / row["ms"]) <= .005001)
    return row


def analyze(text):
    require(len(text) <= 16000 and text.isascii())
    lines = text.strip().splitlines()
    head = HEADER.fullmatch(lines[0]) if lines else None
    require(head)
    build, total, shown = map(int, head.groups())
    require(shown == min(total, 12) == len(lines) - 1)
    rows = [parse(s, i) for i, s in enumerate(lines[1:], total - shown + 1)]
    keys = [r for r in rows if r["route"] == "keyboard"]
    completed = [r for r in keys if "cps" in r]
    reasons = Counter(ISSUES[r["result"]] for r in rows if r["result"] != "sent")
    output = [f"빌드 {build} · 전체 요청 {total}건 중 최근 {shown}건"]
    if completed:
        ms = sum(r["ms"] for r in completed)
        n = sum(r["chars"] for r in completed)
        output.append(f"자판 전달 완료 {len(completed)}건 · {n}자 · {ms/1000:.3f}초 · {1000*n/ms:.2f}자/초")
    else:
        output.append("속도를 측정할 수 있는 자판 입력이 없습니다.")
    if len(completed) < shown:
        pastes = sum(r["route"] == "paste" for r in rows)
        output.append(f"속도에서 제외 {shown-len(completed)}건 · 이 중 붙여넣기 경로 {pastes}건")
    if reasons:
        output.append(" · ".join(f"{k} {v}건" for k, v in reasons.items()))
    def count(key):
        return sum(r[key] for r in keys)
    taps = count("taps")
    if taps:
        output += [
            f"중단 전 응답 포함 {taps}타 · 추가 대기 0ms 비율 {100*count('wait0')/taps:.1f}% · 최장 연속 {max(r['maxFastRun'] for r in keys)}타",
            " · ".join(f"{ms}ms {count('wait'+ms)}타" for ms in ("0", "25", "45", "85")),
            f"감속 {count('slowdowns')}회 · 감속 후 최고 속도 도달 {count('recoveries')}회",
            f"85ms 원인 중 필수 대기 {count('boundary')}회 · 전면 확인 등 {count('verify')}회 · 터치 응답 {count('ack')}회 · 다음 키 준비 {count('nextKey')}회",
        ]
    return "\n".join(output)


if __name__ == "__main__":
    try:
        print(analyze(sys.stdin.read(16001)))
    except (ValueError, UnicodeError):
        sys.exit("진단 요약 형식 또는 집계값을 확인해 주세요. 입력 내용은 출력하지 않았습니다.")
