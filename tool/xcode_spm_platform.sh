#!/bin/sh
# Raise FlutterGeneratedPluginSwiftPackage's iOS platform to match the
# Xcode project's deployment target.
#
# Why this exists: Flutter writes ios/Flutter/ephemeral/.../Package.swift
# with its own hardcoded minimum (13.0) and then patches it up to the
# project's target — but ONLY inside `flutter build` / `flutter run`
# (SwiftPackageManager.updateMinimumDeployment, called from ios/mac.dart).
# `flutter pub get` regenerates the file WITHOUT that patch, so any pub get
# leaves 13.0 behind and the next Xcode build dies with
#
#   The package product 'firebase-core' requires minimum platform version
#   15.0 ... but this target supports 13.0
#
# because Firebase needs iOS 15. Wired as a scheme pre-action so Xcode-driven
# builds self-heal; safe to run by hand too.
set -e

ios_dir="${SRCROOT:-$(cd "$(dirname "$0")/../ios" && pwd)}"
manifest="$ios_dir/Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage/Package.swift"
target="${IPHONEOS_DEPLOYMENT_TARGET:-15.0}"

# Nothing to do before the package is generated (fresh clone, post-clean).
[ -f "$manifest" ] || exit 0

current=$(sed -n -E 's/.*\.iOS\("([0-9.]+)"\).*/\1/p' "$manifest" | head -1)
[ -n "$current" ] || exit 0

# Only ever raise, never lower — mirrors Flutter's own guard.
highest=$(printf '%s\n%s\n' "$current" "$target" | sort -V | tail -1)
[ "$highest" = "$current" ] && exit 0

sed -i '' -E "s/\.iOS\(\"[0-9.]+\"\)/.iOS(\"$highest\")/" "$manifest"
echo "note: raised FlutterGeneratedPluginSwiftPackage iOS platform $current -> $highest"
