#!/bin/sh
# Agent Manager injects its trace settings; they become configuration for ballerinax/amp. The rest arrives as BAL_CONFIG_VAR_*.
if [ -n "$AMP_OTEL_ENDPOINT" ]; then
  BAL_CONFIG_DATA=$(printf '[ballerina.observe]\ntracingEnabled = true\ntracingProvider = "amp"\n\n[ballerinax.amp]\notelEndpoint = "%s"\napiKey = "%s"\nserviceName = "%s"\n' "$AMP_OTEL_ENDPOINT" "$AMP_AGENT_API_KEY" "${BAL_CONFIG_VAR_AGENTID:-nordvik-agent}")
  export BAL_CONFIG_DATA
fi
exec java -XX:MaxRAMPercentage=65 -jar /app/app.jar
