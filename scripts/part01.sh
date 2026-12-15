name: Build AI Vision OCR APK v3.0

on:
  push:
    branches: [ main ]
  workflow_dispatch:

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout
        uses: actions/checkout@v4

      - name: Set up JDK 17
        uses: actions/setup-java@v4
        with:
          java-version: '17'
          distribution: 'temurin'

      - name: Setup Gradle
        uses: gradle/actions/setup-gradle@v4
        with:
          gradle-version: '8.7'

      - name: Generate All Project Files
        run: |
          mkdir -p app/src/main/java/com/aivision/terminal
          mkdir -p app/src/main/res/layout
          mkdir -p app/src/main/res/drawable
          mkdir -p app/src/main/res/values

          cat << 'EOF' > settings.gradle.kts
          pluginManagement {
              repositories {
                  google()
                  mavenCentral()
                  gradlePluginPortal()
              }
          }
          dependencyResolutionManagement {
              repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
              repositories {
                  google()
                  mavenCentral()
              }
          }
          rootProject.name = "OCRVision"
          include(":app")
          EOF

          cat << 'EOF' > build.gradle.kts
          plugins {
              id("com.android.application") version "8.5.2" apply false
              id("org.jetbrains.kotlin.android") version "1.9.24" apply false
          }
          EOF

          cat << 'EOF' > gradle.properties
          org.gradle.jvmargs=-Xmx2048m -Dfile.encoding=UTF-8
          android.useAndroidX=true
          kotlin.code.style=official
          android.nonTransitiveRClass=true
          EOF

          cat << 'EOF' > app/build.gradle.kts
          plugins {
              id("com.android.application")
              id("org.jetbrains.kotlin.android")
          }
          android {
              namespace = "com.aivision.terminal"
              compileSdk = 34
              defaultConfig {
                  applicationId = "com.aivision.terminal"
                  minSdk = 26
                  targetSdk = 34
                  versionCode = 3
                  versionName = "3.0"
              }
              compileOptions {
                  sourceCompatibility = JavaVersion.VERSION_17
                  targetCompatibility = JavaVersion.VERSION_17
              }
              kotlinOptions {
                  jvmTarget = "17"
              }
          }
          dependencies {
              implementation("androidx.core:core-ktx:1.13.1")
              implementation("androidx.appcompat:appcompat:1.7.0")
              implementation("com.google.android.material:material:1.12.0")
              implementation("com.google.mlkit:text-recognition:16.0.0")
              implementation("com.google.android.gms:play-services-tasks:18.2.0")
          }
          EOF

          cat << 'EOF' > app/src/main/AndroidManifest.xml
          <?xml version="1.0" encoding="utf-8"?>
          <manifest xmlns:android="http://schemas.android.com/apk/res/android">
              <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW" />
              <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
              <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PROJECTION" />
              <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
              <application
                  android:allowBackup="true"
                  android:label="AI Vision Terminal"
                  android:supportsRtl="true"
                  android:theme="@style/Theme.AIVisionTerminal">
                  <activity
                      android:name=".MainActivity"
                      android:exported="true">
                      <intent-filter>
                          <action android:name="android.intent.action.MAIN" />
                          <category android:name="android.intent.category.LAUNCHER" />
                      </intent-filter>
                  </activity>
                  <service
                      android:name=".OverlayService"
                      android:enabled="true"
                      android:exported="false"
                      android:foregroundServiceType="mediaProjection" />
              </application>
          </manifest>
          EOF

          cat << 'EOF' > app/src/main/res/values/themes.xml
          <resources>
              <style name="Theme.AIVisionTerminal" parent="Theme.AppCompat.DayNight.NoActionBar">
                  <item name="android:statusBarColor">#090D16</item>
                  <item name="android:navigationBarColor">#090D16</item>
              </style>
          </resources>
          EOF

          cat << 'EOF' > app/src/main/res/layout/activity_main.xml
          <?xml version="1.0" encoding="utf-8"?>
          <LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
              android:layout_width="match_parent"
              android:layout_height="match_parent"
              android:background="#090D16"
              android:gravity="center"
              android:orientation="vertical"
              android:padding="24dp">
              <TextView
                  android:layout_width="wrap_content"
                  android:layout_height="wrap_content"
                  android:text="AI Vision Terminal"
                  android:textColor="#38BDF8"
                  android:textSize="24sp"
                  android:textStyle="bold" />
              <TextView
                  android:id="@+id/tvStatus"
                  android:layout_width="match_parent"
                  android:layout_height="wrap_content"
                  android:layout_marginTop="12dp"
                  android:gravity="center"
                  android:text="الحالة: جاهز — فعّل الصلاحيات ثم شغّل النافذة العائمة"
                  android:textColor="#94A3B8"
                  android:textSize="13sp" />
              <Button
                  android:id="@+id/btnOverlayPerm"
                  android:layout_width="match_parent"
                  android:layout_height="50dp"
                  android:layout_marginTop="24dp"
                  android:backgroundTint="#1E293B"
                  android:text="1. تفعيل إذن الظهور فوق التطبيقات"
                  android:textColor="#E2E8F0" />
              <Button
                  android:id="@+id/btnStartHud"
                  android:layout_width="match_parent"
                  android:layout_height="54dp"
                  android:layout_marginTop="12dp"
                  android:backgroundTint="#10B981"
                  android:text="2. تشغيل HUD والتقاط الشاشة"
                  android:textColor="#FFFFFF"
                  android:textStyle="bold" />
              <Button
                  android:id="@+id/btnStopHud"
                  android:layout_width="match_parent"
                  android:layout_height="48dp"
                  android:layout_marginTop="12dp"
                  android:backgroundTint="#7F1D1D"
                  android:text="إيقاف النافذة العائمة"
                  android:textColor="#FFFFFF" />
          </LinearLayout>
          EOF

          cat << 'EOF' > app/src/main/res/layout/overlay_hud.xml
          <?xml version="1.0" encoding="utf-8"?>
          <LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
              android:id="@+id/hudRoot"
              android:layout_width="336dp"
              android:layout_height="wrap_content"
              android:background="@drawable/bg_hud_card"
              android:orientation="vertical"
              android:padding="12dp">
              <LinearLayout
                  android:layout_width="match_parent"
                  android:layout_height="wrap_content"
                  android:gravity="center_vertical"
                  android:orientation="horizontal"
                  android:layout_marginBottom="10dp">
                  <View
                      android:id="@+id/viewPulse"
                      android:layout_width="8dp"
                      android:layout_height="8dp"
                      android:background="@drawable/bg_pulse_dot"
                      android:layout_marginEnd="8dp" />
                  <TextView
                      android:layout_width="0dp"
                      android:layout_height="wrap_content"
                      android:layout_weight="1"
                      android:text="AI Vision Terminal"
                      android:textColor="#38BDF8"
                      android:textSize="13sp"
                      android:textStyle="bold" />
                  <TextView
                      android:id="@+id/tvPair"
                      android:layout_width="wrap_content"
                      android:layout_height="wrap_content"
                      android:background="@drawable/bg_chip"
                      android:paddingStart="8dp"
                      android:paddingEnd="8dp"
                      android:paddingTop="2dp"
                      android:paddingBottom="2dp"
                      android:text="CHART"
                      android:textColor="#E2E8F0"
                      android:textSize="9sp"
                      android:textStyle="bold"
                      android:layout_marginEnd="6dp" />
                  <TextView
                      android:id="@+id/btnMin"
                      android:layout_width="28dp"
                      android:layout_height="28dp"
                      android:gravity="center"
                      android:text="−"
                      android:textColor="#FFFFFF"
                      android:textSize="18sp" />
                  <TextView
                      android:id="@+id/btnClose"
                      android:layout_width="28dp"
                      android:layout_height="28dp"
                      android:gravity="center"
                      android:text="×"
                      android:textColor="#EF4444"
                      android:textSize="18sp" />
              </LinearLayout>
              <LinearLayout
                  android:id="@+id/hudBody"
                  android:layout_width="match_parent"
                  android:layout_height="wrap_content"
                  android:orientation="vertical">
                  <LinearLayout
                      android:layout_width="match_parent"
                      android:layout_height="wrap_content"
                      android:orientation="horizontal"
                      android:gravity="center_vertical">
                      <LinearLayout
                          android:layout_width="0dp"
                          android:layout_height="wrap_content"
                          android:layout_weight="1"
                          android:orientation="vertical">
                          <TextView
                              android:id="@+id/tvSignalPill"
                              android:layout_width="match_parent"
                              android:layout_height="46dp"
                              android:background="@drawable/bg_pill_wait"
                              android:gravity="center"
                              android:text="⏳ WAIT"
                              android:textColor="#FFFFFF"
                              android:textSize="15sp"
                              android:textStyle="bold" />
                          <ProgressBar
                              android:id="@+id/progressScore"
                              style="?android:attr/progressBarStyleHorizontal"
                              android:layout_width="match_parent"
                              android:layout_height="4dp"
                              android:layout_marginTop="6dp"
                              android:progressTint="#22D3EE"
                              android:progressBackgroundTint="#334155"
                              android:max="100"
                              android:progress="50" />
                          <LinearLayout
                              android:layout_width="match_parent"
                              android:layout_height="wrap_content"
                              android:orientation="horizontal"
                              android:layout_marginTop="6dp">
                              <TextView
                                  android:id="@+id/tvTrend"
                                  android:layout_width="0dp"
                                  android:layout_height="wrap_content"
                                  android:layout_weight="1"
                                  android:text="الاتجاه: —"
                                  android:textColor="#94A3B8"
                                  android:textSize="10sp" />
                              <TextView
                                  android:id="@+id/tvTimeframe"
                                  android:layout_width="wrap_content"
                                  android:layout_height="wrap_content"
                                  android:text="M1"
                                  android:textColor="#64748B"
                                  android:textSize="10sp"
                                  android:textStyle="bold" />
                          </LinearLayout>
                      </LinearLayout>
                      <FrameLayout
                          android:layout_width="68dp"
                          android:layout_height="68dp"
                          android:layout_marginStart="10dp"
                          android:background="@drawable/bg_score_ring">
                          <LinearLayout
                              android:layout_width="match_parent"
                              android:layout_height="match_parent"
                              android:gravity="center"
                              android:orientation="vertical">
                              <TextView
                                  android:id="@+id/tvScore"
                                  android:layout_width="wrap_content"
                                  android:layout_height="wrap_content"
                                  android:text="50"
                                  android:textColor="#FFFFFF"
                                  android:textSize="22sp"
                                  android:textStyle="bold" />
                              <TextView
                                  android:layout_width="wrap_content"
                                  android:layout_height="wrap_content"
                                  android:text="SCORE"
                                  android:textColor="#64748B"
                                  android:textSize="8sp" />
                          </LinearLayout>
                      </FrameLayout>
                  </LinearLayout>
                  <LinearLayout
                      android:layout_width="match_parent"
                      android:layout_height="wrap_content"
                      android:layout_marginTop="10dp"
                      android:orientation="horizontal"
                      android:weightSum="2">
                      <LinearLayout
                          android:layout_width="0dp"
                          android:layout_height="wrap_content"
                          android:layout_weight="1"
                          android:background="@drawable/bg_tile"
                          android:orientation="vertical"
                          android:padding="8dp"
                          android:layout_marginEnd="4dp">
                          <TextView
                              android:layout_width="wrap_content"
                              android:layout_height="wrap_content"
                              android:text="▲ الدعم Support"
                              android:textColor="#10B981"
                              android:textSize="9sp" />
                          <TextView
                              android:id="@+id/tvSupport"
                              android:layout_width="wrap_content"
                              android:layout_height="wrap_content"
                              android:layout_marginTop="2dp"
                              android:text="---"
                              android:textColor="#34D399"
                              android:textSize="14sp"
                              android:textStyle="bold"
                              android:fontFamily="monospace" />
                      </LinearLayout>
                      <LinearLayout
                          android:layout_width="0dp"
                          android:layout_height="wrap_content"
                          android:layout_weight="1"
                          android:background="@drawable/bg_tile"
                          android:orientation="vertical"
                          android:padding="8dp"
                          android:layout_marginStart="4dp">
                          <TextView
                              android:layout_width="wrap_content"
                              android:layout_height="wrap_content"
                              android:text="▼ المقاومة Resistance"
                              android:textColor="#EF4444"
                              android:textSize="9sp" />
                          <TextView
                              android:id="@+id/tvResistance"
                              android:layout_width="wrap_content"
                              android:layout_height="wrap_content"
                              android:layout_marginTop="2dp"
                              android:text="---"
                              android:textColor="#F87171"
                              android:textSize="14sp"
                              android:textStyle="bold"
                              android:fontFamily="monospace" />
                      </LinearLayout>
                  </LinearLayout>
                  <LinearLayout
                      android:layout_width="match_parent"
                      android:layout_height="wrap_content"
                      android:layout_marginTop="6dp"
                      android:orientation="horizontal"
                      android:weightSum="2">
                      <LinearLayout
                          android:layout_width="0dp"
                          android:layout_height="wrap_content"
                          android:layout_weight="1"
                          android:background="@drawable/bg_tile"
                          android:orientation="vertical"
                          android:padding="8dp"
                          android:layout_marginEnd="4dp">
                          <TextView
                              android:layout_width="wrap_content"
                              android:layout_height="wrap_content"
                              android:text="الشموع المنفصلة"
                              android:textColor="#94A3B8"
                              android:textSize="9sp" />
                          <TextView
                              android:id="@+id/tvCandlePixels"
                              android:layout_width="wrap_content"
                              android:layout_height="wrap_content"
                              android:layout_marginTop="2dp"
                              android:text="🟢 0 | 🔴 0"
                              android:textColor="#F8FAFC"
                              android:textSize="12sp"
                              android:textStyle="bold" />
                      </LinearLayout>
                      <LinearLayout
                          android:layout_width="0dp"
                          android:layout_height="wrap_content"
                          android:layout_weight="1"
                          android:background="@drawable/bg_tile"
                          android:orientation="vertical"
                          android:padding="8dp"
                          android:layout_marginStart="4dp">
                          <TextView
                              android:layout_width="wrap_content"
                              android:layout_height="wrap_content"
                              android:text="حالة السوق والنمط"
                              android:textColor="#94A3B8"
                              android:textSize="9sp" />
                          <TextView
                              android:id="@+id/tvRegime"
                              android:layout_width="wrap_content"
                              android:layout_height="wrap_content"
                              android:layout_marginTop="2dp"
                              android:text="---"
                              android:textColor="#FBBF24"
                              android:textSize="11sp"
                              android:textStyle="bold" />
                      </LinearLayout>
                  </LinearLayout>
                  <TextView
                      android:id="@+id/tvBreakdown"
                      android:layout_width="match_parent"
                      android:layout_height="wrap_content"
                      android:layout_marginTop="8dp"
                      android:gravity="center"
                      android:background="@drawable/bg_tile_dark"
                      android:padding="6dp"
                      android:text="MOM: -- | POS: -- | SLP: --"
                      android:textColor="#94A3B8"
                      android:textSize="10sp"
                      android:fontFamily="monospace" />
                  <TextView
                      android:id="@+id/tvConflictWarning"
                      android:layout_width="match_parent"
                      android:layout_height="wrap_content"
                      android:layout_marginTop="6dp"
                      android:gravity="center"
                      android:padding="6dp"
                      android:text=""
                      android:textColor="#1C1917"
                      android:background="@drawable/bg_warning"
                      android:textSize="10sp"
                      android:textStyle="bold"
                      android:visibility="gone" />
                  <LinearLayout
                      android:layout_width="match_parent"
                      android:layout_height="wrap_content"
                      android:layout_marginTop="8dp"
                      android:orientation="horizontal">
                      <TextView
                          android:id="@+id/btnAutoScan"
                          android:layout_width="0dp"
                          android:layout_height="32dp"
                          android:layout_weight="1"
                          android:background="@drawable/bg_tile"
                          android:gravity="center"
                          android:text="تلقائي: OFF"
                          android:textColor="#CBD5E1"
                          android:textSize="10sp"
                          android:textStyle="bold"
                          android:layout_marginEnd="4dp" />
                      <TextView
                          android:id="@+id/btnTtsToggle"
                          android:layout_width="0dp"
                          android:layout_height="32dp"
                          android:layout_weight="1"
                          android:background="@drawable/bg_tile"
                          android:gravity="center"
                          android:text="صوت: ON"
                          android:textColor="#CBD5E1"
                          android:textSize="10sp"
                          android:textStyle="bold"
                          android:layout_marginStart="4dp" />
                  </LinearLayout>
                  <LinearLayout
                      android:layout_width="match_parent"
                      android:layout_height="wrap_content"
                      android:layout_marginTop="8dp"
                      android:orientation="horizontal">
                      <TextView
                          android:id="@+id/btnScanChart"
                          android:layout_width="0dp"
                          android:layout_height="40dp"
                          android:layout_weight="1"
                          android:background="@drawable/bg_btn_green"
                          android:gravity="center"
                          android:text="مسح الشارت 🔍"
                          android:textColor="#FFFFFF"
                          android:textSize="11sp"
                          android:textStyle="bold"
                          android:layout_marginEnd="4dp" />
                      <TextView
                          android:id="@+id/btnScanScreen"
                          android:layout_width="0dp"
                          android:layout_height="40dp"
                          android:layout_weight="1"
                          android:background="@drawable/bg_btn_blue"
                          android:gravity="center"
                          android:text="مسح الشاشة 📸"
                          android:textColor="#FFFFFF"
                          android:textSize="11sp"
                          android:textStyle="bold"
                          android:layout_marginStart="4dp" />
                  </LinearLayout>
                  <TextView
                      android:id="@+id/tvUpdated"
                      android:layout_width="match_parent"
                      android:layout_height="wrap_content"
                      android:layout_marginTop="6dp"
                      android:gravity="center"
                      android:text="آخر مسح: —"
                      android:textColor="#64748B"
                      android:textSize="9sp" />
              </LinearLayout>
          </LinearLayout>
          EOF

          cat << 'EOF' > app/src/main/res/drawable/bg_hud_card.xml
          <?xml version="1.0" encoding="utf-8"?>
          <shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
              <solid android:color="#EE0B1120" />
              <corners android:radius="14dp" />
              <stroke android:width="1dp" android:color="#334155" />
          </shape>
          EOF

          cat << 'EOF' > app/src/main/res/drawable/bg_pulse_dot.xml
          <?xml version="1.0" encoding="utf-8"?>
          <shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="oval">
              <solid android:color="#22C55E" />
          </shape>
          EOF

          cat << 'EOF' > app/src/main/res/drawable/bg_chip.xml
          <?xml version="1.0" encoding="utf-8"?>
          <shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
              <solid android:color="#1E293B" />
              <corners android:radius="10dp" />
              <stroke android:width="1dp" android:color="#38BDF8" />
          </shape>
          EOF

          cat << 'EOF' > app/src/main/res/drawable/bg_score_ring.xml
          <?xml version="1.0" encoding="utf-8"?>
          <shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="oval">
              <solid android:color="#0F172A" />
              <stroke android:width="2dp" android:color="#22D3EE" />
          </shape>
          EOF

          cat << 'EOF' > app/src/main/res/drawable/bg_tile.xml
          <?xml version="1.0" encoding="utf-8"?>
          <shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
              <solid android:color="#162033" />
              <corners android:radius="8dp" />
              <stroke android:width="1dp" android:color="#1E293B" />
          </shape>
          EOF

          cat << 'EOF' > app/src/main/res/drawable/bg_tile_dark.xml
          <?xml version="1.0" encoding="utf-8"?>
          <shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
              <solid android:color="#0F172A" />
              <corners android:radius="6dp" />
              <stroke android:width="1dp" android:color="#1E293B" />
          </shape>
          EOF

          cat << 'EOF' > app/src/main/res/drawable/bg_warning.xml
          <?xml version="1.0" encoding="utf-8"?>
          <shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
              <solid android:color="#FBBF24" />
              <corners android:radius="6dp" />
          </shape>
          EOF

          cat << 'EOF' > app/src/main/res/drawable/bg_pill_wait.xml
          <?xml version="1.0" encoding="utf-8"?>
          <shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
              <gradient android:startColor="#334155" android:endColor="#475569" android:angle="0" />
              <corners android:radius="10dp" />
          </shape>
          EOF

          cat << 'EOF' > app/src/main/res/drawable/bg_pill_buy.xml
          <?xml version="1.0" encoding="utf-8"?>
          <shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
              <gradient android:startColor="#065F46" android:endColor="#10B981" android:angle="0" />
              <corners android:radius="10dp" />
          </shape>
          EOF

          cat << 'EOF' > app/src/main/res/drawable/bg_pill_sell.xml
          <?xml version="1.0" encoding="utf-8"?>
          <shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
              <gradient android:startColor="#7F1D1D" android:endColor="#EF4444" android:angle="0" />
              <corners android:radius="10dp" />
          </shape>
          EOF

          cat << 'EOF' > app/src/main/res/drawable/bg_btn_green.xml
          <?xml version="1.0" encoding="utf-8"?>
          <shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
              <gradient android:startColor="#059669" android:endColor="#10B981" android:angle="0" />
              <corners android:radius="8dp" />
          </shape>
          EOF

          cat << 'EOF' > app/src/main/res/drawable/bg_btn_blue.xml
          <?xml version="1.0" encoding="utf-8"?>
          <shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
              <gradient android:startColor="#2563EB" android:endColor="#3B82F6" android:angle="0" />
              <corners android:radius="8dp" />
          </shape>
          EOF

          cat << 'EOF' > app/src/main/java/com/aivision/terminal/MainActivity.kt
          package com.aivision.terminal

          import android.Manifest
          import android.app.Activity
          import android.content.Intent
          import android.content.pm.PackageManager
          import android.media.projection.MediaProjectionManager
          import android.net.Uri
          import android.os.Build
          import android.os.Bundle
          import android.provider.Settings
          import android.widget.Button
          import android.widget.TextView
          import android.widget.Toast
          import androidx.activity.result.contract.ActivityResultContracts
          import androidx.appcompat.app.AppCompatActivity
          import androidx.core.content.ContextCompat

          class MainActivity : AppCompatActivity() {

              private lateinit var tvStatus: TextView

              private val screenCaptureLauncher =
                  registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
                      if (result.resultCode == Activity.RESULT_OK && result.data != null) {
                          val serviceIntent = Intent(this, OverlayService::class.java).apply {
                              putExtra(OverlayService.EXTRA_RESULT_CODE, result.resultCode)
                              putExtra(OverlayService.EXTRA_RESULT_DATA, result.data)
                          }
                          if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                              startForegroundService(serviceIntent)
                          } else {
                              startService(serviceIntent)
                          }
                          tvStatus.text = "الحالة: النافذة العائمة تعمل بدقة كاملة ✅"
                      } else {
                          Toast.makeText(this, "تم رفض إذن التقاط الشاشة", Toast.LENGTH_SHORT).show()
                      }
                  }

              override fun onCreate(savedInstanceState: Bundle?) {
                  super.onCreate(savedInstanceState)
                  setContentView(R.layout.activity_main)
                  tvStatus = findViewById(R.id.tvStatus)
                  requestNotificationPermissionIfNeeded()

                  findViewById<Button>(R.id.btnOverlayPerm).setOnClickListener {
                      if (!Settings.canDrawOverlays(this)) {
                          val intent = Intent(
                              Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                              Uri.parse("package:$packageName")
                          )
                          startActivity(intent)
                      } else {
                          Toast.makeText(this, "إذن الظهور فوق التطبيقات مفعّل بالفعل ✅", Toast.LENGTH_SHORT).show()
                      }
                  }

                  findViewById<Button>(R.id.btnStartHud).setOnClickListener {
                      if (!Settings.canDrawOverlays(this)) {
                          Toast.makeText(this, "فعّل إذن الظهور فوق التطبيقات أولًا", Toast.LENGTH_SHORT).show()
                          return@setOnClickListener
                      }
                      val mgr = getSystemService(MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
                      screenCaptureLauncher.launch(mgr.createScreenCaptureIntent())
                  }

                  findViewById<Button>(R.id.btnStopHud).setOnClickListener {
                      stopService(Intent(this, OverlayService::class.java))
                      tvStatus.text = "الحالة: متوقف"
                  }
              }

              private fun requestNotificationPermissionIfNeeded() {
                  if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                      if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                          != PackageManager.PERMISSION_GRANTED
                      ) {
                          requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 101)
                      }
                  }
              }
          }
          EOF

          cat << 'EOF' > app/src/main/java/com/aivision/terminal/PriceAxisCalibrator.kt
          package com.aivision.terminal

          import android.graphics.Bitmap
          import com.google.android.gms.tasks.Tasks
          import com.google.mlkit.vision.common.InputImage
          import com.google.mlkit.vision.text.TextRecognition
          import com.google.mlkit.vision.text.latin.TextRecognizerOptions
          import java.util.Locale
          import java.util.concurrent.TimeUnit
          import kotlin.math.abs

          data class PriceTick(
              val y: Float,
              val value: Double,
              val isCurrent: Boolean = false
          )

          data class AxisCalibration(
              val slope: Double,
              val intercept: Double,
              val minPrice: Double,
              val maxPrice: Double,
              val decimals: Int,
              val currentPrice: Double?,
              val inlierCount: Int
          ) {
              fun yToPrice(y: Float): Double = slope * y.toDouble() + intercept
              fun formatPrice(price: Double): String = String.format(Locale.US, "%.${decimals}f", price)
          }

          data class OcrChartMetadata(
              val pair: String?,
              val timeframe: String?,
              val calibration: AxisCalibration?
          )

          object PriceAxisCalibrator {

              private val PAIR_REGEX = Regex(
                  "([A-Z]{3}/[A-Z]{3}(?:[\\s_-]?OTC)?|[A-Z]{6}(?:[\\s_-]?OTC)?|XAUUSD|XAGUSD|BTCUSD|ETHUSD|US30|NAS100|SPX500)"
              )
              private val TF_REGEX = Regex("\\b(M1|M5|M15|M30|H1|H4|D1|1M|5M|15M|30M|1H)\\b")
              private val PRICE_REGEX = Regex("\\d{1,6}(?:\\.\\d{1,5})?")

              fun extractMetadataAndCalibrate(fullBmp: Bitmap): OcrChartMetadata {
                  return try {
                      val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)

                      val topStart = (fullBmp.height * 0.05).toInt()
                      val headerH = (fullBmp.height * 0.22).toInt().coerceAtLeast(1)
                      val headerBmp = Bitmap.createBitmap(fullBmp, 0, topStart, fullBmp.width, headerH)
                      val headerRes = Tasks.await(
                          recognizer.process(InputImage.fromBitmap(headerBmp, 0)),
                          1200,
                          TimeUnit.MILLISECONDS
                      )
                      headerBmp.recycle()

                      val headerText = headerRes?.text.orEmpty()
                          .replace("\n", " ")
                          .uppercase(Locale.US)
                      val pair = PAIR_REGEX.find(headerText)?.value?.replace(Regex("\\s+"), " ")?.trim()

                      val tfTop = (fullBmp.height * 0.12).toInt()
                      val tfHeight = (fullBmp.height * 0.65).toInt().coerceAtLeast(1)
                      val tfBmp = Bitmap.createBitmap(
                          fullBmp,
                          (fullBmp.width * 0.65).toInt(),
                          tfTop,
                          (fullBmp.width * 0.25).toInt().coerceAtLeast(1),
                          tfHeight
                      )
                      val tfRes = Tasks.await(
                          recognizer.process(InputImage.fromBitmap(tfBmp, 0)),
                          800,
                          TimeUnit.MILLISECONDS
                      )
                      tfBmp.recycle()

                      val combinedTfText = headerText + " " + tfRes?.text.orEmpty().uppercase(Locale.US)
                      val timeframe = TF_REGEX.find(combinedTfText)?.value

                      val axisLeft = (fullBmp.width * 0.80).toInt()
                      val axisTop = (fullBmp.height * 0.11).toInt()
                      val axisW = (fullBmp.width - axisLeft).coerceAtLeast(1)
                      val axisH = (fullBmp.height * 0.67).toInt().coerceAtMost(fullBmp.height - axisTop).coerceAtLeast(1)

                      val axisBmp = Bitmap.createBitmap(fullBmp, axisLeft, axisTop, axisW, axisH)
                      val axisRes = Tasks.await(
                          recognizer.process(InputImage.fromBitmap(axisBmp, 0)),
                          1200,
                          TimeUnit.MILLISECONDS
                      )
                      axisBmp.recycle()

                      val rawTicks = mutableListOf<PriceTick>()
                      axisRes?.textBlocks?.forEach { block ->
                          block.lines.forEach { line ->
                              val box = line.boundingBox ?: return@forEach
                              val cleanText = line.text.trim().replace(",", ".")
                              if (cleanText.contains(":")) return@forEach
                              val match = PRICE_REGEX.find(cleanText) ?: return@forEach
                              val value = match.value.toDoubleOrNull() ?: return@forEach
                              if (value <= 0.0001) return@forEach
                              val globalY = axisTop + box.exactCenterY()
                              rawTicks.add(PriceTick(y = globalY, value = value))
                          }
                      }

                      val calibration = fitMonotonicCalibration(rawTicks)
                      OcrChartMetadata(pair = pair, timeframe = timeframe, calibration = calibration)
                  } catch (_: Exception) {
                      OcrChartMetadata(null, null, null)
                  }
              }

              fun fitMonotonicCalibration(rawTicks: List<PriceTick>): AxisCalibration? {
                  val sorted = rawTicks.sortedBy { it.y }
                  if (sorted.size < 2) return null

                  var bestCluster = emptyList<PriceTick>()
                  for (anchor in sorted) {
                      val cluster = sorted.filter { it.value >= anchor.value * 0.78 && it.value <= anchor.value * 1.25 }
                      if (cluster.size > bestCluster.size) {
                          bestCluster = cluster
                      }
                  }
                  if (bestCluster.size < 2) return null

                  val slopes = mutableListOf<Double>()
                  for (i in bestCluster.indices) {
                      for (j in i + 1 until bestCluster.size) {
                          val dy = (bestCluster[j].y - bestCluster[i].y).toDouble()
                          val dp = bestCluster[j].value - bestCluster[i].value
                          if (dy > 14.0 && dp < -1e-6) {
                              slopes.add(dp / dy)
                          }
                      }
                  }
                  if (slopes.isEmpty()) return null
                  slopes.sort()
                  val medianSlope = slopes[slopes.size / 2]

                  val inliers = linkedSetOf<PriceTick>()
                  for (i in bestCluster.indices) {
                      for (j in i + 1 until bestCluster.size) {
                          val dy = (bestCluster[j].y - bestCluster[i].y).toDouble()
                          val dp = bestCluster[j].value - bestCluster[i].value
                          if (dy > 14.0 && dp < -1e-6) {
                              val s = dp / dy
                              if (abs(s - medianSlope) <= abs(medianSlope) * 0.35) {
                                  inliers.add(bestCluster[i])
                                  inliers.add(bestCluster[j])
                              }
                          }
                      }
                  }

                  val clean = inliers.sortedBy { it.y }
                  if (clean.size < 2) return null

                  val n = clean.size.toDouble()
                  var sumY = 0.0
                  var sumP = 0.0
                  var sumYY = 0.0
                  var sumYP = 0.0
                  for (t in clean) {
                      val y = t.y.toDouble()
                      sumY += y
                      sumP += t.value
                      sumYY += y * y
                      sumYP += y * t.value
                  }
                  val denom = n * sumYY - sumY * sumY
                  if (abs(denom) < 1e-9) return null

                  val slope = (n * sumYP - sumY * sumP) / denom
                  if (slope >= 0.0) return null
                  val intercept = (sumP - slope * sumY) / n

                  val prices = clean.map { it.value }
                  val maxVal = prices.maxOrNull() ?: 10.0
                  val decimals = when {
                      maxVal < 5.0 -> 5
                      maxVal < 200.0 -> 3
                      else -> 2
                  }

                  return AxisCalibration(
                      slope = slope,
                      intercept = intercept,
                      minPrice = prices.minOrNull() ?: 0.0,
                      maxPrice = maxVal,
                      decimals = decimals,
                      currentPrice = null,
                      inlierCount = clean.size
                  )
              }
          }
          EOF

          cat << 'EOF' > app/src/main/java/com/aivision/terminal/CandleSegmenter.kt
          package com.aivision.terminal

          import android.graphics.Bitmap
          import kotlin.math.max
          import kotlin.math.min

          data class ColumnSample(
              val x: Int,
              val greenCount: Int,
              val redCount: Int,
              val minY: Int,
              val maxY: Int,
              val bodyMinY: Int,
              val bodyMaxY: Int
          )

          data class SegmentedCandle(
              val index: Int,
              val xCenter: Int,
              val topY: Int,
              val bottomY: Int,
              val bodyTopY: Int,
              val bodyBottomY: Int,
              val isBullish: Boolean,
              val totalHeight: Int,
              val bodyHeight: Int,
              val upperWickRatio: Float,
              val lowerWickRatio: Float
          ) {
              val closeY: Int get() = if (isBullish) bodyTopY else bodyBottomY
          }

          object CandleSegmenter {

              private fun isGreen(r: Int, g: Int, b: Int): Boolean = g > r + 24 && g > b + 18 && g > 85
              private fun isRed(r: Int, g: Int, b: Int): Boolean = r > g + 24 && r > b + 18 && r > 95

              fun extractCandles(chartBmp: Bitmap, globalTopOffset: Int, globalLeftOffset: Int): List<SegmentedCandle> {
                  val w = chartBmp.width
                  val h = chartBmp.height
                  val pixels = IntArray(w * h)
                  chartBmp.getPixels(pixels, 0, w, 0, 0, w, h)

                  val stepX = 2
                  val stepY = 2
                  val activeColumns = mutableListOf<ColumnSample>()

                  for (x in 0 until w step stepX) {
                      var gCount = 0
                      var rCount = 0
                      var minY = h
                      var maxY = 0
                      val ys = ArrayList<Int>(32)

                      for (y in 0 until h step stepY) {
                          val c = pixels[y * w + x]
                          val r = (c shr 16) and 0xFF
                          val g = (c shr 8) and 0xFF
                          val b = c and 0xFF
                          when {
                              isGreen(r, g, b) -> {
                                  gCount++
                                  if (y < minY) minY = y
                                  if (y > maxY) maxY = y
                                  ys.add(y)
                              }
                              isRed(r, g, b) -> {
                                  rCount++
                                  if (y < minY) minY = y
                                  if (y > maxY) maxY = y
                                  ys.add(y)
                              }
                          }
                      }

                      if (gCount + rCount >= 3 && ys.isNotEmpty()) {
                          val bMin = ys[(ys.size * 0.15).toInt().coerceIn(0, ys.lastIndex)]
                          val bMax = ys[(ys.size * 0.85).toInt().coerceIn(0, ys.lastIndex)]
                          activeColumns.add(
                              ColumnSample(
                                  x = globalLeftOffset + x,
                                  greenCount = gCount,
                                  redCount = rCount,
                                  minY = globalTopOffset + minY,
                                  maxY = globalTopOffset + maxY,
                                  bodyMinY = globalTopOffset + bMin,
                                  bodyMaxY = globalTopOffset + bMax
                              )
                          )
                      }
                  }

                  if (activeColumns.isEmpty()) return emptyList()

                  val maxGap = stepX * 2
                  val maxCandleWidth = max(24, (w * 0.055).toInt())
                  val groups = mutableListOf<MutableList<ColumnSample>>()
                  var current = mutableListOf(activeColumns[0])

                  for (i in 1 until activeColumns.size) {
                      val prev = current.last()
                      val curr = activeColumns[i]
                      val samePolarity = (curr.greenCount >= curr.redCount) == (prev.greenCount >= prev.redCount)
                      if (curr.x - prev.x <= maxGap && samePolarity) {
                          current.add(curr)
                      } else {
                          groups.add(current)
                          current = mutableListOf(curr)
                      }
                  }
                  groups.add(current)

                  val candles = mutableListOf<SegmentedCandle>()
                  for (g in groups) {
                      val width = g.last().x - g.first().x + stepX
                      if (width > maxCandleWidth) continue

                      var totalG = 0
                      var totalR = 0
                      var topY = Int.MAX_VALUE
                      var bottomY = 0
                      val bodyMins = ArrayList<Int>(g.size)
                      val bodyMaxs = ArrayList<Int>(g.size)

                      for (col in g) {
                          totalG += col.greenCount
                          totalR += col.redCount
                          topY = min(topY, col.minY)
                          bottomY = max(bottomY, col.maxY)
                          bodyMins.add(col.bodyMinY)
                          bodyMaxs.add(col.bodyMaxY)
                      }

                      val totalHeight = max(1, bottomY - topY)
                      if (totalHeight < 6) continue

                      bodyMins.sort()
                      bodyMaxs.sort()
                      val rawBodyTop = bodyMins[(bodyMins.size * 0.35).toInt().coerceIn(0, bodyMins.lastIndex)]
                      val rawBodyBot = bodyMaxs[(bodyMaxs.size * 0.65).toInt().coerceIn(0, bodyMaxs.lastIndex)]
                      val cleanBodyTop = max(topY, min(rawBodyTop, rawBodyBot))
                      val cleanBodyBot = min(bottomY, max(rawBodyTop, rawBodyBot))
                      val bodyHeight = max(1, cleanBodyBot - cleanBodyTop)

                      val upperWick = max(0, cleanBodyTop - topY).toFloat()
                      val lowerWick = max(0, bottomY - cleanBodyBot).toFloat()

                      candles.add(
                          SegmentedCandle(
                              index = candles.size,
                              xCenter = (g.first().x + g.last().x) / 2,
                              topY = topY,
                              bottomY = bottomY,
                              bodyTopY = cleanBodyTop,
                              bodyBottomY = cleanBodyBot,
                              isBullish = totalG >= totalR,
                              totalHeight = totalHeight,
                              bodyHeight = bodyHeight,
                              upperWickRatio = upperWick / totalHeight.toFloat(),
                              lowerWickRatio = lowerWick / totalHeight.toFloat()
                          )
                      )
                  }
                  return candles
              }
          }
          EOF

          cat << 'EOF' > app/src/main/java/com/aivision/terminal/ChartAnalyzer.kt
          package com.aivision.terminal

          import android.content.Context
          import android.graphics.Bitmap
          import kotlin.math.abs
          import kotlin.math.max
          import kotlin.math.roundToInt

          object ChartAnalyzer {

              data class Result(
                  val signalText: String,
                  val signalBackground: Int,
                  val score: Int,
                  val bullishCandles: Int,
                  val bearishCandles: Int,
                  val supportText: String,
                  val resistanceText: String,
                  val regimeText: String,
                  val trendText: String,
                  val patternText: String,
                  val pair: String,
                  val timeframe: String,
                  val breakdown: String,
                  val conflict: String?
              )

              fun analyze(
                  ctx: Context,
                  fullBmp: Bitmap,
                  chartBmp: Bitmap,
                  cropLeft: Int,
                  cropTop: Int
              ): Result {
                  val ocr = PriceAxisCalibrator.extractMetadataAndCalibrate(fullBmp)
                  val candles = CandleSegmenter.extractCandles(chartBmp, cropTop, cropLeft)

                  if (candles.size < 3) {
                      return Result(
                          signalText = "⏳ WAIT",
                          signalBackground = R.drawable.bg_pill_wait,
                          score = 50,
                          bullishCandles = candles.count { it.isBullish },
                          bearishCandles = candles.count { !it.isBullish },
                          supportText = "---",
                          resistanceText = "---",
                          regimeText = "بيانات غير كافية",
                          trendText = "—",
                          patternText = "—",
                          pair = ocr.pair ?: "CHART",
                          timeframe = ocr.timeframe ?: "M1",
                          breakdown = "MOM: -- | POS: -- | SLOPE: --",
                          conflict = "لم يتم رصد عدد كافٍ من الشموع داخل منطقة الشارت"
                      )
                  }

                  val bullCount = candles.count { it.isBullish }
                  val bearCount = candles.size - bullCount
                  val overallBullRatio = bullCount.toFloat() / candles.size.toFloat()

                  val recent = candles.takeLast(6)
                  var bullWeight = 0.0
                  var totalWeight = 0.0
                  val chartH = chartBmp.height.coerceAtLeast(1)
                  recent.forEachIndexed { idx, c ->
                      val recency = 1.0 + idx * 0.42
                      val sizeW = (c.bodyHeight.toDouble() / (chartH * 0.06)).coerceIn(0.6, 2.2)
                      val w = recency * sizeW
                      totalWeight += w
                      if (c.isBullish) bullWeight += w
                  }
                  val recentBullRatio = if (totalWeight > 0.0) (bullWeight / totalWeight).toFloat() else 0.5f

                  val n = candles.size.toDouble()
                  var sumX = 0.0
                  var sumY = 0.0
                  var sumXX = 0.0
                  var sumXY = 0.0
                  candles.forEachIndexed { i, c ->
                      val x = i.toDouble()
                      val y = c.closeY.toDouble()
                      sumX += x
                      sumY += y
                      sumXX += x * x
                      sumXY += x * y
                  }
                  val denom = max(1e-6, n * sumXX - sumX * sumX)
                  val pixelSlope = (n * sumXY - sumX * sumY) / denom
                  val clampedSlope = (-pixelSlope / max(1.0, chartH * 0.035)).coerceIn(-1.0, 1.0)

                  val globalTopY = candles.minOf { it.topY }
                  val globalBotY = candles.maxOf { it.bottomY }
                  val spanY = max(1, globalBotY - globalTopY)
                  val last = candles.last()
                  val prev = candles[candles.size - 2]

                  val swingHighs = mutableListOf<Int>()
                  val swingLows = mutableListOf<Int>()
                  for (i in 1 until candles.size - 1) {
                      if (candles[i].topY <= candles[i - 1].topY && candles[i].topY <= candles[i + 1].topY) {
                          swingHighs.add(candles[i].topY)
                      }
                      if (candles[i].bottomY >= candles[i - 1].bottomY && candles[i].bottomY >= candles[i + 1].bottomY) {
                          swingLows.add(candles[i].bottomY)
                      }
                  }
                  val tol = spanY * 0.08
                  val resY = clusterLevels(swingHighs, tol).firstOrNull { it <= last.closeY + spanY * 0.05 }
                      ?: globalTopY.toDouble()
                  val supY = clusterLevels(swingLows, tol).firstOrNull { it >= last.closeY - spanY * 0.05 }
                      ?: globalBotY.toDouble()

                  val pricePos = (1f - (last.closeY - globalTopY).toFloat() / spanY.toFloat()).coerceIn(0f, 1f)

                  var patternPts = 0
                  var patternLabel = "حركة طبيعية"
                  val last3 = candles.takeLast(3)
                  when {
                      last.isBullish && !prev.isBullish && last.bodyHeight > prev.bodyHeight * 1.15 -> {
                          patternPts = 10
                          patternLabel = "ابتلاع شرائي"
                      }
                      !last.isBullish && prev.isBullish && last.bodyHeight > prev.bodyHeight * 1.15 -> {
                          patternPts = -10
                          patternLabel = "ابتلاع بيعي"
                      }
                      last.lowerWickRatio >= 0.48f && pricePos < 0.35f -> {
                          patternPts = 9
                          patternLabel = "رفض صاعد (Pin Bar)"
                      }
                      last.upperWickRatio >= 0.48f && pricePos > 0.65f -> {
                          patternPts = -9
                          patternLabel = "رفض هابط (Shooting Star)"
                      }
                      last3.size == 3 && last3.all { it.isBullish } -> {
                          patternPts = 7
                          patternLabel = "3 شموع صاعدة"
                      }
                      last3.size == 3 && last3.all { !it.isBullish } -> {
                          patternPts = -7
                          patternLabel = "3 شموع هابطة"
                      }
                  }

                  val slopePts = (clampedSlope * 18.0).roundToInt()
                  val momPts = ((recentBullRatio - 0.5f) * 2f * 22f).roundToInt()
                  val overallPts = ((overallBullRatio - 0.5f) * 2f * 8f).roundToInt()
                  val zonePts = when {
                      pricePos <= 0.22f && recentBullRatio >= 0.52f -> 6
                      pricePos >= 0.78f && recentBullRatio <= 0.48f -> -6
                      pricePos >= 0.90f && recentBullRatio > 0.60f -> -5
                      pricePos <= 0.10f && recentBullRatio < 0.40f -> 5
                      else -> 0
                  }

                  val score = (50 + slopePts + momPts + overallPts + patternPts + zonePts).coerceIn(0, 100)

                  val (signalText, bg) = when {
                      score >= 72 -> "🚀 STRONG BUY" to R.drawable.bg_pill_buy
                      score >= 60 -> "✅ BUY" to R.drawable.bg_pill_buy
                      score <= 28 -> "🔻 STRONG SELL" to R.drawable.bg_pill_sell
                      score <= 40 -> "❌ SELL" to R.drawable.bg_pill_sell
                      else -> "⏳ WAIT" to R.drawable.bg_pill_wait
                  }

                  val trend = when {
                      clampedSlope > 0.18 -> "صاعد 🔼"
                      clampedSlope < -0.18 -> "هابط 🔽"
                      else -> "عرضي ⏸"
                  }
                  val regime = when {
                      recentBullRatio > 0.64f && clampedSlope > 0.15 -> "صعود زخم قوي 📈"
                      recentBullRatio > 0.55f -> "زخم صاعد ↗"
                      recentBullRatio < 0.36f && clampedSlope < -0.15 -> "هبوط زخم قوي 📉"
                      recentBullRatio < 0.45f -> "ضغط بيعي ↘"
                      else -> "تذبذب عرضي ➡"
                  }

                  val conflict = when {
                      clampedSlope > 0.25 && recentBullRatio < 0.38f -> "تعارض: الاتجاه صاعد لكن الشموع الأخيرة هابطة"
                      clampedSlope < -0.25 && recentBullRatio > 0.62f -> "تعارض: الاتجاه هابط مع ارتداد صاعد حالي"
                      pricePos > 0.86f && score >= 60 -> "تنبيه: السعر قريب جداً من المقاومة"
                      pricePos < 0.14f && score <= 40 -> "تنبيه: السعر قريب جداً من الدعم"
                      else -> null
                  }

                  val cal = ocr.calibration
                  val supText = cal?.formatPrice(cal.yToPrice(supY.toFloat())) ?: "دعم مرئي"
                  val resText = cal?.formatPrice(cal.yToPrice(resY.toFloat())) ?: "مقاومة مرئية"
                  val breakdown = "MOM: ${(recentBullRatio * 100).toInt()}% | POS: ${(pricePos * 100).toInt()}% | SLP: ${(clampedSlope * 100).toInt()}%"

                  return Result(
                      signalText = signalText,
                      signalBackground = bg,
                      score = score,
                      bullishCandles = bullCount,
                      bearishCandles = bearCount,
                      supportText = supText,
                      resistanceText = resText,
                      regimeText = regime,
                      trendText = trend,
                      patternText = patternLabel,
                      pair = ocr.pair ?: "CHART",
                      timeframe = ocr.timeframe ?: "M1",
                      breakdown = breakdown,
                      conflict = conflict
                  )
              }

              private fun clusterLevels(ys: List<Int>, tol: Double): List<Double> {
                  if (ys.isEmpty()) return emptyList()
                  val sorted = ys.sorted()
                  val clusters = mutableListOf(mutableListOf(sorted.first()))
                  for (i in 1 until sorted.size) {
                      val last = clusters.last()
                      val avg = last.average()
                      if (abs(sorted[i] - avg) <= tol) last.add(sorted[i])
                      else clusters.add(mutableListOf(sorted[i]))
                  }
                  clusters.sortByDescending { it.size }
                  return clusters.map { it.average() }
              }
          }
          EOF

          cat << 'EOF' > app/src/main/java/com/aivision/terminal/OverlayService.kt
          package com.aivision.terminal

          import android.annotation.SuppressLint
          import android.app.Notification
          import android.app.NotificationChannel
          import android.app.NotificationManager
          import android.app.PendingIntent
          import android.app.Service
          import android.content.Intent
          import android.content.pm.ServiceInfo
          import android.graphics.Bitmap
          import android.graphics.PixelFormat
          import android.hardware.display.DisplayManager
          import android.hardware.display.VirtualDisplay
          import android.media.ImageReader
          import android.media.projection.MediaProjection
          import android.media.projection.MediaProjectionManager
          import android.os.Build
          import android.os.Handler
          import android.os.HandlerThread
          import android.os.IBinder
          import android.os.Looper
          import android.speech.tts.TextToSpeech
          import android.util.DisplayMetrics
          import android.view.Gravity
          import android.view.LayoutInflater
          import android.view.MotionEvent
          import android.view.View
          import android.view.WindowManager
          import android.widget.LinearLayout
          import android.widget.ProgressBar
          import android.widget.TextView
          import android.widget.Toast
          import androidx.core.app.NotificationCompat
          import java.text.SimpleDateFormat
          import java.util.Date
          import java.util.Locale
          import java.util.concurrent.atomic.AtomicBoolean

          class OverlayService : Service() {

              companion object {
                  const val CHANNEL_ID = "ai_vision_channel"
                  const val NOTIF_ID = 1001
                  const val EXTRA_RESULT_CODE = "result_code"
                  const val EXTRA_RESULT_DATA = "result_data"
              }

              private lateinit var windowManager: WindowManager
              private lateinit var hudView: View
              private lateinit var params: WindowManager.LayoutParams
              private lateinit var hudBody: LinearLayout
              private lateinit var tvSignalPill: TextView
              private lateinit var tvScore: TextView
              private lateinit var progressScore: ProgressBar
              private lateinit var tvSupport: TextView
              private lateinit var tvResistance: TextView
              private lateinit var tvCandlePixels: TextView
              private lateinit var tvRegime: TextView
              private lateinit var tvBreakdown: TextView
              private lateinit var tvConflictWarning: TextView
              private lateinit var tvTrend: TextView
              private lateinit var tvTimeframe: TextView
              private lateinit var tvUpdated: TextView
              private lateinit var viewPulse: View
              private lateinit var tvPair: TextView
              private lateinit var btnAutoScan: TextView
              private lateinit var btnTtsToggle: TextView

              private var mediaProjection: MediaProjection? = null
              private var virtualDisplay: VirtualDisplay? = null
              private var imageReader: ImageReader? = null
              private var screenW = 0
              private var screenH = 0
              private var screenDpi = 0

              private val mainHandler = Handler(Looper.getMainLooper())
              private lateinit var workerThread: HandlerThread
              private lateinit var workerHandler: Handler
              private val isScanning = AtomicBoolean(false)
              private val timeFormat = SimpleDateFormat("HH:mm:ss", Locale.US)

              private var tts: TextToSpeech? = null
              private var ttsEnabled = true
              private var autoScanEnabled = false
              private var signalLockUntil = 0L
              private var lastLockedSignal = "WAIT"

              private val autoScanRunnable = object : Runnable {
                  override fun run() {
                      if (autoScanEnabled) {
                          triggerScan(fullScreen = false)
                          mainHandler.postDelayed(this, 4000L)
                      }
                  }
              }

              private val projectionCallback = object : MediaProjection.Callback() {
                  override fun onStop() {
                      mainHandler.post {
                          autoScanEnabled = false
                          mainHandler.removeCallbacks(autoScanRunnable)
                          releaseCaptureResources()
                          toast("توقفت جلسة التقاط الشاشة")
                      }
                  }
              }

              override fun onBind(intent: Intent?): IBinder? = null

              override fun onCreate() {
                  super.onCreate()
                  workerThread = HandlerThread("ChartVisionWorker").apply { start() }
                  workerHandler = Handler(workerThread.looper)
                  createNotificationChannel()
                  val notif = buildNotification()
                  if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                      startForeground(NOTIF_ID, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
                  } else {
                      startForeground(NOTIF_ID, notif)
                  }
                  tts = TextToSpeech(this) { status ->
                      if (status == TextToSpeech.SUCCESS) {
                          tts?.setLanguage(Locale("ar"))
                      }
                  }
                  initWindow()
                  initViews()
                  attachDrag()
              }

              override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
                  if (intent != null) {
                      val code = intent.getIntExtra(EXTRA_RESULT_CODE, 0)
                      @Suppress("DEPRECATION")
                      val data = intent.getParcelableExtra<Intent>(EXTRA_RESULT_DATA)
                      if (code != 0 && data != null) {
                          setupProjection(code, data)
                      }
                  }
                  return START_NOT_STICKY
              }

              override fun onDestroy() {
                  autoScanEnabled = false
                  mainHandler.removeCallbacks(autoScanRunnable)
                  releaseCaptureResources()
                  workerThread.quitSafely()
                  if (::hudView.isInitialized) {
                      runCatching { windowManager.removeView(hudView) }
                  }
                  tts?.stop()
                  tts?.shutdown()
                  super.onDestroy()
              }

              private fun createNotificationChannel() {
                  if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                      val ch = NotificationChannel(CHANNEL_ID, "AI Vision Terminal", NotificationManager.IMPORTANCE_LOW)
                      getSystemService(NotificationManager::class.java).createNotificationChannel(ch)
                  }
              }

              private fun buildNotification(): Notification {
                  val pi = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
                  return NotificationCompat.Builder(this, CHANNEL_ID)
                      .setContentTitle("AI Vision Terminal")
                      .setContentText("النافذة العائمة نشطة — جاهزة للمسح الدقيق")
                      .setSmallIcon(android.R.drawable.ic_menu_view)
                      .setContentIntent(pi)
                      .setOngoing(true)
                      .build()
              }

              private fun initWindow() {
                  windowManager = getSystemService(WINDOW_SERVICE) as WindowManager
                  val inflater = getSystemService(LAYOUT_INFLATER_SERVICE) as LayoutInflater
                  hudView = inflater.inflate(R.layout.overlay_hud, null)
                  val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                      WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                  else WindowManager.LayoutParams.TYPE_PHONE
                  params = WindowManager.LayoutParams(
                      dpToPx(336),
                      WindowManager.LayoutParams.WRAP_CONTENT,
                      type,
                      WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
                      PixelFormat.TRANSLUCENT
                  ).apply {
                      gravity = Gravity.TOP or Gravity.START
                      x = 24
                      y = 140
                  }
                  windowManager.addView(hudView, params)
              }

              private fun dpToPx(dp: Int): Int = (dp * resources.displayMetrics.density).toInt()

              @SuppressLint("ClickableViewAccessibility")
              private fun attachDrag() {
                  var startX = 0
                  var startY = 0
                  var touchX = 0f
                  var touchY = 0f
                  hudView.setOnTouchListener { _, e ->
                      when (e.action) {
                          MotionEvent.ACTION_DOWN -> {
                              startX = params.x
                              startY = params.y
                              touchX = e.rawX
                              touchY = e.rawY
                              true
                          }
                          MotionEvent.ACTION_MOVE -> {
                              params.x = startX + (e.rawX - touchX).toInt()
                              params.y = startY + (e.rawY - touchY).toInt()
                              windowManager.updateViewLayout(hudView, params)
                              true
                          }
                          else -> false
                      }
                  }
              }

              private fun initViews() {
                  hudBody = hudView.findViewById(R.id.hudBody)
                  tvSignalPill = hudView.findViewById(R.id.tvSignalPill)
                  tvScore = hudView.findViewById(R.id.tvScore)
                  progressScore = hudView.findViewById(R.id.progressScore)
                  tvSupport = hudView.findViewById(R.id.tvSupport)
                  tvResistance = hudView.findViewById(R.id.tvResistance)
                  tvCandlePixels = hudView.findViewById(R.id.tvCandlePixels)
                  tvRegime = hudView.findViewById(R.id.tvRegime)
                  tvBreakdown = hudView.findViewById(R.id.tvBreakdown)
                  tvConflictWarning = hudView.findViewById(R.id.tvConflictWarning)
                  tvTrend = hudView.findViewById(R.id.tvTrend)
                  tvTimeframe = hudView.findViewById(R.id.tvTimeframe)
                  tvUpdated = hudView.findViewById(R.id.tvUpdated)
                  viewPulse = hudView.findViewById(R.id.viewPulse)
                  tvPair = hudView.findViewById(R.id.tvPair)
                  btnAutoScan = hudView.findViewById(R.id.btnAutoScan)
                  btnTtsToggle = hudView.findViewById(R.id.btnTtsToggle)

                  hudView.findViewById<View>(R.id.btnClose).setOnClickListener { stopSelf() }
                  hudView.findViewById<View>(R.id.btnMin).setOnClickListener {
                      hudBody.visibility = if (hudBody.visibility == View.VISIBLE) View.GONE else View.VISIBLE
                  }
                  hudView.findViewById<View>(R.id.btnScanScreen).setOnClickListener { triggerScan(fullScreen = true) }
                  hudView.findViewById<View>(R.id.btnScanChart).setOnClickListener { triggerScan(fullScreen = false) }
                  btnAutoScan.setOnClickListener {
                      autoScanEnabled = !autoScanEnabled
                      mainHandler.removeCallbacks(autoScanRunnable)
                      if (autoScanEnabled) {
                          btnAutoScan.text = "تلقائي: ON"
                          mainHandler.post(autoScanRunnable)
                      } else {
                          btnAutoScan.text = "تلقائي: OFF"
                      }
                  }
                  btnTtsToggle.setOnClickListener {
                      ttsEnabled = !ttsEnabled
                      btnTtsToggle.text = if (ttsEnabled) "صوت: ON" else "صوت: OFF"
                  }
              }

              @SuppressLint("WrongConstant")
              private fun setupProjection(resultCode: Int, data: Intent) {
                  releaseCaptureResources()
                  val mgr = getSystemService(MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
                  val proj = mgr.getMediaProjection(resultCode, data) ?: return
                  proj.registerCallback(projectionCallback, mainHandler)
                  mediaProjection = proj
                  val metrics = DisplayMetrics()
                  @Suppress("DEPRECATION")
                  windowManager.defaultDisplay.getRealMetrics(metrics)
                  screenW = metrics.widthPixels
                  screenH = metrics.heightPixels
                  screenDpi = metrics.densityDpi
                  imageReader = ImageReader.newInstance(screenW, screenH, PixelFormat.RGBA_8888, 2)
                  virtualDisplay = proj.createVirtualDisplay(
                      "ai_vision_display",
                      screenW, screenH, screenDpi,
                      DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
                      imageReader!!.surface, null, workerHandler
                  )
              }

              private fun releaseCaptureResources() {
                  runCatching { virtualDisplay?.release() }
                  virtualDisplay = null
                  runCatching { imageReader?.close() }
                  imageReader = null
                  runCatching {
                      mediaProjection?.unregisterCallback(projectionCallback)
                      mediaProjection?.stop()
                  }
                  mediaProjection = null
              }

              private fun triggerScan(fullScreen: Boolean) {
                  if (mediaProjection == null || imageReader == null) {
                      toast("أعد تشغيل الخدمة من التطبيق لتفعيل التقاط الشاشة")
                      return
                  }
                  if (!isScanning.compareAndSet(false, true)) return
                  setPulse(true)
                  hudView.visibility = View.INVISIBLE
                  mainHandler.postDelayed({
                      workerHandler.post {
                          val rawBitmap = acquireScreenBitmap()
                          mainHandler.post { hudView.visibility = View.VISIBLE }
                          if (rawBitmap == null) {
                              isScanning.set(false)
                              setPulse(false)
                              toast("تعذر التقاط إطار جديد")
                              return@post
                          }
                          val cropLeft = if (fullScreen) 0 else (rawBitmap.width * 0.02).toInt()
                          val cropTop = if (fullScreen) (rawBitmap.height * 0.10).toInt() else (rawBitmap.height * 0.22).toInt()
                          val cropW = if (fullScreen) (rawBitmap.width * 0.82).toInt() else (rawBitmap.width * 0.78).toInt()
                          val cropH = if (fullScreen) (rawBitmap.height * 0.76).toInt() else (rawBitmap.height * 0.56).toInt()
                          val safeW = cropW.coerceAtMost(rawBitmap.width - cropLeft).coerceAtLeast(1)
                          val safeH = cropH.coerceAtMost(rawBitmap.height - cropTop).coerceAtLeast(1)
                          val targetBmp = Bitmap.createBitmap(rawBitmap, cropLeft, cropTop, safeW, safeH)
                          val result = ChartAnalyzer.analyze(this, rawBitmap, targetBmp, cropLeft, cropTop)
                          targetBmp.recycle()
                          rawBitmap.recycle()
                          mainHandler.post {
                              applyResult(result)
                              setPulse(false)
                              isScanning.set(false)
                          }
                      }
                  }, 120)
              }

              private fun acquireScreenBitmap(): Bitmap? {
                  val reader = imageReader ?: return null
                  val image = reader.acquireLatestImage() ?: return null
                  return try {
                      val plane = image.planes[0]
                      val buffer = plane.buffer
                      val pixelStride = plane.pixelStride
                      val rowStride = plane.rowStride
                      val rowPadding = rowStride - pixelStride * screenW
                      val fullBmp = Bitmap.createBitmap(screenW + rowPadding / pixelStride, screenH, Bitmap.Config.ARGB_8888)
                      fullBmp.copyPixelsFromBuffer(buffer)
                      if (rowPadding == 0) fullBmp else {
                          val clean = Bitmap.createBitmap(fullBmp, 0, 0, screenW, screenH)
                          fullBmp.recycle()
                          clean
                      }
                  } catch (_: Exception) {
                      null
                  } finally {
                      image.close()
                  }
              }

              private fun setPulse(active: Boolean) {
                  mainHandler.post {
                      viewPulse.setBackgroundResource(if (active) R.drawable.bg_pulse_dot else android.R.color.darker_gray)
                  }
              }

              private fun applyResult(r: ChartAnalyzer.Result) {
                  val now = System.currentTimeMillis()
                  if (ttsEnabled && (r.signalText.contains("BUY") || r.signalText.contains("SELL")) && now > signalLockUntil) {
                      if (r.signalText != lastLockedSignal) {
                          lastLockedSignal = r.signalText
                          signalLockUntil = now + 15000
                          val textToSpeak = if (r.signalText.contains("BUY")) "شراء مؤكد" else "بيع مؤكد"
                          tts?.speak(textToSpeak, TextToSpeech.QUEUE_FLUSH, null, "SignalTTS")
                      }
                  } else if (r.signalText.contains("WAIT")) {
                      lastLockedSignal = "WAIT"
                  }

                  tvSignalPill.text = r.signalText
                  tvSignalPill.setBackgroundResource(r.signalBackground)
                  tvScore.text = r.score.toString()
                  progressScore.progress = r.score
                  tvCandlePixels.text = "🟢 ${r.bullishCandles} | 🔴 ${r.bearishCandles}"
                  tvSupport.text = r.supportText
                  tvResistance.text = r.resistanceText
                  tvRegime.text = "${r.regimeText} · ${r.patternText}"
                  tvTrend.text = "الاتجاه: ${r.trendText}"
                  tvTimeframe.text = r.timeframe
                  tvPair.text = r.pair
                  tvBreakdown.text = r.breakdown
                  tvUpdated.text = "آخر مسح: ${timeFormat.format(Date())}"
                  if (r.conflict != null) {
                      tvConflictWarning.visibility = View.VISIBLE
                      tvConflictWarning.text = "⚠ ${r.conflict}"
                  } else {
                      tvConflictWarning.visibility = View.GONE
                  }
              }

              private fun toast(msg: String) = mainHandler.post { Toast.makeText(this, msg, Toast.LENGTH_SHORT).show() }
          }
          EOF

      - name: Build Debug APK
        run: gradle assembleDebug --no-daemon

      - name: Upload APK
        uses: actions/upload-artifact@v4
        with:
          name: AI-Vision-OCR-APK-v3
          path: app/build/outputs/apk/debug/app-debug.apk
