// ORIGIN ESP32 v0.4: equal-work single/dual-core INT8 GEMM.
// 80 MHz, manual bounded run, no radio, no continuous stress.
// Timed dual path includes job dispatch and joining, not task creation.
// Both cores call the SAME row kernel; no transpose in this experiment.
#include <Arduino.h>
#include <esp32-hal-cpu.h>
#include <Wire.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SSD1306.h>
#include <freertos/FreeRTOS.h>
#include <freertos/task.h>
#include <freertos/queue.h>

static constexpr int MAX_N = 32;
static constexpr int REPEATS = 16;
static constexpr uint32_t DEADLINE_MS = 5000;
static constexpr uint32_t COOLDOWN_MS = 5000;
static constexpr int32_t POISON = 0x13572468; // outside valid INT8 dot-product range
static int8_t a[MAX_N*MAX_N], b[MAX_N*MAX_N];
static int32_t out[MAX_N*MAX_N], expected[MAX_N*MAX_N];
static Adafruit_SSD1306 oled(128,64,&Wire,-1);
static bool oledOk=false, clockOk=false, workerOk=false, fault=false, hasRun=false;
static uint8_t oledAddr=0;
static int mainCore=-1, workerCore=-1;
static uint32_t lastEnd=0, seq=0;
static QueueHandle_t jobs=nullptr, done=nullptr;

struct Job { int n, beginRow, endRow; uint32_t id; };
struct Done { uint32_t id; int core, rows; uint32_t us; };
struct Result {
  uint32_t runs, singleUs, dualUs, localUs, workerUs, errors;
  bool complete, aborted;
};

// Explicit prototypes keep Arduino's generated prototypes from preceding structs.
static Result runSize(int n, uint32_t start);
static void report(int n, const Result &r, bool allowRates);
static void showResults(const Result (&r)[3], bool pass);
static bool validResult(const Result &r);

static void initOled() {
  if (!Wire.begin(21,22,100000)) return;
  const uint8_t addresses[]={0x3C,0x3D};
  for (uint8_t address:addresses) {
    Wire.beginTransmission(address);
    if (Wire.endTransmission()==0) {
      oledAddr=address;
      oledOk=oled.begin(SSD1306_SWITCHCAPVCC,address,true,false);
      break;
    }
  }
}

static void header() {
  oled.clearDisplay(); oled.setTextColor(SSD1306_WHITE); oled.setTextWrap(false);
  oled.setTextSize(2); oled.setCursor(0,0); oled.print("ORIGIN 0.4");
  oled.drawFastHLine(0,17,128,SSD1306_WHITE); oled.setTextSize(1);
}

static void showReady() {
  if (!oledOk) return;
  header(); oled.setCursor(0,21); oled.print("1 CORE / 2 CORES");
  oled.setCursor(0,31); oled.print(clockOk && workerOk ? "READY - SEND t" : "SETUP FAIL");
  oled.setCursor(0,41); oled.print("8 / 16 / 32 MATRIX");
  oled.setCursor(0,51); oled.print("80MHz  SERIAL115200"); oled.display();
}

static void showResults(const Result (&r)[3], bool pass) {
  if (!oledOk) return;
  header();
  oled.setCursor(0,20);
  oled.print(pass ? "1C/2C avg us" : "FAIL/ABORT");
  if (pass) {
    const int sizes[]={8,16,32};
    for (int i=0;i<3;++i) {
      oled.setCursor(0,29+i*9);
      oled.print(sizes[i]); oled.print(":");
      oled.print((r[i].singleUs+r[i].runs/2)/r[i].runs); oled.print("/");
      oled.print((r[i].dualUs+r[i].runs/2)/r[i].runs);
    }
  } else {
    oled.setCursor(0,33); oled.print("CHECK SERIAL LOG");
    oled.setCursor(0,44); oled.print(fault ? "RESET REQUIRED" : "RETRY AFTER 5s");
  }
  oled.setCursor(0,56); oled.print(pass ? "PASS E:0" : "RATE N/A");
  oled.display();
}

// Both paths execute this exact kernel. Each output row is written by one core.
// n <= 32: maximum |sum| is 32*16384=524288, safe in int32_t.
__attribute__((noinline))
static void rowsMatmul(const int8_t *left, const int8_t *right,
                       int32_t *dest, int n, int beginRow, int endRow) {
  for (int i=beginRow;i<endRow;++i) {
    for (int j=0;j<n;++j) {
      int32_t acc=0;
      for (int k=0;k<n;++k)
        acc+=int32_t(left[i*n+k])*int32_t(right[k*n+j]);
      dest[i*n+j]=acc;
    }
  }
}

// Independent k-major accumulation in int64_t, one reference row at a time.
static void referenceMatmul(const int8_t *left, const int8_t *right,
                            int32_t *dest, int n) {
  for (int i=0;i<n;++i) {
    int64_t acc[MAX_N]={};
    for (int k=0;k<n;++k)
      for (int j=0;j<n;++j)
        acc[j]+=int64_t(left[i*n+k])*int64_t(right[k*n+j]);
    for (int j=0;j<n;++j) dest[i*n+j]=int32_t(acc[j]);
  }
}

static void makeInputs(int n, int rep) {
  uint32_t state=0x4f524947u ^ uint32_t(n*257+rep);
  for (int i=0;i<n*n;++i) {
    state=state*1664525u+1013904223u; a[i]=int8_t(int(state>>24)-128);
    state=state*1664525u+1013904223u; b[i]=int8_t(int(state>>24)-128);
    if (rep==0) a[i]=0;
    if (rep==1) { a[i]=-128; b[i]=(i%2)?127:-128; }
    if (rep==2) { a[i]=-128; b[i]=-128; }
  }
}

static void poisonOutput() {
  for (int i=0;i<MAX_N*MAX_N;++i) out[i]=POISON;
}

static uint32_t compareOutput(int n) {
  uint32_t errors=0;
  for (int i=0;i<n*n;++i) if (out[i]!=expected[i]) ++errors;
  for (int i=n*n;i<MAX_N*MAX_N;++i) if (out[i]!=POISON) ++errors;
  return errors;
}

// Worker sleeps when idle. Jobs/completions pass through RTOS queues;
// completion is received before main can change inputs or read worker rows.
static void workerTask(void *) {
  for (;;) {
    Job job={};
    if (xQueueReceive(jobs,&job,portMAX_DELAY)!=pdTRUE) continue;
    const int core=xPortGetCoreID();
    const bool valid=job.n>=1 && job.n<=MAX_N && job.beginRow>=0 &&
                     job.endRow<=job.n && job.beginRow<job.endRow;
    const uint32_t t0=micros();
    asm volatile("" ::: "memory");
    if (valid) rowsMatmul(a,b,out,job.n,job.beginRow,job.endRow);
    asm volatile("" ::: "memory");
    Done result={job.id,core,valid?job.endRow-job.beginRow:0,uint32_t(micros()-t0)};
    (void)xQueueSend(done,&result,0);
  }
}

static bool initWorker() {
  if (ESP.getChipCores()!=2) return false;
  mainCore=xPortGetCoreID();
  if (mainCore!=0 && mainCore!=1) return false;
  workerCore=1-mainCore;
  jobs=xQueueCreate(1,sizeof(Job));
  done=xQueueCreate(1,sizeof(Done));
  if (!jobs || !done) {
    if (jobs) vQueueDelete(jobs);
    if (done) vQueueDelete(done);
    jobs=done=nullptr; return false;
  }
  if (xTaskCreatePinnedToCore(workerTask,"origin_rows",4096,nullptr,1,nullptr,workerCore)!=pdPASS) {
    vQueueDelete(jobs); vQueueDelete(done); jobs=done=nullptr; return false;
  }
  return true;
}

static bool stopRequested() {
  bool stop=false;
  for (int i=0;i<64 && Serial.available();++i) {
    const int c=Serial.read();
    if (c=='s'||c=='S') stop=true;
  }
  return stop;
}

static bool abortNow(uint32_t start) {
  return stopRequested() || uint32_t(millis()-start)>=DEADLINE_MS ||
         ESP.getCpuFreqMHz()!=80 || xPortGetCoreID()!=mainCore;
}

static bool singleRun(int n, Result &r) {
  poisonOutput();
  const uint32_t t0=micros();
  asm volatile("" ::: "memory");
  rowsMatmul(a,b,out,n,0,n);
  asm volatile("" ::: "memory");
  r.singleUs+=uint32_t(micros()-t0);
  if (xPortGetCoreID()!=mainCore) { r.aborted=true; return false; }
  r.errors+=compareOutput(n);
  return r.errors==0;
}

static bool dualRun(int n, Result &r) {
  poisonOutput();
  const int split=n/2;
  const Job job={n,0,split,++seq};
  const uint32_t t0=micros();
  // Include queue dispatch and join in the wall-time measurement.
  asm volatile("" ::: "memory");
  if (xQueueSend(jobs,&job,0)!=pdTRUE) {
    fault=true; Serial.println("DISPATCH FAIL - RESET REQUIRED"); return false;
  }
  const uint32_t t1=micros();
  rowsMatmul(a,b,out,n,split,n);
  asm volatile("" ::: "memory");
  const uint32_t t2=micros();
  Done result={};
  if (xQueueReceive(done,&result,pdMS_TO_TICKS(250))!=pdTRUE) {
    // No reuse of shared buffers or further jobs until board reset.
    fault=true; Serial.println("WORKER TIMEOUT - RESET REQUIRED"); return false;
  }
  asm volatile("" ::: "memory");
  r.dualUs+=uint32_t(micros()-t0);
  if (result.id!=job.id || result.core!=workerCore ||
      result.rows!=split || xPortGetCoreID()!=mainCore) {
    fault=true; Serial.println("WORKER ID/CORE/ROWS FAIL - RESET REQUIRED"); return false;
  }
  r.localUs+=uint32_t(t2-t1);
  r.workerUs+=result.us;
  r.errors+=compareOutput(n);
  return r.errors==0;
}

static Result runSize(int n, uint32_t start) {
  Result r={};
  for (int rep=0;rep<REPEATS;++rep) {
    if (abortNow(start)) { r.aborted=true; return r; }
    makeInputs(n,rep);
    referenceMatmul(a,b,expected,n);
    // Alternate order on identical inputs to reduce systematic order bias.
    const bool ok=(rep%2==0)?(singleRun(n,r)&&dualRun(n,r)):
                             (dualRun(n,r)&&singleRun(n,r));
    if (!ok) return r;
    ++r.runs;
    if (abortNow(start)) { r.aborted=true; return r; }
    delay(1); // let idle/system tasks run between bounded fixtures
  }
  r.complete=true; return r;
}

static bool validResult(const Result &r) {
  return r.complete && r.runs==REPEATS && r.errors==0 && !r.aborted &&
         r.singleUs>0 && r.dualUs>0;
}

static void report(int n, const Result &r, bool allowRates) {
  const uint32_t macs=uint32_t(n*n*n)*r.runs;
  Serial.printf("N=%d REPEATS=%u MACS_PER_METHOD=%u ERRORS=%u COMPLETE=%d\n",
      n,unsigned(r.runs),unsigned(macs),unsigned(r.errors),int(r.complete));
  Serial.printf("SINGLE_US=%u DUAL_US=%u LOCAL_KERNEL_US=%u WORKER_KERNEL_US=%u\n",
      unsigned(r.singleUs),unsigned(r.dualUs),unsigned(r.localUs),unsigned(r.workerUs));
  if (!allowRates || !validResult(r)) { Serial.println("RATES=N/A"); return; }
  const uint64_t work=uint64_t(macs)*1000000ULL;
  Serial.printf("SINGLE_MAC_PER_SEC=%llu DUAL_MAC_PER_SEC=%llu SPEEDUP=%.3f\n",
      (unsigned long long)(work/r.singleUs),(unsigned long long)(work/r.dualUs),
      double(r.singleUs)/r.dualUs);
}

static void info() {
  Serial.println("\nORIGIN ESP32 v0.4");
  Serial.printf("CHIP=%s CORES=%u CPU_MHZ=%u FREE_HEAP=%u CLOCK_OK=%d\n",
    ESP.getChipModel(),unsigned(ESP.getChipCores()),unsigned(ESP.getCpuFreqMHz()),
    unsigned(ESP.getFreeHeap()),int(clockOk));
  Serial.printf("MAIN_CORE=%d WORKER_CORE=%d WORKER_OK=%d FAULT=%d OLED_OK=%d OLED_ADDR=0x%02X\n",
    mainCore,workerCore,int(workerOk),int(fault),int(oledOk),unsigned(oledAddr));
  Serial.println("i=info, t=one 1C/2C comparison, s=stop, cooldown=5s");
}

static void runTest() {
  if (!clockOk || ESP.getCpuFreqMHz()!=80 || !workerOk || fault ||
      xPortGetCoreID()!=mainCore) {
    Serial.println("TEST REFUSED: need 80 MHz and two healthy cores"); return;
  }
  if (hasRun && uint32_t(millis()-lastEnd)<COOLDOWN_MS) {
    Serial.println("COOLDOWN: retry after 5 seconds"); return;
  }
  const uint32_t start=millis();
  const int sizes[]={8,16,32};
  Result r[3]={};
  bool pass=true, aborted=false;
  for (int i=0;i<3;++i) {
    r[i]=runSize(sizes[i],start);
    if (!validResult(r[i])) { pass=false; aborted=r[i].aborted; break; }
  }
  if (pass && abortNow(start)) { pass=false; aborted=true; }
  for (int i=0;i<3;++i) report(sizes[i],r[i],pass);
  Serial.printf("WALL_MS=%u MAIN_CORE=%d WORKER_CORE=%d FAULT=%d\n",
      unsigned(millis()-start),mainCore,workerCore,int(fault));
  Serial.println(pass?"ORIGIN DUAL PASS":aborted?"ORIGIN DUAL ABORT":"ORIGIN DUAL FAIL");
  showResults(r,pass); lastEnd=millis(); hasRun=true;
}

void setup() {
  clockOk=setCpuFrequencyMhz(80) && ESP.getCpuFreqMHz()==80;
  Serial.begin(115200); delay(300); initOled();
  if (clockOk) workerOk=initWorker();
  info(); showReady();
}

void loop() {
  if (Serial.available()) {
    const int c=Serial.read();
    if (c=='i'||c=='I') info();
    if (c=='t'||c=='T') runTest();
  }
  delay(10);
}
