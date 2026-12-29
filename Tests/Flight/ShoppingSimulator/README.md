# Korean keyboard simulator check

Run `bash Tests/Flight/ShoppingSimulator/run.sh` from the repository with Xcode, XcodeGen and an iOS 27.3 simulator runtime. A different installed runtime can be selected with `DIVE_KEYBOARD_RUNTIME`. Korean standard and English keyboards must be available in the simulator’s default languages.

The script creates a new iPhone 18 Pro simulator, stages a blank local UIKit search field, copies the production key maps, keyboard detector and mixed-language planner, and taps coordinates computed from screenshots. Each entry test compares the field value with a fixed phrase. All entry checks scale frames to the same 1536-pixel height limit used during a call. The tests cover full-width two-set Korean, switching to and from English QWERTY, uppercase Latin letters, both number and symbol panels, and standard and web search fields. The number and symbol tests cover the supported ASCII punctuation `.,?!-/:;()&@#%*+=`. No live account, speech, clipboard insertion or shopping service is involved.

The temporary simulator is deleted on exit. The script prints the local temporary directory containing the Xcode test results and screenshots of the fixture. A successful run verifies keyboard interaction in the fixture. It does not exercise WebRTC, third-party app navigation or real device touch delivery.
