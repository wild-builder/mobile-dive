#!/bin/bash
# Host-only. Pass the actual Swift drag arguments to the native swipe builder.
# Stop at the in-memory path. No transport, Apple account or device is involved.
set -euo pipefail
umask 077
cd "$(dirname "$0")/../../.."
d="$(mktemp -d "${TMPDIR:-/tmp}/sori-scroll-native.XXXXXXXX")"
trap 'rm -rf "$d"' EXIT
{
    echo 'import Foundation'
    echo 'enum PhoneSetting { static let addresses: Set<String> = [] }'
    sed -n '/^enum Gesture:/,/^}/p' iOS/App/Channel.swift
    cat <<'SWIFT'
for (dy, target) in [(-8, 0.58), (8, 0.42), (-20, 0.5), (20, 0.5)] {
    var cursor = PilotCursor(width: 720, height: 1280)
    _ = try cursor.decode(["type":"computer.move", "x":360, "y":1280 * target], now: 1)
    let command = try cursor.decode(["type":"computer.scroll", "dy":dy], now: 2)
    guard case .action(let action) = command, let gesture = action.phoneGesture?.staying,
          gesture.valid, case let .drag(x,y,u,v,duration) = gesture else { fatalError("Missing drag") }
    precondition((0.30...0.70).contains(y) && x == u && (dy < 0 ? y > v : y < v))
    print(x, y, u, v, UInt32(duration * 1000))
}
SWIFT
} > "$d/main.swift"
swiftc -swift-version 5 iOS/App/{PilotAction,LaunchName}.swift "$d/main.swift" -o "$d/cases"
{
    cat <<'RUST'
use std::ffi::c_char;
#[derive(Debug, PartialEq, Clone)]
struct TouchscreenContact { identity:u8, touching:bool, x:u16, y:u16 }
enum Input { Touch(Vec<Touch>) }
pub struct RRDevice { result:Option<Vec<Touch>> }
unsafe fn run(device:*mut RRDevice, input:Result<Input, String>) -> *mut c_char {
    if let Ok(Input::Touch(path)) = input { (*device).result = Some(path); }
    std::ptr::null_mut()
}
RUST
    sed -n '/^fn on_screen(/,/^}/p; /^pub unsafe extern "C" fn rr_device_swipe(/,/^}/p;
            /^enum Touch {/,/^}/p; /^fn unit(/p; /^fn finger(/,/^}/p; /^fn drag_steps(/,/^}/p' \
        iOS/Vendor/RoamRun/RoamRunDevice/src/lib.rs
    cat <<'RUST'
fn main() {
    let mut device = RRDevice { result: None };
    let mut count = 0;
    for line in std::io::stdin().lines() {
        let args: Vec<f64> = line.unwrap().split_whitespace().map(|s| s.parse().unwrap()).collect();
        let [x,y,u,v,duration] = args[..] else { panic!("expected swipe arguments") };
        unsafe { rr_device_swipe(&mut device, x,y,u,v, duration as u32); }
        let path = device.result.take().expect("native swipe rejected");
        let mut points = Vec::new();
        let mut ms = 0;
        for step in path {
            match step {
                Touch::Wait(n) => ms += n,
                Touch::At(f) => {
                    assert_eq!(f.len(), 1);
                    assert_eq!(f[0].x, unit(x));
                    points.push((f[0].touching, f[0].y));
                }
            }
        }
        assert_eq!(ms, 274);
        assert_eq!(points.len(), 16);
        assert_eq!(points[0], (true,unit(y)));
        assert_eq!(points[14..], [(true,unit(v)), (false,unit(v))]);
        assert!(points[..15].iter().all(|p| p.0));
        assert!(points[..15].windows(2).all(|p| if v > y {p[1].1 > p[0].1} else {p[1].1 < p[0].1}));
        println!("PASS native vertical swipe {y} to {v}, 15 contacts + lift, {ms} ms");
        count += 1;
    }
    assert_eq!(count, 4);
}
RUST
} > "$d/probe.rs"
rustc --edition=2021 "$d/probe.rs" -o "$d/native"
"$d/cases" | "$d/native"
