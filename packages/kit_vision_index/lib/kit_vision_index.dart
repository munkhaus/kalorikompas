/// Pure-Dart on-device visual recognition & binary vector index kit.
///
/// Extracted and domain-generalized from MintStax's production MVIX v2 DINOv3
/// pipeline and BiteCanvas's on-device DINO personal meal memory.
///
/// Zero Flutter, SQLite, or HTTP package dependencies — compiles and runs
/// deterministically in `< 1s` across CLI, isolates, and mobile apps.
library;

export 'src/homography_and_exif.dart';
export 'src/mvix_codec.dart';
export 'src/ota_manifest_policy.dart';
export 'src/personal_visual_memory.dart';
