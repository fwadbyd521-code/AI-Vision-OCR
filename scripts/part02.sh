#!/bin/bash
set -e

mkdir -p app/src/main/res/drawable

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

echo "part02 done"
