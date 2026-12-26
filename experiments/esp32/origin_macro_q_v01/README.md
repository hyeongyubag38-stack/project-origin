# ORIGIN Q Macro v0.1
별도 펌웨어 — ESP32 Dev Module (ESP32-D0WD-V3) 블루투스 키보드. 기존 ORIGIN 연산 코드를 수정하지 않는다. 기존 보드에 업로드하면 현재 실행 중인 스케치는 교체되므로 나중에 ORIGIN 연산 스케치를 다시 업로드하면 된다. OLED/추가 부품 없이 BOOT 버튼과 USB 시리얼 사용.

## 사용법
1. Arduino IDE에서 `origin_macro_q_v01.ino`를 단독 스케치로 열고 ESP32 Dev Module / 실제 USB COM 포트를 선택한다. Arduino-ESP32 3.x Bluedroid BLE 기본 라이브러리를 이용하며, 3.3.0의 공개 헤더/소스를 확인했다. 별도 BLE Keyboard 라이브러리는 필요 없다.
2. 업로드 후 Windows 설정 → Bluetooth 및 장치 → 장치 추가 → Bluetooth → **ORIGIN Q Macro**를 자신의 PC에 페어링한다. 다른 기기에는 연결하지 않는다.
3. 메모장을 열고 텍스트 입력칸에 포커스를 둔 다음 ESP32의 BOOT 버튼을 짧게 누른다(전원 켜거나 리셋할 때 누르지 않는다). 기본 10초 뒤 Q 물리 키를 한 번 누르고 놓는 동작 반복. 다시 BOOT 누르면 정지.
4. 필요하면 시리얼 모니터 하단 115200 baud, 새 줄 설정. `x`로 정지한 다음 `ms 5000` (5초), `ms 30000` (30초), `ms 60000` (1분) 등 입력. `s` 시작, `x` 정지, `i` 상태. 시리얼 모니터가 포커스일 때 입력 이벤트가 메모장에 전달되지 않으므로 시작 후 목표 창으로 전환한다. 간격은 250ms~1시간, 리셋 시 10초 기본값.
5. 자동 입력은 기본 OFF, 연결이 끊어지면 정지, 재연결 후 다시 시작 필요. Q key down은 40ms 후 release를 보낸다. 늦게 실행된 경우 누락된 입력을 한꺼번에 재생하지 않는다. 출력 글자는 실제 키보드 레이아웃/Caps Lock/IME에 따라 달라진다.

## 검증과 제약
- `g++ -std=c++17 -Wall -Wextra -Werror -fsanitize=undefined experiments/esp32/tests/test_origin_macro_q_timer.cpp -o /tmp/origin_q_timer && /tmp/origin_q_timer`: 로컬 PASS. Boot-off, interval, release, stop, connection loss/restart, delayed event, millis wrap 검증. BLE 스택/실물은 검증 대상 아님.
- Arduino-ESP32 3.3.0 header/API 확인 (BLEHIDDevice, BLEDevice, BLEServer, BLECharacteristic, BLESecurity, BLE2902). 실제 Arduino CLI/ESP32가 로컬에 없어 스케치 전체 컴파일, 페어링, Q 전송은 미검증. 4.x API 호환을 보장하지 않는다.
- Bluetooth bonding/암호화, notification 구독 검사를 사용한다. Just Works 방식은 MITM 보호가 없으므로 신뢰할 수 있는 환경에서 본인 장치에만 직접 연결한다. 실제 시간 간격은 OS/BLE 지연에 따라 다를 수 있다. 전원 차단 또는 블루투스 연결 해제로 즉시 중단 가능. 사용자 권한을 갖는 시스템에만 사용한다.
