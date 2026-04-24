#include <Arduino.h>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>

#define SERVICE_UUID        "6e400001-b5a3-f393-e0a9-e50e24dcca9e"
#define WRITE_CHAR_UUID     "6e400002-b5a3-f393-e0a9-e50e24dcca9e"
#define DEVICE_NAME         "CatFeeder"

int activePin = 13;
unsigned long feedStartMs = 0;
unsigned long feedDelayMs = 0;
unsigned long feedPulseMs = 0;
bool feedScheduled = false;
bool feedActive = false;

void applyPin(int pin) {
  pinMode(pin, OUTPUT);
  digitalWrite(pin, LOW);
  activePin = pin;
}

void setHigh() { digitalWrite(activePin, HIGH); }
void setLow()  { digitalWrite(activePin, LOW); }

void handleCommand(const String& raw) {
  String cmd = raw;
  cmd.trim();
  if (cmd.length() == 0) return;
  Serial.print("RX: "); Serial.println(cmd);

  if (cmd.equalsIgnoreCase("ON")) {
    feedScheduled = false; feedActive = false;
    setHigh();
  } else if (cmd.equalsIgnoreCase("OFF")) {
    feedScheduled = false; feedActive = false;
    setLow();
  } else if (cmd.equalsIgnoreCase("CANCEL")) {
    feedScheduled = false; feedActive = false;
    setLow();
  } else if (cmd.startsWith("PIN:") || cmd.startsWith("pin:")) {
    int pin = cmd.substring(4).toInt();
    if (pin >= 0 && pin <= 48) {
      setLow();
      applyPin(pin);
    }
  } else if (cmd.startsWith("FEED:") || cmd.startsWith("feed:")) {
    int firstColon = cmd.indexOf(':');
    int secondColon = cmd.indexOf(':', firstColon + 1);
    if (secondColon > 0) {
      long delaySec = cmd.substring(firstColon + 1, secondColon).toInt();
      long pulseSec = cmd.substring(secondColon + 1).toInt();
      if (delaySec >= 0 && pulseSec > 0) {
        feedDelayMs = (unsigned long)delaySec * 1000UL;
        feedPulseMs = (unsigned long)pulseSec * 1000UL;
        feedStartMs = millis();
        feedScheduled = true;
        feedActive = false;
        setLow();
      }
    }
  }
}

class WriteCb : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic* c) override {
    std::string v = c->getValue();
    if (v.empty()) return;
    String s(v.c_str());
    int start = 0;
    for (int i = 0; i <= s.length(); i++) {
      if (i == s.length() || s[i] == '\n') {
        handleCommand(s.substring(start, i));
        start = i + 1;
      }
    }
  }
};

class ServerCb : public BLEServerCallbacks {
  void onConnect(BLEServer*) override { Serial.println("Client connected"); }
  void onDisconnect(BLEServer* s) override {
    Serial.println("Client disconnected");
    s->getAdvertising()->start();
  }
};

void setup() {
  Serial.begin(115200);
  applyPin(activePin);

  BLEDevice::init(DEVICE_NAME);
  BLEServer* server = BLEDevice::createServer();
  server->setCallbacks(new ServerCb());
  BLEService* service = server->createService(SERVICE_UUID);
  BLECharacteristic* wc = service->createCharacteristic(
      WRITE_CHAR_UUID,
      BLECharacteristic::PROPERTY_WRITE | BLECharacteristic::PROPERTY_WRITE_NR);
  wc->setCallbacks(new WriteCb());
  service->start();
  BLEAdvertising* adv = BLEDevice::getAdvertising();
  adv->addServiceUUID(SERVICE_UUID);
  adv->setScanResponse(true);
  BLEDevice::startAdvertising();
  Serial.println("BLE advertising as " DEVICE_NAME);
}

void loop() {
  unsigned long now = millis();
  if (feedScheduled && !feedActive && (now - feedStartMs) >= feedDelayMs) {
    setHigh();
    feedActive = true;
    feedStartMs = now;
  }
  if (feedActive && (now - feedStartMs) >= feedPulseMs) {
    setLow();
    feedActive = false;
    feedScheduled = false;
  }
  delay(10);
}
