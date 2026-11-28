/// Target for xcframework builds. This is a separate file so that
/// our runtime code doesn't need to import build code.
///
/// - `native`: the host macOS architecture only.
/// - `universal`: macOS arm64 + x86_64 (the cmux macOS app's framework).
/// - `mobile`: `universal` plus iOS device and iOS simulator slices, for
///   cmux's iPhone app. The macOS slice stays so the iOS packages' host
///   `swift test` runs can link it.
pub const Target = enum { native, universal, mobile };
