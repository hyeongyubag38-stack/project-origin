// ORIGIN ESP32 v0.9: replay coverage and terminal snapshot; v0.8 kernel unchanged.
// Only the verification oracle changes; each matrix input is regenerated and
// every result and poison guard is still checked. 4 rounds x 9 sizes.
// 80 MHz, manual 30-second bounded run, no radio or overclock.
// Timed AUTO includes policy lookup; dual includes dispatch/join, not task creation.
// Both cores call the SAME row kernel; no transpose in this experiment.
#include <Arduino.h>
#include <stdlib.h>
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
static constexpr int FIXTURE_ROUNDS=4;
static constexpr uint32_t DEADLINE_MS = 5000;
static constexpr uint32_t COOLDOWN_MS = 5000;
static constexpr uint32_t STREAM_MS = 30000;
static constexpr uint32_t TELEMETRY_MS = 1000;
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
enum RefMode { FRESH, REPLAY, CACHED };
struct FixtureBank {
  int32_t *data=nullptr;
  size_t offsets[SIZE_COUNT]={};
  size_t bytes=0;
};
static const char *refName(RefMode ref);
struct Sample { uint32_t runs, us, errors; };
struct Profile {
  uint64_t inputUs, referenceUs, cacheUs, poisonUs, policyUs, dispatchUs, localUs,
    joinUs, checkUs, yieldUs, serialUs, oledUs, workerUs;
};
static Profile lastProfile={};
static uint32_t lastProfileWall=0;
static bool profileReady=false;
static Mode lastProfileMode=ONE;
static RefMode lastProfileRef=FRESH;
static uint32_t lastCachePrepUs=0;
static size_t lastCacheBytes=0;
// Every accepted stream attempt has a terminal snapshot, even without valid timing.
static constexpr unsigned FIXTURE_TARGET=SIZE_COUNT*FIXTURE_ROUNDS;
static_assert(FIXTURE_TARGET<=64,"fixture coverage bitset too small");
struct StreamSnapshot {
  bool present=false, timingValid=false, durationComplete=false;
  const char *status="NONE";
  uint32_t runs=0, errors=0, unique=0;
};
static StreamSnapshot lastStream;
static void reportSnapshot();
struct Result {
  Sample cal1,cal2,val1,val2,valAuto;
  uint32_t wins,autoDual;
  bool useDual,complete,aborted;
};
static void freeBank(FixtureBank &bank);
static size_t bankBytes();
static const int32_t *bankRef(const FixtureBank &bank,int index,int fixture);
static bool buildBank(FixtureBank &bank,uint32_t start);
static uint32_t compareOutput(int n,const int32_t *reference=expected);
static bool choosePolicy(uint32_t one,uint32_t two,uint32_t wins);
static bool calibrateSize(int index,bool *policy,uint32_t start,Result &r);
static void runContinuous(Mode mode,RefMode ref=REPLAY);
static const char *modeName(Mode mode);
static void showStream(Mode mode,uint32_t ms,uint64_t wallRate,uint64_t kernelRate,uint32_t errors,const char *state,RefMode ref);
static bool selectDual(int n,const bool *policy);
static bool trial(int n,Mode mode,const bool *policy,Sample &s,uint32_t *autoDual,Profile *prof=nullptr,const int32_t *reference=nullptr);
static uint64_t kernelParts(const Profile &p);
static uint64_t accountedParts(const Profile &p);
static void reportProfile(const Profile &p,uint32_t wallUs);
static void showProfile();
static Result runSize(int index,bool *policy,uint32_t start);
static bool validResult(const Result &r);
static void report(int n,const Result &r,bool pass);
static void showResults(const Result (&r)[SIZE_COUNT],bool pass);
static void reportSample(const char *name,const Sample &s,uint32_t macs,bool pass);

// Keep all custom types/prototypes above the first function definition:
// Arduino IDE inserts synthesized prototypes at that boundary.
static const char *refName(RefMode ref) { return ref==CACHED?"CACHE":ref==REPLAY?"STRICT":"FRESH"; }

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
  oled.setTextSize(2); oled.setCursor(0,0); oled.print("ORIGIN 0.9");
  oled.drawFastHLine(0,17,128,SSD1306_WHITE); oled.setTextSize(1);
}

static void showReady() {
  if (!oledOk) return;
  header(); oled.setCursor(0,21); oled.print("1/2/3: STRICT");
  oled.setCursor(0,31); oled.print(clockOk && workerOk ? "4/5/6: CACHE" : "SETUP FAIL");
  oled.setCursor(0,41); oled.print("1C/2C/AUTO 30s");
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

static uint32_t compareOutput(int n,const int32_t *reference) {
  uint32_t errors=0;
  for (int i=0;i<n*n;++i) if (out[i]!=reference[i]) ++errors;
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
    if (c=='s'||c=='S'||c=='0') stop=true;
  }
  return stop;
}

static bool abortNow(uint32_t start) {
  return stopRequested() || uint32_t(millis()-start)>=DEADLINE_MS ||
         ESP.getCpuFreqMHz()!=80 || xPortGetCoreID()!=mainCore;
}

// Conservative policy: at least 5% lower aggregate latency and 6/8 wins.
// Exact measured sizes only; unmeasured size falls back to one core.
// Cache expected outputs only. Same row kernel and regenerated input on every
// timed trial; cache construction uses the independent int64 reference.
static void freeBank(FixtureBank &bank) {
  free(bank.data);bank.data=nullptr;bank.bytes=0;
}
static size_t bankBytes() {
  size_t elements=0;
  for(int n:SIZES) elements+=size_t(n)*n*FIXTURE_ROUNDS;
  return elements*sizeof(int32_t);
}
static const int32_t *bankRef(const FixtureBank &bank,int index,int fixture) {
  if(!bank.data||index<0||index>=SIZE_COUNT||fixture<0||fixture>=FIXTURE_ROUNDS) return nullptr;
  size_t n=SIZES[index], offset=bank.offsets[index]+size_t(fixture)*n*n;
  if((offset+n*n)*sizeof(int32_t)>bank.bytes) return nullptr;
  return bank.data+offset;
}
static bool buildBank(FixtureBank &bank,uint32_t start) {
  freeBank(bank);
  bank.bytes=bankBytes();
  bank.data=(int32_t *)malloc(bank.bytes);
  if(!bank.data) {bank.bytes=0;return false;}
  size_t offset=0;
  for(int index=0;index<SIZE_COUNT;++index) {
    int n=SIZES[index];bank.offsets[index]=offset;
    for(int f=0;f<FIXTURE_ROUNDS;++f) {
      if(abortNow(start)) {freeBank(bank);return false;}
      makeInputs(n,16+f);referenceMatmul(a,b,bank.data+offset,n);
      offset+=size_t(n)*n;
      delay(1);
    }
  }
  if(offset*sizeof(int32_t)!=bank.bytes||abortNow(start)) {freeBank(bank);return false;}
  return true;
}

static bool choosePolicy(uint32_t one,uint32_t two,uint32_t wins) {
  return one>0 && two>0 && wins>=6 && uint64_t(two)*100<=uint64_t(one)*95;
}
static bool selectDual(int n,const bool *policy) {
  if (!policy) return false;
  for(int i=0;i<SIZE_COUNT;++i) if(SIZES[i]==n) return policy[i];
  return false;
}

// Same measurement boundary for all three modes, including AUTO lookup.
static bool trial(int n,Mode mode,const bool *policy,Sample &s,uint32_t *autoDual,Profile *prof,const int32_t *reference) {
  uint32_t poisonStart=prof?micros():0;
  poisonOutput();
  const uint32_t t0=micros();
  asm volatile("" ::: "memory");
  const bool dual=(mode==TWO)||(mode==AUTO&&selectDual(n,policy));
  const uint32_t afterPolicy=prof?micros():0;
  uint32_t afterDispatch=afterPolicy,afterLocal=0,endKernel=0,workerUs=0;
  if(!dual) {
    rowsMatmul(a,b,out,n,0,n);
    asm volatile("" ::: "memory");
    endKernel=micros();
    afterLocal=endKernel;
    s.us+=uint32_t(endKernel-t0);
    if(xPortGetCoreID()!=mainCore) { fault=true; return false; }
  } else {
    const int split=n/2;
    const Job job={n,0,split,++seq};
    if(xQueueSend(jobs,&job,0)!=pdTRUE) {
      fault=true; Serial.println("DISPATCH FAIL - RESET REQUIRED"); return false;
    }
    if(prof) afterDispatch=micros();
    rowsMatmul(a,b,out,n,split,n);
    if(prof) afterLocal=micros();
    Done result={};
    if(xQueueReceive(done,&result,pdMS_TO_TICKS(250))!=pdTRUE) {
      fault=true; Serial.println("WORKER TIMEOUT - RESET REQUIRED"); return false;
    }
    asm volatile("" ::: "memory");
    endKernel=micros();
    s.us+=uint32_t(endKernel-t0);
    if(result.id!=job.id||result.core!=workerCore||result.rows!=split||xPortGetCoreID()!=mainCore) {
      fault=true; Serial.println("WORKER ID/CORE/ROWS FAIL - RESET REQUIRED"); return false;
    }
    workerUs=result.us;
  }
  s.errors+=compareOutput(n,reference?reference:expected);
  if(s.errors) return false;
  if(dual&&mode==AUTO&&autoDual) ++*autoDual;
  ++s.runs;
  if(prof) {
    const uint32_t endCheck=micros();
    // Exclusive MAIN timeline. Worker compute overlaps this timeline and
    // is a diagnostic only, never part of the additive accounting.
    prof->poisonUs+=uint32_t(t0-poisonStart);
    prof->policyUs+=uint32_t(afterPolicy-t0);
    prof->dispatchUs+=uint32_t(afterDispatch-afterPolicy);
    prof->localUs+=uint32_t(afterLocal-afterDispatch);
    prof->joinUs+=uint32_t(endKernel-afterLocal);
    prof->checkUs+=uint32_t(endCheck-endKernel);
    prof->workerUs+=workerUs;
  }
  return true;
}


static bool calibrateSize(int index,bool *policy,uint32_t start,Result &r) {
  int n=SIZES[index];
  // Paired calibration on identical inputs, alternate order.
  for(int rep=0;rep<REPEATS;++rep) {
    if(abortNow(start)) { r.aborted=true; return false; }
    makeInputs(n,rep); referenceMatmul(a,b,expected,n);
    uint32_t old1=r.cal1.us,old2=r.cal2.us;
    bool ok=(rep%2==0)?
      (trial(n,ONE,policy,r.cal1,nullptr)&&trial(n,TWO,policy,r.cal2,nullptr)):
      (trial(n,TWO,policy,r.cal2,nullptr)&&trial(n,ONE,policy,r.cal1,nullptr));
    if(!ok) return false;
    if(r.cal2.us-old2<r.cal1.us-old1) ++r.wins;
    if(abortNow(start)) { r.aborted=true; return false; }
    delay(1);
  }
  if (!r.cal1.us || !r.cal2.us || r.cal1.runs!=REPEATS || r.cal2.runs!=REPEATS) return false;
  r.useDual=choosePolicy(r.cal1.us,r.cal2.us,r.wins);
  policy[index]=r.useDual;
  return true;
}

static Result runSize(int index,bool *policy,uint32_t start) {
  Result r={};
  int n=SIZES[index];
  if(!calibrateSize(index,policy,start,r)) return r;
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
  Serial.println("\nORIGIN ESP32 v0.9");
  Serial.printf("CHIP=%s CORES=%u CPU_MHZ=%u FREE_HEAP=%u CLOCK_OK=%d\n",
    ESP.getChipModel(),unsigned(ESP.getChipCores()),unsigned(ESP.getCpuFreqMHz()),
    unsigned(ESP.getFreeHeap()),int(clockOk));
  Serial.printf("MAIN_CORE=%d WORKER_CORE=%d WORKER_OK=%d FAULT=%d OLED_OK=%d OLED_ADDR=0x%02X\n",
    mainCore,workerCore,int(workerOk),int(fault),int(oledOk),unsigned(oledAddr));
  Serial.println("1/2/3=STRICT 1C/2C/AUTO, 4/5/6=CACHE 1C/2C/AUTO (30s)");
  Serial.println("f=FRESH AUTO (v0.7-style), s/0=stop");
  Serial.printf("FIXTURE_ROUNDS=%d FIXTURES=%d CACHE_BYTES=%u\n",FIXTURE_ROUNDS,FIXTURE_ROUNDS*SIZE_COUNT,unsigned(bankBytes()));
  Serial.println("i=info, t=short comparison, p=last stream status/profile, cooldown=5s");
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

static const char *modeName(Mode mode) {
  return mode==ONE?"1C":mode==TWO?"2C":"AUTO";
}

// Rates shown during the run are provisional; final error/timeout invalidates
// the benchmark. All completed matrices have been checked against reference.
static void showStream(Mode mode,uint32_t ms,uint64_t wallRate,uint64_t kernelRate,uint32_t errors,const char *state,RefMode ref) {
  if(!oledOk) return;
  header();
  oled.setCursor(0,20); oled.print(modeName(mode)); oled.print(" "); oled.print(refName(ref)); oled.print(" "); oled.print(state);
  oled.setCursor(0,30); oled.print("TIME:"); oled.print(ms/1000); oled.print("/30s");
  oled.setCursor(0,40); oled.print("W:"); oled.print(uint32_t(wallRate/1000)); oled.print(" kMAC/s");
  oled.setCursor(0,48); oled.print("K:"); oled.print(uint32_t(kernelRate/1000)); oled.print(" kMAC/s");
  oled.setCursor(0,56); oled.print("E:"); oled.print(errors);
  oled.display();
}

static uint64_t kernelParts(const Profile &p) {
  return p.policyUs+p.dispatchUs+p.localUs+p.joinUs;
}
static uint64_t accountedParts(const Profile &p) {
  return kernelParts(p)+p.inputUs+p.referenceUs+p.cacheUs+p.poisonUs+p.checkUs+
    p.yieldUs+p.serialUs+p.oledUs;
}
static void reportProfile(const Profile &p,uint32_t wallUs) {
  const uint64_t accounted=accountedParts(p);
  if(!wallUs||accounted>wallUs) { Serial.println("PROFILE=N/A"); return; }
  Serial.printf("PROFILE_WALL_US=%u ACCOUNTED_US=%llu UNATTRIBUTED_US=%llu\n",
    unsigned(wallUs),(unsigned long long)accounted,(unsigned long long)(wallUs-accounted));
  Serial.printf("INPUT_US=%llu REFERENCE_US=%llu CACHE_LOOKUP_US=%llu POISON_US=%llu CHECK_US=%llu\n",
    (unsigned long long)p.inputUs,(unsigned long long)p.referenceUs,(unsigned long long)p.cacheUs,
    (unsigned long long)p.poisonUs,(unsigned long long)p.checkUs);
  Serial.printf("POLICY_US=%llu DISPATCH_US=%llu MAIN_KERNEL_US=%llu JOIN_US=%llu\n",
    (unsigned long long)p.policyUs,(unsigned long long)p.dispatchUs,
    (unsigned long long)p.localUs,(unsigned long long)p.joinUs);
  Serial.printf("YIELD_US=%llu SERIAL_US=%llu OLED_US=%llu PROFILE_KERNEL_US=%llu\n",
    (unsigned long long)p.yieldUs,(unsigned long long)p.serialUs,
    (unsigned long long)p.oledUs,(unsigned long long)kernelParts(p));
  Serial.printf("WORKER_OVERLAPPED_US=%llu (NOT ADDITIVE)\n",(unsigned long long)p.workerUs);
  Serial.println("PROFILE_ACCOUNTING=OK");
}
static void reportSnapshot() {
  if(!lastStream.present) { Serial.println("NO STREAM SNAPSHOT"); return; }
  const bool finite=lastProfileRef!=FRESH;
  Serial.printf("STREAM_STATUS=%s MODE=%s REF=%s RUNS=%u ERRORS=%u DURATION_COMPLETE=%d TIMING_VALID=%d\n",
    lastStream.status,modeName(lastProfileMode),refName(lastProfileRef),unsigned(lastStream.runs),unsigned(lastStream.errors),
    int(lastStream.durationComplete),int(lastStream.timingValid));
  if(finite) Serial.printf("FIXTURE_UNIQUE=%u FIXTURE_TARGET=%u COVERAGE_COMPLETE=%d\n",
    unsigned(lastStream.unique),FIXTURE_TARGET,int(lastStream.unique==FIXTURE_TARGET));
  else Serial.println("FIXTURE_UNIQUE=N/A FIXTURE_TARGET=N/A COVERAGE_COMPLETE=N/A");
}
static void showProfile() {
  reportSnapshot();
  if(!profileReady||!lastProfileWall) { Serial.println("NO VALID STREAM PROFILE"); return; }
  Serial.printf("PROFILE_MODE=%s REF=%s CACHE_PREP_US=%u CACHE_BYTES=%u\n",modeName(lastProfileMode),refName(lastProfileRef),unsigned(lastCachePrepUs),unsigned(lastCacheBytes));
  reportProfile(lastProfile,lastProfileWall);
  if(!oledOk) return;
  header();
  uint64_t k=kernelParts(lastProfile);
  uint64_t ref=lastProfile.referenceUs,in=lastProfile.inputUs;
  uint64_t other=lastProfileWall-k-ref-in;
  oled.setCursor(0,20); oled.print(modeName(lastProfileMode)); oled.print(" "); oled.print(refName(lastProfileRef)); oled.print(" "); oled.print(lastStream.status);
  oled.setCursor(0,30); oled.print("REF:"); oled.print(uint32_t(ref*100/lastProfileWall));
  oled.print("  K:"); oled.print(uint32_t(k*100/lastProfileWall));
  oled.setCursor(0,40); oled.print("INPUT:"); oled.print(uint32_t(in*100/lastProfileWall));
  oled.setCursor(0,50); oled.print("OTHER:"); oled.print(uint32_t(other*100/lastProfileWall));
  oled.display();
}

static void runContinuous(Mode mode,RefMode ref) {
  if(!clockOk||ESP.getCpuFreqMHz()!=80||!workerOk||fault||xPortGetCoreID()!=mainCore) {
    Serial.println("TEST REFUSED: need 80 MHz and two healthy cores"); return;
  }
  if(hasRun&&uint32_t(millis()-lastEnd)<COOLDOWN_MS) {
    Serial.println("COOLDOWN: retry after 5 seconds"); return;
  }
  profileReady=false; lastProfileWall=0; lastCachePrepUs=0; lastCacheBytes=0;
  lastStream=StreamSnapshot{}; lastStream.present=true;
  lastProfileMode=mode; lastProfileRef=ref;
  const uint32_t prepStart=millis();
  FixtureBank bank;
  uint32_t cachePrepUs=0;
  bool policy[SIZE_COUNT]={};
  if(mode==AUTO) {
    Serial.println("AUTO CALIBRATING");
    showStream(mode,0,0,0,0,"CAL",ref);
    for(int i=0;i<SIZE_COUNT;++i) {
      Result cal={};
      if(!calibrateSize(i,policy,prepStart,cal)) {
        Serial.printf("STREAM CAL %s FAULT=%d RATES=N/A\n",cal.aborted?"ABORT":"FAIL",int(fault));
        lastStream.status=cal.aborted?"CAL_ABORT":"CAL_FAIL";
        lastStream.errors=cal.cal1.errors+cal.cal2.errors; reportSnapshot();
        showStream(mode,0,0,0,lastStream.errors,cal.aborted?"ABORT":"FAIL",ref);
        lastEnd=millis(); hasRun=true; return;
      }
      Serial.printf("CAL_N=%d POLICY=%s CAL_1C_US=%u CAL_2C_US=%u DUAL_WINS=%u\n",
        SIZES[i],policy[i]?"2C":"1C",unsigned(cal.cal1.us),unsigned(cal.cal2.us),unsigned(cal.wins));
    }
    if(abortNow(prepStart)) {
      Serial.println("STREAM CAL ABORT RATES=N/A");
      lastStream.status="CAL_ABORT"; reportSnapshot();
      showStream(mode,0,0,0,0,"ABORT",ref); lastEnd=millis(); hasRun=true; return;
    }
  }
  // Strict replay and cache use exactly the same finite fixture sequence.
  // Fresh mode retains v0.7's distinct seeds for a historical comparison.
  if(ref==CACHED) {
    const uint32_t cacheStart=micros();
    const unsigned heapBefore=ESP.getFreeHeap();
    if(!buildBank(bank,prepStart)) {
      Serial.println("STREAM CACHE PREP FAILED OR ABORTED RATES=N/A");
      lastStream.status="CACHE_PREP_INCOMPLETE"; reportSnapshot();
      showStream(mode,0,0,0,0,"ABORT",ref);lastEnd=millis();hasRun=true;return;
    }
    cachePrepUs=micros()-cacheStart;
    Serial.printf("CACHE_READY FIXTURES=%d CACHE_BYTES=%u CACHE_PREP_US=%u HEAP_BEFORE=%u HEAP_AFTER=%u\n",FIXTURE_ROUNDS*SIZE_COUNT,unsigned(bank.bytes),unsigned(cachePrepUs),heapBefore,unsigned(ESP.getFreeHeap()));
  }
  // Both AUTO calibration and bank construction are outside the stream;
  // TOTAL_MAC_PER_SEC includes both.
  const uint32_t start=millis(),prepMs=start-prepStart;
  const uint32_t profileStart=micros();
  Profile phase={};
  uint32_t stamp=micros();
  Serial.printf("STREAM_BEGIN MODE=%s REF=%s DURATION_MS=%u PREP_MS=%u\n",
    modeName(mode),refName(ref),unsigned(STREAM_MS),unsigned(prepMs));
  phase.serialUs+=uint32_t(micros()-stamp);
  Sample samples={};
  uint32_t count[SIZE_COUNT]={},autoDual=0,rounds=0,unique=0;
  uint64_t covered=0;
  uint64_t macs=0,lastMacs=0;
  uint32_t lastMs=0,lastUs=0;
  bool stopped=false,failed=false;
  int index=0;
  stamp=micros(); showStream(mode,0,0,0,0,"RUN",ref);
  phase.oledUs+=uint32_t(micros()-stamp);
  while(true) {
    if(stopRequested()) { stopped=true; break; }
    if(ESP.getCpuFreqMHz()!=80||xPortGetCoreID()!=mainCore||fault) { failed=true; break; }
    if(uint32_t(millis()-start)>=STREAM_MS) break;
    int n=SIZES[index];
    // Use matching bounded fixture order for STRICT and CACHE.
    const int fixture=int(rounds%FIXTURE_ROUNDS);
    const int rep=16+(ref==FRESH?int(rounds%1000000u):fixture);
    stamp=micros(); makeInputs(n,rep);
    uint32_t nextStamp=micros();
    phase.inputUs+=uint32_t(nextStamp-stamp);
    const int32_t *reference=expected;
    if(ref==CACHED) {
      reference=bankRef(bank,index,fixture);
      phase.cacheUs+=uint32_t(micros()-nextStamp);
      if(!reference) { failed=true; break; }
    } else {
      referenceMatmul(a,b,expected,n);
      phase.referenceUs+=uint32_t(micros()-nextStamp);
    }
    if(!trial(n,mode,policy,samples,&autoDual,&phase,reference)) { failed=true; break; }
    if(ref!=FRESH) {
      const uint64_t bit=uint64_t(1)<<(fixture*SIZE_COUNT+index);
      if(!(covered&bit)) { covered|=bit; ++unique; }
    }
    ++count[index]; macs+=uint64_t(n)*n*n;
    if(++index==SIZE_COUNT) {
      index=0; ++rounds;
      stamp=micros(); delay(1); // bounded yield lets RTOS idle/system tasks run
      phase.yieldUs+=uint32_t(micros()-stamp);
    }
    const uint32_t elapsed=millis()-start;
    if(elapsed-lastMs>=TELEMETRY_MS) {
      const uint32_t elapsedUs=samples.us-lastUs;
      const uint64_t delta=macs-lastMacs;
      const uint64_t wallRate=delta*1000ULL/(elapsed-lastMs);
      const uint64_t kernelRate=elapsedUs?delta*1000000ULL/elapsedUs:0;
      stamp=micros();
      Serial.printf("STREAM MODE=%s REF=%s MS=%u RUNS=%u MACS=%llu WALL_MAC_PER_SEC=%llu KERNEL_MAC_PER_SEC=%llu ERRORS=%u PROVISIONAL=1\n",
        modeName(mode),refName(ref),unsigned(elapsed),unsigned(samples.runs),(unsigned long long)macs,
        (unsigned long long)wallRate,(unsigned long long)kernelRate,unsigned(samples.errors));
      phase.serialUs+=uint32_t(micros()-stamp);
      stamp=micros(); showStream(mode,elapsed,wallRate,kernelRate,samples.errors,"RUN",ref);
      phase.oledUs+=uint32_t(micros()-stamp);
      lastMs=elapsed; lastUs=samples.us; lastMacs=macs;
    }
  }
  const uint32_t profileWall=micros()-profileStart;
  const uint32_t elapsed=millis()-start,overall=millis()-prepStart;
  // Check health after the final trial, including on a user stop.
  if(ESP.getCpuFreqMHz()!=80||xPortGetCoreID()!=mainCore||fault||samples.errors) failed=true;
  const bool durationComplete=!stopped && elapsed>=STREAM_MS;
  // A zero-run deadline is incomplete, not an arithmetic PASS.
  if(!stopped&&samples.runs&&(!samples.us||!elapsed)) failed=true;
  if(!failed&&samples.runs&&(kernelParts(phase)!=samples.us||
      !profileWall||accountedParts(phase)>profileWall)) {
    Serial.println("PROFILE ACCOUNTING FAIL"); failed=true;
  }
  const bool valid=!failed&&samples.runs&&samples.us&&elapsed&&overall;
  const bool complete=durationComplete && (ref==FRESH ? samples.runs>0 : unique==FIXTURE_TARGET);
  const char *terminal=failed?"FAIL":stopped?"STOPPED":complete&&valid?"PASS":"PARTIAL";
  lastStream.status=terminal; lastStream.runs=samples.runs; lastStream.errors=samples.errors;
  lastStream.unique=unique; lastStream.durationComplete=durationComplete; lastStream.timingValid=valid;
  const uint64_t wallRate=valid?macs*1000ULL/elapsed:0;
  const uint64_t kernelRate=valid?macs*1000000ULL/samples.us:0;
  const uint32_t dualRuns=mode==TWO?samples.runs:mode==AUTO?autoDual:0;
  Serial.printf("STREAM_END MODE=%s REF=%s WALL_MS=%u PREP_MS=%u TOTAL_MS=%u RUNS=%u ROUNDS=%u MACS=%llu KERNEL_US=%u ERRORS=%u FAULT=%d\n",
    modeName(mode),refName(ref),unsigned(elapsed),unsigned(prepMs),unsigned(overall),unsigned(samples.runs),
    unsigned(rounds),(unsigned long long)macs,unsigned(samples.us),unsigned(samples.errors),int(fault));
  Serial.printf("SINGLE_RUNS=%u DUAL_RUNS=%u\n",unsigned(samples.runs-dualRuns),unsigned(dualRuns));
  Serial.printf("REF=%s CACHE_PREP_US=%u CACHE_BYTES=%u FIXTURE_ROUNDS=%d\n",refName(ref),unsigned(cachePrepUs),unsigned(bank.bytes),ref==FRESH?0:FIXTURE_ROUNDS);
  for(int i=0;i<SIZE_COUNT;++i) Serial.printf("N=%d RUNS=%u\n",SIZES[i],unsigned(count[i]));
  if(valid) Serial.printf("WALL_MAC_PER_SEC=%llu KERNEL_MAC_PER_SEC=%llu TOTAL_MAC_PER_SEC=%llu\n",
    (unsigned long long)wallRate,(unsigned long long)kernelRate,(unsigned long long)(macs*1000ULL/overall));
  else Serial.println("RATES=N/A");
  if(valid) {
    lastProfile=phase; lastProfileWall=profileWall; profileReady=true; lastProfileMode=mode;
    lastProfileRef=ref;lastCachePrepUs=cachePrepUs;lastCacheBytes=bank.bytes;
    Serial.printf("PROFILE_MODE=%s REF=%s CACHE_PREP_US=%u CACHE_BYTES=%u\n",modeName(mode),refName(ref),unsigned(cachePrepUs),unsigned(bank.bytes));
    reportProfile(phase,profileWall);
  } else Serial.println("PROFILE=N/A");
  reportSnapshot();
  Serial.printf("ORIGIN STREAM %s\n",terminal);
  showStream(mode,elapsed,wallRate,kernelRate,samples.errors,terminal,ref);
  freeBank(bank);
  Serial.printf("HEAP_AFTER_FREE=%u\n",unsigned(ESP.getFreeHeap()));
  lastEnd=millis(); hasRun=true;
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
    if (c=='1') runContinuous(ONE);
    if (c=='2') runContinuous(TWO);
    if (c=='3') runContinuous(AUTO);
    if (c=='4') runContinuous(ONE,CACHED);
    if (c=='5') runContinuous(TWO,CACHED);
    if (c=='6') runContinuous(AUTO,CACHED);
    if (c=='f'||c=='F') runContinuous(AUTO,FRESH);
    if (c=='p'||c=='P') showProfile();
  }
  delay(10);
}
