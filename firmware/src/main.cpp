// CamCloud ESP32-CAM: Smart Provisioning (Hotspot Setup) + WebSocket Ingest ke TrueNAS.
// Board: AI-Thinker ESP32-CAM.
#include <Arduino.h>
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <WebSocketsClient.h>
#include <WebServer.h>
#include <DNSServer.h>
#include <Preferences.h>
#include "esp_camera.h"
#include "config.h"

// Pin AI-Thinker ESP32-CAM
#define PWDN_GPIO_NUM   32
#define RESET_GPIO_NUM  -1
#define XCLK_GPIO_NUM    0
#define SIOD_GPIO_NUM   26
#define SIOC_GPIO_NUM   27
#define Y9_GPIO_NUM     35
#define Y8_GPIO_NUM     34
#define Y7_GPIO_NUM     39
#define Y6_GPIO_NUM     36
#define Y5_GPIO_NUM     21
#define Y4_GPIO_NUM     19
#define Y3_GPIO_NUM     18
#define Y2_GPIO_NUM      5
#define VSYNC_GPIO_NUM  25
#define HREF_GPIO_NUM   23
#define PCLK_GPIO_NUM   22

// Pin LED indikator built-in (merah kecil di belakang board AI-Thinker)
#define LED_BUILTIN_PIN 33

// Nama Hotspot Setup
#define AP_SSID_PREFIX  "CamCloud-Setup"

enum AppMode {
  MODE_STATION,  // Terhubung ke Wi-Fi & streaming ke server TrueNAS
  MODE_AP_SETUP  // Memancarkan hotspot untuk konfigurasi dari HP
};

AppMode currentMode = MODE_STATION;
Preferences prefs;
DNSServer dnsServer;
WebServer webServer(80);
WebSocketsClient ws;

// Konfigurasi aktif (disimpan di NVS Flash)
String cfgSSID = "";
String cfgPass = "";
String cfgServer = "";
String cfgToken = "";

bool wsConnected = false;
uint32_t lastFrameMs = 0;
uint32_t framesSent = 0;
uint32_t sendFailures = 0;
uint32_t consecutiveFail = 0;
uint32_t lastFpsLog = 0;
uint32_t framesAtLastLog = 0;
uint32_t lastWifiWarn = 0;
uint32_t sessionStartMs = 0;
uint32_t sessionFrames = 0;
uint32_t lastSlowLog = 0;
uint32_t bootTimeMs = 0;
bool doubleResetCleared = false;
static char authHeader[160];

// Bersihkan URL dari "https://", "http://", dan trailing slash
String sanitizeHost(String raw) {
  raw.trim();
  if (raw.startsWith("https://")) raw = raw.substring(8);
  else if (raw.startsWith("http://")) raw = raw.substring(7);
  while (raw.endsWith("/")) raw = raw.substring(0, raw.length() - 1);
  return raw;
}

bool initCamera() {
  camera_config_t c = {};
  c.ledc_channel = LEDC_CHANNEL_0;
  c.ledc_timer = LEDC_TIMER_0;
  c.pin_d0 = Y2_GPIO_NUM;
  c.pin_d1 = Y3_GPIO_NUM;
  c.pin_d2 = Y4_GPIO_NUM;
  c.pin_d3 = Y5_GPIO_NUM;
  c.pin_d4 = Y6_GPIO_NUM;
  c.pin_d5 = Y7_GPIO_NUM;
  c.pin_d6 = Y8_GPIO_NUM;
  c.pin_d7 = Y9_GPIO_NUM;
  c.pin_xclk = XCLK_GPIO_NUM;
  c.pin_pclk = PCLK_GPIO_NUM;
  c.pin_vsync = VSYNC_GPIO_NUM;
  c.pin_href = HREF_GPIO_NUM;
  c.pin_sccb_sda = SIOD_GPIO_NUM;
  c.pin_sccb_scl = SIOC_GPIO_NUM;
  c.pin_pwdn = PWDN_GPIO_NUM;
  c.pin_reset = RESET_GPIO_NUM;
  c.xclk_freq_hz = 20000000;
  c.pixel_format = PIXFORMAT_JPEG;
  c.jpeg_quality = JPEG_QUALITY;
  c.grab_mode = CAMERA_GRAB_LATEST;

  if (psramFound()) {
    c.frame_size = FRAME_SIZE;
    c.fb_count = 2;
    c.fb_location = CAMERA_FB_IN_PSRAM;
  } else {
    Serial.println("[CAM] PSRAM tidak ditemukan: resolusi diturunkan");
    c.frame_size = FRAMESIZE_QQVGA;
    c.fb_count = 1;
    c.fb_location = CAMERA_FB_IN_DRAM;
  }

  esp_err_t err = esp_camera_init(&c);
  if (err != ESP_OK) {
    Serial.printf("[CAM] esp_camera_init gagal: 0x%x\n", err);
    return false;
  }
  return true;
}

// =================== HALAMAN WEB SETUP (CAPTIVE PORTAL) ===================
void handleRoot() {
  // Pindai Wi-Fi sekitar
  int n = WiFi.scanNetworks();
  String wifiOptions = "";
  for (int i = 0; i < n; ++i) {
    String ssid = WiFi.SSID(i);
    int rssi = WiFi.RSSI(i);
    wifiOptions += "<option value='" + ssid + "'>" + ssid + " (" + String(rssi) + " dBm)</option>";
  }

  String html = R"rawliteral(
<!DOCTYPE html>
<html>
<head>
  <meta charset='utf-8'>
  <meta name='viewport' content='width=device-width, initial-scale=1'>
  <title>CamCloud Setup</title>
  <style>
    body { font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; background: #e0f2f1; margin: 0; padding: 20px; color: #333; }
    .card { background: #fff; max-width: 440px; margin: 0 auto; padding: 24px; border-radius: 16px; box-shadow: 0 4px 16px rgba(0,0,0,0.1); }
    h2 { color: #00796b; margin-top: 0; text-align: center; }
    p.sub { font-size: 13px; color: #666; text-align: center; margin-bottom: 20px; }
    label { font-size: 13px; font-weight: bold; color: #444; display: block; margin-top: 14px; margin-bottom: 4px; }
    input, select { width: 100%; padding: 10px; border: 1px solid #ccc; border-radius: 8px; box-sizing: border-box; font-size: 14px; }
    input:focus, select:focus { border-color: #00796b; outline: none; }
    .hint { font-size: 11px; color: #888; margin-top: 4px; }
    button { width: 100%; background: #00796b; color: #fff; border: none; padding: 14px; border-radius: 10px; font-size: 16px; font-weight: bold; margin-top: 24px; cursor: pointer; }
    button:hover { background: #004d40; }
    .mac { text-align: center; font-size: 11px; color: #999; margin-top: 16px; }
  </style>
</head>
<body>
  <div class='card'>
    <h2>CamCloud ESP32-CAM</h2>
    <p class='sub'>Konfigurasi Wi-Fi & Server TrueNAS</p>
    <form action='/save' method='POST'>
      <label>Pilih Wi-Fi Terdekat:</label>
      <select onchange="if(this.value) document.getElementById('ssid').value=this.value;">
        <option value=''>-- Pilih Jaringan Wi-Fi --</option>
  )rawliteral";

  html += wifiOptions;

  html += R"rawliteral(
      </select>
      
      <label>Nama Wi-Fi (SSID):</label>
      <input type='text' id='ssid' name='ssid' value=')rawliteral" + cfgSSID + R"rawliteral(' placeholder='Ketik atau pilih di atas' required>

      <label>Password Wi-Fi:</label>
      <input type='password' id='pass' name='pass' value=')rawliteral" + cfgPass + R"rawliteral(' placeholder='Masukkan password Wi-Fi'>

      <label>Alamat Host Server / Tunnel:</label>
      <input type='text' name='server' value=')rawliteral" + cfgServer + R"rawliteral(' placeholder='Contoh: abc-xyz.trycloudflare.com' required>
      <div class='hint'>Cukup nama domain/IP tanpa https:// (contoh: xyz.trycloudflare.com atau 192.168.1.120:8000)</div>

      <label>Token Kamera (Device Token):</label>
      <input type='text' name='token' value=')rawliteral" + cfgToken + R"rawliteral(' placeholder='Tempel token dari aplikasi Android' required>
      <div class='hint'>Didapat saat menekan tombol "+ Tambah Kamera" di aplikasi Android</div>

      <button type='submit'>SIMPAN & HUBUNGKAN KAMERA</button>
    </form>
    <div class='mac'>MAC: )rawliteral" + WiFi.macAddress() + R"rawliteral(</div>
  </div>
</body>
</html>
  )rawliteral";

  webServer.send(200, "text/html", html);
}

void handleSave() {
  if (!webServer.hasArg("ssid") || !webServer.hasArg("server") || !webServer.hasArg("token")) {
    webServer.send(400, "text/plain", "Data formulir tidak lengkap.");
    return;
  }

  String newSSID = webServer.arg("ssid");
  String newPass = webServer.arg("pass");
  String newServer = sanitizeHost(webServer.arg("server"));
  String newToken = webServer.arg("token");

  newSSID.trim();
  newPass.trim();
  newToken.trim();

  // Simpan ke NVS Flash
  prefs.putString("ssid", newSSID);
  prefs.putString("pass", newPass);
  prefs.putString("server", newServer);
  prefs.putString("token", newToken);
  prefs.putInt("reset_count", 0);

  Serial.println("\n[SETUP] Pengaturan baru berhasil disimpan ke NVS:");
  Serial.printf("  SSID  : %s\n", newSSID.c_str());
  Serial.printf("  Server: %s\n", newServer.c_str());
  Serial.printf("  Token : %s\n", newToken.c_str());

  String resp = R"rawliteral(
<!DOCTYPE html>
<html>
<head>
  <meta charset='utf-8'>
  <meta name='viewport' content='width=device-width, initial-scale=1'>
  <title>Tersimpan</title>
  <style>
    body { font-family: sans-serif; background: #e0f2f1; display: flex; justify-content: center; align-items: center; height: 100vh; margin: 0; }
    .card { background: #fff; padding: 28px; border-radius: 16px; text-align: center; box-shadow: 0 4px 16px rgba(0,0,0,0.1); max-width: 360px; }
    h3 { color: #00796b; margin-top: 0; }
    p { font-size: 14px; color: #555; }
  </style>
</head>
<body>
  <div class='card'>
    <h3>Pengaturan Tersimpan!</h3>
    <p>ESP32-CAM sedang me-restart untuk terhubung ke Wi-Fi dan mulai streaming rekaman ke TrueNAS...</p>
    <p><b>Anda sekarang bisa menyambungkan HP kembali ke internet normal.</b></p>
  </div>
</body>
</html>
  )rawliteral";

  webServer.send(200, "text/html", resp);
  delay(1500);
  ESP.restart();
}

void startAPMode() {
  currentMode = MODE_AP_SETUP;
  Serial.println("\n=============================================");
  Serial.println(">>> MEMULAI MODE SETUP (HOTSPOT ACCESS POINT) <<<");
  Serial.println("=============================================");

  WiFi.disconnect(true);
  WiFi.mode(WIFI_AP);

  // Buat nama hotspot unik dengan 4 digit terakhir MAC address
  String mac = WiFi.macAddress();
  mac.replace(":", "");
  String apName = String(AP_SSID_PREFIX) + "-" + mac.substring(mac.length() - 4);

  WiFi.softAP(apName.c_str());
  IPAddress apIP(192, 168, 4, 1);
  WiFi.softAPConfig(apIP, apIP, IPAddress(255, 255, 255, 0));

  Serial.printf("Hotspot aktif! Nama Wi-Fi: %s (Tanpa Password)\n", apName.c_str());
  Serial.println("Alamat IP Web Setup: http://192.168.4.1");
  Serial.println("Hubungkan HP Anda ke Wi-Fi tersebut untuk melakukan setup.\n");

  // Captive Portal DNS
  dnsServer.start(53, "*", apIP);

  // Rute Web Server
  webServer.on("/", handleRoot);
  webServer.on("/save", HTTP_POST, handleSave);

  // Tangani deteksi Captive Portal Android & Apple
  webServer.on("/generate_204", handleRoot);
  webServer.on("/gen_204", handleRoot);
  webServer.on("/hotspot-detect.html", handleRoot);
  webServer.on("/ncsi.txt", handleRoot);
  webServer.onNotFound([]() {
    webServer.sendHeader("Location", "http://192.168.4.1/", true);
    webServer.send(302, "text/plain", "");
  });

  webServer.begin();
}

// Langkah "pull dulu ke server": pastikan token kamera sah sebelum mengirim frame.
bool handshake() {
  if (cfgServer.isEmpty() || cfgToken.isEmpty()) return false;

  bool isSSL = true;
  String host = cfgServer;
  int port = 443;

  int colon = host.indexOf(':');
  if (colon != -1) {
    port = host.substring(colon + 1).toInt();
    host = host.substring(0, colon);
    if (port != 443) isSSL = false;
  }

  HTTPClient http;
  String url = (isSSL ? "https://" : "http://") + host + ":" + String(port) + "/api/device/handshake";
  Serial.printf("[HANDSHAKE] Menghubungi: %s\n", url.c_str());

  if (isSSL) {
    WiFiClientSecure client;
    client.setInsecure();
    if (!http.begin(client, url)) return false;
    http.setTimeout(10000);
    http.addHeader("X-Device-Token", cfgToken);
    int code = http.POST("");
    Serial.printf("[HANDSHAKE] Respon HTTP: %d\n", code);
    if (code > 0) Serial.println(http.getString());
    http.end();
    return code == 200;
  } else {
    WiFiClient client;
    if (!http.begin(client, url)) return false;
    http.setTimeout(10000);
    http.addHeader("X-Device-Token", cfgToken);
    int code = http.POST("");
    Serial.printf("[HANDSHAKE] Respon HTTP: %d\n", code);
    if (code > 0) Serial.println(http.getString());
    http.end();
    return code == 200;
  }
}

void onWsEvent(WStype_t type, uint8_t *payload, size_t length) {
  switch (type) {
    case WStype_CONNECTED:
      wsConnected = true;
      lastFpsLog = millis();
      framesAtLastLog = framesSent;
      sessionStartMs = millis();
      sessionFrames = 0;
      Serial.printf("[WS] Tersambung ke TrueNAS! | RSSI: %d dBm\n", WiFi.RSSI());
      digitalWrite(LED_BUILTIN_PIN, HIGH); // matikan LED saat aktif streaming
      break;
    case WStype_DISCONNECTED:
      if (wsConnected) {
        Serial.printf("[WS] Terputus setelah %.1f detik, %u frame terkirim di sesi ini (RSSI: %d dBm)\n",
                      (millis() - sessionStartMs) / 1000.0f, sessionFrames, WiFi.RSSI());
      } else {
        Serial.println("[WS] Belum berhasil tersambung (mencoba lagi...)");
      }
      wsConnected = false;
      break;
    case WStype_ERROR:
      Serial.println("[WS] Error!");
      break;
    default:
      break;
  }
}

void connectWifiSTA() {
  Serial.printf("[WIFI] Menyambung ke SSID: %s\n", cfgSSID.c_str());
  WiFi.persistent(false);
  WiFi.mode(WIFI_STA);
  WiFi.setSleep(false);
  WiFi.setAutoReconnect(true);
  WiFi.begin(cfgSSID.c_str(), cfgPass.c_str());

  uint32_t t0 = millis();
  while (WiFi.status() != WL_CONNECTED) {
    delay(500);
    Serial.print('.');
    digitalWrite(LED_BUILTIN_PIN, !digitalRead(LED_BUILTIN_PIN)); // kedipkan LED indikator
    if (millis() - t0 > 25000) {
      Serial.println("\n[WIFI] Gagal tersambung dalam 25 detik!");
      Serial.println("[WIFI] Mengalihkan otomatis ke Mode Hotspot Setup...");
      startAPMode();
      return;
    }
  }

  Serial.printf("\n[WIFI] Tersambung! IP Lokal: %s\n", WiFi.localIP().toString().c_str());
  digitalWrite(LED_BUILTIN_PIN, HIGH); // Matikan LED (active LOW)
}

void setup() {
  Serial.begin(115200);
  delay(500);
  Serial.println("\n=============================================");
  Serial.println("    CamCloud ESP32-CAM (Smart Provisioning)  ");
  Serial.println("=============================================");

  pinMode(LED_BUILTIN_PIN, OUTPUT);
  digitalWrite(LED_BUILTIN_PIN, HIGH); // Matikan LED awal

  // Inisialisasi NVS Flash
  prefs.begin("camcloud", false);

  // 1. Deteksi Double Reset (Tekan tombol RST 2 kali berturut-turut untuk paksa masuk setup)
  int resetCount = prefs.getInt("reset_count", 0);
  bool forceSetup = false;
  if (resetCount >= 1) {
    Serial.println("\n>>> DOUBLE RESET TERDETEKSI! Masuk ke Mode Hotspot Setup... <<<");
    forceSetup = true;
    prefs.putInt("reset_count", 0);
  } else {
    prefs.putInt("reset_count", 1);
  }

  // 2. Baca kredensial dari NVS Flash (jika kosong, gunakan fallback default dari config.h)
  cfgSSID = prefs.getString("ssid", WIFI_SSID);
  cfgPass = prefs.getString("pass", WIFI_PASS);
  cfgServer = sanitizeHost(prefs.getString("server", SERVER_HOST));
  cfgToken = prefs.getString("token", DEVICE_TOKEN);

  Serial.printf("[CONFIG] SSID  : %s\n", cfgSSID.c_str());
  Serial.printf("[CONFIG] Server: %s\n", cfgServer.c_str());
  Serial.printf("[CONFIG] Token : %s\n", cfgToken.c_str());

  // 3. Inisialisasi Kamera
  bool camOk = false;
  for (int i = 1; i <= 3 && !camOk; i++) {
    camOk = initCamera();
    if (!camOk) {
      Serial.printf("[CAM] Inisialisasi gagal (percobaan %d dari 3)\n", i);
      esp_camera_deinit();
      delay(1000);
    }
  }
  if (!camOk) {
    Serial.println("[CAM] Kamera gagal! Cek pita kamera atau daya board.");
  }

  // 4. Tentukan Mode Awal: Jika dipaksa setup atau SSID masih kosong -> Masuk AP Mode
  if (forceSetup || cfgSSID.isEmpty() || cfgServer.isEmpty() || cfgToken.isEmpty()) {
    startAPMode();
    return;
  }

  // 5. Masuk Mode Normal (Station)
  currentMode = MODE_STATION;
  connectWifiSTA();
  if (currentMode == MODE_AP_SETUP) return; // Jika gagal sambung Wi-Fi, sudah dialihkan ke AP

  // 6. Handshake ke Server TrueNAS
  int handshakeRetries = 0;
  while (!handshake()) {
    handshakeRetries++;
    Serial.println("[HANDSHAKE] Gagal, ulangi 8 detik lagi...");
    delay(8000);
    if (WiFi.status() != WL_CONNECTED) connectWifiSTA();
    if (handshakeRetries >= 5) {
      Serial.println("[HANDSHAKE] 5 kali gagal. Mengalihkan ke Mode Hotspot Setup...");
      startAPMode();
      return;
    }
  }

  // 7. Mulai WebSocket Streaming Ingest ke TrueNAS
  String host = cfgServer;
  int port = 443;
  bool isSSL = true;
  int colon = host.indexOf(':');
  if (colon != -1) {
    port = host.substring(colon + 1).toInt();
    host = host.substring(0, colon);
    if (port != 443) isSSL = false;
  }

  snprintf(authHeader, sizeof(authHeader), "X-Device-Token: %s", cfgToken.c_str());
  ws.setExtraHeaders(authHeader);

  if (isSSL) {
    ws.beginSSL(host.c_str(), port, "/ws/ingest");
  } else {
    ws.begin(host.c_str(), port, "/ws/ingest");
  }

  ws.onEvent(onWsEvent);
  ws.setReconnectInterval(3000);
  ws.enableHeartbeat(20000, 8000, 3);
  bootTimeMs = millis();
}

void loop() {
  // Jika dalam Mode Hotspot Setup
  if (currentMode == MODE_AP_SETUP) {
    dnsServer.processNextRequest();
    webServer.handleClient();
    // Kedipkan LED cepat untuk tanda sedang dalam Mode Setup
    static uint32_t lastBlink = 0;
    if (millis() - lastBlink > 250) {
      lastBlink = millis();
      digitalWrite(LED_BUILTIN_PIN, !digitalRead(LED_BUILTIN_PIN));
    }
    return;
  }

  // Mode Normal (Station Streaming)
  ws.loop();
  uint32_t now = millis();

  // Reset count double-reset dibersihkan setelah 5 detik berjalan normal
  if (!doubleResetCleared && (now - bootTimeMs > 5000)) {
    prefs.putInt("reset_count", 0);
    doubleResetCleared = true;
  }

  if (WiFi.status() != WL_CONNECTED) {
    if (now - lastWifiWarn > 10000) {
      Serial.println("[WIFI] Wi-Fi terputus, mencoba menyambung ulang...");
      WiFi.reconnect();
      lastWifiWarn = now;
    }
    delay(200);
    return;
  }

  if (!wsConnected) {
    delay(10);
    return;
  }

  // Cetak log ringkasan tiap 10 detik
  if (now - lastFpsLog >= 10000) {
    float fps = (framesSent - framesAtLastLog) * 1000.0f / (now - lastFpsLog);
    Serial.printf("[STREAM] FPS: %.1f | Terkirim: %u | Gagal: %u | Heap: %u | RSSI: %d dBm\n",
                  fps, framesSent, sendFailures, ESP.getFreeHeap(), WiFi.RSSI());
    lastFpsLog = now;
    framesAtLastLog = framesSent;
  }

  if (now - lastFrameMs < 1000 / CAM_FPS) return;
  lastFrameMs = now;

  camera_fb_t *fb = esp_camera_fb_get();
  if (!fb) {
    Serial.println("[CAM] Gagal mengambil frame!");
    return;
  }

  size_t len = fb->len;
  uint32_t t0 = millis();
  bool ok = ws.sendBIN(fb->buf, len);
  uint32_t dt = millis() - t0;
  esp_camera_fb_return(fb);

  if (sessionFrames < 3 || (dt > 500 && now - lastSlowLog > 1000)) {
    Serial.printf("[FRAME] #%u: %u byte, kirim %u ms%s\n",
                  sessionFrames + 1, (unsigned)len, dt, ok ? "" : " (GAGAL)");
    lastSlowLog = now;
  }

  if (ok) {
    framesSent++;
    sessionFrames++;
    consecutiveFail = 0;
  } else {
    sendFailures++;
    if (++consecutiveFail >= 10) {
      Serial.println("[WS] Gagal kirim 10x berturut-turut, memutus koneksi untuk reconnect...");
      ws.disconnect();
      consecutiveFail = 0;
    }
  }
}
