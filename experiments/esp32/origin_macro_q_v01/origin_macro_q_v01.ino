// ORIGIN Q MACRO v0.1 — ESP32 Dev Module, Arduino-ESP32 3.x Bluedroid BLE.
// Q only (HID usage 0x14), no Shift or other keys. Stopped at boot.
#include <stdint.h>

class QTimer {
public:
  enum Event { NONE, PRESS, RELEASE };
  static constexpr uint32_t MIN_MS=250, MAX_MS=3600000, HOLD_MS=40;
  uint32_t interval=10000;
  bool running=false, down=false;
  uint32_t count=0;
  bool start(uint32_t now, bool ready) {
    if(!ready || running) return false;
    running=true; down=false; lastPress=now; count=0; return true;
  }
  Event stop() {
    running=false;
    const bool wasDown=down; down=false;
    return wasDown?RELEASE:NONE;
  }
  bool setInterval(uint32_t ms) {
    if(running || ms<MIN_MS || ms>MAX_MS) return false;
    interval=ms; return true;
  }
  Event tick(uint32_t now, bool ready) {
    if(!ready) return stop();
    if(!running) return NONE;
    const uint32_t elapsed=now-lastPress; // unsigned: millis wrap safe
    if(down) {
      if(elapsed<HOLD_MS) return NONE;
      down=false;
      if(elapsed>=interval) lastPress=now; // skip missed slots, never burst
      return RELEASE;
    }
    if(elapsed<interval) return NONE;
    lastPress=now; down=true; ++count; return PRESS;
  }
private:
  uint32_t lastPress=0;
};

#ifndef ORIGIN_MACRO_HOST
#include <Arduino.h>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEHIDDevice.h>
#include <BLE2902.h>
#include <BLESecurity.h>
#include <atomic>
#include <string.h>

static QTimer timer;
static BLECharacteristic *inputReport=nullptr;
static BLE2902 *subscription=nullptr;
static std::atomic<bool> connected(false);
static std::atomic<uint32_t> linkEpoch(0);
static uint32_t observedEpoch=0;
static std::atomic<bool> advertiseRequested(false);
static constexpr int BOOT_PIN=0; // normal ESP32 Dev Module BOOT button, after boot
static bool rawButton=HIGH, stableButton=HIGH, buttonArmed=false;
static uint32_t changedAt=0;
static char command[32];
static size_t commandLen=0;
static bool overflow=false;

// Standard eight-byte keyboard report, one input characteristic.
static uint8_t reportMap[]={
  0x05,0x01,0x09,0x06,0xA1,0x01,0x85,0x01,
  0x05,0x07,0x19,0xE0,0x29,0xE7,0x15,0x00,0x25,0x01,
  0x75,0x01,0x95,0x08,0x81,0x02,
  0x95,0x01,0x75,0x08,0x81,0x03,
  0x95,0x06,0x75,0x08,0x15,0x00,0x25,0x65,
  0x05,0x07,0x19,0x00,0x29,0x65,0x81,0x00,0xC0
};

class LinkCallbacks : public BLEServerCallbacks {
  void onConnect(BLEServer*) override {
    connected.store(true); linkEpoch.fetch_add(1);
  }
  void onDisconnect(BLEServer*) override {
    connected.store(false); linkEpoch.fetch_add(1);
    advertiseRequested.store(true);
  }
};

// Explicit prototypes prevent Arduino's preprocessor from placing custom types
// above their definitions.
static bool keyboardReady();
static void emit(QTimer::Event e);
static void stopMacro();
static void startMacro(uint32_t now);
static void status();
static void handleCommand(const char *s);

static bool keyboardReady() {
  return connected.load() && subscription && subscription->getNotifications();
}
static void emit(QTimer::Event e) {
  if(e==QTimer::NONE || !inputReport) return;
  uint8_t data[8]={0};
  if(e==QTimer::PRESS) {
    if(!keyboardReady() || linkEpoch.load()!=observedEpoch) { timer.stop(); return; }
    data[2]=0x14; // physical Q key; text depends on OS keyboard layout/Caps Lock
  }
  inputReport->setValue(data,sizeof(data));
  if(keyboardReady()) inputReport->notify();
}
static void stopMacro() {
  emit(timer.stop());
  Serial.println("STOPPED");
}
static void startMacro(uint32_t now) {
  if(!timer.start(now,keyboardReady())) {
    Serial.println("START REFUSED: pair/subscribe first, or already running");
    return;
  }
  emit(QTimer::RELEASE);
  Serial.printf("RUNNING Q EVERY %lu ms\n",(unsigned long)timer.interval);
}
static void status() {
  Serial.printf("READY=%d RUNNING=%d INTERVAL_MS=%lu PRESS_COUNT=%lu\n",
    keyboardReady(),timer.running,(unsigned long)timer.interval,(unsigned long)timer.count);
}
static void handleCommand(const char *s) {
  if(!strcmp(s,"s")) startMacro(millis());
  else if(!strcmp(s,"x")) stopMacro();
  else if(!strcmp(s,"i")) status();
  else if(!strncmp(s,"ms ",3)) {
    uint32_t value=0;
    const char *p=s+3;
    bool valid=*p!='\0';
    for(;*p && valid;++p) {
      if(*p<'0'||*p>'9'||value>QTimer::MAX_MS/10) valid=false;
      else {value=value*10+uint32_t(*p-'0'); if(value>QTimer::MAX_MS) valid=false;}
    }
    if(valid && timer.setInterval(value)) status();
    else Serial.println("INTERVAL REFUSED: stop first; use ms 250..3600000");
  } else Serial.println("Commands: s=start, x=stop, i=status, ms 10000=interval");
}
void setup() {
  Serial.begin(115200);
  pinMode(BOOT_PIN,INPUT_PULLUP);
  rawButton=stableButton=digitalRead(BOOT_PIN);
  buttonArmed=stableButton==HIGH;
  changedAt=millis();
  BLEDevice::init("ORIGIN Q Macro");
  BLEDevice::setEncryptionLevel(ESP_BLE_SEC_ENCRYPT);
  // Bonding with Just Works (no display/passkey keyboard); pair only your own PC.
  BLESecurity::setAuthenticationMode(ESP_LE_AUTH_BOND);
  BLESecurity::setCapability(ESP_IO_CAP_NONE);
  BLESecurity::setInitEncryptionKey(ESP_BLE_ENC_KEY_MASK|ESP_BLE_ID_KEY_MASK);
  BLEServer *server=BLEDevice::createServer();
  server->setCallbacks(new LinkCallbacks());
  BLEHIDDevice *hid=new BLEHIDDevice(server);
  hid->manufacturer()->setValue("ORIGIN");
  hid->pnp(0x02,0x0000,0x0000,0x0100); // unspecified experimental vendor/product
  hid->hidInfo(0,0x02); // normally connectable, no automatic remote wake
  hid->reportMap(reportMap,sizeof(reportMap));
  inputReport=hid->inputReport(1);
  subscription=static_cast<BLE2902*>(inputReport->getDescriptorByUUID(BLEUUID((uint16_t)0x2902)));
  uint8_t empty[8]={0};
  inputReport->setValue(empty,sizeof(empty));
  hid->startServices();
  BLEAdvertising *advertising=BLEDevice::getAdvertising();
  advertising->setAppearance(0x03C1); // generic HID keyboard appearance
  advertising->addServiceUUID(hid->hidService()->getUUID());
  advertising->start();
  Serial.println("ORIGIN Q MACRO STOPPED. Pair 'ORIGIN Q Macro'.");
  Serial.println("BOOT button toggles; serial s/x/i/ms 10000. Newline, 115200.");
}
void loop() {
  const uint32_t now=millis();
  const uint32_t epoch=linkEpoch.load();
  if(epoch!=observedEpoch) {
    timer.stop(); observedEpoch=epoch; // never resume automatically, even quick reconnect
    emit(QTimer::RELEASE);
    Serial.println(connected.load()?"CONNECTED; STOPPED":"DISCONNECTED; STOPPED");
  }
  if(advertiseRequested.exchange(false)) {
    if(!connected.load()) BLEDevice::startAdvertising();
  }
  for(int budget=0;budget<32&&Serial.available();++budget) {
    const char c=char(Serial.read());
    if(c=='\r'||c=='\n') {
      if(overflow) Serial.println("COMMAND TOO LONG");
      else if(commandLen) {command[commandLen]='\0';handleCommand(command);}
      commandLen=0;overflow=false;
    } else if(!overflow) {
      if(commandLen<sizeof(command)-1) command[commandLen++]=c;
      else overflow=true;
    }
  }
  bool level=digitalRead(BOOT_PIN);
  if(level!=rawButton) {rawButton=level;changedAt=now;}
  if(level!=stableButton && uint32_t(now-changedAt)>=30) {
    stableButton=level;
    if(level==HIGH) buttonArmed=true;
    else if(buttonArmed) {
      buttonArmed=false;
      if(timer.running) stopMacro(); else startMacro(millis());
    }
  }
  const bool wasRunning=timer.running;
  emit(timer.tick(millis(),keyboardReady()));
  if(wasRunning&&!timer.running) Serial.println("LINK LOST; STOPPED");
  delay(5);
}
#endif
