# ORIGIN REV07 — 외부 피드백 검토 (2026-12-22 KST)

기준 main: `a327e4e3cb82479eade15f124fb9eb45aba75f2a` (문서 갱신 전), RTL REV07 `1fc400af6e945beeb5b6b7643135fd49ff016339`, ESP32 v0.8. 사용자 첨부 PDF 3쪽과 ZIP 내 README, 진단 코드/로그/CSV 검토. 두 PDF(SHA256 1fd75262fa6d02ad3db473515fecd6f845f28ad012f48d2ac8e7a9bfbccc0491)는 동일. 검토 자료가 보고한 제출 원본 archive SHA256 b577532f1e119ef5816d7d2ffda8900806fcffe447a57c959cbe47af99d805e3; 해당 원본 ZIP 자체는 이번 첨부에 포함되지 않아 현재 Git 전체와 바이트 동등성은 확인하지 못함. 현재 Git의 관련 소스/CSV를 직접 읽어 비교했다. 자료의 원문/외부 코드는 재배포하지 않고 기술 요점과 자체 재검증 결과만 저장. 코드 변경은 이 커밋에서 하지 않는다.

## 1. 증거의 수준

- **외부 재현 보고**: Icarus 12.0, REV07 156 configurations/4224 jobs; off/on 각각 72×24, edge 12×64. 18 improved / 54 tied / 0 slower. 동일 입력을 여러 정책에 반복한 시험이지 4224개의 서로 다른 입력은 아니다. 원래 제출본에 대한 검토; 전체 CI/FPGA/MCU 재실행 아님.
- **우리의 현재 세션 재확인**: GitHub에서 현재 checker 및 REV05/06/07 archived CSV를 가져와 ZIP의 off/on/edge logs를 검토용 audit.py(코드 확인 후 별도 scratch 복사본)로 분석. off 72 cases/3744 fields, on 72/4104, edge 12/684 fields 정확히 일치. 실제 off 측정 블록으로 on 대표 1건을 대체한 negative control의 현재 checker exit=0, 17 improved/55 tied/0 slower, PASS. 보완 guard는 743 기준 위반을 검출. 이는 **저장 로그 재검증**, 현재 환경의 Icarus 시뮬레이션 재실행 아님.
- **우리의 현재 세션 host 재실행**: 현재 GitHub v0.8 .ino, run_host_smoke.sh를 scratch에 복사, g++ 14.2.0, Python 3.12.16에서 원본 smoke 및 검토 probe(모의 시계/진입점만 임시 변경) 재실행. 28 PASS lines(기존 문서 27은 단순 집계 오류; 원본 기술 commit 수정 없음). 두 probe 재현. 실제 보드/Arduino SDK timing은 아님.
- Icarus/Yosys 로컬 실행 파일 없음. HCA, top/memory replay 및 합성 수치는 제공 로그 및 해당 현재 소스 확인; 우리 환경에서는 직접 재실행하지 못했다. 개별 외부 시험은 별도 CI 도입 후 재현 검증 필요.

## 2. 성능 및 합성

대표 T0/P3/BW16/ARCH3, 5568 useful MAC 동일: REV05 8192 bytes/1529 cycles/22.76%; REV06 PACKED=1 PREFETCH=0 4448B/1073/32.43%; REV07 PACKED=1 PREFETCH=1 4448B/743/46.84%. LOAD only 378→126; 556 input beat 중 step overlap 178→430. 전체 72 case 단순 합 130387→123585 cycles(-5.217%); cross-mode 18 case 합 25968→19166(-26.194%); 대표 1073→743(-30.755%). 단순 equal-weight 합이지 실사용 빈도, 실제 Fmax 보정 또는 throughput 평균 아님.

외부 Yosys 0.52 XC7 synth, origin_top_v1 flattened, no I/O pads/clock buffer, PACKED=1 조건:

| PREFETCH | LUT1–6 합 | FF (FDRE+FDSE) | DSP48E1 | BRAM | est. LC |
|---|---:|---:|---:|---:|---:|
| 0 | 123416 | 9210 | 16 | 0 | 86528 |
| 1 | 141216 | 9211 | 16 | 0 | 92559 |

LUT +17800 (+14.423%); 둘 다 1KiB 메모리 변환 단계 1024 byte registers/16368 read muxes 기록. 현재 origin_top_v1은 mem[0:1023], 16 combinational read ports, 8-byte write. 물리 BRAM 구조가 아니므로 LUT/FF가 과대해지는 구조적 원인 후보. 외부 mapping 수치는 **최신 합성 근거가 일부 생겼다**는 의미. 기존 ORG-RTL-014의 FPGA/P&R/Fmax/전력 미확인은 남고 실제 장치 적합성을 보장하지 않는다. 자원 증가 원인의 전부를 prefetch/메모리 중 하나로 단정하지 않고 memory-only/controller-only 합성 분리 권장.

## 3. 뱅크 구조 검토

기본 v2c BANKS=4 DEPTH=256 LANES=8 DATA_W=8이고 bank별 synchronous 1 read/1 write, same address write 우선. REV07 top에는 연결되어 있지 않다. 현재 16-read/8-write top을 그대로 4x byte banks에 붙이면 서비스 용량이 부족하고 synchronous latency가 기존 combinational 계약과 다르다. 16x64B 후보 bank=addr[9:6] XOR {addr[0],addr[1],1'b0,addr[2]}, offset=addr[5:0], 1024 addresses에 대해 외부 후보 sweep 72개에서 선정; 해당 geometry 한정, 일반 bank/DEPTH 변경시 bijection 재검증.

| 원래 trace | cycles | 연속배치 충돌 clocks(any read/write) | XOR 배치 충돌 clocks |
|---|---:|---:|---:|
| mixed | 743 | 632 | 64 |
| result_wait | 781 | 633 | 74 |
| input_gap | 855 | 643 | 52 |
| mixed_bw8 | 804 | 647 | 97 |
| alternating | 2867 | 1826 | 179 |
| dense | 1745 | 1536 | 0 |

mixed 읽기 충돌 190→64, 쓰기 556→0. memory-only v2c trace replay는 동일 요청 그룹을 모두 수락할 때까지 재시도, 5568 read bytes/4448 write bytes 정확 비교, groups multi-cycle 632→64, service ticks 4711→813. 약 5.79x **고정 주소 요청 재생의 service ticks 비율**, 가속기 속도 아님. 실제 코어를 동기 메모리에 연결하면 address latency, routing, accepted/held state, stall/compute schedule, bank mapping cost, clock이 달라진다. 별도 4개 parameter config 총 20405 responses 일치, 32연속 write에 same-address read 지연(의도된 우선순위), invalid bank/addr 및 error isolation PASS 보고. P6에 메모리 전용 실험 먼저, 이후 integration gate. ORG-RTL-019/020/021, RISK-007/015/016 연결.

## 4. 새로 드러난 검증/인터페이스 문제와 권장 순서

| ID | 발견 근거 | 수정 제안 및 검증 기준 |
|---|---|---|
| ORG-RTL-016 | 현재 check_rev07_profile.py는 slower 카운트를 출력하지만 전체 느려짐 금지 / 대표 743 budget assert 없음. 실제 log block 743→1073 변조 후 PASS 재현. | 정확한 72-case keys 및 arithmetic unchanged, 모든 on <= off, 대표 T0/P3/BW16/ARCH3 <=743 현 revision 조건, 현재 positive logs PASS, tie로 되돌린 대표와 slower negative logs FAIL. deliberate budget 변경은 문서화. |
| ORG-RTL-017 | HCA 현재 feeder는 `pending & ~accept`을 기준으로 준비, 기존 TB는 all-K 정답과 10000 clocks timeout만 검사. 외부 mutation에서 `pending!=0`으로 회귀해 기존 TB PASS, directed guard K1 1→2 setup cycle FAIL. | HCA 독립 D64/K64 fixed 24 jobs <=2616 clocks(109/job as measured inclusive start/done), non-accepted lane stable, all-K/clear regression; old feeder negative control 거절. REV07 top과 다른 4096-bit upfront 경로임. |
| ORG-RTL-018 | 현재 `idle=mi&&si`, pending ingress->active update는 active_idle인 다음 posedge. 외부 probe에서 result retire 직후 idle/mode_ready/adaptive_mode=1/0/0, 다음 1/1/1. 계산 정상. | 다음 mode change까지 clock 유지; host latch ingress after mode handshake, adaptive_mode가 요청과 일치하는지 확인하고 mode_ready까지 고려. 현 idle contract 명시/직접 regression; 명시적 mode_pending/idle 변경은 호환성 검토 후. |
| ORG-RTL-019 | 합성 top LUT 123416→141216, BRAM=0 리스크 | memory/control separate mapping, 동일 synth 조건의 banked prototype LUT/FF/DSP/BRAM 및 cycle 비교, P&R/Fmax 별도. |
| ORG-RTL-020 | 기본 4 banks capacity 및 sync read mismatch, 외부 trace XOR 개선 | 16-bank 후보와 다른 layouts, non-power-of-two/주소 bijection, latency-aware integration 검증. |
| ORG-RTL-021 | 연속 same-address writes로 read가 32회 미수락, spec상 write 우선 | read 지연 제한 필요 시 bounded fairness 정책 연구, latest-write semantics·backpressure preserved. |
| ORG-ESP-016 | CACHE 가상 +31s pause에서 9/36 fixture 실연산, RUNS=9 ROUNDS=1, PASS 재현. 이는 9개 정답이지 36개 coverage 아님. | replay mode STRICT/CACHE에서 unique/target/coverage완료 상태 별도; partial deadline/stop이 full-coverage PASS로 보이지 않게. FRESH 별도 coverage semantics. |
| ORG-ESP-017 | early STOPPED 직후 p에는 상태 없음; 현재 showProfile에도 완료 상태 저장 없음. | profile snapshot에 terminal status, runs/unique/target, timing validity와 coverage 분리; mock stop/deadline/normal/failed 조회 regression 및 실물 compile 확인. |
| ORG-VAL-004 | 현재 smoke 실제 28 PASS(26 기존/추가 mode lines + kernels/bank; 단순 lines 기준 28), docs 이전 27. | 새 28 count 기록, 과거를 조용히 수정하지 않음; 테스트 수와 실제 cases/fixture/profile를 분리, 이후 자동 집계. |

외부 HCA 원본 dense 30 jobs /480 outputs, 마지막 24 K64 2616 cycles, clear/all-K PASS. top lane_stalls 104 jobs (8 manual masks, 96 adaptive), held-lane 787, simultaneous accept/hold 38, splits 8 보고. 외부 모의 ESP32 로그의 가상 속도/시간을 silicon benchmark로 사용하지 않는다.

## 5. 다음 작업 제안

새 로드맵은 유지. 다만 F01 직전 **P0 검증 강화**를 추천: (1) REV07 checker guard + negative control, (2) HCA feeder performance/stability guard, (3) pending-mode protocol 문서 및 directed test, (4) ESP32 v0.8 후속 v0.9 coverage/status(기존 보존; mock과 실보드 구분). 이후 F01 7×13 · 13×5부터 independent INT64 oracle, intermediate logical bytes, 동일 backend end-to-end time 비교. P6 memory architecture workstream은 중요도가 높아졌으나 XOR candidate를 전체 top에 즉시 적용할 수 없음. 해당 단계 순서와 구체 예산은 사용자 승인 및 test 결과에 따라 조정. 등록된 문제는 해결 구현을 하지 않았으므로 모두 미해결/기록 수정 예정. ORG-VAL-004는 이번 문서 갱신으로 현재 수치 교정(실제 28 lines 재확인), 과거 기록은 보존.
