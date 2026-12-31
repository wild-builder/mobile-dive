# Korean keyboard simulator check

Run `bash Tests/Flight/ShoppingSimulator/run.sh` from the repository with Xcode, XcodeGen and an iOS 27.3 simulator runtime. A different installed runtime can be selected with `DIVE_KEYBOARD_RUNTIME`. Korean standard and English keyboards must be available in the simulator’s default languages.

The script creates a new iPhone 18 Pro simulator, stages a blank local UIKit search field, copies the production key maps, keyboard detector and mixed-language planner, and taps coordinates computed from screenshots. Each entry test compares the field value with a fixed phrase. All entry checks scale frames to the same 1536-pixel height limit used during a call. The tests cover full-width two-set Korean, switching to and from English QWERTY, uppercase Latin letters, both number and symbol panels, and standard and web search fields. The number and symbol tests cover the supported ASCII punctuation `.,?!-/:;()&@#%*+=`. No live account, speech, clipboard insertion or shopping service is involved.

For initial keyboard failures, the mixed-language tests also leave the empty field on Korean 123, Korean #+= and English 123 before entering 사과, 연필 and 우산. Another case begins on the English letter keyboard and enters 아이폰 18 Pro. Each test verifies the initial layer before running the production planner and compares the final field value. The fixture may relaunch once to clear first-launch keyboard education before any input. It never retries a text request.

The temporary simulator is deleted on exit. The script prints the local temporary directory containing the Xcode test results and screenshots of the fixture. A successful run verifies keyboard interaction in the fixture. It does not exercise WebRTC, third-party app navigation or real device touch delivery.

Run `bash Tests/Flight/ShoppingSimulator/plan.sh` for a faster host check of the production planner with a synthetic Korean keyboard. It compares generated tap order at 50, 100 and 200 characters, checks that stale Shift and unknown keyboard states stop input, and simulates interrupted taps. The simulator suite checks actual UIKit composition of 쌀, 값, 읽다, 왜, 얘, standalone initials, and a 50-character sentence. The long-line checks do not measure physical device latency.

Run `DIVE_TEST_200=1 bash Tests/Flight/ShoppingSimulator/run.sh` for a separate 200-character check. It types four copies of the 50-character fixture using 468 screen taps and compares the full field with the original text. This measures the simulator and XCTest, not live call latency.
