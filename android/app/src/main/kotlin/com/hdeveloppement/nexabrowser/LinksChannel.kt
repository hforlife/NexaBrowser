package com.hdeveloppement.nexabrowser

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.net.URISyntaxException

/**
 * Liens entre NexaBrowser et les autres apps :
 *  - entrants : lien touché dans WhatsApp, Facebook… (NexaBrowser navigateur par défaut)
 *    ou texte partagé vers NexaBrowser ;
 *  - sortants : liens « intent:// » des pages, qui ouvrent une app installée ou sa fiche Play Store.
 *
 * Méthodes (Dart → natif) : initialLink, openIntentUri, openStore.
 * Méthode (natif → Dart) : openLink(texte).
 */
class LinksChannel(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL = "nexa_browser/links"
        private const val TAG = "NexaLinks"
        private const val MIME_TEXT = "text/plain"
        private val WEB_SCHEMES: Set<String> = setOf("http", "https")
        private val PACKAGE_NAME = Regex("^[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z0-9_]+)+$")

        /** Texte à ouvrir porté par [intent] (adresse web ou texte partagé), sinon null. */
        fun linkFrom(intent: Intent?): String? {
            if (intent == null) return null
            // Réouverture depuis les apps récentes : le lien a déjà été ouvert
            if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
            return when (intent.action) {
                Intent.ACTION_VIEW -> intent.data?.takeIf { it.scheme?.lowercase() in WEB_SCHEMES }?.toString()
                Intent.ACTION_SEND ->
                    if (intent.type == MIME_TEXT) intent.getStringExtra(Intent.EXTRA_TEXT)?.trim()?.ifEmpty { null } else null
                else -> null
            }
        }
    }

    private val channel = MethodChannel(messenger, CHANNEL)

    /** Lien arrivé avant que Dart ne soit prêt (démarrage de l'app). */
    private var pendingLink: String? = null

    /** Vrai une fois que Dart a demandé le lien de démarrage : les suivants lui sont envoyés. */
    private var dartReady = false

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() = channel.setMethodCallHandler(null)

    /** Intention de démarrage ou nouvelle intention (app déjà ouverte). */
    fun handleIntent(intent: Intent?) {
        val link: String = linkFrom(intent) ?: return
        if (dartReady) {
            channel.invokeMethod("openLink", link)
        } else {
            pendingLink = link
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "initialLink" -> {
                dartReady = true
                result.success(pendingLink)
                pendingLink = null
            }
            "openIntentUri" -> result.success(openIntentUri(call.argument<String>("uri")))
            "openStore" -> result.success(openStore(call.argument<String>("package")))
            else -> result.notImplemented()
        }
    }

    /**
     * Ouvre l'app visée par un lien « intent:// ». Faux si elle n'est pas installée.
     *
     * Mêmes précautions que Chrome : une page ne choisit pas le composant exact
     * (seules les activités prévues pour le web, BROWSABLE, sont accessibles)
     * et ne peut pas viser les écrans internes de NexaBrowser.
     */
    private fun openIntentUri(uri: String?): Boolean {
        if (uri.isNullOrBlank()) return false
        val intent: Intent = try {
            Intent.parseUri(uri, Intent.URI_INTENT_SCHEME)
        } catch (e: URISyntaxException) {
            Log.w(TAG, "Lien intent illisible", e)
            return false
        }
        if (intent.`package` == context.packageName) return false
        intent.addCategory(Intent.CATEGORY_BROWSABLE)
        intent.component = null
        intent.selector?.let { selector ->
            selector.addCategory(Intent.CATEGORY_BROWSABLE)
            selector.component = null
        }
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return start(intent)
    }

    /** Ouvre la fiche Play Store de [packageName]. Faux si aucune boutique n'est installée. */
    private fun openStore(packageName: String?): Boolean {
        if (packageName == null || !PACKAGE_NAME.matches(packageName)) return false
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$packageName"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return start(intent)
    }

    private fun start(intent: Intent): Boolean = try {
        context.startActivity(intent)
        true
    } catch (e: ActivityNotFoundException) {
        false
    } catch (e: SecurityException) {
        // Activité non exportée : traitée comme une app absente
        Log.w(TAG, "Ouverture refusée", e)
        false
    }
}
