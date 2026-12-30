#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
xcrun swiftc -swift-version 5 -parse-as-library -module-cache-path "${TMPDIR:-/tmp}/agent-signal-module-cache" \
  Sources/MonitorCore.swift Sources/AgentTypes.swift Sources/PricingAndCurrency.swift \
  Sources/MultiSourceParsers.swift Sources/AntigravityParser.swift Sources/SpeedAndPerfEngine.swift Sources/HistoryStore.swift \
  Sources/SystemAndTrafficMonitor.swift Sources/QuotaAndLan.swift Sources/SpeedVisualModel.swift \
  Sources/ThemeAnimationEngine.swift Sources/CharacterPackStore.swift Sources/CharacterRigEngine.swift Sources/AppUpdater.swift \
  Sources/StreetballMotion.swift \
  Tests/AgentSpeedFeatureTests.swift -lsqlite3 -framework Network -framework Metal -framework QuartzCore -o .build/AgentSpeedFeatureTests
.build/AgentSpeedFeatureTests
