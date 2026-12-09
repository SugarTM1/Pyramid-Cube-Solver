package com.sugardev.pyramid_cube_solver

import android.app.Activity
import android.content.pm.ApplicationInfo
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import com.google.android.gms.ads.AdError
import com.google.android.gms.ads.AdRequest
import com.google.android.gms.ads.FullScreenContentCallback
import com.google.android.gms.ads.LoadAdError
import com.google.android.gms.ads.MobileAds
import com.google.android.gms.ads.interstitial.InterstitialAd
import com.google.android.gms.ads.interstitial.InterstitialAdLoadCallback
import com.google.android.ump.ConsentInformation
import com.google.android.ump.ConsentRequestParameters
import com.google.android.ump.UserMessagingPlatform
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

internal class Interstitials(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "pyramid/interstitials")
    private val handler = Handler(Looper.getMainLooper())
    private val consent = UserMessagingPlatform.getConsentInformation(activity)
    private val prefs = activity.getSharedPreferences("pyramid_ad_limits", Activity.MODE_PRIVATE)
    private var premium = true
    private var closed = false
    private var consentReady = false
    private var privacyOpen = false
    private var initializing = false
    private var initialized = false
    private var loadTicket = 0
    private var loading = false
    private var ready: InterstitialAd? = null
    private var loadedAt = 0L
    private var showing = false
    private var pending: MethodChannel.Result? = null
    private val waitDeadline = Runnable { finishWait() }
    private val retry = Runnable { preload() }

    private val adUnit: String
        get() = if (activity.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0) {
            "ca-app-pub-3940256099942544/1033173712"
        } else {
            "ca-app-pub-8457229660712868/4569378857"
        }

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    premium = call.argument<Boolean>("premium") == true
                    if (premium) result.success(false) else startConsent(result)
                }
                "setPremium" -> {
                    premium = call.argument<Boolean>("premium") == true
                    if (premium) clearReady()
                    result.success(null)
                }
                "onboarding" -> requestOnboarding(result)
                "daily" -> {
                    val shown = if (canShowDaily()) show(onboarding = false) else false
                    if (!shown) preload()
                    result.success(shown)
                }
                "privacy" -> showPrivacy(result)
                else -> result.notImplemented()
            }
        }
    }

    private fun privacyRequired() =
        consent.privacyOptionsRequirementStatus ==
            ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED

    private fun startConsent(result: MethodChannel.Result) {
        var finished = false
        fun finish() {
            if (finished || closed) return
            finished = true
            consentReady = true
            result.success(privacyRequired())
            preload()
        }
        // Bound the network update only; once a consent form is shown, let the
        // user finish their choice before the first app screen is displayed.
        val updateTimeout = Runnable { finish() }
        handler.postDelayed(updateTimeout, 8000)
        consent.requestConsentInfoUpdate(
            activity,
            ConsentRequestParameters.Builder().build(),
            {
                handler.removeCallbacks(updateTimeout)
                if (!finished && !closed && !premium) {
                    UserMessagingPlatform.loadAndShowConsentFormIfRequired(activity) { finish() }
                } else {
                    finish()
                }
            },
            {
                handler.removeCallbacks(updateTimeout)
                finish()
            },
        )
    }

    private fun canRequest() =
        !closed && !premium && consentReady && !privacyOpen && consent.canRequestAds()

    private fun preload() {
        if (!canRequest() || showing || loading || cached() != null) return
        if (!initialized) {
            if (!initializing) {
                initializing = true
                Thread {
                    try {
                        MobileAds.initialize(activity.applicationContext) {
                            handler.post {
                                initializing = false
                                initialized = true
                                preload()
                            }
                        }
                    } catch (_: RuntimeException) {
                        handler.post { initializing = false }
                    }
                }.start()
            }
            return
        }
        loading = true
        val ticket = ++loadTicket
        InterstitialAd.load(activity, adUnit, AdRequest.Builder().build(),
            object : InterstitialAdLoadCallback() {
                override fun onAdLoaded(ad: InterstitialAd) {
                    if (ticket != loadTicket) return
                    loading = false
                    if (!canRequest()) return
                    ready = ad
                    loadedAt = SystemClock.elapsedRealtime()
                    if (pending != null && !show(onboarding = true)) finishWait()
                }

                override fun onAdFailedToLoad(error: LoadAdError) {
                    if (ticket != loadTicket) return
                    loading = false
                    if (pending != null) handler.postDelayed(retry, 2000)
                }
            },
        )
    }

    private fun cached(): InterstitialAd? {
        if (SystemClock.elapsedRealtime() - loadedAt >= 55 * 60 * 1000L) ready = null
        return ready
    }

    private fun requestOnboarding(result: MethodChannel.Result) {
        if (!canRequest() || showing || pending != null ||
            prefs.getBoolean("onboarding_shown", false)) {
            result.success(false)
            return
        }
        pending = result
        if (show(onboarding = true)) return
        handler.postDelayed(waitDeadline, 10000)
        preload()
    }

    private fun finishWait(shown: Boolean = false) {
        val result = pending ?: return
        pending = null
        handler.removeCallbacks(waitDeadline)
        handler.removeCallbacks(retry)
        result.success(shown)
    }

    private fun localDay() = SimpleDateFormat("yyyyMMdd", Locale.US).format(Date())

    private fun canShowDaily() =
        prefs.getString("daily_shown", null) != localDay()

    private fun show(onboarding: Boolean): Boolean {
        if (!canRequest() || showing || activity.isFinishing ||
            activity.isDestroyed || !activity.hasWindowFocus()) return false
        val ad = cached() ?: return false
        ready = null
        showing = true
        handler.removeCallbacks(waitDeadline)
        ad.fullScreenContentCallback = object : FullScreenContentCallback() {
            override fun onAdShowedFullScreenContent() {
                prefs.edit().apply {
                    if (onboarding) putBoolean("onboarding_shown", true)
                    else putString("daily_shown", localDay())
                }.apply()
            }

            override fun onAdDismissedFullScreenContent() {
                showing = false
                if (onboarding) finishWait(true)
                preload()
            }

            override fun onAdFailedToShowFullScreenContent(error: AdError) {
                showing = false
                if (onboarding) finishWait()
                preload()
            }
        }
        return try {
            ad.show(activity)
            true
        } catch (_: RuntimeException) {
            showing = false
            false
        }
    }

    private fun showPrivacy(result: MethodChannel.Result) {
        if (premium || privacyOpen || !privacyRequired() || showing) {
            result.success(false)
            return
        }
        privacyOpen = true
        clearReady()
        UserMessagingPlatform.showPrivacyOptionsForm(activity) { error ->
            privacyOpen = false
            result.success(error == null)
            preload()
        }
    }

    private fun clearReady() {
        ready = null
        ++loadTicket
        loading = false
        if (!showing) finishWait()
    }

    fun pause() {
        if (!showing) finishWait()
    }

    fun close() {
        closed = true
        handler.removeCallbacksAndMessages(null)
        finishWait()
        ready = null
        channel.setMethodCallHandler(null)
    }
}
