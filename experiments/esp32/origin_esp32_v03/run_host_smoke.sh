#!/usr/bin/env bash
# Host smoke test: mocks Arduino, I2C and OLED APIs. No real firmware build or timing.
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
using std::uint32_t; using std::uint8_t; using std::int8_t; using std::int64_t; using std::uint64_t; using std::int32_t;
static uint32_t fake_ms=0, fake_us=0, fake_mhz=80;
static bool fake_clock_set=true, fake_stop=false, fake_deadline=false;
static uint32_t runStart=0;
inline uint32_t millis(){return fake_ms;}
inline uint32_t micros(){return fake_us+=100;}
inline void delay(uint32_t n){fake_ms+=n; if(fake_deadline) fake_ms+=1000;}
struct SerialMock {
 std::deque<int> q; std::string log;
 void begin(int){}
 bool available(){if(fake_stop && fake_ms-runStart>10 && q.empty()){q.push_back('s');fake_stop=false;} return !q.empty();}
 int read(){int c=q.front();q.pop_front();return c;}
 void println(const char* s){log+=s;log+='\n';}
 template<class... Args> void printf(const char* f, Args... args){char b[512];std::snprintf(b,sizeof b,f,args...);log+=b;}
} Serial;
struct ESPMock {const char* getChipModel(){return "mock";} unsigned getChipCores(){return 2;} unsigned getCpuFreqMHz(){return fake_mhz;} unsigned getFreeHeap(){return 120000;}} ESP;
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
cat >"$mock/test.cpp" <<'MOCK_EOF'
#include "origin_esp32_v03.ino"
#include <iostream>
static void expect(const char* x) {
  if (Serial.log.find(x)==std::string::npos) {
    std::cerr<<"Missing "<<x<<"\n"<<Serial.log; std::abort();
  }
}
static void kernelChecks() {
  int8_t l[256]={1,2,3,4}, r[256]={5,6,7,8}, trans[256];
  int32_t result[257], ref[256];
  const int32_t known[]={19,22,43,50};
  baseMatmul(l,r,result,2);
  for(int i=0;i<4;++i) assert(result[i]==known[i]);
  transposeB(r,trans,2); transposeMatmul(l,trans,result,2);
  for(int i=0;i<4;++i) assert(result[i]==known[i]);
  for(int n=1;n<=16;++n) {
    for(int fixture=0; fixture<16; ++fixture) {
      makeInputs(n,fixture);
      referenceMatmul(a,b,ref,n);
      for(int i=0;i<257;++i) result[i]=0x13572468;
      baseMatmul(a,b,result,n);
      assert(compareOutput(result,ref,n)==0);
      if(fixture==0) for(int i=0;i<n*n;++i) assert(result[i]==0);
      for(int i=n*n;i<257;++i) assert(result[i]==0x13572468);
      transposeB(b,trans,n);
      transposeMatmul(a,trans,result,n);
      assert(compareOutput(result,ref,n)==0);
      for(int i=n*n;i<257;++i) assert(result[i]==0x13572468);
    }
  }
  for(int i=0;i<256;++i) {l[i]=-128;r[i]=-128;}
  baseMatmul(l,r,result,16);
  for(int i=0;i<256;++i) assert(result[i]==262144);
  transposeB(r,trans,16); transposeMatmul(l,trans,result,16);
  for(int i=0;i<256;++i) assert(result[i]==262144);
}
int main(int argc,char** argv) {
  assert(argc==2); const std::string mode=argv[1];
  if(mode=="kernels"){kernelChecks();std::cout<<"kernels PASS (16 sizes x 16 fixtures, guards and known values)\n";return 0;}
  fake_wire=mode!="headless";fake_clock_set=mode!="clock";
  if(!fake_clock_set) fake_mhz=240;
  setup(); runStart=fake_ms;
  fake_stop=mode=="abort"; fake_deadline=mode=="deadline";
  Serial.q.push_back('t'); loop();
  if(mode=="clock") expect("TEST REFUSED");
  else if(mode=="abort"||mode=="deadline"){
    expect("ORIGIN MATRIX ABORT"); expect("RATES=N/A");
    assert(Serial.log.find("KERNEL_SPEEDUP=")==std::string::npos);
  } else {
    expect("N=8 REPEATS=16 MACS_PER_METHOD=8192 ERRORS=0 COMPLETE=1");
    expect("N=16 REPEATS=16 MACS_PER_METHOD=65536 ERRORS=0 COMPLETE=1");
    expect("BASE_US=1600 TRANSPOSE_KERNEL_US=1600 PREP_US=1600");
    expect("KERNEL_SPEEDUP=1.000 WITH_PREP_SPEEDUP=0.500");
    expect("ORIGIN MATRIX PASS");
    if(mode=="headless")expect("OLED_OK=0");
    Serial.q.push_back('t');loop();expect("COOLDOWN");
  }
  std::cout<<mode<<" PASS\n";
}
MOCK_EOF
g++ -std=c++17 -I"$mock" -I"$here" -O2 -Wall -Wextra -Werror -fsanitize=undefined "$mock/test.cpp" -o "$mock/test"
for mode in kernels normal headless clock abort deadline; do "$mock/test" "$mode"; done
