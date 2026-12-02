#include <WiFi.h>
#include <HTTPClient.h>
#include <BLEDevice.h>
#include <BLEScan.h>
#include <BLEAdvertisedDevice.h>

const char* WIFI_SSID  = "john";
const char* WIFI_PASS  = "12345677";
const char* SERVER_URL = "http://192.168.10.195/api/ble-scan";

const char* ID_READER  = "L-LT2"; // Ubah sesuai papan: L-LT1, R-LT1, L-LT2, R-LT2
const int   LANTAI     = 2;       // 1 atau 2

// Daftar tag BLE yang dipantau
const int JUMLAH_TAG = 3;
const String DAFTAR_TAG[JUMLAH_TAG] = {"AA20", "AA25", "BB10"};

// Penampung sementara untuk menghitung rata-rata RSSI dalam 1 siklus scan
long totalRssi[JUMLAH_TAG]  = {0, 0, 0};
int  jumlahScan[JUMLAH_TAG] = {0, 0, 0};

BLEScan* pBLEScan;

void kirimKeServer(String nomorMeja, int rataRssi, int sampel) {
  if (WiFi.status() != WL_CONNECTED) return;

  HTTPClient http;
  http.begin(SERVER_URL);
  http.addHeader("Content-Type", "application/json");

  String payload = "{\"nomor\":\"" + nomorMeja + "\","
                   "\"id_reader\":\"" + String(ID_READER) + "\","
                   "\"lantai\":" + String(LANTAI) + ","
                   "\"rssi\":" + String(rataRssi) + "}";

  int httpCode = http.POST(payload);
  Serial.printf("[%s] %s | Rata RSSI: %d dBm (%dx scan) -> HTTP %d\n",
                ID_READER, nomorMeja.c_str(), rataRssi, sampel, httpCode);
  http.end();
}

class MyAdvertisedDeviceCallbacks : public BLEAdvertisedDeviceCallbacks {
  void onResult(BLEAdvertisedDevice advertisedDevice) {
    if (advertisedDevice.haveName()) {
      String devName = advertisedDevice.getName().c_str();
      devName.trim();

      // Kumpulkan data RSSI tanpa memblokir antena dengan HTTP POST
      for (int i = 0; i < JUMLAH_TAG; i++) {
        if (devName == DAFTAR_TAG[i]) {
          totalRssi[i] += advertisedDevice.getRSSI();
          jumlahScan[i]++;
        }
      }
    }
  }
};

void setup() {
  Serial.begin(115200);
  delay(1000);

  WiFi.mode(WIFI_STA);
  WiFi.disconnect();
  delay(100);

  Serial.print("Menyambung ke Wi-Fi");
  WiFi.begin(WIFI_SSID, WIFI_PASS);
  WiFi.setTxPower(WIFI_POWER_5dBm);

  int percobaan = 0;
  while (WiFi.status() != WL_CONNECTED && percobaan < 30) {
    delay(500);
    Serial.print(".");
    percobaan++;
  }

  if (WiFi.status() == WL_CONNECTED) {
    Serial.println("\nWiFi Terhubung! IP: " + WiFi.localIP().toString());
  } else {
    Serial.printf("\nGagal konek Wi-Fi! Kode Status: %d\n", WiFi.status());
  }

  BLEDevice::init("");
  pBLEScan = BLEDevice::getScan();
  pBLEScan->setAdvertisedDeviceCallbacks(new MyAdvertisedDeviceCallbacks());
  pBLEScan->setActiveScan(true);
  pBLEScan->setInterval(100);
  pBLEScan->setWindow(99);
}

void loop() {
  if (WiFi.status() != WL_CONNECTED) {
    WiFi.reconnect();
    delay(2000);
    return;
  }

  // 1. Reset penampung sebelum mulai memindai
  for (int i = 0; i < JUMLAH_TAG; i++) {
    totalRssi[i]  = 0;
    jumlahScan[i] = 0;
  }

  // 2. Pindai BLE selama 3 detik penuh agar semua tag di sekitar tertangkap
  pBLEScan->start(3, false);
  pBLEScan->clearResults();

  // 3. Kirim nilai rata-rata setiap tag yang tertangkap ke server
  for (int i = 0; i < JUMLAH_TAG; i++) {
    if (jumlahScan[i] > 0) {
      int rataRssi = totalRssi[i] / jumlahScan[i];
      kirimKeServer(DAFTAR_TAG[i], rataRssi, jumlahScan[i]);
    }
  }

  delay(500);
}
