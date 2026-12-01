# Vua Hải Tặc – app iPhone (Adobe AIR)

Phần vỏ iOS để chơi Vua Hải Tặc (game Flash, máy chủ LouLx trong máy ảo trên PC) bằng **Flash thật** (Adobe AIR, chế độ thông dịch), không dùng Ruffle.

- IPA chỉ chứa phần vỏ. Tài nguyên game (~1,6 GB) tải từ máy chủ web `vht-web` trên PC (cổng 8643) qua Wi‑Fi nhà hoặc Tailscale.
- Đăng nhập bằng trang web cũ ngay trong app, rồi app tự chạy `Main.swf` (bản `patched\Main.swf.ios` trên PC).
- Socket game đi chung cổng 8643. Máy chủ `vht-web` tự chuyển tiếp tới máy ảo (cổng 8002).

## Tải IPA
Bản mới nhất (chưa ký): https://github.com/8gt9vjddmz-spec/vuahaitac-ios/releases/download/latest/VuaHaiTac.ipa
→ Ký lại bằng ESign (chứng chỉ của bạn), rồi cài.

## Build
Mỗi lần đẩy lên nhánh `main`, GitHub Actions sẽ tự build:
1. macOS: biên dịch `LaunchScreen.storyboard`.
2. Windows: dùng AIR SDK (HARMAN) biên dịch `src/VhtLauncher.as`, rồi đóng gói `ipa-test-interpreter` bằng chứng chỉ tạm tự ký (`ios/fake-sign.sh`).
3. Đưa IPA lên Releases với tag `latest`.
