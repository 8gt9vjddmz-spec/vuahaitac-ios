#!/usr/bin/env bash
# Tạo chứng chỉ + provisioning profile GIẢ (tự ký) chỉ để công cụ ADT chịu đóng gói IPA.
# IPA ra sẽ KHÔNG cài thẳng được: người dùng ký lại bằng chứng chỉ của mình (ESign...).
# Không chứa bí mật nào: chứng chỉ tạo mới mỗi lần build, mật khẩu cố định cho file tạm.
set -euo pipefail
export MSYS_NO_PATHCONV=1
OUT="${1:-build/sign}"
TEAM="VHT1234567"
APPID="com.loulx.vuahaitac"
PASS="vht-tam-thoi"
mkdir -p "$OUT"
cd "$OUT"

openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
  -keyout key.pem -out cert.pem \
  -subj "/UID=$TEAM/CN=iPhone Developer: VHT ($TEAM)/OU=$TEAM/O=VHT/C=VN" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=critical,codeSigning" \
  -addext "basicConstraints=critical,CA:FALSE"

openssl pkcs12 -export -inkey key.pem -in cert.pem -name "iPhone Developer: VHT ($TEAM)" \
  -out fake.p12 -passout "pass:$PASS" \
  -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1

openssl x509 -in cert.pem -outform DER -out cert.der
# ADT doc profile nhu van ban, tach theo khoang trang (giong dinh dang cua Apple) -> moi the 1 dong (plistlib)
PY=$(command -v python3 || command -v python)
"$PY" - "$TEAM" "$APPID" <<'PYEOF'
import plistlib, sys, datetime
team, appid = sys.argv[1], sys.argv[2]
d = {
    'AppIDName': 'VuaHaiTac',
    'ApplicationIdentifierPrefix': [team],
    'CreationDate': datetime.datetime(2026, 1, 1),
    'Platform': ['iOS'],
    'IsXcodeManaged': False,
    'DeveloperCertificates': [open('cert.der', 'rb').read()],
    'Entitlements': {
        'application-identifier': team + '.' + appid,
        'keychain-access-groups': [team + '.*'],
        'get-task-allow': True,
        'com.apple.developer.team-identifier': team,
    },
    'ExpirationDate': datetime.datetime(2036, 1, 1),
    'Name': 'VHT-tam-thoi',
    'ProvisionedDevices': ['00008030-000000000000002E'],
    'TeamIdentifier': [team],
    'TeamName': 'VHT',
    'TimeToLive': 3650,
    'UUID': '5A1C3E2B-7F00-4D6B-9C11-0E2D3F4A5B6C',
    'Version': 1,
}
open('profile.plist', 'wb').write(plistlib.dumps(d, sort_keys=True))
PYEOF

openssl cms -sign -nodetach -binary -outform DER \
  -signer cert.pem -inkey key.pem -in profile.plist -out fake.mobileprovision

echo "STOREPASS=$PASS"
ls -la
