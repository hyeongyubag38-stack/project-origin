// ORIGIN ESP32 v0.2: bounded INT8 MAC verification + timed scalar sweep + OLED.
// Classic ESP32, 80 MHz, SSD1306 I2C 128x64. No automatic stress or radio setup.
#include <Arduino.h>
#include <esp32-hal-cpu.h>
#include <Wire.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SSD1306.h>

static constexpr uint32_t TOTAL = 65536u;
static constexpr uint32_t EXPECTED = 16384u;
static constexpr uint32_t DEADLINE_MS = 3000u;
static constexpr uint32_t COOLDOWN_MS = 5000u;

static Adafruit_SSD1306 oled(128, 64, &Wire, -1);
static bool oledOk = false, clockOk = false, hasRun = false;
static uint8_t oledAddr = 0;
static uint32_t lastEnd = 0;
// Runtime-loaded operands prevent the timed sweep being folded into a constant.
static volatile int8_t operands[256];

static uint32_t mac(uint32_t acc, int8_t a, int8_t b) {
  return acc + uint32_t(int32_t(a) * int32_t(b));
}

static void initOled() {
  if (!Wire.begin(21, 22, 100000)) return;
  const uint8_t addresses[] = {0x3C, 0x3D};
  for (uint8_t address : addresses) {
    Wire.beginTransmission(address);
    if (Wire.endTransmission() == 0) {
      oledAddr = address;
      oledOk = oled.begin(SSD1306_SWITCHCAPVCC, address, true, false);
      break;
    }
  }
}

static void header() {
  oled.clearDisplay();
  oled.setTextColor(SSD1306_WHITE);
  oled.setTextWrap(false);
  oled.setTextSize(2);
  oled.setCursor(0, 0);
  oled.print("ORIGIN 0.2");
  oled.drawFastHLine(0, 17, 128, SSD1306_WHITE);
  oled.setTextSize(1);
}

static void showProgress(const char *stage, uint32_t done, uint32_t errors) {
  if (!oledOk) return;
  header();
  oled.setCursor(0, 21);
  oled.print("CPU "); oled.print(ESP.getCpuFreqMHz()); oled.print("MHz ");
  oled.print(stage);
  oled.setCursor(0, 31);
  oled.print("MAC "); oled.print(done); oled.print("/65536");
  oled.setCursor(0, 41);
  oled.print("ERR "); oled.print(errors);
  oled.drawRect(0, 52, 128, 10, SSD1306_WHITE);
  const uint32_t width = (done * 124u) / TOTAL;
  if (width) oled.fillRect(2, 54, int(width), 6, SSD1306_WHITE);
  oled.display();
}

static void showReady() {
  if (!oledOk) return;
  header();
  oled.setCursor(0, 21);
  oled.print("CPU "); oled.print(ESP.getCpuFreqMHz()); oled.print("MHz");
  oled.setCursor(0, 31);
  oled.print(clockOk ? "READY - SEND t" : "CLOCK ERROR");
  oled.setCursor(0, 41);
  oled.print("SERIAL: 115200");
  oled.setCursor(0, 51);
  oled.print("i=info s=stop");
  oled.display();
}

static void showResult(const char *status, uint32_t done, uint32_t errors,
                       uint32_t kernelUs, uint64_t rate, bool pass) {
  if (!oledOk) return;
  header();
  oled.setCursor(0, 21);
  oled.print("CPU "); oled.print(ESP.getCpuFreqMHz()); oled.print("MHz ");
  oled.print(status);
  oled.setCursor(0, 31);
  oled.print("MAC:"); oled.print(done); oled.print(" E:"); oled.print(errors);
  oled.setCursor(0, 41);
  if (pass) {
    oled.print("TIME: "); oled.print(kernelUs); oled.print(" us");
    oled.setCursor(0, 51);
    oled.print("RATE: "); oled.print((unsigned long)(rate / 1000u));
    oled.print(" kMAC/s");
  } else {
    oled.print("CHECK SERIAL LOG");
    oled.setCursor(0, 51);
    oled.print("RATE: N/A");
  }
  oled.display();
}

static bool stopRequested() {
  bool stop = false;
  for (int i = 0; i < 64 && Serial.available(); ++i) {
    int c = Serial.read();
    if (c == 's' || c == 'S') stop = true;
  }
  return stop;
}

static bool abortNow(uint32_t start) {
  return stopRequested() || uint32_t(millis() - start) >= DEADLINE_MS ||
         ESP.getCpuFreqMHz() != 80;
}

static void info() {
  Serial.println("\nORIGIN ESP32 v0.2");
  Serial.printf("CHIP=%s CORES=%u CPU_MHZ=%u FREE_HEAP=%u CLOCK_OK=%d\n",
      ESP.getChipModel(), unsigned(ESP.getChipCores()),
      unsigned(ESP.getCpuFreqMHz()), unsigned(ESP.getFreeHeap()), int(clockOk));
  Serial.printf("OLED_OK=%d OLED_ADDR=0x%02X\n", int(oledOk), unsigned(oledAddr));
  Serial.println("i=info, t=one test, s=stop, cooldown=5s");
}

static uint32_t edgeErrors() {
  uint32_t e = 0;
  if (mac(0, -128, -128) != 16384u) ++e;
  if (mac(0, -128, 127) != uint32_t(-16256)) ++e;
  if (mac(0x7fffffffu, 1, 1) != 0x80000000u) ++e;
  if (mac(0x80000000u, -1, 1) != 0x7fffffffu) ++e;
  if (mac(0xffffffffu, 1, 1) != 0u) ++e;
  if (mac(0, -1, 1) != 0xffffffffu) ++e;
  return e;
}

static void runTest() {
  if (!clockOk || ESP.getCpuFreqMHz() != 80) {
    Serial.println("TEST REFUSED: expected 80 MHz");
    return;
  }
  if (hasRun && uint32_t(millis() - lastEnd) < COOLDOWN_MS) {
    Serial.println("COOLDOWN: retry after 5 seconds");
    return;
  }

  const uint32_t start = millis();
  uint32_t lastShow = start;
  uint32_t pairs = 0, acc = 0, errors = 0, edge = 0;
  uint32_t benchMacs = 0, benchAcc = 0, kernelUs = 0;
  uint64_t rate = 0;
  int64_t reference = 0;
  bool aborted = false;
  Serial.println("STAGE=VERIFY");
  showProgress("VERIFY", 0, 0);

  for (int a = -128; a <= 127; ++a) {
    if (abortNow(start)) { aborted = true; break; }
    for (int b = -128; b <= 127; ++b) {
      const int64_t ref = int64_t(a) * int64_t(b);
      const uint32_t got = mac(0, int8_t(a), int8_t(b));
      acc = mac(acc, int8_t(a), int8_t(b));
      reference += ref;
      if (got != uint32_t(ref) || acc != uint32_t(reference)) ++errors;
      ++pairs;
    }
    const uint32_t now = millis();
    if (uint32_t(now - lastShow) >= 250u) {
      showProgress("VERIFY", pairs, errors);
      lastShow = millis();
    }
    delay(1);
  }
  edge = edgeErrors();
  if (abortNow(start)) aborted = true;
  const bool verified = !aborted && pairs == TOTAL && !errors &&
                        !edge && acc == EXPECTED;

  Serial.printf("VERIFY_PAIRS=%u MISMATCHES=%u EDGE_ERRORS=%u CHECKSUM=%u\n",
                unsigned(pairs), unsigned(errors), unsigned(edge), unsigned(acc));

  if (verified) {
    // Separate benchmark: one dependent scalar MAC per pair, eight rows per chunk.
    // Buffer initialization, correctness reference, OLED, Serial and delay are
    // outside timed intervals. Time still includes loop/load overhead and interrupts.
    for (int i = 0; i < 256; ++i) operands[i] = int8_t(i - 128);
    Serial.println("STAGE=BENCH");
    showProgress("BENCH", 0, 0);
    lastShow = millis();

    for (int base = 0; base < 256; base += 8) {
      if (abortNow(start)) { aborted = true; break; }
      const uint32_t t0 = micros();
      for (int row = base; row < base + 8; ++row) {
        const int8_t a = operands[row];
        for (int col = 0; col < 256; ++col)
          benchAcc = mac(benchAcc, a, operands[col]);
      }
      kernelUs += uint32_t(micros() - t0);
      benchMacs += 8u * 256u;
      if (uint32_t(millis() - lastShow) >= 250u) {
        showProgress("BENCH", benchMacs, 0);
        lastShow = millis();
      }
      delay(1);
    }
    if (abortNow(start)) aborted = true;
  }

  const bool pass = verified && !aborted && benchMacs == TOTAL &&
                    benchAcc == EXPECTED && kernelUs != 0;
  if (pass) rate = uint64_t(benchMacs) * 1000000ULL / kernelUs;
  const uint32_t extraErrors = (pairs == TOTAL && acc != EXPECTED ? 1u : 0u) +
      (benchMacs == TOTAL && benchAcc != EXPECTED ? 1u : 0u) +
      (benchMacs == TOTAL && kernelUs == 0 ? 1u : 0u);
  const char *status = aborted ? "ABORT" : pass ? "PASS" : "FAIL";

  Serial.printf("BENCH_MACS=%u BENCH_CHECKSUM=%u KERNEL_US=%u\n",
                unsigned(benchMacs), unsigned(benchAcc), unsigned(kernelUs));
  if (pass) Serial.printf("MAC_PER_SEC=%llu\n", (unsigned long long)rate);
  else Serial.println("MAC_PER_SEC=N/A");
  Serial.printf("WALL_MS=%u (includes verification, display and yields)\n",
                unsigned(millis() - start));
  Serial.printf("ORIGIN MAC %s\n", status);
  showResult(status, verified ? benchMacs : pairs,
             errors + edge + extraErrors, kernelUs, rate, pass);
  lastEnd = millis();
  hasRun = true;
}

void setup() {
  clockOk = setCpuFrequencyMhz(80) && ESP.getCpuFreqMHz() == 80;
  Serial.begin(115200);
  delay(300);
  initOled();
  info();
  showReady();
}

void loop() {
  if (Serial.available()) {
    int c = Serial.read();
    if (c == 'i' || c == 'I') info();
    if (c == 't' || c == 'T') runTest();
  }
  delay(10);
}
