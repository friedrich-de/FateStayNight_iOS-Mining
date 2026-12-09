package io.github.friedrich_de.fatestaynight

import java.net.URL

/**
 * The rule for addresses of mining (docs/MINING.md) that [KitHttp] and the
 * mining settings hold to.
 */
internal object Http {
    /** What a request hears that would go into the internet without https. */
    const val PLAIN_REFUSED =
        "An address in the internet has to begin with https://. Plain http:// is for a server in your own network."

    private val IPV4 = Regex("\\d{1,3}(\\.\\d{1,3}){3}")

    /**
     * Whether a request may go to [address] as it is. These requests carry
     * keys, so plain http is only for a server in the player's own network:
     * one given by its IP address, by a name without dots or by one ending
     * in .local. That is the line iOS draws for an app by itself; Android
     * lets an app draw it.
     */
    fun mayGo(address: URL): Boolean {
        if (!address.protocol.equals("http", ignoreCase = true)) return true
        val host = address.host.lowercase().trimEnd('.')
        return ':' in host || IPV4.matches(host) || '.' !in host || host.endsWith(".local")
    }
}
