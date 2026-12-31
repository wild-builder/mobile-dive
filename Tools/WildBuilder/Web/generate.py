#!/usr/bin/env python3
"""Regenerate SoriDive's four self-contained static pages, or verify with --check."""
from html import escape
import argparse
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
APP = HERE.parents[2] / "iOS" / "App"
POLICY = json.loads((APP / "SoriPrivacy.json").read_text(encoding="utf-8"))
CSS = (HERE / "theme.css").read_text(encoding="utf-8").strip()
MARK = (APP / "Assets.xcassets/SoriMark.imageset/SoriMark.svg").read_text(encoding="utf-8")
MARK = MARK.strip().replace('<svg ', '<svg aria-hidden="true" ').replace('#000000', 'currentColor')
POLICIES = {
    "OpenAI": "https://openai.com/policies/privacy-policy/",
    "OpenRouter": "https://openrouter.ai/privacy",
    "ElevenLabs": "https://elevenlabs.io/privacy-policy",
    "Apple": "https://www.apple.com/legal/privacy/",
    "GitHub": "https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement",
    "jsDelivr": "https://www.jsdelivr.com/terms/privacy-policy",
    "Hugging Face": "https://huggingface.co/privacy",
}


def wave():
    # Bézier ribbons around a quiet center echo the app's call view.
    lines = []
    for i in range(-8, 9):
        y = 8 * i
        lines.append(f'<path d="M0 84 C80 84 95 {84-y} 150 84 S227 {166+y//6} 286 84 S372 {14+y//2} 423 84 S550 84 590 84" />')
    return ('<svg class="wave" aria-hidden="true" viewBox="0 0 590 180" fill="none">'
            '<g stroke="currentColor" stroke-width="1.3" stroke-opacity=".35">'
            + ''.join(lines) + '</g></svg>')


def page_name(kind, lang):
    return kind + (".en" if lang == "en" else "") + ".html"


def paragraphs(*lines):
    return ''.join(f'<p>{escape(line)}</p>' for line in lines)


def steps(*items):
    return '<ol>' + ''.join(f'<li>{escape(item)}</li>' for item in items) + '</ol>'


def privacy(lang, t):
    date, description = POLICY[0][lang]
    sections = [(f'policy-{n}', row[lang][0], paragraphs(row[lang][1]))
                for n, row in enumerate(POLICY[1:], 1)]
    links = ''.join(f'<a rel="noreferrer" href="{url}">{name}<span aria-hidden="true">↗</span></a>'
                    for name, url in POLICIES.items())
    sections.append(('providers', t('외부 서비스 개인정보 처리방침', 'Provider privacy policies'),
                     f'<div class="providers">{links}</div>'))
    return date, description, sections


def support(t):
    intro = t('iPhone에서 소리다이브를 연결하고 한국어로 첫 통화를 시작해 보세요.',
              'Connect your iPhone and make your first voice request in SoriDive.')
    sections = [
        ('setup', t('처음 연결하기', 'Connect your iPhone'), steps(
            t('iOS 27 이상인 iPhone의 잠금을 풀고 신뢰하는 Wi-Fi에 연결하세요. 소리다이브에서 ‘아이폰 연결하기’를 누르고 로컬 네트워크 접근을 허용하세요.',
              'Unlock an iPhone running iOS 27 or later and connect to trusted Wi-Fi. In SoriDive, tap Pair this iPhone and allow Local Network access.'),
            t('iPhone 설정 → 개인정보 보호 및 보안 → 개발자 모드에서 소리다이브를 승인하세요. 재시동 안내가 나오면 재시동 후 잠금을 풀고 ‘켜기’를 누른 뒤 앱에서 다시 연결하세요.',
              'In iPhone Settings → Privacy & Security → Developer Mode, approve SoriDive. If prompted to restart, unlock the phone afterward, tap Turn On and pair again.'),
            t('‘연결 확인하기’를 누르세요. 로컬 VPN이 기존 VPN을 중단할 수 있습니다. 제어 파일이 필요하면 다운로드 안내를 확인하세요. 준비가 끝나면 ‘터치 테스트’로 연결을 확인하세요.',
              'Tap Check connection. The local VPN may interrupt another VPN. Review the download notice if control files are needed. Once setup is complete, choose Test one tap.'))),
        ('call', t('통화 시작과 종료', 'Start and stop a call'), paragraphs(
            t('Skydive를 사용할 수 있는 ChatGPT 계정으로 로그인하세요. 독립 앱의 로그인 화면에 Codex가 표시될 수 있습니다. ‘다른 AI 사용하기’에서 OpenRouter나 기기 내 AI도 선택할 수 있습니다.',
              'Sign in with a ChatGPT account that has Skydive access. Sign-in for this independent app may show Codex. More options also offers OpenRouter and on-device AI.'),
            t('‘통화 시작’을 누르고 외부 AI에 보낼 정보와 수신자를 확인하세요. 공유에 동의하면 마이크를 켜고 ‘전체 화면 공유’를 선택하세요. 홈 화면에서 “계산기 열고 47 곱하기 29 계산해 줘”라고 말해 보세요.',
              'Tap Start a Call. Review what you will share with any external AI and who receives it. If you agree, enable Microphone and choose Share Entire Screen. From the Home Screen, try “Open Calculator and multiply 47 by 29.”'),
            t('알림과 대화 내용도 공유됩니다. 앱을 다시 열거나 제어 연결이 끊겨도 공유가 계속될 수 있습니다. 민감한 내용을 열기 전에 iOS의 화면 공유 표시나 앱의 ‘통화 종료’로 중지하세요.',
              'Sharing includes notifications and conversations. It can continue if you return to the app or lose device control. Before opening private content, stop with the iOS sharing indicator or End call in SoriDive.'))),
        ('korean', t('한글 입력과 초안 확인', 'Enter Korean text'), paragraphs(
            t('메모, 카카오톡, ChatGPT에는 한글이 포함된 문장을 한 번에 한 줄씩 붙여넣습니다. 한 줄은 UTF-8 기준 최대 4,096바이트입니다. 기존 클립보드가 바뀌고 다른 Apple 기기에 동기화될 수 있습니다. iOS가 붙여넣기 허용 여부를 물을 수 있습니다.',
              'In Notes, KakaoTalk and ChatGPT, SoriDive pastes one line containing Korean at a time, up to 4,096 UTF-8 bytes. This replaces your clipboard and may sync it to other Apple devices. iOS may request paste permission.'),
            t('ChatGPT에서 기존 대화의 제목을 말하고 “이번 주 QA 결과를 A/B로 비교해 달라고 입력만 해 줘”라고 요청하세요. AI가 잘못 전송할 수 있으니 대화와 초안을 지켜보고 전송은 따로 요청하세요.',
              'Name an existing ChatGPT conversation and ask for a draft only. For example, “이번 주 QA 결과를 A/B로 비교해 달라고 입력만 해 줘.” AI can send by mistake. Watch the conversation and check the draft before asking to send.'),
            t('쿠팡과 네이버 등에서는 iPhone을 세로로 들고 한국어 표준 두벌식 자판을 전체 너비로 여세요. 검색어는 한글을 포함해 32자, 80타 이내로 말하세요. 빌드 72부터 영문과 기호 17개도 섞을 수 있습니다. 영문을 쓸 때는 지구본 키로 영어(미국)와 한국어를 오갈 수 있어야 합니다. 자판을 확인하지 못하면 입력이 멈춥니다. 설정 → 한글 자동 입력에서 최근에 멈춘 이유를 확인하세요.',
              'For Coupang, NAVER and other apps, use the full-width standard Korean two-set keyboard in portrait. Include Korean in your query and stay within 32 characters and 80 keystrokes. Build 72 adds English and 17 symbols. For mixed text the globe key must switch between Korean and English (US). If keyboard detection fails, typing stops. Check Settings → Automatic Korean input for the latest issue.'))),
        ('fix', t('연결 문제 해결', 'Troubleshoot a connection'), paragraphs(
            t('개발자 모드가 보이지 않으면 앱에서 먼저 연결을 시작하세요. 앱을 열어 둔 채 10초 기다렸다가 설정 앱을 완전히 닫고 다시 여세요.',
              'If Developer Mode is missing, start pairing in SoriDive. Leave it open for ten seconds, then close Settings from the app switcher and reopen it.'),
            t('MD-60이 표시되면 앱이 현재 화면을 확인할 수 없는 상태입니다. 기기 내 AI 설정이 진행 중이면 끝날 때까지 기다리세요. 작업을 저장하고 iPhone을 재시동한 뒤 잠금을 풀고 다시 시도하세요.',
              'MD-60 means SoriDive could not verify the foreground app. Let any on-device AI setup finish. Save your work, restart your iPhone, unlock it and try again.'),
            t('셀룰러 전용 환경에서는 외출 통화 단축어가 데이터를 잠시 껐다 켜며 핫스팟이 끊길 수 있습니다. 단축어를 중간에 멈췄다면 셀룰러 데이터가 다시 켜졌는지 확인하세요. 기존 VPN이 필요하면 통화 후 다시 연결하세요.',
              'The optional shortcut briefly toggles cellular data and can interrupt your hotspot. If the shortcut stops partway, check that cellular data is back on. Reconnect your previous VPN after the call if needed.'))),
        ('contact', t('베타 문의와 개인정보 요청', 'Feedback and privacy requests'), paragraphs(
            t('통화를 끝낸 뒤 소리다이브 설정 → 개인정보 보호 → 공유 동의 철회에서 외부 AI 공유 동의를 취소할 수 있습니다. 이미 전송된 정보의 삭제는 해당 서비스에 요청하세요.',
              'After the call, open SoriDive Settings → Privacy → Withdraw consent. To delete information already sent, contact the service that received it.'),
            t('TestFlight에서 소리다이브의 개발자 연락처로 문의하세요. 오류를 제보할 때는 앱 빌드, iOS 버전, 실패한 단계와 오류 코드만 적어 주세요. 인증 코드, 대화 내용, 페어링 정보, 기기 식별자와 개인 화면은 보내지 마세요.',
              'Use the developer contact for SoriDive in TestFlight. For an issue, include only the app build, iOS version, failed step and error code. Keep sign-in codes, conversations, pairing details, device identifiers and private screenshots out of your report.'))),
    ]
    return t('소리다이브 2.0 · iPhone', 'SoriDive 2.0 · iPhone'), intro, sections


def render(kind, lang):
    def t(ko, en):
        return ko if lang == 'ko' else en
    other = t('en', 'ko')
    name = t('소리다이브', 'SoriDive')
    label = {'privacy': t('개인정보 처리방침', 'Privacy policy'), 'support': t('사용 안내와 지원', 'Support')}
    more = 'support' if kind == 'privacy' else 'privacy'
    link = page_name(more, lang)
    date, description, sections = privacy(lang, t) if kind == 'privacy' else support(t)
    menu = '\n'.join(f'<a href="#{slug}">{escape(title)}</a>' for slug, title, _ in sections)
    article = '\n'.join(f'<section id="{slug}"><h2>{escape(title)}</h2>{detail}</section>'
                        for slug, title, detail in sections)
    return f'''<!doctype html>
<!-- Generated by Tools/WildBuilder/Web/generate.py -->
<html lang="{lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="light dark">
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
<title>{label[kind]} · {name}</title>
<meta name="description" content="{escape(description)}">
<link rel="alternate" hreflang="{other}" href="{page_name(kind, other)}">
<style>
{CSS}
</style>
</head>
<body id="top">
<header><nav aria-label="{t('메인','Main')}">
<a class="brand" href="{page_name('support',lang)}">{MARK}{name}</a>
<a href="{link}">{t('지원','Support') if more=='support' else t('개인정보','Privacy')}</a>
<a class="language" lang="{other}" hreflang="{other}" href="{page_name(kind,other)}">{t('English','한국어')}</a>
</nav></header>
<main>
<div class="intro">
{wave()}
<div class="eyebrow">{escape(date)}</div>
<h1>{label[kind]}</h1>
<p>{escape(description)}</p>
</div>
<div class="content">
<nav class="topics" aria-label="{t('목차','On this page')}">
{menu}
</nav>
<div class="article">
{article}
</div>
</div>
</main>
<footer><span>Wild Builder</span><a href="{link}">{label[more]}</a><a href="#top">{t('맨 위로','Top')} ↑</a></footer>
</body>
</html>
'''


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Exit nonzero if a published page differs")
    args = parser.parse_args()
    for kind in ('privacy', 'support'):
        for lang in ('ko', 'en'):
            path = HERE / page_name(kind, lang)
            data = render(kind, lang).encode("utf-8")
            if args.check:
                if not path.is_file() or path.read_bytes() != data:
                    raise SystemExit(f"Regenerate {path.name} with {Path(__file__).name}")
            else:
                path.write_bytes(data)
            print(path.name)
