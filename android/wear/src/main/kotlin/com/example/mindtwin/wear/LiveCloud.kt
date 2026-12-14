package com.example.mindtwin.wear

import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.Executors

/**
 * Direct watch -> Firestore upload, for when the watch is NOT paired with the phone that runs
 * MindTwin (or the phone is out of Bluetooth range but both devices have internet).
 *
 * The watch acts as the signed-in PATIENT: it holds a refresh token provisioned once over adb
 * (never typed on the watch), exchanges it for a short-lived ID token, and creates the same
 * `vitals` documents the phone-side WearVitalsUploader writes. Firestore rules need no change:
 * `isOwnPatientStamp` holds because the caller *is* the patient and the document carries the
 * patient's current `therapistId`.
 *
 * Provisioning (one time, from the PC):
 *   adb shell am start -n com.mindtwin.patient/com.example.mindtwin.wear.MainActivity \
 *       --es live_uid <uid> --es live_refresh <refreshToken> --es live_therapist <therapistId>
 *
 * Nothing here runs unless all three values are present.
 */
object LiveCloud {
    private const val TAG = "MindTwinLiveCloud"
    private const val PREFS = "mindtwin_live"
    private const val API_KEY = "AIzaSyBGhM7hYLHiVHihimxR-BIrEHxSH1i16zU" // public client key
    private const val PROJECT = "mindtwin-60879"
    private const val CONNECT_TIMEOUT_MS = 15_000
    private const val READ_TIMEOUT_MS = 20_000

    private val io = Executors.newSingleThreadExecutor { r ->
        Thread(r, "mindtwin-live-cloud").apply { isDaemon = true }
    }

    @Volatile private var cachedToken: String? = null
    @Volatile private var cachedTokenAt: Long = 0L

    /** Epoch millis of the last accepted cloud write, for the watch UI. */
    @Volatile var lastWrittenAt: Long? = null
        private set

    fun prefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun isConfigured(context: Context): Boolean {
        val p = prefs(context)
        return p.getBoolean("enabled", false) &&
            !p.getString("uid", null).isNullOrEmpty() &&
            !p.getString("refreshToken", null).isNullOrEmpty() &&
            !p.getString("therapistId", null).isNullOrEmpty()
    }

    /** Stores the one-time provisioning values carried by the launch Intent. */
    fun applySetupIntent(context: Context, intent: Intent?): Boolean {
        val i = intent ?: return false
        val uid = i.getStringExtra("live_uid")
        val refresh = i.getStringExtra("live_refresh")
        val therapist = i.getStringExtra("live_therapist")
        if (uid.isNullOrEmpty() || refresh.isNullOrEmpty() || therapist.isNullOrEmpty()) return false
        prefs(context).edit()
            .putString("uid", uid)
            .putString("refreshToken", refresh)
            .putString("therapistId", therapist)
            .putBoolean("enabled", true)
            .commit()
        cachedToken = null
        cachedTokenAt = 0L
        Log.i(TAG, "Live cloud configured for patient $uid")
        return true
    }

    /**
     * Called for every reading that passed validation and the one-per-minute bucket in
     * PhoneSync.sendHeartRate. Safe to call when not configured (returns immediately).
     */
    fun push(context: Context, bpm: Double, measuredAt: Long) {
        if (bpm.isNaN() || bpm < 20.0 || bpm > 250.0) return
        val app = context.applicationContext
        if (!isConfigured(app)) return
        // PhoneSync.sendHeartRate already keeps at most one reading per minute bucket, so no
        // extra throttling here - otherwise a reading right after a slow one is dropped.
        val p = prefs(app)
        val uid = p.getString("uid", null) ?: return
        val therapistId = p.getString("therapistId", null) ?: return
        io.execute {
            try {
                upload(p, uid, therapistId, bpm, measuredAt)
            } catch (e: Exception) {
                Log.w(TAG, "Live HR upload failed", e)
            }
        }
    }

    private fun upload(
        p: SharedPreferences,
        uid: String,
        therapistId: String,
        bpm: Double,
        measuredAt: Long,
    ) {
        var token = idToken(p) ?: return
        var code = createVital(token, uid, therapistId, bpm, measuredAt)
        if (code == 401 || code == 403) {
            Log.i(TAG, "Token rejected ($code); refreshing")
            cachedToken = null
            cachedTokenAt = 0L
            token = idToken(p) ?: return
            code = createVital(token, uid, therapistId, bpm, measuredAt)
        }
        when (code) {
            200 -> {
                lastWrittenAt = System.currentTimeMillis()
                Log.d(TAG, "Live HR written to Firestore: $bpm bpm @ $measuredAt")
            }
            // Same measuredAt already stored - not an error.
            400, 409 -> Log.i(TAG, "Live HR not stored (HTTP $code), treated as duplicate")
            else -> Log.w(TAG, "Live HR write failed with HTTP $code")
        }
    }

    // ------------------------------------------------------------------ auth

    private fun idToken(p: SharedPreferences): String? = synchronized(this) {
        val cached = cachedToken
        if (cached != null && System.currentTimeMillis() - cachedTokenAt < 50L * 60 * 1000) {
            return cached
        }
        val refresh = p.getString("refreshToken", null) ?: return null
        val body = "grant_type=refresh_token&refresh_token=" + URLEncoder.encode(refresh, "UTF-8")
        val res = httpPost(
            "https://securetoken.googleapis.com/v1/token?key=$API_KEY",
            "application/x-www-form-urlencoded",
            body,
            null,
        )
        if (res.code !in 200..299) {
            Log.w(TAG, "Token refresh failed with HTTP ${res.code}")
            return null
        }
        val json = try {
            JSONObject(res.body)
        } catch (e: Exception) {
            Log.w(TAG, "Token refresh returned invalid JSON", e)
            return null
        }
        val access = json.optString("access_token").takeIf { it.isNotEmpty() } ?: run {
            Log.w(TAG, "Token refresh returned no access_token")
            return null
        }
        val rotated = json.optString("refresh_token").takeIf { it.isNotEmpty() }
        if (rotated != null && rotated != refresh) {
            // Refresh tokens rotate; persist the new one so the next hour still works.
            p.edit().putString("refreshToken", rotated).commit()
        }
        cachedToken = access
        cachedTokenAt = System.currentTimeMillis()
        access
    }

    // ------------------------------------------------------------------ write

    private fun createVital(
        token: String,
        uid: String,
        therapistId: String,
        bpm: Double,
        measuredAt: Long,
    ): Int {
        val docId = "${uid}_heart_rate_$measuredAt"
        val fields = JSONObject()
            .put("patientId", JSONObject().put("stringValue", uid))
            .put("therapistId", JSONObject().put("stringValue", therapistId))
            .put("type", JSONObject().put("stringValue", "heart_rate"))
            .put("value", JSONObject().put("doubleValue", bpm))
            .put("unit", JSONObject().put("stringValue", "bpm"))
            .put("measuredAt", JSONObject().put("timestampValue", isoUtc(measuredAt)))
            .put("source", JSONObject().put("stringValue", "wear_os"))

        val write = JSONObject()
            .put(
                "update",
                JSONObject()
                    .put("name", "projects/$PROJECT/databases/(default)/documents/vitals/$docId")
                    .put("fields", fields),
            )
            .put("currentDocument", JSONObject().put("exists", false))
            // createdAt must equal request.time (enforced by firestore.rules).
            .put(
                "updateTransforms",
                JSONArray().put(
                    JSONObject()
                        .put("fieldPath", "createdAt")
                        .put("setToServerValue", "REQUEST_TIME"),
                ),
            )

        val body = JSONObject().put("writes", JSONArray().put(write)).toString()
        val url =
            "https://firestore.googleapis.com/v1/projects/$PROJECT/databases/(default)/documents:commit"
        return httpPost(url, "application/json", body, token).code
    }

    // ------------------------------------------------------------------ http

    private class Response(val code: Int, val body: String)

    private fun httpPost(url: String, contentType: String, body: String, bearer: String?): Response {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(url).openConnection() as HttpURLConnection).apply {
                requestMethod = "POST"
                connectTimeout = CONNECT_TIMEOUT_MS
                readTimeout = READ_TIMEOUT_MS
                doOutput = true
                setRequestProperty("Content-Type", contentType)
                if (bearer != null) setRequestProperty("Authorization", "Bearer $bearer")
            }
            OutputStreamWriter(conn.outputStream, Charsets.UTF_8).use { it.write(body) }
            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            val text = stream?.let {
                BufferedReader(InputStreamReader(it, Charsets.UTF_8)).use { r -> r.readText() }
            } ?: ""
            if (code !in 200..299) {
                Log.w(TAG, "HTTP $code from ${url.substringBefore('?')}: ${text.take(300)}")
            }
            Response(code, text)
        } catch (e: Exception) {
            Log.w(TAG, "Network error for ${url.substringBefore('?')}", e)
            Response(-1, "")
        } finally {
            conn?.disconnect()
        }
    }

    private fun isoUtc(millis: Long): String =
        SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US).apply {
            timeZone = TimeZone.getTimeZone("UTC")
        }.format(Date(millis))
}
