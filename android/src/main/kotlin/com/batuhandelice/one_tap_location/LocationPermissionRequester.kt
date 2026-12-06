// Copyright 2026 Batuhan Delice. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

package com.batuhandelice.one_tap_location

import android.Manifest
import android.content.pm.PackageManager

/** The permissions that the fallback button requests. */
internal val LOCATION_PERMISSIONS = listOf(
    Manifest.permission.ACCESS_FINE_LOCATION,
    Manifest.permission.ACCESS_COARSE_LOCATION,
)

/**
 * Identifies the answers to the requests of this plugin. Stays below 0x10000 because the
 * ActivityResultRegistry of an androidx activity gives its launchers request codes from 0x10000 up,
 * so the answer never reaches a launcher of the host app.
 */
private const val REQUEST_CODE = 0x4F54

internal enum class PermissionAnswer(val wireName: String) {
    GRANTED("granted"),

    /**
     * Access was denied, including a dialog that the user closed without answering while the app
     * had no location access. Before Android 11, Back does not close the dialog.
     */
    DENIED("denied"),

    /**
     * The request went unanswered: it never reached the user because another request was in
     * progress, or the activity that shows the dialog went away before the user answered.
     */
    CANCELLED("cancelled"),
}

/** The activity that shows the permission dialog. */
internal interface PermissionHost {
    /** Whether the app can obtain precise access only through the system location button. */
    val restrictsPreciseLocationToSystemButton: Boolean

    fun isGranted(permission: String): Boolean

    fun requestPermissions(permissions: Array<String>, requestCode: Int)
}

/**
 * Requests location access through the permission dialog of the system, for devices without the
 * system location button.
 *
 * Requests made while the dialog is shown receive its answer. Precise access is requested even when
 * approximate access was granted before, so that the user can change to precise access, unless the
 * app restricts precise access to the system location button, which the dialog cannot grant.
 */
internal class LocationPermissionRequester {
    private val waitingCallbacks = ArrayList<(PermissionAnswer) -> Unit>()

    /**
     * The host of the request in progress, whose permissions are read when a dialog reports none.
     *
     * The permissions belong to the app rather than to the activity, so a host that the system has
     * since destroyed reports them just as well. It is held no longer than the request it belongs
     * to.
     */
    private var requestedHost: PermissionHost? = null
    private var isAnsweringWithoutDialog = false

    fun request(host: PermissionHost, callback: (PermissionAnswer) -> Unit) {
        if (host.isGranted(Manifest.permission.ACCESS_FINE_LOCATION) ||
            (
                host.isGranted(Manifest.permission.ACCESS_COARSE_LOCATION) &&
                    host.restrictsPreciseLocationToSystemButton
            )
        ) {
            callback(PermissionAnswer.GRANTED)
            return
        }
        waitingCallbacks += callback
        if (waitingCallbacks.size == 1) {
            requestedHost = host
            // A request that the framework will not show is answered from the call itself, with no
            // results; a dialog answers later, through the result of the activity that shows it.
            // Nothing else answers during the call, so missing results here belong to a request
            // that never reached the user.
            isAnsweringWithoutDialog = true
            try {
                host.requestPermissions(LOCATION_PERMISSIONS.toTypedArray(), REQUEST_CODE)
            } finally {
                isAnsweringWithoutDialog = false
            }
        }
    }

    /** Answers the waiting requests when the activity that shows the dialog goes away. */
    fun cancel() {
        answer(PermissionAnswer.CANCELLED)
    }

    fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQUEST_CODE) {
            return false
        }
        answer(
            permissionAnswer(permissions, grantResults, requestedHost, isAnsweringWithoutDialog),
        )
        return true
    }

    private fun answer(answer: PermissionAnswer) {
        val callbacks = waitingCallbacks.toList()
        waitingCallbacks.clear()
        requestedHost = null
        callbacks.forEach { it(answer) }
    }
}

/**
 * Maps the results of a permission request.
 *
 * A request that never reached the user has no results and is answered from the request itself,
 * which [isAnsweringWithoutDialog] reports. A dialog answers later, and some builds of the
 * permission UI of the system end a dialog that the user closed without reporting results; the
 * permissions that [host] holds are read instead, which is what the system reports for itself
 * when it ends a dialog with them.
 */
internal fun permissionAnswer(
    permissions: Array<out String>,
    grantResults: IntArray,
    host: PermissionHost?,
    isAnsweringWithoutDialog: Boolean,
): PermissionAnswer =
    when {
        grantResults.isEmpty() && isAnsweringWithoutDialog -> PermissionAnswer.CANCELLED
        grantResults.isEmpty() ->
            if (host != null && LOCATION_PERMISSIONS.any(host::isGranted)) {
                PermissionAnswer.GRANTED
            } else {
                PermissionAnswer.DENIED
            }
        permissions.zip(grantResults.asList()).any { (permission, result) ->
            permission in LOCATION_PERMISSIONS && result == PackageManager.PERMISSION_GRANTED
        } -> PermissionAnswer.GRANTED
        else -> PermissionAnswer.DENIED
    }
