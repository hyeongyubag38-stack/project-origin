// ORIGIN ESP32 v0.5: calibration and independent adaptive INT8 GEMM validation.
// 80 MHz, manual bounded run, no radio, no continuous stress.
// Timed AUTO includes policy lookup; dual includes dispatch/join, not task creation.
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
static constexpr int REPEATS = 8;
static constexpr int SIZES[]={8,10,12,14,16,20,24,28,32};
static constexpr int SIZE_COUNT=sizeof(SIZES)/sizeof(SIZES[0]);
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
enum Mode { ONE, TWO, AUTO };
struct Sample { uint32_t runs, us, errors; };
struct Result {
  Sample cal1,cal2,val1,val2,valAuto;
  uint32_t wins,autoDual;
  bool useDual,complete,aborted;
};
static bool choosePolicy(uint32_t one,uint32_t two,uint32_t wins);
static bool selectDual(int n,const bool *policy);
static bool trial(int n,Mode mode,const bool *policy,Sample &s,uint32_t *autoDual);
static Result runSize(int index,bool *policy,uint32_t start);
static bool validResult(const Result &r);
static void report(int n,const Result &r,bool pass);
static void showResults(const Result (&r)[SIZE_COUNT],bool pass);
static void reportSample(const char *name,const Sample &s,uint32_t macs,bool pass);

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
  oled.setTextSize(2); oled.setCursor(0,0); oled.print("ORIGIN 0.5");
  oled.drawFastHLine(0,17,128,SSD1306_WHITE); oled.setTextSize(1);
}

static void showReady() {
  if (!oledOk) return;
  header(); oled.setCursor(0,21); oled.print("ADAPTIVE 1C / 2C");
  oled.setCursor(0,31); oled.print(clockOk && workerOk ? "READY - SEND t" : "SETUP FAIL");
  oled.setCursor(0,41); oled.print("9 SIZES: 8..32");
  oled.setCursor(0,51); oled.print("80MHz SERIAL115200"); oled.display();
}
static void showResults(const Result (&r)[SIZE_COUNT],bool pass) {
  if (!oledOk) return;
  header();
  if (pass) {
    uint32_t one=0,two=0,automatic=0,dual=0;
    for(int i=0;i<SIZE_COUNT;++i) {
      one+=r[i].val1.us; two+=r[i].val2.us; automatic+=r[i].valAuto.us;
      dual+=r[i].useDual?1:0;
    }
    oled.setCursor(0,21); oled.print("AUTO 2C SIZES:");
    oled.print(dual); oled.print("/"); oled.print(SIZE_COUNT);
    oled.setCursor(0,31); oled.print("1C/2C/AUTO ms");
    oled.setCursor(0,40); oled.print((one+500)/1000); oled.print("/");
    oled.print((two+500)/1000); oled.print("/"); oled.print((automatic+500)/1000);
    oled.setCursor(0,53); oled.print("PASS E:0");
  } else {
    oled.setCursor(0,21); oled.print("FAIL/ABORT");
    oled.setCursor(0,33); oled.print("CHECK SERIAL LOG");
    oled.setCursor(0,44); oled.print(fault?"RESET REQUIRED":"RETRY AFTER 5s");
  }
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

// Conservative policy: at least 5% lower aggregate latency and 6/8 wins.
// Exact measured sizes only; unmeasured size falls back to one core.
static bool choosePolicy(uint32_t one,uint32_t two,uint32_t wins) {
  return one>0 && two>0 && wins>=6 && uint64_t(two)*100<=uint64_t(one)*95;
}
static bool selectDual(int n,const bool *policy) {
  if (!policy) return false;
  for(int i=0;i<SIZE_COUNT;++i) if(SIZES[i]==n) return policy[i];
  return false;
}

// Same measurement boundary for all three modes, including AUTO lookup.
static bool trial(int n,Mode mode,const bool *policy,Sample &s,uint32_t *autoDual) {
  poisonOutput();
  const uint32_t t0=micros();
  asm volatile("" ::: "memory");
  const bool dual=(mode==TWO)||(mode==AUTO&&selectDual(n,policy));
  if(!dual) {
    rowsMatmul(a,b,out,n,0,n);
    asm volatile("" ::: "memory");
    s.us+=uint32_t(micros()-t0);
    if(xPortGetCoreID()!=mainCore) { fault=true; return false; }
  } else {
    const int split=n/2;
    const Job job={n,0,split,++seq};
    if(xQueueSend(jobs,&job,0)!=pdTRUE) {
      fault=true; Serial.println("DISPATCH FAIL - RESET REQUIRED"); return false;
    }
    rowsMatmul(a,b,out,n,split,n);
    Done result={};
    if(xQueueReceive(done,&result,pdMS_TO_TICKS(250))!=pdTRUE) {
      fault=true; Serial.println("WORKER TIMEOUT - RESET REQUIRED"); return false;
    }
    asm volatile("" ::: "memory");
    s.us+=uint32_t(micros()-t0);
    if(result.id!=job.id||result.core!=workerCore||result.rows!=split||xPortGetCoreID()!=mainCore) {
      fault=true; Serial.println("WORKER ID/CORE/ROWS FAIL - RESET REQUIRED"); return false;
    }
    if(mode==AUTO&&autoDual) ++*autoDual;
  }
  s.errors+=compareOutput(n);
  if(s.errors) return false;
  ++s.runs;
  return true;
}

static Result runSize(int index,bool *policy,uint32_t start) {
  Result r={};
  int n=SIZES[index];
  // Paired calibration on identical inputs, alternate order.
  for(int rep=0;rep<REPEATS;++rep) {
    if(abortNow(start)) { r.aborted=true; return r; }
    makeInputs(n,rep); referenceMatmul(a,b,expected,n);
    uint32_t old1=r.cal1.us,old2=r.cal2.us;
    bool ok=(rep%2==0)?
      (trial(n,ONE,policy,r.cal1,nullptr)&&trial(n,TWO,policy,r.cal2,nullptr)):
      (trial(n,TWO,policy,r.cal2,nullptr)&&trial(n,ONE,policy,r.cal1,nullptr));
    if(!ok) return r;
    if(r.cal2.us-old2<r.cal1.us-old1) ++r.wins;
    if(abortNow(start)) { r.aborted=true; return r; }
    delay(1);
  }
  r.useDual=choosePolicy(r.cal1.us,r.cal2.us,r.wins);
  policy[index]=r.useDual;
  // Distinct fixture seeds, actual AUTO execution; rotate execution order.
  const Mode order[8][3]={{ONE,TWO,AUTO},{ONE,AUTO,TWO},{TWO,ONE,AUTO},
    {TWO,AUTO,ONE},{AUTO,ONE,TWO},{AUTO,TWO,ONE},{ONE,TWO,AUTO},{TWO,AUTO,ONE}};
  for(int rep=0;rep<REPEATS;++rep) {
    if(abortNow(start)) { r.aborted=true; return r; }
    makeInputs(n,REPEATS+rep); referenceMatmul(a,b,expected,n);
    for(Mode mode:order[rep%8]) {
      Sample &s=mode==ONE?r.val1:mode==TWO?r.val2:r.valAuto;
      if(!trial(n,mode,policy,s,&r.autoDual)) return r;
      if(abortNow(start)) { r.aborted=true; return r; }
    }
    delay(1);
  }
  r.complete=true; return r;
}
static bool validResult(const Result &r) {
  return r.complete&&!r.aborted &&
    r.cal1.runs==REPEATS&&r.cal2.runs==REPEATS&&r.val1.runs==REPEATS&&
    r.val2.runs==REPEATS&&r.valAuto.runs==REPEATS&&
    r.cal1.us&&r.cal2.us&&r.val1.us&&r.val2.us&&r.valAuto.us&&
    !r.cal1.errors&&!r.cal2.errors&&!r.val1.errors&&!r.val2.errors&&!r.valAuto.errors&&
    r.autoDual==(r.useDual?REPEATS:0);
}
static void reportSample(const char *name,const Sample &s,uint32_t macs,bool pass) {
  if(pass&&s.us)
    Serial.printf("%s_US=%u %s_MAC_PER_SEC=%llu %s_RUNS=%u %s_ERRORS=%u\n",
      name,unsigned(s.us),name,(unsigned long long)(uint64_t(macs)*1000000ULL/s.us),
      name,unsigned(s.runs),name,unsigned(s.errors));
  else Serial.printf("%s_US=%u %s_RUNS=%u %s_ERRORS=%u RATES=N/A\n",
      name,unsigned(s.us),name,unsigned(s.runs),name,unsigned(s.errors));
}
static void report(int n,const Result &r,bool pass) {
  const bool ok=pass&&validResult(r);
  Serial.printf("N=%d CAL_REPEATS=%u VAL_REPEATS=%u CAL_1C_US=%u CAL_2C_US=%u DUAL_WINS=%u COMPLETE=%d\n",
    n,unsigned(r.cal1.runs),unsigned(r.val1.runs),unsigned(r.cal1.us),unsigned(r.cal2.us),
    unsigned(r.wins),int(r.complete));
  Serial.printf("CAL_1C_ERRORS=%u CAL_2C_ERRORS=%u\n",unsigned(r.cal1.errors),unsigned(r.cal2.errors));
  if(ok) Serial.printf("POLICY=%s AUTO_DUAL_RUNS=%u\n",r.useDual?"2C":"1C",unsigned(r.autoDual));
  else Serial.println("POLICY=N/A");
  const uint32_t macs=uint32_t(n*n*n)*REPEATS;
  reportSample("SINGLE",r.val1,macs,ok);
  reportSample("DUAL",r.val2,macs,ok);
  reportSample("AUTO",r.valAuto,macs,ok);
  if(ok) Serial.printf("MACS_PER_METHOD=%u DUAL_SPEEDUP=%.3f AUTO_SPEEDUP=%.3f\n",
    unsigned(macs),double(r.val1.us)/r.val2.us,double(r.val1.us)/r.valAuto.us);
}

static void info() {
  Serial.println("\nORIGIN ESP32 v0.5");
  Serial.printf("CHIP=%s CORES=%u CPU_MHZ=%u FREE_HEAP=%u CLOCK_OK=%d\n",
    ESP.getChipModel(),unsigned(ESP.getChipCores()),unsigned(ESP.getCpuFreqMHz()),
    unsigned(ESP.getFreeHeap()),int(clockOk));
  Serial.printf("MAIN_CORE=%d WORKER_CORE=%d WORKER_OK=%d FAULT=%d OLED_OK=%d OLED_ADDR=0x%02X\n",
    mainCore,workerCore,int(workerOk),int(fault),int(oledOk),unsigned(oledAddr));
  Serial.println("i=info, t=calibrate + validate 1C/2C/AUTO, s=stop, cooldown=5s");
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
  Result r[SIZE_COUNT]={};
  bool policy[SIZE_COUNT]={};
  bool pass=true,aborted=false;
  for(int i=0;i<SIZE_COUNT;++i) {
    r[i]=runSize(i,policy,start);
    if(!validResult(r[i])) { pass=false; aborted=r[i].aborted; break; }
  }
  if(pass&&abortNow(start)) { pass=false; aborted=true; }
  const uint32_t testWall=millis()-start;
  for(int i=0;i<SIZE_COUNT;++i) report(SIZES[i],r[i],pass);
  if(pass) {
    uint32_t one=0,two=0,automatic=0,macs=0,dualSizes=0;
    for(int i=0;i<SIZE_COUNT;++i) {
      one+=r[i].val1.us; two+=r[i].val2.us; automatic+=r[i].valAuto.us;
      macs+=uint32_t(SIZES[i]*SIZES[i]*SIZES[i])*REPEATS;
      dualSizes+=r[i].useDual?1:0;
    }
    Serial.printf("TOTAL_MACS_PER_METHOD=%u ONE_US=%u TWO_US=%u AUTO_US=%u AUTO_DUAL_SIZES=%u/%u\n",
      unsigned(macs),unsigned(one),unsigned(two),unsigned(automatic),unsigned(dualSizes),unsigned(SIZE_COUNT));
    Serial.printf("AUTO_VS_1C=%.3f AUTO_VS_2C=%.3f AUTO_MAC_PER_SEC=%llu\n",
      double(one)/automatic,double(two)/automatic,(unsigned long long)(uint64_t(macs)*1000000ULL/automatic));
  }
  Serial.printf("TEST_WALL_MS=%u MAIN_CORE=%d WORKER_CORE=%d FAULT=%d\n",
    unsigned(testWall),mainCore,workerCore,int(fault));
  Serial.println(pass?"ORIGIN ADAPTIVE PASS":aborted?"ORIGIN ADAPTIVE ABORT":"ORIGIN ADAPTIVE FAIL");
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
