package com.sugardev.pyramid_cube_solver

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var interstitials: Interstitials? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        interstitials = Interstitials(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onPause() {
        interstitials?.pause()
        super.onPause()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        interstitials?.close()
        interstitials = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
