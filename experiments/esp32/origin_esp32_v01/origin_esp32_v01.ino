// ORIGIN ESP32 v0.1: bounded, single-board scalar MAC verification.
// No radio initialization, external wiring, overclocking or background stress.
#include <Arduino.h>
#include <esp32-hal-cpu.h>

static bool clockOk = false;
static uint32_t lastEnd = 0;
static bool hasRun = false;

// Match signed INT8 multiplication and modulo-2^32 accumulator semantics.
static uint32_t mac(uint32_t acc, int8_t a, int8_t b) {
  const int32_t product = int32_t(a) * int32_t(b);
  return acc + uint32_t(product);
}

static void info() {
  Serial.println("\nORIGIN ESP32 v0.1");
  Serial.printf("CHIP=%s CORES=%u REV=%u\n", ESP.getChipModel(),
                unsigned(ESP.getChipCores()), unsigned(ESP.getChipRevision()));
  Serial.printf("CPU_MHZ=%u FLASH_BYTES=%u FREE_HEAP=%u\n",
                unsigned(ESP.getCpuFreqMHz()), unsigned(ESP.getFlashChipSize()),
                unsigned(ESP.getFreeHeap()));
  Serial.printf("CLOCK_OK=%d\n", int(clockOk));
  Serial.println("i=info, t=one MAC test, s=stop during test");
}

static bool stopRequested() {
  while (Serial.available()) {
    const int c = Serial.read();
    if (c == 's' || c == 'S') return true;
  }
  return false;
}

static void runTest() {
  if (!clockOk || ESP.getCpuFreqMHz() != 80) {
    Serial.println("TEST REFUSED: expected 80 MHz");
    return;
  }
  if (hasRun && uint32_t(millis() - lastEnd) < 5000u) {
    Serial.println("COOLDOWN: retry after 5 seconds");
    return;
  }
  const uint32_t start = millis();
  uint32_t pairs = 0, acc = 0, mismatches = 0;
  int64_t refSum = 0;
  bool aborted = false;
  // Check every possible signed INT8 operand pair once.
  for (int a = -128; a <= 127; ++a) {
    if (stopRequested() || uint32_t(millis() - start) >= 3000u) {
      aborted = true;
      break;
    }
    for (int b = -128; b <= 127; ++b) {
      const int64_t refProduct = int64_t(a) * int64_t(b);
      const uint32_t got = mac(0, int8_t(a), int8_t(b));
      acc = mac(acc, int8_t(a), int8_t(b));
      refSum += refProduct;
      if (got != uint32_t(refProduct) || acc != uint32_t(refSum)) ++mismatches;
      ++pairs;
    }
    delay(1); // Yield to the RTOS; no continuous busy loop.
  }
  // Fixed, independent expected values for sign and accumulator wrap boundaries.
  unsigned edgeErrors = 0;
  if (mac(0, -128, -128) != 16384u) ++edgeErrors;
  if (mac(0, -128, 127) != uint32_t(-16256)) ++edgeErrors;
  if (mac(0x7fffffffu, 1, 1) != 0x80000000u) ++edgeErrors;
  if (mac(0x80000000u, -1, 1) != 0x7fffffffu) ++edgeErrors;
  if (mac(0xffffffffu, 1, 1) != 0u) ++edgeErrors;
  if (mac(0, -1, 1) != 0xffffffffu) ++edgeErrors;
  const bool pass = !aborted && pairs == 65536u &&
                    mismatches == 0 && edgeErrors == 0 && acc == 16384u;
  Serial.printf("PAIRS=%u MISMATCHES=%u EDGE_ERRORS=%u CHECKSUM=%u\n",
                unsigned(pairs), unsigned(mismatches), edgeErrors, unsigned(acc));
  Serial.printf("WALL_MS=%u (includes verification and RTOS yield; not benchmark)\n",
                unsigned(millis() - start));
  Serial.println(aborted ? "ORIGIN MAC ABORT" :
                 (pass ? "ORIGIN MAC PASS" : "ORIGIN MAC FAIL"));
  lastEnd = millis();
  hasRun = true;
}

void setup() {
  const bool changed = setCpuFrequencyMhz(80);
  clockOk = changed && ESP.getCpuFreqMHz() == 80;
  Serial.begin(115200);
  delay(300);
  info();
}

void loop() {
  if (Serial.available()) {
    const int c = Serial.read();
    if (c == 'i' || c == 'I') info();
    if (c == 't' || c == 'T') runTest();
  }
  delay(10);
}
