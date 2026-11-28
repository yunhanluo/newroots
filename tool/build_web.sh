#!/usr/bin/env bash
# Builds everything Firebase Hosting serves from build/site:
#   /       static, crawlable site (tool/build_site.dart)
#   /app/   Flutter web app
set -euo pipefail
cd "$(dirname "$0")/.."

target="${1:-lib/main.dart}"
rm -rf build/site
flutter build web --release -t "$target" --base-href /app/ -o "$PWD/build/site/app"
dart run tool/build_site.dart --out build/site
