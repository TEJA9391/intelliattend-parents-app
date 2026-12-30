package com.intelliattend.faculty

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.SystemClock
import android.provider.Settings
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.cancel
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.MessageDigest
import java.security.spec.ECGenParameterSpec
import java.util.Base64

class MainActivity : FlutterFragmentActivity() {
    private val CHANNEL = "com.intelliattend.faculty/hardware"
    private val DEEPLINK_CHANNEL = "com.intelliattend.parent/deeplink"
    private val SECURITY_CHANNEL = "com.intelliattend.parent/security"
    private val BUS_LIVE_CHANNEL = "com.intelliattend.parent/bus_live_notification"
    private val ETA_CHANNEL = "intelliattend/eta_notification"
    private val REQ_CONFIRM_CREDENTIAL = 4107
    private var pendingCredentialResult: MethodChannel.Result? = null
    private lateinit var hardwareProvider: HardwareProvider
    private val scope = CoroutineScope(Dispatchers.Main + SupervisorJob())
    private var deeplinkChannel: MethodChannel? = null
    private var pendingInitialLink: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // Allow screenshots and screen recording across general app screens;
        // sensitive ID Card / Gate Pass screens enable FLAG_SECURE dynamically
        // via SECURITY_CHANNEL ("setScreenProtection").
        pendingInitialLink = intent?.dataString
        applySystemBarTheme()
    }

    private fun applySystemBarTheme() {
        val nightMode = resources.configuration.uiMode and
            android.content.res.Configuration.UI_MODE_NIGHT_MASK
        val isDark = nightMode == android.content.res.Configuration.UI_MODE_NIGHT_YES
        val barColor = if (isDark) android.graphics.Color.BLACK else android.graphics.Color.WHITE

        window.setBackgroundDrawableResource(
            if (isDark) android.R.color.black else android.R.color.white
        )
        window.navigationBarColor = barColor
        window.statusBarColor = barColor

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
            window.isStatusBarContrastEnforced = false
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            @Suppress("DEPRECATION")
            val decor = window.decorView
            var vis = decor.systemUiVisibility
            vis = if (isDark) {
                vis and android.view.View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR.inv()
            } else {
                vis or android.view.View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                vis = if (isDark) {
                    vis and android.view.View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR.inv()
                } else {
                    vis or android.view.View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR
                }
            }
            decor.systemUiVisibility = vis
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val uri = intent.dataString
        if (uri != null) {
            deeplinkChannel?.invokeMethod("onDeepLink", uri)
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQ_CONFIRM_CREDENTIAL) {
            val cb = pendingCredentialResult
            pendingCredentialResult = null
            cb?.success(if (resultCode == Activity.RESULT_OK) "SUCCESS" else "CANCELLED")
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        hardwareProvider = HardwareProvider(applicationContext)
        deeplinkChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DEEPLINK_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "getInitialLink") {
                    result.success(pendingInitialLink)
                    pendingInitialLink = null
                } else {
                    result.notImplemented()
                }
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SECURITY_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "verifyApkSignature" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.error("INVALID_ARGUMENT", "APK path is required", null)
                    } else {
                        try {
                            result.success(verifyApkSignature(path))
                        } catch (e: Exception) {
                            result.error("APK_VERIFY_ERROR", e.message, null)
                        }
                    }
                }
                "isDebugBuild" -> {
                    result.success(
                        (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
                    )
                }
                "setScreenProtection" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    runOnUiThread {
                        if (enabled) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                setRecentsScreenshotEnabled(false)
                            }
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                setRecentsScreenshotEnabled(true)
                            }
                        }
                    }
                    result.success(true)
                }
                "authenticateUser" -> {
                    val title = call.argument<String>("title") ?: "Confirm Leave Application"
                    val subtitle = call.argument<String>("subtitle") ?: "Verify with Fingerprint or Device PIN"
                    val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
                    if (keyguard == null || !keyguard.isDeviceSecure) {
                        result.success("NO_DEVICE_LOCK")
                        return@setMethodCallHandler
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        runOnUiThread {
                            try {
                                var replied = false
                                val builder = BiometricPrompt.Builder(this)
                                    .setTitle(title)
                                    .setSubtitle(subtitle)
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                                    builder.setAllowedAuthenticators(
                                        BiometricManager.Authenticators.BIOMETRIC_STRONG or
                                            BiometricManager.Authenticators.BIOMETRIC_WEAK or
                                            BiometricManager.Authenticators.DEVICE_CREDENTIAL
                                    )
                                } else {
                                    @Suppress("DEPRECATION")
                                    builder.setDeviceCredentialAllowed(true)
                                }
                                val prompt = builder.build()
                                prompt.authenticate(
                                    CancellationSignal(),
                                    mainExecutor,
                                    object : BiometricPrompt.AuthenticationCallback() {
                                        override fun onAuthenticationSucceeded(res: BiometricPrompt.AuthenticationResult) {
                                            if (!replied) {
                                                replied = true
                                                result.success("SUCCESS")
                                            }
                                        }
                                        override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                                            if (!replied) {
                                                replied = true
                                                val code = if (
                                                    errorCode == BiometricPrompt.BIOMETRIC_ERROR_USER_CANCELED ||
                                                    errorCode == BiometricPrompt.BIOMETRIC_ERROR_CANCELED
                                                ) "CANCELLED" else "FAILED"
                                                result.success(code)
                                            }
                                        }
                                    }
                                )
                            } catch (e: Exception) {
                                result.success("UNAVAILABLE")
                            }
                        }
                    } else {
                        @Suppress("DEPRECATION")
                        val intent = keyguard.createConfirmDeviceCredentialIntent(title, subtitle)
                        if (intent == null) {
                            result.success("NO_DEVICE_LOCK")
                            return@setMethodCallHandler
                        }
                        pendingCredentialResult?.success("CANCELLED")
                        pendingCredentialResult = result
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_CONFIRM_CREDENTIAL)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // Legacy channel kept as no-op to avoid crashes from old Dart builds.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BUS_LIVE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "show", "cancel" -> { EtaNotification.cancel(this); result.success(true) }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ETA_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "update" -> {
                    EtaNotification.showOrUpdate(
                        context = this,
                        title = safeNotificationText(call.argument<String>("title"), 80)
                            .ifEmpty { "Bus tracking" },
                        statusText = safeNotificationText(call.argument<String>("statusText")),
                        etaLabel = safeNotificationText(call.argument<String>("etaLabel"), 32)
                            .ifEmpty { "--" },
                        etaSubLabel = safeNotificationText(call.argument<String>("etaSubLabel")),
                        etaCaption = safeNotificationText(call.argument<String>("etaCaption")),
                        progressPercent = (call.argument<Int>("progressPercent") ?: 0).coerceIn(0, 100),
                        driverName = safeNotificationText(call.argument<String>("driverName"), 80)
                            .ifEmpty { "Driver" },
                        driverPhone = safeNotificationText(call.argument<String>("driverPhone"), 32),
                        completed = call.argument<Boolean>("completed") ?: false,
                        isHomeTrip = call.argument<Boolean>("isHomeTrip") ?: false,
                    )
                    result.success(true)
                }
                "stop" -> {
                    EtaNotification.cancel(this)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getDeviceFingerprint" -> {
                    scope.launch {
                        try {
                            val fingerprint = hardwareProvider.getDeviceFingerprint()
                            result.success(fingerprint)
                        } catch (e: Exception) {
                            result.error("HARDWARE_ERROR", "Fingerprint failed: ${e.message}", null)
                        }
                    }
                }
                "getIntegrityToken" -> {
                    val nonce = call.argument<String>("nonce")
                    if (nonce != null) {
                        scope.launch {
                            try {
                                val token = hardwareProvider.getIntegrityToken(nonce)
                                result.success(token)
                            } catch (e: Exception) {
                                result.error("INTEGRITY_ERROR", "Token failed: ${e.message}", null)
                            }
                        }
                    } else {
                        result.error("INVALID_ARGUMENT", "Nonce is required", null)
                    }
                }
                "getDeviceMetadata" -> {
                    try {
                        result.success(hardwareProvider.getDeviceMetadata())
                    } catch (e: Exception) {
                        result.error("METADATA_ERROR", e.message, null)
                    }
                }
                "getDeviceId" -> {
                    try {
                        result.success(hardwareProvider.getDeviceId())
                    } catch (e: Exception) {
                        result.error("DEVICE_ID_ERROR", e.message, null)
                    }
                }
                "isDeviceRooted" -> {
                    try {
                        result.success(hardwareProvider.isDeviceRooted())
                    } catch (e: Exception) {
                        result.error("ROOT_ERROR", e.message, null)
                    }
                }
                "getDeviceName" -> {
                    try {
                        result.success(hardwareProvider.getDeviceName())
                    } catch (e: Exception) {
                        result.success("${Build.MANUFACTURER} ${Build.MODEL}")
                    }
                }
                "getCpuArchitecture" -> {
                    try {
                        result.success(hardwareProvider.getCpuArchitecture())
                    } catch (e: Exception) {
                        result.success("unknown")
                    }
                }
                "getScreenResolution" -> {
                    try {
                        result.success(hardwareProvider.getScreenResolution())
                    } catch (e: Exception) {
                        result.success("unknown")
                    }
                }
                "getLocalIpAddress" -> {
                    try {
                        result.success(hardwareProvider.getLocalIpAddress())
                    } catch (e: Exception) {
                        result.success("unknown")
                    }
                }
                "getNetworkType" -> {
                    try {
                        result.success(hardwareProvider.getNetworkType())
                    } catch (e: Exception) {
                        result.success("unknown")
                    }
                }
                "hasScreenLock" -> {
                    try {
                        result.success(hardwareProvider.hasScreenLock())
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "getFullDeviceInfo" -> {
                    try {
                        result.success(hardwareProvider.getFullDeviceInfo())
                    } catch (e: Exception) {
                        result.error("FULL_DEVICE_INFO_ERROR", e.message, null)
                    }
                }
                "isAutoTimeEnabled" -> {
                    try {
                        val autoTime = Settings.Global.getInt(
                            contentResolver,
                            Settings.Global.AUTO_TIME
                        ) == 1
                        result.success(autoTime)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "isAutoTimeZoneEnabled" -> {
                    try {
                        val autoTz = Settings.Global.getInt(
                            contentResolver,
                            Settings.Global.AUTO_TIME_ZONE
                        ) == 1
                        result.success(autoTz)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "getMonotonicTime" -> {
                    try {
                        result.success(SystemClock.elapsedRealtime())
                    } catch (e: Exception) {
                        result.success(0)
                    }
                }
                "openDateSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_DATE_SETTINGS)
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        applicationContext.startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "generateKeyPair" -> {
                    scope.launch {
                        try {
                            val challenge = call.argument<String>("challenge")
                            val keyStore = KeyStore.getInstance("AndroidKeyStore")
                            keyStore.load(null)
                            keyStore.deleteEntry("intelli_attend_key")
                            val keyPairGenerator = KeyPairGenerator.getInstance(
                                KeyProperties.KEY_ALGORITHM_EC,
                                "AndroidKeyStore"
                            )
                            fun buildSpec(strongBox: Boolean): KeyGenParameterSpec {
                                val builder = KeyGenParameterSpec.Builder(
                                    "intelli_attend_key",
                                    KeyProperties.PURPOSE_SIGN
                                )
                                    .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
                                    .setDigests(KeyProperties.DIGEST_SHA256)

                                if (strongBox && Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                                    builder.setIsStrongBoxBacked(true)
                                }
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && challenge != null) {
                                    builder.setAttestationChallenge(challenge.toByteArray())
                                }
                                return builder.build()
                            }

                            // Prefer StrongBox, but do not disable enrollment on
                            // devices that only expose TEE-backed keys.
                            try {
                                keyPairGenerator.initialize(buildSpec(true))
                                keyPairGenerator.generateKeyPair()
                            } catch (strongBoxError: Exception) {
                                keyPairGenerator.initialize(buildSpec(false))
                                keyPairGenerator.generateKeyPair()
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                }
                "signPayload" -> {
                    scope.launch {
                        try {
                            val data = call.argument<String>("data") ?: ""
                            val keyStore = KeyStore.getInstance("AndroidKeyStore")
                            keyStore.load(null)
                            val entry = keyStore.getEntry("intelli_attend_key", null) as? KeyStore.PrivateKeyEntry
                            if (entry == null) {
                                result.success(null)
                                return@launch
                            }
                            val signature = java.security.Signature.getInstance("SHA256withECDSA")
                            signature.initSign(entry.privateKey)
                            signature.update(data.toByteArray())
                            val sigBytes = signature.sign()
                            result.success(Base64.getEncoder().encodeToString(sigBytes))
                        } catch (e: Exception) {
                            result.success(null)
                        }
                    }
                }
                "getPublicKey" -> {
                    scope.launch {
                        try {
                            val keyStore = KeyStore.getInstance("AndroidKeyStore")
                            keyStore.load(null)
                            val entry = keyStore.getEntry("intelli_attend_key", null) as? KeyStore.PrivateKeyEntry
                            val publicKey = entry?.certificate?.publicKey
                            result.success(
                                publicKey?.let { Base64.getEncoder().encodeToString(it.encoded) }
                            )
                        } catch (e: Exception) {
                            result.success(null)
                        }
                    }
                }
                "isKeyPairGenerated" -> {
                    try {
                        val keyStore = KeyStore.getInstance("AndroidKeyStore")
                        keyStore.load(null)
                        result.success(keyStore.containsAlias("intelli_attend_key"))
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "deleteKeyPair" -> {
                    try {
                        val keyStore = KeyStore.getInstance("AndroidKeyStore")
                        keyStore.load(null)
                        keyStore.deleteEntry("intelli_attend_key")
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "getAttestationCertChain" -> {
                    try {
                        val keyStore = KeyStore.getInstance("AndroidKeyStore")
                        keyStore.load(null)
                        val entry = keyStore.getEntry("intelli_attend_key", null)
                            as? KeyStore.PrivateKeyEntry
                        val chain = entry?.certificateChain?.map {
                            Base64.getEncoder().encodeToString(it.encoded)
                        } ?: emptyList()
                        result.success(chain)
                    } catch (e: Exception) {
                        result.success(emptyList<String>())
                    }
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    /**
     * Verifies that a downloaded APK:
     *  - targets this package,
     *  - is signed by the same certificate(s) as the installed app,
     *  - and has a higher versionCode (no downgrade).
     *
     * Android's installer enforces the signature on update, but this check
     * happens before the user is prompted and prevents a malicious APK from
     * being handed to the installer at all.
     */
    @Suppress("DEPRECATION")
    private fun verifyApkSignature(apkPath: String): Boolean {
        val pm = packageManager
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            PackageManager.GET_SIGNATURES
        }

        val archiveInfo = pm.getPackageArchiveInfo(apkPath, flags) ?: return false
        if (archiveInfo.packageName != packageName) return false

        val installedInfo = pm.getPackageInfo(packageName, flags)
        val archiveSigners = signersOf(archiveInfo)
        val installedSigners = signersOf(installedInfo)
        if (archiveSigners.isEmpty() || installedSigners.isEmpty()) return false

        val installedHashes = installedSigners.map { sha256(it) }.toSet()
        if (!archiveSigners.all { sha256(it) in installedHashes }) return false

        val archiveVersion = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            archiveInfo.longVersionCode
        } else {
            archiveInfo.versionCode.toLong()
        }
        val installedVersion = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            installedInfo.longVersionCode
        } else {
            installedInfo.versionCode.toLong()
        }
        return archiveVersion > installedVersion
    }

    @Suppress("DEPRECATION")
    private fun signersOf(info: PackageInfo): List<ByteArray> {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.signingInfo?.apkContentsSigners?.map { it.toByteArray() }
                ?: emptyList()
        } else {
            info.signatures?.map { it.toByteArray() } ?: emptyList()
        }
    }

    private fun sha256(bytes: ByteArray): String {
        return MessageDigest.getInstance("SHA-256")
            .digest(bytes)
            .joinToString("") { "%02x".format(it) }
    }

    /// Bounds and strips control characters from untrusted notification text
    /// before it reaches the Android notification UI.
    private fun safeNotificationText(raw: String?, max: Int = 120): String {
        return raw?.trim()
            ?.replace(Regex("[\\p{Cntrl}]+"), " ")
            ?.replace(Regex("\\s+"), " ")
            ?.trim()
            ?.take(max)
            ?: ""
    }
}
