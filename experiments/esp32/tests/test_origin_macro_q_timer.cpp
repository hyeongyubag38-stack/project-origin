#define ORIGIN_MACRO_HOST
#include "../origin_macro_q_v01/origin_macro_q_v01.ino"
#include <cassert>
#include <cstdio>
int main() {
  using E=QTimer;
  E t;
  assert(t.tick(100000,true)==E::NONE&&!t.running);
  assert(!t.start(0,false));
  assert(t.start(0,true)&&!t.start(1,true));
  assert(t.tick(9999,true)==E::NONE);
  assert(t.tick(10000,true)==E::PRESS&&t.count==1);
  assert(t.tick(10039,true)==E::NONE);
  assert(t.tick(10040,true)==E::RELEASE);
  assert(t.tick(19999,true)==E::NONE);
  assert(t.tick(20000,true)==E::PRESS&&t.count==2);
  assert(t.stop()==E::RELEASE&&!t.running);
  assert(t.tick(30000,true)==E::NONE);
  assert(!t.setInterval(249)&&!t.setInterval(3600001));
  assert(t.setInterval(250));
  assert(t.start(100,true)&&!t.setInterval(500));
  assert(t.tick(350,true)==E::PRESS);
  assert(t.tick(355,false)==E::RELEASE&&!t.running);
  assert(t.tick(900,true)==E::NONE); // reconnect does not resume
  assert(t.start(1000,true));
  assert(t.tick(5000,true)==E::PRESS);
  assert(t.tick(10000,true)==E::RELEASE);
  assert(t.tick(10001,true)==E::NONE); // no catch-up burst
  assert(t.tick(10250,true)==E::PRESS);
  t.stop();
  assert(t.start(UINT32_MAX-99,true));
  assert(t.tick(149,true)==E::NONE);
  assert(t.tick(150,true)==E::PRESS);
  assert(t.tick(190,true)==E::RELEASE);
  assert(t.stop()==E::NONE);
  std::puts("Q TIMER PASS boot/interval/hold/stop/connection/missed slots/wrap");
}
