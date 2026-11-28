#!/usr/bin/env bash
# Installs Flutter, the Android SDK, and a stable release keystore.
# Safe to run again: existing tools and the keystore are left in place.
set -euo pipefail

SDK_ROOT="${HOME}/sdk"
FLUTTER_ROOT="${SDK_ROOT}/flutter"
ANDROID_HOME="${SDK_ROOT}/android-sdk"
SIGNING_DIR="${SDK_ROOT}/signing"
FLUTTER_URL="https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.50.1-stable.tar.xz"
CMDLINE_URL="https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip"

mkdir -p "${SDK_ROOT}"

if [[ ! -x "${FLUTTER_ROOT}/bin/flutter" ]]; then
  tmp="$(mktemp)"
  curl -fL --retry 3 -o "${tmp}" "${FLUTTER_URL}"
  tar -xJf "${tmp}" -C "${SDK_ROOT}"
  rm -f "${tmp}"
fi

if [[ ! -x "${ANDROID_HOME}/cmdline-tools/latest/bin/sdkmanager" ]]; then
  mkdir -p "${ANDROID_HOME}/cmdline-tools"
  tmp="$(mktemp)"
  curl -fL --retry 3 -o "${tmp}" "${CMDLINE_URL}"
  unzip -q "${tmp}" -d /tmp/android-cmdtools
  rm -rf "${ANDROID_HOME}/cmdline-tools/latest"
  mv /tmp/android-cmdtools/cmdline-tools "${ANDROID_HOME}/cmdline-tools/latest"
  rm -f "${tmp}"
fi

export ANDROID_HOME
export JAVA_HOME="${JAVA_HOME:-/usr/lib/jvm/java-21-openjdk-amd64}"
yes | "${ANDROID_HOME}/cmdline-tools/latest/bin/sdkmanager" --sdk_root="${ANDROID_HOME}" --licenses >/dev/null || true
"${ANDROID_HOME}/cmdline-tools/latest/bin/sdkmanager" --sdk_root="${ANDROID_HOME}" \
  "platform-tools" \
  "platforms;android-35" "platforms;android-36" \
  "build-tools;35.0.0" "build-tools;36.0.0" \
  "ndk;28.2.13676358"

sudo ln -sfn "${FLUTTER_ROOT}/bin/flutter" /usr/local/bin/flutter
sudo ln -sfn "${FLUTTER_ROOT}/bin/dart" /usr/local/bin/dart
"${FLUTTER_ROOT}/bin/flutter" config --no-analytics --android-sdk "${ANDROID_HOME}" >/dev/null

sudo tee /etc/profile.d/ql-android.sh >/dev/null <<EOF
export ANDROID_HOME="\${HOME}/sdk/android-sdk"
export JAVA_HOME="\${JAVA_HOME:-/usr/lib/jvm/java-21-openjdk-amd64}"
export PATH="\${HOME}/sdk/flutter/bin:\${ANDROID_HOME}/cmdline-tools/latest/bin:\${ANDROID_HOME}/platform-tools:\${PATH}"
EOF

mkdir -p "${SIGNING_DIR}"
chmod 700 "${SIGNING_DIR}"
if [[ ! -f "${SIGNING_DIR}/ql-release.jks" ]]; then
  password="$(openssl rand -base64 24)"
  keytool -genkeypair -noprompt \
    -keystore "${SIGNING_DIR}/ql-release.jks" \
    -alias qlrelease \
    -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass "${password}" -keypass "${password}" \
    -dname "CN=QingJian, OU=QingJian, O=QingJian, L=Shanghai, ST=Shanghai, C=CN"
  umask 077
  cat > "${SIGNING_DIR}/signing.env" <<EOF
ANDROID_KEYSTORE_PATH=${SIGNING_DIR}/ql-release.jks
ANDROID_KEYSTORE_PASSWORD=${password}
ANDROID_KEY_ALIAS=qlrelease
ANDROID_KEY_PASSWORD=${password}
EOF
  chmod 600 "${SIGNING_DIR}/signing.env"
  base64 -w 0 "${SIGNING_DIR}/ql-release.jks" > "${SIGNING_DIR}/ql-release.jks.b64"
  echo "Created a new release keystore at ${SIGNING_DIR}/ql-release.jks"
  echo "Put ql-release.jks.b64 and the passwords into GitHub Actions secrets before a signed release."
fi
