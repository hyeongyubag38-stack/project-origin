# ORIGIN — 지속 개발 기록 (append-only by stage)

## 유지 규칙 (2026-12-17 사용자 결정)
- 전체 시스템 재정비를 외부 피드백부터 시작한다. 큐 최적화에만 집중하지 않는다.
- 모든 의미 있는 개발 관련 내용(사용자 요구, 설계 선택, 변경 이유, 구현, 실패, 검증 수치/조건, 미해결 사항, 다음 작업)을 GitHub에 기록한다. 잘못된 판단은 근거와 수정 내용을 남겨 정정한다. 공개 저장소이므로 개인 정보, 비밀키, 비공개 대화 원문 및 허가 미확인 외부 파일은 제외한다.
- PROJECT_STATE.md에는 마지막 검증 완료 기준과 최신 미검증 변경을 구분한다. 이 로그에 단계별 상세를 추가하고 새 채팅에서도 반드시 읽는다.
- 코드 변경 전 최신 main 확인, 변경 후 커밋 SHA와 Actions run ID 기록. 테스트 결과를 확인할 때 실제 로그의 수치와 오류를 추가한다. 대기/실패를 PASS로 기록하지 않는다.
- 자동으로 모든 채팅을 보관하는 기능은 아니다. 개발 작업 및 결과 확인 시 문서를 직접 갱신한다.

## 전체 재정비 기준
외부 제공 ZIP: TalkFile_ORIGIN-feedback-and-code (1)(1).zip. 이번 세션에서 ZIP의 00-README-ko.txt와 수정본 hardware/rtl/origin_hca_matrix.v를 직접 확인했다. 외부 자료 전체를 저장소에 재배포하지 않고 기술적 요점만 기록한다. 외부 제공자의 기록상 미리 준비된 행렬 24건 4248→2616 clocks, 새 64-bit 입력/결과 경로 4200 clocks. 실제 주파수/전력 미측정. 이는 현재 main의 새 측정값이 아니다.
- REV01/REV01.1: signed subtotal 폭, clear_pending/drain, optimized engine, 행렬 feed 중첩, 경계 검증. 기존 검증 기준 577975a.
- R03.2d: 독립 bank memory 비교 완료; scheduler 연동 미완료.
- R04.1a: relational age queue 동등성 PASS, 합성 자원 증가. 기본 큐 교체 미결정.
- REV02: HCA matrix start/ready/reset 명령 수락 규칙.
- REV03 후보: adaptive auto_enable을 명령 수락 시 저장하고 외부 값 변경과 혼선 방지.
- REV04 후보: topology cost 가변 나눗셈 제거. 고정 4×4의 최적화가 미래 확장에 주는 영향 분리.
- R04.2/R04.3 후보: 관계형 큐의 비용 원인 분석/일괄 갱신/동일 인터페이스와 matcher 통합 비교.
- R05: bank 상태와 scheduler 연동. R06: 64-bit 외부 인터페이스와 HCA 연동. R07~R09: 전체 회귀, 합성/확장성, 실제 P&R/Fmax 검증. 단계명은 협업 제안이며 이후 수정 가능.

## REV02 — 명령 수락 및 reset (2026-12-17)
문제: 기존 origin_hca_matrix.v는 ready=state==0 이지만 내부는 K=1..64일 때만 start를 수락. invalid K 및 reset 시 외부 handshake와 내부 실제 수락이 불일치할 수 있었다.

설계 결정: 외부 피드백 수정본과 동일한 규약을 채택. start=0일 때 idle은 ready를 광고하며 K는 무관하다. start=1이면 K 범위가 유효한 경우만 ready가 1. reset 또는 busy에는 ready=0. 실제 실행 조건은 start && ready. invalid K를 수락하거나 done으로 보고하지 않는다. reset 중 실행 취소, 재시작 가능. default 상태 복구 시 pending도 0으로 정리. 기존 포트/연산기/feed/메모리/큐는 변경하지 않음. ready가 start 및 k_len에 조합 의존하므로 호출자는 ready를 기다리며 start를 내지 않는 식으로 valid 생성을 종속시키지 않는다. invalid 명령에는 별도 error 출력이 없으므로 호출자가 수정해야 함.

변경:
- hardware/rtl/origin_hca_matrix.v — [5a52209](https://github.com/hyeongyubag38-stack/project-origin/commit/5a522093c53755d4cae3543c4dc1a6a73cda27d4)
- hardware/tests/origin_hca_matrix_tb.v — [d79bbdc](https://github.com/hyeongyubag38-stack/project-origin/commit/d79bbdc61056d8950bec050d8a6ed82d86f01a7a)
- 기존 hca-matrix.yml이 변경된 testbench를 실행하므로 workflow 변경 없음.

검증 계획: reset 중 start, idle ready, K=0 및 65..127 전수 (64개 invalid), busy ready 차단, busy 중 reset/abort 후 8클럭 stale done 확인, 정상 복구, K=1..64 전체 signed 행렬곱 결과 16개씩 reference 비교. 기존 regression은 유지. 성능/합성 개선 단계가 아니라 정확한 인터페이스 보장 단계.
검증 상태: [run 49939711111](https://github.com/hyeongyubag38-stack/project-origin/actions/runs/49939711111) queued (head d79bbdc, push). 로컬 Icarus/Yosys 미설치, 실행 성공/실패 미확정. 이전 577975a 성공 기준과 분리한다.
다음 작업: REV02 결과 및 로그(REV02 COMMAND PASS, HCA MATRIX PASS)를 확인하고 문제 시 수정. 이후 REV03 auto_enable 명령별 보존 검토. 새로운 실험에 앞서 전체 피드백 로드맵 유지.

### REV02 검증 결과 갱신 (2026-12-17)
[Actions 49939711111](https://github.com/hyeongyubag38-stack/project-origin/actions/runs/49939711111), job 153924251107, head d79bbdc: completed/success. 실제 로그 확인: `REV02 COMMAND PASS all invalid K, reset, busy, abort/recovery`; `HCA MATRIX PASS 64 matrices all K=1..64`. 64개 invalid K 거절, 정상 64개 행렬 및 1024개 결과 비교, busy/reset 복구 통과. 나머지 회귀 workflow 일부 실행 중/대기 중이므로 전체 통과를 선언하지 않는다. 새 명령 제어의 합성 비용 및 실물 측정은 미수행. 다음 후보는 REV03 auto_enable 명령별 보존.

### REV02 전체 실행 상태 재확인 (2026-12-17 KST)
기술 기준 [d79bbdc](https://github.com/hyeongyubag38-stack/project-origin/commit/d79bbdc61056d8950bec050d8a6ed82d86f01a7a)의 push Actions 실행 목록 재조회: 27/27 completed/success, 실패 0, 대기/진행 0. 주요 run: matrix 49939711111, RTL 49939711219, MAC synthesis 49939711122, array synthesis 49939711887, cross-family DSP 49939711244, integrated scheduler 49939711125. matrix job의 실제 PASS 로그는 이전 기록 참조. 그 외 26개는 실행 상태 확인이며 개별 로그/자원 수치는 이번에 재검토하지 않음. 이 커밋에서 실행되지 않은 bank/relational 전용 워크플로 및 REV02 자체의 LUT/Fmax 변화는 별도 검증 대상. REV02 종료 기준 충족(실행된 CI 기준). 다음 작업 REV03: adaptive auto_enable 명령별 보존, 변경 전 기존 자동 분할 정책과 동시 작업의 영향 확인. 이번 확인에서는 RTL 변경 없음.

## REV03 — adaptive 자동 분할 정책의 명령별 보존 (2026-12-17)
- 문제: origin_top_v1의 matrix mode는 이미 mode[tail]을 command handshake에서 저장한다. adaptive controller는 live auto_enable로 모든 owner의 자동 분할을 전역 제어하여 수락 이후 입력 변화가 기존 작업의 정책을 바꾸었다.
- 설계: 현재 4타일 구조에 auto_job[3:0] (owner slot당 1 bit) 추가. cmd_valid && cmd_ready에서 해당 slot만 auto_enable을 캡처. owner 후보 선정과 split_ready 모두 auto_job[owner]에 종속. helper의 정책은 0, 결과 소비 시 owner/helper의 metadata clear, reset 시 전부 clear. reset 중 split 차단. 기존 bandwidth/adjacency/remaining/gain/grant/command-loading guard, 외부 포트, 데이터 경로, matrix mode, HCA scheduler 및 banked memory는 변경하지 않는다. 설정은 작업별 권한이지 split 실행 보장이 아니다. 외부 pin을 동작 중 전역 override로 사용하는 의미는 제거한다. 현재 타일 4개는 기존 구조의 크기이며 미래 N-tile parameterization은 별도 과제.
- RTL: [6e7c44f](https://github.com/hyeongyubag38-stack/project-origin/commit/6e7c44f3c89973bb70441919f031a42cca1cb654), hardware/rtl/origin_top_v1.v.
- Test: [cda8897](https://github.com/hyeongyubag38-stack/project-origin/commit/cda8897558bad0a3fbd036e1601e0951423dfdd8), hardware/tests/origin_auto_latch_tb.v. 16 B/clock K64, disabled->pin high, enabled->pin low, concurrent disabled/enabled, signed input reference arithmetic for 5 completed 2x2 jobs, slot reuse, reset abort and recovery. Monitor checks owner permission, helper isolation, expected splits and result counts. Expected PASS marker REV03 AUTO LATCH PASS completed=5 splits=2 mixed_splits=1 reset_abort=1. Expected counts are not measured results yet.
- CI: [6661885](https://github.com/hyeongyubag38-stack/project-origin/commit/666188542f04770add4f9874acfc0bfa969fe813), .github/workflows/rev03-auto-latch.yml. Existing rtl-test.yml includes original top-level test and benchmark. At first workflow list lookup, no runs returned for new head; execution outcome unverified. Local simulation/synthesis not run. Last verified technical baseline remains REV02 d79bbdc 27/27.
- Next: inspect dedicated workflow logs and existing top/benchmark regression for arithmetic and policy preservation; correct failures. Compare baseline/new resource count and cycles if needed (4 logical metadata bits are not a measured FF/LUT delta). Then REV04 topology cost division optimization per feedback; preserve legal topologies and deterministic ties.

### REV03 핵심 검증 결과 (2026-12-17 KST)
[Actions 49952235789](https://github.com/hyeongyubag38-stack/project-origin/actions/runs/49952235789), job 153966725726, head 6661885: completed/success. 실제 로그: `REV03 AUTO LATCH PASS completed=5 splits=2 mixed_splits=1 reset_abort=1`. 5개 정상 완료 2x2 signed reference jobs, 자동 분할 2회(혼합 정책 중 1회), reset 취소 1회. 전용 테스트 통과. 전체 push 실행 목록 27개 중 성공 3, 진행 5, 대기 19 (해당 조회 시점); 전체 회귀 미확정. 기존 RTL 회귀 [49952235838](https://github.com/hyeongyubag38-stack/project-origin/actions/runs/49952235838) 대기 중. 다음 작업: 전체 결과 확인 및 실패 수정 후 REV04 topology cost division 개선. LUT/FF/Fmax 실제 변화는 미측정.

## 하드웨어 실험 검토 — Arduino vs FPGA (2026-12-17)
사용자 질문: ORIGIN을 Arduino로 테스트할 수 있는가? 일반 UNO R3/R4 MCU에서는 C/C++ 기능 참조 모델, UART/SPI 호스트 또는 테스트 벡터 송수신 가능. RTL의 실제 병렬성, LUT/DSP, Fmax 및 회로 소비전력은 검증할 수 없다. MKR Vidor 4000은 Cyclone 10CL016 FPGA를 탑재하므로 소규모 RTL의 실제 구현 후보이나 전체 ORIGIN의 fitting을 보장하지 않는다. 현재 Xilinx Yosys 추정 LC와 Intel LE는 직접 비교 불가. 보드별 합성, pin/clock/reset 제약, 통신 wrapper 및 타이밍 검증 필요. 우선 MAC -> 2x2 tile -> 작은 scheduler -> 통합 순서의 실물 검증을 제안. 기존 Arduino 보유 모델은 미확인, 구매 결정 없음, RTL 변경 없음. 공식 자료: https://docs.arduino.cc/hardware/uno-rev3/ ; https://docs.arduino.cc/hardware/uno-r4-minima/ ; https://docs.arduino.cc/hardware/mkr-vidor-4000 ; https://docs.arduino.cc/tutorials/mkr-vidor-4000/vidor-gsvhdl .

### ESP32 실물 검증 후보 (2026-12-17)
Arduino IDE 2는 개발 환경이며 보드 모델은 아님. 사용자 ESP32 문의, 정확한 칩/보드 모델 미확인. 일반 ESP32는 최대 240 MHz, 520 KB on-chip SRAM, 모델에 따라 1/2 CPU core. ESP32-S3는 dual-core 최대 240 MHz, 512 KB SRAM 및 벡터 명령 지원. ESP32는 FPGA가 아니므로 Verilog 병렬 회로를 직접 구현할 수 없으며 C/C++ 기능 모델, 스케줄러/메모리 정책의 MCU 실행 및 시간 측정, 향후 FPGA 호스트 통신에 활용 가능. MCU 측정 시간과 RTL simulated clocks/Fmax는 구분. 모델 확인 후 선택하며 이번 논의에서 코드 변경 없음. 제조사 사양: https://www.espressif.com/en/products/socs/esp32-s3 ; https://docs.espressif.com/projects/esp-idf/en/v5.0/esp32/hw-reference/chip-series-comparison.html .

### ESP32 보유 보드 사진 확인 (2026-12-17)
사진의 양쪽 15핀 GPIO 배열, EN/BOOT 및 micro-USB, 금속 실드 모듈을 근거로 ESP32-WROOM-32 계열 DOIT ESP32 DEVKIT V1 호환 30핀 보드와 GPIO/전원 확장 기판으로 추정. 정확한 모듈 suffix, 제조사, flash, 칩 리비전은 미확인. Arduino IDE 2에서 DOIT ESP32 DEVKIT V1 또는 ESP32 Dev Module을 선택하고 본체 micro-USB 데이터 케이블로 연결하여 ESP.getChipModel(), ESP.getChipCores(), ESP.getCpuFreqMHz(), ESP.getFlashChipSize(), ESP.getFreeHeap() 출력으로 확인 권장. 별도 전원 동시 연결은 피한다. ORIGIN C++ 참조 모델과 단일/듀얼코어 비교의 실험 후보이며 RTL 성능의 실측이 아님. 사진은 공개 저장소에 올리지 않음. 이번 작업은 보드 식별 및 기록만 수행, 펌웨어 작성/업로드 및 하드웨어 실행 미수행.

### ESP32 외부 장치 확장 검토 (2026-12-17)
보유 ESP32 확장 기판의 GPIO를 통해 추가 MCU, 외부 SRAM/SD, 표시장치, 전류센서, 향후 FPGA를 연결하는 개념 검토. 여러 ESP32를 연산 노드로 사용해 호스트/스케줄러/worker 간 작업 분배, Split-K, 통신 비용, 부하 균형을 소프트웨어 실험할 수 있다. 추가 MCU가 실제 GPU MAC 회로가 되는 것은 아니며 전송 병목 때문에 속도 향상은 보장하지 않는다. SPI/I2C/UART/Wi-Fi 후보. GPIO 3.3 V 로직, 공통 GND, 핀 기능 및 전원 예산 확인 필요; 5 V 신호는 직접 입력하지 않는다. 먼저 보유 단일 ESP32로 검증하고 추가 부품은 필요에 따라 선택. 정확한 보드 및 추가 장치 모델 미확인, 배선/펌웨어/실측 미수행. 참고 https://docs.espressif.com/projects/esp-hardware-design-guidelines/en/latest/esp32/schematic-checklist.html .

### 실물 실험 구매 후보 (2026-12-17)
예산 미정, 보유 ESP32 및 확장보드 재사용. 1순위 Sipeed Tang Nano 20K (GW2AR-LV18, 20736 LUT4, 15552 FF, 48 18x18 multipliers, 828Kbit block SRAM, 64Mbit SDRAM, onboard programmer/USB UART); 보드 해외구매 가격 비교 약 4~5만원, 브레드보드 3~5천원, 점퍼선 3~5천원, USB 데이터 케이블 4~8천원, 기본 예상 합계 5~6.8만원 배송비 제외. 초기 FPGA 단독 USB UART로 MAC/타일부터 검증, ESP32 연결은 후속 선택. Gowin과 기존 Xilinx LUT/LC 수치는 직접 비교 불가. 구매 전에 대상 FPGA 합성 및 pin/voltage 검토 권장; 전체 ORIGIN fitting 미보장. 후속 선택: 멀티미터, 3.3V 호환 로직 분석기, 전류 측정 모듈, 필요시 추가 ESP32. 외부 SRAM/SD 및 별도 JTAG은 초기 필수 아님. 전원 각각 USB, 신호 연결 시 공통 GND 및 I/O bank 전압 확인, 5V GPIO 직접 입력 금지. 공식 자료 https://wiki.sipeed.com/hardware/en/tang/tang-nano-20k/nano-20k.html ; 가격 비교 https://catalog.11st.co.kr/pc/445509878?poc=pc&sortCds=DLV_INCLUDE . 구매, 합성, 실측은 아직 하지 않음.

### 보유 ESP32 우선 실험 구성 (2026-12-17)
사용자 질문: 새 FPGA 구매 대신 현재 보유 Arduino 호환 ESP32를 활용할 경우. 초기 필수 장비는 보유 ESP32 DevKit 추정 보드, 노트북, Arduino IDE 2, micro-USB 데이터 케이블(보유 시 추가 비용 0원). 확장 보드, 점퍼선, 추가 ESP32, 외부 메모리 및 측정 장비는 초기 연산 실험에 필수 아님. 독립 experiments/esp32 계열 C++ 참조 실험 후보: 보드 식별/기본 통신, signed INT8 MAC/INT32 누산 및 reference 검증, 2x2/4x4 행렬곱, 단일/듀얼코어 동일 workload 비교, 작업별 정책/Split-K 및 메모리 접근 모방, 이후 선택적으로 두 번째 ESP32 통신 실험. MCU 시간/throughput과 RTL simulated cycles/FPGA timing 구분. 기존 REV03/REV04 RTL 경로 변경하지 않음. 보드 연결, 펌웨어 및 실측은 아직 수행하지 않음. 추가 구매 결정 없음.

### ESP32 연산 발열 및 안전 검증 계획 (2026-12-17)
ESP32-WROOM-32 추정 보드의 정확한 레귤레이터 및 열 특성 미확인. 공식 WROOM-32 모듈 주변 동작 온도 -40~85°C는 표면 온도 한계가 아님. USB 단독 공급, 통풍되는 불연성/비전도성 바닥, Wi-Fi/BT 미사용, 80/160MHz 단일 코어 짧은 테스트부터 시작 후 240MHz/듀얼코어 및 장시간 부하로 단계적 확장. 외부 접촉식 센서 또는 적절히 보정된 표면 온도계로 모듈과 전원부 측정, 초기 실험의 보수적 표면 중단 기준 60°C (제조사 한계 아님), 급격한 발열/냄새/리셋/USB 이상 시 전원 차단. 부하 시간 제한, 정지 기능, FreeRTOS 양보 및 watchdog 유지. 온도 실측 전 자동 열 보호를 보장하지 않음. 실제 보드 측정/코드 수정 없음. 제조사 참고 https://docs.espressif.com/projects/esp-hardware-design-guidelines/en/latest/esp32/schematic-checklist.html ; https://www.espressif.com/sites/default/files/documentation/esp32-wroom-32_datasheet_en.pdf .

## ESP32 v0.1 — 단일 보드 실험 시작 (2026-12-17)
사용자 결정: 보유 ESP32 1개로 먼저 실험. 기존 RTL 경로와 분리, 추가 구매/배선 없음. [Sketch](../experiments/esp32/origin_esp32_v01/origin_esp32_v01.ino) commit 2d2e0592de8e2def3dd760b8d288631709f4aa40, [설치/검증 설명](../experiments/esp32/README.md) commit 099ce58d1146642bf5f5388771d2ff640c46a3a1. 보드 ID, core count, CPU clock, flash, free heap 출력. CPU 80MHz 요청 및 확인 실패 시 test 거절. 115200 serial에서 i=info, t=manual test, s=stop. signed INT8 전수 65536쌍 및 modulo 2^32 누산, 6개 경계 테스트; 예상 checksum=16384. 3초 제한/row 간 yield/5초 cooldown, 자동 연속 실행 없음. 온도 센서가 없으므로 자동 열 보호는 보장하지 않으며 이상 발열 시 USB 분리. 하나의 application task로 수행(다른 OS task가 다른 코어에서 실행 가능). 실행 시간은 검증/양보 포함, GPU/RTL 성능 지표 아님. 펌웨어 실제 보드 컴파일/업로드/실행 및 온도 실측 아직 미수행. 기존 sketch는 업로드 시 교체되므로 필요시 원본 백업. 다음: 실제 시리얼 출력 확인, v0.2 matrix reference 및 timing, 이후 dual-core 동일 workload 비교. 공식 설치 https://docs.espressif.com/projects/arduino-esp32/en/latest/installing.html .

### ESP32 실사용 연산 장치의 범위 (2026-12-17)
사용자 질문: 보유 Arduino 호환 ESP32를 실제 GPU 대체로 사용할 수 있는가. 일반 PC GPU/CUDA/그래픽 드라이버를 대체할 수 없음. 독립 MCU에서 소형 INT8 신경망 추론, 센서 처리, 소형 행렬 연산, 제한적 소프트웨어 그래픽 가능. USB serial 기반 Python 호스트가 연산을 위임하고 결과를 받는 ORIGIN coprocessor 실험은 가능하나 노트북 CPU 대비 속도 개선은 보장되지 않으며 통신/직렬화 비용 포함 end-to-end 측정 필요. 실제 실용화 후보: 독립 센서/분류 AI 노드 또는 비동기 보조연산. 단일 보드 v0.1 검증 이후 고려; 이번 논의에서 코드 변경/측정 없음. ESP32 명목 SRAM 520KB 중 전부를 모델에 사용할 수 없음. 공식 사양 https://docs.espressif.com/projects/esp-idf/en/v5.0/esp32/hw-reference/chip-series-comparison.html .

### ESP32 v0.1 설치 진행 (2026-12-17)
사용자가 Arduino IDE 설치 완료를 보고. 다음 실제 작업: Espressif stable package URL 등록, esp32 by Espressif Systems 설치, ESP32 Dev Module/COM 선택, CPU 80MHz 및 upload 115200(지원 메뉴에 한함), 기존 v0.1 sketch Verify/Upload, serial 115200에서 i 및 t 실행. 예상 65536 pairs, mismatch/edge errors 0, checksum 16384, MAC PASS. 실제 보드 인식/컴파일/업로드/결과 미확인. 오류 및 실제 로그를 확보한 뒤 행렬곱, 동일 workload 단일/듀얼코어, USB 명령 인터페이스, Python API 및 end-to-end 비교 순으로 진행. 기존 RTL 변경 없음. 공식 설치 문서 https://docs.espressif.com/projects/arduino-esp32/en/latest/installing.html .

### ESP32 v0.1 Windows 컴파일 오류 (2026-12-17)
사용자 보고: esp-x32 toolchain의 ar.exe가 임시 sketch build의 core.a에서 esp32-hal-tinyusb.c.o 읽기 중 `file truncated`, exit status 1. 컴파일/아카이브 단계 실패이며 보드 실행/과열 관련 증거 없음. 우선 스케치 저장, IDE 종료, 해당 %LOCALAPPDATA%/arduino/sketches 하위 빌드 캐시만 삭제 후 재컴파일. 재발 시 빈 setup/loop로 환경 격리, ESP32 Dev Module 선택 및 디스크 여유 확인, Espressif 보드 패키지 재설치 검토. 개인 로컬 경로 생략. 원인 확정 및 해결 여부 미확인, RTL/펌웨어 변경 없음. 참고 https://support.arduino.cc/hc/en-us/articles/7213793867036-Improve-compilation-time-with-Arduino-IDE .

### ESP32 v0.1 두 번째 컴파일 오류 (2026-12-17)
사용자 보고: Arduino-ESP32 4.0.0, esp-x32 2512/GCC 15.2.0 링크 단계에서 core main.cpp app_main의 `undefined reference to xTaskCreateUniversal`. 이전 core.a object truncation과 함께 캐시 또는 설치 손상/패키지 호환 문제 후보. upstream core에 해당 함수 선언/구현 존재; 특정 4.0.0 버그로 확정하지 않음. 권장 진단: Boards Manager에서 4.0.0 제거 후 공식 이전 3.3.12 설치, 스케치 저장 및 IDE 종료 후 %LOCALAPPDATA%/arduino 하위 sketches/cores 컴파일 캐시만 삭제, ESP32 Dev Module 및 80MHz/115200 설정, 최소 Serial.begin/delay 스케치 Verify 후 v0.1 재시도. 원본 스케치/RTL 수정 없음, 실제 해결 및 설치 상태 미확인. 로컬 개인 경로 생략. 공식 참고 https://github.com/espressif/arduino-esp32/releases ; https://github.com/espressif/arduino-esp32/blob/master/cores/esp32/esp32-hal-misc.c .

### ESP32 플랫폼 미설치 오류 (2026-12-17)
사용자 보고: `Platform 'esp32:esp32' not found: platform not installed`. 4.0.0 제거 이후 3.x 플랫폼 설치 미완료 또는 IDE 인식 실패 가능성. Boards Manager에서 esp32 by Espressif Systems 3.x 설치 완료 여부 확인, IDE 재실행 및 ESP32 Dev Module 재선택 후 최소 스케치 Verify. 검색되지 않을 경우 공식 package index URL 등록 확인. 실제 설치/해결 미확인, ORIGIN 코드 변경 없음.

### ESP32 3.3.1 설치 화면 확인 (2026-12-17)
사용자 IDE 화면에서 Espressif Systems esp32 3.3.1 설치됨, ESP32 Dev Module 선택, 4.0.0은 업데이트 후보로 확인. 출력에는 platform not installed 오류 표시. 이전 출력이 남았거나 IDE/CLI 인식 불일치 또는 설치 불완전 가능성. 스케치 저장 후 IDE 완전 재시작, 보드 재선택, Verify 우선. 재발 시 Arduino15/packages/esp32/hardware/esp32/3.3.1/platform.txt 존재 확인 후 필요한 경우 동일 버전 재설치. 4.0.0 업데이트 불필요. 실제 재컴파일 결과 미확인; 코드 수정 없음.

### ESP32 패키지 파일 부재 확인 (2026-12-17)
사용자 재시도 화면: ESP32 Dev Module COM4 표시, platform not installed 재발; 기본 Arduino15 경로의 3.3.1 폴더를 Windows가 찾지 못함. 기본 경로에서 파일 부재 확인, IDE가 다른 data 경로를 사용하는 가능성은 배제하지 않음. IDE 저장/패키지 제거/종료, 잔여 esp32 패키지 폴더를 packages 외부로 백업 이동, 디스크 여유 확인, 3.3.1 재설치 및 Platform installed 출력 확인, 실제 platform.txt 존재 및 최소 스케치 Verify. 설치 실패 시 첫 오류 로그 확보. 다른 보드/스케치 삭제 금지. 공식 지원 https://support.arduino.cc/hc/en-us/articles/360020846379-Compilation-error-Platform-not-found-platform-not-installed . 해결 아직 미확인; 코드 변경 없음.

### ESP32 4.0.0 클린 재설치로 진단 전환 (2026-12-18)
사용자는 3.3.1 플랫폼 인식 실패 후 4.0.0 재사용을 제안. 4.0.0에서 컴파일/링크까지 진행한 이력은 있으나 성공한 이력은 아님. IDE 2 자체는 유지, 스케치 저장 후 Boards Manager에서 3.3.1 제거, IDE 완전 종료, 기본 Arduino15/packages 하위 esp32 잔여 폴더를 packages 외부로 백업 이동(없으면 생략), %LOCALAPPDATA%/arduino/sketches 임시 빌드 캐시 정리(실제 소스/라이브러리 보존), 4.0.0 설치 완료 출력 확인 및 IDE 재시작. ESP32 Dev Module 재선택, 최소 Serial.begin(115200)/delay 스케치 Verify로 보드 패키지 문제 분리. 성공 시 원본 v0.1 Verify 및 COM 포트 업로드, 115200 모니터 확인 단계로 진행. 실패 시 첫 오류 로그 확보. 설치/컴파일/실기동 결과 미확인, RTL 및 펌웨어 변경 없음. 참고 https://support.arduino.cc/hc/en-us/articles/4407225360018-Uninstall-boards-from-Arduino-IDE .

### ESP32 OLED 표시 장치 진단 실험 (2026-12-18)
사용자는 ESP32에 OLED를 연결한 상태에서 테스트 코드 요청. 독립 스케치 `experiments/esp32/origin_oled_test/origin_oled_test.ino` 추가(커밋 ef7fdd4efabc2abf4145d981abfda66431432a34). 가정: 4핀 I2C SSD1306 128x64, 일반 ESP32 GPIO21 SDA/GPIO22 SCL, 모듈 3.3V 지원 여부 확인. Adafruit SSD1306/GFX 설치 필요. 100kHz I2C, 0x3C/0x3D ACK 검색 및 초기화 상태 시리얼 115200 출력; ORIGIN 제목/주소/증가 카운터/막대 1초마다 갱신. ACK/초기화 성공은 실제 화면 정상 표시를 보장하지 않음. 다른 OLED 컨트롤러(SH1106 등), 화면 크기 및 배선 미확인. Arduino 컴파일/업로드 및 실물 검증 미실시. 기존 MAC 스케치와 RTL 변경 없음. 이후 화면 정상 확인 후 MAC 성능/메모리 상태 표시 검토. 참고 https://docs.espressif.com/projects/arduino-esp32/en/latest/api/i2c.html ; https://learn.adafruit.com/monochrome-oled-breakouts/arduino-library-and-examples .

### ESP32 OLED 실물 출력 확인 (2026-12-18)
사용자 사진에서 ESP32 확장보드 및 4핀 OLED(GND/VCC/SDA/SCL) 연결 상태, OLED에 `ORIGIN`, `OLED DISPLAY TEST`, `I2C: 0x3C`, COUNT 일부 및 진행 막대 테두리 일부 출력 확인. 실제 OLED 화면 출력 및 해당 테스트 펌웨어 실행 확인; I2C 주소 0x3C. 단일 정지 사진으로 카운터 갱신/막대 움직임, 전체 픽셀의 정상 출력, 장시간 안정성, 정확한 컨트롤러/코어 버전은 확인 불가. 소프트웨어 MAC 정확성 및 성능은 아직 미검증. 다음 권장 단계: 기존 MAC v0.1 시험 독립 검증 후 OLED에 실제 연산 진행/성공 여부/측정 시간 표시(v0.2 별도 스케치); OLED 갱신 비용은 벤치마크 타이밍에서 분리. 원본 사진 및 개인 정보는 공개 저장소에 올리지 않음. 코드 변경 없음.

### ESP32 v0.2 OLED + MAC 정확성/속도 실험 (2026-12-18)
OLED 실물 출력 확인 이후 사용자 다음 단계 진행 요청. 기존 v0.1/독립 OLED/RTL 유지, `experiments/esp32/origin_esp32_v02/origin_esp32_v02.ino` 별도 추가(58db1a87185ea75935040ee24a30b973a0c1af84). 기존 80MHz 및 signed INT8/modulo 2^32 검증(65536쌍, 6개 edge, CHECKSUM=16384) 유지. 통과 시 volatile 입력 배열을 이용한 의존성 있는 스칼라 MAC 65536개/8행 chunk 별도 측정. OLED/Serial/정답 검증/yield는 타이밍 밖이며 loop/load/타이머/interrupt 비용은 포함됨. KERNEL_US 합, MAC_PER_SEC, BENCH_CHECKSUM=16384 출력. 실패/중단 시 속도 N/A. GPIO21/22, SSD1306 128x64, 0x3C/0x3D 탐색; READY 및 VERIFY/BENCH 진행, 최종 결과 표시; OLED 미인식에도 시리얼 사용 가능. t 수동 실행, s 중단, i 정보, 3초 협조적 제한(하드 실시간 아님), 5초 cooldown, 온도 보호 없음. 호스트 모의 API smoke test `run_host_smoke.sh`(352951942c89feaa2e1705532854b5bafb44ceb3), g++ -O2 -Wall -Wextra -Werror UBSan: normal/headless/clock/abort/deadline 5/5 PASS, 정상/헤드리스에서 cooldown 체크 포함, GitHub 소스/테스트 내용 로컬과 일치 확인. 실제 Arduino toolchain compile, OLED, 물리 성능 미검증. README 업데이트(8a32f49e6dc386c4c67ad34a2e6567d4f3ab2056). 다음: 실기 결과 확보 후 matrix/듀얼코어 진입; CPU 스칼라 성능이지 GPU 또는 RTL 성능 아님.

### ESP32 v0.2 첫 실물 MAC 벤치마크 확인 (2026-12-18)
사용자 OLED 사진에서 PASS, MAC:65536 E:0, TIME:12429 us, RATE:5272 kMAC/s 확인. 65536 / 0.012429 = 5272829.67 MAC/s (약 5.27 MMAC/s), OLED 정수 kMAC/s 출력과 일치. 80 MHz 기준 약 15.17 CPU clocks/MAC (코드 PASS는 실행 중 80 MHz 확인 조건 포함; 사진 CPU 줄 일부 가려짐). 곱셈/덧셈 각 1op 관례 환산 약 10.55 MOPS. 실제 v0.2 코드가 그대로 업로드되었다는 전제에서 독립 검증/edge/benchmark checksum 모두 PASS 조건 통과. 시리얼 원본 및 칩/코어/heap/정확한 패키지 버전은 아직 미확인. 단일 사진의 일부 상단 글자/픽셀 끊김 원인은 확정할 수 없음; 실제 눈으로 확인. 시간은 scalar MAC loop/load/timer/interrupt 포함 합산, OLED/검증/yield 제외; USB end-to-end/행렬곱/RTL/GPU 성능 아님. 1회 측정이라 변동성/열 안정성 미확인. 다음은 동일 조건 반복 3회(5초 이상 cooldown) 및 고정 8x8/16x16 INT8 matrix 검증, 기준 loop vs 전치/타일 접근 비교. 사진 및 개인정보 미업로드, 코드 변경 없음.

### ESP32 v0.3 행렬곱 메모리 접근 비교 (2026-12-18)
사용자의 다음 단계 요청, v0.2 실측 5.27 MMAC/s 이후 동일 MCU/80MHz/OLED에서 8x8 및 16x16 square INT8 행렬곱 비교. `experiments/esp32/origin_esp32_v03/origin_esp32_v03.ino`(ad4d8bd4a59fa002167cc46175fa65442d2b141f). baseline i/j/k B column stride vs B 전치 후 연속 row access, 동일 연산량/입력/INT32 출력, n-stride 동적 접근(n<=16), 독립 INT64 reference 다른 루프 순서와 전체 output check. 크기당 16개 deterministic fixture(0, signed extrema, full INT8 pseudorandom), 각 방식 8192/65536 MACs 합계 147456 timed MACs(두 방식), 순서 교대, fresh transpose overhead 별도 계측, kernel-only 및 prep-inclusive speedup, OLED 평균 BASE/OPT us(OPT=prep+kernel), serial 상세 aggregate, 실패/abort 시 rates N/A. CPU 80MHz 확인, manual t/i/s, cooperative 3s/5s cooldown, 실물 온도 보호 없음. Host `run_host_smoke.sh`(2b5e29a9ba0db1164c2988af5ec3bf026e983c52) g++ -O2 -Wall -Wextra -Werror UBSan 6/6 PASS (kernel 1..16 x 16 fixture, known 2x2, extrema, output canary; normal/headless/clock/abort/deadline + cooldown 확인). 코드/테스트 GitHub readback 동일 확인. README(3adc50c5b7db9925fc41dcab6e1b03d441811004). 실제 Arduino compile/실물 matrix 측정 미확인. 작은 MCU 데이터에서 전치 방식 성능 우위 보장 안 됨; scalar v0.2와 직접 성능 비교 불가. 기존 v0.1/v0.2, RTL 보존; 이후 실측을 토대로 tiling 및 재사용, 듀얼코어 전 단계 진행.

### ESP32 v0.3 실물 행렬곱 성능 확인 (2026-12-18)
사용자 시리얼 사진에서 N=16 REPEATS=16 MACS_PER_METHOD=65536 ERRORS=0 COMPLETE=1, BASE_US=17371 TRANSPOSE_KERNEL_US=16478 PREP_US=658, BASE_MAC_PER_SEC=3772724 TRANSPOSE_MAC_PER_SEC=3977181 OPT_TOTAL_MAC_PER_SEC=3824463, KERNEL_SPEEDUP=1.054 WITH_PREP_SPEEDUP=1.014, WALL_MS=212, ORIGIN MATRIX PASS 확인. 함께 제공한 1.27초 OLED 영상 여러 프레임에서 ORIGIN 0.3 BASE/OPT us, 8:143/146, 16:1086/1071, PASS E:0 확인(각 16회 평균 반올림, OPT는 전치 포함). 8x8 전치 포함 시간 약 2.1% 증가(143→146us, 정확한 시리얼 세부합계 미확인); 16x16 kernel 처리율 약 +5.42%, 전치 포함 처리율 약 +1.37%, 시간 17.371→17.136ms(약 1.35% 절감). 전치 준비 658us가 kernel 절약 893us 중 약 73.7% 상쇄; 16x16 순 절약 235us. 전체 212ms는 reference/OLED/yields 포함. 실제 보드에서 두 크기 모두 PASS 및 OLED 안정 출력 확인(짧은 영상), 1회 실행으로 성능 차이 반복 재현/발열 안정성 미검증. 소프트웨어 scalar 비교이며 RTL 하드웨어/GPU 가속 성능 아님. 다음 권장: 반복 측정, B 재사용 시 준비비용 amortization, 타일/row-reuse 방식, 고정 크기 강제 선택 대신 비용 기반 적응 정책 검토. 사진/영상 자체 및 개인정보 공개 저장소에 미업로드, 코드 변경 없음.

### ESP32 외부 연산 오프로딩 및 PoW 해시 실험 가능성 (2026-12-20)
사용자 질문: 현재 ESP32 ORIGIN으로 외부 연산 또는 채굴 가능한지. USB-serial Python host가 입력/작업 ID를 전달하고 보드에서 MAC/행렬곱/해시 계산 후 결과 반환하는 독립 연산 worker 가능. 현재 115200 baud 8N1 기준 binary 16x16 INT8 A/B 512 bytes + INT32 C 1024 bytes = 1536 bytes, 요청 후 반환 순차 UART 전송 이상적 최소 133.3ms(프레이밍/USB/OS/버퍼 추가 지연 제외), 실측 v0.3 opt 평균 1071us에 비해 병목. B/가중치 캐싱, batch, 데이터 재사용, checksum/length/job ID/timeout/error 검증, end-to-end 성능 측정 권장. GPU 직접 대체 또는 RTL 구현 아님. Bitcoin PoW는 SHA256d/nonce 탐색이며 MAC/s와 hash/s 직접 환산 불가. ESP32 SHA 가속 지원은 구체적 코어/빌드 설정에 따라 이용 여부 확인; 실제 BTC 채굴 수익 목적 비현실적, 로컬 low-difficulty synthetic nonce 탐색 및 hash/s 측정은 교육용 가능. 권장 별도 수동 bounded 실험, 80MHz baseline/5s cooldown, 실제 장치 열 및 지속 부하 미검증. 아직 오프로딩/해시 코드 구현 또는 실험 없음. 참고 https://docs.espressif.com/projects/esp-idf/en/v5.3.3/esp32/api-reference/kconfig.html ; https://developer.bitcoin.org/devguide/mining.html .

### 채굴 최적화 수익 규모 가정 분석 (2026-12-20; 순수 질문, 로드맵 변경 아님)
사용자는 채굴 최적화 시 수익 범위 문의. 2026-12-19 BTC hashprice $22.12/PH/day(Simple Mining/Luxor), USDKRW 1345.54, 30일 24h 가동·동일 hashprice 유지·pool/전기/장비/세금 미차감 기대 총매출: 100kH/s 0.00008929원/월, 1MH/s 0.00089290원/월(0.01086원/년), 10MH/s 0.008929원/월, 1GH/s 0.8929원/월, 1TH/s 892.9원/월, 100TH/s 89290원/월, 270TH/s 241083원/월. 다른 ESP32 프로젝트 약 1MH/s 보고(본 보드/80MHz 실측 아님). 10MH/s 등은 비교용 가정이며 달성 가능성 보장 없음. ASIC 예시 BITMAIN S21 XP 270TH/s 3645W, 2624.4kWh/30일, 가정 150원/kWh 전기 393660원/월, 전기료 차감 -152577원/월, 손익분기 전력 단가 약 91.86원/kWh(기타 비용 제외). 매출 10만원/월에 약 112TH/s 필요. solo 실제 수입은 기대값과 달리 대다수 0, difficulty 134.68T에서 1MH/s 평균 블록 발견 기대 대기 약 183억 년(난이도 불변이라는 단순 모델). MAC/s와 hash/s 환산 불가. 현실 가격·난이도·가동률 변동, 전력 실측 없음. 원래 프로젝트 AI 연산 최적화 방향 유지; 해시 코드/채굴/장비 구매 없음. 자료 https://www.simplemining.io/hashprice ; https://github.com/BitMaker-hub/NerdMiner_v2/discussions/839 ; https://support.bitmain.com/hc/en-us/articles/35383015643673-S21-XP-Specifications ; https://www.simplemining.io/stats .

### ESP32 SHA256d 최대 최적화 수준 추정 (2026-12-20; 순수 기술 질문)
현재 보드를 classic ESP32로 가정(정확 모델 미확인). 외부 개발자 보고: NerdMiner-Modded 약 950 kH/s sustained(하드웨어 약 930kH/s + 제2코어 SW 약 25kH/s), 해당 루프/엔진 240MHz에서 228 CPU cycles/nonce 모델 ~1.05MH/s 조건부 하드웨어 경로 ceiling(보편적 칩 최대치로 확정 아님); 다른 프로젝트 ~990kH/s 및 ~1MH/s. 합리적 최적화 목표 약 0.9~1.0MH/s at supported 240MHz 조건, 1.1MH/s stretch goal은 검증되지 않았고 2~10MH/s 단일 classic ESP32 기대 근거 없음. 80MHz 성능은 CPU/APB/엔진 경로 및 코드에 따라 다르므로 240MHz 값 단순 비례 금지. 단일 SHA-256과 Bitcoin SHA256d nonce/s, MAC/s 별도; 보드 모델, 정확도/유효 해시, thermal/power/sustained 측정 없이는 수치 보장 불가. 80MHz 기존 기준 유지, 새 구현/클럭 변경/로드맵 변경 없음. 자료 https://github.com/BitMaker-hub/NerdMiner_v2/discussions/834 ; https://github.com/bdlglua/NerdMiner-Modded-rewrite/blob/main/README.md ; https://documentation.espressif.com/ESP32_datasheet_en.pdf .

### 2보드 SHA256d 스케일링 가정 (2026-12-20; 순수 질문)
동일 classic ESP32 2개, 각 0.9~1.0MH/s 최적화가 실현된다고 가정하면 서로 겹치지 않는 nonce 범위/작업을 독립 실행해 aggregate 1.8~2.0MH/s 이상적 예상, 1.1MH/s stretch 각각이면 2.2MH/s 가정(미검증). 한 보드의 단일 해시 지연은 개선되지 않음; 작업 중복 방지와 유효 결과 검증, 각각 전력/열 조건 필요. 80MHz 실측 해시 성능 없음. 동일 hashprice 가정 총매출 2MH/s 약 0.00179원/월(전기료 제외 기대값). 오프로딩/AI 병렬화에는 통신 및 분할/합산 비용 때문에 선형 확장 보장 없음. 구매/실행/설계 변경 없음.

### OLED 배선 재연결 진단 (2026-12-20)
사용자 OLED 선이 빠진 후 코드 재요청. 사진에서 ESP32 및 G/V/S 확장보드, 4핀 OLED 배선 관찰되나 실제 각 GPIO/전원 rail 전압 확정 불가. USB 및 외부 전원 분리 후 기존 성공 배선 GND↔GND, VCC↔검증된 3.3V, SDA↔D21(GPIO21) S row, SCL↔D22(GPIO22) S row 복원 권장. 확장보드 V rail/jumper 전압 확인 전 5V 연결 금지. `experiments/esp32/origin_oled_reconnect/origin_oled_reconnect.ino`(9c3baeb28c6c56fb61dc5f9ba1b7fc57284f1557) 추가: 128x64 SSD1306, 100kHz, 0x3C/0x3D ACK 탐색, 115200 반복 상태 출력 및 1초 카운터, 연산 workload 없음. 디스플레이 실제 시각 확인 필요. 다른 핀 연결 시 사용자 실측/라벨 확인 후 상수 변경. v0.3 기존 headless fallback 유지(시리얼 `t` 가능), RTL/기존 MAC 코드 변경 없음. 실제 재연결/컴파일 미확인. 사진 자체 미업로드.

### OLED 재연결 컴파일 라이브러리 오류 (2026-12-20)
사용자 IDE 2.3.11 화면: ESP32 Dev Module/COM 선택, `fatal error: Adafruit_GFX.h: No such file or directory`로 컴파일 중단. OLED 배선/ESP32 보드 실행과 별개인 헤더 검색 단계 오류. Library Manager에서 `Adafruit GFX Library`(Adafruit), `Adafruit SSD1306`(Adafruit) 설치, 의존성 Adafruit BusIO 등 모두 설치 선택, 재검증. 이미 설치 표시 시 스케치북 위치/IDE 재시작 확인. 실제 설치·해결 여부 미검증. 코드/RTL 변경 없음. 개인 로컬 경로/사진 미업로드.

### OLED 코드 컴파일 성공, COM 포트 업로드 오류 (2026-12-20)
사용자 Arduino IDE 화면: sketch 327481 bytes(24% reported), global RAM 24784 bytes(7% reported), 이전 missing Adafruit_GFX 해결되어 컴파일 성공. esptool v5.3.1 serial COM4 `Could not open COM4, the port is busy or doesn't exist`, OSError(22,...,121), upload exit 2. 포트 자체 열기 실패이며 OLED 코드나 bootloader handshake 단계 오류 아님. IDE serial monitor/plotter/다른 프로세스 종료, USB 분리 후 ESP32 모듈 자체 USB 데이터 커넥터에 재연결, Tools>Port 또는 Device Manager (COM & LPT)에서 실제 나타나는 포트 재선택; 다른 케이블/USB 포트 및 PC 재시작 시도. 여전히 미인식이면 USB-UART 드라이버 유형/상태 확인, 배선 문제가 의심되면 모든 전원 분리 후 OLED를 임시 제거해 단독 보드 진단. BOOT 시도는 포트 정상 open 이후 연결 실패 시 별도. 원인 및 업로드 해결 미확인; 코드 변경 없음. 참고 https://docs.espressif.com/projects/esptool/en/latest/esp32/esptool/basic-options.html .

### OLED 재연결: COM3 열림 후 serial write timeout (2026-12-20)
사용자 화면에서 컴파일 성공(327481 bytes/24784 global RAM), COM3 및 Connecting...까지 진행 후 `A serial exception error occurred: Write timeout`(pySerial), exit status 1. 이전 COM4 open 오류와 구분: 포트 open 이후 write 실패로 USB 케이블/USB-UART 드라이버/전원/물리 배선/잘못된 포트 후보, 정확 원인 미확정. 우선 전원 및 USB 분리 후 OLED와 확장보드를 분리해 ESP32 단독 USB 데이터 연결(직접 PC, 다른 케이블/포트), Device Manager 포트 제거/등장 확인, upload speed 115200, serial monitor 종료 후 업로드. 연결 handshake 실패 시 BOOT 수동 모드 시도, 여전히 write timeout이면 해당 USB-UART 드라이버 상태와 다른 PC/케이블 확인. 정상 업로드 후 전원 차단하여 OLED 기존 핀 재연결. 코드/RTL 변경 없음, 해결 미확인. 공식 참고 https://docs.espressif.com/projects/esptool/en/latest/esp32/troubleshooting.html .

### COM4 반복 오류 및 포트 식별 안내 (2026-12-20)
사용자 USB 재연결 후 COM4 open error OSError 121/exit2 반복, COM 번호 변화가 없다고 보고. 같은 USB 장치에 동일 COM 번호가 재할당될 수 있으므로 번호 변경 자체는 성공 조건 아님. Windows Device Manager > Ports(COM & LPT) 목록을 켠 상태로 분리/연결 시 해당 항목의 disappearance/reappearance 확인(필요 시 새로 고침, 숨김 장치 항목 제외). 변화 없으면 ESP32 본체의 USB 데이터 커넥터, cable, PC USB port, 기타 장치/driver 인식 상태 점검; 올바른 포트가 확인되어도 열기 실패 시 serial monitor/다른 IDE/프로그램 종료 및 PC 재시작 후 재시도. 정확 원인/해결 미확인. 코드 변경 없음.

### COM3/COM4 블루투스 직렬 링크 식별 (2026-12-20)
사용자 장치 관리자에서 COM3/COM4 모두 ‘표준 Bluetooth 직렬 링크’로 표시된다고 보고. 두 포트는 ESP32 USB-UART 업로드 대상 포트로 볼 수 없으며, 기존 open/write timeout과 일치. ESP32 USB-UART 장치가 별도로 인식되는지 확인 필요: OLED/확장보드 전원 차단 및 필요시 분리, ESP32 모듈의 데이터 USB 포트에 알려진 데이터 가능 케이블로 PC 직접 연결, Device Manager > Ports 및 Other devices/USB controllers에서 분리/연결 시 나타나는 장치 확인. USB-SERIAL CH340/CP210x/USB Serial Device 등 실제 장치명 또는 hardware IDs 확인 후 해당 공식 드라이버만 검토; 임의 COM 선택/무작위 드라이버 설치 금지. 정확한 USB 인식 실패 원인 미확정. 코드 변경 없음.

### ESP32 실제 USB 데이터 단자 위치 확인 (2026-12-20)
사용자 보드 상세 사진에서 확장보드에 ESP32 개발보드 장착, ESP32 본체 왼쪽 중앙 EN/BOOT 버튼 사이 Micro-USB 단자 확인. USB 업로드용으로 해당 ESP32 모듈의 Micro-USB를 노트북 데이터 케이블로 연결하도록 안내; 확장보드 왼쪽 외곽 USB-C/Micro-USB/DC 전원 입력은 데이터 업로드 대상이라고 단정하지 않음. OLED 4개 선은 보드 하단 왼쪽 전원 헤더 인근으로 보이므로 정확한 연결 미확인, 모든 전원을 끈 상태에서 일단 분리 후 단독 테스트 권장. 장치 관리자(작업 관리자와 구분) 스크린샷 불가 시 휴대폰 사진 또는 장치명 문자 전달 요청. USB 인식/업로드 성공 아직 미확인. 사진 및 개인정보 미업로드, 코드 변경 없음.

### 장치 관리자 USB 포트 리셋 실패 관찰 (2026-12-20)
사용자 사진에서 Ports 목록에 Bluetooth COM3/COM4만 존재, USB controllers 아래 노란 경고 `알 수 없는 USB 장치(포트 다시 설정 실패)` 확인. ESP32 USB 분리 시 경고가 사라지는지 확인 전 해당 장치 동일성 미확정. 동일 장치라면 USB enumeration 단계 실패로 VID/PID/USB-UART 정상 인식 전 단계(단순 CP210x/CH340 드라이버 미설치로 확정하지 않음). 모든 전원 끈 뒤 OLED/확장보드 분리, ESP32 본체 데이터 케이블 직접 PC 연결, 알려진 데이터 케이블/다른 포트/PC 재시작/다른 PC 비교. 해당 장치로 확인된 unknown USB 항목만 제거 후 재연결/하드웨어 변경 검색 가능(USB root hub/host controller/Bluetooth 제거 금지). 계속 재발 시 board USB 커넥터/USB-UART/전원 또는 PC USB 경로 의심, 손상 확정 아님. 속성 일반 오류 코드/하드웨어 ID 확인 요청. 공식 참고 https://learn.microsoft.com/en-us/windows-hardware/drivers/usbcon/case-study--troubleshooting-an-unknown-usb-device-by-using-etw-and-netmon ; https://support.microsoft.com/ko-kr/windows/hardware/drivers/error-codes-in-device-manager-in-windows . 코드 변경 없음, 사진 미업로드.

### Espressif package index URL 및 USB 인식 구분 (2026-12-20)
사용자 제시 https://raw.githubusercontent.com/espressif/arduino-esp32/gh-pages/package_esp32_index.json 확인: Espressif Systems 보드 매니저 JSON (4.0.0 등 core/tool download metadata). 공식 설치 권장 URL https://espressif.github.io/arduino-esp32/package_esp32_index.json . 보드 컴파일 패키지와 Windows USB-UART 장치 인식은 별개. 현재 컴파일 성공 및 esptool 실행 확인으로 core 설치는 기능하는 상태; URL 추가/변경으로 USB 포트 리셋 실패 해결 기대 근거 없음. ESP32 본체 USB 연결 시 unknown device 변화 확인, 데이터 케이블/포트/본체 단독 비교 후 정상 USB enumeration 및 chip-specific driver 확인 권장. 패키지 재설치/코드 변경 없음, 문제 미해결. 공식 https://docs.espressif.com/projects/arduino-esp32/en/latest/installing.html ; https://docs.espressif.com/projects/esp-idf/en/latest/esp32/get-started/establish-serial-connection.html .

### USB 인식 오류 지속 (2026-12-21)
사용자 패키지 URL 검토 이후에도 노트북 USB 인식 오류 지속 및 COM4 open error 재발. 기존 COM4가 Bluetooth 직렬 링크임을 확인했으므로 추가 IDE 재설치/버전 변경/COM3/4 업로드 재시도보다 USB enumeration 복구 우선. ESP32 본체 단독(전원 차단 후 OLED/확장보드 분리), 검증된 다른 데이터 케이블 및 다른 PC USB 단자, 가능하면 다른 노트북 교차시험. Unknown USB 장치(포트 리셋 실패)가 ESP32 분리 시 사라지는지, 교체 케이블/다른 PC 사용 결과 확인 필요. 모든 조건에서 같은 오류면 USB 커넥터/USB-UART 등 하드웨어 문제 가능성 상승하나 확정 아님. 실제 장치 VID/PID/정상 포트 확보 전 무작위 드라이버 설치 금지. 기존 소스 변경 없음.

### ESP32 USB 장치 동일성 확인 (2026-12-21)
사용자 확인: 빨간 LED 점등, ESP32 USB 분리 시 `알 수 없는 USB 장치(포트 다시 설정 실패)` 사라짐, 다른 USB 케이블 아직 미시험. 해당 USB 인식 실패 항목이 ESP32 연결에 대응함 확인. VBUS 전원 일부 공급됨은 관찰되나 USB 데이터 정상/전원 안정성/MCU 실행을 증명하지 않음. 우선 본체만 PC에 직접 연결하여 검증된 데이터 Micro-USB 케이블 교체 및 다른 포트 비교; 가능하면 이전 정상 동작 케이블이나 다른 컴퓨터 사용. 동일 오류 지속 시 USB-UART/단자/PC 드라이버 등 추가 진단. 보드 손상 확정 아님. 코드 변경 없음.

### 예비 USB 케이블 없는 경우의 복구 절차 (2026-12-21)
사용자 교체 케이블 미보유. 확인된 ESP32 대응 unknown USB 장치만 장치 관리자에서 제거(드라이버 패키지 삭제 불필요), USB 분리 및 Windows 재시작, 전원 차단 상태에서 OLED/확장보드 분리 후 기존 케이블을 본체에 직접 다른 PC USB 단자로 연결. 허브/외부전원 사용하지 않음. 정상 포트 생성 여부 확인. 같은 케이블로 다른 Micro-USB 데이터 가능한 기기 또는 다른 PC 교차시험이 가능하면 수행. 계속 port-reset failure면 케이블과 board USB path 문제 분리에는 교차시험/대체 케이블 필요; ESP32 현재 firmware에 OTA 미구현이므로 USB 인식 없이 무선 업로드로 바로 대체 불가. 해결 여부 미확인, 기존 코드 변경 없음.

### 다른 노트북에서 CP2102 USB-UART 인식 확인 (2026-12-21)
사용자 교차시험 사진: 다른 Windows 노트북 Device Manager > Other devices에 `CP2102 USB to UART Bridge Controller` 노란 경고로 표시. USB enumeration 성공 및 USB-UART chip 식별(해당 USB 연결 변화로 최종 확인 권장), 기존 보드/케이블 완전 고장 가능성 감소; 일시 접촉 문제 배제 불가. 현재는 VCP driver 미설치/미연결 가능성 높음(장치 속성 code 확인 필요). Silicon Labs 공식 CP210x Universal Windows Driver 다운로드/압축 해제, 해당 장치 우클릭 Driver update > Browse my computer, extracted folder/include subfolders 지정; 성공 시 Ports(COM & LPT)에서 CP210x COM 번호 확인, Arduino 실제 포트 선택/업로드. 원래 노트북의 port reset failure는 별개 단계일 수 있으므로 드라이버 설치만으로 해결 보장 없음. 해당 공식 https://www.silabs.com/software-and-tools/usb-to-uart-bridge-vcp-drivers?tab=downloads . 실제 VCP 설치/COM/업로드 아직 미확인. 코드 변경 없음.

### 새 Windows 노트북 ORIGIN ESP32 개발환경 설치 순서 (2026-12-21)
사용자 CP2102가 인식되는 다른 노트북에서 처음부터 시작 결정. 1) Silicon Labs CP210x Universal Windows Driver(공식 v11.6.0 확인) ZIP 풀고 Device Manager CP2102 update driver > browse 추출 폴더/include subfolders, 실제 COM 확인. 2) Arduino IDE 2.3.11 Windows installer(공식 페이지). 3) Preferences Additional Boards Manager URLs https://espressif.github.io/arduino-esp32/package_esp32_index.json, Boards Manager `esp32 by Espressif Systems` 4.0.0 우선(이전 성공 버전 확인 가능하면 그 버전 고정; 이전 4.0.0 설치/캐시 오류 이력 유의), Arduino Nano 전용 `Arduino ESP32 Boards`와 구분. 4) Library Manager Adafruit GFX Library 및 Adafruit SSD1306, Install All dependencies(Adafruit BusIO), Wire core 내장. 5) ESP32 Dev Module, 실제 CP210x COM, upload speed 115200, 최소 Serial READY sketch verify/upload, 115200 monitor 확인. 6) 전원 분리 후 검증된 OLED 배선 3.3V/GND/GPIO21 SDA/GPIO22 SCL, reconnect test then v0.3. GitHub 코드 브라우저 접근만으로 사용 가능, Git/Python/VS Code/별도 esptool/CH340 driver는 지금 필수 아님. 설치 성공 및 실제 package 버전 아직 미확인. 기존 소스 보존. 공식 https://www.arduino.cc/en/software ; https://www.silabs.com/software-and-tools/usb-to-uart-bridge-vcp-drivers?tab=downloads ; https://docs.espressif.com/projects/arduino-esp32/en/latest/installing.html .

### New laptop: Arduino IDE index initialization (2026-12-21)
- Observed: Arduino IDE 2.3.11 Library Manager and Boards Manager show no entries; output shows built-in libraries already installed. No explicit error visible in the provided output.
- Diagnosis pending: index download or IDE/CLI initialization issue, independent of ESP32 USB/CP2102 enumeration.
- Triage: close all IDE windows, verify internet, disconnect ESP32, restart IDE and allow 3–5 minutes for initialization. Check accessibility of https://downloads.arduino.cc/packages/package_index.json, https://downloads.arduino.cc/libraries/library_index.json.gz and https://espressif.github.io/arduino-esp32/package_esp32_index.json; try another network if downloads fail. If still blank, inspect earliest output lines for index/CLI errors before modifying caches. Preserve existing sketches and installed packages.
- Status: resolution and target hardware tests not yet verified.

- Follow-up: user reports ESP32 board package installation failed with a network-related message. Exact error text is not yet available; test another network, retry the stable Espressif board package, and capture full installation error if it persists. No hardware failure or successful installation inferred.

- Follow-up screenshot: board index now loads, Espressif platform `esp32:esp32:3.3.12` selected. Installation fails after listing `arduino:dfu-util@0.11.0-arduino5` and `esp32:esp-rv32@2601`, with `Error: 13 INTERNAL: Download failed: performing HEAD request` to `release-assets.githubusercontent.com`. Error suffix is clipped; root cause (timeout, TLS, proxy, or connectivity) is unconfirmed. Proposed reversible timeout mitigation: close IDE, back up `%USERPROFILE%\.arduinoIDE\arduino-cli.yaml`, set `network.connection_timeout: 600s` (merge with existing network mapping), restart and retry. Do not delete packages or disable security controls. Capture complete error if retry fails. Official CLI configuration: https://docs.arduino.cc/arduino-cli/configuration .

### New laptop: installation reported complete (2026-12-21)
- User reports all required installation completed after board package download troubleshooting. Exact installed versions and the effective fix have not been independently verified.
- Next validation: connect ESP32 via USB, select ESP32 Dev Module and actual CP2102 COM port (not Bluetooth), set Upload Speed to 115200, upload a minimal serial sketch, and open serial monitor at 115200 baud.
```cpp
void setup() {
  Serial.begin(115200);
  delay(1000);
  Serial.println("PROJECT ORIGIN READY");
}
void loop() {
  Serial.println("ESP32 ONLINE");
  delay(1000);
}
```
- Acceptance: repeated `ESP32 ONLINE` once per second. Upload and serial communication still pending verification; follow with OLED and previously validated matrix benchmark restoration.

- Serial smoke test compilation PASS (screenshot): ESP32 Dev Module; sketch flash 269048/1310720 bytes (20%), reported global memory 22116/327680 bytes (6%). Upload fails before hardware communication with `Failed uploading: no upload port provided`; IDE status indicates disconnected. Select actual USB COM port, or if not enumerated inspect Device Manager and install official Silicon Labs CP210x Universal Windows Driver if CP2102 has a warning. Bluetooth COM ports are not ESP32 USB ports. Hardware upload/serial output remain unverified.

- Serial smoke test upload PASS (user-provided esptool log): 269200 bytes written to application flash at `0x00010000`, compressed to 155467 bytes, 100% completion in 2.8 s, reported 768.3 kbit/s, `Hash of data verified`, followed by `Hard resetting via RTS pin...`. USB upload path and flash verification succeeded; exact COM/driver fix not reported. Serial runtime acceptance (repeated `ESP32 ONLINE` at 115200 baud) is still pending, then restore OLED and matrix benchmark.

- Serial smoke test runtime PASS: user reports two consecutive `ESP32 ONLINE` lines. Basic flash, boot, application loop and serial output are confirmed on the new laptop. Next: power off for wiring, reconnect previously validated 3.3V SSD1306 OLED on GPIO21/GPIO22, reuse existing `experiments/esp32/origin_oled_reconnect/origin_oled_reconnect.ino` (verified source exists, unchanged); expect `OLED INIT OK`, address 0x3C and advancing count on physical display and serial console. OLED restoration and performance regression not yet verified.

- OLED reconnect test reported complete by user; no fresh display photograph, address or serial log supplied, so exact runtime values not independently verified. Resume unchanged `experiments/esp32/origin_esp32_v03/origin_esp32_v03.ino` (source verified). Upload; serial at 115200, `i` for chip/core/80 MHz/OLED info, `t` for bounded 8x8 and 16x16 matrix benchmark with 16 repeats, 5 s cooldown. Compare against prior 16x16 result 3.772724 MMAC/s baseline, 3.977181 MMAC/s transpose kernel, 3.824463 MMAC/s including prep, ERRORS=0. Fresh benchmark pending. Next proposed v0.4: compare identical one-core vs two-core row-partitioned workloads at 80 MHz; include synchronization overhead and full independent reference checking. Existing RTL and firmware unchanged.

- New laptop v0.3 regression: user OLED photograph visibly shows `ORIGIN 0.3`, `BASE/OPT us`, and partially rendered `PASS E:0`. Under unchanged v0.3 code, PASS requires both 8x8 and 16x16 fixtures (16 repetitions each) to complete with zero errors. OLED output and apparent correctness PASS observed; timing rows not legible/visible, and partial characters may be camera or display artifacts (unresolved). Request serial `i`/`t` output before quantitative performance comparison or v0.4 implementation. No image or personal data uploaded.

- v0.3 regression timing supplied by user: OLED `8:136/147 16:1033/1069`. Verified current source's showResults reports rounded average microseconds per multiply; OPT includes fresh B transpose preparation. With previously observed PASS E:0, approximate baseline/OPT rates: N8 3.765/3.483 MMAC/s, speedup 0.925x; N16 3.965/3.832 MMAC/s, speedup 0.966x. Prior N16 baseline 3.772724 and total OPT 3.824463 MMAC/s (baseline now approximately +5.1%, OPT approximately +0.2%; rounding and environment differences prevent attribution to code improvement). Fresh transpose-only, exact aggregate timings and chip/core info not yet supplied. Plan v0.4 dual-core row partition, identical kernel and workload, 80 MHz, correctness check and end-to-end sync-inclusive timing, preserve v0.3. Need runtime CORES verification before actual dual-core test.

### ORIGIN ESP32 v0.4 dual-core benchmark (2026-12-21)
- v0.3 serial info confirmed by user: CHIP=ESP32-D0WD-V3 CORES=2 CPU_MHZ=80 FREE_HEAP=322408 CLOCK_OK=1 OLED_OK=1 OLED_ADDR=0x3C. All prerequisites confirmed; no new hardware or clock increase.
- Added `experiments/esp32/origin_esp32_v04/origin_esp32_v04.ino` (commit 1a9a34564de285f764f0ef5ef6248880515351b4) and `run_host_smoke.sh` (commit f35f844b509091aae8b34aa16390354e90a95de5). Existing v0.3 and RTL unchanged. 8/16/32 square INT8 matrices x 16 deterministic fixtures per size; zero, signed extrema and random inputs; independent INT64 reference, poison sentinel and inactive tail checks. Same noinline row-major kernel for both paths; no transpose, main core computes latter half, persistent FreeRTOS job/response queue worker pinned to other core computes first half. Validates returned job ID, actual worker core and row count. Measurement includes dispatch/join and waits, excludes task creation/input generation/reference/OLED; alternating order, 5 s run deadline and cooldown, 250 ms worker join timeout latches reset-required fault; no shared buffer reuse after fault; manual t, i, s. Reports summed single/dual time and rates, local/worker kernel durations for diagnostics, suppresses rates on any global test failure; OLED rounded 1C/2C average times.
- Local host smoke test using g++/UBSan, mock Arduino/OLED and threaded queues: 32 sizes x 16 fixtures, guards/known extrema; normal, headless, clock refusal, one-core refusal, task/queue allocation refusal, wrong worker core, timeout, dispatch failure, stop, deadline all PASS. These tests do not compile the actual ESP32 SDK or validate real RTOS hardware timing. Actual firmware build, upload, accuracy, and speedup pending user test. Target 6–7 MMAC/s only a goal, not a measured claim. FreeRTOS API reference: https://docs.espressif.com/projects/esp-idf/en/v5.5/esp32/api-reference/system/freertos_idf.html .

- Device video verification (2026-12-21): OLED visibly displays `ORIGIN 0.4`, `1 CORE / 2 CORES`, `READY - SEND t`, `8 / 16 / 32 MATRIX`, `80MHz SERIAL115200`. This confirms the v0.4 firmware has reached its ready screen on the physical setup and OLED output works. Benchmark has not yet been observed; request serial monitor at 115200, send `i` then `t`, and obtain complete per-size timing/error output and final PASS/FAIL. No measured dual-core speedup yet. Video not uploaded.

- v0.4 hardware serial info confirmed: `CHIP=ESP32-D0WD-V3 CORES=2 CPU_MHZ=80 FREE_HEAP=309976 CLOCK_OK=1 MAIN_CORE=1 WORKER_CORE=0 WORKER_OK=1 FAULT=0 OLED_OK=1 OLED_ADDR=0x3C`. Ready state reports initialized worker on other core, no latched fault, correct clock and OLED. Free heap differs from v0.3 info by -12,432 bytes; attribution not yet isolated. Actual worker execution, correctness, synchronization overhead and throughput await `t` benchmark.

- Partial v0.4 physical benchmark output: `N=8 REPEATS=16 MACS_PER_METHOD=8192 ERRORS=0 COMPLETE=1`. N8 correctness and completion confirmed for the reported workload; timing, N16/N32, and final overall result not yet provided. No speedup claim.

- v0.4 complete physical benchmark PASS (2026-12-21, same ESP32-D0WD-V3, 80 MHz, 16 repetitions per size, both paths use same row kernel). Timing units us, totals per method; all sizes ERRORS=0 COMPLETE=1.
  - N8: MACS_PER_METHOD=8192 SINGLE_US=1645 DUAL_US=2422 LOCAL_KERNEL_US=839 WORKER_KERNEL_US=849 SINGLE_MAC_PER_SEC=4979939 DUAL_MAC_PER_SEC=3382328 SPEEDUP=0.679.
  - N16: MACS_PER_METHOD=65536 SINGLE_US=11867 DUAL_US=7765 LOCAL_KERNEL_US=5904 WORKER_KERNEL_US=6380 SINGLE_MAC_PER_SEC=5522541 DUAL_MAC_PER_SEC=8439922 SPEEDUP=1.528.
  - N32: MACS_PER_METHOD=524288 SINGLE_US=90556 DUAL_US=47256 LOCAL_KERNEL_US=45837 WORKER_KERNEL_US=45836 SINGLE_MAC_PER_SEC=5789655 DUAL_MAC_PER_SEC=11094633 SPEEDUP=1.916.
  - WALL_MS=575 MAIN_CORE=1 WORKER_CORE=0 FAULT=0 ORIGIN DUAL PASS. N8 dual throughput -32.1%, N16 +52.8%, N32 +91.6% vs corresponding single-core; N32 parallel efficiency ~95.8% (speedup/2, not hardware utilization). Peak observed dual 11.094633 MMAC/s, not general GPU or SHA throughput. Small workload loses to dispatch/join overhead; large workload amortizes it. Proposed next: v0.5 measure crossover with additional N sizes, build an adaptive 1C/2C scheduler, compare against fixed policies with unchanged correctness checks and 80 MHz clock; avoid hard-coding crossover from three samples. Repeat runs before claiming stable rates. No source changes this turn.
