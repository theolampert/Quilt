#!/usr/bin/env bash
set -euo pipefail

cd /Users/theo/repos/quilt/Quilt

echo "🔨 Building..."
if ! swift build 2>&1; then
    echo "❌ Build failed"
    exit 3
fi
echo "✓ Build succeeded"

echo ""
echo "🧪 Running tests..."
if ! swift test --enable-code-coverage 2>&1; then
    echo "❌ Tests failed"
    exit 2
fi
echo "✓ Tests passed"

echo ""
echo "🔍 Linting..."
if command -v swiftlint &> /dev/null; then
    if swiftlint 2>&1; then
        echo "✓ No linting issues"
    else
        echo "⚠️  Linting warnings (non-blocking)"
    fi
else
    echo "ℹ️  swiftlint not installed, skipping"
fi

echo ""
echo "✅ Validation complete"
exit 0
