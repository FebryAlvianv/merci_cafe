#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <BLEDevice.h>
#include <BLEScan.h>
#include <BLEAdvertisedDevice.h>

// 1. Pengaturan Wi-Fi 2.4 GHz (wajib ada akses internet)
const char* WIFI_SSID  = "john"; // Jangan pakai yang 5G
const char* WIFI_PASS  = "12345677";                  // Kosongkan "" jika tanpa password

// 2. Ganti dengan URL Railway lengkap dari teman Anda
const char* SERVER_URL = "https://merci-cafe-backend-production.up.railway.app/api/ble-scan";

// 3. Identitas papan (ubah sesuai masing-masing ESP32-C3)
const char* ID_READER  = "L-LT1"; // L-LT1, R-LT1, L-LT2, R-LT2
const int   LANTAI     = 1;       // 1 atau 2

// Daftar tag BLE yang dipantau
const int JUMLAH_TAG = 3;
const String DAFTAR_TAG[JUMLAH_TAG] = {"AA20", "AA25", "BB10"};

long totalRssi[JUMLAH_TAG]  = {0, 0, 0};
int  jumlahScan[JUMLAH_TAG] = {0, 0, 0};

unsigned long terakhirCobaWifi = 0;
BLEScan* pBLEScan;

void mulaiKoneksiWifi() {
  WiFi.disconnect(true);
  delay(100);
  if (strlen(WIFI_PASS) == 0) {
    WiFi.begin(WIFI_SSID);
  } else {
    WiFi.begin(WIFI_SSID, WIFI_PASS);
  }
  WiFi.setTxPower(WIFI_POWER_8_5dBm);
}

void kirimKeServer(String nomorMeja, int rataRssi, int sampel) {
  if (WiFi.status() != WL_CONNECTED) return;

  WiFiClientSecure client;
  client.setInsecure(); // Lewati verifikasi sertifikat SSL untuk HTTPS Railway

  HTTPClient http;
  http.setTimeout(5000);

  if (http.begin(client, SERVER_URL)) {
    http.addHeader("Content-Type", "application/json");

    String payload = "{\"nomor\":\"" + nomorMeja + "\","
                     "\"id_reader\":\"" + String(ID_READER) + "\","
                     "\"lantai\":" + String(LANTAI) + ","
                     "\"rssi\":" + String(rataRssi) + "}";

    int httpCode = http.POST(payload);
    Serial.printf("[%s] %s | Rata RSSI: %d dBm (%dx scan) -> HTTP %d\n",
                  ID_READER, nomorMeja.c_str(), rataRssi, sampel, httpCode);
    http.end();
  } else {
    Serial.println("Gagal memulai koneksi HTTPS ke server!");
  }
}

class MyAdvertisedDeviceCallbacks : public BLEAdvertisedDeviceCallbacks {
  void onResult(BLEAdvertisedDevice advertisedDevice) {
    if (advertisedDevice.haveName()) {
      String devName = advertisedDevice.getName().c_str();
      devName.trim();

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
  Serial.printf("Menyambung ke Wi-Fi: %s", WIFI_SSID);
  mulaiKoneksiWifi();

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
    Serial.println("Daftar Wi-Fi 2.4 GHz yang terbaca ESP32:");
    int n = WiFi.scanNetworks();
    for (int i = 0; i < n; i++) {
      Serial.printf(" - %s (RSSI: %d dBm) %s\n",
                    WiFi.SSID(i).c_str(),
                    WiFi.RSSI(i),
                    (WiFi.encryptionType(i) == WIFI_AUTH_OPEN) ? "[Terbuka]" : "[Terkunci]");
    }
  }

  terakhirCobaWifi = millis();

  BLEDevice::init("");
  pBLEScan = BLEDevice::getScan();
  pBLEScan->setAdvertisedDeviceCallbacks(new MyAdvertisedDeviceCallbacks());
  pBLEScan->setActiveScan(true);
  pBLEScan->setInterval(100);
  pBLEScan->setWindow(99);
}

void loop() {
  if (WiFi.status() != WL_CONNECTED) {
    if (millis() - terakhirCobaWifi >= 10000) {
      Serial.println("Mencoba menyambung ulang ke Wi-Fi...");
      mulaiKoneksiWifi();
      terakhirCobaWifi = millis();
    }
    delay(500);
    return;
  }

  for (int i = 0; i < JUMLAH_TAG; i++) {
    totalRssi[i]  = 0;
    jumlahScan[i] = 0;
  }

  pBLEScan->start(3, false);
  pBLEScan->clearResults();

  for (int i = 0; i < JUMLAH_TAG; i++) {
    if (jumlahScan[i] > 0) {
      int rataRssi = totalRssi[i] / jumlahScan[i];
      kirimKeServer(DAFTAR_TAG[i], rataRssi, jumlahScan[i]);
    }
  }

  delay(500);
}
