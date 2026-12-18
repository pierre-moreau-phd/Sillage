package com.peetstudio.sillage

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import androidx.core.content.FileProvider
import java.io.File

/** Donne à Garmin Connect la lecture des circuits écrits dans cache/export (xml/circuit_paths.xml). */
class CircuitFileProvider : FileProvider()

/**
 * Ouvre un circuit GPX dans Garmin Connect, qui en fait un parcours et l'envoie à la montre.
 * Le partage d'Android (ACTION_SEND) n'y mène pas : Garmin Connect n'accepte un GPX que par
 * ACTION_VIEW, avec une adresse qui finit par .gpx (vérifié sur la version 5.31.1).
 */
object GarminConnect {
    private const val APP = "com.garmin.android.apps.connectmobile"

    /** Ouvre le fichier [path] ; faux si Garmin Connect est absent ou refuse les GPX. */
    fun open(activity: Activity, path: String): Boolean {
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.circuits", File(path))
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/gpx+xml")
            .setPackage(APP)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        return try {
            activity.startActivity(intent)
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }
}
