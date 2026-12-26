# PROJECT ORIGIN — 문제 관리 대장 (Problem Register)

갱신: 2026-12-22 KST. 현재 기준 main(이 문서 작성 전): `a327e4e3cb82479eade15f124fb9eb45aba75f2a`.
목적: 발생한 결함과 재발 방지, 실제 병목, 미확인 한계, 예상 위험을 한 곳에서 지속 관리한다. 사용자 요청에 따라 모든 새로운 문제 및 해결 검증은 이 대장과 DEVELOPMENT_LOG에 기록한다.

기록 근거: [DEVELOPMENT_LOG](DEVELOPMENT_LOG.md), [PROJECT_STATE](PROJECT_STATE.md), [이전 대화 복구 백업](DEVELOPMENT_BACKUP_2026-12-17.md), [ORIGIN v1.0](ORIGIN_v1.0.md), [ROADMAP 2.0](ROADMAP_2.0.md). 표의 짧은 SHA/run ID는 이 문서들에 연결된 기존 기술 커밋/실행 기록이다. 이번 작성은 문서 기반 재정리이며, 모든 원본 CI/영상/외부 ZIP 전체를 다시 실행하거나 전부 확인한 것은 아니다. 실제 관찰과 추정, 과거 환경의 근본 원인 미확정을 구분한다. 기록이 남지 않은 과거 문제는 발견 후 보완한다.

## 1. 상태와 운영 규칙

| 상태 | 의미 |
|---|---|
| 검증 해결 | 특정 발생 조건에서 수정 및 검증 결과 있음. 재발 불가능하다는 의미는 아님. |
| 완화 | 구현/측정에서 일부 개선 또는 우회, 잔여 병목·통합 과제 존재. |
| 복구·원인 미확정 | 이후 기능 복구 증거는 있으나 원래 원인 또는 정확한 복구 절차가 확정되지 않음. |
| 미해결 | 확인된 한계/결함 또는 중요한 검증 공백이 남아 있음. |
| 조사 중 / 수정 중 / 검증 대기 | 신규 문제의 처리 단계. 성공 근거 확보 전 해결 처리 금지. |
| 예상 | 아직 발생하지 않았거나 미검증 위험이며, 발생 사실이 아님. |
| 보류 | 이유와 재개 조건 있는 명시적 결정. |

ID는 `ORG-RTL-NNN`, `ORG-ESP-NNN`, `ORG-VAL-NNN`, `ORG-RISK-NNN` 형식으로 고정. 새 ID는 각 그룹의 다음 미사용 번호. 추적 ID를 재사용하거나 삭제하지 않는다. 예상 문제가 실제 발생하면 동일 risk ID에 실제 상태/증거를 추가하고 필요하면 대응되는 발생 ID를 상호 링크한다.

초기 등록: 실제 이력 및 검증 공백 33개(검증 해결 9, 완화 7, 미해결 10, 복구·원인 미확정 7), 예상 위험 23개. 집계는 이 작성 시점의 스냅샷으로, 이후 표 상태가 우선한다.

**2026-12-22 REV07 외부 리뷰 추가:** [상세 검토](REV07_EXTERNAL_REVIEW_2026-12-22.md). 신규 발생/검증 공백 9개(8 미해결, 1 기록 교정 검증), 총 실제 이력/공백 42개, 위험 23개(일부 연결), 총 65 IDs. 최신 table 기준. 신규 증거의 계층/재현 범위는 상세 문서 참조.

## 2. 발생한 문제 및 현재 검증 공백

### RTL / 논리·메모리·스케줄러

| ID | 상태 | 로드맵 | 발생 문제 | 조치/방향 | 검증 근거·한계 | 재검증/다음 작업 |
|---|---|---|---|---|---|---|
| ORG-RTL-001 | 검증 해결 | P0 | signed subtotal 폭 부족(극값 누산 오류 위험) | 그룹 부분합 폭을 16+$clog2(5)로 수정 | 9492346; edge signed extrema PASS, run 49697345442 | INT8 극값/서로 다른 부호/동일 destination 최대 fan-in 회귀 |
| ORG-RTL-002 | 검증 해결 | P0 | busy 도중 clear가 진행 중 작업/파이프라인과 충돌 | clear_pending 및 drain barrier, optimized HCA에도 반영 | 75d53f1, 1e75eb2; busy clear both engines PASS, run 49697345442 | 동시 clear/issue/stall/reset, clear 이후 누산 검증 |
| ORG-RTL-003 | 완화 | P6 | HCA matrix feed 중첩 부족 및 optimized engine 연동 | continuous matrix feed와 최적 engine 경로 수정 | e5b564d, c74626d; 기존 회귀 성공, 외부 독립 HCA D64/K64 24 jobs 4248→2616 기록 재현 보고, full top 별개; ORG-RTL-017 | 동일 입력으로 throughput·stalls·resource 비교 |
| ORG-RTL-004 | 검증 해결 | P0 | invalid K/reset/busy에서 ready와 실제 명령 수락 불일치 | reset/busy 차단, start&&ready 일치, K=1..64 검증 | REV02 d79bbdc, run 49939711111; invalid 64개, valid K 전체, 27/27 CI | ready/valid 교착 방지, invalid K 오류 출력 없음은 인터페이스 제약 |
| ORG-RTL-005 | 검증 해결 | P0 | 전역 live auto_enable 변경이 이미 들어온 adaptive owner 정책까지 변경 | command handshake에서 auto_job latch, helper/owner metadata 정리 | REV03 6661885; run 49952235789: 5 jobs, splits=2, mixed=1, reset abort=1; CI 27/27 | 동시 정책, reset, slot reuse, held result |
| ORG-RTL-006 | 검증 해결 | P6 | 고정 4x4 topology selector의 가변 나눗셈/비용 계산 합성 복잡성 | 기존 비용 함수와 exact compressed decision table; 엄격한 tie 유지 | REV04 c5433c0; run 50714039724, 1024 legal/3072 invalid PASS; pre-map division/mod 210→0, cells 9655→83 | geometry 변화 시 표 재생성 및 전수 equivalence; LUT 감소율/Fmax로 오해 금지 |
| ORG-RTL-007 | 완화 | P6 | 한 뱅크 held response로 다른 뱅크까지 정체 | R03.2c bank 독립 응답/상태; coalescing 및 RR | run 49673046844; 160 paired conditions, 48 개선/112 동률/0 저하 | 모든 bank 동시 stall은 이득 없고 scheduler 실제 연동 미완료 |
| ORG-RTL-008 | 미해결 | P6 | relational age queue의 DEPTH² 상태·다중 할당 비용 증가 | prefix 기준 유지; relational은 독립 후보 보존 | R04.1a run 49697345442, 기능 동등 4 depths x3000 cycles; est. LC 1.79~3.12배 | 동일 depth/입력/합성 조건으로 area·latency·fairness 비교 |
| ORG-RTL-009 | 완화 | P6 | 고정 K64 frame padding으로 입력 전송 낭비 | REV06 opt-in K-packed frame | 4075e5b, run 50718169806; BW16 mixed 8192→4448B, 1529→1073 cycles, 60 개선/12 동률/0 저하 | packing alignment/tail, 모든 K, reset; legacy protocol 기본값 유지 |
| ORG-RTL-010 | 완화 | P6 | 전역 mode drain이 다음 작업 입력을 지연 | REV07 opt-in cross-mode prefetch, 1KiB RAM region ownership | 1fc400a, run 50740547013; BW16 mixed 1073→743 cycles; input overlap 178→430/556 beats | ingress mode와 active/result mode 구별; 동시에 pending 1개, full-slot/held result 여전히 제약 |
| ORG-RTL-011 | 검증 해결 | P0 | REV07 초기 test에서 matrix 방향 prefetch coverage=0 | 완전 idle일 때만 안전한 alternate slot 할당; head/tail 동시 remap | 초기 94df235 edge coverage FAIL; 수정 1fc400a; 4224 exact jobs, 양방향 prefetch 및 full-region/reset PASS, 31/31 CI | 양 방향 nonzero coverage, inactive controller/region ownership 검사 유지 |
| ORG-RTL-012 | 미해결 | P6 | 혼합 workload 유효 MAC 활용률 및 load-only 시간 | REV05→07 개선 후에도 tile 배치, dataflow, staging 최적화 필요 | 대표 BW16 REV07 useful util 46.84%, MAC-active 577/743, load-only 126/743; fixed frame 556 beats | 동일 MAC/bytes/워크로드로 occupancy, BW4/8 bank conflicts, latency, 자원 상충 분석 |
| ORG-RTL-013 | 미해결 | P6 | 독립 bank, HCA, queue/matcher, top 연구 경로의 통합 미완료 | 인터페이스/주소/소유권/선택 정책 차이를 먼저 검증 | PROJECT_STATE 코드 지도: 모든 모듈이 현재 top에 연결된 것이 아님 | scheduler→bank→compute→output round-trip, stall/reset/ordering 검증 |
| ORG-RTL-014 | 미해결 | P6/P9 | 최신 외부 mapping 이후 P&R/Fmax/실물 FPGA·전력 미측정 | 동일 family 합성 후 장비 확보 시 P&R/실측 | REV07 CI 31/31; 외부 XC7 mapping 수치는 ORG-RTL-019 참조; 직접 합성 재실행/P&R 미실시 | LUT/FF/DSP/BRAM, 정적 타이밍, 실제 동작 및 에너지 기록 |
| ORG-RTL-015 | 미해결 | P6 | 고정 배치/geometry 및 특정 workload 최적화, 일반화 불명 | parameter sweep, 고정 4x4 사양 및 legal topology 제한 명시 | PROJECT_STATE/기존 백업의 문제제기; 전체 audit 미완료 | 다양한 크기, seed, stall/traffic 및 topology; 타일 수 변경 시 재검증 |
| ORG-RTL-016 | 검증 해결 | P0 | REV07 성능 checker에 회귀 fail gate 없음 | 새 checker explicit gate(72 unique, same MAC/host, no slowdown, 743 budget) 및 4 negative controls | 로컬 저장 off/on 72+72 PASS; rollback/slowdown/duplicate/missing 4/4 정확한 사유로 거절, python -O 포함 | 실제 RTL CI 재실행 및 향후 budget 변경 기록 |
| ORG-RTL-017 | 검증 대기 | P0 | HCA input feeder 회귀를 정답 TB가 놓침 | 독립 D64 feed guard: K1/K13 + 24 K64, held lanes, 2616 budget 및 mutation CI | 소스/testbench 추가, 기존 feeder 유지; 로컬 Icarus 없음 | 실제 CI positive/negative 및 all-K 회귀 확인 |
| ORG-RTL-018 | 검증 대기 | P0/P4 | idle=1인데 mode pending으로 adaptive_mode 아직 이전 값 | 기존 idle 의미 보존, host ingress/active mode contract 및 directed regression 추가 | top 주석/문서/테스트 구현; Icarus 미실행 | CI pending/held/reverse/reset 확인, 실제 host runtime 적용 |
| ORG-RTL-019 | 검증 대기 | P6 | top mapping LUT 폭증, 논리 메모리 BRAM 미추론 | standalone 16-bank 후보, XC7 layout 0/1 mapping workflow 추가 | 합성 미실행, 기존 외부 top 수치 유지; 후보 map은 full top 아님 | CI 합성 수치 및 향후 같은 조건 full-top/P&R 비교 |
| ORG-RTL-020 | 검증 대기 | P6 | 4-bank memory 용량/포트 및 sync latency가 top 16-read/8-write에 부족 | 16-bank 논리 8W/16R ready-valid wrapper 및 XOR/contiguous 선택, scoreboard | Python 두 layout 1024 주소 bijection PASS, RTL 미실행 | CI all addresses/coalesce/hold/reset, multi-lane randomized 및 sync top 통합 |
| ORG-RTL-021 | 검증 대기 | P6 | same-address 연속 write 동안 read starvation 가능(현재 write 우선 계약) | 후보에 MAX_CONFLICT_WRITES=8 조건부 read 우선 전환; 기존 v2c 유지 | single-lane bounded-read directed TB 추가, RTL 미실행 | CI latest-write semantics 및 adversarial multi-lane fairness; full top 미연결 |

### ESP32 / 개발환경·실기·성능

| ID | 상태 | 로드맵 | 발생 문제 | 조치/방향 | 검증 근거·한계 | 재검증/다음 작업 |
|---|---|---|---|---|---|---|
| ORG-ESP-001 | 복구·원인 미확정 | P0 | ar.exe core.a file truncated, esp32-hal-tinyusb.c.o | 빌드 캐시 정리/최소 스케치/보드 패키지 격리 안내 | 2026-12-17 실제 메시지; 이후 실기 테스트 성공, 원 실패의 원인/해결 명령 미확인 | 재발 시 원본 스케치 보존, 캐시만 분리, 디스크·설치 상태 기록 |
| ORG-ESP-002 | 복구·원인 미확정 | P0 | 4.0.0 undefined reference to xTaskCreateUniversal | 설치 및 캐시 일관성 점검, 공식 패키지 재설치 후보 | 2026-12-17 링크 실패; 특정 core 버그 단정 불가, 후속 정상 실행 확인 | core/toolchain 정확한 버전과 최소 compile 로그 기록 |
| ORG-ESP-003 | 복구·원인 미확정 | P0 | Platform esp32:esp32 not found; 3.3.1 기본 경로 파일 부재 | Boards Manager 실제 설치 확인, platform.txt 및 core 선택, 재설치 | 2026-12-17~18; 후속 compile 성공, 정확한 원래 환경 복구 여부 미확인 | 소스·다른 보드 보존, 기본/별도 data path 구별 |
| ORG-ESP-004 | 검증 해결 | P0 | Adafruit_GFX.h 미발견 | 필수 Adafruit GFX/SSD1306 및 의존성 설치 안내 | 2026-12-20 이후 compile 성공 327481 bytes; 헤더 에러 소멸 | 사용 라이브러리 버전과 의존성 기록 |
| ORG-ESP-005 | 복구·원인 미확정 | P0 | OLED 선 이탈 및 부분 표시/문자 깨짐 가능성 | reconnect sketch와 확인된 I2C 배선, headless serial 경로 | 9c3baeb; 후속 OLED 0x3C 및 v0.8 표시 확인. 부분 표시가 카메라/패널인지 미확정 | 핀/전원 label 확인, 사진과 serial 결과 대조; 정확한 표시 이상 재현 |
| ORG-ESP-006 | 복구·원인 미확정 | P0 | COM4 busy/doesn't exist 및 COM3 write timeout | Bluetooth COM3/4 제외, ESP32 본체 USB-UART, Device Manager 비교 | 2026-12-20 실제 open/write 오류; 새 노트북 업로드/serial PASS | port open과 handshake/write 분리, 실제 COM 식별 |
| ORG-ESP-007 | 복구·원인 미확정 | P0 | 기존 노트북 unknown USB device port reset failure | 분리 시 경고 소멸 확인, 다른 노트북 CP2102 식별; 해당 VCP driver 안내 | 2026-12-21 교차시험 성공, 새 노트북 ESP32 ONLINE; 기존 노트북 원인 미확정 | 케이블/본체 USB/port/driver 분리 진단; LED 점등만으로 USB 데이터 정상 판정 금지 |
| ORG-ESP-008 | 복구·원인 미확정 | P0 | IDE managers 로딩 실패, 설치 HEAD request 다운로드 실패 | 공식 index, 네트워크·timeout 진단; 설정 백업 후 변경 안내 | 2026-12-21 3.3.12 설치 실패, 이후 사용자 설치 완료 및 업로드; 정확 버전/해결 방법 미확인 | 패키지/라이브러리 lock 및 full error 보존, 보안 설정 무작위 해제 금지 |
| ORG-ESP-009 | 검증 해결 | P0 | no upload port provided (복구 및 v0.8 때 재발) | 실제 USB COM을 선택하고 연결 확인 | 2026-12-21 esptool hash verified, ESP32 ONLINE 및 v0.8 OLED 실행; 구체적인 선택/driver 조치 미기록 | 포트 누락 시 code fault로 오판 금지, 최소 Serial smoke |
| ORG-ESP-010 | 검증 해결 | P0 | Arduino 자동 prototype 생성에서 Sample/Profile 미선언 | custom type과 명시 prototype 이후 refName 정의 배치 | v0.8 fix 747e633; host UBSan 27/27; 사용자 실제 compile/upload/6 streams PASS | 실제 Arduino compile 별도 검증; host mock은 SDK 검증 아님 |
| ORG-ESP-011 | 완화 | P2 | 행렬 B 전치 준비비용이 연산 시간 감소를 상쇄 | 비용 측정, B reuse 시에만 재평가 | v0.3 N16 1.054x kernel vs 1.014x prep-inclusive; 후속 N8/N16 0.925x/0.966x | 새 입력/재사용 입력 분리, 여러 크기 end-to-end 비교 |
| ORG-ESP-012 | 완화 | P2 | 작은 행렬에서 2코어가 dispatch/join 비용으로 느림 | v0.5 adaptive calibration ONE/TWO/AUTO, 작은 일은 1C | v0.4 N8 0.679x, N16 1.528x, N32 1.916x; AUTO total vs 2C 1.007x 1회 | 새 workload/크기에서 반복, calibration 포함, 통계적 안정성 미확정 |
| ORG-ESP-013 | 완화 | P2 | 참조 결과 재계산이 30초 프로파일의 대부분 | v0.8 matched STRICT/CACHE full compare, 독립 oracle 유지 | v0.7 AUTO 20.738/30.011s ≈69.1%; 2C W 1.477→5.913M MAC/s, K 10.240→10.204M; 6 streams PASS | CACHE prep 제외 W를 생산 성능으로 표현 금지; fresh 입력 성능 및 full serial 미확인 |
| ORG-ESP-014 | 미해결 | P0/P2 | v0.8 원시 serial 프로파일 및 setup 포함 처리량 부족 | 실기 가능 시 2/5 STREAM_END/PROFILE/TOTAL_MAC_PER_SEC/CACHE_PREP_US/HEAP_AFTER_FREE | OLED 수치만 확인된 항목 있음; cache fixture 36개/56,704B | 동일 clock/seed/조건 반복, prep/메모리 회수와 독립 검증 |
| ORG-ESP-015 | 미해결 | P2/P5 | 장시간 부하/발열, MCU watchdog/전원/heap 안정성 미확인 | 기존 80MHz, bounded 30s/cooldown, stop/fault lockout 유지 | 6x30s PASS는 장시간·전력/온도 검증이 아님 | 안전한 장비/정격 확인 후 시간 제한, 온도/전력/heap/timeout 측정; 불안정하면 중단 |
| ORG-ESP-016 | 완화 | P0/P2 | duration PASS가 36개 replay fixture 전체 실행을 보장하지 않음 | v0.9 unique mask, finite coverage/partial/duration/valid timing 분리 | 호스트 mock 31 PASS: strict/cache 9/36 PARTIAL, zero PARTIAL, 정상 full coverage; 실제 보드 미확인 | Arduino compile 및 1~6/f 실물 로그, 0/partial/stop 확인 |
| ORG-ESP-017 | 완화 | P0/P2 | STOPPED 결과의 나중 p 조회에서 종료 상태 누락 | v0.9 모든 승인된 stream terminal snapshot, p recall, profile validity 분리 | 호스트 mock 31 PASS: stop/fail/cal/cache prep/partial/normal recall; 실제 보드 미확인 | Arduino compile, OLED/serial 실물 p 조회 및 회귀 |

### 연구 검증 / 기록·비교 기준

| ID | 상태 | 로드맵 | 발생 문제 | 조치/방향 | 검증 근거·한계 | 재검증/다음 작업 |
|---|---|---|---|---|---|---|
| ORG-VAL-001 | 미해결 | P0 | 과거 공유 대화 및 외부 피드백 ZIP의 전체 원문 누락 | 복구 가능한 기술 기록 및 일부 ZIP 확인 내용 보존 | DEVELOPMENT_BACKUP_2026-12-17; ZIP 일부만 검토, 미확인 전문/초기 로그 | 추가 자료 확보 시 원문 대조하고 기존 기록 수정 이력 추가; 개인/허가 미확인 자료 공개 금지 |
| ORG-VAL-002 | 미해결 | P0/P6 | 과거 LUT 15개 감소 원인 및 정확 대상 미확인 | 실제 합성 commit/옵션/로그 재대조 | PROJECT_STATE 및 백업에 미확인으로 명시 | 분류별 LUT1~6/FF/BRAM/DSP/estimated LC 비교, 논리 깊이/Fmax 별개 |
| ORG-VAL-003 | 미해결 | P1–P9 | 서로 다른 계층·workload·검증 비용 수치를 직접 비교할 위험 | Python CPU vs modeled bytes, RTL cycle vs Fmax, ESP32 kernel/wall/total, 모델 tokens/s 분리 | DEVELOPMENT_LOG v0.3~0.8 및 REV05~07 측정 조건 | 같은 seed/shape/MAC/clock/검증 범위, median/P95, warm/cold, 검증비용 별도 측정 |
| ORG-VAL-004 | 검증 해결 | P0 | v0.8 호스트 smoke 수가 이전 기록 27로 과소 집계 | 이번 현재 코드 실행 기준 28 PASS lines로 교정, 과거 기록 유지 | g++14.2.0/Python3.12.16 현재 run_host_smoke.sh 28/28 PASS lines (kernels/bank 포함), 외부 로그 동일 | 향후 case 수 자동 집계, 독립 fixture/반복과 test mode 수 구별 |

## 3. 예상 위험 — 발생으로 오인 금지

모두 초기 상태 **예상**. P단계는 [로드맵](ROADMAP_2.0.md) 참조. 관련 실제 문제가 발생하면 연결·갱신하고 검증 근거를 남긴다.

| ID | 상태 | 로드맵 | 예상 문제 | 예방/후보 대책 | 확인 테스트 |
|---|---|---|---|---|---|
| ORG-RISK-001 | 예상 | P1 | Fusion에서 bias/activation/requant 순서 변화 또는 rounding 차이 | int64 independent oracle, INT32 범위·overflow 및 saturation 규칙 명시 | extrema, negatives, exact output, rounding tie, overflow/unsupported reject |
| ORG-RISK-002 | 예상 | P1/P2 | 타일 tail·직사각형에서 stride/주소/경계 오류 | shape/tile metadata, guard·poison, alias 제한 | non-divisible M/N/K, all supported K, random signed, invalid shape |
| ORG-RISK-003 | 예상 | P1/P2 | Python 인터프리터 비용 또는 추가 분기 때문에 fusion이 느림 | 동일 backend 및 실행 조건; logical traffic vs wall time 분리 | warmup+반복, median/P95, 메모리 peak; 유의한 이득이 없으면 기존 유지 |
| ORG-RISK-004 | 예상 | P2 | INT4 packing/unpacking 비용 또는 양자화 정확도 손실 | INT8 기준 유지, scale/zero-point/round/saturation 명시 | bit packing 양방향, odd size 및 극값, accuracy+latency+bytes |
| ORG-RISK-005 | 예상 | P2/P4 | weight cache의 stale data, alias, 메모리 누수 | buffer ID/version, owner, immutable scope, budget, eviction/invalidations | 변경 후 miss, reset/free, alias·동시 요청, cache cold/warm, heap 회복 |
| ORG-RISK-006 | 예상 | P2/P6 | prefetch/DMA/동시 쓰기의 RAW/WAR/WAW 및 지역 겹침 | valid watermark, buffer ownership, reserve/release, conflict-aware arbitration | 랜덤 stall/reset, split helper owner lifetime, held result 및 full buffer |
| ORG-RISK-007 | 예상 | P2/P6 | RAM/BRAM/BRAM port 부족 및 bank hot spot | 실제 배치 및 bank conflict profiling, 공유 read와 독립 backpressure | all/some banks stall, 같은 addr read/write, BW4/8/16 및 용량/포트 검사; 연결된 실제 이력 ORG-RTL-020 (capacity/sync mismatch 및 외부 trace) |
| ORG-RISK-008 | 예상 | P3 | 작은 모델이 테스트 데이터에 과적합, quantization error | train/val/test 분리, seed 고정, float reference, export 버전 | holdout accuracy, 수치 오차, 동일 입력/가중치, peak RAM |
| ORG-RISK-009 | 예상 | P4 | DAG 순환, 의존성 누락, 잘못된 작업 순서 | typed jobs, buffer version·read/write set, DAG validation, ready queue | cycle/missing dependency, write hazard, rejected graph, exact final output |
| ORG-RISK-010 | 예상 | P4/P5 | 중복/유실 결과, timeout 이후 늦은 결과, reset/재연결 | job ID/epoch, checksum, length cap, idempotent retry, reconcile, durable event log | duplicate/reorder/delay/truncated/corrupt/worker loss, no silent duplication |
| ORG-RISK-011 | 예상 | P5 | USB/UART 통신 비용이 연산 이득을 초과 | 장치 weight 상주, batching/packed frame, CPU fallback, profile transfer | host-only vs 1/2/3 board 동일 총 workload; setup/merge/serial 포함 |
| ORG-RISK-012 | 예상 | P5 | 서로 다른 노드 성능·가용성 및 부하 불균형 | capability/health/latency estimate, 동적 dispatch, bounded queue | 느린/중단된 노드, 재연결, fairness, strong/weak scaling 구분 |
| ORG-RISK-013 | 예상 | P2/P5 | ESP32 memory fragmentation, RTOS 동기화 및 watchdog | preallocate bounded buffers, deadline/stop, fault cleanup, 안전한 idle | OOM/worker timeout/reset/heap-after-free, bounded 반복 부하 |
| ORG-RISK-014 | 예상 | P5/P9 | 보드 발열·전압/로직 레벨·USB 전력 제약 | 정격 및 전원/센서 핀 확인, 무리한 클록·전원 연결 금지, 온도/전원 계측 | 보드별 안정성/온도/전력, OLED/센서 분리 후 비교; 이상 시 중단 |
| ORG-RISK-015 | 예상 | P6 | 리소스 폭증, critical path/Fmax 하락, clock/reset/CDC 오류 | 동일 synthesis/P&R 조건, pipeline/clock-domain boundary, assertions | LUT/FF/DSP/BRAM/critical path, reset/backpressure 및 board timing; 연결된 실제 이력 ORG-RTL-019 (외부 LUT/BRAM mapping) |
| ORG-RISK-016 | 예상 | P6 | queue starvation/deadlock, 잘못된 mode handshakes | fairness 및 forward progress 조건 명시, hold-ready contract, timeout | 독립/협력 스케줄 및 adversarial arrivals, all stall의 비진행과 deadlock 구분; 연결된 실제 이력 ORG-RTL-021 (write priority read delay) |
| ORG-RISK-017 | 예상 | P7 | Attention/softmax/norm 부동소수 수치 불안정 및 모델 연산 누락 | stable softmax, scale/precision/epsilon 명세, reference op | 길이·마스크·극단 logits, NaN/Inf, tolerance/출력 비교 |
| ORG-RISK-018 | 예상 | P7 | LLM weight/activation/KV cache가 장치 RAM을 초과 | 실제 memory budget/sequence length, 소형 모델, offload 일부 op | 매 context 길이별 peak, fail-fast, token latency/accuracy |
| ORG-RISK-019 | 예상 | P7/P9 | 토크나이저/학습/LoRA export 형식 불일치 및 평가 왜곡 | 버전 고정, 훈련/추론 파이프라인 reference, offload는 추론 우선 | holdout loss/perplexity, token reproducibility, 로우랭크 shape/scale, export/load round-trip |
| ORG-RISK-020 | 예상 | P8 | RL 정책 과적합/보상 왜곡/스케줄 선택 비용 | 규칙 AUTO fallback, hard resource/correctness constraints, unseen traces | 동일 trace makespan/p95/throughput/overhead, 규칙보다 우위 없으면 미채택 |
| ORG-RISK-021 | 예상 | P0–P9 | 외부 코드/모델/데이터 라이선스와 공개 저장소 노출 | 개별 라이선스 확인, 독립 구현, 개인·키·비공개 파일 제외 | 변경 diff/licensing/provenance 점검; 무단 복사 금지 |
| ORG-RISK-022 | 예상 | P0–P9 | 환경/버전 드리프트 및 테스트 결과 기록 누락 | source SHA, 환경·버전·seed·test command·CI 로그 기록, AGENTS.md 규칙 | 재현 실행 및 회귀, latest main/registry 대조, 실패/미검증 상태 분리; 연결된 실제 이력 ORG-RTL-016/017, ORG-ESP-016/017, ORG-VAL-004 (검증/기록 공백) |
| ORG-RISK-023 | 예상 | P9 | 작은 장치 벤치마크로 GPU/ASIC 우위 주장 또는 성능·전력 착시 | 실제 센서/모델·외부 baseline, 동일 workload/precision 및 실측 조건 | end-to-end latency/accuracy/energy, 실제 FPGA/장치 결과와 추정 구분 |
| ORG-RISK-024 | 예상 | 별도 ESP32 도구 | 자동 키 입력 중 의도하지 않은 창 입력, 연결/버전 호환 및 키 release 누락 | 기본 OFF, 명시적 시작/정지, Q-only, 재연결 시 정지, finite key-hold | host timer PASS; Arduino 3.3.0 build CI 및 자신의 PC 메모장 실기 미확인 |

## 4. 해결 이력 (append-only; 새 해결/재발/실패마다 추가)

아래는 초기 주요 이력의 연결 기록이다. 과거 근거는 2절 및 DEVELOPMENT_LOG 참조. 상태를 갱신해도 해결 이력은 남긴다.

- 2026-12-17: ORG-RTL-001/002/004/005 — signed/clear, command handshake, per-job policy 수정과 기존 edge/CI 근거 연결. ORG-RTL-008은 기능 동등성이 자원 효율 개선을 뜻하지 않음; 기본 큐 교체 보류.
- 2026-12-18~21: ORG-ESP-001~009 — 설치·컴파일·USB·OLED 복구. 일부 원인 미확정, 원래 노트북 문제와 새 노트북 성공 구분. ORG-ESP-011/012는 전치/듀얼코어 준비비용 분석과 AUTO로 완화.
- 2026-12-21: ORG-RTL-006 — exact table 및 legal/invalid case PASS; area/Fmax 주장 제한. ORG-RTL-009/010/011 — packed/prefetch 개선, 초기 matrix-direction coverage 실패를 보존하고 corrected REV07 31/31 확인.
- 2026-12-21: ORG-ESP-010/013 — prototype 순서 수정, host/physical PASS, strict/cache 방식의 검증 병목 완화. full raw serial 및 새 입력 처리량은 ORG-ESP-014로 분리.
- 2026-12-22: 초기 관리 대장 작성. 2절·3절 등록, 로드맵/README/AGENTS.md 연결. 신규 기술 수정/테스트 실행 없음.

### 2026-12-22 KST — REV07 외부 피드백 및 현행 코드 재검증
- 상태: ORG-RTL-016~021, ORG-ESP-016/017 신규 미해결 등록; ORG-VAL-004 기록 교정 검증 완료. ORG-RTL-003/014 근거 갱신. 관련 RISK-007/015/016/022 연결.
- 상세 증거: [REV07_EXTERNAL_REVIEW_2026-12-22.md](REV07_EXTERNAL_REVIEW_2026-12-22.md). 기준 main `a327e4e3cb82479eade15f124fb9eb45aba75f2a`. 외부 logs에 의한 Icarus/Yosys/replay 결과와 직접 재실행한 Python checker/ESP host probe를 구분. 정확 28 host PASS lines; 743→1073 변조 로그 PASS 및 CACHE 9/36 PASS, STOPPED recall 누락 직접 재현.
- 해결 후보: regression guard/negative controls, HCA feed performance, pending protocol, coverage/status, banked integration 연구. 이번에는 기술 코드 변화/성능 개선 없음. F01 전에 P0 보강 제안; 사용자 확인 후 구현.

### 2026-12-22 REV08 구현 1차 (baseline ea825d3)
- [REV08 validation](REV08_VALIDATION.md): ORG-RTL-016 Python gate / 4 negative controls 검증 해결(저장 로그 범위); RTL-017/018/019/020/021 CI 검증 대기. ESP-016/017 v0.9 host 31 PASS로 완화, 실물 미검증. ORG-VAL-004 실제 marker count 유지. 기존 65 IDs 유지. 원본 RTL/v0.8 및 역사 기록 보존.
- 현 환경에 Icarus/Yosys/ESP32 SDK·실물 없음. RTL 및 합성 실측 성공으로 처리하지 않는다. 메모리 후보 독립: full top 통합, 자원/timing, 복수 lane fairness, 실제 보드 미완. 다음 동일 기술 커밋 CI 결과를 확인하고 상태 갱신.

### 2026-12-26 별도 Q macro 도구 (ORG-RISK-024)
- 독립 BLE 키보드 펌웨어, 고정 Q/기본 10초 간격, 수동 시작 및 정지, 연결 끊김 재시작 차단. 로컬 타이머 테스트 PASS. 실기·전체 Arduino compile 미검증, CI 추가. 기존 accelerator/ESP32 v0.9 및 이전 65개 ID 상태 유지. 신규 위험은 아직 예상 단계.

### 새 문제 또는 해결 기록 템플릿

다음 블록을 복사하여 이 섹션 맨 뒤에 날짜순으로 추가한다. 최초 발견에는 해결 필드를 Pending으로 작성한다.

```markdown
### YYYY-MM-DD KST — ORG-<GROUP>-NNN: 짧은 제목
- 상태 전환: 예상/미해결 → 조사 중/수정 중/검증 대기/검증 해결/완화/보류/복구·원인 미확정
- 관련 로드맵/모듈·경로:
- 최초 관찰 및 영향 (에러 메시지, 증상, 범위; 민감정보 제외):
- 재현 조건 (보드/클럭/컴파일러·라이브러리/shape·seed/입력/명령):
- 기준 commit 및 실행/run 링크:
- 원인 (확인/가설 구분), 조사 과정:
- 해결 방식 (변경 코드/인터페이스/부작용/rollback):
- 변경 commit SHA 또는 PR 링크:
- 검증 (명령/CI ID, 결과, 실제 PASS/FAIL/미실행, 전후 수치와 단위):
- 남은 한계·재발 방지 테스트:
- 다음 작업 및 재개 조건:
```

## 5. 작업 완료 기준 (Definition of Done)
1. 작업 시작 시 최신 main, 이 대장과 ROADMAP/PROJECT_STATE/DEVELOPMENT_LOG를 확인하고 해당 ID를 선택한다. 없으면 새 ID를 부여한다.
2. 재현/원인/해결 후보를 구분하고 기존 동작을 보존한다. 코드 및 회귀 테스트를 수정할 때 관련 ID를 커밋 메시지 또는 PR/로그에 명시한다.
3. 실패 및 성공을 모두 기록한다. 성공한 좁은 테스트만으로 전체 통합/실물/성능 해결을 선언하지 않는다.
4. 검증 완료 후 이 대장 2/3절 상태·근거 갱신, 4절 이력 append, DEVELOPMENT_LOG에 결과/ID/커밋·CI 근거를 추가한다. 필요한 경우 PROJECT_STATE/ROADMAP을 갱신한다.
5. GitHub에 백업하고 원격 파일을 다시 확인한다. 코드와 문서와 관측을 분리하며, 측정 전 수치는 제안/추정으로 표시한다. 아직 결과를 확인 못했으면 검증 대기/미해결을 유지한다.
6. 채팅이 자동 수집되거나 미래 문제가 자동으로 감지되는 시스템은 아니다. 개발/검증할 때마다 이 규칙에 따라 갱신한다. 프로젝트 루트 [AGENTS.md](../AGENTS.md)에 동일한 작업 의무를 명시한다.
