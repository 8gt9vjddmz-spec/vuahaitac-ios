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

CERT_B64=$(openssl x509 -in cert.pem -outform DER | base64 | tr -d '\n\r')
cat > profile.plist <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>AppIDName</key><string>VuaHaiTac</string>
	<key>ApplicationIdentifierPrefix</key><array><string>$TEAM</string></array>
	<key>CreationDate</key><date>2026-01-01T00:00:00Z</date>
	<key>Platform</key><array><string>iOS</string></array>
	<key>IsXcodeManaged</key><false/>
	<key>DeveloperCertificates</key><array><data>$CERT_B64</data></array>
	<key>Entitlements</key>
	<dict>
		<key>application-identifier</key><string>$TEAM.$APPID</string>
		<key>keychain-access-groups</key><array><string>$TEAM.*</string></array>
		<key>get-task-allow</key><true/>
		<key>com.apple.developer.team-identifier</key><string>$TEAM</string>
	</dict>
	<key>ExpirationDate</key><date>2036-01-01T00:00:00Z</date>
	<key>Name</key><string>VHT tam thoi</string>
	<key>ProvisionedDevices</key><array><string>00008030-000000000000002E</string></array>
	<key>TeamIdentifier</key><array><string>$TEAM</string></array>
	<key>TeamName</key><string>VHT</string>
	<key>TimeToLive</key><integer>3650</integer>
	<key>UUID</key><string>5A1C3E2B-7F00-4D6B-9C11-0E2D3F4A5B6C</string>
	<key>Version</key><integer>1</integer>
</dict>
</plist>
EOF

openssl cms -sign -nodetach -binary -outform DER \
  -signer cert.pem -inkey key.pem -in profile.plist -out fake.mobileprovision

echo "STOREPASS=$PASS"
ls -la
