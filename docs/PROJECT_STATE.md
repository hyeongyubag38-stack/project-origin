# ORIGIN — 개발 상태 및 새 채팅 인수인계

> **REV08 구현 1차(2026-12-22):** [REV08_VALIDATION.md](REV08_VALIDATION.md). P0 checker stored-log 72+72, negative 4/4; ESP32 v0.9 host 31 PASS; 16-bank 후보 Python bijection 2×1024. HCA/mode/memory RTL 및 합성 CI 검증 대기. REV07 동작과 v0.8 보존; full top memory 통합, 실보드 v0.9, F01 미완. 최신 상태는 이 항목 우선.

> **REV07 외부 피드백(2026-12-22):** [검토 및 재현](REV07_EXTERNAL_REVIEW_2026-12-22.md). 72 case 로그의 기존 기록 일치와 checker negative control 허점, ESP32 host v0.8 28 PASS 및 coverage/STOPPED recall 허점 재현. 외부 XC7 LUT 123416→141216, BRAM=0 및 16-bank XOR trace 후보는 실제 가속기 통합 전 연구 대상. P0 회귀/프로토콜/telemetry 보강을 F01 전에 추천. 문제 대장 ORG-RTL-016~021, ORG-ESP-016/017, ORG-VAL-004. 기술 코드 미변경.

> **문제 관리:** [PROBLEM_REGISTER.md](PROBLEM_REGISTER.md)를 작업 전에 읽고, 문제 발견/수정/실패/검증 시 상태 및 해결 이력을 갱신한다. 루트 `AGENTS.md` 작업 규칙 참조.

> **2026-12-22 최신 진입점:** [ROADMAP_2.0.md](ROADMAP_2.0.md)와 [DEVELOPMENT_LOG.md](DEVELOPMENT_LOG.md)를 먼저 확인. 아래 기존 스냅샷은 보존한다. 최신 기술 RTL REV07 `1fc400af6e945beeb5b6b7643135fd49ff016339` push CI 31/31 재확인, 156개 구성/4224 exact jobs의 이전 검증 기록, ESP32 v0.8 실물 OLED 6개 stream PASS(상세 serial/FPGA 검증 미완). 다음 우선순위 F01 Python fusion 실험이며 기존 소스 변경 없음.

갱신: 2026-12-17 (KST)  
검토 기준 main 코드: [577975a](https://github.com/hyeongyubag38-stack/project-origin/commit/577975abb52cf71fe138e66abb44f5070f863b14) (2026-12-16 10:58 KST). 문서 커밋과 RTL 기준 커밋을 구분한다.

## REV03 — adaptive 자동 분할 정책의 명령별 보존 (2026-12-17)
- 문제: origin_top_v1의 matrix mode는 이미 mode[tail]을 command handshake에서 저장한다. adaptive controller는 live auto_enable로 모든 owner의 자동 분할을 전역 제어하여 수락 이후 입력 변화가 기존 작업의 정책을 바꾸었다.
- 설계: 현재 4타일 구조에 auto_job[3:0] (owner slot당 1 bit) 추가. cmd_valid && cmd_ready에서 해당 slot만 auto_enable을 캡처. owner 후보 선정과 split_ready 모두 auto_job[owner]에 종속. helper의 정책은 0, 결과 소비 시 owner/helper의 metadata clear, reset 시 전부 clear. reset 중 split 차단. 기존 bandwidth/adjacency/remaining/gain/grant/command-loading guard, 외부 포트, 데이터 경로, matrix mode, HCA scheduler 및 banked memory는 변경하지 않는다. 설정은 작업별 권한이지 split 실행 보장이 아니다. 외부 pin을 동작 중 전역 override로 사용하는 의미는 제거한다. 현재 타일 4개는 기존 구조의 크기이며 미래 N-tile parameterization은 별도 과제.
- RTL: [6e7c44f](https://github.com/hyeongyubag38-stack/project-origin/commit/6e7c44f3c89973bb70441919f031a42cca1cb654), hardware/rtl/origin_top_v1.v.
- Test: [cda8897](https://github.com/hyeongyubag38-stack/project-origin/commit/cda8897558bad0a3fbd036e1601e0951423dfdd8), hardware/tests/origin_auto_latch_tb.v. 16 B/clock K64, disabled->pin high, enabled->pin low, concurrent disabled/enabled, signed input reference arithmetic for 5 completed 2x2 jobs, slot reuse, reset abort and recovery. Monitor checks owner permission, helper isolation, expected splits and result counts. Expected PASS marker REV03 AUTO LATCH PASS completed=5 splits=2 mixed_splits=1 reset_abort=1. Expected counts are not measured results yet.
- CI: [6661885](https://github.com/hyeongyubag38-stack/project-origin/commit/666188542f04770add4f9874acfc0bfa969fe813), .github/workflows/rev03-auto-latch.yml. Existing rtl-test.yml includes original top-level test and benchmark. At first workflow list lookup, no runs returned for new head; execution outcome unverified. Local simulation/synthesis not run. Last verified technical baseline remains REV02 d79bbdc 27/27.
- Next: inspect dedicated workflow logs and existing top/benchmark regression for arithmetic and policy preservation; correct failures. Compare baseline/new resource count and cycles if needed (4 logical metadata bits are not a measured FF/LUT delta). Then REV04 topology cost division optimization per feedback; preserve legal topologies and deterministic ties.


### REV03 핵심 검증 결과 (2026-12-17 KST)
[Actions 49952235789](https://github.com/hyeongyubag38-stack/project-origin/actions/runs/49952235789), job 153966725726, head 6661885: completed/success. 실제 로그: `REV03 AUTO LATCH PASS completed=5 splits=2 mixed_splits=1 reset_abort=1`. 5개 정상 완료 2x2 signed reference jobs, 자동 분할 2회(혼합 정책 중 1회), reset 취소 1회. 전용 테스트 통과. 전체 push 실행 목록 27개 중 성공 3, 진행 5, 대기 19 (해당 조회 시점); 전체 회귀 미확정. 기존 RTL 회귀 [49952235838](https://github.com/hyeongyubag38-stack/project-origin/actions/runs/49952235838) 대기 중. 다음 작업: 전체 결과 확인 및 실패 수정 후 REV04 topology cost division 개선. LUT/FF/Fmax 실제 변화는 미측정.

## 이전 변경 및 재개 지점 — REV02 (2026-12-17)

- 사용자 결정: 외부 피드백을 출발점으로 프로젝트 전체 재정비를 진행하며 모든 개발 관련 결정/변경/검증/오류/다음 작업을 GitHub에 기록하고 정정한다. 상세 기록과 전체 로드맵: [DEVELOPMENT_LOG.md](DEVELOPMENT_LOG.md). 새 채팅에서 이 파일도 먼저 읽는다.
- 최신 RTL 변경: [5a52209](https://github.com/hyeongyubag38-stack/project-origin/commit/5a522093c53755d4cae3543c4dc1a6a73cda27d4). 검증 코드: [d79bbdc](https://github.com/hyeongyubag38-stack/project-origin/commit/d79bbdc61056d8950bec050d8a6ed82d86f01a7a).
- REV02는 HCA matrix ready를 reset/busy/invalid presented K에 대해 차단하고 start && ready만 명령 수락으로 사용. 기존 포트/연산/feed 유지. 64개 invalid K, busy, reset abort/recovery 및 기존 K=1..64 회귀 테스트 추가.
- 신규 [Actions run 49939711111](https://github.com/hyeongyubag38-stack/project-origin/actions/runs/49939711111): completed / success (핵심 matrix workflow). 아래 기존 577975a 검증 기준은 보존하며 아래 REV02 검증 결과 갱신 참조. 전체 회귀는 별도 확인 필요.
- 다음: REV02 검증 결과 확인 및 필요 시 수정 → REV03 명령별 auto_enable 보존 → REV04 topology 비용 최적화 → R04.2 큐 비용 분석 → 메모리/스케줄러/64-bit HCA 전체 통합. 이 순서와 단계명은 수정 가능한 제안이다.


### REV02 검증 결과 갱신 (2026-12-17)
[Actions 49939711111](https://github.com/hyeongyubag38-stack/project-origin/actions/runs/49939711111), job 153924251107, head d79bbdc: completed/success. 실제 로그 확인: `REV02 COMMAND PASS all invalid K, reset, busy, abort/recovery`; `HCA MATRIX PASS 64 matrices all K=1..64`. 64개 invalid K 거절, 정상 64개 행렬 및 1024개 결과 비교, busy/reset 복구 통과. 나머지 회귀 workflow 일부 실행 중/대기 중이므로 전체 통과를 선언하지 않는다. 새 명령 제어의 합성 비용 및 실물 측정은 미수행. 다음 후보는 REV03 auto_enable 명령별 보존.


### REV02 전체 실행 상태 재확인 (2026-12-17 KST)
기술 기준 [d79bbdc](https://github.com/hyeongyubag38-stack/project-origin/commit/d79bbdc61056d8950bec050d8a6ed82d86f01a7a)의 push Actions 실행 목록 재조회: 27/27 completed/success, 실패 0, 대기/진행 0. 주요 run: matrix 49939711111, RTL 49939711219, MAC synthesis 49939711122, array synthesis 49939711887, cross-family DSP 49939711244, integrated scheduler 49939711125. matrix job의 실제 PASS 로그는 이전 기록 참조. 그 외 26개는 실행 상태 확인이며 개별 로그/자원 수치는 이번에 재검토하지 않음. 이 커밋에서 실행되지 않은 bank/relational 전용 워크플로 및 REV02 자체의 LUT/Fmax 변화는 별도 검증 대상. REV02 종료 기준 충족(실행된 CI 기준). 다음 작업 REV03: adaptive auto_enable 명령별 보존, 변경 전 기존 자동 분할 정책과 동시 작업의 영향 확인. 이번 확인에서는 RTL 변경 없음.

## 0. 새 개발 세션에서 먼저 읽을 것

이 문서 → 최신 main 커밋/변경 파일 → 해당 RTL과 testbench → 해당 커밋의 Actions 로그 순서로 확인한다. 이전 대화에 의존하지 않는다. 이 문서는 기준 시점의 스냅샷이며 GitHub 최신 코드/실행 로그가 우선한다. 기능 검증, 합성 자원, 성능 비교, 실제 FPGA 측정을 서로 구분한다. 사용자와 다음 수정 범위를 합의한 후 RTL을 변경한다. 기존 정상 동작 경로를 보존하고 실험 구현은 별도로 비교한다.

## 1. 목표와 설계 철학

PROJECT ORIGIN은 자체 AI 모델/소형 LLM과 독자적인 AI 연산 하드웨어를 장기적으로 개발하고 통합하려는 프로젝트다. 현재 저장소는 주로 Verilog RTL, 시뮬레이션, FPGA 합성 및 스케줄러/메모리 실험이다. 완성 GPU나 실물 칩은 아니다.

- 연산 유닛 숫자뿐 아니라 유효 MAC 활용률, 전송/연산 중첩, 입력 대역폭, 자원당 처리량을 함께 개선한다.
- 작은 연산 타일의 독립 실행과 협력, 동적 작업 분배, 피연산자 재사용, 병렬 메모리 접근을 고려한다. 과거 8×8 타일 4개 대 16×16 논의는 확장 아이디어이지 현재 구현 크기가 아니다.
- 고정 좌표/특정 워크로드에만 맞춘 최적화를 피한다. 파라미터화와 확장성을 검증하되 아직 필요 없는 복잡성을 넣지 않는다.
- 정체된 뱅크 때문에 다른 뱅크가 멈추지 않도록 한다. 모든 뱅크가 정체된 경우에는 독립 제어만으로 전진을 보장할 수 없다.
- 성능 개선을 선언하기 전에 동일한 조건에서 기준 구현과 비교하고 정확성, 보존성, backpressure 및 경계 조건을 먼저 검증한다.
- 초기 개발 제약: 노트북 중심, 실물 FPGA 미보유, 예산 없이 시작. 현재 환경 변경 여부는 미확인. Icarus Verilog/Yosys와 GitHub Actions를 활용한다.

## 2. 개발 흐름과 코드 지도

| 단계 | 역할 / 근거 |
|---|---|
| 초기 MAC → A/B 계열 | MAC, systolic, prefetch, buffer/double buffer, adaptive allocation, Split-K, topology, auto 정책. `origin_mac_v08.v`, `origin_adaptive_b34.v`, `origin_auto_b36.v` 등 |
| ORIGIN v1.0 | 16 INT8 MAC, INT32 누산, 네 2×2 타일, 1024B 논리 입력 메모리, 4/8/16 B/clock. `origin_top_v1.v`. [기존 릴리스 문서](ORIGIN_v1.0.md) 보존 |
| ACDP / HCA | DSP packing/누산 최적화, 태그 기반 임의 목적지 누산, 작업 큐 및 매칭. `origin_hca_tagged.v`, `origin_hca_tagged_opt.v`, `origin_hca_matrix.v` |
| HCA v0.5.1~v0.5.3 | Python 스케줄러 실험 → hardware task queue → operand index → parallel matching → multi-port queue/index/hybrid dispatch/round-robin/integrated scheduler. `experiments/`, `origin_multi_queue_v053d5.v`, `origin_multi_index_v053d2.v`, `origin_hybrid_v053d3.v`, `origin_scheduler_v053d6.v` |
| HYB | compact/narrow/age/prefix/distributed 등 스케줄러 변형, 임의 목적지 reduction, stall lock, 공정성. `origin_hyb_reduce.v`, `origin_scheduler_distributed.v` 등 |
| RCS v0.4 | 다중 갱신 관계 인덱스 / 병합 mask vs sequential reference. `origin_rcs_index.v`, `benchmarks/origin_rcs_v01.py`, `rcs-v04.yml` |
| R02 | 독립 queue/matcher/index 합성과 저장소 inventory ([99cd06d](https://github.com/hyeongyubag38-stack/project-origin/commit/99cd06d265d1e7babec83686217dd02dbeb051e6)) |
| R03.1 | 파라미터화 layout 기반, `origin_layout_v2.v` |
| R03.2a/b/c/d | banked memory → 응답 flow control/edge tests → 독립 bank response/status → 고정 workload 비교 |
| REV01 / REV01.1 | 외부 피드백 반영: signed range, clear barrier, continuous matrix feed, optimized engine 회귀 및 경계 검증 |
| R04.1 / R04.1a | stable-slot relational age queue 실험 및 동등성/합성 비교. **현재 기준 최신 단계** |

기본 디렉터리: `hardware/rtl/` (RTL), `hardware/tests/` (testbenches), `.github/workflows/` (실행 방법/CI), `experiments/` (스케줄링 실험), `benchmarks/` (비교). 여러 세대가 공존하며 최신 파일이 모두 하나의 통합 top에 연결된 것은 아니다.

## 3. 최신 RTL에서 확인한 구조

### HCA/REV 경로
- `origin_scheduler_v053d6.v`: 기본 DEPTH=16, IN=12. multi_queue_v053d5, multi_index_v053d2, hybrid_v053d3을 연결한다. 최대 10개 task를 issue하며 pending/held_mask로 backpressure 동안 선택을 유지하고 실제 issue handshake에서 retire한다.
- `origin_hca_tagged_opt.v`: 네 packed multiplier 경로(각 최대 두 INT8 product)와 두 Booth/CSA LUT lane, 최대 10개 product를 16개 기본 destination에 누산한다. 목적지별 signed 20-bit balanced reduction 후 32-bit 누산. DSP 개수의 실제 구현 여부는 합성 로그를 별도로 확인해야 한다.
- `origin_hca_system_opt`: clear 또는 clear_pending 동안 입력을 차단하고 queue/issue drain 완료 후 clear한다. `origin_hyb_reduce.v`는 두 그룹(각 5 lane)의 signed 19-bit subtotal을 사용, N+2 누산, reset/clear로 파이프라인 flush한다.
- `origin_queue_rel_v1.v`는 이 integrated scheduler에 연결된 교체품이 아니라 별도 실험이다.

### R03.2c banked memory
`origin_banked_mem_v2c.v`: BANKS=4, DEPTH=256, LANES=8, DATA_W=8 기본값. 각 bank는 동기 read 1/write 1을 지원하고 동일 주소 write/read는 read stall. bank별 round-robin, 동일 bank/address read coalescing, lane별 valid/ready/error를 사용한다. `bank_blocked`, `bank_read_fire`, `lane_available` 상태를 외부에 제공한다. 소비되지 않은 정상 응답이 해당 bank의 read를 막지만 다른 bank의 read는 가능하다. 오류 응답 및 reset, 주소 범위 체크를 고려한다. 실제 BRAM mapping/타이밍 및 scheduler 연결은 별도 검증 과제.

### R04.1 relational age queue
`origin_queue_rel_v1.v`: stable payload slots, `older[i*DEPTH+j]` = 유효 slot i가 j보다 먼저 들어왔다는 관계. retire 후 free mask로 할당, 입력 cursor round-robin, 빈 슬롯 재사용 시 이전 관계 삭제. 기존 `origin_queue_prefix.v`의 order-list 방식과 비교한다. DEPTH² 비트 및 다중 입력에 따른 combinational 업데이트가 확장성 문제 후보이다. 아래 결과로 현재 기본 큐 교체는 보류하는 것이 기술적 제안이며 사용자의 최종 결정은 아니다.

## 4. 검증된 최신 결과 (Actions 로그 직접 확인)

### REV01.1 / R04.1a
[Actions run 49697345442](https://github.com/hyeongyubag38-stack/project-origin/actions/runs/49697345442) / [workflow](../.github/workflows/rev-edge-rel.yml).
- edge: `REV EDGE PASS signed extrema and busy clear both engines`. signed 최댓값/최솟값, 두 HCA engine의 busy clear barrier, clear 이후 정상 누산을 검증.
- queue: DEPTH 8/16/32/64 각각 3000 random cycles. ready/alloc slot, valid/data, pairwise age가 prefix reference와 동일. 네 합성 job 모두 success, Yosys check -assert 0 problems.
- 다음 값은 동일 workflow의 `synth_xilinx -family xc7 -nodsp` 출력. cells는 전체 mapped cells이며 LUT 개수와 같지 않다. LC는 Yosys estimated logic cells이지 실제 배치/배선 면적이 아니다.

| DEPTH | accepted | prefix cells | relational cells | prefix est. LC | relational est. LC |
|---:|---:|---:|---:|---:|---:|
| 8 | 6085 | 10471 | 19409 | 5367 | 9629 |
| 16 | 11681 | 16973 | 41625 | 8848 | 19064 |
| 32 | 17924 | 33969 | 98885 | 15981 | 44335 |
| 64 | 18116 | 87372 | 250676 | 36092 | 112495 |

판단: 기능 동등성은 통과했으나 LC 기준 약 1.79~3.12배로 증가. 합성 성공을 최적화 성공으로 해석하지 않는다. 별도 관계형 실험을 유지하고, prefix 기준과 동일한 테스트 및 자원 조건에서 개선해야 한다. 주파수 개선은 측정하지 않았으므로 추정하지 않는다.

### R03.2d fixed workload benchmark
[Actions run 49673046844](https://github.com/hyeongyubag38-stack/project-origin/actions/runs/49673046844) / [workflow](../.github/workflows/rebuild-banked-bench.yml).
2/4/8/16/32 banks, lanes=2×banks, lane당 256 requests, 4 profiles(분산/해시/단일 bank hotspot/주소 공유), 4 stalls(없음/한 lane/해시 30%/전체 주기), seed 1/2, version 0=v2b, 1=v2c. 총 320회 simulation, 같은 bank 수 내 160개 paired conditions. 모든 응답 데이터와 요청 수 검증 통과.
- v2c cycle 비교: 48 개선 / 112 동일 / 0 악화. bank 수 2/4/8/16/32별 개선 수 9/9/10/10/10.
- 예: profile 0, stall 2, seed 1.

| banks | v2b cycles | v2c cycles |
|---:|---:|---:|
| 2 | 911 | 751 |
| 4 | 1157 | 775 |
| 8 | 1396 | 769 |
| 16 | 1684 | 759 |
| 32 | 1960 | 776 |

32 bank 예시는 약 60.4% cycle 감소. 모든 lane이 동시에 막히는 stall=3, profile=0, seed=1에서는 모든 bank 수에서 두 버전 1024 cycles. 독립 bank 방식의 이점과 한계를 보여준다. bank 수 변경 시 lane/총 요청 수/용량도 변하므로 bank 간 raw cycles만으로 scaling superiority를 선언하지 않는다. `release_latency_sum`은 TB의 이상적 release index 기준이며 request acceptance 이후의 `response_latency_sum`과 다르다.

## 5. 과거 기준점과 재확인 필요 사항

[ORIGIN v1.0](ORIGIN_v1.0.md) 기록: 48개 benchmark configurations, 1152 jobs, 12개 workload/BW 비교에서 ORIGIN 정책이 7승 5동률, 최대 유효 MAC 활용률 88.02%. 해당 문서는 사용자 보고 CI를 기반으로 작성되었으므로 위 최신 직접 검증과 구별한다. 동일 RTL의 정책 비교이지 경쟁 GPU/최적화된 다른 칩과의 비교는 아니다.

과거 대화에 남은 참고 수치(이번 세션에서 원본 로그를 재검증하지 않음): v0.4/v0.5 64×64 69632/68608 clocks; prefetch 최대 94.77%; B36 K64 67→37 clocks; split-K dynamic 84.75%; multi independent 89.18%; 80 jobs B36 약 31% MAC utilization. 서로 다른 조건의 수치를 직접 비교하지 않는다. 최근 LUT 15개 감소 논의의 정확한 대상/원인은 로그 재조회 필요. 외부 ZIP 피드백 전체 및 이전 채팅의 상세 결정 역시 미확인. 현재 문서는 최신 코드와 일부 핵심 CI에 대한 검토이며 전체 RTL audit는 아니다.

## 6. 다음 개발 우선순위 (제안, 아직 미구현)

1. R04.1a 합성 비용을 분석: 큐 단독과 matcher 통합을 분리하고 LUT1~6/FF/carry, 논리 깊이, 입력 수와 depth sweep을 동일 조건에서 측정. DEPTH² 상태 및 순차적인 다중 할당 논리의 영향을 분리한다. prefix를 비교 기준으로 유지한다.
2. 후보 설계: pairwise 관계 갱신의 병렬화/분할, age 표현 축소 또는 stable-slot + order-list 개선. 어떤 구조도 우월하다고 가정하지 않는다. wraparound, 동시 retire/insert, 다중 신규 작업 순서, reset, full/empty, stall 및 공정성을 보존한다.
3. R03.2c를 scheduler/compute와 연결하는 인터페이스 설계: bank 상태를 이용한 eligible task 선별, 주소 공유, 일부/전부 정체, 응답 소비 및 데이터 보존. 실제 통합은 별도 테스트 후 결정.
4. 하드웨어 검증: 같은 family/설정으로 DSP/LUT/FF/BRAM, 유효 처리량 및 자원당 처리량 비교. 이후 P&R/Fmax/power 및 실물 FPGA 단계. 그 다음 LLM 연산과 모델 통합을 검토한다.

## 7. 재현 및 유지 규칙

- 최신 REV: Actions에서 ORIGIN REV edge and relational queue를 실행하거나 `.github/workflows/rev-edge-rel.yml`의 Icarus/Yosys 명령을 그대로 사용한다.
- banked memory: `rebuild-banked-bench.yml`, `rebuild-banked-independent.yml`, `rebuild-banked-edge.yml`을 확인한다.
- 기존 matrix/RTL regression 및 변경한 경로의 testbench를 함께 확인한다. 실제 Actions 실행 ID, head SHA, 테스트 조건, pass/fail과 수치를 기록한다.
- 비교 조건: queue depth/입력 수, bank/lane 수, seed, stall, workload, synthesis family와 옵션을 고정/명시한다.
- PASS만 보고 넘어가지 말고 이전 구현과 수치 차이를 설명한다. 실패 원인이 환경/테스트/RTL 중 어디인지 구분한다.
- 매 의미 있는 변경 후 이 문서의 기준 SHA, 결과, 다음 작업을 갱신한다. 기존 코드/테스트는 임의 삭제하지 않는다.
- 새 채팅에서 사용할 요청: “project-origin의 docs/PROJECT_STATE.md와 최신 main/Actions를 확인하고, 기존 설계 방향을 유지하면서 다음 단계부터 이어가자.”

