#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT="$ROOT_DIR/MenuTranslate.xcodeproj"

cd "$ROOT_DIR"

xcodegen generate

xcodebuild \
  -project "$PROJECT" \
  -scheme MenuTranslate \
  -configuration Debug \
  -derivedDataPath "$ROOT_DIR/.build/DerivedData" \
  test

