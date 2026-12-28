#!/usr/bin/env python3
"""Package the isolated simulator's Korean fixtures into a standalone, offline gallery.

Run python3 Tools/WildBuilder/Brand/preview_ui.py after generating the icon and
simulator stills under build/SoriDive. Only these exact test fixtures are included.
"""

import argparse
import base64
from html import escape
from pathlib import Path
import struct
from string import Template

HERE = Path(__file__).resolve().parent
OUTPUT = HERE.parents[2] / "build" / "SoriDive"
# Keys are from Tests/Flight/run.sh, not user-provided filenames.
SCENES = (
    ("guest", "처음 설정", "처음 한 번, 세 단계로", "기기를 연결하고 터치와 입력을 확인한 뒤 ChatGPT로 로그인해요. 설정 앱에 다녀와도 이어서 준비할 수 있어요."),
    ("ready", "홈", "목소리로 움직이는\n나의 아이폰", "통화 시작을 누르면 화면 공유 안내로 이어져요. 스피커 버튼으로 AI가 답변을 읽어 줄지 선택할 수 있어요."),
    ("sharing", "화면 공유", "공유할 내용을 확인하세요", "마이크를 켜고 전체 화면 공유를 직접 승인해요. Skydive 통화 중에는 다른 앱과 알림을 포함한 화면과 음성이 OpenAI에 전달돼요."),
    ("listening", "통화 중", "필요한 일을 말해 보세요", "다른 앱으로 이동해서 말하거나 소리다이브에서 글로 답할 수 있어요. 화면 상단에서 공유 상태와 통화 시간을 확인하세요."),
    ("asking", "작업 승인", "허용할지 직접 결정해요", "AI가 승인을 요청하면 내용을 확인하고 허용하거나 거절하세요. 통화 종료 버튼은 승인 화면에서도 같은 자리에 있어요."),
    ("recovering", "다시 연결", "제어가 잠시 멈췄어요", "제어를 다시 연결하는 동안에도 화면과 음성 공유가 계속될 수 있어요. 공유를 멈추려면 통화를 종료하세요."),
    ("open-settings", "설정", "자주 쓰는 기능을 한곳에", "사용할 AI와 음성 답변을 고르고 제어 센터, 동작 버튼, Siri에서 통화를 시작하는 방법을 확인할 수 있어요."),
    ("open-korean", "한글 입력", "앱에 맞춰 입력해요", "메모, 카카오톡, ChatGPT에는 한 줄씩 붙여넣고, 쿠팡과 네이버에서는 지원되는 한글 자판을 눌러요. 붙여넣을 때는 iOS가 허용을 요청할 수 있어요."),
)
MODES = (("light", "라이트"), ("dark", "다크"))


def png(path):
    data = path.read_bytes()
    if not data.startswith(b"\x89PNG\r\n\x1a\n") or data[12:16] != b"IHDR":
        raise ValueError(f"Invalid PNG {path}")
    width, height = struct.unpack(">II", data[16:24])
    return "data:image/png;base64," + base64.b64encode(data).decode("ascii"), (width, height)


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--partial", action="store_true", help="skip incomplete pairs during development")
    args = cli.parse_args()
    scenes = []
    for key, name, heading, detail in SCENES:
        files = [OUTPUT / ("ko-" + mode) / (key + ".png") for mode, _ in MODES]
        if args.partial and not all(p.is_file() for p in files):
            print(f"Skipped incomplete pair {key}")
            continue
        scenes.append((key, name, heading, detail, files))
    home = next(i for i, item in enumerate(scenes) if item[0] == "ready")
    slides, controls = [], []
    for index, (key, name, heading, detail, files) in enumerate(scenes):
        active = index == home
        controls.append(
            f'<button data-key="{key}" aria-pressed="{str(active).lower()}" '
            f'data-title="{escape(heading)}" data-detail="{escape(detail)}">'
            f'<span aria-hidden="true">{index + 1:02d}</span>{escape(name)}</button>'
        )
        for (mode, label), file in zip(MODES, files):
            src, (width, height) = png(file)
            if not 0.42 <= width / height <= 0.49:
                raise ValueError(f"Expected an upright iPhone test fixture: {file}")
            hidden = "" if active and mode == "light" else " hidden"
            caption = escape(f"{name} · {label}")
            slides.append(
                f'<figure data-key="{key}" data-mode="{mode}"{hidden}>'
                f'<img src="{src}" width="{width}" height="{height}" draggable="false" alt="{caption}">'
                f'<figcaption>{caption}</figcaption></figure>'
            )
    icon, _ = png(OUTPUT / "Icons" / "WaveD-Default.png")
    html = Template((HERE / "preview_ui.html").read_text(encoding="utf-8")).substitute(
        icon=icon, slides="\n".join(slides), controls="\n".join(controls),
        first=escape(scenes[home][2]), detail=escape(scenes[home][3]), total=f"{len(scenes):02d}",
        current=f"{home + 1:02d}",
    )
    out = OUTPUT / "SoriDive.html"
    out.write_text(html, encoding="utf-8")
    print(f"{out} · {len(slides)} screens · {out.stat().st_size:,} bytes")


if __name__ == "__main__":
    main()
