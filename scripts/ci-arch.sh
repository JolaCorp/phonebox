#!/usr/bin/env bash
set -euo pipefail
test "${GITLAB_CI:-}" = true && test "$PWD" = "$CI_PROJECT_DIR/Harness" || exit 1

download() {
  curl -fsSL --retry 3 "$1" -o "$2"
  printf '%s  %s\n' "$3" "$2" | "$4" -c -
}

case "$1" in
  agent)
    download https://builds.dotnet.microsoft.com/dotnet/Sdk/10.0.405/dotnet-sdk-10.0.405-linux-x64.tar.gz sdk.tar.gz \
      04194d97c08e371b9a91fa0617ad23dc6b228d3f7c776201c01af1433d569f95f3f30c88c6617c3bbc70f54eb8b4c4333a8b02bdb3ec80fb684dce54e2a37da5 sha512sum
    export DOTNET_ROOT="$HOME/dotnet" DOTNET_CLI_TELEMETRY_OPTOUT=1
    mkdir "$DOTNET_ROOT"
    tar xzf sdk.tar.gz -C "$DOTNET_ROOT"
    export PATH="$DOTNET_ROOT:$PATH"
    dotnet --version
    dotnet test agent/PhoneBox.Agent.Tests -c Release --filter 'FullyQualifiedName~LanTests|FullyQualifiedName~PanelEventDevicesTests|FullyQualifiedName~PairingTests|FullyQualifiedName~PhoneAccess|FullyQualifiedName~RequestGate|FullyQualifiedName~StateFrame|FullyQualifiedName~Antigravity|FullyQualifiedName~GrokQuota|FullyQualifiedName~ClaudeQuota'
    dotnet publish agent/PhoneBox.Agent -c Release -f net10.0 -r linux-x64 --self-contained -o release
    tar czf agent-release.tar.gz -C release .
    sha256sum agent-release.tar.gz | tee agent-release.sha256
    ;;
  android)
    download https://github.com/adoptium/temurin21-binaries/releases/download/jdk-21.0.13%2B9/OpenJDK21U-jdk_x64_linux_hotspot_21.0.13_9.tar.gz jdk.tar.gz \
      d7f5d5cf865a2902b70ff549b97586a7d3f234e016f041ab447ea740c7d66d1c sha256sum
    download https://dl.google.com/android/repository/commandlinetools-linux-15859902_latest.zip tools.zip \
      4e4c464f145a7512b57d088ac6c278c03c9eea610886b35a5e0804e74eedf583 sha256sum
    export JAVA_HOME="$HOME/java" ANDROID_HOME="$HOME/sdk" GRADLE_USER_HOME="$HOME/gradle-cache"
    mkdir "$JAVA_HOME" "$ANDROID_HOME"
    tar xzf jdk.tar.gz -C "$JAVA_HOME" --strip-components=1
    export PATH="$JAVA_HOME/bin:$PATH"
    java -version
    (cd "$ANDROID_HOME" && jar xf ../tools.zip)
    manager="$ANDROID_HOME/cmdline-tools/bin/sdkmanager"
    printf 'y\n%.0s' {1..100} | bash "$manager" --sdk_root="$ANDROID_HOME" --licenses > licenses.log
    bash "$manager" --sdk_root="$ANDROID_HOME" 'platforms;android-35' 'build-tools;34.0.0' 'build-tools;35.0.0'
    (cd android && bash gradlew --no-daemon --max-workers=3 testDebugUnitTest assembleDebug)
    cp android/app/build/outputs/apk/debug/app-debug.apk panel-debug.apk
    "$ANDROID_HOME/build-tools/35.0.0/apksigner" verify panel-debug.apk
    sha256sum panel-debug.apk | tee panel-debug.sha256
    ;;
  *) exit 2 ;;
esac
