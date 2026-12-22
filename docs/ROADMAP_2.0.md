# PROJECT ORIGIN — 설계 로드맵 2.0

작성: 2026-12-22 KST. 사용자 요청에 따른 새 설계 방향(제안된 단계와 검증 기준으로, 향후 실험 결과에 따라 조정). 기존 REV/ESP32 버전명과 구현은 보존한다. 이 문서는 현재 우선순위이며 이전 로드맵은 역사 기록이다.
기준 main(문서 갱신 전): `0c4c67f3bea3151737e72e6cc60d72f5a3b94dcd`.
참조: [PROBLEM_REGISTER — 문제 및 위험 관리 대장](PROBLEM_REGISTER.md), [DEVELOPMENT_LOG](DEVELOPMENT_LOG.md), [PROJECT_STATE](PROJECT_STATE.md), [역사적 ORIGIN v1.0](ORIGIN_v1.0.md).

## REV07 외부 피드백 후 우선순위 제안 (2026-12-22)
[상세 분석](REV07_EXTERNAL_REVIEW_2026-12-22.md), [문제 대장](PROBLEM_REGISTER.md). P1 F01 계획은 유지하되, 검증 기준의 허점이 재현되어 P0 보강(REV07 performance guard, HCA feed guard, pending-mode contract, ESP fixture coverage 및 status)부터 처리할 것을 추천. P6에서는 16-bank 후보의 address/latency/area 및 full top 통합 검증 중요도가 높아짐. 외부 mapping은 XC7 합성치이며 FPGA/P&R/Fmax/전력은 미확인. F01 첫 shape 7×13×5와 INT64 참조 비교를 유지. 세부 구현 순서는 사용자 확인 후 결정.

## REV08 구현 1차 진행 상태
[구현/검증 기록](REV08_VALIDATION.md). P0 checker 수정 및 stored-log 검증 완료; HCA/mode directed CI, ESP32 v0.9 실제 Arduino 검증 대기(호스트 31 PASS). P6 메모리 후보는 별도 경로로 먼저 작성, Python bijection PASS, RTL/synthesis 대기. CI 결과에 따라 수정 후 F01 independent fusion benchmark 진행. 전체 65 문제/위험을 해결한 것은 아님.

## 1. 목표 및 원칙
- 자체 AI 모델/소형 LLM과 독자적 adaptive tile AI accelerator를 공동 설계한다. 단기적으로 실제 유용한 신경망의 정확한 추론, 장기적으로 학습과 모델-하드웨어 통합을 목표로 한다. 범용 GPU 대체 또는 독자 ASIC 완성은 현재 달성 상태가 아니다.
- 기존 INT8/INT32 MAC, adaptive split/queue/bank 연구, cross-mode prefetch와 ESP32 1C/2C/AUTO를 보존한다. 기존 모듈들이 모두 하나의 top에 연결된 것으로 가정하지 않는다. 변경을 분리하고 legacy 경로와 비교한다.
- 네 가지 외부 참고: Unsloth(연산 결합·저비트·메모리 재사용), SQLLineage(의존성 DAG), NOCA(작업 분배, 잘못된 상태 복구, 이벤트 기록), CityLearn(환경/보상/정책 학습). 외부 코드 복사/라이브러리 신규 도입 없이 독자적으로 실험한다. 원본 라이선스는 DEVELOPMENT_LOG의 검토 기록 참조.
- 하드웨어/소프트웨어/모델 세 경로를 연결하되 검증 수준은 구분한다. Python=알고리즘·수치 및 실제 CPU 실행, RTL=논리/클록·합성, ESP32=실물 MCU 실행 및 통신. RTL simulated cycles를 실물 clock/전력/처리량으로 환산해 확정하지 않는다.
- 제약: 현재 실험 확인된 ESP32 1대(ESP32-D0WD-V3/2 cores/80 MHz), OLED 0x3C; 최대 총 3대는 확보 가능성만 있음. 노트북과 CI 우선, FPGA/계측장비 보유 미확인. 구매나 과도한 클록 설정 없이 진행.

## 2. 검증 기준선
| 계열 | 기록된 결과 | 미확인/주의 |
|---|---|---|
| RTL REV07 | 기술 commit 1fc400af6e945beeb5b6b7643135fd49ff016339, push 31/31 성공(2026-12-22 재조회). 전용 회귀 156 구성/4224 exact jobs, 대표 BW16 mixed P3 T0 ARCH3 1529(REV05)→1073(REV06)→743(REV07) clocks, 동일 5568 useful MAC/4448 input bytes; 활용률 46.84%, MAC-active clocks 577/743, load-only 126/743, 556 input beats 중 430 연산 중첩 | FPGA 실물, 최신 합성 면적/Fmax/P&R/전력 미측정. PACKED_INPUT/PREFETCH_INPUT 기본값 0, opt-in protocol 의미 구별. |
| ESP32 v0.4 | 32x32 REPEATS=16 1C 5.790M vs 2C 11.095M MAC/s, 1.916x, E=0 | 특정 행렬 커널 기준, 모델·통신 포함 아님 |
| ESP32 v0.8 | 펌웨어 fix 747e633550888d5aaaf7f308d485693cff71240d, host mock 27/27. OLED 사용자 영상 6/6 stream PASS 각 30초. 2C STRICT stream W=1.477M, CACHE W=5.913M MAC/s, kernel K=10.240M/10.204M; 1C/2C/AUTO short PASS | reference-output cache의 검증 오버헤드 감소, 실제 커널 4배 향상 아님. W는 별도 cache prep 제외. serial 2/5 STREAM_END, PROFILE, TOTAL_MAC_PER_SEC, CACHE_PREP_US, HEAP_AFTER_FREE 미확인. |
| 시스템 | 자체 scheduling, queue/index, banked memory, HCA 연구 보유 | 다중 보드 실제 offload, 완전한 모델 inference/training, FPGA 실증 미완료 |

## 3. 단계별 로드맵 (단계 이름은 신규 제안)

| 단계 | 핵심 작업 | 종료/진행 기준 |
|---|---|---|
| P0 기준선 고정 | REV07/v0.8 보존, 현행 실제 결과 및 벤치 하네스 정리 | 기존 수치·테스트 조건/기술 SHA 구별; 가능한 때 serial 2/5 반복 수집. 보드 미접속이면 P1 진행 가능. |
| P1 F01 연산 결합 | Python 독립 baseline vs fused tiled matmul+bias+ReLU/requant 옵션. 파이썬에서 계산 규칙/경계 및 메모리 수명 모델 검증, 실제 CPU 시간도 별도 기록. | 모든 새 입력에서 정수 출력 exact; int64 oracle 및 INT32 overflow 정책; 동일 작업의 scratch/논리 read-write 비교; 새 경로 우위 없으면 교체 금지. |
| P2 커널/메모리 실험 | F02 실물 ESP32 포팅(동일 기준, 1C/2C/AUTO 비교), REV08 후보 별도 RTL output epilogue(검증 후). 이후 타일·버퍼 재사용/weight cache/신선 입력 staging, INT4 packed storage 실험. | 동급 산술·보드 clock/입력 조건; end-to-end 및 kernel 구분, prep/bytes/heap, cache cold/warm 및 invalidation; RTL 회귀 및 자원 평가. INT4 정확도/scale/packing 및 unpack 비용 측정. |
| P3 첫 실제 AI workload | 노트북에서 작은 MLP(예: 16→32→4, 재현 가능한 합성 분류/간단한 데이터) 학습, 고정 가중치 export, Python reference/INT8 inference, 보드에서 한 층→전체 작은 모델. | 테스트 데이터 정확도 FP32·INT8 나란히, quantization error, latency 및 bytes와 RAM; 모델이 실제 입력을 처리하는 결과 확인. 예시 크기와 정확도 허용폭은 데이터 선정 후 확정. |
| P4 작업 그래프와 런타임 | typed op/job ID, buffer ID+version/read-write, DAG 순환 검증, topological readiness, resource locks/memory lifetimes, Python CPU backend+simulated node adapter. | missing dependencies, cycle, write/read hazards, failure/cancel, fixed fixtures/reference, exactly-once result acceptance, idempotent retry. 동일 trace의 overhead/makespan 비교. |
| P5 실제 분산 장치 | 먼저 laptop↔1 ESP32 framed USB serial protocol, ping/capabilities/upload weights/submit/result, CRC/length/timeouts/ID. 그 다음 2→3대 확보 시 독립 작업 및 tile partition, 장치 health/재연결. | 1/2/3대 고정 총 workload와 weak scaling 구별, host-only·1 board·multi board end-to-end 비교(송수신/serialization/merge 포함). 장애 시 중복·손실 검증. 우위 없으면 CPU fallback; 총 보드 확보 전 simulated nodes로 검증. |
| P6 RTL 신경망 가속기 통합 | P1/P2/P3 프로파일 기준 epilogue·memory/compute overlap·bank/scheduler 통합 후보를 최소 변경씩 검증, tiny model operator trace replay. HCA/queue/bank 모듈별 인터페이스 적합성부터 확인. | signed extrema, reset, backpressure, variable K/shape/tails, ownership, result order, legacy+전용 CI 전부 성공; 동일 synthesis family/옵션 LUT/FF/DSP/BRAM 및 cycles 분석. FPGA 확보 시 P&R/clock/실물 전력·온도는 별도 Gate. |
| P7 소형 Transformer/LLM | CPU에서 소형 tokenizer+tiny transformer 학습/추론, linear·attention/softmax/norm·KV cache reference ops부터, 제한된 양자화/오프로딩과 비교; 실제 모델 프로파일로 RTL 다음 기능 결정. | holdout loss/perplexity(정해진 tokenizer/데이터), 출력 수치·token 일치/허용오차, tokens/s·first-token latency·RAM/weight/activation/KV sizes. 우선 추론, laptop 학습; ESP32는 작은 sub-op only unless verified full fit. |
| P8 학습형 스케줄러 | P4/P5 프로파일로 seeded simulator 구축. 규칙 AUTO vs tabular Q-learning, 가치가 있을 때만 소형 정책 신경망. | unseen traces와 동일 작업에서 makespan/P95/전송/overhead 개선; 정확성과 메모리/안전 한계는 hard constraints; 우위 없으면 rule policy 유지. |
| P9 통합/확장 | 모델-runtime-backend 정리, tiny LLM 추가 op/양자화/LoRA(노트북에서 우선), optional FPGA prototype, 확장·전력 측정. | 모델별 정확도/속도/peak memory와 실제 에너지를 검증; 재현 절차/회귀·실패·제약 문서화. 실물 ASIC은 별도 장기 검토. |

P1이 바로 다음 구현. P0 serial 보완, P2 RTL 실험, P3 모델 SW 실험은 장비 가용성과 각각의 의존성이 충족되면 병행 가능. P4의 deterministic runtime이 자리잡고 P5 성능 trace가 생기기 전에는 학습 스케줄러를 hot path에 배치하지 않는다. 계획 번호는 기존 REV 번호를 덮어쓰지 않음.

## 4. 바로 다음 실험: F01 (아직 미구현)
- 정수 수학: signed INT8 A/B, INT32 누산(지원 K/범위에서 overflow 없음 또는 명시적인 처리), INT32 bias, ReLU, 선택적 requantization의 scale/rounding(예: 정의된 nearest, tie) 및 saturation 범위를 사양으로 고정. int64 oracle 독립 구현; bias extrema/overflow policy 별도 확인. 기본 matmul-only, separate epilogue, fused epilogue 구분.
- 예비 shape: 8, 16, 32, 64 square 및 rectangular/tail(예: 7x13x5); fixed training/benchmark fixtures와 다른 fresh seeded holdout, zeros/extrema/negative, guard/tail 및 alias 검증. baseline과 fused는 같은 MAC 수/입력/정확한 의미.
- baseline은 matmul 결과를 intermediate full matrix로 저장한 후 동일 bias/activation/quant ops; fused는 tile/row 누산 직후 epilogue 적용, 최종 결과만 필요할 때 중간 저장 회피. 논리 bytes/peak live buffer를 계측 또는 명시 모델로 계산(실제 cache bus traffic와 구분). NumPy library baseline과 Python scalar/fused implementation는 서로 다른 backend의 속도 비교로 구분; Python interpreter 영향이 있으면 실제 우위 단정 금지.
- 입력 생성, reference, cache preparation, kernel, output check, dispatch, OLED/serial 등을 분리하고 총 실행 시간도 기록. 비교에 동일 seed/shape/run order, warmup·반복·median/P95 사용. reference를 timing 밖으로 두는 경우 total validation time 별도 보고. CACHE/fresh, kernel/wall, MAC/s/tokens/s 구별.
- 진입 조건: exact 100%, no memory/safety regression, intermediate logical traffic 감소 여부 확인. 실제 성능은 반복 측정 noise와 비교하고 성능 이점이 있거나 구체적인 검증 가치가 있을 때 P2에 이식. 10% 이상 end-to-end 개선 등을 추후 실험 목표로 볼 수 있으나 필수 성능 보장으로 선언하지 않는다.
- 예정 산출물 경로(충돌 확인 후 결정): experiments/fusion/ 및 docs/benchmarks/ 결과; 필요 시 GitHub Actions. 코드 작성/테스트 시작은 이후 구현 단계.

## 5. 분산 처리의 현실적 제약 및 설계
USB 115200 bps, 8N1 가정이면 ideal payload 약 11,520 B/s(헤더 등 제외). 32x32 INT8 A/B + INT32 C =6144 bytes; 순차 왕복 이론 전달시간 약 0.53 s, MAC 32768 / 10.2M MAC/s = 약 3.2 ms 커널만. 실제 baud와 처리/전송 중첩 여부는 별도 측정. 작은 job마다 전체 데이터를 주고받으면 보드 수 증가가 느려질 수 있다. 1단계는 장치 가중치 상주, packed frames/batch, 독립 job parallelism; 다음은 의존성 고려 tile split. 먼저 board 하나로 왕복 검증. 3 보드/6 코어는 목표 구성이지 현재 실측 구성 아님. CPU baseline도 공정하게 유지. OLED는 상태 확인용, 필수 현장 연산이 아니므로 표시 시간/주기 분리. 센서/버튼은 실제 데이터 및 상태 제어 실험에 활용하되 연산 가속기로 계산하지 않는다.

## 6. 지속 개발/백업 규칙
- [PROBLEM_REGISTER](PROBLEM_REGISTER.md)와 루트 AGENTS.md를 작업 시작 전에 확인한다. 새로운 문제/예상 위험에는 추적 ID를 부여하고 발견, 수정, 실패, 재발, 실제 검증마다 상태·근거 및 해결 이력을 갱신한다. 검증 대기와 해결을 구분한다.
- 매 변경 전 실제 main/해당 파일/최근 CI를 확인. 수정 범위, 기준 SHA, 독립 테스트, 성능·정확도·자원/통신/메모리 측정, 실패 원인, rollback/다음 단계를 남긴다. 원본 보존 및 비교 경로 유지.
- 사용자 승인된 GitHub 백업 관례: 문서/코드/실험 결과를 project-origin에 단계별 commit하고 DEVELOPMENT_LOG에 append. 모든 숫자에 측정 조건 및 계층 표기; 목표/이론/추정 vs measured 분리.
- 다음 단계 우선순위 문서는 본 파일로 유지. 날짜/버전의 정확한 단계 구분을 준수. 새 채팅은 README→이 로드맵→PROJECT_STATE(역사와 최신 요약)→DEVELOPMENT_LOG→실제 코드/CI를 읽는다.
- 이번 커밋은 설계 문서만 갱신. 새로운 펌웨어, RTL, Python 구현, 벤치마크 수행 또는 성능 개선 없음. 단계별 세부 사양과 목표는 사용자와 테스트 결과에 따라 변경 가능.
