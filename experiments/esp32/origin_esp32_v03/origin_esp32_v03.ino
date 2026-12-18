// ORIGIN ESP32 v0.3: scalar INT8 matrix multiplication and B-transpose comparison.
// One board, 80 MHz; manually started, bounded; no radio or repeated stress.
#include <Arduino.h>
#include <esp32-hal-cpu.h>
#include <Wire.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SSD1306.h>

static constexpr int MAX_N = 16;
static constexpr int REPEATS = 16;
static constexpr uint32_t DEADLINE_MS = 3000;
static constexpr uint32_t COOLDOWN_MS = 5000;
static Adafruit_SSD1306 oled(128, 64, &Wire, -1);
static bool oledOk = false, clockOk = false, hasRun = false;
static uint8_t oledAddr = 0;
static uint32_t lastEnd = 0;

// Compact row-major matrices: use n (not MAX_N) as the active stride.
static int8_t a[MAX_N * MAX_N], b[MAX_N * MAX_N], bt[MAX_N * MAX_N];
static int32_t out[MAX_N * MAX_N], expected[MAX_N * MAX_N];

struct Result {
  uint32_t runs, baseUs, transposeUs, prepUs, errors;
  bool complete;
};
static Result runSize(int n, uint32_t start);
static void report(int n, const Result &r, bool allowRates);
static void showResults(const Result &r8, const Result &r16, bool pass, bool aborted);
static bool validResult(const Result &r);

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
  oled.print("ORIGIN 0.3");
  oled.drawFastHLine(0, 17, 128, SSD1306_WHITE);
  oled.setTextSize(1);
}

static void showReady() {
  if (!oledOk) return;
  header();
  oled.setCursor(0, 21);
  oled.print("CPU "); oled.print(ESP.getCpuFreqMHz()); oled.print("MHz");
  oled.setCursor(0, 31);
  oled.print(clockOk ? "READY - SEND t" : "CLOCK ERROR");
  oled.setCursor(0, 41);
  oled.print("MATRIX 8x8 / 16x16");
  oled.setCursor(0, 51);
  oled.print("SERIAL: 115200");
  oled.display();
}

static void showProgress(int n, uint32_t done, uint32_t errors) {
  if (!oledOk) return;
  header();
  oled.setCursor(0, 21);
  oled.print("MATRIX "); oled.print(n); oled.print("x"); oled.print(n);
  oled.setCursor(0, 31);
  oled.print("REPEAT "); oled.print(done); oled.print("/"); oled.print(REPEATS);
  oled.setCursor(0, 41);
  oled.print("ERR "); oled.print(errors);
  oled.drawRect(0, 52, 128, 10, SSD1306_WHITE);
  const int width = int(done * 124u / REPEATS);
  if (width) oled.fillRect(2, 54, width, 6, SSD1306_WHITE);
  oled.display();
}

static void showResults(const Result &r8, const Result &r16, bool pass, bool aborted) {
  if (!oledOk) return;
  header();
  oled.setCursor(0, 21);
  if (pass) {
    // Rounded average time per multiply, in us; OPT includes fresh B transpose.
    oled.print("BASE/OPT us");
    oled.setCursor(0, 31);
    oled.print("8: "); oled.print((r8.baseUs + r8.runs / 2) / r8.runs);
    oled.print("/"); oled.print((r8.transposeUs + r8.prepUs + r8.runs / 2) / r8.runs);
    oled.setCursor(0, 41);
    oled.print("16: "); oled.print((r16.baseUs + r16.runs / 2) / r16.runs);
    oled.print("/"); oled.print((r16.transposeUs + r16.prepUs + r16.runs / 2) / r16.runs);
  } else {
    oled.print(aborted ? "ABORT" : "FAIL");
    oled.setCursor(0, 31);
    oled.print("CHECK SERIAL LOG");
    oled.setCursor(0, 41);
    oled.print("ERR "); oled.print(r8.errors + r16.errors);
  }
  oled.setCursor(0, 51);
  oled.print(pass ? "PASS E:0" : "RATE N/A");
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

// Same signed INT8 input, INT32 dot output and exactly n^3 MACs in both paths.
// n <= 16: maximum magnitude 262144, so signed INT32 is safe.
__attribute__((noinline))
static void baseMatmul(const int8_t *left, const int8_t *right,
                       int32_t *dest, int n) {
  for (int i = 0; i < n; ++i) {
    for (int j = 0; j < n; ++j) {
      int32_t acc = 0;
      for (int k = 0; k < n; ++k)
        acc += int32_t(left[i*n+k]) * int32_t(right[k*n+j]);
      dest[i*n+j] = acc;
    }
  }
}

__attribute__((noinline))
static void transposeB(const int8_t *src, int8_t *dest, int n) {
  for (int i = 0; i < n; ++i)
    for (int j = 0; j < n; ++j)
      dest[j*n+i] = src[i*n+j];
}

__attribute__((noinline))
static void transposeMatmul(const int8_t *left, const int8_t *rightT,
                            int32_t *dest, int n) {
  for (int i = 0; i < n; ++i) {
    for (int j = 0; j < n; ++j) {
      int32_t acc = 0;
      for (int k = 0; k < n; ++k)
        acc += int32_t(left[i*n+k]) * int32_t(rightT[j*n+k]);
      dest[i*n+j] = acc;
    }
  }
}

static void referenceMatmul(const int8_t *left, const int8_t *right,
                            int32_t *dest, int n) {
  // Independent loop ordering with INT64 intermediates.
  int64_t sum[MAX_N * MAX_N] = {};
  for (int k = 0; k < n; ++k)
    for (int i = 0; i < n; ++i)
      for (int j = 0; j < n; ++j)
        sum[i*n+j] += int64_t(left[i*n+k]) * int64_t(right[k*n+j]);
  for (int t = 0; t < n*n; ++t) dest[t] = int32_t(sum[t]);
}

static uint32_t compareOutput(const int32_t *got, const int32_t *ref, int n) {
  uint32_t errors = 0;
  for (int i = 0; i < n*n; ++i) if (got[i] != ref[i]) ++errors;
  return errors;
}

static void makeInputs(int n, int repeat) {
  // Same deterministic fixture for both kernels, changed across repeats.
  // Repeats 0/1 include known all-zero and signed-extreme cases.
  uint32_t state = 0x4f524947u ^ uint32_t(n * 257 + repeat);
  for (int i = 0; i < n*n; ++i) {
    state = state * 1664525u + 1013904223u;
    a[i] = int8_t(int(state >> 24) - 128);
    state = state * 1664525u + 1013904223u;
    b[i] = int8_t(int(state >> 24) - 128);
    if (repeat == 0) a[i] = 0;
    if (repeat == 1) { a[i] = -128; b[i] = (i % 2) ? 127 : -128; }
  }
}

static uint32_t timedBase(Result &r, int n) {
  // Compiler memory barriers keep input/output accesses within the timed calls.
  const uint32_t t0 = micros();
  asm volatile("" ::: "memory");
  baseMatmul(a, b, out, n);
  asm volatile("" ::: "memory");
  r.baseUs += uint32_t(micros() - t0);
  return compareOutput(out, expected, n);
}

static uint32_t timedTranspose(Result &r, int n) {
  const uint32_t t0 = micros();
  asm volatile("" ::: "memory");
  transposeB(b, bt, n);
  asm volatile("" ::: "memory");
  const uint32_t t1 = micros();
  transposeMatmul(a, bt, out, n);
  asm volatile("" ::: "memory");
  r.transposeUs += uint32_t(micros() - t1);
  r.prepUs += uint32_t(t1 - t0);
  return compareOutput(out, expected, n);
}

static Result runSize(int n, uint32_t start) {
  Result r = {};
  showProgress(n, 0, 0);
  uint32_t lastShow = millis();

  for (int rep = 0; rep < REPEATS; ++rep) {
    if (abortNow(start)) return r;
    makeInputs(n, rep);
    referenceMatmul(a, b, expected, n);

    // Alternate order to reduce systematic cache/order bias.
    if ((rep & 1) == 0) {
      r.errors += timedBase(r, n);
      r.errors += timedTranspose(r, n);
    } else {
      r.errors += timedTranspose(r, n);
      r.errors += timedBase(r, n);
    }
    ++r.runs;
    if (r.errors) return r;
    if (uint32_t(millis() - lastShow) >= 250u) {
      showProgress(n, r.runs, r.errors);
      lastShow = millis();
    }
    delay(1);
  }
  r.complete = true;
  return r;
}

static bool validResult(const Result &r) {
  return r.complete && r.runs == REPEATS && r.errors == 0 &&
         r.baseUs > 0 && r.transposeUs > 0;
}

static void report(int n, const Result &r, bool allowRates) {
  const uint32_t macs = uint32_t(n*n*n) * r.runs;
  Serial.printf("N=%d REPEATS=%u MACS_PER_METHOD=%u ERRORS=%u COMPLETE=%d\n",
      n, unsigned(r.runs), unsigned(macs), unsigned(r.errors), int(r.complete));
  Serial.printf("BASE_US=%u TRANSPOSE_KERNEL_US=%u PREP_US=%u\n",
      unsigned(r.baseUs), unsigned(r.transposeUs), unsigned(r.prepUs));
  if (!allowRates || !validResult(r)) {
    Serial.println("RATES=N/A"); return;
  }
  // Aggregated durations, rates in MAC/s and ratios (base time / alternative time).
  const uint64_t total = uint64_t(r.transposeUs) + r.prepUs;
  const uint64_t work = uint64_t(macs) * 1000000ULL;
  Serial.printf("BASE_MAC_PER_SEC=%llu TRANSPOSE_MAC_PER_SEC=%llu OPT_TOTAL_MAC_PER_SEC=%llu\n",
      (unsigned long long)(work / r.baseUs),
      (unsigned long long)(work / r.transposeUs),
      (unsigned long long)(work / total));
  Serial.printf("KERNEL_SPEEDUP=%.3f WITH_PREP_SPEEDUP=%.3f\n",
      double(r.baseUs) / r.transposeUs, double(r.baseUs) / double(total));
}

static void info() {
  Serial.println("\nORIGIN ESP32 v0.3");
  Serial.printf("CHIP=%s CORES=%u CPU_MHZ=%u FREE_HEAP=%u CLOCK_OK=%d\n",
    ESP.getChipModel(), unsigned(ESP.getChipCores()), unsigned(ESP.getCpuFreqMHz()),
    unsigned(ESP.getFreeHeap()), int(clockOk));
  Serial.printf("OLED_OK=%d OLED_ADDR=0x%02X\n", int(oledOk), unsigned(oledAddr));
  Serial.println("i=info, t=one matrix test, s=stop, cooldown=5s");
}

static void runTest() {
  if (!clockOk || ESP.getCpuFreqMHz() != 80) {
    Serial.println("TEST REFUSED: expected 80 MHz"); return;
  }
  if (hasRun && uint32_t(millis() - lastEnd) < COOLDOWN_MS) {
    Serial.println("COOLDOWN: retry after 5 seconds"); return;
  }
  const uint32_t start = millis();
  Result r8 = runSize(8, start);
  // Stop requests may have been consumed by runSize; incomplete/no errors means abort.
  bool aborted = (!r8.complete && r8.errors == 0) || abortNow(start);
  Result r16 = {};
  if (!aborted && validResult(r8)) {
    r16 = runSize(16, start);
    aborted = (!r16.complete && r16.errors == 0) || abortNow(start);
  }
  const bool pass = !aborted && validResult(r8) && validResult(r16);
  // Suppress speed claims for a globally aborted run, while keeping raw counts/times.
  report(8, r8, pass);
  report(16, r16, pass);
  Serial.printf("WALL_MS=%u (includes reference, display and yields)\n",
                unsigned(millis() - start));
  Serial.println(aborted ? "ORIGIN MATRIX ABORT" :
                 pass ? "ORIGIN MATRIX PASS" : "ORIGIN MATRIX FAIL");
  showResults(r8, r16, pass, aborted);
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
