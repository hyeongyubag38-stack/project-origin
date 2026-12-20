#include <Arduino.h>
#include <Wire.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SSD1306.h>

constexpr int SDA_PIN = 21;
constexpr int SCL_PIN = 22;

Adafruit_SSD1306 oled(128, 64, &Wire, -1);

bool ready = false;
uint8_t addr = 0;
uint32_t count = 0;

const char *status = "I2C INIT FAIL";

void setup() {
  Serial.begin(115200);
  delay(300);

  if (!Wire.begin(SDA_PIN, SCL_PIN, 100000)) return;

  status = "OLED NOT FOUND";
  const uint8_t addresses[] = {0x3C, 0x3D};

  for (uint8_t candidate : addresses) {
    Wire.beginTransmission(candidate);
    if (Wire.endTransmission() == 0) {
      addr = candidate;
      break;
    }
  }

  if (addr == 0) return;

  status = "OLED INIT FAIL";
  ready = oled.begin(SSD1306_SWITCHCAPVCC, addr, true, false);
  if (ready) status = "OLED INIT OK";
}

void loop() {
  Serial.println(status);

  if (!ready) {
    delay(2000);
    return;
  }

  Serial.printf("ADDR=0x%02X COUNT=%lu\n", unsigned(addr), (unsigned long)count);

  oled.clearDisplay();
  oled.setTextColor(SSD1306_WHITE);
  oled.setTextWrap(false);
  oled.setTextSize(2);
  oled.setCursor(0, 0);
  oled.println("ORIGIN");
  oled.drawFastHLine(0, 17, 128, SSD1306_WHITE);

  oled.setTextSize(1);
  oled.setCursor(0, 24);
  oled.println("OLED RECONNECT");
  oled.setCursor(0, 36);
  oled.print("I2C: 0x");
  oled.println(addr, HEX);
  oled.setCursor(0, 48);
  oled.print("COUNT: ");
  oled.println(count++);

  oled.display();
  delay(1000);
}
