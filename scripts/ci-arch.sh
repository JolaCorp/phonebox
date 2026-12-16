#!/usr/bin/env bash
set -euo pipefail
test "${GITLAB_CI:-}" = true && test "$PWD" = "$CI_PROJECT_DIR/Harness" || exit 1

download() {
  echo "Downloading $2"
  curl -4 -fsSL --retry 3 --retry-all-errors --connect-timeout 20 --max-time 300 "$1" -o "$2"
  printf '%s  %s\n' "$3" "$2" | "$4" -c -
}

download_any() {
  local out="$1" digest="$2" hasher="$3"
  shift 3
  local url
  for url in "$@"; do
    echo "Downloading $out from $url"
    if curl -4 -fsSL --retry 2 --retry-all-errors --connect-timeout 20 --max-time 240 "$url" -o "$out" \
      && printf '%s  %s\n' "$digest" "$out" | "$hasher" -c -; then
      return 0
    fi
    rm -f "$out"
  done
  echo "Failed to download verified $out from any mirror" >&2
  return 1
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
    dotnet test agent/PhoneBox.Agent.Tests -c Release --logger "console;verbosity=minimal"
    dotnet publish agent/PhoneBox.Agent -c Release -f net10.0 -r linux-x64 --self-contained -o release
    tar czf agent-release.tar.gz -C release .
    sha256sum agent-release.tar.gz | tee agent-release.sha256
    ;;
  android|sign)
    test "${CI_DEBUG_TRACE:-false}" != true
    if [[ $1 == sign ]]; then
      test -n "${PHONEBOX_ANDROID_SIGNING_CREDENTIAL:?Missing protected Android signing credential}"
      sha256sum -c panel-unsigned.sha256
    else
      test -z "${PHONEBOX_ANDROID_SIGNING_CREDENTIAL:-}"
    fi
    download https://corretto.aws/downloads/resources/21.0.13.1.2/amazon-corretto-21.0.13.1.2-linux-x64.tar.gz jdk.tar.gz \
      2aaa2a9a43143b20ff0b28c8d0da27407b97dc40b160d9a2f60a26965815e948 sha256sum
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
    bt="$ANDROID_HOME/build-tools/35.0.0"
    if [[ $1 == android ]]; then
      # Try official GitHub release first, then Gradle/mirror fallbacks with IPv4 forced.
      wrapper=android/gradle/wrapper/gradle-wrapper.properties
      digest=$(sed -n 's/^distributionSha256Sum=//p' "$wrapper")
      download_any gradle-8.11.1-bin.zip "$digest" sha256sum \
        https://github.com/gradle/gradle-distributions/releases/download/v8.11.1/gradle-8.11.1-bin.zip \
        https://services.gradle.org/distributions/gradle-8.11.1-bin.zip \
        https://downloads.gradle.org/distributions/gradle-8.11.1-bin.zip \
        https://mirrors.cloud.tencent.com/gradle/gradle-8.11.1-bin.zip \
        https://repo.huaweicloud.com/gradle/gradle-8.11.1-bin.zip
      sed -i "s|^distributionUrl=.*|distributionUrl=file://$HOME/gradle-8.11.1-bin.zip|" "$wrapper"
      export GRADLE_OPTS="${GRADLE_OPTS:-} -Djava.net.preferIPv4Stack=true"
      (cd android && bash gradlew --no-daemon --max-workers=3 testDebugUnitTest assembleRelease)
      cp android/app/build/outputs/apk/release/app-release-unsigned.apk panel-unsigned.apk
      sha256sum panel-unsigned.apk | tee panel-unsigned.sha256
    else
      umask 077
      python3 -B - "$bt" <<'PYTHON'
import base64, hashlib, json, os, pathlib, ssl, subprocess, sys, tempfile
EXPECTED_CERT_SHA256 = "5ea2f60a8281fc2f4c3c2903437b90fad7678d42fb7d0a8338082f24d71f6ec8"
bt = pathlib.Path(sys.argv[1])
raw = os.environ.pop("PHONEBOX_ANDROID_SIGNING_CREDENTIAL", "").strip()
if not raw:
    raise SystemExit("Missing protected Android signing credential")
try:
    if raw.startswith("{"):
        credential = json.loads(raw)
    elif pathlib.Path(raw).is_file():
        credential = json.loads(pathlib.Path(raw).read_text(encoding="utf-8"))
    else:
        raise ValueError("unrecognized credential format")
    if credential.get("project") not in (None, "phonebox") or credential.get("stage") not in (None, "dev"):
        raise ValueError("foreign signing identity")
    key_b64 = credential.get("private_key_pkcs8_base64") or credential.get("private_key_der")
    if not key_b64:
        raise ValueError("missing private key field")
    key_bytes = base64.b64decode(key_b64, validate=True)
    if "certificate_der_base64" in credential:
        cert_der = base64.b64decode(credential["certificate_der_base64"], validate=True)
        cert_pem = ssl.DER_cert_to_PEM_cert(cert_der)
    elif "certificate_pem" in credential:
        cert_pem = str(credential["certificate_pem"])
        cert_der = ssl.PEM_cert_to_DER_cert(cert_pem)
    else:
        raise ValueError("missing certificate field")
    if hashlib.sha256(cert_der).hexdigest() != EXPECTED_CERT_SHA256:
        raise ValueError("certificate fingerprint mismatch")
except Exception as exc:
    raise SystemExit(f"Invalid protected Android signing credential: {type(exc).__name__}") from None
with tempfile.TemporaryDirectory(dir=os.environ["TMPDIR"]) as tmp:
    tmp_dir = pathlib.Path(tmp)
    key, cert, aligned = tmp_dir / "key.pk8", tmp_dir / "cert.pem", tmp_dir / "panel-aligned.apk"
    key.write_bytes(key_bytes)
    cert.write_text(cert_pem, encoding="utf-8")
    subprocess.run([str(bt / "zipalign"), "-f", "4", "panel-unsigned.apk", str(aligned)], check=True)
    subprocess.run([str(bt / "apksigner"), "sign", "--key", str(key), "--cert", str(cert),
                    "--out", "panel.apk", str(aligned)], check=True)
PYTHON
      "$bt/apksigner" verify --print-certs panel.apk | grep -F 'certificate SHA-256 digest: 5ea2f60a8281fc2f4c3c2903437b90fad7678d42fb7d0a8338082f24d71f6ec8'
      "$bt/zipalign" -c 4 panel.apk
      "$bt/aapt2" dump badging panel.apk > badging.txt
      grep -F "package: name='net.oxog.phonebox.deskpanel'" badging.txt
      if grep -q 'application-debuggable' badging.txt; then exit 1; fi
      sha256sum panel.apk | tee panel.sha256
    fi
    ;;
  *) exit 2 ;;
esac
