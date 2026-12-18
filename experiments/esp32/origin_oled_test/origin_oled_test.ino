#include <Wire.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SSD1306.h>

constexpr int SDA_PIN = 21;
constexpr int SCL_PIN = 22;
constexpr int SCREEN_WIDTH = 128;
constexpr int SCREEN_HEIGHT = 64;

Adafruit_SSD1306 display(SCREEN_WIDTH, SCREEN_HEIGHT, &Wire, -1);

bool ready = false;
uint8_t oledAddress = 0;
uint32_t count = 0;

void setup() {
  Serial.begin(115200);
  delay(300);

  if (!Wire.begin(SDA_PIN, SCL_PIN, 100000)) {
    Serial.println("I2C INIT FAIL");
    return;
  }

  // Try both common OLED I2C addresses.
  const uint8_t addresses[] = {0x3C, 0x3D};
  for (uint8_t address : addresses) {
    Wire.beginTransmission(address);
    if (Wire.endTransmission() == 0) {
      oledAddress = address;
      break;
    }
  }

  if (oledAddress == 0) {
    Serial.println("OLED NOT FOUND: check wiring and address");
    return;
  }

  if (!display.begin(SSD1306_SWITCHCAPVCC, oledAddress, true, false)) {
    Serial.println("OLED INIT FAIL");
    return;
  }

  ready = true;
  Serial.print("OLED INIT OK at 0x");
  Serial.println(oledAddress, HEX);
}

void loop() {
  if (!ready) {
    delay(1000);
    return;
  }

  display.clearDisplay();
  display.setTextColor(SSD1306_WHITE);

  display.setTextSize(2);
  display.setCursor(0, 0);
  display.println("ORIGIN");
  display.drawFastHLine(0, 17, 128, SSD1306_WHITE);

  display.setTextSize(1);
  display.setCursor(0, 21);
  display.println("OLED DISPLAY TEST");

  display.setCursor(0, 31);
  display.print("I2C: 0x");
  display.println(oledAddress, HEX);

  display.setCursor(0, 41);
  display.print("COUNT: ");
  display.println(count);

  display.drawRect(0, 52, 128, 10, SSD1306_WHITE);
  int barWidth = ((count % 10) + 1) * 12;
  display.fillRect(2, 54, barWidth, 6, SSD1306_WHITE);

  display.display();
  count++;
  delay(1000);
}
