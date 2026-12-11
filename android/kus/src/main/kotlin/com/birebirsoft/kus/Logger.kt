package com.birebirsoft.kus

import android.util.Log

/** SDK'nın günlüğü (etiket "Kus"). Seviye `Kus.logLevel` ile değişir; varsayılan yalnızca uyarı ve hatalar. */
internal object Logger {
    private const val TAG = "Kus"

    @Volatile
    var level: Int = Log.WARN

    private fun write(priority: Int, message: String, error: Throwable?) {
        if (priority < level) return
        Log.println(priority, TAG, if (error == null) message else "$message\n${Log.getStackTraceString(error)}")
    }

    fun debug(message: String) = write(Log.DEBUG, message, null)

    fun warn(message: String, error: Throwable? = null) = write(Log.WARN, message, error)

    fun error(message: String, error: Throwable? = null) = write(Log.ERROR, message, error)
}
