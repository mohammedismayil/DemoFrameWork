#!/bin/bash
set -euo pipefail

# Prevent accidental recursion if invoked from a nested build.
if [ "${SKIP_XCFRAMEWORK_GENERATION:-0}" = "1" ]; then
  echo "Skipping XCFramework generation (SKIP_XCFRAMEWORK_GENERATION=1)."
  exit 0
fi

PROJECT_DIR="${PROJECT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
PROJECT_PATH="${PROJECT_DIR}/DemoFramework.xcodeproj"
SCHEME="DemoFramework"
CONFIGURATION="Release"
OUTPUT_DIR="${PROJECT_DIR}/build"
FINAL_XCFRAMEWORK="${OUTPUT_DIR}/${SCHEME}.xcframework"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/${SCHEME}XCFramework.XXXXXX")"
trap 'rm -rf "${WORK_DIR}"' EXIT

DERIVED_DATA_PATH="${WORK_DIR}/DerivedData"
IOS_ARCHIVE="${WORK_DIR}/${SCHEME}-iOS.xcarchive"
SIM_ARCHIVE="${WORK_DIR}/${SCHEME}-Simulator.xcarchive"
STAGING_XCFRAMEWORK="${WORK_DIR}/${SCHEME}.xcframework"

# Run nested xcodebuild with a clean environment so outer Xcode build phase
# variables (SDKROOT, ARCHS, SYMROOT, OBJROOT, etc.) cannot leak in.
clean_env=(
  env -i
  "PATH=/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin"
  "HOME=${HOME:-/Users/$(id -un)}"
  "TMPDIR=${TMPDIR:-/tmp}"
  "SKIP_XCFRAMEWORK_GENERATION=1"
)
if [ -n "${DEVELOPER_DIR:-}" ]; then
  clean_env+=("DEVELOPER_DIR=${DEVELOPER_DIR}")
fi

echo "==> Archiving ${SCHEME} for iOS device (arm64)..."
"${clean_env[@]}" xcodebuild archive \
  -project "${PROJECT_PATH}" \
  -scheme "${SCHEME}" \
  -configuration "${CONFIGURATION}" \
  -destination "generic/platform=iOS" \
  -archivePath "${IOS_ARCHIVE}" \
  -derivedDataPath "${DERIVED_DATA_PATH}" \
  SKIP_INSTALL=NO \
  BUILD_LIBRARY_FOR_DISTRIBUTION=YES \
  SKIP_XCFRAMEWORK_GENERATION=1 \
  | tail -n 20

echo "==> Archiving ${SCHEME} for iOS Simulator (arm64 + x86_64)..."
"${clean_env[@]}" xcodebuild archive \
  -project "${PROJECT_PATH}" \
  -scheme "${SCHEME}" \
  -configuration "${CONFIGURATION}" \
  -destination "generic/platform=iOS Simulator" \
  -archivePath "${SIM_ARCHIVE}" \
  -derivedDataPath "${DERIVED_DATA_PATH}" \
  SKIP_INSTALL=NO \
  BUILD_LIBRARY_FOR_DISTRIBUTION=YES \
  SKIP_XCFRAMEWORK_GENERATION=1 \
  | tail -n 20

IOS_FRAMEWORK="${IOS_ARCHIVE}/Products/Library/Frameworks/${SCHEME}.framework"
SIM_FRAMEWORK="${SIM_ARCHIVE}/Products/Library/Frameworks/${SCHEME}.framework"
IOS_DSYM="${IOS_ARCHIVE}/dSYMs/${SCHEME}.framework.dSYM"
SIM_DSYM="${SIM_ARCHIVE}/dSYMs/${SCHEME}.framework.dSYM"

create_args=(
  -create-xcframework
  -framework "${IOS_FRAMEWORK}"
)
if [ -d "${IOS_DSYM}" ]; then
  create_args+=(-debug-symbols "${IOS_DSYM}")
fi
create_args+=(-framework "${SIM_FRAMEWORK}")
if [ -d "${SIM_DSYM}" ]; then
  create_args+=(-debug-symbols "${SIM_DSYM}")
fi
create_args+=(-output "${STAGING_XCFRAMEWORK}")

echo "==> Creating ${SCHEME}.xcframework..."
"${clean_env[@]}" xcodebuild "${create_args[@]}"

mkdir -p "${OUTPUT_DIR}"
rm -rf "${FINAL_XCFRAMEWORK}"
mv "${STAGING_XCFRAMEWORK}" "${FINAL_XCFRAMEWORK}"

echo "==> Generated: ${FINAL_XCFRAMEWORK}"
