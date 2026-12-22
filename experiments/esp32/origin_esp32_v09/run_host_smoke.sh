#!/usr/bin/env bash
# Host smoke test: mocks Arduino, I2C and OLED APIs. Mock RTOS queues/threads; no real ESP32 firmware build or timing.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mock="$(mktemp -d)"
trap 'rm -rf "$mock"' EXIT
cat >"$mock/Arduino.h" <<'MOCK_EOF'
#pragma once
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string>
#include <deque>
#include <cassert>
#include <atomic>
#include <cstdlib>
using std::uint32_t; using std::uint8_t; using std::int8_t; using std::int64_t; using std::uint64_t; using std::int32_t;
static uint32_t fake_ms=0, fake_mhz=80;
static std::atomic<uint32_t> fake_us{0};
static unsigned fake_cores=2;
static bool fake_clock_set=true, fake_stop=false, fake_deadline=false;
static uint32_t runStart=0;
static bool fake_stream=false, fake_stream_test=false, fake_stream_fault_later=false;
static bool fake_partial=false, fake_zero=false;
static char fake_stop_char='s';
inline uint32_t millis(){return fake_ms;}
inline uint32_t micros(){return fake_us+=100;}
inline void delay(uint32_t n){fake_ms+=n; if(fake_stream&&fake_stream_test) fake_ms+=fake_partial?31000:1000; if(fake_deadline) fake_ms+=1000;}
struct SerialMock {
 std::deque<int> q; std::string log;
 void begin(int){}
 bool available(){if(fake_stop && fake_ms-runStart>10 && q.empty()){q.push_back(fake_stop_char);fake_stop=false;} return !q.empty();}
 int read(){int c=q.front();q.pop_front();return c;}
 void println(const char* s){log+=s;log+='\n';}
 template<class... Args> void printf(const char* f, Args... args){char b[512];std::snprintf(b,sizeof b,f,args...);log+=b;
 if(std::strncmp(b,"STREAM_BEGIN",12)==0){fake_stream=true;if(fake_zero)fake_ms+=31000;}
 if(std::strncmp(b,"STREAM MODE=",12)==0 && fake_stream_fault_later) fake_mhz=160;}
} Serial;
struct ESPMock {const char* getChipModel(){return "mock";} unsigned getChipCores(){return fake_cores;} unsigned getCpuFreqMHz(){return fake_mhz;} unsigned getFreeHeap(){return 120000;}} ESP;
MOCK_EOF
cat >"$mock/esp32-hal-cpu.h" <<'MOCK_EOF'
#pragma once
#include "Arduino.h"
inline bool setCpuFrequencyMhz(uint32_t f){if(fake_clock_set) fake_mhz=f;return fake_clock_set;}
MOCK_EOF
cat >"$mock/Wire.h" <<'MOCK_EOF'
#pragma once
#include "Arduino.h"
static bool fake_wire=true;
struct WireMock{bool begin(int,int,int){return fake_wire;} void beginTransmission(uint8_t){} int endTransmission(){return 0;}} Wire;
MOCK_EOF
cat >"$mock/Adafruit_GFX.h" <<'MOCK_EOF'
MOCK_EOF
cat >"$mock/Adafruit_SSD1306.h" <<'MOCK_EOF'
#pragma once
#include "Wire.h"
#define SSD1306_WHITE 1
#define SSD1306_SWITCHCAPVCC 2
struct Adafruit_SSD1306 {
 Adafruit_SSD1306(int,int,WireMock*,int){}
 bool begin(int,uint8_t,bool,bool){return true;}
 void clearDisplay(){} void setTextColor(int){} void setTextWrap(bool){} void setTextSize(int){} void setCursor(int,int){} void drawFastHLine(int,int,int,int){} void drawRect(int,int,int,int,int){} void fillRect(int,int,int,int,int){} void display(){}
 template<class T> void print(T){}
};
MOCK_EOF
mkdir "$mock/freertos"
cat >"$mock/freertos/FreeRTOS.h" <<'MOCK_EOF'
#pragma once
#include <cstdint>
#define pdTRUE 1
#define pdPASS 1
#define portMAX_DELAY UINT32_MAX
#define pdMS_TO_TICKS(x) (x)
MOCK_EOF
cat >"$mock/freertos/task.h" <<'MOCK_EOF'
#pragma once
#include "FreeRTOS.h"
#include <thread>
static thread_local int fake_core=1;
static bool fake_wrong_worker_core=false, fake_task_fail=false;
inline int xPortGetCoreID(){return fake_core;}
inline int xTaskCreatePinnedToCore(void (*f)(void*),const char*,unsigned,void *p,unsigned,void*,int core) {
 if(fake_task_fail)return 0;
 std::thread([=]{fake_core=fake_wrong_worker_core?1-core:core; f(p);}).detach();
 return pdPASS;
}
MOCK_EOF
cat >"$mock/freertos/queue.h" <<'MOCK_EOF'
#pragma once
#include "FreeRTOS.h"
#include <condition_variable>
#include <mutex>
#include <vector>
#include <cstring>
#include <chrono>
struct MockQueue { size_t size; int id; bool full=false; std::vector<unsigned char> bytes; std::mutex mutex; std::condition_variable cv; explicit MockQueue(size_t n,int i):size(n),id(i),bytes(n){} };
using QueueHandle_t=MockQueue*;
static int queueCount=0;
static bool fake_drop_done=false, fake_dispatch_fail=false, fake_alloc_fail=false;
inline QueueHandle_t xQueueCreate(unsigned capacity,size_t n){assert(capacity==1);int id=++queueCount;return fake_alloc_fail&&id==2?nullptr:new MockQueue(n,id);}
inline void vQueueDelete(QueueHandle_t q){delete q;}
inline int xQueueSend(QueueHandle_t q,const void* data,unsigned wait){
 assert(wait==0);
 if(q->id==2&&fake_drop_done)return pdTRUE;
 if(q->id==1&&fake_dispatch_fail)return 0;
 std::lock_guard<std::mutex> lk(q->mutex);
 if(q->full)return 0;
 std::memcpy(q->bytes.data(),data,q->size);q->full=true;q->cv.notify_one();return pdTRUE;
}
inline int xQueueReceive(QueueHandle_t q,void* data,uint32_t ms) {
 std::unique_lock<std::mutex> lk(q->mutex);
 if(ms==portMAX_DELAY)q->cv.wait(lk,[&]{return q->full;});
 else if(!q->cv.wait_for(lk,std::chrono::milliseconds(ms),[&]{return q->full;}))return 0;
 std::memcpy(data,q->bytes.data(),q->size);q->full=false;return pdTRUE;
}
MOCK_EOF
cat >"$mock/test.cpp" <<'MOCK_EOF'
#include "origin_esp32_v09.ino"
#include <iostream>
static void expect(const char* x) {
 if(Serial.log.find(x)==std::string::npos) {
  std::cerr<<"Missing "<<x<<"\n"<<Serial.log; std::abort();
 }
}
static void kernelChecks() {
 Profile p={};
 p.inputUs=1;p.referenceUs=2;p.poisonUs=3;p.policyUs=4;
 p.dispatchUs=5;p.localUs=6;p.joinUs=7;p.checkUs=8;
 p.yieldUs=9;p.serialUs=10;p.oledUs=11;p.workerUs=100;
 assert(kernelParts(p)==22);
 assert(accountedParts(p)==66); // worker time excluded
 p.cacheUs=12;assert(accountedParts(p)==78);

 assert(choosePolicy(100,95,6));
 assert(!choosePolicy(100,96,8));
 assert(!choosePolicy(100,80,5));
 assert(!choosePolicy(0,0,8));
 assert(!choosePolicy(100,0,8));
 bool table[SIZE_COUNT]={}; table[0]=true;
 assert(selectDual(8,table)&&!selectDual(9,table)&&!selectDual(16,table)&&!selectDual(8,nullptr));
 int8_t l[]={1,2,3,4}, r[]={5,6,7,8};
 int32_t o[5]={0,0,0,0,POISON};
 rowsMatmul(l,r,o,2,0,1); rowsMatmul(l,r,o,2,1,2);
 assert(o[0]==19&&o[1]==22&&o[2]==43&&o[3]==50&&o[4]==POISON);
 for(int n=1;n<=MAX_N;++n) for(int rep=0;rep<REPEATS*2;++rep) {
  makeInputs(n,rep);referenceMatmul(a,b,expected,n);
  poisonOutput();rowsMatmul(a,b,out,n,0,n);assert(compareOutput(n)==0);
  poisonOutput();rowsMatmul(a,b,out,n,0,n/2);
  for(int i=(n/2)*n;i<MAX_N*MAX_N;++i) assert(out[i]==POISON);
  rowsMatmul(a,b,out,n,n/2,n);assert(compareOutput(n)==0);
  if(rep==0)for(int i=0;i<n*n;++i)assert(out[i]==0);
  if(rep==2)for(int i=0;i<n*n;++i)assert(out[i]==n*16384);
 }
}
static void bankChecks() {
 FixtureBank bank;
 assert(bankBytes()==56704);
 assert(buildBank(bank,millis()));assert(bank.bytes==bankBytes());
 assert(!bankRef(bank,-1,0)&&!bankRef(bank,SIZE_COUNT,0)&&!bankRef(bank,0,FIXTURE_ROUNDS));
 for(int index=0;index<SIZE_COUNT;++index) for(int f=0;f<FIXTURE_ROUNDS;++f) {
  int n=SIZES[index];makeInputs(n,16+f);referenceMatmul(a,b,expected,n);
  const int32_t *ref=bankRef(bank,index,f);
  assert(ref && std::memcmp(ref,expected,n*n*sizeof(int32_t))==0);
  poisonOutput();rowsMatmul(a,b,out,n,0,n);assert(compareOutput(n,ref)==0);
  out[n*n-1]^=1;assert(compareOutput(n,ref)==1);
  if(n<MAX_N){out[n*n-1]^=1;out[n*n]=0;assert(compareOutput(n,ref)==1);}
 }
 freeBank(bank);assert(!bank.data&&!bank.bytes&&!bankRef(bank,0,0));
}
int main(int argc,char** argv) {
 assert(argc==2);const std::string mode=argv[1];
 if(mode=="kernels"){kernelChecks();std::cout<<"kernels PASS (32 sizes x 16 fixtures, split-row guards and extrema)\n";return 0;}
 if(mode=="bank") {setup();bankChecks();std::cout<<"bank PASS (36 fixtures, bounds, exact output and poison corruption rejection)\n"<<std::flush;std::_Exit(0);}
 if(mode.rfind("stream_",0)==0) {
  fake_stream_test=true;
  fake_partial=mode=="stream_partial"||mode=="stream_cache_partial";
  fake_zero=mode=="stream_zero";
  setup();runStart=fake_ms;
  const bool cached=mode.rfind("stream_cache_",0)==0;
  const bool fresh=mode=="stream_fresh_auto";
  const bool one=mode=="stream_one"||mode=="stream_stop"||mode=="stream_stop0"||mode=="stream_cache_one"||mode=="stream_cache_prep_stop"||mode=="stream_partial"||mode=="stream_cache_partial"||mode=="stream_zero";
  const bool automatic=mode=="stream_auto"||mode=="stream_cal_stop"||mode=="stream_cache_auto"||fresh;
  fake_stop=mode=="stream_stop"||mode=="stream_stop0"||mode=="stream_cal_stop"||mode=="stream_cache_prep_stop";
  if(mode=="stream_stop0")fake_stop_char='0';
  if(mode=="stream_fault"||mode=="stream_cache_fault")fake_drop_done=true;
  if(mode=="stream_clock_drift"||mode=="stream_cache_clock_drift")fake_stream_fault_later=true;
  Serial.q.push_back(fresh?'f':cached?(one?'4':automatic?'6':'5'):(one?'1':automatic?'3':'2'));loop();
  if(fake_partial||fake_zero) {
    expect("ORIGIN STREAM PARTIAL");
    assert(lastStream.present && lastStream.durationComplete && lastStream.unique==(fake_zero?0:9));
    assert(lastStream.runs==lastStream.unique && lastStream.timingValid==!fake_zero);
    assert(profileReady==!fake_zero);
    assert(Serial.log.find("ORIGIN STREAM PASS")==std::string::npos);
    auto prior=Serial.log.size(); Serial.q.push_back('p');loop();
    assert(Serial.log.substr(prior).find("STREAM_STATUS=PARTIAL")!=std::string::npos);
    assert(Serial.log.substr(prior).find("COVERAGE_COMPLETE=0")!=std::string::npos);
  } else if(mode=="stream_cache_prep_stop") {
    expect("STREAM CACHE PREP FAILED OR ABORTED RATES=N/A");assert(!profileReady);
    assert(Serial.log.find("STREAM_BEGIN")==std::string::npos);
    auto prior=Serial.log.size();Serial.q.push_back('p');loop();assert(Serial.log.substr(prior).find("STREAM_STATUS=CACHE_PREP_INCOMPLETE")!=std::string::npos);
  } else if(mode=="stream_cal_stop") {
    expect("STREAM CAL ABORT"); expect("RATES=N/A");assert(!profileReady);
    assert(Serial.log.find("STREAM_BEGIN")==std::string::npos);
    auto prior=Serial.log.size();Serial.q.push_back('p');loop();assert(Serial.log.substr(prior).find("STREAM_STATUS=CAL_ABORT")!=std::string::npos);
  } else if(mode=="stream_fault"||mode=="stream_clock_drift"||mode=="stream_cache_fault"||mode=="stream_cache_clock_drift") {
    expect("ORIGIN STREAM FAIL");expect("RATES=N/A");expect("PROFILE=N/A");assert(!profileReady);
    if(mode=="stream_fault"||mode=="stream_cache_fault") {expect("WORKER TIMEOUT");assert(fault);}
    assert(Serial.log.find("ORIGIN STREAM PASS")==std::string::npos);
    auto prior=Serial.log.size();Serial.q.push_back('p');loop();assert(Serial.log.substr(prior).find("STREAM_STATUS=FAIL")!=std::string::npos);
  } else {
    expect(one?"STREAM_BEGIN MODE=1C":automatic?"STREAM_BEGIN MODE=AUTO":"STREAM_BEGIN MODE=2C");
    expect("STREAM_END MODE=");expect("TOTAL_MAC_PER_SEC=");
    expect("PROFILE_ACCOUNTING=OK");expect("PROFILE_WALL_US=");
    expect("UNATTRIBUTED_US=");expect("REFERENCE_US=");expect("WORKER_OVERLAPPED_US=");
    assert(profileReady&&accountedParts(lastProfile)<=lastProfileWall);
    assert(lastProfileRef==(cached?CACHED:fresh?FRESH:REPLAY));
    if(cached) {expect("CACHE_READY FIXTURES=36 CACHE_BYTES=56704");assert(lastProfile.referenceUs==0&&lastProfile.cacheUs>0&&lastCacheBytes==56704);}
    else {assert(lastProfile.referenceUs>0&&lastProfile.cacheUs==0&&lastCacheBytes==0);}
    expect("HEAP_AFTER_FREE=");
    if(one)assert(lastProfile.dispatchUs==0&&lastProfile.joinUs==0&&lastProfile.workerUs==0);
    if(mode=="stream_two"||mode=="stream_cache_two")assert(lastProfile.dispatchUs>0&&lastProfile.joinUs>0&&lastProfile.workerUs>0);
    auto prior=Serial.log.size();Serial.q.push_back('p');loop();
    assert(Serial.log.substr(prior).find("PROFILE_ACCOUNTING=OK")!=std::string::npos);
    expect("N=32 RUNS=");
    if(fake_stop_char=='0'||mode=="stream_stop") {
      expect("ORIGIN STREAM STOPPED");
      assert(!lastStream.durationComplete && Serial.log.substr(prior).find("STREAM_STATUS=STOPPED")!=std::string::npos);
    } else {
      expect("ORIGIN STREAM PASS");expect("PROVISIONAL=1");
      assert(lastStream.durationComplete && lastStream.timingValid);
      if(fresh) expect("COVERAGE_COMPLETE=N/A");
      else {assert(lastStream.unique==FIXTURE_TARGET);expect("COVERAGE_COMPLETE=1");}
      assert(Serial.log.substr(prior).find("STREAM_STATUS=PASS")!=std::string::npos);
    }
    if(automatic){expect("CAL_N=32 POLICY=");expect("DUAL_RUNS=0");}
    if(mode=="stream_two"||mode=="stream_cache_two")expect("SINGLE_RUNS=0 DUAL_RUNS=");
    else expect("DUAL_RUNS=0");
    const auto old=Serial.log.size();Serial.q.push_back('1');loop();
    assert(Serial.log.substr(old).find("COOLDOWN")!=std::string::npos);
  }
  std::cout<<mode<<" PASS\n"<<std::flush;std::_Exit(0);
 }
 fake_wire=mode!="headless";fake_clock_set=mode!="clock";fake_cores=mode=="one_core"?1:2;
 fake_wrong_worker_core=mode=="wrong_core";fake_task_fail=mode=="task_fail";fake_alloc_fail=mode=="alloc_fail";
 fake_drop_done=mode=="timeout";fake_dispatch_fail=mode=="dispatch_fail";
 if(!fake_clock_set)fake_mhz=240;
 setup();runStart=fake_ms;fake_stop=mode=="abort";fake_deadline=mode=="deadline";
 Serial.q.push_back('t');loop();
 if(mode=="clock"||mode=="one_core"||mode=="task_fail"||mode=="alloc_fail")expect("TEST REFUSED");
 else if(mode=="abort"||mode=="deadline"){expect("ORIGIN ADAPTIVE ABORT");expect("RATES=N/A");}
 else if(mode=="timeout"||mode=="wrong_core"||mode=="dispatch_fail"){
  expect("ORIGIN ADAPTIVE FAIL");expect("RATES=N/A");assert(fault);
  if(mode=="timeout")expect("WORKER TIMEOUT");
  if(mode=="wrong_core")expect("WORKER ID/CORE/ROWS FAIL");
  if(mode=="dispatch_fail")expect("DISPATCH FAIL");
  Serial.q.push_back('t');loop();expect("TEST REFUSED");
 } else {
  for(int n:SIZES) {
    std::string needle="N="+std::to_string(n)+" CAL_REPEATS=8 VAL_REPEATS=8";
    expect(needle.c_str());
  }
  expect("ORIGIN ADAPTIVE PASS"); expect("AUTO_SPEEDUP=");
  expect("AUTO_VS_1C="); expect("AUTO_VS_2C=");
  expect("AUTO_DUAL_RUNS=0");
  assert(Serial.log.find("RATES=N/A")==std::string::npos);
  // Force real AUTO dual dispatch in the mock, independent of its fake timings.
  bool policy[SIZE_COUNT]={}; policy[SIZE_COUNT-1]=true;
  Sample sample={}; uint32_t dualCount=0;
  makeInputs(32,15);referenceMatmul(a,b,expected,32);
  assert(trial(32,AUTO,policy,sample,&dualCount));
  assert(dualCount==1&&sample.runs==1&&sample.errors==0);
  Sample profSample={}; Profile prof={}; uint32_t profDual=0;
  assert(trial(32,AUTO,policy,profSample,&profDual,&prof));
  assert(profDual==1&&profSample.runs==1&&profSample.errors==0);
  assert(kernelParts(prof)==profSample.us&&prof.workerUs>0);
  makeInputs(31,15);referenceMatmul(a,b,expected,31);
  assert(trial(31,AUTO,policy,sample,&dualCount)); // unmeasured size falls back
  assert(dualCount==1&&sample.runs==2&&sample.errors==0);
  if(mode=="headless")expect("OLED_OK=0");
  Serial.q.push_back('t');loop();expect("COOLDOWN");
  delay(COOLDOWN_MS);Serial.log.clear();Serial.q.push_back('t');loop();expect("ORIGIN ADAPTIVE PASS");
 }
 if(mode!="normal"&&mode!="headless")assert(Serial.log.find("AUTO_SPEEDUP=")==std::string::npos);
 std::cout<<mode<<" PASS\n"<<std::flush;
 std::_Exit(0); // worker is a detached, blocked mock RTOS task
}
MOCK_EOF
g++ -std=c++17 -I"$mock" -I"$here" -O2 -Wall -Wextra -Werror -fsanitize=undefined -pthread "$mock/test.cpp" -o "$mock/test"
for mode in kernels bank normal headless clock one_core task_fail alloc_fail wrong_core timeout dispatch_fail abort deadline stream_one stream_two stream_auto stream_stop stream_stop0 stream_cal_stop stream_fault stream_clock_drift stream_cache_one stream_cache_two stream_cache_auto stream_cache_prep_stop stream_cache_fault stream_cache_clock_drift stream_fresh_auto stream_partial stream_cache_partial stream_zero; do "$mock/test" "$mode"; done
