package id.serfix.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannel()
    }

    /**
     * Channel yang dipakai backend untuk push (android.notification.channel_id
     * di api/helpers/notifications.php). Prioritas tinggi agar notifikasi
     * status pesanan muncul sebagai heads-up.
     */
    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            "serfix_updates",
            "Pembaruan servis",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Status pesanan, estimasi biaya, pembayaran, dan pesan dari teknisi."
        }
        getSystemService(NotificationManager::class.java)
            ?.createNotificationChannel(channel)
    }
}
