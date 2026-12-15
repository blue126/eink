#!/bin/bash
# Use a Keychain identity for both executables. Never export the private key.
set -euo pipefail
app=${1:?Usage: bash sign-mac.sh path/to/NoteP.app}
identity=${NOTEP_SIGN_IDENTITY:-}
installed="$HOME/Applications/NoteP.app"
if [ ! -e "$installed" ] && [ -e /Applications/NoteP.app ]; then
    installed=/Applications/NoteP.app
fi
if [ -e "$installed" ]; then
    codesign --verify --deep --strict "$installed"
    installed_info=$(codesign -dv "$installed" 2>&1)
    if grep -q '^Signature=adhoc' <<< "$installed_info"; then
        echo "首次从临时签名迁移，macOS 可能要求重新授权。" >&2
        installed=''
    elif [ -z "$identity" ]; then
        # Pin the public leaf certificate from the installed application.
        certs=$(mktemp -d)
        trap 'rm -f "$certs"/leaf[0-9]*; rmdir "$certs"' EXIT
        codesign -d --extract-certificates="$certs/leaf" "$installed" 2>/dev/null
        identity=$(shasum -a 1 "$certs/leaf0" | awk '{print toupper($1)}')
    fi
fi
if [ -z "$identity" ]; then
    identities=$(security find-identity -v -p codesigning |
        awk '/"(Apple Development|Developer ID Application):/ {print $2}')
    if ! [[ "$identities" =~ ^[0-9A-Fa-f]{40}$ ]]; then
        echo "请用 security find-identity -v -p codesigning 查看证书，并设置 NOTEP_SIGN_IDENTITY 为目标证书的 SHA-1。" >&2
        exit 1
    fi
    identity=$identities
fi
if ! [[ "$identity" =~ ^[0-9A-Fa-f]{40}$ ]]; then
    echo "NOTEP_SIGN_IDENTITY 必须是 40 位证书指纹。不会回退到临时签名。" >&2
    exit 1
fi
if [ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" != local.notep.desktop ]; then
    echo "NoteP bundle identifier mismatch" >&2
    exit 1
fi
codesign --force --sign "$identity" --timestamp=none --identifier local.notep.desktop.video "$app/Contents/MacOS/video"
codesign --force --sign "$identity" --timestamp=none "$app"
codesign --verify --deep --strict --verbose=2 "$app"

# A different binary hash is normal. Each release must still satisfy the
# installed version's designated requirement and vice versa (Apple TN3127).
requirement() {
    codesign -d -r- "$1" 2>&1 | sed -n 's/^designated => //p'
}
for part in '' /Contents/MacOS/video; do
    next=$(requirement "$app$part")
    if [[ -z "$next" || "$next" == *cdhash* ]]; then
        echo "签名没有稳定的身份规则，已停止构建。" >&2
        exit 1
    fi
    if [ -n "$installed" ] && [ -e "$installed" ]; then
        previous=$(requirement "$installed$part")
        if [ -z "$previous" ] || ! codesign --verify -R="$previous" "$app$part" ||
           ! codesign --verify -R="$next" "$installed$part"; then
            echo "新版与已安装的 NoteP 签名身份不兼容。请核对 NOTEP_SIGN_IDENTITY。" >&2
            exit 1
        fi
    fi
done
