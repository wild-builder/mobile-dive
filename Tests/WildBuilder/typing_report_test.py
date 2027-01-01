import sys
from pathlib import Path
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "Tools/WildBuilder"))
from typing_report import analyze

HEADER = "SoriDive KR v1 build=81 requests=1 shown=1\n"
LINE = ("#1 route=keyboard result=sent chars=5 taps=10 ms=600 cps=8.33 wait0=3 wait25=2 wait45=3 "
        "wait85=2 fastPct=30.00 slowdowns=1 boundary=1 verify=1 ack=0 nextKey=0 recoveries=1 "
        "maxFastRun=3 avgAckMS=25.00 maxAckMS=35")


class TypingReport(unittest.TestCase):
    def test_complete(self):
        result = analyze(HEADER + LINE)
        for value in ["8.33자/초", "30.0%", "감속 1회", "최고 속도 도달 1회", "필수 대기 1회"]:
            self.assertIn(value, result)

    def test_empty_or_partial(self):
        for value in ["SoriDive KR v1 build=81 requests=0 shown=0",
                      HEADER + "#1 route=blocked result=wrongLayout chars=5",
                      HEADER + "#1 route=paste result=sent chars=55",
                      HEADER + LINE.replace("sent", "interrupted").replace(" cps=8.33", "")]:
            self.assertNotIn("자/초", analyze(value))

    def test_recent_only(self):
        text = "SoriDive KR v1 build=81 requests=100 shown=12\n" + "\n".join(
            LINE.replace("#1 ", f"#{i} ") for i in range(89, 101))
        self.assertIn("12건 · 60자 · 7.200초", analyze(text))

    def test_malformed_input_is_rejected(self):
        for value in ["", "임의의 본문", LINE + " body=123", LINE + " ms=7", LINE.replace("wait0=3", "wait0=4"),
                      LINE.replace("8.33", "90.45"), LINE.replace("sent", "unknown"), LINE.replace("ack=0", "ack=1"),
                      LINE.replace("30.00", "90.00"), LINE.replace("ms=600", "ms=-1"), LINE.replace("#1", "#2")]:
            with self.assertRaises(ValueError):
                analyze(HEADER + value)


if __name__ == "__main__":
    unittest.main()
