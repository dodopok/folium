import Foundation

/// Spreads small consecutive numbers. The same input gives the same result on every phone and every launch,
/// unlike `Hasher`, so a book always looks the same.
func stableHash(_ value: Int, salt: Int) -> Int {
    let mixed = UInt32(truncatingIfNeeded: (value + 1) &* 2_654_435_761 &+ salt &* 40_503)
    let scrambled = UInt32(bitPattern: Int32(bitPattern: mixed ^ (mixed >> 13)) &* 1_540_483_477)
    return Int(Int32(bitPattern: scrambled ^ (scrambled >> 15)).magnitude)
}
