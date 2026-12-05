package com.mirrorapp.privacy

import android.os.Bundle
import android.view.WindowManager
import org.godotengine.godot.GodotActivity

/**
 * MirrorApp Android Activity privacy wrapper (Requirement 21.14).
 *
 * Applies WindowManager.LayoutParams.FLAG_SECURE before rendering so the Android OS
 * obscures the recent-apps task switcher thumbnail and prevents Teen content from
 * appearing in background previews or system screenshots.
 */
class MirrorPrivacyActivity : GodotActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        super.onCreate(savedInstanceState)
    }

    override fun onResume() {
        super.onResume()
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }
}
