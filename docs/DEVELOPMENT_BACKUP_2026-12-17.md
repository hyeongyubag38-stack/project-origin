# PROJECT ORIGIN — 개발 대화 복구용 백업 (2026-12-17 KST)

## 읽는 순서와 출처
1. [PROJECT_STATE.md](PROJECT_STATE.md): 현재 아키텍처, 단계별 코드 지도, 상세 수치 및 다음 개발 우선순위.
2. 이 문서: 개발 의도, 판단 기준, 복구된 대화 내용, 최근 변경의 정확한 커밋 위치.
3. 최신 main, RTL, testbench, Actions 로그: 실제 구현 및 결과의 최종 근거.

이 문서는 이전 개발 대화의 연속성을 위한 보완 스냅샷이다. 요청된 ChatGPT 공유 페이지의 원문은 접근 실패하여 열람하지 못했다. 이전 대화에서 복구 가능한 기술적 요약과 GitHub 기록만 사용했다. 원문 전체의 백업이나 완전한 재현을 의미하지 않는다. 공개 저장소이므로 공유 대화 URL 및 개인적인 내용은 저장하지 않았다. 코드 및 기존 테스트는 수정하지 않는다.

기준: 문서 작성 전 main 4512a8d14e3bcd4df3c330213d2429dadc9260d5 (README 인수인계 링크); 최신 기술 기준 577975abb52cf71fe138e66abb44f5070f863b14 (REV01.1/R04.1a). 이후 커밋이 있다면 반드시 대조할 것.

## 1. 개발자의 의도와 협업 방식

- 장기 목표: 자체 소형 LLM 학습과 독자적인 AI 연산 하드웨어를 개발하고 통합한다. 현재는 범용 GPU 완성이 아니라 RTL 기반 AI 가속 아키텍처 연구 단계다.
- 단순히 기존 GPU를 복제하거나 MAC 수만 늘리기보다 데이터 공급, 스케줄링, 유효 MAC 활용률, 자원 효율을 함께 개선하는 방향이다.
- 연산과 전송을 겹치고, 여러 작은 타일의 독립 실행과 협력을 고려한다. 8×8 네 개와 16×16 한 개의 비교는 과거 확장 아이디어이며 구현 완료 사실은 아니다.
- 고정된 좌표, 고정된 bank 수, 특정 워크로드에만 맞는 개선인지 반복적으로 점검한다. 범용화·파라미터화는 필요하지만 지금 필요하지 않은 복잡성은 미리 구현하지 않는다.
- 실험은 기존 동작 경로를 남겨 두고 작은 단위로 진행한다. 매 변경 전에 해결하려는 병목, 작동 원리, 개선 예상과 비용을 설명하고, 결과는 정확성/성능/합성 자원으로 나누어 검토한다.
- PASS가 나왔다고 최적화에 성공한 것은 아니다. 성능이나 자원 변화의 원인을 함께 분석한다. LUT1~LUT6은 LUT 입력 수 분류이고 개수 차이가 단순히 코드 줄 수 차이를 뜻하지 않는다. 합성 결과가 개선되어도 배치·배선/Fmax/실물 전력은 별도 검증이 필요하다.
- 사용자는 초기에는 노트북, 무료 도구 중심으로 시작했다. 구현·검증을 단계별로 진행하며 기술 멘토이자 공동 개발 파트너처럼 협업하는 방향이다.

## 2. 이전 대화에서 복구된 초기 단계 (원본 CI 미재검증)

| 구간 | 복구된 내용 |
|---|---|
| MAC v0.3 | signed INT8, 4 MAC/clock, enable/reset, INT32 누산, 조합 reduction. random vectors, overflow/underflow, invalid input, 100000 operations 등의 검증 코드 |
| Matrix v0.4/v0.5 | 64×64의 기록상 69632 → 68608 clocks; prefetch 최대 활용률 94.77% (조건별 수치) |
| v1.0 alpha.1 | independent 128 MAC/11 clocks/128 B, integrated 128 MAC/15 clocks/64 B라는 이전 대화 기록 |
| B31~B36 | adaptive scheduling, Split-K, auto allocation; K64 baseline 67 → auto 37 clocks; dynamic Split-K 59 clocks/84.75%; multi independent 67 clocks/89.18% |
| B36 multijob | 80 jobs, GRANTS=2, AUTO=1, 2686 cycles, 평균 latency 약 1385, MAC 활용률 약 31% |
| DSP inference / HCA v0.4 | 이전 대화 기록상 Xilinx DSP48E1 16/16, Lattice MULT18X18D 16/16, Gowin DSP 0; HCA v0.4는 DSP 4개/최대 10 MAC 슬롯, LUT 522, FF 220, CARRY4 102 |

이 수치들은 서로 다른 설계·워크로드의 역사적 참고값이다. 최신 동일 조건 benchmark로 대체하거나 원본 로그를 확인하기 전 성능 개선율 계산의 기준으로 삼지 않는다. 초기 Python 모델, RTL 세대, 통합 스케줄러를 혼동하지 않는다.

## 3. 최근 수정의 커밋 지도 (GitHub 직접 확인)

| 커밋 | 실제 변경 파일 / 의미 |
|---|---|
| 99cd06d | R02: 독립 queue/matcher/index 합성, inventory |
| 952d951 | R03.1: parameterized layout RTL |
| 62d5bd9 | R03.2a: banked memory RTL |
| 06e6166 | R03.2b: response flow control / edge tests |
| 8100831 / f1fcdc7 / 58588b9 | R03.2c: 독립 bank response 제어와 상태 인터페이스 |
| 3a624be / 57683d6 | R03.2d: 고정 workload 비교 |
| 9492346 | hardware/rtl/origin_hyb_reduce.v: signed subtotal 폭 수정 (16+$clog2(5)) |
| 75d53f1 | hardware/rtl/origin_hca_tagged.v: clear barrier |
| 1e75eb2 | hardware/rtl/origin_hca_tagged_opt.v: optimized clear barrier |
| e5b564d | hardware/rtl/origin_hca_matrix.v: optimized engine 및 continuous matrix feed 변경 |
| c74626d | .github/workflows/hca-matrix.yml: optimized regression 경로 및 CI 설치 수정 |
| 51451f1 | hardware/rtl/origin_queue_rel_v1.v: 별도 stable-slot relational age queue 실험 |
| 5c83678 | hardware/tests/origin_queue_rel_tb.v: prefix reference 동등성 검사 |
| 3f8d5d6 | hardware/tests/origin_rev_edge_tb.v: signed extrema, busy clear 경계 검사 |
| 577975a | .github/workflows/rev-edge-rel.yml: edge 및 queue 동등성/합성 sweep |
| 6023d5c / 4512a8d | 기존 PROJECT_STATE.md 작성 및 README 링크 |

## 4. 마지막 검증 상태

2026-12-17 현재 GitHub에서 577975a의 push Actions 실행 목록을 재조회했다. 반환된 27개 실행은 모두 completed/success였다. 이는 해당 실행 목록의 결과이며 모든 가능한 검증을 통과했다는 뜻은 아니다.

- [REV edge and relational queue — 49697345442](https://github.com/hyeongyubag38-stack/project-origin/actions/runs/49697345442)
- [ORIGIN RTL tests — 49697345260](https://github.com/hyeongyubag38-stack/project-origin/actions/runs/49697345260)
- [HCA integrated scheduler — 49697345131](https://github.com/hyeongyubag38-stack/project-origin/actions/runs/49697345131)
- [Full array DSP inference — 49697345331](https://github.com/hyeongyubag38-stack/project-origin/actions/runs/49697345331)
- [Cross-family DSP inference — 49697345123](https://github.com/hyeongyubag38-stack/project-origin/actions/runs/49697345123)

상세 수치는 기존 PROJECT_STATE.md의 로그 검토 기록을 인용한다. 이 보완 문서에서 해당 로그 전문을 다시 읽은 것은 아니다.

핵심 결론:
- R03.2c 독립 bank 응답은 160개 비교 조건에서 48개 개선, 112개 동일, 악화 0. 모든 bank가 정체된 경우 독립 제어만으로는 이득이 없다. scheduler와의 통합은 별도 과제다.
- R04.1a relational queue는 prefix reference와 기능 동등성을 통과했지만 estimated LC가 DEPTH 8/16/32/64에서 각각 5367→9629, 8848→19064, 15981→44335, 36092→112495로 증가했다. 동일 합성 조건에서 약 1.79~3.12배 비용. 기본 큐를 대체하지 않은 독립 실험이며, 채택 보류는 기술적 제안이지 사용자 확정 결정이 아니다.
- 아직 확인되지 않은 것: 이전 외부 피드백 ZIP 전문, LUT 15개 감소의 정확한 발생 위치 및 이유, 공유 대화의 누락된 세부 결정, 실제 FPGA P&R/Fmax/전력, 완전한 메모리-스케줄러-연산 통합.

## 5. 재개할 때의 작업 계약

1. 최신 main과 위 기준 SHA 사이에 새 RTL 변경이 있는지 확인한다.
2. 마지막 테스트의 조건과 결과를 먼저 분석한다. 기존 prefix와 relational 구현의 비용 차이, 입력 수/깊이/관계 비트 상태/다중 할당의 영향부터 분리해 본다.
3. 가능한 개선 후보를 설명한다. 기존 경로와 비교 가능한 형태로 구현하고 동일 조건의 테스트 및 합성을 사용한다. 정체, 공정성, handshake, signed 범위, reset/clear 및 데이터 보존을 확인한다.
4. 새 설계가 기능/자원/처리량 중 무엇을 개선했는지 결과와 근거를 기록한다. 필요하면 사용자와 수정 범위를 정한 뒤 진행한다.
5. PROJECT_STATE.md를 갱신하고 이 백업은 당시 스냅샷으로 유지한다. 미확인 대화 내용은 추정으로 채우지 않는다.

새 대화 시작용 문장:
> GitHub hyeongyubag38-stack/project-origin의 docs/PROJECT_STATE.md와 docs/DEVELOPMENT_BACKUP_2026-12-17.md를 먼저 읽고, 최신 main 코드와 Actions 결과를 대조해 줘. 기존 설계 방향과 검증 기준을 유지하면서 마지막 작업 다음 단계부터 이어가자. 미확인 사항은 추정하지 말고, 다음 수정의 목적과 비용을 설명한 뒤 진행하자.
